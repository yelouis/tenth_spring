extends Node

# game/tests/caricature_philadelphia_test.gd — Philadelphia Caricature Maps, Houses & Routes Contract Test (Item 184 / M246 / F171)
# Contract: docs/implementation_plan_caricature_rollout.md §5.3, §6.1–§6.6; docs/agent_execution_guide.md §3.6

const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const CaricatureCheck := preload("res://world/caricature/caricature_check.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const MapConstants := preload("res://world/map_constants.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")

const PINNED_SHA256: Dictionary = {
	"camp:philadelphia": "8c18f6a496c5bb1be7c333d692216d45e7d6a12768a795c6bae7e8462dc56b66",
	"hood:philadelphia:market-east": "7c54234c8b551263eac140002b1cbcaea6930e8c1dcf5d7c8e1309db35193125",
	"hood:philadelphia:logan-square": "26df24bed64b1cb27db51b87b86d184b80626f6d2116758012dada7ae624cf85",
	"hood:philadelphia:south-street": "a4957489c7eaa7f0db288d5fa8a7f6588c4b92a116f866f8c29cd0f268207ac3",
	"hood:philadelphia:fairmount": "2e3f68233f7f38401821027740212d429e5877a7ea671cc6401a211c388a6bb5",
	"hood:philadelphia:university-city": "94b5ea2f16ffa70e467d4e2b2544a7a21d396467f8a45f068b04e1aecf50669e",
	"hood:philadelphia:south-philadelphia": "500506275a1543de0e75e0b22b24ed0c78d30f7e32a4b99d4c25b9c836559622",
	"hood:philadelphia:wissahickon": "dd9c0e1713467e79e3e936b4fe9a262623ff55156e77a07ad12416d64f376564",
	"hood:philadelphia:old-city": "2e0c91ff28301ed5e60a1ec88fda76ee1e501f5e7b4bf37676a57f1a5cd67c30",
	"route:philadelphia:market-street#1": "810a1988338484c63c9af1f6b7805901a1e5c58380ea8bf7c29eadeb143c2676",
	"route:philadelphia:seventh-street#1": "69a28d35b4275d4ca156d6779ff1a7ac6fa9a1796a4c1b5ff6f9f6d300c438e4",
	"route:philadelphia:society-hill#1": "3f318883e08f8c706ea9f1265c220ddd25968cdd936de0e926803a98cdf324fd",
	"route:philadelphia:the-parkway#1": "6b40ba0a2e5e94e79d14c14e58996b4a0ddc9c47dbf5feeda6121ac935bed18e",
	"route:philadelphia:arch-street#1": "fd7fe83214043d81b5a248c9b430a72a3506e1f6ea493fa646e4cae564231b8b",
	"route:philadelphia:schuylkill-banks#1": "7ebd7dc422243c5bc2d7045808b72debd03f2cd9c96e9d7ce5e0dbf6208aefc9",
	"route:philadelphia:schuylkill-river-trail#1": "6a84266e4f8f3c419bcccacbbb79efdf7b44c2e774a51b03765ef944d58f6b8d",
	"route:philadelphia:kelly-drive#1": "8b5896dcdcaefdb108ae6b221541a3f14090fb7450528cfe413d1cd9fcc0b386",
	"route:philadelphia:passyunk-avenue#1": "b0489ab62444e43a2c711025ee0fbbcc36c770095c61bce4a838d30b4959cfc6",
	"route:philadelphia:grays-ferry#1": "956c215e5f088a35ebec2acaf6db22899b1304140554a02e2e5ca40fca4cef25",
	"route:philadelphia:grays-ferry#2": "60ea22cc927cf857c706fb8e06bda8d7d0979d5aded5acccabde34dbdbea880c",
}


func _hash_all_cells(compiled: Dictionary, area: Dictionary, cells: Array[Vector2i]) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for c in cells:
		var cr := CaricatureMap.cell_result(compiled, c, area)
		var t: PackedByteArray = cr["tiles"]
		ctx.update(t)
	return ctx.finish().hex_encode()


func _find_open_town_floor(compiled: Dictionary, map_dict: Dictionary, town_rect: Array) -> Vector2i:
	var rows_arr: Array = map_dict.get("rows", [])
	var rx0 := int(town_rect[0])
	var ry0 := int(town_rect[1])
	var rx1 := rx0 + int(town_rect[2])
	var ry1 := ry0 + int(town_rect[3])
	var used: Dictionary = {}
	for po_v in (compiled.get("placed_objects", []) as Array):
		var po: Dictionary = po_v
		var ox := int(po.get("x", 0))
		var oy := int(po.get("y", 0))
		var ow := int(po.get("w", 1))
		var oh := int(po.get("h", 1))
		for yy in range(oy, oy + oh + 1):
			for xx in range(ox, ox + ow):
				used[Vector2i(xx, yy)] = true
	for fx_v in (compiled.get("fixtures", []) as Array):
		var fx: Dictionary = fx_v
		for yy in range(int(fx["y"]), int(fx["y"]) + int(fx["h"])):
			for xx in range(int(fx["x"]), int(fx["x"]) + int(fx["w"])):
				used[Vector2i(xx, yy)] = true
	for k in ["people", "signs", "street_pokemon", "hidden_items"]:
		for it_v in (map_dict.get(k, []) as Array):
			var it: Dictionary = it_v
			used[Vector2i(int(it["at"][0]), int(it["at"][1]))] = true
	var lp: Variant = map_dict.get("lamp", null)
	if lp is Array and (lp as Array).size() == 2:
		for dy in range(-1, 2):
			used[Vector2i(int(lp[0]), int(lp[1]) + dy)] = true
	for y in range(ry0 + 2, ry1 - 2):
		var rstr := str(rows_arr[y])
		for x in range(rx0 + 2, rx1 - 2):
			var ch := rstr[x]
			if (ch == "." or ch == "-" or ch == "#") and not used.has(Vector2i(x, y)):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _check_t6_falsifiers(me_area: Dictionary, me_map: Dictionary, me_comp: Dictionary) -> bool:
	var town_rects: Array = me_map.get("town", [])
	if town_rects.is_empty():
		push_error("caricature_philadelphia_test: market-east missing town rects for falsifiers")
		return false
	var spot := _find_open_town_floor(me_comp, me_map, town_rects[0] as Array)
	if spot.x < 0:
		push_error("caricature_philadelphia_test: could not locate open town tile in market-east for falsifiers")
		return false

	# Decision 140 / Item 194 (a, falsifying): market-east has survivors=6 (4 outdoor + 2 house;
	# Reading Terminal's 3 famous-interior NPCs are not counted), and T6 passes.
	var tc_me := CaricatureCheck.check_town(me_comp, me_area)
	if not bool(tc_me.get("ok", false)) or int(tc_me.get("survivors", -1)) != 6:
		push_error("caricature_philadelphia_test: [Item 194 (a)] expected market-east ok=true and survivors=6, got ok=%s survivors=%d failed=%s" % [
			str(tc_me.get("ok")), int(tc_me.get("survivors", -1)), str(tc_me.get("failed_rules", []))
		])
		return false

	# Decision 140 / Item 194 (b): adding a 7th outdoor person must fail T6 (strict MAX_SURVIVORS_HOOD == 6 cap).
	var over_surv: Dictionary = me_map.duplicate(true)
	var ppl_arr: Array = over_surv.get("people", [])
	ppl_arr.append({
		"id": "phl_test_extra_survivor",
		"name": "Test Visitor",
		"at": [spot.x, spot.y],
		"facing": "S",
		"sprite": "town_man",
		"role": "talk",
		"lines": ["Synthetic cap check line."],
	})
	over_surv["people"] = ppl_arr
	var comp_s := CaricatureMap.compile(me_area, over_surv, MapConstants.MAP_SEED)
	if not bool(comp_s.get("ok", false)):
		push_error("caricature_philadelphia_test: [Item 194 (b)] compile failed: %s" % str(comp_s.get("errors", [])))
		return false
	var tc_s := CaricatureCheck.check_town(comp_s, me_area)
	if int(tc_s.get("survivors", 0)) != 7:
		push_error("caricature_philadelphia_test: [Item 194 (b)] expected survivors=7, got %d" % int(tc_s.get("survivors", 0)))
		return false
	var failed_s: Array = tc_s.get("failed_rules", [])
	if bool(tc_s.get("ok", true)) or not failed_s.has("T6"):
		push_error("caricature_philadelphia_test: [Item 194 (b)] survivors=7 must fail T6, got ok=%s failed=%s" % [str(tc_s.get("ok")), str(failed_s)])
		return false

	# R2 falsifier (§3.6): adding a 10th visible item in market-east's town core (9 -> 10) must fail T6.
	var over_item: Dictionary = me_map.duplicate(true)
	var rows_copy: Array = over_item.get("rows", [])
	var row_str := str(rows_copy[spot.y])
	rows_copy[spot.y] = row_str.substr(0, spot.x) + "!" + row_str.substr(spot.x + 1)
	over_item["rows"] = rows_copy
	var comp_i := CaricatureMap.compile(me_area, over_item, MapConstants.MAP_SEED)
	if not bool(comp_i.get("ok", false)):
		push_error("caricature_philadelphia_test: [R2 falsifier] compile failed: %s" % str(comp_i.get("errors", [])))
		return false
	var tc_i := CaricatureCheck.check_town(comp_i, me_area)
	if int(tc_i.get("town_items", 0)) != 10:
		push_error("caricature_philadelphia_test: [R2 falsifier] expected town_items=10, got %d" % int(tc_i.get("town_items", 0)))
		return false
	var failed_i: Array = tc_i.get("failed_rules", [])
	if bool(tc_i.get("ok", true)) or not failed_i.has("T6"):
		push_error("caricature_philadelphia_test: [R2 falsifier] 10th town item must fail T6, got ok=%s failed=%s" % [str(tc_i.get("ok")), str(failed_i)])
		return false

	return true


func _check_dc_and_phl_survivors_from_files(phl_compiled_by_id: Dictionary) -> bool:
	# Item 194 (c): for every DC and Philadelphia neighbourhood, survivors equals outdoor people
	# plus people in the house interiors its doors open into (worked out from files), in 3..6.
	var checked_hoods := 0
	for pid in ["city:washington-dc", "city:philadelphia"]:
		for a_v in Neighbourhoods.areas_of(pid):
			var area: Dictionary = a_v
			var aid := str(area.get("id", ""))
			var akind := str(area.get("kind", ""))
			if akind != "neighbourhood" and not aid.begins_with("hood:"):
				continue
			checked_hoods += 1
			var map_path := CaricatureMap.resolve_map_path(str(area.get("map", "")))
			var map_dict := CaricatureMap.load_map(map_path)
			if map_dict.is_empty():
				push_error("caricature_philadelphia_test: [Item 194 (c)] missing map for %s" % aid)
				return false
			var comp: Dictionary = phl_compiled_by_id[aid] if phl_compiled_by_id.has(aid) else CaricatureMap.compile(area, map_dict, MapConstants.MAP_SEED)
			if not bool(comp.get("ok", false)):
				push_error("caricature_philadelphia_test: [Item 194 (c)] compile failed for %s" % aid)
				return false
			var outdoor_count := (map_dict.get("people", []) as Array).size()
			var seen_houses: Dictionary = {}
			var house_npc_count := 0
			for source_list in [map_dict.get("objects", []), area.get("landmarks", [])]:
				for item_v in (source_list as Array):
					if not (item_v is Dictionary):
						continue
					var iid := str((item_v as Dictionary).get("interior", "")).strip_edges()
					if iid.is_empty():
						continue
					var ipath := InteriorMap.resolve_interior_path(iid)
					if ipath.find("/houses/") == -1 or seen_houses.has(ipath):
						continue
					seen_houses[ipath] = true
					var idoc := InteriorMap.load_json(ipath)
					for flv in (idoc.get("floors", []) as Array):
						if flv is Dictionary:
							house_npc_count += ((flv as Dictionary).get("npcs", []) as Array).size()
			var expected_survivors := outdoor_count + house_npc_count
			if expected_survivors < 3 or expected_survivors > 6:
				push_error("caricature_philadelphia_test: [Item 194 (c)] %s expected survivors %d (outdoor=%d + house=%d) outside 3..6" % [
					aid, expected_survivors, outdoor_count, house_npc_count
				])
				return false
			var tc := CaricatureCheck.check_town(comp, area)
			if not bool(tc.get("ok", false)) or int(tc.get("survivors", -1)) != expected_survivors:
				push_error("caricature_philadelphia_test: [Item 194 (c)] %s check_town ok=%s survivors=%d != expected=%d (failed=%s)" % [
					aid, str(tc.get("ok")), int(tc.get("survivors", -1)), expected_survivors, str(tc.get("failed_rules", []))
				])
				return false
	if checked_hoods != 16:
		push_error("caricature_philadelphia_test: [Item 194 (c)] expected 16 DC+PHL neighbourhoods, checked %d" % checked_hoods)
		return false
	return true


func _check_phl_house_and_landmark_contracts(compiled_by_id: Dictionary) -> bool:
	# City is live from Item 186 onward
	if not Neighbourhoods.is_ready("city:philadelphia"):
		push_error("caricature_philadelphia_test: city:philadelphia must be ready=true from Item 186 onward")
		return false

	# Dr. Okafor camp_bed & Caretaker Joaquin field_kit_lines/tool_line
	var inf_doc := InteriorMap.load_json("res://data/interiors/philadelphia/houses/camp-infirmary.json")
	var found_bed := false
	for fl_v in (inf_doc.get("floors", []) as Array):
		for npc_v in ((fl_v as Dictionary).get("npcs", []) as Array):
			var npc: Dictionary = npc_v
			if str(npc.get("id", "")) == "phl_camp_doctor" and bool(npc.get("camp_bed", false)):
				found_bed = true
	if not found_bed:
		push_error("caricature_philadelphia_test: phl_camp_doctor missing camp_bed=true in camp-infirmary.json")
		return false

	var ws_doc := InteriorMap.load_json("res://data/interiors/philadelphia/houses/camp-lamp-workshop.json")
	var found_kit := false
	for fl_v in (ws_doc.get("floors", []) as Array):
		for npc_v in ((fl_v as Dictionary).get("npcs", []) as Array):
			var npc: Dictionary = npc_v
			if str(npc.get("id", "")) == "phl_camp_caretaker":
				var fkl: Array = npc.get("field_kit_lines", [])
				var tl := str(npc.get("tool_line", ""))
				if fkl.size() == 3 and not tl.is_empty():
					found_kit = true
	if not found_kit:
		push_error("caricature_philadelphia_test: phl_camp_caretaker missing field_kit_lines(3) or tool_line in camp-lamp-workshop.json")
		return false

	# Fairmount boarded bike shop searchable doorway (54, 22) with no interior
	var fm_comp: Dictionary = compiled_by_id.get("hood:philadelphia:fairmount", {})
	var found_bike_door := false
	for d_v in (fm_comp.get("doors", []) as Array):
		var d: Dictionary = d_v
		if int(d.get("x", -1)) == 54 and int(d.get("y", -1)) == 22 and str(d.get("interior", "")).is_empty() and bool(d.get("is_ordinary", false)):
			found_bike_door = true
			break
	if not found_bike_door:
		push_error("caricature_philadelphia_test: Fairmount boarded bike shop searchable door missing at (54, 22)")
		return false

	# Wissahickon lantern sign beside walkable footbridge next to solid Thomas Mill Covered Bridge
	var wh_comp: Dictionary = compiled_by_id.get("hood:philadelphia:wissahickon", {})
	var found_lantern := false
	for s_v in (wh_comp.get("signs", []) as Array):
		var s: Dictionary = s_v
		if int(s.get("x", -1)) == 71 and int(s.get("y", -1)) == 60 and str(s.get("text", "")).find("hooded lantern") != -1:
			found_lantern = true
			break
	if not found_lantern:
		push_error("caricature_philadelphia_test: Wissahickon lantern sign missing at (71, 60)")
		return false

	return true


func run_test() -> bool:
	Neighbourhoods.set_config_path_for_tests("")
	var areas: Array = Neighbourhoods.areas_of("city:philadelphia")
	if areas.size() != 20:
		push_error("caricature_philadelphia_test: expected 20 blocks for city:philadelphia (camp + 8 neighbourhoods + 11 legs), got %d" % areas.size())
		return false

	var routes: Array = Neighbourhoods.routes_of("city:philadelphia")
	if routes.size() != 10:
		push_error("caricature_philadelphia_test: expected 10 routes for city:philadelphia, got %d" % routes.size())
		return false

	var compiled_by_id: Dictionary = {}
	var measures_by_id: Dictionary = {}
	var me_area: Dictionary = {}
	var me_map: Dictionary = {}
	var all_ok := true
	for a_var in areas:
		var area: Dictionary = a_var
		var area_id := str(area.get("id", ""))
		var map_path := CaricatureMap.resolve_map_path(str(area.get("map", "")))
		if not FileAccess.file_exists(map_path):
			push_error("caricature_philadelphia_test: missing map file for %s at %s" % [area_id, map_path])
			return false

		var map_dict := CaricatureMap.load_map(map_path)
		if map_dict.is_empty():
			push_error("caricature_philadelphia_test: failed to parse map JSON for %s at %s" % [area_id, map_path])
			return false

		if area_id == "hood:philadelphia:market-east":
			me_area = area
			me_map = map_dict

		var compiled := CaricatureMap.compile(area, map_dict, MapConstants.MAP_SEED)
		if not bool(compiled.get("ok", false)) or not (compiled.get("errors", []) as Array).is_empty():
			push_error("caricature_philadelphia_test: %s compile failed: %s" % [area_id, str(compiled.get("errors", []))])
			return false

		var m := CaricatureCheck.measure(compiled, area)
		if not bool(m.get("ok", false)):
			push_error("caricature_philadelphia_test: %s failed playable-size checks (%s): %s" % [area_id, str(m.get("failed_rules", [])), str(m)])
			return false
		if int(m.get("art_pending", 0)) != 0:
			push_error("caricature_philadelphia_test: %s still has art_pending=%d (expected 0)" % [area_id, int(m.get("art_pending", 0))])
			return false

		compiled_by_id[area_id] = compiled
		measures_by_id[area_id] = m

		var akind := str(area.get("kind", ""))
		var is_camp_a := (akind == "camp" or area_id.begins_with("camp:"))
		var is_route_a := (akind == "route" or area_id.begins_with("route:"))
		if not is_route_a and not bool(compiled.get("has_town_rules", false)):
			push_error("caricature_philadelphia_test: %s is missing town rects" % area_id)
			return false
		if bool(compiled.get("has_town_rules", false)):
			var tc := CaricatureCheck.check_town(compiled, area)
			if not bool(tc.get("ok", false)):
				push_error("caricature_philadelphia_test: %s failed check_town (%s): %s" % [area_id, str(tc.get("failed_rules", [])), str(tc)])
				return false
		if not is_camp_a:
			var rgc := CaricatureCheck.check_route_ground(compiled, area)
			if not bool(rgc.get("ok", false)):
				push_error("caricature_philadelphia_test: %s failed check_route_ground (%s): %s" % [area_id, str(rgc.get("failed_rules", [])), str(rgc)])
				return false

		var cells := Neighbourhoods.block_cells(area)
		var sha1 := _hash_all_cells(compiled, area, cells)
		var compiled2 := CaricatureMap.compile(area, map_dict, MapConstants.MAP_SEED)
		var sha2 := _hash_all_cells(compiled2, area, cells)
		if sha1 != sha2:
			push_error("caricature_philadelphia_test: %s compilation is non-deterministic (%s vs %s)" % [area_id, sha1, sha2])
			return false

		if not PINNED_SHA256.has(area_id):
			push_error("caricature_philadelphia_test: PINNED_SHA256 missing key %s (computed %s)" % [area_id, sha1])
			all_ok = false
			continue

		var expected_sha := str(PINNED_SHA256[area_id])
		if sha1 != expected_sha:
			push_error("caricature_philadelphia_test: %s SHA-256 mismatch: got %s, expected %s" % [area_id, sha1, expected_sha])
			all_ok = false

	for r_var in routes:
		var r_dict: Dictionary = r_var
		var rid := str(r_dict.get("id", ""))
		var rc := CaricatureCheck.check_route(r_dict, compiled_by_id, measures_by_id)
		if not bool(rc.get("ok", false)):
			push_error("caricature_philadelphia_test: route %s failed checks (%s): %s" % [rid, str(rc.get("failed_rules", [])), str(rc)])
			return false

	var cc := CaricatureCheck.check_city("city:philadelphia", compiled_by_id)
	if not bool(cc.get("ok", false)):
		push_error("caricature_philadelphia_test: city:philadelphia failed C0/C1 checks (%s): %s" % [str(cc.get("failed_rules", [])), str(cc)])
		return false
	if int(cc.get("openings_aligned", 0)) != 21 or int(cc.get("openings_total", 0)) != 21 or int(cc.get("connected", 0)) != 8:
		push_error("caricature_philadelphia_test: unexpected city check counts: %s" % str(cc))
		return false

	# Decision 81 (F92): uniform tree kind per 4-connected clump & ~30% pine clumps across all 20 Philadelphia maps
	var total_tree_clumps := 0
	var pine_tree_clumps := 0
	for a_var in areas:
		var area_t: Dictionary = a_var
		var aid_t := str(area_t.get("id", ""))
		var comp_t: Dictionary = compiled_by_id[aid_t]
		var w_t: int = int(comp_t["w"])
		var h_t: int = int(comp_t["h"])
		var orig_t: Vector2i = comp_t["origin"]
		var rows_t: int = int(comp_t["rows"])
		var synth_cls := PackedByteArray()
		synth_cls.resize(w_t * h_t)
		synth_cls.fill(0)
		var synth_var := PackedByteArray()
		synth_var.resize(w_t * h_t)
		synth_var.fill(0)
		for cell_t in Neighbourhoods.block_cells(area_t):
			var cr_t := CaricatureMap.cell_result(comp_t, cell_t, area_t)
			var tb_t: PackedByteArray = cr_t["tiles"]
			var bx_t: int = (cell_t.x - orig_t.x) * 32
			var by_t: int = (orig_t.y + rows_t - 1 - cell_t.y) * 32
			for ly_t in range(32):
				for lx_t in range(32):
					var ti_t := (ly_t * 32 + lx_t) * 3
					var gi_t := (by_t + ly_t) * w_t + (bx_t + lx_t)
					synth_cls[gi_t] = tb_t[ti_t]
					synth_var[gi_t] = tb_t[ti_t + 1]
		var seen_t := PackedByteArray()
		seen_t.resize(w_t * h_t)
		seen_t.fill(0)
		for y_t in range(h_t):
			for x_t in range(w_t):
				var idx_t := y_t * w_t + x_t
				if synth_cls[idx_t] != TileSynth2.TILE_TREE:
					continue
				var v_t: int = synth_var[idx_t]
				if y_t + 1 < h_t and synth_cls[(y_t + 1) * w_t + x_t] == TileSynth2.TILE_TREE and synth_var[(y_t + 1) * w_t + x_t] != v_t:
					push_error("caricature_philadelphia_test: [F92] %s tree (%d,%d) differs from south tree" % [aid_t, x_t, y_t])
					return false
				if x_t + 1 < w_t and synth_cls[idx_t + 1] == TileSynth2.TILE_TREE and synth_var[idx_t + 1] != v_t:
					push_error("caricature_philadelphia_test: [F92] %s tree (%d,%d) differs from east tree" % [aid_t, x_t, y_t])
					return false
				if seen_t[idx_t] == 0:
					total_tree_clumps += 1
					if v_t == 1:
						pine_tree_clumps += 1
					var q_t: Array[int] = [idx_t]
					seen_t[idx_t] = 1
					var hq := 0
					while hq < q_t.size():
						var cur := q_t[hq]
						hq += 1
						var cx2 := cur % w_t
						var cy2 := int(cur / w_t)
						for nb_idx in [
							cur - 1 if cx2 > 0 else -1,
							cur + 1 if cx2 + 1 < w_t else -1,
							cur - w_t if cy2 > 0 else -1,
							cur + w_t if cy2 + 1 < h_t else -1,
						]:
							if nb_idx >= 0 and synth_cls[nb_idx] == TileSynth2.TILE_TREE and seen_t[nb_idx] == 0:
								seen_t[nb_idx] = 1
								q_t.append(nb_idx)
	var pine_share := float(pine_tree_clumps) / float(maxi(1, total_tree_clumps))
	print("[TREE CLUMPS PHL] total_clumps=%d pine_clumps=%d share=%.3f" % [total_tree_clumps, pine_tree_clumps, pine_share])
	if total_tree_clumps < 50 or pine_share < 0.20 or pine_share > 0.40:
		push_error("caricature_philadelphia_test: [F92] unexpected pine clump share %.3f (%d/%d)" % [pine_share, pine_tree_clumps, total_tree_clumps])
		return false

	if not _check_t6_falsifiers(me_area, me_map, compiled_by_id["hood:philadelphia:market-east"] as Dictionary):
		return false
	if not _check_dc_and_phl_survivors_from_files(compiled_by_id):
		return false
	if not _check_phl_house_and_landmark_contracts(compiled_by_id):
		return false

	return all_ok
