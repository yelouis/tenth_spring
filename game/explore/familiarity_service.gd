class_name FamiliarityService
extends RefCounted

## game/explore/familiarity_service.gd — Per-Place Familiarity (Intel Only, Never Inventory) (Item 163 / M224 / P7-3)
## Contract: docs/agent_execution_guide.md §3.8, docs/design_expeditions_and_survival.md §3,
##           docs/implementation_plan_exploration_and_quests.md §4.4, GI1.

const EncounterRollerRef := preload("res://encounters/encounter_roller.gd")
const TIER_UNKNOWN: String = "unknown"
const TIER_KNOWN: String = "known"
const TIER_FAMILIAR: String = "familiar"
const TIER_MASTERED: String = "mastered"
const DAYS_KNOWN: int = 1
const DAYS_FAMILIAR: int = 3
const DAYS_MASTERED: int = 10


static func _get_config() -> Node:
	var ml := Engine.get_main_loop()
	return (ml as SceneTree).root.get_node_or_null("/root/Config") if (ml is SceneTree and (ml as SceneTree).root != null) else null


static func tier_for_days(distinct_days: int) -> String:
	var days := maxi(0, distinct_days)
	var cfg := _get_config()
	if cfg != null and "familiarity_tiers" in cfg and cfg.get("familiarity_tiers") is Dictionary:
		var tiers_d: Dictionary = cfg.get("familiarity_tiers") as Dictionary
		var thresholds: Array[int] = []
		for k in tiers_d.keys():
			var t := int(str(k))
			if t > 0: thresholds.append(t)
		if not thresholds.is_empty():
			thresholds.sort()
			var matched := TIER_UNKNOWN
			for t in thresholds:
				if days >= t: matched = str(tiers_d.get(t, tiers_d.get(str(t), matched)))
			return matched
	return EncounterRollerRef.familiarity_tier_from_days(days)


static func encounter_multiplier_for_tier(tier: String) -> float:
	return EncounterRollerRef.familiarity_multiplier(tier)


static func record_visit_day(db: Object, place_id: String, game_day: int) -> Dictionary:
	var cp := place_id.strip_edges(); var day := maxi(0, game_day)
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")) or cp.is_empty():
		return {"ok": false, "place_id": cp, "game_day": day, "distinct_days": 0, "tier": TIER_UNKNOWN, "encounter_multiplier": 1.0}
	var recorded := bool(db.call("record_place_familiarity_day", cp, day))
	var days := int(db.call("get_place_familiarity_days", cp))
	var tier := tier_for_days(days)
	return {"ok": recorded, "place_id": cp, "game_day": day, "distinct_days": days, "tier": tier, "encounter_multiplier": encounter_multiplier_for_tier(tier)}


static func get_distinct_days(db: Object, place_id: String) -> int:
	var cp := place_id.strip_edges()
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")) or cp.is_empty(): return 0
	return int(db.call("get_place_familiarity_days", cp))


static func get_tier(db: Object, place_id: String) -> String:
	return tier_for_days(get_distinct_days(db, place_id))


static func get_encounter_multiplier(db: Object, place_id: String) -> float:
	return encounter_multiplier_for_tier(get_tier(db, place_id))


static func get_intel(db: Object, place_id: String) -> Dictionary:
	var days := get_distinct_days(db, place_id); var tier := tier_for_days(days)
	return {
		"place_id": place_id.strip_edges(), "distinct_days": days, "tier": tier,
		"encounter_multiplier": encounter_multiplier_for_tier(tier),
		"reveal_layout_and_items": days >= DAYS_FAMILIAR, "reveal_full_map_and_exit": days >= DAYS_MASTERED,
	}
