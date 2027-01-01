extends Node

## game/tests/sheet_mouse_test.gd — Item 270 (F244): a person with only a mouse can use and leave every page.
## Each click goes in the way the window sends it, never by calling a screen's own function: the Journal's clicks were lost for a whole round
## because its test called the function the mouse never reached.

const Journal := preload("res://ui/journal_screen.gd")
const Garden := preload("res://ui/garden_screen.gd")
const Bag := preload("res://ui/field_bag_screen.gd")
const PcBox := preload("res://scenes/pc_box_screen.gd")
const BoardScene := preload("res://scenes/waypost_board.tscn")
const LampScene := preload("res://scenes/lamp_menu.tscn")
const TalkScene := preload("res://scenes/dialogue_box.tscn")
const PokemonRef := preload("res://creatures/pokemon.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const DC := "city:washington-dc"
const MALL := "hood:washington-dc:national-mall"
const TEST_DB_PATH := "user://test/sheet_mouse_test.db"
const TEST_TMP_PATH := "user://test/sheet_mouse_test.db.tmp"

func _cleanup_db() -> void:
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _fresh_db() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
	_cleanup_db()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", DC)
	DB.insert_distort_entry(DC, 100, "starter")
	NeighbourhoodProgressRef.ensure_camp(DB, DC)
	DB.upsert_neighbourhood_state(MALL, DC, 2, "pick", 1)
	DB.upsert_quest_state("dc_main_national_mall", "active", 1, "{}", 1, 0)
	for i in 2:
		var mon := PokemonRef.new()
		mon.uid = "mouse_%d" % i; mon.dex = 25; mon.level = 20
		mon.ivs = [15, 15, 15, 15, 15, 15]; mon.evs = [0, 0, 0, 0, 0, 0]
		mon.moves = [{"move_id": 33, "pp": 5, "pp_max": 35, "pp_ups": 0}]
		mon.recalc_stats({}, AssetDBRef.DEFAULT_CACHE_DIR)
		mon.current_hp = 10
		DB.save_pokemon_instance(mon)
		DB.set_party_slot(i, mon.uid)
	FieldBagServiceRef.grant_item(DB, 38, 2)     # gives a move its PP back, so it asks which Pokémon and then which move
	FieldBagServiceRef.grant_item(DB, 132, 2)    # a berry, for the garden

func _send(ev: InputEvent) -> void:
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _click(at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = button; mb.position = at; mb.global_position = at; mb.pressed = down
		_send(mb)

func _key(kc: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = down
		_send(ev)

func _open(which: String) -> Control:
	var sc: Control
	match which:
		"journal": sc = Journal.new()
		"garden": sc = Garden.new()
		"bag": sc = Bag.new()
		"box": sc = PcBox.new()
		"board": sc = BoardScene.instantiate()
		"lamp": sc = LampScene.instantiate()
	add_child(sc)
	match which:
		"journal": sc.call("open_for_db", DB, DC, AssetDBRef.DEFAULT_CACHE_DIR, true)
		"garden": sc.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, true, 1)
		"bag": sc.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, true)
		"box": sc.call("open_for_db", DB, true, AssetDBRef.DEFAULT_CACHE_DIR, true)
		"board": sc.call("open_for_place", DC, DB)
		"lamp": sc.call("open_for_area", DC, MALL, DB)
	return sc

func _way_out(sc: Control) -> Rect2:
	return sc.call("get_way_out_for_test") as Rect2

## The key at the end of the bottom line leaves each page, once, and so does the right button.
func _check_every_page_can_be_left() -> String:
	for which in ["journal", "garden", "bag", "box", "board", "lamp"]:
		for how in ["key", "right"]:
			var sc := _open(which)
			var left := [0]
			sc.connect("closed", func() -> void: left[0] += 1)
			var at := Vector2(480, 320)
			if how == "key":
				var out := _way_out(sc)
				if which == "lamp":                       # its list ends in a line of its own that says Close
					out = (sc.call("get_layout_rects")["rows"] as Array).back()
				if not Rect2(0, 0, 960, 640).encloses(out) or out.size.x < 60.0 or out.size.y < 28.0:
					return "%s: nothing to click to leave (%s)" % [which, str(out)]
				at = out.get_center()
			_click(at, MOUSE_BUTTON_RIGHT if how == "right" else MOUSE_BUTTON_LEFT)
			if left[0] != 1:
				return "%s: the mouse (%s) left it %d times, not once" % [which, how, left[0]]
			sc.free()
	return ""

func _check_journal() -> String:
	var js := _open("journal")
	for ti in [3, 1, 4, 0]:
		_click(Rect2((js.call("tab_rect", ti) as Rect2).position * 2.0, (js.call("tab_rect", ti) as Rect2).size * 2.0).get_center())
		if int(js.call("get_active_tab_index")) != ti:
			return "a click on tab %d of the Journal does nothing" % ti
	if int(js.call("get_tab_entry_count", 0)) < 2:
		return "the test needs two quests to choose from"
	var second: Rect2 = (js.get("_visible_row_hits") as Array)[1]["rect"]
	_click(second.get_center() * 2.0)
	if int((js.get("_sel_by_tab") as Array)[0]) != 1:
		return "a click on the second quest doesn't choose it"
	js.free()
	return ""

## One press goes back one step, never more: the list of moves, the team, the item's menu, the bag, and out.
func _check_bag_steps_back() -> String:
	for how in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var bag := _open("bag")
		for i in 6:
			if not (bag.call("get_pocket_rows") as Array).is_empty() and int((bag.call("get_pocket_rows") as Array)[0].get("item_id", 0)) == 38:
				break
			_key(KEY_RIGHT)
		_key(KEY_ENTER)
		if str(bag.call("get_mode")) != Bag.MODE_MENU:
			return "the test can't open the item's menu: %s" % str(bag.call("get_mode"))
		_key(KEY_ENTER)
		_key(KEY_ENTER)
		for want in [Bag.MODE_MOVE, Bag.MODE_PARTY, Bag.MODE_MENU, Bag.MODE_BROWSE]:
			if str(bag.call("get_mode")) != want:
				return "the Bag should be at '%s', it is at '%s'" % [want, str(bag.call("get_mode"))]
			_click(_way_out(bag).get_center() if how == MOUSE_BUTTON_LEFT else Vector2(300, 300), how)
		if bool(bag.call("is_bag_open")):
			return "the last press should have closed the Bag"
		bag.free()
	return ""

func _check_garden_and_box_step_back() -> String:
	var gs := _open("garden")
	_key(KEY_ENTER)
	if str(gs.call("get_mode")) != "picker":
		return "the test can't open the berry list"
	_click(_way_out(gs).get_center())
	if str(gs.call("get_mode")) != "browse" or not bool(gs.call("is_garden_open")):
		return "leaving the berry list must lead back to the garden"
	gs.free()
	var pc := _open("box")
	for opener in [KEY_F, KEY_ENTER]:
		_key(opener)
		if str(pc.get("_mode")) == PcBox.MODE_BROWSE:
			return "the test can't open the box's list with key %d" % opener
		_click(Vector2(6, 6), MOUSE_BUTTON_RIGHT)
		if str(pc.get("_mode")) != PcBox.MODE_BROWSE or not bool(pc.get("_is_open")):
			return "the right button must close the list and leave the box open"
	pc.free()
	return ""

## The words sit in a panel: if the panel keeps the click for itself, a click on the words does nothing and only a click beside them turns the page.
func _check_a_click_on_the_talk_box() -> String:
	var box := TalkScene.instantiate() as Control; add_child(box)
	box.call("open_lines", ["One.", "Two."], "Somebody")
	var todo: Array[Node] = [box]; var why := ""
	while not todo.is_empty():
		var n: Node = todo.pop_back(); todo.append_array(n.get_children())
		if n is Control and not (n is BaseButton) and (n as Control).mouse_filter == Control.MOUSE_FILTER_STOP: why = "the talk box's '%s' swallows the click" % n.name
	box.free()
	return why

func run_test() -> bool:
	for check in [_check_every_page_can_be_left, _check_journal, _check_bag_steps_back, _check_garden_and_box_step_back, _check_a_click_on_the_talk_box]:
		_fresh_db()
		var why: String = (check as Callable).call()
		if not why.is_empty():
			push_error("FAIL [sheet_mouse_test]: " + why)
			_cleanup_db()
			return false
	_cleanup_db()
	return true
