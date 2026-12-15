extends Control

# home_hub.gd — Safehouse Home Hub Scene Controller (Item 20 / Decision 86 Item 95)
# Contract: docs/design_famous_places.md §3.1, docs/agent_execution_guide.md §4

const PlayerSprites := preload("res://world/player_sprites.gd")
const WorldClock := preload("res://world/world_clock.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const DialogueBoxRef := preload("res://scenes/dialogue_box.gd")
const ExpeditionRecovery := preload("res://explore/expedition_recovery.gd")

const BORDER_SELECT := Color8(255, 115, 49, 255); const BORDER_IDLE := Color8(74, 74, 98, 255)
const FILL_SELECT := Color8(255, 250, 218, 255); const FILL_IDLE := Color8(242, 240, 224, 255); const FILL_DISABLED := Color8(186, 186, 178, 220)
const INK_DARK := Color8(56, 56, 62, 255); const INK_DISABLED := Color8(120, 120, 128, 255)

signal distort_requested()
signal character_changed(sprite_index: int)
signal starter_chosen(place_id: String)
signal party_rested(result: Dictionary)
signal anim_cue(cue_name: String, payload: Dictionary)
signal pc_box_requested()
signal journal_requested()
signal field_bag_requested()
signal garden_requested()

@onready var room_art: Control = $RoomArt
@onready var hub_panel: PanelContainer = $UI/Panel
@onready var distort_button: Button = $UI/Panel/VBox/DistortButton
@onready var character_button: Button = $UI/Panel/VBox/CharacterButton
@onready var rest_button: Button = $UI/Panel/VBox/RestButton
@onready var pc_box_button: Button = $UI/Panel/VBox/PCBoxButton
@onready var journal_button: Button = $UI/Panel/VBox/JournalButton
@onready var bag_button: Button = $UI/Panel/VBox/BagButton
@onready var garden_button: Button = $UI/Panel/VBox/GardenButton
@onready var status_label: Label = $UI/Panel/VBox/StatusLabel
@onready var starter_pick_panel: PanelContainer = $UI/StarterPickPanel
@onready var starter_cities_vbox: VBoxContainer = $UI/StarterPickPanel/Margin/VBox/CitiesVBox

var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false; var _using_emerald_style: bool = false
var _focus_index: int = 0; var _focus_buttons: Array[Button] = []
var _dialogue_box: Control = null; var _audio: Node = null; var _last_rest_message: String = ""

func _ready() -> void:
	_sync_to_viewport()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_to_viewport):
		vp.size_changed.connect(_sync_to_viewport)
	for btn in [distort_button, character_button, rest_button, pc_box_button, journal_button, bag_button, garden_button]:
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE
			btn.mouse_entered.connect(_on_hub_button_hovered.bind(btn))
	if distort_button != null:
		distort_button.pressed.connect(_on_distort_pressed)
	if character_button != null:
		character_button.pressed.connect(_on_character_pressed)
	# Home Safehouse full rest (ExpeditionRecovery; Decision 118).
	if rest_button != null:
		rest_button.disabled = false
		rest_button.tooltip_text = "Heal your party to full HP, PP, and stamina."
		rest_button.pressed.connect(_on_rest_pressed)
	if pc_box_button != null:
		pc_box_button.disabled = false
		pc_box_button.tooltip_text = ""
		pc_box_button.pressed.connect(_on_pc_box_pressed)
	if journal_button != null:
		journal_button.disabled = false
		journal_button.tooltip_text = ""
		journal_button.pressed.connect(_on_journal_pressed)
	if bag_button != null:
		bag_button.disabled = false
		bag_button.tooltip_text = ""
		bag_button.pressed.connect(_on_bag_pressed)
	if garden_button != null:
		garden_button.disabled = false
		garden_button.tooltip_text = ""
		garden_button.pressed.connect(_on_garden_pressed)

	_apply_emerald_chrome()
	_refresh_character_button()
	_refresh_starter_pick_state()
	_update_hub_status()
	_release_stale_focus()

func _sync_to_viewport() -> void:
	var vp_size := get_viewport_rect().size
	if vp_size.x > 0.0 and vp_size.y > 0.0:
		if not (get_parent() is Control):
			anchor_left = 0.0
			anchor_top = 0.0
			anchor_right = 0.0
			anchor_bottom = 0.0
			position = Vector2.ZERO
			size = vp_size
		if room_art != null:
			room_art.queue_redraw()

static func get_ready_starter_cities() -> Array[Dictionary]:
	var ready: Array[Dictionary] = []
	for p_v in RevealEngine.load_places():
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v
		if str(p.get("kind", "")) != "city":
			continue
		var pid: String = str(p.get("id", "")).strip_edges()
		if pid.is_empty() or not Neighbourhoods.is_ready(pid):
			continue
		var pname: String = str(p.get("name", pid)).strip_edges()
		ready.append({"id": pid, "name": pname})
	return ready

func _needs_starter_pick() -> bool:
	var db_inst = _get_db()
	if db_inst == null or not db_inst.is_open():
		return false
	return str(db_inst.get_db_meta("starter_place", "")).strip_edges().is_empty()

func _refresh_starter_pick_state() -> void:
	var need_pick := _needs_starter_pick()
	if starter_pick_panel != null:
		starter_pick_panel.visible = need_pick
	if hub_panel != null:
		hub_panel.visible = not need_pick
	if distort_button != null:
		distort_button.disabled = need_pick
	if rest_button != null:
		rest_button.disabled = need_pick
	if pc_box_button != null:
		pc_box_button.disabled = need_pick
		pc_box_button.tooltip_text = ""
	if journal_button != null:
		journal_button.disabled = need_pick
		journal_button.tooltip_text = ""
	if bag_button != null:
		bag_button.disabled = need_pick
		bag_button.tooltip_text = ""
	if garden_button != null:
		garden_button.disabled = need_pick
		garden_button.tooltip_text = ""
	if need_pick and starter_cities_vbox != null:
		for ch in starter_cities_vbox.get_children():
			starter_cities_vbox.remove_child(ch)
			ch.queue_free()
		for c_dict in get_ready_starter_cities():
			var pid: String = str(c_dict.get("id", ""))
			var pname: String = str(c_dict.get("name", pid))
			var btn := Button.new()
			btn.name = "StarterCity_" + pid.replace(":", "_")
			btn.text = pname
			btn.focus_mode = Control.FOCUS_NONE
			btn.custom_minimum_size = Vector2(0, 38)
			btn.add_theme_font_size_override("font_size", 14)
			btn.pressed.connect(choose_starter_city.bind(pid))
			starter_cities_vbox.add_child(btn)
	_rebuild_focus_buttons()

func choose_starter_city(place_id: String) -> bool:
	var db_inst = _get_db()
	if db_inst == null or not db_inst.is_open():
		return false
	# One choice per save (Decision 86 / design_famous_places.md §3.1)
	if not str(db_inst.get_db_meta("starter_place", "")).strip_edges().is_empty():
		return false
	if not Neighbourhoods.is_ready(place_id):
		return false
	if not db_inst.set_db_meta("starter_place", place_id):
		return false
	RevealEngine.apply(db_inst)
	_refresh_starter_pick_state()
	_update_hub_status()
	starter_chosen.emit(place_id)
	return true

func _refresh_character_button() -> void:
	if character_button == null:
		return
	var db_inst = _get_db()
	var idx := 0
	if db_inst != null and db_inst.is_open() and db_inst.has_method("get_player_sprite_index"):
		idx = int(db_inst.get_player_sprite_index())
	character_button.text = "Character: %s" % PlayerSprites.display_name_for_index(idx)

func preview_character(sprite_index: int) -> void:
	if character_button == null:
		return
	character_button.text = "Character: %s" % PlayerSprites.display_name_for_index(sprite_index)

func toggle_character_sprite() -> int:
	var db_inst = _get_db()
	var cur := 0
	if db_inst != null and db_inst.is_open() and db_inst.has_method("get_player_sprite_index"):
		cur = int(db_inst.get_player_sprite_index())
	var next_idx := 1 - clampi(cur, 0, 1)
	if db_inst != null and db_inst.is_open() and db_inst.has_method("set_player_sprite_index"):
		db_inst.set_player_sprite_index(next_idx)
	_refresh_character_button()
	character_changed.emit(next_idx)
	return next_idx

func _on_character_pressed() -> void:
	_play_ui_sfx("menu_select", "menu_select", {"action": "character"})
	toggle_character_sprite()

func set_battle_ui_cache(cache_dir: String, no_rom: bool = false) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom; _apply_emerald_chrome()
	if _dialogue_box != null and is_instance_valid(_dialogue_box) and _dialogue_box.has_method("set_battle_ui_cache"):
		_dialogue_box.call("set_battle_ui_cache", _cache_dir, _no_rom)

func set_battle_audio(audio_node: Node) -> void: _audio = audio_node
func is_using_emerald_style() -> bool: return _using_emerald_style
func get_focus_index() -> int: return _focus_index
func get_focused_button() -> Button: return _focus_buttons[_focus_index] if (_focus_index >= 0 and _focus_index < _focus_buttons.size()) else null
func get_last_rest_message() -> String: return _last_rest_message

func get_dialogue_box() -> Control:
	if _dialogue_box == null or not is_instance_valid(_dialogue_box):
		var dlg_scene := load("res://scenes/dialogue_box.tscn") as PackedScene
		if dlg_scene == null: return null
		_dialogue_box = dlg_scene.instantiate() as Control; _dialogue_box.name = "DialogueBox"
		var ui_layer := get_node_or_null("UI"); (ui_layer if ui_layer != null else self).add_child(_dialogue_box)
		if _dialogue_box.has_method("set_battle_ui_cache"): _dialogue_box.call("set_battle_ui_cache", _cache_dir, _no_rom)
	return _dialogue_box

func _play_ui_sfx(sfx_key: String, cue_name: String, payload: Dictionary = {}) -> void:
	anim_cue.emit(cue_name, payload)
	if _audio != null and is_instance_valid(_audio) and _audio.has_method("play_sfx"):
		_audio.call("play_sfx", sfx_key, cue_name, payload)

static func _make_btn_style(fill: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.bg_color = fill; sb.border_color = border
	for k in ["border_width_left", "border_width_top", "border_width_right", "border_width_bottom"]: sb.set(k, bw)
	for k in ["corner_radius_top_left", "corner_radius_top_right", "corner_radius_bottom_left", "corner_radius_bottom_right"]: sb.set(k, 4)
	sb.content_margin_left = 10.0; sb.content_margin_right = 10.0; sb.content_margin_top = 4.0; sb.content_margin_bottom = 4.0
	return sb

func _apply_emerald_chrome() -> void:
	var frame_sb: StyleBoxTexture = null if _no_rom else DialogueBoxRef._get_scaled_frame_style(_cache_dir, 2)
	_using_emerald_style = (frame_sb != null)
	if hub_panel != null and frame_sb != null:
		var psb := frame_sb.duplicate() as StyleBoxTexture
		psb.content_margin_left = 18.0; psb.content_margin_right = 18.0; psb.content_margin_top = 16.0; psb.content_margin_bottom = 16.0
		hub_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; hub_panel.add_theme_stylebox_override("panel", psb)
		var tl := hub_panel.get_node_or_null("VBox/TitleLabel") as Label
		if tl != null: tl.add_theme_color_override("font_color", Color8(56, 68, 118, 255))
		if status_label != null: status_label.add_theme_color_override("font_color", Color8(72, 72, 82, 255))
	_refresh_focus_visuals()

func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null: owner.release_focus()

func _rebuild_focus_buttons() -> void:
	_focus_buttons.clear()
	if hub_panel != null and hub_panel.visible:
		for btn in [distort_button, character_button, rest_button, pc_box_button, journal_button, bag_button, garden_button]:
			if btn != null and btn.visible and not btn.disabled: _focus_buttons.append(btn)
	elif starter_pick_panel != null and starter_pick_panel.visible and starter_cities_vbox != null:
		for ch in starter_cities_vbox.get_children():
			if ch is Button and not (ch as Button).disabled: _focus_buttons.append(ch as Button)
	_focus_index = 0 if not _focus_buttons.is_empty() else -1; _refresh_focus_visuals()

func _refresh_focus_visuals() -> void:
	var cur := get_focused_button()
	for btn in [distort_button, character_button, rest_button, pc_box_button, journal_button, bag_button, garden_button]:
		if btn == null: continue
		if btn.disabled:
			btn.add_theme_stylebox_override("disabled", _make_btn_style(FILL_DISABLED, BORDER_IDLE, 1))
			btn.add_theme_color_override("font_disabled_color", INK_DISABLED); continue
		var sel: bool = (btn == cur)
		var sb := _make_btn_style(FILL_SELECT if sel else FILL_IDLE, BORDER_SELECT if sel else BORDER_IDLE, 3 if sel else 2)
		for sk in ["normal", "hover", "pressed"]: btn.add_theme_stylebox_override(sk, sb)
		for ck in ["font_color", "font_hover_color", "font_pressed_color"]: btn.add_theme_color_override(ck, INK_DARK)

func _on_hub_button_hovered(btn: Button) -> void:
	var idx := _focus_buttons.find(btn) if (btn != null and not btn.disabled) else -1
	if idx >= 0 and idx != _focus_index:
		_focus_index = idx; _refresh_focus_visuals(); _play_ui_sfx("menu_select", "menu_move", {"index": _focus_index})

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _screenshot_mode or _focus_buttons.is_empty() or not (event is InputEventKey): return
	if _dialogue_box != null and is_instance_valid(_dialogue_box) and bool(_dialogue_box.call("is_open")): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo: return
	match ke.keycode:
		KEY_DOWN, KEY_S:
			_focus_index = posmod(_focus_index + 1, _focus_buttons.size()); _refresh_focus_visuals()
			_play_ui_sfx("menu_select", "menu_move", {"index": _focus_index}); get_viewport().set_input_as_handled()
		KEY_UP, KEY_W:
			_focus_index = posmod(_focus_index - 1, _focus_buttons.size()); _refresh_focus_visuals()
			_play_ui_sfx("menu_select", "menu_move", {"index": _focus_index}); get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			var b := get_focused_button()
			if b != null and not b.disabled: b.pressed.emit()
			get_viewport().set_input_as_handled()

func open_dialogue(lines: Array, speaker: String = "") -> Control:
	var dlg := get_dialogue_box()
	if dlg != null and dlg.has_method("open_lines"):
		dlg.call("open_lines", lines, speaker)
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
	_update_hub_status(); party_rested.emit(res); return res

func _on_rest_pressed() -> void:
	if not _needs_starter_pick(): rest_party(true)

func _update_hub_status() -> void:
	if status_label == null:
		return
	var db_inst = _get_db()
	if db_inst != null and db_inst.is_open():
		var clk := WorldClock.new()
		clk.load_from_db(db_inst)
		clk.set_running(false)
		var clock_str := "Clock paused (%s %s)" % [clk.format_hhmm(), clk.time_band()]
		var starter_pid := str(db_inst.get_db_meta("starter_place", "")).strip_edges()
		if starter_pid.is_empty():
			var dists = db_inst.get_all_distort_entries()
			for d in dists:
				if d.get("reason", "") == "starter":
					starter_pid = str(d.get("place_id", "")).strip_edges()
					break
		if not starter_pid.is_empty():
			var starter_name := _resolve_place_name(starter_pid)
			status_label.text = "Safehouse Active • %s • Starter City: %s" % [clock_str, starter_name]
		else:
			status_label.text = "Safehouse Active • %s • Starter City pending" % clock_str
	else:
		status_label.text = "Safehouse Active"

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
	if _needs_starter_pick():
		return
	distort_requested.emit()
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_town_map"):
		main_node.open_town_map()
	elif get_tree() != null and get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://scenes/town_map.tscn")

func _on_pc_box_pressed() -> void:
	if _needs_starter_pick():
		return
	pc_box_requested.emit()
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_pc_box_overlay"):
		main_node.open_pc_box_overlay(self, true, {"cache_dir": _cache_dir, "no_rom": _no_rom})

func _resolve_starter_place_id() -> String:
	var db_inst = _get_db()
	if db_inst == null or not db_inst.is_open():
		return ""
	var starter_pid := str(db_inst.get_db_meta("starter_place", "")).strip_edges()
	if starter_pid.is_empty():
		for d in db_inst.get_all_distort_entries():
			if d is Dictionary and str((d as Dictionary).get("reason", "")) == "starter":
				starter_pid = str((d as Dictionary).get("place_id", "")).strip_edges()
				break
	return starter_pid

func _on_journal_pressed() -> void:
	if _needs_starter_pick():
		return
	journal_requested.emit()
	var pid := _resolve_starter_place_id()
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_journal_overlay"):
		main_node.open_journal_overlay(self, pid, {"cache_dir": _cache_dir, "no_rom": _no_rom})
	elif ResourceLoader.exists("res://ui/journal_screen.gd"):
		var j_scr := load("res://ui/journal_screen.gd") as GDScript
		if j_scr != null:
			j_scr.call("open_overlay", self, _get_db(), pid, self, {"cache_dir": _cache_dir, "no_rom": _no_rom})

func _on_bag_pressed() -> void:
	if _needs_starter_pick():
		return
	field_bag_requested.emit()
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_field_bag_overlay"):
		main_node.open_field_bag_overlay(self, {"cache_dir": _cache_dir, "no_rom": _no_rom})
	elif ResourceLoader.exists("res://ui/field_bag_screen.gd"):
		var b_scr := load("res://ui/field_bag_screen.gd") as GDScript
		if b_scr != null:
			b_scr.call("open_overlay", self, _get_db(), self, {"cache_dir": _cache_dir, "no_rom": _no_rom})

func _on_garden_pressed() -> void:
	if _needs_starter_pick():
		return
	garden_requested.emit()
	var main_node = get_parent()
	if main_node != null and main_node.has_method("open_garden_overlay"):
		main_node.open_garden_overlay(self, {"cache_dir": _cache_dir, "no_rom": _no_rom})
	elif ResourceLoader.exists("res://ui/garden_screen.gd"):
		var g_scr := load("res://ui/garden_screen.gd") as GDScript
		if g_scr != null:
			g_scr.call("open_overlay", self, _get_db(), self, {"cache_dir": _cache_dir, "no_rom": _no_rom})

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
