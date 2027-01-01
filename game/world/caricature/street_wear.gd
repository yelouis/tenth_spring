class_name StreetWear
extends RefCounted

## game/world/caricature/street_wear.gd — broken pavement (Decision 188, Item 274).
## Ten years with nobody mending the streets: cracks, slabs worked loose, potholes, and grass that has come up through all of it.
## Contract: docs/design_neighbourhoods_and_caricature.md §5.10.
##
## Wear is ground. It's laid by a rule on whatever a map paves, so no map file names it and a new city has it on its first day.
## Nothing here is solid, holds anything or can be talked to: the checker, the walker and the finds never hear of it.
## One 32×32 cell is laid at a time from the compiled map alone, so the worker thread can do it, and the same cell always comes out the same.

const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")

const SHEET_PATH := "res://assets/original/terrain/street_wear.png"
const LIST_PATH := "res://config/street_wear.json"
const OLD_SHEET_PATH := "res://assets/original/terrain/old_streets.png"   # six drawn pictures (Decision 197, Item 289), joined on under the sheet's drawn half
const OLD_LIST_PATH := "res://config/old_streets.json"
const TILE_PX := 16                                                  # the sheet's pixels a tile
const CELL := 32
const WORN_STEP := 9.0                                               # tiles from one worn place to the next
const LAWN: Array[int] = [TileSynth2.TILE_GRASS, TileSynth2.TILE_TALL_GRASS, TileSynth2.TILE_FLOWERS]
const SIDES: Array = [["n", 0, -1], ["e", 1, 0], ["s", 0, 1], ["w", -1, 0]]
const PAVED: Array[int] = [TileSynth2.TILE_PLAZA, TileSynth2.TILE_ROAD, TileSynth2.TILE_PATH]

static var _list: Dictionary = {}
static var _sheet: Image = null
static var _lock := Mutex.new()

static func config() -> Dictionary:
	_lock.lock()
	if _list.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST_PATH))
		var list: Dictionary = parsed if parsed is Dictionary else {"pieces": [], "amount": {}}
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(OLD_LIST_PATH))
		if old is Dictionary:
			list["old_share"] = old["old_share"]
			list["root_share"] = old["root_share"]
			(list["pieces"] as Array).append_array(old["pieces"] as Array)
		_list = list
	_lock.unlock()
	return _list

## Every piece on one sheet: what is drawn in its upper half, where the lawn grows through it in its lower half. Nothing grows through the old streets' pictures.
static func sheet() -> Image:
	if _sheet == null:
		var wear := _picture_from(SHEET_PATH)
		var old := _picture_from(OLD_SHEET_PATH)
		if wear != null and old != null:
			var w := wear.get_width()
			var half := wear.get_height() / 2
			_sheet = Image.create(w, 2 * (half + old.get_height()), false, Image.FORMAT_RGBA8)
			_sheet.blit_rect(wear, Rect2i(0, 0, w, half), Vector2i.ZERO)
			_sheet.blit_rect(old, Rect2i(Vector2i.ZERO, old.get_size()), Vector2i(0, half))
			_sheet.blit_rect(wear, Rect2i(0, half, w, half), Vector2i(0, half + old.get_height()))
	return _sheet

static func _picture_from(path: String) -> Image:
	var tex := load(path) as Texture2D
	if tex == null:
		return null
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img

## How worn a place is: a camp is swept every day, and a district is worse the further it lies from one.
static func amount(area: Dictionary) -> float:
	var table: Dictionary = config().get("amount", {})
	var key := "camp" if str(area.get("id", "")).begins_with("camp:") or str(area.get("kind", "")) == "camp" else str(area.get("ruin_level", "near"))
	return float(table.get(key, table.get("near", 1.0)))

## The tiles of one cell that may take wear, 1 a tile: paved, with nothing standing, lying or waiting on them.
static func open_tiles(compiled: Dictionary, base_x: int, base_y: int) -> PackedByteArray:
	var w := int(compiled["w"])
	var h := int(compiled["h"])
	var cls: PackedByteArray = compiled["class"]
	var solid: PackedByteArray = compiled.get("solid_mask", PackedByteArray())
	var open := PackedByteArray()
	open.resize(CELL * CELL)
	for ty in CELL:
		var y := base_y + ty
		if y < 0 or y >= h:
			continue
		for tx in CELL:
			var x := base_x + tx
			if x < 0 or x >= w:
				continue
			var i := y * w + x
			if cls[i] in PAVED and (solid.is_empty() or solid[i] == 0):
				open[ty * CELL + tx] = 1
	var clear := func(x: int, y: int, cw: int, ch: int) -> void:
		for yy in range(maxi(0, y - base_y), mini(CELL, y + ch - base_y)):
			for xx in range(maxi(0, x - base_x), mini(CELL, x + cw - base_x)):
				open[yy * CELL + xx] = 0
	for d: Dictionary in compiled.get("doors", []):
		clear.call(int(d["x"]) - 1, int(d["y"]), 3, 3)                # a doorstep is walked every day
	for f: Dictionary in compiled.get("fixtures", []):
		clear.call(int(f["x"]), int(f["y"]), int(f["w"]), int(f["h"]))
	for key in ["people", "street_pokemon", "signs"]:
		for p: Dictionary in compiled.get(key, []):
			if p.has("x"):
				clear.call(int(p["x"]), int(p["y"]) - 1, 1, 2)
	for key in ["lamp", "arrival"]:
		var at: Variant = compiled.get(key, null)
		if at is Vector2i and (at as Vector2i).x >= 0:
			clear.call((at as Vector2i).x - 1, (at as Vector2i).y - 1, 3, 3)
	return open

## A number between 0 and 1 that is always the same for the same place.
static func _u(x: int, y: int, salt: int) -> float:
	var n := (x * 374761393 + y * 668265263 + salt * 1274126177) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n ^ (n >> 16)) / 2147483648.0

## Where a street has given way and where it has held: smooth noise between 0 and 1, one number a tile of the cell.
static func _worn_field(gx0: int, gy0: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(CELL * CELL)
	for ty in CELL:
		var fy := float(gy0 + ty) / WORN_STEP
		var iy := floori(fy)
		var ay := smoothstep(0.0, 1.0, fy - iy)
		var last := 0x7fffffff
		var left := 0.0
		var right := 0.0
		for tx in CELL:
			var fx := float(gx0 + tx) / WORN_STEP
			var ix := floori(fx)
			if ix != last:
				last = ix
				left = lerpf(_u(ix, iy, 6), _u(ix, iy + 1, 6), ay)
				right = lerpf(_u(ix + 1, iy, 6), _u(ix + 1, iy + 1, 6), ay)
			out[ty * CELL + tx] = lerpf(left, right, smoothstep(0.0, 1.0, fx - ix))
	return out

## What lies on one cell: [{"piece": index, "x", "y" (tiles in the cell), "flip"}], big pieces first.
static func for_cell(compiled: Dictionary, area: Dictionary, base_x: int, base_y: int, gx0: int, gy0: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var share := amount(area)
	if share <= 0.0:
		return out
	var cfg := config()
	var pieces: Array = cfg.get("pieces", [])
	var open := open_tiles(compiled, base_x, base_y)
	if open.find(1) < 0:
		return out
	var w := int(compiled["w"])
	var h := int(compiled["h"])
	var cls: PackedByteArray = compiled["class"]
	var class_at := func(tx: int, ty: int) -> int:
		var x := base_x + tx
		var y := base_y + ty
		return cls[y * w + x] if x >= 0 and y >= 0 and x < w and y < h else 0
	var by_kind: Dictionary = {}
	for i in pieces.size():
		var k := str(pieces[i]["kind"]) + str(int(pieces[i]["w"])) + str(int(pieces[i]["h"]))
		if not by_kind.has(k):
			by_kind[k] = []
		(by_kind[k] as Array).append(i)

	var fits := func(p: Dictionary, tx: int, ty: int) -> bool:
		var pw := int(p["w"])
		var ph := int(p["h"])
		if tx + pw > CELL or ty + ph > CELL:
			return false
		var ground := int(class_at.call(tx, ty))
		for y in range(ty, ty + ph):
			for x in range(tx, tx + pw):
				if open[y * CELL + x] == 0 or int(class_at.call(x, y)) != ground:
					return false
		if str(p["kind"]) != "grass" and str(p["kind"]) != "tuft":      # stone breaks, a dirt path doesn't; and it breaks inside a street
			if p.has("dirt"):                                          # rain stands on a dirt path too, and at a street's edge
				return true
			if ground == TileSynth2.TILE_PATH:
				return false
			if str(p["kind"]) == "roots":                              # they start at a tree, so their street has an edge
				return true
			for y in range(ty, ty + ph):
				if not int(class_at.call(tx - 1, y)) in PAVED or not int(class_at.call(tx + pw, y)) in PAVED:
					return false
			for x in range(tx, tx + pw):
				if not int(class_at.call(x, ty - 1)) in PAVED or not int(class_at.call(x, ty + ph)) in PAVED:
					return false
		return true
	var lay := func(i: int, tx: int, ty: int, margin: int, flip: bool) -> void:
		var p: Dictionary = pieces[i]
		out.append({"piece": i, "x": tx, "y": ty, "flip": flip})
		for y in range(maxi(0, ty - margin), mini(CELL, ty + int(p["h"]) + margin)):
			for x in range(maxi(0, tx - margin), mini(CELL, tx + int(p["w"]) + margin)):
				open[y * CELL + x] = 0

	# 1. Weeds along the foot of a wall.
	var verges: Array = by_kind.get("verge31", [])
	if not verges.is_empty():
		var verge_share := float(cfg.get("verge_share", 0.3)) * share
		for ty in range(1, CELL):
			var tx := 0
			while tx <= CELL - 3:
				var wall := true
				for k in 3:
					if open[ty * CELL + tx + k] == 0 or int(class_at.call(tx + k, ty - 1)) != TileSynth2.TILE_STAMP:
						wall = false
						break
				if not wall:
					tx += 1
					continue
				if _u(gx0 + tx, gy0 + ty, 1) < verge_share:
					lay.call(int(verges[int(_u(gx0 + tx, gy0 + ty, 2) * verges.size()) % verges.size()]), tx, ty, 0, _u(gx0 + tx, gy0 + ty, 3) < 0.5)
				tx += 3

	# 2. Lawns that have crossed their kerbs: a ragged edge on the street's side, over most of a lawn's rim and thickest where the street is worn.
	var worn := _worn_field(gx0, gy0)
	var creep_share := float(cfg.get("creep_share", 0.6)) * share
	for ty in CELL:
		for tx in CELL:
			if open[ty * CELL + tx] == 0:
				continue
			var lawns := SIDES.filter(func(e: Array) -> bool: return int(class_at.call(tx + int(e[1]), ty + int(e[2]))) in LAWN)
			if lawns.size() > 2:                                       # a stepping stone, or a path's last tile: it would be swallowed
				continue
			for s in SIDES.size():
				var side: Array = SIDES[s]
				if not side in lawns:
					continue
				var u := _u(gx0 + tx, gy0 + ty, 20 + s)
				if u >= creep_share * (0.45 + worn[ty * CELL + tx]):
					continue
				var ids: Array = by_kind.get("creep_" + str(side[0]) + "11", [])
				if not ids.is_empty():
					out.append({"piece": int(ids[int(_u(gx0 + tx, gy0 + ty, 30 + s) * ids.size()) % ids.size()]), "x": tx, "y": ty, "flip": false})

	# 3. Now and then a street shows what it was, or what it's turning into (Decision 197): one picture a cell at most, and never the one next door.
	var olds: Array = []
	var roots := -1
	for i in pieces.size():
		if str(pieces[i]["kind"]) == "old":
			olds.append(i)
		elif str(pieces[i]["kind"]) == "roots":
			roots = i
	if not olds.is_empty() and _u(gx0, gy0, 40) < float(cfg.get("old_share", 0.0)) * share:
		var i := int(olds[posmod(floori(float(gx0) / CELL) + 2 * floori(float(gy0) / CELL), olds.size())])
		for n in 160:
			var tx := int(_u(gx0 + n, gy0, 41) * CELL)
			var ty := int(_u(gx0 + n, gy0, 42) * CELL)
			if worn[ty * CELL + tx] > 0.35 and fits.call(pieces[i], tx, ty):
				lay.call(i, tx, ty, 1, false)
				break

	# 4. A tree's roots lift the paving at its foot, one tree a cell at most. They're drawn with their thick end at the upper right: that corner lies under the trunk.
	if roots >= 0:
		var least := float(cfg.get("root_share", 0.0)) * share
		var found := {}
		for ty in range(0, CELL - 3):
			for tx in CELL:
				var u := _u(gx0 + tx, gy0 + ty, 43)
				if u >= least or int(class_at.call(tx, ty - 1)) != TileSynth2.TILE_TREE:
					continue
				var flip := _u(gx0 + tx, gy0 + ty, 44) < 0.5
				for side: bool in [flip, not flip]:
					var x0 := tx if side else tx - 3
					if x0 >= 0 and fits.call(pieces[roots], x0, ty):
						least = u
						found = {"x": x0, "y": ty, "flip": side}
						break
		if not found.is_empty():
			lay.call(roots, int(found["x"]), int(found["y"]), 1, bool(found["flip"]))

	# 5. The big pieces, largest first, where the noise says the street has given way.
	var turn := 0
	for step_v: Dictionary in cfg.get("order", []):
		turn += 1
		var ids: Array = by_kind.get(str(step_v["kind"]) + str(int(step_v["w"])) + str(int(step_v["h"])), [])
		if ids.is_empty():
			continue
		for n in int(step_v["tries"]):
			var hx := gx0 * 31 + n
			var hy := gy0 * 17 + turn * 101
			var tx := int(_u(hx, hy, 4) * CELL)
			var ty := int(_u(hx, hy, 5) * CELL)
			if worn[ty * CELL + tx] * share < float(step_v["from"]) + _u(hx, hy, 7) * 0.25:
				continue
			var i := int(ids[int(_u(hx, hy, 8) * ids.size()) % ids.size()])
			if fits.call(pieces[i], tx, ty):
				lay.call(i, tx, ty, 1, _u(hx, hy, 9) < 0.5)

	# 6. Single cracks and tufts, thick round the worn places and thin elsewhere.
	var cracks: Array = by_kind.get("crack11", [])
	var tufts: Array = by_kind.get("tuft11", [])
	var small := float(cfg.get("small_share", 0.2)) * share
	for ty in CELL:
		for tx in CELL:
			if open[ty * CELL + tx] == 0:
				continue
			var gx := gx0 + tx
			var gy := gy0 + ty
			var here := worn[ty * CELL + tx]
			if _u(gx, gy, 10) >= small * (0.3 + here * here * 1.7):
				continue
			var pick: Array = cracks if _u(gx, gy, 11) < 0.55 else tufts
			if pick.is_empty():
				continue
			var i := int(pick[int(_u(gx, gy, 12) * pick.size()) % pick.size()])
			if fits.call(pieces[i], tx, ty):
				lay.call(i, tx, ty, 0, _u(gx, gy, 13) < 0.5)
	return out

## The sheet with the map's own lawn grown into it. `lawn` is one 16×16 tile of whatever lawn the map is drawn with.
static func dressed(lawn: Image) -> Image:
	var src := sheet()
	if src == null:
		return null
	var half := src.get_height() / 2
	var out := Image.create(src.get_width(), half, false, Image.FORMAT_RGBA8)
	var field := Image.create(src.get_width(), half, false, Image.FORMAT_RGBA8)
	for y in range(0, half, TILE_PX):
		for x in range(0, src.get_width(), TILE_PX):
			field.blit_rect(lawn, Rect2i(0, 0, TILE_PX, TILE_PX), Vector2i(x, y))
	var all := Rect2i(0, 0, src.get_width(), half)
	out.blit_rect_mask(field, src.get_region(Rect2i(0, half, src.get_width(), half)), all, Vector2i.ZERO)
	out.blend_rect(src, all, Vector2i.ZERO)
	return out

## One picture for the whole cell (16 px a tile) out of the dressed sheet, or null when its streets are sound.
static func picture(wear: Array, src: Image) -> Image:
	if wear.is_empty() or src == null:
		return null
	var pieces: Array = config().get("pieces", [])
	var img := Image.create(CELL * TILE_PX, CELL * TILE_PX, false, Image.FORMAT_RGBA8)
	for r: Dictionary in wear:
		var p: Dictionary = pieces[int(r["piece"])]
		var part := src.get_region(Rect2i(int(p["at"][0]) * TILE_PX, int(p["at"][1]) * TILE_PX, int(p["w"]) * TILE_PX, int(p["h"]) * TILE_PX))
		if bool(r["flip"]):
			part.flip_x()
		img.blend_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i(int(r["x"]) * TILE_PX, int(r["y"]) * TILE_PX))
	return img
