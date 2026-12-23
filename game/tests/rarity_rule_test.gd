extends Node

## game/tests/rarity_rule_test.gd — wild Pokémon are as rare as the real games make them (Item 231, Decision 159)
## Contract: docs/design_encounters_and_haunted_zones.md §2. No ROM needed; the toughness case runs only with the cache.

const SpawnDirectorRef := preload("res://encounters/spawn_director.gd")
const CellClassifierRef := preload("res://world/cell_classifier.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const TABLES := "res://config/spawn_tables.json"
const WEIGHTS: Array[int] = [60, 40, 30, 15]
const VERY_RARE := 15
## The first four cities, named, so that a later city doesn't move the numbers below.
const CITIES: Array[String] = ["city:washington-dc", "city:philadelphia", "city:pittsburgh", "city:new-york"]
const SHARE := 0.116
const SHARE_SLACK := 0.005
const SHARE_MOST := 0.18
const FIXED_MOST := 0.10

func _fail(msg: String) -> bool:
	push_error("FAIL [rarity_rule_test]: " + msg)
	return false

func run_test() -> bool:
	var tables: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLES))
	var weights := {}
	var err := _one_weight_each(tables, weights)
	if err != "":
		return _fail(err)
	# The falsifier: one very rare species made common in one zone must not pass.
	var broken: Dictionary = tables.duplicate(true)
	for e_v in broken["zones"]["wilds"]["regular"]:
		if int(e_v["weight"]) == VERY_RARE:
			e_v["weight"] = 60
			break
	if _one_weight_each(broken, {}) == "":
		return _fail("a species with two weights passed")
	err = _very_rare_share()
	if err != "":
		return _fail(err)
	err = _fixed_places(weights)
	if err != "":
		return _fail(err)
	err = _never_commoner_than_its_strength(weights)
	return true if err == "" else _fail(err)

## Every weight is one of the four, and a species weighs the same in every zone and pool.
func _one_weight_each(tables: Dictionary, weights: Dictionary) -> String:
	for zone in tables["zones"]:
		for pool in ["regular", "haunted"]:
			for e_v in tables["zones"][zone].get(pool, []):
				var dex := int(e_v["dex"])
				var w := int(e_v["weight"])
				if not WEIGHTS.has(w):
					return "#%d weighs %d in %s; only 60, 40, 30 and 15 exist" % [dex, w, zone]
				if int(weights.get(dex, w)) != w:
					return "#%d weighs %d in %s and %d elsewhere" % [dex, w, zone, int(weights[dex])]
				weights[dex] = w
	return ""

## Over the 72 neighbourhoods and streets, by day: how often a wild meeting is with a very rare species.
func _very_rare_share() -> String:
	var total := 0.0
	var areas := 0
	for pid in CITIES:
		var region := str(CellClassifierRef.resolve_region_and_place(0, 0, pid).get("region", NeighbourhoodsRef.place_region(pid)))
		for a_v in NeighbourhoodsRef.city(pid).get("neighbourhoods", []) + NeighbourhoodsRef.routes_of(pid):
			var zone := str((a_v as Dictionary).get("zone", ""))
			var all := 0
			var rare := 0
			for e in SpawnDirectorRef.filter_pool(zone, "regular", CellClassifierRef.place_baseline_biome(pid), region):
				all += int(e["weight"])
				rare += int(e["weight"]) if int(e["weight"]) == VERY_RARE else 0
			if all == 0:
				return "%s (%s) has no wild Pokémon by day" % [str(a_v["id"]), zone]
			var share := float(rare) / float(all)
			if share > SHARE_MOST:
				return "%s: %.1f in 100 meetings are with a very rare species; the most is %.0f" % [str(a_v["id"]), share * 100.0, SHARE_MOST * 100.0]
			total += share
			areas += 1
	if areas != 72:
		return "%d neighbourhoods and streets; expected 72" % areas
	if absf(total / areas - SHARE) > SHARE_SLACK:
		return "%.2f in 100 meetings are with a very rare species; expected %.1f, give or take %.1f" % [total / areas * 100.0, SHARE * 100.0, SHARE_SLACK * 100.0]
	return ""

## A species that is very rare in the wild, or lives in no zone, stands in one fixed place of a city at most, and together they fill at most a tenth.
func _fixed_places(weights: Dictionary) -> String:
	for pid in CITIES:
		var stands := {}
		var places := 0
		var rare := 0
		for f in _map_files("res://data/caricature/" + NeighbourhoodsRef.place_slug(pid)):
			var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f))
			for p_v in doc.get("street_pokemon", []):
				var dex := int(p_v["dex"])
				places += 1
				if int(weights.get(dex, VERY_RARE)) != VERY_RARE:
					continue
				rare += 1
				if stands.has(dex):
					return "%s: #%d is very rare and stands in %s and in %s" % [pid, dex, stands[dex], f.get_file()]
				stands[dex] = f.get_file()
		if places == 0 or float(rare) / float(places) > FIXED_MOST:
			return "%s: %d of its %d street Pokémon are very rare species; the most is a tenth" % [pid, rare, places]
	return ""

func _map_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_map_files(dir.path_join(d)))
	return out

## With the cache: base stats added up and the games' own catch rate each allow a weight at most, and the lower one holds.
func _never_commoner_than_its_strength(weights: Dictionary) -> String:
	if AssetDBRef.species(1).is_empty():
		return ""
	for dex in weights:
		var sp: Dictionary = AssetDBRef.species(int(dex))
		var bst := 0
		var stats: Variant = sp.get("base_stats", {})
		for v in ((stats as Dictionary).values() if stats is Dictionary else stats as Array):
			bst += int(v)
		var rate := int(sp.get("catch_rate", 0))
		var by_stats := 60 if bst < 330 else (40 if bst < 420 else (30 if bst < 485 else 15))
		var by_rate := 60 if rate >= 150 else (40 if rate >= 90 else (30 if rate >= 46 else 15))
		if int(weights[dex]) > mini(by_stats, by_rate):
			return "#%d weighs %d; its stats (%d) and catch rate (%d) allow %d" % [int(dex), int(weights[dex]), bst, rate, mini(by_stats, by_rate)]
	return ""
