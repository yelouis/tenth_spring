extends Node

## game/tests/alpha_patrol_test.gd — Item 223 Alpha Patrol Suite (a)–(f)
## Contract: docs/agent_execution_guide.md §3.10, docs/design_encounters_and_haunted_zones.md §4a,
##           docs/implementation_plan_caricature_rollout.md §7.2.7, docs/content_new-york_talk.md §6.6

const MainScript := preload("res://scenes/main.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const BattleTextRef := preload("res://battle/battle_text.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const WorldClock := preload("res://world/world_clock.gd")

const TEST_ROOT := "user://test/alpha_patrol_test"
const TEST_DB_PATH := "user://test/alpha_patrol_test.db"
const TEST_TMP_PATH := "user://test/alpha_patrol_test.db.tmp"
const TEST_INTERIORS_DIR := "user://test/alpha_patrol_test/interiors"
const TEST_LORE_DIR := "user://test/alpha_patrol_test/lore"

const ALPHA_PATROL_PATH := "res://world/alpha_patrol.gd"
const ALPHA_CFG_PATH := "res://config/alpha_patrol.json"
const ALL_DEXES: Array[int] = [635, 248, 887, 376]

const LINE_R := "new-york:line-r"
const LINE_4 := "new-york:line-4"
const LINE_D := "new-york:line-d"
const LINE_SHUTTLE := "new-york:line-shuttle"
const ROUTE_R := "route:washington-dc:monument-grounds"
const ROUTE_4 := "route:washington-dc:pennsylvania-avenue"
const ROUTE_D := "route:washington-dc:constitution-gardens"
const ROUTE_SHUTTLE := "route:washington-dc:west-potomac-park"
const AREA_MALL := "hood:washington-dc:national-mall"
const AREA_BASIN := "hood:washington-dc:tidal-basin"

func _fail(msg: String) -> bool:
	push_error("FAIL [alpha_patrol_test]: " + msg)
	return false

func _fail_clean(msg: String, nodes: Array = []) -> bool:
	_cleanup(nodes)
	return _fail(msg)

func _rm_tree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var da := DirAccess.open(abs_dir)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if fn != "." and fn != "..":
			var p: String = abs_dir.path_join(fn)
			if da.current_is_dir():
				_rm_tree(p)
			else:
				DirAccess.remove_absolute(p)
		fn = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(abs_dir)

func _cleanup(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	InteriorMap.set_interiors_dir_override("")
	QuestEngineRef.set_lore_dir_override("")
	DB.close()
	for suf in ["", "-wal", "-shm"]:
		var p: String = TEST_DB_PATH + str(suf)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	if FileAccess.file_exists(TEST_TMP_PATH):
		DirAccess.remove_absolute(TEST_TMP_PATH)
	_rm_tree(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _reset_db() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm"]:
		var p: String = TEST_DB_PATH + str(suf)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	if FileAccess.file_exists(TEST_TMP_PATH):
		DirAccess.remove_absolute(TEST_TMP_PATH)
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")

static func _stub_species(dex: int) -> Dictionary:
	return {
		"dex": dex, "types": ["normal"], "gender_rate": 4, "capture_rate": 45 if dex != 376 else 3,
		"base_exp": 200, "growth_rate_id": 2, "abilities": [50], "hidden_ability_id": 0,
		"base_stats": {"hp": 90, "atk": 110, "def": 90, "spa": 110, "spd": 90, "spe": 90},
		"ev_yield": {"hp": 0, "atk": 2, "def": 0, "spa": 0, "spd": 0, "spe": 0},
	}

static func _stub_move(mid: int) -> Dictionary:
	return {"id": mid, "type": "normal", "damage_class": "physical", "power": 60, "accuracy": 100, "pp": 15, "priority": 0, "target": "selected-pokemon"}

func _make_mon(uid: String, dex: int, lv: int) -> RefCounted:
	var r := RandomNumberGenerator.new()
	r.seed = absi(uid.hash()) + 1
	var sp := _stub_species(dex)
	var inst := PokemonRef.generate_wild(dex, lv, r, {"uid": uid, "species_data": sp, "move_lookup": Callable(self, "_stub_move"), "learnset": []})
	inst.moves = [{"move_id": 33, "pp": 20, "pp_max": 20}]
	inst.recalc_stats(sp)
	inst.current_hp = int(inst.stats["hp"])
	return inst

func _write_json(path: String, data: Variant) -> void:
	var abs_p := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "  "))
	f.close()

func _load_alpha_cfg() -> Dictionary:
	if not FileAccess.file_exists(ALPHA_CFG_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ALPHA_CFG_PATH))
	return parsed as Dictionary if parsed is Dictionary else {}

func _build_line_fixture(line_id: String, tunnel_dark: bool) -> Dictionary:
	var grid_a: Array[String] = []
	var grid_t: Array[String] = []
	var grid_b: Array[String] = []
	for y in range(10):
		if y == 0 or y == 9:
			grid_a.append("################")
			grid_t.append("############")
			grid_b.append("################")
		else:
			grid_a.append("#..............#")
			grid_t.append("#..........#")
			grid_b.append("#..............#")
	grid_a[2] = grid_a[2].substr(0, 8) + "d" + grid_a[2].substr(9)
	grid_a[8] = grid_a[8].substr(0, 8) + "D" + grid_a[8].substr(9)
	grid_t[2] = grid_t[2].substr(0, 3) + "U" + grid_t[2].substr(4)
	grid_t[7] = grid_t[7].substr(0, 3) + "d" + grid_t[7].substr(4)
	grid_b[2] = grid_b[2].substr(0, 8) + "U" + grid_b[2].substr(9)
	grid_b[8] = grid_b[8].substr(0, 8) + "D" + grid_b[8].substr(9)
	var floor_t := {
		"floor_id": "T", "label": "Tunnel", "theme": "stone",
		"encounter_zone": "subway", "patrol_at": [[3, 5], [3, 6]],
		"width": 12, "height": 10, "grid": grid_t,
		"stairs": [
			{"at": [3, 2], "to_floor": "A", "to": [8, 3]},
			{"at": [3, 7], "to_floor": "B", "to": [8, 3]},
		],
		"warps": [], "switches": [], "npcs": [], "items": [], "signs": [], "stamps": [],
	}
	if tunnel_dark:
		floor_t["dark"] = true
	return {
		"id": line_id, "area_id": "", "title": "Alpha Test Line", "atmosphere": "normal",
		"floors": [
			{
				"floor_id": "A", "label": "Station A", "theme": "stone", "width": 16, "height": 10, "grid": grid_a,
				"stairs": [{"at": [8, 2], "to_floor": "T", "to": [3, 3]}],
				"warps": [{"at": [8, 8], "exit_interior": true, "exit_to": {"area_id": AREA_MALL, "at": [105, 54], "route_id": ROUTE_R}}],
				"switches": [], "items": [], "signs": [], "stamps": [],
				"npcs": [{"id": "attendant_" + line_id.get_slice("-", 1), "name": "Attendant", "sprite": "town_woman", "role": "talk", "at": [6, 6], "facing": "E", "text": ["Trains stay below the fog.", "Normal line two here."]}],
			},
			floor_t,
			{
				"floor_id": "B", "label": "Station B", "theme": "stone", "width": 16, "height": 10, "grid": grid_b,
				"stairs": [{"at": [8, 2], "to_floor": "T", "to": [3, 6]}],
				"warps": [{"at": [8, 8], "exit_interior": true, "exit_to": {"area_id": AREA_BASIN, "at": [40, 40], "route_id": ROUTE_R}}],
				"switches": [], "npcs": [], "items": [], "signs": [], "stamps": [],
			},
		],
	}

func _setup_lore_and_interiors() -> void:
	_write_json(TEST_LORE_DIR + "/new-york/subway_lines.json", {
		"line_closed": "A chained gate blocks the stairs. The line beyond isn't open yet.",
		"lines": [
			{"id": "r", "interior": LINE_R, "route_id": ROUTE_R, "tunnel_dark": true},
			{"id": "4", "interior": LINE_4, "route_id": ROUTE_4, "tunnel_dark": true},
			{"id": "d", "interior": LINE_D, "route_id": ROUTE_D, "tunnel_dark": false},
			{"id": "shuttle", "interior": LINE_SHUTTLE, "route_id": ROUTE_SHUTTLE, "tunnel_dark": true},
		],
	})
	_write_json(TEST_INTERIORS_DIR + "/new-york/lines/r.json", _build_line_fixture(LINE_R, true))
	_write_json(TEST_INTERIORS_DIR + "/new-york/lines/4.json", _build_line_fixture(LINE_4, true))
	_write_json(TEST_INTERIORS_DIR + "/new-york/lines/d.json", _build_line_fixture(LINE_D, false))
	InteriorMap.set_interiors_dir_override(TEST_INTERIORS_DIR)
	QuestEngineRef.set_lore_dir_override(TEST_LORE_DIR)

func _step_walker(w: PlayerWalker, dir: Vector2i) -> void:
	w.step_simulation(PlayerWalker.walk_step_duration() + 0.002, dir, false)

func _walk_dir(w: PlayerWalker, dir: Vector2i, steps: int) -> void:
	var fstr := "S"
	if dir == Vector2i(0, -1): fstr = "N"
	elif dir == Vector2i(1, 0): fstr = "E"
	elif dir == Vector2i(-1, 0): fstr = "W"
	if w.facing != fstr:
		_step_walker(w, dir)
	for _i in range(steps):
		_step_walker(w, dir)

func _find_rng(limit: float, want_below: bool) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	for s in range(1, 5000):
		r.seed = s
		var u := r.randf()
		if (want_below and u < limit) or (not want_below and u >= limit):
			r.seed = s
			return r
	r.seed = 1
	return r

func _mount_dc(open_routes: Array[String]) -> Array:
	var now := int(Time.get_unix_time_from_system())
	DB.upsert_neighbourhood_state(AREA_MALL, "city:washington-dc", 2, "pick", now)
	DB.upsert_neighbourhood_state(AREA_BASIN, "city:washington-dc", 1, "pick", now)
	for rid in open_routes:
		DB.upsert_neighbourhood_state(rid, "city:washington-dc", 1, "route", now)
	var m: Node2D = MainScript.new()
	m.set_meta("skip_ready_boot", true)
	add_child(m)
	var mv: Node = m.distort_to_place("city:washington-dc", true)
	return [m, mv]

func _get_alpha_script() -> GDScript:
	if not ResourceLoader.exists(ALPHA_PATROL_PATH):
		return null
	return load(ALPHA_PATROL_PATH) as GDScript

# (a) Same save on the same day picks the same line and dex twice; only open, dark-tunnel lines picked
func _case_a_deterministic_pick_and_open_dark_filter() -> bool:
	_reset_db()
	_setup_lore_and_interiors()
	var ap := _get_alpha_script()
	if ap == null:
		return _fail_clean("(a) missing " + ALPHA_PATROL_PATH)
	var cfg := _load_alpha_cfg()
	var sp_list: Array = cfg.get("species", []) as Array
	if sp_list.size() != 4 or int(cfg.get("stat_mult", 0)) != 4 or not is_equal_approx(float(cfg.get("meet_chance", 0.0)), 0.2) or int(cfg.get("away_days", 0)) != 3:
		return _fail_clean("(a) alpha_patrol.json schema/constants mismatch: %s" % str(cfg))

	var now := 100
	DB.upsert_neighbourhood_state(ROUTE_R, "city:washington-dc", 1, "route", now)
	DB.upsert_neighbourhood_state(ROUTE_4, "city:washington-dc", 1, "route", now)
	DB.upsert_neighbourhood_state(ROUTE_D, "city:washington-dc", 1, "route", now)
	# ROUTE_SHUTTLE intentionally stays closed (state 0)

	var clk := WorldClock.new()
	var seen_lines: Dictionary = {}
	var seen_dexes: Dictionary = {}
	for d in range(1, 25):
		clk.set_minutes((d - 1) * 1440 + 720, true)
		var p1: Dictionary = ap.call("today", DB, clk) as Dictionary
		if d == 1:
			var p_cached: Dictionary = ap.call("today", DB, clk) as Dictionary
			if str(p_cached.get("line", "")) != str(p1.get("line", "")) or int(p_cached.get("dex", 0)) != int(p1.get("dex", 0)):
				return _fail_clean("(a) today() day cache mismatch on day %d: p1=%s cached=%s" % [d, str(p1), str(p_cached)])
		DB.set_db_meta("alpha_patrol", "")
		var p2: Dictionary = ap.call("today", DB, clk) as Dictionary
		var lid := str(p1.get("line", ""))
		var dex := int(p1.get("dex", 0))
		if p1.is_empty() or lid != str(p2.get("line", "")) or dex != int(p2.get("dex", 0)):
			return _fail_clean("(a) today() not deterministic after clearing saved state on day %d: p1=%s p2=%s" % [d, str(p1), str(p2)])
		if lid != LINE_R and lid != LINE_4:
			return _fail_clean("(a) picked closed or non-dark line '%s' on day %d" % [lid, d])
		if not ALL_DEXES.has(dex):
			return _fail_clean("(a) picked unknown dex %d on day %d" % [dex, d])
		seen_lines[lid] = true
		seen_dexes[dex] = true
	if seen_lines.size() < 2:
		return _fail_clean("(a) expected both open dark lines picked over 24 days, got %s" % str(seen_lines))
	if seen_dexes.size() < 2:
		return _fail_clean("(a) expected at least two species picked over 24 days, got %s" % str(seen_dexes))

	_cleanup()
	return true

# (b) Caught dex never picked; knocked-out dex not picked before day + 3
func _case_b_caught_and_ko_cooldown() -> bool:
	_reset_db()
	_setup_lore_and_interiors()
	var ap := _get_alpha_script()
	if ap == null:
		return _fail_clean("(b) missing " + ALPHA_PATROL_PATH)
	DB.upsert_neighbourhood_state(ROUTE_R, "city:washington-dc", 1, "route", 100)

	var clk := WorldClock.new()
	clk.set_minutes(10 * 1440, true) # Day 11
	DB.set_db_meta("alpha_patrol", JSON.stringify({"day": 10, "line": "", "dex": 0, "caught": [635, 248, 887], "away_until": {}}))
	var only_376: Dictionary = ap.call("today", DB, clk) as Dictionary
	if int(only_376.get("dex", 0)) != 376:
		return _fail_clean("(b) expected sole uncaught dex 376, got %s" % str(only_376))

	# Knock out 376 on day 11 -> today ends immediately; blocked days 12 & 13; returns day 14 (11 + 3)
	var day_ko := clk.day_number()
	ap.call("record_outcome", DB, clk, 376, "ko")
	var after_ko: Dictionary = ap.call("today", DB, clk) as Dictionary
	if not after_ko.is_empty():
		return _fail_clean("(b) today() must be empty immediately after KO, got %s" % str(after_ko))
	for offset in [1, 2]:
		clk.set_minutes((day_ko - 1 + offset) * 1440, true)
		var blocked_p: Dictionary = ap.call("today", DB, clk) as Dictionary
		if not blocked_p.is_empty():
			return _fail_clean("(b) KO'd alpha reappeared too early on day + %d: %s" % [offset, str(blocked_p)])
	clk.set_minutes((day_ko - 1 + 3) * 1440, true)
	var back_p: Dictionary = ap.call("today", DB, clk) as Dictionary
	if int(back_p.get("dex", 0)) != 376:
		return _fail_clean("(b) KO'd alpha did not return on day + 3: %s" % str(back_p))

	# Catch 376 -> today ends & never returns
	ap.call("record_outcome", DB, clk, 376, "caught")
	if not (ap.call("today", DB, clk) as Dictionary).is_empty():
		return _fail_clean("(b) today() non-empty after catching final alpha")
	_cleanup()
	return true

# (c) Hit on today's line -> patrol_at starts alpha:true at party_top_level with exact build (never on other line)
func _case_c_meeting_build_and_line_isolation() -> bool:
	_reset_db()
	_setup_lore_and_interiors()
	var ap := _get_alpha_script()
	if ap == null:
		return _fail_clean("(c) missing " + ALPHA_PATROL_PATH)

	var p_low := _make_mon("p_ap_18", 25, 18)
	var p_top := _make_mon("p_ap_42", 607, 42)
	DB.save_pokemon_instance(p_low)
	DB.save_pokemon_instance(p_top)
	DB.set_party_slots([p_low.uid, p_top.uid])
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})

	var pair := _mount_dc([ROUTE_R, ROUTE_4, ROUTE_D])
	var m: Node2D = pair[0]
	var mv: Node = pair[1]
	mv.get_world_clock().set_minutes(720, true)
	mv.get_world_clock().set_running(false)

	var patrol: Dictionary = ap.call("today", DB, mv.get_world_clock()) as Dictionary
	if patrol.is_empty():
		return _fail_clean("(c) expected active patrol", [m])
	var patrol_line := str(patrol.get("line", ""))
	var patrol_dex := int(patrol.get("dex", 0))
	var other_line := LINE_4 if patrol_line == LINE_R else LINE_R

	# Non-patrolled open line: forced hit RNG -> NEVER triggers alpha patrol
	var iv_other: Node = m.enter_interior_from_map(mv, other_line, {"place_id": "city:washington-dc", "return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})
	if iv_other == null:
		return _fail_clean("(c) failed to enter non-patrolled line %s" % other_line, [m])
	iv_other.set_encounter_rng_for_test(_find_rng(0.99, false), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	if iv_other.has_method("set_alpha_roll_rng_for_test"):
		iv_other.call("set_alpha_roll_rng_for_test", _find_rng(0.05, true))
	_walk_dir(iv_other.get_player_walker(), Vector2i(0, -1), 6) # A -> T (3,3)
	_walk_dir(iv_other.get_player_walker(), Vector2i(0, 1), 3) # T -> (3,6) crossing patrol_at (3,5) and (3,6)
	var dlg_o: Control = iv_other.get_dialogue_box()
	if m.is_battle_handoff_active() or (dlg_o != null and dlg_o.visible):
		return _fail_clean("(c) non-patrolled line triggered alpha battle or dialogue", [m])
	m.exit_interior_to_map(iv_other, {"return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})

	# Today's patrolled line: enter -> dismiss stair notice -> force hit on T -> step patrol_at
	var iv_pat: Node = m.enter_interior_from_map(mv, patrol_line, {"place_id": "city:washington-dc", "return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})
	if iv_pat == null:
		return _fail_clean("(c) failed to enter patrolled line %s" % patrol_line, [m])
	var dlg_notice: Control = iv_pat.get_dialogue_box()
	if dlg_notice == null or not dlg_notice.visible:
		return _fail_clean("(c) expected alpha_stair_notice on entrance", [m])
	dlg_notice.close()

	iv_pat.set_encounter_rng_for_test(_find_rng(0.99, false), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	if iv_pat.has_method("set_alpha_roll_rng_for_test"):
		iv_pat.call("set_alpha_roll_rng_for_test", _find_rng(0.05, true))
	_walk_dir(iv_pat.get_player_walker(), Vector2i(0, -1), 6) # A -> T (3,3)
	_walk_dir(iv_pat.get_player_walker(), Vector2i(0, 1), 2) # (3,3) -> (3,5) patrol_at
	var dlg_meet: Control = iv_pat.get_dialogue_box()
	var exp_meet := TextTokensRef.resolve(BattleTextRef.alpha_line("alpha_meet", patrol_dex), "")
	if dlg_meet == null or not dlg_meet.visible or str(dlg_meet.current_text()) != exp_meet:
		return _fail_clean("(c) expected alpha_meet '%s', got '%s'" % [exp_meet, str(dlg_meet.current_text()) if dlg_meet != null else "null"], [m])
	if m.is_battle_handoff_active():
		return _fail_clean("(c) battle started before alpha_meet dialogue closed", [m])
	dlg_meet.close()
	if not m.is_battle_handoff_active():
		return _fail_clean("(c) alpha battle did not start after closing alpha_meet", [m])

	var eng: Object = m.get_active_battle_engine()
	var bs: Node = m.get_active_battle_scene()
	var snap: Dictionary = eng.call("get_ui_snapshot") as Dictionary
	var sm: Dictionary = bs.call("get_submenus_state") as Dictionary
	if not bool(snap.get("is_alpha_battle", false)) or str(sm.get("background_id", "")) != "subway_station":
		return _fail_clean("(c) alpha snap/bg mismatch alpha=%s bg=%s" % [str(snap.get("is_alpha_battle", false)), str(sm.get("background_id", ""))], [m])

	var wild_inst: Object = m._active_battle_ctx.get("wild_inst", null) as Object
	if wild_inst == null or int(wild_inst.get("dex")) != patrol_dex or int(wild_inst.get("level")) != 42:
		return _fail_clean("(c) expected wild alpha dex=%d lv=42, got %s" % [patrol_dex, str(wild_inst.get("level") if wild_inst != null else null)], [m])

	var cfg_build := {}
	for bv in (_load_alpha_cfg().get("species", []) as Array):
		if bv is Dictionary and int((bv as Dictionary).get("dex", 0)) == patrol_dex:
			cfg_build = bv
			break
	var got_moves: Array[int] = []
	for mv_d in (wild_inst.get("moves") as Array):
		got_moves.append(int((mv_d as Dictionary).get("move_id", 0)))
	var exp_moves: Array[int] = []
	for mv_x in (cfg_build["moves"] as Array):
		exp_moves.append(int(mv_x))
	var got_evs: Array[int] = []
	for ev_x in (wild_inst.get("evs") as Array):
		got_evs.append(int(ev_x))
	var exp_evs: Array[int] = []
	for ev_x in (cfg_build["evs"] as Array):
		exp_evs.append(int(ev_x))
	if got_moves != exp_moves or int(wild_inst.get("held_item_id")) != int(cfg_build["item"]) or got_evs != exp_evs or int(wild_inst.call("effective_nature")) != int(cfg_build["nature"]):
		return _fail_clean("(c) build mismatch got moves=%s item=%d evs=%s nat=%d vs %s" % [str(got_moves), int(wild_inst.get("held_item_id")), str(got_evs), int(wild_inst.call("effective_nature")), str(cfg_build)], [m])

	# Flee stays on line today; KO sets cooldown & shows alpha_knocked_out
	m._on_walking_battle_finished({"end_reason": "player_fled", "winner": 0})
	if (ap.call("today", DB, mv.get_world_clock()) as Dictionary).is_empty():
		return _fail_clean("(c) fleeing alpha cleared today's patrol", [m])
	m.exit_interior_to_map(iv_pat, {"return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})

	# Re-enter -> KO ends today's patrol and opens alpha_knocked_out
	var iv_ko: Node = m.enter_interior_from_map(mv, patrol_line, {"place_id": "city:washington-dc", "return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})
	iv_ko.get_dialogue_box().close()
	iv_ko.set_encounter_rng_for_test(_find_rng(0.99, false), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	if iv_ko.has_method("set_alpha_roll_rng_for_test"):
		iv_ko.call("set_alpha_roll_rng_for_test", _find_rng(0.05, true))
	_walk_dir(iv_ko.get_player_walker(), Vector2i(0, -1), 6)
	_walk_dir(iv_ko.get_player_walker(), Vector2i(0, 1), 2)
	iv_ko.get_dialogue_box().close()
	m._on_walking_battle_finished({"end_reason": "ko", "winner": 0})
	if not (ap.call("today", DB, mv.get_world_clock()) as Dictionary).is_empty():
		return _fail_clean("(c) KO did not end today's patrol", [m])
	var dlg_ko: Control = iv_ko.get_dialogue_box()
	var exp_ko := TextTokensRef.resolve(BattleTextRef.alpha_line("alpha_knocked_out", patrol_dex), "")
	if dlg_ko == null or not dlg_ko.visible or str(dlg_ko.current_text()) != exp_ko:
		return _fail_clean("(c) expected alpha_knocked_out '%s', got '%s'" % [exp_ko, str(dlg_ko.current_text()) if dlg_ko != null else "null"], [m])

	_cleanup([m])
	return true

# (d) Active Repel does NOT stop the alpha patrol
func _case_d_repel_bypass() -> bool:
	_reset_db()
	_setup_lore_and_interiors()
	var ap := _get_alpha_script()
	if ap == null:
		return _fail_clean("(d) missing " + ALPHA_PATROL_PATH)
	var p_hi := _make_mon("p_ap_99", 607, 99)
	DB.save_pokemon_instance(p_hi)
	DB.set_party_slots([p_hi.uid])
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	DB.add_inventory_item(0, 79, 1)
	DB.set_battle_setting_repel(79, 50)

	var pair := _mount_dc([ROUTE_R, ROUTE_4])
	var m: Node2D = pair[0]
	var mv: Node = pair[1]
	mv.get_world_clock().set_minutes(720, true)
	mv.get_world_clock().set_running(false)
	var patrol: Dictionary = ap.call("today", DB, mv.get_world_clock()) as Dictionary
	var iv: Node = m.enter_interior_from_map(mv, str(patrol["line"]), {"place_id": "city:washington-dc", "return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})
	iv.get_dialogue_box().close()
	iv.set_encounter_rng_for_test(_find_rng(0.99, false), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	if iv.has_method("set_alpha_roll_rng_for_test"):
		iv.call("set_alpha_roll_rng_for_test", _find_rng(0.05, true))
	_walk_dir(iv.get_player_walker(), Vector2i(0, -1), 6)
	_walk_dir(iv.get_player_walker(), Vector2i(0, 1), 2)
	var dlg: Control = iv.get_dialogue_box()
	if dlg == null or not dlg.visible:
		return _fail_clean("(d) active Repel blocked alpha_meet dialogue", [m])
	dlg.close()
	if not m.is_battle_handoff_active():
		return _fail_clean("(d) active Repel stopped alpha patrol battle", [m])
	_cleanup([m])
	return true

# (e) With all four caught, no patrol on the next 30 days
func _case_e_all_four_caught_no_patrol_30_days() -> bool:
	_reset_db()
	_setup_lore_and_interiors()
	var ap := _get_alpha_script()
	if ap == null:
		return _fail_clean("(e) missing " + ALPHA_PATROL_PATH)
	DB.upsert_neighbourhood_state(ROUTE_R, "city:washington-dc", 1, "route", 100)
	DB.upsert_neighbourhood_state(ROUTE_4, "city:washington-dc", 1, "route", 100)
	DB.set_db_meta("alpha_patrol", JSON.stringify({"day": 1, "line": "", "dex": 0, "caught": [635, 248, 887, 376], "away_until": {}}))

	var clk := WorldClock.new()
	for d in range(2, 32):
		clk.set_minutes(d * 1440, true)
		var pd: Dictionary = ap.call("today", DB, clk) as Dictionary
		if not pd.is_empty():
			return _fail_clean("(e) patrol picked despite all 4 caught on day %d: %s" % [d, str(pd)])
	_cleanup()
	return true

# (f) Stations A and B dark on today's line + alpha_stair_notice once + person's line 2 -> warning (neither on other lines)
func _case_f_station_warnings_and_dark_override() -> bool:
	_reset_db()
	_setup_lore_and_interiors()
	var ap := _get_alpha_script()
	if ap == null:
		return _fail_clean("(f) missing " + ALPHA_PATROL_PATH)
	var pair := _mount_dc([ROUTE_R, ROUTE_4, ROUTE_D])
	var m: Node2D = pair[0]
	var mv: Node = pair[1]
	mv.get_world_clock().set_minutes(720, true)
	mv.get_world_clock().set_running(false)

	var patrol: Dictionary = ap.call("today", DB, mv.get_world_clock()) as Dictionary
	var patrol_line := str(patrol.get("line", ""))
	var other_line := LINE_4 if patrol_line == LINE_R else LINE_R

	# Today's line: Station A dark, stair notice shown ONCE, person line 2 is warning, Station B dark without repeat notice
	var iv_pat: Node = m.enter_interior_from_map(mv, patrol_line, {"place_id": "city:washington-dc", "return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})
	if not iv_pat.is_current_floor_dark():
		return _fail_clean("(f) Station A of today's line must be dark", [m])
	var dlg_n: Control = iv_pat.get_dialogue_box()
	var exp_notice := str(BattleTextRef.alpha_line("alpha_stair_notice", 0))
	if dlg_n == null or not dlg_n.visible or str(dlg_n.current_text()) != exp_notice:
		return _fail_clean("(f) expected alpha_stair_notice '%s', got '%s'" % [exp_notice, str(dlg_n.current_text()) if dlg_n != null else "null"], [m])
	dlg_n.close()

	# Talk to Attendant at (6, 6) from (7, 6) facing W
	iv_pat.get_player_walker().place_at(Vector2i(7, 6), "W", false)
	if not iv_pat.trigger_interact_for_walker():
		return _fail_clean("(f) failed to talk to Attendant on today's line", [m])
	var lines_pat: Array = iv_pat.get_dialogue_box().get_all_lines() as Array
	var exp_warn := str(BattleTextRef.alpha_line("alpha_station_warning", 0))
	if lines_pat.size() != 2 or str(lines_pat[0]) != "Trains stay below the fog." or str(lines_pat[1]) != exp_warn:
		return _fail_clean("(f) expected line 2 alpha_station_warning, got %s" % str(lines_pat), [m])
	iv_pat.get_dialogue_box().close()

	# Switch A -> T -> B: no duplicate stair notice, Station B is also dark
	iv_pat.switch_floor(1, Vector2i(3, 3), "S")
	if iv_pat.get_dialogue_box().visible:
		return _fail_clean("(f) alpha_stair_notice repeated on A->T switch_floor", [m])
	iv_pat.switch_floor(2, Vector2i(8, 3), "S")
	if not iv_pat.is_current_floor_dark() or iv_pat.get_dialogue_box().visible:
		return _fail_clean("(f) Station B not dark or stair notice repeated on B", [m])
	m.exit_interior_to_map(iv_pat, {"return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})

	# Other line: Stations A and B are NOT dark, no stair notice, person says Normal line two
	var iv_other: Node = m.enter_interior_from_map(mv, other_line, {"place_id": "city:washington-dc", "return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})
	if iv_other.is_current_floor_dark() or iv_other.get_dialogue_box().visible:
		return _fail_clean("(f) non-patrolled Station A dark or showed stair notice", [m])
	iv_other.get_player_walker().place_at(Vector2i(7, 6), "W", false)
	if not iv_other.trigger_interact_for_walker():
		return _fail_clean("(f) failed to talk to Attendant on non-patrolled line", [m])
	var lines_oth: Array = iv_other.get_dialogue_box().get_all_lines() as Array
	if lines_oth != ["Trains stay below the fog.", "Normal line two here."]:
		return _fail_clean("(f) non-patrolled person lines altered: %s" % str(lines_oth), [m])
	iv_other.get_dialogue_box().close()
	iv_other.switch_floor(2, Vector2i(8, 3), "S")
	if iv_other.is_current_floor_dark():
		return _fail_clean("(f) non-patrolled Station B must not be dark", [m])

	_cleanup([m])
	return true

const EXPECTED_THIRTY_DAY_PICKS: Array = [
	["new-york:line-6", 635],
	["new-york:line-4", 635],
	["new-york:line-b", 376],
	["new-york:line-4", 248],
	["new-york:line-shuttle", 635],
	["new-york:line-1", 887],
	["new-york:line-shuttle", 248],
	["new-york:line-4", 887],
	["new-york:line-6", 887],
	["new-york:line-r", 248],
	["new-york:line-b", 635],
	["new-york:line-r", 248],
	["new-york:line-4", 635],
	["new-york:line-1", 635],
	["new-york:line-1", 376],
	["new-york:line-2", 376],
	["new-york:line-4", 887],
	["new-york:line-r", 887],
	["new-york:line-r", 248],
	["new-york:line-c", 376],
	["new-york:line-4", 248],
	["new-york:line-shuttle", 887],
	["new-york:line-1", 248],
	["new-york:line-c", 635],
	["new-york:line-r", 376],
	["new-york:line-b", 376],
	["new-york:line-2", 248],
	["new-york:line-2", 376],
	["new-york:line-6", 376],
	["new-york:line-4", 635],
]

# (g) 30-day picks match pre-refactor parent commit + multi-city roster loading & no bare-id fallback
func _case_g_thirty_day_picks_and_multi_city_roster() -> bool:
	_reset_db()
	QuestEngineRef.set_lore_dir_override("")
	var ap := _get_alpha_script()
	if ap == null:
		return _fail_clean("(g) missing " + ALPHA_PATROL_PATH)

	var ny_doc := QuestEngineRef.load_lore_dict("city:new-york", "subway_lines.json")
	var lines_arr: Array = ny_doc.get("lines", []) as Array
	if lines_arr.size() != 10:
		return _fail_clean("(g) expected 10 real NY subway_lines entries, got %d" % lines_arr.size())
	for lv in lines_arr:
		if lv is Dictionary:
			DB.upsert_neighbourhood_state(str((lv as Dictionary).get("route_id", "")), "city:new-york", 1, "route", 100)

	var clk := WorldClock.new()
	for d in range(1, 31):
		clk.set_minutes((d - 1) * 1440 + 720, true)
		var pd: Dictionary = ap.call("today", DB, clk) as Dictionary
		var exp_pair: Array = EXPECTED_THIRTY_DAY_PICKS[d - 1]
		var got_line := str(pd.get("line", ""))
		var got_dex := int(pd.get("dex", 0))
		if got_line != str(exp_pair[0]) or got_dex != int(exp_pair[1]):
			return _fail_clean("(g) day %d mismatch: expected %s, got [%s, %d]" % [d, str(exp_pair), got_line, got_dex])

	# Multi-city subway_lines.json roster load & no bare-id NY prefix fallback
	_reset_db()
	_setup_lore_and_interiors()
	var dc_line := "washington-dc:line-silver"
	var dc_route := "route:washington-dc:pennsylvania-avenue"
	var pit_route := "route:pittsburgh:penn-avenue"
	_write_json(TEST_LORE_DIR + "/washington-dc/subway_lines.json", {
		"line_closed": "Gate closed.",
		"lines": [{"id": "dc-silver", "interior": dc_line, "route_id": dc_route, "tunnel_dark": true}],
	})
	_write_json(TEST_LORE_DIR + "/pittsburgh/subway_lines.json", {
		"line_closed": "Gate closed.",
		"lines": [{"id": "bare", "route_id": pit_route, "tunnel_dark": true}],
	})
	if str(ap.call("_canon_line_id", "r", "")) != "":
		return _fail_clean("(g) bare id without ':' must not be prefixed to New York")
	DB.upsert_neighbourhood_state(dc_route, "city:washington-dc", 1, "route", 100)
	DB.upsert_neighbourhood_state(pit_route, "city:pittsburgh", 1, "route", 100)
	DB.upsert_neighbourhood_state(ROUTE_4, "city:new-york", 1, "route", 100)
	var open_dark: Array = ap.call("_open_dark_lines", DB) as Array
	if open_dark != [dc_line, LINE_4]:
		return _fail_clean("(g) expected roster-ordered [%s, %s] without bare-id fallback, got %s" % [dc_line, LINE_4, str(open_dark)])

	_cleanup()
	return true


func run_test() -> bool:
	if not _case_a_deterministic_pick_and_open_dark_filter():
		return false
	if not _case_b_caught_and_ko_cooldown():
		return false
	if not _case_c_meeting_build_and_line_isolation():
		return false
	if not _case_d_repel_bypass():
		return false
	if not _case_e_all_four_caught_no_patrol_30_days():
		return false
	if not _case_f_station_warnings_and_dark_override():
		return false
	if not _case_g_thirty_day_picks_and_multi_city_roster():
		return false
	return true
