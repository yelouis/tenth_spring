extends Control

# home_hub.gd — Home: the player's own room, and the menu that reaches everything in it (Item 20 / Decision 86 / Decision 170)
# Contract: docs/design_famous_places.md §3.1, docs/design_story_and_world.md §2.5
# The room is walked in (home_room.gd). X or Esc opens the menu; both ways end in the same handlers below.

const PlayerSprites := preload("res://world/player_sprites.gd")
const WorldClock := preload("res://world/world_clock.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const ExpeditionRecovery := preload("res://explore/expedition_recovery.gd")
const JourneyService := preload("res://home/journey_service.gd")
const HomeRoomRef := preload("res://home/home_room.gd")
const Kit := preload("res://ui/screen_kit.gd")
const YesNoRef := preload("res://ui/emerald_yes_no_prompt.gd")
const DifficultyListRef := preload("res://ui/difficulty_list.gd")

signal distort_requested()
signal character_changed(sprite_index: int)
signal difficulty_changed(difficulty_id: String)
signal party_rested(result: Dictionary)
signal anim_cue(cue_name: String, payload: Dictionary)
signal pc_box_requested()
signal journal_requested()
signal field_bag_requested()
signal garden_requested()

const EDGE := 2.0                          # from the edge of the screen to a window, and between two of them
const ROW := 13                            # eight rows and the help line fit one under the other
## action, button's name, what it says, what the help line says
const MENU: Array = [
	["travel", "DistortButton", "DISTORT", "Step through the ring to ground that holds."],
	["rest", "RestButton", "REST", "Sleep in your own bed. It heals the whole team."],
	["pc_box", "PCBoxButton", "PC BOX", "Your Pokémon wait in the old terminal."],
	["bag", "BagButton", "BAG", "Look through what you carry."],
	["journal", "JournalButton", "JOURNAL", "Your quests, and the ground you've settled."],
	["garden", "GardenButton", "GARDEN", "Plant berries, and pick them."],
	["look", "CharacterButton", "CLOTHES", "Change what you wear."],
	["difficulty", "DifficultyButton", "DIFFICULTY", "How hard the journey is."],
]
const REST_PROMPT := "Sleep in your own bed until the whole team feels better?"

@onready var ui_layer: CanvasLayer = $UI

var distort_button: Button; var rest_button: Button; var pc_box_button: Button; var bag_button: Button
var journal_button: Button; var garden_button: Button; var character_button: Button; var difficulty_button: Button

var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false
var _room: Node2D = null
var _player_walker: Object = null          # the overlays (box, bag, journal, garden) hold it still while they are open
var _canvas: Control = null
var _menu: Control = null
var _arrow: TextureRect = null
var _help: NinePatchRect = null            # these three are as large as their words
var _sign: NinePatchRect = null
var _hint: NinePatchRect = null            # "X  MENU", shown while the room is walked; a click on it opens the menu too
var _difficulty_list: Control = null       # stands in the menu's place while it is open
var _focus_index: int = 0; var _focus_buttons: Array[Button] = []
var _dialogue_box: Control = null; var _rest_prompt: Control = null; var _audio: Node = null; var _last_rest_message: String = ""

func _ready() -> void:
	position = Vector2.ZERO
	_sync_to_viewport()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_to_viewport):
		vp.size_changed.connect(_sync_to_viewport)
	_rebuild()

func _sync_to_viewport() -> void:
	var vp_size := get_viewport_rect().size
	if vp_size.x > 0.0 and vp_size.y > 0.0 and not (get_parent() is Control):
		anchor_left = 0.0; anchor_top = 0.0; anchor_right = 0.0; anchor_bottom = 0.0
		position = Vector2.ZERO
		size = vp_size

func _rebuild() -> void:
	if _room != null and is_instance_valid(_room):
		remove_child(_room); _room.queue_free()
	_room = HomeRoomRef.new()
	add_child(_room)
	_room.call("open", _cache_dir, _no_rom, _sprite_index())
	_room.connect("spot_used", _on_spot_used)
	_room.connect("menu_asked", open_menu)
	_player_walker = _room.call("get_walker")
	if _canvas != null and is_instance_valid(_canvas):
		ui_layer.remove_child(_canvas); _canvas.queue_free()
	_canvas = Kit.canvas(ui_layer, "HomeCanvas")
	_build_menu()
	close_menu()

func _build_menu() -> void:
	_menu = Control.new()
	_menu.name = "Menu"
	_menu.size = Kit.CANVAS
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_menu)
	var labels: Array = MENU.map(func(r: Array) -> String: return str(r[2]))
	var wide := Kit.list_width(labels, "", _cache_dir, _no_rom)
	var win := Kit.window(_menu, Rect2(Kit.CANVAS.x - EDGE - wide, EDGE, wide, 16 + MENU.size() * ROW), _cache_dir, _no_rom, "Board")
	win.mouse_filter = Control.MOUSE_FILTER_STOP      # a click on a window's edge is not a click beside the menu
	_sign = Kit.word_window(_menu, "", Vector2(EDGE, EDGE), Kit.Grow.RIGHT_DOWN, win.position.x - EDGE * 2.0, _cache_dir, _no_rom, "Sign")
	_sign.mouse_filter = Control.MOUSE_FILTER_STOP
	_focus_buttons.clear()
	for i in MENU.size():
		var row: Array = MENU[i]
		var b := Button.new()
		b.name = str(row[1])
		b.text = str(row[2])
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(4, 8 + i * ROW)
		for k in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, Color(0, 0, 0, 0))        # the letters are the games', drawn below
		b.add_theme_font_size_override("font_size", 6)
		Kit.words(b, str(row[2]), Rect2(Kit.ARROW_ROOM - 4.0, 2, wide - Kit.ARROW_ROOM, 16), _cache_dir, _no_rom)
		b.mouse_entered.connect(_on_hub_button_hovered.bind(b))
		b.pressed.connect(_act.bind(str(row[0])))
		win.add_child(b)
		b.size = Vector2(wide - 8.0, ROW)         # only once it is in the tree: before that a button is never smaller than the default letters, and takes its neighbour's clicks
		_focus_buttons.append(b)
	distort_button = _focus_buttons[0]; rest_button = _focus_buttons[1]; pc_box_button = _focus_buttons[2]; bag_button = _focus_buttons[3]
	journal_button = _focus_buttons[4]; garden_button = _focus_buttons[5]; character_button = _focus_buttons[6]; difficulty_button = _focus_buttons[7]
	_arrow = Kit.arrow(win, _cache_dir, _no_rom)
	_help = Kit.word_window(_menu, "", Vector2(EDGE, Kit.CANVAS.y - EDGE), Kit.Grow.RIGHT_UP, Kit.CANVAS.x - EDGE * 2.0, _cache_dir, _no_rom, "HelpBar", Vector2(Kit.CANVAS.x - EDGE * 2.0, 0))
	_help.mouse_filter = Control.MOUSE_FILTER_STOP
	_focus_index = 0
	_hint = Kit.word_window(_canvas, "X  MENU", Kit.CANVAS - Vector2(EDGE, EDGE), Kit.Grow.LEFT_UP, 0.0, _cache_dir, _no_rom, "Hint")
	_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	_hint.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_hint.accept_event()
			open_menu())

func get_room() -> Node2D: return _room
func is_menu_open() -> bool: return _menu != null and _menu.visible
func get_focus_index() -> int: return _focus_index
func get_focused_button() -> Button: return _focus_buttons[_focus_index] if (_focus_index >= 0 and _focus_index < _focus_buttons.size()) else null
func get_last_rest_message() -> String: return _last_rest_message
func get_help_text() -> String: return Kit.window_words(_help)
func get_sign_text() -> String: return Kit.window_words(_sign)

func open_menu() -> void:
	_menu.visible = true
	Kit.set_window_words(_sign, _sign_words())
	_refresh_focus_visuals()
	_sync_modal_input_lock()

func close_menu() -> void:
	_drop_difficulty_list()
	_menu.visible = false
	_sync_modal_input_lock()

## The walker takes the keys only while nothing else does.
func _sync_modal_input_lock() -> void:
	var free := not is_menu_open() and not _is_talking()
	if _hint != null and is_instance_valid(_hint):
		_hint.visible = free
	if _room != null and is_instance_valid(_room):
		_room.call("set_walking", free)

func set_overlays_visible(shown: bool) -> void:
	if _canvas != null: _canvas.visible = shown

func _is_talking() -> bool:
	return (_dialogue_box != null and is_instance_valid(_dialogue_box) and bool(_dialogue_box.call("is_open"))) \
		or (_rest_prompt != null and is_instance_valid(_rest_prompt) and bool(_rest_prompt.call("is_open")))

## "HOME" and the city it lies near, then the day and the hour; the clock stands still here.
func _sign_words() -> String:
	var db_inst = _get_db()
	if db_inst == null or not db_inst.is_open():
		return "HOME"
	var clk := WorldClock.new()
	clk.load_from_db(db_inst)
	var near := _resolve_place_name(JourneyService.home_of(db_inst))
	return "HOME%s\nDay %d  %s" % ["" if near.is_empty() else ", near " + near, clk.day_number(), clk.format_hhmm()]

func _refresh_focus_visuals() -> void:
	var cur := get_focused_button()
	if cur == null or _arrow == null:
		return
	_arrow.position = cur.position + Vector2(4, -1)
	Kit.set_window_words(_help, _help_words(_focus_index))

func _help_words(i: int) -> String:
	var line := str(MENU[i][3])
	return "%s Now: %s." % [line, DifficultyListRef.title_of(get_selected_difficulty())] if str(MENU[i][0]) == "difficulty" else line

func _on_hub_button_hovered(btn: Button) -> void:
	var idx := _focus_buttons.find(btn)
	if idx >= 0 and idx != _focus_index and is_menu_open():
		_focus_index = idx; _refresh_focus_visuals(); _play_ui_sfx("menu_select", "menu_move", {"index": _focus_index})

func _unhandled_input(event: InputEvent) -> void:
	if visible and not _screenshot_mode and not _is_talking() and is_menu_open() and event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_play_ui_sfx("menu_select", "menu_cancel", {})             # a click beside the menu closes it, like X
		close_menu()
		get_viewport().set_input_as_handled()
		return
	if not visible or _screenshot_mode or _is_talking() or not (event is InputEventKey): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo: return
	if not is_menu_open():
		_walk_shortcut(ke)
		return
	if _difficulty_list != null:
		if bool(_difficulty_list.call("take_key", ke)): get_viewport().set_input_as_handled()
		return
	match ke.keycode:
		KEY_DOWN, KEY_S, KEY_UP, KEY_W:
			_focus_index = posmod(_focus_index + (1 if ke.keycode in [KEY_DOWN, KEY_S] else -1), _focus_buttons.size()); _refresh_focus_visuals()
			_play_ui_sfx("menu_select", "menu_move", {"index": _focus_index})
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			get_viewport().set_input_as_handled()
			get_focused_button().pressed.emit()
			return
		KEY_ESCAPE, KEY_X, KEY_BACKSPACE:
			_play_ui_sfx("menu_select", "menu_cancel", {})
			close_menu()
		_: return
	get_viewport().set_input_as_handled()

## The same letters as out in the cities: J the journal, B the bag, P the boxes.
func _walk_shortcut(ke: InputEventKey) -> void:
	if ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed or _player_walker == null or not bool(_player_walker.get("input_enabled")): return
	var act := str({KEY_J: "journal", KEY_B: "bag", KEY_P: "pc_box"}.get(ke.keycode, ""))
	if act.is_empty(): return
	get_viewport().set_input_as_handled()
	_act(act)

## What a thing in the room does when it is faced, or its row in the menu.
func _on_spot_used(action: String) -> void:
	if action == "rest":
		ask_to_rest()
	else:
		_act(action)

func _act(action: String) -> void:
	match action:
		"travel": _on_distort_pressed()
		"rest": rest_party(true)
		"pc_box": _on_pc_box_pressed()
		"bag": _on_bag_pressed()
		"journal": _on_journal_pressed()
		"garden": _on_garden_pressed()
		"look": _on_character_pressed()
		"difficulty": ask_difficulty()

func ask_to_rest() -> void:
	if _rest_prompt == null or not is_instance_valid(_rest_prompt):
		_rest_prompt = YesNoRef.new(); _rest_prompt.name = "RestPrompt"; ui_layer.add_child(_rest_prompt)
		_rest_prompt.call("set_battle_audio", _audio)
		_rest_prompt.connect("decided", func(yes: bool):
			if yes: rest_party(true)
			_sync_modal_input_lock.call_deferred())
	_rest_prompt.call("set_battle_ui_cache", _cache_dir, _no_rom)
	_rest_prompt.call("open_prompt", REST_PROMPT, true)
	_sync_modal_input_lock()

func get_selected_difficulty() -> String:
	var db_inst = _get_db()
	if db_inst == null or not db_inst.is_open():
		return "standard"
	return str(DifficultyListRef.CHOICES[DifficultyListRef.index_of(str((db_inst.get_battle_settings() as Dictionary).get("difficulty", "standard")))][0])

func set_difficulty(id: String) -> String:
	var clean := str(DifficultyListRef.CHOICES[DifficultyListRef.index_of(id)][0])
	var db_inst = _get_db()
	if db_inst != null and db_inst.is_open():
		db_inst.save_battle_settings({"difficulty": clean})
	difficulty_changed.emit(clean)
	return clean

func ask_difficulty() -> void:
	_play_ui_sfx("menu_select", "menu_select", {"action": "difficulty"})
	open_menu()
	_menu.get_node("Board").set("visible", false)
	_help.visible = false
	_difficulty_list = DifficultyListRef.new()
	_menu.add_child(_difficulty_list)
	_difficulty_list.call("open", get_selected_difficulty(), Kit.CANVAS.y - EDGE, _cache_dir, _no_rom)
	_difficulty_list.call("set_battle_audio", _audio)
	_difficulty_list.connect("chosen", func(id: String):
		set_difficulty(id)
		_drop_difficulty_list())
	_difficulty_list.connect("left", _drop_difficulty_list)

func get_difficulty_list() -> Control: return _difficulty_list

func _drop_difficulty_list() -> void:
	if _difficulty_list == null:
		return
	_difficulty_list.queue_free()
	_difficulty_list = null
	_menu.get_node("Board").set("visible", true)
	_help.visible = true
	_refresh_focus_visuals()

func _sprite_index() -> int:
	var db_inst = _get_db()
	return int(db_inst.get_player_sprite_index()) if db_inst != null and db_inst.is_open() else 0

func toggle_character_sprite() -> int:
	var db_inst = _get_db()
	var next_idx := 1 - clampi(_sprite_index(), 0, 1)
	if db_inst != null and db_inst.is_open():
		db_inst.set_player_sprite_index(next_idx)
	_room.call("set_sprite_index", next_idx)
	character_changed.emit(next_idx)
	return next_idx

func preview_character(sprite_index: int) -> void:
	_room.call("set_sprite_index", sprite_index)

func _on_character_pressed() -> void:
	_play_ui_sfx("menu_select", "menu_select", {"action": "character"})
	toggle_character_sprite()

func set_battle_ui_cache(cache_dir: String, no_rom: bool = false) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom
	if is_node_ready(): _rebuild()
	if _dialogue_box != null and is_instance_valid(_dialogue_box): _dialogue_box.call("set_battle_ui_cache", _cache_dir, _no_rom)

func set_battle_audio(audio_node: Node) -> void: _audio = audio_node

func get_dialogue_box() -> Control:
	if _dialogue_box == null or not is_instance_valid(_dialogue_box):
		_dialogue_box = (load("res://scenes/dialogue_box.tscn") as PackedScene).instantiate() as Control
		_dialogue_box.name = "DialogueBox"
		ui_layer.add_child(_dialogue_box)
		_dialogue_box.call("set_battle_ui_cache", _cache_dir, _no_rom)
		_dialogue_box.connect("closed", _sync_modal_input_lock, CONNECT_DEFERRED)
	return _dialogue_box

func _play_ui_sfx(sfx_key: String, cue_name: String, payload: Dictionary = {}) -> void:
	anim_cue.emit(cue_name, payload)
	if _audio != null and is_instance_valid(_audio) and _audio.has_method("play_sfx"):
		_audio.call("play_sfx", sfx_key, cue_name, payload)

func open_dialogue(lines: Array, speaker: String = "") -> Control:
	var dlg := get_dialogue_box()
	dlg.call("open_lines", lines, speaker)
	_sync_modal_input_lock()
	return dlg

## Home Safehouse full rest — heals HP, PP, status, stamina and resets trip streak.
func rest_party(show_notice: bool = true) -> Dictionary:
	var res := ExpeditionRecovery.rest_at_home(_get_db(), _cache_dir)
	var msg := str(res.get("message", "")); _last_rest_message = msg
	if bool(res.get("ok", false)) and int(res.get("healed_count", 0)) > 0:
		_play_ui_sfx("use_item", "rest_heal", {"healed_count": int(res["healed_count"])})
	else:
		_play_ui_sfx("menu_select", "menu_select", {"action": "rest_empty"})
	if show_notice and not msg.is_empty():
		open_dialogue([msg])
	party_rested.emit(res); return res

static func _resolve_place_name(place_id: String) -> String:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		return ""
	for p_v in RevealEngine.load_places():
		if p_v is Dictionary and str((p_v as Dictionary).get("id", "")) == pid:
			var nm := str((p_v as Dictionary).get("name", "")).strip_edges()
			if not nm.is_empty():
				return nm
	return pid

func _on_distort_pressed() -> void:
	distort_requested.emit()
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_town_map"):
		main_node.open_town_map()
	elif get_tree() != null and get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://scenes/town_map.tscn")

func _opts() -> Dictionary:
	return {"cache_dir": _cache_dir, "no_rom": _no_rom}

func _on_pc_box_pressed() -> void:
	pc_box_requested.emit()
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_pc_box_overlay"):
		main_node.open_pc_box_overlay(self, true, _opts())

func _on_journal_pressed() -> void:
	journal_requested.emit()
	var pid := JourneyService.home_of(_get_db())
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_journal_overlay"):
		main_node.open_journal_overlay(self, pid, _opts())
	else:
		(load("res://ui/journal_screen.gd") as GDScript).call("open_overlay", self, _get_db(), pid, self, _opts())

func _on_bag_pressed() -> void:
	field_bag_requested.emit()
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_field_bag_overlay"):
		main_node.open_field_bag_overlay(self, _opts())
	else:
		(load("res://ui/field_bag_screen.gd") as GDScript).call("open_overlay", self, _get_db(), self, _opts())

func _on_garden_pressed() -> void:
	garden_requested.emit()
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_garden_overlay"):
		main_node.open_garden_overlay(self, _opts())
	else:
		(load("res://ui/garden_screen.gd") as GDScript).call("open_overlay", self, _get_db(), self, _opts())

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
	open_menu()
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
