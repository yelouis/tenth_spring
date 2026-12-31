extends "res://ui/sheet_screen.gd"

## game/scenes/waypost_board.gd — the notice board in a city's camp: its neighbourhoods, which one to open next, and the way there (Item 50, Decision 185)
## Contract: docs/design_neighbourhoods_and_caricature.md §2–§4. The page, its windows and its letters are sheet_screen.gd's.

signal go_requested(area_id: String)
signal state_changed(place_id: String)

const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")
const WorldClock := preload("res://world/world_clock.gd")
const TravelItemsService := preload("res://explore/travel_items_service.gd")

const GROUND := Color8(176, 128, 92, 255); const STRIPE := Color8(186, 138, 102, 255)
const HINT_INK := Color8(70, 40, 24, 255); const HINT_SHADOW := Color8(214, 170, 134, 255)
const TITLE := Rect2(8, 6, 394, 28); const CLOSE_BTN := Rect2(406, 6, 66, 28)
const LIST := Rect2(8, 38, 206, 256); const ROW := 30; const ROWS_SHOWN := 8
const DETAIL := Rect2(218, 38, 254, 256); const DETAIL_X := 230; const DETAIL_W := 232; const DETAIL_BOTTOM := 288; const LABEL_W := 40
const INK_WALK := Color8(168, 104, 16, 255)
const DAYLIGHT_INKS := {"green": INK_GREEN, "amber": INK_WALK, "red": RED}
const STATE_INKS := {"Locked": INK_OFF, "Can open": INK_RED, "Open": INK_BLUE, "Walk there": INK_WALK, "Finished ✓": INK_GREEN}

var _place_id: String = ""
var _db_override = null
var _clock_override = null
var _title: String = ""
var _status: String = ""
var _rows: Array[Dictionary] = []    # one a neighbourhood, in the city's own order
var _idx: int = 0
var _scroll: int = 0
var _layer: Control = null

func _build_page_once() -> void:
	if _page != null:
		return
	make_page(GROUND, STRIPE)
	_layer = make_layer("BoardLayer")

func _input(event: InputEvent) -> void:
	if _rows.is_empty() or not is_visible_in_tree():
		return
	if event is InputEventKey:
		if not event.is_pressed():
			return
		_handle_key((event as InputEventKey).keycode, event.is_echo())
	elif not from_mouse(event):
		return
	_consume()

func _handle_key(kc: Key, is_echo: bool) -> void:
	if kc in [KEY_UP, KEY_W]:
		select_row(posmod(_idx - 1, _rows.size()))
	elif kc in [KEY_DOWN, KEY_S]:
		select_row(posmod(_idx + 1, _rows.size()))
	elif is_echo:
		return
	elif kc in [KEY_ESCAPE, KEY_X]:
		_on_close_pressed()
	elif kc in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z]:
		_press(_idx)

func select_row(i: int) -> void:
	if i == _idx:
		return
	_idx = i
	sound("menu_move", "board")
	_refresh_all()

## What Enter does on a line: go there, or open it. Nothing, if neither can be done.
func _press(i: int) -> void:
	var row := _rows[i]
	if bool(row["has_go"]):
		_on_go_pressed(str(row["area_id"]))
	elif bool(row["has_open"]):
		_on_open_pressed(str(row["area_id"]))
	else:
		sound("menu_cancel", "board")

func _current_daylight_left(db) -> int:
	if _clock_override != null and _clock_override.has_method("daylight_minutes_left"):
		return int(_clock_override.daylight_minutes_left())
	if db != null and db.is_open() and db.has_method("get_world_clock"):
		var row: Dictionary = db.get_world_clock()
		if not row.is_empty():
			return WorldClock.daylight_minutes_left_for_minute(int(row.get("game_epoch_minutes", WorldClock.DEFAULT_START_MINUTES)))
	return WorldClock.daylight_minutes_left_for_minute(WorldClock.DEFAULT_START_MINUTES)

func _get_db():
	if _db_override != null:
		return _db_override
	var tree := get_tree()
	if tree != null and tree.root != null and tree.root.has_node("DB"):
		return tree.root.get_node("DB")
	return null

func _resolve_city_name(place_id: String) -> String:
	for p_var in RevealEngine.load_places():
		if p_var is Dictionary and str((p_var as Dictionary).get("id", "")) == place_id:
			return str((p_var as Dictionary).get("name", place_id))
	return place_id

func open_for_place(place_id: String, db_override = null, clock_override = null) -> void:
	_place_id = place_id
	_db_override = db_override
	_clock_override = clock_override
	_idx = 0
	_scroll = 0
	visible = true
	use_cache(_get_db(), _cache_dir, _no_rom)
	_build_page_once()
	_release_stale_focus()
	sound("menu_confirm", "board")
	refresh()

func get_status_text() -> String:
	return _status

func get_row_info(area_id: String) -> Dictionary:
	for row in _rows:
		if str(row["area_id"]) == area_id:
			return row.duplicate(true)
	return {}

## Where things stand on the screen: the lines by their neighbourhood, each line's button, the buttons of the demo, the way out.
func get_layout_rects() -> Dictionary:
	var out := {"rows": {}, "buttons": {}, "demo": {}, "close": Rect2(CLOSE_BTN.position * ZOOM, CLOSE_BTN.size * ZOOM)}
	for h in _hits:
		if h.has("kind"):
			(out[h["kind"]] as Dictionary)[h["id"]] = Rect2((h["rect"] as Rect2).position * ZOOM, (h["rect"] as Rect2).size * ZOOM)
	return out

func refresh() -> void:
	_rows.clear()
	if _place_id.is_empty():
		return

	var db = _get_db()
	var city_dict: Dictionary = Neighbourhoods.city(_place_id)
	if city_dict.is_empty():
		return

	_title = _resolve_city_name(_place_id)

	var fp_left := NeighbourhoodProgress.first_picks_left(db, _place_id)
	var p_left := NeighbourhoodProgress.picks_left(db, _place_id)
	var is_complete := NeighbourhoodProgress.city_complete(db, _place_id)
	var openable_list := NeighbourhoodProgress.openable(db, _place_id)
	var openable_set: Dictionary = {}
	for oid in openable_list:
		openable_set[oid] = true

	var status_parts: Array[String] = []
	if fp_left > 0:
		status_parts.append("Choose %d more to start" % fp_left)
	elif is_complete and p_left == 0:
		status_parts.append("City complete")
	else:
		status_parts.append("Picks: %d" % p_left)
		if is_complete:
			status_parts.append("City complete")
	_status = " · ".join(PackedStringArray(status_parts))

	var states_by_id: Dictionary = {}
	if db != null and db.is_open():
		for r_var in db.get_neighbourhood_states(_place_id):
			if r_var is Dictionary:
				var r: Dictionary = r_var
				states_by_id[str(r.get("area_id", ""))] = r

	var camp_dict: Dictionary = city_dict.get("camp", {}) if city_dict.get("camp") is Dictionary else {}
	var camp_id := str(camp_dict.get("id", ""))
	var is_demo := NeighbourhoodProgress.is_demo_profile()
	var rem_daylight := _current_daylight_left(db)

	var hoods_var: Variant = city_dict.get("neighbourhoods", [])
	if not (hoods_var is Array):
		return

	for h_var in hoods_var:
		if not (h_var is Dictionary):
			continue
		var hood: Dictionary = h_var
		var area_id := str(hood.get("id", ""))
		var area_name := str(hood.get("name", area_id))

		var lm_names: Array[String] = []
		var lms_var: Variant = hood.get("landmarks", [])
		if lms_var is Array:
			for lm_var in lms_var:
				if lm_var is Dictionary:
					var lmn := str((lm_var as Dictionary).get("name", ""))
					if not lmn.is_empty():
						lm_names.append(lmn)
		var lm_joined := " · ".join(PackedStringArray(lm_names))

		var has_row := states_by_id.has(area_id)
		var state_val: int = int((states_by_id[area_id] as Dictionary).get("state", 0)) if has_row else 0
		var is_openable := openable_set.has(area_id)
		var can_go_flag := NeighbourhoodProgress.can_go(db, area_id)

		var state_text := "Locked"
		if state_val >= 3:
			state_text = "Finished ✓"
		elif has_row and not can_go_flag:
			state_text = "Walk there"
		elif has_row:
			state_text = "Open"
		elif is_openable:
			state_text = "Can open"

		var zone := str(hood.get("zone", "residential"))
		var types_str := str(NeighbourhoodProgress.ZONE_CARD_TYPES.get(zone, "Normal"))
		var night_str := NeighbourhoodProgress.night_danger(hood)
		var mq: Dictionary = hood.get("main_quest", {}) if hood.get("main_quest") is Dictionary else {}
		var pays_str := str(mq.get("pays", ""))
		var has_bike := TravelItemsService.has_bicycle(db)
		var trip_min := NeighbourhoodProgress.trip_minutes(_place_id, camp_id, area_id, has_bike)
		var trip_tag := WorldClock.daylight_tag_for_cost(trip_min, rem_daylight)
		var trip_col := WorldClock.daylight_color(trip_tag)

		var card_lines: Array[String] = [
			"Types: %s · Night: %s · Pays: %s · Trip: %d min" % [
				types_str, night_str, pays_str, trip_min
			]
		]
		var walks: Array[String] = []
		if has_row and not can_go_flag:
			for r_var in Neighbourhoods.routes_at(area_id):
				if not (r_var is Dictionary):
					continue
				var r_dict: Dictionary = r_var
				var rid := str(r_dict.get("id", ""))
				if not states_by_id.has(rid):
					continue
				var ends_var: Variant = r_dict.get("ends", [])
				if not (ends_var is Array) or (ends_var as Array).size() != 2:
					continue
				var e0 := str((ends_var as Array)[0])
				var e1 := str((ends_var as Array)[1])
				var nbr_id := e1 if e0 == area_id else e0
				var nbr_area: Dictionary = Neighbourhoods.area(nbr_id)
				var nbr_name := str(nbr_area.get("name", nbr_id))
				var r_name := str(r_dict.get("name", rid))
				var nbr_state := int((states_by_id.get(nbr_id, {}) as Dictionary).get("state", 0))
				if nbr_state >= 2:
					walks.append("%s from %s" % [r_name, nbr_name])
				else:
					walks.append("%s from %s (go there first)" % [r_name, nbr_name])
		for walk in walks:
			card_lines.append("Walk: " + walk)
		var card_text := "\n".join(PackedStringArray(card_lines))
		var name_line := "%s — %s" % [area_name, lm_joined] if not lm_joined.is_empty() else area_name

		var demo: Array[Dictionary] = []     # only in the demo: walk a route at once, or finish the main quest
		if is_demo and has_row and not can_go_flag:
			var walk_rids: Array[String] = NeighbourhoodProgress.walk_from(db, area_id)
			for walk_rid in walk_rids:
				var wr_dict: Dictionary = Neighbourhoods.route(walk_rid)
				var wr_ends: Variant = wr_dict.get("ends", [])
				if not (wr_ends is Array) or (wr_ends as Array).size() != 2:
					continue
				var we0 := str((wr_ends as Array)[0])
				var we1 := str((wr_ends as Array)[1])
				var walk_origin_id := we1 if we0 == area_id else we0
				var wr_name := str(wr_dict.get("name", walk_rid))
				demo.append({"id": "DemoWalk_" + walk_rid, "label": "Walk %s (demo)" % wr_name, "press": _on_demo_walk_pressed.bind(walk_rid, walk_origin_id)})

		if is_demo and state_val >= 2 and state_val < 3:
			demo.append({"id": "DemoFinish_" + area_id, "label": "Mark main quest done (demo)", "press": _on_demo_finish_pressed.bind(area_id)})

		_rows.append({
			"area_id": area_id, "name": area_name, "landmarks": lm_joined,
			"name_text": name_line,
			"state_text": state_text,
			"card_text": card_text,
			"types": types_str, "night": night_str, "pays": pays_str, "walks": walks,
			"trip_min": trip_min,
			"trip_daylight_tag": trip_tag,
			"trip_daylight_color": trip_col,
			"has_open": is_openable,
			"has_go": can_go_flag,
			"has_demo_finish": is_demo and state_val >= 2 and state_val < 3,
			"has_demo_walk": demo.any(func(d: Dictionary) -> bool: return str(d["id"]).begins_with("DemoWalk_")),
			"demo": demo,
		})
	_idx = clampi(_idx, 0, maxi(0, _rows.size() - 1))
	_refresh_all()

func _refresh_all() -> void:
	_text_audit.clear()
	_hits.clear()
	clear_layer(_layer)
	window(_layer, TITLE)
	text(_layer, "title", Rect2(20, 12, 150, 16), _title, INK_BLUE, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
	text(_layer, "status", Rect2(174, 12, 216, 16), _status, INK_RED, "normal", HORIZONTAL_ALIGNMENT_RIGHT, false)
	window(_layer, CLOSE_BTN)
	text(_layer, "close", Rect2(CLOSE_BTN.position + Vector2(8, 6), Vector2(50, 16)), "Close", INK, "normal", HORIZONTAL_ALIGNMENT_CENTER, false)
	touch(CLOSE_BTN, _on_close_pressed)
	window(_layer, LIST)
	window(_layer, DETAIL)
	_scroll = clampi(_scroll, maxi(0, _idx - ROWS_SHOWN + 1), mini(_idx, maxi(0, _rows.size() - ROWS_SHOWN)))
	for i in range(_scroll, mini(_rows.size(), _scroll + ROWS_SHOWN)):
		_render_row(i, 46 + (i - _scroll) * ROW)
	if _scroll > 0:
		more_mark(_layer, Vector2(LIST.get_center().x - 4, LIST.position.y - 1), Vector2i.UP)
	if _scroll + ROWS_SHOWN < _rows.size():
		more_mark(_layer, Vector2(LIST.get_center().x - 4, LIST.end.y - 8), Vector2i.DOWN)
	if _rows.is_empty():
		return
	_render_detail(_rows[_idx])
	var act := "Enter  go        " if bool(_rows[_idx]["has_go"]) else ("Enter  open        " if bool(_rows[_idx]["has_open"]) else "")
	hint(_layer, "hint", "Up / Down  choose        %sX  close" % act, HINT_INK, HINT_SHADOW)

func _hit(kind: String, id: String, rect: Rect2, press: Callable) -> void:
	touch(rect, press)
	_hits[-1].merge({"kind": kind, "id": id})

func _button(kind: String, id: String, rect: Rect2, words: String, style: String, press: Callable) -> void:
	card(_layer, rect, Color.WHITE, INK_SHADOW, INK_QUIET)
	text(_layer, kind + ":" + id, Rect2(rect.position + Vector2(3, 3 if style == "small" else 2), rect.size - Vector2(6, 4)), words, INK_BLUE, style, HORIZONTAL_ALIGNMENT_CENTER, false)
	_hit(kind, id, rect, press)

func _render_row(i: int, y: int) -> void:
	var row := _rows[i]
	var id := str(row["area_id"])
	var locked := str(row["state_text"]) == "Locked"
	_hit("rows", id, Rect2(LIST.position.x + 6, y - 1, LIST.size.x - 12, ROW), select_row.bind(i))
	if i == _idx:
		arrow_at(_layer, Vector2(20, y))
	text(_layer, "row:%d:name" % i, Rect2(30, y, 130, 16), str(row["name"]), INK_QUIET if locked else INK, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
	text(_layer, "row:%d:state" % i, Rect2(30, y + 15, 84, 13), str(row["state_text"]).trim_suffix(" ✓"), STATE_INKS[row["state_text"]], "small", HORIZONTAL_ALIGNMENT_LEFT, false)
	text(_layer, "row:%d:trip" % i, Rect2(116, y + 15, 44, 13), "%d min" % int(row["trip_min"]), DAYLIGHT_INKS[row["trip_daylight_tag"]], "small", HORIZONTAL_ALIGNMENT_RIGHT, false)
	if bool(row["has_go"]) or bool(row["has_open"]):
		_button("buttons", id, Rect2(166, y + 4, 40, 20), "Go" if bool(row["has_go"]) else "Open", "normal", _press.bind(i))

func _say(source: String, label: String, words: String, y: int, ink: Color = INK) -> int:
	text(_layer, source + "_label", Rect2(DETAIL_X, y + 2, LABEL_W, 13), label, INK_RED, "small", HORIZONTAL_ALIGNMENT_LEFT, false)
	return y + text(_layer, source, Rect2(DETAIL_X + LABEL_W, y, DETAIL_W - LABEL_W, DETAIL_BOTTOM - y), words, ink) + 4

func _render_detail(row: Dictionary) -> void:
	text(_layer, "detail:name", Rect2(DETAIL_X, 46, DETAIL_W, 16), str(row["name"]), INK_BLUE, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
	var y := 63 + text(_layer, "detail:landmarks", Rect2(DETAIL_X, 63, DETAIL_W, 52), str(row["landmarks"]), INK_QUIET, "small") + 6
	y = _say("detail:types", "TYPES", str(row["types"]), y)
	y = _say("detail:night", "NIGHT", str(row["night"]), y)
	y = _say("detail:pays", "PAYS", str(row["pays"]), y)
	y = _say("detail:trip", "TRIP", "%d min" % int(row["trip_min"]), y, DAYLIGHT_INKS[row["trip_daylight_tag"]])
	for walk in (row["walks"] as Array):
		y = _say("detail:walk", "WALK", str(walk), y, INK_WALK)
	for d in (row["demo"] as Array):
		_button("demo", str(d["id"]), Rect2(DETAIL_X, y, DETAIL_W, 18), str(d["label"]), "small", d["press"])
		y += 20

func _on_open_pressed(area_id: String) -> void:
	var db = _get_db()
	var res := NeighbourhoodProgress.open(db, area_id)
	if bool(res.get("ok", false)):
		sound("menu_confirm", "board")
		state_changed.emit(_place_id)
		refresh()

func _on_go_pressed(area_id: String) -> void:
	var db = _get_db()
	if NeighbourhoodProgress.enter(db, area_id):
		sound("menu_confirm", "board")
		state_changed.emit(_place_id)
		visible = false
		go_requested.emit(area_id)

func _on_demo_walk_pressed(route_id: String, from_area_id: String) -> void:
	var db = _get_db()
	var res := NeighbourhoodProgress.walk_route(db, route_id, from_area_id)
	if bool(res.get("ok", false)):
		var arrived_at := str(res.get("arrived_at", ""))
		state_changed.emit(_place_id)
		visible = false
		go_requested.emit(arrived_at)

func _on_demo_finish_pressed(area_id: String) -> void:
	var db = _get_db()
	var res := QuestEngineRef.finish_neighbourhood_shared(db, area_id, {"demo": true})
	if bool(res.get("ok", false)):
		state_changed.emit(_place_id)
		refresh()

func _on_close_pressed() -> void:
	sound("menu_cancel", "board")
	visible = false
	closed.emit()
