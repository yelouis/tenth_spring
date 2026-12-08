# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch B held items (Item 115 / Slice 10b: 22 trigger & crowned items)
# plus onTakeItem guards for the 47 Mega Stones (for #282/#271/#374 parity;
# Mega Evolution itself stays in Item 117), translated from
# pokemon-showdown@0.11.11 data/items.ts:
#   Used up on trigger (21): 43 (:447, Item 160 / P7-0), 191 (:7654), 196 (:3885), 248 (:4771), 584 (:185),
#     585 (:5142), 588 (:58), 589 (:744), 590 (:1680), 682 (:7592), 688 (:3557),
#     689 (:5836), 883 (:111), 898 (:1795), 899 (:4899), 900 (:4196), 901 (:2591),
#     1176 (:6305), 1177 (:1705), 1179 (:612), 1180 (:5306).
#   Crowned (2): 1161 (:5412), 1162 (:5399).

const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const ITEM196_VOLS: Array[String] = ["cond_213", "cond_269", "cond_227", "cond_259", "cond_50", "cond_377"]
const TYPE_HIT_ITEMS: Dictionary = {588: "water", 589: "electric", 688: "water", 689: "ice"}
const TERRAIN_SEEDS: Dictionary = {
	898: FieldStateRef.TERRAIN_ELECTRIC,
	899: FieldStateRef.TERRAIN_PSYCHIC,
	900: FieldStateRef.TERRAIN_MISTY,
	901: FieldStateRef.TERRAIN_GRASSY,
}


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/items/items_batch_b.gd") as GDScript

	# Item 43 (Item 160 / P7-0, data/items.ts:447-463)
	_reg_item(event_core, 43, {"onUpdate": Callable(scr, "_item43_on_update")})
	# Item 191 (data/items.ts:7654-7708)
	var i191_chk := Callable(scr, "_item191_check")
	_reg_item(event_core, 191, {
		"onStart": i191_chk, "onAnySwitchIn": i191_chk, "onAnyAfterMega": i191_chk,
		"onAnyAfterMove": i191_chk, "onResidual": i191_chk, "onUse": Callable(scr, "_item191_on_use"),
	}, {"onAnySwitchIn": -2}, 29)
	# Item 196 (:3885-3922) & item 248 (:4771-4787)
	_reg_item(event_core, 196, {"onUpdate": Callable(scr, "_item196_on_update")})
	_reg_item(event_core, 248, {"onChargeMove": Callable(scr, "_item248_on_charge_move")})
	# Item 584 (:185-214; grounding in BattlerState.is_grounded)
	_reg_item(event_core, 584, {
		"onStart": Callable(scr, "_noop"),
		"onDamagingHit": Callable(scr, "_item584_pop").bind(false),
		"onAfterSubDamage": Callable(scr, "_item584_pop").bind(true),
	})
	# Item 585 (:5142-5163) & item 590 (:1680-1704)
	_reg_item(event_core, 585, {"onAfterMoveSecondary": Callable(scr, "_item585_on_after_move_sec")})
	_reg_item(event_core, 590, {"onAfterMoveSecondary": Callable(scr, "_item590_on_after_move_sec")}, {"onAfterMoveSecondary": 2})
	# Type-triggered stat items: 588 (:58), 589 (:744), 688 (:3557), 689 (:5836)
	for iid_v in TYPE_HIT_ITEMS.keys():
		_reg_item(event_core, int(iid_v), {"onDamagingHit": Callable(scr, "_type_hit_use").bind(str(TYPE_HIT_ITEMS[iid_v]))})
	# Item 682 (:7592-7609) & item 883 (:111-134)
	_reg_item(event_core, 682, {"onDamagingHit": Callable(scr, "_item682_on_dmg_hit")})
	_reg_item(event_core, 883, {"onAfterBoost": Callable(scr, "_item883_on_after_boost")})
	# Terrain seeds: 898 (:1795), 899 (:4899), 900 (:4196), 901 (:2591)
	for iid_v in TERRAIN_SEEDS.keys():
		var tid: int = int(TERRAIN_SEEDS[iid_v])
		_reg_item(event_core, int(iid_v), {
			"onStart": Callable(scr, "_seed_check").bind(tid, true),
			"onTerrainChange": Callable(scr, "_seed_check").bind(tid, false),
		}, {"onSwitchIn": -1})
	# Crowned items: 1161 (:5412), 1162 (:5399)
	_reg_item(event_core, 1161, {"onTakeItem": Callable(scr, "_deny_take_species").bind(888)})
	_reg_item(event_core, 1162, {"onTakeItem": Callable(scr, "_deny_take_species").bind(889)})
	# Item 1176 (:6305-6321)
	_reg_item(event_core, 1176, {"onAfterMoveSecondarySelf": Callable(scr, "_item1176_on_after_move_sec_self")})
	# Item 1177 (:1705-1755)
	var i1177_trig := Callable(scr, "_item1177_trigger")
	_reg_item(event_core, 1177, {
		"onAfterBoost": Callable(scr, "_item1177_on_after_boost"),
		"onAnySwitchIn": i1177_trig, "onAnyAfterMega": i1177_trig,
		"onAnyAfterMove": i1177_trig, "onResidual": i1177_trig,
		"onUseItem": Callable(scr, "_item1177_on_use_item"),
		"onUse": Callable(scr, "_item1177_on_use"),
		"onEnd": Callable(scr, "_item1177_on_end"),
	}, {"onAnySwitchIn": -4}, 29)
	# Item 1179 (:612-621; miss activation lives in BattleActions.hit_step_accuracy)
	_reg_item(event_core, 1179, {})
	# Item 1180 (:5306-5329)
	_reg_item(event_core, 1180, {
		"onStart": Callable(scr, "_item1180_on_start"),
		"onAnyPseudoWeatherChange": Callable(scr, "_item1180_on_any_pw_change"),
	}, {"onSwitchIn": -1})
	# 47 Mega Stone onTakeItem guards (data/items.ts:2443-2445; Mega Evo waits for Item 117)
	var meta_items: Dictionary = (AssetDBRef.item_meta_doc() as Dictionary).get("items", {})
	for k in meta_items.keys():
		var entry: Variant = meta_items[k]
		if entry is Dictionary and (entry as Dictionary).has("mega") and (entry as Dictionary)["mega"] is Dictionary:
			var m_dex: int = int(((entry as Dictionary)["mega"] as Dictionary).get("species_dex", 0))
			if m_dex > 0:
				_reg_item(event_core, int(k), {"onTakeItem": Callable(scr, "_deny_take_mega").bind(m_dex)})


static func _reg_item(ec: Object, iid: int, cbs: Dictionary, priorities: Dictionary = {}, res_ord: int = -1) -> void:
	var d: Dictionary = {"id": "item:%d" % iid, "effect_type": "Item", "callbacks": cbs}
	if not priorities.is_empty():
		d["priorities"] = priorities
	if res_ord >= 0:
		d["residual_order"] = res_ord
	ec.register_effect("item:%d" % iid, d)


static func _noop(_ctx: Dictionary) -> Variant:
	return EventCoreRef.NO_CHANGE


static func _is_strict_switch_true(v: Variant) -> bool:
	return v is bool and bool(v)


static func _item43_on_update(ctx: Dictionary) -> Variant:
	# data/items.ts:453-459
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("hp")) * 2 <= int(pkmn.get("max_hp")):
		var battle: Object = ctx["battle"]
		if not EventCoreRef.is_empty_return(ctx["event_core"].run_event(battle, "TryHeal", pkmn, null, battle.get("current_effect"), 20)) \
			and bool(pkmn.call("use_item")):
			battle.call("heal", 20)
	return EventCoreRef.NO_CHANGE


static func _item191_check(ctx: Dictionary) -> Variant:
	# data/items.ts:7676-7700
	var holder: Object = ctx["effect_holder"]
	var st: Dictionary = ctx["state"]
	var neg: Dictionary = {}
	var boosts_d: Dictionary = holder.get("boosts")
	for k in boosts_d.keys():
		if int(boosts_d[k]) < 0:
			neg[str(k)] = 0
	st["boosts"] = neg
	if not neg.is_empty():
		holder.call("use_item")
	st.erase("boosts")
	return EventCoreRef.NO_CHANGE


static func _item191_on_use(ctx: Dictionary) -> Variant:
	# data/items.ts:7701-7704
	var boosts_d: Variant = (ctx["state"] as Dictionary).get("boosts", null)
	if boosts_d is Dictionary and not (boosts_d as Dictionary).is_empty():
		(ctx["target"] as Object).call("set_boost", boosts_d)
		# data/items.ts:7703
		(ctx["battle"] as Object).call("emit_event", "clearnegativeboost", {"from": "item:191"}, ctx["target"])
	return EventCoreRef.NO_CHANGE


static func _item196_on_update(ctx: Dictionary) -> Variant:
	# data/items.ts:3904-3918
	var pkmn: Object = ctx["target"]
	var vols: Dictionary = pkmn.get("volatiles")
	for vk in ITEM196_VOLS:
		if vols.has(vk):
			if not bool(pkmn.call("use_item")):
				return EventCoreRef.NO_CHANGE
			for rm in ITEM196_VOLS:
				pkmn.call("remove_volatile", rm)
			return EventCoreRef.NO_CHANGE
	return EventCoreRef.NO_CHANGE


static func _item248_on_charge_move(ctx: Dictionary) -> Variant:
	# data/items.ts:4772-4778
	if bool((ctx["target"] as Object).call("use_item")):
		return false
	return EventCoreRef.NO_CHANGE


static func _item584_pop(ctx: Dictionary, check_move: bool) -> Variant:
	# data/items.ts:198-211 (pops without setting last_item_id/used_item_this_turn; emits AfterUseItem)
	if check_move:
		var eff: Variant = ctx["effect"]
		if not (eff is Dictionary) or EventCoreRef.effect_type_of(eff as Dictionary) != "Move":
			return EventCoreRef.NO_CHANGE
	var tgt: Object = ctx["target"]
	var item_eff: Dictionary = tgt.call("get_item")
	tgt.set("item_id", 0)
	tgt.set("item_state", {})
	# data/items.ts:200,206
	(ctx["battle"] as Object).call("emit_event", "enditem", {"item_id": 584, "cause": "pop"}, tgt)
	ctx["event_core"].run_event(ctx["battle"], "AfterUseItem", tgt, null, null, item_eff)
	return EventCoreRef.NO_CHANGE


static func _item585_on_after_move_sec(ctx: Dictionary) -> Variant:
	# data/items.ts:5148-5160
	var tgt: Variant = ctx["target"]
	var src: Variant = ctx["source"]
	var mv: Variant = ctx["effect"]
	if not (src is Object) or not (tgt is Object) or src == tgt or not (mv is Dictionary):
		return EventCoreRef.NO_CHANGE
	var t_obj: Object = tgt
	var s_obj: Object = src
	if int(s_obj.get("hp")) <= 0 or int(t_obj.get("hp")) <= 0 \
		or str((mv as Dictionary).get("damage_class", "")).to_lower() == "status":
		return EventCoreRef.NO_CHANGE
	var battle: Object = ctx["battle"]
	if not bool(s_obj.get("is_active")) or int(battle.call("can_switch", s_obj.get("side"))) <= 0 \
		or bool(s_obj.get("force_switch_flag")) or bool(t_obj.get("force_switch_flag")):
		return EventCoreRef.NO_CHANGE
	if bool(t_obj.call("use_item", s_obj)):
		if not EventCoreRef.is_empty_return(ctx["event_core"].run_event(battle, "DragOut", s_obj, t_obj, mv)):
			s_obj.set("force_switch_flag", true)
	return EventCoreRef.NO_CHANGE


static func _type_hit_use(ctx: Dictionary, req_type: String) -> Variant:
	# data/items.ts:65-69, :751-755, :3563-3567, :5842-5846
	if ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("type", "")).to_lower() == req_type:
		(ctx["target"] as Object).call("use_item")
	return EventCoreRef.NO_CHANGE


static func _item590_on_after_move_sec(ctx: Dictionary) -> Variant:
	# data/items.ts:1686-1701 (Gen 9 volatile checks omitted)
	var tgt: Variant = ctx["target"]
	var src: Variant = ctx["source"]
	var mv: Variant = ctx["effect"]
	if not (src is Object) or not (tgt is Object) or src == tgt or not (mv is Dictionary):
		return EventCoreRef.NO_CHANGE
	var t_obj: Object = tgt
	var s_obj: Object = src
	var md: Dictionary = mv
	if int(t_obj.get("hp")) <= 0 or str(md.get("damage_class", "")).to_lower() == "status" \
		or BattleActionsRef._has_flag(md, "future_move"):
		return EventCoreRef.NO_CHANGE
	var battle: Object = ctx["battle"]
	var lifted: bool = bool(t_obj.call("is_cond_507_lifted")) if t_obj.has_method("is_cond_507_lifted") else bool(t_obj.call("_is_cond_507_lifted"))
	if int(battle.call("can_switch", t_obj.get("side"))) <= 0 or bool(t_obj.get("force_switch_flag")) \
		or bool(t_obj.get("being_called_back")) or lifted:
		return EventCoreRef.NO_CHANGE
	for act in (battle.call("get_all_active") as Array):
		if act is Object and _is_strict_switch_true((act as Object).get("switch_flag")):
			return EventCoreRef.NO_CHANGE
	t_obj.set("switch_flag", true)
	if bool(t_obj.call("use_item")):
		s_obj.set("switch_flag", false)
	else:
		t_obj.set("switch_flag", false)
	return EventCoreRef.NO_CHANGE


static func _item682_on_dmg_hit(ctx: Dictionary) -> Variant:
	# data/items.ts:7598-7602
	var tgt: Object = ctx["target"]
	var mv: Variant = ctx["effect"]
	if not (mv is Dictionary):
		return EventCoreRef.NO_CHANGE
	var md: Dictionary = mv
	var fixed_v: Variant = md.get("fixed_damage", md.get("damage", null))
	var dmg_cb: Variant = ctx["event_core"].get_callback(md, "damageCallback")
	var has_dmg_cb: bool = dmg_cb is Callable and (dmg_cb as Callable).is_valid()
	if fixed_v == null and not has_dmg_cb and int((tgt.call("get_move_hit_data", md) as Dictionary).get("type_mod", 0)) > 0:
		tgt.call("use_item")
	return EventCoreRef.NO_CHANGE


static func _item883_on_after_boost(ctx: Dictionary) -> Variant:
	# data/items.ts:117-128 (triggers on ability #22 unless spe==6 or atk boost capped at 0)
	var tgt: Object = ctx["target"]
	var boost_d: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else {}
	if int((tgt.get("boosts") as Dictionary).get("spe", 0)) == 6 \
		or (boost_d.has("atk") and int(boost_d["atk"]) == 0):
		return EventCoreRef.NO_CHANGE
	var eff: Variant = ctx["effect"]
	if eff is Dictionary and str((eff as Dictionary).get("id", "")) == "ability:22":
		tgt.call("use_item")
	return EventCoreRef.NO_CHANGE


static func _seed_check(ctx: Dictionary, req_tid: int, check_ign: bool) -> Variant:
	# data/items.ts:1802-1811, :4906-4915, :4203-4212, :2598-2607
	var pkmn: Object = ctx["target"]
	if check_ign and bool(pkmn.call("ignoring_item")):
		return EventCoreRef.NO_CHANGE
	var fld: Object = (ctx["battle"] as Object).get("field")
	if fld != null and bool(fld.call("is_terrain", req_tid)):
		pkmn.call("use_item")
	return EventCoreRef.NO_CHANGE


static func _deny_take_species(ctx: Dictionary, req_dex: int) -> Variant:
	# R8: (source && source.baseSpecies.num === N) || pokemon.baseSpecies.num === N -> base_species_dex
	#   (data/items.ts:5416 item 1161 -> 888, :5403 item 1162 -> 889)
	var src: Variant = ctx["source"]
	var tgt: Variant = ctx["target"]
	if (src is Object and int((src as Object).get("base_species_dex")) == req_dex) \
		or (tgt is Object and int((tgt as Object).get("base_species_dex")) == req_dex):
		return false
	return true


static func _deny_take_mega(ctx: Dictionary, req_dex: int) -> Variant:
	# R8: !item.megaStone?.[source.baseSpecies.baseSpecies] -> base_species_dex (data/items.ts:2444)
	var tgt: Variant = ctx["target"]
	return not (tgt is Object and int((tgt as Object).get("base_species_dex")) == req_dex)


static func _item1176_on_after_move_sec_self(ctx: Dictionary) -> Variant:
	# data/items.ts:6311-6315
	if ctx["effect"] is Dictionary and BattleActionsRef._has_flag(ctx["effect"] as Dictionary, "sound"):
		(ctx["target"] as Object).call("use_item")
	return EventCoreRef.NO_CHANGE


static func _item1177_on_after_boost(ctx: Dictionary) -> Variant:
	# data/items.ts:1710-1719 (skip if active move is #575)
	var st: Dictionary = ctx["state"]
	var amv: Dictionary = (ctx["battle"] as Object).get("active_move")
	if bool(st.get("eject", false)) or int(amv.get("id", 0)) == 575:
		return EventCoreRef.NO_CHANGE
	if ctx["relay_var"] is Dictionary:
		for bv in (ctx["relay_var"] as Dictionary).values():
			if int(bv) < 0:
				st["eject"] = true
				break
	return EventCoreRef.NO_CHANGE


static func _item1177_trigger(ctx: Dictionary) -> Variant:
	# data/items.ts:1721-1736
	if bool((ctx["state"] as Dictionary).get("eject", false)):
		(ctx["effect_holder"] as Object).call("use_item")
	return EventCoreRef.NO_CHANGE


static func _item1177_on_use_item(ctx: Dictionary) -> Variant:
	# data/items.ts:1737-1744 (Gen 9 volatile checks omitted)
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	if int(battle.call("can_switch", pkmn.get("side"))) <= 0:
		return false
	for act in (battle.call("get_all_active") as Array):
		if act is Object and _is_strict_switch_true((act as Object).get("switch_flag")):
			return false
	return true


static func _item1177_on_use(ctx: Dictionary) -> Variant:
	# data/items.ts:1745-1747
	(ctx["target"] as Object).set("switch_flag", true)
	return EventCoreRef.NO_CHANGE


static func _item1177_on_end(ctx: Dictionary) -> Variant:
	# data/items.ts:1748-1750
	(ctx["state"] as Dictionary).erase("eject")
	return EventCoreRef.NO_CHANGE


static func _item1180_on_start(ctx: Dictionary) -> Variant:
	# data/items.ts:5313-5317
	var pkmn: Object = ctx["target"]
	var fld: Object = (ctx["battle"] as Object).get("field")
	if not bool(pkmn.call("ignoring_item")) and fld != null and bool(fld.call("has_pseudo_weather", "cond_433")):
		pkmn.call("use_item")
	return EventCoreRef.NO_CHANGE


static func _item1180_on_any_pw_change(ctx: Dictionary) -> Variant:
	# data/items.ts:5318-5323 (pass holder as source so self-boost does not trigger foe-drop abilities)
	var holder: Object = ctx["effect_holder"]
	var fld: Object = (ctx["battle"] as Object).get("field")
	if fld != null and bool(fld.call("has_pseudo_weather", "cond_433")):
		holder.call("use_item", holder)
	return EventCoreRef.NO_CHANGE
