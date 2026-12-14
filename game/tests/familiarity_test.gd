extends Node

## game/tests/familiarity_test.gd — Item 163 (M224 / P7-3) FamiliarityService & Live Encounter Rate Tests
const MapViewScene := preload("res://world/map_view.tscn")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const EncounterRoller := preload("res://encounters/encounter_roller.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const WorldClock := preload("res://world/world_clock.gd")

const TEST_DB_PATH: String = "user://test/familiarity_test.db"
const TEST_TMP_PATH: String = "user://test/familiarity_test.db.tmp"
const FAMILIARITY_PATH: String = "res://explore/familiarity_service.gd"

func _fail(msg: String) -> bool:
	push_error("FAIL [familiarity_test]: " + msg)
	return false

func _rm_db_files() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var p := TEST_DB_PATH + str(suf)
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)

func _cleanup(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null: n.get_parent().remove_child(n)
			n.free()
	_rm_db_files()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _reset_db() -> void:
	_rm_db_files()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")

func _load_fam() -> Script:
	return load(FAMILIARITY_PATH) as Script if ResourceLoader.exists(FAMILIARITY_PATH) else null

func _stub_species(dex: int) -> Dictionary:
	return {"dex": dex, "types": ["normal"], "abilities": [26], "base_stats": {"hp": 50, "atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 50}, "gender_rate": 4, "growth_rate_id": 2}

func _make_lead() -> RefCounted:
	var p := PokemonRef.new()
	p.uid = "fam_lead"; p.dex = 607; p.level = 15; p.ability_id = 26; p.gender = 1
	p.ivs = [15, 15, 15, 15, 15, 15] as Array[int]; p.evs = [0, 0, 0, 0, 0, 0] as Array[int]
	p.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}] as Array[Dictionary]
	p.recalc_stats(_stub_species(607)); p.current_hp = int(p.stats.get("hp", 30))
	return p

func _step_walker(w: PlayerWalker, dir: Vector2i) -> void:
	for _i in range(48):
		w.step_simulation(1.0 / 60.0, dir if _i < 2 else Vector2i.ZERO, false)
		if _i >= 2 and not w.is_moving(): return

func _case_distinct_days_and_tier_boundaries() -> bool:
	var fam := _load_fam()
	if fam == null: return _fail("missing " + FAMILIARITY_PATH)
	_reset_db()
	var dc := "city:washington-dc"
	if int(fam.call("get_distinct_days", DB, dc)) != 0 or str(fam.call("get_tier", DB, dc)) != "unknown" or not is_equal_approx(float(fam.call("get_encounter_multiplier", DB, dc)), 1.0):
		return _fail("0-day tier mismatch")
	fam.call("record_visit_day", DB, dc, 1); fam.call("record_visit_day", DB, dc, 1); fam.call("record_visit_day", DB, dc, 2)
	var i2: Dictionary = fam.call("get_intel", DB, dc)
	if int(fam.call("get_distinct_days", DB, dc)) != 2 or str(fam.call("get_tier", DB, dc)) != "known" or not is_equal_approx(float(fam.call("get_encounter_multiplier", DB, dc)), 1.0) \
			or bool(i2.get("reveal_layout_and_items", true)) or bool(i2.get("reveal_full_map_and_exit", true)):
		return _fail("days [1,1,2] mismatch")
	fam.call("record_visit_day", DB, dc, 3)
	var i3: Dictionary = fam.call("get_intel", DB, dc)
	if int(fam.call("get_distinct_days", DB, dc)) != 3 or str(fam.call("get_tier", DB, dc)) != "familiar" or not is_equal_approx(float(fam.call("get_encounter_multiplier", DB, dc)), 0.75) \
			or not bool(i3.get("reveal_layout_and_items", false)) or bool(i3.get("reveal_full_map_and_exit", true)):
		return _fail("day-3 familiar tier/intel mismatch")
	for d in range(4, 10): fam.call("record_visit_day", DB, dc, d)
	if int(fam.call("get_distinct_days", DB, dc)) != 9 or str(fam.call("get_tier", DB, dc)) != "familiar":
		return _fail("day-9 familiar tier mismatch")
	fam.call("record_visit_day", DB, dc, 10)
	var i10: Dictionary = fam.call("get_intel", DB, dc)
	if int(fam.call("get_distinct_days", DB, dc)) != 10 or str(fam.call("get_tier", DB, dc)) != "mastered" or not is_equal_approx(float(fam.call("get_encounter_multiplier", DB, dc)), 0.50) \
			or not bool(i10.get("reveal_layout_and_items", false)) or not bool(i10.get("reveal_full_map_and_exit", false)):
		return _fail("day-10 mastered tier/intel mismatch")
	if int(fam.call("get_distinct_days", DB, "city:new-york")) != 0 or str(fam.call("get_tier", DB, "city:new-york")) != "unknown":
		return _fail("other place familiarity leaked")
	DB.close(); DB.init_db()
	if int(fam.call("get_distinct_days", DB, dc)) != 10 or str(fam.call("get_tier", DB, dc)) != "mastered":
		return _fail("familiarity did not persist across reload")
	return true

func _case_live_map_and_interior_encounter_rates() -> bool:
	var fam := _load_fam()
	if fam == null: return _fail("missing " + FAMILIARITY_PATH)
	_reset_db()
	var now := int(Time.get_unix_time_from_system())
	DB.upsert_neighbourhood_state("hood:washington-dc:national-mall", "city:washington-dc", 2, "pick", now)
	DB.upsert_neighbourhood_state("hood:washington-dc:georgetown", "city:washington-dc", 2, "pick", now)
	var lead := _make_lead(); DB.save_pokemon_instance(lead); DB.set_party_slots([lead.uid]); DB.set_world_clock_minutes(600)

	var mv := MapViewScene.instantiate(); mv.set_force_no_rom(true); add_child(mv)
	if not mv.load_place("city:washington-dc", true): _cleanup([mv]); return _fail("MapView load_place failed")
	mv.set_active_distortion_field({"active": false}); mv.get_player_walker().live_input_enabled = false
	var rng := RandomNumberGenerator.new(); rng.seed = 99911
	mv.set_encounter_rng_for_test(rng, Callable(self, "_stub_species"))
	# Outdoor tall grass: Day 1 (0.10), Day 3 (0.075), Day 10 (0.05)
	mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(105, 54), "E", false)
	_step_walker(mv.get_player_walker(), Vector2i(1, 0))
	var r1: Dictionary = mv.get_last_step_encounter_result()
	if DB.get_place_familiarity_days("city:washington-dc") != 1 or not is_equal_approx(float(r1.get("effective_rate", -1.0)), 0.10):
		_cleanup([mv]); return _fail("Day 1 outdoor rate mismatch: days=%d res=%s" % [DB.get_place_familiarity_days("city:washington-dc"), str(r1)])
	fam.call("record_visit_day", DB, "city:washington-dc", 2)
	mv.get_world_clock().set_minutes(2 * 1440 + 600, true)
	mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(105, 54), "E", false)
	_step_walker(mv.get_player_walker(), Vector2i(1, 0))
	var r3: Dictionary = mv.get_last_step_encounter_result()
	if DB.get_place_familiarity_days("city:washington-dc") != 3 or not is_equal_approx(float(r3.get("effective_rate", -1.0)), 0.075):
		_cleanup([mv]); return _fail("Day 3 outdoor rate mismatch: days=%d res=%s" % [DB.get_place_familiarity_days("city:washington-dc"), str(r3)])
	for d in range(4, 10): fam.call("record_visit_day", DB, "city:washington-dc", d)
	mv.get_world_clock().set_minutes(9 * 1440 + 600, true)
	mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(105, 54), "E", false)
	_step_walker(mv.get_player_walker(), Vector2i(1, 0))
	var r10: Dictionary = mv.get_last_step_encounter_result()
	if DB.get_place_familiarity_days("city:washington-dc") != 10 or not is_equal_approx(float(r10.get("effective_rate", -1.0)), 0.05):
		_cleanup([mv]); return _fail("Day 10 outdoor rate mismatch: days=%d res=%s" % [DB.get_place_familiarity_days("city:washington-dc"), str(r10)])

	# Haunted interior (dc:georgetown-ruins): Day 1 (0.12), Day 3 (0.09), Day 10 (0.06)
	DB.clear_place_familiarity("city:washington-dc")
	var clk := WorldClock.new(); clk.set_minutes(600, true); clk.set_running(false)
	var iv := InteriorViewScript.new(); add_child(iv)
	iv.load_interior("dc:georgetown-ruins", 0, "", true)
	iv.enable_walking(Vector2i(9, 11), "N", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:georgetown", "return_x": 40, "return_y": 52}, clk, DB)
	iv.get_player_walker().live_input_enabled = false; iv.set_encounter_rng_for_test(rng, Callable(self, "_stub_species"))
	_step_walker(iv.get_player_walker(), Vector2i(0, -1))
	if DB.get_place_familiarity_days("city:washington-dc") != 1 or not is_equal_approx(float(iv.get_last_step_encounter_result().get("effective_rate", -1.0)), 0.12):
		_cleanup([iv, mv]); return _fail("Day 1 haunted interior rate mismatch")
	fam.call("record_visit_day", DB, "city:washington-dc", 2); clk.set_minutes(2 * 1440 + 600, true)
	iv.get_player_walker().place_at(Vector2i(9, 11), "N", false)
	_step_walker(iv.get_player_walker(), Vector2i(0, -1))
	if DB.get_place_familiarity_days("city:washington-dc") != 3 or not is_equal_approx(float(iv.get_last_step_encounter_result().get("effective_rate", -1.0)), 0.09):
		_cleanup([iv, mv]); return _fail("Day 3 haunted interior rate mismatch")
	for d2 in range(4, 10): fam.call("record_visit_day", DB, "city:washington-dc", d2)
	clk.set_minutes(9 * 1440 + 600, true)
	iv.get_player_walker().place_at(Vector2i(9, 11), "N", false)
	_step_walker(iv.get_player_walker(), Vector2i(0, -1))
	if DB.get_place_familiarity_days("city:washington-dc") != 10 or not is_equal_approx(float(iv.get_last_step_encounter_result().get("effective_rate", -1.0)), 0.06):
		_cleanup([iv, mv]); return _fail("Day 10 haunted interior rate mismatch")
	remove_child(iv); iv.free(); remove_child(mv); mv.free()
	return true

func _count_hits(tier: String, steps: int, seed_val: int) -> int:
	var rng := RandomNumberGenerator.new(); rng.seed = seed_val; var hits := 0
	var ctx := {
		"tile_class": 2, "in_haunted_interior": false, "in_home_porch": false, "intrusion_active": false,
		"area_id": "hood:washington-dc:national-mall", "starter_place_id": "city:washington-dc",
		"zone": "parkland", "biome": "temperate", "region": "South Atlantic", "time_band": "day", "trainer_level": 10,
		"haunt_stage": 0, "familiarity_tier": tier, "in_distortion_field": false, "anchors_held": 0,
		"lead_pokemon": _make_lead(), "species_lookup": Callable(self, "_stub_species"),
	}
	for _i in range(steps):
		if bool(EncounterRoller.on_player_step(ctx, rng).get("triggered", false)): hits += 1
	return hits

func _case_gi1_zero_grants_and_monotonic_rates() -> bool:
	var fam := _load_fam()
	if fam == null: return _fail("missing " + FAMILIARITY_PATH)
	_reset_db()
	for d in range(1, 15): fam.call("record_visit_day", DB, "city:washington-dc", d)
	if not DB.get_all_inventory().is_empty() or not DB.get_party().is_empty() or not DB.get_site_search_states_in_area("hood:washington-dc:national-mall").is_empty():
		return _fail("GI1 violation: familiarity mutated inventory, party, or site_search_state!")
	var hk := _count_hits("known", 1000, 70003); var hf := _count_hits("familiar", 1000, 70003)
	var hm := _count_hits("mastered", 1000, 70003); var hm2 := _count_hits("mastered", 1000, 70003)
	if hm != hm2 or not (hk > hf and hf > hm):
		return _fail("familiarity encounter counts not monotonic/deterministic: known=%d fam=%d mast=%d" % [hk, hf, hm])
	return true

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe(): return _fail("DB.assert_test_safe failed")
	var cases := [
		["distinct_days_and_tier_boundaries", Callable(self, "_case_distinct_days_and_tier_boundaries")],
		["live_map_and_interior_encounter_rates", Callable(self, "_case_live_map_and_interior_encounter_rates")],
		["gi1_zero_grants_and_monotonic_rates", Callable(self, "_case_gi1_zero_grants_and_monotonic_rates")],
	]
	for pair in cases:
		if not bool((pair[1] as Callable).call()): _cleanup(); return false
		print("  [PASS] familiarity_test::%s" % str(pair[0]))
	_cleanup()
	print("[FAMILIARITY OK] %d/%d cases" % [cases.size(), cases.size()])
	return true
