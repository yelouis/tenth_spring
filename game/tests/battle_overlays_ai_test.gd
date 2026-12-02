extends Node

# Unit & Integration Tests for Slice 13 (Item 119a) — 100% CI-safe (synthetic data only):
# Place Field Effects (11 zones + distortion, 4096-scale, Terrain/Weather stacking, parity-off default),
# Weariness (6 tuning keys, Config, <40 -> -1 Spe, 0 send-out block, costs, recovery, parity-off default),
# Difficulty (standard/challenging/hardcore, no level_cap* keys, BagActions medicine caps),
# BattleAI (WILD legal uniform random; BOSS_LEGENDARY/TACTICAL exact BattleDamage.get_damage(..., false, 92)
# scoring across STAB/type/burn/screens/weather/terrain/abilities/items/field effects, zero live mutation, static guard).

const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const BattleDamageRef := preload("res://battle/damage.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const ConfigRef := preload("res://autoloads/config.gd")

const EXPECTED_ZONES: Array[String] = [
	"cemetery", "ruins", "hospital", "institutional", "retail", "downtown",
	"parkland", "wilds", "waterfront", "industrial", "residential",
]
const ZONE_EXPECTED_MODS: Dictionary = {
	"cemetery": {"ghost": 4915, "dark": 4506, "fairy": 3686, "normal": 4096},
	"ruins": {"ghost": 4915, "rock": 4915, "fire": 4096},
	"hospital": {"ghost": 4915, "psychic": 4915, "water": 4096},
	"institutional": {"psychic": 4915, "steel": 4506, "grass": 4096},
	"retail": {"electric": 4915, "normal": 4506, "ghost": 4096},
	"downtown": {"steel": 4915, "electric": 4506, "ground": 3686, "fire": 4096},
	"parkland": {"grass": 4915, "bug": 4915, "rock": 4096},
	"wilds": {"ground": 4915, "flying": 4506, "steel": 4096},
	"waterfront": {"water": 4915, "electric": 4506, "fire": 3686, "dark": 4096},
	"industrial": {"poison": 4915, "steel": 4915, "fire": 4506, "water": 4096},
	"residential": {"ghost": 4096, "fire": 4096, "normal": 4096},
}

var _sp_ovr: Dictionary = {}

func _load_scr(path: String) -> GDScript:
	if not ResourceLoader.exists(path): return null
	var r: Variant = load(path)
	return r as GDScript if r is GDScript else null

func _synth_sp(dex: int) -> Dictionary:
	var c: Dictionary = _sp_ovr.get(dex, {})
	var b := {"hp": int(c.get("hp", 80)), "atk": int(c.get("atk", 80)), "def": int(c.get("def", 80)), "spa": int(c.get("spa", 80)), "spd": int(c.get("spd", 80)), "spe": int(c.get("spe", 80))}
	var out := {"dex": int(c.get("dex", dex)), "base_stats": b, "types": c.get("types", ["normal"]), "abilities": c.get("abilities", [35]), "weight_hg": int(c.get("weight_hg", 500)), "gender_rate": 4}
	if c.has("mega_forms"): out["mega_forms"] = c["mega_forms"]
	return out

func _synth_mv(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		85: return {"id": 85, "effect_type": "Move", "type": "electric", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		150: return {"id": 150, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}
		228: return {"id": 228, "effect_type": "Move", "type": "dark", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		247: return {"id": 247, "effect_type": "Move", "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9001: return {"id": 9001, "effect_type": "Move", "type": "grass", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9002: return {"id": 9002, "effect_type": "Move", "type": "water", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9003: return {"id": 9003, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9004: return {"id": 9004, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		9005: return {"id": 9005, "effect_type": "Move", "type": "electric", "damage_class": "special", "power": 65, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}

func _make_battle(rng: RefCounted = null) -> RefCounted:
	var r: RefCounted = rng if rng != null else BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0})
	return BattleStateRef.new(r, AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))

func _dmg(b: Object, atk: Object, def: Object, mid: int, roll: int) -> int:
	return int((BattleDamageRef.get_damage(b, atk, def, _synth_mv(mid), false, roll, true) as Dictionary)["damage"])

func _case_field_effects_config() -> String:
	if not FileAccess.file_exists("res://config/field_effects.json"): return "missing res://config/field_effects.json"
	var FE := _load_scr("res://battle/field_effects.gd")
	if FE == null: return "missing res://battle/field_effects.gd"
	var doc_v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/field_effects.json"))
	if not (doc_v is Dictionary): return "invalid field_effects.json"
	var doc: Dictionary = doc_v
	if int(doc.get("schema_version", 0)) != 1 or int(doc.get("scale", 0)) != 4096 or int(doc.get("default_mod_4096", 0)) != 4096: return "field_effects.json header mismatch"
	var zones_d: Dictionary = doc.get("zones", {})
	if zones_d.size() != 11: return "expected 11 zones, got %d" % zones_d.size()
	for z in EXPECTED_ZONES:
		if not zones_d.has(z): return "missing zone %s" % z
		var exp_t: Dictionary = ZONE_EXPECTED_MODS[z]
		for tkey in exp_t.keys():
			var got_m: int = int(FE.call("get_zone_type_mod_4096", z, str(tkey)))
			if got_m != int(exp_t[tkey]): return "zone %s type %s got %d exp %d" % [z, str(tkey), got_m, int(exp_t[tkey])]
	if int(FE.call("get_distortion_type_mod_4096", "ghost")) != 4506 or int(FE.call("get_distortion_type_mod_4096", "normal")) != 4096: return "overlay_distortion mod mismatch"
	if int(FE.call("get_type_mod_4096", "cemetery", true, "ghost")) != 5407 or int(FE.call("get_type_mod_4096", "residential", true, "ghost")) != 4506: return "distortion stacking mod mismatch"
	if int(FE.call("get_type_mod_4096", "cemetery", true, "dark")) != 4506 or int(FE.call("get_type_mod_4096", "cemetery", true, "fairy")) != 3686: return "cemetery+distortion non-ghost mod mismatch"
	return ""

func _case_field_effects_damage_and_parity() -> String:
	var FE := _load_scr("res://battle/field_effects.gd")
	if FE == null: return "missing res://battle/field_effects.gd"
	_sp_ovr = {9101: {"types": ["ghost"]}, 9102: {"types": ["water"]}, 9103: {"types": ["grass"]}, 9104: {"types": ["normal"]}}
	var b := _make_battle()
	if bool(b.get("field_effects_enabled")): return "field_effects_enabled must default false"
	b.setup_sides([{"dex": 9101, "level": 50, "moves": [247]}], [{"dex": 9102, "level": 50, "moves": [33]}])
	var atk: Object = b.sides[0].active_battler(); var def: Object = b.sides[1].active_battler()
	# Parity-off guarantee: field_effects_enabled=false must never alter damage even with cemetery + distortion.
	b.set("place_field_id", "cemetery"); b.set("in_distortion_field", true)
	if int(b.call("get_place_field_mod_4096", "ghost")) != 4096: return "parity-off mod leaked: %d" % int(b.call("get_place_field_mod_4096", "ghost"))
	var d_off: int = _dmg(b, atk, def, 247, 100)
	if d_off != 55: return "field effect leaked into parity-off damage: got %d exp 55" % d_off
	b.set("field_effects_enabled", true); b.set("place_field_id", "residential"); b.set("in_distortion_field", false)
	if _dmg(b, atk, def, 247, 100) != 55: return "residential ghost != 55"
	b.set("place_field_id", "cemetery")
	if _dmg(b, atk, def, 247, 100) != 66 or _dmg(b, atk, def, 247, 92) != 61: return "cemetery ghost 100/92 mismatch"
	b.set("in_distortion_field", true)
	if _dmg(b, atk, def, 247, 100) != 73 or _dmg(b, atk, def, 247, 92) != 67: return "cemetery+distortion ghost 100/92 mismatch"
	# F2: Gen 8 terrain:2 (1.3x in BasePower) stacking multiplicatively with parkland (1.2x).
	var bt := _make_battle()
	bt.setup_sides([{"dex": 9103, "level": 50, "moves": [9001]}], [{"dex": 9104, "level": 50, "moves": [33]}])
	bt.field.set_terrain(2); bt.set("place_field_id", "parkland")
	var ta: Object = bt.sides[0].active_battler(); var td: Object = bt.sides[1].active_battler()
	var d_t_off: int = _dmg(bt, ta, td, 9001, 100)
	bt.set("field_effects_enabled", true)
	var d_t_on: int = _dmg(bt, ta, td, 9001, 100)
	if d_t_off != 70 or d_t_on != 84: return "terrain+parkland mismatch off=%d on=%d (exp 70/84)" % [d_t_off, d_t_on]
	# F3: weather:1 (1.5x Water) + waterfront (1.2x Water / 0.9x Fire).
	var bw := _make_battle()
	bw.setup_sides([{"dex": 9102, "level": 50, "moves": [9002, 9003]}], [{"dex": 9104, "level": 50, "moves": [33]}])
	bw.field.set_weather(1); bw.set("place_field_id", "waterfront")
	var wa: Object = bw.sides[0].active_battler(); var wd: Object = bw.sides[1].active_battler()
	var d_w_off: int = _dmg(bw, wa, wd, 9002, 100)
	bw.set("field_effects_enabled", true)
	var d_w_on: int = _dmg(bw, wa, wd, 9002, 100)
	bw.field.clear_weather(); bw.set("field_effects_enabled", false)
	var d_f_off: int = _dmg(bw, wa, wd, 9003, 100)
	bw.set("field_effects_enabled", true)
	var d_f_on: int = _dmg(bw, wa, wd, 9003, 100)
	if d_w_off != 82 or d_w_on != 98 or d_f_off != 37 or d_f_on != 33: return "weather+waterfront mismatch w=%d/%d f=%d/%d" % [d_w_off, d_w_on, d_f_off, d_f_on]
	return ""

func _case_weariness_and_config() -> String:
	var W := _load_scr("res://battle/weariness.gd")
	if W == null: return "missing res://battle/weariness.gd"
	var tj: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/tuning.json"))
	if not (tj is Dictionary): return "invalid tuning.json"
	var td: Dictionary = tj
	var exp_keys := {"staminaMax": 100, "staminaBattleCost": 4, "staminaFaintCost": 10, "staminaWearyBelow": 40, "staminaWaypostBedRestore": 50, "staminaItemRestore": 25}
	for k in exp_keys.keys():
		if not td.has(k) or int(td[k]) != int(exp_keys[k]): return "tuning.json key %s mismatch" % str(k)
	var cfg: Node = ConfigRef.new()
	cfg.load_tuning_config("res://config/tuning.json")
	var cfg_ok: bool = (int(cfg.get("stamina_max")) == 100 and int(cfg.get("stamina_battle_cost")) == 4 and int(cfg.get("stamina_faint_cost")) == 10 and int(cfg.get("stamina_weary_below")) == 40 and int(cfg.get("stamina_waypost_bed_restore")) == 50 and int(cfg.get("stamina_item_restore")) == 25)
	cfg.free()
	if not cfg_ok: return "Config did not load all 6 stamina keys"
	if not bool(W.call("is_weary", 39)) or bool(W.call("is_weary", 40)) or not bool(W.call("is_exhausted", 0)) or bool(W.call("can_send_out", 0)) or not bool(W.call("can_send_out", 1)): return "weariness predicates wrong"
	if int(W.call("apply_battle_cost", 100, true, false, "standard")) != 96 or int(W.call("apply_battle_cost", 100, true, true, "standard")) != 86 or int(W.call("apply_battle_cost", 100, true, true, "challenging")) != 86 or int(W.call("apply_battle_cost", 100, true, false, "hardcore")) != 94 or int(W.call("apply_battle_cost", 100, true, true, "hardcore")) != 80 or int(W.call("apply_battle_cost", 5, true, true, "standard")) != 0: return "weariness battle/faint costs mismatch"
	var wr1: Dictionary = W.call("rest_at_waypost", 30, "city:washington-dc", false)
	var wr2: Dictionary = W.call("rest_at_waypost", 70, "city:washington-dc", false)
	var wr_dup: Dictionary = W.call("rest_at_waypost", 30, "city:washington-dc", true)
	var wr_pk: Dictionary = W.call("rest_at_waypost", 30, "site:yellowstone", false)
	if int(W.call("rest_at_home", 10)) != 100 or not bool(wr1.get("ok", false)) or int(wr1.get("stamina", 0)) != 80 or not bool(wr2.get("ok", false)) or int(wr2.get("stamina", 0)) != 100 or bool(wr_dup.get("ok", true)) or bool(wr_pk.get("ok", true)) or int(W.call("restore_with_item", 30)) != 55 or int(W.call("restore_with_item", 90)) != 100: return "weariness recovery/clamp mismatch"
	# Parity-off default (weariness_enabled == false) leaves Spe and stamina=0 untouched.
	_sp_ovr = {9110: {"spe": 80, "types": ["normal"]}}
	var b_off := _make_battle()
	if bool(b_off.get("weariness_enabled")): return "weariness_enabled must default false"
	b_off.setup_sides([{"dex": 9110, "level": 50, "stamina": 39, "moves": [33]}, {"dex": 9110, "level": 50, "stamina": 0, "moves": [33]}], [{"dex": 9110, "level": 50, "moves": [33]}])
	var p_off: Object = b_off.sides[0].active_battler()
	if int((p_off.get("boosts") as Dictionary)["spe"]) != 0 or int(p_off.call("get_stat", "spe")) != 100 or not bool(b_off.call("can_battler_enter", b_off.sides[0].pokemon[1])): return "weariness leaked with weariness_enabled=false"
	# Enabled: stamina 39 -> -1 Spe (66), stamina 40 -> 0 Spe (100), stamina 0 -> refused on lead/switch.
	var b_on := _make_battle()
	b_on.set("weariness_enabled", true)
	b_on.setup_sides([{"dex": 9110, "level": 50, "stamina": 39, "moves": [33]}, {"dex": 9110, "level": 50, "stamina": 0, "moves": [33]}, {"dex": 9110, "level": 50, "stamina": 40, "moves": [33]}], [{"dex": 9110, "level": 50, "stamina": 40, "moves": [33]}])
	var p39: Object = b_on.sides[0].active_battler(); var p40: Object = b_on.sides[1].active_battler()
	if int((p39.get("boosts") as Dictionary)["spe"]) != -1 or int(p39.call("get_stat", "spe")) != 66: return "stamina=39 missing -1 Spe: boost=%d spe=%d" % [int((p39.get("boosts") as Dictionary)["spe"]), int(p39.call("get_stat", "spe"))]
	if int((p40.get("boosts") as Dictionary)["spe"]) != 0 or int(p40.call("get_stat", "spe")) != 100: return "stamina=40 altered Spe"
	if bool(b_on.call("can_battler_enter", b_on.sides[0].pokemon[1])): return "stamina=0 allowed to enter"
	if bool((b_on.make_choices("switch 2", "move 1") as Dictionary).get("ok", true)): return "switch into stamina=0 was not refused"
	var b_ex := _make_battle()
	b_ex.set("weariness_enabled", true)
	b_ex.setup_sides([{"dex": 9110, "level": 50, "stamina": 0, "moves": [33]}, {"dex": 9110, "level": 50, "stamina": 50, "moves": [33]}], [{"dex": 9110, "level": 50, "moves": [33]}])
	return "" if int(b_ex.sides[0].active_battler().get("stamina")) == 50 else "exhausted lead not skipped to stamina=50 bench"

func _case_difficulty_and_bag_caps() -> String:
	if not FileAccess.file_exists("res://config/difficulty.json"): return "missing res://config/difficulty.json"
	var AI := _load_scr("res://battle/ai.gd")
	if AI == null: return "missing res://battle/ai.gd"
	var raw: String = FileAccess.get_file_as_string("res://config/difficulty.json")
	if raw.to_lower().find("level_cap") != -1: return "forbidden level_cap* key found in difficulty.json"
	var doc_v: Variant = JSON.parse_string(raw)
	if not (doc_v is Dictionary): return "invalid difficulty.json"
	var diffs: Dictionary = (doc_v as Dictionary).get("difficulties", {})
	if diffs.size() != 3 or str((doc_v as Dictionary).get("default", "")) != "standard": return "difficulty.json must define 3 tiers with default standard"
	var exp := {
		"standard": [-1, "shift", "WILD", "BOSS_LEGENDARY", "TACTICAL", 4, 10],
		"challenging": [3, "set", "WILD", "TACTICAL", "TACTICAL", 4, 10],
		"hardcore": [0, "set", "BOSS_LEGENDARY", "TACTICAL", "TACTICAL", 6, 14],
	}
	for did in exp.keys():
		if not diffs.has(did): return "missing difficulty %s" % str(did)
		var d: Dictionary = diffs[did]; var e: Array = exp[did]; var at: Dictionary = d.get("ai_tiers", {})
		if int(d.get("medicine_cap", -99)) != int(e[0]) or str(d.get("battle_style", "")) != str(e[1]) or str(at.get("wild", "")) != str(e[2]) or str(at.get("boss_legendary", "")) != str(e[3]) or str(at.get("trainer", "")) != str(e[4]) or int(d.get("stamina_battle_cost", 0)) != int(e[5]) or int(d.get("stamina_faint_cost", 0)) != int(e[6]): return "difficulty %s values mismatch" % str(did)
		if str(AI.call("get_tier_for_encounter", did, "wild")) != str(e[2]) or str(AI.call("get_tier_for_encounter", did, "boss_legendary")) != str(e[3]) or str(AI.call("get_tier_for_encounter", did, "trainer")) != str(e[4]): return "AI.get_tier_for_encounter mismatch on %s" % str(did)
	_sp_ovr = {9120: {"hp": 200, "types": ["normal"]}}
	var b := _make_battle(); b.set("is_wild", true)
	b.setup_sides([{"dex": 9120, "level": 50, "moves": [33]}], [{"dex": 9120, "level": 50, "moves": [33]}])
	var p0: Object = b.sides[0].active_battler(); p0.set("hp", 50)
	b.call("apply_difficulty", "standard"); b.set("medicine_used_count", 10)
	if int(b.get("medicine_cap")) != -1 or not bool((BagActionsRef.can_use_item(b, 0, 17, 0) as Dictionary)["ok"]): return "standard medicine_cap failed"
	b.call("apply_difficulty", "challenging"); b.set("medicine_used_count", 0)
	for _i in range(3):
		p0.set("hp", 50)
		if not bool((BagActionsRef.execute_item(b, 0, 17, 0) as Dictionary)["ok"]): return "challenging medicine within cap failed"
	p0.set("hp", 50)
	if bool((BagActionsRef.can_use_item(b, 0, 17, 0) as Dictionary)["ok"]) or not bool((BagActionsRef.can_use_item(b, 0, 4, 0) as Dictionary)["ok"]): return "challenging 4th medicine not blocked or ball blocked"
	b.call("apply_difficulty", "hardcore"); b.set("medicine_used_count", 0)
	return "" if (int(b.get("medicine_cap")) == 0 and not bool((BagActionsRef.can_use_item(b, 0, 17, 0) as Dictionary)["ok"]) and bool((BagActionsRef.can_use_item(b, 0, 4, 0) as Dictionary)["ok"])) else "hardcore medicine_cap=0 check failed"

func _case_ai_wild_tier() -> String:
	var AI := _load_scr("res://battle/ai.gd")
	if AI == null: return "missing res://battle/ai.gd"
	_sp_ovr = {9130: {"types": ["normal"]}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9130, "level": 50, "moves": [33, 85, 247, 150]}], [{"dex": 9130, "level": 50, "moves": [33]}])
	var mvs: Array = b.sides[0].active_battler().get("moves")
	(mvs[0] as Dictionary)["pp"] = 0; (mvs[1] as Dictionary)["disabled"] = true
	if (AI.call("get_legal_move_slots", b, 0) as Array).size() != 2: return "expected 2 legal slots"
	var rng := RandomNumberGenerator.new(); rng.seed = 11901
	var counts := {"move 3": 0, "move 4": 0}
	for _i in range(60):
		var ch: String = str((AI.call("choose_action", b, 0, "WILD", rng) as Dictionary).get("choice", ""))
		if not counts.has(ch): return "WILD chose illegal slot: %s" % ch
		counts[ch] = int(counts[ch]) + 1
	if int(counts["move 3"]) == 0 or int(counts["move 4"]) == 0: return "WILD not uniform across legal slots: %s" % str(counts)
	(mvs[2] as Dictionary)["pp"] = 0; (mvs[3] as Dictionary)["disabled"] = true
	return "" if int((AI.call("choose_action", b, 0, "WILD", rng) as Dictionary).get("move_id", 0)) == 165 else "WILD all-unusable did not fall back to #165"

func _case_ai_scoring_readonly_and_static() -> String:
	var AI := _load_scr("res://battle/ai.gd")
	if AI == null: return "missing res://battle/ai.gd"
	var src: String = FileAccess.get_file_as_string("res://battle/ai.gd")
	if src.find("get_damage") == -1 or (src.find("damage.gd") == -1 and src.find("BattleDamage") == -1): return "ai.gd static check: does not call BattleDamage.get_damage"
	if src.find("/ 50") != -1 or src.find("poke_round(") != -1 or src.find("* 2 / 5") != -1: return "ai.gd static check: duplicate damage formula detected"
	_sp_ovr = {9141: {"types": ["ghost"]}, 9142: {"hp": 125, "types": ["water"]}, 9143: {"hp": 125, "types": ["normal"]}}
	var r := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0})
	r.record_draws = true
	var b := _make_battle(r)
	b.setup_sides([{"dex": 9141, "level": 50, "moves": [33, 247, 85, 150]}], [{"dex": 9142, "level": 50, "moves": [33]}])
	var atk: Object = b.sides[0].active_battler(); var def: Object = b.sides[1].active_battler()
	atk.call("add_volatile", "cond_116", atk)
	var snap_before: String = JSON.stringify(b.snapshot()); var draws_before: int = r.draw_log.size()
	var scored: Array = AI.call("score_legal_moves", b, 0)
	for tier in ["BOSS_LEGENDARY", "TACTICAL"]:
		var act: Dictionary = AI.call("choose_action", b, 0, tier)
		if str(act.get("choice", "")) != "move 3" or int(act.get("move_id", 0)) != 85 or int(act.get("damage", -1)) != 74 or int(act.get("score", -1)) <= 0: return "%s wrong choice: %s" % [tier, str(act)]
	if JSON.stringify(b.snapshot()) != snap_before or r.draw_log.size() != draws_before or not r.unforced_draws.is_empty(): return "AI mutated live battle state or rng draw_log"
	var exp0 := [17, 51, 74, 0]
	for si in range(4):
		var sc: Dictionary = scored[si]
		var direct: int = 0 if si == 3 else _dmg(b, atk, def, int(sc["move_id"]), 92)
		if int(sc["score"]) != exp0[si] or int(sc["damage"]) != direct: return "slot %d score=%d dmg=%d exp=%d direct=%d" % [si, int(sc["score"]), int(sc["damage"]), exp0[si], direct]
	# Terrain (terrain:1 -> #85 = 96), Field Effects (cemetery+distortion -> #247 = 67) + Screen (cond_113 -> 17/33/37).
	b.field.set_terrain(1)
	if int((AI.call("score_move", b, 0, 2) as Dictionary)["score"]) != 96: return "AI terrain:1 #85 score != 96"
	b.field.clear_terrain(); b.set("field_effects_enabled", true); b.set("place_field_id", "cemetery"); b.set("in_distortion_field", true)
	if int((AI.call("score_move", b, 0, 1) as Dictionary)["score"]) != 67: return "AI cemetery+distortion #247 score != 67"
	b.sides[1].add_side_condition("cond_113", def)
	if int((AI.call("score_move", b, 0, 0) as Dictionary)["score"]) != 17 or int((AI.call("score_move", b, 0, 1) as Dictionary)["score"]) != 33 or int((AI.call("score_move", b, 0, 2) as Dictionary)["score"]) != 37: return "AI screen+field scores mismatch"
	# Field effect flips preferred move (#9005=54 vs #247=51 off-field -> #247=61 in cemetery).
	var bf := _make_battle()
	bf.setup_sides([{"dex": 9141, "level": 50, "moves": [247, 9005]}], [{"dex": 9142, "level": 50, "moves": [33]}])
	if int((AI.call("choose_action", bf, 0, "TACTICAL") as Dictionary)["move_id"]) != 9005: return "off-field AI did not pick #9005"
	bf.set("field_effects_enabled", true); bf.set("place_field_id", "cemetery")
	if int((AI.call("choose_action", bf, 0, "TACTICAL") as Dictionary)["move_id"]) != 247: return "cemetery AI did not flip to #247"
	# Burn, weather:1, held item 247, and ability #62 (exact match vs BattleDamage + zero recoil mutation).
	var bm := _make_battle()
	bm.setup_sides([{"dex": 9141, "level": 50, "status": 4, "ability_id": 35, "item_id": 0, "moves": [9004, 9002]}], [{"dex": 9143, "level": 50, "moves": [33]}])
	var ma: Object = bm.sides[0].active_battler(); var md: Object = bm.sides[1].active_battler()
	if int((AI.call("score_move", bm, 0, 0) as Dictionary)["score"]) != 17 or _dmg(bm, ma, md, 9004, 92) != 17: return "AI burned physical != 17"
	bm.field.set_weather(1); ma.set("item_id", 247)
	var msnap: String = JSON.stringify(bm.snapshot())
	var s_wtr: int = int((AI.call("score_move", bm, 0, 1) as Dictionary)["score"])
	var s_brn247: int = int((AI.call("score_move", bm, 0, 0) as Dictionary)["score"])
	if JSON.stringify(bm.snapshot()) != msnap: return "AI mutated live state with item 247"
	if s_wtr != 65 or _dmg(bm, ma, md, 9002, 92) != 65 or s_brn247 != _dmg(bm, ma, md, 9004, 92): return "AI weather/item247 mismatch"
	ma.set("ability_id", 62); ma.set("item_id", 0)
	var s_ab62: int = int((AI.call("score_move", bm, 0, 0) as Dictionary)["score"])
	return "" if (s_ab62 == 49 and _dmg(bm, ma, md, 9004, 92) == 49) else "AI ability #62 burn bypass mismatch: %d" % s_ab62

func _case_f132_m228_mega_before_switch() -> String:
	# F132 (Showdown data/moves.ts:14409-14424): #228 runs pending Mega Evolution before hitting a switching foe.
	# Base #306 Atk=130 -> 47 dmg (hp=148); Mega 10053 Atk=160 -> 58 dmg (hp=137).
	_sp_ovr = {
		306: {"hp": 70, "atk": 110, "def": 180, "spa": 60, "spd": 60, "spe": 50, "types": ["steel", "rock"], "mega_forms": [{"pokemon_id": 10053, "form": "mega", "base_stats": {"hp": 70, "atk": 140, "def": 230, "spa": 60, "spd": 80, "spe": 50}, "types": ["steel"], "ability_id": 35, "weight_hg": 3950}]},
		10053: {"dex": 306, "hp": 70, "atk": 140, "def": 230, "spa": 60, "spd": 80, "spe": 50, "types": ["steel"], "weight_hg": 3950},
		9150: {"hp": 120, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
		9151: {"hp": 120, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
	}
	var b := _make_battle()
	b.setup_sides([{"dex": 9150, "level": 50, "moves": [33]}, {"dex": 9151, "level": 50, "moves": [33]}], [{"dex": 306, "level": 50, "item_id": 706, "ability_id": 35, "moves": [228]}])
	var snap: Dictionary = b.make_choices("switch 2", "move 1 mega")
	var acts: Array = snap.get("action_order", [])
	if acts.size() < 2 or str((acts[0] as Dictionary).get("kind", "")) != "mega" or int((acts[0] as Dictionary).get("pokemon_id", 0)) != 10053 or str((acts[1] as Dictionary).get("kind", "")) != "move" or int((acts[1] as Dictionary).get("move_id", 0)) != 228:
		return "F132 mega must precede #228: acts=%s" % str(acts)
	var fled_hp: int = int(b.sides[0].pokemon[1].get("hp"))
	return "" if (int(b.sides[1].active_battler().get("pokemon_id")) == 10053 and fled_hp == 137) else "F132 post-Mega damage mismatch: pid=%d hp=%d exp=137" % [int(b.sides[1].active_battler().get("pokemon_id")), fled_hp]

func run_test() -> bool:
	var all_ok := true
	for row in [
		["field_effects_config", Callable(self, "_case_field_effects_config")],
		["field_effects_damage_and_parity", Callable(self, "_case_field_effects_damage_and_parity")],
		["weariness_and_config", Callable(self, "_case_weariness_and_config")],
		["difficulty_and_bag_caps", Callable(self, "_case_difficulty_and_bag_caps")],
		["ai_wild_tier", Callable(self, "_case_ai_wild_tier")],
		["ai_scoring_readonly_and_static", Callable(self, "_case_ai_scoring_readonly_and_static")],
		["f132_m228_mega_before_switch", Callable(self, "_case_f132_m228_mega_before_switch")],
	]:
		var err: String = str((row[1] as Callable).call())
		if err != "": push_error("battle_overlays_ai_test [%s]: %s" % [str(row[0]), err]); all_ok = false
	return all_ok
