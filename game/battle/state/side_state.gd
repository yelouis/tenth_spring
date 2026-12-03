# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Battle side state mirroring pokemon-showdown@0.11.11 sim/side.ts.

const BattlerStateRef := preload("res://battle/state/battler_state.gd")
const EventCoreRef := preload("res://battle/event_core.gd")

var id: int = 0
var _battle_ref: WeakRef = null
var battle: Object:
	get:
		return _battle_ref.get_ref() if _battle_ref != null else null
	set(v):
		_battle_ref = weakref(v) if v != null else null
var pokemon: Array = []
var active: Array = []
var side_conditions: Dictionary = {}
var slot_conditions: Array[Dictionary] = [{}]
var fainted_last_turn: bool = false
var fainted_this_turn: bool = false
var total_fainted: int = 0
var pokemon_left: int = 0
var mega_used: bool = false
var active_request: Dictionary = {}
var request_state: String = ""
var choice_actions: Array = []
var choice_error: String = ""
var forced_switches_left: int = 0
var forced_passes_left: int = 0
var chosen_switch_ins: Array[int] = []


func setup(side_id: int, battle_ref: Object, team_specs: Array, species_lookup: Callable, move_lookup: Callable) -> void:
	id = side_id
	battle = battle_ref
	pokemon.clear()
	active.clear()
	side_conditions.clear()
	slot_conditions = [{}]
	fainted_last_turn = false
	fainted_this_turn = false
	total_fainted = 0
	pokemon_left = 0
	mega_used = false
	active_request = {}
	request_state = ""
	choice_actions.clear()
	choice_error = ""
	forced_switches_left = 0
	forced_passes_left = 0
	chosen_switch_ins.clear()
	for i in range(team_specs.size()):
		var spec: Dictionary = team_specs[i]
		var dex: int = int(spec.get("dex", 0))
		var eff_form: String = BattlerStateRef.resolve_effective_form(spec)
		var sp_data: Dictionary = battle.call("lookup_species", dex, eff_form) if (battle != null and battle.has_method("lookup_species")) else species_lookup.call(dex)
		var b := BattlerStateRef.from_spec(spec, sp_data, move_lookup, self, i, false)
		pokemon.append(b)
	var alive_cnt: int = 0
	for p in pokemon:
		if not bool(p.get("fainted")):
			alive_cnt += 1
	pokemon_left = alive_cnt
	if not pokemon.is_empty():
		var lead: Object = pokemon[0]
		lead.set("is_active", true)
		lead.set("is_started", true)
		lead.set("active_turns", 1)
		active.append(lead)


func foe_side() -> Object:
	if battle == null:
		return null
	var sides: Array = battle.get("sides")
	if sides.size() < 2:
		return null
	return sides[1 - id]


func foe_pokemon_left() -> int:
	var foe := foe_side()
	return int(foe.get("pokemon_left")) if foe != null else 0


func active_battler() -> Object:
	if active.is_empty():
		return null
	return active[0]


func has_living_pokemon() -> bool:
	for p in pokemon:
		if not bool(p.get("fainted")):
			return true
	return false


func possible_switches() -> Array:
	# sim/battle.ts:1572-1583
	if pokemon_left <= 0:
		return []
	var out: Array = []
	for i in range(active.size(), pokemon.size()):
		var p: Object = pokemon[i]
		if p != null and not bool(p.get("fainted")):
			out.append(p)
	return out


func can_switch() -> int:
	return possible_switches().size()


func clear_choice() -> void:
	# sim/side.ts:1107-1129
	choice_actions.clear()
	choice_error = ""
	chosen_switch_ins.clear()
	forced_switches_left = 0
	forced_passes_left = 0
	if battle != null and str(battle.get("request_state")) == "switch":
		var can_out: int = 0
		for p in active:
			if p != null and bool(p.call("has_switch_flag")):
				can_out += 1
		var can_in: int = can_switch()
		forced_switches_left = mini(can_out, can_in)
		forced_passes_left = can_out - forced_switches_left


func force_switch_flags() -> Array[bool]:
	var fs: Variant = active_request.get("force_switch", null)
	if fs is Array:
		var out: Array[bool] = []
		for v in (fs as Array):
			out.append(bool(v))
		return out
	return []


func has_ally(pkmn: Object) -> bool:
	# sim/side.ts:409-411
	return pkmn != null and pkmn.get("side") == self


func _resolve_condition_source(source: Variant) -> Object:
	if source == null and battle != null:
		var ev: Dictionary = battle.get("event")
		if not ev.is_empty():
			source = ev.get("target", null)
	if source is String and str(source) == "debug":
		source = active_battler()
	if source is Object and source.has_method("foe_side"):
		source = source.call("active_battler")
	if source == null:
		source = active_battler()
	return source as Object if source is Object else null


static func _resolve_slot_index(target_or_slot: Variant) -> int:
	if target_or_slot is Object:
		return int((target_or_slot as Object).get("slot"))
	return int(target_or_slot)


func add_side_condition(cond_id: String, source: Variant = null, source_effect: Variant = null) -> Variant:
	# sim/side.ts:413-443
	var src: Object = _resolve_condition_source(source)
	var ec: Object = battle.get("event_core") if battle != null else null
	var eff: Dictionary = ec.get_effect(cond_id) if ec != null else {}
	if eff.is_empty():
		eff = {"id": cond_id, "effect_type": "Condition"}
	if side_conditions.has(cond_id):
		if ec == null or not ec.has_callback(eff, "onSideRestart"):
			return false
		var rr: Variant = ec.single_event(battle, "SideRestart", eff, side_conditions[cond_id], self, src, source_effect)
		if battle != null and not EventCoreRef.is_empty_return(rr):
			# sim/side.ts:421 (layer increment)
			var rst: Dictionary = side_conditions.get(cond_id, {})
			var ev_r: Dictionary = {"side": id, "cond": cond_id}
			if rst.has("layers"):
				ev_r["layers"] = int(rst["layers"])
			var rf: String = str(battle.call("format_effect_id", source_effect))
			if rf != "":
				ev_r["from"] = rf
			battle.call("emit_event", "sidestart", ev_r)
		return rr
	var st: Dictionary = {
		"id": cond_id,
		"target_kind": "side",
		"effect_order": int(battle.call("next_effect_order")) if battle != null else 0,
	}
	if src != null:
		st["source_ref"] = weakref(src)
		if src.has_method("get_slot"):
			st["source_slot"] = str(src.call("get_slot"))
	if eff.has("duration"):
		st["duration"] = int(eff["duration"])
	if eff.has("duration_callback") and eff["duration_callback"] is Callable:
		st["duration"] = int((eff["duration_callback"] as Callable).call(battle, active_battler(), src, source_effect))
	side_conditions[cond_id] = st
	if ec != null:
		var start_res: Variant = ec.single_event(battle, "SideStart", eff, st, self, src, source_effect)
		if EventCoreRef.is_empty_return(start_res):
			side_conditions.erase(cond_id)
			return false
		if battle != null:
			# sim/side.ts:435
			var ev_s: Dictionary = {"side": id, "cond": cond_id}
			if st.has("layers"):
				ev_s["layers"] = int(st["layers"])
			var sf: String = str(battle.call("format_effect_id", source_effect))
			if sf != "":
				ev_s["from"] = sf
			battle.call("emit_event", "sidestart", ev_s)
		ec.run_event(battle, "SideConditionStart", self, src, eff)
	elif battle != null:
		battle.call("emit_event", "sidestart", {"side": id, "cond": cond_id})
	return true


func get_side_condition(cond_id: String) -> Dictionary:
	# sim/side.ts:445-449
	if not side_conditions.has(cond_id):
		return {}
	if battle != null:
		var eff: Dictionary = battle.get("event_core").get_effect(cond_id)
		if not eff.is_empty():
			return eff
	return {"id": cond_id, "effect_type": "Condition"}


func get_side_condition_data(cond_id: String) -> Dictionary:
	# sim/side.ts:451-454
	return side_conditions.get(cond_id, {})


func remove_side_condition(cond_id: String) -> bool:
	# sim/side.ts:456-462
	if not side_conditions.has(cond_id):
		return false
	if battle != null:
		var ec: Object = battle.get("event_core")
		ec.single_event(battle, "SideEnd", ec.get_effect(cond_id), side_conditions[cond_id], self)
	side_conditions.erase(cond_id)
	if battle != null:
		# sim/side.ts:461
		var ev_e: Dictionary = {"side": id, "cond": cond_id}
		var ef: String = str(battle.call("format_effect_id", battle.get("current_effect")))
		if ef != "" and ef != cond_id:
			ev_e["from"] = ef
		battle.call("emit_event", "sideend", ev_e)
	return true


func add_slot_condition(target_or_slot: Variant, cond_id: String, source: Variant = null, source_effect: Variant = null) -> Variant:
	# sim/side.ts:464-495
	var slot_idx: int = _resolve_slot_index(target_or_slot)
	if slot_idx < 0:
		return false
	while slot_conditions.size() <= slot_idx:
		slot_conditions.append({})
	var src: Object = _resolve_condition_source(source)
	var ec: Object = battle.get("event_core") if battle != null else null
	var eff: Dictionary = ec.get_effect(cond_id) if ec != null else {}
	if eff.is_empty():
		eff = {"id": cond_id, "effect_type": "Condition"}
	if slot_conditions[slot_idx].has(cond_id):
		if ec == null or not ec.has_callback(eff, "onRestart"):
			return false
		return ec.single_event(battle, "Restart", eff, slot_conditions[slot_idx][cond_id], self, src, source_effect)
	var st: Dictionary = {
		"id": cond_id,
		"is_slot_condition": true,
		"target_kind": "side",
		"effect_order": int(battle.call("next_effect_order")) if battle != null else 0,
	}
	if src != null:
		st["source_ref"] = weakref(src)
		if src.has_method("get_slot"):
			st["source_slot"] = str(src.call("get_slot"))
	if eff.has("duration"):
		st["duration"] = int(eff["duration"])
	if eff.has("duration_callback") and eff["duration_callback"] is Callable:
		st["duration"] = int((eff["duration_callback"] as Callable).call(battle, active_battler(), src, source_effect))
	slot_conditions[slot_idx][cond_id] = st
	var holder: Variant = active[slot_idx] if slot_idx < active.size() else null
	if ec != null:
		var start_res: Variant = ec.single_event(battle, "Start", eff, st, holder, src, source_effect)
		if EventCoreRef.is_empty_return(start_res):
			slot_conditions[slot_idx].erase(cond_id)
			return false
	if battle != null:
		# sim/side.ts:493
		var ev_sl: Dictionary = {"side": id, "slot": slot_idx, "cond": cond_id}
		var slf: String = str(battle.call("format_effect_id", source_effect))
		if slf != "":
			ev_sl["from"] = slf
		battle.call("emit_event", "slotstart", ev_sl)
	return true


func get_slot_condition(target_or_slot: Variant, cond_id: String) -> Dictionary:
	# sim/side.ts:497-502
	var slot_idx: int = _resolve_slot_index(target_or_slot)
	if slot_idx < 0 or slot_idx >= slot_conditions.size() or not slot_conditions[slot_idx].has(cond_id):
		return {}
	if battle != null:
		var eff: Dictionary = battle.get("event_core").get_effect(cond_id)
		if not eff.is_empty():
			return eff
	return {"id": cond_id, "effect_type": "Condition"}


func remove_slot_condition(target_or_slot: Variant, cond_id: String) -> bool:
	# sim/side.ts:504-511
	var slot_idx: int = _resolve_slot_index(target_or_slot)
	if slot_idx < 0 or slot_idx >= slot_conditions.size() or not slot_conditions[slot_idx].has(cond_id):
		return false
	var holder: Variant = active[slot_idx] if slot_idx < active.size() else null
	if battle != null:
		var ec: Object = battle.get("event_core")
		ec.single_event(battle, "End", ec.get_effect(cond_id), slot_conditions[slot_idx][cond_id], holder)
	slot_conditions[slot_idx].erase(cond_id)
	if battle != null:
		# sim/side.ts:509
		battle.call("emit_event", "slotend", {"side": id, "slot": slot_idx, "cond": cond_id})
	return true


func snapshot() -> Dictionary:
	var act: Object = active_battler()
	var team_arr: Array[Dictionary] = []
	for p in pokemon:
		team_arr.append(p.call("team_snapshot"))
	var sc_keys: Array = side_conditions.keys()
	sc_keys.sort()
	var sc_list: Array[Dictionary] = []
	for ck in sc_keys:
		var st: Dictionary = side_conditions[ck]
		var entry: Dictionary = {"name": str(ck)}
		if st.has("duration") and int(st["duration"]) > 0:
			entry["duration"] = int(st["duration"])
		if st.has("layers"):
			entry["layers"] = int(st["layers"])
		sc_list.append(entry)
	var sl_list: Array[Dictionary] = []
	if not slot_conditions.is_empty():
		var sl0: Dictionary = slot_conditions[0]
		var sl_keys: Array = sl0.keys()
		sl_keys.sort()
		for sk in sl_keys:
			var st: Dictionary = sl0[sk]
			var entry: Dictionary = {"name": str(sk)}
			if st.has("duration") and int(st["duration"]) > 0:
				entry["duration"] = int(st["duration"])
			if st.has("hp"):
				entry["hp"] = int(st["hp"])
			if st.has("starting_turn"):
				entry["starting_turn"] = int(st["starting_turn"])
			if st.has("ending_turn"):
				entry["ending_turn"] = int(st["ending_turn"])
			if st.has("move_id"):
				entry["move_id"] = int(st["move_id"])
			sl_list.append(entry)
	return {
		"active": act.call("snapshot") if act != null else {},
		"fainted_count": total_fainted,
		"side_conditions": side_conditions.size(),
		"side_condition_list": sc_list,
		"slot_conditions": sl_list,
		"pokemon_left": pokemon_left,
		"active_slot": int(act.get("slot")) if act != null else -1,
		"team": team_arr,
	}
