extends Node

# Test Harness (Item 0 / F25)
# Discovers res://tests/*_test.gd in alphabetical order, executes each,
# records non-destructive hash check of real save files, and exits with 0 or 1.

func _ready() -> void:
	# 1. Record pre-test state of real save files (F22 real-save check)
	var protected_files = [
		"user://tenth_spring.db",
		"user://tenth_spring.db.tmp",
		"user://walk_dc/tenth_spring.db",
		"user://walk_dc/tenth_spring.db.tmp"
	]
	var pre_states = {}
	for p in protected_files:
		var ex = FileAccess.file_exists(p)
		var sha = FileAccess.get_sha256(p) if ex else ""
		pre_states[p] = {"exists": ex, "sha": sha}

	var all_passed = true

	# 2. Discover tests in res://tests/ (skip all *_test.gd during standalone self-test, Item 148 / F146)
	var is_selftest := (OS.get_environment("TENTH_SPRING_HARNESS_SELFTEST") == "1")
	var test_files: Array[String] = []
	var has_tests := false
	var requested_tests: Array[String] = []
	var discovered_names := {}
	if not is_selftest:
		var has_only := false
		var only_test := ""
		var tests_arg := ""
		var all_args: Array[String] = []
		for a in OS.get_cmdline_args():
			all_args.append(String(a))
		for a in OS.get_cmdline_user_args():
			all_args.append(String(a))
		for sa in all_args:
			if sa == "--only" or sa.begins_with("--only="):
				has_only = true
				if sa.begins_with("--only="):
					only_test = sa.substr("--only=".length()).strip_edges()
			elif sa == "--tests" or sa.begins_with("--tests="):
				has_tests = true
				if sa.begins_with("--tests="):
					tests_arg = sa.substr("--tests=".length()).strip_edges()

		if has_only and has_tests:
			var conflict_msg := "test_main: --tests and --only cannot be used together"
			push_error(conflict_msg)
			print("ERROR: " + conflict_msg)
			get_tree().quit(1)
			return

		if has_tests:
			for part in tests_arg.split(",", false):
				var tname := String(part).strip_edges()
				if tname != "" and not requested_tests.has(tname):
					requested_tests.append(tname)
			if requested_tests.is_empty():
				var empty_msg := "test_main: --tests requires at least one test name"
				push_error(empty_msg)
				print("ERROR: " + empty_msg)
				get_tree().quit(1)
				return

		var raw_files = DirAccess.get_files_at("res://tests/")
		for f in raw_files:
			if f.ends_with("_test.gd"):
				var tname := String(f).trim_suffix(".gd")
				if only_test != "" and f != (only_test + ".gd"):
					continue
				if has_tests and not requested_tests.has(tname):
					continue
				test_files.append(f)
				discovered_names[tname] = true
		test_files.sort()

	# 3. Execute each discovered test
	for f in test_files:
		var basename = f.trim_suffix(".gd")
		var t_start_ms := Time.get_ticks_msec()
		var s = load("res://tests/" + f)
		if s == null or not s.can_instantiate():
			print("FAIL %s" % basename)
			print("TIME %s %d" % [basename, Time.get_ticks_msec() - t_start_ms])
			all_passed = false
			continue

		var t = s.new()
		add_child(t)
		var ok = false
		if t.has_method("run_test"):
			ok = (t.run_test() == true)
		if ok:
			print("PASS %s" % basename)
		else:
			print("FAIL %s" % basename)
			all_passed = false
		remove_child(t)
		t.free()
		print("TIME %s %d" % [basename, Time.get_ticks_msec() - t_start_ms])

	if has_tests:
		for req in requested_tests:
			if not discovered_names.has(req):
				print("FAIL %s (no such test)" % req)
				print("TIME %s 0" % req)
				all_passed = false

	# 4. Self-test hook: if TENTH_SPRING_HARNESS_SELFTEST == "1", run harness_selftest.gd only
	if is_selftest:
		var st_start_ms := Time.get_ticks_msec()
		var s = load("res://tests/harness_selftest.gd")
		if s == null or not s.can_instantiate():
			print("FAIL harness_selftest")
			print("TIME harness_selftest %d" % (Time.get_ticks_msec() - st_start_ms))
			all_passed = false
		else:
			var t = s.new()
			add_child(t)
			var ok = false
			if t.has_method("run_test"):
				ok = (t.run_test() == true)
			if ok:
				print("PASS harness_selftest")
			else:
				print("FAIL harness_selftest")
				all_passed = false
			remove_child(t)
			t.free()
			print("TIME harness_selftest %d" % (Time.get_ticks_msec() - st_start_ms))

	# 5. Real-save and identity check after all tests
	var rs_start_ms := Time.get_ticks_msec()
	var save_untouched = true
	for p in protected_files:
		var post_ex = FileAccess.file_exists(p)
		var post_sha = FileAccess.get_sha256(p) if post_ex else ""
		var pre_info = pre_states[p]
		if pre_info["exists"] != post_ex or pre_info["sha"] != post_sha:
			save_untouched = false
			push_error("Protected file modified or created during test: " + p)
			break

	if save_untouched:
		print("PASS real_save_untouched")
	else:
		print("FAIL real_save_untouched")
		all_passed = false
	print("TIME real_save_untouched %d" % (Time.get_ticks_msec() - rs_start_ms))

	# 6. Exit with 0 if all passed, else 1
	get_tree().quit(0 if all_passed else 1)
