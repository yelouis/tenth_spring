# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 field, weather, terrain, room, side (#694), and future-attack slot
# conditions translated from pokemon-showdown@0.11.11:
#   data/conditions.ts:379-423, 476-513, 546-591, 628-695, 729-751
#   data/moves.ts:843-872, 4424-4437, 4508-4551, 5061-5069, 7684-7726,
#     7765-7838, 9689-9702, 10767-10795, 12164-12206, 12469-12486,
#     14108-14152, 19944-19969, 20632-20649, 20973-21006
# Primal weathers stay out (Decision 36); #191 strong wind is weather:5.

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")

const GRASSY_WEAKENED_MOVES: Array[int] = [89, 222, 523]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/field_conditions.gd") as GDScript
	var ext := Callable(scr, "_item_ext_duration")

	# 4 Weathers (data/conditions.ts:476-513, 546-591, 628-695; items #262/#261/#260/#259 -> 8t)
	event_core.register_effect("weather:1", {
		"id": "weather:1", "effect_type": "Weather", "duration": 5, "duration_callback": ext.bind(262),
		"orders": {"onFieldResidual": 1},
		"callbacks": {"onWeatherModifyDamage": Callable(scr, "_weather_mod_dmg").bind(1, "water", "fire"), "onFieldResidual": Callable(scr, "_weather_on_residual").bind(0)},
	})
	event_core.register_effect("weather:2", {
		"id": "weather:2", "effect_type": "Weather", "duration": 5, "duration_callback": ext.bind(261),
		"orders": {"onFieldResidual": 1},
		"callbacks": {"onWeatherModifyDamage": Callable(scr, "_weather_mod_dmg").bind(2, "fire", "water"), "onImmunity": Callable(scr, "_weather2_on_immunity"), "onFieldResidual": Callable(scr, "_weather_on_residual").bind(0)},
	})
	event_core.register_effect("weather:3", {
		"id": "weather:3", "effect_type": "Weather", "duration": 5, "duration_callback": ext.bind(260),
		"priorities": {"onModifySpD": 10}, "orders": {"onFieldResidual": 1},
		"callbacks": {"onModifySpD": Callable(scr, "_weather3_on_modify_spd"), "onFieldResidual": Callable(scr, "_weather_on_residual").bind(3), "onWeather": Callable(scr, "_weather_chip_16").bind("weather:3")},
	})
	event_core.register_effect("weather:4", {
		"id": "weather:4", "effect_type": "Weather", "duration": 5, "duration_callback": ext.bind(259),
		"orders": {"onFieldResidual": 1},
		"callbacks": {"onFieldResidual": Callable(scr, "_weather_on_residual").bind(4), "onWeather": Callable(scr, "_weather_chip_16").bind("weather:4")},
	})
	# #191 strong wind (data/conditions.ts:729-751)
	event_core.register_effect("weather:5", {
		"id": "weather:5", "effect_type": "Weather", "duration": 0,
		"priorities": {"onEffectiveness": -1}, "orders": {"onFieldResidual": 1},
		"callbacks": {"onEffectiveness": Callable(scr, "_weather5_on_effectiveness"), "onFieldResidual": Callable(scr, "_weather_on_residual").bind(0)},
	})

	# 4 Terrains (data/moves.ts:4508, 7684, 12164, 14108; item #896 -> 8t)
	event_core.register_effect("terrain:1", {
		"id": "terrain:1", "effect_type": "Terrain", "duration": 5, "duration_callback": ext.bind(896),
		"priorities": {"onBasePower": 6}, "orders": {"onFieldResidual": 27}, "sub_orders": {"onFieldResidual": 7},
		"callbacks": {"onSetStatus": Callable(scr, "_terrain1_on_set_status"), "onTryAddVolatile": Callable(scr, "_terrain1_on_try_add_volatile"), "onBasePower": Callable(scr, "_terrain_boost_bp").bind("electric")},
	})
	event_core.register_effect("terrain:2", {
		"id": "terrain:2", "effect_type": "Terrain", "duration": 5, "duration_callback": ext.bind(896),
		"priorities": {"onBasePower": 6}, "orders": {"onResidual": 5, "onFieldResidual": 27}, "sub_orders": {"onResidual": 2, "onFieldResidual": 7},
		"callbacks": {"onBasePower": Callable(scr, "_terrain2_on_base_power"), "onResidual": Callable(scr, "_terrain2_on_residual")},
	})
	event_core.register_effect("terrain:3", {
		"id": "terrain:3", "effect_type": "Terrain", "duration": 5, "duration_callback": ext.bind(896),
		"priorities": {"onBasePower": 6}, "orders": {"onFieldResidual": 27}, "sub_orders": {"onFieldResidual": 7},
		"callbacks": {"onSetStatus": Callable(scr, "_terrain3_on_set_status"), "onTryAddVolatile": Callable(scr, "_terrain3_on_try_add_volatile"), "onBasePower": Callable(scr, "_terrain3_on_base_power")},
	})
	event_core.register_effect("terrain:4", {
		"id": "terrain:4", "effect_type": "Terrain", "duration": 5, "duration_callback": ext.bind(896),
		"priorities": {"onTryHit": 4, "onBasePower": 6}, "orders": {"onFieldResidual": 27}, "sub_orders": {"onFieldResidual": 7},
		"callbacks": {"onTryHit": Callable(scr, "_terrain4_on_try_hit"), "onBasePower": Callable(scr, "_terrain_boost_bp").bind("psychic")},
	})

	# 3 Rooms (data/moves.ts:19944, 20973, 10767)
	event_core.register_effect("cond_433", {
		"id": "cond_433", "effect_type": "Condition", "duration": 5,
		"orders": {"onFieldResidual": 27}, "sub_orders": {"onFieldResidual": 1},
		"callbacks": {"onFieldRestart": Callable(scr, "_room_on_restart").bind("cond_433")},
	})
	event_core.register_effect("cond_472", {
		"id": "cond_472", "effect_type": "Condition", "duration": 5,
		"orders": {"onFieldResidual": 27}, "sub_orders": {"onFieldResidual": 5},
		"callbacks": {"onModifyMove": Callable(scr, "_cond472_on_modify_move"), "onFieldRestart": Callable(scr, "_room_on_restart").bind("cond_472")},
	})
	event_core.register_effect("cond_478", {
		"id": "cond_478", "effect_type": "Condition", "duration": 5,
		"orders": {"onFieldResidual": 27}, "sub_orders": {"onFieldResidual": 6},
		"callbacks": {"onFieldStart": Callable(scr, "_cond478_on_field_start"), "onFieldRestart": Callable(scr, "_room_on_restart").bind("cond_478")},
	})

	# Field pseudo-weathers: #356, #300, #346, #587, #569, #497
	event_core.register_effect("cond_356", {
		"id": "cond_356", "effect_type": "Condition", "duration": 5,
		"priorities": {"onBeforeMove": 6}, "orders": {"onFieldResidual": 27}, "sub_orders": {"onFieldResidual": 2},
		"callbacks": {
			"onFieldStart": Callable(scr, "_cond356_on_field_start"), "onModifyAccuracy": Callable(scr, "_cond356_on_modify_accuracy"),
			"onDisableMove": Callable(scr, "_cond356_on_disable_move"), "onBeforeMove": Callable(scr, "_cond356_on_block_move").bind(false),
			"onModifyMove": Callable(scr, "_cond356_on_block_move").bind(true),
		},
	})
	event_core.register_effect("cond_300", {
		"id": "cond_300", "effect_type": "Condition", "duration": 5,
		"priorities": {"onBasePower": 1}, "orders": {"onFieldResidual": 27}, "sub_orders": {"onFieldResidual": 4},
		"callbacks": {"onBasePower": Callable(scr, "_sport_on_base_power").bind("electric")},
	})
	event_core.register_effect("cond_346", {
		"id": "cond_346", "effect_type": "Condition", "duration": 5,
		"priorities": {"onBasePower": 1}, "orders": {"onFieldResidual": 27}, "sub_orders": {"onFieldResidual": 3},
		"callbacks": {"onBasePower": Callable(scr, "_sport_on_base_power").bind("fire")},
	})
	event_core.register_effect("cond_587", {
		"id": "cond_587", "effect_type": "Condition", "duration": 2,
		"callbacks": {"onTrapPokemon": Callable(scr, "_cond587_on_trap_pokemon")},
	})
	event_core.register_effect("cond_569", {
		"id": "cond_569", "effect_type": "Condition", "duration": 1, "priorities": {"onModifyType": -2},
		"callbacks": {"onModifyType": Callable(scr, "_cond569_on_modify_type")},
	})
	event_core.register_effect("cond_497", {
		"id": "cond_497", "effect_type": "Condition", "duration": 2,
		"callbacks": {"onFieldStart": Callable(scr, "_cond497_on_field_start"), "onFieldRestart": Callable(scr, "_cond497_on_field_restart")},
	})

	# Side condition #694 (data/moves.ts:843-872; item #246 -> 8t) & slot future_move (data/conditions.ts:379-423)
	event_core.register_effect("cond_694", {
		"id": "cond_694", "effect_type": "Condition", "duration": 5, "duration_callback": Callable(scr, "_cond694_duration"),
		"orders": {"onSideResidual": 26}, "sub_orders": {"onSideResidual": 10},
		"callbacks": {"onAnyModifyDamage": Callable(scr, "_cond694_on_any_modify_damage")},
	})
	event_core.register_effect("future_move", {
		"id": "future_move", "effect_type": "Condition", "orders": {"onResidual": 3},
		"callbacks": {"onStart": Callable(scr, "_future_move_on_start"), "onResidual": Callable(scr, "_future_move_on_residual"), "onEnd": Callable(scr, "_future_move_on_end")},
	})


static func _is_grounded(pkmn: Object) -> bool:
	var g: Variant = pkmn.call("is_grounded")
	return g is bool and bool(g)


static func _item_ext_duration(_battle: Object, _target: Variant, source: Variant, _source_effect: Variant, ext_item_id: int) -> int:
	return 8 if (source is Object and (source as Object).has_method("has_item") and bool((source as Object).call("has_item", ext_item_id))) else 5


static func _cond694_duration(battle: Object, target: Variant, source: Variant, source_effect: Variant) -> int:
	# Item 246 extends cond_694 to 8 turns (data/moves.ts:845-850).
	# Institutional side rule (Plan §5.2, Decision 94): cond_694 lasts +2 turns (5->7, 8->10).
	var dur: int = _item_ext_duration(battle, target, source, source_effect, 246)
	if battle != null and bool(battle.call("has_place_side_rule", "screens_plus_2_turns")):
		dur += 2
	return dur


static func _weather_mod_dmg(ctx: Dictionary, req_wid: int, boost_type: String, weak_type: String) -> Variant:
	# data/conditions.ts:486-496, :556-570
	var defender: Variant = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if not (defender is Object) or int((defender as Object).call("effective_weather")) != req_wid:
		return EventCoreRef.NO_CHANGE
	var mtype: String = str(move.get("type", "")).to_lower()
	if mtype == boost_type: ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	elif mtype == weak_type: ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE


static func _weather2_on_immunity(ctx: Dictionary) -> Variant:
	# data/conditions.ts:579-582
	var pkmn: Variant = ctx["target"]
	if pkmn is Object and int((pkmn as Object).call("effective_weather")) == FieldStateRef.WEATHER_SUN and str(ctx["relay_var"]) == "status:%d" % StatsRef.STATUS_FRZ:
		return false
	return EventCoreRef.NO_CHANGE


static func _weather3_on_modify_spd(ctx: Dictionary) -> Variant:
	# data/conditions.ts:640-645
	var pkmn: Variant = ctx["target"]
	if pkmn is Object and bool((pkmn as Object).call("has_type", "rock")) and int((pkmn as Object).call("effective_weather")) == FieldStateRef.WEATHER_SAND:
		return EventCoreRef.modify(int(ctx["relay_var"]), 1.5)
	return EventCoreRef.NO_CHANGE


static func _weather_on_residual(ctx: Dictionary, req_wid: int) -> Variant:
	var battle: Object = ctx["battle"]
	var fld: Object = battle.get("field")
	var cur_wid: int = int(fld.get("weather_id")) if fld != null else 0
	if cur_wid > 0:
		# data/conditions.ts:507,585,656,686,745
		battle.call("emit_event", "weather", {"weather_id": cur_wid, "phase": "upkeep"})
	if req_wid <= 0 or bool(fld.call("is_weather", req_wid)):
		ctx["event_core"].each_event(battle, "Weather")
	return EventCoreRef.NO_CHANGE


static func _weather_chip_16(ctx: Dictionary, eff_key: String) -> Variant:
	var pkmn: Object = ctx["target"]
	ctx["battle"].call("damage", float(int(pkmn.get("max_hp"))) / 16.0, pkmn, null, ctx["event_core"].get_effect(eff_key))
	return EventCoreRef.NO_CHANGE


static func _weather5_on_effectiveness(ctx: Dictionary) -> Variant:
	# data/conditions.ts:734-739: clear super-effective hits on Flying type
	var mv: Variant = ctx["effect"]
	if mv is Dictionary and EventCoreRef.effect_type_of(mv as Dictionary) == "Move" \
		and str((mv as Dictionary).get("damage_class", "")).to_lower() != "status" \
		and str(ctx["source"]).to_lower() == "flying" and int(ctx["relay_var"]) > 0:
		return 0
	return EventCoreRef.NO_CHANGE


static func _terrain_boost_bp(ctx: Dictionary, req_type: String) -> Variant:
	var attacker: Variant = ctx["target"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if attacker is Object and str(move.get("type", "")).to_lower() == req_type and _is_grounded(attacker) and not bool((attacker as Object).call("is_semi_invulnerable")):
		ctx["event_core"].chain_modify(ctx["battle"], 5325, 4096)
	return EventCoreRef.NO_CHANGE


static func _terrain1_on_set_status(ctx: Dictionary) -> Variant:
	var target: Variant = ctx["target"]
	var rv: Variant = ctx["relay_var"]
	if target is Object and rv is Dictionary and str((rv as Dictionary).get("id", "")) == "status:%d" % StatsRef.STATUS_SLP and _is_grounded(target) and not bool((target as Object).call("is_semi_invulnerable")):
		return false
	return EventCoreRef.NO_CHANGE


static func _terrain1_on_try_add_volatile(ctx: Dictionary) -> Variant:
	var target: Variant = ctx["target"]
	var rv: Variant = ctx["relay_var"]
	if target is Object and _is_grounded(target) and not bool((target as Object).call("is_semi_invulnerable")) and rv is Dictionary and str((rv as Dictionary).get("id", "")) == "cond_281":
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE


static func _terrain2_on_base_power(ctx: Dictionary) -> Variant:
	var attacker: Variant = ctx["target"]
	var defender: Variant = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if int(move.get("id", 0)) in GRASSY_WEAKENED_MOVES and defender is Object and _is_grounded(defender) and not bool((defender as Object).call("is_semi_invulnerable")):
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
		return EventCoreRef.NO_CHANGE
	if str(move.get("type", "")).to_lower() == "grass" and attacker is Object and _is_grounded(attacker):
		ctx["event_core"].chain_modify(ctx["battle"], 5325, 4096)
	return EventCoreRef.NO_CHANGE


static func _terrain2_on_residual(ctx: Dictionary) -> Variant:
	var pkmn: Variant = ctx["target"]
	if pkmn is Object and _is_grounded(pkmn) and not bool((pkmn as Object).call("is_semi_invulnerable")):
		ctx["battle"].call("heal", float(int((pkmn as Object).get("max_hp"))) / 16.0, pkmn, pkmn)
	return EventCoreRef.NO_CHANGE


static func _terrain3_on_set_status(ctx: Dictionary) -> Variant:
	var target: Variant = ctx["target"]
	return false if (target is Object and _is_grounded(target) and not bool((target as Object).call("is_semi_invulnerable"))) else EventCoreRef.NO_CHANGE


static func _terrain3_on_try_add_volatile(ctx: Dictionary) -> Variant:
	var target: Variant = ctx["target"]
	var rv: Variant = ctx["relay_var"]
	if target is Object and _is_grounded(target) and not bool((target as Object).call("is_semi_invulnerable")) and rv is Dictionary and str((rv as Dictionary).get("id", "")) == "confusion":
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE


static func _terrain3_on_base_power(ctx: Dictionary) -> Variant:
	var defender: Variant = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if str(move.get("type", "")).to_lower() == "dragon" and defender is Object and _is_grounded(defender) and not bool((defender as Object).call("is_semi_invulnerable")):
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE


static func _terrain4_on_try_hit(ctx: Dictionary) -> Variant:
	var target: Variant = ctx["target"]
	var source: Variant = ctx["source"]
	var eff: Variant = ctx["effect"]
	if eff is Dictionary and (float((eff as Dictionary).get("priority", 0)) <= 0.1 or str((eff as Dictionary).get("target", "")) == "self"):
		return EventCoreRef.NO_CHANGE
	if not (target is Object) or bool((target as Object).call("is_semi_invulnerable")) or (source is Object and bool((target as Object).call("is_ally", source))) or not _is_grounded(target):
		return EventCoreRef.NO_CHANGE
	return EventCoreRef.NULL


static func _room_on_restart(ctx: Dictionary, cond_id: String) -> Variant:
	(ctx["battle"].get("field") as Object).call("remove_pseudo_weather", cond_id)
	return EventCoreRef.NO_CHANGE


static func _cond472_on_modify_move(ctx: Dictionary) -> Variant:
	var move: Variant = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	if move is Dictionary:
		var oos: String = str((move as Dictionary).get("override_offensive_stat", ""))
		if oos == "def": (move as Dictionary)["override_offensive_stat"] = "spd"
		elif oos == "spd": (move as Dictionary)["override_offensive_stat"] = "def"
	return EventCoreRef.NO_CHANGE


static func _cond478_on_field_start(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var ec: Object = ctx["event_core"]
	for mon in (battle.call("get_all_active") as Array):
		var iid: int = int(mon.get("item_id"))
		if iid > 0: ec.single_event(battle, "End", ec.get_effect("item:%d" % iid), mon.get("item_state"), mon)
	return EventCoreRef.NO_CHANGE


static func _cond356_on_field_start(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var q: Object = battle.get("queue")
	for pkmn in (battle.call("get_all_active") as Array):
		if bool(pkmn.call("remove_volatile", "cond_340")) or bool(pkmn.call("remove_volatile", "cond_19")):
			if q != null: q.call("cancel_move", pkmn)
			pkmn.call("remove_volatile", "two_turn_move")
		var vols: Dictionary = pkmn.get("volatiles")
		if vols.has("cond_507"):
			if q != null: q.call("cancel_move", pkmn)
			pkmn.call("remove_volatile", "cond_507")
			pkmn.call("remove_volatile", "two_turn_move")
		pkmn.call("erase_volatile_logged", "cond_393", false)
		pkmn.call("erase_volatile_logged", "cond_477", false)
	return EventCoreRef.NO_CHANGE


static func _cond356_on_modify_accuracy(ctx: Dictionary) -> Variant:
	var acc: Variant = ctx["relay_var"]
	if acc is int or acc is float: ctx["event_core"].chain_modify(ctx["battle"], 6840, 4096)
	return EventCoreRef.NO_CHANGE


static func _cond356_on_disable_move(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	for ms in (pkmn.get("moves") as Array):
		var mid: int = int((ms as Dictionary).get("move_id", 0))
		if BattleActionsRef._has_flag(battle.call("lookup_move", mid), "gravity"): pkmn.call("disable_move", mid)
	return EventCoreRef.NO_CHANGE


static func _cond356_on_block_move(ctx: Dictionary, from_modify: bool) -> Variant:
	var mv_v: Variant = (ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]) if from_modify else ctx["effect"]
	if mv_v is Dictionary and BattleActionsRef._has_flag(mv_v as Dictionary, "gravity"):
		var pkmn: Object = ctx["target"]
		ctx["battle"].call("record_action", {"side": int((pkmn.get("side") as Object).get("id")), "kind": "cant", "volatile": "cond_356"})
		return false
	return EventCoreRef.NO_CHANGE


static func _sport_on_base_power(ctx: Dictionary, req_type: String) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if str(move.get("type", "")).to_lower() == req_type: ctx["event_core"].chain_modify(ctx["battle"], 1352, 4096)
	return EventCoreRef.NO_CHANGE


static func _cond587_on_trap_pokemon(ctx: Dictionary) -> Variant:
	if ctx["target"] is Object: (ctx["target"] as Object).call("try_trap")
	return EventCoreRef.NO_CHANGE


static func _cond569_on_modify_type(ctx: Dictionary) -> Variant:
	var move: Variant = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	if move is Dictionary and str((move as Dictionary).get("type", "")).to_lower() == "normal":
		(move as Dictionary)["type"] = "electric"
	return EventCoreRef.NO_CHANGE


static func _cond497_on_field_start(ctx: Dictionary) -> Variant:
	(ctx["state"] as Dictionary)["multiplier"] = 1
	return EventCoreRef.NO_CHANGE


static func _cond497_on_field_restart(ctx: Dictionary) -> Variant:
	var st: Dictionary = ctx["state"]
	if int(st.get("duration", 0)) != 2:
		st["duration"] = 2
		if int(st.get("multiplier", 1)) < 5: st["multiplier"] = int(st.get("multiplier", 1)) + 1
	return EventCoreRef.NO_CHANGE


static func _cond694_on_any_modify_damage(ctx: Dictionary) -> Variant:
	# data/moves.ts:851-863
	var attacker: Variant = ctx["target"]
	var defender: Variant = ctx["source"]
	var holder_side: Object = ctx["effect_holder"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if not (defender is Object) or not (attacker is Object) or defender == attacker or not bool(holder_side.call("has_ally", defender)):
		return EventCoreRef.NO_CHANGE
	var d_side: Object = (defender as Object).get("side")
	var cat: String = str(move.get("damage_class", "physical")).to_lower()
	if d_side != null and ((not (d_side.call("get_side_condition", "cond_115") as Dictionary).is_empty() and cat == "physical") or (not (d_side.call("get_side_condition", "cond_113") as Dictionary).is_empty() and cat == "special")):
		return EventCoreRef.NO_CHANGE
	if not bool(((defender as Object).call("get_move_hit_data", move) as Dictionary).get("crit", false)) and not bool(move.get("infiltrates", false)):
		if int(ctx["battle"].get("active_per_half")) > 1: ctx["event_core"].chain_modify(ctx["battle"], 2732, 4096)
		else: ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE


static func _future_move_on_start(ctx: Dictionary) -> Variant:
	# data/conditions.ts:382-388
	var st: Dictionary = ctx["state"]
	if ctx["target"] is Object: st["target_slot"] = str((ctx["target"] as Object).call("get_slot"))
	st["ending_turn"] = (int(ctx["battle"].get("turn")) - 1) + 2
	return EventCoreRef.NO_CHANGE


static func _future_move_on_residual(ctx: Dictionary) -> Variant:
	# data/conditions.ts:390-393
	var battle: Object = ctx["battle"]
	var target: Variant = ctx["target"]
	var st: Dictionary = ctx["state"]
	if int(battle.call("get_overflowed_turn_count")) < int(st.get("ending_turn", 0)):
		return EventCoreRef.NO_CHANGE
	var slot_target: Variant = battle.call("get_at_slot", str(st.get("target_slot", "")))
	if slot_target == null: slot_target = target
	var t_side: Object = (target as Object).get("side") if target is Object else null
	if t_side != null: t_side.call("remove_slot_condition", slot_target, "future_move")
	return EventCoreRef.NO_CHANGE


static func _future_move_on_end(ctx: Dictionary) -> Variant:
	# data/conditions.ts:394-422
	var battle: Object = ctx["battle"]
	var target: Variant = ctx["target"]
	var st: Dictionary = ctx["state"]
	var sr: Variant = st.get("source_ref", null)
	var src: Object = (sr as WeakRef).get_ref() as Object if sr is WeakRef else (sr as Object if sr is Object else null)
	if not (target is Object) or bool((target as Object).get("fainted")) or src == null or target == src:
		return EventCoreRef.NO_CHANGE
	battle.set("_last_move_record", {})
	(target as Object).call("remove_volatile", "cond_182")
	(target as Object).call("remove_volatile", "cond_203")
	var raw_md: Variant = st.get("move_data", {})
	var hit_move: Dictionary = (raw_md as Dictionary).duplicate(true) if raw_md is Dictionary else {}
	if hit_move.is_empty():
		var mid: int = int(st.get("move_id", 248))
		hit_move = (battle.call("lookup_move", mid) as Dictionary).duplicate(true)
		if mid == 248: hit_move["ignore_immunity"] = false
	hit_move["effect_type"] = "Move"
	hit_move["no_move_callbacks"] = true
	if bool(src.call("has_ability", 151)) and int(battle.get("gen")) >= 6: hit_move["infiltrates"] = true
	if bool(src.call("has_ability", 96)) and int(battle.get("gen")) >= 6: hit_move["type"] = "normal"
	BattleActionsRef.try_spread_move_hit(battle, [target], src, hit_move, true)
	if bool(src.get("is_active")) and bool(src.call("has_item", 247)) and int(battle.get("gen")) >= 5:
		var item_eff: Dictionary = ctx["event_core"].get_effect("item:247")
		ctx["event_core"].single_event(battle, "AfterMoveSecondarySelf", item_eff, src.get("item_state"), src, target, item_eff)
	battle.set("active_move", {})
	battle.call("check_win")
	return EventCoreRef.NO_CHANGE
