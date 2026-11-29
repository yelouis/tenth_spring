extends RefCounted

# Injected randomness seam with named draws (Decision 85 / §6.6).
# Play uses SeededBattleRandom; parity and unit tests pass PolicyBattleRandom.

const DRAW_ACCURACY: String = "accuracy"
const DRAW_CRIT: String = "crit"
const DRAW_DAMAGE_ROLL: String = "damage_roll"
const DRAW_SECONDARY: String = "secondary"
const DRAW_MULTIHIT: String = "multihit"
const DRAW_SPEED_TIE: String = "speed_tie"
const DRAW_SLEEP_TURNS: String = "sleep_turns"
const DRAW_CONFUSION_TURNS: String = "confusion_turns"
const DRAW_CONFUSION_SELF_HIT: String = "confusion_self_hit"
const DRAW_PARALYSIS: String = "paralysis"
const DRAW_THAW: String = "thaw"
const DRAW_FLINCH: String = "flinch"
const DRAW_QUICK_CLAW: String = "quick_claw"
const DRAW_FOCUS_BAND: String = "focus_band"
const DRAW_ESCAPE: String = "escape"
const DRAW_CATCH_SHAKE: String = "catch_shake"
const DRAW_CRIT_CAPTURE: String = "crit_capture"

var mode: String = "seeded"
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var policy: Dictionary = {}
var draw_log: Array[Dictionary] = []
var record_draws: bool = false
var unforced_draws: Array[String] = []


func _record_unforced(draw_name: String) -> void:
	unforced_draws.append(draw_name)
	push_error("BattleRandom: unforced draw %s in policy mode" % draw_name)


static func create_seeded(seed_val: int) -> RefCounted:
	var scr: GDScript = load("res://battle/battle_random.gd") as GDScript
	var inst: RefCounted = scr.new()
	inst.mode = "seeded"
	inst._rng.seed = seed_val
	return inst


static func create_policy(pol: Dictionary) -> RefCounted:
	var scr: GDScript = load("res://battle/battle_random.gd") as GDScript
	var inst: RefCounted = scr.new()
	inst.mode = "policy"
	inst.policy = pol.duplicate(true)
	inst._rng.seed = int(pol.get("seed", 1))
	return inst


func random_int(draw_name: String, min_val: int, max_val: int) -> int:
	var result: int = min_val
	if mode == "policy":
		if draw_name == DRAW_DAMAGE_ROLL and policy.has("damage_roll"):
			result = clampi(int(policy["damage_roll"]), min_val, max_val)
		elif policy.has(draw_name):
			result = clampi(int(policy[draw_name]), min_val, max_val)
		else:
			_record_unforced(draw_name)
			result = _rng.randi_range(min_val, max_val)
	else:
		result = _rng.randi_range(min_val, max_val)
	if record_draws:
		draw_log.append({"draw": draw_name, "kind": "int", "min": min_val, "max": max_val, "val": result})
	return result


func random_chance(draw_name: String, numerator: int, denominator: int) -> bool:
	if denominator <= 0:
		return false
	if numerator >= denominator:
		return true
	if numerator <= 0:
		return false
	var result: bool = false
	if mode == "policy":
		var chance_key := ""
		if draw_name == DRAW_ACCURACY:
			chance_key = "accuracy_mode"
		elif draw_name == DRAW_CRIT:
			chance_key = "crit_mode"
		elif draw_name == DRAW_PARALYSIS:
			chance_key = "paralysis"
		elif draw_name == DRAW_THAW:
			chance_key = "thaw"
		elif draw_name == DRAW_CONFUSION_SELF_HIT:
			chance_key = "confusion_self_hit"
		if chance_key != "" and policy.has(chance_key):
			var mv: String = str(policy[chance_key])
			if mv == "always":
				result = true
			elif mv == "never":
				result = false
			else:
				_record_unforced(draw_name)
				result = _rng.randi_range(0, denominator - 1) < numerator
		elif policy.has("all_chances"):
			var ac: String = str(policy["all_chances"])
			result = (ac == "pass" or ac == "always")
		else:
			_record_unforced(draw_name)
			result = _rng.randi_range(0, denominator - 1) < numerator
	else:
		result = _rng.randi_range(0, denominator - 1) < numerator
	if record_draws:
		draw_log.append({"draw": draw_name, "kind": "chance", "num": numerator, "den": denominator, "val": result})
	return result


func damage_roll() -> int:
	return random_int(DRAW_DAMAGE_ROLL, 85, 100)


func sample(draw_name: String, items: Array) -> Variant:
	if items.is_empty():
		return null
	var chosen: Variant = items[0]
	if mode == "policy":
		if policy.has(draw_name):
			var forced: Variant = policy[draw_name]
			var found := false
			for it in items:
				if it == forced or ((it is int or it is float) and (forced is int or forced is float) and float(it) == float(forced)):
					chosen = it
					found = true
					break
			if not found:
				unforced_draws.append(draw_name)
				push_error("BattleRandom.sample: forced value %s not in items for %s" % [str(forced), draw_name])
				chosen = items[0]
		else:
			_record_unforced(draw_name)
			chosen = items[_rng.randi_range(0, items.size() - 1)]
	else:
		chosen = items[_rng.randi_range(0, items.size() - 1)]
	if record_draws:
		draw_log.append({"draw": draw_name, "kind": "sample", "val": chosen})
	return chosen


func shuffle_slice(draw_name: String, list: Array, start_idx: int, end_idx: int) -> void:
	var count: int = end_idx - start_idx
	if count <= 1:
		return
	if mode == "policy" and draw_name == DRAW_SPEED_TIE and policy.has("speed_tie"):
		var tie_pref: int = int(policy["speed_tie"])
		# Stable sort matching JS Array.prototype.sort (ES2019+)
		for i in range(start_idx + 1, end_idx):
			var cur: Variant = list[i]
			var cur_s: int = _extract_side_index(cur)
			var j: int = i - 1
			while j >= start_idx:
				var prev_s: int = _extract_side_index(list[j])
				if (tie_pref == 1 and cur_s > prev_s) or (tie_pref != 1 and cur_s < prev_s):
					list[j + 1] = list[j]
					j -= 1
				else:
					break
			list[j + 1] = cur
		if record_draws:
			draw_log.append({"draw": draw_name, "kind": "shuffle_policy", "pref": tie_pref, "count": count})
		return
	if mode == "policy":
		_record_unforced(draw_name)

	# Standard Fisher-Yates shuffle matching Showdown sim/prng.ts
	var cur_start: int = start_idx
	while cur_start < end_idx - 1:
		var next_idx: int = _rng.randi_range(cur_start, end_idx - 1)
		if cur_start != next_idx:
			var tmp: Variant = list[cur_start]
			list[cur_start] = list[next_idx]
			list[next_idx] = tmp
		cur_start += 1
	if record_draws:
		draw_log.append({"draw": draw_name, "kind": "shuffle_seeded", "count": count})


static func _extract_side_index(item: Variant) -> int:
	# Unified forced-tie key (Item 97 / F119):
	# side_idx -> action's battler's side -> handler's effect_holder (battler->side, side->id, field/battle->2)
	if item is Dictionary:
		if item.has("side_idx"):
			return int(item["side_idx"])
		if item.has("side") and item["side"] is int:
			return int(item["side"])
		var pkmn_obj: Variant = item.get("pokemon", null)
		if pkmn_obj is Object and pkmn_obj.has_method("get_action_speed"):
			var ps: Variant = pkmn_obj.get("side")
			if ps is Object:
				return int(ps.get("id"))
		var holder: Variant = item.get("effect_holder", null)
		if holder is Object:
			return _object_side_index(holder)
		return 2
	if item is Object:
		return _object_side_index(item)
	return 2


static func _object_side_index(obj: Object) -> int:
	if obj.has_method("get_action_speed"):
		var s: Variant = obj.get("side")
		return int(s.get("id")) if s is Object else 2
	if obj.has_method("foe_side"):
		return int(obj.get("id"))
	return 2
