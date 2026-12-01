# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch C2 doubles-only moves in singles (25) and moves 827-850 (24)
# (Item 110 / Slice 6b, 49 moves) translated from pokemon-showdown@0.11.11
# data/moves.ts and data/mods/gen8/moves.ts (#502 onPrepareHit omitted per :2-6):
#   Doubles-only (25): 266, 270, 336, 464, 469, 476, 496, 501, 502, 518, 519, 520,
#                      561, 578, 597, 602, 603, 606, 607, 621, 671, 674, 676, 791, 811
#   Moves 827-850 (24): 827..850
# Pure metadata moves handled by run_move_effects + battle_move_meta_gen8.json (18):
#   Doubles-only (5): #336, #597, #607, #791, #811
#   827-850 (13):     #828, #831, #832, #833 (locked_move), #834, #835 (recoil in
#                     battle_actions.gd), #836, #837, #838, #840, #841, #842, #843
# Side guard conditions cond_469, cond_501, cond_561, cond_578 live in side_conditions.gd.
# Doubles-only redirect/combo side conditions and Z/Max branches are omitted with line refs.

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")

const WEATHER_HEAVY_RAIN: int = 7
const M464_SPECIES_DEX: int = 491
const M621_FORM_PID: int = 10086
const M827_STATUSES: Array[int] = [StatsRef.STATUS_PSN, StatsRef.STATUS_PAR, StatsRef.STATUS_SLP]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/effects/moves_batch_c2.gd") as GDScript

	# --- Doubles-only in singles (20 scripted/condition + 5 metadata-only = 25) ---
	# #266 (:6040-6075) & #476 (:14593-14627): fail in singles; redirect conds omitted
	for mid in [266, 476]:
		_reg_move(event_core, mid, {"onTry": Callable(scr, "_on_try_requires_doubles")})
		_reg_cond(event_core, "cond_%d" % mid, {}, {"duration": 1})

	# #270 (:8576-8609): adjacentAlly fails in singles; cond_270 kept for completeness
	_reg_move(event_core, 270, {"onTryHit": Callable(scr, "_m270_on_try_hit")})
	_reg_cond(event_core, "cond_270", {
		"onStart": Callable(scr, "_cond270_on_start"),
		"onRestart": Callable(scr, "_cond270_on_restart"),
		"onBasePower": Callable(scr, "_cond270_on_base_power"),
	}, {"duration": 1, "priorities": {"onBasePower": 10}})

	# #464 (:3356-3378, gen8:111-115): species #491 gate (bounced bypasses)
	_reg_move(event_core, 464, {"onTry": Callable(scr, "_m464_on_try")})

	# Four side guards: #469 (:20802-20845), #501 (:14484-14526), #561 (:10986-11029), #578 (:3143-3173)
	# Side conditions cond_469/cond_501/cond_561/cond_578 are registered in side_conditions.gd.
	for mid in [469, 501]:
		_reg_move(event_core, mid, {
			"onTry": Callable(scr, "_on_try_guard").bind(false),
			"onHitSide": Callable(scr, "_on_hit_side_add_stall"),
		})
	_reg_move(event_core, 561, {"onTry": Callable(scr, "_on_try_guard").bind(true)})
	_reg_move(event_core, 578, {"onTry": Callable(scr, "_on_try_guard").bind(false)})

	# #496 (:15493-15521): prioritizes any queued #496 (doubles BP even in singles)
	_reg_move(event_core, 496, {
		"basePowerCallback": Callable(scr, "_m496_bp_callback"),
		"onTry": Callable(scr, "_m496_on_try"),
	})

	# #502 (:302-358; Gen 8 data/mods/gen8/moves.ts:2-6 removes onPrepareHit)
	_reg_move(event_core, 502, {"onHit": Callable(scr, "_m502_on_hit")})

	# Elemental combos: #518 (:20512-20582), #519 (:5380-5442), #520 (:7579-7639)
	# Doubles-only combo side conditions (:20558-20578, :5423-5438, :7622-7635) omitted.
	for pair in [[518, [519, 520]], [519, [518, 520]], [520, [518, 519]]]:
		var mid: int = int(pair[0])
		var partners: Array = pair[1]
		_reg_move(event_core, mid, {
			"basePowerCallback": Callable(scr, "_combo_bp_callback").bind(partners),
			"onPrepareHit": Callable(scr, "_combo_on_prepare_hit").bind(partners),
			"onModifyMove": Callable(scr, "_combo_on_modify_move").bind(mid),
		})

	# #602 (:10829-10855) & #674 (:6479-6505, gen8:178-181): abilities #57/#58 side boost
	_reg_move(event_core, 602, {"onHitSide": Callable(scr, "_on_hit_side_ab_boost").bind({"def": 1, "spd": 1})})
	_reg_move(event_core, 674, {"onHitSide": Callable(scr, "_on_hit_side_ab_boost").bind({"atk": 1, "spa": 1})})

	# #603 (:8106-8122) & #606 (:2247-2263, gen8:55-58): no-op activation moves
	for mid in [603, 606]:
		_reg_move(event_core, mid, {"onTryHit": Callable(scr, "_noop_on_try_hit")})

	# #621 (:9163-9195, gen8:351-355): form pokemon_id 10086 gate
	_reg_move(event_core, 621, {"onTry": Callable(scr, "_m621_on_try")})

	# #671 (:17757-17789): fails in onTryHit in singles; redirect handler omitted
	_reg_move(event_core, 671, {"onTryHit": Callable(scr, "_m671_on_try_hit")})
	_reg_cond(event_core, "cond_671", {}, {"duration": 1, "no_copy": true})

	# #676 (:13565-13597): ally-heal branches kept verbatim; hits foe normally in singles
	_reg_move(event_core, 676, {
		"onTryMove": Callable(scr, "_m676_on_try_move"),
		"onTryHit": Callable(scr, "_m676_on_try_hit"),
		"onHit": Callable(scr, "_m676_on_hit"),
	})

	# --- Moves 827-850 (11 scripted/condition + 13 metadata-only = 24) ---
	# #827 (:3630-3648): 50% secondary sampling psn/par/slp via DRAW_MOVE_827
	_reg_move(event_core, 827, {}, {"secondary_on_hit": Callable(scr, "_m827_sec_on_hit")})

	# #829 (:13723-13761): cond_829 Atk/Def stored-stat swap (mirrors cond_379 with onCopy)
	var swap_atk_def := Callable(scr, "_cond829_swap_atk_def")
	_reg_cond(event_core, "cond_829", {
		"onStart": swap_atk_def,
		"onCopy": swap_atk_def,
		"onEnd": swap_atk_def,
		"onRestart": Callable(scr, "_cond829_on_restart"),
	})

	# #830 (:18063-18089 -> cond_446) & #845 (:2220-2246 -> cond_191): foe-side hazard on hit
	for pair in [[830, "cond_446"], [845, "cond_191"]]:
		var set_hz := Callable(scr, "_on_after_hit_set_foe_hazard").bind(str(pair[1]))
		_reg_move(event_core, int(pair[0]), {"onAfterHit": set_hz, "onAfterSubDamage": set_hz})

	# #839 (:1038-1058): x2 onBasePower vs psn/tox target
	_reg_move(event_core, 839, {"onBasePower": Callable(scr, "_m839_on_base_power")})

	# #844 (:9546-9565): x2 basePowerCallback vs any status or ability #213 target
	_reg_move(event_core, 844, {"basePowerCallback": Callable(scr, "_m844_bp_callback")})

	# #846 (:1468-1490), #847 (:20846-20866), #848 (:15673-15693): never miss in rain
	for mid in [846, 847, 848]:
		_reg_move(event_core, mid, {"onModifyMove": Callable(scr, "_on_modify_rain_acc")})

	# #849 (:10550-10565) & #850 (:18923-18938): heal/boost + cure status
	_reg_move(event_core, 849, {"onHit": Callable(scr, "_m849_on_hit")})
	_reg_move(event_core, 850, {"onHit": Callable(scr, "_m850_on_hit")})


# --- Registration & shared helpers ---

static func _reg_move(ec: Object, mid: int, cbs: Dictionary, extra: Dictionary = {}) -> void:
	var d: Dictionary = {"id": mid, "effect_type": "Move", "callbacks": cbs}
	for k in extra.keys():
		d[k] = extra[k]
	ec.register_effect("move:%d" % mid, d)


static func _reg_cond(ec: Object, ckey: String, cbs: Dictionary, opts: Dictionary = {}) -> void:
	var d: Dictionary = {"id": ckey, "effect_type": "Condition", "callbacks": cbs}
	for k in opts.keys():
		d[k] = opts[k]
	ec.register_effect(ckey, d)


static func _source_effect_move_id(move: Dictionary) -> int:
	var se: Variant = move.get("source_effect", null)
	if se is int or se is float:
		return int(se)
	if se is String and (se as String).is_valid_int():
		return int(se)
	return 0


static func _is_truthy_heal(res: Variant) -> bool:
	return (res is int and int(res) > 0) or (res is float and float(res) > 0.0) or (res is bool and bool(res))


# --- Doubles-only move handlers ---

static func _on_try_requires_doubles(ctx: Dictionary) -> Variant:
	# #266 (:6050-6052) & #476 (:14603-14605)
	return int((ctx["battle"] as Object).get("active_per_half")) > 1


static func _m270_on_try_hit(ctx: Dictionary) -> Variant:
	# #270 (:8586-8588)
	var tgt: Object = ctx["target"]
	var q: Object = (ctx["battle"] as Object).get("queue")
	if not bool(tgt.get("newly_switched")) and (q == null or (q.call("will_move", tgt) as Dictionary).is_empty()):
		return false
	return EventCoreRef.NO_CHANGE


static func _cond270_on_start(ctx: Dictionary) -> Variant:
	(ctx["state"] as Dictionary)["multiplier"] = 1.5
	return EventCoreRef.NO_CHANGE


static func _cond270_on_restart(ctx: Dictionary) -> Variant:
	var st: Dictionary = ctx["state"]
	st["multiplier"] = float(st.get("multiplier", 1.5)) * 1.5
	return EventCoreRef.NO_CHANGE


static func _cond270_on_base_power(ctx: Dictionary) -> Variant:
	ctx["event_core"].chain_modify(ctx["battle"], float((ctx["state"] as Dictionary).get("multiplier", 1.5)))
	return EventCoreRef.NO_CHANGE


static func _m464_on_try(ctx: Dictionary) -> Variant:
	# #464 (data/moves.ts:3366-3373)
	var src: Object = ctx["target"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	# data/moves.ts:3367 source.species.baseSpecies (#491) -> species_dex
	if int(src.get("species_dex")) == M464_SPECIES_DEX or bool(move.get("has_bounced", false)):
		return EventCoreRef.NO_CHANGE
	(ctx["battle"] as Object).call("mark_last_move", "failed", true)
	return EventCoreRef.NULL


static func _on_try_guard(ctx: Dictionary, first_turn_only: bool) -> Variant:
	# #469 (:20812-20814), #501 (:14494-14496), #561 (:10998-11004), #578 (:3154-3156)
	if first_turn_only and int((ctx["target"] as Object).get("active_move_actions")) > 1:
		return false
	var q: Object = (ctx["battle"] as Object).get("queue")
	return q != null and not (q.call("will_act") as Dictionary).is_empty()


static func _on_hit_side_add_stall(ctx: Dictionary) -> Variant:
	# #469 (:20815-20817) & #501 (:14497-14499)
	(ctx["source"] as Object).call("add_volatile", "stall")
	return EventCoreRef.NO_CHANGE


static func _m496_bp_callback(_battle: Object, _source: Object, _target: Object, move: Dictionary) -> int:
	# #496 (data/moves.ts:15497-15503)
	var bp: int = int(move.get("power", 60))
	return (bp * 2) if _source_effect_move_id(move) == 496 else bp


static func _m496_on_try(ctx: Dictionary) -> Variant:
	# #496 (data/moves.ts:15509-15517; Z/Max checks omitted)
	var q: Object = (ctx["battle"] as Object).get("queue")
	if q == null:
		return EventCoreRef.NO_CHANGE
	for act in (q.get("list") as Array):
		if not (act is Dictionary):
			continue
		var ad: Dictionary = act
		if str(ad.get("choice", "")) != "move" or ad.get("pokemon", null) == null or not (ad.get("move", null) is Dictionary):
			continue
		if int((ad["move"] as Dictionary).get("id", 0)) == 496:
			q.call("prioritize_action", ad, ctx["effect"])
			return EventCoreRef.NO_CHANGE
	return EventCoreRef.NO_CHANGE


static func _m502_on_hit(ctx: Dictionary) -> Variant:
	# #502 (data/moves.ts:314-331; Gen 8 data/mods/gen8/moves.ts:2-6 removes onPrepareHit)
	var battle: Object = ctx["battle"]
	if int(battle.get("active_per_half")) <= 1:
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NOT_FAIL
	return EventCoreRef.NO_CHANGE


static func _combo_bp_callback(_battle: Object, _source: Object, _target: Object, move: Dictionary, partner_ids: Array) -> int:
	# #518 (:20516-20522), #519 (:5384-5390), #520 (:7583-7589)
	return 150 if _source_effect_move_id(move) in partner_ids else int(move.get("power", 80))


static func _combo_on_prepare_hit(ctx: Dictionary, partner_ids: Array) -> Variant:
	# #518 (:20528-20545), #519 (:5396-5410), #520 (:7595-7609); Z/Max checks omitted
	var src: Object = ctx["source"]
	var q: Object = (ctx["battle"] as Object).get("queue")
	if q == null or src == null:
		return EventCoreRef.NO_CHANGE
	for act in (q.get("list") as Array):
		if not (act is Dictionary):
			continue
		var ad: Dictionary = act
		if str(ad.get("choice", "")) != "move":
			continue
		var omv: Variant = ad.get("move", null)
		var ousr: Variant = ad.get("pokemon", null)
		if not (omv is Dictionary) or not (ousr is Object):
			continue
		var u: Object = ousr
		if not bool(u.get("is_active")) or bool(u.get("fainted")):
			continue
		if bool(u.call("is_ally", src)) and int((omv as Dictionary).get("id", 0)) in partner_ids:
			q.call("prioritize_action", ad, ctx["effect"])
			return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE


static func _combo_on_modify_move(ctx: Dictionary, own_id: int) -> Variant:
	# #518 (:20546-20557), #519 (:5411-5422), #520 (:7610-7621)
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var se_id: int = _source_effect_move_id(move)
	if se_id <= 0 or se_id == own_id or se_id not in [518, 519, 520]:
		return EventCoreRef.NO_CHANGE
	var pair_sum: int = own_id + se_id
	if pair_sum == 518 + 520:
		move["type"] = "grass"
		move["force_stab"] = true
		move["side_condition"] = "cond_520"
	elif pair_sum == 518 + 519:
		move["type"] = "water"
		move["force_stab"] = true
		move["self"] = {"side_condition": "cond_518"}
	elif pair_sum == 519 + 520:
		move["type"] = "fire"
		move["force_stab"] = true
		move["side_condition"] = "cond_519"
	return EventCoreRef.NO_CHANGE


static func _on_hit_side_ab_boost(ctx: Dictionary, boosts: Dictionary) -> Variant:
	# #602 (:10838-10850) & #674 (:6489-6500); abilities #57/#58 preserved; Max check omitted
	var battle: Object = ctx["battle"]
	var side: Object = ctx["target"]
	var src: Object = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var targets: Array = []
	if side != null:
		for ally in (side.get("active") as Array):
			if ally is Object and not bool((ally as Object).get("fainted")):
				var a: Object = ally
				if bool(a.call("has_ability", 57)) or bool(a.call("has_ability", 58)):
					targets.append(a)
	if targets.is_empty():
		return false
	var did_something: bool = false
	for t in targets:
		var b_res: Variant = battle.call("boost", boosts, t, src, move, false, true)
		did_something = (b_res is bool and bool(b_res)) or did_something
	return did_something


static func _noop_on_try_hit(_ctx: Dictionary) -> Variant:
	# #603 (:8115-8117) & #606 (:2256-2258)
	return EventCoreRef.NO_CHANGE


static func _m621_on_try(ctx: Dictionary) -> Variant:
	# #621 (data/moves.ts:9173-9186)
	var src: Object = ctx["target"]
	# data/moves.ts:9174 source.species.name (10086) -> pokemon_id
	if int(src.get("pokemon_id")) == M621_FORM_PID:
		return EventCoreRef.NO_CHANGE
	(ctx["battle"] as Object).call("mark_last_move", "failed", true)
	return EventCoreRef.NULL


static func _m671_on_try_hit(ctx: Dictionary) -> Variant:
	# #671 (data/moves.ts:17768-17770)
	if int((ctx["battle"] as Object).get("active_per_half")) == 1:
		return false
	return EventCoreRef.NO_CHANGE


static func _m676_on_try_move(ctx: Dictionary) -> Variant:
	# #676 (data/moves.ts:13580-13586)
	var src: Object = ctx["target"]
	var tgt: Variant = ctx["source"]
	if tgt is Object and bool(src.call("is_ally", tgt)) and (src.get("volatiles") as Dictionary).has("cond_377"):
		(ctx["battle"] as Object).call("record_action", {
			"side": int((src.get("side") as Object).get("id")),
			"kind": "cant",
			"volatile": "cond_377",
		})
		return false
	return EventCoreRef.NO_CHANGE


static func _m676_on_try_hit(ctx: Dictionary) -> Variant:
	# #676 (data/moves.ts:13574-13579)
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if bool(src.call("is_ally", tgt)):
		move["power"] = 0
		move["infiltrates"] = true
	return EventCoreRef.NO_CHANGE


static func _m676_on_hit(ctx: Dictionary) -> Variant:
	# #676 (data/moves.ts:13588-13593)
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	if bool(src.call("is_ally", tgt)):
		var amt: int = int(floor(float(int(tgt.get("max_hp"))) * 0.5))
		var h_res: Variant = (ctx["battle"] as Object).call("heal", amt, tgt, src, ctx["effect"])
		if not _is_truthy_heal(h_res):
			return EventCoreRef.NOT_FAIL
	return EventCoreRef.NO_CHANGE


# --- Moves 827-850 handlers ---

static func _m827_sec_on_hit(ctx: Dictionary) -> Variant:
	# #827 (data/moves.ts:3641-3644)
	var idx: int = int((ctx["battle"] as Object).get("rng").random_int(BattleRandomRef.DRAW_MOVE_827, 0, 2))
	(ctx["target"] as Object).call("try_set_status", M827_STATUSES[idx], ctx["source"])
	return EventCoreRef.NO_CHANGE


static func _cond829_swap_atk_def(ctx: Dictionary) -> Variant:
	# #829 (data/moves.ts:13735-13754)
	var ss: Dictionary = (ctx["target"] as Object).get("stored_stats")
	var tmp: int = int(ss.get("atk", 1))
	ss["atk"] = int(ss.get("def", 1))
	ss["def"] = tmp
	return EventCoreRef.NO_CHANGE


static func _cond829_on_restart(ctx: Dictionary) -> Variant:
	# #829 (data/moves.ts:13755-13757)
	(ctx["target"] as Object).call("remove_volatile", "cond_829")
	return EventCoreRef.NO_CHANGE


static func _on_after_hit_set_foe_hazard(ctx: Dictionary, cond_id: String) -> Variant:
	# #830 (:18072-18085 -> cond_446) & #845 (:2229-2242 -> cond_191); ability #125 branch preserved
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var src: Variant = ctx["source"]
	if bool(move.get("has_ability_125_suppress", false)) or not (src is Object) or int((src as Object).get("hp")) <= 0:
		return EventCoreRef.NO_CHANGE
	var s_side: Variant = (src as Object).get("side")
	var f_side: Variant = (s_side as Object).call("foe_side") if s_side is Object else null
	if f_side is Object:
		(f_side as Object).call("add_side_condition", cond_id)
	return EventCoreRef.NO_CHANGE


static func _m839_on_base_power(ctx: Dictionary) -> Variant:
	# #839 (data/moves.ts:1047-1051)
	var tgt: Variant = ctx["source"]
	if tgt is Object and int((tgt as Object).get("status")) in [StatsRef.STATUS_PSN, StatsRef.STATUS_TOX]:
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE


static func _m844_bp_callback(_battle: Object, _source: Object, target: Object, move: Dictionary) -> int:
	# #844 (data/moves.ts:9550-9553; ability #213 branch preserved)
	var bp: int = int(move.get("power", 60))
	return (bp * 2) if (int(target.get("status")) > 0 or bool(target.call("has_ability", 213))) else bp


static func _on_modify_rain_acc(ctx: Dictionary) -> Variant:
	# #846 (:1477-1481), #847 (:20855-20859), #848 (:15682-15686)
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var tgt: Variant = ctx["source"]
	if tgt is Object and int((tgt as Object).call("effective_weather")) in [FieldStateRef.WEATHER_RAIN, WEATHER_HEAVY_RAIN]:
		move["accuracy"] = true
	return EventCoreRef.NO_CHANGE


static func _m849_on_hit(ctx: Dictionary) -> Variant:
	# #849 (data/moves.ts:10559-10562)
	var pkmn: Object = ctx["target"]
	var amt: int = EventCoreRef.modify(int(pkmn.get("max_hp")), 0.25)
	var healed: bool = _is_truthy_heal((ctx["battle"] as Object).call("heal", amt, pkmn, ctx["source"], ctx["effect"]))
	var cured: bool = bool(pkmn.call("cure_status"))
	return cured or healed


static func _m850_on_hit(ctx: Dictionary) -> Variant:
	# #850 (data/moves.ts:18932-18935)
	var pkmn: Object = ctx["target"]
	var b_res: Variant = (ctx["battle"] as Object).call("boost", {"spa": 1, "spd": 1}, pkmn, ctx["source"], ctx["effect"])
	var boosted: bool = b_res is bool and bool(b_res)
	var cured: bool = bool(pkmn.call("cure_status"))
	return cured or boosted
