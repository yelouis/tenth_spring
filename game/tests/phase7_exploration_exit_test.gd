extends Node

## game/tests/phase7_exploration_exit_test.gd — Item 166 (M227 / P7-6) Phase 7 Exploration Exit Tests
## Contract: docs/agent_execution_guide.md §3.11; docs/implementation_plan_exploration_and_quests.md §5 (seeds 70001-70008).

const PokemonRef := preload("res://creatures/pokemon.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const WorldClock := preload("res://world/world_clock.gd")
const EncounterRoller := preload("res://encounters/encounter_roller.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const AssetDB := preload("res://rom/asset_db.gd")
const BagActions := preload("res://battle/bag_actions.gd")
const BattleRandom := preload("res://battle/battle_random.gd")
const BattleState := preload("res://battle/state/battle_state.gd")
const FieldBagService := preload("res://inventory/field_bag_service.gd")
const DoorwaySearchService := preload("res://explore/doorway_search_service.gd")
const ExpeditionRecovery := preload("res://explore/expedition_recovery.gd")
const FamiliarityService := preload("res://explore/familiarity_service.gd")
const TravelItemsService := preload("res://explore/travel_items_service.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const MapViewPacked := preload("res://world/map_view.tscn")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")

const TEST_DB_PATH: String = "user://test/phase7_exit_test.db"
const TEST_TMP_PATH: String = "user://test/phase7_exit_test.db.tmp"
const V9_MIG_DB_PATH: String = "user://test/phase7_exit_v9.db"
const V9_MIG_TMP_PATH: String = "user://test/phase7_exit_v9.db.tmp"

const QUEST_ENGINE_PATH: String = "res://quests/quest_engine.gd"
const JOURNAL_SERVICE_PATH: String = "res://quests/journal_service.gd"
const FIELD_OBSTACLE_PATH: String = "res://explore/field_obstacle_service.gd"
const INTERIOR_CLEAR_PATH: String = "res://explore/interior_clear_service.gd"

const CALDER_LOGS_PATH: String = "res://data/lore/washington-dc/calder_logs.json"
const POSTCARDS_PATH: String = "res://data/lore/washington-dc/postcards.json"
const ITEM_META_PATH: String = "res://config/battle_item_meta_gen8.json"
const ITEM_TABLES_PATH: String = "res://config/item_tables.json"
const PARITY_160_PATH: String = "res://tests/fixtures/battle_parity_gen8/item43_and_berries.json"

const LOST_SIGNAL_BROADCAST_EXACT: String = "We're still growing. Come and eat."
const LOST_SIGNAL_TM_ITEM_ID: int = 1258
const LOST_SIGNAL_TUTOR_MOVES: Array[int] = [351, 355, 366, 393]

const ITEM166_QUEST_FILES: Array[String] = [
	"res://data/quests/washington-dc/truth_long_summer.json",
	"res://data/quests/washington-dc/key_bicycle.json",
	"res://data/quests/washington-dc/side_lost_signal.json",
	"res://data/quests/washington-dc/side_mall_surveyor_lens.json",
	"res://data/quests/washington-dc/side_dupont_wings.json",
	"res://data/quests/washington-dc/side_station_dispatch.json",
]

const MIG10_TABLES: Dictionary = {
	"site_search_state": ["site_key", "area_id", "category", "state", "search_count", "last_search_day"],
	"cleared_interior": ["interior_id", "place_id", "cleared_game_day", "capstone_stamp_id"],
	"quest_state": ["quest_id", "status", "step_index", "progress_json", "accepted_game_day", "completed_game_day"],
	"journal_log": ["entry_id", "kind", "place_id", "collected_game_day"],
	"key_item_flag": ["flag_key", "value_int", "acquired_game_day"],
	"place_familiarity": ["place_id", "game_day"],
	"bag_cache": ["id", "place_id", "area_id", "interior_id", "tile_x", "tile_y", "dropped_game_day", "items_json"],
	"garden_plot": ["plot_index", "berry_item_id", "planted_game_day", "growth_days_required", "water_count", "last_watered_day"],
	"waypost_bed_rest": ["place_id", "game_day"],
	"trip_progress": ["id", "main_quests_this_trip", "trip_start_game_day"],
}

const ITEM160_BERRIES_NG: Dictionary = {
	141: [80, "steel"], 142: [90, "fire"], 143: [90, "water"], 144: [90, "electric"], 145: [90, "grass"],
	146: [90, "ice"], 147: [90, "fighting"], 148: [90, "poison"], 149: [90, "ground"], 150: [90, "flying"],
	151: [90, "psychic"], 152: [90, "bug"], 153: [90, "rock"], 154: [90, "ghost"], 155: [90, "dragon"],
	156: [90, "dark"], 157: [90, "steel"], 158: [100, "fire"], 159: [100, "water"], 160: [100, "electric"],
}

func _fail(tag: String, msg: String) -> bool:
	push_error("FAIL [phase7_exit:%s]: %s" % [tag, msg])
	return false

func _load_scr(path: String) -> Script:
	return load(path) as Script if ResourceLoader.exists(path) else null

func _rm_db_files(base_path: String) -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var p := base_path + str(suf)
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)

func _cleanup(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null: n.get_parent().remove_child(n)
			n.free()
	var qe := _load_scr(QUEST_ENGINE_PATH)
	if qe != null:
		qe.call("set_quests_dir_override", ""); qe.call("set_lore_dir_override", ""); qe.call("clear_cache")
	_rm_db_files(TEST_DB_PATH); _rm_db_files(V9_MIG_DB_PATH)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _apply_dir_overrides(qe: Script) -> void:
	if qe == null: return
	qe.call("set_quests_dir_override", OS.get_environment("ITEM166_QUESTS_DIR_OVERRIDE").strip_edges())
	qe.call("set_lore_dir_override", OS.get_environment("ITEM166_LORE_DIR_OVERRIDE").strip_edges())
	qe.call("clear_cache")

func _reset_db(open_all_dc: bool = false) -> void:
	_rm_db_files(TEST_DB_PATH)
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")
	if open_all_dc:
		for aid in [
			"hood:washington-dc:national-mall", "hood:washington-dc:tidal-basin",
			"hood:washington-dc:dupont-circle", "hood:washington-dc:capitol-hill",
			"hood:washington-dc:union-station", "hood:washington-dc:georgetown",
			"hood:washington-dc:woodley-park",
		]:
			DB.upsert_neighbourhood_state(aid, "city:washington-dc", 2, "pick", 1000)
	_apply_dir_overrides(_load_scr(QUEST_ENGINE_PATH))

func _stub_species(dex: int) -> Dictionary:
	var types := ["normal"]
	if dex in [16, 21, 83, 84, 198, 396]: types = ["normal", "flying"]
	elif dex == 328: types = ["ground"]
	elif dex == 607: types = ["ghost", "fire"]
	elif dex == 856: types = ["psychic"]
	return {
		"dex": dex, "types": types, "abilities": [1],
		"base_stats": {"hp": 80, "atk": 70, "def": 70, "spa": 70, "spd": 70, "spe": 70},
		"gender_rate": 4, "growth_rate_id": 2, "weight_hg": 300,
	}

func _make_mon(uid: String, dex: int, lv: int, hp: int = -1, st: int = 100, caught_area: String = "") -> RefCounted:
	var p := PokemonRef.new()
	p.uid = uid; p.dex = dex; p.level = lv; p.ability_id = 1; p.gender = 1; p.stamina = st; p.caught_area_id = caught_area
	p.ivs = [15, 15, 15, 15, 15, 15] as Array[int]; p.evs = [0, 0, 0, 0, 0, 0] as Array[int]
	p.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}] as Array[Dictionary]
	p.recalc_stats(_stub_species(dex))
	p.current_hp = hp if hp >= 0 else int(p.stats.get("hp", 30))
	return p

func _seed_party(mons: Array) -> void:
	var uids: Array[String] = []
	for m in mons:
		DB.save_pokemon_instance(m); uids.append(str(m.get("uid")))
	DB.set_party_slots(uids)

func _check_required_item166_files() -> String:
	for p in [CALDER_LOGS_PATH, POSTCARDS_PATH]:
		if not FileAccess.file_exists(p): return "missing lore file: " + p
	for qp in ITEM166_QUEST_FILES:
		if not FileAccess.file_exists(qp): return "missing quest file: " + qp
	for sp in [QUEST_ENGINE_PATH, JOURNAL_SERVICE_PATH, FIELD_OBSTACLE_PATH, INTERIOR_CLEAR_PATH]:
		if _load_scr(sp) == null: return "missing script: " + sp
	return ""

func _f101_check_json_value(v: Variant, path: String, key_name: String, rx: RegEx, errs: Array[String]) -> void:
	var skip_keys := [
		"id", "entry_id", "place_id", "area_id", "location_id", "interior_id",
		"start_interior_id", "site_key", "quest_id", "giver_npc", "npc_id",
		"switch_id", "gate_id", "flag", "rollout_flag", "kind", "side_kind",
		"trigger", "start_trigger", "floor_id", "start_floor_id",
		"start_require_gate_open", "require_gate_open", "required_type", "caught_area_id",
	]
	if v is Dictionary:
		for k in (v as Dictionary).keys():
			_f101_check_json_value((v as Dictionary)[k], path + "." + str(k), str(k), rx, errs)
	elif v is Array:
		for i in range((v as Array).size()):
			_f101_check_json_value((v as Array)[i], "%s[%d]" % [path, i], key_name, rx, errs)
	elif typeof(v) == TYPE_STRING and not skip_keys.has(key_name):
		if rx.search(str(v)) != null:
			errs.append("%s: F101 hit in '%s'" % [path, str(v)])

func _compile_area(area_id: String) -> Dictionary:
	var ad := Neighbourhoods.area(area_id)
	var mp := CaricatureMap.resolve_map_path(str(ad.get("map", "")))
	return CaricatureMap.compile(ad, CaricatureMap.load_map(mp))

## Seed 70001: Fresh city -> doorway searches (double-door canonicalization) -> pickups -> Monument clear -> Above the Mall -> Leave Prompt data
func _seed_70001_fresh_city_search_interior_quest() -> bool:
	var qe := _load_scr(QUEST_ENGINE_PATH); var ics := _load_scr(INTERIOR_CLEAR_PATH)
	if qe == null or ics == null: return _fail("70001", "missing QuestEngine or InteriorClearService")
	_reset_db(false)
	DB.upsert_neighbourhood_state("hood:washington-dc:national-mall", "city:washington-dc", 2, "first_pick", 1000)
	var picks_before := NeighbourhoodProgress.picks_left(DB, "city:washington-dc")
	_seed_party([_make_mon("s70001_a", 607, 12, 20), _make_mon("s70001_b", 328, 12, 40)])
	var nm_comp: Dictionary = _compile_area("hood:washington-dc:national-mall")
	if nm_comp.is_empty(): return _fail("70001", "failed to compile national-mall.json")
	var dbl_l := Vector2i(-1, -1); var dbl_r := Vector2i(-1, -1); var doors_by_pos := {}
	for dv in nm_comp.get("doors", []):
		if dv is Dictionary and bool((dv as Dictionary).get("is_ordinary", false)) and str((dv as Dictionary).get("interior", "")).is_empty():
			doors_by_pos[Vector2i(int(dv["x"]), int(dv["y"]))] = dv
	for p_v in doors_by_pos.keys():
		var p := p_v as Vector2i; var rp := Vector2i(p.x + 1, p.y)
		if doors_by_pos.has(rp) and int(doors_by_pos[p]["stamp_id"]) == int(doors_by_pos[rp]["stamp_id"]):
			dbl_l = p; dbl_r = rp; break
	if dbl_l.x < 0: return _fail("70001", "no double-door ordinary building found on National Mall")
	var sr1 := DoorwaySearchService.interact_locked_door(DB, "hood:washington-dc:national-mall", nm_comp, dbl_l, 1, AssetDB.DEFAULT_CACHE_DIR, 70001)
	var sr2 := DoorwaySearchService.interact_locked_door(DB, "hood:washington-dc:national-mall", nm_comp, dbl_r, 1, AssetDB.DEFAULT_CACHE_DIR, 70001)
	var sr3 := DoorwaySearchService.interact_locked_door(DB, "hood:washington-dc:national-mall", nm_comp, dbl_l, 1, AssetDB.DEFAULT_CACHE_DIR, 70001)
	if not bool(sr1.get("ok", false)) or int(sr1.get("state", -1)) != DoorwaySearchService.STATE_PARTIAL:
		return _fail("70001", "first search did not reach partial: %s" % str(sr1))
	if str(sr1.get("site_key", "")) != str(sr2.get("site_key", "")) or int(sr2.get("state", -1)) != DoorwaySearchService.STATE_STRIPPED or not bool(sr3.get("picked_clean", false)):
		return _fail("70001", "double-door canonicalization/picked-clean failed")
	FieldBagService.collect_pickup_atomic(DB, "ball:70001:nm", "hood:washington-dc:national-mall", "ball", "{item:17}", 17, "", AssetDB.DEFAULT_CACHE_DIR, 1)
	FieldBagService.collect_pickup_atomic(DB, "hidden:70001:nm", "hood:washington-dc:national-mall", "hidden", "{item:26}", 26, "", AssetDB.DEFAULT_CACHE_DIR, 1)
	if DB.get_inventory_qty(17, 2) < 1 or DB.get_inventory_qty(26, 2) < 1:
		return _fail("70001", "ball/hidden pickup did not enter inventory_item")
	# Above the Mall + Washington Monument clear
	var qctx := {"game_day": 1, "cache_dir": AssetDB.DEFAULT_CACHE_DIR}
	qe.call("on_talk_npc", DB, "npc_monument_keeper", qctx)
	DB.mark_gate_opened("dc:washington-monument", "gate_monument_lift")
	qe.call("on_switch_toggled", DB, "dc:washington-monument", "sw_monument_lift", qctx)
	var clr: Dictionary = ics.call("on_capstone_inspected", DB, "dc:washington-monument", "3F", 119, 1, {"gate_monument_lift": true})
	if not bool(clr.get("cleared", false)) or not DB.is_interior_cleared("dc:washington-monument"):
		return _fail("70001", "Monument capstone clear failed: %s" % str(clr))
	qe.call("on_interior_capstone", DB, "dc:washington-monument", 119, true, qctx)
	qe.call("on_talk_npc", DB, "npc_apex_scout", qctx)
	var nm_st := DB.get_neighbourhood_state("hood:washington-dc:national-mall")
	if int(nm_st.get("state", 0)) != 3 or str(DB.get_quest_state("dc_main_national_mall").get("status", "")) != "completed":
		return _fail("70001", "Above the Mall did not finish National Mall")
	if NeighbourhoodProgress.picks_left(DB, "city:washington-dc") != picks_before + 1:
		return _fail("70001", "finishing National Mall did not grant +1 pick")
	# Verify Item 164 leave prompt data function (§3.11:673)
	var lp: Dictionary = ics.call("compute_leave_prompt_data", DB, "dc:washington-monument", 1130, "", "", AssetDB.DEFAULT_CACHE_DIR, Callable(self, "_stub_species"))
	if int(lp.get("minutes_to_camp", 0)) != 2 or int(lp.get("minutes_to_home", 0)) != 2 or int(lp.get("daylight_minutes_left", 0)) != 10:
		return _fail("70001", "leave prompt timing mismatch: %s" % str(lp))
	if int(lp.get("party_able_count", 0)) != 2 or int(lp.get("party_avg_hp_pct", 0)) <= 0:
		return _fail("70001", "leave prompt party metrics mismatch: %s" % str(lp))
	print("[EXIT 70001 OK] search+pickup+monument_clear+above_the_mall+leave_prompt=%s" % str(lp.get("daylight_tag", "")))
	return true

## Seed 70002: Blackout -> Home wake + exact-tile BagCache -> Day 6 recovery & Day 7 decay + indoor merge + 0 legacy interim recovery
func _seed_70002_blackout_bag_cache_recovery_and_decay() -> bool:
	if FileAccess.file_exists("res://encounters/" + "phase6_" + "interim_recovery.gd"):
		return _fail("70002", "legacy interim recovery file still present")
	_reset_db(true)
	var sp_cb := Callable(self, "_stub_species")
	var p0 := _make_mon("b70002_0", 607, 14, 0, 20); var p1 := _make_mon("b70002_1", 328, 14, 0, 35)
	var pc0 := _make_mon("b70002_pc", 856, 10, 25, 80)
	pc0.location = "pc_box"; pc0.box_index = 0; pc0.box_slot = 0
	DB.save_pokemon_instance(p0); DB.save_pokemon_instance(p1); DB.save_pokemon_instance(pc0)
	DB.set_party_slots([p0.uid, p1.uid])
	DB.add_inventory_item(8, 427, 1); DB.add_inventory_item(2, 17, 5); DB.add_inventory_item(3, 4, 3)
	var bo := ExpeditionRecovery.blackout_to_home(DB, {
		"place_id": "city:washington-dc", "area_id": "hood:washington-dc:georgetown",
		"interior_id": "", "tile_x": 40, "tile_y": 50, "game_day": 4,
	}, AssetDB.DEFAULT_CACHE_DIR, sp_cb)
	if not bool(bo.get("ok", false)) or not bool(bo.get("cache_written", false)) or str(bo.get("wake_destination", "")) != "home":
		return _fail("70002", "blackout_to_home failed: %s" % str(bo))
	if DB.get_inventory_qty(427, 8) != 1 or DB.get_inventory_qty(17, 2) != 0 or DB.get_inventory_qty(4, 3) != 0:
		return _fail("70002", "post-blackout bag invariant failed")
	var cache := DB.get_bag_cache()
	if str(cache.get("area_id", "")) != "hood:washington-dc:georgetown" or int(cache.get("tile_x", -1)) != 40 or int(cache.get("tile_y", -1)) != 50 or int(cache.get("dropped_game_day", -1)) != 4:
		return _fail("70002", "exact-tile bag_cache mismatch: %s" % str(cache))
	var rec6 := ExpeditionRecovery.recover_bag_cache(DB, 6)
	if not bool(rec6.get("ok", false)) or DB.get_inventory_qty(17, 2) != 5 or DB.get_inventory_qty(4, 3) != 3 or not DB.get_bag_cache().is_empty():
		return _fail("70002", "day 6 bag recovery failed: %s" % str(rec6))
	# Second blackout outdoors + third blackout indoors (Monument 2F) -> merges items at exact indoor tile -> expires Day 8
	ExpeditionRecovery.blackout_to_home(DB, {
		"place_id": "city:washington-dc", "area_id": "hood:washington-dc:georgetown",
		"interior_id": "", "tile_x": 40, "tile_y": 50, "game_day": 4,
	}, AssetDB.DEFAULT_CACHE_DIR, sp_cb)
	DB.add_inventory_item(2, 17, 2)
	ExpeditionRecovery.blackout_to_home(DB, {
		"place_id": "city:washington-dc", "area_id": "hood:washington-dc:national-mall",
		"interior_id": "dc:washington-monument|2F", "tile_x": 15, "tile_y": 10, "game_day": 5,
	}, AssetDB.DEFAULT_CACHE_DIR, sp_cb)
	var mcache := DB.get_bag_cache()
	if str(mcache.get("interior_id", "")) != "dc:washington-monument|2F" or int(mcache.get("dropped_game_day", 0)) != 5:
		return _fail("70002", "indoor merge bag_cache mismatch: %s" % str(mcache))
	var exp8 := ExpeditionRecovery.check_bag_cache_expiry(DB, 8)
	if not bool(exp8.get("expired", false)) or not DB.get_bag_cache().is_empty():
		return _fail("70002", "day 8 bag decay failed: %s" % str(exp8))
	if DB.get_inventory_qty(427, 8) != 1 or DB.get_party().size() != 2 or DB.load_pokemon_instance("b70002_pc") == null:
		return _fail("70002", "key item / party / PC did not survive decay")
	print("[EXIT 70002 OK] blackout_home+exact_tile+day6_recover+indoor_merge+decay")
	return true

## Seed 70003: Familiarity 1 -> 3 -> 10 days monotonic encounter reduction & strict GI1
func _seed_70003_familiarity_rise_and_intel_only() -> bool:
	_reset_db(true)
	DB.add_inventory_item(2, 17, 2)
	var lead := _make_mon("f70003", 607, 10)
	var sp_cb := Callable(self, "_stub_species")
	var mv_cb := func(_mid: int) -> Dictionary: return {"id": 33, "pp": 35}
	var counts := {}
	for target_days in [1, 3, 10]:
		for d in range(1, target_days + 1):
			FamiliarityService.record_visit_day(DB, "city:washington-dc", d)
			FamiliarityService.record_visit_day(DB, "city:washington-dc", d)
		var days := FamiliarityService.get_distinct_days(DB, "city:washington-dc")
		var tier := FamiliarityService.get_tier(DB, "city:washington-dc")
		if days != target_days: return _fail("70003", "expected %d distinct days, got %d" % [target_days, days])
		var intel := FamiliarityService.get_intel(DB, "city:washington-dc")
		if target_days >= 3 and not bool(intel.get("reveal_layout_and_items", false)):
			return _fail("70003", "day 3 intel flag missing: %s" % str(intel))
		if target_days >= 10 and not bool(intel.get("reveal_full_map_and_exit", false)):
			return _fail("70003", "day 10 intel flag missing: %s" % str(intel))
		var rng := RandomNumberGenerator.new(); rng.seed = 70003; var hits := 0
		for _s in range(1000):
			var r := EncounterRoller.on_player_step({
				"tile_class": TileSynth2.TILE_TALL_GRASS, "in_haunted_interior": false, "in_home_porch": false,
				"intrusion_active": false, "area_id": "hood:washington-dc:national-mall",
				"starter_place_id": "city:washington-dc", "zone": "parkland", "biome": "city",
				"region": "South Atlantic", "time_band": "day", "haunt_stage": 0, "trainer_level": 10,
				"familiarity_tier": tier, "in_distortion_field": false, "anchors_held": 0,
				"lead_pokemon": lead, "species_lookup": sp_cb, "move_lookup": mv_cb,
			}, rng)
			if bool(r.get("triggered", false)): hits += 1
		counts[target_days] = hits
	if not (int(counts[1]) > int(counts[3]) and int(counts[3]) > int(counts[10])):
		return _fail("70003", "non-monotonic encounter counts: %s" % str(counts))
	if DB.get_inventory_qty(17, 2) != 2 or not DB.get_site_search_states_in_area("hood:washington-dc:national-mall").is_empty():
		return _fail("70003", "GI1 violation: familiarity modified bag or search state")
	print("[EXIT 70003 OK] familiarity_1000_steps d1=%d d3=%d d10=%d" % [counts[1], counts[3], counts[10]])
	return true

## Seed 70004: Night Rounds + Truth quest The Long Summer -> Calder log calder_the_untended + long_summer_dc_done + persistence
func _seed_70004_truth_quest_calder_log() -> bool:
	var qe := _load_scr(QUEST_ENGINE_PATH); var js := _load_scr(JOURNAL_SERVICE_PATH)
	if qe == null or js == null: return _fail("70004", "missing QuestEngine or JournalService")
	_reset_db(true)
	# Complete Night Rounds at night in Library 1F first (plan §5:441)
	var nctx := {"game_day": 2, "time_band": "night", "has_follower": true, "follower_quest_id": "dc_main_capitol_hill", "cache_dir": AssetDB.DEFAULT_CACHE_DIR}
	qe.call("on_talk_npc", DB, "npc_marcus_bell", nctx)
	for gpos in [Vector2i(3, 3), Vector2i(16, 3), Vector2i(16, 7), Vector2i(3, 7)]:
		qe.call("on_step_tile", DB, "dc:library-of-congress", "1F", gpos, nctx)
	if str(DB.get_quest_state("dc_main_capitol_hill").get("status", "")) != "completed":
		return _fail("70004", "Night Rounds did not complete before Long Summer")
	# Guard: stamp 127 with gate_cipher_vault CLOSED must NOT start The Long Summer
	var ctx := {"game_day": 2, "cache_dir": AssetDB.DEFAULT_CACHE_DIR}
	var blocked: Dictionary = qe.call("on_interior_capstone", DB, "dc:library-of-congress", 127, false, ctx)
	if bool(blocked.get("started", false)) or str(DB.get_quest_state("dc_truth_long_summer").get("status", "")) == "active":
		return _fail("70004", "Long Summer started while gate_cipher_vault was still closed!")
	# Open gate_cipher_vault -> first inspection of stamp 127 starts The Long Summer
	DB.mark_gate_opened("dc:library-of-congress", "gate_cipher_vault")
	var st0: Dictionary = qe.call("on_interior_capstone", DB, "dc:library-of-congress", 127, true, ctx)
	if not bool(st0.get("started", false)) or str(DB.get_quest_state("dc_truth_long_summer").get("status", "")) != "active":
		return _fail("70004", "Long Summer failed to start on stamp 127: %s" % str(st0))
	# Step 1: Air & Space NE telemetry desk (test alternate tile [18, 2] of 2x2 desk!)
	var st1: Dictionary = qe.call("on_interact_spot", DB, "dc:air-and-space", "1F", Vector2i(18, 2), ctx)
	if not bool(st1.get("handled", false)): return _fail("70004", "Long Summer Air & Space desk failed: %s" % str(st1))
	# Step 2: Tidal Gauge House chart table [5, 5]
	var st2: Dictionary = qe.call("on_interact_spot", DB, "dc:tb-tidal-gauge", "1F", Vector2i(5, 5), ctx)
	if not bool(st2.get("handled", false)): return _fail("70004", "Long Summer Tidal Gauge House failed: %s" % str(st2))
	# Step 3: Hazel at Capitol Hill Bookbinder
	var st3: Dictionary = qe.call("on_talk_npc", DB, "npc_ch_clara", ctx)
	if not bool(st3.get("handled", false)): return _fail("70004", "Long Summer Hazel handoff failed: %s" % str(st3))
	# Step 4: Return to Library 2F stamp 127 -> completes & writes calder_the_untended + long_summer_dc_done
	var st4: Dictionary = qe.call("on_interior_capstone", DB, "dc:library-of-congress", 127, false, ctx)
	if not bool(st4.get("completed", false)) or str(DB.get_quest_state("dc_truth_long_summer").get("status", "")) != "completed":
		return _fail("70004", "Long Summer final decode did not complete: %s" % str(st4))
	if not DB.has_journal_log("calder_the_untended") or not DB.has_key_item_flag("long_summer_dc_done"):
		return _fail("70004", "missing calder_the_untended or long_summer_dc_done flag")
	# Reload persistence & JournalService readout
	DB.close(); DB.init_db()
	if not DB.has_journal_log("calder_the_untended") or str(DB.get_quest_state("dc_truth_long_summer").get("status", "")) != "completed":
		return _fail("70004", "Long Summer state did not survive reload")
	var logs_d: Dictionary = js.call("get_calder_logs", DB, "city:washington-dc")
	var found_log := false
	for lg_v in (logs_d.get("entries", []) as Array):
		if lg_v is Dictionary and str((lg_v as Dictionary).get("entry_id", "")) == "calder_the_untended":
			var lg := lg_v as Dictionary
			if bool(lg.get("collected", false)) and str(lg.get("text", "")).find("untended") >= 0 and str(lg.get("text", "")).find("Ruth Calder") >= 0:
				found_log = true
	if not found_log or int(logs_d.get("found_count", 0)) != 1:
		return _fail("70004", "JournalService did not expose calder_the_untended prose: %s" % str(logs_d))
	print("[EXIT 70004 OK] night_rounds+truth_long_summer+calder_the_untended+long_summer_dc_done")
	return true

## Seed 70005: Pressing on (streak 1/2/3, camp bed preserves, Home resets) + 5/7 Lincoln unlock + 8/8 DC complete + Camp stages 1/2/3
func _seed_70005_pressing_on_and_dc_complete() -> bool:
	var qe := _load_scr(QUEST_ENGINE_PATH); var js := _load_scr(JOURNAL_SERVICE_PATH)
	if qe == null or js == null: return _fail("70005", "missing QuestEngine or JournalService")
	_reset_db(true)
	var sp_cb := Callable(self, "_stub_species")
	_seed_party([_make_mon("s70005_0", 607, 15, 10, 30)])
	var hoods := [
		"hood:washington-dc:national-mall", "hood:washington-dc:tidal-basin",
		"hood:washington-dc:dupont-circle", "hood:washington-dc:capitol-hill",
		"hood:washington-dc:union-station", "hood:washington-dc:georgetown",
		"hood:washington-dc:woodley-park",
	]
	qe.call("finish_neighbourhood_shared", DB, hoods[0], {"game_day": 1, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
	if DB.get_inventory_qty(28, 2) != 0 or int(DB.get_trip_progress().get("main_quests_this_trip", 0)) != 1:
		return _fail("70005", "quest 1 streak wrong")
	qe.call("finish_neighbourhood_shared", DB, hoods[1], {"game_day": 1, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
	if DB.get_inventory_qty(28, 2) != 1 or DB.get_inventory_qty(3, 3) != 2 or DB.get_inventory_qty(26, 2) != 1:
		return _fail("70005", "quest 2 pressing-on bonus wrong")
	# Camp stage 1 scout cache claim
	var sc1: Dictionary = qe.call("on_talk_npc", DB, "npc_camp_stage1_scout", {"game_day": 1, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
	if not bool(sc1.get("claimed_cache", false)) or not DB.has_key_item_flag("camp_stage_1_claimed"):
		return _fail("70005", "camp stage 1 cache claim failed: %s" % str(sc1))
	# Camp bed preserves streak & does NOT heal HP; 2nd same-day bed rest refused
	var bed1 := ExpeditionRecovery.rest_at_camp_bed(DB, "city:washington-dc", 1)
	var bed2 := ExpeditionRecovery.rest_at_camp_bed(DB, "city:washington-dc", 1)
	var mon_after := DB.get_party()[0] as Object
	if not bool(bed1.get("ok", false)) or bool(bed2.get("ok", true)) or int(mon_after.get("current_hp")) != 10 or int(mon_after.get("stamina")) != 80:
		return _fail("70005", "camp bed stamina/HP/once-per-day invariant failed")
	if int(DB.get_trip_progress().get("main_quests_this_trip", 0)) != 2:
		return _fail("70005", "camp bed unexpectedly reset trip streak")
	qe.call("finish_neighbourhood_shared", DB, hoods[2], {"game_day": 1, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
	if DB.get_inventory_qty(29, 2) != 1 or DB.get_inventory_qty(2, 3) != 2 or DB.get_inventory_qty(50, 2) != 1:
		return _fail("70005", "quest 3 pressing-on bonus wrong")
	ExpeditionRecovery.rest_at_home(DB, AssetDB.DEFAULT_CACHE_DIR, sp_cb)
	if int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != 0:
		return _fail("70005", "Home rest did not reset trip streak")
	qe.call("finish_neighbourhood_shared", DB, hoods[3], {"game_day": 2, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
	if int(DB.get_neighbourhood_state("hood:washington-dc:lincoln-memorial").get("state", 0)) >= 1:
		return _fail("70005", "Lincoln Memorial opened early at 4/7")
	qe.call("finish_neighbourhood_shared", DB, hoods[4], {"game_day": 2, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
	if int(DB.get_neighbourhood_state("hood:washington-dc:lincoln-memorial").get("state", 0)) < 1:
		return _fail("70005", "Lincoln Memorial did not open at 5/7")
	if int(qe.call("get_camp_stage", DB, "city:washington-dc")) != 2:
		return _fail("70005", "camp stage != 2 at 5/7")
	qe.call("finish_neighbourhood_shared", DB, hoods[5], {"game_day": 2, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
	qe.call("finish_neighbourhood_shared", DB, hoods[6], {"game_day": 2, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
	NeighbourhoodProgress.enter(DB, "hood:washington-dc:lincoln-memorial")
	qe.call("finish_neighbourhood_shared", DB, "hood:washington-dc:lincoln-memorial", {"game_day": 3, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
	var prog: Dictionary = js.call("get_city_progress", DB, "city:washington-dc")
	if not bool(prog.get("city_complete", false)) or int(prog.get("camp_stage", 0)) != 3 or not DB.has_key_item_flag("dc_complete_ribbon"):
		return _fail("70005", "DC complete / camp stage 3 mismatch: %s" % str(prog))
	print("[EXIT 70005 OK] pressing_on+camp_bed+camp_stages_123+5of7_lincoln+8of8_dc_complete")
	return true

## Seed 70006: Bicycle + Lost Signal (exact broadcast + TM + tutor) + 3 extra side quests + Exit Rope + 3 Postcards + Tenth Bloom (no garden per §3.11:675)
func _seed_70006_bicycle_lost_signal_sides_postcards() -> bool:
	var qe := _load_scr(QUEST_ENGINE_PATH); var js := _load_scr(JOURNAL_SERVICE_PATH)
	var ics := _load_scr(INTERIOR_CLEAR_PATH); var fos := _load_scr(FIELD_OBSTACLE_PATH)
	if qe == null or js == null or ics == null or fos == null: return _fail("70006", "missing required services")
	_reset_db(true)
	var sp_cb := Callable(self, "_stub_species")
	var ctx := {"game_day": 1, "cache_dir": AssetDB.DEFAULT_CACHE_DIR, "species_lookup": sp_cb}
	_seed_party([_make_mon("s70006_g", 328, 12)]) # non-Flying first for Ring-Road Wings guard test

	# 1. Pre-strip Dupont hardware doorway 53,46 BEFORE starting The Bicycle (proves zero soft-lock!)
	var dp_comp: Dictionary = _compile_area("hood:washington-dc:dupont-circle")
	DoorwaySearchService.interact_locked_door(DB, "hood:washington-dc:dupont-circle", dp_comp, Vector2i(53, 46), 1, AssetDB.DEFAULT_CACHE_DIR, 70006)
	DoorwaySearchService.interact_locked_door(DB, "hood:washington-dc:dupont-circle", dp_comp, Vector2i(53, 46), 1, AssetDB.DEFAULT_CACHE_DIR, 70006)
	# Owen Bell Talk 1 grants field_kit (Item 164) -> Talk 2 starts The Bicycle
	var ow1: Dictionary = fos.call("handle_npc_talk", DB, "dc:camp-workshop", "npc_camp_owen_bell", 1)
	if not bool(ow1.get("override", false)) or not DB.has_key_item_flag("field_kit"):
		return _fail("70006", "Owen Bell Talk 1 did not grant field_kit")
	var b0: Dictionary = qe.call("on_talk_npc", DB, "npc_camp_owen_bell", ctx)
	if not bool(b0.get("started", false)) or str(DB.get_quest_state("dc_key_bicycle").get("status", "")) != "active":
		return _fail("70006", "The Bicycle failed to start on Owen Bell Talk 2: %s" % str(b0))
	var inv_before := JSON.stringify(DB.get_all_inventory())
	var b1: Dictionary = qe.call("on_doorway_searched", DB, DoorwaySearchService.DUPONT_BICYCLE_HARDWARE_SITE_KEY, ctx)
	if not bool(b1.get("handled", false)) or JSON.stringify(DB.get_all_inventory()) != inv_before:
		return _fail("70006", "Bicycle hardware search failed or drew random loot: %s" % str(b1))
	var b2: Dictionary = qe.call("on_talk_npc", DB, "npc_camp_owen_bell", ctx)
	if not bool(b2.get("completed", false)) or DB.get_inventory_qty(427, 8) != 1 or not TravelItemsService.has_bicycle(DB):
		return _fail("70006", "The Bicycle did not grant item 427 (pocket 8): %s" % str(b2))
	if NeighbourhoodProgress.waypost_minutes_from_area("city:washington-dc", "hood:washington-dc:georgetown", true) != 5:
		return _fail("70006", "Bicycle did not halve Georgetown travel time (10->5)")
	var lp_bike: Dictionary = ics.call("compute_leave_prompt_data", DB, "dc:georgetown-ruins", 1132, "", "", AssetDB.DEFAULT_CACHE_DIR, sp_cb)
	if int(lp_bike.get("minutes_to_camp", 0)) != 5 or str(lp_bike.get("daylight_tag", "")) != "amber":
		return _fail("70006", "Leave prompt did not reflect bicycle halving: %s" % str(lp_bike))

	# 2. The Lost Signal (Curator Lin + 3 exhibits + rubble/switch + exact broadcast + TM + tutor + no teaching promise)
	var ls0: Dictionary = qe.call("on_talk_npc", DB, "npc_telemetry_curator", ctx)
	if not bool(ls0.get("started", false)) or str(DB.get_quest_state("dc_side_lost_signal").get("status", "")) != "active":
		return _fail("70006", "The Lost Signal failed to start: %s" % str(ls0))
	# Check repeat exhibit guard + all 3 spots (using multi-tile positions)
	var sp_a: Dictionary = qe.call("on_interact_spot", DB, "dc:air-and-space", "1F", Vector2i(8, 11), ctx)
	var sp_dup: Dictionary = qe.call("on_interact_spot", DB, "dc:air-and-space", "1F", Vector2i(7, 10), ctx)
	var sp_b: Dictionary = qe.call("on_interact_spot", DB, "dc:air-and-space", "1F", Vector2i(11, 7), ctx)
	var sp_c: Dictionary = qe.call("on_interact_spot", DB, "dc:air-and-space", "1F", Vector2i(14, 11), ctx)
	if not bool(sp_a.get("handled", false)) or not bool(sp_dup.get("handled", false)) or not bool(sp_b.get("handled", false)) or not bool(sp_c.get("handled", false)):
		return _fail("70006", "Lost Signal 3 exhibit spots failed")
	DB.mark_gate_opened("dc:air-and-space", "clear:1F:6,7")
	DB.mark_gate_opened("dc:air-and-space", "gate_relay_wing")
	qe.call("on_switch_toggled", DB, "dc:air-and-space", "sw_relay_wing", ctx)
	var ls_tune: Dictionary = qe.call("on_interior_capstone", DB, "dc:air-and-space", 122, true, ctx)
	var tune_lines: Array = ls_tune.get("lines", [])
	if not tune_lines.has(LOST_SIGNAL_BROADCAST_EXACT):
		return _fail("70006", "Lost Signal broadcast line mismatch! Expected exact '%s', got %s" % [LOST_SIGNAL_BROADCAST_EXACT, str(tune_lines)])
	var ls_end: Dictionary = qe.call("on_talk_npc", DB, "npc_telemetry_curator", ctx)
	if str(DB.get_quest_state("dc_side_lost_signal").get("status", "")) != "completed":
		return _fail("70006", "The Lost Signal did not complete: %s" % str(ls_end))
	if DB.get_inventory_qty(LOST_SIGNAL_TM_ITEM_ID, 4) != 1 or not DB.has_key_item_flag("air_space_tutor"):
		return _fail("70006", "The Lost Signal missing TM %d or air_space_tutor flag" % LOST_SIGNAL_TM_ITEM_ID)
	var mach_move := AssetDB.machine_move_for_item(LOST_SIGNAL_TM_ITEM_ID, AssetDB.DEFAULT_CACHE_DIR)
	if mach_move > 0 and mach_move != 430:
		return _fail("70006", "TM %d resolved to unexpected move %d (exp 430)" % [LOST_SIGNAL_TM_ITEM_ID, mach_move])
	var tutors: Array = js.call("get_unlocked_move_tutors", DB, "city:washington-dc")
	var tutor_ok := false
	for tv in tutors:
		if tv is Dictionary and str((tv as Dictionary).get("flag", "")) == "air_space_tutor" and bool((tv as Dictionary).get("unlocked", false)):
			var mvs: Array = (tv as Dictionary).get("moves", [])
			if mvs.size() == LOST_SIGNAL_TUTOR_MOVES.size(): tutor_ok = true
	if not tutor_ok: return _fail("70006", "JournalService.get_unlocked_move_tutors missing air_space_tutor: %s" % str(tutors))
	var ls_post: Dictionary = qe.call("on_talk_npc", DB, "npc_telemetry_curator", ctx)
	for ln in (ls_end.get("lines", []) as Array) + (ls_post.get("lines", []) as Array):
		var low := str(ln).to_lower()
		if low.contains("teach now") or low.contains("pick a") or low.contains("choose a move"):
			return _fail("70006", "Curator Lin post-quest line promises immediate teaching: '%s'" % str(ln))

	# 3. Exit Rope (item 78) indoors vs refused outdoors
	DB.add_inventory_item(1, 78, 2)
	var er_in := TravelItemsService.use_exit_rope(DB, {"in_interior": true, "interior_id": "dc:washington-monument", "return_info": {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:national-mall", "return_x": 33, "return_y": 53}})
	var er_out := TravelItemsService.use_exit_rope(DB, {"in_interior": false})
	if not bool(er_in.get("ok", false)) or str(er_in.get("return_area_id", "")) != "hood:washington-dc:national-mall" or bool(er_out.get("ok", true)) or DB.get_inventory_qty(78, 1) != 1:
		return _fail("70006", "Exit Rope indoor/outdoor check failed: in=%s out=%s" % [str(er_in), str(er_out)])

	# 4. All 3 Lost Postcards (National Mall, Georgetown, Union Station) + live MapView interact check
	for pc_spec in [
		["hood:washington-dc:national-mall", Vector2i(68, 42), "dc_postcard_01"],
		["hood:washington-dc:georgetown", Vector2i(66, 62), "dc_postcard_02"],
		["hood:washington-dc:union-station", Vector2i(68, 53), "dc_postcard_03"],
	]:
		var pc_res: Dictionary = qe.call("try_interact_postcard", DB, str(pc_spec[0]), pc_spec[1], {"game_day": 2, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
		if not bool(pc_res.get("handled", false)) or not bool(pc_res.get("newly_found", false)) or str(pc_res.get("entry_id", "")) != str(pc_spec[2]):
			return _fail("70006", "Postcard %s failed: %s" % [str(pc_spec[2]), str(pc_res)])
		var pc_dup: Dictionary = qe.call("try_interact_postcard", DB, str(pc_spec[0]), pc_spec[1], {"game_day": 5, "cache_dir": AssetDB.DEFAULT_CACHE_DIR})
		if bool(pc_dup.get("newly_found", false)) or int(DB.get_journal_log(str(pc_spec[2])).get("collected_game_day", 0)) != 2:
			return _fail("70006", "Postcard %s was repeatable or changed day!" % str(pc_spec[2]))
	var pcs: Dictionary = js.call("get_postcards", DB, "city:washington-dc")
	if int(pcs.get("found_count", 0)) != 3 or int(pcs.get("total_count", 0)) != 3 or not bool(pcs.get("completed_all", false)) or str(pcs.get("completion_label", "")) != "3/3 Washington DC Postcards":
		return _fail("70006", "JournalService postcards mismatch: %s" % str(pcs))

	# 5. Three additional DC side quests (all rewards verified in item_tables.json)
	var tables_doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ITEM_TABLES_PATH))
	var table_item_ids := {}
	for cat_d in (tables_doc.get("categories", {}) as Dictionary).values():
		for tier_arr in ((cat_d as Dictionary).get("tiers", {}) as Dictionary).values():
			for ent in (tier_arr as Array): table_item_ids[int((ent as Dictionary).get("item_id", 0))] = true
	for r_iid in [2, 26, 12, 135, 78, 76, 28]:
		if not table_item_ids.has(r_iid): return _fail("70006", "Side-quest reward item %d not in item_tables.json" % r_iid)
	# Side #2: The Surveyor's Brass Lens
	qe.call("on_talk_npc", DB, "nm_docent_arthur", ctx)
	qe.call("on_interact_spot", DB, "dc:nm-instrument-shop", "1F", Vector2i(3, 5), ctx)
	qe.call("on_interact_spot", DB, "dc:nm-archivist-cottage", "1F", Vector2i(4, 6), ctx)
	qe.call("on_talk_npc", DB, "nm_docent_arthur", ctx)
	if str(DB.get_quest_state("dc_side_mall_surveyor_lens").get("status", "")) != "completed" or DB.get_inventory_qty(2, 3) < 2:
		return _fail("70006", "Surveyor's Brass Lens did not complete or grant rewards")
	# Side #3: Ring-Road Wings (fails without Flying-type, succeeds with Flying-type)
	qe.call("on_talk_npc", DB, "dc_chess_diana", ctx)
	qe.call("on_talk_npc", DB, "dc_chess_diana", ctx)
	if str(DB.get_quest_state("dc_side_dupont_wings").get("status", "")) != "active":
		return _fail("70006", "Ring-Road Wings passed without a Flying-type in party!")
	_seed_party([_make_mon("s70006_g", 328, 12), _make_mon("s70006_f", 396, 12)])
	qe.call("on_talk_npc", DB, "dc_chess_diana", ctx)
	if str(DB.get_quest_state("dc_side_dupont_wings").get("status", "")) != "completed" or DB.get_inventory_qty(12, 3) < 2 or DB.get_inventory_qty(135, 5) < 2:
		return _fail("70006", "Ring-Road Wings failed with Flying-type in party")
	# Side #4: The Unsent Dispatch
	qe.call("on_talk_npc", DB, "us_porter_miles", ctx)
	qe.call("on_interact_spot", DB, "dc:us-parcel-room", "1F", Vector2i(3, 5), ctx)
	qe.call("on_talk_npc", DB, "npc_ch_owen", ctx)
	qe.call("on_talk_npc", DB, "us_porter_miles", ctx)
	if str(DB.get_quest_state("dc_side_station_dispatch").get("status", "")) != "completed" or DB.get_inventory_qty(76, 1) < 2 or DB.get_inventory_qty(28, 2) < 1:
		return _fail("70006", "The Unsent Dispatch did not complete or grant rewards")

	# 6. The Tenth Bloom at dawn -> item 158 (no garden per §3.11:675)
	var dctx := {"game_day": 3, "minute_of_day": 360, "time_band": "dawn", "cache_dir": AssetDB.DEFAULT_CACHE_DIR}
	qe.call("on_talk_npc", DB, "tb_arborist_kenji", dctx)
	for ct in [Vector2i(10, 10), Vector2i(14, 10), Vector2i(18, 10)]:
		qe.call("on_interact_stamp", DB, "hood:washington-dc:tidal-basin", 100, ct, dctx)
	qe.call("on_talk_npc", DB, "tb_arborist_kenji", dctx)
	if str(DB.get_quest_state("dc_main_tidal_basin").get("status", "")) != "completed" or DB.get_inventory_qty(158, 5) < 1:
		return _fail("70006", "The Tenth Bloom did not complete or grant item 158")

	# 7. Live MapView + InteriorView integration spot-check (Bicycle doorway & Lost Signal console & Postcard in real views)
	var iv := InteriorViewScript.new(); add_child(iv)
	iv.load_interior("dc:air-and-space", 0, AssetDB.DEFAULT_CACHE_DIR, true)
	iv.enable_walking(Vector2i(9, 11), "N", {"place_id": "city:washington-dc"}, null, DB)
	iv.get_player_walker().live_input_enabled = false
	var lin_ok := iv.trigger_interact_for_walker()
	var idlg := iv.get_dialogue_box()
	if not lin_ok or idlg == null or not idlg.is_open() or not str(idlg.current_text()).contains("Lucía"):
		remove_child(iv); iv.free()
		return _fail("70006", "Live InteriorView Curator Lin post-quest dialogue failed")
	remove_child(iv); iv.free()

	print("[EXIT 70006 OK] bicycle+lost_signal+3sides+exit_rope+3postcards+tenth_bloom+live_view")
	return true

## Seed 70007: Re-run Item 160 checks (item 43, berries 141-160, 292 item meta, BagActions 30-37/42/43, parity fixture)
func _seed_70007_item160_checks() -> bool:
	if not FileAccess.file_exists(ITEM_META_PATH) or not FileAccess.file_exists(PARITY_160_PATH):
		return _fail("70007", "missing item meta or item43_and_berries parity fixture")
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ITEM_META_PATH))
	var items_map: Dictionary = meta.get("items", {})
	if int(meta.get("item_count", 0)) != 292 or items_map.size() != 292:
		return _fail("70007", "expected 292 battle items, got %d" % items_map.size())
	if int(((items_map.get("43", {}) as Dictionary).get("fling", {}) as Dictionary).get("power", 0)) != 30:
		return _fail("70007", "item 43 fling power != 30")
	for bid_v in ITEM160_BERRIES_NG.keys():
		var be: Dictionary = items_map.get(str(bid_v), {})
		var ng: Dictionary = be.get("move_363", {})
		var exp: Array = ITEM160_BERRIES_NG[bid_v]
		if int(ng.get("power", 0)) != int(exp[0]) or str(ng.get("type", "")) != str(exp[1]) or int((be.get("fling", {}) as Dictionary).get("power", 0)) != 10:
			return _fail("70007", "berry %d meta mismatch" % int(bid_v))
	for heal_id in [30, 31, 32, 33, 34, 35, 43]:
		if not BagActions.HP_HEAL_AMOUNTS.has(heal_id): return _fail("70007", "BagActions missing heal item %d" % heal_id)
	if not BagActions.STATUS_CURE_MAP.has(36) or not BagActions.STATUS_CURE_MAP.has(42) or not BagActions.REVIVE_ITEMS.has(37):
		return _fail("70007", "BagActions missing cure/revive items 36/37/42")
	var pfix: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARITY_160_PATH))
	if (pfix.get("scenarios", []) as Array).size() != 64 or not (pfix.get("known_differences", []) as Array).is_empty():
		return _fail("70007", "item43_and_berries fixture scenario/diff count mismatch")
	var rng := BattleRandom.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100})
	var sp_cb := Callable(self, "_stub_species")
	var mv_cb := func(mid: int) -> Dictionary:
		return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact"], "meta": {"crit_rate": 0}}
	var bs := BattleState.new(rng, AssetDB.DEFAULT_CACHE_DIR, sp_cb, mv_cb)
	bs.setup_sides([{"dex": 328, "level": 50, "start_hp": 50, "item_id": 43, "moves": [33]}], [{"dex": 607, "level": 50, "moves": [33]}])
	var holder: Object = bs.sides[0].active_battler()
	var hp_before := int(holder.get("hp"))
	bs.event_core.run_event(bs, "Update", holder)
	if int(holder.get("hp")) != hp_before + 20 or int(holder.get("item_id")) != 0:
		return _fail("70007", "item 43 onUpdate expected hp=%d & consumed, got hp=%d item=%d" % [hp_before + 20, int(holder.get("hp")), int(holder.get("item_id"))])
	print("[EXIT 70007 OK] item160_meta292+item43_onUpdate+bag_actions+parity64")
	return true

## Seed 70008: Re-run Item 161 Migration 10 checks + GI1 + GI2 + F101 across ALL Phase 7 JSONs
func _seed_70008_migration10_gi1_gi2_f101() -> bool:
	_rm_db_files(V9_MIG_DB_PATH)
	var base_dir := V9_MIG_DB_PATH.get_base_dir()
	if not DirAccess.dir_exists_absolute(base_dir): DirAccess.make_dir_recursive_absolute(base_dir)
	var raw: Object = ClassDB.instantiate("SQLite")
	raw.path = V9_MIG_DB_PATH
	if not raw.open_db(): return _fail("70008", "cannot open raw v9 sqlite db")
	raw.query("CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);")
	raw.query("INSERT INTO meta (key, value) VALUES ('schema_version', '9');")
	raw.close_db()
	DB.configure_paths(V9_MIG_DB_PATH, V9_MIG_TMP_PATH)
	DB.init_db()
	if not DB.is_open() or DB.get_schema_version() != 10:
		return _fail("70008", "v9->v10 upgrade failed (ver=%d)" % DB.get_schema_version())
	DB.close()
	DB.init_db()
	if not DB.is_open() or DB.get_schema_version() != 10:
		return _fail("70008", "v10 idempotent re-open failed")
	for tbl in MIG10_TABLES.keys():
		var info: Array = DB.query_rows("PRAGMA table_info(%s);" % str(tbl))
		var got_cols: Array[String] = []
		for r_v in info:
			var r := r_v as Dictionary
			if str(r.get("type", "")).to_upper().contains("REAL"):
				return _fail("70008", "GI2 violation: REAL column in %s.%s" % [str(tbl), str(r.get("name", ""))])
			got_cols.append(str(r.get("name", "")))
		if got_cols != (MIG10_TABLES[tbl] as Array):
			return _fail("70008", "table %s columns mismatch: %s" % [str(tbl), str(got_cols)])
	for fpath in ["res://world/reveal_engine.gd", "res://scenes/demo_import_server.gd"]:
		var txt := FileAccess.get_file_as_string(fpath)
		for tbl in MIG10_TABLES.keys():
			if txt.find(str(tbl)) >= 0: return _fail("70008", "GI1 leak: %s mentions %s" % [fpath, str(tbl)])
	var rx := RegEx.new()
	rx.compile("(?i)\\bPhase\\b|later phase|\\b(?:city|hood|camp|route|dc):[a-z0-9_-]+")
	var f101_errs: Array[String] = []
	var qe := _load_scr(QUEST_ENGINE_PATH)
	var scan_dirs: Array[String] = [str(qe.call("quests_dir")), str(qe.call("lore_dir"))]
	for folder in scan_dirs:
		var da := DirAccess.open(folder)
		if da == null: return _fail("70008", "missing folder " + folder)
		da.list_dir_begin(); var fn := da.get_next()
		while not fn.is_empty():
			if fn.ends_with(".json"):
				var jp := folder.path_join(fn)
				var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(jp))
				if parsed == null: return _fail("70008", "invalid JSON: " + jp)
				_f101_check_json_value(parsed, jp, "", rx, f101_errs)
			fn = da.get_next()
		da.list_dir_end()
	if not f101_errs.is_empty(): return _fail("70008", "F101 errors: %s" % str(f101_errs))
	print("[EXIT 70008 OK] mig10_10tables+0real_GI2+GI1+F101_all_phase7_jsons")
	return true

func _finish_all_item166_from_any_state(qe: Script, day: int, sp_cb: Callable) -> String:
	var ctx := {"game_day": day, "cache_dir": AssetDB.DEFAULT_CACHE_DIR, "species_lookup": sp_cb}
	DB.set_key_item_flag("field_kit", 1, day)
	DB.mark_gate_opened("dc:library-of-congress", "gate_cipher_vault")
	DB.mark_gate_opened("dc:air-and-space", "clear:1F:6,7")
	DB.mark_gate_opened("dc:air-and-space", "gate_relay_wing")
	# Ensure all 6 Item 166 quests & 3 postcards can still finish (zero soft-lock proof)
	qe.call("on_talk_npc", DB, "npc_camp_owen_bell", ctx)
	qe.call("on_doorway_searched", DB, DoorwaySearchService.DUPONT_BICYCLE_HARDWARE_SITE_KEY, ctx)
	qe.call("on_talk_npc", DB, "npc_camp_owen_bell", ctx)
	qe.call("on_interior_capstone", DB, "dc:library-of-congress", 127, true, ctx)
	qe.call("on_interact_spot", DB, "dc:air-and-space", "1F", Vector2i(17, 3), ctx)
	qe.call("on_interact_spot", DB, "dc:tb-tidal-gauge", "1F", Vector2i(5, 5), ctx)
	qe.call("on_talk_npc", DB, "npc_ch_clara", ctx)
	qe.call("on_interior_capstone", DB, "dc:library-of-congress", 127, false, ctx)
	qe.call("on_talk_npc", DB, "npc_telemetry_curator", ctx)
	for pt in [Vector2i(7, 10), Vector2i(10, 8), Vector2i(13, 10)]:
		qe.call("on_interact_spot", DB, "dc:air-and-space", "1F", pt, ctx)
	qe.call("on_switch_toggled", DB, "dc:air-and-space", "sw_relay_wing", ctx)
	qe.call("on_interior_capstone", DB, "dc:air-and-space", 122, true, ctx)
	qe.call("on_talk_npc", DB, "npc_telemetry_curator", ctx)
	qe.call("on_talk_npc", DB, "nm_docent_arthur", ctx)
	qe.call("on_interact_spot", DB, "dc:nm-instrument-shop", "1F", Vector2i(3, 5), ctx)
	qe.call("on_interact_spot", DB, "dc:nm-archivist-cottage", "1F", Vector2i(3, 5), ctx)
	qe.call("on_talk_npc", DB, "nm_docent_arthur", ctx)
	qe.call("on_talk_npc", DB, "dc_chess_diana", ctx)
	qe.call("on_talk_npc", DB, "dc_chess_diana", ctx)
	qe.call("on_talk_npc", DB, "us_porter_miles", ctx)
	qe.call("on_interact_spot", DB, "dc:us-parcel-room", "1F", Vector2i(3, 5), ctx)
	qe.call("on_talk_npc", DB, "npc_ch_owen", ctx)
	qe.call("on_talk_npc", DB, "us_porter_miles", ctx)
	for pc_p in [["hood:washington-dc:national-mall", Vector2i(68, 42)], ["hood:washington-dc:georgetown", Vector2i(66, 62)], ["hood:washington-dc:union-station", Vector2i(68, 53)]]:
		qe.call("try_interact_postcard", DB, str(pc_p[0]), pc_p[1], ctx)
	for qid in ["dc_truth_long_summer", "dc_key_bicycle", "dc_side_lost_signal", "dc_side_mall_surveyor_lens", "dc_side_dupont_wings", "dc_side_station_dispatch"]:
		if str(DB.get_quest_state(qid).get("status", "")) != "completed":
			return "soft-lock on quest " + qid
	if DB.get_inventory_qty(427, 8) != 1 or not DB.has_journal_log("calder_the_untended") or DB.get_journal_logs("postcard", "city:washington-dc").size() != 3:
		return "soft-lock on key item / calder log / postcards"
	return ""

## R6 1,000-trial seeded exploration batch (strict F143, R4 deterministic x2, zero soft-locks)
func _run_exploration_batch(seed_val: int, trials: int) -> Dictionary:
	var qe := _load_scr(QUEST_ENGINE_PATH); var ics := _load_scr(INTERIOR_CLEAR_PATH)
	var sp_cb := Callable(self, "_stub_species")
	var rng := RandomNumberGenerator.new(); rng.seed = seed_val
	var dp_comp: Dictionary = _compile_area("hood:washington-dc:dupont-circle")
	var digest: int = 2166136261
	var counts := {"searches": 0, "blackouts": 0, "recoveries": 0, "decays": 0, "epochs_verified": 0, "postcards": 0, "clears": 0}
	_reset_db(true)
	_seed_party([_make_mon("b_0", 396, 15, 30, 60), _make_mon("b_1", 607, 15, 30, 60)])
	var base_mc_cnt: int = int((DB.query_rows("SELECT COUNT(*) AS c FROM map_cell;")[0] as Dictionary).get("c", 0))
	var base_ar_cnt: int = int((DB.query_rows("SELECT COUNT(*) AS c FROM area_reveal;")[0] as Dictionary).get("c", 0))
	var day := 1
	for t in range(trials):
		var ctx := {"game_day": day, "cache_dir": AssetDB.DEFAULT_CACHE_DIR, "species_lookup": sp_cb}
		var op := rng.randi_range(0, 9)
		match op:
			0:
				var s_q: Dictionary = qe.call("on_doorway_searched", DB, DoorwaySearchService.DUPONT_BICYCLE_HARDWARE_SITE_KEY, ctx)
				if not bool(s_q.get("handled", false)):
					DoorwaySearchService.interact_locked_door(DB, "hood:washington-dc:dupont-circle", dp_comp, Vector2i(53, 46), day, AssetDB.DEFAULT_CACHE_DIR, seed_val + t)
				counts["searches"] += 1
			1:
				DB.add_inventory_item(2, 17, rng.randi_range(1, 5))
				ExpeditionRecovery.blackout_to_home(DB, {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:georgetown", "interior_id": "", "tile_x": 40, "tile_y": 50, "game_day": day}, AssetDB.DEFAULT_CACHE_DIR, sp_cb)
				counts["blackouts"] += 1
			2:
				if not DB.get_bag_cache().is_empty():
					if rng.randi_range(0, 1) == 0:
						ExpeditionRecovery.recover_bag_cache(DB, day + 1); counts["recoveries"] += 1
					else:
						day += 3; ExpeditionRecovery.check_bag_cache_expiry(DB, day); counts["decays"] += 1
			3:
				FamiliarityService.record_visit_day(DB, "city:washington-dc", day)
				ExpeditionRecovery.rest_at_camp_bed(DB, "city:washington-dc", day)
				day += 1
			4:
				DB.set_key_item_flag("field_kit", 1, day)
				qe.call("on_talk_npc", DB, "npc_camp_owen_bell", ctx)
			5:
				DB.mark_gate_opened("dc:library-of-congress", "gate_cipher_vault")
				qe.call("on_interior_capstone", DB, "dc:library-of-congress", 127, true, ctx)
				qe.call("on_interact_spot", DB, "dc:air-and-space", "1F", Vector2i(17, 3), ctx)
				qe.call("on_interact_spot", DB, "dc:tb-tidal-gauge", "1F", Vector2i(5, 5), ctx)
				qe.call("on_talk_npc", DB, "npc_ch_clara", ctx)
			6:
				DB.set_key_item_flag("field_kit", 1, day)
				qe.call("on_talk_npc", DB, "npc_telemetry_curator", ctx)
				var sp_opts: Array[Vector2i] = [Vector2i(7, 10), Vector2i(10, 8), Vector2i(13, 10)]
				var sp_pick: Vector2i = sp_opts[rng.randi_range(0, 2)]
				qe.call("on_interact_spot", DB, "dc:air-and-space", "1F", sp_pick, ctx)
			7:
				qe.call("on_talk_npc", DB, "nm_docent_arthur", ctx)
				qe.call("on_talk_npc", DB, "dc_chess_diana", ctx)
				qe.call("on_talk_npc", DB, "us_porter_miles", ctx)
			8:
				var pcs := [["hood:washington-dc:national-mall", Vector2i(68, 42)], ["hood:washington-dc:georgetown", Vector2i(66, 62)], ["hood:washington-dc:union-station", Vector2i(68, 53)]]
				var pick: Array = pcs[rng.randi_range(0, 2)]
				var pr: Dictionary = qe.call("try_interact_postcard", DB, str(pick[0]), pick[1], ctx)
				if bool(pr.get("newly_found", false)): counts["postcards"] += 1
			9:
				DB.mark_gate_opened("dc:washington-monument", "gate_monument_lift")
				var cr: Dictionary = ics.call("on_capstone_inspected", DB, "dc:washington-monument", "3F", 119, day, {"gate_monument_lift": true})
				if bool(cr.get("cleared", false)): counts["clears"] += 1
		for row_v in DB.get_all_inventory():
			var q := int((row_v as Dictionary).get("qty", -1))
			if q < 0 or q > 999: return {"ok": false, "err": "stack out of bounds %d at trial %d" % [q, t]}
		if str(DB.get_quest_state("dc_key_bicycle").get("status", "")) == "completed" and DB.get_inventory_qty(427, 8) != 1:
			return {"ok": false, "err": "item 427 lost after completion at trial %d" % t}
		var cur_mc_cnt: int = int((DB.query_rows("SELECT COUNT(*) AS c FROM map_cell;")[0] as Dictionary).get("c", 0))
		var cur_ar_cnt: int = int((DB.query_rows("SELECT COUNT(*) AS c FROM area_reveal;")[0] as Dictionary).get("c", 0))
		if cur_mc_cnt != base_mc_cnt or cur_ar_cnt != base_ar_cnt:
			return {"ok": false, "err": "GI1 leak into map_cell/area_reveal at trial %d" % t}
		if (t + 1) % 50 == 0:
			var sl_err := _finish_all_item166_from_any_state(qe, day, sp_cb)
			if not sl_err.is_empty(): return {"ok": false, "err": "%s at trial %d" % [sl_err, t]}
			counts["epochs_verified"] += 1
			_reset_db(true)
			_seed_party([_make_mon("b_0", 396, 15, 30, 60), _make_mon("b_1", 607, 15, 30, 60)])
			day = 1
		digest = ((digest ^ (op + DB.get_all_inventory().size() * 7 + DB.get_journal_logs().size() * 13)) * 16777619) & 0xFFFFFFFF
	return {"ok": true, "trials": trials, "seed": seed_val, "digest": digest, "counts": counts}

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe(): return _fail("init", "DB.assert_test_safe failed")
	var pre_err := _check_required_item166_files()
	if not pre_err.is_empty():
		_cleanup(); return _fail("prereq", pre_err)
	var ok := true
	ok = ok and _seed_70001_fresh_city_search_interior_quest()
	ok = ok and _seed_70002_blackout_bag_cache_recovery_and_decay()
	ok = ok and _seed_70003_familiarity_rise_and_intel_only()
	ok = ok and _seed_70004_truth_quest_calder_log()
	ok = ok and _seed_70005_pressing_on_and_dc_complete()
	ok = ok and _seed_70006_bicycle_lost_signal_sides_postcards()
	ok = ok and _seed_70007_item160_checks()
	ok = ok and _seed_70008_migration10_gi1_gi2_f101()
	if ok:
		var b1 := _run_exploration_batch(202616602, 1000)
		var b2 := _run_exploration_batch(202616602, 1000)
		if not bool(b1.get("ok", false)) or not bool(b2.get("ok", false)) or int(b1.get("digest", -1)) != int(b2.get("digest", -2)):
			ok = _fail("batch", "1000-trial batch failed or non-deterministic: b1=%s b2=%s" % [str(b1), str(b2)])
		else:
			print("[ITEM166_EXPLORE_BATCH] trials=1000/1000 seed=202616602 r4_eq=true digest=%d counts=%s" % [int(b1["digest"]), str(b1["counts"])])
	_cleanup()
	if ok: print("[PASS] phase7_exploration_exit_test (seeds 70001-70008 + 1000-trial batch)")
	return ok
