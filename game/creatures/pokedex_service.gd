class_name PokedexService
extends RefCounted

## game/creatures/pokedex_service.gd — Pokédex §7.2 Completion Evaluator (Item 131, Phase 6 P6-1)
## Contract: docs/design_encounters_and_haunted_zones.md:124-137,
##           docs/implementation_plan_encounters_and_catching.md §4.8.
## Non-legendaries (823): complete iff caught == 1.
## Legendaries & mythicals (82 in excluded_legendary_mythical_dex): complete iff caught == 1 or defeated_legendary == 1.

const SpawnDirectorRef := preload("res://encounters/spawn_director.gd")
const TOTAL_SPECIES: int = 905

static var _legendary_set_cache: Dictionary = {}


static func get_legendary_mythical_set() -> Dictionary:
	if not _legendary_set_cache.is_empty():
		return _legendary_set_cache.duplicate(false)
	var tables: Dictionary = SpawnDirectorRef.get_spawn_tables()
	var arr: Array = tables.get("excluded_legendary_mythical_dex", [])
	for d in arr:
		var dex := int(d)
		if dex >= 1 and dex <= TOTAL_SPECIES:
			_legendary_set_cache[dex] = true
	return _legendary_set_cache.duplicate(false)


static func is_legendary_or_mythical(dex: int) -> bool:
	if _legendary_set_cache.is_empty():
		get_legendary_mythical_set()
	return _legendary_set_cache.has(dex)


static func is_entry_complete(dex: int, entry: Dictionary) -> bool:
	if dex < 1 or dex > TOTAL_SPECIES:
		return false
	if int(entry.get("caught", 0)) != 0:
		return true
	if is_legendary_or_mythical(dex):
		return int(entry.get("defeated_legendary", 0)) != 0
	return false


static func evaluate_entries(entries: Array) -> Dictionary:
	var leg_set := get_legendary_mythical_set()
	var by_dex: Dictionary = {}
	for e_v in entries:
		if e_v is Dictionary:
			var e: Dictionary = e_v
			var d := int(e.get("dex", 0))
			if d >= 1 and d <= TOTAL_SPECIES:
				by_dex[d] = e

	var seen_count := 0
	var caught_count := 0
	var defeated_legendary_count := 0
	var completed_count := 0
	var non_legendary_remaining := 0
	var legendary_remaining := 0

	for dex in range(1, TOTAL_SPECIES + 1):
		var is_leg: bool = leg_set.has(dex)
		var entry: Dictionary = by_dex.get(dex, {})
		var seen: bool = int(entry.get("seen", 0)) != 0
		var caught: bool = int(entry.get("caught", 0)) != 0
		var defeated_leg: bool = is_leg and int(entry.get("defeated_legendary", 0)) != 0
		var complete: bool = caught or defeated_leg

		if seen:
			seen_count += 1
		if caught:
			caught_count += 1
		if defeated_leg:
			defeated_legendary_count += 1
		if complete:
			completed_count += 1
		elif is_leg:
			legendary_remaining += 1
		else:
			non_legendary_remaining += 1

	var leg_total := leg_set.size()
	return {
		"total": TOTAL_SPECIES,
		"non_legendary_total": TOTAL_SPECIES - leg_total,
		"legendary_total": leg_total,
		"seen_count": seen_count,
		"caught_count": caught_count,
		"defeated_legendary_count": defeated_legendary_count,
		"completed_count": completed_count,
		"non_legendary_remaining": non_legendary_remaining,
		"legendary_remaining": legendary_remaining,
		"is_complete": completed_count == TOTAL_SPECIES,
	}


static func evaluate_db(db) -> Dictionary:
	if db == null or not db.is_open():
		return evaluate_entries([])
	return evaluate_entries(db.get_all_pokedex_entries())
