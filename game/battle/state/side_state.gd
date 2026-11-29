# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Battle side state mirroring pokemon-showdown@0.11.11 sim/side.ts.

const BattlerStateRef := preload("res://battle/state/battler_state.gd")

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
	pokemon_left = pokemon.size()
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


func add_side_condition(cond_id: String, duration: int = 0) -> Dictionary:
	var st: Dictionary = {"id": cond_id, "target_kind": "side"}
	if duration > 0:
		st["duration"] = duration
	side_conditions[cond_id] = st
	return st


func remove_side_condition(cond_id: String) -> bool:
	if not side_conditions.has(cond_id):
		return false
	if battle != null:
		battle.get("event_core").single_event(battle, "SideEnd", battle.get("event_core").get_effect(cond_id), side_conditions[cond_id], self)
	side_conditions.erase(cond_id)
	return true


func add_slot_condition(slot_idx: int, cond_id: String, duration: int = 0) -> Dictionary:
	while slot_conditions.size() <= slot_idx:
		slot_conditions.append({})
	var st: Dictionary = {"id": cond_id, "is_slot_condition": true, "target_kind": "side"}
	if duration > 0:
		st["duration"] = duration
	slot_conditions[slot_idx][cond_id] = st
	return st


func remove_slot_condition(slot_idx: int, cond_id: String) -> bool:
	if slot_idx < 0 or slot_idx >= slot_conditions.size() or not slot_conditions[slot_idx].has(cond_id):
		return false
	var holder: Variant = active[slot_idx] if slot_idx < active.size() else null
	if battle != null:
		battle.get("event_core").single_event(battle, "End", battle.get("event_core").get_effect(cond_id), slot_conditions[slot_idx][cond_id], holder)
	slot_conditions[slot_idx].erase(cond_id)
	return true


func snapshot() -> Dictionary:
	var act: Object = active_battler()
	var team_arr: Array[Dictionary] = []
	for p in pokemon:
		team_arr.append(p.call("team_snapshot"))
	return {
		"active": act.call("snapshot") if act != null else {},
		"fainted_count": total_fainted,
		"side_conditions": side_conditions.size(),
		"pokemon_left": pokemon_left,
		"active_slot": int(act.get("slot")) if act != null else -1,
		"team": team_arr,
	}
