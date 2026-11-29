extends Node

# Unit tests for Slice 3c hazards, grounding, stall, and overflowed turn count
# (Item 103), verified on pokemon-showdown@0.11.11 data/moves.ts,
# data/mods/gen8/moves.ts, data/conditions.ts, sim/battle.ts, sim/pokemon.ts.
# Self-contained synthetic species/moves so CI runs without local cache.

const EventCoreRef := preload("res://battle/event_core.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const SYNTH_SPECIES := {
	292: {"hp": 1, "spe": 40, "types": ["bug", "ghost"]},
	9810: {"hp": 100, "spe": 120, "types": ["normal"]},
	9811: {"hp": 100, "spe": 110, "types": ["normal"]},
	9812: {"hp": 100, "spe": 80, "types": ["normal"]},
	9813: {"hp": 100, "spe": 70, "types": ["normal"]},
	9823: {"hp": 15, "spe": 50, "types": ["normal"]},
	9824: {"hp": 20, "spe": 50, "types": ["normal"]},
	9825: {"hp": 25, "spe": 50, "types": ["normal"]},
	9848: {"hp": 140, "spe": 50, "types": ["normal"]},
	9850: {"hp": 100, "spe": 50, "types": ["steel", "ground"]},
	9851: {"hp": 100, "spe": 50, "types": ["fighting"]},
	9852: {"hp": 100, "spe": 50, "types": ["normal"]},
	9853: {"hp": 100, "spe": 50, "types": ["fire"]},
	9854: {"hp": 100, "spe": 50, "types": ["fire", "flying"]},
	9860: {"hp": 25, "spe": 50, "types": ["steel", "ground"]},
	9861: {"hp": 25, "spe": 50, "types": ["fighting"]},
	9862: {"hp": 25, "spe": 50, "types": ["normal"]},
	9863: {"hp": 25, "spe": 50, "types": ["fire"]},
	9864: {"hp": 25, "spe": 50, "types": ["fire", "flying"]},
	9870: {"hp": 100, "spe": 90, "types": ["normal", "flying"]},
	9871: {"hp": 100, "spe": 90, "types": ["ground"]},
	9872: {"hp": 100, "spe": 90, "types": ["poison"]},
}


func _synth_species(dex: int) -> Dictionary:
	var cfg: Dictionary = SYNTH_SPECIES.get(dex, {"hp": 100, "spe": 80, "types": ["normal"]})
	return {
		"dex": dex,
		"base_stats": {"hp": int(cfg["hp"]), "atk": 90, "def": 80, "spa": 80, "spd": 80, "spe": int(cfg["spe"])},
		"types": cfg["types"],
		"weight_hg": 200,
	}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		191:
			return {"id": 191, "effect_type": "Move", "type": "ground", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foeSide", "side_condition": "cond_191", "flags": [], "meta": {"crit_rate": 0}}
		390:
			return {"id": 390, "effect_type": "Move", "type": "poison", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foeSide", "side_condition": "cond_390", "flags": [], "meta": {"crit_rate": 0}}
		446:
			return {"id": 446, "effect_type": "Move", "type": "rock", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foeSide", "side_condition": "cond_446", "flags": [], "meta": {"crit_rate": 0}}
		564:
			return {"id": 564, "effect_type": "Move", "type": "bug", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foeSide", "side_condition": "cond_564", "flags": [], "meta": {"crit_rate": 0}}
		_:
			return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle(pol: Dictionary = {}) -> RefCounted:
	var p := {"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "stall": "always"}
	for k in pol.keys(): p[k] = pol[k]
	return BattleStateRef.new(BattleRandomRef.create_policy(p), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _make_seq_battle(draws: Array, tie_pref: int = 0) -> RefCounted:
	return BattleStateRef.new(BattleRandomRef.create_sequence(draws, tie_pref), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _case_hazard191_damage_table() -> String:
	# Showdown data/moves.ts:17517-17518: [0, 3, 4, 6][layers] * maxhp / 24, floored, min 1.
	var z := [0, 0, 0, 0, 0, 0]
	var rows := [
		[292, 50, 1, [1, 1, 1]],
		[9823, 10, 23, [2, 3, 5]],
		[9824, 10, 24, [3, 4, 6]],
		[9825, 10, 25, [3, 4, 6]],
		[9848, 10, 48, [6, 8, 12]],
	]
	for layers in [1, 2, 3]:
		for row in rows:
			var b := _make_battle()
			b.setup_sides(
				[{"dex": 9810, "level": 50, "ivs": z, "evs": z, "moves": [191, 9501]}],
				[{"dex": 9812, "level": 50, "ivs": z, "evs": z, "moves": [9501]}, {"dex": row[0], "level": row[1], "ivs": z, "evs": z, "moves": [9501]}]
			)
			for _i in range(layers):
				b.make_choices("move 1", "move 1")
			if layers == 3 and int(row[2]) == 48:
				var snap4: Dictionary = b.make_choices("move 1", "move 1")
				var a0: Dictionary = (snap4["action_order"] as Array)[0]
				if not bool(a0.get("failed", false)):
					return "#191 4th layer should fail: %s" % str(a0)
			b.make_choices("move 2", "switch 2")
			var sw: Object = b.sides[1].active_battler()
			var mhp: int = int(sw.get("max_hp"))
			if mhp != int(row[2]):
				return "#191 max_hp mismatch dex=%d got=%d exp=%d" % [row[0], mhp, row[2]]
			var dealt: int = mhp - int(sw.get("hp"))
			var exp: int = int((row[3] as Array)[layers - 1])
			if dealt != exp:
				return "#191 layers=%d max_hp=%d got=%d exp=%d" % [layers, mhp, dealt, exp]
	return ""


func _case_hazard446_damage_by_typemod() -> String:
	# Showdown data/moves.ts:17825-17826: maxhp * 2^typeMod / 8 for typeMod -2..+2.
	var z := [0, 0, 0, 0, 0, 0]
	var cases := [
		[9850, 50, 160, -2, 5],
		[9851, 50, 160, -1, 10],
		[9852, 50, 160, 0, 20],
		[9853, 50, 160, 1, 40],
		[9854, 50, 160, 2, 80],
		[9860, 10, 25, -2, 1],
		[9861, 10, 25, -1, 1],
		[9862, 10, 25, 0, 3],
		[9863, 10, 25, 1, 6],
		[9864, 10, 25, 2, 12],
	]
	for tc in cases:
		var b := _make_battle()
		b.setup_sides(
			[{"dex": 9810, "level": 50, "ivs": z, "evs": z, "moves": [446, 9501]}],
			[{"dex": 9812, "level": 50, "ivs": z, "evs": z, "moves": [9501]}, {"dex": tc[0], "level": tc[1], "ivs": z, "evs": z, "moves": [9501]}]
		)
		b.make_choices("move 1", "move 1")
		b.make_choices("move 2", "switch 2")
		var sw: Object = b.sides[1].active_battler()
		var mhp: int = int(sw.get("max_hp"))
		if mhp != int(tc[2]):
			return "#446 max_hp mismatch dex=%d got=%d exp=%d" % [tc[0], mhp, tc[2]]
		var dealt: int = mhp - int(sw.get("hp"))
		if dealt != int(tc[4]):
			return "#446 typeMod=%d max_hp=%d got=%d exp=%d" % [tc[3], mhp, dealt, tc[4]]
	return ""


func _case_stall_counter_and_failed_roll() -> String:
	# Showdown data/conditions.ts:439-462: counter 3->9->27->81->243->729->729; failed roll deletes stall.
	var rng_scr: GDScript = BattleRandomRef
	if str(rng_scr.get_script_constant_map().get("DRAW_STALL", "")) != "stall":
		return "missing BattleRandom.DRAW_STALL == 'stall'"
	var b := _make_seq_battle([
		{"d": "stall", "num": 1, "den": 3, "v": true},
		{"d": "stall", "num": 1, "den": 729, "v": false},
	])
	b.setup_sides([{"dex": 9810, "level": 50, "moves": [9501]}], [{"dex": 9812, "level": 50, "moves": [9501]}])
	var p0: Object = b.sides[0].active_battler()
	var got_counters: Array[int] = []
	for i in range(7):
		p0.call("add_volatile", "stall", p0)
		var vols: Dictionary = p0.get("volatiles")
		if not vols.has("stall"):
			return "stall volatile missing at step %d" % i
		var st: Dictionary = vols["stall"]
		got_counters.append(int(st.get("counter", -1)))
		if int(st.get("duration", -1)) != 2:
			return "stall duration expected 2 at step %d, got %s" % [i, str(st)]
		if i == 0:
			var pass_res: Variant = b.event_core.run_event(b, "StallMove", p0)
			if not (pass_res is bool and bool(pass_res)) or not (p0.get("volatiles") as Dictionary).has("stall"):
				return "passing StallMove at 1/3 failed: res=%s" % str(pass_res)
	var exp_counters: Array[int] = [3, 9, 27, 81, 243, 729, 729]
	if got_counters != exp_counters:
		return "stall counters got=%s exp=%s" % [str(got_counters), str(exp_counters)]
	var fail_res: Variant = b.event_core.run_event(b, "StallMove", p0)
	if not (fail_res is bool and not bool(fail_res)):
		return "failed StallMove at 1/729 expected false, got %s" % str(fail_res)
	if (p0.get("volatiles") as Dictionary).has("stall"):
		return "failed StallMove did not remove stall volatile"
	if not b.rng.unforced_draws.is_empty() or not (b.rng.leftover_draws() as Array).is_empty():
		return "stall sequence draws mismatch unforced=%s leftover=%s" % [str(b.rng.unforced_draws), str(b.rng.leftover_draws())]
	return ""


func _case_overflowed_turn_count() -> String:
	# Showdown sim/battle.ts:3315-3317 + sim/dex.ts:392: trunc(turn - 1, 8) in Gen 8.
	var b := _make_battle()
	if not b.has_method("get_overflowed_turn_count"):
		return "missing BattleState.get_overflowed_turn_count"
	for pair in [[1, 0], [256, 255], [257, 0]]:
		b.turn = int(pair[0])
		var got: int = int(b.call("get_overflowed_turn_count"))
		if got != int(pair[1]):
			return "get_overflowed_turn_count(turn=%d) got=%d exp=%d" % [pair[0], got, pair[1]]
	return ""


func _case_is_grounded_and_ground_immunity() -> String:
	# Showdown sim/pokemon.ts:2153-2165 & :2242-2273.
	var b := _make_battle()
	b.setup_sides(
		[
			{"dex": 9870, "level": 50, "moves": [9501]},
			{"dex": 9871, "level": 50, "moves": [9501]},
			{"dex": 9872, "level": 50, "ability_id": 26, "moves": [9501]},
		],
		[{"dex": 9812, "level": 50, "moves": [9501]}]
	)
	var flying: Object = b.sides[0].pokemon[0]
	var ground: Object = b.sides[0].pokemon[1]
	var lev: Object = b.sides[0].pokemon[2]
	if not flying.has_method("is_grounded"):
		return "missing BattlerState.is_grounded"
	var f0: Variant = flying.call("is_grounded", false)
	var f1: Variant = flying.call("is_grounded", true)
	var g0: Variant = ground.call("is_grounded", false)
	var g1: Variant = ground.call("is_grounded", true)
	if not (f0 is bool and not bool(f0)) or not (f1 is bool and bool(f1)):
		return "Flying is_grounded got (%s, %s), exp (false, true)" % [str(f0), str(f1)]
	if not (g0 is bool and bool(g0)) or not (g1 is bool and bool(g1)):
		return "Ground is_grounded got (%s, %s), exp (true, true)" % [str(g0), str(g1)]
	if bool(flying.call("run_immunity", {"type": "ground"})) or not bool(ground.call("run_immunity", {"type": "ground"})):
		return "run_immunity Ground mismatch for Flying/Ground"
	lev.set("is_active", true)
	var l0: Variant = lev.call("is_grounded", false)
	var l1: Variant = lev.call("is_grounded", true)
	if l0 != null or l1 != null:
		return "Ability #26 is_grounded got (%s, %s), exp (null, null)" % [str(l0), str(l1)]
	var rec := {"side": 1, "kind": "move", "move_id": 89, "hit": true, "crit": false, "immune": false}
	b.record_action(rec)
	if bool(lev.call("run_immunity", {"type": "ground"}, true)) or not bool(rec.get("immune", false)) or int(rec.get("immune_ability", 0)) != 26:
		return "Ability #26 run_immunity Ground record mismatch: %s" % str(rec)
	return ""


func _case_hazard564_gen8_source_after_setter_switches() -> String:
	# Showdown data/mods/gen8/moves.ts:643-652 vs base data/moves.ts:17946:
	# Gen 8 passes effectState.source (original setter), not foe.active[0].
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9810, "level": 50, "moves": [564, 9501]}, {"dex": 9811, "level": 50, "moves": [9501]}],
		[{"dex": 9812, "level": 50, "moves": [9501]}, {"dex": 9813, "level": 50, "ability_id": 9960, "moves": [9501]}]
	)
	var setter_a: Object = b.sides[0].pokemon[0]
	var seen_sources: Array = []
	b.event_core.register_effect("ability:9960", {
		"id": "ability:9960",
		"callbacks": {
			"onTryBoost": func(ctx):
				seen_sources.append(ctx["source"])
				return EventCoreRef.NO_CHANGE,
		},
	})
	b.make_choices("move 1", "move 1")
	b.make_choices("switch 2", "move 1")
	b.make_choices("move 1", "switch 2")
	var sw: Object = b.sides[1].active_battler()
	if int((sw.get("boosts") as Dictionary).get("spe", 0)) != -1:
		return "#564 did not apply spe -1: %s" % str(sw.get("boosts"))
	if seen_sources.size() != 1 or seen_sources[0] != setter_a:
		return "#564 Gen 8 source mismatch: got=%s exp=setter_a(%s)" % [str(seen_sources), str(setter_a)]
	return ""


func _case_hazard_switchin_effect_order() -> String:
	# Showdown sim/battle.ts:994-996 & §6.10: SwitchIn sorts hazards by effect_order with zero tie draws.
	# Poison mon at 1 HP: #390 first absorbs #390 before #446 faints it; #446 first faints before #390 runs.
	for order in [[390, 446, false], [446, 390, true]]:
		var b := _make_seq_battle([])
		b.setup_sides(
			[{"dex": 9810, "level": 50, "moves": [order[0], order[1], 9501]}],
			[
				{"dex": 9812, "level": 50, "moves": [9501]},
				{"dex": 9872, "level": 50, "start_hp": 1, "moves": [9501]},
				{"dex": 9813, "level": 50, "moves": [9501]},
			]
		)
		b.make_choices("move 1", "move 1")
		b.make_choices("move 2", "move 1")
		b.make_choices("move 3", "switch 2")
		if not b.rng.unforced_draws.is_empty():
			return "hazard order %d->%d triggered unexpected tie draw(s): %s" % [order[0], order[1], str(b.rng.unforced_draws)]
		var has_390: bool = (b.sides[1].side_conditions as Dictionary).has("cond_390")
		var has_446: bool = (b.sides[1].side_conditions as Dictionary).has("cond_446")
		if not has_446 or has_390 != bool(order[2]):
			return "hazard order %d->%d expected cond_390=%s cond_446=true, got side_conditions=%s" % [order[0], order[1], str(order[2]), str(b.sides[1].side_conditions.keys())]
	return ""


func run_test() -> bool:
	var cases := [
		["hazard191_damage_table", Callable(self, "_case_hazard191_damage_table")],
		["hazard446_damage_by_typemod", Callable(self, "_case_hazard446_damage_by_typemod")],
		["stall_counter_and_failed_roll", Callable(self, "_case_stall_counter_and_failed_roll")],
		["overflowed_turn_count", Callable(self, "_case_overflowed_turn_count")],
		["is_grounded_and_ground_immunity", Callable(self, "_case_is_grounded_and_ground_immunity")],
		["hazard564_gen8_source_after_setter_switches", Callable(self, "_case_hazard564_gen8_source_after_setter_switches")],
		["hazard_switchin_effect_order", Callable(self, "_case_hazard_switchin_effect_order")],
	]
	var all_ok := true
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_side_test [%s]: %s" % [pair[0], err])
			all_ok = false
	return all_ok
