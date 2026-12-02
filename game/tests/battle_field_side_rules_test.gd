extends Node

# Comprehensive CI-safe tests for Item 122a (Slice 13b Part A: Nine Place Field Effect Side Rules, Decision 94).
# Uses synthetic species/moves only (zero PokéAPI cache dependency; zero species/move/ability/item names).
# Tests every hand-worked vector from Build notes (Item 122a) with BOTH field_effects_enabled=true and false.

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const BattleDamageRef := preload("res://battle/damage.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const EXPECTED_ZONE_RULES: Dictionary = {
	"cemetery": ["non_ghost_heal_0_75x"],
	"ruins": ["recoil_plus_25pct"],
	"hospital": ["status_dot_plus_25pct", "status_cure_plus_10pct_hp"],
	"institutional": ["screens_plus_2_turns"],
	"retail": ["multihit_2_5_min_3"],
	"downtown": [],
	"parkland": ["drain_60pct"],
	"wilds": [],
	"waterfront": ["burn_dot_1_32"],
	"industrial": ["secondary_status_plus_10pct"],
	"residential": [],
}

var _sp_ovr: Dictionary = {}

func _synth_sp(dex: int) -> Dictionary:
	var c: Dictionary = _sp_ovr.get(dex, {})
	var b := {
		"hp": int(c.get("hp", 125)),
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
		24: return {"id": 24, "effect_type": "Move", "type": "fighting", "damage_class": "physical", "power": 30, "accuracy": 100, "pp": 30, "priority": 0, "target": "normal", "multihit": 2, "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		36: return {"id": 36, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 90, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "recoil": [1, 4], "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		38: return {"id": 38, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 120, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "recoil": [33, 100], "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		41: return {"id": 41, "effect_type": "Move", "type": "bug", "damage_class": "physical", "power": 25, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "multihit": 2, "secondaries": [{"chance": 20, "status": StatsRef.STATUS_PSN}], "flags": ["protect"], "meta": {"crit_rate": 0}}
		53: return {"id": 53, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "secondaries": [{"chance": 10, "status": StatsRef.STATUS_BRN}], "flags": ["protect"], "meta": {"crit_rate": 0}}
		55: return {"id": 55, "effect_type": "Move", "type": "water", "damage_class": "special", "power": 40, "accuracy": 100, "pp": 25, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		85: return {"id": 85, "effect_type": "Move", "type": "electric", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "secondaries": [{"chance": 10, "status": StatsRef.STATUS_PAR}], "flags": ["protect"], "meta": {"crit_rate": 0}}
		105: return {"id": 105, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "heal": [1, 2], "flags": ["heal", "snatch"], "meta": {"crit_rate": 0}}
		113: return {"id": 113, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 30, "priority": 0, "target": "allySide", "side_condition": "cond_113", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		115: return {"id": 115, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "allySide", "side_condition": "cond_115", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		136: return {"id": 136, "effect_type": "Move", "type": "fighting", "damage_class": "physical", "power": 130, "accuracy": 90, "pp": 10, "priority": 0, "target": "normal", "flags": ["contact", "gravity", "protect"], "meta": {"crit_rate": 0}}
		150: return {"id": 150, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}
		161: return {"id": 161, "effect_type": "Move", "type": "normal", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "secondaries": [{"chance": 20}], "flags": ["protect"], "meta": {"crit_rate": 0}}
		163: return {"id": 163, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 70, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "crit_ratio": 2, "flags": ["contact", "protect"], "meta": {"crit_rate": 1}}
		164: return {"id": 164, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "volatile_status": "cond_164", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		165: return {"id": 165, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 50, "accuracy": 0, "pp": 1, "priority": 0, "target": "randomNormal", "struggle_recoil": true, "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		188: return {"id": 188, "effect_type": "Move", "type": "poison", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "secondaries": [{"chance": 30, "status": StatsRef.STATUS_PSN}], "flags": ["protect"], "meta": {"crit_rate": 0}}
		202: return {"id": 202, "effect_type": "Move", "type": "grass", "damage_class": "special", "power": 75, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "drain": [1, 2], "flags": ["heal", "protect"], "meta": {"crit_rate": 0}}
		215: return {"id": 215, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "allyTeam", "flags": ["bypasssub", "snatch", "sound"], "meta": {"crit_rate": 0}}
		220: return {"id": 220, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		247: return {"id": 247, "effect_type": "Move", "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "secondaries": [{"chance": 20, "boosts": {"spd": -1}}], "flags": ["protect"], "meta": {"crit_rate": 0}}
		273: return {"id": 273, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "slot_condition": "cond_273", "flags": ["heal", "snatch"], "meta": {"crit_rate": 0}}
		287: return {"id": 287, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "self", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		305: return {"id": 305, "effect_type": "Move", "type": "poison", "damage_class": "physical", "power": 50, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "secondaries": [{"chance": 50, "status": StatsRef.STATUS_TOX}], "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		312: return {"id": 312, "effect_type": "Move", "type": "grass", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "allyTeam", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		331: return {"id": 331, "effect_type": "Move", "type": "grass", "damage_class": "physical", "power": 25, "accuracy": 100, "pp": 30, "priority": 0, "target": "normal", "multihit": [2, 5], "flags": ["protect"], "meta": {"crit_rate": 0}}
		361: return {"id": 361, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "selfdestruct": "ifHit", "slot_condition": "cond_361", "flags": ["heal", "snatch"], "meta": {"crit_rate": 0}}
		374: return {"id": 374, "effect_type": "Move", "type": "dark", "damage_class": "physical", "power": 1, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		421: return {"id": 421, "effect_type": "Move", "type": "ghost", "damage_class": "physical", "power": 70, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "crit_ratio": 2, "flags": ["contact", "protect"], "meta": {"crit_rate": 1}}
		444: return {"id": 444, "effect_type": "Move", "type": "rock", "damage_class": "physical", "power": 100, "accuracy": 80, "pp": 5, "priority": 0, "target": "normal", "crit_ratio": 2, "flags": ["protect"], "meta": {"crit_rate": 1}}
		457: return {"id": 457, "effect_type": "Move", "type": "rock", "damage_class": "physical", "power": 150, "accuracy": 80, "pp": 5, "priority": 0, "target": "normal", "recoil": [1, 2], "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		487: return {"id": 487, "effect_type": "Move", "type": "water", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		567: return {"id": 567, "effect_type": "Move", "type": "ghost", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		577: return {"id": 577, "effect_type": "Move", "type": "fairy", "damage_class": "special", "power": 50, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "drain": [3, 4], "flags": ["contact", "heal", "protect"], "meta": {"crit_rate": 0}}
		613: return {"id": 613, "effect_type": "Move", "type": "flying", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "drain": [3, 4], "flags": ["heal", "protect"], "meta": {"crit_rate": 0}}
		694: return {"id": 694, "effect_type": "Move", "type": "ice", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "allySide", "side_condition": "cond_694", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		720: return {"id": 720, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 150, "accuracy": 100, "pp": 5, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		796: return {"id": 796, "effect_type": "Move", "type": "steel", "damage_class": "special", "power": 140, "accuracy": 95, "pp": 5, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		835: return {"id": 835, "effect_type": "Move", "type": "steel", "damage_class": "physical", "power": 120, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9004: return {"id": 9004, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		9010: return {"id": 9010, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 100, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "recoil": [1, 3], "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}

func _make_battle(pol: Dictionary = {}, zone_id: String = "", enabled: bool = false, dist: bool = false) -> RefCounted:
	var base_pol := {
		"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0,
		"sleep_turns": 2, "paralysis": "never", "thaw": "never", "confusion_turns": 3,
		"confusion_self_hit": "never", "secondary": 99, "multihit": 2,
	}
	for k in pol.keys():
		base_pol[k] = pol[k]
	var r: RefCounted = BattleRandomRef.create_policy(base_pol)
	var b: RefCounted = BattleStateRef.new(r, AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	b.set("place_field_id", zone_id)
	b.set("in_distortion_field", dist)
	b.set("field_effects_enabled", enabled)
	return b

func _case_config_and_gating() -> String:
	var fe_scr: GDScript = load("res://battle/field_effects.gd") as GDScript
	if fe_scr == null or not fe_scr.has_method("get_side_rules") or not fe_scr.has_method("has_side_rule"):
		return "FieldEffects missing get_side_rules / has_side_rule"
	for z in EXPECTED_ZONE_RULES.keys():
		var want: Array = EXPECTED_ZONE_RULES[z]
		var got: Array = fe_scr.call("get_side_rules", str(z), false)
		if got.size() != want.size():
			return "zone %s side_rules mismatch got=%s exp=%s" % [str(z), str(got), str(want)]
		for rid in want:
			if not bool(fe_scr.call("has_side_rule", str(z), false, str(rid))):
				return "zone %s missing rule %s" % [str(z), str(rid)]
			if not bool(fe_scr.call("has_side_rule", str(z), true, str(rid))):
				return "zone %s+distortion missing rule %s" % [str(z), str(rid)]
		if bool(fe_scr.call("has_side_rule", str(z), false, "high_crit_plus_1_stage")):
			return "zone %s without distortion leaked high_crit_plus_1_stage" % str(z)
		if not bool(fe_scr.call("has_side_rule", str(z), true, "high_crit_plus_1_stage")):
			return "zone %s with distortion missing high_crit_plus_1_stage" % str(z)
	var b := _make_battle({}, "cemetery", false, true)
	if not b.has_method("has_place_side_rule"):
		return "BattleState missing has_place_side_rule"
	for z in EXPECTED_ZONE_RULES.keys():
		b.set("place_field_id", str(z))
		b.set("in_distortion_field", true)
		b.set("field_effects_enabled", false)
		for rid in EXPECTED_ZONE_RULES[z]:
			if bool(b.call("has_place_side_rule", str(rid))):
				return "parity-off gate leaked rule %s in zone %s" % [str(rid), str(z)]
		if bool(b.call("has_place_side_rule", "high_crit_plus_1_stage")):
			return "parity-off gate leaked high_crit_plus_1_stage"
		b.set("field_effects_enabled", true)
		for rid in EXPECTED_ZONE_RULES[z]:
			if not bool(b.call("has_place_side_rule", str(rid))):
				return "enabled gate missing rule %s in zone %s" % [str(rid), str(z)]
		if not bool(b.call("has_place_side_rule", "high_crit_plus_1_stage")):
			return "enabled distortion missing high_crit_plus_1_stage"
	return ""

func _case_rule1_cemetery_heal() -> String:
	_sp_ovr = {
		9201: {"hp": 125, "types": ["normal"]},           # max_hp=200, spe=80
		9202: {"hp": 125, "types": ["ghost"]},            # max_hp=200, spe=80
		9203: {"hp": 85, "types": ["normal"]},            # max_hp=160
		9204: {"hp": 105, "types": ["normal"]},           # max_hp=180
		9205: {"hp": 125, "spe": 40, "types": ["ghost"]}, # slower Ghost (acts after #487)
		9206: {"hp": 125, "spe": 40, "types": ["normal"]}, # slower Normal (acts after #567)
	}
	# 1A: Healing move #105 (max_hp=200, hp=50, d=100): off-field 150, cemetery non-Ghost 125, cemetery Ghost 150.
	for cfg in [
		[9201, false, 150, "off-field #105 non-Ghost"],
		[9201, true, 125, "cemetery #105 non-Ghost"],
		[9202, true, 150, "cemetery #105 Ghost"],
	]:
		var b := _make_battle({}, "cemetery", bool(cfg[1]))
		b.setup_sides([{"dex": int(cfg[0]), "level": 50, "start_hp": 50, "moves": [105]}], [{"dex": 9201, "level": 50, "moves": [150]}])
		b.make_choices("move 1", "move 1")
		var got_hp: int = int(b.sides[0].active_battler().get("hp"))
		if got_hp != int(cfg[2]):
			return "%s got hp=%d exp=%d" % [str(cfg[3]), got_hp, int(cfg[2])]
	# 1B: Dynamic types in cemetery: Ghost hit by #487 -> 0.75x (125); non-Ghost hit by #567 -> 1.0x (150).
	var b_soak := _make_battle({}, "cemetery", true)
	b_soak.setup_sides([{"dex": 9205, "level": 50, "start_hp": 50, "moves": [105]}], [{"dex": 9201, "level": 50, "moves": [487]}])
	b_soak.make_choices("move 1", "move 1")
	if bool(b_soak.sides[0].active_battler().call("has_type", "ghost")) or int(b_soak.sides[0].active_battler().get("hp")) != 125:
		return "cemetery Ghost turned non-Ghost (#487) got types=%s hp=%d exp=125" % [str(b_soak.sides[0].active_battler().call("get_types")), int(b_soak.sides[0].active_battler().get("hp"))]
	var b_tot := _make_battle({}, "cemetery", true)
	b_tot.setup_sides([{"dex": 9206, "level": 50, "start_hp": 50, "moves": [105]}], [{"dex": 9202, "level": 50, "moves": [567]}])
	b_tot.make_choices("move 1", "move 1")
	if not bool(b_tot.sides[0].active_battler().call("has_type", "ghost")) or int(b_tot.sides[0].active_battler().get("hp")) != 150:
		return "cemetery non-Ghost turned Ghost (#567) got types=%s hp=%d exp=150" % [str(b_tot.sides[0].active_battler().call("get_types")), int(b_tot.sides[0].active_battler().get("hp"))]
	# 1C: Min-1 clamp (d=1 -> +1) & Drain #202 (dealt=100 -> off 50, cemetery 37).
	for en in [false, true]:
		var bd := _make_battle({}, "cemetery", en)
		bd.setup_sides([{"dex": 9201, "level": 50, "start_hp": 50, "moves": [202]}], [{"dex": 9201, "level": 50, "moves": [150]}])
		var p0: Object = bd.sides[0].active_battler(); var p1: Object = bd.sides[1].active_battler()
		bd.call("spread_damage", [100], [p1], p0, _synth_mv(202))
		var exp_d: int = 87 if en else 100
		if int(p0.get("hp")) != exp_d:
			return "cemetery drain enabled=%s got hp=%d exp=%d" % [str(en), int(p0.get("hp")), exp_d]
		if en:
			p0.set("hp", 50)
			bd.call("heal", 1, p0, p0)
			if int(p0.get("hp")) != 51:
				return "cemetery min-1 heal clamp failed: got hp=%d exp=51" % int(p0.get("hp"))
	# 1D: Item 211 (residual 1/16 on 160 -> off 10, cem 7), Terrain:2 (off 10, cem 7), Berry 135 (off 40, cem 30), Ability #11 (off 40, cem 30), Slot cond_273 (off 80, cem 60).
	for en in [false, true]:
		var bl := _make_battle({}, "cemetery", en)
		bl.setup_sides([{"dex": 9203, "level": 50, "start_hp": 50, "item_id": 211, "moves": [150]}], [{"dex": 9203, "level": 50, "moves": [150]}])
		bl.make_choices("move 1", "move 1")
		if int(bl.sides[0].active_battler().get("hp")) != (57 if en else 60):
			return "cemetery item 211 enabled=%s got hp=%d exp=%d" % [str(en), int(bl.sides[0].active_battler().get("hp")), 57 if en else 60]
		var bgt := _make_battle({}, "cemetery", en)
		bgt.setup_sides([{"dex": 9203, "level": 50, "start_hp": 50, "moves": [150]}], [{"dex": 9203, "level": 50, "moves": [150]}])
		bgt.field.set_terrain(2)
		bgt.make_choices("move 1", "move 1")
		if int(bgt.sides[0].active_battler().get("hp")) != (57 if en else 60):
			return "cemetery terrain:2 enabled=%s got hp=%d exp=%d" % [str(en), int(bgt.sides[0].active_battler().get("hp")), 57 if en else 60]
		var bbr := _make_battle({}, "cemetery", en)
		bbr.setup_sides([{"dex": 9203, "level": 50, "start_hp": 70, "item_id": 135, "moves": [150]}], [{"dex": 9203, "level": 50, "moves": [150]}])
		bbr.make_choices("move 1", "move 1")
		if int(bbr.sides[0].active_battler().get("hp")) != (100 if en else 110):
			return "cemetery item 135 enabled=%s got hp=%d exp=%d" % [str(en), int(bbr.sides[0].active_battler().get("hp")), 100 if en else 110]
		var bab := _make_battle({}, "cemetery", en)
		bab.setup_sides([{"dex": 9203, "level": 50, "start_hp": 80, "ability_id": 11, "moves": [150]}], [{"dex": 9203, "level": 50, "moves": [55]}])
		bab.make_choices("move 1", "move 1")
		if int(bab.sides[0].active_battler().get("hp")) != (110 if en else 120):
			return "cemetery ability #11 enabled=%s got hp=%d exp=%d" % [str(en), int(bab.sides[0].active_battler().get("hp")), 110 if en else 120]
		var bw := _make_battle({}, "cemetery", en)
		bw.setup_sides([{"dex": 9203, "level": 50, "start_hp": 40, "moves": [273, 150]}], [{"dex": 9203, "level": 50, "moves": [150]}])
		bw.make_choices("move 1", "move 1")
		bw.make_choices("move 2", "move 1")
		if int(bw.sides[0].active_battler().get("hp")) != (100 if en else 120):
			return "cemetery cond_273 enabled=%s got hp=%d exp=%d" % [str(en), int(bw.sides[0].active_battler().get("hp")), 100 if en else 120]
	# 1E: Direct BattlerState.heal callers: #144 (180/3=60 -> off 120, cem 105) and #361 (200 -> off 200, cem 170).
	for en in [false, true]:
		var brg := _make_battle({}, "cemetery", en)
		brg.setup_sides([{"dex": 9204, "level": 50, "start_hp": 60, "ability_id": 144, "moves": [150]}, {"dex": 9201, "level": 50, "moves": [150]}], [{"dex": 9201, "level": 50, "moves": [150]}])
		var switched_out: Object = brg.sides[0].active_battler()
		brg.make_choices("switch 2", "move 1")
		if int(switched_out.get("hp")) != (105 if en else 120):
			return "cemetery ability #144 enabled=%s got hp=%d exp=%d" % [str(en), int(switched_out.get("hp")), 105 if en else 120]
		var bhw := _make_battle({}, "cemetery", en)
		bhw.setup_sides([{"dex": 9201, "level": 50, "moves": [361]}, {"dex": 9201, "level": 50, "start_hp": 20, "moves": [150]}], [{"dex": 9201, "level": 50, "moves": [150]}])
		bhw.make_choices("move 1", "move 1")
		bhw.make_choices("switch 2", "pass")
		if int(bhw.sides[0].active_battler().get("hp")) != (170 if en else 200):
			return "cemetery #361 enabled=%s got hp=%d exp=%d" % [str(en), int(bhw.sides[0].active_battler().get("hp")), 170 if en else 200]
	# 1F: Exclusions in cemetery (enabled=true): bag item 17 (+20 -> 70), bag item 28 (revive -> 100), move #220 (40/160 -> both 100).
	var bex := _make_battle({}, "cemetery", true)
	bex.set("is_wild", true)
	bex.setup_sides([{"dex": 9201, "level": 50, "start_hp": 50, "moves": [220]}, {"dex": 9201, "level": 50, "moves": [150]}], [{"dex": 9201, "level": 50, "start_hp": 160, "moves": [150]}])
	var r17: Dictionary = BagActionsRef.execute_item(bex, 0, 17, 0)
	if not bool(r17.get("ok", false)) or int(bex.sides[0].pokemon[0].get("hp")) != 70:
		return "cemetery altered bag item 17: hp=%d exp=70" % int(bex.sides[0].pokemon[0].get("hp"))
	var bench1: Object = bex.sides[0].pokemon[1]
	bench1.set("hp", 0); bench1.set("fainted", true); bex.sides[0].set("pokemon_left", 1)
	var r28: Dictionary = BagActionsRef.execute_item(bex, 0, 28, 1)
	if not bool(r28.get("ok", false)) or int(bench1.get("hp")) != 100:
		return "cemetery altered bag item 28: hp=%d exp=100" % int(bench1.get("hp"))
	bex.sides[0].active_battler().set("hp", 40)
	bex.make_choices("move 1", "move 1")
	if int(bex.sides[0].active_battler().get("hp")) != 100 or int(bex.sides[1].active_battler().get("hp")) != 100:
		return "cemetery altered #220: p0=%d p1=%d exp=100/100" % [int(bex.sides[0].active_battler().get("hp")), int(bex.sides[1].active_battler().get("hp"))]
	return ""

func _case_rule2_ruins_recoil() -> String:
	_sp_ovr = {9211: {"hp": 125, "types": ["normal"]}} # max_hp=200
	# 2A: Fractional damage recoil vectors: [1,4], [33,100], [1,3], [1,2] off-field vs ruins.
	for row in [
		[[1, 4], 36, 100, 25, 31],
		[[33, 100], 38, 100, 33, 41],
		[[33, 100], 38, 40, 13, 17],
		[[1, 3], 9010, 100, 33, 42],
		[[1, 2], 457, 20, 10, 13],
		[[1, 2], 457, 100, 50, 63],
	]:
		for en in [false, true]:
			var b := _make_battle({}, "ruins", en)
			b.setup_sides([{"dex": 9211, "level": 50, "moves": [int(row[1])]}], [{"dex": 9211, "level": 50, "moves": [150]}])
			var p0: Object = b.sides[0].active_battler()
			BattleActionsRef.apply_recoil_damage(b, float(int(row[2])), _synth_mv(int(row[1])), p0)
			var took: int = int(p0.get("max_hp")) - int(p0.get("hp"))
			var exp_r: int = int(row[4]) if en else int(row[3])
			if took != exp_r:
				return "ruins recoil %s dmg=%d enabled=%s got=%d exp=%d" % [str(row[0]), int(row[2]), str(en), took, exp_r]
	# 2B: Abilities #69 & #98 still block recoil in ruins.
	for aid in [69, 98]:
		var bb := _make_battle({}, "ruins", true)
		bb.setup_sides([{"dex": 9211, "level": 50, "ability_id": aid, "moves": [457]}], [{"dex": 9211, "level": 50, "moves": [150]}])
		var p0: Object = bb.sides[0].active_battler()
		BattleActionsRef.apply_recoil_damage(bb, 100.0, _synth_mv(457), p0)
		if int(p0.get("hp")) != 200:
			return "ruins bypassed ability #%d: hp=%d exp=200" % [aid, int(p0.get("hp"))]
	# 2C: Exclusions in ruins (enabled=true): #165 (50), #835/#720/#796 (100), #136 miss crash (100).
	for ex_row in [[165, 50], [835, 100], [720, 100], [796, 100]]:
		var be := _make_battle({}, "ruins", true)
		be.setup_sides([{"dex": 9211, "level": 50, "moves": [int(ex_row[0])]}], [{"dex": 9211, "level": 50, "moves": [150]}])
		var p0: Object = be.sides[0].active_battler()
		BattleActionsRef.apply_recoil_damage(be, 100.0, _synth_mv(int(ex_row[0])), p0)
		var took: int = 200 - int(p0.get("hp"))
		if took != int(ex_row[1]):
			return "ruins altered excluded recoil #%d: got=%d exp=%d" % [int(ex_row[0]), took, int(ex_row[1])]
	var bcr := _make_battle({"accuracy_mode": "never"}, "ruins", true)
	bcr.setup_sides([{"dex": 9211, "level": 50, "moves": [136]}], [{"dex": 9211, "level": 50, "moves": [150]}])
	bcr.make_choices("move 1", "move 1")
	if 200 - int(bcr.sides[0].active_battler().get("hp")) != 100:
		return "ruins altered #136 crash damage: took=%d exp=100" % (200 - int(bcr.sides[0].active_battler().get("hp")))
	return ""

func _case_rule3_hospital_poison_and_cure() -> String:
	_sp_ovr = {
		9221: {"hp": 85, "types": ["normal"]},  # max_hp=160
		9222: {"hp": 25, "types": ["normal"]},  # max_hp=100
		9223: {"hp": 125, "types": ["normal"]}, # max_hp=200
	}
	# 3A: Poison (status:5) DoT: max_hp=160 (20 vs 25), 100 (12 vs 15), 5 (1 vs 1).
	for row in [[9221, 160, 20, 25], [9222, 100, 12, 15], [9222, 5, 1, 1]]:
		for en in [false, true]:
			var b := _make_battle({}, "hospital", en)
			b.setup_sides([{"dex": int(row[0]), "level": 50, "status": StatsRef.STATUS_PSN, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
			var p0: Object = b.sides[0].active_battler()
			if int(row[1]) != int(p0.get("max_hp")):
				p0.set("max_hp", int(row[1])); p0.set("hp", int(row[1]))
			b.make_choices("move 1", "move 1")
			var dmg: int = int(row[1]) - int(p0.get("hp"))
			var exp_d: int = int(row[3]) if en else int(row[2])
			if dmg != exp_d:
				return "hospital status:5 mhp=%d enabled=%s got=%d exp=%d" % [int(row[1]), str(en), dmg, exp_d]
	# 3B: Bad Poison (status:6, max_hp=160, unit=10) stages 1..4: off [10,20,30,40] vs hospital [12,25,37,50].
	for en in [false, true]:
		var bt := _make_battle({}, "hospital", en)
		bt.setup_sides([{"dex": 9221, "level": 50, "status": StatsRef.STATUS_TOX, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
		var p0: Object = bt.sides[0].active_battler()
		var exp_seq: Array = [12, 25, 37, 50] if en else [10, 20, 30, 40]
		for si in range(4):
			var before: int = int(p0.get("hp"))
			bt.make_choices("move 1", "move 1")
			var dealt: int = before - int(p0.get("hp"))
			if dealt != int(exp_seq[si]):
				return "hospital status:6 stage %d enabled=%s got=%d exp=%d" % [si + 1, str(en), dealt, int(exp_seq[si])]
	# Burn (status:4) unchanged in hospital (160/16 = 10).
	var bbrn := _make_battle({}, "hospital", true)
	bbrn.setup_sides([{"dex": 9221, "level": 50, "status": StatsRef.STATUS_BRN, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
	bbrn.make_choices("move 1", "move 1")
	if 160 - int(bbrn.sides[0].active_battler().get("hp")) != 10:
		return "hospital altered burn DoT: got=%d exp=10" % (160 - int(bbrn.sides[0].active_battler().get("hp")))
	# 3C: Active status cures (+10% max HP = +20 on 200; min-1 on max_hp=5 -> +1).
	for en in [false, true]:
		var exp_hp: int = 120 if en else 100
		# Move #287 self-cure
		var bm287 := _make_battle({}, "hospital", en)
		bm287.setup_sides([{"dex": 9223, "level": 50, "start_hp": 100, "status": StatsRef.STATUS_PSN, "moves": [287]}], [{"dex": 9223, "level": 50, "moves": [150]}])
		bm287.make_choices("move 1", "move 1")
		if int(bm287.sides[0].active_battler().get("hp")) != exp_hp or int(bm287.sides[0].active_battler().get("status")) != 0:
			return "hospital #287 enabled=%s hp=%d st=%d exp_hp=%d" % [str(en), int(bm287.sides[0].active_battler().get("hp")), int(bm287.sides[0].active_battler().get("status")), exp_hp]
		# Move #215 team cure (active + bench ally!)
		var bm215 := _make_battle({}, "hospital", en)
		bm215.setup_sides([
			{"dex": 9223, "level": 50, "start_hp": 100, "status": StatsRef.STATUS_PAR, "moves": [215]},
			{"dex": 9223, "level": 50, "start_hp": 100, "status": StatsRef.STATUS_PSN, "moves": [150]},
		], [{"dex": 9223, "level": 50, "moves": [150]}])
		bm215.make_choices("move 1", "move 1")
		if int(bm215.sides[0].pokemon[0].get("hp")) != exp_hp or int(bm215.sides[0].pokemon[1].get("hp")) != exp_hp:
			return "hospital #215 enabled=%s active=%d bench=%d exp=%d" % [str(en), int(bm215.sides[0].pokemon[0].get("hp")), int(bm215.sides[0].pokemon[1].get("hp")), exp_hp]
		# Berry item 134 (inflict status after start_hp=100 so item 134 eats while damaged!)
		var b134 := _make_battle({}, "hospital", en)
		b134.setup_sides([{"dex": 9223, "level": 50, "start_hp": 100, "item_id": 134, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
		b134.sides[0].active_battler().call("try_set_status", StatsRef.STATUS_PSN, b134.sides[1].active_battler())
		if int(b134.sides[0].active_battler().get("item_id")) != 0 or int(b134.sides[0].active_battler().get("hp")) != exp_hp or int(b134.sides[0].active_battler().get("status")) != 0:
			return "hospital item 134 enabled=%s item=%d hp=%d st=%d exp=%d" % [str(en), int(b134.sides[0].active_battler().get("item_id")), int(b134.sides[0].active_battler().get("hp")), int(b134.sides[0].active_battler().get("status")), exp_hp]
		# Ability #61 (residual)
		var b61 := _make_battle({"ability_61": "always"}, "hospital", en)
		b61.setup_sides([{"dex": 9223, "level": 50, "start_hp": 100, "status": StatsRef.STATUS_PAR, "ability_id": 61, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
		b61.make_choices("move 1", "move 1")
		if int(b61.sides[0].active_battler().get("hp")) != exp_hp or int(b61.sides[0].active_battler().get("status")) != 0:
			return "hospital ability #61 enabled=%s hp=%d exp=%d" % [str(en), int(b61.sides[0].active_battler().get("hp")), exp_hp]
		# Ability #30 (switch out)
		var b30 := _make_battle({}, "hospital", en)
		b30.setup_sides([
			{"dex": 9223, "level": 50, "start_hp": 100, "status": StatsRef.STATUS_PSN, "ability_id": 30, "moves": [150]},
			{"dex": 9223, "level": 50, "moves": [150]},
		], [{"dex": 9223, "level": 50, "moves": [150]}])
		var sw30: Object = b30.sides[0].active_battler()
		b30.make_choices("switch 2", "move 1")
		if int(sw30.get("hp")) != exp_hp or int(sw30.get("status")) != 0:
			return "hospital ability #30 enabled=%s hp=%d st=%d exp=%d" % [str(en), int(sw30.get("hp")), int(sw30.get("status")), exp_hp]
		# Ability #93 (rain residual)
		var b93 := _make_battle({}, "hospital", en)
		b93.setup_sides([{"dex": 9223, "level": 50, "start_hp": 100, "status": StatsRef.STATUS_PAR, "ability_id": 93, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
		b93.field.set_weather(1)
		b93.make_choices("move 1", "move 1")
		if int(b93.sides[0].active_battler().get("hp")) != exp_hp or int(b93.sides[0].active_battler().get("status")) != 0:
			return "hospital ability #93 enabled=%s hp=%d exp=%d" % [str(en), int(b93.sides[0].active_battler().get("hp")), exp_hp]
		# Bag item 18 (poison cure)
		var bbag := _make_battle({}, "hospital", en)
		bbag.setup_sides([{"dex": 9223, "level": 50, "start_hp": 100, "status": StatsRef.STATUS_PSN, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
		var bag_r: Dictionary = BagActionsRef.execute_item(bbag, 0, 18, 0)
		if not bool(bag_r.get("ok", false)) or int(bbag.sides[0].active_battler().get("hp")) != exp_hp:
			return "hospital bag item 18 enabled=%s hp=%d exp=%d" % [str(en), int(bbag.sides[0].active_battler().get("hp")), exp_hp]
	# Min-1 floor on max_hp=5, hp=1 -> 2
	var bmin := _make_battle({}, "hospital", true)
	bmin.setup_sides([{"dex": 9222, "level": 50, "status": StatsRef.STATUS_PAR, "moves": [287]}], [{"dex": 9223, "level": 50, "moves": [150]}])
	bmin.sides[0].active_battler().set("max_hp", 5); bmin.sides[0].active_battler().set("hp", 1)
	bmin.make_choices("move 1", "move 1")
	if int(bmin.sides[0].active_battler().get("hp")) != 2:
		return "hospital cure min-1 floor failed: hp=%d exp=2" % int(bmin.sides[0].active_battler().get("hp"))
	# Confusion-only cures (item 27 bag, item 133/134 berries) must NOT heal +10% in hospital.
	var bconf := _make_battle({}, "hospital", true)
	bconf.setup_sides([{"dex": 9223, "level": 50, "start_hp": 100, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
	bconf.sides[0].active_battler().call("add_volatile", "confusion")
	var r27: Dictionary = BagActionsRef.execute_item(bconf, 0, 27, 0)
	if not bool(r27.get("ok", false)) or (bconf.sides[0].active_battler().get("volatiles") as Dictionary).has("confusion") or int(bconf.sides[0].active_battler().get("hp")) != 100:
		return "hospital bag item 27 confusion-only failed/healed: ok=%s hp=%d exp=100" % [str(r27.get("ok", false)), int(bconf.sides[0].active_battler().get("hp"))]
	for berry_id in [133, 134]:
		var bcb := _make_battle({}, "hospital", true)
		bcb.setup_sides([{"dex": 9223, "level": 50, "start_hp": 100, "item_id": berry_id, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
		bcb.sides[0].active_battler().call("add_volatile", "confusion")
		bcb.make_choices("move 1", "move 1")
		if int(bcb.sides[0].active_battler().get("item_id")) != 0 or (bcb.sides[0].active_battler().get("volatiles") as Dictionary).has("confusion") or int(bcb.sides[0].active_battler().get("hp")) != 100:
			return "hospital berry %d confusion-only failed/healed: item=%d hp=%d exp=100" % [berry_id, int(bcb.sides[0].active_battler().get("item_id")), int(bcb.sides[0].active_battler().get("hp"))]
	# 3D: Passive sleep wake & passive freeze thaw MUST NOT heal +10% in hospital!
	var bslp := _make_battle({}, "hospital", true)
	bslp.setup_sides([{"dex": 9223, "level": 50, "start_hp": 100, "status": StatsRef.STATUS_SLP, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
	(bslp.sides[0].active_battler().get("status_state") as Dictionary)["time"] = 1
	bslp.make_choices("move 1", "move 1")
	if int(bslp.sides[0].active_battler().get("status")) != 0 or int(bslp.sides[0].active_battler().get("hp")) != 100:
		return "hospital passive sleep wake healed: st=%d hp=%d exp=0/100" % [int(bslp.sides[0].active_battler().get("status")), int(bslp.sides[0].active_battler().get("hp"))]
	var bfrz := _make_battle({"thaw": "always"}, "hospital", true)
	bfrz.setup_sides([{"dex": 9223, "level": 50, "start_hp": 100, "status": StatsRef.STATUS_FRZ, "moves": [150]}], [{"dex": 9223, "level": 50, "moves": [150]}])
	bfrz.make_choices("move 1", "move 1")
	if int(bfrz.sides[0].active_battler().get("status")) != 0 or int(bfrz.sides[0].active_battler().get("hp")) != 100:
		return "hospital passive freeze thaw healed: st=%d hp=%d exp=0/100" % [int(bfrz.sides[0].active_battler().get("status")), int(bfrz.sides[0].active_battler().get("hp"))]
	return ""

func _case_rule4_institutional_screens() -> String:
	_sp_ovr = {9231: {"hp": 125, "types": ["ice"]}}
	# Screens #115, #113, #694: off-field 5 (8 w/ item 246), institutional 7 (10 w/ item 246).
	for scr_row in [[115, "cond_115", false], [113, "cond_113", false], [694, "cond_694", true]]:
		for en in [false, true]:
			for item_id in [0, 246]:
				var b := _make_battle({}, "institutional", en)
				b.setup_sides([{"dex": 9231, "level": 50, "item_id": item_id, "moves": [int(scr_row[0]), 150]}], [{"dex": 9231, "level": 50, "moves": [150]}])
				if bool(scr_row[2]):
					b.field.set_weather(4)
				b.make_choices("move 1", "move 1")
				var sc: Dictionary = b.sides[0].call("get_side_condition_data", str(scr_row[1]))
				var base_dur: int = 8 if item_id == 246 else 5
				var exp_init: int = base_dur + (2 if en else 0)
				# End-of-turn 1 decrements duration by 1 -> remaining == exp_init - 1.
				if int(sc.get("duration", -1)) != exp_init - 1:
					return "institutional %s enabled=%s item=%d got rem=%d exp=%d" % [str(scr_row[1]), str(en), item_id, int(sc.get("duration", -1)), exp_init - 1]
	# Verify full 7-turn lifetime of cond_115 in institutional (still active after turn 6, gone after turn 7).
	var blife := _make_battle({}, "institutional", true)
	blife.setup_sides([{"dex": 9231, "level": 50, "moves": [115, 150]}], [{"dex": 9231, "level": 50, "moves": [150]}])
	blife.make_choices("move 1", "move 1") # turn 1 (rem 6)
	for _t in range(5):
		blife.make_choices("move 2", "move 1") # turns 2..6 (rem 5..1)
	if (blife.sides[0].call("get_side_condition_data", "cond_115") as Dictionary).is_empty():
		return "institutional cond_115 expired before turn 7"
	blife.make_choices("move 2", "move 1") # turn 7 -> expires
	if not (blife.sides[0].call("get_side_condition_data", "cond_115") as Dictionary).is_empty():
		return "institutional cond_115 did not expire after turn 7"
	# Non-screens in institutional stay unchanged (cond_219=5, cond_366=4, weather:4=5/8, terrain:2=5/8).
	var bns := _make_battle({}, "institutional", true)
	bns.setup_sides([{"dex": 9231, "level": 50, "item_id": 259, "moves": [150]}], [{"dex": 9231, "level": 50, "item_id": 896, "moves": [150]}])
	bns.sides[0].call("add_side_condition", "cond_219", bns.sides[0].active_battler())
	bns.sides[0].call("add_side_condition", "cond_366", bns.sides[0].active_battler())
	bns.field.set_weather(4, bns.sides[0].active_battler())
	bns.field.set_terrain(2, bns.sides[1].active_battler())
	if int((bns.sides[0].call("get_side_condition_data", "cond_219") as Dictionary).get("duration", 0)) != 5 \
		or int((bns.sides[0].call("get_side_condition_data", "cond_366") as Dictionary).get("duration", 0)) != 4 \
		or int((bns.field.get("weather_state") as Dictionary).get("duration", 0)) != 8 \
		or int((bns.field.get("terrain_state") as Dictionary).get("duration", 0)) != 8:
		return "institutional altered non-screen durations"
	return ""

func _case_rule5_retail_multihit() -> String:
	_sp_ovr = {9241: {"hp": 250, "def": 120, "types": ["normal"]}}
	# 5A: 2-5 multi-hit #331 rolling 2 -> off-field 2 hits, retail 3 hits (DRAW_MULTIHIT still drawn!).
	for en in [false, true]:
		var b := _make_battle({"multihit": 2}, "retail", en)
		b.get("rng").set("record_draws", true)
		b.setup_sides([{"dex": 9241, "level": 50, "moves": [331]}], [{"dex": 9241, "level": 50, "moves": [150]}])
		var snap: Dictionary = b.make_choices("move 1", "move 1")
		var hits: int = 0
		for a in (snap.get("action_order", []) as Array):
			if str((a as Dictionary).get("kind", "")) == "move" and int((a as Dictionary).get("move_id", 0)) == 331:
				hits = int((a as Dictionary).get("hits", 0))
		var mh_draws: int = 0
		for dr in (b.get("rng").get("draw_log") as Array):
			if str((dr as Dictionary).get("draw", "")) == BattleRandomRef.DRAW_MULTIHIT:
				mh_draws += 1
		var exp_h: int = 3 if en else 2
		if hits != exp_h or mh_draws != 1:
			return "retail #331 roll=2 enabled=%s hits=%d exp=%d draws=%d" % [str(en), hits, exp_h, mh_draws]
	# 5B: Rolling 3, 4, 5 stay 3, 4, 5 in retail.
	for roll_v in [3, 4, 5]:
		var b := _make_battle({"multihit": roll_v}, "retail", true)
		b.setup_sides([{"dex": 9241, "level": 50, "moves": [331]}], [{"dex": 9241, "level": 50, "moves": [150]}])
		var snap: Dictionary = b.make_choices("move 1", "move 1")
		var hits: int = 0
		for a in (snap.get("action_order", []) as Array):
			if str((a as Dictionary).get("kind", "")) == "move" and int((a as Dictionary).get("move_id", 0)) == 331:
				hits = int((a as Dictionary).get("hits", 0))
		if hits != roll_v:
			return "retail #331 roll=%d got hits=%d" % [roll_v, hits]
	# 5C: Ability #92 stays 5; fixed 2-hit #24 stays 2.
	var b92 := _make_battle({"multihit": 2}, "retail", true)
	b92.setup_sides([{"dex": 9241, "level": 50, "ability_id": 92, "moves": [331]}], [{"dex": 9241, "level": 50, "moves": [150]}])
	var s92: Dictionary = b92.make_choices("move 1", "move 1")
	var h92: int = 0
	for a in (s92.get("action_order", []) as Array):
		if str((a as Dictionary).get("kind", "")) == "move" and int((a as Dictionary).get("move_id", 0)) == 331:
			h92 = int((a as Dictionary).get("hits", 0))
	if h92 != 5:
		return "retail #331 with ability #92 got hits=%d exp=5" % h92
	var b24 := _make_battle({"multihit": 2}, "retail", true)
	b24.setup_sides([{"dex": 9241, "level": 50, "moves": [24]}], [{"dex": 9241, "level": 50, "moves": [150]}])
	var s24: Dictionary = b24.make_choices("move 1", "move 1")
	var h24: int = 0
	for a in (s24.get("action_order", []) as Array):
		if str((a as Dictionary).get("kind", "")) == "move" and int((a as Dictionary).get("move_id", 0)) == 24:
			h24 = int((a as Dictionary).get("hits", 0))
	if h24 != 2:
		return "retail altered fixed 2-hit #24: hits=%d exp=2" % h24
	return ""

func _case_rule6_parkland_drain() -> String:
	_sp_ovr = {
		9251: {"hp": 125, "spa": 150, "spd": 50, "types": ["normal"]}, # max_hp=200, deals >50 to break 50-HP sub identically off & on
	}
	# 6A: [1,2] drain #202 (dealt=100, 51) + item 273 stacking after; [3,4] drain #577/#613 unchanged!
	for row in [
		[202, 100, 0, 50, 60],
		[202, 100, 273, 65, 78],
		[202, 51, 0, 26, 31],
		[577, 100, 0, 75, 75],
		[577, 100, 273, 97, 97],
		[613, 100, 0, 75, 75],
		[613, 100, 273, 97, 97],
	]:
		for en in [false, true]:
			var b := _make_battle({}, "parkland", en)
			b.setup_sides([{"dex": 9251, "level": 50, "start_hp": 50, "item_id": int(row[2]), "moves": [int(row[0])]}], [{"dex": 9251, "level": 50, "moves": [150]}])
			var p0: Object = b.sides[0].active_battler(); var p1: Object = b.sides[1].active_battler()
			b.call("spread_damage", [int(row[1])], [p1], p0, _synth_mv(int(row[0])))
			var healed: int = int(p0.get("hp")) - 50
			var exp_h: int = int(row[4]) if en else int(row[3])
			if healed != exp_h:
				return "parkland drain #%d dealt=%d item=%d enabled=%s got=%d exp=%d" % [int(row[0]), int(row[1]), int(row[2]), str(en), healed, exp_h]
	# 6B: #202 hitting Substitute (cond_164 hp=50 on max_hp=200 defender) in parkland drains ceil(50*3/5)=30 vs off 25!
	for en in [false, true]:
		var bs := _make_battle({}, "parkland", en)
		bs.setup_sides([{"dex": 9251, "level": 50, "start_hp": 50, "moves": [202]}], [{"dex": 9251, "level": 50, "moves": [164, 150]}])
		bs.sides[1].active_battler().call("add_volatile", "cond_164")
		(bs.sides[1].active_battler().get("volatiles")["cond_164"] as Dictionary)["hp"] = 50.0
		bs.make_choices("move 1", "move 2")
		var healed: int = int(bs.sides[0].active_battler().get("hp")) - 50
		var exp_sub: int = 30 if en else 25
		if healed != exp_sub:
			return "parkland #202 vs cond_164 enabled=%s healed=%d exp=%d" % [str(en), healed, exp_sub]
	return ""

func _case_rule7_waterfront_burn() -> String:
	_sp_ovr = {
		9261: {"hp": 245, "types": ["normal"]}, # max_hp=320
		9262: {"hp": 85, "types": ["normal"]},  # max_hp=160
		9263: {"hp": 125, "atk": 80, "def": 80, "types": ["water"]}, # max_hp=200, atk/def=100 at L50
	}
	# 7A: Burn DoT 1/32 (and 1/64 with ability #85): 320, 160, 20.
	for row in [
		[9261, 320, 35, 20, 10],
		[9262, 160, 35, 10, 5],
		[9262, 20, 35, 1, 1],
		[9261, 320, 85, 10, 5],
		[9262, 160, 85, 5, 2],
		[9262, 20, 85, 1, 1],
	]:
		for en in [false, true]:
			var b := _make_battle({}, "waterfront", en)
			b.setup_sides([{"dex": int(row[0]), "level": 50, "status": StatsRef.STATUS_BRN, "ability_id": int(row[2]), "moves": [150]}], [{"dex": 9263, "level": 50, "moves": [150]}])
			var p0: Object = b.sides[0].active_battler()
			if int(row[1]) != int(p0.get("max_hp")):
				p0.set("max_hp", int(row[1])); p0.set("hp", int(row[1]))
			b.make_choices("move 1", "move 1")
			var dmg: int = int(row[1]) - int(p0.get("hp"))
			var exp_d: int = int(row[4]) if en else int(row[3])
			if dmg != exp_d:
				return "waterfront burn mhp=%d ab=%d enabled=%s got=%d exp=%d" % [int(row[1]), int(row[2]), str(en), dmg, exp_d]
	# 7B: Burn physical Attack halving unchanged in waterfront (80 BP non-STAB L50 100/100 roll=100 -> 18).
	for en in [false, true]:
		var bd := _make_battle({}, "waterfront", en)
		bd.setup_sides([{"dex": 9263, "level": 50, "status": StatsRef.STATUS_BRN, "moves": [9004]}], [{"dex": 9263, "level": 50, "moves": [150]}])
		var res: Dictionary = BattleDamageRef.get_damage(bd, bd.sides[0].active_battler(), bd.sides[1].active_battler(), _synth_mv(9004), false, 100, true)
		if int(res["damage"]) != 18:
			return "waterfront altered burn physical halving enabled=%s dmg=%d exp=18" % [str(en), int(res["damage"])]
	return ""

func _case_rule8_industrial_secondary() -> String:
	_sp_ovr = {9271: {"hp": 250, "def": 120, "spd": 120, "types": ["normal"]}}
	# 8A: Boundary rolls for #53 (10% brn), #188 (30% psn), #305 (50% tox), plain & with ability #32.
	for row in [
		[53, StatsRef.STATUS_BRN, 35, false, 10],
		[53, StatsRef.STATUS_BRN, 35, true, 20],
		[53, StatsRef.STATUS_BRN, 32, true, 30],
		[188, StatsRef.STATUS_PSN, 35, false, 30],
		[188, StatsRef.STATUS_PSN, 35, true, 40],
		[188, StatsRef.STATUS_PSN, 32, true, 70],
		[305, StatsRef.STATUS_TOX, 35, false, 50],
		[305, StatsRef.STATUS_TOX, 35, true, 60],
		[305, StatsRef.STATUS_TOX, 32, true, 100],
	]:
		var thresh: int = int(row[4])
		# roll == thresh - 1 must apply status
		var b_hit := _make_battle({"secondary": thresh - 1}, "industrial", bool(row[3]))
		b_hit.setup_sides([{"dex": 9271, "level": 50, "ability_id": int(row[2]), "moves": [int(row[0])]}], [{"dex": 9271, "level": 50, "moves": [150]}])
		b_hit.make_choices("move 1", "move 1")
		if int(b_hit.sides[1].active_battler().get("status")) != int(row[1]):
			return "industrial #%d ab=%d en=%s roll=%d failed to apply status %d" % [int(row[0]), int(row[2]), str(row[3]), thresh - 1, int(row[1])]
		# roll == thresh must NOT apply status (when thresh < 100)
		if thresh < 100:
			var b_miss := _make_battle({"secondary": thresh}, "industrial", bool(row[3]))
			b_miss.setup_sides([{"dex": 9271, "level": 50, "ability_id": int(row[2]), "moves": [int(row[0])]}], [{"dex": 9271, "level": 50, "moves": [150]}])
			b_miss.make_choices("move 1", "move 1")
			if int(b_miss.sides[1].active_battler().get("status")) != 0:
				return "industrial #%d ab=%d en=%s roll=%d unexpectedly applied status" % [int(row[0]), int(row[2]), str(row[3]), thresh]
	# Multi-hit #41 (20% psn, 2 hits): must NOT mutate chance across hits (stays 30% on both hits, so roll=30 misses both!).
	var b41 := _make_battle({"secondary": 30}, "industrial", true)
	b41.setup_sides([{"dex": 9271, "level": 50, "moves": [41]}], [{"dex": 9271, "level": 50, "moves": [150]}])
	b41.make_choices("move 1", "move 1")
	if int(b41.sides[1].active_battler().get("status")) != 0:
		return "industrial #41 mutated secondary chance across multi-hit (roll=30 applied psn)"
	# 8B: Exclusions in industrial: #85 (par stays 10%), #161 (stays 20%), #143/#49 (stay 3/10), #374 unchanged.
	var b85 := _make_battle({"secondary": 10}, "industrial", true)
	b85.setup_sides([{"dex": 9271, "level": 50, "moves": [85]}], [{"dex": 9271, "level": 50, "moves": [150]}])
	b85.make_choices("move 1", "move 1")
	if int(b85.sides[1].active_battler().get("status")) != 0:
		return "industrial boosted paralysis move #85 (roll=10 applied par)"
	var b161_hit := _make_battle({"secondary": 19, "move_161": 0}, "industrial", true)
	b161_hit.setup_sides([{"dex": 9271, "level": 50, "moves": [161]}], [{"dex": 9271, "level": 50, "moves": [150]}])
	b161_hit.make_choices("move 1", "move 1")
	var b161_miss := _make_battle({"secondary": 20, "move_161": 0}, "industrial", true)
	b161_miss.setup_sides([{"dex": 9271, "level": 50, "moves": [161]}], [{"dex": 9271, "level": 50, "moves": [150]}])
	b161_miss.make_choices("move 1", "move 1")
	if int(b161_hit.sides[1].active_battler().get("status")) != StatsRef.STATUS_BRN or int(b161_miss.sides[1].active_battler().get("status")) != 0:
		return "industrial altered #161 secondary chance"
	# Abilities #143 (attacker) & #49 (defender) keep exact 3/10 odds in draw_log.
	var bab := _make_battle({"ability_143": "never", "ability_49": "never"}, "industrial", true)
	bab.get("rng").set("record_draws", true)
	bab.setup_sides([{"dex": 9271, "level": 50, "ability_id": 143, "moves": [33]}], [{"dex": 9271, "level": 50, "ability_id": 49, "moves": [150]}])
	bab.make_choices("move 1", "move 1")
	var seen_143 := false; var seen_49 := false
	for dr in (bab.get("rng").get("draw_log") as Array):
		var d: Dictionary = dr
		if str(d.get("draw", "")) == "ability_143":
			if int(d.get("num", 0)) != 3 or int(d.get("den", 0)) != 10: return "industrial altered ability #143 odds: %s" % str(d)
			seen_143 = true
		elif str(d.get("draw", "")) == "ability_49":
			if int(d.get("num", 0)) != 3 or int(d.get("den", 0)) != 10: return "industrial altered ability #49 odds: %s" % str(d)
			seen_49 = true
	if not seen_143 or not seen_49:
		return "industrial ability #143/#49 draws missing: 143=%s 49=%s" % [str(seen_143), str(seen_49)]
	# Move #374 with item 250 (guaranteed burn, no chance key) stays unchanged.
	var b374 := _make_battle({"secondary": 99}, "industrial", true)
	b374.setup_sides([{"dex": 9271, "level": 50, "item_id": 250, "moves": [374]}], [{"dex": 9271, "level": 50, "moves": [150]}])
	b374.make_choices("move 1", "move 1")
	if int(b374.sides[1].active_battler().get("status")) != StatsRef.STATUS_BRN:
		return "industrial broke #374 with item 250"
	return ""

func _crit_probe(mid: int, enabled: bool, dist: bool, item_id: int = 0, ab_id: int = 35, focus: bool = false, zone_id: String = "residential") -> Dictionary:
	var b := _make_battle({"crit_mode": "never"}, zone_id, enabled, dist)
	b.get("rng").set("record_draws", true)
	b.setup_sides([{"dex": 9281, "level": 50, "item_id": item_id, "ability_id": ab_id, "moves": [mid]}], [{"dex": 9282, "level": 50, "moves": [150]}])
	var atk: Object = b.sides[0].active_battler(); var def: Object = b.sides[1].active_battler()
	if focus:
		atk.call("add_volatile", "cond_116", atk)
	var res: Dictionary = BattleDamageRef.get_damage(b, atk, def, _synth_mv(mid), null, 100, true)
	var crit_den: int = -1
	for dr in (b.get("rng").get("draw_log") as Array):
		if str((dr as Dictionary).get("draw", "")) == BattleRandomRef.DRAW_CRIT:
			crit_den = int((dr as Dictionary).get("den", -1))
	return {"crit": bool(res["crit"]), "den": crit_den}

func _case_rule9_overlay_distortion_crit() -> String:
	_sp_ovr = {9281: {"hp": 125, "types": ["normal"]}, 9282: {"hp": 125, "types": ["water"]}}
	# 9A: High-crit moves (#163, #421, #444, base_crit_ratio=2):
	#   off-field or dist=false -> stage 2 (den=8, crit=false)
	#   enabled+dist -> stage 3 (den=2, crit=false)
	#   enabled+dist + item 209 or ability #105 -> stage 4 (crit=true, guaranteed!)
	for mid in [163, 421, 444]:
		var p_off := _crit_probe(mid, false, true)
		if bool(p_off["crit"]) or int(p_off["den"]) != 8:
			return "distortion #%d off-field got %s exp den=8" % [mid, str(p_off)]
		var p_nodist := _crit_probe(mid, true, false)
		if bool(p_nodist["crit"]) or int(p_nodist["den"]) != 8:
			return "distortion #%d dist=false got %s exp den=8" % [mid, str(p_nodist)]
		var p_on := _crit_probe(mid, true, true)
		if bool(p_on["crit"]) or int(p_on["den"]) != 2:
			return "distortion #%d enabled+dist got %s exp den=2" % [mid, str(p_on)]
		var p_209 := _crit_probe(mid, true, true, 209)
		if not bool(p_209["crit"]):
			return "distortion #%d + item 209 did not reach guaranteed crit (stage 4): %s" % [mid, str(p_209)]
		var p_105 := _crit_probe(mid, true, true, 0, 105)
		if not bool(p_105["crit"]):
			return "distortion #%d + ability #105 did not reach guaranteed crit (stage 4): %s" % [mid, str(p_105)]
	# 9B: Normal-crit moves (#33, #247, base_crit_ratio=1) in distortion stay unchanged EVEN WITH item 209 or cond_116!
	for mid in [33, 247]:
		var n_plain := _crit_probe(mid, true, true)
		if bool(n_plain["crit"]) or int(n_plain["den"]) != 24:
			return "distortion altered base-1 #%d plain: %s exp den=24" % [mid, str(n_plain)]
		var n_209 := _crit_probe(mid, true, true, 209)
		if bool(n_209["crit"]) or int(n_209["den"]) != 8:
			return "distortion altered base-1 #%d + item 209: %s exp den=8" % [mid, str(n_209)]
		var n_fe := _crit_probe(mid, true, true, 0, 35, true)
		if bool(n_fe["crit"]) or int(n_fe["den"]) != 2:
			return "distortion altered base-1 #%d + cond_116: %s exp den=2 (not guaranteed!)" % [mid, str(n_fe)]
	# 9C: Zone + Distortion stacking: cemetery + distortion applies BOTH non_ghost_heal_0_75x AND high_crit_plus_1_stage.
	var stack_c := _crit_probe(163, true, true, 0, 35, false, "cemetery")
	if bool(stack_c["crit"]) or int(stack_c["den"]) != 2:
		return "cemetery+distortion missing high_crit_plus_1_stage: %s" % str(stack_c)
	var b_stack := _make_battle({}, "cemetery", true, true)
	b_stack.setup_sides([{"dex": 9281, "level": 50, "start_hp": 50, "moves": [105]}], [{"dex": 9282, "level": 50, "moves": [150]}])
	b_stack.make_choices("move 1", "move 1")
	if int(b_stack.sides[0].active_battler().get("hp")) != 125:
		return "cemetery+distortion missing non_ghost_heal_0_75x: hp=%d exp=125" % int(b_stack.sides[0].active_battler().get("hp"))
	return ""

func run_test() -> bool:
	var all_ok := true
	for row in [
		["config_and_gating", Callable(self, "_case_config_and_gating")],
		["rule1_cemetery_heal", Callable(self, "_case_rule1_cemetery_heal")],
		["rule2_ruins_recoil", Callable(self, "_case_rule2_ruins_recoil")],
		["rule3_hospital_poison_and_cure", Callable(self, "_case_rule3_hospital_poison_and_cure")],
		["rule4_institutional_screens", Callable(self, "_case_rule4_institutional_screens")],
		["rule5_retail_multihit", Callable(self, "_case_rule5_retail_multihit")],
		["rule6_parkland_drain", Callable(self, "_case_rule6_parkland_drain")],
		["rule7_waterfront_burn", Callable(self, "_case_rule7_waterfront_burn")],
		["rule8_industrial_secondary", Callable(self, "_case_rule8_industrial_secondary")],
		["rule9_overlay_distortion_crit", Callable(self, "_case_rule9_overlay_distortion_crit")],
	]:
		var err: String = str((row[1] as Callable).call())
		if err != "":
			push_error("battle_field_side_rules_test [%s]: %s" % [str(row[0]), err])
			all_ok = false
	return all_ok
