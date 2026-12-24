class_name AlphaDens
extends RefCounted

## game/world/alpha_dens.gd — Data-Driven Boss Den Schedule, Lookup & Outcomes (Item 235, Decisions 160 & 161)
## Contract: docs/design_encounters_and_haunted_zones.md §4b, docs/design_creatures_and_battles.md §9a,
##           docs/agent_execution_guide.md §3.8

const AlphaPatrolRef := preload("res://world/alpha_patrol.gd")

const CONFIG_PATH := "res://config/alpha_dens.json"
const META_KEY := "alpha_dens"
const DEFAULT_WAKE_ONE_DAY_IN := 4
const DEFAULT_AWAY_DAYS := 3
const ALLOWED_SPECIES: Array[int] = [149, 248, 373, 376, 445, 635, 706, 784, 887]
const REQUIRED_LINE_KEYS: Array[String] = [
	"alpha_warning",
	"alpha_stair_notice",
	"alpha_meet",
	"alpha_no_run",
	"alpha_knocked_out",
	"alpha_caught",
]

static var _cfg_cache: Dictionary = {}
static var _cfg_override: Dictionary = {}
static var _has_cfg_override: bool = false
static var _cfg_path_override: String = ""

static func set_config_override_for_tests(cfg: Dictionary) -> void:
	if cfg.is_empty():
		_has_cfg_override = false
		_cfg_override = {}
	else:
		_has_cfg_override = true
		_cfg_override = cfg.duplicate(true)
	_cfg_cache = {}

static func set_config_path_for_tests(path: String) -> void:
	_cfg_path_override = path.strip_edges()
	_has_cfg_override = false
	_cfg_override = {}
	_cfg_cache = {}

static func clear_cache() -> void:
	_cfg_cache = {}

static func get_config() -> Dictionary:
	if _has_cfg_override:
		return _cfg_override
	if _cfg_cache.is_empty():
		var p := _cfg_path_override if not _cfg_path_override.is_empty() else CONFIG_PATH
		if FileAccess.file_exists(p):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if parsed is Dictionary:
				_cfg_cache = parsed as Dictionary
	return _cfg_cache

static func wake_one_day_in() -> int:
	return maxi(1, int(get_config().get("wake_one_day_in", DEFAULT_WAKE_ONE_DAY_IN)))

static func away_days() -> int:
	return maxi(1, int(get_config().get("away_days", DEFAULT_AWAY_DAYS)))

static func dens() -> Array:
	var dv: Variant = get_config().get("dens", [])
	return dv as Array if dv is Array else []

static func for_id(den_id: String) -> Dictionary:
	var want := den_id.strip_edges()
	if want.is_empty():
		return {}
	for dv in dens():
		if dv is Dictionary and str((dv as Dictionary).get("id", "")).strip_edges() == want:
			return (dv as Dictionary).duplicate(true)
	return {}

static func for_interior(interior_id: String) -> Dictionary:
	var want := interior_id.strip_edges()
	if want.is_empty():
		return {}
	for dv in dens():
		if dv is Dictionary and str((dv as Dictionary).get("interior_id", "")).strip_edges() == want:
			return (dv as Dictionary).duplicate(true)
	return {}

static func _build_for_dex(den: Dictionary, dex: int) -> Dictionary:
	var sp_raw: Variant = den.get("species", [])
	if sp_raw is Array:
		for bv in (sp_raw as Array):
			if bv is Dictionary and int((bv as Dictionary).get("dex", 0)) == dex:
				return (bv as Dictionary).duplicate(true)
	return {}

static func _norm_den_state(raw: Variant) -> Dictionary:
	var d: Dictionary = raw as Dictionary if raw is Dictionary else {}
	var caught: Array[int] = []
	var raw_caught: Variant = d.get("caught", [])
	if raw_caught is Array:
		for cv in (raw_caught as Array):
			var dex := int(cv)
			if dex > 0 and not caught.has(dex):
				caught.append(dex)
	var away_until: Dictionary = {}
	var raw_away: Variant = d.get("away_until", {})
	if raw_away is Dictionary:
		for k in (raw_away as Dictionary).keys():
			away_until[str(k)] = int((raw_away as Dictionary)[k])
	return {
		"day": int(d.get("day", -1)),
		"dex": int(d.get("dex", 0)),
		"caught": caught,
		"away_until": away_until,
	}

static func _load_all_state(db: Object) -> Dictionary:
	var raw := str(db.call("get_db_meta", META_KEY, "")).strip_edges()
	var parsed: Variant = JSON.parse_string(raw) if not raw.is_empty() else null
	return (parsed as Dictionary).duplicate(true) if parsed is Dictionary else {}

static func _save_all_state(db: Object, all_st: Dictionary) -> void:
	db.call("set_db_meta", META_KEY, JSON.stringify(all_st))

static func _active_dict_from_state(den: Dictionary, st: Dictionary, day: int) -> Dictionary:
	var dex := int(st.get("dex", 0))
	var caught: Array = st.get("caught", []) as Array
	var away_until: Dictionary = st.get("away_until", {}) as Dictionary
	if dex <= 0 or caught.has(dex) or day < int(away_until.get(str(dex), 0)):
		return {}
	var build := _build_for_dex(den, dex)
	if build.is_empty():
		return {}
	return {
		"active": true,
		"day": day,
		"dex": dex,
		"caught": caught.duplicate(),
		"away_until": away_until.duplicate(),
		"build": build,
	}

static func today(db: Object, clock, den: Dictionary) -> Dictionary:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return {}
	if den.is_empty():
		return {}
	var den_id := str(den.get("id", "")).strip_edges()
	if den_id.is_empty():
		return {}
	var day := AlphaPatrolRef._resolve_day(db, clock)
	var all_st := _load_all_state(db)
	var st := _norm_den_state(all_st.get(den_id, {}))
	if int(st.get("day", -1)) == day:
		return _active_dict_from_state(den, st, day)

	var caught: Array[int] = st["caught"] as Array[int]
	var away_until: Dictionary = st["away_until"] as Dictionary
	var candidates: Array[Dictionary] = []
	var sp_raw: Variant = den.get("species", [])
	if sp_raw is Array:
		for bv in (sp_raw as Array):
			if not (bv is Dictionary):
				continue
			var b: Dictionary = bv as Dictionary
			var dex := int(b.get("dex", 0))
			if dex <= 0 or caught.has(dex) or day < int(away_until.get(str(dex), 0)):
				continue
			candidates.append(b)

	var next_st := {
		"day": day,
		"dex": 0,
		"caught": caught,
		"away_until": away_until,
	}
	if not candidates.is_empty():
		var n := wake_one_day_in()
		var block: int = (day - 1) / n
		var starter_pid := str(db.call("get_db_meta", "starter_place", "")).strip_edges()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("alpha_den:%s:%d:%s" % [den_id, block, starter_pid])
		var awake_day: int = block * n + rng.randi_range(1, n)
		if day == awake_day:
			var picked_build: Dictionary = candidates[rng.randi_range(0, candidates.size() - 1)]
			next_st["dex"] = int(picked_build.get("dex", 0))

	all_st[den_id] = next_st
	_save_all_state(db, all_st)
	return _active_dict_from_state(den, next_st, day)

static func record_outcome(db: Object, clock, den_id: String, dex: int, outcome_kind: String) -> Dictionary:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return {}
	var clean_id := den_id.strip_edges()
	if clean_id.is_empty():
		return {}
	var day := AlphaPatrolRef._resolve_day(db, clock)
	var all_st := _load_all_state(db)
	var st := _norm_den_state(all_st.get(clean_id, {}))
	var caught: Array[int] = st["caught"] as Array[int]
	var away_until: Dictionary = st["away_until"] as Dictionary
	match outcome_kind.strip_edges().to_lower():
		"caught":
			if dex > 0 and not caught.has(dex):
				caught.append(dex)
			st["dex"] = 0
		"ko":
			if dex > 0:
				away_until[str(dex)] = day + away_days()
			st["dex"] = 0
	st["day"] = day
	st["caught"] = caught
	st["away_until"] = away_until
	all_st[clean_id] = st
	_save_all_state(db, all_st)
	return st
