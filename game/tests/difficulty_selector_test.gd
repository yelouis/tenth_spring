extends Node

# difficulty_selector_test.gd — New Game & Home Hub Difficulty Selector Verification (Item 249)
# Covers New Game selection, Home Hub cycling, keyboard & mouse input (F137), persistence,
# 960x640 layout fit, and end-to-end propagation into BattleEngine & Weariness.

const HomeHubScene := preload("res://scenes/home_hub.tscn")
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


func _case_a_new_game_ui_and_layout() -> String:
	_cleanup()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()

	var sv := SubViewport.new()
	sv.size = Vector2i(960, 640)
	add_child(sv)
	var fake_main := Node2D.new()
	sv.add_child(fake_main)
	var hub: Control = HomeHubScene.instantiate()
	fake_main.add_child(hub)

	var sp_panel := hub.get_node_or_null("UI/StarterPickPanel") as PanelContainer
	var b_std := hub.get_node_or_null("UI/StarterPickPanel/Margin/VBox/DifficultyButtons/DiffStandardButton") as Button
	var b_chl := hub.get_node_or_null("UI/StarterPickPanel/Margin/VBox/DifficultyButtons/DiffChallengingButton") as Button
	var b_hrc := hub.get_node_or_null("UI/StarterPickPanel/Margin/VBox/DifficultyButtons/DiffHardcoreButton") as Button
	var sum_lbl := hub.get_node_or_null("UI/StarterPickPanel/Margin/VBox/DifficultySummaryLabel") as Label
	if sp_panel == null or b_std == null or b_chl == null or b_hrc == null or sum_lbl == null:
		sv.queue_free()
		return "(a): missing New Game difficulty controls on StarterPickPanel"
	if b_std.focus_mode != Control.FOCUS_NONE or b_chl.focus_mode != Control.FOCUS_NONE or b_hrc.focus_mode != Control.FOCUS_NONE:
		sv.queue_free()
		return "(a): difficulty buttons must use FOCUS_NONE (F137)"
	if str(hub.call("get_selected_difficulty")) != "standard":
		sv.queue_free()
		return "(a): default difficulty expected 'standard', got '%s'" % str(hub.call("get_selected_difficulty"))

	var sp_w: float = sp_panel.offset_right - sp_panel.offset_left
	var sp_h: float = sp_panel.offset_bottom - sp_panel.offset_top
	var sp_min := sp_panel.get_combined_minimum_size()
	var sp_rect := Rect2(480.0 + sp_panel.offset_left, 320.0 + sp_panel.offset_top, sp_w, sp_h)
	if sp_rect.position.x < 0.0 or sp_rect.position.y < 0.0 or sp_rect.end.x > 960.0 or sp_rect.end.y > 640.0 \
		or sp_min.x > sp_w + 0.5 or sp_min.y > sp_h + 0.5:
		sv.queue_free()
		return "(a): StarterPickPanel overflows 960x640: rect=%s min=%s" % [str(sp_rect), str(sp_min)]

	# Pick Hardcore on New Game, then pick starter city and verify persistence + hub layout
	b_hrc.pressed.emit()
	if str(hub.call("get_selected_difficulty")) != "hardcore":
		sv.queue_free()
		return "(a): clicking Hardcore did not select hardcore"
	if str(DB.get_battle_settings().get("difficulty", "")) != "hardcore":
		sv.queue_free()
		return "(a): clicking Hardcore did not persist to battle_settings"
	if not bool(hub.call("choose_starter_city", "city:washington-dc")):
		sv.queue_free()
		return "(a): choose_starter_city failed"

	var hub_panel := hub.get_node_or_null("UI/Panel") as PanelContainer
	var diff_btn := hub.get_node_or_null("UI/Panel/VBox/DifficultyButton") as Button
	if hub_panel == null or diff_btn == null:
		sv.queue_free()
		return "(a): HomeHub DifficultyButton missing"
	if diff_btn.focus_mode != Control.FOCUS_NONE:
		sv.queue_free()
		return "(a): HomeHub DifficultyButton must use FOCUS_NONE (F137)"
	if diff_btn.text != "Difficulty: Hardcore":
		sv.queue_free()
		return "(a): expected 'Difficulty: Hardcore', got '%s'" % diff_btn.text
	var hp_h: float = hub_panel.offset_bottom - hub_panel.offset_top
	var hp_min := hub_panel.get_combined_minimum_size()
	if 320.0 + hub_panel.offset_top < 0.0 or 320.0 + hub_panel.offset_bottom > 640.0 or hp_min.y > hp_h + 0.5:
		sv.queue_free()
		return "(a): HomeHub Panel overflows 640px: h=%.1f min=%.1f" % [hp_h, hp_min.y]
	sv.queue_free()
	return ""


func _case_b_keyboard_cycle_and_relaunch() -> String:
	# Reopen DB to verify persistence across relaunch
	DB.close()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	if str(DB.get_battle_settings().get("difficulty", "")) != "hardcore":
		return "(b): hardcore did not survive DB reopen"

	var hub: Control = HomeHubScene.instantiate()
	add_child(hub)
	var diff_btn := hub.get_node_or_null("UI/Panel/VBox/DifficultyButton") as Button
	if diff_btn == null or diff_btn.text != "Difficulty: Hardcore":
		hub.free()
		return "(b): relaunched HomeHub button text='%s' expected 'Difficulty: Hardcore'" % (diff_btn.text if diff_btn != null else "<null>")

	# Focus starts at index 0 (Distort); press DOWN twice -> Character -> DifficultyButton
	_send_key(hub, KEY_DOWN)
	_send_key(hub, KEY_DOWN)
	if hub.call("get_focused_button") != diff_btn:
		var got_n := str((hub.call("get_focused_button") as Node).name) if hub.call("get_focused_button") != null else "<null>"
		hub.free()
		return "(b): 2x KEY_DOWN focused '%s' instead of DifficultyButton" % got_n

	# Press ENTER twice: hardcore -> standard -> challenging
	_send_key(hub, KEY_ENTER)
	if diff_btn.text != "Difficulty: Standard" or str(DB.get_battle_settings().get("difficulty", "")) != "standard":
		hub.free()
		return "(b): first ENTER failed: text='%s' db='%s'" % [diff_btn.text, str(DB.get_battle_settings().get("difficulty", ""))]
	_send_key(hub, KEY_ENTER)
	if diff_btn.text != "Difficulty: Challenging" or str(DB.get_battle_settings().get("difficulty", "")) != "challenging":
		hub.free()
		return "(b): second ENTER failed: text='%s' db='%s'" % [diff_btn.text, str(DB.get_battle_settings().get("difficulty", ""))]
	hub.free()

	# Reopen DB again and verify 'challenging' persisted
	DB.close()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	if str(DB.get_battle_settings().get("difficulty", "")) != "challenging":
		return "(b): challenging did not survive DB reopen"
	return ""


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
	var hub: Control = HomeHubScene.instantiate()
	add_child(hub)
	for diff_id in ["standard", "challenging", "hardcore"]:
		hub.call("set_difficulty", diff_id)
		var btn := hub.get_node_or_null("UI/Panel/VBox/DifficultyButton") as Button
		var sum_lbl := hub.get_node_or_null("UI/StarterPickPanel/Margin/VBox/DifficultySummaryLabel") as Label
		var texts := [btn.text if btn != null else "", btn.tooltip_text if btn != null else "", sum_lbl.text if sum_lbl != null else ""]
		for txt in texts:
			var low := str(txt).to_lower()
			if low.contains("phase") or low.contains("battle_settings") or low.contains("city:"):
				hub.free()
				return "(d): F101 meta/raw text found in '%s'" % str(txt)
	hub.free()
	return ""


func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		push_error("FAIL [difficulty_selector_test]: DB.assert_test_safe failed")
		return false
	var cases: Array[Array] = [
		["a_new_game_ui_and_layout", Callable(self, "_case_a_new_game_ui_and_layout")],
		["b_keyboard_cycle_and_relaunch", Callable(self, "_case_b_keyboard_cycle_and_relaunch")],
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
