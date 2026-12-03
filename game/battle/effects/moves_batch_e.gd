# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch E item moves translated from pokemon-showdown@0.11.11 data/moves.ts:
#   Item 115 / Slice 10b (11 + cond_374): #168 (:19296), #271 (:19859), #278 (:14816),
#     #282 (:9962), #343 (:3099), #374 (:5734 + cond_374), #415 (:18638), #510 (:9527),
#     #516 (:1237), #809 (:13598), #810 (:2914).
#   Item 116 / Slice 11a (6): #363 (:12568), #365 (:13442), #450 (:1911), #562 (:1197),
#     #747 (:18246), #752 (:19029).
#   Item 117 / Slice 11b (1 -> 778/778 moves): #118 (:11787).

const EventCoreRef := preload("res://battle/event_core.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")

const ITEM196_VOLS: Array[String] = ["cond_213", "cond_269", "cond_227", "cond_259", "cond_50", "cond_377"]
static var _move_118_pool_cache: Array[int] = []


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/effects/moves_batch_e.gd") as GDScript
	var steal_cb := Callable(scr, "_steal_on_after_hit")
	_reg_move(event_core, 168, {"onAfterHit": steal_cb})
	_reg_move(event_core, 343, {"onAfterHit": steal_cb})
	var swap_imm := Callable(scr, "_swap_on_try_immunity")
	var swap_hit := Callable(scr, "_swap_on_hit")
	_reg_move(event_core, 271, {"onTryImmunity": swap_imm, "onHit": swap_hit})
	_reg_move(event_core, 415, {"onTryImmunity": swap_imm, "onHit": swap_hit})
	_reg_move(event_core, 278, {"onHit": Callable(scr, "_m278_on_hit")})
	_reg_move(event_core, 282, {
		"onBasePower": Callable(scr, "_m282_on_base_power"),
		"onAfterHit": Callable(scr, "_m282_on_after_hit"),
	})
	_reg_move(event_core, 374, {"onPrepareHit": Callable(scr, "_m374_on_prepare_hit")})
	event_core.register_effect("cond_374", {
		"id": "cond_374", "effect_type": "Condition",
		"callbacks": {"onUpdate": Callable(scr, "_cond374_on_update")},
	})
	_reg_move(event_core, 510, {"onHit": Callable(scr, "_m510_on_hit")})
	_reg_move(event_core, 516, {"onHit": Callable(scr, "_m516_on_hit")})
	_reg_move(event_core, 809, {
		"onTry": Callable(scr, "_m809_on_try"),
		"onTryHit": Callable(scr, "_noop"),
	})
	_reg_move(event_core, 810, {"onHit": Callable(scr, "_m810_on_hit")})

	# --- Slice 11a (6 moves -> 777/778 moves) ---
	_reg_move(event_core, 363, {
		"onModifyType": Callable(scr, "_m363_on_modify_type"),
		"onPrepareHit": Callable(scr, "_m363_on_prepare_hit"),
	})
	var steal_eat := Callable(scr, "_steal_eat_on_hit")
	_reg_move(event_core, 365, {"onHit": steal_eat})
	_reg_move(event_core, 450, {"onHit": steal_eat})
	_reg_move(event_core, 562, {
		"onDisableMove": Callable(scr, "_m562_on_disable_move"),
		"onTry": Callable(scr, "_m562_on_try"),
	})
	_reg_move(event_core, 747, {
		"onDisableMove": Callable(scr, "_m747_on_disable_move"),
		"onTry": Callable(scr, "_m747_on_try"),
		"onHit": Callable(scr, "_m747_on_hit"),
	})
	_reg_move(event_core, 752, {"onHitField": Callable(scr, "_m752_on_hit_field")})

	# --- Slice 11b (1 move -> 778/778 moves) ---
	_reg_move(event_core, 118, {"onHit": Callable(scr, "_m118_on_hit")})


static func _reg_move(ec: Object, mid: int, cbs: Dictionary) -> void:
	ec.register_effect("move:%d" % mid, {"id": mid, "effect_type": "Move", "callbacks": cbs})


static func _noop(_ctx: Dictionary) -> Variant:
	return EventCoreRef.NO_CHANGE


# #168 (data/moves.ts:19305-19320) & #343 (:3108-3124)
static func _steal_on_after_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	if int(src.get("item_id")) > 0 or (src.get("volatiles") as Dictionary).has("cond_gem"):
		return EventCoreRef.NO_CHANGE
	var ev_mark: int = ((ctx["battle"] as Object).get("events") as Array).size()
	var your_item: Variant = tgt.call("take_item", src)
	if not (your_item is Dictionary):
		return EventCoreRef.NO_CHANGE
	var tid: int = int((your_item as Dictionary).get("item_id", 0))
	var ec: Object = ctx["event_core"]
	if EventCoreRef.is_empty_return(ec.single_event(ctx["battle"], "TakeItem", your_item, tgt.get("item_state"), src, tgt, ctx["effect"], your_item)) \
		or not bool(src.call("set_item", tid)):
		tgt.set("item_id", tid)
		((ctx["battle"] as Object).get("events") as Array).resize(ev_mark)
	return EventCoreRef.NO_CHANGE


# #271 (data/moves.ts:19868-19900) & #415 (:18647-18679)
static func _swap_on_try_immunity(ctx: Dictionary) -> Variant:
	return not bool((ctx["target"] as Object).call("has_ability", 60))


static func _swap_on_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var ev_mark: int = ((ctx["battle"] as Object).get("events") as Array).size()
	var your_item: Variant = tgt.call("take_item", src)
	var my_item: Variant = src.call("take_item")
	var y_id: int = int((your_item as Dictionary).get("item_id", 0)) if your_item is Dictionary else 0
	var m_id: int = int((my_item as Dictionary).get("item_id", 0)) if my_item is Dictionary else 0
	if (your_item is bool and not bool(your_item)) or (my_item is bool and not bool(my_item)) or (y_id <= 0 and m_id <= 0):
		if y_id > 0: tgt.set("item_id", y_id)
		if m_id > 0: src.set("item_id", m_id)
		((ctx["battle"] as Object).get("events") as Array).resize(ev_mark)
		return false
	var ec: Object = ctx["event_core"]
	var battle: Object = ctx["battle"]
	var mv: Variant = ctx["effect"]
	var m_blocked: bool = m_id > 0 and EventCoreRef.is_empty_return(ec.single_event(battle, "TakeItem", my_item, src.get("item_state"), tgt, src, mv, my_item))
	var y_blocked: bool = not m_blocked and y_id > 0 and EventCoreRef.is_empty_return(ec.single_event(battle, "TakeItem", your_item, tgt.get("item_state"), src, tgt, mv, your_item))
	if m_blocked or y_blocked:
		if y_id > 0: tgt.set("item_id", y_id)
		if m_id > 0: src.set("item_id", m_id)
		(battle.get("events") as Array).resize(ev_mark)
		return false
	if m_id > 0: tgt.call("set_item", m_id)
	if y_id > 0: src.call("set_item", y_id)
	return EventCoreRef.NO_CHANGE


# #278 (data/moves.ts:14825-14831)
static func _m278_on_hit(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var lid: int = int(pkmn.get("last_item_id"))
	if int(pkmn.get("item_id")) > 0 or lid <= 0:
		return false
	pkmn.set("last_item_id", 0)
	pkmn.call("set_item", lid, ctx["source"], ctx["effect"])
	return EventCoreRef.NO_CHANGE


# #282 (data/moves.ts:9971-9983)
static func _m282_on_base_power(ctx: Dictionary) -> Variant:
	# BasePower run_event sets ctx["source"] to defender
	var tgt: Variant = ctx["source"]
	if not (tgt is Object):
		return EventCoreRef.NO_CHANGE
	var t_obj: Object = tgt
	var item: Dictionary = t_obj.call("get_item")
	if item.is_empty():
		return EventCoreRef.NO_CHANGE
	if EventCoreRef.is_empty_return(ctx["event_core"].single_event(ctx["battle"], "TakeItem", item, t_obj.get("item_state"), t_obj, t_obj, ctx["effect"], item)):
		return EventCoreRef.NO_CHANGE
	ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	return EventCoreRef.NO_CHANGE


static func _m282_on_after_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var taken: Variant = tgt.call("take_item")
	if taken is Dictionary and "item_knocked_off" in tgt:
		tgt.set("item_knocked_off", true)
	return EventCoreRef.NO_CHANGE


# #374 & cond_374 (data/moves.ts:5743-5783; Gen 9 ability branch omitted)
static func _m374_on_prepare_hit(ctx: Dictionary) -> Variant:
	var src: Object = ctx["source"]
	if bool(src.call("ignoring_item", true)):
		return false
	var item: Dictionary = src.call("get_item")
	var iid: int = int(item.get("item_id", 0))
	if iid <= 0:
		return false
	var ec: Object = ctx["event_core"]
	var battle: Object = ctx["battle"]
	var mv: Dictionary = ctx["effect"]
	if EventCoreRef.is_empty_return(ec.single_event(battle, "TakeItem", item, src.get("item_state"), src, src, mv, item)):
		return false
	var fl: Variant = item.get("fling", null)
	if not (fl is Dictionary):
		return false
	var fl_d: Dictionary = fl
	mv["power"] = int(fl_d.get("power", 0))
	var scr: GDScript = load("res://battle/effects/moves_batch_e.gd") as GDScript
	var eff_v: Variant = fl_d.get("effect", null)
	if AssetDBRef.item_has_flag(iid, "berry"):
		var cbs: Dictionary = (mv.get("callbacks", {}) as Dictionary).duplicate() if mv.get("callbacks", null) is Dictionary else {}
		cbs["onHit"] = Callable(scr, "_m374_on_hit_berry").bind(item.duplicate(false), src.get("item_state"))
		mv["callbacks"] = cbs
	elif iid == 191 or iid == 196:
		var cbs: Dictionary = (mv.get("callbacks", {}) as Dictionary).duplicate() if mv.get("callbacks", null) is Dictionary else {}
		cbs["onHit"] = Callable(scr, "_m374_on_hit_herb").bind(iid)
		mv["callbacks"] = cbs
	else:
		if not (mv.get("secondaries", null) is Array):
			mv["secondaries"] = []
		var secs: Array = mv["secondaries"]
		if eff_v is int or eff_v is float:
			secs.append({"status": int(eff_v)})
		elif eff_v is String and str(eff_v) == "flinch":
			secs.append({"volatile": "flinch"})
	src.call("add_volatile", "cond_374")
	return EventCoreRef.NO_CHANGE


static func _m374_on_hit_berry(ctx: Dictionary, item_eff: Dictionary, item_st: Dictionary) -> Variant:
	# data/moves.ts:5754-5760 (berry onEat handlers arrive in Item 116)
	var foe: Object = ctx["target"]
	var ec: Object = ctx["event_core"]
	var battle: Object = ctx["battle"]
	if not EventCoreRef.is_empty_return(ec.single_event(battle, "Eat", item_eff, item_st, foe, ctx["source"], ctx["effect"])):
		ec.run_event(battle, "EatItem", foe, ctx["source"], ctx["effect"], item_eff)
	if ec.has_callback(item_eff, "onEat") and "ate_berry" in foe:
		foe.set("ate_berry", true)
	return EventCoreRef.NO_CHANGE


static func _m374_on_hit_herb(ctx: Dictionary, iid: int) -> Variant:
	var foe: Object = ctx["target"]
	if iid == 191:
		# data/items.ts:7659-7674
		var neg: Dictionary = {}
		var boosts_d: Dictionary = foe.get("boosts")
		for k in boosts_d.keys():
			if int(boosts_d[k]) < 0:
				neg[str(k)] = 0
		if not neg.is_empty():
			foe.call("set_boost", neg)
			(ctx["battle"] as Object).call("emit_event", "clearnegativeboost", {"from": "item:191"}, foe)
	elif iid == 196:
		# data/items.ts:3889-3902
		var vols: Dictionary = foe.get("volatiles")
		for vk in ITEM196_VOLS:
			if vols.has(vk):
				for rm in ITEM196_VOLS:
					foe.call("remove_volatile", rm)
				break
	return EventCoreRef.NO_CHANGE


static func _cond374_on_update(ctx: Dictionary) -> Variant:
	# data/moves.ts:5774-5782
	var pkmn: Object = ctx["target"]
	var item: Dictionary = pkmn.call("get_item")
	var iid: int = int(item.get("item_id", 0))
	pkmn.call("set_item", 0)
	pkmn.set("last_item_id", iid)
	pkmn.set("used_item_this_turn", true)
	ctx["event_core"].run_event(ctx["battle"], "AfterUseItem", pkmn, null, null, item)
	pkmn.call("remove_volatile", "cond_374")
	return EventCoreRef.NO_CHANGE


# #510 (data/moves.ts:9536-9541)
static func _m510_on_hit(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var iid: int = int(pkmn.get("item_id"))
	if iid > 0 and (AssetDBRef.item_has_flag(iid, "berry") or AssetDBRef.item_has_flag(iid, "gem")):
		pkmn.call("take_item", ctx["source"])
	return EventCoreRef.NO_CHANGE


# #516 (data/moves.ts:1247-1258)
static func _m516_on_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	if int(tgt.get("item_id")) > 0:
		return false
	var ev_mark: int = ((ctx["battle"] as Object).get("events") as Array).size()
	var my_item: Variant = src.call("take_item")
	if not (my_item is Dictionary):
		return false
	var mid: int = int((my_item as Dictionary).get("item_id", 0))
	var ec: Object = ctx["event_core"]
	if EventCoreRef.is_empty_return(ec.single_event(ctx["battle"], "TakeItem", my_item, src.get("item_state"), tgt, src, ctx["effect"], my_item)) \
		or not bool(tgt.call("set_item", mid)):
		src.set("item_id", mid)
		((ctx["battle"] as Object).get("events") as Array).resize(ev_mark)
		return false
	return EventCoreRef.NO_CHANGE


# #809 (data/moves.ts:13607-13612; onTry sets ctx["source"] to defender)
static func _m809_on_try(ctx: Dictionary) -> Variant:
	var tgt: Variant = ctx["source"]
	return tgt is Object and int((tgt as Object).get("item_id")) > 0


# #810 (data/moves.ts:2924-2931; emits -fail without returning false)
static func _m810_on_hit(ctx: Dictionary) -> Variant:
	var taken: Variant = (ctx["target"] as Object).call("take_item", ctx["source"])
	if not (taken is Dictionary):
		(ctx["battle"] as Object).call("mark_last_move", "failed", true)
	return EventCoreRef.NO_CHANGE


# --- Slice 11a handlers (#363, #365, #450, #562, #747, #752) ---

# #363 (data/moves.ts:12578-12594)
static func _m363_on_modify_type(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var mv: Variant = ctx["relay_var"]
	if not (mv is Dictionary) or bool(pkmn.call("ignoring_item")):
		return EventCoreRef.NO_CHANGE
	var item: Dictionary = pkmn.call("get_item")
	var ng: Variant = item.get("natural_gift", null)
	if ng is Dictionary and str((ng as Dictionary).get("type", "")) != "":
		(mv as Dictionary)["type"] = str((ng as Dictionary)["type"]).to_lower()
	return EventCoreRef.NO_CHANGE


static func _m363_on_prepare_hit(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["source"]
	if bool(pkmn.call("ignoring_item")):
		return false
	var item: Dictionary = pkmn.call("get_item")
	var ng: Variant = item.get("natural_gift", null)
	if not (ng is Dictionary):
		return false
	var iid: int = int(item.get("item_id", 0))
	(ctx["effect"] as Dictionary)["power"] = int((ng as Dictionary).get("power", 0))
	pkmn.call("set_item", 0)
	pkmn.set("last_item_id", iid)
	pkmn.set("used_item_this_turn", true)
	ctx["event_core"].run_event(ctx["battle"], "AfterUseItem", pkmn, null, null, item)
	return EventCoreRef.NO_CHANGE


# #365 (data/moves.ts:13451-13461) & #450 (:1920-1930)
static func _steal_eat_on_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var item: Dictionary = tgt.call("get_item")
	var iid: int = int(item.get("item_id", 0))
	if int(src.get("hp")) > 0 and iid > 0 and AssetDBRef.item_has_flag(iid, "berry"):
		var taken: Variant = tgt.call("take_item", src)
		if taken is Dictionary:
			var ec: Object = ctx["event_core"]
			var battle: Object = ctx["battle"]
			var mv: Variant = ctx["effect"]
			if not EventCoreRef.is_empty_return(ec.single_event(battle, "Eat", item, tgt.get("item_state"), src, src, mv)):
				ec.run_event(battle, "EatItem", src, src, mv, item)
			if ec.has_callback(item, "onEat") and "ate_berry" in src:
				src.set("ate_berry", true)
	return EventCoreRef.NO_CHANGE


# #562 (data/moves.ts:1206-1211)
static func _m562_on_disable_move(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if not ("ate_berry" in pkmn and bool(pkmn.get("ate_berry"))):
		pkmn.call("disable_move", 562)
	return EventCoreRef.NO_CHANGE


static func _m562_on_try(ctx: Dictionary) -> Variant:
	var src: Object = ctx["target"]
	return "ate_berry" in src and bool(src.get("ate_berry"))


# #747 (data/moves.ts:18255-18264)
static func _m747_on_disable_move(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if not AssetDBRef.item_has_flag(int(pkmn.get("item_id")), "berry"):
		pkmn.call("disable_move", 747)
	return EventCoreRef.NO_CHANGE


static func _m747_on_try(ctx: Dictionary) -> Variant:
	return AssetDBRef.item_has_flag(int((ctx["target"] as Object).get("item_id")), "berry")


static func _m747_on_hit(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if EventCoreRef.is_empty_return((ctx["battle"] as Object).call("boost", {"def": 2})):
		return EventCoreRef.NULL
	pkmn.call("eat_item", true)
	return EventCoreRef.NO_CHANGE


# #752 (data/moves.ts:19038-19056)
static func _m752_on_hit_field(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var ec: Object = ctx["event_core"]
	var src: Object = ctx["source"]
	var mv: Variant = ctx["effect"]
	var targets: Array = []
	for p_v in (battle.call("get_all_active") as Array):
		if not (p_v is Object):
			continue
		var pkmn: Object = p_v
		var inv: Variant = ec.run_event(battle, "Invulnerability", pkmn, src, mv)
		if inv is bool and not bool(inv):
			battle.call("mark_last_move", "hit", false)
			continue
		if not EventCoreRef.is_empty_return(ec.run_event(battle, "TryHit", pkmn, src, mv)) \
			and AssetDBRef.item_has_flag(int(pkmn.get("item_id")), "berry"):
			targets.append(pkmn)
	if targets.is_empty():
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NOT_FAIL
	for pkmn in targets:
		(pkmn as Object).call("eat_item", true)
	return EventCoreRef.NO_CHANGE


# --- Slice 11b handler (#118 -> 778/778 moves) ---

# #118 (data/moves.ts:11787-11810): Gen 8 sorted 553-move pool (called_by_118 & !unavailable_in_gen8)
static func get_move_118_pool() -> Array[int]:
	if _move_118_pool_cache.is_empty():
		var moves_map: Variant = (AssetDBRef.move_meta_doc() as Dictionary).get("moves", {})
		if moves_map is Dictionary:
			var ids: Array[int] = []
			for k in (moves_map as Dictionary).keys():
				var mv: Variant = (moves_map as Dictionary)[k]
				if mv is Dictionary and not bool((mv as Dictionary).get("unavailable_in_gen8", false)):
					var fl: Variant = (mv as Dictionary).get("flags", [])
					if fl is Array and (fl as Array).has("called_by_118"):
						ids.append(int(k))
			ids.sort()
			_move_118_pool_cache = ids
	return _move_118_pool_cache.duplicate()


static func _m118_on_hit(ctx: Dictionary) -> Variant:
	var pool: Array[int] = get_move_118_pool()
	if pool.is_empty():
		return false
	var battle: Object = ctx["battle"]
	var chosen_id: int = int(battle.get("rng").sample(BattleRandomRef.DRAW_MOVE_118, pool))
	if chosen_id <= 0:
		return false
	BattleActionsRef.use_move(battle, battle.call("lookup_move", chosen_id), ctx["target"])
	return EventCoreRef.NO_CHANGE
