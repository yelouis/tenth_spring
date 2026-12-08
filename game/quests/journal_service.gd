class_name JournalService
extends RefCounted

## game/quests/journal_service.gd — Read-Only Data Provider for Walker's Journal (Item 165a / P7-5 & P7-7)

const QuestEngineRef := preload("res://quests/quest_engine.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const FamiliarityServiceRef := preload("res://explore/familiarity_service.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const DC_SIGNATURE_INTERIOR_IDS: Array[String] = [
	"dc:washington-monument", "dc:air-and-space", "dc:library-of-congress",
	"dc:lincoln-memorial", "dc:georgetown-ruins", "dc:woodley-vet",
]

static func _db_open(db: Object) -> bool: return db != null and db.has_method("is_open") and bool(db.call("is_open"))

static func _load_lore_array(filename: String, key: String) -> Array[Dictionary]:
	var path := QuestEngineRef.lore_dir().path_join(filename)
	if not FileAccess.file_exists(path): return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var arr: Array = (parsed as Dictionary)[key] as Array if (parsed is Dictionary and (parsed as Dictionary).get(key) is Array) else (parsed as Array if parsed is Array else [])
	var out: Array[Dictionary] = []
	for e_v in arr:
		if e_v is Dictionary: out.append(e_v as Dictionary)
	return out

static func get_quests_summary(db: Object, place_id: String = "city:washington-dc", cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	var active: Array[Dictionary] = []; var available: Array[Dictionary] = []; var completed: Array[Dictionary] = []; var locked: Array[Dictionary] = []; var by_id: Dictionary = {}
	for qd in QuestEngineRef.list_quest_defs(place_id):
		var qid := str(qd.get("id", "")); var qs := QuestEngineRef.get_quest_status(db, qid, {"cache_dir": cache_dir})
		var status := str(qs.get("status", "locked")); var sidx := int(qs.get("step_index", 0))
		var steps: Array = qd.get("steps", []) if qd.get("steps") is Array else []
		var obj := TextTokensRef.resolve(str((steps[sidx] as Dictionary).get("objective", "")), cache_dir) if (status == "active" and sidx >= 0 and sidx < steps.size() and steps[sidx] is Dictionary) else ""
		var entry := {
			"id": qid, "kind": str(qd.get("kind", "side")), "place_id": str(qd.get("place_id", place_id)), "area_id": str(qd.get("area_id", "")),
			"title": TextTokensRef.resolve(str(qd.get("title", qid)), cache_dir), "summary": TextTokensRef.resolve(str(qd.get("summary", "")), cache_dir),
			"giver_name": str(qd.get("giver_name", "")), "status": status, "step_index": sidx, "step_count": steps.size(), "objective": obj,
			"accepted_game_day": int(qs.get("accepted_game_day", 0)), "completed_game_day": int(qs.get("completed_game_day", 0)),
		}
		by_id[qid] = entry
		match status:
			"active": active.append(entry)
			"available": available.append(entry)
			"completed": completed.append(entry)
			_: locked.append(entry)
	return {"active": active, "available": available, "completed": completed, "locked": locked, "by_id": by_id}

static func get_city_progress(db: Object, place_id: String = "city:washington-dc") -> Dictionary:
	var hoods_v: Variant = NeighbourhoodsRef.city(place_id).get("neighbourhoods", []); var by_id: Dictionary = {}
	if _db_open(db):
		for r_v in (db.call("get_neighbourhood_states", place_id) as Array):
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
	return {
		"place_id": place_id, "neighbourhoods": hoods, "finished_count": total_fin,
		"finished_non_finale_count": QuestEngineRef.finished_non_finale_count(db, place_id), "total_count": hoods.size(),
		"first_picks_left": NeighbourhoodProgressRef.first_picks_left(db, place_id), "picks_left": NeighbourhoodProgressRef.picks_left(db, place_id),
		"finale_open": fin_open, "city_complete": NeighbourhoodProgressRef.city_complete(db, place_id),
		"camp_stage": QuestEngineRef.get_camp_stage(db, place_id), "trip_streak": int(tp.get("main_quests_this_trip", 0)),
		"has_dc_ribbon": bool(db.call("has_key_item_flag", QuestEngineRef.FLAG_DC_COMPLETE_RIBBON)) if _db_open(db) else false,
	}

static func _merge_journal_entries(db: Object, kind: String, place_id: String, defs: Array[Dictionary], is_pc: bool) -> Dictionary:
	var rows: Array = db.call("get_journal_logs", kind, place_id) as Array if _db_open(db) else []; var found: Dictionary = {}
	for r_v in rows:
		if r_v is Dictionary: found[str((r_v as Dictionary).get("entry_id", ""))] = r_v
	var entries: Array[Dictionary] = []; var seen: Dictionary = {}
	for d in defs:
		var eid := str(d.get("id", "")); if eid.is_empty(): continue
		seen[eid] = true; var ok := found.has(eid); var fr: Dictionary = found.get(eid, {}) as Dictionary
		var e := {"entry_id": eid, "title": str(d.get("title", eid)), "lines": d.get("lines", []) if ok else [], "collected": ok, "collected_game_day": int(fr.get("collected_game_day", 0))}
		if is_pc: e["area_id"] = str(d.get("area_id", ""))
		else: e["region"] = str(d.get("region", "South Atlantic")); e["rule"] = str(d.get("rule", "")); e["text"] = str(d.get("text", "")) if ok else ""
		entries.append(e)
	for eid_k in found.keys():
		if seen.has(eid_k): continue
		var fr: Dictionary = found[eid_k] as Dictionary
		var e := {"entry_id": str(eid_k), "title": str(eid_k), "lines": [], "collected": true, "collected_game_day": int(fr.get("collected_game_day", 0))}
		if is_pc: e["area_id"] = ""
		else: e["region"] = "South Atlantic"; e["rule"] = ""; e["text"] = ""
		entries.append(e)
	var tot := maxi(defs.size(), found.size())
	var out := {"entries": entries, "found_count": found.size(), "total_count": tot}
	if is_pc:
		out["completed_all"] = (tot > 0 and found.size() >= tot)
		out["completion_label"] = "%d/%d Washington DC Postcards" % [found.size(), tot]
	return out

static func get_calder_logs(db: Object, place_id: String = "city:washington-dc") -> Dictionary:
	return _merge_journal_entries(db, "calder_log", place_id, _load_lore_array("calder_logs.json", "logs"), false)

static func get_postcards(db: Object, place_id: String = "city:washington-dc") -> Dictionary:
	return _merge_journal_entries(db, "postcard", place_id, QuestEngineRef.load_postcards(), true)

static func get_familiarity_and_interiors(db: Object, place_id: String = "city:washington-dc") -> Dictionary:
	var fam: Dictionary = FamiliarityServiceRef.get_intel(db, place_id)
	var cleared_ids: Array[String] = []
	if _db_open(db):
		for r_v in (db.call("get_cleared_interiors_for_place", place_id) as Array):
			if r_v is Dictionary: cleared_ids.append(str((r_v as Dictionary).get("interior_id", "")))
	return {"place_id": place_id, "familiarity": fam, "cleared_interiors": cleared_ids, "cleared_count": cleared_ids.size(), "total_interiors": DC_SIGNATURE_INTERIOR_IDS.size()}

static func get_unlocked_move_tutors(db: Object, place_id: String = "city:washington-dc") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for qd in QuestEngineRef.list_quest_defs(place_id):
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

static func get_full_snapshot(db: Object, place_id: String = "city:washington-dc", cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	return {"place_id": place_id, "quests": get_quests_summary(db, place_id, cache_dir), "city_progress": get_city_progress(db, place_id), "calder_logs": get_calder_logs(db, place_id), "postcards": get_postcards(db, place_id), "move_tutors": get_unlocked_move_tutors(db, place_id), "familiarity_and_interiors": get_familiarity_and_interiors(db, place_id)}
