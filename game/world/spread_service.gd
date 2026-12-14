class_name SpreadService
extends RefCounted

## game/world/spread_service.gd — Distort-List Spread & Legacy-Save Catch-Up (Item 180 / M242, Decisions 86 & 138)
## Contract: docs/implementation_plan_caricature_rollout.md §4.2-§4.3; docs/agent_execution_guide.md §3.2.
## Writes only the distort_list table; never removes entries (design_famous_places.md §3.4).

const RevealEngineRef := preload("res://world/reveal_engine.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")

const DEFAULT_PLACES_PATH := "res://config/famous_places.json"
const SPREAD_REASON := "spread"

static var _neighbours_cache_path: String = ""
static var _neighbours_by_place: Dictionary = {} # place_id -> Array[String]


static func clear_cache() -> void:
	_neighbours_cache_path = ""
	_neighbours_by_place.clear()


static func _db_open(db: Variant) -> bool:
	return db != null and db.has_method("is_open") and bool(db.call("is_open"))


static func _ensure_neighbours_loaded(config_path: String = "") -> void:
	var target := config_path.strip_edges()
	if target.is_empty():
		target = DEFAULT_PLACES_PATH
	if _neighbours_cache_path == target and not _neighbours_by_place.is_empty():
		return
	_neighbours_by_place.clear()
	_neighbours_cache_path = target
	var places: Array = RevealEngineRef.load_places(target)
	for entry_v in places:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var pid := str(entry.get("id", "")).strip_edges()
		if pid.is_empty():
			continue
		var raw_nbrs: Variant = entry.get("neighbours", [])
		if not (raw_nbrs is Array):
			continue
		var list: Array[String] = []
		for nid_v in (raw_nbrs as Array):
			var nid := str(nid_v).strip_edges()
			if not nid.is_empty():
				list.append(nid)
		_neighbours_by_place[pid] = list


static func neighbours_of(place_id: String, config_path: String = "") -> Array[String]:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		return []
	_ensure_neighbours_loaded(config_path)
	var raw: Variant = _neighbours_by_place.get(pid, [])
	var out: Array[String] = []
	if raw is Array:
		for nid in (raw as Array):
			out.append(str(nid))
	return out


## Adds every place on `place_id`'s `neighbours` list not already in `distort_list` with reason "spread".
## Returns strictly the newly added place ids.
static func spread_from(db: Variant, place_id: String, now: int, config_path: String = "") -> Array[String]:
	var added: Array[String] = []
	if not _db_open(db):
		return added
	var nbrs := neighbours_of(place_id, config_path)
	if nbrs.is_empty():
		return added
	var existing: Dictionary = {}
	if db.has_method("get_all_distort_entries"):
		for row_v in (db.call("get_all_distort_entries") as Array):
			if row_v is Dictionary:
				var epid := str((row_v as Dictionary).get("place_id", "")).strip_edges()
				if not epid.is_empty():
					existing[epid] = true
	var ts := now if now > 0 else int(Time.get_unix_time_from_system())
	for nid in nbrs:
		if existing.has(nid):
			continue
		if db.has_method("insert_distort_entry") and bool(db.call("insert_distort_entry", nid, ts, SPREAD_REASON)):
			existing[nid] = true
			added.append(nid)
	return added


## Calls spread_from for every roster city where NeighbourhoodProgress.city_complete(db, place_id) is true.
## Returns all newly added place ids (never removes anything from distort_list).
static func catch_up(db: Variant, now: int, config_path: String = "") -> Array[String]:
	var added: Array[String] = []
	if not _db_open(db):
		return added
	var ts := now if now > 0 else int(Time.get_unix_time_from_system())
	for pid in NeighbourhoodsRef.city_ids():
		if NeighbourhoodProgressRef.city_complete(db, pid):
			added.append_array(spread_from(db, pid, ts, config_path))
	return added
