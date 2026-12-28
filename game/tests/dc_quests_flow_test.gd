extends Node

## game/tests/dc_quests_flow_test.gd — All 8 DC Main Quests Flow, Failure Paths,
## Haunted Standalone Check & 1,000-Trial Batch Test (Item 165b / M226 / P7-5 / F155)

const QuestEngineRef := preload("res://quests/quest_engine.gd")
const JournalServiceRef := preload("res://quests/journal_service.gd")
const FollowerControllerRef := preload("res://quests/follower_controller.gd")
const TrainerBattleServiceRef := preload("res://quests/trainer_battle_service.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const InteriorClearServiceRef := preload("res://explore/interior_clear_service.gd")
const BattleEngineRef := preload("res://battle/battle_engine.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const LevelRuleRef := preload("res://encounters/level_rule.gd")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const MapViewPacked := preload("res://world/map_view.tscn")
const CaricatureWalkerGridRef := preload("res://world/caricature/caricature_walker_grid.gd")
const WorldClockRef := preload("res://world/world_clock.gd")

const TEST_DB_PATH := "user://test/dc_quests_flow_test.db"
const TEST_DB_TMP := "user://test/dc_quests_flow_test.db.tmp"
const BATCH_SEED := 202616512
const BATCH_TRIALS := 1000
const ALL_MAIN_QUEST_IDS: Array[String] = [
	"dc_main_national_mall", "dc_main_tidal_basin", "dc_main_dupont_circle", "dc_main_capitol_hill",
	"dc_main_union_station", "dc_main_georgetown", "dc_main_woodley_park", "dc_main_lincoln_memorial",
]

static func _fake_species(dex: int) -> Dictionary:
	return {"dex": dex, "types": ["fighting"] if dex in [66, 307, 447] else (["steel"] if dex in [304, 624, 679] else ["normal"]), "base_stats": {"hp": 55, "atk": 65, "def": 55, "spa": 50, "spd": 55, "spe": 65}, "abilities": [1], "base_exp": 64, "growth_rate_id": 4, "ev_yield": {"atk": 1}, "gender_rate": 4}

static func _fake_move(mid: int) -> Dictionary:
	return {"id": mid, "power": 120 if mid == 89 else 40, "accuracy": 100, "pp": 35, "priority": 0, "type": "normal", "damage_class": "physical", "target": "normal", "flags": ["contact"]}

func _cleanup_test_db() -> void:
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_DB_TMP]:
		var abs_p := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p): DirAccess.remove_absolute(abs_p)

func _reset_db() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
	_cleanup_test_db()
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP); DB.assert_test_safe(); DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:washington-dc")
	var ov_dir := OS.get_environment("ITEM165_QUESTS_DIR_OVERRIDE").strip_edges()
	QuestEngineRef.set_quests_dir_override(ov_dir); QuestEngineRef.set_lore_dir_override(""); QuestEngineRef.clear_cache()

func _seed_party(levels: Array[int], areas: Array[String] = []) -> Array:
	var rng := RandomNumberGenerator.new(); rng.seed = 165201; var uids: Array[String] = []; var out: Array = []
	for i in range(levels.size()):
		var dex := 396 if i == 0 else (447 if i == 1 else (506 if i == 2 else 399))
		var m := PokemonRef.generate_wild(dex, levels[i], rng, {"uid": "qflow_p_%d" % i, "species_data": _fake_species(dex), "caught_area_id": areas[i] if i < areas.size() else "hood:washington-dc:national-mall", "guaranteed_31_ivs": 6, "evs": [4, 252, 0, 0, 0, 252], "nature": 3})
		m.moves = [{"move_id": 89, "pp": 35, "pp_max": 35}]; DB.save_pokemon_instance(m); uids.append(m.uid); out.append(m)
	DB.set_party_slots(uids); return out

func _open_hoods(ids: Array[String]) -> void:
	for aid in ids: DB.upsert_neighbourhood_state(aid, "city:washington-dc", 2, "pick", 1)

func _win_trainer_prompt(pb: Dictionary, area_id: String, seed_val: int, expect_limit: int) -> Dictionary:
	var spec: Dictionary = pb.get("spec", {}) as Dictionary
	var lim := int(spec.get("party_limit", 0))
	if lim != expect_limit: return {"ok": false, "err": "party_limit got=%d exp=%d" % [lim, expect_limit]}
	var exp_lv: int = LevelRuleRef.trainer_level_for_db(DB)
	var enemies: Array = TrainerBattleServiceRef.build_trainer_team(spec.get("team", []) as Array, exp_lv, seed_val, "", Callable(self, "_fake_species"), Callable(self, "_fake_move"))
	if enemies.is_empty(): return {"ok": false, "err": "empty enemy team"}
	for e_v in enemies:
		if int((e_v as Object).get("level")) != exp_lv: return {"ok": false, "err": "enemy level != LevelRule (%d vs %d)" % [int((e_v as Object).get("level")), exp_lv]}
	var eng := BattleEngineRef.new(null, "", Callable(self, "_fake_species"), Callable(self, "_fake_move"))
	var st: Dictionary = eng.start_trainer_battle_from_db(DB, enemies, {"seed": seed_val, "trainer_name": str(spec.get("npc_name", "")), "trainer_sprite": str(spec.get("sprite", "")), "party_limit": lim, "zone": "residential"})
	if not bool(st.get("ok", false)) or bool(eng.battle.get("can_flee")): return {"ok": false, "err": "trainer start/can_flee invalid"}
	if expect_limit > 0 and (eng.battle.get("sides")[0].get("pokemon") as Array).size() != expect_limit:
		return {"ok": false, "err": "side 0 count != party_limit %d" % expect_limit}
	if bool((eng.submit_player_choice("run") as Dictionary).get("ok", true)): return {"ok": false, "err": "run allowed in trainer battle"}
	var g := 0
	while not eng.is_ended() and g < 80:
		g += 1
		var ch_res: Dictionary = eng.submit_player_choice("move 1")
		if not bool(ch_res.get("ok", false)):
			for sw in range(2, 7):
				if bool((eng.submit_player_choice("switch %d" % sw) as Dictionary).get("ok", false)):
					break
	if not eng.is_ended() or int(eng.battle.get("winner")) != 0: return {"ok": false, "err": "trainer battle did not win"}
	eng.commit_outcome_to_db(DB, {})
	return {"ok": true, "battle_id": str(spec.get("battle_id", "")), "enemies": enemies}

func _check_all_8_main_quests_and_failures() -> String:
	_reset_db()
	for qid in ALL_MAIN_QUEST_IDS:
		if QuestEngineRef.get_quest_def(qid).is_empty(): return "missing quest def: %s" % qid
	_seed_party([45, 45, 45, 45], ["hood:washington-dc:woodley-park", "hood:washington-dc:woodley-park", "hood:washington-dc:national-mall", "hood:washington-dc:national-mall"])
	_open_hoods([
		"hood:washington-dc:national-mall", "hood:washington-dc:tidal-basin", "hood:washington-dc:dupont-circle",
		"hood:washington-dc:capitol-hill", "hood:washington-dc:union-station", "hood:washington-dc:georgetown",
		"hood:washington-dc:woodley-park",
	])
	if str(QuestEngineRef.get_quest_status(DB, "dc_main_lincoln_memorial").get("status", "")) != "locked":
		return "Lincoln Memorial quest not locked before 5/7 finished"

	# 1. National Mall — Above the Mall
	QuestEngineRef.on_talk_npc(DB, "npc_monument_keeper", {"game_day": 1})
	DB.mark_gate_opened("dc:washington-monument", "gate_monument_lift")
	QuestEngineRef.on_switch_toggled(DB, "dc:washington-monument", "sw_monument_lift", {"game_day": 1})
	QuestEngineRef.on_interior_capstone(DB, "dc:washington-monument", 119, true, {"game_day": 1})
	QuestEngineRef.on_talk_npc(DB, "npc_apex_scout", {"game_day": 1})
	if int(DB.get_neighbourhood_state("hood:washington-dc:national-mall").get("state", 0)) != 3 or DB.get_inventory_qty(78, 1) < 1:
		return "Q1 Above the Mall failed"

	# 2. Tidal Basin — The Tenth Bloom (dawn-only window, early/late refusal, same-dawn rollover, item 158)
	var tb_st := QuestEngineRef.on_talk_npc(DB, "tb_arborist_kenji", {"game_day": 1, "minute_of_day": 720, "time_band": "day"})
	if not bool(tb_st.get("started", false)): return "Q2 Tenth Bloom did not start"
	var tb_early := QuestEngineRef.on_interact_stamp(DB, "hood:washington-dc:tidal-basin", 100, Vector2i(43, 39), {"game_day": 1, "minute_of_day": 240, "time_band": "night"})
	var tb_late := QuestEngineRef.on_interact_stamp(DB, "hood:washington-dc:tidal-basin", 100, Vector2i(43, 39), {"game_day": 1, "minute_of_day": 720, "time_band": "day"})
	if not bool(tb_early.get("wrong_time", false)) or not bool(tb_late.get("wrong_time", false)): return "Q2 outside dawn not refused"
	if str((tb_early["lines"] as Array)[0]) == str((tb_late["lines"] as Array)[0]): return "Q2 early/late lines identical"
	var t1 := QuestEngineRef.on_interact_stamp(DB, "hood:washington-dc:tidal-basin", 100, Vector2i(43, 39), {"game_day": 1, "minute_of_day": 330, "time_band": "dawn"})
	var t1_dup := QuestEngineRef.on_interact_stamp(DB, "hood:washington-dc:tidal-basin", 100, Vector2i(43, 39), {"game_day": 1, "minute_of_day": 340, "time_band": "dawn"})
	QuestEngineRef.on_interact_stamp(DB, "hood:washington-dc:tidal-basin", 100, Vector2i(88, 42), {"game_day": 1, "minute_of_day": 350, "time_band": "dawn"})
	if int(t1.get("tended_count", 0)) != 1 or not bool(t1_dup.get("already_tended", false)): return "Q2 dawn tend / dup check failed"
	# Next dawn (day 2) must reset partial count from day 1 (must tend all 3 in one dawn)
	var t2_1 := QuestEngineRef.on_interact_stamp(DB, "hood:washington-dc:tidal-basin", 100, Vector2i(43, 39), {"game_day": 2, "minute_of_day": 310, "time_band": "dawn"})
	if int(t2_1.get("tended_count", 0)) != 1: return "Q2 new dawn did not reset partial day-1 count"
	QuestEngineRef.on_interact_stamp(DB, "hood:washington-dc:tidal-basin", 100, Vector2i(88, 42), {"game_day": 2, "minute_of_day": 320, "time_band": "dawn"})
	var t2_3 := QuestEngineRef.on_interact_stamp(DB, "hood:washington-dc:tidal-basin", 100, Vector2i(93, 45), {"game_day": 2, "minute_of_day": 330, "time_band": "dawn"})
	if int(t2_3.get("step_index", -1)) != 1: return "Q2 3rd dawn tree did not advance"
	var tb_fin := QuestEngineRef.on_talk_npc(DB, "tb_arborist_kenji", {"game_day": 2, "minute_of_day": 400, "time_band": "dawn"})
	if not bool(tb_fin.get("completed", false)) or DB.get_inventory_qty(158, 5) < 1 or int(DB.get_trip_progress().get("main_quests_this_trip", 0)) != 2:
		return "Q2 Tenth Bloom finish / item 158 / streak 2 mismatch"

	# 3. Dupont Circle — The Keeper of the Circle (Theo Vasquez, 2 residential pool foes at band.y)
	var sp_tables: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/spawn_tables.json")) as Dictionary
	var res_dexes := {}
	for rv in ((sp_tables.get("zones", {}) as Dictionary).get("residential", {}) as Dictionary).get("regular", []):
		if rv is Dictionary: res_dexes[int((rv as Dictionary).get("dex", 0))] = true
	var dc_talk := QuestEngineRef.on_talk_npc(DB, "dc_keeper_elias", {"game_day": 2})
	if not (dc_talk.get("prompt_battle") is Dictionary): return "Q3 Theo Vasquez did not prompt battle"
	var dc_spec: Dictionary = (dc_talk["prompt_battle"] as Dictionary).get("spec", {}) as Dictionary
	if str(dc_spec.get("npc_name", "")) != "Theo Vasquez" or (dc_spec.get("team", []) as Array).size() != 2: return "Q3 Theo spec mismatch"
	for tv in (dc_spec["team"] as Array):
		if not res_dexes.has(int((tv as Dictionary).get("dex", 0))): return "Q3 team species not in Dupont residential pool"
	var dc_bat := _win_trainer_prompt(dc_talk["prompt_battle"] as Dictionary, "hood:washington-dc:dupont-circle", 165211, 0)
	if not bool(dc_bat.get("ok", false)): return "Q3 battle failed: %s" % str(dc_bat.get("err", ""))
	var dc_fin := QuestEngineRef.on_trainer_battle_won(DB, str(dc_bat["battle_id"]), {"game_day": 2})
	if not bool(dc_fin.get("completed", false)) or DB.get_inventory_qty(230, 1) < 1 or int(DB.get_trip_progress().get("main_quests_this_trip", 0)) != 3:
		return "Q3 Keeper of the Circle finish / reward / streak 3 mismatch"

	# 4. Capitol Hill — Night Rounds
	QuestEngineRef.on_talk_npc(DB, "npc_marcus_bell", {"game_day": 2, "time_band": "night"})
	for pt in [Vector2i(3, 3), Vector2i(16, 3), Vector2i(16, 7), Vector2i(3, 7)]:
		QuestEngineRef.on_step_tile(DB, "dc:library-of-congress", "1F", pt, {"game_day": 2, "time_band": "night", "has_follower": true, "follower_quest_id": "dc_main_capitol_hill"})
	if int(DB.get_neighbourhood_state("hood:washington-dc:capitol-hill").get("state", 0)) != 3: return "Q4 Night Rounds failed"

	# 5. Union Station — Last Departure (Dot Halloran -> board [43,52] -> levers II->III->I; wrong order resets all 3)
	var us_st := QuestEngineRef.on_talk_npc(DB, "us_dispatch_walt", {"game_day": 2})
	if not bool(us_st.get("started", false)) or str(us_st.get("speaker", "")) != "Dot Halloran": return "Q5 Dot Halloran start failed"
	var us_bd := QuestEngineRef.on_interact_sign(DB, "hood:washington-dc:union-station", Vector2i(43, 52), {"game_day": 2})
	if int(us_bd.get("step_index", -1)) != 1: return "Q5 departure board did not advance"
	# Wrong order I -> II -> III MUST reset and MUST NOT complete (targeted by R2 falsifier!)
	var w1 := QuestEngineRef.on_interact_sign(DB, "hood:washington-dc:union-station", Vector2i(42, 13), {"game_day": 2})
	var w2 := QuestEngineRef.on_interact_sign(DB, "hood:washington-dc:union-station", Vector2i(64, 23), {"game_day": 2})
	var w3 := QuestEngineRef.on_interact_sign(DB, "hood:washington-dc:union-station", Vector2i(86, 33), {"game_day": 2})
	if not bool(w1.get("reset", false)) or bool(w3.get("completed", false)) or str(QuestEngineRef.get_quest_status(DB, "dc_main_union_station").get("status", "")) == "completed":
		return "Q5 Last Departure wrong lever order I->II->III was not reset/blocked!"
	# Mid-sequence wrong pull (after II, III -> pulling II again instead of I) resets seq_idx to 0
	var mid_wrong := QuestEngineRef.on_interact_sign(DB, "hood:washington-dc:union-station", Vector2i(64, 23), {"game_day": 2})
	if not bool(mid_wrong.get("reset", false)) or int(mid_wrong.get("seq_idx", -1)) != 0: return "Q5 mid-sequence wrong lever did not reset to 0"
	# Correct order II -> III -> I finishes Last Departure (5/7 finished -> Lincoln Memorial opens!)
	QuestEngineRef.on_interact_sign(DB, "hood:washington-dc:union-station", Vector2i(64, 23), {"game_day": 2})
	QuestEngineRef.on_interact_sign(DB, "hood:washington-dc:union-station", Vector2i(86, 33), {"game_day": 2})
	var us_fin := QuestEngineRef.on_interact_sign(DB, "hood:washington-dc:union-station", Vector2i(42, 13), {"game_day": 2})
	if not bool(us_fin.get("completed", false)) or DB.get_inventory_qty(384, 4) < 1 or not bool((us_fin.get("finish_result", {}) as Dictionary).get("finale_opened", false)):
		return "Q5 Last Departure finish / TM 384 / 5-of-7 finale unlock failed"

	# 6. Georgetown — The Towpath (Lock-Keeper Sam escort before dusk 19:00; dusk turns back; retryable)
	var gt_dusk := QuestEngineRef.on_talk_npc(DB, "gt_lockkeeper_sam", {"game_day": 2, "time_band": "dusk"})
	if bool(gt_dusk.get("started", false)) or (gt_dusk.get("lines", []) as Array).is_empty(): return "Q6 started at dusk"
	var gt_st := QuestEngineRef.on_talk_npc(DB, "gt_lockkeeper_sam", {"game_day": 2, "time_band": "day"})
	if not bool(gt_st.get("started", false)) or not (gt_st.get("start_follower") is Dictionary): return "Q6 escort did not start"
	var fc: RefCounted = FollowerControllerRef.new()
	fc.start_escort(gt_st["start_follower"] as Dictionary, Vector2i(44, 63), "E")
	var fc_dusk: Dictionary = fc.call("check_time_limit", "dusk") as Dictionary
	if not bool(fc_dusk.get("ended", false)) or str(fc_dusk.get("reason", "")) != "time": return "Q6 dusk turn-back failed"
	var gt_re := QuestEngineRef.on_talk_npc(DB, "gt_lockkeeper_sam", {"game_day": 3, "time_band": "day"})
	if not (gt_re.get("start_follower") is Dictionary): return "Q6 restart on day 3 failed"
	# Also verify real MapView outdoor follower trailing across negative global X tiles in Georgetown
	var mv_gt: Node = MapViewPacked.instantiate(); add_child(mv_gt)
	mv_gt.call("load_place", "city:washington-dc", true)
	mv_gt.call("enable_walk_mode", "hood:washington-dc:georgetown", Vector2i(44, 62), "S")
	mv_gt.call("get_world_clock").call("set_minutes", 600, true)
	mv_gt.call("get_player_walker").set("live_input_enabled", false)
	mv_gt.call("place_player_in_area", "hood:washington-dc:georgetown", Vector2i(44, 62), "S")
	mv_gt.call("trigger_interact_for_walker")
	var mv_dlg: Control = mv_gt.call("get_dialogue_box")
	if mv_dlg != null: mv_dlg.call("close")
	var gt_comp: Dictionary = mv_gt._caricature_compiled_by_area["hood:washington-dc:georgetown"] as Dictionary
	for pt_g in [Vector2i(45, 62), Vector2i(46, 62), Vector2i(47, 62), Vector2i(48, 62)]:
		var gg := CaricatureWalkerGridRef.local_to_global(gt_comp, pt_g.x, pt_g.y)
		mv_gt.call("get_player_walker").call("place_at", gg, "E", false)
		mv_gt.call("_on_walker_step_completed", gg, {})
	var f_snap: Dictionary = mv_gt.call("get_follower_controller").call("snapshot") as Dictionary
	remove_child(mv_gt); mv_gt.free()
	if not bool(f_snap.get("active", false)) or (f_snap.get("grid_pos", Vector2i(-1, -1)) as Vector2i) != Vector2i(47, 62):
		return "Q6 MapView outdoor follower failed to trail in negative-gx Georgetown: %s" % str(f_snap)
	var gt_fin := QuestEngineRef.on_step_tile(DB, "hood:washington-dc:georgetown", "", Vector2i(108, 63), {"game_day": 3, "time_band": "day", "has_follower": true, "follower_quest_id": "dc_main_georgetown"})
	if not bool(gt_fin.get("completed", false)) or int(DB.get_neighbourhood_state("hood:washington-dc:georgetown").get("state", 0)) != 3:
		return "Q6 The Towpath completion failed"

	# 7. Woodley Park — The Empty Paddocks (Ada Lindqvist; 3 party caught in woodley-park)
	var wp_st := QuestEngineRef.on_talk_npc(DB, "wp_keeper_graham", {"game_day": 3})
	if not bool(wp_st.get("started", false)) or str(wp_st.get("speaker", "")) != "Ada Lindqvist": return "Q7 Ada Lindqvist start failed"
	var wp_fail := QuestEngineRef.on_talk_npc(DB, "wp_keeper_graham", {"game_day": 3})
	if bool(wp_fail.get("completed", false)) or int((wp_fail.get("party_check", {}) as Dictionary).get("matched", -1)) != 2:
		return "Q7 passed with only 2 Woodley Park catches"
	_seed_party([45, 45, 45, 45], ["hood:washington-dc:woodley-park", "hood:washington-dc:woodley-park", "hood:washington-dc:woodley-park", "hood:washington-dc:national-mall"])
	var wp_fin := QuestEngineRef.on_talk_npc(DB, "wp_keeper_graham", {"game_day": 3})
	if not bool(wp_fin.get("completed", false)) or DB.get_inventory_qty(13, 3) < 3: return "Q7 Empty Paddocks finish / reward failed"

	# 8. Lincoln Memorial — Fair Fights (5/7 open -> Steward Hollis 1F -> 3 B1 keepers limit 1/2/3 -> sw_sanctum -> dais 130 -> Steward Hollis -> DC complete)
	_open_hoods(["hood:washington-dc:lincoln-memorial"])
	if str(QuestEngineRef.get_quest_status(DB, "dc_main_lincoln_memorial").get("status", "")) != "available": return "Q8 not available at 7/7"
	var iv := InteriorViewScript.new(); add_child(iv)
	iv.load_interior("dc:lincoln-memorial", 0, "", true)
	iv.enable_walking(Vector2i(6, 8), "N", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:lincoln-memorial"}, null, DB)
	iv.get_player_walker().live_input_enabled = false
	iv.trigger_interact_for_walker(); iv.get_dialogue_box().close()
	iv.switch_floor(1, Vector2i(15, 2), "S")
	var dyn_b1 := QuestEngineRef.get_dynamic_npcs_for_interior(DB, "dc:lincoln-memorial", "B1")
	if dyn_b1.size() != 3: remove_child(iv); iv.free(); return "Q8 expected 3 B1 trainers, got %d" % dyn_b1.size()
	var early_t2 := QuestEngineRef.on_talk_npc(DB, "npc_lincoln_b1_trainer_2", {"game_day": 3})
	if early_t2.has("prompt_battle"): remove_child(iv); iv.free(); return "Q8 trainer 2 challenged before trainer 1"
	for ti in [[1, "npc_lincoln_b1_trainer_1", 165221], [2, "npc_lincoln_b1_trainer_2", 165222], [3, "npc_lincoln_b1_trainer_3", 165223]]:
		var tk := QuestEngineRef.on_talk_npc(DB, str(ti[1]), {"game_day": 3})
		if not (tk.get("prompt_battle") is Dictionary): remove_child(iv); iv.free(); return "Q8 %s no prompt_battle" % str(ti[1])
		var br := _win_trainer_prompt(tk["prompt_battle"] as Dictionary, "hood:washington-dc:lincoln-memorial", int(ti[2]), int(ti[0]))
		if not bool(br.get("ok", false)): remove_child(iv); iv.free(); return "Q8 %s battle failed: %s" % [str(ti[1]), str(br.get("err", ""))]
		QuestEngineRef.on_trainer_battle_won(DB, str(br["battle_id"]), {"game_day": 3})
	iv.get_player_walker().place_at(Vector2i(2, 12), "N", false); iv.trigger_interact_for_walker()
	if iv.get_dialogue_box() != null and iv.get_dialogue_box().is_open(): iv.get_dialogue_box().close()
	iv.get_player_walker().place_at(Vector2i(7, 5), "N", false); iv.trigger_interact_for_walker()
	var dais_lines: Array = iv.get_dialogue_box().get_all_lines(); iv.get_dialogue_box().close()
	if dais_lines.size() < 2: remove_child(iv); iv.free(); return "Q8 B1 dais F102 + advance lines missing"
	iv.switch_floor(0, Vector2i(6, 8), "N"); iv.trigger_interact_for_walker(); iv.get_dialogue_box().close()
	remove_child(iv); iv.free()
	var snap := JournalServiceRef.get_full_snapshot(DB, "city:washington-dc")
	var cp: Dictionary = snap.get("city_progress", {}) as Dictionary
	if not bool(cp.get("city_complete", false)) or int(cp.get("camp_stage", 0)) != 3 or not DB.has_key_item_flag("dc_complete_ribbon"):
		return "Q8 Fair Fights DC complete / stage 3 / ribbon failed"
	if (snap["quests"]["completed"] as Array).size() != 8: return "JournalService expected 8 completed quests, got %d" % (snap["quests"]["completed"] as Array).size()
	return ""

func _check_haunted_interiors_no_quest_required() -> String:
	_reset_db()
	for pair in [["dc:georgetown-ruins", "gate_canal_keystone"], ["dc:woodley-vet", "gate_vet_keystone"]]:
		var iid := str(pair[0]); var gid := str(pair[1])
		DB.mark_gate_opened(iid, gid)
		var res := InteriorClearServiceRef.on_capstone_inspected(DB, iid, "1F", 132, 1, {gid: true})
		if not bool(res.get("newly_cleared", false)) or not DB.is_interior_cleared(iid):
			return "haunted interior %s not clearable without quest" % iid
	return ""

func _run_batch(seed_val: int) -> Dictionary:
	_reset_db()
	_open_hoods(["hood:washington-dc:tidal-basin", "hood:washington-dc:union-station", "hood:washington-dc:georgetown", "hood:washington-dc:woodley-park"])
	_seed_party([20, 20, 20, 20], ["hood:washington-dc:woodley-park", "hood:washington-dc:woodley-park", "hood:washington-dc:woodley-park", "hood:washington-dc:national-mall"])
	var rng := RandomNumberGenerator.new(); rng.seed = seed_val; var h := 2166136261
	var bands := ["dawn", "day", "dusk", "night"]; var mins := [330, 720, 1150, 1350]
	var levers := [Vector2i(64, 23), Vector2i(86, 33), Vector2i(42, 13)]
	var fc: RefCounted = FollowerControllerRef.new()
	for t in range(BATCH_TRIALS):
		var op := rng.randi_range(0, 4); var tag := 0
		match op:
			0:
				var bi := rng.randi_range(0, 3)
				DB.upsert_quest_state("dc_main_tidal_basin", "active", 0, "{}", 1, 0)
				var r := QuestEngineRef.on_interact_stamp(DB, "hood:washington-dc:tidal-basin", 100, Vector2i(43, 39), {"game_day": 1, "minute_of_day": mins[bi], "time_band": bands[bi]})
				if bool(r.get("wrong_time", false)) != (bi != 0): return {"ok": false, "err": "t=%d dawn check" % t}
				tag = 1 if bi == 0 else 2
			1:
				DB.upsert_quest_state("dc_main_union_station", "active", 1, "{}", 1, 0)
				var li := rng.randi_range(0, 2)
				var r := QuestEngineRef.on_interact_sign(DB, "hood:washington-dc:union-station", levers[li], {"game_day": 1})
				if bool(r.get("reset", false)) != (li != 0): return {"ok": false, "err": "t=%d lever reset" % t}
				tag = 10 + li
			2:
				var bi := rng.randi_range(0, 3)
				fc.start_escort({"quest_id": "dc_main_georgetown", "npc_id": "gt_lockkeeper_sam", "name": "Lock-Keeper Sam", "location_id": "hood:washington-dc:georgetown", "floor_id": "", "home_at": [44, 63], "max_gap": 3, "allowed_time_bands": ["dawn", "day"]}, Vector2i(44, 63), "E")
				var r: Dictionary = fc.call("check_time_limit", bands[bi]) as Dictionary
				if bool(r.get("ended", false)) != (bi >= 2): return {"ok": false, "err": "t=%d towpath dusk" % t}
				tag = 20 + bi
			3:
				var lim := rng.randi_range(1, 3)
				var sel := TrainerBattleServiceRef.select_party_for_limit(DB.get_party(), lim)
				if sel.size() != lim: return {"ok": false, "err": "t=%d fair_fights limit" % t}
				tag = 30 + lim
			4:
				var mc := rng.randi_range(1, 4)
				var chk := QuestEngineRef._check_party_condition(DB, {"min_count": mc, "caught_area_id": "hood:washington-dc:woodley-park"}, {"species_lookup": Callable(self, "_fake_species")})
				if bool(chk.get("ok", false)) != (mc <= 3): return {"ok": false, "err": "t=%d paddocks count" % t}
				tag = 40 + int(chk.get("matched", 0))
		h = int(((h ^ (op * 37 + tag + t)) * 16777619) & 0x7FFFFFFF)
	return {"ok": true, "hash": h, "trials": BATCH_TRIALS}

func run_test() -> bool:
	for fn in [Callable(self, "_check_all_8_main_quests_and_failures"), Callable(self, "_check_haunted_interiors_no_quest_required")]:
		var err: String = str(fn.call())
		if not err.is_empty(): push_error("FAIL [dc_quests_flow_test]: " + err); _cleanup_test_db(); return false
	var b1 := _run_batch(BATCH_SEED); var b2 := _run_batch(BATCH_SEED); _cleanup_test_db()
	if not bool(b1.get("ok", false)) or not bool(b2.get("ok", false)) or int(b1.get("hash", -1)) != int(b2.get("hash", -2)):
		push_error("FAIL [dc_quests_flow_test]: batch failed %s / %s" % [str(b1), str(b2)]); return false
	print("DC_QUESTS_FLOW_BATCH seed=%d trials=%d hash=%d" % [BATCH_SEED, BATCH_TRIALS, int(b1["hash"])])
	return true
