#!/usr/bin/env python3
import argparse
from collections import namedtuple
import importlib.util
import os
import re
import signal
import sys
import shutil
import subprocess
import time

GODOT_STEP_TIMEOUT_S = 900
GODOT_STEP_KILL_GRACE_S = 15

GodotStepResult = namedtuple(
	"GodotStepResult",
	["returncode", "stdout", "stderr", "elapsed_s", "timed_out"],
)


def _coerce_text(data):
	if data is None:
		return ""
	if isinstance(data, bytes):
		return data.decode("utf-8", errors="replace")
	return str(data)


def _kill_process_group(pgid, proc, sig):
	if hasattr(os, "killpg"):
		try:
			os.killpg(pgid, sig)
		except (ProcessLookupError, PermissionError):
			pass
	else:
		try:
			if sig == signal.SIGTERM:
				proc.terminate()
			else:
				proc.kill()
		except ProcessLookupError:
			pass


def _process_group_alive(pgid):
	if not hasattr(os, "killpg"):
		return False
	try:
		os.killpg(pgid, 0)
		return True
	except (ProcessLookupError, PermissionError):
		return False


def run_godot_step(
	step,
	cmd,
	cwd=None,
	env=None,
	timeout_s=GODOT_STEP_TIMEOUT_S,
	kill_grace_s=GODOT_STEP_KILL_GRACE_S,
):
	"""Runs a Godot step in its own session and stops its whole process group on timeout."""
	start = time.monotonic()
	proc = subprocess.Popen(
		cmd,
		cwd=cwd,
		env=env,
		stdout=subprocess.PIPE,
		stderr=subprocess.PIPE,
		text=True,
		start_new_session=True,
	)
	pgid = proc.pid
	timed_out = False
	stdout_str = ""
	stderr_str = ""
	try:
		out, err = proc.communicate(timeout=timeout_s)
		stdout_str = _coerce_text(out)
		stderr_str = _coerce_text(err)
		rc = proc.returncode
	except subprocess.TimeoutExpired as exc:
		timed_out = True
		stdout_str = _coerce_text(exc.output)
		stderr_str = _coerce_text(exc.stderr)
		_kill_process_group(pgid, proc, signal.SIGTERM)
		grace_deadline = time.monotonic() + kill_grace_s
		try:
			tail_out, tail_err = proc.communicate(timeout=kill_grace_s)
			stdout_str = _coerce_text(tail_out)
			stderr_str = _coerce_text(tail_err)
		except subprocess.TimeoutExpired as exc2:
			if exc2.output is not None:
				stdout_str = _coerce_text(exc2.output)
			if exc2.stderr is not None:
				stderr_str = _coerce_text(exc2.stderr)
			_kill_process_group(pgid, proc, signal.SIGKILL)
			try:
				rem_out, rem_err = proc.communicate(timeout=5.0)
				stdout_str = _coerce_text(rem_out)
				stderr_str = _coerce_text(rem_err)
			except subprocess.TimeoutExpired as exc3:
				if exc3.output is not None:
					stdout_str = _coerce_text(exc3.output)
				if exc3.stderr is not None:
					stderr_str = _coerce_text(exc3.stderr)
				for pipe in (proc.stdout, proc.stderr):
					if pipe is not None:
						try:
							pipe.close()
						except OSError:
							pass
				try:
					proc.wait(timeout=5.0)
				except subprocess.TimeoutExpired:
					pass
		else:
			while _process_group_alive(pgid) and time.monotonic() < grace_deadline:
				time.sleep(0.05)
			if _process_group_alive(pgid):
				_kill_process_group(pgid, proc, signal.SIGKILL)
		rc = 1

	elapsed_s = time.monotonic() - start
	print(f"[GODOT STEP] {step} {elapsed_s:.1f}s")
	if timed_out:
		timeout_label = (
			int(timeout_s)
			if isinstance(timeout_s, float) and timeout_s.is_integer()
			else timeout_s
		)
		print(f"[TEST RUNNER FAIL] {step} passed its {timeout_label}-second limit")
	return GodotStepResult(
		returncode=rc,
		stdout=stdout_str,
		stderr=stderr_str,
		elapsed_s=elapsed_s,
		timed_out=timed_out,
	)


def check_selftest_output(returncode, output):
	"""Validates standalone harness self-test output (Item 148 / F146)."""
	result_lines = [
		line.strip()
		for line in (output or "").splitlines()
		if line.strip().startswith(("PASS ", "FAIL "))
	]
	expected_lines = ["FAIL harness_selftest", "PASS real_save_untouched"]
	if returncode != 1 or "FAIL harness_selftest" not in result_lines:
		return (
			False,
			f"Expected exit code 1 with 'FAIL harness_selftest', got exit code {returncode} (result lines: {result_lines})",
		)
	if sorted(result_lines) != sorted(expected_lines) or len(result_lines) != len(expected_lines):
		extras = [ln for ln in result_lines if ln not in expected_lines]
		missing = [ln for ln in expected_lines if ln not in result_lines]
		return (
			False,
			f"Self-test must emit only {expected_lines}; got {len(result_lines)} result line(s) (missing={missing}, extra={len(extras)}: {extras[:5]})",
		)
	return True, ""


def parse_test_timings(output):
	"""Parses 'TIME <test> <ms>' lines into a list of (test_name, ms) tuples."""
	timings = []
	for raw_line in (output or "").splitlines():
		stripped = raw_line.strip()
		if not stripped.startswith("TIME "):
			continue
		parts = stripped.split()
		if len(parts) == 3:
			try:
				timings.append((parts[1], int(parts[2])))
			except ValueError:
				continue
	return timings


def print_slowest_tests(output, count=5):
	"""Prints up to `count` slowest tests descending as '[SLOWEST] <test> <ms>'."""
	timings = parse_test_timings(output)
	timings.sort(key=lambda item: (-item[1], item[0]))
	slowest = timings[:count]
	for name, ms in slowest:
		print(f"[SLOWEST] {name} {ms}")
	return slowest

def parse_gdscript(filepath):
	"""Static syntax & structure linting for GDScript files."""
	with open(filepath, 'r', encoding='utf-8') as f:
		lines = f.readlines()

	errors = []
	for idx, line in enumerate(lines, 1):
		stripped = line.strip()
		if stripped.startswith("func "):
			if not stripped.endswith(":") and not "->" in stripped:
				errors.append(f"Line {idx}: Missing colon in function declaration")
		if "var " in line and "=" in line:
			parts = line.split("=")
			if not parts[0].strip():
				errors.append(f"Line {idx}: Invalid variable declaration")

	return errors

def check_vendored_checksums(game_dir):
	"""Recomputes SHA-256 for all vendored files and verifies complete coverage."""
	vendored_dir = os.path.join(game_dir, "addons", "godot-sqlite")
	sha_file = os.path.join(vendored_dir, "VENDORED.sha256")
	if not os.path.exists(sha_file):
		print("\n[VENDORED CHECK FAIL] VENDORED.sha256 missing")
		sys.exit(1)

	import hashlib
	with open(sha_file, "r", encoding="utf-8") as f:
		lines = [l.strip() for l in f if l.strip()]

	expected_hashes = {}
	for line in lines:
		parts = line.split(None, 1)
		if len(parts) == 2:
			expected_hashes[parts[1].strip()] = parts[0]

	for rel_p, exp_hash in expected_hashes.items():
		full_p = os.path.join(vendored_dir, rel_p)
		if not os.path.isfile(full_p):
			print(f"\n[VENDORED CHECK FAIL] Listed file missing: {rel_p}")
			sys.exit(1)
		h = hashlib.sha256()
		with open(full_p, "rb") as bf:
			while chunk := bf.read(65536):
				h.update(chunk)
		act_hash = h.hexdigest()
		if act_hash != exp_hash:
			print(f"\n[VENDORED CHECK FAIL] SHA256 mismatch for {rel_p}: expected {exp_hash}, got {act_hash}")
			sys.exit(1)

	bin_dir = os.path.join(vendored_dir, "bin")
	if os.path.exists(bin_dir):
		for root, _, files in os.walk(bin_dir):
			for file in files:
				file_full = os.path.join(root, file)
				file_rel = os.path.relpath(file_full, vendored_dir)
				if file_rel not in expected_hashes:
					print(f"\n[VENDORED CHECK FAIL] File under bin/ not listed in VENDORED.sha256: {file_rel}")
					sys.exit(1)

_GODOT_USER_DIR_MOD = None


def _get_godot_user_dir_module():
	global _GODOT_USER_DIR_MOD
	if _GODOT_USER_DIR_MOD is None:
		repo_root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
		mod_path = os.path.join(repo_root, "tools", "godot_user_dir.py")
		spec = importlib.util.spec_from_file_location("_tenth_spring_godot_user_dir", mod_path)
		if spec is None or spec.loader is None:
			raise RuntimeError(f"Unable to load {mod_path}")
		mod = importlib.util.module_from_spec(spec)
		spec.loader.exec_module(mod)
		_GODOT_USER_DIR_MOD = mod
	return _GODOT_USER_DIR_MOD


def get_godot_user_dir(project_godot_path=None):
	"""Computes Godot user data directory from game/project.godot's config/name."""
	if project_godot_path is None:
		game_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
		project_godot_path = os.path.join(game_dir, "project.godot")
	return _get_godot_user_dir_module().get_godot_user_dir(project_godot_path)

PROTECTED_SAVE_FILES = [
	"tenth_spring.db",
	"tenth_spring.db-wal",
	"tenth_spring.db-shm",
	"tenth_spring.db.tmp",
	"tenth_spring.db.jsonbak",
	"walk_dc/tenth_spring.db",
	"walk_dc/tenth_spring.db-wal",
	"walk_dc/tenth_spring.db-shm",
	"walk_dc/tenth_spring.db.tmp",
]

def snapshot_protected_files(user_dir):
	import hashlib
	snapshot = {}
	for rel_file in PROTECTED_SAVE_FILES:
		full_path = os.path.join(user_dir, *rel_file.split("/"))
		if os.path.isfile(full_path):
			h = hashlib.sha256()
			with open(full_path, "rb") as f:
				while chunk := f.read(65536):
					h.update(chunk)
			snapshot[rel_file] = h.hexdigest()
		else:
			snapshot[rel_file] = None
	return snapshot

EXPECTED = [
	"alpha_battle_test",
	"alpha_den_test",
	"alpha_patrol_test",
	"area_level_band_test",
	"battle_abilities_test",
	"battle_ai_scoring_test",
	"battle_background_original_test",
	"battle_catch_evo_test",
	"battle_conditions_test",
	"battle_data_overrides_test",
	"battle_event_core_test",
	"battle_event_log_test",
	"battle_field_side_rules_test",
	"battle_field_test",
	"battle_formulas_test",
	"battle_items_test",
	"battle_messages_and_input_test",
	"battle_moves_batch_a_test",
	"battle_moves_batch_c_test",
	"battle_moves_core_test",
	"battle_overlays_ai_test",
	"battle_parity_test",
	"battle_persistence_test",
	"battle_screen_and_starter_test",
	"battle_side_test",
	"battle_switch_test",
	"battle_volatiles_test",
	"board_and_lamp_travel_test",
	"building_numbers_test",
	"boulder_push_test",
	"caricature_check_test",
	"caricature_dc_test",
	"caricature_map_test",
	"caricature_new_york_test",
	"caricature_philadelphia_test",
	"caricature_pittsburgh_test",
	"caricature_wear_test",
	"city_plan_test",
	"cross_city_quest_test",
	"dark_room_test",
	"db_legacy_import_test",
	"db_migration_test",
	"db_test",
	"dc_quests_flow_test",
	"dc_talk_layout_test",
	"dexnav_test",
	"difficulty_selector_test",
	"distort_and_resume_test",
	"doorway_search_test",
	"emerald_audio_render_test",
	"emerald_battle_anim_test",
	"emerald_battle_audio_test",
	"emerald_battle_look_test",
	"emerald_landscape_and_puzzles_test",
	"emerald_move_effects_test",
	"emerald_party_bag_starter_test",
	"expedition_recovery_test",
	"faction_street_test",
	"familiarity_test",
	"field_bag_test",
	"first_screens_test",
	"grid_test",
	"hidden_find_test",
	"home_room_test",
	"interactions_test",
	"interior_dc_test",
	"interior_doors_walk_test",
	"interior_map_test",
	"interior_new_york_test",
	"interior_philadelphia_test",
	"interior_pittsburgh_test",
	"interior_puzzles_and_clear_test",
	"item_descriptions_test",
	"item_pictures_test",
	"journal_screen_test",
	"lamp_lights_test",
	"field_bag_screen_test",
	"garden_test",
	"leave_prompt_test",
	"local_origin_test",
	"map_music_test",
	"map_view_test",
	"neighbourhood_progress_test",
	"neighbourhoods_test",
	"new_york_quests_flow_test",
	"new_york_talk_layout_test",
	"pc_box_ui_test",
	"phase6_encounters_sim_test",
	"phase7_exploration_exit_test",
	"phase8_battle_pillars_test",
	"phase8_wardens_and_echo_test",
	"philadelphia_quests_flow_test",
	"philadelphia_talk_layout_test",
	"pittsburgh_quests_flow_test",
	"pittsburgh_talk_layout_test",
	"place_neutral_test",
	"level_rule_test",
	"player_walker_test",
	"post_battle_flow_test",
	"profile_paths_test",
	"quest_engine_test",
	"quest_gift_test",
	"quest_ready_city_test",
	"quest_trainer_yes_test",
	"rarity_rule_test",
	"real_save_untouched",
	"region_import_pause_test",
	"region_import_test",
	"region_select_test",
	"resume_validation_test",
	"reveal_engine_test",
	"rom_gate_and_import_test",
	"rom_importer_test",
	"screen_scaling_test",
	"screenshot_args_test",
	"seamless_routes_test",
	"slice3_encounters_test",
	"spread_test",
	"starter_pick_test",
	"street_people_test",
	"street_pokemon_test",
	"subway_line_test",
	"tall_grass_rustle_test",
	"tile_synth2_test",
	"time_of_day_test",
	"tool_rooms_test",
	"tool_service_test",
	"town_map_test",
	"country_map_test",
	"trainer_pic_schema_test",
	"trainer_pictures_test",
	"trainer_scaling_and_builds_test",
	"travel_items_test",
	"sheet_mouse_test",
	"ui_layout_960x640_test",
	"walkability_parity_test",
	"walking_battle_handoff_test",
	"wall_tops_test",
	"map_labels_test",
	"whole_furniture_test",
	"world_clock_test",
]


# A city's map test takes about 15 s on a Mac and up to 40 s on GitHub, and every city adds one: a step holds this many at most, so
# the step limit (GODOT_STEP_TIMEOUT_S) stays far away however many cities there are (Item 292).
MAP_TESTS_PER_STEP = 7


def build_godot_test_parts(expected=EXPECTED):
	"""Partitions EXPECTED minus real_save_untouched into maps (in steps of MAP_TESTS_PER_STEP), rooms, and core steps."""
	names = [name for name in expected if name != "real_save_untouched"]
	maps = [name for name in names if name.startswith("caricature_")]
	rooms = [name for name in names if name.startswith(("interior_", "subway_"))]
	core = [
		name
		for name in names
		if not name.startswith("caricature_")
		and not name.startswith(("interior_", "subway_"))
	]
	parts = {}
	for start in range(0, max(1, len(maps)), MAP_TESTS_PER_STEP):
		step = "godot_tests_maps" if start == 0 else f"godot_tests_maps_{start // MAP_TESTS_PER_STEP + 1}"
		parts[step] = maps[start:start + MAP_TESTS_PER_STEP]
	parts["godot_tests_rooms"] = rooms
	parts["godot_tests_core"] = core
	return parts


GODOT_TEST_PARTS = build_godot_test_parts(EXPECTED)


def check_test_files_match_expected(tests_dir, expected=EXPECTED):
	"""Checks that *_test.gd stems on disk match EXPECTED minus real_save_untouched."""
	disk_names = {
		fn[:-3]
		for fn in os.listdir(tests_dir)
		if fn.endswith("_test.gd") and os.path.isfile(os.path.join(tests_dir, fn))
	}
	expected_names = {name for name in expected if name != "real_save_untouched"}
	diff = sorted(disk_names ^ expected_names)
	if diff:
		return False, f"[TEST RUNNER FAIL] test files and EXPECTED differ: {', '.join(diff)}"
	return True, ""


def parse_passed_tests(output):
	"""Extracts passed test names from Godot 'PASS <name>' output lines."""
	passed = []
	for line in (output or "").splitlines():
		parts = line.strip().split()
		if len(parts) >= 2 and parts[0] == "PASS":
			passed.append(parts[1])
	return passed


def check_godot_part_output(part_name, part_tests, returncode, output):
	"""Validates one Godot test part against expected tests plus real_save_untouched."""
	out_text = output or ""
	if returncode != 0:
		return False, f"[TEST RUNNER FAIL] {part_name}: Godot exited with code {returncode}"
	if "SCRIPT ERROR" in out_text:
		return False, f"[TEST RUNNER FAIL] {part_name}: Script error detected in Godot output"
	lines = out_text.splitlines()
	if any(line.strip().startswith("FAIL ") for line in lines):
		return False, f"[TEST RUNNER FAIL] {part_name}: Test failure detected in output"
	passed_tests = parse_passed_tests(out_text)
	expected_part = list(part_tests) + ["real_save_untouched"]
	if sorted(passed_tests) != sorted(expected_part) or len(passed_tests) != len(expected_part):
		missing = sorted(set(expected_part) - set(passed_tests))
		extra = sorted(set(passed_tests) - set(expected_part))
		return (
			False,
			f"[TEST RUNNER FAIL] {part_name}: passed tests do not match expected (missing={missing}, extra={extra}, passed={len(passed_tests)}/{len(expected_part)})",
		)
	return True, ""


def check_parts_union(passed_tests, expected=EXPECTED):
	"""Checks that the union of passed tests across all parts equals EXPECTED."""
	passed_set = set(passed_tests)
	expected_set = set(expected)
	if passed_set != expected_set:
		missing = sorted(expected_set - passed_set)
		extra = sorted(passed_set - expected_set)
		return (
			False,
			f"[TEST RUNNER FAIL] Union of passed tests across parts does not match EXPECTED (missing={missing}, extra={extra})",
		)
	return True, ""


def main():
	parser = argparse.ArgumentParser(description="Run Tenth Spring test suite and static checks.")
	parser.add_argument(
		"--only",
		default="",
		help="Run a single named test from EXPECTED plus the real-save check."
	)
	args = parser.parse_args()

	game_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
	repo_root = os.path.dirname(game_dir)
	godot_wrapper = os.path.join(repo_root, "tools", "godot.py")

	if args.only:
		if args.only not in EXPECTED or args.only == "real_save_untouched":
			print(f"test_runner: no test named {args.only} (see EXPECTED)", file=sys.stderr)
			sys.exit(2)
		user_dir = get_godot_user_dir(os.path.join(game_dir, "project.godot"))
		pre_snap = snapshot_protected_files(user_dir)
		only_cmd = [
			sys.executable, "-I", godot_wrapper,
			"--memguard-step", "godot_tests",
			"res://tests/test_main.tscn",
			"--", f"--only={args.only}"
		]
		only_res = run_godot_step(
			f"godot_only:{args.only}",
			only_cmd,
			cwd=repo_root,
			timeout_s=GODOT_STEP_TIMEOUT_S,
		)
		if only_res.timed_out:
			sys.exit(1)
		if only_res.returncode in (75, 76):
			print(only_res.stderr or only_res.stdout)
			sys.exit(only_res.returncode)
		only_out = (only_res.stdout or "") + (only_res.stderr or "")
		print(only_out)
		if only_res.returncode != 0 or "SCRIPT ERROR" in only_out:
			print(f"[TEST RUNNER FAIL] Godot exited with code {only_res.returncode}")
			sys.exit(1)
		lines = only_out.splitlines()
		if any(line.strip().startswith("FAIL ") for line in lines):
			print("[TEST RUNNER FAIL] Test failure detected in output")
			sys.exit(1)
		passed_tests = [line.strip().split()[1] for line in lines if line.strip().startswith("PASS ")]
		expected_only = sorted([args.only, "real_save_untouched"])
		if sorted(passed_tests) != expected_only:
			print(f"[TEST RUNNER FAIL] Passed tests {passed_tests} do not match expected {expected_only}")
			sys.exit(1)
		test_dir = os.path.join(user_dir, "test")
		if not os.path.isdir(test_dir):
			print(f"\n[REAL SAVE CHECK FAIL] computed Godot user dir is wrong: {user_dir}")
			sys.exit(1)
		post_snap = snapshot_protected_files(user_dir)
		for rel_file in PROTECTED_SAVE_FILES:
			if pre_snap.get(rel_file) != post_snap.get(rel_file):
				print(f"\n[REAL SAVE CHECK FAIL] {rel_file} changed during the test run")
				sys.exit(1)
		print(f"[REAL SAVE CHECK OK] Godot user dir verified: {user_dir} (test/ exists, protected files untouched)")
		sys.exit(0)

	# Runner hook check: unless in CI, verify core.hooksPath is .githooks
	if os.environ.get("CI") != "true":
		try:
			hook_check = subprocess.run(
				["git", "config", "core.hooksPath"],
				cwd=repo_root,
				stdout=subprocess.PIPE,
				stderr=subprocess.PIPE,
				text=True,
				check=False
			)
			hooks_path = hook_check.stdout.strip()
			if hooks_path != ".githooks":
				print(f"\n[HOOK CHECK FAIL] core.hooksPath is '{hooks_path}', expected '.githooks'.")
				print("To activate the pre-commit hook, run:\n  git config core.hooksPath .githooks\n")
				sys.exit(1)
		except Exception as e:
			print(f"\n[HOOK CHECK FAIL] Failed to check git config core.hooksPath: {e}\n")
			sys.exit(1)

	# Public-Repo IP Guard: verify no forbidden Nintendo assets or ROM files are tracked
	ip_guard_path = os.path.join(repo_root, "tools", "check_no_nintendo_assets.py")
	if not os.path.exists(ip_guard_path):
		print("\n[IP GUARD ERROR] IP guard script missing")
		sys.exit(1)

	print("=== Public-Repo IP Guard ===")
	res = subprocess.run([sys.executable, "-I", ip_guard_path], cwd=repo_root)
	if res.returncode != 0:
		print("\n[IP GUARD VIOLATION] Nintendo asset check failed.")
		sys.exit(1)
	print("[IP GUARD OK] No Nintendo assets tracked in repository.\n")

	# Public-Repo IP Guard regression tests
	guard_tests_path = os.path.join(repo_root, "tools", "test_check_no_nintendo_assets.py")
	if not os.path.exists(guard_tests_path):
		print("\n[IP GUARD ERROR] IP guard test suite missing")
		sys.exit(1)

	print("=== Public-Repo IP Guard Test Suite ===")
	test_res = subprocess.run([sys.executable, "-I", guard_tests_path], cwd=repo_root)
	if test_res.returncode != 0:
		print("\n[IP GUARD TEST FAIL] IP guard unit tests failed.")
		sys.exit(1)
	print("[IP GUARD TESTS OK] All IP guard test cases passed.\n")

	# Local Nintendo Name Guard (Item 89 / F113): checks names when local data cache exists, skips cleanly on CI
	name_guard_path = os.path.join(repo_root, "tools", "check_no_pokemon_names.py")
	name_guard_tests_path = os.path.join(repo_root, "tools", "test_check_no_pokemon_names.py")
	if not os.path.exists(name_guard_path) or not os.path.exists(name_guard_tests_path):
		print("\n[NAME GUARD ERROR] Name guard script or test suite missing")
		sys.exit(1)
	print("=== Local Pokemon Name Guard (Item 89 / F113) ===")
	ng_res = subprocess.run([sys.executable, "-I", name_guard_path], cwd=repo_root)
	if ng_res.returncode != 0:
		print("\n[NAME GUARD VIOLATION] Tracked file(s) contain forbidden Pokemon names.")
		sys.exit(1)
	ng_test_res = subprocess.run([sys.executable, "-I", name_guard_tests_path], cwd=repo_root)
	if ng_test_res.returncode != 0:
		print("\n[NAME GUARD TEST FAIL] Name guard unit tests failed.")
		sys.exit(1)
	print("[NAME GUARD TESTS OK] All name guard test cases passed.\n")

	# Commit-Message Format Guard (Item 170a / F160): checks commit messages on branch commits
	commit_msg_guard_path = os.path.join(repo_root, "tools", "check_commit_msgs.py")
	commit_msg_tests_path = os.path.join(repo_root, "tools", "test_check_commit_msgs.py")
	if not os.path.exists(commit_msg_guard_path) or not os.path.exists(commit_msg_tests_path):
		print("\n[COMMIT MSG ERROR] Commit message guard script or test suite missing")
		sys.exit(1)
	print("=== Commit-Message Format Guard (Item 170a / F160) ===")
	cm_has_origin_main = subprocess.run(
		["git", "rev-parse", "--verify", "--quiet", "origin/main^{commit}"],
		cwd=repo_root,
		stdout=subprocess.DEVNULL,
		stderr=subprocess.DEVNULL,
		check=False,
	).returncode == 0
	cm_range = "origin/main..HEAD" if cm_has_origin_main else "HEAD"
	cm_res = subprocess.run([sys.executable, "-I", commit_msg_guard_path, "--range", cm_range], cwd=repo_root)
	if cm_res.returncode != 0:
		print(f"\n[COMMIT MSG VIOLATION] Commit message check failed for range {cm_range}.")
		sys.exit(1)
	cm_test_res = subprocess.run([sys.executable, "-I", commit_msg_tests_path], cwd=repo_root)
	if cm_test_res.returncode != 0:
		print("\n[COMMIT MSG TEST FAIL] Commit message guard unit tests failed.")
		sys.exit(1)
	print("[COMMIT MSG TESTS OK] All commit message guard test cases passed.\n")

	# Test Save Isolation check (F22)
	isolation_test_path = os.path.join(game_dir, "tests", "test_f22_save_isolation.py")
	if not os.path.exists(isolation_test_path):
		print("\n[ISOLATION AUDIT ERROR] Test save isolation test suite missing")
		sys.exit(1)
	print("=== Test Save Isolation Audit (F22) ===")
	iso_res = subprocess.run([sys.executable, "-I", isolation_test_path], cwd=game_dir)
	if iso_res.returncode != 0:
		print("\n[ISOLATION AUDIT FAIL] F22 save isolation tests failed.")
		sys.exit(1)
	print("[ISOLATION AUDIT OK] Test save isolation verified.\n")

	# Developer Tooling Memory Guard Test Suite (F38)
	memguard_tests_path = os.path.join(repo_root, "tools", "test_memguard.py")
	if not os.path.exists(memguard_tests_path):
		print("\n[MEMGUARD ERROR] Memguard test suite missing")
		sys.exit(1)
	print("=== Memguard Test Suite (F38) ===")
	mem_res = subprocess.run([sys.executable, "-I", memguard_tests_path], cwd=repo_root)
	if mem_res.returncode != 0:
		print("\n[MEMGUARD TEST FAIL] Memguard unit tests failed.")
		sys.exit(1)
	print("[MEMGUARD TESTS OK] All memguard test cases passed.\n")

	# Godot Launcher Guardrail Test Suite (F57 / F115)
	godot_tests_path = os.path.join(repo_root, "tools", "test_godot.py")
	if not os.path.exists(godot_tests_path):
		print("\n[GODOT LAUNCHER ERROR] Godot launcher test suite missing")
		sys.exit(1)
	print("=== Godot Launcher Guardrail Test Suite (F57 / F115) ===")
	godot_test_res = subprocess.run([sys.executable, "-I", godot_tests_path], cwd=repo_root)
	if godot_test_res.returncode != 0:
		print("\n[GODOT LAUNCHER TEST FAIL] Godot launcher unit tests failed.")
		sys.exit(1)
	print("[GODOT LAUNCHER TESTS OK] All launcher guardrail test cases passed.\n")

	# Test Runner Timeout, Process-Group Stop & Self-Test Guard Suite (Item 148 / F146)
	runner_tests_path = os.path.join(repo_root, "tools", "test_test_runner.py")
	if not os.path.exists(runner_tests_path):
		print("\n[TEST RUNNER GUARD ERROR] Test runner guard test suite missing")
		sys.exit(1)
	print("=== Test Runner Timeout & Guard Test Suite (Item 148 / F146) ===")
	runner_test_res = subprocess.run([sys.executable, "-I", runner_tests_path], cwd=repo_root)
	if runner_test_res.returncode != 0:
		print("\n[TEST RUNNER GUARD TEST FAIL] Test runner guard unit tests failed.")
		sys.exit(1)
	print("[TEST RUNNER GUARD TESTS OK] All test runner timeout & guard test cases passed.\n")

	# Synthetic OSM PBF Generator Reproducibility Test
	synthetic_pbf_test_path = os.path.join(repo_root, "tools", "test_generate_synthetic_pbf.py")
	if not os.path.exists(synthetic_pbf_test_path):
		print("\n[SYNTHETIC PBF ERROR] Synthetic PBF test suite missing")
		sys.exit(1)
	print("=== Synthetic OSM PBF Fixture Test Suite ===")
	pbf_test_res = subprocess.run([sys.executable, "-I", synthetic_pbf_test_path], cwd=repo_root)
	if pbf_test_res.returncode != 0:
		print("\n[SYNTHETIC PBF TEST FAIL] Synthetic PBF unit tests failed.")
		sys.exit(1)
	print("[SYNTHETIC PBF TESTS OK] Synthetic PBF fixture byte-for-byte reproducibility verified.\n")

	# Demo Screenshot In-Repo Path Refusal Test Suite (F47)
	demo_screenshot_test_path = os.path.join(repo_root, "tools", "test_demo_screenshot.py")
	if not os.path.exists(demo_screenshot_test_path):
		print("\n[DEMO SCREENSHOT ERROR] Demo screenshot test suite missing")
		sys.exit(1)
	print("=== Demo Screenshot Fixture & Argument Test Suite ===")
	demo_test_res = subprocess.run([sys.executable, "-I", demo_screenshot_test_path], cwd=repo_root)
	if demo_test_res.returncode != 0:
		print("\n[DEMO SCREENSHOT TEST FAIL] Demo screenshot unit tests failed.")
		sys.exit(1)
	print("[DEMO SCREENSHOT TESTS OK] Demo screenshot unit tests passed.\n")

	# Placeholder Atlas Generator Reproducibility & Coverage Test Suite (Item 7)
	atlas_test_path = os.path.join(repo_root, "tools", "test_gen_placeholder_atlas.py")
	if not os.path.exists(atlas_test_path):
		print("\n[PLACEHOLDER ATLAS ERROR] Placeholder atlas test suite missing")
		sys.exit(1)
	print("=== Placeholder Atlas Generator Test Suite ===")
	atlas_test_res = subprocess.run([sys.executable, "-I", atlas_test_path], cwd=repo_root)
	if atlas_test_res.returncode != 0:
		print("\n[PLACEHOLDER ATLAS TEST FAIL] Placeholder atlas unit tests failed.")
		sys.exit(1)
	print("[PLACEHOLDER ATLAS TESTS OK] Placeholder atlas reproducibility and coverage verified.\n")

	# Original Recoloured Terrain Atlas Test Suite (Item 40)
	orig_atlas_test_path = os.path.join(repo_root, "tools", "test_original_atlas.py")
	if not os.path.exists(orig_atlas_test_path):
		print("\n[ORIGINAL ATLAS ERROR] Original atlas test suite missing")
		sys.exit(1)
	print("=== Original Terrain Atlas Test Suite (Item 40) ===")
	orig_atlas_res = subprocess.run([sys.executable, "-I", orig_atlas_test_path], cwd=repo_root)
	if orig_atlas_res.returncode != 0:
		print("\n[ORIGINAL ATLAS TEST FAIL] Original atlas unit tests failed.")
		sys.exit(1)
	print("[ORIGINAL ATLAS TESTS OK] Original terrain atlas reproducibility, schema, and style bounds verified.\n")

	# Famous Places Configuration Check & Unit Test Suite (Item 17)
	famous_places_check_path = os.path.join(repo_root, "tools", "check_famous_places.py")
	famous_places_test_path = os.path.join(repo_root, "tools", "test_check_famous_places.py")
	if not os.path.exists(famous_places_check_path) or not os.path.exists(famous_places_test_path):
		print("\n[FAMOUS PLACES ERROR] Famous places validator or test suite missing")
		sys.exit(1)
	print("=== Famous Places Configuration Check & Unit Tests ===")
	fp_check_res = subprocess.run([sys.executable, "-I", famous_places_check_path], cwd=repo_root)
	if fp_check_res.returncode != 0:
		print("\n[FAMOUS PLACES FAIL] famous_places.json validation failed.")
		sys.exit(1)
	fp_test_res = subprocess.run([sys.executable, "-I", famous_places_test_path], cwd=repo_root)
	if fp_test_res.returncode != 0:
		print("\n[FAMOUS PLACES TEST FAIL] Famous places unit tests failed.")
		sys.exit(1)
	print("[FAMOUS PLACES TESTS OK] Famous places configuration and unit tests passed.\n")

	# Famous Places Neighbours Graph Check & Unit Tests (Item 180 / Decision 138)
	neighbours_check_path = os.path.join(repo_root, "tools", "check_neighbours.py")
	neighbours_test_path = os.path.join(repo_root, "tools", "test_check_neighbours.py")
	if not os.path.exists(neighbours_check_path) or not os.path.exists(neighbours_test_path):
		print("\n[NEIGHBOURS ERROR] Neighbours validator or test suite missing")
		sys.exit(1)
	print("=== Famous Places Neighbours Check & Unit Tests (Item 180) ===")
	nb_check_res = subprocess.run([sys.executable, "-I", neighbours_check_path], cwd=repo_root)
	if nb_check_res.returncode != 0:
		print("\n[NEIGHBOURS FAIL] famous_places.json neighbours validation failed.")
		sys.exit(1)
	nb_test_res = subprocess.run([sys.executable, "-I", neighbours_test_path], cwd=repo_root)
	if nb_test_res.returncode != 0:
		print("\n[NEIGHBOURS TEST FAIL] Neighbours unit tests failed.")
		sys.exit(1)
	print("[NEIGHBOURS TESTS OK] Neighbours graph check and unit tests passed.\n")

	# Neighbourhoods Roster Check & Unit Test Suite (Item 47)
	neighbourhoods_check_path = os.path.join(repo_root, "tools", "check_neighbourhoods.py")
	neighbourhoods_test_path = os.path.join(repo_root, "tools", "test_check_neighbourhoods.py")
	if not os.path.exists(neighbourhoods_check_path) or not os.path.exists(neighbourhoods_test_path):
		print("\n[NEIGHBOURHOODS ERROR] Neighbourhoods validator or test suite missing")
		sys.exit(1)
	print("=== Neighbourhoods Configuration Check & Unit Tests (Item 47) ===")
	nh_check_res = subprocess.run([sys.executable, "-I", neighbourhoods_check_path], cwd=repo_root)
	if nh_check_res.returncode != 0:
		print("\n[NEIGHBOURHOODS FAIL] neighbourhoods.json validation failed.")
		sys.exit(1)
	nh_test_res = subprocess.run([sys.executable, "-I", neighbourhoods_test_path], cwd=repo_root)
	if nh_test_res.returncode != 0:
		print("\n[NEIGHBOURHOODS TEST FAIL] Neighbourhoods unit tests failed.")
		sys.exit(1)
	print("[NEIGHBOURHOODS TESTS OK] Neighbourhoods configuration and unit tests passed.\n")

	# Story-Talk Contract Check & Unit Test Suite (Items 168, 181 / M229, M243 / F157)
	story_talk_check_path = os.path.join(repo_root, "tools", "check_story_talk.py")
	story_talk_test_path = os.path.join(repo_root, "tools", "test_check_story_talk.py")
	if not os.path.exists(story_talk_check_path) or not os.path.exists(story_talk_test_path):
		print("\n[STORY TALK ERROR] Story-talk validator or test suite missing")
		sys.exit(1)
	print("=== Story-Talk Contract Check & Unit Tests (Items 168, 181) ===")
	st_check_res = subprocess.run([sys.executable, "-I", story_talk_check_path], cwd=repo_root)
	if st_check_res.returncode != 0:
		print("\n[STORY TALK FAIL] story-talk contract check failed.")
		sys.exit(1)
	st_test_res = subprocess.run([sys.executable, "-I", story_talk_test_path], cwd=repo_root)
	if st_test_res.returncode != 0:
		print("\n[STORY TALK TEST FAIL] Story-talk unit tests failed.")
		sys.exit(1)
	print("[STORY TALK TESTS OK] story-talk contract and unit tests passed.\n")

	# Place-Neutral Code Scan & Unit Tests (Item 179 / M241)
	place_neutral_check_path = os.path.join(repo_root, "tools", "check_place_neutral.py")
	place_neutral_test_path = os.path.join(repo_root, "tools", "test_check_place_neutral.py")
	if not os.path.exists(place_neutral_check_path) or not os.path.exists(place_neutral_test_path):
		print("\n[PLACE NEUTRAL ERROR] Place-neutral check or test suite missing")
		sys.exit(1)
	print("=== Place-Neutral Code Check & Unit Tests (Item 179) ===")
	pn_check_res = subprocess.run([sys.executable, "-I", place_neutral_check_path], cwd=repo_root)
	if pn_check_res.returncode != 0:
		print("\n[PLACE NEUTRAL FAIL] Place-neutral code check failed.")
		sys.exit(1)
	pn_test_res = subprocess.run([sys.executable, "-I", place_neutral_test_path], cwd=repo_root)
	if pn_test_res.returncode != 0:
		print("\n[PLACE NEUTRAL TEST FAIL] Place-neutral unit tests failed.")
		sys.exit(1)
	print("[PLACE NEUTRAL TESTS OK] Place-neutral code check and unit tests passed.\n")

	# Item 263: no more functions that nothing calls, plain engine boxes, or story sentences in code.
	no_more_check_path = os.path.join(repo_root, "tools", "check_no_more.py")
	no_more_test_path = os.path.join(repo_root, "tools", "test_check_no_more.py")
	if not os.path.exists(no_more_check_path) or not os.path.exists(no_more_test_path):
		print("\n[NO MORE ERROR] tools/check_no_more.py or its tests are missing")
		sys.exit(1)
	print("=== No-More Check & Unit Tests (Item 263) ===")
	if subprocess.run([sys.executable, "-I", no_more_check_path], cwd=repo_root).returncode != 0:
		print("\n[NO MORE FAIL] The change adds something the game may not get more of; the lines above say what to use.")
		sys.exit(1)
	if subprocess.run([sys.executable, "-I", no_more_test_path], cwd=repo_root).returncode != 0:
		print("\n[NO MORE TEST FAIL] No-more unit tests failed.")
		sys.exit(1)
	print("[NO MORE TESTS OK] No-more check and unit tests passed.\n")

	# F167: every file translated from Showdown starts with its MIT notice (standing constraint 26).
	notice_check_path = os.path.join(repo_root, "tools", "check_showdown_notice.py")
	notice_test_path = os.path.join(repo_root, "tools", "test_check_showdown_notice.py")
	if not os.path.exists(notice_check_path) or not os.path.exists(notice_test_path):
		print("\n[SHOWDOWN NOTICE ERROR] Showdown notice check or test suite missing")
		sys.exit(1)
	print("=== Showdown MIT Notice Check & Unit Tests (F167) ===")
	notice_res = subprocess.run([sys.executable, "-I", notice_check_path], cwd=repo_root)
	if notice_res.returncode != 0:
		print("\n[SHOWDOWN NOTICE FAIL] A file translated from Showdown misses its MIT notice.")
		sys.exit(1)
	notice_test_res = subprocess.run([sys.executable, "-I", notice_test_path], cwd=repo_root)
	if notice_test_res.returncode != 0:
		print("\n[SHOWDOWN NOTICE TEST FAIL] Showdown notice unit tests failed.")
		sys.exit(1)
	print("[SHOWDOWN NOTICE TESTS OK] Showdown notice check and unit tests passed.\n")

	# Shared Web-Mercator Grid & Places Pack Builder Test Suite (Item 26)
	grid_py_test_path = os.path.join(repo_root, "tools", "test_grid.py")
	pack_builder_test_path = os.path.join(repo_root, "tools", "test_build_places_pack.py")
	if not os.path.exists(grid_py_test_path) or not os.path.exists(pack_builder_test_path):
		print("\n[PLACES PACK ERROR] Grid or places pack builder test suite missing")
		sys.exit(1)
	print("=== Shared Grid & Places Pack Builder Test Suite (Item 26) ===")
	grid_py_res = subprocess.run([sys.executable, "-I", grid_py_test_path], cwd=repo_root)
	if grid_py_res.returncode != 0:
		print("\n[GRID PYTHON TEST FAIL] tools/test_grid.py failed.")
		sys.exit(1)
	pack_test_res = subprocess.run([sys.executable, "-I", pack_builder_test_path], cwd=repo_root)
	if pack_test_res.returncode != 0:
		print("\n[PLACES PACK TEST FAIL] tools/test_build_places_pack.py failed.")
		sys.exit(1)

	import gzip, hashlib, json
	game_pack_path = os.path.join(game_dir, "data", "places_pack_v1.json.gz")
	game_sha_path = os.path.join(game_dir, "data", "places_pack_v1.sha256")
	fp_cfg_path = os.path.join(game_dir, "config", "famous_places.json")
	if not (os.path.isfile(game_pack_path) and os.path.isfile(game_sha_path)):
		print("\n[PLACES PACK FAIL] Bundled places_pack_v1.json.gz or .sha256 missing")
		sys.exit(1)
	with open(game_pack_path, "rb") as pf:
		game_pack_bytes = pf.read()
	with open(game_sha_path, "r", encoding="utf-8") as sf:
		recorded_pack_sha = sf.read().strip().split()[0]
	actual_pack_sha = hashlib.sha256(game_pack_bytes).hexdigest()
	if actual_pack_sha != recorded_pack_sha:
		print(f"\n[PLACES PACK FAIL] SHA-256 mismatch: expected {recorded_pack_sha}, got {actual_pack_sha}")
		sys.exit(1)
	if len(game_pack_bytes) >= 4 * 1024 * 1024:
		print(f"\n[PLACES PACK FAIL] Pack size {len(game_pack_bytes)} bytes exceeds 4 MiB limit")
		sys.exit(1)
	pack_doc = json.loads(gzip.decompress(game_pack_bytes).decode("utf-8"))
	with open(fp_cfg_path, "r", encoding="utf-8") as fpf:
		fp_raw = json.load(fpf)
	fp_list = fp_raw["places"] if isinstance(fp_raw, dict) else fp_raw
	expected_place_ids = {p["id"] for p in fp_list if p.get("kind") in ("city", "site")}
	actual_place_ids = {p["id"] for p in pack_doc.get("places", [])}
	if actual_place_ids != expected_place_ids or len(actual_place_ids) != 87:
		print(f"\n[PLACES PACK FAIL] Place ID set mismatch: got {len(actual_place_ids)} places, expected 87")
		sys.exit(1)
	print(f"[PLACES PACK OK] places_pack_v1.json.gz verified ({len(actual_place_ids)} places, {len(game_pack_bytes)} bytes, sha256={actual_pack_sha}).\n")

	# Art Pipeline Test Suite (Item 31)
	art_pipeline_test_path = os.path.join(repo_root, "tools", "art_pipeline", "test_art_pipeline.py")
	if not os.path.exists(art_pipeline_test_path):
		print("\n[ART PIPELINE ERROR] Art pipeline test suite missing")
		sys.exit(1)
	print("=== Art Pipeline Test Suite ===")
	art_res = subprocess.run([sys.executable, "-I", art_pipeline_test_path], cwd=repo_root, stderr=subprocess.PIPE, text=True)
	sys.stderr.write(art_res.stderr)
	art_ran = re.search(r"^Ran (\d+) tests? in ", art_res.stderr, re.M)
	if art_res.returncode != 0 or art_ran is None:
		print("\n[ART PIPELINE TEST FAIL] Art pipeline unit tests failed.")
		sys.exit(1)
	print(f"[ART PIPELINE TESTS OK] {art_ran.group(1)} art pipeline tests passed.\n")

	# Trainer Pictures Check & Unit Test Suite (Item 232 / Decision 157)
	check_trainers_path = os.path.join(repo_root, "tools", "art_pipeline", "check_trainers.py")
	test_check_trainers_path = os.path.join(repo_root, "tools", "art_pipeline", "test_check_trainers.py")
	trainers_dir = os.path.join(game_dir, "assets", "original", "trainers")
	trainers_json_path = os.path.join(trainers_dir, "trainers.json")
	if not (os.path.exists(check_trainers_path) and os.path.exists(test_check_trainers_path) and os.path.exists(trainers_json_path)):
		print("\n[TRAINERS ERROR] Trainer checker, unit tests, or trainers.json missing")
		sys.exit(1)
	print("=== Trainer Pictures Check & Unit Tests (Item 232) ===")
	tr_chk_res = subprocess.run([sys.executable, "-I", check_trainers_path, trainers_json_path, trainers_dir], cwd=repo_root)
	if tr_chk_res.returncode != 0:
		print("\n[TRAINERS FAIL] Trainer pictures check failed.")
		sys.exit(1)
	tr_test_res = subprocess.run([sys.executable, "-I", test_check_trainers_path], cwd=repo_root, stderr=subprocess.PIPE, text=True)
	sys.stderr.write(tr_test_res.stderr)
	tr_ran = re.search(r"^Ran (\d+) tests? in ", tr_test_res.stderr, re.M)
	if tr_test_res.returncode != 0 or tr_ran is None:
		print("\n[TRAINER CHECKER TEST FAIL] Trainer checker unit tests failed.")
		sys.exit(1)
	print(f"[TRAINER CHECKER TESTS OK] {tr_ran.group(1)} trainer checker tests passed.\n")

	# Black/White Sprite & Gen 8 Data Pack Spike Test Suites (Items 10 & 29)
	bw_spike_test_path = os.path.join(repo_root, "tools", "rom_spike", "test_bw_sprite_spike.py")
	data_spike_test_path = os.path.join(repo_root, "tools", "rom_spike", "test_data_pack_spike.py")
	if not os.path.exists(bw_spike_test_path) or not os.path.exists(data_spike_test_path):
		print("\n[ROM/DATA SPIKE ERROR] ROM or Data Pack spike test suite missing")
		sys.exit(1)
	print("=== Black/White Sprite & Data Pack Spike Test Suite (Items 10 & 29) ===")
	bw_res = subprocess.run([sys.executable, "-I", bw_spike_test_path], cwd=repo_root)
	if bw_res.returncode != 0:
		print("\n[BW SPIKE TEST FAIL] tools/rom_spike/test_bw_sprite_spike.py failed.")
		sys.exit(1)
	dp_res = subprocess.run([sys.executable, "-I", data_spike_test_path], cwd=repo_root)
	if dp_res.returncode != 0:
		print("\n[DATA SPIKE TEST FAIL] tools/rom_spike/test_data_pack_spike.py failed.")
		sys.exit(1)
	print("[ROM & DATA SPIKE TESTS OK] Black/White sprite and Gen 8 data pack spike tests passed.\n")

	# Vendored GDExtension Integrity Check (Decision 7)
	print("=== Vendored GDExtension Integrity Check ===")
	check_vendored_checksums(game_dir)
	print("[VENDORED EXTENSION OK] All vendored files match VENDORED.sha256 exactly.\n")

	# Check for Godot executable via tools/godot.py to run runtime GDScript tests
	print(f"=== Game Runtime Test Suite (Headless Godot) ===")

	# F29 Runner-level snapshot: snapshot protected save files before first Godot invocation
	user_dir = get_godot_user_dir(os.path.join(game_dir, "project.godot"))
	pre_snap = snapshot_protected_files(user_dir)

	# 1. Harness self-test (TENTH_SPRING_HARNESS_SELFTEST=1 must exit 1 and report FAIL harness_selftest)
	print("Running harness self-test...")
	selftest_env = os.environ.copy()
	selftest_env["TENTH_SPRING_HARNESS_SELFTEST"] = "1"
	selftest_guarded = [
		sys.executable, "-I", godot_wrapper,
		"--memguard-step", "godot_selftest",
		"res://tests/test_main.tscn"
	]
	selftest_res = run_godot_step(
		"godot_selftest",
		selftest_guarded,
		cwd=repo_root,
		env=selftest_env,
		timeout_s=GODOT_STEP_TIMEOUT_S,
	)
	if selftest_res.timed_out:
		sys.exit(1)
	if selftest_res.returncode == 2 and "your Godot 4.3 binary" in ((selftest_res.stdout or "") + (selftest_res.stderr or "")):
		print("game runtime tests SKIPPED — Godot not installed; CI runs them\n")
	else:
		if selftest_res.returncode in (75, 76):
			print(selftest_res.stderr or selftest_res.stdout)
			sys.exit(selftest_res.returncode)
		selftest_out = (selftest_res.stdout or "") + (selftest_res.stderr or "")
		st_ok, st_err = check_selftest_output(selftest_res.returncode, selftest_out)
		if not st_ok:
			print(f"\n[HARNESS SELF-TEST FAILED] {st_err}:\n{selftest_out}")
			sys.exit(1)
		print("[HARNESS SELF-TEST OK] Harness successfully caught injected failure.\n")

		# 2. Pre-flight check: *_test.gd files on disk must match EXPECTED minus real_save_untouched
		tests_dir = os.path.join(game_dir, "tests")
		files_ok, files_err = check_test_files_match_expected(tests_dir, EXPECTED)
		if not files_ok:
			print(files_err)
			sys.exit(1)

		# 3. Main test suite in three parts (Item 224 / F199)
		print("Running main game test suite in three parts...")
		part_outputs = []
		all_passed_tests = set()
		for part_name, part_tests in GODOT_TEST_PARTS.items():
			if not part_tests:
				print(f"[TEST RUNNER FAIL] {part_name} has no tests")
				sys.exit(1)
			part_guarded = [
				sys.executable, "-I", godot_wrapper,
				"--memguard-step", "godot_tests",
				"res://tests/test_main.tscn",
				"--", f"--tests={','.join(part_tests)}",
			]
			part_res = run_godot_step(
				part_name,
				part_guarded,
				cwd=repo_root,
				timeout_s=GODOT_STEP_TIMEOUT_S,
			)
			if part_res.timed_out:
				sys.exit(1)
			if part_res.returncode in (75, 76):
				print(part_res.stderr or part_res.stdout)
				sys.exit(part_res.returncode)
			part_out = (part_res.stdout or "") + (part_res.stderr or "")
			print(part_out)

			part_ok, part_err = check_godot_part_output(
				part_name, part_tests, part_res.returncode, part_out
			)
			if not part_ok:
				print(part_err)
				sys.exit(1)

			part_outputs.append(part_out)
			all_passed_tests.update(parse_passed_tests(part_out))

		union_ok, union_err = check_parts_union(all_passed_tests, EXPECTED)
		if not union_ok:
			print(union_err)
			sys.exit(1)

		print(f"[ALL GAME TESTS PASS] All {len(EXPECTED)} expected tests passed.")
		print_slowest_tests("\n".join(part_outputs), count=5)
		print()

		# F29 Vacuity guard: after the run, assert <user dir>/test/ exists
		test_dir = os.path.join(user_dir, "test")
		if not os.path.isdir(test_dir):
			print(f"\n[REAL SAVE CHECK FAIL] computed Godot user dir is wrong: {user_dir}")
			sys.exit(1)

		# F29 Snapshot comparison: compare after the main run
		post_snap = snapshot_protected_files(user_dir)
		is_ci = os.environ.get("CI") == "true"
		for rel_file in PROTECTED_SAVE_FILES:
			pre_hash = pre_snap.get(rel_file)
			post_hash = post_snap.get(rel_file)
			if pre_hash != post_hash:
				print(f"\n[REAL SAVE CHECK FAIL] {rel_file} changed during the test run")
				sys.exit(1)
			if is_ci and post_hash is not None:
				print(f"\n[REAL SAVE CHECK FAIL] {rel_file} exists after the test run in CI")
				sys.exit(1)

		print(f"[REAL SAVE CHECK OK] Godot user dir verified: {user_dir} (test/ exists, protected files untouched)\n")

		# Item 95: Verify demo_import.py (--starter / --open / exit 2 on unknown id) and
		# Golden Invariant 2 (non_null_real_count == 0 across every test profile save created by the battery).
		demo_ci_dir = os.path.join(test_dir, "demo_ci")
		if os.path.isdir(demo_ci_dir):
			shutil.rmtree(demo_ci_dir)
		demo_import_script = os.path.join(repo_root, "tools", "demo_import.py")
		di_ok = subprocess.run(
			[
				sys.executable, "-I", demo_import_script,
				"--starter", "city:washington-dc",
				"--open", "site:yellowstone",
				"--demo-dir", "user://test/demo_ci",
			],
			cwd=repo_root,
			capture_output=True,
			text=True,
			timeout=120,
		)
		if di_ok.returncode in (75, 76):
			print(di_ok.stderr or di_ok.stdout)
			sys.exit(di_ok.returncode)
		if di_ok.returncode != 0:
			print(f"\n[DEMO IMPORT FAIL] demo_import.py exited {di_ok.returncode}:\n{di_ok.stdout}\n{di_ok.stderr}")
			sys.exit(1)
		di_bad = subprocess.run(
			[
				sys.executable, "-I", demo_import_script,
				"--starter", "city:washington-dc",
				"--open", "site:nowhere",
				"--demo-dir", "user://test/demo_ci",
			],
			cwd=repo_root,
			capture_output=True,
			text=True,
			timeout=120,
		)
		di_bad_out = (di_bad.stdout or "") + "\n" + (di_bad.stderr or "")
		if di_bad.returncode != 2 or "[FAIL] unknown place id: site:nowhere" not in di_bad_out:
			print(f"\n[DEMO IMPORT FAIL] Expected exit 2 with unknown place id message, got code {di_bad.returncode}:\n{di_bad_out}")
			sys.exit(1)
		import sqlite3 as _sqlite3
		demo_ci_db = os.path.join(demo_ci_dir, "tenth_spring.db")
		if not os.path.isfile(demo_ci_db):
			print(f"\n[DEMO IMPORT FAIL] Expected {demo_ci_db} to exist")
			sys.exit(1)
		con_ci = _sqlite3.connect(demo_ci_db)
		ci_distort = sorted(r[0] for r in con_ci.execute("SELECT place_id FROM distort_list;"))
		con_ci.close()
		if ci_distort != ["city:washington-dc", "site:yellowstone"]:
			print(f"\n[DEMO IMPORT FAIL] Expected distort_list ['city:washington-dc', 'site:yellowstone'], got {ci_distort}")
			sys.exit(1)
		print("[DEMO IMPORT OK] --starter city:washington-dc --open site:yellowstone verified; unknown id exits 2.\n")

		checked_dbs = 0
		non_null_real_count = 0
		for db_root, db_dirs, db_files in os.walk(test_dir):
			db_dirs[:] = [d for d in db_dirs if d != "map_data"]
			for dbf in sorted(db_files):
				if not dbf.endswith(".db"):
					continue
				dbp = os.path.join(db_root, dbf)
				con = _sqlite3.connect(dbp)
				cur = con.cursor()
				tables = [r[0] for r in cur.execute("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%';")]
				if "meta" not in tables or "visit_log" not in tables:
					con.close()
					continue
				checked_dbs += 1
				for t_name in tables:
					for col in cur.execute(f"PRAGMA table_info({t_name});"):
						if "REAL" in str(col[2]).upper():
							cnt = cur.execute(f"SELECT COUNT(*) FROM {t_name} WHERE {col[1]} IS NOT NULL;").fetchone()[0]
							if cnt > 0:
								print(f"\n[GOLDEN INVARIANT 2 VIOLATION] {dbp}: {t_name}.{col[1]} has {cnt} non-NULL REAL value(s)")
								non_null_real_count += cnt
				con.close()
		if checked_dbs < 1 or non_null_real_count != 0:
			print(f"\n[GOLDEN INVARIANT 2 FAIL] checked_dbs={checked_dbs}, non_null_real_count={non_null_real_count}")
			sys.exit(1)
		print(f"[GOLDEN INVARIANT 2 OK] checked {checked_dbs} test save(s), non_null_real_count=0\n")

	print(f"=== Tenth Spring GDScript Static Lint & Invariant Gate ===")
	print(f"Auditing GDScript codebase in {game_dir}...\n")

	gd_files = []
	for root, _, files in os.walk(game_dir):
		for f in files:
			if f.endswith('.gd'):
				gd_files.append(os.path.join(root, f))

	total_errors = 0
	for gdf in gd_files:
		rel_path = os.path.relpath(gdf, game_dir)
		errors = parse_gdscript(gdf)
		if errors:
			print(f"[LINT FAIL] {rel_path}:")
			for err in errors:
				print(f"  - {err}")
			total_errors += len(errors)
		else:
			print(f"[LINT OK]   {rel_path}")

	# Golden Invariant 1 check (Item 95 / Decision 86): Ensure reveal_engine.gd and
	# demo_import_server.gd never touch inventory, items, neighbourhood progress, or session tables.
	gi1_targets = [
		os.path.join(game_dir, "world", "reveal_engine.gd"),
		os.path.join(game_dir, "scenes", "demo_import_server.gd"),
	]
	forbidden = [
		"inventory_item", "base_state", "item_id", "qty",
		"neighbourhood_state", "collected_item", "opened_gate", "player_session",
		"pokemon_instance", "party_slot", "pokedex_entry", "battle_settings",
		"cleared_street_pokemon",
		"site_search_state", "cleared_interior", "quest_state", "journal_log",
		"key_item_flag", "place_familiarity", "bag_cache", "garden_plot",
		"waypost_bed_rest", "trip_progress",
		"grant_pokemon", "add_pokemon", "upsert_pokemon",
		"save_pokemon_instance", "add_to_party_or_box",
	]
	for gi1_path in gi1_targets:
		gi1_rel = os.path.relpath(gi1_path, game_dir)
		if not os.path.exists(gi1_path):
			print(f"\n[GOLDEN INVARIANT VIOLATION] Missing guarded file: {gi1_rel}")
			total_errors += 1
			continue
		with open(gi1_path, 'r', encoding='utf-8') as f:
			content = f.read()
		for token in forbidden:
			if token in content:
				print(f"\n[GOLDEN INVARIANT VIOLATION] {gi1_rel} contains illegal token '{token}'")
				total_errors += 1

	# F19 Static Rule: Ensure db.gd has no lines combining SQL keywords and string formatting/concatenation
	db_gd_path = os.path.join(game_dir, "autoloads", "db.gd")
	if os.path.exists(db_gd_path):
		with open(db_gd_path, 'r', encoding='utf-8') as f:
			db_lines = f.readlines()
		sql_keywords = ["INSERT", "UPDATE", "DELETE", "SELECT", "CREATE"]
		for idx, line in enumerate(db_lines, 1):
			has_kw = any(kw in line for kw in sql_keywords)
			has_interp = ("%" in line) or ('" +' in line) or ('"+"' in line)
			if has_kw and has_interp:
				print(f"\n[F19 SQL INJECTION HAZARD] Line {idx} in db.gd contains SQL keyword and string formatting/concatenation:")
				print(f"  {line.strip()}")
				total_errors += 1

	# F42 Static Rule: Forbid private projection constants outside game/world/grid.gd
	grid_gd_rel = os.path.join("world", "grid.gd")
	forbidden_proj = ["111000", "111320", "METERS_PER_DEGREE"]
	for gdf in gd_files:
		rel_path = os.path.relpath(gdf, game_dir)
		if rel_path == grid_gd_rel:
			continue
		with open(gdf, 'r', encoding='utf-8') as f:
			content = f.read()
		for token in forbidden_proj:
			if token in content:
				print(f"\n[LINT FAIL] {rel_path}: private projection constant — use res://world/grid.gd (F42)")
				total_errors += 1
				break

	# Item 10 (Decision 13 = C) Static Rule: Forbid HTTPRequest / HTTPClient outside world/region_import/map_fetcher.gd
	map_fetcher_rel = os.path.join("world", "region_import", "map_fetcher.gd")
	forbidden_http = ["HTTPRequest", "HTTPClient"]
	for gdf in gd_files:
		rel_path = os.path.relpath(gdf, game_dir)
		if rel_path == map_fetcher_rel:
			continue
		with open(gdf, 'r', encoding='utf-8') as f:
			content = f.read()
		for token in forbidden_http:
			if token in content:
				print(f"\n[LINT FAIL] {rel_path}: HTTP class '{token}' forbidden outside {map_fetcher_rel} (Item 10)")
				total_errors += 1
				break

	# Item 23 (F57) Static Rule: Fail if any file in tools/ or game/ other than tools/godot.py
	# passes ("--path", "game") or reads GODOT_BIN directly.
	path_game_re = re.compile(r'["\']--path["\']\s*,\s*["\']game["\']')
	forbidden_bin_var = "GODOT_" + "BIN"
	godot_wrapper_real = os.path.realpath(godot_wrapper)
	self_real = os.path.realpath(__file__)
	for py_root in (os.path.join(repo_root, "tools"), game_dir):
		for root, _, files in os.walk(py_root):
			for f in sorted(files):
				if not f.endswith(".py"):
					continue
				py_full = os.path.join(root, f)
				if os.path.realpath(py_full) == godot_wrapper_real:
					continue
				rel_py = os.path.relpath(py_full, repo_root)
				with open(py_full, "r", encoding="utf-8") as pf:
					py_text = pf.read()
				if os.path.realpath(py_full) != self_real and path_game_re.search(py_text):
					print(f"\n[LINT FAIL] {rel_py}: direct --path game launch forbidden outside tools/godot.py (F57)")
					total_errors += 1
				for line_no, py_line in enumerate(py_text.splitlines(), 1):
					code_part = py_line.split("#", 1)[0]
					if forbidden_bin_var in code_part:
						print(f"\n[LINT FAIL] {rel_py}:{line_no}: direct {forbidden_bin_var} reference forbidden outside tools/godot.py (F57)")
						total_errors += 1
						break

	# Item 81 (F101) Static Rule: No player-facing string under game/ may mention "Phase", "later phase",
	# or raw place/area/interior IDs (city:, hood:, camp:, route:, dc:).
	f101_forbidden_re = re.compile(r'\bPhase\b|later phase|\b(?:city|hood|camp|route|dc):[a-z0-9_-]+', re.IGNORECASE)
	ui_line_markers = ("open_dialogue(", "show_toast(", "show_banner(", ".text =", ".tooltip_text =")
	for gdf in gd_files:
		rel_path = os.path.relpath(gdf, game_dir)
		with open(gdf, "r", encoding="utf-8") as gf:
			for line_no, raw_line in enumerate(gf, 1):
				stripped = raw_line.strip()
				if stripped.startswith("#"):
					continue
				code_part = raw_line.split("#", 1)[0]
				if not any(m in code_part for m in ui_line_markers):
					continue
				for lit in re.findall(r'"([^"]*)"', code_part):
					if f101_forbidden_re.search(lit):
						print(f"\n[LINT FAIL] {rel_path}:{line_no}: player-facing string violates F101: {lit!r}")
						total_errors += 1
	for root, _, files in os.walk(game_dir):
		if os.path.basename(root) == "tests":
			continue
		for fn in sorted(files):
			if fn.endswith(".tscn"):
				tp = os.path.join(root, fn)
				rel_tp = os.path.relpath(tp, game_dir)
				with open(tp, "r", encoding="utf-8") as tf:
					for line_no, raw_line in enumerate(tf, 1):
						s = raw_line.strip()
						if s.startswith("text = \"") or s.startswith("tooltip_text = \""):
							for lit in re.findall(r'"([^"]*)"', s):
								if f101_forbidden_re.search(lit):
									print(f"\n[LINT FAIL] {rel_tp}:{line_no}: scene text violates F101: {lit!r}")
									total_errors += 1
	data_dir = os.path.join(game_dir, "data")
	if os.path.isdir(data_dir):
		import json as _json
		for root, _, files in os.walk(data_dir):
			for fn in sorted(files):
				if not fn.endswith(".json"):
					continue
				jp = os.path.join(root, fn)
				rel_jp = os.path.relpath(jp, game_dir)
				with open(jp, "r", encoding="utf-8") as jf:
					jd = _json.load(jf)
				texts_to_check = []
				if isinstance(jd, dict):
					for k in ("title", "name"):
						if isinstance(jd.get(k), str):
							texts_to_check.append((k, jd[k]))
					for sg in jd.get("signs", []) if isinstance(jd.get("signs"), list) else []:
						if isinstance(sg, dict) and isinstance(sg.get("text"), str):
							texts_to_check.append(("sign.text", sg["text"]))
					for pe in jd.get("people", []) if isinstance(jd.get("people"), list) else []:
						if isinstance(pe, dict):
							for ln in pe.get("lines", []) if isinstance(pe.get("lines"), list) else []:
								if isinstance(ln, str):
									texts_to_check.append(("person.line", ln))
					for hi in jd.get("hidden_items", []) if isinstance(jd.get("hidden_items"), list) else []:
						if isinstance(hi, dict) and isinstance(hi.get("note"), str):
							texts_to_check.append(("hidden.note", hi["note"]))
					for fl in jd.get("floors", []) if isinstance(jd.get("floors"), list) else []:
						if isinstance(fl, dict):
							if isinstance(fl.get("label"), str):
								texts_to_check.append(("floor.label", fl["label"]))
							for sg in fl.get("signs", []) if isinstance(fl.get("signs"), list) else []:
								if isinstance(sg, dict) and isinstance(sg.get("text"), str):
									texts_to_check.append(("floor.sign", sg["text"]))
							for pe in fl.get("npcs", []) if isinstance(fl.get("npcs"), list) else []:
								if isinstance(pe, dict):
									for fld in ("text", "lines", "field_kit_lines"):
										for ln in pe.get(fld, []) if isinstance(pe.get(fld), list) else []:
											if isinstance(ln, str):
												texts_to_check.append((f"floor.npc.{fld}", ln))
									if isinstance(pe.get("tool_line"), str):
										texts_to_check.append(("floor.npc.tool_line", pe["tool_line"]))
					# Item 165a: scan quest & camp-growth player-facing strings under game/data/quests/
					if os.path.sep + "quests" + os.path.sep in jp or os.path.sep + "lore" + os.path.sep in jp:
						_q_keys = {
							"summary", "objective", "line", "text", "prompt_text", "wrong_spot_line",
							"wrong_time_line", "wrong_line", "complete_line", "ok_line", "early_line",
							"late_line", "already_line", "progress_line", "end_line_gap", "end_line_door",
							"end_line_time", "start_lines", "start_wrong_time_lines", "reminder_lines",
							"completed_lines", "advance_lines", "wrong_time_lines", "pass_lines", "fail_lines",
							"intro_lines", "decline_lines", "win_lines", "after_win_lines", "not_yet_lines",
							"restart_lines", "reward_lines", "first_lines", "after_lines", "lines",
							"paragraphs", "dialogue_pages", "completion_title", "completion_text", "spot_label", "rule",
						}
						def _walk_quest_text(obj, prefix):
							if isinstance(obj, dict):
								for dk, dv in obj.items():
									if dk in _q_keys:
										if isinstance(dv, str):
											texts_to_check.append((f"{prefix}.{dk}", dv))
										elif isinstance(dv, list):
											for item in dv:
												if isinstance(item, str):
													texts_to_check.append((f"{prefix}.{dk}", item))
									else:
										_walk_quest_text(dv, f"{prefix}.{dk}")
							elif isinstance(obj, list):
								for idx, item in enumerate(obj):
									_walk_quest_text(item, f"{prefix}[{idx}]")
						_walk_quest_text(jd, "quest")
				for fld, val in texts_to_check:
					if f101_forbidden_re.search(val):
						print(f"\n[LINT FAIL] {rel_jp} ({fld}): data text violates F101: {val!r}")
						total_errors += 1

	if total_errors > 0:
		print(f"\nStatic lint failed with {total_errors} error(s).")
		sys.exit(1)

	print("\nStatic lint passed. Golden Invariant 1 static capability guard intact.")

if __name__ == '__main__':
	main()
