class_name SpawnDirector
extends RefCounted

## game/encounters/spawn_director.gd — Ghost-Share, Distance Level Bands & Wild Spawn Director (Slice 3, Item 46)
## Contract: docs/implementation_plan_world_generation_slice3.md §3, §4, §5,
##           docs/design_encounters_and_haunted_zones.md §2–§4, Decision 32, Decision 35

const Grid := preload("res://world/grid.gd")
const PlacesPack := preload("res://world/places_pack.gd")
const CellClassifier := preload("res://world/cell_classifier.gd")
const DistortionFields := preload("res://world/distortion_fields.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const OverworldAbilitiesRef := preload("res://encounters/overworld_abilities.gd")

const SPAWN_TABLES_PATH: String = "res://config/spawn_tables.json"
const METERS_PER_MILE: float = 1609.344

const LEVEL_BANDS: Array = [
	{"max_miles": 2.0, "min_lv": 2, "max_lv": 10},
	{"max_miles": 10.0, "min_lv": 8, "max_lv": 22},
	{"max_miles": 50.0, "min_lv": 18, "max_lv": 38},
	{"max_miles": 300.0, "min_lv": 30, "max_lv": 50},
	{"max_miles": 1000.0, "min_lv": 42, "max_lv": 62},
	{"max_miles": 2000.0, "min_lv": 55, "max_lv": 75},
	{"max_miles": INF, "min_lv": 65, "max_lv": 85},
]

static var _tables_cache: Dictionary = {}
static var _filtered_pool_cache: Dictionary = {}

static func get_spawn_tables() -> Dictionary:
	if not _tables_cache.is_empty():
		return _tables_cache
	if FileAccess.file_exists(SPAWN_TABLES_PATH):
		var txt := FileAccess.get_file_as_string(SPAWN_TABLES_PATH)
		var parsed: Variant = JSON.parse_string(txt)
		if parsed is Dictionary:
			_tables_cache = parsed
			return _tables_cache
	return {}

static func compute_ghost_share(zone: String, time_band: String, haunt_stage: int = 0) -> float:
	var zone_base: float = float(CellClassifier.ZONE_BASE_GHOST_SHARE.get(zone, 0.06))
	var night_mult: float = 1.0
	if time_band == "night":
		night_mult = 3.0
	elif time_band == "dusk":
		night_mult = 1.5
	return clampf(zone_base * night_mult + 0.10 * float(maxi(0, haunt_stage)), 0.0, 0.80)

static func compute_distance_miles(cell: Vector2i, starter_place_id: String = "") -> float:
	if starter_place_id.is_empty() or not PlacesPack.has_place(starter_place_id):
		return 0.0
	var wp: Dictionary = PlacesPack.waypost(starter_place_id)
	if wp.is_empty():
		return 0.0
	var cell_ll: Vector2 = Grid.cell_center_latlon(cell)
	var dist_m: float = Grid.ground_distance_m(cell_ll.x, cell_ll.y, float(wp.get("lat", 0.0)), float(wp.get("lon", 0.0)))
	return dist_m / METERS_PER_MILE

static func resolve_area_real_anchor(area_id: String) -> Dictionary:
	if area_id.is_empty():
		return {"ok": false}
	var a: Dictionary = Neighbourhoods.area(area_id)
	if not a.is_empty():
		var anch_var: Variant = a.get("anchor", null)
		if anch_var is Dictionary and not (anch_var as Dictionary).is_empty():
			var anch: Dictionary = anch_var
			return {"ok": true, "lat": float(anch.get("lat", 0.0)), "lon": float(anch.get("lon", 0.0))}
		if str(a.get("kind", "")) == "route":
			var rid := str(a.get("route_id", ""))
			if not rid.is_empty():
				return resolve_area_real_anchor(rid)
	var bare_rid := area_id.split("#")[0] if area_id.contains("#") else area_id
	var r: Dictionary = Neighbourhoods.route(bare_rid)
	if not r.is_empty():
		var ends_var: Variant = r.get("ends", [])
		if ends_var is Array and (ends_var as Array).size() >= 2:
			var e0: Dictionary = resolve_area_real_anchor(str((ends_var as Array)[0]))
			var e1: Dictionary = resolve_area_real_anchor(str((ends_var as Array)[1]))
			if bool(e0.get("ok", false)) and bool(e1.get("ok", false)):
				return {
					"ok": true,
					"lat": (float(e0["lat"]) + float(e1["lat"])) * 0.5,
					"lon": (float(e0["lon"]) + float(e1["lon"])) * 0.5,
				}
	return {"ok": false}

static func compute_area_distance_miles(area_id: String, starter_place_id: String = "") -> float:
	if starter_place_id.is_empty() or not PlacesPack.has_place(starter_place_id):
		return 0.0
	var wp: Dictionary = PlacesPack.waypost(starter_place_id)
	if wp.is_empty():
		return 0.0
	var anch := resolve_area_real_anchor(area_id)
	if not bool(anch.get("ok", false)):
		return 0.0
	var dist_m: float = Grid.ground_distance_m(
		float(anch["lat"]),
		float(anch["lon"]),
		float(wp.get("lat", 0.0)),
		float(wp.get("lon", 0.0))
	)
	return dist_m / METERS_PER_MILE

static func compute_area_level_band(
	area_id: String,
	starter_place_id: String = "",
	is_haunted_pool: bool = false,
	time_band: String = "day",
	haunt_stage: int = 0
) -> Vector2i:
	var d := compute_area_distance_miles(area_id, starter_place_id)
	return compute_level_band(d, is_haunted_pool, time_band, haunt_stage)

static func compute_level_band(
	distance_miles: float,
	is_haunted_pool: bool = false,
	time_band: String = "day",
	haunt_stage: int = 0
) -> Vector2i:
	var d: float = maxf(0.0, distance_miles)
	var min_lv: int = 65
	var max_lv: int = 85
	for band in LEVEL_BANDS:
		if d < float(band["max_miles"]):
			min_lv = int(band["min_lv"])
			max_lv = int(band["max_lv"])
			break

	var bonus: int = 0
	if is_haunted_pool and time_band == "night":
		bonus += 2
	if haunt_stage > 0:
		bonus += 2 * maxi(0, haunt_stage)

	return Vector2i(clampi(min_lv + bonus, 1, 100), clampi(max_lv + bonus, 1, 100))

static func _filter_pool_cached(zone: String, pool_kind: String, biome: String, region: String) -> Array[Dictionary]:
	var key := "%s|%s|%s|%s" % [zone, pool_kind, biome, region]
	if _filtered_pool_cache.has(key):
		return _filtered_pool_cache[key]
	var tables := get_spawn_tables()
	var zones_dict: Dictionary = tables.get("zones", {})
	var z_entry: Dictionary = zones_dict.get(zone, zones_dict.get("wilds", {}))
	var raw_pool: Array = z_entry.get(pool_kind, [])
	var out: Array[Dictionary] = []
	for item_var in raw_pool:
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var biomes_arr: Array = item.get("biomes", ["all"])
		var regions_arr: Array = item.get("regions", ["all"])
		var biome_ok: bool = biomes_arr.has("all") or biomes_arr.has(biome)
		var region_ok: bool = regions_arr.has("all") or regions_arr.has(region)
		if biome_ok and region_ok:
			out.append(item)
	_filtered_pool_cache[key] = out
	return out

static func filter_pool(zone: String, pool_kind: String, biome: String, region: String) -> Array[Dictionary]:
	var cached: Array[Dictionary] = _filter_pool_cached(zone, pool_kind, biome, region)
	var out: Array[Dictionary] = []
	out.assign(cached.duplicate(false))
	return out

static func resolve_distance_miles(ctx: Dictionary) -> float:
	if ctx.has("distance_miles"):
		return float(ctx.get("distance_miles", 0.0))
	if ctx.has("area_id") and not str(ctx.get("area_id", "")).is_empty():
		return compute_area_distance_miles(str(ctx.get("area_id", "")), str(ctx.get("starter_place_id", "")))
	if ctx.has("cell"):
		var cell: Vector2i = ctx["cell"]
		var starter_pid: String = str(ctx.get("starter_place_id", ""))
		return compute_distance_miles(cell, starter_pid)
	return 0.0

static func _species_has_type(dex: int, target_type: String, species_lookup: Callable, cache_dir: String) -> bool:
	if target_type.is_empty():
		return false
	var sp: Dictionary = species_lookup.call(dex) if species_lookup.is_valid() else AssetDBRef.species(dex, "", cache_dir)
	var types_v: Variant = sp.get("types", [])
	if not (types_v is Array):
		return false
	for tv in (types_v as Array):
		if str(tv).strip_edges().to_lower() == target_type:
			return true
	return false

static func _weighted_pick(entries: Array[Dictionary], u: float) -> int:
	if entries.is_empty():
		return 1
	var total_weight: int = 0
	for e in entries:
		total_weight += maxi(1, int(e.get("weight", 1)))
	var target: float = clampf(u, 0.0, 0.999999) * float(total_weight)
	var acc: float = 0.0
	for e in entries:
		acc += float(maxi(1, int(e.get("weight", 1))))
		if target < acc:
			return int(e.get("dex", 1))
	return int(entries[entries.size() - 1].get("dex", 1))

static func roll_encounter(ctx: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()

	var zone: String = str(ctx.get("zone", "wilds"))
	var biome: String = str(ctx.get("biome", "plains"))
	var region: String = str(ctx.get("region", "South Atlantic"))
	var time_band: String = str(ctx.get("time_band", "day"))
	var haunt_stage: int = int(ctx.get("haunt_stage", 0))
	var in_haunted_interior: bool = bool(ctx.get("in_haunted_interior", false))
	var in_distortion_field: bool = bool(ctx.get("in_distortion_field", false))
	var anchors_held: int = int(ctx.get("anchors_held", 0))
	var necrozma_cleared: bool = bool(ctx.get("necrozma_cleared", false))
	var distance_miles: float = resolve_distance_miles(ctx)

	var lead_ability_id: int = OverworldAbilitiesRef.extract_lead_ability_id(ctx)
	var lure_type: String = OverworldAbilitiesRef.type_lure_for_ability(lead_ability_id)
	var sp_lookup: Callable = ctx.get("species_lookup", Callable())
	var cache_dir: String = str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))

	var ghost_share: float = 1.0 if in_haunted_interior else compute_ghost_share(zone, time_band, haunt_stage)
	var tables := get_spawn_tables()

	# 1. Check Distortion Field 40% foreign draw (outdoor only; skipped inside haunted interiors)
	if in_distortion_field and not in_haunted_interior:
		var u_field: float = rng.randf()
		if u_field < DistortionFields.get_foreign_share():
			var u_ub: float = rng.randf()
			var u_pick: float = rng.randf()
			var u_lv: float = rng.randf()
			if anchors_held >= 6 and necrozma_cleared and u_ub < DistortionFields.get_ultra_beast_share():
				var ub_pool: Array = tables.get("ultra_beast_pool", [793])
				var ub_idx: int = clampi(floori(u_pick * float(ub_pool.size())), 0, ub_pool.size() - 1)
				var ub_dex: int = int(ub_pool[ub_idx])
				var ub_band: Vector2i = compute_level_band(distance_miles, false, time_band, haunt_stage)
				var ub_lv: int = ub_band.x + floori(u_lv * float(ub_band.y - ub_band.x + 1))
				return {
					"dex": ub_dex,
					"level": clampi(ub_lv, ub_band.x, ub_band.y),
					"level_band": ub_band,
					"pool": "ultra_beast",
					"ghost_share": ghost_share,
					"from_distortion_field": true,
					"is_ultra_beast": true,
					"in_haunted_interior": false,
					"place_field_id": zone,
					"type_lure_applied": false,
				}
			else:
				var field_pool: Array = tables.get("non_legendary_field_pool", [1])
				var active_field_pool: Array = field_pool
				var field_lure_applied: bool = false
				if not lure_type.is_empty() and rng.randf() < OverworldAbilitiesRef.TYPE_LURE_CHANCE:
					var typed_field: Array = []
					for d_v in field_pool:
						if _species_has_type(int(d_v), lure_type, sp_lookup, cache_dir):
							typed_field.append(d_v)
					if not typed_field.is_empty():
						active_field_pool = typed_field
						field_lure_applied = true
				var f_idx: int = clampi(floori(u_pick * float(active_field_pool.size())), 0, active_field_pool.size() - 1)
				var f_dex: int = int(active_field_pool[f_idx])
				var f_band: Vector2i = compute_level_band(distance_miles, false, time_band, haunt_stage)
				var f_lv: int = f_band.x + floori(u_lv * float(f_band.y - f_band.x + 1))
				return {
					"dex": f_dex,
					"level": clampi(f_lv, f_band.x, f_band.y),
					"level_band": f_band,
					"pool": "field",
					"ghost_share": ghost_share,
					"from_distortion_field": true,
					"is_ultra_beast": false,
					"in_haunted_interior": false,
					"place_field_id": zone,
					"type_lure_applied": field_lure_applied,
				}

	# 2. Haunted interior forced pool OR standard cell encounter roll (regular vs haunted by ghost_share)
	var is_haunted: bool = true
	if not in_haunted_interior:
		var u_pool: float = rng.randf()
		is_haunted = (u_pool < ghost_share)
	var pool_kind: String = "haunted" if is_haunted else "regular"
	var candidates: Array[Dictionary] = _filter_pool_cached(zone, pool_kind, biome, region)
	if candidates.is_empty():
		candidates = _filter_pool_cached("wilds", pool_kind, "plains", "South Atlantic")

	var active_candidates: Array[Dictionary] = candidates
	var lure_applied: bool = false
	if not lure_type.is_empty() and rng.randf() < OverworldAbilitiesRef.TYPE_LURE_CHANCE:
		var typed_candidates: Array[Dictionary] = []
		for e in candidates:
			if _species_has_type(int(e.get("dex", 0)), lure_type, sp_lookup, cache_dir):
				typed_candidates.append(e)
		if not typed_candidates.is_empty():
			active_candidates = typed_candidates
			lure_applied = true

	var u_species: float = rng.randf()
	var u_level: float = rng.randf()
	var chosen_dex: int = _weighted_pick(active_candidates, u_species)
	var band: Vector2i = compute_level_band(distance_miles, is_haunted, time_band, haunt_stage)
	var level: int = band.x + floori(u_level * float(band.y - band.x + 1))

	return {
		"dex": chosen_dex,
		"level": clampi(level, band.x, band.y),
		"level_band": band,
		"pool": pool_kind,
		"ghost_share": ghost_share,
		"from_distortion_field": false,
		"is_ultra_beast": false,
		"in_haunted_interior": in_haunted_interior,
		"place_field_id": zone,
		"type_lure_applied": lure_applied,
	}
