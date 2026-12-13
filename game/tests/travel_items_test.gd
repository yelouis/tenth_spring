extends Node

## game/tests/travel_items_test.gd — Item 163 (M224 / P7-3) Bicycle (item 427) & Exit Rope (item 78) Tests
const MapViewScene := preload("res://world/map_view.tscn")
const MainScript := preload("res://scenes/main.gd")
const CaricatureWalkerGrid := preload("res://world/caricature/caricature_walker_grid.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")

const TEST_DB_PATH: String = "user://test/travel_items_test.db"
const TEST_TMP_PATH: String = "user://test/travel_items_test.db.tmp"
const TRAVEL_ITEMS_PATH: String = "res://explore/travel_items_service.gd"
const EXPEDITION_RECOVERY_PATH: String = "res://explore/expedition_recovery.gd"

func _fail(msg: String) -> bool:
	push_error("FAIL [travel_items_test]: " + msg)
	return false

func _rm_db_files() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var p := TEST_DB_PATH + str(suf)
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)

func _cleanup(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null: n.get_parent().remove_child(n)
			n.free()
	_rm_db_files()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _reset_db() -> void:
	_rm_db_files()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")

func _load_trv() -> Script:
	return load(TRAVEL_ITEMS_PATH) as Script if ResourceLoader.exists(TRAVEL_ITEMS_PATH) else null

func _find_lamp_cost(entries: Array, dest_area_id: String) -> int:
	for e_v in entries:
		if e_v is Dictionary and str((e_v as Dictionary).get("dest_area_id", "")) == dest_area_id:
			return int((e_v as Dictionary).get("cost_min", -1))
	return -1

func _case_has_bicycle_pocket8_and_blackout_survival() -> bool:
	var trv := _load_trv()
	if trv == null: return _fail("missing " + TRAVEL_ITEMS_PATH)
	_reset_db()
	if bool(trv.call("has_bicycle", DB)): return _fail("empty bag reported has_bicycle=true")
	DB.set_inventory_item(1, 427, 1)
	if bool(trv.call("has_bicycle", DB)): return _fail("pocket-1 item 427 wrongly reported has_bicycle=true")
	DB.set_inventory_item(1, 427, 0); DB.set_inventory_item(8, 427, 1)
	if not bool(trv.call("has_bicycle", DB)): return _fail("pocket-8 item 427 failed has_bicycle=true")
	if ResourceLoader.exists(EXPEDITION_RECOVERY_PATH):
		(load(EXPEDITION_RECOVERY_PATH) as Script).call("blackout_to_home", DB, {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:georgetown", "tile_x": 40, "tile_y": 50, "game_day": 1})
		if not bool(trv.call("has_bicycle", DB)): return _fail("bicycle in pocket 8 did not survive blackout")
	return true

func _case_bicycle_halves_all_five_travel_time_sites() -> bool:
	var trv := _load_trv()
	if trv == null: return _fail("missing " + TRAVEL_ITEMS_PATH)
	_reset_db()
	var now := int(Time.get_unix_time_from_system())
	for aid in ["hood:washington-dc:national-mall", "hood:washington-dc:capitol-hill", "hood:washington-dc:georgetown"]:
		DB.upsert_neighbourhood_state(aid, "city:washington-dc", 2, "pick", now)
	DB.set_world_clock_minutes(600)
	var mv := MapViewScene.instantiate(); mv.set_force_no_rom(true); add_child(mv)
	if not mv.load_place("city:washington-dc", true): _cleanup([mv]); return _fail("MapView.load_place failed")
	mv.get_player_walker().live_input_enabled = false

	# --- WITHOUT BICYCLE (5 sites) ---
	var board: Control = mv.open_board()
	if int((board.get_row_info("hood:washington-dc:georgetown") as Dictionary).get("trip_min", -1)) != 10 or int((board.get_row_info("hood:washington-dc:capitol-hill") as Dictionary).get("trip_min", -1)) != 6:
		_cleanup([mv]); return _fail("WaypostBoard foot times wrong")
	board.visible = false
	mv.place_player_in_area("hood:washington-dc:capitol-hill", Vector2i(-1, -1), "S", false)
	var lf: Control = mv.open_lamp_menu()
	if _find_lamp_cost(lf.get_entries(), "camp:washington-dc") != 6 or _find_lamp_cost(lf.get_entries(), "hood:washington-dc:georgetown") != 15:
		_cleanup([mv]); return _fail("LampMenu foot times wrong")
	lf.visible = false
	mv.place_player_in_area("camp:washington-dc", Vector2i(-1, -1), "S", false)
	var t0 := int(mv.get_world_clock().game_epoch_minutes)
	mv.travel_to_area_via_waypost("hood:washington-dc:georgetown", false)
	if int(mv.get_world_clock().game_epoch_minutes) - t0 != 10: _cleanup([mv]); return _fail("waypost travel foot cost != 10")
	if str((mv._is_route_end_sign("route:washington-dc:q-street#1", "Q Street", Vector2i(0, 0)) as Dictionary).get("text", "")).find("7 min") < 0:
		_cleanup([mv]); return _fail("route sign foot cost != 7 min")

	# --- WITH BICYCLE (item 427, pocket 8 -> 5 sites halved) ---
	DB.set_inventory_item(8, 427, 1)
	board = mv.open_board()
	if int((board.get_row_info("hood:washington-dc:georgetown") as Dictionary).get("trip_min", -1)) != 5 or int((board.get_row_info("hood:washington-dc:capitol-hill") as Dictionary).get("trip_min", -1)) != 3:
		_cleanup([mv]); return _fail("WaypostBoard bike times wrong")
	board.visible = false
	mv.place_player_in_area("hood:washington-dc:capitol-hill", Vector2i(-1, -1), "S", false)
	var lb: Control = mv.open_lamp_menu()
	if _find_lamp_cost(lb.get_entries(), "camp:washington-dc") != 3 or _find_lamp_cost(lb.get_entries(), "hood:washington-dc:georgetown") != 8:
		_cleanup([mv]); return _fail("LampMenu bike times wrong")
	lb.visible = false
	mv.place_player_in_area("hood:washington-dc:georgetown", Vector2i(-1, -1), "S", false)
	var t1 := int(mv.get_world_clock().game_epoch_minutes)
	mv.travel_to_area_via_waypost("camp:washington-dc", false)
	if int(mv.get_world_clock().game_epoch_minutes) - t1 != 5: _cleanup([mv]); return _fail("waypost travel bike cost != 5")
	if str((mv._is_route_end_sign("route:washington-dc:q-street#1", "Q Street", Vector2i(0, 0)) as Dictionary).get("text", "")).find("4 min") < 0:
		_cleanup([mv]); return _fail("route sign bike cost != 4 min")
	if str(mv.format_resume_banner("city:washington-dc", "hood:washington-dc:georgetown", "Washington DC", false)).find("10 min") < 0 \
			or str(mv.format_resume_banner("city:washington-dc", "hood:washington-dc:georgetown", "Washington DC", true)).find("5 min") < 0:
		_cleanup([mv]); return _fail("format_resume_banner bike mismatch")
	remove_child(mv); mv.free()
	return true

func _case_exit_rope_indoor_monument_3f_and_outdoor_refusal() -> bool:
	var trv := _load_trv()
	if trv == null: return _fail("missing " + TRAVEL_ITEMS_PATH)
	_reset_db()
	DB.upsert_neighbourhood_state("hood:washington-dc:national-mall", "city:washington-dc", 2, "pick", int(Time.get_unix_time_from_system()))
	DB.set_inventory_item(1, 78, 2)
	var m := MainScript.new() as Node2D; m.set_meta("skip_ready_boot", true); add_child(m)
	var mv: Node = m.distort_to_place("city:washington-dc", true, m)
	mv.get_player_walker().live_input_enabled = false
	var nm_comp: Dictionary = mv._caricature_compiled_by_area["hood:washington-dc:national-mall"]
	var door_x := 78; var door_y := 47
	for d_v in nm_comp.get("doors", []):
		if d_v is Dictionary and str((d_v as Dictionary).get("interior", "")) == "dc:washington-monument":
			door_x = int((d_v as Dictionary).get("x", 78)); door_y = int((d_v as Dictionary).get("y", 46)) + 1; break
	var ret_info := {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:national-mall", "return_x": door_x, "return_y": door_y}
	var iv: Node = m.enter_interior_from_map(mv, "dc:washington-monument", ret_info, 0, Vector2i(-1, -1), "N", m)
	if iv == null: _cleanup([m]); return _fail("failed to enter dc:washington-monument")
	iv.get_player_walker().live_input_enabled = false; iv.switch_floor(2, Vector2i(2, 2), "S") # 3F
	var ur: Dictionary = iv.use_exit_rope()
	var landed := CaricatureWalkerGrid.global_to_local(nm_comp, mv.get_player_walker().grid_pos.x, mv.get_player_walker().grid_pos.y)
	if not bool(ur.get("ok", false)) or not bool(ur.get("consumed", false)) or not bool(ur.get("exited", false)) or DB.get_inventory_qty(78, 1) != 1 \
			or not mv.visible or mv.get_current_walk_area_id() != "hood:washington-dc:national-mall" or landed != Vector2i(door_x, door_y) \
			or mv.get_player_walker().facing != "S" or str(DB.get_player_session().get("interior_id", "x")) != "":
		_cleanup([m]); return _fail("indoor exit rope failed: res=%s landed=%s" % [str(ur), str(landed)])
	# Outdoors: refused & NOT consumed
	var o_res: Dictionary = trv.call("use_exit_rope", DB, {"in_interior": false})
	if bool(o_res.get("ok", true)) or str(o_res.get("reason", "")) != "not_in_interior" or bool(o_res.get("consumed", true)) or DB.get_inventory_qty(78, 1) != 1:
		_cleanup([m]); return _fail("outdoor exit rope not refused: %s" % str(o_res))
	# Indoors with 0 qty: refused
	DB.set_inventory_item(1, 78, 0)
	var iv2: Node = m.enter_interior_from_map(mv, "dc:washington-monument", ret_info, 0, Vector2i(-1, -1), "N", m)
	var nr: Dictionary = iv2.use_exit_rope()
	if bool(nr.get("ok", true)) or str(nr.get("reason", "")) != "no_item" or bool(nr.get("consumed", true)):
		_cleanup([m]); return _fail("missing item 78 not refused: %s" % str(nr))
	remove_child(m); m.free()
	return true

func _case_trip_clears_banner() -> bool:
	_reset_db()
	var now := int(Time.get_unix_time_from_system())
	for aid in ["hood:washington-dc:national-mall", "hood:washington-dc:capitol-hill"]:
		DB.upsert_neighbourhood_state(aid, "city:washington-dc", 2, "pick", now)
	var mv := MapViewScene.instantiate()
	mv.set_force_no_rom(true)
	add_child(mv)
	if not mv.load_place("city:washington-dc", true):
		_cleanup([mv]); return _fail("MapView.load_place failed")
	if not mv.enable_walk_mode("camp:washington-dc", Vector2i(31, 26), "S"):
		_cleanup([mv]); return _fail("MapView.enable_walk_mode failed")
	mv.get_player_walker().live_input_enabled = false
	var banner_panel := mv.get_node_or_null("AttributionUI/WalkBannerPanel") as PanelContainer
	if banner_panel == null:
		_cleanup([mv]); return _fail("AttributionUI/WalkBannerPanel missing")

	# Vector 1: The board's Go clears a banner and keeps it hidden for 5 s (300 frames), while showing the toast.
	var arrival_banner := "You are in Washington DC. You have what you carry. The way home is this Waypost."
	mv.show_banner(arrival_banner)
	if not banner_panel.visible:
		_cleanup([mv]); return _fail("vector 1: WalkBannerPanel not visible after show_banner")
	mv._on_board_go_requested("hood:washington-dc:national-mall")
	if str(mv.get_current_walk_area_id()) != "hood:washington-dc:national-mall":
		var got_area := str(mv.get_current_walk_area_id())
		_cleanup([mv]); return _fail("vector 1: expected national-mall after board Go, got '%s'" % got_area)
	if banner_panel.visible or str(mv.get_last_banner_text()) != "":
		var msg1 := "vector 1: board Go left banner visible=%s text='%s'" % [str(banner_panel.visible), str(mv.get_last_banner_text())]
		_cleanup([mv]); return _fail(msg1)
	if str(mv.get_last_toast_text()) != "National Mall (took 2 min)":
		var got_toast := str(mv.get_last_toast_text())
		_cleanup([mv]); return _fail("vector 1: expected toast 'National Mall (took 2 min)', got '%s'" % got_toast)
	for _i in range(300):
		mv._process(1.0 / 60.0)
	if banner_panel.visible or str(mv.get_last_banner_text()) != "":
		var msg1b := "vector 1: banner reappeared after 300 frames visible=%s text='%s'" % [str(banner_panel.visible), str(mv.get_last_banner_text())]
		_cleanup([mv]); return _fail(msg1b)

	# Vector 2: A lamp trip clears a banner.
	mv.show_banner("x")
	if not banner_panel.visible:
		_cleanup([mv]); return _fail("vector 2: WalkBannerPanel not visible after show_banner('x')")
	mv._on_lamp_travel_requested("camp:washington-dc", 0)
	if str(mv.get_current_walk_area_id()) != "camp:washington-dc":
		var got_area2 := str(mv.get_current_walk_area_id())
		_cleanup([mv]); return _fail("vector 2: expected camp after lamp trip, got '%s'" % got_area2)
	if banner_panel.visible or str(mv.get_last_banner_text()) != "":
		var msg2 := "vector 2: lamp trip left banner visible=%s text='%s'" % [str(banner_panel.visible), str(mv.get_last_banner_text())]
		_cleanup([mv]); return _fail(msg2)

	# Vector 3: A refused trip leaves the banner alone.
	if NeighbourhoodProgress.can_go(DB, "hood:washington-dc:woodley-park"):
		_cleanup([mv]); return _fail("vector 3: expected woodley-park locked after _reset_db")
	mv.show_banner("y")
	if not banner_panel.visible:
		_cleanup([mv]); return _fail("vector 3: WalkBannerPanel not visible after show_banner('y')")
	var refused_ok: bool = mv.travel_to_area_via_waypost("hood:washington-dc:woodley-park", true)
	if refused_ok:
		_cleanup([mv]); return _fail("vector 3: locked woodley-park trip unexpectedly returned true")
	if str(mv.get_current_walk_area_id()) != "camp:washington-dc":
		var got_area3 := str(mv.get_current_walk_area_id())
		_cleanup([mv]); return _fail("vector 3: refused trip changed area to '%s'" % got_area3)
	if not banner_panel.visible or str(mv.get_last_banner_text()) != "y":
		var msg3 := "vector 3: refused trip altered banner visible=%s text='%s'" % [str(banner_panel.visible), str(mv.get_last_banner_text())]
		_cleanup([mv]); return _fail(msg3)

	remove_child(mv); mv.free()
	return true

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe(): return _fail("DB.assert_test_safe failed")
	var cases := [
		["has_bicycle_pocket8_and_blackout_survival", Callable(self, "_case_has_bicycle_pocket8_and_blackout_survival")],
		["bicycle_halves_all_five_travel_time_sites", Callable(self, "_case_bicycle_halves_all_five_travel_time_sites")],
		["exit_rope_indoor_monument_3f_and_outdoor_refusal", Callable(self, "_case_exit_rope_indoor_monument_3f_and_outdoor_refusal")],
		["trip_clears_banner", Callable(self, "_case_trip_clears_banner")],
	]
	for pair in cases:
		if not bool((pair[1] as Callable).call()): _cleanup(); return false
		print("  [PASS] travel_items_test::%s" % str(pair[0]))
	_cleanup()
	print("[TRAVEL ITEMS OK] %d/%d cases" % [cases.size(), cases.size()])
	return true
