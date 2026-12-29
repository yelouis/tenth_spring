class_name EmeraldYesNoPrompt
extends Control

## game/ui/emerald_yes_no_prompt.gd — Reusable Emerald-Styled Yes/No Prompt (Item 139 / Phase 6 P6-3)
## Renders Emerald's ROM 9-slice window frame (x3 scale matching DialogueBox), ROM bitmap font,
## and cursor arrow with strict F137 keyboard ownership (FOCUS_NONE).
## Layout at 960x640 (new): MessagePanel (120,508,720,116), ChoicePanel (672,376,168,120).

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const DialogueBoxRef := preload("res://scenes/dialogue_box.gd")

signal decided(accepted: bool)
signal closed()
signal anim_cue(cue_name: String, payload: Dictionary)

const MSG_RECT := Rect2(120.0, 508.0, 720.0, 116.0); const CHOICE_RECT := Rect2(672.0, 376.0, 168.0, 120.0)
const YES_BTN_RECT := Rect2(44.0, 24.0, 100.0, 34.0); const NO_BTN_RECT := Rect2(44.0, 60.0, 100.0, 34.0)
const CURSOR_POS_YES := Vector2(24.0, 25.0); const CURSOR_POS_NO := Vector2(24.0, 61.0); const CURSOR_SIZE := Vector2(16.0, 32.0)
const INK_DARK := Color8(66, 66, 66, 255); const SHADOW_LIGHT := Color8(214, 206, 214, 255); const HIGHLIGHT_FILL := Color8(255, 244, 204, 180)
const FALLBACK_BG := Color(0.07, 0.09, 0.14, 0.96); const FALLBACK_BORDER := Color(0.84, 0.88, 0.94, 0.96)
const FALLBACK_INK := Color(0.96, 0.97, 0.99, 1.0); const FALLBACK_HI := Color(0.24, 0.30, 0.44, 0.90)

var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false; var _using_emerald_style: bool = false
var _prompt_text: String = ""; var _selected_index: int = 0; var _built: bool = false; var _audio: Node = null
var _msg_panel: PanelContainer = null; var _msg_margin: MarginContainer = null; var _msg_tex: TextureRect = null; var _msg_label: Label = null
var _choice_panel: Panel = null; var _choice_hi: ColorRect = null; var _choice_cursor: TextureRect = null
var _yes_btn: Button = null; var _no_btn: Button = null; var _yes_tex: TextureRect = null; var _no_tex: TextureRect = null
var _yes_label: Label = null; var _no_label: Label = null

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP; texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false; _build_once(); _apply_style()

static func load_bag_counts(db: Object) -> Dictionary:
	var out: Dictionary = {}
	if db == null or not bool(db.call("is_open")) or not db.has_method("get_all_inventory"): return out
	for row_v in (db.call("get_all_inventory") as Array):
		if row_v is Dictionary:
			var iid := int((row_v as Dictionary).get("item_id", 0)); var qty := int((row_v as Dictionary).get("qty", 0))
			if iid > 0 and qty > 0: out[iid] = int(out.get(iid, 0)) + qty
	return out

static func sync_repel_from_db(db: Object, repel: Object) -> void:
	if db != null and bool(db.call("is_open")) and db.has_method("get_battle_settings"):
		repel.call("from_dict", db.call("get_battle_settings") as Dictionary)
	else:
		repel.set("steps_remaining", 0); repel.set("last_repel_item_id", 0)

static func save_repel_to_db(db: Object, repel: Object) -> void:
	if db != null and bool(db.call("is_open")) and db.has_method("set_battle_setting_repel"):
		db.call("set_battle_setting_repel", int(repel.get("last_repel_item_id")), int(repel.get("steps_remaining")))

static func apply_repel_reuse(db: Object, repel: Object, reuse_id: int, audio: Node, cache_dir: String) -> String:
	if reuse_id <= 0 or db == null or not bool(db.call("is_open")): return ""
	repel.set("last_repel_item_id", reuse_id)
	var r: Dictionary = repel.call("confirm_reuse", load_bag_counts(db)) as Dictionary
	if not bool(r.get("ok", false)): return ""
	db.call("consume_inventory_item", reuse_id, 1); save_repel_to_db(db, repel)
	if audio != null and is_instance_valid(audio) and audio.has_method("play_sfx"):
		audio.call("play_sfx", "use_item", "repel_reuse", {"item_id": reuse_id})
	return TextTokensRef.resolve("Used another {item:%d}!" % reuse_id, cache_dir)

static func first_able_level(party: Array) -> int:
	for p in party:
		if p is Object and int((p as Object).get("current_hp")) > 0: return maxi(1, int((p as Object).get("level")))
	return maxi(1, int((party[0] as Object).get("level"))) if (not party.is_empty() and party[0] is Object) else 1

static func _make_fallback_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.bg_color = FALLBACK_BG; sb.border_color = FALLBACK_BORDER
	for k in ["border_width_left", "border_width_top", "border_width_right", "border_width_bottom"]: sb.set(k, 2)
	for k in ["corner_radius_top_left", "corner_radius_top_right", "corner_radius_bottom_left", "corner_radius_bottom_right"]: sb.set(k, 8)
	return sb

func _build_once() -> void:
	if _built: return
	_built = true
	_msg_panel = PanelContainer.new(); _msg_panel.name = "MessagePanel"
	_msg_panel.position = MSG_RECT.position; _msg_panel.size = MSG_RECT.size
	_msg_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; add_child(_msg_panel)
	_msg_margin = MarginContainer.new(); _msg_margin.name = "Margin"; _msg_panel.add_child(_msg_margin)
	_msg_tex = TextureRect.new(); _msg_tex.name = "EmeraldTextRect"
	_msg_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; _msg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_msg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _msg_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_msg_margin.add_child(_msg_tex)
	_msg_label = Label.new(); _msg_label.name = "FallbackBodyLabel"
	_msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _msg_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_msg_label.add_theme_font_size_override("font_size", 15); _msg_label.add_theme_color_override("font_color", FALLBACK_INK)
	_msg_margin.add_child(_msg_label)
	_choice_panel = Panel.new(); _choice_panel.name = "ChoicePanel"
	_choice_panel.position = CHOICE_RECT.position; _choice_panel.size = CHOICE_RECT.size
	_choice_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; add_child(_choice_panel)
	_choice_hi = ColorRect.new(); _choice_hi.name = "SelectionHighlight"
	_choice_hi.position = Vector2(20.0, 24.0); _choice_hi.size = Vector2(128.0, 34.0)
	_choice_hi.mouse_filter = Control.MOUSE_FILTER_IGNORE; _choice_panel.add_child(_choice_hi)
	_choice_cursor = TextureRect.new(); _choice_cursor.name = "ChoiceCursor"
	_choice_cursor.position = CURSOR_POS_YES; _choice_cursor.size = CURSOR_SIZE
	_choice_cursor.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; _choice_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choice_cursor.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _choice_cursor.stretch_mode = TextureRect.STRETCH_SCALE
	_choice_panel.add_child(_choice_cursor)
	for spec in [["YesButton", YES_BTN_RECT, "YES", 0], ["NoButton", NO_BTN_RECT, "NO", 1]]:
		var idx: int = int(spec[3]); var r: Rect2 = spec[1] as Rect2
		var btn := Button.new(); btn.name = str(spec[0]); btn.position = r.position; btn.size = r.size
		btn.focus_mode = Control.FOCUS_NONE; btn.flat = true
		btn.pressed.connect(_confirm_index.bind(idx)); btn.mouse_entered.connect(_hover_index.bind(idx))
		_choice_panel.add_child(btn)
		var tr := TextureRect.new(); tr.name = "LabelTex"; tr.position = Vector2(6.0, 1.0); tr.size = Vector2(88.0, 32.0)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE; btn.add_child(tr)
		var lbl := Label.new(); lbl.name = "FallbackLabel"; lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		lbl.offset_left = 6.0; lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; lbl.text = str(spec[2])
		lbl.add_theme_font_size_override("font_size", 15); lbl.add_theme_color_override("font_color", FALLBACK_INK); btn.add_child(lbl)
		if idx == 0: _yes_btn = btn; _yes_tex = tr; _yes_label = lbl
		else: _no_btn = btn; _no_tex = tr; _no_label = lbl

func set_battle_ui_cache(cache_dir: String, no_rom: bool = false) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom
	if _built:
		_apply_style()
		if visible: _refresh_view()

func set_battle_audio(audio_node: Node) -> void: _audio = audio_node

func _play_ui_sfx(sfx_key: String, cue_name: String, payload: Dictionary = {}) -> void:
	anim_cue.emit(cue_name, payload)
	if _audio != null and is_instance_valid(_audio) and _audio.has_method("play_sfx"):
		_audio.call("play_sfx", sfx_key, cue_name, payload)

func _apply_style() -> void:
	if not _built: return
	var frame_sb: StyleBoxTexture = null if _no_rom else DialogueBoxRef._get_scaled_frame_style(_cache_dir, 3)
	_using_emerald_style = (frame_sb != null and EmeraldFontRef.has_rom_font(_cache_dir, _no_rom))
	var panel_sb: StyleBox = frame_sb if _using_emerald_style else _make_fallback_style()
	_msg_panel.add_theme_stylebox_override("panel", panel_sb); _choice_panel.add_theme_stylebox_override("panel", panel_sb)
	for k in ["margin_left", "margin_right"]: _msg_margin.add_theme_constant_override(k, 24 if _using_emerald_style else 20)
	for k in ["margin_top", "margin_bottom"]: _msg_margin.add_theme_constant_override(k, 16 if _using_emerald_style else 14)
	_msg_tex.visible = _using_emerald_style; _msg_label.visible = not _using_emerald_style
	_yes_tex.visible = _using_emerald_style; _no_tex.visible = _using_emerald_style
	_yes_label.visible = not _using_emerald_style; _no_label.visible = not _using_emerald_style
	_choice_hi.color = HIGHLIGHT_FILL if _using_emerald_style else FALLBACK_HI
	if _using_emerald_style:
		var cur_tex := AssetDBRef.battle_ui_texture("hud/cursor_arrow.png", _cache_dir, false)
		_choice_cursor.texture = cur_tex if cur_tex != null else EmeraldFontRef.render_text_texture("▶", INK_DARK, SHADOW_LIGHT, "normal", 8, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, false)
		_yes_tex.texture = EmeraldFontRef.render_text_texture("YES", INK_DARK, SHADOW_LIGHT, "normal", 44, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, false)
		_no_tex.texture = EmeraldFontRef.render_text_texture("NO", INK_DARK, SHADOW_LIGHT, "normal", 44, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, false)
	else:
		_choice_cursor.texture = EmeraldFontRef.render_text_texture("▶", Color8(245, 246, 250, 255), Color8(32, 36, 48, 255), "normal", 8, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, true)

func open_prompt(message_template: String, default_yes: bool = true) -> void:
	_build_once(); _prompt_text = TextTokensRef.resolve(message_template, _cache_dir).strip_edges()
	_selected_index = 0 if default_yes else 1; _apply_style(); visible = true
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null: owner.release_focus()
	_refresh_view()

func _refresh_view() -> void:
	if not _built: return
	_msg_label.text = _prompt_text
	if _using_emerald_style:
		var canvas := Image.create(336, 42, false, Image.FORMAT_RGBA8); canvas.fill(Color(0, 0, 0, 0))
		var small := EmeraldFontRef.wrap_lines(_prompt_text, 328, "normal", _cache_dir, false).size() > 2      # a long question in the small letters, three lines of them (Item 253)
		var b_img := EmeraldFontRef.render_text_image(_prompt_text, INK_DARK, SHADOW_LIGHT, "small" if small else "normal", 328, 13 if small else 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, false)
		canvas.blend_rect(b_img, Rect2i(0, 0, mini(328, b_img.get_width()), mini(42, b_img.get_height())), Vector2i(0, 2))
		_msg_tex.texture = ImageTexture.create_from_image(canvas)
	_choice_cursor.position = CURSOR_POS_YES if _selected_index == 0 else CURSOR_POS_NO
	_choice_hi.position = Vector2(20.0, 24.0 if _selected_index == 0 else 60.0)

func _hover_index(idx: int) -> void:
	if visible and clampi(idx, 0, 1) != _selected_index:
		_selected_index = clampi(idx, 0, 1); _refresh_view(); _play_ui_sfx("menu_select", "menu_move", {"index": _selected_index})

func _confirm_index(idx: int) -> void:
	if not visible: return
	var accepted := (idx == 0)
	_play_ui_sfx("menu_select", "menu_select" if accepted else "menu_cancel", {"accepted": accepted})
	visible = false; decided.emit(accepted); closed.emit()

func cancel() -> void:
	if not visible: return
	_selected_index = 1; _play_ui_sfx("menu_select", "menu_cancel", {"accepted": false})
	visible = false; decided.emit(false); closed.emit()

func is_open() -> bool: return visible
func is_using_emerald_style() -> bool: return _using_emerald_style
func get_selected_index() -> int: return _selected_index
func get_prompt_text() -> String: return _prompt_text
func get_yes_button() -> Button: return _yes_btn
func get_no_button() -> Button: return _no_btn

func get_layout_rects() -> Dictionary:
	return {
		"message_panel": Rect2(_msg_panel.position, _msg_panel.size) if _msg_panel != null else Rect2(),
		"choice_panel": Rect2(_choice_panel.position, _choice_panel.size) if _choice_panel != null else Rect2(),
		"yes_button": Rect2(_yes_btn.position, _yes_btn.size) if _yes_btn != null else Rect2(),
		"no_button": Rect2(_no_btn.position, _no_btn.size) if _no_btn != null else Rect2(),
		"cursor": Rect2(_choice_cursor.position, _choice_cursor.size) if _choice_cursor != null else Rect2(),
	}

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo: return
	match ke.keycode:
		KEY_UP, KEY_W, KEY_DOWN, KEY_S:
			_selected_index = 1 - _selected_index; _refresh_view()
			_play_ui_sfx("menu_select", "menu_move", {"index": _selected_index}); get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			var vp_ok := get_viewport(); if vp_ok != null: vp_ok.set_input_as_handled()
			_confirm_index(_selected_index)
		KEY_ESCAPE, KEY_X:
			var vp_no := get_viewport(); if vp_no != null: vp_no.set_input_as_handled()
			cancel()
		KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D, KEY_R:
			get_viewport().set_input_as_handled()
