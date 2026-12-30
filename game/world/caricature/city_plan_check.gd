extends RefCounted

## game/world/caricature/city_plan_check.gd — What one map can't show on its own (Item 240 / M312, F214, F215, Decision 165).
## Contract: docs/design_neighbourhoods_and_caricature.md §5.9.
## Every other map rule looks at one map. These look at a whole city laid out on its grid, and at one map beside another:
##   C1  the ground carries over: where two maps meet, water meets water and a road stays the same road
##   C2  a town is not a box: its land leaves some of the rectangle round it empty
##   C3  no two neighbourhoods share a street plan (the roads and paths themselves: a city is paved from wall to wall, and paving is not a plan)
##   C4  no two neighbourhoods have the same things on the same tiles
##   C5  no scattered ground: a tile of paving, path, sand or grass has a neighbour of its own kind
##   C6  a sign says something once in a map, and in at most three maps of its city
##   C7  there is something to find: a neighbourhood shows at least six item balls, and a street or a camp at least one
##   C8  there is something to work out: a neighbourhood has at least two of a small tree, a cracked rock and a boulder in somebody's way
##   C9  a flight of stairs leads somewhere: there is ground at both of its ends (F242)
##   G1  no ground the games' own art has no piece for (a path, road, pond or fence one tile across, a pier not two wide)

const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")

const TILE_MAP_PATH := "res://config/emerald_tile_map.json"
const CELL := 32
const STREETS := "=-"
const CLOSED := "T~F^"
const GROUND := "=#-:.,"
const MAX_WATER_STOPS := 2
const MAX_BOX_SHARE := 0.95
const MAX_SAME_PLAN := 0.50
const MAX_SAME_THINGS := 0.10
const MAX_LONE_GROUND := 0.02
const MAX_MAPS_PER_SIGN := 3
const MIN_BALLS_IN_HOOD := 6
const MIN_BALLS_ELSEWHERE := 1
const PUZZLES := "kro"
const MIN_PUZZLES_IN_HOOD := 2
const STAIRS := "sS"
const PLAN_SHIFT := 4
const PLAN_SPAN := 256
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

## Maps drawn before these rules, and approved as they stand: {borders, boxes, signs, stand_ins, awaiting_redraw, no_puzzles, dead_stairs}. A number in it may fall,
## never rise, and a new city gets no row. A city awaiting its redraw is held to C1 alone; its row goes with the redraw.
const BEFORE_PATH := "res://config/city_plan_baselines.json"

static var _before: Dictionary = {}
static var _pieces: Dictionary = {}


static func before() -> Dictionary:
	if _before.is_empty():
		_before = JSON.parse_string(FileAccess.get_file_as_string(BEFORE_PATH))
	return _before


static func maps_of(place_id: String) -> Dictionary:
	var out := {}
	for a_v in Neighbourhoods.areas_of(place_id):
		var a: Dictionary = a_v
		out[str(a["id"])] = CaricatureMap.load_map(CaricatureMap.resolve_map_path(str(a.get("map", ""))))
	return out


## Runs every rule over one city. `maps` (area id -> map) and `stand_ins` (area id -> count) can be handed in by a test.
static func check(place_id: String, maps: Dictionary = {}, stand_ins: Dictionary = {}) -> Dictionary:
	if maps.is_empty():
		maps = maps_of(place_id)
	var hoods: Array[String] = []
	var areas := {}
	for a_v in Neighbourhoods.areas_of(place_id):
		var a: Dictionary = a_v
		areas[str(a["id"])] = a
		if str(a["id"]).begins_with("hood:"):
			hoods.append(str(a["id"]))
	var notes: Array[String] = []
	var failed: Array[String] = []
	var out := {"place_id": place_id, "notes": notes, "failed_rules": failed}

	var b := _borders(areas, maps, notes)
	out["borders"] = b.x
	out["borders_broken"] = b.y
	if b.y > int(before()["borders"].get(place_id, 0)):
		failed.append("C1")
	out["awaiting_redraw"] = place_id in before()["awaiting_redraw"]
	if out["awaiting_redraw"]:
		out["ok"] = failed.is_empty()
		return out

	out["boxes"] = 0
	for id in hoods:
		var share := _box_share(maps[id])
		if share > MAX_BOX_SHARE and not (id in before()["boxes"]):
			out["boxes"] += 1
			notes.append("C2 %s: the town fills %.2f of the box round it; the most is %.2f" % [id, share, MAX_BOX_SHARE])
	if out["boxes"] > 0:
		failed.append("C2")

	var plans := {}
	for id in hoods:
		plans[id] = _plan(maps[id])
	out["same_plan"] = 0.0
	out["same_things"] = 0.0
	for i in range(hoods.size()):
		for j in range(i + 1, hoods.size()):
			var p := _same_plan(plans[hoods[i]], plans[hoods[j]])
			var t := _same_things(maps[hoods[i]], maps[hoods[j]])
			out["same_plan"] = maxf(out["same_plan"], p)
			out["same_things"] = maxf(out["same_things"], t)
			if p > MAX_SAME_PLAN:
				notes.append("C3 %s and %s: %.2f of their streets lie on each other; the most is %.2f" % [hoods[i], hoods[j], p, MAX_SAME_PLAN])
			if t > MAX_SAME_THINGS:
				notes.append("C4 %s and %s: %.2f of their things stand on the same tiles; the most is %.2f" % [hoods[i], hoods[j], t, MAX_SAME_THINGS])
	if out["same_plan"] > MAX_SAME_PLAN:
		failed.append("C3")
	if out["same_things"] > MAX_SAME_THINGS:
		failed.append("C4")

	out["lone_ground"] = 0.0
	for id in maps:
		var l := _lone_ground(maps[id])
		out["lone_ground"] = maxf(out["lone_ground"], l)
		if l > MAX_LONE_GROUND:
			notes.append("C5 %s: %.1f%% of the ground is single scattered tiles; the most is %.1f%%" % [id, l * 100.0, MAX_LONE_GROUND * 100.0])
	if out["lone_ground"] > MAX_LONE_GROUND:
		failed.append("C5")

	out["signs_repeated"] = _repeated_signs(place_id, maps, notes)
	if out["signs_repeated"] > 0:
		failed.append("C6")

	out["few_balls"] = 0
	for id in maps:
		var balls := 0
		for row in maps[id]["rows"]:
			balls += str(row).count("!")
		var least := MIN_BALLS_IN_HOOD if id in hoods else MIN_BALLS_ELSEWHERE
		if balls < least:
			out["few_balls"] += 1
			notes.append("C7 %s: %d item balls to see; the least is %d" % [id, balls, least])
	if out["few_balls"] > 0:
		failed.append("C7")

	out["few_puzzles"] = 0
	for id in hoods:
		var there := 0
		for row in maps[id]["rows"]:
			for letter in PUZZLES:
				there += str(row).count(letter)
		if there < MIN_PUZZLES_IN_HOOD:
			out["few_puzzles"] += 1
			notes.append("C8 %s: %d small trees, cracked rocks and boulders; the least is %d. Put one in the way of a find that can be seen first (§5.9)" % [id, there, MIN_PUZZLES_IN_HOOD])
	var most_without := int(before()["no_puzzles"].get(place_id, 0))
	if out["few_puzzles"] > most_without:
		failed.append("C8")
	elif out["few_puzzles"] < most_without:
		failed.append("C8")
		notes.append("C8 %s: %d neighbourhoods have nothing to work out, and its row in %s allows %d: lower the row" % [place_id, out["few_puzzles"], BEFORE_PATH, most_without])

	out["dead_stairs"] = 0
	for id in maps:
		out["dead_stairs"] += _dead_stairs(id, maps[id], notes)
	var most_dead := int(before()["dead_stairs"].get(place_id, 0))
	if out["dead_stairs"] != most_dead:
		failed.append("C9")
	if out["dead_stairs"] < most_dead:
		notes.append("C9 %s: %d flights lead nowhere, and its row in %s allows %d: lower the row" % [place_id, out["dead_stairs"], BEFORE_PATH, most_dead])

	out["stand_ins"] = 0
	for id in stand_ins:
		var most := int(before()["stand_ins"].get(id, 0))
		var over := int(stand_ins[id]) - most
		out["stand_ins"] += int(stand_ins[id])
		if over > 0:
			if not ("G1" in failed):
				failed.append("G1")
			notes.append("G1 %s: %d tiles of ground the games have no piece for; the most here is %d" % [id, int(stand_ins[id]), most])
	out["ok"] = failed.is_empty()
	return out


## C1. Vector2i(shared borders, borders where the ground does not carry over).
static func _borders(areas: Dictionary, maps: Dictionary, notes: Array[String]) -> Vector2i:
	var at := {}
	for id in areas:
		var a: Dictionary = areas[id]
		var o: Array = a.get("at", [0, 0])
		var c: Array = a["cells"]
		for cy in range(int(c[1])):
			for cx in range(int(c[0])):
				at[Vector2i(int(o[0]) + cx, int(o[1]) + cy)] = id
	var stops := {}
	var turns := {}
	for cell in at:
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var other: Vector2i = cell + d
			if not at.has(other) or at[other] == at[cell]:
				continue
			var k := "%s | %s" % ([at[cell], at[other]] if str(at[cell]) < str(at[other]) else [at[other], at[cell]])
			stops[k] = int(stops.get(k, 0))
			for i in range(CELL):
				var here := _border_tile(areas, maps, at[cell], cell, d, i)
				var there := _border_tile(areas, maps, at[other], other, -d, i)
				if (here == "~") != (there == "~"):
					stops[k] += 1
				if here != there and (not CLOSED.contains(here) or not CLOSED.contains(there)):
					turns[k] = "%s/%s" % [here, there]
	var broken := 0
	for k in stops:
		if int(stops[k]) > MAX_WATER_STOPS or turns.has(k):
			broken += 1
			notes.append("C1 %s: %s" % [k, ("the road changes from one side to the other (%s)" % turns[k]) if turns.has(k) else ("the water stops at the line on %d tiles" % int(stops[k]))])
	return Vector2i(stops.size(), broken)


## The map letter `i` tiles along the side `d` of one 32-tile cell. Cells count north; rows count south.
static func _border_tile(areas: Dictionary, maps: Dictionary, id: String, cell: Vector2i, d: Vector2i, i: int) -> String:
	var a: Dictionary = areas[id]
	var o: Array = a.get("at", [0, 0])
	var rows: Array = maps[id]["rows"]
	var x0 := (cell.x - int(o[0])) * CELL
	var y0 := (int(a["cells"][1]) - 1 - (cell.y - int(o[1]))) * CELL
	if d.x != 0:
		return str(rows[y0 + i])[x0 + (CELL - 1 if d.x > 0 else 0)]
	return str(rows[y0 + (0 if d.y > 0 else CELL - 1)])[x0 + i]


static func _town_tiles(map: Dictionary) -> Dictionary:
	var out := {}
	for r_v in map.get("town", []):
		var r: Array = r_v
		for y in range(int(r[1]), int(r[1]) + int(r[3])):
			for x in range(int(r[0]), int(r[0]) + int(r[2])):
				out[Vector2i(x, y)] = true
	return out


static func _box(tiles: Dictionary) -> Rect2i:
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-1, -1)
	for t in tiles:
		lo = Vector2i(mini(lo.x, t.x), mini(lo.y, t.y))
		hi = Vector2i(maxi(hi.x, t.x), maxi(hi.y, t.y))
	return Rect2i(lo, hi - lo + Vector2i.ONE)


static func _box_share(map: Dictionary) -> float:
	var t := _town_tiles(map)
	return 0.0 if t.is_empty() else float(t.size()) / float(_box(t).get_area())


## The town's road and path tiles, measured from the middle of the box round the town.
static func _plan(map: Dictionary) -> Dictionary:
	var town := _town_tiles(map)
	var box := _box(town)
	var mid := box.position + box.size / 2 - Vector2i(PLAN_SPAN, PLAN_SPAN) / 2
	var on := PackedByteArray()
	on.resize(PLAN_SPAN * PLAN_SPAN)
	var list := PackedInt32Array()
	var rows: Array = map["rows"]
	for t in town:
		if STREETS.contains(str(rows[t.y])[t.x]):
			var i: int = (t.y - mid.y) * PLAN_SPAN + t.x - mid.x
			on[i] = 1
			list.append(i)
	return {"on": on, "list": list}


## C3. Laid middle on middle, moved up to 4 tiles each way: the largest share of the two plans' streets that lie on each other.
static func _same_plan(a: Dictionary, b: Dictionary) -> float:
	var la: PackedInt32Array = a["list"]
	var on: PackedByteArray = b["on"]
	var nb: int = (b["list"] as PackedInt32Array).size()
	var best := 0
	for dy in range(-PLAN_SHIFT, PLAN_SHIFT + 1):
		for dx in range(-PLAN_SHIFT, PLAN_SHIFT + 1):
			var off := dy * PLAN_SPAN + dx
			var n := 0
			for i in la:
				n += on[i + off]
			best = maxi(best, n)
	return float(best) / float(maxi(1, la.size() + nb - best))


## C4.
static func _same_things(a: Dictionary, b: Dictionary) -> float:
	var sets: Array[Dictionary] = []
	for m in [a, b]:
		var s := {}
		for k in ["objects", "fixtures"]:
			for o_v in m.get(k, []):
				var o: Dictionary = o_v
				s["%s@%d,%d" % [str(o.get("stamp", o.get("kind", o.get("building_pending", "")))), int(o["at"][0]), int(o["at"][1])]] = true
		sets.append(s)
	var n := 0
	for k in sets[0]:
		n += 1 if sets[1].has(k) else 0
	return float(n) / float(maxi(1, mini(sets[0].size(), sets[1].size())))


## C5.
static func _lone_ground(map: Dictionary) -> float:
	var rows: Array = map["rows"]
	var h := rows.size()
	var w := str(rows[0]).length()
	var ground := 0
	var lone := 0
	for y in range(h):
		var row := str(rows[y])
		for x in range(w):
			if not GROUND.contains(row[x]):
				continue
			ground += 1
			var found := false
			for d in DIRS:
				var n: Vector2i = Vector2i(x, y) + d
				if n.x >= 0 and n.y >= 0 and n.x < w and n.y < h and str(rows[n.y])[n.x] == row[x]:
					found = true
					break
			lone += 0 if found else 1
	return float(lone) / float(maxi(1, ground))


## C6. Signs that point along a street ("Kelly Drive — north to …") and the streets' own maps may say the same thing again.
static func _repeated_signs(place_id: String, maps: Dictionary, notes: Array[String]) -> int:
	var streets: Array[String] = []
	for r_v in Neighbourhoods.routes_of(place_id):
		streets.append(str((r_v as Dictionary)["name"]) + " — ")
	var where := {}
	var bad := 0
	for id in maps:
		if str(id).begins_with("route:"):
			continue
		var here := {}
		for s_v in maps[id].get("signs", []):
			var text := str((s_v as Dictionary)["text"])
			if here.has(text) and not streets.any(func(s: String) -> bool: return text.begins_with(s)):
				bad += 1
				notes.append("C6 %s: \"%s\" stands there twice" % [id, text])
			here[text] = true
		for text in here:
			where[text] = int(where.get(text, 0)) + 1
	for text in where:
		if int(where[text]) > MAX_MAPS_PER_SIGN and not (text in before()["signs"]):
			bad += 1
			notes.append("C6 \"%s\" stands in %d maps of the city; the most is %d" % [text, int(where[text]), MAX_MAPS_PER_SIGN])
	return bad


## C9. Flights of stairs with no ground at one of their ends. A flight runs either up the map or across it, and something to work out may stand in its way.
static func _dead_stairs(id: String, map: Dictionary, notes: Array[String]) -> int:
	var rows: Array = map["rows"]
	var seen := {}
	var dead := 0
	for y in range(rows.size()):
		for x in range(str(rows[y]).length()):
			if not STAIRS.contains(str(rows[y])[x]) or seen.has(Vector2i(x, y)):
				continue
			var flight: Array[Vector2i] = [Vector2i(x, y)]
			seen[Vector2i(x, y)] = true
			var open := {}
			var i := 0
			while i < flight.size():
				for d in DIRS:
					var n: Vector2i = flight[i] + d
					if n.y < 0 or n.y >= rows.size() or n.x < 0 or n.x >= str(rows[n.y]).length():
						continue
					var letter := str(rows[n.y])[n.x]
					if STAIRS.contains(letter):
						if not seen.has(n):
							seen[n] = true
							flight.append(n)
					elif PUZZLES.contains(letter) or TileSynth2.is_walkable(int((CaricatureMap.TERRAIN_MAP.get(letter, {}) as Dictionary).get("cls", TileSynth2.TILE_VOID))):
						open[d] = true
				i += 1
			if (open.has(Vector2i.UP) and open.has(Vector2i.DOWN)) or (open.has(Vector2i.LEFT) and open.has(Vector2i.RIGHT)):
				continue
			dead += 1
			notes.append("C9 %s: the stairs at %d,%d lead nowhere. Open the ground at their foot and at their top, or take them away" % [id, x, y])
	return dead


## G1. Ground tiles the games' own art has no piece for: the game draws them with a stand-in, which nobody should ever see.
static func stand_ins(compiled: Dictionary, area: Dictionary) -> int:
	if _pieces.is_empty():
		_pieces = (JSON.parse_string(FileAccess.get_file_as_string(TILE_MAP_PATH)) as Dictionary)["tile_map"]
	var org: Vector2i = compiled["origin"]
	var rows := int(compiled["rows"])
	var n := 0
	for rc in range(rows):
		for cc in range(int(compiled["cols"])):
			var cell := Vector2i(org.x + cc, org.y + rows - 1 - rc)
			var res := CaricatureMap.cell_result(compiled, cell, area)
			var b: PackedByteArray = res.get("tiles", PackedByteArray())
			# Behind a landmark's gaps the game draws the ground from the map's own letters (Item 228), so that is the piece to look for there.
			var under: PackedByteArray = res.get("under_tiles", PackedByteArray())
			var box := CaricatureMap.build_stamp_box_mask(cell, res.get("stamps", [])) if under.size() == b.size() else PackedByteArray()
			for i in range(0, b.size(), 3):
				if not b[i] in [4, 7, 8, 10, 15]:
					continue
				var g := under if not box.is_empty() and box[i / 3] == 1 else b
				if not ((_pieces.get(str(g[i]), {}) as Dictionary).get("0", {}) as Dictionary).has(str(g[i + 2])):
					n += 1
	return n


static func line(r: Dictionary) -> String:
	var status := "PASS" if bool(r["ok"]) else ("FAIL " + ",".join(PackedStringArray(r["failed_rules"])))
	if bool(r.get("awaiting_redraw", false)):
		return "CARICATURE_PLAN %s borders_broken=%d/%d awaiting_redraw %s" % [r["place_id"], r["borders_broken"], r["borders"], status]
	return "CARICATURE_PLAN %s borders_broken=%d/%d boxes=%d same_plan=%.2f same_things=%.2f lone_ground=%.3f signs_repeated=%d few_balls=%d few_puzzles=%d dead_stairs=%d stand_ins=%d %s" % [
		r["place_id"], r["borders_broken"], r["borders"], r["boxes"], r["same_plan"], r["same_things"], r["lone_ground"], r["signs_repeated"], r["few_balls"], r["few_puzzles"], r["dead_stairs"], r["stand_ins"], status,
	]
