extends Node

# Unit tests for Slice 3b teams, switching, turn loop (F125), and partial trapping
# (Item 102), verified on pokemon-showdown@0.11.11 sim/battle.ts, sim/battle-actions.ts,
# sim/battle-queue.ts, sim/side.ts, sim/pokemon.ts, data/conditions.ts.
# Self-contained synthetic species/moves so CI runs without local cache.

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const SYNTH_SPECIES := {
	292: {"hp": 1, "spe": 40, "types": ["bug", "ghost"]},
	9810: {"hp": 140, "spe": 120, "types": ["normal"]},
	9811: {"hp": 140, "spe": 115, "types": ["normal"]},
	9812: {"hp": 140, "spe": 80, "types": ["normal"]},
	9815: {"hp": 45, "spe": 50, "types": ["normal"]},
	9816: {"hp": 60, "spe": 50, "types": ["normal"]},
	9833: {"hp": 55, "spe": 50, "types": ["normal"]},
	9840: {"hp": 100, "spe": 90, "types": ["ghost"]},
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
		9502:
			return {"id": 9502, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 50, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "self_switch": true, "flags": [], "meta": {"crit_rate": 0}}
		9503:
			return {"id": 9503, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "self": {"boosts": {"spe": -1}}, "flags": [], "meta": {"crit_rate": 0}}
		35:
			return {"id": 35, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 15, "accuracy": 90, "pp": 20, "priority": 0, "target": "normal", "volatile": "partially_trapped", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		_:
			return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle(pol: Dictionary = {}) -> RefCounted:
	var p := {"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "sleep_turns": 3, "paralysis": "never", "thaw": "never", "confusion_turns": 3, "confusion_self_hit": "never", "secondary": 0, "multihit": 2, "partial_trap_turns": 5, "switch_in": 0}
	for k in pol.keys(): p[k] = pol[k]
	return BattleStateRef.new(BattleRandomRef.create_policy(p), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _make_seq_battle(draws: Array, tie_pref: int = 0) -> RefCounted:
	var rng_scr: GDScript = BattleRandomRef
	if not rng_scr.get_script_method_list().any(func(m): return str(m.get("name", "")) == "create_sequence"):
		return null
	var rng: RefCounted = rng_scr.call("create_sequence", draws, tie_pref)
	return BattleStateRef.new(rng, AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _case_switch_request_and_empty_choice() -> String:
	var b := _make_battle()
	if not b.has_method("make_choices"):
		return "missing BattleState.make_choices"
	b.setup_sides(
		[{"dex": 9810, "level": 50, "moves": [9501, 9502]}, {"dex": 9812, "level": 50, "moves": [9501]}],
		[{"dex": 9811, "level": 50, "start_hp": 1, "moves": [9501]}, {"dex": 9812, "level": 50, "moves": [9501]}]
	)
	var s1: Dictionary = b.call("make_choices", "move 1", "move 1")
	var req: Dictionary = s1.get("request", {})
	if bool(s1.get("ended", true)) or int(s1.get("turn", -1)) != 1:
		return "after faint expected ended=false turn=1, got %s" % str(s1)
	if str(req.get("state", "")) != "switch" or req.get("force_switch", []) != [[], [true]]:
		return "switch request should list only side 1, got %s" % str(req)
	var s2: Dictionary = b.call("make_choices", "", "switch 2")
	if not bool(s2.get("ok", true)):
		return "waiting side '' refused: %s" % str(s2)
	var req2: Dictionary = s2.get("request", {})
	if int(s2.get("turn", -1)) != 2 or str(req2.get("state", "")) != "move" or req2.get("force_switch", []) != [[], []]:
		return "after replacement expected turn=2 move req, got turn=%s req=%s" % [str(s2.get("turn")), str(req2)]
	if int(s2["sides"][1]["active"]["dex"]) != 9812:
		return "side 1 active did not switch to 9812: %s" % str(s2["sides"][1]["active"])
	# Also verify self_switch requests only side 0 and accepts side 1 ''
	var s3: Dictionary = b.call("make_choices", "move 2", "move 1")
	var req3: Dictionary = s3.get("request", {})
	if str(req3.get("state", "")) != "switch" or req3.get("force_switch", []) != [[true], []]:
		return "self_switch request should list only side 0, got %s" % str(req3)
	var s4: Dictionary = b.call("make_choices", "switch 2", "")
	if not bool(s4.get("ok", true)) or int(s4.get("turn", -1)) != 3 or int(s4["sides"][0]["active"]["dex"]) != 9812:
		return "self_switch replacement failed: %s" % str(s4)
	return ""


func _case_refused_switches_mutate_nothing() -> String:
	var b := _make_battle()
	if not b.has_method("make_choices"):
		return "missing BattleState.make_choices"
	b.setup_sides(
		[{"dex": 9810, "level": 50, "moves": [9501]}, {"dex": 9811, "level": 50, "moves": [9501]}, {"dex": 9812, "level": 50, "moves": [9501]}],
		[{"dex": 9840, "level": 50, "moves": [9501]}, {"dex": 9812, "level": 50, "moves": [9501]}]
	)
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	if not p0.has_method("try_trap"):
		return "missing BattlerState.try_trap"
	# Ghost immunity to trapping (sim/pokemon.ts:1613-1618)
	if bool(p1.call("try_trap")) or bool(p1.get("trapped")):
		return "Ghost type should not be trappable"
	var fainted_mon: Object = b.sides[0].pokemon[2]
	fainted_mon.set("hp", 0)
	fainted_mon.set("fainted", true)
	var pre_turn: int = int(b.turn)
	var pre_hp0: int = int(p0.get("hp"))
	var pre_hp1: int = int(p1.get("hp"))
	var pre_pp0: int = int((p0.get("moves") as Array)[0]["pp"])
	var pre_order := [int(b.sides[0].pokemon[0].get("species_dex")), int(b.sides[0].pokemon[1].get("species_dex")), int(b.sides[0].pokemon[2].get("species_dex"))]

	for bad_choice in ["switch 1", "switch 3", "switch 4"]:
		var res: Dictionary = b.call("make_choices", bad_choice, "move 1")
		if bool(res.get("ok", true)) or str(res.get("error", "")).is_empty():
			return "expected refusal with reason for '%s', got %s" % [bad_choice, str(res)]
		if int(b.turn) != pre_turn or int(p0.get("hp")) != pre_hp0 or int(p1.get("hp")) != pre_hp1 or int((p0.get("moves") as Array)[0]["pp"]) != pre_pp0:
			return "refused '%s' mutated battle state" % bad_choice
		var cur_order := [int(b.sides[0].pokemon[0].get("species_dex")), int(b.sides[0].pokemon[1].get("species_dex")), int(b.sides[0].pokemon[2].get("species_dex"))]
		if cur_order != pre_order or not b.queue.is_empty():
			return "refused '%s' mutated team or queue" % bad_choice

	if not bool(p0.call("try_trap")) or not bool(p0.get("trapped")):
		return "Normal type try_trap failed"
	var trapped_res: Dictionary = b.call("make_choices", "switch 2", "move 1")
	if bool(trapped_res.get("ok", true)) or str(trapped_res.get("error", "")).is_empty():
		return "expected refusal when trapped, got %s" % str(trapped_res)
	if int(b.turn) != pre_turn or int(p0.get("hp")) != pre_hp0 or int(p1.get("hp")) != pre_hp1 or int(b.sides[0].pokemon[0].get("species_dex")) != 9810:
		return "refused trapped switch mutated state"
	return ""


func _case_team_order_after_two_switches() -> String:
	var b := _make_battle()
	if not b.has_method("make_choices"):
		return "missing BattleState.make_choices"
	b.setup_sides(
		[{"dex": 9810, "level": 50, "moves": [9501]}, {"dex": 9811, "level": 50, "moves": [9501]}, {"dex": 9812, "level": 50, "moves": [9501]}],
		[{"dex": 9812, "level": 50, "moves": [9501]}]
	)
	# Showdown: [9810@0, 9811@1, 9812@2] -> switch 2 -> [9811@0, 9810@1, 9812@2] -> switch 3 -> [9812@0, 9810@1, 9811@2]
	var s1: Dictionary = b.call("make_choices", "switch 2", "move 1")
	var t1: Array = s1["sides"][0].get("team", [])
	var o1: Array = t1.map(func(e): return int((e as Dictionary)["dex"]))
	var slots1: Array = (b.sides[0].pokemon as Array).map(func(p): return int((p as Object).get("slot")))
	if o1 != [9811, 9810, 9812] or slots1 != [0, 1, 2] or int(s1["sides"][0].get("active_slot", -1)) != 0:
		return "after switch 2 got team=%s slots=%s active_slot=%s" % [str(o1), str(slots1), str(s1["sides"][0].get("active_slot"))]
	var acts1: Array = s1.get("action_order", [])
	if acts1.size() < 2 or str((acts1[0] as Dictionary).get("kind", "")) != "switch" or str((acts1[1] as Dictionary).get("kind", "")) != "move":
		return "switch did not execute before move: %s" % str(acts1)

	var s2: Dictionary = b.call("make_choices", "switch 3", "move 1")
	var t2: Array = s2["sides"][0].get("team", [])
	var o2: Array = t2.map(func(e): return int((e as Dictionary)["dex"]))
	var slots2: Array = (b.sides[0].pokemon as Array).map(func(p): return int((p as Object).get("slot")))
	if o2 != [9812, 9810, 9811] or slots2 != [0, 1, 2] or int(s2["sides"][0].get("active_slot", -1)) != 0:
		return "after switch 3 got team=%s slots=%s active_slot=%s" % [str(o2), str(slots2), str(s2["sides"][0].get("active_slot"))]
	return ""


func _case_fresh_turn_queue_after_make_choices() -> String:
	var b := _make_battle()
	if not b.has_method("make_choices"):
		return "missing BattleState.make_choices"
	b.setup_sides(
		[{"dex": 9810, "level": 50, "ability_id": 9920, "moves": [9501]}],
		[{"dex": 9812, "level": 50, "moves": [9501]}, {"dex": 9811, "level": 50, "moves": [9501]}]
	)
	var seen_queues: Array = []
	b.event_core.register_effect("ability:9920", {
		"id": "ability:9920",
		"callbacks": {
			"onBeforeTurn": func(ctx):
				var items: Array[String] = ["beforeTurn"]
				for a in ctx["battle"].queue.list:
					var ch: String = str((a as Dictionary).get("choice", ""))
					if ch == "residual": items.append(ch)
					else: items.append("%s:%d" % [ch, int((a as Dictionary).get("side_idx", -1))])
				seen_queues.append(items)
				return EventCoreRef.NO_CHANGE,
		},
	})
	b.call("make_choices", "move 1", "move 1")
	b.call("make_choices", "move 1", "switch 2")
	var exp0: Array[String] = ["beforeTurn", "move:0", "move:1", "residual"]
	var exp1: Array[String] = ["beforeTurn", "switch:1", "move:0", "residual"]
	if seen_queues.size() != 2 or seen_queues[0] != exp0 or seen_queues[1] != exp1:
		return "fresh turn queues got=%s exp=[%s, %s]" % [str(seen_queues), str(exp0), str(exp1)]
	return ""


func _case_check_fainted_status_7_and_reset_on_switch_out() -> String:
	var stats_scr: GDScript = StatsRef
	var cmap: Dictionary = stats_scr.get_script_constant_map()
	var st_fnt: Variant = cmap.get("STATUS_FNT", null)
	if not (st_fnt is int) or int(st_fnt) != 7:
		return "missing or wrong StatsRef.STATUS_FNT (got %s, exp 7)" % str(st_fnt)
	var b := _make_battle()
	if not b.has_method("make_choices") or not b.has_method("check_fainted"):
		return "missing BattleState.make_choices or check_fainted"
	b.setup_sides(
		[{"dex": 9810, "level": 50, "moves": [9501]}],
		[{"dex": 9811, "level": 50, "start_hp": 1, "moves": [9501]}, {"dex": 9812, "level": 50, "moves": [9501]}]
	)
	var s1: Dictionary = b.call("make_choices", "move 1", "move 1")
	var fnt_mon: Object = b.sides[1].pokemon[0]
	if int(fnt_mon.get("status")) != 7 or not bool(fnt_mon.get("switch_flag")):
		return "check_fainted did not set status=7 and switch_flag=true (st=%d flag=%s)" % [int(fnt_mon.get("status")), str(fnt_mon.get("switch_flag"))]
	if int(s1["sides"][1]["active"]["status"]) != 7 or int(s1["sides"][1]["team"][0]["status"]) != 7:
		return "snapshot missing status=7 before switch: %s" % str(s1["sides"][1])
	var s2: Dictionary = b.call("make_choices", "", "switch 2")
	var benched_fnt: Object = b.sides[1].pokemon[1]
	if int(benched_fnt.get("status")) != 0 or not bool(benched_fnt.get("fainted")):
		return "switched-out fainted mon should have status=0 fainted=true (st=%d fnt=%s)" % [int(benched_fnt.get("status")), str(benched_fnt.get("fainted"))]
	if int(s2["sides"][1]["team"][1]["status"]) != 0:
		return "snapshot team[1] status not reset to 0: %s" % str(s2["sides"][1]["team"])
	return ""


func _case_partially_trapped_damage_rounding() -> String:
	var z := [0, 0, 0, 0, 0, 0]
	for tc in [[292, 50, 1, 1], [9815, 3, 15, 1], [9816, 3, 16, 2], [9833, 11, 33, 4]]:
		var b := _make_seq_battle([{"d": "partial_trap_turns", "v": 5}], 0)
		if b == null:
			return "missing BattleRandom.create_sequence"
		b.setup_sides(
			[{"dex": 9810, "level": 50, "ivs": z, "evs": z, "moves": [35]}],
			[{"dex": tc[0], "level": tc[1], "ivs": z, "evs": z, "moves": [9501]}, {"dex": 9812, "level": 50, "ivs": z, "evs": z, "moves": [9501]}]
		)
		var p0: Object = b.sides[0].active_battler()
		var tgt: Object = b.sides[1].active_battler()
		if int(tgt.get("max_hp")) != int(tc[2]):
			return "max_hp mismatch dex=%d got=%d exp=%d" % [tc[0], int(tgt.get("max_hp")), tc[2]]
		tgt.call("add_volatile", "partially_trapped", p0, _synth_move(35))
		var v_st: Dictionary = (tgt.get("volatiles") as Dictionary).get("partially_trapped", {})
		if int(v_st.get("duration", 0)) != 5:
			return "partially_trapped duration got=%d exp=5" % int(v_st.get("duration", 0))
		b.event_core.field_event(b, "Residual")
		var dealt: int = int(tc[2]) - int(tgt.get("hp"))
		if dealt != int(tc[3]):
			return "partially_trapped dmg max_hp=%d got=%d exp=%d" % [tc[2], dealt, tc[3]]
		if not b.rng.unforced_draws.is_empty() or not (b.rng.call("leftover_draws") as Array).is_empty():
			return "partially_trapped seq draws mismatch unforced=%s leftover=%s" % [str(b.rng.unforced_draws), str(b.rng.call("leftover_draws"))]
	return ""


func _case_before_turn_and_update_order_f125() -> String:
	var b := _make_battle()
	if not b.has_method("make_choices"):
		return "missing BattleState.make_choices"
	# Side 0 (base spe 120 -> 140) uses move 9503 (self spe -1 -> 93 < Side 1 base spe 115 -> 135).
	# Verified on Showdown 0.11.11: Update flips from 0->1 to 1->0 right after Gen 8 re-sort!
	b.setup_sides(
		[{"dex": 9810, "level": 50, "ability_id": 9930, "moves": [9503]}],
		[{"dex": 9811, "level": 50, "ability_id": 9931, "moves": [9501]}]
	)
	var trace: Array[String] = []
	for pair in [[9930, "0"], [9931, "1"]]:
		var tag: String = pair[1]
		b.event_core.register_effect("ability:%d" % int(pair[0]), {
			"id": "ability:%d" % int(pair[0]),
			"callbacks": {
				"onBeforeTurn": func(_c): trace.append("BT:" + tag); return EventCoreRef.NO_CHANGE,
				"onBeforeMove": func(_c): trace.append("BM:" + tag); return EventCoreRef.NO_CHANGE,
				"onUpdate": func(_c): trace.append("UP:" + tag); return EventCoreRef.NO_CHANGE,
				"onResidual": func(_c): trace.append("RES:" + tag); return EventCoreRef.NO_CHANGE,
			},
		})
	b.call("make_choices", "move 1", "move 1")
	var exp: Array[String] = [
		"BT:0", "BT:1", "UP:0", "UP:1",
		"BM:0", "UP:0", "UP:1", "UP:0", "UP:1", "UP:0", "UP:1",
		"BM:1", "UP:1", "UP:0", "UP:1", "UP:0", "UP:1", "UP:0",
		"RES:1", "RES:0", "UP:1", "UP:0",
	]
	if trace != exp:
		return "F125 trace got=%s exp=%s" % [str(trace), str(exp)]
	return ""


func run_test() -> bool:
	var cases := [
		["switch_request_and_empty_choice", Callable(self, "_case_switch_request_and_empty_choice")],
		["refused_switches_mutate_nothing", Callable(self, "_case_refused_switches_mutate_nothing")],
		["team_order_after_two_switches", Callable(self, "_case_team_order_after_two_switches")],
		["fresh_turn_queue_after_make_choices", Callable(self, "_case_fresh_turn_queue_after_make_choices")],
		["check_fainted_status_7_and_reset_on_switch_out", Callable(self, "_case_check_fainted_status_7_and_reset_on_switch_out")],
		["partially_trapped_damage_rounding", Callable(self, "_case_partially_trapped_damage_rounding")],
		["before_turn_and_update_order_f125", Callable(self, "_case_before_turn_and_update_order_f125")],
	]
	var all_ok := true
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_switch_test [%s]: %s" % [pair[0], err])
			all_ok = false
	return all_ok
