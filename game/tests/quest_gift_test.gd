extends Node

## game/tests/quest_gift_test.gd — Item 210 (M272) Quest Pokemon Gift Tests
## Contract: docs/agent_execution_guide.md §3.18; docs/design_interiors_and_quests.md §5.6.

const QuestEngineRef := preload("res://quests/quest_engine.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const LevelRuleRef := preload("res://encounters/level_rule.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")

const TEST_DB_PATH := "user://test/quest_gift_test.db"
const TEST_DB_TMP := "user://test/quest_gift_test.db.tmp"
const TEST_QUESTS_DIR := "user://test/quest_gift_quests"
const TEST_CACHE_DIR := "user://test/quest_gift_cache"


func _fail(msg: String) -> bool:
	push_error("FAIL [quest_gift_test]: " + msg)
	return false


func _remove_dir_recursive(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	d.list_dir_begin()
	var name := d.get_next()
	while not name.is_empty():
		if not name.begins_with("."):
			var full := abs_dir.path_join(name)
			if d.current_is_dir():
				_remove_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		name = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _cleanup() -> void:
	QuestEngineRef.set_quests_dir_override("")
	QuestEngineRef.clear_cache()
	AssetDBRef.clear_memory_cache()
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_DB_TMP]:
		var abs_p := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
	_remove_dir_recursive(ProjectSettings.globalize_path(TEST_QUESTS_DIR))
	_remove_dir_recursive(ProjectSettings.globalize_path(TEST_CACHE_DIR))
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _reset_db(seed_starter: bool = true) -> void:
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_DB_TMP]:
		var abs_p := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:washington-dc")
	if seed_starter:
		var m := PokemonRef.generate_wild(140, 20, null, {"uid": "seed_lead", "species_data": _species_stub(140), "cache_dir": TEST_CACHE_DIR})
		m.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}]
		DB.save_pokemon_instance(m)
		DB.set_party_slots(["seed_lead"])


static func _species_stub(dex: int) -> Dictionary:
	var gr := -1 if dex == 132 else (8 if dex == 124 else 1)
	return {
		"dex": dex,
		"types": ["rock", "water"] if dex == 140 else ["normal"],
		"base_stats": {"hp": 45, "atk": 80, "def": 90, "spa": 55, "spd": 45, "spe": 55},
		"abilities": [33, 4],
		"hidden_ability_id": 133,
		"base_exp": 71,
		"growth_rate_id": 4,
		"base_happiness": 70,
		"gender_rate": gr,
	}


func _write_json(user_path: String, doc: Variant) -> bool:
	var abs_p := ProjectSettings.globalize_path(user_path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(user_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(doc, "  "))
	f.close()
	return true


func _write_fixture_quests(gift_entry: Dictionary = {"dex": 140}) -> bool:
	var data_dir := ProjectSettings.globalize_path(TEST_CACHE_DIR.path_join("data"))
	DirAccess.make_dir_recursive_absolute(data_dir)
	var sp_doc := {
		"species": {
			"140": _species_stub(140),
			"132": _species_stub(132),
			"124": _species_stub(124),
		},
		"mega_forms": {},
		"gender_forms": {},
	}
	if not _write_json(TEST_CACHE_DIR.path_join("data/species.json"), sp_doc):
		return false
	if not _write_json(TEST_CACHE_DIR.path_join("data/learnsets.json"), {"140": [], "132": [], "124": []}):
		return false
	var q1 := {
		"id": "gift_fossil_test",
		"place_id": "city:washington-dc",
		"kind": "side",
		"title": "The Stone Shell",
		"giver_npc": "npc_fossil_giver",
		"giver_name": "Curator Lin",
		"area_id": "hood:washington-dc:national-mall",
		"summary": "Restore the ancient fossil.",
		"start_trigger": "talk_npc",
		"start_lines": ["Bring back word when the shelf is ready."],
		"reminder_lines": ["Almost ready."],
		"completed_lines": ["Look after it well."],
		"steps": [
			{
				"trigger": "talk_npc",
				"npc_id": "npc_fossil_giver",
				"area_id": "hood:washington-dc:national-mall",
				"advance_lines": ["The stone woke cleanly."],
			}
		],
		"rewards": {
			"pokemon": [gift_entry],
			"reward_lines": ["It came straight from the lab bench."],
		},
	}
	var q2 := {
		"id": "gift_genderless_test",
		"place_id": "city:washington-dc",
		"kind": "side",
		"title": "Genderless Sample",
		"giver_npc": "npc_genderless",
		"giver_name": "Analyst Cho",
		"area_id": "hood:washington-dc:national-mall",
		"start_trigger": "talk_npc",
		"start_lines": ["Ready when you are."],
		"steps": [
			{"trigger": "talk_npc", "npc_id": "npc_genderless", "advance_lines": ["Take this sample."]}
		],
		"rewards": {"pokemon": [{"dex": 132, "level": 18}], "reward_lines": ["Catalogued."]},
	}
	if not _write_json(TEST_QUESTS_DIR.path_join("washington-dc/gift_fossil_test.json"), q1):
		return false
	if not _write_json(TEST_QUESTS_DIR.path_join("washington-dc/gift_genderless_test.json"), q2):
		return false
	QuestEngineRef.set_quests_dir_override(TEST_QUESTS_DIR)
	QuestEngineRef.clear_cache()
	AssetDBRef.clear_memory_cache()
	return true


func _resolve_cache_dir() -> String:
	if not AssetDBRef.species(140, "", AssetDBRef.DEFAULT_CACHE_DIR).is_empty():
		return AssetDBRef.DEFAULT_CACHE_DIR
	return TEST_CACHE_DIR


func _ctx(cdir: String, day: int = 5) -> Dictionary:
	return {
		"place_id": "city:washington-dc",
		"area_id": "hood:washington-dc:national-mall",
		"game_day": day,
		"cache_dir": cdir,
	}


func _fill_party(count: int, cdir: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21000
	var uids: Array[String] = []
	for slot in range(count):
		var m := PokemonRef.generate_wild(140, 10, rng, {"uid": "fill_p_%d" % slot, "species_data": _species_stub(140), "cache_dir": cdir})
		m.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}]
		DB.save_pokemon_instance(m)
		uids.append(m.uid)
	DB.set_party_slots(uids)


func _fill_all_boxes(cdir: String) -> String:
	var first_uid := ""
	var rng := RandomNumberGenerator.new()
	rng.seed = 21099
	var template := PokemonRef.generate_wild(140, 10, rng, {"uid": "box_tpl", "species_data": _species_stub(140), "cache_dir": cdir})
	template.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}]
	DB.begin_transaction()
	for bi in range(18):
		for bs in range(30):
			var row: Dictionary = template.to_db_row()
			var uid := "fill_b_%d_%d" % [bi, bs]
			if first_uid.is_empty():
				first_uid = uid
			row["uid"] = uid
			row["location"] = "pc_box"
			row["box_index"] = bi
			row["box_slot"] = bs
			DB.save_pokemon_instance(row)
	DB.commit_transaction()
	return first_uid


func _mon_signature(m: Object) -> String:
	return JSON.stringify({
		"uid": str(m.get("uid")),
		"dex": int(m.get("dex")),
		"level": int(m.get("level")),
		"ivs": m.get("ivs"),
		"nature": int(m.get("original_nature")),
		"gender": int(m.get("gender")),
		"is_shiny": bool(m.get("is_shiny")),
		"ability_id": int(m.get("ability_id")),
		"personality_bit": int(m.get("personality_bit")),
		"ball_item_id": int(m.get("ball_item_id")),
		"exp": int(m.get("exp")),
	})


func run_test() -> bool:
	_cleanup()
	if not _write_fixture_quests({"dex": 140}):
		_cleanup()
		return _fail("failed to write fixture quests/cache")
	var cdir := _resolve_cache_dir()

	# (a, falsifying) Completing quest puts #140 at level T in the party and says catch line after reward_lines
	_reset_db(true)
	var expected_t := LevelRuleRef.trainer_level_for_db(DB)
	var ctx := _ctx(cdir, 5)
	var s0 := QuestEngineRef.on_talk_npc(DB, "npc_fossil_giver", ctx)
	if not bool(s0.get("started", false)):
		_cleanup()
		return _fail("(a): expected quest start on first talk")
	var s1 := QuestEngineRef.on_talk_npc(DB, "npc_fossil_giver", ctx)
	if not bool(s1.get("completed", false)):
		_cleanup()
		return _fail("(a): expected quest completion on second talk: %s" % str(s1))
	var party_a := DB.get_party()
	if party_a.size() != 2:
		_cleanup()
		return _fail("(a): expected party size 2 after gift, got %d" % party_a.size())
	var gift_a: Object = party_a[1] as Object
	if int(gift_a.get("dex")) != 140 or int(gift_a.get("level")) != expected_t or int(gift_a.get("ball_item_id")) != 4:
		_cleanup()
		return _fail("(a): gift mismatch dex=%d lv=%d(exp=%d) ball=%d" % [
			int(gift_a.get("dex")), int(gift_a.get("level")), expected_t, int(gift_a.get("ball_item_id"))
		])
	var lines_a: Array = s1.get("lines", []) as Array
	var rw_idx := lines_a.find("It came straight from the lab bench.")
	var join_idx := lines_a.find("{species:140} joined your party!")
	if rw_idx < 0 or join_idx <= rw_idx:
		_cleanup()
		return _fail("(a): expected '{species:140} joined your party!' after reward_lines, got %s" % str(lines_a))

	# (b) With full party (6), gift goes to first PC box with room and says Box 1 line
	_reset_db(false)
	_fill_party(6, cdir)
	var ctx_b := _ctx(cdir, 5)
	QuestEngineRef.on_talk_npc(DB, "npc_fossil_giver", ctx_b)
	var s1_b := QuestEngineRef.on_talk_npc(DB, "npc_fossil_giver", ctx_b)
	if not bool(s1_b.get("completed", false)) or DB.get_party().size() != 6:
		_cleanup()
		return _fail("(b): full party gift did not complete cleanly: %s" % str(s1_b))
	var box0 := DB.get_pc_box(0)
	if box0.size() != 1 or int((box0[0] as Object).get("dex")) != 140:
		_cleanup()
		return _fail("(b): expected #140 in Box 1, got box0=%s" % str(box0))
	var lines_b: Array = s1_b.get("lines", []) as Array
	if not lines_b.has("{species:140} was sent to Box 1!"):
		_cleanup()
		return _fail("(b): missing Box 1 message in lines=%s" % str(lines_b))

	# (c) Full party + all 540 box slots full: stays active on last step, refuses; completes once room is made
	_reset_db(false)
	_fill_party(6, cdir)
	var box0_first_uid := _fill_all_boxes(cdir)
	var ctx_c := _ctx(cdir, 7)
	QuestEngineRef.on_talk_npc(DB, "npc_fossil_giver", ctx_c)
	var s1_c := QuestEngineRef.on_talk_npc(DB, "npc_fossil_giver", ctx_c)
	var st_c := QuestEngineRef.get_quest_status(DB, "gift_fossil_test", ctx_c)
	var lines_c: Array = s1_c.get("lines", []) as Array
	if bool(s1_c.get("completed", true)) or str(st_c.get("status", "")) != "active" or int(st_c.get("step_index", -1)) != 0:
		_cleanup()
		return _fail("(c): quest should stay active on last step when party+PC full: res=%s st=%s" % [str(s1_c), str(st_c)])
	if lines_c != ["Your party and PC are full. Make room, then come back."]:
		_cleanup()
		return _fail("(c): unexpected full storage line=%s" % str(lines_c))
	if not DB.delete_pokemon_instance(box0_first_uid):
		_cleanup()
		return _fail("(c): failed to free 1 PC box slot")
	var s2_c := QuestEngineRef.on_talk_npc(DB, "npc_fossil_giver", ctx_c)
	var st_c2 := QuestEngineRef.get_quest_status(DB, "gift_fossil_test", ctx_c)
	if not bool(s2_c.get("completed", false)) or str(st_c2.get("status", "")) != "completed":
		_cleanup()
		return _fail("(c): expected completion after making room: res=%s st=%s" % [str(s2_c), str(st_c2)])
	var lines_c2: Array = s2_c.get("lines", []) as Array
	if not lines_c2.has("{species:140} was sent to Box 1!"):
		_cleanup()
		return _fail("(c): expected Box 1 line after freeing slot 0, got %s" % str(lines_c2))

	# (d) Valid species gender (including genderless -1) and two runs give the identical Pokemon
	var sig_run1 := _mon_signature(gift_a)
	var sp140 := AssetDBRef.species(140, "", cdir)
	var gr140 := int(sp140.get("gender_rate", 1))
	var g140 := int(gift_a.get("gender"))
	var valid_g := (g140 == 0) if gr140 < 0 else ((g140 == 1) if gr140 == 0 else ((g140 == 2) if gr140 >= 8 else (g140 == 1 or g140 == 2)))
	if not valid_g:
		_cleanup()
		return _fail("(d): invalid gender %d for #140 (gender_rate=%d)" % [g140, gr140])

	_reset_db(true)
	QuestEngineRef.on_talk_npc(DB, "npc_fossil_giver", _ctx(cdir, 5))
	QuestEngineRef.on_talk_npc(DB, "npc_fossil_giver", _ctx(cdir, 5))
	var sig_run2 := _mon_signature(DB.get_party()[1] as Object)
	if sig_run1 != sig_run2:
		_cleanup()
		return _fail("(d): two runs produced different Pokemon: run1=%s vs run2=%s" % [sig_run1, sig_run2])

	QuestEngineRef.on_talk_npc(DB, "npc_genderless", _ctx(TEST_CACHE_DIR, 5))
	QuestEngineRef.on_talk_npc(DB, "npc_genderless", _ctx(TEST_CACHE_DIR, 5))
	var gless_mon := DB.get_party()[2] as Object
	if int(gless_mon.get("dex")) != 132 or int(gless_mon.get("level")) != 18 or int(gless_mon.get("gender")) != 0:
		_cleanup()
		return _fail("(d): genderless/custom level check failed: dex=%d lv=%d gender=%d" % [
			int(gless_mon.get("dex")), int(gless_mon.get("level")), int(gless_mon.get("gender"))
		])

	print("[QUEST GIFT TEST OK] a_party_t=PASS b_box_overflow=PASS c_full_block_and_resume=PASS d_gender_and_determinism=PASS")
	_cleanup()
	return true
