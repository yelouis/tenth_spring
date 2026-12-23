extends Control

# town_map.gd — the country map: every place the player can distort to (Items 20 and 229)
# Contract: docs/implementation_plan_famous_places.md §5, design_art_direction.md §3e

signal place_selected(place_id: String, waypost_lat: float, waypost_lon: float)
signal back_requested()

const Grid := preload("res://world/grid.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const JournalService := preload("res://quests/journal_service.gd")
const SpreadService := preload("res://world/spread_service.gd")
const PlayerSprites := preload("res://world/player_sprites.gd")
const Canvas := preload("res://scenes/town_map_canvas.gd")

const MAP_TABLE := "res://config/country_map.json"
const REACH := 12.0                      # how near the pointer must be to mean a place, in art pixels: no two marks stand closer
const KEY_DIRS := {KEY_UP: Vector2i.UP, KEY_W: Vector2i.UP, KEY_DOWN: Vector2i.DOWN, KEY_S: Vector2i.DOWN,
	KEY_LEFT: Vector2i.LEFT, KEY_A: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT, KEY_D: Vector2i.RIGHT}
const TITLE := "Distort to where?"
const HINT := "Arrows  choose        Q / E  next open place        + / -  zoom        L  list        Enter  go        X  close"
const HINT_LIST := "Up / Down  choose        Left / Right  ten at a time        + / -  zoom        L  map only        Enter  go        X  close"
const LEGEND: Array = [["city", "City"], ["park", "Park"], ["city_done", "Complete"], ["city_fog", "Under fog"]]
const LIST_BUTTON := Rect2(696, 12, 80, 20)
const ZOOM_BUTTON := Rect2(782, 12, 80, 20)
const CLOSE_BUTTON := Rect2(868, 12, 80, 20)
const LIST := Rect2(8, 44, 372, 484)     # the list's panel; the map shows beside it
const LIST_TOP := 55.0
const ROW := 22
const ROWS := 21                         # rows seen at once
const HEAD_GO := "YOU CAN GO HERE"
const HEAD_SOON := "OPEN, NOT BUILT YET"
const INK := Color8(255, 255, 255)
const INK_MUTED := Color8(168, 172, 190)
const SHADOW := Color8(40, 40, 56)
const PILLS := {"OPEN": Color8(176, 96, 40), "COMPLETE": Color8(56, 120, 80), "NOT BUILT YET": Color8(76, 84, 110), "UNDER FOG": Color8(44, 50, 68)}

var _places: Array = []
var _places_by_id: Dictionary = {}
var _markers: Dictionary = {}            # place_id -> Button (never seen: it holds the place's state for the code that asks)
var _distort_set: Dictionary = {}        # place_id -> reason
var _ringed_set: Dictionary = {}         # place_id -> true
var _table: Dictionary = {}              # place_id -> [x, y, clearing radius], from country_map.json
var _at: Dictionary = {}                 # place_id -> Vector2i, in art pixels
var _cursor_id := ""
var _zoom := Canvas.FAR
var _list_open := false
var _rows: Array[String] = []            # the list: a place_id, or "#" and a heading
var _top_row := 0
var _pressed_at := Vector2.INF           # where the left button went down; INF while it is up
var _dragging := false
var _word_cache: Dictionary = {}
var _list: Control = null
var _audio: Node = null
var _cache_dir := "user://rom_cache"
var _no_rom := false

@onready var map_canvas: Control = $MapCanvas
@onready var markers_container: Control = $MapCanvas/Markers
@onready var words: Control = $Words
@onready var info_label: Label = $InfoLabel

func _ready() -> void:
	_sync_to_viewport()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	markers_container.gui_input.connect(_on_map_gui_input)
	_list = Control.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_list.visible = false
	_list.draw.connect(_draw_list)
	add_child(_list)
	move_child(_list, words.get_index())
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP_TABLE))
	if parsed is Dictionary:
		_table = (parsed as Dictionary).get("places", {})
	load_places_from_config()

func set_battle_audio(audio_node: Node) -> void:
	_audio = audio_node

func _play(cue: String) -> void:
	if _audio != null and is_instance_valid(_audio):
		_audio.call("handle_cue", cue)

func _sync_to_viewport() -> void:
	var vp_size := get_viewport_rect().size
	if vp_size.x > 0.0 and vp_size.y > 0.0 and not (get_parent() is Control):
		anchor_left = 0.0
		anchor_top = 0.0
		anchor_right = 0.0
		anchor_bottom = 0.0
		position = Vector2.ZERO
		size = vp_size

func _on_viewport_size_changed() -> void:
	_sync_to_viewport()
	if not _places.is_empty():
		refresh_markers()

func load_places_from_config(config_path: String = "") -> void:
	_places = RevealEngine.load_places(config_path)
	if config_path.is_empty():               # the player's map never shows the tests' own places
		_places = _places.filter(func(p): return _table.has(str(p.get("id", ""))))
	_places_by_id.clear()
	for p in _places:
		_places_by_id[str(p.get("id", ""))] = p
	refresh_markers()

func refresh_markers() -> void:
	_read_progress()
	for child in markers_container.get_children():
		child.queue_free()
	_markers.clear()
	_at.clear()
	var clearings: Array = []
	var fogged: Array[Dictionary] = []
	var open_marks: Array[Dictionary] = []
	for p in _places:
		var pid := str(p.get("id", ""))
		var wp: Dictionary = p.get("waypost", {})
		if not (wp.has("lat") and wp.has("lon")):
			continue                         # a spot inside a city has no mark of its own
		var row: Array = _table.get(pid, [])
		if row.size() == 3:
			_at[pid] = Vector2i(int(row[0]), int(row[1]))
		else:                                # a place the table doesn't know (a test's): its true spot
			_at[pid] = Vector2i(latlon_to_map_pos(float(wp["lat"]), float(wp["lon"]), Rect2(Vector2(8, 8), Vector2(Canvas.PICTURE) - Vector2(16, 16))))
		_add_marker(pid)
		var look := {"at": _at[pid], "kind": _mark_kind(pid)}
		if is_place_lit(pid):
			clearings.append([_at[pid].x, _at[pid].y, int(row[2]) if row.size() == 3 else 40])
			open_marks.append(look)
		else:
			fogged.append(look)
	map_canvas.call("show_map", clearings, not _at.is_empty() and fogged.is_empty(), fogged + open_marks)
	_show_player()
	_build_list()
	if not _at.has(_cursor_id):
		_cursor_id = _first_cursor()
	_move_cursor(_cursor_id)
	_look_at_cursor()

func _read_progress() -> void:
	_distort_set.clear()
	_ringed_set.clear()
	var db_inst = _get_db()
	if db_inst == null or not db_inst.is_open():
		return
	for d in db_inst.get_all_distort_entries():
		_distort_set[str(d.get("place_id", ""))] = str(d.get("reason", "visited"))
	for a in db_inst.get_all_area_reveals():
		var a_pid := str(a.get("area_key", ""))
		if str(a.get("kind", "")) == "city" and not Neighbourhoods.is_ready(a_pid):
			_ringed_set[a_pid] = true
	for p in _places:
		var pid := str((p as Dictionary).get("id", ""))
		if Neighbourhoods.is_ready(pid) and NeighbourhoodProgress.city_complete(db_inst, pid):
			_ringed_set[pid] = true

func _status(pid: String) -> String:
	if not is_place_lit(pid):
		return "UNDER FOG"
	if not Neighbourhoods.is_ready(pid):
		return "NOT BUILT YET"
	return "COMPLETE" if is_place_ringed(pid) else "OPEN"

func _mark_kind(pid: String) -> String:
	var kind := "city" if str((_places_by_id.get(pid, {}) as Dictionary).get("kind", "")) == "city" else "park"
	return kind + str({"OPEN": "", "COMPLETE": "_done", "NOT BUILT YET": "_soon", "UNDER FOG": "_fog"}[_status(pid)])

func _add_marker(pid: String) -> void:
	var p: Dictionary = _places_by_id.get(pid, {})
	var status := _status(pid)
	var btn := Button.new()
	btn.name = "Marker_" + pid.replace(":", "_").replace("-", "_")
	btn.self_modulate.a = 0.0
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_IGNORE    # the map finds the place itself, so no mark can cover another
	btn.disabled = status == "UNDER FOG"
	btn.text = str({"UNDER FOG": "·", "COMPLETE": "◎"}.get(status, "●"))
	btn.tooltip_text = "%s (%s)\nStatus: %s\nWaypost: %s" % [str(p.get("name", pid)), str(p.get("kind", "")).capitalize(),
		str({"OPEN": "Distort Available", "COMPLETE": "City Complete", "NOT BUILT YET": "Not built yet", "UNDER FOG": "Locked"}[status]),
		str((p.get("waypost", {}) as Dictionary).get("name", "Waypost"))]
	btn.pressed.connect(func(): select_place(pid))
	markers_container.add_child(btn)
	btn.size = btn.get_combined_minimum_size().max(Vector2(22, 22))
	_markers[pid] = btn
	_place_marker(pid)

func _place_marker(pid: String) -> void:
	var btn: Button = _markers[pid]
	btn.position = map_canvas.call("to_screen", _at[pid]) - btn.size / 2.0

func is_place_lit(place_id: String) -> bool:
	return _distort_set.has(place_id)

func is_place_ringed(place_id: String) -> bool:
	return _ringed_set.has(place_id)

func get_marker(place_id: String) -> Button:
	return _markers.get(place_id, null)

func get_cursor_place() -> String:
	return _cursor_id

## The place the pointer means: on the list, the row's; on the map, the nearest one within REACH. "" when it means none.
func place_at(pos: Vector2) -> String:
	if _list_open and LIST.has_point(pos):
		var i := _top_row + int(floorf((pos.y - LIST_TOP) / ROW))
		return _rows[i] if pos.y >= LIST_TOP and i >= 0 and i < mini(_rows.size(), _top_row + ROWS) and not _rows[i].begins_with("#") else ""
	if not (map_canvas.get("view") as Rect2).has_point(pos):
		return ""
	var best := ""
	var best_d := REACH * _zoom
	for pid in _at:
		var d := pos.distance_to(map_canvas.call("to_screen", _at[pid]))
		if d < best_d:
			best = pid
			best_d = d
	return best

## A click does what a key can do. It counts when the button comes up, so that a press that moves can drag the map instead.
func _on_map_gui_input(event: InputEvent) -> void:
	var over_list := event is InputEventMouse and _list_open and LIST.has_point((event as InputEventMouse).position)
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _pressed_at.is_finite() and not over_list and (_dragging or mm.position.distance_to(_pressed_at) > 6.0):
			_dragging = true
			_set_view(_zoom, (map_canvas.get("origin") as Vector2) + mm.relative)
			return
		var over := place_at(mm.position)
		if not over.is_empty() and over != _cursor_id and not _pressed_at.is_finite():
			_move_cursor(over)
			if over_list:
				_look_at_cursor()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				_turn(-1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1, mb.position)
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_pressed_at = mb.position
			_dragging = false
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			var was_drag := _dragging
			_pressed_at = Vector2.INF
			_dragging = false
			if not was_drag:
				_click(mb.position)
	elif event is InputEventPanGesture:          # two fingers on a trackpad
		var pg := event as InputEventPanGesture
		if _list_open and LIST.has_point(pg.position):
			_scroll_list(int(signf(pg.delta.y)))
		else:
			_set_view(_zoom, (map_canvas.get("origin") as Vector2) - pg.delta * 12.0)
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		if absf(mg.factor - 1.0) > 0.01:
			_set_zoom(Canvas.NEAR if mg.factor > 1.0 else Canvas.FAR, mg.position)

func _click(pos: Vector2) -> void:
	if CLOSE_BUTTON.has_point(pos):
		_on_back_pressed()
	elif ZOOM_BUTTON.has_point(pos):
		_set_zoom(Canvas.NEAR if _zoom == Canvas.FAR else Canvas.FAR)
	elif LIST_BUTTON.has_point(pos):
		_toggle_list()
	else:
		var hit := place_at(pos)
		if not hit.is_empty():
			_move_cursor(hit)
			select_place(hit)

## One turn of the wheel: the list scrolls under the pointer; the map comes nearer or goes farther, round the pointer.
func _turn(down: int, pos: Vector2) -> void:
	if _list_open and LIST.has_point(pos):
		_scroll_list(down * 3)
	else:
		_set_zoom(Canvas.FAR if down > 0 else Canvas.NEAR, pos)

func _set_zoom(new_zoom: int, round_spot: Vector2 = Vector2.INF) -> void:
	if new_zoom == _zoom:
		return
	_play("menu_select")
	var was := float(_zoom)
	_zoom = new_zoom
	if round_spot.is_finite():
		_set_view(_zoom, round_spot - (round_spot - (map_canvas.get("origin") as Vector2)) / was * _zoom)
	else:
		_look_at_cursor()
	_move_cursor(_cursor_id)

func _toggle_list() -> void:
	_play("menu_select")
	_list_open = not _list_open
	_list.visible = _list_open
	_look_at_cursor()
	_reveal_row()
	_move_cursor(_cursor_id)

func _free_part() -> Rect2:
	var f := Canvas.FRAME
	return Rect2(LIST.end.x, f.position.y, f.end.x - LIST.end.x, f.size.y) if _list_open else f

func _set_view(new_zoom: int, top_left: Vector2) -> void:
	map_canvas.call("set_view", new_zoom, _free_part(), top_left)
	for pid in _markers:
		_place_marker(pid)

func _look_at_cursor() -> void:
	_set_view(_zoom, _free_part().get_center() - Vector2(_at.get(_cursor_id, Canvas.PICTURE / 2) * _zoom))

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _screenshot_mode or not (event is InputEventKey) or not (event as InputEventKey).pressed:
		return
	var ke := event as InputEventKey
	if KEY_DIRS.has(ke.keycode):
		var dir: Vector2i = KEY_DIRS[ke.keycode]
		_go_to(next_row(_cursor_id, dir.y + dir.x * 10) if _list_open else next_place(_cursor_id, dir))
	elif ke.keycode == KEY_Q or ke.keycode == KEY_E:
		_go_to(next_open(_cursor_id, -1 if ke.keycode == KEY_Q else 1))
	elif ke.echo:
		return
	elif ke.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
		_set_zoom(Canvas.NEAR)
	elif ke.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
		_set_zoom(Canvas.FAR)
	elif ke.keycode == KEY_L:
		_toggle_list()
	elif ke.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z]:
		select_place(_cursor_id)
	elif ke.keycode in [KEY_ESCAPE, KEY_X, KEY_BACKSPACE]:
		_on_back_pressed()
	else:
		return
	var vp := get_viewport()    # null when the map has just closed
	if vp != null:
		vp.set_input_as_handled()

func _go_to(pid: String) -> void:
	_play("menu_move")
	_move_cursor(pid)
	_look_at_cursor()
	_reveal_row()

## The list: the places you can go to, then the open ones nobody has built, then the rest by region from east to west; names in order.
func _build_list() -> void:
	var groups := {}
	var east := {}
	for pid in _at:
		var status := _status(pid)
		var head := HEAD_GO if status in ["OPEN", "COMPLETE"] else (HEAD_SOON if status == "NOT BUILT YET" else str((_places_by_id[pid] as Dictionary).get("region", "")).to_upper())
		if not groups.has(head):
			groups[head] = []
		groups[head].append(pid)
		east[head] = maxi(int(east.get(head, 0)), _at[pid].x)
	east[HEAD_GO] = 2000
	east[HEAD_SOON] = 1000
	var heads: Array = groups.keys()
	heads.sort_custom(func(a, b): return east[a] > east[b])
	_rows.clear()
	for head in heads:
		_rows.append("#" + head)
		var ids: Array = groups[head]
		ids.sort_custom(func(a, b): return _name_of(a) < _name_of(b))
		for pid in ids:
			_rows.append(pid)

func _name_of(pid: String) -> String:
	return str((_places_by_id.get(pid, {}) as Dictionary).get("name", pid))

## The place `step` places up or down the list from this one; at an end it stays there.
func next_row(from_id: String, step: int) -> String:
	var ids := _rows.filter(func(r: String) -> bool: return not r.begins_with("#"))
	return ids[clampi(ids.find(from_id) + step, 0, ids.size() - 1)] if not ids.is_empty() else from_id

func _scroll_list(rows: int) -> void:
	_top_row = clampi(_top_row + rows, 0, maxi(0, _rows.size() - ROWS))
	_list.queue_redraw()

func _reveal_row() -> void:
	var i := _rows.find(_cursor_id)
	if i >= 0:
		_scroll_list(mini(0, i - 1 - _top_row) + maxi(0, i + 1 - (_top_row + ROWS - 1)))

## The place an arrow leads to: the nearest within 45 degrees of it, else the nearest anywhere on that side.
func next_place(from_id: String, dir: Vector2i) -> String:
	if not _at.has(from_id):
		return _first_cursor()
	for narrow in [true, false]:
		var best := ""
		var best_s := 1 << 30
		for pid in _at:
			var v: Vector2i = _at[pid] - _at[from_id]
			var along := v.x * dir.x + v.y * dir.y
			var across := absi(v.x * dir.y - v.y * dir.x)
			if along <= 0 or (narrow and across > along) or along + across >= best_s:
				continue
			best = pid
			best_s = along + across
		if not best.is_empty():
			return best
	return from_id

## The next (or the one before) open place, from west to east.
func next_open(from_id: String, step: int) -> String:
	var ids: Array = _at.keys().filter(func(pid): return is_place_lit(pid) or pid == from_id)
	ids.sort_custom(func(a, b): return _at[a].x * 1000 + _at[a].y < _at[b].x * 1000 + _at[b].y)
	return ids[posmod(ids.find(from_id) + step, ids.size())] if not ids.is_empty() else from_id

func _last_place() -> String:
	var db_inst = _get_db()
	return str(db_inst.get_db_meta("last_place", "")) if db_inst != null and db_inst.is_open() else ""

## The player's own head on the place they were in last, as on the games' maps.
func _show_player() -> void:
	var last := _last_place()
	if not _at.has(last) or _no_rom:
		map_canvas.call("set_player", Vector2i(-1, -1), null)
		return
	var body := PlayerSprites.resolve_texture(int(_get_db().get_player_sprite_index()), "S", "walk", "stand", false, _cache_dir)
	map_canvas.call("set_player", _at[last], body)

func _first_cursor() -> String:
	var last := _last_place()
	if _at.has(last):
		return last
	for pid in _at:
		if is_place_lit(pid):
			return pid
	return _at.keys()[0] if not _at.is_empty() else ""

func _move_cursor(pid: String) -> void:
	_cursor_id = pid
	var ends: Array[Vector2i] = []
	for n in SpreadService.neighbours_of(pid):
		if _at.has(n):
			ends.append(_at[n])
	var names: Array[Dictionary] = []        # from close by: this place's name, then every open one's
	if _zoom == Canvas.NEAR:
		for n in [pid] + _at.keys().filter(func(q): return q != pid and is_place_lit(q)):
			if _at.has(n):
				names.append({"at": _at[n], "tex": _word(_name_of(n), "small", INK)})
	map_canvas.call("set_cursor", _at.get(pid, Vector2i(-1, -1)), ends, names)
	_list.queue_redraw()
	_draw_words("")

func select_place(place_id: String) -> bool:
	_play("menu_select")
	var p: Dictionary = _places_by_id.get(place_id, {})
	var pname := str(p.get("name", place_id))
	if not is_place_lit(place_id):
		_say("The fog hasn't lifted there yet: %s" % pname)
		return false
	if not Neighbourhoods.is_ready(place_id):
		_say("Not built yet: %s" % pname)
		return false
	var wp: Dictionary = p.get("waypost", {})
	place_selected.emit(place_id, float(wp.get("lat", 0.0)), float(wp.get("lon", 0.0)))
	var main_node = get_parent()
	if main_node != null and main_node.has_method("distort_to_place"):
		main_node.distort_to_place(place_id)
	elif main_node != null and main_node.has_method("open_map_view_for_place"):
		main_node.open_map_view_for_place(place_id)
	elif get_tree() != null and get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://world/map_view.tscn")
	return true

func _say(text: String) -> void:
	info_label.text = text
	_draw_words(text)

func _on_back_pressed() -> void:
	back_requested.emit()
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_home_hub"):
		main_node.open_home_hub()
	elif get_tree() != null and get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://scenes/home_hub.tscn")

func _word(text: String, style: String, ink: Color) -> Texture2D:
	var key := "%s|%s|%s" % [style, ink.to_html(), text]
	if not _word_cache.has(key):
		_word_cache[key] = EmeraldFontRef.render_text_texture(text, ink, SHADOW, style, 0, 0, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	return _word_cache[key]

func _draw_list() -> void:
	_list.draw_rect(LIST, Canvas.EDGE_PANEL)
	_list.draw_rect(LIST.grow(-2), Canvas.FILL_PANEL)
	for k in range(mini(ROWS, _rows.size() - _top_row)):
		var row := _rows[_top_row + k]
		var y := LIST_TOP + k * ROW
		if row.begins_with("#"):
			_list.draw_texture(_word(row.substr(1), "small", INK_MUTED), Vector2(20, y + 8))
			_list.draw_rect(Rect2(20, y + 20, 340, 1), Canvas.EDGE_PANEL)
			continue
		var status := _status(row)
		if row == _cursor_id:
			_list.draw_rect(Rect2(14, y, 352, ROW), PILLS["OPEN"])
		_list.draw_texture(map_canvas.call("mark_texture", _mark_kind(row)), Vector2(20, y + 3))
		_list.draw_texture(_word(_name_of(row), "normal", INK if status != "UNDER FOG" or row == _cursor_id else INK_MUTED), Vector2(44, y + 4))
		var note := "complete" if status == "COMPLETE" else ""
		if status == "OPEN" and row.begins_with("city:"):
			var done := _hoods_done(row)
			note = "%d of %d" % [done.x, done.y]
		_list.draw_texture(_word(note, "small", INK_MUTED if row != _cursor_id else INK), Vector2(356 - EmeraldFontRef.measure_text(note, "small", _cache_dir, _no_rom), y + 7))
	if _rows.size() > ROWS:                   # how far down the list this is
		var track := Rect2(369, LIST_TOP, 5, ROW * ROWS)
		_list.draw_rect(track, Canvas.FILL_BG_STRIPE)
		_list.draw_rect(Rect2(track.position + Vector2(0, track.size.y * _top_row / _rows.size()), Vector2(5, track.size.y * ROWS / _rows.size())), Canvas.EDGE_PANEL)

func _put(text: String, at: Vector2, style: String = "small", ink: Color = INK_MUTED, right_edge: bool = false) -> int:
	var w := EmeraldFontRef.measure_text(text, style, _cache_dir, _no_rom)
	var tr := TextureRect.new()
	tr.texture = _word(text, style, ink)
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.position = at - Vector2(w if right_edge else 0, 0)
	words.add_child(tr)
	return w

func _pill(text: String, fill: Color, rect: Rect2) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = Color8(110, 120, 150)
	sb.set_border_width_all(1)
	sb.anti_aliasing = false
	var pnl := Panel.new()
	pnl.position = rect.position
	pnl.size = rect.size
	pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pnl.add_theme_stylebox_override("panel", sb)
	words.add_child(pnl)
	var w := EmeraldFontRef.measure_text(text, "small", _cache_dir, _no_rom)
	_put(text, rect.position + Vector2(floorf((rect.size.x - w) / 2.0), floorf((rect.size.y - 10) / 2.0)), "small", INK)

func _draw_words(message: String) -> void:
	for c in words.get_children():
		words.remove_child(c)
		c.queue_free()
	_put(TITLE, Vector2(20, 14), "normal", INK)
	var x := 330.0
	for row in LEGEND:
		var icon := TextureRect.new()
		icon.texture = map_canvas.call("mark_texture", str(row[0]))
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(x, 14)
		words.add_child(icon)
		x += 22 + _put(str(row[1]), Vector2(x + 22, 17)) + 16
	_pill("L  Map" if _list_open else "L  List", Color8(44, 50, 68), LIST_BUTTON)
	_pill("-  Zoom out" if _zoom == Canvas.NEAR else "+  Zoom in", Color8(44, 50, 68), ZOOM_BUTTON)
	_pill("X  Close", Color8(44, 50, 68), CLOSE_BUTTON)
	var hint := HINT_LIST if _list_open else HINT
	_put(hint, Vector2(480 - EmeraldFontRef.measure_text(hint, "small", _cache_dir, _no_rom) / 2, 613))
	if _cursor_id.is_empty():
		return
	var p: Dictionary = _places_by_id.get(_cursor_id, {})
	var kind := "City" if str(p.get("kind", "")) == "city" else "Park"
	_put(str(p.get("name", _cursor_id)), Vector2(20, 543), "normal", INK)
	if message.is_empty():
		message = "Waypost: %s" % str((p.get("waypost", {}) as Dictionary).get("name", ""))
		if not is_place_lit(_cursor_id):
			message = "Finish a place beside it to lift the fog here."
	_put(kind + " - " + str(p.get("region", "")), Vector2(20, 562))
	_put(message, Vector2(20, 577), "small", INK)
	var status := _status(_cursor_id)
	_pill(status, PILLS[status], Rect2(840, 543, 100, 16))
	if is_place_lit(_cursor_id) and kind == "City" and Neighbourhoods.is_ready(_cursor_id):
		var done := _hoods_done(_cursor_id)
		_put("%d of %d neighbourhoods" % [done.x, done.y], Vector2(940, 577), "small", INK_MUTED, true)

func _hoods_done(place_id: String) -> Vector2i:
	var cp: Dictionary = JournalService.get_city_progress(_get_db(), place_id)
	return Vector2i(int(cp.get("finished_count", 0)), int(cp.get("total_count", 0)))

static func latlon_to_map_pos(lat: float, lon: float, rect: Rect2) -> Vector2:
	var min_wm := Grid.latlon_to_wm(24.0, -125.0)
	var max_wm := Grid.latlon_to_wm(50.0, -66.0)
	var pt_wm := Grid.latlon_to_wm(lat, lon)
	var u := clampf((pt_wm.x - min_wm.x) / (max_wm.x - min_wm.x), 0.0, 1.0)
	var v := clampf((max_wm.y - pt_wm.y) / (max_wm.y - min_wm.y), 0.0, 1.0)
	return Vector2(rect.position.x + u * rect.size.x, rect.position.y + v * rect.size.y)

func _get_db():
	var root = get_tree().root if get_tree() != null else null
	if root != null and root.has_node("DB"):
		return root.get_node("DB")
	return null

var _screenshot_mode: bool = false
var _screenshot_path: String = ""
var _screenshot_target_frames: int = 10
var _screenshot_frames: int = 0

func setup_screenshot(path: String, frames: int = 10) -> void:
	_screenshot_mode = true
	_screenshot_path = path
	_screenshot_target_frames = frames
	_screenshot_frames = 0
	if not RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
		RenderingServer.frame_post_draw.connect(_on_frame_post_draw)

func _on_frame_post_draw() -> void:
	if not _screenshot_mode:
		return
	_screenshot_frames += 1
	if _screenshot_frames >= _screenshot_target_frames:
		_screenshot_mode = false
		var img: Image = get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			var err := img.save_png(_screenshot_path)
			if err != OK:
				printerr("[FAIL] Failed to save screenshot to %s: %d" % [_screenshot_path, err])
				get_tree().quit(1)
				return
			print("SCREENSHOT_SAVED %s" % _screenshot_path.get_file())
			get_tree().quit(0)
		else:
			printerr("[FAIL] Viewport texture returned empty image")
			get_tree().quit(1)

