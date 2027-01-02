extends Node

## game/tests/tool_rooms_test.gd — Room Tool Words, with_tools() & Rule I13 (Item 295, Decision 141)
## Contract: docs/agent_execution_guide.md §3.5 & docs/design_neighbourhoods_and_caricature.md §6

const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const ToolServiceRef := preload("res://explore/tool_service.gd")

const HOUSE_PATH := "res://tests/fixtures/tool_house.json"

func _fail(msg: String) -> bool:
	push_error("FAIL [tool_rooms_test]: " + msg)
	return false

func _load_house() -> Dictionary:
	return InteriorMap.load_json(HOUSE_PATH).duplicate(true)

func _has_error(res: Dictionary, rule_id: String, needle: String) -> bool:
	var errs: Array = (res.get("rule_errors", {}) as Dictionary).get(rule_id, []) as Array
	for e in errs:
		if str(e).contains(needle):
			return true
	return false

func _walk_counts_with(compiled: Dictionary, tools: Array) -> Dictionary:
	var floors: Array = compiled.get("floors", []) as Array
	var walked_floors: Array = []
	for fd_v in floors:
		walked_floors.append(InteriorCheck.with_tools(fd_v as Dictionary, tools))
	var copy_c: Dictionary = compiled.duplicate(false)
	copy_c["floors"] = walked_floors
	return InteriorCheck.check_live_return(copy_c, true)

func run_test() -> bool:
	if not InteriorCheck.RULE_IDS.has("I13"):
		return _fail("InteriorCheck.RULE_IDS is missing I13")

	var base_doc := _load_house()
	if base_doc.is_empty():
		return _fail("failed to load " + HOUSE_PATH)

	# 1. Clean house compiles and passes every rule I1..I13.
	var res := InteriorCheck.compile_and_check(base_doc)
	if not bool(res.get("ok", false)):
		return _fail("tool_house failed rules %s: %s" % [str(res.get("failed_rules", [])), str(res.get("rule_errors", {}))])

	# 2. Live walks counted from entrance by check_live_return() on with_tools():
	#    no tool 81; gloves+oar 118; +key 221; all four 249; 0 trapped in all four.
	var compiled: Dictionary = res["compiled"] as Dictionary
	var fd0: Dictionary = (compiled["floors"] as Array)[0] as Dictionary
	var fd1: Dictionary = (compiled["floors"] as Array)[1] as Dictionary
	var before_snap := var_to_str(fd0)
	var before_tiles: PackedByteArray = (fd0["tiles"] as PackedByteArray).duplicate()
	var before_sw := (fd0["switches"] as Array).size()
	var before_npcs := (fd0["npcs"] as Array).size()

	var walk_cases := [
		["none", [], 81],
		["gloves+oar", [ToolServiceRef.TOOL_LIFT_GLOVES, ToolServiceRef.TOOL_RIVER_OAR], 118],
		["+key", [ToolServiceRef.TOOL_LIFT_GLOVES, ToolServiceRef.TOOL_RIVER_OAR, ToolServiceRef.TOOL_LINE_KEY], 221],
		["all4", ToolServiceRef.TOOL_ORDER, 249],
	]
	for wc in walk_cases:
		var label := str(wc[0])
		var tools: Array = wc[1] as Array
		var want := int(wc[2])
		var wres := _walk_counts_with(compiled, tools)
		if not bool(wres.get("ok", false)) or int(wres.get("trapped_before", -1)) != 0 or int(wres.get("trapped_after", -1)) != 0:
			return _fail("walk (%s) trapped player: %s" % [label, str(wres)])
		if int(wres.get("reached_count", -1)) != want:
			return _fail("walk (%s) reached %d tiles, expected %d" % [label, int(wres.get("reached_count", -1)), want])

	# 3. with_tools() leaves compiled house untouched, and returns fd itself when nothing changes.
	if var_to_str(fd0) != before_snap or (fd0["tiles"] as PackedByteArray) != before_tiles or (fd0["switches"] as Array).size() != before_sw or (fd0["npcs"] as Array).size() != before_npcs:
		return _fail("with_tools() mutated compiled floor 1F")
	if is_same(InteriorCheck.with_tools(fd0, []), fd0):
		return _fail("with_tools(1F, []) should return a copy when tool switches/people are omitted")
	if is_same(InteriorCheck.with_tools(fd0, ToolServiceRef.TOOL_ORDER), fd0):
		return _fail("with_tools(1F, all4) should return a copy when tool_tiles open")
	if not is_same(InteriorCheck.with_tools(fd1, []), fd1) or not is_same(InteriorCheck.with_tools(fd1, ToolServiceRef.TOOL_ORDER), fd1):
		return _fail("with_tools() should return fd itself when floor has no tool_tiles or tool switches/people (2F)")
	var plain_path := InteriorMap.resolve_interior_path("dc:washington-monument")
	var plain_comp := InteriorMap.compile(InteriorMap.load_json(plain_path))
	var plain_fd: Dictionary = (plain_comp["floors"] as Array)[0] as Dictionary
	if not is_same(InteriorCheck.with_tools(plain_fd, ToolServiceRef.TOOL_ORDER), plain_fd):
		return _fail("with_tools() should return fd itself for a room without tool words")

	# 4. Nine planted faults caught by their own lines of I13.
	var i13_faults := [
		[
			"bridge across water in row 11",
			func(d: Dictionary): (d["floors"][0]["grid"] as Array)[11] = "WWWWWWWDDWWWWWWWWWWW",
			"floor 1F item at (0, 3) says it's behind river_oar, and can be reached without it",
		],
		[
			"hidden room item marked river_oar",
			func(d: Dictionary): d["floors"][0]["items"][1]["behind"] = "river_oar",
			"floor 1F item at (15, 3) can't be reached even with river_oar",
		],
		[
			"oar rect moved onto floor",
			func(d: Dictionary): d["floors"][0]["tool_tiles"][0]["rect"] = [1, 2, 3, 6],
			"floor 1F tool_tiles[0] at (1, 2) isn't water",
		],
		[
			"lens rect moved onto floor",
			func(d: Dictionary): d["floors"][0]["tool_tiles"][1]["rect"] = [15, 5, 1, 2],
			"floor 1F tool_tiles[1] at (15, 5) isn't a wall",
		],
		[
			"unseen wall laid on a wall",
			func(d: Dictionary): d["floors"][0]["unseen_walls"][0] = [14, 7, 1, 3],
			"floor 1F unseen_walls[0] at (14, 7) isn't a floor",
		],
		[
			"person tool is line_key",
			func(d: Dictionary): d["floors"][0]["npcs"][1]["tool"] = "line_key",
			"floor 1F npc at (18, 3) names \"line_key\", which no tool there answers to",
		],
		[
			"switch without tool_lines",
			func(d: Dictionary): (d["floors"][0]["switches"][0] as Dictionary).erase("tool_lines"),
			"floor 1F switch at (8, 5) has a tool and no tool_lines",
		],
		[
			"lift floor with a capstone",
			func(d: Dictionary): (d["floors"][1]["stamps"] as Array).append({"stamp": "int_keystone_pedestal", "at": [2, 4], "capstone": true}),
			"floor 2F has a capstone behind line_key: tools guard extras only",
		],
		[
			"hidden door taken out",
			func(d: Dictionary): d["floors"][0]["tool_tiles"] = [d["floors"][0]["tool_tiles"][0]],
			"floor 1F item at (15, 3) can't be reached even with veil_lens",
		],
	]
	for fcase in i13_faults:
		var fname := str(fcase[0])
		var mut: Callable = fcase[1] as Callable
		var want_line := str(fcase[2])
		var bad := _load_house()
		mut.call(bad)
		var bres := InteriorCheck.compile_and_check(bad)
		if bool(bres.get("ok", true)) or not (bres.get("failed_rules", []) as Array).has("I13") or not _has_error(bres, "I13", want_line):
			return _fail("I13 fault '%s' expected '%s', got failed=%s errs=%s" % [fname, want_line, str(bres.get("failed_rules", [])), str((bres.get("rule_errors", {}) as Dictionary).get("I13", []))])

	# Hidden door taken out also catches the ghost at (18, 3).
	var bad_nodoor := _load_house()
	bad_nodoor["floors"][0]["tool_tiles"] = [bad_nodoor["floors"][0]["tool_tiles"][0]]
	var res_nodoor := InteriorCheck.compile_and_check(bad_nodoor)
	if not _has_error(res_nodoor, "I13", "floor 1F npc at (18, 3) can't be reached even with veil_lens"):
		return _fail("I13 fault 'hidden door taken out' missed ghost at (18, 3): %s" % str((res_nodoor.get("rule_errors", {}) as Dictionary).get("I13", [])))

	# 5. Two planted faults caught by I4: islet item without behind, and lengthened unseen wall blocking sign.
	var bad_islet := _load_house()
	(bad_islet["floors"][0]["items"][0] as Dictionary).erase("behind")
	var res_islet := InteriorCheck.compile_and_check(bad_islet)
	if bool(res_islet.get("ok", true)) or not (res_islet.get("failed_rules", []) as Array).has("I4") or not _has_error(res_islet, "I4", "floor 1F items at (0, 3) is unreachable"):
		return _fail("I4 fault 'islet item without behind' missed: %s" % str(res_islet.get("rule_errors", {})))

	var bad_wall := _load_house()
	bad_wall["floors"][0]["unseen_walls"][0] = [14, 8, 1, 4]
	var res_wall := InteriorCheck.compile_and_check(bad_wall)
	if bool(res_wall.get("ok", true)) or not (res_wall.get("failed_rules", []) as Array).has("I4") or not _has_error(res_wall, "I4", "floor 1F signs at (19, 10) is unreachable"):
		return _fail("I4 fault 'unseen wall closes sign' missed: %s" % str(res_wall.get("rule_errors", {})))

	# 6. I10a leaves out tool-only gates and holds them shut when a room also has a capstone on 1F.
	var cap_1f := _load_house()
	(cap_1f["floors"][0]["stamps"] as Array).append({"stamp": "int_keystone_pedestal", "at": [6, 6], "capstone": true})
	var res_cap := InteriorCheck.compile_and_check(cap_1f)
	if not bool(res_cap.get("ok", false)):
		return _fail("I10a should leave out tool-only gate_lift when 1F has a capstone: %s" % str(res_cap.get("rule_errors", {})))

	print("[TOOL ROOMS TEST OK] house=PASS walks=81/118/221/249 faults_i13=9 faults_i4=2 i10a_tool_gate=PASS")
	return true
