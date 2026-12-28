extends Node

var walk_speed_mph: float = 15.0
var bicycle_speed_multiplier: float = 2.0
var wall_seconds_per_game_minute: float = 2.0
var player_walk_frames_per_tile: int = 16
var player_run_frames_per_tile: int = 8
var player_ledge_hop_frames: int = 32
var player_turn_frames: int = 8
var tile_meters: float = 8.0
var corridor_reveal_meters: float = 60.0
var base_access_meters: float = 500.0
var grass_encounter_rate: float = 0.10
var haunted_interior_encounter_rate: float = 0.12
var subway_encounter_rate: float = 0.05
var legendary_respawn_game_days: int = 30
var party_size: int = 6
var bag_cache_decay_game_days: int = 3
var haunt_growth_tick_game_days: int = 1
var distortion_field_interval_game_days: int = 3
var distortion_field_interval_escalated_game_days: int = 2
var distortion_field_duration_game_days: int = 1
var distortion_field_radius_miles: float = 10.0
var distortion_field_size_cells: int = 5
var distortion_field_foreign_share: float = 0.40
var ultra_beast_field_share: float = 0.02
var neighbourhoods_per_city: int = 8
var gateway_count: int = 4
var first_picks: int = 2
var finale_requires_finished: int = 5
var familiarity_tiers: Dictionary = {1: "known", 3: "familiar", 10: "mastered"}
var trainer_level_steps: Array = [
	{"minCitiesComplete": 0, "offset": -4},
	{"minCitiesComplete": 2, "offset": -2},
	{"minCitiesComplete": 4, "offset": 0},
	{"minCitiesComplete": 8, "offset": 2},
	{"minCitiesComplete": 14, "offset": 4},
]
var trainer_level_floor: int = 5
var wild_level_spread: int = 10
var empty_party_level: int = 5
var faction_level_bonus: int = 10
var faction_level_cap: int = 74
var park_wild_level_bonus: int = 5
var stamina_max: int = 100
var stamina_battle_cost: int = 4
var stamina_faint_cost: int = 10
var stamina_weary_below: int = 40
var stamina_waypost_bed_restore: int = 50
var stamina_item_restore: int = 25
var battle_volume: float = 0.8
var music_volume: float = 1.0

func _ready() -> void:
	load_tuning_config("res://config/tuning.json")

func load_tuning_config(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	var json = JSON.parse_string(text)
	if typeof(json) == TYPE_DICTIONARY:
		walk_speed_mph = json.get("walkSpeedMph", walk_speed_mph)
		bicycle_speed_multiplier = json.get("bicycleSpeedMultiplier", bicycle_speed_multiplier)
		wall_seconds_per_game_minute = json.get("wallSecondsPerGameMinute", wall_seconds_per_game_minute)
		player_walk_frames_per_tile = int(json.get("playerWalkFramesPerTile", player_walk_frames_per_tile))
		player_run_frames_per_tile = int(json.get("playerRunFramesPerTile", player_run_frames_per_tile))
		player_ledge_hop_frames = int(json.get("playerLedgeHopFrames", player_ledge_hop_frames))
		player_turn_frames = int(json.get("playerTurnFrames", player_turn_frames))
		tile_meters = json.get("tileMeters", tile_meters)
		corridor_reveal_meters = json.get("corridorRevealMeters", corridor_reveal_meters)
		base_access_meters = json.get("baseAccessMeters", base_access_meters)
		grass_encounter_rate = json.get("grassEncounterRate", grass_encounter_rate)
		haunted_interior_encounter_rate = json.get("hauntedInteriorEncounterRate", haunted_interior_encounter_rate)
		subway_encounter_rate = float(json.get("subwayEncounterRate", json.get("subway_encounter_rate", subway_encounter_rate)))
		legendary_respawn_game_days = json.get("legendaryRespawnGameDays", legendary_respawn_game_days)
		party_size = json.get("partySize", party_size)
		bag_cache_decay_game_days = json.get("bagCacheDecayGameDays", bag_cache_decay_game_days)
		haunt_growth_tick_game_days = json.get("hauntGrowthTickGameDays", haunt_growth_tick_game_days)
		distortion_field_interval_game_days = int(json.get("distortionFieldIntervalGameDays", distortion_field_interval_game_days))
		distortion_field_interval_escalated_game_days = int(json.get("distortionFieldIntervalEscalatedGameDays", distortion_field_interval_escalated_game_days))
		distortion_field_duration_game_days = int(json.get("distortionFieldDurationGameDays", distortion_field_duration_game_days))
		distortion_field_radius_miles = float(json.get("distortionFieldRadiusMiles", distortion_field_radius_miles))
		distortion_field_size_cells = int(json.get("distortionFieldSizeCells", distortion_field_size_cells))
		distortion_field_foreign_share = float(json.get("distortionFieldForeignShare", distortion_field_foreign_share))
		ultra_beast_field_share = float(json.get("ultraBeastFieldShare", ultra_beast_field_share))
		neighbourhoods_per_city = int(json.get("neighbourhoodsPerCity", neighbourhoods_per_city))
		gateway_count = int(json.get("gatewayCount", gateway_count))
		first_picks = int(json.get("firstPicks", first_picks))
		finale_requires_finished = int(json.get("finaleRequiresFinished", finale_requires_finished))
		if json.has("familiarityTiers"):
			familiarity_tiers = json["familiarityTiers"]
		if json.has("trainerLevelSteps") and json["trainerLevelSteps"] is Array:
			trainer_level_steps = json["trainerLevelSteps"]
		trainer_level_floor = int(json.get("trainerLevelFloor", trainer_level_floor))
		wild_level_spread = int(json.get("wildLevelSpread", wild_level_spread))
		empty_party_level = int(json.get("emptyPartyLevel", empty_party_level))
		faction_level_bonus = int(json.get("factionLevelBonus", json.get("faction_level_bonus", faction_level_bonus)))
		faction_level_cap = int(json.get("factionLevelCap", json.get("faction_level_cap", faction_level_cap)))
		park_wild_level_bonus = int(json.get("parkWildLevelBonus", json.get("park_wild_level_bonus", park_wild_level_bonus)))
		stamina_max = int(json.get("staminaMax", stamina_max))
		stamina_battle_cost = int(json.get("staminaBattleCost", stamina_battle_cost))
		stamina_faint_cost = int(json.get("staminaFaintCost", stamina_faint_cost))
		stamina_weary_below = int(json.get("staminaWearyBelow", stamina_weary_below))
		stamina_waypost_bed_restore = int(json.get("staminaWaypostBedRestore", stamina_waypost_bed_restore))
		stamina_item_restore = int(json.get("staminaItemRestore", stamina_item_restore))
		battle_volume = clampf(float(json.get("battleVolume", battle_volume)), 0.0, 1.0)
		music_volume = clampf(float(json.get("musicVolume", music_volume)), 0.0, 1.0)
