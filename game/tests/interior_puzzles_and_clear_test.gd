extends Node

## game/tests/interior_puzzles_and_clear_test.gd — Item 164 (M225 / P7-4 / Decision 123 / F154)
## Covers: Owen Bell field kit, Curator Lin no-kit hint, EmeraldYesNoPrompt Yes/No, outdoor brush/rock &
## indoor rubble clearing + reload persistence, boulders untouched, all 6 DC interiors cleared headlessly
## (Monument via new 1F gate + 2F wind shaft), I10a/I10b on all 95 DC interiors + pre-F154 Monument falsifiers,
## leave-prompt numbers, and 1,000-trial exploration stress batch (seed 202616402).

const MainScript := preload("res://scenes/main.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const CaricatureWalkerGrid := preload("res://world/caricature/caricature_walker_grid.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const AssetDB := preload("res://rom/asset_db.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const InteriorView := preload("res://world/interior/interior_view.gd")
const PokemonScript := preload("res://creatures/pokemon.gd")

const FIELD_OBSTACLE_SCRIPT_PATH := "res://explore/field_obstacle_service.gd"
const INTERIOR_CLEAR_SCRIPT_PATH := "res://explore/interior_clear_service.gd"
const TEST_DB_PATH := "user://test/interior_puzzles_and_clear_test.db"
const TEST_TMP_PATH := "user://test/interior_puzzles_and_clear_test.db.tmp"

const DC_SIX_INTERIORS: Array[String] = [
	"dc:washington-monument", "dc:air-and-space", "dc:library-of-congress",
	"dc:lincoln-memorial", "dc:georgetown-ruins", "dc:woodley-vet",
]

const PRE_F154_MONUMENT_1F_GRID: Array[String] = [
	"##################", "===============U==", "MMMMM#MMMMMM#MMMMM", "MMMMM#MMMMMM#MMMMM",
	"MMMMM###MM###MMMMM", "MMMMM===MM===MMMMM", "MMMMMMMCCCCMMMMMMM", "MMMMMMMCCCCMMMMMMM",
	"MMMMMMMCCCCMMMMMMM", "MMMMMMMCCCCMMMMMMM", "MMMMMMMMMMMMMMMMMM", "MMMMMMMMDDMMMMMMMM",
]

const PRE_F154_MONUMENT_2F_GRID: Array[String] = [
	"##################", "==U============d==", "..................", "...>>>>....>>>>...",
	"..^............v..", "..^.---....---.v..", "..^.-O-....-O-.v..", "..^.---....---.v..",
	"..^............v..", "...<<<<<<<<<<<<...", "..................", "..................",
	"..................",
]

var _listener_events: Array[Dictionary] = []
var _signal_events: Array[Dictionary] = []


func _cleanup(nodes: Array = [], clear_svc: Script = null) -> void:
	if clear_svc != null: clear_svc.call("clear_capstone_listeners")
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null: n.get_parent().remove_child(n)
			n.free()
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _fail(msg: String, nodes: Array = [], clear_svc: Script = null) -> bool:
	push_error(msg)
	_cleanup(nodes, clear_svc)
	return false


func _on_capstone_listener(payload: Dictionary) -> void:
	_listener_events.append(payload.duplicate(true))


func _on_capstone_signal(interior_id: String, stamp_id: int, newly_cleared: bool) -> void:
	_signal_events.append({"interior_id": interior_id, "stamp_id": stamp_id, "newly_cleared": newly_cleared})


func _send_key(ctrl: Control, kc: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = true; ev.echo = false
	ctrl._unhandled_input(ev)


func _step_walker(walker: PlayerWalker, dir: Vector2i) -> void:
	var f := PlayerWalker.dir_vec_to_facing(dir)
	if walker.facing != f: walker.place_at(walker.grid_pos, f, false)
	walker.step_simulation(0.01, dir, false)
	walker.step_simulation(PlayerWalker.walk_step_duration(), Vector2i.ZERO, false)


func _finish_slide(walker: PlayerWalker) -> void:
	var guard := 0
	while walker.is_moving() and guard < 200:
		walker.step_simulation(0.05, Vector2i.ZERO, false); guard += 1


func _walk_steps(iv: InteriorView, steps: Array) -> void:
	for st in steps:
		var w := iv.get_player_walker()
		if w == null: return
		w.live_input_enabled = false
		_step_walker(w, st as Vector2i)
		w = iv.get_player_walker()
		if w != null: w.live_input_enabled = false; _finish_slide(w)


func _walk_indoor_bfs(iv: InteriorView, target: Vector2i) -> bool:
	var w := iv.get_player_walker()
	if w == null: return false
	w.live_input_enabled = false
	var start := w.grid_pos
	if start == target: return true
	var fsize := iv.get_floor_size()
	var fd: Dictionary = iv._compiled["floors"][iv.get_floor_index()]
	var avoid_tr := {}
	for trk in ["stairs", "warps"]:
		for tr_v in (fd.get(trk, []) as Array):
			if tr_v is Dictionary:
				var ta: Variant = InteriorMap._parse_vec2i((tr_v as Dictionary).get("at", null))
				if ta is Vector2i and (ta as Vector2i) != target: avoid_tr[ta as Vector2i] = true
	var queue: Array[Vector2i] = [start]
	var prev: Dictionary = {start: start}
	var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var head := 0; var found := false
	while head < queue.size():
		var cur := queue[head]; head += 1
		if cur == target: found = true; break
		for dv in dirs:
			var np := cur + dv
			if np.x < 0 or np.x >= fsize.x or np.y < 0 or np.y >= fsize.y or prev.has(np) or avoid_tr.has(np): continue
			if iv.is_tile_passable_for_walker(np.x, np.y): prev[np] = cur; queue.append(np)
	if not found: return false
	var path: Array[Vector2i] = []
	var c := target
	while c != start: path.append(c); c = prev[c] as Vector2i
	path.reverse()
	var prev_p := start
	for p in path: _step_walker(w, p - prev_p); _finish_slide(w); prev_p = p
	return iv.get_player_walker().grid_pos == target


func _open_all_dc_hoods() -> void:
	NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")
	var now := int(Time.get_unix_time_from_system())
	for h in ["national-mall", "tidal-basin", "dupont-circle", "capitol-hill", "union-station", "georgetown", "woodley-park", "lincoln-memorial"]:
		DB.upsert_neighbourhood_state("hood:washington-dc:" + h, "city:washington-dc", 2, "pick", now)


func _open_interior(iid: String, fl: int = 0) -> InteriorView:
	var iv := InteriorView.new()
	add_child(iv)
	iv.load_interior(iid, fl, AssetDB.DEFAULT_CACHE_DIR, true)
	iv.enable_walking(Vector2i(-1, -1), "N", {}, null, DB)
	iv.get_player_walker().live_input_enabled = false
	return iv


func _drop_interior(iv: InteriorView) -> void:
	if iv != null and is_instance_valid(iv):
		if iv.get_parent() != null: iv.get_parent().remove_child(iv)
		iv.free()


func _run_i10_checks() -> bool:
	var famous_seen := 0; var house_seen := 0
	for ipath in InteriorMap.list_all_dc_interior_paths():
		var doc := InteriorMap.load_json(ipath); var iid := str(doc.get("id", ""))
		var res := InteriorCheck.check(InteriorMap.compile(doc))
		if not res.has("i10a_ok") or not res.has("i10b_ok"):
			push_error("FAIL [I10]: InteriorCheck missing i10a_ok/i10b_ok on %s" % iid); return false
		var summary := InteriorCheck.format_summary(res)
		if not bool(res.get("ok", false)) or not bool(res["i10a_ok"]) or not bool(res["i10b_ok"]) or not summary.contains("I10=PASS"):
			push_error("FAIL [I10]: %s failed: %s" % [iid, summary]); return false
		if ipath.contains("/houses/"): house_seen += 1
		else: famous_seen += 1
	if famous_seen != 7 or house_seen != 88:
		push_error("FAIL [I10]: expected 7+88 DC interiors, got %d+%d" % [famous_seen, house_seen]); return false

	var wm_orig := InteriorMap.load_json(InteriorMap.resolve_interior_path("dc:washington-monument"))
	var old_both: Dictionary = wm_orig.duplicate(true)
	(old_both["floors"][0] as Dictionary)["grid"] = PRE_F154_MONUMENT_1F_GRID.duplicate()
	(old_both["floors"][1] as Dictionary)["grid"] = PRE_F154_MONUMENT_2F_GRID.duplicate()
	var res_both := InteriorCheck.check(InteriorMap.compile(old_both))
	if bool(res_both.get("ok", true)) or bool(res_both["i10a_ok"]) or bool(res_both["i10b_ok"]) or not InteriorCheck.format_summary(res_both).contains("I10=FAIL(I10a,I10b)"):
		push_error("FAIL [I10 falsifier both]: %s" % InteriorCheck.format_summary(res_both)); return false

	var old_1f: Dictionary = wm_orig.duplicate(true)
	(old_1f["floors"][0] as Dictionary)["grid"] = PRE_F154_MONUMENT_1F_GRID.duplicate()
	var res_1f := InteriorCheck.check(InteriorMap.compile(old_1f))
	if bool(res_1f["i10a_ok"]) or not bool(res_1f["i10b_ok"]):
		push_error("FAIL [I10 falsifier 1F]: %s" % InteriorCheck.format_summary(res_1f)); return false

	var old_2f: Dictionary = wm_orig.duplicate(true)
	(old_2f["floors"][1] as Dictionary)["grid"] = PRE_F154_MONUMENT_2F_GRID.duplicate()
	var res_2f := InteriorCheck.check(InteriorMap.compile(old_2f))
	if not bool(res_2f["i10a_ok"]) or bool(res_2f["i10b_ok"]):
		push_error("FAIL [I10 falsifier 2F]: %s" % InteriorCheck.format_summary(res_2f)); return false

	print("[ITEM164_I10] 7_signature=PASS 88_houses=PASS falsifier_old_monument=FAIL(I10a,I10b)")
	return true


func _run_leave_prompt_checks(clear_svc: Script) -> bool:
	var exp_walk := {"dc:washington-monument": 2, "dc:air-and-space": 2, "dc:library-of-congress": 6, "dc:lincoln-memorial": 5, "dc:georgetown-ruins": 10, "dc:woodley-vet": 11, "dc:camp-workshop": 0}
	var exp_bike := {"dc:washington-monument": 1, "dc:air-and-space": 1, "dc:library-of-congress": 3, "dc:lincoln-memorial": 3, "dc:georgetown-ruins": 5, "dc:woodley-vet": 6, "dc:camp-workshop": 0}
	var sample_party := [{"current_hp": 50, "max_hp": 100}, {"current_hp": 100, "max_hp": 100}, {"current_hp": 0, "max_hp": 80}]
	var bike_q := int(DB.get_inventory_qty(427, 8))
	if bike_q > 0: DB.consume_inventory_item(427, bike_q, 8)
	for iid in exp_walk.keys():
		var d: Dictionary = clear_svc.call("compute_leave_prompt_data", DB, iid, 1120, "", "", AssetDB.DEFAULT_CACHE_DIR, Callable(), sample_party)
		if bool(d["has_bicycle"]) or int(d["minutes_to_camp"]) != int(exp_walk[iid]) or int(d["minutes_to_home"]) != int(exp_walk[iid]) or int(d["party_able_count"]) != 2 or int(d["party_avg_hp_pct"]) != 50 or int(d["party_total_hp_pct"]) != 54:
			push_error("FAIL [leave walk] %s: %s" % [iid, str(d)]); return false
	var gt_red: Dictionary = clear_svc.call("compute_leave_prompt_data", DB, "dc:georgetown-ruins", 1132, "", "", AssetDB.DEFAULT_CACHE_DIR, Callable(), sample_party)
	var gt_grn: Dictionary = clear_svc.call("compute_leave_prompt_data", DB, "dc:georgetown-ruins", 1120, "", "", AssetDB.DEFAULT_CACHE_DIR, Callable(), sample_party)
	if int(gt_red["daylight_minutes_left"]) != 8 or str(gt_red["daylight_tag"]) != "red" or int(gt_grn["daylight_minutes_left"]) != 20 or str(gt_grn["daylight_tag"]) != "green":
		push_error("FAIL [leave daylight]: red=%s green=%s" % [str(gt_red), str(gt_grn)]); return false
	DB.add_inventory_item(8, 427, 1)
	for iid in exp_bike.keys():
		var d2: Dictionary = clear_svc.call("compute_leave_prompt_data", DB, iid, 1132, "", "", AssetDB.DEFAULT_CACHE_DIR, Callable(), sample_party)
		if not bool(d2["has_bicycle"]) or int(d2["minutes_to_camp"]) != int(exp_bike[iid]) or int(d2["minutes_to_home"]) != int(exp_bike[iid]):
			push_error("FAIL [leave bike] %s: %s" % [iid, str(d2)]); return false
	var gt_amb: Dictionary = clear_svc.call("compute_leave_prompt_data", DB, "dc:georgetown-ruins", 1132, "", "", AssetDB.DEFAULT_CACHE_DIR, Callable(), sample_party)
	if str(gt_amb["daylight_tag"]) != "amber":
		push_error("FAIL [leave bike amber]: %s" % str(gt_amb)); return false

	# Real DB.get_party() PokemonInstance check
	var sp_lookup := func(_dex: int) -> Dictionary: return {"base_stats": {"hp": 80, "atk": 60, "def": 60, "spa": 60, "spd": 60, "spe": 60}}
	for pair in [["item164_mon_1", 70, 0], ["item164_mon_2", 0, 1]]:
		var m: RefCounted = PokemonScript.new()
		m.uid = str(pair[0]); m.dex = 25; m.level = 50; m.ivs = [0, 0, 0, 0, 0, 0] as Array[int]; m.evs = [0, 0, 0, 0, 0, 0] as Array[int]; m.current_hp = int(pair[1])
		DB.save_pokemon_instance(m); DB.set_party_slot(int(pair[2]), m.uid)
	var rp: Dictionary = clear_svc.call("compute_leave_prompt_data", DB, "dc:washington-monument", 720, "", "", AssetDB.DEFAULT_CACHE_DIR, sp_lookup)
	DB.clear_party_slot(0); DB.clear_party_slot(1); DB.delete_pokemon_instance("item164_mon_1"); DB.delete_pokemon_instance("item164_mon_2"); DB.consume_inventory_item(427, 1, 8)
	if int(rp["party_size"]) != 2 or int(rp["party_able_count"]) != 1 or int(rp["party_avg_hp_pct"]) != 25 or int(rp["party_total_hp_pct"]) != 25:
		push_error("FAIL [leave real DB party]: %s" % str(rp)); return false
	return true


func _run_exploration_stress_batch(obs_svc: Script, clear_svc: Script) -> bool:
	var rng := RandomNumberGenerator.new(); rng.seed = 202616402
	var out_t := [
		["hood:washington-dc:national-mall", Vector2i(54, 43), TileSynth2.TILE_CUT_TREE],
		["hood:washington-dc:national-mall", Vector2i(140, 89), TileSynth2.TILE_SMASH_ROCK],
		["hood:washington-dc:national-mall", Vector2i(141, 60), TileSynth2.TILE_BOULDER],
		["hood:washington-dc:georgetown", Vector2i(50, 82), TileSynth2.TILE_CUT_TREE],
		["hood:washington-dc:georgetown", Vector2i(115, 87), TileSynth2.TILE_SMASH_ROCK],
		["hood:washington-dc:georgetown", Vector2i(9, 29), TileSynth2.TILE_BOULDER],
		["hood:washington-dc:woodley-park", Vector2i(21, 66), TileSynth2.TILE_CUT_TREE],
		["hood:washington-dc:woodley-park", Vector2i(15, 92), TileSynth2.TILE_SMASH_ROCK],
		["hood:washington-dc:woodley-park", Vector2i(104, 42), TileSynth2.TILE_BOULDER],
	]
	var in_t := [
		["dc:air-and-space", "1F", Vector2i(6, 7), 115], ["dc:georgetown-ruins", "1F", Vector2i(14, 7), 115],
		["dc:lincoln-memorial", "B1", Vector2i(12, 10), 115], ["dc:washington-monument", "2F", Vector2i(8, 3), 114],
		["dc:lincoln-memorial", "B1", Vector2i(7, 9), 114],
	]
	var comp_six := {}; var meta_six := {}
	for iid in DC_SIX_INTERIORS:
		comp_six[iid] = InteriorMap.compile(InteriorMap.load_json(InteriorMap.resolve_interior_path(iid)))
		meta_six[iid] = clear_svc.call("get_interior_meta", iid)
	var vl0 := int((DB.query_rows("SELECT COUNT(*) AS c FROM visit_log;") as Array)[0].get("c", 0))
	var mc0 := int((DB.query_rows("SELECT COUNT(*) AS c FROM map_cell;") as Array)[0].get("c", 0))
	var digest: int = 2166136261

	for trial in range(1000):
		DB.begin_transaction()
		for tbl in ["key_item_flag", "opened_gate", "cleared_interior", "inventory_item"]:
			DB.execute_query("DELETE FROM " + tbl + ";")
		var has_kit := rng.randi_range(0, 4) > 0
		if has_kit:
			var g1: Dictionary = obs_svc.call("handle_npc_talk", DB, "dc:camp-workshop", "npc_camp_owen_bell", 1 + (trial % 7))
			var g2: Dictionary = obs_svc.call("handle_npc_talk", DB, "dc:camp-workshop", "npc_camp_owen_bell", 1 + (trial % 7))
			if not bool(g1["granted_field_kit"]) or bool(g2["override"]):
				DB.rollback_transaction(); push_error("FAIL [batch %d]: Owen Bell" % trial); return false
		var lin: Dictionary = obs_svc.call("handle_npc_talk", DB, "dc:air-and-space", "npc_telemetry_curator", 1)
		if bool(lin["override"]) == has_kit:
			DB.rollback_transaction(); push_error("FAIL [batch %d]: Curator Lin" % trial); return false
		for _k in range(3):
			var ot: Array = out_t[rng.randi_range(0, out_t.size() - 1)]
			var ev: Dictionary = obs_svc.call("evaluate_outdoor_interact", DB, str(ot[0]), ot[1], int(ot[2]))
			if int(ot[2]) == TileSynth2.TILE_BOULDER:
				if str(ev["action"]) != "dialogue" or bool((obs_svc.call("clear_outdoor_obstacle", DB, str(ot[0]), ot[1], int(ot[2])) as Dictionary)["ok"]):
					DB.rollback_transaction(); push_error("FAIL [batch %d]: outdoor boulder" % trial); return false
			elif has_kit and str(ev["action"]) == "prompt" and rng.randi_range(0, 1) == 1:
				var cl: Dictionary = obs_svc.call("clear_outdoor_obstacle", DB, str(ot[0]), ot[1], int(ot[2]))
				if not bool(cl["ok"]) or not bool(obs_svc.call("is_outdoor_obstacle_cleared", DB, str(ot[0]), ot[1])):
					DB.rollback_transaction(); push_error("FAIL [batch %d]: outdoor clear" % trial); return false
		for _r in range(2):
			var ir: Array = in_t[rng.randi_range(0, in_t.size() - 1)]
			var ev_i: Dictionary = obs_svc.call("evaluate_indoor_stamp_interact", DB, str(ir[0]), str(ir[1]), ir[2], int(ir[3]))
			if int(ir[3]) == 114:
				if str(ev_i["action"]) != "dialogue":
					DB.rollback_transaction(); push_error("FAIL [batch %d]: indoor boulder" % trial); return false
			elif has_kit and str(ev_i["action"]) == "prompt" and rng.randi_range(0, 1) == 1:
				var cl_i: Dictionary = obs_svc.call("clear_indoor_rubble", DB, str(ir[0]), str(ir[1]), ir[2], int(ir[3]))
				if not bool(cl_i["ok"]) or not bool(obs_svc.call("is_indoor_rubble_cleared", DB, str(ir[0]), str(ir[1]), ir[2])):
					DB.rollback_transaction(); push_error("FAIL [batch %d]: indoor clear" % trial); return false
		var ci := DC_SIX_INTERIORS[rng.randi_range(0, DC_SIX_INTERIORS.size() - 1)]
		var md: Dictionary = meta_six[ci]; var cd: Dictionary = comp_six[ci]
		var pre: Dictionary = clear_svc.call("on_capstone_inspected", DB, ci, str(md["capstone_floor"]), int(md["capstone_stamp_id"]), 1, {}, cd)
		if bool(pre["cleared"]):
			DB.rollback_transaction(); push_error("FAIL [batch %d]: closed gate clear %s" % [trial, ci]); return false
		var og := {}
		for g in (clear_svc.call("required_gate_ids", ci, cd) as Array):
			DB.mark_gate_opened(ci, str(g)); og[str(g)] = true
		var post: Dictionary = clear_svc.call("on_capstone_inspected", DB, ci, str(md["capstone_floor"]), int(md["capstone_stamp_id"]), 1 + (trial % 10), og, cd)
		if not bool(post["newly_cleared"]) or not DB.is_interior_cleared(ci):
			DB.rollback_transaction(); push_error("FAIL [batch %d]: softlock %s" % [trial, ci]); return false
		if rng.randi_range(0, 1) == 1: DB.add_inventory_item(8, 427, 1)
		var lp: Dictionary = clear_svc.call("compute_leave_prompt_data", DB, ci, rng.randi_range(360, 1380), "", "", AssetDB.DEFAULT_CACHE_DIR, Callable(), [{"current_hp": rng.randi_range(0, 100), "max_hp": 100}, {"current_hp": rng.randi_range(0, 120), "max_hp": 120}])
		if int(lp["minutes_to_camp"]) < 0 or int(lp["minutes_to_home"]) != int(lp["minutes_to_camp"]) or int(lp["party_avg_hp_pct"]) < 0 or int(lp["party_avg_hp_pct"]) > 100:
			DB.rollback_transaction(); push_error("FAIL [batch %d]: leave prompt %s" % [trial, str(lp)]); return false
		for inv_v in DB.get_all_inventory():
			var qv := int((inv_v as Dictionary).get("qty", -1))
			if qv < 0 or qv > 999: DB.rollback_transaction(); push_error("FAIL [batch %d]: qty %d" % [trial, qv]); return false
		digest = int(((digest ^ (trial + int(lp["minutes_to_camp"]) * 31 + int(lp["party_avg_hp_pct"]) * 7 + (1 if has_kit else 0))) * 16777619) & 0x7FFFFFFF)
		DB.rollback_transaction()

	var vl1 := int((DB.query_rows("SELECT COUNT(*) AS c FROM visit_log;") as Array)[0].get("c", 0))
	var mc1 := int((DB.query_rows("SELECT COUNT(*) AS c FROM map_cell;") as Array)[0].get("c", 0))
	if vl0 != vl1 or mc0 != mc1:
		push_error("FAIL [batch GI1]: visit_log/map_cell mutated"); return false
	print("[ITEM164_EXPLORE_BATCH] trials=1000/1000 seed=202616402 crashes=0 softlocks=0 gi1_ok=true digest=%d" % digest)
	return true


func _walk_and_clear_interior(iid: String, stair_tile: Variant, sw_stand: Vector2i, sw_face: String, cap_stand: Vector2i, cap_face: String, expect_fl: int) -> bool:
	var iv := _open_interior(iid, 0)
	if stair_tile is Vector2i:
		if not _walk_indoor_bfs(iv, stair_tile as Vector2i): _drop_interior(iv); return false
		_walk_steps(iv, [Vector2i(0, -1)])
		if iv.get_floor_index() != expect_fl: _drop_interior(iv); return false
	if not _walk_indoor_bfs(iv, sw_stand): _drop_interior(iv); return false
	iv.get_player_walker().place_at(sw_stand, sw_face, false)
	iv.trigger_interact_for_walker()
	if not _walk_indoor_bfs(iv, cap_stand): _drop_interior(iv); return false
	iv.get_player_walker().place_at(cap_stand, cap_face, false)
	iv.trigger_interact_for_walker()
	var cap_lines: Array = iv.get_dialogue_box().get_all_lines() as Array
	var cap_sz_ok: bool = cap_lines.size() == 2 or (iid == "dc:library-of-congress" and cap_lines.size() >= 2 and str(DB.get_quest_state("dc_truth_long_summer").get("status", "")) == "active")
	var ok: bool = DB.is_interior_cleared(iid) and cap_sz_ok
	iv.get_dialogue_box().close()
	_drop_interior(iv)
	return ok


func run_test() -> bool:
	var i10_ok := _run_i10_checks()
	if not ResourceLoader.exists(FIELD_OBSTACLE_SCRIPT_PATH) or not ResourceLoader.exists(INTERIOR_CLEAR_SCRIPT_PATH):
		push_error("FAIL [Item 164]: Missing FieldObstacleService or InteriorClearService (i10_ok=%s)" % str(i10_ok))
		return false
	if not i10_ok: return false
	var obs_svc := load(FIELD_OBSTACLE_SCRIPT_PATH) as Script
	var clear_svc := load(INTERIOR_CLEAR_SCRIPT_PATH) as Script
	if obs_svc == null or clear_svc == null:
		push_error("FAIL [Item 164]: Failed to load services"); return false

	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe(): push_error("FAIL: DB.assert_test_safe"); return false
	_cleanup([], clear_svc)
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH); DB.init_db(); _open_all_dc_hoods()

	var main_node: Node2D = MainScript.new()
	var mv: Node = main_node.distort_to_place("city:washington-dc", true, self)
	if mv == null: return _fail("FAIL: distort_to_place", [main_node], clear_svc)
	var walker: PlayerWalker = mv.get_player_walker(); walker.live_input_enabled = false
	var grid: CaricatureWalkerGrid = mv.get_walker_grid()
	var mall := "hood:washington-dc:national-mall"

	# 1. Pre-kit: outdoor brush/rock, Curator Lin hint, Air & Space rubble solid
	mv.place_player_in_area(mall, Vector2i(54, 44), "N")
	mv.trigger_interact_for_walker()
	var dlg_m: Control = mv.get_dialogue_box()
	if dlg_m == null or dlg_m.current_text() != str(obs_svc.get("MSG_BRUSH_NO_KIT")) or grid.is_local_tile_walkable(mall, 54, 43):
		return _fail("FAIL [no-kit brush]", [mv, main_node], clear_svc)
	dlg_m.advance_or_close()
	mv.place_player_in_area(mall, Vector2i(139, 89), "E"); mv.trigger_interact_for_walker()
	if dlg_m.current_text() != str(obs_svc.get("MSG_ROCK_NO_KIT")):
		return _fail("FAIL [no-kit rock]", [mv, main_node], clear_svc)
	dlg_m.advance_or_close()

	var iv_as := _open_interior("dc:air-and-space", 0)
	iv_as.get_player_walker().place_at(Vector2i(9, 11), "N", false); iv_as.trigger_interact_for_walker()
	var lin_p: Array = iv_as.get_dialogue_box().get_all_lines()
	if lin_p.size() < 2 or not str(lin_p[1]).contains("Owen Bell") or not str(lin_p[1]).contains("field kit"):
		return _fail("FAIL [Curator Lin no-kit]: %s" % str(lin_p), [iv_as, mv, main_node], clear_svc)
	iv_as.get_dialogue_box().close()
	iv_as.get_player_walker().place_at(Vector2i(7, 7), "W", false); iv_as.trigger_interact_for_walker()
	if iv_as.get_dialogue_box().current_text() != str(obs_svc.get("MSG_ROCK_NO_KIT")) or iv_as.is_tile_passable_for_walker(6, 7):
		return _fail("FAIL [no-kit indoor rubble]", [iv_as, mv, main_node], clear_svc)
	iv_as.get_dialogue_box().close(); _drop_interior(iv_as)

	# 2. Owen Bell grants field_kit once & falls through on repeat talk
	var iv_cw := _open_interior("dc:camp-workshop", 0)
	iv_cw.get_player_walker().place_at(Vector2i(6, 6), "E", false); iv_cw.trigger_interact_for_walker()
	var gp: Array = iv_cw.get_dialogue_box().get_all_lines()
	if not DB.has_key_item_flag("field_kit") or gp.size() != 3 or str(gp[1]) != "You received the Field Kit!":
		return _fail("FAIL [Owen Bell grant]: %s" % str(gp), [iv_cw, mv, main_node], clear_svc)
	iv_cw.get_dialogue_box().close(); iv_cw.trigger_interact_for_walker()
	var rep_lines: Array = iv_cw.get_dialogue_box().get_all_lines()
	var rep_ok: bool = not rep_lines.is_empty() and not rep_lines.has("You received the Field Kit!") and (str(rep_lines[0]).contains("Waypost lamp") or str(DB.get_quest_state("dc_key_bicycle").get("status", "")) == "active")
	if not rep_ok:
		return _fail("FAIL [Owen Bell repeat]", [iv_cw, mv, main_node], clear_svc)
	iv_cw.get_dialogue_box().close(); _drop_interior(iv_cw)

	# 3. Outdoor prompt NO & YES (brush 25, rock 26), visual path mask=5, boulder refusal (27), reload persistence
	if not mv.has_method("get_field_kit_prompt"):
		return _fail("FAIL [map_view]: missing get_field_kit_prompt", [mv, main_node], clear_svc)
	mv.place_player_in_area(mall, Vector2i(54, 44), "N"); mv.trigger_interact_for_walker()
	var fk_pr: Control = mv.call("get_field_kit_prompt")
	if fk_pr == null or not bool(fk_pr.call("is_open")) or str(fk_pr.call("get_prompt_text")) != "Use the field kit?" or walker.input_enabled:
		return _fail("FAIL [brush prompt open]", [mv, main_node], clear_svc)
	_send_key(fk_pr, KEY_DOWN); _send_key(fk_pr, KEY_ENTER) # NO
	if bool(fk_pr.call("is_open")) or not walker.input_enabled or DB.is_gate_opened(mall, "clear:54,43") or grid.is_local_tile_walkable(mall, 54, 43):
		return _fail("FAIL [brush prompt NO]", [mv, main_node], clear_svc)
	var brush_g := CaricatureWalkerGrid.local_to_global(mv._caricature_compiled_by_area[mall] as Dictionary, 54, 43)
	var brush_cell := CaricatureWalkerGrid.global_tile_to_cell(brush_g.x, brush_g.y)
	mv._render_cell(brush_cell.x, brush_cell.y)
	mv.trigger_interact_for_walker(); _send_key(fk_pr, KEY_ENTER) # YES
	var exp_path: Vector2i = mv.get_atlas_coords(TileSynth2.TILE_PATH, 0, 5)
	var rst_b: Vector2i = mv._global_to_render_tile(brush_g)
	var got_b: Vector2i = mv._world_cleared.get_cell_atlas_coords(rst_b) if mv._world_cleared.get_cell_source_id(rst_b) != -1 else mv._world_known.get_cell_atlas_coords(rst_b)
	if not DB.is_gate_opened(mall, "clear:54,43") or not grid.is_local_tile_walkable(mall, 54, 43) or got_b != exp_path:
		return _fail("FAIL [brush YES visual]: got=%s exp=%s" % [str(got_b), str(exp_path)], [mv, main_node], clear_svc)
	_step_walker(walker, Vector2i(0, -1))
	if walker.grid_pos != brush_g: return _fail("FAIL [brush walk]", [mv, main_node], clear_svc)

	mv.place_player_in_area(mall, Vector2i(139, 89), "E"); mv.trigger_interact_for_walker(); _send_key(fk_pr, KEY_ENTER)
	if not DB.is_gate_opened(mall, "clear:140,89") or not grid.is_local_tile_walkable(mall, 140, 89):
		return _fail("FAIL [rock YES]", [mv, main_node], clear_svc)
	_step_walker(walker, Vector2i(1, 0))
	if walker.grid_pos != CaricatureWalkerGrid.local_to_global(mv._caricature_compiled_by_area[mall] as Dictionary, 140, 89):
		return _fail("FAIL [rock walk]", [mv, main_node], clear_svc)

	mv.place_player_in_area(mall, Vector2i(141, 59), "S"); mv.trigger_interact_for_walker()
	if bool(fk_pr.call("is_open")) or dlg_m.current_text() != str(obs_svc.get("MSG_BOULDER")) or DB.is_gate_opened(mall, "clear:141,60"):
		return _fail("FAIL [outdoor boulder with kit]", [mv, main_node], clear_svc)
	dlg_m.advance_or_close()
	var g_ns: Vector2i = obs_svc.call("resolve_cleared_outdoor_terrain", TileSynth2.TILE_PATH, TileSynth2.TILE_TREE, TileSynth2.TILE_PATH, TileSynth2.TILE_TREE)
	var g_fb: Vector2i = obs_svc.call("resolve_cleared_outdoor_terrain", TileSynth2.TILE_WALL, TileSynth2.TILE_WALL, TileSynth2.TILE_WALL, TileSynth2.TILE_WALL)
	if g_ns != Vector2i(TileSynth2.TILE_PATH, 5) or g_fb.x != TileSynth2.TILE_GRASS:
		return _fail("FAIL [terrain helper]", [mv, main_node], clear_svc)

	# Reload MapView + DB: verify outdoor cleared brush/rock persist visually & physically
	remove_child(mv); mv.free(); main_node.free(); DB.close()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH); DB.init_db()
	main_node = MainScript.new(); mv = main_node.distort_to_place("city:washington-dc", true, self)
	walker = mv.get_player_walker(); walker.live_input_enabled = false; grid = mv.get_walker_grid()
	mv.place_player_in_area(mall, Vector2i(54, 44), "N"); mv._render_cell(brush_cell.x, brush_cell.y)
	var rst_b2: Vector2i = mv._global_to_render_tile(brush_g)
	var got_b2: Vector2i = mv._world_cleared.get_cell_atlas_coords(rst_b2) if mv._world_cleared.get_cell_source_id(rst_b2) != -1 else mv._world_known.get_cell_atlas_coords(rst_b2)
	if not DB.has_key_item_flag("field_kit") or not grid.is_local_tile_walkable(mall, 54, 43) or not grid.is_local_tile_walkable(mall, 140, 89) or grid.is_local_tile_walkable(mall, 141, 60) or got_b2 != exp_path:
		return _fail("FAIL [outdoor reload]: got=%s" % str(got_b2), [mv, main_node], clear_svc)

	# 4. All 6 DC interiors cleared headlessly + indoor rubble/boulders + listener & signal hooks
	_listener_events.clear(); _signal_events.clear()
	clear_svc.call("register_capstone_listener", Callable(self, "_on_capstone_listener"))

	# 4a. Washington Monument: closed-gate refusal on 3F, boulder refusal on 2F, then FULL walk 1F gate -> 2F wind -> 3F clear!
	var iv_wm := _open_interior("dc:washington-monument", 2)
	if iv_wm.has_signal("interior_capstone_activated"): iv_wm.connect("interior_capstone_activated", Callable(self, "_on_capstone_signal"))
	iv_wm.get_player_walker().place_at(Vector2i(8, 2), "N", false); iv_wm.trigger_interact_for_walker()
	if DB.is_interior_cleared("dc:washington-monument") or iv_wm.get_dialogue_box().get_all_lines().size() != 1:
		return _fail("FAIL [Monument closed-gate]", [iv_wm, mv, main_node], clear_svc)
	iv_wm.get_dialogue_box().close()
	iv_wm.load_interior("dc:washington-monument", 1, AssetDB.DEFAULT_CACHE_DIR, true)
	iv_wm.enable_walking(Vector2i(-1, -1), "N", {}, null, DB); iv_wm.get_player_walker().live_input_enabled = false
	iv_wm.get_player_walker().place_at(Vector2i(7, 3), "E", false); iv_wm.trigger_interact_for_walker()
	if iv_wm.get_dialogue_box().current_text() != str(obs_svc.get("MSG_BOULDER")) or iv_wm.is_tile_passable_for_walker(8, 3):
		return _fail("FAIL [Monument 2F boulder]", [iv_wm, mv, main_node], clear_svc)
	iv_wm.get_dialogue_box().close()
	iv_wm.load_interior("dc:washington-monument", 0, AssetDB.DEFAULT_CACHE_DIR, true)
	iv_wm.enable_walking(Vector2i(-1, -1), "N", {}, null, DB); iv_wm.get_player_walker().live_input_enabled = false
	if _walk_indoor_bfs(iv_wm, Vector2i(15, 2)): return _fail("FAIL [Monument 1F F154 bypass]", [iv_wm, mv, main_node], clear_svc)
	if not _walk_indoor_bfs(iv_wm, Vector2i(3, 8)): return _fail("FAIL [Monument 1F switch walk]", [iv_wm, mv, main_node], clear_svc)
	iv_wm.get_player_walker().place_at(Vector2i(3, 8), "N", false); iv_wm.trigger_interact_for_walker()
	if not _walk_indoor_bfs(iv_wm, Vector2i(15, 2)): return _fail("FAIL [Monument 1F stair walk]", [iv_wm, mv, main_node], clear_svc)
	_walk_steps(iv_wm, [Vector2i(0, -1)])
	if iv_wm.get_floor_index() != 1 or iv_wm.get_player_walker().grid_pos != Vector2i(15, 2) or iv_wm.is_tile_passable_for_walker(8, 2) or iv_wm.is_tile_passable_for_walker(0, 6):
		return _fail("FAIL [Monument 2F arrival/railing]", [iv_wm, mv, main_node], clear_svc)
	_walk_steps(iv_wm, [Vector2i(0, 1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, -1), Vector2i(0, -1)])
	if iv_wm.get_floor_index() != 2 or iv_wm.get_player_walker().grid_pos != Vector2i(2, 2) or not _walk_indoor_bfs(iv_wm, Vector2i(8, 2)):
		return _fail("FAIL [Monument 2F wind -> 3F]", [iv_wm, mv, main_node], clear_svc)
	iv_wm.get_player_walker().place_at(Vector2i(8, 2), "N", false); iv_wm.trigger_interact_for_walker()
	var wml: Array = iv_wm.get_dialogue_box().get_all_lines()
	if not DB.is_interior_cleared("dc:washington-monument") or wml.size() != 2 or not str(wml[1]).contains("Washington Monument"):
		return _fail("FAIL [Monument 3F clear]: %s" % str(wml), [iv_wm, mv, main_node], clear_svc)
	iv_wm.get_dialogue_box().close(); iv_wm.trigger_interact_for_walker()
	if iv_wm.get_dialogue_box().get_all_lines().size() != 1:
		return _fail("FAIL [Monument 3F repeat]", [iv_wm, mv, main_node], clear_svc)
	iv_wm.get_dialogue_box().close(); _drop_interior(iv_wm)

	# 4b. Air & Space: rubble ESC cancel, ENTER clear -> lever -> console -> DB reload persistence
	iv_as = _open_interior("dc:air-and-space", 0)
	if iv_as.has_signal("interior_capstone_activated"): iv_as.connect("interior_capstone_activated", Callable(self, "_on_capstone_signal"))
	if not _walk_indoor_bfs(iv_as, Vector2i(7, 7)): return _fail("FAIL [AirSpace walk rubble]", [iv_as, mv, main_node], clear_svc)
	iv_as.get_player_walker().place_at(Vector2i(7, 7), "W", false); iv_as.trigger_interact_for_walker()
	var fk_in: Control = iv_as.call("get_field_kit_prompt")
	if fk_in == null or not bool(fk_in.call("is_open")): return _fail("FAIL [AirSpace prompt]", [iv_as, mv, main_node], clear_svc)
	_send_key(fk_in, KEY_ESCAPE)
	if iv_as.is_tile_passable_for_walker(6, 7) or DB.is_gate_opened("dc:air-and-space", "clear:1F:6,7"):
		return _fail("FAIL [AirSpace cancel]", [iv_as, mv, main_node], clear_svc)
	iv_as.trigger_interact_for_walker(); _send_key(fk_in, KEY_ENTER)
	if not iv_as.is_tile_passable_for_walker(6, 7) or not DB.is_gate_opened("dc:air-and-space", "clear:1F:6,7") or (iv_as._rubble_sprites_by_pos.has(Vector2i(6, 7)) and (iv_as._rubble_sprites_by_pos[Vector2i(6, 7)] as Sprite2D).visible):
		return _fail("FAIL [AirSpace clear rubble]", [iv_as, mv, main_node], clear_svc)
	if not _walk_indoor_bfs(iv_as, Vector2i(4, 9)): return _fail("FAIL [AirSpace walk lever]", [iv_as, mv, main_node], clear_svc)
	iv_as.get_player_walker().place_at(Vector2i(4, 9), "N", false); iv_as.trigger_interact_for_walker()
	if not _walk_indoor_bfs(iv_as, Vector2i(16, 8)): return _fail("FAIL [AirSpace walk console]", [iv_as, mv, main_node], clear_svc)
	iv_as.get_player_walker().place_at(Vector2i(16, 8), "E", false); iv_as.trigger_interact_for_walker()
	if not DB.is_interior_cleared("dc:air-and-space") or iv_as.get_dialogue_box().get_all_lines().size() != 2:
		return _fail("FAIL [AirSpace clear]", [iv_as, mv, main_node], clear_svc)
	iv_as.get_dialogue_box().close(); _drop_interior(iv_as)
	DB.close(); DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH); DB.init_db()
	iv_as = _open_interior("dc:air-and-space", 0)
	if not iv_as.is_tile_passable_for_walker(6, 7) or (iv_as._rubble_sprites_by_pos.has(Vector2i(6, 7)) and (iv_as._rubble_sprites_by_pos[Vector2i(6, 7)] as Sprite2D).visible):
		return _fail("FAIL [AirSpace rubble reload]", [iv_as, mv, main_node], clear_svc)
	_drop_interior(iv_as)

	# 4c–4f. Library of Congress, Lincoln Memorial (+B1 boulder refusal), Georgetown Ruins (+rubble), Woodley Vet
	if not _walk_and_clear_interior("dc:library-of-congress", Vector2i(16, 2), Vector2i(2, 9), "S", Vector2i(16, 9), "E", 1):
		return _fail("FAIL [Library clear]", [mv, main_node], clear_svc)
	var iv_lm := _open_interior("dc:lincoln-memorial", 1)
	iv_lm.get_player_walker().place_at(Vector2i(6, 9), "E", false); iv_lm.trigger_interact_for_walker()
	if iv_lm.get_dialogue_box().current_text() != str(obs_svc.get("MSG_BOULDER")) or iv_lm.is_tile_passable_for_walker(7, 9):
		return _fail("FAIL [Lincoln B1 boulder]", [iv_lm, mv, main_node], clear_svc)
	iv_lm.get_dialogue_box().close(); _drop_interior(iv_lm)
	if not _walk_and_clear_interior("dc:lincoln-memorial", Vector2i(15, 2), Vector2i(3, 11), "W", Vector2i(5, 2), "E", 1):
		return _fail("FAIL [Lincoln clear]", [mv, main_node], clear_svc)
	var iv_gt := _open_interior("dc:georgetown-ruins", 0)
	if not _walk_indoor_bfs(iv_gt, Vector2i(13, 7)): return _fail("FAIL [Georgetown rubble walk]", [iv_gt, mv, main_node], clear_svc)
	iv_gt.get_player_walker().place_at(Vector2i(13, 7), "E", false); iv_gt.trigger_interact_for_walker()
	_send_key(iv_gt.call("get_field_kit_prompt") as Control, KEY_ENTER)
	if not iv_gt.is_tile_passable_for_walker(14, 7) or not DB.is_gate_opened("dc:georgetown-ruins", "clear:1F:14,7"):
		return _fail("FAIL [Georgetown rubble clear]", [iv_gt, mv, main_node], clear_svc)
	_drop_interior(iv_gt)
	if not _walk_and_clear_interior("dc:georgetown-ruins", null, Vector2i(2, 4), "W", Vector2i(8, 2), "E", 0):
		return _fail("FAIL [Georgetown clear]", [mv, main_node], clear_svc)
	if not _walk_and_clear_interior("dc:woodley-vet", null, Vector2i(3, 10), "N", Vector2i(8, 2), "E", 0):
		return _fail("FAIL [Woodley Vet clear]", [mv, main_node], clear_svc)

	if _listener_events.size() < 6 or _signal_events.size() < 2:
		return _fail("FAIL [capstone hooks]: l=%d s=%d" % [_listener_events.size(), _signal_events.size()], [mv, main_node], clear_svc)
	DB.close(); DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH); DB.init_db()
	if DB.get_cleared_interiors_for_place("city:washington-dc").size() != 6:
		return _fail("FAIL [6 cleared reload]", [mv, main_node], clear_svc)

	# 5. Leave prompt numbers & 6. 1,000-trial exploration stress batch (seed 202616402)
	if not _run_leave_prompt_checks(clear_svc):
		return _fail("FAIL [leave prompt checks]", [mv, main_node], clear_svc)
	clear_svc.call("clear_capstone_listeners")
	if not _run_exploration_stress_batch(obs_svc, clear_svc):
		return _fail("FAIL [1000-trial explore batch]", [mv, main_node], clear_svc)

	_cleanup([mv, main_node], clear_svc)
	return true
