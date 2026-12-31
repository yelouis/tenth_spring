extends Node

## game/tests/ui_layout_960x640_test.gd — Item 78 (Decision 81: F93, F94, F95, F96 + camp buttons)
## Verifies:
##   1. F93: WaypostBoard fits inside 960x640 (non-demo & demo modes, including Open/Go/DemoWalk/DemoFinish)
##   2. F94: Home and "Where is home?" fill the screen under a Node2D parent (Main), with every window inside it
##   3. F95: WalkBannerPanel sits cleanly below WalkHudPanel with no overlap
##   4. F96: InteriorView.format_floor_banner_title never repeats the building title across all 95 DC interiors
##   5. Camp buttons: ReturnHomeButton & BoardButton stay hidden everywhere in camp while walking

const WaypostBoardScene := preload("res://scenes/waypost_board.tscn")
const LampMenuScene := preload("res://scenes/lamp_menu.tscn")
const HomeHubScene := preload("res://scenes/home_hub.tscn")
const HomePickScreenRef := preload("res://ui/home_pick_screen.gd")
const MapViewScene := preload("res://world/map_view.tscn")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")

const TEST_DB_PATH := "user://test/ui_layout_960x640_test.db"
const TEST_TMP_PATH := "user://test/ui_layout_960x640_test.db.tmp"

func _cleanup(mv: Node = null) -> void:
	NeighbourhoodProgress.set_demo_override_for_tests(-1)
	if mv != null and is_instance_valid(mv):
		if mv.get_parent() != null:
			mv.get_parent().remove_child(mv)
		mv.free()
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _key(sc: Control, kc: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = kc
	e.pressed = true
	sc._input(e)

func _click(sc: Control, at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	sc._input(e)

## Every city's board, in the games' letters and in the tests' own: each neighbourhood chosen in turn, all its words fit, its line and its button stand on the screen,
## and no two things to click lie over one another (a line's button on its own line apart).
func _check_waypost_board_fits_960x640(demo_flag: bool, label: String) -> bool:
	NeighbourhoodProgress.set_demo_override_for_tests(1 if demo_flag else 0)
	var board: Control = WaypostBoardScene.instantiate()
	add_child(board)
	var why := ""
	for no_rom in [true, false]:
		board.set("_no_rom", no_rom)
		for city in ["city:washington-dc", "city:philadelphia", "city:pittsburgh", "city:new-york"]:
			board.open_for_place(city, DB)
			var ids: Array = (board.get_layout_rects()["rows"] as Dictionary).keys()
			if ids.size() != 8:
				why = "%s: expected 8 neighbourhoods, got %d" % [city, ids.size()]
			for i in ids.size():
				if board.get("_idx") != i:
					why = "%s: Down didn't reach line %d" % [city, i]
				if not (board.get_overflow_entries() as Array).is_empty():
					why = "%s, line %d: words don't fit: %s" % [city, i, str(board.get_overflow_entries()[0])]
				var lr: Dictionary = board.get_layout_rects()
				var alone: Array = (lr["rows"] as Dictionary).values() + (lr["demo"] as Dictionary).values() + [lr["close"]]
				for a in alone.size():
					if not Rect2(0, 0, 960, 640).encloses(alone[a]):
						why = "%s, line %d: %s leaves the screen" % [city, i, str(alone[a])]
					for b in a:
						if (alone[a] as Rect2).intersects(alone[b]):
							why = "%s, line %d: %s lies over %s" % [city, i, str(alone[a]), str(alone[b])]
				for id in lr["buttons"]:
					if not (lr["rows"][id] as Rect2).encloses(lr["buttons"][id]):
						why = "%s: the button of %s leaves its line" % [city, str(id)]
				_key(board, KEY_DOWN)
	board.free()
	if not why.is_empty():
		push_error("FAIL [F93 %s]: %s" % [label, why])
	return why.is_empty()

## The board by its keys and by the mouse alone: opening a neighbourhood, going there, a locked one, and leaving.
func _check_board_keys_and_mouse() -> bool:
	NeighbourhoodProgress.set_demo_override_for_tests(0)
	var board: Control = WaypostBoardScene.instantiate()
	add_child(board)
	var went: Array[String] = []
	var left := [0]
	board.go_requested.connect(func(aid: String): went.append(aid))
	board.closed.connect(func(): left[0] += 1)
	board.open_for_place("city:philadelphia", DB)
	var first := str(((board.get_layout_rects()["buttons"] as Dictionary).keys() as Array)[0])
	var why := ""
	_click(board, (board.get_layout_rects()["buttons"][first] as Rect2).get_center())
	if not bool(board.get_row_info(first)["has_go"]) or not went.is_empty() or not board.visible:
		why = "a click on Open must open it and stay on the board"
	_click(board, (board.get_layout_rects()["rows"][first] as Rect2).get_center())
	if not went.is_empty() or not board.visible:
		why = "a click on a line must only choose it"
	_key(board, KEY_ENTER)
	if went != [first] or board.visible:
		why = "Enter on an open neighbourhood must go there: %s" % str(went)
	board.open_for_place("city:philadelphia", DB)
	for id in (board.get_layout_rects()["rows"] as Dictionary):
		if str(board.get_row_info(id)["state_text"]) == "Locked":
			_click(board, (board.get_layout_rects()["rows"][id] as Rect2).get_center())
			_key(board, KEY_ENTER)
			break
	if went.size() != 1 or not board.visible:
		why = "Enter on a locked neighbourhood must do nothing"
	_key(board, KEY_X)
	board.open_for_place("city:philadelphia", DB)
	_click(board, (board.get_layout_rects()["close"] as Rect2).get_center())
	if left[0] != 2 or board.visible:
		why = "X and Close must each leave the board"
	board.free()
	if not why.is_empty():
		push_error("FAIL [board keys and mouse]: " + why)
	return why.is_empty()

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		push_error("FAIL [Item 78]: DB.assert_test_safe failed")
		return false
	_cleanup()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()

	# 1. F93: WaypostBoard fits inside 960x640 in non-demo, demo (with Open/Go/DemoFinish),
	#    and demo with DemoWalk buttons visible (including a hood reachable from multiple routes).
	NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")
	NeighbourhoodProgress.open(DB, "hood:washington-dc:national-mall")
	NeighbourhoodProgress.enter(DB, "hood:washington-dc:national-mall")
	if not _check_waypost_board_fits_960x640(false, "non-demo"):
		_cleanup()
		return false
	if not _check_waypost_board_fits_960x640(true, "demo-open-go-finish"):
		_cleanup()
		return false
	# Open Lincoln Memorial (reachable via routes from Mall + Tidal Basin) to also stress DemoWalk buttons
	NeighbourhoodProgress.open(DB, "hood:washington-dc:tidal-basin")
	NeighbourhoodProgress.enter(DB, "hood:washington-dc:tidal-basin")
	NeighbourhoodProgress.finish(DB, "hood:washington-dc:national-mall")
	NeighbourhoodProgress.open(DB, "hood:washington-dc:lincoln-memorial")
	if not _check_waypost_board_fits_960x640(true, "demo-walk-routes"):
		_cleanup()
		return false
	if not _check_board_keys_and_mouse():
		_cleanup()
		return false
	NeighbourhoodProgress.set_demo_override_for_tests(-1)

	# 2. F94: Home fills the 960x640 screen even under a Node2D parent (like Main), and every window of Home and of "Where is home?" lies inside it (Decision 170).
	var sv := SubViewport.new()
	sv.size = Vector2i(960, 640)
	add_child(sv)
	var fake_main := Node2D.new()
	sv.add_child(fake_main)
	var hub: Control = HomeHubScene.instantiate()
	fake_main.add_child(hub)
	hub.call("open_menu")
	var pick: Control = HomePickScreenRef.new()
	fake_main.add_child(pick)
	pick.call("open", "user://test/no_such_cache", true)
	for scr in [hub, pick]:
		if not (scr as Control).size.is_equal_approx(Vector2(960.0, 640.0)):
			push_error("FAIL [F94]: %s did not size to 960x640 under a Node2D parent: %s" % [str(scr.name), str((scr as Control).size)])
			sv.queue_free()
			_cleanup()
			return false
		var windows: Array[Node] = (scr as Control).find_children("*", "NinePatchRect", true, false)
		if windows.is_empty():
			push_error("FAIL [F94]: %s has no window" % str(scr.name))
			sv.queue_free()
			_cleanup()
			return false
		for w in windows:
			if not Rect2(0, 0, 960, 640).encloses((w as Control).get_global_rect()):
				push_error("FAIL [F94]: %s's window %s runs off the screen: %s" % [str(scr.name), str(w.name), str((w as Control).get_global_rect())])
				sv.queue_free()
				_cleanup()
				return false
	sv.queue_free()

	# 3. F95 + Camp Buttons: WalkBannerPanel below WalkHudPanel, ReturnHome & Board hidden while walking in camp.
	var mv = MapViewScene.instantiate()
	mv.set_force_no_rom(true)
	add_child(mv)
	if not mv.load_place("city:washington-dc", true):
		push_error("FAIL [F95/Camp]: Failed to load DC")
		_cleanup(mv)
		return false
	if not mv.enable_walk_mode("camp:washington-dc", Vector2i(31, 26), "S"):
		push_error("FAIL [F95/Camp]: Failed to enter walk mode in camp")
		_cleanup(mv)
		return false

	var hud_panel := mv.get_node_or_null("AttributionUI/WalkHudPanel") as PanelContainer
	var banner_panel := mv.get_node_or_null("AttributionUI/WalkBannerPanel") as PanelContainer
	if hud_panel == null or banner_panel == null:
		push_error("FAIL [F95]: WalkHudPanel or WalkBannerPanel missing")
		_cleanup(mv)
		return false
	mv.show_banner("You are in Washington DC. You have what you carry. The way home is this Waypost.", 5.0)
	var hud_bottom: float = maxf(hud_panel.offset_bottom, hud_panel.offset_top + hud_panel.get_combined_minimum_size().y)
	if banner_panel.offset_top < hud_bottom:
		push_error("FAIL [F95]: WalkBannerPanel offset_top=%.1f overlaps WalkHudPanel bottom=%.1f" % [banner_panel.offset_top, hud_bottom])
		_cleanup(mv)
		return false

	var ret_btn := mv.get_node_or_null("AttributionUI/ReturnHomeButton") as Button
	var board_btn := mv.get_node_or_null("AttributionUI/BoardButton") as Button
	var back_btn := mv.get_node_or_null("AttributionUI/BackToCampButton") as Button
	for camp_tile in [Vector2i(31, 26), Vector2i(34, 26), Vector2i(20, 26)]:
		mv.enable_walk_mode("camp:washington-dc", camp_tile, "S")
		if (ret_btn != null and ret_btn.visible) or (board_btn != null and board_btn.visible) or (back_btn != null and back_btn.visible):
			push_error("FAIL [Camp buttons]: HUD buttons visible while walking at camp tile %s (ret=%s board=%s back=%s)" % [
				str(camp_tile),
				str(ret_btn.visible if ret_btn != null else false),
				str(board_btn.visible if board_btn != null else false),
				str(back_btn.visible if back_btn != null else false),
			])
			_cleanup(mv)
			return false
	if not mv.can_return_home():
		push_error("FAIL [Camp buttons]: can_return_home() must remain true in camp while walking (for LampMenu)")
		_cleanup(mv)
		return false

	# Non-walk camera inspection mode in camp still exposes the legacy buttons.
	mv.disable_walk_mode()
	mv.focus_on_area("camp:washington-dc", false)
	if ret_btn == null or board_btn == null or not ret_btn.visible or not board_btn.visible:
		push_error("FAIL [Camp buttons]: Non-walk inspection mode in camp should still show ReturnHome/Board")
		_cleanup(mv)
		return false

	# 4. F96: InteriorView banner title never repeats the building title across all 95 DC interiors.
	var shed_fmt: String = InteriorViewScript.format_floor_banner_title("Conservatory Tool Shed", "1F — Conservatory Tool Shed")
	if shed_fmt != "Conservatory Tool Shed — 1F":
		push_error("FAIL [F96]: Expected 'Conservatory Tool Shed — 1F', got '%s'" % shed_fmt)
		_cleanup(mv)
		return false
	var mon_fmt: String = InteriorViewScript.format_floor_banner_title("Washington Monument", "1F — Entry Lobby")
	if mon_fmt != "Washington Monument — 1F — Entry Lobby":
		push_error("FAIL [F96]: Expected 'Washington Monument — 1F — Entry Lobby', got '%s'" % mon_fmt)
		_cleanup(mv)
		return false

	var int_dirs := [
		"res://data/interiors/washington-dc",
		"res://data/interiors/washington-dc/houses",
	]
	var checked_interiors := 0
	var checked_floors := 0
	for int_dir in int_dirs:
		var files := DirAccess.get_files_at(int_dir)
		for fn in files:
			if not fn.ends_with(".json"):
				continue
			var f := FileAccess.open(int_dir + "/" + fn, FileAccess.READ)
			if f == null:
				push_error("FAIL [F96]: Could not open %s/%s" % [int_dir, fn])
				_cleanup(mv)
				return false
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if not (parsed is Dictionary):
				push_error("FAIL [F96]: Invalid JSON in %s/%s" % [int_dir, fn])
				_cleanup(mv)
				return false
			var d: Dictionary = parsed
			var title := str(d.get("title", ""))
			var floors: Variant = d.get("floors", [])
			if not (floors is Array) or title.is_empty():
				push_error("FAIL [F96]: Missing title/floors in %s/%s" % [int_dir, fn])
				_cleanup(mv)
				return false
			checked_interiors += 1
			for fl_v in floors:
				if not (fl_v is Dictionary):
					continue
				var fl_label := str((fl_v as Dictionary).get("label", ""))
				var banner := InteriorViewScript.format_floor_banner_title(title, fl_label)
				if banner.count(title) != 1:
					push_error("FAIL [F96]: Banner '%s' repeats/drops title '%s' in %s" % [banner, title, fn])
					_cleanup(mv)
					return false
				checked_floors += 1

	if checked_interiors != 95 or checked_floors < 100:
		push_error("FAIL [F96]: Expected 95 DC interiors (>=100 floors), checked %d (%d floors)" % [checked_interiors, checked_floors])
		_cleanup(mv)
		return false

	# Live InteriorView instantiation check for Conservatory Tool Shed
	var iv := InteriorViewScript.new()
	add_child(iv)
	if not iv.load_interior("dc:nm-botany-shed", 0):
		push_error("FAIL [F96]: Could not load Conservatory Tool Shed interior")
		iv.queue_free()
		_cleanup(mv)
		return false
	if iv._banner == null or iv._banner.text != "Conservatory Tool Shed — 1F":
		push_error("FAIL [F96]: InteriorView title label is '%s', expected 'Conservatory Tool Shed — 1F'" % [
			iv._banner.text if iv._banner != null else "<null>"
		])
		iv.queue_free()
		_cleanup(mv)
		return false
	iv.queue_free()

	# 5. Item 81 / F107: With all 8 DC neighbourhoods lit, LampMenu at EVERY DC neighbourhood lamp
	#    fits inside 960x640 with ALL 8 Go buttons completely inside Scroll's visible rectangle!
	var now_f107 := int(Time.get_unix_time_from_system())
	var dc_hoods_f107 := [
		"hood:washington-dc:national-mall",
		"hood:washington-dc:tidal-basin",
		"hood:washington-dc:dupont-circle",
		"hood:washington-dc:capitol-hill",
		"hood:washington-dc:union-station",
		"hood:washington-dc:georgetown",
		"hood:washington-dc:woodley-park",
		"hood:washington-dc:lincoln-memorial",
	]
	for h107 in dc_hoods_f107:
		DB.upsert_neighbourhood_state(h107, "city:washington-dc", 2, "pick", now_f107)

	var lm_ctrl: Control = LampMenuScene.instantiate()
	add_child(lm_ctrl)
	var lamp_why := ""
	for no_rom in [true, false]:
		lm_ctrl.set("_no_rom", no_rom)
		for h107 in dc_hoods_f107 + ["camp:washington-dc", "camp:pittsburgh"]:
			lm_ctrl.open_for_area("city:" + str(h107).get_slice(":", 1), h107, DB)
			var lr: Dictionary = lm_ctrl.get_layout_rects()
			var want := 9 if str(h107).begins_with("hood:") else 3        # the camp and seven others, or the board and the way home; and Close
			if (lr["rows"] as Array).size() != want:
				lamp_why = "%s: expected %d lines, got %d" % [h107, want, (lr["rows"] as Array).size()]
			if not (lm_ctrl.get_overflow_entries() as Array).is_empty():
				lamp_why = "%s: words don't fit: %s" % [h107, str(lm_ctrl.get_overflow_entries()[0])]
			if not Rect2(0, 0, 960, 640).encloses(lr["window"]):
				lamp_why = "%s: the window leaves the screen: %s" % [h107, str(lr["window"])]
			for row in lr["rows"]:
				if not (lr["window"] as Rect2).encloses(row):
					lamp_why = "%s: a line leaves the window" % h107
	# A list too long for the screen: the window stays on it, and the arrow can reach every line.
	lm_ctrl.open_for_area("city:washington-dc", "hood:washington-dc:national-mall", DB)
	for ov_i in range(12):
		(lm_ctrl.get("_entries") as Array).append((lm_ctrl.get_entries() as Array)[0])
	for ov_i in range(20):
		_key(lm_ctrl, KEY_DOWN)
		var lr: Dictionary = lm_ctrl.get_layout_rects()
		if not Rect2(0, 0, 960, 640).encloses(lr["window"]):
			lamp_why = "20 lines: the window leaves the screen"
		var shown_at := int(lm_ctrl.get("_idx")) - int(lm_ctrl.get("_scroll"))
		if int(lm_ctrl.get("_idx")) != ov_i + 1 or shown_at < 0 or shown_at >= (lr["rows"] as Array).size():
			lamp_why = "20 lines: the arrow left the window at line %d" % (ov_i + 1)
	# Its keys and the mouse: Enter travels, a click travels, X and the last line leave.
	var trips: Array[String] = []
	var left := [0]
	lm_ctrl.travel_requested.connect(func(aid: String, _m: int): trips.append(aid))
	lm_ctrl.closed.connect(func(): left[0] += 1)
	for by_mouse in [false, true]:
		lm_ctrl.open_for_area("city:washington-dc", "hood:washington-dc:national-mall", DB)
		if by_mouse:
			_click(lm_ctrl, (lm_ctrl.get_layout_rects()["rows"][1] as Rect2).get_center())
		else:
			_key(lm_ctrl, KEY_DOWN)
			_key(lm_ctrl, KEY_ENTER)
		if trips.size() != (2 if by_mouse else 1) or trips[-1] != str((lm_ctrl.get_entries()[1] as Dictionary)["dest_area_id"]) or lm_ctrl.visible:
			lamp_why = "%s on the second line didn't travel there: %s" % ["a click" if by_mouse else "Enter", str(trips)]
	lm_ctrl.open_for_area("city:washington-dc", "hood:washington-dc:national-mall", DB)
	_key(lm_ctrl, KEY_X)
	lm_ctrl.open_for_area("city:washington-dc", "hood:washington-dc:national-mall", DB)
	_click(lm_ctrl, (lm_ctrl.get_layout_rects()["rows"][-1] as Rect2).get_center())
	if left[0] != 2 or trips.size() != 2 or lm_ctrl.visible:
		lamp_why = "X and the last line must leave the list"
	lm_ctrl.free()
	if not lamp_why.is_empty():
		push_error("FAIL [F107]: " + lamp_why)
		_cleanup(mv)
		return false

	_cleanup(mv)
	return true
