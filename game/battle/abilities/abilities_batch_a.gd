# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch A abilities (Item 111 / Slice 7; Item 134 activated #57/#58/#217/#239/#242/#249)
# translated from pokemon-showdown@0.11.11 data/abilities.ts and
# data/mods/gen8/abilities.ts (Gen 8 overrides win on #85, #168, #236, #262,
# #25 flags, and #35 handler removal).
#   Attacker (33): 37, 55, 57, 58, 65, 66, 67, 68, 74, 79, 89, 101, 120, 125,
#     129, 137, 138, 148, 173, 178, 181, 186, 187, 188, 198, 200, 217, 244,
#     249, 252, 255, 262, 263
#   Post-formula/crit/hits (9): 4, 75, 91, 92, 97, 105, 110, 185, 196
#   Type & flags (16): 1, 32, 51, 96, 113, 151, 168, 174, 182, 184, 203, 204,
#     236, 239, 242, 260
#   Accuracy/evasion/boosts (6): 14, 77, 99, 109, 147, 162
#   Weight (2): 134, 135
#   Defender (12): 47, 63, 85, 111, 116, 136, 169, 199, 218, 231, 232, 246
#   Immunities & absorbing (20): 5, 6, 10, 11, 18, 25, 26 (in is_grounded),
#     31, 43, 69, 78, 87, 98, 114, 142, 156, 157, 171, 214, 219
#   Singles no-ops (8): 35, 50, 118, 131, 132, 140, 222, 237
#     (#131/#132 carry no-op stubs for speed_sort ties).
# Doubles-only redirect (#31/#114), Z/Max, Dynamax, and Tera branches omitted.

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")

const ATE_NO_MODIFY_IDS: Array[int] = [311, 363, 449, 546, 686, 718, 805]
const NORM_NO_MODIFY_IDS: Array[int] = [165, 237, 311, 363, 449, 546, 686, 718, 805]
const CALLS_MOVE_IDS: Array[int] = [118, 119, 214, 267, 274, 382, 383]
const DAMP_MOVE_IDS: Array[int] = [120, 153, 720, 802]
const DAZZLE_ALL_EXCEP_IDS: Array[int] = [195, 563, 579]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/abilities/abilities_batch_a.gd") as GDScript

	# --- Attacker power & stats (29) ---
	for aid in [37, 74]: # :1876, :3598
		_reg_ab(event_core, aid, {"onModifyAtk": Callable(scr, "_chain_const").bind(2.0, 1.0)}, {"onModifyAtk": 5})
	_reg_ab(event_core, 55, { # :1898
		"onModifyAtk": Callable(scr, "_ab55_on_modify_atk"),
		"onSourceModifyAccuracy": Callable(scr, "_ab55_on_src_acc"),
	}, {"onModifyAtk": 5, "onSourceModifyAccuracy": -1})
	for spec in [
		[65, "grass", true], [66, "fire", true], [67, "water", true], [68, "bug", true], # :3114,:450,:5038,:4758
		[200, "steel", false], [262, "electric", false], [263, "dragon", false], # :4561, gen8:1115 (1.5x), :1048
	]:
		var cb := Callable(scr, "_chain_by_types").bind([str(spec[1])], bool(spec[2]), 1.5)
		_reg_ab(event_core, int(spec[0]), {"onModifyAtk": cb, "onModifySpA": cb}, {"onModifyAtk": 5, "onModifySpA": 5})
	_reg_ab(event_core, 79, {"onBasePower": Callable(scr, "_ab79_on_bp")}, {"onBasePower": 24}) # :3871
	for spec in [
		[89, "punch", 23, 4915.0, 4096.0], [173, "bite", 19, 1.5, 1.0], # :2226, :4653
		[178, "pulse", 19, 1.5, 1.0], [181, "contact", 21, 5325.0, 4096.0], # :2536, :5058
	]:
		_reg_ab(event_core, int(spec[0]), {"onBasePower": Callable(scr, "_chain_by_flag").bind(str(spec[1]), float(spec[3]), float(spec[4]))}, {"onBasePower": int(spec[2])})
	_reg_ab(event_core, 101, {"onBasePower": Callable(scr, "_ab101_on_bp")}, {"onBasePower": 30}) # :4908
	_reg_ab(event_core, 120, {"onBasePower": Callable(scr, "_ab120_on_bp")}, {"onBasePower": 23}) # :3789
	_reg_ab(event_core, 125, {"onModifyMove": Callable(scr, "_ab125_on_modify_move"), "onBasePower": Callable(scr, "_ab125_on_bp")}, {"onBasePower": 21}) # :4192
	var ab129_cb := Callable(scr, "_ab129_on_mod_off")
	_reg_ab(event_core, 129, {"onModifyAtk": ab129_cb, "onModifySpA": ab129_cb}, {"onModifyAtk": 5, "onModifySpA": 5}) # :873
	_reg_ab(event_core, 137, {"onBasePower": Callable(scr, "_bp_by_status_cat").bind([StatsRef.STATUS_PSN, StatsRef.STATUS_TOX], "physical")}, {"onBasePower": 19}) # :5070
	_reg_ab(event_core, 138, {"onBasePower": Callable(scr, "_bp_by_status_cat").bind([StatsRef.STATUS_BRN], "special")}, {"onBasePower": 19}) # :1319
	_reg_ab(event_core, 148, {"onBasePower": Callable(scr, "_ab148_on_bp")}, {"onBasePower": 21}) # :110
	for spec in [[186, "dark"], [187, "fairy"]]: # :826, :1256
		_reg_ab(event_core, int(spec[0]), {"onAnyBasePower": Callable(scr, "_aura_on_any_bp").bind(int(spec[0]), str(spec[1]))}, {"onAnyBasePower": 20})
	_reg_ab(event_core, 188, {"onAnyTryPrimaryHit": Callable(scr, "_ab188_on_any_try_primary_hit")}) # :297
	var ab198_cb := Callable(scr, "_ab198_on_mod_off")
	_reg_ab(event_core, 198, {"onModifyAtk": ab198_cb, "onModifySpA": ab198_cb}, {"onModifyAtk": 5, "onModifySpA": 5}) # :4468
	_reg_ab(event_core, 217, {"onAllyBasePower": Callable(scr, "_ab217_on_ally_bp")}, {"onAllyBasePower": 22}) # data/abilities.ts:332-344 (F138)
	_reg_ab(event_core, 244, { # :3579
		"onBasePower": Callable(scr, "_chain_by_flag").bind("sound", 5325.0, 4096.0),
		"onSourceModifyDamage": Callable(scr, "_chain_by_flag").bind("sound", 0.5, 1.0),
	}, {"onBasePower": 7})
	_reg_ab(event_core, 249, {"onAllyBasePower": Callable(scr, "_ab249_on_ally_bp")}, {"onAllyBasePower": 22}) # data/abilities.ts:3402-3414 (F138)
	_reg_ab(event_core, 252, {"onAllyBasePower": Callable(scr, "_chain_by_types").bind(["steel"], false, 1.5)}, {"onAllyBasePower": 22}) # :4581-4593
	_reg_ab(event_core, 255, { # :1644
		"onStart": Callable(scr, "_ab255_clear_lock"), "onBeforeMove": Callable(scr, "_ab255_on_before_move"),
		"onModifyMove": Callable(scr, "_ab255_on_modify_move"), "onModifyAtk": Callable(scr, "_chain_const").bind(1.5, 1.0),
		"onDisableMove": Callable(scr, "_ab255_on_disable_move"), "onEnd": Callable(scr, "_ab255_clear_lock"),
	}, {"onModifyAtk": 1})

	# --- Post-formula, crits & hit counts (9) ---
	for aid in [4, 75]: # :345, :4212 (plain-value onCriticalHit: false as Callable)
		_reg_ab(event_core, aid, {"onCriticalHit": Callable(scr, "_ret_false")})
	_reg_ab(event_core, 91, {"onModifySTAB": Callable(scr, "_ab91_on_modify_stab")}) # :43
	_reg_ab(event_core, 92, {"onModifyMove": Callable(scr, "_ab92_on_modify_move")}) # :4287
	_reg_ab(event_core, 97, {"onModifyDamage": Callable(scr, "_ab97_on_modify_dmg")}) # :4348
	_reg_ab(event_core, 105, {"onModifyCritRatio": Callable(scr, "_ab105_on_modify_crit")}) # :4695
	_reg_ab(event_core, 110, {"onModifyDamage": Callable(scr, "_ab110_on_modify_dmg")}) # :5026
	_reg_ab(event_core, 185, {"onPrepareHit": Callable(scr, "_ab185_on_prepare_hit"), "onSourceModifySecondaries": Callable(scr, "_ab185_on_src_mod_secs")}) # :3160
	_reg_ab(event_core, 196, {"onModifyCritRatio": Callable(scr, "_ab196_on_modify_crit")}) # :2562

	# --- Move type & flags (14) ---
	_reg_ab(event_core, 1, {"onModifyMove": Callable(scr, "_ab1_on_modify_move")}, {"onModifyMove": -1}) # :4594
	_reg_ab(event_core, 32, {"onModifyMove": Callable(scr, "_ab32_on_modify_move")}, {"onModifyMove": -2}) # :4118
	_reg_ab(event_core, 51, {"onTryBoost": Callable(scr, "_ab51_on_try_boost"), "onModifyMove": Callable(scr, "_set_move_bool").bind("ignore_evasion")}) # :2250
	_reg_ab(event_core, 96, {"onModifyType": Callable(scr, "_type_convert").bind(96, "normal", false), "onBasePower": Callable(scr, "_type_convert_bp").bind(96)}, {"onModifyType": 1, "onBasePower": 23}) # :2976
	for spec in [[174, "ice"], [182, "fairy"], [184, "flying"]]: # :3802, :3286, :57
		var aid: int = int(spec[0])
		_reg_ab(event_core, aid, {"onModifyType": Callable(scr, "_type_convert").bind(aid, str(spec[1]), true), "onBasePower": Callable(scr, "_type_convert_bp").bind(aid)}, {"onModifyType": -1, "onBasePower": 23})
	_reg_ab(event_core, 113, {"onModifyMove": Callable(scr, "_ab113_on_modify_move"), "onTryBoost": Callable(scr, "_ab113_on_try_boost")}, {"onModifyMove": -5}) # :4069
	_reg_ab(event_core, 151, {"onModifyMove": Callable(scr, "_set_move_bool").bind("infiltrates")}) # :2121
	for aid in [168, 236]: # gen8 :776, gen8 :556 (every move)
		_reg_ab(event_core, aid, {"onPrepareHit": Callable(scr, "_ab168_236_on_prepare_hit")})
	_reg_ab(event_core, 203, {"onModifyMove": Callable(scr, "_ab203_on_modify_move")}) # :2418
	_reg_ab(event_core, 204, {"onModifyType": Callable(scr, "_ab204_on_modify_type")}, {"onModifyType": -1}) # :2406
	for aid in [239, 242]: # data/abilities.ts:3476-3486, :4495-4505 (F141)
		_reg_ab(event_core, aid, {"onModifyMove": Callable(scr, "_ab239_242_on_mod_move")}, {"onModifyMove": 1})
	_reg_ab(event_core, 260, {"onModifyMove": Callable(scr, "_ab260_on_modify_move")}) # :5268

	# --- Accuracy, evasion & boosts (6) ---
	_reg_ab(event_core, 14, {"onSourceModifyAccuracy": Callable(scr, "_ab14_on_src_mod_acc")}, {"onSourceModifyAccuracy": -1}) # :656
	_reg_ab(event_core, 77, {"onModifyAccuracy": Callable(scr, "_ab77_on_mod_acc")}, {"onModifyAccuracy": -1}) # :4882
	_reg_ab(event_core, 99, {"onAnyInvulnerability": Callable(scr, "_ab99_on_any_invuln"), "onAnyAccuracy": Callable(scr, "_ab99_on_any_acc")}, {"onAnyInvulnerability": 1}) # :2960
	_reg_ab(event_core, 109, {"onAnyModifyBoost": Callable(scr, "_ab109_on_any_mod_boost")}) # :5206
	_reg_ab(event_core, 147, {"onModifyAccuracy": Callable(scr, "_ab147_on_mod_acc")}, {"onModifyAccuracy": 10}) # :5564
	_reg_ab(event_core, 162, {"onAnyModifyAccuracy": Callable(scr, "_ab162_on_any_mod_acc")}, {"onAnyModifyAccuracy": -1}) # :5295

	# --- Weight (2) ---
	_reg_ab(event_core, 134, {"onModifyWeight": Callable(scr, "_mod_weight").bind(2, 1)}, {"onModifyWeight": 1}) # :1848
	_reg_ab(event_core, 135, {"onModifyWeight": Callable(scr, "_mod_weight").bind(1, 2)}) # :2324

	# --- Defender side (12) ---
	var ab47_cb := Callable(scr, "_chain_by_types").bind(["ice", "fire"], false, 0.5)
	_reg_ab(event_core, 47, {"onSourceModifyAtk": ab47_cb, "onSourceModifySpA": ab47_cb}, {"onSourceModifyAtk": 6, "onSourceModifySpA": 5}) # :5006
	_reg_ab(event_core, 63, {"onModifyDef": Callable(scr, "_ab63_on_mod_def")}, {"onModifyDef": 6}) # :2524
	_reg_ab(event_core, 85, { # gen8 :429 (onSourceBasePower instead of Atk/SpA; inherits onDamage :1838)
		"onSourceBasePower": Callable(scr, "_chain_by_types").bind(["fire"], false, 0.5),
		"onDamage": Callable(scr, "_ab85_on_damage"),
	}, {"onSourceBasePower": 18})
	for aid in [111, 116, 232]: # :1273, :4404, :3464
		_reg_ab(event_core, aid, {"onSourceModifyDamage": Callable(scr, "_src_dmg_super_effective")})
	for aid in [136, 231]: # :2750, :4134
		_reg_ab(event_core, aid, {"onSourceModifyDamage": Callable(scr, "_src_dmg_full_hp")})
	_reg_ab(event_core, 169, {"onModifyDef": Callable(scr, "_chain_const").bind(2.0, 1.0)}, {"onModifyDef": 6}) # :1568
	var ab199_def := Callable(scr, "_chain_by_types").bind(["fire"], false, 0.5)
	var ab199_atk := Callable(scr, "_chain_by_types").bind(["water"], false, 2.0)
	_reg_ab(event_core, 199, { # :5369
		"onSourceModifyAtk": ab199_def, "onSourceModifySpA": ab199_def,
		"onModifyAtk": ab199_atk, "onModifySpA": ab199_atk,
		"onUpdate": Callable(scr, "_ab199_on_update"), "onSetStatus": Callable(scr, "_ab199_on_set_status"),
	}, {"onSourceModifyAtk": 5, "onSourceModifySpA": 5})
	_reg_ab(event_core, 218, {"onSourceModifyDamage": Callable(scr, "_ab218_on_src_mod_dmg")}) # :1448
	_reg_ab(event_core, 246, {"onSourceModifyDamage": Callable(scr, "_ab246_on_src_mod_dmg")}) # :2016

	# --- Immunities & absorbing (20; #26 lives in battler_state.gd:913 is_grounded) ---
	_reg_ab(event_core, 5, {"onTryHit": Callable(scr, "_ab5_on_try_hit"), "onDamage": Callable(scr, "_ab5_on_damage")}, {"onDamage": -30}) # :4665
	_reg_ab(event_core, 6, {"onAnyTryMove": Callable(scr, "_ab6_on_any_try_move"), "onAnyDamage": Callable(scr, "_ab6_on_any_damage")}) # :801
	for spec in [[10, "electric"], [11, "water"]]: # :5332, :5355
		_reg_ab(event_core, int(spec[0]), {"onTryHit": Callable(scr, "_try_hit_absorb_heal").bind(str(spec[1]))})
	_reg_ab(event_core, 18, {"onTryHit": Callable(scr, "_ab18_on_try_hit"), "onEnd": Callable(scr, "_ab18_on_end")}) # :1331
	var ab18_boost := Callable(scr, "_ab18_vol_on_mod_off")
	event_core.register_effect("ability_18", {
		"id": "ability_18", "effect_type": "Condition", "no_copy": true,
		"priorities": {"onModifyAtk": 5, "onModifySpA": 5},
		"callbacks": {"onModifyAtk": ab18_boost, "onModifySpA": ab18_boost},
	})
	_reg_ab(event_core, 25, {"onTryHit": Callable(scr, "_ab25_on_try_hit")}) # :5545, gen8 flags :1203
	# #26 (:2301) has no handlers; airborneness is checked in BattlerState.is_grounded().
	for spec in [[31, "electric", "spa"], [78, "electric", "spe"], [114, "water", "spa"]]: # :2333, :2725, :4628
		_reg_ab(event_core, int(spec[0]), {"onTryHit": Callable(scr, "_try_hit_absorb_boost").bind(str(spec[1]), str(spec[2]))})
	_reg_ab(event_core, 43, {"onTryHit": Callable(scr, "_ab43_on_try_hit"), "onAllyTryHitSide": Callable(scr, "_ab43_on_ally_try_hit_side")}) # :4426
	_reg_ab(event_core, 69, {"onDamage": Callable(scr, "_ab69_on_damage")}) # :3896
	_reg_ab(event_core, 87, { # :1088
		"onTryHit": Callable(scr, "_try_hit_absorb_heal").bind("water"),
		"onSourceBasePower": Callable(scr, "_chain_by_types").bind(["fire"], false, 1.25),
		"onWeather": Callable(scr, "_ab87_on_weather"),
	}, {"onSourceBasePower": 17})
	_reg_ab(event_core, 98, {"onDamage": Callable(scr, "_ab98_on_damage")}) # :2455
	_reg_ab(event_core, 142, {"onImmunity": Callable(scr, "_ab142_on_immunity"), "onTryHit": Callable(scr, "_ab142_on_try_hit")}, {"onTryHit": 1}) # :3098
	_reg_ab(event_core, 156, {"onTryHit": Callable(scr, "_ab156_on_try_hit"), "onAllyTryHitSide": Callable(scr, "_ab156_on_ally_try_hit_side")}, {"onTryHit": 1}) # :2427
	_reg_ab(event_core, 157, {"onTryHit": Callable(scr, "_try_hit_absorb_boost").bind("grass", "atk"), "onAllyTryHitSide": Callable(scr, "_ab157_on_ally_try_hit_side")}, {"onTryHit": 1}) # :4013
	_reg_ab(event_core, 171, {"onTryHit": Callable(scr, "_ab171_on_try_hit")}) # :470
	for aid in [214, 219]: # :3706, :854
		_reg_ab(event_core, aid, {"onFoeTryMove": Callable(scr, "_ab214_219_on_foe_try_move")})

	# #57 (data/abilities.ts:3307-3320) & #58 (data/abilities.ts:2633-2646): literal pokemon.allies() check
	# (in Gen 8 singles benched users are suppressed by ignoring_ability() per sim/pokemon.ts:865).
	var ab57_58_cb := Callable(scr, "_ab57_58_on_mod_spa")
	for aid in [57, 58]:
		_reg_ab(event_core, aid, {"onModifySpA": ab57_58_cb}, {"onModifySpA": 5})
	# Singles no-ops with cross-side speed_sort tie participation (#131/#132)
	var noop_cb := Callable(scr, "_noop")
	event_core.register_effect("ability:131", { # :1807
		"id": "ability:131", "effect_type": "Ability", "residual_order": 5, "residual_sub_order": 3,
		"callbacks": {"onResidual": noop_cb},
	})
	_reg_ab(event_core, 132, {"onAnyModifyDamage": noop_cb}) # :1523


# --- Registration & shared helpers ---

static func _reg_ab(ec: Object, aid: int, cbs: Dictionary, priorities: Dictionary = {}) -> void:
	var d: Dictionary = {"id": "ability:%d" % aid, "effect_type": "Ability", "callbacks": cbs}
	if not priorities.is_empty():
		d["priorities"] = priorities
	ec.register_effect("ability:%d" % aid, d)

static func _del_flag(move: Dictionary, flag_name: String) -> void:
	var fv: Variant = move.get("flags", null)
	if fv is Array: (fv as Array).erase(flag_name)
	elif fv is Dictionary: (fv as Dictionary).erase(flag_name)

static func _move_type(ctx: Dictionary) -> String:
	return str((ctx["effect"] as Dictionary).get("type", "")).to_lower() if ctx.get("effect", null) is Dictionary else ""

static func _move_cat(ctx: Dictionary) -> String:
	return str((ctx["effect"] as Dictionary).get("damage_class", "")).to_lower() if ctx.get("effect", null) is Dictionary else ""

static func _is_truthy_heal(res: Variant) -> bool:
	return (res is int and int(res) > 0) or (res is float and float(res) > 0.0) or (res is bool and bool(res))

static func _ret_false(_ctx: Dictionary) -> Variant:
	return false

static func _noop(_ctx: Dictionary) -> Variant:
	return EventCoreRef.NO_CHANGE

static func _chain_const(ctx: Dictionary, num: float, den: float) -> Variant:
	ctx["event_core"].chain_modify(ctx["battle"], num, den)
	return EventCoreRef.NO_CHANGE

static func _chain_by_types(ctx: Dictionary, types: Array, pinch_third: bool, mult: float) -> Variant:
	if _move_type(ctx) not in types:
		return EventCoreRef.NO_CHANGE
	if pinch_third and int((ctx["target"] as Object).get("hp")) * 3 > int((ctx["target"] as Object).get("max_hp")):
		return EventCoreRef.NO_CHANGE
	ctx["event_core"].chain_modify(ctx["battle"], mult)
	return EventCoreRef.NO_CHANGE

static func _chain_by_flag(ctx: Dictionary, flag_name: String, num: float, den: float) -> Variant:
	if ctx["effect"] is Dictionary and BattleActionsRef._has_flag(ctx["effect"] as Dictionary, flag_name):
		ctx["event_core"].chain_modify(ctx["battle"], num, den)
	return EventCoreRef.NO_CHANGE

static func _set_move_bool(ctx: Dictionary, key: String) -> Variant:
	if ctx["relay_var"] is Dictionary:
		(ctx["relay_var"] as Dictionary)[key] = true
	return EventCoreRef.NO_CHANGE

# --- Attacker power & stats handlers ---

static func _ab55_on_modify_atk(ctx: Dictionary) -> Variant:
	return EventCoreRef.modify(int(ctx["relay_var"]), 1.5) # direct modify, not chained (:1899-1903)

static func _ab55_on_src_acc(ctx: Dictionary) -> Variant:
	if _move_cat(ctx) == "physical" and (ctx["relay_var"] is int or ctx["relay_var"] is float):
		ctx["event_core"].chain_modify(ctx["battle"], 3277, 4096)
	return EventCoreRef.NO_CHANGE

static func _ab57_58_on_mod_spa(ctx: Dictionary) -> Variant:
	# #57 (data/abilities.ts:3309-3315) & #58 (data/abilities.ts:2635-2641)
	var pkmn: Variant = ctx["target"]
	if pkmn is Object:
		var p_side: Variant = (pkmn as Object).get("side")
		if p_side is Object:
			for ally in (p_side as Object).get("active"):
				if ally is Object and ally != pkmn and int((ally as Object).get("hp")) > 0 \
					and (bool((ally as Object).call("has_ability", 57)) or bool((ally as Object).call("has_ability", 58))):
					ctx["event_core"].chain_modify(ctx["battle"], 1.5)
					break
	return EventCoreRef.NO_CHANGE

static func _ab217_on_ally_bp(ctx: Dictionary) -> Variant:
	# data/abilities.ts:334-339 (F138)
	if ctx["target"] != ctx["effect_holder"] and _move_cat(ctx) == "special":
		ctx["event_core"].chain_modify(ctx["battle"], 5325, 4096)
	return EventCoreRef.NO_CHANGE

static func _ab249_on_ally_bp(ctx: Dictionary) -> Variant:
	# data/abilities.ts:3404-3409 (F138)
	if ctx["target"] != ctx["effect_holder"]:
		ctx["event_core"].chain_modify(ctx["battle"], 5325, 4096)
	return EventCoreRef.NO_CHANGE

static func _ab239_242_on_mod_move(ctx: Dictionary) -> Variant:
	# #239 (data/abilities.ts:3478-3481) & #242 (data/abilities.ts:4497-4500) (F141)
	if ctx["relay_var"] is Dictionary:
		var mv: Dictionary = ctx["relay_var"]
		mv["tracks_target"] = str(mv.get("target", "")) != "scripted"
	return EventCoreRef.NO_CHANGE

static func _ab79_on_bp(ctx: Dictionary) -> Variant:
	var ag: int = int((ctx["target"] as Object).get("gender"))
	var dg: int = int((ctx["source"] as Object).get("gender")) if ctx["source"] is Object else 0
	if ag > 0 and dg > 0:
		ctx["event_core"].chain_modify(ctx["battle"], 1.25 if ag == dg else 0.75)
	return EventCoreRef.NO_CHANGE

static func _ab101_on_bp(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	if EventCoreRef.poke_round(int(ctx["relay_var"]), int((battle.get("event") as Dictionary).get("modifier", 4096))) <= 60:
		ctx["event_core"].chain_modify(battle, 1.5)
	return EventCoreRef.NO_CHANGE

static func _ab120_on_bp(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary:
		var mv: Dictionary = ctx["effect"]
		var ec: Object = ctx["event_core"]
		if mv.get("recoil", null) != null or bool(mv.get("has_crash_damage", false)) or bool(ec.get_move_effect(mv).get("has_crash_damage", false)):
			ec.chain_modify(ctx["battle"], 4915, 4096)
	return EventCoreRef.NO_CHANGE

static func _ab125_on_modify_move(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Dictionary:
		var md: Dictionary = ctx["relay_var"]
		if md.get("secondaries", null) is Array and not bool(md.get("has_ability_125_boost", false)):
			md.erase("secondaries")
			md.erase("self")
			md["has_ability_125_suppress"] = true
	return EventCoreRef.NO_CHANGE

static func _ab125_on_bp(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and (bool((ctx["effect"] as Dictionary).get("has_ability_125_suppress", false)) or bool((ctx["effect"] as Dictionary).get("has_ability_125_boost", false))):
		ctx["event_core"].chain_modify(ctx["battle"], 5325, 4096)
	return EventCoreRef.NO_CHANGE

static func _ab129_on_mod_off(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("hp")) * 2 <= int(pkmn.get("max_hp")):
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE

static func _bp_by_status_cat(ctx: Dictionary, statuses: Array, req_cat: String) -> Variant:
	if int((ctx["target"] as Object).get("status")) in statuses and _move_cat(ctx) == req_cat:
		ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	return EventCoreRef.NO_CHANGE

static func _ab148_on_bp(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var q: Object = battle.get("queue")
	for other in (battle.call("get_all_active") as Array):
		if other != pkmn and q != null and not (q.call("will_move", other) as Dictionary).is_empty():
			return EventCoreRef.NO_CHANGE
	ctx["event_core"].chain_modify(battle, 5325, 4096)
	return EventCoreRef.NO_CHANGE

static func _aura_on_any_bp(ctx: Dictionary, ab_id: int, req_type: String) -> Variant:
	if ctx["target"] == ctx["source"] or _move_cat(ctx) == "status" or _move_type(ctx) != req_type:
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["effect"]
	var holder: Object = ctx["effect_holder"]
	var booster: Variant = mv.get("aura_booster", null)
	if not (booster is Object) or not bool((booster as Object).call("has_ability", ab_id)):
		mv["aura_booster"] = holder
	if mv.get("aura_booster", null) != holder:
		return EventCoreRef.NO_CHANGE
	ctx["event_core"].chain_modify(ctx["battle"], 3072 if bool(mv.get("has_ability_188", false)) else 5448, 4096)
	return EventCoreRef.NO_CHANGE

static func _ab188_on_any_try_primary_hit(ctx: Dictionary) -> Variant:
	if ctx["target"] != ctx["source"] and _move_cat(ctx) != "status" and ctx["effect"] is Dictionary:
		(ctx["effect"] as Dictionary)["has_ability_188"] = true
	return EventCoreRef.NO_CHANGE

static func _ab198_on_mod_off(ctx: Dictionary) -> Variant:
	if ctx["source"] is Object and int((ctx["source"] as Object).get("active_turns")) == 0:
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE

static func _ab255_clear_lock(ctx: Dictionary) -> Variant:
	(ctx["state"] as Dictionary)["choice_lock"] = 0
	return EventCoreRef.NO_CHANGE

static func _ab255_on_before_move(ctx: Dictionary) -> Variant:
	var mid: int = int((ctx["effect"] as Dictionary).get("id", 0)) if ctx["effect"] is Dictionary else 0
	var lock_id: int = int((ctx["state"] as Dictionary).get("choice_lock", 0))
	if mid != 165 and lock_id > 0 and lock_id != mid:
		var pkmn: Object = ctx["target"]
		(ctx["battle"] as Object).call("record_action", {
			"side": int((pkmn.get("side") as Object).get("id")),
			"kind": "move", "move_id": mid, "hit": true, "crit": false, "immune": false, "failed": true,
		})
		return false
	return EventCoreRef.NO_CHANGE

static func _ab255_on_modify_move(ctx: Dictionary) -> Variant:
	var mid: int = int((ctx["relay_var"] as Dictionary).get("id", 0)) if ctx["relay_var"] is Dictionary else 0
	var st: Dictionary = ctx["state"]
	if int(st.get("choice_lock", 0)) <= 0 and mid > 0 and mid != 165:
		st["choice_lock"] = mid
	return EventCoreRef.NO_CHANGE

static func _ab255_on_disable_move(ctx: Dictionary) -> Variant:
	var lock_id: int = int((ctx["state"] as Dictionary).get("choice_lock", 0))
	if lock_id > 0:
		var pkmn: Object = ctx["target"]
		for ms in (pkmn.get("moves") as Array):
			var mid: int = int((ms as Dictionary).get("move_id", 0))
			if mid != lock_id:
				pkmn.call("disable_move", mid, false)
	return EventCoreRef.NO_CHANGE

# --- Post-formula, crits & hit counts handlers ---

static func _ab91_on_modify_stab(ctx: Dictionary) -> Variant:
	# damage.gd:223 passes stab4096 (6144 or 4096); 2.0x = 8192, 2.25x = 9216.
	var mv: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if bool(mv.get("force_stab", false)) or bool((ctx["target"] as Object).call("has_type", str(mv.get("type", "")).to_lower())):
		return 9216 if int(ctx["relay_var"]) == 8192 else 8192
	return EventCoreRef.NO_CHANGE

static func _ab92_on_modify_move(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Dictionary:
		var mv: Dictionary = ctx["relay_var"]
		var mh: Variant = mv.get("multihit", null)
		if mh is Array and (mh as Array).size() >= 2:
			mv["multihit"] = int((mh as Array)[1])
		if bool(mv.get("multiaccuracy", false)) or bool(ctx["event_core"].get_move_effect(mv).get("multiaccuracy", false)):
			mv["multiaccuracy"] = false
	return EventCoreRef.NO_CHANGE

static func _ab97_on_modify_dmg(ctx: Dictionary) -> Variant:
	if ctx["source"] is Object and ctx["effect"] is Dictionary and bool(((ctx["source"] as Object).call("get_move_hit_data", ctx["effect"]) as Dictionary).get("crit", false)):
		ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	return EventCoreRef.NO_CHANGE

static func _ab105_on_modify_crit(ctx: Dictionary) -> Variant:
	return int(ctx["relay_var"]) + 1

static func _ab110_on_modify_dmg(ctx: Dictionary) -> Variant:
	if ctx["source"] is Object and ctx["effect"] is Dictionary and int(((ctx["source"] as Object).call("get_move_hit_data", ctx["effect"]) as Dictionary).get("type_mod", 0)) < 0:
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE

static func _ab185_on_prepare_hit(ctx: Dictionary) -> Variant:
	if not (ctx["effect"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["effect"]
	var mh: Variant = mv.get("multihit", null)
	if _move_cat(ctx) == "status" or (mh != null and not (mh is int and int(mh) == 0)) or bool(mv.get("spread_hit", false)) \
		or BattleActionsRef._has_flag(mv, "no_ability_185_second_hit") or BattleActionsRef._has_flag(mv, "charge") or BattleActionsRef._has_flag(mv, "future_move"):
		return EventCoreRef.NO_CHANGE
	mv["multihit"] = 2
	mv["multihit_ability_id"] = 185
	return EventCoreRef.NO_CHANGE

static func _ab185_on_src_mod_secs(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and ctx["relay_var"] is Array:
		var mv: Dictionary = ctx["effect"]
		if int(mv.get("multihit_ability_id", 0)) == 185 and int(mv.get("id", 0)) == 290 and int(mv.get("hit", 1)) < 2:
			return (ctx["relay_var"] as Array).filter(func(s):
				return s is Dictionary and str((s as Dictionary).get("volatile", (s as Dictionary).get("volatile_status", ""))) == "flinch"
			)
	return EventCoreRef.NO_CHANGE

static func _ab196_on_modify_crit(ctx: Dictionary) -> Variant:
	if ctx["source"] is Object and int((ctx["source"] as Object).get("status")) in [StatsRef.STATUS_PSN, StatsRef.STATUS_TOX]:
		return 5
	return EventCoreRef.NO_CHANGE

# --- Move type & flags handlers ---

static func _ab1_on_modify_move(ctx: Dictionary) -> Variant:
	if not (ctx["relay_var"] is Dictionary) or _move_cat(ctx) == "status":
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["relay_var"]
	if not (mv.get("secondaries", null) is Array):
		mv["secondaries"] = []
	var secs: Array = mv["secondaries"]
	for s in secs:
		if s is Dictionary and str((s as Dictionary).get("volatile", (s as Dictionary).get("volatile_status", ""))) == "flinch":
			return EventCoreRef.NO_CHANGE
	secs.append({"chance": 10, "volatile": "flinch", "callbacks": {"onHit": Callable()}})
	return EventCoreRef.NO_CHANGE

static func _ab32_on_modify_move(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Dictionary:
		var mv: Dictionary = ctx["relay_var"]
		if mv.get("secondaries", null) is Array:
			for s in (mv["secondaries"] as Array):
				if s is Dictionary and int((s as Dictionary).get("chance", 0)) > 0:
					(s as Dictionary)["chance"] = int((s as Dictionary)["chance"]) * 2
		if mv.get("self", null) is Dictionary and int((mv["self"] as Dictionary).get("chance", 0)) > 0:
			(mv["self"] as Dictionary)["chance"] = int((mv["self"] as Dictionary)["chance"]) * 2
	return EventCoreRef.NO_CHANGE

static func _ab51_on_try_boost(ctx: Dictionary) -> Variant:
	if ctx["source"] != null and ctx["target"] == ctx["source"]:
		return EventCoreRef.NO_CHANGE
	if ctx["relay_var"] is Dictionary and int((ctx["relay_var"] as Dictionary).get("accuracy", 0)) < 0:
		(ctx["relay_var"] as Dictionary).erase("accuracy")
		if not (ctx["effect"] is Dictionary and (ctx["effect"] as Dictionary).get("secondaries", null) is Array):
			(ctx["battle"] as Object).call("mark_last_move", "failed", true)
	return EventCoreRef.NO_CHANGE

static func _type_convert(ctx: Dictionary, aid: int, new_type: String, normal_only: bool) -> Variant:
	if not (ctx["relay_var"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["relay_var"]
	var mid: int = int(mv.get("id", 0))
	if normal_only:
		if str(mv.get("type", "")).to_lower() != "normal" or mid in ATE_NO_MODIFY_IDS:
			return EventCoreRef.NO_CHANGE
	elif mid in NORM_NO_MODIFY_IDS:
		return EventCoreRef.NO_CHANGE
	mv["type"] = new_type
	mv["type_changer_boosted"] = aid
	return EventCoreRef.NO_CHANGE

static func _type_convert_bp(ctx: Dictionary, aid: int) -> Variant:
	if ctx["effect"] is Dictionary and int((ctx["effect"] as Dictionary).get("type_changer_boosted", 0)) == aid:
		ctx["event_core"].chain_modify(ctx["battle"], 4915, 4096)
	return EventCoreRef.NO_CHANGE

static func _ab113_on_modify_move(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Dictionary:
		var mv: Dictionary = ctx["relay_var"]
		if not mv.has("ignore_immunity") or mv["ignore_immunity"] == null:
			mv["ignore_immunity"] = (str(mv.get("damage_class", "")).to_lower() == "status")
		var ign: Variant = mv.get("ignore_immunity", false)
		if not (ign is bool and bool(ign)):
			var d: Dictionary = (ign as Dictionary).duplicate() if ign is Dictionary else {}
			d["fighting"] = true
			d["normal"] = true
			mv["ignore_immunity"] = d
	return EventCoreRef.NO_CHANGE

static func _ab113_on_try_boost(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("id", "")) == "ability:22":
		if ctx["relay_var"] is Dictionary and int((ctx["relay_var"] as Dictionary).get("atk", 0)) != 0:
			(ctx["relay_var"] as Dictionary).erase("atk")
			(ctx["battle"] as Object).call("mark_last_move", "failed", true)
	return EventCoreRef.NO_CHANGE

static func _ab168_236_on_prepare_hit(ctx: Dictionary) -> Variant:
	# Gen 8: changes type before every move, not once per switch-in (gen8 :556, :776).
	if not (ctx["effect"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["effect"]
	var mtype: String = str(mv.get("type", "")).to_lower()
	if mtype == "" or mtype == "???" or bool(mv.get("has_bounced", false)) or BattleActionsRef._has_flag(mv, "future_move") \
		or str(mv.get("source_effect", "")) == "cond_289" or int(mv.get("id", 0)) in CALLS_MOVE_IDS:
		return EventCoreRef.NO_CHANGE
	var src: Object = ctx["target"]
	var cur: Array = src.call("get_types", false)
	if not (cur.size() == 1 and str(cur[0]).to_lower() == mtype):
		src.call("set_type", mtype)
	return EventCoreRef.NO_CHANGE

static func _ab203_on_modify_move(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Dictionary:
		_del_flag(ctx["relay_var"] as Dictionary, "contact")
	return EventCoreRef.NO_CHANGE

static func _ab204_on_modify_type(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Dictionary and BattleActionsRef._has_flag(ctx["relay_var"] as Dictionary, "sound"):
		(ctx["relay_var"] as Dictionary)["type"] = "water"
	return EventCoreRef.NO_CHANGE

static func _ab260_on_modify_move(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Dictionary and BattleActionsRef._has_flag(ctx["relay_var"] as Dictionary, "contact"):
		_del_flag(ctx["relay_var"] as Dictionary, "protect")
	return EventCoreRef.NO_CHANGE

# --- Accuracy, evasion, boosts & weight handlers ---

static func _ab14_on_src_mod_acc(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is int or ctx["relay_var"] is float:
		ctx["event_core"].chain_modify(ctx["battle"], 5325, 4096)
	return EventCoreRef.NO_CHANGE

static func _ab77_on_mod_acc(ctx: Dictionary) -> Variant:
	if (ctx["relay_var"] is int or ctx["relay_var"] is float) and ctx["target"] is Object and ((ctx["target"] as Object).get("volatiles") as Dictionary).has("confusion"):
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE

static func _ab99_on_any_invuln(ctx: Dictionary) -> Variant:
	var h: Object = ctx["effect_holder"]
	return 0 if (ctx["effect"] is Dictionary and (ctx["source"] == h or ctx["target"] == h)) else EventCoreRef.NO_CHANGE

static func _ab99_on_any_acc(ctx: Dictionary) -> Variant:
	var h: Object = ctx["effect_holder"]
	return true if (ctx["effect"] is Dictionary and (ctx["source"] == h or ctx["target"] == h)) else ctx["relay_var"]

static func _ab109_on_any_mod_boost(ctx: Dictionary) -> Variant:
	# Zeroes OTHER battler's boosts only, never holder's own (data/abilities.ts:5207-5221).
	var h: Object = ctx["effect_holder"]
	var pkmn: Variant = ctx["target"]
	if h == pkmn or not (ctx["relay_var"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	var b: Dictionary = ctx["relay_var"]
	var act_p: Variant = (ctx["battle"] as Object).get("active_pokemon")
	var act_t: Variant = (ctx["battle"] as Object).get("active_target")
	if h == act_p and pkmn == act_t:
		b["def"] = 0; b["spd"] = 0; b["evasion"] = 0
	if pkmn == act_p and h == act_t:
		b["atk"] = 0; b["def"] = 0; b["spa"] = 0; b["accuracy"] = 0
	return EventCoreRef.NO_CHANGE

static func _ab147_on_mod_acc(ctx: Dictionary) -> Variant:
	return 50 if (_move_cat(ctx) == "status" and (ctx["relay_var"] is int or ctx["relay_var"] is float)) else EventCoreRef.NO_CHANGE

static func _ab162_on_any_mod_acc(ctx: Dictionary) -> Variant:
	if (ctx["relay_var"] is int or ctx["relay_var"] is float) and ctx["source"] is Object and bool((ctx["source"] as Object).call("is_ally", ctx["effect_holder"])):
		ctx["event_core"].chain_modify(ctx["battle"], 4506, 4096)
	return EventCoreRef.NO_CHANGE

static func _mod_weight(ctx: Dictionary, mul: int, div: int) -> Variant:
	return (int(ctx["relay_var"]) * mul) / div

# --- Defender side handlers ---

static func _ab63_on_mod_def(ctx: Dictionary) -> Variant:
	if int((ctx["target"] as Object).get("status")) > 0:
		ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	return EventCoreRef.NO_CHANGE

static func _ab85_on_damage(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("id", "")) == "status:%d" % StatsRef.STATUS_BRN:
		return float(int(ctx["relay_var"])) / 2.0
	return EventCoreRef.NO_CHANGE

static func _src_dmg_super_effective(ctx: Dictionary) -> Variant:
	if ctx["source"] is Object and ctx["effect"] is Dictionary and int(((ctx["source"] as Object).call("get_move_hit_data", ctx["effect"]) as Dictionary).get("type_mod", 0)) > 0:
		ctx["event_core"].chain_modify(ctx["battle"], 0.75)
	return EventCoreRef.NO_CHANGE

static func _src_dmg_full_hp(ctx: Dictionary) -> Variant:
	if ctx["source"] is Object and int((ctx["source"] as Object).get("hp")) >= int((ctx["source"] as Object).get("max_hp")):
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE

static func _ab199_on_update(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("status")) == StatsRef.STATUS_BRN:
		pkmn.call("cure_status")
	return EventCoreRef.NO_CHANGE

static func _ab199_on_set_status(ctx: Dictionary) -> Variant:
	if not (ctx["relay_var"] is Dictionary and str((ctx["relay_var"] as Dictionary).get("id", "")) == "status:%d" % StatsRef.STATUS_BRN):
		return EventCoreRef.NO_CHANGE
	if ctx["effect"] is Dictionary and int((ctx["effect"] as Dictionary).get("status", 0)) > 0:
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
	return false

static func _ab218_on_src_mod_dmg(ctx: Dictionary) -> Variant:
	var mod: float = 2.0 if _move_type(ctx) == "fire" else 1.0
	if ctx["effect"] is Dictionary and BattleActionsRef._has_flag(ctx["effect"] as Dictionary, "contact"):
		mod /= 2.0
	ctx["event_core"].chain_modify(ctx["battle"], mod)
	return EventCoreRef.NO_CHANGE

static func _ab246_on_src_mod_dmg(ctx: Dictionary) -> Variant:
	if _move_cat(ctx) == "special":
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE

# --- Immunities & absorbing handlers ---

static func _ab5_on_try_hit(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary:
		var ohko: Variant = (ctx["effect"] as Dictionary).get("ohko", null)
		if (ohko is bool and bool(ohko)) or (ohko is String and str(ohko) != ""):
			(ctx["battle"] as Object).call("mark_last_move", "immune", true)
			return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _ab5_on_damage(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var hp: int = int(tgt.get("hp"))
	if hp == int(tgt.get("max_hp")) and int(ctx["relay_var"]) >= hp and ctx["effect"] is Dictionary and EventCoreRef.effect_type_of(ctx["effect"] as Dictionary) == "Move":
		# data/abilities.ts:4663
		(ctx["battle"] as Object).call("emit_event", "activate", {"cond": "ability:5"}, tgt)
		return hp - 1
	return EventCoreRef.NO_CHANGE

static func _ab6_on_any_try_move(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and int((ctx["effect"] as Dictionary).get("id", 0)) in DAMP_MOVE_IDS:
		# data/abilities.ts:843
		(ctx["battle"] as Object).call("emit_event", "cant", {"reason": "ability:6", "move_id": int((ctx["effect"] as Dictionary).get("id", 0))}, ctx["target"])
		return false
	return EventCoreRef.NO_CHANGE

static func _ab6_on_any_damage(ctx: Dictionary) -> Variant:
	return false if (ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("id", "")) == "ability:106") else EventCoreRef.NO_CHANGE

static func _try_hit_absorb_heal(ctx: Dictionary, req_type: String) -> Variant:
	var tgt: Object = ctx["target"]
	if tgt != ctx["source"] and _move_type(ctx) == req_type:
		var battle: Object = ctx["battle"]
		if not _is_truthy_heal(battle.call("heal", float(int(tgt.get("max_hp"))) / 4.0)):
			battle.call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _try_hit_absorb_boost(ctx: Dictionary, req_type: String, stat_key: String) -> Variant:
	if ctx["target"] != ctx["source"] and _move_type(ctx) == req_type:
		var battle: Object = ctx["battle"]
		var br: Variant = battle.call("boost", {stat_key: 1})
		if not (br is bool and bool(br)):
			battle.call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _ab18_on_try_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	if tgt != ctx["source"] and _move_type(ctx) == "fire":
		(ctx["effect"] as Dictionary)["accuracy"] = true
		var added: Variant = tgt.call("add_volatile", "ability_18")
		if not (added is bool and bool(added)):
			(ctx["battle"] as Object).call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _ab18_on_end(ctx: Dictionary) -> Variant:
	(ctx["target"] as Object).call("remove_volatile", "ability_18")
	return EventCoreRef.NO_CHANGE

static func _ab18_vol_on_mod_off(ctx: Dictionary) -> Variant:
	if _move_type(ctx) == "fire" and bool((ctx["target"] as Object).call("has_ability", 18)):
		ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	return EventCoreRef.NO_CHANGE

static func _ab25_on_try_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	var mv: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var mid: int = int(mv.get("id", 0))
	if tgt == src or _move_cat(ctx) == "status" or mid == 165 \
		or (mid == 507 and src is Object and not ((src as Object).get("volatiles") as Dictionary).has("cond_507")):
		return EventCoreRef.NO_CHANGE
	if int(tgt.call("run_effectiveness", mv)) <= 0 or not bool(tgt.call("run_immunity", mv)):
		if bool(mv.get("smart_target", false)): mv["smart_target"] = false
		else: (ctx["battle"] as Object).call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _ab43_on_try_hit(ctx: Dictionary) -> Variant:
	if ctx["target"] != ctx["source"] and ctx["effect"] is Dictionary and BattleActionsRef._has_flag(ctx["effect"] as Dictionary, "sound"):
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _ab43_on_ally_try_hit_side(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and BattleActionsRef._has_flag(ctx["effect"] as Dictionary, "sound"):
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
	return EventCoreRef.NO_CHANGE

static func _ab69_on_damage(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("id", "")) == "recoil" \
		and int(((ctx["battle"] as Object).get("active_move") as Dictionary).get("id", 0)) != 165:
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _ab87_on_weather(ctx: Dictionary) -> Variant:
	if not (ctx["effect"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	var eff_id: String = str((ctx["effect"] as Dictionary).get("id", ""))
	var tgt: Object = ctx["target"]
	if eff_id != "weather:%d" % int(tgt.call("effective_weather")):
		return EventCoreRef.NO_CHANGE
	var eighth: float = float(int(tgt.get("max_hp"))) / 8.0
	if eff_id == "weather:1": (ctx["battle"] as Object).call("heal", eighth)
	elif eff_id == "weather:2": (ctx["battle"] as Object).call("damage", eighth, tgt, tgt)
	return EventCoreRef.NO_CHANGE

static func _ab98_on_damage(ctx: Dictionary) -> Variant:
	return false if (ctx["effect"] is Dictionary and EventCoreRef.effect_type_of(ctx["effect"] as Dictionary) != "Move") else EventCoreRef.NO_CHANGE

static func _ab142_on_immunity(ctx: Dictionary) -> Variant:
	var k: String = str(ctx["relay_var"])
	return false if (k == "weather:3" or k == "weather:4" or k == "powder") else EventCoreRef.NO_CHANGE

static func _ab142_on_try_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	if tgt != ctx["source"] and ctx["effect"] is Dictionary and BattleActionsRef._has_flag(ctx["effect"] as Dictionary, "powder") and not bool(tgt.call("has_type", "grass")):
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _ab156_bounce(battle: Object, mv: Dictionary, holder: Object, src: Variant) -> void:
	var new_mv: Dictionary = (battle.call("lookup_move", int(mv.get("id", 0))) as Dictionary).duplicate(true)
	new_mv["has_bounced"] = true
	new_mv["ability_158_boosted"] = false
	BattleActionsRef.use_move(battle, new_mv, holder, {"target": src})

static func _ab156_on_try_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var mv: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if tgt == ctx["source"] or bool(mv.get("has_bounced", false)) or not BattleActionsRef._has_flag(mv, "reflectable") or bool(tgt.call("is_semi_invulnerable")):
		return EventCoreRef.NO_CHANGE
	_ab156_bounce(ctx["battle"], mv, tgt, ctx["source"])
	return EventCoreRef.NULL

static func _ab156_on_ally_try_hit_side(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	var mv: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if not (src is Object) or bool(tgt.call("is_ally", src)) or bool(mv.get("has_bounced", false)) or not BattleActionsRef._has_flag(mv, "reflectable") or bool(tgt.call("is_semi_invulnerable")):
		return EventCoreRef.NO_CHANGE
	_ab156_bounce(ctx["battle"], mv, ctx["effect_holder"], src)
	mv["has_bounced"] = true
	return EventCoreRef.NULL

static func _ab157_on_ally_try_hit_side(ctx: Dictionary) -> Variant:
	var h: Object = ctx["effect_holder"]
	var src: Variant = ctx["source"]
	if src != h and src is Object and bool((ctx["target"] as Object).call("is_ally", src)) and _move_type(ctx) == "grass":
		(ctx["battle"] as Object).call("boost", {"atk": 1}, h)
	return EventCoreRef.NO_CHANGE

static func _ab171_on_try_hit(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and BattleActionsRef._has_flag(ctx["effect"] as Dictionary, "bullet"):
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _ab214_219_on_foe_try_move(ctx: Dictionary) -> Variant:
	if not (ctx["effect"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["effect"]
	var mt: String = str(mv.get("target", "normal"))
	if mt == "foeSide" or (mt == "all" and int(mv.get("id", 0)) not in DAZZLE_ALL_EXCEP_IDS):
		return EventCoreRef.NO_CHANGE
	var src: Variant = ctx["source"]
	if ((src is Object and bool((src as Object).call("is_ally", ctx["effect_holder"]))) or mt == "all") and float(mv.get("priority", 0)) > 0.1:
		return false
	return EventCoreRef.NO_CHANGE
