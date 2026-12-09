extends Node

## game/tests/quest_engine_test.gd — Unit, Flow & 1,000-Trial Batch Tests for Item 165a (M226 / P7-5)

const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const ExpeditionRecoveryRef := preload("res://explore/expedition_recovery.gd")
const BattleEngineRef := preload("res://battle/battle_engine.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const SpawnDirectorRef := preload("res://encounters/spawn_director.gd")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const WorldClockRef := preload("res://world/world_clock.gd")

const TEST_DB_PATH := "user://test/quest_engine_test.db"
const TEST_DB_TMP := "user://test/quest_engine_test.db.tmp"
const BATCH_SEED := 202616502
const BATCH_TRIALS := 1000
var QuestEngineRef: GDScript = null; var JournalServiceRef: GDScript = null
var FollowerControllerRef: GDScript = null; var TrainerBattleServiceRef: GDScript = null

static func _fake_species(dex: int) -> Dictionary:
	return {"dex": dex, "types": ["flying", "normal"] if dex == 396 else (["fighting"] if dex == 447 else ["normal"]), "base_stats": {"hp": 50, "atk": 60, "def": 50, "spa": 45, "spd": 50, "spe": 60}, "abilities": [1], "base_exp": 64, "growth_rate_id": 4, "ev_yield": {"atk": 1}, "gender_rate": 4}

static func _fake_move(mid: int) -> Dictionary:
	return {"id": mid, "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "type": "normal", "damage_class": "physical", "target": "normal", "flags": ["contact"]}

func _load_165_modules() -> String:
	for p in ["res://quests/quest_engine.gd", "res://quests/journal_service.gd", "res://quests/follower_controller.gd", "res://quests/trainer_battle_service.gd"]:
		if not ResourceLoader.exists(p): return "missing module: %s" % p
	QuestEngineRef = load("res://quests/quest_engine.gd") as GDScript
	JournalServiceRef = load("res://quests/journal_service.gd") as GDScript
	FollowerControllerRef = load("res://quests/follower_controller.gd") as GDScript
	TrainerBattleServiceRef = load("res://quests/trainer_battle_service.gd") as GDScript
	if QuestEngineRef == null or JournalServiceRef == null or FollowerControllerRef == null or TrainerBattleServiceRef == null:
		return "failed to load 165a quest modules"
	return ""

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
	QuestEngineRef.call("set_quests_dir_override", ""); QuestEngineRef.call("set_lore_dir_override", ""); QuestEngineRef.call("clear_cache")

func _seed_party(levels: Array[int], areas: Array[String] = []) -> Array:
	var rng := RandomNumberGenerator.new(); rng.seed = 165001; var uids: Array[String] = []; var out: Array = []
	for i in range(levels.size()):
		var dex := 396 if i == 0 else (447 if i == 1 else 506)
		var m := PokemonRef.generate_wild(dex, levels[i], rng, {"uid": "qtest_p_%d" % i, "species_data": _fake_species(dex), "caught_area_id": areas[i] if i < areas.size() else "hood:washington-dc:national-mall"})
		m.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}]; DB.save_pokemon_instance(m); uids.append(m.uid); out.append(m)
	DB.set_party_slots(uids); return out

func _open_hoods(ids: Array[String]) -> void:
	for aid in ids:
		DB.upsert_neighbourhood_state(aid, "city:washington-dc", 2, "pick", 1)

func _check_elders_and_follower() -> String:
	for c in [
		["res://data/caricature/washington-dc/dupont-circle.json", "dc_keeper_elias", "Theo Vasquez", "elder_man"],
		["res://data/caricature/washington-dc/union-station.json", "us_dispatch_walt", "Dot Halloran", "elder_woman"],
		["res://data/caricature/washington-dc/woodley-park.json", "wp_keeper_graham", "Ada Lindqvist", "town_woman"],
	]:
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(str(c[0]))) as Dictionary; var ok := false
		for p_v in (doc.get("people", []) as Array):
			var p: Dictionary = p_v as Dictionary
			if str(p.get("id", "")) == str(c[1]):
				ok = (str(p.get("name", "")) == str(c[2]) and str(p.get("sprite", "")) == str(c[3]))
		if not ok: return "elder rename mismatch: %s" % str(c[1])
	var tb: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/washington-dc/houses/tb-boathouse.json")) as Dictionary
	var tb_ok := false
	for fl_v in (tb.get("floors", []) as Array):
		for n_v in ((fl_v as Dictionary).get("npcs", []) as Array):
			if str((n_v as Dictionary).get("id", "")) == "npc_tb_graham" and str((n_v as Dictionary).get("name", "")) == "Graham": tb_ok = true
	if not tb_ok: return "npc_tb_graham altered"
	var fc: RefCounted = FollowerControllerRef.new()
	var spec := {"quest_id": "q1", "npc_id": "n1", "name": "Sam", "location_id": "hood:washington-dc:georgetown", "floor_id": "", "home_at": [44, 63], "max_gap": 3, "allowed_time_bands": ["dawn", "day"]}
	fc.call("start_escort", spec, Vector2i(44, 63), "E")
	var s1: Dictionary = fc.call("on_player_step", Vector2i(45, 63), Vector2i(46, 63), "hood:washington-dc:georgetown", "", "day")
	if bool(s1.get("ended", true)) or (s1["grid_pos"] as Vector2i) != Vector2i(45, 63): return "follower trail step failed"
	var s_gap: Dictionary = fc.call("on_player_step", Vector2i(46, 63), Vector2i(50, 63), "hood:washington-dc:georgetown", "", "day")
	if not bool(s_gap.get("ended", false)) or str(s_gap.get("reason", "")) != "gap" or str(s_gap.get("line", "")).is_empty(): return "follower gap end failed"
	fc.call("start_escort", spec, Vector2i(44, 63), "E")
	if str((fc.call("on_door_or_transition") as Dictionary).get("reason", "")) != "door": return "follower door end failed"
	fc.call("start_escort", spec, Vector2i(44, 63), "E")
	if str((fc.call("check_time_limit", "dusk") as Dictionary).get("reason", "")) != "time": return "follower time end failed"
	return ""

func _check_trainer_battle_unit() -> String:
	_reset_db()
	var party := _seed_party([20, 20, 20])
	var orig_hp := int((party[0] as Object).get("current_hp"))
	(party[0] as Object).set("current_hp", 0); DB.save_pokemon_instance(party[0])
	var lim2: Array = TrainerBattleServiceRef.call("select_party_for_limit", DB.get_party(), 2)
	if lim2.size() != 2 or str((lim2[0] as Object).get("uid")) != "qtest_p_1": return "party_limit order/able check failed"
	(party[0] as Object).set("current_hp", orig_hp); DB.save_pokemon_instance(party[0])
	var band := SpawnDirectorRef.compute_area_level_band("hood:washington-dc:dupont-circle", "city:washington-dc", false, "day", 0)
	if int(TrainerBattleServiceRef.call("resolve_trainer_level", "hood:washington-dc:dupont-circle", "city:washington-dc")) != band.y: return "trainer level != band.y"
	var enemies: Array = TrainerBattleServiceRef.call("build_trainer_team", [{"dex": 396, "moves": [33]}, {"dex": 506, "moves": [33]}], "hood:washington-dc:dupont-circle", "city:washington-dc", 16501, "", Callable(self, "_fake_species"), Callable(self, "_fake_move"))
	if enemies.size() != 2 or int((enemies[0] as Object).get("level")) != band.y: return "trainer team build failed"
	DB.add_inventory_item(3, 4, 2)
	var eng := BattleEngineRef.new(null, "", Callable(self, "_fake_species"), Callable(self, "_fake_move"))
	if not eng.has_method("start_trainer_battle_from_db"): return "BattleEngine missing start_trainer_battle_from_db"
	var st: Dictionary = eng.call("start_trainer_battle_from_db", DB, enemies, {"seed": 16501, "trainer_name": "Theo Vasquez", "trainer_sprite": "elder_man", "party_limit": 1, "zone": "residential"})
	if not bool(st.get("ok", false)) or bool(eng.battle.get("is_wild")) or bool(eng.battle.get("can_flee")) or (eng.battle.get("sides")[0].get("pokemon") as Array).size() != 1: return "trainer battle start flags/limit invalid"
	if bool((eng.submit_player_choice("run") as Dictionary).get("ok", true)) or bool((eng.submit_player_choice("ball 4") as Dictionary).get("ok", true)): return "run or ball allowed in trainer battle"
	var pre_exp := int((DB.get_party()[0] as Object).get("exp")); var guard := 0
	while not eng.is_ended() and guard < 40:
		guard += 1; eng.submit_player_choice("move 1")
	if not eng.is_ended() or int(eng.battle.get("winner")) != 0: return "trainer battle win failed"
	var comm: Dictionary = eng.commit_outcome_to_db(DB, {})
	if not bool(comm.get("ok", false)) or (comm.get("exp_results", []) as Array).size() < 2 or int((DB.get_party()[0] as Object).get("exp")) <= pre_exp: return "trainer battle EXP award failed"
	var weak := _seed_party([2]); DB.set_trip_progress(2, 1)
	var strong_foe: Array = TrainerBattleServiceRef.call("build_trainer_team", [{"dex": 447, "level": 30, "moves": [33]}], "hood:washington-dc:lincoln-memorial", "city:washington-dc", 16502, "", Callable(self, "_fake_species"), Callable(self, "_fake_move"))
	var eng2 := BattleEngineRef.new(null, "", Callable(self, "_fake_species"), Callable(self, "_fake_move"))
	eng2.call("start_trainer_battle", weak, strong_foe, {"difficulty": "standard"}, {"db": DB, "seed": 16502, "trainer_name": "Trial Ward", "party_limit": 1})
	var g2 := 0
	while not eng2.is_ended() and g2 < 20:
		g2 += 1; eng2.submit_player_choice("move 1")
	if not eng2.is_ended() or int(eng2.battle.get("winner")) != 1: return "trainer loss scenario failed"
	var rec := ExpeditionRecoveryRef.blackout_to_home(DB, {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:lincoln-memorial", "game_day": 1}, "", Callable(self, "_fake_species"))
	if not bool(rec.get("ok", false)) or int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != 0: return "loss blackout did not reset trip_progress"
	return ""

func _check_165a_quests_pressing_on_and_camp() -> String:
	_reset_db(); _seed_party([15]); _open_hoods(["hood:washington-dc:national-mall", "hood:washington-dc:capitol-hill"])
	var snap0: Dictionary = JournalServiceRef.call("get_full_snapshot", DB, "city:washington-dc")
	if not (DB.get_quest_state("dc_main_national_mall") as Dictionary).is_empty() or int((snap0["city_progress"] as Dictionary).get("camp_stage", -1)) != 0: return "JournalService mutated DB or camp_stage != 0"
	# 1. Above the Mall through InteriorView
	var iv_m: Node2D = InteriorViewScript.new(); add_child(iv_m)
	iv_m.load_interior("dc:washington-monument", 0, "", true)
	iv_m.enable_walking(Vector2i(5, 9), "N", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:national-mall"}, null, DB)
	iv_m.get_player_walker().live_input_enabled = false
	iv_m.trigger_interact_for_walker(); iv_m.get_dialogue_box().close()
	iv_m.get_player_walker().place_at(Vector2i(3, 8), "N", false); iv_m.trigger_interact_for_walker(); iv_m.get_dialogue_box().close()
	iv_m.switch_floor(2, Vector2i(8, 2), "N"); iv_m.trigger_interact_for_walker()
	var slit_p: Array = iv_m.get_dialogue_box().get_all_lines(); iv_m.get_dialogue_box().close()
	if slit_p.size() < 2 or str(slit_p[0]) != "Through the slit, the quiet Mall stretches out below.":
		remove_child(iv_m); iv_m.free(); return "3F slit page 1 F102 mismatch"
	iv_m.get_player_walker().place_at(Vector2i(4, 8), "N", false); iv_m.trigger_interact_for_walker(); iv_m.get_dialogue_box().close()
	remove_child(iv_m); iv_m.free()
	if int(DB.get_neighbourhood_state("hood:washington-dc:national-mall").get("state", 0)) != 3 or int(DB.get_trip_progress().get("main_quests_this_trip", 0)) != 1 or DB.get_inventory_qty(78, 1) < 1:
		return "Above the Mall mismatch: hood=%s trip=%s qty78=%d qs=%s" % [str(DB.get_neighbourhood_state("hood:washington-dc:national-mall")), str(DB.get_trip_progress()), DB.get_inventory_qty(78, 1), str(DB.get_quest_state("dc_main_national_mall"))]
	if not bool(ExpeditionRecoveryRef.rest_at_camp_bed(DB, "city:washington-dc", 1).get("ok", false)) or int(DB.get_trip_progress().get("main_quests_this_trip", 0)) != 1: return "camp bed did not preserve streak"
	# 2. Night Rounds through InteriorView (day refusal -> night start -> wrong spot reset -> clockwise finish -> Pressing On tier 2 + Camp Stage 1)
	var clk := WorldClockRef.new(); clk.set_minutes(720, true)
	var iv_l: Node2D = InteriorViewScript.new(); add_child(iv_l)
	iv_l.load_interior("dc:library-of-congress", 0, "", true)
	iv_l.enable_walking(Vector2i(7, 8), "N", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:capitol-hill"}, clk, DB)
	iv_l.get_player_walker().live_input_enabled = false
	iv_l.trigger_interact_for_walker(); iv_l.get_dialogue_box().close()
	if str((QuestEngineRef.call("get_quest_status", DB, "dc_main_capitol_hill") as Dictionary).get("status", "")) == "active":
		remove_child(iv_l); iv_l.free(); return "Night Rounds started during day"
	clk.set_minutes(1320, true); iv_l.trigger_interact_for_walker(); iv_l.get_dialogue_box().close()
	if not bool(iv_l.call("get_follower_controller").get("active")):
		remove_child(iv_l); iv_l.free(); return "Night Rounds follower not active"
	var ws: Dictionary = QuestEngineRef.call("on_step_tile", DB, "dc:library-of-congress", "1F", Vector2i(16, 3), {"time_band": "night", "has_follower": true, "follower_quest_id": "dc_main_capitol_hill"})
	if not bool(ws.get("wrong_spot", false)) or not bool(ws.get("end_follower", false)):
		remove_child(iv_l); iv_l.free(); return "Night Rounds wrong spot did not reset"
	var prev_28 := DB.get_inventory_qty(28, 2)
	for pt in [Vector2i(3, 3), Vector2i(16, 3), Vector2i(16, 7), Vector2i(3, 7)]:
		QuestEngineRef.call("on_step_tile", DB, "dc:library-of-congress", "1F", pt, {"time_band": "night", "has_follower": true, "follower_quest_id": "dc_main_capitol_hill", "game_day": 1})
	remove_child(iv_l); iv_l.free()
	if int(DB.get_neighbourhood_state("hood:washington-dc:capitol-hill").get("state", 0)) != 3 or DB.get_inventory_qty(1213, 4) < 1 or int(DB.get_trip_progress().get("main_quests_this_trip", 0)) != 2 or DB.get_inventory_qty(28, 2) != prev_28 + 1:
		return "Night Rounds finish / TM 1213 / Pressing On tier 2 mismatch"
	# 3. Camp Stage 1 one-time cache, Pressing On tier 3, Demo shared finish, Stage 2 Briggs/Quentin, Home reset, Stage 3 DC complete ribbon
	if int(QuestEngineRef.call("get_camp_stage", DB)) != 1 or (QuestEngineRef.call("get_dynamic_npcs_for_interior", DB, "dc:camp-supply-cottage", "1F") as Array).size() != 1: return "Camp stage 1 missing"
	var pre_27 := DB.get_inventory_qty(27, 2)
	var c1a: Dictionary = QuestEngineRef.call("on_talk_npc", DB, "npc_camp_stage1_scout", {"game_day": 1}); var c1b: Dictionary = QuestEngineRef.call("on_talk_npc", DB, "npc_camp_stage1_scout", {"game_day": 1})
	if not bool(c1a.get("claimed_cache", false)) or bool(c1b.get("claimed_cache", true)) or DB.get_inventory_qty(27, 2) != pre_27 + 1: return "Camp stage 1 cache not one-time"
	_open_hoods(["hood:washington-dc:tidal-basin", "hood:washington-dc:dupont-circle", "hood:washington-dc:union-station"])
	var f3: Dictionary = QuestEngineRef.call("finish_neighbourhood_shared", DB, "hood:washington-dc:tidal-basin", {"demo": false, "game_day": 1})
	if int(f3.get("trip_streak", 0)) != 3 or DB.get_inventory_qty(50, 2) < 1: return "Pressing On tier 3 bonus missing"
	QuestEngineRef.call("finish_neighbourhood_shared", DB, "hood:washington-dc:dupont-circle", {"demo": true, "game_day": 1})
	var d5: Dictionary = QuestEngineRef.call("finish_neighbourhood_shared", DB, "hood:washington-dc:union-station", {"demo": true, "game_day": 1})
	if not bool(d5.get("finale_opened", false)) or int(DB.get_trip_progress().get("main_quests_this_trip", 0)) != 3 or int(QuestEngineRef.call("get_camp_stage", DB)) != 2: return "Demo finish / stage 2 / finale mismatch"
	var br_ov: Dictionary = QuestEngineRef.call("on_talk_npc", DB, "camp_guard_briggs", {"game_day": 1}); var rw_ov: Dictionary = QuestEngineRef.call("on_talk_npc", DB, "camp_archivist_rowan", {"game_day": 1})
	if not bool(br_ov.get("camp_override", false)) or not str((br_ov["lines"] as Array)[0]).contains("Lincoln") or not bool(rw_ov.get("camp_override", false)): return "Camp stage 2 Briggs/Quentin lines missing"
	ExpeditionRecoveryRef.rest_at_home(DB, "", Callable(self, "_fake_species"))
	if int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != 0: return "Home rest did not reset trip_progress"
	_open_hoods(["hood:washington-dc:georgetown", "hood:washington-dc:woodley-park", "hood:washington-dc:lincoln-memorial"])
	QuestEngineRef.call("finish_neighbourhood_shared", DB, "hood:washington-dc:georgetown", {"demo": true, "game_day": 1})
	QuestEngineRef.call("finish_neighbourhood_shared", DB, "hood:washington-dc:woodley-park", {"demo": true, "game_day": 1})
	var f_dc: Dictionary = QuestEngineRef.call("finish_neighbourhood_shared", DB, "hood:washington-dc:lincoln-memorial", {"demo": false, "game_day": 1})
	if not bool(f_dc.get("city_complete", false)) or int(QuestEngineRef.call("get_camp_stage", DB)) != 3 or not DB.has_key_item_flag("dc_complete_ribbon") or (QuestEngineRef.call("get_dynamic_npcs_for_interior", DB, "dc:camp-family-north", "1F") as Array).size() != 1:
		return "DC complete / stage 3 / ribbon mismatch"
	return ""

func _run_batch(seed_val: int) -> Dictionary:
	_reset_db(); _seed_party([10, 10, 10], ["hood:washington-dc:woodley-park", "hood:washington-dc:woodley-park", "hood:washington-dc:woodley-park"])
	var rng := RandomNumberGenerator.new(); rng.seed = seed_val; var h := 2166136261; var fc: RefCounted = FollowerControllerRef.new(); var bands := ["dawn", "day", "dusk", "night"]
	for t in range(BATCH_TRIALS):
		var op := rng.randi_range(0, 5); var tag := 0
		match op:
			0:
				var tb: String = bands[rng.randi_range(0, 3)]; var dx := rng.randi_range(1, 5)
				fc.call("start_escort", {"quest_id": "q", "npc_id": "n", "name": "N", "location_id": "L", "floor_id": "1F", "home_at": [5, 5], "max_gap": 3, "allowed_time_bands": ["night"]}, Vector2i(5, 5), "E")
				var r: Dictionary = fc.call("on_player_step", Vector2i(5, 5), Vector2i(5 + dx, 5), "L", "1F", tb)
				var exp_e := (tb != "night") or (dx > 3)
				if bool(r.get("ended", false)) != exp_e: return {"ok": false, "error": "trial %d follower mismatch" % t}
				tag = 1 if exp_e else 2
			1:
				var sk := rng.randi_range(0, 5); var b: Array = QuestEngineRef.call("pressing_on_bonus_items", sk)
				if (sk < 2 and not b.is_empty()) or (sk >= 2 and b.size() != 3): return {"ok": false, "error": "trial %d pressing_on mismatch" % t}
				tag = b.size() * 10 + sk
			2:
				var lim := rng.randi_range(0, 4); var sel: Array = TrainerBattleServiceRef.call("select_party_for_limit", DB.get_party(), lim)
				if sel.size() != (3 if (lim <= 0 or lim >= 3) else lim): return {"ok": false, "error": "trial %d party_limit mismatch" % t}
				tag = sel.size()
			3:
				var mc := rng.randi_range(1, 4); var chk: Dictionary = QuestEngineRef.call("_check_party_condition", DB, {"min_count": mc, "caught_area_id": "hood:washington-dc:woodley-park"}, {"species_lookup": Callable(self, "_fake_species")})
				if bool(chk.get("ok", false)) != (mc <= 3): return {"ok": false, "error": "trial %d party_check mismatch" % t}
				tag = int(chk.get("matched", 0))
			4:
				var js: Dictionary = JournalServiceRef.call("get_city_progress", DB, "city:washington-dc"); tag = int(js.get("camp_stage", 0)) + int(js.get("total_count", 0))
			5:
				var x := rng.randi_range(1, 6); var y := rng.randi_range(1, 6); var m := bool(QuestEngineRef.call("_tile_matches_spot", {"rect": [2, 2, 4, 4]}, Vector2i(x, y)))
				if m != (x >= 2 and x <= 4 and y >= 2 and y <= 4): return {"ok": false, "error": "trial %d rect mismatch" % t}
				tag = 1 if m else 0
		h = int(((h ^ (op * 31 + tag + t)) * 16777619) & 0x7FFFFFFF)
	return {"ok": true, "hash": h, "trials": BATCH_TRIALS}

func run_test() -> bool:
	var lerr := _load_165_modules()
	if not lerr.is_empty(): push_error("FAIL [quest_engine_test]: " + lerr); return false
	for fn in [Callable(self, "_check_elders_and_follower"), Callable(self, "_check_trainer_battle_unit"), Callable(self, "_check_165a_quests_pressing_on_and_camp")]:
		var err: String = str(fn.call())
		if not err.is_empty(): push_error("FAIL [quest_engine_test]: " + err); _cleanup_test_db(); return false
	var b1 := _run_batch(BATCH_SEED); var b2 := _run_batch(BATCH_SEED); _cleanup_test_db()
	if not bool(b1.get("ok", false)) or not bool(b2.get("ok", false)) or int(b1.get("hash", -1)) != int(b2.get("hash", -2)):
		push_error("FAIL [quest_engine_test]: 1000-trial batch failed: %s / %s" % [str(b1), str(b2)]); return false
	print("QUEST_ENGINE_BATCH seed=%d trials=%d hash=%d" % [BATCH_SEED, BATCH_TRIALS, int(b1["hash"])])
	return true
