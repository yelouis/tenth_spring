extends Control

# town_map_canvas.gd — the country map's picture: the land, clear round every open place and under fog elsewhere (Item 229)
# The two pictures and the marks are Tenth Spring's own (assets/original/ui, provenance.json); the letters are the game's.

const DIR := "res://assets/original/ui/"
const PICTURE := Vector2i(470, 240)      # art pixels
const FRAME := Rect2(10, 46, 940, 480)   # the opening the picture is seen through, on the 960 x 640 screen
const FAR := 2                           # screen pixels to an art pixel: the whole country fills the opening exactly
const NEAR := 4                          # and from close by: everything is twice as large and twice as far apart
const FILL_BG := Color8(24, 28, 40)
const FILL_BG_STRIPE := Color8(28, 32, 46)
const FILL_PANEL := Color8(18, 22, 34)
const EDGE_PANEL := Color8(110, 120, 150)
const PANELS: Array[Rect2] = [Rect2(8, 8, 944, 28), Rect2(8, 44, 944, 484), Rect2(8, 536, 944, 60), Rect2(8, 604, 944, 28)]
const HEAD := Rect2(0, 20, 32, 26)
const MARK_CELL := 17
const MARKS := {"city": 0, "city_done": 1, "city_soon": 2, "city_fog": 3, "park": 4, "park_done": 5, "park_soon": 6, "park_fog": 7, "cursor": 8}

var zoom := FAR
var view := FRAME                        # the part of the opening nothing covers
var origin := FRAME.position             # where the picture's top left corner lies on the screen
var marks: Array[Dictionary] = []        # {"at": Vector2i, "kind": String}, drawn in order
var names: Array[Dictionary] = []        # {"at": Vector2i, "tex": Texture2D}, written beside the marks from close by, the most wanted first
var cursor_at := Vector2i(-1, -1)
var links: Array[Vector2i] = []          # the places the cursor's place opens, and is opened by
var player_at := Vector2i(-1, -1)
var player_body: Texture2D = null        # the 32 x 64 standing frame; only its head is drawn
var _layer: Control = null
var _land: ImageTexture = null
var _marks_tex: ImageTexture = null
var _blink := 0.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks_tex = ImageTexture.create_from_image(load_picture("country_map_marks.png"))
	var opening := Control.new()
	opening.position = FRAME.position
	opening.size = FRAME.size
	opening.clip_contents = true
	opening.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(opening)
	move_child(opening, 0)
	_layer = Control.new()
	_layer.position = -FRAME.position        # so the layer draws in screen pixels
	_layer.size = Vector2(960, 640)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.draw.connect(_draw_map)
	opening.add_child(_layer)

func _process(delta: float) -> void:
	var before := int(_blink * 2.0) % 2
	_blink += delta
	if int(_blink * 2.0) % 2 != before:
		_layer.queue_redraw()

static func load_picture(file: String) -> Image:
	var img := Image.new()
	img.load_png_from_buffer(FileAccess.get_file_as_bytes(DIR + file))
	img.convert(Image.FORMAT_RGBA8)
	return img

## The land with every clearing laid on the fog. A clearing is a disc with a three-pixel checkered rim. With all places open the map is wholly clear.
static func compose_land(clearings: Array, all_open: bool) -> Image:
	var clear := load_picture("country_map.png")
	if all_open:
		return clear
	var land := load_picture("country_map_fog.png")
	var mask := Image.create(clear.get_width(), clear.get_height(), false, Image.FORMAT_RGBA8)
	for c in clearings:
		var x := int(c[0])
		var y := int(c[1])
		var r := int(c[2])
		for dy in range(-r, r + 1):
			var full := int(sqrt(maxf(0.0, (r - 3) * (r - 3) - dy * dy))) if absi(dy) <= r - 3 else -1
			if full >= 0:
				mask.fill_rect(Rect2i(x - full, y + dy, full * 2 + 1, 1), Color.WHITE)
			for dx in range(full + 1, int(sqrt(float(r * r - dy * dy))) + 1):
				for px in [x - dx, x + dx]:
					if (px + y + dy) % 2 == 0 and Rect2i(Vector2i.ZERO, mask.get_size()).has_point(Vector2i(px, y + dy)):
						mask.set_pixel(px, y + dy, Color.WHITE)
	land.blit_rect_mask(clear, mask, Rect2i(Vector2i.ZERO, clear.get_size()), Vector2i.ZERO)
	return land

func show_map(clearings: Array, all_open: bool, new_marks: Array[Dictionary]) -> void:
	_land = ImageTexture.create_from_image(compose_land(clearings, all_open))
	marks = new_marks
	_layer.queue_redraw()

func set_cursor(at: Vector2i, link_ends: Array[Vector2i], new_names: Array[Dictionary]) -> void:
	cursor_at = at
	links = link_ends
	names = new_names
	_blink = 0.0
	_layer.queue_redraw()

func set_player(at: Vector2i, body: Texture2D) -> void:
	player_at = at
	player_body = body
	_layer.queue_redraw()

## Looks at the picture `new_zoom` times enlarged through `free`, with its top left corner as near `top_left` as leaves no bare edge.
func set_view(new_zoom: int, free: Rect2, top_left: Vector2) -> void:
	zoom = new_zoom
	view = free
	var least := view.end - Vector2(PICTURE * zoom)
	origin = Vector2(clampf(top_left.x, minf(least.x, view.position.x), view.position.x), clampf(top_left.y, minf(least.y, view.position.y), view.position.y)).round()
	_layer.queue_redraw()

func set_view_on(at: Vector2i, new_zoom: int, free: Rect2) -> void:
	set_view(new_zoom, free, free.get_center() - Vector2(at * new_zoom))

func mark_texture(kind: String) -> AtlasTexture:
	var t := AtlasTexture.new()
	t.atlas = _marks_tex
	t.region = Rect2(int(MARKS[kind]) * MARK_CELL, 0, MARK_CELL, MARK_CELL)
	return t

## The screen position of an art pixel's middle.
func to_screen(at: Vector2i) -> Vector2:
	return origin + Vector2(at * zoom) + Vector2(zoom, zoom) / 2.0

func _draw_mark(kind: String, at: Vector2i, grow: int = 0) -> void:
	var side := float(MARK_CELL * zoom + grow * 2)
	_layer.draw_texture_rect_region(_marks_tex, Rect2(to_screen(at) - Vector2(side, side) / 2.0, Vector2(side, side)), Rect2(int(MARKS[kind]) * MARK_CELL, 0, MARK_CELL, MARK_CELL))

## A dotted road between two linked places: dots two art pixels across with a dark edge, six apart.
func _draw_link(a: Vector2i, b: Vector2i) -> void:
	var p := to_screen(a)
	var q := to_screen(b)
	var n := int(p.distance_to(q) / (6.0 * zoom))
	var dot := Vector2(zoom, zoom)
	for k in range(1, n):
		var at := origin + ((p.lerp(q, float(k) / n) - origin) / zoom).round() * zoom
		_layer.draw_rect(Rect2(at - dot * 2.0, dot * 4.0), Color8(40, 40, 56))
		_layer.draw_rect(Rect2(at - dot, dot * 2.0), Color8(248, 248, 248))

## A name stands right of its mark, else left of it, below it or above it; one that would cover a mark or another name is left out.
func _draw_names() -> void:
	var taken: Array[Rect2] = []
	for m in marks:
		taken.append(Rect2(to_screen(m["at"]) - Vector2(20, 20), Vector2(40, 40)))
	for n in names:
		var tex: Texture2D = n["tex"]
		var s := tex.get_size() + Vector2(10, 6)
		var c := to_screen(n["at"])
		for off in [Vector2(24, -s.y / 2.0), Vector2(-24 - s.x, -s.y / 2.0), Vector2(-s.x / 2.0, 24), Vector2(-s.x / 2.0, -24 - s.y)]:
			var r := Rect2((c + off).round(), s)
			if view.grow(-4).encloses(r) and not taken.any(func(t: Rect2) -> bool: return t.intersects(r)):
				_layer.draw_rect(r, EDGE_PANEL)
				_layer.draw_rect(r.grow(-1), FILL_PANEL)
				_layer.draw_texture(tex, r.position + Vector2(5, 3))
				taken.append(r)
				break

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), FILL_BG)
	for y in range(0, int(size.y), 8):
		draw_rect(Rect2(0, y, size.x, 4), FILL_BG_STRIPE)
	for p in PANELS:
		draw_rect(p, EDGE_PANEL)
		draw_rect(p.grow(-2), FILL_PANEL)

func _draw_map() -> void:
	if _land != null:
		_layer.draw_texture_rect(_land, Rect2(origin, Vector2(PICTURE * zoom)), false)
	for end in links:
		_draw_link(cursor_at, end)
	for m in marks:
		_draw_mark(str(m["kind"]), m["at"])
	var beat := int(_blink * 2.0) % 2
	if player_body != null and player_at.x >= 0 and beat == 0:      # it blinks, so the mark under it can be seen
		var k := zoom / 2.0
		_layer.draw_texture_rect_region(player_body, Rect2(to_screen(player_at) + Vector2(-16, -13) * k, HEAD.size * k), HEAD)
	if cursor_at.x >= 0:
		_draw_mark("cursor", cursor_at, -zoom * beat)
	if zoom == NEAR:
		_draw_names()
