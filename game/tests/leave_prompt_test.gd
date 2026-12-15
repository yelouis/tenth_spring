extends Node

## game/tests/leave_prompt_test.gd — Item 192 (M254) Leave Prompt & Dropped Bag Countdown Tests
## Contract: docs/agent_execution_guide.md §3.8d, docs/design_art_direction.md §3a, Decision 143.

const MainScript := preload("res://scenes/main.gd")
const MapViewScene := preload("res://world/map_view.tscn")
const InteriorView := preload("res://world/interior/interior_view.gd")
const InteriorClearService := preload("res://explore/interior_clear_service.gd")
const ExpeditionRecovery := preload("res://explore/expedition_recovery.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const WorldClock := preload("res://world/world_clock.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const EmeraldFont := preload("res://ui/emerald_font.gd")

const TEST_DB_PATH: String = "user://test/leave_prompt_test.db"
const TEST_TMP_PATH: String = "user://test/leave_prompt_test.db.tmp"

func _fail(msg: String) -> bool:
	push_error("FAIL [leave_prompt_test]: " + msg)
	return false

func _rm_db() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var p := TEST_DB_PATH + str(suf)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

func _cleanup(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_rm_db()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _reset_db(place_id: String, hoods: Array[String], clock_min: int) -> void:
	_rm_db()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", place_id)
	NeighbourhoodProgress.ensure_camp(DB, place_id)
	var now := int(Time.get_unix_time_from_system())
	for hid in hoods:
		DB.upsert_neighbourhood_state(hid, place_id, 2, "pick", now)
	DB.set_world_clock_minutes(clock_min)

func _seed_party_67pct() -> void:
	# 3 creatures at 100%, 0%, 100% HP -> average 66.6667% -> rounds to 67% regardless of species max HP (ROM-free & both-ROMs).
	var specs := [["lp_0", 328, true], ["lp_1", 607, false], ["lp_2", 856, true]]
	var uids: Array[String] = []
	for s in specs:
		var p := PokemonRef.new()
		p.uid = str(s[0]); p.dex = int(s[1]); p.level = 20; p.ability_id = 1; p.gender = 1; p.stamina = 100
		p.ivs = [15, 15, 15, 15, 15, 15] as Array[int]; p.evs = [0, 0, 0, 0, 0, 0] as Array[int]
		p.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}] as Array[Dictionary]
		p.current_hp = 9999 if bool(s[2]) else 0
		DB.save_pokemon_instance(p)
		uids.append(p.uid)
	DB.set_party_slots(uids)

func _step_walker(walker: PlayerWalker, dir: Vector2i) -> void:
	var f := PlayerWalker.dir_vec_to_facing(dir)
	if walker.facing != f:
		walker.place_at(walker.grid_pos, f, false)
	walker.step_simulation(PlayerWalker.walk_step_duration() + 0.002, dir, false)

func _find_door(mv: Node, area_id: String, interior_id: String) -> Vector2i:
	var comp: Dictionary = mv._caricature_compiled_by_area.get(area_id, {}) as Dictionary
	for d_v in (comp.get("doors", []) as Array):
		if d_v is Dictionary and str((d_v as Dictionary).get("interior", "")) == interior_id:
			return Vector2i(int((d_v as Dictionary)["x"]), int((d_v as Dictionary)["y"]))
	return Vector2i(10, 10)

func _check_tag_visuals(tag: Sprite2D, marker: Sprite2D, ctx_label: String) -> String:
	if tag == null or not is_instance_valid(tag) or not tag.visible:
		return "%s: countdown tag sprite missing or hidden" % ctx_label
	if tag.texture == null:
		return "%s: countdown tag texture is null" % ctx_label
	var img := tag.texture.get_image()
	if img == null or img.is_empty():
		return "%s: countdown tag image empty" % ctx_label
	if img.get_width() < 20 or img.get_height() < 12:
		return "%s: countdown tag image too small (%dx%d)" % [ctx_label, img.get_width(), img.get_height()]
	var corner := img.get_pixel(0, 0)
	if corner != Color8(255, 115, 49, 255):
		return "%s: orange edge missing at (0,0): got %s" % [ctx_label, str(corner)]
	var inner := img.get_pixel(2, 2)
	if inner != Color8(18, 22, 34, 255):
		return "%s: dark fill missing at (2,2): got %s" % [ctx_label, str(inner)]
	if tag.get_parent() != marker:
		return "%s: countdown tag not parented to bag marker" % ctx_label
	if tag.position.y >= marker.offset.y:
		return "%s: countdown tag not above marker (tag.y=%.2f offset.y=%.2f)" % [ctx_label, tag.position.y, marker.offset.y]
	return ""

func _case_a_signature_prompt_no_and_yes() -> bool:
	InteriorClearService.load_meta(true)
	# Day 1, 14:30 -> 870 min -> daylight left = 1140 - 870 = 270 min = 4 h 30 min
	_reset_db("city:washington-dc", ["hood:washington-dc:national-mall"], 870)
	_seed_party_67pct()
	var main_dc: Node2D = MainScript.new()
	var mv_dc: Node = main_dc.distort_to_place("city:washington-dc", true, self)
	if mv_dc == null:
		_cleanup([main_dc]); return _fail("(a): DC distort_to_place failed")
	mv_dc.get_player_walker().live_input_enabled = false
	mv_dc.get_world_clock().set_minutes(870, true)

	var wm_door := _find_door(mv_dc, "hood:washington-dc:national-mall", "dc:washington-monument")
	var iv_wm: InteriorView = main_dc.enter_interior_from_map(mv_dc, "dc:washington-monument", {
		"place_id": "city:washington-dc",
		"return_area_id": "hood:washington-dc:national-mall",
		"return_x": wm_door.x,
		"return_y": wm_door.y + 1,
	}, 0, Vector2i(-1, -1), "N", self)
	if iv_wm == null:
		_cleanup([mv_dc, main_dc]); return _fail("(a): enter dc:washington-monument failed")
	var w_wm := iv_wm.get_player_walker()
	w_wm.live_input_enabled = false
	var mat_tile := w_wm.grid_pos
	var exp_min := NeighbourhoodProgress.waypost_minutes_from_area("city:washington-dc", "hood:washington-dc:national-mall", false)
	var exp_line := "Leave? Camp is %d min away, with 4 h 30 min of daylight left. Party HP: 67%%." % exp_min

	# Step South off mat -> prompt opens with exact line, YES chosen first, walker locked, still inside!
	_step_walker(w_wm, Vector2i(0, 1))
	if mv_dc.visible:
		_cleanup([iv_wm, mv_dc, main_dc]); return _fail("(a): dc:washington-monument left immediately instead of opening leave prompt")
	var lp := iv_wm.get_leave_prompt()
	if lp == null or not lp.visible:
		_cleanup([iv_wm, mv_dc, main_dc]); return _fail("(a): dc:washington-monument leave prompt not visible")
	if int(lp.call("get_selected_index")) != 0:
		_cleanup([iv_wm, mv_dc, main_dc]); return _fail("(a): YES must be selected first, got %d" % int(lp.call("get_selected_index")))
	if str(lp.call("get_prompt_text")) != exp_line:
		_cleanup([iv_wm, mv_dc, main_dc]); return _fail("(a): exact prompt mismatch:\n  got:  '%s'\n  want: '%s'" % [str(lp.call("get_prompt_text")), exp_line])
	if w_wm.input_enabled:
		_cleanup([iv_wm, mv_dc, main_dc]); return _fail("(a): walker input remained enabled while leave prompt was open")

	# NO keeps player on the floor-0 mat and unlocks input; stepping South again asks again!
	lp.call("cancel")
	if lp.visible or mv_dc.visible or w_wm.grid_pos != mat_tile or not w_wm.input_enabled:
		_cleanup([iv_wm, mv_dc, main_dc]); return _fail("(a): NO did not keep player on mat with input unlocked")
	_step_walker(w_wm, Vector2i(0, 1))
	if mv_dc.visible or not lp.visible or str(lp.call("get_prompt_text")) != exp_line:
		_cleanup([iv_wm, mv_dc, main_dc]); return _fail("(a): second South step after NO did not reopen leave prompt")

	# YES leaves cleanly onto exterior doorstep!
	(lp.call("get_yes_button") as Button).pressed.emit()
	if not mv_dc.visible or mv_dc.process_mode != Node.PROCESS_MODE_INHERIT or mv_dc.get_player_walker().facing != "S":
		_cleanup([iv_wm, mv_dc, main_dc]); return _fail("(a): YES did not exit dc:washington-monument cleanly")
	_cleanup([mv_dc, main_dc])

	# Also verify a Philadelphia signature interior (philadelphia:franklin-institute) prompts & obeys NO/YES!
	_reset_db("city:philadelphia", ["hood:philadelphia:logan-square"], 870)
	_seed_party_67pct()
	var main_phl: Node2D = MainScript.new()
	var mv_phl: Node = main_phl.distort_to_place("city:philadelphia", true, self)
	if mv_phl == null:
		_cleanup([main_phl]); return _fail("(a): Philadelphia distort_to_place failed")
	mv_phl.get_player_walker().live_input_enabled = false
	mv_phl.get_world_clock().set_minutes(870, true)
	var fi_door := _find_door(mv_phl, "hood:philadelphia:logan-square", "philadelphia:franklin-institute")
	var iv_fi: InteriorView = main_phl.enter_interior_from_map(mv_phl, "philadelphia:franklin-institute", {
		"place_id": "city:philadelphia",
		"return_area_id": "hood:philadelphia:logan-square",
		"return_x": fi_door.x,
		"return_y": fi_door.y + 1,
	}, 0, Vector2i(-1, -1), "N", self)
	if iv_fi == null:
		_cleanup([mv_phl, main_phl]); return _fail("(a): enter philadelphia:franklin-institute failed")
	var w_fi := iv_fi.get_player_walker()
	w_fi.live_input_enabled = false
	var fi_min := NeighbourhoodProgress.waypost_minutes_from_area("city:philadelphia", "hood:philadelphia:logan-square", false)
	var fi_line := "Leave? Camp is %d min away, with 4 h 30 min of daylight left. Party HP: 67%%." % fi_min
	_step_walker(w_fi, Vector2i(0, 1))
	var lp_fi := iv_fi.get_leave_prompt()
	if mv_phl.visible or lp_fi == null or not lp_fi.visible or str(lp_fi.call("get_prompt_text")) != fi_line:
		_cleanup([iv_fi, mv_phl, main_phl]); return _fail("(a): philadelphia:franklin-institute prompt mismatch: '%s'" % (str(lp_fi.call("get_prompt_text")) if lp_fi != null else "null"))
	(lp_fi.call("get_no_button") as Button).pressed.emit()
	if mv_phl.visible or lp_fi.visible:
		_cleanup([iv_fi, mv_phl, main_phl]); return _fail("(a): philadelphia:franklin-institute NO failed")
	_step_walker(w_fi, Vector2i(0, 1))
	(lp_fi.call("get_yes_button") as Button).pressed.emit()
	if not mv_phl.visible:
		_cleanup([iv_fi, mv_phl, main_phl]); return _fail("(a): philadelphia:franklin-institute YES did not leave")
	_cleanup([mv_phl, main_phl])
	return true

func _case_b_bicycle_minutes_only_and_dark_forms() -> bool:
	_reset_db("city:washington-dc", ["hood:washington-dc:georgetown"], 870)
	_seed_party_67pct()
	var clk := WorldClock.new()
	var iv := InteriorView.new(); add_child(iv)
	iv.load_interior("dc:georgetown-ruins", 0, "", true)
	iv.enable_walking(Vector2i(-1, -1), "N", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:georgetown", "return_x": 40, "return_y": 52}, clk, DB)
	var w := iv.get_player_walker(); w.live_input_enabled = false

	var foot_min := NeighbourhoodProgress.waypost_minutes_from_area("city:washington-dc", "hood:washington-dc:georgetown", false)
	var bike_min := NeighbourhoodProgress.waypost_minutes_from_area("city:washington-dc", "hood:washington-dc:georgetown", true)

	# 1. Minutes-only on foot: 18:15 (1095 min) -> 45 min of daylight left
	clk.set_minutes(1095, true)
	_step_walker(w, Vector2i(0, 1))
	var lp := iv.get_leave_prompt()
	var want_min_foot := "Leave? Camp is %d min away, with 45 min of daylight left. Party HP: 67%%." % foot_min
	if str(lp.call("get_prompt_text")) != want_min_foot:
		_cleanup([iv]); return _fail("(b): foot minutes-only mismatch: got '%s', want '%s'" % [str(lp.call("get_prompt_text")), want_min_foot])
	lp.call("cancel")

	# 2. After dark on foot: 19:00 (1140 min) -> 0 daylight
	clk.set_minutes(1140, true)
	_step_walker(w, Vector2i(0, 1))
	var want_dark_foot := "Leave? Camp is %d min away, and it's dark out. Party HP: 67%%." % foot_min
	if str(lp.call("get_prompt_text")) != want_dark_foot:
		_cleanup([iv]); return _fail("(b): foot dark mismatch: got '%s', want '%s'" % [str(lp.call("get_prompt_text")), want_dark_foot])
	lp.call("cancel")

	# 3. Grant Bicycle (item 427, pocket 8) -> test hours+min, minutes-only, and dark forms!
	DB.set_inventory_item(8, 427, 1)
	clk.set_minutes(870, true) # 14:30 -> 4 h 30 min
	_step_walker(w, Vector2i(0, 1))
	var want_bike_hm := "Leave? Camp is %d min away by bicycle, with 4 h 30 min of daylight left. Party HP: 67%%." % bike_min
	if str(lp.call("get_prompt_text")) != want_bike_hm:
		_cleanup([iv]); return _fail("(b): bicycle h+m mismatch: got '%s', want '%s'" % [str(lp.call("get_prompt_text")), want_bike_hm])
	lp.call("cancel")

	clk.set_minutes(1095, true) # 18:15 -> 45 min
	_step_walker(w, Vector2i(0, 1))
	var want_bike_m := "Leave? Camp is %d min away by bicycle, with 45 min of daylight left. Party HP: 67%%." % bike_min
	if str(lp.call("get_prompt_text")) != want_bike_m:
		_cleanup([iv]); return _fail("(b): bicycle minutes-only mismatch: got '%s', want '%s'" % [str(lp.call("get_prompt_text")), want_bike_m])
	lp.call("cancel")

	clk.set_minutes(1320, true) # 22:00 -> dark
	_step_walker(w, Vector2i(0, 1))
	var want_bike_dark := "Leave? Camp is %d min away by bicycle, and it's dark out. Party HP: 67%%." % bike_min
	if str(lp.call("get_prompt_text")) != want_bike_dark:
		_cleanup([iv]); return _fail("(b): bicycle dark mismatch: got '%s', want '%s'" % [str(lp.call("get_prompt_text")), want_bike_dark])
	lp.call("cancel")

	# Boundary check: 60 min -> "1 h 0 min", 59 min -> "59 min", and 2-line wrap fit in EmeraldYesNoPrompt (328 px)
	var b60 := InteriorView.format_leave_prompt_line({"minutes_to_camp": 15, "has_bicycle": false, "daylight_minutes_left": 60, "party_avg_hp_pct": 100})
	var b59 := InteriorView.format_leave_prompt_line({"minutes_to_camp": 15, "has_bicycle": false, "daylight_minutes_left": 59, "party_avg_hp_pct": 100})
	if b60 != "Leave? Camp is 15 min away, with 1 h 0 min of daylight left. Party HP: 100%.":
		_cleanup([iv]); return _fail("(b): 60-min boundary mismatch: '%s'" % b60)
	if b59 != "Leave? Camp is 15 min away, with 59 min of daylight left. Party HP: 100%.":
		_cleanup([iv]); return _fail("(b): 59-min boundary mismatch: '%s'" % b59)
	var longest := InteriorView.format_leave_prompt_line({"minutes_to_camp": 25, "has_bicycle": true, "daylight_minutes_left": 839, "party_avg_hp_pct": 100})
	for nr in [true, false]:
		var wrapped := EmeraldFont.wrap_lines(longest, 328, "normal", InteriorView.AssetDB.DEFAULT_CACHE_DIR, bool(nr))
		if wrapped.size() > 2:
			_cleanup([iv]); return _fail("(b): longest leave prompt exceeded 2 lines (no_rom=%s, %d): %s" % [str(nr), wrapped.size(), str(wrapped)])
	_cleanup([iv])
	return true

func _case_c_house_and_non_clearable_leave_immediately() -> bool:
	# 1. Ordinary DC house leaves at once with zero prompt
	_reset_db("city:washington-dc", ["hood:washington-dc:dupont-circle"], 870)
	_seed_party_67pct()
	var main_h: Node2D = MainScript.new()
	var mv_h: Node = main_h.distort_to_place("city:washington-dc", true, self)
	if mv_h == null:
		_cleanup([main_h]); return _fail("(c): DC distort_to_place failed")
	mv_h.get_player_walker().live_input_enabled = false
	var h_door := _find_door(mv_h, "hood:washington-dc:dupont-circle", "dc:dc-brownstone-w")
	var iv_h: InteriorView = main_h.enter_interior_from_map(mv_h, "dc:dc-brownstone-w", {
		"place_id": "city:washington-dc",
		"return_area_id": "hood:washington-dc:dupont-circle",
		"return_x": h_door.x,
		"return_y": h_door.y + 1,
	}, 0, Vector2i(-1, -1), "N", self)
	if iv_h == null:
		_cleanup([mv_h, main_h]); return _fail("(c): enter dc:dc-brownstone-w failed")
	var w_h := iv_h.get_player_walker(); w_h.live_input_enabled = false
	_step_walker(w_h, Vector2i(0, 1))
	if not mv_h.visible:
		_cleanup([iv_h, mv_h, main_h]); return _fail("(c): ordinary house did not leave immediately")
	_cleanup([mv_h, main_h])

	# 2. Philadelphia's non-clearable famous building (reading-terminal) also leaves at once
	_reset_db("city:philadelphia", ["hood:philadelphia:market-east"], 870)
	_seed_party_67pct()
	var main_rt: Node2D = MainScript.new()
	var mv_rt: Node = main_rt.distort_to_place("city:philadelphia", true, self)
	if mv_rt == null:
		_cleanup([main_rt]); return _fail("(c): Philadelphia distort_to_place failed")
	mv_rt.get_player_walker().live_input_enabled = false
	var rt_door := _find_door(mv_rt, "hood:philadelphia:market-east", "philadelphia:reading-terminal")
	var iv_rt: InteriorView = main_rt.enter_interior_from_map(mv_rt, "philadelphia:reading-terminal", {
		"place_id": "city:philadelphia",
		"return_area_id": "hood:philadelphia:market-east",
		"return_x": rt_door.x,
		"return_y": rt_door.y + 1,
	}, 0, Vector2i(-1, -1), "N", self)
	if iv_rt == null:
		_cleanup([mv_rt, main_rt]); return _fail("(c): enter philadelphia:reading-terminal failed")
	var w_rt := iv_rt.get_player_walker(); w_rt.live_input_enabled = false
	_step_walker(w_rt, Vector2i(0, 1))
	if not mv_rt.visible:
		_cleanup([iv_rt, mv_rt, main_rt]); return _fail("(c): philadelphia:reading-terminal did not leave immediately")
	_cleanup([mv_rt, main_rt])
	return true

func _case_d_dropped_bag_countdown_outdoor_and_indoor() -> bool:
	# 1. Outdoors (MapView): drop on Day 4 -> "3 DAYS", Day 5 -> "2 DAYS", Day 6 -> "1 DAY", Day 7 -> expired & gone
	_reset_db("city:washington-dc", ["hood:washington-dc:georgetown", "hood:washington-dc:national-mall"], 3 * 1440 + 600)
	_seed_party_67pct()
	DB.add_inventory_item(2, 17, 3)
	ExpeditionRecovery.blackout_to_home(DB, {
		"place_id": "city:washington-dc",
		"area_id": "hood:washington-dc:georgetown",
		"tile_x": 40,
		"tile_y": 52,
		"game_day": 4,
	})
	var mv := MapViewScene.instantiate(); mv.set_force_no_rom(true); add_child(mv)
	if not mv.load_place("city:washington-dc", true):
		_cleanup([mv]); return _fail("(d): MapView.load_place failed")
	mv.get_player_walker().live_input_enabled = false
	mv.get_world_clock().set_minutes(3 * 1440 + 600, true) # Day 4
	mv.sync_bag_cache_state(false)

	var err_o3 := _check_tag_visuals(mv.get_bag_cache_countdown_tag(), mv.get_bag_cache_marker_sprite(), "outdoor day4")
	if not err_o3.is_empty():
		_cleanup([mv]); return _fail("(d): " + err_o3)
	if mv.get_bag_cache_countdown_text() != "3 DAYS":
		_cleanup([mv]); return _fail("(d): outdoor day4 expected '3 DAYS', got '%s'" % mv.get_bag_cache_countdown_text())
	if mv._walk_hud_label != null and mv._walk_hud_label.text.find("DAY") >= 0:
		_cleanup([mv]); return _fail("(d): countdown leaked onto outdoor HUD: '%s'" % mv._walk_hud_label.text)
	var bytes_o3: PackedByteArray = (mv.get_bag_cache_countdown_tag() as Sprite2D).texture.get_image().get_data()

	# Advance to Day 5 via live day-change hook (refresh_time_of_day_and_hud)
	mv.get_world_clock().set_minutes(4 * 1440 + 600, true) # Day 5
	mv.refresh_time_of_day_and_hud()
	if mv.get_bag_cache_countdown_text() != "2 DAYS":
		_cleanup([mv]); return _fail("(d): outdoor day5 expected '2 DAYS', got '%s'" % mv.get_bag_cache_countdown_text())
	var bytes_o2: PackedByteArray = (mv.get_bag_cache_countdown_tag() as Sprite2D).texture.get_image().get_data()
	if bytes_o2 == bytes_o3:
		_cleanup([mv]); return _fail("(d): outdoor tag texture did not redraw between 3 DAYS and 2 DAYS")

	# Advance to Day 6
	mv.get_world_clock().set_minutes(5 * 1440 + 600, true) # Day 6
	mv.refresh_time_of_day_and_hud()
	if mv.get_bag_cache_countdown_text() != "1 DAY":
		_cleanup([mv]); return _fail("(d): outdoor day6 expected '1 DAY', got '%s'" % mv.get_bag_cache_countdown_text())
	var bytes_o1: PackedByteArray = (mv.get_bag_cache_countdown_tag() as Sprite2D).texture.get_image().get_data()
	if bytes_o1 == bytes_o2:
		_cleanup([mv]); return _fail("(d): outdoor tag texture did not redraw between 2 DAYS and 1 DAY")

	# Advance to Day 7 -> expired, marker & tag cleared
	mv.get_world_clock().set_minutes(6 * 1440 + 600, true) # Day 7
	mv.refresh_time_of_day_and_hud()
	if mv.get_bag_cache_marker_sprite() != null or mv.get_bag_cache_countdown_tag() != null or not mv.get_bag_cache_countdown_text().is_empty():
		_cleanup([mv]); return _fail("(d): outdoor day7 expiry did not clear countdown tag")

	# 2. Indoors (InteriorView): drop on Day 4 in dc:washington-monument 1F -> "3 DAYS", "2 DAYS", "1 DAY", then recover -> gone
	DB.add_inventory_item(3, 4, 5)
	mv.get_world_clock().set_minutes(3 * 1440 + 600, true) # Day 4
	ExpeditionRecovery.blackout_to_home(DB, {
		"place_id": "city:washington-dc",
		"area_id": "hood:washington-dc:national-mall",
		"interior_id": "dc:washington-monument",
		"floor_id": "1F",
		"tile_x": 8,
		"tile_y": 9,
		"game_day": 4,
	})
	var iv := InteriorView.new(); add_child(iv)
	iv.load_interior("dc:washington-monument", 0, "", true)
	iv.enable_walking(Vector2i(8, 10), "N", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:national-mall", "return_x": 33, "return_y": 53}, mv.get_world_clock(), DB)
	iv.get_player_walker().live_input_enabled = false

	var err_i3 := _check_tag_visuals(iv.get_bag_cache_countdown_tag(), iv.get_bag_cache_marker_sprite(), "indoor day4")
	if not err_i3.is_empty():
		_cleanup([iv, mv]); return _fail("(d): " + err_i3)
	if iv.get_bag_cache_countdown_text() != "3 DAYS":
		_cleanup([iv, mv]); return _fail("(d): indoor day4 expected '3 DAYS', got '%s'" % iv.get_bag_cache_countdown_text())
	var bytes_i3 := iv.get_bag_cache_countdown_tag().texture.get_image().get_data()

	# Advance to Day 5 via live _process day-change hook
	mv.get_world_clock().set_minutes(4 * 1440 + 600, true)
	iv._process(0.016)
	if iv.get_bag_cache_countdown_text() != "2 DAYS":
		_cleanup([iv, mv]); return _fail("(d): indoor day5 expected '2 DAYS', got '%s'" % iv.get_bag_cache_countdown_text())
	if iv.get_bag_cache_countdown_tag().texture.get_image().get_data() == bytes_i3:
		_cleanup([iv, mv]); return _fail("(d): indoor tag texture did not redraw on day 5")

	# Advance to Day 6 via live _process day-change hook
	mv.get_world_clock().set_minutes(5 * 1440 + 600, true)
	iv._process(0.016)
	if iv.get_bag_cache_countdown_text() != "1 DAY":
		_cleanup([iv, mv]); return _fail("(d): indoor day6 expected '1 DAY', got '%s'" % iv.get_bag_cache_countdown_text())

	# Recover bag by interacting facing (8, 9) -> marker & countdown tag removed cleanly
	if not iv.trigger_interact_for_walker():
		_cleanup([iv, mv]); return _fail("(d): indoor bag recovery failed")
	if iv.get_bag_cache_marker_sprite() != null or iv.get_bag_cache_countdown_tag() != null or not iv.get_bag_cache_countdown_text().is_empty():
		_cleanup([iv, mv]); return _fail("(d): indoor countdown tag remained after bag recovery")

	_cleanup([iv, mv])
	return true

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return _fail("DB.assert_test_safe failed")
	if not _case_a_signature_prompt_no_and_yes():
		return false
	if not _case_b_bicycle_minutes_only_and_dark_forms():
		return false
	if not _case_c_house_and_non_clearable_leave_immediately():
		return false
	if not _case_d_dropped_bag_countdown_outdoor_and_indoor():
		return false
	print("[LEAVE PROMPT TEST OK] a_signature_prompt=PASS b_forms_bike_min_dark=PASS c_house_immediate=PASS d_bag_countdown_out_in=PASS")
	return true
