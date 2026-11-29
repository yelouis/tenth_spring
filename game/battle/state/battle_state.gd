# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Battle state & Slice 1 minimal turn/move runner mirroring
# pokemon-showdown@0.11.11 sim/battle.ts & sim/battle-actions.ts.

const RulesRef := preload("res://battle/rules.gd")
const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const ConditionsRef := preload("res://battle/conditions.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const ActionQueueRef := preload("res://battle/action_queue.gd")
const DamageRef := preload("res://battle/damage.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")
const SideStateRef := preload("res://battle/state/side_state.gd")
const BattlerStateRef := preload("res://battle/state/battler_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const PACK_MOVE_FIELDS: Array[String] = ["id", "power", "accuracy", "pp", "priority", "type", "damage_class"]
static var _meta_checked: bool = false
static var _has_move_meta: bool = false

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
var current_effect: Dictionary = {}
var current_effect_state: Dictionary = {}
var event_depth: int = 0
var faint_queue: Array[Dictionary] = []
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
var _has_custom_move_lookup: bool = false
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _turn_action_records: Array[Dictionary] = []
var _last_move_record: Dictionary = {}


func _init(random_source: RefCounted = null, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, custom_species_lookup: Callable = Callable(), custom_move_lookup: Callable = Callable()) -> void:
	_cache_dir = cache_dir
	rng = random_source if random_source != null else BattleRandomRef.create_seeded(1)
	event_core = EventCoreRef.new()
	ConditionsRef.register_all(event_core)
	BattleActionsRef.register_move_handlers(event_core)
	queue = ActionQueueRef.new()
	field = FieldStateRef.new()
	field.battle = self
	_has_custom_species_lookup = custom_species_lookup.is_valid()
	_species_lookup = custom_species_lookup if _has_custom_species_lookup else Callable(self, "_default_species_lookup")
	_has_custom_move_lookup = custom_move_lookup.is_valid()
	_move_lookup = custom_move_lookup if _has_custom_move_lookup else Callable(self, "_default_move_lookup")


func _default_species_lookup(dex: int, form: String = "") -> Dictionary:
	return AssetDBRef.species(dex, form, _cache_dir)


func lookup_species(dex: int, form: String = "") -> Dictionary:
	if _has_custom_species_lookup:
		return _species_lookup.call(dex)
	return AssetDBRef.species(dex, form, _cache_dir)


static func _fetch_move_meta(move_id: int) -> Dictionary:
	var scr: GDScript = AssetDBRef
	if not _meta_checked:
		_meta_checked = true
		_has_move_meta = scr.get_script_method_list().any(func(m): return str(m.get("name", "")) == "move_meta")
	var res: Variant = scr.call("move_meta", move_id) if _has_move_meta else {}
	return res if res is Dictionary else {}


func _default_move_lookup(move_id: int) -> Dictionary:
	var mv: Dictionary = AssetDBRef.move(move_id, _cache_dir)
	if mv.is_empty() and move_id == 165:
		mv = {"id": 165, "power": 50, "accuracy": 0, "pp": 1, "priority": 0, "type": "normal", "damage_class": "physical", "target": "randomNormal", "struggle_recoil": true, "flags": ["contact", "protect"]}
	var meta: Dictionary = _fetch_move_meta(move_id)
	for k in meta.keys():
		if not (str(k) in PACK_MOVE_FIELDS): mv[k] = meta[k]
	if not mv.is_empty(): mv["effect_type"] = "Move"
	return mv


func lookup_move(move_id: int) -> Dictionary:
	var mv: Dictionary = _move_lookup.call(move_id) if _move_lookup.is_valid() else {}
	if move_id == 165 and _has_custom_move_lookup and not bool(mv.get("struggle_recoil", false)):
		return {"id": 165, "power": 50, "accuracy": 0, "pp": 1, "priority": 0, "type": "normal", "damage_class": "physical", "target": "randomNormal", "struggle_recoil": true, "flags": ["contact", "protect"], "effect_type": "Move"}
	return mv


func setup_sides(side0_specs: Array, side1_specs: Array) -> void:
	sides.clear()
	turn = 0
	ended = false
	winner = -1
	_effect_order = 0
	faint_queue.clear()
	current_effect = {}
	current_effect_state = {}
	_turn_action_records.clear()
	_last_move_record = {}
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
	if str(rec.get("kind", "")) == "move":
		_last_move_record = rec


func mark_last_move(key: String, val: Variant) -> void:
	if not _last_move_record.is_empty():
		_last_move_record[key] = val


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


func get_random_target(pokemon: Object, move: Dictionary) -> Object:
	var mt: String = str(move.get("target", "normal"))
	if mt in ["self", "all", "allySide", "allyTeam", "adjacentAllyOrSelf"]: return pokemon
	if mt == "adjacentAlly": return null
	var f_side: Object = (pokemon.get("side") as Object).call("foe_side") if pokemon.get("side") != null else null
	return f_side.call("active_battler") if f_side != null else null


func get_target(pokemon: Object, move: Dictionary, _target_loc: int = 0, original_target: Object = null) -> Object:
	if bool(move.get("tracks_target", false)) and original_target != null and bool(original_target.get("is_active")):
		return original_target
	return get_random_target(pokemon, move)


func parse_choice(side_idx: int, choice_str: String) -> Dictionary:
	# sim/side.ts:698-708 (F122a): force #165 when no enabled move has PP left.
	var s: Object = sides[side_idx]
	var pkmn: Object = s.call("active_battler")
	var parts := choice_str.strip_edges().split(" ", false)
	if parts.size() >= 2 and parts[0] == "move":
		var moves_arr: Array = pkmn.get("moves")
		if not moves_arr.any(func(m): return int((m as Dictionary).get("pp", 0)) > 0 and not bool((m as Dictionary).get("disabled", false))):
			return {"choice": "move", "pokemon": pkmn, "side_idx": side_idx, "move_slot": -1, "move": lookup_move(165)}
		var slot_idx: int = clampi(int(parts[1]) - 1, 0, moves_arr.size() - 1)
		return {"choice": "move", "pokemon": pkmn, "side_idx": side_idx, "move_slot": slot_idx, "move": lookup_move(int(moves_arr[slot_idx]["move_id"]))}
	return {"choice": "pass", "pokemon": pkmn, "side_idx": side_idx}


func update_speed() -> void:
	for s in sides:
		for b in s.get("active"):
			if b != null:
				b.call("update_speed")


func _resolve_eff(effect: Variant) -> Dictionary:
	if effect is Dictionary: return effect
	if effect is String and str(effect) != "":
		var reg: Dictionary = event_core.get_effect(str(effect))
		return reg if not reg.is_empty() else {"id": str(effect), "effect_type": "Condition"}
	return {}


func _event_defaults(target: Variant, source: Variant, effect: Variant) -> Array:
	if not event.is_empty():
		if target == null: target = event.get("target", null)
		if source == null: source = event.get("source", null)
		if effect == null and not current_effect.is_empty(): effect = current_effect
	return [target, source, effect]


func boost(boost_map: Dictionary, target: Variant = null, source: Variant = null, effect: Variant = null, _is_secondary: bool = false, _is_self: bool = false) -> Variant:
	# sim/battle.ts:2017-2086 (F122c)
	var d := _event_defaults(target, source, effect)
	target = d[0]; source = d[1]; effect = d[2]
	if not (target is Object) or int((target as Object).get("hp")) <= 0: return 0
	if not bool((target as Object).get("is_active")): return false
	var t_side: Object = (target as Object).get("side")
	if gen > 5 and t_side != null and int(t_side.call("foe_pokemon_left")) <= 0: return false
	var cur: Dictionary = boost_map.duplicate()
	var cb: Variant = event_core.run_event(self, "ChangeBoost", target, source, effect, cur)
	if cb is Dictionary: cur = cb
	cur = (target as Object).call("get_capped_boost", cur)
	var tb: Variant = event_core.run_event(self, "TryBoost", target, source, effect, cur.duplicate())
	if tb is Dictionary: cur = tb
	var success: Variant = EventCoreRef.NULL
	var any_pos := false
	var any_neg := false
	for bk_v in cur.keys():
		var bk: String = str(bk_v)
		var bv: int = int(cur[bk_v])
		if bv > 0: any_pos = true
		elif bv < 0: any_neg = true
		if int((target as Object).call("boost_by", {bk: bv})) != 0:
			success = true
			event_core.run_event(self, "AfterEachBoost", target, source, effect, {bk: bv})
	event_core.run_event(self, "AfterBoost", target, source, effect, cur)
	if success is bool and bool(success):
		if any_pos: (target as Object).set("stats_raised_this_turn", true)
		if any_neg: (target as Object).set("stats_lowered_this_turn", true)
	return success


func spread_damage(damages: Array, target_array: Array, source: Variant = null, effect: Variant = null, instafaint: bool = false) -> Array:
	# sim/battle.ts:2088-2190 (with Gen 5+ drain :2167-2170 & instafaint)
	if target_array.is_empty():
		return [0]
	var ret_vals: Array = []
	var eff: Dictionary = _resolve_eff(effect)
	var eff_id: String = str(eff.get("id", ""))
	var eff_type: String = EventCoreRef.effect_type_of(eff)
	for i in range(damages.size()):
		var target: Variant = target_array[i] if i < target_array.size() else null
		var cur_dmg: Variant = damages[i]
		var z: bool = (cur_dmg is int and int(cur_dmg) == 0) or (cur_dmg is float and float(cur_dmg) == 0.0)
		if not z and (cur_dmg == null or EventCoreRef.is_empty_return(cur_dmg) or (cur_dmg is String and cur_dmg == EventCoreRef.NO_CHANGE)):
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
		if eff_id != "recoil_165":
			if eff_type == "Weather" and not bool((target as Object).call("run_status_immunity", eff_id)):
				ret_vals.append(0)
				continue
			var ev_res: Variant = event_core.run_event(self, "Damage", target, source, eff, td, true)
			var ez: bool = (ev_res is int and int(ev_res) == 0) or (ev_res is float and float(ev_res) == 0.0)
			if not ez and (ev_res == null or EventCoreRef.is_empty_return(ev_res) or (ev_res is String and ev_res == EventCoreRef.NO_CHANGE)):
				ret_vals.append(EventCoreRef.NO_CHANGE if (cur_dmg is bool and bool(cur_dmg)) else ev_res)
				continue
			td_f = float(ev_res)
			td = 0 if td_f == 0.0 else maxi(1, int(floor(td_f)))
		var dealt: int = int((target as Object).call("damage", td, source, eff))
		if dealt != 0:
			(target as Object).set("hurt_this_turn", int((target as Object).get("hp")))
		if source is Object and eff_type == "Move":
			(source as Object).set("last_damage", dealt)
			var dr: Variant = eff.get("drain", null)
			if dealt > 0 and dr is Array and (dr as Array).size() >= 2:
				heal(BattleActionsRef._round_half_up_div(dealt * int((dr as Array)[0]), int((dr as Array)[1])), source, target, "drain")
		ret_vals.append(dealt)
	if instafaint:
		for i in range(target_array.size()):
			var t: Variant = target_array[i]
			if i < ret_vals.size() and not EventCoreRef.is_empty_return(ret_vals[i]) and t is Object and int((t as Object).get("hp")) <= 0:
				faint_messages(true)
	return ret_vals


func damage(d: Variant, target: Variant = null, source: Variant = null, effect: Variant = null, instafaint: bool = false) -> Variant:
	# sim/battle.ts:2192-2202 (F122c)
	var a := _event_defaults(target, source, effect)
	return spread_damage([d], [a[0]], a[1], a[2], instafaint)[0]


func direct_damage(amount: Variant, target: Variant = null, source: Variant = null, effect: Variant = null) -> int:
	# sim/battle.ts:2204-2256 (Gen 1 branch omitted; F122c)
	var a := _event_defaults(target, source, effect)
	target = a[0]; source = a[1]; effect = a[2]
	if not (target is Object) or int((target as Object).get("hp")) <= 0 or float(amount) == 0.0: return 0
	var dealt: int = int((target as Object).call("damage", maxi(1, int(floor(float(amount)))), source, _resolve_eff(effect)))
	if bool((target as Object).get("fainted")): faint(target)
	return dealt


func heal(amount: Variant, target: Variant = null, source: Variant = null, effect: Variant = null) -> Variant:
	# sim/battle.ts:2258-2300 (F122c)
	var a := _event_defaults(target, source, effect)
	target = a[0]; source = a[1]; effect = a[2]
	var eff: Dictionary = _resolve_eff(effect)
	var amt_f: float = float(amount)
	if amt_f != 0.0 and amt_f <= 1.0: amt_f = 1.0
	var th: Variant = event_core.run_event(self, "TryHeal", target, source, eff, int(amt_f))
	if EventCoreRef.is_empty_return(th): return th
	if not (target is Object) or int((target as Object).get("hp")) <= 0 or not bool((target as Object).get("is_active")) or int((target as Object).get("hp")) >= int((target as Object).get("max_hp")):
		return false
	var healed: Variant = (target as Object).call("heal", int(th), source, eff)
	event_core.run_event(self, "Heal", target, source, eff, healed)
	return healed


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
	_last_move_record = {}
	for s in sides:
		s.set("fainted_last_turn", bool(s.get("fainted_this_turn")))
		s.set("fainted_this_turn", false)
		var b: Object = s.call("active_battler")
		if b != null:
			b.set("hurt_this_turn", 0)
			b.set("move_this_turn", 0)
			b.set("stats_raised_this_turn", false)
			b.set("stats_lowered_this_turn", false)
			(b.get("attacked_by") as Array).clear()
			b.call("update_speed")

	queue.clear()
	var a0 := parse_choice(0, choice_s0)
	var a1 := parse_choice(1, choice_s1)
	queue.add_choices(self, event_core, [a0, a1])

	while not queue.is_empty():
		if ended:
			break
		var act: Dictionary = queue.shift()
		var ch: String = str(act.get("choice", ""))
		if ch == "pass":
			continue
		if ch == "move":
			var user: Object = act.get("pokemon", null)
			if user != null and bool(user.get("is_active")) and not bool(user.get("fainted")):
				BattleActionsRef.run_move(self, act.get("move", {}), user, null, {"move_slot": int(act.get("move_slot", -1))})
		clear_active_move()
		faint_messages()
		if ended:
			break
		if gen >= 5:
			event_core.each_event(self, "Update")

	if not ended:
		clear_active_move(true)
		update_speed()
		event_core.field_event(self, "Residual")
		clear_active_move()
		faint_messages()
		if not ended and gen >= 5:
			event_core.each_event(self, "Update")

	var action_order: Array[Dictionary] = _turn_action_records.duplicate(true)
	return {
		"turn": turn,
		"action_order": action_order,
		"sides": [sides[0].call("snapshot"), sides[1].call("snapshot")],
		"field": field.call("snapshot"),
		"ended": ended,
		"winner": winner,
	}


func faint(pokemon: Object, source: Variant = null, effect: Variant = null) -> void:
	if pokemon != null: pokemon.call("faint", source, effect)


func faint_messages(last_first: bool = false, force_check: bool = false, do_check_win: bool = true) -> bool:
	# sim/battle.ts:2532-2601
	if ended: return false
	var length: int = faint_queue.size()
	if length == 0: return force_check and check_win()
	if last_first: faint_queue.push_front(faint_queue.pop_back())
	var faint_data: Dictionary = {}
	while not faint_queue.is_empty():
		var q_left: int = faint_queue.size()
		faint_data = faint_queue.pop_front()
		var pkmn: Object = faint_data.get("target", null)
		if pkmn == null or bool(pkmn.get("fainted")): continue
		if not EventCoreRef.is_empty_return(event_core.run_event(self, "BeforeFaint", pkmn, faint_data.get("source", null), faint_data.get("effect", null))):
			var ps: Object = pkmn.get("side")
			record_action({"side": int(ps.get("id")), "kind": "faint"})
			if int(ps.get("pokemon_left")) > 0: ps.set("pokemon_left", int(ps.get("pokemon_left")) - 1)
			if int(ps.get("total_fainted")) < 100: ps.set("total_fainted", int(ps.get("total_fainted")) + 1)
			event_core.run_event(self, "Faint", pkmn, faint_data.get("source", null), faint_data.get("effect", null))
			if int(pkmn.get("ability_id")) > 0:
				event_core.single_event(self, "End", event_core.get_effect("ability:%d" % int(pkmn.get("ability_id"))), pkmn.get("ability_state"), pkmn)
			if int(pkmn.get("item_id")) > 0:
				event_core.single_event(self, "End", event_core.get_effect("item:%d" % int(pkmn.get("item_id"))), pkmn.get("item_state"), pkmn)
			pkmn.call("clear_volatile", false)
			pkmn.set("fainted", true)
			pkmn.set("is_active", false)
			ps.set("fainted_this_turn", true)
			if faint_queue.size() >= q_left: do_check_win = true
	if do_check_win and check_win(faint_data): return true
	if not faint_data.is_empty() and length > 0:
		event_core.run_event(self, "AfterFaint", faint_data.get("target", null), faint_data.get("source", null), faint_data.get("effect", null), length)
	return false


func check_faints() -> void:
	faint_messages()


func check_win(faint_data: Dictionary = {}) -> bool:
	# sim/battle.ts:2603-2614: Gen 5+ last-fainted side wins when all sides are out.
	if ended: return true
	if sides.all(func(s): return int(s.get("pokemon_left")) <= 0):
		ended = true
		var t_obj: Variant = faint_data.get("target", null)
		winner = int((t_obj as Object).get("side").get("id")) if (gen > 4 and t_obj is Object and (t_obj as Object).get("side") != null) else -1
		return true
	for s in sides:
		if int(s.call("foe_pokemon_left")) <= 0:
			ended = true
			winner = int(s.get("id"))
			return true
	return false
