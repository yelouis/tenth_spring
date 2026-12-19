extends Node

## game/tests/phase6_encounters_sim_test.gd — Phase 6 Slice P6-1 Seeded Simulation & Unit Suite (Item 131)
## Covers EC-1 through EC-7 (seeds 60001..60010), hand-worked vectors V1..V8, all 26 overworld abilities,
## haunted-interior forced pool, caricature-city Distortion Fields, PC Box stranded rule, Pokedex §7.2,
## and headless post-battle move-learn & evolution persistence. 100% CI-safe (synthetic lookups; no ROMs).

const CellClassifier := preload("res://world/cell_classifier.gd")
const DistortionFields := preload("res://world/distortion_fields.gd")
const SpawnDirector := preload("res://encounters/spawn_director.gd")
const EncounterRoller := preload("res://encounters/encounter_roller.gd")
const RepelServiceRef := preload("res://encounters/repel_service.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const MovesServiceRef := preload("res://creatures/moves_service.gd")
const EvolutionRef := preload("res://creatures/evolution.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const TEST_DB_PATH: String = "user://test/item131_p6_1/p6_1.db"
const ALL_26_OVERWORLD_ABILITIES: Array[int] = [1, 8, 9, 14, 18, 21, 22, 28, 31, 35, 42, 46, 51, 55, 56, 60, 68, 71, 72, 73, 81, 95, 99, 114, 139, 151]
const TYPE_LURE_CASES: Array = [[9, "electric"], [31, "electric"], [18, "fire"], [42, "steel"], [114, "water"], [139, "grass"]]
const SYNTH_TYPES_CYCLE: Array[String] = ["electric", "fire", "steel", "water", "grass", "normal", "ghost", "psychic"]


func _load_scr(path: String) -> GDScript:
	if not ResourceLoader.exists(path): return null
	var r: Variant = load(path)
	return r as GDScript if r is GDScript else null


func _synth_sp(dex: int) -> Dictionary:
	return {
		"dex": dex, "base_stats": {"hp": 70, "atk": 70, "def": 70, "spa": 70, "spd": 70, "spe": 70},
		"types": [SYNTH_TYPES_CYCLE[posmod(dex, SYNTH_TYPES_CYCLE.size())]], "abilities": [35, 1],
		"hidden_ability_id": 28, "growth_rate_id": 2, "gender_rate": -1 if dex == 81 else 4, "base_happiness": 70,
	}


func _synth_sp_no_target_type(dex: int) -> Dictionary:
	var sp := _synth_sp(dex)
	sp["types"] = ["normal"]
	return sp


func _synth_mv(mid: int) -> Dictionary:
	return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": []}


func _step_ctx(extra: Dictionary = {}) -> Dictionary:
	var d := {
		"tile_class": TileSynth2.TILE_TALL_GRASS, "zone": "parkland", "biome": "city",
		"region": "South Atlantic", "trainer_level": 10, "familiarity_tier": "known",
		"species_lookup": Callable(self, "_synth_sp"), "move_lookup": Callable(self, "_synth_mv"),
	}
	for k in extra.keys(): d[k] = extra[k]
	return d


func _clean_db_files(db_path: String) -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var p: String = db_path + str(suf)
		if FileAccess.file_exists(p): DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _restore_default_db() -> void:
	DB.close()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _open_isolated_db(db_path: String, wipe_first: bool = true) -> String:
	if wipe_first: _clean_db_files(db_path)
	else: DB.close()
	DB.configure_paths(db_path, db_path + ".tmp")
	if not DB.assert_test_safe(): return "DB.assert_test_safe rejected %s" % db_path
	DB.init_db()
	return "" if DB.is_open() else "failed to open isolated DB %s" % db_path


func _make_mon(uid: String, dex: int, lv: int, hp: int, opts: Dictionary = {}) -> RefCounted:
	var m: RefCounted = PokemonRef.new()
	m.uid = uid; m.dex = dex; m.level = lv
	var iv_a: Array[int] = [15, 15, 15, 15, 15, 15]
	var ev_a: Array[int] = [0, 0, 0, 0, 0, 0]
	m.ivs = iv_a; m.evs = ev_a
	m.original_nature = int(opts.get("original_nature", 0))
	m.mint_nature = int(opts.get("mint_nature", -1))
	m.ability_id = int(opts.get("ability_id", 35))
	m.ability_slot = int(opts.get("ability_slot", 0))
	m.gender = int(opts.get("gender", 1))
	m.stamina = int(opts.get("stamina", 100))
	m.friendship = int(opts.get("friendship", 70))
	m.held_item_id = int(opts.get("held_item_id", 0))
	var mvs: Array[Dictionary] = []
	for mid in opts.get("moves", [33]): mvs.append({"move_id": int(mid), "pp": 20, "pp_max": 20})
	m.moves = mvs
	m.recalc_stats(_synth_sp(dex))
	m.current_hp = clampi(hp, 0, int(m.stats["hp"]))
	return m


# EC-1: Night cemetery draws >= 75% from haunted pool (Seed 60001)
func _case_ec1_night_cemetery() -> String:
	var rng := RandomNumberGenerator.new(); rng.seed = 60001
	var ctx := {"zone": "cemetery", "biome": "city", "region": "South Atlantic", "time_band": "night", "haunt_stage": 0, "trainer_level": 10, "in_distortion_field": false}
	var haunted := 0
	for _i in range(1000):
		var r := SpawnDirector.roll_encounter(ctx, rng)
		if int(r.get("dex", 0)) < 1 or int(r.get("dex", 0)) > 905: return "out-of-range dex %d" % int(r.get("dex", 0))
		if absf(float(r.get("ghost_share", 0.0)) - 0.80) > 1e-4: return "night cemetery ghost_share != 0.80"
		if str(r.get("pool", "")) == "haunted": haunted += 1
	return "" if haunted >= 750 else ("night cemetery haunted_count=%d < 750" % haunted)


# EC-2: Day suburb (residential) draws <= 10% from haunted pool (Seed 60002)
func _case_ec2_day_suburb() -> String:
	var rng := RandomNumberGenerator.new(); rng.seed = 60002
	var ctx := {"zone": "residential", "biome": "city", "region": "South Atlantic", "time_band": "day", "haunt_stage": 0, "trainer_level": 10, "in_distortion_field": false}
	var haunted := 0
	for _i in range(1000):
		var r := SpawnDirector.roll_encounter(ctx, rng)
		if absf(float(r.get("ghost_share", 0.0)) - 0.05) > 1e-4: return "day residential ghost_share != 0.05"
		if str(r.get("pool", "")) == "haunted": haunted += 1
	return "" if haunted <= 100 else ("day residential haunted_count=%d > 100" % haunted)


# EC-3: Region isolation (99,000 rolls) + DC Distortion Field (Seed 60003)
func _case_ec3_region_isolation_and_city_distortion() -> String:
	var zones_dict: Dictionary = SpawnDirector.get_spawn_tables().get("zones", {})
	var dex_regions := {}
	for z_name in zones_dict.keys():
		var z_d: Dictionary = zones_dict[z_name]
		for pk in ["regular", "haunted"]:
			for e_v in z_d.get(pk, []):
				if not (e_v is Dictionary): continue
				var dex := int((e_v as Dictionary).get("dex", 0))
				if not dex_regions.has(dex): dex_regions[dex] = {}
				for reg_s in (e_v as Dictionary).get("regions", ["all"]): (dex_regions[dex] as Dictionary)[str(reg_s)] = true
	var single_region_owner := {}
	for dex_k in dex_regions.keys():
		var rmap: Dictionary = dex_regions[dex_k]
		if rmap.size() == 1 and not rmap.has("all"): single_region_owner[int(dex_k)] = str(rmap.keys()[0])
	if single_region_owner.size() < 70: return "unexpectedly few single-region species: %d" % single_region_owner.size()

	var rng := RandomNumberGenerator.new(); rng.seed = 60003
	var zone_names: Array = zones_dict.keys(); zone_names.sort()
	# Part A: 9 divisions x 11 zones x 1,000 rolls = 99,000 rolls -> 0 out-of-region exclusives
	for div_name in CellClassifier.DIVISIONS:
		for z_name in zone_names:
			var ctx := {"zone": str(z_name), "biome": "city", "region": str(div_name), "time_band": "day", "haunt_stage": 0, "trainer_level": 10, "in_distortion_field": false}
			for _i in range(1000):
				var dex := int(SpawnDirector.roll_encounter(ctx, rng).get("dex", 0))
				if single_region_owner.has(dex) and str(single_region_owner[dex]) != str(div_name):
					return "region leak: dex %d (owner %s) rolled in %s/%s" % [dex, str(single_region_owner[dex]), str(div_name), str(z_name)]

	# Part B: 1,000 rolls in DC (South Atlantic, parkland) with in_distortion_field=true
	var dc_ctx := {"zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "day", "haunt_stage": 0, "trainer_level": 10, "in_distortion_field": true}
	var foreign_count := 0; var non_sa_excl := 0
	for _i in range(1000):
		var r := SpawnDirector.roll_encounter(dc_ctx, rng)
		if bool(r.get("from_distortion_field", false)): foreign_count += 1
		var dex := int(r.get("dex", 0))
		if single_region_owner.has(dex) and str(single_region_owner[dex]) != "South Atlantic": non_sa_excl += 1
	if foreign_count < 340 or foreign_count > 460: return "DC Distortion Field foreign_count=%d outside [340, 460]" % foreign_count
	if non_sa_excl < 1: return "DC Distortion Field produced 0 non-South-Atlantic exclusives"

	# Part C: Caricature-city Distortion Field selector for DC
	var df_scr := _load_scr("res://world/distortion_fields.gd")
	var df_methods := {}
	if df_scr != null:
		for m_info in df_scr.get_script_method_list(): df_methods[str((m_info as Dictionary).get("name", ""))] = true
	if not df_methods.has("get_active_city_field"): return "missing DistortionFields.get_active_city_field"
	if not df_methods.has("is_area_in_city_field"): return "missing DistortionFields.is_area_in_city_field"
	var open_dc := ["camp:washington-dc", "hood:washington-dc:national-mall", "hood:washington-dc:tidal-basin", "route:washington-dc:west-potomac-park", "route:washington-dc:rock-creek-trail"]
	var f480: Dictionary = df_scr.call("get_active_city_field", 12345, 480, "city:washington-dc", open_dc, 0)
	if not bool(f480.get("active", false)) or int(f480.get("hours_left", 0)) != 16 or str(f480.get("chip_text", "")) != "Distortion Field — 16 h left" or str(f480.get("area_id", "")) == "camp:washington-dc":
		return "DC city field V-Distortion mismatch: %s" % str(f480)
	if JSON.stringify(f480) != JSON.stringify(df_scr.call("get_active_city_field", 12345, 480, "city:washington-dc", open_dc, 0)):
		return "DC city field not deterministic"
	if bool((df_scr.call("get_active_city_field", 12345, 1920, "city:washington-dc", open_dc, 0) as Dictionary).get("active", true)):
		return "DC city field active on non-field Day 2 (epoch 1920)"
	var f2880_a5: Dictionary = df_scr.call("get_active_city_field", 12345, 2880, "city:washington-dc", open_dc, 5)
	var f2880_a6: Dictionary = df_scr.call("get_active_city_field", 12345, 2880, "city:washington-dc", open_dc, 6)
	if bool(f2880_a5.get("active", true)) or not bool(f2880_a6.get("active", false)) or int(f2880_a6.get("hours_left", 0)) != 24:
		return "DC city field 6-anchor escalation mismatch"
	if bool((df_scr.call("get_active_city_field", 12345, 480, "city:washington-dc", ["camp:washington-dc"], 0) as Dictionary).get("active", true)) or bool((df_scr.call("get_active_city_field", 12345, 480, "home", open_dc, 0) as Dictionary).get("active", true)):
		return "camp-only or home illegally activated city field"
	var f_2leg: Dictionary = df_scr.call("get_active_city_field", 12345, 480, "city:washington-dc", ["route:washington-dc:west-potomac-park"], 0)
	var legs: Array = f_2leg.get("leg_area_ids", []); var rects: Array = f_2leg.get("cell_rects", [])
	if not bool(f_2leg.get("active", false)) or str(f_2leg.get("area_id", "")) != "route:washington-dc:west-potomac-park" or legs.size() != 2 or rects.size() != 2 or not legs.has("route:washington-dc:west-potomac-park#1") or not legs.has("route:washington-dc:west-potomac-park#2"):
		return "2-leg route legs/rects mismatch: %s" % str(f_2leg)
	if not bool(df_scr.call("is_area_in_city_field", f_2leg, "route:washington-dc:west-potomac-park#2")) or bool(df_scr.call("is_area_in_city_field", f_2leg, "hood:washington-dc:national-mall")):
		return "is_area_in_city_field mismatch"
	return ""


# EC-4: Zero legendaries/mythicals in Distortion Field + UB gate (Seed 60004)
func _case_ec4_zero_legendary_and_ub_gate() -> String:
	var tables := SpawnDirector.get_spawn_tables()
	var leg_set := {}; var ub_set := {}
	for d in tables.get("excluded_legendary_mythical_dex", []): leg_set[int(d)] = true
	for d in tables.get("ultra_beast_pool", []): ub_set[int(d)] = true
	var rng := RandomNumberGenerator.new(); rng.seed = 60004
	var ctx_pre := {"zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "day", "haunt_stage": 0, "trainer_level": 10, "in_distortion_field": true, "anchors_held": 0, "ub_gate_cleared": false}
	for _i in range(5000):
		var r := SpawnDirector.roll_encounter(ctx_pre, rng); var dex := int(r.get("dex", 0))
		if leg_set.has(dex): return "legendary/mythical dex %d rolled in Distortion Field (pre)" % dex
		if ub_set.has(dex) or dex == 804 or bool(r.get("is_ultra_beast", false)): return "UB dex %d rolled with anchors_held=0" % dex

	var ctx_post := ctx_pre.duplicate(); ctx_post["anchors_held"] = 6; ctx_post["ub_gate_cleared"] = true
	var ub_count := 0
	for _i in range(5000):
		var r := SpawnDirector.roll_encounter(ctx_post, rng); var dex := int(r.get("dex", 0))
		if leg_set.has(dex): return "legendary/mythical dex %d rolled in Distortion Field (post)" % dex
		if dex == 804: return "evolution-only UB #804 rolled in Distortion Field"
		if bool(r.get("is_ultra_beast", false)):
			if not ub_set.has(dex): return "non-UB dex %d flagged is_ultra_beast" % dex
			ub_count += 1
	return "" if ub_count > 0 else "expected > 0 UBs across 5,000 post-gate rolls, got 0"


# EC-5: DC haunted interiors (dc:georgetown-ruins & dc:woodley-vet) draw 100% haunted (Seed 60005)
func _case_ec5_dc_haunted_interiors() -> String:
	var rng := RandomNumberGenerator.new(); rng.seed = 60005
	for z_site in ["ruins", "hospital"]:
		var allowed := {}
		for e in SpawnDirector.filter_pool(z_site, "haunted", "city", "South Atlantic"): allowed[int(e.get("dex", 0))] = true
		if allowed.is_empty(): return "empty haunted pool for %s" % z_site
		for tod in ["day", "night"]:
			var ctx := {"zone": z_site, "biome": "city", "region": "South Atlantic", "time_band": tod, "haunt_stage": 0, "trainer_level": 10, "in_haunted_interior": true, "in_distortion_field": true}
			for _i in range(1000):
				var r := SpawnDirector.roll_encounter(ctx, rng)
				if str(r.get("pool", "")) != "haunted": return "haunted interior %s/%s leaked pool='%s' (expected 'haunted')" % [z_site, tod, str(r.get("pool", ""))]
				if bool(r.get("from_distortion_field", false)) or absf(float(r.get("ghost_share", 0.0)) - 1.0) > 1e-4 or not allowed.has(int(r.get("dex", 0))) or not bool(r.get("in_haunted_interior", false)) or str(r.get("place_field_id", "")) != z_site:
					return "haunted interior %s/%s contract violation: %s" % [z_site, tod, str(r)]
		var saw_trigger := false
		for _s in range(200):
			var sr := EncounterRoller.on_player_step(_step_ctx({"in_haunted_interior": true, "zone": z_site, "trainer_level": 10, "in_distortion_field": true}), rng)
			if absf(float(sr.get("effective_rate", 0.0)) - 0.12) > 1e-4: return "haunted interior effective_rate != 0.12"
			if bool(sr.get("triggered", false)):
				saw_trigger = true
				if str(sr.get("pool", "")) != "haunted" or not bool(sr.get("is_haunted_interior", false)) or str(sr.get("place_field_id", "")) != z_site or sr.get("wild_instance", null) == null:
					return "EncounterRoller haunted interior fields mismatch: %s" % str(sr)
		if not saw_trigger: return "expected >= 1 trigger in 200 haunted interior steps for %s" % z_site

	for tc in [TileSynth2.TILE_GRASS, TileSynth2.TILE_PATH, TileSynth2.TILE_ROAD, TileSynth2.TILE_WATER]:
		var zres := EncounterRoller.on_player_step({"tile_class": tc, "in_haunted_interior": false}, rng)
		if bool(zres.get("triggered", false)) or float(zres.get("effective_rate", -1.0)) != 0.0: return "zero-encounter surface tile_class=%d rolled non-zero rate" % tc
	return ""


# EC-6: All 26 overworld abilities + Gen VIII Repel + Vectors V1..V6 (Seeds 60006-60007)
func _case_ec6_overworld_abilities_and_repel() -> String:
	var OA := _load_scr("res://encounters/overworld_abilities.gd")
	if OA == null: return "missing res://encounters/overworld_abilities.gd"
	if (OA.get("ALL_OVERWORLD_ABILITY_IDS") as Array).size() != 26: return "expected 26 overworld abilities"
	for aid in ALL_26_OVERWORLD_ABILITIES:
		if not bool(OA.call("is_registered", aid)): return "overworld ability #%d not registered" % aid

	var rng := RandomNumberGenerator.new(); rng.seed = 60006
	# V2: Rate multipliers for all rate/weather/fishing/noop abilities
	for aid in [35, 71, 99]:
		if absf(float(OA.call("encounter_rate_multiplier", aid, {})) - 2.0) > 1e-4: return "ability #%d rate != 2.0" % aid
	for aid in [1, 73, 95, 151]:
		if absf(float(OA.call("encounter_rate_multiplier", aid, {})) - 0.5) > 1e-4: return "ability #%d rate != 0.5" % aid
	if absf(float(OA.call("encounter_rate_multiplier", 8, {"overworld_weather": "sandstorm"})) - 0.5) > 1e-4 or absf(float(OA.call("encounter_rate_multiplier", 8, {"overworld_weather": "clear"})) - 1.0) > 1e-4: return "ability #8 weather mismatch"
	if absf(float(OA.call("encounter_rate_multiplier", 81, {"overworld_weather": "hail"})) - 0.5) > 1e-4 or absf(float(OA.call("encounter_rate_multiplier", 81, {"overworld_weather": "clear"})) - 1.0) > 1e-4: return "ability #81 weather mismatch"
	for aid in [21, 60]:
		if absf(float(OA.call("encounter_rate_multiplier", aid, {"is_fishing": false})) - 1.0) > 1e-4 or absf(float(OA.call("encounter_rate_multiplier", aid, {"is_fishing": true})) - 2.0) > 1e-4: return "fishing ability #%d mismatch" % aid
	for aid in [22, 46, 51, 55, 68, 72]:
		if absf(float(OA.call("encounter_rate_multiplier", aid, {})) - 1.0) > 1e-4: return "Gen VIII no-op #%d altered rate" % aid

	var s_v2a := EncounterRoller.on_player_step(_step_ctx({"lead_ability_id": 35}), rng)
	var s_v2b := EncounterRoller.on_player_step(_step_ctx({"in_haunted_interior": true, "zone": "ruins", "lead_ability_id": 1}), rng)
	var s_v2c := EncounterRoller.on_player_step(_step_ctx({"familiarity_tier": "familiar", "lead_ability_id": 35}), rng)
	if absf(float(s_v2a.get("effective_rate", 0.0)) - 0.20) > 1e-4 or absf(float(s_v2b.get("effective_rate", 0.0)) - 0.06) > 1e-4 or absf(float(s_v2c.get("effective_rate", 0.0)) - 0.15) > 1e-4:
		return "V2 rate multiplication mismatch"

	# Statistical 1,000-step rate checks with fainted leads + #22/#46 Gen VIII no-op proof
	var hits_35 := 0; var hits_1 := 0; var hits_22_low := 0; var non_max_46 := 0
	var fainted_35 := _make_mon("lead35", 120, 50, 0, {"ability_id": 35})
	var fainted_1 := _make_mon("lead1", 88, 50, 0, {"ability_id": 1})
	var lead_22 := _make_mon("lead22", 130, 50, 50, {"ability_id": 22})
	var lead_46 := _make_mon("lead46", 150, 50, 50, {"ability_id": 46})
	for _i in range(1000):
		if bool(EncounterRoller.on_player_step(_step_ctx({"lead_pokemon": fainted_35}), rng).get("triggered", false)): hits_35 += 1
		if bool(EncounterRoller.on_player_step(_step_ctx({"lead_pokemon": fainted_1}), rng).get("triggered", false)): hits_1 += 1
		var r22 := EncounterRoller.on_player_step(_step_ctx({"lead_pokemon": lead_22}), rng)
		if bool(r22.get("triggered", false)) and int(r22.get("level", 99)) <= 10: hits_22_low += 1
		if int(SpawnDirector.roll_encounter({"zone": "parkland", "biome": "city", "region": "South Atlantic", "trainer_level": 10, "lead_pokemon": lead_46}, rng).get("level", 10)) < 10: non_max_46 += 1
	if hits_35 < 155 or hits_35 > 245 or hits_1 < 25 or hits_1 > 80: return "rate stat check failed: #35=%d #1=%d" % [hits_35, hits_1]
	if hits_22_low < 40 or non_max_46 < 700: return "Gen VIII no-op check failed: #22=%d #46=%d" % [hits_22_low, non_max_46]

	# V3 (Repel reuse) & V1 (Repel boundary + fainted lead Lv 10)
	var rep := RepelServiceRef.new(); var bag := {79: 2}
	if not bool(rep.activate(79, bag, true).get("ok", false)) or rep.steps_remaining != 100 or int(bag[79]) != 1: return "V3 activate(79) mismatch"
	var tick_res := {}
	for _s in range(100): tick_res = rep.on_step(bag)
	if rep.steps_remaining != 0 or not bool(tick_res.get("expired", false)) or not bool(tick_res.get("prompt_reuse", false)) or int(tick_res.get("reuse_item_id", 0)) != 79: return "V3 first 100-step expiry mismatch"
	if not bool(rep.confirm_reuse(bag).get("ok", false)) or rep.steps_remaining != 100 or int(bag[79]) != 0: return "V3 confirm_reuse mismatch"
	for _s in range(100): tick_res = rep.on_step(bag)
	if not bool(tick_res.get("expired", false)) or bool(tick_res.get("prompt_reuse", true)) or RepelServiceRef.steps_for_item(76) != 200 or RepelServiceRef.steps_for_item(77) != 250: return "V3 second expiry or 76/77 mismatch"

	var fainted_lv10 := _make_mon("f10", 92, 10, 0, {"ability_id": 35})
	var saw_repelled_9 := false; var saw_passed_10 := false
	for _attempt in range(400):
		var rep_v1 := RepelServiceRef.new(); rep_v1.last_repel_item_id = 79; rep_v1.steps_remaining = 1
		var step_v1 := rep_v1.step_with_encounter_roller(_step_ctx({"lead_pokemon": fainted_lv10}), {79: 1}, rng)
		if bool(step_v1.get("repelled", false)):
			var sup_lv := int((step_v1.get("suppressed_encounter", {}) as Dictionary).get("level", 0))
			if sup_lv >= 10: return "V1 repelled wild Lv %d >= fainted lead Lv 10" % sup_lv
			if sup_lv == 9:
				if int(step_v1.get("repel_steps_remaining", -1)) != 0 or not bool(step_v1.get("repel_expired", false)) or bool(step_v1.get("defer_repel_expiry", true)): return "V1 Lv 9 expiry mismatch"
				saw_repelled_9 = true
		elif bool(step_v1.get("triggered", false)):
			var got_lv := int(step_v1.get("level", 0))
			if got_lv < 10: return "V1 allowed wild Lv %d < fainted lead Lv 10 under Repel" % got_lv
			if got_lv == 10:
				if int(step_v1.get("repel_steps_remaining", -1)) != 0 or not bool(step_v1.get("repel_expired", false)) or not bool(step_v1.get("defer_repel_expiry", false)): return "V1 Lv 10 defer_repel_expiry mismatch"
				saw_passed_10 = true
		if saw_repelled_9 and saw_passed_10: break
	if not saw_repelled_9 or not saw_passed_10: return "V1 did not observe both Lv 9 repelled and Lv 10 passed"

	# Seed 60007: V4 (#28), V5 (#56), V6 (6 type lures + fallback + #14 held item)
	var rng2 := RandomNumberGenerator.new(); rng2.seed = 60007
	var lead_28 := _make_mon("l28", 63, 15, 0, {"ability_id": 28, "original_nature": 3, "mint_nature": 15})
	var lctx_28: Dictionary = OA.call("extract_lead_context", {"lead_pokemon": lead_28})
	for _i in range(1000):
		var gopts: Dictionary = OA.call("build_wild_gen_opts", 28, lctx_28, _synth_sp(92), rng2, {"species_data": _synth_sp(92), "move_lookup": Callable(self, "_synth_mv")})
		if int(PokemonRef.generate_wild(92, 5, rng2, gopts).get("original_nature")) != 3: return "V4 #28 failed to force original_nature=3"

	var lead_56m := _make_mon("l56m", 35, 15, 0, {"ability_id": 56, "gender": 1})
	var lctx_56m: Dictionary = OA.call("extract_lead_context", {"lead_pokemon": lead_56m})
	var sp_81 := _synth_sp(81); var sp_male_only := _synth_sp(128); sp_male_only["gender_rate"] = 0
	for _i in range(50):
		var g81: Dictionary = OA.call("build_wild_gen_opts", 56, lctx_56m, sp_81, rng2, {"species_data": sp_81, "move_lookup": Callable(self, "_synth_mv")})
		if int(PokemonRef.generate_wild(81, 5, rng2, g81).get("gender")) != 0: return "V5 #56 mutated genderless #81"
	var gm0: Dictionary = OA.call("build_wild_gen_opts", 56, lctx_56m, sp_male_only, rng2, {"species_data": sp_male_only, "move_lookup": Callable(self, "_synth_mv")})
	if int(PokemonRef.generate_wild(128, 5, rng2, gm0).get("gender")) != 1: return "V5 #56 mutated single-gender species"
	var sp_396 := _synth_sp(396); var forced_fem := 0; var fem_count := 0
	for _i in range(1000):
		var g396: Dictionary = OA.call("build_wild_gen_opts", 56, lctx_56m, sp_396, rng2, {"species_data": sp_396, "move_lookup": Callable(self, "_synth_mv")})
		if int(g396.get("gender", 0)) == 2: forced_fem += 1
		if int(PokemonRef.generate_wild(396, 5, rng2, g396).get("gender")) == 2: fem_count += 1
	if forced_fem < 610 or forced_fem > 725: return "V5 #56 forced override count=%d outside [610, 725]" % forced_fem
	if fem_count < 785 or fem_count > 880: return "V5 #56 total female count=%d outside [785, 880]" % fem_count
	var lctx_56n: Dictionary = OA.call("extract_lead_context", {"lead_ability_id": 56, "lead_gender": 0})
	for _i in range(30):
		if (OA.call("build_wild_gen_opts", 56, lctx_56n, sp_396, rng2, {"species_data": sp_396}) as Dictionary).has("gender"): return "V5 #56 genderless lead forced gender"

	# V6: All 6 type lures + empty-subset fallback + Distortion Field zero-legendary + #14 held item
	var leg_set := {}
	for d in SpawnDirector.get_spawn_tables().get("excluded_legendary_mythical_dex", []): leg_set[int(d)] = true
	for tc in TYPE_LURE_CASES:
		var aid := int(tc[0]); var tname := str(tc[1]); var matched := 0
		for _i in range(1000):
			var r := SpawnDirector.roll_encounter({"zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "day", "trainer_level": 10, "lead_ability_id": aid, "species_lookup": Callable(self, "_synth_sp")}, rng2)
			if (_synth_sp(int(r.get("dex", 0))).get("types", []) as Array).has(tname): matched += 1
		if matched < 510: return "V6 type lure #%d (%s) matched=%d/1000 < 510" % [aid, tname, matched]
		var r_fb := SpawnDirector.roll_encounter({"zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "day", "trainer_level": 10, "lead_ability_id": aid, "species_lookup": Callable(self, "_synth_sp_no_target_type")}, rng2)
		if int(r_fb.get("dex", 0)) < 1 or bool(r_fb.get("type_lure_applied", false)): return "V6 empty fallback failed for #%d" % aid
	for _i in range(500):
		if leg_set.has(int(SpawnDirector.roll_encounter({"zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "day", "trainer_level": 10, "in_distortion_field": true, "lead_ability_id": 9, "species_lookup": Callable(self, "_synth_sp")}, rng2).get("dex", 0))):
			return "V6 type lure + Distortion Field leaked legendary"

	var mock_table := {"common": 211, "rare": 212}
	var bc := 0; var br := 0; var hc := 0; var hr := 0
	for _i in range(1000):
		var id_b := int(PokemonRef.generate_wild(92, 5, rng2, {"species_data": _synth_sp(92), "move_lookup": Callable(self, "_synth_mv"), "wild_held_item_table": mock_table, "wild_held_item_boost": false}).get("held_item_id"))
		if id_b == 211: bc += 1
		elif id_b == 212: br += 1
		var id_h := int(PokemonRef.generate_wild(92, 5, rng2, {"species_data": _synth_sp(92), "move_lookup": Callable(self, "_synth_mv"), "wild_held_item_table": mock_table, "wild_held_item_boost": true}).get("held_item_id"))
		if id_h == 211: hc += 1
		elif id_h == 212: hr += 1
	if bc < 440 or bc > 560 or br < 20 or br > 85 or hc < 540 or hc > 660 or hr < 150 or hr > 250:
		return "#14 held-item rates out of range: base=%d/%d boost=%d/%d" % [bc, br, hc, hr]
	if AssetDBRef.is_data_ready():
		if int(SpawnDirector.roll_encounter({"zone": "waterfront", "biome": "city", "region": "South Atlantic", "time_band": "day", "trainer_level": 10, "lead_ability_id": 114}, rng2).get("dex", 0)) < 1:
			return "real data-pack #114 roll failed"
	return ""


# EC-7: DexNav (V7), PC Box stranded rule, Pokedex §7.2 (V8), Evolution/Move queue & Determinism (Seeds 60008-60010)
func _case_ec7_dexnav_pcbox_pokedex_evo_queue() -> String:
	var PC := _load_scr("res://home/pc_box_service.gd")
	var PD := _load_scr("res://creatures/pokedex_service.gd")
	if PC == null: return "missing res://home/pc_box_service.gd"
	if PD == null: return "missing res://creatures/pokedex_service.gd"

	# 1. V7: DexNav target tile (Seed 60008)
	var rng := RandomNumberGenerator.new(); rng.seed = 60008
	var dn_ctx := _step_ctx({"area_id": "hood:washington-dc:national-mall", "starter_place_id": "city:washington-dc", "player_tile": Vector2i(10, 12), "repel_steps": 50, "lead_party_level": 80, "dexnav": {"active": true, "target_dex": 396, "target_tile": Vector2i(10, 12), "search_level": 50, "chain": 5}})
	var ha_hits := 0
	for _i in range(60):
		var dr := EncounterRoller.on_player_step(dn_ctx, rng)
		var wi: RefCounted = dr.get("wild_instance", null)
		if not bool(dr.get("triggered", false)) or not bool(dr.get("from_dexnav", false)) or int(dr.get("dex", 0)) != 396 or wi == null:
			return "V7 DexNav target tile failed: %s" % str(dr)
		var lv := int(dr.get("level", 0))
		if lv < 3 or lv > 11: return "V7 DexNav level %d outside [3, 11]" % lv
		var iv31 := 0
		for iv in (wi.get("ivs") as Array):
			if int(iv) == 31: iv31 += 1
		if iv31 < 3: return "V7 DexNav expected >= 3 IVs == 31, got %d" % iv31
		if int(wi.get("ability_slot")) == 2: ha_hits += 1
	if ha_hits < 1: return "V7 DexNav search_level=50 never rolled Hidden Ability"
	var dn_miss := dn_ctx.duplicate(true); dn_miss["player_tile"] = Vector2i(10, 13)
	if bool(EncounterRoller.on_player_step(dn_miss, rng).get("from_dexnav", false)): return "DexNav triggered on non-target tile"

	# 2. PcBoxService stranded rule & atomic DB ops (Seed 60009)
	var oerr := _open_isolated_db(TEST_DB_PATH, true)
	if oerr != "": return oerr
	if bool(PC.call("can_withdraw_or_swap", false)) or not bool(PC.call("can_withdraw_or_swap", true)) or bool(PC.call("can_withdraw_or_swap", true, 600.0)) or not bool(PC.call("can_withdraw_or_swap", true, 500.0)) or bool(PC.call("can_withdraw_or_swap", true, 0.0, true)):
		return "can_withdraw_or_swap predicate failed"
	for m in [_make_mon("u_a", 607, 10, 30), _make_mon("u_b", 592, 10, 0), _make_mon("u_c", 708, 10, 30)]: DB.add_to_party_or_box(m)
	DB.save_pokemon_instance(_make_mon("u_box", 92, 12, 30)); DB.set_pc_box_slot(0, 0, "u_box")
	DB.save_pokemon_instance(_make_mon("u_box_f", 355, 12, 0)); DB.set_pc_box_slot(0, 1, "u_box_f")

	if bool((PC.call("withdraw_to_party", DB, 0, 0, false) as Dictionary).get("ok", true)) or bool((PC.call("swap_party_and_box", DB, 0, 0, 0, false) as Dictionary).get("ok", true)) or bool((PC.call("move_within_boxes", DB, 0, 0, 1, 5, false) as Dictionary).get("ok", true)) or bool((PC.call("release_pokemon", DB, "u_box", false) as Dictionary).get("ok", true)):
		return "stranded rule violated with at_home=false"
	if not bool((PC.call("deposit_from_party", DB, 2, 0, 2) as Dictionary).get("ok", false)) or DB.get_party_uids() != ["u_a", "u_b"]: return "remote deposit_from_party failed"
	var dep_last: Dictionary = PC.call("deposit_from_party", DB, 0)
	if bool(dep_last.get("ok", true)) or str(dep_last.get("reason", "")) != "cannot_leave_zero_able" or bool((PC.call("release_pokemon", DB, "u_a", true) as Dictionary).get("ok", true)):
		return "allowed depositing or releasing last able party mon"
	var sw_bad: Dictionary = PC.call("swap_party_and_box", DB, 0, 0, 1, true)
	if bool(sw_bad.get("ok", true)) or str(sw_bad.get("reason", "")) != "cannot_leave_zero_able": return "swap allowed leaving zero able party mons"
	if not bool((PC.call("swap_party_and_box", DB, 0, 0, 0, true) as Dictionary).get("ok", false)) or DB.get_party_uids() != ["u_box", "u_b"]: return "at_home swap_party_and_box failed"
	if not bool((PC.call("withdraw_to_party", DB, 0, 0, true) as Dictionary).get("ok", false)) or DB.get_party_uids() != ["u_box", "u_b", "u_a"]: return "at_home withdraw_to_party failed"
	if not bool((PC.call("reorder_party", DB, 0, 2) as Dictionary).get("ok", false)) or DB.get_party_uids() != ["u_a", "u_b", "u_box"]: return "reorder_party failed"
	if not bool((PC.call("move_within_boxes", DB, 0, 2, 2, 10, true) as Dictionary).get("ok", false)) or not bool((PC.call("move_within_boxes", DB, 0, 1, 2, 10, true) as Dictionary).get("ok", false)): return "move_within_boxes empty/swap failed"
	if not bool((PC.call("release_pokemon", DB, "u_box_f", true) as Dictionary).get("ok", false)) or DB.load_pokemon_instance("u_box_f") != null: return "at_home boxed release failed"

	# DB-backed DistortionFields.get_active_city_field + 546-slot full guard
	DB.upsert_neighbourhood_state("camp:washington-dc", "city:washington-dc", 2, "camp", 100)
	DB.upsert_neighbourhood_state("route:washington-dc:rock-creek-trail", "city:washington-dc", 1, "route", 100)
	var f_db := DistortionFields.get_active_city_field(99, 480, "city:washington-dc", DB, 0)
	if not bool(f_db.get("active", false)) or str(f_db.get("area_id", "")) != "route:washington-dc:rock-creek-trail" or (f_db.get("leg_area_ids", []) as Array).size() != 2:
		return "DB-backed get_active_city_field failed: %s" % str(f_db)
	if not bool((PC.call("has_storage_space", DB) as Dictionary).get("ok", false)): return "has_storage_space falsely reported full"
	var full_db_path := "user://test/item131_p6_1/full546.db"
	var ferr := _open_isolated_db(full_db_path, true)
	if ferr != "": return ferr
	DB.begin_transaction()
	for pi in range(6): DB.add_to_party_or_box(_make_mon("fp_%d" % pi, 92, 5, 20))
	for bi in range(18):
		for bs in range(30):
			var bm := _make_mon("fb_%d_%d" % [bi, bs], 92, 5, 20)
			bm.location = "pc_box"; bm.box_index = bi; bm.box_slot = bs
			DB.save_pokemon_instance(bm)
	DB.commit_transaction()
	var wd_full: Dictionary = PC.call("withdraw_to_party", DB, 0, 0, true)
	var sp_full: Dictionary = PC.call("has_storage_space", DB)
	_clean_db_files(full_db_path)
	if bool(wd_full.get("ok", true)) or str(wd_full.get("reason", "")) != "party_full" or bool(sp_full.get("ok", true)):
		return "party_full or 546-full guard failed"
	var rerr_pc := _open_isolated_db(TEST_DB_PATH, false)
	if rerr_pc != "": return rerr_pc

	# 3. V8: Pokedex §7.2 completion (823 non-legendary caught + 82 legendary defeated = 905)
	var leg_set: Dictionary = PD.call("get_legendary_mythical_set")
	if leg_set.size() != 82: return "PokedexService legendary set size != 82"
	DB.begin_transaction()
	for d in range(1, 906):
		if leg_set.has(d): DB.mark_pokedex_defeated_legendary(d)
		else: DB.mark_pokedex_caught(d, 0, 0, "parkland", 1)
	DB.commit_transaction()
	var ev_full: Dictionary = PD.call("evaluate_db", DB)
	if int(ev_full.get("completed_count", 0)) != 905 or not bool(ev_full.get("is_complete", false)) or int(ev_full.get("caught_count", 0)) != 823 or int(ev_full.get("defeated_legendary_count", 0)) != 82:
		return "V8 full completion mismatch: %s" % str(ev_full)
	DB.query_rows("UPDATE pokedex_entry SET caught = 0, defeated_legendary = 1 WHERE dex = 1;")
	var ev_904: Dictionary = PD.call("evaluate_db", DB)
	if int(ev_904.get("completed_count", 0)) != 904 or bool(ev_904.get("is_complete", true)) or int(ev_904.get("non_legendary_remaining", 0)) != 1:
		return "V8 non-legendary #1 defeated_legendary falsely counted complete"
	DB.mark_pokedex_caught(1, 0, 0, "parkland", 1)
	DB.query_rows("UPDATE pokedex_entry SET caught = 0, defeated_legendary = 0 WHERE dex = 150;")
	var ev_leg_miss: Dictionary = PD.call("evaluate_db", DB)
	if int(ev_leg_miss.get("completed_count", 0)) != 904 or int(ev_leg_miss.get("legendary_remaining", 0)) != 1 or bool(ev_leg_miss.get("is_complete", true)):
		return "V8 missing legendary #150 check failed"
	DB.mark_pokedex_caught(150, 0, 0, "cemetery", 2)
	if not bool((PD.call("evaluate_db", DB) as Dictionary).get("is_complete", false)): return "V8 caught legendary #150 did not restore completion"

	# 4. Headless move-learn + evolution + #292 + evolution move overflow persistence
	var evo_doc := {"290": [{"to_dex": 291, "trigger": "level-up", "minimum_level": 20, "required_pokemon_form_id": 0, "region_id": 0}, {"to_dex": 292, "trigger": "shed", "minimum_level": 20, "required_pokemon_form_id": 0, "region_id": 0}]}
	var m290 := _make_mon("u_290", 290, 20, 40, {"moves": [33, 45, 52, 85]})
	DB.add_to_party_or_box(m290); DB.set_inventory_item(1, 4, 2)
	var bag_evo := {4: DB.get_inventory_qty(4)}
	var chk290 := EvolutionRef.check_level_up_evolution(m290, {"evolutions_doc": evo_doc, "party_size": DB.get_party().size(), "bag": bag_evo})
	if not bool(chk290.get("can_evolve", false)) or int(chk290.get("to_dex", 0)) != 291 or int(chk290.get("shed_dex", 0)) != 292: return "EC-7 #290 evolution check failed"
	var evo_out := EvolutionRef.apply_evolution(m290, chk290, {"bag": bag_evo, "to_species_data": _synth_sp(291), "species_lookup": Callable(self, "_synth_sp"), "move_lookup": Callable(self, "_synth_mv"), "to_learnset": [{"level": 0, "move_id": 210}]})
	if evo_out.get("pending_moves", []) != [210] or evo_out.get("shed_pokemon", null) == null: return "EC-7 #290->#291/#292 evolution output mismatch"
	DB.begin_transaction()
	MovesServiceRef._put_move(m290, 210, 1, {"move_lookup": Callable(self, "_synth_mv")})
	DB.save_pokemon_instance(m290)
	DB.consume_inventory_item(int(evo_out["consumed_bag_item"]), 1)
	DB.add_to_party_or_box(evo_out["shed_pokemon"])
	DB.mark_pokedex_caught(291, 0, 0, "evolution", 3); DB.mark_pokedex_caught(292, 0, 0, "evolution", 3)
	DB.commit_transaction()
	var rerr := _open_isolated_db(TEST_DB_PATH, false)
	if rerr != "": return rerr
	var m291_re: RefCounted = DB.load_pokemon_instance("u_290")
	var m292_re: RefCounted = DB.load_pokemon_instance("u_290_shed292")
	if m291_re == null or int(m291_re.get("dex")) != 291 or int((m291_re.get("moves")[1] as Dictionary)["move_id"]) != 210: return "EC-7 #291 reload mismatch"
	if m292_re == null or int(m292_re.get("dex")) != 292 or DB.get_inventory_qty(4) != 1: return "EC-7 #292 or ball-4 consumption reload mismatch"

	# 5. R4 Determinism across identical seeds (Seed 60010)
	var seqs: Array = [[], []]
	for run_idx in range(2):
		var drng := RandomNumberGenerator.new(); drng.seed = 60010
		for _k in range(15):
			var st := EncounterRoller.on_player_step(_step_ctx({"lead_ability_id": 35}), drng)
			var wi: RefCounted = st.get("wild_instance", null)
			(seqs[run_idx] as Array).append({"t": bool(st.get("triggered", false)), "w": wi.call("to_dict") if wi != null else {}})
	return "" if JSON.stringify(seqs[0]) == JSON.stringify(seqs[1]) else "R4 determinism check failed on seed 60010"


func _starter_dexes_from_modal() -> Array[int]:
	var modal_script: GDScript = load("res://scenes/starter_pick_modal.gd") as GDScript
	var raw: Array = modal_script.get_script_constant_map()["STARTER_DEXES"] as Array
	var out: Array[int] = []
	for d in raw:
		out.append(int(d))
	return out


func _first_forms_in_zones(tables: Dictionary, dexes: Array) -> Array:
	var target: Dictionary = {}
	for d in dexes:
		target[int(d)] = true
	var hits: Array = []
	var zones_dict: Dictionary = tables.get("zones", {}) as Dictionary
	var znames: Array = zones_dict.keys()
	znames.sort()
	for z_v in znames:
		var zname: String = str(z_v)
		var zobj: Dictionary = zones_dict[z_v] as Dictionary
		var pnames: Array = zobj.keys()
		pnames.sort()
		for p_v in pnames:
			var pname: String = str(p_v)
			if not (zobj[p_v] is Array):
				continue
			for entry in (zobj[p_v] as Array):
				if entry is Dictionary:
					var d_int: int = int((entry as Dictionary).get("dex", 0))
					if target.has(d_int):
						hits.append("%s/%s/#%d" % [zname, pname, d_int])
	return hits


# EC-8: First partners' first forms appear in no zone pool; field pool, evolvable list, and #608 stay intact (Item 144 / Decision 108)
func _case_ec8_first_forms_in_no_zone_pool() -> String:
	var dexes: Array[int] = _starter_dexes_from_modal()
	if dexes.size() != 3:
		return "expected 3 STARTER_DEXES from starter_pick_modal.gd, got %s" % str(dexes)
	var tables: Dictionary = SpawnDirector.get_spawn_tables()
	var live_hits: Array = _first_forms_in_zones(tables, dexes)
	if not live_hits.is_empty():
		return "first-partner first forms found in zone pools: %s" % str(live_hits)

	# Built-in falsifier on a duplicate(true) copy
	var fake: Dictionary = tables.duplicate(true)
	((fake["zones"] as Dictionary)["industrial"] as Dictionary)["regular"].append({"dex": 328, "weight": 18, "biomes": ["all"], "regions": ["all"]})
	var fake_hits: Array = _first_forms_in_zones(fake, dexes)
	if fake_hits != ["industrial/regular/#328"]:
		return "built-in falsifier expected ['industrial/regular/#328'], got %s" % str(fake_hits)

	var zones_dict: Dictionary = tables.get("zones", {}) as Dictionary
	# Item 221 (§3.8:581, §0.3): 11 outdoor zones + subway zone = 12 zones.
	if zones_dict.size() != 12:
		return "expected 12 zones, got %d" % zones_dict.size()

	var field_pool: Array = tables.get("non_legendary_field_pool", []) as Array
	if field_pool.size() != 397:
		return "non_legendary_field_pool expected len 397, got %d" % field_pool.size()
	var field_set: Dictionary = {}
	for d_v in field_pool:
		field_set[int(d_v)] = true
	for sdex in dexes:
		if not field_set.has(sdex):
			return "non_legendary_field_pool missing first partner #%d" % sdex

	var evo_pool: Array = tables.get("evolvable_from_wild_dex", []) as Array
	if evo_pool.size() != 415:
		return "evolvable_from_wild_dex expected len 415, got %d" % evo_pool.size()
	var evo_set: Dictionary = {}
	for d_v in evo_pool:
		evo_set[int(d_v)] = true
	for edex in [329, 330, 609, 857, 858]:
		if not evo_set.has(edex):
			return "evolvable_from_wild_dex missing evolved form #%d" % edex

	for hz in ["institutional", "cemetery", "ruins", "hospital"]:
		var hlist: Array = ((zones_dict.get(hz, {}) as Dictionary).get("haunted", [])) as Array
		var has_608 := false
		for entry in hlist:
			if entry is Dictionary and int((entry as Dictionary).get("dex", 0)) == 608:
				has_608 = true
				break
		if not has_608:
			return "expected #608 preserved in %s/haunted pool" % hz
	return ""


# EC-9: 24,000 non-field rolls (22,000 streets + 2,000 haunted interiors) never yield a first partner's first form (Seed 60009)
func _case_ec9_no_first_form_outside_fields() -> String:
	var dexes: Array[int] = _starter_dexes_from_modal()
	var target: Dictionary = {}
	for d in dexes:
		target[d] = true
	var rng := RandomNumberGenerator.new(); rng.seed = 60009
	var znames: Array = (SpawnDirector.get_spawn_tables().get("zones", {}) as Dictionary).keys()
	znames.sort()
	for z_v in znames:
		var zname: String = str(z_v)
		for tb in ["day", "night"]:
			var ctx := {
				"zone": zname, "biome": "city", "region": "South Atlantic",
				"time_band": tb, "haunt_stage": 0, "trainer_level": 10,
				"in_distortion_field": false,
			}
			for i in range(1000):
				var r := SpawnDirector.roll_encounter(ctx, rng)
				var rolled: int = int(r.get("dex", 0))
				if target.has(rolled):
					return "first form #%d rolled outside field in zone=%s time=%s pool=%s roll=%d" % [rolled, zname, tb, str(r.get("pool", "")), i]
	for hz in ["ruins", "hospital"]:
		for tb in ["day", "night"]:
			var hctx := {
				"zone": hz, "biome": "city", "region": "South Atlantic",
				"time_band": tb, "haunt_stage": 0, "trainer_level": 10,
				"in_distortion_field": false, "in_haunted_interior": true,
			}
			for i in range(500):
				var r := SpawnDirector.roll_encounter(hctx, rng)
				var rolled: int = int(r.get("dex", 0))
				if target.has(rolled):
					return "first form #%d rolled in haunted interior zone=%s time=%s pool=%s roll=%d" % [rolled, hz, tb, str(r.get("pool", "")), i]
	return ""


# EC-10: 20,000 parkland Distortion Field rolls yield every first partner's first form, strictly via pool=="field" (Seed 60010)
func _case_ec10_first_forms_only_by_field() -> String:
	var dexes: Array[int] = _starter_dexes_from_modal()
	var counts: Dictionary = {}
	for d in dexes:
		counts[d] = 0
	var rng := RandomNumberGenerator.new(); rng.seed = 60010
	var ctx := {
		"zone": "parkland", "biome": "city", "region": "South Atlantic",
		"time_band": "day", "haunt_stage": 0, "trainer_level": 10,
		"in_distortion_field": true, "anchors_held": 0,
	}
	for i in range(20000):
		var r := SpawnDirector.roll_encounter(ctx, rng)
		var rolled: int = int(r.get("dex", 0))
		if counts.has(rolled):
			var pool_name: String = str(r.get("pool", ""))
			if pool_name != "field":
				return "first form #%d rolled in parkland Distortion Field with pool=%s (expected field) at roll=%d" % [rolled, pool_name, i]
			counts[rolled] = int(counts[rolled]) + 1
	for d in dexes:
		if int(counts[d]) < 1:
			return "first form #%d never appeared in 20000 parkland field rolls: counts=%s" % [d, str(counts)]
	return ""


func run_test() -> bool:
	var cases := [
		["ec1_night_cemetery", Callable(self, "_case_ec1_night_cemetery")],
		["ec2_day_suburb", Callable(self, "_case_ec2_day_suburb")],
		["ec3_region_isolation_and_city_distortion", Callable(self, "_case_ec3_region_isolation_and_city_distortion")],
		["ec4_zero_legendary_and_ub_gate", Callable(self, "_case_ec4_zero_legendary_and_ub_gate")],
		["ec5_dc_haunted_interiors", Callable(self, "_case_ec5_dc_haunted_interiors")],
		["ec6_overworld_abilities_and_repel", Callable(self, "_case_ec6_overworld_abilities_and_repel")],
		["ec7_dexnav_pcbox_pokedex_evo_queue", Callable(self, "_case_ec7_dexnav_pcbox_pokedex_evo_queue")],
		["ec8_first_forms_in_no_zone_pool", Callable(self, "_case_ec8_first_forms_in_no_zone_pool")],
		["ec9_no_first_form_outside_fields", Callable(self, "_case_ec9_no_first_form_outside_fields")],
		["ec10_first_forms_only_by_field", Callable(self, "_case_ec10_first_forms_only_by_field")],
	]
	var ok := true
	for c in cases:
		var err: String = str((c[1] as Callable).call())
		if not err.is_empty():
			push_error("phase6_encounters_sim_test [%s]: %s" % [str(c[0]), err])
			ok = false
	_clean_db_files(TEST_DB_PATH)
	_restore_default_db()
	return ok
