class_name InteriorClearService
extends RefCounted

## game/explore/interior_clear_service.gd — DC Interior Clearing & Leave-Prompt Data Service (Item 164 / M225)
## Contract: docs/agent_execution_guide.md §3.9, docs/implementation_plan_exploration_and_quests.md §4.2,
##           docs/design_expeditions_and_survival.md §1, docs/design_travel_and_time.md §2 & §4.
## Uses Migration 10 cleared_interior + existing opened_gate / inventory_item / party / world_clock.
## Leave prompt computes data only (no prompt UI — P7-7). Zero franchise names.

const InteriorMap := preload("res://world/interior/interior_map.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const WorldClock := preload("res://world/world_clock.gd")
const PcBoxService := preload("res://home/pc_box_service.gd")
const StatsRef := preload("res://creatures/stats.gd")
const AssetDB := preload("res://rom/asset_db.gd")

const INTERIORS_META_FILENAME := "interiors_meta.json"
const BICYCLE_ITEM_ID: int = 427
const KEY_ITEMS_POCKET: int = 8

static var _meta_by_id: Dictionary = {}
static var _meta_ids_by_place: Dictionary = {}
static var _loaded_quests_dir: String = ""
static var _resolved_gates_cache: Dictionary = {}
static var _capstone_listeners: Array[Callable] = []


static func load_meta(force_reload: bool = false) -> Dictionary:
	var qdir := QuestEngineRef.quests_dir()
	if not force_reload and _loaded_quests_dir == qdir and not _meta_by_id.is_empty():
		return _meta_by_id
	_meta_by_id.clear()
	_meta_ids_by_place.clear()
	_resolved_gates_cache.clear()
	_loaded_quests_dir = qdir
	for full_p in QuestEngineRef._scan_dir_and_subdirs_json(qdir):
		if full_p.get_file() != INTERIORS_META_FILENAME:
			continue
		var txt := FileAccess.get_file_as_string(full_p)
		if txt.is_empty():
			continue
		var parsed: Variant = JSON.parse_string(txt)
		if not (parsed is Dictionary):
			continue
		var root_pid := str((parsed as Dictionary).get("place_id", "")).strip_edges()
		var list_v: Variant = (parsed as Dictionary).get("interiors", [])
		if list_v is Array:
			for entry_v in (list_v as Array):
				if entry_v is Dictionary:
					var d := (entry_v as Dictionary).duplicate(true)
					var iid := str(d.get("interior_id", "")).strip_edges()
					if iid.is_empty():
						continue
					var ep := str(d.get("place_id", root_pid)).strip_edges()
					if ep.is_empty():
						ep = Neighbourhoods.place_id_from_interior(iid)
					if not ep.is_empty():
						d["place_id"] = ep
					_meta_by_id[iid] = d
					if not ep.is_empty():
						if not _meta_ids_by_place.has(ep):
							_meta_ids_by_place[ep] = []
						var arr: Array = _meta_ids_by_place[ep] as Array
						if not arr.has(iid):
							arr.append(iid)
	return _meta_by_id


static func list_meta_interior_ids() -> Array[String]:
	load_meta()
	var out: Array[String] = []
	for k in _meta_by_id.keys():
		out.append(str(k))
	out.sort()
	return out


static func list_meta_interior_ids_for_place(place_id: String) -> Array[String]:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		printerr("[PLACE MISSING] InteriorClearService.list_meta_interior_ids_for_place")
		return []
	load_meta()
	var out: Array[String] = []
	if _meta_ids_by_place.has(pid):
		for iid_v in (_meta_ids_by_place[pid] as Array):
			out.append(str(iid_v))
	return out


static func get_interior_meta(interior_id: String) -> Dictionary:
	load_meta()
	var iid := interior_id.strip_edges()
	if not _meta_by_id.has(iid):
		return {}
	return (_meta_by_id[iid] as Dictionary).duplicate(true)


static func is_clearable_interior(interior_id: String) -> bool:
	load_meta()
	return _meta_by_id.has(interior_id.strip_edges())


static func register_capstone_listener(cb: Callable) -> void:
	if cb.is_valid() and not _capstone_listeners.has(cb):
		_capstone_listeners.append(cb)


static func unregister_capstone_listener(cb: Callable) -> void:
	_capstone_listeners.erase(cb)


static func clear_capstone_listeners() -> void:
	_capstone_listeners.clear()


## Resolves all gate_ids required to clear interior_id from meta's required_gates + required_switches.
static func required_gate_ids(interior_id: String, compiled: Dictionary = {}) -> Array[String]:
	var iid := interior_id.strip_edges()
	var meta := get_interior_meta(iid)
	var out: Array[String] = []
	if meta.is_empty():
		return out
	if compiled.is_empty() and _resolved_gates_cache.has(iid):
		for g_cached in (_resolved_gates_cache[iid] as Array):
			out.append(str(g_cached))
		return out

	var seen: Dictionary = {}
	for gid_v in (meta.get("required_gates", []) as Array):
		var gid := str(gid_v).strip_edges()
		if not gid.is_empty() and not seen.has(gid):
			seen[gid] = true
			out.append(gid)

	var req_sw: Array = meta.get("required_switches", []) as Array
	if not req_sw.is_empty():
		var comp := compiled
		if comp.is_empty():
			var ipath := InteriorMap.resolve_interior_path(iid)
			if not ipath.is_empty():
				comp = InteriorMap.compile(InteriorMap.load_json(ipath))
		for fl_v in (comp.get("floors", []) as Array):
			if not (fl_v is Dictionary):
				continue
			for sw_v in ((fl_v as Dictionary).get("switches", []) as Array):
				if not (sw_v is Dictionary):
					continue
				var sw_id := str((sw_v as Dictionary).get("id", "")).strip_edges()
				if req_sw.has(sw_id):
					for og_v in ((sw_v as Dictionary).get("opens", []) as Array):
						var og := str(og_v).strip_edges()
						if not og.is_empty() and not seen.has(og):
							seen[og] = true
							out.append(og)

	out.sort()
	if compiled.is_empty():
		_resolved_gates_cache[iid] = out.duplicate()
	return out


static func are_required_gates_open(db, interior_id: String, open_gates: Dictionary = {}, compiled: Dictionary = {}) -> bool:
	var iid := interior_id.strip_edges()
	var req := required_gate_ids(iid, compiled)
	if req.is_empty():
		return is_clearable_interior(iid)
	var db_open: bool = (db != null and db.has_method("is_open") and bool(db.call("is_open")) and db.has_method("is_gate_opened"))
	for gid in req:
		var opened: bool = open_gates.has(gid)
		if not opened and db_open:
			opened = bool(db.call("is_gate_opened", iid, gid))
		if not opened:
			return false
	return true


static func is_interior_cleared(db, interior_id: String) -> bool:
	var iid := interior_id.strip_edges()
	if db == null or iid.is_empty() or not db.has_method("is_open") or not bool(db.call("is_open")):
		return false
	if not db.has_method("is_interior_cleared"):
		return false
	return bool(db.call("is_interior_cleared", iid))


## Handles inspecting an indoor capstone stamp. Writes cleared_interior once required gate(s) are open
## and notifies any registered quest-engine listeners (Item 165).
static func on_capstone_inspected(
	db,
	interior_id: String,
	floor_id: String,
	stamp_id: int,
	game_day: int = 1,
	open_gates: Dictionary = {},
	compiled: Dictionary = {}
) -> Dictionary:
	var iid := interior_id.strip_edges()
	var fid := floor_id.strip_edges()
	var meta := get_interior_meta(iid)
	if meta.is_empty():
		return {
			"recognized": false,
			"gates_open": false,
			"cleared": false,
			"newly_cleared": false,
			"interior_id": iid,
			"place_id": "",
			"capstone_stamp_id": stamp_id,
			"confirm_line": "",
		}
	var exp_floor := str(meta.get("capstone_floor", "")).strip_edges()
	var exp_stamp := int(meta.get("capstone_stamp_id", -1))
	var resolved_pid := str(meta.get("place_id", "")).strip_edges()
	if resolved_pid.is_empty():
		resolved_pid = Neighbourhoods.place_id_from_interior(iid)
	if fid != exp_floor or stamp_id != exp_stamp:
		return {
			"recognized": false,
			"gates_open": false,
			"cleared": is_interior_cleared(db, iid),
			"newly_cleared": false,
			"interior_id": iid,
			"place_id": resolved_pid,
			"capstone_stamp_id": stamp_id,
			"confirm_line": "",
		}

	var place_id := resolved_pid
	if place_id.is_empty():
		printerr("[PLACE MISSING] InteriorClearService.on_capstone_inspected")
	var gates_ok := are_required_gates_open(db, iid, open_gates, compiled)
	if not gates_ok:
		return {
			"recognized": true,
			"gates_open": false,
			"cleared": is_interior_cleared(db, iid),
			"newly_cleared": false,
			"interior_id": iid,
			"place_id": place_id,
			"capstone_stamp_id": stamp_id,
			"confirm_line": "",
		}

	var was_cleared := is_interior_cleared(db, iid)
	var newly_cleared := false
	if not was_cleared and db != null and db.has_method("is_open") and bool(db.call("is_open")) and db.has_method("mark_interior_cleared"):
		newly_cleared = bool(db.call("mark_interior_cleared", iid, place_id, maxi(1, game_day), stamp_id))

	var confirm_line := str(meta.get("clear_line", "")).strip_edges() if newly_cleared else ""
	var res := {
		"recognized": true,
		"gates_open": true,
		"cleared": was_cleared or newly_cleared,
		"newly_cleared": newly_cleared,
		"interior_id": iid,
		"place_id": place_id,
		"capstone_stamp_id": stamp_id,
		"confirm_line": confirm_line,
	}

	var listeners := _capstone_listeners.duplicate()
	for cb in listeners:
		if cb.is_valid():
			cb.call(res)

	return res


static func has_bicycle(db) -> bool:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return false
	if not db.has_method("get_inventory_qty"):
		return false
	return int(db.call("get_inventory_qty", BICYCLE_ITEM_ID, KEY_ITEMS_POCKET)) > 0


static func _pokemon_max_hp(mon: Variant, cache_dir: String, species_lookup: Callable) -> int:
	if mon is Dictionary:
		var d := mon as Dictionary
		var cur_d := maxi(0, int(d.get("current_hp", 0)))
		return maxi(1, int(d.get("max_hp", maxi(1, cur_d))))
	if not (mon is Object):
		return 1
	var obj := mon as Object
	var dex := int(obj.get("dex"))
	var level := maxi(1, int(obj.get("level")))
	var sp_data: Dictionary = {}
	if species_lookup.is_valid():
		var looked: Variant = species_lookup.call(dex)
		if looked is Dictionary:
			sp_data = looked as Dictionary
	if sp_data.is_empty():
		var form_str := str(obj.call("effective_form")) if obj.has_method("effective_form") else ""
		sp_data = AssetDB.species(dex, form_str, cache_dir)
	var bs: Dictionary = sp_data.get("base_stats", {"hp": 50, "atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 50})
	var ivs_v: Variant = obj.get("ivs")
	var evs_v: Variant = obj.get("evs")
	var iv_hp := int((ivs_v as Array)[0]) if (ivs_v is Array and not (ivs_v as Array).is_empty()) else 0
	var ev_hp := int((evs_v as Array)[0]) if (evs_v is Array and not (evs_v as Array).is_empty()) else 0
	return maxi(1, StatsRef.calc_hp(int(bs.get("hp", 50)), iv_hp, ev_hp, level, dex))


## Computes all data needed by the P7-7 Interior Leave Prompt (data only, no prompt UI):
##   - minutes_to_camp & minutes_to_home (accounting for bicycle item 427; Distort from camp to Home = 0 min)
##   - daylight_minutes_left, daylight_tag, daylight_color, time_band
##   - party_avg_hp_pct (mean of per-member HP %), party_total_hp_pct, party_able_count, party_size
static func compute_leave_prompt_data(
	db,
	interior_id: String,
	clock_or_epoch_min: Variant = null,
	area_id_override: String = "",
	place_id_override: String = "",
	cache_dir: String = AssetDB.DEFAULT_CACHE_DIR,
	species_lookup: Callable = Callable(),
	party_override: Variant = null
) -> Dictionary:
	var iid := interior_id.strip_edges()
	var meta := get_interior_meta(iid)
	var place_id := place_id_override.strip_edges()
	if place_id.is_empty():
		place_id = str(meta.get("place_id", "")).strip_edges()
	var area_id := area_id_override.strip_edges()
	if area_id.is_empty():
		area_id = str(meta.get("area_id", "")).strip_edges()
	if area_id.is_empty() and not iid.is_empty():
		var ipath := InteriorMap.resolve_interior_path(iid)
		if not ipath.is_empty():
			var idoc := InteriorMap.load_json(ipath)
			area_id = str(idoc.get("area_id", "")).strip_edges()
	if place_id.is_empty() and not area_id.is_empty():
		place_id = Neighbourhoods.place_id_from_area(area_id)
	if place_id.is_empty() and not iid.is_empty():
		place_id = Neighbourhoods.place_id_from_interior(iid)
	if place_id.is_empty():
		printerr("[PLACE MISSING] InteriorClearService.compute_leave_prompt_data")

	var has_bike := has_bicycle(db)
	var minutes_to_camp := NeighbourhoodProgress.waypost_minutes_from_area(place_id, area_id, has_bike)
	var minutes_to_home := minutes_to_camp # Distort from camp to Home costs 0 game minutes (design_travel_and_time.md §4)

	var epoch_min := WorldClock.DEFAULT_START_MINUTES
	if clock_or_epoch_min is WorldClock:
		epoch_min = int((clock_or_epoch_min as WorldClock).game_epoch_minutes)
	elif typeof(clock_or_epoch_min) == TYPE_INT or typeof(clock_or_epoch_min) == TYPE_FLOAT:
		epoch_min = maxi(0, int(clock_or_epoch_min))
	elif db != null and db.has_method("is_open") and bool(db.call("is_open")) and db.has_method("get_world_clock"):
		var crow: Dictionary = db.call("get_world_clock") as Dictionary
		if not crow.is_empty():
			epoch_min = maxi(0, int(crow.get("game_epoch_minutes", WorldClock.DEFAULT_START_MINUTES)))

	var daylight_left := WorldClock.daylight_minutes_left_for_minute(epoch_min)
	var dl_tag := WorldClock.daylight_tag_for_cost(minutes_to_camp, daylight_left)
	var dl_color := WorldClock.daylight_color(dl_tag)
	var t_band := WorldClock.time_band_for_minute(epoch_min)

	var party: Array = []
	if party_override is Array:
		party = party_override as Array
	elif db != null and db.has_method("is_open") and bool(db.call("is_open")) and db.has_method("get_party"):
		party = db.call("get_party") as Array

	var party_size := party.size()
	var able_count := PcBoxService.count_able_in_party(party)
	var total_cur_hp := 0
	var total_max_hp := 0
	var pct_sum := 0.0
	for mon in party:
		var mhp := _pokemon_max_hp(mon, cache_dir, species_lookup)
		var chp := 0
		if mon is Dictionary:
			chp = clampi(int((mon as Dictionary).get("current_hp", 0)), 0, mhp)
		elif mon is Object:
			chp = clampi(int((mon as Object).get("current_hp")), 0, mhp)
		total_cur_hp += chp
		total_max_hp += mhp
		pct_sum += (100.0 * float(chp)) / float(mhp)

	var avg_hp_pct := int(round(pct_sum / float(party_size))) if party_size > 0 else 0
	var total_hp_pct := int(round((100.0 * float(total_cur_hp)) / float(total_max_hp))) if total_max_hp > 0 else 0

	return {
		"interior_id": iid,
		"place_id": place_id,
		"area_id": area_id,
		"is_signature_interior": is_clearable_interior(iid),
		"is_cleared": is_interior_cleared(db, iid),
		"has_bicycle": has_bike,
		"minutes_to_camp": minutes_to_camp,
		"minutes_to_home": minutes_to_home,
		"daylight_minutes_left": daylight_left,
		"daylight_tag": dl_tag,
		"daylight_color": dl_color,
		"time_band": t_band,
		"party_size": party_size,
		"party_able_count": able_count,
		"party_avg_hp_pct": avg_hp_pct,
		"party_total_hp_pct": total_hp_pct,
		"party_total_hp": total_cur_hp,
		"party_total_max_hp": total_max_hp,
	}
