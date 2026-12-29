extends Node

# starter_pick_test.gd — "Where is home?" (Item 95 / Decision 86; the screen on the country's map is Decision 170's)
# Contract: docs/design_famous_places.md §3.1
#  1. Every built city can be home: it has a row in the list, a postcard in the repository, and words that fit the message box.
#  2. A real click on the middle of a city's row, then on YES, picks that city and no other; so does a click on its mark on the map; NO goes back.
#  3. For each city: starter_place, the travel list ("starter"), its camp's row, nothing in the bag, and a live mark on the country's map.
#  4. The choice is made once. A save that has a home never meets the question again.

const MainScript := preload("res://scenes/main.gd")
const TownMapScene := preload("res://scenes/town_map.tscn")
const HomePickScreenRef := preload("res://ui/home_pick_screen.gd")
const JourneyService := preload("res://home/journey_service.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const TEST_DB_PATH := "user://test/starter_pick_test.db"
const TEST_TMP_PATH := "user://test/starter_pick_test.db.tmp"
const ART := "res://assets/original/ui/"
const CARD_PX := Vector2i(92, 64)

var _vp: SubViewport = null

func _fail(msg: String) -> bool:
	push_error("FAIL [starter_pick_test]: " + msg)
	_cleanup()
	return false

func _cleanup() -> void:
	if _vp != null and is_instance_valid(_vp):
		remove_child(_vp)
		_vp.free()
	_vp = null
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp"]:
		if FileAccess.file_exists(TEST_DB_PATH + suf):
			DirAccess.remove_absolute(TEST_DB_PATH + suf)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

## A fresh save and an empty 960 x 640 screen.
func _fresh() -> void:
	_cleanup()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	_vp = SubViewport.new()
	_vp.size = Vector2i(960, 640)
	add_child(_vp)

func _click(at: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	_vp.push_input(mv, true)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		_vp.push_input(ev, true)

func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.pressed = down
		_vp.push_input(ev, true)

func _middle(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * 0.5)

## The screen on its own, past its two pages of talk, with the list open.
func _open_pick() -> Control:
	var scr: Control = HomePickScreenRef.new()
	_vp.add_child(scr)
	scr.call("open", AssetDBRef.DEFAULT_CACHE_DIR, true)
	for i in 8:
		if str(scr.call("get_stage")) == "ask":
			_key(KEY_ENTER)
	return scr

func _yes_no(scr: Control, yes: bool) -> Button:
	return scr.find_child("YesButton" if yes else "NoButton", true, false) as Button

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return _fail("the test database isn't the test's own")
	var ids: Array[String] = []
	for c in JourneyService.ready_cities():
		ids.append(str(c["id"]))
	if ids.size() < 4 or not ids.has("city:new-york"):
		return _fail("the built cities are missing: %s" % str(ids))

	# 1. a row, a postcard and words for every built city
	var cards: Dictionary = HomePickScreenRef.load_cards()
	for id in ids:
		var row: Dictionary = cards.get(id, {})
		var img := Image.new()
		if row.is_empty() or img.load_png_from_buffer(FileAccess.get_file_as_bytes(ART + str(row.get("card", "")))) != OK or img.get_size() != CARD_PX:
			return _fail("%s has no 92 x 64 postcard in config/home_cards.json" % id)
		var lines := str(row.get("line", "")).split("\n")
		if lines.size() > 2 or lines[0].is_empty():
			return _fail("%s: its words take %d lines, the box holds 1 or 2" % [id, lines.size()])
		for l in lines:
			if l.length() > 40:
				return _fail("%s: a line of %d letters runs out of the box (at most 40)" % [id, l.length()])
		if not HomePickScreenRef.positions().has(id):
			return _fail("%s has no place on the country's map" % id)

	# 2. real clicks
	_fresh()
	var scr := _open_pick()
	if str(scr.call("get_stage")) != "pick" or (scr.call("get_city_ids") as Array) != (ids as Array):
		return _fail("the list should show %s, shows %s (%s)" % [str(ids), str(scr.call("get_city_ids")), str(scr.call("get_stage"))])
	for id in ids:
		var b: Button = scr.call("get_row_button", id)
		if b == null:
			continue                       # further down a list longer than the screen
		_click(_middle(b))
		if str(scr.call("get_selected_id")) != id or str(scr.call("get_stage")) != "confirm":
			return _fail("a click on the middle of %s's row picked %s (%s)" % [id, str(scr.call("get_selected_id")), str(scr.call("get_stage"))])
		_click(_middle(_yes_no(scr, false)))
		if str(scr.call("get_stage")) != "pick":
			return _fail("NO should go back to the list")
	for id in ids:
		scr.call("_select", ids.find(id), false)
		for i in 120:
			scr.call("_process", 0.05)     # the map comes to rest
		var pin := scr.find_child("Pin_" + id.trim_prefix("city:"), true, false) as Control
		_click(_middle(pin))
		if str(scr.call("get_selected_id")) != id or str(scr.call("get_stage")) != "confirm":
			return _fail("a click on %s's mark on the map picked %s" % [id, str(scr.call("get_selected_id"))])
		_key(KEY_X)
	if DB.get_db_meta("starter_place", "") != "":
		return _fail("the screen must not write anything itself")

	# 3. each built city as a home, through main and with keys
	for id in ids:
		_fresh()
		var bag := DB.query_rows("SELECT COUNT(*) AS c FROM collected_item;")
		var m: Node2D = MainScript.new()
		m.set_meta("skip_ready_boot", true)
		_vp.add_child(m)
		var s: Control = m.call("open_home_pick", AssetDBRef.DEFAULT_CACHE_DIR, true)
		for i in 8:
			if str(s.call("get_stage")) == "ask":
				_key(KEY_ENTER)
		for i in ids.find(id):
			_key(KEY_DOWN)
		_key(KEY_ENTER)
		_key(KEY_ENTER)
		if str(s.call("get_stage")) != "lifting" or str(s.call("get_selected_id")) != id:
			return _fail("%s: the keys ended on %s (%s)" % [id, str(s.call("get_selected_id")), str(s.call("get_stage"))])
		if DB.get_db_meta("starter_place", "") != "":
			return _fail("%s: the fog should lift before the choice is written" % id)
		s.call("_process", 2.0)
		if DB.get_db_meta("starter_place", "") != id:
			return _fail("%s was picked, starter_place is '%s'" % [id, DB.get_db_meta("starter_place", "")])
		if str(DB.get_distort_entry(id).get("reason", "")) != "starter":
			return _fail("%s isn't on the travel list: %s" % [id, str(DB.get_distort_entry(id))])
		if DB.get_neighbourhood_state("camp:" + id.trim_prefix("city:")).is_empty():
			return _fail("%s's camp has no row" % id)
		if int(DB.query_rows("SELECT COUNT(*) AS c FROM collected_item;")[0]["c"]) != int(bag[0]["c"]):
			return _fail("%s: the bag changed" % id)
		if m.get_node_or_null("HomeHub") == null:
			return _fail("%s: the first night at home didn't open" % id)
		if JourneyService.choose_home(DB, ids[(ids.find(id) + 1) % ids.size()]):
			return _fail("%s: a second choice was taken" % id)
		var tm: Control = TownMapScene.instantiate() as Control
		_vp.add_child(tm)
		tm.call("load_places_from_config", "res://config/famous_places.json")
		var mark := tm.call("get_marker", id) as Button
		if mark == null or mark.disabled or mark.tooltip_text.contains("Not built yet"):
			return _fail("%s's mark on the country's map should be live" % id)

	# 4. a save that has a home: no question, by any way in
	var m2: Node2D = MainScript.new()
	m2.set_meta("skip_ready_boot", true)
	_vp.add_child(m2)
	for how in ["enter_game", "begin_journey"]:
		var got: Node = m2.call(how, AssetDBRef.DEFAULT_CACHE_DIR, true)
		if got == null or not str(got.name).begins_with("HomeHub"):
			return _fail("%s on a save with a home opened %s" % [how, str(got)])
	if JourneyService.choose_home(DB, "city:nowhere") or JourneyService.needs_home(DB):
		return _fail("a home was asked for twice")
	_cleanup()
	return true
