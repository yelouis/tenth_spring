extends Node

## game/tests/interior_new_york_test.gd — Item 212 + Item 215 New York Roster, 8 Interiors & 10 Subway Lines
## Verifies city:new-york roster (ready=true from Item 215; unready Distortion gate via scratch roster), all 8 signature/haunted interiors (dark rooms on
## subway tunnels only), all 10 subway lines (A/T/B, tunnel_dark, encounter_zone/patrol_at, exit_to),
## subway_lines.json, interiors_meta.json, and live headless InteriorView clears + dark state.

const AssetDB := preload("res://rom/asset_db.gd")
const DistortionFields := preload("res://world/distortion_fields.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const InteriorClearService := preload("res://explore/interior_clear_service.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorTiles := preload("res://world/interior/interior_tiles.gd")
const InteriorView := preload("res://world/interior/interior_view.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const PlayerWalker := preload("res://world/player_walker.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")

const CACHE_EMPTY := "user://test/interior_new_york_test/cache_empty"
const TEST_DB_PATH := "user://test/interior_new_york_test.db"
const TEST_TMP_PATH := "user://test/interior_new_york_test.db.tmp"

const LINE_CLOSED_EXPECTED := "A chained gate blocks the stairs. The line beyond isn't open yet."

const EXPECTED_INTERIORS: Dictionary = {
	"new-york:subway": {"floors": ["1F", "B1"], "dark_floors": ["B1"], "capstone": 122, "cap_floor": "B1", "npcs": 3},
	"new-york:grand-central": {"floors": ["1F", "B1"], "dark_floors": [], "capstone": 123, "cap_floor": "1F", "npcs": 3},
	"new-york:empire-state-building": {"floors": ["1F", "2F", "3F"], "dark_floors": [], "capstone": 119, "cap_floor": "3F", "npcs": 2},
	"new-york:amnh": {"floors": ["1F", "B1"], "dark_floors": [], "capstone": 123, "cap_floor": "B1", "npcs": 3},
	"new-york:statue-of-liberty": {"floors": ["1F", "2F", "3F"], "dark_floors": [], "capstone": 119, "cap_floor": "3F", "npcs": 2},
	"new-york:coney-island": {"floors": ["1F"], "dark_floors": [], "capstone": 131, "cap_floor": "1F", "npcs": 1},
	"new-york:village-hospital": {"floors": ["1F"], "dark_floors": [], "capstone": 132, "cap_floor": "1F", "npcs": 0},
	"new-york:coney-funhouse": {"floors": ["1F"], "dark_floors": [], "capstone": 132, "cap_floor": "1F", "npcs": 0},
}

const EXPECTED_CLEAR_LINES: Dictionary = {
	"new-york:subway": "You've thrown the Subway's three breakers and reached its transit control desk.",
	"new-york:grand-central": "You've whispered through the gallery's four corners and opened the information booth's clock case.",
	"new-york:empire-state-building": "You've unsealed the Empire State Building's stairwells and looked out from its deck.",
	"new-york:amnh": "You've drained the museum's flooded station and opened the fossil's case.",
	"new-york:statue-of-liberty": "You've climbed the Statue of Liberty landing by landing and lit the lamp in her crown.",
	"new-york:coney-island": "You've freed the Wonder Wheel's brakes and set its great hub turning.",
	"new-york:village-hospital": "You've rung the ward bell and reached the empty hospital's keystone pedestal.",
	"new-york:coney-funhouse": "You've thrown the funhouse lights and reached its keystone pedestal.",
}

const EXPECTED_LINES: Dictionary = {
	"r": {"route": "route:new-york:pearl-street", "ends": ["hood:new-york:the-battery", "hood:new-york:chinatown"], "tunnel_dark": true, "npc": "nyc_ln_r"},
	"4": {"route": "route:new-york:brooklyn-bridge", "ends": ["hood:new-york:the-battery", "hood:new-york:dumbo"], "tunnel_dark": true, "npc": "nyc_ln_4"},
	"d": {"route": "route:new-york:manhattan-bridge", "ends": ["hood:new-york:chinatown", "hood:new-york:dumbo"], "tunnel_dark": false, "npc": "nyc_ln_d"},
	"6": {"route": "route:new-york:the-bowery", "ends": ["hood:new-york:chinatown", "hood:new-york:greenwich-village"], "tunnel_dark": true, "npc": "nyc_ln_6"},
	"1": {"route": "route:new-york:hudson-river-greenway", "ends": ["hood:new-york:the-battery", "hood:new-york:greenwich-village"], "tunnel_dark": true, "npc": "nyc_ln_1"},
	"2": {"route": "route:new-york:seventh-avenue", "ends": ["hood:new-york:greenwich-village", "hood:new-york:midtown"], "tunnel_dark": true, "npc": "nyc_ln_2"},
	"shuttle": {"route": "route:new-york:42nd-street", "ends": ["hood:new-york:midtown", "hood:new-york:grand-central"], "tunnel_dark": true, "npc": "nyc_ln_shuttle"},
	"c": {"route": "route:new-york:broadway", "ends": ["hood:new-york:midtown", "hood:new-york:central-park-west"], "tunnel_dark": true, "npc": "nyc_ln_c"},
	"b": {"route": "route:new-york:fifth-avenue", "ends": ["hood:new-york:grand-central", "hood:new-york:central-park-west"], "tunnel_dark": true, "npc": "nyc_ln_b"},
	"f": {"route": "route:new-york:ocean-parkway", "ends": ["hood:new-york:dumbo", "hood:new-york:coney-island"], "tunnel_dark": false, "npc": "nyc_ln_f"},
}

func _rm_tree(dir_path: String) -> void:
	var g := ProjectSettings.globalize_path(dir_path)
	var da := DirAccess.open(g)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if fn != "." and fn != "..":
			var p := g.path_join(fn)
			if da.current_is_dir():
				_rm_tree(p)
			else:
				DirAccess.remove_absolute(p)
		fn = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(g)

func _cleanup(nodes: Array = []) -> void:
	Neighbourhoods.set_config_path_for_tests("")
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	DB.close()
	for suf in ["", "-wal", "-shm"]:
		var p: String = TEST_DB_PATH + suf
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	if FileAccess.file_exists(TEST_TMP_PATH):
		DirAccess.remove_absolute(TEST_TMP_PATH)
	_rm_tree("user://test/interior_new_york_test")
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _fail(msg: String, nodes: Array = []) -> bool:
	_cleanup(nodes)
	push_error("FAIL [interior_new_york_test]: " + msg)
	return false

func _open_interior(iid: String, fl: int = 0) -> InteriorView:
	var iv := InteriorView.new()
	add_child(iv)
	var ok: bool = iv.load_interior(iid, fl, CACHE_EMPTY, true)
	if not ok:
		_drop_interior(iv)
		return null
	iv.enable_walking(Vector2i(-1, -1), "N", {"place_id": "city:new-york"}, null, DB)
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
	var dlg: Control = iv.get_dialogue_box()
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

func _adjacent_stand_and_face(iv: InteriorView, obj_pos: Vector2i) -> Dictionary:
	var fsize := iv.get_floor_size()
	var candidates := [
		[Vector2i(0, 1), "N"],
		[Vector2i(0, -1), "S"],
		[Vector2i(-1, 0), "E"],
		[Vector2i(1, 0), "W"],
	]
	for c in candidates:
		var sp: Vector2i = obj_pos + (c[0] as Vector2i)
		if sp.x >= 0 and sp.x < fsize.x and sp.y >= 0 and sp.y < fsize.y and iv.is_tile_passable_for_walker(sp.x, sp.y):
			if _walk_indoor_bfs(iv, sp):
				return {"ok": true, "stand": sp, "face": str(c[1])}
	return {"ok": false}

func _check_roster() -> String:
	if not Neighbourhoods.has_city("city:new-york"):
		return "Neighbourhoods missing city:new-york"
	if not Neighbourhoods.is_ready("city:new-york"):
		return "city:new-york must be ready=true from Item 215 onward"
	var areas := Neighbourhoods.areas_of("city:new-york")
	if areas.size() != 22:
		return "expected 22 NY areas (camp + 8 hoods + 13 legs), got %d" % areas.size()
	var routes := Neighbourhoods.routes_of("city:new-york")
	if routes.size() != 10:
		return "expected 10 NY routes, got %d" % routes.size()
	var nyc := Neighbourhoods.city("city:new-york")
	var hoods: Array = nyc.get("neighbourhoods", [])
	if hoods.size() != 8:
		return "expected 8 NY neighbourhoods, got %d" % hoods.size()
	if str(nyc.get("finale_open_line", "")) != "Five neighbourhoods stand firm — the Battery is open.":
		return "NY finale_open_line mismatch: " + str(nyc.get("finale_open_line", ""))
	if str(nyc.get("complete_line", "")) != "New York stands whole. Word will spread back at camp.":
		return "NY complete_line mismatch: " + str(nyc.get("complete_line", ""))
	var nh_doc := JSON.parse_string(FileAccess.get_file_as_string("res://config/neighbourhoods.json")) as Dictionary
	var nh_cities: Array = nh_doc.get("cities", []) as Array
	for ci in range(nh_cities.size()):
		if nh_cities[ci] is Dictionary and str((nh_cities[ci] as Dictionary).get("place_id", "")) == "city:new-york":
			var c_copy: Dictionary = (nh_cities[ci] as Dictionary).duplicate(true)
			c_copy["ready"] = false
			nh_cities[ci] = c_copy
	nh_doc["cities"] = nh_cities
	var unready_path := "user://test/interior_new_york_test/ny_unready_nh.json"
	var abs_unready := ProjectSettings.globalize_path(unready_path)
	DirAccess.make_dir_recursive_absolute(abs_unready.get_base_dir())
	var ufh := FileAccess.open(abs_unready, FileAccess.WRITE)
	if ufh == null:
		return "failed to write temp unready roster"
	ufh.store_string(JSON.stringify(nh_doc))
	ufh.close()
	Neighbourhoods.set_config_path_for_tests(unready_path)
	var field := DistortionFields.get_active_city_field(12345, 480, "city:new-york", ["hood:new-york:chinatown"], 0)
	Neighbourhoods.set_config_path_for_tests("")
	DirAccess.remove_absolute(abs_unready)
	if bool(field.get("active", false)):
		return "DistortionFields active on ready=false city:new-york"
	return ""

func _check_eight_interiors_and_falsifiers() -> String:
	var paths := InteriorMap.list_place_interior_paths("city:new-york")
	if paths.size() != EXPECTED_INTERIORS.size():
		return "expected %d NY main interiors, got %d" % [EXPECTED_INTERIORS.size(), paths.size()]
	var seen_ids := {}
	var subway_doc: Dictionary = {}
	for p in paths:
		var doc := InteriorMap.load_json(p)
		var iid := str(doc.get("id", ""))
		if not EXPECTED_INTERIORS.has(iid):
			return "unexpected NY interior id '%s' at %s" % [iid, p]
		seen_ids[iid] = true
		var spec: Dictionary = EXPECTED_INTERIORS[iid]
		var floors: Array = doc.get("floors", []) as Array
		var exp_floors: Array = spec["floors"] as Array
		if floors.size() != exp_floors.size():
			return "%s floor count=%d, expected %d" % [iid, floors.size(), exp_floors.size()]
		var dark_exp: Array = spec["dark_floors"] as Array
		var npc_count := 0
		var found_cap := false
		for fi in range(floors.size()):
			var fd: Dictionary = floors[fi]
			var fid := str(fd.get("floor_id", ""))
			if fid != str(exp_floors[fi]):
				return "%s floor[%d] expected '%s', got '%s'" % [iid, fi, str(exp_floors[fi]), fid]
			var want_dark := dark_exp.has(fid)
			if want_dark != bool(fd.get("dark", false)):
				return "%s floor %s dark=%s, expected %s" % [iid, fid, str(fd.get("dark", false)), str(want_dark)]
			npc_count += (fd.get("npcs", []) as Array).size()
			if fid == str(spec["cap_floor"]):
				for st_v in (fd.get("stamps", []) as Array):
					var st := st_v as Dictionary
					if bool(st.get("capstone", false)) and InteriorMap.resolve_stamp_id(st.get("stamp", null)) == int(spec["capstone"]):
						found_cap = true
		if npc_count != int(spec["npcs"]):
			return "%s npc_count=%d, expected %d" % [iid, npc_count, int(spec["npcs"])]
		if not found_cap:
			return "%s missing capstone stamp %d on %s" % [iid, int(spec["capstone"]), str(spec["cap_floor"])]
		var res := InteriorCheck.compile_and_check(doc)
		if not bool(res.get("ok", false)):
			return "%s failed InteriorCheck: %s" % [iid, InteriorCheck.format_summary(res)]
		if iid == "new-york:subway":
			subway_doc = doc.duplicate(true)
	if seen_ids.size() != EXPECTED_INTERIORS.size():
		return "missing NY interiors in main folder"

	# I10a falsifier: remove switches on new-york:subway -> must fail I10a
	var bad_sw := subway_doc.duplicate(true)
	for fl_v in (bad_sw.get("floors", []) as Array):
		(fl_v as Dictionary)["switches"] = []
	var bad_res := InteriorCheck.compile_and_check(bad_sw)
	if bool(bad_res.get("ok", true)) or not (bad_res.get("failed_rules", []) as Array).has("I10"):
		return "I10a falsifier on new-york:subway unexpectedly passed: " + InteriorCheck.format_summary(bad_res)
	return ""

func _check_ten_subway_lines_and_lore() -> String:
	var lore := QuestEngineRef.load_lore_dict("city:new-york", "subway_lines.json")
	if lore.is_empty():
		return "missing game/data/lore/new-york/subway_lines.json"
	if str(lore.get("line_closed", "")) != LINE_CLOSED_EXPECTED:
		return "subway_lines.json top-level line_closed mismatch"
	var entries: Array = lore.get("lines", []) as Array
	if entries.size() != EXPECTED_LINES.size():
		return "subway_lines.json count=%d, expected %d" % [entries.size(), EXPECTED_LINES.size()]
	var by_slug := {}
	for ev in entries:
		if ev is Dictionary:
			var ed := ev as Dictionary
			by_slug[str(ed.get("id", ""))] = ed

	var line_paths := InteriorMap.list_place_subdir_interior_paths("city:new-york", "lines")
	if line_paths.size() != EXPECTED_LINES.size():
		return "expected %d files under new-york/lines/, got %d" % [EXPECTED_LINES.size(), line_paths.size()]

	var line_r_doc: Dictionary = {}
	var plans := {}                                  # a floor's plan -> the line, or the station's name
	for slug in EXPECTED_LINES.keys():
		var spec: Dictionary = EXPECTED_LINES[slug]
		if not by_slug.has(slug):
			return "subway_lines.json missing entry '%s'" % slug
		var ld: Dictionary = by_slug[slug]
		if str(ld.get("route_id", "")) != str(spec["route"]):
			return "subway_lines[%s] route_id mismatch" % slug
		if bool(ld.get("tunnel_dark", false)) != bool(spec["tunnel_dark"]):
			return "subway_lines[%s] tunnel_dark mismatch" % slug
		if str(ld.get("line_closed", "")) != LINE_CLOSED_EXPECTED:
			return "subway_lines[%s] line_closed mismatch" % slug
		if (ld.get("ends", []) as Array) != (spec["ends"] as Array):
			return "subway_lines[%s] ends mismatch: %s" % [slug, str(ld.get("ends", []))]

		var iid := "new-york:line-" + str(slug)
		var lpath := InteriorMap.resolve_interior_path(iid)
		if lpath.is_empty():
			return "InteriorMap failed to resolve '%s'" % iid
		var doc := InteriorMap.load_json(lpath)
		if str(doc.get("id", "")) != iid:
			return "%s doc.id=%s mismatch" % [lpath, str(doc.get("id", ""))]
		if str(doc.get("battle_background", "")) != "subway_station":
			return "%s missing battle_background='subway_station', got '%s'" % [lpath, str(doc.get("battle_background", ""))]
		if slug == "r" or slug == "d":
			var res := InteriorCheck.compile_and_check(doc)
			if not bool(res.get("ok", false)):
				return "%s failed InteriorCheck: %s" % [iid, InteriorCheck.format_summary(res)]

		var comp := InteriorMap.compile(doc)
		if not bool(comp.get("ok", false)):
			return "%s failed InteriorMap.compile" % iid
		var floors: Array = comp.get("floors", []) as Array
		if floors.size() != 3:
			return "%s expected 3 floors A/T/B, got %d" % [iid, floors.size()]
		var f_a: Dictionary = floors[0]
		var f_t: Dictionary = floors[1]
		var f_b: Dictionary = floors[2]
		if str(f_a.get("floor_id", "")) != "A" or str(f_t.get("floor_id", "")) != "T" or str(f_b.get("floor_id", "")) != "B":
			return "%s unexpected floor ids" % iid
		if bool(f_a.get("dark", false)) or bool(f_b.get("dark", false)):
			return "%s stations A/B must be lit" % iid
		if bool(f_t.get("dark", false)) != bool(spec["tunnel_dark"]):
			return "%s T dark=%s, expected %s" % [iid, str(f_t.get("dark", false)), str(spec["tunnel_dark"])]
		if not str(f_a.get("encounter_zone", "")).is_empty() or not str(f_b.get("encounter_zone", "")).is_empty():
			return "%s A/B must have no encounter_zone" % iid
		if not (f_a.get("patrol_at", []) as Array).is_empty() or not (f_b.get("patrol_at", []) as Array).is_empty():
			return "%s A/B must have empty patrol_at" % iid
		if str(f_t.get("encounter_zone", "")) != "subway":
			return "%s T encounter_zone='%s', expected 'subway'" % [iid, str(f_t.get("encounter_zone", ""))]
		var pat: Array = f_t.get("patrol_at", []) as Array
		if pat.is_empty():
			return "%s T missing patrol_at" % iid
		var tw := int(f_t.get("w", 0))
		var th := int(f_t.get("h", 0))
		var t_tiles: PackedByteArray = f_t.get("tiles", PackedByteArray())
		for pv in pat:
			var p: Vector2i = pv as Vector2i
			if p.x < 0 or p.x >= tw or p.y < 0 or p.y >= th or not InteriorTiles.is_walkable(int(t_tiles[p.y * tw + p.x])):
				return "%s T patrol_at %s not walkable" % [iid, str(p)]
		var row_widths: Array[int] = []              # the corridor's own width: the middle one of its rows (a lever's alcove makes a few rows wider)
		for cy in range(th):
			var n_cols := 0
			for cx in range(tw):
				n_cols += int(int(t_tiles[cy * tw + cx]) != InteriorTiles.TILE_INT_VOID_BLACK)
			row_widths.append(n_cols)
		row_widths.sort()
		var non_void_cols := row_widths[int(th / 2)]
		if tw < InteriorMap.MIN_WIDTH or non_void_cols < 6 or non_void_cols > 9 or th < 48 or th > 96:
			return "%s T corridor %dx%d (non_void=%d) invalid" % [iid, tw, th, non_void_cols]
		for st_fl in [f_a, f_b]:
			var sw := int(st_fl.get("w", 0))
			var sh := int(st_fl.get("h", 0))
			if sw < 16 or sw > 24 or sh < 10 or sh > 14:
				return "%s station dimensions %dx%d outside 16..24 x 10..14" % [iid, sw, sh]

		# F212: every line has its own tunnel, and a station looks like no station of another name.
		for fl_v in doc["floors"]:
			var fl: Dictionary = fl_v
			var plan := JSON.stringify([fl["grid"], (fl["stamps"] as Array).map(func(st_d: Dictionary) -> Array: return [st_d["stamp"], st_d["at"]])])
			var who: String = iid if str(fl["floor_id"]) == "T" else str(fl["label"])
			if plans.get(plan, who) != who:
				return "%s's %s has the same plan as %s" % [iid, str(fl["label"]), str(plans[plan])]
			plans[plan] = who

		var npcs_a: Array = f_a.get("npcs", []) as Array
		if npcs_a.size() != 1 or str((npcs_a[0] as Dictionary).get("id", "")) != str(spec["npc"]):
			return "%s A expected NPC '%s', got %s" % [iid, str(spec["npc"]), str(npcs_a)]

		var warps_b: Array = f_b.get("warps", []) as Array
		var found_exit_b := false
		for wv in warps_b:
			var wd := wv as Dictionary
			if bool(wd.get("exit_interior", false)) and wd.has("exit_to"):
				var et := wd["exit_to"] as Dictionary
				if str(et.get("area_id", "")) == str((spec["ends"] as Array)[1]) and str(et.get("route_id", "")) == str(spec["route"]) and (InteriorMap._parse_vec2i(et.get("at", null)) is Vector2i):
					found_exit_b = true
		if not found_exit_b:
			return "%s B door missing exit_to targeting %s with route_id %s" % [iid, str((spec["ends"] as Array)[1]), str(spec["route"])]

		if slug == "4":
			var found_205 := 0
			for iv_d in (f_t.get("items", []) as Array):
				if str((iv_d as Dictionary).get("name", "")) == "{item:205}":
					found_205 += 1
			if found_205 != 1:
				return "line-4 T expected 1 {item:205}, got %d" % found_205
		elif slug == "d":
			var found_618 := 0
			for iv_d in (f_t.get("items", []) as Array):
				if str((iv_d as Dictionary).get("name", "")) == "{item:618}":
					found_618 += 1
			if found_618 != 2:
				return "line-d T expected 2 {item:618}, got %d" % found_618
		elif slug == "r":
			line_r_doc = doc.duplicate(true)

	# I5 falsifier: wall patrol_at on line-r fails I5
	var bad_line := line_r_doc.duplicate(true)
	(bad_line["floors"][1] as Dictionary)["patrol_at"] = [[0, 0]]
	var bad_res := InteriorCheck.compile_and_check(bad_line)
	if bool(bad_res.get("ok", true)) or not (bad_res.get("failed_rules", []) as Array).has("I5"):
		return "I5 patrol_at falsifier on line-r unexpectedly passed: " + InteriorCheck.format_summary(bad_res)
	return ""

func _navigate_to_floor_zone_and_stand(iv: InteriorView, target_fi: int, obj_pos: Vector2i) -> Dictionary:
	# Multi-floor BFS using current open gates across stairs + floor walkability to find (stand, face) adjacent to obj_pos on target_fi.
	var compiled: Dictionary = iv._compiled
	var floors: Array = compiled["floors"] as Array
	var floor_by_id: Dictionary = compiled["floor_by_id"] as Dictionary
	var start_fi := iv.get_floor_index()
	var start_p := iv.get_player_walker().grid_pos
	var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var face_names := ["N", "E", "S", "W"]

	var queue: Array = [{"f": start_fi, "p": start_p}]
	var parent: Dictionary = {}
	var sk := "%d:%d:%d" % [start_fi, start_p.x, start_p.y]
	parent[sk] = null
	var hit_key := ""
	var hit_face := "N"

	# Build per-floor passable check matching InteriorView live gates
	var head := 0
	while head < queue.size():
		var cur: Dictionary = queue[head]
		head += 1
		var fi := int(cur["f"])
		var p: Vector2i = cur["p"]
		var ck := "%d:%d:%d" % [fi, p.x, p.y]
		if fi == target_fi:
			for di in range(4):
				if p + dirs[di] == obj_pos:
					hit_key = ck
					hit_face = face_names[di]
					break
			if not hit_key.is_empty():
				break

		var fd: Dictionary = floors[fi]
		var w := int(fd["w"])
		var h := int(fd["h"])
		var tiles: PackedByteArray = fd["tiles"]
		# Stairs from (fi, p)
		var stair_by_at := {}
		for tr_v in (fd.get("stairs", []) as Array):
			var tr := tr_v as Dictionary
			var sa: Variant = InteriorMap._parse_vec2i(tr.get("at", null))
			if sa is Vector2i:
				stair_by_at[sa as Vector2i] = tr

		for di in range(4):
			var np := p + dirs[di]
			if np.x < 0 or np.x >= w or np.y < 0 or np.y >= h:
				continue
			if not InteriorTiles.is_walkable(int(tiles[np.y * w + np.x])):
				continue
			# Check solid stamps/fixtures (except opened gates)
			var blocked := false
			for st_v in (fd.get("stamps", []) as Array):
				var st := st_v as Dictionary
				var gid := str(st.get("gate_id", ""))
				if not gid.is_empty() and DB.is_gate_opened(str(compiled["id"]), gid):
					continue
				var br := int(st.get("base_rows", 0))
				if br <= 0:
					continue
				var sat: Vector2i = st["at"] as Vector2i
				var sw := int(st["w"])
				var sh := int(st["h"])
				if np.x >= sat.x and np.x < sat.x + sw and np.y >= sat.y + (sh - br) and np.y < sat.y + sh:
					blocked = true
					break
			if not blocked:
				for fx_v in (fd.get("fixtures", []) as Array):
					var fx := fx_v as Dictionary
					var fbr := int(fx.get("base_rows", 0))
					if fbr <= 0:
						continue
					var fat: Vector2i = fx["at"] as Vector2i
					var fw := int(fx["w"])
					var fh := int(fx["h"])
					if np.x >= fat.x and np.x < fat.x + fw and np.y >= fat.y + (fh - fbr) and np.y < fat.y + fh:
						blocked = true
						break
			if not blocked:
				for npc_v in (fd.get("npcs", []) as Array):
					var na: Variant = InteriorMap._parse_vec2i((npc_v as Dictionary).get("at", null))
					if na is Vector2i and (na as Vector2i) == np:
						blocked = true
						break
			if not blocked:
				for it_v in (fd.get("items", []) as Array):
					var ia: Variant = InteriorMap._parse_vec2i((it_v as Dictionary).get("at", null))
					if ia is Vector2i and (ia as Vector2i) == np:
						blocked = true
						break
			if blocked:
				continue
			if stair_by_at.has(np):
				var tr := stair_by_at[np] as Dictionary
				var tfi := int(floor_by_id.get(str(tr.get("to_floor", "")), -1))
				var tp: Variant = InteriorMap._parse_vec2i(tr.get("to", null))
				if tfi >= 0 and tp is Vector2i:
					var tpv := tp as Vector2i
					var nk := "%d:%d:%d" % [tfi, tpv.x, tpv.y]
					if not parent.has(nk):
						parent[nk] = {"prev": ck, "jump": [tfi, tpv, np - p]}
						queue.append({"f": tfi, "p": tpv})
			else:
				var nk2 := "%d:%d:%d" % [fi, np.x, np.y]
				if not parent.has(nk2):
					parent[nk2] = {"prev": ck, "step": np - p}
					queue.append({"f": fi, "p": np})

	if hit_key.is_empty():
		return {"ok": false}
	var actions: Array = []
	var cur_k := hit_key
	while parent[cur_k] != null:
		var edge := parent[cur_k] as Dictionary
		actions.append(edge)
		cur_k = str(edge["prev"])
	actions.reverse()
	for act_v in actions:
		var act := act_v as Dictionary
		if act.has("jump"):
			var jp := act["jump"] as Array
			iv.switch_floor(int(jp[0]), jp[1] as Vector2i, "S")
			iv.get_player_walker().live_input_enabled = false
		else:
			var wlk := iv.get_player_walker()
			_step_walker(wlk, act["step"] as Vector2i)
			_finish_slide(wlk)
	return {"ok": true, "stand": iv.get_player_walker().grid_pos, "face": hit_face}

func _check_meta_and_live_clears() -> String:
	InteriorClearService.load_meta(true)
	var meta_ids := InteriorClearService.list_meta_interior_ids_for_place("city:new-york")
	if meta_ids.size() != EXPECTED_INTERIORS.size():
		return "interiors_meta New York count=%d, expected %d (must omit lines)" % [meta_ids.size(), EXPECTED_INTERIORS.size()]
	var nyc := Neighbourhoods.city("city:new-york")
	var valid_hoods := {}
	for nh_v in (nyc.get("neighbourhoods", []) as Array):
		valid_hoods[str((nh_v as Dictionary).get("id", ""))] = true

	for iid in EXPECTED_INTERIORS.keys():
		var meta := InteriorClearService.get_interior_meta(iid)
		if meta.is_empty():
			return "missing interiors_meta entry for " + iid
		var area_id := str(meta.get("area_id", ""))
		if not valid_hoods.has(area_id):
			return "meta area_id '%s' for %s missing from NY roster" % [area_id, iid]
		if str(meta.get("clear_line", "")) != str(EXPECTED_CLEAR_LINES[iid]):
			return "meta clear_line mismatch for " + iid
		var doc := InteriorMap.load_json(InteriorMap.resolve_interior_path(iid))
		var compiled := InteriorMap.compile(doc)
		var pre := InteriorClearService.on_capstone_inspected(DB, iid, str(meta.get("capstone_floor", "")), int(meta.get("capstone_stamp_id", 0)), 1, {}, compiled)
		if bool(pre.get("cleared", true)) or DB.is_interior_cleared(iid):
			return "closed-gate clear succeeded prematurely on " + iid

	# Walk each NY interior's switches in order and verify capstone clear via InteriorView
	for iid in EXPECTED_INTERIORS.keys():
		var iv := _open_interior(iid, 0)
		if iv == null:
			return "failed to open InteriorView for " + iid
		if iid == "new-york:subway" and iv.is_current_floor_dark():
			_drop_interior(iv)
			return "subway 1F mezzanine should not render dark"
		var floors: Array = iv._compiled["floors"] as Array
		if iid == "new-york:subway":
			for fd_v in floors:
				if str((fd_v as Dictionary).get("floor_id", "")) == "B1" and not bool((fd_v as Dictionary).get("dark", false)):
					_drop_interior(iv)
					return "subway B1 must be a dark floor"
		var guard := 0
		var pending_switches := true
		while pending_switches and guard < 40:
			guard += 1
			pending_switches = false
			var flipped_this_pass := false
			for fi in range(floors.size()):
				var fd: Dictionary = floors[fi]
				for sw_v in (fd.get("switches", []) as Array):
					var sw := sw_v as Dictionary
					var needs := false
					for gid_v in (sw.get("opens", []) as Array):
						if not DB.is_gate_opened(iid, str(gid_v)):
							needs = true
					if not needs:
						continue
					pending_switches = true
					var sw_pos: Variant = InteriorMap._parse_vec2i(sw.get("at", null))
					if sw_pos is Vector2i:
						var nav := _navigate_to_floor_zone_and_stand(iv, fi, sw_pos as Vector2i)
						if bool(nav.get("ok", false)):
							iv.get_player_walker().place_at(nav["stand"] as Vector2i, str(nav["face"]), false)
							iv.trigger_interact_for_walker()
							_close_dlg(iv)
							flipped_this_pass = true
			if not flipped_this_pass and pending_switches:
				_drop_interior(iv)
				return "%s stuck trying to flip remaining switches" % iid

		# Navigate naturally to capstone floor & inspect capstone (the Subway's three breakers are thrown by now, so its tunnel is lit: Decision 168)
		var spec: Dictionary = EXPECTED_INTERIORS[iid]
		var cap_fi := int(iv._compiled["floor_by_id"].get(str(spec["cap_floor"]), -1))
		if cap_fi < 0:
			_drop_interior(iv)
			return "%s missing cap_floor %s" % [iid, str(spec["cap_floor"])]
		var cap_fd: Dictionary = floors[cap_fi]
		var cap_ok := false
		for st_v in (cap_fd.get("stamps", []) as Array):
			var st := st_v as Dictionary
			if bool(st.get("capstone", false)):
				var base_p: Vector2i = st["at"] as Vector2i
				var sw := int(st.get("w", 1))
				var sh := int(st.get("h", 1))
				for cy in range(base_p.y, base_p.y + sh):
					for cx in range(base_p.x, base_p.x + sw):
						var nav := _navigate_to_floor_zone_and_stand(iv, cap_fi, Vector2i(cx, cy))
						if bool(nav.get("ok", false)):
							if iid == "new-york:subway" and (iv.is_current_floor_dark() or not iv.is_current_floor_underground()):
								_drop_interior(iv)
								return "subway B1 should be underground and lit once its breakers are thrown"
							iv.get_player_walker().place_at(nav["stand"] as Vector2i, str(nav["face"]), false)
							iv.trigger_interact_for_walker()
							_close_dlg(iv)
							cap_ok = true
							break
					if cap_ok:
						break
		var dbg_pos := iv.get_player_walker().grid_pos if iv.get_player_walker() != null else Vector2i(-1, -1)
		var dbg_fl := iv.get_current_floor_id()
		var dbg_gates := str(iv._open_gates)
		_drop_interior(iv)
		if not cap_ok or not DB.is_interior_cleared(iid):
			return "%s failed live capstone clear (cap_ok=%s cleared=%s fl=%s pos=%s gates=%s)" % [iid, str(cap_ok), str(DB.is_interior_cleared(iid)), dbg_fl, str(dbg_pos), dbg_gates]

	var persisted := DB.get_cleared_interiors_for_place("city:new-york")
	if persisted.size() != EXPECTED_INTERIORS.size():
		return "expected %d persisted cleared interiors for city:new-york, got %d" % [EXPECTED_INTERIORS.size(), persisted.size()]
	return ""

func run_test() -> bool:
	_cleanup()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return _fail("DB.assert_test_safe failed")
	DB.init_db()

	for err in [
		_check_roster(),
		_check_eight_interiors_and_falsifiers(),
		_check_ten_subway_lines_and_lore(),
		_check_meta_and_live_clears(),
	]:
		if not str(err).is_empty():
			return _fail(str(err))

	_cleanup()
	print("[INTERIOR NEW YORK OK] roster=ready:false interiors=8 lines=10 live_clear=8")
	return true
