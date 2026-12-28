# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 move pipeline translated from pokemon-showdown@0.11.11
# sim/battle-actions.ts:210-1584 and #165 handler from data/moves.ts:18205-18225.

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const DamageRef := preload("res://battle/damage.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

# Gen 5+ 2-5 multi-hit table: 35/35/15/15 weights (sim/battle-actions.ts:870).
const MULTIHIT_2_5_TABLE: Array[int] = [2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 5, 5, 5]
const STALL_MOVE_IDS: Array[int] = [182, 197, 203, 588, 596, 661, 792]
const BREAKABLE_PROTECT_VOLATILES: Array[String] = ["cond_661", "cond_588", "cond_792", "cond_182", "cond_596"]
const BREAKABLE_SIDE_GUARDS: Array[String] = ["cond_578", "cond_561", "cond_501", "cond_469"]
const HIT_SUBSTITUTE: String = EventCoreRef.HIT_SUBSTITUTE
const MOVES_BATCH_A_PATH: String = "res://battle/effects/moves_batch_a.gd"
const MOVES_BATCH_B_PATH: String = "res://battle/effects/moves_batch_b.gd"
const MOVES_BATCH_B1_PATH: String = "res://battle/effects/moves_batch_b1.gd"
const MOVES_BATCH_B2_PATH: String = "res://battle/effects/moves_batch_b2.gd"
const MOVES_BATCH_C1_PATH: String = "res://battle/effects/moves_batch_c1.gd"
const MOVES_BATCH_C2_PATH: String = "res://battle/effects/moves_batch_c2.gd"
const MOVES_BATCH_D_PATH: String = "res://battle/effects/moves_batch_d.gd"
const MOVES_BATCH_E_PATH: String = "res://battle/effects/moves_batch_e.gd"
const ABILITIES_BATCH_A_PATH: String = "res://battle/abilities/abilities_batch_a.gd"
const ABILITIES_BATCH_B_PATH: String = "res://battle/abilities/abilities_batch_b.gd"
const ABILITIES_BATCH_C_PATH: String = "res://battle/abilities/abilities_batch_c.gd"
const ABILITIES_BATCH_D_PATH: String = "res://battle/abilities/abilities_batch_d.gd"
const ITEMS_BATCH_A_PATH: String = "res://battle/items/items_batch_a.gd"
const ITEMS_BATCH_B_PATH: String = "res://battle/items/items_batch_b.gd"
const ITEMS_BATCH_C_PATH: String = "res://battle/items/items_batch_c.gd"
const MULTIACC_BOOST_TABLE: Array[float] = [1.0, 4.0 / 3.0, 5.0 / 3.0, 2.0, 7.0 / 3.0, 8.0 / 3.0, 3.0]
static var _batch_exists: Dictionary = {}


static func _register_optional_batch(event_core: Object, script_path: String) -> void:
	if not _batch_exists.has(script_path):
		_batch_exists[script_path] = ResourceLoader.exists(script_path)
	if bool(_batch_exists[script_path]):
		var scr: GDScript = load(script_path) as GDScript
		if scr != null:
			scr.call("register_all", event_core)


static func register_move_handlers(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/battle_actions.gd") as GDScript
	# #165 typeless override (data/moves.ts:18218-18221)
	event_core.register_effect("move:165", {"id": 165, "effect_type": "Move", "callbacks": {"onModifyMove": Callable(scr, "_move165_on_modify_move")}})
	# Guard/stall family (#182, #197, #203, #588, #596, #661, #792)
	for mid in STALL_MOVE_IDS:
		event_core.register_effect("move:%d" % mid, {
			"id": mid,
			"effect_type": "Move",
			"callbacks": {
				"onPrepareHit": Callable(scr, "_stall_move_on_prepare_hit"),
				"onHit": Callable(scr, "_stall_move_on_hit"),
			},
		})
	for p in [MOVES_BATCH_A_PATH, MOVES_BATCH_B_PATH, MOVES_BATCH_B1_PATH, MOVES_BATCH_B2_PATH, MOVES_BATCH_C1_PATH, MOVES_BATCH_C2_PATH, MOVES_BATCH_D_PATH, MOVES_BATCH_E_PATH, ABILITIES_BATCH_A_PATH, ABILITIES_BATCH_B_PATH, ABILITIES_BATCH_C_PATH, ABILITIES_BATCH_D_PATH, ITEMS_BATCH_A_PATH, ITEMS_BATCH_B_PATH, ITEMS_BATCH_C_PATH]:
		_register_optional_batch(event_core, p)

static func _move165_on_modify_move(ctx: Dictionary) -> Variant:
	var mv: Variant = ctx.get("relay_var", ctx.get("effect", null))
	if mv is Dictionary: (mv as Dictionary)["type"] = "???"
	return EventCoreRef.NO_CHANGE

static func _stall_move_on_prepare_hit(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var q: Object = battle.get("queue")
	if q == null or (q.call("will_act") as Dictionary).is_empty():
		return false
	return not EventCoreRef.is_empty_return(ctx["event_core"].run_event(battle, "StallMove", pkmn))

static func _stall_move_on_hit(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if pkmn != null:
		pkmn.call("add_volatile", "stall")
	return EventCoreRef.NO_CHANGE

static func _has_flag(move: Dictionary, flag_name: String) -> bool:
	var fv: Variant = move.get("flags", null)
	return (fv is Array and (fv as Array).has(flag_name)) or (fv is Dictionary and bool((fv as Dictionary).get(flag_name, false)))

static func _prep_move(move_data: Dictionary) -> Dictionary:
	var mv: Dictionary = move_data.duplicate(true)
	mv["effect_type"] = "Move"
	if mv.get("flags", null) == null: mv["flags"] = []
	if not mv.has("ignore_immunity") or mv["ignore_immunity"] == null:
		mv["ignore_immunity"] = (str(mv.get("damage_class", "")).to_lower() == "status")
	return mv

static func _round_half_up_div(num: int, den: int) -> int:
	return 0 if (den <= 0 or num <= 0) else (num * 2 + den) / (den * 2)

static func _is_undef(v: Variant) -> bool: return v == null or (v is String and v == EventCoreRef.NO_CHANGE)
static func _is_false(v: Variant) -> bool: return v is bool and not bool(v)
static func _is_num(v: Variant) -> bool: return v is int or v is float
static func _is_zero(v: Variant) -> bool: return (v is int and int(v) == 0) or (v is float and float(v) == 0.0)
static func _is_hit_val(v: Variant) -> bool: return _is_zero(v) or (not _is_undef(v) and not EventCoreRef.is_empty_return(v))

static func _check_ee(battle: Object, pkmn: Object, orig_hp: int, source: Variant = null) -> void:
	var mhp: int = int(pkmn.get("max_hp"))
	if int(pkmn.get("hp")) * 2 <= mhp and orig_hp * 2 > mhp:
		battle.get("event_core").run_event(battle, "Ability194", pkmn, source)

static func _result_priority(v: Variant) -> int:
	# Mirrors JS typeof priority (sim/battle-actions.ts:1565-1567): undef(0) < NOT_FAIL(1) < NULL(2) < bool(3) < num(4).
	if _is_undef(v): return 0
	if v is String and (v == EventCoreRef.NOT_FAIL or v == ""): return 1
	if v is String and v == EventCoreRef.NULL: return 2
	if v is bool: return 3
	return 4 if _is_num(v) else 0

static func combine_results(left: Variant, right: Variant) -> Variant:
	# sim/battle-actions.ts:1561-1577
	var lp: int = _result_priority(left)
	var rp: int = _result_priority(right)
	if lp > rp: return left
	var lt: bool = (left is bool and bool(left)) or (_is_num(left) and not _is_zero(left))
	var rt: bool = (right is bool and bool(right)) or (_is_num(right) and not _is_zero(right))
	if lt and not rt and not _is_zero(right): return left
	return (int(left) + int(right)) if (lp == 4 and rp == 4) else right


static func run_move(battle: Object, move_data: Dictionary, pokemon: Object, target_arg: Object = null, options: Dictionary = {}) -> void:
	# sim/battle-actions.ts:210-354 (Z/Max/dance/Gen<=4 branches omitted per Gen 8 Slice 3a)
	var ec: Object = battle.get("event_core")
	pokemon.set("active_move_actions", int(pokemon.get("active_move_actions")) + 1)
	var external_move: bool = bool(options.get("external_move", false))
	var source_effect: Variant = options.get("source_effect", null)
	var move_slot: int = int(options.get("move_slot", -1))
	var target_loc: int = int(options.get("target_loc", 0))
	var base_move: Dictionary = _prep_move(move_data)
	var target: Object = target_arg if target_arg != null else battle.call("get_target", pokemon, base_move, target_loc, options.get("original_target", null))
	var priority: int = int(base_move.get("priority", 0))
	var ab158_boosted: bool = bool(base_move.get("ability_158_boosted", false))
	if int(base_move.get("id", 0)) != 165 and not external_move:
		var ch: Variant = ec.run_event(battle, "OverrideAction", pokemon, target, base_move)
		if ch != null and not (ch is bool):
			if ch is Dictionary and not (ch as Dictionary).is_empty(): base_move = _prep_move(ch)
			elif _is_num(ch) and int(ch) > 0: base_move = _prep_move(battle.call("lookup_move", int(ch)))
			base_move["priority"] = priority
			if ab158_boosted: base_move["ability_158_boosted"] = true
			target = battle.call("get_random_target", pokemon, base_move)

	# :237-241 Z/Max omitted.
	var move: Dictionary = base_move
	move["is_external"] = external_move
	battle.call("set_active_move", move, pokemon, target)
	var will_try: Variant = ec.run_event(battle, "BeforeMove", pokemon, target, move)
	if EventCoreRef.is_empty_return(will_try):
		ec.run_event(battle, "MoveAborted", pokemon, target, move)
		battle.call("clear_active_move", true)
		pokemon.set("move_this_turn_result", will_try)
		return

	# sim/battle-actions.ts:271-277 beforeMoveCallback
	var bmc: Variant = ec.get_callback(move, "beforeMoveCallback")
	if bmc is Callable and (bmc as Callable).is_valid():
		var bmc_res: Variant = (bmc as Callable).call(battle, pokemon, target, move)
		if bmc_res != null and not EventCoreRef.is_empty_return(bmc_res) and not (bmc_res is String and bmc_res == EventCoreRef.NO_CHANGE):
			battle.call("clear_active_move", true)
			pokemon.set("move_this_turn_result", false)
			return
	pokemon.set("last_damage", 0)
	if not external_move:
		var lm: Variant = pokemon.call("get_locked_move")
		if lm == null or (lm is bool) or EventCoreRef.is_empty_return(lm):
			var mid: int = int(base_move.get("id", 0))
			if mid != 165 and int(pokemon.call("deduct_pp", mid, 1, move_slot)) <= 0:
				# sim/battle-actions.ts:283
				battle.call("emit_event", "cant", {"reason": "nopp", "move_id": mid}, pokemon)
				battle.call("clear_active_move", true)
				pokemon.set("move_this_turn_result", false)
				return
		else:
			source_effect = ec.get_effect("locked_move")
		pokemon.call("move_used", move, target_loc) # sim/battle-actions.ts:291 (F141)

	var no_lock: bool = external_move and not (pokemon.get("volatiles") as Dictionary).has("locked_move")
	var did_smth: Variant = use_move(battle, base_move, pokemon, {"target": target, "source_effect": source_effect})
	if bool(battle.get("is_wild")) and bool(battle.get("ended")):
		var wild_act: Dictionary = battle.get("active_move")
		if not wild_act.is_empty(): wild_act.erase("hit_targets")
		move.erase("hit_targets")
		return
	var cur_act: Dictionary = battle.get("active_move")
	var did_ok: bool = not _is_undef(did_smth) and not EventCoreRef.is_empty_return(did_smth)
	battle.set("last_successful_move_this_turn", int(cur_act.get("id", 0)) if (did_ok and not cur_act.is_empty()) else 0)
	if not cur_act.is_empty(): move = cur_act
	ec.single_event(battle, "AfterMove", move, {}, pokemon, target, move)
	ec.run_event(battle, "AfterMove", pokemon, target, move)
	# Ability #216 dance copy (sim/battle-actions.ts:319-346)
	if _has_flag(move, "dance") and did_ok and not bool(move.get("is_external", false)):
		var copies: Array = []
		for cur_p in battle.call("get_all_active"):
			if cur_p == pokemon or not (cur_p is Object): continue
			if bool((cur_p as Object).call("has_ability", 216)) and not bool((cur_p as Object).call("is_semi_invulnerable")):
				copies.append(cur_p)
		copies.sort_custom(func(a: Object, b: Object) -> bool:
			var sa: int = int((a.get("stored_stats") as Dictionary).get("spe", 0))
			var sb: int = int((b.get("stored_stats") as Dictionary).get("spe", 0))
			if sa != sb: return sa < sb
			return int((a.get("ability_state") as Dictionary).get("effect_order", 0)) > int((b.get("ability_state") as Dictionary).get("effect_order", 0))
		)
		var target_1st: Variant = battle.get("active_target")
		var ab216_eff: Dictionary = ec.get_effect("ability:216")
		if ab216_eff.is_empty(): ab216_eff = {"id": "ability:216", "effect_type": "Ability", "num": 216}
		for copy_v in copies:
			if bool(battle.call("faint_messages")): break
			var copy_p: Object = copy_v
			if bool(copy_p.get("fainted")): continue
			var copy_tgt: Object = target_1st if (target_1st is Object and not bool((target_1st as Object).call("is_ally", copy_p)) and bool(pokemon.call("is_ally", copy_p))) else pokemon
			var fresh_mv: Dictionary = battle.call("lookup_move", int(move.get("id", 0)))
			if fresh_mv.is_empty(): fresh_mv = move
			# sim/battle-actions.ts:338
			battle.call("emit_event", "activate", {"cond": "ability:216"}, copy_p)
			run_move(battle, fresh_mv, copy_p, copy_tgt, {"source_effect": ab216_eff, "external_move": true})
	if no_lock and (pokemon.get("volatiles") as Dictionary).has("locked_move"):
		pokemon.call("erase_volatile_logged", "locked_move", true)
	battle.call("faint_messages")
	battle.call("check_win")
	# Release transient BattlerState refs in hit_targets after AfterMove/Dancer to avoid RefCounted cycles.
	move.erase("hit_targets")
	var lmu: Variant = pokemon.get("last_move_used")
	if lmu is Dictionary: (lmu as Dictionary).erase("hit_targets")


static func use_move(battle: Object, move_or_id: Variant, pokemon: Object, target_or_options: Variant = null, source_effect: Variant = null) -> Variant:
	# sim/battle-actions.ts:365-376 (accepts target Object + source_effect or options Dictionary)
	var opts: Dictionary = (target_or_options as Dictionary).duplicate() if target_or_options is Dictionary else {"target": target_or_options}
	if source_effect != null:
		opts["source_effect"] = source_effect
	pokemon.set("move_this_turn_result", EventCoreRef.NO_CHANGE)
	var old_res: Variant = pokemon.get("move_this_turn_result")
	var move_res: Variant = use_move_inner(battle, move_or_id, pokemon, opts)
	var cur_res: Variant = pokemon.get("move_this_turn_result")
	if typeof(cur_res) == typeof(old_res) and cur_res == old_res:
		pokemon.set("move_this_turn_result", move_res)
	return move_res


static func use_move_inner(battle: Object, move_or_id: Variant, pokemon: Object, options: Dictionary = {}) -> Variant:
	# sim/battle-actions.ts:377-548 (Z/Max :392-408 omitted per Gen 8)
	var ec: Object = battle.get("event_core")
	var move_data: Dictionary = move_or_id if move_or_id is Dictionary else (battle.call("lookup_move", int(move_or_id)) if _is_num(move_or_id) else {})
	if move_data.is_empty():
		return false
	var target: Variant = options.get("target", null)
	var source_effect: Variant = options.get("source_effect", null)
	var cur_eff: Dictionary = battle.get("current_effect")
	if source_effect == null and not cur_eff.is_empty() and str(cur_eff.get("id", "")) != "":
		source_effect = cur_eff
	if source_effect is Dictionary:
		var se_id: Variant = (source_effect as Dictionary).get("id", "")
		if (se_id is int and int(se_id) == 689) or str(se_id) in ["689", "move:689", "item:187"]:
			source_effect = null

	var move: Dictionary = _prep_move(move_data)
	if not move.has("multiaccuracy") and bool(ec.get_move_effect(move).get("multiaccuracy", false)):
		move["multiaccuracy"] = true
	pokemon.set("last_move_used", move)
	var prev_act: Dictionary = battle.get("active_move")
	if not prev_act.is_empty():
		move["priority"] = int(prev_act.get("priority", move.get("priority", 0)))
		if not bool(move.get("has_bounced", false)) and prev_act.has("ability_158_boosted"):
			move["ability_158_boosted"] = bool(prev_act["ability_158_boosted"])
	var base_target: String = str(move.get("target", "normal"))
	var mt_r: Variant = ec.run_event(battle, "ModifyTarget", pokemon, target, move, {"target": target}, true)
	if mt_r is Dictionary and (mt_r as Dictionary).has("target"): target = (mt_r as Dictionary)["target"]
	if target == null: target = battle.call("get_random_target", pokemon, move)
	if str(move.get("target", "normal")) in ["self", "allies"]: target = pokemon
	if source_effect is Dictionary and not (source_effect as Dictionary).is_empty():
		move["source_effect"] = (source_effect as Dictionary).get("id", "")
		if (source_effect as Dictionary).has("ignore_ability"): move["ignore_ability"] = bool((source_effect as Dictionary)["ignore_ability"])

	battle.call("set_active_move", move, pokemon, target)
	ec.single_event(battle, "ModifyType", move, {}, pokemon, target, move, move)
	ec.single_event(battle, "ModifyMove", move, {}, pokemon, target, move, move)
	if base_target != str(move.get("target", "normal")): target = battle.call("get_random_target", pokemon, move)
	var mt_ev: Variant = ec.run_event(battle, "ModifyType", pokemon, target, move, move)
	if mt_ev is Dictionary:
		move = mt_ev
		battle.set("active_move", move)
		pokemon.set("last_move_used", move)
	var mm_ev: Variant = ec.run_event(battle, "ModifyMove", pokemon, target, move, move)
	if mm_ev is Dictionary:
		move = mm_ev
		battle.set("active_move", move)
		pokemon.set("last_move_used", move)
	if base_target != str(move.get("target", "normal")): target = battle.call("get_random_target", pokemon, move)
	if EventCoreRef.is_empty_return(mt_ev) or EventCoreRef.is_empty_return(mm_ev) or bool(pokemon.get("fainted")):
		return false
	# Parkland side rule (Plan §5.2, Decision 94): [1, 2] drain becomes [3, 5] (covers cond_164 path too).
	var mv_dr: Variant = move.get("drain", null)
	if mv_dr is Array and (mv_dr as Array).size() >= 2 and int((mv_dr as Array)[0]) == 1 and int((mv_dr as Array)[1]) == 2 \
		and bool(battle.call("has_place_side_rule", "drain_60pct")):
		move["drain"] = [3, 5]

	battle.call("record_action", {"side": int((pokemon.get("side") as Object).get("id")), "kind": "move", "move_id": int(move.get("id", 0)), "hit": true, "crit": false, "immune": false})
	if target == null:
		battle.call("mark_last_move", "failed", true)
		return false

	var tgt_info: Dictionary = pokemon.call("get_move_targets", move, target)
	var targets: Array = tgt_info["targets"]
	if not targets.is_empty(): target = targets[targets.size() - 1]
	var caller_mv: Variant = source_effect if (source_effect is Dictionary and int((source_effect as Dictionary).get("pp", 0)) > 0) else null
	if source_effect == null or (source_effect is Dictionary and (source_effect as Dictionary).is_empty()) or caller_mv != null:
		var extra_pp: int = 0
		for src in (tgt_info["pressure_targets"] as Array):
			var drop: Variant = ec.run_event(battle, "DeductPP", src, pokemon, move)
			if not (drop is bool and bool(drop)) and _is_num(drop): extra_pp += int(drop)
		if extra_pp > 0:
			pokemon.call("deduct_pp", int((caller_mv as Dictionary).get("id", 0)) if caller_mv is Dictionary else int(move_data.get("id", 0)), extra_pp)

	var try_res: Variant = ec.single_event(battle, "TryMove", move, {}, pokemon, target, move)
	if not EventCoreRef.is_empty_return(try_res): try_res = ec.run_event(battle, "TryMove", pokemon, target, move)
	if EventCoreRef.is_empty_return(try_res): return try_res
	ec.single_event(battle, "UseMoveMessage", move, {}, pokemon, target, move)

	# Status moves ignore type immunity unless move meta specifies otherwise (:496-498).
	if not move.has("ignore_immunity") or move["ignore_immunity"] == null:
		move["ignore_immunity"] = (str(move.get("damage_class", "")).to_lower() == "status")
	if int(battle.get("gen")) != 4 and str(move.get("selfdestruct", "")) == "always":
		battle.call("faint", pokemon, pokemon, move)

	var move_result: bool = false
	var mt_inner: String = str(move.get("target", "normal"))
	if mt_inner in ["all", "foeSide", "allySide", "allyTeam"]:
		var th_dmg: Variant = try_move_hit(battle, targets, pokemon, move)
		if th_dmg is String and th_dmg == EventCoreRef.NOT_FAIL:
			pokemon.set("move_this_turn_result", EventCoreRef.NULL)
		if _is_hit_val(th_dmg) or _is_undef(th_dmg):
			move_result = true
	else:
		if targets.is_empty():
			battle.call("mark_last_move", "failed", true)
			return false
		move_result = try_spread_move_hit(battle, targets, pokemon, move)
	if bool(battle.get("is_wild")) and bool(battle.get("ended")):
		return move_result

	var sb: Variant = move.get("self_boost", null)
	if sb is Dictionary and not (sb as Dictionary).is_empty() and move_result:
		move_hit(battle, pokemon, pokemon, move, sb, false, true)
	if int(pokemon.get("hp")) <= 0:
		battle.call("faint", pokemon, pokemon, move)

	var is_dmg: bool = str(move.get("damage_class", "")).to_lower() != "status"
	if not move_result:
		var ohp: int = int(pokemon.get("hp"))
		ec.single_event(battle, "MoveFail", move, {}, target, pokemon, move)
		if pokemon != null and pokemon != target and is_dmg: _check_ee(battle, pokemon, ohp, pokemon)
		return false
	if not (bool(move.get("has_ability_125_suppress", false)) and bool(pokemon.call("has_ability", 125))) and not _has_flag(move, "future_move"):
		var ohp2: int = int(pokemon.get("hp"))
		ec.single_event(battle, "AfterMoveSecondarySelf", move, {}, pokemon, target, move)
		ec.run_event(battle, "AfterMoveSecondarySelf", pokemon, target, move)
		if pokemon != null and pokemon != target and is_dmg: _check_ee(battle, pokemon, ohp2, pokemon)
	return true


static func try_spread_move_hit(battle: Object, targets: Array, pokemon: Object, move: Dictionary, not_active: bool = false) -> bool:
	# sim/battle-actions.ts:550-620 (Gen 8 8-step order; Gen <= 6 swaps :579-586 omitted)
	var ec: Object = battle.get("event_core")
	if targets.size() > 1 and not bool(move.get("smart_target", false)): move["spread_hit"] = true
	if not_active and not targets.is_empty(): battle.call("set_active_move", move, pokemon, targets[0])
	var t0: Variant = targets[0] if not targets.is_empty() else null
	if bool(battle.get("is_wild")) and int(move.get("id", 0)) == 100:
		var p_side: Object = pokemon.get("side")
		if p_side != null and int(p_side.get("id")) == 0:
			if bool(battle.get("can_flee")) and not bool(battle.get("is_alpha_battle")):
				battle.call("emit_event", "run", {"escaped": true, "from": "move:100"}, pokemon)
				battle.call("end_wild_battle", "player_fled", -1)
				return true
			battle.call("mark_last_move", "failed", true)
			return false
		battle.call("emit_event", "wild_fled", {"from": "move:100"}, pokemon)
		battle.call("end_wild_battle", "wild_fled", -1)
		return true
	var hr: Variant = ec.single_event(battle, "Try", move, {}, pokemon, t0, move)
	if not EventCoreRef.is_empty_return(hr): hr = ec.single_event(battle, "PrepareHit", move, {}, t0, pokemon, move)
	if not EventCoreRef.is_empty_return(hr): hr = ec.run_event(battle, "PrepareHit", pokemon, t0, move)
	if EventCoreRef.is_empty_return(hr):
		if _is_false(hr): battle.call("mark_last_move", "failed", true)
		return hr is String and (hr == EventCoreRef.NOT_FAIL or hr == "")

	var scr: GDScript = load("res://battle/battle_actions.gd") as GDScript
	var steps: Array[Callable] = [
		Callable(scr, "hit_step_invulnerability_event"), Callable(scr, "hit_step_try_hit_event"),
		Callable(scr, "hit_step_type_immunity"), Callable(scr, "hit_step_try_immunity"),
		Callable(scr, "hit_step_accuracy"), Callable(scr, "hit_step_break_protect"),
		Callable(scr, "hit_step_steal_boosts"), Callable(scr, "hit_step_move_hit_loop"),
	]
	var cur: Array = targets.duplicate()
	var any_fail: bool = false
	for step_fn in steps:
		var res: Variant = step_fn.call(battle, cur, pokemon, move)
		if not (res is Array): continue
		var nxt: Array = []
		for i in range(cur.size()):
			var v: Variant = (res as Array)[i] if i < (res as Array).size() else false
			if _is_false(v): any_fail = true
			if _is_hit_val(v): nxt.append(cur[i])
		cur = nxt
		if bool(move.get("smart_target", false)) and any_fail: move["smart_target"] = false
		if cur.is_empty(): break
	move["hit_targets"] = cur
	if cur.is_empty() and not any_fail: pokemon.set("move_this_turn_result", EventCoreRef.NULL)
	return not cur.is_empty()


static func hit_step_invulnerability_event(battle: Object, targets: Array, pokemon: Object, move: Dictionary) -> Array:
	# sim/battle-actions.ts:621-642 (#270 & #92 Poison bypass; Gen 9 commanding omitted)
	var ec: Object = battle.get("event_core")
	var mid: int = int(move.get("id", 0))
	var out: Array = []
	for t in targets:
		var ok: bool = (mid == 270) or (int(battle.get("gen")) >= 8 and mid == 92 and bool(pokemon.call("has_type", "poison"))) \
			or not _is_false(ec.run_event(battle, "Invulnerability", t, pokemon, move))
		if not ok:
			if bool(move.get("smart_target", false)): move["smart_target"] = false
			else: battle.call("mark_last_move", "hit", false)
		out.append(ok)
	return out

static func hit_step_try_hit_event(battle: Object, targets: Array, pokemon: Object, move: Dictionary) -> Array:
	# sim/battle-actions.ts:643-653
	var res: Array = battle.get("event_core").run_event(battle, "TryHit", targets, pokemon, move)
	if not res.any(func(v): return v is bool and bool(v)) and res.any(func(v): return _is_false(v)):
		battle.call("mark_last_move", "failed", true)
	for i in range(res.size()):
		var v: Variant = res[i]
		if not (v is String and (v == EventCoreRef.NOT_FAIL or v == "")) and (_is_undef(v) or EventCoreRef.is_empty_return(v)):
			res[i] = false
	return res

static func hit_step_type_immunity(_battle: Object, targets: Array, _pokemon: Object, move: Dictionary) -> Array:
	# sim/battle-actions.ts:654-665
	if not move.has("ignore_immunity") or move["ignore_immunity"] == null:
		move["ignore_immunity"] = (str(move.get("damage_class", "")).to_lower() == "status")
	var msg: bool = not bool(move.get("smart_target", false))
	return targets.map(func(t): return bool((t as Object).call("run_immunity", move, msg)))

static func hit_step_try_immunity(battle: Object, targets: Array, pokemon: Object, move: Dictionary) -> Array:
	# sim/battle-actions.ts:666-689 (powder, TryImmunity, and Gen 7+ #158 Dark immunity)
	var ec: Object = battle.get("event_core")
	var b_gen: int = int(battle.get("gen"))
	var ab158_on: bool = b_gen >= 7 and bool(move.get("ability_158_boosted", false)) and bool(pokemon.call("has_ability", 158))
	var out: Array = []
	for t in targets:
		if (b_gen >= 6 and _has_flag(move, "powder") and t != pokemon and bool((t as Object).call("has_type", "grass"))) \
			or EventCoreRef.is_empty_return(ec.single_event(battle, "TryImmunity", move, {}, t, pokemon, move)) \
			or (ab158_on and not bool((t as Object).call("is_ally", pokemon)) and bool((t as Object).call("has_type", "dark"))):
			battle.call("mark_last_move", "immune", true)
			out.append(false)
		else:
			out.append(true)
	return out

static func hit_step_accuracy(battle: Object, targets: Array, pokemon: Object, move: Dictionary) -> Array:
	# sim/battle-actions.ts:690-754 (incl. item 1179 miss boost at :745-747)
	var out: Array = []
	var ohko_val: Variant = move.get("ohko", null)
	var is_ohko: bool = (ohko_val is bool and bool(ohko_val)) or (ohko_val is String and str(ohko_val) != "")
	for t in targets:
		var reason: Array = []
		if DamageRef.hit_step_accuracy(battle, pokemon, t, move, reason):
			out.append(true)
		else:
			if not reason.is_empty() and reason[0] == "immune":
				battle.call("mark_last_move", "immune", true)
				if is_ohko:
					# sim/battle-actions.ts:703
					var evs: Array = battle.get("events")
					if not evs.is_empty() and str((evs[evs.size() - 1] as Dictionary).get("k", "")) == "immune":
						(evs[evs.size() - 1] as Dictionary)["ohko"] = true
			else:
				if bool(move.get("smart_target", false)):
					move["smart_target"] = false
				else:
					battle.call("mark_last_move", "hit", false)
				if not is_ohko and bool(pokemon.call("has_item", 1179)) and bool(pokemon.call("use_item")):
					battle.call("boost", {"spe": 2}, pokemon)
			out.append(false)
	return out

static func hit_step_break_protect(battle: Object, targets: Array, pokemon: Object, move: Dictionary) -> Variant:
	# sim/battle-actions.ts:755-780
	if not bool(move.get("breaks_protect", false)):
		return null
	var b_gen: int = int(battle.get("gen"))
	for t_v in targets:
		if not (t_v is Object):
			continue
		var t: Object = t_v
		var broke: bool = false
		for vid in BREAKABLE_PROTECT_VOLATILES:
			if bool(t.call("remove_volatile", vid)):
				broke = true
		if b_gen >= 6 or not bool(t.call("is_ally", pokemon)):
			var t_side: Object = t.get("side")
			if t_side != null:
				for sid in BREAKABLE_SIDE_GUARDS:
					if bool(t_side.call("remove_side_condition", sid)):
						broke = true
		if broke:
			# sim/battle-actions.ts:771
			battle.call("emit_event", "activate", {"cond": "break_protect", "from": battle.call("format_effect_id", move)}, t)
		if broke and b_gen >= 6:
			t.call("erase_volatile_logged", "stall", true)
	return null

static func hit_step_steal_boosts(battle: Object, targets: Array, pokemon: Object, move: Dictionary) -> Variant:
	# sim/battle-actions.ts:781-810
	if targets.is_empty() or not bool(move.get("steals_boosts", false)): return null
	var tb: Dictionary = (targets[0] as Object).get("boosts")
	var stolen := {}
	var zeros := {}
	for k in tb.keys():
		if int(tb[k]) > 0: stolen[str(k)] = int(tb[k]); zeros[str(k)] = 0
	if not stolen.is_empty():
		battle.call("boost", stolen, pokemon, pokemon)
		(targets[0] as Object).call("set_boost", zeros)
		# sim/battle-actions.ts:796
		battle.call("emit_event", "clearpositiveboost", {"from": battle.call("format_effect_id", move)}, targets[0])
	return null

static func after_move_secondary_event(battle: Object, targets: Array, pokemon: Object, move: Dictionary) -> void:
	# sim/battle-actions.ts:811-818
	var ec: Object = battle.get("event_core")
	if not (bool(move.get("has_ability_125_suppress", false)) and bool(pokemon.call("has_ability", 125))):
		ec.single_event(battle, "AfterMoveSecondary", move, {}, targets[0] if not targets.is_empty() else null, pokemon, move)
		ec.run_event(battle, "AfterMoveSecondary", targets, pokemon, move)


static func try_move_hit(battle: Object, targets_arg: Variant, pokemon: Object, move: Dictionary) -> Variant:
	# sim/battle-actions.ts:820-856 (used for side/field targets and #117 unleashed hit)
	var ec: Object = battle.get("event_core")
	var targets: Array = targets_arg if targets_arg is Array else [targets_arg]
	var t0: Variant = targets[0] if not targets.is_empty() else null
	battle.call("set_active_move", move, pokemon, t0)
	var hr: Variant = ec.single_event(battle, "Try", move, {}, pokemon, t0, move)
	if not EventCoreRef.is_empty_return(hr): hr = ec.single_event(battle, "PrepareHit", move, {}, t0, pokemon, move)
	if not EventCoreRef.is_empty_return(hr): hr = ec.run_event(battle, "PrepareHit", pokemon, t0, move)
	if EventCoreRef.is_empty_return(hr):
		if _is_false(hr): battle.call("mark_last_move", "failed", true)
		return false
	var mt: String = str(move.get("target", "normal"))
	if mt == "all":
		hr = ec.run_event(battle, "TryHitField", t0, pokemon, move)
	else:
		hr = ec.run_event(battle, "TryHitSide", t0, pokemon, move)
	if EventCoreRef.is_empty_return(hr):
		if _is_false(hr): battle.call("mark_last_move", "failed", true)
		return false
	return move_hit(battle, t0, pokemon, move)


static func hit_step_move_hit_loop(battle: Object, targets: Array, pokemon: Object, move: Dictionary) -> Array:
	# sim/battle-actions.ts:857-1022 (Gen <= 4 / Gen 9 item / multiaccuracy omitted)
	var ec: Object = battle.get("event_core")
	var rng: Object = battle.get("rng")
	var damage: Array = targets.map(func(_t): return 0)
	move["total_damage"] = 0
	pokemon.set("last_damage", 0)
	var raw_mh: Variant = move.get("multihit", null)
	var target_hits: int = 1
	if raw_mh is Array and (raw_mh as Array).size() >= 2:
		var mh: Array = raw_mh
		if int(mh[0]) == 2 and int(mh[1]) == 5:
			target_hits = int(rng.sample(BattleRandomRef.DRAW_MULTIHIT, MULTIHIT_2_5_TABLE))
			# Retail side rule (Plan §5.2, Decision 94): roll of 2 hits becomes 3 (roll still drawn).
			if target_hits == 2 and bool(battle.call("has_place_side_rule", "multihit_2_5_min_3")):
				target_hits = 3
		else:
			target_hits = int(rng.random_int(BattleRandomRef.DRAW_MULTIHIT, int(mh[0]), int(mh[1])))
	elif _is_num(raw_mh):
		target_hits = maxi(1, int(raw_mh))

	var null_damage: bool = true
	var move_damage: Array = []
	var targets_copy: Array = targets.duplicate()
	var hit: int = 1
	while hit <= target_hits:
		if damage.any(func(v): return _is_false(v)): break
		if hit > 1 and int(pokemon.get("status")) == StatsRef.STATUS_SLP and not bool(move.get("sleep_usable", false)): break
		if not targets.any(func(t): return t is Object and int((t as Object).get("hp")) > 0): break
		move["hit"] = hit
		move["last_hit"] = (hit == target_hits)
		targets_copy = [targets[hit - 1]] if (bool(move.get("smart_target", false)) and targets.size() > 1) else targets.duplicate()
		if bool(move.get("smart_target", false)) and targets.size() > 1: damage = [damage[hit - 1]]
		# sim/battle-actions.ts:912-940 multiaccuracy (#167/#813)
		var t_first: Variant = targets_copy[0] if not targets_copy.is_empty() else null
		var is_multiacc: bool = bool(move["multiaccuracy"]) if move.has("multiaccuracy") else bool(ec.get_move_effect(move).get("multiaccuracy", false))
		if t_first is Object and is_multiacc and hit > 1:
			var raw_ma: Variant = move.get("accuracy", 0)
			var ma_acc: Variant = true if ((raw_ma is bool and bool(raw_ma)) or int(raw_ma) == 0) else float(raw_ma)
			if not (ma_acc is bool):
				if not bool(move.get("ignore_accuracy", false)):
					var ab: Dictionary = (pokemon.get("boosts") as Dictionary).duplicate()
					var mab: Variant = ec.run_event(battle, "ModifyBoost", pokemon, null, null, ab)
					if mab is Dictionary: ab = mab
					var ba: int = StatsRef.clamp_int(int(ab.get("accuracy", 0)), -6, 6)
					ma_acc = float(ma_acc) * MULTIACC_BOOST_TABLE[ba] if ba > 0 else float(ma_acc) / MULTIACC_BOOST_TABLE[-ba]
				if not bool(move.get("ignore_evasion", false)):
					var db: Dictionary = ((t_first as Object).get("boosts") as Dictionary).duplicate()
					var mdb: Variant = ec.run_event(battle, "ModifyBoost", t_first, null, null, db)
					if mdb is Dictionary: db = mdb
					var be: int = StatsRef.clamp_int(int(db.get("evasion", 0)), -6, 6)
					ma_acc = float(ma_acc) / MULTIACC_BOOST_TABLE[be] if be > 0 else float(ma_acc) * MULTIACC_BOOST_TABLE[-be]
			ma_acc = ec.run_event(battle, "ModifyAccuracy", t_first, pokemon, move, ma_acc)
			if not bool(move.get("always_hit", false)):
				ma_acc = ec.run_event(battle, "Accuracy", t_first, pokemon, move, ma_acc)
				if not (ma_acc is bool and bool(ma_acc)):
					var acc_num: int = 0 if (ma_acc is bool) else int(ceil(float(ma_acc)))
					if not bool(rng.random_chance(BattleRandomRef.DRAW_ACCURACY, acc_num, 100)):
						break
		var pair: Array = spread_move_hit(battle, targets_copy, pokemon, move, move)
		targets_copy = pair[1]
		if bool(move.get("smart_target", false)): move_damage.append_array(pair[0])
		else: move_damage = pair[0]
		if not move_damage.any(func(v): return not _is_false(v)): break
		null_damage = false
		for i in range(move_damage.size()):
			if bool(move.get("smart_target", false)) and i != hit - 1: continue
			var md_num: int = int(move_damage[i]) if _is_num(move_damage[i]) else 0
			if i < damage.size(): damage[i] = md_num
			else: damage.append(md_num)
			move["total_damage"] = int(move.get("total_damage", 0)) + md_num
		ec.each_event(battle, "Update")
		if int(pokemon.get("hp")) <= 0 and targets.size() == 1: hit += 1; break
		hit += 1

	if hit == 1 or null_damage:
		for i in range(damage.size()): damage[i] = false
		if hit == 1: return damage
	battle.call("faint_messages", false, false, int(pokemon.get("hp")) <= 0)
	if raw_mh != null and not (move.get("smart_target", null) is bool):
		battle.call("mark_last_move", "hits", hit - 1)
	var ohko_v: Variant = move.get("ohko", null)
	if ((ohko_v is bool and bool(ohko_v)) or (ohko_v is String and str(ohko_v) != "")) and int(move.get("total_damage", 0)) > 0 and not targets.is_empty():
		# sim/battle-actions.ts:999
		battle.call("emit_event", "ohko", {}, targets[0])
	if int(move.get("total_damage", 0)) > 0:
		apply_recoil_damage(battle, int(move["total_damage"]), move, pokemon)
	if bool(move.get("smart_target", false)): targets_copy = targets.duplicate()
	for i in range(targets_copy.size()):
		var t: Variant = targets_copy[i]
		if t is Object and pokemon != t:
			var md_i: Variant = move_damage[i] if i < move_damage.size() else null
			(t as Object).call("got_attacked", move, md_i, pokemon)
			if _is_num(md_i): (t as Object).set("times_attacked", int((t as Object).get("times_attacked")) + (1 if bool(move.get("smart_target", false)) else (hit - 1)))
	if not damage.any(func(d): return _is_hit_val(d)): return damage
	ec.each_event(battle, "Update")
	after_move_secondary_event(battle, targets_copy.filter(func(t): return t is Object), pokemon, move)
	if not (bool(move.get("has_ability_125_suppress", false)) and bool(pokemon.call("has_ability", 125))):
		for i in range(damage.size()):
			var cur_d: Variant = int(move.get("total_damage", 0)) if targets.size() == 1 else damage[i]
			if _is_num(cur_d) and i < targets.size() and targets[i] is Object and int((targets[i] as Object).get("hp")) > 0:
				_check_ee(battle, targets[i], int((targets[i] as Object).get("hurt_this_turn")) + int(cur_d), pokemon)
	return damage


static func spread_move_hit(battle: Object, targets: Array, pokemon: Object, move: Dictionary, hit_effect: Variant = null, is_secondary: bool = false, is_self: bool = false) -> Array:
	# sim/battle-actions.ts:1023-1137 (DamagingHit runs AFTER secondaries at :1121, fixing F122b)
	var ec: Object = battle.get("event_core")
	var t0: Variant = targets[0] if not targets.is_empty() else null
	var damage: Array = targets.map(func(_t): return true)
	var move_data: Dictionary = hit_effect if hit_effect is Dictionary else move
	var mt: String = str(move.get("target", "normal"))
	var hr: Variant = ec.single_event(battle, "TryHitField" if (mt == "all" and not is_self) else ("TryHitSide" if (mt in ["foeSide", "allySide", "allyTeam"] and not is_self) else "TryHit"), move_data, {}, t0, pokemon, move) if (t0 is Object or mt in ["all", "foeSide", "allySide", "allyTeam"]) else true
	if EventCoreRef.is_empty_return(hr):
		if _is_false(hr): battle.call("mark_last_move", "failed", true)
		return [[false], targets]

	# 0. TryPrimaryHit (:1055-1070)
	if not is_secondary and not is_self and mt not in ["all", "allyTeam", "allySide", "foeSide"]:
		for i in range(targets.size()):
			if targets[i] is Object: damage[i] = ec.run_event(battle, "TryPrimaryHit", targets[i], pokemon, move_data)
	for i in range(targets.size()):
		if damage[i] is String and damage[i] == HIT_SUBSTITUTE:
			damage[i] = true
			targets[i] = null
		if targets[i] is Object and is_secondary and not move_data.has("self"): damage[i] = true
		if EventCoreRef.is_empty_return(damage[i]) or _is_undef(damage[i]): targets[i] = false

	# 1. getSpreadDamage (:1072, :1148-1185)
	for i in range(targets.size()):
		if not (targets[i] is Object): continue
		battle.set("active_target", targets[i])
		damage[i] = EventCoreRef.NO_CHANGE
		var dmg_res: Dictionary = DamageRef.get_damage(battle, pokemon, targets[i], move_data)
		var cd: Variant = dmg_res["result"]
		if bool(dmg_res.get("crit", false)) and _is_num(cd) and int(cd) > 0:
			pokemon.set("crits_landed_this_battle", int(pokemon.get("crits_landed_this_battle")) + 1)
		if _is_false(cd) or (cd is String and cd == EventCoreRef.NULL): damage[i] = false; targets[i] = false
		else: damage[i] = cd

	# 2. battle.spreadDamage (:1079) & 3. runMoveEffects (:1086)
	damage = battle.call("spread_damage", damage, targets, pokemon, move)
	for i in range(targets.size()):
		if _is_false(damage[i]): targets[i] = false
		elif targets[i] is Object and bool((targets[i] as Object).get("swollen_veil_active")) and _is_num(damage[i]) and int(damage[i]) > 0:
			if int((targets[i] as Object).call("run_effectiveness", move)) > 0:
				battle.call("record_swollen_se_hit", targets[i])
	damage = run_move_effects(battle, damage, targets, pokemon, move, move_data, is_secondary, is_self)
	for i in range(targets.size()):
		if not _is_hit_val(damage[i]): targets[i] = false

	var saved_at: Variant = battle.get("active_target")
	# 4. selfDrops (:1096) & 5. secondaries (:1099)
	var self_cb: Variant = ec.get_move_effect(move_data).get("self_on_hit", null) if not is_self else null
	var has_self_eff: bool = (move_data.get("self", null) is Dictionary) or (self_cb is Callable and (self_cb as Callable).is_valid())
	if has_self_eff and not bool(move.get("self_dropped", false)):
		self_drops(battle, targets, pokemon, move, move_data, is_secondary)
	if move_data.get("secondaries", null) is Array:
		secondaries(battle, targets, pokemon, move, move_data, is_self)
	battle.set("active_target", saved_at)
	# 6. forceSwitch (:1104)
	if bool(move_data.get("force_switch", false)):
		damage = force_switch(battle, damage, targets, pokemon, move)
	for i in range(targets.size()):
		if not _is_hit_val(damage[i]): targets[i] = false

	# DamagingHit AFTER runMoveEffects, selfDrops, and secondaries (:1110-1134, Gen 5+).
	var dmg_t: Array = []
	var dmg_v: Array = []
	for i in range(targets.size()):
		if _is_num(damage[i]) and targets[i] is Object: dmg_t.append(targets[i]); dmg_v.append(int(damage[i]))
	var orig_hp: int = int(pokemon.get("hp"))
	if not dmg_v.is_empty() and not is_secondary and not is_self:
		ec.run_event(battle, "DamagingHit", dmg_t, pokemon, move, dmg_v)
		if int(pokemon.get("hp")) > 0:
			for t in dmg_t: ec.single_event(battle, "AfterHit", move_data, {}, t, pokemon, move)
			_check_ee(battle, pokemon, orig_hp)
	return [damage, targets]


static func run_move_effects(battle: Object, damage: Array, targets: Array, source: Object, move: Dictionary, move_data: Dictionary, is_secondary: bool = false, is_self: bool = false) -> Array:
	# sim/battle-actions.ts:1186-1316 (side/slot/weather/terrain/switch wait for Slices 3b/5)
	var ec: Object = battle.get("event_core")
	var did_any: Variant = EventCoreRef.NO_CHANGE if damage.is_empty() else damage[0]
	for di in range(1, damage.size()): did_any = combine_results(did_any, damage[di])

	for i in range(targets.size()):
		if _is_false(targets[i]): continue
		var did_s: Variant = EventCoreRef.NO_CHANGE
		if targets[i] is Object:
			var t: Object = targets[i]
			var bv: Variant = move_data.get("boosts", null)
			if bv is Dictionary and not (bv as Dictionary).is_empty() and not bool(t.get("fainted")):
				did_s = combine_results(did_s, battle.call("boost", bv, t, source, move, is_secondary, is_self))
			var hv: Variant = move_data.get("heal", null)
			if hv is Array and (hv as Array).size() >= 2 and not bool(t.get("fainted")):
				if int(t.get("hp")) >= int(t.get("max_hp")):
					battle.call("mark_last_move", "failed", true)
					damage[i] = combine_results(damage[i], false); did_any = combine_results(did_any, EventCoreRef.NULL); continue
				var hd: Variant = battle.call("heal", _round_half_up_div(int(t.get("max_hp")) * int((hv as Array)[0]), int((hv as Array)[1])), t, source, move)
				if not _is_hit_val(hd):
					if not (hd is String and hd == EventCoreRef.NULL): battle.call("mark_last_move", "failed", true)
					damage[i] = combine_results(damage[i], false); did_any = combine_results(did_any, EventCoreRef.NULL); continue
				did_s = true
			if int(move_data.get("status", 0)) > 0:
				var sr: Variant = t.call("try_set_status", int(move_data["status"]), source, move)
				if (EventCoreRef.is_empty_return(sr) or _is_undef(sr)) and int(move.get("status", 0)) > 0:
					damage[i] = combine_results(damage[i], false); did_any = combine_results(did_any, EventCoreRef.NULL); continue
				did_s = combine_results(did_s, sr)
			if int(move_data.get("force_status", 0)) > 0:
				did_s = combine_results(did_s, t.call("set_status", int(move_data["force_status"]), source, move))
			var vol: String = DamageRef._str_opt(move_data, "volatile", DamageRef._str_opt(move_data, "volatile_status"))
			if vol != "": did_s = combine_results(did_s, t.call("add_volatile", vol, source, move))
			var sc: String = DamageRef._str_opt(move_data, "side_condition")
			if sc != "" and t.get("side") != null:
				did_s = combine_results(did_s, (t.get("side") as Object).call("add_side_condition", sc, source, move))
			var slc: String = DamageRef._str_opt(move_data, "slot_condition")
			if slc != "" and t.get("side") != null:
				did_s = combine_results(did_s, (t.get("side") as Object).call("add_slot_condition", t, slc, source, move))
			var w_id: int = int(move_data.get("weather", 0))
			if w_id > 0:
				did_s = combine_results(did_s, (battle.get("field") as Object).call("set_weather", w_id, source, move))
			var t_id: int = int(move_data.get("terrain", 0))
			if t_id > 0:
				did_s = combine_results(did_s, (battle.get("field") as Object).call("set_terrain", t_id, source, move))
			var pw_id: String = DamageRef._str_opt(move_data, "pseudo_weather")
			if pw_id != "":
				did_s = combine_results(did_s, (battle.get("field") as Object).call("add_pseudo_weather", pw_id, source, move))
			if bool(move_data.get("force_switch", false)):
				if bool(battle.get("is_wild")):
					var s_side: Object = source.get("side")
					var wild_phaze_ok: bool = bool(battle.get("can_flee")) and not bool(battle.get("is_alpha_battle")) and ((s_side != null and int(s_side.get("id")) == 0) or int(source.get("level")) >= int(t.get("level")))
					did_s = combine_results(did_s, wild_phaze_ok)
				else:
					did_s = combine_results(did_s, int(battle.call("can_switch", t.get("side"))) > 0)
			var mt_eff: String = str(move.get("target", "normal"))
			if mt_eff == "all" and not is_self:
				if ec.has_callback(move_data, "onHitField"):
					did_s = combine_results(did_s, ec.single_event(battle, "HitField", move_data, {}, t, source, move))
			elif (mt_eff == "foeSide" or mt_eff == "allySide") and not is_self:
				if ec.has_callback(move_data, "onHitSide"):
					did_s = combine_results(did_s, ec.single_event(battle, "HitSide", move_data, {}, t.get("side"), source, move))
			else:
				if ec.has_callback(move_data, "onHit"):
					did_s = combine_results(did_s, ec.single_event(battle, "Hit", move_data, {}, t, source, move))
				if not is_self and not is_secondary:
					ec.run_event(battle, "Hit", t, source, move)
			if not is_self and not is_secondary:
				var mv_num: int = int(move.get("id", 0))
				if mv_num == 6 and _is_num(damage[i]) and int(damage[i]) > 0:
					battle.set("payday_coins", int(battle.get("payday_coins")) + 5 * int(source.get("level")))
				elif mv_num == 603:
					battle.set("move_603_used", true)
		if str(move_data.get("selfdestruct", "")) == "ifHit" and not _is_false(damage[i]):
			battle.call("faint", source, source, move)
		if _has_self_switch(move_data):
			if int(battle.call("can_switch", source.get("side"))) > 0:
				did_s = true
			else:
				did_s = combine_results(did_s, false)
		if _is_undef(did_s): did_s = true
		damage[i] = combine_results(damage[i], false if (did_s is String and did_s == EventCoreRef.NULL) else did_s)
		did_any = combine_results(did_any, did_s)

	var has_self_eff: bool = (move_data.get("self", null) is Dictionary) or (not is_self and ec.get_move_effect(move_data).get("self_on_hit", null) is Callable)
	if not _is_hit_val(did_any) and not has_self_eff and str(move_data.get("selfdestruct", "")) == "":
		if not is_self and not is_secondary and _is_false(did_any): battle.call("mark_last_move", "failed", true)
	elif _has_self_switch(move) and int(source.get("hp")) > 0:
		var mid_sw: int = int(move.get("id", 0))
		source.set("switch_flag", mid_sw if mid_sw > 0 else true)
	return damage


static func _has_self_switch(d: Dictionary) -> bool:
	var ss: Variant = d.get("self_switch", false)
	return (ss is bool and bool(ss)) or (ss is String and str(ss) != "")


static func force_switch(battle: Object, damage: Array, targets: Array, source: Object, move: Dictionary) -> Array:
	# sim/battle-actions.ts:1353-1369 (+ wild-battle phazing per Plan §4.1.1)
	var ec: Object = battle.get("event_core")
	if bool(battle.get("is_wild")):
		var s_side: Object = source.get("side")
		var is_player_src: bool = s_side != null and int(s_side.get("id")) == 0
		for i in range(targets.size()):
			var t: Variant = targets[i]
			if t is Object and int((t as Object).get("hp")) > 0 and int(source.get("hp")) > 0:
				if bool(battle.get("can_flee")) and not bool(battle.get("is_alpha_battle")) and (is_player_src or int(source.get("level")) >= int((t as Object).get("level"))):
					var hr: Variant = ec.run_event(battle, "DragOut", t, source, move)
					if not EventCoreRef.is_empty_return(hr):
						battle.call("emit_event", "wild_fled", {"from": battle.call("format_effect_id", move)}, t)
						battle.call("end_wild_battle", "wild_fled", -1)
						return damage
				if str(move.get("damage_class", "")).to_lower() == "status":
					battle.call("mark_last_move", "failed", true)
					damage[i] = false
		return damage
	for i in range(targets.size()):
		var t: Variant = targets[i]
		if t is Object and int((t as Object).get("hp")) > 0 and int(source.get("hp")) > 0 and int(battle.call("can_switch", (t as Object).get("side"))) > 0:
			var hr: Variant = ec.run_event(battle, "DragOut", t, source, move)
			if not EventCoreRef.is_empty_return(hr):
				(t as Object).set("force_switch_flag", true)
			elif _is_false(hr) and str(move.get("damage_class", "")).to_lower() == "status":
				battle.call("mark_last_move", "failed", true)
				damage[i] = false
	return damage


static func self_drops(battle: Object, targets: Array, source: Object, move: Dictionary, move_data: Dictionary, is_secondary: bool = false) -> void:
	# sim/battle-actions.ts:1317-1335
	var ec: Object = battle.get("event_core")
	var rng: Object = battle.get("rng")
	var self_cb: Variant = ec.get_move_effect(move_data).get("self_on_hit", null)
	var has_self_cb: bool = self_cb is Callable and (self_cb as Callable).is_valid()
	for t in targets:
		if _is_false(t) or bool(move.get("self_dropped", false)): continue
		var has_se: bool = move_data.get("self", null) is Dictionary
		if not has_se and not has_self_cb: continue
		var se: Dictionary = (move_data["self"] as Dictionary).duplicate(true) if has_se else {}
		if has_self_cb and not (se.get("callbacks", null) is Dictionary and (se["callbacks"] as Dictionary).has("onHit")):
			var cbs: Dictionary = (se.get("callbacks", {}) as Dictionary).duplicate()
			cbs["onHit"] = self_cb
			se["callbacks"] = cbs
		if not is_secondary and se.get("boosts", null) is Dictionary:
			var roll: int = int(rng.random_int(BattleRandomRef.DRAW_SECONDARY, 0, 99))
			if se.get("chance", null) == null or roll < int(se["chance"]): move_hit(battle, source, source, move, se, is_secondary, true)
			if move.get("multihit", null) == null: move["self_dropped"] = true
		else:
			move_hit(battle, source, source, move, se, is_secondary, true)


static func secondaries(battle: Object, targets: Array, source: Object, move: Dictionary, move_data: Dictionary, is_self: bool = false) -> void:
	# sim/battle-actions.ts:1336-1352
	if not (move_data.get("secondaries", null) is Array): return
	var ec: Object = battle.get("event_core")
	var rng: Object = battle.get("rng")
	var raw_secs: Array = move_data["secondaries"]
	var sec_cb: Variant = ec.get_move_effect(move_data).get("secondary_on_hit", null)
	# Industrial side rule (Plan §5.2, Decision 94): +10pp (cap 100) on secondary status 4/5/6 after ability #32; excludes move #374.
	var industrial_bonus: bool = bool(battle.call("has_place_side_rule", "secondary_status_plus_10pct")) and int(move.get("id", 0)) != 374
	for t in targets:
		if _is_false(t): continue
		var copy: Array = raw_secs.duplicate(true)
		var mod: Variant = ec.run_event(battle, "ModifySecondaries", t, source, move_data, copy)
		for sv in (mod if mod is Array else copy):
			if not (sv is Dictionary): continue
			var s: Dictionary = sv
			if sec_cb is Callable and (sec_cb as Callable).is_valid() and not (s.get("callbacks", null) is Dictionary and (s["callbacks"] as Dictionary).has("onHit")):
				var cbs: Dictionary = (s.get("callbacks", {}) as Dictionary).duplicate()
				cbs["onHit"] = sec_cb
				s["callbacks"] = cbs
			var roll: int = int(rng.random_int(BattleRandomRef.DRAW_SECONDARY, 0, 99))
			var ovf: bool = (s.has("boosts") or s.has("self")) and int(battle.get("gen")) <= 8
			var raw_chance: Variant = s.get("chance", null)
			if raw_chance == null:
				move_hit(battle, t, source, move, s, true, is_self)
			else:
				var eff_chance: int = (int(raw_chance) % 256) if ovf else int(raw_chance)
				if industrial_bonus and int(s.get("status", 0)) in [StatsRef.STATUS_BRN, StatsRef.STATUS_PSN, StatsRef.STATUS_TOX]:
					eff_chance = mini(100, eff_chance + 10)
				if roll < eff_chance:
					move_hit(battle, t, source, move, s, true, is_self)


static func move_hit(battle: Object, targets: Variant, pokemon: Object, move: Dictionary, move_data: Variant = null, is_secondary: bool = false, is_self: bool = false) -> Variant:
	# sim/battle-actions.ts:1370-1377
	var dmgs: Array = spread_move_hit(battle, targets if targets is Array else [targets], pokemon, move, move_data, is_secondary, is_self)[0]
	var rv: Variant = dmgs[0] if not dmgs.is_empty() else EventCoreRef.NO_CHANGE
	return EventCoreRef.NO_CHANGE if (rv is bool and bool(rv)) else rv


static func apply_recoil_damage(battle: Object, damage_dealt: float, move: Dictionary, pokemon: Object) -> Variant:
	# sim/battle-actions.ts:1379-1399 (incl. #720/#796/#835 half-HP recoil)
	var ec: Object = battle.get("event_core")
	var mid: int = int(move.get("id", 0))
	var is_m165: bool = bool(move.get("struggle_recoil", false))
	var is_m835_recoil: bool = not is_m165 and mid == 835
	var is_half_recoil_cond: bool = not is_m165 and not is_m835_recoil and (bool(move.get("half_hp_recoil", false)) or (ec != null and bool(ec.get_move_effect(move).get("half_hp_recoil", false))))
	var dmg: int = -1
	if is_m165:
		dmg = maxi(1, _round_half_up_div(int(pokemon.get("max_hp")), 4))
	elif is_m835_recoil:
		dmg = maxi(1, _round_half_up_div(int(pokemon.get("max_hp")), 2))
	elif is_half_recoil_cond:
		dmg = _round_half_up_div(int(pokemon.get("max_hp")), 2)
	else:
		var r: Variant = move.get("recoil", null)
		if not (r is Array and (r as Array).size() >= 2): return null
		var r_num: int = int((r as Array)[0])
		var r_den: int = int((r as Array)[1])
		# Ruins side rule (Plan §5.2, Decision 94): fraction-of-damage recoil is 1.25x (half-up).
		if bool(battle.call("has_place_side_rule", "recoil_plus_25pct")):
			dmg = maxi(1, _round_half_up_div(int(damage_dealt) * r_num * 5, r_den * 4))
		else:
			dmg = maxi(1, int(floor((damage_dealt * float(r_num)) / float(r_den) + 0.5)))
	var hp_before: int = int(pokemon.get("hp"))
	if is_m165: battle.call("direct_damage", dmg, pokemon, pokemon, {"id": "recoil_165", "effect_type": "Condition"})
	elif is_half_recoil_cond: battle.call("damage", dmg, pokemon, pokemon, {"id": "cond_%d" % mid, "effect_type": "Condition"})
	else:
		var dealt_r: Variant = battle.call("damage", dmg, pokemon, pokemon, {"id": "recoil", "effect_type": "Condition"})
		if _is_num(dealt_r) and int(dealt_r) > 0 and int(pokemon.get("hp")) > 0:
			pokemon.set("recoil_damage_taken", int(pokemon.get("recoil_damage_taken")) + int(dealt_r))
	_check_ee(battle, pokemon, hp_before, pokemon)
	return dmg


static func _mega_384_pid(battle: Object) -> int:
	var sp384: Dictionary = battle.call("lookup_species", 384, "") if (battle != null and battle.has_method("lookup_species")) else AssetDBRef.species(384)
	var mfs: Variant = sp384.get("mega_forms", null)
	if mfs is Array:
		for mf_v in (mfs as Array):
			if mf_v is Dictionary and int((mf_v as Dictionary).get("pokemon_id", 0)) > 0:
				return int((mf_v as Dictionary)["pokemon_id"])
	return 10079


static func compute_mega_evo_target(battle: Object, pokemon: Object) -> int:
	# sim/battle-actions.ts:1869-1887 (Gen 8 + cartridge #384 rule; Z-Moves omitted)
	if pokemon == null:
		return 0
	var b_dex: int = int(pokemon.get("base_species_dex"))
	var b_pid: int = int(pokemon.get("base_pokemon_id"))
	# R8: sim/battle-actions.ts:1870,1876 pokemon.baseSpecies.num/id (384, not 10079) -> base_species_dex / base_pokemon_id
	if b_dex == 384:
		var m384_pid: int = _mega_384_pid(battle)
		if b_pid != m384_pid:
			for bm in (pokemon.get("base_moves") as Array):
				if bm is Dictionary and int((bm as Dictionary).get("move_id", 0)) == 620:
					return m384_pid
	var iid: int = int(pokemon.get("item_id"))
	if iid <= 0:
		return 0
	var mega_v: Variant = AssetDBRef.item_meta(iid).get("mega", null)
	if not (mega_v is Dictionary):
		return 0
	var mega_d: Dictionary = mega_v
	var target_pid: int = int(mega_d.get("pokemon_id", 0))
	# R8: sim/battle-actions.ts:1886-1887 item.megaStone[species.baseSpecies] && !== species.name -> base_species_dex / base_pokemon_id
	if target_pid > 0 and int(mega_d.get("species_dex", 0)) == b_dex and target_pid != b_pid:
		return target_pid
	return 0


static func can_mega_evo(battle: Object, pokemon: Object) -> int:
	# sim/battle-actions.ts:1869-1887 + per-side mega_allowed gate & one-Mega-per-side rule
	if battle == null or pokemon == null:
		return 0
	var s: Variant = pokemon.get("side")
	if not (s is Object):
		return 0
	var s_obj: Object = s
	if bool(s_obj.get("mega_used")):
		return 0
	var side_idx: int = int(s_obj.get("id"))
	if battle.has_method("is_mega_allowed") and not bool(battle.call("is_mega_allowed", side_idx)):
		return 0
	return int(pokemon.get("can_mega_evo_pid"))


static func run_mega_evo(battle: Object, pokemon: Object) -> bool:
	# sim/battle-actions.ts:1898-1916 (Gen 8 speed re-sort runs in BattleState.run_action)
	var mega_pid: int = can_mega_evo(battle, pokemon)
	if mega_pid <= 0:
		return false
	var item_src: Dictionary = pokemon.call("get_item")
	if item_src.is_empty():
		item_src = {"id": "", "effect_type": "Item", "exists": false}
	if not bool(pokemon.call("forme_change", mega_pid, item_src, true)):
		return false
	var s: Object = pokemon.get("side")
	if s != null:
		s.set("mega_used", true)
		for ally in (s.get("pokemon") as Array):
			if ally is Object:
				(ally as Object).set("can_mega_evo_pid", 0)
	battle.get("event_core").run_event(battle, "AfterMega", pokemon)
	return true
