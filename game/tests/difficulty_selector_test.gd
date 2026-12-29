extends Node

# difficulty_selector_test.gd — New Game & Home Hub Difficulty Selector Verification (Item 249)
# Covers the question a new journey asks, the row in Home's menu, persistence, and end-to-end propagation into BattleEngine & Weariness.
# The windows and the mouse: first_screens_test.gd and home_room_test.gd (Decision 170).

const HomeHubScene := preload("res://scenes/home_hub.tscn")
const OpeningScreenRef := preload("res://ui/opening_screen.gd")
const DifficultyListRef := preload("res://ui/difficulty_list.gd")
const BattleEngineRef := preload("res://battle/battle_engine.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")

const TEST_DB_PATH := "user://test/difficulty_selector_test.db"
const TEST_TMP_PATH := "user://test/difficulty_selector_test.db.tmp"
const EMPTY_CACHE_DIR := "user://__item249_empty_cache__"


func _cleanup_file(path: String) -> void:
	for suf in ["", "-wal", "-shm", ".tmp"]:
		var p := path + str(suf)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _cleanup() -> void:
	DB.close()
	_cleanup_file(TEST_DB_PATH)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _send_key(node: Node, keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	ev.echo = false
	node._unhandled_input(ev)


func _synth_species(dex: int) -> Dictionary:
	return {
		"dex": dex,
		"pokemon_id": dex,
		"base_stats": {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80},
		"types": ["normal"],
		"abilities": [35],
		"catch_rate": 45,
		"weight_hg": 300,
		"base_exp": 120,
		"growth_rate_id": 2,
		"gender_rate": 4,
		"base_happiness": 70,
	}


func _synth_move(mid: int) -> Dictionary:
	return {
		"id": mid,
		"effect_type": "Move",
		"type": "normal",
		"damage_class": "physical",
		"power": 40,
		"accuracy": 100,
		"pp": 35,
		"priority": 0,
		"target": "normal",
		"flags": ["contact", "protect", "mirror"],
		"meta": {"crit_rate": 0},
	}


func _make_mon(uid: String, dex: int, lv: int) -> Object:
	var rng := RandomNumberGenerator.new()
	rng.seed = 24900 + dex + lv
	return PokemonRef.generate_wild(dex, lv, rng, {
		"uid": uid,
		"species_data": _synth_species(dex),
		"move_lookup": Callable(self, "_synth_move"),
		"moves": [33],
		"nature": 0,
		"stamina": 100,
		"cache_dir": EMPTY_CACHE_DIR,
	})


func _press_all(node: Node, keys: Array) -> void:
	for k in keys:
		_send_key(node, k)


## A new journey asks once, after the walker; what was picked is saved with the walker, never before.
func _case_a_new_journey_asks() -> String:
	_cleanup()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	if str(DB.get_battle_settings().get("difficulty", "")) != "standard":
		return "(a): a new save should be 'standard', is '%s'" % str(DB.get_battle_settings().get("difficulty", ""))
	var sv := SubViewport.new()
	sv.size = Vector2i(960, 640)
	add_child(sv)
	var scr := OpeningScreenRef.new()
	sv.add_child(scr)
	scr.open(EMPTY_CACHE_DIR, true)
	var got: Array = []
	scr.finished.connect(func(idx: int, id: String): got.append([idx, id]))
	_press_all(scr, [KEY_ESCAPE, KEY_RIGHT, KEY_ENTER])
	if str(scr.get_stage()) != "hard" or not got.is_empty():
		sv.free()
		return "(a): the difficulty should be asked after the walker (stage %s, %s)" % [str(scr.get_stage()), str(got)]
	for b in scr.find_children("Choice_*", "Button", true, false):
		if (b as Button).focus_mode != Control.FOCUS_NONE:
			sv.free()
			return "(a): the rows must use FOCUS_NONE (F137)"
	_press_all(scr, [KEY_DOWN, KEY_DOWN, KEY_ENTER])
	sv.free()
	if got != [[1, "hardcore"]]:
		return "(a): the walker and the difficulty should be handed on together, got %s" % str(got)
	return ""


func _case_b_home_menu_and_relaunch() -> String:
	var hub: Control = HomeHubScene.instantiate()
	add_child(hub)
	hub.call("open_menu")
	_press_all(hub, [KEY_UP])                       # up from the top is the last row
	if str((hub.call("get_focused_button") as Node).name) != "DifficultyButton" or not str(hub.call("get_help_text")).contains("STANDARD"):
		var said := str(hub.call("get_help_text"))
		hub.free()
		return "(b): the last row should be DIFFICULTY and say which one is on ('%s')" % said
	_press_all(hub, [KEY_ENTER, KEY_DOWN, KEY_X])
	if hub.call("get_difficulty_list") != null or not bool(hub.call("is_menu_open")) or str(DB.get_battle_settings().get("difficulty", "")) != "standard":
		hub.free()
		return "(b): X should leave the list for the menu and change nothing"
	_press_all(hub, [KEY_ENTER, KEY_DOWN, KEY_ENTER])
	var line := str(hub.call("get_help_text"))
	var open_still: bool = hub.call("get_difficulty_list") != null
	hub.free()
	if open_still or not line.contains("CHALLENGING") or str(DB.get_battle_settings().get("difficulty", "")) != "challenging":
		return "(b): the second row should be saved and said ('%s', '%s')" % [line, str(DB.get_battle_settings().get("difficulty", ""))]
	DB.close()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	if str(DB.get_battle_settings().get("difficulty", "")) != "challenging":
		return "(b): challenging did not survive a relaunch"
	hub = HomeHubScene.instantiate()
	add_child(hub)
	var now := str(hub.call("get_selected_difficulty"))
	hub.free()
	return "" if now == "challenging" else "(b): after a relaunch Home says '%s'" % now


func _case_c_battle_engine_propagation() -> String:
	var hub: Control = HomeHubScene.instantiate()
	add_child(hub)
	var specs := [
		["standard", -1, "WILD", "BOSS_LEGENDARY", 96],
		["challenging", 3, "WILD", "TACTICAL", 96],
		["hardcore", 0, "BOSS_LEGENDARY", "TACTICAL", 94],
	]
	for row in specs:
		var diff_id: String = str(row[0])
		var exp_cap: int = int(row[1])
		var exp_wild_ai: String = str(row[2])
		var exp_alpha_ai: String = str(row[3])
		var exp_stamina_after: int = int(row[4])

		hub.call("set_difficulty", diff_id)
		var p_mon := _make_mon("p_%s" % diff_id, 25, 50)
		var w_mon := _make_mon("w_%s" % diff_id, 25, 50)
		DB.save_pokemon_instance(p_mon)
		DB.set_party_slot(0, p_mon.uid)

		var rng_w := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "all_chances": "never"})
		var eng_w: RefCounted = BattleEngineRef.new(rng_w, EMPTY_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))
		var res_w: Dictionary = eng_w.call("start_wild_battle_from_db", DB, w_mon, {"field_effects_enabled": 0, "seed": 24910})
		if not bool(res_w.get("ok", false)):
			hub.free()
			return "(c): wild battle start failed on %s" % diff_id
		var snap_w: Dictionary = res_w.get("snapshot", {})
		if int(snap_w.get("medicine_cap", -99)) != exp_cap or str(res_w.get("opponent_ai_tier", "")) != exp_wild_ai:
			hub.free()
			return "(c): %s wild got cap=%s ai=%s expected %d/%s" % [diff_id, str(snap_w.get("medicine_cap")), str(res_w.get("opponent_ai_tier")), exp_cap, exp_wild_ai]
		# Flee wild battle to commit stamina participation cost
		eng_w.call("submit_player_choice", "run")
		eng_w.call("commit_outcome_to_db", DB, {})
		var after_party: Array = DB.get_party()
		var after_stam: int = int((after_party[0] as Object).get("stamina")) if not after_party.is_empty() else -1
		if after_stam != exp_stamina_after:
			hub.free()
			return "(c): %s stamina after 1 battle=%d expected %d" % [diff_id, after_stam, exp_stamina_after]

		var rng_a := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "all_chances": "never"})
		var eng_a: RefCounted = BattleEngineRef.new(rng_a, EMPTY_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))
		var res_a: Dictionary = eng_a.call("start_wild_battle_from_db", DB, _make_mon("a_%s" % diff_id, 25, 50), {"alpha": true, "field_effects_enabled": 0, "seed": 24920})
		if str(res_a.get("opponent_ai_tier", "")) != exp_alpha_ai:
			hub.free()
			return "(c): %s alpha ai=%s expected %s" % [diff_id, str(res_a.get("opponent_ai_tier")), exp_alpha_ai]

	hub.free()
	return ""


func _case_d_text_hygiene() -> String:
	for row in DifficultyListRef.CHOICES:
		var low := (str(row[1]) + " " + str(row[2])).to_lower()
		for bad in ["phase", "battle_settings", "city:", "·", " ai"]:
			if low.contains(bad):
				return "(d): F101 meta/raw text '%s' found in '%s'" % [bad, low]
	return ""


func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		push_error("FAIL [difficulty_selector_test]: DB.assert_test_safe failed")
		return false
	var cases: Array[Array] = [
		["a_new_journey_asks", Callable(self, "_case_a_new_journey_asks")],
		["b_home_menu_and_relaunch", Callable(self, "_case_b_home_menu_and_relaunch")],
		["c_battle_engine_propagation", Callable(self, "_case_c_battle_engine_propagation")],
		["d_text_hygiene", Callable(self, "_case_d_text_hygiene")],
	]
	var status: Array[String] = []
	var failed := false
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if not err.is_empty():
			push_error("FAIL [difficulty_selector_test]: %s" % err)
			failed = true
			break
		status.append("%s=PASS" % str(pair[0]))
	_cleanup()
	if failed:
		return false
	print("[DIFFICULTY SELECTOR TEST OK] %s" % " ".join(status))
	return true
