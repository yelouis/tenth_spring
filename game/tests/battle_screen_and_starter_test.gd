extends Node

# Comprehensive CI-safe tests for Item 123 (Slice 15: BattleEngine, BattleScene 960x640,
# --battle-demo CLI refusal, and First-Partner Pick modal & once-only persistence).
# Uses synthetic lookups and isolated user://test/item123_* DBs only (zero ROM / data-pack
# cache dependency; zero protected save access; zero Nintendo names).

const BattleRandomRef := preload("res://battle/battle_random.gd")
const FieldEffectsRef := preload("res://battle/field_effects.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const GrowthRef := preload("res://creatures/growth.gd")
const ScreenshotConfigRef := preload("res://scripts/screenshot_config.gd")

const ENGINE_PATH: String = "res://battle/battle_engine.gd"
const BATTLE_SCENE_PATH: String = "res://scenes/battle_scene.tscn"
const STARTER_SCENE_PATH: String = "res://scenes/starter_pick_modal.tscn"
const STARTER_SCRIPT_PATH: String = "res://scenes/starter_pick_modal.gd"
const DEMO_CFG_PATH: String = "res://scripts/battle_demo_config.gd"

const CATCH_DB_PATH: String = "user://test/item123_catch/catch.db"
const KO_DB_PATH: String = "user://test/item123_ko/ko.db"
const STARTER_DB_PATH: String = "user://test/item123_starter/starter.db"
const EMPTY_CACHE_DIR: String = "user://test/item123_empty_cache"

const EXPECTED_FALLBACK_FORMS: Dictionary = {
	421: 421, 716: 716, 10013: 351, 10014: 351, 10015: 351, 10017: 555, 10018: 648, 10025: 678,
	10026: 681, 10117: 658, 10120: 718, 10127: 746, 10136: 774, 10143: 778, 10178: 555, 10182: 845,
	10183: 845, 10185: 875, 10186: 876, 10187: 877, 10188: 888, 10189: 889, 10248: 902,
}
const EXPECTED_EMERALD_RECTS: Dictionary = {
	"EnemyHealthbox": Rect2(0.0, 24.0, 176.0, 30.0),
	"PlayerHealthbox": Rect2(784.0, 528.0, 176.0, 50.0),
	"BottomBox": Rect2(0.0, 584.0, 960.0, 56.0),
}
const EXPECTED_ZONE_BGS: Dictionary = {
	"cemetery": "stadium_ghost", "ruins": "mountain", "hospital": "building",
	"institutional": "plain", "retail": "plain", "downtown": "plain",
	"parkland": "grass", "wilds": "long_grass", "waterfront": "sand",
	"industrial": "plain", "residential": "plain",
}

var _sp_ovr: Dictionary = {}


func _synth_sp(dex: int) -> Dictionary:
	var c: Dictionary = _sp_ovr.get(dex, {})
	var b := {"hp": int(c.get("hp", 80)), "atk": int(c.get("atk", 80)), "def": int(c.get("def", 80)), "spa": int(c.get("spa", 80)), "spd": int(c.get("spd", 80)), "spe": int(c.get("spe", 80))}
	var out := {
		"dex": int(c.get("dex", dex)), "base_stats": b, "types": c.get("types", ["normal"]),
		"abilities": c.get("abilities", [35]), "catch_rate": int(c.get("catch_rate", 190)),
		"weight_hg": int(c.get("weight_hg", 500)), "base_exp": int(c.get("base_exp", 62)),
		"growth_rate_id": int(c.get("growth_rate_id", GrowthRef.GROWTH_MEDIUM_SLOW)),
		"gender_rate": int(c.get("gender_rate", 4)), "base_happiness": int(c.get("base_happiness", 70)),
		"ev_yield": c.get("ev_yield", {"spa": 1}),
	}
	if c.has("mega_forms"): out["mega_forms"] = c["mega_forms"]
	return out


func _synth_mv(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		85: return {"id": 85, "effect_type": "Move", "type": "electric", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		150: return {"id": 150, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}
		188: return {"id": 188, "effect_type": "Move", "type": "poison", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		247: return {"id": 247, "effect_type": "Move", "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9210: return {"id": 9210, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 20, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "secondaries": [{"chance": 100, "status": 1}], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_mon(uid: String, dex: int, lv: int, move_ids: Array[int], opts: Dictionary = {}) -> RefCounted:
	var m: RefCounted = PokemonRef.new()
	m.uid = uid; m.dex = dex; m.level = lv
	var ivs_arr: Array[int] = [31, 31, 31, 31, 31, 31]
	var evs_arr: Array[int] = [0, 0, 0, 0, 0, 0]
	m.ivs = ivs_arr; m.evs = evs_arr
	m.original_nature = int(opts.get("nature", 0)); m.mint_nature = int(opts.get("mint_nature", -1))
	m.ability_id = int(opts.get("ability_id", 35)); m.ability_slot = int(opts.get("ability_slot", 0))
	m.gender = int(opts.get("gender", 1)); m.stamina = int(opts.get("stamina", 100))
	m.friendship = int(opts.get("friendship", 70)); m.held_item_id = int(opts.get("held_item_id", 0))
	m.status = int(opts.get("status", 0))
	m.exp = int(opts.get("exp", GrowthRef.exp_for_level(GrowthRef.GROWTH_MEDIUM_SLOW, lv)))
	var mvs: Array[Dictionary] = []
	for mid in move_ids:
		var mpp: int = int(_synth_mv(mid).get("pp", 10))
		mvs.append({"move_id": mid, "pp": mpp, "pp_max": mpp})
	m.moves = mvs
	m.recalc_stats(_synth_sp(dex))
	m.current_hp = int(opts.get("current_hp", int(m.stats["hp"])))
	return m


func _clean_db_files(db_path: String) -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var p: String = db_path + suf
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)


func _restore_default_db() -> void:
	DB.close()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _open_isolated_db(db_path: String, wipe_first: bool = true) -> String:
	if wipe_first: _clean_db_files(db_path)
	else: DB.close()
	DB.configure_paths(db_path, db_path + ".tmp")
	if not DB.assert_test_safe(): return "DB.assert_test_safe rejected %s" % db_path
	DB.init_db()
	return "" if DB.is_open() else "failed to open isolated DB %s" % db_path


func _rect_exact(a: Rect2, b: Rect2) -> bool:
	return absf(a.position.x - b.position.x) <= 0.001 and absf(a.position.y - b.position.y) <= 0.001 \
		and absf(a.size.x - b.size.x) <= 0.001 and absf(a.size.y - b.size.y) <= 0.001


func _color_approx(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) <= 0.005 and absf(a.g - b.g) <= 0.005 \
		and absf(a.b - b.b) <= 0.005 and absf(a.a - b.a) <= 0.005


func _case_battle_engine_headless_isolation() -> String:
	if not ResourceLoader.exists(ENGINE_PATH): return "missing %s" % ENGINE_PATH
	var src: String = FileAccess.get_file_as_string(ENGINE_PATH)
	if src.is_empty(): return "empty %s" % ENGINE_PATH
	for forbidden in ["SceneTree", "MapViewer", "PlayerWalker"]:
		if src.contains(forbidden):
			return "headless isolation violation in %s: forbidden reference '%s'" % [ENGINE_PATH, forbidden]
	if not src.contains("extends RefCounted"): return "%s must extend RefCounted" % ENGINE_PATH

	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	if eng_script == null: return "failed to load %s" % ENGINE_PATH
	var eng: Variant = eng_script.new(BattleRandomRef.create_seeded(20261201), EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	if not (eng is RefCounted) or (eng is Node): return "BattleEngine must be pure RefCounted"

	var fb_map: Dictionary = eng_script.call("get_form_sprite_fallback_map") as Dictionary
	if fb_map.size() != 23: return "expected 23 form-sprite fallbacks (20 battle + 3 female), got %d" % fb_map.size()
	for pid in EXPECTED_FALLBACK_FORMS.keys():
		var exp_base: int = int(EXPECTED_FALLBACK_FORMS[pid])
		if not fb_map.has(pid) or int(fb_map[pid]) != exp_base:
			return "fallback map mismatch for pid=%d: got=%s exp=%d" % [pid, str(fb_map.get(pid, -1)), exp_base]
		var form_arg: String = "sunshine" if pid == 421 else ("active" if pid == 716 else "")
		var rt: Dictionary = eng_script.call("resolve_sprite_target", exp_base, pid, form_arg) as Dictionary
		if int(rt.get("dex", -1)) != exp_base or bool(rt.get("is_mega", true)) or not bool(rt.get("uses_base_fallback", false)):
			return "resolve_sprite_target failed fallback for pid=%d: %s" % [pid, str(rt)]
	var mega_t: Dictionary = eng_script.call("resolve_sprite_target", 94, 10038, "mega") as Dictionary
	if int(mega_t.get("dex", -1)) != 10038 or not bool(mega_t.get("is_mega", false)) or bool(mega_t.get("uses_base_fallback", true)):
		return "resolve_sprite_target failed Mega #10038 check: %s" % str(mega_t)
	return ""


func _case_battle_engine_e2e_catch_and_db_reload() -> String:
	if not ResourceLoader.exists(ENGINE_PATH): return "missing %s" % ENGINE_PATH
	var oerr: String = _open_isolated_db(CATCH_DB_PATH, true)
	if oerr != "": return oerr
	_sp_ovr = {
		607: {"hp": 90, "atk": 65, "def": 70, "spa": 55, "spd": 70, "spe": 90, "types": ["normal"], "catch_rate": 190, "ev_yield": {"spa": 1}},
		708: {"hp": 110, "atk": 60, "def": 70, "spa": 50, "spd": 70, "spe": 50, "types": ["grass", "ghost"], "catch_rate": 255, "base_exp": 62, "ev_yield": {"spa": 1}},
	}
	var p0: RefCounted = _make_mon("s15_p0", 607, 20, [85, 247], {"gender": 1, "stamina": 100, "exp": 6200})
	DB.call("save_pokemon_instance", p0)
	DB.call("set_party_slots", ["s15_p0"])
	DB.call("add_inventory_item", 3, 2, 5)
	DB.call("add_inventory_item", 2, 17, 3)
	DB.call("save_battle_settings", {"difficulty": "standard", "has_keystone": 0, "field_effects_enabled": 1})
	if _open_isolated_db(CATCH_DB_PATH, false) != "": return "reopen before catch battle failed"

	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	var policy_rng: RefCounted = BattleRandomRef.create_policy({
		"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100,
		"speed_tie": 0, "secondary": 0, "paralysis": "never", "crit_capture": 255, "catch_shake": 0,
	})
	var eng: RefCounted = eng_script.new(policy_rng, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	var wild: RefCounted = _make_mon("s15_w708", 708, 12, [9210], {"gender": 2})
	var start_p_hp: int = int((DB.call("get_party") as Array)[0].get("current_hp"))
	var start_w_hp: int = int(wild.get("current_hp"))

	var sres: Dictionary = eng.call("start_wild_battle_from_db", DB, wild, {"zone": "cemetery", "place_field_id": "cemetery", "seed": 15001, "weariness_enabled": true}) as Dictionary
	if not bool(sres.get("ok", false)) or str(sres.get("state", "")) != "INTRO":
		return "start_wild_battle_from_db failed: %s" % str(sres)
	if not bool(sres.get("is_ghost_encounter", false)) or str(sres.get("opponent_ai_tier", "")) != "WILD":
		return "expected ghost encounter + WILD AI tier: %s" % str(sres)

	var intro_tpls: Array = (eng.call("get_ui_snapshot") as Dictionary).get("pending_message_templates", []) as Array
	if intro_tpls.size() != 2 or str(intro_tpls[0]) != "A wild {species:708} appeared!":
		return "intro message templates mismatch: %s" % str(intro_tpls)
	var adv1: Dictionary = eng.call("advance_message") as Dictionary
	var adv2: Dictionary = eng.call("advance_message") as Dictionary
	if not bool(adv1.get("has_more", false)) or bool(adv2.get("has_more", true)) or str(adv2.get("state", "")) != "MENU":
		return "advance_message INTRO->MENU transition failed"
	if not bool(eng.call("open_submenu", "FIGHT")) or not bool(eng.call("back_to_menu")) or not bool(eng.call("open_submenu", "BAG")):
		return "submenu transitions MENU<->FIGHT/BAG failed"
	var bag_list: Array = eng.call("get_available_bag_items") as Array
	if bag_list.size() != 2 or int((bag_list[0] as Dictionary).get("item_id", 0)) != 2:
		return "get_available_bag_items mismatch: %s" % str(bag_list)
	if bool((eng.call("submit_player_choice", "ball 13") as Dictionary).get("ok", true)):
		return "expected refusal for throwing unowned ball 13"

	var t1: Dictionary = eng.call("submit_player_choice", "move 1") as Dictionary
	if not bool(t1.get("ok", false)) or bool(t1.get("ended", true)) or str(t1.get("state", "")) != "MESSAGE_QUEUE":
		return "Turn 1 failed: %s" % str(t1)
	if not (t1.get("message_templates", []) as Array).has("{species:607} used {move:85}!"):
		return "Turn 1 missing move template: %s" % str(t1.get("message_templates", []))
	var t1_snap: Dictionary = t1.get("snapshot", {}) as Dictionary
	var mid_p_hp: int = int((t1_snap.get("player", {}) as Dictionary).get("hp", -1))
	var mid_w_hp: int = int((t1_snap.get("enemy", {}) as Dictionary).get("hp", -1))
	if mid_p_hp >= start_p_hp or mid_w_hp >= start_w_hp or int((t1_snap.get("player", {}) as Dictionary).get("status", 0)) != 1:
		return "Turn 1 damage/status mismatch: p=%d/%d w=%d/%d" % [mid_p_hp, start_p_hp, mid_w_hp, start_w_hp]

	var t2: Dictionary = eng.call("submit_player_choice", "ball 2") as Dictionary
	if not bool(t2.get("ok", false)) or not bool(t2.get("ended", false)) or str(t2.get("end_reason", "")) != "caught":
		return "Turn 2 catch failed: %s" % str(t2)
	var t2_tpls: Array = t2.get("message_templates", []) as Array
	if not t2_tpls.has("You threw {item:2}!") or not t2_tpls.has("Gotcha! {species:708} was caught!"):
		return "Turn 2 catch templates mismatch: %s" % str(t2_tpls)

	var cres: Dictionary = eng.call("commit_outcome_to_db", DB, {
		"caught_area_id": "hood:washington-dc:georgetown", "caught_cell_x": 14, "caught_cell_y": -22,
		"caught_category": "cemetery", "caught_game_day": 5, "learnset": [],
	}) as Dictionary
	if not bool(cres.get("ok", false)) or not bool((eng.call("commit_outcome_to_db", DB, {}) as Dictionary).get("ok", false)):
		return "commit_outcome_to_db failed: %s" % str(cres)

	if _open_isolated_db(CATCH_DB_PATH, false) != "": return "reopen after catch battle failed"
	var p_re: Array = DB.call("get_party") as Array
	if p_re.size() != 2: return "expected party size 2 after catch reload, got %d" % p_re.size()
	var rp0: Object = p_re[0]; var rp1: Object = p_re[1]
	var rp0_m0: Dictionary = (rp0.get("moves") as Array)[0]
	if int(rp0.get("current_hp")) != mid_p_hp or int(rp0.get("status")) != 1 or int(rp0_m0["pp"]) != 14 or int(rp0.get("stamina")) != 96 or int(rp0.get("exp")) <= 6200 or int((rp0.get("evs") as Array)[3]) != 1:
		return "reloaded player slot 0 mismatch: hp=%d st=%d pp=%d stam=%d" % [int(rp0.get("current_hp")), int(rp0.get("status")), int(rp0_m0["pp"]), int(rp0.get("stamina"))]
	if int(DB.call("get_inventory_qty", 2, 3)) != 4:
		return "expected bag ball 2 qty=4 after catch reload, got %d" % int(DB.call("get_inventory_qty", 2, 3))
	if int(rp1.get("dex")) != 708 or int(rp1.get("current_hp")) != mid_w_hp or int(rp1.get("ball_item_id")) != 2 or str(rp1.get("caught_category")) != "cemetery" or int(rp1.get("caught_game_day")) != 5:
		return "reloaded caught creature mismatch"
	var px: Dictionary = DB.call("get_pokedex_entry", 708) as Dictionary
	if int(px.get("seen", 0)) != 1 or int(px.get("caught", 0)) != 1 or int(px.get("first_caught_cell_x", -99)) != 14 or int(px.get("first_caught_cell_y", -99)) != -22:
		return "reloaded pokedex #708 mismatch: %s" % str(px)
	return ""


func _case_battle_engine_e2e_ko_pending_move_evo_and_seeded() -> String:
	if not ResourceLoader.exists(ENGINE_PATH): return "missing %s" % ENGINE_PATH
	var oerr: String = _open_isolated_db(KO_DB_PATH, true)
	if oerr != "": return oerr
	_sp_ovr = {
		92: {"hp": 30, "atk": 35, "def": 30, "spa": 100, "spd": 35, "spe": 80, "types": ["ghost", "poison"], "abilities": [26], "base_exp": 62, "growth_rate_id": GrowthRef.GROWTH_MEDIUM_SLOW, "ev_yield": {"spa": 1}},
	}
	var exp_l25: int = GrowthRef.exp_for_level(GrowthRef.GROWTH_MEDIUM_SLOW, 25)
	var p92: RefCounted = _make_mon("s15_ko_p92", 92, 24, [247, 33, 150, 85], {"ability_id": 26, "exp": exp_l25 - 10, "stamina": 100})
	DB.call("save_pokemon_instance", p92)
	DB.call("set_party_slots", ["s15_ko_p92"])
	DB.call("save_battle_settings", {"difficulty": "standard", "has_keystone": 0, "field_effects_enabled": 0})
	if _open_isolated_db(KO_DB_PATH, false) != "": return "reopen before KO battle failed"

	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	var eng: RefCounted = eng_script.new(BattleRandomRef.create_seeded(20261201), EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	var wild: RefCounted = _make_mon("s15_ko_w92", 92, 25, [33], {"ability_id": 26})
	if not bool((eng.call("start_wild_battle_from_db", DB, wild, {"seed": 20261201, "weariness_enabled": true}) as Dictionary).get("ok", false)):
		return "KO start_wild_battle_from_db failed"
	var t1: Dictionary = eng.call("submit_player_choice", "move 1") as Dictionary
	if not bool(t1.get("ok", false)) or not bool(t1.get("ended", false)) or int(t1.get("winner", -1)) != 0 or str(t1.get("end_reason", "")) != "ko":
		return "KO turn failed: %s" % str(t1)

	var cres: Dictionary = eng.call("commit_outcome_to_db", DB, {
		"learnset": [{"level": 25, "move_id": 188}],
		"evolutions_doc": {"92": [{"to_dex": 93, "trigger": "level-up", "minimum_level": 25}]},
	}) as Dictionary
	if not bool(cres.get("ok", false)): return "KO commit_outcome_to_db failed: %s" % str(cres)
	var pmoves: Array = cres.get("pending_move_learns", []) as Array
	var pevos: Array = cres.get("pending_evolutions", []) as Array
	var ctpls: Array = cres.get("message_templates", []) as Array
	if pmoves.size() != 1 or int((pmoves[0] as Dictionary).get("move_id", 0)) != 188:
		return "expected pending 5th move #188, got %s" % str(pmoves)
	if pevos.size() != 1 or int((pevos[0] as Dictionary).get("to_dex", 0)) != 93:
		return "expected pending evolution #92->#93, got %s" % str(pevos)
	if not ctpls.has("{species:92} wants to learn {move:188}, but already knows 4 moves.") \
		or not ctpls.has("What? {species:92} is evolving!") or str(ctpls).contains("(pending)"):
		return "missing pending move/evolution notice lines: %s" % str(ctpls)

	if _open_isolated_db(KO_DB_PATH, false) != "": return "reopen after KO battle failed"
	var rp: Object = (DB.call("get_party") as Array)[0]
	var rmvs: Array = rp.get("moves") as Array
	if int(rp.get("dex")) != 92 or int(rp.get("level")) != 25 or int(rp.get("exp")) < exp_l25 or (rp.get("evs") as Array) != [0, 0, 0, 1, 0, 0] or int(rp.get("stamina")) != 96 or rmvs.size() != 4 or int((rmvs[0] as Dictionary)["pp"]) != 14:
		return "reloaded KO creature mismatch: dex=%d lv=%d evs=%s stam=%d mvs=%d" % [int(rp.get("dex")), int(rp.get("level")), str(rp.get("evs")), int(rp.get("stamina")), rmvs.size()]
	var px: Dictionary = DB.call("get_pokedex_entry", 92) as Dictionary
	if int(px.get("seen", 0)) != 1 or int(px.get("caught", -1)) != 0:
		return "reloaded KO pokedex #92 mismatch: %s" % str(px)

	# Seeded start_demo_battle default 3 L5 starters [328, 607, 856] driven to ENDED.
	var demo1: RefCounted = eng_script.new(null, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	if not bool((demo1.call("start_demo_battle", null, {"zone": "cemetery", "wild_dex": 92, "wild_level": 5, "seed": 20261201}, {"read_only_preview": true}) as Dictionary).get("ok", false)):
		return "seeded start_demo_battle failed"
	var dp: Array = demo1.call("get_party_view") as Array
	if dp.size() != 3 or int((dp[0] as Dictionary).get("dex", 0)) != 328 or int((dp[1] as Dictionary).get("dex", 0)) != 607 or int((dp[2] as Dictionary).get("dex", 0)) != 856:
		return "demo default party should be [328, 607, 856], got %s" % str(dp)
	for _step in range(30):
		if bool(demo1.call("is_ended")): break
		if str((demo1.call("get_ui_snapshot") as Dictionary).get("state", "MENU")) == "FORCE_SWITCH":
			var sw := false
			for pv in (demo1.call("get_party_view") as Array):
				if pv is Dictionary and bool((pv as Dictionary).get("can_switch_in", false)):
					demo1.call("submit_player_choice", str((pv as Dictionary).get("choice", "switch 2"))); sw = true; break
			if not sw: break
		else:
			demo1.call("submit_player_choice", "move 1")
	if not bool(demo1.call("is_ended")): demo1.call("submit_player_choice", "run")
	return "" if bool(demo1.call("is_ended")) else "seeded demo battle did not reach ENDED"


func _case_battle_scene_pixel_exact_layout_960x640() -> String:
	if not ResourceLoader.exists(BATTLE_SCENE_PATH): return "missing %s" % BATTLE_SCENE_PATH
	var packed: PackedScene = load(BATTLE_SCENE_PATH) as PackedScene
	if packed == null: return "failed to load %s" % BATTLE_SCENE_PATH

	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var scene: Control = packed.instantiate() as Control; sv.add_child(scene)

	var err: String = ""
	var bounds := Rect2(0.0, 0.0, 960.0, 640.0)
	if not _rect_exact(Rect2(scene.position, scene.size), bounds):
		err = "BattleScene root rect %s != Rect2(0, 0, 960, 640)" % str(Rect2(scene.position, scene.size))

	var canvas := scene.get_node_or_null("EmeraldCanvas") as Control
	if err == "" and (canvas == null or not _rect_exact(Rect2(canvas.position, canvas.size), Rect2(0.0, 0.0, 240.0, 160.0)) or not canvas.scale.is_equal_approx(Vector2(4.0, 4.0))):
		err = "BattleScene EmeraldCanvas must be 240x160 scaled x4"

	var layout_map: Dictionary = scene.call("get_layout_rects") as Dictionary
	var key_map: Dictionary = {"EnemyHealthbox": "enemy_healthbox", "PlayerHealthbox": "player_healthbox", "BottomBox": "bottom_box"}
	for node_name in EXPECTED_EMERALD_RECTS.keys():
		if err != "": break
		var exp_r: Rect2 = EXPECTED_EMERALD_RECTS[node_name]
		var nd := canvas.get_node_or_null(str(node_name)) as Control
		if nd == null: err = "BattleScene missing EmeraldCanvas/%s" % str(node_name); break
		var act_r: Rect2 = nd.get_global_rect()
		if not _rect_exact(act_r, exp_r):
			err = "BattleScene %s global rect %s != expected %s" % [str(node_name), str(act_r), str(exp_r)]; break
		var map_r: Variant = layout_map.get(str(key_map[node_name]), Rect2())
		if not (map_r is Rect2) or not _rect_exact(map_r as Rect2, exp_r):
			err = "BattleScene get_layout_rects()[%s] %s != expected %s" % [str(key_map[node_name]), str(map_r), str(exp_r)]; break

	if err == "":
		var es := canvas.get_node("EnemySprite") as TextureRect
		var ps := canvas.get_node("PlayerSprite") as TextureRect
		if not es.size.is_equal_approx(Vector2(96.0, 96.0)) or not ps.size.is_equal_approx(Vector2(96.0, 96.0)) \
			or not es.scale.is_equal_approx(Vector2(0.75, 0.75)) or not ps.scale.is_equal_approx(Vector2.ONE) \
			or not es.get_global_rect().size.is_equal_approx(Vector2(288.0, 288.0)) \
			or not ps.get_global_rect().size.is_equal_approx(Vector2(384.0, 384.0)):
			err = "BattleScene sprites must be foe 288x288 (x3) and player 384x384 (x4)"
		elif es.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST or ps.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
			err = "BattleScene sprites must use TEXTURE_FILTER_NEAREST"
		elif not _color_approx(es.self_modulate, Color.WHITE) or not _color_approx(ps.self_modulate, Color.WHITE):
			err = "BattleScene sprites must never be recoloured"
	if err == "":
		var dlg_p := scene.get_node_or_null("BattleDialogueBox/BoxPanel") as Control
		var exp_d := Rect2(0.0, 584.0, 960.0, 56.0)
		var lu_b := canvas.get_node_or_null("LevelUpBox") as Control
		if dlg_p == null or not _rect_exact(dlg_p.get_global_rect(), exp_d):
			err = "BattleDialogueBox/BoxPanel rect mismatch vs bottom strip %s" % str(exp_d)
		elif lu_b == null or not _rect_exact(lu_b.get_global_rect(), Rect2(864.0, 417.0, 96.0, 105.0)):
			err = "EmeraldCanvas/LevelUpBox rect %s != expected (864, 417, 96, 105)" % (str(lu_b.get_global_rect()) if lu_b != null else "null")
		elif canvas.get_node_or_null("BottomBox/FightMenu/PpLabel") != null:
			err = "BottomBox/FightMenu/PpLabel must be deleted (PP lives inside MoveButton0..3)"
	sv.free()
	return err


func _case_battle_scene_submenus_mega_fog_zones_and_forms() -> String:
	if not ResourceLoader.exists(BATTLE_SCENE_PATH) or not ResourceLoader.exists(ENGINE_PATH):
		return "missing %s or %s" % [BATTLE_SCENE_PATH, ENGINE_PATH]
	var packed: PackedScene = load(BATTLE_SCENE_PATH) as PackedScene
	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var scene: Control = packed.instantiate() as Control; sv.add_child(scene)

	# 1. All 11 zone background mappings (battle_backgrounds.json) + distortion overlay.
	var seen_bgs: Dictionary = {}
	for zid in FieldEffectsRef.ZONE_IDS:
		scene.call("apply_zone_background", zid, false)
		var st_z: Dictionary = scene.call("get_submenus_state") as Dictionary
		var bg_id: String = str(st_z.get("background_id", ""))
		if bg_id != str(EXPECTED_ZONE_BGS[zid]) or bool(st_z.get("distortion_visible", true)):
			sv.free(); return "zone %s background mismatch: got '%s' exp '%s'" % [zid, bg_id, str(EXPECTED_ZONE_BGS[zid])]
		seen_bgs[bg_id] = true
	if seen_bgs.size() != 7: sv.free(); return "expected 7 distinct zone battle backgrounds across 11 zones, got %d" % seen_bgs.size()
	scene.call("apply_zone_background", "cemetery", true)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("distortion_visible", false)):
		sv.free(); return "distortion overlay did not turn visible"

	# 2. Ghost fog-in fade + Sub-menus (Fight/Bag/Party) + Mega toggle gated by has_keystone.
	_sp_ovr = {
		94: {"hp": 60, "atk": 65, "def": 60, "spa": 130, "spd": 75, "spe": 110, "types": ["ghost", "poison"], "mega_forms": [{"pokemon_id": 10038, "form": "mega", "base_stats": {"hp": 60, "atk": 65, "def": 80, "spa": 170, "spd": 95, "spe": 130}, "types": ["ghost", "poison"], "ability_id": 23, "weight_hg": 405}]},
		10038: {"dex": 94, "hp": 60, "atk": 65, "def": 80, "spa": 170, "spd": 95, "spe": 130, "types": ["ghost", "poison"], "weight_hg": 405},
		92: {"hp": 30, "atk": 35, "def": 30, "spa": 100, "spd": 35, "spe": 80, "types": ["ghost", "poison"]},
		607: {"hp": 50, "atk": 30, "def": 55, "spa": 65, "spd": 55, "spe": 20, "types": ["ghost", "fire"]},
		708: {"hp": 43, "atk": 70, "def": 48, "spa": 50, "spd": 60, "spe": 38, "types": ["normal"]},
	}
	var p_mega: RefCounted = _make_mon("ui_p94", 94, 36, [247, 188, 33, 85], {"held_item_id": 695})
	var p_bench: RefCounted = _make_mon("ui_p607", 607, 10, [33], {"stamina": 30})
	var w_ghost: RefCounted = _make_mon("ui_w92", 92, 10, [33])

	var e0: RefCounted = eng_script.new(BattleRandomRef.create_seeded(77), EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	e0.call("start_wild_battle", [p_mega, p_bench], w_ghost, {"difficulty": "hardcore", "has_keystone": 0, "field_effects_enabled": 1}, {"zone": "cemetery", "place_field_id": "cemetery", "bag_items": {4: 5, 17: 2}, "read_only_preview": true})
	if scene.get_node_or_null("EmeraldCanvas/GhostFogVeil") != null:
		sv.free(); return "F142(1): flat GhostFogVeil ColorRect must be removed"
	var es_node := scene.get_node("EmeraldCanvas/EnemySprite") as TextureRect
	scene.call("set_animations_enabled", false)
	scene.call("start_with_engine", e0, null, true, true)
	var st_i: Dictionary = scene.call("get_submenus_state") as Dictionary
	if not bool(st_i.get("dialogue_open", false)) or not _color_approx(es_node.self_modulate, Color.WHITE):
		sv.free(); return "F142(1): headless Ghost intro must open dialogue and keep EnemySprite opaque white, got %s mod=%s" % [str(st_i), str(es_node.self_modulate)]

	var e0_a: RefCounted = eng_script.new(BattleRandomRef.create_seeded(77), EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	e0_a.call("start_wild_battle", [p_mega, p_bench], w_ghost, {"difficulty": "hardcore", "has_keystone": 0, "field_effects_enabled": 1}, {"zone": "cemetery", "place_field_id": "cemetery", "bag_items": {4: 5, 17: 2}, "read_only_preview": true})
	scene.call("set_animations_enabled", true)
	scene.call("start_with_engine", e0_a, null, true, true)
	var m0: Color = es_node.self_modulate
	if m0.a > 0.01 or absf(m0.r - 0.62) > 0.02 or absf(m0.g - 0.58) > 0.02 or absf(m0.b - 0.78) > 0.02:
		sv.free(); return "F142(1): animated Ghost intro expected start mod (0.62,0.58,0.78,0), got %s" % str(m0)
	for _gf in range(24):
		scene.call("step_anim_frame")
	var m_mid: Color = es_node.self_modulate
	if absf(m_mid.a - 0.50) > 0.02 or absf(m_mid.r - 0.81) > 0.02 or absf(m_mid.g - 0.79) > 0.02 or absf(m_mid.b - 0.89) > 0.02:
		sv.free(); return "F142(1): animated Ghost intro mid-fade (f=24) mismatch, got %s" % str(m_mid)
	for _gf in range(24):
		scene.call("step_anim_frame")
	var m_end: Color = es_node.self_modulate
	if not _color_approx(m_end, Color.WHITE) or bool((scene.call("get_submenus_state") as Dictionary).get("ghost_fog_active", true)):
		sv.free(); return "F142(1): animated Ghost intro did not finish crisp white at f=48, got %s" % str(m_end)
	scene.call("set_animations_enabled", false)
	scene.call("start_with_engine", e0, null, true, true)

	scene.call("_drain_messages_silently"); scene.call("_refresh_from_engine", false)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)):
		sv.free(); return "Main menu not visible after intro"
	e0.call("open_submenu", "FIGHT"); scene.call("_refresh_from_engine", false)
	var st_f0: Dictionary = scene.call("get_submenus_state") as Dictionary
	if not bool(st_f0.get("fight_visible", false)) or bool(st_f0.get("mega_visible", true)):
		sv.free(); return "Fight submenu or Keystone=0 Mega gating failed: %s" % str(st_f0)
	e0.call("open_submenu", "BAG"); scene.call("_refresh_from_engine", false)
	var med_btn := scene.find_child("BagItem_17", true, false) as Button
	var ball_btn := scene.find_child("BagItem_4", true, false) as Button
	if not bool((scene.call("get_submenus_state") as Dictionary).get("bag_visible", false)) or med_btn == null or not med_btn.disabled or ball_btn == null or ball_btn.disabled:
		sv.free(); return "Bag submenu Hardcore medicine_cap=0 gating failed"
	e0.call("open_submenu", "PARTY"); scene.call("_refresh_from_engine", false)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("party_visible", false)):
		sv.free(); return "Party submenu failed to display"

	var w_norm: RefCounted = _make_mon("ui_w708", 708, 10, [33])
	var e1: RefCounted = eng_script.new(BattleRandomRef.create_seeded(78), EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	e1.call("start_wild_battle", [p_mega, p_bench], w_norm, {"difficulty": "standard", "has_keystone": 1, "field_effects_enabled": 1}, {"zone": "parkland", "place_field_id": "parkland", "bag_items": {4: 5}, "read_only_preview": true})
	scene.call("set_animations_enabled", true)
	scene.call("start_with_engine", e1, null, true, true)
	if bool((scene.call("get_submenus_state") as Dictionary).get("ghost_fog_active", true)) or not _color_approx(es_node.self_modulate, Color.WHITE):
		sv.free(); return "non-Ghost encounter unexpectedly modulated EnemySprite: %s" % str(es_node.self_modulate)
	scene.call("set_animations_enabled", false)
	var an_obj: Variant = scene.call("get_animator")
	if an_obj != null: (an_obj as RefCounted).call("reset")
	scene.call("_drain_messages_silently"); e1.call("open_submenu", "FIGHT"); scene.call("_refresh_from_engine", false)
	var st_f1: Dictionary = scene.call("get_submenus_state") as Dictionary
	if not bool(st_f1.get("mega_visible", false)) or not bool(st_f1.get("mega_enabled", false)):
		sv.free(); return "Keystone=1 Mega toggle should be visible & enabled: %s" % str(st_f1)

	# 3. Form-sprite fallback table (20 battle + 3 female) + live sprite lookup.
	var ui_fb: Dictionary = scene.get("FALLBACK_FORM_IDS") as Dictionary
	if ui_fb.size() != 23: sv.free(); return "BattleScene.FALLBACK_FORM_IDS expected 23 entries, got %d" % ui_fb.size()
	for pid in EXPECTED_FALLBACK_FORMS.keys():
		if int(ui_fb.get(pid, -1)) != int(EXPECTED_FALLBACK_FORMS[pid]):
			sv.free(); return "BattleScene fallback mismatch for pid=%d" % pid
	for spid in [10026, 10188, 10136, 10025, 10186, 10248]:
		var tex: Texture2D = scene.call("_load_battler_sprite", true, {"dex": int(EXPECTED_FALLBACK_FORMS[spid]), "pokemon_id": spid, "effective_form": ""}) as Texture2D
		if tex == null: sv.free(); return "BattleScene form-sprite fallback null for pid=%d" % spid

	# 4. All 9 demo stages apply cleanly in read-only no-ROM mode.
	for stg in ["start", "moves", "message", "bag", "party", "catch", "end", "mega", "ghost_fog"]:
		var dr: Dictionary = scene.call("start_demo_battle", null, {"zone": "cemetery", "wild_dex": 92, "wild_level": 5, "seed": 20261201, "stage": stg}, true, true) as Dictionary
		if not bool(dr.get("ok", false)): sv.free(); return "demo stage '%s' failed: %s" % [stg, str(dr)]
		if stg == "ghost_fog":
			var fg: Dictionary = scene.call("get_submenus_state") as Dictionary
			var smod: Color = es_node.self_modulate
			if not bool(fg.get("ghost_fog_active", false)) or absf(smod.a - 0.55) > 0.02 or absf(smod.r - 0.829) > 0.02 or absf(smod.b - 0.901) > 0.02:
				sv.free(); return "ghost_fog demo stage expected held sprite modulate alpha=0.55, got state=%s mod=%s" % [str(fg), str(smod)]
	sv.free()
	return ""


func _case_starter_pick_modal_layout_and_text_tokens() -> String:
	if not ResourceLoader.exists(STARTER_SCENE_PATH) or not ResourceLoader.exists(STARTER_SCRIPT_PATH):
		return "missing %s or %s" % [STARTER_SCENE_PATH, STARTER_SCRIPT_PATH]
	var gd_src: String = FileAccess.get_file_as_string(STARTER_SCRIPT_PATH)
	for req_tok in ["{species:%d}", "{item:108}"]:
		if not gd_src.contains(req_tok): return "starter_pick_modal.gd missing TextTokens token %s" % req_tok

	var packed: PackedScene = load(STARTER_SCENE_PATH) as PackedScene
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var modal: Control = packed.instantiate() as Control; sv.add_child(modal)
	modal.call("open_for_db", null, true, EMPTY_CACHE_DIR, true)

	var lrects: Dictionary = modal.call("get_layout_rects") as Dictionary
	var bounds := Rect2(0.0, 0.0, 960.0, 640.0)
	var em_bounds := Rect2(0.0, 0.0, 240.0, 160.0)
	if not _rect_exact(lrects.get("root", Rect2()) as Rect2, bounds) \
		or not _rect_exact(lrects.get("emerald_canvas", Rect2()) as Rect2, em_bounds) \
		or not (lrects.get("emerald_scale", Vector2.ZERO) as Vector2).is_equal_approx(Vector2(4.0, 4.0)):
		sv.free(); return "StarterPickModal Emerald 240x160 x4 canvas check failed"

	var slots: Dictionary = lrects.get("slots", {}) as Dictionary
	var sprites: Dictionary = lrects.get("sprites", {}) as Dictionary
	var prev_right: float = -1.0
	for dex in [328, 607, 856]:
		var cr: Variant = slots.get(dex, null); var sr: Variant = sprites.get(dex, null)
		if not (cr is Rect2) or not (sr is Rect2): sv.free(); return "StarterPickModal missing slot rect for #%d" % dex
		var s_rect: Rect2 = cr as Rect2; var sp_rect: Rect2 = sr as Rect2
		if not em_bounds.encloses(s_rect) or s_rect.position.x <= prev_right:
			sv.free(); return "Slot_%d out of 240x160 bounds or overlapping: %s" % [dex, str(s_rect)]
		prev_right = s_rect.end.x
		if not _rect_exact(Rect2(Vector2.ZERO, sp_rect.size), Rect2(0.0, 0.0, 96.0, 96.0)):
			sv.free(); return "Slot_%d SpriteRect size %s != 96x96" % [dex, str(sp_rect.size)]
		var slot_nd := modal.get_node_or_null("EmeraldCanvas/Slot_%d" % dex) as Control
		var sprite_nd := slot_nd.get_node_or_null("SpriteRect") as TextureRect if slot_nd != null else null
		if sprite_nd == null or sprite_nd.texture == null or sprite_nd.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
			sv.free(); return "Slot_%d SpriteRect missing texture or TEXTURE_FILTER_NEAREST" % dex
		for mkey in ["resolved_name", "resolved_evo"]:
			var txt: String = str(slot_nd.get_meta(mkey, ""))
			if txt.is_empty() or txt.contains("{species:") or txt.contains("{item:"):
				sv.free(); return "Slot_%d %s has unresolved TextTokens placeholder: '%s'" % [dex, mkey, txt]

	modal.call("select_index", 1)
	if int(modal.call("get_selected_dex")) != 607:
		sv.free(); return "StarterPickModal select_index(1) expected #607, got #%d" % int(modal.call("get_selected_dex"))
	modal.call("open_confirm_for_selected")
	if not bool(modal.call("is_confirm_open")) or not str(modal.call("get_confirm_prompt_text")).contains("Do you choose"):
		sv.free(); return "StarterPickModal open_confirm_for_selected failed"
	modal.call("cancel_confirm")
	if bool(modal.call("is_confirm_open")):
		sv.free(); return "StarterPickModal cancel_confirm failed"
	sv.free()
	return ""


func _case_starter_pick_once_only_persistence() -> String:
	if not ResourceLoader.exists(STARTER_SCRIPT_PATH): return "missing %s" % STARTER_SCRIPT_PATH
	var oerr: String = _open_isolated_db(STARTER_DB_PATH, true)
	if oerr != "": return oerr
	var sm_script: GDScript = load(STARTER_SCRIPT_PATH) as GDScript

	if not bool(sm_script.call("should_show_starter_pick", DB)):
		return "fresh empty DB with starter_chosen=0 must return should_show_starter_pick == true"
	var rng := RandomNumberGenerator.new(); rng.seed = 12301
	for sdex in [328, 607, 856]:
		var cand: RefCounted = sm_script.call("create_starter_instance", sdex, rng, EMPTY_CACHE_DIR) as RefCounted
		if cand == null or int(cand.get("dex")) != sdex or int(cand.get("level")) != 5 or int(cand.get("ability_slot")) != 0 or int(cand.get("stamina")) != 100 or int(cand.get("ball_item_id")) != 4 or str(cand.get("caught_category")) != "home_garden" or int(cand.get("caught_game_day")) != 1:
			return "create_starter_instance(%d) contract mismatch" % sdex
		var ivs: Array = cand.get("ivs") as Array
		if ivs.size() != 6: return "create_starter_instance(%d) missing 6 IVs" % sdex
		for v in ivs:
			if int(v) < 0 or int(v) > 31: return "create_starter_instance(%d) IV out of 0..31" % sdex
	if sm_script.call("create_starter_instance", 25, rng, EMPTY_CACHE_DIR) != null:
		return "create_starter_instance must reject non-starter dex #25"

	rng.seed = 12302
	var cres: Dictionary = sm_script.call("commit_starter_choice", DB, 607, rng, EMPTY_CACHE_DIR) as Dictionary
	if not bool(cres.get("ok", false)) or int(cres.get("dex", 0)) != 607 or bool(sm_script.call("should_show_starter_pick", DB)):
		return "commit_starter_choice(#607) failed: %s" % str(cres)

	if _open_isolated_db(STARTER_DB_PATH, false) != "": return "reopen starter DB failed"
	if bool(sm_script.call("should_show_starter_pick", DB)): return "should_show_starter_pick returned true after reopen"
	var party: Array = DB.call("get_party") as Array
	var bs: Dictionary = DB.call("get_battle_settings") as Dictionary
	var px: Dictionary = DB.call("get_pokedex_entry", 607) as Dictionary
	if party.size() != 1: return "expected party size 1 after starter pick reload, got %d" % party.size()
	var s0: Object = party[0]
	if int(s0.get("dex")) != 607 or int(s0.get("level")) != 5 or int(s0.get("ability_slot")) != 0 or int(s0.get("stamina")) != 100 or int(s0.get("ball_item_id")) != 4 or str(s0.get("caught_category")) != "home_garden" or int(s0.get("caught_game_day")) != 1:
		return "reloaded starter creature fields mismatch"
	if int(bs.get("starter_chosen", 0)) != 1 or int(bs.get("starter_dex", 0)) != 607:
		return "reloaded battle_settings mismatch: %s" % str(bs)
	if int(px.get("seen", 0)) != 1 or int(px.get("caught", 0)) != 1 or str(px.get("first_caught_category", "")) != "home_garden" or int(px.get("first_caught_game_day", 0)) != 1:
		return "reloaded starter pokedex #607 mismatch: %s" % str(px)

	# Falsifier 3 discriminator: even if party becomes empty later, starter_chosen==1 MUST keep it false forever!
	DB.call("clear_party_slot", 0)
	if not (DB.call("get_party") as Array).is_empty(): return "clear_party_slot(0) did not empty party"
	if bool(sm_script.call("should_show_starter_pick", DB)):
		return "should_show_starter_pick ignored starter_chosen=1 when party became empty"
	var second_res: Dictionary = sm_script.call("commit_starter_choice", DB, 856, rng, EMPTY_CACHE_DIR) as Dictionary
	if bool(second_res.get("ok", true)) or str(second_res.get("error", "")) != "already_chosen":
		return "second commit_starter_choice(#856) must fail with already_chosen once starter_chosen=1, got %s" % str(second_res)
	return ""


func _case_first_partner_constants() -> String:
	var expected_dexes: Array[int] = [328, 607, 856]
	var expected_x: Array[float] = [10.0, 86.0, 162.0]
	var expected_flavours: Array[String] = [
		"It digs for now. One day it will fly.",
		"It flickers for now. One day it will blaze.",
		"Shy for now. One day it will work magic.",
	]
	var sm_consts: Dictionary = (load(STARTER_SCRIPT_PATH) as GDScript).get_script_constant_map()
	var eng_consts: Dictionary = (load(ENGINE_PATH) as GDScript).get_script_constant_map()
	var sm_dexes_raw: Array = sm_consts.get("STARTER_DEXES", []) as Array
	var eng_dexes_raw: Array = eng_consts.get("STARTER_DEXES", []) as Array
	var sm_dexes: Array[int] = []
	for d in sm_dexes_raw: sm_dexes.append(int(d))
	var eng_dexes: Array[int] = []
	for d in eng_dexes_raw: eng_dexes.append(int(d))
	if sm_dexes != expected_dexes:
		return "StarterPickModal.STARTER_DEXES expected %s, got %s" % [str(expected_dexes), str(sm_dexes)]
	if eng_dexes != expected_dexes:
		return "BattleEngine.STARTER_DEXES expected %s, got %s" % [str(expected_dexes), str(eng_dexes)]
	var specs: Array = sm_consts.get("STARTER_SPECS", []) as Array
	if specs.size() != 3:
		return "STARTER_SPECS expected 3 entries, got %d" % specs.size()
	for i in range(3):
		var sp: Dictionary = specs[i] as Dictionary
		if int(sp.get("dex", 0)) != sm_dexes[i]:
			return "STARTER_SPECS[%d].dex=%d != STARTER_DEXES[%d]=%d" % [i, int(sp.get("dex", 0)), i, sm_dexes[i]]
		if str(sp.get("flavour", "")) != expected_flavours[i]:
			return "STARTER_SPECS[%d].flavour mismatch: expected '%s', got '%s'" % [i, expected_flavours[i], str(sp.get("flavour", ""))]
	var modal: Control = (load(STARTER_SCENE_PATH) as PackedScene).instantiate() as Control
	var canvas := modal.get_node_or_null("EmeraldCanvas") as Control
	if canvas == null:
		modal.free(); return "StarterPickModal missing EmeraldCanvas"
	for i in range(3):
		var dex: int = expected_dexes[i]
		var slot := canvas.get_node_or_null("Slot_%d" % dex) as Control
		if slot == null:
			modal.free(); return "missing slot rect for #%d" % dex
		if not is_equal_approx(slot.position.x, expected_x[i]):
			var got_x: float = slot.position.x
			modal.free(); return "Slot_%d x=%.1f != expected %.1f" % [dex, got_x, expected_x[i]]
	for stale_dex in [708, 592]:
		var stale_name: String = "Slot_%d" % stale_dex
		if canvas.get_node_or_null(stale_name) != null:
			modal.free(); return "StarterPickModal scene must not contain stale node %s" % stale_name
	modal.free()
	return ""


func _case_battle_demo_and_screenshot_cli_refusal() -> String:
	if not ResourceLoader.exists(DEMO_CFG_PATH): return "missing %s" % DEMO_CFG_PATH
	var cfg_script: GDScript = load(DEMO_CFG_PATH) as GDScript
	var repo_root: String = ProjectSettings.globalize_path("res://").simplify_path().get_base_dir()

	for bad_args in [["--battle-demo"], ["--battle-zone=cemetery"], ["--battle-wild=92,5"], ["--battle-seed=1234"], ["--battle-stage=start"], ["--battle-distortion"]]:
		var r_exp: Dictionary = cfg_script.call("parse_args", bad_args, false) as Dictionary
		var r_imp: Dictionary = cfg_script.call("parse_args", bad_args) as Dictionary
		if bool(r_exp.get("ok", true)) or int(r_exp.get("exit_code", 0)) != 2 or bool(r_imp.get("ok", true)) or int(r_imp.get("exit_code", 0)) != 2:
			return "BattleDemoConfig must refuse %s on protected profile: exp=%s imp=%s" % [str(bad_args), str(r_exp), str(r_imp)]

	for bad_sc in [
		["--screenshot=/tmp/item123_b.png", "--screen=battle"],
		["--screenshot=/tmp/item123_s.png", "--screen=starter"],
		["--battle-demo"],
		["--demo-dir=user://", "--screenshot=/tmp/item123_b.png", "--screen=battle"],
	]:
		var r_sc: Dictionary = ScreenshotConfigRef.parse_args(bad_sc, false, repo_root)
		if bool(r_sc.get("ok", true)) or int(r_sc.get("exit_code", 0)) != 2:
			return "ScreenshotConfig must refuse %s on protected profile: %s" % [str(bad_sc), str(r_sc)]

	var r_plain: Dictionary = cfg_script.call("parse_args", [], false) as Dictionary
	if not bool(r_plain.get("ok", false)) or bool(r_plain.get("is_battle_demo", true)):
		return "BattleDemoConfig plain args failed: %s" % str(r_plain)

	var r_ok: Dictionary = cfg_script.call("parse_args", ["--demo", "--battle-demo", "--battle-zone=waterfront", "--battle-wild=94,36", "--battle-seed=9988", "--battle-stage=mega", "--battle-distortion"], true) as Dictionary
	if not bool(r_ok.get("ok", false)) or not bool(r_ok.get("is_battle_demo", false)) or str(r_ok.get("zone", "")) != "waterfront" or int(r_ok.get("wild_dex", 0)) != 94 or int(r_ok.get("wild_level", 0)) != 36 or int(r_ok.get("seed", 0)) != 9988 or str(r_ok.get("stage", "")) != "mega" or not bool(r_ok.get("in_distortion_field", false)):
		return "BattleDemoConfig valid demo args mismatch: %s" % str(r_ok)

	for zid in FieldEffectsRef.ZONE_IDS:
		var rz: Dictionary = cfg_script.call("parse_args", ["--demo", "--battle-demo", "--battle-zone=" + zid], true) as Dictionary
		if not bool(rz.get("ok", false)) or str(rz.get("zone", "")) != zid: return "rejected valid zone %s" % zid
	for stg in ["start", "moves", "message", "bag", "party", "catch", "end", "mega", "ghost_fog"]:
		var rs: Dictionary = cfg_script.call("parse_args", ["--demo", "--battle-demo", "--battle-stage=" + stg], true) as Dictionary
		if not bool(rs.get("ok", false)) or str(rs.get("stage", "")) != stg: return "rejected valid stage %s" % stg

	var sc_b: Dictionary = ScreenshotConfigRef.parse_args(["--demo", "--screenshot=/tmp/item123_b.png", "--screen=battle", "--battle-zone=ruins", "--battle-wild=92,7", "--battle-seed=42", "--battle-stage=ghost_fog"], false, repo_root)
	if not bool(sc_b.get("ok", false)) or str(sc_b.get("screen", "")) != "battle" or str(sc_b.get("battle_zone", "")) != "ruins" or int(sc_b.get("battle_wild_dex", 0)) != 92 or int(sc_b.get("battle_wild_level", 0)) != 7 or int(sc_b.get("battle_seed", 0)) != 42 or str(sc_b.get("battle_stage", "")) != "ghost_fog":
		return "ScreenshotConfig valid --screen=battle mismatch: %s" % str(sc_b)
	var sc_s: Dictionary = ScreenshotConfigRef.parse_args(["--demo", "--screenshot=/tmp/item123_s.png", "--screen=starter"], false, repo_root)
	if not bool(sc_s.get("ok", false)) or str(sc_s.get("screen", "")) != "starter":
		return "ScreenshotConfig valid --screen=starter mismatch: %s" % str(sc_s)

	for inv in [["--demo", "--battle-demo", "--battle-zone=mars"], ["--demo", "--battle-demo", "--battle-wild=0,5"], ["--demo", "--battle-demo", "--battle-wild=906,5"], ["--demo", "--battle-demo", "--battle-wild=92,101"], ["--demo", "--battle-demo", "--battle-seed=xyz"], ["--demo", "--battle-demo", "--battle-stage=bogus"]]:
		var ri: Dictionary = cfg_script.call("parse_args", inv, true) as Dictionary
		if bool(ri.get("ok", true)) or int(ri.get("exit_code", 0)) != 2:
			return "BattleDemoConfig must reject invalid args %s: %s" % [str(inv), str(ri)]
	return ""


func run_test() -> bool:
	var all_ok := true
	for row in [
		["battle_engine_headless_isolation", Callable(self, "_case_battle_engine_headless_isolation")],
		["battle_engine_e2e_catch_and_db_reload", Callable(self, "_case_battle_engine_e2e_catch_and_db_reload")],
		["battle_engine_e2e_ko_pending_move_evo_and_seeded", Callable(self, "_case_battle_engine_e2e_ko_pending_move_evo_and_seeded")],
		["battle_scene_pixel_exact_layout_960x640", Callable(self, "_case_battle_scene_pixel_exact_layout_960x640")],
		["battle_scene_submenus_mega_fog_zones_and_forms", Callable(self, "_case_battle_scene_submenus_mega_fog_zones_and_forms")],
		["starter_pick_modal_layout_and_text_tokens", Callable(self, "_case_starter_pick_modal_layout_and_text_tokens")],
		["starter_pick_once_only_persistence", Callable(self, "_case_starter_pick_once_only_persistence")],
		["first_partner_constants", Callable(self, "_case_first_partner_constants")],
		["battle_demo_and_screenshot_cli_refusal", Callable(self, "_case_battle_demo_and_screenshot_cli_refusal")],
	]:
		_sp_ovr.clear()
		var err: String = str((row[1] as Callable).call())
		if err != "":
			push_error("battle_screen_and_starter_test [%s]: %s" % [str(row[0]), err])
			all_ok = false
	for p in [CATCH_DB_PATH, KO_DB_PATH, STARTER_DB_PATH]:
		_clean_db_files(p)
	_restore_default_db()
	return all_ok
