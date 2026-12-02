extends Node

# Unit & Integration test for ProfilePaths and Demo Profile Isolation
# Contract: docs/implementation_plan_world_generation.md §1 & docs/agent_execution_guide.md §6.1

const ProfilePaths := preload("res://scripts/profile_paths.gd")

func run_test() -> bool:
	# ---------------------------------------------------------
	# 1. Row 1: Default Production (no demo args)
	# ---------------------------------------------------------
	var r1 = ProfilePaths.resolve([])
	if not r1.ok or r1.is_demo != false or r1.error != "":
		push_error("Row 1 failed: expected ok=true, is_demo=false, error='', got: %s" % str(r1))
		return false
	if r1.db_path != "user://tenth_spring.db" or r1.db_tmp_path != "user://tenth_spring.db.tmp" or r1.get("map_data_dir", "") != "user://map_data":
		push_error("Row 1 failed: incorrect paths: %s" % str(r1))
		return false

	var r1_extra = ProfilePaths.resolve(["--fullscreen", "--verbose"])
	if not r1_extra.ok or r1_extra.is_demo != false or r1_extra.db_path != "user://tenth_spring.db" or r1_extra.get("map_data_dir", "") != "user://map_data":
		push_error("Row 1 with extra args failed: %s" % str(r1_extra))
		return false

	# ---------------------------------------------------------
	# 2. Row 2: Default Demo (--demo)
	# ---------------------------------------------------------
	var r2 = ProfilePaths.resolve(["--demo"])
	if not r2.ok or r2.is_demo != true or r2.error != "":
		push_error("Row 2 failed: expected ok=true, is_demo=true, error='', got: %s" % str(r2))
		return false
	if r2.db_path != "user://demo/tenth_spring.db" or r2.db_tmp_path != "user://demo/tenth_spring.db.tmp" or r2.get("map_data_dir", "") != "user://demo/map_data":
		push_error("Row 2 failed: incorrect paths: %s" % str(r2))
		return false

	# ---------------------------------------------------------
	# 3. Row 3: Custom Demo Dir (--demo-dir <path>)
	# ---------------------------------------------------------
	var r3 = ProfilePaths.resolve(["--demo-dir", "user://test/demo"])
	if not r3.ok or r3.is_demo != true or r3.error != "":
		push_error("Row 3 failed: expected ok=true, is_demo=true, error='', got: %s" % str(r3))
		return false
	if r3.db_path != "user://test/demo/tenth_spring.db" or r3.db_tmp_path != "user://test/demo/tenth_spring.db.tmp" or r3.get("map_data_dir", "") != "user://test/demo/map_data":
		push_error("Row 3 failed: incorrect paths: %s" % str(r3))
		return false

	var r3_eq = ProfilePaths.resolve(["--demo", "--demo-dir=user://test/demo"])
	if not r3_eq.ok or r3_eq.is_demo != true or r3_eq.db_path != "user://test/demo/tenth_spring.db":
		push_error("Row 3 with --demo-dir=path failed: %s" % str(r3_eq))
		return false

	# ---------------------------------------------------------
	# 4. Row 4: Refusal Row (Falsifying test)
	# ---------------------------------------------------------
	# Must refuse root user:// collision with verbatim error
	var r4_root = ProfilePaths.resolve(["--demo-dir", "user://"])
	if r4_root.ok != false:
		push_error("Row 4 failed: expected ok=false for root user://, got ok=true")
		return false
	if r4_root.error != "demo directory cannot collide with primary save path":
		push_error("Row 4 failed: verbatim error mismatch. Expected 'demo directory cannot collide with primary save path', got '%s'" % r4_root.error)
		return false

	# Must refuse missing argument for --demo-dir with verbatim error
	var r4_missing = ProfilePaths.resolve(["--demo-dir"])
	if r4_missing.ok != false:
		push_error("Row 4 failed: expected ok=false for missing --demo-dir argument, got ok=true")
		return false
	if r4_missing.error != "missing argument for --demo-dir":
		push_error("Row 4 failed: verbatim error mismatch for missing argument. Got '%s'" % r4_missing.error)
		return false

	# ---------------------------------------------------------
	# 5. Integration Case (§1.3): Complete Save Isolation
	# ---------------------------------------------------------
	var integ_dir = "user://test/demo_profile_integ"
	var integ_db = integ_dir + "/tenth_spring.db"

	# Cleanup test directory before start
	_cleanup_dir(integ_dir)

	var orig_db_path = DB.DB_PATH
	var orig_tmp_path = DB.DB_TMP_PATH
	var pre_real_exists = FileAccess.file_exists("user://tenth_spring.db")
	var pre_real_sha = FileAccess.get_sha256("user://tenth_spring.db") if pre_real_exists else ""

	var p = ProfilePaths.resolve(["--demo-dir", integ_dir])
	if not p.ok:
		push_error("Integration test: resolve failed: %s" % p.error)
		return false

	DB.configure_paths(p.db_path, p.db_tmp_path)
	DB.init_db()

	# Insert synthetic record into demo profile (NULL coordinates per Golden Invariant 2)
	var ok_insert = DB.insert_visit_log({
		"peer_id": "test_peer_1",
		"seq": 1,
		"place_id": "city:washington-dc",
		"lat": null,
		"lon": null,
		"started_at": 1000,
		"dwell_seconds": 0,
		"kind": "home"
	})
	if not ok_insert:
		push_error("Integration test: failed to insert synthetic visit into demo db")
		DB.close()
		DB.configure_paths(orig_db_path, orig_tmp_path)
		return false

	DB.close()

	# Assertions: demo DB exists in demo dir
	if not FileAccess.file_exists(integ_db):
		push_error("Integration test: expected demo db at %s, but file does not exist" % integ_db)
		DB.configure_paths(orig_db_path, orig_tmp_path)
		return false

	# Assertions: real save was NOT created or modified
	var post_real_exists = FileAccess.file_exists("user://tenth_spring.db")
	var post_real_sha = FileAccess.get_sha256("user://tenth_spring.db") if post_real_exists else ""
	if pre_real_exists != post_real_exists or pre_real_sha != post_real_sha:
		push_error("Integration test VIOLATION: real save user://tenth_spring.db was created or modified!")
		DB.configure_paths(orig_db_path, orig_tmp_path)
		return false

	# Cleanup test directory and restore paths
	_cleanup_dir(integ_dir)
	DB.configure_paths(orig_db_path, orig_tmp_path)

	# ---------------------------------------------------------
	# 6. Item 121 (F133): Pure test-invocation detection & main.gd guard order
	# ---------------------------------------------------------
	if not _check_f133_test_invocation_guard():
		return false

	return true


func _check_f133_test_invocation_guard() -> bool:
	var pp_scr: GDScript = ProfilePaths
	var has_fn: bool = pp_scr.get_script_method_list().any(
		func(m: Dictionary) -> bool: return str(m.get("name", "")) == "is_test_invocation"
	)
	if not has_fn:
		push_error("F133 failed: ProfilePaths missing static method is_test_invocation")
		return false

	var cmap: Dictionary = pp_scr.get_script_constant_map()
	var exp_err: String = "[FAIL] refused: test arguments on the real save (F133)"
	if str(cmap.get("ERR_TEST_ARGS_ON_REAL_SAVE", "")) != exp_err:
		push_error("F133 failed: ProfilePaths.ERR_TEST_ARGS_ON_REAL_SAVE expected '%s', got '%s'" % [exp_err, str(cmap.get("ERR_TEST_ARGS_ON_REAL_SAVE", ""))])
		return false

	# Pure arrays that MUST be detected as test/harness invocations (returns true)
	var must_match: Array = [
		PackedStringArray(["--script", "res://tools/check.gd"]),
		PackedStringArray(["-s", "res://tools/check.gd"]),
		PackedStringArray(["--script=res://tools/check.gd"]),
		PackedStringArray(["--only", "battle_parity_test"]),
		PackedStringArray(["--only=battle_parity_test"]),
		PackedStringArray(["res://tests/test_main.tscn"]),
		PackedStringArray(["--headless", "res://tests/battle_persistence_test.gd"]),
		# Exact F133 malformed command line (Guide §3.1 Part D)
		PackedStringArray([
			"--headless", "--path", "/worktree/game", "--",
			"--headless", "--path", "game", "res://tests/test_main.tscn", "--", "--only=battle_parity_test",
		]),
		# Plain Array form
		["--only=profile_paths_test"],
	]
	for args_v in must_match:
		if not bool(pp_scr.call("is_test_invocation", args_v)):
			push_error("F133 failed: expected is_test_invocation=true for %s" % str(args_v))
			return false

	# Normal game and demo invocations MUST return false
	var must_not_match: Array = [
		PackedStringArray([]),
		PackedStringArray(["--fullscreen", "--verbose"]),
		PackedStringArray(["--screen=hub"]),
		PackedStringArray(["--demo"]),
		PackedStringArray(["--demo", "--demo-dir", "user://test/foo"]),
		PackedStringArray(["--headless", "--path", "/worktree/game", "--", "--demo-dir=user://test/foo"]),
		["--window-scale=2"],
	]
	for args_v in must_not_match:
		if bool(pp_scr.call("is_test_invocation", args_v)):
			push_error("F133 failed: expected is_test_invocation=false for %s" % str(args_v))
			return false

	# Static source check: main.gd._ready() MUST call ProfilePaths.is_test_invocation BEFORE DB.init_db()
	# (never launches main.gd or touches the real save).
	var main_src: String = FileAccess.get_file_as_string("res://scenes/main.gd")
	if main_src.is_empty():
		push_error("F133 failed: could not read res://scenes/main.gd")
		return false
	var ready_idx: int = main_src.find("func _ready()")
	if ready_idx == -1:
		push_error("F133 failed: func _ready() not found in res://scenes/main.gd")
		return false
	var ready_tail: String = main_src.substr(ready_idx)
	var guard_idx: int = ready_tail.find("ProfilePaths.is_test_invocation")
	var cfg_idx: int = ready_tail.find("DB.configure_paths(")
	var init_idx: int = ready_tail.find("DB.init_db()")
	if guard_idx == -1 or init_idx == -1 or cfg_idx == -1:
		push_error("F133 failed: main.gd._ready() missing guard or DB calls (guard=%d cfg=%d init=%d)" % [guard_idx, cfg_idx, init_idx])
		return false
	if not (guard_idx < cfg_idx and guard_idx < init_idx):
		push_error("F133 failed: ProfilePaths.is_test_invocation (offset %d) must precede DB.configure_paths (%d) and DB.init_db (%d)" % [guard_idx, cfg_idx, init_idx])
		return false
	var guard_block: String = ready_tail.substr(guard_idx, init_idx - guard_idx)
	if guard_block.find("quit(2)") == -1:
		push_error("F133 failed: main.gd guard before DB.init_db() must call quit(2)")
		return false
	if guard_block.find("ERR_TEST_ARGS_ON_REAL_SAVE") == -1 and guard_block.find(exp_err) == -1:
		push_error("F133 failed: main.gd guard before DB.init_db() must print F133 refusal message")
		return false
	return true

func _cleanup_dir(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	var d = DirAccess.open(dir_path)
	if d != null:
		d.list_dir_begin()
		var file_name = d.get_next()
		while file_name != "":
			if file_name != "." and file_name != "..":
				var full_sub = dir_path + "/" + file_name
				if d.current_is_dir():
					_cleanup_dir(full_sub)
				else:
					DirAccess.remove_absolute(full_sub)
			file_name = d.get_next()
		d.list_dir_end()
		DirAccess.remove_absolute(dir_path)
