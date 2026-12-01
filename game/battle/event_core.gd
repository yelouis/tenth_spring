# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Event core mirroring pokemon-showdown@0.11.11 sim/battle.ts:
#   runEvent (:758), singleEvent (:571), eachEvent (:465), priorityEvent (:943),
#   findEventHandlers (:1035), speedSort (:429), comparePriority (:404),
#   chainModify (:2318), modify (:2329), suppressingAbility (:365).

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

# Sentinels mirroring Showdown JS undefined / null / '' / HIT_SUBSTITUTE (sim/battle.ts:272-273, 912-923).
const NO_CHANGE: String = "__TS_EVENT_NO_CHANGE__"
const NULL: String = "__TS_EVENT_NULL__"
const NOT_FAIL: String = "__TS_EVENT_NOT_FAIL__"
const HIT_SUBSTITUTE: String = "__TS_EVENT_HIT_SUBSTITUTE__"
const DEFAULT_ORDER: int = 4294967296
const LEFT_TO_RIGHT_EVENTS: Array[String] = ["Invulnerability", "TryHit", "DamagingHit", "EntryHazard"]
const UNPREFIXED_EVENTS: Array[String] = ["BeforeTurn", "Update", "Weather", "WeatherChange", "TerrainChange"]

var _effects: Dictionary = {}
var last_depth_error: String = ""


static func chain_mod(prev_mod4096: int, next_mod4096: int) -> int:
	return (prev_mod4096 * next_mod4096 + 2048) >> 12


static func poke_round(value: int, mod4096: int) -> int:
	# Exact Gen 5-8 round half down: sim/battle.ts:2329-2340
	var prod: int = value * mod4096
	return (prod + 2047) / 4096


func register_effect(effect_key: String, effect_def: Dictionary) -> void:
	_effects[effect_key] = effect_def


func get_effect(effect_key: String) -> Dictionary:
	var eff: Variant = _effects.get(effect_key, {})
	return eff if eff is Dictionary else {}


func chain_modify(battle: Object, numerator: float, denominator: float = 1.0) -> void:
	# sim/battle.ts:2318-2327: single rule trunc(numerator * 4096 / denominator)
	var ev: Dictionary = battle.get("event")
	var prev_mod: int = int(ev.get("modifier", 4096))
	var next_mod: int = int(numerator * 4096.0 / denominator)
	ev["modifier"] = chain_mod(prev_mod, next_mod)


static func modify(value: int, numerator: float, denominator: float = 1.0) -> int:
	# sim/battle.ts:2329-2340
	var modifier: int = int(numerator * 4096.0 / denominator)
	return poke_round(value, modifier)


func final_modify(battle: Object, value: int) -> int:
	# sim/battle.ts:2378-2382: apply current modifier with poke_round and reset to 4096
	var ev: Dictionary = battle.get("event")
	var out: int = poke_round(value, int(ev.get("modifier", 4096)))
	ev["modifier"] = 4096
	return out


func modify_value(value: int, mod4096: int) -> int:
	return poke_round(value, mod4096)


static func compare_priority(a: Dictionary, b: Dictionary) -> int:
	# sim/battle.ts:404-411: order asc, priority (float) desc, speed desc, subOrder asc, effectOrder asc.
	var a_ord: int = int(a.get("order", DEFAULT_ORDER))
	var b_ord: int = int(b.get("order", DEFAULT_ORDER))
	if a_ord != b_ord:
		return -1 if a_ord < b_ord else 1
	var a_pri: float = float(a.get("priority", 0.0))
	var b_pri: float = float(b.get("priority", 0.0))
	if a_pri != b_pri:
		return -1 if a_pri > b_pri else 1
	var a_spe: float = float(a.get("speed", 0.0))
	var b_spe: float = float(b.get("speed", 0.0))
	if a_spe != b_spe:
		return -1 if a_spe > b_spe else 1
	var a_sub: int = int(a.get("sub_order", 0))
	var b_sub: int = int(b.get("sub_order", 0))
	if a_sub != b_sub:
		return -1 if a_sub < b_sub else 1
	var a_eo: int = int(a.get("effect_order", 0))
	var b_eo: int = int(b.get("effect_order", 0))
	if a_eo != b_eo:
		return -1 if a_eo < b_eo else 1
	return 0


static func compare_redirect_order(a: Dictionary, b: Dictionary) -> int:
	# sim/battle.ts:413-419: priority desc, speed desc, holder ability_state.effect_order asc.
	var a_pri: int = int(a.get("priority", 0))
	var b_pri: int = int(b.get("priority", 0))
	if a_pri != b_pri:
		return -1 if a_pri > b_pri else 1
	var a_spe: float = float(a.get("speed", 0.0))
	var b_spe: float = float(b.get("speed", 0.0))
	if a_spe != b_spe:
		return -1 if a_spe > b_spe else 1
	var ah: Variant = a.get("effect_holder", null)
	var bh: Variant = b.get("effect_holder", null)
	if ah is Object and bh is Object and ah.get("ability_state") is Dictionary and bh.get("ability_state") is Dictionary:
		var a_eo: int = int((ah.get("ability_state") as Dictionary).get("effect_order", 0))
		var b_eo: int = int((bh.get("ability_state") as Dictionary).get("effect_order", 0))
		if a_eo != b_eo:
			return -1 if a_eo < b_eo else 1
	return 0


static func compare_left_to_right_order(a: Dictionary, b: Dictionary) -> int:
	# sim/battle.ts:421-426: order asc, priority desc, index asc.
	var a_ord: int = int(a.get("order", DEFAULT_ORDER))
	var b_ord: int = int(b.get("order", DEFAULT_ORDER))
	if a_ord != b_ord:
		return -1 if a_ord < b_ord else 1
	var a_pri: int = int(a.get("priority", 0))
	var b_pri: int = int(b.get("priority", 0))
	if a_pri != b_pri:
		return -1 if a_pri > b_pri else 1
	var a_idx: int = int(a.get("index", 0))
	var b_idx: int = int(b.get("index", 0))
	return (-1 if a_idx < b_idx else 1) if a_idx != b_idx else 0


static func _sort_by_mode(list: Array, mode: int) -> void:
	for i in range(1, list.size()):
		var cur: Variant = list[i]
		var j: int = i - 1
		while j >= 0 and ((compare_redirect_order(list[j], cur) if mode == 1 else compare_left_to_right_order(list[j], cur)) > 0):
			list[j + 1] = list[j]
			j -= 1
		list[j + 1] = cur


func speed_sort(battle: Object, list: Array, comparator: Callable = Callable(), draw_name: String = BattleRandomRef.DRAW_SPEED_TIE) -> void:
	# Literal translation of pokemon-showdown@0.11.11 sim/battle.ts:429-460
	var n: int = list.size()
	if n < 2:
		return
	var cmp: Callable = comparator if comparator.is_valid() else compare_priority
	var rng_obj: Variant = battle.get("rng") if battle != null else null
	var sorted_idx: int = 0
	while sorted_idx + 1 < n:
		var next_indexes: Array[int] = [sorted_idx]
		for i in range(sorted_idx + 1, n):
			var delta: int = int(cmp.call(list[next_indexes[0]], list[i]))
			if delta < 0:
				continue
			if delta > 0:
				next_indexes = [i]
			elif delta == 0:
				next_indexes.append(i)
		for i in range(next_indexes.size()):
			var index: int = next_indexes[i]
			if index != sorted_idx + i:
				var tmp: Variant = list[sorted_idx + i]
				list[sorted_idx + i] = list[index]
				list[index] = tmp
		if next_indexes.size() > 1 and rng_obj != null:
			rng_obj.shuffle_slice(draw_name, list, sorted_idx, sorted_idx + next_indexes.size())
		sorted_idx += next_indexes.size()


func get_move_effect(effect: Dictionary) -> Dictionary:
	var eid_v: Variant = effect.get("id", null)
	if eid_v is int or eid_v is float:
		return get_effect("move:%d" % int(eid_v))
	return {}


func get_callback(effect: Dictionary, cb_name: String) -> Variant:
	return _lookup_cb(effect, cb_name)


func has_callback(effect: Dictionary, cb_name: String) -> bool:
	var cb: Variant = _lookup_cb(effect, cb_name)
	return cb is Callable and (cb as Callable).is_valid()


func _lookup_cb(effect: Dictionary, cb_name: String) -> Variant:
	var cbs: Variant = effect.get("callbacks", null)
	if cbs is Dictionary and (cbs as Dictionary).has(cb_name):
		return (cbs as Dictionary)[cb_name]
	if bool(effect.get("no_move_callbacks", false)):
		return null
	var reg := get_move_effect(effect)
	if reg.get("callbacks", null) is Dictionary:
		return (reg["callbacks"] as Dictionary).get(cb_name, null)
	return null


func single_event(battle: Object, event_id: String, effect: Dictionary, state: Variant, target: Variant, source: Variant = null, source_effect: Variant = null, relay_var: Variant = NO_CHANGE, custom_callback: Callable = Callable()) -> Variant:
	# sim/battle.ts:571-652: depth guard, four suppression checks, current_effect/state, no modifier/rounding.
	if int(battle.get("event_depth")) >= 8:
		last_depth_error = "EventCore: event depth over 8: %s" % event_id
		push_error(last_depth_error)
		return false
	var has_relay: bool = not _is_no_change(relay_var)
	var cur_relay: Variant = relay_var if has_relay else true
	if effect.is_empty() or _is_suppressed_single(battle, event_id, effect, target):
		return cur_relay
	var cb: Variant = custom_callback if custom_callback.is_valid() else _lookup_cb(effect, "on" + event_id)
	if _is_no_change(cb) or (cb is Callable and not (cb as Callable).is_valid()):
		return cur_relay

	var parent_eff: Dictionary = battle.get("current_effect")
	var parent_eff_st: Dictionary = battle.get("current_effect_state")
	var parent_event: Dictionary = battle.get("event")
	var eff_st: Dictionary = state if state is Dictionary else {}
	battle.set("current_effect", effect)
	battle.set("current_effect_state", eff_st)
	battle.set("event", {"id": event_id, "target": target, "source": source, "effect": source_effect})
	battle.set("event_depth", int(battle.get("event_depth")) + 1)
	var ret: Variant = (cb as Callable).call({
		"battle": battle, "target": target, "source": source, "effect": source_effect,
		"effect_holder": target, "state": eff_st, "has_relay_var": has_relay,
		"relay_var": cur_relay if has_relay else NO_CHANGE, "event_core": self,
	}) if cb is Callable else cb
	battle.set("event_depth", int(battle.get("event_depth")) - 1)
	battle.set("current_effect", parent_eff)
	battle.set("current_effect_state", parent_eff_st)
	battle.set("event", parent_event)
	return cur_relay if _is_no_change(ret) else ret


func find_event_handlers(battle: Object, target: Variant, event_name: String, source: Variant = null) -> Array[Dictionary]:
	# sim/battle.ts:1035-1095: collects without suppression filtering or sorting.
	var handlers: Array[Dictionary] = []
	if target is Array:
		for i in range((target as Array).size()):
			var pkmn: Variant = (target as Array)[i]
			for h in find_event_handlers(battle, pkmn, event_name, source):
				h["target"] = pkmn
				h["index"] = i
				handlers.append(h)
		return handlers
	var should_bubble_down: bool = _is_side(target)
	var prefixed: bool = not (event_name in UNPREFIXED_EVENTS)
	var cur_target: Variant = target
	if _is_battler(cur_target) and (bool(cur_target.get("is_active")) or (_is_battler(source) and bool(source.get("is_active")))):
		_collect_pokemon(handlers, cur_target, "on" + event_name)
		if prefixed:
			var t_side: Variant = cur_target.get("side")
			if _is_side(t_side):
				for ally in t_side.get("active"):
					if ally != null and int(ally.get("hp")) > 0:
						_collect_pokemon(handlers, ally, "onAlly" + event_name)
						_collect_pokemon(handlers, ally, "onAny" + event_name)
				var f_side: Variant = t_side.call("foe_side")
				if _is_side(f_side):
					for foe in f_side.get("active"):
						if foe != null and int(foe.get("hp")) > 0:
							_collect_pokemon(handlers, foe, "onFoe" + event_name)
							_collect_pokemon(handlers, foe, "onAny" + event_name)
		cur_target = cur_target.get("side")
	if _is_battler(source) and prefixed:
		_collect_pokemon(handlers, source, "onSource" + event_name)
	if _is_side(cur_target):
		for s in battle.get("sides"):
			if not _is_side(s):
				continue
			if should_bubble_down:
				for act in s.get("active"):
					if act != null and not bool(act.get("fainted")):
						if s == cur_target:
							_collect_pokemon(handlers, act, "on" + event_name)
						elif prefixed:
							_collect_pokemon(handlers, act, "onFoe" + event_name)
						if prefixed:
							_collect_pokemon(handlers, act, "onAny" + event_name)
			if s == cur_target:
				_collect_side(handlers, s, "on" + event_name)
			elif prefixed:
				_collect_side(handlers, s, "onFoe" + event_name)
			if prefixed:
				_collect_side(handlers, s, "onAny" + event_name)
	var fld: Variant = battle.get("field")
	if _is_field(fld):
		_collect_field(handlers, fld, "on" + event_name)
	return handlers


func run_event(battle: Object, event_id: String, target: Variant = null, source: Variant = null, source_effect: Variant = null, relay_var: Variant = NO_CHANGE, on_effect: bool = false, fast_exit: bool = false) -> Variant:
	# sim/battle.ts:758-937
	if int(battle.get("event_depth")) >= 8:
		last_depth_error = "EventCore: event depth over 8: %s" % event_id
		push_error(last_depth_error)
		return false
	var ev_target: Variant = battle if target == null else target
	var is_arr: bool = ev_target is Array
	var eff_source: Variant = source if _is_battler(source) else null
	var handlers: Array[Dictionary] = find_event_handlers(battle, ev_target, event_id, eff_source)
	if on_effect and source_effect is Dictionary and not is_arr:
		var cb_name: String = "on" + event_id
		var cb: Variant = _lookup_cb(source_effect, cb_name)
		if cb is Callable and (cb as Callable).is_valid():
			handlers.push_front(resolve_priority({"effect": source_effect, "callback": cb, "state": {}, "end": Callable(), "effect_holder": ev_target, "kind": "effect"}, cb_name))
	if event_id in LEFT_TO_RIGHT_EVENTS:
		_sort_by_mode(handlers, 2)
	elif fast_exit:
		_sort_by_mode(handlers, 1)
	else:
		speed_sort(battle, handlers)

	var has_relay: bool = not _is_no_change(relay_var)
	var current_relay: Variant = relay_var if has_relay else true
	var parent_event: Dictionary = battle.get("event")
	# sim/battle.ts:807: one modifier per event, applied once after the loop.
	var cur_event := {"id": event_id, "target": ev_target, "source": source, "effect": source_effect, "modifier": 4096}
	battle.set("event", cur_event)
	battle.set("event_depth", int(battle.get("event_depth")) + 1)

	var target_relays: Array = []
	if is_arr:
		if has_relay and relay_var is Array: target_relays = (relay_var as Array).duplicate()
		else:
			for _i in range((ev_target as Array).size()): target_relays.append(true)

	for h in handlers:
		var h_target: Variant = ev_target
		var h_relay: Variant = current_relay
		var has_idx: bool = h.has("index")
		var h_idx: int = int(h.get("index", -1))
		if has_idx:
			var trv: Variant = target_relays[h_idx]
			if _is_empty_return(trv) and not (event_id == "DamagingHit" and ((trv is int and int(trv) == 0) or (trv is float and float(trv) == 0.0))):
				continue
			if h.get("target", null) != null:
				h_target = h["target"]
				cur_event["target"] = h_target
			if has_relay: h_relay = trv
		if _is_suppressed_run(battle, event_id, h["effect"], h["effect_holder"]):
			continue
		var ret: Variant = NO_CHANGE
		if h["callback"] is Callable:
			var p_eff: Dictionary = battle.get("current_effect")
			var p_st: Dictionary = battle.get("current_effect_state")
			battle.set("current_effect", h["effect"])
			battle.set("current_effect_state", h["state"])
			var h_tk: String = _holder_target_kind(h["effect_holder"])
			if h_tk != "": (h["state"] as Dictionary)["target_kind"] = h_tk
			ret = (h["callback"] as Callable).call({
				"battle": battle, "target": h_target, "source": source, "effect": source_effect,
				"effect_holder": h["effect_holder"], "state": h["state"], "has_relay_var": has_relay,
				"relay_var": h_relay if has_relay else NO_CHANGE, "event_core": self,
			})
			battle.set("current_effect", p_eff)
			battle.set("current_effect_state", p_st)
		else:
			ret = h["callback"]
		if not _is_no_change(ret):
			current_relay = ret
			if _is_empty_return(current_relay) or fast_exit:
				if has_idx:
					target_relays[h_idx] = current_relay
					if target_relays.all(func(v): return _is_empty_return(v)): break
				else:
					break

	battle.set("event_depth", int(battle.get("event_depth")) - 1)
	# sim/battle.ts:929-933: apply single modifier once to whole numbers >= 0.
	if (current_relay is int and current_relay >= 0) or (current_relay is float and current_relay >= 0.0 and current_relay == floor(current_relay)):
		current_relay = poke_round(int(current_relay), int(cur_event.get("modifier", 4096)))
	battle.set("event", parent_event)
	return target_relays if is_arr else current_relay


func priority_event(battle: Object, event_id: String, target: Variant = null, source: Variant = null, source_effect: Variant = null, relay_var: Variant = NO_CHANGE, on_effect: bool = false) -> Variant:
	# sim/battle.ts:943-948
	return run_event(battle, event_id, target, source, source_effect, relay_var, on_effect, true)


func each_event(battle: Object, event_id: String, source_effect: Variant = null, relay_var: Variant = NO_CHANGE) -> Array:
	# sim/battle.ts:465-476
	var actives: Array = []
	for s in battle.get("sides"):
		if s is Object:
			for b in s.get("active"):
				if b != null and not bool(b.get("fainted")):
					actives.append(b)
	var eff: Variant = source_effect
	if eff == null and battle != null and not (battle.get("current_effect") as Dictionary).is_empty():
		eff = battle.get("current_effect")
	speed_sort(battle, actives, func(a, b): return int(b.get("speed")) - int(a.get("speed")))
	var results: Array = []
	for pkmn in actives:
		results.append(run_event(battle, event_id, pkmn, null, eff, relay_var))
	if event_id == "Weather" and int(battle.get("gen")) >= 7:
		each_event(battle, "Update")
	return results


func field_event(battle: Object, event_id: String, targets: Array = []) -> void:
	# sim/battle.ts:484-568: Residual / SwitchIn phase with durations, endings, stale checks & faints.
	var cb_name: String = "on" + event_id
	var get_key: String = "duration" if event_id == "Residual" else ""
	var fld: Variant = battle.get("field")
	var handlers: Array[Dictionary] = []
	if _is_field(fld):
		_collect_field(handlers, fld, "onField" + event_id, get_key)
	for s in battle.get("sides"):
		if not _is_side(s):
			continue
		_collect_side(handlers, s, "onSide" + event_id, get_key)
		for active in s.get("active"):
			if active == null:
				continue
			if event_id == "SwitchIn":
				_collect_pokemon(handlers, active, "onAny" + event_id)
			if not targets.is_empty() and not targets.has(active):
				continue
			_collect_pokemon(handlers, active, cb_name, get_key)
			_collect_side(handlers, s, cb_name, "", active)
			if _is_field(fld):
				_collect_field(handlers, fld, cb_name, "", active)
	speed_sort(battle, handlers)
	while not handlers.is_empty():
		var h: Dictionary = handlers.pop_front()
		var holder: Variant = h["effect_holder"]
		var st: Dictionary = h["state"]
		if _is_battler(holder) and bool(holder.get("fainted")) and not bool(st.get("is_slot_condition", false)):
			continue
		var end_cb: Variant = h.get("end", Callable())
		if event_id == "Residual" and end_cb is Callable and (end_cb as Callable).is_valid() and int(st.get("duration", 0)) > 0:
			st["duration"] = int(st["duration"]) - 1
			if int(st["duration"]) == 0:
				(end_cb as Callable).call()
				if bool(battle.get("ended")):
					return
				continue
		if not _is_state_live(h):
			continue
		var h_ev: String = ("Side" + event_id) if _is_side(holder) else (("Field" + event_id) if _is_field(holder) else event_id)
		var cb: Variant = h.get("callback", Callable())
		if cb is Callable and (cb as Callable).is_valid():
			single_event(battle, h_ev, h["effect"], st, holder, null, null, NO_CHANGE, cb)
		battle.call("faint_messages")
		if bool(battle.get("ended")):
			return


func resolve_priority(handler: Dictionary, cb_name: String) -> Dictionary:
	# sim/battle.ts:950-1016
	var eff: Dictionary = handler["effect"]
	var st: Dictionary = handler["state"]
	var holder: Variant = handler["effect_holder"]
	var is_res: bool = cb_name in ["onResidual", "onSideResidual", "onFieldResidual"]
	var reg: Dictionary = get_move_effect(eff) if _effect_type(eff) == "Move" else {}
	var orders: Dictionary = eff.get("orders", reg.get("orders", {}))
	var sub_orders: Dictionary = eff.get("sub_orders", reg.get("sub_orders", {}))
	var ord_val: int = int(orders[cb_name]) if orders.has(cb_name) else (int(eff["residual_order"]) if (is_res and eff.has("residual_order")) else DEFAULT_ORDER)
	var sub_val: int = int(sub_orders[cb_name]) if sub_orders.has(cb_name) else (int(eff["residual_sub_order"]) if (is_res and eff.has("residual_sub_order")) else 0)
	if sub_val == 0:
		# sim/battle.ts:955-990: default subOrder strictly by effectType + state.target
		var et: String = _effect_type(eff)
		if et == "Condition":
			sub_val = 2
			var tk: String = str(st.get("target_kind", ""))
			if tk == "side":
				sub_val = 3 if bool(st.get("is_slot_condition", false)) else 4
			elif tk == "field":
				sub_val = 5
		elif et in ["Weather", "Format", "Rule", "Ruleset"]:
			sub_val = 5
		elif et == "Ability":
			var ab_num: int = _effect_num(eff)
			sub_val = 6 if (ab_num == 143 or ab_num == 253) else (9 if ab_num == 100 else 7)
		elif et == "Item":
			sub_val = 8
	var eo_val: int = int(st.get("effect_order", 0)) if (cb_name.ends_with("SwitchIn") or cb_name.ends_with("RedirectTarget")) else 0
	var spe_val: float = float(int(holder.get("speed"))) if _is_battler(holder) else 0.0
	if _is_battler(holder) and cb_name.ends_with("SwitchIn"):
		# sim/battle.ts:1008-1013: fractional SwitchIn speedOrder adjustment
		var hb: Variant = holder.call("_get_battle")
		if hb is Object:
			var so: Array = hb.get("speed_order")
			var fpv: int = int(holder.call("get_field_position_value"))
			var so_idx: int = so.find(fpv)
			if so_idx >= 0:
				spe_val -= float(so_idx) / float(maxi(1, int(hb.get("active_per_half"))) * 2)
	handler["callback_name"] = cb_name
	handler["order"] = ord_val
	var pri_map: Dictionary = eff.get("priorities", reg.get("priorities", {}))
	handler["priority"] = int(pri_map.get(cb_name, 0))
	handler["speed"] = spe_val
	handler["sub_order"] = sub_val
	handler["effect_order"] = eo_val
	return handler


func _collect_entry(handlers: Array[Dictionary], key: String, st: Dictionary, cb_name: String, get_key: String, holder: Variant, owner: Variant, kind: String, end_cb: Callable, slot_idx: int = -1) -> void:
	var eff := get_effect(key)
	var cb: Variant = Callable()
	var has_cb: bool = false
	if not eff.is_empty():
		var cbs: Dictionary = eff.get("callbacks", {})
		if cbs.has(cb_name) and not _is_no_change(cbs[cb_name]):
			var raw_cb: Variant = cbs[cb_name]
			if not (raw_cb is Callable) or (raw_cb as Callable).is_valid():
				cb = raw_cb
				has_cb = true
		elif _is_battler(holder) and cb_name == "onSwitchIn" and not cbs.has("onAnySwitchIn") and _effect_type(eff) in ["Ability", "Item"] and cbs.has("onStart") and cbs["onStart"] is Callable and (cbs["onStart"] as Callable).is_valid():
			cb = cbs["onStart"]
			has_cb = true
	if has_cb or (get_key != "" and int(st.get(get_key, 0)) > 0):
		handlers.append(resolve_priority({"effect": eff, "effect_key": key, "callback": cb, "state": st, "end": end_cb, "effect_holder": holder, "owner": owner, "kind": kind, "slot_idx": slot_idx}, cb_name))


func _collect_pokemon(handlers: Array[Dictionary], pkmn: Object, cb_name: String, get_key: String = "") -> void:
	# sim/battle.ts:1097-1156
	if int(pkmn.get("status")) > 0:
		_collect_entry(handlers, "status:%d" % int(pkmn.get("status")), pkmn.get("status_state"), cb_name, get_key, pkmn, pkmn, "status", Callable(pkmn, "clear_status"))
	for vk in (pkmn.get("volatiles") as Dictionary).keys():
		_collect_entry(handlers, str(vk), (pkmn.get("volatiles") as Dictionary)[vk], cb_name, get_key, pkmn, pkmn, "volatile", Callable(pkmn, "remove_volatile").bind(str(vk)))
	if int(pkmn.get("ability_id")) > 0:
		_collect_entry(handlers, "ability:%d" % int(pkmn.get("ability_id")), pkmn.get("ability_state"), cb_name, get_key, pkmn, pkmn, "ability", Callable(pkmn, "clear_ability"))
	if int(pkmn.get("item_id")) > 0:
		_collect_entry(handlers, "item:%d" % int(pkmn.get("item_id")), pkmn.get("item_state"), cb_name, get_key, pkmn, pkmn, "item", Callable(pkmn, "clear_item"))
	# sim/battle.ts:1131-1137 pokemon.baseSpecies -> base_species_dex
	var base_dex: int = int(pkmn.get("base_species_dex"))
	if base_dex > 0:
		var sp_key: String = "species:%d" % base_dex
		if _effects.has(sp_key):
			_collect_entry(handlers, sp_key, pkmn.get("species_state"), cb_name, "", pkmn, pkmn, "species", Callable())
	var p_side: Variant = pkmn.get("side")
	if _is_side(p_side):
		var sidx: int = int(pkmn.get("slot"))
		var slist: Array = p_side.get("slot_conditions")
		if sidx >= 0 and sidx < slist.size():
			for sk in (slist[sidx] as Dictionary).keys():
				_collect_entry(handlers, str(sk), (slist[sidx] as Dictionary)[sk], cb_name, get_key, pkmn, p_side, "slot", Callable(p_side, "remove_slot_condition").bind(sidx, str(sk)), sidx)


func _collect_side(handlers: Array[Dictionary], s: Object, cb_name: String, get_key: String = "", custom_holder: Variant = null) -> void:
	for ck in (s.get("side_conditions") as Dictionary).keys():
		_collect_entry(handlers, str(ck), (s.get("side_conditions") as Dictionary)[ck], cb_name, get_key, custom_holder if custom_holder != null else s, s, "side", Callable() if custom_holder != null else Callable(s, "remove_side_condition").bind(str(ck)))


func _collect_field(handlers: Array[Dictionary], fld: Object, cb_name: String, get_key: String = "", custom_holder: Variant = null) -> void:
	var h: Variant = custom_holder if custom_holder != null else fld
	for pk in (fld.get("pseudo_weather") as Dictionary).keys():
		_collect_entry(handlers, str(pk), (fld.get("pseudo_weather") as Dictionary)[pk], cb_name, get_key, h, fld, "pseudo_weather", Callable() if custom_holder != null else Callable(fld, "remove_pseudo_weather").bind(str(pk)))
	if int(fld.get("weather_id")) > 0:
		_collect_entry(handlers, "weather:%d" % int(fld.get("weather_id")), fld.get("weather_state"), cb_name, get_key, h, fld, "weather", Callable() if custom_holder != null else Callable(fld, "clear_weather"))
	if int(fld.get("terrain_id")) > 0:
		_collect_entry(handlers, "terrain:%d" % int(fld.get("terrain_id")), fld.get("terrain_state"), cb_name, get_key, h, fld, "terrain", Callable() if custom_holder != null else Callable(fld, "clear_terrain"))


static func _is_ability_breakable(eff: Dictionary) -> bool:
	if eff.has("breakable"):
		return bool(eff["breakable"])
	return AssetDBRef.ability_has_flag(_effect_num(eff), "breakable")


static func _is_suppressed_single(battle: Object, event_id: String, eff: Dictionary, target: Variant) -> bool:
	# sim/battle.ts:598-622
	var et: String = _effect_type(eff)
	if et == "Status" and _is_battler(target) and str(eff.get("id", "")) != ("status:%d" % int(target.get("status"))):
		return true
	if event_id == "SwitchIn" and et == "Ability" and _is_ability_breakable(eff) and bool(battle.call("suppressing_ability", target)):
		return true
	if event_id not in ["Start", "TakeItem", "SetAbility"] and et == "Item" and _is_battler(target) and bool(target.call("ignoring_item")):
		return true
	if event_id != "End" and et == "Ability" and _is_battler(target) and bool(target.call("ignoring_ability")):
		return true
	var fld: Variant = battle.get("field")
	return et == "Weather" and event_id not in ["FieldStart", "FieldResidual", "FieldEnd"] and _is_field(fld) and bool(fld.call("suppressing_weather"))


static func _is_suppressed_run(battle: Object, event_id: String, eff: Dictionary, holder: Variant) -> bool:
	# sim/battle.ts:832-895
	var et: String = _effect_type(eff)
	if et == "Status" and _is_battler(holder) and str(eff.get("id", "")) != ("status:%d" % int(holder.get("status"))):
		return true
	if et == "Ability" and _is_ability_breakable(eff) and bool(battle.call("suppressing_ability", holder)):
		return true
	if event_id not in ["Start", "SwitchIn", "TakeItem"] and et == "Item" and _is_battler(holder) and bool(holder.call("ignoring_item")):
		return true
	if event_id != "End" and et == "Ability" and _is_battler(holder) and bool(holder.call("ignoring_ability")):
		return true
	var fld: Variant = battle.get("field")
	return (et == "Weather" or event_id == "Weather") and event_id not in ["Residual", "End"] and _is_field(fld) and bool(fld.call("suppressing_weather"))


static func _is_state_live(h: Dictionary) -> bool:
	# sim/battle.ts:526-556: identity check via is_same().
	var k: String = str(h.get("kind", ""))
	var o: Variant = h.get("owner", null)
	var st: Dictionary = h["state"]
	var ek: String = str(h.get("effect_key", ""))
	if not (o is Object):
		return true
	if k == "status":
		return int(o.get("status")) > 0 and is_same(o.get("status_state"), st)
	if k == "volatile":
		return (o.get("volatiles") as Dictionary).has(ek) and is_same((o.get("volatiles") as Dictionary)[ek], st)
	if k == "ability":
		return int(o.get("ability_id")) > 0 and is_same(o.get("ability_state"), st)
	if k == "item":
		return int(o.get("item_id")) > 0 and is_same(o.get("item_state"), st)
	if k == "species":
		return int(o.get("base_species_dex")) > 0 and is_same(o.get("species_state"), st)
	if k == "slot":
		var idx: int = int(h.get("slot_idx", 0))
		var sl: Array = o.get("slot_conditions")
		return idx >= 0 and idx < sl.size() and (sl[idx] as Dictionary).has(ek) and is_same((sl[idx] as Dictionary)[ek], st)
	if k == "side":
		return (o.get("side_conditions") as Dictionary).has(ek) and is_same((o.get("side_conditions") as Dictionary)[ek], st)
	if k == "weather":
		return int(o.get("weather_id")) > 0 and is_same(o.get("weather_state"), st)
	if k == "terrain":
		return int(o.get("terrain_id")) > 0 and is_same(o.get("terrain_state"), st)
	if k == "pseudo_weather":
		return (o.get("pseudo_weather") as Dictionary).has(ek) and is_same((o.get("pseudo_weather") as Dictionary)[ek], st)
	return true


static func _is_battler(obj: Variant) -> bool:
	return obj is Object and obj.has_method("is_grounded")


static func _is_side(obj: Variant) -> bool:
	return obj is Object and obj.has_method("foe_side")


static func _is_field(obj: Variant) -> bool:
	return obj is Object and obj.has_method("has_pseudo_weather")


static func _holder_target_kind(holder: Variant) -> String:
	if _is_battler(holder):
		return "pokemon"
	if _is_side(holder):
		return "side"
	if _is_field(holder):
		return "field"
	return ""


static func effect_type_of(eff: Dictionary) -> String:
	return _effect_type(eff)


static func _effect_type(eff: Dictionary) -> String:
	var explicit: String = str(eff.get("effect_type", ""))
	if explicit != "":
		return explicit
	if eff.get("id") is int or eff.has("damage_class"):
		return "Move"
	var eid: String = str(eff.get("id", ""))
	for pair in [["ability:", "Ability"], ["item:", "Item"], ["species:", "Species"], ["status:", "Status"], ["weather:", "Weather"], ["terrain:", "Terrain"], ["move:", "Move"]]:
		if eid.begins_with(pair[0]):
			return pair[1]
	return "Condition"


static func _effect_num(eff: Dictionary) -> int:
	var eid: String = str(eff.get("id", ""))
	var c: int = eid.find(":")
	return int(eid.substr(c + 1)) if c >= 0 else int(eff.get("num", 0))


static func _is_no_change(v: Variant) -> bool:
	return (v == null) or (v is String and v == NO_CHANGE)


static func is_empty_return(v: Variant) -> bool:
	return _is_empty_return(v)


static func _is_empty_return(v: Variant) -> bool:
	return (v is bool and not v) or (v is int and v == 0) or (v is float and v == 0.0) or (v is String and (v == "" or v == NULL or v == NOT_FAIL or v == HIT_SUBSTITUTE))
