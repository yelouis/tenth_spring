class_name HomePickScreen
extends Control

## game/ui/home_pick_screen.gd — "Where is home?" on the country's own map: a list of the built cities, a picture postcard of each, and the fog that lifts there first (Decisions 86, 142 and 170)
## The screen writes nothing: `home_chosen` goes out after YES and the fog's lifting, and main.gd hands it to JourneyService.

signal home_chosen(place_id: String)

const Kit := preload("res://ui/screen_kit.gd")
const TalkBoxRef := preload("res://ui/talk_box.gd")
const TownMapCanvasRef := preload("res://scenes/town_map_canvas.gd")
const JourneyService := preload("res://home/journey_service.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const CARDS_PATH := "res://config/home_cards.json"
const MAP_PATH := "res://config/country_map.json"
const ASK: Array[String] = ["Where is home? The fog will lift\nthere first.", "Wild Pokémon and trainers keep pace\nwith your team, so any city will do."]
const TITLE := "WHERE IS HOME?"
const CONFIRM := "Is %s home?"
const LIFTING := "The fog is lifting over %s."
const ROWS := 5                    # rows of the list on the screen at once; a longer list scrolls
const ROW := 14
const LIST_AT := Vector2(2, 2)
const CARD_AT := Vector2(144, 5)
const CARD_SIZE := Vector2(92, 64)
const CITY_AT := Vector2(122, 90)  # where the chosen city comes to rest on the screen, when the map reaches that far
const PEEK := 13.0                 # the clearing round a city the arrow is on, and round the one that was chosen
const LIFT := 64.0
const LIFT_SECONDS := 1.6
const PAN_SPEED := 9.0
const YES_NO_CORNER := Vector2(238, 112)     # its lower right corner, on the message box
const MARK := 17
const DISC := "shader_type canvas_item;
uniform vec2 middle; uniform float radius; uniform vec2 sheet;
void fragment() {
	vec2 p = floor(UV * sheet);
	float d = distance(p, middle);
	bool rim = d > radius - 3.0 && mod(p.x + p.y, 2.0) < 0.5;
	if (d > radius || rim) { discard; }
}"

var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _no_rom := false
var _audio: Node = null
var _stage := "ask"                # "ask", "pick", "confirm", "lifting"
var _cities: Array[Dictionary] = []    # {"id", "name", "card", "line", "at": Vector2i}
var _index := 0
var _first_row := 0
var _yes := true
var _radius := 0.0
var _want := PEEK
var _lift_left := 0.0
var _shown_id := ""                # the city the clearing is round just now
var _canvas: Control
var _land: Control
var _clear_mat: ShaderMaterial
var _pins: Dictionary = {}
var _list: Control                 # as wide as the longest city name in it, on the screen or not
var _rows: Array[Button] = []
var _arrow: TextureRect
var _card: Control
var _talk: Control
var _ask_box: Control
var _ask_arrow: TextureRect
var _clock := 0.0

static func load_cards() -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(CARDS_PATH))
	return (d as Dictionary).get("cards", {}) as Dictionary if d is Dictionary else {}

static func positions() -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	return (d as Dictionary).get("places", {}) as Dictionary if d is Dictionary else {}

## `cities` is only for the tests, which try the names of cities that aren't built yet: [{"id", "name"}].
func open(cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false, cities: Array = []) -> void:
	name = "HomePickScreen"
	size = Vector2(960, 640)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom
	var cards := load_cards()
	var at := positions()
	for c in (JourneyService.ready_cities() if cities.is_empty() else cities):
		var row: Dictionary = cards.get(str(c["id"]), {})
		var p: Array = at.get(str(c["id"]), [235, 120, 40])
		_cities.append({"id": c["id"], "name": c["name"], "card": str(row.get("card", "")), "line": str(row.get("line", "")), "at": Vector2i(int(p[0]), int(p[1]))})
	_canvas = Kit.canvas(self)
	_build_land()
	_build_list()
	_card = Control.new()
	_card.name = "Card"
	_card.position = CARD_AT
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_card)
	_talk = TalkBoxRef.new()
	_canvas.add_child(_talk)
	_talk.call("open", _cache_dir, _no_rom)
	_talk.connect("done", _start_picking)
	_build_yes_no()
	_list.visible = false
	_card.visible = false
	_land.position = _land_goal()
	_talk.call("say", ASK)

func set_battle_audio(audio_node: Node) -> void:
	_audio = audio_node

func get_stage() -> String:
	return _stage

func get_city_ids() -> Array[String]:
	var ids: Array[String] = []
	for c in _cities:
		ids.append(str(c["id"]))
	return ids

func get_selected_id() -> String:
	return str(_cities[_index]["id"]) if _index < _cities.size() else ""

func get_row_button(place_id: String) -> Button:
	var n := get_city_ids().find(place_id)
	return _rows[n - _first_row] if n >= _first_row and n < _first_row + _rows.size() else null

func is_yes() -> bool:
	return _yes

func _build_land() -> void:
	_land = Control.new()
	_land.name = "Land"
	_land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_land)
	Kit.picture(_land, ImageTexture.create_from_image(TownMapCanvasRef.compose_land([], false)), Vector2.ZERO, Vector2.ZERO, "Fogged")
	var clear := Kit.picture(_land, ImageTexture.create_from_image(TownMapCanvasRef.compose_land([], true)), Vector2.ZERO, Vector2.ZERO, "Clear")
	_land.size = clear.size
	var sh := Shader.new()
	sh.code = DISC
	_clear_mat = ShaderMaterial.new()
	_clear_mat.shader = sh
	_clear_mat.set_shader_parameter("sheet", clear.size)
	_clear_mat.set_shader_parameter("radius", 0.0)
	clear.material = _clear_mat
	var marks := Kit.own_picture("country_map_marks.png")
	for c in _cities:
		var a := AtlasTexture.new()
		a.atlas = marks
		a.region = Rect2(0, 0, MARK, MARK)
		var pin := Kit.picture(_land, a, Vector2(c["at"] as Vector2i) - Vector2(8, 8), Vector2(MARK, MARK), "Pin_" + str(c["id"]).trim_prefix("city:"))
		pin.mouse_filter = Control.MOUSE_FILTER_STOP
		pin.gui_input.connect(_on_pin_input.bind(str(c["id"])))
		pin.mouse_entered.connect(_on_pin_hovered.bind(str(c["id"])))
		_pins[str(c["id"])] = pin
	var cursor := AtlasTexture.new()
	cursor.atlas = marks
	cursor.region = Rect2(8 * MARK, 0, MARK, MARK)
	Kit.picture(_land, cursor, Vector2.ZERO, Vector2(MARK, MARK), "Ring").visible = false

func _build_list() -> void:
	var shown := mini(ROWS, _cities.size())
	var wide := Kit.list_width(_cities.map(func(c: Dictionary) -> String: return str(c["name"])), TITLE, _cache_dir, _no_rom)
	_list = Kit.window(_canvas, Rect2(LIST_AT, Vector2(wide, 28 + shown * ROW)), _cache_dir, _no_rom, "List")
	Kit.words(_list, TITLE, Rect2(Kit.PAD, Vector2(wide - Kit.PAD.x * 2.0, 12)), _cache_dir, _no_rom, "small", Kit.INK_BLUE)
	for i in shown:
		var b := Button.new()
		b.name = "Row_%d" % i
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(4, 18 + i * ROW)
		b.size = Vector2(wide - 8.0, ROW)
		for k in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		Kit.words(b, "", Rect2(Kit.ARROW_ROOM - 4.0, 2, wide - Kit.ARROW_ROOM, 16), _cache_dir, _no_rom, "normal", Kit.INK, Kit.INK_SHADOW, HORIZONTAL_ALIGNMENT_LEFT, "Name")
		b.mouse_entered.connect(_on_row_hovered.bind(i))
		b.pressed.connect(_on_row_pressed.bind(i))
		_list.add_child(b)
		_rows.append(b)
	_arrow = Kit.arrow(_list, _cache_dir, _no_rom)

func _build_yes_no() -> void:
	var wide := Kit.list_width(["YES", "NO"], "", _cache_dir, _no_rom)
	_ask_box = Kit.window(_canvas, Rect2(YES_NO_CORNER - Vector2(wide, 40), Vector2(wide, 40)), _cache_dir, _no_rom, "YesNo")
	for i in 2:
		var b := Button.new()
		b.name = "YesButton" if i == 0 else "NoButton"
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(4, 5 + i * 15)
		b.size = Vector2(wide - 8.0, 15)
		for k in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		Kit.words(b, "YES" if i == 0 else "NO", Rect2(Kit.ARROW_ROOM - 4.0, 2, wide - Kit.ARROW_ROOM, 16), _cache_dir, _no_rom)
		b.mouse_entered.connect(_set_yes.bind(i == 0))
		b.pressed.connect(_answer.bind(i == 0))
		_ask_box.add_child(b)
	_ask_arrow = Kit.arrow(_ask_box, _cache_dir, _no_rom)
	_ask_box.visible = false

func _start_picking() -> void:
	_stage = "pick"
	_list.visible = true
	_card.visible = true
	(_land.get_node("Ring") as Control).visible = true
	_select(_index, false)

func _select(n: int, sound: bool = true) -> void:
	if _cities.is_empty():
		return
	_index = posmod(n, _cities.size())
	_first_row = clampi(_first_row, _index - _rows.size() + 1, _index)
	for i in _rows.size():
		Kit.set_words(_rows[i].get_node("Name") as TextureRect, str(_cities[_first_row + i]["name"]), _cache_dir, _no_rom)
	_arrow.position = _rows[_index - _first_row].position + Vector2(4, -1)
	var c: Dictionary = _cities[_index]
	for ch in _card.get_children():
		_card.remove_child(ch)
		ch.queue_free()
	var edge := ColorRect.new()
	edge.color = Color8(40, 48, 72, 150)
	edge.position = Vector2(2, 2)
	edge.size = CARD_SIZE
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(edge)
	Kit.picture(_card, Kit.own_picture(str(c["card"])), Vector2.ZERO, CARD_SIZE, "Postcard")
	(_land.get_node("Ring") as Control).position = Vector2(c["at"] as Vector2i) - Vector2(8, 8)
	if _shown_id != str(c["id"]):
		_shown_id = str(c["id"])
		_radius = 0.0
		_clear_mat.set_shader_parameter("middle", Vector2(c["at"] as Vector2i))
	_talk.call("say", [str(c["line"])], true)
	if sound:
		_sfx("menu_move")

func _open_confirm() -> void:
	_stage = "confirm"
	_sfx("menu_select")
	_talk.call("say", [CONFIRM % str(_cities[_index]["name"])], true)
	_ask_box.visible = true
	_set_yes(true)

func _set_yes(yes: bool) -> void:
	_yes = yes
	_ask_arrow.position = Vector2(8, 4 if yes else 19)

func _answer(yes: bool) -> void:
	if _stage != "confirm":
		return
	_ask_box.visible = false
	_sfx("menu_select" if yes else "menu_cancel")
	if not yes:
		_stage = "pick"
		_select(_index, false)
		return
	_stage = "lifting"
	_want = LIFT
	_list.visible = false
	_card.visible = false
	_talk.call("say", [LIFTING % str(_cities[_index]["name"])], true)
	_lift_left = LIFT_SECONDS

func _on_row_hovered(i: int) -> void:
	if _stage == "pick" and _first_row + i != _index:
		_select(_first_row + i)

func _on_row_pressed(i: int) -> void:
	if _stage == "pick":
		_select(_first_row + i, false)
		_open_confirm()

func _on_pin_hovered(place_id: String) -> void:
	var n := get_city_ids().find(place_id)
	if _stage == "pick" and n != _index:
		_select(n)

func _on_pin_input(event: InputEvent, place_id: String) -> void:
	if _stage == "pick" and event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_select(get_city_ids().find(place_id), false)
		_open_confirm()

func _sfx(cue: String) -> void:
	if _audio != null and is_instance_valid(_audio) and _audio.has_method("play_sfx"):
		_audio.call("play_sfx", "menu_select", cue, {})

func _land_goal() -> Vector2:
	if _cities.is_empty():
		return Vector2.ZERO
	var goal := CITY_AT - Vector2(_cities[_index]["at"] as Vector2i)
	return Vector2(clampf(goal.x, Kit.CANVAS.x - _land.size.x, 0.0), clampf(goal.y, Kit.CANVAS.y - _land.size.y, 0.0)).round()

func _process(delta: float) -> void:
	if _land == null:
		return
	_clock += delta
	var goal := _land_goal()
	_land.position = goal if _land.position.distance_to(goal) < 1.0 else _land.position.lerp(goal, minf(1.0, PAN_SPEED * delta))
	if _stage != "ask":
		_radius = move_toward(_radius, _want, delta * (48.0 if _stage == "lifting" else 40.0))
		_clear_mat.set_shader_parameter("radius", _radius)
	(_land.get_node("Ring") as Control).modulate.a = 1.0 if fposmod(_clock, 0.8) < 0.55 else 0.35
	if _lift_left > 0.0:
		_lift_left -= delta
		if _lift_left <= 0.0:
			home_chosen.emit(get_selected_id())

func _gui_input(event: InputEvent) -> void:
	if _stage == "ask" and event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_talk.call("press")
		accept_event()

func _unhandled_input(event: InputEvent) -> void:
	if _canvas == null or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	var step := 1 if ke.keycode in [KEY_DOWN, KEY_S] else (-1 if ke.keycode in [KEY_UP, KEY_W] else 0)
	match _stage:
		"ask":
			if not (Kit.is_yes(ke) or Kit.is_no(ke)):
				return
			_talk.call("press")
		"pick":
			if step != 0:
				_select(_index + step)
			elif Kit.is_yes(ke):
				_open_confirm()
			else:
				return
		"confirm":
			if step != 0:
				_set_yes(not _yes)
				_sfx("menu_move")
			elif Kit.is_yes(ke):
				_answer(_yes)
			elif Kit.is_no(ke):
				_answer(false)
			else:
				return
		_:
			return
	get_viewport().set_input_as_handled()
