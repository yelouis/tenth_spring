extends Node

## game/tests/new_york_quests_flow_test.gd — Item 214 (M300)
## Verifies all 22 New York quests (8 main, 4 side, The Bicycle, The Night the Grid Failed, and the eight that light the subway's tunnels),
## camp growth stages 1–3 + 17 overrides, finale unlock & city completion spread,
## #140 fossil gift at LevelRule T, Lost and Found 6-hood gate, Truth quest in both city orders,
## postcards / landmark doors / haunted standalone clears, and a deterministic 1,000-trial batch.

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
const CaricatureMapRef := preload("res://world/caricature/caricature_map.gd")
const MapConstantsRef := preload("res://world/map_constants.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")
const InteriorMapRef := preload("res://world/interior/interior_map.gd")

const TEST_DB_PATH := "user://test/new_york_quests_flow_test.db"
const TEST_DB_TMP := "user://test/new_york_quests_flow_test.db.tmp"
const BATCH_SEED := 202621401
const BATCH_TRIALS := 1000
const NYC_PLACE := "city:new-york"
const NYC_BIKE_SITE_KEY := "hood:new-york:greenwich-village:21,117"

const LANTERNS: Array[String] = ["The Lees' window", "The Chans' window", "The Wongs' window", "The Ngs' window", "The Fongs' window"]
const CRANKS: Array[String] = ["The carousel's north crank", "The carousel's east crank", "The carousel's south crank"]

const ALL_MAIN_QUEST_IDS: Array[String] = [
	"nyc_main_chinatown",
	"nyc_main_dumbo",
	"nyc_main_greenwich_village",
	"nyc_main_midtown",
	"nyc_main_grand_central",
	"nyc_main_central_park_west",
	"nyc_main_coney_island",
	"nyc_main_the_battery",
]

const EXPECTED_SPREAD_NEIGHBOURS: Array[String] = [
	"site:thomas-edison",
	"city:philadelphia",
	"city:providence",
]

const EXPECTED_LANDMARK_DOORS: Array[String] = [
	"nyc_city_hall",
	"nyc_janes_carousel",
	"nyc_jefferson_market",
	"nyc_belvedere_castle",
	"nyc_castle_clinton",
]


static func _fake_species(dex: int) -> Dictionary:
	var t_list: Array[String] = ["normal"]
	if dex == 92 or dex == 607:
		t_list = ["ghost"]
	elif dex == 140:
		t_list = ["rock", "water"]
	elif dex in [77]:
		t_list = ["fire"]
	elif dex in [519, 276, 821]:
		t_list = ["flying"]
	elif dex in [602, 595]:
		t_list = ["electric"]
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
		"power": 140 if mid == 242 else (120 if mid == 89 else 40),
		"accuracy": 100,
		"pp": 35,
		"priority": 0,
		"type": "dark" if mid == 242 else ("ground" if mid == 89 else "normal"),
		"damage_class": "physical",
		"target": "normal",
		"flags": ["contact"],
	}


## Where the signs that begin with these words stand on an area's own map: a puzzle's steps have to be on the same tiles.
func _sign_tiles(area_id: String, texts: Array[String]) -> Array[Vector2i]:
	var signs: Array = CaricatureMapRef.load_map(CaricatureMapRef.resolve_map_path(str(NeighbourhoodsRef.area(area_id).get("map", ""))))["signs"]
	var out: Array[Vector2i] = []
	for text in texts:
		for s_v in signs:
			if str((s_v as Dictionary)["text"]).begins_with(text):
				out.append(Vector2i(int(s_v["at"][0]), int(s_v["at"][1])))
	return out


func _cleanup_test_db() -> void:
	NeighbourhoodsRef.set_config_path_for_tests("")
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_DB_TMP]:
		var abs_p := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _reset_db(starter: String = "city:philadelphia", extra_cities: Array[String] = [NYC_PLACE]) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
	_cleanup_test_db()
	if not NeighbourhoodsRef.is_ready(NYC_PLACE):
		return "city:new-york must be ready=true on canonical roster from Item 215 onward"
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", starter)
	DB.insert_distort_entry(starter, 100, "starter")
	NeighbourhoodProgressRef.ensure_camp(DB, starter)
	for ec in extra_cities:
		if ec != starter:
			DB.insert_distort_entry(ec, 110, "spread")
		NeighbourhoodProgressRef.ensure_camp(DB, ec)
	QuestEngineRef.set_quests_dir_override("")
	QuestEngineRef.set_lore_dir_override("")
	QuestEngineRef.clear_cache()
	DoorwaySearchServiceRef.clear_cache()
	return ""


func _seed_party(levels: Array[int], specs: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026214
	var uids: Array[String] = []
	var out: Array = []
	for i in range(levels.size()):
		var cfg: Dictionary = specs[i] if i < specs.size() and specs[i] is Dictionary else {}
		var dex := int(cfg.get("dex", 506))
		var m := PokemonRef.generate_wild(dex, levels[i], rng, {
			"uid": "nyc_qflow_p_%d" % i,
			"species_data": _fake_species(dex),
			"caught_area_id": str(cfg.get("caught_area_id", "hood:new-york:chinatown")),
			"guaranteed_31_ivs": 6,
			"evs": [4, 252, 0, 0, 0, 252],
			"nature": 3,
		})
		m.moves = [{"move_id": 242, "pp": 35, "pp_max": 35}]
		DB.save_pokemon_instance(m)
		uids.append(m.uid)
		out.append(m)
	DB.set_party_slots(uids)
	return out


func _open_hoods(ids: Array[String], place_id: String = NYC_PLACE) -> void:
	for aid in ids:
		DB.upsert_neighbourhood_state(aid, place_id, 2, "pick", 1)


func _lines_contain(lines_v: Variant, needle: String) -> bool:
	if not (lines_v is Array):
		return false
	for lv in (lines_v as Array):
		if str(lv).contains(needle):
			return true
	return false


func _item_qty(item_id: int) -> int:
	return DB.get_inventory_qty(item_id, FieldBagServiceRef.resolve_canonical_pocket(item_id))


func _win_trainer_prompt(pb: Dictionary, expected_pic: int, seed_val: int, team_size: int = 3) -> Dictionary:
	var spec: Dictionary = pb.get("spec", {}) as Dictionary
	if int(spec.get("party_limit", -1)) != 0:
		return {"ok": false, "err": "expected party_limit=0"}
	if int(spec.get("trainer_pic", -1)) != expected_pic:
		return {"ok": false, "err": "expected trainer_pic=%d, got %s" % [expected_pic, str(spec.get("trainer_pic", -1))]}
	var team_spec: Array = spec.get("team", []) as Array
	if team_spec.size() != team_size:
		return {"ok": false, "err": "expected %d team entries, got %d" % [team_size, team_spec.size()]}
	for tv in team_spec:
		if tv is Dictionary and (tv as Dictionary).has("level"):
			return {"ok": false, "err": "quest keeper team must omit level field so LevelRule applies"}
	var exp_lv: int = LevelRuleRef.trainer_level_for_db(DB)
	var enemies: Array = TrainerBattleServiceRef.build_trainer_team(
		team_spec, exp_lv, seed_val, "", Callable(self, "_fake_species"), Callable(self, "_fake_move")
	)
	if enemies.size() != team_size:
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
		"zone": "downtown",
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
	var rerr := _reset_db()
	if not rerr.is_empty():
		return rerr
	var ny_defs := QuestEngineRef.list_quest_defs(NYC_PLACE)
	if ny_defs.size() != 22:
		return "expected 22 New York quests, got %d" % ny_defs.size()
	for qid in ALL_MAIN_QUEST_IDS:
		if QuestEngineRef.get_quest_def(qid).is_empty():
			return "missing quest def: %s" % qid

	_seed_party([45, 45, 45], [{"dex": 506}, {"dex": 506}, {"dex": 506}])
	_open_hoods([
		"hood:new-york:chinatown",
		"hood:new-york:dumbo",
		"hood:new-york:greenwich-village",
		"hood:new-york:midtown",
		"hood:new-york:grand-central",
		"hood:new-york:central-park-west",
		"hood:new-york:coney-island",
	])
	if str(QuestEngineRef.get_quest_status(DB, "nyc_main_the_battery", {"place_id": NYC_PLACE}).get("status", "")) != "locked":
		return "Battery finale quest not locked before 5/7 finished"
	if QuestEngineRef.get_camp_stage(DB, NYC_PLACE) != 0:
		return "expected camp stage 0 initially"

	# 1. Chinatown — The Lantern Exchange
	var ct_st := QuestEngineRef.on_talk_npc(DB, "nyc_ct_operator", {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(ct_st.get("started", false)):
		return "Q1 Ming-Yue did not start"
	var l_wrong := QuestEngineRef.on_interact_sign(DB, "hood:new-york:chinatown", _sign_tiles("hood:new-york:chinatown", LANTERNS)[1], {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(l_wrong.get("reset", false)):
		return "Q1 wrong lantern order did not reset"
	for pt in _sign_tiles("hood:new-york:chinatown", LANTERNS):
		var lr := QuestEngineRef.on_interact_sign(DB, "hood:new-york:chinatown", pt, {"place_id": NYC_PLACE, "game_day": 1})
		if not bool(lr.get("handled", false)) or bool(lr.get("reset", false)):
			return "Q1 lantern %s failed: %s" % [str(pt), str(lr)]
	var ct_fin := QuestEngineRef.on_talk_npc(DB, "nyc_ct_operator", {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(ct_fin.get("completed", false)) or _item_qty(26) < 2 or _item_qty(3) < 3:
		return "Q1 Lantern Exchange completion/rewards failed"

	# 2. DUMBO — The Carousel (cranks N->E->S + Keeper Aurora pic 20) -> 2/7 Stage 1!
	var du_st := QuestEngineRef.on_talk_npc(DB, "nyc_du_mechanic", {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(du_st.get("started", false)):
		return "Q2 Fabian did not start"
	var c_wrong := QuestEngineRef.on_interact_sign(DB, "hood:new-york:dumbo", _sign_tiles("hood:new-york:dumbo", CRANKS)[1], {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(c_wrong.get("reset", false)):
		return "Q2 wrong crank order did not reset"
	for cpt in _sign_tiles("hood:new-york:dumbo", CRANKS):
		var cr := QuestEngineRef.on_interact_sign(DB, "hood:new-york:dumbo", cpt, {"place_id": NYC_PLACE, "game_day": 1})
		if not bool(cr.get("handled", false)) or bool(cr.get("reset", false)):
			return "Q2 crank %s failed: %s" % [str(cpt), str(cr)]
	var du_tk := QuestEngineRef.on_talk_npc(DB, "nyc_du_keeper", {"place_id": NYC_PLACE, "game_day": 1})
	if not (du_tk.get("prompt_battle") is Dictionary):
		return "Q2 Keeper Aurora did not prompt battle"
	var du_bat := _win_trainer_prompt(du_tk["prompt_battle"] as Dictionary, 20, 21401)
	if not bool(du_bat.get("ok", false)):
		return "Q2 Keeper Aurora battle failed: %s" % str(du_bat.get("err", ""))
	var du_fin := QuestEngineRef.on_trainer_battle_won(DB, str(du_bat["battle_id"]), {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(du_fin.get("completed", false)) or QuestEngineRef.get_camp_stage(DB, NYC_PLACE) != 1:
		return "Q2 Carousel / camp stage 1 failed"
	var dyn_s1 := QuestEngineRef.get_dynamic_npcs_for_interior(DB, "new-york:camp-trading-post", "1F", {"place_id": NYC_PLACE})
	if dyn_s1.size() != 1 or str((dyn_s1[0] as Dictionary).get("id", "")) != "nyc_camp_stage1_walker":
		return "stage 1 NPC Tallulah missing in camp-trading-post"
	var st1_tk := QuestEngineRef.on_talk_npc(DB, "nyc_camp_stage1_walker", {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(st1_tk.get("handled", false)) or not DB.has_key_item_flag("nyc_camp_stage_1_claimed") or _item_qty(27) < 1:
		return "stage 1 Tallulah claim / cache_items failed"

	# 3. Greenwich Village — The Night Ward
	QuestEngineRef.on_talk_npc(DB, "nyc_gv_nurse", {"place_id": NYC_PLACE, "game_day": 1})
	DB.mark_gate_opened("new-york:village-hospital", "gate_ward_keystone")
	QuestEngineRef.on_switch_toggled(DB, "new-york:village-hospital", "sw_ward_bell", {"place_id": NYC_PLACE, "game_day": 1})
	QuestEngineRef.on_interior_capstone(DB, "new-york:village-hospital", 132, true, {"place_id": NYC_PLACE, "game_day": 1})
	var gv_fin := QuestEngineRef.on_talk_npc(DB, "nyc_gv_nurse", {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(gv_fin.get("completed", false)) or _item_qty(28) < 1:
		return "Q3 Night Ward completion/reward failed"

	# 4. Midtown — Platform Songs (Ghost type at night)
	var mt_st := QuestEngineRef.on_talk_npc(DB, "nyc_sw_priya", {"place_id": NYC_PLACE, "game_day": 1, "species_lookup": Callable(self, "_fake_species")})
	if not bool(mt_st.get("started", false)):
		return "Q4 Priya did not start"
	var mt_day := QuestEngineRef.on_talk_npc(DB, "nyc_sw_priya", {"place_id": NYC_PLACE, "game_day": 1, "time_band": "day", "species_lookup": Callable(self, "_fake_species")})
	if bool(mt_day.get("completed", false)) or not ("too early" in str(mt_day.get("lines", []))):
		return "Q4 passed/wrongly rejected outside night band"
	var mt_noghost := QuestEngineRef.on_talk_npc(DB, "nyc_sw_priya", {"place_id": NYC_PLACE, "game_day": 1, "time_band": "night", "species_lookup": Callable(self, "_fake_species")})
	if bool(mt_noghost.get("completed", false)):
		return "Q4 passed without Ghost-type"
	_seed_party([45, 45, 45], [{"dex": 92, "caught_area_id": "hood:new-york:midtown"}, {"dex": 506}, {"dex": 506}])
	var mt_fin := QuestEngineRef.on_talk_npc(DB, "nyc_sw_priya", {"place_id": NYC_PLACE, "game_day": 1, "time_band": "night", "species_lookup": Callable(self, "_fake_species")})
	if not bool(mt_fin.get("completed", false)) or _item_qty(381) < 1:
		return "Q4 Platform Songs finish / TM 381 failed"

	# 5. Grand Central — The Whispering Gallery (nyc_gear_2) -> 5/7 Stage 2 + Finale unlocks!
	QuestEngineRef.on_talk_npc(DB, "nyc_gt_booth", {"place_id": NYC_PLACE, "game_day": 1})
	for pair in [["sw_corner_1", "gate_corner_2"], ["sw_corner_2", "gate_corner_3"], ["sw_corner_3", "gate_corner_4"], ["sw_corner_4", "gate_booth"]]:
		DB.mark_gate_opened("new-york:grand-central", str(pair[1]))
		QuestEngineRef.on_switch_toggled(DB, "new-york:grand-central", str(pair[0]), {"place_id": NYC_PLACE, "game_day": 1})
	QuestEngineRef.on_interior_capstone(DB, "new-york:grand-central", 123, true, {"place_id": NYC_PLACE, "game_day": 1})
	var gc_fin := QuestEngineRef.on_talk_npc(DB, "nyc_gt_booth", {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(gc_fin.get("completed", false)) or not DB.has_key_item_flag("nyc_gear_2"):
		return "Q5 Whispering Gallery / nyc_gear_2 failed"
	if QuestEngineRef.get_camp_stage(DB, NYC_PLACE) != 2:
		return "expected camp stage 2 at 5/7 finished"
	_open_hoods(["hood:new-york:the-battery"])
	if str(QuestEngineRef.get_quest_status(DB, "nyc_main_the_battery", {"place_id": NYC_PLACE}).get("status", "")) != "available":
		return "Q8 The Battery finale did not unlock at 5/7 finished"
	var dyn_s2 := QuestEngineRef.get_dynamic_npcs_for_interior(DB, "new-york:camp-east-cottage", "1F", {"place_id": NYC_PLACE})
	if dyn_s2.size() != 1 or str((dyn_s2[0] as Dictionary).get("id", "")) != "nyc_camp_stage2_elder":
		return "stage 2 NPC Elder Osvaldo missing in camp-east-cottage"

	# 6. Central Park West — The Stone Shell (#140 awarded at LevelRule T!)
	QuestEngineRef.on_talk_npc(DB, "nyc_am_curator", {"place_id": NYC_PLACE, "game_day": 2, "species_lookup": Callable(self, "_fake_species")})
	for pair in [["sw_drain_1", "gate_concourse"], ["sw_drain_2", "gate_fossil"]]:
		DB.mark_gate_opened("new-york:amnh", str(pair[1]))
		QuestEngineRef.on_switch_toggled(DB, "new-york:amnh", str(pair[0]), {"place_id": NYC_PLACE, "game_day": 2})
	QuestEngineRef.on_interior_capstone(DB, "new-york:amnh", 123, true, {"place_id": NYC_PLACE, "game_day": 2})
	var expected_t: int = LevelRuleRef.trainer_level_for_db(DB)
	var cp_fin := QuestEngineRef.on_talk_npc(DB, "nyc_am_curator", {"place_id": NYC_PLACE, "game_day": 2, "species_lookup": Callable(self, "_fake_species")})
	var gp_arr: Array = cp_fin.get("granted_pokemon", []) as Array
	if not bool(cp_fin.get("completed", false)) or gp_arr.size() != 1:
		return "Q6 Stone Shell failed to grant #140: %s" % str(cp_fin)
	var g140: Dictionary = gp_arr[0] as Dictionary
	if int(g140.get("dex", -1)) != 140 or int(g140.get("level", -1)) != expected_t:
		return "Q6 Stone Shell #140 level mismatch: expected T=%d got %s" % [expected_t, str(g140)]

	# 7. Coney Island — Salt and Sand (caught_area_id hood:new-york:coney-island)
	QuestEngineRef.on_talk_npc(DB, "nyc_ci_lifeguard", {"place_id": NYC_PLACE, "game_day": 2, "species_lookup": Callable(self, "_fake_species")})
	var ci_fail := QuestEngineRef.on_talk_npc(DB, "nyc_ci_lifeguard", {"place_id": NYC_PLACE, "game_day": 2, "species_lookup": Callable(self, "_fake_species")})
	if bool(ci_fail.get("completed", false)):
		return "Q7 Salt and Sand passed without Coney Island catch"
	_seed_party([45, 45], [{"dex": 506, "caught_area_id": "hood:new-york:coney-island"}, {"dex": 92, "caught_area_id": "hood:new-york:midtown"}])
	var ci_fin := QuestEngineRef.on_talk_npc(DB, "nyc_ci_lifeguard", {"place_id": NYC_PLACE, "game_day": 2, "species_lookup": Callable(self, "_fake_species")})
	if not bool(ci_fin.get("completed", false)) or _item_qty(30) < 2:
		return "Q7 Salt and Sand finish/rewards failed"

	# 8. The Battery — The Torch (finale -> stage 3 ribbon + Wilfred + spread!)
	QuestEngineRef.on_talk_npc(DB, "nyc_sl_guide", {"place_id": NYC_PLACE, "game_day": 2})
	for pair in [["sw_landing_1", "gate_stair"], ["sw_landing_2", "gate_spiral"], ["sw_landing_3", "gate_crown"]]:
		DB.mark_gate_opened("new-york:statue-of-liberty", str(pair[1]))
		QuestEngineRef.on_switch_toggled(DB, "new-york:statue-of-liberty", str(pair[0]), {"place_id": NYC_PLACE, "game_day": 2})
	QuestEngineRef.on_interior_capstone(DB, "new-york:statue-of-liberty", 119, true, {"place_id": NYC_PLACE, "game_day": 2})
	var tb_fin := QuestEngineRef.on_talk_npc(DB, "nyc_sl_guide", {"place_id": NYC_PLACE, "game_day": 2})
	if not bool(tb_fin.get("completed", false)) or not DB.has_key_item_flag("nyc_complete_ribbon"):
		return "Q8 The Torch / nyc_complete_ribbon failed"
	if not _lines_contain(tb_fin.get("lines", []), "New York stands whole. Word will spread back at camp."):
		return "Q8 missing NY complete_line"
	if _item_qty(29) < 1 or _item_qty(50) < 1:
		return "Q8 finale items missing"
	if QuestEngineRef.get_camp_stage(DB, NYC_PLACE) != 3:
		return "expected camp stage 3 after Q8"
	var dyn_s3 := QuestEngineRef.get_dynamic_npcs_for_interior(DB, "new-york:camp-west-cottage", "1F", {"place_id": NYC_PLACE})
	if dyn_s3.size() != 1 or str((dyn_s3[0] as Dictionary).get("id", "")) != "nyc_camp_stage3_walker":
		return "stage 3 NPC Wilfred missing in camp-west-cottage"
	var ov_priya := QuestEngineRef.get_outdoor_npc_override_lines(DB, "nyc_sw_priya", NYC_PLACE)
	if not _lines_contain(ov_priya, "tune my violin"):
		return "stage 3 Priya override mismatch"
	var distort_by_id: Dictionary = {}
	for row_v in DB.get_all_distort_entries():
		if row_v is Dictionary:
			distort_by_id[str((row_v as Dictionary).get("place_id", ""))] = row_v
	for exp_nb in EXPECTED_SPREAD_NEIGHBOURS:
		if not distort_by_id.has(exp_nb):
			return "NY completion spread missed neighbour: %s" % exp_nb
	return ""


func _check_sides_bicycle_lore_and_haunts() -> String:
	var rerr := _reset_db()
	if not rerr.is_empty():
		return rerr
	_seed_party([45, 45, 45], [{"dex": 506}, {"dex": 506}, {"dex": 506}])

	# Lost and Found 6-hood requires gate (Battery NOT required)
	_open_hoods([
		"hood:new-york:chinatown",
		"hood:new-york:dumbo",
		"hood:new-york:greenwich-village",
		"hood:new-york:midtown",
		"hood:new-york:grand-central",
	])
	if str(QuestEngineRef.get_quest_status(DB, "nyc_side_lost_and_found", {"place_id": NYC_PLACE}).get("status", "")) != "locked":
		return "Lost and Found unlocked with only 5 of 6 required hoods"
	_open_hoods(["hood:new-york:central-park-west"])
	if str(QuestEngineRef.get_quest_status(DB, "nyc_side_lost_and_found", {"place_id": NYC_PLACE}).get("status", "")) != "available":
		return "Lost and Found locked after all 6 required hoods opened (without Battery)"
	QuestEngineRef.on_talk_npc(DB, "nyc_gt_clerk", {"place_id": NYC_PLACE, "game_day": 1})
	# Out-of-order talk does not advance
	var lf_bad := QuestEngineRef.on_talk_npc(DB, "nyc_du_sketcher", {"place_id": NYC_PLACE, "game_day": 1})
	if bool(lf_bad.get("handled", false)):
		return "Lost and Found accepted Sigrid before Old Kwok"
	for owner_id in ["nyc_ct_herbalist", "nyc_du_sketcher", "nyc_gv_neighbour", "nyc_mt_usher", "nyc_gc_commuter", "nyc_cp_pianist"]:
		var lr := QuestEngineRef.on_talk_npc(DB, owner_id, {"place_id": NYC_PLACE, "game_day": 1})
		if not bool(lr.get("handled", false)):
			return "Lost and Found step failed at %s" % owner_id
	if str(QuestEngineRef.get_quest_status(DB, "nyc_side_lost_and_found", {"place_id": NYC_PLACE}).get("status", "")) != "completed" \
		or _item_qty(345) < 1 or _item_qty(9) < 2:
		return "Lost and Found completion/rewards failed"

	# Side: Power to the Line (Subway B1 + Horatio pic 9) & Above the Grid (ESB 1F..3F + Margaux pic 20)
	QuestEngineRef.on_talk_npc(DB, "nyc_sw_motorman", {"place_id": NYC_PLACE, "game_day": 1})
	for pair in [["sw_line_1", "gate_line_2"], ["sw_line_2", "gate_line_3"], ["sw_line_3", "gate_control"]]:
		DB.mark_gate_opened("new-york:subway", str(pair[1]))
		QuestEngineRef.on_switch_toggled(DB, "new-york:subway", str(pair[0]), {"place_id": NYC_PLACE, "game_day": 1})
	var hr_tk := QuestEngineRef.on_talk_npc(DB, "nyc_sw_motorman", {"place_id": NYC_PLACE, "game_day": 1})
	var hr_bat := _win_trainer_prompt(hr_tk.get("prompt_battle", {}) as Dictionary, 9, 21402)
	if not bool(hr_bat.get("ok", false)):
		return "Horatio battle failed: %s" % str(hr_bat.get("err", ""))
	var hr_fin := QuestEngineRef.on_trainer_battle_won(DB, str(hr_bat["battle_id"]), {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(hr_fin.get("completed", false)) or _item_qty(26) < 2:
		return "Power to the Line completion failed"

	QuestEngineRef.on_talk_npc(DB, "nyc_es_porter", {"place_id": NYC_PLACE, "game_day": 1})
	for pair in [["sw_stair_1", "gate_stair_2"], ["sw_stair_2", "gate_deck"]]:
		DB.mark_gate_opened("new-york:empire-state-building", str(pair[1]))
		QuestEngineRef.on_switch_toggled(DB, "new-york:empire-state-building", str(pair[0]), {"place_id": NYC_PLACE, "game_day": 1})
	QuestEngineRef.on_interior_capstone(DB, "new-york:empire-state-building", 119, true, {"place_id": NYC_PLACE, "game_day": 1})
	var mg_tk := QuestEngineRef.on_talk_npc(DB, "nyc_es_keeper", {"place_id": NYC_PLACE, "game_day": 1})
	var mg_bat := _win_trainer_prompt(mg_tk.get("prompt_battle", {}) as Dictionary, 20, 21403)
	if not bool(mg_bat.get("ok", false)):
		return "Margaux battle failed: %s" % str(mg_bat.get("err", ""))
	var mg_fin := QuestEngineRef.on_trainer_battle_won(DB, str(mg_bat["battle_id"]), {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(mg_fin.get("completed", false)) or _item_qty(2) < 3:
		return "Above the Grid completion failed"

	# The Bicycle + DoorwaySearchService site discovery + lacks_item guard
	if str(QuestEngineRef.get_quest_status(DB, "nyc_key_bicycle", {"place_id": NYC_PLACE}).get("status", "")) != "locked":
		return "nyc_key_bicycle should be locked without field_kit"
	DB.set_key_item_flag("field_kit", 1, 1)
	if not DoorwaySearchServiceRef.is_bicycle_search_site(NYC_BIKE_SITE_KEY):
		return "DoorwaySearchService did not register Greenwich Village bike shop site key"
	if not bool(QuestEngineRef.on_talk_npc(DB, "nyc_camp_tinker", {"place_id": NYC_PLACE, "game_day": 1}).get("started", false)):
		return "Rosario did not start nyc_key_bicycle"
	if int(QuestEngineRef.on_doorway_searched(DB, NYC_BIKE_SITE_KEY, {"place_id": NYC_PLACE, "game_day": 1}).get("step_index", -1)) != 1:
		return "Greenwich Village bike shop doorway search did not advance nyc_key_bicycle"
	var bik_fin := QuestEngineRef.on_talk_npc(DB, "nyc_camp_tinker", {"place_id": NYC_PLACE, "game_day": 1})
	if not bool(bik_fin.get("completed", false)) or _item_qty(427) != 1:
		return "nyc_key_bicycle completion / item 427 failed"

	# Lore: 3/3 Postcards + 5 landmark_doors + live camp:new-york City Hall locked door + haunted clears
	var pcs0 := JournalServiceRef.get_postcards(DB, NYC_PLACE)
	if str(pcs0.get("completion_label", "")) != "0/3 New York Postcards":
		return "initial postcard label mismatch: %s" % str(pcs0)
	for pc_pt in [
		["hood:new-york:midtown", Vector2i(51, 61)],
		["hood:new-york:dumbo", Vector2i(69, 47)],
		["hood:new-york:coney-island", Vector2i(55, 63)],
	]:
		var pr := QuestEngineRef.try_interact_postcard(DB, str(pc_pt[0]), pc_pt[1] as Vector2i, {"place_id": NYC_PLACE, "game_day": 1})
		if not bool(pr.get("handled", false)) or not bool(pr.get("newly_found", false)):
			return "postcard interact failed at %s" % str(pc_pt)
	var pcs3 := JournalServiceRef.get_postcards(DB, NYC_PLACE)
	if not bool(pcs3.get("completed_all", false)) or str(pcs3.get("completion_label", "")) != "3/3 New York Postcards":
		return "final postcard label mismatch: %s" % str(pcs3)

	var ldoors := DoorwaySearchServiceRef.load_landmark_door_lines(NYC_PLACE)
	if ldoors.size() != 5:
		return "expected 5 New York landmark_doors.json entries, got %d" % ldoors.size()
	for dk in EXPECTED_LANDMARK_DOORS:
		if str(ldoors.get(dk, "")).strip_edges().is_empty():
			return "missing landmark door line for %s" % dk
	var camp_area := NeighbourhoodsRef.area("camp:new-york")
	var camp_map := CaricatureMapRef.load_map(CaricatureMapRef.resolve_map_path(str(camp_area.get("map", ""))))
	var camp_comp := CaricatureMapRef.compile(camp_area, camp_map, MapConstantsRef.MAP_SEED)
	var ch_res := DoorwaySearchServiceRef.interact_locked_door(DB, "camp:new-york", camp_comp, Vector2i(31, 13), 1)
	if str(ch_res.get("kind", "")) != "landmark" or str((ch_res.get("lines", []) as Array)[0]) != str(ldoors["nyc_city_hall"]):
		return "nyc_city_hall locked door line mismatch: %s" % str(ch_res)

	for pair in [["new-york:village-hospital", "gate_ward_keystone"], ["new-york:coney-funhouse", "gate_funhouse_keystone"]]:
		var iid := str(pair[0]); var gid := str(pair[1])
		DB.mark_gate_opened(iid, gid)
		var res := InteriorClearServiceRef.on_capstone_inspected(DB, iid, "1F", 132, 1, {gid: true})
		if not bool(res.get("newly_cleared", false)) or not DB.is_interior_cleared(iid):
			return "haunted interior %s not clearable without quest" % iid
	return ""


## The first quarrel between two crews (Item 237): offered once both captains are beaten, played in its order, and settled for good.
func _check_unwalked_corner() -> String:
	var rerr := _reset_db()
	if not rerr.is_empty():
		return rerr
	_seed_party([45, 45, 45], [{"dex": 506}, {"dex": 506}, {"dex": 506}])
	var ctx := {"place_id": NYC_PLACE, "game_day": 1}
	var qid := "nyc_side_unwalked_corner"
	var clarence := "nyc_rt_the_bowery"
	var thurgood := "nyc_rt_seventh_avenue"
	for beaten in [[], [clarence], [thurgood]]:
		DB.set_db_meta(TrainerBattleServiceRef.FACTION_GUARDS_META_KEY, JSON.stringify(beaten))
		if bool(QuestEngineRef.on_talk_npc(DB, "nyc_gv_librarian", ctx).get("handled", false)):
			return "Algernon offered the corner with only %s beaten" % str(beaten)
	TrainerBattleServiceRef.mark_faction_guard_beaten(DB, clarence)
	if not bool(QuestEngineRef.on_talk_npc(DB, "nyc_gv_librarian", ctx).get("started", false)):
		return "Algernon didn't offer the corner with both captains beaten"
	var early := QuestEngineRef.on_talk_npc(DB, thurgood, ctx)
	if early.has("prompt_battle") or str((early.get("lines", [""]) as Array)[0]) != "The Marquee never opens the show. Hear what the Seawall says first.":
		return "Thurgood didn't wait for Clarence: %s" % str(early)
	for spec in [[clarence, 74, [342, 99, 539, 748], "Mornings, I said, and mornings it is. A Seawall promise holds like a Seawall wall."], [thurgood, 3, [122, 229, 38, 758], "Dusk to midnight, every night, rain or fog. The Marquee has never missed a show."]]:
		var tk := QuestEngineRef.on_talk_npc(DB, str(spec[0]), ctx)
		var pb: Dictionary = tk.get("prompt_battle", {}) as Dictionary
		var dexes: Array = ((pb.get("spec", {}) as Dictionary).get("team", []) as Array).map(func(m): return int((m as Dictionary)["dex"]))
		if dexes != spec[2]:
			return "%s fights with %s" % [str(spec[0]), str(dexes)]
		var won := _win_trainer_prompt(pb, int(spec[1]), 23700 + int(spec[1]), 4)
		if not bool(won.get("ok", false)):
			return "%s's battle failed: %s" % [str(spec[0]), str(won.get("err", ""))]
		QuestEngineRef.on_trainer_battle_won(DB, str(won["battle_id"]), ctx)
		var after := QuestEngineRef.on_talk_npc(DB, str(spec[0]), ctx)
		if after.has("prompt_battle") or str((after.get("lines", [""]) as Array)[0]) != str(spec[3]):
			return "%s doesn't keep the promise: %s" % [str(spec[0]), str(after)]
	var before := [_item_qty(2), _item_qty(50)]
	var fin := QuestEngineRef.on_talk_npc(DB, "nyc_gv_librarian", ctx)
	if not bool(fin.get("completed", false)) or _item_qty(2) != int(before[0]) + 3 or _item_qty(50) != int(before[1]) + 1:
		return "the corner's reward failed: %s" % str(fin)
	var again := QuestEngineRef.on_talk_npc(DB, "nyc_gv_librarian", ctx)
	if (again.get("lines", []) as Array).size() != 2 or _item_qty(2) != int(before[0]) + 3:
		return "Algernon didn't keep to his two lines afterwards: %s" % str(again)
	return ""


## The lamps of eight tunnels (Decision 168): a fuse, a lever, and somebody to tell. Lit before anybody asked, they thank you at once.
func _check_lamp_quests() -> String:
	var defs := QuestEngineRef.list_quest_defs(NYC_PLACE).filter(func(q: Dictionary) -> bool: return str(q["id"]).begins_with("nyc_side_lights_"))
	if defs.size() != 8:
		return "expected 8 lamp quests, got %d" % defs.size()
	var ctx := {"place_id": NYC_PLACE, "game_day": 1}
	for q_v in defs:
		var q: Dictionary = q_v
		var qid := str(q["id"])
		var steps: Array = q["steps"]
		var line := str((steps[0] as Dictionary)["interior_id"])
		var levers := {}                                  # as the line's own rooms have them: switch -> the gates it opens
		var givers := {}
		for fl in (InteriorMapRef.load_json(InteriorMapRef.resolve_interior_path(line)).get("floors", []) as Array):
			for sw in ((fl as Dictionary).get("switches", []) as Array):
				levers[str((sw as Dictionary)["id"])] = (sw as Dictionary)["opens"]
			for n in ((fl as Dictionary).get("npcs", []) as Array):
				givers[str((n as Dictionary)["id"])] = true
		if not givers.has(str(q["giver_npc"])) or steps.size() != 3 or str((steps[2] as Dictionary).get("npc_id", "")) != str(q["giver_npc"]):
			return "%s: who asks should stand on %s and be the one who hears" % [qid, line]
		for early in [false, true]:
			var rerr := _reset_db()
			if not rerr.is_empty():
				return rerr
			if bool(QuestEngineRef.on_talk_npc(DB, str(q["giver_npc"]), ctx).get("started", false)):
				return "%s began while an end of its line was still closed" % qid
			_open_hoods(_required_hoods(q))
			if early:
				for k in 2:
					DB.mark_gate_opened(line, str((steps[k] as Dictionary)["gate_id"]))
				var e := QuestEngineRef.on_talk_npc(DB, str(q["giver_npc"]), ctx)
				if not bool(e.get("completed", false)) or not _lines_contain(e.get("lines", []), str((q["already_lines"] as Array)[0])) or _lines_contain(e.get("lines", []), str((q["start_lines"] as Array)[0])):
					return "%s: lit before anybody asked, they should thank you and not ask: %s" % [qid, str(e.get("lines", []))]
				continue
			var st := QuestEngineRef.on_talk_npc(DB, str(q["giver_npc"]), ctx)
			if not bool(st.get("started", false)) or str(st.get("speaker", "")) != str(q["giver_name"]):
				return "%s didn't start with %s once both ends were open: %s" % [qid, str(q["giver_name"]), str(st)]
			for k in 2:
				var step: Dictionary = steps[k]
				if not (levers.get(str(step["switch_id"]), []) as Array).has(str(step["gate_id"])):
					return "%s step %s: no switch '%s' on %s opens '%s'" % [qid, str(step["id"]), str(step["switch_id"]), line, str(step["gate_id"])]
				var r := QuestEngineRef.on_switch_toggled(DB, line, str(step["switch_id"]), ctx)
				if not bool(r.get("handled", false)) or not _lines_contain(r.get("lines", []), str((step["advance_lines"] as Array)[0])) or str(r.get("speaker", "")) != "":
					return "%s step %s: a lever should say the quest's words in nobody's name: %s" % [qid, str(step["id"]), str(r)]
				DB.mark_gate_opened(line, str(step["gate_id"]))
			var fin := QuestEngineRef.on_talk_npc(DB, str(q["giver_npc"]), ctx)
			if not bool(fin.get("completed", false)) or (fin.get("granted_items", []) as Array).size() != ((q["rewards"] as Dictionary)["items"] as Array).size():
				return "%s didn't end with its reward: %s" % [qid, str(fin)]
	return ""


static func _required_hoods(q: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for r in (q.get("requires", []) as Array):
		if str((r as Dictionary).get("type", "")) == "hood_opened":
			out.append(str((r as Dictionary)["area_id"]))
	return out


func _check_truth_night_grid_failed_both_orders() -> String:
	for visit_pit_first in [false, true]:
		var starter := "city:pittsburgh" if visit_pit_first else NYC_PLACE
		var rerr := _reset_db(starter, [NYC_PLACE, "city:pittsburgh", "city:philadelphia"])
		if not rerr.is_empty():
			return rerr
		_seed_party([45, 45, 45], [{"dex": 506}, {"dex": 506}, {"dex": 506}])
		_open_hoods(["hood:new-york:midtown"], NYC_PLACE)
		_open_hoods(["hood:pittsburgh:oakland"], "city:pittsburgh")

		# Guard: before Power to the Line is done, stamp 122 on closed or open gate does NOT start Truth
		DB.mark_gate_opened("new-york:subway", "gate_control")
		var pre := QuestEngineRef.on_interior_capstone(DB, "new-york:subway", 122, false, {"game_day": 1})
		if bool(pre.get("started", false)) or str(QuestEngineRef.get_quest_status(DB, "nyc_truth_night_grid_failed", {"place_id": NYC_PLACE}).get("status", "")) == "active":
			return "Truth quest started before Power to the Line completed (pit_first=%s)" % str(visit_pit_first)

		# Complete Power to the Line
		QuestEngineRef.on_talk_npc(DB, "nyc_sw_motorman", {"place_id": NYC_PLACE, "game_day": 1})
		for pair in [["sw_line_1", "gate_line_2"], ["sw_line_2", "gate_line_3"], ["sw_line_3", "gate_control"]]:
			DB.mark_gate_opened("new-york:subway", str(pair[1]))
			QuestEngineRef.on_switch_toggled(DB, "new-york:subway", str(pair[0]), {"place_id": NYC_PLACE, "game_day": 1})
		var htk := QuestEngineRef.on_talk_npc(DB, "nyc_sw_motorman", {"place_id": NYC_PLACE, "game_day": 1})
		var hbat := _win_trainer_prompt(htk.get("prompt_battle", {}) as Dictionary, 9, 21404)
		if not bool(hbat.get("ok", false)):
			return "Truth setup Horatio failed"
		QuestEngineRef.on_trainer_battle_won(DB, str(hbat["battle_id"]), {"place_id": NYC_PLACE, "game_day": 1})

		# Inspect Subway B1 control desk (stamp 122) -> starts Truth quest
		var t_st := QuestEngineRef.on_interior_capstone(DB, "new-york:subway", 122, false, {"game_day": 1})
		if not bool(t_st.get("started", false)) or str(QuestEngineRef.get_quest_status(DB, "nyc_truth_night_grid_failed", {"place_id": NYC_PLACE}).get("status", "")) != "active":
			return "Truth quest did not start at Subway control desk (pit_first=%s)" % str(visit_pit_first)

		# Talking to Severin out of order before Cathedral of Learning top floor must not advance
		var early_sev := QuestEngineRef.on_talk_npc(DB, "phl_camp_archivist", {"place_id": "city:philadelphia", "game_day": 1})
		if bool(early_sev.get("completed", false)) or int(QuestEngineRef.get_quest_status(DB, "nyc_truth_night_grid_failed", {"place_id": NYC_PLACE}).get("step_index", -1)) != 0:
			return "Severin advanced Truth before Cathedral of Learning (pit_first=%s)" % str(visit_pit_first)

		# Step 1: Cathedral of Learning top floor (stamp 127, no place_id override in ctx!)
		var pit_res := QuestEngineRef.on_interior_capstone(DB, "pittsburgh:cathedral-of-learning", 127, false, {"game_day": 1})
		if not bool(pit_res.get("handled", false)) or int(QuestEngineRef.get_quest_status(DB, "nyc_truth_night_grid_failed", {"place_id": NYC_PLACE}).get("step_index", -1)) != 1:
			return "Truth quest Cathedral step failed (pit_first=%s): %s" % [str(visit_pit_first), str(pit_res)]

		# Step 2: Archivist Severin at camp:philadelphia completes Truth + calder_what_runs_through_it + night_grid_failed_done
		var phl_res := QuestEngineRef.on_talk_npc(DB, "phl_camp_archivist", {"place_id": "city:philadelphia", "game_day": 1})
		if not bool(phl_res.get("completed", false)) or not DB.has_key_item_flag("night_grid_failed_done") or not DB.has_journal_log("calder_what_runs_through_it"):
			return "Truth quest Severin completion failed (pit_first=%s): %s" % [str(visit_pit_first), str(phl_res)]
		var logs := JournalServiceRef.get_calder_logs(DB, NYC_PLACE)
		var ents: Array = logs.get("entries", []) as Array
		if int(logs.get("found_count", 0)) != 1 or ents.is_empty() or not str((ents[0] as Dictionary).get("text", "")).contains("drinks whatever runs through it"):
			return "JournalService missing calder_what_runs_through_it prose: %s" % str(logs)
	return ""


func _run_batch(seed_val: int) -> Dictionary:
	var rerr := _reset_db()
	if not rerr.is_empty():
		return {"ok": false, "err": rerr}
	_open_hoods(["hood:new-york:chinatown", "hood:new-york:dumbo", "hood:new-york:midtown", "hood:new-york:coney-island"])
	_seed_party([40, 40], [{"dex": 92, "caught_area_id": "hood:new-york:midtown"}, {"dex": 506, "caught_area_id": "hood:new-york:coney-island"}])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var h := 2166136261
	var bands := ["dawn", "day", "dusk", "night"]
	var lanterns := _sign_tiles("hood:new-york:chinatown", LANTERNS)
	var cranks := _sign_tiles("hood:new-york:dumbo", CRANKS)
	for t in range(BATCH_TRIALS):
		var op := rng.randi_range(0, 3)
		var tag := 0
		match op:
			0:
				DB.upsert_quest_state("nyc_main_chinatown", "active", 0, "{}", 1, 0)
				var li := rng.randi_range(0, 4)
				var r := QuestEngineRef.on_interact_sign(DB, "hood:new-york:chinatown", lanterns[li], {"place_id": NYC_PLACE, "game_day": 1})
				if bool(r.get("reset", false)) != (li != 0):
					return {"ok": false, "err": "t=%d lantern li=%d" % [t, li]}
				tag = li
			1:
				DB.upsert_quest_state("nyc_main_dumbo", "active", 0, "{}", 1, 0)
				var ci := rng.randi_range(0, 2)
				var r := QuestEngineRef.on_interact_sign(DB, "hood:new-york:dumbo", cranks[ci], {"place_id": NYC_PLACE, "game_day": 1})
				if bool(r.get("reset", false)) != (ci != 0):
					return {"ok": false, "err": "t=%d crank ci=%d" % [t, ci]}
				tag = 10 + ci
			2:
				var bi := rng.randi_range(0, 3)
				DB.upsert_quest_state("nyc_main_midtown", "active", 0, "{}", 1, 0)
				var r := QuestEngineRef.on_talk_npc(DB, "nyc_sw_priya", {"place_id": NYC_PLACE, "game_day": 1, "time_band": bands[bi], "species_lookup": Callable(self, "_fake_species")})
				if bool(r.get("completed", false)) != (bi == 3):
					return {"ok": false, "err": "t=%d midtown band=%s" % [t, bands[bi]]}
				tag = 20 + bi
			3:
				var req := (QuestEngineRef.get_quest_def("nyc_side_lost_and_found").get("requires", []) as Array)
				var ok_req := QuestEngineRef.check_requires(DB, req, {"place_id": NYC_PLACE})
				if ok_req:
					return {"ok": false, "err": "t=%d lost_and_found should stay locked" % t}
				tag = 30
		h = int(((h ^ (op * 37 + tag + t)) * 16777619) & 0x7FFFFFFF)
	return {"ok": true, "hash": h, "trials": BATCH_TRIALS}


func run_test() -> bool:
	for fn in [
		Callable(self, "_check_all_8_main_quests_camp_growth_and_spread"),
		Callable(self, "_check_sides_bicycle_lore_and_haunts"),
		Callable(self, "_check_unwalked_corner"),
		Callable(self, "_check_lamp_quests"),
		Callable(self, "_check_truth_night_grid_failed_both_orders"),
	]:
		var err: String = str(fn.call())
		if not err.is_empty():
			push_error("FAIL [new_york_quests_flow_test]: " + err)
			_cleanup_test_db()
			return false
	var b1 := _run_batch(BATCH_SEED)
	var b2 := _run_batch(BATCH_SEED)
	_cleanup_test_db()
	if not bool(b1.get("ok", false)) or not bool(b2.get("ok", false)) or int(b1.get("hash", -1)) != int(b2.get("hash", -2)):
		push_error("FAIL [new_york_quests_flow_test]: batch failed %s / %s" % [str(b1), str(b2)])
		return false
	print("NYC_QUESTS_FLOW_BATCH seed=%d trials=%d hash=%d" % [BATCH_SEED, BATCH_TRIALS, int(b1["hash"])])
	return true
