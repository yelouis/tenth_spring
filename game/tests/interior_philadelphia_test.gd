extends Node

## game/tests/interior_philadelphia_test.gd — Philadelphia 7 Interiors (10 Floors), SHA-256 Pins & Clear Rules (Item 183 / M245 / F170, Item 236)
## Contract: docs/agent_execution_guide.md §3.5, docs/implementation_plan_caricature_rollout.md §6.3, docs/content_philadelphia_talk.md §6.8

const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const DistortionFields := preload("res://world/distortion_fields.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const InteriorView := preload("res://world/interior/interior_view.gd")
const InteriorClearService := preload("res://explore/interior_clear_service.gd")
const AssetDB := preload("res://rom/asset_db.gd")

const TEST_ROOT := "user://test/interior_philadelphia_test"
const CACHE_EMPTY := "user://test/interior_philadelphia_test/cache_empty"
const TEST_DB_PATH := "user://test/interior_philadelphia_test/test.db"
const TEST_TMP_PATH := "user://test/interior_philadelphia_test/test.db.tmp"

const PINNED_SHA256: Dictionary = {
	"res://data/interiors/philadelphia/eastern-state.json": "399d2912e9603635c209256b9830ba12b25152c9c184c7a007f9346ef083a7fe",
	"res://data/interiors/philadelphia/franklin-institute.json": "c568c025b0e9b1b39d430e581b685498ccc6e21357ebe72aab7618eeddd3fa98",
	"res://data/interiors/philadelphia/independence-hall.json": "578d0986195e10cda136583a5103a6e0a49d81ca5185b8aa39f3cad23190925e",
	"res://data/interiors/philadelphia/museum-of-art.json": "b4968955b0df6ba779851a2cb08e7fb78697ea17245b120f1bba6c9e4b3451c5",
	"res://data/interiors/philadelphia/reading-terminal.json": "361a777cccdd0030a39de6c554fc73fb8e38543357494a1681c9a3be46ffa21a",
	"res://data/interiors/philadelphia/university-city-hospital.json": "1c66f3ee840a0eaf160e93f54009ca44438ae8443f04122f37bd9cb1fc020a7a",
	"res://data/interiors/philadelphia/wissahickon-mill.json": "607b85b5a605745a46bec28a8f367f000ee59baa01bb73827fb3402a28013416",
}

const EXPECTED_FLOOR_COUNTS: Dictionary = {
	"philadelphia:eastern-state": 2,
	"philadelphia:franklin-institute": 2,
	"philadelphia:independence-hall": 2,
	"philadelphia:museum-of-art": 1,
	"philadelphia:reading-terminal": 1,
	"philadelphia:university-city-hospital": 1,
	"philadelphia:wissahickon-mill": 1,
}

const EXPECTED_CLEAR_LINES: Dictionary = {
	"philadelphia:eastern-state": "You've thrown the row lever and read the punishment book in Eastern State Penitentiary's Klondike.",
	"philadelphia:franklin-institute": "You've set the three counterweights and opened the case of the Franklin Institute's great clock.",
	"philadelphia:museum-of-art": "You've turned the last mirror and lit the far gallery of the Philadelphia Museum of Art.",
	"philadelphia:independence-hall": "You've rung the three bells and reached the desk in Independence Hall's Assembly Room.",
	"philadelphia:university-city-hospital": "You've unlocked the sealed ward and reached the Old Hospital's keystone pedestal.",
	"philadelphia:wissahickon-mill": "You've opened the mill race sluice and reached the Old Mill's keystone pedestal.",
}

func _rm_tree(path: String) -> void:
	var g := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(g):
		return
	var da := DirAccess.open(g)
	if da == null:
		return
	da.list_dir_begin()
	var nm := da.get_next()
	while nm != "":
		if nm != "." and nm != "..":
			var sub := g.path_join(nm)
			if da.current_is_dir():
				_rm_tree(sub)
			else:
				DirAccess.remove_absolute(sub)
		nm = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(g)

func _cleanup() -> void:
	Neighbourhoods.set_config_path_for_tests("")
	AssetDB.clear_tile_atlas_cache()
	DB.close()
	_rm_tree(TEST_ROOT)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _step_walker(walker: PlayerWalker, dir: Vector2i) -> void:
	var f := PlayerWalker.dir_vec_to_facing(dir)
	if walker.facing != f:
		walker.place_at(walker.grid_pos, f, false)
	walker.step_simulation(0.01, dir, false)
	walker.step_simulation(PlayerWalker.walk_step_duration(), Vector2i.ZERO, false)

func _finish_slide(walker: PlayerWalker) -> void:
	var guard := 0
	while walker.is_moving() and guard < 200:
		walker.step_simulation(0.05, Vector2i.ZERO, false)
		guard += 1

func _walk_indoor_bfs(iv: InteriorView, target: Vector2i) -> bool:
	var w := iv.get_player_walker()
	if w == null:
		return false
	w.live_input_enabled = false
	var start := w.grid_pos
	if start == target:
		return true
	var fsize := iv.get_floor_size()
	var fd: Dictionary = iv._compiled["floors"][iv.get_floor_index()]
	var avoid_tr := {}
	for trk in ["stairs", "warps"]:
		for tr_v in (fd.get(trk, []) as Array):
			if tr_v is Dictionary:
				var ta: Variant = InteriorMap._parse_vec2i((tr_v as Dictionary).get("at", null))
				if ta is Vector2i and (ta as Vector2i) != target:
					avoid_tr[ta as Vector2i] = true
	var queue: Array[Vector2i] = [start]
	var prev: Dictionary = {start: start}
	var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var head := 0
	var found := false
	while head < queue.size():
		var cur := queue[head]
		head += 1
		if cur == target:
			found = true
			break
		for dv in dirs:
			var np := cur + dv
			if np.x < 0 or np.x >= fsize.x or np.y < 0 or np.y >= fsize.y or prev.has(np) or avoid_tr.has(np):
				continue
			if iv.is_tile_passable_for_walker(np.x, np.y):
				prev[np] = cur
				queue.append(np)
	if not found:
		return false
	var path: Array[Vector2i] = []
	var c := target
	while c != start:
		path.append(c)
		c = prev[c] as Vector2i
	path.reverse()
	var prev_p := start
	for p in path:
		_step_walker(w, p - prev_p)
		_finish_slide(w)
		prev_p = p
	return iv.get_player_walker().grid_pos == target

func _open_interior(iid: String, fl: int = 0) -> InteriorView:
	var iv := InteriorView.new()
	add_child(iv)
	iv.load_interior(iid, fl, CACHE_EMPTY, true)
	iv.enable_walking(Vector2i(-1, -1), "N", {"place_id": "city:philadelphia"}, null, DB)
	iv.get_player_walker().live_input_enabled = false
	return iv

func _drop_interior(iv: InteriorView) -> void:
	if iv != null and is_instance_valid(iv):
		if iv.get_parent() != null:
			iv.get_parent().remove_child(iv)
		iv.free()

func _check_haunted_rendering() -> String:
	const HAUNTED_CASES := [
		{"iid": "philadelphia:university-city-hospital", "floor": 0, "sample_cell": Vector2i(7, 7)},
		{"iid": "philadelphia:wissahickon-mill", "floor": 0, "sample_cell": Vector2i(8, 7)},
	]
	var black := Color8(0, 0, 0, 255)
	for hc in HAUNTED_CASES:
		var iid := str(hc["iid"])
		var iv := InteriorView.new()
		add_child(iv)
		var ok := iv.load_interior(iid, int(hc["floor"]), CACHE_EMPTY, true)
		if not ok:
			_drop_interior(iv)
			return "Haunted load failed for %s" % iid
		var fsz := iv.get_floor_size()
		var ww := float(fsz.x * InteriorView.TILE_PX)
		var wh := float(fsz.y * InteriorView.TILE_PX)
		for pt in [Vector2(-16.0, -16.0), Vector2(ww + 16.0, -16.0), Vector2(-16.0, wh + 16.0), Vector2(ww + 16.0, wh + 16.0)]:
			var got := iv.sample_rendered_pixel_at_world(pt)
			if got != black:
				_drop_interior(iv)
				return "Haunted surround failed on %s at %s: got RGB(%d,%d,%d)" % [iid, str(pt), got.r8, got.g8, got.b8]
		var sc := hc["sample_cell"] as Vector2i
		var room_pt := Vector2(float(sc.x * InteriorView.TILE_PX) + 16.0, float(sc.y * InteriorView.TILE_PX) + 16.0)
		var untinted := iv.get_untinted_base_pixel_at_world(room_pt)
		var tinted := iv.sample_rendered_pixel_at_world(room_pt)
		_drop_interior(iv)
		if tinted == untinted:
			return "Haunted room tint failed on %s at %s" % [iid, str(room_pt)]
	return ""

func _check_roster_and_ready_on() -> String:
	if not Neighbourhoods.has_city("city:philadelphia"):
		return "city:philadelphia missing from canonical neighbourhoods.json"
	if not Neighbourhoods.is_ready("city:philadelphia"):
		return "city:philadelphia must be ready=true from Item 186 onward"
	var areas := Neighbourhoods.areas_of("city:philadelphia")
	if areas.size() != 20:
		return "Expected 20 Philadelphia areas (camp + 8 hoods + 11 route legs), got %d" % areas.size()
	var routes := Neighbourhoods.routes_of("city:philadelphia")
	if routes.size() != 10:
		return "Expected 10 Philadelphia routes, got %d" % routes.size()
	var nh_doc := JSON.parse_string(FileAccess.get_file_as_string("res://config/neighbourhoods.json")) as Dictionary
	var nh_cities: Array = nh_doc.get("cities", []) as Array
	for ci in range(nh_cities.size()):
		if nh_cities[ci] is Dictionary and str((nh_cities[ci] as Dictionary).get("place_id", "")) == "city:pittsburgh":
			var c_copy: Dictionary = (nh_cities[ci] as Dictionary).duplicate(true)
			c_copy["ready"] = false
			nh_cities[ci] = c_copy
	nh_doc["cities"] = nh_cities
	var unready_path := TEST_ROOT + "/pit_unready_nh.json"
	var abs_unready := ProjectSettings.globalize_path(unready_path)
	DirAccess.make_dir_recursive_absolute(abs_unready.get_base_dir())
	var ufh := FileAccess.open(abs_unready, FileAccess.WRITE)
	if ufh == null:
		return "Failed to write temp unready roster"
	ufh.store_string(JSON.stringify(nh_doc))
	ufh.close()
	Neighbourhoods.set_config_path_for_tests(unready_path)
	var df := DistortionFields.get_active_city_field(12345, 480, "city:pittsburgh", ["hood:pittsburgh:downtown"], 0)
	Neighbourhoods.set_config_path_for_tests("")
	DirAccess.remove_absolute(abs_unready)
	if bool(df.get("active", false)):
		return "DistortionFields.get_active_city_field returned active=true for unready city:pittsburgh"
	return ""

func _check_seven_interiors_and_pins() -> String:
	var paths := InteriorMap.list_place_interior_paths("city:philadelphia")
	if paths.size() != 7:
		return "Expected 7 Philadelphia interior JSON files, found %d" % paths.size()
	var total_floors := 0
	for p in paths:
		if not PINNED_SHA256.has(p):
			return "Missing SHA-256 pin for %s" % p
		var actual_sha := FileAccess.get_sha256(p)
		if actual_sha != str(PINNED_SHA256[p]):
			return "SHA-256 mismatch for %s: expected %s, got %s" % [p, str(PINNED_SHA256[p]), actual_sha]
		var doc := InteriorMap.load_json(p)
		if doc.is_empty():
			return "Failed to parse JSON at %s" % p
		var res := InteriorCheck.compile_and_check(doc)
		if not bool(res.get("ok", false)) or not bool(res.get("i10a_ok", false)) or not bool(res.get("i10b_ok", false)):
			return "Interior %s failed I1..I10: %s" % [p, InteriorCheck.format_summary(res)]
		if int(res.get("art_pending", -1)) != 0:
			return "Interior %s has art_pending != 0" % p
		var iid := str(res.get("id", ""))
		var fcount := int(res.get("floors", 0))
		if int(EXPECTED_FLOOR_COUNTS.get(iid, -1)) != fcount:
			return "Interior %s expected %d floors, got %d" % [iid, int(EXPECTED_FLOOR_COUNTS.get(iid, -1)), fcount]
		total_floors += fcount
		for fi in range(fcount):
			var iv := InteriorView.new()
			add_child(iv)
			var ok_fb := iv.load_interior(iid, fi, CACHE_EMPTY, true)
			var src_fb := iv.get_atlas_source_kind()
			var fsz := iv.get_floor_size()
			_drop_interior(iv)
			if not ok_fb or src_fb != "fallback" or fsz.x < 12 or fsz.y < 10:
				return "Fallback InteriorView build failed on %s floor %d" % [iid, fi]
	if total_floors != 10:
		return "Expected 10 total Philadelphia interior floors, got %d" % total_floors
	return _check_haunted_rendering()

func _check_interiors_meta_and_live_clears() -> String:
	InteriorClearService.load_meta(true)
	var phl_meta_ids := InteriorClearService.list_meta_interior_ids_for_place("city:philadelphia")
	if phl_meta_ids.size() != 6:
		return "Expected 6 clearable Philadelphia interiors in interiors_meta.json, got %d" % phl_meta_ids.size()
	if InteriorClearService.is_clearable_interior("philadelphia:reading-terminal"):
		return "philadelphia:reading-terminal must NOT have a clear rule"

	var roster_hoods: Dictionary = {}
	var phl_city := Neighbourhoods.city("city:philadelphia")
	for h_v in (phl_city.get("neighbourhoods", []) as Array):
		if h_v is Dictionary:
			roster_hoods[str((h_v as Dictionary).get("id", ""))] = true

	for iid in phl_meta_ids:
		var md := InteriorClearService.get_interior_meta(iid)
		var aid := str(md.get("area_id", ""))
		if not roster_hoods.has(aid):
			return "interiors_meta.json entry %s has area_id '%s' not in Philadelphia roster" % [iid, aid]
		var exp_line := str(EXPECTED_CLEAR_LINES.get(iid, ""))
		if str(md.get("clear_line", "")) != exp_line:
			return "interiors_meta.json clear_line mismatch for %s" % iid

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return "DB.assert_test_safe failed"
	DB.init_db()

	var clear_plans: Array[Dictionary] = [
		{
			"iid": "philadelphia:franklin-institute",
			"switches": [
				{"stand": Vector2i(3, 15), "face": "N", "gate": "gate_hall_2"},
				{"stand": Vector2i(18, 9), "face": "N", "gate": "gate_hall_3"},
				{"stand": Vector2i(3, 4), "face": "N", "gate": "gate_clock_case"},
			],
			"stair_approach": Vector2i(18, 2),
			"stair_step": Vector2i(0, -1),
			"expect_floor": 1,
			"cap_stand": Vector2i(9, 5),
			"cap_face": "N",
		},
		{
			"iid": "philadelphia:museum-of-art",
			"switches": [
				{"stand": Vector2i(3, 15), "face": "N", "gate": "gate_gallery_2"},
				{"stand": Vector2i(18, 9), "face": "N", "gate": "gate_gallery_3"},
			],
			"cap_stand": Vector2i(10, 4),
			"cap_face": "N",
		},
		{
			"iid": "philadelphia:eastern-state",
			"switches": [
				{"stand": Vector2i(1, 11), "face": "N", "gate": "gate_klondike"},
			],
			"stair_approach": Vector2i(10, 2),
			"stair_step": Vector2i(0, -1),
			"expect_floor": 1,
			"cap_stand": Vector2i(13, 11),
			"cap_face": "N",
		},
		{
			"iid": "philadelphia:independence-hall",
			"switches": [
				{"stand": Vector2i(3, 20), "face": "N", "gate": "gate_door_1"},
				{"stand": Vector2i(18, 15), "face": "N", "gate": "gate_door_2"},
				{"stand": Vector2i(3, 10), "face": "N", "gate": "gate_door_3"},
			],
			"cap_stand": Vector2i(10, 5),
			"cap_face": "N",
		},
		{
			"iid": "philadelphia:university-city-hospital",
			"switches": [
				{"stand": Vector2i(3, 10), "face": "N", "gate": "gate_ward_keystone"},
			],
			"cap_stand": Vector2i(9, 4),
			"cap_face": "N",
		},
		{
			"iid": "philadelphia:wissahickon-mill",
			"switches": [
				{"stand": Vector2i(2, 4), "face": "W", "gate": "gate_mill_keystone"},
			],
			"cap_stand": Vector2i(9, 4),
			"cap_face": "N",
		},
	]

	# Nothing waits in the prison's cellar while this test walks it: alpha_den_test plays its waking days (Item 246).
	DB.set_db_meta("alpha_dens", JSON.stringify({"eastern-state": {"caught": [784, 248]}}))

	for plan in clear_plans:
		var iid := str(plan["iid"])
		var md := InteriorClearService.get_interior_meta(iid)
		var doc := InteriorMap.load_json(InteriorMap.resolve_interior_path(iid))
		var compiled := InteriorMap.compile(doc)

		# Negative check: capstone inspection with gates shut must NOT clear.
		var pre := InteriorClearService.on_capstone_inspected(DB, iid, str(md["capstone_floor"]), int(md["capstone_stamp_id"]), 1, {}, compiled)
		if bool(pre.get("cleared", false)) or DB.is_interior_cleared(iid):
			return "Closed-gate capstone falsely cleared %s" % iid

		# Live InteriorView walk: flip every switch in order, confirm gate opens, then inspect capstone (F170).
		var iv := _open_interior(iid, 0)
		for sw_v in (plan["switches"] as Array):
			var sw: Dictionary = sw_v
			var sw_stand: Vector2i = sw["stand"]
			if not _walk_indoor_bfs(iv, sw_stand):
				_drop_interior(iv)
				return "Could not walk to switch stand %s in %s" % [str(sw_stand), iid]
			iv.get_player_walker().place_at(sw_stand, str(sw["face"]), false)
			if not iv.trigger_interact_for_walker():
				_drop_interior(iv)
				return "Switch interaction failed at %s in %s" % [str(sw_stand), iid]
			var dlg_sw := iv.get_dialogue_box()
			if dlg_sw != null and dlg_sw.visible:
				dlg_sw.close()
			var gid := str(sw["gate"])
			if not DB.is_gate_opened(iid, gid):
				_drop_interior(iv)
				return "Gate '%s' did not persist opened in %s" % [gid, iid]

		if plan.has("stair_approach"):
			var sa: Vector2i = plan["stair_approach"]
			if not _walk_indoor_bfs(iv, sa):
				_drop_interior(iv)
				return "Could not walk to stairs %s in %s" % [str(sa), iid]
			_step_walker(iv.get_player_walker(), plan["stair_step"] as Vector2i)
			_finish_slide(iv.get_player_walker())
			if iv.get_floor_index() != int(plan["expect_floor"]):
				_drop_interior(iv)
				return "Floor transition failed in %s (got floor %d)" % [iid, iv.get_floor_index()]

		var cap_stand: Vector2i = plan["cap_stand"]
		if not _walk_indoor_bfs(iv, cap_stand):
			_drop_interior(iv)
			return "Could not walk to capstone stand %s in %s" % [str(cap_stand), iid]
		iv.get_player_walker().place_at(cap_stand, str(plan["cap_face"]), false)
		var interacted := iv.trigger_interact_for_walker()
		var dlg := iv.get_dialogue_box()
		var lines: Array = dlg.get_all_lines() as Array if dlg != null else []
		if dlg != null and dlg.visible:
			dlg.close()
		_drop_interior(iv)

		if not interacted or not DB.is_interior_cleared(iid):
			return "Live capstone inspection failed to clear %s (interacted=%s cleared=%s)" % [iid, str(interacted), str(DB.is_interior_cleared(iid))]
		var exp_clear := str(EXPECTED_CLEAR_LINES[iid])
		if not lines.has(exp_clear):
			return "Clear line missing in dialogue for %s: expected '%s', got %s" % [iid, exp_clear, str(lines)]

	return ""

func run_test() -> bool:
	_cleanup()
	var errors: Array[String] = []
	for err in [
		_check_roster_and_ready_on(),
		_check_seven_interiors_and_pins(),
		_check_interiors_meta_and_live_clears(),
	]:
		if not err.is_empty():
			errors.append(err)
			push_error("FAIL [interior_philadelphia_test]: " + err)
	_cleanup()
	if not errors.is_empty():
		return false
	print("[INTERIOR PHILADELPHIA TEST OK] 7_interiors=PASS 10_floors=PASS 6_live_clears=PASS ready_on=PASS")
	return true
