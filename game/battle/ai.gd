class_name BattleAI
extends RefCounted

# Tenth Spring single-formula Battle AI (Plan §5.1, Item 119a).
# - WILD: uniform random over legal moves.
# - BOSS_LEGENDARY & TACTICAL (119a damage-only; non-damaging scoring waits on Decision 93 / 119b):
#   scores moves by calling BattleDamage.get_damage() on an isolated read-only battle snapshot
#   with a deterministic scripted BattleRandom (fixed roll 92, crit = false).
# ZERO second damage formula anywhere in this file.

const BattleDamage := preload("res://battle/damage.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const WearinessRef := preload("res://battle/weariness.gd")

const TIER_WILD: String = "WILD"
const TIER_BOSS_LEGENDARY: String = "BOSS_LEGENDARY"
const TIER_TACTICAL: String = "TACTICAL"
const AI_FIXED_ROLL: int = 92


static func load_difficulties(path: String = WearinessRef.DIFFICULTY_PATH) -> Dictionary:
	return WearinessRef.load_difficulties(path)


static func get_difficulty(difficulty_id: String = "standard", path: String = WearinessRef.DIFFICULTY_PATH) -> Dictionary:
	return WearinessRef.get_difficulty(difficulty_id, path)


static func get_tier_for_encounter(
	difficulty_id: String = "standard",
	encounter_kind: String = "wild",
	path: String = WearinessRef.DIFFICULTY_PATH
) -> String:
	var diff: Dictionary = get_difficulty(difficulty_id, path)
	var tiers: Variant = diff.get("ai_tiers", {})
	if tiers is Dictionary:
		var k: String = encounter_kind.strip_edges().to_lower()
		if (tiers as Dictionary).has(k):
			return str((tiers as Dictionary)[k])
	return TIER_WILD


static func _make_ai_rng() -> RefCounted:
	return BattleRandomRef.create_policy({
		"damage_roll": AI_FIXED_ROLL,
		"crit_mode": "never",
		"accuracy_mode": "always",
		"speed_tie": 0,
		"all_chances": "never",
		"move_149": 100,
		"move_217": 80,
		"move_222": 7,
		"category_tie": "never",
	})


static func get_legal_move_slots(battle: Object, side_idx: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if battle == null:
		return out
	var sides: Array = battle.get("sides")
	if side_idx < 0 or side_idx >= sides.size():
		return out
	var side: Object = sides[side_idx]
	var pkmn: Object = side.call("active_battler")
	if pkmn == null or bool(pkmn.get("fainted")):
		return out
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
			out.append({
				"choice": "move %d" % (i + 1),
				"slot": i,
				"move_id": int(ms.get("move_id", 0)),
				"is_locked": false,
				"is_struggle": false,
			})
	if out.is_empty():
		out.append({"choice": "move 1", "slot": -1, "move_id": 165, "is_locked": false, "is_struggle": true})
	return out


static func _get_legal_switch_slots(battle: Object, side_idx: int) -> Array[int]:
	var out: Array[int] = []
	if battle == null:
		return out
	var sides: Array = battle.get("sides")
	if side_idx < 0 or side_idx >= sides.size():
		return out
	var s: Object = sides[side_idx]
	var active_count: int = (s.get("active") as Array).size()
	var pokes: Array = s.get("pokemon")
	for i in range(active_count, pokes.size()):
		if bool(battle.call("can_battler_enter", pokes[i])):
			out.append(i)
	return out


static func score_move(
	battle: Object,
	side_idx: int,
	move_slot_or_id: int,
	is_move_id: bool = false,
	snapshot_battle: Object = null
) -> Dictionary:
	var empty_res: Dictionary = {
		"move_id": 0,
		"damage": 0,
		"score": 0,
		"immune": false,
		"type_mod": 0,
		"is_damaging": false,
	}
	if battle == null:
		return empty_res
	var snap: Object = snapshot_battle if snapshot_battle != null else battle.call("clone_readonly_snapshot", _make_ai_rng())
	var sides: Array = snap.get("sides")
	if side_idx < 0 or side_idx >= sides.size() or sides.size() < 2:
		return empty_res
	var snap_atk: Object = sides[side_idx].call("active_battler")
	var snap_def: Object = sides[1 - side_idx].call("active_battler")
	if snap_atk == null or snap_def == null or bool(snap_atk.get("fainted")) or bool(snap_def.get("fainted")):
		return empty_res
	var mid: int = 0
	if is_move_id:
		mid = move_slot_or_id
	elif move_slot_or_id == -1:
		mid = 165
	else:
		var m_arr: Array = snap_atk.get("moves")
		if move_slot_or_id < 0 or move_slot_or_id >= m_arr.size():
			return empty_res
		mid = int((m_arr[move_slot_or_id] as Dictionary).get("move_id", 0))
	empty_res["move_id"] = mid
	if mid <= 0:
		return empty_res
	var raw_mv: Dictionary = snap.call("lookup_move", mid)
	if raw_mv.is_empty():
		return empty_res
	if str(raw_mv.get("damage_class", "")).to_lower() == "status":
		return empty_res
	var mv_copy: Dictionary = raw_mv.duplicate(true)
	var dmg_res: Dictionary = BattleDamage.get_damage(snap, snap_atk, snap_def, mv_copy, false, AI_FIXED_ROLL, true)
	var dmg: int = int(dmg_res.get("damage", 0))
	return {
		"move_id": mid,
		"damage": dmg,
		"score": dmg,
		"immune": bool(dmg_res.get("immune", false)),
		"type_mod": int(dmg_res.get("type_mod", 0)),
		"is_damaging": true,
	}


static func score_legal_moves(battle: Object, side_idx: int) -> Array[Dictionary]:
	var legal: Array[Dictionary] = get_legal_move_slots(battle, side_idx)
	var out: Array[Dictionary] = []
	for entry in legal:
		var mid: int = int(entry.get("move_id", 0))
		var sc: Dictionary = score_move(battle, side_idx, mid, true)
		out.append({
			"choice": str(entry["choice"]),
			"slot": int(entry["slot"]),
			"move_id": mid,
			"damage": int(sc["damage"]),
			"score": int(sc["score"]),
			"immune": bool(sc["immune"]),
			"type_mod": int(sc["type_mod"]),
			"is_damaging": bool(sc["is_damaging"]),
		})
	return out


static func _pick_index(count: int, rng: Variant, deterministic_first: bool) -> int:
	if count <= 1:
		return 0
	if rng is RandomNumberGenerator:
		return (rng as RandomNumberGenerator).randi_range(0, count - 1)
	if deterministic_first:
		return 0
	var local_rng := RandomNumberGenerator.new()
	if rng is int:
		local_rng.seed = int(rng)
	else:
		local_rng.randomize()
	return local_rng.randi_range(0, count - 1)


static func choose_action(
	battle: Object,
	side_idx: int,
	tier: String = TIER_WILD,
	rng: Variant = null
) -> Dictionary:
	var norm_tier: String = tier.strip_edges().to_upper()
	if norm_tier == "":
		norm_tier = TIER_WILD
	if battle == null:
		return {"choice": "pass", "slot": -1, "move_id": 0, "tier": norm_tier, "score": 0, "damage": 0, "scores": []}
	var sides: Array = battle.get("sides")
	if side_idx < 0 or side_idx >= sides.size():
		return {"choice": "pass", "slot": -1, "move_id": 0, "tier": norm_tier, "score": 0, "damage": 0, "scores": []}
	var side: Object = sides[side_idx]
	if str(side.get("request_state")) == "switch":
		var sw_slots: Array[int] = _get_legal_switch_slots(battle, side_idx)
		if sw_slots.is_empty():
			return {"choice": "pass", "slot": -1, "move_id": 0, "tier": norm_tier, "score": 0, "damage": 0, "scores": []}
		var sw_idx: int = sw_slots[_pick_index(sw_slots.size(), rng, norm_tier != TIER_WILD)]
		return {"choice": "switch %d" % (sw_idx + 1), "slot": sw_idx, "move_id": 0, "tier": norm_tier, "score": 0, "damage": 0, "scores": []}
	var legal: Array[Dictionary] = get_legal_move_slots(battle, side_idx)
	if legal.is_empty():
		return {"choice": "pass", "slot": -1, "move_id": 0, "tier": norm_tier, "score": 0, "damage": 0, "scores": []}
	if norm_tier == TIER_WILD:
		var picked: Dictionary = legal[_pick_index(legal.size(), rng, false)]
		return {
			"choice": str(picked["choice"]),
			"slot": int(picked["slot"]),
			"move_id": int(picked["move_id"]),
			"tier": TIER_WILD,
			"score": 0,
			"damage": 0,
			"scores": [],
		}
	# BOSS_LEGENDARY and TACTICAL (Item 119a damage-only tier via BattleDamage.get_damage)
	var scored: Array[Dictionary] = score_legal_moves(battle, side_idx)
	var best_score: int = -1
	for item in scored:
		var s_val: int = int(item["score"])
		if s_val > best_score:
			best_score = s_val
	var tied: Array[Dictionary] = []
	for item in scored:
		if int(item["score"]) == best_score:
			tied.append(item)
	var best: Dictionary = tied[_pick_index(tied.size(), rng, true)]
	return {
		"choice": str(best["choice"]),
		"slot": int(best["slot"]),
		"move_id": int(best["move_id"]),
		"tier": norm_tier,
		"score": int(best["score"]),
		"damage": int(best["damage"]),
		"scores": scored,
	}


static func choose_move(
	battle: Object,
	side_idx: int,
	tier: String = TIER_WILD,
	rng: Variant = null
) -> String:
	return str(choose_action(battle, side_idx, tier, rng).get("choice", "move 1"))
