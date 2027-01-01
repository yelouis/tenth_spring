class_name DoorwaySearchService
extends RefCounted

## game/explore/doorway_search_service.gd — DC Doorway Searching & 5 Landmark Doors (Item 162 / P7-2)
## Contract: docs/agent_execution_guide.md §3.7; Phase 7 plan §4.1; Decisions 117 & 123.

const AssetDBRef := preload("res://rom/asset_db.gd")
const FieldBagRef := preload("res://inventory/field_bag_service.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const TileSynth2Ref := preload("res://world/tile_synth/tile_synth2.gd")
const MapConstantsRef := preload("res://world/map_constants.gd")
const WardensRef := preload("res://story/wardens.gd")

const ITEM_TABLES_PATH: String = "res://config/item_tables.json"
const PICKED_CLEAN_LINE: String = "Picked clean. Nothing left here."
const FALLBACK_LOCKED_LINE: String = "The door is locked."
const LANDMARK_DOORS_FILENAME: String = "landmark_doors.json"
const BICYCLE_ITEM_ID: int = 427

const STATE_UNTOUCHED: int = 0
const STATE_PARTIAL: int = 1
const STATE_STRIPPED: int = 2
const STATE_REGROWN: int = 3 # Reserved for Phase 8 haunting proximity; never set in Phase 7.

# Compatibility property for existing DC tests; value is read from key_bicycle.json (Item 179).
static var DUPONT_BICYCLE_HARDWARE_SITE_KEY: String:
	get:
		var keys := get_bicycle_search_site_keys()
		return keys[0] if not keys.is_empty() else ""

static var _tables_cache: Dictionary = {}
static var _landmark_doors_by_place: Dictionary = {}
static var _landmark_doors_lore_dir: String = ""

static func clear_cache() -> void:
	_tables_cache.clear()
	_landmark_doors_by_place.clear()
	_landmark_doors_lore_dir = ""

static func get_bicycle_search_site_keys() -> Array[String]:
	var by_place: Dictionary = {}
	for qd in QuestEngineRef.list_quest_defs():
		var rewards_v: Variant = qd.get("rewards", {})
		var grants_bike := false
		if rewards_v is Dictionary:
			for it_v in ((rewards_v as Dictionary).get("items", []) if (rewards_v as Dictionary).get("items") is Array else []):
				if it_v is Dictionary and int((it_v as Dictionary).get("item_id", 0)) == BICYCLE_ITEM_ID:
					grants_bike = true; break
		if not grants_bike: continue
		var qpid := str(qd.get("place_id", "")).strip_edges()
		for st_v in (qd.get("steps", []) if qd.get("steps") is Array else []):
			if st_v is Dictionary and str((st_v as Dictionary).get("trigger", "")) == "search_site":
				var sk := str((st_v as Dictionary).get("site_key", "")).strip_edges()
				if not sk.is_empty():
					if not by_place.has(qpid): by_place[qpid] = []
					if not (by_place[qpid] as Array).has(sk): (by_place[qpid] as Array).append(sk)
	var out: Array[String] = []
	var seen_places := {}
	for cid in NeighbourhoodsRef.city_ids():
		seen_places[cid] = true
		if by_place.has(cid):
			for sk_v in (by_place[cid] as Array): out.append(str(sk_v))
	var rem := by_place.keys(); rem.sort()
	for rpid in rem:
		if seen_places.has(rpid): continue
		for sk_v in (by_place[rpid] as Array): out.append(str(sk_v))
	return out

static func is_bicycle_search_site(site_key: String) -> bool:
	var sk := site_key.strip_edges()
	return not sk.is_empty() and get_bicycle_search_site_keys().has(sk)

static func load_landmark_door_lines(place_id: String = "") -> Dictionary:
	var ldir := QuestEngineRef.lore_dir()
	if _landmark_doors_lore_dir != ldir:
		_landmark_doors_by_place.clear()
		_landmark_doors_lore_dir = ldir
	var key := place_id.strip_edges()
	if not _landmark_doors_by_place.has(key):
		_landmark_doors_by_place[key] = QuestEngineRef.load_lore_dict(key, LANDMARK_DOORS_FILENAME)
	return _landmark_doors_by_place[key] as Dictionary

static func load_item_tables(path: String = ITEM_TABLES_PATH) -> Dictionary:
	if path == ITEM_TABLES_PATH and not _tables_cache.is_empty(): return _tables_cache
	if not FileAccess.file_exists(path): return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary): return {}
	if path == ITEM_TABLES_PATH: _tables_cache = parsed
	return parsed

static func fnv1a32_str(text: String) -> int:
	var h: int = 2166136261
	for b in text.to_utf8_buffer():
		h = ((h ^ int(b)) * 16777619) & 0xFFFFFFFF
	return h

static func _stamp_id_name(stamp_id: int) -> String:
	return str(TileSynth2Ref.get_stamp_def(stamp_id).get("id", ""))

static func _stamp_family(stamp_id: int) -> String:
	var sdef: Dictionary = TileSynth2Ref.get_stamp_def(stamp_id)
	if str(sdef.get("kind", "")) == "landmark": return "landmark"
	var sname: String = _stamp_id_name(int(sdef.get("as", stamp_id)))
	if sname.begins_with("ruined_block"): return "ruined_block"
	if sname.begins_with("standing_block") or sname.begins_with("city_block"): return "standing_block"
	if sname.begins_with("standing_house"): return "standing_house"
	return "ruined_house"

static func _find_door_entry(comp: Dictionary, fx: int, fy: int) -> Dictionary:
	for dv in comp.get("doors", []):
		if dv is Dictionary and int((dv as Dictionary).get("x", -1)) == fx and int((dv as Dictionary).get("y", -1)) == fy:
			return dv as Dictionary
	return {}

static func canonical_door_pos(comp: Dictionary, fx: int, fy: int, stamp_id: int, interior_id: String = "") -> Vector2i:
	var by_pos: Dictionary = {}
	for dv in comp.get("doors", []):
		if dv is Dictionary:
			var d: Dictionary = dv
			by_pos[Vector2i(int(d.get("x", -1)), int(d.get("y", -1)))] = d
	var min_x: int = fx
	while true:
		var left_p := Vector2i(min_x - 1, fy)
		if not by_pos.has(left_p): break
		var ld: Dictionary = by_pos[left_p]
		if int(ld.get("stamp_id", -1)) != stamp_id or str(ld.get("interior", "")) != interior_id: break
		min_x -= 1
	return Vector2i(min_x, fy)

static func canonical_site_key(area_id: String, comp: Dictionary, fx: int, fy: int, stamp_id: int, interior_id: String = "") -> String:
	var pos := canonical_door_pos(comp, fx, fy, stamp_id, interior_id)
	return "%s:%d,%d" % [area_id, pos.x, pos.y]

static func resolve_site_category(area_id: String, site_key: String, stamp_id: int) -> String:
	if is_bicycle_search_site(site_key): return "hardware"
	var sfam: String = _stamp_family(stamp_id)
	if sfam == "landmark": return "landmark"
	var area_d: Dictionary = NeighbourhoodsRef.area(area_id)
	var area_kind: String = str(area_d.get("kind", "hood"))
	var zone: String = str(area_d.get("zone", "residential"))
	var haunt_site: String = str(area_d.get("haunt_site", ""))
	var pool: Array = []
	if area_kind == "route":
		pool = [["roadside", 40], ["park", 40], ["hardware", 20]] if zone in ["parkland", "waterfront", "wilds"] else [["roadside", 50], ["hardware", 25], ["grocery", 15], ["ruin", 10]]
	elif not haunt_site.is_empty():
		if sfam == "ruined_block" or sfam == "ruined_house": pool = [["haunted", 60], ["ruin", 25], ["medical", 15]]
		elif sfam == "standing_block": pool = [["haunted", 30], ["bigbox", 20], ["hardware", 20], ["medical", 15], ["grocery", 15]]
		elif zone == "wilds": pool = [["park", 35], ["haunted", 25], ["ruin", 20], ["grocery", 10], ["medical", 10]]
		else: pool = [["grocery", 25], ["ruin", 25], ["haunted", 20], ["medical", 15], ["hardware", 15]]
	elif sfam == "standing_block":
		if zone in ["institutional", "downtown"]: pool = [["civic", 40], ["medical", 20], ["hardware", 15], ["bigbox", 15], ["grocery", 10]]
		elif zone == "industrial": pool = [["hardware", 30], ["bigbox", 25], ["roadside", 20], ["civic", 15], ["medical", 10]]
		elif zone in ["parkland", "waterfront"]: pool = [["civic", 30], ["bigbox", 20], ["park", 20], ["medical", 15], ["grocery", 15]]
		else: pool = [["medical", 25], ["grocery", 25], ["hardware", 20], ["bigbox", 15], ["civic", 15]]
	elif sfam == "ruined_block": pool = [["ruin", 50], ["haunted", 25], ["hardware", 15], ["medical", 10]]
	elif sfam == "ruined_house": pool = [["ruin", 55], ["grocery", 25], ["medical", 20]]
	else:
		if zone in ["parkland", "waterfront"]: pool = [["park", 35], ["grocery", 25], ["ruin", 20], ["medical", 20]]
		elif zone == "institutional": pool = [["civic", 30], ["medical", 25], ["grocery", 25], ["ruin", 20]]
		elif zone == "industrial": pool = [["hardware", 30], ["ruin", 30], ["grocery", 20], ["roadside", 20]]
		else: pool = [["grocery", 35], ["ruin", 35], ["medical", 30]]
	var total_w: int = 0
	for p in pool: total_w += int(p[1])
	var roll: int = fnv1a32_str(site_key) % maxi(1, total_w)
	var acc: int = 0
	for p in pool:
		acc += int(p[1])
		if roll < acc: return str(p[0])
	return str(pool[pool.size() - 1][0])

static func count_finished_neighbourhoods(db: Object, place_id: String = "") -> int:
	if db == null or not bool(db.call("is_open")): return 0
	var pid := place_id.strip_edges()
	if pid.is_empty():
		printerr("[PLACE MISSING] DoorwaySearchService.count_finished_neighbourhoods")
		return 0
	var hoods_v: Variant = NeighbourhoodsRef.city(pid).get("neighbourhoods", [])
	if not (hoods_v is Array): return 0
	var hood_ids: Dictionary = {}
	for h_v in (hoods_v as Array):
		if h_v is Dictionary: hood_ids[str((h_v as Dictionary).get("id", ""))] = true
	var finished := 0
	for row_v in (db.call("get_neighbourhood_states", pid) as Array):
		if row_v is Dictionary and hood_ids.has(str((row_v as Dictionary).get("area_id", ""))) and int((row_v as Dictionary).get("state", 0)) >= 3:
			finished += 1
	return finished

static func resolve_loot_tier(db: Object, area_id: String, category: String, place_id: String = "") -> int:
	if category.strip_edges().to_lower() == "haunted" or NeighbourhoodsRef.is_finale_area(area_id): return 3
	var pid: String = place_id.strip_edges() if not place_id.strip_edges().is_empty() else NeighbourhoodsRef.place_id_from_area(area_id)
	if pid.is_empty():
		printerr("[PLACE MISSING] DoorwaySearchService.resolve_loot_tier")
		return 1
	var finished: int = count_finished_neighbourhoods(db, pid)
	return 3 if finished >= 5 else (2 if finished >= 2 else 1)

static func roll_finds(category: String, tier: int, draw_count: int, world_seed: int, site_key: String, search_count: int, tables_path: String = ITEM_TABLES_PATH) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if draw_count <= 0: return out
	var cats: Variant = load_item_tables(tables_path).get("categories", {})
	if not (cats is Dictionary): return out
	var tiers: Variant = ((cats as Dictionary).get(category, {}) as Dictionary).get("tiers", {})
	if not (tiers is Dictionary): return out
	var entries: Variant = (tiers as Dictionary).get(str(clampi(tier, 1, 3)), [])
	if not (entries is Array) or (entries as Array).is_empty(): return out
	var total_w: int = 0
	for e_v in (entries as Array):
		if e_v is Dictionary: total_w += maxi(0, int((e_v as Dictionary).get("weight", 0)))
	if total_w <= 0: return out
	var base_seed: int = fnv1a32_str("%d|%s|%d" % [world_seed, site_key, search_count])
	for d_idx in range(draw_count):
		var pick_roll: int = fnv1a32_str("pick|%d|%d" % [d_idx, base_seed]) % total_w
		var acc: int = 0
		var chosen: Dictionary = (entries as Array)[(entries as Array).size() - 1]
		for e_v in (entries as Array):
			if e_v is Dictionary:
				acc += maxi(0, int((e_v as Dictionary).get("weight", 0)))
				if pick_roll < acc: chosen = e_v as Dictionary; break
		var mn: int = maxi(1, int(chosen.get("min_qty", 1)))
		var mx: int = maxi(mn, int(chosen.get("max_qty", mn)))
		out.append({"item_id": int(chosen.get("item_id", 0)), "qty": mn + (fnv1a32_str("qty|%d|%d" % [d_idx, base_seed]) % (mx - mn + 1))})
	return out

static func format_find_line(item_id: int, qty: int) -> String:
	return ("You found {item:%d} x %d!" % [item_id, qty]) if qty > 1 else ("You found {item:%d}!" % item_id)

static func landmark_door_line(stamp_id: int, place_id: String = "", pending_id: String = "") -> String:
	var sname := _stamp_id_name(stamp_id)
	if sname.is_empty():
		sname = pending_id.strip_edges()
	if sname.is_empty(): return ""
	return str(load_landmark_door_lines(place_id).get(sname, ""))

static func enumerate_locked_sites(compiled_by_area: Dictionary) -> Dictionary:
	var ord_seen: Dictionary = {}; var ord_list: Array[Dictionary] = []
	var lm_seen: Dictionary = {}; var lm_list: Array[Dictionary] = []
	var ord_door_tiles: int = 0
	var area_ids: Array = compiled_by_area.keys(); area_ids.sort()
	for aid_v in area_ids:
		var aid: String = str(aid_v); var comp: Dictionary = compiled_by_area[aid_v]
		var pid: String = NeighbourhoodsRef.place_id_from_area(aid)
		for dv in comp.get("doors", []):
			if not (dv is Dictionary): continue
			var d: Dictionary = dv
			if not str(d.get("interior", "")).is_empty(): continue
			var sid: int = int(d.get("stamp_id", 0))
			var pend_id: String = str(d.get("pending_id", "")).strip_edges()
			var cpos := canonical_door_pos(comp, int(d.get("x", -1)), int(d.get("y", -1)), sid, "")
			var sk: String = "%s:%d,%d" % [aid, cpos.x, cpos.y]
			if bool(d.get("is_ordinary", false)):
				ord_door_tiles += 1
				if not ord_seen.has(sk):
					ord_seen[sk] = true
					ord_list.append({"site_key": sk, "area_id": aid, "x": cpos.x, "y": cpos.y, "stamp_id": sid, "category": resolve_site_category(aid, sk, sid)})
			else:
				var sname := _stamp_id_name(sid)
				if sname.is_empty():
					sname = pend_id
				if not landmark_door_line(sid, pid, pend_id).is_empty() and not lm_seen.has(sk):
					lm_seen[sk] = true
					lm_list.append({"site_key": sk, "area_id": aid, "x": cpos.x, "y": cpos.y, "stamp_id": sid, "stamp_name": sname, "category": "landmark"})
	return {"ordinary": ord_list, "landmarks": lm_list, "ordinary_door_tiles": ord_door_tiles}

static func enumerate_dc_locked_sites(compiled_by_area: Dictionary) -> Dictionary:
	return enumerate_locked_sites(compiled_by_area)

static func _commit_search_finds(db: Object, sk: String, area_id: String, cat: String, next_state: int, next_count: int, game_day: int, finds: Array[Dictionary], cache_dir: String) -> bool:
	if db == null or not bool(db.call("is_open")): return true
	var tx := FieldBagRef._begin_tx(db)
	if not bool(tx["ok"]): return false
	var ok := true
	for f in finds:
		if not bool(FieldBagRef.grant_item(db, int(f["item_id"]), int(f["qty"]), cache_dir).get("ok", false)):
			ok = false; break
	if ok:
		ok = bool(db.call("upsert_site_search_state", sk, area_id, cat, next_state, next_count, maxi(0, game_day)))
	return FieldBagRef._end_tx(db, bool(tx["owned"]), ok)

static func interact_locked_door(db: Object, area_id: String, comp: Dictionary, door_local: Vector2i, game_day: int = 1, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, world_seed: int = MapConstantsRef.MAP_SEED) -> Dictionary:
	var d_entry := _find_door_entry(comp, door_local.x, door_local.y)
	if d_entry.is_empty() or not str(d_entry.get("interior", "")).is_empty():
		return {"ok": false, "lines": [FALLBACK_LOCKED_LINE], "finds": [], "picked_clean": false}
	var sid: int = int(d_entry.get("stamp_id", 0))
	var pend_id: String = str(d_entry.get("pending_id", "")).strip_edges()
	var is_ord: bool = bool(d_entry.get("is_ordinary", false))
	var area_pid: String = NeighbourhoodsRef.place_id_from_area(area_id)
	var lm_line: String = "" if is_ord else landmark_door_line(sid, area_pid, pend_id)
	if not is_ord and lm_line.is_empty():
		return {"ok": true, "kind": "locked_other", "lines": [FALLBACK_LOCKED_LINE], "finds": [], "picked_clean": false}

	var sk: String = canonical_site_key(area_id, comp, door_local.x, door_local.y, sid, "")
	var cat: String = resolve_site_category(area_id, sk, sid) if is_ord else "landmark"
	var tier: int = resolve_loot_tier(db, area_id, cat)
	var cur_row: Dictionary = db.call("get_site_search_state", sk) if (db != null and bool(db.call("is_open"))) else {}
	var cur_state: int = int(cur_row.get("state", STATE_UNTOUCHED))
	var cur_count: int = int(cur_row.get("search_count", 0))
	var kind: String = "ordinary" if is_ord else "landmark"

	if cur_state >= STATE_STRIPPED:
		return {"ok": true, "kind": kind, "site_key": sk, "category": cat, "tier": tier, "state": STATE_STRIPPED, "search_count": cur_count, "finds": [], "picked_clean": true, "lines": [PICKED_CLEAN_LINE if is_ord else lm_line]}
	var draw_count: int = (2 if cur_state == STATE_UNTOUCHED else 1) if is_ord else 1
	if WardensRef.has_perk(db, "salvage"): draw_count += 1   # the Middle Atlantic's Anchor (Item 281)
	var next_state: int = (STATE_PARTIAL if cur_state == STATE_UNTOUCHED else STATE_STRIPPED) if is_ord else STATE_STRIPPED
	var finds := roll_finds(cat, tier, draw_count, world_seed, sk, cur_count)
	if not _commit_search_finds(db, sk, area_id, cat, next_state, cur_count + 1, game_day, finds, cache_dir):
		return {"ok": false, "lines": [FALLBACK_LOCKED_LINE if is_ord else lm_line], "finds": [], "picked_clean": false}
	var lines: Array[String] = []
	if not is_ord: lines.append(lm_line)
	var found := {}
	for f in finds: found[int(f["item_id"])] = int(found.get(int(f["item_id"]), 0)) + int(f["qty"])
	for id in found: lines.append(format_find_line(int(id), int(found[id])))
	return {"ok": true, "kind": kind, "site_key": sk, "category": cat, "tier": tier, "state": next_state, "search_count": cur_count + 1, "finds": finds, "picked_clean": false, "lines": lines}
