extends Node

# Unit tests for Slice 2 conditions & turn head (Item 99), taken from
# pokemon-showdown@0.11.11 data/conditions.ts, sim/pokemon.ts,
# sim/battle.ts, and sim/battle-actions.ts.
# Self-contained synthetic species/moves so it runs identically on CI without local cache.

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")


func _synth_species(dex: int) -> Dictionary:
	match dex:
		9801: # max_hp = 15 at level 3, IV 0, EV 0
			return {"dex": 9801, "base_stats": {"hp": 45, "atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 50}, "types": ["normal"], "weight_hg": 100}
		9802: # max_hp = 33 at level 11, IV 0, EV 0
			return {"dex": 9802, "base_stats": {"hp": 55, "atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 50}, "types": ["normal"], "weight_hg": 100}
		9803: # Fire type for defrost #682 check
			return {"dex": 9803, "base_stats": {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80}, "types": ["fire"], "weight_hg": 200}
		_:
			return {"dex": dex, "base_stats": {"hp": 100, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80}, "types": ["normal"], "weight_hg": 200}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		9501:
			return {"id": 9501, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 20, "priority": 0, "flags": [], "meta": {"crit_rate": 0}}
		9502:
			return {"id": 9502, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 20, "priority": 0, "flags": [], "sleep_usable": true, "meta": {"crit_rate": 0}}
		558:
			return {"id": 558, "type": "fire", "damage_class": "special", "power": 100, "accuracy": 100, "pp": 5, "priority": 0, "flags": ["defrost"], "meta": {"crit_rate": 0}}
		682:
			return {"id": 682, "type": "fire", "damage_class": "special", "power": 130, "accuracy": 100, "pp": 5, "priority": 0, "flags": ["defrost"], "meta": {"crit_rate": 0}}
		503:
			return {"id": 503, "type": "water", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "flags": ["defrost"], "thaws_target": true, "meta": {"crit_rate": 0}}
		_:
			return {"id": mid, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 20, "priority": 0, "flags": [], "meta": {"crit_rate": 0}}


func _make_battle(pol: Dictionary) -> RefCounted:
	var rng := BattleRandomRef.create_policy(pol)
	return BattleStateRef.new(rng, AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _base_pol(extra: Dictionary = {}) -> Dictionary:
	var p := {
		"accuracy_mode": "always",
		"crit_mode": "never",
		"damage_roll": 100,
		"speed_tie": 0,
		"sleep_turns": 3,
		"paralysis": "never",
		"thaw": "never",
		"confusion_turns": 3,
		"confusion_self_hit": "never",
	}
	for k in extra.keys():
		p[k] = extra[k]
	return p


func _case_hp15_residuals() -> String:
	# Showdown data/conditions.ts: brn 15/16 -> clamp 1; psn 15/8 -> 1; tox clamp(15/16,1)*stage -> 1, 2, 3
	var spec := {"dex": 9801, "level": 3, "ivs": [0, 0, 0, 0, 0, 0], "evs": [0, 0, 0, 0, 0, 0], "moves": [9501]}
	var foe := {"dex": 9809, "level": 50, "moves": [9501]}

	var b_brn := _make_battle(_base_pol())
	b_brn.setup_sides([spec.duplicate(true)], [foe.duplicate(true)])
	var m0: Object = b_brn.sides[0].active_battler()
	if int(m0.get("max_hp")) != 15:
		return "expected max_hp=15 got=%d" % int(m0.get("max_hp"))
	if not m0.has_method("set_status"):
		return "missing BattlerState.set_status"
	m0.call("set_status", StatsRef.STATUS_BRN)
	b_brn.run_turn("pass", "pass")
	var brn_dmg: int = 15 - int(m0.get("hp"))

	var b_psn := _make_battle(_base_pol())
	b_psn.setup_sides([spec.duplicate(true)], [foe.duplicate(true)])
	var m1: Object = b_psn.sides[0].active_battler()
	m1.call("set_status", StatsRef.STATUS_PSN)
	b_psn.run_turn("pass", "pass")
	var psn_dmg: int = 15 - int(m1.get("hp"))

	var b_tox := _make_battle(_base_pol())
	b_tox.setup_sides([spec.duplicate(true)], [foe.duplicate(true)])
	var m2: Object = b_tox.sides[0].active_battler()
	m2.call("set_status", StatsRef.STATUS_TOX)
	var hp_prev: int = 15
	var tox_dmgs: Array[int] = []
	for _t in range(3):
		b_tox.run_turn("pass", "pass")
		var cur_hp: int = int(m2.get("hp"))
		tox_dmgs.append(hp_prev - cur_hp)
		hp_prev = cur_hp

	if brn_dmg != 1 or psn_dmg != 1 or tox_dmgs != [1, 2, 3]:
		return "hp15 got brn=%d psn=%d tox=%s (exp 1, 1, [1, 2, 3])" % [brn_dmg, psn_dmg, str(tox_dmgs)]
	return ""


func _case_hp33_residuals() -> String:
	# Showdown data/conditions.ts: brn 33/16 -> 2; psn 33/8 -> 4; tox clamp(33/16,1)*stage -> 2, 4, 6
	var spec := {"dex": 9802, "level": 11, "ivs": [0, 0, 0, 0, 0, 0], "evs": [0, 0, 0, 0, 0, 0], "moves": [9501]}
	var foe := {"dex": 9809, "level": 50, "moves": [9501]}

	var b_brn := _make_battle(_base_pol())
	b_brn.setup_sides([spec.duplicate(true)], [foe.duplicate(true)])
	var m0: Object = b_brn.sides[0].active_battler()
	if int(m0.get("max_hp")) != 33:
		return "expected max_hp=33 got=%d" % int(m0.get("max_hp"))
	if not m0.has_method("set_status"):
		return "missing BattlerState.set_status"
	m0.call("set_status", StatsRef.STATUS_BRN)
	b_brn.run_turn("pass", "pass")
	var brn_dmg: int = 33 - int(m0.get("hp"))

	var b_psn := _make_battle(_base_pol())
	b_psn.setup_sides([spec.duplicate(true)], [foe.duplicate(true)])
	var m1: Object = b_psn.sides[0].active_battler()
	m1.call("set_status", StatsRef.STATUS_PSN)
	b_psn.run_turn("pass", "pass")
	var psn_dmg: int = 33 - int(m1.get("hp"))

	var b_tox := _make_battle(_base_pol())
	b_tox.setup_sides([spec.duplicate(true)], [foe.duplicate(true)])
	var m2: Object = b_tox.sides[0].active_battler()
	m2.call("set_status", StatsRef.STATUS_TOX)
	var hp_prev: int = 33
	var tox_dmgs: Array[int] = []
	for _t in range(3):
		b_tox.run_turn("pass", "pass")
		var cur_hp: int = int(m2.get("hp"))
		tox_dmgs.append(hp_prev - cur_hp)
		hp_prev = cur_hp

	if brn_dmg != 2 or psn_dmg != 4 or tox_dmgs != [2, 4, 6]:
		return "hp33 got brn=%d psn=%d tox=%s (exp 2, 4, [2, 4, 6])" % [brn_dmg, psn_dmg, str(tox_dmgs)]
	return ""


func _case_par_final_modify_order() -> String:
	# Showdown conditions.ts par.onModifySpe (pri -101): finalModify(spe) then floor(spe*50/100) unless #95
	# With stored spe=103 and a pri-0 chain_modify(1.5): finalModify -> poke_round(103,6144)=154 -> floor(154*50/100)=77
	# Without finalModify: floor(103*50/100)=51 -> poke_round(51,6144)=76. With #95 (1.5x chained, verified on pokemon-showdown@0.11.11) -> 232.
	var b := _make_battle(_base_pol())
	b.setup_sides(
		[{"dex": 9809, "level": 50, "moves": [9501]}],
		[{"dex": 9809, "level": 50, "ability_id": 95, "moves": [9501]}]
	)
	b.event_core.register_effect("test_spe_boost", {
		"id": "test_spe_boost",
		"effect_type": "Condition",
		"callbacks": {
			"onModifySpe": func(ctx: Dictionary):
				ctx["event_core"].chain_modify(ctx["battle"], 1.5)
				return ctx["event_core"].NO_CHANGE,
		},
	})
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	p0.stored_stats["spe"] = 103
	p1.stored_stats["spe"] = 103
	p0.volatiles["test_spe_boost"] = {"id": "test_spe_boost", "target_kind": "pokemon"}
	p1.volatiles["test_spe_boost"] = {"id": "test_spe_boost", "target_kind": "pokemon"}
	if not p0.has_method("set_status"):
		return "missing BattlerState.set_status"
	p0.call("set_status", StatsRef.STATUS_PAR)
	p1.call("set_status", StatsRef.STATUS_PAR)
	var spe0: int = int(p0.call("get_stat", "spe"))
	var spe1: int = int(p1.call("get_stat", "spe"))
	b.event_core._effects.clear()
	if spe0 != 77 or spe1 != 232:
		return "par ModifySpe got normal=%d abil95=%d (exp 77, 232)" % [spe0, spe1]
	return ""


func _case_sleep_counter_and_ability48() -> String:
	# Showdown conditions.ts slp: startTime=random(2,5) in {2,3,4}; #48 decrements twice; cond_171 cleared; sleep_usable acts.
	var b_norm := _make_battle(_base_pol({"sleep_turns": 3}))
	b_norm.setup_sides([{"dex": 9809, "level": 50, "moves": [9501]}], [{"dex": 9809, "level": 50, "moves": [9501]}])
	var p0: Object = b_norm.sides[0].active_battler()
	if not p0.has_method("set_status"):
		return "missing BattlerState.set_status"
	p0.volatiles["cond_171"] = {"id": "cond_171", "target_kind": "pokemon"}
	p0.call("set_status", StatsRef.STATUS_SLP)
	if p0.volatiles.has("cond_171"):
		return "slp onStart did not clear cond_171"
	var t1: Dictionary = b_norm.run_turn("move 1", "pass")
	var t2: Dictionary = b_norm.run_turn("move 1", "pass")
	var t3: Dictionary = b_norm.run_turn("move 1", "pass")
	if int(t1["sides"][0]["active"]["status"]) != 2 or int(t2["sides"][0]["active"]["status"]) != 2 or int(t3["sides"][0]["active"]["status"]) != 0:
		return "normal slp(3) statuses=%s (exp [2, 2, 0])" % str([t1["sides"][0]["active"]["status"], t2["sides"][0]["active"]["status"], t3["sides"][0]["active"]["status"]])

	# With ability #48: startTime=3 -> turn 1 time=1 (cant), turn 2 time=-1 (wakes & moves)
	var b_eb := _make_battle(_base_pol({"sleep_turns": 3}))
	b_eb.setup_sides([{"dex": 9809, "level": 50, "ability_id": 48, "moves": [9501]}], [{"dex": 9809, "level": 50, "moves": [9501]}])
	var eb0: Object = b_eb.sides[0].active_battler()
	eb0.call("set_status", StatsRef.STATUS_SLP)
	var eb_t1: Dictionary = b_eb.run_turn("move 1", "pass")
	var eb_t2: Dictionary = b_eb.run_turn("move 1", "pass")
	if int(eb_t1["sides"][0]["active"]["status"]) != 2 or int(eb_t2["sides"][0]["active"]["status"]) != 0:
		return "ability #48 slp(3) statuses=%s (exp [2, 0])" % str([eb_t1["sides"][0]["active"]["status"], eb_t2["sides"][0]["active"]["status"]])

	# sleep_usable move runs while sleeping without waking
	var b_su := _make_battle(_base_pol({"sleep_turns": 3}))
	b_su.setup_sides([{"dex": 9809, "level": 50, "moves": [9502]}], [{"dex": 9809, "level": 50, "moves": [9501]}])
	b_su.sides[0].active_battler().call("set_status", StatsRef.STATUS_SLP)
	var su_t1: Dictionary = b_su.run_turn("move 1", "pass")
	var su_acts: Array = su_t1.get("action_order", [])
	var saw_cant := false
	var saw_move := false
	for a in su_acts:
		if str(a.get("kind", "")) == "cant" and int(a.get("status", 0)) == 2:
			saw_cant = true
		if str(a.get("kind", "")) == "move" and int(a.get("move_id", 0)) == 9502:
			saw_move = true
	if not saw_cant or not saw_move or int(su_t1["sides"][0]["active"]["status"]) != 2:
		return "sleep_usable failed: cant=%s move=%s status=%d" % [str(saw_cant), str(saw_move), int(su_t1["sides"][0]["active"]["status"])]
	return ""


func _case_defrost_exception() -> String:
	# Showdown conditions.ts frz: defrost flag skips thaw check EXCEPT #682 when user is not Fire type.
	# Also Fire damaging move (onDamagingHit) and thaws_target (onAfterMoveSecondary) cure target freeze.
	var b_nf := _make_battle(_base_pol({"thaw": "never"}))
	b_nf.setup_sides([{"dex": 9809, "level": 50, "moves": [682, 558]}], [{"dex": 9809, "level": 50, "moves": [558, 503]}])
	var nf0: Object = b_nf.sides[0].active_battler()
	if not nf0.has_method("set_status"):
		return "missing BattlerState.set_status"
	nf0.call("set_status", StatsRef.STATUS_FRZ)
	var r_nf682: Dictionary = b_nf.run_turn("move 1", "pass")
	if int(r_nf682["sides"][0]["active"]["status"]) != 3:
		return "non-Fire #682 thawed frozen user unexpectedly (status=%d)" % int(r_nf682["sides"][0]["active"]["status"])
	# Non-Fire using #558 (defrost, not #682) DOES thaw and act
	var r_nf558: Dictionary = b_nf.run_turn("move 2", "pass")
	if int(r_nf558["sides"][0]["active"]["status"]) != 0 or int(r_nf558["sides"][1]["active"]["hp"]) >= int(r_nf558["sides"][1]["active"]["max_hp"]):
		return "non-Fire #558 failed to defrost and hit"

	# Fire user using #682 DOES thaw and act
	var b_f := _make_battle(_base_pol({"thaw": "never"}))
	b_f.setup_sides([{"dex": 9803, "level": 50, "moves": [682]}], [{"dex": 9809, "level": 50, "moves": [9501]}])
	b_f.sides[0].active_battler().call("set_status", StatsRef.STATUS_FRZ)
	var r_f682: Dictionary = b_f.run_turn("move 1", "pass")
	if int(r_f682["sides"][0]["active"]["status"]) != 0 or int(r_f682["sides"][1]["active"]["hp"]) >= int(r_f682["sides"][1]["active"]["max_hp"]):
		return "Fire #682 failed to defrost and hit"

	# Fire damaging move thaws frozen target via onDamagingHit
	var b_hit := _make_battle(_base_pol({"thaw": "never"}))
	b_hit.setup_sides([{"dex": 9803, "level": 50, "moves": [558]}], [{"dex": 9809, "level": 50, "moves": [9501]}])
	b_hit.sides[1].active_battler().call("set_status", StatsRef.STATUS_FRZ)
	var r_hit: Dictionary = b_hit.run_turn("move 1", "pass")
	if int(r_hit["sides"][1]["active"]["status"]) != 0:
		return "Fire damaging move failed to thaw frozen target"
	return ""


func _case_cure_and_clear_status_no_end_event() -> String:
	# Showdown sim/pokemon.ts:1680-1688, :1760-1767 — cureStatus & clearStatus NEVER emit End event.
	# Also removeVolatile checks hp > 0 (:2041).
	var b := _make_battle(_base_pol())
	b.setup_sides([{"dex": 9809, "level": 50, "moves": [9501]}], [{"dex": 9809, "level": 50, "moves": [9501]}])
	var end_calls: Array[int] = [0]
	var orig_brn: Dictionary = b.event_core.get_effect("status:4").duplicate(true)
	var cbs: Dictionary = (orig_brn.get("callbacks", {}) as Dictionary).duplicate()
	cbs["onEnd"] = func(_ctx: Dictionary):
		end_calls[0] += 1
		return EventCoreRef.NO_CHANGE
	orig_brn["id"] = "status:4"
	orig_brn["effect_type"] = "Status"
	orig_brn["callbacks"] = cbs
	b.event_core.register_effect("status:4", orig_brn)

	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	if not p0.has_method("cure_status"):
		b.event_core._effects.clear()
		return "missing BattlerState.cure_status"
	p0.status = StatsRef.STATUS_BRN
	p0.status_state = {"id": "status:4", "target_kind": "pokemon"}
	p1.status = StatsRef.STATUS_BRN
	p1.status_state = {"id": "status:4", "target_kind": "pokemon"}
	var cured: bool = bool(p0.call("cure_status"))
	var cleared: bool = bool(p1.call("clear_status"))
	b.event_core._effects.clear()
	if not cured or not cleared or int(p0.get("status")) != 0 or int(p1.get("status")) != 0 or end_calls[0] != 0:
		return "cure/clear ran End event or failed: cured=%s cleared=%s end_calls=%d" % [str(cured), str(cleared), end_calls[0]]

	# remove_volatile HP check
	p0.volatiles["confusion"] = {"id": "confusion", "target_kind": "pokemon", "time": 2}
	p0.hp = 0
	if bool(p0.call("remove_volatile", "confusion")):
		return "remove_volatile succeeded at 0 HP (expected false)"
	return ""


func _case_before_move_stops_without_pp_loss() -> String:
	# Showdown sim/battle-actions.ts:255-285: BeforeMove falsy -> MoveAborted, NO deductPP!
	var b := _make_battle(_base_pol({"paralysis": "always"}))
	b.setup_sides([{"dex": 9809, "level": 50, "moves": [9501]}], [{"dex": 9809, "level": 50, "moves": [9501]}])
	var p0: Object = b.sides[0].active_battler()
	if not p0.has_method("set_status"):
		return "missing BattlerState.set_status"
	p0.call("set_status", StatsRef.STATUS_PAR)
	var pp_before: int = int(p0.moves[0]["pp"])
	var t1: Dictionary = b.run_turn("move 1", "pass")
	var pp_after_cant: int = int(p0.moves[0]["pp"])
	if pp_after_cant != pp_before:
		return "full paralysis spent PP: before=%d after=%d" % [pp_before, pp_after_cant]
	var acts: Array = t1.get("action_order", [])
	if acts.size() != 1 or str(acts[0].get("kind", "")) != "cant" or int(acts[0].get("status", 0)) != 1:
		return "expected single par cant action, got %s" % str(acts)
	# Switch policy to never -> move executes and deducts 1 PP
	b.rng.policy["paralysis"] = "never"
	b.run_turn("move 1", "pass")
	if int(p0.moves[0]["pp"]) != pp_before - 1:
		return "successful move did not deduct 1 PP: before=%d after=%d" % [pp_before, int(p0.moves[0]["pp"])]
	return ""


func run_test() -> bool:
	var cases := [
		["hp15_residuals", Callable(self, "_case_hp15_residuals")],
		["hp33_residuals", Callable(self, "_case_hp33_residuals")],
		["par_final_modify_order", Callable(self, "_case_par_final_modify_order")],
		["sleep_counter_and_ability48", Callable(self, "_case_sleep_counter_and_ability48")],
		["defrost_exception", Callable(self, "_case_defrost_exception")],
		["cure_and_clear_status_no_end_event", Callable(self, "_case_cure_and_clear_status_no_end_event")],
		["before_move_stops_without_pp_loss", Callable(self, "_case_before_move_stops_without_pp_loss")],
	]
	var all_ok := true
	for pair in cases:
		var name: String = pair[0]
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_conditions_test [%s]: %s" % [name, err])
			all_ok = false
	return all_ok
