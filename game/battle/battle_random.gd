# Translated from Pokémon Showdown (MIT); see CREDITS.md.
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
const DRAW_ESCAPE: String = "escape"
const DRAW_CATCH_SHAKE: String = "catch_shake"
const DRAW_CRIT_CAPTURE: String = "crit_capture"
const DRAW_SWITCH_IN: String = "switch_in"
const DRAW_PARTIAL_TRAP_TURNS: String = "partial_trap_turns"
const DRAW_STALL: String = "stall"
const DRAW_LOCKED_MOVE_TURNS: String = "locked_move_turns"
const DRAW_MOVE_118: String = "move_118"
const DRAW_MOVE_149: String = "move_149"
const DRAW_MOVE_176: String = "move_176"
const DRAW_MOVE_214: String = "move_214"
const DRAW_MOVE_217: String = "move_217"
const DRAW_MOVE_222: String = "move_222"
const DRAW_MOVE_161: String = "move_161"
const DRAW_MOVE_274: String = "move_274"
const DRAW_MOVE_367: String = "move_367"
const DRAW_MOVE_827: String = "move_827"
const DRAW_COND_213: String = "cond_213"
const DRAW_CATEGORY_TIE: String = "category_tie"
const DRAW_ABILITY_9: String = "ability_9"
const DRAW_ABILITY_27: String = "ability_27"
const DRAW_ABILITY_36: String = "ability_36"
const DRAW_ABILITY_38: String = "ability_38"
const DRAW_ABILITY_49: String = "ability_49"
const DRAW_ABILITY_53: String = "ability_53"
const DRAW_ABILITY_56: String = "ability_56"
const DRAW_ABILITY_61: String = "ability_61"
const DRAW_ABILITY_108: String = "ability_108"
const DRAW_ABILITY_130: String = "ability_130"
const DRAW_ABILITY_139: String = "ability_139"
const DRAW_ABILITY_141: String = "ability_141"
const DRAW_ABILITY_143: String = "ability_143"
const DRAW_ITEM_184: String = "item_184"
const DRAW_ITEM_194: String = "item_194"
const DRAW_ITEM_207: String = "item_207"

const KNOWN_DRAWS: Array[String] = [
	DRAW_ACCURACY,
	DRAW_CRIT,
	DRAW_DAMAGE_ROLL,
	DRAW_SECONDARY,
	DRAW_MULTIHIT,
	DRAW_SPEED_TIE,
	DRAW_SLEEP_TURNS,
	DRAW_CONFUSION_TURNS,
	DRAW_CONFUSION_SELF_HIT,
	DRAW_PARALYSIS,
	DRAW_THAW,
	DRAW_FLINCH,
	DRAW_ESCAPE,
	DRAW_CATCH_SHAKE,
	DRAW_CRIT_CAPTURE,
	DRAW_SWITCH_IN,
	DRAW_PARTIAL_TRAP_TURNS,
	DRAW_STALL,
	DRAW_LOCKED_MOVE_TURNS,
	DRAW_MOVE_118,
	DRAW_MOVE_149,
	DRAW_MOVE_176,
	DRAW_MOVE_214,
	DRAW_MOVE_217,
	DRAW_MOVE_222,
	DRAW_MOVE_161,
	DRAW_MOVE_274,
	DRAW_MOVE_367,
	DRAW_MOVE_827,
	DRAW_COND_213,
	DRAW_CATEGORY_TIE,
	DRAW_ABILITY_9,
	DRAW_ABILITY_27,
	DRAW_ABILITY_36,
	DRAW_ABILITY_38,
	DRAW_ABILITY_49,
	DRAW_ABILITY_53,
	DRAW_ABILITY_56,
	DRAW_ABILITY_61,
	DRAW_ABILITY_108,
	DRAW_ABILITY_130,
	DRAW_ABILITY_139,
	DRAW_ABILITY_141,
	DRAW_ABILITY_143,
	DRAW_ITEM_184,
	DRAW_ITEM_194,
	DRAW_ITEM_207,
]


static func is_known_draw(draw_name: String) -> bool:
	return KNOWN_DRAWS.has(draw_name)

var mode: String = "seeded"
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var policy: Dictionary = {}
var _seq_queues: Dictionary = {}
var _seq_tie_pref: int = 0
var draw_log: Array[Dictionary] = []
var record_draws: bool = false
var unforced_draws: Array[String] = []
var suppress_speed_tie_draws: bool = false


func _record_unforced(draw_name: String, detail: String = "") -> void:
	unforced_draws.append(draw_name if detail == "" else ("%s(%s)" % [draw_name, detail]))
	push_error("BattleRandom: unforced draw %s in %s mode%s" % [draw_name, mode, (": " + detail) if detail != "" else ""])


func _pop_seq(draw_name: String) -> Dictionary:
	if not _seq_queues.has(draw_name):
		return {}
	var q: Array = _seq_queues[draw_name]
	if q.is_empty():
		return {}
	return q.pop_front() as Dictionary


func leftover_draws() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var keys: Array = _seq_queues.keys()
	keys.sort()
	for k in keys:
		for entry in (_seq_queues[k] as Array):
			if entry is Dictionary:
				out.append((entry as Dictionary).duplicate(true))
	return out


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


static func create_sequence(draws: Array, tie_pref: int = 0) -> RefCounted:
	var scr: GDScript = load("res://battle/battle_random.gd") as GDScript
	var inst: RefCounted = scr.new()
	inst.mode = "sequence"
	inst._seq_tie_pref = tie_pref
	inst._rng.seed = 1
	for entry_var in draws:
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = (entry_var as Dictionary).duplicate(true)
		var dname: String = str(entry.get("d", ""))
		if dname == "":
			continue
		if not is_known_draw(dname):
			inst._record_unforced(dname, "unknown_roll")
			continue
		if not inst._seq_queues.has(dname):
			inst._seq_queues[dname] = []
		(inst._seq_queues[dname] as Array).append(entry)
	return inst


func random_int(draw_name: String, min_val: int, max_val: int) -> int:
	if suppress_speed_tie_draws and draw_name == DRAW_SPEED_TIE and (mode == "sequence" or mode == "policy"):
		var pref: int = _seq_tie_pref if mode == "sequence" else int(policy.get("speed_tie", 0))
		return min_val if pref == 1 else max_val
	var result: int = min_val
	if mode == "sequence":
		var entry := _pop_seq(draw_name)
		if entry.is_empty():
			_record_unforced(draw_name, "empty")
			result = min_val
		else:
			var v: int = int(entry.get("v", min_val))
			if v < min_val or v > max_val:
				_record_unforced(draw_name, "range:%d![%d,%d]" % [v, min_val, max_val])
				result = clampi(v, min_val, max_val)
			else:
				result = v
	elif mode == "policy":
		if draw_name == DRAW_DAMAGE_ROLL and policy.has("damage_roll"):
			result = clampi(int(policy["damage_roll"]), min_val, max_val)
		elif draw_name == DRAW_SPEED_TIE and policy.has("speed_tie"):
			result = min_val if int(policy["speed_tie"]) == 1 else max_val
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
	if mode == "sequence":
		var entry := _pop_seq(draw_name)
		if entry.is_empty():
			_record_unforced(draw_name, "empty")
			result = false
		else:
			var e_num: int = int(entry.get("num", -1))
			var e_den: int = int(entry.get("den", -1))
			if e_num != numerator or e_den != denominator:
				_record_unforced(draw_name, "odds:%d/%d!=%d/%d" % [numerator, denominator, e_num, e_den])
			result = bool(entry.get("v", false))
	elif mode == "policy":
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
		elif draw_name == DRAW_STALL:
			chance_key = "stall"
		elif draw_name == DRAW_COND_213:
			chance_key = DRAW_COND_213
		elif draw_name == DRAW_CATEGORY_TIE:
			chance_key = "category_tie"
		elif policy.has(draw_name):
			chance_key = draw_name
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


static func _find_sample_match(items: Array, forced: Variant) -> Array:
	for it in items:
		if it == forced or ((it is int or it is float) and (forced is int or forced is float) and float(it) == float(forced)):
			return [true, it]
	return [false, items[0]]


func sample(draw_name: String, items: Array) -> Variant:
	if items.is_empty():
		return null
	var chosen: Variant = items[0]
	if mode == "sequence":
		var entry := _pop_seq(draw_name)
		if entry.is_empty():
			_record_unforced(draw_name, "empty")
		else:
			var m := _find_sample_match(items, entry.get("v", null))
			if bool(m[0]): chosen = m[1]
			else: _record_unforced(draw_name, "missing:%s" % str(entry.get("v", null)))
	elif mode == "policy":
		if policy.has(draw_name):
			var m := _find_sample_match(items, policy[draw_name])
			if bool(m[0]): chosen = m[1]
			else: _record_unforced(draw_name, "missing:%s" % str(policy[draw_name]))
		else:
			_record_unforced(draw_name)
			chosen = items[_rng.randi_range(0, items.size() - 1)]
	else:
		chosen = items[_rng.randi_range(0, items.size() - 1)]
	if record_draws:
		draw_log.append({"draw": draw_name, "kind": "sample", "val": chosen})
	return chosen


static func _sort_slice_by_side(list: Array, start_idx: int, end_idx: int, tie_pref: int) -> void:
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


func shuffle_slice(draw_name: String, list: Array, start_idx: int, end_idx: int) -> void:
	var count: int = end_idx - start_idx
	if count <= 1:
		return
	if suppress_speed_tie_draws and draw_name == DRAW_SPEED_TIE and (mode == "sequence" or mode == "policy"):
		var pref: int = _seq_tie_pref if mode == "sequence" else int(policy.get("speed_tie", 0))
		_sort_slice_by_side(list, start_idx, end_idx, pref)
		return
	if mode == "sequence":
		var entry := _pop_seq(draw_name)
		if entry.is_empty():
			_record_unforced(draw_name, "empty")
			_sort_slice_by_side(list, start_idx, end_idx, _seq_tie_pref)
			return
		var tie_pref: int = _seq_tie_pref
		if entry.has("v") and (int(entry["v"]) == 0 or int(entry["v"]) == 1):
			tie_pref = int(entry["v"])
		_sort_slice_by_side(list, start_idx, end_idx, tie_pref)
		if record_draws:
			draw_log.append({"draw": draw_name, "kind": "shuffle_sequence", "pref": tie_pref, "count": count})
		return
	if mode == "policy" and draw_name == DRAW_SPEED_TIE and policy.has("speed_tie"):
		var tie_pref: int = int(policy["speed_tie"])
		_sort_slice_by_side(list, start_idx, end_idx, tie_pref)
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
