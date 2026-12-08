class_name QuestEngine
extends RefCounted

## game/quests/quest_engine.gd — Declarative Quest State Machine, Pressing On & Camp Growth (Item 165a / M226 / P7-5)
## Contract: docs/agent_execution_guide.md §3.10 (F155), Decisions 120-122.

const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")
const WorldClockRef := preload("res://world/world_clock.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const DEFAULT_QUESTS_DIR := "res://data/quests/washington-dc"; const DEFAULT_LORE_DIR := "res://data/lore/washington-dc"
const CAMP_GROWTH_FILE := "camp_growth.json"; const FLAG_CAMP_STAGE_1_CLAIMED := "camp_stage_1_claimed"; const FLAG_DC_COMPLETE_RIBBON := "dc_complete_ribbon"
const VALID_KINDS: Array[String] = ["main", "truth", "key_item", "side"]
const PRESSING_ON_TIER_2: Array[Dictionary] = [{"item_id": 28, "qty": 1}, {"item_id": 3, "qty": 2}, {"item_id": 26, "qty": 1}]
const PRESSING_ON_TIER_3: Array[Dictionary] = [{"item_id": 29, "qty": 1}, {"item_id": 2, "qty": 2}, {"item_id": 50, "qty": 1}]
const CAMP_STAGE_1_CACHE: Array[Dictionary] = [{"item_id": 26, "qty": 3}, {"item_id": 3, "qty": 3}, {"item_id": 27, "qty": 1}]
static var _quests_dir_override: String = ""; static var _lore_dir_override: String = ""
static var _quests_cache: Dictionary = {}; static var _camp_growth_cache: Dictionary = {}
static var _postcards_cache: Array[Dictionary] = []; static var _postcards_loaded: bool = false

static func set_quests_dir_override(dir_path: String) -> void: _quests_dir_override = dir_path.strip_edges(); clear_cache()
static func set_lore_dir_override(dir_path: String) -> void: _lore_dir_override = dir_path.strip_edges(); clear_cache()
static func clear_cache() -> void: _quests_cache.clear(); _camp_growth_cache.clear(); _postcards_cache.clear(); _postcards_loaded = false
static func quests_dir() -> String: return _quests_dir_override if not _quests_dir_override.is_empty() else DEFAULT_QUESTS_DIR
static func lore_dir() -> String: return _lore_dir_override if not _lore_dir_override.is_empty() else DEFAULT_LORE_DIR
static func _db_open(db: Object) -> bool: return db != null and db.has_method("is_open") and bool(db.call("is_open"))
static func _parse_json_file(path: String) -> Variant: return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
static func _save_state(db: Object, qid: String, st: String, idx: int, prog: Dictionary, acc: int, comp: int) -> bool:
	return _db_open(db) and bool(db.call("upsert_quest_state", qid, st, maxi(0, idx), JSON.stringify(prog), maxi(0, acc), maxi(0, comp)))
static func _current_step(qd: Dictionary, idx: int) -> Dictionary:
	var steps: Array = qd.get("steps", []) if qd.get("steps") is Array else []
	return steps[idx] as Dictionary if (idx >= 0 and idx < steps.size() and steps[idx] is Dictionary) else {}
static func _vec2_eq(arr_v: Variant, t: Vector2i) -> bool:
	return arr_v is Array and (arr_v as Array).size() >= 2 and int((arr_v as Array)[0]) == t.x and int((arr_v as Array)[1]) == t.y

static func load_all_quests() -> Dictionary:
	if not _quests_cache.is_empty(): return _quests_cache
	var dir_path := quests_dir(); var dir := DirAccess.open(dir_path)
	if dir == null: return _quests_cache
	var files: Array[String] = []
	dir.list_dir_begin(); var fn := dir.get_next()
	while not fn.is_empty():
		if not dir.current_is_dir() and fn.ends_with(".json"): files.append(fn)
		fn = dir.get_next()
	dir.list_dir_end(); files.sort()
	for f in files:
		if f == "interiors_meta.json" or f == CAMP_GROWTH_FILE: continue
		var parsed: Variant = _parse_json_file(dir_path.path_join(f))
		if parsed is Dictionary:
			var qd: Dictionary = parsed as Dictionary; var qid := str(qd.get("id", "")).strip_edges()
			if not qid.is_empty() and VALID_KINDS.has(str(qd.get("kind", "")).strip_edges().to_lower()): _quests_cache[qid] = qd
	return _quests_cache

static func get_quest_def(quest_id: String) -> Dictionary:
	var all_q := load_all_quests(); return (all_q[quest_id] as Dictionary) if all_q.has(quest_id) else {}
static func list_quest_defs(place_id: String = "") -> Array[Dictionary]:
	var all_q := load_all_quests(); var ids: Array = all_q.keys(); ids.sort(); var out: Array[Dictionary] = []
	for id_v in ids:
		var qd: Dictionary = all_q[id_v] as Dictionary
		if place_id.is_empty() or str(qd.get("place_id", "")) == place_id: out.append(qd)
	return out
static func load_camp_growth() -> Dictionary:
	if _camp_growth_cache.is_empty():
		var p: Variant = _parse_json_file(quests_dir().path_join(CAMP_GROWTH_FILE))
		if p is Dictionary: _camp_growth_cache = p as Dictionary
	return _camp_growth_cache
static func load_postcards() -> Array[Dictionary]:
	if _postcards_loaded: return _postcards_cache
	_postcards_loaded = true
	var p: Variant = _parse_json_file(lore_dir().path_join("postcards.json"))
	var arr: Array = (p as Dictionary)["postcards"] as Array if (p is Dictionary and (p as Dictionary).get("postcards") is Array) else (p as Array if p is Array else [])
	for pv in arr:
		if pv is Dictionary: _postcards_cache.append(pv as Dictionary)
	return _postcards_cache

static func finished_non_finale_count(db: Object, place_id: String = "city:washington-dc") -> int:
	if not _db_open(db): return 0
	var hoods_v: Variant = NeighbourhoodsRef.city(place_id).get("neighbourhoods", [])
	if not (hoods_v is Array): return 0
	var by_id: Dictionary = {}
	for r_v in (db.call("get_neighbourhood_states", place_id) as Array):
		if r_v is Dictionary: by_id[str((r_v as Dictionary).get("area_id", ""))] = int((r_v as Dictionary).get("state", 0))
	var cnt := 0
	for h_v in (hoods_v as Array):
		if h_v is Dictionary and str((h_v as Dictionary).get("role", "")) != "finale" and int(by_id.get(str((h_v as Dictionary).get("id", "")), 0)) >= 3: cnt += 1
	return cnt

static func get_camp_stage(db: Object, place_id: String = "city:washington-dc") -> int:
	if not _db_open(db): return 0
	if NeighbourhoodProgressRef.city_complete(db, place_id): return 3
	var fin := finished_non_finale_count(db, place_id)
	return 2 if fin >= 5 else (1 if fin >= 2 else 0)

static func check_requires(db: Object, reqs: Array, ctx: Dictionary = {}) -> bool:
	if not _db_open(db): return false
	for r_v in reqs:
		if not (r_v is Dictionary): continue
		var r: Dictionary = r_v as Dictionary
		match str(r.get("type", "")).strip_edges().to_lower():
			"hood_opened":
				if int((db.call("get_neighbourhood_state", str(r.get("area_id", ""))) as Dictionary).get("state", 0)) < 1: return false
			"hood_entered":
				if int((db.call("get_neighbourhood_state", str(r.get("area_id", ""))) as Dictionary).get("state", 0)) < 2: return false
			"hoods_finished_gte":
				if finished_non_finale_count(db, str(r.get("place_id", "city:washington-dc"))) < int(r.get("count", 1)): return false
			"quest_completed":
				if str((db.call("get_quest_state", str(r.get("quest_id", ""))) as Dictionary).get("status", "")) != "completed": return false
			"has_key_item_flag":
				if not bool(db.call("has_key_item_flag", str(r.get("flag", "")))): return false
			"has_item":
				var iid := int(r.get("item_id", 0)); var pid := int(r.get("pocket_id", FieldBagServiceRef.resolve_canonical_pocket(iid, str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)))))
				if int(db.call("get_inventory_qty", iid, pid)) < maxi(1, int(r.get("qty", 1))): return false
			"anchors_gte":
				if int(ctx.get("anchors_held", db.call("get_key_item_flag_value", "anchors_held", 0))) < int(r.get("count", 1)): return false
			"time_band":
				var bands: Array = r.get("bands", []) if r.get("bands") is Array else []
				if not bands.is_empty() and not bands.has(str(ctx.get("time_band", "day")).strip_edges().to_lower()): return false
	return true

static func get_quest_status(db: Object, quest_id: String, ctx: Dictionary = {}) -> Dictionary:
	var qd := get_quest_def(quest_id)
	if qd.is_empty(): return {"exists": false, "quest_id": quest_id, "status": "locked", "step_index": 0, "progress": {}}
	var row: Dictionary = db.call("get_quest_state", quest_id) as Dictionary if _db_open(db) else {}
	var status := str(row.get("status", ""))
	if status.is_empty() or status == "locked" or status == "available":
		status = "available" if check_requires(db, qd.get("requires", []) if qd.get("requires") is Array else [], ctx) else "locked"
	var p_raw := str(row.get("progress_json", "{}")).strip_edges()
	var parsed: Variant = JSON.parse_string(p_raw) if not p_raw.is_empty() else {}
	return {"exists": true, "quest_id": quest_id, "status": status, "step_index": int(row.get("step_index", 0)), "progress": parsed as Dictionary if parsed is Dictionary else {}, "accepted_game_day": int(row.get("accepted_game_day", 0)), "completed_game_day": int(row.get("completed_game_day", 0))}

static func _tile_matches_spot(spot: Dictionary, tile: Vector2i) -> bool:
	if spot.has("at") and _vec2_eq(spot["at"], tile): return true
	if spot.get("tiles") is Array:
		for t_v in (spot["tiles"] as Array):
			if _vec2_eq(t_v, tile): return true
	if spot.get("rect") is Array and (spot["rect"] as Array).size() >= 4:
		var r: Array = spot["rect"] as Array
		return tile.x >= int(r[0]) and tile.x <= int(r[2]) and tile.y >= int(r[1]) and tile.y <= int(r[3])
	return false

static func _time_band_allowed(d: Dictionary, key: String, time_band: String) -> bool:
	var arr_v: Variant = d.get(key, [])
	if not (arr_v is Array) or (arr_v as Array).is_empty(): return true
	var tb := time_band.strip_edges().to_lower()
	for v in (arr_v as Array):
		if str(v).strip_edges().to_lower() == tb: return true
	return false

static func _str_lines(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for x in (v as Array):
			if not str(x).strip_edges().is_empty(): out.append(str(x).strip_edges())
	elif v is String and not str(v).strip_edges().is_empty(): out.append(str(v).strip_edges())
	return out

static func _format_item_pack(items_list: Array) -> String:
	var parts: Array[String] = []
	for it_v in items_list:
		if it_v is Dictionary and int((it_v as Dictionary).get("item_id", 0)) > 0:
			var iid := int((it_v as Dictionary)["item_id"]); var qty := maxi(1, int((it_v as Dictionary).get("qty", 1)))
			parts.append("%dx {item:%d}" % [qty, iid] if qty > 1 else "{item:%d}" % iid)
	return ", ".join(PackedStringArray(parts))

static func pressing_on_bonus_items(streak_count: int) -> Array:
	return PRESSING_ON_TIER_2.duplicate(true) if streak_count == 2 else (PRESSING_ON_TIER_3.duplicate(true) if streak_count >= 3 else [])

static func finish_neighbourhood_shared(db: Object, area_id: String, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db): return {"ok": false, "error": "db_not_open"}
	var is_demo := bool(ctx.get("demo", false)); var game_day := maxi(1, int(ctx.get("game_day", 1)))
	var cache_dir := str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var already := int((db.call("get_neighbourhood_state", area_id) as Dictionary).get("state", 0)) >= 3
	var nf: Dictionary = NeighbourhoodProgressRef.finish(db, area_id)
	if not bool(nf.get("ok", false)): return nf
	var city_complete := bool(nf.get("city_complete", false))
	if city_complete: db.call("set_key_item_flag", FLAG_DC_COMPLETE_RIBBON, 1, game_day)
	if is_demo:
		for qd in list_quest_defs():
			if str(qd.get("kind", "")) == "main" and str(qd.get("area_id", "")) == area_id:
				var qid := str(qd["id"]); var qs := get_quest_status(db, qid, ctx)
				if str(qs.get("status", "")) != "completed":
					_save_state(db, qid, "completed", (qd.get("steps", []) as Array).size() if qd.get("steps") is Array else 0, {}, int(qs.get("accepted_game_day", game_day)), game_day)
	var streak := 0; var bonus_granted: Array[Dictionary] = []
	if not is_demo and not already:
		streak = int(db.call("increment_trip_main_quests", game_day))
		for bi in pressing_on_bonus_items(streak):
			bonus_granted.append(FieldBagServiceRef.grant_item(db, int(bi["item_id"]), int(bi["qty"]), cache_dir))
	var pid := str(NeighbourhoodsRef.area(area_id).get("place_id", "city:washington-dc"))
	return {"ok": true, "area_id": area_id, "already_finished": already, "finale_opened": bool(nf.get("finale_opened", false)), "city_complete": city_complete, "camp_stage": get_camp_stage(db, pid), "trip_streak": streak, "pressing_on_bonus": bonus_granted, "demo": is_demo}

static func _sync_auto_steps(db: Object, qd: Dictionary, st: Dictionary) -> Dictionary:
	var qid := str(qd.get("id", "")); var steps: Array = qd.get("steps", []) if qd.get("steps") is Array else []
	var idx := int(st.get("step_index", 0)); var prog: Dictionary = (st.get("progress", {}) as Dictionary).duplicate(true); var changed := false
	while idx < steps.size():
		var step: Dictionary = steps[idx] as Dictionary
		if str(step.get("trigger", "")) == "flip_switch":
			var iid := str(step.get("interior_id", "")); var gid := str(step.get("gate_id", ""))
			if not iid.is_empty() and not gid.is_empty() and bool(db.call("is_gate_opened", iid, gid)):
				idx += 1; prog.clear(); changed = true; continue
		break
	if changed:
		_save_state(db, qid, "active", idx, prog, int(st.get("accepted_game_day", 1)), 0)
		st["step_index"] = idx; st["progress"] = prog
	return st

static func _complete_quest(db: Object, qd: Dictionary, st: Dictionary, ctx: Dictionary, extra_lines: Array[String] = []) -> Dictionary:
	var qid := str(qd.get("id", "")); var game_day := maxi(1, int(ctx.get("game_day", 1)))
	var cache_dir := str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	_save_state(db, qid, "completed", (qd.get("steps", []) as Array).size() if qd.get("steps") is Array else 0, {}, maxi(1, int(st.get("accepted_game_day", game_day))), game_day)
	var rewards: Dictionary = qd.get("rewards", {}) if qd.get("rewards") is Dictionary else {}
	var granted: Array[Dictionary] = []; var r_items: Array = rewards.get("items", []) if rewards.get("items") is Array else []
	for it_v in r_items:
		if it_v is Dictionary and int((it_v as Dictionary).get("item_id", 0)) > 0:
			granted.append(FieldBagServiceRef.grant_item(db, int((it_v as Dictionary)["item_id"]), maxi(1, int((it_v as Dictionary).get("qty", 1))), cache_dir))
	var flags_set: Array[String] = []; var logs_added: Array[String] = []
	for fl_v in (rewards.get("key_item_flags", []) if rewards.get("key_item_flags") is Array else []):
		if fl_v is Dictionary and not str((fl_v as Dictionary).get("flag", "")).strip_edges().is_empty():
			var fk := str((fl_v as Dictionary)["flag"]).strip_edges(); db.call("set_key_item_flag", fk, int((fl_v as Dictionary).get("value", 1)), game_day); flags_set.append(fk)
	for lg_v in (rewards.get("journal_logs", []) if rewards.get("journal_logs") is Array else []):
		if lg_v is Dictionary and not str((lg_v as Dictionary).get("entry_id", "")).strip_edges().is_empty():
			var eid := str((lg_v as Dictionary)["entry_id"]).strip_edges()
			db.call("add_journal_log", eid, str((lg_v as Dictionary).get("kind", "calder_log")), str((lg_v as Dictionary).get("place_id", qd.get("place_id", "city:washington-dc"))), game_day); logs_added.append(eid)
	var fin_res: Dictionary = finish_neighbourhood_shared(db, str(qd["area_id"]), {"demo": false, "game_day": game_day, "cache_dir": cache_dir}) if (bool(rewards.get("finish_neighbourhood", false)) and not str(qd.get("area_id", "")).is_empty()) else {}
	var lines: Array[String] = extra_lines.duplicate(); lines.append_array(_str_lines(rewards.get("reward_lines", [])))
	if not r_items.is_empty(): lines.append("Received %s." % _format_item_pack(r_items))
	var streak := int(fin_res.get("trip_streak", 0))
	if streak == 2: lines.append("Pressing on paid off! Bonus: %s." % _format_item_pack(PRESSING_ON_TIER_2))
	elif streak >= 3: lines.append("Pressing on paid off! Bonus: %s." % _format_item_pack(PRESSING_ON_TIER_3))
	if bool(fin_res.get("finale_opened", false)): lines.append("Five neighbourhoods stand firm — the Lincoln Memorial is open.")
	if bool(fin_res.get("city_complete", false)): lines.append("Washington DC stands whole. Word will spread back at camp.")
	return {"handled": true, "quest_id": qid, "completed": true, "lines": lines, "speaker": str(qd.get("giver_name", "")), "granted_items": granted, "flags_set": flags_set, "logs_added": logs_added, "finish_result": fin_res, "stop_follower": true}

static func _advance_step(db: Object, qd: Dictionary, st: Dictionary, ctx: Dictionary, lines: Array[String], speaker: String = "") -> Dictionary:
	var qid := str(qd.get("id", "")); var steps: Array = qd.get("steps", []) if qd.get("steps") is Array else []
	var next_idx := int(st.get("step_index", 0)) + 1; var acc_day := maxi(1, int(st.get("accepted_game_day", int(ctx.get("game_day", 1)))))
	if next_idx >= steps.size():
		var res := _complete_quest(db, qd, st, ctx, lines)
		if not speaker.is_empty(): res["speaker"] = speaker
		return res
	_save_state(db, qid, "active", next_idx, {}, acc_day, 0)
	var upd := _sync_auto_steps(db, qd, get_quest_status(db, qid, ctx))
	if int(upd.get("step_index", 0)) >= steps.size():
		var res2 := _complete_quest(db, qd, upd, ctx, lines)
		if not speaker.is_empty(): res2["speaker"] = speaker
		return res2
	return {"handled": true, "quest_id": qid, "completed": false, "step_index": int(upd["step_index"]), "lines": lines, "speaker": speaker if not speaker.is_empty() else str(qd.get("giver_name", ""))}

static func _activate_quest(db: Object, qd: Dictionary, ctx: Dictionary) -> Dictionary:
	var qid := str(qd.get("id", ""))
	_save_state(db, qid, "active", 0, {}, maxi(1, int(ctx.get("game_day", 1))), 0)
	return _sync_auto_steps(db, qd, get_quest_status(db, qid, ctx))

static func reset_active_step_progress(db: Object, quest_id: String) -> void:
	if not _db_open(db) or quest_id.is_empty(): return
	var row: Dictionary = db.call("get_quest_state", quest_id) as Dictionary
	if str(row.get("status", "")) == "active": _save_state(db, quest_id, "active", int(row.get("step_index", 0)), {}, int(row.get("accepted_game_day", 1)), 0)

static func _active_entries(db: Object, ctx: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for qd in list_quest_defs(str(ctx.get("place_id", "city:washington-dc"))):
		var qid := str(qd["id"]); var st := get_quest_status(db, qid, ctx)
		if str(st.get("status", "")) != "active": continue
		st = _sync_auto_steps(db, qd, st)
		out.append({"qid": qid, "qd": qd, "st": st, "step": _current_step(qd, int(st.get("step_index", 0)))})
	return out

static func get_dynamic_npcs_for_interior(db: Object, interior_id: String, floor_id: String, ctx: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _db_open(db) or interior_id.is_empty(): return out
	var pid := str(ctx.get("place_id", "city:washington-dc")); var stage := get_camp_stage(db, pid); var cg := load_camp_growth()
	for sv in (cg.get("stages", []) if cg.get("stages") is Array else []):
		if sv is Dictionary and int((sv as Dictionary).get("stage", 99)) <= stage and (sv as Dictionary).get("npc") is Dictionary:
			var nd: Dictionary = (sv as Dictionary)["npc"] as Dictionary
			if str(nd.get("interior_id", "")) == interior_id and str(nd.get("floor_id", "1F")) == floor_id: out.append(nd.duplicate(true))
	for qd in list_quest_defs(pid):
		var qid := str(qd["id"])
		if str(get_quest_status(db, qid, ctx).get("status", "locked")) == "locked": continue
		for st_v in (qd.get("steps", []) if qd.get("steps") is Array else []):
			if st_v is Dictionary and str((st_v as Dictionary).get("trigger", "")) == "trainer_battle":
				var sd: Dictionary = st_v as Dictionary
				if str(sd.get("interior_id", "")) == interior_id and str(sd.get("floor_id", "")) == floor_id and sd.has("at"):
					out.append({"id": str(sd.get("npc_id", "")), "name": str(sd.get("npc_name", "Challenger")), "at": sd["at"], "facing": str(sd.get("facing", "S")), "sprite": str(sd.get("sprite", "ranger")), "role": str(sd.get("role", "talk")), "quest_id": qid, "dynamic": true})
	return out

static func get_outdoor_npc_override_lines(db: Object, npc_id: String, place_id: String = "city:washington-dc") -> Array[String]:
	if not _db_open(db) or npc_id.is_empty(): return []
	var stage := get_camp_stage(db, place_id); var chosen: Array[String] = []; var best_s := -1; var cg := load_camp_growth()
	for ov in (cg.get("npc_overrides", []) if cg.get("npc_overrides") is Array else []):
		if ov is Dictionary:
			var od: Dictionary = ov as Dictionary; var ms := int(od.get("min_stage", 99))
			if str(od.get("npc_id", "")) == npc_id and ms <= stage and ms > best_s: best_s = ms; chosen = _str_lines(od.get("lines", []))
	return chosen

static func _try_camp_npc_talk(db: Object, npc_id: String, ctx: Dictionary) -> Dictionary:
	var pid := str(ctx.get("place_id", "city:washington-dc")); var stage := get_camp_stage(db, pid)
	var day := maxi(1, int(ctx.get("game_day", 1))); var cdir := str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)); var cg := load_camp_growth()
	for sv in (cg.get("stages", []) if cg.get("stages") is Array else []):
		if not (sv is Dictionary) or int((sv as Dictionary).get("stage", 99)) > stage or not ((sv as Dictionary).get("npc") is Dictionary): continue
		var sd: Dictionary = sv as Dictionary; var nd: Dictionary = sd["npc"] as Dictionary
		if str(nd.get("id", "")) != npc_id: continue
		var spk := str(nd.get("name", "Survivor")); var flag := str(sd.get("claim_flag", "")).strip_edges()
		if not flag.is_empty():
			if not bool(db.call("has_key_item_flag", flag)):
				var items_a: Array = sd.get("cache_items", CAMP_STAGE_1_CACHE) if sd.get("cache_items") is Array else CAMP_STAGE_1_CACHE
				var granted: Array[Dictionary] = []
				for bi in items_a:
					if bi is Dictionary: granted.append(FieldBagServiceRef.grant_item(db, int((bi as Dictionary)["item_id"]), int((bi as Dictionary)["qty"]), cdir))
				db.call("set_key_item_flag", flag, 1, day)
				var lines := _str_lines(nd.get("first_lines", [])); lines.append("Received %s." % _format_item_pack(items_a))
				return {"handled": true, "camp_stage": int(sd["stage"]), "claimed_cache": true, "granted_items": granted, "speaker": spk, "lines": lines}
			return {"handled": true, "camp_stage": int(sd["stage"]), "claimed_cache": false, "speaker": spk, "lines": _str_lines(nd.get("after_lines", []))}
		return {"handled": true, "camp_stage": int(sd["stage"]), "speaker": spk, "lines": _str_lines(nd.get("lines", []))}
	return {"handled": false}

static func _check_party_condition(db: Object, step: Dictionary, ctx: Dictionary) -> Dictionary:
	var party: Array = db.call("get_party") as Array if _db_open(db) else []
	var min_c := maxi(1, int(step.get("min_count", 1))); var req_a := str(step.get("caught_area_id", "")).strip_edges()
	var req_t := str(step.get("required_type", "")).strip_edges().to_lower(); var req_m := int(step.get("required_move_id", 0))
	var cdir := str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)); var sp_l: Callable = ctx.get("species_lookup", Callable()); var matched := 0
	for p_v in party:
		if not (p_v is Object): continue
		var p: Object = p_v as Object
		if not req_a.is_empty() and str(p.get("caught_area_id")).strip_edges() != req_a: continue
		if not req_t.is_empty():
			var sp: Dictionary = sp_l.call(int(p.get("dex"))) if sp_l.is_valid() else AssetDBRef.species(int(p.get("dex")), "", cdir)
			var ok_t := false
			for tv in (sp.get("types", []) if sp.get("types") is Array else []):
				if str(tv).strip_edges().to_lower() == req_t: ok_t = true; break
			if not ok_t: continue
		if req_m > 0:
			var ok_m := false
			for mv in (p.get("moves") if p.get("moves") is Array else []):
				if mv is Dictionary and int((mv as Dictionary).get("move_id", 0)) == req_m: ok_m = true; break
			if not ok_m: continue
		matched += 1
	return {"ok": matched >= min_c, "matched": matched, "required": min_c}

static func _follower_spec(qd: Dictionary, step: Dictionary) -> Dictionary:
	var fv: Variant = step.get("follower", qd.get("follower", null))
	if not (fv is Dictionary): return {}
	var fd: Dictionary = (fv as Dictionary).duplicate(true); fd["quest_id"] = str(qd.get("id", ""))
	if not fd.has("location_id") and step.has("location_id"): fd["location_id"] = step["location_id"]
	if not fd.has("floor_id") and step.has("floor_id"): fd["floor_id"] = step["floor_id"]
	if not fd.has("allowed_time_bands") and step.get("time_bands") is Array: fd["allowed_time_bands"] = (step["time_bands"] as Array).duplicate()
	return fd

static func _battle_prompt(qid: String, step: Dictionary) -> Dictionary:
	var bspec: Dictionary = step.duplicate(true); bspec["quest_id"] = qid
	return {"prompt_text": str(step.get("prompt_text", "Accept the challenge?")), "decline_lines": _str_lines(step.get("decline_lines", ["Come back when you're ready."])), "spec": bspec}

static func on_talk_npc(db: Object, npc_id: String, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db) or npc_id.is_empty(): return {"handled": false}
	var camp_res := _try_camp_npc_talk(db, npc_id, ctx)
	if bool(camp_res.get("handled", false)): return camp_res
	var tb := str(ctx.get("time_band", "day")).strip_edges().to_lower()
	var pid := str(ctx.get("place_id", "city:washington-dc")); var quests := list_quest_defs(pid)
	for e in _active_entries(db, ctx):
		var qid: String = e["qid"]; var qd: Dictionary = e["qd"]; var st: Dictionary = e["st"]; var step: Dictionary = e["step"]
		var sidx := int(st.get("step_index", 0)); var trig := str(step.get("trigger", ""))
		if trig == "talk_npc" and str(step.get("npc_id", "")) == npc_id:
			if not _time_band_allowed(step, "time_bands", tb): return {"handled": true, "quest_id": qid, "lines": _str_lines(step.get("wrong_time_lines", [])), "speaker": str(step.get("speaker", qd.get("giver_name", "")))}
			var res := _advance_step(db, qd, st, ctx, _str_lines(step.get("advance_lines", [])), str(step.get("speaker", qd.get("giver_name", ""))))
			var fspec := _follower_spec(qd, _current_step(qd, int(res.get("step_index", -1))))
			if not bool(res.get("completed", false)) and not fspec.is_empty(): res["start_follower"] = fspec
			return res
		if trig == "party_check" and str(step.get("npc_id", "")) == npc_id:
			if not _time_band_allowed(step, "time_bands", tb): return {"handled": true, "quest_id": qid, "lines": _str_lines(step.get("wrong_time_lines", [])), "speaker": str(qd.get("giver_name", ""))}
			var chk := _check_party_condition(db, step, ctx)
			return _advance_step(db, qd, st, ctx, _str_lines(step.get("pass_lines", [])), str(qd.get("giver_name", ""))) if bool(chk.get("ok", false)) else {"handled": true, "quest_id": qid, "party_check": chk, "lines": _str_lines(step.get("fail_lines", [])), "speaker": str(qd.get("giver_name", ""))}
		if trig == "trainer_battle" and str(step.get("npc_id", "")) == npc_id:
			return {"handled": true, "quest_id": qid, "speaker": str(step.get("npc_name", qd.get("giver_name", ""))), "lines": _str_lines(step.get("intro_lines", [])), "prompt_battle": _battle_prompt(qid, step)}
		if (trig == "ordered_spots" or trig == "follower_reach_spot") and str(qd.get("giver_npc", "")) == npc_id:
			if not _time_band_allowed(step, "time_bands", tb): return {"handled": true, "quest_id": qid, "lines": _str_lines(qd.get("start_wrong_time_lines", [])), "speaker": str(qd.get("giver_name", ""))}
			reset_active_step_progress(db, qid)
			return {"handled": true, "quest_id": qid, "speaker": str(qd.get("giver_name", "")), "lines": _str_lines(step.get("restart_lines", qd.get("start_lines", []))), "start_follower": _follower_spec(qd, step)}
		var steps: Array = qd.get("steps", []) if qd.get("steps") is Array else []
		for si in range(steps.size()):
			var ost: Dictionary = steps[si] as Dictionary
			if str(ost.get("trigger", "")) == "trainer_battle" and str(ost.get("npc_id", "")) == npc_id:
				if si < sidx: return {"handled": true, "quest_id": qid, "speaker": str(ost.get("npc_name", "")), "lines": _str_lines(ost.get("after_win_lines", ["A fair fight."]))}
				if si > sidx: return {"handled": true, "quest_id": qid, "speaker": str(ost.get("npc_name", "")), "lines": _str_lines(ost.get("not_yet_lines", ["Face the earlier challenger first."]))}
	for qd in quests:
		if str(qd.get("start_trigger", "talk_npc")) != "talk_npc" or str(qd.get("giver_npc", "")) != npc_id: continue
		var qid := str(qd["id"])
		if str(get_quest_status(db, qid, ctx).get("status", "")) != "available": continue
		if not _time_band_allowed(qd, "start_time_bands", tb): return {"handled": true, "quest_id": qid, "lines": _str_lines(qd.get("start_wrong_time_lines", [])), "speaker": str(qd.get("giver_name", ""))}
		var act_st := _activate_quest(db, qd, ctx); var step0 := _current_step(qd, int(act_st.get("step_index", 0)))
		var slines := _str_lines(qd.get("start_lines", [])); var trig0 := str(step0.get("trigger", ""))
		if trig0 == "trainer_battle" and str(step0.get("npc_id", "")) == npc_id:
			return {"handled": true, "quest_id": qid, "started": true, "speaker": str(qd.get("giver_name", "")), "lines": slines, "prompt_battle": _battle_prompt(qid, step0)}
		if trig0 == "party_check" and str(step0.get("npc_id", "")) == npc_id and bool(_check_party_condition(db, step0, ctx).get("ok", false)):
			var merged := slines.duplicate(); merged.append_array(_str_lines(step0.get("pass_lines", [])))
			return _advance_step(db, qd, act_st, ctx, merged, str(qd.get("giver_name", "")))
		var out := {"handled": true, "quest_id": qid, "started": true, "speaker": str(qd.get("giver_name", "")), "lines": slines}
		var fs := _follower_spec(qd, step0)
		if not fs.is_empty(): out["start_follower"] = fs
		return out
	for qd in quests:
		var qid := str(qd["id"]); var st := get_quest_status(db, qid, ctx); var qst := str(st.get("status", ""))
		if qst == "active" and str(qd.get("giver_npc", "")) == npc_id:
			var rlines := _str_lines(_current_step(qd, int(st.get("step_index", 0))).get("reminder_lines", qd.get("reminder_lines", [])))
			if not rlines.is_empty(): return {"handled": true, "quest_id": qid, "lines": rlines, "speaker": str(qd.get("giver_name", ""))}
		elif qst == "completed":
			if str(qd.get("giver_npc", "")) == npc_id:
				var cl := _str_lines(qd.get("completed_lines", []))
				if not cl.is_empty(): return {"handled": true, "quest_id": qid, "lines": cl, "speaker": str(qd.get("giver_name", ""))}
			for ost_v in (qd.get("steps", []) if qd.get("steps") is Array else []):
				if ost_v is Dictionary and str((ost_v as Dictionary).get("trigger", "")) == "trainer_battle" and str((ost_v as Dictionary).get("npc_id", "")) == npc_id:
					return {"handled": true, "quest_id": qid, "speaker": str((ost_v as Dictionary).get("npc_name", "")), "lines": _str_lines((ost_v as Dictionary).get("after_win_lines", ["A fair fight."]))}
	var ov := get_outdoor_npc_override_lines(db, npc_id, pid)
	return {"handled": true, "camp_override": true, "lines": ov} if not ov.is_empty() else {"handled": false}

static func on_switch_toggled(db: Object, interior_id: String, switch_id: String, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db): return {"handled": false}
	for e in _active_entries(db, ctx):
		var s: Dictionary = e["step"]
		if str(s.get("trigger", "")) == "flip_switch" and str(s.get("interior_id", "")) == interior_id and str(s.get("switch_id", "")) == switch_id:
			return _advance_step(db, e["qd"], e["st"], ctx, _str_lines(s.get("advance_lines", [])), str(s.get("speaker", "")))
	return {"handled": false}

static func on_interior_capstone(db: Object, interior_id: String, stamp_id: int, _newly_cleared: bool, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db): return {"handled": false}
	for e in _active_entries(db, ctx):
		var s: Dictionary = e["step"]
		if str(s.get("trigger", "")) == "interact_capstone" and str(s.get("interior_id", "")) == interior_id and int(s.get("stamp_id", -1)) == stamp_id:
			var rg := str(s.get("require_gate_open", ""))
			if rg.is_empty() or bool(db.call("is_gate_opened", interior_id, rg)): return _advance_step(db, e["qd"], e["st"], ctx, _str_lines(s.get("advance_lines", [])), str(s.get("speaker", "")))
	for qd in list_quest_defs(str(ctx.get("place_id", "city:washington-dc"))):
		if str(qd.get("start_trigger", "talk_npc")) != "interact_capstone": continue
		var tgt: Dictionary = qd.get("start_target", {}) if qd.get("start_target") is Dictionary else {}
		if str(tgt.get("interior_id", "")) != interior_id or int(tgt.get("stamp_id", -1)) != stamp_id: continue
		var rg0 := str(tgt.get("require_gate_open", ""))
		if not rg0.is_empty() and not bool(db.call("is_gate_opened", interior_id, rg0)): continue
		var qst0 := str(get_quest_status(db, str(qd["id"]), ctx).get("status", ""))
		if qst0 == "available":
			_activate_quest(db, qd, ctx)
			return {"handled": true, "quest_id": str(qd["id"]), "started": true, "lines": _str_lines(qd.get("start_lines", []))}
		if qst0 == "active":
			var rl := _str_lines(qd.get("reminder_lines", []))
			if not rl.is_empty(): return {"handled": true, "quest_id": str(qd["id"]), "lines": rl}
	return {"handled": false}

static func _handle_unordered_spots(db: Object, qd: Dictionary, st: Dictionary, step: Dictionary, tile: Vector2i, ctx: Dictionary) -> Dictionary:
	var qid := str(qd["id"]); var spots: Array = step.get("spots", []) if step.get("spots") is Array else []; var hit_id := ""; var hit_line := ""
	for sp_v in spots:
		if sp_v is Dictionary and _tile_matches_spot(sp_v as Dictionary, tile):
			hit_id = str((sp_v as Dictionary).get("id", "")); hit_line = str((sp_v as Dictionary).get("line", "")); break
	if hit_id.is_empty(): return {"handled": false}
	var prog: Dictionary = (st.get("progress", {}) as Dictionary).duplicate(true)
	var done_a: Array = prog.get("visited", []) if prog.get("visited") is Array else []
	if done_a.has(hit_id): return {"handled": true, "quest_id": qid, "lines": _str_lines(step.get("already_line", "Already checked this spot."))}
	done_a.append(hit_id); prog["visited"] = done_a
	if done_a.size() >= spots.size():
		var lines: Array[String] = []; if not hit_line.is_empty(): lines.append(hit_line)
		lines.append_array(_str_lines(step.get("complete_line", ""))); return _advance_step(db, qd, st, ctx, lines)
	_save_state(db, qid, "active", int(st["step_index"]), prog, int(st["accepted_game_day"]), 0)
	return {"handled": true, "quest_id": qid, "completed": false, "visited_count": done_a.size(), "lines": [hit_line] if not hit_line.is_empty() else ["Checked (%d of %d)." % [done_a.size(), spots.size()]]}

static func on_interact_sign(db: Object, area_id: String, local_tile: Vector2i, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db): return {"handled": false}
	for e in _active_entries(db, ctx):
		var qid: String = e["qid"]; var qd: Dictionary = e["qd"]; var st: Dictionary = e["st"]; var step: Dictionary = e["step"]; var trig := str(step.get("trigger", ""))
		if trig == "interact_sign" and str(step.get("area_id", "")) == area_id and _tile_matches_spot(step, local_tile):
			return _advance_step(db, qd, st, ctx, _str_lines(step.get("advance_lines", [])))
		if trig == "ordered_signs" and str(step.get("area_id", "")) == area_id:
			var seq: Array = step.get("sequence", []) if step.get("sequence") is Array else []; var hit_idx := -1
			for si in range(seq.size()):
				if seq[si] is Dictionary and _tile_matches_spot(seq[si] as Dictionary, local_tile): hit_idx = si; break
			if hit_idx < 0: continue
			var prog: Dictionary = (st.get("progress", {}) as Dictionary).duplicate(true); var cur_pos := int(prog.get("seq_idx", 0))
			if hit_idx == cur_pos:
				cur_pos += 1
				if cur_pos >= seq.size(): return _advance_step(db, qd, st, ctx, _str_lines(step.get("complete_line", "All three levers click into place.")))
				prog["seq_idx"] = cur_pos; _save_state(db, qid, "active", int(st["step_index"]), prog, int(st["accepted_game_day"]), 0)
				var ok_tpl := str(step.get("ok_line", "Signal lever set (%d of %d)."))
				return {"handled": true, "quest_id": qid, "completed": false, "seq_idx": cur_pos, "reset": false, "lines": [ok_tpl % [cur_pos, seq.size()] if ok_tpl.contains("%d") else ok_tpl]}
			prog["seq_idx"] = 0; _save_state(db, qid, "active", int(st["step_index"]), prog, int(st["accepted_game_day"]), 0)
			return {"handled": true, "quest_id": qid, "completed": false, "seq_idx": 0, "reset": true, "lines": _str_lines(step.get("wrong_line", "Wrong lever — all three snap back."))}
		if trig == "interact_spots" and str(step.get("location_id", "")) == area_id:
			var res := _handle_unordered_spots(db, qd, st, step, local_tile, ctx)
			if bool(res.get("handled", false)): return res
	return {"handled": false}

static func on_interact_stamp(db: Object, area_id: String, stamp_id: int, stamp_anchor: Vector2i, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db): return {"handled": false}
	var mday := int(ctx.get("minute_of_day", WorldClockRef.DEFAULT_START_MINUTES))
	var tb := str(ctx.get("time_band", WorldClockRef.time_band_for_minute(mday))).strip_edges().to_lower(); var day := maxi(1, int(ctx.get("game_day", 1)))
	for e in _active_entries(db, ctx):
		var qid: String = e["qid"]; var qd: Dictionary = e["qd"]; var st: Dictionary = e["st"]; var step: Dictionary = e["step"]
		if str(step.get("trigger", "")) != "interact_stamp_set" or str(step.get("area_id", "")) != area_id or int(step.get("stamp_id", -1)) != stamp_id: continue
		if not _time_band_allowed(step, "time_bands", tb):
			return {"handled": true, "quest_id": qid, "wrong_time": true, "lines": [str(step.get("early_line", "Too early — come back at dawn.")) if posmod(mday, WorldClockRef.MINUTES_PER_DAY) < WorldClockRef.DAWN_START_MIN else str(step.get("late_line", "Too late today — come back at dawn."))]}
		var prog: Dictionary = (st.get("progress", {}) as Dictionary).duplicate(true)
		if bool(step.get("same_day_window", true)) and int(prog.get("window_day", -1)) != day: prog["window_day"] = day; prog["stamps"] = []
		var seen: Array = prog.get("stamps", []) if prog.get("stamps") is Array else []; var skey := "%d,%d" % [stamp_anchor.x, stamp_anchor.y]
		if seen.has(skey): return {"handled": true, "quest_id": qid, "already_tended": true, "lines": [str(step.get("already_line", "Already tended this morning."))]}
		seen.append(skey); prog["stamps"] = seen; var req_c := maxi(1, int(step.get("count", 3)))
		if seen.size() >= req_c: return _advance_step(db, qd, st, ctx, _str_lines(step.get("complete_line", "All trees tended.")))
		_save_state(db, qid, "active", int(st["step_index"]), prog, int(st["accepted_game_day"]), 0)
		var ptpl := str(step.get("progress_line", "Tended (%d of %d)."))
		return {"handled": true, "quest_id": qid, "completed": false, "tended_count": seen.size(), "lines": [ptpl % [seen.size(), req_c] if ptpl.contains("%d") else ptpl]}
	return {"handled": false}

static func on_step_tile(db: Object, location_id: String, floor_id: String, local_tile: Vector2i, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db): return {"handled": false}
	var tb := str(ctx.get("time_band", "day")).strip_edges().to_lower()
	var has_f := bool(ctx.get("has_follower", false)); var f_qid := str(ctx.get("follower_quest_id", ""))
	for e in _active_entries(db, ctx):
		var qid: String = e["qid"]; var qd: Dictionary = e["qd"]; var st: Dictionary = e["st"]; var step: Dictionary = e["step"]; var trig := str(step.get("trigger", ""))
		if str(step.get("location_id", "")) != location_id or str(step.get("floor_id", "")) != floor_id: continue
		if bool(step.get("require_follower", true)) and (not has_f or f_qid != qid): continue
		if trig == "ordered_spots":
			var spots: Array = step.get("spots", []) if step.get("spots") is Array else []; var hit_idx := -1
			for si in range(spots.size()):
				if spots[si] is Dictionary and _tile_matches_spot(spots[si] as Dictionary, local_tile): hit_idx = si; break
			if hit_idx < 0: continue
			var prog: Dictionary = (st.get("progress", {}) as Dictionary).duplicate(true); var cur_pos := int(prog.get("spot_idx", 0))
			if hit_idx < cur_pos: continue
			if not _time_band_allowed(step, "time_bands", tb):
				reset_active_step_progress(db, qid)
				return {"handled": true, "quest_id": qid, "end_follower": true, "wrong_time": true, "speaker": str(qd.get("giver_name", "")), "lines": _str_lines(step.get("wrong_time_line", "Too late — let's try another night."))}
			if hit_idx == cur_pos:
				var sline := str((spots[hit_idx] as Dictionary).get("line", "")); cur_pos += 1
				if cur_pos >= spots.size():
					var lines: Array[String] = []; if not sline.is_empty(): lines.append(sline)
					lines.append_array(_str_lines(step.get("complete_line", ""))); return _advance_step(db, qd, st, ctx, lines, str(qd.get("giver_name", "")))
				prog["spot_idx"] = cur_pos; _save_state(db, qid, "active", int(st["step_index"]), prog, int(st["accepted_game_day"]), 0)
				return {"handled": true, "quest_id": qid, "completed": false, "spot_idx": cur_pos, "speaker": str(qd.get("giver_name", "")), "lines": [sline] if not sline.is_empty() else []}
			reset_active_step_progress(db, qid)
			return {"handled": true, "quest_id": qid, "wrong_spot": true, "end_follower": true, "speaker": str(qd.get("giver_name", "")), "lines": _str_lines(step.get("wrong_spot_line", "Wrong order — back to the start."))}
		if trig == "follower_reach_spot":
			var tv: Variant = step.get("at", [])
			if not (tv is Array) or (tv as Array).size() < 2: continue
			if absi(local_tile.x - int((tv as Array)[0])) + absi(local_tile.y - int((tv as Array)[1])) > maxi(0, int(step.get("radius", 1))): continue
			if not _time_band_allowed(step, "time_bands", tb):
				reset_active_step_progress(db, qid)
				return {"handled": true, "quest_id": qid, "end_follower": true, "wrong_time": true, "speaker": str(qd.get("giver_name", "")), "lines": _str_lines(step.get("wrong_time_line", "Dusk caught us. Let's head back."))}
			return _advance_step(db, qd, st, ctx, _str_lines(step.get("complete_line", "We made it.")), str(qd.get("giver_name", "")))
	return {"handled": false}

static func on_trainer_battle_won(db: Object, battle_id: String, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db) or battle_id.is_empty(): return {"handled": false}
	for e in _active_entries(db, ctx):
		var s: Dictionary = e["step"]
		if str(s.get("trigger", "")) == "trainer_battle" and str(s.get("battle_id", "")) == battle_id:
			return _advance_step(db, e["qd"], e["st"], ctx, _str_lines(s.get("win_lines", [])), str(s.get("npc_name", (e["qd"] as Dictionary).get("giver_name", ""))))
	return {"handled": false}
static func on_doorway_searched(db: Object, site_key: String, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db) or site_key.is_empty(): return {"handled": false}
	for e in _active_entries(db, ctx):
		var s: Dictionary = e["step"]
		if str(s.get("trigger", "")) == "search_site" and str(s.get("site_key", "")) == site_key:
			return _advance_step(db, e["qd"], e["st"], ctx, _str_lines(s.get("advance_lines", [])), str(s.get("speaker", "")))
	return {"handled": false}
static func on_interact_spot(db: Object, location_id: String, floor_id: String, local_tile: Vector2i, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db): return {"handled": false}
	for e in _active_entries(db, ctx):
		var s: Dictionary = e["step"]; var trig := str(s.get("trigger", ""))
		if str(s.get("location_id", "")) != location_id or str(s.get("floor_id", "")) != floor_id: continue
		if trig == "interact_spot" and _tile_matches_spot(s, local_tile): return _advance_step(db, e["qd"], e["st"], ctx, _str_lines(s.get("advance_lines", [])))
		if trig == "interact_spots":
			var res := _handle_unordered_spots(db, e["qd"], e["st"], s, local_tile, ctx)
			if bool(res.get("handled", false)): return res
	return {"handled": false}
static func on_enter_area(db: Object, area_id: String, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db) or area_id.is_empty(): return {"handled": false}
	for e in _active_entries(db, ctx):
		var s: Dictionary = e["step"]
		if str(s.get("trigger", "")) == "enter_area" and str(s.get("area_id", "")) == area_id:
			return _advance_step(db, e["qd"], e["st"], ctx, _str_lines(s.get("advance_lines", [])), str(s.get("speaker", "")))
	return {"handled": false}
static func try_interact_postcard(db: Object, location_id: String, local_tile: Vector2i, ctx: Dictionary = {}) -> Dictionary:
	if not _db_open(db) or location_id.is_empty(): return {"handled": false}
	var day := maxi(1, int(ctx.get("game_day", 1)))
	for pc in load_postcards():
		if str(pc.get("area_id", pc.get("location_id", ""))) != location_id or not _tile_matches_spot(pc, local_tile): continue
		var eid := str(pc.get("id", "")).strip_edges()
		if eid.is_empty(): continue
		var already := bool(db.call("has_journal_log", eid))
		if not already: db.call("add_journal_log", eid, "postcard", str(pc.get("place_id", ctx.get("place_id", "city:washington-dc"))), day)
		return {"handled": true, "entry_id": eid, "newly_found": not already, "title": str(pc.get("title", "Lost Postcard")), "lines": _str_lines(pc.get("lines", pc.get("text", [])))}
	return {"handled": false}
