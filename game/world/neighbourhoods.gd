class_name Neighbourhoods
extends RefCounted

## game/world/neighbourhoods.gd — Caricature City, Neighbourhood & Route Roster Loader (Items 47, 53)
## Contract: docs/design_neighbourhoods_and_caricature.md §2–§7, §10;
##           docs/implementation_plan_dc_trial.md §1.3, §3.1, §10.1–§10.2

const Grid := preload("res://world/grid.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")

const DEFAULT_CONFIG_PATH: String = "res://config/neighbourhoods.json"
const FAMOUS_PLACES_PATHS: Array[String] = [
	"res://config/famous_places.json",
	"res://tests/fixtures/famous_places_fixture.json",
]

static var _config_path: String = DEFAULT_CONFIG_PATH
static var _loaded: bool = false
static var _loaded_path: String = ""
static var _cities_by_id: Dictionary = {} # place_id -> Dictionary
static var _city_order: Array[String] = []
static var _areas_by_place: Dictionary = {} # place_id -> Array[Dictionary]
static var _areas_by_id: Dictionary = {} # area_id -> Dictionary
static var _routes_by_place: Dictionary = {} # place_id -> Array[Dictionary]
static var _routes_by_id: Dictionary = {} # route_id -> Dictionary
static var _roster_prefix_to_place: Dictionary = {} # interior prefix -> place_id
static var _wayposts_by_place: Dictionary = {} # place_id -> Dictionary {lat, lon, name}
static var _names_by_place: Dictionary = {} # place_id -> display name from famous_places.json
static var _regions_by_place: Dictionary = {} # place_id -> region from famous_places.json
static var _famous_prefix_to_place: Dictionary = {} # interior prefix -> place_id

static func set_config_path_for_tests(path: String) -> void:
	var target := DEFAULT_CONFIG_PATH if path.is_empty() else path
	_config_path = target
	_loaded = false
	_loaded_path = ""
	_cities_by_id.clear()
	_city_order.clear()
	_areas_by_place.clear()
	_areas_by_id.clear()
	_routes_by_place.clear()
	_routes_by_id.clear()
	_roster_prefix_to_place.clear()

static func _ensure_wayposts_loaded() -> void:
	if not _wayposts_by_place.is_empty():
		return
	for p in FAMOUS_PLACES_PATHS:
		if not FileAccess.file_exists(p):
			continue
		var txt := FileAccess.get_file_as_string(p)
		if txt.is_empty():
			continue
		var parsed: Variant = JSON.parse_string(txt)
		var list: Array = []
		if parsed is Array:
			list = parsed
		elif parsed is Dictionary and parsed.has("places") and parsed["places"] is Array:
			list = parsed["places"]
		for item_var in list:
			if not (item_var is Dictionary):
				continue
			var item: Dictionary = item_var
			var pid := str(item.get("id", ""))
			if pid.is_empty() or _wayposts_by_place.has(pid):
				continue
			var wp_var: Variant = item.get("waypost", {})
			if wp_var is Dictionary:
				var wp: Dictionary = wp_var
				_wayposts_by_place[pid] = {
					"name": str(wp.get("name", "")),
					"lat": float(wp.get("lat", 0.0)),
					"lon": float(wp.get("lon", 0.0)),
				}
			var pname := str(item.get("name", "")).strip_edges()
			if not pname.is_empty():
				_names_by_place[pid] = pname
			var preg := str(item.get("region", "")).strip_edges()
			if not preg.is_empty():
				_regions_by_place[pid] = preg
			var pslug := place_slug(pid)
			if not pslug.is_empty() and not _famous_prefix_to_place.has(pslug):
				_famous_prefix_to_place[pslug] = pid
			var ints_v: Variant = item.get("interiors", [])
			if ints_v is Array:
				for iv in (ints_v as Array):
					if iv is Dictionary:
						var iid := str((iv as Dictionary).get("id", "")).strip_edges()
						var ci := iid.find(":")
						if ci > 0:
							var pfx := iid.substr(0, ci).strip_edges()
							if not pfx.is_empty() and not _famous_prefix_to_place.has(pfx):
								_famous_prefix_to_place[pfx] = pid

static func _ensure_loaded() -> void:
	if _loaded and _loaded_path == _config_path:
		return
	_cities_by_id.clear()
	_city_order.clear()
	_areas_by_place.clear()
	_areas_by_id.clear()
	_routes_by_place.clear()
	_routes_by_id.clear()
	_roster_prefix_to_place.clear()
	_loaded = true
	_loaded_path = _config_path

	if not FileAccess.file_exists(_config_path):
		push_error("Neighbourhoods: roster file not found at %s" % _config_path)
		return
	var txt := FileAccess.get_file_as_string(_config_path)
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		push_error("Neighbourhoods: invalid JSON root in %s" % _config_path)
		return
	var root: Dictionary = parsed
	var cities_var: Variant = root.get("cities", [])
	if not (cities_var is Array):
		return
	var cities_arr: Array = cities_var
	for c_var in cities_arr:
		if not (c_var is Dictionary):
			continue
		var c: Dictionary = (c_var as Dictionary).duplicate(true)
		var pid := str(c.get("place_id", ""))
		if pid.is_empty():
			continue
		_cities_by_id[pid] = c
		_city_order.append(pid)
		var cslug := place_slug(pid)
		if not cslug.is_empty():
			_roster_prefix_to_place[cslug] = pid

		var area_list: Array = []
		var camp_var: Variant = c.get("camp", {})
		if camp_var is Dictionary and not (camp_var as Dictionary).is_empty():
			var camp_entry: Dictionary = (camp_var as Dictionary).duplicate(true)
			camp_entry["kind"] = "camp"
			camp_entry["place_id"] = pid
			area_list.append(camp_entry)
			var cid := str(camp_entry.get("id", ""))
			if not cid.is_empty():
				_areas_by_id[cid] = camp_entry

		var hoods_var: Variant = c.get("neighbourhoods", [])
		if hoods_var is Array:
			for h_var in hoods_var:
				if not (h_var is Dictionary):
					continue
				var hood_entry: Dictionary = (h_var as Dictionary).duplicate(true)
				hood_entry["kind"] = "hood"
				hood_entry["place_id"] = pid
				area_list.append(hood_entry)
				var hid := str(hood_entry.get("id", ""))
				if not hid.is_empty():
					_areas_by_id[hid] = hood_entry
				var hlms: Variant = hood_entry.get("landmarks", [])
				if hlms is Array:
					for lm_v in (hlms as Array):
						if lm_v is Dictionary:
							var liid := str((lm_v as Dictionary).get("interior", "")).strip_edges()
							var lci := liid.find(":")
							if lci > 0:
								_roster_prefix_to_place[liid.substr(0, lci).strip_edges()] = pid

		var route_list: Array = []
		var routes_var: Variant = c.get("routes", [])
		if routes_var is Array:
			for r_var in routes_var:
				if not (r_var is Dictionary):
					continue
				var r_entry: Dictionary = (r_var as Dictionary).duplicate(true)
				r_entry["place_id"] = pid
				var rid := str(r_entry.get("id", ""))
				if not rid.is_empty():
					_routes_by_id[rid] = r_entry
				route_list.append(r_entry)

				var legs_var: Variant = r_entry.get("legs", [])
				if legs_var is Array:
					var legs_arr: Array = legs_var
					for leg_idx in range(legs_arr.size()):
						var leg_var: Variant = legs_arr[leg_idx]
						if not (leg_var is Dictionary):
							continue
						var leg_d: Dictionary = leg_var
						var leg_num: int = leg_idx + 1
						var leg_id := "%s#%d" % [rid, leg_num]
						var leg_entry: Dictionary = {
							"id": leg_id,
							"kind": "route",
							"place_id": pid,
							"route_id": rid,
							"name": str(r_entry.get("name", "")),
							"leg": leg_num,
							"cells": (leg_d.get("cells", [1, 1]) as Array).duplicate(true) if leg_d.get("cells", [1, 1]) is Array else [1, 1],
							"map": str(leg_d.get("map", "")),
							"zone": str(r_entry.get("zone", "wilds")),
							"ruin_level": str(r_entry.get("ruin_level", "mid")),
							"calm": bool(r_entry.get("calm", false)),
							"landmarks": (r_entry.get("landmarks", []) as Array).duplicate(true) if r_entry.get("landmarks", []) is Array else [],
						}
						if leg_d.has("at") and leg_d["at"] is Array:
							leg_entry["at"] = (leg_d["at"] as Array).duplicate(true)
						area_list.append(leg_entry)
						_areas_by_id[leg_id] = leg_entry

		_areas_by_place[pid] = area_list
		_routes_by_place[pid] = route_list

static func has_city(place_id: String) -> bool:
	_ensure_loaded()
	return _cities_by_id.has(place_id)

static func city_ids() -> Array[String]:
	_ensure_loaded()
	return _city_order.duplicate()

static func place_slug(place_id: String) -> String:
	var pid := place_id.strip_edges()
	if pid.begins_with("city:"):
		return pid.trim_prefix("city:")
	if pid.begins_with("site:"):
		return pid.trim_prefix("site:")
	return pid

static func place_id_from_area(area_id: String) -> String:
	var aid := area_id.strip_edges()
	if aid.is_empty():
		return ""
	_ensure_loaded()
	if _areas_by_id.has(aid):
		var p := str((_areas_by_id[aid] as Dictionary).get("place_id", "")).strip_edges()
		if not p.is_empty():
			return p
	var parts := aid.split(":")
	if parts.size() >= 2 and (parts[0] == "camp" or parts[0] == "hood" or parts[0] == "route"):
		var sl := parts[1].strip_edges()
		if not sl.is_empty():
			return "city:" + sl
	return ""

static func place_id_from_interior(interior_id: String) -> String:
	var iid := interior_id.strip_edges()
	var ci := iid.find(":")
	if ci <= 0:
		return ""
	var pfx := iid.substr(0, ci).strip_edges()
	if pfx.is_empty():
		return ""
	_ensure_loaded()
	if _roster_prefix_to_place.has(pfx):
		return str(_roster_prefix_to_place[pfx])
	_ensure_wayposts_loaded()
	if _famous_prefix_to_place.has(pfx):
		return str(_famous_prefix_to_place[pfx])
	var cand := "city:" + pfx
	if _cities_by_id.has(cand):
		return cand
	return ""

static func place_name(place_id: String) -> String:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		return ""
	_ensure_wayposts_loaded()
	if _names_by_place.has(pid):
		return str(_names_by_place[pid])
	return pid

static func place_region(place_id: String) -> String:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		return ""
	_ensure_wayposts_loaded()
	if _regions_by_place.has(pid):
		return str(_regions_by_place[pid])
	return ""

static func finale_area_id(place_id: String) -> String:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		return ""
	var hoods_v: Variant = city(pid).get("neighbourhoods", [])
	if hoods_v is Array:
		for h_v in (hoods_v as Array):
			if h_v is Dictionary and str((h_v as Dictionary).get("role", "")) == "finale":
				return str((h_v as Dictionary).get("id", "")).strip_edges()
	return ""

static func is_finale_area(area_id: String) -> bool:
	var aid := area_id.strip_edges()
	if aid.is_empty():
		return false
	return str(area(aid).get("role", "")) == "finale"

static func camp_area_id(place_id: String) -> String:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		return ""
	var c := city(pid)
	var camp_v: Variant = c.get("camp", {})
	if camp_v is Dictionary:
		var cid := str((camp_v as Dictionary).get("id", "")).strip_edges()
		if not cid.is_empty():
			return cid
	if pid.begins_with("city:"):
		var sl := place_slug(pid)
		if not sl.is_empty():
			return "camp:" + sl
	return ""

static func is_ready(place_id: String) -> bool:
	_ensure_loaded()
	if not _cities_by_id.has(place_id):
		return false
	var c: Dictionary = _cities_by_id[place_id]
	var r: Variant = c.get("ready", false)
	return typeof(r) == TYPE_BOOL and bool(r) == true

static func city(place_id: String) -> Dictionary:
	_ensure_loaded()
	if not _cities_by_id.has(place_id):
		return {}
	return (_cities_by_id[place_id] as Dictionary).duplicate(true)

static func areas_of(place_id: String) -> Array:
	_ensure_loaded()
	if not _areas_by_place.has(place_id):
		return []
	var out: Array = []
	for a in _areas_by_place[place_id]:
		out.append((a as Dictionary).duplicate(true))
	return out

static func area(area_id: String) -> Dictionary:
	_ensure_loaded()
	if not _areas_by_id.has(area_id):
		return {}
	return (_areas_by_id[area_id] as Dictionary).duplicate(true)

static func route(route_id: String) -> Dictionary:
	_ensure_loaded()
	if not _routes_by_id.has(route_id):
		return {}
	return (_routes_by_id[route_id] as Dictionary).duplicate(true)

static func routes_of(place_id: String) -> Array:
	_ensure_loaded()
	if not _routes_by_place.has(place_id):
		return []
	var out: Array = []
	for r in _routes_by_place[place_id]:
		out.append((r as Dictionary).duplicate(true))
	return out

static func routes_at(area_id: String) -> Array:
	_ensure_loaded()
	var out: Array = []
	var pid := ""
	if _areas_by_id.has(area_id):
		pid = str((_areas_by_id[area_id] as Dictionary).get("place_id", ""))
	var candidates: Array = _routes_by_place.get(pid, []) if not pid.is_empty() else _routes_by_id.values()
	for r_var in candidates:
		if not (r_var is Dictionary):
			continue
		var r: Dictionary = r_var
		var ends_var: Variant = r.get("ends", [])
		if ends_var is Array and area_id in (ends_var as Array):
			out.append(r.duplicate(true))
	return out

static func _anchor_block_origin(area_dict: Dictionary) -> Vector2i:
	var anchor_var: Variant = area_dict.get("anchor", {})
	var anchor: Dictionary = anchor_var if anchor_var is Dictionary else {}
	var lat := float(anchor.get("lat", 0.0))
	var lon := float(anchor.get("lon", 0.0))
	var cells_var: Variant = area_dict.get("cells", [1, 1])
	var cells_arr: Array = cells_var if cells_var is Array else [1, 1]
	var cols: int = int(cells_arr[0]) if cells_arr.size() >= 1 else 1
	var rows: int = int(cells_arr[1]) if cells_arr.size() >= 2 else 1
	var anchor_cell := Grid.latlon_to_cell(lat, lon)
	var half_x: int = int((cols - 1) / 2)
	var half_y: int = int((rows - 1) / 2)
	return anchor_cell - Vector2i(half_x, half_y)

static func block_origin(area_dict: Dictionary) -> Vector2i:
	var kind := str(area_dict.get("kind", ""))
	if kind != "camp" and area_dict.has("at") and area_dict["at"] is Array:
		var at_arr: Array = area_dict["at"]
		var dx: int = int(at_arr[0]) if at_arr.size() >= 1 else 0
		var dy: int = int(at_arr[1]) if at_arr.size() >= 2 else 0
		var pid := str(area_dict.get("place_id", ""))
		if pid.is_empty() and area_dict.has("id"):
			_ensure_loaded()
			var cached: Variant = _areas_by_id.get(str(area_dict["id"]), {})
			if cached is Dictionary:
				pid = str((cached as Dictionary).get("place_id", ""))
		if not pid.is_empty():
			_ensure_loaded()
			if _cities_by_id.has(pid):
				var camp_var: Variant = (_cities_by_id[pid] as Dictionary).get("camp", {})
				if camp_var is Dictionary and not (camp_var as Dictionary).is_empty():
					return _anchor_block_origin(camp_var as Dictionary) + Vector2i(dx, dy)
	return _anchor_block_origin(area_dict)

static func block_cells(area_dict: Dictionary) -> Array[Vector2i]:
	var orig := block_origin(area_dict)
	var cells_var: Variant = area_dict.get("cells", [1, 1])
	var cells_arr: Array = cells_var if cells_var is Array else [1, 1]
	var cols: int = int(cells_arr[0]) if cells_arr.size() >= 1 else 1
	var rows: int = int(cells_arr[1]) if cells_arr.size() >= 2 else 1
	var result: Array[Vector2i] = []
	for dy in range(rows):
		for dx in range(cols):
			result.append(Vector2i(orig.x + dx, orig.y + dy))
	return result

static func city_bounds(place_id: String) -> Rect2i:
	_ensure_loaded()
	if not _areas_by_place.has(place_id):
		return Rect2i(0, 0, 0, 0)
	var areas: Array = _areas_by_place[place_id]
	if areas.is_empty():
		return Rect2i(0, 0, 0, 0)
	var first := true
	var min_x := 0
	var min_y := 0
	var max_x := 0
	var max_y := 0
	for a_var in areas:
		if not (a_var is Dictionary):
			continue
		var a: Dictionary = a_var
		var orig := block_origin(a)
		var cells_var: Variant = a.get("cells", [1, 1])
		var cells_arr: Array = cells_var if cells_var is Array else [1, 1]
		var cols: int = int(cells_arr[0]) if cells_arr.size() >= 1 else 1
		var rows: int = int(cells_arr[1]) if cells_arr.size() >= 2 else 1
		if first:
			min_x = orig.x
			min_y = orig.y
			max_x = orig.x + cols
			max_y = orig.y + rows
			first = false
		else:
			min_x = mini(min_x, orig.x)
			min_y = mini(min_y, orig.y)
			max_x = maxi(max_x, orig.x + cols)
			max_y = maxi(max_y, orig.y + rows)
	if first:
		return Rect2i(0, 0, 0, 0)
	return Rect2i(min_x, min_y, max_x - min_x, max_y - min_y)

static func distance_m(place_id: String, area_id: String) -> float:
	_ensure_loaded()
	_ensure_wayposts_loaded()
	if not _wayposts_by_place.has(place_id) or not _areas_by_id.has(area_id):
		return 0.0
	var wp: Dictionary = _wayposts_by_place[place_id]
	var a: Dictionary = _areas_by_id[area_id]
	var anchor_var: Variant = a.get("anchor", {})
	var anchor: Dictionary = anchor_var if anchor_var is Dictionary else {}
	return Grid.ground_distance_m(
		float(wp.get("lat", 0.0)),
		float(wp.get("lon", 0.0)),
		float(anchor.get("lat", 0.0)),
		float(anchor.get("lon", 0.0))
	)

static func validate_landmark_stamps(place_id: String = "") -> Dictionary:
	_ensure_loaded()
	var known_stamps := {}
	for sid_key in TileSynth2.STAMP_TABLE.keys():
		var sdef: Dictionary = TileSynth2.STAMP_TABLE[sid_key]
		var sname := str(sdef.get("id", ""))
		if not sname.is_empty():
			known_stamps[sname] = true

	var errors: Array[String] = []
	var target_places: Array = [place_id] if not place_id.is_empty() else _cities_by_id.keys()
	for pid in target_places:
		if not _areas_by_place.has(pid):
			errors.append("unknown place_id '%s'" % str(pid))
			continue
		for a_var in _areas_by_place[pid]:
			var a: Dictionary = a_var
			var akind := str(a.get("kind", ""))
			if akind != "hood" and akind != "route":
				continue
			var lms_var: Variant = a.get("landmarks", [])
			if not (lms_var is Array):
				continue
			for lm_var in lms_var:
				if not (lm_var is Dictionary):
					continue
				var lm: Dictionary = lm_var
				if not lm.has("stamp"):
					continue
				var stamp_str := str(lm.get("stamp", ""))
				var is_pending := str(lm.get("art", "")) == "pending"
				if is_pending:
					if known_stamps.has(stamp_str):
						errors.append("%s landmark '%s' marks existing stamp '%s' as pending" % [str(a.get("id", "")), str(lm.get("name", "")), stamp_str])
				else:
					if not known_stamps.has(stamp_str):
						errors.append("%s landmark '%s' has unknown stamp '%s' without art=pending" % [str(a.get("id", "")), str(lm.get("name", "")), stamp_str])
	return {
		"ok": errors.is_empty(),
		"errors": errors,
	}
