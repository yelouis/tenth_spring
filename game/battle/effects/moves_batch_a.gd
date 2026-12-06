# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch A scripted moves (Item 104 / Slice 4, 112 moves) translated from
# pokemon-showdown@0.11.11 data/moves.ts and data/mods/gen8/moves.ts.
# 13 of the 112 (recharge: #63,#307,#308,#338,#416,#439,#459,#711,#794,#795;
# locked rampage: #37,#80,#200) have zero callbacks and use self.volatile metadata.
# Doubles-only & Z/Max branches are omitted with Showdown line references.

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const AIR_HIT_MOVES: Array[int] = [16, 239, 327, 87, 542, 479, 614]
const AIR_DOUBLE_MOVES: Array[int] = [16, 239]
const GROUND_HIT_MOVES: Array[int] = [89, 222]
const WATER_HIT_MOVES: Array[int] = [57, 250]
const SPEED_RATIO_BP: Array[int] = [40, 60, 80, 120, 150]
const SCREEN_CONDS: Array[String] = ["cond_115", "cond_113", "cond_694"]
const CHARGE_PLAIN_IDS: Array[int] = [13, 143, 553, 554, 601]
const MAG_THRESHOLDS: Array[int] = [5, 15, 35, 65, 85, 95, 100]
const MAG_POWERS: Array[int] = [10, 30, 50, 70, 90, 110, 150]
const WEATHER_HARSH_SUN: int = 6
const WEATHER_HEAVY_RAIN: int = 7


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/effects/moves_batch_a.gd") as GDScript

	# --- Power from the battle (49) ---
	# Max-form onTryHit on #67/:10474, #447/:7567, #484/:8564, #535/:8507 omitted (Decision 36).
	for pair in [
		[67, "w_band"], [447, "w_band"], [484, "w_ratio"], [535, "w_ratio"],
		[175, "hp_band"], [179, "hp_band"], [284, "user_hp"], [323, "user_hp"], [820, "user_hp"],
		[378, "target_hp"], [462, "target_hp"], [360, "spe_inv"], [486, "spe_fwd"],
		[386, "tgt_boosts"], [500, "usr_boosts"], [681, "usr_boosts"],
		[216, "hap_fwd"], [732, "hap_fwd"], [741, "hap_fwd"], [218, "hap_inv"],
		[279, "dmg_by"], [419, "dmg_by"], [371, "moved_after"], [754, "moved_before"], [755, "moved_before"],
		[372, "hurt"], [376, "pp"], [512, "no_item"], [594, "m594"], [707, "prev_fail"],
	]:
		_reg_move(event_core, int(pair[0]), {"basePowerCallback": Callable(scr, "_bp_calc").bind(str(pair[1]))})
	_reg_move(event_core, 167, {"basePowerCallback": Callable(scr, "_bp_hit_step").bind(10)}, {"multiaccuracy": true})
	_reg_move(event_core, 813, {"basePowerCallback": Callable(scr, "_bp_hit_step").bind(20)}, {"multiaccuracy": true})
	_reg_move(event_core, 265, {"basePowerCallback": Callable(scr, "_bp_target_status").bind(StatsRef.STATUS_PAR, false), "onHit": Callable(scr, "_on_hit_cure_status").bind(StatsRef.STATUS_PAR)})
	_reg_move(event_core, 358, {"basePowerCallback": Callable(scr, "_bp_target_status").bind(StatsRef.STATUS_SLP, true), "onHit": Callable(scr, "_on_hit_cure_status").bind(StatsRef.STATUS_SLP)})
	_reg_move(event_core, 506, {"basePowerCallback": Callable(scr, "_bp_target_status").bind(-1, true)})
	for mid in [76, 669]:
		_reg_move(event_core, mid, {"onTryMove": Callable(scr, "_on_try_move_charge").bind(mid, "sun", {}), "onBasePower": Callable(scr, "_on_bp_weak_weather")})
	for pair in [[263, "m263"], [362, "m362"], [474, "m474"], [514, "m514"], [558, "m558"], [559, "m559"], [808, "m808"]]:
		_reg_move(event_core, int(pair[0]), {"onBasePower": Callable(scr, "_on_bp_double").bind(str(pair[1]))})
	_reg_move(event_core, 251, {"onModifyMove": Callable(scr, "_m251_on_modify_move"), "basePowerCallback": Callable(scr, "_m251_base_power")})
	for mid in [205, 301]:
		_reg_escalating(event_core, scr, mid)
	_reg_move(event_core, 210, {"basePowerCallback": Callable(scr, "_m210_base_power")})
	event_core.register_effect("cond_210", {"id": "cond_210", "effect_type": "Condition", "duration": 2, "callbacks": {"onStart": Callable(scr, "_cond_init").bind({"multiplier": 1}), "onRestart": Callable(scr, "_cond210_on_restart")}})
	_reg_move(event_core, 228, {"basePowerCallback": Callable(scr, "_m228_base_power"), "beforeTurnCallback": Callable(scr, "_m228_before_turn"), "onModifyMove": Callable(scr, "_m228_on_modify_move")})
	event_core.register_effect("cond_228", {"id": "cond_228", "effect_type": "Condition", "duration": 1, "callbacks": {"onFoeBeforeSwitchOut": Callable(scr, "_cond228_on_foe_before_switch_out")}})

	# --- Two-turn (14) ---
	for mid in CHARGE_PLAIN_IDS:
		_reg_move(event_core, mid, {"onTryMove": Callable(scr, "_on_try_move_charge").bind(mid, "plain", {})})
	_reg_move(event_core, 130, {"onTryMove": Callable(scr, "_on_try_move_charge").bind(130, "boost", {"def": 1})})
	_reg_move(event_core, 800, {"onTryMove": Callable(scr, "_on_try_move_charge").bind(800, "boost", {"spa": 1})})
	# Semi-invulnerable: #19 (Gen 8 doubles hint gen8/moves.ts:157-162 omitted), #91, #291, #340, #467, #566
	_reg_semi_invuln(event_core, scr, 19, "plain", AIR_HIT_MOVES, AIR_DOUBLE_MOVES, false, false)
	_reg_semi_invuln(event_core, scr, 340, "plain", AIR_HIT_MOVES, AIR_DOUBLE_MOVES, true, false)
	_reg_semi_invuln(event_core, scr, 91, "plain", GROUND_HIT_MOVES, GROUND_HIT_MOVES, false, true)
	_reg_semi_invuln(event_core, scr, 291, "form_845", WATER_HIT_MOVES, WATER_HIT_MOVES, false, true)
	_reg_semi_invuln(event_core, scr, 467, "plain", [], [], false, false)
	_reg_semi_invuln(event_core, scr, 566, "plain", [], [], false, false)
	_reg_move(event_core, 507, {"onModifyMove": Callable(scr, "_m507_on_modify_move"), "onMoveFail": Callable(scr, "_m507_on_move_fail"), "onTry": Callable(scr, "_on_try_gate").bind("m507"), "onTryHit": Callable(scr, "_m507_on_try_hit")})
	event_core.register_effect("cond_507", {
		"id": "cond_507", "effect_type": "Condition", "duration": 2,
		"priorities": {"onFoeTrapPokemon": -15, "onFoeBeforeMove": 12, "onRedirectTarget": 99},
		"callbacks": {
			"onAnyDragOut": Callable(scr, "_cond507_on_any_drag_out"), "onFoeTrapPokemon": Callable(scr, "_cond507_on_foe_trap"),
			"onFoeBeforeMove": Callable(scr, "_cond507_on_foe_before_move"), "onRedirectTarget": Callable(scr, "_cond507_on_redirect"),
			"onAnyInvulnerability": Callable(scr, "_cond507_on_any_invuln"), "onAnyBasePower": Callable(scr, "_cond507_on_any_bp"),
		},
	})

	# --- Fixed or reflected damage (8) ---
	_reg_reflect_counter(event_core, scr, 68, "physical")
	_reg_reflect_counter(event_core, scr, 243, "special")
	_reg_move(event_core, 368, {"damageCallback": Callable(scr, "_dmg_calc").bind("m368"), "onTry": Callable(scr, "_on_try_gate").bind("m368"), "onModifyTarget": Callable(scr, "_m368_on_modify_target")})
	for pair in [[149, "m149"], [162, "half_hp"], [717, "half_hp"], [515, "m515"]]:
		_reg_move(event_core, int(pair[0]), {"damageCallback": Callable(scr, "_dmg_calc").bind(str(pair[1]))})
	_reg_move(event_core, 283, {"damageCallback": Callable(scr, "_dmg_calc").bind("m283"), "onTryImmunity": Callable(scr, "_on_try_imm").bind("m283")})

	# --- Timing gates (6) ---
	for pair in [[252, "first_turn"], [660, "first_turn"], [389, "m389"]]:
		_reg_move(event_core, int(pair[0]), {"onTry": Callable(scr, "_on_try_gate").bind(str(pair[1]))})
	_reg_move(event_core, 264, {"priorityChargeCallback": Callable(scr, "_priority_add_cond").bind("cond_264"), "beforeMoveCallback": Callable(scr, "_m264_before_move")})
	event_core.register_effect("cond_264", {"id": "cond_264", "effect_type": "Condition", "duration": 1, "callbacks": {"onHit": Callable(scr, "_cond264_on_hit"), "onTryAddVolatile": Callable(scr, "_cond264_on_try_add_volatile")}})
	_reg_move(event_core, 690, {"priorityChargeCallback": Callable(scr, "_priority_add_cond").bind("cond_690"), "onAfterMove": Callable(scr, "_remove_self_cond").bind("cond_690")})
	event_core.register_effect("cond_690", {"id": "cond_690", "effect_type": "Condition", "duration": 1, "callbacks": {"onHit": Callable(scr, "_cond690_on_hit")}})
	_reg_move(event_core, 704, {"priorityChargeCallback": Callable(scr, "_priority_add_cond").bind("cond_704"), "onTryMove": Callable(scr, "_m704_on_try_move")})
	event_core.register_effect("cond_704", {"id": "cond_704", "effect_type": "Condition", "duration": 1, "callbacks": {"onHit": Callable(scr, "_cond704_on_hit")}})

	# --- Remaining 22 ---
	for mid in [26, 136]:
		_reg_move(event_core, mid, {"onMoveFail": Callable(scr, "_on_fail_self_dmg").bind(mid, false)}, {"has_crash_damage": true})
	_reg_move(event_core, 117, {"beforeMoveCallback": Callable(scr, "_m117_before_move")})
	event_core.register_effect("cond_117", {
		"id": "cond_117", "effect_type": "Condition", "duration": 3, "priorities": {"onDamage": -101},
		"callbacks": {
			"onLockMove": Callable(scr, "_lock_move_const").bind(117), "onStart": Callable(scr, "_cond_init").bind({"total_damage": 0}),
			"onDamage": Callable(scr, "_cond117_on_damage"), "onBeforeMove": Callable(scr, "_cond117_on_before_move"),
			"onMoveAborted": Callable(scr, "_remove_self_cond").bind("cond_117"),
		},
	})
	_reg_move(event_core, 253, {"onTryHit": Callable(scr, "_m253_on_try_hit")})
	event_core.register_effect("cond_253", {
		"id": "cond_253", "effect_type": "Condition", "duration": 3, "orders": {"onResidual": 28}, "sub_orders": {"onResidual": 1},
		"callbacks": {"onLockMove": Callable(scr, "_lock_move_const").bind(253), "onResidual": Callable(scr, "_cond253_on_residual"), "onAnySetStatus": Callable(scr, "_cond253_on_any_set_status")},
	})
	_reg_move(event_core, 161, {}, {"secondary_on_hit": Callable(scr, "_m161_sec_on_hit")})
	_reg_move(event_core, 807, {}, {"secondary_on_hit": Callable(scr, "_m807_sec_on_hit")})
	for mid in [206, 610]:
		_reg_move(event_core, mid, {"onDamage": Callable(scr, "_on_dmg_leave_1hp")}, {"priorities": {"onDamage": -20}})
	_reg_move(event_core, 217, {"onModifyMove": Callable(scr, "_m217_on_modify_move")})
	_reg_move(event_core, 222, {"onModifyMove": Callable(scr, "_m222_on_modify_move")})
	for mid in [280, 706]:
		_reg_move(event_core, mid, {"onTryHit": Callable(scr, "_on_try_hit_break_screens")})
	_reg_move(event_core, 560, {"onEffectiveness": Callable(scr, "_m560_on_effectiveness")})
	_reg_move(event_core, 573, {"onEffectiveness": Callable(scr, "_m573_on_effectiveness")})
	for mid in [720, 796]:
		_reg_move(event_core, mid, {"onMoveFail": Callable(scr, "_on_fail_self_dmg").bind(mid, true)}, {"half_hp_recoil": true})
	_reg_move(event_core, 138, {"onTryImmunity": Callable(scr, "_on_try_imm").bind("slp")})
	_reg_move(event_core, 173, {"onTry": Callable(scr, "_on_try_gate").bind("slp")})
	_reg_move(event_core, 387, {"onTry": Callable(scr, "_on_try_gate").bind("m387")})
	_reg_move(event_core, 485, {"onTryImmunity": Callable(scr, "_on_try_imm").bind("m485")})
	_reg_move(event_core, 237, {"onModifyType": Callable(scr, "_m237_on_modify_type")})
	_reg_move(event_core, 565, {"onAfterMoveSecondarySelf": Callable(scr, "_m565_after_self")})

# --- Registration & shared helpers ---

static func _reg_move(ec: Object, mid: int, cbs: Dictionary, extra: Dictionary = {}) -> void:
	var d: Dictionary = {"id": mid, "effect_type": "Move", "callbacks": cbs}
	for k in extra.keys():
		d[k] = extra[k]
	ec.register_effect("move:%d" % mid, d)

static func _reg_escalating(ec: Object, scr: GDScript, mid: int) -> void:
	var ckey: String = "cond_%d" % mid
	_reg_move(ec, mid, {"basePowerCallback": Callable(scr, "_bp_escalating").bind(ckey), "onModifyMove": Callable(scr, "_on_modify_escalating").bind(ckey), "onAfterMove": Callable(scr, "_on_after_escalating").bind(ckey)})
	ec.register_effect(ckey, {
		"id": ckey, "effect_type": "Condition", "duration": 1,
		"callbacks": {"onLockMove": Callable(scr, "_lock_move_const").bind(mid), "onStart": Callable(scr, "_cond_init").bind({"hit_count": 0, "contact_hit_count": 0}), "onResidual": Callable(scr, "_cond_escalating_residual").bind(ckey)},
	})

static func _reg_semi_invuln(ec: Object, scr: GDScript, mid: int, mode: String, hit_ids: Array, dbl_ids: Array, use_bp: bool, weather_imm: bool) -> void:
	var ckey: String = "cond_%d" % mid
	_reg_move(ec, mid, {"onTryMove": Callable(scr, "_on_try_move_charge").bind(mid, mode, {})})
	var cbs: Dictionary = {"onInvulnerability": Callable(scr, "_cond_semi_invuln").bind(hit_ids)}
	if weather_imm:
		cbs["onImmunity"] = Callable(scr, "_cond_semi_weather_imm")
	if not dbl_ids.is_empty():
		cbs["onSourceBasePower" if use_bp else "onSourceModifyDamage"] = Callable(scr, "_cond_semi_double").bind(dbl_ids)
	ec.register_effect(ckey, {"id": ckey, "effect_type": "Condition", "duration": 2, "callbacks": cbs})

static func _reg_reflect_counter(ec: Object, scr: GDScript, mid: int, req_cat: String) -> void:
	var ckey: String = "cond_%d" % mid
	_reg_move(ec, mid, {"damageCallback": Callable(scr, "_dmg_calc").bind(ckey), "beforeTurnCallback": Callable(scr, "_before_turn_add_cond").bind(ckey), "onTry": Callable(scr, "_on_try_gate").bind(ckey)})
	ec.register_effect(ckey, {
		"id": ckey, "effect_type": "Condition", "duration": 1, "no_copy": true, "priorities": {"onRedirectTarget": -1},
		"callbacks": {"onStart": Callable(scr, "_cond_init").bind({"slot": null, "damage": 0}), "onRedirectTarget": Callable(scr, "_cond_counter_redirect").bind(mid), "onDamagingHit": Callable(scr, "_cond_counter_damaging_hit").bind(req_cat)},
	})

static func _resolve_ref(v: Variant) -> Object:
	return (v as WeakRef).get_ref() as Object if v is WeakRef else (v as Object if v is Object else null)

static func _effective_weather(battle: Object, pkmn: Object) -> int:
	# sim/pokemon.ts:2195-2212 (item #1181 ignores sun/rain; sees none until Slice 5/10)
	if pkmn != null and pkmn.has_method("effective_weather"):
		return int(pkmn.call("effective_weather"))
	var fld: Object = battle.get("field")
	if fld == null or bool(fld.call("suppressing_weather")):
		return FieldStateRef.WEATHER_NONE
	var wid: int = int(fld.get("weather_id"))
	if wid in [FieldStateRef.WEATHER_SUN, FieldStateRef.WEATHER_RAIN, WEATHER_HARSH_SUN, WEATHER_HEAVY_RAIN] and pkmn != null and bool(pkmn.call("has_item", 1181)):
		return FieldStateRef.WEATHER_NONE
	return wid

static func _cond_init(ctx: Dictionary, vals: Dictionary) -> Variant:
	var st: Dictionary = ctx["state"]
	for k in vals.keys():
		st[k] = vals[k]
	return EventCoreRef.NO_CHANGE

static func _lock_move_const(_ctx: Dictionary, move_id: int) -> Variant:
	return move_id

static func _remove_self_cond(ctx: Dictionary, ckey: String) -> Variant:
	if ctx["target"] is Object:
		(ctx["target"] as Object).call("remove_volatile", ckey)
	return EventCoreRef.NO_CHANGE

static func _before_turn_add_cond(_battle: Object, pokemon: Object, _target: Variant, _move: Dictionary, ckey: String) -> void:
	if pokemon != null:
		pokemon.call("add_volatile", ckey)

static func _priority_add_cond(_battle: Object, pokemon: Object, _move: Dictionary, ckey: String) -> void:
	if pokemon != null:
		pokemon.call("add_volatile", ckey)

# --- Section A: Dynamic power callbacks (49) ---

static func _bp_calc(battle: Object, source: Object, target: Object, move: Dictionary, kind: String) -> int:
	var bp: int = int(move.get("power", 0))
	match kind:
		"w_band": # #67 (:10450), #447 (:7543)
			var w: int = int(target.call("get_weight"))
			return 120 if w >= 2000 else (100 if w >= 1000 else (80 if w >= 500 else (60 if w >= 250 else (40 if w >= 100 else 20))))
		"w_ratio": # #484 (:8541), #535 (:8484)
			var tw: int = int(target.call("get_weight"))
			var pw: int = int(source.call("get_weight"))
			return 120 if pw >= tw * 5 else (100 if pw >= tw * 4 else (80 if pw >= tw * 3 else (60 if pw >= tw * 2 else 40)))
		"hp_band": # #175 (:5535), #179 (:15077)
			var r: int = maxi((int(source.get("hp")) * 48) / maxi(1, int(source.get("max_hp"))), 1)
			return 200 if r < 2 else (150 if r < 5 else (100 if r < 10 else (80 if r < 17 else (40 if r < 33 else 20))))
		"user_hp": # #284 (:4894), #323 (:20660), #820 (:4139)
			var hp: int = int(source.get("hp"))
			var mhp: int = int(source.get("max_hp"))
			return 0 if (hp <= 0 or mhp <= 0) else maxi(1, (int(move.get("power", 150)) * hp) / mhp)
		"target_hp": # #378 (:21094), #462 (:3249)
			var thp: int = int(target.get("hp"))
			var tmhp: int = maxi(1, int(target.get("max_hp")))
			var v: int = (((120 * (100 * ((thp * 4096) / tmhp)) + 2047) / 4096) / 100)
			return v if v > 0 else 1
		"spe_inv": # #360 (:8055)
			var ps: int = int(source.call("get_stat", "spe"))
			return 1 if ps <= 0 else mini(150, (25 * int(target.call("get_stat", "spe"))) / ps + 1)
		"spe_fwd": # #486 (:4594)
			var ts: int = int(target.call("get_stat", "spe"))
			return SPEED_RATIO_BP[0 if ts <= 0 else mini(4, int(source.call("get_stat", "spe")) / ts)]
		"tgt_boosts": # #386 (:14332)
			return mini(200, 60 + 20 * int(target.call("positive_boosts")))
		"usr_boosts": # #500 (:18109), #681 (:13859)
			return int(move.get("power", 20)) + 20 * int(source.call("positive_boosts"))
		"hap_fwd", "hap_inv": # #216 (:15014), #218 (:6278), #732 (:13361), #741 (:20316)
			var h: int = int(source.get("happiness"))
			var v: int = (((255 - h) if kind == "hap_inv" else h) * 10) / 25
			return v if v > 0 else 1
		"dmg_by": # #279 (:15053), #419 (:913)
			for entry in (source.get("attacked_by") as Array):
				if entry is Dictionary and _resolve_ref((entry as Dictionary).get("source_ref")) == target and int((entry as Dictionary).get("damage", 0)) > 0 and bool((entry as Dictionary).get("this_turn", false)):
					return bp * 2
			return bp
		"moved_after", "moved_before": # #371 (:13194), #754 (:1607), #755 (:5498)
			var before: bool = bool(target.get("newly_switched")) or not (battle.get("queue").call("will_move", target) as Dictionary).is_empty()
			return (bp * 2) if (before == (kind == "moved_before")) else bp
		"hurt": # #372 (:648)
			return (bp * 2) if int(target.get("hurt_this_turn")) > 0 else bp
		"pp": # #376 (:20075)
			var se: Variant = move.get("source_effect", null)
			var cid: int = int(move.get("id", 376))
			if se != null and str(se) != "" and str(se) != "689":
				if se is int or (se is String and str(se).is_valid_int()): cid = int(se)
				else: return 40
			var slot: Dictionary = source.call("get_move_data", cid)
			var pp: int = int(slot.get("pp", 4)) if not slot.is_empty() else 4
			return [200, 80, 60, 50][pp] if (pp >= 0 and pp <= 3) else 40
		"no_item": # #512 (:122)
			return (bp * 2) if int(source.get("item_id")) <= 0 else bp
		"m594": # #594 (data/moves.ts:20605 pokemon.species.name -> pokemon_id == 10117)
			return (bp + 5) if (int(source.get("pokemon_id")) == 10117 and bool(source.call("has_ability", 210)) and not bool(source.get("transformed"))) else bp
		"prev_fail": # #707 (:18048)
			var mltr: Variant = source.get("move_last_turn_result")
			return (bp * 2) if (mltr is bool and not bool(mltr)) else bp
	return bp

static func _bp_hit_step(_battle: Object, _source: Object, _target: Object, move: Dictionary, step: int) -> int:
	return step * int(move.get("hit", 1))

static func _bp_target_status(_battle: Object, _source: Object, target: Object, move: Dictionary, req_st: int, check_ab213: bool) -> int:
	var bp: int = int(move.get("power", 0))
	var ts: int = int(target.get("status"))
	return (bp * 2) if (((ts > 0) if req_st < 0 else (ts == req_st)) or (check_ab213 and bool(target.call("has_ability", 213)))) else bp

static func _on_hit_cure_status(ctx: Dictionary, req_st: int) -> Variant:
	if ctx["target"] is Object and int((ctx["target"] as Object).get("status")) == req_st:
		(ctx["target"] as Object).call("cure_status")
	return EventCoreRef.NO_CHANGE

static func _on_bp_weak_weather(ctx: Dictionary) -> Variant:
	if _effective_weather(ctx["battle"], ctx["target"]) in [FieldStateRef.WEATHER_RAIN, FieldStateRef.WEATHER_SAND, FieldStateRef.WEATHER_HAIL, WEATHER_HEAVY_RAIN]:
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE

static func _on_bp_double(ctx: Dictionary, kind: String) -> Variant:
	# #263/:5042, #362/:1849, #474/:20359, #514/:14998, #558/:6381, #559/:6362, #808/:10059
	var battle: Object = ctx["battle"]
	var src: Object = ctx["target"]
	var tgt: Variant = ctx["source"]
	var hit: bool = false
	match kind:
		"m263": hit = int(src.get("status")) > 0 and int(src.get("status")) != StatsRef.STATUS_SLP
		"m362": hit = tgt is Object and int((tgt as Object).get("hp")) * 2 <= int((tgt as Object).get("max_hp"))
		"m474": hit = tgt is Object and int((tgt as Object).get("status")) in [StatsRef.STATUS_PSN, StatsRef.STATUS_TOX]
		"m514": hit = src.get("side") is Object and bool((src.get("side") as Object).get("fainted_last_turn"))
		"m558": hit = int(battle.get("last_successful_move_this_turn")) == 559
		"m559": hit = int(battle.get("last_successful_move_this_turn")) == 558
		"m808": hit = bool(src.get("stats_lowered_this_turn"))
	if hit:
		ctx["event_core"].chain_modify(battle, 2)
	return EventCoreRef.NO_CHANGE

static func _m251_on_modify_move(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var pokemon: Object = ctx["target"]
	var allies: Array = []
	var s: Variant = pokemon.get("side")
	if s is Object:
		for ally in ((s as Object).get("pokemon") as Array):
			if ally == pokemon or (not bool((ally as Object).get("fainted")) and int((ally as Object).get("status")) == 0):
				allies.append(ally)
	move["allies"] = allies
	move["multihit"] = allies.size()
	return EventCoreRef.NO_CHANGE

static func _m251_base_power(_battle: Object, _source: Object, _target: Object, move: Dictionary) -> int:
	var allies: Array = move.get("allies", [])
	if allies.is_empty():
		return 5
	var ally: Object = allies.pop_front() as Object
	# R8: data/moves.ts:1155 move.allies.shift().set.species -> set_base_atk
	var base_atk: int = int(ally.get("set_base_atk"))
	return 5 + base_atk / 10

static func _bp_escalating(_battle: Object, source: Object, _target: Object, move: Dictionary, ckey: String) -> int:
	# #205 (:15363-15381), #301 (:9243-9261)
	var bp: int = int(move.get("power", 30))
	var vols: Dictionary = source.get("volatiles")
	var rd: Variant = vols.get(ckey, null)
	if rd is Dictionary:
		var d: Dictionary = rd
		if int(d.get("hit_count", 0)) > 0:
			bp *= (1 << int(d.get("contact_hit_count", 0)))
		if int(source.get("status")) != StatsRef.STATUS_SLP:
			d["hit_count"] = int(d.get("hit_count", 0)) + 1
			d["contact_hit_count"] = int(d.get("contact_hit_count", 0)) + 1
			if int(d["hit_count"]) < 5:
				d["duration"] = 2
	return bp * 2 if vols.has("cond_111") else bp

static func _on_modify_escalating(ctx: Dictionary, ckey: String) -> Variant:
	var pokemon: Object = ctx["target"]
	if not (pokemon.get("volatiles") as Dictionary).has(ckey) and int(pokemon.get("status")) != StatsRef.STATUS_SLP and ctx["source"] != null:
		pokemon.call("add_volatile", ckey)
	return EventCoreRef.NO_CHANGE

static func _on_after_escalating(ctx: Dictionary, ckey: String) -> Variant:
	var source: Object = ctx["target"]
	var vols: Dictionary = source.get("volatiles")
	var rd: Variant = vols.get(ckey, null)
	if rd is Dictionary and int((rd as Dictionary).get("hit_count", 0)) == 5 and int((rd as Dictionary).get("contact_hit_count", 0)) < 5:
		source.call("add_volatile", "cond_205_storage")
		if vols.has("cond_205_storage"):
			(vols["cond_205_storage"] as Dictionary)["contact_hit_count"] = int((rd as Dictionary)["contact_hit_count"])
	return EventCoreRef.NO_CHANGE

static func _cond_escalating_residual(ctx: Dictionary, ckey: String) -> Variant:
	var target: Object = ctx["target"]
	var lm: Variant = target.get("last_move")
	if lm is Dictionary and int((lm as Dictionary).get("id", 0)) == 165:
		target.call("erase_volatile_logged", ckey, true)
	return EventCoreRef.NO_CHANGE

static func _m210_base_power(_battle: Object, source: Object, _target: Object, move: Dictionary) -> int:
	var vols: Dictionary = source.get("volatiles")
	if not vols.has("cond_210") or int(move.get("hit", 1)) == 1:
		source.call("add_volatile", "cond_210")
	var mult: int = int((vols["cond_210"] as Dictionary).get("multiplier", 1)) if vols.has("cond_210") else 1
	return clampi(int(move.get("power", 40)) * mult, 1, 160)

static func _cond210_on_restart(ctx: Dictionary) -> Variant:
	var st: Dictionary = ctx["state"]
	if int(st.get("multiplier", 1)) < 4:
		st["multiplier"] = int(st.get("multiplier", 1)) << 1
	st["duration"] = 2
	return EventCoreRef.NO_CHANGE

static func _m228_base_power(_battle: Object, _source: Object, target: Object, move: Dictionary) -> int:
	var bp: int = int(move.get("power", 40))
	return (bp * 2) if (bool(target.get("being_called_back")) or bool(target.call("has_switch_flag"))) else bp

static func _m228_before_turn(battle: Object, pokemon: Object, _target: Variant, _move: Dictionary) -> void:
	pokemon.call("add_volatile", "cond_228", pokemon, battle.call("lookup_move", 228))

static func _m228_on_modify_move(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var target: Variant = ctx["source"]
	if target is Object and (bool((target as Object).get("being_called_back")) or bool((target as Object).call("has_switch_flag"))):
		move["accuracy"] = true
		move["tracks_target"] = true
	return EventCoreRef.NO_CHANGE

static func _cond228_on_foe_before_switch_out(ctx: Dictionary) -> Variant:
	# #228 (data/moves.ts:14402-14428; Mega :14409-14424 enabled per F132; Ultra/Tera omitted per Decision 36)
	var battle: Object = ctx["battle"]
	var pokemon: Object = ctx["target"]
	var st: Dictionary = ctx["state"]
	var source: Object = _resolve_ref(st.get("source_ref"))
	if source == null or int(source.get("hp")) <= 0:
		return EventCoreRef.NO_CHANGE
	var s_vols: Dictionary = source.get("volatiles")
	if s_vols.has("cond_227") and int((s_vols["cond_227"] as Dictionary).get("move", 0)) != 228:
		return EventCoreRef.NO_CHANGE
	if not bool(battle.get("queue").call("cancel_move", source)):
		return EventCoreRef.NO_CHANGE
	if int(source.get("can_mega_evo_pid")) > 0:
		var q_list: Array = battle.get("queue").get("list")
		for ai in range(q_list.size()):
			var act: Dictionary = q_list[ai]
			if act.get("pokemon", null) == source and str(act.get("choice", "")) == "megaEvo":
				BattleActionsRef.run_mega_evo(battle, source)
				q_list.remove_at(ai)
				break
	pokemon.call("remove_volatile", "cond_194")
	BattleActionsRef.run_move(battle, battle.call("lookup_move", 228), source, pokemon, {"source_effect": st.get("source_effect", null)})
	return EventCoreRef.NO_CHANGE

# --- Section B: Two-turn moves & semi-invulnerable conditions (14 + #76/#669) ---

static func _on_try_move_charge(ctx: Dictionary, mid: int, mode: String, boost_map: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var attacker: Object = ctx["target"]
	var defender: Variant = ctx["source"]
	var move: Dictionary = ctx["effect"]
	if bool(attacker.call("remove_volatile", "cond_%d" % mid)):
		return EventCoreRef.NO_CHANGE
	# data/moves.ts:3764 attacker.species.name (#845 base form) -> pokemon_id == 845
	if mode == "form_845" and bool(attacker.call("has_ability", 241)) and int(attacker.get("pokemon_id")) == 845 and not bool(attacker.get("transformed")) and attacker.has_method("forme_change"):
		attacker.call("forme_change", 10183 if int(attacker.get("hp")) * 2 <= int(attacker.get("max_hp")) else 10182, move)
	battle.call("mark_last_move", "prepared", true)
	if mode == "sun" and _effective_weather(battle, attacker) in [FieldStateRef.WEATHER_SUN, WEATHER_HARSH_SUN]:
		return EventCoreRef.NO_CHANGE
	if mode == "boost" and not boost_map.is_empty():
		battle.call("boost", boost_map, attacker, attacker, move)
	if EventCoreRef.is_empty_return(ctx["event_core"].run_event(battle, "ChargeMove", attacker, defender, move)):
		return EventCoreRef.NO_CHANGE
	attacker.call("add_volatile", "two_turn_move", defender, move)
	return EventCoreRef.NULL

static func _cond_semi_invuln(ctx: Dictionary, hit_ids: Array) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	return EventCoreRef.NO_CHANGE if int(move.get("id", 0)) in hit_ids else false

static func _cond_semi_weather_imm(ctx: Dictionary) -> Variant:
	var wkey: String = str(ctx["relay_var"])
	return false if (wkey == "weather:3" or wkey == "weather:4") else EventCoreRef.NO_CHANGE

static func _cond_semi_double(ctx: Dictionary, dbl_ids: Array) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if int(move.get("id", 0)) in dbl_ids:
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE

static func _m507_on_modify_move(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	if not ((ctx["target"] as Object).get("volatiles") as Dictionary).has("cond_507"):
		move["accuracy"] = true
		var fv: Variant = move.get("flags", null)
		if fv is Array: (fv as Array).erase("contact")
		elif fv is Dictionary: (fv as Dictionary).erase("contact")
	return EventCoreRef.NO_CHANGE

static func _m507_on_move_fail(ctx: Dictionary) -> Variant:
	var source: Object = ctx["source"]
	var vols: Dictionary = source.get("volatiles")
	if vols.has("two_turn_move") and int((vols["two_turn_move"] as Dictionary).get("duration", 0)) == 1:
		source.call("remove_volatile", "cond_507")
		source.call("remove_volatile", "two_turn_move")
	return EventCoreRef.NO_CHANGE

static func _m507_on_try_hit(ctx: Dictionary) -> Variant:
	# #507 (data/moves.ts:16708-16729)
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var source: Object = ctx["source"]
	if bool(source.call("remove_volatile", "cond_507")):
		var ttm: Variant = (source.get("volatiles") as Dictionary).get("two_turn_move", null)
		if target != (_resolve_ref((ttm as Dictionary).get("source_ref")) if ttm is Dictionary else null):
			return false
		if bool(target.call("has_type", "flying")):
			battle.call("mark_last_move", "immune", true)
			return EventCoreRef.NULL
		return EventCoreRef.NO_CHANGE
	if (target.get("volatiles") as Dictionary).has("cond_164") or bool(target.call("is_ally", source)):
		return false
	if int(target.call("get_weight")) >= 2000:
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NULL
	battle.call("mark_last_move", "prepared", true)
	source.call("add_volatile", "two_turn_move", target, ctx["effect"])
	return EventCoreRef.NULL

static func _cond507_external_hit(ctx: Dictionary) -> bool:
	var holder: Object = ctx["effect_holder"]
	var src: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
	return (ctx["target"] == holder or ctx["target"] == src) and not (ctx["source"] == holder and ctx["target"] == src)

static func _cond507_on_any_drag_out(ctx: Dictionary) -> Variant:
	var src: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
	return false if (ctx["target"] == ctx["effect_holder"] or ctx["target"] == src) else EventCoreRef.NO_CHANGE

static func _cond507_on_foe_trap(ctx: Dictionary) -> Variant:
	var src: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
	if ctx["target"] == src and src != null:
		src.set("trapped", true)
	return EventCoreRef.NO_CHANGE

static func _cond507_on_foe_before_move(ctx: Dictionary) -> Variant:
	var src: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
	if ctx["target"] == src and src != null:
		src.set("active_move_actions", int(src.get("active_move_actions")) - 1)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _cond507_on_redirect(ctx: Dictionary) -> Variant:
	var src: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
	return src if (ctx["source"] == ctx["effect_holder"] and src != null and not bool(src.get("fainted"))) else EventCoreRef.NO_CHANGE

static func _cond507_on_any_invuln(ctx: Dictionary) -> Variant:
	if not _cond507_external_hit(ctx):
		return EventCoreRef.NO_CHANGE
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	return EventCoreRef.NO_CHANGE if int(move.get("id", 0)) in AIR_HIT_MOVES else false

static func _cond507_on_any_bp(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if _cond507_external_hit(ctx) and int(move.get("id", 0)) in AIR_DOUBLE_MOVES:
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE

# --- Section C: Fixed / reflected damage (8) & gates ---

static func _dmg_calc(battle: Object, source: Object, target: Object, _move: Dictionary, kind: String) -> Variant:
	match kind:
		"cond_68", "cond_243": # #68 (:2992), #243 (:11991)
			var v: Variant = (source.get("volatiles") as Dictionary).get(kind, null)
			if not (v is Dictionary): return 0
			var d: int = int((v as Dictionary).get("damage", 0))
			return d if d > 0 else 1
		"m368": # #368 (:11663)
			var ldb: Variant = source.call("get_last_damaged_by", true)
			if ldb is Dictionary and not (ldb as Dictionary).is_empty():
				var d: float = float(int((ldb as Dictionary).get("damage", 0))) * 1.5
				return d if d > 0.0 else 1
			return 0
		"m149": # #149 (:14300)
			return float(int(battle.get("rng").random_int(BattleRandomRef.DRAW_MOVE_149, 50, 150)) * int(source.get("level"))) / 100.0
		"half_hp": # #162 (:18460), #717 (:12635)
			return maxi(1, int(target.get("hp")) / 2)
		"m283": # #283 (:4790)
			return int(target.get("hp")) - int(source.get("hp"))
		"m515": # #515 (:5307)
			var d: int = int(source.get("hp"))
			source.call("faint")
			return d
	return 0

static func _cond_counter_redirect(ctx: Dictionary, mid: int) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var st: Dictionary = ctx["state"]
	if int(move.get("id", 0)) != mid or ctx["source"] != ctx["effect_holder"] or st.get("slot", null) == null:
		return EventCoreRef.NO_CHANGE
	return (ctx["battle"] as Object).call("get_at_slot", str(st["slot"]))

static func _cond_counter_damaging_hit(ctx: Dictionary, req_cat: String) -> Variant:
	var source: Variant = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if source is Object and not bool((source as Object).call("is_ally", ctx["target"])) and str(move.get("damage_class", "")).to_lower() == req_cat:
		var st: Dictionary = ctx["state"]
		st["slot"] = str((source as Object).call("get_slot"))
		st["damage"] = 2 * int(ctx["relay_var"])
	return EventCoreRef.NO_CHANGE

static func _m368_on_modify_target(ctx: Dictionary) -> Variant:
	var ldb: Variant = (ctx["target"] as Object).call("get_last_damaged_by", true)
	if ldb is Dictionary and not (ldb as Dictionary).is_empty() and ctx["relay_var"] is Dictionary:
		(ctx["relay_var"] as Dictionary)["target"] = (ctx["battle"] as Object).call("get_at_slot", str((ldb as Dictionary).get("slot", "")))
	return EventCoreRef.NO_CHANGE

static func _on_try_gate(ctx: Dictionary, kind: String) -> Variant:
	var src: Object = ctx["target"]
	match kind:
		"cond_68", "cond_243":
			var v: Variant = (src.get("volatiles") as Dictionary).get(kind, null)
			return false if (not (v is Dictionary) or (v as Dictionary).get("slot", null) == null) else EventCoreRef.NO_CHANGE
		"m368":
			var ldb: Variant = src.call("get_last_damaged_by", true)
			return false if (not (ldb is Dictionary) or not bool((ldb as Dictionary).get("this_turn", false))) else EventCoreRef.NO_CHANGE
		"first_turn": # #252 (:5098), #660 (:5484)
			return false if int(src.get("active_move_actions")) > 1 else EventCoreRef.NO_CHANGE
		"m389": # #389 (:18399)
			var tgt: Variant = ctx["source"]
			if not (tgt is Object): return false
			var act: Dictionary = (ctx["battle"] as Object).get("queue").call("will_move", tgt)
			var mv: Variant = act.get("move", null) if str(act.get("choice", "")) == "move" else null
			if not (mv is Dictionary) or (mv as Dictionary).is_empty(): return false
			if (str((mv as Dictionary).get("damage_class", "")).to_lower() == "status" and int((mv as Dictionary).get("id", 0)) != 382) or ((tgt as Object).get("volatiles") as Dictionary).has("must_recharge"):
				return false
			return EventCoreRef.NO_CHANGE
		"m507":
			return ctx["source"] is Object and not bool((ctx["source"] as Object).get("fainted"))
		"slp": # #173 (:17156)
			return int(src.get("status")) == StatsRef.STATUS_SLP or bool(src.call("has_ability", 213))
		"m387": # #387 (:10078)
			var slots: Array = src.get("moves")
			if slots.size() < 2: return false
			var has_self: bool = false
			for ms in slots:
				if int((ms as Dictionary).get("move_id", 0)) == 387: has_self = true
				elif not bool((ms as Dictionary).get("used", false)): return false
			return has_self
	return EventCoreRef.NO_CHANGE

static func _on_try_imm(ctx: Dictionary, kind: String) -> Variant:
	var target: Object = ctx["target"]
	match kind:
		"m283": return int((ctx["source"] as Object).get("hp")) < int(target.get("hp"))
		"slp": return int(target.get("status")) == StatsRef.STATUS_SLP or bool(target.call("has_ability", 213))
		"m485":
			for st in ((ctx["source"] as Object).call("get_all_types") as Array):
				if bool(target.call("has_type", str(st))): return true
			return false
	return EventCoreRef.NO_CHANGE

# --- Section D: Priority-charge timing gates (#264, #690, #704) ---

static func _m264_before_move(battle: Object, pokemon: Object, _target: Variant, _move: Dictionary) -> bool:
	var v: Variant = (pokemon.get("volatiles") as Dictionary).get("cond_264", null)
	if v is Dictionary and bool((v as Dictionary).get("lost_focus", false)):
		battle.call("record_action", {"side": int((pokemon.get("side") as Object).get("id")), "kind": "cant", "volatile": "cond_264"})
		return true
	return false

static func _cond264_on_hit(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if str(move.get("damage_class", "")).to_lower() != "status":
		(ctx["state"] as Dictionary)["lost_focus"] = true
	return EventCoreRef.NO_CHANGE

static func _cond264_on_try_add_volatile(ctx: Dictionary) -> Variant:
	var rv: Variant = ctx["relay_var"]
	return EventCoreRef.NULL if (rv is Dictionary and str((rv as Dictionary).get("id", "")) == "flinch") else EventCoreRef.NO_CHANGE

static func _cond690_on_hit(ctx: Dictionary) -> Variant:
	var source: Variant = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if source is Object and bool((ctx["battle"] as Object).call("check_move_makes_contact", move, source, ctx["target"])):
		(source as Object).call("try_set_status", StatsRef.STATUS_BRN, ctx["target"])
	return EventCoreRef.NO_CHANGE

static func _m704_on_try_move(ctx: Dictionary) -> Variant:
	var pokemon: Object = ctx["target"]
	var v: Variant = (pokemon.get("volatiles") as Dictionary).get("cond_704", null)
	if not (v is Dictionary and bool((v as Dictionary).get("got_hit", false))):
		(ctx["battle"] as Object).call("record_action", {"side": int((pokemon.get("side") as Object).get("id")), "kind": "cant", "volatile": "cond_704"})
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _cond704_on_hit(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pokemon: Object = ctx["target"]
	var source: Variant = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if source is Object and not bool(pokemon.call("is_ally", source)) and str(move.get("damage_class", "")).to_lower() == "physical":
		(ctx["state"] as Dictionary)["got_hit"] = true
		var act: Dictionary = battle.get("queue").call("will_move", pokemon)
		if not act.is_empty():
			battle.get("queue").call("prioritize_action", act)
	return EventCoreRef.NO_CHANGE

# --- Section E: Remaining moves ---

static func _on_fail_self_dmg(ctx: Dictionary, mid: int, round_up: bool) -> Variant:
	# #26/:9852, #136/:8912 (floor); #720/:11890, #796/:17880 (round half up, skip multihit)
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if round_up and move.get("multihit", null) != null:
		return EventCoreRef.NO_CHANGE
	var source: Object = ctx["source"]
	var mhp: int = int(source.get("max_hp"))
	var dmg: Variant = BattleActionsRef._round_half_up_div(mhp, 2) if round_up else (float(mhp) / 2.0)
	(ctx["battle"] as Object).call("damage", dmg, source, source, {"id": "cond_%d" % mid, "effect_type": "Condition"})
	return EventCoreRef.NO_CHANGE

static func _m117_before_move(_battle: Object, pokemon: Object, _target: Variant, _move: Dictionary) -> bool:
	return (pokemon.get("volatiles") as Dictionary).has("cond_117")

static func _cond117_on_damage(ctx: Dictionary) -> Variant:
	var eff: Variant = ctx["effect"]
	var source: Variant = ctx["source"]
	if eff is Dictionary and EventCoreRef.effect_type_of(eff as Dictionary) == "Move" and source is Object:
		var st: Dictionary = ctx["state"]
		st["total_damage"] = int(st.get("total_damage", 0)) + int(ctx["relay_var"])
		st["last_damage_source_ref"] = weakref(source)
	return EventCoreRef.NO_CHANGE

static func _cond117_on_before_move(ctx: Dictionary) -> Variant:
	# #117 (data/moves.ts:1292-1325)
	var battle: Object = ctx["battle"]
	var pokemon: Object = ctx["effect_holder"]
	var st: Dictionary = ctx["state"]
	if int(st.get("duration", 0)) == 1:
		# data/moves.ts:1294 (F139): clear last move record so #117 unleash flags never taint the preceding action.
		battle.set("_last_move_record", {})
		var tgt: Object = _resolve_ref(st.get("last_damage_source_ref"))
		var tot: int = int(st.get("total_damage", 0))
		if tgt == null or tot <= 0:
			return false
		if not bool(tgt.get("is_active")):
			var possible: Variant = battle.call("get_random_target", pokemon, battle.call("lookup_move", 1))
			if not (possible is Object): return false
			tgt = possible as Object
		var md: Dictionary = {
			"id": 117, "accuracy": true, "damage": tot * 2, "fixed_damage": tot * 2,
			"damage_class": "physical", "priority": 1, "flags": ["contact", "protect"],
			"effect_type": "Move", "type": "normal", "target": "normal",
		}
		BattleActionsRef.try_move_hit(battle, [tgt], pokemon, md)
		pokemon.call("remove_volatile", "cond_117")
		return false
	return EventCoreRef.NO_CHANGE

static func _m253_on_try_hit(ctx: Dictionary) -> Variant:
	var t_side: Object = (ctx["target"] as Object).get("side")
	if t_side == null:
		return EventCoreRef.NO_CHANGE
	var ally_act: Array = t_side.get("active")
	var f_side: Object = t_side.call("foe_side")
	var foe_act: Array = f_side.get("active") if f_side != null else []
	for i in range(ally_act.size()):
		if ally_act[i] is Object and int((ally_act[i] as Object).get("status")) == StatsRef.STATUS_SLP:
			(ally_act[i] as Object).call("cure_status")
		if i < foe_act.size() and foe_act[i] is Object and int((foe_act[i] as Object).get("status")) == StatsRef.STATUS_SLP:
			(foe_act[i] as Object).call("cure_status")
	return EventCoreRef.NO_CHANGE

static func _cond253_on_residual(ctx: Dictionary) -> Variant:
	var target: Object = ctx["target"]
	var vols: Dictionary = target.get("volatiles")
	if vols.has("cond_675"):
		target.call("remove_volatile", "cond_253")
		return EventCoreRef.NO_CHANGE
	var lm: Variant = target.get("last_move")
	if lm is Dictionary and int((lm as Dictionary).get("id", 0)) == 165:
		target.call("erase_volatile_logged", "cond_253", true)
	return EventCoreRef.NO_CHANGE

static func _cond253_on_any_set_status(ctx: Dictionary) -> Variant:
	var rv: Variant = ctx["relay_var"]
	var sid: String = str((rv as Dictionary).get("id", "")) if rv is Dictionary else str(rv)
	if sid == "status:%d" % StatsRef.STATUS_SLP:
		(ctx["battle"] as Object).call("mark_last_move", "failed", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _m161_sec_on_hit(ctx: Dictionary) -> Variant:
	var idx: int = int((ctx["battle"] as Object).get("rng").random_int(BattleRandomRef.DRAW_MOVE_161, 0, 2))
	(ctx["target"] as Object).call("try_set_status", [StatsRef.STATUS_BRN, StatsRef.STATUS_PAR, StatsRef.STATUS_FRZ][idx], ctx["source"])
	return EventCoreRef.NO_CHANGE

static func _m807_sec_on_hit(ctx: Dictionary) -> Variant:
	var target: Variant = ctx["target"]
	if target is Object and bool((target as Object).get("stats_raised_this_turn")):
		(target as Object).call("try_set_status", StatsRef.STATUS_BRN, ctx["source"], ctx["effect"])
	return EventCoreRef.NO_CHANGE

static func _on_dmg_leave_1hp(ctx: Dictionary) -> Variant:
	var thp: int = int((ctx["target"] as Object).get("hp"))
	return (thp - 1) if int(ctx["relay_var"]) >= thp else EventCoreRef.NO_CHANGE

static func _m217_on_modify_move(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var r: int = int((ctx["battle"] as Object).get("rng").random_int(BattleRandomRef.DRAW_MOVE_217, 0, 9))
	if r < 2:
		move["heal"] = [1, 4]
		move["infiltrates"] = true
	else:
		move["power"] = 40 if r < 6 else (80 if r < 9 else 120)
	return EventCoreRef.NO_CHANGE

static func _m222_on_modify_move(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var r: int = int((ctx["battle"] as Object).get("rng").random_int(BattleRandomRef.DRAW_MOVE_222, 0, 99))
	for i in range(MAG_THRESHOLDS.size()):
		if r < MAG_THRESHOLDS[i]:
			move["power_tier"] = i + 4
			move["power"] = MAG_POWERS[i]
			break
	return EventCoreRef.NO_CHANGE

static func _on_try_hit_break_screens(ctx: Dictionary) -> Variant:
	var t_side: Variant = (ctx["target"] as Object).get("side")
	if t_side is Object:
		for sc in SCREEN_CONDS:
			(t_side as Object).call("remove_side_condition", sc)
	return EventCoreRef.NO_CHANGE

static func _m560_on_effectiveness(ctx: Dictionary) -> Variant:
	var eff: float = AssetDBRef.type_effectiveness("flying", [str(ctx["source"]).to_lower()])
	var delta: int = 1 if eff > 1.5 else (-1 if (eff > 0.0 and eff < 0.75) else 0)
	return int(ctx["relay_var"]) + delta

static func _m573_on_effectiveness(ctx: Dictionary) -> Variant:
	return 1 if str(ctx["source"]).to_lower() == "water" else EventCoreRef.NO_CHANGE

static func _m237_on_modify_type(ctx: Dictionary) -> Variant:
	var move: Variant = ctx.get("relay_var", ctx.get("effect", null))
	if move is Dictionary:
		var ht: String = str((ctx["target"] as Object).get("hp_type")).to_lower()
		(move as Dictionary)["type"] = ht if ht != "" else "dark"
	return EventCoreRef.NO_CHANGE

static func _m565_after_self(ctx: Dictionary) -> Variant:
	var target: Variant = ctx["source"]
	if target == null or bool((target as Object).get("fainted")) or int((target as Object).get("hp")) <= 0:
		(ctx["battle"] as Object).call("boost", {"atk": 3}, ctx["target"], ctx["target"], ctx["effect"])
	return EventCoreRef.NO_CHANGE
