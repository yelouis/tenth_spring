class_name LampLights
extends CanvasLayer

## game/world/interior/lamp_lights.gd — the lamps of a dark tunnel (Decision 168).
## A dark floor may carry "lights": {"gate": "lights", "flicker": [1], "dead": [3], "eyes": [[x, y], ...], "glow": [[x, y], ...]}. Its lamps are its
## int_tunnel_lamp pieces, top to bottom, and "flicker" and "dead" count them from 0. "glow" is light that comes in from outside, such as at a tunnel's mouth.
## A floor that wakes stretch by stretch has "stretches": [{"gate": "...", "to_row": 7}, ...] in place of "gate", from the top down.
## - Until the gate is open the floor is as dark as before, and one thing shows through the dark: the red bulb on the switch box.
## - Once the lever is thrown the lamps come on one after another, from the lever outwards, and they stay on for good: the gate is saved like any other.
## - Lit, the tunnel is warm under the lamps and cold between them. A lamp or two flickers, one is dead, and eyes open in the dark places and shut when you come near.
const LampLightShader := preload("res://world/shaders/lamp_light.gdshader")
const DEFAULT_GATE := "lights"
const LAMP_STAMP := "int_tunnel_lamp"
const BOX_STAMP := "int_switch_box"
const LAMP_ON_PATH := "interiors/int_tunnel_lamp_on.png"
const BOX_ON_PATH := "interiors/int_switch_box_on.png"
const MAX_LAMPS: int = 12
const ALL_ROWS: int = 9999
const TILE_PX: float = 32.0
const POOL_RADIUS_PX: float = 300.0
const GLOW_RADIUS_PX: float = 250.0
const BOX_RADIUS_PX: float = 170.0
const LAMP_STEP_SEC: float = 0.26
const DIP_EVERY_SEC: float = 23.0
const DIP_SEC: float = 0.7
const EYES_FAR_TILES: float = 8.5
const EYES_NEAR_TILES: float = 3.6

var _view: Node2D = null
var _lamps: Array[Dictionary] = [] # {"pos": Vector2 (world px), "kind": String, "sprite": Sprite2D, "on_at": float}
var _boxes: Array[Sprite2D] = []
var _bulbs: Array[Node2D] = []
var _eyes: Array[Dictionary] = []
var _rect: ColorRect = null
var _marks: CanvasLayer = null
var _time: float = 0.0
var _lit_row: int = -1
var _glows: Array[Vector2] = []
var _tremble: bool = false

static func has_lights(fd: Dictionary) -> bool:
	return fd.get("lights", null) is Dictionary and not (fd["lights"] as Dictionary).is_empty()

## The last row whose lamps burn, or -1 while none do.
static func lit_to_row(fd: Dictionary, open_gates: Dictionary) -> int:
	if not has_lights(fd):
		return -1
	var l: Dictionary = fd["lights"]
	if not (l.get("stretches") is Array):
		return ALL_ROWS if open_gates.has(str(l.get("gate", DEFAULT_GATE))) else -1
	var row := -1
	for s_v in l["stretches"] as Array:
		if not open_gates.has(str((s_v as Dictionary).get("gate", ""))):
			break
		row = int((s_v as Dictionary).get("to_row", row))
	return row

static func is_lit(fd: Dictionary, open_gates: Dictionary) -> bool:
	return lit_to_row(fd, open_gates) >= 0

## How strongly a lamp burns at a moment. The same lamp at the same moment always gives the same answer.
static func strength_at(kind: String, index: int, t: float, tremble: bool = false) -> float:
	if kind == "dead":
		return 0.0
	var beat := int(floor(t * 14.0))
	var h := absi(int((beat * 7919 + index * 104729) % 97))
	if kind == "flicker":
		var phase := fposmod(t + float(index) * 1.7, 6.0)
		if phase > 4.4:
			return 0.12 if h % 5 < 2 else (0.55 if h % 5 == 2 else 0.95)
	if tremble:
		return 0.55 + 0.35 * float(h) / 96.0
	var dip := fposmod(t, DIP_EVERY_SEC)
	if t >= DIP_EVERY_SEC and dip < DIP_SEC:
		return 0.25 if h % 3 == 0 else 0.6
	return 1.0

func setup(view: Node2D, fd: Dictionary, lit_row: int, tremble: bool) -> void:
	_view = view
	_tremble = tremble
	layer = 5
	var l: Dictionary = fd.get("lights", {}) as Dictionary
	var flicker: Array = l.get("flicker", []) if l.get("flicker") is Array else []
	var dead: Array = l.get("dead", []) if l.get("dead") is Array else []
	var n := 0
	for sp_v in view.call("get_stamp_sprites", LAMP_STAMP) as Array:
		var row: Dictionary = sp_v
		var at: Vector2i = row["at"]
		var kind := "dead" if _has_int(dead, n) else ("flicker" if _has_int(flicker, n) else "steady")
		_lamps.append({"row": at.y + 2, "pos": Vector2((float(at.x) + 0.5) * TILE_PX, (float(at.y) + 1.9) * TILE_PX), "kind": kind, "sprite": row["sprite"], "on_at": 0.0, "shown_on": false})
		n += 1
	for sp_v in view.call("get_stamp_sprites", BOX_STAMP) as Array:
		_boxes.append((sp_v as Dictionary)["sprite"] as Sprite2D)
	for g_v in (l.get("glow", []) if l.get("glow") is Array else []) as Array:
		_glows.append(Vector2(float((g_v as Array)[0]) + 0.5, float((g_v as Array)[1]) + 0.5) * TILE_PX)
	_rect = ColorRect.new()
	_rect.name = "LampLightRect"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = LampLightShader
	_rect.material = mat
	add_child(_rect)
	_marks = CanvasLayer.new()
	_marks.name = "LampMarks"
	_marks.layer = 6
	_marks.follow_viewport_enabled = true
	add_child(_marks)
	for bx in _boxes:
		_bulbs.append(_make_bulb(bx))
	for e_v in (l.get("eyes", []) if l.get("eyes") is Array else []) as Array:
		if e_v is Array and (e_v as Array).size() >= 2:
			_eyes.append(_make_eyes(Vector2i(int((e_v as Array)[0]), int((e_v as Array)[1])), _eyes.size()))
	_apply(lit_row)

static func _has_int(arr: Array, n: int) -> bool:
	for v in arr:
		if int(v) == n:
			return true
	return false

func _dot(parent: Node, at: Vector2, size_px: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = at
	r.size = size_px
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

## The small red bulb on the switch box, with its own faint glow: the one thing that shows in the dark.
func _make_bulb(box: Sprite2D) -> Node2D:
	var nd := Node2D.new()
	nd.position = box.position + Vector2(22.0, 8.0) * 2.0
	for g in [[6.0, 0.10], [4.0, 0.16], [2.5, 0.26]]:
		var r := float(g[0]) * 2.0
		_dot(nd, Vector2(-r, -r * 0.5), Vector2(r * 2.0, r), Color(0.95, 0.16, 0.12, float(g[1])))
		_dot(nd, Vector2(-r * 0.5, -r), Vector2(r, r * 2.0), Color(0.95, 0.16, 0.12, float(g[1])))
	_dot(nd, Vector2(-2.0, -2.0), Vector2(4.0, 4.0), Color8(248, 72, 56))
	_marks.add_child(nd)
	return nd

func _make_eyes(at: Vector2i, n: int) -> Dictionary:
	var nd := Node2D.new()
	nd.position = Vector2(float(at.x) * TILE_PX, float(at.y) * TILE_PX)
	for ex in [8.0, 20.0]:
		_dot(nd, Vector2(ex, 12.0), Vector2(4.0, 4.0), Color8(248, 216, 120))
		_dot(nd, Vector2(ex + (2.0 if ex < 12.0 else 0.0), 12.0), Vector2(2.0, 4.0), Color8(200, 72, 48))
	nd.visible = false
	_marks.add_child(nd)
	return {"node": nd, "tile": at, "n": n}

func is_on() -> bool:
	return _lit_row >= 0

func lamp_count() -> int:
	return _lamps.size()

func lamps_burning() -> int:
	var c := 0
	for i in range(_lamps.size()):
		if _lamp_strength(i) > 0.0:
			c += 1
	return c

func _apply(lit_row: int) -> void:
	_lit_row = lit_row
	_rect.visible = is_on()
	for b in _bulbs:
		b.visible = not is_on()
	if is_on():
		for bx in _boxes:
			_set_tex(bx, BOX_ON_PATH)
	_update()

func _set_tex(sp: Sprite2D, rel_path: String) -> void:
	var tex: Texture2D = _view.call("_load_stamp_texture", rel_path) as Texture2D
	if tex != null and is_instance_valid(sp):
		sp.texture = tex

## The lever is thrown: every lamp down to this row comes on in its turn, the nearest first.
func light_up(from_tile: Vector2i, lit_row: int) -> void:
	if lit_row <= _lit_row:
		return
	var before := _lit_row
	_time = 0.0
	for lm in _lamps:
		lm["on_at"] = 0.0
	var order: Array = range(_lamps.size()).filter(func(i: int) -> bool: return int(_lamps[i]["row"]) > before)
	var from := Vector2(from_tile) * TILE_PX
	order.sort_custom(func(a, b): return from.distance_to(_lamps[a]["pos"]) < from.distance_to(_lamps[b]["pos"]))
	for i in range(order.size()):
		_lamps[order[i]]["on_at"] = 0.35 + float(i) * LAMP_STEP_SEC
	_apply(lit_row)

func _lamp_strength(i: int) -> float:
	var lm: Dictionary = _lamps[i]
	return 0.0 if (int(lm["row"]) > _lit_row or _time < float(lm["on_at"])) else strength_at(str(lm["kind"]), i, _time, _tremble)

static func _add_pool(rows: Array[Vector4], c: Vector2, r: float, s: float, vp: Vector2) -> void:
	if s > 0.0 and rows.size() < MAX_LAMPS and c.x > -r and c.x < vp.x + r and c.y > -r and c.y < vp.y + r:
		rows.append(Vector4(c.x, c.y, r, s))

func _process(delta: float) -> void:
	_time += delta
	_update()

func _update() -> void:
	if _view == null or not is_instance_valid(_view):
		return
	var vp: Vector2 = _view.call("_effective_viewport_size")
	var cam: Camera2D = _view.get("_camera") as Camera2D
	var zoom := cam.zoom.x if cam != null else 1.0
	var cam_pos := cam.position if cam != null else vp * 0.5
	var origin := vp * 0.5 - cam_pos * zoom
	var pl := Vector2(-9999.0, -9999.0)
	if _view.call("get_player_walker") != null:
		pl = _view.call("get_player_sprite_screen_center")
	if is_on():
		var rows: Array[Vector4] = []
		for i in range(_lamps.size()):
			var s := _lamp_strength(i)
			var lm: Dictionary = _lamps[i]
			if (s > 0.3) != bool(lm["shown_on"]):
				lm["shown_on"] = s > 0.3
				_set_tex(lm["sprite"] as Sprite2D, LAMP_ON_PATH if s > 0.3 else "interiors/%s.png" % LAMP_STAMP)
			_add_pool(rows, origin + (lm["pos"] as Vector2) * zoom, POOL_RADIUS_PX * zoom * 0.5, s, vp)
		for g in _glows:
			_add_pool(rows, origin + g * zoom, GLOW_RADIUS_PX * zoom * 0.5, 0.8, vp)
		for bx in _boxes:
			_add_pool(rows, origin + (bx.position + Vector2(32.0, 56.0)) * zoom, BOX_RADIUS_PX * zoom * 0.5, 0.7, vp)
		var m := _rect.material as ShaderMaterial
		m.set_shader_parameter("viewport_size_px", vp)
		m.set_shader_parameter("world_offset_px", Vector2(fposmod(origin.x, 2.0 * zoom), fposmod(origin.y, 2.0 * zoom)))
		m.set_shader_parameter("game_px", 2.0 * zoom)
		m.set_shader_parameter("player_px", pl)
		m.set_shader_parameter("dark_below_px", 99999.0 if _lit_row >= ALL_ROWS else origin.y + float(_lit_row + 1) * TILE_PX * zoom)
		m.set_shader_parameter("lamp_count", rows.size())
		while rows.size() < MAX_LAMPS:
			rows.append(Vector4.ZERO)
		m.set_shader_parameter("lamps", rows)
	else:
		for b in _bulbs:
			b.modulate.a = 1.0 if fposmod(_time, 1.6) < 1.1 else 0.35
	for e in _eyes:
		var ec := Vector2((e["tile"] as Vector2i)) * TILE_PX + Vector2(16.0, 16.0)
		var d := (origin + ec * zoom).distance_to(pl) / (TILE_PX * zoom)
		var beat := fposmod(_time + float(int(e["n"])) * 2.3, 5.2)
		(e["node"] as Node2D).visible = d < EYES_FAR_TILES and d > EYES_NEAR_TILES and beat > 0.9 and not (beat > 3.1 and beat < 3.25)
