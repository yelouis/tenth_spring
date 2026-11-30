extends Node

# Unit tests for Slice 4 Batch A scripted moves & shared conditions (Item 104),
# verified on pokemon-showdown@0.11.11 data/moves.ts, data/conditions.ts,
# sim/dex.ts:350-385, sim/pokemon.ts:955-991, and sim/side.ts:570-689.
# Self-contained synthetic species/moves so CI runs without local cache.

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

var _species_overrides: Dictionary = {}


func _synth_species(dex: int) -> Dictionary:
	var cfg: Dictionary = _species_overrides.get(dex, {})
	return {
		"dex": dex,
		"base_stats": {
			"hp": int(cfg.get("hp", 200)),
			"atk": int(cfg.get("atk", 95)),
			"def": int(cfg.get("def", 95)),
			"spa": int(cfg.get("spa", 95)),
			"spd": int(cfg.get("spd", 95)),
			"spe": int(cfg.get("spe", 80)),
		},
		"types": cfg.get("types", ["normal"]),
		"weight_hg": int(cfg.get("weight_hg", 100)),
	}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		19:
			return {"id": 19, "effect_type": "Move", "type": "flying", "damage_class": "physical", "power": 90, "accuracy": 95, "pp": 15, "priority": 0, "target": "any", "flags": ["charge", "contact", "protect"], "meta": {"crit_rate": 0}}
		63:
			return {"id": 63, "effect_type": "Move", "type": "normal", "damage_class": "special", "power": 150, "accuracy": 90, "pp": 5, "priority": 0, "target": "normal", "flags": ["protect", "recharge"], "self": {"volatile": "must_recharge"}, "meta": {"crit_rate": 0}}
		67:
			return {"id": 67, "effect_type": "Move", "type": "fighting", "damage_class": "physical", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		175:
			return {"id": 175, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 0, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		179:
			return {"id": 179, "effect_type": "Move", "type": "fighting", "damage_class": "physical", "power": 0, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		200:
			return {"id": 200, "effect_type": "Move", "type": "dragon", "damage_class": "physical", "power": 120, "accuracy": 100, "pp": 10, "priority": 0, "target": "randomNormal", "flags": ["contact", "protect"], "self": {"volatile": "locked_move"}, "meta": {"crit_rate": 0}}
		237:
			return {"id": 237, "effect_type": "Move", "type": "normal", "damage_class": "special", "power": 60, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		360:
			return {"id": 360, "effect_type": "Move", "type": "steel", "damage_class": "physical", "power": 0, "accuracy": 100, "pp": 5, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		447:
			return {"id": 447, "effect_type": "Move", "type": "grass", "damage_class": "special", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		484:
			return {"id": 484, "effect_type": "Move", "type": "steel", "damage_class": "physical", "power": 0, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		486:
			return {"id": 486, "effect_type": "Move", "type": "electric", "damage_class": "special", "power": 0, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		535:
			return {"id": 535, "effect_type": "Move", "type": "fire", "damage_class": "physical", "power": 0, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		_:
			return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle(pol: Dictionary = {}) -> RefCounted:
	var p := {"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0}
	for k in pol.keys(): p[k] = pol[k]
	return BattleStateRef.new(BattleRandomRef.create_policy(p), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _make_seq_battle(draws: Array) -> RefCounted:
	return BattleStateRef.new(BattleRandomRef.create_sequence(draws, 0), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _case_weight_bands_and_ratios() -> String:
	# Showdown data/moves.ts #67/#447 (<100->20..>=2000->120) & #484/#535 (<2x->40..>=5x->120).
	var z := [0, 0, 0, 0, 0, 0]
	var bands := [[99, 10], [100, 19], [249, 19], [250, 28], [499, 28], [500, 37], [999, 37], [1000, 46], [1999, 46], [2000, 54]]
	for mid in [67, 447]:
		var def_t: Array = ["electric"] if mid == 67 else ["normal"]
		for row in bands:
			_species_overrides = {
				9901: {"hp": 200, "spe": 110, "types": ["normal"], "weight_hg": 200},
				9902: {"hp": 200, "spe": 70, "types": def_t, "weight_hg": int(row[0])},
			}
			var b := _make_battle()
			b.setup_sides([{"dex": 9901, "level": 50, "ivs": z, "evs": z, "moves": [mid]}], [{"dex": 9902, "level": 50, "ivs": z, "evs": z, "moves": [9501]}])
			var d: Object = b.sides[1].active_battler()
			if not d.has_method("get_weight") or int(d.call("get_weight")) != int(row[0]):
				return "#%d get_weight mismatch for %d" % [mid, row[0]]
			b.make_choices("move 1", "move 1")
			var dealt: int = int(d.get("max_hp")) - int(d.get("hp"))
			if dealt != int(row[1]):
				return "#%d weight_hg=%d dealt=%d exp=%d" % [mid, row[0], dealt, row[1]]
	var ratios := [[199, 19], [200, 28], [299, 28], [300, 37], [399, 37], [400, 46], [499, 46], [500, 54]]
	for mid in [484, 535]:
		for row in ratios:
			_species_overrides = {
				9901: {"hp": 200, "spe": 110, "types": ["normal"], "weight_hg": int(row[0])},
				9902: {"hp": 200, "spe": 70, "types": ["normal"], "weight_hg": 100},
			}
			var b := _make_battle()
			b.setup_sides([{"dex": 9901, "level": 50, "ivs": z, "evs": z, "moves": [mid]}], [{"dex": 9902, "level": 50, "ivs": z, "evs": z, "moves": [9501]}])
			b.make_choices("move 1", "move 1")
			var d: Object = b.sides[1].active_battler()
			var dealt: int = int(d.get("max_hp")) - int(d.get("hp"))
			if dealt != int(row[1]):
				return "#%d user_w=%d/100 dealt=%d exp=%d" % [mid, row[0], dealt, row[1]]
	return ""


func _case_hp_bands_175_179() -> String:
	# Showdown data/moves.ts #175/#179: max(floor(hp * 48 / maxhp), 1) with max_hp=192.
	var z := [0, 0, 0, 0, 0, 0]
	var rows := [[1, 90], [7, 90], [8, 68], [19, 68], [20, 46], [39, 46], [40, 37], [67, 37], [68, 19], [131, 19], [132, 10], [192, 10]]
	for mid in [175, 179]:
		var atk_t: Array = ["electric"] if mid == 175 else ["normal"]
		var def_t: Array = ["normal"] if mid == 175 else ["electric"]
		for row in rows:
			_species_overrides = {
				9901: {"hp": 132, "spe": 110, "types": atk_t},
				9902: {"hp": 200, "spe": 70, "types": def_t},
			}
			var b := _make_battle()
			b.setup_sides([{"dex": 9901, "level": 50, "ivs": z, "evs": z, "start_hp": int(row[0]), "moves": [mid]}], [{"dex": 9902, "level": 50, "ivs": z, "evs": z, "moves": [9501]}])
			var p0: Object = b.sides[0].active_battler()
			if int(p0.get("max_hp")) != 192:
				return "#%d expected max_hp=192 got %d" % [mid, int(p0.get("max_hp"))]
			b.make_choices("move 1", "move 1")
			var d: Object = b.sides[1].active_battler()
			var dealt: int = int(d.get("max_hp")) - int(d.get("hp"))
			if dealt != int(row[1]):
				return "#%d hp=%d/192 dealt=%d exp=%d" % [mid, row[0], dealt, row[1]]
	return ""


func _case_move237_four_iv_sets() -> String:
	# Showdown sim/dex.ts:350-385: hp, atk, def, spe, spa, spd bit order; BP 60 in Gen 8.
	var z := [0, 0, 0, 0, 0, 0]
	var cases := [
		[[31, 31, 31, 31, 31, 31], "dark", ["ghost"], 56, false],
		[[31, 30, 31, 30, 31, 30], "fire", ["grass"], 56, false],
		[[31, 31, 31, 30, 31, 31], "electric", ["water"], 56, false],
		[[30, 30, 30, 30, 30, 30], "fighting", ["ghost"], 0, true],
	]
	for tc in cases:
		_species_overrides = {
			9901: {"hp": 200, "spe": 110, "types": ["normal"]},
			9902: {"hp": 200, "spe": 70, "types": tc[2]},
		}
		var b := _make_battle()
		b.setup_sides([{"dex": 9901, "level": 50, "ivs": tc[0], "evs": z, "moves": [237]}], [{"dex": 9902, "level": 50, "ivs": [31, 31, 31, 31, 31, 31], "evs": z, "moves": [9501]}])
		var p0: Object = b.sides[0].active_battler()
		if str(p0.get("hp_type")) != str(tc[1]):
			return "#237 ivs=%s hp_type got='%s' exp='%s'" % [str(tc[0]), str(p0.get("hp_type")), tc[1]]
		var snap: Dictionary = b.make_choices("move 1", "move 1")
		var d: Object = b.sides[1].active_battler()
		var dealt: int = int(d.get("max_hp")) - int(d.get("hp"))
		var act0: Dictionary = (snap["action_order"] as Array)[0]
		if dealt != int(tc[3]) or bool(act0.get("immune", false)) != bool(tc[4]):
			return "#237 type=%s dealt=%d exp=%d immune=%s exp=%s" % [tc[1], dealt, tc[3], str(act0.get("immune", false)), str(tc[4])]
	return ""


func _case_locked_move_confusion_2_and_3_turns() -> String:
	# Showdown data/conditions.ts:253-286: locked_move lasts 2 or 3 turns, spends 0 PP on locked turns, ends in confusion.
	var rng_scr: GDScript = BattleRandomRef
	if str(rng_scr.get_script_constant_map().get("DRAW_LOCKED_MOVE_TURNS", "")) != "locked_move_turns":
		return "missing BattleRandom.DRAW_LOCKED_MOVE_TURNS"
	_species_overrides = {
		9901: {"hp": 200, "atk": 60, "spe": 110, "types": ["normal"]},
		9902: {"hp": 255, "def": 180, "spe": 70, "types": ["steel"]},
	}
	for dur in [2, 3]:
		var draws: Array = []
		for t in range(dur):
			draws.append({"d": "crit", "num": 1, "den": 24, "v": false})
			draws.append({"d": "damage_roll", "v": 100})
			if t == 0:
				draws.append({"d": "locked_move_turns", "v": dur})
		draws.append({"d": "confusion_turns", "v": 3})
		var b := _make_seq_battle(draws)
		b.setup_sides(
			[{"dex": 9901, "level": 50, "moves": [9501, 200]}, {"dex": 9901, "level": 50, "moves": [9501]}],
			[{"dex": 9902, "level": 50, "moves": [9501]}]
		)
		var p0: Object = b.sides[0].active_battler()
		for t in range(dur):
			var snap: Dictionary = b.make_choices("move 2" if t == 0 else "move 1", "move 1")
			var act0: Dictionary = (snap["action_order"] as Array)[0]
			if int(act0.get("move_id", 0)) != 200:
				return "locked_move(%d) T%d expected move_id 200, got %s" % [dur, t + 1, str(act0)]
			var vols: Dictionary = p0.get("volatiles")
			if t < dur - 1:
				if not vols.has("locked_move") or vols.has("confusion"):
					return "locked_move(%d) T%d bad volatiles=%s" % [dur, t + 1, str(vols.keys())]
				if bool((b.make_choices("switch 2", "move 1") as Dictionary).get("ok", true)):
					return "locked_move(%d) T%d allowed switch while locked" % [dur, t + 1]
			else:
				if vols.has("locked_move") or not vols.has("confusion"):
					return "locked_move(%d) final T%d expected confusion without locked_move, got %s" % [dur, t + 1, str(vols.keys())]
		var mslots: Array = p0.get("moves")
		if int((mslots[1] as Dictionary).get("pp", -1)) != 9:
			return "locked_move(%d) expected 1 total PP spent (9 left), got %s" % [dur, str(mslots[1])]
		if not b.rng.unforced_draws.is_empty() or not (b.rng.leftover_draws() as Array).is_empty():
			return "locked_move(%d) draws mismatch unforced=%s leftover=%s" % [dur, str(b.rng.unforced_draws), str(b.rng.leftover_draws())]
	return ""


func _case_two_turn_move_forces_choice() -> String:
	# Showdown data/conditions.ts:287-323 & sim/side.ts:570-689: charge turn prepares, forces T2 move, 0 extra PP.
	_species_overrides = {
		9901: {"hp": 200, "spe": 110, "types": ["normal"]},
		9902: {"hp": 255, "spe": 70, "types": ["normal"]},
	}
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9901, "level": 50, "moves": [9501, 19]}, {"dex": 9901, "level": 50, "moves": [9501]}],
		[{"dex": 9902, "level": 50, "moves": [9501]}]
	)
	var p0: Object = b.sides[0].active_battler()
	var d: Object = b.sides[1].active_battler()
	var s1: Dictionary = b.make_choices("move 2", "move 1")
	var a1: Dictionary = (s1["action_order"] as Array)[0]
	var vols1: Dictionary = p0.get("volatiles")
	if not bool(a1.get("prepared", false)) or int(d.get("hp")) != int(d.get("max_hp")):
		return "two_turn_move T1 did not charge cleanly: act=%s hp=%d/%d" % [str(a1), int(d.get("hp")), int(d.get("max_hp"))]
	if not vols1.has("two_turn_move") or not vols1.has("cond_19") or not bool(p0.call("is_semi_invulnerable")):
		return "two_turn_move T1 missing volatile/semi-invuln: vols=%s" % str(vols1.keys())
	if not p0.has_method("get_locked_move") or int(p0.call("get_locked_move")) != 19:
		return "two_turn_move T1 get_locked_move expected 19, got %s" % str(p0.call("get_locked_move") if p0.has_method("get_locked_move") else "missing")
	if bool((b.make_choices("switch 2", "move 1") as Dictionary).get("ok", true)):
		return "two_turn_move allowed switch while charging"
	var s2: Dictionary = b.make_choices("move 1", "move 1")
	var a2: Dictionary = (s2["action_order"] as Array)[0]
	var vols2: Dictionary = p0.get("volatiles")
	if int(a2.get("move_id", 0)) != 19 or bool(a2.get("prepared", false)) or int(d.get("hp")) >= int(d.get("max_hp")):
		return "two_turn_move T2 did not force #19 hit: act=%s hp=%d/%d" % [str(a2), int(d.get("hp")), int(d.get("max_hp"))]
	if vols2.has("two_turn_move") or vols2.has("cond_19") or bool(p0.call("is_semi_invulnerable")):
		return "two_turn_move T2 left volatiles behind: %s" % str(vols2.keys())
	var mslots: Array = p0.get("moves")
	if int((mslots[0] as Dictionary).get("pp", -1)) != 40 or int((mslots[1] as Dictionary).get("pp", -1)) != 14:
		return "two_turn_move PP mismatch: %s" % str(mslots)
	return ""


func _case_must_recharge_spends_no_pp() -> String:
	# Showdown data/conditions.ts:364-378: recharge turn records cant must_recharge and spends 0 PP.
	_species_overrides = {
		9901: {"hp": 200, "spe": 110, "types": ["normal"]},
		9902: {"hp": 255, "spe": 70, "types": ["normal"]},
	}
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9901, "level": 50, "moves": [9501, 63]}, {"dex": 9901, "level": 50, "moves": [9501]}],
		[{"dex": 9902, "level": 50, "moves": [9501]}]
	)
	var p0: Object = b.sides[0].active_battler()
	b.make_choices("move 2", "move 1")
	if not (p0.get("volatiles") as Dictionary).has("must_recharge"):
		return "must_recharge volatile missing after #63 hit"
	if not p0.has_method("get_locked_move") or str(p0.call("get_locked_move")) != "recharge":
		return "must_recharge get_locked_move expected 'recharge'"
	if bool((b.make_choices("switch 2", "move 1") as Dictionary).get("ok", true)):
		return "must_recharge allowed switch on recharge turn"
	var s2: Dictionary = b.make_choices("move 1", "move 1")
	var a0: Dictionary = (s2["action_order"] as Array)[0]
	if str(a0.get("kind", "")) != "cant" or str(a0.get("volatile", "")) != "must_recharge":
		return "must_recharge T2 expected cant must_recharge, got %s" % str(a0)
	if (p0.get("volatiles") as Dictionary).has("must_recharge"):
		return "must_recharge not cleared after recharge turn"
	var mslots: Array = p0.get("moves")
	if int((mslots[0] as Dictionary).get("pp", -1)) != 40 or int((mslots[1] as Dictionary).get("pp", -1)) != 4:
		return "must_recharge spent PP on recharge turn: %s" % str(mslots)
	return ""


func _case_f126_zero_speed_stat() -> String:
	# F126 (sim/pokemon.ts:596-639): stored Spe 7 at stage -6 paralyzed -> floor(7/4)=1 -> par 50% -> 0.
	_species_overrides = {9901: {"spe": 80}, 9902: {"spe": 80}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 1, "moves": [9501]}], [{"dex": 9902, "level": 1, "moves": [9501]}])
	var p0: Object = b.sides[0].active_battler()
	p0.stored_stats["spe"] = 7
	p0.boosts["spe"] = -6
	p0.call("set_status", StatsRef.STATUS_PAR)
	var spe: int = int(p0.call("get_stat", "spe"))
	if spe != 0:
		return "stored spe=7 stage=-6 par get_stat('spe') got=%d exp=0" % spe
	return ""


func _case_f126_m360_m486_zero_speed() -> String:
	# F126 (data/moves.ts:8054-8059 #360, :4593-4598 #486): !isFinite guards return BP 1 (#360) & 40 (#486) at Spe 0.
	_species_overrides = {9901: {"spe": 80}, 9902: {"spe": 100}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 1, "moves": [360]}], [{"dex": 9902, "level": 50, "moves": [486]}])
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	p0.stored_stats["spe"] = 7
	p0.boosts["spe"] = -6
	p0.call("set_status", StatsRef.STATUS_PAR)
	var m360: Dictionary = b.lookup_move(360)
	var m486: Dictionary = b.lookup_move(486)
	var cb360: Callable = b.event_core.get_callback(m360, "basePowerCallback")
	var cb486: Callable = b.event_core.get_callback(m486, "basePowerCallback")
	var bp360: int = int(cb360.call(b, p0, p1, m360))
	var bp486: int = int(cb486.call(b, p1, p0, m486))
	if bp360 != 1 or bp486 != 40:
		return "Spe=0 BP mismatch: #360 got=%d (exp 1), #486 got=%d (exp 40)" % [bp360, bp486]
	return ""


func run_test() -> bool:
	var cases := [
		["weight_bands_and_ratios", Callable(self, "_case_weight_bands_and_ratios")],
		["hp_bands_175_179", Callable(self, "_case_hp_bands_175_179")],
		["move237_four_iv_sets", Callable(self, "_case_move237_four_iv_sets")],
		["locked_move_confusion_2_and_3_turns", Callable(self, "_case_locked_move_confusion_2_and_3_turns")],
		["two_turn_move_forces_choice", Callable(self, "_case_two_turn_move_forces_choice")],
		["must_recharge_spends_no_pp", Callable(self, "_case_must_recharge_spends_no_pp")],
		["f126_zero_speed_stat", Callable(self, "_case_f126_zero_speed_stat")],
		["f126_m360_m486_zero_speed", Callable(self, "_case_f126_m360_m486_zero_speed")],
	]
	var all_ok := true
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_moves_batch_a_test [%s]: %s" % [pair[0], err])
			all_ok = false
	return all_ok
