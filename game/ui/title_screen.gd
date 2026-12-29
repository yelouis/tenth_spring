class_name TitleScreen
extends Control

## game/ui/title_screen.gd — the first screen: the game's name over a living picture, then CONTINUE (or NEW JOURNEY) and QUIT (Decision 170)
## A saved journey can only be continued: nothing here ever starts a new one over it.

signal continue_chosen()
signal new_journey_chosen()
signal quit_chosen()

const Kit := preload("res://ui/screen_kit.gd")
const DawnPictureRef := preload("res://ui/dawn_picture.gd")
const StarterPick := preload("res://scenes/starter_pick_modal.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")
const WorldClock := preload("res://world/world_clock.gd")

const PROMPT := "PRESS ENTER"
const LOGO_AT := Vector2(14, 4)
const PARTY_AT := 112.0            # where the first of the team stands in the CONTINUE box

var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _no_rom := false
var _db: Object = null
var _audio: Node = null
var _stage := "title"              # "title", then "menu"
var _entries: Array[Dictionary] = []   # {"id", "rect", "button"}
var _index := 0
var _blink := 0.0
var _canvas: Control
var _picture: Control
var _prompt: TextureRect
var _menu: Control
var _arrow: TextureRect

func open_for_db(db: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> void:
	_db = db
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom
	if is_node_ready():
		_build()

func set_battle_audio(audio_node: Node) -> void:
	_audio = audio_node

func _ready() -> void:
	name = "TitleScreen"
	size = Vector2(960, 640)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()

func _build() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_canvas = Kit.canvas(self)
	_picture = DawnPictureRef.new()
	_canvas.add_child(_picture)
	var party := _party()
	var beside: Array = []                          # the first two of the team, or two of the three who wait for a first partner
	for i in 2:
		if party.is_empty():
			beside.append(Kit.small_dex(StarterPick.STARTER_DEXES[1 - i], _cache_dir, _no_rom))
		elif i < party.size():
			beside.append(Kit.small_mon(party[i] as Object, _cache_dir, _no_rom))
	_picture.call("set_walker", _sprite_index(), beside, _cache_dir, _no_rom)
	Kit.picture(_canvas, Kit.own_picture("title_logo.png"), LOGO_AT, Vector2.ZERO, "Logo")
	_prompt = Kit.words(_canvas, PROMPT, Rect2(0, 146, 240, 12), _cache_dir, _no_rom, "small", Kit.PAPER, Kit.NIGHT_SHADOW, HORIZONTAL_ALIGNMENT_CENTER, "Prompt")
	_menu = Control.new()
	_menu.name = "Menu"
	_menu.size = Kit.CANVAS
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_menu)
	_set_stage("title")

## A journey is under way once its home city has been chosen, or a place has been walked.
func has_journey() -> bool:
	if _db == null or not bool(_db.call("is_open")):
		return false
	return not (str(_db.call("get_db_meta", "starter_place", "")) + str(_db.call("get_db_meta", "last_place", ""))).strip_edges().is_empty()

func get_stage() -> String:
	return _stage

func get_entry_ids() -> Array[String]:
	var ids: Array[String] = []
	for e in _entries:
		ids.append(str(e["id"]))
	return ids

func get_selected_id() -> String:
	return str(_entries[_index]["id"]) if _index < _entries.size() else ""

func _party() -> Array:
	return _db.call("get_party") as Array if _db != null and bool(_db.call("is_open")) else []

func _sprite_index() -> int:
	return int(_db.call("get_player_sprite_index")) if _db != null and bool(_db.call("is_open")) else 0

func _set_stage(stage: String) -> void:
	_stage = stage
	_prompt.visible = stage == "title"
	_menu.visible = stage == "menu"
	if stage == "menu":
		_build_menu()

func _build_menu() -> void:
	for ch in _menu.get_children():
		_menu.remove_child(ch)
		ch.queue_free()
	_entries.clear()
	if has_journey():
		var more := _place_room().y            # a long name gets a line of its own, and the box grows up by it
		_add_entry("continue", Rect2(8, 82.0 - more, 224, 48.0 + more))
		_fill_continue(_menu.get_node("Entry_continue") as Control, more)
	else:
		_add_entry("new", Rect2(8, 106, 224, 24))
		Kit.words(_menu.get_node("Entry_new"), "NEW JOURNEY", Rect2(18, 7, 190, 16), _cache_dir, _no_rom)
	_add_entry("quit", Rect2(8, 132, 224, 24))
	Kit.words(_menu.get_node("Entry_quit"), "QUIT", Rect2(18, 7, 190, 16), _cache_dir, _no_rom)
	_arrow = Kit.arrow(_menu, _cache_dir, _no_rom)
	_select(0)

func _add_entry(id: String, rect: Rect2) -> void:
	var w := Kit.window(_menu, rect, _cache_dir, _no_rom, "Entry_" + id)
	var b := Button.new()
	b.name = "Button"
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.size = rect.size
	for k in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	w.add_child(b)
	var n := _entries.size()
	b.mouse_entered.connect(_select.bind(n))
	b.pressed.connect(_choose.bind(n))
	_entries.append({"id": id, "rect": rect, "button": b})

## How much room the place's name needs under CONTINUE when it is too long to stand beside the team; nothing when it isn't.
func _place_room() -> Vector2:
	if Kit.words_size(journey_place(), "normal", 0, _cache_dir, _no_rom).x <= PARTY_AT - 18.0:
		return Vector2.ZERO
	return Kit.words_size(journey_place(), "small", 206, _cache_dir, _no_rom)

## The journey so far: where, when, the team, and how much of the country is settled.
func _fill_continue(w: Control, more: float) -> void:
	Kit.words(w, "CONTINUE", Rect2(18, 5, 90, 16), _cache_dir, _no_rom, "normal", Kit.INK_BLUE)
	var clk := WorldClock.new()
	clk.load_from_db(_db)
	Kit.words(w, "Day %d  %s" % [clk.day_number(), clk.format_hhmm()], Rect2(76, 5, 140, 16), _cache_dir, _no_rom, "normal", Kit.INK, Kit.INK_SHADOW, HORIZONTAL_ALIGNMENT_RIGHT, "When")
	if more > 0.0:
		Kit.words(w, journey_place(), Rect2(Vector2(18, 19), Vector2(206, more)), _cache_dir, _no_rom, "small", Kit.INK, Kit.INK_SHADOW, HORIZONTAL_ALIGNMENT_LEFT, "Where")
	else:
		Kit.words(w, journey_place(), Rect2(18, 18, PARTY_AT - 18.0, 16), _cache_dir, _no_rom, "normal", Kit.INK, Kit.INK_SHADOW, HORIZONTAL_ALIGNMENT_LEFT, "Where")
	var done := 0
	for p in RevealEngine.load_places():
		var pid := str((p as Dictionary).get("id", ""))
		if Neighbourhoods.is_ready(pid) and NeighbourhoodProgress.city_complete(_db, pid):
			done += 1
	Kit.words(w, "Cities %d  Caught %d" % [done, int(_db.call("get_pokedex_caught_count"))], Rect2(18, 32.0 + more, 110, 12), _cache_dir, _no_rom, "small", Kit.INK, Kit.INK_SHADOW, HORIZONTAL_ALIGNMENT_LEFT, "Tally")
	var party := _party()
	for i in mini(6, party.size()):
		Kit.picture(w, Kit.small_mon(party[i] as Object, _cache_dir, _no_rom), Vector2(PARTY_AT + i * 17, 11.0 + more), Vector2(32, 32), "Party_%d" % i)

func journey_place() -> String:
	var pid := str(_db.call("get_db_meta", "last_place", "")).strip_edges()
	return "At home" if pid.is_empty() else Neighbourhoods.place_name(pid)

func _select(n: int) -> void:
	if _entries.is_empty():
		return
	var moved := n != _index
	_index = posmod(n, _entries.size())
	var r: Rect2 = _entries[_index]["rect"]
	_arrow.position = r.position + Vector2(8, 2 if str(_entries[_index]["id"]) == "continue" else 4)
	if moved:
		_sfx("menu_move")

func _choose(n: int) -> void:
	_select(n)
	_sfx("menu_select")
	match get_selected_id():
		"continue": continue_chosen.emit()
		"new": new_journey_chosen.emit()
		"quit": quit_chosen.emit()

func _sfx(cue: String) -> void:
	if _audio != null and is_instance_valid(_audio) and _audio.has_method("play_sfx"):
		_audio.call("play_sfx", "menu_select", cue, {})

func _process(delta: float) -> void:
	_blink += delta
	if _stage == "title":
		_prompt.visible = fposmod(_blink, 1.2) < 0.8

func _gui_input(event: InputEvent) -> void:
	if _stage == "title" and event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_sfx("menu_select")
		_set_stage("menu")
		accept_event()

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if _stage == "title":
		if Kit.is_yes(ke):
			_sfx("menu_select")
			_set_stage("menu")
			get_viewport().set_input_as_handled()
		return
	if ke.keycode in [KEY_DOWN, KEY_S]:
		_select(_index + 1)
	elif ke.keycode in [KEY_UP, KEY_W]:
		_select(_index - 1)
	elif Kit.is_yes(ke):
		get_viewport().set_input_as_handled()
		_choose(_index)
		return
	elif Kit.is_no(ke):
		_set_stage("title")
	else:
		return
	get_viewport().set_input_as_handled()
