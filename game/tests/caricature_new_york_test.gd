extends Node

# game/tests/caricature_new_york_test.gd — New York Caricature Maps, Houses, Guards & Subways Contract Test (Item 213 / M299, F195, F196, F206)
# Contract: docs/agent_execution_guide.md §3.8; docs/implementation_plan_caricature_rollout.md §7.2; docs/content_new-york_talk.md §3, §6.1–§6.6

const MainScript := preload("res://scenes/main.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const CaricatureCheck := preload("res://world/caricature/caricature_check.gd")
const CaricatureWalkerGrid := preload("res://world/caricature/caricature_walker_grid.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const MapConstants := preload("res://world/map_constants.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const TrainerPicTest := preload("res://tests/trainer_pic_schema_test.gd")

const TEST_ROOT := "user://test/caricature_new_york_test"
const TEST_DB_PATH := "user://test/caricature_new_york_test/test.db"
const TEST_TMP_PATH := "user://test/caricature_new_york_test/test.db.tmp"

const NYC_SUBWAY_LORE_PATH := "res://data/lore/new-york/subway_lines.json"
const ALLOWED_FACTIONS: Array[String] = ["seawall", "tollkeepers", "marquee"]

# Pinned from verified Godot run (F206 + all 22 NY maps).
const PINNED_SHA256: Dictionary = {
	"camp:new-york": "1edc7daf1ae798f18b4f3871f1fd04e933184ad0bb14728dc47ec14779d96aed",
	"hood:new-york:chinatown": "8fba84720488f44e6046439eca1fae740261aff2f6af30d5a303ffe1ff107dc2",
	"hood:new-york:dumbo": "cad6608bd2d1433cf5c764ffe961234f84312aa56f45d8f4508aafa1ea81201b",
	"hood:new-york:greenwich-village": "45c99682cb7c56202b59fb8921086b24e0a6ed05d483329ddae28fff941b8279",
	"hood:new-york:midtown": "184b521a804f0fa45922575166353c1d312ff5357ba13739949f1ace7690a41f",
	"hood:new-york:grand-central": "08826d35c0c30377d2a4fba6a296c551623143870b20717b9b1ba462d454a663",
	"hood:new-york:central-park-west": "f7e4393a3729fc1757dbc37b391b926122b8ee4ffa58a6d031d5b902f590f789",
	"hood:new-york:coney-island": "98f44c09394f307c647d92046daefb49cce65e4a7adfca195a3ebf72ef834808",
	"hood:new-york:the-battery": "1ccfb1e1893417561c788c0d90d9b86264cfab21bd7ae37742d01b4a7ef3b0fc",
	"route:new-york:pearl-street#1": "5d11bc3bcfa35a1d5449fa4b9cb979f6ef162050fe3e05373dfb3e74534f0327",
	"route:new-york:pearl-street#2": "dfa80c2bc775f1ca4102383a7faa932d92216f95b08bc958dd4f4ab132ea3248",
	"route:new-york:brooklyn-bridge#1": "218a84bfc6411f678325aece53eecd8af8e19410f8ad94a6af23ac934399aa74",
	"route:new-york:manhattan-bridge#1": "7c779ff0971f3961098edb9b1adef97142cb3ccea84d80fd8ae79132ca5fbefd",
	"route:new-york:the-bowery#1": "4cbc6799d12058bbbc688b14b2bba870c9b8482e19986468b6490acf69dfcd74",
	"route:new-york:hudson-river-greenway#1": "cdb072d19d74a9453d2fd23ab317e0643025246044712dec4c36092ebe6c6da0",
	"route:new-york:hudson-river-greenway#2": "eafc84182628a865b03ec2a4dabcde6f3c5306a47b2ca57ef9c6cf5862c1bb3b",
	"route:new-york:seventh-avenue#1": "2e8f92fa2f06388a1af9a5cb520944cc11cb49c90658e7d405614fcea6517c8f",
	"route:new-york:42nd-street#1": "085c07894a79806ed7c6863ccbad1508bc0c68d138b61abbdc5f4b9dcb1d3a9e",
	"route:new-york:fifth-avenue#1": "2e2bad92d32a61785315198cf05544d734310ef93be5adbfe3f4f4b14882c408",
	"route:new-york:broadway#1": "0d4bcd078f926c094b7e9f33976e5e6492a1d8a0f681991d7fece3c3d0b42e4f",
	"route:new-york:broadway#2": "8936b0efe24684f03f4da82f49de5a47ace696b8e123bb15c5166cb53e2095ab",
	"route:new-york:ocean-parkway#1": "9b74553cfae2473229fb570f1d1bd1ce3617e63063d4854d6bd261fbba5a870f",
}


func _fail(msg: String) -> bool:
	push_error("caricature_new_york_test: " + msg)
	return false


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


func _cleanup_live(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	Neighbourhoods.set_config_path_for_tests("")
	DB.close()
	for suf in ["", "-wal", "-shm"]:
		var p: String = TEST_DB_PATH + str(suf)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	if FileAccess.file_exists(TEST_TMP_PATH):
		DirAccess.remove_absolute(TEST_TMP_PATH)
	_rm_tree(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _hash_all_cells(compiled: Dictionary, area: Dictionary, cells: Array[Vector2i]) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for c in cells:
		var cr := CaricatureMap.cell_result(compiled, c, area)
		ctx.update(cr["tiles"] as PackedByteArray)
	return ctx.finish().hex_encode()


func _raw_walkable_bfs_reaches_other_end(compiled: Dictionary, solid_mask: PackedByteArray) -> bool:
	var w := int(compiled.get("w", 0))
	var h := int(compiled.get("h", 0))
	var ops: Array = compiled.get("openings", [])
	if ops.size() != 2 or w <= 0 or h <= 0:
		return false
	var op0: Array[Vector2i] = CaricatureCheck._local_outer_of_opening(ops[0] as Dictionary, w, h)
	var op1: Array[Vector2i] = CaricatureCheck._local_outer_of_opening(ops[1] as Dictionary, w, h)
	if op0.is_empty() or op1.is_empty():
		return false

	# Assemble full tile cls/var/mask grid from compiled cells
	var cls_g := PackedByteArray()
	var var_g := PackedByteArray()
	var msk_g := PackedByteArray()
	cls_g.resize(w * h)
	var_g.resize(w * h)
	msk_g.resize(w * h)
	var orig: Vector2i = compiled.get("origin", Vector2i.ZERO)
	var rows_c: int = int(compiled.get("rows", 1))
	var area_d := {"at": [orig.x, orig.y], "cells": [int(w / 32), rows_c]}
	for cy in range(rows_c):
		for cx in range(int(w / 32)):
			var cell := Vector2i(orig.x + cx, orig.y + rows_c - 1 - cy)
			var cr := CaricatureMap.cell_result(compiled, cell, area_d)
			var tb: PackedByteArray = cr["tiles"]
			for ly in range(32):
				for lx in range(32):
					var ti := (ly * 32 + lx) * 3
					var gi := (cy * 32 + ly) * w + (cx * 32 + lx)
					cls_g[gi] = tb[ti]
					var_g[gi] = tb[ti + 1]
					msk_g[gi] = tb[ti + 2]

	var op_mask := CaricatureCheck._build_opening_mask(w, h, ops)
	var seen := PackedByteArray()
	seen.resize(w * h)
	seen.fill(0)
	var q: Array[Vector2i] = []
	for p0 in op0:
		var idx0 := p0.y * w + p0.x
		if TileSynth2.is_walkable(cls_g[idx0], var_g[idx0], msk_g[idx0]) and (solid_mask.size() != w * h or solid_mask[idx0] == 0):
			seen[idx0] = 1
			q.append(p0)
	var hq := 0
	while hq < q.size():
		var cur := q[hq]
		hq += 1
		for d_v in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var d: Vector2i = d_v
			var nx: int = cur.x + d.x
			var ny: int = cur.y + d.y
			if not CaricatureCheck._in_play_bounds(nx, ny, w, h, op_mask):
				continue
			var nidx: int = ny * w + nx
			if seen[nidx] != 0:
				continue
			if not TileSynth2.is_walkable(cls_g[nidx], var_g[nidx], msk_g[nidx]):
				continue
			if solid_mask.size() == w * h and solid_mask[nidx] != 0:
				continue
			seen[nidx] = 1
			q.append(Vector2i(nx, ny))
	for p1 in op1:
		if seen[p1.y * w + p1.x] == 1:
			return true
	return false


func _check_leg1_guard_and_f206(aid: String, area: Dictionary, map_dict: Dictionary, comp: Dictionary, used_pics: Dictionary) -> bool:
	var fac := str(comp.get("faction", ""))
	if not ALLOWED_FACTIONS.has(fac):
		return _fail("%s Leg-1 invalid faction '%s'" % [aid, fac])
	var people: Array = map_dict.get("people", [])
	if people.size() != 1:
		return _fail("[F195] %s expected exactly 1 guard person, got %d" % [aid, people.size()])
	var pd: Dictionary = people[0]
	var gv: Variant = pd.get("guard", null)
	if not (gv is Dictionary):
		return _fail("[F195] %s guard person missing guard dict" % aid)
	var gd: Dictionary = gv as Dictionary
	if str(gd.get("faction", "")) != fac:
		return _fail("[F195] %s guard faction mismatch '%s' != '%s'" % [aid, str(gd.get("faction", "")), fac])
	if (gd.get("team", []) as Array).size() != 6:
		return _fail("[F195] %s guard team size != 6" % aid)
	if (gd.get("intro_lines", []) as Array).size() != 2 or str(gd.get("prompt_text", "")).is_empty() or (gd.get("decline_lines", []) as Array).is_empty() or (gd.get("win_lines", []) as Array).is_empty() or str(gd.get("after_line", "")).is_empty():
		return _fail("[F195] %s guard missing required intro/prompt/decline/win/after lines" % aid)

	var pic := int(gd.get("trainer_pic", -1))
	if not TrainerPicTest.ALLOWED_TRAINER_PICS.has(pic):
		return _fail("[F195] %s guard trainer_pic=%d not in ALLOWED_TRAINER_PICS" % [aid, pic])
	if aid == "route:new-york:manhattan-bridge#1" and (str(pd.get("id", "")) != "nyc_rt_manhattan_bridge" or pic != 9):
		return _fail("[F195] Yitzhak (%s) trainer_pic must be 9, got id=%s pic=%d" % [aid, str(pd.get("id", "")), pic])
	if aid == "route:new-york:ocean-parkway#1" and (str(pd.get("id", "")) != "nyc_rt_ocean_parkway" or pic != 11):
		return _fail("[F195] Yevgeny (%s) trainer_pic must be 11, got id=%s pic=%d" % [aid, str(pd.get("id", "")), pic])
	if used_pics.has(pic):
		return _fail("[F195] duplicate guard trainer_pic=%d on %s (already used by %s)" % [pic, aid, str(used_pics[pic])])
	used_pics[pic] = aid

	# F206 proof: raw solid_mask (guard on gap) blocks BFS; aside_at is valid & clear inside bounds
	var raw_solid: PackedByteArray = comp.get("solid_mask", PackedByteArray())
	if _raw_walkable_bfs_reaches_other_end(comp, raw_solid):
		return _fail("[F206] %s raw solid_mask failed to block Leg-1 BFS across barricade" % aid)

	var av: Variant = gd.get("aside_at", null)
	if not (av is Array) or (av as Array).size() != 2:
		return _fail("[F206] %s guard missing valid aside_at" % aid)
	var ax := int(av[0])
	var ay := int(av[1])
	var gx := int((pd.get("at", [-1, -1]) as Array)[0])
	var gy := int((pd.get("at", [-1, -1]) as Array)[1])
	var w := int(comp.get("w", 0))
	var h := int(comp.get("h", 0))
	if Vector2i(ax, ay) == Vector2i(gx, gy) or ax < CaricatureMap.BORDER or ax >= w - CaricatureMap.BORDER or ay < CaricatureMap.BORDER or ay >= h - CaricatureMap.BORDER:
		return _fail("[F206] %s aside_at (%d,%d) invalid vs guard (%d,%d)" % [aid, ax, ay, gx, gy])
	var cc_script: Script = CaricatureCheck
	var has_pg := false
	for m_v in cc_script.get_script_method_list():
		if str((m_v as Dictionary).get("name", "")) == "_post_guard_solid_mask":
			has_pg = true
			break
	if not has_pg:
		return _fail("[F206] %s CaricatureCheck missing _post_guard_solid_mask" % aid)
	var post_solid: PackedByteArray = cc_script.call("_post_guard_solid_mask", comp) as PackedByteArray
	if post_solid[gy * w + gx] != 0 or post_solid[ay * w + ax] != 1:
		return _fail("[F206] %s _post_guard_solid_mask did not relocate guard (%d,%d)->(%d,%d)" % [aid, gx, gy, ax, ay])
	return true


func _check_houses_survivors_and_landmarks(comp_by_id: Dictionary, areas: Array) -> bool:
	if not Neighbourhoods.is_ready("city:new-york"):
		return _fail("city:new-york must be ready=true from Item 215 onward")
	var checked_hoods := 0
	var house_paths: Dictionary = {}
	for a_v in areas:
		var area: Dictionary = a_v
		var aid := str(area.get("id", ""))
		var map_dict := CaricatureMap.load_map(CaricatureMap.resolve_map_path(str(area.get("map", ""))))
		for hv in (map_dict.get("hidden_items", []) as Array):
			if hv is Dictionary and (hv as Dictionary).has("note"):
				return _fail("forbidden note field on hidden item in %s" % aid)
		var out_cnt := (map_dict.get("people", []) as Array).size()
		var h_npcs := 0
		var seen_h: Dictionary = {}
		for src_l in [map_dict.get("objects", []), area.get("landmarks", [])]:
			for it_v in (src_l as Array):
				if not (it_v is Dictionary):
					continue
				var iid := str((it_v as Dictionary).get("interior", "")).strip_edges()
				if iid.is_empty():
					continue
				var ip := InteriorMap.resolve_interior_path(iid)
				if ip.find("/houses/") == -1 or seen_h.has(ip):
					continue
				seen_h[ip] = true
				house_paths[ip] = true
				var ic := InteriorCheck.compile_and_check(InteriorMap.load_json(ip))
				if not bool(ic.get("ok", false)):
					return _fail("house %s failed InteriorCheck: %s" % [ip, str(ic)])
				for fl_v in (InteriorMap.load_json(ip).get("floors", []) as Array):
					if fl_v is Dictionary:
						h_npcs += ((fl_v as Dictionary).get("npcs", []) as Array).size()
		if str(area.get("kind", "")) == "neighbourhood" or aid.begins_with("hood:"):
			checked_hoods += 1
			if out_cnt + h_npcs != 6:
				return _fail("%s expected survivors=6 (outdoor=%d + house=%d)" % [aid, out_cnt, h_npcs])
	if checked_hoods != 8 or house_paths.size() != 85:
		return _fail("expected 8 hoods and 85 house files, got hoods=%d houses=%d" % [checked_hoods, house_paths.size()])

	# Camp doctor camp_bed & Rosario field_kit_lines / tool_line
	var inf_ok := false
	for fl_v in (InteriorMap.load_json("res://data/interiors/new-york/houses/camp-infirmary.json").get("floors", []) as Array):
		for n_v in ((fl_v as Dictionary).get("npcs", []) as Array):
			var n: Dictionary = n_v
			if str(n.get("id", "")) == "nyc_camp_doctor" and bool(n.get("camp_bed", false)):
				inf_ok = true
	var tink_ok := false
	for fl_v in (InteriorMap.load_json("res://data/interiors/new-york/houses/camp-signal-shop.json").get("floors", []) as Array):
		for n_v in ((fl_v as Dictionary).get("npcs", []) as Array):
			var n: Dictionary = n_v
			if str(n.get("id", "")) == "nyc_camp_tinker" and (n.get("field_kit_lines", []) as Array).size() == 3 and not str(n.get("tool_line", "")).is_empty():
				tink_ok = true
	if not inf_ok or not tink_ok:
		return _fail("camp_bed or Rosario field_kit_lines/tool_line contract failed")

	# Greenwich Village boarded bike shop (an ordinary door, on the tile The Bicycle's quest names), Midtown Times Sq subway, Chinatown 5 lanterns, DUMBO 3 cranks
	var gv_comp: Dictionary = comp_by_id["hood:new-york:greenwich-village"]
	var bike_key := ""
	for st_v in (JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/new-york/key_bicycle.json")) as Dictionary)["steps"]:
		if (st_v as Dictionary).has("site_key"):
			bike_key = str(st_v["site_key"])
	var bike_ok := false
	for d_v in (gv_comp.get("doors", []) as Array):
		var d: Dictionary = d_v
		if "hood:new-york:greenwich-village:%d,%d" % [int(d.get("x", -1)), int(d.get("y", -1))] == bike_key and str(d.get("interior", "")).is_empty() and bool(d.get("is_ordinary", false)):
			bike_ok = true
	if not bike_ok:
		return _fail("Greenwich Village boarded bike shop searchable door missing at %s" % bike_key)

	var ch_signs: Array = comp_by_id["hood:new-york:chinatown"].get("signs", [])
	for lpfx in ["The Lees' window.", "The Chans' window", "The Wongs' window.", "The Ngs' window", "The Fongs' window"]:
		var hit := false
		for sv in ch_signs:
			if str((sv as Dictionary).get("text", "")).begins_with(lpfx):
				hit = true
				break
		if not hit:
			return _fail("Chinatown missing lantern sign '%s'" % lpfx)

	var du_signs: Array = comp_by_id["hood:new-york:dumbo"].get("signs", [])
	for cpfx in ["The carousel's north crank", "The carousel's east crank", "The carousel's south crank"]:
		var hit := false
		for sv in du_signs:
			if str((sv as Dictionary).get("text", "")).begins_with(cpfx):
				hit = true
				break
		if not hit:
			return _fail("DUMBO missing carousel crank sign '%s'" % cpfx)

	var mt_subway := false
	for dv in (comp_by_id["hood:new-york:midtown"].get("doors", []) as Array):
		if str((dv as Dictionary).get("interior", "")) == "new-york:subway":
			mt_subway = true
	if not mt_subway:
		return _fail("Midtown missing new-york:subway landmark entrance")
	return true


func _is_hood_tile_walkable(comp: Dictionary, area: Dictionary, pos: Vector2i) -> bool:
	var w := int(comp.get("w", 0))
	var h := int(comp.get("h", 0))
	if pos.x < 0 or pos.x >= w or pos.y < 0 or pos.y >= h:
		return false
	var sm: PackedByteArray = comp.get("solid_mask", PackedByteArray())
	if sm.size() == w * h and sm[pos.y * w + pos.x] != 0:
		return false
	var orig: Vector2i = comp.get("origin", Vector2i.ZERO)
	var rows_c := int(comp.get("rows", 1))
	var cx := int(pos.x / 32)
	var cy := int(pos.y / 32)
	var cell := Vector2i(orig.x + cx, orig.y + rows_c - 1 - cy)
	var cr := CaricatureMap.cell_result(comp, cell, area)
	var tb: PackedByteArray = cr["tiles"]
	var ti := ((pos.y % 32) * 32 + (pos.x % 32)) * 3
	return TileSynth2.is_walkable(tb[ti], tb[ti + 1], tb[ti + 2])


func _check_one_subway_line(lm: Dictionary, idoc: Dictionary, comp_by_id: Dictionary, areas_by_id: Dictionary) -> Dictionary:
	var iid := str(lm.get("interior", ""))
	var ic := InteriorCheck.compile_and_check(idoc)
	if not bool(ic.get("ok", false)):
		return {"ok": false, "error": "subway %s failed InteriorCheck: %s" % [iid, str(ic)]}
	var floors: Array = idoc.get("floors", [])
	if floors.size() != 3:
		return {"ok": false, "error": "subway %s expected 3 floors" % iid}
	var labels := [str((floors[0] as Dictionary).get("label", "")), str((floors[1] as Dictionary).get("label", "")), str((floors[2] as Dictionary).get("label", ""))]
	if labels != [str(lm.get("station_a", "")), "Tunnel", str(lm.get("station_b", ""))]:
		return {"ok": false, "error": "subway %s labels %s != expected stations" % [iid, str(labels)]}

	var warps := 0
	var ends: Array = lm.get("ends", [])
	for fi in [0, 2]:
		var fid := "A" if fi == 0 else "B"
		var hid := str(ends[0 if fi == 0 else 1])
		var comp: Dictionary = comp_by_id[hid]
		var matched_doors := 0
		var exp_land := Vector2i(-1, -1)
		for dv in (comp.get("doors", []) as Array):
			var dd: Dictionary = dv
			if int(dd.get("stamp_id", 0)) == 172 and str(dd.get("interior", "")) == iid and str(dd.get("interior_floor", "")) == fid:
				matched_doors += 1
				exp_land = Vector2i(int(dd.get("x", 0)), int(dd.get("y", 0)) + 1)
		if matched_doors != 1 or exp_land == Vector2i(16, 16):
			return {"ok": false, "error": "subway %s floor %s in %s bad entrance count=%d land=%s" % [iid, fid, hid, matched_doors, str(exp_land)]}
		if not _is_hood_tile_walkable(comp, areas_by_id[hid] as Dictionary, exp_land):
			return {"ok": false, "error": "subway %s floor %s exit_to.at %s not walkable in %s" % [iid, fid, str(exp_land), hid]}
		var fl_warps: Array = (floors[fi] as Dictionary).get("warps", [])
		if fl_warps.size() != 2:
			return {"ok": false, "error": "subway %s floor %s expected 2 warps, got %d" % [iid, fid, fl_warps.size()]}
		for wv in fl_warps:
			warps += 1
			var et: Dictionary = (wv as Dictionary).get("exit_to", {})
			var at_v: Array = et.get("at", [])
			if str(et.get("area_id", "")) != hid or at_v.size() != 2 or Vector2i(int(at_v[0]), int(at_v[1])) != exp_land:
				return {"ok": false, "error": "subway %s floor %s warp exit_to %s != [area=%s at=%s]" % [iid, fid, str(et), hid, str(exp_land)]}
	return {"ok": true, "warps": warps}


func _check_20_subway_entrances_and_40_warps(comp_by_id: Dictionary, areas_by_id: Dictionary) -> Dictionary:
	var f := FileAccess.open(NYC_SUBWAY_LORE_PATH, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "missing %s" % NYC_SUBWAY_LORE_PATH}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	var lines: Array = (parsed as Dictionary).get("lines", []) if parsed is Dictionary else []
	if lines.size() != 10:
		return {"ok": false, "error": "expected 10 subway lines in subway_lines.json, got %d" % lines.size()}

	var total_warps := 0
	var r_meta := {}
	var r_doc := {}
	for l_v in lines:
		var lm: Dictionary = l_v
		var iid := str(lm.get("interior", ""))
		var idoc := InteriorMap.load_json(InteriorMap.resolve_interior_path(iid))
		var lr := _check_one_subway_line(lm, idoc, comp_by_id, areas_by_id)
		if not bool(lr.get("ok", false)):
			return lr
		total_warps += int(lr.get("warps", 0))
		if iid == "new-york:line-r":
			r_meta = lm
			r_doc = idoc
	if total_warps != 40:
		return {"ok": false, "error": "expected 40 exit_to warps across 10 subway lines, got %d" % total_warps}
	return {"ok": true, "r_meta": r_meta, "r_doc": r_doc}


func _check_r2_falsifiers(ch_area: Dictionary, ch_map: Dictionary, ch_comp: Dictionary, ps_area: Dictionary, ps_map: Dictionary, r_meta: Dictionary, r_doc: Dictionary, comp_by_id: Dictionary, areas_by_id: Dictionary) -> bool:
	# 1. 7th outdoor survivor in Chinatown must fail T6
	var open_spot := Vector2i(-1, -1)
	var tr: Array = ch_map["town"][0]
	var rows: Array = ch_map["rows"]
	var used: Dictionary = {}
	for k in ["people", "signs", "street_pokemon", "hidden_items"]:
		for it_v in (ch_map.get(k, []) as Array):
			used[Vector2i(int(it_v["at"][0]), int(it_v["at"][1]))] = true
	for y in range(int(tr[1]) + 12, int(tr[1]) + 14):
		for x in range(int(tr[0]) + 14, int(tr[0]) + 22):
			if (str(rows[y])[x] == "=" or str(rows[y])[x] == "-") and not used.has(Vector2i(x, y)):
				open_spot = Vector2i(x, y)
				break
		if open_spot.x >= 0:
			break
	if open_spot.x < 0:
		return _fail("R2 falsifier failed finding open avenue tile in Chinatown")
	var over_map := ch_map.duplicate(true)
	var ppl: Array = over_map.get("people", [])
	ppl.append({"id": "ny_f_extra", "name": "Extra", "at": [open_spot.x, open_spot.y], "facing": "S", "sprite": "town_man", "role": "talk", "lines": ["Extra."]})
	over_map["people"] = ppl
	var c7 := CaricatureMap.compile(ch_area, over_map, MapConstants.MAP_SEED)
	var tc7 := CaricatureCheck.check_town(c7, ch_area)
	if bool(tc7.get("ok", true)) or not (tc7.get("failed_rules", []) as Array).has("T6"):
		return _fail("R2 falsifier: 7th survivor in Chinatown must fail T6, got %s" % str(tc7))

	# 2. Raising tall grass >= 15% on Pearl Street #1 faction route must fail P5
	var over_ps := ps_map.duplicate(true)
	var rps: Array = over_ps.get("rows", [])
	var converted := 0
	for y in range(3, rps.size() - 3):
		var rs := str(rps[y])
		for x in range(3, rs.length() - 3):
			if converted >= 400:
				break
			if rs[x] == "=" or rs[x] == "-" or rs[x] == ".":
				rs = rs.substr(0, x) + "," + rs.substr(x + 1)
				converted += 1
		rps[y] = rs
	over_ps["rows"] = rps
	var cps := CaricatureMap.compile(ps_area, over_ps, MapConstants.MAP_SEED)
	var m_ps := CaricatureCheck.measure(cps, ps_area)
	if bool(m_ps.get("ok", true)) or not (m_ps.get("failed_rules", []) as Array).has("P5"):
		return _fail("R2 falsifier: 15%% tall grass on Pearl St #1 must fail P5, got %s" % str(m_ps))

	# 3. Falsifier: reverting one line door exit_to.at back to placeholder [16, 16] must fail door check
	var bad_r := r_doc.duplicate(true)
	((bad_r["floors"] as Array)[0]["warps"] as Array)[0]["exit_to"]["at"] = [16, 16]
	var bad_res := _check_one_subway_line(r_meta, bad_r, comp_by_id, areas_by_id)
	if bool(bad_res.get("ok", true)):
		return _fail("R2 falsifier: [16, 16] placeholder exit_to.at on line-r floor A must fail")
	return true


static func _stub_species(dex: int) -> Dictionary:
	return {"dex": dex, "types": ["normal"], "gender_rate": 4, "capture_rate": 255, "base_exp": 64, "growth_rate_id": 2, "abilities": [50], "hidden_ability_id": 0, "base_stats": {"hp": 50, "atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 60}, "ev_yield": {"hp": 0, "atk": 1, "def": 0, "spa": 0, "spd": 0, "spe": 0}}


static func _stub_move(mid: int) -> Dictionary:
	return {"id": mid, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 20, "priority": 0, "target": "selected-pokemon"}


func _step_walker(w: PlayerWalker, dir: Vector2i) -> void:
	w.step_simulation(PlayerWalker.walk_step_duration() + 0.002, dir, false)


func _walk_dir(w: PlayerWalker, dir: Vector2i, steps: int) -> void:
	var fstr := "S"
	if dir.y < 0: fstr = "N"
	elif dir.x > 0: fstr = "E"
	elif dir.x < 0: fstr = "W"
	if w.facing != fstr:
		_step_walker(w, dir)
	for _i in range(steps):
		_step_walker(w, dir)


# One tile and no further: the key goes down until the step has begun, then comes up.
func _one_step(w: PlayerWalker, dir: Vector2i) -> void:
	w.step_simulation(PlayerWalker.turn_delay_duration() + 0.01, dir, false)
	w.step_simulation(PlayerWalker.walk_step_duration(), Vector2i.ZERO, false)


# Walks the open floor to `goal` by the shortest way, step by step: every line has its own plan, so no step is written down.
func _walk_floor_to(iv: Node, w: PlayerWalker, goal: Vector2i) -> bool:
	var fs: Vector2i = iv.call("get_floor_size")
	var came := {w.grid_pos: Vector2i.ZERO}
	var q: Array[Vector2i] = [w.grid_pos]
	while not q.is_empty() and not came.has(goal):
		var cur: Vector2i = q.pop_front()
		for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var n: Vector2i = cur + d
			if came.has(n) or n.x < 0 or n.y < 0 or n.x >= fs.x or n.y >= fs.y:
				continue
			if n == goal or bool(iv.call("is_tile_passable_for_walker", n.x, n.y)):
				came[n] = d
				q.append(n)
	if not came.has(goal):
		return false
	var steps: Array[Vector2i] = []
	var c := goal
	while came[c] != Vector2i.ZERO:
		steps.push_front(came[c])
		c -= came[c]
	for d in steps:
		_one_step(w, d)
	return true


# Rides line R from one platform to the other: down or up its stairs, the length of the tunnel, and out of the far door.
func _ride_line_r(m: Node, iv: Node, w: PlayerWalker, order: Array) -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/new-york/lines/r.json"))
	var stairs := {}
	for f in doc["floors"]:
		for st in f["stairs"]:
			stairs["%s>%s" % [f["floor_id"], st["to_floor"]]] = Vector2i(int(st["at"][0]), int(st["at"][1]))
	for i in range(order.size() - 1):
		_walk_floor_to(iv, w, stairs["%s>%s" % [order[i], order[i + 1]]])
	for f in doc["floors"]:
		if str(f["floor_id"]) == str(order[-1]):
			_walk_floor_to(iv, w, Vector2i(int(f["warps"][0]["at"][0]), int(f["warps"][0]["at"][1])))
	for _s in range(3):
		if m.get_node_or_null("InteriorView") == null:
			break
		_one_step(w, Vector2i(0, 1))


func _tap_key(vp: Viewport, kc: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = kc
		ev.physical_keycode = kc
		ev.pressed = pressed
		vp.push_input(ev)


func _check_live_ny_f195_and_f196(comp_by_id: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))

	DB.close()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", "city:new-york")
	NeighbourhoodProgress.ensure_camp(DB, "city:new-york")
	var rng := RandomNumberGenerator.new()
	rng.seed = 21399
	var mon := PokemonRef.generate_wild(607, 25, rng, {"uid": "ny_live_mon", "species_data": _stub_species(607), "move_lookup": Callable(self, "_stub_move"), "learnset": []})
	mon.moves = [{"move_id": 33, "pp": 20, "pp_max": 20}]
	mon.recalc_stats(_stub_species(607))
	mon.current_hp = int(mon.stats["hp"])
	DB.save_pokemon_instance(mon)
	DB.set_party_slot(0, mon.uid)
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})

	var now := int(Time.get_unix_time_from_system())
	for aid in ["hood:new-york:the-battery", "route:new-york:pearl-street", "route:new-york:pearl-street#1", "hood:new-york:chinatown"]:
		DB.upsert_neighbourhood_state(aid, "city:new-york", 2 if aid.ends_with("battery") else 1, "pick", now)

	var m: Node2D = MainScript.new()
	m.set_meta("skip_ready_boot", true)
	add_child(m)
	var mv: Node = m.distort_to_place("city:new-york", true)
	if mv == null:
		_cleanup_live([m])
		return _fail("live F195/F196: distort_to_place('city:new-york') returned null")

	# F195: Live Pearl St #1 guard speaks intro_lines strictly BEFORE prompt_text & battle
	# Run before InteriorView temporarily toggles mv.process_mode=DISABLED within this synchronous frame.
	var ps_comp := mv._caricature_compiled_by_area["route:new-york:pearl-street#1"] as Dictionary
	var g_dict: Dictionary = (ps_comp.get("people", []) as Array)[0]
	var g_pos := Vector2i(int(g_dict.get("x", 0)), int(g_dict.get("y", 0)))
	var g_facing := str(g_dict.get("facing", "S"))
	var stand_off := Vector2i(0, 1)
	var face_player := "N"
	if g_facing == "W":
		stand_off = Vector2i(-1, 0)
		face_player = "E"
	elif g_facing == "E":
		stand_off = Vector2i(1, 0)
		face_player = "W"
	elif g_facing == "N":
		stand_off = Vector2i(0, -1)
		face_player = "S"
	var g_intro: Array = (g_dict.get("guard", {}) as Dictionary).get("intro_lines", [])
	mv.call("enable_walk_mode", "route:new-york:pearl-street#1", g_pos + stand_off, face_player)
	_tap_key(mv.get_viewport(), KEY_ENTER)
	var dlg: Control = mv.call("get_dialogue_box") as Control
	var seen: Array[String] = []
	for _i in range(6):
		if dlg == null or not bool(dlg.call("is_open")):
			break
		seen.append(str(dlg.call("current_text")))
		_tap_key(mv.get_viewport(), KEY_ENTER)
	var pr: Control = mv.call("get_trainer_battle_prompt") as Control
	if seen.size() != 2 or seen[0] != str(g_intro[0]) or seen[1] != str(g_intro[1]) or pr == null or not bool(pr.call("is_open")):
		_cleanup_live([m])
		return _fail("[F195] live Pearl St #1 guard intro order mismatch: seen=%s exp=%s" % [str(seen), str(g_intro)])
	_tap_key(mv.get_viewport(), KEY_DOWN)
	_tap_key(mv.get_viewport(), KEY_ENTER)
	if dlg != null and bool(dlg.call("is_open")):
		_tap_key(mv.get_viewport(), KEY_ENTER)

	# F196: Battery 172 -> Line R (A->T->B) -> Chinatown -> Line R (B->T->A) -> Battery!
	var no_enc_rng := RandomNumberGenerator.new()
	for s in range(1, 5000):
		no_enc_rng.seed = s
		if no_enc_rng.randf() >= 0.99:
			no_enc_rng.seed = s
			break
	var bat_land := Vector2i(-1, -1)
	var ch_land := Vector2i(-1, -1)
	for dv in (comp_by_id["hood:new-york:the-battery"].get("doors", []) as Array):
		if str((dv as Dictionary).get("interior", "")) == "new-york:line-r":
			bat_land = Vector2i(int(dv["x"]), int(dv["y"]) + 1)
	for dv in (comp_by_id["hood:new-york:chinatown"].get("doors", []) as Array):
		if str((dv as Dictionary).get("interior", "")) == "new-york:line-r":
			ch_land = Vector2i(int(dv["x"]), int(dv["y"]) + 1)

	mv.call("enable_walk_mode", "hood:new-york:the-battery", bat_land, "N")
	_step_walker(mv.call("get_player_walker") as PlayerWalker, Vector2i(0, -1))
	var iv: Node = m.get_node_or_null("InteriorView")
	if iv == null or str(iv.call("get_current_floor_id")) != "A":
		_cleanup_live([m])
		return _fail("[F196] Battery 172 door did not open line-r floor A")
	iv.call("set_encounter_rng_for_test", no_enc_rng, Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	var w: PlayerWalker = iv.call("get_player_walker") as PlayerWalker
	_ride_line_r(m, iv, w, ["A", "T", "B"])
	if not mv.visible or str(mv.call("get_current_walk_area_id")) != "hood:new-york:chinatown":
		_cleanup_live([m])
		return _fail("[F196] R train A->T->B did not emerge in Chinatown")
	var got_ch := CaricatureWalkerGrid.global_to_local(mv._caricature_compiled_by_area["hood:new-york:chinatown"] as Dictionary, (mv.call("get_player_walker") as PlayerWalker).grid_pos.x, (mv.call("get_player_walker") as PlayerWalker).grid_pos.y)
	if got_ch != ch_land:
		_cleanup_live([m])
		return _fail("[F196] Chinatown exit_to.at got %s expected %s" % [str(got_ch), str(ch_land)])

	# Return walk: Chinatown 172 -> B -> T -> A -> Battery! (facing is S on exit, so turn N first then step onto 172 door)
	_walk_dir(mv.call("get_player_walker") as PlayerWalker, Vector2i(0, -1), 1)
	iv = m.get_node_or_null("InteriorView")
	if iv == null or str(iv.call("get_current_floor_id")) != "B":
		_cleanup_live([m])
		return _fail("[F196] Chinatown 172 door did not open line-r floor B")
	iv.call("set_encounter_rng_for_test", no_enc_rng, Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	w = iv.call("get_player_walker") as PlayerWalker
	_ride_line_r(m, iv, w, ["B", "T", "A"])
	if not mv.visible or str(mv.call("get_current_walk_area_id")) != "hood:new-york:the-battery":
		_cleanup_live([m])
		return _fail("[F196] R train B->T->A return did not emerge in The Battery (floor=%s pos=%s)" % [str(iv.call("get_current_floor_id") if is_instance_valid(iv) else "null"), str(w.grid_pos if is_instance_valid(w) else Vector2i(-1, -1))])
	var got_bat := CaricatureWalkerGrid.global_to_local(mv._caricature_compiled_by_area["hood:new-york:the-battery"] as Dictionary, (mv.call("get_player_walker") as PlayerWalker).grid_pos.x, (mv.call("get_player_walker") as PlayerWalker).grid_pos.y)
	if got_bat != bat_land:
		_cleanup_live([m])
		return _fail("[F196] Battery return exit_to.at got %s expected %s" % [str(got_bat), str(bat_land)])

	_cleanup_live([m])
	return true


func run_test() -> bool:
	Neighbourhoods.set_config_path_for_tests("")
	var areas: Array = Neighbourhoods.areas_of("city:new-york")
	if areas.size() != 22:
		return _fail("expected 22 NY blocks (camp+8+13), got %d" % areas.size())
	var routes: Array = Neighbourhoods.routes_of("city:new-york")
	if routes.size() != 10:
		return _fail("expected 10 NY routes, got %d" % routes.size())

	var comp_by_id: Dictionary = {}
	var meas_by_id: Dictionary = {}
	var areas_by_id: Dictionary = {}
	var map_by_id: Dictionary = {}
	var used_pics: Dictionary = {}
	var all_ok := true

	for a_v in areas:
		var area: Dictionary = a_v
		var aid := str(area.get("id", ""))
		areas_by_id[aid] = area
		var mpath := CaricatureMap.resolve_map_path(str(area.get("map", "")))
		var map_dict := CaricatureMap.load_map(mpath)
		if map_dict.is_empty():
			return _fail("missing/invalid map for %s (%s)" % [aid, mpath])
		map_by_id[aid] = map_dict

		var comp := CaricatureMap.compile(area, map_dict, MapConstants.MAP_SEED)
		if not bool(comp.get("ok", false)) or not (comp.get("errors", []) as Array).is_empty():
			return _fail("%s compile failed: %s" % [aid, str(comp.get("errors", []))])
		var m := CaricatureCheck.measure(comp, area)
		if not bool(m.get("ok", false)) or int(m.get("art_pending", -1)) != 0:
			all_ok = _fail("%s measure failed (pending=%d): %s" % [aid, int(m.get("art_pending", -1)), str(m)])
		comp_by_id[aid] = comp
		meas_by_id[aid] = m

		var akind := str(area.get("kind", ""))
		var is_camp_a := (akind == "camp" or aid.begins_with("camp:"))
		var is_route_a := (akind == "route" or aid.begins_with("route:"))
		if not is_route_a:
			var tc := CaricatureCheck.check_town(comp, area)
			if not bool(tc.get("ok", false)):
				all_ok = _fail("%s check_town failed: %s" % [aid, str(tc)])
		if not is_camp_a:
			var rgc := CaricatureCheck.check_route_ground(comp, area)
			if not bool(rgc.get("ok", false)):
				all_ok = _fail("%s check_route_ground failed: %s" % [aid, str(rgc)])

		if is_route_a and aid.ends_with("#1"):
			if not _check_leg1_guard_and_f206(aid, area, map_dict, comp, used_pics):
				all_ok = false
		elif is_route_a and aid.ends_with("#2"):
			if not (map_dict.get("people", []) as Array).is_empty():
				all_ok = _fail("%s Leg-2 must have 0 people" % aid)

		var sha1 := _hash_all_cells(comp, area, Neighbourhoods.block_cells(area))
		var sha2 := _hash_all_cells(CaricatureMap.compile(area, map_dict, MapConstants.MAP_SEED), area, Neighbourhoods.block_cells(area))
		if sha1 != sha2:
			return _fail("%s compilation non-deterministic" % aid)
		var exp_sha := str(PINNED_SHA256.get(aid, ""))
		if exp_sha.is_empty():
			print("[NY SHA256] \"%s\": \"%s\"," % [aid, sha1])
			all_ok = false
		elif sha1 != exp_sha:
			all_ok = _fail("%s SHA-256 mismatch: got %s expected %s" % [aid, sha1, exp_sha])

	for r_v in routes:
		var r_d: Dictionary = r_v
		var rc := CaricatureCheck.check_route(r_d, comp_by_id, meas_by_id)
		if not bool(rc.get("ok", false)):
			all_ok = _fail("route %s check_route failed: %s" % [str(r_d.get("id", "")), str(rc)])

	var cc := CaricatureCheck.check_city("city:new-york", comp_by_id)
	if not bool(cc.get("ok", false)) or int(cc.get("openings_aligned", 0)) != 23 or int(cc.get("openings_total", 0)) != 23 or int(cc.get("connected", 0)) != 8:
		all_ok = _fail("city:new-york C0/C1 check failed: %s" % str(cc))

	if not _check_houses_survivors_and_landmarks(comp_by_id, areas):
		all_ok = false
	var sw_res := _check_20_subway_entrances_and_40_warps(comp_by_id, areas_by_id)
	if not bool(sw_res.get("ok", false)):
		all_ok = _fail(str(sw_res.get("error", "subway check failed")))
	elif not _check_r2_falsifiers(areas_by_id["hood:new-york:chinatown"], map_by_id["hood:new-york:chinatown"], comp_by_id["hood:new-york:chinatown"], areas_by_id["route:new-york:pearl-street#1"], map_by_id["route:new-york:pearl-street#1"], sw_res["r_meta"] as Dictionary, sw_res["r_doc"] as Dictionary, comp_by_id, areas_by_id):
		all_ok = false
	if not _check_live_ny_f195_and_f196(comp_by_id):
		all_ok = false
	return all_ok
