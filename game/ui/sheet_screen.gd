class_name SheetScreen
extends Control

## game/ui/sheet_screen.gd — what the full-page screens share: the Bag, the Journal, the PC Box, the garden, the board, the lamps (Decision 185)
## A page is 480 x 320 game pixels shown twice as large: white windows with the games' own frame on striped ground, the games' letters,
## and the arrow. The parts come from screen_kit.gd; this adds the page, its keys and its sounds.
## Every word goes through text(), which measures it first, so a test can ask for the ones that don't fit (get_overflow_entries).

signal closed()
signal anim_cue(cue_name: String, payload: Dictionary)

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BattleAudioRef := preload("res://ui/battle_audio.gd")
const Kit := preload("res://ui/screen_kit.gd")

const PAGE := Vector2(480, 320)
const ZOOM := 2.0
const HINT := Rect2(4, 300, 472, 14)
const HINT_GAP := 24                 # between the bottom line's words and the key that leaves
const KEY_EDGE := Color8(98, 90, 123, 255)
const KEY_SHADE := Color8(208, 200, 216, 255)

const LINE := 16                     # from one line of the games' letters to the next
const SMALL_LINE := 13
const INK := Color8(66, 66, 66, 255)
const INK_SHADOW := Color8(214, 206, 214, 255)
const INK_BLUE := Color8(82, 99, 156, 255)
const INK_QUIET := Color8(120, 110, 128, 255)
const INK_OFF := Color8(176, 170, 180, 255)
const INK_RED := Color8(214, 86, 48, 255)
const INK_GREEN := Color8(48, 136, 72, 255)
const RED := Color8(230, 72, 48, 255)
const RED_DARK := Color8(140, 32, 32, 255)

const HP_GREEN := Color8(90, 206, 110, 255)
const HP_YELLOW := Color8(240, 200, 60, 255)
const HP_RED := Color8(240, 90, 60, 255)
const HP_EDGE := Color8(82, 99, 90, 255)
const HP_GONE := Color8(230, 230, 220, 255)

const STATUS_COLOURS := {"PAR": Color8(200, 152, 24, 255), "PSN": Color8(152, 72, 168, 255), "TOX": Color8(120, 48, 144, 255), "BRN": Color8(208, 84, 52, 255), "FRZ": Color8(56, 144, 200, 255), "SLP": Color8(112, 120, 144, 255), "FNT": Color8(192, 56, 48, 255)}

var _db: Object = null
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _no_rom: bool = false
var _battle_audio: Node = null
var _owned_audio: Node = null
var _is_open: bool = false
var _page: Control = null
var _text_audit: Array[Dictionary] = []
var _hits: Array[Dictionary] = []    # what the mouse can touch, the ones on top last: {rect, press, over}
var _way_out := Rect2()               # the "X close" at the end of the bottom line: a small key the mouse can press
var _drawn: Dictionary = {}          # words already drawn: moving the arrow must not draw the whole page's letters again

func _ready() -> void:
	position = Vector2.ZERO
	size = PAGE * ZOOM
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_build_page_once()
	_release_stale_focus()

## Each screen makes its layers here, once.
func _build_page_once() -> void:
	pass

## A see-through ground leaves the map showing round the windows.
func make_page(ground: Color, stripe: Color) -> void:
	_page = Kit.canvas(self, "Page")
	_page.size = PAGE
	_page.scale = Vector2(ZOOM, ZOOM)
	if ground.a == 0.0:
		return
	var tile := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	tile.fill(ground)
	for y in 32:
		for x in 32:
			if ((x + y) / 8) % 4 == 0:
				tile.set_pixel(x, y, stripe)
	var g := Kit.picture(_page, ImageTexture.create_from_image(tile), Vector2.ZERO, PAGE, "Ground")
	g.stretch_mode = TextureRect.STRETCH_TILE

func make_layer(node_name: String) -> Control:
	var c := Control.new()
	c.name = node_name
	c.size = PAGE
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(c)
	return c

func clear_layer(layer: Control) -> void:
	for ch in layer.get_children():
		layer.remove_child(ch)
		ch.free()

func set_battle_audio(ba: Node) -> void:
	_battle_audio = ba

func use_cache(db: Object, cache_dir: String, no_rom: bool) -> void:
	_db = db
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom
	_drawn.clear()

func sound(cue_name: String, screen: String, more: Dictionary = {}) -> void:
	var payload := {"screen": screen}
	payload.merge(more)
	anim_cue.emit(cue_name, payload)
	var ba := _battle_audio
	if ba == null:
		if _owned_audio == null:
			_owned_audio = BattleAudioRef.new()
			_owned_audio.name = "ScreenAudio"
			add_child(_owned_audio)
		ba = _owned_audio
	if ba != null and is_instance_valid(ba):
		if ba.has_method("set_cache"):
			ba.call("set_cache", _cache_dir, _no_rom)
		if ba.has_method("handle_cue"):
			ba.call("handle_cue", cue_name, {"screen": screen})

func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var held := get_viewport().gui_get_focus_owner()
		if held != null:
			held.release_focus()

func _consume() -> void:
	if is_inside_tree() and get_viewport() != null:
		get_viewport().set_input_as_handled()

## Where a click on the screen lies on the page.
static func on_page(screen_pos: Vector2) -> Vector2:
	return screen_pos / ZOOM

func touch(rect: Rect2, press: Callable = Callable(), over: Callable = Callable()) -> void:
	_hits.append({"rect": rect, "press": press, "over": over})

## Where the arrow stands, and drawing the page again: a screen that uses touch() says both.
func _where() -> Array:
	return []

func _refresh_all() -> void:
	pass

## The topmost thing under the pointer. Resting on something draws the page again only if that moved the arrow.
func at_pointer(at: Vector2, what: String) -> void:
	for i in range(_hits.size() - 1, -1, -1):
		var h: Dictionary = _hits[i]
		if not (h["rect"] as Rect2).has_point(at):
			continue
		var act: Callable = h[what]
		if not act.is_valid():
			return
		var before := _where()
		act.call()
		if what == "over" and before != _where():
			_refresh_all()
		return

## The mouse's way out: the key at the end of the bottom line, or the right button. It does what Escape does, so a page has one way of leaving.
func leaves_by_mouse(event: InputEvent) -> bool:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return false
	if mb.button_index != MOUSE_BUTTON_RIGHT and not (mb.button_index == MOUSE_BUTTON_LEFT and _way_out.has_point(on_page(mb.position))):
		return false
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.physical_keycode = KEY_ESCAPE
	ev.pressed = true
	call("_input", ev)
	return true

## Where that key stands on the screen, for a click.
func get_way_out_for_test() -> Rect2:
	return Rect2(_way_out.position * ZOOM, _way_out.size * ZOOM)

## The mouse on a page: true if this was the mouse's.
func from_mouse(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		at_pointer(on_page((event as InputEventMouseMotion).position), "over")
		return true
	if leaves_by_mouse(event):
		return true
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		at_pointer(on_page(mb.position), "press")
	return mb != null

func get_text_audit() -> Array[Dictionary]:
	return _text_audit.duplicate(true)

func get_overflow_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in _text_audit:
		if bool(e.get("overflow_w", false)) or bool(e.get("overflow_h", false)):
			out.append(e)
	return out

# ---------------------------------------------------------------- the parts

func window(parent: Node, rect: Rect2, node_name: String = "Window") -> NinePatchRect:
	return Kit.window(parent, rect, _cache_dir, _no_rom, node_name)

func icon(parent: Node, rect: Rect2, tex: Texture2D) -> TextureRect:
	return Kit.picture(parent, tex, rect.position, rect.size)

## A picture at its own size, in the middle of a box.
func icon_in(parent: Node, box: Rect2, tex: Texture2D, shown: float = 1.0) -> TextureRect:
	if tex == null:
		return null
	var s := tex.get_size() * shown
	return Kit.picture(parent, tex, (box.position + (box.size - s) / 2.0).floor(), s)

func fill(parent: Node, rect: Rect2, colour: Color) -> ColorRect:
	var c := ColorRect.new()
	c.position = rect.position
	c.size = rect.size
	c.color = colour
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c

## A small card with one light edge and one dark, like the games' list of the team; the chosen one's edge is orange.
func card(parent: Node, rect: Rect2, inside: Color, edge: Color, line: Color) -> void:
	fill(parent, Rect2(rect.position + Vector2(1, 0), rect.size - Vector2(2, 0)), line)
	fill(parent, Rect2(rect.position + Vector2(0, 1), rect.size - Vector2(0, 2)), line)
	fill(parent, Rect2(rect.position + Vector2(1, 1), rect.size - Vector2(2, 2)), edge)
	fill(parent, Rect2(rect.position + Vector2(3, 3), rect.size - Vector2(6, 6)), inside)

func arrow_at(parent: Node, at: Vector2) -> TextureRect:
	var a := Kit.arrow(parent, _cache_dir, _no_rom)
	a.position = at
	return a

func bar(parent: Node, at: Vector2, wide: int, hp: int, most: int) -> void:
	fill(parent, Rect2(at, Vector2(wide, 6)), HP_EDGE)
	fill(parent, Rect2(at + Vector2(1, 1), Vector2(wide - 2, 4)), HP_GONE)
	var share := clampf(float(hp) / float(maxi(1, most)), 0.0, 1.0)
	var w := maxi(1 if hp > 0 else 0, int(round(share * float(wide - 2))))
	if w > 0:
		fill(parent, Rect2(at + Vector2(1, 1), Vector2(w, 4)), HP_GREEN if share > 0.5 else (HP_YELLOW if share > 0.2 else HP_RED))

## A small red mark that says there is more: up, down, left or right.
func more_mark(parent: Node, at: Vector2, dir: Vector2i) -> void:
	var img := Image.create(9, 9, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 5:
		for x in range(y, 9 - y):
			img.set_pixel(x, y + 2, RED_DARK if (y == 0 or x == y or x == 8 - y) else RED)
	if dir == Vector2i.UP:
		img.flip_y()
	elif dir.x != 0:
		img.rotate_90(CLOCKWISE if dir.x < 0 else COUNTERCLOCKWISE)
	Kit.picture(parent, ImageTexture.create_from_image(img), at)

func badge(parent: Node, source: String, at: Vector2, words: String) -> void:
	fill(parent, Rect2(at, Vector2(26, 12)), STATUS_COLOURS.get(words, INK_QUIET))
	text(parent, source, Rect2(at + Vector2(1, 1), Vector2(24, 12)), words, Color.WHITE, "small", HORIZONTAL_ALIGNMENT_CENTER, false, Color8(66, 58, 74, 255))

## The bottom line: which keys do what. Its last words, when they name X, stand on a small key of their own that the mouse can press.
func hint(parent: Node, source: String, words: String, ink: Color, shadow: Color) -> void:
	_way_out = Rect2()
	var gap := words.rfind("   ")
	var cut := gap + 3 if gap >= 0 else 0
	var last := words.substr(cut)
	if not (last.begins_with("X  ") or last.contains(" X  ")):
		text(parent, source, HINT, words, ink, "small", HORIZONTAL_ALIGNMENT_CENTER, false, shadow)
		return
	var rest := words.substr(0, cut).strip_edges()
	var w := width_of(rest, "small")
	var key_w := width_of(last, "small") + 14
	var x := floorf(HINT.position.x + (HINT.size.x - w - key_w - (HINT_GAP if w > 0 else 0)) / 2.0)
	if w > 0:
		text(parent, source, Rect2(x, HINT.position.y, w + 2, HINT.size.y), rest, ink, "small", HORIZONTAL_ALIGNMENT_LEFT, false, shadow)
		x += w + HINT_GAP
	_way_out = Rect2(x, HINT.position.y - 3, key_w, 18)
	card(parent, _way_out, Color.WHITE, KEY_SHADE, KEY_EDGE)
	text(parent, source + ":out", Rect2(x + 7, HINT.position.y, key_w - 14, HINT.size.y), last, INK, "small", HORIZONTAL_ALIGNMENT_CENTER, false)

func lines_of(raw: String, wide: int, style: String = "normal") -> Array[String]:
	return EmeraldFontRef.wrap_lines(TextTokensRef.resolve(raw, _cache_dir), wide, style, _cache_dir, _no_rom)

func width_of(raw: String, style: String = "normal") -> int:
	return EmeraldFontRef.measure_text(TextTokensRef.resolve(raw, _cache_dir), style, _cache_dir, _no_rom)

## Draws words in a box and keeps how much room they took. Returns the height of their lines.
func text(parent: Node, source: String, rect: Rect2, raw: String, ink: Color = INK, style: String = "normal", align: int = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = true, shadow: Color = INK_SHADOW) -> int:
	var words := TextTokensRef.resolve(raw, _cache_dir)
	var wide := maxi(1, int(rect.size.x))
	var lines: Array[String] = []
	if wrap:
		lines = EmeraldFontRef.wrap_lines(words, wide, style, _cache_dir, _no_rom)
	else:
		lines.append(words)
	var widest := 0
	for ln in lines:
		widest = maxi(widest, EmeraldFontRef.measure_text(ln, style, _cache_dir, _no_rom))
	var step := SMALL_LINE if style == "small" else LINE
	var tall := (lines.size() - 1) * step + (12 if style == "small" else 14)
	_text_audit.append({
		"source": source, "text": words, "style": style, "box_w": wide, "box_h": int(rect.size.y),
		"measured_w": widest, "measured_h": tall, "line_count": lines.size(),
		"overflow_w": widest > wide, "overflow_h": rect.size.y > 0.0 and tall > int(rect.size.y),
	})
	if not words.is_empty():
		var key := "%s|%s|%s|%s|%d|%d" % ["\n".join(lines), style, ink.to_html(), shadow.to_html(), wide, align]
		if not _drawn.has(key):
			if _drawn.size() > 600:
				_drawn.clear()
			_drawn[key] = EmeraldFontRef.render_text_texture("\n".join(lines), ink, shadow, style, wide, step, align, _cache_dir, _no_rom)
		var r := Kit.picture(parent, _drawn[key] as Texture2D, rect.position)
		r.set_meta("text", words)
	return lines.size() * step
