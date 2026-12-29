extends Node

# screenshot_args_test.gd — Screenshot Mode Argument Parsing & Refusal Verification (Item 3)
# Contract: docs/implementation_plan_world_generation.md §7.4 & docs/agent_execution_guide.md §6

const ScreenshotConfig := preload("res://scripts/screenshot_config.gd")

func run_test() -> bool:
	var repo_root := ProjectSettings.globalize_path("res://").simplify_path().get_base_dir()

	# 1. Refusal 1: Headless refusal (§7.4 rule 2)
	# "--headless" with a valid outside-repo path must exit 2 with "[FAIL] screenshots need a window"
	var r_headless: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/test.png"], true, repo_root)
	if r_headless.get("ok", true) != false:
		push_error("Headless test failed: expected ok=false, got true")
		return false
	if r_headless.get("exit_code", 0) != 2:
		push_error("Headless test failed: expected exit_code=2, got %d" % r_headless.get("exit_code", 0))
		return false
	if r_headless.get("error", "") != "[FAIL] screenshots need a window":
		push_error("Headless test failed: unexpected error '%s'" % r_headless.get("error", ""))
		return false

	# 2. Refusal 2: Unknown zoom (§7.4 rule 2)
	# Unknown zoom must exit 2 with "[FAIL] unsupported zoom <z>"
	var r_zoom_0: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/test.png", "--zoom=0"], false, repo_root)
	if r_zoom_0.get("ok", true) != false or r_zoom_0.get("exit_code", 0) != 2 or r_zoom_0.get("error", "") != "[FAIL] unsupported zoom 0":
		push_error("Unknown zoom 0 test failed: %s" % str(r_zoom_0))
		return false

	var r_zoom_4: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/test.png", "--zoom=4"], false, repo_root)
	if r_zoom_4.get("ok", true) != false or r_zoom_4.get("exit_code", 0) != 2 or r_zoom_4.get("error", "") != "[FAIL] unsupported zoom 4":
		push_error("Unknown zoom 4 test failed: %s" % str(r_zoom_4))
		return false

	var r_zoom_xyz: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/test.png", "--zoom=xyz"], false, repo_root)
	if r_zoom_xyz.get("ok", true) != false or r_zoom_xyz.get("exit_code", 0) != 2 or r_zoom_xyz.get("error", "") != "[FAIL] unsupported zoom xyz":
		push_error("Unknown zoom xyz test failed: %s" % str(r_zoom_xyz))
		return false

	# 3. Refusal 3: In-repo path (§7.4 rule 2)
	# Absolute path inside repo must exit 2 with "[FAIL] screenshot path must be outside the repository"
	var in_repo_abs := repo_root.path_join("shot.png")
	var r_in_repo: Dictionary = ScreenshotConfig.parse_args(["--screenshot=" + in_repo_abs], false, repo_root)
	if r_in_repo.get("ok", true) != false or r_in_repo.get("exit_code", 0) != 2 or r_in_repo.get("error", "") != "[FAIL] screenshot path must be outside the repository":
		push_error("In-repo absolute path test failed: %s" % str(r_in_repo))
		return false

	# res:// path inside repo
	var r_res: Dictionary = ScreenshotConfig.parse_args(["--screenshot=res://shot.png"], false, repo_root)
	if r_res.get("ok", true) != false or r_res.get("exit_code", 0) != 2 or r_res.get("error", "") != "[FAIL] screenshot path must be outside the repository":
		push_error("In-repo res:// path test failed: %s" % str(r_res))
		return false

	# Subdirectory inside repo
	var in_repo_sub := repo_root.path_join("game/tests/fixtures/shot.png")
	var r_in_sub: Dictionary = ScreenshotConfig.parse_args(["--screenshot=" + in_repo_sub], false, repo_root)
	if r_in_sub.get("ok", true) != false or r_in_sub.get("exit_code", 0) != 2 or r_in_sub.get("error", "") != "[FAIL] screenshot path must be outside the repository":
		push_error("In-repo subpath test failed: %s" % str(r_in_sub))
		return false

	# Non-.png extension
	var r_txt: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/shot.txt"], false, repo_root)
	if r_txt.get("ok", true) != false or r_txt.get("exit_code", 0) != 2 or r_txt.get("error", "") != "[FAIL] screenshot path must be outside the repository":
		push_error("Non-.png extension test failed: %s" % str(r_txt))
		return false

	# 4. Refusal 4: Unsupported focus (§10.6 rule 1)
	var r_focus_bad: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--focus=invalid"], false, repo_root)
	if r_focus_bad.get("ok", true) != false or r_focus_bad.get("exit_code", 0) != 2 or r_focus_bad.get("error", "") != "[FAIL] unsupported focus invalid":
		push_error("Unsupported focus test failed: %s" % str(r_focus_bad))
		return false

	var r_focus_random: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--focus=center"], false, repo_root)
	if r_focus_random.get("ok", true) != false or r_focus_random.get("exit_code", 0) != 2 or r_focus_random.get("error", "") != "[FAIL] unsupported focus center":
		push_error("Unsupported focus test failed: %s" % str(r_focus_random))
		return false

	# 4b. Refusal 5: Unsupported screen
	var r_screen_bad: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--screen=invalid"], false, repo_root)
	if r_screen_bad.get("ok", true) != false or r_screen_bad.get("exit_code", 0) != 2 or r_screen_bad.get("error", "") != "[FAIL] unsupported screen invalid":
		push_error("Unsupported screen test failed: %s" % str(r_screen_bad))
		return false

	# 5. Valid Arguments & Defaults
	var r_valid: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--zoom=2", "--frames=15", "--focus=most_buildings"], false, repo_root)
	if not r_valid.get("ok", false) or not r_valid.get("is_screenshot", false):
		push_error("Valid config test failed: %s" % str(r_valid))
		return false
	if r_valid.get("screenshot_path", "") != "/tmp/out_test.png" or r_valid.get("zoom", 0) != 2 or r_valid.get("frames", 0) != 15 or r_valid.get("focus", "") != "most_buildings":
		push_error("Valid config values mismatch: %s" % str(r_valid))
		return false

	var r_mv: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--focus=most_visited"], false, repo_root)
	if not r_mv.get("ok", false) or r_mv.get("focus", "") != "most_visited":
		push_error("most_visited config test failed: %s" % str(r_mv))
		return false

	var r_waypost: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--focus=waypost"], false, repo_root)
	if not r_waypost.get("ok", false) or r_waypost.get("focus", "") != "waypost":
		push_error("waypost config test failed: %s" % str(r_waypost))
		return false

	var r_landmark: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--focus=landmark"], false, repo_root)
	if not r_landmark.get("ok", false) or r_landmark.get("focus", "") != "landmark":
		push_error("landmark config test failed: %s" % str(r_landmark))
		return false

	var r_far_buildings: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--focus=far_buildings"], false, repo_root)
	if not r_far_buildings.get("ok", false) or r_far_buildings.get("focus", "") != "far_buildings":
		push_error("far_buildings config test failed: %s" % str(r_far_buildings))
		return false

	var r_town_map: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--screen=town_map"], false, repo_root)
	if not r_town_map.get("ok", false) or r_town_map.get("screen", "") != "town_map":
		push_error("town_map config test failed: %s" % str(r_town_map))
		return false

	var r_board: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--screen=board"], false, repo_root)
	if not r_board.get("ok", false) or r_board.get("screen", "") != "board":
		push_error("board screen config test failed: %s" % str(r_board))
		return false

	# Default zoom=1, frames=10, focus=most_visited, timeout=120 (Item 25b)
	var r_default: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png"], false, repo_root)
	if not r_default.get("ok", false) or r_default.get("zoom", 0) != 1 or r_default.get("frames", 0) != 10 or r_default.get("focus", "") != "most_visited" or r_default.get("timeout", 0) != 120:
		push_error("Default config values mismatch: %s" % str(r_default))
		return false

	# --timeout=N is the harness's give-up time in seconds; zero, negative, and non-numeric values keep the default.
	var r_timeout: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--timeout=45"], false, repo_root)
	if not r_timeout.get("ok", false) or r_timeout.get("timeout", 0) != 45:
		push_error("--timeout=45 config test failed: %s" % str(r_timeout))
		return false
	for bad_timeout in ["--timeout=0", "--timeout=-5", "--timeout=abc", "--timeout="]:
		var r_bad_timeout: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", bad_timeout], false, repo_root)
		if not r_bad_timeout.get("ok", false) or r_bad_timeout.get("timeout", 0) != 120:
			push_error("%s should keep the default timeout of 120: %s" % [bad_timeout, str(r_bad_timeout)])
			return false

	# Non-screenshot execution
	var r_none: Dictionary = ScreenshotConfig.parse_args(["--demo"], false, repo_root)
	if not r_none.get("ok", false) or r_none.get("is_screenshot", true) != false:
		push_error("Non-screenshot test failed: %s" % str(r_none))
		return false

	# 6. Item 48b (§4.3 & standing constraint 22): zoom 0.5 and --area demo-only & roster validation
	var r_z05: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--zoom=0.5"], false, repo_root)
	if not r_z05.get("ok", false) or not is_equal_approx(float(r_z05.get("zoom", 0.0)), 0.5):
		push_error("Zoom 0.5 config test failed: %s" % str(r_z05))
		return false

	var r_area_no_demo: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--area=camp:washington-dc"], false, repo_root)
	if r_area_no_demo.get("ok", true) != false or r_area_no_demo.get("exit_code", 0) != 2 or r_area_no_demo.get("error", "") != "[FAIL] --area needs --demo":
		push_error("--area without --demo failed: %s" % str(r_area_no_demo))
		return false

	var r_area_no_shot_no_demo: Dictionary = ScreenshotConfig.parse_args(["--area=camp:washington-dc"], false, repo_root)
	if r_area_no_shot_no_demo.get("ok", true) != false or r_area_no_shot_no_demo.get("exit_code", 0) != 2 or r_area_no_shot_no_demo.get("error", "") != "[FAIL] --area needs --demo":
		push_error("--area without --screenshot and without --demo failed: %s" % str(r_area_no_shot_no_demo))
		return false

	var r_area_unknown: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--area=hood:washington-dc:unknown"], false, repo_root)
	if r_area_unknown.get("ok", true) != false or r_area_unknown.get("exit_code", 0) != 2 or r_area_unknown.get("error", "") != "[FAIL] unknown area hood:washington-dc:unknown":
		push_error("--area unknown id failed: %s" % str(r_area_unknown))
		return false

	var r_focus_area_bare: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--focus=area"], false, repo_root)
	if r_focus_area_bare.get("ok", true) != false or r_focus_area_bare.get("exit_code", 0) != 2 or r_focus_area_bare.get("error", "") != "[FAIL] unsupported focus area":
		push_error("--focus=area without --area failed: %s" % str(r_focus_area_bare))
		return false

	var r_area_ok: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--area=camp:washington-dc", "--zoom=0.5"], false, repo_root)
	if not r_area_ok.get("ok", false) or r_area_ok.get("focus", "") != "area" or r_area_ok.get("area", "") != "camp:washington-dc" or not is_equal_approx(float(r_area_ok.get("zoom", 0.0)), 0.5):
		push_error("Valid --area config test failed: %s" % str(r_area_ok))
		return false

	# 7. Item 53 (§10.11, §10.12): --zoom=0.25 and --screen=city (demo-only)
	var r_z025: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--zoom=0.25"], false, repo_root)
	if not r_z025.get("ok", false) or not is_equal_approx(float(r_z025.get("zoom", 0.0)), 0.25):
		push_error("Zoom 0.25 config test failed: %s" % str(r_z025))
		return false

	var r_city_no_demo: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--screen=city"], false, repo_root)
	if r_city_no_demo.get("ok", true) != false or r_city_no_demo.get("exit_code", 0) != 2 or r_city_no_demo.get("error", "") != "[FAIL] --screen=city needs --demo":
		push_error("--screen=city without --demo failed: %s" % str(r_city_no_demo))
		return false

	var r_city_ok: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--screen=city"], false, repo_root)
	if not r_city_ok.get("ok", false) or r_city_ok.get("screen", "") != "city":
		push_error("Valid --screen=city config test failed: %s" % str(r_city_ok))
		return false

	# 8. Item 57 (§11.3 D & standing constraint 22): --interior and --floor demo-only & bounds validation
	var r_int_no_demo: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--interior=res://tests/fixtures/interior_fixture.json"], false, repo_root)
	if r_int_no_demo.get("ok", true) != false or r_int_no_demo.get("exit_code", 0) != 2 or r_int_no_demo.get("error", "") != "[FAIL] --interior needs --demo":
		push_error("--interior without --demo failed: %s" % str(r_int_no_demo))
		return false

	var r_floor_no_int: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--floor=0"], false, repo_root)
	if r_floor_no_int.get("ok", true) != false or r_floor_no_int.get("exit_code", 0) != 2 or r_floor_no_int.get("error", "") != "[FAIL] --floor needs --interior":
		push_error("--floor without --interior failed: %s" % str(r_floor_no_int))
		return false

	var r_int_unknown: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--interior=dc:nonexistent-room"], false, repo_root)
	if r_int_unknown.get("ok", true) != false or r_int_unknown.get("exit_code", 0) != 2 or r_int_unknown.get("error", "") != "[FAIL] unknown interior dc:nonexistent-room":
		push_error("--interior unknown id failed: %s" % str(r_int_unknown))
		return false

	var r_floor_bad: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--interior=res://tests/fixtures/interior_fixture.json", "--floor=5"], false, repo_root)
	if r_floor_bad.get("ok", true) != false or r_floor_bad.get("exit_code", 0) != 2 or r_floor_bad.get("error", "") != "[FAIL] unknown floor 5":
		push_error("--floor out of range failed: %s" % str(r_floor_bad))
		return false

	var r_int_ok: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--interior=res://tests/fixtures/interior_fixture.json", "--floor=1"], false, repo_root)
	if not r_int_ok.get("ok", false) or r_int_ok.get("interior", "") != "res://tests/fixtures/interior_fixture.json" or int(r_int_ok.get("floor", -1)) != 1:
		push_error("Valid --interior --floor=1 config test failed: %s" % str(r_int_ok))
		return false

	# 9. Item 61: --interior-view and --interior-fallback validation
	var r_iv_no_int: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--interior-view=door"], false, repo_root)
	if r_iv_no_int.get("ok", true) != false or r_iv_no_int.get("exit_code", 0) != 2 or r_iv_no_int.get("error", "") != "[FAIL] --interior-view needs --interior":
		push_error("--interior-view without --interior failed: %s" % str(r_iv_no_int))
		return false

	var r_iv_bad: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--interior=res://tests/fixtures/interior_fixture.json", "--interior-view=bad"], false, repo_root)
	if r_iv_bad.get("ok", true) != false or r_iv_bad.get("exit_code", 0) != 2 or r_iv_bad.get("error", "") != "[FAIL] unsupported interior-view bad":
		push_error("--interior-view=bad refusal failed: %s" % str(r_iv_bad))
		return false

	var r_iv_ok: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--interior=res://tests/fixtures/interior_fixture.json", "--floor=0", "--interior-view=door", "--interior-fallback"], false, repo_root)
	if not r_iv_ok.get("ok", false) or r_iv_ok.get("interior_view", "") != "door" or not bool(r_iv_ok.get("interior_fallback", false)):
		push_error("Valid --interior-view=door --interior-fallback test failed: %s" % str(r_iv_ok))
		return false

	# 10. Item 62: --tile and --no-rom parsing and validation
	var r_tile_no_area: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--tile=31,25"], false, repo_root)
	if r_tile_no_area.get("ok", true) != false or r_tile_no_area.get("error", "") != "[FAIL] --tile needs --area":
		push_error("--tile without --area failed: %s" % str(r_tile_no_area))
		return false

	var r_tile_bad: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--area=camp:washington-dc", "--tile=bad"], false, repo_root)
	if r_tile_bad.get("ok", true) != false or r_tile_bad.get("error", "") != "[FAIL] invalid --tile bad":
		push_error("--tile=bad refusal failed: %s" % str(r_tile_bad))
		return false

	var r_tile_ok: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--area=camp:washington-dc", "--tile=31,25", "--no-rom"], false, repo_root)
	if not r_tile_ok.get("ok", false) or not bool(r_tile_ok.get("has_tile", false)) or r_tile_ok.get("tile", Vector2i.ZERO) != Vector2i(31, 25) or not bool(r_tile_ok.get("no_rom", false)):
		push_error("Valid --tile=31,25 --no-rom test failed: %s" % str(r_tile_ok))
		return false

	# 11. Item 100 (F123 & standing constraint 22): --screen=hub is demo-only
	var r_hub_no_demo: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--screen=hub"], false, repo_root)
	if r_hub_no_demo.get("ok", true) != false or r_hub_no_demo.get("exit_code", 0) != 2 or r_hub_no_demo.get("error", "") != "[FAIL] --screen=hub needs --demo":
		push_error("--screen=hub without --demo failed: %s" % str(r_hub_no_demo))
		return false

	var r_hub_ok: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--screen=hub"], false, repo_root)
	if not r_hub_ok.get("ok", false) or r_hub_ok.get("screen", "") != "hub":
		push_error("Valid --screen=hub config test failed: %s" % str(r_hub_ok))
		return false

	# 12. Decision 170: the first screens are demo-only too
	for first in ["title", "opening", "home_pick"]:
		var r_no: Dictionary = ScreenshotConfig.parse_args(["--screenshot=/tmp/out_test.png", "--screen=" + first], false, repo_root)
		var r_yes: Dictionary = ScreenshotConfig.parse_args(["--demo", "--screenshot=/tmp/out_test.png", "--screen=" + first], false, repo_root)
		if bool(r_no.get("ok", true)) or int(r_no.get("exit_code", 0)) != 2 or str(r_no.get("error", "")) != "[FAIL] --screen=%s needs --demo" % first:
			push_error("--screen=%s without --demo failed: %s" % [first, str(r_no)])
			return false
		if not bool(r_yes.get("ok", false)) or str(r_yes.get("screen", "")) != first:
			push_error("Valid --screen=%s config test failed: %s" % [first, str(r_yes)])
			return false

	print("screenshot_args_test checks passed")
	return true
