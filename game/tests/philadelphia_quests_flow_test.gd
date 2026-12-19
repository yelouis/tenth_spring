extends Node

## game/tests/philadelphia_quests_flow_test.gd — Item 185 (M247)
## Verifies all 8 Philadelphia main quests end-to-end, camp growth stages 1–3,
## finale unlock & city completion spread (Item 180), The Bicycle (Item 188 lacks_item),
## postcards/landmark doors/absence of calder_logs, haunted standalone clears,
## and a deterministic 1,000-trial batch.

const QuestEngineRef := preload("res://quests/quest_engine.gd")
const JournalServiceRef := preload("res://quests/journal_service.gd")
const FollowerControllerRef := preload("res://quests/follower_controller.gd")
const TrainerBattleServiceRef := preload("res://quests/trainer_battle_service.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const InteriorClearServiceRef := preload("res://explore/interior_clear_service.gd")
const DoorwaySearchServiceRef := preload("res://explore/doorway_search_service.gd")
const BattleEngineRef := preload("res://battle/battle_engine.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const LevelRuleRef := preload("res://encounters/level_rule.gd")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")

const TEST_DB_PATH := "user://test/philadelphia_quests_flow_test.db"
const TEST_DB_TMP := "user://test/philadelphia_quests_flow_test.db.tmp"
const TEST_NH_PATH := "user://test/philadelphia_quests_flow_nh.json"
const BATCH_SEED := 202618501
const BATCH_TRIALS := 1000
const PHL_PLACE := "city:philadelphia"
const PHL_BIKE_SITE_KEY := "hood:philadelphia:fairmount:54,22"

const ALL_MAIN_QUEST_IDS: Array[String] = [
	"phl_main_market_east",
	"phl_main_logan_square",
	"phl_main_south_street",
	"phl_main_fairmount",
	"phl_main_university_city",
	"phl_main_south_philadelphia",
	"phl_main_wissahickon",
	"phl_main_old_city",
]

const EXPECTED_SPREAD_NEIGHBOURS: Array[String] = [
	"city:new-york",
	"site:cherry-springs",
	"site:thomas-edison",
	"site:wright-brothers",
]

const EXPECTED_LANDMARK_DOORS: Array[String] = [
	"phl_city_hall",
	"phl_magic_gardens",
	"phl_boathouse_row",
	"phl_30th_street_station",
	"phl_college_hall",
	"phl_valley_green_inn",
	"phl_liberty_bell_center",
]


static func _fake_species(dex: int) -> Dictionary:
	return {
		"dex": dex,
		"types": ["fighting"] if dex in [296, 619, 532] else ["normal"],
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


# Temporary ready=true test roster for Rowhouse Letters until Item 208 turns city:pittsburgh live (Item 216, §0.3 / §12:1329).
func _enable_pit_ready_for_test() -> void:
	NeighbourhoodsRef.set_config_path_for_tests("")
	if NeighbourhoodsRef.is_ready("city:pittsburgh"):
		return
	var doc := JSON.parse_string(FileAccess.get_file_as_string("res://config/neighbourhoods.json")) as Dictionary
	var cities: Array = doc.get("cities", []) as Array
	for i in range(cities.size()):
		if cities[i] is Dictionary and str((cities[i] as Dictionary).get("place_id", "")) == "city:pittsburgh":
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
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	DB.insert_distort_entry("city:washington-dc", 100, "starter")
	DB.insert_distort_entry(PHL_PLACE, 110, "spread")
	NeighbourhoodProgressRef.ensure_camp(DB, PHL_PLACE)
	QuestEngineRef.set_quests_dir_override("")
	QuestEngineRef.set_lore_dir_override("")
	QuestEngineRef.clear_cache()
	DoorwaySearchServiceRef.clear_cache()


func _seed_party(levels: Array[int], areas: Array[String] = []) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 185201
	var uids: Array[String] = []
	var out: Array = []
	for i in range(levels.size()):
		var dex := 396 if i == 0 else (447 if i == 1 else 506)
		var area_tag := areas[i] if i < areas.size() else "hood:philadelphia:market-east"
		var m := PokemonRef.generate_wild(dex, levels[i], rng, {
			"uid": "phl_qflow_p_%d" % i,
			"species_data": _fake_species(dex),
			"caught_area_id": area_tag,
		})
		m.moves = [{"move_id": 89, "pp": 35, "pp_max": 35}]
		DB.save_pokemon_instance(m)
		uids.append(m.uid)
		out.append(m)
	DB.set_party_slots(uids)
	return out


func _open_hoods(ids: Array[String]) -> void:
	for aid in ids:
		DB.upsert_neighbourhood_state(aid, PHL_PLACE, 2, "pick", 1)


func _lines_contain(lines_v: Variant, needle: String) -> bool:
	if not (lines_v is Array):
		return false
	for lv in (lines_v as Array):
		if str(lv).contains(needle):
			return true
	return false


func _win_trainer_prompt(pb: Dictionary, seed_val: int) -> Dictionary:
	var spec: Dictionary = pb.get("spec", {}) as Dictionary
	if int(spec.get("party_limit", -1)) != 0:
		return {"ok": false, "err": "expected party_limit=0"}
	if int(spec.get("trainer_pic", -1)) != 11:
		return {"ok": false, "err": "expected trainer_pic=11, got %s" % str(spec.get("trainer_pic", -1))}
	var team_spec: Array = spec.get("team", []) as Array
	if team_spec.size() != 3:
		return {"ok": false, "err": "expected 3 team entries, got %d" % team_spec.size()}
	for tv in team_spec:
		if tv is Dictionary and (tv as Dictionary).has("level"):
			return {"ok": false, "err": "Rinaldo team must omit level field so LevelRule applies"}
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
		"zone": "waterfront",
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
	if not NeighbourhoodsRef.is_ready(PHL_PLACE):
		return "city:philadelphia must be ready=true from Item 186 onward"
	var phl_defs := QuestEngineRef.list_quest_defs(PHL_PLACE)
	if phl_defs.size() != 11:
		return "expected 11 Philadelphia quests (8 main + The Bicycle + 2 side), got %d" % phl_defs.size()
	for qid in ALL_MAIN_QUEST_IDS:
		if QuestEngineRef.get_quest_def(qid).is_empty():
			return "missing quest def: %s" % qid

	_seed_party([45, 45, 45], ["hood:philadelphia:market-east", "hood:philadelphia:logan-square", "hood:philadelphia:fairmount"])
	_open_hoods([
		"hood:philadelphia:market-east",
		"hood:philadelphia:logan-square",
		"hood:philadelphia:south-street",
		"hood:philadelphia:fairmount",
		"hood:philadelphia:university-city",
		"hood:philadelphia:south-philadelphia",
		"hood:philadelphia:wissahickon",
	])
	if str(QuestEngineRef.get_quest_status(DB, "phl_main_old_city").get("status", "")) != "locked":
		return "Old City finale quest not locked before 5/7 finished"
	if QuestEngineRef.get_camp_stage(DB, PHL_PLACE) != 0:
		return "camp stage expected 0 before any finishes"

	# 1. Market East — Market Day (5 talk steps through Reading Terminal, tea room, Market East)
	var me_st := QuestEngineRef.on_talk_npc(DB, "phl_rt_cook", {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(me_st.get("started", false)):
		return "Q1 Market Day did not start"
	for nid in ["phl_rt_egg_stall", "phl_rt_coffee_stall", "phl_me_tea_keeper", "phl_me_salt_seller"]:
		var r := QuestEngineRef.on_talk_npc(DB, nid, {"place_id": PHL_PLACE, "game_day": 1})
		if not bool(r.get("handled", false)) or bool(r.get("completed", false)):
			return "Q1 trade step failed at %s" % nid
	var me_fin := QuestEngineRef.on_talk_npc(DB, "phl_rt_cook", {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(me_fin.get("completed", false)) or int(DB.get_neighbourhood_state("hood:philadelphia:market-east").get("state", 0)) != 3:
		return "Q1 Market Day did not complete"
	if DB.get_inventory_qty(132, 5) < 3 or DB.get_inventory_qty(17, 2) < 2:
		return "Q1 Market Day reward items missing"
	var me_after := QuestEngineRef.on_talk_npc(DB, "phl_rt_cook", {"place_id": PHL_PLACE, "game_day": 1})
	if not _lines_contain(me_after.get("lines", []), "stayed open on trades"):
		return "Q1 completed_lines missing reveal phrase"

	# 2. Logan Square — The Clockwork Halls (3 counterweight switches -> capstone 123 -> Whitfield -> phl_gear_1 + Camp Stage 1)
	var ls_st := QuestEngineRef.on_talk_npc(DB, "phl_fi_curator", {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(ls_st.get("started", false)):
		return "Q2 Clockwork Halls did not start"
	var sw_idx := 0
	for sw_pair in [["sw_weight_1", "gate_hall_2"], ["sw_weight_2", "gate_hall_3"], ["sw_weight_3", "gate_clock_case"]]:
		sw_idx += 1
		var swr := QuestEngineRef.on_switch_toggled(DB, "philadelphia:franklin-institute", str(sw_pair[0]), {"place_id": PHL_PLACE, "game_day": 1})
		DB.mark_gate_opened("philadelphia:franklin-institute", str(sw_pair[1]))
		if not bool(swr.get("handled", false)) or int(swr.get("step_index", -1)) != sw_idx:
			return "Q2 switch failed: %s (%s)" % [str(sw_pair[0]), str(swr)]
	var ls_cap := QuestEngineRef.on_interior_capstone(DB, "philadelphia:franklin-institute", 123, true, {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(ls_cap.get("handled", false)) or int(ls_cap.get("step_index", -1)) != 4:
		return "Q2 clock case capstone did not advance"
	var ls_fin := QuestEngineRef.on_talk_npc(DB, "phl_fi_curator", {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(ls_fin.get("completed", false)) or not DB.has_key_item_flag("phl_gear_1"):
		return "Q2 Clockwork Halls finish / phl_gear_1 flag failed"
	if QuestEngineRef.get_camp_stage(DB, PHL_PLACE) != 1:
		return "camp stage did not advance to 1 after 2 finished hoods"
	var dyn_s1 := QuestEngineRef.get_dynamic_npcs_for_interior(DB, "philadelphia:camp-trading-post", "1F", {"place_id": PHL_PLACE})
	if dyn_s1.size() != 1 or str((dyn_s1[0] as Dictionary).get("id", "")) != "phl_camp_stage1_walker":
		return "stage 1 NPC Faye missing from camp-trading-post"
	var faye1 := QuestEngineRef.on_talk_npc(DB, "phl_camp_stage1_walker", {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(faye1.get("claimed_cache", false)) or not DB.has_key_item_flag("phl_camp_stage_1_claimed"):
		return "stage 1 Faye cache claim / phl_camp_stage_1_claimed failed"
	var faye2 := QuestEngineRef.on_talk_npc(DB, "phl_camp_stage1_walker", {"place_id": PHL_PLACE, "game_day": 1})
	if bool(faye2.get("claimed_cache", true)) or not _lines_contain(faye2.get("lines", []), "remembers it's a city"):
		return "stage 1 Faye repeat after_lines mismatch"
	var ov_s1 := QuestEngineRef.get_outdoor_npc_override_lines(DB, "phl_camp_gate_guard", PHL_PLACE)
	if not _lines_contain(ov_s1, "Two neighbourhoods back on the board"):
		return "stage 1 gate guard override mismatch"

	# 3. South Street — Fading Walls (chalkboard -> 5 ordered murals with reset -> Benny Ruiz, NO battle -> item 343)
	var ss_st := QuestEngineRef.on_talk_npc(DB, "phl_ss_benny", {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(ss_st.get("started", false)):
		return "Q3 Fading Walls did not start"
	var ss_cb := QuestEngineRef.on_interact_sign(DB, "hood:philadelphia:south-street", Vector2i(72, 56), {"place_id": PHL_PLACE, "game_day": 1})
	if int(ss_cb.get("step_index", -1)) != 1:
		return "Q3 chalkboard did not advance"
	var ss_wrong := QuestEngineRef.on_interact_sign(DB, "hood:philadelphia:south-street", Vector2i(66, 63), {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(ss_wrong.get("reset", false)) or int(ss_wrong.get("seq_idx", -1)) != 0:
		return "Q3 wrong first mural did not reset"
	QuestEngineRef.on_interact_sign(DB, "hood:philadelphia:south-street", Vector2i(53, 62), {"place_id": PHL_PLACE, "game_day": 1})
	var ss_mid_w := QuestEngineRef.on_interact_sign(DB, "hood:philadelphia:south-street", Vector2i(84, 62), {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(ss_mid_w.get("reset", false)) or int(ss_mid_w.get("seq_idx", -1)) != 0:
		return "Q3 mid-sequence wrong mural did not reset"
	for mpt in [Vector2i(53, 62), Vector2i(66, 63), Vector2i(84, 62), Vector2i(54, 49), Vector2i(105, 62)]:
		QuestEngineRef.on_interact_sign(DB, "hood:philadelphia:south-street", mpt, {"place_id": PHL_PLACE, "game_day": 1})
	var ss_fin := QuestEngineRef.on_talk_npc(DB, "phl_ss_benny", {"place_id": PHL_PLACE, "game_day": 1})
	if ss_fin.has("prompt_battle"):
		return "Q3 Fading Walls must have no battle"
	if not bool(ss_fin.get("completed", false)) or DB.get_inventory_qty(343, 4) < 1:
		return "Q3 Fading Walls completion / item 343 failed"

	# 4. Fairmount — The Morning Steps (dawn/day gate -> Rinaldo trainer_pic=11 LevelRule -> item 347)
	var fm_dusk := QuestEngineRef.on_talk_npc(DB, "phl_fm_steps_keeper", {"place_id": PHL_PLACE, "game_day": 1, "time_band": "dusk"})
	if bool(fm_dusk.get("started", false)) or not _lines_contain(fm_dusk.get("lines", []), "evening fog"):
		return "Q4 Morning Steps started at dusk"
	var fm_st := QuestEngineRef.on_talk_npc(DB, "phl_fm_steps_keeper", {"place_id": PHL_PLACE, "game_day": 2, "time_band": "day"})
	if not bool(fm_st.get("started", false)) or not (fm_st.get("prompt_battle") is Dictionary):
		return "Q4 Keeper Rinaldo did not prompt battle during day"
	var fm_bat := _win_trainer_prompt(fm_st["prompt_battle"] as Dictionary, 185211)
	if not bool(fm_bat.get("ok", false)):
		return "Q4 battle failed: %s" % str(fm_bat.get("err", ""))
	if int(fm_bat.get("exp_lv", 0)) != 41:
		return "Q4 expected LevelRule Lv 41 for party 45 / 0 cities, got %d" % int(fm_bat.get("exp_lv", 0))
	var fm_fin := QuestEngineRef.on_trainer_battle_won(DB, str(fm_bat["battle_id"]), {"place_id": PHL_PLACE, "game_day": 2})
	if not bool(fm_fin.get("completed", false)) or DB.get_inventory_qty(347, 4) < 1:
		return "Q4 Morning Steps completion / item 347 failed"

	# 5. University City — Last Train West (escort Mortimer -> 3 lamps -> platform -> 5/7 Finale Open + Camp Stage 2!)
	var uc_st := QuestEngineRef.on_talk_npc(DB, "phl_uc_conductor", {"place_id": PHL_PLACE, "game_day": 2})
	if not bool(uc_st.get("started", false)) or not (uc_st.get("start_follower") is Dictionary):
		return "Q5 Last Train West did not start follower"
	var fspec: Dictionary = uc_st["start_follower"] as Dictionary
	var fc: RefCounted = FollowerControllerRef.new()
	fc.start_escort(fspec, Vector2i(48, 55), "E")
	var fstep: Dictionary = fc.call("on_player_step", Vector2i(49, 54), Vector2i(50, 54), "hood:philadelphia:university-city", "", "night") as Dictionary
	if bool(fstep.get("ended", true)):
		return "Q5 Mortimer escort should allow night band"
	var uc_w := QuestEngineRef.on_step_tile(DB, "hood:philadelphia:university-city", "", Vector2i(65, 54), {
		"place_id": PHL_PLACE, "game_day": 2, "has_follower": true, "follower_quest_id": "phl_main_university_city",
	})
	if not bool(uc_w.get("wrong_spot", false)) or not bool(uc_w.get("end_follower", false)):
		return "Q5 out-of-order lamp 2 did not fail/reset"
	var uc_re := QuestEngineRef.on_talk_npc(DB, "phl_uc_conductor", {"place_id": PHL_PLACE, "game_day": 2})
	if not (uc_re.get("start_follower") is Dictionary):
		return "Q5 Mortimer restart failed"
	for lpt in [Vector2i(58, 54), Vector2i(65, 54), Vector2i(72, 54)]:
		var lr := QuestEngineRef.on_step_tile(DB, "hood:philadelphia:university-city", "", lpt, {
			"place_id": PHL_PLACE, "game_day": 2, "has_follower": true, "follower_quest_id": "phl_main_university_city",
		})
		if not bool(lr.get("handled", false)) or bool(lr.get("wrong_spot", false)):
			return "Q5 lamp step failed at %s" % str(lpt)
	var uc_fin := QuestEngineRef.on_step_tile(DB, "hood:philadelphia:university-city", "", Vector2i(78, 53), {
		"place_id": PHL_PLACE, "game_day": 2, "has_follower": true, "follower_quest_id": "phl_main_university_city",
	})
	if not bool(uc_fin.get("completed", false)):
		return "Q5 Last Train West platform arrival did not complete"
	if not bool((uc_fin.get("finish_result", {}) as Dictionary).get("finale_opened", false)):
		return "Q5 5th non-finale hood did not open Old City finale"
	if not _lines_contain(uc_fin.get("lines", []), "Five neighbourhoods stand firm — Old City is open."):
		return "Q5 completion lines missing Philadelphia finale_open_line"
	if QuestEngineRef.get_camp_stage(DB, PHL_PLACE) != 2:
		return "camp stage did not advance to 2 after 5 finished hoods"
	var dyn_s2 := QuestEngineRef.get_dynamic_npcs_for_interior(DB, "philadelphia:camp-east-cottage", "1F", {"place_id": PHL_PLACE})
	if dyn_s2.size() != 1 or str((dyn_s2[0] as Dictionary).get("id", "")) != "phl_camp_stage2_singer":
		return "stage 2 NPC Leontyne missing from camp-east-cottage"
	var leo := QuestEngineRef.on_talk_npc(DB, "phl_camp_stage2_singer", {"place_id": PHL_PLACE, "game_day": 2})
	if not _lines_contain(leo.get("lines", []), "Germantown"):
		return "stage 2 Leontyne lines mismatch"
	var ov_s2 := QuestEngineRef.get_outdoor_npc_override_lines(DB, "phl_camp_gate_guard", PHL_PLACE)
	if not _lines_contain(ov_s2, "Old City is open"):
		return "stage 2 gate guard override mismatch"

	# 6. South Philadelphia — The Singing Fountain (3 ordered valves -> tell Giuseppina)
	var sp_st := QuestEngineRef.on_talk_npc(DB, "phl_sp_fountain_keeper", {"place_id": PHL_PLACE, "game_day": 2})
	if not bool(sp_st.get("started", false)):
		return "Q6 Singing Fountain did not start"
	var sp_w := QuestEngineRef.on_interact_sign(DB, "hood:philadelphia:south-philadelphia", Vector2i(83, 57), {"place_id": PHL_PLACE, "game_day": 2})
	if not bool(sp_w.get("reset", false)):
		return "Q6 wrong first valve did not reset"
	for vpt in [Vector2i(73, 60), Vector2i(83, 57), Vector2i(83, 65)]:
		QuestEngineRef.on_interact_sign(DB, "hood:philadelphia:south-philadelphia", vpt, {"place_id": PHL_PLACE, "game_day": 2})
	var sp_fin := QuestEngineRef.on_talk_npc(DB, "phl_sp_fountain_keeper", {"place_id": PHL_PLACE, "game_day": 2})
	if not bool(sp_fin.get("completed", false)) or DB.get_inventory_qty(30, 2) < 2:
		return "Q6 Singing Fountain completion / items failed"

	# 7. Wissahickon — Over the Creek (lantern -> party_check fail -> catch in wissahickon -> pass)
	var wh_st := QuestEngineRef.on_talk_npc(DB, "phl_wh_innkeeper", {"place_id": PHL_PLACE, "game_day": 2})
	if not bool(wh_st.get("started", false)):
		return "Q7 Over the Creek did not start"
	var wh_lt := QuestEngineRef.on_interact_sign(DB, "hood:philadelphia:wissahickon", Vector2i(71, 60), {"place_id": PHL_PLACE, "game_day": 2})
	if int(wh_lt.get("step_index", -1)) != 1:
		return "Q7 lantern sign did not advance"
	var wh_fail := QuestEngineRef.on_talk_npc(DB, "phl_wh_innkeeper", {"place_id": PHL_PLACE, "game_day": 2})
	if bool(wh_fail.get("completed", false)) or int((wh_fail.get("party_check", {}) as Dictionary).get("matched", -1)) != 0:
		return "Q7 passed without a Wissahickon catch"
	_seed_party([45, 45, 45], ["hood:philadelphia:wissahickon", "hood:philadelphia:market-east", "hood:philadelphia:fairmount"])
	var wh_fin := QuestEngineRef.on_talk_npc(DB, "phl_wh_innkeeper", {"place_id": PHL_PLACE, "game_day": 2})
	if not bool(wh_fin.get("completed", false)) or int(DB.get_neighbourhood_state("hood:philadelphia:wissahickon").get("state", 0)) != 3:
		return "Q7 Over the Creek completion failed"

	# 8. Old City — The Assembly Room (live InteriorView on Independence Hall -> 3 bells -> desk 126 -> Penrose -> city complete + spread!)
	_open_hoods(["hood:philadelphia:old-city"])
	if str(QuestEngineRef.get_quest_status(DB, "phl_main_old_city").get("status", "")) != "available":
		return "Q8 The Assembly Room not available at 7/7"
	var iv := InteriorViewScript.new()
	add_child(iv)
	iv.load_interior("philadelphia:independence-hall", 0, "", true)
	iv.enable_walking(Vector2i(8, 20), "N", {"place_id": PHL_PLACE, "return_area_id": "hood:philadelphia:old-city"}, null, DB)
	iv.get_player_walker().live_input_enabled = false
	iv.trigger_interact_for_walker()
	if iv.get_dialogue_box() != null and iv.get_dialogue_box().is_open():
		iv.get_dialogue_box().close()
	for sw_step in [
		[Vector2i(3, 20), "N"],
		[Vector2i(18, 15), "N"],
		[Vector2i(3, 10), "N"],
	]:
		iv.get_player_walker().place_at(sw_step[0] as Vector2i, str(sw_step[1]), false)
		iv.trigger_interact_for_walker()
		if iv.get_dialogue_box() != null and iv.get_dialogue_box().is_open():
			iv.get_dialogue_box().close()
	iv.get_player_walker().place_at(Vector2i(9, 3), "N", false)
	iv.trigger_interact_for_walker()
	var desk_lines: Array = iv.get_dialogue_box().get_all_lines() if iv.get_dialogue_box() != null else []
	if iv.get_dialogue_box() != null and iv.get_dialogue_box().is_open():
		iv.get_dialogue_box().close()
	if not _lines_contain(desk_lines, "It cannot drink a road that is being walked"):
		remove_child(iv); iv.free()
		return "Q8 Independence Hall desk capstone missing Dr. Calder notebook line: %s" % str(desk_lines)
	iv.get_player_walker().place_at(Vector2i(8, 20), "N", false)
	iv.trigger_interact_for_walker()
	var fin_lines: Array = iv.get_dialogue_box().get_all_lines() if iv.get_dialogue_box() != null else []
	if iv.get_dialogue_box() != null and iv.get_dialogue_box().is_open():
		iv.get_dialogue_box().close()
	remove_child(iv)
	iv.free()

	if not _lines_contain(fin_lines, "Philadelphia stands whole. Word will spread back at camp."):
		return "Q8 completion missing Philadelphia complete_line: %s" % str(fin_lines)
	if not DB.has_key_item_flag("phl_complete_ribbon") or DB.has_key_item_flag("dc_complete_ribbon"):
		return "Q8 ribbon flag mismatch (expected phl_complete_ribbon only)"
	if DB.get_inventory_qty(29, 2) < 1 or DB.get_inventory_qty(50, 2) < 1:
		return "Q8 finale reward items missing"

	var snap := JournalServiceRef.get_full_snapshot(DB, PHL_PLACE)
	var cp: Dictionary = snap.get("city_progress", {}) as Dictionary
	if not bool(cp.get("city_complete", false)) or int(cp.get("camp_stage", 0)) != 3:
		return "Q8 city_complete / camp_stage=3 failed"
	if (snap["quests"]["completed"] as Array).size() != 8:
		return "JournalService expected 8 completed Philadelphia quests, got %d" % (snap["quests"]["completed"] as Array).size()
	var dyn_s3 := QuestEngineRef.get_dynamic_npcs_for_interior(DB, "philadelphia:camp-west-cottage", "1F", {"place_id": PHL_PLACE})
	if dyn_s3.size() != 1 or str((dyn_s3[0] as Dictionary).get("id", "")) != "phl_camp_stage3_elder":
		return "stage 3 NPC Warrick missing from camp-west-cottage"
	var ov_s3 := QuestEngineRef.get_outdoor_npc_override_lines(DB, "phl_fm_rower", PHL_PLACE)
	if not _lines_contain(ov_s3, "Boathouse Row"):
		return "stage 3 Bram override mismatch"

	# Verify Item 180 spread added NY, Cherry Springs, Thomas Edison, Wright Brothers while keeping DC
	var distort_by_id: Dictionary = {}
	for row_v in DB.get_all_distort_entries():
		if row_v is Dictionary:
			distort_by_id[str((row_v as Dictionary).get("place_id", ""))] = row_v
	if not distort_by_id.has("city:washington-dc"):
		return "city:washington-dc missing from distort list after Philadelphia spread"
	for exp_nb in EXPECTED_SPREAD_NEIGHBOURS:
		if not distort_by_id.has(exp_nb):
			return "Philadelphia completion spread missed neighbour: %s" % exp_nb
	return ""


func _check_bicycle_and_lore_and_haunts() -> String:
	# 1. The Bicycle (requires field_kit + lacks_item 427)
	_reset_db()
	if str(QuestEngineRef.get_quest_status(DB, "phl_key_bicycle").get("status", "")) != "locked":
		return "phl_key_bicycle should be locked without field_kit"
	DB.set_key_item_flag("field_kit", 1, 1)
	if str(QuestEngineRef.get_quest_status(DB, "phl_key_bicycle").get("status", "")) != "available":
		return "phl_key_bicycle should be available once field_kit is held"
	if not DoorwaySearchServiceRef.is_bicycle_search_site(PHL_BIKE_SITE_KEY):
		return "DoorwaySearchService did not register Philadelphia bike shop site key"
	if DoorwaySearchServiceRef.DUPONT_BICYCLE_HARDWARE_SITE_KEY != "hood:washington-dc:dupont-circle:53,46":
		return "DC DUPONT_BICYCLE_HARDWARE_SITE_KEY unexpectedly changed"
	var b_st := QuestEngineRef.on_talk_npc(DB, "phl_camp_caretaker", {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(b_st.get("started", false)):
		return "Caretaker Joaquin did not start phl_key_bicycle"
	var b_srch := QuestEngineRef.on_doorway_searched(DB, PHL_BIKE_SITE_KEY, {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(b_srch.get("handled", false)) or int(b_srch.get("step_index", -1)) != 1:
		return "Fairmount bike shop search did not advance phl_key_bicycle"
	var b_fin := QuestEngineRef.on_talk_npc(DB, "phl_camp_caretaker", {"place_id": PHL_PLACE, "game_day": 1})
	if not bool(b_fin.get("completed", false)) or DB.get_inventory_qty(427, 8) != 1:
		return "phl_key_bicycle completion / item 427 grant failed"

	# 2. Already holding item 427 blocks phl_key_bicycle (Decision 141 / Item 188 lacks_item)
	_reset_db()
	DB.set_key_item_flag("field_kit", 1, 1)
	DB.add_inventory_item(8, 427, 1)
	if str(QuestEngineRef.get_quest_status(DB, "phl_key_bicycle").get("status", "")) != "locked":
		return "phl_key_bicycle must stay locked when item 427 is already held"
	var b_blk := QuestEngineRef.on_talk_npc(DB, "phl_camp_caretaker", {"place_id": PHL_PLACE, "game_day": 1})
	if bool(b_blk.get("started", false)):
		return "Caretaker Joaquin offered phl_key_bicycle while item 427 already held"

	# 3. Lore: 3 postcards, 0 Calder logs, 7 landmark doors
	var logs := JournalServiceRef.get_calder_logs(DB, PHL_PLACE)
	if (logs.get("entries", []) as Array).size() != 0:
		return "Philadelphia must have 0 Calder logs in round A"
	var pcs0 := JournalServiceRef.get_postcards(DB, PHL_PLACE)
	if str(pcs0.get("completion_label", "")) != "0/3 Philadelphia Postcards":
		return "initial postcard label mismatch: %s" % str(pcs0.get("completion_label", ""))
	for pc_pt in [
		["hood:philadelphia:market-east", Vector2i(66, 58)],
		["hood:philadelphia:fairmount", Vector2i(81, 53)],
		["hood:philadelphia:fairmount", Vector2i(48, 62)],
	]:
		var pr := QuestEngineRef.try_interact_postcard(DB, str(pc_pt[0]), pc_pt[1] as Vector2i, {"place_id": PHL_PLACE, "game_day": 1})
		if not bool(pr.get("handled", false)) or not bool(pr.get("newly_found", false)) or (pr.get("lines", []) as Array).is_empty():
			return "postcard interact failed at %s" % str(pc_pt)
	var pcs3 := JournalServiceRef.get_postcards(DB, PHL_PLACE)
	if not bool(pcs3.get("completed_all", false)) or str(pcs3.get("completion_label", "")) != "3/3 Philadelphia Postcards":
		return "final postcard label mismatch: %s" % str(pcs3)
	var ldoors := DoorwaySearchServiceRef.load_landmark_door_lines(PHL_PLACE)
	if ldoors.size() != 7:
		return "expected 7 Philadelphia landmark_doors.json entries, got %d" % ldoors.size()
	for dk in EXPECTED_LANDMARK_DOORS:
		if str(ldoors.get(dk, "")).strip_edges().is_empty():
			return "missing landmark door line for %s" % dk

	# 4. Haunted standalone clears (no quest required)
	for pair in [["philadelphia:university-city-hospital", "gate_ward_keystone"], ["philadelphia:wissahickon-mill", "gate_mill_keystone"]]:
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
		"hood:philadelphia:south-street",
		"hood:philadelphia:fairmount",
		"hood:philadelphia:university-city",
		"hood:philadelphia:south-philadelphia",
		"hood:philadelphia:wissahickon",
	])
	_seed_party([20, 20], ["hood:philadelphia:wissahickon", "hood:philadelphia:market-east"])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var h := 2166136261
	var bands := ["dawn", "day", "dusk", "night"]
	var murals := [Vector2i(53, 62), Vector2i(66, 63), Vector2i(84, 62), Vector2i(54, 49), Vector2i(105, 62)]
	var valves := [Vector2i(73, 60), Vector2i(83, 57), Vector2i(83, 65)]
	var lamps := [Vector2i(58, 54), Vector2i(65, 54), Vector2i(72, 54)]
	for t in range(BATCH_TRIALS):
		var op := rng.randi_range(0, 4)
		var tag := 0
		match op:
			0:
				var bi := rng.randi_range(0, 3)
				DB.upsert_quest_state("phl_main_fairmount", "available", 0, "{}", 0, 0)
				var r := QuestEngineRef.on_talk_npc(DB, "phl_fm_steps_keeper", {"place_id": PHL_PLACE, "game_day": 1, "time_band": bands[bi]})
				if bool(r.get("started", false)) != (bi < 2):
					return {"ok": false, "err": "t=%d fairmount time band %s" % [t, bands[bi]]}
				tag = bi
			1:
				DB.upsert_quest_state("phl_main_south_street", "active", 1, "{}", 1, 0)
				var mi := rng.randi_range(0, 4)
				var r := QuestEngineRef.on_interact_sign(DB, "hood:philadelphia:south-street", murals[mi], {"place_id": PHL_PLACE, "game_day": 1})
				if bool(r.get("reset", false)) != (mi != 0):
					return {"ok": false, "err": "t=%d mural order mi=%d" % [t, mi]}
				tag = 10 + mi
			2:
				DB.upsert_quest_state("phl_main_south_philadelphia", "active", 0, "{}", 1, 0)
				var vi := rng.randi_range(0, 2)
				var r := QuestEngineRef.on_interact_sign(DB, "hood:philadelphia:south-philadelphia", valves[vi], {"place_id": PHL_PLACE, "game_day": 1})
				if bool(r.get("reset", false)) != (vi != 0):
					return {"ok": false, "err": "t=%d valve order vi=%d" % [t, vi]}
				tag = 20 + vi
			3:
				DB.upsert_quest_state("phl_main_university_city", "active", 0, "{}", 1, 0)
				var li := rng.randi_range(0, 2)
				var r := QuestEngineRef.on_step_tile(DB, "hood:philadelphia:university-city", "", lamps[li], {
					"place_id": PHL_PLACE, "game_day": 1, "has_follower": true, "follower_quest_id": "phl_main_university_city",
				})
				if bool(r.get("wrong_spot", false)) != (li != 0):
					return {"ok": false, "err": "t=%d lamp order li=%d" % [t, li]}
				tag = 30 + li
			4:
				var mc := rng.randi_range(1, 2)
				var chk := QuestEngineRef._check_party_condition(DB, {
					"min_count": mc, "caught_area_id": "hood:philadelphia:wissahickon",
				}, {"species_lookup": Callable(self, "_fake_species")})
				if bool(chk.get("ok", false)) != (mc <= 1):
					return {"ok": false, "err": "t=%d wissahickon catch count mc=%d" % [t, mc]}
				tag = 40 + int(chk.get("matched", 0))
		h = int(((h ^ (op * 37 + tag + t)) * 16777619) & 0x7FFFFFFF)
	return {"ok": true, "hash": h, "trials": BATCH_TRIALS}




func _check_philadelphia_side_quests() -> String:
	# 1. The Strongman's Promise (Stavros in Museum of Art: Fighting party check -> item 46 x3)
	_reset_db()
	_open_hoods(["hood:philadelphia:fairmount"])
	var strong_ctx := {"place_id": PHL_PLACE, "game_day": 1, "species_lookup": Callable(self, "_fake_species")}
	var sp_st := QuestEngineRef.on_talk_npc(DB, "phl_ma_strongman", strong_ctx)
	if not bool(sp_st.get("started", false)):
		return "phl_side_strongmans_promise did not start from Stavros"
	# Non-fighting party fails check
	var rng := RandomNumberGenerator.new()
	rng.seed = 207301
	var weak := PokemonRef.generate_wild(506, 20, rng, {"uid": "phl_side_weak", "species_data": _fake_species(506)})
	DB.save_pokemon_instance(weak)
	DB.set_party_slots([weak.uid])
	var sp_fail := QuestEngineRef.on_talk_npc(DB, "phl_ma_strongman", strong_ctx)
	if bool(sp_fail.get("completed", false)) or int((sp_fail.get("party_check", {}) as Dictionary).get("matched", -1)) != 0:
		return "phl_side_strongmans_promise passed without Fighting-type"
	# Fighting-type party succeeds and grants item 46 x3 without setting any lift_gloves flag
	var strong := PokemonRef.generate_wild(296, 20, rng, {"uid": "phl_side_strong", "species_data": _fake_species(296)})
	DB.save_pokemon_instance(strong)
	DB.set_party_slots([strong.uid])
	var sp_fin := QuestEngineRef.on_talk_npc(DB, "phl_ma_strongman", strong_ctx)
	if not bool(sp_fin.get("completed", false)) or DB.get_inventory_qty(46, 2) < 3 or DB.has_key_item_flag("lift_gloves"):
		return "phl_side_strongmans_promise completion / item 46 x3 check failed"

	# 2. Rowhouse Letters (Bogdan -> Kazimierz in Pittsburgh -> Bogdan; cross-city order independent)
	for visit_pit_first in [false, true]:
		_reset_db()
		_enable_pit_ready_for_test()
		_open_hoods(["hood:philadelphia:south-philadelphia"])
		if visit_pit_first:
			DB.insert_distort_entry("city:pittsburgh", 105, "pick")
			NeighbourhoodProgressRef.ensure_camp(DB, "city:pittsburgh")
			DB.upsert_neighbourhood_state("hood:pittsburgh:strip-district", "city:pittsburgh", 2, "pick", 1)
		# Talking to Kazimierz BEFORE starting Rowhouse Letters must not touch the quest
		var pre_kaz := QuestEngineRef.on_talk_npc(DB, "pit_sd_bogdan_son", {"place_id": "city:pittsburgh", "game_day": 1})
		if bool(pre_kaz.get("handled", false)) or str(QuestEngineRef.get_quest_status(DB, "phl_side_rowhouse_letters").get("status", "")) != "available":
			NeighbourhoodsRef.set_config_path_for_tests("")
			return "Kazimierz modified Rowhouse Letters before quest started (pit_first=%s)" % str(visit_pit_first)
		var rl_st := QuestEngineRef.on_talk_npc(DB, "phl_sp_letter_writer", {"place_id": PHL_PLACE, "game_day": 1})
		if not bool(rl_st.get("started", false)):
			NeighbourhoodsRef.set_config_path_for_tests("")
			return "Rowhouse Letters did not start from Bogdan (pit_first=%s)" % str(visit_pit_first)
		if not visit_pit_first:
			DB.insert_distort_entry("city:pittsburgh", 120, "spread")
			NeighbourhoodProgressRef.ensure_camp(DB, "city:pittsburgh")
			DB.upsert_neighbourhood_state("hood:pittsburgh:strip-district", "city:pittsburgh", 2, "pick", 1)
		var rl_kaz := QuestEngineRef.on_talk_npc(DB, "pit_sd_bogdan_son", {"place_id": "city:pittsburgh", "game_day": 1})
		if not bool(rl_kaz.get("handled", false)) or int(rl_kaz.get("step_index", -1)) != 1:
			NeighbourhoodsRef.set_config_path_for_tests("")
			return "Kazimierz did not advance Rowhouse Letters (pit_first=%s)" % str(visit_pit_first)
		var rl_fin := QuestEngineRef.on_talk_npc(DB, "phl_sp_letter_writer", {"place_id": PHL_PLACE, "game_day": 1})
		if not bool(rl_fin.get("completed", false)) or DB.get_inventory_qty(26, 2) < 3 or DB.get_inventory_qty(28, 2) < 1:
			NeighbourhoodsRef.set_config_path_for_tests("")
			return "Rowhouse Letters completion / items failed (pit_first=%s)" % str(visit_pit_first)
	NeighbourhoodsRef.set_config_path_for_tests("")
	return ""


func run_test() -> bool:
	for fn in [
		Callable(self, "_check_all_8_main_quests_camp_growth_and_spread"),
		Callable(self, "_check_bicycle_and_lore_and_haunts"),
		Callable(self, "_check_philadelphia_side_quests"),
	]:
		var err: String = str(fn.call())
		if not err.is_empty():
			push_error("FAIL [philadelphia_quests_flow_test]: " + err)
			_cleanup_test_db()
			return false
	var b1 := _run_batch(BATCH_SEED)
	var b2 := _run_batch(BATCH_SEED)
	_cleanup_test_db()
	if not bool(b1.get("ok", false)) or not bool(b2.get("ok", false)) or int(b1.get("hash", -1)) != int(b2.get("hash", -2)):
		push_error("FAIL [philadelphia_quests_flow_test]: batch failed %s / %s" % [str(b1), str(b2)])
		return false
	print("PHL_QUESTS_FLOW_BATCH seed=%d trials=%d hash=%d" % [BATCH_SEED, BATCH_TRIALS, int(b1["hash"])])
	return true
