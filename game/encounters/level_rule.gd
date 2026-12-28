class_name LevelRule
extends RefCounted

## game/encounters/level_rule.gd — Team-Relative Trainer & Wild Level Rule (Item 187 / M249, Decision 142)
## Contract: docs/implementation_plan_caricature_rollout.md §5.11; docs/design_long_game.md §4.2.

const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")

const DEFAULT_TRAINER_LEVEL_STEPS: Array = [
	{"minCitiesComplete": 0, "offset": -4},
	{"minCitiesComplete": 2, "offset": -2},
	{"minCitiesComplete": 4, "offset": 0},
	{"minCitiesComplete": 8, "offset": 2},
	{"minCitiesComplete": 14, "offset": 4},
]
const DEFAULT_TRAINER_LEVEL_FLOOR: int = 5
const DEFAULT_WILD_LEVEL_SPREAD: int = 10
const DEFAULT_EMPTY_PARTY_LEVEL: int = 5
const DEFAULT_FACTION_LEVEL_BONUS: int = 10
const DEFAULT_FACTION_LEVEL_CAP: int = 74
const DEFAULT_PARK_LEVEL_BONUS: int = 5
const FACTION_WILD_SPREAD: int = 2


static func _get_config() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		return (ml as SceneTree).root.get_node_or_null("/root/Config")
	return null


static func trainer_level_steps() -> Array:
	var cfg := _get_config()
	if cfg != null and "trainer_level_steps" in cfg:
		var steps_v: Variant = cfg.get("trainer_level_steps")
		if steps_v is Array and not (steps_v as Array).is_empty():
			return steps_v as Array
	return DEFAULT_TRAINER_LEVEL_STEPS


static func trainer_level_floor() -> int:
	var cfg := _get_config()
	if cfg != null and "trainer_level_floor" in cfg:
		return clampi(int(cfg.get("trainer_level_floor")), 1, 100)
	return DEFAULT_TRAINER_LEVEL_FLOOR


static func wild_level_spread() -> int:
	var cfg := _get_config()
	if cfg != null and "wild_level_spread" in cfg:
		return int(cfg.get("wild_level_spread"))
	return DEFAULT_WILD_LEVEL_SPREAD


static func empty_party_level() -> int:
	var cfg := _get_config()
	if cfg != null and "empty_party_level" in cfg:
		return int(cfg.get("empty_party_level"))
	return DEFAULT_EMPTY_PARTY_LEVEL


static func party_top_level(party: Array) -> int:
	var best: int = 0
	for m_v in party:
		var lv: int = 0
		if m_v is Dictionary:
			lv = int((m_v as Dictionary).get("level", 0))
		elif m_v is Object:
			lv = int((m_v as Object).get("level"))
		if lv > best:
			best = lv
	return best if best > 0 else empty_party_level()


static func cities_complete(db) -> int:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return 0
	var count: int = 0
	for pid in NeighbourhoodsRef.city_ids():
		if NeighbourhoodProgressRef.city_complete(db, pid):
			count += 1
	return count


static func step_for(n: int) -> int:
	var rows := trainer_level_steps()
	var eff_n: int = maxi(0, n)
	var offset: int = -4
	if not rows.is_empty() and rows[0] is Dictionary:
		offset = int((rows[0] as Dictionary).get("offset", -4))
	for row_v in rows:
		if row_v is Dictionary:
			var row: Dictionary = row_v as Dictionary
			if int(row.get("minCitiesComplete", 0)) <= eff_n:
				offset = int(row.get("offset", offset))
	return offset


static func park_level_bonus() -> int:
	var cfg := _get_config()
	if cfg != null and cfg.get("park_wild_level_bonus") != null:
		return maxi(0, int(cfg.get("park_wild_level_bonus")))
	return DEFAULT_PARK_LEVEL_BONUS


static func is_park_place(place_id: String) -> bool:
	return place_id.strip_edges().to_lower().begins_with("site:")


static func trainer_level(top: int, n: int, is_park: bool = false) -> int:
	var p_bonus: int = park_level_bonus() if is_park else 0
	return clampi(top + step_for(n) + p_bonus, trainer_level_floor(), 100)


static func wild_band(
	t: int,
	is_haunted_pool: bool = false,
	time_band: String = "day",
	haunt_stage: int = 0,
	is_park: bool = false
) -> Vector2i:
	var min_lv: int = maxi(2, t - wild_level_spread())
	var max_lv: int = clampi(t, 2, 100)
	var bonus: int = 0
	if is_park:
		bonus += park_level_bonus()
	if is_haunted_pool and time_band == "night":
		bonus += 2
	if haunt_stage > 0:
		bonus += 2 * maxi(0, haunt_stage)
	return Vector2i(clampi(min_lv + bonus, 1, 100), clampi(max_lv + bonus, 1, 100))


static func trainer_level_for_db(db, place_id: String = "") -> int:
	var is_park: bool = is_park_place(place_id)
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return trainer_level(empty_party_level(), 0, is_park)
	var party: Array = db.call("get_party") as Array if db.has_method("get_party") else []
	return trainer_level(party_top_level(party), cities_complete(db), is_park)


static func faction_level_bonus() -> int:
	var cfg := _get_config()
	if cfg != null and cfg.get("faction_level_bonus") != null:
		return int(cfg.get("faction_level_bonus"))
	return DEFAULT_FACTION_LEVEL_BONUS


static func faction_level_cap() -> int:
	var cfg := _get_config()
	if cfg != null and cfg.get("faction_level_cap") != null:
		return clampi(int(cfg.get("faction_level_cap")), trainer_level_floor(), 100)
	return DEFAULT_FACTION_LEVEL_CAP


static func faction_level(top: int) -> int:
	return clampi(top + faction_level_bonus(), trainer_level_floor(), faction_level_cap())


static func faction_wild_band(top: int) -> Vector2i:
	var f: int = faction_level(top)
	return Vector2i(maxi(2, f - FACTION_WILD_SPREAD), f)


static func faction_level_for_db(db) -> int:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return faction_level(empty_party_level())
	var party: Array = db.call("get_party") as Array if db.has_method("get_party") else []
	return faction_level(party_top_level(party))


static func resolve_ctx_trainer_level(ctx: Dictionary, caller_name: String) -> int:
	if ctx.has("trainer_level"):
		return clampi(int(ctx["trainer_level"]), trainer_level_floor(), 100)
	printerr("[LEVEL MISSING] %s" % caller_name)
	return trainer_level(empty_party_level(), 0)


static func resolve_ctx_wild_band(
	ctx: Dictionary,
	is_haunted_pool: bool,
	time_band: String,
	haunt_stage: int,
	caller_name: String
) -> Vector2i:
	if not str(ctx.get("faction", "")).strip_edges().is_empty():
		var top: int = empty_party_level()
		if ctx.has("party_top_level"):
			top = int(ctx["party_top_level"])
		else:
			var lead_v: Variant = ctx.get("lead_pokemon", null)
			if lead_v is Dictionary or lead_v is Object:
				top = party_top_level([lead_v])
		return faction_wild_band(top)
	var trainer_lv: int = resolve_ctx_trainer_level(ctx, caller_name)
	var park_flag: bool = (bool(ctx.get("is_park", false)) or is_park_place(str(ctx.get("place_id", "")))) and not bool(ctx.get("trainer_level_includes_park", false))
	return wild_band(trainer_lv, is_haunted_pool, time_band, haunt_stage, park_flag)
