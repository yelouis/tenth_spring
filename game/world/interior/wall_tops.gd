class_name WallTops
extends RefCounted

## game/world/interior/wall_tops.gd — how a room's walls and railings are drawn (Item 252).
##
## The games look at a room from the front and a little above. A wall that runs across the screen shows its
## front, two tiles tall, under a narrow strip of its top. A wall that runs up and down the screen shows only
## its top, a plain band with a dark line down each side, and its front where it ends, facing the player.
## The room files say only where the walls are; this file decides which part of a wall each tile shows.
##
## No colour is written down here. Each kit names one of the games' own tiles and the pixels to read
## ("indoor_wall_tops" in game/config/emerald_tile_map.json), and the colours come from the player's import.

const ART_PX: int = 16

const PART_NONE: int = 0    # no wall
const PART_TOP: int = 1     # the wall's top fills the tile
const PART_UPPER: int = 2   # a strip of the top, then the upper half of the front
const PART_LOWER: int = 3   # the lower half of the front
const PART_STAIRS: int = 4  # a staircase cut into the wall, which brings its own wall around it

## The order of a kit's "railing" tiles.
const RAIL_TOP_LEFT: int = 0
const RAIL_ACROSS: int = 1
const RAIL_TOP_RIGHT: int = 2
const RAIL_DOWN_LEFT: int = 3
const RAIL_DOWN_RIGHT: int = 4
const RAIL_BOTTOM_LEFT: int = 5
const RAIL_BOTTOM_RIGHT: int = 6
const RAIL_END_LEFT: int = 7
const RAIL_END_RIGHT: int = 8
const RAIL_COUNT: int = 9

## Used when a kit names no pixels of its own (the stand-in tiles the tests draw without a ROM).
const PLAIN_SPEC: Dictionary = {"tile": "partition_top_w", "rim": [[0, 8]], "fill": [8, 8], "top_rim": 1, "band": 3}


static func is_wall_class(cls: int) -> bool:
	return cls == InteriorTiles.TILE_INT_WALL_TOP or cls == InteriorTiles.TILE_INT_WALL_FACE


## Which part of a wall each tile of a floor shows. A column of wall tiles ends in a front, two tiles tall, when
## there is something to stand on, fall into or look across south of it; when it runs out of the room it's all top.
static func parts(w: int, h: int, tiles: PackedByteArray, stair_mask: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(w * h)
	out.fill(PART_NONE)
	for x in range(w):
		var y := 0
		while y < h:
			if not is_wall_class(int(tiles[y * w + x])) and stair_mask[y * w + x] == 0:
				y += 1
				continue
			var a := y
			while y < h and (is_wall_class(int(tiles[y * w + x])) or stair_mask[y * w + x] != 0):
				y += 1
			var b := y - 1
			var faces_south := y < h and int(tiles[y * w + x]) != InteriorTiles.TILE_INT_VOID_BLACK
			for wy in range(a, b + 1):
				out[wy * w + x] = PART_TOP
			if faces_south:
				if b > a:
					out[b * w + x] = PART_LOWER
					out[(b - 1) * w + x] = PART_UPPER
				else:
					out[b * w + x] = PART_LOWER if int(tiles[b * w + x]) == InteriorTiles.TILE_INT_WALL_FACE else PART_UPPER
			for wy in range(a, b + 1):
				if stair_mask[wy * w + x] != 0:
					out[wy * w + x] = PART_STAIRS
	return out


## A room needs its tops drawn when any wall in it runs up and down the screen, or stands with floor south of it
## and no front of its own in the file. A room with only a back wall is right as its tiles are.
static func has_tops(room_parts: PackedByteArray) -> bool:
	return room_parts.has(PART_TOP)


## The tops of a room's walls and the dark line where a front ends, at the art's own size (16 pixels a tile),
## or null when the room has none. `atlas_px` is how many pixels of the atlas make one pixel of art.
static func draw_tops(w: int, h: int, room_parts: PackedByteArray, kit_def: Dictionary, atlas: Image, spec: Dictionary, atlas_px: int = 2) -> Image:
	if atlas == null or not has_tops(room_parts):
		return null
	var used := spec if (not spec.is_empty() and kit_def.has(str(spec.get("tile", "")))) else PLAIN_SPEC
	var cell: Variant = kit_def.get(str(used["tile"]), null)
	if not (cell is Array) or (cell as Array).size() < 2:
		return null
	var ox := int((cell as Array)[0]) * ART_PX * atlas_px
	var oy := int((cell as Array)[1]) * ART_PX * atlas_px
	var rim: Array[Color] = []
	for p in (used["rim"] as Array):
		rim.append(atlas.get_pixel(ox + int(p[0]) * atlas_px, oy + int(p[1]) * atlas_px))
	var fill := atlas.get_pixel(ox + int(used["fill"][0]) * atlas_px, oy + int(used["fill"][1]) * atlas_px)
	var top_rim := mini(int(used.get("top_rim", 1)), rim.size())
	var band := clampi(int(used.get("band", 3)), 1, ART_PX)

	var img := Image.create(w * ART_PX, h * ART_PX, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(h):
		for x in range(w):
			var part := int(room_parts[y * w + x])
			if part == PART_NONE or part == PART_STAIRS:
				continue
			var px := x * ART_PX
			var py := y * ART_PX
			var rows := ART_PX if part == PART_TOP else (band if part == PART_UPPER else 0)
			var west := _part_at(room_parts, w, h, x - 1, y)
			var east := _part_at(room_parts, w, h, x + 1, y)
			if rows > 0:
				img.fill_rect(Rect2i(px, py, ART_PX, rows), fill)
				# the sides: a line where the tile beside this one doesn't carry on the same strip of top
				var west_from := _covered_rows(west, band)
				var east_from := _covered_rows(east, band)
				for i in range(rim.size()):
					if west_from < rows:
						img.fill_rect(Rect2i(px + i, py + west_from, 1, rows - west_from), rim[i])
					if east_from < rows:
						img.fill_rect(Rect2i(px + ART_PX - 1 - i, py + east_from, 1, rows - east_from), rim[i])
				# the far edge, seen across the top
				var north := _part_at(room_parts, w, h, x, y - 1)
				if north != PART_TOP and north != PART_STAIRS:
					for i in range(top_rim):
						var in_w := i if west_from < rows else 0
						var in_e := i if east_from < rows else 0
						img.fill_rect(Rect2i(px + in_w, py + i, ART_PX - in_w - in_e, 1), rim[i])
				# the near edge of a wall with nothing south of it to see its front from
				if part == PART_TOP and _part_at(room_parts, w, h, x, y + 1) == PART_NONE:
					img.fill_rect(Rect2i(px, py + ART_PX - 1, ART_PX, 1), rim[0])
			if rows < ART_PX:
				# a front ends in a dark line where the wall ends
				if west == PART_NONE and x > 0:
					img.fill_rect(Rect2i(px, py + rows, 1, ART_PX - rows), rim[0])
				if east == PART_NONE and x + 1 < w:
					img.fill_rect(Rect2i(px + ART_PX - 1, py + rows, 1, ART_PX - rows), rim[0])
	return img


static func _part_at(room_parts: PackedByteArray, w: int, h: int, x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= w or y >= h:
		return PART_NONE
	return int(room_parts[y * w + x])


## How many pixel rows from the tile's upper edge the neighbour goes on being the same flat top.
static func _covered_rows(part: int, band: int) -> int:
	if part == PART_TOP or part == PART_STAIRS:
		return ART_PX
	return band if part == PART_UPPER else 0


## Which of a kit's railing tiles a railing shows, from the railings beside it. A run that goes up and down keeps
## to one side of its tiles from end to end: a ring's side follows its corners, and a lone run hugs the side away
## from the floor, so it reads as the edge of the walkway.
static func railing_piece(w: int, h: int, tiles: PackedByteArray, x: int, y: int) -> int:
	var n := _is_rail(w, h, tiles, x, y - 1)
	var s := _is_rail(w, h, tiles, x, y + 1)
	var l := _is_rail(w, h, tiles, x - 1, y)
	var r := _is_rail(w, h, tiles, x + 1, y)
	if n != s and l != r:
		if s:
			return RAIL_TOP_LEFT if r else RAIL_TOP_RIGHT
		return RAIL_BOTTOM_LEFT if r else RAIL_BOTTOM_RIGHT
	if n or s:
		return RAIL_DOWN_LEFT if _run_side(w, h, tiles, x, y) < 0 else RAIL_DOWN_RIGHT
	if r and not l and x > 0 and not _is_solid(w, h, tiles, x - 1, y):
		return RAIL_END_LEFT
	if l and not r and x + 1 < w and not _is_solid(w, h, tiles, x + 1, y):
		return RAIL_END_RIGHT
	if not l and not r and (_is_solid(w, h, tiles, x, y - 1) or _is_solid(w, h, tiles, x, y + 1)):
		return RAIL_DOWN_LEFT if _run_side(w, h, tiles, x, y) < 0 else RAIL_DOWN_RIGHT
	return RAIL_ACROSS


## -1 when the run of railings through this tile keeps to the left half of its tiles, 1 for the right half.
static func _run_side(w: int, h: int, tiles: PackedByteArray, x: int, y: int) -> int:
	var a := y
	while _is_rail(w, h, tiles, x, a - 1):
		a -= 1
	var b := y
	while _is_rail(w, h, tiles, x, b + 1):
		b += 1
	for end_y in [a, b]:
		var l := _is_rail(w, h, tiles, x - 1, end_y)
		var r := _is_rail(w, h, tiles, x + 1, end_y)
		if l != r and a != b:
			return -1 if r else 1
	var west := 0
	var east := 0
	for ry in range(a, b + 1):
		if x > 0 and InteriorTiles.is_walkable(int(tiles[ry * w + x - 1])):
			west += 1
		if x + 1 < w and InteriorTiles.is_walkable(int(tiles[ry * w + x + 1])):
			east += 1
	return 1 if west > east else -1


static func _is_rail(w: int, h: int, tiles: PackedByteArray, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < w and y < h and int(tiles[y * w + x]) == InteriorTiles.TILE_INT_RAILING


static func _is_solid(w: int, h: int, tiles: PackedByteArray, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < w and y < h and is_wall_class(int(tiles[y * w + x]))
