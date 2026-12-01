# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch D item abilities (Item 114 / Slice 10a: 5 abilities)
# translated from pokemon-showdown@0.11.11 data/abilities.ts:
#   #103 (:2268), #119 (:1535), #121 (:2762), #127 (:5250), #225 (:3889).
# Item suppression for #103 lives in BattlerState.ignoring_item();
# type changes for #121/#225 live on species:493/species:773 conditions.

const EventCoreRef := preload("res://battle/event_core.gd")


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/abilities/abilities_batch_d.gd") as GDScript
	# #103 (data/abilities.ts:2268-2280): onSwitchInPriority 1; ends held item on start
	_reg_ab(event_core, 103, {"onStart": Callable(scr, "_ab103_on_start")}, {"onSwitchIn": 1})
	# #119 (data/abilities.ts:1535-1547): message-only foe item reveal on switch-in
	_reg_ab(event_core, 119, {"onStart": Callable(scr, "_noop")})
	# #121 (data/abilities.ts:2762-2768) & #225 (:3889-3895): no ability callbacks (type on species condition)
	_reg_ab(event_core, 121, {})
	# #127 (data/abilities.ts:5250-5267): onSwitchInPriority 1; blocks foe berry eating
	_reg_ab(event_core, 127, {
		"onStart": Callable(scr, "_ab127_on_start"),
		"onEnd": Callable(scr, "_ab127_on_end"),
		"onFoeTryEatItem": Callable(scr, "_ab127_on_foe_try_eat_item"),
	}, {"onSwitchIn": 1})
	_reg_ab(event_core, 225, {})


static func _reg_ab(ec: Object, aid: int, cbs: Dictionary, priorities: Dictionary = {}) -> void:
	var d: Dictionary = {"id": "ability:%d" % aid, "effect_type": "Ability", "callbacks": cbs}
	if not priorities.is_empty():
		d["priorities"] = priorities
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


static func _ab127_on_start(ctx: Dictionary) -> Variant:
	# data/abilities.ts:5252-5256
	var st: Dictionary = ctx["state"]
	if bool(st.get("active", false)):
		return EventCoreRef.NO_CHANGE
	st["active"] = true
	return EventCoreRef.NO_CHANGE


static func _ab127_on_end(ctx: Dictionary) -> Variant:
	# data/abilities.ts:5257-5259
	(ctx["state"] as Dictionary)["active"] = false
	return EventCoreRef.NO_CHANGE


static func _ab127_on_foe_try_eat_item(ctx: Dictionary) -> Variant:
	# data/abilities.ts:5260-5262
	return not bool((ctx["state"] as Dictionary).get("active", false))
