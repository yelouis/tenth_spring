extends Node

## game/tests/tool_rooms_test.gd — Room Tool Words, Rule I13 & River Oar Raft (Items 295–296, Decision 141)
## Contract: docs/agent_execution_guide.md §3.5–§3.6 & docs/design_neighbourhoods_and_caricature.md §6

const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const InteriorViewRef := preload("res://world/interior/interior_view.gd")
const PlayerWalkerRef := preload("res://world/player_walker.gd")
const ToolServiceRef := preload("res://explore/tool_service.gd")

const HOUSE_PATH := "res://tests/fixtures/tool_house.json"
const TEST_DB_PATH := "user://test/tool_rooms_test.db"
const TEST_TMP_PATH := "user://test/tool_rooms_test.db.tmp"
const NO_CACHE := "user://test/tool_rooms_no_cache"

var _iv: InteriorView = null

func _drop_view() -> void:
	if _iv != null and is_instance_valid(_iv):
		remove_child(_iv)
		_iv.free()
	_iv = null

func _cleanup() -> void:
	_drop_view()
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp"]:
		var abs_p := ProjectSettings.globalize_path(TEST_DB_PATH + str(suf))
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _fresh_db() -> void:
	_cleanup()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.assert_test_safe()
	DB.init_db()

func _enter_house(spawn_tile: Vector2i = Vector2i(-1, -1), facing_str: String = "N") -> InteriorView:
	_drop_view()
	_iv = InteriorViewRef.new()
	add_child(_iv)
	_iv.load_interior(HOUSE_PATH, 0, NO_CACHE, true)
	_iv.enable_walking(spawn_tile, facing_str, {"place_id": "city:washington-dc"}, null, DB)
	_iv.get_player_walker().live_input_enabled = false
	return _iv

func _read_dialogue(iv: InteriorView) -> Dictionary:
	var dlg: Control = iv.get_dialogue_box()
	if dlg == null or not bool(dlg.call("is_open")):
		return {"open": false, "speaker": "", "lines": []}
	var spk := str(dlg.call("current_speaker"))
	var lines: Array = (dlg.call("get_all_lines") as Array).duplicate()
	dlg.call("close")
	return {"open": true, "speaker": spk, "lines": lines}

func _fail(msg: String) -> bool:
	push_error("FAIL [tool_rooms_test]: " + msg)
	_cleanup()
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

	# 7. Item 296 — The River Oar: raft across small water.
	var oar_err := _test_river_oar()
	if not oar_err.is_empty():
		return _fail(oar_err)

	# 8. Item 297 — The Line Key and the Veil Lens.
	var key_lens_err := _test_key_and_lens()
	if not key_lens_err.is_empty():
		return _fail(key_lens_err)

	_cleanup()
	print("[TOOL ROOMS TEST OK] house=PASS walks=81/118/221/249 faults_i13=9 faults_i4=2 i10a_tool_gate=PASS river_oar=PASS key_lens=PASS")
	return true


func _test_river_oar() -> String:
	var dt := 1.0 / 60.0
	var want_no_oar := "The water is too deep to wade. With an oar you could cross it."
	var want_follower := "You can't take the raft while somebody follows you."

	# (a) Without oar: (4, 4) blocks and talk key says MSG_WATER_TOO_DEEP without a speaker name.
	_fresh_db()
	var iv := _enter_house(Vector2i(5, 4), "W")
	if iv.is_tile_passable_for_walker(4, 4):
		return "raft(a): (4, 4) must block without the oar"
	iv.trigger_interact_for_walker()
	var d_no := _read_dialogue(iv)
	if not bool(d_no["open"]) or str(d_no["speaker"]) != "" or (d_no["lines"] as Array) != [want_no_oar]:
		return "raft(a): without oar talk key toward (4, 4) expected unnamed '%s', got %s" % [want_no_oar, str(d_no)]

	# Verify exact ToolService constants and InteriorCheck.tool_at().
	var ts_scr: Script = ToolServiceRef
	var ic_scr: Script = InteriorCheck
	if str(ts_scr.get("MSG_WATER_TOO_DEEP")) != want_no_oar or str(ts_scr.get("MSG_RAFT_AND_FOLLOWER")) != want_follower:
		return "raft(a): ToolService message constants mismatch"
	var fd0: Dictionary = iv.get_current_floor()
	if str(ic_scr.call("tool_at", fd0, 4, 4)) != "river_oar" or str(ic_scr.call("tool_at", fd0, 4, 9)) != "" or str(ic_scr.call("tool_at", fd0, 15, 6)) != "veil_lens":
		return "raft(a): InteriorCheck.tool_at returned unexpected tool ids"

	# (b) With oar: (5, 4) west to (1, 4) with key held = 4 steps (on, ride, ride, off) in exactly 48 frames (walk);
	#     the 2 rides take 16 frames together, raft visible from first step start to last step end, bobbing +2px/0px,
	#     oar alternates left/right per ridden tile and clears completely when step off ends.
	DB.set_key_item_flag(ToolServiceRef.TOOL_RIVER_OAR, 1, 1)
	iv = _enter_house(Vector2i(5, 4), "W")
	var w: PlayerWalker = iv.get_player_walker()
	var pl_sp: Sprite2D = w.get_player_sprite()
	if pl_sp == null:
		return "raft(b): missing PlayerSprite on PlayerWalker"
	if w.get_node_or_null("RaftSprite") != null or w.get_node_or_null("OarSprite") != null or bool(w.call("is_on_raft_for_test")):
		return "raft(b): raft must start absent on land"

	# Talk key towards (4, 4) with oar alone says nothing.
	iv.trigger_interact_for_walker()
	if bool(_read_dialogue(iv)["open"]):
		return "raft(b): talk key toward (4, 4) with oar alone must say nothing"

	var step_rafts: Array[String] = []
	var step_start_frame: Array[int] = []
	var frame_box: Array[int] = [0]
	w.step_started.connect(func(_f: Vector2i, _t: Vector2i, info: Dictionary):
		step_rafts.append(str(info.get("raft", "")))
		step_start_frame.append(frame_box[0])
	)
	var ride_oar_tex: Array[Texture2D] = []
	var saw_ride_stand := true
	var saw_raft_during_all := true
	var saw_bob_down := false
	var saw_bob_up := false
	for f in range(48):
		frame_box[0] = f
		w.step_simulation(dt, Vector2i(-1, 0) if f < 47 else Vector2i.ZERO, false)
		var r_cur: Sprite2D = w.get_node_or_null("RaftSprite") as Sprite2D
		var o_cur: Sprite2D = w.get_node_or_null("OarSprite") as Sprite2D
		if f < 47:
			if r_cur == null or not r_cur.visible or o_cur == null or not o_cur.visible:
				saw_raft_during_all = false
		if step_rafts.size() in [2, 3] and w.is_moving():
			if str(w.call("current_move_kind_for_test")) != "ride" or w.current_anim_pose() != "stand":
				saw_ride_stand = false
			if o_cur != null and ride_oar_tex.size() < step_rafts.size() - 1:
				ride_oar_tex.append(o_cur.texture)
		var bob_now := float(w.call("get_raft_bob_px_for_test"))
		if is_equal_approx(bob_now, 2.0):
			saw_bob_down = true
		elif bool(w.call("is_on_raft_for_test")) and is_equal_approx(bob_now, 0.0):
			saw_bob_up = true

	if w.grid_pos != Vector2i(1, 4) or w.is_moving():
		return "raft(b): expected to finish at (1, 4) in 48 frames, got pos=%s moving=%s steps=%s" % [str(w.grid_pos), str(w.is_moving()), str(step_rafts)]
	if step_rafts != ["on", "ride", "ride", "off"]:
		return "raft(b): expected step raft tags [on, ride, ride, off], got %s" % str(step_rafts)
	var ride1_frames := step_start_frame[2] - step_start_frame[1]
	var ride2_frames := step_start_frame[3] - step_start_frame[2]
	if ride1_frames != 8 or ride2_frames != 8 or (ride1_frames + ride2_frames) != 16:
		return "raft(b): expected two rides to take 8+8=16 frames, got %d+%d (starts=%s)" % [ride1_frames, ride2_frames, str(step_start_frame)]
	if not saw_raft_during_all:
		return "raft(b): raft must be visible from first step start to last step end"
	if not saw_ride_stand:
		return "raft(b): ride must use _move_kind='ride' and standing frame"
	if ride_oar_tex.size() != 2 or ride_oar_tex[0] == null or ride_oar_tex[1] == null or ride_oar_tex[0] == ride_oar_tex[1]:
		return "raft(b): oar blade must alternate left/right per ridden tile"
	if not saw_bob_down or not saw_bob_up:
		return "raft(b): bob must shift +2px for 16 frames and 0px for 16 frames while on raft (down=%s up=%s)" % [str(saw_bob_down), str(saw_bob_up)]
	if w.get_node_or_null("RaftSprite") != null or w.get_node_or_null("OarSprite") != null or bool(w.call("is_on_raft_for_test")) or not is_equal_approx(float(w.call("get_raft_bob_px_for_test")), 0.0) or not is_equal_approx(pl_sp.offset.y, -64.0):
		return "raft(b): raft and bob must clear immediately when step off ends (raft=%s oar=%s on=%s bob=%s off=%s)" % [str(w.get_node_or_null("RaftSprite") != null), str(w.get_node_or_null("OarSprite") != null), str(w.call("is_on_raft_for_test")), str(w.call("get_raft_bob_px_for_test")), str(pl_sp.offset)]

	# Pick up islet item at (0, 3) after crossing.
	w.place_at(Vector2i(1, 3), "W", false)
	iv.trigger_interact_for_walker()
	var d_item := _read_dialogue(iv)
	if not bool(d_item["open"]) or not str((d_item["lines"] as Array)[0]).begins_with("Found "):
		return "raft(b): failed to pick up islet item at (0, 3): %s" % str(d_item)

	# Running across (5, 4) -> (1, 4): on(8) + ride(8) + ride(8) + off(8) = 32 frames.
	w.place_at(Vector2i(5, 4), "W", true)
	for fr in range(32):
		w.step_simulation(dt, Vector2i(-1, 0) if fr < 31 else Vector2i.ZERO, true)
	if w.grid_pos != Vector2i(1, 4) or w.is_moving() or w.get_node_or_null("RaftSprite") != null:
		return "raft(b): running cross expected (1, 4) in 32 frames with raft cleared, got %s moving=%s raft=%s" % [str(w.grid_pos), str(w.is_moving()), str(w.get_node_or_null("RaftSprite") != null)]

	# (c) Turn on water & oar layering (under player ONLY when facing N; blade rests where it was) + queued steps.
	w.place_at(Vector2i(5, 4), "W", true)
	# Board (16f) while queuing N on last frame -> immediately rides north to (4, 3).
	for f2 in range(15):
		w.step_simulation(dt, Vector2i(-1, 0), false)
	w.step_simulation(dt, Vector2i(0, -1), false)
	var raft_n: Sprite2D = w.get_node_or_null("RaftSprite") as Sprite2D
	var oar_n: Sprite2D = w.get_node_or_null("OarSprite") as Sprite2D
	if w.grid_pos != Vector2i(4, 4) or not w.is_moving() or w.facing != "N" or str(w.call("current_move_kind_for_test")) != "ride":
		return "raft(c): queued north turn on board completion failed: pos=%s moving=%s facing=%s kind=%s" % [str(w.grid_pos), str(w.is_moving()), w.facing, str(w.call("current_move_kind_for_test"))]
	if raft_n == null or oar_n == null or not (raft_n.get_index() < pl_sp.get_index() and oar_n.get_index() < pl_sp.get_index()):
		return "raft(c): facing N must draw raft AND oar under player"
	for _f3 in range(8):
		w.step_simulation(dt, Vector2i.ZERO, false)
	if w.grid_pos != Vector2i(4, 3) or w.is_moving() or not bool(w.call("is_on_raft_for_test")):
		return "raft(c): north ride did not finish cleanly at (4, 3)"
	var tex_before_turn: Texture2D = oar_n.texture
	# Turn in place to S (8 frames tap) -> oar moves OVER player, blade rests where it was!
	w.step_simulation(dt, Vector2i(0, 1), false)
	for _f4 in range(8):
		w.step_simulation(dt, Vector2i.ZERO, false)
	var raft_s: Sprite2D = w.get_node_or_null("RaftSprite") as Sprite2D
	var oar_s: Sprite2D = w.get_node_or_null("OarSprite") as Sprite2D
	if w.facing != "S" or w.grid_pos != Vector2i(4, 3) or raft_s == null or oar_s == null or not (raft_s.get_index() < pl_sp.get_index() and oar_s.get_index() > pl_sp.get_index()) or oar_s.texture != tex_before_turn:
		return "raft(c): turn to S on water wrong: facing=%s pos=%s blade_changed=%s" % [w.facing, str(w.grid_pos), str(oar_s == null or oar_s.texture != tex_before_turn)]

	# No wild encounter triggers on river_oar tile even in haunted house with active party.
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	iv.set_encounter_rng_for_test(rng)
	w.place_at(Vector2i(4, 4), "W", true)
	w.call("set_on_raft", true)
	for _f5 in range(8):
		w.step_simulation(dt, Vector2i(-1, 0), false)
	if bool(iv.get_last_step_encounter_result().get("triggered", false)):
		return "raft(c): wild encounter must never trigger on river_oar tile"

	# Queued step back onto water during step off: (2, 4) -> (1, 4) off, queue E on last frame -> starts "on" back to (2, 4).
	w.place_at(Vector2i(2, 4), "W", true)
	w.call("set_on_raft", true)
	for _f6 in range(15):
		w.step_simulation(dt, Vector2i(-1, 0), false)
	w.step_simulation(dt, Vector2i(1, 0), false)
	var raft_q: Sprite2D = w.get_node_or_null("RaftSprite") as Sprite2D
	if w.grid_pos != Vector2i(1, 4) or not w.is_moving() or w.facing != "E" or raft_q == null or not raft_q.visible:
		return "raft(c): queued re-board on step off failed: pos=%s moving=%s facing=%s raft=%s" % [str(w.grid_pos), str(w.is_moving()), w.facing, str(raft_q != null and raft_q.visible)]

	# (d) Unnamed water (4, 9) still blocks with the oar in hand, and talk key says nothing.
	w.place_at(Vector2i(5, 9), "W", true)
	if iv.is_tile_passable_for_walker(4, 9):
		return "raft(d): unnamed water (4, 9) must block even with oar"
	iv.trigger_interact_for_walker()
	if bool(_read_dialogue(iv)["open"]):
		return "raft(d): unnamed water (4, 9) talk key must say nothing"

	# (e) Saved on water (4, 4): reopen with oar -> still at (4, 4) on raft; reopen without oar -> at door (7, 11) with no raft.
	iv = _enter_house(Vector2i(4, 4), "W")
	var w_res := iv.get_player_walker()
	var r_res := w_res.get_node_or_null("RaftSprite") as Sprite2D
	if w_res.grid_pos != Vector2i(4, 4) or r_res == null or not r_res.visible or not bool(w_res.call("is_on_raft_for_test")):
		return "raft(e): resume on (4, 4) with oar expected raft at (4, 4), got pos=%s raft=%s on=%s" % [str(w_res.grid_pos), str(r_res != null and r_res.visible), str(w_res.call("is_on_raft_for_test"))]
	DB.execute_query("DELETE FROM key_item_flag WHERE flag_key = 'river_oar';")
	iv = _enter_house(Vector2i(4, 4), "W")
	var w_no := iv.get_player_walker()
	if w_no.grid_pos != Vector2i(7, 11) or w_no.get_node_or_null("RaftSprite") != null or bool(w_no.call("is_on_raft_for_test")):
		return "raft(e): resume on (4, 4) without oar expected door (7, 11) without raft, got pos=%s raft=%s" % [str(w_no.grid_pos), str(w_no.get_node_or_null("RaftSprite") != null)]

	# (f) Follower active blocks river_oar even with oar, and talk key says MSG_RAFT_AND_FOLLOWER without a name.
	DB.set_key_item_flag(ToolServiceRef.TOOL_RIVER_OAR, 1, 1)
	iv = _enter_house(Vector2i(5, 4), "W")
	iv.get_follower_controller().call("start_escort", {"quest_id": "t_esc", "npc_id": "t_keeper", "npc_name": "Keeper", "role": "talk"}, Vector2i(6, 4), "W")
	if iv.is_tile_passable_for_walker(4, 4):
		return "raft(f): river_oar must block while a follower is active"
	iv.trigger_interact_for_walker()
	var d_fol := _read_dialogue(iv)
	if not bool(d_fol["open"]) or str(d_fol["speaker"]) != "" or (d_fol["lines"] as Array) != [want_follower]:
		return "raft(f): follower talk key expected unnamed '%s', got %s" % [want_follower, str(d_fol)]
	iv.get_follower_controller().call("clear")

	# (g) can_push_indoor_boulder_to((4, 4)) is false even with the oar in hand.
	if iv.can_push_indoor_boulder_to(Vector2i(4, 4)):
		return "raft(g): can_push_indoor_boulder_to((4, 4)) must be false with oar held"

	# (h) Raft clears on floor change.
	iv = _enter_house(Vector2i(4, 4), "W")
	iv.switch_floor(1, Vector2i(4, 8), "N")
	var w_2f := iv.get_player_walker()
	if w_2f.get_node_or_null("RaftSprite") != null or bool(w_2f.call("is_on_raft_for_test")):
		return "raft(h): raft must clear on floor change"

	return ""


func _test_key_and_lens() -> String:
	var dt := 1.0 / 60.0
	var want_dark_lift := "The lift's panel is dark. It has a round keyhole."
	var want_unseen := "Your hand meets something cold. There's nothing there."

	# (a) The lift: without the Line Key, (8, 5) says tool_lines and cage stays solid.
	_fresh_db()
	var iv := _enter_house(Vector2i(7, 5), "E")
	if iv.is_tile_passable_for_walker(10, 5):
		return "lift(a): elevator cage at (10, 5) must start solid"
	iv.trigger_interact_for_walker()
	var d_nolift := _read_dialogue(iv)
	if not bool(d_nolift["open"]) or str(d_nolift["speaker"]) != "" or (d_nolift["lines"] as Array) != [want_dark_lift]:
		return "lift(a): without line_key, switch (8, 5) expected unnamed '%s', got %s" % [want_dark_lift, str(d_nolift)]
	if DB.is_gate_opened("test:tool-house", "gate_lift") or iv.is_tile_passable_for_walker(10, 5):
		return "lift(a): cage opened without the Line Key"

	# Switch with BOTH tool AND needs checks tool BEFORE needs!
	var both_doc := _load_house()
	both_doc["floors"][0]["switches"][0]["needs"] = "gate_power"
	both_doc["floors"][0]["switches"][0]["needs_lines"] = ["Power is off."]
	_drop_view()
	_iv = InteriorViewRef.new()
	add_child(_iv)
	_iv.load_from_dict(both_doc, 0, NO_CACHE, true)
	_iv.enable_walking(Vector2i(7, 5), "E", {"place_id": "city:washington-dc"}, null, DB)
	_iv.get_player_walker().live_input_enabled = false
	_iv.trigger_interact_for_walker()
	var d_both_nokey := _read_dialogue(_iv)
	if (d_both_nokey["lines"] as Array) != [want_dark_lift]:
		return "lift(a): switch with both tool and needs must check tool BEFORE needs; got %s" % str(d_both_nokey)
	DB.set_key_item_flag(ToolServiceRef.TOOL_LINE_KEY, 1, 1)
	_iv.trigger_interact_for_walker()
	var d_both_key := _read_dialogue(_iv)
	if (d_both_key["lines"] as Array) != ["Power is off."]:
		return "lift(a): switch with tool held and unmet needs expected needs_lines, got %s" % str(d_both_key)

	# (b) With Line Key: cage opens, (10, 2) leads to (4, 8) on 2F, pickup (8, 3), stairs back to 1F,
	#     and still open after DB restart.
	_fresh_db()
	DB.set_key_item_flag(ToolServiceRef.TOOL_LINE_KEY, 1, 1)
	iv = _enter_house(Vector2i(7, 5), "E")
	iv.trigger_interact_for_walker()
	var d_open := _read_dialogue(iv)
	if not bool(d_open["open"]) or not str((d_open["lines"] as Array)[0]).contains("Line Key turns") or not iv.is_tile_passable_for_walker(10, 5):
		return "lift(b): switch with Line Key did not open cage: %s passable=%s" % [str(d_open), str(iv.is_tile_passable_for_walker(10, 5))]
	iv.trigger_interact_for_walker()
	var d_after := _read_dialogue(iv)
	if (d_after["lines"] as Array) != ["The lift is running."]:
		return "lift(b): second talk expected after_lines, got %s" % str(d_after)

	# Walk north onto (10, 2) -> transitions to 2F at (4, 8).
	var w := iv.get_player_walker()
	w.place_at(Vector2i(10, 3), "N", true)
	for _i in range(16):
		w.step_simulation(dt, Vector2i(0, -1), false)
	if iv.get_floor_index() != 1 or iv.get_current_floor_id() != "2F" or iv.get_player_walker().grid_pos != Vector2i(4, 8):
		return "lift(b): stepping onto (10, 2) expected 2F (4, 8), got floor=%s pos=%s" % [iv.get_current_floor_id(), str(iv.get_player_walker().grid_pos)]

	# Pick up item on 2F at (8, 3).
	iv.get_player_walker().place_at(Vector2i(7, 3), "E", true)
	iv.trigger_interact_for_walker()
	var d_2f_item := _read_dialogue(iv)
	if not bool(d_2f_item["open"]) or not str((d_2f_item["lines"] as Array)[0]).begins_with("Found "):
		return "lift(b): failed to pick up 2F item at (8, 3): %s" % str(d_2f_item)

	# Step south onto (4, 9) -> returns to 1F at (10, 3).
	iv.get_player_walker().place_at(Vector2i(4, 8), "S", true)
	for _i in range(16):
		iv.get_player_walker().step_simulation(dt, Vector2i(0, 1), false)
	if iv.get_floor_index() != 0 or iv.get_current_floor_id() != "1F" or iv.get_player_walker().grid_pos != Vector2i(10, 3):
		return "lift(b): stairs down from 2F expected 1F (10, 3), got floor=%s pos=%s" % [iv.get_current_floor_id(), str(iv.get_player_walker().grid_pos)]

	# Restart DB and re-enter: gate_lift is STILL open and after_lines plays.
	_drop_view()
	DB.close()
	DB.init_db()
	iv = _enter_house(Vector2i(7, 5), "E")
	if not iv.is_tile_passable_for_walker(10, 5):
		return "lift(b): cage did not stay open after save restart"
	iv.trigger_interact_for_walker()
	var d_reopen := _read_dialogue(iv)
	if (d_reopen["lines"] as Array) != ["The lift is running."]:
		return "lift(b): after restart, switch expected after_lines, got %s" % str(d_reopen)

	# (c) Veil Lens absent: (15, 7) blocks & talk silent, 0 veil cells, (18, 3) free/not solid/no answer,
	#     (14, 9) blocks & says MSG_UNSEEN_WALL without speaker name.
	var ts_scr: Script = ToolServiceRef
	if str(ts_scr.get("MSG_UNSEEN_WALL")) != want_unseen:
		return "lens(c): ToolService.MSG_UNSEEN_WALL mismatch"
	_fresh_db()
	iv = _enter_house(Vector2i(15, 8), "N")
	if iv.is_tile_passable_for_walker(15, 7) or iv.is_tile_passable_for_walker(15, 6):
		return "lens(c): hidden door (15, 7)/(15, 6) must block without Veil Lens"
	iv.trigger_interact_for_walker()
	if bool(_read_dialogue(iv)["open"]):
		return "lens(c): talk toward hidden door without lens must say nothing"
	var cnt_no: Dictionary = iv.call("get_veil_sprite_counts_for_test") as Dictionary
	if int(cnt_no.get("wall", -1)) != 0 or int(cnt_no.get("door", -1)) != 0:
		return "lens(c): expected 0 veil cells without lens, got %s" % str(cnt_no)
	if not iv.is_tile_passable_for_walker(18, 3) or iv._npc_entries_by_pos.has(Vector2i(18, 3)):
		return "lens(c): ghost at (18, 3) must be absent and non-solid without lens"
	iv.get_player_walker().place_at(Vector2i(17, 3), "E", true)
	iv.trigger_interact_for_walker()
	if bool(_read_dialogue(iv)["open"]):
		return "lens(c): ghost at (18, 3) must not answer without lens"
	if iv.is_tile_passable_for_walker(14, 9):
		return "lens(c): unseen wall (14, 9) must block without lens"
	iv.get_player_walker().place_at(Vector2i(13, 9), "E", true)
	iv.trigger_interact_for_walker()
	var d_uw := _read_dialogue(iv)
	if not bool(d_uw["open"]) or str(d_uw["speaker"]) != "" or (d_uw["lines"] as Array) != [want_unseen]:
		return "lens(c): talk toward unseen wall (14, 9) without lens expected unnamed '%s', got %s" % [want_unseen, str(d_uw)]

	# (d) Veil Lens held: 6 wall cells (in _ysort_layer) + 2 door cells (in _floor_flat_layer),
	#     96-frame breathe 0.70..1.00..0.70 on cells only (ghost stays 0.72),
	#     walk through (15, 7) and (15, 6) both ways, ghost tinted & solid & answers,
	#     hidden item (15, 3) picked up, (14, 9) still blocks & silent, survives floor switch.
	DB.set_key_item_flag(ToolServiceRef.TOOL_VEIL_LENS, 1, 1)
	DB.set_key_item_flag(ToolServiceRef.TOOL_LINE_KEY, 1, 1)
	iv = _enter_house(Vector2i(15, 8), "N")
	var cnt_yes: Dictionary = iv.call("get_veil_sprite_counts_for_test") as Dictionary
	if int(cnt_yes.get("wall", -1)) != 6 or int(cnt_yes.get("door", -1)) != 2:
		return "lens(d): expected 6 wall cells and 2 door cells with lens, got %s" % str(cnt_yes)
	if not iv._npc_entries_by_pos.has(Vector2i(18, 3)) or iv.is_tile_passable_for_walker(18, 3):
		return "lens(d): ghost at (18, 3) must be drawn and solid with lens"
	var ghost_sp: Sprite2D = (iv._npc_entries_by_pos[Vector2i(18, 3)] as Dictionary)["sprite"] as Sprite2D
	if ghost_sp == null or not ghost_sp.modulate.is_equal_approx(Color(0.80, 0.90, 1.0, 0.72)):
		return "lens(d): ghost tint mismatch: %s" % str(ghost_sp.modulate if ghost_sp != null else Color())

	# Check 96-frame breathe on cells (0.70 -> 1.00 -> 0.70) while ghost stays 0.72.
	var a0 := float(iv.call("get_veil_alpha_for_test"))
	iv._process(48.0 * dt)
	var a48 := float(iv.call("get_veil_alpha_for_test"))
	iv._process(48.0 * dt)
	var a96 := float(iv.call("get_veil_alpha_for_test"))
	if not is_equal_approx(a0, 0.70) or not is_equal_approx(a48, 1.00) or not is_equal_approx(a96, 0.70):
		return "lens(d): expected 96-frame breathe 0.70->1.00->0.70, got %.3f->%.3f->%.3f" % [a0, a48, a96]
	if not is_equal_approx(ghost_sp.modulate.a, 0.72):
		return "lens(d): ghost must not breathe (alpha=%f)" % ghost_sp.modulate.a

	# Walk north through (15, 7) and (15, 6) to (15, 5), then south back to (15, 8).
	var wl := iv.get_player_walker()
	for _i in range(48):
		wl.step_simulation(dt, Vector2i(0, -1) if _i < 47 else Vector2i.ZERO, false)
	if wl.grid_pos != Vector2i(15, 5):
		return "lens(d): failed to walk north through hidden door to (15, 5), at %s" % str(wl.grid_pos)
	wl.place_at(Vector2i(15, 5), "S", true)
	for _i in range(48):
		wl.step_simulation(dt, Vector2i(0, 1) if _i < 47 else Vector2i.ZERO, false)
	if wl.grid_pos != Vector2i(15, 8):
		return "lens(d): failed to walk south back through hidden door to (15, 8), at %s" % str(wl.grid_pos)

	# Talk to ghost at (18, 3).
	wl.place_at(Vector2i(17, 3), "E", true)
	iv.trigger_interact_for_walker()
	var d_ghost := _read_dialogue(iv)
	if not bool(d_ghost["open"]) or str(d_ghost["speaker"]) != "Pale Voice" or (d_ghost["lines"] as Array) != ["You can see me?"]:
		return "lens(d): ghost dialogue mismatch: %s" % str(d_ghost)

	# Pick up hidden item at (15, 3).
	wl.place_at(Vector2i(15, 4), "N", true)
	iv.trigger_interact_for_walker()
	var d_hid := _read_dialogue(iv)
	if not bool(d_hid["open"]) or not str((d_hid["lines"] as Array)[0]).begins_with("Found "):
		return "lens(d): failed to pick up hidden item at (15, 3): %s" % str(d_hid)

	# Unseen wall (14, 9) still blocks with lens, and talk key says nothing.
	if iv.is_tile_passable_for_walker(14, 9):
		return "lens(d): unseen wall (14, 9) must STILL block with Veil Lens"
	wl.place_at(Vector2i(13, 9), "E", true)
	iv.trigger_interact_for_walker()
	if bool(_read_dialogue(iv)["open"]):
		return "lens(d): talk toward unseen wall (14, 9) with lens must say nothing"

	# Floor-switch rebuild preserves veil cells and ghost cleanly (§5.3).
	iv.switch_floor(1, Vector2i(4, 8), "N")
	var cnt_2f: Dictionary = iv.call("get_veil_sprite_counts_for_test") as Dictionary
	if int(cnt_2f.get("wall", -1)) != 0 or int(cnt_2f.get("door", -1)) != 0:
		return "lens(d): 2F should have 0 veil cells, got %s" % str(cnt_2f)
	iv.switch_floor(0, Vector2i(10, 3), "S")
	var cnt_back: Dictionary = iv.call("get_veil_sprite_counts_for_test") as Dictionary
	if int(cnt_back.get("wall", -1)) != 6 or int(cnt_back.get("door", -1)) != 2 or not iv._npc_entries_by_pos.has(Vector2i(18, 3)) or iv.is_tile_passable_for_walker(18, 3):
		return "lens(d): veil cells/ghost lost after floor switch back to 1F: %s" % str(cnt_back)

	return ""
