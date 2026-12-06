# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Core Gen 8 status & confusion conditions translated from
# pokemon-showdown@0.11.11 data/conditions.ts:2-197
# (Gen 8 has no conditions mod).
# Keys: status:1 (par), status:2 (slp), status:3 (frz),
#       status:4 (brn), status:5 (psn), status:6 (tox), and volatile "confusion".

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/conditions.gd") as GDScript
	# brn (data/conditions.ts:2-19): attack halving stays in damage.gd
	event_core.register_effect("status:%d" % StatsRef.STATUS_BRN, {
		"id": "status:%d" % StatsRef.STATUS_BRN,
		"effect_type": "Status",
		"residual_order": 10,
		"callbacks": {
			"onResidual": Callable(scr, "_brn_on_residual"),
		},
	})

	# par (data/conditions.ts:20-46)
	event_core.register_effect("status:%d" % StatsRef.STATUS_PAR, {
		"id": "status:%d" % StatsRef.STATUS_PAR,
		"effect_type": "Status",
		"priorities": {"onModifySpe": -101, "onBeforeMove": 1},
		"callbacks": {
			"onModifySpe": Callable(scr, "_par_on_modify_spe"),
			"onBeforeMove": Callable(scr, "_par_on_before_move"),
		},
	})

	# slp (data/conditions.ts:47-82)
	event_core.register_effect("status:%d" % StatsRef.STATUS_SLP, {
		"id": "status:%d" % StatsRef.STATUS_SLP,
		"effect_type": "Status",
		"priorities": {"onBeforeMove": 10},
		"callbacks": {
			"onStart": Callable(scr, "_slp_on_start"),
			"onBeforeMove": Callable(scr, "_slp_on_before_move"),
		},
	})

	# frz (data/conditions.ts:83-122)
	event_core.register_effect("status:%d" % StatsRef.STATUS_FRZ, {
		"id": "status:%d" % StatsRef.STATUS_FRZ,
		"effect_type": "Status",
		"priorities": {"onBeforeMove": 10},
		"callbacks": {
			"onBeforeMove": Callable(scr, "_frz_on_before_move"),
			"onModifyMove": Callable(scr, "_frz_on_modify_move"),
			"onAfterMoveSecondary": Callable(scr, "_frz_on_after_move_secondary"),
			"onDamagingHit": Callable(scr, "_frz_on_damaging_hit"),
		},
	})

	# psn (data/conditions.ts:123-137)
	event_core.register_effect("status:%d" % StatsRef.STATUS_PSN, {
		"id": "status:%d" % StatsRef.STATUS_PSN,
		"effect_type": "Status",
		"residual_order": 9,
		"callbacks": {
			"onResidual": Callable(scr, "_psn_on_residual"),
		},
	})

	# tox (data/conditions.ts:138-161)
	event_core.register_effect("status:%d" % StatsRef.STATUS_TOX, {
		"id": "status:%d" % StatsRef.STATUS_TOX,
		"effect_type": "Status",
		"residual_order": 9,
		"callbacks": {
			"onStart": Callable(scr, "_tox_on_start"),
			"onSwitchIn": Callable(scr, "_tox_on_switch_in"),
			"onResidual": Callable(scr, "_tox_on_residual"),
		},
	})

	# confusion (data/conditions.ts:162-197)
	event_core.register_effect("confusion", {
		"id": "confusion",
		"effect_type": "Condition",
		"priorities": {"onBeforeMove": 3},
		"callbacks": {
			"onStart": Callable(scr, "_confusion_on_start"),
			"onEnd": Callable(scr, "_confusion_on_end"),
			"onBeforeMove": Callable(scr, "_confusion_on_before_move"),
		},
	})

	# flinch (data/conditions.ts:198-207)
	event_core.register_effect("flinch", {
		"id": "flinch",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onBeforeMove": 8},
		"callbacks": {
			"onBeforeMove": Callable(scr, "_flinch_on_before_move"),
		},
	})

	# trapped (data/conditions.ts:208-217)
	event_core.register_effect("trapped", {
		"id": "trapped",
		"effect_type": "Condition",
		"no_copy": true,
		"callbacks": {
			"onTrapPokemon": Callable(scr, "_trapped_on_trap_pokemon"),
		},
	})

	# trapper (data/conditions.ts:218-221)
	event_core.register_effect("trapper", {
		"id": "trapper",
		"effect_type": "Condition",
		"no_copy": true,
	})

	# partially_trapped (data/conditions.ts:222-252)
	event_core.register_effect("partially_trapped", {
		"id": "partially_trapped",
		"effect_type": "Condition",
		"duration": 5,
		"duration_callback": Callable(scr, "_partially_trapped_duration"),
		"residual_order": 13,
		"callbacks": {
			"onStart": Callable(scr, "_partially_trapped_on_start"),
			"onResidual": Callable(scr, "_partially_trapped_on_residual"),
			"onEnd": Callable(scr, "_partially_trapped_on_end"),
			"onTrapPokemon": Callable(scr, "_partially_trapped_on_trap_pokemon"),
		},
	})

	# stall (data/conditions.ts:439-462)
	event_core.register_effect("stall", {
		"id": "stall",
		"effect_type": "Condition",
		"duration": 2,
		"counter_max": 729,
		"callbacks": {
			"onStart": Callable(scr, "_stall_on_start"),
			"onStallMove": Callable(scr, "_stall_on_stall_move"),
			"onRestart": Callable(scr, "_stall_on_restart"),
		},
	})

	# locked_move (data/conditions.ts:253-286)
	event_core.register_effect("locked_move", {
		"id": "locked_move", "effect_type": "Condition", "duration": 2,
		"callbacks": {
			"onResidual": Callable(scr, "_locked_move_on_residual"), "onStart": Callable(scr, "_locked_move_on_start"),
			"onRestart": Callable(scr, "_locked_move_on_restart"), "onAfterMove": Callable(scr, "_locked_move_on_after_move"),
			"onEnd": Callable(scr, "_locked_move_on_end"), "onLockMove": Callable(scr, "_locked_move_on_lock_move"),
		},
	})
	# two_turn_move (data/conditions.ts:287-323)
	event_core.register_effect("two_turn_move", {
		"id": "two_turn_move", "effect_type": "Condition", "duration": 2,
		"callbacks": {
			"onStart": Callable(scr, "_two_turn_move_on_start"), "onEnd": Callable(scr, "_two_turn_move_on_end"),
			"onLockMove": Callable(scr, "_two_turn_move_on_lock_move"), "onMoveAborted": Callable(scr, "_two_turn_move_on_move_aborted"),
		},
	})
	# must_recharge (data/conditions.ts:364-378)
	event_core.register_effect("must_recharge", {
		"id": "must_recharge", "effect_type": "Condition", "duration": 2, "priorities": {"onBeforeMove": 11},
		"callbacks": {"onBeforeMove": Callable(scr, "_must_recharge_on_before_move"), "onLockMove": Callable(scr, "_must_recharge_on_lock_move")},
	})
	# choice_lock (data/conditions.ts:324-363)
	event_core.register_effect("choice_lock", {
		"id": "choice_lock", "effect_type": "Condition", "no_copy": true,
		"callbacks": {
			"onStart": Callable(scr, "_choice_lock_on_start"),
			"onBeforeMove": Callable(scr, "_choice_lock_on_before_move"),
			"onDisableMove": Callable(scr, "_choice_lock_on_disable_move"),
		},
	})
	# species:493 & species:773 (data/conditions.ts:852-880): plate/memory type override while holding ability #121/#225
	event_core.register_effect("species:493", {
		"id": "species:493", "effect_type": "Species", "priorities": {"onType": 1},
		"callbacks": {"onType": Callable(scr, "_species_item_type_on_type").bind(121, "plate_type")},
	})
	event_core.register_effect("species:773", {
		"id": "species:773", "effect_type": "Species", "priorities": {"onType": 1},
		"callbacks": {"onType": Callable(scr, "_species_item_type_on_type").bind(225, "memory_type")},
	})
	# species:888 & species:889 (data/conditions.ts:882-941): crowned BattleStart form & move #442 swap
	event_core.register_effect("species:888", {
		"id": "species:888", "effect_type": "Species",
		"callbacks": {"onBattleStart": Callable(scr, "_species_crowned_on_battle_start").bind(1161, 10188, 781)},
	})
	event_core.register_effect("species:889", {
		"id": "species:889", "effect_type": "Species",
		"callbacks": {"onBattleStart": Callable(scr, "_species_crowned_on_battle_start").bind(1162, 10189, 782)},
	})


static func _brn_on_residual(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	var eff: Dictionary = ctx["event_core"].get_effect("status:%d" % StatsRef.STATUS_BRN)
	# Waterfront side rule (Plan §5.2, Decision 94): 1/32 max HP instead of 1/16 (ability #85 halves again).
	var div: float = 32.0 if bool(battle.call("has_place_side_rule", "burn_dot_1_32")) else 16.0
	battle.call("damage", float(int(pkmn.get("max_hp"))) / div, pkmn, null, eff)
	return EventCoreRef.NO_CHANGE


static func _par_on_modify_spe(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	var spe: int = int(ctx["event_core"].final_modify(battle, int(ctx["relay_var"])))
	if not bool(pkmn.call("has_ability", 95)):
		spe = int(spe * 50 / 100)
	return spe


static func _par_on_before_move(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	if bool(battle.get("rng").random_chance(BattleRandomRef.DRAW_PARALYSIS, 1, 4)):
		battle.call("record_action", {
			"side": int((pkmn.get("side") as Object).get("id")),
			"kind": "cant",
			"status": StatsRef.STATUS_PAR,
		})
		return false
	return EventCoreRef.NO_CHANGE


static func _slp_on_start(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var st: Dictionary = ctx["state"]
	var target: Object = ctx["target"]
	# Showdown random(2, 5) returns an integer in [2, 5) -> {2, 3, 4}
	st["start_time"] = int(battle.get("rng").random_int(BattleRandomRef.DRAW_SLEEP_TURNS, 2, 4))
	st["time"] = int(st["start_time"])
	target.call("remove_volatile", "cond_171")
	return EventCoreRef.NO_CHANGE


static func _slp_on_before_move(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	var st: Dictionary = pkmn.get("status_state")
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if bool(pkmn.call("has_ability", 48)):
		st["time"] = int(st.get("time", 0)) - 1
	st["time"] = int(st.get("time", 0)) - 1
	if int(st.get("time", 0)) <= 0:
		pkmn.call("cure_status", false, false)
		return EventCoreRef.NO_CHANGE
	battle.call("record_action", {
		"side": int((pkmn.get("side") as Object).get("id")),
		"kind": "cant",
		"status": StatsRef.STATUS_SLP,
	})
	if bool(move.get("sleep_usable", false)):
		return EventCoreRef.NO_CHANGE
	return false


static func _frz_on_before_move(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var flags: Array = move.get("flags", [])
	var mid: int = int(move.get("id", 0))
	if flags.has("defrost") and not (mid == 682 and not bool(pkmn.call("has_type", "fire"))):
		return EventCoreRef.NO_CHANGE
	if bool(battle.get("rng").random_chance(BattleRandomRef.DRAW_THAW, 1, 5)):
		pkmn.call("cure_status", false, false)
		return EventCoreRef.NO_CHANGE
	battle.call("record_action", {
		"side": int((pkmn.get("side") as Object).get("id")),
		"kind": "cant",
		"status": StatsRef.STATUS_FRZ,
	})
	return false


static func _frz_on_modify_move(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else (ctx["effect"] if ctx["effect"] is Dictionary else {})
	var flags: Array = move.get("flags", [])
	if flags.has("defrost"):
		battle.call("record_action", {
			"side": int((pkmn.get("side") as Object).get("id")),
			"kind": "cure",
			"status": StatsRef.STATUS_FRZ,
		})
		pkmn.call("clear_status")
	return EventCoreRef.NO_CHANGE


static func _frz_on_after_move_secondary(ctx: Dictionary) -> Variant:
	var target: Object = ctx["target"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if bool(move.get("thaws_target", false)):
		target.call("cure_status", false, false)
	return EventCoreRef.NO_CHANGE


static func _frz_on_damaging_hit(ctx: Dictionary) -> Variant:
	var target: Object = ctx["target"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if str(move.get("type", "")).to_lower() == "fire" and str(move.get("damage_class", "")).to_lower() != "status":
		target.call("cure_status", false, false)
	return EventCoreRef.NO_CHANGE


static func _psn_on_residual(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	var eff: Dictionary = ctx["event_core"].get_effect("status:%d" % StatsRef.STATUS_PSN)
	var mhp: int = int(pkmn.get("max_hp"))
	# Hospital side rule (Plan §5.2, Decision 94): status:5 DoT is max(1, floor(max_hp * 5 / 32)).
	var dmg: float = float(maxi(1, (mhp * 5) / 32)) if bool(battle.call("has_place_side_rule", "status_dot_plus_25pct")) else (float(mhp) / 8.0)
	battle.call("damage", dmg, pkmn, null, eff)
	return EventCoreRef.NO_CHANGE


static func _tox_on_start(ctx: Dictionary) -> Variant:
	(ctx["state"] as Dictionary)["stage"] = 0
	return EventCoreRef.NO_CHANGE


static func _tox_on_switch_in(ctx: Dictionary) -> Variant:
	(ctx["state"] as Dictionary)["stage"] = 0
	return EventCoreRef.NO_CHANGE


static func _tox_on_residual(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	var st: Dictionary = ctx["state"]
	var stage: int = int(st.get("stage", 0))
	if stage < 15:
		stage += 1
		st["stage"] = stage
	var unit_dmg: int = maxi(1, int(pkmn.get("max_hp")) / 16)
	var eff: Dictionary = ctx["event_core"].get_effect("status:%d" % StatsRef.STATUS_TOX)
	# Hospital side rule (Plan §5.2, Decision 94): status:6 DoT is floor(max(1, floor(max_hp / 16)) * stage * 5 / 4).
	var tox_dmg: int = ((unit_dmg * stage * 5) / 4) if bool(battle.call("has_place_side_rule", "status_dot_plus_25pct")) else (unit_dmg * stage)
	battle.call("damage", float(tox_dmg), pkmn, null, eff)
	return EventCoreRef.NO_CHANGE


static func _confusion_on_start(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var st: Dictionary = ctx["state"]
	# Showdown random(2, 6) returns an integer in [2, 6) -> {2, 3, 4, 5}
	st["time"] = int(battle.get("rng").random_int(BattleRandomRef.DRAW_CONFUSION_TURNS, 2, 5))
	return EventCoreRef.NO_CHANGE


static func _confusion_on_end(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	battle.call("record_action", {
		"side": int((target.get("side") as Object).get("id")),
		"kind": "end",
		"volatile": "confusion",
	})
	return EventCoreRef.NO_CHANGE


static func _confusion_on_before_move(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	var vols: Dictionary = pkmn.get("volatiles")
	var st: Dictionary = vols["confusion"]
	st["time"] = int(st.get("time", 0)) - 1
	if int(st["time"]) <= 0:
		pkmn.call("remove_volatile", "confusion")
		return EventCoreRef.NO_CHANGE
	# data/conditions.ts:186
	battle.call("emit_event", "activate", {"cond": "confusion"}, pkmn)
	if not bool(battle.get("rng").random_chance(BattleRandomRef.DRAW_CONFUSION_SELF_HIT, 33, 100)):
		return EventCoreRef.NO_CHANGE
	battle.set("active_target", pkmn)
	var dmg: int = int(battle.call("get_confusion_damage", pkmn, 40))
	battle.call("record_action", {
		"side": int((pkmn.get("side") as Object).get("id")),
		"kind": "confusion_hit",
	})
	var self_move := {"id": "confusion_self_hit", "effect_type": "Move", "type": "???"}
	battle.call("damage", float(dmg), pkmn, pkmn, self_move)
	return false


static func _flinch_on_before_move(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	battle.call("record_action", {
		"side": int((pkmn.get("side") as Object).get("id")),
		"kind": "cant",
		"volatile": "flinch",
	})
	ctx["event_core"].run_event(battle, "Flinch", pkmn)
	return false


static func _trapped_on_trap_pokemon(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["effect_holder"]
	pkmn.call("try_trap")
	return EventCoreRef.NO_CHANGE


static func _partially_trapped_duration(battle: Object, _target: Variant, source: Variant, _source_effect: Variant) -> int:
	# data/conditions.ts:225-228: item 263 -> 8 (7 turns); else Showdown random(5, 7) -> 5 or 6.
	if source is Object and bool((source as Object).call("has_item", 263)):
		return 8
	return int(battle.get("rng").random_int(BattleRandomRef.DRAW_PARTIAL_TRAP_TURNS, 5, 6))


static func _partially_trapped_on_start(ctx: Dictionary) -> Variant:
	# data/conditions.ts:229-232: item 587 -> 1/6 max HP damage, else 1/8.
	var src: Variant = ctx["source"]
	(ctx["state"] as Dictionary)["bound_divisor"] = 6 if (src is Object and bool((src as Object).call("has_item", 587))) else 8
	return EventCoreRef.NO_CHANGE


static func _partially_trapped_source(st: Dictionary) -> Object:
	var src_ref: Variant = st.get("source_ref", null)
	if src_ref is WeakRef:
		return (src_ref as WeakRef).get_ref() as Object
	return src_ref as Object if src_ref is Object else null


static func _partially_trapped_on_residual(ctx: Dictionary) -> Variant:
	# data/conditions.ts:234-244
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	var st: Dictionary = ctx["state"]
	var src := _partially_trapped_source(st)
	if src != null and (not bool(src.get("is_active")) or int(src.get("hp")) <= 0 or int(src.get("active_turns")) <= 0):
		pkmn.call("erase_volatile_logged", "partially_trapped", true)
		return EventCoreRef.NO_CHANGE
	var divisor: float = float(int(st.get("bound_divisor", 8)))
	var eff: Dictionary = ctx["event_core"].get_effect("partially_trapped")
	battle.call("damage", float(int(pkmn.get("max_hp"))) / divisor, pkmn, null, eff)
	return EventCoreRef.NO_CHANGE


static func _partially_trapped_on_end(ctx: Dictionary) -> Variant:
	# data/conditions.ts:245-247
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	battle.call("record_action", {
		"side": int((target.get("side") as Object).get("id")),
		"kind": "end",
		"volatile": "partially_trapped",
	})
	return EventCoreRef.NO_CHANGE


static func _partially_trapped_on_trap_pokemon(ctx: Dictionary) -> Variant:
	# data/conditions.ts:248-251
	var pkmn: Object = ctx["effect_holder"]
	var src := _partially_trapped_source(ctx["state"] as Dictionary)
	if src != null and bool(src.get("is_active")):
		pkmn.call("try_trap")
	return EventCoreRef.NO_CHANGE


static func _stall_on_start(ctx: Dictionary) -> Variant:
	# data/conditions.ts:444-446
	(ctx["state"] as Dictionary)["counter"] = 3
	return EventCoreRef.NO_CHANGE


static func _stall_on_stall_move(ctx: Dictionary) -> Variant:
	# data/conditions.ts:447-455
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["effect_holder"]
	var st: Dictionary = ctx["state"]
	var counter: int = int(st.get("counter", 1))
	if counter <= 0:
		counter = 1
	var success: bool = bool(battle.get("rng").random_chance(BattleRandomRef.DRAW_STALL, 1, counter))
	if not success:
		pkmn.call("erase_volatile_logged", "stall", true)
	return success


static func _stall_on_restart(ctx: Dictionary) -> Variant:
	# data/conditions.ts:456-461
	var st: Dictionary = ctx["state"]
	var eff: Dictionary = ctx["event_core"].get_effect("stall")
	var cmax: int = int(eff.get("counter_max", 729))
	if int(st.get("counter", 3)) < cmax:
		st["counter"] = int(st.get("counter", 3)) * 3
	st["duration"] = 2
	return EventCoreRef.NO_CHANGE


static func _locked_move_on_residual(ctx: Dictionary) -> Variant:
	# data/conditions.ts:257-263
	var target: Object = ctx["target"]
	var st: Dictionary = ctx["state"]
	if int(target.get("status")) == StatsRef.STATUS_SLP:
		target.call("erase_volatile_logged", "locked_move", true)
	st["true_duration"] = int(st.get("true_duration", 0)) - 1
	return EventCoreRef.NO_CHANGE

static func _locked_move_on_start(ctx: Dictionary) -> Variant:
	# data/conditions.ts:264-267
	var st: Dictionary = ctx["state"]
	var eff: Variant = ctx["effect"]
	st["true_duration"] = int(ctx["battle"].get("rng").random_int(BattleRandomRef.DRAW_LOCKED_MOVE_TURNS, 2, 3))
	st["move"] = int((eff as Dictionary).get("id", 0)) if eff is Dictionary else 0
	return EventCoreRef.NO_CHANGE

static func _locked_move_on_restart(ctx: Dictionary) -> Variant:
	# data/conditions.ts:268-272
	var st: Dictionary = ctx["state"]
	if int(st.get("true_duration", 0)) >= 2:
		st["duration"] = 2
	return EventCoreRef.NO_CHANGE

static func _locked_move_on_after_move(ctx: Dictionary) -> Variant:
	# data/conditions.ts:273-277
	if int((ctx["state"] as Dictionary).get("duration", 0)) == 1:
		(ctx["target"] as Object).call("remove_volatile", "locked_move")
	return EventCoreRef.NO_CHANGE

static func _locked_move_on_end(ctx: Dictionary) -> Variant:
	# data/conditions.ts:278-281
	if int((ctx["state"] as Dictionary).get("true_duration", 0)) <= 1:
		(ctx["target"] as Object).call("add_volatile", "confusion")
	return EventCoreRef.NO_CHANGE

static func _locked_move_on_lock_move(ctx: Dictionary) -> Variant:
	# data/conditions.ts:282-285 (max-form branch omitted per Decision 36)
	var mid: int = int((ctx["state"] as Dictionary).get("move", 0))
	return mid if mid > 0 else EventCoreRef.NO_CHANGE

static func _two_turn_move_on_start(ctx: Dictionary) -> Variant:
	# data/conditions.ts:291-313
	var attacker: Object = ctx["target"]
	var defender: Variant = ctx["source"]
	var eff: Variant = ctx["effect"]
	var st: Dictionary = ctx["state"]
	var mid: int = int((eff as Dictionary).get("id", 0)) if eff is Dictionary else 0
	var cond_key: String = "cond_%d" % mid
	st["move"] = mid
	st["cond_key"] = cond_key
	attacker.call("add_volatile", cond_key, defender, eff)
	var avols: Dictionary = attacker.get("volatiles")
	var move_target_loc: int = int(attacker.get("last_move_target_loc"))
	# data/conditions.ts:298-309 (F141): called non-self two-turn moves lock onto defender's slot.
	if eff is Dictionary:
		var se_v: Variant = (eff as Dictionary).get("source_effect", null)
		var has_se: bool = se_v != null and str(se_v) != "" and not (se_v is int and int(se_v) == 0)
		if has_se:
			var base_mv: Dictionary = ctx["battle"].call("lookup_move", mid)
			if str(base_mv.get("target", "normal")) != "self":
				var tgt_obj: Variant = defender
				if not (tgt_obj is Object) or bool((tgt_obj as Object).get("fainted")):
					var a_side: Variant = attacker.get("side")
					var f_side: Variant = (a_side as Object).call("foe_side") if a_side is Object else null
					if f_side is Object:
						var f_act: Array = (f_side as Object).get("active")
						if not f_act.is_empty() and f_act[0] is Object:
							tgt_obj = f_act[0]
				if tgt_obj is Object:
					move_target_loc = int(attacker.call("get_loc_of", tgt_obj))
	if avols.has(cond_key) and avols[cond_key] is Dictionary:
		(avols[cond_key] as Dictionary)["target_loc"] = move_target_loc
	ctx["event_core"].run_event(ctx["battle"], "PrepareHit", attacker, defender, eff)
	return EventCoreRef.NO_CHANGE

static func _two_turn_move_on_end(ctx: Dictionary) -> Variant:
	# data/conditions.ts:314-316
	var cond_key: String = str((ctx["state"] as Dictionary).get("cond_key", ""))
	if cond_key != "":
		(ctx["target"] as Object).call("remove_volatile", cond_key)
	return EventCoreRef.NO_CHANGE

static func _two_turn_move_on_lock_move(ctx: Dictionary) -> Variant:
	# data/conditions.ts:317-319
	var mid: int = int((ctx["state"] as Dictionary).get("move", 0))
	return mid if mid > 0 else EventCoreRef.NO_CHANGE

static func _two_turn_move_on_move_aborted(ctx: Dictionary) -> Variant:
	# data/conditions.ts:320-322
	(ctx["target"] as Object).call("remove_volatile", "two_turn_move")
	return EventCoreRef.NO_CHANGE

static func _must_recharge_on_before_move(ctx: Dictionary) -> Variant:
	# data/conditions.ts:368-373
	var pkmn: Object = ctx["effect_holder"]
	ctx["battle"].call("record_action", {"side": int((pkmn.get("side") as Object).get("id")), "kind": "cant", "volatile": "must_recharge"})
	pkmn.call("remove_volatile", "must_recharge")
	pkmn.call("remove_volatile", "ability_54")
	return EventCoreRef.NULL

static func _must_recharge_on_lock_move(_ctx: Dictionary) -> Variant:
	# data/conditions.ts:377
	return "recharge"


static func _choice_lock_on_start(ctx: Dictionary) -> Variant:
	# data/conditions.ts:327-331
	var amv: Dictionary = (ctx["battle"] as Object).get("active_move")
	var mid: int = int(amv.get("id", 0))
	var se: Variant = amv.get("source_effect", "")
	var is_snatch: bool = (se is int and int(se) == 289) or str(se) in ["289", "move:289", "cond_289"]
	if mid <= 0 or bool(amv.get("has_bounced", false)) or is_snatch:
		return false
	(ctx["state"] as Dictionary)["move"] = mid
	return EventCoreRef.NO_CHANGE


static func _choice_lock_on_before_move(ctx: Dictionary) -> Variant:
	# data/conditions.ts:332-348 (Dynamax omitted per Decision 36)
	var pkmn: Object = ctx["target"]
	if not AssetDBRef.item_has_flag(int(pkmn.get("item_id")), "choice"):
		pkmn.call("remove_volatile", "choice_lock")
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var mid: int = int(mv.get("id", 0))
	if not bool(pkmn.call("ignoring_item")) and mid != int((ctx["state"] as Dictionary).get("move", 0)) and mid != 165:
		(ctx["battle"] as Object).call("record_action", {
			"side": int((pkmn.get("side") as Object).get("id")),
			"kind": "move", "move_id": mid, "hit": true, "crit": false, "immune": false, "failed": true,
		})
		return false
	return EventCoreRef.NO_CHANGE


static func _choice_lock_on_disable_move(ctx: Dictionary) -> Variant:
	# data/conditions.ts:349-362
	var pkmn: Object = ctx["target"]
	var st: Dictionary = ctx["state"]
	var locked_mid: int = int(st.get("move", 0))
	if not AssetDBRef.item_has_flag(int(pkmn.get("item_id")), "choice") or not bool(pkmn.call("has_move", locked_mid)):
		pkmn.call("remove_volatile", "choice_lock")
		return EventCoreRef.NO_CHANGE
	if bool(pkmn.call("ignoring_item")):
		return EventCoreRef.NO_CHANGE
	for ms in (pkmn.get("moves") as Array):
		var m_id: int = int((ms as Dictionary).get("move_id", 0))
		if m_id != locked_mid:
			pkmn.call("disable_move", m_id, false, st.get("source_effect", null))
	return EventCoreRef.NO_CHANGE


static func _species_item_type_on_type(ctx: Dictionary, req_ab_id: int, meta_key: String) -> Variant:
	# data/conditions.ts:855-865 (#493), :870-880 (#773)
	var pkmn: Object = ctx["target"]
	var b_gen: int = int((ctx["battle"] as Object).get("gen"))
	var ab_id: int = int(pkmn.get("ability_id"))
	if bool(pkmn.get("transformed")) or (ab_id != req_ab_id and b_gen >= 8):
		return ctx["relay_var"]
	var t: String = "normal"
	if ab_id == req_ab_id:
		var it_type: String = str(AssetDBRef.item_meta(int(pkmn.get("item_id"))).get(meta_key, "")).to_lower()
		if it_type != "":
			t = it_type
	return [t]


static func _species_crowned_on_battle_start(ctx: Dictionary, req_item_id: int, form_pid: int, swap_move_id: int) -> Variant:
	# R8: data/conditions.ts:882-941 (species:888 item 1161 -> 10188/#781; species:889 item 1162 -> 10189/#782)
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	if pkmn == null or int(pkmn.get("item_id")) != req_item_id:
		return EventCoreRef.NO_CHANGE
	if not bool(pkmn.call("forme_change", form_pid, null, true)):
		return EventCoreRef.NO_CHANGE
	var base_moves: Array = pkmn.get("base_moves")
	var pp_ups: Array = pkmn.get("pp_ups")
	for i in range(base_moves.size()):
		if int((base_moves[i] as Dictionary).get("move_id", 0)) == 442:
			var mv: Dictionary = battle.call("lookup_move", swap_move_id)
			var ups: int = int(pp_ups[i]) if i < pp_ups.size() else 0
			var pp: int = int(battle.call("calculate_pp", mv, ups))
			base_moves[i] = {
				"move_id": swap_move_id,
				"pp": pp,
				"max_pp": pp,
				"disabled": false,
				"disabled_hidden": false,
				"disabled_source": "",
				"used": false,
			}
			pkmn.set("moves", base_moves.duplicate(false))
			break
	return EventCoreRef.NO_CHANGE
