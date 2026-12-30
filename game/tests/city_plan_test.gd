extends Node

## game/tests/city_plan_test.gd — A whole city's rules C1–C9 and G1 (Item 240 / M312, F214, F215, Decision 165)
## Contract: docs/design_neighbourhoods_and_caricature.md §5.9.

const CityPlanCheck := preload("res://world/caricature/city_plan_check.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")

const CITY := "city:new-york"
const MIDTOWN := "hood:new-york:midtown"
const CHINATOWN := "hood:new-york:chinatown"
const GRAND_CENTRAL := "hood:new-york:grand-central"
const BRIDGE := "route:new-york:brooklyn-bridge#1"


func _fail(msg: String) -> bool:
	push_error("city_plan_test: " + msg)
	return false


static func _with(maps: Dictionary, id: String, change: Callable) -> Dictionary:
	var out := maps.duplicate()
	out[id] = (maps[id] as Dictionary).duplicate(true)
	change.call(out[id])
	return out


static func _put(map: Dictionary, x: int, y: int, letter: String) -> void:
	var row := str(map["rows"][y])
	map["rows"][y] = row.substr(0, x) + letter + row.substr(x + 1)


## `maps` breaks `rule`, and the note says where.
func _breaks(rule: String, maps: Dictionary, what: String) -> bool:
	var r := CityPlanCheck.check(CITY, maps)
	var got: Array = r["failed_rules"]
	if not (rule in got) or bool(r["ok"]):
		return _fail("%s must fail %s, got %s" % [what, rule, str(got)])
	if not (r["notes"] as Array).any(func(n: String) -> bool: return n.begins_with(rule + " ")):
		return _fail("%s fails %s without saying where" % [what, rule])
	return true


func run_test() -> bool:
	Neighbourhoods.set_config_path_for_tests("")
	for pid in Neighbourhoods.city_ids():
		if not Neighbourhoods.is_ready(pid):
			continue
		var stand_ins := {}
		for a_v in Neighbourhoods.areas_of(pid):
			var a: Dictionary = a_v
			stand_ins[str(a["id"])] = CityPlanCheck.stand_ins(CaricatureMap.compile(a, CaricatureMap.load_map(CaricatureMap.resolve_map_path(str(a["map"])))), a)
		var r := CityPlanCheck.check(pid, {}, stand_ins)
		if not bool(r["ok"]):
			return _fail("%s\n  %s" % [CityPlanCheck.line(r), "\n  ".join(PackedStringArray(r["notes"]))])
	var before := CityPlanCheck.before()
	for list in [before["borders"].keys(), before["stand_ins"].keys(), before["boxes"]]:
		for id in list:
			if not (str(id).contains("washington-dc") or str(id).contains("philadelphia")):
				return _fail("%s has a row among the maps drawn before these rules; a new city gets none" % id)

	var maps := CityPlanCheck.maps_of(CITY)
	var w := str(maps[BRIDGE]["rows"][0]).length()

	# C1: the river stops at the line on three tiles; and the deck turns from paving to road.
	var wet: Array[int] = []
	for y in range((maps[BRIDGE]["rows"] as Array).size()):
		if str(maps[BRIDGE]["rows"][y])[w - 1] == "~":
			wet.append(y)
	if wet.size() < 3:
		return _fail("the Brooklyn Bridge's map no longer has the river at its east edge")
	if not _breaks("C1", _with(maps, BRIDGE, func(m: Dictionary) -> void: for y in wet.slice(0, 3): _put(m, w - 1, y, "T")), "a river that stops at the line"):
		return false
	var deck := -1
	for y in range((maps[BRIDGE]["rows"] as Array).size()):
		if str(maps[BRIDGE]["rows"][y])[w - 1] == "#":
			deck = y
	if deck < 0:
		return _fail("the Brooklyn Bridge's deck no longer reaches its map's east edge")
	if not _breaks("C1", _with(maps, BRIDGE, func(m: Dictionary) -> void: _put(m, w - 1, deck, "=")), "a deck that turns into a road at the line"):
		return false

	# C2: the same town, declared as the box round it.
	if not _breaks("C2", _with(maps, MIDTOWN, func(m: Dictionary) -> void:
		var b := CityPlanCheck._box(CityPlanCheck._town_tiles(m))
		m["town"] = [[b.position.x, b.position.y, b.size.x, b.size.y]]), "a town that is a box"):
		return false

	# C3 and C4: one neighbourhood drawn twice.
	var twin := func(m: Dictionary) -> void:
		for k in ["rows", "town", "objects", "fixtures"]:
			m[k] = maps[GRAND_CENTRAL][k]
	if not _breaks("C3", _with(maps, CHINATOWN, twin), "one street plan drawn twice") or not _breaks("C4", _with(maps, CHINATOWN, twin), "the same things on the same tiles"):
		return false

	# C5: a path tile dropped on every third tile of open grass and paving.
	if not _breaks("C5", _with(maps, MIDTOWN, func(m: Dictionary) -> void:
		var rows: Array = m["rows"]
		for y in range(4, rows.size() - 4, 3):
			for x in range(4, str(rows[y]).length() - 4, 3):
				if str(rows[y])[x] in ".#":
					_put(m, x, y, "-")), "scattered ground"):
		return false

	# C6: one sign in four neighbourhoods; and one sign twice in a map.
	var four := maps
	var n := 0
	for id in maps:
		if str(id).begins_with("hood:") and n < 4:
			four = _with(four, id, func(m: Dictionary) -> void: m["signs"][0]["text"] = "Back Lane")
			n += 1
	if not _breaks("C6", four, "one sign in four neighbourhoods"):
		return false
	if not _breaks("C6", _with(maps, MIDTOWN, func(m: Dictionary) -> void: m["signs"][1]["text"] = m["signs"][0]["text"]), "one sign twice in a map"):
		return false

	# C7: a neighbourhood with five item balls; and a street with none.
	var five := func(m: Dictionary) -> void:
		var left := 5
		for y in range((m["rows"] as Array).size()):
			for x in range(str(m["rows"][y]).length()):
				if str(m["rows"][y])[x] == "!":
					left -= 1
					if left < 0:
						_put(m, x, y, ".")
	if not _breaks("C7", _with(maps, MIDTOWN, five), "a neighbourhood with five item balls"):
		return false
	if not _breaks("C7", _with(maps, BRIDGE, func(m: Dictionary) -> void: for y in range((m["rows"] as Array).size()): m["rows"][y] = str(m["rows"][y]).replace("!", ".")), "a street with no item ball"):
		return false

	# C8 (F234): a neighbourhood whose trees, rocks and boulders are cleared for the player; and a city with a row that lets it have none, which no city may have now.
	var town := "city:philadelphia"
	var theirs := CityPlanCheck.maps_of(town)
	var bare := func(m: Dictionary) -> void:
		for y in range((m["rows"] as Array).size()):
			m["rows"][y] = str(m["rows"][y]).replace("k", ".").replace("r", ".").replace("o", ".")
	var r8 := CityPlanCheck.check(town, _with(theirs, "hood:philadelphia:fairmount", bare))
	if r8["failed_rules"] != ["C8"] or not (r8["notes"] as Array).any(func(n8: String) -> bool: return n8.begins_with("C8 hood:philadelphia:fairmount: 0 ")):
		return _fail("a neighbourhood with nothing to work out must fail C8 alone and be named, got %s %s" % [str(r8["failed_rules"]), str(r8["notes"])])
	if not (before["no_puzzles"] as Dictionary).is_empty():
		return _fail("no city may have a row that lets it have nothing to work out: every ready city has been drawn with something in every neighbourhood")
	before["no_puzzles"][CITY] = 1
	var told := _breaks("C8", maps, "a row that allows more than there is")
	(before["no_puzzles"] as Dictionary).erase(CITY)
	if not told:
		return false

	# C9 (F242): each flight of a neighbourhood in turn, first with trees along its foot, then along its top; and a row that allows more than there is.
	var burgh := "city:pittsburgh"
	var mill := "hood:pittsburgh:carrie-furnace"
	var hill := CityPlanCheck.maps_of(burgh)
	for side in [-1, 1]:
		var shut := func(m: Dictionary) -> void:
			var was: Array = (m["rows"] as Array).duplicate()
			for y in range(1, was.size() - 1):
				for x in range(str(was[y]).length()):
					if not str(was[y])[x] in "sS" and str(was[y - side])[x] in "sS":
						_put(m, x, y, "T")
		var r9 := CityPlanCheck.check(burgh, _with(hill, mill, shut))
		if not ("C9" in (r9["failed_rules"] as Array)) or int(r9["dead_stairs"]) == 0 or not (r9["notes"] as Array).any(func(n9: String) -> bool: return n9.begins_with("C9 %s: the stairs at " % mill)):
			return _fail("stairs with trees %s them must fail C9 and be named, got %s %s" % ["above" if side < 0 else "below", str(r9["failed_rules"]), str(r9["notes"])])
	before["dead_stairs"][CITY] = 1
	var counted := _breaks("C9", maps, "a row that allows more stairs to nowhere than there are")
	(before["dead_stairs"] as Dictionary).erase(CITY)
	if not counted:
		return false

	# G1: one loose road tile in the grass has no piece in the games' art, and the count says so.
	var area := Neighbourhoods.area(MIDTOWN)
	var drawn := CaricatureMap.compile(area, maps[MIDTOWN])
	var cls: PackedByteArray = drawn["class"]
	var mw := int(drawn["w"])
	var spot := -1
	for i in range(8 * mw, cls.size() - 8 * mw):
		if i % mw >= 8 and i % mw < mw - 8 and [i - mw, i - 1, i, i + 1, i + mw].all(func(j: int) -> bool: return cls[j] == TileSynth2.TILE_GRASS):
			spot = i
			break
	if spot < 0:
		return _fail("Midtown has no open grass to drop a road tile on")
	var lonely := _with(maps, MIDTOWN, func(m: Dictionary) -> void: _put(m, spot % mw, spot / mw, "="))
	var one := CityPlanCheck.stand_ins(CaricatureMap.compile(area, lonely[MIDTOWN]), area)
	if one != 1:
		return _fail("one loose road tile must count as 1 stand-in, got %d" % one)
	var g := CityPlanCheck.check(CITY, maps, {MIDTOWN: one})
	if not ("G1" in (g["failed_rules"] as Array)):
		return _fail("one stand-in in a new city must fail G1, got %s" % str(g["failed_rules"]))

	# F235: a wall runs right up to the small tree, cracked rock or boulder that stands in its gap. It has no end of its own there.
	for letter in ["k", "r", "o"]:
		var gap := _with(maps, MIDTOWN, func(m: Dictionary) -> void: _put(m, spot % mw - 1, spot / mw, "^"); _put(m, spot % mw, spot / mw, letter); _put(m, spot % mw + 1, spot / mw, "^"))
		var made := CaricatureMap.compile(area, gap[MIDTOWN])
		var sides := {}
		for cell in Neighbourhoods.block_cells(area):
			var t: PackedByteArray = CaricatureMap.cell_result(made, cell, area)["tiles"]
			for i in range(3, t.size() - 3, 3):
				if (i / 3) % 32 in range(1, 31) and t[i] in [TileSynth2.TILE_CUT_TREE, TileSynth2.TILE_SMASH_ROCK, TileSynth2.TILE_BOULDER] and t[i - 3] == TileSynth2.TILE_CLIFF and t[i + 3] == TileSynth2.TILE_CLIFF:
					sides = {"west": t[i - 1] & 2, "east": t[i + 5] & 8}
		if sides != {"west": 2, "east": 8}:
			return _fail("the wall beside '%s' should run up to it on both sides, got %s" % [letter, str(sides)])
	return _railings_stand_on_the_bank() and _no_grass_between_a_street_and_a_building()


## F237: an upright railing's picture stands at the right edge of its tile, so along a bank on the left it has to be mirrored.
func _railings_stand_on_the_bank() -> bool:
	var seen := {true: 0, false: 0}
	for a_v in Neighbourhoods.areas_of("city:pittsburgh"):
		var a: Dictionary = a_v
		var made := CaricatureMap.compile(a, CaricatureMap.load_map(CaricatureMap.resolve_map_path(str(a["map"]))))
		var cls: PackedByteArray = made["class"]
		var w := int(made["w"])
		for f_v in made["fixtures"]:
			var f: Dictionary = f_v
			var at := int(f["y"]) * w + int(f["x"])
			if not str(f["kind"]).ends_with("_fence_v"):
				if f.has("mirrored"):
					return _fail("%s: only an upright railing is ever mirrored, got %s" % [a["id"], f["kind"]])
				continue
			var water := [cls[at - 1], cls[at], cls[at + 1]].map(func(c: int) -> bool: return c == TileSynth2.TILE_WATER)
			if water[0] == water[2]:
				continue
			# With land on the left and water on the right, a railing over the water belongs at its left edge; on land it belongs at its right one.
			var left: bool = water[2] if water[1] else water[0]
			seen[left] += 1
			if bool(f.get("mirrored", false)) != left:
				return _fail("%s: the railing at %d,%d stands %s" % [a["id"], f["x"], f["y"], "out in the water, away from the bank it guards"])
	if seen[true] < 10 or seen[false] < 10:
		return _fail("Pittsburgh's rivers should have railings on both banks, got %s" % str(seen))
	return true


## F240: a street or a pavement that touches a building standing on paving has no grass edge on that side.
func _no_grass_between_a_street_and_a_building() -> bool:
	var paved := [TileSynth2.TILE_PLAZA, TileSynth2.TILE_ROAD]
	var seen := 0
	for id in ["hood:pittsburgh:north-shore", "hood:pittsburgh:the-point"]:
		var a := Neighbourhoods.area(id)
		var made := CaricatureMap.compile(a, CaricatureMap.load_map(CaricatureMap.resolve_map_path(str(a["map"]))))
		var ground: PackedByteArray = made["ground_class"]
		var cls: PackedByteArray = made["class"]
		var w := int(made["w"])
		var origin: Vector2i = made["origin"]
		for cell in Neighbourhoods.block_cells(a):
			var t: PackedByteArray = CaricatureMap.cell_result(made, cell, a)["tiles"]
			for i in 1024:
				var at := ((origin.y + int(made["rows"]) - 1 - cell.y) * 32 + i / 32) * w + (cell.x - origin.x) * 32 + i % 32
				if t[i * 3] != TileSynth2.TILE_ROAD or at < w or cls[at - w] != TileSynth2.TILE_STAMP or not (ground[at - w] in paved):
					continue
				seen += 1
				if (t[i * 3 + 2] & 1) == 0:
					return _fail("%s: the street at %d,%d shows a strip of grass along the building above it" % [id, at % w, at / w])
	if seen < 10:
		return _fail("two of Pittsburgh's neighbourhoods should have streets right under buildings, got %d tiles" % seen)
	return true
