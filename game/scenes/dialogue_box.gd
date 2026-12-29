extends Control

## game/scenes/dialogue_box.gd — Shared Emerald Dialogue Box (Item 73 + Item 127a)
## Renders Emerald's ROM 9-slice window frame and bitmap font when battle_ui cache
## is present; falls back cleanly to system labels only in --no-rom test/CI runs.

const TextTokens := preload("res://ui/text_tokens.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")

signal advanced(page_index: int)
signal closed()
signal text_changed(text: String, is_last: bool)

const EMERALD_FG := Color8(66, 66, 66, 255)
const EMERALD_SHADOW := Color8(214, 206, 214, 255)
const EMERALD_SPEAKER_FG := Color8(82, 99, 156, 255)
const EMERALD_PROMPT_FG := Color8(214, 74, 57, 255)

static var _scaled_frame_cache: Dictionary = {}

var _lines: Array[String] = []
var _page_index: int = 0
var _speaker: String = ""
var _extra_line: String = ""
var _extra_color: Color = Color.WHITE
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _no_rom: bool = false
var _battle_mode: bool = false
var _using_emerald_style: bool = false
var _default_panel_style: StyleBox = null

@onready var box_panel: PanelContainer = $BoxPanel
@onready var margin_box: MarginContainer = $BoxPanel/Margin
@onready var vbox: VBoxContainer = $BoxPanel/Margin/VBox
@onready var speaker_label: Label = $BoxPanel/Margin/VBox/SpeakerLabel
@onready var body_label: Label = $BoxPanel/Margin/VBox/BodyLabel
@onready var extra_label: Label = $BoxPanel/Margin/VBox/Footer/ExtraLabel
@onready var prompt_label: Label = $BoxPanel/Margin/VBox/Footer/PromptLabel
@onready var emerald_text_rect: TextureRect = $BoxPanel/Margin/EmeraldTextRect


func _ready() -> void:
	if box_panel != null: _default_panel_style = box_panel.get_theme_stylebox("panel")
	_apply_style()

func set_battle_ui_cache(cache_dir: String, no_rom: bool = false) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom; _apply_style()
	if visible: _refresh_view()

func set_battle_mode(enabled: bool) -> void:
	_battle_mode = enabled; _apply_style()
	if visible: _refresh_view()

func is_using_emerald_style() -> bool: return _using_emerald_style

static func _get_scaled_frame_style(cache_dir: String, scale_factor: int) -> StyleBoxTexture:
	var key := "%s|%d" % [cache_dir, scale_factor]
	if _scaled_frame_cache.has(key): return _scaled_frame_cache[key] as StyleBoxTexture
	var raw_tex: Texture2D = AssetDBRef.battle_ui_texture("hud/window_frame.png", cache_dir, false)
	var src: Image = raw_tex.get_image() if raw_tex != null else null
	if src == null or src.is_empty(): return null
	var dst := src.duplicate() as Image
	dst.resize(src.get_width() * scale_factor, src.get_height() * scale_factor, Image.INTERPOLATE_NEAREST)
	var sb := StyleBoxTexture.new(); sb.texture = ImageTexture.create_from_image(dst); var m := float(8 * scale_factor)
	sb.texture_margin_left = m; sb.texture_margin_top = m; sb.texture_margin_right = m; sb.texture_margin_bottom = m
	sb.content_margin_left = 0.0; sb.content_margin_top = 0.0; sb.content_margin_right = 0.0; sb.content_margin_bottom = 0.0
	_scaled_frame_cache[key] = sb
	return sb

func _apply_style() -> void:
	if box_panel == null: return
	if _battle_mode:
		box_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		_using_emerald_style = EmeraldFontRef.has_rom_font(_cache_dir, _no_rom)
		if vbox != null: vbox.visible = false
		if emerald_text_rect != null: emerald_text_rect.visible = false
		return
	var frame_sb: StyleBoxTexture = null if _no_rom else _get_scaled_frame_style(_cache_dir, 3)
	_using_emerald_style = (frame_sb != null and EmeraldFontRef.has_rom_font(_cache_dir, _no_rom))
	if _using_emerald_style:
		box_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		box_panel.add_theme_stylebox_override("panel", frame_sb)
		if margin_box != null:
			for k in ["margin_left", "margin_right"]: margin_box.add_theme_constant_override(k, 24)
			for k in ["margin_top", "margin_bottom"]: margin_box.add_theme_constant_override(k, 16)
		if vbox != null: vbox.visible = false
		if emerald_text_rect != null: emerald_text_rect.visible = true
	else:
		if _default_panel_style != null: box_panel.add_theme_stylebox_override("panel", _default_panel_style)
		if margin_box != null:
			for k in ["margin_left", "margin_right"]: margin_box.add_theme_constant_override(k, 16)
			for k in ["margin_top", "margin_bottom"]: margin_box.add_theme_constant_override(k, 10)
		if vbox != null: vbox.visible = true
		if emerald_text_rect != null: emerald_text_rect.visible = false

func _render_emerald_map_text(is_last: bool) -> void:
	if emerald_text_rect == null: return
	# 672x84 interior -> exact x2 integer scale from 336x42 logical Emerald bitmap canvas
	var cw := 336; var ch := 42; var y_cur := 0
	var canvas := Image.create(cw, ch, false, Image.FORMAT_RGBA8); canvas.fill(Color(0, 0, 0, 0))
	if not _speaker.is_empty():
		var sp_img := EmeraldFontRef.render_text_image(_speaker + ":", EMERALD_SPEAKER_FG, EMERALD_SHADOW, "small", cw, 11, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
		canvas.blend_rect(sp_img, Rect2i(0, 0, mini(cw, sp_img.get_width()), mini(12, sp_img.get_height())), Vector2i(0, 0)); y_cur = 12
	var b_style := "small" if (not _speaker.is_empty() or (is_last and not _extra_line.is_empty())) else "normal"
	var b_img := EmeraldFontRef.render_text_image(current_text(), EMERALD_FG, EMERALD_SHADOW, b_style, cw - 12, 13 if b_style == "small" else 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	canvas.blend_rect(b_img, Rect2i(0, 0, mini(cw - 12, b_img.get_width()), mini(ch - y_cur, b_img.get_height())), Vector2i(0, y_cur))
	if is_last and not _extra_line.is_empty():
		var ex_img := EmeraldFontRef.render_text_image(_extra_line, _extra_color.darkened(0.25) if _extra_color.v > 0.7 else _extra_color, EMERALD_SHADOW, "small", cw - 18, 12, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
		canvas.blend_rect(ex_img, Rect2i(0, 0, mini(cw - 18, ex_img.get_width()), mini(12, ex_img.get_height())), Vector2i(0, ch - 11))
	var p_img := EmeraldFontRef.render_text_image("▼" if not is_last else "■", EMERALD_PROMPT_FG, EMERALD_SHADOW, "small", 12, 12, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
	canvas.blend_rect(p_img, Rect2i(0, 0, mini(12, p_img.get_width()), mini(12, p_img.get_height())), Vector2i(cw - 12, ch - 11))
	emerald_text_rect.texture = ImageTexture.create_from_image(canvas); emerald_text_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func open_lines(lines: Array, speaker: String = "", extra_line: String = "", extra_color: Color = Color.WHITE) -> void:
	_lines.clear()
	for lv in lines:
		var s := TextTokens.resolve(str(lv), _cache_dir).strip_edges()
		if not s.is_empty():
			_lines.append(s)
	if _lines.is_empty():
		close()
		return
	_page_index = 0
	_speaker = TextTokens.resolve(speaker, _cache_dir).strip_edges()
	_extra_line = TextTokens.resolve(extra_line, _cache_dir).strip_edges()
	_extra_color = extra_color
	visible = true
	_apply_style()
	_lines = _whole_pages(_lines)
	_refresh_view()


## The box holds two lines of words: what needs more goes on over the next page, so nothing is ever cut (Item 253).
func _whole_pages(lines: Array[String]) -> Array[String]:
	if _battle_mode or not _using_emerald_style:
		return lines
	var out: Array[String] = []
	for i in lines.size():
		var style := "small" if (not _speaker.is_empty() or (i + 1 == lines.size() and not _extra_line.is_empty())) else "normal"
		if EmeraldFontRef.wrap_lines(lines[i], 324, style, _cache_dir, _no_rom).size() <= 2:
			out.append(lines[i])
		else:
			out.append_array(ScreenKit.pages_of(lines[i], 2, 324.0, style, _cache_dir, _no_rom))
	return out


func advance_or_close() -> bool:
	if not visible:
		return false
	if _page_index + 1 < _lines.size():
		_page_index += 1
		_refresh_view()
		advanced.emit(_page_index)
		return true
	close()
	return false


func close() -> void:
	if not visible and _lines.is_empty():
		return
	visible = false
	_lines.clear()
	_page_index = 0
	closed.emit()


func is_open() -> bool:
	return visible


func current_text() -> String:
	if _page_index >= 0 and _page_index < _lines.size():
		return _lines[_page_index]
	return ""


func current_speaker() -> String:
	return _speaker


func current_extra_text() -> String:
	return _extra_line


func current_extra_color() -> Color:
	return _extra_color


func get_all_lines() -> Array[String]:
	return _lines.duplicate()


func _refresh_view() -> void:
	var is_last := (_page_index + 1 >= _lines.size())
	if speaker_label != null:
		speaker_label.text = _speaker
		speaker_label.visible = not _speaker.is_empty()
	if body_label != null:
		body_label.text = current_text()
	if extra_label != null:
		extra_label.text = _extra_line
		extra_label.add_theme_color_override("font_color", _extra_color)
		extra_label.visible = is_last and not _extra_line.is_empty()
	if prompt_label != null:
		prompt_label.text = "▼ [Enter]" if not is_last else "■ [Enter]"
	if not _battle_mode and _using_emerald_style:
		_render_emerald_map_text(is_last)
	text_changed.emit(current_text(), is_last)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if not _battle_mode and event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var vp := get_viewport()                                 # a click that nothing in front took turns the page, as Enter does (Item 253); a battle has its own
		if vp != null: vp.set_input_as_handled()
		advance_or_close()
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER or ke.keycode == KEY_SPACE or ke.keycode == KEY_Z:
				var vp := get_viewport()
				if vp != null: vp.set_input_as_handled()
				advance_or_close()
			elif ke.keycode == KEY_ESCAPE or ke.keycode == KEY_X:
				var vp := get_viewport()
				if vp != null: vp.set_input_as_handled()
				close()
