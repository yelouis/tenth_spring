class_name Weariness
extends RefCounted

# Tenth Spring Weariness (Stamina 0..100) and Difficulty config helpers
# (Plan §5.1, design_long_game.md §4.4, Decisions 35, 84, 88).

const TUNING_PATH: String = "res://config/tuning.json"
const DIFFICULTY_PATH: String = "res://config/difficulty.json"

const DEFAULT_STAMINA_MAX: int = 100
const DEFAULT_BATTLE_COST: int = 4
const DEFAULT_FAINT_COST: int = 10
const DEFAULT_WEARY_BELOW: int = 40
const DEFAULT_WAYPOST_BED_RESTORE: int = 50
const DEFAULT_ITEM_RESTORE: int = 25

static var _tuning_cache: Dictionary = {}
static var _diff_cache: Dictionary = {}


static func clear_cache() -> void:
	_tuning_cache.clear()
	_diff_cache.clear()


static func load_tuning(path: String = TUNING_PATH, config_obj: Object = null) -> Dictionary:
	if config_obj != null:
		return {
			"stamina_max": int(config_obj.get("stamina_max")),
			"stamina_battle_cost": int(config_obj.get("stamina_battle_cost")),
			"stamina_faint_cost": int(config_obj.get("stamina_faint_cost")),
			"stamina_weary_below": int(config_obj.get("stamina_weary_below")),
			"stamina_waypost_bed_restore": int(config_obj.get("stamina_waypost_bed_restore")),
			"stamina_item_restore": int(config_obj.get("stamina_item_restore")),
		}
	if path == TUNING_PATH and not _tuning_cache.is_empty():
		return _tuning_cache
	var out: Dictionary = {
		"stamina_max": DEFAULT_STAMINA_MAX,
		"stamina_battle_cost": DEFAULT_BATTLE_COST,
		"stamina_faint_cost": DEFAULT_FAINT_COST,
		"stamina_weary_below": DEFAULT_WEARY_BELOW,
		"stamina_waypost_bed_restore": DEFAULT_WAYPOST_BED_RESTORE,
		"stamina_item_restore": DEFAULT_ITEM_RESTORE,
	}
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			var d: Dictionary = parsed
			out["stamina_max"] = int(d.get("staminaMax", DEFAULT_STAMINA_MAX))
			out["stamina_battle_cost"] = int(d.get("staminaBattleCost", DEFAULT_BATTLE_COST))
			out["stamina_faint_cost"] = int(d.get("staminaFaintCost", DEFAULT_FAINT_COST))
			out["stamina_weary_below"] = int(d.get("staminaWearyBelow", DEFAULT_WEARY_BELOW))
			out["stamina_waypost_bed_restore"] = int(d.get("staminaWaypostBedRestore", DEFAULT_WAYPOST_BED_RESTORE))
			out["stamina_item_restore"] = int(d.get("staminaItemRestore", DEFAULT_ITEM_RESTORE))
	if path == TUNING_PATH:
		_tuning_cache = out
	return out


static func load_difficulties(path: String = DIFFICULTY_PATH) -> Dictionary:
	if path == DIFFICULTY_PATH and not _diff_cache.is_empty():
		return _diff_cache
	if not FileAccess.file_exists(path):
		push_error("Weariness: missing difficulty config %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_error("Weariness: invalid JSON in %s" % path)
		return {}
	if path == DIFFICULTY_PATH:
		_diff_cache = parsed
	return parsed


static func get_difficulty(difficulty_id: String = "standard", path: String = DIFFICULTY_PATH) -> Dictionary:
	var doc: Dictionary = load_difficulties(path)
	var diffs: Variant = doc.get("difficulties", {})
	if not (diffs is Dictionary):
		return {}
	var key: String = difficulty_id.strip_edges().to_lower()
	if (diffs as Dictionary).has(key):
		return ((diffs as Dictionary)[key] as Dictionary).duplicate(true)
	var def_id: String = str(doc.get("default", "standard"))
	if (diffs as Dictionary).has(def_id):
		return ((diffs as Dictionary)[def_id] as Dictionary).duplicate(true)
	return {}


static func _max_stamina(max_stamina: int = -1) -> int:
	if max_stamina > 0:
		return max_stamina
	return maxi(1, int(load_tuning().get("stamina_max", DEFAULT_STAMINA_MAX)))


static func clamp_stamina(val: int, max_stamina: int = -1) -> int:
	return clampi(val, 0, _max_stamina(max_stamina))


static func is_exhausted(stamina: int) -> bool:
	return stamina <= 0


static func can_send_out(stamina: int) -> bool:
	return stamina > 0


static func is_weary(stamina: int, weary_below: int = -1) -> bool:
	var thresh: int = weary_below if weary_below >= 0 else int(load_tuning().get("stamina_weary_below", DEFAULT_WEARY_BELOW))
	return stamina < thresh


static func get_costs_for_difficulty(difficulty_id: String = "standard", path: String = DIFFICULTY_PATH) -> Dictionary:
	var tun: Dictionary = load_tuning()
	var def_b: int = int(tun.get("stamina_battle_cost", DEFAULT_BATTLE_COST))
	var def_f: int = int(tun.get("stamina_faint_cost", DEFAULT_FAINT_COST))
	var diff: Dictionary = get_difficulty(difficulty_id, path)
	return {
		"battle_cost": int(diff.get("stamina_battle_cost", def_b)),
		"faint_cost": int(diff.get("stamina_faint_cost", def_f)),
	}


static func apply_battle_cost(
	stamina: int,
	participated: bool,
	fainted: bool,
	difficulty_id: String = "standard",
	max_stamina: int = -1
) -> int:
	var cap: int = _max_stamina(max_stamina)
	var cur: int = clampi(stamina, 0, cap)
	if not participated and not fainted:
		return cur
	var costs: Dictionary = get_costs_for_difficulty(difficulty_id)
	var loss: int = (int(costs["battle_cost"]) if participated else 0) + (int(costs["faint_cost"]) if fainted else 0)
	return clampi(cur - loss, 0, cap)


static func rest_at_home(_stamina: int = 0, max_stamina: int = -1) -> int:
	return _max_stamina(max_stamina)


static func rest_at_waypost(
	stamina: int,
	place_id: String = "",
	already_used_today: bool = false,
	max_stamina: int = -1,
	bed_restore: int = -1
) -> Dictionary:
	var cap: int = _max_stamina(max_stamina)
	var cur: int = clampi(stamina, 0, cap)
	var pid: String = place_id.strip_edges().to_lower()
	# Decision 88: park camps (site:*) have no bed.
	if pid.begins_with("site:"):
		return {"ok": false, "stamina": cur, "restored": 0, "reason": "no_bed_in_park"}
	if already_used_today:
		return {"ok": false, "stamina": cur, "restored": 0, "reason": "already_rested_today"}
	var amt: int = bed_restore if bed_restore >= 0 else int(load_tuning().get("stamina_waypost_bed_restore", DEFAULT_WAYPOST_BED_RESTORE))
	var next_s: int = clampi(cur + amt, 0, cap)
	return {"ok": true, "stamina": next_s, "restored": next_s - cur, "reason": ""}


static func restore_with_item(stamina: int, amount: int = -1, max_stamina: int = -1) -> int:
	var cap: int = _max_stamina(max_stamina)
	var cur: int = clampi(stamina, 0, cap)
	var amt: int = amount if amount >= 0 else int(load_tuning().get("stamina_item_restore", DEFAULT_ITEM_RESTORE))
	return clampi(cur + amt, 0, cap)
