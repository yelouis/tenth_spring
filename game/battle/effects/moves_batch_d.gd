# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch D ability-, form-, & item-typed moves:
#   Item 111 / Slice 7 (7): #272 (:15318), #285 (:16585), #380 (:6427 + cond_380),
#     #388 (:21044), #493 (:16477), #494 (:4860), #687 (:2874, gen8 :86).
#   Item 113 / Slice 9 (1): #547 (:14929).
#   Item 114 / Slice 10a (3): #449 (:9821), #546 (:19060), #718 (:12492).
# Translated from pokemon-showdown@0.11.11 data/moves.ts; Dynamax & Gen 9 branches omitted.

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const AB_15: int = 15
const AB_54: int = 54
const AB_86: int = 86


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/effects/moves_batch_d.gd") as GDScript
	_reg_move(event_core, 272, {"onTryHit": Callable(scr, "_m272_on_try_hit"), "onHit": Callable(scr, "_m272_on_hit")})
	_reg_move(event_core, 285, {"onHit": Callable(scr, "_m285_on_hit")})
	_reg_move(event_core, 380, {"onTryHit": Callable(scr, "_try_hit_suppressible")})
	event_core.register_effect("cond_380", {
		"id": "cond_380", "effect_type": "Condition",
		"callbacks": {"onStart": Callable(scr, "_cond380_on_start"), "onCopy": Callable(scr, "_cond380_on_copy")},
	})
	_reg_move(event_core, 388, {
		"onTryImmunity": Callable(scr, "_m388_on_try_immunity"),
		"onTryHit": Callable(scr, "_try_hit_suppressible"),
		"onHit": Callable(scr, "_m388_on_hit"),
	})
	_reg_move(event_core, 449, {"onModifyType": Callable(scr, "_item_meta_on_modify_type").bind("plate_type", false)})
	_reg_move(event_core, 493, {"onTryHit": Callable(scr, "_m493_on_try_hit"), "onHit": Callable(scr, "_m493_on_hit")})
	_reg_move(event_core, 494, {"onTryHit": Callable(scr, "_m494_on_try_hit"), "onHit": Callable(scr, "_m494_on_hit")})
	_reg_move(event_core, 546, {"onModifyType": Callable(scr, "_item_meta_on_modify_type").bind("drive_type", true)})
	_reg_move(event_core, 547, {"onAfterMoveSecondarySelf": Callable(scr, "_m547_on_after_move_sec_self")})
	var m687_cb := Callable(scr, "_m687_on_hit")
	_reg_move(event_core, 687, {"onHit": m687_cb, "onAfterSubDamage": m687_cb})
	_reg_move(event_core, 718, {"onModifyType": Callable(scr, "_item_meta_on_modify_type").bind("memory_type", true)})


static func _reg_move(ec: Object, mid: int, cbs: Dictionary) -> void:
	ec.register_effect("move:%d" % mid, {"id": mid, "effect_type": "Move", "callbacks": cbs})

static func _ab_flag(ab_id: int, flag: String) -> bool:
	if ab_id <= 0:
		return false
	var scr: GDScript = AssetDBRef
	return bool(scr.call("ability_has_flag", ab_id, flag))

static func _check_set_ab(old_ab: Variant) -> Variant:
	if old_ab is bool and not bool(old_ab):
		return false
	if old_ab is String and (old_ab == EventCoreRef.NULL or old_ab == EventCoreRef.NOT_FAIL or old_ab == ""):
		return old_ab
	if old_ab is int and int(old_ab) <= 0:
		return EventCoreRef.NOT_FAIL
	return EventCoreRef.NO_CHANGE

# #272 (data/moves.ts:15327-15334)
static func _m272_on_try_hit(ctx: Dictionary) -> Variant:
	var t_ab: int = int((ctx["target"] as Object).get("ability_id"))
	var s_ab: int = int((ctx["source"] as Object).get("ability_id"))
	if t_ab == s_ab or _ab_flag(t_ab, "fails_copied_by_272") or _ab_flag(s_ab, "cant_suppress"):
		return false
	return EventCoreRef.NO_CHANGE

static func _m272_on_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	return _check_set_ab((ctx["source"] as Object).call("set_ability", int(tgt.get("ability_id")), tgt))

# #285 (data/moves.ts:16594-16596)
static func _m285_on_hit(ctx: Dictionary) -> Variant:
	return (ctx["battle"] as Object).call("skill_swap", ctx["source"], ctx["target"])

# #380 & cond_380 (data/moves.ts:6437-6456)
static func _try_hit_suppressible(ctx: Dictionary) -> Variant:
	return false if _ab_flag(int((ctx["target"] as Object).get("ability_id")), "cant_suppress") else EventCoreRef.NO_CHANGE

static func _cond380_on_start(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var ab_id: int = int(pkmn.get("ability_id"))
	if ab_id > 0:
		var ec: Object = ctx["event_core"]
		ec.single_event(ctx["battle"], "End", ec.get_effect("ability:%d" % ab_id), pkmn.get("ability_state"), pkmn, pkmn, ec.get_effect("cond_380"))
		# data/moves.ts:6449
		(ctx["battle"] as Object).call("emit_event", "endability", {"ability_id": ab_id, "from": "cond_380"}, pkmn)
	return EventCoreRef.NO_CHANGE

static func _cond380_on_copy(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if _ab_flag(int(pkmn.get("ability_id")), "cant_suppress"):
		pkmn.call("remove_volatile", "cond_380")
	return EventCoreRef.NO_CHANGE

# #388 (data/moves.ts:21053-21069)
static func _m388_on_try_immunity(ctx: Dictionary) -> Variant:
	var ab_id: int = int((ctx["target"] as Object).get("ability_id"))
	return false if (ab_id == AB_54 or ab_id == AB_15) else EventCoreRef.NO_CHANGE

static func _m388_on_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var chk: Variant = _check_set_ab(tgt.call("set_ability", AB_15))
	if not (chk is String and chk == EventCoreRef.NO_CHANGE):
		return chk
	if int(tgt.get("status")) == StatsRef.STATUS_SLP:
		tgt.call("cure_status")
	return EventCoreRef.NO_CHANGE

# #493 (data/moves.ts:16486-16494)
static func _m493_on_try_hit(ctx: Dictionary) -> Variant:
	var ab_id: int = int((ctx["target"] as Object).get("ability_id"))
	return false if (_ab_flag(ab_id, "cant_suppress") or ab_id == AB_86 or ab_id == AB_54) else EventCoreRef.NO_CHANGE

static func _m493_on_hit(ctx: Dictionary) -> Variant:
	return _check_set_ab((ctx["target"] as Object).call("set_ability", AB_86))

# #494 (data/moves.ts:4869-4883)
static func _m494_on_try_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var t_ab: int = int(tgt.get("ability_id"))
	var s_ab: int = int(src.get("ability_id"))
	if tgt == src or t_ab == s_ab or _ab_flag(t_ab, "cant_suppress") or t_ab == AB_54 or _ab_flag(s_ab, "not_given_by_494"):
		return false
	return EventCoreRef.NO_CHANGE

static func _m494_on_hit(ctx: Dictionary) -> Variant:
	var src: Object = ctx["source"]
	return _check_set_ab((ctx["target"] as Object).call("set_ability", int(src.get("ability_id")), src))

# #449 (data/moves.ts:9830-9836), #546 (:19070-19073), #718 (:12502-12505)
static func _item_meta_on_modify_type(ctx: Dictionary, meta_key: String, fallback_normal: bool) -> Variant:
	var pkmn: Object = ctx["target"]
	var mv: Variant = ctx["relay_var"]
	if not (mv is Dictionary) or bool(pkmn.call("ignoring_item")):
		return EventCoreRef.NO_CHANGE
	var iid: int = int(pkmn.get("item_id"))
	var item_type: String = ""
	if iid > 0:
		var scr: GDScript = AssetDBRef
		var meta: Dictionary = scr.call("item_meta", iid) as Dictionary
		item_type = str(meta.get(meta_key, "")).to_lower()
	if item_type != "":
		(mv as Dictionary)["type"] = item_type
	elif fallback_normal:
		(mv as Dictionary)["type"] = "normal"
	return EventCoreRef.NO_CHANGE

# #547 (data/moves.ts:14929-14951)
# R8: pokemon.baseSpecies.baseSpecies === species:648 -> base_species_dex (:14943); pokemon.species.id === form:10018 -> pokemon_id (:14944)
static func _m547_on_after_move_sec_self(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("base_species_dex")) == 648 and not bool(pkmn.get("transformed")):
		var next_pid: int = 648 if int(pkmn.get("pokemon_id")) == 10018 else 10018
		pkmn.call("forme_change", next_pid, ctx["effect"], false)
	return EventCoreRef.NO_CHANGE

# #687 (data/moves.ts:2884-2893)
static func _m687_on_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var q: Object = (ctx["battle"] as Object).get("queue")
	if _ab_flag(int(tgt.get("ability_id")), "cant_suppress") or bool(tgt.get("newly_switched")) \
		or (q != null and not (q.call("will_move", tgt) as Dictionary).is_empty()):
		return EventCoreRef.NO_CHANGE
	tgt.call("add_volatile", "cond_380")
	return EventCoreRef.NO_CHANGE
