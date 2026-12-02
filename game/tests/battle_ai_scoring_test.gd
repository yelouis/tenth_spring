extends Node

# Comprehensive CI-safe tests for Item 122b (Slice 13b Part B: Tactical & Boss AI
# Scoring Rules 1-9 + game/config/ai_weights.json, Decision 93, Plan §5.2c).
# Uses synthetic species and moves only (zero local data-pack cache dependency;
# zero species, move, ability, or item names).

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const BattleDamageRef := preload("res://battle/damage.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const WEIGHTS_PATH: String = "res://config/ai_weights.json"

const EXPECTED_WEIGHTS: Dictionary = {
	"sure_ko_base": 10000,
	"sure_ko_moves_first_bonus": 200,
	"non_sure_ko_base": 1000,
	"ttk_numerator": 2400,
	"damage_pct_scale": 200,
	"damage_pct_cap": 199,
	"heal_hp_below_pct": 50,
	"heal_critical_hp_pct": 25,
	"heal_base_score": 1800,
	"heal_critical_bonus": 300,
	"heal_sleep_penalty": 200,
	"status_sleep_score": 1300,
	"status_burn_score": 1250,
	"status_paralysis_score": 1250,
	"status_toxic_score": 1150,
	"status_poison_score": 950,
	"status_bulky_min_ttk": 3,
	"status_early_max_turn": 3,
	"status_early_bonus": 200,
	"setup_min_hp_pct": 60,
	"setup_base_score": 1350,
	"setup_ttk_cut_bonus": 150,
	"setup_speed_flip_bonus": 200,
	"setup_speed_only_score": 1450,
	"field_early_max_turn": 2,
	"field_early_bonus": 500,
	"field_screen_score": 950,
	"field_screen_match_bonus": 100,
	"field_weather_score": 920,
	"field_terrain_score": 920,
	"field_hazard_score": 950,
	"field_hazard_extra_layer_score": 700,
	"protect_dot_stall_score": 1500,
	"protect_passive_heal_score": 1450,
	"protect_synergy_bonus": 100,
	"protect_scout_score": 700,
	"protect_scout_max_turn": 1,
	"switch_bad_atk_min_ttk": 5,
	"switch_threat_max_ttk": 2,
	"switch_min_candidate_survival_ttk": 2,
	"switch_base_score": 2200,
	"switch_safety_bonus_per_ttk": 100,
	"switch_offense_bonus": 200,
}

var _sp_ovr: Dictionary = {}


func _load_ai() -> GDScript:
	if not ResourceLoader.exists("res://battle/ai.gd"):
		return null
	var r: Variant = load("res://battle/ai.gd")
	return r as GDScript if r is GDScript else null


func _synth_sp(dex: int) -> Dictionary:
	var c: Dictionary = _sp_ovr.get(dex, {})
	var b := {
		"hp": int(c.get("hp", 80)),
		"atk": int(c.get("atk", 80)),
		"def": int(c.get("def", 80)),
		"spa": int(c.get("spa", 80)),
		"spd": int(c.get("spd", 80)),
		"spe": int(c.get("spe", 80)),
	}
	return {
		"dex": int(c.get("dex", dex)),
		"base_stats": b,
		"types": c.get("types", ["normal"]),
		"abilities": c.get("abilities", [35]),
		"weight_hg": int(c.get("weight_hg", 500)),
		"gender_rate": 4,
	}


func _synth_mv(mid: int) -> Dictionary:
	match mid:
		14: return {"id": 14, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "self", "boosts": {"atk": 2}, "flags": ["snatch"], "meta": {"crit_rate": 0}}
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		73: return {"id": 73, "effect_type": "Move", "type": "grass", "damage_class": "status", "power": 0, "accuracy": 90, "pp": 10, "priority": 0, "target": "normal", "volatile": "cond_73", "flags": ["protect", "reflectable"], "meta": {"crit_rate": 0}}
		85: return {"id": 85, "effect_type": "Move", "type": "electric", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		86: return {"id": 86, "effect_type": "Move", "type": "electric", "damage_class": "status", "power": 0, "accuracy": 90, "pp": 20, "priority": 0, "target": "normal", "status": 1, "ignore_immunity": false, "flags": ["protect", "reflectable"], "meta": {"crit_rate": 0}}
		92: return {"id": 92, "effect_type": "Move", "type": "poison", "damage_class": "status", "power": 0, "accuracy": 90, "pp": 10, "priority": 0, "target": "normal", "status": 6, "flags": ["protect", "reflectable"], "meta": {"crit_rate": 0}}
		95: return {"id": 95, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 60, "pp": 20, "priority": 0, "target": "normal", "status": 2, "flags": ["protect", "reflectable"], "meta": {"crit_rate": 0}}
		97: return {"id": 97, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 30, "priority": 0, "target": "self", "boosts": {"spe": 2}, "flags": ["snatch"], "meta": {"crit_rate": 0}}
		98: return {"id": 98, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 30, "priority": 1, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		105: return {"id": 105, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "heal": [1, 2], "flags": ["heal", "snatch"], "meta": {"crit_rate": 0}}
		113: return {"id": 113, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 30, "priority": 0, "target": "allySide", "side_condition": "cond_113", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		115: return {"id": 115, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "allySide", "side_condition": "cond_115", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		147: return {"id": 147, "effect_type": "Move", "type": "grass", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "status": 2, "flags": ["powder", "protect", "reflectable"], "meta": {"crit_rate": 0}}
		150: return {"id": 150, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}
		156: return {"id": 156, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "flags": ["heal", "snatch"], "meta": {"crit_rate": 0}}
		164: return {"id": 164, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "volatile": "cond_164", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		182: return {"id": 182, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 4, "target": "self", "volatile": "cond_182", "flags": [], "meta": {"crit_rate": 0}}
		191: return {"id": 191, "effect_type": "Move", "type": "ground", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foeSide", "side_condition": "cond_191", "flags": ["reflectable"], "meta": {"crit_rate": 0}}
		219: return {"id": 219, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 25, "priority": 0, "target": "allySide", "side_condition": "cond_219", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		240: return {"id": 240, "effect_type": "Move", "type": "water", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "all", "weather": 1, "flags": [], "meta": {"crit_rate": 0}}
		247: return {"id": 247, "effect_type": "Move", "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		261: return {"id": 261, "effect_type": "Move", "type": "fire", "damage_class": "status", "power": 0, "accuracy": 85, "pp": 15, "priority": 0, "target": "normal", "status": 4, "flags": ["protect", "reflectable"], "meta": {"crit_rate": 0}}
		349: return {"id": 349, "effect_type": "Move", "type": "dragon", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "self", "boosts": {"atk": 1, "spe": 1}, "flags": ["snatch"], "meta": {"crit_rate": 0}}
		390: return {"id": 390, "effect_type": "Move", "type": "poison", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foeSide", "side_condition": "cond_390", "flags": ["reflectable"], "meta": {"crit_rate": 0}}
		433: return {"id": 433, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": -7, "target": "all", "pseudo_weather": "cond_433", "flags": [], "meta": {"crit_rate": 0}}
		446: return {"id": 446, "effect_type": "Move", "type": "rock", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foeSide", "side_condition": "cond_446", "flags": ["reflectable"], "meta": {"crit_rate": 0}}
		564: return {"id": 564, "effect_type": "Move", "type": "bug", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foeSide", "side_condition": "cond_564", "flags": ["reflectable"], "meta": {"crit_rate": 0}}
		580: return {"id": 580, "effect_type": "Move", "type": "grass", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "all", "terrain": 2, "flags": [], "meta": {"crit_rate": 0}}
		9001: return {"id": 9001, "effect_type": "Move", "type": "grass", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9002: return {"id": 9002, "effect_type": "Move", "type": "water", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9003: return {"id": 9003, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9004: return {"id": 9004, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		9006: return {"id": 9006, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		9011: return {"id": 9011, "effect_type": "Move", "type": "fighting", "damage_class": "physical", "power": 140, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		9012: return {"id": 9012, "effect_type": "Move", "type": "fighting", "damage_class": "physical", "power": 115, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		9013: return {"id": 9013, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "self", "boosts": {"atk": 1}, "flags": ["snatch"], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle(rng: RefCounted = null) -> RefCounted:
	var r: RefCounted = rng if rng != null else BattleRandomRef.create_policy({
		"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 92, "speed_tie": 0,
		"all_chances": "never", "stall": "always",
	})
	return BattleStateRef.new(r, AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))


func _find_score(act: Dictionary, mid: int) -> int:
	var scores: Array = act.get("scores", [])
	for s_v in scores:
		if s_v is Dictionary and int((s_v as Dictionary).get("move_id", 0)) == mid:
			return int((s_v as Dictionary).get("score", -1))
	return -9999


func _case_weights_config_contract() -> String:
	if not FileAccess.file_exists(WEIGHTS_PATH):
		return "missing %s" % WEIGHTS_PATH
	var raw: String = FileAccess.get_file_as_string(WEIGHTS_PATH)
	var doc_v: Variant = JSON.parse_string(raw)
	if not (doc_v is Dictionary):
		return "invalid JSON in %s" % WEIGHTS_PATH
	var doc: Dictionary = doc_v
	if int(doc.get("schema_version", 0)) != 1:
		return "ai_weights.json schema_version != 1: %s" % str(doc.get("schema_version"))
	var weights_v: Variant = doc.get("weights", null)
	if not (weights_v is Dictionary):
		return "ai_weights.json missing weights dict"
	var weights: Dictionary = weights_v
	if weights.size() < EXPECTED_WEIGHTS.size():
		return "ai_weights.json key count %d < expected %d" % [weights.size(), EXPECTED_WEIGHTS.size()]
	for k in EXPECTED_WEIGHTS.keys():
		if not weights.has(k):
			return "ai_weights.json missing key %s" % str(k)
		var entry_v: Variant = weights[k]
		if not (entry_v is Dictionary):
			return "ai_weights.json key %s entry is not a Dictionary" % str(k)
		var entry: Dictionary = entry_v
		if not entry.has("value") or int(entry["value"]) != int(EXPECTED_WEIGHTS[k]):
			return "ai_weights.json key %s value=%s exp=%d" % [str(k), str(entry.get("value")), int(EXPECTED_WEIGHTS[k])]
		var why_s: String = str(entry.get("why", "")).strip_edges()
		if why_s.length() < 8:
			return "ai_weights.json key %s missing/short why string" % str(k)
	for k_all in weights.keys():
		var e_all: Variant = weights[k_all]
		if not (e_all is Dictionary) or str((e_all as Dictionary).get("why", "")).strip_edges() == "":
			return "ai_weights.json extra key %s missing non-empty why" % str(k_all)
	var AI := _load_ai()
	if AI == null:
		return "missing res://battle/ai.gd"
	if not AI.has_method("load_weights_config") or not AI.has_method("load_weights"):
		return "BattleAI missing load_weights_config / load_weights"
	var loaded_cfg: Dictionary = AI.call("load_weights_config", WEIGHTS_PATH)
	var loaded_w: Dictionary = AI.call("load_weights", WEIGHTS_PATH)
	if int(loaded_cfg.get("schema_version", 0)) != 1 or loaded_w.size() != weights.size():
		return "BattleAI.load_weights mismatch: cfg=%s size=%d" % [str(loaded_cfg.get("schema_version")), loaded_w.size()]
	for k in EXPECTED_WEIGHTS.keys():
		if int(loaded_w.get(k, -999)) != int(EXPECTED_WEIGHTS[k]):
			return "BattleAI.load_weights[%s]=%s exp=%d" % [str(k), str(loaded_w.get(k)), int(EXPECTED_WEIGHTS[k])]
	return ""


func _case_rule1_2_ttk_and_sure_ko() -> String:
	var AI := _load_ai()
	if AI == null: return "missing res://battle/ai.gd"
	_sp_ovr = {
		9201: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
		9202: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 100, "types": ["normal"]},
		9203: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 60, "types": ["normal"]},
	}
	# Rule 1 (TTK): 155 HP target; #33 (25 dmg, ttk=7, score=374) vs #9004 (51 dmg, ttk=4, score=665).
	var b1 := _make_battle()
	b1.setup_sides([{"dex": 9201, "level": 50, "moves": [33]}], [{"dex": 9201, "level": 50, "moves": [33, 9004]}])
	var act1: Dictionary = AI.call("choose_action", b1, 1, "TACTICAL")
	if str(act1.get("choice", "")) != "move 2" or int(act1.get("move_id", 0)) != 9004 or int(act1.get("score", -1)) != 665:
		return "R1 TTK mismatch: %s (exp move 2 #9004 score=665)" % str(act1)
	var sc33: int = _find_score(act1, 33)
	if sc33 != 374:
		return "R1 #33 score=%d exp=374" % sc33

	# Rule 2 Pick (faster Sure KO): AI 60/155 Spe 120 vs Player 45/155 Spe 100 (foe #33 dmg 25).
	# #9004 (51>=45, faster) = 10200 beats #105 heal (1800) and #14 setup.
	var b2 := _make_battle()
	b2.setup_sides(
		[{"dex": 9201, "level": 50, "start_hp": 45, "moves": [33]}],
		[{"dex": 9202, "level": 50, "start_hp": 60, "moves": [105, 14, 9004]}]
	)
	for tier in ["BOSS_LEGENDARY", "TACTICAL"]:
		var act2: Dictionary = AI.call("choose_action", b2, 1, tier)
		if str(act2.get("choice", "")) != "move 3" or int(act2.get("move_id", 0)) != 9004 or int(act2.get("score", -1)) != 10200:
			return "R2 faster Sure KO (%s) mismatch: %s (exp move 3 score=10200)" % [tier, str(act2)]

	# Rule 2 Pick (slower surviving Sure KO): AI 100/155 Spe 80 vs Player 45/155 Spe 100 (foe #9004 dmg 51 < 100).
	var b3 := _make_battle()
	b3.setup_sides(
		[{"dex": 9201, "level": 50, "start_hp": 45, "moves": [9004]}],
		[{"dex": 9203, "level": 50, "start_hp": 100, "moves": [14, 9004]}]
	)
	var act3: Dictionary = AI.call("choose_action", b3, 1, "TACTICAL")
	if str(act3.get("choice", "")) != "move 2" or int(act3.get("move_id", 0)) != 9004 or int(act3.get("score", -1)) != 10000:
		return "R2 slower surviving Sure KO mismatch: %s (exp move 2 score=10000)" % str(act3)

	# Rule 2 Don't-Pick (slower move that gets KO'd first is NOT a Sure KO):
	# AI 40/155 Spe 80 vs Player 20/155 Spe 100 (foe #9004 dmg 51 >= 40).
	# Slot 0 #9004 (pri 0, 51>=20, NOT sure KO -> 1000+199=1199) vs Slot 1 #98 (pri +1, 25>=20, Sure KO -> 10200).
	var b4 := _make_battle()
	b4.setup_sides(
		[{"dex": 9201, "level": 50, "start_hp": 20, "moves": [9004]}],
		[{"dex": 9203, "level": 50, "start_hp": 40, "moves": [9004, 98]}]
	)
	var act4: Dictionary = AI.call("choose_action", b4, 1, "TACTICAL")
	var sc9004: int = _find_score(act4, 9004)
	if str(act4.get("choice", "")) != "move 2" or int(act4.get("move_id", 0)) != 98 or int(act4.get("score", -1)) != 10200 or sc9004 != 1199:
		return "R2 slower-KO'd-first don't-pick mismatch: act=%s sc9004=%d (exp move 2 #98=10200, #9004=1199)" % [str(act4), sc9004]

	# Under cond_433 (speed reversal), AI (Spe 80 -> action_speed 1728) outspeeds Player (Spe 100 -> 1708),
	# flipping #9004 from 1199 to 10200 (ties with #98 at 10200 -> lower move slot 0 wins!).
	b4.field.add_pseudo_weather("cond_433")
	var act4_tr: Dictionary = AI.call("choose_action", b4, 1, "TACTICAL")
	if str(act4_tr.get("choice", "")) != "move 1" or int(act4_tr.get("move_id", 0)) != 9004 or int(act4_tr.get("score", -1)) != 10200:
		return "R2 cond_433 speed-reversal flip mismatch: %s (exp move 1 #9004=10200)" % str(act4_tr)
	return ""


func _case_rule3_healing() -> String:
	var AI := _load_ai()
	if AI == null: return "missing res://battle/ai.gd"
	_sp_ovr = {
		9210: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 100, "types": ["normal"]},
		9211: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
		9212: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 60, "types": ["normal"]},
		9213: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["fighting"]},
	}
	# Pick (below half HP & survives through heal): AI 80/200 Spe 120 vs Player 200 HP Spe 100 (dmg 51).
	# #105 heals 100 -> 180 > 51 -> score 1800 > #9004 (651).
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9211, "level": 50, "moves": [9004]}],
		[{"dex": 9210, "level": 50, "start_hp": 80, "moves": [9004, 105]}]
	)
	var act_pick: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if str(act_pick.get("choice", "")) != "move 2" or int(act_pick.get("move_id", 0)) != 105 or int(act_pick.get("score", -1)) != 1800:
		return "R3 low-HP heal pick mismatch: %s (exp move 2 #105=1800)" % str(act_pick)

	# Pick (critical HP <25% bonus -> 2100): AI 40/200, faster, 40+100=140 > 51.
	b.sides[1].active_battler().set("hp", 40)
	var act_crit: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if int(act_crit.get("move_id", 0)) != 105 or int(act_crit.get("score", -1)) != 2100:
		return "R3 critical-HP heal mismatch: %s (exp #105=2100)" % str(act_crit)

	# Don't-Pick (full HP — Falsifier 4!): AI 200/200 -> #105 MUST score 0 -> picks #9004 (651).
	b.sides[1].active_battler().set("hp", 200)
	var act_full: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if str(act_full.get("choice", "")) != "move 1" or int(act_full.get("move_id", 0)) != 9004 or _find_score(act_full, 105) != 0:
		return "R3 full-HP heal don't-pick failed: act=%s sc105=%d (exp move 1, #105=0)" % [str(act_full), _find_score(act_full, 105)]

	# Don't-Pick (exactly 50% HP = 100/200, not strictly < 50%): #105 scores 0 -> picks #9004.
	b.sides[1].active_battler().set("hp", 100)
	var act_half: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if int(act_half.get("move_id", 0)) != 9004 or _find_score(act_half, 105) != 0:
		return "R3 50%-HP heal don't-pick failed: act=%s sc105=%d" % [str(act_half), _find_score(act_half, 105)]

	# Don't-Pick (player KOs through heal): AI 60/200 faster, player #9011 deals 170 >= 60+100=160.
	var b_ko := _make_battle()
	b_ko.setup_sides(
		[{"dex": 9213, "level": 50, "moves": [9011]}],
		[{"dex": 9210, "level": 50, "start_hp": 60, "moves": [9004, 105]}]
	)
	var act_ko: Dictionary = AI.call("choose_action", b_ko, 1, "TACTICAL")
	if str(act_ko.get("choice", "")) != "move 1" or int(act_ko.get("move_id", 0)) != 9004 or _find_score(act_ko, 105) != 0:
		return "R3 KO-through-heal don't-pick failed: act=%s sc105=%d" % [str(act_ko), _find_score(act_ko, 105)]

	# Slower AI: survives 90-51+100=139 > 51 -> picks #105; at 45/200 gets KO'd first (51>=45) -> picks #9004.
	var b_sl := _make_battle()
	b_sl.setup_sides(
		[{"dex": 9211, "level": 50, "moves": [9004]}],
		[{"dex": 9212, "level": 50, "start_hp": 90, "moves": [9004, 105]}]
	)
	var act_sl_ok: Dictionary = AI.call("choose_action", b_sl, 1, "TACTICAL")
	if int(act_sl_ok.get("move_id", 0)) != 105 or int(act_sl_ok.get("score", -1)) != 1800:
		return "R3 slower surviving heal failed: %s" % str(act_sl_ok)
	b_sl.sides[1].active_battler().set("hp", 45)
	var act_sl_ko: Dictionary = AI.call("choose_action", b_sl, 1, "TACTICAL")
	if int(act_sl_ko.get("move_id", 0)) != 9004 or _find_score(act_sl_ko, 105) != 0:
		return "R3 slower KO-before-heal don't-pick failed: %s" % str(act_sl_ko)

	# Heal-blocked volatile cond_377 -> #105 = 0.
	b.sides[1].active_battler().set("hp", 80)
	b.sides[1].active_battler().call("add_volatile", "cond_377", b.sides[0].active_battler())
	var act_hb: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if int(act_hb.get("move_id", 0)) != 9004 or _find_score(act_hb, 105) != 0:
		return "R3 cond_377 heal-block failed: %s" % str(act_hb)

	# Cemetery 0.75x non-Ghost heal interaction: player #9012 deals 140; AI at 60/200 heals 100 (160>140)
	# off-field -> picks #105, but only 75 (135<=140) in cemetery -> does NOT pick #105!
	var b_cem := _make_battle()
	b_cem.setup_sides(
		[{"dex": 9213, "level": 50, "moves": [9012]}],
		[{"dex": 9210, "level": 50, "start_hp": 60, "moves": [9004, 105]}]
	)
	var act_cem_off: Dictionary = AI.call("choose_action", b_cem, 1, "TACTICAL")
	if int(act_cem_off.get("move_id", 0)) != 105:
		return "R3 cemetery-off heal failed: %s" % str(act_cem_off)
	b_cem.set("field_effects_enabled", true)
	b_cem.set("place_field_id", "cemetery")
	var act_cem_on: Dictionary = AI.call("choose_action", b_cem, 1, "TACTICAL")
	if int(act_cem_on.get("move_id", 0)) != 9004 or _find_score(act_cem_on, 105) != 0:
		return "R3 cemetery 0.75x KO-through-heal failed: %s" % str(act_cem_on)
	return ""


func _case_rule4_status() -> String:
	var AI := _load_ai()
	if AI == null: return "missing res://battle/ai.gd"
	_sp_ovr = {
		9220: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
		9221: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 100, "types": ["normal"]},
		9222: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 60, "types": ["normal"]},
		9223: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["fire"]},
		9224: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 100, "types": ["electric"]},
		9225: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 100, "types": ["ground"]},
		9226: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["steel"]},
		9227: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["poison"]},
		9228: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["grass"]},
	}
	# Picks on Turn 1 (+200 early bonus) vs 200 HP Normal (#9004 = 651):
	# Sleep #95 -> 1500
	var b_slp := _make_battle()
	b_slp.setup_sides([{"dex": 9220, "level": 50, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, 95]}])
	var a_slp: Dictionary = AI.call("choose_action", b_slp, 1, "TACTICAL")
	if int(a_slp.get("move_id", 0)) != 95 or int(a_slp.get("score", -1)) != 1500:
		return "R4 sleep pick mismatch: %s (exp #95=1500)" % str(a_slp)

	# Burn #261 vs physical attacker -> 1450
	var b_brn := _make_battle()
	b_brn.setup_sides([{"dex": 9220, "level": 50, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, 261]}])
	var a_brn: Dictionary = AI.call("choose_action", b_brn, 1, "TACTICAL")
	if int(a_brn.get("move_id", 0)) != 261 or int(a_brn.get("score", -1)) != 1450:
		return "R4 burn pick mismatch: %s (exp #261=1450)" % str(a_brn)

	# Paralysis #86 vs faster target (Spe 120 > 100) -> 1450
	var b_par := _make_battle()
	b_par.setup_sides([{"dex": 9221, "level": 50, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, 86]}])
	var a_par: Dictionary = AI.call("choose_action", b_par, 1, "TACTICAL")
	if int(a_par.get("move_id", 0)) != 86 or int(a_par.get("score", -1)) != 1450:
		return "R4 par pick mismatch: %s (exp #86=1450)" % str(a_par)

	# Toxic #92 vs bulky target (200 HP -> ttk=4 >= 3) -> 1350
	var b_tox := _make_battle()
	b_tox.setup_sides([{"dex": 9220, "level": 50, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, 92]}])
	var a_tox: Dictionary = AI.call("choose_action", b_tox, 1, "TACTICAL")
	if int(a_tox.get("move_id", 0)) != 92 or int(a_tox.get("score", -1)) != 1350:
		return "R4 tox pick mismatch: %s (exp #92=1350)" % str(a_tox)

	# Don't-Pick: unsuitable targets (burn vs pure special, par vs slower, tox vs frail 2HKO, late burn < 2HKO)
	var b_brn_sp := _make_battle()
	b_brn_sp.setup_sides([{"dex": 9220, "level": 50, "moves": [9002]}], [{"dex": 9220, "level": 50, "moves": [9004, 261]}])
	var a_brn_sp: Dictionary = AI.call("choose_action", b_brn_sp, 1, "TACTICAL")
	if int(a_brn_sp.get("move_id", 0)) != 9004 or _find_score(a_brn_sp, 261) != 0:
		return "R4 burn vs special don't-pick failed: %s" % str(a_brn_sp)

	var b_par_sl := _make_battle()
	b_par_sl.setup_sides([{"dex": 9222, "level": 50, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, 86]}])
	var a_par_sl: Dictionary = AI.call("choose_action", b_par_sl, 1, "TACTICAL")
	if int(a_par_sl.get("move_id", 0)) != 9004 or _find_score(a_par_sl, 86) != 0:
		return "R4 par vs slower don't-pick failed: %s" % str(a_par_sl)

	var b_tox_fr := _make_battle()
	b_tox_fr.setup_sides([{"dex": 9220, "level": 50, "start_hp": 90, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, 92]}])
	var a_tox_fr: Dictionary = AI.call("choose_action", b_tox_fr, 1, "TACTICAL")
	if int(a_tox_fr.get("move_id", 0)) != 9004 or _find_score(a_tox_fr, 92) != 0:
		return "R4 tox vs frail 2HKO don't-pick failed: %s" % str(a_tox_fr)

	# Late turn (turn=5) vs 90 HP 2HKO target (#9004=1313 > #261 late 1250)
	var b_late := _make_battle()
	b_late.setup_sides([{"dex": 9220, "level": 50, "start_hp": 90, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, 261]}])
	b_late.set("turn", 5)
	var a_late: Dictionary = AI.call("choose_action", b_late, 1, "TACTICAL")
	if int(a_late.get("move_id", 0)) != 9004 or _find_score(a_late, 261) != 1250:
		return "R4 late burn vs 2HKO failed: act=%s sc261=%d" % [str(a_late), _find_score(a_late, 261)]

	# Don't-Pick: already statused target
	b_slp.sides[0].active_battler().call("set_status", StatsRef.STATUS_PAR)
	var a_already: Dictionary = AI.call("choose_action", b_slp, 1, "TACTICAL")
	if int(a_already.get("move_id", 0)) != 9004 or _find_score(a_already, 95) != 0:
		return "R4 already-statused don't-pick failed: %s" % str(a_already)

	# Don't-Pick: Immune targets (Falsifier 5 — type, ability, cond_219, terrain:3, cond_164!)
	var type_imm_cases := [
		["fire_vs_brn", 9223, 261],
		["electric_vs_par", 9224, 86],
		["ground_vs_par", 9225, 86],
		["steel_vs_tox", 9226, 92],
		["poison_vs_tox", 9227, 92],
		["grass_vs_powder_slp", 9228, 147],
	]
	for tc in type_imm_cases:
		var bt := _make_battle()
		bt.setup_sides([{"dex": int(tc[1]), "level": 50, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, int(tc[2])]}])
		var at: Dictionary = AI.call("choose_action", bt, 1, "TACTICAL")
		if int(at.get("move_id", 0)) != 9004 or _find_score(at, int(tc[2])) != 0:
			return "R4 type-immunity %s failed: act=%s sc=%d" % [str(tc[0]), str(at), _find_score(at, int(tc[2]))]

	var ab_imm_cases := [
		["ab15_vs_slp", 9220, 15, 95],
		["ab41_vs_brn", 9220, 41, 261],
		["ab7_vs_par", 9221, 7, 86],
		["ab17_vs_tox", 9220, 17, 92],
	]
	for ac in ab_imm_cases:
		var ba := _make_battle()
		ba.setup_sides([{"dex": int(ac[1]), "level": 50, "ability_id": int(ac[2]), "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, int(ac[3])]}])
		var aa: Dictionary = AI.call("choose_action", ba, 1, "TACTICAL")
		if int(aa.get("move_id", 0)) != 9004 or _find_score(aa, int(ac[3])) != 0:
			return "R4 ability-immunity %s failed: act=%s sc=%d" % [str(ac[0]), str(aa), _find_score(aa, int(ac[3]))]

	# Side status-guard (cond_219) on player side
	var b_sg := _make_battle()
	b_sg.setup_sides([{"dex": 9220, "level": 50, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, 95]}])
	b_sg.sides[0].add_side_condition("cond_219", b_sg.sides[0].active_battler())
	var a_sg: Dictionary = AI.call("choose_action", b_sg, 1, "TACTICAL")
	if int(a_sg.get("move_id", 0)) != 9004 or _find_score(a_sg, 95) != 0:
		return "R4 cond_219 immunity failed: %s" % str(a_sg)

	# Grounded anti-status terrain (terrain:3)
	var b_mt := _make_battle()
	b_mt.setup_sides([{"dex": 9220, "level": 50, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, 261]}])
	b_mt.field.set_terrain(3)
	var a_mt: Dictionary = AI.call("choose_action", b_mt, 1, "TACTICAL")
	if int(a_mt.get("move_id", 0)) != 9004 or _find_score(a_mt, 261) != 0:
		return "R4 terrain:3 immunity failed: %s" % str(a_mt)

	# Decoy barrier (cond_164) on target
	var b_sub := _make_battle()
	b_sub.setup_sides([{"dex": 9220, "level": 50, "moves": [9004]}], [{"dex": 9220, "level": 50, "moves": [9004, 95]}])
	b_sub.sides[0].active_battler().call("add_volatile", "cond_164", b_sub.sides[0].active_battler())
	var a_sub: Dictionary = AI.call("choose_action", b_sub, 1, "TACTICAL")
	if int(a_sub.get("move_id", 0)) != 9004 or _find_score(a_sub, 95) != 0:
		return "R4 cond_164 immunity failed: %s" % str(a_sub)
	return ""


func _case_rule5_setup() -> String:
	var AI := _load_ai()
	if AI == null: return "missing res://battle/ai.gd"
	_sp_ovr = {
		9230: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
		9231: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
		9232: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 100, "types": ["fighting"]},
		9233: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 60, "types": ["normal"]},
	}
	# Pick (healthy 155/155 HP, player 150 HP deals 51 < 155; #9004 51 dmg ttk=3 -> #14 +2 Atk 99 dmg ttk=2, cut=1):
	# #14 score = 1350 + 150 = 1500 > #9004 (868).
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9231, "level": 50, "start_hp": 150, "moves": [9004]}],
		[{"dex": 9230, "level": 50, "moves": [9004, 14]}]
	)
	var a_pick: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if str(a_pick.get("choice", "")) != "move 2" or int(a_pick.get("move_id", 0)) != 14 or int(a_pick.get("score", -1)) != 1500:
		return "R5 setup pick mismatch: %s (exp move 2 #14=1500)" % str(a_pick)

	# Pick (speed-only boost #97 flips slower Spe 80 -> 160 > 100 while healthy and surviving):
	var b_spd := _make_battle()
	b_spd.setup_sides(
		[{"dex": 9231, "level": 50, "start_hp": 150, "moves": [9004]}],
		[{"dex": 9233, "level": 50, "moves": [9004, 97]}]
	)
	var a_spd: Dictionary = AI.call("choose_action", b_spd, 1, "TACTICAL")
	if int(a_spd.get("move_id", 0)) != 97 or int(a_spd.get("score", -1)) != 1450:
		return "R5 speed-flip setup mismatch: %s (exp #97=1450)" % str(a_spd)

	# Don't-Pick (player KOs AI first: #9011 deals 170 >= 155)
	var b_ko := _make_battle()
	b_ko.setup_sides(
		[{"dex": 9232, "level": 50, "start_hp": 150, "moves": [9011]}],
		[{"dex": 9230, "level": 50, "moves": [9004, 14]}]
	)
	var a_ko: Dictionary = AI.call("choose_action", b_ko, 1, "TACTICAL")
	if int(a_ko.get("move_id", 0)) != 9004 or _find_score(a_ko, 14) != 0:
		return "R5 player-KO-first setup don't-pick failed: %s" % str(a_ko)

	# Don't-Pick (low HP < 60%: 80/155 = 51%)
	b.sides[1].active_battler().set("hp", 80)
	var a_low: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if int(a_low.get("move_id", 0)) != 9004 or _find_score(a_low, 14) != 0:
		return "R5 low-HP setup don't-pick failed: %s" % str(a_low)

	# Don't-Pick (boost does NOT cut TTK: #14 +2 Atk with only special attack #9002 -> ttk_cut=0)
	var b_nocut := _make_battle()
	b_nocut.setup_sides(
		[{"dex": 9231, "level": 50, "start_hp": 150, "moves": [9004]}],
		[{"dex": 9230, "level": 50, "moves": [9002, 14]}]
	)
	var a_nocut: Dictionary = AI.call("choose_action", b_nocut, 1, "TACTICAL")
	if int(a_nocut.get("move_id", 0)) != 9002 or _find_score(a_nocut, 14) != 0:
		return "R5 non-TTK-cutting setup don't-pick failed: %s" % str(a_nocut)

	# Don't-Pick (+1 Atk #9013 gives 76 dmg vs 153 HP: still 3HKO ceil(153/51)=3 -> ceil(153/76)=3 -> ttk_cut=0)
	var b_nocut2 := _make_battle()
	b_nocut2.setup_sides(
		[{"dex": 9231, "level": 50, "start_hp": 153, "moves": [9004]}],
		[{"dex": 9230, "level": 50, "moves": [9004, 9013]}]
	)
	var a_nocut2: Dictionary = AI.call("choose_action", b_nocut2, 1, "TACTICAL")
	if int(a_nocut2.get("move_id", 0)) != 9004 or _find_score(a_nocut2, 9013) != 0:
		return "R5 +1 Atk same-TTK don't-pick failed: %s" % str(a_nocut2)
	return ""


func _case_rule6_screens_weather_terrain_hazards() -> String:
	var AI := _load_ai()
	if AI == null: return "missing res://battle/ai.gd"
	_sp_ovr = {
		9240: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
	}
	# Screen #115 vs physical player (Turn 1: 950 + 100 + 500 = 1550 > #9004 651); already active -> 0.
	var b_sc := _make_battle()
	b_sc.setup_sides([{"dex": 9240, "level": 50, "moves": [9004]}], [{"dex": 9240, "level": 50, "moves": [9004, 115]}])
	var a_sc: Dictionary = AI.call("choose_action", b_sc, 1, "TACTICAL")
	if int(a_sc.get("move_id", 0)) != 115 or int(a_sc.get("score", -1)) != 1550:
		return "R6 screen #115 pick mismatch: %s (exp #115=1550)" % str(a_sc)
	b_sc.sides[1].add_side_condition("cond_115", b_sc.sides[1].active_battler())
	var a_sc_up: Dictionary = AI.call("choose_action", b_sc, 1, "TACTICAL")
	if int(a_sc_up.get("move_id", 0)) != 9004 or _find_score(a_sc_up, 115) != 0:
		return "R6 already-active screen don't-pick failed: %s" % str(a_sc_up)

	# Special screen #113 vs special player -> 1550; already active -> 0.
	var b_ls := _make_battle()
	b_ls.setup_sides([{"dex": 9240, "level": 50, "moves": [9002]}], [{"dex": 9240, "level": 50, "moves": [9004, 113]}])
	var a_ls: Dictionary = AI.call("choose_action", b_ls, 1, "TACTICAL")
	if int(a_ls.get("move_id", 0)) != 113 or int(a_ls.get("score", -1)) != 1550:
		return "R6 screen #113 pick mismatch: %s (exp #113=1550)" % str(a_ls)
	b_ls.sides[1].add_side_condition("cond_113", b_ls.sides[1].active_battler())
	var a_ls_up: Dictionary = AI.call("choose_action", b_ls, 1, "TACTICAL")
	if int(a_ls_up.get("move_id", 0)) != 9004 or _find_score(a_ls_up, 113) != 0:
		return "R6 already-active #113 don't-pick failed: %s" % str(a_ls_up)

	# Weather #240 (weather:1): Turn 1 -> 920+500=1420; already weather:1 -> 0.
	var b_w := _make_battle()
	b_w.setup_sides([{"dex": 9240, "level": 50, "moves": [9004]}], [{"dex": 9240, "level": 50, "moves": [9004, 240]}])
	var a_w: Dictionary = AI.call("choose_action", b_w, 1, "TACTICAL")
	if int(a_w.get("move_id", 0)) != 240 or int(a_w.get("score", -1)) != 1420:
		return "R6 weather #240 pick mismatch: %s (exp #240=1420)" % str(a_w)
	b_w.field.set_weather(1)
	var a_w_up: Dictionary = AI.call("choose_action", b_w, 1, "TACTICAL")
	if int(a_w_up.get("move_id", 0)) != 9004 or _find_score(a_w_up, 240) != 0:
		return "R6 already-active weather don't-pick failed: %s" % str(a_w_up)

	# Terrain #580 (terrain:2): Turn 1 -> 920+500=1420; already terrain:2 -> 0.
	var b_t := _make_battle()
	b_t.setup_sides([{"dex": 9240, "level": 50, "moves": [9004]}], [{"dex": 9240, "level": 50, "moves": [9004, 580]}])
	var a_t: Dictionary = AI.call("choose_action", b_t, 1, "TACTICAL")
	if int(a_t.get("move_id", 0)) != 580 or int(a_t.get("score", -1)) != 1420:
		return "R6 terrain #580 pick mismatch: %s (exp #580=1420)" % str(a_t)
	b_t.field.set_terrain(2)
	var a_t_up: Dictionary = AI.call("choose_action", b_t, 1, "TACTICAL")
	if int(a_t_up.get("move_id", 0)) != 9004 or _find_score(a_t_up, 580) != 0:
		return "R6 already-active terrain don't-pick failed: %s" % str(a_t_up)

	# Hazards (#446, #191, #390, #564): Pick with >=1 foe bench (1450); Don't-Pick with 0 foe bench (Falsifier 3)!
	for hz_mid in [446, 191, 390, 564]:
		var b_hz := _make_battle()
		b_hz.setup_sides(
			[{"dex": 9240, "level": 50, "moves": [9004]}, {"dex": 9240, "level": 50, "moves": [9004]}],
			[{"dex": 9240, "level": 50, "moves": [9004, hz_mid]}]
		)
		var a_hz_pick: Dictionary = AI.call("choose_action", b_hz, 1, "TACTICAL")
		if int(a_hz_pick.get("move_id", 0)) != hz_mid or int(a_hz_pick.get("score", -1)) != 1450:
			return "R6 hazard #%d with bench pick failed: %s (exp 1450)" % [hz_mid, str(a_hz_pick)]
		# Single-mon foe (0 bench left) -> MUST score 0!
		var b_no_bench := _make_battle()
		b_no_bench.setup_sides(
			[{"dex": 9240, "level": 50, "moves": [9004]}],
			[{"dex": 9240, "level": 50, "moves": [9004, hz_mid]}]
		)
		var a_hz_0: Dictionary = AI.call("choose_action", b_no_bench, 1, "TACTICAL")
		if int(a_hz_0.get("move_id", 0)) != 9004 or _find_score(a_hz_0, hz_mid) != 0:
			return "R6 hazard #%d with 0 foe bench don't-pick failed: act=%s sc=%d" % [hz_mid, str(a_hz_0), _find_score(a_hz_0, hz_mid)]
		# 2-mon foe with bench fainted (0 living bench) -> MUST also score 0!
		var b_fainted_bench := _make_battle()
		b_fainted_bench.setup_sides(
			[{"dex": 9240, "level": 50, "moves": [9004]}, {"dex": 9240, "level": 50, "from_saved": true, "start_hp": 0, "fainted": true, "moves": [9004]}],
			[{"dex": 9240, "level": 50, "moves": [9004, hz_mid]}]
		)
		var a_hz_fb: Dictionary = AI.call("choose_action", b_fainted_bench, 1, "TACTICAL")
		if int(a_hz_fb.get("move_id", 0)) != 9004 or _find_score(a_hz_fb, hz_mid) != 0:
			return "R6 hazard #%d with fainted foe bench failed: act=%s sc=%d" % [hz_mid, str(a_hz_fb), _find_score(a_hz_fb, hz_mid)]

	# Already-active hazard (cond_446) -> 0.
	var b_sr_up := _make_battle()
	b_sr_up.setup_sides(
		[{"dex": 9240, "level": 50, "moves": [9004]}, {"dex": 9240, "level": 50, "moves": [9004]}],
		[{"dex": 9240, "level": 50, "moves": [9004, 446]}]
	)
	b_sr_up.sides[0].add_side_condition("cond_446", b_sr_up.sides[1].active_battler())
	var a_sr_up: Dictionary = AI.call("choose_action", b_sr_up, 1, "TACTICAL")
	if int(a_sr_up.get("move_id", 0)) != 9004 or _find_score(a_sr_up, 446) != 0:
		return "R6 already-active cond_446 don't-pick failed: %s" % str(a_sr_up)
	return ""


func _case_rule7_protect() -> String:
	var AI := _load_ai()
	if AI == null: return "missing res://battle/ai.gd"
	_sp_ovr = {
		9250: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
		9251: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
	}
	# Pick (foe burned / poisoned / cond_73 -> 1500 > #9004 651)
	for st_id in [StatsRef.STATUS_BRN, StatsRef.STATUS_PSN, StatsRef.STATUS_TOX]:
		var b_dot := _make_battle()
		b_dot.setup_sides([{"dex": 9250, "level": 50, "status": st_id, "moves": [9004]}], [{"dex": 9251, "level": 50, "moves": [9004, 182]}])
		var a_dot: Dictionary = AI.call("choose_action", b_dot, 1, "TACTICAL")
		if int(a_dot.get("move_id", 0)) != 182 or int(a_dot.get("score", -1)) != 1500:
			return "R7 protect vs foe status %d failed: %s (exp #182=1500)" % [st_id, str(a_dot)]

	var b_seed := _make_battle()
	b_seed.setup_sides([{"dex": 9250, "level": 50, "moves": [9004]}], [{"dex": 9251, "level": 50, "moves": [9004, 182]}])
	b_seed.sides[0].active_battler().call("add_volatile", "cond_73", b_seed.sides[1].active_battler())
	var a_seed: Dictionary = AI.call("choose_action", b_seed, 1, "TACTICAL")
	if int(a_seed.get("move_id", 0)) != 182 or int(a_seed.get("score", -1)) != 1500:
		return "R7 protect vs cond_73 failed: %s" % str(a_seed)

	# Pick (AI damaged 120/155 + item 211 -> 1450; + terrain:2 grounded -> 1450; synergy w/ foe burn -> 1600)
	var b_it := _make_battle()
	b_it.setup_sides([{"dex": 9250, "level": 50, "moves": [9004]}], [{"dex": 9251, "level": 50, "start_hp": 120, "item_id": 211, "moves": [9004, 182]}])
	var a_it: Dictionary = AI.call("choose_action", b_it, 1, "TACTICAL")
	if int(a_it.get("move_id", 0)) != 182 or int(a_it.get("score", -1)) != 1450:
		return "R7 protect w/ item 211 failed: %s (exp 1450)" % str(a_it)
	b_it.sides[0].active_battler().call("set_status", StatsRef.STATUS_BRN)
	var a_syn: Dictionary = AI.call("choose_action", b_it, 1, "TACTICAL")
	if int(a_syn.get("move_id", 0)) != 182 or int(a_syn.get("score", -1)) != 1600:
		return "R7 protect synergy failed: %s (exp 1600)" % str(a_syn)

	var b_gt := _make_battle()
	b_gt.setup_sides([{"dex": 9250, "level": 50, "moves": [9004]}], [{"dex": 9251, "level": 50, "start_hp": 120, "moves": [9004, 182]}])
	b_gt.field.set_terrain(2)
	var a_gt: Dictionary = AI.call("choose_action", b_gt, 1, "TACTICAL")
	if int(a_gt.get("move_id", 0)) != 182 or int(a_gt.get("score", -1)) != 1450:
		return "R7 protect w/ terrain:2 failed: %s (exp 1450)" % str(a_gt)

	# Pick (Turn 1 scout vs weak 4HKO #9004 = 651 -> 700 > 651); Turn 3 without DoT/heal -> 0
	var b_sc := _make_battle()
	b_sc.setup_sides([{"dex": 9250, "level": 50, "moves": [9004]}], [{"dex": 9251, "level": 50, "moves": [9004, 182]}])
	var a_sc1: Dictionary = AI.call("choose_action", b_sc, 1, "TACTICAL")
	if int(a_sc1.get("move_id", 0)) != 182 or int(a_sc1.get("score", -1)) != 700:
		return "R7 turn-1 scout failed: %s (exp 700)" % str(a_sc1)
	b_sc.set("turn", 3)
	var a_sc3: Dictionary = AI.call("choose_action", b_sc, 1, "TACTICAL")
	if int(a_sc3.get("move_id", 0)) != 9004 or _find_score(a_sc3, 182) != 0:
		return "R7 turn-3 no-synergy protect don't-pick failed: %s" % str(a_sc3)

	# Don't-Pick: NEVER pick #182 twice in a row (Falsifier 1!) — live turn execution!
	var b_consec := _make_battle()
	b_consec.setup_sides(
		[{"dex": 9250, "level": 50, "status": StatsRef.STATUS_BRN, "moves": [9004]}],
		[{"dex": 9251, "level": 50, "start_hp": 120, "item_id": 211, "moves": [9004, 182]}]
	)
	var a_t1: Dictionary = AI.call("choose_action", b_consec, 1, "TACTICAL")
	if int(a_t1.get("move_id", 0)) != 182:
		return "R7 consecutive setup turn-1 did not pick #182: %s" % str(a_t1)
	b_consec.make_choices("move 1", "move 2")
	var a_t2: Dictionary = AI.call("choose_action", b_consec, 1, "TACTICAL")
	if str(a_t2.get("choice", "")) != "move 1" or int(a_t2.get("move_id", 0)) != 9004 or _find_score(a_t2, 182) != 0:
		return "R7 consecutive protect don't-pick failed after turn-1 #182: act=%s sc182=%d" % [str(a_t2), _find_score(a_t2, 182)]
	return ""


func _case_rule8_switching() -> String:
	var AI := _load_ai()
	if AI == null: return "missing res://battle/ai.gd"
	_sp_ovr = {
		9260: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["grass"]},
		9261: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["water"]},
		9262: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["fire"]},
		9263: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["steel"]},
		9264: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["water"]},
		9265: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["water", "ground"]},
	}
	# Hand-worked §5.2c vector: Player Grass (#9001 102 vs Water ttk=2, 25 vs Fire/Steel ttk=7).
	# AI active Water (#9002 25 vs Grass, type_mod=-1, ttk=7, score=374), bench 1 Fire (#9003 102, ttk=2), bench 2 Steel (#33 17, ttk=10).
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9260, "level": 50, "moves": [9001]}],
		[
			{"dex": 9261, "level": 50, "moves": [9002]},
			{"dex": 9262, "level": 50, "moves": [9003]},
			{"dex": 9263, "level": 50, "moves": [33]},
		]
	)
	# TACTICAL picks Fire (bench slot 1 -> "switch 2", score = 2200 + 100*4 + 200 = 2800)
	var a_tac: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if str(a_tac.get("choice", "")) != "switch 2" or int(a_tac.get("score", -1)) != 2800:
		return "R8 TACTICAL switch pick mismatch: %s (exp switch 2 score=2800)" % str(a_tac)

	# Verify best-matchup selection even when Fire is in bench slot 2 (Steel in slot 1 -> must pick "switch 3")
	var b_ord := _make_battle()
	b_ord.setup_sides(
		[{"dex": 9260, "level": 50, "moves": [9001]}],
		[
			{"dex": 9261, "level": 50, "moves": [9002]},
			{"dex": 9263, "level": 50, "moves": [33]},
			{"dex": 9262, "level": 50, "moves": [9003]},
		]
	)
	var a_ord: Dictionary = AI.call("choose_action", b_ord, 1, "TACTICAL")
	if str(a_ord.get("choice", "")) != "switch 3" or int(a_ord.get("score", -1)) != 2800:
		return "R8 TACTICAL best-bench ordering failed: %s (exp switch 3)" % str(a_ord)

	# BOSS_LEGENDARY MUST NOT voluntary switch!
	var a_boss: Dictionary = AI.call("choose_action", b, 1, "BOSS_LEGENDARY")
	if str(a_boss.get("choice", "")) != "move 1" or int(a_boss.get("move_id", 0)) != 9002:
		return "R8 BOSS_LEGENDARY unexpectedly switched: %s (exp move 1)" % str(a_boss)

	# Trapped active MUST NOT voluntary switch!
	b.sides[1].active_battler().set("trapped", true)
	var a_trap: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if str(a_trap.get("choice", "")) != "move 1":
		return "R8 trapped AI switched: %s" % str(a_trap)
	b.sides[1].active_battler().set("trapped", false)

	# Bench candidate OHKO'd (4x Grass vs Water/Ground = 204 >= 155, cand_player_ttk=1 < 2) -> MUST NOT switch!
	var b_ohko := _make_battle()
	b_ohko.setup_sides(
		[{"dex": 9260, "level": 50, "moves": [9001]}],
		[
			{"dex": 9261, "level": 50, "moves": [9002]},
			{"dex": 9265, "level": 50, "moves": [9004]},
		]
	)
	var a_ohko: Dictionary = AI.call("choose_action", b_ohko, 1, "TACTICAL")
	if str(a_ohko.get("choice", "")) != "move 1":
		return "R8 OHKO'd bench candidate should not be switched into: %s" % str(a_ohko)

	# Don't-Pick: Turn after switching in (Falsifier 2!) — live switch-in then stay-in re-enable!
	# Turn 1: AI switches slot 0 Water -> slot 1 bulky Water (9264, 200 HP -> survives 102 hit to 98 HP,
	# now player threatens 1HKO on Turn 2, active_turns=1, turn=2). Must NOT switch on Turn 2!
	var b_cd := _make_battle()
	b_cd.setup_sides(
		[{"dex": 9260, "level": 50, "moves": [9001, 150]}],
		[
			{"dex": 9261, "level": 50, "moves": [9002]},
			{"dex": 9264, "level": 50, "moves": [9002]},
			{"dex": 9262, "level": 50, "moves": [9003]},
		]
	)
	b_cd.make_choices("move 1", "switch 2")
	var ai_t2: Object = b_cd.sides[1].active_battler()
	if int(b_cd.get("turn")) != 2 or int(ai_t2.get("active_turns")) != 1:
		return "R8 cooldown test setup unexpected turn=%d active_turns=%d" % [int(b_cd.get("turn")), int(ai_t2.get("active_turns"))]
	var a_cd: Dictionary = AI.call("choose_action", b_cd, 1, "TACTICAL")
	if str(a_cd.get("choice", "")) != "move 1":
		return "R8 switch cooldown violated on turn after switching in: %s (exp move 1)" % str(a_cd)
	# Stay in for Turn 2 (player uses #150 so AI survives to Turn 3 with active_turns=2), then Turn 3 MUST re-enable switch!
	var snap_t2: Dictionary = b_cd.make_choices("move 2", "move 1")
	if not bool(snap_t2.get("ok", true)):
		return "R8 turn-2 stay-in choice refused: %s" % str(snap_t2)
	var a_t3: Dictionary = AI.call("choose_action", b_cd, 1, "TACTICAL")
	if int(b_cd.get("turn")) != 3 or int(b_cd.sides[1].active_battler().get("active_turns")) != 2:
		return "R8 cooldown re-enable setup unexpected turn=%d active_turns=%d" % [int(b_cd.get("turn")), int(b_cd.sides[1].active_battler().get("active_turns"))]
	if str(a_t3.get("choice", "")) != "switch 3":
		return "R8 switch did not re-enable on turn 3 (active_turns=2): %s (exp switch 3)" % str(a_t3)

	# Forced switch (request_state == "switch"): TACTICAL picks Fire (slot 2 -> "switch 3"), BOSS_LEGENDARY picks lowest slot ("switch 2").
	b_ord.sides[1].set("request_state", "switch")
	var a_fsw_tac: Dictionary = AI.call("choose_action", b_ord, 1, "TACTICAL")
	var a_fsw_boss: Dictionary = AI.call("choose_action", b_ord, 1, "BOSS_LEGENDARY")
	if str(a_fsw_tac.get("choice", "")) != "switch 3":
		return "R8 TACTICAL forced switch did not pick best matchup: %s (exp switch 3)" % str(a_fsw_tac)
	if str(a_fsw_boss.get("choice", "")) != "switch 2":
		return "R8 BOSS_LEGENDARY forced switch did not pick lowest slot: %s (exp switch 2)" % str(a_fsw_boss)
	return ""


func _case_rule9_determinism_ties_mutation_wild_static() -> String:
	var AI := _load_ai()
	if AI == null: return "missing res://battle/ai.gd"
	# Static guard: BattleDamage.get_damage used, ZERO duplicate damage formula in ai.gd.
	var src: String = FileAccess.get_file_as_string("res://battle/ai.gd")
	if src.find("get_damage") == -1 or (src.find("damage.gd") == -1 and src.find("BattleDamage") == -1):
		return "R9 static check: ai.gd does not call BattleDamage.get_damage"
	if src.find("/ 50") != -1 or src.find("poke_round(") != -1 or src.find("* 2 / 5") != -1:
		return "R9 static check: duplicate damage formula token found in ai.gd"
	if not AI.has_method("evaluate_options"):
		return "R9 API check: BattleAI missing evaluate_options"

	# Determinism & zero live mutation / zero battle.rng draws across both tiers & varied passed RNG seeds.
	_sp_ovr = {
		9270: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
		9271: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["grass"]},
		9272: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["water"]},
		9273: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["fire"]},
	}
	var r := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0})
	r.record_draws = true
	var b := _make_battle(r)
	b.setup_sides(
		[{"dex": 9270, "level": 50, "moves": [9004, 9002]}, {"dex": 9270, "level": 50, "moves": [33]}],
		[
			{"dex": 9270, "level": 50, "start_hp": 140, "item_id": 211, "moves": [9004, 9006, 14, 105]},
			{"dex": 9273, "level": 50, "moves": [9003]},
		]
	)
	var snap_before: String = JSON.stringify(b.snapshot())
	var draws_before: int = r.draw_log.size()
	var first_tac: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	var first_boss: Dictionary = AI.call("choose_action", b, 1, "BOSS_LEGENDARY")
	for seed_v in range(1, 21):
		var ext_rng := RandomNumberGenerator.new()
		ext_rng.seed = 9000 + seed_v
		var rep_tac: Dictionary = AI.call("choose_action", b, 1, "TACTICAL", ext_rng)
		var rep_boss: Dictionary = AI.call("choose_action", b, 1, "BOSS_LEGENDARY", ext_rng)
		if str(rep_tac.get("choice", "")) != str(first_tac.get("choice", "")) or int(rep_tac.get("score", -1)) != int(first_tac.get("score", -1)):
			return "R9 TACTICAL non-deterministic on seed %d" % seed_v
		if str(rep_boss.get("choice", "")) != str(first_boss.get("choice", "")) or int(rep_boss.get("score", -1)) != int(first_boss.get("score", -1)):
			return "R9 BOSS_LEGENDARY non-deterministic on seed %d" % seed_v
	if JSON.stringify(b.snapshot()) != snap_before or r.draw_log.size() != draws_before or not r.unforced_draws.is_empty():
		return "R9 AI mutated live battle state or drew from battle.rng"

	# Tie-break 1: identical damaging moves in slots 0 and 1 MUST always pick slot 0 ("move 1") even with RNG passed!
	var b_mtie := _make_battle()
	b_mtie.setup_sides([{"dex": 9270, "level": 50, "moves": [9004]}], [{"dex": 9270, "level": 50, "moves": [9004, 9006]}])
	for seed_v in range(1, 21):
		var ext_rng := RandomNumberGenerator.new()
		ext_rng.seed = 4000 + seed_v
		var a_mt: Dictionary = AI.call("choose_action", b_mtie, 1, "TACTICAL", ext_rng)
		if str(a_mt.get("choice", "")) != "move 1" or int(a_mt.get("slot", -1)) != 0:
			return "R9 move tie did not pick slot 0 on seed %d: %s" % [seed_v, str(a_mt)]

	# Tie-break 2: identical Fire bench candidates in slots 1 and 2 MUST always pick slot 1 ("switch 2")!
	var b_btie := _make_battle()
	b_btie.setup_sides(
		[{"dex": 9271, "level": 50, "moves": [9001]}],
		[
			{"dex": 9272, "level": 50, "moves": [9002]},
			{"dex": 9273, "level": 50, "moves": [9003]},
			{"dex": 9273, "level": 50, "moves": [9003]},
		]
	)
	for seed_v in range(1, 21):
		var ext_rng := RandomNumberGenerator.new()
		ext_rng.seed = 5000 + seed_v
		var a_bt: Dictionary = AI.call("choose_action", b_btie, 1, "TACTICAL", ext_rng)
		if str(a_bt.get("choice", "")) != "switch 2" or int(a_bt.get("slot", -1)) != 1:
			return "R9 bench tie did not pick slot 1 on seed %d: %s" % [seed_v, str(a_bt)]

	# WILD tier remains uniform random over legal slots.
	var b_w := _make_battle()
	b_w.setup_sides([{"dex": 9270, "level": 50, "moves": [33]}], [{"dex": 9270, "level": 50, "moves": [33, 9004, 150, 105]}])
	var mvs: Array = b_w.sides[1].active_battler().get("moves")
	(mvs[0] as Dictionary)["pp"] = 0
	(mvs[1] as Dictionary)["disabled"] = true
	var wrng := RandomNumberGenerator.new()
	wrng.seed = 12201
	var seen := {"move 3": 0, "move 4": 0}
	for _i in range(60):
		var wch: String = str((AI.call("choose_action", b_w, 1, "WILD", wrng) as Dictionary).get("choice", ""))
		if not seen.has(wch):
			return "R9 WILD picked illegal choice: %s" % wch
		seen[wch] = int(seen[wch]) + 1
	if int(seen["move 3"]) == 0 or int(seen["move 4"]) == 0:
		return "R9 WILD not uniform across legal slots: %s" % str(seen)
	return ""


func _case_integrated_priority_and_override() -> String:
	var AI := _load_ai()
	if AI == null: return "missing res://battle/ai.gd"
	if not AI.has_method("evaluate_options"):
		return "missing BattleAI.evaluate_options"
	_sp_ovr = {
		9280: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 100, "types": ["normal"]},
		9281: {"hp": 125, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"]},
	}
	# Single battler knowing [9004, 105, 14, 182] vs 200 HP Normal (#9004 = 51):
	# 1) Sure KO (foe at 45 HP) beats Heal (low HP 70/200) and Protect (foe burned)!
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9281, "level": 50, "start_hp": 45, "status": StatsRef.STATUS_BRN, "moves": [9004]}],
		[{"dex": 9280, "level": 50, "start_hp": 70, "moves": [9004, 105, 14, 182]}]
	)
	var a1: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if int(a1.get("move_id", 0)) != 9004 or int(a1.get("score", -1)) != 10200:
		return "Integrated Sure KO failed to beat heal+protect: %s" % str(a1)

	# 2) No Sure KO (foe 150 HP), low HP (70/200), foe burned -> Heal (1800) beats Protect (1500) and attack (868)!
	b.sides[0].active_battler().set("hp", 150)
	var a2: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if int(a2.get("move_id", 0)) != 105 or int(a2.get("score", -1)) != 1800:
		return "Integrated Heal failed to beat Protect+attack: %s" % str(a2)

	# 3) Healthy HP (200/200), foe unstatused (150 HP) -> Setup #14 (1500) beats attack (868) and Turn-1 scout (700)!
	b.sides[1].active_battler().set("hp", 200)
	b.sides[0].active_battler().call("clear_status")
	var a3: Dictionary = AI.call("choose_action", b, 1, "TACTICAL")
	if int(a3.get("move_id", 0)) != 14 or int(a3.get("score", -1)) != 1500:
		return "Integrated Setup failed to beat attack+scout: %s" % str(a3)

	# 4) weights_override via evaluate_options changes score cleanly without touching disk/JSON.
	var eval_ovr: Dictionary = AI.call("evaluate_options", b, 1, "TACTICAL", {"setup_base_score": 100, "setup_ttk_cut_bonus": 0})
	var best_ovr: Dictionary = eval_ovr.get("best", {}) if eval_ovr.get("best", null) is Dictionary else {}
	if int(best_ovr.get("move_id", 0)) != 9004:
		return "evaluate_options weights_override did not take effect: %s" % str(eval_ovr)
	return ""


func run_test() -> bool:
	var all_ok := true
	for row in [
		["weights_config_contract", Callable(self, "_case_weights_config_contract")],
		["rule1_2_ttk_and_sure_ko", Callable(self, "_case_rule1_2_ttk_and_sure_ko")],
		["rule3_healing", Callable(self, "_case_rule3_healing")],
		["rule4_status", Callable(self, "_case_rule4_status")],
		["rule5_setup", Callable(self, "_case_rule5_setup")],
		["rule6_screens_weather_terrain_hazards", Callable(self, "_case_rule6_screens_weather_terrain_hazards")],
		["rule7_protect", Callable(self, "_case_rule7_protect")],
		["rule8_switching", Callable(self, "_case_rule8_switching")],
		["rule9_determinism_ties_mutation_wild_static", Callable(self, "_case_rule9_determinism_ties_mutation_wild_static")],
		["integrated_priority_and_override", Callable(self, "_case_integrated_priority_and_override")],
	]:
		var err: String = str((row[1] as Callable).call())
		if err != "":
			push_error("battle_ai_scoring_test [%s]: %s" % [str(row[0]), err])
			all_ok = false
	return all_ok
