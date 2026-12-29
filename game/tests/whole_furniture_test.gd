extends Node

## game/tests/whole_furniture_test.gd — rooms are furnished with whole pieces (findings F224 and F225)
## Contract: docs/design_interiors_and_quests.md §5.6
## The furniture is read from the player's ROM by the rows of config/emerald_tile_map.json, so a row that names half a piece draws half a piece,
## and a rug with a row missing draws no rug at all. No other test sees that: without a ROM the stand-in furniture never reads these rows.
##  (a) Every kit has its whole rug (3 x 3), its door mat (2) and its stairs (3 x 2), and a rug laid in a room shows nine different pieces.
##  (b) Every piece of furniture lists as many tiles as its size says, stands on the floor it says, and its name says the same size.
##  (c) A piece that is cut out of a wall keeps its own rectangle and nothing else.
##  (d) No room in any city still asks for a half piece, and none for one the table doesn't have.
##  (e) What hangs on a wall hangs on the wall: no tile of it reaches over the floor.

const InteriorTiles := preload("res://world/interior/interior_tiles.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const TileAtlasBuilderRef := preload("res://rom/tile_atlas_builder.gd")

const TABLE := "res://config/emerald_tile_map.json"
const HALVES: Array[String] = ["em_wall_clock_1x1", "em_wall_notice_1x1", "em_wall_map_2x1", "em_trash_can_1x1", "em_wall_window_1x1", "em_wall_window_2x1", "em_cot_bed_1x2"]

func _fail(msg: String) -> bool:
	push_error("FAIL [whole_furniture_test]: " + msg)
	return false

func run_test() -> bool:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	var kits: Dictionary = table["indoor_kits"]
	var pieces: Dictionary = table["indoor_fixtures"]

	# (a)
	for kit in kits:
		for row in [["rug_3x3", 3, 3], ["stairs_up_3x2", 2, 3], ["stairs_down_3x2", 2, 3]]:
			var m: Array = (kits[kit] as Dictionary).get(row[0], [])
			if m.size() != int(row[1]) or m.any(func(r: Variant) -> bool: return (r as Array).size() != int(row[2])):
				return _fail("(a) kit %s: %s should be %d rows of %d, has %s" % [kit, row[0], row[1], row[2], str(m.map(func(r: Variant) -> int: return (r as Array).size()))])
		if ((kits[kit] as Dictionary).get("door_mat_2x1", []) as Array).size() != 2:
			return _fail("(a) kit %s has no whole door mat" % kit)
		var numbered := {"rug_3x3": []}                                      # the kit's own shape, each piece numbered, laid in a room of 5 x 5
		var n := 0
		for r in ((kits[kit] as Dictionary)["rug_3x3"] as Array):
			var out: Array = []
			for c in (r as Array):
				n += 1
				out.append([n, 9])
			(numbered["rug_3x3"] as Array).append(out)
		var tiles := PackedByteArray()
		tiles.resize(25)
		tiles.fill(InteriorTiles.TILE_INT_FLOOR_WOOD)
		for y in range(1, 4):
			for x in range(1, 4):
				tiles[y * 5 + x] = InteriorTiles.TILE_INT_CARPET_RUNNER
		var seen := {}
		for c in (InteriorTiles.resolve_kit_cells({"w": 5, "h": 5, "tiles": tiles}, numbered)["overlay"] as Array):
			seen[(c as Dictionary)["atlas"]] = true
		if seen.size() != 9:
			return _fail("(a) kit %s: a 3 x 3 rug shows %d of its nine pieces" % [kit, seen.size()])

	# (b)
	for id in pieces:
		var p: Dictionary = pieces[id]
		var w := int(p["w"])
		var h := int(p["h"])
		var cells: Array = p["cells"]
		if cells.size() != h or cells.any(func(r: Variant) -> bool: return (r as Array).size() != w):
			return _fail("(b) %s is %d x %d and lists %s" % [id, w, h, str(cells)])
		if int(p.get("base_rows", 0)) > h or not str(id).ends_with("_%dx%d" % [w, h]):
			return _fail("(b) %s: its name or its base doesn't fit its size %d x %d" % [id, w, h])

	# (c)
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	var got: Image = TileAtlasBuilderRef._keep_only(img, Rect2i(0, 16, 32, 24))       # the upper tile of a window that starts 8 game pixels down
	if got.get_pixel(5, 15).a > 0.0 or got.get_pixel(5, 16) != Color.RED or got.get_pixel(31, 31) != Color.RED:
		return _fail("(c) the upper tile of a cut piece should keep its lower half")
	got = TileAtlasBuilderRef._keep_only(img, Rect2i(0, -16, 32, 24))                 # and the lower one
	if got.get_pixel(5, 7) != Color.RED or got.get_pixel(5, 8).a > 0.0:
		return _fail("(c) the lower tile of a cut piece should keep its first eight rows")
	if TileAtlasBuilderRef._keep_only(img, Rect2i(40, 40, 8, 8)).get_used_rect().has_area():
		return _fail("(c) a tile outside the cut should be empty")
	for id in ["em_wall_window_1x2", "em_wall_window_2x2"]:
		if (pieces[id] as Dictionary).get("cut", []) != [0.0, 8.0, 16.0 * float(pieces[id]["w"]), 12.0]:
			return _fail("(c) %s should be cut out of its wall: %s" % [id, str((pieces[id] as Dictionary).get("cut", []))])

	# (d) and (e)
	var paths: Array[String] = ["res://data/home/room.json"]
	for pid in Neighbourhoods.city_ids():
		paths.append_array(InteriorMap.list_all_place_interior_paths(pid))
	var used := {}
	for path in paths:
		for fl in (InteriorMap.load_json(path).get("floors", []) as Array):
			var grid: Array = (fl as Dictionary).get("grid", [])
			for f in ((fl as Dictionary).get("fixtures", []) as Array):
				var id := str((f as Dictionary).get("fixture", ""))
				used[id] = int(used.get(id, 0)) + 1
				if HALVES.has(id) or not pieces.has(id):
					return _fail("(d) %s asks for %s" % [path, id])
				if id.begins_with("em_wall_"):
					var at: Array = (f as Dictionary)["at"]
					for dy in int(pieces[id]["h"]):
						for dx in int(pieces[id]["w"]):
							if not "#=".contains(str(grid[int(at[1]) + dy])[int(at[0]) + dx]):
								return _fail("(e) %s: %s at %s reaches over the floor" % [path, id, str(at)])
	if used.size() < 15:
		return _fail("(d) only %d kinds of furniture in %d rooms: were the rooms read?" % [used.size(), paths.size()])
	return true
