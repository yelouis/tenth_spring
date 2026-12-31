extends "res://ui/sheet_screen.gd"

## game/scenes/lamp_menu.gd — the list a lamp opens: the lit lamps to travel to and how long each takes; at camp, the notice board and the way home (Item 71, Decision 185)
## Contract: Decision 79 fix (c) (lamps-only fast travel); docs/design_neighbourhoods_and_caricature.md §4.3.
## One window over the map, as tall as its lines. The window and its letters are sheet_screen.gd's.

signal travel_requested(dest_area_id: String, cost_min: int)
signal board_requested()
signal distort_home_requested()

const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const WorldClock := preload("res://world/world_clock.gd")
const TravelItemsService := preload("res://explore/travel_items_service.gd")

const WIDE := 312; const LEFT := 84; const ROW := 18; const ROWS_SHOWN := 13
const DAYLIGHT_INKS := {"green": INK_GREEN, "amber": Color8(168, 104, 16, 255), "red": RED}
const LEAVE := {"action": "close", "label": "Close"}

var _place_id: String = ""
var _current_area_id: String = ""
var _db_override = null
var _clock_override = null
var _title: String = ""
var _subtitle: String = ""
var _entries: Array[Dictionary] = []
var _idx: int = 0
var _scroll: int = 0
var _layer: Control = null
var _box := Rect2()

func _build_page_once() -> void:
	if _page != null:
		return
	make_page(Color.TRANSPARENT, Color.TRANSPARENT)
	_layer = make_layer("LampLayer")

func _input(event: InputEvent) -> void:
	if _entries.is_empty() or not is_visible_in_tree():
		return
	if event is InputEventKey:
		if not event.is_pressed():
			return
		_handle_key((event as InputEventKey).keycode, event.is_echo())
	elif not from_mouse(event):
		return
	_consume()

func _handle_key(kc: Key, is_echo: bool) -> void:
	var step := -1 if kc in [KEY_UP, KEY_W] else (1 if kc in [KEY_DOWN, KEY_S] else 0)
	if step != 0:
		_idx = posmod(_idx + step, _entries.size() + 1)
		sound("menu_move", "lamp")
		_refresh_all()
	elif is_echo:
		return
	elif kc in [KEY_ESCAPE, KEY_X]:
		_on_close_pressed()
	elif kc in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z]:
		_press(_idx)

## The lines as they stand in the window: the places, then the way out.
func _lines() -> Array[Dictionary]:
	var out := _entries.duplicate()
	out.append(LEAVE)
	return out

func _press(i: int) -> void:
	var e := _lines()[i]
	if str(e["action"]) == "close":
		_on_close_pressed()
		return
	sound("menu_confirm", "lamp")
	match str(e["action"]):
		"travel": select_destination(str(e["dest_area_id"]))
		"board": _on_board_pressed()
		"distort_home": _on_distort_home_pressed()

func _where() -> Array:
	return [_idx]

## Where things stand on the screen: the window, and the lines that show, in order.
func get_layout_rects() -> Dictionary:
	return {"window": Rect2(_box.position * ZOOM, _box.size * ZOOM), "rows": _hits.map(func(h: Dictionary) -> Rect2: return Rect2((h["rect"] as Rect2).position * ZOOM, (h["rect"] as Rect2).size * ZOOM))}

func _get_db():
	if _db_override != null:
		return _db_override
	var tree := get_tree()
	if tree != null and tree.root != null and tree.root.has_node("DB"):
		return tree.root.get_node("DB")
	return null

func _current_daylight_left(db) -> int:
	if _clock_override != null and _clock_override.has_method("daylight_minutes_left"):
		return int(_clock_override.daylight_minutes_left())
	if db != null and db.is_open() and db.has_method("get_world_clock"):
		var row: Dictionary = db.get_world_clock()
		if not row.is_empty():
			return WorldClock.daylight_minutes_left_for_minute(int(row.get("game_epoch_minutes", WorldClock.DEFAULT_START_MINUTES)))
	return WorldClock.daylight_minutes_left_for_minute(WorldClock.DEFAULT_START_MINUTES)

func open_for_area(place_id: String, current_area_id: String, db_override = null, clock_override = null) -> void:
	_place_id = place_id
	_current_area_id = current_area_id
	_db_override = db_override
	_clock_override = clock_override
	_idx = 0
	_scroll = 0
	visible = true
	use_cache(_get_db(), _cache_dir, _no_rom)
	_build_page_once()
	_release_stale_focus()
	sound("menu_confirm", "lamp")
	refresh()

func get_entries() -> Array[Dictionary]:
	return _entries.duplicate(true)

func can_travel_to(dest_area_id: String) -> bool:
	for e in _entries:
		if str(e.get("action", "")) == "travel" and str(e.get("dest_area_id", "")) == dest_area_id:
			return true
	return false

func select_destination(dest_area_id: String) -> bool:
	for e in _entries:
		if str(e.get("action", "")) == "travel" and str(e.get("dest_area_id", "")) == dest_area_id:
			var cost := int(e.get("cost_min", 1))
			visible = false
			travel_requested.emit(dest_area_id, cost)
			return true
	return false

func refresh() -> void:
	_entries.clear()
	if _place_id.is_empty() or _current_area_id.is_empty():
		return

	var db = _get_db()
	var city_dict: Dictionary = Neighbourhoods.city(_place_id)
	if city_dict.is_empty():
		return

	var cur_area: Dictionary = Neighbourhoods.area(_current_area_id)
	var is_camp := (str(cur_area.get("kind", "")) == "camp" or _current_area_id.begins_with("camp:"))
	var camp_dict: Dictionary = city_dict.get("camp", {}) if city_dict.get("camp") is Dictionary else {}
	var camp_id := str(camp_dict.get("id", ""))
	var camp_name := str(camp_dict.get("name", "Wilson Building Camp"))

	if is_camp:
		_title = "%s — Waypost Lamp" % camp_name
		_subtitle = "Use the Notice Board to open areas, or Distort back to your Safehouse."

		_entries.append({"action": "board", "label": "Open Waypost Board"})
		_entries.append({"action": "distort_home", "label": "Distort Home (Safehouse)"})
		_refresh_all()
		return

	var cur_name := str(cur_area.get("name", _current_area_id))
	_title = "%s — Waypost Lamp" % cur_name
	_subtitle = "Travel to the camp or any neighbourhood whose lamp is lit."

	var rem_daylight := _current_daylight_left(db)
	var has_bike := TravelItemsService.has_bicycle(db)

	# 1. Return to Camp
	if not camp_id.is_empty():
		var camp_cost := NeighbourhoodProgress.trip_minutes(_place_id, _current_area_id, camp_id, has_bike)
		var camp_tag := WorldClock.daylight_tag_for_cost(camp_cost, rem_daylight)
		_add_travel_row(camp_id, "Return to %s" % camp_name, camp_cost, camp_tag)

	# 2. Every entered neighbourhood (state >= 2, excluding current area — §4.3)
	var states_by_id: Dictionary = {}
	if db != null and db.is_open():
		for r_var in db.get_neighbourhood_states(_place_id):
			if r_var is Dictionary:
				var r: Dictionary = r_var
				states_by_id[str(r.get("area_id", ""))] = int(r.get("state", 0))

	var hoods_var: Variant = city_dict.get("neighbourhoods", [])
	if hoods_var is Array:
		for h_var in hoods_var:
			if not (h_var is Dictionary):
				continue
			var h: Dictionary = h_var
			var aid := str(h.get("id", ""))
			if aid.is_empty() or aid == _current_area_id:
				continue
			if int(states_by_id.get(aid, 0)) < 2:
				continue
			var aname := str(h.get("name", aid))
			var cost := NeighbourhoodProgress.trip_minutes(_place_id, _current_area_id, aid, has_bike)
			var tag := WorldClock.daylight_tag_for_cost(cost, rem_daylight)
			_add_travel_row(aid, aname, cost, tag)

	_refresh_all()

func _refresh_all() -> void:
	_text_audit.clear()
	_hits.clear()
	clear_layer(_layer)
	var lines := _lines()
	var shown := mini(lines.size(), ROWS_SHOWN)
	var room := WIDE - 24
	var head := lines_of(_title, room).size() * LINE + lines_of(_subtitle, room, "small").size() * SMALL_LINE
	_box = Rect2(LEFT, 0, WIDE, 8 + head + 6 + shown * ROW + 7)
	_box.position.y = floorf((PAGE.y - _box.size.y) / 2.0)
	window(_layer, _box)
	var x := LEFT + 12
	var y := int(_box.position.y) + 7
	y += text(_layer, "title", Rect2(x, y, room, 0), _title, INK_BLUE)
	y += text(_layer, "subtitle", Rect2(x, y, room, 0), _subtitle, INK_QUIET, "small") + 6
	_scroll = clampi(_scroll, maxi(0, _idx - shown + 1), mini(_idx, lines.size() - shown))
	for i in range(_scroll, _scroll + shown):
		var e := lines[i]
		if i == _idx:
			arrow_at(_layer, Vector2(x, y))
		text(_layer, "row:%d" % i, Rect2(x + 12, y, room - 68, 16), str(e["label"]), INK, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
		if e.has("cost_min"):
			text(_layer, "row:%d:trip" % i, Rect2(x + room - 52, y, 50, 16), "%d min" % int(e["cost_min"]), DAYLIGHT_INKS[e["daylight_tag"]], "normal", HORIZONTAL_ALIGNMENT_RIGHT, false)
		touch(Rect2(LEFT + 6, y - 1, WIDE - 12, ROW), _press.bind(i), _rest_on.bind(i))
		y += ROW
	if _scroll > 0:
		more_mark(_layer, Vector2(_box.get_center().x - 4, _box.position.y - 1), Vector2i.UP)
	if _scroll + shown < lines.size():
		more_mark(_layer, Vector2(_box.get_center().x - 4, _box.end.y - 8), Vector2i.DOWN)

func _rest_on(i: int) -> void:
	_idx = i

func _add_travel_row(dest_area_id: String, label_text: String, cost_min: int, daylight_tag: String) -> void:
	var col := WorldClock.daylight_color(daylight_tag)
	_entries.append({
		"action": "travel",
		"dest_area_id": dest_area_id,
		"label": label_text,
		"cost_min": cost_min,
		"daylight_tag": daylight_tag,
		"daylight_color": col,
	})

func _on_board_pressed() -> void:
	visible = false
	board_requested.emit()

func _on_distort_home_pressed() -> void:
	visible = false
	distort_home_requested.emit()

func _on_close_pressed() -> void:
	sound("menu_cancel", "lamp")
	visible = false
	closed.emit()
