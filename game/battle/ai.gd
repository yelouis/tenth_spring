class_name BattleAI
extends RefCounted

# Tenth Spring single-formula Battle AI (Plan §5.1, Item 119a + Item 122b Decision 93).
# - WILD: uniform random over legal moves/switches.
# - BOSS_LEGENDARY (Rules 1-7) & TACTICAL (Rules 1-8):
#   scores every option from turns-to-knockout via BattleDamage.get_damage() on
#   isolated read-only snapshots (roll 92, crit = false), ZERO draws from live
#   battle.rng, ZERO live mutation, and deterministic lower-slot tie-breaking.
# - All tuning weights/thresholds live in game/config/ai_weights.json.
# ZERO second damage formula anywhere in this file.

const BattleDamage := preload("res://battle/damage.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const StatsRef := preload("res://creatures/stats.gd")
const WearinessRef := preload("res://battle/weariness.gd")

const TIER_WILD: String = "WILD"
const TIER_BOSS_LEGENDARY: String = "BOSS_LEGENDARY"
const TIER_TACTICAL: String = "TACTICAL"
const AI_FIXED_ROLL: int = 92
const AI_WEIGHTS_PATH: String = "res://config/ai_weights.json"
const INF_TTK: int = 99

const PROTECT_MOVE_IDS: Array[int] = [182, 197, 588, 596, 661, 792]
const HALF_HEAL_MOVE_IDS: Array[int] = [105, 135, 208, 303, 355, 456]
const QUARTER_HEAL_MOVE_IDS: Array[int] = [791, 816, 849]
const WEATHER_HEAL_MOVE_IDS: Array[int] = [234, 235, 236]
const POWDER_MOVE_IDS: Array[int] = [77, 78, 79, 147]
const SCREEN_CONDS: Array[String] = ["cond_113", "cond_115", "cond_694"]
const HAZARD_MAX_LAYERS: Dictionary = {"cond_446": 1, "cond_191": 3, "cond_390": 2, "cond_564": 1}
const FALLBACK_SIDE_COND_MOVES: Dictionary = {
	113: "cond_113", 115: "cond_115", 191: "cond_191", 390: "cond_390",
	446: "cond_446", 564: "cond_564", 694: "cond_694",
}
const FALLBACK_WEATHER_MOVES: Dictionary = {240: 1, 241: 2, 201: 3, 258: 4}
const FALLBACK_TERRAIN_MOVES: Dictionary = {604: 1, 580: 2, 581: 3, 678: 4}
const FALLBACK_STATUS_MOVES: Dictionary = {
	47: 2, 77: 5, 78: 1, 79: 2, 86: 1, 92: 6, 95: 2, 137: 1,
	139: 5, 142: 2, 147: 2, 261: 4, 320: 2, 464: 2, 672: 5,
}
const DEFAULT_WEIGHTS: Dictionary = {
	"sure_ko_base": 10000, "sure_ko_moves_first_bonus": 200, "non_sure_ko_base": 1000,
	"ttk_numerator": 2400, "damage_pct_scale": 200, "damage_pct_cap": 199,
	"heal_hp_below_pct": 50, "heal_critical_hp_pct": 25, "heal_base_score": 1800,
	"heal_critical_bonus": 300, "heal_sleep_penalty": 200,
	"status_sleep_score": 1300, "status_burn_score": 1250, "status_paralysis_score": 1250,
	"status_toxic_score": 1150, "status_poison_score": 950, "status_bulky_min_ttk": 3,
	"status_early_max_turn": 3, "status_early_bonus": 200,
	"setup_min_hp_pct": 60, "setup_base_score": 1350, "setup_ttk_cut_bonus": 150,
	"setup_speed_flip_bonus": 200, "setup_speed_only_score": 1450,
	"field_early_max_turn": 2, "field_early_bonus": 500, "field_screen_score": 950,
	"field_screen_match_bonus": 100, "field_weather_score": 920, "field_terrain_score": 920,
	"field_hazard_score": 950, "field_hazard_extra_layer_score": 700,
	"protect_dot_stall_score": 1500, "protect_passive_heal_score": 1450,
	"protect_synergy_bonus": 100, "protect_scout_score": 700, "protect_scout_max_turn": 1,
	"switch_bad_atk_min_ttk": 5, "switch_threat_max_ttk": 2, "switch_min_candidate_survival_ttk": 2,
	"switch_base_score": 2200, "switch_safety_bonus_per_ttk": 100, "switch_offense_bonus": 200,
}

static var _weights_doc_cache: Dictionary = {}
static var _weights_flat_cache: Dictionary = {}


static func load_difficulties(path: String = WearinessRef.DIFFICULTY_PATH) -> Dictionary:
	return WearinessRef.load_difficulties(path)


static func get_difficulty(difficulty_id: String = "standard", path: String = WearinessRef.DIFFICULTY_PATH) -> Dictionary:
	return WearinessRef.get_difficulty(difficulty_id, path)


static func get_tier_for_encounter(difficulty_id: String = "standard", encounter_kind: String = "wild", path: String = WearinessRef.DIFFICULTY_PATH) -> String:
	var diff: Dictionary = get_difficulty(difficulty_id, path)
	var tiers: Variant = diff.get("ai_tiers", {})
	if tiers is Dictionary:
		var k: String = encounter_kind.strip_edges().to_lower()
		if (tiers as Dictionary).has(k):
			return str((tiers as Dictionary)[k])
	return TIER_WILD


static func clear_weights_cache() -> void:
	_weights_doc_cache.clear()
	_weights_flat_cache.clear()


static func load_weights_config(path: String = AI_WEIGHTS_PATH) -> Dictionary:
	if path == AI_WEIGHTS_PATH and not _weights_doc_cache.is_empty():
		return _weights_doc_cache.duplicate(true)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {}
	var doc: Dictionary = parsed as Dictionary
	if path == AI_WEIGHTS_PATH:
		_weights_doc_cache = doc.duplicate(true)
	return doc


static func load_weights(path: String = AI_WEIGHTS_PATH) -> Dictionary:
	if path == AI_WEIGHTS_PATH and not _weights_flat_cache.is_empty():
		return _weights_flat_cache.duplicate()
	var flat: Dictionary = DEFAULT_WEIGHTS.duplicate()
	var entries: Variant = load_weights_config(path).get("weights", {})
	if entries is Dictionary:
		for k in (entries as Dictionary).keys():
			var v: Variant = (entries as Dictionary)[k]
			if v is Dictionary and (v as Dictionary).has("value"):
				flat[str(k)] = int((v as Dictionary)["value"])
			elif v is int or v is float:
				flat[str(k)] = int(v)
	if path == AI_WEIGHTS_PATH:
		_weights_flat_cache = flat.duplicate()
	return flat


static func _make_ai_rng() -> RefCounted:
	return BattleRandomRef.create_policy({
		"damage_roll": AI_FIXED_ROLL, "crit_mode": "never", "accuracy_mode": "always",
		"speed_tie": 0, "all_chances": "never", "move_149": 100, "move_217": 80,
		"move_222": 7, "category_tie": "never",
	})


static func get_legal_move_slots(battle: Object, side_idx: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if battle == null: return out
	var sides: Array = battle.get("sides")
	if side_idx < 0 or side_idx >= sides.size(): return out
	var pkmn: Object = sides[side_idx].call("active_battler")
	if pkmn == null or bool(pkmn.get("fainted")): return out
	var locked: Variant = pkmn.call("get_locked_move")
	if locked != null:
		if locked is String and str(locked) == "recharge":
			out.append({"choice": "move 1", "slot": 0, "move_id": 0, "pseudo_id": "recharge", "is_locked": true, "is_struggle": false})
		else:
			out.append({"choice": "move 1", "slot": 0, "move_id": int(locked), "is_locked": true, "is_struggle": false})
		return out
	var moves_arr: Array = pkmn.get("moves")
	for i in range(moves_arr.size()):
		var ms: Dictionary = moves_arr[i]
		if int(ms.get("pp", 0)) > 0 and not bool(ms.get("disabled", false)):
			out.append({"choice": "move %d" % (i + 1), "slot": i, "move_id": int(ms.get("move_id", 0)), "is_locked": false, "is_struggle": false})
	if out.is_empty():
		out.append({"choice": "move 1", "slot": -1, "move_id": 165, "is_locked": false, "is_struggle": true})
	return out


static func _get_legal_switch_slots(battle: Object, side_idx: int) -> Array[int]:
	var out: Array[int] = []
	if battle == null: return out
	var sides: Array = battle.get("sides")
	if side_idx < 0 or side_idx >= sides.size(): return out
	var s: Object = sides[side_idx]
	var pokes: Array = s.get("pokemon")
	for i in range((s.get("active") as Array).size(), pokes.size()):
		if bool(battle.call("can_battler_enter", pokes[i])):
			out.append(i)
	return out


static func score_move(battle: Object, side_idx: int, move_slot_or_id: int, is_move_id: bool = false, snapshot_battle: Object = null) -> Dictionary:
	# Preserves Item 119a contract: score == exact BattleDamage.get_damage(..., false, 92, true).
	var empty_res: Dictionary = {"move_id": 0, "damage": 0, "score": 0, "immune": false, "type_mod": 0, "is_damaging": false}
	if battle == null: return empty_res
	var snap: Object = snapshot_battle if snapshot_battle != null else battle.call("clone_readonly_snapshot", _make_ai_rng())
	var sides: Array = snap.get("sides")
	if side_idx < 0 or side_idx >= sides.size() or sides.size() < 2: return empty_res
	var snap_atk: Object = sides[side_idx].call("active_battler")
	var snap_def: Object = sides[1 - side_idx].call("active_battler")
	if snap_atk == null or snap_def == null or bool(snap_atk.get("fainted")) or bool(snap_def.get("fainted")): return empty_res
	var mid: int = 0
	if is_move_id:
		mid = move_slot_or_id
	elif move_slot_or_id == -1:
		mid = 165
	else:
		var m_arr: Array = snap_atk.get("moves")
		if move_slot_or_id < 0 or move_slot_or_id >= m_arr.size(): return empty_res
		mid = int((m_arr[move_slot_or_id] as Dictionary).get("move_id", 0))
	empty_res["move_id"] = mid
	if mid <= 0: return empty_res
	var raw_mv: Dictionary = snap.call("lookup_move", mid)
	if raw_mv.is_empty() or str(raw_mv.get("damage_class", "")).to_lower() == "status": return empty_res
	var dmg_res: Dictionary = BattleDamage.get_damage(snap, snap_atk, snap_def, raw_mv.duplicate(true), false, AI_FIXED_ROLL, true)
	var dmg: int = int(dmg_res.get("damage", 0))
	return {"move_id": mid, "damage": dmg, "score": dmg, "immune": bool(dmg_res.get("immune", false)), "type_mod": int(dmg_res.get("type_mod", 0)), "is_damaging": true}


static func score_legal_moves(battle: Object, side_idx: int) -> Array[Dictionary]:
	# Preserves Item 119a contract: exact damage scores for all legal moves.
	var out: Array[Dictionary] = []
	for entry in get_legal_move_slots(battle, side_idx):
		var mid: int = int(entry.get("move_id", 0))
		var sc: Dictionary = score_move(battle, side_idx, mid, true)
		out.append({
			"choice": str(entry["choice"]), "slot": int(entry["slot"]), "move_id": mid,
			"damage": int(sc["damage"]), "score": int(sc["score"]), "immune": bool(sc["immune"]),
			"type_mod": int(sc["type_mod"]), "is_damaging": bool(sc["is_damaging"]),
		})
	return out


static func _calc_ttk(target_hp: int, dmg: int) -> int:
	if dmg <= 0: return INF_TTK
	return 1 if target_hp <= 0 else (target_hp + dmg - 1) / dmg


static func _round_half_up_div(num: int, den: int) -> int:
	return 0 if (den <= 0 or num <= 0) else (num * 2 + den) / (den * 2)


static func _is_grounded(pkmn: Object) -> bool:
	var g: Variant = pkmn.call("is_grounded")
	return g is bool and bool(g)


static func _effective_move_priority(snap: Object, user: Object, target: Object, mv: Dictionary) -> int:
	var pri: int = int(mv.get("priority", 0))
	var ec: Object = snap.get("event_core")
	if ec != null and user != null:
		pri = int(ec.single_event(snap, "ModifyPriority", mv, {}, user, target, null, pri))
		pri = int(ec.run_event(snap, "ModifyPriority", user, target, mv, pri))
	return pri


static func _moves_first(ai_pri: int, ai_act_spe: int, foe_pri: int, foe_act_spe: int) -> bool:
	return ai_pri > foe_pri or (ai_pri == foe_pri and ai_act_spe > foe_act_spe)


static func _suppresses_target_ability(ai: Object, mv: Dictionary) -> bool:
	return bool(mv.get("ignore_ability", false)) or bool(ai.call("has_ability", 104)) or bool(ai.call("has_ability", 163)) or bool(ai.call("has_ability", 164))


static func _bypasses_sub(mv: Dictionary, ai: Object) -> bool:
	return BattleActionsRef._has_flag(mv, "bypasssub") or bool(mv.get("infiltrates", false)) or bool(ai.call("has_ability", 151))


static func _is_cond253_active(snap: Object) -> bool:
	for p in (snap.call("get_all_active", false) as Array):
		if p is Object and ((p as Object).get("volatiles") as Dictionary).has("cond_253"):
			return true
	return false


static func _compute_player_threat(snap: Object, ai_side_idx: int) -> Dictionary:
	var foe_side_idx: int = 1 - ai_side_idx
	var sides: Array = snap.get("sides")
	var ai: Object = sides[ai_side_idx].call("active_battler")
	var foe: Object = sides[foe_side_idx].call("active_battler")
	var out: Dictionary = {"damage": 0, "ttk": INF_TTK, "priority": 0, "is_physical": false, "has_physical_move": false, "move_id": 0}
	if ai == null or foe == null or bool(ai.get("fainted")) or bool(foe.get("fainted")): return out
	var max_dmg: int = 0; var best_pri: int = 0; var best_is_phys: bool = false; var has_phys: bool = false; var best_mid: int = 0
	for entry in get_legal_move_slots(snap, foe_side_idx):
		var mid: int = int(entry.get("move_id", 0))
		if mid <= 0: continue
		var raw_mv: Dictionary = snap.call("lookup_move", mid)
		if raw_mv.is_empty() or str(raw_mv.get("damage_class", "")).to_lower() == "status": continue
		var is_phys: bool = str(raw_mv.get("damage_class", "")).to_lower() == "physical"
		if is_phys: has_phys = true
		var mv_copy: Dictionary = raw_mv.duplicate(true)
		var dmg: int = int((BattleDamage.get_damage(snap, foe, ai, mv_copy, false, AI_FIXED_ROLL, true) as Dictionary).get("damage", 0))
		var pri: int = _effective_move_priority(snap, foe, ai, mv_copy)
		if dmg > max_dmg or (dmg == max_dmg and dmg > 0 and pri > best_pri):
			max_dmg = dmg; best_pri = pri; best_is_phys = is_phys; best_mid = mid
	out["damage"] = max_dmg
	out["ttk"] = _calc_ttk(maxi(1, int(ai.get("hp"))), max_dmg)
	out["priority"] = best_pri
	out["is_physical"] = best_is_phys
	out["has_physical_move"] = has_phys
	out["move_id"] = best_mid
	return out


static func _best_damaging_ttk_on_snapshot(snap: Object, side_idx: int) -> Dictionary:
	var sides: Array = snap.get("sides")
	var atk: Object = sides[side_idx].call("active_battler")
	var def: Object = sides[1 - side_idx].call("active_battler")
	var best_dmg: int = 0; var best_type_mod: int = 0
	if atk == null or def == null or bool(atk.get("fainted")) or bool(def.get("fainted")):
		return {"damage": 0, "ttk": INF_TTK, "type_mod": 0}
	for entry in get_legal_move_slots(snap, side_idx):
		var mid: int = int(entry.get("move_id", 0))
		if mid <= 0: continue
		var raw_mv: Dictionary = snap.call("lookup_move", mid)
		if raw_mv.is_empty() or str(raw_mv.get("damage_class", "")).to_lower() == "status": continue
		var dmg_res: Dictionary = BattleDamage.get_damage(snap, atk, def, raw_mv.duplicate(true), false, AI_FIXED_ROLL, true)
		var dmg: int = int(dmg_res.get("damage", 0))
		if dmg > best_dmg:
			best_dmg = dmg; best_type_mod = int(dmg_res.get("type_mod", 0))
	return {"damage": best_dmg, "ttk": _calc_ttk(maxi(1, int(def.get("hp"))), best_dmg), "type_mod": best_type_mod}


static func _score_damaging_move(dmg: int, target_hp: int, ai_hp: int, ai_pri: int, ai_act_spe: int, foe_act_spe: int, threat: Dictionary, w: Dictionary) -> Dictionary:
	if dmg <= 0:
		return {"score": 0, "ttk": INF_TTK, "rule": "damage_zero", "is_sure_ko": false}
	var ttk: int = _calc_ttk(target_hp, dmg)
	var moves_first: bool = _moves_first(ai_pri, ai_act_spe, int(threat["priority"]), foe_act_spe)
	var survives_hit: bool = int(threat["damage"]) < ai_hp
	var dmg_pct_bonus: int = mini(int(w["damage_pct_cap"]), (dmg * int(w["damage_pct_scale"])) / maxi(1, target_hp))
	if dmg >= target_hp:
		if moves_first or survives_hit:
			return {"score": int(w["sure_ko_base"]) + (int(w["sure_ko_moves_first_bonus"]) if moves_first else 0), "ttk": 1, "rule": "sure_ko", "is_sure_ko": true}
		return {"score": int(w["non_sure_ko_base"]) + dmg_pct_bonus, "ttk": 1, "rule": "non_sure_ko", "is_sure_ko": false}
	return {"score": (int(w["ttk_numerator"]) / ttk) + dmg_pct_bonus, "ttk": ttk, "rule": "ttk", "is_sure_ko": false}


static func _score_heal_move(snap: Object, ai: Object, foe: Object, ai_side: Object, mv: Dictionary, mid: int, ai_pri: int, ai_act_spe: int, foe_act_spe: int, threat: Dictionary, w: Dictionary) -> Dictionary:
	var target_str: String = str(mv.get("target", "normal"))
	var ai_hp: int = int(ai.get("hp"))
	var ai_max_hp: int = maxi(1, int(ai.get("max_hp")))
	var ai_vols: Dictionary = ai.get("volatiles")
	var raw_heal: int = 0; var is_heal_move: bool = false; var is_sleep_heal: bool = false; var is_delayed: bool = false
	var hv: Variant = mv.get("heal", null)

	if hv is Array and (hv as Array).size() >= 2 and target_str in ["self", "allies", "adjacentAllyOrSelf"]:
		is_heal_move = true; raw_heal = _round_half_up_div(ai_max_hp * int((hv as Array)[0]), int((hv as Array)[1]))
	elif mid in HALF_HEAL_MOVE_IDS:
		is_heal_move = true; raw_heal = _round_half_up_div(ai_max_hp, 2)
	elif mid in QUARTER_HEAL_MOVE_IDS:
		is_heal_move = true; raw_heal = _round_half_up_div(ai_max_hp, 4)
	elif mid == 156:
		is_heal_move = true
		var fld: Object = snap.get("field")
		var slp_blocked: bool = int(ai.get("status")) == StatsRef.STATUS_SLP or bool(ai.call("has_ability", 15)) or bool(ai.call("has_ability", 72)) or bool(ai.call("has_ability", 213)) \
			or (_is_grounded(ai) and fld != null and (bool(fld.call("is_terrain", 1, ai)) or bool(fld.call("is_terrain", 3, ai)))) or _is_cond253_active(snap)
		if not slp_blocked:
			raw_heal = ai_max_hp; is_sleep_heal = true
	elif mid in WEATHER_HEAL_MOVE_IDS:
		is_heal_move = true
		var eff_w: int = int(ai.call("effective_weather"))
		raw_heal = (ai_max_hp * 2) / 3 if eff_w == 2 else (ai_max_hp / 4 if eff_w in [1, 3, 4] else ai_max_hp / 2)
	elif mid == 659:
		is_heal_move = true
		var fld659: Object = snap.get("field")
		raw_heal = ((ai_max_hp * 2) / 3) if (fld659 != null and bool(fld659.call("is_weather", 3))) else (ai_max_hp / 2)
	elif mid == 273:
		is_heal_move = true
		if (ai_side.call("get_slot_condition", ai, "cond_273") as Dictionary).is_empty():
			raw_heal = ai_max_hp / 2; is_delayed = true
	elif mid == 668:
		is_heal_move = true
		var ignore_ab: bool = _suppresses_target_ability(ai, mv)
		var blocked: bool = int((foe.get("boosts") as Dictionary).get("atk", 0)) <= -6 or (((foe.get("volatiles") as Dictionary).has("cond_164")) and not _bypasses_sub(mv, ai)) \
			or bool(foe.call("has_ability", 64)) or (not ignore_ab and (bool(foe.call("has_ability", 156)) or bool(foe.call("has_ability", 157))))
		if not blocked: raw_heal = int(foe.call("get_stat", "atk", false, true))
	elif mid == 256:
		is_heal_move = true
		var stk: Variant = ai_vols.get("cond_254", null)
		var layers: int = int((stk as Dictionary).get("layers", 0)) if stk is Dictionary else 0
		raw_heal = ai_max_hp if layers >= 3 else (ai_max_hp / 2 if layers == 2 else (ai_max_hp / 4 if layers == 1 else 0))

	if not is_heal_move: return {"applies": false, "score": 0}
	if ai_vols.has("cond_377") or ai_hp >= ai_max_hp or ai_hp * 100 >= ai_max_hp * int(w["heal_hp_below_pct"]):
		return {"applies": true, "score": 0}
	if raw_heal > 0 and bool(snap.call("has_place_side_rule", "non_ghost_heal_0_75x")) and not bool(ai.call("has_type", "ghost")):
		raw_heal = maxi(1, (raw_heal * 3) / 4)
	if raw_heal <= 0: return {"applies": true, "score": 0}
	var p_dmg: int = int(threat["damage"])
	var heal_first: bool = (not is_delayed) and _moves_first(ai_pri, ai_act_spe, int(threat["priority"]), foe_act_spe)
	if heal_first:
		if mini(ai_max_hp, ai_hp + raw_heal) <= p_dmg: return {"applies": true, "score": 0}
	elif ai_hp <= p_dmg or mini(ai_max_hp, ai_hp - p_dmg + raw_heal) <= p_dmg:
		return {"applies": true, "score": 0}
	var sc: int = int(w["heal_base_score"])
	if ai_hp * 100 < ai_max_hp * int(w["heal_critical_hp_pct"]): sc += int(w["heal_critical_bonus"])
	if is_sleep_heal: sc = maxi(1, sc - int(w["heal_sleep_penalty"]))
	return {"applies": true, "score": sc}


static func _is_target_immune_to_status_move(snap: Object, ai: Object, foe: Object, mv: Dictionary, mid: int, st_id: int, ai_pri: int) -> bool:
	if (foe.get("volatiles") as Dictionary).has("cond_164") and not _bypasses_sub(mv, ai): return true
	var ign: Variant = mv.get("ignore_immunity", null)
	if (ign is bool and not bool(ign)) or mid == 86:
		var imm_mv: Dictionary = mv if str(mv.get("type", "")) != "" else {"type": "electric"}
		if not bool(foe.call("run_immunity", imm_mv, false)): return true
	if BattleActionsRef._has_flag(mv, "powder") or (mid in POWDER_MOVE_IDS):
		if bool(foe.call("has_type", "grass")) or not bool(foe.call("run_status_immunity", "powder")): return true
	if bool(ai.call("has_ability", 158)) and bool(foe.call("has_type", "dark")): return true
	var fld: Object = snap.get("field")
	if ai_pri > 0 and fld != null and bool(fld.call("is_terrain", 4, foe)) and _is_grounded(foe): return true
	var ignore_ab: bool = _suppresses_target_ability(ai, mv)
	if not ignore_ab:
		if BattleActionsRef._has_flag(mv, "reflectable") and bool(foe.call("has_ability", 156)): return true
		if BattleActionsRef._has_flag(mv, "sound") and bool(foe.call("has_ability", 43)): return true
		var mtype: String = str(mv.get("type", "")).to_lower()
		if mtype == "electric" and (bool(foe.call("has_ability", 10)) or bool(foe.call("has_ability", 31)) or bool(foe.call("has_ability", 78))): return true
		if mtype == "fire" and bool(foe.call("has_ability", 18)): return true
		if mtype == "grass" and bool(foe.call("has_ability", 157)): return true
	if not (bool(ai.call("has_ability", 212)) and (st_id == StatsRef.STATUS_PSN or st_id == StatsRef.STATUS_TOX)):
		var imm_key: String = "status:%d" % (StatsRef.STATUS_PSN if st_id == StatsRef.STATUS_TOX else st_id)
		if not bool(foe.call("run_status_immunity", imm_key)): return true
	var ec: Object = snap.get("event_core")
	if ec != null:
		var ev_mv: Dictionary = mv.duplicate(true)
		ev_mv["effect_type"] = "Move"
		if bool(ai.call("has_ability", 151)): ev_mv["infiltrates"] = true
		if ignore_ab: ev_mv["ignore_ability"] = true
		snap.call("set_active_move", ev_mv, ai, foe)
		var st_eff: Dictionary = ec.get_effect("status:%d" % st_id)
		if st_eff.is_empty(): st_eff = {"id": "status:%d" % st_id, "effect_type": "Status"}
		var set_res: Variant = ec.run_event(snap, "SetStatus", foe, ai, ev_mv, st_eff)
		snap.call("clear_active_move", true)
		if EventCoreRef.is_empty_return(set_res): return true
	return false


static func _score_status_move(snap: Object, ai: Object, foe: Object, mv: Dictionary, mid: int, ai_pri: int, best_dmg_ttk: int, threat: Dictionary, w: Dictionary) -> Dictionary:
	if str(mv.get("target", "normal")) in ["self", "allySide", "allies", "allyTeam"]:
		return {"applies": false, "score": 0}
	var st_id: int = int(mv.get("status", 0))
	if st_id == 0 and FALLBACK_STATUS_MOVES.has(mid): st_id = int(FALLBACK_STATUS_MOVES[mid])
	if st_id == 0 and mid == 281:
		if (foe.get("volatiles") as Dictionary).has("cond_281"): return {"applies": true, "score": 0}
		st_id = StatsRef.STATUS_SLP
	if not (st_id in [StatsRef.STATUS_PAR, StatsRef.STATUS_SLP, StatsRef.STATUS_BRN, StatsRef.STATUS_PSN, StatsRef.STATUS_TOX]):
		return {"applies": false, "score": 0}
	if int(foe.get("status")) != StatsRef.STATUS_NONE or _is_target_immune_to_status_move(snap, ai, foe, mv, mid, st_id, ai_pri):
		return {"applies": true, "score": 0}
	var base_sc: int = 0
	if st_id == StatsRef.STATUS_SLP:
		base_sc = int(w["status_sleep_score"])
	elif st_id == StatsRef.STATUS_BRN:
		var foe_ss: Dictionary = foe.get("stored_stats")
		if bool(threat["is_physical"]) or (bool(threat["has_physical_move"]) and int(foe_ss.get("atk", 1)) >= int(foe_ss.get("spa", 1)) and int(threat["damage"]) == 0):
			base_sc = int(w["status_burn_score"])
	elif st_id == StatsRef.STATUS_PAR:
		var fld: Object = snap.get("field")
		if (fld == null or not bool(fld.call("is_trick_room_active"))) and int(foe.call("get_stat", "spe", false, false)) > int(ai.call("get_stat", "spe", false, false)):
			base_sc = int(w["status_paralysis_score"])
	elif st_id == StatsRef.STATUS_TOX and best_dmg_ttk >= int(w["status_bulky_min_ttk"]):
		base_sc = int(w["status_toxic_score"])
	elif st_id == StatsRef.STATUS_PSN and best_dmg_ttk >= int(w["status_bulky_min_ttk"]):
		base_sc = int(w["status_poison_score"])
	if base_sc <= 0: return {"applies": true, "score": 0}
	if int(snap.get("turn")) <= int(w["status_early_max_turn"]): base_sc += int(w["status_early_bonus"])
	return {"applies": true, "score": base_sc}


static func _extract_self_boosts(ai: Object, mv: Dictionary, mid: int) -> Dictionary:
	if not (str(mv.get("target", "normal")) in ["self", "allies", "adjacentAllyOrSelf"]): return {}
	var raw_b: Variant = mv.get("boosts", null)
	var bmap: Dictionary = (raw_b as Dictionary).duplicate() if (raw_b is Dictionary and not (raw_b as Dictionary).is_empty()) else {}
	if mid == 74 and int(ai.call("effective_weather")) == 2: bmap = {"atk": 2, "spa": 2}
	elif mid == 850 and bmap.is_empty(): bmap = {"spa": 1, "spd": 1}
	for k in ["atk", "spa", "spe", "def", "spd"]:
		if int(bmap.get(k, 0)) > 0: return bmap
	return {}


static func _score_setup_move(battle: Object, side_idx: int, ai: Object, mv: Dictionary, mid: int, current_best_ttk: int, ai_act_spe: int, foe_act_spe: int, threat: Dictionary, w: Dictionary) -> Dictionary:
	var bmap: Dictionary = _extract_self_boosts(ai, mv, mid)
	if bmap.is_empty(): return {"applies": false, "score": 0}
	var ai_hp: int = int(ai.get("hp"))
	if ai_hp * 100 < maxi(1, int(ai.get("max_hp"))) * int(w["setup_min_hp_pct"]) or int(threat["damage"]) >= ai_hp:
		return {"applies": true, "score": 0}
	var boost_snap: Object = battle.call("clone_readonly_snapshot", _make_ai_rng())
	var b_ai: Object = (boost_snap.get("sides") as Array)[side_idx].call("active_battler")
	if b_ai == null: return {"applies": true, "score": 0}
	var b_res: Variant = boost_snap.call("boost", bmap, b_ai, b_ai, mv.duplicate(true))
	if not (b_res is bool and bool(b_res)): return {"applies": true, "score": 0}
	b_ai.call("update_speed")
	if (int(bmap.get("def", 0)) < 0 or int(bmap.get("spd", 0)) < 0) and int(_compute_player_threat(boost_snap, side_idx)["damage"]) >= ai_hp:
		return {"applies": true, "score": 0}
	var boosted_ttk: int = int(_best_damaging_ttk_on_snapshot(boost_snap, side_idx)["ttk"])
	var ttk_cut: int = (current_best_ttk - boosted_ttk) if (current_best_ttk < INF_TTK and boosted_ttk < current_best_ttk) else 0
	var speed_flipped: bool = (current_best_ttk < INF_TTK) and (ai_act_spe <= foe_act_spe) and (int(b_ai.call("get_action_speed")) > foe_act_spe)
	if ttk_cut <= 0 and not speed_flipped: return {"applies": true, "score": 0}
	if ttk_cut > 0:
		return {"applies": true, "score": int(w["setup_base_score"]) + int(w["setup_ttk_cut_bonus"]) * mini(3, ttk_cut) + (int(w["setup_speed_flip_bonus"]) if speed_flipped else 0)}
	return {"applies": true, "score": int(w["setup_speed_only_score"])}


static func _score_field_side_move(snap: Object, ai: Object, foe: Object, ai_side: Object, foe_side: Object, mv: Dictionary, mid: int, threat: Dictionary, w: Dictionary) -> Dictionary:
	var early_bonus: int = int(w["field_early_bonus"]) if int(snap.get("turn")) <= int(w["field_early_max_turn"]) else 0
	var fld: Object = snap.get("field")
	var sc_id: String = str(mv.get("side_condition", ""))
	if sc_id == "" and FALLBACK_SIDE_COND_MOVES.has(mid): sc_id = str(FALLBACK_SIDE_COND_MOVES[mid])

	if sc_id in SCREEN_CONDS:
		if not (ai_side.call("get_side_condition", sc_id) as Dictionary).is_empty(): return {"applies": true, "score": 0}
		if (sc_id == "cond_113" or sc_id == "cond_115") and not (ai_side.call("get_side_condition", "cond_694") as Dictionary).is_empty(): return {"applies": true, "score": 0}
		if sc_id == "cond_694" and (fld == null or not bool(fld.call("is_weather", 4))): return {"applies": true, "score": 0}
		var match_b: int = int(w["field_screen_match_bonus"]) if (sc_id == "cond_694" or (sc_id == "cond_115" and bool(threat["is_physical"])) or (sc_id == "cond_113" and int(threat["damage"]) > 0 and not bool(threat["is_physical"]))) else 0
		return {"applies": true, "score": int(w["field_screen_score"]) + match_b + early_bonus}

	if HAZARD_MAX_LAYERS.has(sc_id):
		if int(snap.call("can_switch", foe_side)) <= 0 or (not _suppresses_target_ability(ai, mv) and bool(foe.call("has_ability", 156))):
			return {"applies": true, "score": 0}
		var cur_data: Dictionary = foe_side.call("get_side_condition_data", sc_id)
		var cur_layers: int = 0 if cur_data.is_empty() else maxi(1, int(cur_data.get("layers", 1)))
		if cur_layers >= int(HAZARD_MAX_LAYERS[sc_id]): return {"applies": true, "score": 0}
		return {"applies": true, "score": (int(w["field_hazard_extra_layer_score"]) if cur_layers > 0 else int(w["field_hazard_score"])) + early_bonus}

	var w_id: int = int(mv.get("weather", 0))
	if w_id <= 0 and FALLBACK_WEATHER_MOVES.has(mid): w_id = int(FALLBACK_WEATHER_MOVES[mid])
	if w_id > 0:
		if fld == null or int(fld.get("weather_id")) == w_id or bool(fld.call("suppressing_weather")): return {"applies": true, "score": 0}
		return {"applies": true, "score": int(w["field_weather_score"]) + early_bonus}

	var t_id: int = int(mv.get("terrain", 0))
	if t_id <= 0 and FALLBACK_TERRAIN_MOVES.has(mid): t_id = int(FALLBACK_TERRAIN_MOVES[mid])
	if t_id > 0:
		if fld == null or int(fld.get("terrain_id")) == t_id: return {"applies": true, "score": 0}
		return {"applies": true, "score": int(w["field_terrain_score"]) + early_bonus}
	return {"applies": false, "score": 0}


static func _score_protect_move(snap: Object, ai: Object, foe: Object, ai_side: Object, mid: int, w: Dictionary) -> Dictionary:
	if not (mid in PROTECT_MOVE_IDS): return {"applies": false, "score": 0}
	var ai_vols: Dictionary = ai.get("volatiles")
	var last_mid: int = int((ai.get("last_move") as Dictionary).get("id", 0))
	var last_used_mid: int = int((ai.get("last_move_used") as Dictionary).get("id", 0))
	if ai_vols.has("stall") or (last_mid in BattleActionsRef.STALL_MOVE_IDS) or (last_used_mid in BattleActionsRef.STALL_MOVE_IDS):
		return {"applies": true, "score": 0}
	var foe_st: int = int(foe.get("status"))
	var has_dot: bool = (not bool(foe.call("has_ability", 98))) and (((foe_st in [StatsRef.STATUS_BRN, StatsRef.STATUS_PSN, StatsRef.STATUS_TOX]) and not ((foe_st == StatsRef.STATUS_PSN or foe_st == StatsRef.STATUS_TOX) and bool(foe.call("has_ability", 90)))) or (foe.get("volatiles") as Dictionary).has("cond_73"))
	var fld: Object = snap.get("field")
	var has_passive: bool = int(ai.get("hp")) < int(ai.get("max_hp")) and (
		bool(ai.call("has_item", 211)) or (bool(ai.call("has_item", 258)) and bool(ai.call("has_type", "poison")))
		or ai_vols.has("cond_392") or ai_vols.has("cond_275")
		or (fld != null and bool(fld.call("is_terrain", 2, ai)) and _is_grounded(ai))
		or not (ai_side.call("get_slot_condition", ai, "cond_273") as Dictionary).is_empty()
	)
	if has_dot and has_passive:
		return {"applies": true, "score": maxi(int(w["protect_dot_stall_score"]), int(w["protect_passive_heal_score"])) + int(w["protect_synergy_bonus"])}
	if has_dot: return {"applies": true, "score": int(w["protect_dot_stall_score"])}
	if has_passive: return {"applies": true, "score": int(w["protect_passive_heal_score"])}
	if int(snap.get("turn")) <= int(w["protect_scout_max_turn"]): return {"applies": true, "score": int(w["protect_scout_score"])}
	return {"applies": true, "score": 0}


static func _is_on_switch_cooldown(battle: Object, pkmn: Object) -> bool:
	var act_turns: int = int(pkmn.get("active_turns"))
	return bool(pkmn.get("newly_switched")) or act_turns <= 0 or (int(battle.get("turn")) > 1 and act_turns <= 1)


static func _evaluate_bench_candidate(battle: Object, side_idx: int, bench_slot: int) -> Dictionary:
	var sw_snap: Object = battle.call("clone_readonly_snapshot", _make_ai_rng())
	var sw_side: Object = (sw_snap.get("sides") as Array)[side_idx]
	var sw_pokes: Array = sw_side.get("pokemon")
	var sw_act_arr: Array = sw_side.get("active")
	var old_act: Object = sw_act_arr[0] if not sw_act_arr.is_empty() else null
	var cand: Object = sw_pokes[bench_slot]
	if old_act != null:
		old_act.set("is_active", false); old_act.set("is_started", false); old_act.set("slot", bench_slot)
	cand.set("is_active", true); cand.set("is_started", true); cand.set("slot", 0)
	cand.call("clear_boosts")
	if bool(sw_snap.get("weariness_enabled")) and WearinessRef.is_weary(int(cand.get("stamina"))):
		cand.call("boost_by", {"spe": -1})
	sw_pokes[0] = cand; sw_pokes[bench_slot] = old_act
	if sw_act_arr.is_empty(): sw_act_arr.append(cand)
	else: sw_act_arr[0] = cand
	cand.call("update_speed")
	var cand_threat: Dictionary = _compute_player_threat(sw_snap, side_idx)
	var cand_off: Dictionary = _best_damaging_ttk_on_snapshot(sw_snap, side_idx)
	var p_dmg: int = int(cand_threat["damage"])
	return {
		"choice": "switch %d" % (bench_slot + 1), "slot": bench_slot, "move_id": 0,
		"player_max_dmg": p_dmg, "player_ttk": int(cand_threat["ttk"]),
		"player_dmg_pct": (p_dmg * 100) / maxi(1, int(cand.get("hp"))),
		"best_dmg": int(cand_off["damage"]), "best_ttk": int(cand_off["ttk"]),
		"score": 0, "eligible": false, "rule": "switch",
	}


static func _is_better_bench(a: Dictionary, b: Dictionary) -> bool:
	if int(a["player_ttk"]) != int(b["player_ttk"]): return int(a["player_ttk"]) > int(b["player_ttk"])
	if int(a["best_ttk"]) != int(b["best_ttk"]): return int(a["best_ttk"]) < int(b["best_ttk"])
	if int(a["player_dmg_pct"]) != int(b["player_dmg_pct"]): return int(a["player_dmg_pct"]) < int(b["player_dmg_pct"])
	if int(a["best_dmg"]) != int(b["best_dmg"]): return int(a["best_dmg"]) > int(b["best_dmg"])
	return int(a["slot"]) < int(b["slot"])


static func _pick_best_forced_switch(battle: Object, side_idx: int, sw_slots: Array[int]) -> Dictionary:
	var best: Dictionary = {}
	for slot_idx in sw_slots:
		var cand: Dictionary = _evaluate_bench_candidate(battle, side_idx, slot_idx)
		if best.is_empty() or _is_better_bench(cand, best): best = cand
	return best


static func evaluate_options(battle: Object, side_idx: int, tier: String = TIER_TACTICAL, weights_override: Dictionary = {}) -> Dictionary:
	var norm_tier: String = tier.strip_edges().to_upper()
	if norm_tier == "": norm_tier = TIER_TACTICAL
	var w: Dictionary = load_weights()
	for k in weights_override.keys(): w[str(k)] = int(weights_override[k])
	var empty_eval: Dictionary = {
		"tier": norm_tier, "moves": [], "switches": [], "on_switch_cooldown": false,
		"player_threat": {"damage": 0, "ttk": INF_TTK, "priority": 0, "is_physical": false, "has_physical_move": false, "move_id": 0},
		"best": {"choice": "pass", "slot": -1, "move_id": 0, "score": 0, "damage": 0, "rule": "pass", "ttk": INF_TTK},
	}
	if battle == null: return empty_eval
	var snap: Object = battle.call("clone_readonly_snapshot", _make_ai_rng())
	var sides: Array = snap.get("sides")
	if side_idx < 0 or side_idx >= sides.size() or sides.size() < 2: return empty_eval
	var ai_side: Object = sides[side_idx]; var foe_side: Object = sides[1 - side_idx]
	var ai: Object = ai_side.call("active_battler"); var foe: Object = foe_side.call("active_battler")
	if ai == null or foe == null or bool(ai.get("fainted")) or bool(foe.get("fainted")): return empty_eval
	var legal: Array[Dictionary] = get_legal_move_slots(snap, side_idx)
	if legal.is_empty(): return empty_eval

	var threat: Dictionary = _compute_player_threat(snap, side_idx)
	var ai_hp: int = maxi(1, int(ai.get("hp"))); var foe_hp: int = maxi(1, int(foe.get("hp")))
	var ai_act_spe: int = int(ai.call("get_action_speed")); var foe_act_spe: int = int(foe.call("get_action_speed"))

	# Pass 1: score all damaging moves via BattleDamage.get_damage.
	var move_entries: Array[Dictionary] = []
	var best_dmg: int = 0; var best_dmg_ttk: int = INF_TTK; var best_dmg_type_mod: int = 0; var has_damaging: bool = false
	for entry in legal:
		var mid: int = int(entry.get("move_id", 0))
		var raw_mv: Dictionary = snap.call("lookup_move", mid) if mid > 0 else {}
		var is_status: bool = raw_mv.is_empty() or str(raw_mv.get("damage_class", "")).to_lower() == "status"
		var mv_copy: Dictionary = raw_mv.duplicate(true)
		var ai_pri: int = _effective_move_priority(snap, ai, foe, mv_copy) if not mv_copy.is_empty() else 0
		var rec: Dictionary = {
			"choice": str(entry["choice"]), "slot": int(entry["slot"]), "move_id": mid,
			"damage": 0, "score": 0, "rule": "none", "ttk": INF_TTK, "immune": false,
			"type_mod": 0, "is_damaging": not is_status, "is_sure_ko": false, "_mv": mv_copy, "_pri": ai_pri,
		}
		if not is_status:
			has_damaging = true
			var dmg_res: Dictionary = BattleDamage.get_damage(snap, ai, foe, mv_copy, false, AI_FIXED_ROLL, true)
			var dmg: int = int(dmg_res.get("damage", 0)); var tmod: int = int(dmg_res.get("type_mod", 0))
			var sc_d: Dictionary = _score_damaging_move(dmg, foe_hp, ai_hp, ai_pri, ai_act_spe, foe_act_spe, threat, w)
			rec["damage"] = dmg; rec["immune"] = bool(dmg_res.get("immune", false)); rec["type_mod"] = tmod
			rec["score"] = int(sc_d["score"]); rec["ttk"] = int(sc_d["ttk"]); rec["rule"] = str(sc_d["rule"]); rec["is_sure_ko"] = bool(sc_d["is_sure_ko"])
			if dmg > best_dmg:
				best_dmg = dmg; best_dmg_ttk = int(sc_d["ttk"]); best_dmg_type_mod = tmod
		move_entries.append(rec)

	# Pass 2: score non-damaging moves (Rules 3-7).
	for rec in move_entries:
		var mv_d: Dictionary = rec["_mv"]; var ai_pri: int = int(rec["_pri"])
		rec.erase("_mv"); rec.erase("_pri")
		if bool(rec["is_damaging"]) or mv_d.is_empty(): continue
		var mid: int = int(rec["move_id"])
		var best_nd_sc: int = 0; var best_nd_rule: String = "status_none"
		var r7: Dictionary = _score_protect_move(snap, ai, foe, ai_side, mid, w)
		if bool(r7["applies"]):
			best_nd_sc = int(r7["score"]); best_nd_rule = "protect"
		else:
			var r3: Dictionary = _score_heal_move(snap, ai, foe, ai_side, mv_d, mid, ai_pri, ai_act_spe, foe_act_spe, threat, w)
			if bool(r3["applies"]) and int(r3["score"]) >= best_nd_sc: best_nd_sc = int(r3["score"]); best_nd_rule = "heal"
			var r4: Dictionary = _score_status_move(snap, ai, foe, mv_d, mid, ai_pri, best_dmg_ttk, threat, w)
			if bool(r4["applies"]) and (int(r4["score"]) > best_nd_sc or best_nd_rule == "status_none"): best_nd_sc = int(r4["score"]); best_nd_rule = "status"
			var r5: Dictionary = _score_setup_move(battle, side_idx, ai, mv_d, mid, best_dmg_ttk, ai_act_spe, foe_act_spe, threat, w)
			if bool(r5["applies"]) and (int(r5["score"]) > best_nd_sc or best_nd_rule == "status_none"): best_nd_sc = int(r5["score"]); best_nd_rule = "setup"
			var r6: Dictionary = _score_field_side_move(snap, ai, foe, ai_side, foe_side, mv_d, mid, threat, w)
			if bool(r6["applies"]) and (int(r6["score"]) > best_nd_sc or best_nd_rule == "status_none"): best_nd_sc = int(r6["score"]); best_nd_rule = "field"
		rec["score"] = best_nd_sc; rec["rule"] = best_nd_rule

	# Rule 9 deterministic move selection: lower slot wins ties (strict >).
	var best_opt: Dictionary = move_entries[0]
	for i in range(1, move_entries.size()):
		if int(move_entries[i]["score"]) > int(best_opt["score"]): best_opt = move_entries[i]

	# Rule 8: Voluntary switching (TACTICAL ONLY, never on turn after switching in).
	var on_cooldown: bool = _is_on_switch_cooldown(battle, ai)
	var switch_entries: Array[Dictionary] = []
	var is_locked_only: bool = (legal.size() == 1 and bool(legal[0].get("is_locked", false)))
	if norm_tier == TIER_TACTICAL and not is_locked_only and not bool(ai.get("trapped")) and ai.call("get_locked_move") == null and not on_cooldown:
		var sw_slots: Array[int] = _get_legal_switch_slots(battle, side_idx)
		var bad_offense: bool = (not has_damaging) or (best_dmg == 0) or (best_dmg_type_mod < 0) or (best_dmg_ttk >= int(w["switch_bad_atk_min_ttk"]))
		var quick_threat: bool = int(threat["damage"]) > 0 and int(threat["ttk"]) <= int(w["switch_threat_max_ttk"])
		if not sw_slots.is_empty() and int(best_opt["score"]) < int(w["sure_ko_base"]) and bad_offense and quick_threat:
			var best_sw: Dictionary = {}; var active_p_ttk: int = int(threat["ttk"])
			for slot_idx in sw_slots:
				var cand: Dictionary = _evaluate_bench_candidate(battle, side_idx, slot_idx)
				var c_pttk: int = int(cand["player_ttk"]); var c_bttk: int = int(cand["best_ttk"])
				var eligible: bool = c_pttk >= int(w["switch_min_candidate_survival_ttk"]) and c_pttk > active_p_ttk and (c_bttk < best_dmg_ttk or c_pttk >= active_p_ttk + 2)
				cand["eligible"] = eligible
				if eligible:
					cand["score"] = int(w["switch_base_score"]) + int(w["switch_safety_bonus_per_ttk"]) * mini(4, c_pttk - active_p_ttk) + (int(w["switch_offense_bonus"]) if c_bttk < best_dmg_ttk else 0)
					if best_sw.is_empty() or _is_better_bench(cand, best_sw): best_sw = cand
				switch_entries.append(cand)
			if not best_sw.is_empty() and int(best_sw["score"]) > int(best_opt["score"]):
				best_opt = {"choice": str(best_sw["choice"]), "slot": int(best_sw["slot"]), "move_id": 0, "score": int(best_sw["score"]), "damage": 0, "rule": "switch", "ttk": int(best_sw["best_ttk"])}

	return {"tier": norm_tier, "moves": move_entries, "switches": switch_entries, "player_threat": threat, "on_switch_cooldown": on_cooldown, "best": best_opt}


static func _pick_index(count: int, rng: Variant, deterministic_first: bool) -> int:
	if count <= 1 or deterministic_first: return 0
	if rng is RandomNumberGenerator: return (rng as RandomNumberGenerator).randi_range(0, count - 1)
	var local_rng := RandomNumberGenerator.new()
	if rng is int: local_rng.seed = int(rng)
	else: local_rng.randomize()
	return local_rng.randi_range(0, count - 1)


static func choose_action(battle: Object, side_idx: int, tier: String = TIER_WILD, rng: Variant = null) -> Dictionary:
	var norm_tier: String = tier.strip_edges().to_upper()
	if norm_tier == "": norm_tier = TIER_WILD
	var pass_res: Dictionary = {"choice": "pass", "slot": -1, "move_id": 0, "tier": norm_tier, "score": 0, "damage": 0, "rule": "pass", "ttk": INF_TTK, "scores": [], "switches": []}
	if battle == null: return pass_res
	var sides: Array = battle.get("sides")
	if side_idx < 0 or side_idx >= sides.size(): return pass_res
	var side: Object = sides[side_idx]
	if str(side.get("request_state")) == "switch":
		var sw_slots: Array[int] = _get_legal_switch_slots(battle, side_idx)
		if sw_slots.is_empty(): return pass_res
		if norm_tier == TIER_TACTICAL:
			var best_sw: Dictionary = _pick_best_forced_switch(battle, side_idx, sw_slots)
			return {"choice": str(best_sw["choice"]), "slot": int(best_sw["slot"]), "move_id": 0, "tier": norm_tier, "score": 0, "damage": 0, "rule": "forced_switch", "ttk": int(best_sw["best_ttk"]), "scores": [], "switches": [best_sw]}
		var sw_idx: int = sw_slots[_pick_index(sw_slots.size(), rng, norm_tier != TIER_WILD)]
		return {"choice": "switch %d" % (sw_idx + 1), "slot": sw_idx, "move_id": 0, "tier": norm_tier, "score": 0, "damage": 0, "rule": "forced_switch", "ttk": INF_TTK, "scores": [], "switches": []}

	var legal: Array[Dictionary] = get_legal_move_slots(battle, side_idx)
	if legal.is_empty(): return pass_res
	if norm_tier == TIER_WILD:
		var picked: Dictionary = legal[_pick_index(legal.size(), rng, false)]
		return {"choice": str(picked["choice"]), "slot": int(picked["slot"]), "move_id": int(picked["move_id"]), "tier": TIER_WILD, "score": 0, "damage": 0, "rule": "wild_random", "ttk": INF_TTK, "scores": [], "switches": []}

	var ev: Dictionary = evaluate_options(battle, side_idx, norm_tier)
	var best: Dictionary = ev["best"]
	return {
		"choice": str(best["choice"]), "slot": int(best["slot"]), "move_id": int(best["move_id"]),
		"tier": norm_tier, "score": int(best["score"]), "damage": int(best.get("damage", 0)),
		"rule": str(best.get("rule", "none")), "ttk": int(best.get("ttk", INF_TTK)),
		"scores": ev["moves"], "switches": ev["switches"],
	}


static func choose_move(battle: Object, side_idx: int, tier: String = TIER_WILD, rng: Variant = null) -> String:
	return str(choose_action(battle, side_idx, tier, rng).get("choice", "move 1"))
