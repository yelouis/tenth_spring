extends Node

## game/tests/area_level_band_test.gd — Team-Relative Area Level Invariance (Item 187 / Decision 142) & Route Cost Helpers
## Contract: docs/implementation_plan_caricature_rollout.md §5.11; docs/implementation_plan_travel_and_time.md §(i), §(k)

const SpawnDirector := preload("res://encounters/spawn_director.gd")
const LevelRule := preload("res://encounters/level_rule.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")

const TEST_NH_PATH: String = "user://test/area_level_band_test_nh.json"
const TEST_DB_PATH: String = "user://test/area_level_band_test.db"
const TEST_DB_TMP: String = "user://test/area_level_band_test.db.tmp"

static func _fake_species(dex: int) -> Dictionary:
	return {"dex": dex, "types": ["normal"], "gender_rate": 4, "base_exp": 64, "growth_rate_id": 4, "ev_yield": {"atk": 1}, "base_stats": {"hp": 60, "atk": 60, "def": 60, "spa": 60, "spd": 60, "spe": 60}, "abilities": [1]}

func _cleanup() -> void:
	Neighbourhoods.set_config_path_for_tests("")
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var abs_p := ProjectSettings.globalize_path(TEST_DB_PATH + str(suf))
		if FileAccess.file_exists(abs_p): DirAccess.remove_absolute(abs_p)
	if FileAccess.file_exists(TEST_NH_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_NH_PATH))
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _seed_lv20_party(starter_place: String) -> void:
	DB.close()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", starter_place)
	var rng := RandomNumberGenerator.new(); rng.seed = 68187
	var m := PokemonRef.generate_wild(607, 20, rng, {"uid": "alb_p20", "species_data": _fake_species(607)})
	m.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}]
	DB.save_pokemon_instance(m)
	DB.set_party_slots([m.uid])

func run_test() -> bool:
	_cleanup()
	_seed_lv20_party("city:washington-dc")
	var expected_t: int = LevelRule.trainer_level_for_db(DB)
	var expected_band: Vector2i = LevelRule.wild_band(expected_t, false, "day", 0)
	if expected_t != 16 or expected_band != Vector2i(6, 16):
		push_error("FAIL: expected T=16 band=(6, 16) for Lv 20 party / 0 cities, got T=%d band=%s" % [expected_t, str(expected_band)])
		_cleanup()
		return false

	# 1. Every DC area gets the same team-relative band (Decision 142)
	var rng := RandomNumberGenerator.new(); rng.seed = 68001
	var dc_areas := [
		"camp:washington-dc", "hood:washington-dc:national-mall", "hood:washington-dc:tidal-basin",
		"hood:washington-dc:lincoln-memorial", "hood:washington-dc:dupont-circle", "hood:washington-dc:capitol-hill",
		"hood:washington-dc:union-station", "hood:washington-dc:georgetown", "hood:washington-dc:woodley-park",
	]
	for aid in dc_areas:
		var r := SpawnDirector.roll_encounter({"area_id": aid, "starter_place_id": "city:washington-dc", "zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "day", "haunt_stage": 0, "trainer_level": expected_t}, rng)
		var got_band: Vector2i = r.get("level_band", Vector2i.ZERO) as Vector2i
		if got_band != expected_band:
			push_error("FAIL: area %s expected band %s, got %s" % [aid, str(expected_band), str(got_band)])
			_cleanup()
			return false

	# 2. Every DC route (bare id and #1 leg id) gets the same team-relative band
	var dc_routes := [
		"route:washington-dc:pennsylvania-avenue", "route:washington-dc:massachusetts-avenue",
		"route:washington-dc:monument-grounds", "route:washington-dc:constitution-gardens",
		"route:washington-dc:west-potomac-park", "route:washington-dc:upper-senate-park",
		"route:washington-dc:potomac-riverfront", "route:washington-dc:q-street",
		"route:washington-dc:connecticut-avenue", "route:washington-dc:rock-creek-trail",
	]
	for rid in dc_routes:
		for key in [rid, rid + "#1"]:
			var r := SpawnDirector.roll_encounter({"area_id": key, "starter_place_id": "city:washington-dc", "zone": "wilds", "biome": "city", "region": "South Atlantic", "time_band": "day", "haunt_stage": 0, "trainer_level": expected_t}, rng)
			var got_band: Vector2i = r.get("level_band", Vector2i.ZERO) as Vector2i
			if got_band != expected_band:
				push_error("FAIL: route %s expected band %s, got %s" % [key, str(expected_band), str(got_band)])
				_cleanup()
				return false

	# 3. Every starter city gets the exact same band (no distance cliff)
	for starter_pid in ["city:washington-dc", "city:philadelphia", "city:boston", "city:seattle"]:
		DB.set_db_meta("starter_place", starter_pid)
		var t_s: int = LevelRule.trainer_level_for_db(DB)
		var b_s: Vector2i = LevelRule.wild_band(t_s, false, "day", 0)
		if t_s != expected_t or b_s != expected_band:
			push_error("FAIL: starter %s expected T=%d band=%s, got T=%d band=%s" % [starter_pid, expected_t, str(expected_band), t_s, str(b_s)])
			_cleanup()
			return false

	# 4. Route walk minutes (foot & bicycle) and waypost_minutes_from_area (unchanged)
	var exp_route_mins := {
		"route:washington-dc:monument-grounds": [3, 2],
		"route:washington-dc:pennsylvania-avenue": [6, 3],
		"route:washington-dc:constitution-gardens": [4, 2],
		"route:washington-dc:west-potomac-park": [4, 2],
		"route:washington-dc:upper-senate-park": [3, 2],
		"route:washington-dc:q-street": [7, 4],
		"route:washington-dc:connecticut-avenue": [6, 3],
		"route:washington-dc:massachusetts-avenue": [9, 5],
		"route:washington-dc:rock-creek-trail": [8, 4],
		"route:washington-dc:potomac-riverfront": [7, 4],
	}
	for rid in exp_route_mins.keys():
		var pair: Array = exp_route_mins[rid]
		var foot_m: int = NeighbourhoodProgress.route_walk_minutes(rid, false)
		var bike_m: int = NeighbourhoodProgress.route_walk_minutes(rid, true)
		var leg_m: int = NeighbourhoodProgress.route_walk_minutes(rid + "#1", false)
		if foot_m != int(pair[0]) or bike_m != int(pair[1]) or leg_m != int(pair[0]):
			push_error("FAIL: route_walk_minutes(%s) expected foot=%d bike=%d, got foot=%d bike=%d leg=%d" % [rid, int(pair[0]), int(pair[1]), foot_m, bike_m, leg_m])
			_cleanup()
			return false

	if NeighbourhoodProgress.trip_minutes("city:washington-dc", "camp:washington-dc", "hood:washington-dc:georgetown", false) != 10:
		push_error("FAIL: Camp->Georgetown foot trip expected 10 min")
		_cleanup()
		return false
	if NeighbourhoodProgress.trip_minutes("city:washington-dc", "camp:washington-dc", "hood:washington-dc:georgetown", true) != 5:
		push_error("FAIL: Camp->Georgetown bike trip expected 5 min")
		_cleanup()
		return false
	if NeighbourhoodProgress.waypost_minutes_from_area("city:washington-dc", "camp:washington-dc") != 0:
		push_error("FAIL: waypost_minutes_from_area(camp) expected 0")
		_cleanup()
		return false
	if NeighbourhoodProgress.waypost_minutes_from_area("city:washington-dc", "hood:washington-dc:georgetown") != 10:
		push_error("FAIL: waypost_minutes_from_area(georgetown) expected 10")
		_cleanup()
		return false
	if NeighbourhoodProgress.waypost_minutes_from_area("city:washington-dc", "route:washington-dc:q-street#1") != 7:
		push_error("FAIL: waypost_minutes_from_area(q-street#1) expected 7, got %d" % NeighbourhoodProgress.waypost_minutes_from_area("city:washington-dc", "route:washington-dc:q-street#1"))
		_cleanup()
		return false

	# 5. Shifting Georgetown's block cell ("at") OR real "anchor" leaves the team-relative band UNCHANGED
	var raw_txt := FileAccess.get_file_as_string(Neighbourhoods.DEFAULT_CONFIG_PATH)
	var doc: Dictionary = JSON.parse_string(raw_txt) as Dictionary
	for c in doc["cities"]:
		if str(c.get("place_id", "")) == "city:washington-dc":
			for h in c["neighbourhoods"]:
				if str(h.get("id", "")) == "hood:washington-dc:georgetown":
					h["at"] = [int(h["at"][0]) + 500, int(h["at"][1]) + 500]
	var f1 := FileAccess.open(TEST_NH_PATH, FileAccess.WRITE)
	f1.store_string(JSON.stringify(doc)); f1.close()
	Neighbourhoods.set_config_path_for_tests(TEST_NH_PATH)
	var band_after_at_shift: Vector2i = LevelRule.wild_band(LevelRule.trainer_level_for_db(DB), false, "day", 0)
	if band_after_at_shift != expected_band:
		push_error("FAIL: Shifting block cell 'at' changed band to %s (expected %s)" % [str(band_after_at_shift), str(expected_band)])
		_cleanup()
		return false

	for c in doc["cities"]:
		if str(c.get("place_id", "")) == "city:washington-dc":
			for h in c["neighbourhoods"]:
				if str(h.get("id", "")) == "hood:washington-dc:georgetown":
					h["anchor"]["lat"] = float(h["anchor"]["lat"]) + 2.0
	var f2 := FileAccess.open(TEST_NH_PATH, FileAccess.WRITE)
	f2.store_string(JSON.stringify(doc)); f2.close()
	Neighbourhoods.set_config_path_for_tests(TEST_NH_PATH)
	var band_after_anchor_shift: Vector2i = LevelRule.wild_band(LevelRule.trainer_level_for_db(DB), false, "day", 0)
	if band_after_anchor_shift != expected_band:
		push_error("FAIL: Shifting real 'anchor' changed band to %s (expected %s)" % [str(band_after_anchor_shift), str(expected_band)])
		_cleanup()
		return false

	_cleanup()
	return true
