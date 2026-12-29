class_name OpeningScreen
extends Node2D

## game/ui/opening_screen.gd — how a journey opens: the fog, the dark, the house that never faded, the first morning; then which of these is you, and how hard
## the journey is to be (Decision 170)
## Esc skips the talk. Nothing is saved here: `finished` carries the walker and the difficulty that were picked.

signal finished(sprite_index: int, difficulty: String)

const Kit := preload("res://ui/screen_kit.gd")
const DawnPictureRef := preload("res://ui/dawn_picture.gd")
const TalkBoxRef := preload("res://ui/talk_box.gd")
const HomeRoomRef := preload("res://home/home_room.gd")
const DifficultyListRef := preload("res://ui/difficulty_list.gd")
const PlayerSprites := preload("res://world/player_sprites.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const PAGES: Array[Dictionary] = [
	{"scene": "fog", "text": "Ten winters ago, a grey fog came up\nwherever people had stopped going."},
	{"scene": "dark", "text": "The roads looped. The lights went out.\nThe whole country went still."},
	{"scene": "home", "text": "But your house never faded.\nSomebody always walked it:"},
	{"scene": "home", "text": "first your family, and then you."},
	{"scene": "dawn", "text": "This is the first morning of\nthe tenth spring."},
	{"scene": "dawn", "text": "The fog is pulling back."},
]
const LOOK_PROMPT := "Which of these is you?\nYou can change your clothes at home."
const HARD_PROMPT := "How hard should the journey be?\nYou can change this at home, too."
const PORTRAITS: Array[String] = ["anim/trainer_front_071.png", "anim/trainer_front_072.png"]      # the ROM's own two heroes
const LOOK_AT: Array[Rect2] = [Rect2(32, 14, 80, 84), Rect2(128, 14, 80, 84)]
const FADE := 0.25

var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _no_rom := false
var _audio: Node = null
var _stage := "talk"               # "talk", then "look", then "hard"
var _scene := ""
var _index := 0
var _canvas: Control
var _picture: Control
var _room: Node2D = null
var _fade: ColorRect
var _talk: Control
var _skip: Control
var _look: Control
var _arrow: TextureRect
var _list: Control = null

func open(cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false, sprite_index: int = 0) -> void:
	name = "OpeningScreen"
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom
	_index = clampi(sprite_index, 0, 1)
	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	_canvas = Kit.canvas(ui)
	_picture = DawnPictureRef.new()
	_canvas.add_child(_picture)
	_picture.call("hide_walker")
	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.size = Kit.CANVAS
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_fade)
	_look = Control.new()
	_look.name = "Look"
	_look.size = Kit.CANVAS
	_look.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_look.visible = false
	_canvas.add_child(_look)
	_talk = TalkBoxRef.new()
	_canvas.add_child(_talk)
	_talk.call("open", _cache_dir, _no_rom)
	_skip = Control.new()
	_skip.name = "Skip"
	_canvas.add_child(_skip)
	var chip := Kit.word_window(_skip, "ESC  SKIP", Vector2(238, 2), Kit.Grow.LEFT_DOWN, 0.0, _cache_dir, _no_rom, "Chip")
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.gui_input.connect(func(ev: InputEvent):                # a click on it skips, as Esc does
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			chip.accept_event()
			open_look())
	_talk.connect("page_shown", _on_page)
	_talk.connect("done", open_look)
	var pages: Array[String] = []
	for p in PAGES:
		pages.append(str(p["text"]))
	_talk.call("say", pages)

func set_battle_audio(audio_node: Node) -> void:
	_audio = audio_node

func get_stage() -> String:
	return _stage

func get_scene_name() -> String:
	return _scene

func get_selected_index() -> int:
	return _index

func _on_page(i: int) -> void:
	if _stage == "talk" and i < PAGES.size():
		_show_scene(str(PAGES[i]["scene"]))

func _show_scene(scene: String) -> void:
	if scene == _scene:
		return
	var first := _scene.is_empty()
	_scene = scene
	if first or not is_inside_tree():
		_set_scene(scene)
		return
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, FADE)
	t.tween_callback(_set_scene.bind(scene))
	t.tween_property(_fade, "color:a", 0.0, FADE)

func _set_scene(scene: String) -> void:
	if scene != _scene:
		return                         # the talk has moved on while this one was fading in
	_picture.visible = scene != "home"
	if scene == "home":
		if _room == null:
			_room = HomeRoomRef.new()
			add_child(_room)
			_room.call("open", _cache_dir, _no_rom, _index)
			_room.call("set_walking", false)
	else:
		if _room != null:
			_room.queue_free()
			_room = null
		_picture.call("set_mood", scene)

func open_look() -> void:
	if _stage == "look":
		return
	_stage = "look"
	_skip.visible = false
	_show_scene("dawn")
	_look.visible = true
	for i in 2:
		var w := Kit.window(_look, LOOK_AT[i], _cache_dir, _no_rom, "Card_%d" % i)
		var tex: Texture2D = AssetDBRef.battle_ui_texture(PORTRAITS[i], _cache_dir, _no_rom)
		if tex != null:
			Kit.picture(w, tex, Vector2(8, 10), Vector2(64, 64), "Portrait")
		else:
			Kit.picture(w, PlayerSprites.resolve_texture(i, "S", "walk", "stand", _no_rom, _cache_dir), Vector2(24, 10), Vector2(32, 64), "Portrait")
		var b := Button.new()
		b.name = "Button"
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.size = LOOK_AT[i].size
		for k in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		b.mouse_entered.connect(_select.bind(i))
		b.pressed.connect(_choose.bind(i))
		w.add_child(b)
	_arrow = Kit.arrow(_look, _cache_dir, _no_rom)
	_talk.call("say", [LOOK_PROMPT], true)
	_select(_index)

func _select(i: int) -> void:
	var moved := i != _index
	_index = posmod(i, 2)
	for k in 2:
		(_look.get_node("Card_%d" % k) as Control).modulate = Color.WHITE if k == _index else Color(0.62, 0.62, 0.70)
	_arrow.position = LOOK_AT[_index].position + Vector2(-10, 34)
	if moved:
		_sfx("menu_move")

func _choose(i: int) -> void:
	_select(i)
	_sfx("menu_select")
	open_hard()

func open_hard(id: String = "standard") -> void:
	_stage = "hard"
	_look.visible = false
	_list = DifficultyListRef.new()
	_canvas.add_child(_list)
	_list.call("open", id, Kit.CANVAS.y - 48.0 - 2.0, _cache_dir, _no_rom)       # its note stands on the message box
	_list.call("set_battle_audio", _audio)
	_list.connect("chosen", func(picked: String): finished.emit(_index, picked))
	_list.connect("left", _back_to_look)
	_talk.call("say", [HARD_PROMPT], true)

func _back_to_look() -> void:
	_list.queue_free()
	_list = null
	_stage = "look"
	_look.visible = true
	_talk.call("say", [LOOK_PROMPT], true)
	_select(_index)

func _sfx(cue: String) -> void:
	if _audio != null and is_instance_valid(_audio) and _audio.has_method("play_sfx"):
		_audio.call("play_sfx", "menu_select", cue, {})

func _unhandled_input(event: InputEvent) -> void:
	if _canvas == null:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and _stage == "talk":
		_talk.call("press")
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if _stage == "talk":
		if Kit.is_yes(ke):
			_talk.call("press")
		elif Kit.is_no(ke):
			open_look()
		else:
			return
	elif _stage == "hard":
		get_viewport().set_input_as_handled()
		_list.call("take_key", ke)
		return
	elif ke.keycode in [KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D]:
		_select(1 - _index)
	elif Kit.is_yes(ke):
		get_viewport().set_input_as_handled()
		_choose(_index)
		return
	else:
		return
	get_viewport().set_input_as_handled()
