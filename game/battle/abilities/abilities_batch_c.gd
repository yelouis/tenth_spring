# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch C abilities (Item 113 / Slice 9: 48 abilities)
# translated from pokemon-showdown@0.11.11 data/abilities.ts and
# data/mods/gen8/abilities.ts (Gen 8 overrides win on #117 hail, #209, #210, #241 flags).
#   Weather (19): 2, 8, 13, 33, 34, 44, 45, 70, 76, 81, 93, 94, 102, 115, 117, 146, 159, 191, 202
#   Terrain (5): 179, 226, 227, 228, 229
#   Priority (4): 100, 158, 177, 205
#   Suppression (4): 104, 163, 164, 256
#   Forms (13): 59, 122, 149, 161, 176, 197, 208, 209, 210, 211, 241, 248, 258
#   Trapping (3): 23, 42, 71

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const WEATHER_RAIN: int = 1
const WEATHER_SUN: int = 2
const WEATHER_SAND: int = 3
const WEATHER_HAIL: int = 4
const WEATHER_STRONG_WIND: int = 5
const AB159_TYPES: Array[String] = ["rock", "ground", "steel"]
const AB161_ALT_PIDS: Array[int] = [10017, 10178]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/abilities/abilities_batch_c.gd") as GDScript
	var noop_cb := Callable(scr, "_noop")

	# --- Weather (19) ---
	for spec in [[2, WEATHER_RAIN], [45, WEATHER_SAND], [70, WEATHER_SUN], [117, WEATHER_HAIL]]: # :1065,:4001,:1077, gen8 :952
		_reg_ab(event_core, int(spec[0]), {"onStart": Callable(scr, "_set_field_weather").bind(int(spec[1]))})
	_reg_ab(event_core, 191, { # :912
		"onStart": Callable(scr, "_set_field_weather").bind(WEATHER_STRONG_WIND),
		"onAnySetWeather": Callable(scr, "_ab191_on_any_set_weather"),
		"onEnd": Callable(scr, "_ab191_on_end"),
	})
	for aid in [13, 76]: # :540, :100
		_reg_ab(event_core, aid, {
			"onSwitchIn": Callable(scr, "_ab13_76_toggle").bind(aid, false, false),
			"onStart": Callable(scr, "_ab13_76_toggle").bind(aid, false, true),
			"onEnd": Callable(scr, "_ab13_76_toggle").bind(aid, true, false),
		}, {}, -1, -1, {"suppress_weather": true})
	for spec in [[8, WEATHER_SAND], [81, WEATHER_HAIL]]: # :4020, :4367
		var wid: int = int(spec[1])
		_reg_ab(event_core, int(spec[0]), {
			"onImmunity": Callable(scr, "_weather_imm").bind("weather:%d" % wid),
			"onModifyAccuracy": Callable(scr, "_weather_evasion").bind(wid),
		}, {"onModifyAccuracy": -1})
	for spec in [[33, WEATHER_RAIN, true], [34, WEATHER_SUN, true], [202, WEATHER_HAIL, false]]: # :4791,:505,:4320
		_reg_ab(event_core, int(spec[0]), {"onModifySpe": Callable(scr, "_weather_spe_2x").bind(int(spec[1]), bool(spec[2]))})
	_reg_ab(event_core, 146, { # :3988
		"onModifySpe": Callable(scr, "_weather_spe_2x").bind(WEATHER_SAND, false),
		"onImmunity": Callable(scr, "_weather_imm").bind("weather:%d" % WEATHER_SAND),
	})
	_reg_ab(event_core, 44, {"onWeather": Callable(scr, "_weather_heal_16").bind(WEATHER_RAIN, true)}) # :3749
	_reg_ab(event_core, 115, { # :1906
		"onWeather": Callable(scr, "_weather_heal_16").bind(WEATHER_HAIL, false),
		"onImmunity": Callable(scr, "_weather_imm").bind("weather:%d" % WEATHER_HAIL),
	})
	_reg_ab(event_core, 93, {"onResidual": Callable(scr, "_ab93_on_residual")}, {}, 5, 3) # :1884
	_reg_ab(event_core, 94, { # :4382
		"onModifySpA": Callable(scr, "_ab94_on_modify_spa"),
		"onWeather": Callable(scr, "_ab94_on_weather"),
	}, {"onModifySpA": 5})
	_reg_ab(event_core, 102, { # :2281
		"onSetStatus": Callable(scr, "_status_block_if").bind(102),
		"onTryAddVolatile": Callable(scr, "_yawn_block_if").bind(102),
	})
	_reg_ab(event_core, 159, { # :3964
		"onBasePower": Callable(scr, "_ab159_on_bp"),
		"onImmunity": Callable(scr, "_weather_imm").bind("weather:%d" % WEATHER_SAND),
	}, {"onBasePower": 21})

	# --- Terrain (5) ---
	_reg_ab(event_core, 179, {"onModifyDef": Callable(scr, "_ab179_on_mod_def")}, {"onModifyDef": 6}) # :1686
	for spec in [[226, 1], [227, 4], [228, 3], [229, 2]]: # :1175,:3556,:2679,:1695
		_reg_ab(event_core, int(spec[0]), {"onStart": Callable(scr, "_set_field_terrain").bind(int(spec[1]))})

	# --- Priority (4) ---
	_reg_ab(event_core, 100, {"onFractionalPriority": Callable(scr, "_ret_neg_tenth")}) # :4484
	for aid in [158, 177, 205]: # :3414,:1580,:5153
		_reg_ab(event_core, aid, {"onModifyPriority": Callable(scr, "_mod_pri").bind(aid)})

	# --- Suppression (4) ---
	var ignore_ab_cb := Callable(scr, "_set_move_ignore_ability")
	for aid in [104, 163, 164]: # :2689,:5196,:4953
		_reg_ab(event_core, aid, {"onStart": Callable(scr, "_announce_ability").bind(aid), "onModifyMove": ignore_ab_cb})
	_reg_ab(event_core, 256, { # :2895
		"onSwitchIn": Callable(scr, "_ab256_on_switch_in"),
		"onEnd": Callable(scr, "_ab256_on_end"),
	}, {"onSwitchIn": 2})

	# --- Forms (13) ---
	_reg_ab(event_core, 59, { # :1461
		"onStart": Callable(scr, "_trigger_weather_change").bind(59),
		"onWeatherChange": Callable(scr, "_ab59_on_weather_change"),
	}, {"onSwitchIn": -2})
	var ab122_mod := Callable(scr, "_ab122_on_ally_mod")
	_reg_ab(event_core, 122, { # :1366
		"onStart": Callable(scr, "_trigger_weather_change").bind(122),
		"onWeatherChange": Callable(scr, "_ab122_on_weather_change"),
		"onAllyModifyAtk": ab122_mod, "onAllyModifySpD": ab122_mod,
	}, {"onSwitchIn": -2, "onAllyModifyAtk": 3, "onAllyModifySpD": 4})
	_reg_ab(event_core, 149, { # :2033
		"onBeforeSwitchIn": Callable(scr, "_ab149_on_before_switch_in"),
		"onDamagingHit": Callable(scr, "_ab149_on_dmg_hit"),
		"onEnd": Callable(scr, "_ab149_on_end"), "onFaint": Callable(scr, "_ab149_on_faint"),
	})
	_reg_ab(event_core, 161, { # :5575
		"onResidual": Callable(scr, "_ab161_on_residual"), "onEnd": Callable(scr, "_ab161_on_end"),
	}, {}, 29)
	event_core.register_effect("ability_161", {
		"id": "ability_161", "effect_type": "Condition",
		"callbacks": {"onStart": Callable(scr, "_ab161_vol_on_start"), "onEnd": Callable(scr, "_ab161_vol_on_end")},
	})
	_reg_ab(event_core, 176, {"onModifyMove": Callable(scr, "_ab176_on_mod_move")}, {"onModifyMove": 1}) # :4496
	_reg_ab(event_core, 197, { # :4232
		"onStart": Callable(scr, "_ab197_sync").bind(false), "onResidual": Callable(scr, "_ab197_sync").bind(true),
		"onSetStatus": Callable(scr, "_status_block_if").bind(197),
		"onTryAddVolatile": Callable(scr, "_yawn_block_if").bind(197),
	}, {"onSwitchIn": -1}, 29)
	_reg_ab(event_core, 208, { # :4043
		"onStart": Callable(scr, "_ab208_sync").bind(false), "onResidual": Callable(scr, "_ab208_sync").bind(true),
	}, {"onSwitchIn": -1}, 29)
	_reg_ab(event_core, 209, { # :960, gen8 :276
		"onDamage": Callable(scr, "_ab209_248_on_damage").bind(778, false),
		"onCriticalHit": Callable(scr, "_ab209_248_block").bind(778, false, false, false),
		"onEffectiveness": Callable(scr, "_ab209_248_block").bind(778, false, true, 0),
		"onUpdate": Callable(scr, "_ab209_on_update"),
	}, {"onDamage": 1})
	_reg_ab(event_core, 210, { # :360, gen8 :104
		"onSourceAfterFaint": Callable(scr, "_ab210_on_src_after_faint"),
		"onModifyMove": Callable(scr, "_ab210_on_mod_move"),
	}, {"onModifyMove": -1})
	_reg_ab(event_core, 211, {"onResidual": Callable(scr, "_ab211_on_residual")}, {}, 29) # :3385
	_reg_ab(event_core, 241, { # :1724, gen8 :412
		"onDamagingHit": Callable(scr, "_ab241_on_dmg_hit"),
		"onSourceTryPrimaryHit": Callable(scr, "_ab241_on_src_try_primary_hit"),
	})
	_reg_ab(event_core, 248, { # :1956
		"onStart": Callable(scr, "_ab248_restore").bind(false),
		"onDamage": Callable(scr, "_ab209_248_on_damage").bind(875, true),
		"onCriticalHit": Callable(scr, "_ab209_248_block").bind(875, true, false, false),
		"onEffectiveness": Callable(scr, "_ab209_248_block").bind(875, true, true, 0),
		"onUpdate": Callable(scr, "_ab248_on_update"),
		"onWeatherChange": Callable(scr, "_ab248_restore").bind(true),
	}, {"onSwitchIn": -2, "onDamage": 1})
	_reg_ab(event_core, 258, {"onResidual": Callable(scr, "_ab258_on_residual")}, {}, 29) # :1884

	# --- Trapping (3) ---
	for aid in [23, 42, 71]: # :4152,:2499,:210
		_reg_ab(event_core, aid, {
			"onFoeTrapPokemon": Callable(scr, "_foe_trap").bind(aid, false),
			"onFoeMaybeTrapPokemon": Callable(scr, "_foe_trap").bind(aid, true),
		})


# --- Registration & shared helpers ---

static func _reg_ab(ec: Object, aid: int, cbs: Dictionary, priorities: Dictionary = {}, res_ord: int = -1, res_sub: int = -1, extra: Dictionary = {}) -> void:
	var d: Dictionary = {"id": "ability:%d" % aid, "effect_type": "Ability", "callbacks": cbs}
	if not priorities.is_empty(): d["priorities"] = priorities
	if res_ord >= 0: d["residual_order"] = res_ord
	if res_sub >= 0: d["residual_sub_order"] = res_sub
	for k in extra.keys(): d[k] = extra[k]
	ec.register_effect("ability:%d" % aid, d)

static func _noop(_ctx: Dictionary) -> Variant: return EventCoreRef.NO_CHANGE
static func _ret_neg_tenth(_ctx: Dictionary) -> Variant: return -0.1

static func _announce_ability(ctx: Dictionary, aid: int) -> Variant:
	(ctx["battle"] as Object).call("emit_event", "ability", {"ability_id": aid}, ctx["target"])
	return EventCoreRef.NO_CHANGE
static func _move_type(ctx: Dictionary) -> String: return str((ctx["effect"] as Dictionary).get("type", "")).to_lower() if ctx.get("effect", null) is Dictionary else ""
static func _move_cat(ctx: Dictionary) -> String: return str((ctx["effect"] as Dictionary).get("damage_class", "")).to_lower() if ctx.get("effect", null) is Dictionary else ""

static func _set_move_ignore_ability(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Dictionary: (ctx["relay_var"] as Dictionary)["ignore_ability"] = true
	return EventCoreRef.NO_CHANGE

static func _status_guard_matches(tgt: Object, aid: int) -> bool:
	# data/abilities.ts:4257,4264 target.species.id (774 meteor) -> pokemon_id
	return (int(tgt.call("effective_weather")) == WEATHER_SUN) if aid == 102 else (int(tgt.get("pokemon_id")) == 774 and not bool(tgt.get("transformed")))

static func _status_block_if(ctx: Dictionary, aid: int) -> Variant:
	if not _status_guard_matches(ctx["target"] as Object, aid): return EventCoreRef.NO_CHANGE
	if ctx["effect"] is Dictionary and int((ctx["effect"] as Dictionary).get("status", 0)) > 0:
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
	return false

static func _yawn_block_if(ctx: Dictionary, aid: int) -> Variant:
	if ctx["relay_var"] is Dictionary and str((ctx["relay_var"] as Dictionary).get("id", "")) == "cond_281" and _status_guard_matches(ctx["target"] as Object, aid):
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE


# --- Weather & terrain handlers ---

static func _set_field_weather(ctx: Dictionary, wid: int) -> Variant:
	((ctx["battle"] as Object).get("field") as Object).call("set_weather", wid)
	return EventCoreRef.NO_CHANGE

static func _set_field_terrain(ctx: Dictionary, tid: int) -> Variant:
	((ctx["battle"] as Object).get("field") as Object).call("set_terrain", tid)
	return EventCoreRef.NO_CHANGE

static func _ab191_on_any_set_weather(ctx: Dictionary) -> Variant:
	if int(((ctx["battle"] as Object).get("field") as Object).get("weather_id")) == WEATHER_STRONG_WIND:
		var eff_id: String = str((ctx["effect"] as Dictionary).get("id", "")) if ctx["effect"] is Dictionary else ""
		if eff_id != "weather:%d" % WEATHER_STRONG_WIND: return false
	return EventCoreRef.NO_CHANGE

static func _ab191_on_end(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var fld: Object = battle.get("field")
	var ws: Dictionary = fld.get("weather_state")
	var sr: Variant = ws.get("source_ref", null)
	var wsrc: Object = (sr as WeakRef).get_ref() as Object if sr is WeakRef else (sr as Object if sr is Object else null)
	var pkmn: Object = ctx["target"]
	if wsrc != pkmn: return EventCoreRef.NO_CHANGE
	for other in (battle.call("get_all_active") as Array):
		if other is Object and other != pkmn and bool((other as Object).call("has_ability", 191)):
			ws["source_ref"] = weakref(other)
			return EventCoreRef.NO_CHANGE
	fld.call("clear_weather")
	return EventCoreRef.NO_CHANGE

static func _ab13_76_toggle(ctx: Dictionary, aid: int, ending: bool, announce: bool = false) -> Variant:
	(ctx["state"] as Dictionary)["ending"] = ending
	if announce and not ending:
		# data/abilities.ts:103,543
		(ctx["battle"] as Object).call("emit_event", "ability", {"ability_id": aid}, ctx["target"])
	var ec: Object = ctx["event_core"]
	ec.each_event(ctx["battle"], "WeatherChange", ec.get_effect("ability:%d" % aid))
	return EventCoreRef.NO_CHANGE

static func _weather_imm(ctx: Dictionary, req_key: String) -> Variant:
	return false if str(ctx["relay_var"]) == req_key else EventCoreRef.NO_CHANGE

static func _weather_evasion(ctx: Dictionary, req_wid: int) -> Variant:
	var rv: Variant = ctx["relay_var"]
	if (rv is int or rv is float) and bool(((ctx["battle"] as Object).get("field") as Object).call("is_weather", req_wid)):
		ctx["event_core"].chain_modify(ctx["battle"], 3277, 4096)
	return EventCoreRef.NO_CHANGE

static func _weather_spe_2x(ctx: Dictionary, req_wid: int, use_eff: bool) -> Variant:
	var battle: Object = ctx["battle"]
	if (int((ctx["target"] as Object).call("effective_weather")) == req_wid) if use_eff else bool((battle.get("field") as Object).call("is_weather", req_wid)):
		ctx["event_core"].chain_modify(battle, 2)
	return EventCoreRef.NO_CHANGE

static func _weather_heal_16(ctx: Dictionary, req_wid: int, check_eff: bool) -> Variant:
	if not (ctx["effect"] is Dictionary): return EventCoreRef.NO_CHANGE
	var eff_id: String = str((ctx["effect"] as Dictionary).get("id", ""))
	var tgt: Object = ctx["target"]
	if eff_id == "weather:%d" % req_wid and (not check_eff or eff_id == "weather:%d" % int(tgt.call("effective_weather"))):
		(ctx["battle"] as Object).call("heal", float(int(tgt.get("max_hp"))) / 16.0)
	return EventCoreRef.NO_CHANGE

static func _ab93_on_residual(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("status")) > 0 and int(pkmn.call("effective_weather")) == WEATHER_RAIN:
		pkmn.call("cure_status")
	return EventCoreRef.NO_CHANGE

static func _ab94_on_modify_spa(ctx: Dictionary) -> Variant:
	if int((ctx["target"] as Object).call("effective_weather")) == WEATHER_SUN:
		ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	return EventCoreRef.NO_CHANGE

static func _ab94_on_weather(ctx: Dictionary) -> Variant:
	if not (ctx["effect"] is Dictionary): return EventCoreRef.NO_CHANGE
	var eff_id: String = str((ctx["effect"] as Dictionary).get("id", ""))
	var tgt: Object = ctx["target"]
	if eff_id == "weather:%d" % WEATHER_SUN and eff_id == "weather:%d" % int(tgt.call("effective_weather")):
		(ctx["battle"] as Object).call("damage", float(int(tgt.get("max_hp"))) / 8.0, tgt, tgt)
	return EventCoreRef.NO_CHANGE

static func _ab159_on_bp(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	if bool((battle.get("field") as Object).call("is_weather", WEATHER_SAND)) and (_move_type(ctx) in AB159_TYPES):
		ctx["event_core"].chain_modify(battle, 5325, 4096)
	return EventCoreRef.NO_CHANGE

static func _ab179_on_mod_def(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	if bool((battle.get("field") as Object).call("is_terrain", 2)):
		ctx["event_core"].chain_modify(battle, 1.5)
	return EventCoreRef.NO_CHANGE


# --- Priority & suppression handlers ---

static func _mod_pri(ctx: Dictionary, aid: int) -> Variant:
	if not (ctx["effect"] is Dictionary): return EventCoreRef.NO_CHANGE
	if aid == 158 and _move_cat(ctx) == "status":
		(ctx["effect"] as Dictionary)["ability_158_boosted"] = true
		return int(ctx["relay_var"]) + 1
	if aid == 177 and _move_type(ctx) == "flying":
		var pkmn: Object = ctx["target"]
		if int(pkmn.get("hp")) == int(pkmn.get("max_hp")): return int(ctx["relay_var"]) + 1
	if aid == 205 and BattleActionsRef._has_flag(ctx["effect"] as Dictionary, "heal"):
		return int(ctx["relay_var"]) + 3
	return EventCoreRef.NO_CHANGE

static func _ab256_on_switch_in(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	(ctx["state"] as Dictionary)["ending"] = false
	var battle: Object = ctx["battle"]
	# data/abilities.ts:2898
	battle.call("emit_event", "ability", {"ability_id": 256}, pkmn)
	var ec: Object = ctx["event_core"]
	var eff256: Dictionary = ec.get_effect("ability:256")
	for t in (battle.call("get_all_active") as Array):
		if not (t is Object): continue
		var to: Object = t
		if to.get("illusion") is Object:
			ec.single_event(battle, "End", ec.get_effect("ability:149"), to.get("ability_state"), to, pkmn, eff256)
		if int(to.get("ability_id")) == 191:
			ec.single_event(battle, "End", ec.get_effect("ability:191"), to.get("ability_state"), to, pkmn, eff256)
	return EventCoreRef.NO_CHANGE

static func _ab256_on_end(ctx: Dictionary) -> Variant:
	var src: Object = ctx["target"]
	if bool(src.get("transformed")): return EventCoreRef.NO_CHANGE
	var battle: Object = ctx["battle"]
	for p in (battle.call("get_all_active") as Array):
		if p is Object and p != src and bool((p as Object).call("has_ability", 256)):
			return EventCoreRef.NO_CHANGE
	var st: Dictionary = ctx["state"]
	if bool(st.get("ending", false)): return EventCoreRef.NO_CHANGE
	st["ending"] = true
	# data/abilities.ts:2924
	battle.call("emit_event", "endability", {"ability_id": 256}, src)
	var sorted_active: Array = (battle.call("get_all_active") as Array).duplicate()
	var ec: Object = ctx["event_core"]
	ec.speed_sort(battle, sorted_active, func(a, b): return int(b.get("speed")) - int(a.get("speed")))
	for p in sorted_active:
		if not (p is Object) or p == src: continue
		var po: Object = p
		var paid: int = int(po.get("ability_id"))
		if paid <= 0 or AssetDBRef.ability_has_flag(paid, "cant_suppress"): continue
		ec.single_event(battle, "Start", ec.get_effect("ability:%d" % paid), po.get("ability_state"), po)
		if paid == 82: (po.get("ability_state") as Dictionary)["ability_82_reset"] = false
	return EventCoreRef.NO_CHANGE


# --- Form change handlers ---

static func _trigger_weather_change(ctx: Dictionary, aid: int) -> Variant:
	var ec: Object = ctx["event_core"]
	ec.single_event(ctx["battle"], "WeatherChange", ec.get_effect("ability:%d" % aid), ctx["state"], ctx["target"])
	return EventCoreRef.NO_CHANGE

static func _ab59_on_weather_change(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("base_species_dex")) != 351 or bool(pkmn.get("transformed")): return EventCoreRef.NO_CHANGE # data/abilities.ts:1466 baseSpecies.baseSpecies -> base_species_dex
	var ew: int = int(pkmn.call("effective_weather"))
	var tgt_pid: int = 10013 if ew == WEATHER_SUN else (10014 if ew == WEATHER_RAIN else (10015 if ew == WEATHER_HAIL else 351))
	if bool(pkmn.get("is_active")) and int(pkmn.get("pokemon_id")) != tgt_pid: # data/abilities.ts:1471,1475,1479,1482 species.id -> pokemon_id
		pkmn.call("forme_change", tgt_pid, ctx["event_core"].get_effect("ability:59"), false)
	return EventCoreRef.NO_CHANGE

static func _ab122_on_weather_change(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if not bool(pkmn.get("is_active")) or int(pkmn.get("base_species_dex")) != 421 or bool(pkmn.get("transformed")) or int(pkmn.get("hp")) <= 0: # data/abilities.ts:1378 baseSpecies.baseSpecies -> base_species_dex
		return EventCoreRef.NO_CHANGE
	var eff: Dictionary = ctx["event_core"].get_effect("ability:122")
	var in_alt: bool = str(pkmn.get("effective_form")) != "" # data/abilities.ts:1381,1385 species.id -> effective_form (alt shares pid 421)
	if int(pkmn.call("effective_weather")) == WEATHER_SUN:
		if not in_alt: pkmn.call("forme_change", "bf:421", eff, false)
	elif in_alt:
		pkmn.call("forme_change", 421, eff, false)
	return EventCoreRef.NO_CHANGE

static func _ab122_on_ally_mod(ctx: Dictionary) -> Variant:
	var h: Variant = ctx["effect_holder"]
	if h is Object and int((h as Object).get("base_species_dex")) == 421 and int((ctx["target"] as Object).call("effective_weather")) == WEATHER_SUN: # data/abilities.ts:1392,1399 baseSpecies.baseSpecies -> base_species_dex
		ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	return EventCoreRef.NO_CHANGE

static func _ab149_on_before_switch_in(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	pkmn.set("illusion", null)
	var s: Variant = pkmn.get("side")
	if not (s is Object): return EventCoreRef.NO_CHANGE
	var pokes: Array = (s as Object).get("pokemon")
	for i in range(pokes.size() - 1, int(pkmn.get("slot")), -1):
		var cand: Variant = pokes[i]
		if cand is Object and not bool((cand as Object).get("fainted")):
			pkmn.set("illusion", cand)
			break
	return EventCoreRef.NO_CHANGE

static func _ab149_on_dmg_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	if tgt.get("illusion") is Object:
		var ec: Object = ctx["event_core"]
		ec.single_event(ctx["battle"], "End", ec.get_effect("ability:149"), tgt.get("ability_state"), tgt, ctx["source"], ctx["effect"])
	return EventCoreRef.NO_CHANGE

static func _ab149_on_end(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if pkmn.get("illusion") is Object and not bool(pkmn.get("being_called_back")):
		pkmn.set("illusion", null)
		# data/abilities.ts:2063
		(ctx["battle"] as Object).call("emit_event", "end", {"cond": "ability:149"}, pkmn)
	return EventCoreRef.NO_CHANGE

static func _ab149_on_faint(ctx: Dictionary) -> Variant:
	(ctx["target"] as Object).set("illusion", null)
	return EventCoreRef.NO_CHANGE

static func _ab161_on_residual(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("base_species_dex")) != 555 or bool(pkmn.get("transformed")): return EventCoreRef.NO_CHANGE # data/abilities.ts:5580 baseSpecies.baseSpecies -> base_species_dex
	var in_alt: bool = int(pkmn.get("pokemon_id")) in AB161_ALT_PIDS # data/abilities.ts:5583,5585 species.forme -> pokemon_id
	var hp2: int = int(pkmn.get("hp")) * 2
	var mhp: int = int(pkmn.get("max_hp"))
	if hp2 <= mhp and not in_alt:
		pkmn.call("add_volatile", "ability_161")
	elif hp2 > mhp and in_alt:
		pkmn.call("add_volatile", "ability_161")
		pkmn.call("remove_volatile", "ability_161")
	return EventCoreRef.NO_CHANGE

static func _ab161_on_end(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var vols: Dictionary = pkmn.get("volatiles")
	if not vols.has("ability_161") or int(pkmn.get("hp")) <= 0: return EventCoreRef.NO_CHANGE
	pkmn.set("transformed", false)
	pkmn.call("erase_volatile_logged", "ability_161", true)
	if int(pkmn.get("species_dex")) == 555 and int(pkmn.get("pokemon_id")) in AB161_ALT_PIDS: # data/abilities.ts:5594 species.baseSpecies + battleOnly -> species_dex + pokemon_id
		pkmn.call("forme_change", int(pkmn.get("base_pokemon_id")), ctx["event_core"].get_effect("ability:161"), false)
	return EventCoreRef.NO_CHANGE

static func _ab161_vol_on_start(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var tgt_pid: int = 10178 if int(pkmn.get("base_pokemon_id")) == 10177 else 10017 # data/abilities.ts:5600 species.name (non-transformed #555)
	if int(pkmn.get("pokemon_id")) != tgt_pid: pkmn.call("forme_change", tgt_pid) # data/abilities.ts:5601,5603 species.id -> pokemon_id
	return EventCoreRef.NO_CHANGE

static func _ab161_vol_on_end(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("pokemon_id")) in AB161_ALT_PIDS: pkmn.call("forme_change", int(pkmn.get("base_pokemon_id"))) # data/abilities.ts:5607 species.forme -> pokemon_id
	return EventCoreRef.NO_CHANGE

static func _ab176_on_mod_move(ctx: Dictionary) -> Variant:
	var atk: Object = ctx["target"]
	if int(atk.get("species_dex")) != 681 or bool(atk.get("transformed")) or not (ctx["relay_var"] is Dictionary): # data/abilities.ts:4518 species.baseSpecies -> species_dex
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["relay_var"]
	var mid: int = int(mv.get("id", 0))
	if str(mv.get("damage_class", "")).to_lower() == "status" and mid != 588: return EventCoreRef.NO_CHANGE
	var tgt_pid: int = 681 if mid == 588 else 10026
	if int(atk.get("pokemon_id")) != tgt_pid: atk.call("forme_change", tgt_pid) # data/abilities.ts:4521 species.name -> pokemon_id
	return EventCoreRef.NO_CHANGE

static func _ab197_sync(ctx: Dictionary, req_hp: bool) -> Variant:
	var pkmn: Object = ctx["target"]
	var hp: int = int(pkmn.get("hp"))
	if int(pkmn.get("base_species_dex")) != 774 or bool(pkmn.get("transformed")) or (req_hp and hp <= 0): # data/abilities.ts:4232,4245 baseSpecies.baseSpecies -> base_species_dex
		return EventCoreRef.NO_CHANGE
	var pid: int = int(pkmn.get("pokemon_id")) # data/abilities.ts:4234,4238,4247,4251 species.forme -> pokemon_id
	if hp * 2 > int(pkmn.get("max_hp")):
		if pid != 774: pkmn.call("forme_change", 774)
	elif pid == 774:
		pkmn.call("forme_change", 10136)
	return EventCoreRef.NO_CHANGE

static func _ab208_sync(ctx: Dictionary, req_hp: bool) -> Variant:
	var pkmn: Object = ctx["target"]
	var hp: int = int(pkmn.get("hp"))
	if int(pkmn.get("base_species_dex")) != 746 or int(pkmn.get("level")) < 20 or bool(pkmn.get("transformed")) or (req_hp and hp <= 0): # data/abilities.ts:4037,4051 baseSpecies.baseSpecies -> base_species_dex
		return EventCoreRef.NO_CHANGE
	var pid: int = int(pkmn.get("pokemon_id")) # data/abilities.ts:4039,4043,4055,4059 species.id -> pokemon_id
	if hp * 4 > int(pkmn.get("max_hp")):
		if pid == 746: pkmn.call("forme_change", 10127)
	elif pid == 10127:
		pkmn.call("forme_change", 746)
	return EventCoreRef.NO_CHANGE

static func _ab209_248_on_damage(ctx: Dictionary, req_pid: int, phys_only: bool) -> Variant:
	if ctx["effect"] is Dictionary and EventCoreRef.effect_type_of(ctx["effect"] as Dictionary) == "Move" \
		and (not phys_only or _move_cat(ctx) == "physical") and int((ctx["target"] as Object).get("pokemon_id")) == req_pid: # data/abilities.ts:963,1970 target.species.id -> pokemon_id
		(ctx["state"] as Dictionary)["broken"] = true
		# data/abilities.ts:965,1972
		(ctx["battle"] as Object).call("emit_event", "activate", {"cond": "ability:%d" % (248 if phys_only else 209)}, ctx["target"])
		return 0
	return EventCoreRef.NO_CHANGE

static func _ab209_248_block(ctx: Dictionary, req_pid: int, phys_only: bool, skip_status: bool, ret_val: Variant) -> Variant:
	var tgt: Variant = ctx["target"]
	if not (tgt is Object) or not (ctx["effect"] is Dictionary): return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["effect"]
	var cat: String = _move_cat(ctx)
	if (phys_only and cat != "physical") or (skip_status and cat == "status") or int((tgt as Object).get("pokemon_id")) != req_pid: # data/abilities.ts:971,982,1978,1985 target.species.id -> pokemon_id
		return EventCoreRef.NO_CHANGE
	var hit_sub: bool = ((tgt as Object).get("volatiles") as Dictionary).has("cond_164") \
		and not BattleActionsRef._has_flag(mv, "bypasssub") \
		and not (bool(mv.get("infiltrates", false)) and int((ctx["battle"] as Object).get("gen")) >= 6)
	return ret_val if (not hit_sub and bool((tgt as Object).call("run_immunity", mv))) else EventCoreRef.NO_CHANGE

static func _ab209_on_update(ctx: Dictionary) -> Variant:
	# Gen 8 override (gen8 :276): permanent change + regression + 1/8 max HP damage
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("pokemon_id")) == 778 and bool((ctx["state"] as Dictionary).get("broken", false)): # data/mods/gen8/abilities.ts:279 pokemon.species.id -> pokemon_id
		pkmn.call("forme_change", 10143, ctx["event_core"].get_effect("ability:209"), true)
		pkmn.set("forme_regression", true)
		(ctx["battle"] as Object).call("damage", float(int(pkmn.get("max_hp"))) / 8.0, pkmn, pkmn, {"id": "species:10143", "effect_type": "Species"})
	return EventCoreRef.NO_CHANGE

static func _ab210_on_src_after_faint(ctx: Dictionary) -> Variant:
	# Gen 8 override (gen8 :104): plain #658 has no bond form in pack, so this no-ops on plain #658.
	var st: Dictionary = ctx["state"]
	var src: Variant = ctx["source"]
	if bool(st.get("bond_done", false)) or not (src is Object) or not (ctx["effect"] is Dictionary) \
		or EventCoreRef.effect_type_of(ctx["effect"] as Dictionary) != "Move":
		return EventCoreRef.NO_CHANGE
	var so: Object = src
	var s_side: Variant = so.get("side")
	if (int(so.get("pokemon_id")) == 10116 or str(so.get("effective_form")) == "bond") \
		and int(so.get("hp")) > 0 and not bool(so.get("transformed")) and s_side is Object and int((s_side as Object).call("foe_pokemon_left")) > 0: # data/mods/gen8/abilities.ts:111 source.species.id -> pokemon_id
		so.call("forme_change", 10117, ctx["event_core"].get_effect("ability:210"), true)
		so.set("forme_regression", true)
		st["bond_done"] = true
	return EventCoreRef.NO_CHANGE

static func _ab210_on_mod_move(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Dictionary and int((ctx["relay_var"] as Dictionary).get("id", 0)) == 594:
		var atk: Object = ctx["target"]
		if int(atk.get("pokemon_id")) == 10117 and not bool(atk.get("transformed")): # data/abilities.ts:364 attacker.species.name -> pokemon_id
			(ctx["relay_var"] as Dictionary)["multihit"] = 3
	return EventCoreRef.NO_CHANGE

static func _ab211_on_residual(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var hp: int = int(pkmn.get("hp"))
	if int(pkmn.get("base_species_dex")) != 718 or bool(pkmn.get("transformed")) or hp <= 0 \
		or int(pkmn.get("pokemon_id")) == 10120 or hp * 2 > int(pkmn.get("max_hp")): # data/abilities.ts:3378-3379 baseSpecies.baseSpecies -> base_species_dex; species.id -> pokemon_id
		return EventCoreRef.NO_CHANGE
	pkmn.call("forme_change", 10120, ctx["event_core"].get_effect("ability:211"), true)
	pkmn.set("forme_regression", true)
	return EventCoreRef.NO_CHANGE

static func _ab241_on_dmg_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if not (src is Object) or int((src as Object).get("hp")) <= 0 or not bool((src as Object).get("is_active")) or bool(tgt.call("is_semi_invulnerable")):
		return EventCoreRef.NO_CHANGE
	var tpid: int = int(tgt.get("pokemon_id")) # data/abilities.ts:1738,1740 target.species.id -> pokemon_id
	if tpid == 10182 or tpid == 10183:
		var battle: Object = ctx["battle"]
		battle.call("damage", float(int((src as Object).get("max_hp"))) / 4.0, src, tgt)
		if tpid == 10182: battle.call("boost", {"def": -1}, src, tgt, null, true)
		else: (src as Object).call("try_set_status", StatsRef.STATUS_PAR, tgt, ctx["effect"])
		tgt.call("forme_change", 845, ctx["effect"])
	return EventCoreRef.NO_CHANGE

static func _ab241_on_src_try_primary_hit(ctx: Dictionary) -> Variant:
	var src: Variant = ctx["source"]
	if src is Object and ctx["effect"] is Dictionary and int((ctx["effect"] as Dictionary).get("id", 0)) == 57:
		var so: Object = src
		if bool(so.call("has_ability", 241)) and int(so.get("pokemon_id")) == 845: # data/abilities.ts:1750 source.species.name -> pokemon_id
			so.call("forme_change", 10183 if int(so.get("hp")) * 2 <= int(so.get("max_hp")) else 10182, ctx["effect"])
	return EventCoreRef.NO_CHANGE

static func _ab248_on_update(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("pokemon_id")) == 875 and bool((ctx["state"] as Dictionary).get("broken", false)): # data/abilities.ts:1994 pokemon.species.id -> pokemon_id
		pkmn.call("forme_change", 10185, ctx["event_core"].get_effect("ability:248"), true)
	return EventCoreRef.NO_CHANGE

static func _ab248_restore(ctx: Dictionary, check_weather_src: bool) -> Variant:
	var pkmn: Object = ctx["target"]
	if check_weather_src:
		if ctx["effect"] is Dictionary:
			var eff: Dictionary = ctx["effect"]
			var eid_num: int = EventCoreRef._effect_num(eff)
			if bool(eff.get("suppress_weather", false)) or (eid_num > 0 and bool(AssetDBRef.ability_meta(eid_num).get("suppresses_weather", false))):
				return EventCoreRef.NO_CHANGE
		if int(pkmn.get("hp")) <= 0: return EventCoreRef.NO_CHANGE
	if bool(((ctx["battle"] as Object).get("field") as Object).call("is_weather", WEATHER_HAIL)) and int(pkmn.get("pokemon_id")) == 10185: # data/abilities.ts:1962,2002 pokemon.species.id -> pokemon_id
		(ctx["state"] as Dictionary)["broken"] = false
		pkmn.call("forme_change", 875, ctx["event_core"].get_effect("ability:248"), true)
	return EventCoreRef.NO_CHANGE

static func _ab258_on_residual(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("species_dex")) == 877: # data/abilities.ts:1889 species.baseSpecies -> species_dex
		pkmn.call("forme_change", 10187 if int(pkmn.get("pokemon_id")) == 877 else 877) # data/abilities.ts:1890 species.name -> pokemon_id
	return EventCoreRef.NO_CHANGE


# --- Trapping handlers ---

static func _foe_trap(ctx: Dictionary, aid: int, is_maybe: bool) -> Variant:
	var pkmn: Object = ctx["target"]
	var trap: bool = (not bool(pkmn.call("has_ability", 23))) if aid == 23 else (bool(pkmn.call("has_type", "steel")) if aid == 42 else false)
	if aid == 71:
		var g: Variant = pkmn.call("is_grounded")
		trap = (g is bool and bool(g))
	if trap:
		if is_maybe: pkmn.set("maybe_trapped", true)
		else: pkmn.call("try_trap", true)
	return EventCoreRef.NO_CHANGE
