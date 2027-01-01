extends Node

## game/tests/building_numbers_test.gd — Item 280: a map tile holds a building's number in one byte, so 255 is the largest it can hold.
## A building with a larger number names a shared building of the same kind and size ("as"): the tiles hold that one's number,
## the lists of buildings and doors keep the true one, and a door gives the same finds. A famous building is like no other, so it may
## name any famous one (Item 291): nothing reads a size or a door back from a tile, only the kind.

const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const Doorways := preload("res://explore/doorway_search_service.gd")

const FIXTURE_ROSTER := "res://tests/fixtures/neighbourhoods_fixture.json"
const FIXTURE_MAP := "res://tests/fixtures/caricature_fixture_map.json"

func _why() -> String:
	var wide := 0
	var twin := {}                       # a shared building's id -> one that stands in for it
	for num in TileSynth2.STAMP_TABLE:
		var d: Dictionary = TileSynth2.STAMP_TABLE[num]
		if int(num) <= 255:
			if d.has("as"):
				return "%s fits in a byte and must not name another building" % str(d["id"])
			continue
		wide += 1
		var shared: Dictionary = TileSynth2.STAMP_TABLE.get(int(d.get("as", 0)), {})
		if shared.is_empty() or int(d["as"]) > 255:
			return "%s (%d) needs an \"as\" of 255 or less that is in the table" % [str(d["id"]), num]
		for key in (["kind"] if str(d["kind"]) in ["prop", "landmark"] else ["kind", "w", "h", "door"]):   # a fountain only has to be a prop, a tower only a landmark
			if d.get(key) != shared.get(key):
				return "%s and %s must have the same %s" % [str(d["id"]), str(shared["id"]), key]
		var ruined := str(d["id"]).contains("_ruin")
		if str(d["kind"]) in ["house", "shell", "block"] and Doorways._stamp_family(int(num)) != ("ruined_" if ruined else "standing_") + ("block" if str(d["kind"]) == "block" else "house"):
			return "a door of %s gives the finds of a %s" % [str(d["id"]), Doorways._stamp_family(int(num))]
		twin[str(shared["id"])] = d["id"]
	for num in TileSynth2.STAMP_TABLE:
		if str(TileSynth2.STAMP_TABLE[num]["id"]).begins_with("city_block") and Doorways._stamp_family(int(num)) != "standing_block":
			return "a big city block that still stands must not give a ruined house's finds (F245)"
	if wide == 0:
		return "no building has a number above 255: this test looks at nothing"
	var famous := _famous_above_255()
	if not famous.is_empty():
		return famous
	Neighbourhoods.set_config_path_for_tests(FIXTURE_ROSTER)
	var area := Neighbourhoods.area("hood:fixture-city:north-end")
	var plain := CaricatureMap.load_map(FIXTURE_MAP)
	var other := plain.duplicate(true)
	var swapped: Array[String] = []
	for spot in [["standing_house_s_door1", [42, 10]], ["house_s_c", [48, 10]], ["standing_house_m", [42, 18]]]:
		if not twin.has(spot[0]):
			return "nothing stands in for %s: choose another for this test" % spot[0]
		swapped.append(str(twin[spot[0]]))
		for pair in [[plain, spot[0]], [other, twin[spot[0]]]]:
			for o in ((pair[0] as Dictionary)["objects"] as Array):
				if [int(o["at"][0]), int(o["at"][1])] == spot[1]:
					for k in ["kind", "fate"]:
						(o as Dictionary).erase(k)
					o["stamp"] = pair[1]
	var a := CaricatureMap.compile(area, plain)
	var b := CaricatureMap.compile(area, other)
	if not bool(a["ok"]) or not bool(b["ok"]):
		return "the small test map must compile both ways: %s" % str(a.get("errors", [])) + str(b.get("errors", []))
	for cell in [Vector2i(6, 6), Vector2i(7, 6), Vector2i(6, 7), Vector2i(7, 7)]:
		if CaricatureMap.cell_result(a, cell, area)["tiles"] != CaricatureMap.cell_result(b, cell, area)["tiles"]:
			return "the tiles must be the shared building's, in cell %s" % str(cell)
	var seen := {}
	for s in (b["stamps"] as Array):
		seen[str(TileSynth2.get_stamp_def(int((s as Dictionary)["stamp_id"])).get("id", ""))] = true
	for id in swapped:
		if not seen.has(id):
			return "the list of buildings must keep the true number of %s" % id
	return ""

## Every famous building above 255 lies on a map as it would with a small number: the same walls, gaps and door, the number in "as" in
## the tiles, and its own in the lists. It is laid twice, once as it is and once as number 9 without its "as".
func _famous_above_255() -> String:
	var n := 0
	for num in TileSynth2.STAMP_TABLE:
		var d: Dictionary = TileSynth2.STAMP_TABLE[num]
		if int(num) <= 255 or str(d["kind"]) != "landmark":
			continue
		n += 1
		var plain := d.duplicate()
		plain.erase("as")
		var laid: Array = []
		for pair in [[int(num), d], [9, plain]]:
			var w := int(d["w"]) + 2
			var size := w * (int(d["h"]) + 2)
			var cls := PackedByteArray(); cls.resize(size); cls.fill(TileSynth2.TILE_GRASS)
			var va := PackedByteArray(); va.resize(size)
			var mask := PackedByteArray(); mask.resize(size)
			var stamps: Array[Dictionary] = []
			var doors: Array[Dictionary] = []
			CaricatureMap._write_stamp(pair[0], pair[1], 1, 1, Vector2i.ZERO, int(d["h"]) + 2, 0, false, false, "", str(d["id"]), cls, va, mask, w, stamps, doors)
			laid.append({"cls": cls, "var": va, "mask": mask, "stamps": stamps, "doors": doors})
		var big: Dictionary = laid[0]
		var small: Dictionary = laid[1]
		if big["cls"] != small["cls"]:
			return "%s doesn't lie as it would with a small number" % str(d["id"])
		for i in (big["cls"] as PackedByteArray).size():
			var c := int(big["cls"][i])
			if c == TileSynth2.TILE_STAMP and (int(big["var"][i]) != int(d["as"]) or int(small["var"][i]) != 9 or big["mask"][i] != small["mask"][i]):
				return "a tile of %s doesn't hold %d, or isn't solid where it was" % [str(d["id"]), int(d["as"])]
			if c == TileSynth2.TILE_DOOR and (big["var"][i] != small["var"][i] or int(big["mask"][i]) != int(d["as"])):
				return "the door of %s doesn't hold %d" % [str(d["id"]), int(d["as"])]
		if int((big["stamps"] as Array)[0]["stamp_id"]) != int(num) or (big["doors"] as Array).size() != (small["doors"] as Array).size():
			return "the lists must keep the true number of %s" % str(d["id"])
		for dv in (big["doors"] as Array):
			if int((dv as Dictionary)["stamp_id"]) != int(num):
				return "the door list must keep the true number of %s" % str(d["id"])
		if Doorways._stamp_family(int(num)) != "landmark":
			return "%s gives the finds of a %s" % [str(d["id"]), Doorways._stamp_family(int(num))]
	return "" if n > 0 else "no famous building has a number above 255: this test looks at nothing"

func run_test() -> bool:
	var why := _why()
	Neighbourhoods.set_config_path_for_tests("")
	if not why.is_empty():
		push_error("building_numbers_test: " + why)
	return why.is_empty()
