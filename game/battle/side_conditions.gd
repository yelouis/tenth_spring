# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 side conditions, slot conditions, entry hazards, and guard volatiles
# translated from pokemon-showdown@0.11.11 data/moves.ts and data/mods/gen8/moves.ts.
# Keys:
#   Side: cond_113, cond_115, cond_219, cond_54, cond_366, cond_381,
#         cond_191, cond_390, cond_446, cond_564, cond_469, cond_501, cond_561, cond_578
#   Slot: cond_273
#   Volatiles: cond_182 (shared by #182/#197), cond_203, cond_588, cond_596, cond_661, cond_792

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")

const HAZARD_191_AMOUNTS: Array[int] = [0, 3, 4, 6]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/side_conditions.gd") as GDScript

	# #113 (data/moves.ts:10318-10358): Special halving screen, order 26 sub-order 2
	event_core.register_effect("cond_113", {
		"id": "cond_113",
		"effect_type": "Condition",
		"duration": 5,
		"duration_callback": Callable(scr, "_screen_duration"),
		"orders": {"onSideResidual": 26},
		"sub_orders": {"onSideResidual": 2},
		"callbacks": {
			"onAnyModifyDamage": Callable(scr, "_cond113_on_any_modify_damage"),
		},
	})

	# #115 (data/moves.ts:14837-14877): Physical halving screen, order 26 sub-order 1
	event_core.register_effect("cond_115", {
		"id": "cond_115",
		"effect_type": "Condition",
		"duration": 5,
		"duration_callback": Callable(scr, "_screen_duration"),
		"orders": {"onSideResidual": 26},
		"sub_orders": {"onSideResidual": 1},
		"callbacks": {
			"onAnyModifyDamage": Callable(scr, "_cond115_on_any_modify_damage"),
		},
	})

	# #219 (data/moves.ts:15570-15625): status & confusion ward, order 26 sub-order 3
	event_core.register_effect("cond_219", {
		"id": "cond_219",
		"effect_type": "Condition",
		"duration": 5,
		"orders": {"onSideResidual": 26},
		"sub_orders": {"onSideResidual": 3},
		"callbacks": {
			"onSetStatus": Callable(scr, "_cond219_on_set_status"),
			"onTryAddVolatile": Callable(scr, "_cond219_on_try_add_volatile"),
		},
	})

	# #54 (data/moves.ts:12074-12115): negative-boost ward, order 26 sub-order 4
	event_core.register_effect("cond_54", {
		"id": "cond_54",
		"effect_type": "Condition",
		"duration": 5,
		"orders": {"onSideResidual": 26},
		"sub_orders": {"onSideResidual": 4},
		"callbacks": {
			"onTryBoost": Callable(scr, "_cond54_on_try_boost"),
		},
	})

	# #366 (data/moves.ts:18869-18908): Speed x2, 4 turns, order 26 sub-order 5
	event_core.register_effect("cond_366", {
		"id": "cond_366",
		"effect_type": "Condition",
		"duration": 4,
		"orders": {"onSideResidual": 26},
		"sub_orders": {"onSideResidual": 5},
		"callbacks": {
			"onModifySpe": Callable(scr, "_cond366_on_modify_spe"),
		},
	})

	# #381 (data/moves.ts:10504-10531): crit ward, 5 turns, order 26 sub-order 6
	event_core.register_effect("cond_381", {
		"id": "cond_381",
		"effect_type": "Condition",
		"duration": 5,
		"orders": {"onSideResidual": 26},
		"sub_orders": {"onSideResidual": 6},
		"callbacks": {
			"onCriticalHit": Callable(scr, "_cond381_on_critical_hit"),
		},
	})

	# #273 (data/moves.ts:20909-20945): delayed slot heal, residual order 4
	event_core.register_effect("cond_273", {
		"id": "cond_273",
		"effect_type": "Condition",
		"orders": {"onResidual": 4},
		"callbacks": {
			"onStart": Callable(scr, "_cond273_on_start"),
			"onResidual": Callable(scr, "_cond273_on_residual"),
			"onEnd": Callable(scr, "_cond273_on_end"),
		},
	})

	# #191 (data/moves.ts:17494-17525): 3-layer grounded entry hazard
	event_core.register_effect("cond_191", {
		"id": "cond_191",
		"effect_type": "Condition",
		"callbacks": {
			"onSideStart": Callable(scr, "_cond191_on_side_start"),
			"onSideRestart": Callable(scr, "_cond191_on_side_restart"),
			"onSwitchIn": Callable(scr, "_cond191_on_switch_in"),
		},
	})

	# #390 (data/moves.ts:19743-19782): 2-layer grounded poison entry hazard
	event_core.register_effect("cond_390", {
		"id": "cond_390",
		"effect_type": "Condition",
		"callbacks": {
			"onSideStart": Callable(scr, "_cond390_on_side_start"),
			"onSideRestart": Callable(scr, "_cond390_on_side_restart"),
			"onSwitchIn": Callable(scr, "_cond390_on_switch_in"),
		},
	})

	# #446 (data/moves.ts:17808-17833): Rock-effectiveness entry hazard
	event_core.register_effect("cond_446", {
		"id": "cond_446",
		"effect_type": "Condition",
		"callbacks": {
			"onSwitchIn": Callable(scr, "_cond446_on_switch_in"),
		},
	})

	# #564 (data/mods/gen8/moves.ts:643-652): Gen 8 Speed -1 grounded entry hazard
	event_core.register_effect("cond_564", {
		"id": "cond_564",
		"effect_type": "Condition",
		"callbacks": {
			"onSwitchIn": Callable(scr, "_cond564_on_switch_in"),
		},
	})

	# #182 / #197 (data/moves.ts:13964-14008, :3527-3548): base guard volatile
	event_core.register_effect("cond_182", {
		"id": "cond_182",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onTryHit": 3},
		"callbacks": {
			"onTryHit": Callable(scr, "_cond182_on_try_hit"),
		},
	})

	# #203 (data/moves.ts:4806-4840): 1 HP survival volatile
	event_core.register_effect("cond_203", {
		"id": "cond_203",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onDamage": -10},
		"callbacks": {
			"onDamage": Callable(scr, "_cond203_on_damage"),
		},
	})

	# #588 (data/moves.ts:9908-9961): guard (passes Status) + contact Atk -1
	event_core.register_effect("cond_588", {
		"id": "cond_588",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onTryHit": 3},
		"callbacks": {
			"onTryHit": Callable(scr, "_cond588_on_try_hit"),
		},
	})

	# #596 (data/moves.ts:17526-17578): guard + contact 1/8 damage
	event_core.register_effect("cond_596", {
		"id": "cond_596",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onTryHit": 3},
		"callbacks": {
			"onTryHit": Callable(scr, "_cond596_on_try_hit"),
		},
	})

	# #661 (data/moves.ts:985-1037): guard + contact poison
	event_core.register_effect("cond_661", {
		"id": "cond_661",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onTryHit": 3},
		"callbacks": {
			"onTryHit": Callable(scr, "_cond661_on_try_hit"),
		},
	})

	# #792 (data/moves.ts:12876-12927): guard (passes Status) + contact Def -2
	event_core.register_effect("cond_792", {
		"id": "cond_792",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onTryHit": 3},
		"callbacks": {
			"onTryHit": Callable(scr, "_cond792_on_try_hit"),
		},
	})

	# #469 (data/moves.ts:20818-20840): spread-move side guard
	event_core.register_effect("cond_469", {
		"id": "cond_469",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onTryHit": 4},
		"callbacks": {
			"onTryHit": Callable(scr, "_cond469_on_try_hit"),
		},
	})

	# #501 (data/moves.ts:14500-14521): positive-priority side guard
	event_core.register_effect("cond_501", {
		"id": "cond_501",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onTryHit": 4},
		"callbacks": {
			"onTryHit": Callable(scr, "_cond501_on_try_hit"),
		},
	})

	# #561 (data/moves.ts:11005-11024): damaging-move side guard
	event_core.register_effect("cond_561", {
		"id": "cond_561",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onTryHit": 3},
		"callbacks": {
			"onTryHit": Callable(scr, "_cond561_on_try_hit"),
		},
	})

	# #578 (data/moves.ts:3157-3168): status-move side guard
	event_core.register_effect("cond_578", {
		"id": "cond_578",
		"effect_type": "Condition",
		"duration": 1,
		"priorities": {"onTryHit": 3},
		"callbacks": {
			"onTryHit": Callable(scr, "_cond578_on_try_hit"),
		},
	})


static func _resolve_source(st: Dictionary) -> Object:
	var sr: Variant = st.get("source_ref", null)
	if sr is WeakRef:
		return (sr as WeakRef).get_ref() as Object
	return sr as Object if sr is Object else null


static func _is_pkmn_grounded(pkmn: Object) -> bool:
	var g: Variant = pkmn.call("is_grounded")
	return g is bool and bool(g)


static func _screen_duration(battle: Object, _target: Variant, source: Variant, _source_effect: Variant) -> int:
	# Item 246 extends screens to 8 turns (data/moves.ts:10331, :14850).
	# Institutional side rule (Plan §5.2, Decision 94): cond_113/cond_115 last +2 turns (5->7, 8->10).
	var dur: int = 8 if (source is Object and (source as Object).has_method("has_item") and bool((source as Object).call("has_item", 246))) else 5
	if battle != null and bool(battle.call("has_place_side_rule", "screens_plus_2_turns")):
		dur += 2
	return dur


static func _screen_modify_damage(ctx: Dictionary, req_category: String) -> Variant:
	var attacker: Variant = ctx["target"]
	var defender: Variant = ctx["source"]
	var holder_side: Object = ctx["effect_holder"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if not (defender is Object) or not (attacker is Object) or defender == attacker:
		return EventCoreRef.NO_CHANGE
	if not bool(holder_side.call("has_ally", defender)):
		return EventCoreRef.NO_CHANGE
	if str(move.get("damage_class", "physical")).to_lower() != req_category:
		return EventCoreRef.NO_CHANGE
	var mhd: Dictionary = (defender as Object).call("get_move_hit_data", move)
	if not bool(mhd.get("crit", false)) and not bool(move.get("infiltrates", false)):
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE


static func _cond113_on_any_modify_damage(ctx: Dictionary) -> Variant:
	return _screen_modify_damage(ctx, "special")


static func _cond115_on_any_modify_damage(ctx: Dictionary) -> Variant:
	return _screen_modify_damage(ctx, "physical")


static func _cond219_on_set_status(ctx: Dictionary) -> Variant:
	# data/moves.ts:15589-15600
	var target: Variant = ctx["target"]
	var source: Variant = ctx["source"]
	var eff: Variant = ctx["effect"]
	if not (eff is Dictionary) or (eff as Dictionary).is_empty() or not (source is Object) or not (target is Object):
		return EventCoreRef.NO_CHANGE
	var eff_d: Dictionary = eff
	if str(eff_d.get("id", "")) == "cond_281":
		return EventCoreRef.NO_CHANGE
	if EventCoreRef.effect_type_of(eff_d) == "Move" and bool(eff_d.get("infiltrates", false)) and not bool((target as Object).call("is_ally", source)):
		return EventCoreRef.NO_CHANGE
	if target != source:
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE


static func _cond219_on_try_add_volatile(ctx: Dictionary) -> Variant:
	# data/moves.ts:15601-15608
	var target: Variant = ctx["target"]
	var source: Variant = ctx["source"]
	var eff: Variant = ctx["effect"]
	if not (eff is Dictionary) or (eff as Dictionary).is_empty() or not (source is Object) or not (target is Object):
		return EventCoreRef.NO_CHANGE
	var eff_d: Dictionary = eff
	if EventCoreRef.effect_type_of(eff_d) == "Move" and bool(eff_d.get("infiltrates", false)) and not bool((target as Object).call("is_ally", source)):
		return EventCoreRef.NO_CHANGE
	var rv: Variant = ctx["relay_var"]
	var vol_id: String = str((rv as Dictionary).get("id", "")) if rv is Dictionary else ""
	if (vol_id == "confusion" or vol_id == "cond_281") and target != source:
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE


static func _cond54_on_try_boost(ctx: Dictionary) -> Variant:
	# data/moves.ts:12086-12101
	var target: Variant = ctx["target"]
	var source: Variant = ctx["source"]
	var eff: Variant = ctx["effect"]
	if eff is Dictionary and EventCoreRef.effect_type_of(eff as Dictionary) == "Move" and bool((eff as Dictionary).get("infiltrates", false)):
		if target is Object and source is Object and not bool((target as Object).call("is_ally", source)):
			return EventCoreRef.NO_CHANGE
	if source is Object and target is Object and target != source and ctx["relay_var"] is Dictionary:
		var bmap: Dictionary = ctx["relay_var"]
		var to_del: Array = []
		for k in bmap.keys():
			if int(bmap[k]) < 0:
				to_del.append(k)
		for k in to_del:
			bmap.erase(k)
	return EventCoreRef.NO_CHANGE


static func _cond366_on_modify_spe(ctx: Dictionary) -> Variant:
	# data/moves.ts:18895-18897
	ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE


static func _cond381_on_critical_hit(_ctx: Dictionary) -> Variant:
	# data/moves.ts:10520
	return false


static func _cond273_on_start(ctx: Dictionary) -> Variant:
	# data/moves.ts:20920-20926
	var battle: Object = ctx["battle"]
	var st: Dictionary = ctx["state"]
	var src: Variant = ctx["source"]
	st["hp"] = float(int((src as Object).get("max_hp"))) / 2.0 if src is Object else 0.0
	st["starting_turn"] = int(battle.call("get_overflowed_turn_count"))
	return EventCoreRef.NO_CHANGE


static func _cond273_on_residual(ctx: Dictionary) -> Variant:
	# data/moves.ts:20928-20931
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var st: Dictionary = ctx["state"]
	if int(battle.call("get_overflowed_turn_count")) <= int(st.get("starting_turn", 0)):
		return EventCoreRef.NO_CHANGE
	var slot_target: Variant = battle.call("get_at_slot", str(st.get("source_slot", "")))
	if slot_target == null:
		slot_target = target
	var t_side: Object = target.get("side")
	if t_side != null:
		t_side.call("remove_slot_condition", slot_target, "cond_273")
	return EventCoreRef.NO_CHANGE


static func _cond273_on_end(ctx: Dictionary) -> Variant:
	# data/moves.ts:20932-20939
	var battle: Object = ctx["battle"]
	var target: Variant = ctx["target"]
	var st: Dictionary = ctx["state"]
	if target is Object and not bool((target as Object).get("fainted")):
		battle.call("heal", st.get("hp", 0.0), target, target)
	return EventCoreRef.NO_CHANGE


static func _cond191_on_side_start(ctx: Dictionary) -> Variant:
	(ctx["state"] as Dictionary)["layers"] = 1
	return EventCoreRef.NO_CHANGE


static func _cond191_on_side_restart(ctx: Dictionary) -> Variant:
	var st: Dictionary = ctx["state"]
	var layers: int = int(st.get("layers", 0))
	if layers >= 3:
		return false
	st["layers"] = layers + 1
	return EventCoreRef.NO_CHANGE


static func _cond191_on_switch_in(ctx: Dictionary) -> Variant:
	# data/moves.ts:17515-17519 (item 1178 blocks hazard)
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var st: Dictionary = ctx["state"]
	if not _is_pkmn_grounded(pkmn) or bool(pkmn.call("has_item", 1178)):
		return EventCoreRef.NO_CHANGE
	var layers: int = clampi(int(st.get("layers", 1)), 0, 3)
	battle.call("damage", float(HAZARD_191_AMOUNTS[layers] * int(pkmn.get("max_hp"))) / 24.0)
	return EventCoreRef.NO_CHANGE


static func _cond390_on_side_start(ctx: Dictionary) -> Variant:
	(ctx["state"] as Dictionary)["layers"] = 1
	return EventCoreRef.NO_CHANGE


static func _cond390_on_side_restart(ctx: Dictionary) -> Variant:
	var st: Dictionary = ctx["state"]
	var layers: int = int(st.get("layers", 0))
	if layers >= 2:
		return false
	st["layers"] = layers + 1
	return EventCoreRef.NO_CHANGE


static func _cond390_on_switch_in(ctx: Dictionary) -> Variant:
	# data/moves.ts:19764-19776
	var pkmn: Object = ctx["target"]
	var st: Dictionary = ctx["state"]
	if not _is_pkmn_grounded(pkmn):
		return EventCoreRef.NO_CHANGE
	var p_side: Object = pkmn.get("side")
	if bool(pkmn.call("has_type", "poison")):
		if p_side != null:
			p_side.call("remove_side_condition", "cond_390")
	elif bool(pkmn.call("has_type", "steel")) or bool(pkmn.call("has_item", 1178)):
		pass
	else:
		var foe_side: Object = p_side.call("foe_side") if p_side != null else null
		var foe_act: Object = foe_side.call("active_battler") if foe_side != null else null
		var status_id: int = StatsRef.STATUS_TOX if int(st.get("layers", 1)) >= 2 else StatsRef.STATUS_PSN
		pkmn.call("try_set_status", status_id, foe_act)
	return EventCoreRef.NO_CHANGE


static func _cond446_on_switch_in(ctx: Dictionary) -> Variant:
	# data/moves.ts:17823-17827
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	if bool(pkmn.call("has_item", 1178)):
		return EventCoreRef.NO_CHANGE
	var mv446: Dictionary = battle.call("lookup_move", 446)
	if mv446.is_empty() or str(mv446.get("type", "")) == "":
		mv446 = {"id": 446, "type": "rock", "effect_type": "Move"}
	var type_mod: int = StatsRef.clamp_int(int(pkmn.call("run_effectiveness", mv446)), -6, 6)
	battle.call("damage", float(int(pkmn.get("max_hp"))) * pow(2.0, float(type_mod)) / 8.0)
	return EventCoreRef.NO_CHANGE


static func _cond564_on_switch_in(ctx: Dictionary) -> Variant:
	# Gen 8 version: data/mods/gen8/moves.ts:643-652 (uses effectState.source, not foe.active[0])
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var st: Dictionary = ctx["state"]
	if not _is_pkmn_grounded(pkmn) or bool(pkmn.call("has_item", 1178)):
		return EventCoreRef.NO_CHANGE
	var src: Object = _resolve_source(st)
	var mv564: Dictionary = battle.call("lookup_move", 564)
	if mv564.is_empty():
		mv564 = {"id": 564, "effect_type": "Move"}
	battle.call("boost", {"spe": -1}, pkmn, src, mv564)
	return EventCoreRef.NO_CHANGE


static func _protect_try_hit(ctx: Dictionary, block_status: bool, contact_move_id: int) -> Variant:
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var source: Object = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if bool(battle.call("check_move_bypasses_protect", move, source, target, block_status)):
		return EventCoreRef.NO_CHANGE
	if bool(move.get("smart_target", false)):
		move["smart_target"] = false
	else:
		battle.call("mark_last_move", "protected", true)
	var s_vols: Dictionary = source.get("volatiles")
	if s_vols.has("locked_move") and int((s_vols["locked_move"] as Dictionary).get("duration", 0)) == 2:
		source.call("erase_volatile_logged", "locked_move", true)
	if contact_move_id > 0 and bool(battle.call("check_move_makes_contact", move, source, target)):
		if contact_move_id == 588:
			var mv588: Dictionary = battle.call("lookup_move", 588)
			if mv588.is_empty():
				mv588 = {"id": 588, "effect_type": "Move"}
			battle.call("boost", {"atk": -1}, source, target, mv588)
		elif contact_move_id == 596:
			battle.call("damage", float(int(source.get("max_hp"))) / 8.0, source, target)
		elif contact_move_id == 661:
			source.call("try_set_status", StatsRef.STATUS_PSN, target)
		elif contact_move_id == 792:
			var mv792: Dictionary = battle.call("lookup_move", 792)
			if mv792.is_empty():
				mv792 = {"id": 792, "effect_type": "Move"}
			battle.call("boost", {"def": -2}, source, target, mv792)
	return EventCoreRef.NOT_FAIL


static func _cond182_on_try_hit(ctx: Dictionary) -> Variant:
	return _protect_try_hit(ctx, true, 0)


static func _cond203_on_damage(ctx: Dictionary) -> Variant:
	# data/moves.ts:4828-4834
	var target: Object = ctx["target"]
	var eff: Variant = ctx["effect"]
	var dmg: int = int(ctx["relay_var"])
	if eff is Dictionary and EventCoreRef.effect_type_of(eff as Dictionary) == "Move" and dmg >= int(target.get("hp")):
		# data/moves.ts:4832
		(ctx["battle"] as Object).call("emit_event", "activate", {"cond": "cond_203"}, target)
		return int(target.get("hp")) - 1
	return EventCoreRef.NO_CHANGE


static func _cond588_on_try_hit(ctx: Dictionary) -> Variant:
	return _protect_try_hit(ctx, false, 588)


static func _cond596_on_try_hit(ctx: Dictionary) -> Variant:
	return _protect_try_hit(ctx, true, 596)


static func _cond661_on_try_hit(ctx: Dictionary) -> Variant:
	return _protect_try_hit(ctx, true, 661)


static func _cond792_on_try_hit(ctx: Dictionary) -> Variant:
	return _protect_try_hit(ctx, false, 792)


static func _side_guard_try_hit(ctx: Dictionary, check_protect: bool, block_status: bool, reset_locked: bool) -> Variant:
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var source: Variant = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if check_protect and bool(battle.call("check_move_bypasses_protect", move, source, target, block_status)):
		return EventCoreRef.NO_CHANGE
	battle.call("mark_last_move", "protected", true)
	if reset_locked and source is Object:
		var s_vols: Dictionary = (source as Object).get("volatiles")
		if s_vols.has("locked_move") and int((s_vols["locked_move"] as Dictionary).get("duration", 0)) == 2:
			(source as Object).call("erase_volatile_logged", "locked_move", true)
	return EventCoreRef.NOT_FAIL


static func _cond469_on_try_hit(ctx: Dictionary) -> Variant:
	# data/moves.ts:20824-20839
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var mt: String = str(move.get("target", ""))
	if mt != "allAdjacent" and mt != "allAdjacentFoes":
		return EventCoreRef.NO_CHANGE
	return _side_guard_try_hit(ctx, true, true, true)


static func _cond501_on_try_hit(ctx: Dictionary) -> Variant:
	# data/moves.ts:14506-14520
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if float(move.get("priority", 0)) <= 0.1:
		return EventCoreRef.NO_CHANGE
	return _side_guard_try_hit(ctx, true, true, true)


static func _cond561_on_try_hit(ctx: Dictionary) -> Variant:
	# data/moves.ts:11011-11023
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if str(move.get("target", "")) == "self":
		return EventCoreRef.NO_CHANGE
	return _side_guard_try_hit(ctx, true, false, true)


static func _cond578_on_try_hit(ctx: Dictionary) -> Variant:
	# data/moves.ts:3163-3167
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var mt: String = str(move.get("target", ""))
	if mt == "self" or mt == "all" or str(move.get("damage_class", "")).to_lower() != "status":
		return EventCoreRef.NO_CHANGE
	return _side_guard_try_hit(ctx, false, true, false)
