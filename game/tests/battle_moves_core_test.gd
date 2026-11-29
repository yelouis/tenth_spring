extends Node

# Unit tests for Slice 3a move pipeline & faint queue (Item 101), verified on
# pokemon-showdown@0.11.11 sim/battle-actions.ts, sim/battle.ts, sim/pokemon.ts.
# Self-contained synthetic species/moves so CI runs without local cache.

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const BATTLE_ACTIONS_PATH: String = "res://battle/battle_actions.gd"

const SYNTH_HP_BASE := {292: 1, 9815: 45, 9817: 70, 9818: 85, 9833: 55, 9834: 60, 9800: 40, 9801: 41, 9810: 140}


func _load_actions() -> GDScript:
	return (load(BATTLE_ACTIONS_PATH) as GDScript) if ResourceLoader.exists(BATTLE_ACTIONS_PATH) else null


func _synth_species(dex: int) -> Dictionary:
	var hp_b: int = int(SYNTH_HP_BASE.get(dex, 140))
	var spe_b: int = 40 if (dex == 292 or dex == 9899) else (130 if dex == 9810 else 120)
	var types: Array = ["bug", "ghost"] if dex == 292 else ["normal"]
	return {"dex": dex, "base_stats": {"hp": hp_b, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": spe_b}, "types": types, "weight_hg": 200}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		9601:
			return {"id": 9601, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "heal": [1, 2], "ignore_immunity": true, "flags": [], "meta": {"crit_rate": 0}}
		9602:
			return {"id": 9602, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "self", "boosts": {"atk": 2}, "ignore_immunity": true, "flags": [], "meta": {"crit_rate": 0}}
		9603:
			return {"id": 9603, "effect_type": "Move", "type": "normal", "damage_class": "special", "power": 40, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "secondaries": [{"chance": 100, "status": StatsRef.STATUS_BRN}, {"chance": 100, "boosts": {"spd": -1}}], "flags": [], "meta": {"crit_rate": 0}}
		53:
			return {"id": 53, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 40, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "secondaries": [{"chance": 10, "status": StatsRef.STATUS_BRN}], "flags": [], "meta": {"crit_rate": 0}}
		_:
			return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle(pol: Dictionary = {}) -> RefCounted:
	var p := {"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "sleep_turns": 3, "paralysis": "never", "thaw": "never", "confusion_turns": 3, "confusion_self_hit": "never", "secondary": 0, "multihit": 2}
	for k in pol.keys(): p[k] = pol[k]
	return BattleStateRef.new(BattleRandomRef.create_policy(p), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _case_rounding_recoil_drain_heal_struggle() -> String:
	var act := _load_actions()
	if act == null or not act.has_method("apply_recoil_damage"):
		return "missing res://battle/battle_actions.gd"
	var b := _make_battle()
	if not b.has_method("heal") or not b.has_method("direct_damage"):
		return "missing BattleState.heal or direct_damage"
	var z := [0, 0, 0, 0, 0, 0]
	b.setup_sides([{"dex": 9810, "level": 50, "ivs": z, "evs": z, "moves": [9601]}], [{"dex": 9899, "level": 50, "ivs": z, "evs": z, "moves": [9501]}])
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()

	# 1. Recoil clampIntRange(round(damage * n / d), 1) (:1384)
	for rc in [
		[[1, 4], [1, 2, 3, 5, 6, 7, 10, 33], [1, 1, 1, 1, 2, 2, 3, 8]],
		[[33, 100], [1, 2, 5, 15, 33, 100], [1, 1, 2, 5, 11, 33]],
	]:
		var mv := {"id": 38, "effect_type": "Move", "recoil": rc[0]}
		var got: Array[int] = []
		for d in (rc[1] as Array):
			p0.hp = p0.max_hp
			act.call("apply_recoil_damage", b, int(d), mv, p0)
			got.append(int(p0.max_hp) - int(p0.hp))
		if got != rc[2]: return "recoil %s got=%s exp=%s" % [str(rc[0]), str(got), str(rc[2])]

	# 2. Drain round(damage * n / d) inside spread_damage (sim/battle.ts:2168) + full-HP cap
	for dc in [
		[[1, 2], [1, 2, 3, 5, 7, 15, 33], [1, 1, 2, 3, 4, 8, 17]],
		[[3, 4], [1, 2, 3, 4, 5, 10], [1, 2, 2, 3, 4, 8]],
	]:
		var mv := {"id": 202, "effect_type": "Move", "drain": dc[0]}
		var got: Array[int] = []
		for d in (dc[1] as Array):
			p0.hp = 10; p1.hp = p1.max_hp
			b.spread_damage([int(d)], [p1], p0, mv)
			got.append(int(p0.hp) - 10)
		if got != dc[2]: return "drain %s got=%s exp=%s" % [str(dc[0]), str(got), str(dc[2])]
	p0.hp = p0.max_hp; p1.hp = p1.max_hp
	b.spread_damage([20], [p1], p0, {"id": 202, "effect_type": "Move", "drain": [1, 2]})
	if int(p0.hp) != int(p0.max_hp): return "drain overhealed"

	# 3. Heal round(baseMaxhp * n / d) (:1209-1210) + full-HP fails
	for hc in [[9815, 3, 15, 8], [9833, 11, 33, 17], [9800, 50, 100, 50], [9801, 50, 101, 51]]:
		var bh := _make_battle()
		bh.setup_sides([{"dex": hc[0], "level": hc[1], "ivs": z, "evs": z, "start_hp": 1, "moves": [9601]}], [{"dex": 9899, "level": 50, "ivs": z, "evs": z, "moves": [9501]}])
		var hm: Object = bh.sides[0].active_battler()
		if int(hm.max_hp) != int(hc[2]): return "heal max_hp mismatch dex=%d" % hc[0]
		bh.run_turn("move 1", "pass")
		if int(hm.hp) - 1 != int(hc[3]): return "heal max_hp=%d got=%d exp=%d" % [hc[2], int(hm.hp) - 1, hc[3]]
	var bh_full := _make_battle()
	bh_full.setup_sides([{"dex": 9800, "level": 50, "ivs": z, "evs": z, "moves": [9601]}], [{"dex": 9899, "level": 50, "ivs": z, "evs": z, "moves": [9501]}])
	var acts_full: Array = bh_full.run_turn("move 1", "pass").get("action_order", [])
	if acts_full.is_empty() or not bool((acts_full[0] as Dictionary).get("failed", false)):
		return "heal at full HP did not set failed=true: %s" % str(acts_full)

	# 4. #165 recoil clampIntRange(round(baseMaxhp / 4), 1) via direct_damage (no Damage event)
	var smv := {"id": 165, "effect_type": "Move", "struggle_recoil": true}
	for sc in [[292, 50, 1, 1], [9815, 3, 15, 4], [9817, 3, 17, 4], [9818, 3, 18, 5], [9833, 11, 33, 8], [9834, 11, 34, 9], [9800, 50, 100, 25], [9801, 50, 101, 25]]:
		var bs := _make_battle()
		var ev_hits: Array[int] = [0]
		bs.setup_sides([{"dex": sc[0], "level": sc[1], "ivs": z, "evs": z, "ability_id": 9901, "moves": [9501]}], [{"dex": 9899, "level": 50, "ivs": z, "evs": z, "moves": [9501]}])
		bs.event_core.register_effect("ability:9901", {"id": "ability:9901", "callbacks": {"onDamage": func(_c): ev_hits[0] += 1; return 0}})
		var sm: Object = bs.sides[0].active_battler()
		if int(sm.max_hp) != int(sc[2]): return "#165 max_hp mismatch dex=%d" % sc[0]
		act.call("apply_recoil_damage", bs, 10, smv, sm)
		if int(sm.max_hp) - int(sm.hp) != int(sc[3]) or ev_hits[0] != 0:
			return "#165 recoil max_hp=%d got=%d exp=%d ev=%d" % [sc[2], int(sm.max_hp) - int(sm.hp), sc[3], ev_hits[0]]
	return ""


func _case_multihit_table_weights() -> String:
	var act := _load_actions()
	if act == null: return "missing res://battle/battle_actions.gd"
	var tbl_val: Variant = act.get("MULTIHIT_2_5_TABLE")
	if not (tbl_val is Array): return "missing BattleActions.MULTIHIT_2_5_TABLE"
	var tbl: Array = tbl_val
	var expected: Array[int] = [2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 5, 5, 5]
	if tbl.size() != 20: return "MULTIHIT_2_5_TABLE len got=%d exp=20" % tbl.size()
	var counts := {2: 0, 3: 0, 4: 0, 5: 0}
	for i in range(20):
		var v: int = int(tbl[i])
		if v != expected[i]: return "MULTIHIT_2_5_TABLE[%d] got=%d exp=%d" % [i, v, expected[i]]
		counts[v] = int(counts[v]) + 1
	if counts[2] != 7 or counts[3] != 7 or counts[4] != 3 or counts[5] != 3:
		return "MULTIHIT_2_5_TABLE weights got=%s" % str(counts)
	var pol := BattleRandomRef.create_policy({"multihit": 4})
	if not pol.has_method("sample"): return "missing BattleRandom.sample"
	if int(pol.call("sample", BattleRandomRef.DRAW_MULTIHIT, tbl)) != 4 or not pol.unforced_draws.is_empty():
		return "BattleRandom.sample policy failed"
	var seeded := BattleRandomRef.create_seeded(12345)
	var hist := {2: 0, 3: 0, 4: 0, 5: 0}
	for _i in range(2000):
		var s: int = int(seeded.call("sample", BattleRandomRef.DRAW_MULTIHIT, tbl))
		if not hist.has(s): return "sample out-of-table %d" % s
		hist[s] = int(hist[s]) + 1
	if hist[2] < 550 or hist[3] < 550 or hist[4] < 200 or hist[5] < 200:
		return "sample seeded weights skewed: %s" % str(hist)
	return ""


func _case_check_win_last_fainted_wins() -> String:
	for order_case in [[1, 0, 0], [0, 1, 1]]:
		var b := _make_battle()
		if not b.has_method("faint_messages") or not b.has_method("check_win"):
			return "missing BattleState.faint_messages or check_win"
		b.setup_sides([{"dex": 9810, "level": 50, "moves": [9501]}], [{"dex": 9899, "level": 50, "moves": [9501]}])
		var mons := [b.sides[0].active_battler(), b.sides[1].active_battler()]
		if not (mons[0] as Object).has_method("faint"): return "missing BattlerState.faint"
		(mons[order_case[0]] as Object).call("faint", mons[0], {"id": 38})
		(mons[order_case[1]] as Object).call("faint", mons[0], {"id": "recoil"})
		b.call("faint_messages")
		var recs: Array = b.get("_turn_action_records")
		if not b.ended or int(b.winner) != int(order_case[2]):
			return "check_win %s got ended=%s winner=%d" % [str(order_case), str(b.ended), int(b.winner)]
		if recs.size() != 2 or str(recs[0].get("kind", "")) != "faint" or int(recs[0].get("side", -1)) != int(order_case[0]) \
			or str(recs[1].get("kind", "")) != "faint" or int(recs[1].get("side", -1)) != int(order_case[1]):
			return "check_win faint order mismatch: %s" % str(recs)
	return ""


func _cr_tag(v: Variant) -> String:
	if v == null or (v is String and str(v) == EventCoreRef.NO_CHANGE): return "undef"
	if v is String and (str(v) == "" or str(v) == EventCoreRef.NOT_FAIL): return "NOT_FAIL"
	if v is String and str(v) == EventCoreRef.NULL: return "NULL"
	if v is bool: return "true" if bool(v) else "false"
	return str(int(v)) if (v is int or v is float) else ("other:%s" % str(v))


func _case_combine_results_table() -> String:
	var act := _load_actions()
	if act == null or not act.has_method("combine_results"):
		return "missing res://battle/battle_actions.gd"
	var vals: Array = [null, EventCoreRef.NOT_FAIL, EventCoreRef.NULL, false, true, 0, 5]
	var labels: Array[String] = ["undef", "NOT_FAIL", "NULL", "false", "true", "0", "5"]
	var expected: Array = [
		["undef", "NOT_FAIL", "NULL", "false", "true", "0", "5"],
		["NOT_FAIL", "NOT_FAIL", "NULL", "false", "true", "0", "5"],
		["NULL", "NULL", "NULL", "false", "true", "0", "5"],
		["false", "false", "false", "false", "true", "0", "5"],
		["true", "true", "true", "true", "true", "0", "5"],
		["0", "0", "0", "0", "0", "0", "5"],
		["5", "5", "5", "5", "5", "5", "10"],
	]
	for i in range(vals.size()):
		for j in range(vals.size()):
			var got_t: String = _cr_tag(act.call("combine_results", vals[i], vals[j]))
			if got_t != str((expected[i] as Array)[j]):
				return "combine_results(%s, %s) got=%s exp=%s" % [labels[i], labels[j], got_t, str((expected[i] as Array)[j])]
	return ""


func _case_boost_clamp_plus6_minus6_fail() -> String:
	var b := _make_battle()
	if not b.has_method("boost"): return "missing BattleState.boost"
	b.setup_sides([{"dex": 9810, "level": 50, "stages": [5, -5, 0, 0, 0, 0, 0], "moves": [9602]}], [{"dex": 9899, "level": 50, "moves": [9501]}])
	var p0: Object = b.sides[0].active_battler()
	if not p0.has_method("boost_by"): return "missing BattlerState.boost_by"
	var mv := {"id": 9602, "effect_type": "Move"}
	for bc in [["atk", 2, 1, 6], ["def", -2, -1, -6]]:
		var stat: String = bc[0]
		var r1: Variant = b.call("boost", {stat: int(bc[1])}, p0, p0, mv)
		if not (r1 is bool and bool(r1)) or int(p0.boosts[stat]) != int(bc[3]):
			return "boost clamp %s failed: res=%s val=%d" % [stat, str(r1), int(p0.boosts[stat])]
		var r2: Variant = b.call("boost", {stat: int(bc[2])}, p0, p0, mv)
		if not EventCoreRef.is_empty_return(r2) or int(p0.boosts[stat]) != int(bc[3]) or int(p0.call("boost_by", {stat: int(bc[2])})) != 0:
			return "boost cap fail %s: res=%s val=%d" % [stat, str(r2), int(p0.boosts[stat])]
	return ""


func _case_secondaries_before_damaging_hit_order() -> String:
	var b := _make_battle({"secondary": 0})
	b.setup_sides([{"dex": 9810, "level": 50, "moves": [9603]}], [{"dex": 9899, "level": 50, "ability_id": 9910, "moves": [9501]}])
	var order: Array[String] = []
	b.event_core.register_effect("ability:9910", {
		"id": "ability:9910",
		"callbacks": {
			"onSetStatus": func(_c): order.append("sec_status"); return EventCoreRef.NO_CHANGE,
			"onTryBoost": func(_c): order.append("sec_boost"); return EventCoreRef.NO_CHANGE,
			"onDamagingHit": func(_c): order.append("damaging_hit"); return EventCoreRef.NO_CHANGE,
			"onAfterMoveSecondary": func(_c): order.append("after_move_secondary"); return EventCoreRef.NO_CHANGE,
		},
	})
	b.run_turn("move 1", "pass")
	var exp_order: Array[String] = ["sec_status", "sec_boost", "damaging_hit", "after_move_secondary"]
	if order != exp_order: return "event order got=%s exp=%s" % [str(order), str(exp_order)]

	var bf := _make_battle({"secondary": 0, "thaw": "never"})
	bf.setup_sides([{"dex": 9810, "level": 50, "moves": [53]}], [{"dex": 9899, "level": 50, "status": StatsRef.STATUS_FRZ, "moves": [9501]}])
	var end_st: int = int(bf.run_turn("move 1", "pass")["sides"][1]["active"]["status"])
	if end_st != StatsRef.STATUS_NONE: return "move #53 sec=0 on frozen target ended with status=%d (exp 0)" % end_st
	return ""


func run_test() -> bool:
	var cases := [
		["rounding_recoil_drain_heal_struggle", Callable(self, "_case_rounding_recoil_drain_heal_struggle")],
		["multihit_table_weights", Callable(self, "_case_multihit_table_weights")],
		["check_win_last_fainted_wins", Callable(self, "_case_check_win_last_fainted_wins")],
		["combine_results_table", Callable(self, "_case_combine_results_table")],
		["boost_clamp_plus6_minus6_fail", Callable(self, "_case_boost_clamp_plus6_minus6_fail")],
		["secondaries_before_damaging_hit_order", Callable(self, "_case_secondaries_before_damaging_hit_order")],
	]
	var all_ok := true
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_moves_core_test [%s]: %s" % [pair[0], err])
			all_ok = false
	return all_ok
