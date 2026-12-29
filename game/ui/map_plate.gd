class_name MapPlate
extends PanelContainer

## game/ui/map_plate.gd — a few words in a window over a map or a room (Item 254): the bar with the time and the place, the hours a
## Distortion Field has left, the messages at the top and at the bottom, a room's name.
## The window and the letters are the games' own, read from the player's ROM at runtime. The words are laid out first and the window is
## built round them, so it is always as large as its words: a longer name makes a wider window, and past `most` the words wrap.

const Kit := preload("res://ui/screen_kit.gd")
const FontRef := preload("res://ui/emerald_font.gd")
const Assets := preload("res://rom/asset_db.gd")

## Screen pixels per game pixel: the same as the box people talk in out on the map.
const UP := 2
const LINE := 12
const MARK_ROOM := 10

enum Hang { LEFT, MIDDLE, RIGHT }

## What the window says. Empty words hide it.
var text: String = "":
	set(value):
		if value == text and _built_for == _state():
			return
		text = value
		_build()

## The widest the words may be, in screen pixels; longer ones wrap. 0 is no limit.
var most: float = 0.0:
	set(value):
		if is_equal_approx(value, most):
			return
		most = value
		_build()

## The point of the screen's edge it hangs from.
var at: Vector2 = Vector2.ZERO:
	set(value):
		if value == at:
			return
		at = value
		_hang()

var ink: Color = Kit.INK
var ink_shadow: Color = Kit.INK_SHADOW
## A small diamond before the words, in this colour; see-through is none.
var mark: Color = Color(0, 0, 0, 0)

var _cache: String = Assets.DEFAULT_CACHE_DIR
var _no_rom: bool = false
var _built_for: String = ""
var _picture: TextureRect = null

## Put a window on `parent`. `at` is the point of the screen's edge it hangs from: from its left side, its middle or its right side,
## and downward, or upward from the bottom edge when `at.y` is negative.
static func add_to(parent: Node, node_name: String, side: Hang, at: Vector2, cache_dir: String, no_rom: bool) -> MapPlate:
	var p := MapPlate.new()
	p.name = node_name
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var x: float = [0.0, 0.5, 1.0][side]
	var y := 0.0 if at.y >= 0.0 else 1.0
	p.anchor_left = x; p.anchor_right = x; p.anchor_top = y; p.anchor_bottom = y
	p._picture = TextureRect.new()
	p._picture.name = "Words"
	p._picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p._picture.stretch_mode = TextureRect.STRETCH_KEEP
	p.add_child(p._picture)
	p.visible = false
	parent.add_child(p)
	p.at = at
	p.set_source(cache_dir, no_rom)
	return p

## Where the letters and the frame are read from.
func set_source(cache_dir: String, no_rom: bool) -> void:
	_cache = cache_dir
	_no_rom = no_rom
	_build()

## The first screen row under the window, or its own top edge while it is hidden.
func below() -> float:
	return offset_bottom if visible else offset_top

## Its side, its middle or its other side stays where it hangs, whatever its size.
func _hang() -> void:
	var s := get_combined_minimum_size()
	offset_left = at.x - s.x * anchor_left; offset_right = offset_left + s.x
	offset_top = at.y - s.y * anchor_top; offset_bottom = offset_top + s.y

func _state() -> String:
	return "%s|%s|%s|%d|%s|%s" % [text, _cache, _no_rom, int(most), ink, mark]

func _build() -> void:
	if _picture == null:
		return
	_built_for = _state()
	if text.is_empty():
		visible = false
		return
	add_theme_stylebox_override("panel", _frame())
	var before := MARK_ROOM if mark.a > 0.0 else 0
	var room := Kit.words_size(text, "small", _even_width((most - Kit.PAD.x * 2.0 * UP) / UP - before) if most > 0.0 else 0.0, _cache, _no_rom)
	var img := Image.create(before + int(room.x), int(room.y), false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	if before > 0:
		for dy in range(-3, 4):
			for dx in range(absi(dy) - 3, 4 - absi(dy)):
				img.set_pixel(3 + dx, 5 + dy, mark)
	var w := FontRef.render_text_image(text, ink, ink_shadow, "small", int(room.x), LINE, HORIZONTAL_ALIGNMENT_LEFT, _cache, _no_rom)
	img.blend_rect(w, Rect2i(0, 0, mini(int(room.x), w.get_width()), mini(int(room.y), w.get_height())), Vector2i(before, 0))
	img.resize(img.get_width() * UP, img.get_height() * UP, Image.INTERPOLATE_NEAREST)
	_picture.texture = ImageTexture.create_from_image(img)
	_picture.custom_minimum_size = Vector2(img.get_size())
	_hang()

## The narrowest room that needs no more lines than `widest` does, so that no line is left with a single word.
func _even_width(widest: float) -> float:
	var w := int(widest)
	var lines := FontRef.wrap_lines(text, w, "small", _cache, _no_rom).size()
	while lines > 1 and w > 48 and FontRef.wrap_lines(text, w - 4, "small", _cache, _no_rom).size() == lines:
		w -= 4
	return w

func _frame() -> StyleBoxTexture:
	var tex: Texture2D = Assets.battle_ui_texture("hud/window_frame.png", _cache, _no_rom)
	var img: Image = (tex if tex != null else Kit.plain_window()).get_image().duplicate()
	img.resize(img.get_width() * UP, img.get_height() * UP, Image.INTERPOLATE_NEAREST)
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	sb.set_texture_margin_all(8.0 * UP)
	sb.content_margin_left = Kit.PAD.x * UP; sb.content_margin_right = Kit.PAD.x * UP
	sb.content_margin_top = Kit.PAD.y * UP; sb.content_margin_bottom = Kit.PAD.y * UP
	return sb
