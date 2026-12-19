class_name EncounterRoller
extends RefCounted

## game/encounters/encounter_roller.gd — Per-Step Tall-Grass & Haunted-Interior Encounter Roller (Slice 3, Phase 6 P6-1)
## Contract: docs/implementation_plan_encounters_and_catching.md §4.1–§4.4,
##           docs/design_encounters_and_haunted_zones.md §1,
##           docs/design_world_generation.md §4

const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const SpawnDirector := preload("res://encounters/spawn_director.gd")
const LevelRule := preload("res://encounters/level_rule.gd")
const OverworldAbilitiesRef := preload("res://encounters/overworld_abilities.gd")
const PokemonInstanceRef := preload("res://creatures/pokemon.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const GRASS_ENCOUNTER_RATE: float = 0.10
const HAUNTED_INTERIOR_ENCOUNTER_RATE: float = 0.12
const SUBWAY_ENCOUNTER_RATE: float = 0.05
const FISHING_DEFAULT_RATE: float = 0.50


static func _get_config() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		return (ml as SceneTree).root.get_node_or_null("/root/Config")
	return null


static func get_grass_encounter_rate() -> float:
	var cfg := _get_config()
	if cfg != null and "grass_encounter_rate" in cfg:
		return float(cfg.get("grass_encounter_rate"))
	return GRASS_ENCOUNTER_RATE


static func get_haunted_interior_encounter_rate() -> float:
	var cfg := _get_config()
	if cfg != null and "haunted_interior_encounter_rate" in cfg:
		return float(cfg.get("haunted_interior_encounter_rate"))
	return HAUNTED_INTERIOR_ENCOUNTER_RATE


static func get_subway_encounter_rate() -> float:
	var cfg := _get_config()
	if cfg != null and "subway_encounter_rate" in cfg:
		return float(cfg.get("subway_encounter_rate"))
	return SUBWAY_ENCOUNTER_RATE


static func familiarity_tier_from_days(explore_days: int) -> String:
	if explore_days >= 10:
		return "mastered"
	if explore_days >= 3:
		return "familiar"
	if explore_days >= 1:
		return "known"
	return "unknown"


static func familiarity_multiplier(tier: String) -> float:
	match tier:
		"mastered":
			return 0.50
		"familiar":
			return 0.75
		_:
			return 1.00


static func _lookup_species_data(dex: int, step_ctx: Dictionary) -> Dictionary:
	var sp_lookup: Callable = step_ctx.get("species_lookup", Callable())
	if sp_lookup.is_valid():
		var d: Variant = sp_lookup.call(dex)
		return d as Dictionary if d is Dictionary else {}
	var cdir: String = str(step_ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	return AssetDBRef.species(dex, "", cdir)


static func _build_wild_instance(
	dex: int,
	level: int,
	lead_ctx: Dictionary,
	step_ctx: Dictionary,
	rng: RandomNumberGenerator,
	extra_opts: Dictionary = {}
) -> RefCounted:
	var sp_data := _lookup_species_data(dex, step_ctx)
	var base_opts: Dictionary = extra_opts.duplicate(false)
	if not sp_data.is_empty():
		base_opts["species_data"] = sp_data
	if step_ctx.has("cache_dir"):
		base_opts["cache_dir"] = str(step_ctx["cache_dir"])
	var mv_lookup: Callable = step_ctx.get("move_lookup", Callable())
	if mv_lookup.is_valid():
		base_opts["move_lookup"] = mv_lookup
	if step_ctx.has("wild_held_item_table"):
		base_opts["wild_held_item_table"] = step_ctx["wild_held_item_table"]
	var lead_ability_id := int(lead_ctx.get("lead_ability_id", 0))
	var gen_opts := OverworldAbilitiesRef.build_wild_gen_opts(lead_ability_id, lead_ctx, sp_data, rng, base_opts)
	return PokemonInstanceRef.generate_wild(dex, level, rng, gen_opts)


static func _is_dexnav_target_hit(step_ctx: Dictionary) -> bool:
	var dn_v: Variant = step_ctx.get("dexnav", null)
	if not (dn_v is Dictionary):
		return false
	var dn: Dictionary = dn_v
	if not bool(dn.get("active", false)):
		return false
	if bool(dn.get("on_target_tile", false)):
		return true
	if step_ctx.has("player_tile") and dn.has("target_tile"):
		return Vector2i(step_ctx["player_tile"]) == Vector2i(dn["target_tile"])
	return false


static func _roll_dexnav_encounter(
	step_ctx: Dictionary,
	lead_ctx: Dictionary,
	next_repel: int,
	rng: RandomNumberGenerator
) -> Dictionary:
	var dn: Dictionary = step_ctx["dexnav"]
	var target_dex := clampi(int(dn.get("target_dex", 1)), 1, 905)
	var search_level := maxi(0, int(dn.get("search_level", 0)))
	var chain := maxi(0, int(dn.get("chain", 0)))

	var zone := str(step_ctx.get("zone", "wilds"))
	var time_band := str(step_ctx.get("time_band", "day"))
	var haunt_stage := int(step_ctx.get("haunt_stage", 0))
	var is_faction := not str(step_ctx.get("faction", "")).strip_edges().is_empty()
	var band := LevelRule.resolve_ctx_wild_band(step_ctx, false, time_band, haunt_stage, "EncounterRoller._roll_dexnav_encounter")
	var base_lv := band.x + floori(rng.randf() * float(band.y - band.x + 1))
	var lv_boost := mini(10, int(chain / 5))
	var lv_cap := LevelRule.faction_level_cap() if is_faction else 100
	var level := clampi(base_lv + lv_boost, 1, mini(lv_cap, band.y + lv_boost))

	var base_31 := 3 if search_level >= 50 else (2 if search_level >= 25 else (1 if search_level >= 5 else 0))
	var chain_31 := 1 if (chain > 0 and (chain % 5) == 0) else 0
	var guaranteed_31 := mini(3, base_31 + chain_31)
	var shiny_rerolls := 4 if chain >= 50 else (2 if chain >= 20 else (1 if chain >= 5 else 0))

	var extra_opts: Dictionary = {
		"guaranteed_31_ivs": guaranteed_31,
		"shiny_rerolls": shiny_rerolls,
	}
	var sp_data := _lookup_species_data(target_dex, step_ctx)
	var ha_rolled := false
	if search_level >= 10 and int(sp_data.get("hidden_ability_id", 0)) > 0:
		var ha_chance := 0.25 if search_level >= 50 else (0.20 if search_level >= 25 else 0.15)
		if rng.randf() < ha_chance:
			extra_opts["ability_slot"] = 2
			ha_rolled = true

	var wild_inst := _build_wild_instance(target_dex, level, lead_ctx, step_ctx, rng, extra_opts)
	return {
		"dex": target_dex,
		"level": level,
		"level_band": band,
		"pool": "dexnav",
		"ghost_share": SpawnDirector.compute_ghost_share(zone, time_band, haunt_stage),
		"from_distortion_field": false,
		"is_ultra_beast": false,
		"in_haunted_interior": false,
		"is_haunted_interior": false,
		"place_field_id": zone,
		"from_dexnav": true,
		"guaranteed_31_ivs": guaranteed_31,
		"dexnav_ha_rolled": ha_rolled,
		"triggered": true,
		"repelled": false,
		"effective_rate": 1.0,
		"repel_steps_remaining": next_repel,
		"wild_instance": wild_inst,
	}


static func build_street_pokemon_encounter(dex: int, step_ctx: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var target_dex := clampi(dex, 1, 905)
	var zone := str(step_ctx.get("zone", "wilds")).strip_edges().to_lower()
	if zone.is_empty():
		zone = "wilds"
	var time_band := str(step_ctx.get("time_band", "day"))
	var haunt_stage := int(step_ctx.get("haunt_stage", 0))
	var is_haunted_pool := bool(step_ctx.get("is_haunted_pool", false))
	var band := LevelRule.resolve_ctx_wild_band(step_ctx, is_haunted_pool, time_band, haunt_stage, "EncounterRoller.build_street_pokemon_encounter")
	var level := clampi(band.x + floori(r.randf() * float(band.y - band.x + 1)), band.x, band.y)
	var lead_ctx := OverworldAbilitiesRef.extract_lead_context(step_ctx)
	var wild_inst := _build_wild_instance(target_dex, level, lead_ctx, step_ctx, r)
	return {
		"dex": target_dex,
		"level": level,
		"level_band": band,
		"pool": "street_pokemon",
		"ghost_share": SpawnDirector.compute_ghost_share(zone, time_band, haunt_stage),
		"from_street_pokemon": true,
		"from_dexnav": false,
		"from_distortion_field": false,
		"is_ultra_beast": false,
		"in_haunted_interior": false,
		"is_haunted_interior": false,
		"place_field_id": zone,
		"triggered": true,
		"repelled": false,
		"effective_rate": 1.0,
		"wild_instance": wild_inst,
	}


static func on_player_step(step_ctx: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()

	# 1. Snapshot Repel state & extract lead context (party slot 0 works even when fainted)
	var repel_steps: int = maxi(0, int(step_ctx.get("repel_steps", 0)))
	var repel_was_active: bool = (repel_steps > 0) or bool(step_ctx.get("repel_active", false))
	var next_repel: int = maxi(0, repel_steps - 1)
	var lead_ctx: Dictionary = OverworldAbilitiesRef.extract_lead_context(step_ctx)
	var lead_ability_id: int = int(lead_ctx["lead_ability_id"])
	var lead_party_level: int = int(lead_ctx["lead_party_level"])

	# 2. Home porch gate
	var in_home_porch: bool = bool(step_ctx.get("in_home_porch", false))
	var intrusion_active: bool = bool(step_ctx.get("intrusion_active", false))
	if in_home_porch and not intrusion_active:
		return {
			"triggered": false,
			"repelled": false,
			"effective_rate": 0.0,
			"repel_steps_remaining": next_repel,
		}

	# 3. DexNav target-tile check (bypasses random roll & Repel suppression)
	if _is_dexnav_target_hit(step_ctx):
		return _roll_dexnav_encounter(step_ctx, lead_ctx, next_repel, rng)

	# 4. Surface eligibility
	var in_haunted_interior: bool = bool(step_ctx.get("in_haunted_interior", false))
	var is_fishing: bool = bool(step_ctx.get("is_fishing", false))
	var tile_class: int = int(step_ctx.get("tile_class", TileSynth2.TILE_GRASS))
	var encounter_zone: String = str(step_ctx.get("encounter_zone", "")).strip_edges().to_lower()

	var base_rate: float = 0.0
	if in_haunted_interior:
		base_rate = get_haunted_interior_encounter_rate()
	elif encounter_zone == "subway":
		base_rate = get_subway_encounter_rate()
	elif not encounter_zone.is_empty():
		base_rate = get_grass_encounter_rate()
	elif is_fishing:
		base_rate = float(step_ctx.get("fishing_base_rate", FISHING_DEFAULT_RATE))
	elif tile_class == TileSynth2.TILE_TALL_GRASS:
		base_rate = get_grass_encounter_rate()
	else:
		return {
			"triggered": false,
			"repelled": false,
			"effective_rate": 0.0,
			"repel_steps_remaining": next_repel,
		}

	# 5. Effective rate = clampf(base_rate * fam_mult * ability_mult, 0.0, 1.0)
	var fam_tier: String = str(step_ctx.get("familiarity_tier", ""))
	if fam_tier.is_empty() and step_ctx.has("explore_days"):
		fam_tier = familiarity_tier_from_days(int(step_ctx.get("explore_days", 1)))
	var fam_mult: float = familiarity_multiplier(fam_tier)
	var ability_mult: float = OverworldAbilitiesRef.encounter_rate_multiplier(lead_ability_id, step_ctx)
	var effective_rate: float = clampf(base_rate * fam_mult * ability_mult, 0.0, 1.0)

	# 6. Step trigger roll
	var u_step: float = rng.randf()
	if u_step >= effective_rate:
		return {
			"triggered": false,
			"repelled": false,
			"effective_rate": effective_rate,
			"repel_steps_remaining": next_repel,
		}

	# 7. Species & level roll
	var rolled: Dictionary = SpawnDirector.roll_encounter(step_ctx, rng)

	# 8. Repel level filter (Gen VI-VIII: party slot 0 level even if fainted)
	if repel_was_active and int(rolled.get("level", 1)) < lead_party_level:
		return {
			"triggered": false,
			"repelled": true,
			"effective_rate": effective_rate,
			"repel_steps_remaining": next_repel,
			"suppressed_encounter": rolled,
		}

	# 9. Wild PokemonInstance generation (#28 nature, #56 opposite gender, #14 held item boost)
	var wild_inst := _build_wild_instance(int(rolled.get("dex", 1)), int(rolled.get("level", 1)), lead_ctx, step_ctx, rng)

	var result: Dictionary = rolled.duplicate(true)
	result["triggered"] = true
	result["repelled"] = false
	result["from_dexnav"] = false
	result["is_haunted_interior"] = in_haunted_interior
	result["place_field_id"] = str(rolled.get("place_field_id", step_ctx.get("zone", "wilds")))
	result["effective_rate"] = effective_rate
	result["repel_steps_remaining"] = next_repel
	result["wild_instance"] = wild_inst
	return result
