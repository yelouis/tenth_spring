extends Node

## game/tests/interior_pittsburgh_test.gd — Item 205 (M267) / Item 208 (M298)
## Verifies city:pittsburgh roster (ready=true), all 5 signature/haunted interiors
## (I1-I10 + pinned SHA-256s + floor counts + falsifier), haunted dark surround/tint,
## interiors_meta.json rules, closed-gate refusal, and live headless InteriorView clears.

const AssetDB := preload("res://rom/asset_db.gd")
const DistortionFields := preload("res://world/distortion_fields.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const InteriorClearService := preload("res://explore/interior_clear_service.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorView := preload("res://world/interior/interior_view.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const PlayerWalker := preload("res://world/player_walker.gd")

const CACHE_EMPTY := "user://test/interior_pittsburgh_test/cache_empty"
const TEST_DB_PATH := "user://test/interior_pittsburgh_test.db"
const TEST_TMP_PATH := "user://test/interior_pittsburgh_test.db.tmp"

const EXPECTED_INTERIORS: Dictionary = {
	"pittsburgh:carrie-stoves": {
		"floors": 1,
		"haunted": true,
		"sha256": "920bbc3c97570e9ff0123648576daba4baa2584c36e4af9531deda8e139a011c",
	},
	"pittsburgh:cathedral-of-learning": {
		"floors": 3,
		"haunted": false,
		"sha256": "21b7dae85db7d318a7fc88f7c0a057bb415d18da59618e6e09ef36be8e473a4c",
	},
	"pittsburgh:duquesne-incline": {
		"floors": 2,
		"haunted": false,
		"sha256": "7e1274bab27deff85fe87a72b6d6037e98177fe71c3cdd39664d86d804edf0cf",
	},
	"pittsburgh:hot-metal-bridge": {
		"floors": 1,
		"haunted": false,
		"sha256": "69e6c8eaead95b3cc0843e36b7c6c19324b323d4c357d59ae0c4cca26d146051",
	},
	"pittsburgh:oakland-hospital": {
		"floors": 1,
		"haunted": true,
		"sha256": "434e67d6a3e51689d0b81e6823d98f0281cae0e144d4e292073fb23edd766805",
	},
}

const EXPECTED_CLEAR_LINES: Dictionary = {
	"pittsburgh:duquesne-incline": "You've balanced the Duquesne Incline's counterweights and set its great wheel turning.",
	"pittsburgh:cathedral-of-learning": "You've found the four classroom keys and opened the lectern in the last Nationality Room.",
	"pittsburgh:hot-metal-bridge": "You've thrown the Hot Metal Bridge's three track switches and reached its control cabin.",
	"pittsburgh:oakland-hospital": "You've raised the ward lift and reached the empty hospital's keystone pedestal.",
	"pittsburgh:carrie-stoves": "You've opened the stoves' damper and reached the hot-blast stoves' keystone pedestal.",
}


func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if fn != "." and fn != "..":
			var sub := dir_path.path_join(fn)
			if da.current_is_dir():
				_rm_tree(sub)
			else:
				DirAccess.remove_absolute(sub)
		fn = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(dir_path)


func _cleanup(nodes: Array = []) -> void:
	Neighbourhoods.set_config_path_for_tests("")
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	_rm_tree("user://test/interior_pittsburgh_test")
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _fail(msg: String, nodes: Array = []) -> bool:
	push_error("FAIL [interior_pittsburgh_test]: " + msg)
	_cleanup(nodes)
	return false


func _open_interior(iid: String, fl: int = 0) -> InteriorView:
	var iv := InteriorView.new()
	add_child(iv)
	iv.load_interior(iid, fl, CACHE_EMPTY, true)
	iv.enable_walking(Vector2i(-1, -1), "N", {"place_id": "city:pittsburgh"}, null, DB)
	var w := iv.get_player_walker()
	if w != null:
		w.live_input_enabled = false
	return iv


func _drop_interior(iv: InteriorView) -> void:
	if iv != null and is_instance_valid(iv):
		if iv.get_parent() != null:
			iv.get_parent().remove_child(iv)
		iv.free()


func _close_dlg(iv: InteriorView) -> void:
	var dlg := iv.get_dialogue_box()
	if dlg != null and dlg.visible:
		dlg.close()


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


func _walk_steps(iv: InteriorView, steps: Array) -> void:
	for st in steps:
		var w := iv.get_player_walker()
		if w == null:
			return
		w.live_input_enabled = false
		_step_walker(w, st as Vector2i)
		w = iv.get_player_walker()
		if w != null:
			w.live_input_enabled = false
			_finish_slide(w)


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


func _flip_switch(iv: InteriorView, stand: Vector2i, face: String, iid: String, gate_id: String, label: String) -> String:
	if not _walk_indoor_bfs(iv, stand):
		return "%s: unreachable switch stand %s" % [label, str(stand)]
	iv.get_player_walker().place_at(stand, face, false)
	iv.trigger_interact_for_walker()
	_close_dlg(iv)
	if not DB.is_gate_opened(iid, gate_id):
		return "%s: gate '%s' stayed closed after switch" % [label, gate_id]
	return ""


func _interact_and_lines(iv: InteriorView, stand: Vector2i, face: String, label: String) -> Dictionary:
	if not _walk_indoor_bfs(iv, stand):
		return {"ok": false, "err": "%s: unreachable stand %s" % [label, str(stand)]}
	iv.get_player_walker().place_at(stand, face, false)
	iv.trigger_interact_for_walker()
	var lines: Array = iv.get_dialogue_box().get_all_lines() as Array
	var out: Array[String] = []
	for l in lines:
		out.append(str(l))
	_close_dlg(iv)
	return {"ok": true, "lines": out}


func _check_roster() -> String:
	if not Neighbourhoods.has_city("city:pittsburgh"):
		return "Neighbourhoods missing city:pittsburgh"
	if not Neighbourhoods.is_ready("city:pittsburgh"):
		return "city:pittsburgh must be ready=true from Item 208 onward"
	var areas := Neighbourhoods.areas_of("city:pittsburgh")
	if areas.size() != 20:
		return "expected 20 Pittsburgh areas (camp + 8 hoods + 11 legs), got %d" % areas.size()
	var routes := Neighbourhoods.routes_of("city:pittsburgh")
	if routes.size() != 10:
		return "expected 10 Pittsburgh routes, got %d" % routes.size()
	var pit := Neighbourhoods.city("city:pittsburgh")
	var hoods: Array = pit.get("neighbourhoods", [])
	if hoods.size() != 8:
		return "expected 8 Pittsburgh neighbourhoods, got %d" % hoods.size()
	var nh_doc := JSON.parse_string(FileAccess.get_file_as_string("res://config/neighbourhoods.json")) as Dictionary
	var nh_cities: Array = nh_doc.get("cities", []) as Array
	for ci in range(nh_cities.size()):
		if nh_cities[ci] is Dictionary and str((nh_cities[ci] as Dictionary).get("place_id", "")) == "city:pittsburgh":
			var c_copy: Dictionary = (nh_cities[ci] as Dictionary).duplicate(true)
			c_copy["ready"] = false
			nh_cities[ci] = c_copy
	nh_doc["cities"] = nh_cities
	var unready_path := "user://test/interior_pittsburgh_test/pit_unready_nh.json"
	var abs_unready := ProjectSettings.globalize_path(unready_path)
	DirAccess.make_dir_recursive_absolute(abs_unready.get_base_dir())
	var ufh := FileAccess.open(abs_unready, FileAccess.WRITE)
	if ufh == null:
		return "failed to write temp unready roster"
	ufh.store_string(JSON.stringify(nh_doc))
	ufh.close()
	Neighbourhoods.set_config_path_for_tests(unready_path)
	var field := DistortionFields.get_active_city_field(12345, 480, "city:pittsburgh", ["hood:pittsburgh:the-point"], 0)
	Neighbourhoods.set_config_path_for_tests("")
	DirAccess.remove_absolute(abs_unready)
	if bool(field.get("active", true)):
		return "DistortionFields active on ready=false city:pittsburgh"
	return ""


func _check_compile_shas_and_falsifiers() -> String:
	var paths := InteriorMap.list_place_interior_paths("city:pittsburgh")
	if paths.size() != EXPECTED_INTERIORS.size():
		return "expected %d Pittsburgh interior JSONs, got %d" % [EXPECTED_INTERIORS.size(), paths.size()]

	var total_floors := 0
	var seen_ids := {}
	var docs_by_id := {}
	for p in paths:
		var sha := FileAccess.get_sha256(p)
		var doc := InteriorMap.load_json(p)
		if doc.is_empty():
			return "failed to load JSON: " + p
		var iid := str(doc.get("id", ""))
		if not EXPECTED_INTERIORS.has(iid):
			return "unexpected Pittsburgh interior id '%s' at %s" % [iid, p]
		if seen_ids.has(iid):
			return "duplicate interior id '%s'" % iid
		seen_ids[iid] = true
		docs_by_id[iid] = doc

		var exp: Dictionary = EXPECTED_INTERIORS[iid]
		if sha != str(exp["sha256"]):
			return "SHA-256 drift on %s: got %s expected %s" % [iid, sha, str(exp["sha256"])]
		var floors: Array = doc.get("floors", [])
		if floors.size() != int(exp["floors"]):
			return "floor count mismatch on %s: got %d expected %d" % [iid, floors.size(), int(exp["floors"])]
		total_floors += floors.size()

		var res := InteriorCheck.compile_and_check(doc)
		var summary := InteriorCheck.format_summary(res)
		if not bool(res.get("ok", false)) or not bool(res.get("i10a_ok", false)) or not bool(res.get("i10b_ok", false)):
			return "%s failed InteriorCheck: %s" % [iid, summary]
		if int(res.get("art_pending", -1)) != 0 or not summary.contains("I10=PASS"):
			return "%s invalid check summary (%s)" % [iid, summary]

		var atmo := str(doc.get("atmosphere", ""))
		if bool(exp["haunted"]):
			if atmo != "haunted":
				return "%s expected haunted atmosphere, got '%s'" % [iid, atmo]
			for fl_v in floors:
				var fl := fl_v as Dictionary
				if not (fl.get("npcs", []) as Array).is_empty() or not (fl.get("signs", []) as Array).is_empty():
					return "%s haunted interior must have 0 NPCs and 0 signs" % iid
		elif atmo == "haunted":
			return "%s should not be haunted" % iid

	if seen_ids.size() != EXPECTED_INTERIORS.size() or total_floors != 8:
		return "expected 5 unique interiors / 8 floors, got %d / %d" % [seen_ids.size(), total_floors]

	# Falsifier: remove all switches from cathedral-of-learning -> I10a must fail
	var bad_doc: Dictionary = (docs_by_id["pittsburgh:cathedral-of-learning"] as Dictionary).duplicate(true)
	(bad_doc["floors"][1] as Dictionary)["switches"] = []
	var bad_res := InteriorCheck.compile_and_check(bad_doc)
	if bool(bad_res.get("ok", true)) or bool(bad_res.get("i10a_ok", true)):
		return "I10a falsifier (cathedral switches cleared) unexpectedly passed: " + InteriorCheck.format_summary(bad_res)
	return ""


func _check_haunted_rendering() -> String:
	for iid in ["pittsburgh:oakland-hospital", "pittsburgh:carrie-stoves"]:
		var iv := InteriorView.new()
		add_child(iv)
		if not iv.load_interior(iid, 0, CACHE_EMPTY, true):
			_drop_interior(iv)
			return "failed to load haunted interior " + iid
		var w := float(iv.get_floor_size().x * InteriorView.TILE_PX)
		for pt in [Vector2(-16.0, 64.0), Vector2(w + 16.0, 64.0)]:
			var bg := iv.sample_rendered_pixel_at_world(pt)
			if bg.r >= 0.15 or bg.g >= 0.15 or bg.b >= 0.25:
				_drop_interior(iv)
				return "%s outside surround not dark: %s" % [iid, str(bg)]
		var room_pt := Vector2(10.5 * float(InteriorView.TILE_PX), 10.5 * float(InteriorView.TILE_PX))
		var untinted := iv.get_untinted_base_pixel_at_world(room_pt)
		var tinted := iv.sample_rendered_pixel_at_world(room_pt)
		_drop_interior(iv)
		if tinted == untinted:
			return "%s haunted tint did not alter room pixel %s" % [iid, str(tinted)]

	var iv_lit := InteriorView.new()
	add_child(iv_lit)
	if not iv_lit.load_interior("pittsburgh:duquesne-incline", 0, CACHE_EMPTY, true):
		_drop_interior(iv_lit)
		return "failed to load non-haunted pittsburgh:duquesne-incline"
	var lit_pt := Vector2(10.5 * float(InteriorView.TILE_PX), 9.5 * float(InteriorView.TILE_PX))
	var lit_untinted := iv_lit.get_untinted_base_pixel_at_world(lit_pt)
	var lit_rendered := iv_lit.sample_rendered_pixel_at_world(lit_pt)
	_drop_interior(iv_lit)
	if lit_rendered != lit_untinted:
		return "non-haunted duquesne-incline was unexpectedly tinted: %s vs %s" % [str(lit_rendered), str(lit_untinted)]
	return ""


func _check_meta_and_closed_gates() -> String:
	InteriorClearService.load_meta(true)
	var meta_ids := InteriorClearService.list_meta_interior_ids_for_place("city:pittsburgh")
	if meta_ids.size() != EXPECTED_INTERIORS.size():
		return "interiors_meta Pittsburgh count=%d, expected %d" % [meta_ids.size(), EXPECTED_INTERIORS.size()]

	var pit := Neighbourhoods.city("city:pittsburgh")
	var valid_hoods := {}
	for nh_v in (pit.get("neighbourhoods", []) as Array):
		valid_hoods[str((nh_v as Dictionary).get("id", ""))] = true

	for iid in EXPECTED_INTERIORS.keys():
		var meta := InteriorClearService.get_interior_meta(iid)
		if meta.is_empty():
			return "missing interiors_meta entry for " + iid
		var area_id := str(meta.get("area_id", ""))
		if not valid_hoods.has(area_id):
			return "meta area_id '%s' for %s missing from Pittsburgh roster" % [area_id, iid]
		if str(meta.get("clear_line", "")) != str(EXPECTED_CLEAR_LINES[iid]):
			return "meta clear_line mismatch for " + iid
		var doc := InteriorMap.load_json(InteriorMap.resolve_interior_path(iid))
		var compiled := InteriorMap.compile(doc)
		var cap_floor := str(meta.get("capstone_floor", ""))
		var cap_sid := int(meta.get("capstone_stamp_id", 0))
		var req_gates: Array = meta.get("required_gates", [])
		var comp_gates := InteriorClearService.required_gate_ids(iid, compiled)
		if req_gates.size() != comp_gates.size():
			return "meta required_gates size mismatch for %s" % iid
		for g in req_gates:
			if not comp_gates.has(str(g)):
				return "meta gate '%s' missing in compiled %s" % [str(g), iid]
		var pre := InteriorClearService.on_capstone_inspected(DB, iid, cap_floor, cap_sid, 1, {}, compiled)
		if bool(pre.get("cleared", true)) or DB.is_interior_cleared(iid):
			return "closed-gate clear succeeded prematurely on " + iid
	return ""


func _check_live_gameplay() -> String:
	# 1. Duquesne Incline: NPCs, item ball, stairs 1F->2F, sign, closed-gate refusal, 3 switches, capstone clear
	var iv := _open_interior("pittsburgh:duquesne-incline", 0)
	var npc1 := _interact_and_lines(iv, Vector2i(9, 11), "N", "di_operator")
	if not bool(npc1.get("ok", false)) or (npc1["lines"] as Array).is_empty():
		_drop_interior(iv)
		return str(npc1.get("err", "di_operator no lines"))
	var npc2 := _interact_and_lines(iv, Vector2i(10, 4), "N", "di_keeper")
	if not bool(npc2.get("ok", false)) or (npc2["lines"] as Array).is_empty():
		_drop_interior(iv)
		return str(npc2.get("err", "di_keeper no lines"))
	if not _walk_indoor_bfs(iv, Vector2i(18, 2)):
		_drop_interior(iv)
		return "duquesne-incline: cannot reach 1F stair"
	_walk_steps(iv, [Vector2i(0, -1)])
	if iv.get_floor_index() != 1:
		_drop_interior(iv)
		return "duquesne-incline: stair 1F->2F failed"
	var di_sign := _interact_and_lines(iv, Vector2i(13, 4), "N", "di_2f_sign")
	if not bool(di_sign.get("ok", false)) or not (di_sign["lines"] as Array).has("The counterweights hold the cars in balance. Set them first to last, and the wheel will turn."):
		_drop_interior(iv)
		return "duquesne-incline: 2F sign mismatch: %s" % str(di_sign)
	if _walk_indoor_bfs(iv, Vector2i(11, 19)):
		_drop_interior(iv)
		return "duquesne-incline: bypassed gate_hoist_2"
	for sw_spec in [[Vector2i(3, 4), "gate_hoist_2"], [Vector2i(18, 9), "gate_hoist_3"], [Vector2i(3, 14), "gate_wheel"]]:
		var err := _flip_switch(iv, sw_spec[0] as Vector2i, "N", "pittsburgh:duquesne-incline", str(sw_spec[1]), "di")
		if not err.is_empty():
			_drop_interior(iv)
			return err
	var di_cap := _interact_and_lines(iv, Vector2i(11, 19), "N", "di_capstone")
	if not bool(di_cap.get("ok", false)) or not DB.is_interior_cleared("pittsburgh:duquesne-incline"):
		_drop_interior(iv)
		return "duquesne-incline: did not clear (%s)" % str(di_cap)
	if not (di_cap["lines"] as Array).has(str(EXPECTED_CLEAR_LINES["pittsburgh:duquesne-incline"])):
		_drop_interior(iv)
		return "duquesne-incline: clear_line missing in dialogue: %s" % str(di_cap)
	_drop_interior(iv)

	# 2. Cathedral of Learning: 1F sign, 2F->3F stairs, 3F sign & Calder desk (must NOT clear), 2F 4 switches & capstone
	iv = _open_interior("pittsburgh:cathedral-of-learning", 0)
	var cl1_sign := _interact_and_lines(iv, Vector2i(13, 10), "N", "cl_1f_sign")
	if not bool(cl1_sign.get("ok", false)) or not (cl1_sign["lines"] as Array).has("Each Nationality Room keeps the key to the next. Start with the first room."):
		_drop_interior(iv)
		return "cathedral-of-learning: 1F sign mismatch: %s" % str(cl1_sign)
	if not _walk_indoor_bfs(iv, Vector2i(18, 2)):
		_drop_interior(iv)
		return "cathedral-of-learning: cannot reach 1F stair"
	_walk_steps(iv, [Vector2i(0, -1)])
	if iv.get_floor_index() != 1:
		_drop_interior(iv)
		return "cathedral-of-learning: stair 1F->2F failed"
	if not _walk_indoor_bfs(iv, Vector2i(10, 2)):
		_drop_interior(iv)
		return "cathedral-of-learning: cannot reach 2F->3F stair"
	_walk_steps(iv, [Vector2i(0, -1)])
	if iv.get_floor_index() != 2:
		_drop_interior(iv)
		return "cathedral-of-learning: stair 2F->3F failed"
	var cl3_sign := _interact_and_lines(iv, Vector2i(5, 6), "N", "cl_3f_sign")
	if not bool(cl3_sign.get("ok", false)) or not (cl3_sign["lines"] as Array).has("The top floor's reading room. One desk by the window is kept dusted, its chair pushed in."):
		_drop_interior(iv)
		return "cathedral-of-learning: 3F sign mismatch: %s" % str(cl3_sign)
	var calder_res := _interact_and_lines(iv, Vector2i(7, 6), "N", "cl_3f_calder")
	if not bool(calder_res.get("ok", false)) or DB.is_interior_cleared("pittsburgh:cathedral-of-learning"):
		_drop_interior(iv)
		return "cathedral-of-learning: 3F Dr. Calder desk cleared interior unexpectedly"
	if not _walk_indoor_bfs(iv, Vector2i(10, 2)):
		_drop_interior(iv)
		return "cathedral-of-learning: cannot reach 3F->2F stair"
	_walk_steps(iv, [Vector2i(0, -1)])
	if iv.get_floor_index() != 1:
		_drop_interior(iv)
		return "cathedral-of-learning: stair 3F->2F failed"
	for sw_spec in [[Vector2i(3, 4), "gate_room_2"], [Vector2i(18, 9), "gate_room_3"], [Vector2i(3, 14), "gate_room_4"], [Vector2i(18, 19), "gate_lectern"]]:
		var err := _flip_switch(iv, sw_spec[0] as Vector2i, "N", "pittsburgh:cathedral-of-learning", str(sw_spec[1]), "cl")
		if not err.is_empty():
			_drop_interior(iv)
			return err
	var cl_cap := _interact_and_lines(iv, Vector2i(10, 25), "N", "cl_capstone")
	if not bool(cl_cap.get("ok", false)) or not DB.is_interior_cleared("pittsburgh:cathedral-of-learning"):
		_drop_interior(iv)
		return "cathedral-of-learning: did not clear (%s)" % str(cl_cap)
	if not (cl_cap["lines"] as Array).has(str(EXPECTED_CLEAR_LINES["pittsburgh:cathedral-of-learning"])):
		_drop_interior(iv)
		return "cathedral-of-learning: clear_line missing: %s" % str(cl_cap)
	_drop_interior(iv)

	# 3. Hot Metal Bridge: track sign, switch 1, sealed #379 chamber + hatch sign, switches 2-3, capstone clear
	iv = _open_interior("pittsburgh:hot-metal-bridge", 0)
	var hmb_s1 := _interact_and_lines(iv, Vector2i(8, 22), "N", "hmb_track_sign")
	if not bool(hmb_s1.get("ok", false)) or not (hmb_s1["lines"] as Array).has("Each span has a track switch. Throw it, and the next span's gate opens."):
		_drop_interior(iv)
		return "hot-metal-bridge: track sign mismatch: %s" % str(hmb_s1)
	var err_t1 := _flip_switch(iv, Vector2i(6, 22), "N", "pittsburgh:hot-metal-bridge", "gate_span_2", "hmb1")
	if not err_t1.is_empty():
		_drop_interior(iv)
		return err_t1
	if iv.is_tile_passable_for_walker(5, 15) or _walk_indoor_bfs(iv, Vector2i(2, 15)):
		_drop_interior(iv)
		return "hot-metal-bridge: sealed #379 chamber was reachable!"
	var hatch := _interact_and_lines(iv, Vector2i(6, 16), "N", "hmb_hatch")
	if not bool(hatch.get("ok", false)) or not (hatch["lines"] as Array).has("A hatch in the walkway, bolted from below. Something under the middle span is breathing, slow and deep."):
		_drop_interior(iv)
		return "hot-metal-bridge: hatch sign mismatch: %s" % str(hatch)
	for sw_spec in [[Vector2i(17, 16), "gate_span_3"], [Vector2i(17, 10), "gate_cabin"]]:
		var err := _flip_switch(iv, sw_spec[0] as Vector2i, "N", "pittsburgh:hot-metal-bridge", str(sw_spec[1]), "hmb")
		if not err.is_empty():
			_drop_interior(iv)
			return err
	var hmb_cap := _interact_and_lines(iv, Vector2i(10, 5), "N", "hmb_capstone")
	if not bool(hmb_cap.get("ok", false)) or not DB.is_interior_cleared("pittsburgh:hot-metal-bridge"):
		_drop_interior(iv)
		return "hot-metal-bridge: did not clear (%s)" % str(hmb_cap)
	if not (hmb_cap["lines"] as Array).has(str(EXPECTED_CLEAR_LINES["pittsburgh:hot-metal-bridge"])):
		_drop_interior(iv)
		return "hot-metal-bridge: clear_line missing: %s" % str(hmb_cap)
	_drop_interior(iv)

	# 4. Oakland Hospital (haunted): closed gate, switch, capstone clear
	iv = _open_interior("pittsburgh:oakland-hospital", 0)
	if iv.is_tile_passable_for_walker(9, 6) or _walk_indoor_bfs(iv, Vector2i(9, 4)):
		_drop_interior(iv)
		return "oakland-hospital: gate_ward_keystone started open"
	var err_oh := _flip_switch(iv, Vector2i(3, 10), "N", "pittsburgh:oakland-hospital", "gate_ward_keystone", "oh")
	if not err_oh.is_empty():
		_drop_interior(iv)
		return err_oh
	var oh_cap := _interact_and_lines(iv, Vector2i(9, 4), "N", "oh_capstone")
	if not bool(oh_cap.get("ok", false)) or not DB.is_interior_cleared("pittsburgh:oakland-hospital"):
		_drop_interior(iv)
		return "oakland-hospital: did not clear (%s)" % str(oh_cap)
	if not (oh_cap["lines"] as Array).has(str(EXPECTED_CLEAR_LINES["pittsburgh:oakland-hospital"])):
		_drop_interior(iv)
		return "oakland-hospital: clear_line missing: %s" % str(oh_cap)
	_drop_interior(iv)

	# 5. Carrie Furnaces Hot-Blast Stoves (haunted): closed gate, switch, capstone clear
	iv = _open_interior("pittsburgh:carrie-stoves", 0)
	if iv.is_tile_passable_for_walker(9, 6) or _walk_indoor_bfs(iv, Vector2i(9, 4)):
		_drop_interior(iv)
		return "carrie-stoves: gate_stove_keystone started open"
	var err_cs := _flip_switch(iv, Vector2i(2, 4), "W", "pittsburgh:carrie-stoves", "gate_stove_keystone", "cs")
	if not err_cs.is_empty():
		_drop_interior(iv)
		return err_cs
	var cs_cap := _interact_and_lines(iv, Vector2i(9, 4), "N", "cs_capstone")
	if not bool(cs_cap.get("ok", false)) or not DB.is_interior_cleared("pittsburgh:carrie-stoves"):
		_drop_interior(iv)
		return "carrie-stoves: did not clear (%s)" % str(cs_cap)
	if not (cs_cap["lines"] as Array).has(str(EXPECTED_CLEAR_LINES["pittsburgh:carrie-stoves"])):
		_drop_interior(iv)
		return "carrie-stoves: clear_line missing: %s" % str(cs_cap)
	_drop_interior(iv)

	DB.close()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	var persisted := DB.get_cleared_interiors_for_place("city:pittsburgh")
	if persisted.size() != 5:
		return "expected 5 persisted cleared interiors for city:pittsburgh, got %d" % persisted.size()
	return ""


func run_test() -> bool:
	_cleanup()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return _fail("DB.assert_test_safe failed")
	DB.init_db()

	for step_res in [
		_check_roster(),
		_check_compile_shas_and_falsifiers(),
		_check_haunted_rendering(),
		_check_meta_and_closed_gates(),
		_check_live_gameplay(),
	]:
		var err := str(step_res)
		if not err.is_empty():
			return _fail(err)

	_cleanup()
	print("[INTERIOR PITTSBURGH OK] roster=ready:true interiors=5 floors=8 haunted=2 live_clear=5")
	return true
