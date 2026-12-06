# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Action queue mirroring pokemon-showdown@0.11.11 sim/battle-queue.ts:143-370,
# with Tenth Spring's non-Showdown actions (run, bag, ball) placed at fixed
# orders before switch (103) per Plan §3.4.

const EventCoreRef := preload("res://battle/event_core.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")

const ORDER_MEGA_EVO: int = 104

const ORDERS: Dictionary = {
	"team": 1,
	"start": 2,
	"instaswitch": 3,
	"beforeTurn": 4,
	"beforeTurnMove": 5,
	# Tenth Spring in-game-only actions (fixed orders before switch)
	"run": 10,
	"bag": 20,
	"ball": 20,
	# Showdown standard battle orders (sim/battle-queue.ts:174-195)
	"runSwitch": 101,
	"switch": 103,
	"megaEvo": ORDER_MEGA_EVO,
	"priorityChargeMove": 107,
	"shift": 200,
	"move": 200,
	"residual": 300,
}

var list: Array[Dictionary] = []


func clear() -> void:
	list.clear()


func size() -> int:
	return list.size()


func is_empty() -> bool:
	return list.is_empty()


func shift() -> Dictionary:
	if list.is_empty():
		return {}
	return list.pop_front()


func peek(end: bool = false) -> Dictionary:
	if list.is_empty():
		return {}
	return list[list.size() - 1] if end else list[0]


func push(action: Dictionary) -> void:
	list.append(action)


func unshift(action: Dictionary) -> void:
	list.push_front(action)


func resolve_action(battle: Object, action: Dictionary, mid_turn: bool = false) -> Dictionary:
	var arr := resolve_actions(battle, action, mid_turn)
	return arr[arr.size() - 1] if not arr.is_empty() else {}


func resolve_actions(battle: Object, action: Dictionary, mid_turn: bool = false) -> Array[Dictionary]:
	# sim/battle-queue.ts:166-272
	var choice: String = str(action.get("choice", "move"))
	if choice == "pass":
		return []
	var out: Dictionary = action.duplicate(false)
	if not out.has("move") and int(out.get("move_id", 0)) > 0 and battle != null:
		out["move"] = battle.call("lookup_move", int(out["move_id"]))
	if out.get("move", null) is Dictionary:
		out["move"] = (out["move"] as Dictionary).duplicate(true)
	out["choice"] = choice
	if not out.has("order"):
		out["order"] = int(ORDERS.get(choice, 200))
	var actions: Array[Dictionary] = [out]
	var pkmn: Variant = out.get("pokemon", null)
	if not mid_turn:
		if choice == "move":
			var ec: Object = battle.get("event_core") if battle != null else null
			var mv_v: Variant = out.get("move", null)
			if ec != null and pkmn is Object and mv_v is Dictionary:
				var mv_d: Dictionary = mv_v
				if bool(ec.call("has_callback", mv_d, "beforeTurnCallback")):
					var bt_acts := resolve_actions(battle, {"choice": "beforeTurnMove", "pokemon": pkmn, "move": mv_d, "target_loc": int(out.get("target_loc", 0))})
					for i in range(bt_acts.size() - 1, -1, -1):
						actions.push_front(bt_acts[i])
			# sim/battle-queue.ts:212-217: insert megaEvo (order 104) before move unless lifted by #507
			if bool(out.get("mega", false)) and pkmn is Object and not bool(pkmn.call("is_cond_507_lifted")):
				var me_acts := resolve_actions(battle, {"choice": "megaEvo", "pokemon": pkmn})
				for i in range(me_acts.size() - 1, -1, -1):
					actions.push_front(me_acts[i])
			if ec != null and pkmn is Object and mv_v is Dictionary:
				var mv_d2: Dictionary = mv_v
				if bool(ec.call("has_callback", mv_d2, "priorityChargeCallback")):
					var pc_acts := resolve_actions(battle, {"choice": "priorityChargeMove", "pokemon": pkmn, "move": mv_d2})
					for i in range(pc_acts.size() - 1, -1, -1):
						actions.push_front(pc_acts[i])
			if not out.has("fractional_priority"):
				if ec != null and pkmn is Object:
					out["fractional_priority"] = float(ec.run_event(battle, "FractionalPriority", pkmn, null, out.get("move", {}), 0.0))
				else:
					out["fractional_priority"] = 0.0
		elif choice == "switch" or choice == "instaswitch":
			if pkmn is Object:
				var sf: Variant = pkmn.get("switch_flag")
				if not out.has("source_effect") or out["source_effect"] == null:
					if sf is int and int(sf) > 0 and battle != null:
						out["source_effect"] = battle.call("lookup_move", int(sf))
					elif sf is String and str(sf) != "" and battle != null:
						out["source_effect"] = battle.call("_resolve_eff", str(sf))
					elif sf is Dictionary and not (sf as Dictionary).is_empty():
						out["source_effect"] = sf
				pkmn.set("switch_flag", false)
	if out.has("move") and out["move"] is Dictionary and pkmn is Object and battle != null:
		# sim/battle-queue.ts:253-262 (F141): populate target_loc when 0, then resolve original_target via get_at_loc.
		var t_loc: int = int(out.get("target_loc", 0))
		if t_loc == 0:
			var r_tgt: Object = battle.call("get_random_target", pkmn, out["move"])
			if r_tgt != null:
				t_loc = int(pkmn.call("get_loc_of", r_tgt))
				out["target_loc"] = t_loc
		if not out.has("original_target"):
			out["original_target"] = pkmn.call("get_at_loc", t_loc) if t_loc != 0 else null
	if not out.has("sub_order"):
		out["sub_order"] = 0
	if not out.has("effect_order"):
		# Queued move/switch actions do not carry distinct effectOrder (sim/battle-queue.ts);
		# exact speed ties must fall through to speedSort's tie shuffle.
		out["effect_order"] = 0
	if battle != null and battle.has_method("get_action_speed"):
		battle.call("get_action_speed", out)
	else:
		var base_pri: float = float(out.get("priority", 0.0))
		if not out.has("priority") and choice == "move" and out.get("move", null) is Dictionary:
			base_pri = float((out["move"] as Dictionary).get("priority", 0))
		out["priority"] = base_pri + float(out.get("fractional_priority", 0.0))
		if not out.has("speed"):
			out["speed"] = int(pkmn.call("get_action_speed")) if (pkmn is Object and pkmn.has_method("get_action_speed")) else 1
	if pkmn is Object and not out.has("side_idx"):
		var s_obj: Variant = pkmn.get("side")
		if s_obj is Object:
			out["side_idx"] = int(s_obj.get("id"))
	return actions


func push_choice(battle: Object, action: Dictionary) -> void:
	# sim/battle-queue.ts:302-308 (resolves & pushes without sorting)
	for resolved in resolve_actions(battle, action):
		list.append(resolved)


func sort(battle: Object, event_core: Object = null) -> void:
	# sim/battle-queue.ts:413-417
	var ec: Object = event_core if event_core != null else (battle.get("event_core") if battle != null else null)
	if ec != null:
		ec.speed_sort(battle, list)


func add_choice(battle: Object, event_core: Object, action: Dictionary) -> void:
	for resolved in resolve_actions(battle, action):
		list.append(resolved)
	event_core.speed_sort(battle, list)


func add_choices(battle: Object, event_core: Object, actions: Array) -> void:
	for a in actions:
		if a is Dictionary:
			for resolved in resolve_actions(battle, a):
				list.append(resolved)
	event_core.speed_sort(battle, list)


func insert_choice(battle: Object, action: Dictionary, mid_turn: bool = false) -> void:
	# sim/battle-queue.ts:364-398
	var pkmn: Variant = action.get("pokemon", null)
	if pkmn is Object and pkmn.has_method("update_speed"):
		pkmn.call("update_speed")
	var resolved_arr := resolve_actions(battle, action, mid_turn)
	if resolved_arr.is_empty():
		return
	var first_act: Dictionary = resolved_arr[0]
	var first_index: int = -1
	var last_index: int = -1
	for i in range(list.size()):
		var compared: int = EventCoreRef.compare_priority(first_act, list[i])
		if compared <= 0 and first_index == -1:
			first_index = i
		if compared < 0:
			last_index = i
			break
	if first_index == -1:
		for r in resolved_arr:
			list.append(r)
	else:
		if last_index == -1:
			last_index = list.size()
		var idx: int = first_index
		if first_index != last_index and battle != null:
			idx = int(battle.get("rng").random_int(BattleRandomRef.DRAW_SPEED_TIE, first_index, last_index))
		for k in range(resolved_arr.size()):
			list.insert(idx + k, resolved_arr[k])


func change_action(battle: Object, pokemon: Object, action: Dictionary) -> void:
	# sim/battle-queue.ts:296-300
	cancel_action(pokemon)
	if not action.has("pokemon"):
		action["pokemon"] = pokemon
	insert_choice(battle, action)


func cancel_action(pokemon: Object) -> bool:
	# sim/battle-queue.ts:329-338
	var old_len: int = list.size()
	var i: int = 0
	while i < list.size():
		if list[i].get("pokemon", null) == pokemon:
			list.remove_at(i)
		else:
			i += 1
	return list.size() != old_len


func cancel_move(pokemon: Object) -> bool:
	# sim/battle-queue.ts:340-348
	for i in range(list.size()):
		if str(list[i].get("choice", "")) == "move" and list[i].get("pokemon", null) == pokemon:
			list.remove_at(i)
			return true
	return false


func will_act() -> Dictionary:
	# sim/battle-queue.ts:310-317
	for a in list:
		var ch: String = str(a.get("choice", ""))
		if ch in ["move", "switch", "instaswitch", "shift"]:
			return a
	return {}


func will_move(pokemon: Object) -> Dictionary:
	# sim/battle-queue.ts:319-327
	if pokemon == null or bool(pokemon.get("fainted")):
		return {}
	for a in list:
		if str(a.get("choice", "")) == "move" and a.get("pokemon", null) == pokemon:
			return a
	return {}


func will_switch(pokemon: Object) -> Dictionary:
	# sim/battle-queue.ts:350-357
	for a in list:
		var ch: String = str(a.get("choice", ""))
		if (ch == "switch" or ch == "instaswitch") and a.get("pokemon", null) == pokemon:
			return a
	return {}


func prioritize_action(target_action: Dictionary, source_effect: Variant = null) -> void:
	# sim/battle-queue.ts:277-287
	for i in range(list.size()):
		if is_same(list[i], target_action) or list[i] == target_action:
			list.remove_at(i)
			break
	target_action["source_effect"] = source_effect
	target_action["order"] = 3
	list.push_front(target_action)
