# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch B reactive abilities (Item 112 / Slice 8: 85 abilities)
# translated from pokemon-showdown@0.11.11 data/abilities.ts and
# data/mods/gen8/abilities.ts (Gen 8 overrides win on #234 and #235).
#   Status immunities (15): 7, 12, 15, 17, 20, 39, 40, 41, 48 (conditions.gd),
#     72, 165, 166, 175, 212 (battler_state.gd), 213
#   Stat changes (10): 29, 52, 73, 86, 126, 128, 145, 172, 230, 240
#   Switching in & out (13): 21, 22, 30, 36, 46, 88, 107, 108, 144, 150, 234, 235, 251
#   Contact & hit reactions (31): 9, 16, 19, 24, 27, 38, 49, 56, 64, 80, 83, 106,
#     130, 133, 143, 152, 154, 155, 160, 183, 192, 193, 194, 195, 201, 215,
#     238, 243, 245, 253, 254
#   KOs (5): 153, 220, 224, 264, 265
#   End of turn, status-powered & after-move (11): 3, 28, 54, 61, 62, 90, 95,
#     112, 123, 141, 216 (battle_actions.gd)

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const AB12_BLOCKED_MOVES: Array[int] = [213, 445, 269]
const AB165_BLOCKED_VOLS: Array[String] = ["cond_213", "cond_50", "cond_227", "cond_377", "cond_269", "cond_259"]
const AB251_SCREENS: Array[String] = ["cond_115", "cond_113", "cond_694"]
const AB201_HEAL_ITEM_IDS: Array[int] = [43, 132, 135, 136, 137, 138, 139, 140, 185]
const CORE_STATS: Array[String] = ["atk", "def", "spa", "spd", "spe"]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/abilities/abilities_batch_b.gd") as GDScript
	var noop_cb := Callable(scr, "_noop")
	var block_ab22 := Callable(scr, "_try_boost_block_ab22")

	# --- Status immunities (15; #48 in conditions.gd, #212 in battler_state.gd) ---
	for spec in [
		[7, [StatsRef.STATUS_PAR], false], # :2358
		[15, [StatsRef.STATUS_SLP], true], # :2158
		[17, [StatsRef.STATUS_PSN, StatsRef.STATUS_TOX], false], # :2086
		[41, [StatsRef.STATUS_BRN], false], # :5421
		[72, [StatsRef.STATUS_SLP], true], # :5307
	]:
		var st_ids: Array = spec[1]
		var cbs: Dictionary = {
			"onUpdate": Callable(scr, "_cure_status_update").bind(st_ids),
			"onSetStatus": Callable(scr, "_block_set_status").bind(st_ids, false),
		}
		if bool(spec[2]):
			cbs["onTryAddVolatile"] = Callable(scr, "_block_vols").bind(["cond_281"], true, false)
		_reg_ab(event_core, int(spec[0]), cbs)
	_reg_ab(event_core, 12, { # :2998
		"onUpdate": Callable(scr, "_remove_vols_update").bind(["cond_213", "cond_269"]),
		"onImmunity": Callable(scr, "_block_imm_key").bind("cond_213"),
		"onTryHit": Callable(scr, "_ab12_on_try_hit"),
		"onTryBoost": block_ab22,
	})
	_reg_ab(event_core, 20, { # :3134
		"onUpdate": Callable(scr, "_remove_vols_update").bind(["confusion"]),
		"onTryAddVolatile": Callable(scr, "_block_vols").bind(["confusion"], false, false),
		"onHit": Callable(scr, "_ab20_on_hit"),
		"onTryBoost": block_ab22,
	})
	_reg_ab(event_core, 39, { # :2143
		"onTryAddVolatile": Callable(scr, "_block_vols").bind(["flinch"], false, false),
		"onTryBoost": block_ab22,
	})
	_reg_ab(event_core, 40, { # :2491
		"onUpdate": Callable(scr, "_cure_status_update").bind([StatsRef.STATUS_FRZ]),
		"onImmunity": Callable(scr, "_block_imm_key").bind("status:%d" % StatsRef.STATUS_FRZ),
	})
	_reg_ab(event_core, 165, {"onAllyTryAddVolatile": Callable(scr, "_block_vols").bind(AB165_BLOCKED_VOLS, false, false)}) # :234
	_reg_ab(event_core, 166, { # :1409
		"onAllyTryBoost": Callable(scr, "_ab166_on_ally_try_boost"),
		"onAllySetStatus": Callable(scr, "_ab166_on_ally_set_status"),
		"onAllyTryAddVolatile": Callable(scr, "_block_vols").bind(["cond_281"], false, true),
	})
	_reg_ab(event_core, 175, { # :4778
		"onAllySetStatus": Callable(scr, "_ab175_on_ally_set_status"),
		"onAllyTryAddVolatile": Callable(scr, "_block_vols").bind(["cond_281"], false, false),
	})
	_reg_ab(event_core, 213, { # :578 (onStart announces ability & aligns SwitchIn ties)
		"onStart": Callable(scr, "_announce_ability").bind(213), "onSetStatus": Callable(scr, "_block_set_status").bind([], true),
	})

	# --- Stat changes (10) ---
	for spec in [[29, "", true], [52, "atk", false], [73, "", true], [145, "def", true], [230, "", true]]: # :513,:1930,:5465,:435,:1548
		_reg_ab(event_core, int(spec[0]), {"onTryBoost": Callable(scr, "_try_boost_block_drops").bind(str(spec[1]), bool(spec[2]))})
	for spec in [[86, 2], [126, -1]]: # :4274, :668
		_reg_ab(event_core, int(spec[0]), {"onChangeBoost": Callable(scr, "_change_boost_mult").bind(int(spec[1]))})
	for spec in [[128, "atk"], [172, "spa"]]: # :891 (gen8 :246), :635 (gen8 :169)
		_reg_ab(event_core, int(spec[0]), {"onAfterEachBoost": Callable(scr, "_after_each_boost_retaliate").bind(str(spec[1]))})
	_reg_ab(event_core, 240, {"onTryBoost": Callable(scr, "_ab240_on_try_boost")}) # :2647

	# --- Switching in & out (13) ---
	_reg_ab(event_core, 21, {"onDragOut": Callable(scr, "_ret_null")}, {"onDragOut": 1}) # :4684
	_reg_ab(event_core, 22, {"onStart": Callable(scr, "_ab22_on_start")}) # :2183
	_reg_ab(event_core, 30, {"onSwitchOut": Callable(scr, "_ab30_on_switch_out")}) # :2801
	_reg_ab(event_core, 36, {"onStart": Callable(scr, "_ab36_on_start"), "onUpdate": Callable(scr, "_ab36_on_update")}) # :5110
	_reg_ab(event_core, 46, {"onStart": Callable(scr, "_announce_ability").bind(46), "onDeductPP": Callable(scr, "_ab46_on_deduct_pp")}) # :3427
	_reg_ab(event_core, 88, {"onStart": Callable(scr, "_ab88_on_start")}) # :1007
	_reg_ab(event_core, 107, {"onStart": Callable(scr, "_announce_ability").bind(107)}) # :174
	_reg_ab(event_core, 108, {"onStart": Callable(scr, "_ab108_on_start")}) # :1494
	_reg_ab(event_core, 144, {"onSwitchOut": Callable(scr, "_ab144_on_switch_out")}) # :3823
	_reg_ab(event_core, 150, {"onSwitchIn": Callable(scr, "_ab150_on_switch_in")}) # :2105
	for spec in [[234, "atk"], [235, "def"]]: # gen8 :521, gen8 :231 (every switch-in)
		_reg_ab(event_core, int(spec[0]), {"onStart": Callable(scr, "_boost_self").bind({str(spec[1]): 1}, false)})
	_reg_ab(event_core, 251, {"onStart": Callable(scr, "_ab251_on_start")}) # :4089

	# --- Contact & hit reactions (31) ---
	for spec in [
		[9, "ability_9", StatsRef.STATUS_PAR, ""], # :4528
		[38, "ability_38", StatsRef.STATUS_PSN, ""], # :3334
		[49, "ability_49", StatsRef.STATUS_BRN, ""], # :1306
		[56, "ability_56", 0, "cond_213"], # :788
	]:
		_reg_ab(event_core, int(spec[0]), {"onDamagingHit": Callable(scr, "_contact_30").bind(str(spec[1]), int(spec[2]), str(spec[3]))})
	_reg_ab(event_core, 16, {"onAfterMoveSecondary": Callable(scr, "_ab16_on_after_move_sec")}) # :553
	_reg_ab(event_core, 19, {"onModifySecondaries": Callable(scr, "_ab19_on_mod_secs")}) # :4219
	for aid in [24, 160]: # :3928, :2214
		_reg_ab(event_core, aid, {"onDamagingHit": Callable(scr, "_contact_chip").bind(8.0, false)}, {}, {"onDamagingHit": 1})
	_reg_ab(event_core, 27, {"onDamagingHit": Callable(scr, "_ab27_on_dmg_hit")}) # :1151
	_reg_ab(event_core, 64, {"onSourceTryHeal": Callable(scr, "_ab64_on_src_try_heal")}) # :2392
	_reg_ab(event_core, 80, {"onFlinch": Callable(scr, "_boost_self").bind({"spe": 1}, false)}) # :4541
	_reg_ab(event_core, 83, {"onHit": Callable(scr, "_ab83_on_hit")}) # :131
	_reg_ab(event_core, 106, {"onDamagingHit": Callable(scr, "_contact_chip").bind(4.0, true)}, {}, {"onDamagingHit": 1}) # :78
	_reg_ab(event_core, 130, {"onDamagingHit": Callable(scr, "_ab130_on_dmg_hit")}) # :774
	_reg_ab(event_core, 133, {"onDamagingHit": Callable(scr, "_ab133_on_dmg_hit")}) # :5440
	_reg_ab(event_core, 143, {"onSourceDamagingHit": Callable(scr, "_ab143_on_src_dmg_hit")}) # :3360 (subOrder 6 in event_core)
	_reg_ab(event_core, 152, {"onDamagingHit": Callable(scr, "_ab152_on_dmg_hit")}) # :2769
	for spec in [[154, ["dark"], "atk", 1], [192, [], "def", 1], [195, ["water"], "def", 2], [243, ["water", "fire"], "spe", 6]]: # :2239,:4506,:5410,:4550
		_reg_ab(event_core, int(spec[0]), {"onDamagingHit": Callable(scr, "_hit_type_boost").bind(spec[1], str(spec[2]), int(spec[3]))})
	_reg_ab(event_core, 155, { # :3761
		"onDamagingHit": Callable(scr, "_hit_type_boost").bind(["dark", "bug", "ghost"], "spe", 1),
		"onAfterBoost": Callable(scr, "_ab155_on_after_boost"),
	})
	_reg_ab(event_core, 183, {"onDamagingHit": Callable(scr, "_ab183_on_dmg_hit")}) # :1632
	for aid in [193, 194]: # :5485, :1240
		_reg_ab(event_core, aid, {"onEmergencyExit": Callable(scr, "_emergency_exit")})
	_reg_ab(event_core, 201, { # :404
		"onDamage": Callable(scr, "_ab201_on_damage"),
		"onTryEatItem": Callable(scr, "_ab201_on_try_eat_item"),
		"onAfterMoveSecondary": Callable(scr, "_ab201_on_after_move_sec"),
	})
	_reg_ab(event_core, 215, {"onDamagingHit": Callable(scr, "_ab215_on_dmg_hit")}, {}, {"onDamagingHit": 1}) # :2130
	_reg_ab(event_core, 238, {"onDamagingHit": Callable(scr, "_ab238_on_dmg_hit")}) # :715
	_reg_ab(event_core, 245, {"onDamagingHit": Callable(scr, "_ab245_on_dmg_hit")}) # :3978
	_reg_ab(event_core, 253, {"onDamagingHit": Callable(scr, "_ab253_on_dmg_hit")}) # :3217 (subOrder 6 in event_core)
	_reg_ab(event_core, 254, {"onDamagingHit": Callable(scr, "_ab254_on_dmg_hit")}) # :5346

	# --- KOs (5) ---
	for spec in [[153, "atk"], [224, ""], [264, "atk"], [265, "spa"]]: # :2739, :392, :491, :1706
		_reg_ab(event_core, int(spec[0]), {"onSourceAfterFaint": Callable(scr, "_ko_boost").bind(str(spec[1]))})
	_reg_ab(event_core, 220, {"onAnyFaint": Callable(scr, "_ab220_on_any_faint")}, {"onAnyFaint": 1}) # :4416

	# --- End of turn, status-powered & after-move (11; #216 in battle_actions.gd) ---
	_reg_ab(event_core, 3, {"onResidual": Callable(scr, "_boost_self").bind({"spe": 1}, true)}, {}, {}, 28, 2) # :4443
	_reg_ab(event_core, 28, {"onAfterSetStatus": Callable(scr, "_ab28_on_after_set_status")}) # :4849
	_reg_ab(event_core, 54, {"onStart": Callable(scr, "_ab54_on_start"), "onBeforeMove": Callable(scr, "_ab54_on_before_move")}, {"onBeforeMove": 9}) # :5173
	event_core.register_effect("ability_54", {"id": "ability_54", "effect_type": "Condition"})
	_reg_ab(event_core, 61, {"onResidual": Callable(scr, "_ab61_on_residual")}, {}, {}, 5, 3) # :4177
	_reg_ab(event_core, 62, {"onModifyAtk": Callable(scr, "_status_chain_15")}, {"onModifyAtk": 5}) # :1760
	_reg_ab(event_core, 90, {"onDamage": Callable(scr, "_ab90_on_damage")}, {"onDamage": 1}) # :3321
	_reg_ab(event_core, 95, {"onModifySpe": Callable(scr, "_status_chain_15")}) # :3738
	var ab112_mod := Callable(scr, "_ab112_on_mod_stat")
	_reg_ab(event_core, 112, { # :4301
		"onStart": Callable(scr, "_ab112_on_start"), "onResidual": Callable(scr, "_ab112_on_residual"),
		"onModifyAtk": ab112_mod, "onModifySpe": ab112_mod,
	}, {"onModifyAtk": 5}, {}, 28, 2)
	_reg_ab(event_core, 123, {"onResidual": Callable(scr, "_ab123_on_residual")}, {}, {}, 28, 2) # :310
	_reg_ab(event_core, 141, {"onResidual": Callable(scr, "_ab141_on_residual")}, {}, {}, 28, 2) # :2691


# --- Registration & shared helpers ---

static func _reg_ab(ec: Object, aid: int, cbs: Dictionary, priorities: Dictionary = {}, orders: Dictionary = {}, res_ord: int = -1, res_sub: int = -1) -> void:
	var d: Dictionary = {"id": "ability:%d" % aid, "effect_type": "Ability", "callbacks": cbs}
	if not priorities.is_empty(): d["priorities"] = priorities
	if not orders.is_empty(): d["orders"] = orders
	if res_ord >= 0: d["residual_order"] = res_ord
	if res_sub >= 0: d["residual_sub_order"] = res_sub
	ec.register_effect("ability:%d" % aid, d)

static func _noop(_ctx: Dictionary) -> Variant: return EventCoreRef.NO_CHANGE
static func _ret_null(_ctx: Dictionary) -> Variant: return EventCoreRef.NULL

static func _announce_ability(ctx: Dictionary, aid: int) -> Variant:
	(ctx["battle"] as Object).call("emit_event", "ability", {"ability_id": aid}, ctx["target"])
	return EventCoreRef.NO_CHANGE

static func _move_type(ctx: Dictionary) -> String:
	return str((ctx["effect"] as Dictionary).get("type", "")).to_lower() if ctx.get("effect", null) is Dictionary else ""

static func _move_cat(ctx: Dictionary) -> String:
	return str((ctx["effect"] as Dictionary).get("damage_class", "")).to_lower() if ctx.get("effect", null) is Dictionary else ""

static func _foe(pkmn: Object) -> Object:
	# Mirrors sim/side.ts:205-215 (foes filters by hp > 0).
	var s: Variant = pkmn.get("side")
	var fs: Variant = (s as Object).call("foe_side") if s != null else null
	var f: Variant = (fs as Object).call("active_battler") if fs != null else null
	return f as Object if (f is Object and int((f as Object).get("hp")) > 0) else null

static func _has_secondaries(eff: Variant) -> bool:
	return eff is Dictionary and (eff as Dictionary).get("secondaries", null) is Array

static func _is_move_753(eff: Variant) -> bool:
	if not (eff is Dictionary): return false
	var eid: String = str((eff as Dictionary).get("id", ""))
	return eid == "753" or eid == "move:753" or eid == "cond_753"

static func _has_multihit(mv: Dictionary) -> bool:
	var mh: Variant = mv.get("multihit", null)
	return mh != null and not (mh is int and int(mh) == 0)

static func _status_id_from_eff(rv: Variant) -> int:
	if not (rv is Dictionary): return 0
	var sid: String = str((rv as Dictionary).get("id", ""))
	return int(sid.substr(7)) if sid.begins_with("status:") else 0

static func _boost_self(ctx: Dictionary, boost_map: Dictionary, req_active_turns: bool) -> Variant:
	if not req_active_turns or int((ctx["target"] as Object).get("active_turns")) > 0:
		(ctx["battle"] as Object).call("boost", boost_map)
	return EventCoreRef.NO_CHANGE


# --- Status immunity handlers ---

static func _cure_status_update(ctx: Dictionary, statuses: Array) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("status")) in statuses: pkmn.call("cure_status")
	return EventCoreRef.NO_CHANGE

static func _remove_vols_update(ctx: Dictionary, vol_ids: Array) -> Variant:
	var pkmn: Object = ctx["target"]
	var vols: Dictionary = pkmn.get("volatiles")
	for vid in vol_ids:
		if vols.has(vid): pkmn.call("remove_volatile", str(vid))
	return EventCoreRef.NO_CHANGE

static func _block_set_status(ctx: Dictionary, statuses: Array, block_all: bool) -> Variant:
	if not block_all and not (_status_id_from_eff(ctx["relay_var"]) in statuses):
		return EventCoreRef.NO_CHANGE
	if ctx["effect"] is Dictionary and int((ctx["effect"] as Dictionary).get("status", 0)) > 0:
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
	return false

static func _block_vols(ctx: Dictionary, vol_ids: Array, mark_imm: bool, req_grass: bool) -> Variant:
	if req_grass and not bool((ctx["target"] as Object).call("has_type", "grass")):
		return EventCoreRef.NO_CHANGE
	if ctx["relay_var"] is Dictionary and str((ctx["relay_var"] as Dictionary).get("id", "")) in vol_ids:
		if mark_imm: (ctx["battle"] as Object).call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _block_imm_key(ctx: Dictionary, req_key: String) -> Variant:
	return false if str(ctx["relay_var"]) == req_key else EventCoreRef.NO_CHANGE

static func _try_boost_block_ab22(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("id", "")) == "ability:22":
		if ctx["relay_var"] is Dictionary and int((ctx["relay_var"] as Dictionary).get("atk", 0)) != 0:
			(ctx["relay_var"] as Dictionary).erase("atk")
			(ctx["battle"] as Object).call("mark_last_move", "failed", true)
	return EventCoreRef.NO_CHANGE

static func _ab12_on_try_hit(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and int((ctx["effect"] as Dictionary).get("id", 0)) in AB12_BLOCKED_MOVES:
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _ab20_on_hit(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("volatile", (ctx["effect"] as Dictionary).get("volatile_status", ""))) == "confusion":
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
	return EventCoreRef.NO_CHANGE

static func _ab166_on_ally_try_boost(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	if (ctx["source"] != null and tgt == ctx["source"]) or not bool(tgt.call("has_type", "grass")) or not (ctx["relay_var"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	var b: Dictionary = ctx["relay_var"]
	for k in b.keys().duplicate():
		if int(b[k]) < 0: b.erase(k)
	return EventCoreRef.NO_CHANGE

static func _ab166_on_ally_set_status(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	var eff: Variant = ctx["effect"]
	if bool(tgt.call("has_type", "grass")) and src is Object and tgt != src and eff is Dictionary and not (eff as Dictionary).is_empty() and str((eff as Dictionary).get("id", "")) != "cond_281":
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _ab175_on_ally_set_status(ctx: Dictionary) -> Variant:
	return EventCoreRef.NULL if _status_id_from_eff(ctx["relay_var"]) == StatsRef.STATUS_SLP else EventCoreRef.NO_CHANGE


# --- Stat change handlers ---

static func _try_boost_block_drops(ctx: Dictionary, stat_key: String, skip_753: bool) -> Variant:
	if (ctx["source"] != null and ctx["target"] == ctx["source"]) or not (ctx["relay_var"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	var b: Dictionary = ctx["relay_var"]
	var blocked: bool = false
	if stat_key != "":
		if int(b.get(stat_key, 0)) < 0:
			b.erase(stat_key); blocked = true
	else:
		for k in b.keys().duplicate():
			if int(b[k]) < 0: b.erase(k); blocked = true
	if blocked and not _has_secondaries(ctx["effect"]) and not (skip_753 and _is_move_753(ctx["effect"])):
		(ctx["battle"] as Object).call("mark_last_move", "failed", true)
	return EventCoreRef.NO_CHANGE

static func _change_boost_mult(ctx: Dictionary, mult: int) -> Variant:
	if ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("id", "")) == "zpower":
		return EventCoreRef.NO_CHANGE
	if ctx["relay_var"] is Dictionary:
		var b: Dictionary = ctx["relay_var"]
		for k in b.keys(): b[k] = int(b[k]) * mult
	return EventCoreRef.NO_CHANGE

static func _after_each_boost_retaliate(ctx: Dictionary, stat_key: String) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if not (src is Object) or bool(tgt.call("is_ally", src)) or not (ctx["relay_var"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	for v in (ctx["relay_var"] as Dictionary).values():
		if int(v) < 0:
			(ctx["battle"] as Object).call("boost", {stat_key: 2}, tgt, tgt, null, false, true)
			break
	return EventCoreRef.NO_CHANGE

static func _ab240_on_try_boost(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	var eff: Variant = ctx["effect"]
	if not (src is Object) or tgt == src or not (ctx["relay_var"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	if eff is Dictionary and str((eff as Dictionary).get("id", "")) == "ability:240":
		return EventCoreRef.NO_CHANGE
	var b: Dictionary = ctx["relay_var"]
	var t_boosts: Dictionary = tgt.get("boosts")
	var battle: Object = ctx["battle"]
	for bk in b.keys().duplicate():
		var bv: int = int(b[bk])
		if bv < 0 and int(t_boosts.get(bk, 0)) != -6:
			var neg := {str(bk): bv}
			b.erase(bk)
			if int((src as Object).get("hp")) > 0:
				battle.call("boost", neg, src, tgt, null, true)
	return EventCoreRef.NO_CHANGE


# --- Switch-in & switch-out handlers ---

static func _ab22_on_start(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var foe := _foe(pkmn)
	if foe != null:
		var battle: Object = ctx["battle"]
		# data/abilities.ts:2192
		battle.call("emit_event", "ability", {"ability_id": 22}, pkmn)
		if (foe.get("volatiles") as Dictionary).has("cond_164"):
			battle.call("mark_last_move", "immune", true)
		else:
			battle.call("boost", {"atk": -1}, foe, pkmn, null, true)
	return EventCoreRef.NO_CHANGE

static func _ab30_on_switch_out(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("status")) > 0: pkmn.call("clear_status", true)
	return EventCoreRef.NO_CHANGE

static func _ab36_on_start(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var st: Dictionary = ctx["state"]
	var foe := _foe(pkmn)
	st["seek"] = not ((foe != null and int(foe.get("ability_id")) <= 0) or bool(pkmn.call("has_item", 1697)))
	if bool(st["seek"]):
		var ec: Object = ctx["event_core"]
		ec.single_event(ctx["battle"], "Update", ec.get_effect("ability:36"), st, pkmn)
	return EventCoreRef.NO_CHANGE

static func _ab36_on_update(ctx: Dictionary) -> Variant:
	if not bool((ctx["state"] as Dictionary).get("seek", false)): return EventCoreRef.NO_CHANGE
	var pkmn: Object = ctx["target"]
	var foe := _foe(pkmn)
	if foe == null: return EventCoreRef.NO_CHANGE
	var faid: int = int(foe.get("ability_id"))
	if faid <= 0 or AssetDBRef.ability_has_flag(faid, "not_copied_by_ability_36"):
		return EventCoreRef.NO_CHANGE
	var possible: Array = [foe]
	var chosen_idx: int = int((ctx["battle"] as Object).get("rng").sample("ability_36", [0]))
	var chosen: Object = possible[clampi(chosen_idx, 0, possible.size() - 1)]
	pkmn.call("set_ability", int(chosen.get("ability_id")), chosen)
	return EventCoreRef.NO_CHANGE

static func _ab46_on_deduct_pp(ctx: Dictionary) -> Variant:
	return EventCoreRef.NO_CHANGE if (ctx["source"] is Object and bool((ctx["target"] as Object).call("is_ally", ctx["source"]))) else 1

static func _ab88_on_start(ctx: Dictionary) -> Variant:
	var foe := _foe(ctx["target"] as Object)
	if foe == null: return EventCoreRef.NO_CHANGE
	var total_def: int = int(foe.call("get_stat", "def", false, true))
	var total_spd: int = int(foe.call("get_stat", "spd", false, true))
	if total_def > 0 and total_def >= total_spd: (ctx["battle"] as Object).call("boost", {"spa": 1})
	elif total_spd > 0: (ctx["battle"] as Object).call("boost", {"atk": 1})
	return EventCoreRef.NO_CHANGE

static func _ab108_on_start(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var foe := _foe(ctx["target"] as Object)
	if foe == null: return EventCoreRef.NO_CHANGE
	var warn_moves: Array = []
	var warn_bp: int = 1
	for ms in (foe.get("moves") as Array):
		var mid: int = int((ms as Dictionary).get("move_id", 0))
		var mv: Dictionary = battle.call("lookup_move", mid)
		var bp: int = int(mv.get("power", 0))
		var ohko: Variant = mv.get("ohko", null)
		if (ohko is bool and bool(ohko)) or (ohko is String and str(ohko) != ""): bp = 150
		if mid == 68 or mid == 368 or mid == 243: bp = 120
		if bp == 1 or (bp == 0 and str(mv.get("damage_class", "")).to_lower() != "status"): bp = 80
		if bp > warn_bp: warn_moves = [mid]; warn_bp = bp
		elif bp == warn_bp: warn_moves.append(mid)
	if not warn_moves.is_empty():
		var chosen_mid: int = int(battle.get("rng").sample("ability_108", warn_moves))
		# data/abilities.ts:1515
		battle.call("emit_event", "ability", {"ability_id": 108, "move_id": chosen_mid}, ctx["target"])
	return EventCoreRef.NO_CHANGE

static func _ab144_on_switch_out(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var healed: Variant = pkmn.call("heal", float(int(pkmn.get("max_hp"))) / 3.0)
	if (healed is int and int(healed) > 0) or (healed is float and float(healed) > 0.0):
		# data/abilities.ts:3824
		(ctx["battle"] as Object).call("emit_event", "heal", {"hp": int(pkmn.get("hp")), "max_hp": int(pkmn.get("max_hp")), "amount": int(healed), "from": "ability:144", "silent": true}, pkmn)
	return EventCoreRef.NO_CHANGE

static func _ab150_on_switch_in(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var s: Variant = pkmn.get("side")
	var fs: Variant = (s as Object).call("foe_side") if s != null else null
	var foe_act: Variant = (fs as Object).call("active_battler") if fs != null else null
	if foe_act is Object:
		pkmn.call("transform_into", foe_act, ctx["event_core"].get_effect("ability:150"))
	return EventCoreRef.NO_CHANGE

static func _ab251_on_start(ctx: Dictionary) -> Variant:
	var s: Variant = (ctx["target"] as Object).get("side")
	var fs: Variant = (s as Object).call("foe_side") if s != null else null
	for sc in AB251_SCREENS:
		for side_v in [s, fs]:
			if side_v is Object and not ((side_v as Object).call("get_side_condition", sc) as Dictionary).is_empty():
				(side_v as Object).call("remove_side_condition", sc)
	return EventCoreRef.NO_CHANGE


# --- Contact & hit reaction handlers ---

static func _contact_30(ctx: Dictionary, draw_name: String, status_id: int, vol_id: String) -> Variant:
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if src is Object and ctx["effect"] is Dictionary and bool(battle.call("check_move_makes_contact", ctx["effect"], src, tgt)):
		if bool(battle.get("rng").random_chance(draw_name, 3, 10)):
			if status_id > 0: (src as Object).call("try_set_status", status_id, tgt)
			elif vol_id != "": (src as Object).call("add_volatile", vol_id, ctx["effect_holder"])
	return EventCoreRef.NO_CHANGE

static func _ab16_on_after_move_sec(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	if int(tgt.get("hp")) <= 0 or not (ctx["effect"] is Dictionary): return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["effect"]
	var mtype: String = _move_type(ctx)
	if bool(tgt.get("is_active")) and EventCoreRef.effect_type_of(mv) == "Move" and _move_cat(ctx) != "status" and mtype != "" and mtype != "???" and not bool(tgt.call("has_type", mtype)):
		if not bool(tgt.call("set_type", mtype)): return false
	return EventCoreRef.NO_CHANGE

static func _ab19_on_mod_secs(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Array:
		return (ctx["relay_var"] as Array).filter(func(s): return s is Dictionary and (s as Dictionary).get("self", null) != null)
	return EventCoreRef.NO_CHANGE

static func _contact_chip(ctx: Dictionary, divisor: float, require_ko: bool) -> Variant:
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if require_ko and int(tgt.get("hp")) > 0: return EventCoreRef.NO_CHANGE
	if src is Object and ctx["effect"] is Dictionary and bool(battle.call("check_move_makes_contact", ctx["effect"], src, tgt, true)):
		battle.call("damage", float(int((src as Object).get("max_hp"))) / divisor, src, tgt)
	return EventCoreRef.NO_CHANGE

static func _ab27_on_dmg_hit(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if src is Object and ctx["effect"] is Dictionary and bool(battle.call("check_move_makes_contact", ctx["effect"], src, tgt)) and bool((src as Object).call("run_status_immunity", "powder")):
		var r: int = int(battle.get("rng").random_int("ability_27", 0, 99))
		if r < 11: (src as Object).call("try_set_status", StatsRef.STATUS_SLP, tgt)
		elif r < 21: (src as Object).call("try_set_status", StatsRef.STATUS_PAR, tgt)
		elif r < 30: (src as Object).call("try_set_status", StatsRef.STATUS_PSN, tgt)
	return EventCoreRef.NO_CHANGE

static func _ab64_on_src_try_heal(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary:
		var eid: String = str((ctx["effect"] as Dictionary).get("id", ""))
		if eid == "drain" or eid == "cond_73" or eid == "668" or eid == "move:668":
			(ctx["battle"] as Object).call("damage", int(ctx["relay_var"]))
			return 0
	return EventCoreRef.NO_CHANGE

static func _ab83_on_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	if int(tgt.get("hp")) > 0 and ctx["effect"] is Dictionary and EventCoreRef.effect_type_of(ctx["effect"] as Dictionary) == "Move":
		if bool((tgt.call("get_move_hit_data", ctx["effect"]) as Dictionary).get("crit", false)):
			(ctx["battle"] as Object).call("boost", {"atk": 12}, tgt, tgt)
	return EventCoreRef.NO_CHANGE

static func _ab130_on_dmg_hit(ctx: Dictionary) -> Variant:
	var src: Variant = ctx["source"]
	if not (src is Object) or not (ctx["effect"] is Dictionary) or ((src as Object).get("volatiles") as Dictionary).has("cond_50"):
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["effect"]
	if not BattleActionsRef._has_flag(mv, "future_move") and int(mv.get("id", 0)) != 165:
		if bool((ctx["battle"] as Object).get("rng").random_chance("ability_130", 3, 10)):
			(src as Object).call("add_volatile", "cond_50", ctx["effect_holder"])
	return EventCoreRef.NO_CHANGE

static func _ab133_on_dmg_hit(ctx: Dictionary) -> Variant:
	if _move_cat(ctx) == "physical":
		var tgt: Object = ctx["target"]
		(ctx["battle"] as Object).call("boost", {"def": -1, "spe": 2}, tgt, tgt)
	return EventCoreRef.NO_CHANGE

static func _ab143_on_src_dmg_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if not (src is Object) or not (ctx["effect"] is Dictionary) or bool(tgt.call("has_ability", 19)) or bool(tgt.call("has_item", 1701)):
		return EventCoreRef.NO_CHANGE
	var battle: Object = ctx["battle"]
	if bool(battle.call("check_move_makes_contact", ctx["effect"], tgt, src)):
		if bool(battle.get("rng").random_chance("ability_143", 3, 10)):
			tgt.call("try_set_status", StatsRef.STATUS_PSN, src)
	return EventCoreRef.NO_CHANGE

static func _ab152_on_dmg_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if not (src is Object) or not (ctx["effect"] is Dictionary): return EventCoreRef.NO_CHANGE
	var src_aid: int = int((src as Object).get("ability_id"))
	if src_aid == 152 or AssetDBRef.ability_has_flag(src_aid, "cant_suppress"):
		return EventCoreRef.NO_CHANGE
	if bool((ctx["battle"] as Object).call("check_move_makes_contact", ctx["effect"], src, tgt, not bool((src as Object).call("is_ally", tgt)))):
		(src as Object).call("set_ability", 152, tgt)
	return EventCoreRef.NO_CHANGE

static func _hit_type_boost(ctx: Dictionary, req_types: Array, stat_key: String, stages: int) -> Variant:
	if req_types.is_empty() or (_move_type(ctx) in req_types):
		(ctx["battle"] as Object).call("boost", {stat_key: stages})
	return EventCoreRef.NO_CHANGE

static func _ab155_on_after_boost(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("id", "")) == "ability:22":
		if ctx["relay_var"] is Dictionary and int((ctx["relay_var"] as Dictionary).get("atk", 0)) != 0:
			(ctx["battle"] as Object).call("boost", {"spe": 1})
	return EventCoreRef.NO_CHANGE

static func _ab183_on_dmg_hit(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if src is Object and ctx["effect"] is Dictionary and bool(battle.call("check_move_makes_contact", ctx["effect"], src, tgt, true)):
		battle.call("boost", {"spe": -1}, src, tgt, null, true)
	return EventCoreRef.NO_CHANGE

static func _emergency_exit(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	if int(battle.call("can_switch", tgt.get("side"))) <= 0 or bool(tgt.get("force_switch_flag")) or bool(tgt.call("has_switch_flag")):
		return EventCoreRef.NO_CHANGE
	for s in (battle.get("sides") as Array):
		for act in (s.get("active") as Array):
			if act != null: (act as Object).set("switch_flag", false)
	# data/abilities.ts:1244,5489
	battle.call("emit_event", "ability", {"ability_id": int(tgt.get("ability_id"))}, tgt)
	tgt.set("switch_flag", true)
	return EventCoreRef.NO_CHANGE

static func _ab201_on_damage(ctx: Dictionary) -> Variant:
	var eff: Variant = ctx["effect"]
	var src: Variant = ctx["source"]
	var is_mv: bool = eff is Dictionary and EventCoreRef.effect_type_of(eff as Dictionary) == "Move"
	var mv: Dictionary = eff if is_mv else {}
	var has_sf: bool = is_mv and bool(mv.get("has_ability_125_suppress", false)) and src is Object and bool((src as Object).call("has_ability", 125))
	(ctx["state"] as Dictionary)["checked_201"] = not (is_mv and not _has_multihit(mv) and not has_sf)
	return EventCoreRef.NO_CHANGE

static func _ab201_on_try_eat_item(ctx: Dictionary) -> Variant:
	var rv: Variant = ctx["relay_var"]
	var item_id: int = int(rv) if (rv is int or rv is float) else 0
	if rv is Dictionary:
		var raw_id: Variant = (rv as Dictionary).get("id", 0)
		var sid: String = str(raw_id)
		item_id = int(sid.substr(5)) if sid.begins_with("item:") else (int(raw_id) if (raw_id is int or raw_id is float or sid.is_valid_int()) else 0)
	if item_id in AB201_HEAL_ITEM_IDS:
		var st: Dictionary = ctx["state"]
		return bool(st["checked_201"]) if st.has("checked_201") else EventCoreRef.NO_CHANGE
	return true

static func _ab201_on_after_move_sec(ctx: Dictionary) -> Variant:
	(ctx["state"] as Dictionary)["checked_201"] = true
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if not (src is Object) or src == tgt or int(tgt.get("hp")) <= 0 or not (ctx["effect"] is Dictionary):
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["effect"]
	var total_dmg: int = int(mv.get("total_damage", 0))
	if total_dmg <= 0: return EventCoreRef.NO_CHANGE
	var lab: Dictionary = tgt.call("get_last_attacked_by")
	if lab.is_empty(): return EventCoreRef.NO_CHANGE
	var dmg: int = total_dmg if (_has_multihit(mv) and not bool(mv.get("smart_target", false))) else int(lab.get("damage", 0))
	var hp: int = int(tgt.get("hp"))
	var mhp: int = int(tgt.get("max_hp"))
	if hp * 2 <= mhp and (hp + dmg) * 2 > mhp:
		(ctx["battle"] as Object).call("boost", {"spa": 1}, tgt, tgt)
	return EventCoreRef.NO_CHANGE

static func _ab215_on_dmg_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if int(tgt.get("hp")) <= 0 and src is Object and ctx["effect"] is Dictionary:
		var mv: Dictionary = ctx["effect"]
		var dmg: int = int(ctx["relay_var"]) + (0 if bool(mv.get("smart_target", false)) else int(mv.get("total_damage", 0)))
		(ctx["battle"] as Object).call("damage", dmg, src, tgt)
	return EventCoreRef.NO_CHANGE

static func _ab238_on_dmg_hit(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	for p in (battle.call("get_all_active") as Array):
		if p != tgt and not bool((p as Object).get("fainted")):
			battle.call("boost", {"spe": -1}, p, tgt, null, true)
	return EventCoreRef.NO_CHANGE

static func _ab245_on_dmg_hit(ctx: Dictionary) -> Variant:
	((ctx["battle"] as Object).get("field") as Object).call("set_weather", 3)
	return EventCoreRef.NO_CHANGE

static func _ab253_on_dmg_hit(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if src is Object and ctx["effect"] is Dictionary and bool(battle.call("check_move_makes_contact", ctx["effect"], src, tgt)):
		if not ((src as Object).get("volatiles") as Dictionary).has("cond_195"):
			(src as Object).call("add_volatile", "cond_195")
			tgt.call("add_volatile", "cond_195")
	return EventCoreRef.NO_CHANGE

static func _ab254_on_dmg_hit(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if src is Object and ctx["effect"] is Dictionary and bool(battle.call("check_move_makes_contact", ctx["effect"], src, tgt)):
		battle.call("skill_swap", src, tgt)
	return EventCoreRef.NO_CHANGE


# --- KO handlers ---

static func _ko_boost(ctx: Dictionary, stat_key: String) -> Variant:
	if not (ctx["effect"] is Dictionary and EventCoreRef.effect_type_of(ctx["effect"] as Dictionary) == "Move" and ctx["source"] is Object):
		return EventCoreRef.NO_CHANGE
	var src: Object = ctx["source"]
	var key: String = stat_key
	if key == "":
		key = "atk"
		var best_val: int = 0
		for sk in CORE_STATS:
			var sv: int = int(src.call("get_stat", sk, true, true))
			if sv > best_val: key = sk; best_val = sv
	(ctx["battle"] as Object).call("boost", {key: int(ctx["relay_var"])}, src)
	return EventCoreRef.NO_CHANGE

static func _ab220_on_any_faint(ctx: Dictionary) -> Variant:
	(ctx["battle"] as Object).call("boost", {"spa": 1}, ctx["effect_holder"])
	return EventCoreRef.NO_CHANGE


# --- End of turn, status-powered & after-move handlers ---

static func _ab28_on_after_set_status(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if not (src is Object) or src == tgt: return EventCoreRef.NO_CHANGE
	if ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("id", "")) == "cond_390":
		return EventCoreRef.NO_CHANGE
	var st_id: int = _status_id_from_eff(ctx["relay_var"])
	if st_id <= 0 or st_id == StatsRef.STATUS_SLP or st_id == StatsRef.STATUS_FRZ:
		return EventCoreRef.NO_CHANGE
	(src as Object).call("try_set_status", st_id, tgt, {"status": st_id, "id": "ability:28"})
	return EventCoreRef.NO_CHANGE

static func _ab54_on_start(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	pkmn.call("remove_volatile", "ability_54")
	var mtr: Variant = pkmn.get("move_this_turn_result")
	var has_mtr: bool = mtr != null and not (mtr is String and str(mtr) == EventCoreRef.NO_CHANGE)
	var q: Object = (ctx["battle"] as Object).get("queue")
	var no_will_move: bool = q == null or (q.call("will_move", pkmn) as Dictionary).is_empty()
	if int(pkmn.get("active_turns")) > 0 and (has_mtr or no_will_move):
		pkmn.call("add_volatile", "ability_54")
	return EventCoreRef.NO_CHANGE

static func _ab54_on_before_move(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if bool(pkmn.call("remove_volatile", "ability_54")):
		(ctx["battle"] as Object).call("record_action", {"side": int((pkmn.get("side") as Object).get("id")), "kind": "cant", "volatile": "ability_54"})
		return false
	pkmn.call("add_volatile", "ability_54")
	return EventCoreRef.NO_CHANGE

static func _ab61_on_residual(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("hp")) > 0 and int(pkmn.get("status")) > 0 and bool((ctx["battle"] as Object).get("rng").random_chance("ability_61", 33, 100)):
		pkmn.call("cure_status")
	return EventCoreRef.NO_CHANGE

static func _status_chain_15(ctx: Dictionary) -> Variant:
	if int((ctx["target"] as Object).get("status")) > 0:
		ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	return EventCoreRef.NO_CHANGE

static func _ab90_on_damage(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary:
		var eid: String = str((ctx["effect"] as Dictionary).get("id", ""))
		if eid == "status:%d" % StatsRef.STATUS_PSN or eid == "status:%d" % StatsRef.STATUS_TOX:
			(ctx["battle"] as Object).call("heal", float(int((ctx["target"] as Object).get("max_hp"))) / 8.0)
			return false
	return EventCoreRef.NO_CHANGE

static func _ab112_on_start(ctx: Dictionary) -> Variant:
	(ctx["state"] as Dictionary)["counter"] = 5
	return EventCoreRef.NO_CHANGE

static func _ab112_on_residual(ctx: Dictionary) -> Variant:
	var st: Dictionary = ctx["state"]
	if int((ctx["target"] as Object).get("active_turns")) > 0 and int(st.get("counter", 0)) > 0:
		st["counter"] = int(st["counter"]) - 1
		if int(st["counter"]) <= 0: st.erase("counter")
	return EventCoreRef.NO_CHANGE

static func _ab112_on_mod_stat(ctx: Dictionary) -> Variant:
	if int((ctx["state"] as Dictionary).get("counter", 0)) > 0:
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE

static func _ab123_on_residual(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("hp")) <= 0: return EventCoreRef.NO_CHANGE
	var foe := _foe(pkmn)
	if foe != null and (int(foe.get("status")) == StatsRef.STATUS_SLP or bool(foe.call("has_ability", 213))):
		(ctx["battle"] as Object).call("damage", float(int(foe.get("max_hp"))) / 8.0, foe, pkmn)
	return EventCoreRef.NO_CHANGE

static func _ab141_on_residual(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var boosts: Dictionary = pkmn.get("boosts")
	var rng: Object = battle.get("rng")
	var b: Dictionary = {}
	var up: Array = []
	for sk in CORE_STATS:
		if int(boosts.get(sk, 0)) < 6: up.append(sk)
	var stat_plus: String = str(rng.sample("ability_141", up)) if not up.is_empty() else ""
	if stat_plus != "": b[stat_plus] = 2
	var dn: Array = []
	for sk in CORE_STATS:
		if int(boosts.get(sk, 0)) > -6 and sk != stat_plus: dn.append(sk)
	var stat_minus: String = str(rng.sample("ability_141", dn)) if not dn.is_empty() else ""
	if stat_minus != "": b[stat_minus] = -1
	battle.call("boost", b, pkmn, pkmn)
	return EventCoreRef.NO_CHANGE
