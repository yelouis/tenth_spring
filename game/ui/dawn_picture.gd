class_name DawnPicture
extends Control

## game/ui/dawn_picture.gd — the title's living picture: a hill at first light, great places standing in the fog, one lamp still burning (Decision 170)
## 240 x 160 game pixels. Seven layers of Tenth Spring's own art; the walker and the Pokémon beside them come from the player's own ROM.
## The opening talk uses the same picture under heavier fog (set_mood).

const Kit := preload("res://ui/screen_kit.gd")
const PlayerSprites := preload("res://world/player_sprites.gd")

const FOG_WIDTH := 256
const PETALS := 14
const PETAL := [Color8(248, 176, 200), Color8(248, 216, 224), Color8(216, 128, 168)]
const LAMP_GLASS := Rect2(77, 91, 7, 10)
const PARTNER_AT: Array[Vector2] = [Vector2(98, 118), Vector2(48, 119)]

var mood := "dawn"                 # "dawn", "fog" (the winter it came), "dark" (the lights gone out)
var lamp_lit := true
var _clock := 0.0
var _fog: Array[Dictionary] = []   # {"nodes": [a, b], "speed": px a second, "y": int}
var _petals: Array[Dictionary] = []
var _far: TextureRect
var _near: TextureRect
var _hill: TextureRect
var _tree: TextureRect
var _shade: ColorRect
var _veil: Control
var _walker: TextureRect
var _partners: Array[TextureRect] = []
var _petal_layer: Control
var _lamp: ColorRect
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	name = "DawnPicture"
	size = Kit.CANVAS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _ready() -> void:
	Kit.picture(self, Kit.own_picture("title_sky.png"), Vector2.ZERO, Vector2.ZERO, "Sky")
	_far = Kit.picture(self, Kit.own_picture("title_far.png"), Vector2.ZERO, Vector2.ZERO, "Far")
	_add_fog("title_fog_1.png", 100, -3.0)
	_near = Kit.picture(self, Kit.own_picture("title_near.png"), Vector2.ZERO, Vector2.ZERO, "Near")
	_add_fog("title_fog_2.png", 118, 5.0)
	_shade = ColorRect.new()
	_shade.name = "Shade"
	_shade.size = Kit.CANVAS
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_hill = Kit.picture(self, Kit.own_picture("title_hill.png"), Vector2.ZERO, Vector2.ZERO, "Hill")
	_lamp = ColorRect.new()                       # laid over the glass while the lamp is out
	_lamp.name = "LampOut"
	_lamp.position = LAMP_GLASS.position
	_lamp.size = LAMP_GLASS.size
	_lamp.color = Color8(40, 40, 64)
	_lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lamp)
	_walker = Kit.picture(self, null, Vector2(84, 113), Vector2(16, 32), "Walker")
	for i in PARTNER_AT.size():
		_partners.append(Kit.picture(self, null, PARTNER_AT[i], Vector2(32, 32), "Partner%d" % (i + 1)))
	_tree = Kit.picture(self, Kit.own_picture("title_tree.png"), Vector2.ZERO, Vector2.ZERO, "Tree")
	_petal_layer = Control.new()
	_petal_layer.name = "Petals"
	_petal_layer.size = Kit.CANVAS
	_petal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_petal_layer.draw.connect(_draw_petals)
	add_child(_petal_layer)
	_veil = Control.new()                         # the grey winter fog in front of everything (the "fog" and "dark" moods)
	_veil.name = "Veil"
	_veil.size = Kit.CANVAS
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	_rng.seed = 10
	for i in PETALS:
		_petals.append({"x": _rng.randf_range(90.0, 250.0), "y": _rng.randf_range(-10.0, 150.0), "fall": _rng.randf_range(7.0, 13.0), "drift": _rng.randf_range(6.0, 12.0), "sway": _rng.randf_range(0.0, 6.28), "ink": i % 3})
	set_mood(mood)

func _add_fog(file: String, y: int, speed: float) -> void:
	var tex := Kit.own_picture(file)
	var a := Kit.picture(self, tex, Vector2(0, y))
	var b := Kit.picture(self, tex, Vector2(FOG_WIDTH, y))
	_fog.append({"nodes": [a, b], "speed": speed, "y": y, "x": 0.0})

## Who stands on the hill: the walker's own back, and up to two Pokémon beside them, as their small pictures.
func set_walker(sprite_index: int, partner_icons: Array, cache_dir: String, no_rom: bool, facing: String = "N") -> void:
	_walker.texture = PlayerSprites.resolve_texture(sprite_index, facing, "walk", "stand", no_rom, cache_dir)
	for i in _partners.size():
		_partners[i].texture = partner_icons[i] as Texture2D if i < partner_icons.size() else null

func hide_walker() -> void:
	_walker.texture = null
	for p in _partners:
		p.texture = null

func set_mood(new_mood: String) -> void:
	mood = new_mood
	lamp_lit = mood == "dawn"
	for ch in _veil.get_children():
		_veil.remove_child(ch)
		ch.queue_free()
	var grey := mood != "dawn"
	_shade.color = Color(0.0, 0.0, 0.0, 0.0) if not grey else (Color8(120, 120, 136, 150) if mood == "fog" else Color8(24, 24, 40, 214))
	_hill.modulate = Color.WHITE if not grey else (Color8(150, 150, 164) if mood == "fog" else Color8(72, 72, 100))
	_tree.visible = not grey
	_petal_layer.visible = not grey
	_lamp.visible = not lamp_lit
	if mood == "fog":
		var tex := Kit.own_picture("title_fog_1.png")
		for row in [[60, 0.0], [84, -90.0], [112, -30.0]]:
			for k in 2:
				var r := Kit.picture(_veil, tex, Vector2(float(row[1]) + FOG_WIDTH * k, float(row[0])))
				r.modulate = Color8(196, 196, 208, 200)
				r.set_meta("home", r.position.x)

func _process(delta: float) -> void:
	_clock += delta
	for f in _fog:
		f["x"] = fposmod(float(f["x"]) + float(f["speed"]) * delta * (1.0 if mood == "dawn" else 2.5), FOG_WIDTH)
		var x0 := roundf(float(f["x"]))
		(f["nodes"][0] as TextureRect).position.x = x0 - FOG_WIDTH
		(f["nodes"][1] as TextureRect).position.x = x0
	for ch in _veil.get_children():
		var r := ch as TextureRect
		r.position.x = roundf(fposmod(float(r.get_meta("home")) + _clock * 9.0 + FOG_WIDTH, FOG_WIDTH * 2.0) - FOG_WIDTH)
	if mood == "dawn":
		for i in _partners.size():                    # they shift from foot to foot, one after the other
			_partners[i].position = PARTNER_AT[i] - Vector2(0, int(_clock * 2.0 + float(i)) % 2)
		var beat := fposmod(_clock, 5.3)              # the lamp stutters twice, every five seconds or so
		var out := (beat > 4.60 and beat < 4.66) or (beat > 4.80 and beat < 4.84)
		if out == lamp_lit:
			lamp_lit = not out
			_lamp.visible = out
		for p in _petals:
			p["y"] = float(p["y"]) + float(p["fall"]) * delta
			p["x"] = float(p["x"]) - float(p["drift"]) * delta
			if float(p["y"]) > 156.0 or float(p["x"]) < -4.0:
				p["y"] = _rng.randf_range(-12.0, 30.0)
				p["x"] = _rng.randf_range(150.0, 250.0)
		_petal_layer.queue_redraw()

func _draw_petals() -> void:
	for p in _petals:
		var at := Vector2(roundf(float(p["x"]) + sin(_clock * 1.7 + float(p["sway"])) * 3.0), roundf(float(p["y"])))
		var wide := int(_clock * 3.0 + float(p["sway"])) % 2 == 0
		_petal_layer.draw_rect(Rect2(at, Vector2(2, 1) if wide else Vector2(1, 2)), PETAL[int(p["ink"])])
