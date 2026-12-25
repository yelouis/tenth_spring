extends Node

## game/tests/subway_line_test.gd — Item 221 Subway Lines Test Suite (a)–(e)
## Contract: docs/agent_execution_guide.md §3.8, docs/design_interiors_and_quests.md §5.6,
##           docs/design_neighbourhoods_and_caricature.md §4a.3, docs/design_encounters_and_haunted_zones.md §1–§2

const MainScript := preload("res://scenes/main.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const TravelItemsService := preload("res://explore/travel_items_service.gd")
const EncounterRoller := preload("res://encounters/encounter_roller.gd")
const SpawnDirector := preload("res://encounters/spawn_director.gd")
const CellClassifier := preload("res://world/cell_classifier.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")

const TEST_ROOT := "user://test/subway_line_test"
const TEST_DB_PATH := "user://test/subway_line_test.db"
const TEST_TMP_PATH := "user://test/subway_line_test.db.tmp"
const TEST_INTERIORS_DIR := "user://test/subway_line_test/interiors"
const TEST_LORE_DIR := "user://test/subway_line_test/lore"

const ROUTE_MALL_BASIN := "route:washington-dc:monument-grounds"
const AREA_MALL := "hood:washington-dc:national-mall"
const AREA_BASIN := "hood:washington-dc:tidal-basin"
const ROUTE_MALL_CAPITOL := "route:washington-dc:pennsylvania-avenue"
const AREA_CAPITOL := "hood:washington-dc:capitol-hill"

func _fail(msg: String) -> bool:
	push_error("FAIL [subway_line_test]: " + msg)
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
			var p := abs_dir.path_join(fn)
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
		"dex": dex, "types": ["normal"], "gender_rate": 4, "capture_rate": 255,
		"base_exp": 64, "growth_rate_id": 2, "abilities": [50], "hidden_ability_id": 0,
		"base_stats": {"hp": 50, "atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 60},
		"ev_yield": {"hp": 0, "atk": 1, "def": 0, "spa": 0, "spd": 0, "spe": 0},
	}

static func _stub_move(mid: int) -> Dictionary:
	return {"id": mid, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 20, "priority": 0, "target": "selected-pokemon"}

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

func _step_walker(w: PlayerWalker, dir: Vector2i) -> void:
	w.step_simulation(PlayerWalker.walk_step_duration() + 0.002, dir, false)

func _walk_dir(w: PlayerWalker, dir: Vector2i, steps: int) -> void:
	var fstr := "S"
	if dir == Vector2i(0, -1):
		fstr = "N"
	elif dir == Vector2i(1, 0):
		fstr = "E"
	elif dir == Vector2i(-1, 0):
		fstr = "W"
	if w.facing != fstr:
		_step_walker(w, dir)
	for _i in range(steps):
		_step_walker(w, dir)

func _build_line_doc(line_id: String, area1: String, at1: Array, area2: String, at2: Array, route_id: String, floor_b_uses_mat: bool = true) -> Dictionary:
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
	if floor_b_uses_mat:
		grid_b[8] = grid_b[8].substr(0, 8) + "D" + grid_b[8].substr(9)
	return {
		"id": line_id,
		"area_id": "",
		"title": "Test Line",
		"atmosphere": "normal",
		"battle_background": "subway_station",
		"floors": [
			{
				"floor_id": "A",
				"label": "Station A",
				"theme": "stone",
				"width": 16,
				"height": 10,
				"grid": grid_a,
				"stairs": [{"at": [8, 2], "to_floor": "T", "to": [3, 3]}],
				"warps": [{"at": [8, 8], "exit_interior": true, "exit_to": {"area_id": area1, "at": at1, "route_id": route_id}}],
				"switches": [], "npcs": [], "items": [], "signs": [], "stamps": [],
			},
			{
				"floor_id": "T",
				"label": "Tunnel",
				"theme": "stone",
				"dark": true,
				"encounter_zone": "subway",
				"patrol_at": [[3, 5], [3, 6]],
				"width": 12,
				"height": 10,
				"grid": grid_t,
				"stairs": [
					{"at": [3, 2], "to_floor": "A", "to": [8, 3]},
					{"at": [3, 7], "to_floor": "B", "to": [8, 3]},
				],
				"warps": [], "npcs": [], "items": [], "signs": [],
				"lights": {"gate": "lights"},                   # rule I12: every dark floor can be lit for good
				"switches": [{"id": "lamps", "at": [6, 0], "opens": ["lights"]}],
				"stamps": [{"stamp": "int_switch_box", "at": [6, 0]}, {"stamp": "int_tunnel_lamp", "at": [9, 3]}],
			},
			{
				"floor_id": "B",
				"label": "Station B",
				"theme": "stone",
				"width": 16,
				"height": 10,
				"grid": grid_b,
				"stairs": [{"at": [8, 2], "to_floor": "T", "to": [3, 6]}],
				"warps": [{"at": [8, 8], "exit_interior": true, "exit_to": {"area_id": area2, "at": at2, "route_id": route_id}}],
				"switches": [], "npcs": [], "items": [], "signs": [], "stamps": [],
			},
		],
	}

func _mount_dc_with_state(area_states: Dictionary, open_routes: Dictionary) -> Array:
	var now := int(Time.get_unix_time_from_system())
	for aid in area_states.keys():
		DB.upsert_neighbourhood_state(str(aid), "city:washington-dc", int(area_states[aid]), "pick", now)
	for rid in open_routes.keys():
		DB.upsert_neighbourhood_state(str(rid), "city:washington-dc", int(open_routes[rid]), "route", now)
	var m: Node2D = MainScript.new()
	m.set_meta("skip_ready_boot", true)
	add_child(m)
	var mv: Node = m.distort_to_place("city:washington-dc", true)
	return [m, mv]

func _get_arrival_vec(mv: Node, area_id: String) -> Vector2i:
	var comp: Dictionary = mv._caricature_compiled_by_area.get(area_id, {}) as Dictionary
	return comp.get("arrival", Vector2i(16, 16)) as Vector2i

# (a) End 1 -> A -> T -> B -> End 2 exit_to + walk_route + clock(false) + banner + blackout ignores exit_to
func _case_a_end1_to_end2_and_blackout() -> bool:
	_reset_db()
	var mon := _make_mon("p_sub_a", 607, 25)
	DB.save_pokemon_instance(mon)
	DB.set_party_slot(0, mon.uid)
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	# Give the player a Bicycle to prove subway uses route_walk_minutes(route_id, false).
	DB.add_inventory_item(TravelItemsService.BICYCLE_POCKET_ID, TravelItemsService.BICYCLE_ITEM_ID, 1)

	var pair := _mount_dc_with_state({AREA_MALL: 2, AREA_BASIN: 1, AREA_CAPITOL: 1}, {ROUTE_MALL_BASIN: 1, ROUTE_MALL_CAPITOL: 1})
	var m: Node2D = pair[0]
	var mv: Node = pair[1]
	var mall_arr := _get_arrival_vec(mv, AREA_MALL)
	var basin_arr := _get_arrival_vec(mv, AREA_BASIN)
	var cap_arr := _get_arrival_vec(mv, AREA_CAPITOL)

	var line_r := _build_line_doc("new-york:line-r", AREA_MALL, [mall_arr.x, mall_arr.y], AREA_BASIN, [basin_arr.x, basin_arr.y], ROUTE_MALL_BASIN, true)
	var line_c := _build_line_doc("new-york:line-c", AREA_MALL, [mall_arr.x, mall_arr.y], AREA_CAPITOL, [cap_arr.x, cap_arr.y], ROUTE_MALL_CAPITOL, false)
	_write_json(TEST_INTERIORS_DIR + "/new-york/lines/r.json", line_r)
	_write_json(TEST_INTERIORS_DIR + "/new-york/lines/c.json", line_c)
	InteriorMap.set_interiors_dir_override(TEST_INTERIORS_DIR)

	if InteriorMap.resolve_interior_path("new-york:line-r") != TEST_INTERIORS_DIR + "/new-york/lines/r.json":
		_cleanup([m])
		return _fail("(a) resolve_interior_path did not resolve lines/r.json")

	mv.get_world_clock().set_minutes(720, true)
	mv.get_world_clock().set_running(false)
	var min_before := int(mv.get_world_clock().game_epoch_minutes)
	var exp_walk_false := NeighbourhoodProgress.route_walk_minutes(ROUTE_MALL_BASIN, false)
	var exp_walk_true := NeighbourhoodProgress.route_walk_minutes(ROUTE_MALL_BASIN, true)
	if exp_walk_false == exp_walk_true:
		_cleanup([m])
		return _fail("(a) test precondition expected route_walk_minutes(false) != route_walk_minutes(true)")

	var ret_in := {"place_id": "city:washington-dc", "return_area_id": AREA_MALL, "return_x": mall_arr.x, "return_y": mall_arr.y}
	var iv: Node = m.enter_interior_from_map(mv, "new-york:line-r", ret_in, 0, Vector2i(-1, -1), "N")
	if iv == null or iv.get_current_floor_id() != "A":
		_cleanup([m])
		return _fail("(a) failed to enter new-york:line-r at floor A")

	# Walk A -> T -> B: spawn on A (8, 8), step north to (8, 2)
	var w: PlayerWalker = iv.get_player_walker()
	for _i in range(6):
		_step_walker(w, Vector2i(0, -1))
	if iv.get_current_floor_id() != "T":
		var msg_t := "(a) expected floor T after stepping on A->T stair, got %s at %s" % [iv.get_current_floor_id(), str(w.grid_pos)]
		_cleanup([m])
		return _fail(msg_t)

	# Walk T (3, 3) -> south to (3, 7) -> lands on B (8, 3)
	iv.set_encounter_rng_for_test(_find_rng(0.99, false), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_walk_dir(w, Vector2i(0, 1), 4)
	if iv.get_current_floor_id() != "B":
		var msg_b := "(a) expected floor B after stepping on T->B stair, got %s at %s" % [iv.get_current_floor_id(), str(w.grid_pos)]
		_cleanup([m])
		return _fail(msg_b)

	# Walk B (8, 3) -> south to door_mat (8, 8), then south off door_mat to exit_to
	_walk_dir(w, Vector2i(0, 1), 6)
	if not mv.visible or m.get_node_or_null("InteriorView") != null:
		_cleanup([m])
		return _fail("(a) stepping out B door did not exit back to MapView")
	if str(mv.get_current_walk_area_id()) != AREA_BASIN:
		return _fail_clean("(a) expected exit_to area '%s', got '%s'" % [AREA_BASIN, str(mv.get_current_walk_area_id())], [m])
	var basin_comp: Dictionary = mv._caricature_compiled_by_area[AREA_BASIN] as Dictionary
	var got_local: Vector2i = CaricatureWalkerGrid.global_to_local(basin_comp, mv.get_player_walker().grid_pos.x, mv.get_player_walker().grid_pos.y)
	if got_local != basin_arr:
		_cleanup([m])
		return _fail("(a) expected exit_to local %s, got %s" % [str(basin_arr), str(got_local)])
	if int(DB.get_neighbourhood_state(AREA_BASIN).get("state", 0)) != 2 or int(DB.get_neighbourhood_state(ROUTE_MALL_BASIN).get("state", 0)) != 2:
		_cleanup([m])
		return _fail("(a) walk_route did not promote Tidal Basin & route to state 2")
	var clock_delta := int(mv.get_world_clock().game_epoch_minutes) - min_before
	if clock_delta != exp_walk_false:
		_cleanup([m])
		return _fail("(a) expected clock +%d min (Bicycle=false), got +%d" % [exp_walk_false, clock_delta])
	var banner := str(mv.get("_last_banner_text"))
	if banner != "Arrived in Tidal Basin — lamp lit for fast travel.":
		_cleanup([m])
		return _fail("(a) unexpected arrival banner: '%s'" % banner)

	# Non-door blackout path inside line-c MUST ignore exit_to and NOT walk ROUTE_MALL_CAPITOL
	var iv2: Node = m.enter_interior_from_map(mv, "new-york:line-c", ret_in, 0, Vector2i(-1, -1), "N")
	if iv2 == null:
		_cleanup([m])
		return _fail("(a) failed to enter line-c for blackout check")
	var w2: PlayerWalker = iv2.get_player_walker()
	for _i in range(6):
		_step_walker(w2, Vector2i(0, -1))
	iv2.set_encounter_rng_for_test(_find_rng(0.01, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_walk_dir(w2, Vector2i(0, 1), 1)
	if not m.is_battle_handoff_active():
		_cleanup([m])
		return _fail("(a) blackout check did not trigger subway battle in line-c tunnel")
	m._on_walking_battle_finished({"end_reason": "ko", "winner": 1})
	if int(DB.get_neighbourhood_state(AREA_CAPITOL).get("state", 0)) != 1 or int(DB.get_neighbourhood_state(ROUTE_MALL_CAPITOL).get("state", 0)) != 1:
		_cleanup([m])
		return _fail("(a) blackout inside subway unexpectedly walked route or opened far end")
	_cleanup([m])
	return true

# (b) End 2 turn-around stays local without walk_route/clock + B -> T -> A round-trip walks route
func _case_b_reverse_and_turnaround() -> bool:
	_reset_db()
	var pair := _mount_dc_with_state({AREA_MALL: 1, AREA_BASIN: 2}, {ROUTE_MALL_BASIN: 1})
	var m: Node2D = pair[0]
	var mv: Node = pair[1]
	var mall_arr := _get_arrival_vec(mv, AREA_MALL)
	var basin_arr := _get_arrival_vec(mv, AREA_BASIN)

	var line_r := _build_line_doc("new-york:line-r", AREA_MALL, [mall_arr.x, mall_arr.y], AREA_BASIN, [basin_arr.x, basin_arr.y], ROUTE_MALL_BASIN, false)
	_write_json(TEST_INTERIORS_DIR + "/new-york/lines/r.json", line_r)
	InteriorMap.set_interiors_dir_override(TEST_INTERIORS_DIR)

	mv.get_world_clock().set_minutes(720, true)
	mv.get_world_clock().set_running(false)
	var min_before := int(mv.get_world_clock().game_epoch_minutes)
	var ret_end2 := {"place_id": "city:washington-dc", "return_area_id": AREA_BASIN, "return_x": basin_arr.x, "return_y": basin_arr.y, "interior_floor": "B"}
	var iv: Node = m.enter_interior_from_map(mv, "new-york:line-r", ret_end2)
	if iv == null or iv.get_current_floor_id() != "B":
		return _fail_clean("(b) expected entry on floor B, got %s" % [str(iv.get_current_floor_id()) if iv != null else "null"], [m])
	var w: PlayerWalker = iv.get_player_walker()
	if w.grid_pos != Vector2i(8, 8) or w.facing != "N":
		return _fail_clean("(b) expected spawn on B door (8,8) facing N, got %s facing %s" % [str(w.grid_pos), w.facing], [m])

	# Step South immediately -> returns to Tidal Basin WITHOUT walk_route or clock advance
	_walk_dir(w, Vector2i(0, 1), 1)
	if not mv.visible or m.get_node_or_null("InteriorView") != null:
		_cleanup([m])
		return _fail("(b) stepping South on floor B door did not exit immediately")
	if str(mv.get_current_walk_area_id()) != AREA_BASIN:
		return _fail_clean("(b) expected return to Basin, got '%s'" % str(mv.get_current_walk_area_id()), [m])
	if int(mv.get_world_clock().game_epoch_minutes) != min_before:
		_cleanup([m])
		return _fail("(b) immediate turn-around advanced clock")
	if int(DB.get_neighbourhood_state(AREA_MALL).get("state", 0)) != 1 or int(DB.get_neighbourhood_state(ROUTE_MALL_BASIN).get("state", 0)) != 1:
		_cleanup([m])
		return _fail("(b) immediate turn-around should not run walk_route")

	# Re-enter End 2 on B and walk B -> T -> A -> exit_to National Mall
	var iv2: Node = m.enter_interior_from_map(mv, "new-york:line-r", ret_end2)
	var w2: PlayerWalker = iv2.get_player_walker()
	_walk_dir(w2, Vector2i(0, -1), 6)
	if iv2.get_current_floor_id() != "T":
		_cleanup([m])
		return _fail("(b) expected T after B->T stair")
	_walk_dir(w2, Vector2i(0, -1), 4)
	if iv2.get_current_floor_id() != "A":
		_cleanup([m])
		return _fail("(b) expected A after T->A stair")
	_walk_dir(w2, Vector2i(0, 1), 6)
	if not mv.visible or str(mv.get_current_walk_area_id()) != AREA_MALL:
		_cleanup([m])
		return _fail("(b) reverse round-trip did not exit to National Mall")
	if int(DB.get_neighbourhood_state(AREA_MALL).get("state", 0)) != 2 or int(DB.get_neighbourhood_state(ROUTE_MALL_BASIN).get("state", 0)) != 2:
		_cleanup([m])
		return _fail("(b) reverse round-trip did not complete walk_route")
	if int(mv.get_world_clock().game_epoch_minutes) - min_before != NeighbourhoodProgress.route_walk_minutes(ROUTE_MALL_BASIN, false):
		_cleanup([m])
		return _fail("(b) reverse round-trip clock delta mismatch")
	if str(mv.get("_last_banner_text")) != "Arrived in National Mall — lamp lit for fast travel.":
		return _fail_clean("(b) unexpected reverse banner: '%s'" % str(mv.get("_last_banner_text")), [m])
	_cleanup([m])
	return true

# (c) Stamp 172 carries interior/interior_floor & gates on route_id state >= 1 with line_closed
func _case_c_stamp172_and_line_closed_gate() -> bool:
	_reset_db()
	# Verify CaricatureMap compiles stamp 172 interior + interior_floor + route_id into doors
	var rows: Array[String] = []
	for y in range(32):
		var line := ""
		for x in range(32):
			if x < 3 or y < 3 or x >= 29 or y >= 29:
				line += "T"
			else:
				line += "."
		rows.append(line)
	var syn_area := {
		"id": AREA_MALL,
		"at": [0, 0],
		"cells": [1, 1],
		"zone": "downtown",
		"kind": "hood",
		"ruin_level": "near",
	}
	var syn_map := {
		"schema": 1,
		"id": AREA_MALL,
		"lamp": [6, 6],
		"rows": rows,
		"objects": [
			{"stamp": "nyc_subway_entrance", "at": [14, 14], "interior": "new-york:line-r", "interior_floor": "A", "name": "Station A"}
		],
		"signs": [],
	}
	var comp := CaricatureMap.compile(syn_area, syn_map)
	if not bool(comp.get("ok", false)):
		_cleanup()
		return _fail("(c) CaricatureMap compile failed for stamp 172 fixture: %s" % str(comp.get("errors", [])))
	var doors: Array = comp.get("doors", [])
	if doors.size() != 1:
		_cleanup()
		return _fail("(c) expected 1 compiled door for stamp 172, got %d" % doors.size())
	var d0: Dictionary = doors[0] as Dictionary
	if int(d0.get("stamp_id", 0)) != 172 or str(d0.get("interior", "")) != "new-york:line-r" or str(d0.get("interior_floor", "")) != "A":
		_cleanup()
		return _fail("(c) stamp 172 door missing interior/interior_floor metadata: %s" % str(d0))

	var pair := _mount_dc_with_state({AREA_MALL: 2, AREA_BASIN: 1}, {})
	var m: Node2D = pair[0]
	var mv: Node = pair[1]
	var mall_arr := _get_arrival_vec(mv, AREA_MALL)
	var basin_arr := _get_arrival_vec(mv, AREA_BASIN)

	var line_r := _build_line_doc("new-york:line-r", AREA_MALL, [mall_arr.x, mall_arr.y], AREA_BASIN, [basin_arr.x, basin_arr.y], ROUTE_MALL_BASIN, true)
	_write_json(TEST_INTERIORS_DIR + "/new-york/lines/r.json", line_r)
	InteriorMap.set_interiors_dir_override(TEST_INTERIORS_DIR)

	const CLOSED_TEXT := "A chained gate blocks the stairs. The line beyond isn't open yet."
	_write_json(TEST_LORE_DIR + "/washington-dc/subway_lines.json", {
		"lines": [
			{"id": "r", "interior": "new-york:line-r", "route_id": ROUTE_MALL_BASIN, "line_closed": CLOSED_TEXT}
		]
	})
	QuestEngineRef.set_lore_dir_override(TEST_LORE_DIR)

	# State < 1: stays closed and opens dialogue with line_closed
	mv.place_player_in_area(AREA_MALL, mall_arr, "S", false)
	mv._on_walker_door_stepped({
		"door": {"x": mall_arr.x, "y": mall_arr.y - 1, "stamp_id": 172, "interior": "new-york:line-r", "interior_floor": "A", "name": "Station A"},
		"area_id": AREA_MALL,
		"door_local": Vector2i(mall_arr.x, mall_arr.y - 1),
	})
	if m.get_node_or_null("InteriorView") != null or not mv.visible:
		_cleanup([m])
		return _fail("(c) stamp 172 entered closed line while route state < 1")
	var dbox: Control = mv.get_dialogue_box()
	if dbox == null or not dbox.visible or str(dbox.current_text()) != CLOSED_TEXT:
		return _fail_clean("(c) expected line_closed dialogue '%s', got '%s'" % [CLOSED_TEXT, str(dbox.current_text()) if dbox != null else "null"], [m])
	dbox.close()

	# Also check End 2 door ("interior_floor": "B", route resolved via subway_lines.json)
	mv._on_walker_door_stepped({
		"door": {"x": basin_arr.x, "y": basin_arr.y - 1, "stamp_id": 172, "interior": "new-york:line-r", "interior_floor": "B", "name": "Station B"},
		"area_id": AREA_BASIN,
		"door_local": Vector2i(basin_arr.x, basin_arr.y - 1),
	})
	if m.get_node_or_null("InteriorView") != null or not dbox.visible or str(dbox.current_text()) != CLOSED_TEXT:
		_cleanup([m])
		return _fail("(c) End 2 door did not enforce line_closed gate while route state < 1")
	dbox.close()

	# Top-level line_closed alone (no entry line_closed) gates closed line with top-level text
	const TOP_CLOSED_TEXT := "Top-level gate closed message."
	_write_json(TEST_LORE_DIR + "/washington-dc/subway_lines.json", {
		"line_closed": TOP_CLOSED_TEXT,
		"lines": [{"id": "r", "interior": "new-york:line-r", "route_id": ROUTE_MALL_BASIN}],
	})
	mv._on_walker_door_stepped({
		"door": {"x": mall_arr.x, "y": mall_arr.y - 1, "stamp_id": 172, "interior": "new-york:line-r", "interior_floor": "A", "name": "Station A"},
		"area_id": AREA_MALL,
		"door_local": Vector2i(mall_arr.x, mall_arr.y - 1),
	})
	if m.get_node_or_null("InteriorView") != null or not dbox.visible or str(dbox.current_text()) != TOP_CLOSED_TEXT:
		_cleanup([m])
		return _fail("(c) top-level line_closed did not gate closed line")
	dbox.close()

	# Missing line_closed in both entry and top-level keeps gate shut and says nothing
	_write_json(TEST_LORE_DIR + "/washington-dc/subway_lines.json", {
		"lines": [{"id": "r", "interior": "new-york:line-r", "route_id": ROUTE_MALL_BASIN}],
	})
	mv._on_walker_door_stepped({
		"door": {"x": mall_arr.x, "y": mall_arr.y - 1, "stamp_id": 172, "interior": "new-york:line-r", "interior_floor": "A", "name": "Station A"},
		"area_id": AREA_MALL,
		"door_local": Vector2i(mall_arr.x, mall_arr.y - 1),
	})
	if m.get_node_or_null("InteriorView") != null or dbox.visible:
		_cleanup([m])
		return _fail("(c) missing line_closed must stay shut without opening dialogue")

	# Open route -> state >= 1 -> End 2 enters cleanly on Floor B
	DB.upsert_neighbourhood_state(ROUTE_MALL_BASIN, "city:washington-dc", 1, "route", 100)
	mv._on_walker_door_stepped({
		"door": {"x": basin_arr.x, "y": basin_arr.y - 1, "stamp_id": 172, "interior": "new-york:line-r", "interior_floor": "B", "name": "Station B"},
		"area_id": AREA_BASIN,
		"door_local": Vector2i(basin_arr.x, basin_arr.y - 1),
	})
	var iv: Node = m.get_node_or_null("InteriorView")
	if iv == null or iv.get_current_floor_id() != "B":
		_cleanup([m])
		return _fail("(c) expected Floor B upon entering open stamp 172 door")
	_cleanup([m])
	return true

# (d) subway zone rate/ghost share/pools/repels & subway_station battle bg for wild + trainer
func _case_d_subway_encounters_and_background() -> bool:
	_reset_db()
	var mon := _make_mon("p_sub_d", 607, 10)
	DB.save_pokemon_instance(mon)
	DB.set_party_slot(0, mon.uid)
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})

	var cfg_rate := float(Config.get("subway_encounter_rate")) if Config.get("subway_encounter_rate") != null else -1.0
	if not is_equal_approx(cfg_rate, 0.05):
		_cleanup()
		return _fail("(d) expected Config.subway_encounter_rate == 0.05, got %s" % str(Config.get("subway_encounter_rate")))

	var ghost_share_map: Dictionary = CellClassifier.ZONE_BASE_GHOST_SHARE
	if not ghost_share_map.has("subway") or not is_equal_approx(float(ghost_share_map.get("subway", -1.0)), 0.30):
		_cleanup()
		return _fail("(d) expected CellClassifier.ZONE_BASE_GHOST_SHARE['subway'] == 0.30")
	if CellClassifier.ZONES.has("subway"):
		_cleanup()
		return _fail("(d) CellClassifier.ZONES must NOT include subway outdoors")

	var tables := SpawnDirector.get_spawn_tables()
	var zones_dict: Dictionary = tables.get("zones", {}) as Dictionary
	if not zones_dict.has("subway"):
		_cleanup()
		return _fail("(d) spawn_tables.json missing 'subway' zone")
	var sub_z: Dictionary = zones_dict["subway"] as Dictionary
	var exp_reg := {19: 60, 41: 60, 81: 40, 100: 40, 88: 60, 109: 40, 304: 40, 599: 40, 479: 15}
	var exp_ghost := {92: 60, 355: 60, 353: 40, 562: 40}
	var reg_got := {}
	for ev in (sub_z.get("regular", []) as Array):
		reg_got[int((ev as Dictionary)["dex"])] = int((ev as Dictionary)["weight"])
	var ghost_got := {}
	for ev in (sub_z.get("haunted", []) as Array):
		ghost_got[int((ev as Dictionary)["dex"])] = int((ev as Dictionary)["weight"])
	if reg_got != exp_reg or ghost_got != exp_ghost:
		_cleanup()
		return _fail("(d) spawn_tables subway pool mismatch reg=%s ghost=%s" % [str(reg_got), str(ghost_got)])

	var allowed_dex := {}
	for k in exp_reg.keys():
		allowed_dex[k] = true
	for k in exp_ghost.keys():
		allowed_dex[k] = true

	# Direct EncounterRoller check: in_haunted_interior=false + encounter_zone="subway" triggers at 0.05
	var hit := EncounterRoller.on_player_step({
		"tile_class": TileSynth2.TILE_ROAD, "in_haunted_interior": false, "encounter_zone": "subway",
		"zone": "subway", "area_id": AREA_MALL, "starter_place_id": "city:washington-dc",
		"trainer_level": 12, "biome": "city", "region": "Northeast", "time_band": "day",
		"haunt_stage": 0, "familiarity_tier": "unknown", "in_distortion_field": false, "anchors_held": 0,
		"lead_pokemon": mon, "species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move"),
	}, _find_rng(0.049, true))
	if not bool(hit.get("triggered", false)) or not is_equal_approx(float(hit.get("effective_rate", 0.0)), 0.05):
		_cleanup()
		return _fail("(d) EncounterRoller failed 0.05 subway roll: %s" % str(hit))
	if not allowed_dex.has(int(hit.get("dex", 0))):
		_cleanup()
		return _fail("(d) rolled non-subway dex %d" % int(hit.get("dex", 0)))

	# Boundary: 0.06 fails 0.05 rate (not 0.10 or 0.12)
	var miss := EncounterRoller.on_player_step({
		"tile_class": TileSynth2.TILE_ROAD, "in_haunted_interior": false, "encounter_zone": "subway",
		"zone": "subway", "area_id": AREA_MALL, "starter_place_id": "city:washington-dc",
		"trainer_level": 12, "biome": "city", "region": "Northeast", "time_band": "day",
		"haunt_stage": 0, "familiarity_tier": "unknown", "in_distortion_field": false, "anchors_held": 0,
		"lead_pokemon": mon, "species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move"),
	}, _find_rng(0.06, false))
	if bool(miss.get("triggered", true)):
		_cleanup()
		return _fail("(d) 0.06 RNG should not trigger subway encounter at 0.05")

	# End-to-end inside new-york:line-r: non-encounter floor A never rolls; T rolls & launches subway_station bg; trainer also gets subway_station
	var pair := _mount_dc_with_state({AREA_MALL: 2, AREA_BASIN: 1}, {ROUTE_MALL_BASIN: 1})
	var m: Node2D = pair[0]
	var mv: Node = pair[1]
	var mall_arr := _get_arrival_vec(mv, AREA_MALL)
	var basin_arr := _get_arrival_vec(mv, AREA_BASIN)
	var line_r := _build_line_doc("new-york:line-r", AREA_MALL, [mall_arr.x, mall_arr.y], AREA_BASIN, [basin_arr.x, basin_arr.y], ROUTE_MALL_BASIN, true)
	_write_json(TEST_INTERIORS_DIR + "/new-york/lines/r.json", line_r)
	InteriorMap.set_interiors_dir_override(TEST_INTERIORS_DIR)

	var iv: Node = m.enter_interior_from_map(mv, "new-york:line-r", {"place_id": "city:washington-dc", "return_area_id": AREA_MALL, "return_x": mall_arr.x, "return_y": mall_arr.y})
	iv.set_encounter_rng_for_test(_find_rng(0.01, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_step_walker(iv.get_player_walker(), Vector2i(0, -1))
	if m.is_battle_handoff_active():
		_cleanup([m])
		return _fail("(d) Floor A without encounter_zone unexpectedly rolled wild battle")

	# Walk to T
	for _i in range(5):
		_step_walker(iv.get_player_walker(), Vector2i(0, -1))
	if iv.get_current_floor_id() != "T":
		_cleanup([m])
		return _fail("(d) failed to reach Tunnel T")

	# Repel suppresses wild battle cleanly on Tunnel T
	var high_mon := _make_mon("p_sub_hi", 607, 45)
	DB.save_pokemon_instance(high_mon)
	DB.set_party_slots([high_mon.uid, mon.uid])
	DB.add_inventory_item(0, 79, 1)
	DB.set_battle_setting_repel(79, 2)
	iv.reload_repel_from_db()
	_walk_dir(iv.get_player_walker(), Vector2i(0, 1), 1)
	var rep_res: Dictionary = iv.get_last_step_encounter_result()
	if m.is_battle_handoff_active() or not bool(rep_res.get("repelled", false)):
		_cleanup([m])
		return _fail("(d) Repel did not suppress Tunnel T subway encounter: %s" % str(rep_res))

	# Disable repel & swap back to low-level mon -> wild encounter triggers with subway_station background
	DB.set_party_slots([mon.uid])
	DB.set_battle_setting_repel(0, 0)
	iv.reload_repel_from_db()
	iv.set_encounter_rng_for_test(_find_rng(0.01, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_step_walker(iv.get_player_walker(), Vector2i(0, 1))
	if not m.is_battle_handoff_active():
		_cleanup([m])
		return _fail("(d) Tunnel T step did not trigger wild battle")
	var rr: Dictionary = iv.get_last_step_encounter_result()
	if not is_equal_approx(float(rr.get("effective_rate", 0.0)), 0.05) or not allowed_dex.has(int(rr.get("dex", 0))):
		_cleanup([m])
		return _fail("(d) Tunnel T battle rolled bad stats/dex: %s" % str(rr))
	var bs_w: Node = m.get_active_battle_scene()
	var sm_w: Dictionary = bs_w.call("get_submenus_state") as Dictionary
	if str(sm_w.get("background_id", "")) != "subway_station":
		_cleanup([m])
		return _fail("(d) expected wild subway battle background 'subway_station', got '%s'" % str(sm_w.get("background_id", "")))
	m._on_walking_battle_finished({"end_reason": "flee", "winner": 0})

	# Trainer battle on a new-york:line-* floor also uses subway_station
	iv._pending_trainer_prompt = {
		"spec": {"battle_id": "sub_tr_1", "npc_name": "Line Attendant", "team": [{"dex": 81, "level": 12, "moves": [33]}]}
	}
	iv._on_trainer_battle_prompt_decided(true)
	if not m.is_battle_handoff_active():
		_cleanup([m])
		return _fail("(d) trainer battle inside subway did not launch")
	var bs_t: Node = m.get_active_battle_scene()
	var sm_t: Dictionary = bs_t.call("get_submenus_state") as Dictionary
	if str(sm_t.get("background_id", "")) != "subway_station":
		return _fail_clean("(d) expected trainer subway battle background 'subway_station', got '%s'" % str(sm_t.get("background_id", "")), [m])
	m._on_walking_battle_finished({"end_reason": "flee", "winner": 0})

	# 2,000-step statistical check: Station A = 0 encounters; Tunnel T = 68..132 (all zone subway)
	var iv_stat := InteriorView.new()
	add_child(iv_stat)
	if not iv_stat.load_interior("new-york:line-r", 0, "", true):
		return _fail_clean("(d) failed to load iv_stat for 2000-step check", [iv_stat, m])
	iv_stat.enable_walking(Vector2i(-1, -1), "N", {"place_id": "city:washington-dc", "return_area_id": AREA_MALL, "return_x": mall_arr.x, "return_y": mall_arr.y}, mv.get_world_clock(), DB)
	var stat_rng := RandomNumberGenerator.new()
	stat_rng.seed = 2026221
	iv_stat.set_encounter_rng_for_test(stat_rng, Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	var stat := {"a_hits": 0, "t_hits": 0, "bad": ""}
	iv_stat.wild_encounter_triggered.connect(func(pl: Dictionary) -> void:
		if iv_stat.get_current_floor_id() == "A":
			stat["a_hits"] = int(stat["a_hits"]) + 1
			return
		var eo: Dictionary = pl.get("engine_opts", {}) as Dictionary
		var cc: Dictionary = pl.get("commit_ctx", {}) as Dictionary
		var wobj: Object = pl.get("wild_instance", null) as Object
		var wdex := int(wobj.get("dex")) if wobj != null else 0
		if str(eo.get("zone", "")) != "subway" or bool(eo.get("is_haunted_interior", true)) or str(cc.get("caught_category", "")) != "subway" or str(pl.get("battle_background", "")) != "subway_station" or not allowed_dex.has(wdex):
			stat["bad"] = "unexpected roll payload zone=%s cat=%s bg=%s dex=%d" % [str(eo.get("zone", "")), str(cc.get("caught_category", "")), str(pl.get("battle_background", "")), wdex]
		stat["t_hits"] = int(stat["t_hits"]) + 1
	)
	for _s in range(2000):
		iv_stat._evaluate_indoor_step_encounter(Vector2i(8, 5))
	if int(stat["a_hits"]) != 0:
		return _fail_clean("(d) expected 0 encounters across 2000 Station A steps, got %d" % int(stat["a_hits"]), [iv_stat, m])
	if not iv_stat.switch_floor(1, Vector2i(3, 4), "S"):
		return _fail_clean("(d) failed to switch iv_stat to Tunnel T", [iv_stat, m])
	for _s in range(2000):
		iv_stat._evaluate_indoor_step_encounter(Vector2i(3, 5))
	if not str(stat["bad"]).is_empty():
		return _fail_clean("(d) 2000-step Tunnel T roll error: %s" % str(stat["bad"]), [iv_stat, m])
	var t_hits := int(stat["t_hits"])
	if t_hits < 68 or t_hits > 132:
		return _fail_clean("(d) expected 68..132 encounters across 2000 Tunnel T steps, got %d" % t_hits, [iv_stat, m])

	# Place-neutral battle_background check: non-New-York interior with battle_background uses subway_station
	m.exit_interior_to_map(iv, {"return_area_id": AREA_MALL, "return_x": mall_arr.x, "return_y": mall_arr.y})
	var dc_line := _build_line_doc("washington-dc:line-r", AREA_MALL, [mall_arr.x, mall_arr.y], AREA_BASIN, [basin_arr.x, basin_arr.y], ROUTE_MALL_BASIN, true)
	_write_json(TEST_INTERIORS_DIR + "/washington-dc/lines/r.json", dc_line)
	var iv_dc: Node = m.enter_interior_from_map(mv, "washington-dc:line-r", {"place_id": "city:washington-dc", "return_area_id": AREA_MALL, "return_x": mall_arr.x, "return_y": mall_arr.y})
	if iv_dc == null:
		return _fail_clean("(d) failed to enter washington-dc:line-r", [iv_stat, m])
	for _i in range(6):
		_step_walker(iv_dc.get_player_walker(), Vector2i(0, -1))
	if iv_dc.get_current_floor_id() != "T":
		return _fail_clean("(d) washington-dc:line-r failed to descend to floor T", [iv_stat, m])
	iv_dc.set_encounter_rng_for_test(_find_rng(0.01, true), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_walk_dir(iv_dc.get_player_walker(), Vector2i(0, 1), 1)
	if not m.is_battle_handoff_active():
		return _fail_clean("(d) washington-dc:line-r Tunnel T did not trigger wild battle", [iv_stat, m])
	var sm_dc_w: Dictionary = m.get_active_battle_scene().call("get_submenus_state") as Dictionary
	if str(sm_dc_w.get("background_id", "")) != "subway_station":
		return _fail_clean("(d) expected data battle_background 'subway_station' on non-NY line, got '%s'" % str(sm_dc_w.get("background_id", "")), [iv_stat, m])
	m._on_walking_battle_finished({"end_reason": "flee", "winner": 0})
	iv_dc._pending_trainer_prompt = {
		"spec": {"battle_id": "sub_tr_dc", "npc_name": "Line Attendant", "team": [{"dex": 81, "level": 12, "moves": [33]}]}
	}
	iv_dc._on_trainer_battle_prompt_decided(true)
	if not m.is_battle_handoff_active():
		return _fail_clean("(d) trainer battle inside washington-dc:line-r did not launch", [iv_stat, m])
	var sm_dc_t: Dictionary = m.get_active_battle_scene().call("get_submenus_state") as Dictionary
	if str(sm_dc_t.get("background_id", "")) != "subway_station":
		return _fail_clean("(d) expected trainer data battle_background 'subway_station' on non-NY line, got '%s'" % str(sm_dc_t.get("background_id", "")), [iv_stat, m])
	m._on_walking_battle_finished({"end_reason": "flee", "winner": 0})

	_cleanup([iv_stat, m])
	return true

# (e) InteriorCheck validation for exit_to, encounter_zone, patrol_at & real interiors intact
func _case_e_interior_check_subway_schema() -> bool:
	_reset_db()
	var doc := _build_line_doc("new-york:line-r", AREA_MALL, [10, 10], AREA_BASIN, [10, 10], ROUTE_MALL_BASIN, true)
	var ok_res := InteriorCheck.compile_and_check(doc)
	if not bool(ok_res.get("ok", false)):
		_cleanup()
		return _fail("(e) valid subway line fixture failed InteriorCheck: %s" % str(ok_res.get("rule_errors", {})))

	# Falsifier: patrol_at on a wall '#' tile fails I5
	var bad_patrol := doc.duplicate(true)
	(bad_patrol["floors"][1] as Dictionary)["patrol_at"] = [[0, 0]]
	var bad_p_res := InteriorCheck.compile_and_check(bad_patrol)
	if bool(bad_p_res.get("ok", true)):
		_cleanup()
		return _fail("(e) solid patrol_at tile [0,0] must fail InteriorCheck")

	# Falsifier: exit_to missing area_id fails I3
	var bad_exit := doc.duplicate(true)
	((bad_exit["floors"][2] as Dictionary)["warps"][0] as Dictionary)["exit_to"] = {"area_id": "", "at": [10, 10]}
	var bad_e_res := InteriorCheck.compile_and_check(bad_exit)
	if bool(bad_e_res.get("ok", true)) or not (bad_e_res.get("failed_rules", []) as Array).has("I3"):
		_cleanup()
		return _fail("(e) malformed exit_to missing area_id must fail I3: %s" % str(bad_e_res))

	# Falsifier: unknown encounter_zone fails
	var bad_zone := doc.duplicate(true)
	(bad_zone["floors"][1] as Dictionary)["encounter_zone"] = "no_such_zone"
	var bad_z_res := InteriorCheck.compile_and_check(bad_zone)
	if bool(bad_z_res.get("ok", true)):
		_cleanup()
		return _fail("(e) unknown encounter_zone must fail InteriorCheck")

	# Verify existing shipped interiors still pass cleanly under updated check_interior
	InteriorMap.set_interiors_dir_override("")
	for path in InteriorMap.list_all_interior_paths():
		var real_doc := InteriorMap.load_json(path)
		var r_res := InteriorCheck.compile_and_check(real_doc)
		if not bool(r_res.get("ok", false)):
			_cleanup()
			return _fail("(e) existing interior %s failed after schema update: %s" % [path, str(r_res.get("rule_errors", {}))])
	_cleanup()
	return true

func run_test() -> bool:
	if not _case_a_end1_to_end2_and_blackout():
		return false
	if not _case_b_reverse_and_turnaround():
		return false
	if not _case_c_stamp172_and_line_closed_gate():
		return false
	if not _case_d_subway_encounters_and_background():
		return false
	if not _case_e_interior_check_subway_schema():
		return false
	return true
