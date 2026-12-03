# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch B scripted moves (Item 105 / Slice 5a, 44 moves) translated from
# pokemon-showdown@0.11.11 data/moves.ts and data/mods/gen8/moves.ts.
# 17 of the 44 are pure metadata setters handled by run_move_effects + field_conditions.gd:
#   weather: #201, #240, #241, #258; terrain: #580, #581, #604, #678;
#   pseudo-weather: #300, #346, #356, #433, #472, #478, #569, #587, #721.
# The remaining 27 scripted moves are registered below.
# Doubles-only, FFA, and Z/Max branches are omitted with Showdown line references.

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")

const WEATHER_HARSH_SUN: int = 6
const WEATHER_HEAVY_RAIN: int = 7

# Entry hazard side conditions (#191, #390, #446, #564; Max hazard omitted per Decision 36).
const HAZARD_CONDS: Array[String] = ["cond_191", "cond_390", "cond_446", "cond_564"]
# Target side conditions cleared by #432 (data/moves.ts:3461; Max hazard omitted).
const M432_TARGET_CONDS: Array[String] = [
	"cond_115", "cond_113", "cond_694", "cond_219", "cond_54",
	"cond_191", "cond_390", "cond_446", "cond_564",
]
# Swappable side conditions for #756 (data/moves.ts:3042-3044; Max conditions omitted).
const M756_SWAP_CONDS: Array[String] = [
	"cond_54", "cond_113", "cond_115", "cond_191", "cond_219", "cond_366",
	"cond_390", "cond_446", "cond_518", "cond_519", "cond_520", "cond_564",
	"cond_694", "cond_381",
]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/effects/moves_batch_b.gd") as GDScript

	# --- Weather accuracy, boost, type/power, healing, and screen gate (10) ---
	# #59 Gen 8 override (data/mods/gen8/moves.ts:37-42)
	_reg_move(event_core, 59, {"onModifyMove": Callable(scr, "_m59_on_modify_move")})
	# #74 (data/moves.ts:7870-7876)
	_reg_move(event_core, 74, {"onModifyMove": Callable(scr, "_m74_on_modify_move")})
	# #87 (:19441-19452), #542 (:9038-9049)
	for mid in [87, 542]:
		_reg_move(event_core, mid, {"onModifyMove": Callable(scr, "_on_modify_weather_acc")})
	# #234 (:12290-12311), #235 (:18728-18749), #236 (:12254-12275)
	for mid in [234, 235, 236]:
		_reg_move(event_core, mid, {"onHit": Callable(scr, "_on_hit_weather_heal")})
	# #311 (:20695-20733)
	_reg_move(event_core, 311, {
		"onModifyType": Callable(scr, "_m311_on_modify_type"),
		"onModifyMove": Callable(scr, "_m311_on_modify_move"),
	})
	# #659 (:16365-16376; Gen 8 pp 10 in battle_data_overrides.json)
	_reg_move(event_core, 659, {"onHit": Callable(scr, "_m659_on_hit")})
	# #694 Gen 8 override (data/mods/gen8/moves.ts:19-24); cond_694 registered in field_conditions.gd
	_reg_move(event_core, 694, {"onTry": Callable(scr, "_m694_on_try")})

	# --- Terrain readers & healing (8) ---
	# #290 (:15903-15931)
	_reg_move(event_core, 290, {"onModifyMove": Callable(scr, "_m290_on_modify_move")})
	# #666 (:5828-5843)
	_reg_move(event_core, 666, {"onHit": Callable(scr, "_m666_on_hit")})
	# #797 (:4953-4963)
	_reg_move(event_core, 797, {
		"onBasePower": Callable(scr, "_on_bp_terrain_1_5").bind(FieldStateRef.TERRAIN_PSYCHIC),
		"onModifyMove": Callable(scr, "_m797_on_modify_move"),
	})
	# #798 (:17896-17904)
	_reg_move(event_core, 798, {
		"onTry": Callable(scr, "_m798_on_try"),
		"onHit": Callable(scr, "_m798_clear_terrain"),
		"onAfterSubDamage": Callable(scr, "_m798_clear_terrain"),
	})
	# #802 (:12145-12150)
	_reg_move(event_core, 802, {
		"onBasePower": Callable(scr, "_on_bp_terrain_1_5").bind(FieldStateRef.TERRAIN_MISTY),
	})
	# #803 (:7665-7669; Gen 8 power 70 in battle_data_overrides.json)
	_reg_move(event_core, 803, {"onModifyPriority": Callable(scr, "_m803_on_modify_priority")})
	# #804 (:15136-15142)
	_reg_move(event_core, 804, {"basePowerCallback": Callable(scr, "_m804_base_power")})
	# #805 (:19268-19290)
	_reg_move(event_core, 805, {
		"onModifyType": Callable(scr, "_m805_on_modify_type"),
		"onModifyMove": Callable(scr, "_m805_on_modify_move"),
	})

	# --- Future attacks (2) ---
	# #248 (:6402-6422, gen8:170-173) & #353 (:3856-3875); future_move slot cond in field_conditions.gd
	_reg_move(event_core, 248, {"onTry": Callable(scr, "_on_try_future_move").bind(248, 120, "psychic")})
	_reg_move(event_core, 353, {"onTry": Callable(scr, "_on_try_future_move").bind(353, 140, "steel")})

	# --- Field/side utility & pseudo-weather readers (7) ---
	# #114 (:8168-8173)
	_reg_move(event_core, 114, {"onHitField": Callable(scr, "_m114_on_hit_field")})
	# #150 (:17688-17697)
	_reg_move(event_core, 150, {
		"onTry": Callable(scr, "_m150_on_try"),
		"onTryHit": Callable(scr, "_m150_on_try_hit"),
	})
	# #229 (:14698-14729)
	_reg_move(event_core, 229, {
		"onAfterHit": Callable(scr, "_m229_on_after_hit").bind(false),
		"onAfterSubDamage": Callable(scr, "_m229_on_after_hit").bind(true),
	})
	# #432 (:3457-3477)
	_reg_move(event_core, 432, {"onHit": Callable(scr, "_m432_on_hit")})
	# #497 (:4408-4423); cond_497 pseudo-weather registered in field_conditions.gd
	_reg_move(event_core, 497, {
		"basePowerCallback": Callable(scr, "_m497_base_power"),
		"onTryMove": Callable(scr, "_m497_on_try_move"),
	})
	# #756 (:3041-3095; FFA branch :3046-3065 omitted)
	_reg_move(event_core, 756, {"onHitField": Callable(scr, "_m756_on_hit_field")})
	# #788 (:7741-7745)
	_reg_move(event_core, 788, {"onBasePower": Callable(scr, "_m788_on_base_power")})

# --- Shared helpers ---

static func _reg_move(ec: Object, mid: int, cbs: Dictionary, extra: Dictionary = {}) -> void:
	var d: Dictionary = {"id": mid, "effect_type": "Move", "callbacks": cbs}
	for k in extra.keys():
		d[k] = extra[k]
	ec.register_effect("move:%d" % mid, d)

static func _is_grounded(pkmn: Variant) -> bool:
	if not (pkmn is Object):
		return false
	var g: Variant = (pkmn as Object).call("is_grounded")
	return g is bool and bool(g)

static func _is_weather(fld: Variant, wid: int) -> bool:
	if not (fld is Object):
		return wid == FieldStateRef.WEATHER_NONE
	if (fld as Object).has_method("is_weather"):
		return bool((fld as Object).call("is_weather", wid))
	if bool((fld as Object).call("suppressing_weather")):
		return wid == FieldStateRef.WEATHER_NONE
	return int((fld as Object).get("weather_id")) == wid

static func _is_terrain(fld: Variant, tid: int) -> bool:
	if not (fld is Object):
		return tid == FieldStateRef.TERRAIN_NONE
	if (fld as Object).has_method("is_terrain"):
		return bool((fld as Object).call("is_terrain", tid))
	return int((fld as Object).get("terrain_id")) == tid

static func _effective_weather(battle: Object, pkmn: Variant) -> int:
	# sim/pokemon.ts:2195-2212 (item #1181 ignores sun/rain)
	if pkmn is Object and (pkmn as Object).has_method("effective_weather"):
		return int((pkmn as Object).call("effective_weather"))
	var fld: Object = battle.get("field")
	if fld == null or bool(fld.call("suppressing_weather")):
		return FieldStateRef.WEATHER_NONE
	var wid: int = int(fld.get("weather_id"))
	if wid in [FieldStateRef.WEATHER_SUN, FieldStateRef.WEATHER_RAIN, WEATHER_HARSH_SUN, WEATHER_HEAVY_RAIN] and pkmn is Object and bool((pkmn as Object).call("has_item", 1181)):
		return FieldStateRef.WEATHER_NONE
	return wid

static func _finish_heal(battle: Object, target: Object, source: Variant, amount: int, eff: Variant) -> Variant:
	var res: Variant = battle.call("heal", amount, target, source, eff)
	var ok: bool = (res is int and int(res) > 0) or (res is float and float(res) > 0.0) or (res is bool and bool(res))
	if not ok:
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NOT_FAIL
	return true

# --- Weather readers & screen gate ---

static func _m59_on_modify_move(ctx: Dictionary) -> Variant:
	# Gen 8 override (data/mods/gen8/moves.ts:39-41): checks WEATHER_HAIL only.
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	if _is_weather((ctx["battle"] as Object).get("field"), FieldStateRef.WEATHER_HAIL):
		move["accuracy"] = true
	return EventCoreRef.NO_CHANGE

static func _m74_on_modify_move(ctx: Dictionary) -> Variant:
	# #74 (data/moves.ts:7870-7876; ability #315 reads absent in Gen 8)
	var battle: Object = ctx["battle"]
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var pokemon: Object = ctx["target"]
	if bool(pokemon.call("has_ability", 315)) and not _is_weather(battle.get("field"), FieldStateRef.WEATHER_SUN):
		move.erase("boosts")
	elif _effective_weather(battle, pokemon) in [FieldStateRef.WEATHER_SUN, WEATHER_HARSH_SUN]:
		move["boosts"] = {"atk": 2, "spa": 2}
	return EventCoreRef.NO_CHANGE

static func _on_modify_weather_acc(ctx: Dictionary) -> Variant:
	# #87 (:19441-19452), #542 (:9038-9049): reads target.effective_weather().
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var target: Variant = ctx["source"]
	if target is Object:
		var w: int = _effective_weather(ctx["battle"], target)
		if w in [FieldStateRef.WEATHER_RAIN, WEATHER_HEAVY_RAIN]:
			move["accuracy"] = true
		elif w in [FieldStateRef.WEATHER_SUN, WEATHER_HARSH_SUN]:
			move["accuracy"] = 50
	return EventCoreRef.NO_CHANGE

static func _on_hit_weather_heal(ctx: Dictionary) -> Variant:
	# #234 (:12290-12311), #235 (:18728-18749), #236 (:12254-12275)
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var w: int = _effective_weather(battle, pkmn)
	var factor: float = 0.5
	if w in [FieldStateRef.WEATHER_SUN, WEATHER_HARSH_SUN]:
		factor = 0.667
	elif w in [FieldStateRef.WEATHER_RAIN, WEATHER_HEAVY_RAIN, FieldStateRef.WEATHER_SAND, FieldStateRef.WEATHER_HAIL]:
		factor = 0.25
	return _finish_heal(battle, pkmn, pkmn, EventCoreRef.modify(int(pkmn.get("max_hp")), factor), ctx["effect"])

static func _m311_on_modify_type(ctx: Dictionary) -> Variant:
	# #311 (data/moves.ts:20695-20713)
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var w: int = _effective_weather(ctx["battle"], ctx["target"])
	if w in [FieldStateRef.WEATHER_SUN, WEATHER_HARSH_SUN]:
		move["type"] = "fire"
	elif w in [FieldStateRef.WEATHER_RAIN, WEATHER_HEAVY_RAIN]:
		move["type"] = "water"
	elif w == FieldStateRef.WEATHER_SAND:
		move["type"] = "rock"
	elif w == FieldStateRef.WEATHER_HAIL:
		move["type"] = "ice"
	return EventCoreRef.NO_CHANGE

static func _m311_on_modify_move(ctx: Dictionary) -> Variant:
	# #311 (data/moves.ts:20714-20733)
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var w: int = _effective_weather(ctx["battle"], ctx["target"])
	if w in [FieldStateRef.WEATHER_SUN, WEATHER_HARSH_SUN, FieldStateRef.WEATHER_RAIN, WEATHER_HEAVY_RAIN, FieldStateRef.WEATHER_SAND, FieldStateRef.WEATHER_HAIL]:
		move["power"] = int(move.get("power", 50)) * 2
	return EventCoreRef.NO_CHANGE

static func _m659_on_hit(ctx: Dictionary) -> Variant:
	# #659 (data/moves.ts:16365-16376)
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var factor: float = 0.667 if _is_weather(battle.get("field"), FieldStateRef.WEATHER_SAND) else 0.5
	return _finish_heal(battle, pkmn, pkmn, EventCoreRef.modify(int(pkmn.get("max_hp")), factor), ctx["effect"])

static func _m694_on_try(ctx: Dictionary) -> Variant:
	# #694 Gen 8 override (data/mods/gen8/moves.ts:21-23): checks WEATHER_HAIL only.
	return _is_weather((ctx["battle"] as Object).get("field"), FieldStateRef.WEATHER_HAIL)

# --- Terrain readers & healing ---

static func _m290_on_modify_move(ctx: Dictionary) -> Variant:
	# #290 (data/moves.ts:15903-15931)
	var fld: Object = (ctx["battle"] as Object).get("field")
	if _is_terrain(fld, FieldStateRef.TERRAIN_NONE):
		return EventCoreRef.NO_CHANGE
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var secs: Array = []
	if _is_terrain(fld, FieldStateRef.TERRAIN_ELECTRIC):
		secs.append({"chance": 30, "status": StatsRef.STATUS_PAR})
	elif _is_terrain(fld, FieldStateRef.TERRAIN_GRASSY):
		secs.append({"chance": 30, "status": StatsRef.STATUS_SLP})
	elif _is_terrain(fld, FieldStateRef.TERRAIN_MISTY):
		secs.append({"chance": 30, "boosts": {"spa": -1}})
	elif _is_terrain(fld, FieldStateRef.TERRAIN_PSYCHIC):
		secs.append({"chance": 30, "boosts": {"spe": -1}})
	move["secondaries"] = secs
	return EventCoreRef.NO_CHANGE

static func _m666_on_hit(ctx: Dictionary) -> Variant:
	# #666 (data/moves.ts:5828-5843): modify(max_hp, 0.667) on TERRAIN_GRASSY, ceil(max_hp * 0.5) otherwise.
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var mhp: int = int(target.get("max_hp"))
	var amt: int = EventCoreRef.modify(mhp, 0.667) if _is_terrain(battle.get("field"), FieldStateRef.TERRAIN_GRASSY) else int(ceil(float(mhp) * 0.5))
	return _finish_heal(battle, target, ctx["source"], amt, ctx["effect"])

static func _on_bp_terrain_1_5(ctx: Dictionary, req_terrain: int) -> Variant:
	# #797 (:4953-4958), #802 (:12145-12150)
	var battle: Object = ctx["battle"]
	if _is_terrain(battle.get("field"), req_terrain) and _is_grounded(ctx["target"]):
		ctx["event_core"].chain_modify(battle, 1.5)
	return EventCoreRef.NO_CHANGE

static func _m797_on_modify_move(ctx: Dictionary) -> Variant:
	# #797 (data/moves.ts:4959-4963)
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	if _is_terrain((ctx["battle"] as Object).get("field"), FieldStateRef.TERRAIN_PSYCHIC) and _is_grounded(ctx["target"]):
		move["target"] = "allAdjacentFoes"
	return EventCoreRef.NO_CHANGE

static func _m798_on_try(ctx: Dictionary) -> Variant:
	# #798 (data/moves.ts:17896-17898)
	return not _is_terrain((ctx["battle"] as Object).get("field"), FieldStateRef.TERRAIN_NONE)

static func _m798_clear_terrain(ctx: Dictionary) -> Variant:
	# #798 (data/moves.ts:17899-17904)
	var fld: Object = (ctx["battle"] as Object).get("field")
	if fld != null:
		fld.call("clear_terrain")
	return EventCoreRef.NO_CHANGE

static func _m803_on_modify_priority(ctx: Dictionary) -> Variant:
	# #803 (data/moves.ts:7665-7669)
	if _is_terrain((ctx["battle"] as Object).get("field"), FieldStateRef.TERRAIN_GRASSY) and _is_grounded(ctx["target"]):
		return int(ctx["relay_var"]) + 1
	return EventCoreRef.NO_CHANGE

static func _m804_base_power(battle: Object, _source: Object, target: Object, move: Dictionary) -> int:
	# #804 (data/moves.ts:15136-15142)
	var bp: int = int(move.get("power", 70))
	return (bp * 2) if (_is_terrain(battle.get("field"), FieldStateRef.TERRAIN_ELECTRIC) and _is_grounded(target)) else bp

static func _m805_on_modify_type(ctx: Dictionary) -> Variant:
	# #805 (data/moves.ts:19268-19284)
	if not _is_grounded(ctx["target"]):
		return EventCoreRef.NO_CHANGE
	var fld: Object = (ctx["battle"] as Object).get("field")
	var tid: int = int(fld.get("terrain_id")) if fld != null else FieldStateRef.TERRAIN_NONE
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	match tid:
		FieldStateRef.TERRAIN_ELECTRIC: move["type"] = "electric"
		FieldStateRef.TERRAIN_GRASSY: move["type"] = "grass"
		FieldStateRef.TERRAIN_MISTY: move["type"] = "fairy"
		FieldStateRef.TERRAIN_PSYCHIC: move["type"] = "psychic"
	return EventCoreRef.NO_CHANGE

static func _m805_on_modify_move(ctx: Dictionary) -> Variant:
	# #805 (data/moves.ts:19285-19290)
	var fld: Object = (ctx["battle"] as Object).get("field")
	var tid: int = int(fld.get("terrain_id")) if fld != null else FieldStateRef.TERRAIN_NONE
	if tid != FieldStateRef.TERRAIN_NONE and _is_grounded(ctx["target"]):
		var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
		move["power"] = int(move.get("power", 50)) * 2
	return EventCoreRef.NO_CHANGE

# --- Future attacks (#248, #353) ---

static func _on_try_future_move(ctx: Dictionary, mid: int, bp: int, mtype: String) -> Variant:
	# #248 (:6402-6422, gen8:170-173) & #353 (:3856-3875)
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if bool(move.get("no_move_callbacks", false)):
		return EventCoreRef.NO_CHANGE
	var source: Object = ctx["target"]
	var target: Variant = ctx["source"]
	if not (target is Object):
		return false
	var t_side: Variant = (target as Object).get("side")
	if not (t_side is Object):
		return false
	if EventCoreRef.is_empty_return((t_side as Object).call("add_slot_condition", target, "future_move", source, move)):
		return false
	var sidx: int = int((target as Object).get("slot"))
	var sl_arr: Array = (t_side as Object).get("slot_conditions")
	if sidx >= 0 and sidx < sl_arr.size() and (sl_arr[sidx] as Dictionary).has("future_move"):
		var st: Dictionary = (sl_arr[sidx] as Dictionary)["future_move"]
		st["move_id"] = mid
		st["source_ref"] = weakref(source)
		st["move_data"] = {
			"id": mid,
			"accuracy": 100,
			"power": bp,
			"damage_class": "special",
			"priority": 0,
			"flags": ["called_by_118", "future_move"],
			"ignore_immunity": false,
			"effect_type": "Move",
			"type": mtype,
			"target": "normal",
			"no_move_callbacks": true,
		}
	return EventCoreRef.NOT_FAIL

# --- Field/side utility & pseudo-weather readers ---

static func _m114_on_hit_field(ctx: Dictionary) -> Variant:
	# #114 (data/moves.ts:8168-8173)
	var battle: Object = ctx["battle"]
	battle.call("emit_event", "clearallboost", {"from": "move:114"})
	for pkmn in (battle.call("get_all_active") as Array):
		if pkmn is Object:
			(pkmn as Object).call("clear_boosts")
	return EventCoreRef.NO_CHANGE

static func _m150_on_try(ctx: Dictionary) -> Variant:
	# #150 (data/moves.ts:17688-17694)
	var battle: Object = ctx["battle"]
	var fld: Object = battle.get("field")
	if fld != null and bool(fld.call("has_pseudo_weather", "cond_356")):
		var src: Object = ctx["target"]
		battle.call("record_action", {"side": int((src.get("side") as Object).get("id")), "kind": "cant", "volatile": "cond_356"})
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _m150_on_try_hit(_ctx: Dictionary) -> Variant:
	# #150 (data/moves.ts:17695-17697): deliberate no-op.
	return EventCoreRef.NO_CHANGE

static func _m229_on_after_hit(ctx: Dictionary, check_hp: bool) -> Variant:
	# #229 (data/moves.ts:14698-14729; Max hazard :14703/:14719 omitted per Decision 36)
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if bool(move.get("has_ability_125_suppress", false)):
		return EventCoreRef.NO_CHANGE
	var pkmn: Variant = ctx["source"]
	if not (pkmn is Object):
		return EventCoreRef.NO_CHANGE
	var p: Object = pkmn
	if not check_hp or int(p.get("hp")) > 0:
		p.call("remove_volatile", "cond_73")
	var p_side: Variant = p.get("side")
	if p_side is Object:
		for sc in HAZARD_CONDS:
			if not check_hp or int(p.get("hp")) > 0:
				(p_side as Object).call("remove_side_condition", sc)
	if (not check_hp or int(p.get("hp")) > 0) and (p.get("volatiles") as Dictionary).has("partially_trapped"):
		p.call("remove_volatile", "partially_trapped")
	return EventCoreRef.NO_CHANGE

static func _m432_on_hit(ctx: Dictionary) -> Variant:
	# #432 (data/moves.ts:3457-3477; Max hazard :3460 omitted per Decision 36)
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var source: Object = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var success: bool = false
	if not (target.get("volatiles") as Dictionary).has("cond_164") or bool(move.get("infiltrates", false)):
		var bres: Variant = battle.call("boost", {"evasion": -1}, target, source, move)
		success = bres is bool and bool(bres)
	var t_side: Variant = target.get("side")
	if t_side is Object:
		for sc in M432_TARGET_CONDS:
			if bool((t_side as Object).call("remove_side_condition", sc)):
				if sc in HAZARD_CONDS:
					success = true
	var s_side: Variant = source.get("side")
	if s_side is Object:
		for sc in HAZARD_CONDS:
			if bool((s_side as Object).call("remove_side_condition", sc)):
				success = true
	var fld: Object = battle.get("field")
	if fld != null:
		fld.call("clear_terrain")
	return success

static func _m497_base_power(battle: Object, _source: Object, _target: Object, move: Dictionary) -> int:
	# #497 (data/moves.ts:4408-4415)
	var bp: int = int(move.get("power", 40))
	var fld: Object = battle.get("field")
	if fld != null:
		var pw: Dictionary = fld.get("pseudo_weather")
		if pw.has("cond_497") and pw["cond_497"] is Dictionary:
			bp *= int((pw["cond_497"] as Dictionary).get("multiplier", 1))
	return bp

static func _m497_on_try_move(ctx: Dictionary) -> Variant:
	# #497 (data/moves.ts:4421-4423)
	var fld: Object = (ctx["battle"] as Object).get("field")
	if fld != null and fld.has_method("add_pseudo_weather"):
		fld.call("add_pseudo_weather", "cond_497", ctx["target"], ctx["effect"])
	return EventCoreRef.NO_CHANGE

static func _m756_on_hit_field(ctx: Dictionary) -> Variant:
	# #756 (data/moves.ts:3041-3095; FFA :3046-3065 & Max conditions :3043 omitted)
	var src: Variant = ctx["source"]
	if not (src is Object):
		return false
	var s_side: Variant = (src as Object).get("side")
	var f_side: Variant = (s_side as Object).call("foe_side") if s_side is Object else null
	if not (s_side is Object) or not (f_side is Object):
		return false
	var s_sc: Dictionary = (s_side as Object).get("side_conditions")
	var f_sc: Dictionary = (f_side as Object).get("side_conditions")
	var s_tmp: Dictionary = {}
	var f_tmp: Dictionary = {}
	var success: bool = false
	for k in s_sc.keys():
		if str(k) in M756_SWAP_CONDS:
			s_tmp[k] = s_sc[k]
			s_sc.erase(k)
			success = true
	for k in f_sc.keys():
		if str(k) in M756_SWAP_CONDS:
			f_tmp[k] = f_sc[k]
			f_sc.erase(k)
			success = true
	for k in s_tmp.keys():
		var st: Dictionary = s_tmp[k]
		if st.has("target_ref"):
			st["target_ref"] = weakref(f_side)
		f_sc[k] = st
	for k in f_tmp.keys():
		var st: Dictionary = f_tmp[k]
		if st.has("target_ref"):
			st["target_ref"] = weakref(s_side)
		s_sc[k] = st
	if success:
		# data/moves.ts:3075-3092
		var battle: Object = ctx["battle"]
		var s_id: int = int((s_side as Object).get("id"))
		var f_id: int = int((f_side as Object).get("id"))
		for k in s_tmp.keys():
			battle.call("emit_event", "sideend", {"side": s_id, "cond": str(k), "from": "move:756"})
		for k in f_tmp.keys():
			battle.call("emit_event", "sideend", {"side": f_id, "cond": str(k), "from": "move:756"})
		for k in s_tmp.keys():
			var d1: Dictionary = {"side": f_id, "cond": str(k), "from": "move:756"}
			if (s_tmp[k] as Dictionary).has("layers"): d1["layers"] = int((s_tmp[k] as Dictionary)["layers"])
			battle.call("emit_event", "sidestart", d1)
		for k in f_tmp.keys():
			var d2: Dictionary = {"side": s_id, "cond": str(k), "from": "move:756"}
			if (f_tmp[k] as Dictionary).has("layers"): d2["layers"] = int((f_tmp[k] as Dictionary)["layers"])
			battle.call("emit_event", "sidestart", d2)
	return EventCoreRef.NO_CHANGE if success else false

static func _m788_on_base_power(ctx: Dictionary) -> Variant:
	# #788 (data/moves.ts:7741-7745)
	var battle: Object = ctx["battle"]
	var fld: Object = battle.get("field")
	if fld != null and bool(fld.call("has_pseudo_weather", "cond_356")):
		ctx["event_core"].chain_modify(battle, 1.5)
	return EventCoreRef.NO_CHANGE
