extends Node

## Item 143 (M204, Phase 6 Slice P6-7): Post-Battle Learn-a-Move Prompt, Evolution Scene & Flow tests.
## Real Input.parse_input_event F137 keyboard tests; isolated user://test/ DB; synthetic fictional labels only.

const AssetDBRef := preload("res://rom/asset_db.gd")
const DataPackRef := preload("res://rom/data_pack.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const GrowthRef := preload("res://creatures/growth.gd")
const BattleTextRef := preload("res://battle/battle_text.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const WorldClockRef := preload("res://world/world_clock.gd")
const MoveLearnPromptRef := preload("res://scenes/move_learn_prompt.gd")
const EvolutionSceneRef := preload("res://scenes/evolution_scene.gd")
const PostBattleFlowRef := preload("res://scenes/post_battle_flow.gd")
const MOVE_LEARN_TSCN := preload("res://scenes/move_learn_prompt.tscn")
const EVOLUTION_TSCN := preload("res://scenes/evolution_scene.tscn")
const WardensRef := preload("res://story/wardens.gd")
const InteriorViewRef := preload("res://world/interior/interior_view.gd")

const TEST_ROOT := "user://test/item143_post_battle_flow_test"
const SYNTH_CACHE := TEST_ROOT + "/synth_cache"
const TEST_DB := TEST_ROOT + "/post_battle.db"
const TEST_DB_TMP := TEST_ROOT + "/post_battle.db.tmp"
func _cleanup() -> void:
	DB.close(); DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
	AssetDBRef.clear_memory_cache()
	DataPackRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))
func _write_json(abs_path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(data)); f.close()
func _build_synth_cache() -> void:
	var root: String = ProjectSettings.globalize_path(SYNTH_CACHE)
	DataPackRef._remove_dir_recursive(root)
	_write_json(root.path_join("text/en/species.json"), {
		"92": "MistOrb", "93": "ShadeHand", "290": "BurrowBug", "291": "SwiftWing",
		"292": "HollowHusk", "608": "WickLamp", "609": "ChimeFlame", "856": "QuietCap", "857": "CalmBraid",
	})
	_write_json(root.path_join("text/en/moves.json"), {
		"33": "BumpHit", "45": "LowHum", "52": "SparkPuff", "85": "ArcZing",
		"188": "OozeBlob", "210": "TwinArc", "247": "DuskSphere", "300": "QuickMend",
	})
	_write_json(root.path_join("text/en/items.json"), {"4": "StdOrb", "108": "NightGem"})
	AssetDBRef.clear_memory_cache()
func _open_db(reset: bool) -> String:
	DB.close()
	if reset:
		for suf in ["", "-wal", "-shm"]:
			var ap: String = ProjectSettings.globalize_path(TEST_DB + suf)
			if FileAccess.file_exists(ap): DirAccess.remove_absolute(ap)
		var tp: String = ProjectSettings.globalize_path(TEST_DB_TMP)
		if FileAccess.file_exists(tp): DirAccess.remove_absolute(tp)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(TEST_DB, TEST_DB_TMP); DB.init_db()
	return "" if DB.is_open() else "failed to open isolated test DB"
func _synth_sp(dex: int) -> Dictionary:
	match dex:
		93: return {"dex": 93, "types": ["ghost", "poison"], "base_stats": {"hp": 45, "atk": 50, "def": 45, "spa": 115, "spd": 55, "spe": 95}, "abilities": [26], "growth_rate_id": GrowthRef.GROWTH_MEDIUM_SLOW}
		290: return {"dex": 290, "types": ["bug", "ground"], "base_stats": {"hp": 31, "atk": 45, "def": 90, "spa": 30, "spd": 30, "spe": 40}, "abilities": [14], "growth_rate_id": GrowthRef.GROWTH_MEDIUM_FAST}
		291: return {"dex": 291, "types": ["bug", "flying"], "base_stats": {"hp": 61, "atk": 90, "def": 45, "spa": 50, "spd": 50, "spe": 160}, "abilities": [3], "growth_rate_id": GrowthRef.GROWTH_MEDIUM_FAST}
		292: return {"dex": 292, "types": ["bug", "ghost"], "base_stats": {"hp": 1, "atk": 90, "def": 45, "spa": 30, "spd": 30, "spe": 40}, "abilities": [25], "growth_rate_id": GrowthRef.GROWTH_MEDIUM_FAST}
		609: return {"dex": 609, "types": ["ghost", "fire"], "base_stats": {"hp": 60, "atk": 55, "def": 90, "spa": 145, "spd": 90, "spe": 80}, "abilities": [18], "growth_rate_id": GrowthRef.GROWTH_MEDIUM_SLOW}
		857: return {"dex": 857, "types": ["psychic"], "base_stats": {"hp": 57, "atk": 40, "def": 65, "spa": 86, "spd": 73, "spe": 49}, "abilities": [131], "growth_rate_id": GrowthRef.GROWTH_SLOW}
		_: return {"dex": dex, "types": ["ghost", "poison"], "base_stats": {"hp": 30, "atk": 35, "def": 30, "spa": 100, "spd": 35, "spe": 80}, "abilities": [26], "growth_rate_id": GrowthRef.GROWTH_MEDIUM_SLOW}
func _synth_mv(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0}
		45: return {"id": 45, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 40, "priority": 0, "stat_changes": [{"stat": "atk", "change": -1}]}
		52: return {"id": 52, "type": "fire", "damage_class": "special", "power": 40, "accuracy": 100, "pp": 25, "priority": 0, "effect_chance": 10}
		85: return {"id": 85, "type": "electric", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15, "priority": 0, "effect_chance": 10}
		188: return {"id": 188, "type": "poison", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 10, "priority": 0, "effect_chance": 30}
		210: return {"id": 210, "type": "bug", "damage_class": "physical", "power": 40, "accuracy": 95, "pp": 20, "priority": 0, "description": "Gains power on consecutive hits."}
		247: return {"id": 247, "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 0, "pp": 15, "priority": 1}
		300: return {"id": 300, "type": "fairy", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "meta": {"healing": 50}}
		_: return {"id": mid, "type": "normal", "damage_class": "physical", "power": 50, "accuracy": 100, "pp": 20, "priority": 0}
func _make_mon(uid: String, dex: int, lv: int, move_ids: Array[int], opts: Dictionary = {}) -> RefCounted:
	var m := PokemonRef.new(); var sp: Dictionary = _synth_sp(dex)
	m.uid = uid; m.dex = dex; m.level = lv; m.nickname = str(opts.get("nickname", ""))
	m.ivs = [31, 31, 31, 31, 31, 31]; m.evs = [0, 0, 0, 0, 0, 0]; m.original_nature = 0; m.mint_nature = -1
	m.ability_slot = 0; m.ability_id = int((sp["abilities"] as Array)[0])
	m.gender = int(opts.get("gender", 1)); m.stamina = 100; m.friendship = 70
	m.caught_cell_x = 7; m.caught_cell_y = 11; m.caught_category = "cemetery"; m.caught_game_day = 2
	m.exp = GrowthRef.exp_for_level(int(sp.get("growth_rate_id", GrowthRef.GROWTH_MEDIUM_FAST)), lv)
	var mvs: Array[Dictionary] = []
	for i in range(move_ids.size()):
		var mid: int = move_ids[i]; var mpp: int = int(_synth_mv(mid).get("pp", 20))
		mvs.append({"move_id": mid, "pp": int(opts["pp_first"]) if (i == 0 and opts.has("pp_first")) else mpp, "pp_max": mpp})
	m.moves = mvs; m.recalc_stats(sp); m.current_hp = int(m.stats["hp"])
	return m
func _push_key(kc: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = pressed; ev.echo = false
		Input.parse_input_event(ev); Input.flush_buffered_events()
func _assert_all_focus_none(root: Node) -> String:
	if root is Control and (root as Control).focus_mode != Control.FOCUS_NONE:
		return "F137 violation: %s focus_mode=%d" % [root.name, (root as Control).focus_mode]
	for ch in root.get_children():
		var err: String = _assert_all_focus_none(ch)
		if not err.is_empty(): return err
	if get_viewport() != null and get_viewport().gui_get_focus_owner() != null:
		return "F137 violation: focus owner=%s" % get_viewport().gui_get_focus_owner().name
	return ""
func _move_ids(inst: RefCounted) -> Array[int]:
	var out: Array[int] = []
	for mv in (inst.get("moves") as Array): out.append(int((mv as Dictionary).get("move_id", 0)))
	return out
func _drop_node(n: Node) -> void:
	if n != null and is_instance_valid(n):
		if n.get_parent() != null: n.get_parent().remove_child(n)
		n.free()
func _case_schedule_and_text_helpers() -> String:
	var total: int = 0; var prev: int = 999
	for v in EvolutionSceneRef.SWAP_INTERVALS:
		if v <= 0 or v > prev: return "SWAP_INTERVALS not non-increasing positive"
		prev = v; total += v
	if total != EvolutionSceneRef.SWAP_FRAMES or EvolutionSceneRef.SWAP_INTERVALS.size() % 2 != 0:
		return "SWAP_INTERVALS sum=%d expected=%d" % [total, EvolutionSceneRef.SWAP_FRAMES]
	if EvolutionSceneRef.GLOW_FRAMES + EvolutionSceneRef.SWAP_FRAMES != EvolutionSceneRef.EVOLVING_FRAMES or EvolutionSceneRef.EVOLVING_FRAMES + EvolutionSceneRef.FLASH_FRAMES != EvolutionSceneRef.TOTAL_ANIM_FRAMES:
		return "frame constant sum mismatch"
	var st0: Dictionary = EvolutionSceneRef.compute_evo_frame_state(0)
	var st_s0: Dictionary = EvolutionSceneRef.compute_evo_frame_state(EvolutionSceneRef.GLOW_FRAMES)
	var st_end: Dictionary = EvolutionSceneRef.compute_evo_frame_state(EvolutionSceneRef.EVOLVING_FRAMES - 1)
	if str(st0["stage"]) != "glow" or str(st_s0["showing"]) != "from" or str(st_end["showing"]) != "to":
		return "evo frame state mismatch"
	for t in [
		BattleTextRef.move_learn_pending("{species:92}", 188), BattleTextRef.evolution_pending("{species:92}", 93),
		BattleTextRef.move_learn_prompt_ask("{species:92}", 188), BattleTextRef.move_learn_replaced("{species:92}", 33, 188),
		BattleTextRef.move_learn_skip_ask(188), BattleTextRef.move_learn_skipped("{species:92}", 188),
		BattleTextRef.evolution_started("{species:92}"), BattleTextRef.evolution_completed("{species:92}", 93),
		BattleTextRef.evolution_cancelled("{species:92}"), BattleTextRef.evolution_shed_appeared(292),
	]:
		if str(t).contains("(pending)"): return "stale (pending) template: %s" % str(t)
		var r: String = TextTokensRef.resolve(str(t), SYNTH_CACHE)
		if r.contains("{") or r.contains("}"): return "unresolved token: %s" % r
	var ms210: Dictionary = MoveLearnPromptRef.format_move_stats(_synth_mv(210))
	var ms247: Dictionary = MoveLearnPromptRef.format_move_stats(_synth_mv(247))
	var ms300: Dictionary = MoveLearnPromptRef.format_move_stats(_synth_mv(300))
	if str(ms210["effect_line"]) != "Gains power on consecutive hits." or str(ms247["acc_str"]) != "---" or not str(ms247["effect_line"]).contains("Priority +1") or not str(ms300["effect_line"]).contains("Restores"):
		return "move stat/effect mismatch"
	return "" if MoveLearnPromptRef.sanitize_text("a_b|c*d{e}") == "a b/cde" else "sanitize_text failed"
func _case_move_learn_replace_all_slots_f137() -> String:
	for slot in range(4):
		if _open_db(true) != "": return "open db failed"
		var mon: RefCounted = _make_mon("u_ml_%d" % slot, 92, 25, [33, 45, 52, 85], {"pp_first": 19})
		DB.add_to_party_or_box(mon)
		var prompt := MOVE_LEARN_TSCN.instantiate() as Control; add_child(prompt)
		var done: Array[Dictionary] = []
		prompt.connect("prompt_finished", func(r: Dictionary): done.append(r))
		prompt.call("open_prompt", mon, 188, {"cache_dir": SYNTH_CACHE, "no_rom": true, "db": DB, "move_lookup": Callable(self, "_synth_mv")})
		var ferr: String = _assert_all_focus_none(prompt)
		if ferr != "": _drop_node(prompt); return ferr
		var st0: Dictionary = prompt.call("get_state") as Dictionary
		if str(st0["state"]) != "ask_forget" or int(st0["yes_no_idx"]) != 0: _drop_node(prompt); return "slot %d ask default mismatch" % slot
		_push_key(KEY_ENTER)
		for _s in range(slot): _push_key(KEY_DOWN)
		if slot == 3: _push_key(KEY_DOWN); _push_key(KEY_UP)
		_push_key(KEY_Z)
		var st_r: Dictionary = prompt.call("get_state") as Dictionary
		if str(st_r["state"]) != "result" or not bool(st_r["learned"]) or int(st_r["replaced_slot"]) != slot or not (st_r["played_cues"] as Array).has("move_learned"):
			_drop_node(prompt); return "slot %d replace mismatch: %s" % [slot, str(st_r)]
		ferr = _assert_all_focus_none(prompt)
		if ferr != "": _drop_node(prompt); return ferr
		_push_key(KEY_SPACE); _drop_node(prompt)
		if done.size() != 1 or not bool(done[0]["learned"]) or int(done[0]["replaced_slot"]) != slot: return "slot %d finished mismatch" % slot
		if _open_db(false) != "": return "reopen db failed"
		var rel: RefCounted = DB.load_pokemon_instance("u_ml_%d" % slot)
		var exp_ids: Array[int] = [33, 45, 52, 85]; exp_ids[slot] = 188
		if rel == null or _move_ids(rel) != exp_ids: return "slot %d reload moves mismatch" % slot
		var nmd: Dictionary = (rel.get("moves") as Array)[slot] as Dictionary
		if int(nmd["pp"]) != 10 or (slot != 0 and int(((rel.get("moves") as Array)[0] as Dictionary)["pp"]) != 19): return "slot %d PP mismatch" % slot
	return ""
func _case_move_learn_skip_and_cancel_f137() -> String:
	if _open_db(true) != "": return "open db failed"
	var mon: RefCounted = _make_mon("u_skip", 92, 25, [33, 45, 52, 85], {"pp_first": 17})
	DB.add_to_party_or_box(mon)
	var p1 := MOVE_LEARN_TSCN.instantiate() as Control; add_child(p1)
	var d1: Array[Dictionary] = []; p1.connect("prompt_finished", func(r: Dictionary): d1.append(r))
	p1.call("open_prompt", mon, 188, {"cache_dir": SYNTH_CACHE, "no_rom": true, "db": DB, "move_lookup": Callable(self, "_synth_mv")})
	_push_key(KEY_ESCAPE)
	var sc: Dictionary = p1.call("get_state") as Dictionary
	if str(sc["state"]) != "confirm_skip" or int(sc["yes_no_idx"]) != 1: _drop_node(p1); return "skip confirm must default NO"
	_push_key(KEY_ENTER) # NO -> ask_forget
	if str((p1.call("get_state") as Dictionary)["state"]) != "ask_forget": _drop_node(p1); return "NO did not return to ask_forget"
	_push_key(KEY_DOWN); _push_key(KEY_ENTER); _push_key(KEY_UP); _push_key(KEY_ENTER); _push_key(KEY_ENTER); _drop_node(p1)
	if d1.size() != 1 or bool(d1[0]["learned"]): return "Path A skip learned=true"

	var p2 := MOVE_LEARN_TSCN.instantiate() as Control; add_child(p2)
	var d2: Array[Dictionary] = []; p2.connect("prompt_finished", func(r: Dictionary): d2.append(r))
	p2.call("open_prompt", DB.load_pokemon_instance("u_skip"), 247, {"cache_dir": SYNTH_CACHE, "no_rom": true, "db": DB, "move_lookup": Callable(self, "_synth_mv")})
	_push_key(KEY_Z)
	for _k in range(4): _push_key(KEY_S)
	_push_key(KEY_Z); _push_key(KEY_X) # DO NOT LEARN -> confirm_skip -> X back to pick_slot
	if str((p2.call("get_state") as Dictionary)["state"]) != "pick_slot": _drop_node(p2); return "X did not return to pick_slot"
	_push_key(KEY_X); _push_key(KEY_W); _push_key(KEY_Z); _push_key(KEY_Z); _drop_node(p2)
	if d2.size() != 1 or bool(d2[0]["learned"]): return "Path B skip learned=true"
	if _open_db(false) != "": return "reopen db failed"
	var rel: RefCounted = DB.load_pokemon_instance("u_skip")
	return "" if (rel != null and _move_ids(rel) == [33, 45, 52, 85] and int(((rel.get("moves") as Array)[0] as Dictionary)["pp"]) == 17) else "skip mutated moves/PP"
func _case_evolution_confirm_cancel_and_item_f137() -> String:
	if _open_db(true) != "": return "open db failed"
	DB.set_world_clock_minutes(3 * WorldClockRef.MINUTES_PER_DAY + 600) # Day 4
	var m_ok := _make_mon("u_e_ok", 92, 25, [33, 45, 52, 85]); var m_esc := _make_mon("u_e_esc", 92, 25, [33, 45, 52, 85])
	var m_x := _make_mon("u_e_x", 92, 25, [33, 45, 52, 85]); var m_item := _make_mon("u_e_item", 608, 41, [33, 45, 52, 85])
	var m_g8 := _make_mon("u_e_856", 856, 32, [33])
	for m in [m_ok, m_esc, m_x, m_item, m_g8]: DB.add_to_party_or_box(m)
	DB.set_inventory_item(2, 108, 2)
	var copts: Dictionary = {"cache_dir": SYNTH_CACHE, "species_lookup": Callable(self, "_synth_sp"), "move_lookup": Callable(self, "_synth_mv")}

	for pair in [[m_esc, KEY_ESCAPE, "ESC"], [m_x, KEY_X, "X"]]:
		var mon := pair[0] as RefCounted; var ent := {"uid": str(mon.get("uid")), "from_dex": 92, "to_dex": 93, "trigger": "level-up", "evo_result": {"can_evolve": true, "to_dex": 93}}
		var sc := EVOLUTION_TSCN.instantiate() as Control; add_child(sc)
		var out: Array[Dictionary] = []; sc.connect("evolution_finished", func(r: Dictionary): out.append(r))
		sc.call("open_evolution", mon, ent, {"cache_dir": SYNTH_CACHE, "no_rom": true, "auto_tick": false, "commit_cb": func(): return PostBattleFlowRef.commit_evolution(DB, ent, copts)})
		var ferr: String = _assert_all_focus_none(sc)
		if ferr != "": _drop_node(sc); return ferr
		_push_key(KEY_ENTER); sc.call("step_anim_frames_for_test", 40)
		if not bool((sc.call("get_state") as Dictionary)["cancel_chip_visible"]): _drop_node(sc); return "cancel chip hidden"
		_push_key(pair[1] as Key)
		var st_c: Dictionary = sc.call("get_state") as Dictionary
		if str(st_c["phase"]) != "cancelled" or not str(st_c["message"]).contains("stopped evolving") or not bool(st_c["from_visible"]): _drop_node(sc); return "%s cancel state mismatch" % str(pair[2])
		_push_key(KEY_ENTER); _drop_node(sc)
		if out.size() != 1 or bool(out[0]["evolved"]) or not bool(out[0]["cancelled"]): return "%s cancel payload mismatch" % str(pair[2])
	if int(DB.load_pokemon_instance("u_e_esc").get("dex")) != 92 or int(DB.load_pokemon_instance("u_e_x").get("dex")) != 92 or int((DB.get_pokedex_entry(93) as Dictionary).get("caught", 0)) != 0:
		return "cancelled evo mutated DB!"

	var ent_ok := {"uid": "u_e_ok", "from_dex": 92, "to_dex": 93, "trigger": "level-up", "evo_result": {"can_evolve": true, "to_dex": 93}}
	var sc_ok := EVOLUTION_TSCN.instantiate() as Control; add_child(sc_ok)
	var cries: Array[int] = []; sc_ok.connect("anim_cue", func(cn: String, pl: Dictionary): if cn == "evo_cry": cries.append(int(pl.get("dex", 0))))
	sc_ok.call("open_evolution", m_ok, ent_ok, {"cache_dir": SYNTH_CACHE, "no_rom": true, "auto_tick": false, "commit_cb": func(): return PostBattleFlowRef.commit_evolution(DB, ent_ok, copts)})
	_push_key(KEY_Z); sc_ok.call("step_anim_frames_for_test", EvolutionSceneRef.GLOW_FRAMES + 1)
	if not bool((sc_ok.call("get_state") as Dictionary)["from_sil_visible"]): _drop_node(sc_ok); return "from_sil hidden"
	sc_ok.call("step_anim_frames_for_test", EvolutionSceneRef.SWAP_INTERVALS[0])
	if not bool((sc_ok.call("get_state") as Dictionary)["to_sil_visible"]): _drop_node(sc_ok); return "to_sil hidden"
	sc_ok.call("step_anim_frames_for_test", EvolutionSceneRef.TOTAL_ANIM_FRAMES - (EvolutionSceneRef.GLOW_FRAMES + 1 + EvolutionSceneRef.SWAP_INTERVALS[0]))
	var st_d: Dictionary = sc_ok.call("get_state") as Dictionary
	if str(st_d["phase"]) != "done" or not bool(st_d["to_visible"]) or cries != [93] or not (st_d["played_cues"] as Array).has("evo_fanfare"):
		_drop_node(sc_ok); return "confirmed evo mismatch: %s cries=%s" % [str(st_d), str(cries)]
	_push_key(KEY_ENTER); _drop_node(sc_ok)

	var ent_it := {"uid": "u_e_item", "from_dex": 608, "to_dex": 609, "trigger": "use-item", "evo_result": {"can_evolve": true, "to_dex": 609, "consume_trigger_item": 108}}
	var sc_it := EVOLUTION_TSCN.instantiate() as Control; add_child(sc_it)
	sc_it.call("open_evolution", m_item, ent_it, {"cache_dir": SYNTH_CACHE, "no_rom": true, "auto_tick": false, "commit_cb": func(): return PostBattleFlowRef.commit_evolution(DB, ent_it, copts)})
	_push_key(KEY_ENTER); sc_it.call("step_anim_frames_for_test", 40)
	if bool((sc_it.call("get_state") as Dictionary)["cancel_chip_visible"]): _drop_node(sc_it); return "use-item showed cancel chip"
	_push_key(KEY_ESCAPE); _push_key(KEY_X)
	if str((sc_it.call("get_state") as Dictionary)["phase"]) != "evolving": _drop_node(sc_it); return "use-item evo wrongly cancelled"
	sc_it.call("step_anim_frames_for_test", EvolutionSceneRef.TOTAL_ANIM_FRAMES - 40); _push_key(KEY_ENTER); _drop_node(sc_it)

	var ent_g8 := {"uid": "u_e_856", "from_dex": 856, "to_dex": 857, "trigger": "level-up", "evo_result": {"can_evolve": true, "to_dex": 857}}
	var sc_g8 := EVOLUTION_TSCN.instantiate() as Control; add_child(sc_g8)
	var cries8: Array[int] = []; sc_g8.connect("anim_cue", func(cn: String, pl: Dictionary): if cn == "evo_cry": cries8.append(int(pl.get("dex", 0))))
	sc_g8.call("open_evolution", m_g8, ent_g8, {"cache_dir": SYNTH_CACHE, "no_rom": true, "auto_tick": false, "commit_cb": func(): return PostBattleFlowRef.commit_evolution(DB, ent_g8, copts)})
	_push_key(KEY_ENTER); sc_g8.call("step_anim_frames_for_test", EvolutionSceneRef.TOTAL_ANIM_FRAMES); _push_key(KEY_ENTER); _drop_node(sc_g8)
	if cries8 != [857]: return "#857 cry cue missing"

	if _open_db(false) != "": return "reopen db failed"
	var px93: Dictionary = DB.get_pokedex_entry(93) as Dictionary
	if int(DB.load_pokemon_instance("u_e_ok").get("dex")) != 93 or int(px93.get("caught", 0)) != 1 or str(px93.get("first_caught_category", "")) != "evolution" or int(px93.get("first_caught_game_day", 0)) != 4:
		return "reloaded #93/pokedex mismatch"
	if int(DB.load_pokemon_instance("u_e_item").get("dex")) != 609 or DB.get_inventory_qty(108) != 1 or int(DB.load_pokemon_instance("u_e_856").get("dex")) != 857:
		return "reloaded #609/#108/#857 mismatch"
	return "" if int(DB.load_pokemon_instance("u_e_esc").get("dex")) == 92 else "cancelled #92 drifted on reload"
func _case_shed_292_live_db_guards() -> String:
	var copts: Dictionary = {"cache_dir": SYNTH_CACHE, "species_lookup": Callable(self, "_synth_sp"), "move_lookup": Callable(self, "_synth_mv")}
	var stale: Dictionary = {"can_evolve": true, "to_dex": 291, "shed_dex": 292, "consume_bag_item": 4}
	if _open_db(true) != "": return "open A failed"
	DB.add_to_party_or_box(_make_mon("u_nb", 290, 20, [33]))
	var ra: Dictionary = PostBattleFlowRef.commit_evolution(DB, {"uid": "u_nb", "from_dex": 290, "to_dex": 291, "evo_result": stale}, copts)
	if not bool(ra.get("ok", false)) or bool(ra.get("shed_created", true)) or DB.load_pokemon_instance("u_nb_shed292") != null: return "no-ball created #292"
	if _open_db(true) != "": return "open B failed"
	DB.add_to_party_or_box(_make_mon("u_fp", 290, 20, [33]))
	for i in range(5): DB.add_to_party_or_box(_make_mon("u_f_%d" % i, 92, 10, [33]))
	DB.set_inventory_item(1, 4, 3)
	var rb: Dictionary = PostBattleFlowRef.commit_evolution(DB, {"uid": "u_fp", "from_dex": 290, "to_dex": 291, "evo_result": stale}, copts)
	if not bool(rb.get("ok", false)) or bool(rb.get("shed_created", true)) or DB.get_inventory_qty(4) != 3: return "full-party created #292 or consumed ball"
	if _open_db(true) != "": return "open C failed"
	DB.add_to_party_or_box(_make_mon("u_ok290", 290, 20, [33, 45])); DB.set_inventory_item(1, 4, 2)
	var rc: Dictionary = PostBattleFlowRef.commit_evolution(DB, {"uid": "u_ok290", "from_dex": 290, "to_dex": 291, "evo_result": {"can_evolve": true, "to_dex": 291}}, copts)
	if not bool(rc.get("ok", false)) or not bool(rc.get("shed_created", false)) or DB.get_inventory_qty(4) != 1: return "live #292 failed"
	if _open_db(false) != "": return "reopen C failed"
	var m292: RefCounted = DB.load_pokemon_instance("u_ok290_shed292")
	if m292 == null or int(m292.get("dex")) != 292 or int(m292.get("current_hp")) != 1 or int(m292.get("ability_id")) != 25 or str(m292.get("location")) != "party": return "reloaded #292 invalid"
	return "" if (int((DB.get_pokedex_entry(291) as Dictionary).get("caught", 0)) == 1 and int((DB.get_pokedex_entry(292) as Dictionary).get("caught", 0)) == 1) else "pokedex #291/#292 missing"
func _case_post_battle_flow_e2e_order_and_overflow() -> String:
	if _open_db(true) != "": return "open db failed"
	DB.set_world_clock_minutes(2 * WorldClockRef.MINUTES_PER_DAY + 480) # Day 3
	DB.add_to_party_or_box(_make_mon("u_290", 290, 20, [33, 45, 52, 85]))
	DB.add_to_party_or_box(_make_mon("u_92", 92, 25, [33, 45, 52, 85]))
	DB.set_inventory_item(1, 4, 2)
	var empty_done: Array[bool] = []
	if PostBattleFlowRef.open_overlay(self, DB, {}, func(_s: Dictionary): empty_done.append(true)) != null or empty_done.size() != 1:
		return "empty outcome should complete immediately"
	var dummy_view := Node.new(); dummy_view.process_mode = Node.PROCESS_MODE_INHERIT; add_child(dummy_view)
	var outcome: Dictionary = {
		"ended": true, "winner": 0, "end_reason": "ko", "zone": "cemetery",
		"pending_move_learns": [{"uid": "u_290", "dex": 290, "move_id": 188}, {"uid": "u_290", "dex": 290, "move_id": 188}],
		"pending_evolutions": [
			{"uid": "u_290", "from_dex": 290, "to_dex": 291, "trigger": "level-up", "evo_result": {"can_evolve": true, "to_dex": 291}},
			{"uid": "u_92", "from_dex": 92, "to_dex": 93, "trigger": "level-up", "evo_result": {"can_evolve": true, "to_dex": 93}},
		],
	}
	var finished: Array[Dictionary] = []
	var flow: Control = PostBattleFlowRef.open_overlay(self, DB, outcome, func(s: Dictionary): finished.append(s), dummy_view, {
		"cache_dir": SYNTH_CACHE, "no_rom": true, "auto_tick": false,
		"species_lookup": Callable(self, "_synth_sp"), "move_lookup": Callable(self, "_synth_mv"),
		"learnset_lookup": func(dx: int) -> Array: return [{"level": 0, "move_id": 210}] if dx == 291 else [],
	})
	if flow == null or dummy_view.process_mode != Node.PROCESS_MODE_DISABLED: _drop_node(dummy_view); return "overlay did not pause view"
	if str(flow.call("get_active_kind")) != "move_learn": _drop_node(dummy_view); return "expected move_learn first"
	_push_key(KEY_ENTER); _push_key(KEY_ENTER); _push_key(KEY_ENTER) # slot 0: 33 -> 188
	if _move_ids(DB.load_pokemon_instance("u_290")) != [188, 45, 52, 85]: _drop_node(dummy_view); return "step 1 not saved"
	if str(flow.call("get_active_kind")) != "evolution": _drop_node(dummy_view); return "expected evo #1 second"
	var evo1: Control = flow.call("get_active_scene") as Control
	_push_key(KEY_Z); evo1.call("step_anim_frames_for_test", EvolutionSceneRef.TOTAL_ANIM_FRAMES)
	if int((evo1.call("get_state") as Dictionary)["msg_count"]) != 2: _drop_node(dummy_view); return "missing #292 done line"
	_push_key(KEY_Z); _push_key(KEY_Z)
	if str(flow.call("get_active_kind")) != "move_learn": _drop_node(dummy_view); return "evo overflow 210 did not precede evo #2"
	_push_key(KEY_Z); _push_key(KEY_DOWN); _push_key(KEY_Z); _push_key(KEY_Z) # slot 1: 45 -> 210
	if str(flow.call("get_active_kind")) != "evolution": _drop_node(dummy_view); return "expected evo #2 fourth"
	var evo2: Control = flow.call("get_active_scene") as Control
	_push_key(KEY_Z); evo2.call("step_anim_frames_for_test", 50); _push_key(KEY_X); _push_key(KEY_Z)
	var restored: bool = (dummy_view.process_mode == Node.PROCESS_MODE_INHERIT); _drop_node(dummy_view)
	if not restored or finished.size() != 1 or finished[0].get("step_order", []) != ["move:u_290:188", "evo:u_290:290->291", "move:u_290:210", "evo:u_92:92->93"]:
		return "flow finish/order mismatch: %s" % str(finished)
	if _open_db(false) != "": return "reopen db failed"
	var r291 := DB.load_pokemon_instance("u_290"); var r292 := DB.load_pokemon_instance("u_290_shed292"); var r92 := DB.load_pokemon_instance("u_92")
	if r291 == null or int(r291.get("dex")) != 291 or _move_ids(r291) != [188, 210, 52, 85]: return "reloaded #291 mismatch"
	if r292 == null or int(r292.get("dex")) != 292 or _move_ids(r292) != [188, 45, 52, 85] or DB.get_inventory_qty(4) != 1: return "reloaded #292/ball mismatch"
	return "" if (r92 != null and int(r92.get("dex")) == 92 and int((DB.get_pokedex_entry(93) as Dictionary).get("caught", 0)) == 0) else "cancelled u_92 drifted"
func _case_main_post_battle_wiring() -> String:
	if _open_db(true) != "": return "open db failed"
	DB.add_to_party_or_box(_make_mon("u_m92", 92, 25, [33, 45, 52, 85]))
	var main_n := (load("res://scenes/main.gd") as GDScript).new() as Node2D
	main_n.set_meta("skip_ready_boot", true); add_child(main_n)
	var sv := Node2D.new(); sv.visible = false; sv.process_mode = Node.PROCESS_MODE_DISABLED; main_n.add_child(sv)
	var clk := WorldClockRef.new(); clk.set_minutes(600, false); clk.set_running(false)
	var done: Array[Dictionary] = []; main_n.connect("walking_battle_completed", func(s: Dictionary): done.append(s))
	main_n.set("_active_battle_ctx", {"source_view": sv, "cache_dir": SYNTH_CACHE, "no_rom": true, "clock": clk, "saved_clk_min": 600, "was_clk_running": true, "move_lookup": Callable(self, "_synth_mv"), "species_lookup": Callable(self, "_synth_sp"), "auto_tick": false, "deferred_repel_expiry": {}})
	main_n.call("_on_walking_battle_finished", {"ended": true, "winner": 0, "end_reason": "ko", "pending_move_learns": [{"uid": "u_m92", "dex": 92, "move_id": 188}], "pending_evolutions": []})
	var pbf: Node = main_n.call("get_active_post_battle_flow") as Node
	if pbf == null or not bool(main_n.call("is_battle_handoff_active")) or sv.visible or sv.process_mode != Node.PROCESS_MODE_DISABLED or clk.is_running() or not done.is_empty():
		_drop_node(main_n); return "main failed to hold source_view/clock/signal during PostBattleFlow"
	if main_n.call("open_pc_box_overlay", sv, false, {"no_rom": true}) != null:
		_drop_node(main_n); return "PC box overlay must be blocked during PostBattleFlow"
	_push_key(KEY_ENTER); _push_key(KEY_ENTER); _push_key(KEY_ENTER)
	var ok_res: bool = (done.size() == 1 and sv.visible and sv.process_mode == Node.PROCESS_MODE_INHERIT and clk.is_running() and not bool(main_n.call("is_battle_handoff_active")) and main_n.call("get_active_post_battle_flow") == null and _move_ids(DB.load_pokemon_instance("u_m92"))[0] == 188)
	if not ok_res: _drop_node(main_n); return "main failed to resume cleanly after PostBattleFlow"
	# Blackout (winner == 1) must skip PostBattleFlow immediately.
	sv.visible = false; sv.process_mode = Node.PROCESS_MODE_DISABLED; done.clear()
	main_n.set("_active_battle_ctx", {"source_view": sv, "is_interior": false, "place_id": "city:washington-dc", "cache_dir": SYNTH_CACHE, "no_rom": true, "clock": clk, "saved_clk_min": 600, "was_clk_running": false, "species_lookup": Callable(self, "_synth_sp")})
	main_n.call("_on_walking_battle_finished", {"ended": true, "winner": 1, "end_reason": "ko", "pending_move_learns": [{"uid": "u_m92", "dex": 92, "move_id": 247}], "pending_evolutions": []})
	var bo_ok: bool = (done.size() == 1 and bool(done[0].get("blacked_out", false)) and main_n.call("get_active_post_battle_flow") == null)
	_drop_node(main_n)
	return "" if bo_ok else "blackout did not bypass PostBattleFlow"
func _push_mouse_left_click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pressed; ev.position = pos; ev.global_position = pos
		Input.parse_input_event(ev); Input.flush_buffered_events()
func _case_main_warden_and_keystone_dialogue_boxes() -> String:
	var cfg: Dictionary = WardensRef.load_config()
	var dex_w: Dictionary = WardensRef.get_warden("warden_middle_atlantic")
	var dex_vlines: Array = ((dex_w.get("dialogue", {}) as Dictionary).get("victory_lines", []) as Array)
	var cfg_kl: Array = cfg.get("keystone_lines", []) as Array if cfg.get("keystone_lines") is Array else []
	for close_mode in ["key", "mouse"]:
		if _open_db(true) != "": return "open db failed (%s)" % close_mode
		for wid in ["warden_new_england", "warden_south_atlantic", "warden_east_south_central", "warden_west_south_central"]:
			WardensRef.record_warden_win(DB, wid, false, 2 if wid == "warden_east_south_central" else 0)
		var main_n := (load("res://scenes/main.gd") as GDScript).new() as Node2D
		main_n.set_meta("skip_ready_boot", true); add_child(main_n)
		var iv := InteriorViewRef.new(); main_n.add_child(iv)
		iv.load_interior("new-york:grand-central", 0, SYNTH_CACHE, true)
		iv.enable_walking(Vector2i(6, 13), "N", {"place_id": "city:new-york"}, null, DB)
		iv.visible = false; iv.process_mode = Node.PROCESS_MODE_DISABLED
		var clk := WorldClockRef.new(); clk.set_minutes(720, false); clk.set_running(false)
		main_n.set("_active_battle_ctx", {
			"source_view": iv, "is_interior": true, "place_id": "city:new-york",
			"cache_dir": SYNTH_CACHE, "no_rom": true, "clock": clk, "saved_clk_min": 720, "was_clk_running": false,
			"is_trainer": true, "warden_id": "warden_middle_atlantic", "warden_rematch": false, "warden_wave": 0,
			"deferred_repel_expiry": {},
		})
		main_n.call("_on_walking_battle_finished", {"ended": true, "winner": 0, "end_reason": "ko"})
		var dbox: Control = iv.get_dialogue_box()
		if dbox == null or not dbox.is_open():
			_drop_node(main_n); return "(%s): Dex victory dialogue box did not open" % close_mode
		if str(dbox.call("current_speaker")) != "Dex Ocampo":
			var got_sp: String = str(dbox.call("current_speaker"))
			_drop_node(main_n); return "(%s): expected speaker 'Dex Ocampo', got '%s'" % [close_mode, got_sp]
		if (dbox.call("get_all_lines") as Array).size() != 3 or dex_vlines.size() != 3:
			var got_n: int = (dbox.call("get_all_lines") as Array).size()
			_drop_node(main_n); return "(%s): expected 3 Dex victory lines, got %d" % [close_mode, got_n]
		if str(dbox.call("current_text")) != str(dex_vlines[0]):
			_drop_node(main_n); return "(%s): Dex line 0 mismatch: %s" % [close_mode, str(dbox.call("current_text"))]
		_push_key(KEY_ENTER)
		if str(dbox.call("current_text")) != str(dex_vlines[1]):
			_drop_node(main_n); return "(%s): Dex line 1 mismatch: %s" % [close_mode, str(dbox.call("current_text"))]
		_push_key(KEY_ENTER)
		if str(dbox.call("current_text")) != str(dex_vlines[2]):
			_drop_node(main_n); return "(%s): Dex line 2 mismatch: %s" % [close_mode, str(dbox.call("current_text"))]
		# Close Dex's box with key or left click -> Keystone box must open at line 0 with NO speaker!
		if close_mode == "key":
			_push_key(KEY_ENTER)
		else:
			_push_mouse_left_click(Vector2(480, 200))
		if not bool(dbox.call("is_open")) or not str(dbox.call("current_speaker")).is_empty() or (dbox.call("get_all_lines") as Array).size() != 2 or cfg_kl.size() != 2:
			var sp2: String = str(dbox.call("current_speaker")); var n2: int = (dbox.call("get_all_lines") as Array).size(); var op2: bool = bool(dbox.call("is_open"))
			_drop_node(main_n); return "(%s): Keystone box mismatch: open=%s speaker='%s' lines=%d" % [close_mode, str(op2), sp2, n2]
		if str(dbox.call("current_text")) != str(cfg_kl[0]):
			var t2: String = str(dbox.call("current_text"))
			_drop_node(main_n); return "(%s): closing box 1 skipped Keystone line 0 (got '%s')" % [close_mode, t2]
		_push_key(KEY_ENTER)
		if str(dbox.call("current_text")) != str(cfg_kl[1]):
			_drop_node(main_n); return "(%s): Keystone line 1 mismatch: %s" % [close_mode, str(dbox.call("current_text"))]
		_push_key(KEY_ENTER)
		if bool(dbox.call("is_open")):
			_drop_node(main_n); return "(%s): Keystone box did not close after line 2" % close_mode
		# Ordinary non-warden post-battle box opens with NO speaker, and ordinary trainer win opens no Warden box
		iv.visible = false; iv.process_mode = Node.PROCESS_MODE_DISABLED
		main_n.set("_active_battle_ctx", {
			"source_view": iv, "is_interior": true, "place_id": "city:new-york",
			"cache_dir": SYNTH_CACHE, "no_rom": true, "clock": clk, "saved_clk_min": 720, "was_clk_running": false,
			"is_trainer": false, "alpha_post_line": "The street settles back into quiet.", "deferred_repel_expiry": {},
		})
		main_n.call("_on_walking_battle_finished", {"ended": true, "winner": 0, "end_reason": "ko"})
		if not bool(dbox.call("is_open")) or not str(dbox.call("current_speaker")).is_empty() or str(dbox.call("current_text")) != "The street settles back into quiet.":
			var sp3: String = str(dbox.call("current_speaker")); var op3: bool = bool(dbox.call("is_open"))
			_drop_node(main_n); return "(%s): ordinary post-battle box mismatch: open=%s speaker='%s'" % [close_mode, str(op3), sp3]
		_push_key(KEY_ENTER)
		if bool(dbox.call("is_open")):
			_drop_node(main_n); return "(%s): ordinary post-battle box did not close" % close_mode
		iv.visible = false; iv.process_mode = Node.PROCESS_MODE_DISABLED
		main_n.set("_active_battle_ctx", {
			"source_view": iv, "is_interior": true, "place_id": "city:new-york",
			"cache_dir": SYNTH_CACHE, "no_rom": true, "clock": clk, "saved_clk_min": 720, "was_clk_running": false,
			"is_trainer": true, "battle_id": "none", "quest_id": "none", "deferred_repel_expiry": {},
		})
		main_n.call("_on_walking_battle_finished", {"ended": true, "winner": 0, "end_reason": "ko"})
		if bool(dbox.call("is_open")):
			_drop_node(main_n); return "(%s): ordinary trainer win unexpectedly opened dialogue box" % close_mode
		_drop_node(main_n)
	return ""
func run_test() -> bool:
	_build_synth_cache()
	var cases: Array = [
		["schedule_and_text_helpers", Callable(self, "_case_schedule_and_text_helpers")],
		["move_learn_replace_all_slots_f137", Callable(self, "_case_move_learn_replace_all_slots_f137")],
		["move_learn_skip_and_cancel_f137", Callable(self, "_case_move_learn_skip_and_cancel_f137")],
		["evolution_confirm_cancel_and_item_f137", Callable(self, "_case_evolution_confirm_cancel_and_item_f137")],
		["shed_292_live_db_guards", Callable(self, "_case_shed_292_live_db_guards")],
		["post_battle_flow_e2e_order_and_overflow", Callable(self, "_case_post_battle_flow_e2e_order_and_overflow")],
		["main_post_battle_wiring", Callable(self, "_case_main_post_battle_wiring")],
		["main_warden_and_keystone_dialogue_boxes", Callable(self, "_case_main_warden_and_keystone_dialogue_boxes")],
	]
	var all_ok: bool = true
	for c in cases:
		var err: String = str((c[1] as Callable).call())
		if not err.is_empty():
			printerr("[post_battle_flow_test] FAIL %s: %s" % [str(c[0]), err]); all_ok = false
	_cleanup()
	return all_ok
