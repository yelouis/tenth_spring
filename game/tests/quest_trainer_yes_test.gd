extends Node

## game/tests/quest_trainer_yes_test.gd — Real-Key Quest Trainer Yes/No Prompt Regression Test (Item 167 / M228 / F159)
## Drives MapView (Dupont Circle outdoor trainer) and InteriorView (Lincoln Memorial B1 indoor trainer)
## using real InputEventKey presses through the viewport (F137) under user://test/item167/.

const MapViewPacked := preload("res://world/map_view.tscn")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const BuildsRef := preload("res://battle/builds.gd")
const CaricatureWalkerGridRef := preload("res://world/caricature/caricature_walker_grid.gd")

const TEST_PROFILE_DIR := "user://test/item167"
const TEST_DB_PATH := "user://test/item167/tenth_spring.db"
const TEST_DB_TMP := "user://test/item167/tenth_spring.db.tmp"


static func _fake_species(dex: int) -> Dictionary:
	return {
		"dex": dex,
		"types": ["fighting"] if dex == 447 else ["normal"],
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
		"power": 40,
		"accuracy": 100,
		"pp": 35,
		"priority": 0,
		"type": "normal",
		"damage_class": "physical",
		"target": "normal",
		"flags": ["contact"],
	}


func _fail(tag: String, msg: String) -> bool:
	push_error("FAIL [quest_trainer_yes:%s]: %s" % [tag, msg])
	return false


func _cleanup_db_files() -> void:
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_DB_TMP]:
		var abs_p := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)


func _cleanup(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_db_files()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _reset_db(open_lincoln: bool = false) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_PROFILE_DIR))
	_cleanup_db_files()
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:washington-dc")
	DB.upsert_neighbourhood_state("hood:washington-dc:dupont-circle", "city:washington-dc", 2, "pick", 1)
	if open_lincoln:
		for fin_aid in [
			"hood:washington-dc:national-mall",
			"hood:washington-dc:tidal-basin",
			"hood:washington-dc:capitol-hill",
			"hood:washington-dc:union-station",
			"hood:washington-dc:georgetown",
		]:
			DB.upsert_neighbourhood_state(fin_aid, "city:washington-dc", 3, "pick", 1)
		DB.upsert_neighbourhood_state("hood:washington-dc:lincoln-memorial", "city:washington-dc", 2, "finale", 1)
	QuestEngineRef.set_quests_dir_override("")
	QuestEngineRef.set_lore_dir_override("")
	QuestEngineRef.clear_cache()
	_seed_party([20, 20, 20])


func _seed_party(levels: Array[int]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 167001
	var uids: Array[String] = []
	for i in range(levels.size()):
		var dex := 396 if i == 0 else (506 if i == 1 else 447)
		var mon := PokemonRef.generate_wild(dex, levels[i], rng, {
			"uid": "q167_p_%d" % i,
			"species_data": _fake_species(dex),
		})
		mon.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}] as Array[Dictionary]
		DB.save_pokemon_instance(mon)
		uids.append(mon.uid)
	DB.set_party_slots(uids)


func _tap_key(kc: Key) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var down := InputEventKey.new()
	down.keycode = kc
	down.physical_keycode = kc
	down.pressed = true
	down.echo = false
	vp.push_input(down)
	var up := InputEventKey.new()
	up.keycode = kc
	up.physical_keycode = kc
	up.pressed = false
	up.echo = false
	vp.push_input(up)


func _open_outdoor_dupont(clock_minutes: int) -> Node:
	_reset_db(false)
	DB.upsert_quest_state("dc_main_dupont_circle", "active", 0, "{}", 1, 0)
	var mv: Node = MapViewPacked.instantiate()
	add_child(mv)
	mv.call("load_place", "city:washington-dc", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 167101
	mv.call("set_encounter_rng_for_test", rng, Callable(self, "_fake_species"), Callable(self, "_fake_move"))
	mv.call("enable_walk_mode", "hood:washington-dc:dupont-circle", Vector2i(64, 69), "N")
	var clk = mv.call("get_world_clock")
	if clk != null:
		clk.call("set_running", false)
		clk.call("set_minutes", clock_minutes, false)
	return mv


func _drive_talk_to_prompt(view: Node, tag: String) -> Dictionary:
	var w: PlayerWalker = view.call("get_player_walker") as PlayerWalker
	if w == null or not w.input_enabled or not w.live_input_enabled:
		return {"ok": false, "err": "walker input not live/enabled (%s)" % tag}
	_tap_key(KEY_ENTER)
	var dlg: Control = view.call("get_dialogue_box") as Control
	if dlg == null or not bool(dlg.call("is_open")):
		return {"ok": false, "err": "Enter did not open trainer dialogue (%s)" % tag}
	var guard := 0
	while bool(dlg.call("is_open")) and guard < 16:
		_tap_key(KEY_ENTER)
		guard += 1
	if bool(dlg.call("is_open")):
		return {"ok": false, "err": "dialogue did not close after Enter presses (%s)" % tag}
	var pr: Control = view.call("get_trainer_battle_prompt") as Control
	if pr == null or not bool(pr.call("is_open")):
		return {"ok": false, "err": "trainer Yes/No prompt did not open after dialogue (%s)" % tag}
	if int(pr.call("get_selected_index")) != 0:
		return {"ok": false, "err": "trainer prompt did not default to Yes (%s)" % tag}
	return {"ok": true, "prompt": pr, "dialogue": dlg}


func _case_outdoor_yes() -> bool:
	var mv := _open_outdoor_dupont(720)
	var w: PlayerWalker = mv.call("get_player_walker") as PlayerWalker
	var comp: Dictionary = mv._caricature_compiled_by_area.get("hood:washington-dc:dupont-circle", {}) as Dictionary
	var local_pos := CaricatureWalkerGridRef.global_to_local(comp, w.grid_pos.x, w.grid_pos.y)
	if local_pos != Vector2i(64, 69) or w.facing != "N":
		_cleanup([mv])
		return _fail("outdoor_yes", "walker placement mismatch: local=%s facing=%s" % [str(local_pos), w.facing])
	var received: Array[Dictionary] = []
	mv.connect("trainer_battle_requested", func(p: Dictionary) -> void:
		received.append(p.duplicate(true))
	)
	var prep := _drive_talk_to_prompt(mv, "outdoor_yes")
	if not bool(prep.get("ok", false)):
		_cleanup([mv])
		return _fail("outdoor_yes", str(prep.get("err", "")))
	_tap_key(KEY_ENTER)
	if received.size() != 1:
		_cleanup([mv])
		return _fail("outdoor_yes", "expected trainer_battle_requested count 1, got %d" % received.size())
	var payload: Dictionary = received[0]
	if str(payload.get("trainer_npc_id", "")) != "dc_keeper_elias":
		_cleanup([mv])
		return _fail("outdoor_yes", "unexpected trainer_npc_id: %s" % str(payload.get("trainer_npc_id", "")))
	var enemies: Array = payload.get("enemy_instances", []) as Array
	var dexes: Array[int] = []
	for e_v in enemies:
		if e_v is Object:
			dexes.append(int((e_v as Object).get("dex")))
	var cdir := str((payload.get("engine_opts", {}) as Dictionary).get("cache_dir", ""))
	var exp_dexes: Array[int] = [
		BuildsRef.evolve_dex_for_level(396, 16, 0, cdir),
		BuildsRef.evolve_dex_for_level(506, 16, 0, cdir),
	]
	if dexes != exp_dexes:
		_cleanup([mv])
		return _fail("outdoor_yes", "expected team dexes %s, got %s" % [str(exp_dexes), str(dexes)])
	_cleanup([mv])
	return true


func _case_indoor_yes() -> bool:
	_reset_db(true)
	DB.upsert_quest_state("dc_main_lincoln_memorial", "active", 0, "{}", 1, 0)
	var iv := InteriorViewScript.new()
	add_child(iv)
	iv.load_interior("dc:lincoln-memorial", 1, "", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 167201
	iv.set_encounter_rng_for_test(rng, Callable(self, "_fake_species"), Callable(self, "_fake_move"))
	iv.enable_walking(
		Vector2i(10, 8),
		"E",
		{"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:lincoln-memorial"},
		null,
		DB
	)
	var clk = iv.get_world_clock()
	if clk != null:
		clk.set_running(false)
		clk.set_minutes(720, false)
	var w := iv.get_player_walker()
	if w == null or w.grid_pos != Vector2i(10, 8) or w.facing != "E":
		_cleanup([iv])
		return _fail("indoor_yes", "indoor walker placement mismatch: pos=%s facing=%s" % [str(w.grid_pos if w != null else Vector2i(-1, -1)), w.facing if w != null else ""])
	var received: Array[Dictionary] = []
	iv.trainer_battle_requested.connect(func(p: Dictionary) -> void:
		received.append(p.duplicate(true))
	)
	var prep := _drive_talk_to_prompt(iv, "indoor_yes")
	if not bool(prep.get("ok", false)):
		_cleanup([iv])
		return _fail("indoor_yes", str(prep.get("err", "")))
	_tap_key(KEY_ENTER)
	if received.size() != 1:
		_cleanup([iv])
		return _fail("indoor_yes", "expected trainer_battle_requested count 1, got %d" % received.size())
	var payload: Dictionary = received[0]
	var eopts: Dictionary = payload.get("engine_opts", {}) as Dictionary
	if str(payload.get("trainer_npc_id", "")) != "npc_lincoln_b1_trainer_1" or int(payload.get("party_limit", -1)) != 1 or int(eopts.get("party_limit", -1)) != 1:
		_cleanup([iv])
		return _fail("indoor_yes", "indoor trainer payload mismatch: npc=%s limit=%s eopts_limit=%s" % [
			str(payload.get("trainer_npc_id", "")), str(payload.get("party_limit", -1)), str(eopts.get("party_limit", -1))
		])
	var enemies: Array = payload.get("enemy_instances", []) as Array
	var dexes: Array[int] = []
	for e_v in enemies:
		if e_v is Object:
			dexes.append(int((e_v as Object).get("dex")))
	if dexes != [447]:
		_cleanup([iv])
		return _fail("indoor_yes", "expected indoor keeper team [447], got %s" % str(dexes))
	_cleanup([iv])
	return true


func _case_night_and_day() -> bool:
	for pair in [[1320, true, "night_2200"], [720, false, "day_1200"]]:
		var mins: int = int(pair[0])
		var exp_night: bool = bool(pair[1])
		var tag: String = str(pair[2])
		var mv := _open_outdoor_dupont(mins)
		var received: Array[Dictionary] = []
		mv.connect("trainer_battle_requested", func(p: Dictionary) -> void:
			received.append(p.duplicate(true))
		)
		var prep := _drive_talk_to_prompt(mv, tag)
		if not bool(prep.get("ok", false)):
			_cleanup([mv])
			return _fail(tag, str(prep.get("err", "")))
		_tap_key(KEY_ENTER)
		if received.size() != 1:
			_cleanup([mv])
			return _fail(tag, "expected trainer_battle_requested count 1 at %d min, got %d" % [mins, received.size()])
		var eopts: Dictionary = received[0].get("engine_opts", {}) as Dictionary
		if not eopts.has("is_night") or bool(eopts["is_night"]) != exp_night:
			_cleanup([mv])
			return _fail(tag, "expected engine_opts.is_night=%s at %d min, got %s" % [str(exp_night), mins, str(eopts.get("is_night", null))])
		_cleanup([mv])
	return true


func _case_decline_no() -> bool:
	var mv := _open_outdoor_dupont(720)
	var qdef := QuestEngineRef.get_quest_def("dc_main_dupont_circle")
	var steps: Array = qdef.get("steps", []) as Array
	var dlines: Array = (steps[0] as Dictionary).get("decline_lines", []) as Array if not steps.is_empty() else []
	var expected_decline := str(dlines[0]).strip_edges() if not dlines.is_empty() else ""
	if expected_decline.is_empty():
		_cleanup([mv])
		return _fail("decline_no", "missing decline_lines in main_dupont_circle.json")
	var received: Array[Dictionary] = []
	mv.connect("trainer_battle_requested", func(p: Dictionary) -> void:
		received.append(p.duplicate(true))
	)
	var prep := _drive_talk_to_prompt(mv, "decline_no")
	if not bool(prep.get("ok", false)):
		_cleanup([mv])
		return _fail("decline_no", str(prep.get("err", "")))
	var pr: Control = prep["prompt"] as Control
	var dlg: Control = prep["dialogue"] as Control
	_tap_key(KEY_DOWN)
	if int(pr.call("get_selected_index")) != 1:
		_cleanup([mv])
		return _fail("decline_no", "KEY_DOWN did not move trainer prompt selection to No")
	_tap_key(KEY_ENTER)
	if not received.is_empty():
		_cleanup([mv])
		return _fail("decline_no", "declining with No fired %d battle signals" % received.size())
	if bool(pr.call("is_open")):
		_cleanup([mv])
		return _fail("decline_no", "trainer prompt stayed open after selecting No")
	if not bool(dlg.call("is_open")) or str(dlg.call("current_text")).strip_edges() != expected_decline:
		_cleanup([mv])
		return _fail("decline_no", "decline dialogue mismatch: open=%s text='%s' expected='%s'" % [
			str(dlg.call("is_open")), str(dlg.call("current_text")), expected_decline
		])
	_cleanup([mv])
	return true


func run_test() -> bool:
	var ok_out := _case_outdoor_yes()
	var ok_in := _case_indoor_yes()
	var ok_tod := _case_night_and_day()
	var ok_no := _case_decline_no()
	var ok := ok_out and ok_in and ok_tod and ok_no
	if ok:
		print("[PASS] quest_trainer_yes_test (outdoor_yes, indoor_yes, night_2200, day_1200, decline_no)")
	return ok
