extends Node

## game/tests/walking_battle_handoff_test.gd — Item 139 (Phase 6 Slice P6-3) End-to-End Tests
## Contract: docs/implementation_plan_encounters_and_catching.md §4.1–§4.8 & §7 P6-3, Decisions 98/100A/101, F136/F137.

const MapViewRef := preload("res://world/map_view.gd")
const MainScript := preload("res://scenes/main.gd")
const HomeHubScene := preload("res://scenes/home_hub.tscn")
const BattleAudioScript := preload("res://ui/battle_audio.gd")
const PokemonInstanceRef := preload("res://creatures/pokemon.gd")
const PcBoxService := preload("res://home/pc_box_service.gd")
const ExpeditionRecovery := preload("res://explore/expedition_recovery.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const CaricatureWalkerGrid := preload("res://world/caricature/caricature_walker_grid.gd")
const DistortionFields := preload("res://world/distortion_fields.gd")
const EmeraldYesNoPrompt := preload("res://ui/emerald_yes_no_prompt.gd")
const TEST_DB_PATH := "user://test/walking_battle_handoff_test.db"
const TEST_TMP_PATH := "user://test/walking_battle_handoff_test.db.tmp"

func _fail(msg: String) -> bool:
	push_error("FAIL [walking_battle_handoff_test]: " + msg)
	return false

func _rm_test_db() -> void:
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)

func _reset_db() -> void:
	DB.close(); _rm_test_db()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH); DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")

func _free_nodes(nodes: Array) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null: n.get_parent().remove_child(n)
			n.free()

func _cleanup(nodes: Array = []) -> void:
	_free_nodes(nodes); DB.close(); _rm_test_db()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

static func _stub_species(dex: int) -> Dictionary:
	return {
		"dex": dex, "types": ["ghost", "fire"] if dex == 607 else ["normal"],
		"gender_rate": 4, "capture_rate": 255, "base_exp": 64, "growth_rate_id": 2,
		"abilities": [18 if dex == 607 else 50], "hidden_ability_id": 0,
		"base_stats": {"hp": 50, "atk": 65, "def": 45, "spa": 65, "spd": 45, "spe": 70 if dex == 607 else 30},
		"ev_yield": {"hp": 0, "atk": 1, "def": 0, "spa": 0, "spd": 0, "spe": 0},
	}

static func _stub_move(mid: int) -> Dictionary:
	if mid == 33: return {"id": 33, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "selected-pokemon"}
	if mid == 999: return {"id": 999, "type": "normal", "damage_class": "physical", "power": 250, "accuracy": 100, "pp": 10, "priority": 2, "target": "selected-pokemon"}
	return {"id": mid, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 20, "priority": 0, "target": "selected-pokemon"}

func _make_mon(uid: String, dex: int, lv: int, hp_override: int = -1, move_ids: Array[int] = [33]) -> RefCounted:
	var r := RandomNumberGenerator.new(); r.seed = abs(uid.hash()) + 1
	var sp := _stub_species(dex)
	var inst := PokemonInstanceRef.generate_wild(dex, lv, r, {"uid": uid, "species_data": sp, "move_lookup": Callable(self, "_stub_move"), "learnset": []})
	var ms: Array[Dictionary] = []
	for mid in move_ids:
		var pp := int(_stub_move(mid)["pp"]); ms.append({"move_id": mid, "pp": pp, "pp_max": pp})
	inst.moves = ms; inst.recalc_stats(sp)
	inst.current_hp = hp_override if hp_override >= 0 else int(inst.stats["hp"])
	return inst

static func _find_rng(limit: float, want_below: bool) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	for s in range(1, 5000):
		r.seed = s; var u := r.randf()
		if (want_below and u < limit) or (not want_below and u >= limit): r.seed = s; return r
	r.seed = 1; return r

func _send_key(kc: Key, press_only: bool = false, pressed: bool = true) -> void:
	var ev := InputEventKey.new(); ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = pressed; ev.echo = false
	Input.parse_input_event(ev); Input.flush_buffered_events()
	if not press_only:
		var rel := InputEventKey.new(); rel.keycode = kc; rel.physical_keycode = kc; rel.pressed = false
		Input.parse_input_event(rel); Input.flush_buffered_events()

func _step_walker(w: PlayerWalker, dir: Vector2i) -> void:
	w.step_simulation(PlayerWalker.walk_step_duration() + 0.002, dir, false)

func _mount_main_dc(open_areas: Array[String]) -> Array:
	var now := int(Time.get_unix_time_from_system())
	for aid in open_areas: DB.upsert_neighbourhood_state(aid, "city:washington-dc", 2, "pick", now)
	var m: Node2D = MainScript.new(); m.set_meta("skip_ready_boot", true); add_child(m)
	var mv: Node = m.distort_to_place("city:washington-dc", true)
	mv.set_encounter_rng_for_test(_find_rng(0.09, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	return [m, mv]

func _drain_battle_dialogue(bs: Node) -> void:
	for _i in range(120):
		if bs == null or not is_instance_valid(bs) or not bs.is_inside_tree(): return
		bs.call("_process", 0.1)
		if bs == null or not is_instance_valid(bs) or not bs.is_inside_tree(): return
		var sm: Dictionary = bs.call("get_submenus_state") as Dictionary
		if bool(sm.get("dialogue_open", false)) or bool(bs.call("is_animating")): _send_key(KEY_ENTER)
		elif not bool(bs.get("_end_fade_active")): return

func _flee_active_battle(m: Node2D, via_keys: bool = false) -> bool:
	for _i in range(12):
		if not m.is_battle_handoff_active(): return true
		var bs: Node = m.get_active_battle_scene()
		if bs == null or not is_instance_valid(bs): return not m.is_battle_handoff_active()
		_drain_battle_dialogue(bs)
		if not m.is_battle_handoff_active(): return true
		if via_keys: _send_key(KEY_RIGHT); _send_key(KEY_DOWN); _send_key(KEY_ENTER)
		else: bs.call("_submit_choice", "run")
		_drain_battle_dialogue(bs)
	return not m.is_battle_handoff_active()

func _test_pre_encounter_guards() -> bool:
	_reset_db(); DB.add_inventory_item(0, 79, 2); DB.set_battle_setting_repel(79, 2)
	var pair := _mount_main_dc(["hood:washington-dc:national-mall"])
	var m: Node2D = pair[0]; var mv: Node = pair[1]
	mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(105, 54), "E", false)
	_step_walker(mv.get_player_walker(), Vector2i(1, 0))
	if m.is_battle_handoff_active() or not bool(mv.get_last_step_encounter_result().get("skipped_party", false)):
		_free_nodes([m]); return _fail("empty party should skip tall-grass battle with skipped_party=true")
	if int(DB.get_battle_settings().get("repel_steps_remaining", -1)) != 1:
		_free_nodes([m]); return _fail("repel should still decrement on skipped party step")
	var stub_wild := _make_mon("w_guard", 19, 5)
	var r_empty: Dictionary = m.start_walking_wild_battle(mv, {"wild_instance": stub_wild, "skip_transition": true, "no_rom": true})
	if str(r_empty.get("reason", "")) != "starter_required" or m.get_node_or_null("FirstPartnerOverlayLayer") == null:
		_free_nodes([m]); return _fail("empty party battle must open StarterPickModal: %s" % str(r_empty))
	var fpo := m.get_node("FirstPartnerOverlayLayer"); m.remove_child(fpo); fpo.free()
	mv.process_mode = Node.PROCESS_MODE_INHERIT
	var fnt := _make_mon("p_fnt", 607, 5, 0)
	DB.save_pokemon_instance(fnt); DB.set_party_slot(0, fnt.uid); DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	var r_zero: Dictionary = m.start_walking_wild_battle(mv, {"wild_instance": stub_wild, "skip_transition": true, "no_rom": true})
	if str(r_zero.get("reason", "")) != "zero_able_party" or m.is_battle_handoff_active() or str(mv.get_dialogue_box().call("current_text")) != ExpeditionRecovery.ZERO_ABLE_NOTICE:
		_free_nodes([m]); return _fail("0-able party must refuse battle with notice: %s" % str(r_zero))
	_free_nodes([m]); return true

func _test_outdoor_flee_exact_return_and_clock() -> bool:
	_reset_db()
	var p0 := _make_mon("p_lead", 607, 15)
	DB.save_pokemon_instance(p0); DB.set_party_slot(0, p0.uid); DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	var pair := _mount_main_dc(["hood:washington-dc:national-mall"])
	var m: Node2D = pair[0]; var mv: Node = pair[1]
	mv.get_world_clock().set_minutes(480, true); mv.get_world_clock().set_running(true)
	mv.set_active_distortion_field({"active": false})
	mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(105, 54), "E", false)
	var w: PlayerWalker = mv.get_player_walker()
	_step_walker(w, Vector2i(1, 0))
	if not m.is_battle_handoff_active(): _free_nodes([m]); return _fail("tall grass step did not start battle")
	var overlay := m.get_node_or_null("BattleOverlayLayer") as CanvasLayer
	if overlay == null or overlay.layer != 55: _free_nodes([m]); return _fail("BattleOverlayLayer layer=55 missing")
	if mv.process_mode != Node.PROCESS_MODE_DISABLED or w.input_enabled: _free_nodes([m]); return _fail("MapView/walker not frozen during battle")
	if mv.get_world_clock().is_running() or mv.get_world_clock().tick(120.0) != 0 or int(mv.get_world_clock().game_epoch_minutes) != 480:
		_free_nodes([m]); return _fail("WorldClock must pause during battle")
	if m.get_last_transition_pattern() != "slice":
		_free_nodes([m]); return _fail("expected 'slice' transition, got '%s'" % m.get_last_transition_pattern())
	var snap: Dictionary = m.get_active_battle_engine().call("get_ui_snapshot") as Dictionary
	var wdex := int((snap["enemy"] as Dictionary)["dex"])
	if int(DB.get_pokedex_entry(wdex).get("seen", 0)) != 1 or str(snap.get("zone", "")) != "parkland" or bool(snap.get("is_haunted_interior", true)):
		_free_nodes([m]); return _fail("seen flag or outdoor battle context wrong")
	if not _flee_active_battle(m, true): _free_nodes([m]); return _fail("battle did not finish after RUN")
	if mv.process_mode != Node.PROCESS_MODE_INHERIT or not w.input_enabled: _free_nodes([m]); return _fail("MapView/walker not restored")
	var got_local := CaricatureWalkerGrid.global_to_local(mv._caricature_compiled_by_area["hood:washington-dc:national-mall"], w.grid_pos.x, w.grid_pos.y)
	if mv.get_current_walk_area_id() != "hood:washington-dc:national-mall" or got_local != Vector2i(106, 54) or w.facing != "E":
		_free_nodes([m]); return _fail("exact return mismatch: area=%s local=%s facing=%s" % [mv.get_current_walk_area_id(), str(got_local), w.facing])
	if not mv.get_world_clock().is_running() or int(mv.get_world_clock().game_epoch_minutes) != 480 or mv.get_world_clock().tick(10.0) != 5:
		_free_nodes([m]); return _fail("clock did not resume cleanly at 480")
	var sess: Dictionary = DB.get_player_session()
	if int(sess.get("tile_x", -1)) != 106 or int(sess.get("tile_y", -1)) != 54 or str(sess.get("facing", "")) != "E":
		_free_nodes([m]); return _fail("player_session mismatch: %s" % str(sess))
	# Stale held direction key must be blocked until released after clear_movement_input_state
	_send_key(KEY_D, true, true)
	w.clear_movement_input_state(true)
	var held_wait := w.is_waiting_for_dir_release()
	var pre_pos := w.grid_pos; w._process(0.05)
	_send_key(KEY_D, true, false); w._process(0.01)
	if not held_wait or w.grid_pos != pre_pos or w.is_waiting_for_dir_release():
		_free_nodes([m]); return _fail("stale held directional key guard failed")
	_free_nodes([m]); return true

func _test_catch_ko_and_f136_seeds() -> bool:
	_reset_db()
	var p0 := _make_mon("p_cat0", 607, 40, -1, [999, 33])
	DB.save_pokemon_instance(p0); DB.set_party_slot(0, p0.uid); DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	DB.add_inventory_item(1, 1, 3)
	var pair := _mount_main_dc(["hood:washington-dc:national-mall"])
	var m: Node2D = pair[0]; var mv: Node = pair[1]
	mv.get_world_clock().set_minutes(480, true)
	mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(105, 54), "E", false)
	var w: PlayerWalker = mv.get_player_walker()
	_step_walker(w, Vector2i(1, 0))
	var bs: Node = m.get_active_battle_scene()
	var wdex := int(((m.get_active_battle_engine().call("get_ui_snapshot") as Dictionary)["enemy"] as Dictionary)["dex"])
	_drain_battle_dialogue(bs); bs.call("_submit_choice", "ball 1"); _drain_battle_dialogue(bs)
	var sum_p: Dictionary = m.get_last_battle_summary()
	if str(sum_p.get("end_reason", "")) != "caught" or str((sum_p["caught_placement"] as Dictionary).get("location", "")) != "party" or not str(mv.get_dialogue_box().call("current_text")).ends_with("joined your party!"):
		_free_nodes([m]); return _fail("catch to party / dialogue failed: %s" % str(sum_p))
	_send_key(KEY_ENTER)
	if int(EmeraldYesNoPrompt.load_bag_counts(DB).get(1, 0)) != 2: _free_nodes([m]); return _fail("ball qty not 3->2")
	var cm: Object = DB.get_party()[1]
	if str(cm.get("caught_area_id")) != "hood:washington-dc:national-mall" or str(cm.get("caught_category")) != "parkland" or int(cm.get("caught_cell_x")) != w.grid_pos.x or int(cm.get("caught_cell_y")) != w.grid_pos.y or int(cm.get("caught_game_day")) != 1 or int(DB.get_pokedex_entry(wdex).get("caught", 0)) != 1:
		_free_nodes([m]); return _fail("caught metadata/pokedex mismatch")
	# Fill party -> overflow to Box 1 slot 0
	for si in range(2, 6):
		var pm := _make_mon("p_fill_%d" % si, 19, 10); DB.save_pokemon_instance(pm); DB.set_party_slot(si, pm.uid)
	mv.set_encounter_rng_for_test(_find_rng(0.09, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_step_walker(w, Vector2i(1, 0))
	var bs2: Node = m.get_active_battle_scene()
	_drain_battle_dialogue(bs2); bs2.call("_submit_choice", "ball 1"); _drain_battle_dialogue(bs2)
	var cpb: Dictionary = m.get_last_battle_summary().get("caught_placement", {})
	if str(cpb.get("location", "")) != "pc_box" or int(cpb.get("box_index", -1)) != 0 or int(cpb.get("box_slot", -1)) != 0 or not str(mv.get_dialogue_box().call("current_text")).ends_with("was sent to Box 1!"):
		_free_nodes([m]); return _fail("catch overflow to Box 1 slot 0 failed: %s" % str(cpb))
	_send_key(KEY_ENTER)
	# KO win + EXP/PP + DB reload
	var pre_exp := int((DB.get_party()[0] as Object).get("exp"))
	mv.set_encounter_rng_for_test(_find_rng(0.09, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_step_walker(w, Vector2i(1, 0))
	var bs3: Node = m.get_active_battle_scene()
	_drain_battle_dialogue(bs3); bs3.call("_submit_choice", "move 1"); _drain_battle_dialogue(bs3)
	if str(m.get_last_battle_summary().get("end_reason", "")) != "ko" or int(m.get_last_battle_summary().get("winner", -1)) != 0:
		_free_nodes([m]); return _fail("expected KO win")
	DB.close(); DB.init_db()
	var rl: Object = DB.get_party()[0]
	if int(rl.get("exp")) <= pre_exp or int(((rl.get("moves") as Array)[0] as Dictionary)["pp"]) != 9 or DB.get_pc_box(0).size() != 1:
		_free_nodes([m]); return _fail("DB reload persistence failed: exp=%d<=%d pp=%d box0=%d" % [int(rl.get("exp")), pre_exp, int(((rl.get("moves") as Array)[0] as Dictionary)["pp"]), DB.get_pc_box(0).size()])
	# F136: 5 live battles without explicit seed -> distinct seeds, never 20261201
	var seeds: Dictionary = {}
	for bi in range(5):
		var sr: Dictionary = m.start_walking_wild_battle(mv, {"wild_instance": _make_mon("w_f136_%d" % bi, 19, 3), "engine_opts": {"encounter_zone": "parkland", "place_field_id": "parkland"}, "skip_transition": true, "no_rom": true, "species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move")})
		var sv := int(sr.get("seed", 0))
		if sv == 20261201: _free_nodes([m]); return _fail("F136 reused hardcoded seed 20261201")
		seeds[sv] = true; _flee_active_battle(m)
	if seeds.size() < 4: _free_nodes([m]); return _fail("F136 expected distinct seeds, got %s" % str(seeds.keys()))
	_free_nodes([m]); return true

func _test_546_full_ball_guard() -> bool:
	_reset_db(); DB.begin_transaction()
	for si in range(6):
		var pm := _make_mon("full_p_%d" % si, 607 if si == 0 else 19, 10); DB.save_pokemon_instance(pm); DB.set_party_slot(si, pm.uid)
	for bi in range(18):
		for bsl in range(30):
			var bm := _make_mon("full_b_%d_%d" % [bi, bsl], 19, 5)
			bm.location = "pc_box"; bm.box_index = bi; bm.box_slot = bsl; DB.save_pokemon_instance(bm)
	DB.commit_transaction()
	DB.add_inventory_item(1, 4, 10); DB.add_inventory_item(1, 1, 2)
	if bool(PcBoxService.has_storage_space(DB).get("ok", true)): return _fail("expected 546 full")
	var eng: RefCounted = (load("res://battle/battle_engine.gd") as GDScript).new(null, "user://test/empty_cache", Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	eng.call("start_wild_battle_from_db", DB, _make_mon("w_546", 19, 4), {"encounter_zone": "parkland"})
	eng.call("acknowledge_messages")
	for it_v in (eng.call("get_available_bag_items") as Array):
		var it: Dictionary = it_v
		if str(it.get("category", "")) == "ball" and (bool(it.get("usable", true)) or str(it.get("reason", "")) != "Party and PC Boxes are full"):
			return _fail("ball must be unusable at 546/546: %s" % str(it))
	var pre_turn := int(eng.get("battle").get("turn"))
	var rej: Dictionary = eng.call("submit_player_choice", "ball 4") as Dictionary
	if bool(rej.get("ok", true)) or not bool(rej.get("storage_full", false)) or int((eng.get("_bag_inventory") as Dictionary).get(4, 0)) != 10 or not (eng.get("battle").get("consumed_bag_items") as Array).is_empty() or int(eng.get("battle").get("turn")) != pre_turn:
		return _fail("direct ball 4 guard failed: %s" % str(rej.get("error", "")))
	DB.delete_pokemon_instance("full_b_17_29")
	for it_v in (eng.call("get_available_bag_items") as Array):
		if int((it_v as Dictionary).get("item_id", 0)) == 4 and bool((it_v as Dictionary).get("usable", false)): return true
	return _fail("ball 4 stayed disabled after freeing 546th slot")

func _test_haunted_and_normal_interiors() -> bool:
	_reset_db()
	var p0 := _make_mon("p_int", 607, 25)
	DB.save_pokemon_instance(p0); DB.set_party_slot(0, p0.uid); DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	var pair := _mount_main_dc(["hood:washington-dc:georgetown", "hood:washington-dc:woodley-park", "hood:washington-dc:dupont-circle"])
	var m: Node2D = pair[0]; var mv: Node = pair[1]
	mv.get_world_clock().set_minutes(720, true); mv.get_world_clock().set_running(true)
	var iv_gt: Node = m.enter_interior_from_map(mv, "dc:georgetown-ruins", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:georgetown", "return_x": 40, "return_y": 52}, 0, Vector2i(9, 11), "N")
	iv_gt.set_encounter_rng_for_test(_find_rng(0.11, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_step_walker(iv_gt.get_player_walker(), Vector2i(0, -1))
	if not m.is_battle_handoff_active(): _free_nodes([m]); return _fail("dc:georgetown-ruins did not trigger")
	var rr: Dictionary = iv_gt.get_last_step_encounter_result(); var cc: Dictionary = m._active_battle_ctx["commit_ctx"]
	if str(rr.get("pool", "")) != "haunted" or not is_equal_approx(float(rr.get("effective_rate", 0.0)), 0.12) or int(rr.get("level", 0)) < 8 or int(rr.get("level", 99)) > 22 or str(cc.get("caught_area_id", "")) != "dc:georgetown-ruins" or str(cc.get("caught_category", "")) != "haunted_interior:ruins":
		_free_nodes([m]); return _fail("bad georgetown-ruins roll/commit_ctx: %s %s" % [str(rr), str(cc)])
	if not (m.get_last_transition_pattern() in ["clockwise_wipe", "grid_squares"]) or mv.get_world_clock().tick(60.0) != 0:
		_free_nodes([m]); return _fail("bad ruins transition or clock ticked")
	if not _flee_active_battle(m) or iv_gt.get_floor_index() != 0 or iv_gt.get_player_walker().grid_pos != Vector2i(9, 10) or iv_gt.get_player_walker().facing != "N":
		_free_nodes([m]); return _fail("georgetown-ruins exact return failed")
	# Stepping onto exit door mat (9,12)->(9,13) then S off it exits without triggering an encounter
	iv_gt.get_player_walker().place_at(Vector2i(9, 12), "S")
	iv_gt.set_encounter_rng_for_test(_find_rng(0.01, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_step_walker(iv_gt.get_player_walker(), Vector2i(0, 1))
	if m.is_battle_handoff_active(): _free_nodes([m]); return _fail("stepping onto exit door mat rolled encounter")
	_step_walker(iv_gt.get_player_walker(), Vector2i(0, 1))
	if m.is_battle_handoff_active(): _free_nodes([m]); return _fail("door mat exit rolled encounter before leave prompt")
	var lp_gt: Control = iv_gt.get_leave_prompt()
	if lp_gt != null and lp_gt.visible: (lp_gt.call("get_yes_button") as Button).pressed.emit()
	if m.is_battle_handoff_active() or not mv.visible:
		_free_nodes([m]); return _fail("door mat exit rolled encounter or failed to exit")
	var iv_wv: Node = m.enter_interior_from_map(mv, "dc:woodley-vet", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:woodley-park", "return_x": 40, "return_y": 52}, 0, Vector2i(9, 11), "N")
	iv_wv.set_encounter_rng_for_test(_find_rng(0.11, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_step_walker(iv_wv.get_player_walker(), Vector2i(0, -1))
	if not m.is_battle_handoff_active(): _free_nodes([m]); return _fail("dc:woodley-vet did not trigger")
	var snap_wv: Dictionary = m.get_active_battle_engine().call("get_ui_snapshot") as Dictionary
	if str(snap_wv.get("zone", "")) != "hospital" or not bool(snap_wv.get("is_haunted_interior", false)) or bool(snap_wv.get("in_distortion_field", true)) or str((m._active_battle_ctx["commit_ctx"] as Dictionary).get("caught_category", "")) != "haunted_interior:hospital":
		_free_nodes([m]); return _fail("bad woodley-vet context")
	_flee_active_battle(m)
	m.exit_interior_to_map(iv_wv, {"return_area_id": "hood:washington-dc:woodley-park", "return_x": 40, "return_y": 52})
	var iv_n: Node = m.enter_interior_from_map(mv, "dc:dc-brownstone-w", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:dupont-circle", "return_x": 40, "return_y": 52})
	iv_n.set_encounter_rng_for_test(_find_rng(0.01, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_step_walker(iv_n.get_player_walker(), Vector2i(0, -1))
	if m.is_battle_handoff_active(): _free_nodes([m]); return _fail("normal interior triggered encounter!")
	_free_nodes([m]); return true

func _test_repel_reuse_and_deferred_f137() -> bool:
	_reset_db()
	var f0 := _make_mon("p_fnt20", 19, 20, 0); var h1 := _make_mon("p_ok5", 607, 5)
	DB.save_pokemon_instance(f0); DB.save_pokemon_instance(h1); DB.set_party_slots([f0.uid, h1.uid])
	DB.add_inventory_item(0, 79, 2); DB.set_battle_setting_repel(79, 1)
	var pair := _mount_main_dc(["hood:washington-dc:national-mall"])
	var m: Node2D = pair[0]; var mv: Node = pair[1]
	var audio: Node = BattleAudioScript.new(); m.add_child(audio); mv.set_ui_audio(audio)
	mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(105, 54), "E", false)
	var w: PlayerWalker = mv.get_player_walker()
	_step_walker(w, Vector2i(1, 0))
	var r1: Dictionary = mv.get_last_step_encounter_result()
	if bool(r1.get("triggered", true)) or not bool(r1.get("repelled", false)) or not bool(r1.get("repel_expired", false)):
		_free_nodes([m]); return _fail("fainted lead repel failed: %s" % str(r1))
	var pr: Control = mv.get_repel_prompt()
	var lr: Dictionary = pr.call("get_layout_rects") as Dictionary
	if not bool(pr.call("is_open")) or w.input_enabled or pr.call("get_yes_button").focus_mode != Control.FOCUS_NONE or pr.call("get_no_button").focus_mode != Control.FOCUS_NONE or lr["message_panel"] != Rect2(120, 508, 720, 116) or lr["choice_panel"] != Rect2(672, 376, 168, 120):
		_free_nodes([m]); return _fail("Repel prompt open/F137/rect check failed")
	_send_key(KEY_DOWN); var d_idx := int(pr.call("get_selected_index"))
	_send_key(KEY_UP); var u_idx := int(pr.call("get_selected_index"))
	_send_key(KEY_ENTER)
	if d_idx != 1 or u_idx != 0 or bool(pr.call("is_open")) or int(DB.get_battle_settings().get("repel_steps_remaining", 0)) != 100 or int(EmeraldYesNoPrompt.load_bag_counts(DB).get(79, 0)) != 1 or (audio.call("get_played_cues") as Array).size() < 4:
		_free_nodes([m]); return _fail("Repel F137 YES reuse/SFX failed")
	# Deferred expiry when encounter triggers on final Repel step
	var low := _make_mon("p_low1", 607, 1); DB.save_pokemon_instance(low); DB.set_party_slots([low.uid])
	DB.set_battle_setting_repel(79, 1); mv.reload_repel_from_db()
	mv.set_encounter_rng_for_test(_find_rng(0.09, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_step_walker(w, Vector2i(1, 0))
	if not m.is_battle_handoff_active() or bool(pr.call("is_open")):
		_free_nodes([m]); return _fail("Repel prompt must defer during battle!")
	if not _flee_active_battle(m) or not bool(pr.call("is_open")):
		_free_nodes([m]); return _fail("deferred Repel prompt did not open after battle!")
	_send_key(KEY_ESCAPE)
	if bool(pr.call("is_open")) or int(DB.get_battle_settings().get("repel_steps_remaining", -1)) != 0 or int(EmeraldYesNoPrompt.load_bag_counts(DB).get(79, 0)) != 1:
		_free_nodes([m]); return _fail("Repel decline via ESC failed")
	# Plain notice when 0 remaining
	DB.consume_inventory_item(79, 1); DB.set_battle_setting_repel(79, 1); mv.reload_repel_from_db()
	mv.set_encounter_rng_for_test(_find_rng(0.95, false), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_step_walker(w, Vector2i(1, 0))
	if bool(pr.call("is_open")) or str(mv.get_dialogue_box().call("current_text")) != "Repel's effect wore off.":
		_free_nodes([m]); return _fail("expected plain wore-off notice when 0 remaining")
	_free_nodes([m]); return true

func _blend_over(dst: Color, src: Color) -> Color:
	var out_a := src.a + dst.a * (1.0 - src.a)
	if out_a <= 0.0001: return Color(0, 0, 0, 0)
	return Color(
		(src.r * src.a + dst.r * dst.a * (1.0 - src.a)) / out_a,
		(src.g * src.a + dst.g * dst.a * (1.0 - src.a)) / out_a,
		(src.b * src.a + dst.b * dst.a * (1.0 - src.a)) / out_a,
		out_a
	)

func _col_approx(a: Color, b: Color, eps: float = 0.005) -> bool:
	return absf(a.r - b.r) <= eps and absf(a.g - b.g) <= eps and absf(a.b - b.b) <= eps and absf(a.a - b.a) <= eps

func _sample_distortion_layer_px(layer: Node2D, world_px: Vector2) -> Color:
	var acc := Color(0, 0, 0, 0)
	for ch in layer.get_children():
		if ch is CanvasItem and not (ch as CanvasItem).visible: continue
		if ch is ColorRect:
			var cr := ch as ColorRect
			var r := Rect2(cr.position, cr.size)
			if r.has_point(world_px):
				acc = _blend_over(acc, cr.color)
				for sub in cr.get_children():
					if sub is ReferenceRect and (sub as ReferenceRect).visible:
						var rr := sub as ReferenceRect; var bw := rr.border_width
						var lx := world_px.x - r.position.x; var ly := world_px.y - r.position.y
						if lx < bw or lx >= r.size.x - bw or ly < bw or ly >= r.size.y - bw:
							acc = _blend_over(acc, rr.border_color)
		elif ch.has_method("get_fill_rects") and ch.has_method("get_border_rects"):
			var lp := world_px - (ch as Node2D).position
			var tc: Color = ch.call("get_tint_color") as Color
			var bc: Color = ch.call("get_border_color") as Color
			for fr in (ch.call("get_fill_rects") as Array):
				if (fr as Rect2).has_point(lp): acc = _blend_over(acc, tc)
			for br in (ch.call("get_border_rects") as Array):
				if (br as Rect2).has_point(lp): acc = _blend_over(acc, bc)
	return acc

func _check_edge_band(layer: Node2D, p_in: Vector2, inward: Vector2, tint: Color, bdr: Color, lbl: String) -> String:
	var p_out := p_in - inward
	if not _col_approx(_sample_distortion_layer_px(layer, p_out), Color(0, 0, 0, 0)):
		return "%s outside px not transparent" % lbl
	for k in range(4):
		var c := _sample_distortion_layer_px(layer, p_in + inward * float(k))
		if not _col_approx(c, bdr):
			return "%s border px +%d got %s expected %s" % [lbl, k, str(c), str(bdr)]
	var ci := _sample_distortion_layer_px(layer, p_in + inward * 4.0)
	if not _col_approx(ci, tint):
		return "%s interior px +4 got %s expected %s" % [lbl, str(ci), str(tint)]
	return ""

func _test_distortion_field_multileg_and_chip() -> bool:
	_reset_db()
	var pair := _mount_main_dc(["hood:washington-dc:national-mall", "hood:washington-dc:tidal-basin", "hood:washington-dc:lincoln-memorial"])
	var m: Node2D = pair[0]; var mv: Node = pair[1]
	var layer := mv.get_node("DistortionFieldLayer") as Node2D
	var tint: Color = MapViewRef.DISTORTION_TINT_COLOR
	var bdr: Color = MapViewRef.DISTORTION_BORDER_COLOR
	mv.get_world_clock().set_minutes(480, true)
	var fi: Dictionary = mv.refresh_city_distortion_field(true); var cp: PanelContainer = mv.get_distortion_field_chip_panel()
	if not bool(fi.get("active", false)) or mv.get_distortion_field_chip_text() != "Distortion Field — 16 h left" or cp.offset_top < 0.0 or cp.offset_bottom > 50.0 or (960.0 + cp.offset_left) <= 430.0:
		_free_nodes([m]); return _fail("active 16h distortion chip/bounds failed: '%s'" % mv.get_distortion_field_chip_text())
	mv.get_world_clock().set_minutes(1920, true); mv.refresh_city_distortion_field(true)
	if mv.get_distortion_field_chip_text() != "" or not (mv.get_visible_distortion_field_rects() as Array).is_empty():
		_free_nodes([m]); return _fail("expected inactive field on Day 2")
	for spec in [
		["route:washington-dc:west-potomac-park", Vector2(3072, 1024), Vector2(1024, 2048), 5, 49088.0, 5193792.0, "ne"],
		["route:washington-dc:rock-creek-trail", Vector2(5120, 1024), Vector2(1024, 2048), 7, 65472.0, 7274560.0, "nw"],
	]:
		var rid := str(spec[0])
		var r1 := DistortionFields._area_cell_rect(Neighbourhoods.area(rid + "#1"))
		var r2 := DistortionFields._area_cell_rect(Neighbourhoods.area(rid + "#2"))
		mv.set_active_distortion_field({"active": true, "area_id": rid, "leg_area_ids": [rid + "#1", rid + "#2"], "cell_rects": [r1, r2], "hours_left": 16, "chip_text": "Distortion Field — 16 h left"})
		var vis_r: Array[Rect2] = mv.get_visible_distortion_field_rects()
		if vis_r.size() != 2 or vis_r[0].size != (spec[1] as Vector2) or vis_r[1].size != (spec[2] as Vector2) or not is_equal_approx(vis_r[1].end.y, vis_r[0].position.y):
			_free_nodes([m]); return _fail("2-leg %s rect/abut mismatch: %s" % [rid, str(vis_r)])
		var vr0 := vis_r[0]; var vr1 := vis_r[1]; var seam_y := vr0.position.y
		var interior_leg1 := _sample_distortion_layer_px(layer, vr0.position + Vector2(512.5, 512.5))
		var interior_leg2 := _sample_distortion_layer_px(layer, vr1.position + Vector2(512.5, 512.5))
		if not _col_approx(interior_leg1, tint) or not _col_approx(interior_leg2, tint):
			_free_nodes([m]); return _fail("2-leg %s interior tint mismatch" % rid)
		# Shared-edge pixel scan: must equal interior tint (NOT DISTORTION_BORDER_COLOR)!
		for sx in [vr1.position.x + 4.5, vr1.position.x + 256.5, vr1.position.x + 512.5, vr1.end.x - 4.5]:
			for dy in range(-6, 6):
				var sc := _sample_distortion_layer_px(layer, Vector2(sx, seam_y + float(dy) + 0.5))
				if not _col_approx(sc, interior_leg1):
					var kind := "DISTORTION_BORDER_COLOR" if sc.a > tint.a + 0.1 else "unexpected_tint"
					_free_nodes([m]); return _fail("2-leg %s shared-edge seam at (%.1f, %.1f) showed %s (%s vs tint %s)" % [rid, sx, seam_y + float(dy), kind, str(sc), str(tint)])
		# Exactly one custom-drawn visible node (no per-leg ColorRect/ReferenceRect borders):
		var vis_children := 0
		for ch in layer.get_children():
			if ch is CanvasItem and (ch as CanvasItem).visible:
				if ch is ColorRect: _free_nodes([m]); return _fail("2-leg %s still has visible ColorRect child" % rid)
				vis_children += 1
		if vis_children != 1: _free_nodes([m]); return _fail("2-leg %s expected 1 visible shape child, got %d" % [rid, vis_children])
		# Outer 4-px borders all round (both legs + vertical wall across seam + convex & concave corners):
		var edge_checks: Array = [
			[Vector2(vr1.position.x + 512.5, vr1.position.y + 0.5), Vector2(0, 1), "leg2_north"],
			[Vector2(vr1.position.x + 0.5, vr1.position.y + 512.5), Vector2(1, 0), "leg2_west"],
			[Vector2(vr1.end.x - 0.5, vr1.position.y + 512.5), Vector2(-1, 0), "leg2_east"],
			[Vector2(vr0.position.x + 0.5, vr0.position.y + 512.5), Vector2(1, 0), "leg1_west"],
			[Vector2(vr0.end.x - 0.5, vr0.position.y + 512.5), Vector2(-1, 0), "leg1_east"],
			[Vector2(vr0.position.x + 512.5, vr0.end.y - 0.5), Vector2(0, -1), "leg1_south"],
		]
		if str(spec[6]) == "ne":
			edge_checks.append([Vector2(vr1.end.x + 512.5, vr0.position.y + 0.5), Vector2(0, 1), "leg1_north_east"])
			edge_checks.append([Vector2(vr1.position.x + 0.5, seam_y - 0.5), Vector2(1, 0), "seam_west_above"])
			edge_checks.append([Vector2(vr1.position.x + 0.5, seam_y + 0.5), Vector2(1, 0), "seam_west_below"])
			if not _col_approx(_sample_distortion_layer_px(layer, Vector2(vr1.end.x - 2.0, seam_y + 2.0)), bdr):
				_free_nodes([m]); return _fail("2-leg %s missing 4x4 concave NE inner corner" % rid)
		else:
			edge_checks.append([Vector2(vr0.position.x + 512.5, vr0.position.y + 0.5), Vector2(0, 1), "leg1_north_west"])
			edge_checks.append([Vector2(vr1.end.x - 0.5, seam_y - 0.5), Vector2(-1, 0), "seam_east_above"])
			edge_checks.append([Vector2(vr1.end.x - 0.5, seam_y + 0.5), Vector2(-1, 0), "seam_east_below"])
			if not _col_approx(_sample_distortion_layer_px(layer, Vector2(vr1.position.x + 2.0, seam_y + 2.0)), bdr):
				_free_nodes([m]); return _fail("2-leg %s missing 4x4 concave NW inner corner" % rid)
		for ec in edge_checks:
			var eerr := _check_edge_band(layer, ec[0] as Vector2, ec[1] as Vector2, tint, bdr, "%s:%s" % [rid, str(ec[2])])
			if eerr != "": _free_nodes([m]); return _fail(eerr)
		# Convex outer corner single-pass (no double-blended border):
		if not _col_approx(_sample_distortion_layer_px(layer, vr1.position + Vector2(1.5, 1.5)), bdr):
			_free_nodes([m]); return _fail("2-leg %s convex corner double-blended" % rid)
		# Exact Gauss-Bonnet non-overlapping areas (P*b - 4*b^2):
		var shape: Node2D = mv.call("get_distortion_field_shape") as Node2D
		var fills: Array = shape.call("get_fill_rects") as Array; var bdrs: Array = shape.call("get_border_rects") as Array
		var f_area := 0.0; var b_area := 0.0; var all_r: Array[Rect2] = []
		for fr in fills: f_area += (fr as Rect2).get_area(); all_r.append(fr as Rect2)
		for br in bdrs: b_area += (br as Rect2).get_area(); all_r.append(br as Rect2)
		if int(shape.call("get_covered_cell_count")) != int(spec[3]) or not is_equal_approx(b_area, float(spec[4])) or not is_equal_approx(f_area, float(spec[5])):
			_free_nodes([m]); return _fail("2-leg %s area mismatch: cells=%d b=%.0f f=%.0f" % [rid, int(shape.call("get_covered_cell_count")), b_area, f_area])
		for i in range(all_r.size()):
			for j in range(i + 1, all_r.size()):
				if all_r[i].intersects(all_r[j], false):
					_free_nodes([m]); return _fail("2-leg %s overlapping draw rects %s vs %s" % [rid, str(all_r[i]), str(all_r[j])])
	# Overlapping two-leg fixture: shared tile (-9, -7) must be tinted EXACTLY ONCE (not double-blended!):
	var ov_a := Rect2i(-10, -7, 2, 1); var ov_b := Rect2i(-9, -7, 2, 1)
	mv.set_active_distortion_field({"active": true, "area_id": "test:overlap", "cell_rects": [ov_a, ov_b], "hours_left": 12, "chip_text": "Distortion Field — 12 h left"})
	var ov_vr: Array[Rect2] = mv.get_visible_distortion_field_rects()
	var ov_center := ov_vr[1].position + Vector2(512.5, 512.5) # center of double-covered cell (-9, -7)
	var ov_px := _sample_distortion_layer_px(layer, ov_center)
	if not _col_approx(ov_px, tint):
		_free_nodes([m]); return _fail("overlapping tile tinted twice: got %s expected single tint %s" % [str(ov_px), str(tint)])
	if not _col_approx(_sample_distortion_layer_px(layer, Vector2(ov_vr[1].position.x + 0.5, ov_center.y)), tint):
		_free_nodes([m]); return _fail("overlapping tile drew internal border at left seam")
	var sh_ov: Node2D = mv.call("get_distortion_field_shape") as Node2D
	if int(sh_ov.call("get_covered_cell_count")) != 3:
		_free_nodes([m]); return _fail("overlapping 2x1+2x1 expected 3 unique cells, got %d" % int(sh_ov.call("get_covered_cell_count")))
	# Legacy single-rect min_cell/max_cell fallback + render-origin shift:
	mv.set_active_distortion_field({"active": true, "min_cell": Vector2i(-10, -7), "max_cell": Vector2i(-9, -6), "chip_text": "Legacy"})
	var p_before: Vector2 = sh_ov.position; var old_sc: Vector2i = mv.get_render_origin_screen_cell()
	mv.call("_set_render_origin_from_screen_cell", old_sc + Vector2i(2, -1))
	if int(sh_ov.call("get_covered_cell_count")) != 4 or not sh_ov.position.is_equal_approx(p_before + Vector2(-2048.0, 1024.0)):
		_free_nodes([m]); return _fail("legacy fallback or render-origin shift failed")
	_free_nodes([m]); return true

func _test_decision_118_blackout_and_home_rest() -> bool:
	_reset_db()
	var weak := _make_mon("p_weak", 19, 1, 1, [33])
	(weak.moves[0] as Dictionary)["pp"] = 1; weak.status = 5; weak.stamina = 20
	DB.save_pokemon_instance(weak); DB.set_party_slot(0, weak.uid); DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	DB.add_inventory_item(2, 17, 5); DB.add_inventory_item(8, 427, 1)
	DB.set_trip_progress(2, 1)
	var pair := _mount_main_dc(["hood:washington-dc:georgetown"])
	var m: Node2D = pair[0]; var mv: Node = pair[1]
	mv.get_world_clock().set_minutes(600, true); mv.get_world_clock().set_running(true)
	mv.place_player_in_area("hood:washington-dc:georgetown", Vector2i(40, 52), "W", false)
	m.start_walking_wild_battle(mv, {"wild_instance": _make_mon("w_boss", 19, 80, -1, [999]), "engine_opts": {"encounter_zone": "retail"}, "skip_transition": true, "no_rom": true, "species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move")})
	var bs: Node = m.get_active_battle_scene()
	_drain_battle_dialogue(bs); bs.call("_submit_choice", "move 1"); _drain_battle_dialogue(bs)
	var bsum: Dictionary = m.get_last_battle_summary()
	var bhub: Control = bsum.get("home_hub", null) as Control
	var expected_lines: Array[String] = ExpeditionRecovery.blackout_lines(true, 3)
	var cache1: Dictionary = DB.get_bag_cache()
	if not bool(bsum.get("blacked_out", false)) or str(bsum.get("wake_destination", "")) != "home" or bhub == null or not is_instance_valid(bhub):
		_free_nodes([m]); return _fail("outdoor blackout did not wake at HomeHub: %s" % str(bsum))
	var bdlg: Control = bhub.call("get_dialogue_box") as Control
	if bdlg == null or bdlg.call("get_all_lines") != expected_lines:
		_free_nodes([m]); return _fail("outdoor blackout Home lines mismatch: %s" % str(bdlg.call("get_all_lines") if bdlg != null else []))
	if str(cache1.get("area_id", "")) != "hood:washington-dc:georgetown" or str(cache1.get("interior_id", "x")) != "" or int(cache1.get("tile_x", -1)) != 40 or int(cache1.get("tile_y", -1)) != 52:
		_free_nodes([m]); return _fail("outdoor blackout bag_cache location mismatch: %s" % str(cache1))
	if DB.get_inventory_qty(17, 2) != 0 or DB.get_inventory_qty(427, 8) != 1 or int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != 0:
		_free_nodes([m]); return _fail("outdoor blackout drop/keep/streak mismatch")
	var hmon: Object = DB.get_party()[0]
	if int(hmon.get("current_hp")) <= 1 or int(hmon.get("status")) != 0 or int(hmon.get("stamina")) != 100 or int(((hmon.get("moves") as Array)[0] as Dictionary)["pp"]) != 35:
		_free_nodes([m]); return _fail("blackout did not heal party fully")
	_free_nodes([m])
	# Indoor blackout -> wakes at Home healed, leaves bag_cache at exact indoor floor tile ("<interior_id>|<floor_id>")
	var pair2 := _mount_main_dc(["hood:washington-dc:georgetown"])
	var m2: Node2D = pair2[0]; var mv2: Node = pair2[1]
	hmon = DB.get_party()[0]; hmon.set("current_hp", 1); DB.save_pokemon_instance(hmon)
	DB.add_inventory_item(3, 4, 2)
	var iv: Node = m2.enter_interior_from_map(mv2, "dc:georgetown-ruins", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:georgetown", "return_x": 40, "return_y": 52})
	m2.start_walking_wild_battle(iv, {"wild_instance": _make_mon("w_boss2", 19, 80, -1, [999]), "engine_opts": {"encounter_zone": "ruins", "is_haunted_interior": true}, "skip_transition": true, "no_rom": true, "species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move")})
	var bsi: Node = m2.get_active_battle_scene()
	_drain_battle_dialogue(bsi); bsi.call("_submit_choice", "move 1"); _drain_battle_dialogue(bsi)
	var cache2: Dictionary = DB.get_bag_cache()
	if str(m2.get_last_battle_summary().get("wake_destination", "")) != "home" or str(DB.get_player_session().get("interior_id", "x")) != "" or not str(cache2.get("interior_id", "")).begins_with("dc:georgetown-ruins|"):
		_free_nodes([m2]); return _fail("indoor blackout failed to wake at Home or encode indoor cache: %s" % str(cache2))
	_free_nodes([m2])
	# Home Hub Rest via real F137 keyboard input (FOCUS_NONE)
	var p_a := _make_mon("rest_a", 607, 10, 0, [33]); (p_a.moves[0] as Dictionary)["pp"] = 1; p_a.status = 5; p_a.stamina = 15
	var p_b := _make_mon("rest_b", 328, 10, 3, [33]); (p_b.moves[0] as Dictionary)["pp"] = 0; p_b.status = 2; p_b.sleep_turns = 2; p_b.stamina = 40
	DB.save_pokemon_instance(p_a); DB.save_pokemon_instance(p_b); DB.set_party_slots([p_a.uid, p_b.uid]); DB.set_trip_progress(3, 1)
	var hub: Control = HomeHubScene.instantiate(); add_child(hub)
	var haudio: Node = BattleAudioScript.new(); add_child(haudio); hub.call("set_battle_audio", haudio)
	for b in [hub.distort_button, hub.character_button, hub.rest_button, hub.pc_box_button, hub.garden_button]:
		if b.focus_mode != Control.FOCUS_NONE: _free_nodes([hub, haudio]); return _fail("F137: %s not FOCUS_NONE" % b.name)
	if hub.rest_button.disabled: _free_nodes([hub, haudio]); return _fail("HomeHub rest_button disabled")
	_send_key(KEY_X)
	if not bool(hub.call("is_menu_open")): _free_nodes([hub, haudio]); return _fail("X didn't open Home's menu")
	for _k in range(6):
		if hub.call("get_focused_button") == hub.rest_button: break
		_send_key(KEY_DOWN)
	if hub.call("get_focused_button") != hub.rest_button: _free_nodes([hub, haudio]); return _fail("F137 nav could not focus Rest")
	_send_key(KEY_ENTER); DB.close(); DB.init_db()
	for pm in DB.get_party():
		var mo: Object = pm
		if int(mo.get("current_hp")) < 10 or int(mo.get("status")) != 0 or int(mo.get("sleep_turns")) != 0 or int(mo.get("stamina")) != 100 or int(((mo.get("moves") as Array)[0] as Dictionary)["pp"]) != 35:
			_free_nodes([hub, haudio]); return _fail("Home Rest did not heal %s" % str(mo.get("uid")))
	if str(hub.call("get_last_rest_message")) != ExpeditionRecovery.REST_HEALED_MESSAGE or int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != 0:
		_free_nodes([hub, haudio]); return _fail("Home Rest notice or streak reset mismatch")
	_free_nodes([hub, haudio]); return true

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe(): return _fail("DB.assert_test_safe failed")
	for tc in [
		["pre_encounter_guards", Callable(self, "_test_pre_encounter_guards")],
		["outdoor_flee_exact_return_and_clock", Callable(self, "_test_outdoor_flee_exact_return_and_clock")],
		["catch_ko_and_f136_seeds", Callable(self, "_test_catch_ko_and_f136_seeds")],
		["546_full_ball_guard", Callable(self, "_test_546_full_ball_guard")],
		["haunted_and_normal_interiors", Callable(self, "_test_haunted_and_normal_interiors")],
		["repel_reuse_and_deferred_f137", Callable(self, "_test_repel_reuse_and_deferred_f137")],
		["distortion_field_multileg_and_chip", Callable(self, "_test_distortion_field_multileg_and_chip")],
		["decision_118_blackout_and_home_rest", Callable(self, "_test_decision_118_blackout_and_home_rest")],
	]:
		if not bool((tc[1] as Callable).call()): _cleanup(); return false
		print("[PASS CASE] walking_battle_handoff_test::%s" % str(tc[0]))
	_cleanup(); print("[WALKING BATTLE HANDOFF OK] 8/8 cases"); return true
