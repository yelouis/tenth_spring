class_name JournalService
extends RefCounted

## game/quests/journal_service.gd — Read-Only Data Provider for Walker's Journal (Item 165a / P7-5 & P7-7)

const QuestEngineRef := preload("res://quests/quest_engine.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const FamiliarityServiceRef := preload("res://explore/familiarity_service.gd")
const InteriorClearServiceRef := preload("res://explore/interior_clear_service.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")

static func _db_open(db: Object) -> bool: return db != null and db.has_method("is_open") and bool(db.call("is_open"))

static func _load_lore_array(place_id: String, filename: String, key: String) -> Array[Dictionary]:
	return QuestEngineRef.load_lore_array(place_id, filename, key)

static func _quest_summary_entry(qd: Dictionary, qs: Dictionary, home_pid: String, cache_dir: String) -> Dictionary:
	var qid := str(qd.get("id", ""))
	var status := str(qs.get("status", "locked")); var sidx := int(qs.get("step_index", 0))
	var steps: Array = qd.get("steps", []) if qd.get("steps") is Array else []
	var obj := TextTokensRef.resolve(str((steps[sidx] as Dictionary).get("objective", "")), cache_dir) if (status == "active" and sidx >= 0 and sidx < steps.size() and steps[sidx] is Dictionary) else ""
	return {
		"id": qid, "kind": str(qd.get("kind", "side")), "place_id": str(qd.get("place_id", home_pid)), "area_id": str(qd.get("area_id", "")),
		"title": TextTokensRef.resolve(str(qd.get("title", qid)), cache_dir), "summary": TextTokensRef.resolve(str(qd.get("summary", "")), cache_dir),
		"giver_name": str(qd.get("giver_name", "")), "status": status, "step_index": sidx, "step_count": steps.size(), "objective": obj,
		"accepted_game_day": int(qs.get("accepted_game_day", 0)), "completed_game_day": int(qs.get("completed_game_day", 0)),
	}

static func get_quests_summary(db: Object, place_id: String = "", cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		printerr("[PLACE MISSING] JournalService.get_quests_summary")
		return {"active": [], "available": [], "completed": [], "locked": [], "by_id": {}}
	var active: Array[Dictionary] = []; var available: Array[Dictionary] = []; var completed: Array[Dictionary] = []; var locked: Array[Dictionary] = []; var by_id: Dictionary = {}
	for qd in QuestEngineRef.list_quest_defs(pid):
		var qid := str(qd.get("id", "")); var qs := QuestEngineRef.get_quest_status(db, qid, {"place_id": pid, "cache_dir": cache_dir})
		var entry := _quest_summary_entry(qd, qs, pid, cache_dir)
		by_id[qid] = entry
		match str(entry["status"]):
			"active": active.append(entry)
			"available": available.append(entry)
			"completed": completed.append(entry)
			_: locked.append(entry)
	for qd in QuestEngineRef.list_quest_defs():
		var home_pid := str(qd.get("place_id", "")).strip_edges()
		if home_pid.is_empty() or home_pid == pid: continue
		var qid := str(qd.get("id", ""))
		var qs := QuestEngineRef.get_quest_status(db, qid, {"place_id": home_pid, "cache_dir": cache_dir})
		if str(qs.get("status", "")) != "active": continue
		var sidx := int(qs.get("step_index", 0)); var steps: Array = qd.get("steps", []) if qd.get("steps") is Array else []
		if sidx < 0 or sidx >= steps.size() or not (steps[sidx] is Dictionary): continue
		if QuestEngineRef.step_place_id(steps[sidx] as Dictionary) != pid: continue
		var centry := _quest_summary_entry(qd, qs, home_pid, cache_dir)
		by_id[qid] = centry; active.append(centry)
	return {"active": active, "available": available, "completed": completed, "locked": locked, "by_id": by_id}

static func get_city_progress(db: Object, place_id: String = "") -> Dictionary:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		printerr("[PLACE MISSING] JournalService.get_city_progress")
		return {}
	var hoods_v: Variant = NeighbourhoodsRef.city(pid).get("neighbourhoods", []); var by_id: Dictionary = {}
	if _db_open(db):
		for r_v in (db.call("get_neighbourhood_states", pid) as Array):
			if r_v is Dictionary: by_id[str((r_v as Dictionary).get("area_id", ""))] = r_v
	var hoods: Array[Dictionary] = []; var total_fin := 0; var fin_open := false
	for h_v in (hoods_v as Array if hoods_v is Array else []):
		if not (h_v is Dictionary): continue
		var hd: Dictionary = h_v as Dictionary; var aid := str(hd.get("id", "")); var role := str(hd.get("role", ""))
		var sv := int((by_id.get(aid, {}) as Dictionary).get("state", 0)) if by_id.has(aid) else 0
		if sv >= 3: total_fin += 1
		if role == "finale" and sv >= 1: fin_open = true
		hoods.append({"area_id": aid, "name": str(hd.get("name", aid)), "role": role, "state": sv, "state_label": "finished" if sv >= 3 else ("entered" if sv == 2 else ("open" if sv == 1 else "locked"))})
	var tp: Dictionary = db.call("get_trip_progress") as Dictionary if _db_open(db) else {}
	var rflag := QuestEngineRef.city_ribbon_flag(pid)
	var has_ribbon := bool(db.call("has_key_item_flag", rflag)) if (_db_open(db) and not rflag.is_empty()) else false
	return {
		"place_id": pid, "neighbourhoods": hoods, "finished_count": total_fin,
		"finished_non_finale_count": QuestEngineRef.finished_non_finale_count(db, pid), "total_count": hoods.size(),
		"first_picks_left": NeighbourhoodProgressRef.first_picks_left(db, pid), "picks_left": NeighbourhoodProgressRef.picks_left(db, pid),
		"finale_open": fin_open, "city_complete": NeighbourhoodProgressRef.city_complete(db, pid),
		"camp_stage": QuestEngineRef.get_camp_stage(db, pid), "trip_streak": int(tp.get("main_quests_this_trip", 0)),
		"has_dc_ribbon": has_ribbon, "has_city_ribbon": has_ribbon,
	}

static func _merge_journal_entries(db: Object, kind: String, place_id: String, defs: Array[Dictionary], is_pc: bool) -> Dictionary:
	var rows: Array = db.call("get_journal_logs", kind, place_id) as Array if _db_open(db) else []; var found: Dictionary = {}
	for r_v in rows:
		if r_v is Dictionary: found[str((r_v as Dictionary).get("entry_id", ""))] = r_v
	var def_region := NeighbourhoodsRef.place_region(place_id)
	var entries: Array[Dictionary] = []; var seen: Dictionary = {}
	for d in defs:
		var eid := str(d.get("id", "")); if eid.is_empty(): continue
		seen[eid] = true; var ok := found.has(eid); var fr: Dictionary = found.get(eid, {}) as Dictionary
		var e := {"entry_id": eid, "title": str(d.get("title", eid)), "lines": d.get("lines", []) if ok else [], "collected": ok, "collected_game_day": int(fr.get("collected_game_day", 0))}
		if is_pc: e["area_id"] = str(d.get("area_id", ""))
		else: e["region"] = str(d.get("region", def_region)); e["rule"] = str(d.get("rule", "")); e["text"] = str(d.get("text", "")) if ok else ""
		entries.append(e)
	for eid_k in found.keys():
		if seen.has(eid_k): continue
		var fr: Dictionary = found[eid_k] as Dictionary
		var e := {"entry_id": str(eid_k), "title": str(eid_k), "lines": [], "collected": true, "collected_game_day": int(fr.get("collected_game_day", 0))}
		if is_pc: e["area_id"] = ""
		else: e["region"] = def_region; e["rule"] = ""; e["text"] = ""
		entries.append(e)
	var tot := maxi(defs.size(), found.size())
	var out := {"entries": entries, "found_count": found.size(), "total_count": tot}
	if is_pc:
		var pname := NeighbourhoodsRef.place_name(place_id)
		out["completed_all"] = (tot > 0 and found.size() >= tot)
		out["completion_label"] = "%d/%d %s Postcards" % [found.size(), tot, pname]
	return out

static func get_calder_logs(db: Object, place_id: String = "") -> Dictionary:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		printerr("[PLACE MISSING] JournalService.get_calder_logs")
		return {"entries": [], "found_count": 0, "total_count": 0}
	return _merge_journal_entries(db, "calder_log", pid, _load_lore_array(pid, "calder_logs.json", "logs"), false)

static func get_postcards(db: Object, place_id: String = "") -> Dictionary:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		printerr("[PLACE MISSING] JournalService.get_postcards")
		return {"entries": [], "found_count": 0, "total_count": 0, "completed_all": false, "completion_label": ""}
	return _merge_journal_entries(db, "postcard", pid, QuestEngineRef.load_postcards(pid), true)

static func get_familiarity_and_interiors(db: Object, place_id: String = "") -> Dictionary:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		printerr("[PLACE MISSING] JournalService.get_familiarity_and_interiors")
		return {"place_id": "", "familiarity": {}, "cleared_interiors": [], "cleared_count": 0, "total_interiors": 0}
	var fam: Dictionary = FamiliarityServiceRef.get_intel(db, pid)
	var cleared_ids: Array[String] = []
	if _db_open(db):
		for r_v in (db.call("get_cleared_interiors_for_place", pid) as Array):
			if r_v is Dictionary: cleared_ids.append(str((r_v as Dictionary).get("interior_id", "")))
	var sig_ids := InteriorClearServiceRef.list_meta_interior_ids_for_place(pid)
	return {"place_id": pid, "familiarity": fam, "cleared_interiors": cleared_ids, "cleared_count": cleared_ids.size(), "total_interiors": sig_ids.size()}

static func get_unlocked_move_tutors(db: Object, place_id: String = "") -> Array[Dictionary]:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		printerr("[PLACE MISSING] JournalService.get_unlocked_move_tutors")
		return []
	var out: Array[Dictionary] = []
	for qd in QuestEngineRef.list_quest_defs(pid):
		var rew: Variant = qd.get("rewards", null)
		if not (rew is Dictionary) or not ((rew as Dictionary).get("move_tutor") is Dictionary): continue
		var mt: Dictionary = (rew as Dictionary)["move_tutor"] as Dictionary
		var fk := str(mt.get("flag", "")).strip_edges()
		if fk.is_empty(): continue
		var moves_arr: Array[int] = []
		for mv in (mt.get("moves", []) if mt.get("moves") is Array else []):
			if int(mv) > 0: moves_arr.append(int(mv))
		out.append({
			"flag": fk, "quest_id": str(qd.get("id", "")), "npc_id": str(mt.get("npc_id", "")),
			"interior_id": str(mt.get("interior_id", "")), "moves": moves_arr,
			"unlocked": _db_open(db) and bool(db.call("has_key_item_flag", fk)),
		})
	return out

static func get_full_snapshot(db: Object, place_id: String = "", cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	var pid := place_id.strip_edges()
	if pid.is_empty():
		printerr("[PLACE MISSING] JournalService.get_full_snapshot")
		return {}
	return {"place_id": pid, "quests": get_quests_summary(db, pid, cache_dir), "city_progress": get_city_progress(db, pid), "calder_logs": get_calder_logs(db, pid), "postcards": get_postcards(db, pid), "move_tutors": get_unlocked_move_tutors(db, pid), "familiarity_and_interiors": get_familiarity_and_interiors(db, pid)}
