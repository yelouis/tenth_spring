# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch D item abilities translated from pokemon-showdown@0.11.11 data/abilities.ts:
#   Item 114 / Slice 10a (5): #103 (:2268), #119 (:1535), #121 (:2762), #127 (:5250), #225 (:3889).
#   Item 115 / Slice 10b (6): #53 (:3252), #60 (:4614), #84 (:5227 + ability_84),
#     #124 (:3229), #170 (:2467), #180 (:4829, doubles-only onAllyAfterUseItem omitted).
#   Item 116 / Slice 11a (4): #82 (:1608), #139 (:1790), #167 (:482), #247 (:3832).
# Item suppression for #103 lives in BattlerState.ignoring_item();
# type changes for #121/#225 live on species:493/species:773 conditions.

const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/abilities/abilities_batch_d.gd") as GDScript
	# --- Slice 10a (5) ---
	# #103 (data/abilities.ts:2268-2280): onSwitchInPriority 1; ends held item on start
	_reg_ab(event_core, 103, {"onStart": Callable(scr, "_ab103_on_start")}, {"onSwitchIn": 1})
	# #119 (data/abilities.ts:1535-1547): foe item reveal on switch-in
	_reg_ab(event_core, 119, {"onStart": Callable(scr, "_ab119_on_start")})
	# #121 (data/abilities.ts:2762-2768) & #225 (:3889-3895): no ability callbacks (type on species condition)
	_reg_ab(event_core, 121, {})
	# #127 (data/abilities.ts:5250-5267): onSwitchInPriority 1; blocks foe berry eating
	_reg_ab(event_core, 127, {
		"onStart": Callable(scr, "_ab127_on_start"),
		"onEnd": Callable(scr, "_ab127_on_end"),
		"onFoeTryEatItem": Callable(scr, "_ab127_on_foe_try_eat_item"),
	}, {"onSwitchIn": 1})
	_reg_ab(event_core, 225, {})

	# --- Slice 10b (6) ---
	# #53 (data/abilities.ts:3252-3271): residual_order 28, residual_sub_order 2
	_reg_ab(event_core, 53, {"onResidual": Callable(scr, "_ab53_on_residual")}, {}, 28, 2)
	# #60 (data/abilities.ts:4614-4627): breakable flag lives in battle_ability_meta_gen8.json
	_reg_ab(event_core, 60, {"onTakeItem": Callable(scr, "_ab60_on_take_item")})
	# #84 (data/abilities.ts:5227-5249) + ability_84 volatile
	_reg_ab(event_core, 84, {
		"onAfterUseItem": Callable(scr, "_ab84_on_after_use_item"),
		"onTakeItem": Callable(scr, "_ab84_on_take_item"),
		"onEnd": Callable(scr, "_ab84_on_end"),
	})
	event_core.register_effect("ability_84", {
		"id": "ability_84", "effect_type": "Condition",
		"callbacks": {"onModifySpe": Callable(scr, "_cond_ab84_on_mod_spe")},
	})
	# #124 (data/abilities.ts:3229-3251) & #170 (:2467-2490)
	_reg_ab(event_core, 124, {"onAfterMoveSecondary": Callable(scr, "_ab124_on_after_move_sec")})
	_reg_ab(event_core, 170, {"onAfterMoveSecondarySelf": Callable(scr, "_ab170_on_after_move_sec_self")})
	# #180 (data/abilities.ts:4829-4848): doubles-only onAllyAfterUseItem omitted in singles
	_reg_ab(event_core, 180, {})

	# --- Slice 11a (4 -> 254/254 abilities) ---
	var ab82_cb := Callable(scr, "_ab82_set_pinch")
	_reg_ab(event_core, 82, {"onStart": ab82_cb, "onDamage": ab82_cb}) # :1608
	_reg_ab(event_core, 139, {"onResidual": Callable(scr, "_ab139_on_residual")}, {}, 28, 2) # :1790
	_reg_ab(event_core, 167, {"onEatItem": Callable(scr, "_ab167_on_eat_item")}) # :482
	_reg_ab(event_core, 247, { # :3832
		"onTryHeal": Callable(scr, "_ab247_on_try_heal"),
		"onChangeBoost": Callable(scr, "_ab247_on_change_boost"),
		"onSourceModifyDamage": Callable(scr, "_ab247_on_src_mod_dmg"),
		"onTryEatItem": Callable(scr, "_noop"),
		"onEatItem": Callable(scr, "_ab247_on_eat_item"),
	}, {"onSourceModifyDamage": -1, "onTryEatItem": -1})


static func _reg_ab(ec: Object, aid: int, cbs: Dictionary, priorities: Dictionary = {}, res_ord: int = -1, res_sub: int = -1) -> void:
	var d: Dictionary = {"id": "ability:%d" % aid, "effect_type": "Ability", "callbacks": cbs}
	if not priorities.is_empty():
		d["priorities"] = priorities
	if res_ord >= 0:
		d["residual_order"] = res_ord
	if res_sub >= 0:
		d["residual_sub_order"] = res_sub
	ec.register_effect("ability:%d" % aid, d)


static func _noop(_ctx: Dictionary) -> Variant:
	return EventCoreRef.NO_CHANGE


static func _ab103_on_start(ctx: Dictionary) -> Variant:
	# data/abilities.ts:2273-2275
	var pkmn: Object = ctx["target"]
	var iid: int = int(pkmn.get("item_id"))
	if iid > 0:
		var ec: Object = ctx["event_core"]
		ec.single_event(ctx["battle"], "End", ec.get_effect("item:%d" % iid), pkmn.get("item_state"), pkmn)
	return EventCoreRef.NO_CHANGE


static func _ab119_on_start(ctx: Dictionary) -> Variant:
	# data/abilities.ts:1536-1546
	var pkmn: Object = ctx["target"]
	var s: Variant = pkmn.get("side")
	var fs: Variant = (s as Object).call("foe_side") if s is Object else null
	var foe: Variant = (fs as Object).call("active_battler") if fs is Object else null
	if foe is Object and int((foe as Object).get("hp")) > 0 and int((foe as Object).get("item_id")) > 0:
		(ctx["battle"] as Object).call("emit_event", "item", {"item_id": int((foe as Object).get("item_id")), "from": "ability:119"}, foe)
	return EventCoreRef.NO_CHANGE


static func _ab127_on_start(ctx: Dictionary) -> Variant:
	# data/abilities.ts:5252-5256
	var st: Dictionary = ctx["state"]
	if bool(st.get("active", false)):
		return EventCoreRef.NO_CHANGE
	(ctx["battle"] as Object).call("emit_event", "ability", {"ability_id": 127}, ctx["target"])
	st["active"] = true
	return EventCoreRef.NO_CHANGE


static func _ab127_on_end(ctx: Dictionary) -> Variant:
	# data/abilities.ts:5257-5259
	(ctx["state"] as Dictionary)["active"] = false
	return EventCoreRef.NO_CHANGE


static func _ab127_on_foe_try_eat_item(ctx: Dictionary) -> Variant:
	# data/abilities.ts:5260-5262
	return not bool((ctx["state"] as Dictionary).get("active", false))


static func _ab53_on_residual(ctx: Dictionary) -> Variant:
	# data/abilities.ts:3255-3265 (samples even when targets.size() == 1)
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("item_id")) > 0:
		return EventCoreRef.NO_CHANGE
	var battle: Object = ctx["battle"]
	var targets: Array = []
	for t_v in (battle.call("get_all_active") as Array):
		if not (t_v is Object):
			continue
		var t: Object = t_v
		var adj: bool = bool(pkmn.call("is_adjacent", t)) if pkmn.has_method("is_adjacent") \
			else (not bool(pkmn.get("fainted")) and not bool(t.get("fainted")) and pkmn != t)
		if int(t.get("last_item_id")) > 0 and bool(t.get("used_item_this_turn")) and adj:
			targets.append(t)
	if targets.is_empty():
		return EventCoreRef.NO_CHANGE
	var idxs: Array = []
	for i in range(targets.size()):
		idxs.append(i)
	var chosen_idx: int = int(battle.get("rng").sample("ability_53", idxs))
	if chosen_idx < 0 or chosen_idx >= targets.size():
		chosen_idx = 0
	var chosen: Object = targets[chosen_idx]
	var lid: int = int(chosen.get("last_item_id"))
	chosen.set("last_item_id", 0)
	pkmn.call("set_item", lid)
	return EventCoreRef.NO_CHANGE


static func _ab60_on_take_item(ctx: Dictionary) -> Variant:
	# data/abilities.ts:4615-4622 (item 265 & move #282 special cases)
	var pkmn: Object = ctx["target"]
	var src: Variant = ctx["source"]
	var amv: Dictionary = (ctx["battle"] as Object).get("active_move")
	if int(pkmn.get("hp")) <= 0 or int(pkmn.get("item_id")) == 265:
		return EventCoreRef.NO_CHANGE
	if (src is Object and src != pkmn) or int(amv.get("id", 0)) == 282:
		return false
	return EventCoreRef.NO_CHANGE


static func _ab84_on_after_use_item(ctx: Dictionary) -> Variant:
	# data/abilities.ts:5228-5231
	if ctx["target"] != ctx["effect_holder"]:
		return EventCoreRef.NO_CHANGE
	(ctx["target"] as Object).call("add_volatile", "ability_84")
	return EventCoreRef.NO_CHANGE


static func _ab84_on_take_item(ctx: Dictionary) -> Variant:
	# data/abilities.ts:5232-5234
	(ctx["target"] as Object).call("add_volatile", "ability_84")
	return EventCoreRef.NO_CHANGE


static func _ab84_on_end(ctx: Dictionary) -> Variant:
	# data/abilities.ts:5235-5237
	(ctx["target"] as Object).call("remove_volatile", "ability_84")
	return EventCoreRef.NO_CHANGE


static func _cond_ab84_on_mod_spe(ctx: Dictionary) -> Variant:
	# data/abilities.ts:5239-5243
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("item_id")) <= 0 and not bool(pkmn.call("ignoring_ability")):
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE


static func _ab124_on_after_move_sec(ctx: Dictionary) -> Variant:
	# data/abilities.ts:3230-3246
	var tgt: Variant = ctx["target"]
	var src: Variant = ctx["source"]
	var mv: Variant = ctx["effect"]
	if not (src is Object) or not (tgt is Object) or src == tgt or not (mv is Dictionary) \
		or not BattleActionsRef._has_flag(mv as Dictionary, "contact"):
		return EventCoreRef.NO_CHANGE
	var t_obj: Object = tgt
	var s_obj: Object = src
	var s_sf: Variant = s_obj.get("switch_flag")
	if int(t_obj.get("item_id")) > 0 or bool(t_obj.call("has_switch_flag")) \
		or bool(t_obj.get("force_switch_flag")) or (s_sf is bool and bool(s_sf)):
		return EventCoreRef.NO_CHANGE
	var ev_mark: int = ((ctx["battle"] as Object).get("events") as Array).size()
	var your_item: Variant = s_obj.call("take_item", t_obj)
	if not (your_item is Dictionary):
		return EventCoreRef.NO_CHANGE
	var tid: int = int((your_item as Dictionary).get("item_id", 0))
	if not bool(t_obj.call("set_item", tid)):
		s_obj.set("item_id", tid)
		((ctx["battle"] as Object).get("events") as Array).resize(ev_mark)
	return EventCoreRef.NO_CHANGE


static func _ab170_on_after_move_sec_self(ctx: Dictionary) -> Variant:
	# data/abilities.ts:2468-2485
	var src: Variant = ctx["target"]
	var mv: Variant = ctx["effect"]
	if not (src is Object) or not (mv is Dictionary):
		return EventCoreRef.NO_CHANGE
	var s_obj: Object = src
	var md: Dictionary = mv
	var s_sf: Variant = s_obj.get("switch_flag")
	var raw_ht: Variant = md.get("hit_targets", null)
	if (s_sf is bool and bool(s_sf)) or not (raw_ht is Array) or int(s_obj.get("item_id")) > 0 \
		or (s_obj.get("volatiles") as Dictionary).has("cond_gem") or int(md.get("id", 0)) == 374 \
		or str(md.get("damage_class", "")).to_lower() == "status":
		return EventCoreRef.NO_CHANGE
	var hit_targets: Array = (raw_ht as Array).duplicate()
	ctx["event_core"].speed_sort(ctx["battle"], hit_targets, func(a, b): return int(b.get("speed")) - int(a.get("speed")))
	for pkmn_v in hit_targets:
		if not (pkmn_v is Object) or pkmn_v == s_obj:
			continue
		var pkmn: Object = pkmn_v
		var ev_mark: int = ((ctx["battle"] as Object).get("events") as Array).size()
		var your_item: Variant = pkmn.call("take_item", s_obj)
		if not (your_item is Dictionary):
			continue
		var tid: int = int((your_item as Dictionary).get("item_id", 0))
		if not bool(s_obj.call("set_item", tid)):
			pkmn.set("item_id", tid)
			((ctx["battle"] as Object).get("events") as Array).resize(ev_mark)
			continue
		return EventCoreRef.NO_CHANGE
	return EventCoreRef.NO_CHANGE


# --- Slice 11a handlers (#82, #139, #167, #247) ---

static func _effect_item_id(eff: Variant) -> int:
	if not (eff is Dictionary):
		return 0
	var d: Dictionary = eff
	if d.has("item_id"):
		return int(d["item_id"])
	var sid: String = str(d.get("id", ""))
	return int(sid.substr(5)) if sid.begins_with("item:") else 0


static func _ab82_set_pinch(ctx: Dictionary) -> Variant:
	# data/abilities.ts:1609-1614
	(ctx["state"] as Dictionary)["pinch_82"] = true
	return EventCoreRef.NO_CHANGE


static func _ab139_on_residual(ctx: Dictionary) -> Variant:
	# data/abilities.ts:1793-1801 (outer weather/roll check runs even without consumed berry)
	var battle: Object = ctx["battle"]
	var fld: Object = battle.get("field")
	var is_sun: bool = fld != null and bool(fld.call("is_weather", FieldStateRef.WEATHER_SUN))
	if is_sun or bool(battle.get("rng").random_chance("ability_139", 1, 2)):
		var pkmn: Object = ctx["target"]
		var lid: int = int(pkmn.get("last_item_id"))
		if int(pkmn.get("hp")) > 0 and int(pkmn.get("item_id")) <= 0 and lid > 0 and AssetDBRef.item_has_flag(lid, "berry"):
			pkmn.call("set_item", lid)
			pkmn.set("last_item_id", 0)
	return EventCoreRef.NO_CHANGE


static func _ab167_on_eat_item(ctx: Dictionary) -> Variant:
	# data/abilities.ts:483-485
	var pkmn: Object = ctx["target"]
	(ctx["battle"] as Object).call("heal", float(int(pkmn.get("max_hp"))) / 3.0)
	return EventCoreRef.NO_CHANGE


static func _ab247_on_try_heal(ctx: Dictionary) -> Variant:
	# data/abilities.ts:3833-3839
	var iid: int = _effect_item_id(ctx["effect"])
	if iid > 0 and AssetDBRef.item_has_flag(iid, "berry"):
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE


static func _ab247_on_change_boost(ctx: Dictionary) -> Variant:
	# data/abilities.ts:3840-3847
	var iid: int = _effect_item_id(ctx["effect"])
	if iid > 0 and AssetDBRef.item_has_flag(iid, "berry") and ctx["relay_var"] is Dictionary:
		var bd: Dictionary = ctx["relay_var"]
		for k in bd.keys():
			bd[k] = int(bd[k]) * 2
	return EventCoreRef.NO_CHANGE


static func _ab247_on_src_mod_dmg(ctx: Dictionary) -> Variant:
	# data/abilities.ts:3849-3854
	var st: Dictionary = ctx["state"]
	if bool(st.get("weaken_247", false)):
		st["weaken_247"] = false
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE


static func _ab247_on_eat_item(ctx: Dictionary) -> Variant:
	# data/abilities.ts:3859-3865 (18 type-resist berries: 161-177, 723)
	var iid: int = _effect_item_id(ctx["relay_var"])
	(ctx["state"] as Dictionary)["weaken_247"] = (iid >= 161 and iid <= 177) or iid == 723
	return EventCoreRef.NO_CHANGE
