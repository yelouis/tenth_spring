class_name SpawnDirector
extends RefCounted

## game/encounters/spawn_director.gd — Ghost-Share, Team-Relative Levels & Wild Spawn Director (Slice 3, Item 46 / Item 187)
## Contract: docs/implementation_plan_world_generation_slice3.md §3–§5,
##           docs/design_encounters_and_haunted_zones.md §2–§4, docs/design_long_game.md §4.2, Decision 142

const CellClassifier := preload("res://world/cell_classifier.gd")
const DistortionFields := preload("res://world/distortion_fields.gd")
const LevelRule := preload("res://encounters/level_rule.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const OverworldAbilitiesRef := preload("res://encounters/overworld_abilities.gd")

const SPAWN_TABLES_PATH: String = "res://config/spawn_tables.json"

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
	var ub_gate_cleared: bool = bool(ctx.get("ub_gate_cleared", false))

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
			if anchors_held >= 6 and ub_gate_cleared and u_ub < DistortionFields.get_ultra_beast_share():
				var ub_pool: Array = tables.get("ultra_beast_pool", [793])
				var ub_idx: int = clampi(floori(u_pick * float(ub_pool.size())), 0, ub_pool.size() - 1)
				var ub_dex: int = int(ub_pool[ub_idx])
				var ub_band: Vector2i = LevelRule.resolve_ctx_wild_band(ctx, false, time_band, haunt_stage, "SpawnDirector.roll_encounter")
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
				var f_band: Vector2i = LevelRule.resolve_ctx_wild_band(ctx, false, time_band, haunt_stage, "SpawnDirector.roll_encounter")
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
	var band: Vector2i = LevelRule.resolve_ctx_wild_band(ctx, is_haunted, time_band, haunt_stage, "SpawnDirector.roll_encounter")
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
