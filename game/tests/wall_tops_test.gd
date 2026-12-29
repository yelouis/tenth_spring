extends Node

## game/tests/wall_tops_test.gd — walls and railings look the way they run (finding F227)
## Contract: docs/design_interiors_and_quests.md §5.7
## A wall that ran up and down the screen was drawn as a pile of little front walls, and nothing failed: every tile was a real wall tile.
##  (a) A small room: which tiles show the wall's top, the upper and the lower half of its front, and a staircase in it.
##  (b) Every floor of every city: a wall shows a front only where it ends, never one front on top of another, and its top is drawn over the rest.
##  (c) The top as pixels: plain in the middle, a dark line where the floor begins, no line between two tiles of the same top.
##  (d) What hangs on a wall hangs on a front, never on a wall's top.
##      And a chair beside a table faces it: 54 chairs in 27 houses had their backs to it.
##  (e) Every staircase stands in a wall's front with a tile to arrive on before it, and every stair letter on a grid is a staircase.
##  (f) Railings: a ring closes, a run keeps to one side of its tiles, and a railing that meets a wall goes on into it.
##  (g) The table: a kit's two halves of a wall are one piece, and every kit has its wall's top and its nine railings.
##  (h) With the games' own tiles imported: a railing lets the floor through and stands on its own half, and a wall's edge is darker than its top.
##  (i) A room opened the way the player opens it shows those tops, over its floor and under what stands in it.

const InteriorTiles := preload("res://world/interior/interior_tiles.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const TABLE := "res://config/emerald_tile_map.json"
const LETTERS := {WallTops.PART_NONE: ".", WallTops.PART_TOP: "T", WallTops.PART_UPPER: "u", WallTops.PART_LOWER: "l", WallTops.PART_STAIRS: "s"}

func _fail(msg: String) -> bool:
	push_error("FAIL [wall_tops_test]: " + msg)
	return false

static func _tiles(rows: Array) -> PackedByteArray:
	var out := PackedByteArray()
	for r in rows:
		for i in str(r).length():
			out.append(int(InteriorTiles.TOKEN_TO_CLASS[str(r)[i]]))
	return out

## The parts as the room view gets them, staircases and all.
static func _parts(rows: Array) -> PackedByteArray:
	var kit: Dictionary = (InteriorTiles.resolve_atlas_bundle(AssetDBRef.DEFAULT_CACHE_DIR, true)["kits"] as Dictionary)["hall_marble"]
	return InteriorTiles.resolve_kit_cells({"w": str(rows[0]).length(), "h": rows.size(), "tiles": _tiles(rows)}, kit)["parts"]

static func _letters(w: int, parts: PackedByteArray) -> Array[String]:
	var out: Array[String] = []
	for i in parts.size():
		if i % w == 0:
			out.append("")
		out[out.size() - 1] += str(LETTERS[int(parts[i])])
	return out

func run_test() -> bool:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLE))

	# (a)
	var room := ["###########", "#===#==U==#", "#...#.....#", "#...=.....#", "#.........#", "####...####", "#==#...#==#", "#..#...#..#", "###########"]
	var want: Array[String] = ["TuuuTusssuT", "TlllTlssslT", "T...u.....T", "T...l.....T", "T.........T", "Tuuu...uuuT", "TllT...TllT", "T..T...T..T", "TTTTTTTTTTT"]
	want[5] = "TuuT...TuuT"
	var got := _letters(11, _parts(room))
	if got != want:
		return _fail("(a) the small room's walls read\n%s\nand should read\n%s" % ["\n".join(got), "\n".join(want)])

	# (b), (d), (e)
	var pieces: Dictionary = table["indoor_fixtures"]
	var floors := 0
	var with_tops := 0
	var stairs := 0
	var hung := 0
	for pid in Neighbourhoods.city_ids():
		for path in InteriorMap.list_all_place_interior_paths(pid):
			var doc: Dictionary = InteriorMap.load_json(path)
			var parts_of := {}
			for fl_v in (doc.get("floors", []) as Array):
				var fl := fl_v as Dictionary
				if not str(fl.get("picture", "")).is_empty():
					continue
				parts_of[str(fl["floor_id"])] = _parts(fl["grid"] as Array)
			for fl_v in (doc.get("floors", []) as Array):
				var fl := fl_v as Dictionary
				var fid := str(fl["floor_id"])
				if not parts_of.has(fid):
					continue
				floors += 1
				var where := "%s %s" % [str(doc.get("id", path)), fid]
				var grid: Array = fl["grid"]
				var w := str(grid[0]).length()
				var h := grid.size()
				var tiles := _tiles(grid)
				var parts: PackedByteArray = parts_of[fid]
				if WallTops.has_tops(parts):
					with_tops += 1
				for y in range(h):
					for x in range(w):
						var p := int(parts[y * w + x])
						var below := int(parts[(y + 1) * w + x]) if y + 1 < h else WallTops.PART_NONE
						if p == WallTops.PART_UPPER and below != WallTops.PART_LOWER:
							return _fail("(b) %s: the front at (%d, %d) has no lower half: a wall that faces the player is two tiles tall" % [where, x, y])
						if p == WallTops.PART_LOWER and (y == 0 or int(parts[(y - 1) * w + x]) != WallTops.PART_UPPER or below != WallTops.PART_NONE):
							return _fail("(b) %s: the front at (%d, %d) stands on another front or has no upper half" % [where, x, y])
						if str(grid[y])[x] in ["U", "d"]:
							stairs += 1
							if not (fl.get("stairs", []) as Array).any(func(s: Variant) -> bool: return int((s as Dictionary)["at"][0]) == x and int((s as Dictionary)["at"][1]) == y):
								return _fail("(e) %s: a stair letter at (%d, %d) and no staircase there" % [where, x, y])
							for sy in [y - 1, y]:
								for sx in [x - 2, x + 2]:
									if sy < 0 or (sx >= 0 and sx < w and int(tiles[sy * w + sx]) != InteriorTiles.TILE_INT_VOID_BLACK and not WallTops.is_wall_class(int(tiles[sy * w + sx]))):
										return _fail("(e) %s: the staircase at (%d, %d) stands in the open: it belongs in a wall's front" % [where, x, y])
				for s_v in (fl.get("stairs", []) as Array):
					var s := s_v as Dictionary
					if parts_of.has(str(s["to_floor"])):
						var tw := 0
						for o in (doc["floors"] as Array):
							if str((o as Dictionary)["floor_id"]) == str(s["to_floor"]):
								tw = str(((o as Dictionary)["grid"] as Array)[0]).length()
						if int((parts_of[str(s["to_floor"])] as PackedByteArray)[int(s["to"][1]) * tw + int(s["to"][0])]) != WallTops.PART_NONE:
							return _fail("(e) %s: the stairs at %s arrive in a wall on %s" % [where, str(s["at"]), str(s["to_floor"])])
				var tables := {}
				for t_v in (fl.get("fixtures", []) as Array):
					if str((t_v as Dictionary)["fixture"]) == "em_wood_table_2x2":
						for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
							tables[Vector2i(int((t_v as Dictionary)["at"][0]), int((t_v as Dictionary)["at"][1])) + d] = true
				for f_v in (fl.get("fixtures", []) as Array):
					var f := f_v as Dictionary
					var id := str(f["fixture"])
					var at := Vector2i(int(f["at"][0]), int(f["at"][1]))
					if (id == "em_chair_w_1x1" and tables.has(at + Vector2i.RIGHT) and not tables.has(at + Vector2i.LEFT)) or (id == "em_chair_e_1x1" and tables.has(at + Vector2i.LEFT) and not tables.has(at + Vector2i.RIGHT)):
						return _fail("(d) %s: the chair at %s has its back to the table" % [where, str(f["at"])])
					if not (id.begins_with("em_wall_") or id.begins_with("em_painting_") or id.begins_with("em_space_window_")):
						continue
					hung += 1
					for dy in int(pieces[id]["h"]):
						for dx in int(pieces[id]["w"]):
							var hp := int(parts[(int(f["at"][1]) + dy) * w + int(f["at"][0]) + dx])
							if hp != WallTops.PART_UPPER and hp != WallTops.PART_LOWER:
								return _fail("(d) %s: %s at %s hangs on no front" % [where, id, str(f["at"])])
	if floors < 300 or with_tops < 20 or stairs < 20 or hung < 100:
		return _fail("(b) only %d floors, %d with tops, %d stairs, %d things on walls: were the rooms read?" % [floors, with_tops, stairs, hung])

	# (c)
	var fb := InteriorTiles.resolve_atlas_bundle(AssetDBRef.DEFAULT_CACHE_DIR, true)
	var atlas := (fb["texture"] as Texture2D).get_image()
	for kit in table["indoor_kits"]:
		var err := _top_pixels_error(room, (fb["kits"] as Dictionary)[kit], atlas, InteriorTiles.wall_top_spec(kit))
		if not err.is_empty():
			return _fail("(c) %s: %s" % [kit, err])
	if WallTops.draw_tops(3, 3, _parts(["###", "===", "..."]), (fb["kits"] as Dictionary)["hall_marble"], atlas, {}) != null:
		return _fail("(c) a room with nothing but a back wall is right as it is")

	# (f)
	var rail_room := ["#########", "=========", "..---..-.", "..-O-..-.", "..---..-.", "--.....-.", "~~~-.-..."]
	var names := {WallTops.RAIL_TOP_LEFT: "7", WallTops.RAIL_ACROSS: "-", WallTops.RAIL_TOP_RIGHT: "9", WallTops.RAIL_DOWN_LEFT: "(", WallTops.RAIL_DOWN_RIGHT: ")",
		WallTops.RAIL_BOTTOM_LEFT: "1", WallTops.RAIL_BOTTOM_RIGHT: "3", WallTops.RAIL_END_LEFT: "[", WallTops.RAIL_END_RIGHT: "]"}
	var rt := _tiles(rail_room)
	var rail_got: Array[String] = []
	for y in range(rail_room.size()):
		rail_got.append("")
		for x in range(9):
			rail_got[y] += str(names[WallTops.railing_piece(9, rail_room.size(), rt, x, y)]) if int(rt[y * 9 + x]) == InteriorTiles.TILE_INT_RAILING else " "
	var rail_want: Array[String] = ["         ", "         ", "  7-9  ( ", "  ( )  ( ", "  1-3  ( ", "-]     ( ", "   - -   "]
	if rail_got != rail_want:
		return _fail("(f) the railings read\n%s\nand should read\n%s" % ["\n".join(rail_got), "\n".join(rail_want)])

	# (g)
	for kit in table["indoor_kits"]:
		var k: Dictionary = table["indoor_kits"][kit]
		if int(k["wall_lower"]["metatile"]) != int(k["wall_upper"]["metatile"]) + 8 or k["wall_lower"]["tileset"] != k["wall_upper"]["tileset"]:
			return _fail("(g) %s: the lower half of its wall (%s) isn't the tile under the upper half (%s)" % [kit, str(k["wall_lower"]["metatile"]), str(k["wall_upper"]["metatile"])])
		var rails: Array = k.get("railing", [])
		if rails.size() != WallTops.RAIL_COUNT or rails.any(func(r: Variant) -> bool: return str((r as Dictionary)["layer"]) != "l1"):
			return _fail("(g) %s: nine railings, each on its own layer, wanted; has %d" % [kit, rails.size()])
		if not k.has(str(InteriorTiles.wall_top_spec(kit).get("tile", ""))):
			return _fail("(g) %s: no tile to read its wall's top from" % kit)

	# (h)
	var real := real_tiles_error(AssetDBRef.DEFAULT_CACHE_DIR)
	if not real.is_empty():
		return _fail("(h) " + real)

	# (i)
	var seen := _view_error("philadelphia:eastern-state")
	if not seen.is_empty():
		return _fail("(i) the prison's cell block: " + seen)
	return true


## What a room on the screen is missing, or nothing.
func _view_error(iid: String) -> String:
	var iv := InteriorView.new()
	add_child(iv)
	var err := "it doesn't open" if not iv.load_interior(iid, 0, "user://test/wall_tops_no_cache", true) else ""
	var tops := iv.get_node_or_null("WallTops") as Sprite2D
	var floor_tiles := iv.get_node_or_null("IndoorTileLayer")
	var things := iv.get_node_or_null("IndoorOverlayTileLayer")
	if err.is_empty() and (tops == null or tops.texture == null or not tops.visible):
		err = "no wall shows its top"
	if err.is_empty():
		var fd: Dictionary = iv.get_current_floor()
		if tops.position != Vector2.ZERO or tops.texture.get_size() * tops.scale != Vector2(int(fd["w"]), int(fd["h"])) * 32.0:
			err = "the walls' tops cover %s, not the room" % str(Rect2(tops.position, tops.texture.get_size() * tops.scale))
		elif tops.get_index() < floor_tiles.get_index() or tops.get_index() > things.get_index() or tops.z_index != 0:
			err = "the walls' tops lie under the floor or over the furniture"
	remove_child(iv)
	iv.free()
	return err


static func _top_pixels_error(room: Array, kit_def: Dictionary, atlas: Image, spec: Dictionary) -> String:
	var w := str(room[0]).length()
	var img := WallTops.draw_tops(w, room.size(), _parts(room), kit_def, atlas, spec)
	if img == null:
		return "nothing drawn"
	var mid := func(x: int, y: int) -> Color: return img.get_pixel(x * 16 + 8, y * 16 + 8)
	if (mid.call(4, 1) as Color).a < 1.0 or mid.call(4, 1) != mid.call(0, 4) or mid.call(0, 4) != mid.call(5, 8):
		return "every top should be the same plain colour"
	if (mid.call(5, 4) as Color).a > 0.0 or (mid.call(4, 3) as Color).a > 0.0:
		return "the floor and the lower half of a front should stay the tiles' own"
	var fill: Color = mid.call(0, 4)
	if img.get_pixel(15, 4 * 16 + 8) == fill:
		return "a wall that runs down the screen should have a line where the floor begins"
	if img.get_pixel(5 * 16, 8 * 16 + 8) != fill or img.get_pixel(5 * 16 - 1, 8 * 16 + 8) != fill:
		return "two tiles of the same top should join without a line"
	if img.get_pixel(5 * 16 + 8, 8 * 16) == fill:
		return "the bottom wall's top should have a line under the floor"
	if img.get_pixel(1 * 16 + 8, 14).a > 0.0 or img.get_pixel(1 * 16 + 8, 0).a < 1.0:
		return "the back wall should show a strip of its top and keep its front"
	return ""


## What only the games' own tiles can show; empty when it's right, or when nothing has been imported.
static func real_tiles_error(cache_dir: String) -> String:
	var b := InteriorTiles.resolve_atlas_bundle(cache_dir)
	if str(b.get("source", "")) != "emerald":
		return ""
	var atlas := (b["texture"] as Texture2D).get_image()
	for kit in b["kits"]:
		var k: Dictionary = b["kits"][kit]
		if not k.has("railing") or not k.has("wall_top"):
			return "%s: imported before the railings and the walls' tops were in the table" % kit
		for i in WallTops.RAIL_COUNT:
			var c: Array = k["railing"][i]
			var solid := 0
			var wrong := 0
			for y in 32:
				for x in 32:
					if atlas.get_pixel(int(c[0]) * 32 + x, int(c[1]) * 32 + y).a > 0.5:
						solid += 1
						if (i == WallTops.RAIL_DOWN_LEFT and x >= 16) or (i == WallTops.RAIL_DOWN_RIGHT and x < 16):
							wrong += 1
			if solid < 400 or solid > 1000 or wrong > 0:
				return "%s: railing %d has %d solid pixels of 1024, %d of them on the wrong half" % [kit, i, solid, wrong]
		var spec := InteriorTiles.wall_top_spec(str(kit))
		var t: Array = k["wall_top"]
		var at := func(p: Array) -> Color: return atlas.get_pixel(int(t[0]) * 32 + int(p[0]) * 2, int(t[1]) * 32 + int(p[1]) * 2)
		var edge: Color = at.call(spec["rim"][0])
		var fill: Color = at.call(spec["fill"])
		if edge.a < 1.0 or fill.a < 1.0 or edge.get_luminance() > fill.get_luminance() - 0.15:
			return "%s: a wall's edge (%s) should be clearly darker than its top (%s)" % [kit, edge.to_html(false), fill.to_html(false)]
		var err := _top_pixels_error(["###########", "#===#==U==#", "#...#.....#", "#...=.....#", "#.........#", "####...####", "#==#...#==#", "#..#...#..#", "###########"], k, atlas, spec)
		if not err.is_empty():
			return "%s: %s" % [kit, err]
	return ""
