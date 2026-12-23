extends Node

## country_map_test.gd — the country map: every place answers a click on its own mark, from afar, from close by and on the list (Item 229 / M302, F207, F213, Decision 164)
## Contract: docs/design_art_direction.md §3e.

const TownMapScene := preload("res://scenes/town_map.tscn")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")

const TEST_DB_PATH := "user://test/tenth_spring_country_map_test.db"
const TEST_TMP_PATH := "user://test/tenth_spring_country_map_test.db.tmp"
const PLACES := 87
const NEAREST := 12.0        # art pixels between any two spots: twice a mark's half, so two marks never share a pixel

var _vp: SubViewport = null
var _tm: Control = null
var _picked := ""


func _fail(msg: String) -> bool:
	push_error("country_map_test: " + msg)
	return false


func _cleanup() -> void:
	if _vp != null:
		_vp.free()
		_vp = null
	DB.close()
	for path in [TEST_DB_PATH, TEST_TMP_PATH]:
		for suffix in ["", "-wal", "-shm"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)


func _button(which: int, down: bool, at: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = which
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	_vp.push_input(ev, true)


func _move(at: Vector2, by: Vector2 = Vector2.ZERO, held: bool = false) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	ev.relative = by
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	_vp.push_input(ev, true)


func _click(at: Vector2) -> void:
	_move(at)
	_button(MOUSE_BUTTON_LEFT, true, at)
	_button(MOUSE_BUTTON_LEFT, false, at)


func _key(code: int) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.pressed = down
		_vp.push_input(ev, true)


func _open_map() -> void:
	if _tm != null and is_instance_valid(_tm):
		_tm.free()
	_tm = TownMapScene.instantiate() as Control
	_vp.add_child(_tm)
	_tm.connect("place_selected", func(pid: String, _lat: float, _lon: float) -> void: _picked = pid)


func _mark_at(pid: String) -> Vector2:
	return (_tm.call("get_marker", pid) as Button).get_global_rect().get_center()


## A click at `at` picks `pid`: it travels there when the place is built, and says so when it isn't.
func _click_picks(pid: String, places: Dictionary, at: Vector2) -> bool:
	_picked = ""
	_tm.info_label.text = ""
	_click(at)
	if Neighbourhoods.is_ready(pid):
		return _picked == pid
	return _picked.is_empty() and _tm.info_label.text == "Not built yet: %s" % str(places[pid]["name"])


func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return _fail("the test database isn't the test's own")
	_cleanup()
	DB.init_db()
	Neighbourhoods.set_config_path_for_tests("")
	_vp = SubViewport.new()
	_vp.size = Vector2i(960, 640)
	add_child(_vp)
	var ok := _check_clicks() and _check_table_and_pictures() and _check_view() and _check_list()
	_cleanup()
	if ok:
		print("PASS: country_map_test")
	return ok


## With every place open, each of the 87 answers a click on the middle of its own mark, at both zooms and on the list.
## (Before Item 229, 13 of them didn't, New York among them: a neighbour's box lay on top.)
func _check_clicks() -> bool:
	var places := {}
	for p in JSON.parse_string(FileAccess.get_file_as_string("res://config/famous_places.json")):
		if (p.get("waypost", {}) as Dictionary).has("lat"):
			places[str(p["id"])] = p
			DB.insert_distort_entry(str(p["id"]), 100, "spread")
	if places.size() != PLACES:
		return _fail("famous_places.json has %d located places, not %d" % [places.size(), PLACES])
	_open_map()
	var missed: Array = places.keys().filter(func(pid): return not _click_picks(pid, places, _mark_at(pid)))
	if not missed.is_empty():
		return _fail("from afar, %d places don't answer a click on their mark: %s" % [missed.size(), ", ".join(missed)])

	var shown: Array = (_tm.get("_at") as Dictionary).keys()
	shown.sort()
	var located: Array = places.keys()
	located.sort()
	if shown != located:                         # RevealEngine.load_places() also reads the tests' own fixture places
		return _fail("the player's map must show the %d real places and no other, got %d" % [PLACES, shown.size()])

	_key(KEY_EQUAL)
	for pid in places:
		_tm.call("_go_to", pid)
		if not _click_picks(pid, places, _mark_at(pid)):
			return _fail("from close by, %s doesn't answer a click on its mark" % pid)
	_key(KEY_L)
	var on_list := 0
	for pid in places:
		var row := (_tm.get("_rows") as Array).find(pid)
		for _turn in range(60):                  # scroll until the row shows
			var top := int(_tm.get("_top_row"))
			if row >= top and row < top + _tm.ROWS:
				break
			_button(MOUSE_BUTTON_WHEEL_UP if row < top else MOUSE_BUTTON_WHEEL_DOWN, true, _tm.LIST.get_center())
		var at := Vector2(_tm.LIST.get_center().x, _tm.LIST_TOP + (row - int(_tm.get("_top_row")) + 0.5) * _tm.ROW)
		if _click_picks(pid, places, at):
			on_list += 1
	if on_list != PLACES:
		return _fail("on the list, %d of %d places answer a click on their row" % [on_list, PLACES])
	return true


func _check_table_and_pictures() -> bool:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/country_map.json"))["places"]
	var ids: Array = table.keys()
	for i in range(ids.size()):
		var a: Array = table[ids[i]]
		if a.size() != 3 or a[0] < 8 or a[0] > 461 or a[1] < 8 or a[1] > 231 or a[2] < 20:
			return _fail("%s's row must be [x, y, clearing], its mark wholly on the picture, got %s" % [ids[i], str(a)])
		for j in range(i):
			var b: Array = table[ids[j]]
			if Vector2(a[0] - b[0], a[1] - b[1]).length() < NEAREST:
				return _fail("%s and %s stand closer than %d art pixels" % [ids[i], ids[j], int(NEAREST)])
	for spec in [["country_map.png", Vector2i(470, 240)], ["country_map_fog.png", Vector2i(470, 240)], ["country_map_marks.png", Vector2i(153, 17)]]:
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/original/ui/" + str(spec[0])))
		var colours := {}
		for y in range(img.get_height()):
			for x in range(img.get_width()):
				if img.get_pixel(x, y).a > 0.0:
					colours[img.get_pixel(x, y).to_rgba32()] = true
		if img.get_size() != spec[1] or colours.size() > 16:
			return _fail("%s is %s with %d colours; it must be %s with at most 16" % [spec[0], str(img.get_size()), colours.size(), str(spec[1])])
	return true


## The wheel zooms round the pointer; a drag moves the map and picks nothing; the three buttons do what their keys do.
func _check_view() -> bool:
	DB.set_db_meta("last_place", "city:pittsburgh")
	_open_map()
	var before := _mark_at("city:pittsburgh")
	_button(MOUSE_BUTTON_WHEEL_UP, true, before)
	if int(_tm.get("_zoom")) != 4 or _mark_at("city:pittsburgh").distance_to(before) > 2.0:
		return _fail("the wheel must zoom in round the pointer, got zoom %d and %s" % [int(_tm.get("_zoom")), str(_mark_at("city:pittsburgh") - before)])
	_picked = ""
	_move(before)                                # take hold of the map by Pittsburgh's own mark, and let go of it there
	_button(MOUSE_BUTTON_LEFT, true, before)
	for k in range(1, 11):
		_move(before + Vector2(20 * k, 0), Vector2(20, 0), true)
	var held := _mark_at("city:pittsburgh")
	_button(MOUSE_BUTTON_LEFT, false, before + Vector2(200, 0))
	if not _picked.is_empty() or held.distance_to(before + Vector2(200, 0)) > 2.0:
		return _fail("a drag must move the map and pick nothing, got %s and '%s'" % [str(held - before), _picked])
	for spec in [["ZOOM_BUTTON", "_zoom", 2], ["ZOOM_BUTTON", "_zoom", 4], ["LIST_BUTTON", "_list_open", true], ["LIST_BUTTON", "_list_open", false]]:
		_click((_tm.get(spec[0]) as Rect2).get_center())
		if _tm.get(spec[1]) != spec[2]:
			return _fail("a click on %s must set %s to %s" % spec)
	var closed := {"n": 0}
	_tm.connect("back_requested", func() -> void: closed["n"] += 1)
	_click(_tm.CLOSE_BUTTON.get_center())
	_key(KEY_X)
	return true if closed["n"] == 2 else _fail("the Close button and X must each close the map, got %d" % closed["n"])


## On a first day the list begins with the one place you can go to, then everything under fog, east to west, names in order.
func _check_list() -> bool:
	DB.close()
	_cleanup_db_only()
	DB.init_db()
	DB.insert_distort_entry("city:new-york", 100, "starter")
	DB.set_db_meta("last_place", "city:new-york")
	_open_map()
	_key(KEY_L)
	var rows: Array = _tm.get("_rows")
	if rows[0] != "#YOU CAN GO HERE" or rows[1] != "city:new-york" or not str(rows[2]).begins_with("#"):
		return _fail("the list must begin with the open places, got %s" % str(rows.slice(0, 4)))
	if rows.filter(func(r: String) -> bool: return not r.begins_with("#")).size() != PLACES:
		return _fail("the list must hold every place once")
	_key(KEY_DOWN)
	if str(_tm.call("get_cursor_place")) != rows[3]:
		return _fail("Down on the list must choose the next row, got %s" % str(_tm.call("get_cursor_place")))
	_picked = ""
	_key(KEY_ENTER)
	if not _picked.is_empty() or not _tm.info_label.text.begins_with("The fog hasn't lifted there yet: "):
		return _fail("Enter on a place under fog must say the fog hasn't lifted, got '%s'" % _tm.info_label.text)
	return true


func _cleanup_db_only() -> void:
	for suffix in ["", "-wal", "-shm"]:
		if FileAccess.file_exists(TEST_DB_PATH + suffix):
			DirAccess.remove_absolute(TEST_DB_PATH + suffix)
