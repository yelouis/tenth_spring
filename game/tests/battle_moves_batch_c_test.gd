extends Node

# Unit tests for Slice 6a & 6b battle mechanics (Items 109–110), verified on
# pokemon-showdown@0.11.11 (sim/pokemon.ts:348-375, 1252-1386, 1514-1566,
# 2114-2150; sim/battle-actions.ts:1382; data/moves.ts:1038-1058, 2437-2450,
# 11841-11878, 16548-16585).
# Self-contained synthetic species/moves so CI runs without local cache.

const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

var _species_overrides: Dictionary = {}


func _synth_species(dex: int) -> Dictionary:
	var cfg: Dictionary = _species_overrides.get(dex, {})
	return {
		"dex": dex,
		"base_stats": {
			"hp": int(cfg.get("hp", 100)),
			"atk": int(cfg.get("atk", 90)),
			"def": int(cfg.get("def", 90)),
			"spa": int(cfg.get("spa", 90)),
			"spd": int(cfg.get("spd", 90)),
			"spe": int(cfg.get("spe", 80)),
		},
		"types": cfg.get("types", ["normal"]),
		"weight_hg": int(cfg.get("weight_hg", 500)),
	}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		33:
			return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		55:
			return {"id": 55, "effect_type": "Move", "type": "water", "damage_class": "special", "power": 40, "accuracy": 100, "pp": 25, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		102:
			return {"id": 102, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "bypasssub", "fails_copied_by_102"], "meta": {"crit_rate": 0}}
		164:
			return {"id": 164, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "volatile": "cond_164", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		166:
			return {"id": 166, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 1, "priority": 0, "target": "normal", "flags": ["bypasssub", "not_copied_by_166"], "meta": {"crit_rate": 0}}
		835:
			return {"id": 835, "effect_type": "Move", "type": "grass", "damage_class": "special", "power": 150, "accuracy": 95, "pp": 5, "priority": 0, "target": "normal", "flags": ["protect", "mirror", "called_by_118"], "meta": {"crit_rate": 0}}
		839:
			return {"id": 839, "effect_type": "Move", "type": "poison", "damage_class": "physical", "power": 60, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "mirror", "called_by_118"], "secondaries": [{"chance": 50, "status": 5}], "meta": {"crit_rate": 0}}
		_:
			return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 30, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle(pol_over: Dictionary = {}) -> RefCounted:
	var pol := {"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0}
	for k in pol_over.keys():
		pol[k] = pol_over[k]
	return BattleStateRef.new(BattleRandomRef.create_policy(pol), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _case_set_type_and_add_type() -> String:
	# Showdown sim/pokemon.ts:2114-2150 verified on pokemon-showdown@0.11.11:
	#   addType replaces previous addedType; setType clears addedType; dex 493/773 resist unless enforce=true.
	_species_overrides = {9901: {"types": ["normal"]}, 493: {"types": ["normal"]}, 773: {"types": ["normal"]}}
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9901, "level": 50, "moves": [33]}, {"dex": 493, "level": 50, "moves": [33]}, {"dex": 773, "level": 50, "moves": [33]}],
		[{"dex": 9901, "level": 50, "moves": [33]}]
	)
	var p0: Object = b.sides[0].active_battler()
	if not p0.has_method("set_type") or not p0.has_method("add_type"):
		return "BattlerState missing set_type or add_type"
	if p0.call("get_types") != ["normal"] or p0.call("get_types", true) != ["normal"]:
		return "initial get_types mismatch: %s" % str(p0.call("get_types"))
	if not bool(p0.call("add_type", "grass")) or p0.call("get_types") != ["normal", "grass"] or p0.call("get_types", true) != ["normal"]:
		return "add_type(grass) mismatch: %s / %s" % [str(p0.call("get_types")), str(p0.call("get_types", true))]
	if not bool(p0.call("add_type", "ghost")) or p0.call("get_types") != ["normal", "ghost"] or p0.call("get_types", true) != ["normal"]:
		return "add_type(ghost) did not overwrite added_type: %s" % str(p0.call("get_types"))
	if not bool(p0.call("set_type", "water")) or p0.call("get_types") != ["water"] or p0.call("get_types", true) != ["water"]:
		return "set_type(water) failed to clear added_type: %s" % str(p0.call("get_types"))
	if not bool(p0.call("set_type", ["fire", "flying"])) or p0.call("get_types") != ["fire", "flying"]:
		return "set_type([fire,flying]) mismatch: %s" % str(p0.call("get_types"))
	for idx in [1, 2]:
		var locked: Object = (b.sides[0].get("pokemon") as Array)[idx]
		if bool(locked.call("set_type", "water", false)) or locked.call("get_types") != ["normal"]:
			return "dex %d accepted non-enforced set_type" % int(locked.get("species_dex"))
		if not bool(locked.call("set_type", "water", true)) or locked.call("get_types") != ["water"]:
			return "dex %d rejected enforced set_type" % int(locked.get("species_dex"))
	return ""


func _case_base_moves_restored_after_switch() -> String:
	# Showdown sim/pokemon.ts:348-375,1525 & data/moves.ts:11853-11873 verified on pokemon-showdown@0.11.11:
	#   #102 replaces moves[0] with [55,25,25] while base_moves[0] stays [102,9,10]; switch restores [102,9,10].
	_species_overrides = {9901: {"spe": 60}, 9902: {"spe": 120}, 9903: {"spe": 50}}
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9901, "level": 50, "moves": [102, 33]}, {"dex": 9903, "level": 50, "moves": [33]}],
		[{"dex": 9902, "level": 50, "moves": [55]}]
	)
	var p0: Object = b.sides[0].active_battler()
	if not (p0.get("base_moves") is Array):
		return "BattlerState missing base_moves"
	b.make_choices("move 1", "move 1")
	var m_after: Array = p0.get("moves")
	var bm_after: Array = p0.get("base_moves")
	if m_after.size() != 2 or int((m_after[0] as Dictionary).get("move_id", 0)) != 55 or int((m_after[0] as Dictionary).get("pp", 0)) != 25:
		return "#102 did not copy #55 (pp 25) into moves[0]: %s" % str(m_after)
	if bm_after.size() != 2 or int((bm_after[0] as Dictionary).get("move_id", 0)) != 102 or int((bm_after[0] as Dictionary).get("pp", 0)) != 9:
		return "#102 corrupted base_moves[0] (exp id=102 pp=9): %s" % str(bm_after)
	b.make_choices("switch 2", "move 1")
	b.make_choices("switch 2", "move 1")
	var p0b: Object = b.sides[0].active_battler()
	var m_rest: Array = p0b.get("moves")
	if int((m_rest[0] as Dictionary).get("move_id", 0)) != 102 or int((m_rest[0] as Dictionary).get("pp", 0)) != 9:
		return "switch-out did not restore base_moves[0] (exp id=102 pp=9): %s" % str(m_rest)
	return ""


func _case_transform_into_stats_hp_and_5pp() -> String:
	# Showdown sim/pokemon.ts:1276-1386 verified on pokemon-showdown@0.11.11:
	#   L50 IV31 Hardy: base 48 all -> hp=123, stats=68; base 160/110/65/65/110/30 -> hp=235, stats=130/85/85/130/50.
	#   transform_into keeps hp=70/max_hp=123, copies stored_stats/boosts/types, sets 5-PP moves (min(5, base_pp)).
	_species_overrides = {
		9901: {"hp": 48, "atk": 48, "def": 48, "spa": 48, "spd": 48, "spe": 48, "types": ["normal"]},
		9902: {"hp": 160, "atk": 110, "def": 65, "spa": 65, "spd": 110, "spe": 30, "types": ["normal"]},
	}
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9901, "level": 50, "moves": [144], "start_hp": 70}],
		[{"dex": 9902, "level": 50, "moves": [33, 166], "stages": [2, -1, 0, 0, 0, 0, 0]}]
	)
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	if not p0.has_method("transform_into") or not p1.has_method("add_type"):
		return "BattlerState missing transform_into or add_type"
	p1.call("add_type", "grass")
	if not bool(p0.call("transform_into", p1)):
		return "transform_into unexpectedly returned false"
	if int(p0.get("hp")) != 70 or int(p0.get("max_hp")) != 123:
		return "transform_into altered HP: got %d/%d (exp 70/123)" % [int(p0.get("hp")), int(p0.get("max_hp"))]
	var st: Dictionary = p0.get("stored_stats")
	var exp_st := {"atk": 130, "def": 85, "spa": 85, "spd": 130, "spe": 50}
	for k in exp_st.keys():
		if int(st.get(k, -1)) != int(exp_st[k]):
			return "transform_into stored_stats.%s got=%d exp=%d" % [k, int(st.get(k, -1)), int(exp_st[k])]
	var bs: Dictionary = p0.get("boosts")
	if int(bs.get("atk", 0)) != 2 or int(bs.get("def", 0)) != -1 or p0.call("get_types") != ["normal", "grass"]:
		return "transform_into boosts/types mismatch: boosts=%s types=%s" % [str(bs), str(p0.call("get_types"))]
	var ms: Array = p0.get("moves")
	if ms.size() != 2 or int((ms[0] as Dictionary).get("move_id", 0)) != 33 or int((ms[0] as Dictionary).get("pp", 0)) != 5 \
		or int((ms[0] as Dictionary).get("max_pp", 0)) != 5 or int((ms[1] as Dictionary).get("move_id", 0)) != 166 \
		or int((ms[1] as Dictionary).get("pp", 0)) != 1 or int((ms[1] as Dictionary).get("max_pp", 0)) != 1:
		return "transform_into 5-PP moves mismatch: %s" % str(ms)
	if not bool(p0.get("transformed")) or not (p0.get("volatiles") as Dictionary).is_empty():
		return "transform_into transformed=%s volatiles=%s" % [str(p0.get("transformed")), str(p0.get("volatiles"))]
	if bool(p0.call("transform_into", p1)):
		return "already-transformed battler should reject transform_into"
	return ""


func _case_copy_volatile_from_relinks_linked() -> String:
	# Showdown sim/pokemon.ts:1252-1274 verified on pokemon-showdown@0.11.11:
	#   copy_volatile_from copies boosts + non-no_copy volatiles, skips no_copy (cond_281),
	#   re-links linked_pokemon to recipient without breaking foe's linked volatile, and clears source.
	_species_overrides = {9901: {"spe": 100}, 9902: {"spe": 80}, 9903: {"spe": 70}}
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9901, "level": 50, "moves": [33], "stages": [2, 0, 0, 0, 0, 0, 0]}, {"dex": 9903, "level": 50, "moves": [33]}],
		[{"dex": 9902, "level": 50, "moves": [33]}]
	)
	var p0: Object = b.sides[0].active_battler()
	var p0b: Object = (b.sides[0].get("pokemon") as Array)[1]
	var p1: Object = b.sides[1].active_battler()
	if not p0b.has_method("copy_volatile_from"):
		return "BattlerState missing copy_volatile_from"
	p0.call("add_volatile", "cond_116", p1, null, "cond_275")
	p0.call("add_volatile", "cond_281", p1)
	p0b.call("copy_volatile_from", p0)
	var v0b: Dictionary = p0b.get("volatiles")
	var v0: Dictionary = p0.get("volatiles")
	var v1: Dictionary = p1.get("volatiles")
	if not v0b.has("cond_116") or v0b.has("cond_281") or not v0.is_empty() or not v1.has("cond_275"):
		return "copy_volatile_from state mismatch: p0b=%s p0=%s p1=%s" % [str(v0b.keys()), str(v0.keys()), str(v1.keys())]
	if int((p0b.get("boosts") as Dictionary).get("atk", 0)) != 2:
		return "copy_volatile_from did not copy boosts.atk=2"
	p1.call("remove_volatile", "cond_275")
	if (p0b.get("volatiles") as Dictionary).has("cond_116") or (p1.get("volatiles") as Dictionary).has("cond_275"):
		return "re-linked volatile failed to unlink p0b when p1 lost cond_275"
	return ""


func _case_m835_half_hp_recoil_rounding() -> String:
	# Showdown sim/battle-actions.ts:1382 & data/moves.ts:2446 verified on pokemon-showdown@0.11.11:
	#   #835 recoils Math.round(maxhp / 2) on hit (1->1 faint, 2->1, 401->201) and does NOT recoil on miss.
	_species_overrides = {
		9901: {"hp": 100, "spa": 90, "spe": 100, "types": ["normal"]},
		9902: {"hp": 255, "spd": 135, "spe": 50, "types": ["normal"]},
	}
	for row in [[1, 0, true], [2, 1, false], [401, 200, false]]:
		var mhp: int = int(row[0])
		var exp_hp: int = int(row[1])
		var exp_faint: bool = bool(row[2])
		var b := _make_battle()
		b.setup_sides([{"dex": 9901, "level": 50, "moves": [835]}], [{"dex": 9902, "level": 50, "moves": [150]}])
		var p0: Object = b.sides[0].active_battler()
		p0.set("max_hp", mhp)
		p0.set("hp", mhp)
		b.make_choices("move 1", "move 1")
		if int(p0.get("hp")) != exp_hp or bool(p0.get("fainted")) != exp_faint:
			return "#835 max_hp=%d recoil mismatch: got hp=%d fainted=%s (exp hp=%d fainted=%s)" % [
				mhp, int(p0.get("hp")), str(p0.get("fainted")), exp_hp, str(exp_faint)
			]
	# Miss must not apply recoil (no onMoveFail on #835)
	var bm := _make_battle({"accuracy_mode": "never"})
	bm.setup_sides([{"dex": 9901, "level": 50, "moves": [835]}], [{"dex": 9902, "level": 50, "moves": [150]}])
	var pm0: Object = bm.sides[0].active_battler()
	pm0.set("max_hp", 401)
	pm0.set("hp", 401)
	bm.make_choices("move 1", "move 1")
	if int(pm0.get("hp")) != 401:
		return "#835 recoiled on miss: got hp=%d (exp 401)" % int(pm0.get("hp"))
	return ""


func _case_m839_doubles_vs_poison_only() -> String:
	# Showdown data/moves.ts:1047-1051 verified on pokemon-showdown@0.11.11:
	#   L50 Normal Atk 110 vs Normal Def 110 (max_hp 175), roll=100, secondary=99:
	#   #839 deals 28 vs status 0..4 (none/par/slp/frz/brn) and 54 (2x BP) vs status 5/6 (psn/tox).
	#   End-of-turn HP incl. residual: [0:147, 1:147, 2:147, 3:147, 4:137, 5:100, 6:111].
	_species_overrides = {
		9901: {"hp": 100, "atk": 90, "def": 90, "spa": 90, "spd": 90, "spe": 100, "types": ["normal"]},
		9902: {"hp": 100, "atk": 90, "def": 90, "spa": 90, "spd": 90, "spe": 50, "types": ["normal"]},
	}
	var expected := [
		[0, 28, 147], [1, 28, 147], [2, 28, 147], [3, 28, 147],
		[4, 28, 137], [5, 54, 100], [6, 54, 111],
	]
	var pol := {"secondary": 99, "sleep_turns": 3, "paralysis": "never", "thaw": "never"}
	for row in expected:
		var st: int = int(row[0])
		var exp_dmg: int = int(row[1])
		var exp_hp: int = int(row[2])
		var b := _make_battle(pol)
		b.setup_sides(
			[{"dex": 9901, "level": 50, "moves": [839]}],
			[{"dex": 9902, "level": 50, "moves": [150], "status": st}]
		)
		var p1: Object = b.sides[1].active_battler()
		b.make_choices("move 1", "move 1")
		var dmg_rec: Dictionary = p1.call("get_last_damaged_by", true)
		var got_dmg: int = int(dmg_rec.get("damage", -1))
		var got_hp: int = int(p1.get("hp"))
		if got_dmg != exp_dmg or got_hp != exp_hp:
			return "#839 status=%d mismatch: got dmg=%d hp=%d (exp dmg=%d hp=%d)" % [st, got_dmg, got_hp, exp_dmg, exp_hp]
	return ""


func run_test() -> bool:
	var cases := [
		["set_type_and_add_type", Callable(self, "_case_set_type_and_add_type")],
		["base_moves_restored_after_switch", Callable(self, "_case_base_moves_restored_after_switch")],
		["transform_into_stats_hp_and_5pp", Callable(self, "_case_transform_into_stats_hp_and_5pp")],
		["copy_volatile_from_relinks_linked", Callable(self, "_case_copy_volatile_from_relinks_linked")],
		["m835_half_hp_recoil_rounding", Callable(self, "_case_m835_half_hp_recoil_rounding")],
		["m839_doubles_vs_poison_only", Callable(self, "_case_m839_doubles_vs_poison_only")],
	]
	var all_ok := true
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_moves_batch_c_test [%s]: %s" % [pair[0], err])
			all_ok = false
	return all_ok
