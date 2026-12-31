class_name ScreenKit
extends RefCounted

## game/ui/screen_kit.gd — the parts the front-end screens share (Decision 170)
## A screen is drawn on 240 x 160 game pixels and shown four times as large, like the games' own. The window frame, the letters,
## the arrow and the message box are read from the player's own ROM at runtime; the pictures are Tenth Spring's (assets/original/ui).

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")

const TALK_ROOM := Rect2(16, 8, 208, 32)      # the room for words in the box the games talk in: two lines

const DIR := "res://assets/original/ui/"
const CANVAS := Vector2(240, 160)
const SCALE := 4.0
const INK := Color8(66, 66, 66, 255)
const INK_SHADOW := Color8(214, 206, 214, 255)
const INK_BLUE := Color8(82, 99, 156, 255)
const PAPER := Color8(255, 255, 255, 255)
const PAPER_SHADOW := Color8(107, 90, 115, 255)
const NIGHT_SHADOW := Color8(40, 32, 72, 255)

## From a window's edge to its words, and to the words that stand beside the arrow.
const PAD := Vector2(9, 5)
const ARROW_ROOM := 17.0
## Which way a window grows when its words need more room; the corner it grows from stays where it is.
enum Grow { RIGHT_DOWN, LEFT_DOWN, RIGHT_UP, LEFT_UP }

## A 240 x 160 sheet that fills the 960 x 640 screen.
static func canvas(parent: Node, node_name: String = "Canvas") -> Control:
	var c := Control.new()
	c.name = node_name
	c.size = CANVAS
	c.scale = Vector2(SCALE, SCALE)
	c.clip_contents = true
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c

static func own_picture(file: String) -> Texture2D:
	var bytes := FileAccess.get_file_as_bytes(DIR + file)
	if bytes.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return null
	img.convert(Image.FORMAT_RGBA8)
	return ImageTexture.create_from_image(img)

static func picture(parent: Node, tex: Texture2D, at: Vector2, size: Vector2 = Vector2.ZERO, node_name: String = "") -> TextureRect:
	var r := TextureRect.new()
	if not node_name.is_empty():
		r.name = node_name
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.position = at
	r.size = size if size != Vector2.ZERO else (tex.get_size() if tex != null else Vector2.ZERO)
	parent.add_child(r)
	return r

## The games' own window: white, with their frame round it.
static func window(parent: Node, rect: Rect2, cache_dir: String, no_rom: bool, node_name: String = "Window") -> NinePatchRect:
	var w := NinePatchRect.new()
	w.name = node_name
	w.position = rect.position
	w.size = rect.size
	w.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = AssetDBRef.battle_ui_texture("hud/window_frame.png", cache_dir, no_rom)
	w.texture = tex if tex != null else plain_window()
	w.patch_margin_left = 8; w.patch_margin_top = 8; w.patch_margin_right = 8; w.patch_margin_bottom = 8
	parent.add_child(w)
	return w

## How much room words take: as wide as their longest line, as tall as all of them. Wider than `most` they wrap; 0 is no limit.
static func words_size(text: String, style: String, most: float, cache_dir: String, no_rom: bool) -> Vector2:
	var lines := EmeraldFontRef.wrap_lines(text, int(most), style, cache_dir, no_rom)
	var w := 0
	for l in lines:
		w = maxi(w, EmeraldFontRef.measure_text(l, style, cache_dir, no_rom))
	return Vector2(w + 1, lines.size() * (12 if style == "small" else 16))

## A window that is always as large as its words (Item 253): it never cuts a line, whatever the name of the city.
## `at` is the corner that stays; past `most` wide the words wrap, and it is never smaller than `least`.
static func word_window(parent: Node, text: String, at: Vector2, grow: Grow, most: float, cache_dir: String, no_rom: bool, node_name: String = "Window", least: Vector2 = Vector2.ZERO, style: String = "small") -> NinePatchRect:
	var w := window(parent, Rect2(at, Vector2(24, 24)), cache_dir, no_rom, node_name)
	w.set_meta("fit", {"at": at, "grow": grow, "most": most, "least": least, "style": style, "cache": cache_dir, "no_rom": no_rom})
	picture(w, null, PAD, Vector2(8, 12), "Words")
	set_window_words(w, text)
	return w

static func set_window_words(w: NinePatchRect, text: String) -> void:
	var f: Dictionary = w.get_meta("fit")
	var room := words_size(text, str(f["style"]), float(f["most"]) - PAD.x * 2.0, str(f["cache"]), bool(f["no_rom"]))
	var size := Vector2(maxf(room.x + PAD.x * 2.0, (f["least"] as Vector2).x), maxf(room.y + PAD.y * 2.0, (f["least"] as Vector2).y))
	place(w, f["at"] as Vector2, size, int(f["grow"]) as Grow)
	var r := w.get_node("Words") as TextureRect
	r.size = room
	set_words(r, text, str(f["cache"]), bool(f["no_rom"]), str(f["style"]))

static func window_words(w: Node) -> String:
	return str(w.get_node("Words").get_meta("text", ""))

static func place(w: Control, at: Vector2, size: Vector2, grow: Grow) -> void:
	w.size = size
	w.position = at - Vector2(size.x if grow in [Grow.LEFT_DOWN, Grow.LEFT_UP] else 0.0, size.y if grow in [Grow.RIGHT_UP, Grow.LEFT_UP] else 0.0)

## How wide a list of things to choose from has to be: the arrow, the longest of them, and its title over them.
static func list_width(rows: Array, title: String, cache_dir: String, no_rom: bool) -> float:
	var w := 0.0 if title.is_empty() else words_size(title, "small", 0, cache_dir, no_rom).x + PAD.x * 2.0
	for r in rows:
		w = maxf(w, ARROW_ROOM + words_size(str(r), "normal", 0, cache_dir, no_rom).x + PAD.x)
	return w

## Words cut into pages of at most `lines` lines, so a long name never runs out of a message box.
static func pages_of(text: String, lines: int, most: float, style: String, cache_dir: String, no_rom: bool) -> Array[String]:
	var out: Array[String] = []
	var all := EmeraldFontRef.wrap_lines(text, int(most), style, cache_dir, no_rom)
	for i in range(0, all.size(), maxi(1, lines)):
		out.append("\n".join(all.slice(i, i + maxi(1, lines))))
	return out

## Only for runs without the player's ROM (the tests): a plain box, so a screen can still be laid out and measured.
static func plain_window() -> Texture2D:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color8(66, 66, 66, 255))
	img.fill_rect(Rect2i(2, 2, 20, 20), Color8(248, 248, 248, 255))
	return ImageTexture.create_from_image(img)

static func words(parent: Node, text: String, rect: Rect2, cache_dir: String, no_rom: bool, style: String = "normal", ink: Color = INK, shadow: Color = INK_SHADOW, align: int = HORIZONTAL_ALIGNMENT_LEFT, node_name: String = "") -> TextureRect:
	var r := picture(parent, null, rect.position, rect.size, node_name)
	set_words(r, text, cache_dir, no_rom, style, ink, shadow, align)
	return r

static func set_words(r: TextureRect, text: String, cache_dir: String, no_rom: bool, style: String = "normal", ink: Color = INK, shadow: Color = INK_SHADOW, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	r.set_meta("text", text)
	r.set_meta("style", style)
	r.stretch_mode = TextureRect.STRETCH_KEEP
	r.clip_contents = true
	r.texture = EmeraldFontRef.render_text_texture(text, ink, shadow, style, int(r.size.x), 12 if style == "small" else 16, align, cache_dir, no_rom)

static func arrow(parent: Node, cache_dir: String, no_rom: bool, node_name: String = "Arrow") -> TextureRect:
	var tex: Texture2D = AssetDBRef.battle_ui_texture("hud/cursor_arrow.png", cache_dir, no_rom)
	if tex == null:
		tex = EmeraldFontRef.render_text_texture("▶", INK, INK_SHADOW, "normal", 8, 16, HORIZONTAL_ALIGNMENT_LEFT, cache_dir, no_rom)
	return picture(parent, tex, Vector2.ZERO, Vector2(8, 16), node_name)

## The box the games talk in, along the bottom: 240 x 48, with room for two lines of 208 pixels.
static func message_box(parent: Node, cache_dir: String, no_rom: bool, node_name: String = "MessageBox") -> Control:
	var box := Control.new()
	box.name = node_name
	box.position = Vector2(0, 112)
	box.size = Vector2(240, 48)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	var tex: Texture2D = AssetDBRef.battle_ui_texture("hud/textbox_msg.png", cache_dir, no_rom)
	if tex == null:
		var img := Image.create(240, 48, false, Image.FORMAT_RGBA8)
		img.fill(Color8(107, 165, 165, 255))
		tex = ImageTexture.create_from_image(img)
	picture(box, tex, Vector2.ZERO, Vector2(240, 48), "Panel")
	words(box, "", TALK_ROOM, cache_dir, no_rom, "normal", PAPER, PAPER_SHADOW, HORIZONTAL_ALIGNMENT_LEFT, "Text")
	return box

static func say(box: Control, text: String, cache_dir: String, no_rom: bool) -> void:
	set_words(box.get_node("Text") as TextureRect, text, cache_dir, no_rom, "normal", PAPER, PAPER_SHADOW)

static func is_yes(ke: InputEventKey) -> bool:
	return ke.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z]

static func is_no(ke: InputEventKey) -> bool:
	return ke.keycode in [KEY_ESCAPE, KEY_X, KEY_BACKSPACE]

## The ROM's own 32 x 32 box picture of a species, or null.
static func small_dex(dex: int, cache_dir: String, no_rom: bool) -> Texture2D:
	var tex: Texture2D = AssetDBRef.pokemon_box_icon(dex, cache_dir, no_rom)
	var img := tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img.get_region(Rect2i(0, 0, mini(32, img.get_width()), mini(32, img.get_height()))))

## A Pokémon's small picture, 32 x 32: its own box picture, or its big picture made small for the ones the ROM has none of.
static func small_mon(mon: Object, cache_dir: String, no_rom: bool) -> Texture2D:
	if mon == null:
		return null
	var dex := int(mon.get("dex"))
	var own := small_dex(dex, cache_dir, no_rom)
	if own != null:
		return own
	var big: Texture2D = AssetDBRef.sprite_front(dex, bool(mon.get("is_shiny")), str(mon.call("effective_form")) if mon.has_method("effective_form") else "", cache_dir, no_rom)
	if big == null:
		return null
	var src := big.get_image().duplicate() as Image
	src.convert(Image.FORMAT_RGBA8)
	var used := src.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return null
	var cut := src.get_region(used)
	var k := maxi(1, int(ceil(maxf(used.size.x, used.size.y) / 32.0)))
	cut.resize(maxi(1, used.size.x / k), maxi(1, used.size.y / k), Image.INTERPOLATE_NEAREST)
	var out := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	out.blit_rect(cut, Rect2i(Vector2i.ZERO, cut.get_size()), Vector2i((32 - cut.get_width()) / 2, 32 - cut.get_height()))
	return ImageTexture.create_from_image(out)
