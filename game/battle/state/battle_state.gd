# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Battle state & Slice 1 minimal turn/move runner mirroring
# pokemon-showdown@0.11.11 sim/battle.ts & sim/battle-actions.ts.

const RulesRef := preload("res://battle/rules.gd")
const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const ConditionsRef := preload("res://battle/conditions.gd")
const ActionQueueRef := preload("res://battle/action_queue.gd")
const DamageRef := preload("res://battle/damage.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")
const SideStateRef := preload("res://battle/state/side_state.gd")
const BattlerStateRef := preload("res://battle/state/battler_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

var gen: int = 8
var turn: int = 0
var sides: Array = []
var field: RefCounted = null
var queue: RefCounted = null
var rng: RefCounted = null
var event_core: RefCounted = null

var active_pokemon: Object = null
var active_target: Object = null
var active_move: Dictionary = {}
var event: Dictionary = {}
var event_depth: int = 0
var _effect_order: int = 0
var last_move: Dictionary = {}
var last_successful_move_this_turn: int = 0
var ended: bool = false
var winner: int = -1

# Tenth Spring overlay switches (OFF during Showdown parity scenarios)
var field_effects_enabled: bool = false
var place_field_id: String = ""
var in_distortion_field: bool = false

var _species_lookup: Callable = Callable()
var _has_custom_species_lookup: bool = false
var _move_lookup: Callable = Callable()
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _turn_action_records: Array[Dictionary] = []


func _init(random_source: RefCounted = null, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, custom_species_lookup: Callable = Callable(), custom_move_lookup: Callable = Callable()) -> void:
	_cache_dir = cache_dir
	rng = random_source if random_source != null else BattleRandomRef.create_seeded(1)
	event_core = EventCoreRef.new()
	ConditionsRef.register_all(event_core)
	queue = ActionQueueRef.new()
	field = FieldStateRef.new()
	field.battle = self
	_has_custom_species_lookup = custom_species_lookup.is_valid()
	_species_lookup = custom_species_lookup if _has_custom_species_lookup else Callable(self, "_default_species_lookup")
	_move_lookup = custom_move_lookup if custom_move_lookup.is_valid() else Callable(self, "_default_move_lookup")


func _default_species_lookup(dex: int, form: String = "") -> Dictionary:
	return AssetDBRef.species(dex, form, _cache_dir)


func lookup_species(dex: int, form: String = "") -> Dictionary:
	if _has_custom_species_lookup:
		return _species_lookup.call(dex)
	return AssetDBRef.species(dex, form, _cache_dir)


func _default_move_lookup(move_id: int) -> Dictionary:
	return AssetDBRef.move(move_id, _cache_dir)


func setup_sides(side0_specs: Array, side1_specs: Array) -> void:
	sides.clear()
	turn = 0
	ended = false
	winner = -1
	_effect_order = 0
	_turn_action_records.clear()
	var s0 := SideStateRef.new()
	var s1 := SideStateRef.new()
	sides = [s0, s1]
	s0.setup(0, self, side0_specs, _species_lookup, _move_lookup)
	s1.setup(1, self, side1_specs, _species_lookup, _move_lookup)
	# Apply initial statuses & volatiles via Showdown's set_status/add_volatile after leads are active
	var all_specs := [side0_specs, side1_specs]
	for s_idx in range(2):
		var specs: Array = all_specs[s_idx]
		var mons: Array = sides[s_idx].get("pokemon")
		for i in range(mini(specs.size(), mons.size())):
			var spec: Dictionary = specs[i]
			var pkmn: Object = mons[i]
			var init_st: int = int(spec.get("status", StatsRef.STATUS_NONE))
			if init_st > 0:
				pkmn.call("set_status", init_st)
			if bool(spec.get("confused", false)):
				pkmn.call("add_volatile", "confusion")
			var init_vols: Variant = spec.get("volatiles", [])
			if init_vols is Array:
				for v in init_vols:
					pkmn.call("add_volatile", str(v))
		var act: Object = sides[s_idx].call("active_battler")
		if act != null:
			act.call("update_speed")


func record_action(rec: Dictionary) -> void:
	_turn_action_records.append(rec)


func set_active_move(move: Dictionary, pokemon: Object = null, target: Object = null) -> void:
	active_move = move
	active_pokemon = pokemon
	active_target = target


func clear_active_move(_failed: bool = false) -> void:
	active_move = {}
	active_pokemon = null
	active_target = null


func next_effect_order() -> int:
	_effect_order += 1
	return _effect_order


func suppressing_ability(target: Variant = null) -> bool:
	# sim/battle.ts:365-368: Gen 8 active_pokemon never suppresses itself
	if active_pokemon == null or not bool(active_pokemon.get("is_active")):
		return false
	if active_pokemon == target and gen >= 8:
		return false
	return bool(active_move.get("ignore_ability", false))


func is_ability_active_on_field(target_ability_id: int) -> bool:
	for s in sides:
		for b in s.get("active"):
			if b != null and not bool(b.get("fainted")) and int(b.get("ability_id")) == target_ability_id:
				return true
	return false


func get_place_field_mod_4096(_move_type: String) -> int:
	# Place field modifiers arrive in Slice 13; neutral 4096 in Slice 1.
	return 4096


func parse_choice(side_idx: int, choice_str: String) -> Dictionary:
	var s: Object = sides[side_idx]
	var pkmn: Object = s.call("active_battler")
	var parts := choice_str.strip_edges().split(" ", false)
	if parts.size() >= 2 and parts[0] == "move":
		var slot_1based: int = int(parts[1])
		var moves_arr: Array = pkmn.get("moves")
		var m_slot: Dictionary = moves_arr[clampi(slot_1based - 1, 0, moves_arr.size() - 1)]
		var mid: int = int(m_slot["move_id"])
		var mdata: Dictionary = _move_lookup.call(mid)
		return {
			"choice": "move",
			"pokemon": pkmn,
			"side_idx": side_idx,
			"move_slot": slot_1based - 1,
			"move": mdata,
		}
	return {"choice": "pass", "pokemon": pkmn, "side_idx": side_idx}


func update_speed() -> void:
	for s in sides:
		for b in s.get("active"):
			if b != null:
				b.call("update_speed")


func spread_damage(damages: Array, target_array: Array, source: Variant = null, effect: Variant = null, instafaint: bool = false) -> Array:
	# sim/battle.ts:2088-2190
	if target_array.is_empty():
		return [0]
	var ret_vals: Array = []
	var eff: Dictionary = effect if effect is Dictionary else (event_core.get_effect(str(effect)) if (effect is String and str(effect) != "") else {})
	for i in range(damages.size()):
		var target: Variant = target_array[i] if i < target_array.size() else null
		var cur_dmg: Variant = damages[i]
		if cur_dmg == null or (cur_dmg is bool and not bool(cur_dmg)) or (cur_dmg is String and (cur_dmg == "" or cur_dmg == EventCoreRef.NULL or cur_dmg == EventCoreRef.NOT_FAIL)):
			ret_vals.append(cur_dmg)
			continue
		if not (target is Object) or int((target as Object).get("hp")) <= 0:
			ret_vals.append(0)
			continue
		if not bool((target as Object).get("is_active")):
			ret_vals.append(false)
			continue
		var td_f: float = float(cur_dmg)
		var td: int = 0 if td_f == 0.0 else maxi(1, int(floor(td_f)))
		if str(eff.get("id", "")) != "strugglerecoil":
			if str(eff.get("effect_type", "")) == "Weather" and not bool((target as Object).call("run_status_immunity", str(eff.get("id", "")))):
				ret_vals.append(0)
				continue
			var ev_res: Variant = event_core.run_event(self, "Damage", target, source, eff, td, true)
			if ev_res == null or (ev_res is bool and not bool(ev_res)) or (ev_res is String and (ev_res == "" or ev_res == EventCoreRef.NULL or ev_res == EventCoreRef.NOT_FAIL)):
				ret_vals.append(ev_res)
				continue
			td_f = float(ev_res)
			td = 0 if td_f == 0.0 else maxi(1, int(floor(td_f)))
		var dealt: int = int((target as Object).call("damage", td, source, eff))
		if dealt != 0:
			(target as Object).set("hurt_this_turn", int((target as Object).get("hp")))
		if source is Object and str(eff.get("effect_type", "")) == "Move":
			(source as Object).set("last_damage", dealt)
		ret_vals.append(dealt)
	if instafaint:
		_check_win()
	return ret_vals


func damage(d: Variant, target: Variant = null, source: Variant = null, effect: Variant = null, instafaint: bool = false) -> Variant:
	# sim/battle.ts:2192-2202
	if not event.is_empty():
		if target == null:
			target = event.get("target", null)
		if source == null:
			source = event.get("source", null)
		if effect == null:
			effect = event.get("effect", null)
	return spread_damage([d], [target], source, effect, instafaint)[0]


func get_confusion_damage(pkmn: Object, base_power: int = 40) -> int:
	# sim/battle-actions.ts:1850-1862: calculate_stat with boosts & no events, 16-bit trunc, damage roll, min 1
	var boosts_d: Dictionary = pkmn.get("boosts")
	var atk: int = int(pkmn.call("calculate_stat", "atk", int(boosts_d.get("atk", 0))))
	var def_val: int = int(pkmn.call("calculate_stat", "def", int(boosts_d.get("def", 0))))
	var lvl: int = int(pkmn.get("level"))
	var base_dmg: int = (0 if def_val == 0 else (((((2 * lvl) / 5 + 2) * base_power * atk) / def_val) / 50)) + 2
	var dmg: int = StatsRef.trunc_int(base_dmg, 16)
	var roll: int = int(rng.damage_roll())
	dmg = (dmg * roll) / 100
	return maxi(1, dmg)


func run_turn(choice_s0: String, choice_s1: String) -> Dictionary:
	# Slice 2 turn execution path:
	# resolve choices -> ActionQueue speedSort -> execute move actions (head of runMove) ->
	# update_speed -> Residual -> end-of-turn snapshot.
	turn += 1
	last_successful_move_this_turn = 0
	_turn_action_records.clear()
	for s in sides:
		s.set("fainted_last_turn", bool(s.get("fainted_this_turn")))
		s.set("fainted_this_turn", false)
		var b: Object = s.call("active_battler")
		if b != null:
			b.set("hurt_this_turn", 0)
			b.set("move_this_turn", 0)
			b.call("update_speed")

	queue.clear()
	var a0 := parse_choice(0, choice_s0)
	var a1 := parse_choice(1, choice_s1)
	queue.add_choices(self, event_core, [a0, a1])

	while not queue.is_empty():
		if ended:
			break
		var act: Dictionary = queue.shift()
		if str(act.get("choice", "")) == "move":
			_execute_slice1_move(act)
			_check_win()

	if not ended:
		clear_active_move(true)
		update_speed()
		event_core.field_event(self, "Residual")
		_check_win()

	var action_order: Array[Dictionary] = _turn_action_records.duplicate(true)
	return {
		"turn": turn,
		"action_order": action_order,
		"sides": [sides[0].call("snapshot"), sides[1].call("snapshot")],
		"field": field.call("snapshot"),
		"ended": ended,
		"winner": winner,
	}


func _execute_slice1_move(act: Dictionary) -> void:
	# Head of Showdown runMove (sim/battle-actions.ts:210-300) + Slice 1 hit/damage + DamagingHit (:1121)
	var user: Object = act.get("pokemon", null)
	if user == null or bool(user.get("fainted")):
		return
	var u_side: Object = user.get("side")
	var foe_s: Object = u_side.call("foe_side")
	var target: Object = foe_s.call("active_battler")
	if target == null or bool(target.get("fainted")):
		return

	user.set("active_move_actions", int(user.get("active_move_actions")) + 1)
	var base_move: Dictionary = (act.get("move", {}) as Dictionary).duplicate(true)
	var m_slot: int = int(act.get("move_slot", 0))

	# 1. OverrideAction (sim/battle-actions.ts:214)
	var changed_mv: Variant = event_core.run_event(self, "OverrideAction", user, target, base_move)
	if changed_mv is Dictionary and not (changed_mv as Dictionary).is_empty():
		base_move = (changed_mv as Dictionary).duplicate(true)
	elif changed_mv is int and int(changed_mv) > 0:
		base_move = (_move_lookup.call(int(changed_mv)) as Dictionary).duplicate(true)

	# 2. setActiveMove & BeforeMove (sim/battle-actions.ts:229-236)
	set_active_move(base_move, user, target)
	var will_try: Variant = event_core.run_event(self, "BeforeMove", user, target, base_move)
	if EventCoreRef.is_empty_return(will_try):
		event_core.run_event(self, "MoveAborted", user, target, base_move)
		clear_active_move(true)
		user.set("move_this_turn_result", will_try)
		return

	user.set("last_damage", 0)
	var mid: int = int(base_move.get("id", 0))

	# 3. LockMove & deductPP & moveUsed (sim/battle-actions.ts:248-261)
	var locked_mv: Variant = event_core.run_event(self, "LockMove", user)
	var is_locked: bool = locked_mv != null and not (locked_mv is bool) and not (locked_mv is String and (locked_mv == "" or locked_mv == EventCoreRef.NULL or locked_mv == EventCoreRef.NOT_FAIL))
	if not is_locked and mid != 165:
		if int(user.call("deduct_pp", mid, 1, m_slot)) <= 0:
			clear_active_move(true)
			user.set("move_this_turn_result", false)
			return
	user.call("move_used", mid)

	# 4. ModifyMove (sim/battle-actions.ts:437 — runs defrost thaw onModifyMove)
	event_core.run_event(self, "ModifyMove", user, null, base_move, base_move)

	var rec := {
		"side": int(u_side.get("id")),
		"kind": "move",
		"move_id": mid,
		"hit": true,
		"crit": false,
		"immune": false,
	}
	record_action(rec)

	# 5. Type immunity before accuracy
	if not bool(target.call("run_immunity", base_move)):
		rec["immune"] = true
		clear_active_move()
		return

	# 6. Accuracy check
	var hit_ok: bool = DamageRef.hit_step_accuracy(self, user, target, base_move)
	if not hit_ok:
		rec["hit"] = false
		clear_active_move()
		return

	# 7. Damage calculation & spread_damage & DamagingHit (sim/battle-actions.ts:1121)
	var dmg_res: Dictionary = DamageRef.get_damage(self, user, target, base_move)
	rec["immune"] = bool(dmg_res["immune"])
	rec["crit"] = bool(dmg_res["crit"])
	if not rec["immune"]:
		var dealt_res: Variant = spread_damage([int(dmg_res["damage"])], [target], user, base_move)[0]
		var dealt: int = int(dealt_res) if (dealt_res is int or dealt_res is float) else 0
		if dealt > 0 and rec["crit"]:
			user.set("crits_landed_this_battle", int(user.get("crits_landed_this_battle")) + 1)
		last_move = base_move
		last_successful_move_this_turn = mid
		if not bool(target.get("fainted")):
			event_core.run_event(self, "AfterMoveSecondary", target, user, base_move)
		if dealt > 0:
			event_core.run_event(self, "DamagingHit", target, user, base_move, dealt)

	clear_active_move()


func check_faints() -> void:
	_check_win()


func _check_win() -> void:
	var s0_alive: bool = bool(sides[0].call("has_living_pokemon"))
	var s1_alive: bool = bool(sides[1].call("has_living_pokemon"))
	if not s0_alive and not s1_alive:
		ended = true
		winner = -1
	elif not s1_alive:
		ended = true
		winner = 0
	elif not s0_alive:
		ended = true
		winner = 1
