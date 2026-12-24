class_name AlphaPatrol
extends RefCounted

## game/world/alpha_patrol.gd — Daily Subway Alpha Patrol State, Pick & Build (Item 223, Decision 152)
## Contract: docs/design_encounters_and_haunted_zones.md §4a,
##           docs/implementation_plan_caricature_rollout.md §7.2.7, docs/agent_execution_guide.md §3.10

const QuestEngineRef := preload("res://quests/quest_engine.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const LevelRuleRef := preload("res://encounters/level_rule.gd")
const WorldClockRef := preload("res://world/world_clock.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const CONFIG_PATH := "res://config/alpha_patrol.json"
const META_KEY := "alpha_patrol"
const DEFAULT_MEET_CHANCE := 0.2
const DEFAULT_AWAY_DAYS := 3
const DEFAULT_CATCH_RATE := 3

static var _cfg_cache: Dictionary = {}

static func _get_config() -> Dictionary:
	if _cfg_cache.is_empty() and FileAccess.file_exists(CONFIG_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if parsed is Dictionary:
			_cfg_cache = parsed as Dictionary
	return _cfg_cache

static func meet_chance() -> float:
	return float(_get_config().get("meet_chance", DEFAULT_MEET_CHANCE))

static func away_days() -> int:
	return maxi(1, int(_get_config().get("away_days", DEFAULT_AWAY_DAYS)))

static func catch_rate() -> int:
	return clampi(int(_get_config().get("catch_rate", DEFAULT_CATCH_RATE)), 1, 255)

static func lines() -> Dictionary:
	var lv: Variant = _get_config().get("lines", {})
	return (lv as Dictionary).duplicate() if lv is Dictionary else {}

static func species_builds() -> Array:
	var sp: Variant = _get_config().get("species", [])
	return sp as Array if sp is Array else []

static func build_for_dex(dex: int) -> Dictionary:
	for bv in species_builds():
		if bv is Dictionary and int((bv as Dictionary).get("dex", 0)) == dex:
			return (bv as Dictionary).duplicate(true)
	return {}

static func _canon_line_id(raw_id: String, interior_id: String) -> String:
	var iid := interior_id.strip_edges()
	if not iid.is_empty():
		return iid
	var rid := raw_id.strip_edges()
	return rid if rid.find(":") >= 0 else ""

static func is_line_patrolled(patrol: Dictionary, interior_id: String) -> bool:
	if patrol.is_empty() or not bool(patrol.get("active", false)):
		return false
	var pl := str(patrol.get("line", "")).strip_edges()
	var iid := interior_id.strip_edges()
	if pl.is_empty() or iid.is_empty():
		return false
	return pl == iid or _canon_line_id(pl, "") == iid

static func _extract_subway_entries_from_doc(raw_doc: Variant) -> Array:
	var out: Array = []
	if raw_doc is Array:
		return raw_doc as Array
	if raw_doc is Dictionary:
		var doc: Dictionary = raw_doc as Dictionary
		var lv: Variant = doc.get("lines", null)
		if lv is Array:
			return lv as Array
		if lv is Dictionary:
			for k in (lv as Dictionary).keys():
				if (lv as Dictionary)[k] is Dictionary:
					var ed := ((lv as Dictionary)[k] as Dictionary).duplicate()
					if not ed.has("id"):
						ed["id"] = str(k)
					out.append(ed)
			return out
		for k in doc.keys():
			if str(k) != "lines" and doc[k] is Dictionary:
				var ed2 := (doc[k] as Dictionary).duplicate()
				if not ed2.has("id"):
					ed2["id"] = str(k)
				out.append(ed2)
	return out

static func _load_subway_line_entries() -> Array:
	var ldir := QuestEngineRef.lore_dir()
	var out: Array = []
	for pid in NeighbourhoodsRef.city_ids():
		var slug := NeighbourhoodsRef.place_slug(pid)
		if slug.is_empty():
			continue
		var p := ldir.path_join(slug).path_join("subway_lines.json")
		if not FileAccess.file_exists(p):
			continue
		var raw_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		out.append_array(_extract_subway_entries_from_doc(raw_doc))
	return out

static func _open_dark_lines(db: Object) -> Array[String]:
	var lines: Array[String] = []
	for ev in _load_subway_line_entries():
		if not (ev is Dictionary):
			continue
		var d: Dictionary = ev as Dictionary
		if not bool(d.get("tunnel_dark", false)):
			continue
		var rid := str(d.get("route_id", "")).strip_edges()
		if rid.is_empty():
			continue
		var row: Dictionary = db.call("get_neighbourhood_state", rid) as Dictionary
		if int(row.get("state", 0)) >= 1:
			var lid := _canon_line_id(str(d.get("id", "")), str(d.get("interior", "")))
			if not lid.is_empty() and not lines.has(lid):
				lines.append(lid)
	return lines

static func _resolve_day(db: Object, clock) -> int:
	if clock != null and clock.has_method("day_number"):
		return maxi(1, int(clock.call("day_number")))
	var tmp := WorldClockRef.new()
	if db != null and db.has_method("is_open") and bool(db.call("is_open")):
		tmp.load_from_db(db)
	return maxi(1, tmp.day_number())

static func _load_meta_state(db: Object) -> Dictionary:
	var raw := str(db.call("get_db_meta", META_KEY, "")).strip_edges()
	var parsed: Variant = JSON.parse_string(raw) if not raw.is_empty() else null
	var d: Dictionary = parsed as Dictionary if parsed is Dictionary else {}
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
		"line": str(d.get("line", "")).strip_edges(),
		"dex": int(d.get("dex", 0)),
		"caught": caught,
		"away_until": away_until,
	}

static func _save_meta_state(db: Object, st: Dictionary) -> void:
	var payload := {
		"day": int(st.get("day", -1)),
		"line": str(st.get("line", "")),
		"dex": int(st.get("dex", 0)),
		"caught": st.get("caught", []),
		"away_until": st.get("away_until", {}),
	}
	db.call("set_db_meta", META_KEY, JSON.stringify(payload))

static func _active_dict_from_state(st: Dictionary, day: int) -> Dictionary:
	var lid := str(st.get("line", "")).strip_edges()
	var dex := int(st.get("dex", 0))
	var caught: Array = st.get("caught", []) as Array
	var away_until: Dictionary = st.get("away_until", {}) as Dictionary
	if lid.is_empty() or dex <= 0 or caught.has(dex) or day < int(away_until.get(str(dex), 0)):
		return {}
	var build := build_for_dex(dex)
	if build.is_empty():
		return {}
	return {
		"active": true,
		"day": day,
		"line": lid,
		"dex": dex,
		"caught": caught.duplicate(),
		"away_until": away_until.duplicate(),
		"build": build,
	}

static func today(db: Object, clock = null) -> Dictionary:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return {}
	var day := _resolve_day(db, clock)
	var st := _load_meta_state(db)
	if int(st.get("day", -1)) == day:
		return _active_dict_from_state(st, day)

	var caught: Array[int] = st["caught"] as Array[int]
	var away_until: Dictionary = st["away_until"] as Dictionary
	var candidates: Array[Dictionary] = []
	for bv in species_builds():
		if not (bv is Dictionary):
			continue
		var b: Dictionary = bv as Dictionary
		var dex := int(b.get("dex", 0))
		if dex <= 0 or caught.has(dex) or day < int(away_until.get(str(dex), 0)):
			continue
		candidates.append(b)
	var lines := _open_dark_lines(db)

	var next_st := {
		"day": day,
		"line": "",
		"dex": 0,
		"caught": caught,
		"away_until": away_until,
	}
	if not candidates.is_empty() and not lines.is_empty():
		var starter_pid := str(db.call("get_db_meta", "starter_place", "")).strip_edges()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("alpha_patrol:%d:%s" % [day, starter_pid])
		var picked_line: String = lines[rng.randi_range(0, lines.size() - 1)]
		var picked_build: Dictionary = candidates[rng.randi_range(0, candidates.size() - 1)]
		next_st["line"] = picked_line
		next_st["dex"] = int(picked_build.get("dex", 0))

	_save_meta_state(db, next_st)
	return _active_dict_from_state(next_st, day)

static func record_outcome(db: Object, clock, dex: int, outcome_kind: String) -> Dictionary:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return {}
	today(db, clock)
	var day := _resolve_day(db, clock)
	var st := _load_meta_state(db)
	var caught: Array[int] = st["caught"] as Array[int]
	var away_until: Dictionary = st["away_until"] as Dictionary
	match outcome_kind.strip_edges().to_lower():
		"caught":
			if dex > 0 and not caught.has(dex):
				caught.append(dex)
			st["line"] = ""
			st["dex"] = 0
		"ko":
			if dex > 0:
				away_until[str(dex)] = day + away_days()
			st["line"] = ""
			st["dex"] = 0
	st["day"] = day
	st["caught"] = caught
	st["away_until"] = away_until
	_save_meta_state(db, st)
	return st

static func build_alpha_instance(
	db: Object,
	patrol: Dictionary,
	cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR,
	sp_lookup: Callable = Callable(),
	mv_lookup: Callable = Callable()
) -> RefCounted:
	var dex := int(patrol.get("dex", 0))
	var build: Dictionary = patrol.get("build", {}) as Dictionary
	if build.is_empty() and dex > 0:
		build = build_for_dex(dex)
	if dex <= 0 or build.is_empty():
		return null
	var party: Array = db.call("get_party") as Array if (db != null and db.has_method("is_open") and bool(db.call("is_open"))) else []
	var lv := clampi(LevelRuleRef.party_top_level(party), 1, 100)
	var sp_data: Dictionary = sp_lookup.call(dex) as Dictionary if sp_lookup.is_valid() else AssetDBRef.species(dex, "", cache_dir)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("alpha_inst:%d:%d:%d" % [int(patrol.get("day", 1)), dex, lv])
	var inst := PokemonRef.generate_wild(dex, lv, rng, {
		"uid": "alpha_%d_%d" % [int(patrol.get("day", 1)), dex],
		"species_data": sp_data,
		"ability_slot": 0,
		"move_lookup": mv_lookup,
		"cache_dir": cache_dir,
	})
	inst.ivs = [31, 31, 31, 31, 31, 31]
	var evs_typed: Array[int] = [0, 0, 0, 0, 0, 0]
	var raw_evs: Variant = build.get("evs", [])
	if raw_evs is Array:
		for i in range(mini(6, (raw_evs as Array).size())):
			evs_typed[i] = int((raw_evs as Array)[i])
	inst.evs = evs_typed
	inst.original_nature = int(build.get("nature", 0))
	inst.mint_nature = -1
	inst.ability_slot = 0
	var sp_abs: Variant = sp_data.get("abilities", [])
	if sp_abs is Array and not (sp_abs as Array).is_empty():
		inst.ability_id = int((sp_abs as Array)[0])
	inst.held_item_id = int(build.get("item", 0))
	var mlist: Array[Dictionary] = []
	for mv_v in (build.get("moves", []) as Array):
		var mid := int(mv_v)
		if mid <= 0:
			continue
		var mdata: Dictionary = mv_lookup.call(mid) as Dictionary if mv_lookup.is_valid() else AssetDBRef.move(mid, cache_dir)
		var mpp := maxi(1, int(mdata.get("pp", 15)))
		mlist.append({"move_id": mid, "pp": mpp, "pp_max": mpp})
	if not mlist.is_empty():
		inst.moves = mlist
	inst.recalc_stats(sp_data, cache_dir)
	inst.current_hp = int(inst.stats.get("hp", 1))
	return inst
