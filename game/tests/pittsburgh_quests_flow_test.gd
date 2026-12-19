extends Node

## game/tests/pittsburgh_quests_flow_test.gd — Item 207 (M269)
## Verifies all 8 Pittsburgh main quests end-to-end, camp growth stages 1–3 + 17 overrides,
## finale unlock & city completion spread (Item 180), The Bicycle (Item 188 lacks_item),
## postcards / landmark doors / absence of calder_logs, haunted standalone clears,
## and a deterministic 1,000-trial batch.

const QuestEngineRef := preload("res://quests/quest_engine.gd")
const JournalServiceRef := preload("res://quests/journal_service.gd")
const TrainerBattleServiceRef := preload("res://quests/trainer_battle_service.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const InteriorClearServiceRef := preload("res://explore/interior_clear_service.gd")
const DoorwaySearchServiceRef := preload("res://explore/doorway_search_service.gd")
const BattleEngineRef := preload("res://battle/battle_engine.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const LevelRuleRef := preload("res://encounters/level_rule.gd")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const CaricatureMapRef := preload("res://world/caricature/caricature_map.gd")
const MapConstantsRef := preload("res://world/map_constants.gd")

const TEST_DB_PATH := "user://test/pittsburgh_quests_flow_test.db"
const TEST_DB_TMP := "user://test/pittsburgh_quests_flow_test.db.tmp"
const TEST_NH_PATH := "user://test/pittsburgh_quests_flow_nh.json"
const BATCH_SEED := 202620701
const BATCH_TRIALS := 1000
const PIT_PLACE := "city:pittsburgh"
const PIT_BIKE_SITE_KEY := "hood:pittsburgh:strip-district:77,61"

const ALL_MAIN_QUEST_IDS: Array[String] = [
	"pit_main_the_point",
	"pit_main_north_shore",
	"pit_main_mount_washington",
	"pit_main_strip_district",
	"pit_main_oakland",
	"pit_main_schenley_park",
	"pit_main_carrie_furnace",
	"pit_main_south_side_flats",
]

const EXPECTED_SPREAD_NEIGHBOURS: Array[String] = [
	"site:cuyahoga-valley",
	"city:cleveland",
	"site:cherry-springs",
	"city:washington-dc",
	"city:detroit",
]

const EXPECTED_LANDMARK_DOORS: Array[String] = [
	"pit_city_county_building",
	"pit_fort_pitt_blockhouse",
	"pit_warhol_museum",
	"pit_science_center",
	"pit_produce_terminal",
	"pit_carnegie_museum",
	"pit_phipps_conservatory",
]


static func _fake_species(dex: int) -> Dictionary:
	var t_list: Array[String] = ["normal"]
	if dex == 393 or dex == 194:
		t_list = ["water"]
	elif dex in [599, 81, 304]:
		t_list = ["steel"]
	elif dex in [420, 315, 546]:
		t_list = ["grass"]
	return {
		"dex": dex,
		"types": t_list,
		"base_stats": {"hp": 55, "atk": 65, "def": 55, "spa": 50, "spd": 55, "spe": 65},
		"abilities": [1],
		"base_exp": 64,
		"growth_rate_id": 4,
		"ev_yield": {"atk": 1},
		"gender_rate": 4,
	}


static func _fake_move(mid: int) -> Dictionary:
	return {
		"id": mid,
		"power": 120 if mid == 89 else 40,
		"accuracy": 100,
		"pp": 35,
		"priority": 0,
		"type": "normal",
		"damage_class": "physical",
		"target": "normal",
		"flags": ["contact"],
	}


func _cleanup_test_db() -> void:
	NeighbourhoodsRef.set_config_path_for_tests("")
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_DB_TMP, TEST_NH_PATH]:
		var abs_p := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


# Temporary ready=true test roster until Item 208 turns city:pittsburgh live (Item 216, §0.3 / §12:1329).
func _enable_pit_ready_for_test() -> void:
	NeighbourhoodsRef.set_config_path_for_tests("")
	if NeighbourhoodsRef.is_ready(PIT_PLACE):
		return
	var doc := JSON.parse_string(FileAccess.get_file_as_string("res://config/neighbourhoods.json")) as Dictionary
	var cities: Array = doc.get("cities", []) as Array
	for i in range(cities.size()):
		if cities[i] is Dictionary and str((cities[i] as Dictionary).get("place_id", "")) == PIT_PLACE:
			var c: Dictionary = (cities[i] as Dictionary).duplicate(true)
			c["ready"] = true
			cities[i] = c
	doc["cities"] = cities
	var abs_p := ProjectSettings.globalize_path(TEST_NH_PATH)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var fh := FileAccess.open(abs_p, FileAccess.WRITE)
	if fh != null:
		fh.store_string(JSON.stringify(doc))
		fh.close()
	NeighbourhoodsRef.set_config_path_for_tests(TEST_NH_PATH)


func _reset_db() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
	_cleanup_test_db()
	_enable_pit_ready_for_test()
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	DB.insert_distort_entry("city:washington-dc", 100, "starter")
	DB.insert_distort_entry(PIT_PLACE, 110, "spread")
	NeighbourhoodProgressRef.ensure_camp(DB, PIT_PLACE)
	QuestEngineRef.set_quests_dir_override("")
	QuestEngineRef.set_lore_dir_override("")
	QuestEngineRef.clear_cache()
	DoorwaySearchServiceRef.clear_cache()


func _seed_party(levels: Array[int], water_slot0: bool = true) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 207201
	var uids: Array[String] = []
	var out: Array = []
	for i in range(levels.size()):
		var dex := 393 if (i == 0 and water_slot0) else (447 if i == 1 else 506)
		var m := PokemonRef.generate_wild(dex, levels[i], rng, {
			"uid": "pit_qflow_p_%d" % i,
			"species_data": _fake_species(dex),
			"caught_area_id": "hood:pittsburgh:the-point",
		})
		m.moves = [{"move_id": 89, "pp": 35, "pp_max": 35}]
		DB.save_pokemon_instance(m)
		uids.append(m.uid)
		out.append(m)
	DB.set_party_slots(uids)
	return out


func _open_hoods(ids: Array[String]) -> void:
	for aid in ids:
		DB.upsert_neighbourhood_state(aid, PIT_PLACE, 2, "pick", 1)


func _lines_contain(lines_v: Variant, needle: String) -> bool:
	if not (lines_v is Array):
		return false
	for lv in (lines_v as Array):
		if str(lv).contains(needle):
			return true
	return false


func _win_trainer_prompt(pb: Dictionary, expected_pic: int, seed_val: int) -> Dictionary:
	var spec: Dictionary = pb.get("spec", {}) as Dictionary
	if int(spec.get("party_limit", -1)) != 0:
		return {"ok": false, "err": "expected party_limit=0"}
	if int(spec.get("trainer_pic", -1)) != expected_pic:
		return {"ok": false, "err": "expected trainer_pic=%d, got %s" % [expected_pic, str(spec.get("trainer_pic", -1))]}
	var team_spec: Array = spec.get("team", []) as Array
	if team_spec.size() != 3:
		return {"ok": false, "err": "expected 3 team entries, got %d" % team_spec.size()}
	for tv in team_spec:
		if tv is Dictionary and (tv as Dictionary).has("level"):
			return {"ok": false, "err": "quest keeper team must omit level field so LevelRule applies"}
	var exp_lv: int = LevelRuleRef.trainer_level_for_db(DB)
	var enemies: Array = TrainerBattleServiceRef.build_trainer_team(
		team_spec, exp_lv, seed_val, "", Callable(self, "_fake_species"), Callable(self, "_fake_move")
	)
	if enemies.size() != 3:
		return {"ok": false, "err": "enemy team build size mismatch"}
	for ev in enemies:
		if int((ev as Object).get("level")) != exp_lv:
			return {"ok": false, "err": "enemy level != LevelRule (%d vs %d)" % [int((ev as Object).get("level")), exp_lv]}
	var eng := BattleEngineRef.new(null, "", Callable(self, "_fake_species"), Callable(self, "_fake_move"))
	var st: Dictionary = eng.start_trainer_battle_from_db(DB, enemies, {
		"seed": seed_val,
		"trainer_name": str(spec.get("npc_name", "")),
		"trainer_sprite": str(spec.get("sprite", "")),
		"party_limit": 0,
		"zone": "parkland",
	})
	if not bool(st.get("ok", false)) or bool(eng.battle.get("can_flee")):
		return {"ok": false, "err": "trainer start/can_flee invalid"}
	var guard := 0
	while not eng.is_ended() and guard < 80:
		guard += 1
		var ch_res: Dictionary = eng.submit_player_choice("move 1")
		if not bool(ch_res.get("ok", false)):
			for sw in range(2, 7):
				if bool((eng.submit_player_choice("switch %d" % sw) as Dictionary).get("ok", false)):
					break
	if not eng.is_ended() or int(eng.battle.get("winner")) != 0:
		return {"ok": false, "err": "trainer battle did not win"}
	eng.commit_outcome_to_db(DB, {})
	return {"ok": true, "battle_id": str(spec.get("battle_id", "")), "exp_lv": exp_lv}


func _check_all_8_main_quests_camp_growth_and_spread() -> String:
	_reset_db()
	var pit_defs := QuestEngineRef.list_quest_defs(PIT_PLACE)
	if pit_defs.size() != 9:
		return "expected 9 Pittsburgh quests (8 main + The Bicycle), got %d" % pit_defs.size()
	for qid in ALL_MAIN_QUEST_IDS:
		if QuestEngineRef.get_quest_def(qid).is_empty():
			return "missing quest def: %s" % qid

	_seed_party([45, 45, 45], false)
	_open_hoods([
		"hood:pittsburgh:the-point",
		"hood:pittsburgh:north-shore",
		"hood:pittsburgh:mount-washington",
		"hood:pittsburgh:strip-district",
		"hood:pittsburgh:oakland",
		"hood:pittsburgh:schenley-park",
		"hood:pittsburgh:carrie-furnace",
	])
	if str(QuestEngineRef.get_quest_status(DB, "pit_main_south_side_flats").get("status", "")) != "locked":
		return "South Side Flats finale quest not locked before 5/7 finished"
	if QuestEngineRef.get_camp_stage(DB, PIT_PLACE) != 0:
		return "camp stage expected 0 before any finishes"

	# 1. The Point — Where the Rivers Meet (fail without Water-type -> seed Water -> item 7 x3)
	var pit_ctx := {"place_id": PIT_PLACE, "game_day": 1, "species_lookup": Callable(self, "_fake_species")}
	var tp_st := QuestEngineRef.on_talk_npc(DB, "pit_tp_fisher", pit_ctx)
	if not bool(tp_st.get("started", false)):
		return "Q1 Where the Rivers Meet did not start"
	var tp_fail := QuestEngineRef.on_talk_npc(DB, "pit_tp_fisher", pit_ctx)
	if bool(tp_fail.get("completed", false)) or int((tp_fail.get("party_check", {}) as Dictionary).get("matched", -1)) != 0:
		return "Q1 passed without a Water-type party member"
	_seed_party([45, 45, 45], true)
	var tp_fin := QuestEngineRef.on_talk_npc(DB, "pit_tp_fisher", pit_ctx)
	if not bool(tp_fin.get("completed", false)) or DB.get_inventory_qty(7, 3) < 3:
		return "Q1 Where the Rivers Meet completion / item 7 x3 failed"
	var tp_after := QuestEngineRef.on_talk_npc(DB, "pit_tp_fisher", pit_ctx)
	if not _lines_contain(tp_after.get("lines", []), "rose first where the rivers met"):
		return "Q1 completed_lines missing reveal phrase"

	# 2. North Shore — Every Bridge (wrong-order reset -> 6 plates -> Dorota NO battle -> item 745 + Camp Stage 1!)
	var ns_st := QuestEngineRef.on_talk_npc(DB, "pit_ns_dorota", {"place_id": PIT_PLACE, "game_day": 1})
	if not bool(ns_st.get("started", false)):
		return "Q2 Every Bridge did not start"
	var ns_wrong := QuestEngineRef.on_interact_sign(DB, "hood:pittsburgh:north-shore", Vector2i(53, 94), {"place_id": PIT_PLACE, "game_day": 1})
	if not bool(ns_wrong.get("reset", false)) or int(ns_wrong.get("seq_idx", -1)) != 0:
		return "Q2 wrong first plate did not reset"
	for p_x in [45, 53, 61, 69, 77, 85]:
		QuestEngineRef.on_interact_sign(DB, "hood:pittsburgh:north-shore", Vector2i(p_x, 94), {"place_id": PIT_PLACE, "game_day": 1})
	var ns_fin := QuestEngineRef.on_talk_npc(DB, "pit_ns_dorota", {"place_id": PIT_PLACE, "game_day": 1})
	if ns_fin.has("prompt_battle"):
		return "Q2 Every Bridge must have no battle"
	if not bool(ns_fin.get("completed", false)) or DB.get_inventory_qty(745, 4) < 1:
		return "Q2 Every Bridge completion / item 745 failed"
	if QuestEngineRef.get_camp_stage(DB, PIT_PLACE) != 1:
		return "camp stage did not advance to 1 after 2 finished hoods"
	var dyn_s1 := QuestEngineRef.get_dynamic_npcs_for_interior(DB, "pittsburgh:camp-trading-post", "1F", {"place_id": PIT_PLACE})
	if dyn_s1.size() != 1 or str((dyn_s1[0] as Dictionary).get("id", "")) != "pit_camp_stage1_walker":
		return "stage 1 NPC Celina missing from camp-trading-post"
	var cel1 := QuestEngineRef.on_talk_npc(DB, "pit_camp_stage1_walker", {"place_id": PIT_PLACE, "game_day": 1})
	if not bool(cel1.get("claimed_cache", false)) or not DB.has_key_item_flag("pit_camp_stage_1_claimed"):
		return "stage 1 Celina cache claim / pit_camp_stage_1_claimed failed"
	var cel2 := QuestEngineRef.on_talk_npc(DB, "pit_camp_stage1_walker", {"place_id": PIT_PLACE, "game_day": 1})
	if bool(cel2.get("claimed_cache", true)) or not _lines_contain(cel2.get("lines", []), "remembers it's a city"):
		return "stage 1 Celina repeat after_lines mismatch"
	var ov_s1 := QuestEngineRef.get_outdoor_npc_override_lines(DB, "pit_camp_gate_guard", PIT_PLACE)
	if not _lines_contain(ov_s1, "Two neighbourhoods back on the board"):
		return "stage 1 gate guard override mismatch"

	# 3. Mount Washington — The Incline (3 counterweights -> wheel 131 -> Keeper Radomir trainer_pic=9 -> pit_gear_3)
	var mw_st := QuestEngineRef.on_talk_npc(DB, "pit_di_operator", {"place_id": PIT_PLACE, "game_day": 1})
	if not bool(mw_st.get("started", false)):
		return "Q3 The Incline did not start"
	var sw_di := 0
	for sw_pair in [["sw_car_1", "gate_hoist_2"], ["sw_car_2", "gate_hoist_3"], ["sw_car_3", "gate_wheel"]]:
		sw_di += 1
		var swr := QuestEngineRef.on_switch_toggled(DB, "pittsburgh:duquesne-incline", str(sw_pair[0]), {"place_id": PIT_PLACE, "game_day": 1})
		DB.mark_gate_opened("pittsburgh:duquesne-incline", str(sw_pair[1]))
		if not bool(swr.get("handled", false)) or int(swr.get("step_index", -1)) != sw_di:
			return "Q3 Incline switch failed: %s" % str(sw_pair[0])
	var mw_cap := QuestEngineRef.on_interior_capstone(DB, "pittsburgh:duquesne-incline", 131, true, {"place_id": PIT_PLACE, "game_day": 1})
	if not bool(mw_cap.get("handled", false)) or int(mw_cap.get("step_index", -1)) != 4:
		return "Q3 Incline wheel capstone did not advance"
	var mw_pr := QuestEngineRef.on_talk_npc(DB, "pit_di_keeper", {"place_id": PIT_PLACE, "game_day": 1})
	if not (mw_pr.get("prompt_battle") is Dictionary):
		return "Q3 Keeper Radomir did not prompt battle"
	var mw_bat := _win_trainer_prompt(mw_pr["prompt_battle"] as Dictionary, 9, 207211)
	if not bool(mw_bat.get("ok", false)) or int(mw_bat.get("exp_lv", 0)) != 41:
		return "Q3 Radomir battle / LevelRule failed: %s" % str(mw_bat)
	var mw_fin := QuestEngineRef.on_trainer_battle_won(DB, str(mw_bat["battle_id"]), {"place_id": PIT_PLACE, "game_day": 1})
	if not bool(mw_fin.get("completed", false)) or not DB.has_key_item_flag("pit_gear_3"):
		return "Q3 The Incline completion / pit_gear_3 flag failed"

	# 4. Strip District — Dawn Auction (dawn/day gate -> Kosta -> Ludmila in sd-penn-bakery -> Yolanda -> Fulvio)
	var sd_dusk := QuestEngineRef.on_talk_npc(DB, "pit_sd_auctioneer", {"place_id": PIT_PLACE, "game_day": 1, "time_band": "dusk"})
	if bool(sd_dusk.get("started", false)) or not _lines_contain(sd_dusk.get("lines", []), "auction's done for the day"):
		return "Q4 Dawn Auction started at dusk"
	var sd_st := QuestEngineRef.on_talk_npc(DB, "pit_sd_auctioneer", {"place_id": PIT_PLACE, "game_day": 2, "time_band": "day"})
	if not bool(sd_st.get("started", false)):
		return "Q4 Dawn Auction did not start during day"
	for nid in ["pit_sd_fishmonger", "pit_sd_baker", "pit_sd_roaster"]:
		var r := QuestEngineRef.on_talk_npc(DB, nid, {"place_id": PIT_PLACE, "game_day": 2, "time_band": "day"})
		if not bool(r.get("handled", false)) or bool(r.get("completed", false)):
			return "Q4 auction delivery step failed at %s" % nid
	var sd_fin := QuestEngineRef.on_talk_npc(DB, "pit_sd_auctioneer", {"place_id": PIT_PLACE, "game_day": 2, "time_band": "day"})
	if not bool(sd_fin.get("completed", false)) or DB.get_inventory_qty(26, 2) < 2 or DB.get_inventory_qty(33, 2) < 2:
		return "Q4 Dawn Auction completion / items failed"

	# 5. Oakland — The Nationality Rooms (4 keys -> lectern 126 -> Dr. Kowalczyk -> 5/7 Finale Open + Camp Stage 2!)
	var oa_st := QuestEngineRef.on_talk_npc(DB, "pit_cl_professor", {"place_id": PIT_PLACE, "game_day": 2})
	if not bool(oa_st.get("started", false)):
		return "Q5 Nationality Rooms did not start"
	var sw_cl := 0
	for sw_pair in [["sw_key_1", "gate_room_2"], ["sw_key_2", "gate_room_3"], ["sw_key_3", "gate_room_4"], ["sw_key_4", "gate_lectern"]]:
		sw_cl += 1
		var swr := QuestEngineRef.on_switch_toggled(DB, "pittsburgh:cathedral-of-learning", str(sw_pair[0]), {"place_id": PIT_PLACE, "game_day": 2})
		DB.mark_gate_opened("pittsburgh:cathedral-of-learning", str(sw_pair[1]))
		if not bool(swr.get("handled", false)) or int(swr.get("step_index", -1)) != sw_cl:
			return "Q5 key switch failed: %s" % str(sw_pair[0])
	var oa_cap := QuestEngineRef.on_interior_capstone(DB, "pittsburgh:cathedral-of-learning", 126, true, {"place_id": PIT_PLACE, "game_day": 2})
	if not bool(oa_cap.get("handled", false)) or int(oa_cap.get("step_index", -1)) != 5:
		return "Q5 lectern capstone did not advance"
	var oa_fin := QuestEngineRef.on_talk_npc(DB, "pit_cl_professor", {"place_id": PIT_PLACE, "game_day": 2})
	if not bool(oa_fin.get("completed", false)) or DB.get_inventory_qty(323, 4) < 1:
		return "Q5 Nationality Rooms completion / item 323 failed"
	if not bool((oa_fin.get("finish_result", {}) as Dictionary).get("finale_opened", false)):
		return "Q5 5th non-finale hood did not open South Side Flats finale"
	if not _lines_contain(oa_fin.get("lines", []), "Five neighbourhoods stand firm — South Side Flats is open."):
		return "Q5 missing Pittsburgh finale_open_line"
	if QuestEngineRef.get_camp_stage(DB, PIT_PLACE) != 2:
		return "camp stage did not advance to 2 after 5 finished hoods"
	var dyn_s2 := QuestEngineRef.get_dynamic_npcs_for_interior(DB, "pittsburgh:camp-east-cottage", "1F", {"place_id": PIT_PLACE})
	if dyn_s2.size() != 1 or str((dyn_s2[0] as Dictionary).get("id", "")) != "pit_camp_stage2_singer":
		return "stage 2 NPC Hyacinth missing from camp-east-cottage"
	var ov_s2 := QuestEngineRef.get_outdoor_npc_override_lines(DB, "pit_camp_gate_guard", PIT_PLACE)
	if not _lines_contain(ov_s2, "South Side Flats is open"):
		return "stage 2 gate guard override mismatch"

	# 6. Schenley Park — The Glasshouse (west stove first resets -> east, west -> Keeper Ottavia trainer_pic=20)
	var sp_st := QuestEngineRef.on_talk_npc(DB, "pit_sk_gardener", {"place_id": PIT_PLACE, "game_day": 2})
	if not bool(sp_st.get("started", false)):
		return "Q6 The Glasshouse did not start"
	var sp_wrong := QuestEngineRef.on_interact_sign(DB, "hood:pittsburgh:schenley-park", Vector2i(55, 50), {"place_id": PIT_PLACE, "game_day": 2})
	if not bool(sp_wrong.get("reset", false)):
		return "Q6 west stove first did not reset"
	for st_pt in [Vector2i(72, 50), Vector2i(55, 50)]:
		QuestEngineRef.on_interact_sign(DB, "hood:pittsburgh:schenley-park", st_pt, {"place_id": PIT_PLACE, "game_day": 2})
	var sp_pr := QuestEngineRef.on_talk_npc(DB, "pit_sk_keeper", {"place_id": PIT_PLACE, "game_day": 2})
	if not (sp_pr.get("prompt_battle") is Dictionary):
		return "Q6 Keeper Ottavia did not prompt battle"
	var sp_bat := _win_trainer_prompt(sp_pr["prompt_battle"] as Dictionary, 20, 207222)
	if not bool(sp_bat.get("ok", false)) or int(sp_bat.get("exp_lv", 0)) < 41:
		return "Q6 Ottavia battle failed: %s" % str(sp_bat)
	var sp_fin := QuestEngineRef.on_trainer_battle_won(DB, str(sp_bat["battle_id"]), {"place_id": PIT_PLACE, "game_day": 2})
	if not bool(sp_fin.get("completed", false)) or DB.get_inventory_qty(2, 3) < 2 or DB.get_inventory_qty(132, 5) < 3:
		return "Q6 The Glasshouse completion / items failed"

	# 7. Carrie Furnace — The Cold Furnace (damper -> keystone 132 -> Watchman Konrad)
	var cf_st := QuestEngineRef.on_talk_npc(DB, "pit_cf_watchman", {"place_id": PIT_PLACE, "game_day": 2})
	if not bool(cf_st.get("started", false)):
		return "Q7 The Cold Furnace did not start"
	var cf_sw := QuestEngineRef.on_switch_toggled(DB, "pittsburgh:carrie-stoves", "sw_stove_damper", {"place_id": PIT_PLACE, "game_day": 2})
	DB.mark_gate_opened("pittsburgh:carrie-stoves", "gate_stove_keystone")
	if not bool(cf_sw.get("handled", false)) or int(cf_sw.get("step_index", -1)) != 1:
		return "Q7 stoves damper switch did not advance"
	var cf_cap := QuestEngineRef.on_interior_capstone(DB, "pittsburgh:carrie-stoves", 132, true, {"place_id": PIT_PLACE, "game_day": 2})
	if not bool(cf_cap.get("handled", false)) or int(cf_cap.get("step_index", -1)) != 2:
		return "Q7 stoves keystone capstone did not advance"
	var cf_fin := QuestEngineRef.on_talk_npc(DB, "pit_cf_watchman", {"place_id": PIT_PLACE, "game_day": 2})
	if not bool(cf_fin.get("completed", false)):
		return "Q7 The Cold Furnace completion failed"

	# 8. South Side Flats — The Last Shift (live InteriorView on hot-metal-bridge -> 3 switches -> ledger 126 -> Piotr -> spread!)
	_open_hoods(["hood:pittsburgh:south-side-flats"])
	if str(QuestEngineRef.get_quest_status(DB, "pit_main_south_side_flats").get("status", "")) != "available":
		return "Q8 The Last Shift not available at 7/7"
	var iv := InteriorViewScript.new()
	add_child(iv)
	iv.load_interior("pittsburgh:hot-metal-bridge", 0, "", true)
	iv.enable_walking(Vector2i(13, 22), "N", {"place_id": PIT_PLACE, "return_area_id": "hood:pittsburgh:south-side-flats"}, null, DB)
	iv.get_player_walker().live_input_enabled = false
	iv.trigger_interact_for_walker()
	if iv.get_dialogue_box() != null and iv.get_dialogue_box().is_open():
		iv.get_dialogue_box().close()
	for sw_step in [Vector2i(6, 22), Vector2i(17, 16), Vector2i(17, 10)]:
		iv.get_player_walker().place_at(sw_step, "N", false)
		iv.trigger_interact_for_walker()
		if iv.get_dialogue_box() != null and iv.get_dialogue_box().is_open():
			iv.get_dialogue_box().close()
	iv.get_player_walker().place_at(Vector2i(10, 5), "N", false)
	iv.trigger_interact_for_walker()
	var ledger_lines: Array = iv.get_dialogue_box().get_all_lines() if iv.get_dialogue_box() != null else []
	if iv.get_dialogue_box() != null and iv.get_dialogue_box().is_open():
		iv.get_dialogue_box().close()
	if not _lines_contain(ledger_lines, "River line trips under the Point"):
		remove_child(iv); iv.free()
		return "Q8 Hot Metal Bridge ledger capstone missing Ezio entry: %s" % str(ledger_lines)
	iv.get_player_walker().place_at(Vector2i(13, 22), "N", false)
	iv.trigger_interact_for_walker()
	var fin_lines: Array = iv.get_dialogue_box().get_all_lines() if iv.get_dialogue_box() != null else []
	if iv.get_dialogue_box() != null and iv.get_dialogue_box().is_open():
		iv.get_dialogue_box().close()
	remove_child(iv)
	iv.free()

	if not _lines_contain(fin_lines, "Pittsburgh stands whole. Word will spread back at camp."):
		return "Q8 completion missing Pittsburgh complete_line: %s" % str(fin_lines)
	if not DB.has_key_item_flag("pit_complete_ribbon"):
		return "Q8 ribbon flag mismatch (expected pit_complete_ribbon)"
	if DB.get_inventory_qty(29, 2) < 1 or DB.get_inventory_qty(50, 2) < 1:
		return "Q8 finale reward items missing"

	var snap := JournalServiceRef.get_full_snapshot(DB, PIT_PLACE)
	var cp: Dictionary = snap.get("city_progress", {}) as Dictionary
	if not bool(cp.get("city_complete", false)) or int(cp.get("camp_stage", 0)) != 3:
		return "Q8 city_complete / camp_stage=3 failed"
	if (snap["quests"]["completed"] as Array).size() != 8:
		return "JournalService expected 8 completed Pittsburgh quests, got %d" % (snap["quests"]["completed"] as Array).size()
	var dyn_s3 := QuestEngineRef.get_dynamic_npcs_for_interior(DB, "pittsburgh:camp-west-cottage", "1F", {"place_id": PIT_PLACE})
	if dyn_s3.size() != 1 or str((dyn_s3[0] as Dictionary).get("id", "")) != "pit_camp_stage3_elder":
		return "stage 3 NPC Ewald missing from camp-west-cottage"
	var ov_s3 := QuestEngineRef.get_outdoor_npc_override_lines(DB, "pit_ns_dorota", PIT_PLACE)
	if not _lines_contain(ov_s3, "Every bridge I knocked on"):
		return "stage 3 Dorota override mismatch"

	var distort_by_id: Dictionary = {}
	for row_v in DB.get_all_distort_entries():
		if row_v is Dictionary:
			distort_by_id[str((row_v as Dictionary).get("place_id", ""))] = row_v
	for exp_nb in EXPECTED_SPREAD_NEIGHBOURS:
		if not distort_by_id.has(exp_nb):
			return "Pittsburgh completion spread missed neighbour: %s" % exp_nb
	return ""


func _check_bicycle_and_lore_and_haunts() -> String:
	_reset_db()
	if str(QuestEngineRef.get_quest_status(DB, "pit_key_bicycle").get("status", "")) != "locked":
		return "pit_key_bicycle should be locked without field_kit"
	DB.set_key_item_flag("field_kit", 1, 1)
	if str(QuestEngineRef.get_quest_status(DB, "pit_key_bicycle").get("status", "")) != "available":
		return "pit_key_bicycle should be available once field_kit is held"
	if not DoorwaySearchServiceRef.is_bicycle_search_site(PIT_BIKE_SITE_KEY):
		return "DoorwaySearchService did not register Pittsburgh bike shop site key"
	var b_st := QuestEngineRef.on_talk_npc(DB, "pit_camp_machinist", {"place_id": PIT_PLACE, "game_day": 1})
	if not bool(b_st.get("started", false)):
		return "Ferdinand did not start pit_key_bicycle"
	var b_srch := QuestEngineRef.on_doorway_searched(DB, PIT_BIKE_SITE_KEY, {"place_id": PIT_PLACE, "game_day": 1})
	if not bool(b_srch.get("handled", false)) or int(b_srch.get("step_index", -1)) != 1:
		return "Strip District bike shop search did not advance pit_key_bicycle"
	var b_fin := QuestEngineRef.on_talk_npc(DB, "pit_camp_machinist", {"place_id": PIT_PLACE, "game_day": 1})
	if not bool(b_fin.get("completed", false)) or DB.get_inventory_qty(427, 8) != 1:
		return "pit_key_bicycle completion / item 427 grant failed"

	_reset_db()
	DB.set_key_item_flag("field_kit", 1, 1)
	DB.add_inventory_item(8, 427, 1)
	if str(QuestEngineRef.get_quest_status(DB, "pit_key_bicycle").get("status", "")) != "locked":
		return "pit_key_bicycle must stay locked when item 427 is already held"
	var b_blk := QuestEngineRef.on_talk_npc(DB, "pit_camp_machinist", {"place_id": PIT_PLACE, "game_day": 1})
	if bool(b_blk.get("started", false)):
		return "Ferdinand offered pit_key_bicycle while item 427 already held"

	var logs := JournalServiceRef.get_calder_logs(DB, PIT_PLACE)
	if (logs.get("entries", []) as Array).size() != 0:
		return "Pittsburgh must have 0 Calder logs"
	var pcs0 := JournalServiceRef.get_postcards(DB, PIT_PLACE)
	if str(pcs0.get("completion_label", "")) != "0/3 Pittsburgh Postcards":
		return "initial postcard label mismatch: %s" % str(pcs0.get("completion_label", ""))
	for pc_pt in [
		["hood:pittsburgh:mount-washington", Vector2i(79, 44)],
		["hood:pittsburgh:strip-district", Vector2i(69, 48)],
		["hood:pittsburgh:the-point", Vector2i(68, 60)],
	]:
		var pr := QuestEngineRef.try_interact_postcard(DB, str(pc_pt[0]), pc_pt[1] as Vector2i, {"place_id": PIT_PLACE, "game_day": 1})
		if not bool(pr.get("handled", false)) or not bool(pr.get("newly_found", false)) or (pr.get("lines", []) as Array).is_empty():
			return "postcard interact failed at %s" % str(pc_pt)
	var pcs3 := JournalServiceRef.get_postcards(DB, PIT_PLACE)
	if not bool(pcs3.get("completed_all", false)) or str(pcs3.get("completion_label", "")) != "3/3 Pittsburgh Postcards":
		return "final postcard label mismatch: %s" % str(pcs3)
	var ldoors := DoorwaySearchServiceRef.load_landmark_door_lines(PIT_PLACE)
	if ldoors.size() != 7:
		return "expected 7 Pittsburgh landmark_doors.json entries, got %d" % ldoors.size()
	for dk in EXPECTED_LANDMARK_DOORS:
		if str(ldoors.get(dk, "")).strip_edges().is_empty():
			return "missing landmark door line for %s" % dk
	# F184 regression + falsifier: promoted pit_carnegie_museum (stamp 161) and pending_id fallback both resolve cleanly
	var expected_cm_line := str(ldoors.get("pit_carnegie_museum", ""))
	if DoorwaySearchServiceRef.landmark_door_line(0, PIT_PLACE, "pit_carnegie_museum") != expected_cm_line:
		return "F184: pending_id fallback failed in landmark_door_line"
	var oak_area := NeighbourhoodsRef.area("hood:pittsburgh:oakland")
	var oak_map := CaricatureMapRef.load_map(CaricatureMapRef.resolve_map_path(str(oak_area.get("map", ""))))
	var oak_comp := CaricatureMapRef.compile(oak_area, oak_map, MapConstantsRef.MAP_SEED)
	if not bool(oak_comp.get("ok", false)):
		return "F184: failed to compile oakland map: %s" % str(oak_comp.get("errors", []))
	var enum_oak := DoorwaySearchServiceRef.enumerate_locked_sites({"hood:pittsburgh:oakland": oak_comp})
	var oak_lms: Array = enum_oak.get("landmarks", [])
	if oak_lms.size() != 1 or str((oak_lms[0] as Dictionary).get("stamp_name", "")) != "pit_carnegie_museum":
		return "F184: enumerate_locked_sites missed pit_carnegie_museum: %s" % str(oak_lms)
	var cm_door_pos := Vector2i(int((oak_lms[0] as Dictionary).get("x", -1)), int((oak_lms[0] as Dictionary).get("y", -1)))
	var cm_res := DoorwaySearchServiceRef.interact_locked_door(DB, "hood:pittsburgh:oakland", oak_comp, cm_door_pos, 1)
	if str(cm_res.get("kind", "")) != "landmark" or (cm_res.get("lines", []) as Array).is_empty() or str((cm_res.get("lines", []) as Array)[0]) != expected_cm_line:
		return "F184: interact_locked_door failed on pit_carnegie_museum: %s" % str(cm_res)
	# Pending-door regression + falsifier: stamp_id=0 with pending_id resolves; removing pending_id drops back to locked_other
	var oak_pend := oak_comp.duplicate(true)
	var pend_doors: Array = []
	for dv in (oak_pend.get("doors", []) as Array):
		var dd: Dictionary = (dv as Dictionary).duplicate(true)
		if int(dd.get("x", -1)) == cm_door_pos.x and int(dd.get("y", -1)) == cm_door_pos.y:
			dd["stamp_id"] = 0
			dd["pending_id"] = "pit_carnegie_museum"
		pend_doors.append(dd)
	oak_pend["doors"] = pend_doors
	var enum_pend := DoorwaySearchServiceRef.enumerate_locked_sites({"hood:pittsburgh:oakland": oak_pend})
	var pend_lms: Array = enum_pend.get("landmarks", [])
	if pend_lms.size() != 1 or str((pend_lms[0] as Dictionary).get("stamp_name", "")) != "pit_carnegie_museum":
		return "F184: enumerate_locked_sites missed pending pit_carnegie_museum: %s" % str(pend_lms)
	var cm_pend_res := DoorwaySearchServiceRef.interact_locked_door(DB, "hood:pittsburgh:oakland", oak_pend, cm_door_pos, 1)
	if str(cm_pend_res.get("kind", "")) != "landmark" or (cm_pend_res.get("lines", []) as Array).is_empty() or str((cm_pend_res.get("lines", []) as Array)[0]) != expected_cm_line:
		return "F184: interact_locked_door failed on pending pit_carnegie_museum: %s" % str(cm_pend_res)
	var oak_no_pend := oak_pend.duplicate(true)
	var patched_doors: Array = []
	for dv in (oak_no_pend.get("doors", []) as Array):
		var dd: Dictionary = (dv as Dictionary).duplicate(true)
		if int(dd.get("x", -1)) == cm_door_pos.x and int(dd.get("y", -1)) == cm_door_pos.y:
			dd.erase("pending_id")
		patched_doors.append(dd)
	oak_no_pend["doors"] = patched_doors
	if not (DoorwaySearchServiceRef.enumerate_locked_sites({"hood:pittsburgh:oakland": oak_no_pend}).get("landmarks", []) as Array).is_empty():
		return "F184 falsifier: enumerate_locked_sites should ignore stamp_id=0 door without pending_id"
	var cm_fal := DoorwaySearchServiceRef.interact_locked_door(DB, "hood:pittsburgh:oakland", oak_no_pend, cm_door_pos, 1)
	if str(cm_fal.get("kind", "")) != "locked_other":
		return "F184 falsifier: expected locked_other when pending_id removed, got %s" % str(cm_fal)

	for pair in [["pittsburgh:oakland-hospital", "gate_ward_keystone"], ["pittsburgh:carrie-stoves", "gate_stove_keystone"]]:
		var iid := str(pair[0])
		var gid := str(pair[1])
		DB.mark_gate_opened(iid, gid)
		var res := InteriorClearServiceRef.on_capstone_inspected(DB, iid, "1F", 132, 1, {gid: true})
		if not bool(res.get("newly_cleared", false)) or not DB.is_interior_cleared(iid):
			return "haunted interior %s not clearable without quest" % iid
	return ""


func _run_batch(seed_val: int) -> Dictionary:
	_reset_db()
	_open_hoods([
		"hood:pittsburgh:the-point",
		"hood:pittsburgh:north-shore",
		"hood:pittsburgh:strip-district",
		"hood:pittsburgh:schenley-park",
	])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var h := 2166136261
	var bands := ["dawn", "day", "dusk", "night"]
	var plates := [
		Vector2i(45, 94), Vector2i(53, 94), Vector2i(61, 94),
		Vector2i(69, 94), Vector2i(77, 94), Vector2i(85, 94),
	]
	var stoves := [Vector2i(72, 50), Vector2i(55, 50)]
	for t in range(BATCH_TRIALS):
		var op := rng.randi_range(0, 3)
		var tag := 0
		match op:
			0:
				var bi := rng.randi_range(0, 3)
				DB.upsert_quest_state("pit_main_strip_district", "available", 0, "{}", 0, 0)
				var r := QuestEngineRef.on_talk_npc(DB, "pit_sd_auctioneer", {"place_id": PIT_PLACE, "game_day": 1, "time_band": bands[bi]})
				if bool(r.get("started", false)) != (bi < 2):
					return {"ok": false, "err": "t=%d strip district time band %s" % [t, bands[bi]]}
				tag = bi
			1:
				DB.upsert_quest_state("pit_main_north_shore", "active", 0, "{}", 1, 0)
				var pi := rng.randi_range(0, 5)
				var r := QuestEngineRef.on_interact_sign(DB, "hood:pittsburgh:north-shore", plates[pi], {"place_id": PIT_PLACE, "game_day": 1})
				if bool(r.get("reset", false)) != (pi != 0):
					return {"ok": false, "err": "t=%d plate order pi=%d" % [t, pi]}
				tag = 10 + pi
			2:
				DB.upsert_quest_state("pit_main_schenley_park", "active", 0, "{}", 1, 0)
				var si := rng.randi_range(0, 1)
				var r := QuestEngineRef.on_interact_sign(DB, "hood:pittsburgh:schenley-park", stoves[si], {"place_id": PIT_PLACE, "game_day": 1})
				if bool(r.get("reset", false)) != (si != 0):
					return {"ok": false, "err": "t=%d stove order si=%d" % [t, si]}
				tag = 20 + si
			3:
				var has_w := (rng.randi_range(0, 1) == 1)
				_seed_party([40], has_w)
				var chk := QuestEngineRef._check_party_condition(DB, {
					"min_count": 1, "required_type": "water",
				}, {"species_lookup": Callable(self, "_fake_species")})
				if bool(chk.get("ok", false)) != has_w:
					return {"ok": false, "err": "t=%d water party check has_w=%s" % [t, str(has_w)]}
				tag = 30 + (1 if has_w else 0)
		h = int(((h ^ (op * 37 + tag + t)) * 16777619) & 0x7FFFFFFF)
	return {"ok": true, "hash": h, "trials": BATCH_TRIALS}


func run_test() -> bool:
	for fn in [
		Callable(self, "_check_all_8_main_quests_camp_growth_and_spread"),
		Callable(self, "_check_bicycle_and_lore_and_haunts"),
	]:
		var err: String = str(fn.call())
		if not err.is_empty():
			push_error("FAIL [pittsburgh_quests_flow_test]: " + err)
			_cleanup_test_db()
			return false
	var b1 := _run_batch(BATCH_SEED)
	var b2 := _run_batch(BATCH_SEED)
	_cleanup_test_db()
	if not bool(b1.get("ok", false)) or not bool(b2.get("ok", false)) or int(b1.get("hash", -1)) != int(b2.get("hash", -2)):
		push_error("FAIL [pittsburgh_quests_flow_test]: batch failed %s / %s" % [str(b1), str(b2)])
		return false
	print("PIT_QUESTS_FLOW_BATCH seed=%d trials=%d hash=%d" % [BATCH_SEED, BATCH_TRIALS, int(b1["hash"])])
	return true
