extends Node

## game/tests/caricature_wear_test.gd — broken pavement in every city (Decision 188, Item 274), and the old streets' pictures (Decision 197, Item 289)
## Contract: docs/design_neighbourhoods_and_caricature.md §5.10.

const StreetWear := preload("res://world/caricature/street_wear.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const MapViewScene := preload("res://world/map_view.tscn")

const PX := StreetWear.TILE_PX
const CELL := StreetWear.CELL
const STONE: Array[String] = ["crack", "seam", "slabs", "hole"]
const OLD: Array[String] = ["old_bricks", "old_wildflowers", "old_puddle", "old_chips", "old_drain", "old_roots"]


func _fail(msg: String) -> bool:
	push_error("caricature_wear_test: " + msg)
	return false


func run_test() -> bool:
	Neighbourhoods.set_config_path_for_tests("")
	return _pieces() and _lawn() and _cities() and _on_screen()


## Every piece is on the sheet, is drawn, and keeps inside its own box; every kind the rule asks for has some.
func _pieces() -> bool:
	var cfg := StreetWear.config()
	var pieces: Array = cfg["pieces"]
	var src := StreetWear.sheet()
	if src == null or pieces.size() < 40:
		return _fail("the sheet or its list is missing (%d pieces)" % pieces.size())
	var half := src.get_height() / 2
	var kinds: Dictionary = {}
	var taken: Dictionary = {}
	for p: Dictionary in pieces:
		var box := Rect2i(int(p["at"][0]) * PX, int(p["at"][1]) * PX, int(p["w"]) * PX, int(p["h"]) * PX)
		if not Rect2i(0, 0, src.get_width(), half).encloses(box):
			return _fail("%s lies off the sheet" % p["id"])
		for y in range(int(p["at"][1]), int(p["at"][1]) + int(p["h"])):
			for x in range(int(p["at"][0]), int(p["at"][0]) + int(p["w"])):
				if taken.has(Vector2i(x, y)):
					return _fail("%s lies over %s" % [p["id"], taken[Vector2i(x, y)]])
				taken[Vector2i(x, y)] = p["id"]
		var drawn := src.get_region(box).get_used_rect().size != Vector2i.ZERO
		var grown := src.get_region(Rect2i(box.position + Vector2i(0, half), box.size)).get_used_rect().size != Vector2i.ZERO
		if not drawn and not grown:
			return _fail("%s is empty" % p["id"])
		if grown and str(p["kind"]) in STONE:
			return _fail("%s is stone and has lawn in it" % p["id"])
		kinds["%s%d%d" % [p["kind"], int(p["w"]), int(p["h"])]] = true
	for id in OLD:
		var at := pieces.filter(func(p: Dictionary) -> bool: return str(p["id"]) == id)
		if at.size() != 1:
			return _fail("%d pictures are called %s" % [at.size(), id])
		var box := Rect2i(int(at[0]["at"][0]) * PX, int(at[0]["at"][1]) * PX + half, int(at[0]["w"]) * PX, int(at[0]["h"]) * PX)
		if not src.get_region(box).is_invisible():
			return _fail("the lawn grows through " + id)
	for want in ["crack11", "tuft11", "verge31", "creep_n11", "creep_e11", "creep_s11", "creep_w11"]:
		if not kinds.has(want):
			return _fail("no piece of kind " + want)
	for o: Dictionary in cfg["order"]:
		if not kinds.has("%s%d%d" % [o["kind"], int(o["w"]), int(o["h"])]):
			return _fail("the order asks for %s, and no piece is one" % str(o))
	return true


## The grass in a street is the map's own lawn, whatever that looks like; the stone keeps its colours.
func _lawn() -> bool:
	var red := Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	red.fill(Color(1, 0, 0))
	var out := StreetWear.dressed(red)
	var src := StreetWear.sheet()
	var half := src.get_height() / 2
	var grown := 0
	for y in half:
		for x in src.get_width():
			var over := src.get_pixel(x, y).a > 0.5
			var under := src.get_pixel(x, y + half).a > 0.5
			var got := out.get_pixel(x, y)
			if over and not got.is_equal_approx(src.get_pixel(x, y)):
				return _fail("a drawn pixel changed colour at (%d, %d)" % [x, y])
			if under and not over:
				grown += 1
				if not got.is_equal_approx(Color(1, 0, 0)):
					return _fail("the lawn isn't the map's own at (%d, %d)" % [x, y])
			if not over and not under and got.a > 0.0:
				return _fail("something is drawn where nothing should be, at (%d, %d)" % [x, y])
	return true if grown > 2000 else _fail("hardly any lawn on the sheet: %d pixels" % grown)


## Every map of every city: wear only on open paving, clear of doors, people and signs, stone never on a dirt path, the same every time,
## and enough of it that no district is swept clean and no street is buried.
func _cities() -> bool:
	var pieces: Array = StreetWear.config()["pieces"]
	var cells := 0
	var spent := 0
	var drawing := 0
	var lawn := Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	lawn.fill(Color(0, 1, 0))
	var dressed := StreetWear.dressed(lawn)
	for pid in Neighbourhoods.city_ids():
		if not Neighbourhoods.is_ready(pid):
			continue
		var worst := 1.0
		var camp_share := 0.0
		var seen: Dictionary = {}
		for area: Dictionary in Neighbourhoods.areas_of(pid):
			var id := str(area.get("id", ""))
			var c: Dictionary = CaricatureMap.compile(area, CaricatureMap.load_map(CaricatureMap.resolve_map_path(str(area.get("map", "")))))
			if not bool(c.get("ok", false)):
				return _fail("%s doesn't compile" % id)
			var w := int(c["w"])
			var h := int(c["h"])
			var cls: PackedByteArray = c["class"]
			var solid: PackedByteArray = c["solid_mask"]
			var keep: Dictionary = {}
			for d: Dictionary in c["doors"]:
				keep[Vector2i(int(d["x"]), int(d["y"]) + 1)] = "a doorstep"
			for p: Dictionary in c["people"]:
				keep[Vector2i(int(p["x"]), int(p["y"]))] = "a person"
			for f: Dictionary in c["fixtures"]:
				for y in int(f["h"]):
					for x in int(f["w"]):
						keep[Vector2i(int(f["x"]) + x, int(f["y"]) + y)] = str(f["kind"])
			var paved := 0
			for v in cls:
				if v in StreetWear.PAVED:
					paved += 1
			var worn: Dictionary = {}
			var old_at: Dictionary = {}
			for cy in range(0, h, CELL):
				for cx in range(0, w, CELL):
					var t0 := Time.get_ticks_usec()
					var laid := StreetWear.for_cell(c, area, cx, cy, cx, cy)
					var t1 := Time.get_ticks_usec()
					var _img := StreetWear.picture(laid, dressed)
					spent += t1 - t0
					drawing += Time.get_ticks_usec() - t1
					cells += 1
					if cells % 40 == 1 and laid != StreetWear.for_cell(c, area, cx, cy, cx, cy):
						return _fail("%s: the same cell came out differently the second time" % id)
					var rims: Dictionary = {}
					var olds := 0
					var rooted := 0
					for r in laid:
						var p: Dictionary = pieces[int(r["piece"])]
						if str(p["id"]) in OLD:
							seen[p["id"]] = int(seen.get(p["id"], 0)) + 1
							if str(p["kind"]) == "old":
								olds += 1
								old_at[Vector2i(cx, cy)] = p["id"]
								if p["id"] in [old_at.get(Vector2i(cx - CELL, cy)), old_at.get(Vector2i(cx, cy - CELL))]:
									return _fail("%s: %s again, right beside the cell at (%d, %d)" % [id, p["id"], cx, cy])
							else:
								rooted += 1
								var trunk := Vector2i(cx + int(r["x"]) + (0 if bool(r["flip"]) else 3), cy + int(r["y"]) - 1)
								if trunk.y < 0 or cls[trunk.y * w + trunk.x] != TileSynth2.TILE_TREE:
									return _fail("%s: roots without a tree, under %s" % [id, str(trunk)])
							if olds > 1 or rooted > 1:
								return _fail("%s: two old streets, or two rooted trees, in one cell at (%d, %d)" % [id, cx, cy])
						if str(p["kind"]).begins_with("creep"):
							var on := Vector2i(int(r["x"]), int(r["y"]))
							rims[on] = int(rims.get(on, 0)) + 1
							if int(rims[on]) > 2:
								return _fail("%s: the lawn swallows a tile of path at %s" % [id, str(on + Vector2i(cx, cy))])
						for y in int(p["h"]):
							for x in int(p["w"]):
								if int(r["x"]) + x >= CELL or int(r["y"]) + y >= CELL:
									return _fail("%s: %s runs out of its cell" % [id, p["id"]])
								var at := Vector2i(cx + int(r["x"]) + x, cy + int(r["y"]) + y)
								var here := cls[at.y * w + at.x]
								if not here in StreetWear.PAVED or solid[at.y * w + at.x] != 0:
									return _fail("%s: %s lies at %s, which isn't open paving" % [id, p["id"], str(at)])
								if keep.has(at):
									return _fail("%s: %s lies on %s at %s" % [id, p["id"], keep[at], str(at)])
								if here == TileSynth2.TILE_PATH and (str(p["kind"]) in STONE or (str(p["id"]) in OLD and str(p["id"]) != "old_puddle")):
									return _fail("%s: %s breaks a dirt path at %s" % [id, p["id"], str(at)])
								if not str(p["kind"]).begins_with("creep"):           # a lawn's own rim isn't counted: a park path has two of them
									worn[at] = true
			if paved < 200:
				continue
			var share := float(worn.size()) / float(paved)
			if id.begins_with("camp:"):
				camp_share = share
			else:
				worst = minf(worst, share)
			if share > 0.45:
				return _fail("%s is buried: %.2f of its streets are worn" % [id, share])
			print("[STREET WEAR] %s paved=%d worn=%.2f" % [id, paved, share])
		print("[OLD STREETS] %s %s" % [pid, str(seen)])
		if seen.size() < 3:                                            # a city of dirt paths has few of them, and a paved one has all six
			return _fail("%s shows only %s" % [pid, str(seen.keys())])
		if worst < 0.12:
			return _fail("%s has a district that looks swept: %.2f of its streets are worn" % [pid, worst])
		if camp_share >= worst:
			return _fail("%s: the camp (%.2f) is no better kept than its districts (%.2f)" % [pid, camp_share, worst])
	var each := float(spent) / 1000.0 / float(maxi(1, cells))
	var paint := float(drawing) / 1000.0 / float(maxi(1, cells))
	print("[STREET WEAR] cells=%d lay_ms=%.2f draw_ms=%.2f" % [cells, each, paint])
	return true if each < 25.0 and paint < 12.0 else _fail("a cell takes %.1f ms to lay and %.1f to draw" % [each, paint])


## The map view draws it: one picture a cell, on the ground, under people and buildings, and gone with the cell.
func _on_screen() -> bool:
	var mv: Node = MapViewScene.instantiate()
	mv.call("set_screenshot_options", true)
	add_child(mv)
	var layer := mv.get_node("StampBaseLayer") as Node2D
	var before := layer.get_child_count()
	var tiles := PackedByteArray()
	tiles.resize(CELL * CELL * 3)
	var item := {"buf": tiles, "reveal_state": 2, "wear": [{"piece": 0, "x": 4, "y": 6, "flip": false}], "signs": []}
	mv.set("_is_caricature_place", true)
	mv.call("_render_cell_stamps", 0, 0, item)
	var ok := true
	if layer.get_child_count() != before + 1:
		ok = _fail("one worn cell drew %d pictures" % (layer.get_child_count() - before))
	else:
		var sp := layer.get_child(before) as Sprite2D
		var img := sp.texture.get_image()
		if sp.z_index != -1 or sp.scale != Vector2(2, 2) or img.get_size() != Vector2i(CELL * PX, CELL * PX):
			ok = _fail("the picture lies wrong: z %d, scale %s, size %s" % [sp.z_index, str(sp.scale), str(img.get_size())])
		elif not Rect2i(4 * PX, 6 * PX, PX, PX).encloses(img.get_used_rect()) or img.get_used_rect().size == Vector2i.ZERO:
			ok = _fail("the crack isn't on its own tile: %s" % str(img.get_used_rect()))
	if ok:
		item["wear"] = []
		mv.call("_render_cell_stamps", 0, 0, item)
		for i in range(before, layer.get_child_count()):
			if not layer.get_child(i).is_queued_for_deletion():
				ok = _fail("a sound street still shows its old cracks")
	mv.queue_free()
	return ok
