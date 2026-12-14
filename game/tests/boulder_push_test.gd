extends Node

## game/tests/boulder_push_test.gd — Lift Gloves Outdoor & Indoor Boulder Pushing Tests (Item 188 / M250, Decision 141)
## Contract: docs/agent_execution_guide.md §3.1b; docs/implementation_plan_caricature_rollout.md §5.10.

const MainScript := preload("res://scenes/main.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const CaricatureWalkerGridRef := preload("res://world/caricature/caricature_walker_grid.gd")
const TileSynth2Ref := preload("res://world/tile_synth/tile_synth2.gd")
const InteriorMapRef := preload("res://world/interior/interior_map.gd")
const InteriorViewRef := preload("res://world/interior/interior_view.gd")
const FieldObstacleServiceRef := preload("res://explore/field_obstacle_service.gd")

const TEST_ROOT := "user://test/boulder_push"
const TEST_DB_PATH := "user://test/boulder_push/test.db"
const TEST_DB_TMP := "user://test/boulder_push/test.db.tmp"
const FRAME_DT: float = 1.0 / 60.0

const MSG_CAN_PUSH := "The Lift Gloves can shift this boulder. Walk into it to push it."
const MSG_BLOCKED := "The boulder won't budge. Something is in the way."
const MSG_NO_GLOVES := "A heavy boulder blocks the way. It won't move by hand."

var _spawned_nodes: Array = []


static func _rm_tree(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path):
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
		return
	var da := DirAccess.open(abs_path)
	if da != null:
		da.list_dir_begin()
		var fn := da.get_next()
		while not fn.is_empty():
			if fn != "." and fn != "..":
				var child := abs_path.path_join(fn)
				if da.current_is_dir():
					_rm_tree(child)
				else:
					DirAccess.remove_absolute(child)
			fn = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(abs_path)


func _cleanup() -> void:
	for n in _spawned_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_spawned_nodes.clear()
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var abs_p := ProjectSettings.globalize_path(TEST_DB_PATH + str(suf))
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
	_rm_tree(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _init_test_db() -> void:
	_cleanup()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:washington-dc")
	var now := int(Time.get_unix_time_from_system())
	for aid in [
		"hood:washington-dc:georgetown",
		"hood:washington-dc:dupont-circle",
		"hood:washington-dc:national-mall",
		"hood:washington-dc:lincoln-memorial",
	]:
		DB.upsert_neighbourhood_state(aid, "city:washington-dc", 2, "pick", now)


func _close_dlg(dlg: Control) -> void:
	if dlg != null and is_instance_valid(dlg) and dlg.visible:
		if dlg.has_method("close"):
			dlg.call("close")
		else:
			dlg.visible = false


func _open_interior(iid: String, floor_idx: int, spawn_tile: Vector2i, facing: String) -> Node:
	var iv := InteriorViewRef.new()
	add_child(iv)
	_spawned_nodes.append(iv)
	iv.load_interior(InteriorMapRef.resolve_interior_path(iid), floor_idx, "res://assets", true)
	iv.enable_walking(spawn_tile, facing, {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:lincoln-memorial", "return_x": 10, "return_y": 10}, null, DB)
	return iv


func _run_checks() -> String:
	_init_test_db()
	var main_node: Node2D = MainScript.new()
	_spawned_nodes.append(main_node)
	var mv: Node = main_node.distort_to_place("city:washington-dc", true, self)
	if mv == null:
		return "(a): distort_to_place returned null"
	_spawned_nodes.append(mv)
	var grid: Variant = mv.get_walker_grid()
	var walker: PlayerWalker = mv.get_player_walker()
	if grid == null or walker == null:
		return "(a): missing walker_grid or player_walker"
	var geo := "hood:washington-dc:georgetown"
	var geo_comp: Dictionary = mv._caricature_compiled_by_area[geo]
	var dlg: Control = mv.get_dialogue_box()

	# (a) Outdoor boulder push in Georgetown (9,29) -> (8,29) over 16 frames with Lift Gloves, then blocked by tree at (7,29)
	DB.set_key_item_flag("lift_gloves", 1, 1)
	mv.place_player_in_area(geo, Vector2i(10, 29), "W")
	var start_g: Vector2i = walker.grid_pos
	walker.step_simulation(FRAME_DT, Vector2i(-1, 0), false)
	if not mv.has_method("is_boulder_pushing") or not bool(mv.call("is_boulder_pushing")):
		return "(a): walking West into Georgetown (9,29) with lift_gloves did not start boulder push"
	if walker.grid_pos != start_g:
		return "(a): player moved during boulder push (%s != %s)" % [str(walker.grid_pos), str(start_g)]
	if walker.input_enabled:
		return "(a): player input was not locked during 16-frame boulder slide"
	if walker.is_bumping():
		return "(a): player remained in BUMPING state during boulder push"
	for fi in range(15):
		mv._process(FRAME_DT)
		if not bool(mv.call("is_boulder_pushing")):
			return "(a): boulder slide ended too early at frame %d (expected 16)" % (fi + 1)
	mv._process(FRAME_DT)
	if bool(mv.call("is_boulder_pushing")):
		return "(a): boulder slide did not finish after 16 frames"
	if not walker.input_enabled:
		return "(a): player input remained locked after 16-frame boulder slide"
	if walker.grid_pos != start_g:
		return "(a): player position drifted after boulder slide"
	if not grid.has_boulder_at(geo, 8, 29) or grid.has_boulder_at(geo, 9, 29):
		return "(a): outdoor boulder grid state wrong after push ((8,29)=%s (9,29)=%s)" % [str(grid.has_boulder_at(geo, 8, 29)), str(grid.has_boulder_at(geo, 9, 29))]
	if not grid.is_local_tile_walkable(geo, 9, 29) or grid.is_local_tile_walkable(geo, 8, 29):
		return "(a): outdoor walkability wrong after push ((9,29)=%s (8,29)=%s)" % [str(grid.is_local_tile_walkable(geo, 9, 29)), str(grid.is_local_tile_walkable(geo, 8, 29))]

	# Walk onto vacated (9,29) and push West again into tree at (7,29) -> bump only, no dialogue, boulder stays at (8,29)
	mv.place_player_in_area(geo, Vector2i(9, 29), "W")
	walker.step_simulation(FRAME_DT, Vector2i(-1, 0), false)
	if bool(mv.call("is_boulder_pushing")) or not walker.is_bumping():
		return "(a): blocked outdoor push should bump without pushing"
	if dlg != null and dlg.visible:
		return "(a): blocked outdoor push popped dialogue unexpectedly"
	if not grid.has_boulder_at(geo, 8, 29):
		return "(a): blocked outdoor boulder moved off (8,29)"

	# (b) Talk lines (blocked with gloves -> reset -> open with gloves -> without gloves + bump)
	if not mv.trigger_interact_for_walker() or str(dlg.current_text()) != MSG_BLOCKED:
		return "(b): blocked boulder talk line wrong: '%s'" % (str(dlg.current_text()) if dlg != null else "<null>")
	_close_dlg(dlg)

	# (c) Leaving area resets outdoor boulder to (9,29) and nothing was written to SQLite
	var gate_cnt_before: int = DB.query_rows("SELECT COUNT(*) AS c FROM opened_gate;")[0]["c"]
	mv.place_player_in_area("camp:washington-dc", Vector2i(16, 16), "S")
	var gate_cnt_after: int = DB.query_rows("SELECT COUNT(*) AS c FROM opened_gate;")[0]["c"]
	if gate_cnt_before != 0 or gate_cnt_after != 0:
		return "(c): boulder push touched opened_gate table (%d -> %d)" % [gate_cnt_before, gate_cnt_after]
	if not grid.has_boulder_at(geo, 9, 29) or grid.has_boulder_at(geo, 8, 29):
		return "(c): leaving area did not reset Georgetown boulder to (9,29)"

	# Talk with Lift Gloves when behind tile (8,29) is open
	mv.place_player_in_area(geo, Vector2i(10, 29), "W")
	if not mv.trigger_interact_for_walker() or str(dlg.current_text()) != MSG_CAN_PUSH:
		return "(b): open boulder talk line with Lift Gloves wrong: '%s'" % str(dlg.current_text())
	_close_dlg(dlg)

	# Without Lift Gloves: walk bumps with no dialogue, talk shows MSG_NO_GLOVES
	DB.execute_query("DELETE FROM key_item_flag;")
	mv.place_player_in_area(geo, Vector2i(10, 29), "W")
	walker.step_simulation(FRAME_DT, Vector2i(-1, 0), false)
	if bool(mv.call("is_boulder_pushing")) or not walker.is_bumping() or (dlg != null and dlg.visible):
		return "(b): without Lift Gloves walking into boulder should bump silently"
	if not grid.has_boulder_at(geo, 9, 29):
		return "(b): boulder moved without Lift Gloves"
	mv.place_player_in_area(geo, Vector2i(10, 29), "W")
	if not mv.trigger_interact_for_walker() or str(dlg.current_text()) != MSG_NO_GLOVES:
		return "(b): boulder talk without Lift Gloves wrong: '%s'" % str(dlg.current_text())
	_close_dlg(dlg)

	# (d) Indoor boulder push in dc:lincoln-memorial B1 (7,9) + gust-arrow guard in dc:washington-monument 2F (8,3)
	var iv_lm := _open_interior("dc:lincoln-memorial", 1, Vector2i(8, 9), "W")
	var iv_w: PlayerWalker = iv_lm.get_player_walker()
	var iv_dlg: Control = iv_lm.get_dialogue_box()
	# Without gloves: bump silently + MSG_NO_GLOVES on talk
	iv_w.step_simulation(FRAME_DT, Vector2i(-1, 0), false)
	if bool(iv_lm.call("is_boulder_pushing")) or not iv_w.is_bumping() or (iv_dlg != null and iv_dlg.visible):
		return "(d): indoor boulder without gloves should bump silently"
	iv_w.place_at(Vector2i(8, 9), "W")
	if not iv_lm.trigger_interact_for_walker() or str(iv_dlg.current_text()) != MSG_NO_GLOVES:
		return "(d): indoor boulder talk without gloves wrong: '%s'" % str(iv_dlg.current_text())
	_close_dlg(iv_dlg)

	# With Lift Gloves: talk open, push West (7,9) -> (6,9) over 16 frames, player stays at (8,9)
	DB.set_key_item_flag("lift_gloves", 1, 1)
	if not iv_lm.trigger_interact_for_walker() or str(iv_dlg.current_text()) != MSG_CAN_PUSH:
		return "(d): indoor boulder open talk wrong: '%s'" % str(iv_dlg.current_text())
	_close_dlg(iv_dlg)
	iv_w.step_simulation(FRAME_DT, Vector2i(-1, 0), false)
	if not bool(iv_lm.call("is_boulder_pushing")) or iv_w.input_enabled or iv_w.grid_pos != Vector2i(8, 9):
		return "(d): indoor boulder push did not start cleanly"
	for fi2 in range(15):
		iv_lm._process(FRAME_DT)
		if not bool(iv_lm.call("is_boulder_pushing")):
			return "(d): indoor boulder slide ended too early at frame %d" % (fi2 + 1)
	iv_lm._process(FRAME_DT)
	if bool(iv_lm.call("is_boulder_pushing")) or not iv_w.input_enabled or iv_w.grid_pos != Vector2i(8, 9):
		return "(d): indoor boulder slide did not finish cleanly after 16 frames"
	if not iv_lm.is_tile_passable_for_walker(7, 9) or iv_lm.is_tile_passable_for_walker(6, 9):
		return "(d): indoor _block_mask wrong after push ((7,9)=%s (6,9)=%s)" % [str(iv_lm.is_tile_passable_for_walker(7, 9)), str(iv_lm.is_tile_passable_for_walker(6, 9))]

	# Leaving floor resets indoor boulder back to (7,9)
	iv_lm.switch_floor(0, Vector2i(7, 11), "S")
	iv_lm.switch_floor(1, Vector2i(8, 9), "W")
	if iv_lm.is_tile_passable_for_walker(7, 9) or not iv_lm.is_tile_passable_for_walker(6, 9):
		return "(d): switching floor did not reset indoor boulder back to (7,9)"

	# Washington Monument 2F (8,3): railing N (8,2) and gust arrows S (8,4) / E (9,3) blocked; open stone W (7,3) allowed
	var iv_wm := _open_interior("dc:washington-monument", 1, Vector2i(8, 4), "N")
	if bool(iv_wm.call("can_push_indoor_boulder_to", Vector2i(8, 2))):
		return "(d): monument 2F allowed push onto railing (8,2)"
	if bool(iv_wm.call("can_push_indoor_boulder_to", Vector2i(8, 4))) or bool(iv_wm.call("can_push_indoor_boulder_to", Vector2i(9, 3))):
		return "(d): monument 2F allowed push onto gust arrow"
	if not bool(iv_wm.call("can_push_indoor_boulder_to", Vector2i(7, 3))):
		return "(d): monument 2F rejected open stone (7,3)"

	# (e) Target-tile rejection checks outdoors: water, wall/tree, door, person, uncollected item ball, second boulder
	var geo_w: int = int(geo_comp["w"])
	var geo_h: int = int(geo_comp["h"])
	var geo_cls: PackedByteArray = geo_comp["class"]
	var found_water := false
	var found_tree := false
	var found_door := false
	var found_ball := false
	for y in range(2, geo_h - 2):
		for x in range(2, geo_w - 2):
			var c: int = geo_cls[y * geo_w + x]
			if not found_water and c == TileSynth2Ref.TILE_WATER:
				found_water = true
				if grid.can_push_boulder_to(geo, x, y):
					return "(e): can_push_boulder_to accepted TILE_WATER at (%d,%d)" % [x, y]
			elif not found_tree and c == TileSynth2Ref.TILE_TREE:
				found_tree = true
				if grid.can_push_boulder_to(geo, x, y):
					return "(e): can_push_boulder_to accepted TILE_TREE at (%d,%d)" % [x, y]
			elif not found_door and c == TileSynth2Ref.TILE_DOOR:
				found_door = true
				if grid.can_push_boulder_to(geo, x, y):
					return "(e): can_push_boulder_to accepted TILE_DOOR at (%d,%d)" % [x, y]
			elif not found_ball and c == TileSynth2Ref.TILE_ITEM_BALL:
				found_ball = true
				if grid.can_push_boulder_to(geo, x, y):
					return "(e): can_push_boulder_to accepted TILE_ITEM_BALL at (%d,%d)" % [x, y]
	if not found_water or not found_tree or not found_door or not found_ball:
		return "(e): failed to locate target tile classes in Georgetown (%s/%s/%s/%s)" % [str(found_water), str(found_tree), str(found_door), str(found_ball)]
	var people_geo: Array = geo_comp.get("people", [])
	if people_geo.is_empty():
		return "(e): no outdoor people in Georgetown"
	var p0: Dictionary = people_geo[0]
	if grid.can_push_boulder_to(geo, int(p0["x"]), int(p0["y"])):
		return "(e): can_push_boulder_to accepted outdoor person tile"
	if grid.can_push_boulder_to(geo, 9, 29):
		return "(e): can_push_boulder_to accepted existing boulder tile (9,29)"
	# Explicit map-edge & outer-border checks (§3.1b step 5(b))
	for edge_pt in [
		Vector2i(0, 29),
		Vector2i(1, 29),
		Vector2i(geo_w - 1, 29),
		Vector2i(geo_w - 2, 29),
		Vector2i(9, 0),
		Vector2i(9, geo_h - 1),
	]:
		if grid.can_push_boulder_to(geo, edge_pt.x, edge_pt.y):
			return "(e): can_push_boulder_to accepted map-edge/border tile %s" % str(edge_pt)

	return ""


func run_test() -> bool:
	var err := _run_checks()
	_cleanup()
	if not err.is_empty():
		push_error("FAIL [boulder_push_test]: " + err)
		return false
	print("[BOULDER PUSH TEST OK] a_outdoor_push=PASS b_talk_and_bump=PASS c_area_reset=PASS d_indoor_push=PASS e_rejections=PASS")
	return true
