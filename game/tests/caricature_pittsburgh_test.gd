extends Node

# game/tests/caricature_pittsburgh_test.gd — Pittsburgh Caricature Maps, Houses & Routes Contract Test (Item 206 / M268)
# Contract: docs/implementation_plan_caricature_rollout.md §7.1.6; docs/agent_execution_guide.md §3.14; docs/content_pittsburgh_talk.md §3, §6.1, §6.2, §6.4

const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const CaricatureCheck := preload("res://world/caricature/caricature_check.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const MapConstants := preload("res://world/map_constants.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")

# Item 218b: 159 pit_duquesne_incline promoted to stamp; zero pending areas remain.
const EXPECTED_PENDING_AREAS: Dictionary = {}

# Populate from first Godot run after Item 204 stamps merge onto main.
const PINNED_SHA256: Dictionary = {
	"camp:pittsburgh": "f777848432278da12493ca4e52879f10beffcb8ba417096f4e3fb396dd86be2a",
	"hood:pittsburgh:the-point": "b672eeabfae12be41313619f6d1b006ed888f60dce61bf74848e91c01213fa05",
	"hood:pittsburgh:north-shore": "41eb1b78c559cd636368e73c23ede8b6253dd22a01b2dff8a51199d675b3b78a",
	"hood:pittsburgh:mount-washington": "144abca371fd650917490974ca1dc91c350edd418d226129cbc88424c3bea5d4",
	"hood:pittsburgh:strip-district": "c4c41adfbd5350785674922541804108e0901b2dd8e8d90bcf941064e4fbc096",
	"hood:pittsburgh:oakland": "1bd4c4efcdafb87afe3ddbcee0cb725459d6f55fcf642a79944aadcc265eda58",
	"hood:pittsburgh:schenley-park": "c00a4003db2c2642d3182fd855b693932d008fcb71b408a90dd6abd75fa71252",
	"hood:pittsburgh:carrie-furnace": "579082cbc6ccf1893662860612d32fdc8fa0dab7ba0b52da5109f69fe2e1d248",
	"hood:pittsburgh:south-side-flats": "daba14b68ca66c54f85c0e96f9540030621c64d98978543d920086a9c4020cce",
	"route:pittsburgh:fort-duquesne-bridge#1": "54a23534fde29b4084c117eabb55d431bfad03bc0f64ee67c79e92f7c9bd003b",
	"route:pittsburgh:fort-pitt-bridge#1": "15cd4b1adb6d39ee4effb4df25744e58d05f7c483b10da1b995f89e2e533f54d",
	"route:pittsburgh:penn-avenue#1": "cd474ca005ffc6c000f657ee4cb39e55e3ba398030d53cacd3f6e216919489f9",
	"route:pittsburgh:16th-street-bridge#1": "69b2b63e7a6989609bea5a88ea542a36d75f0ac7e3b897dad4ed08f1b56d05cf",
	"route:pittsburgh:bigelow-boulevard#1": "e474eca44fde72869a43cf1112bae01419014045177a5632d471887facd08ff8",
	"route:pittsburgh:forbes-avenue#1": "0416b97b1f4697fab832b733166e164352abb71fd06eba25d42e0ed011c3425d",
	"route:pittsburgh:birmingham-bridge#1": "1d5a63ae4b4c256f33c009fca78159c04938d9080e39acabe7f04b9192099856",
	"route:pittsburgh:carson-street#1": "852bfa11fdf77bb58ff637a088ecb571746d43e2cb8bafb96ac013cca0a95696",
	"route:pittsburgh:junction-hollow#1": "4792c5950cd88bff71f537bc526804cbf72b5bd88ba19174472e4794ee1a44c0",
	"route:pittsburgh:second-avenue#1": "7aff8281a1668e3cc269b493f1b84256032e9ad2cd17726fd15b7e855e75ec3a",
	"route:pittsburgh:second-avenue#2": "50940cf2ecb3386144bded04307434f5f692e99aa6f6f4c37c647352956820c1",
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
	for y in range(ry0, ry1):
		var rstr := str(rows_arr[y])
		for x in range(rx0 + 2, rx1 - 2):
			var ch := rstr[x]
			if (ch == "." or ch == "-" or ch == "#") and not used.has(Vector2i(x, y)):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _check_t6_falsifiers(sd_area: Dictionary, sd_map: Dictionary, sd_comp: Dictionary, oak_area: Dictionary, oak_map: Dictionary, oak_comp: Dictionary) -> bool:
	var town_rects: Array = sd_map.get("town", [])
	if town_rects.is_empty():
		push_error("caricature_pittsburgh_test: strip-district missing town rects for falsifiers")
		return false
	var spot := Vector2i(-1, -1)
	for rect_v in town_rects:
		spot = _find_open_town_floor(sd_comp, sd_map, rect_v as Array)
		if spot.x >= 0:
			break
	if spot.x < 0:
		push_error("caricature_pittsburgh_test: could not locate open town tile in strip-district for falsifiers")
		return false

	# Decision 140: strip-district has survivors=6 (4 outdoor + 2 house) and T6 passes.
	var tc_sd := CaricatureCheck.check_town(sd_comp, sd_area)
	if not bool(tc_sd.get("ok", false)) or int(tc_sd.get("survivors", -1)) != 6:
		push_error("caricature_pittsburgh_test: [Decision 140] expected strip-district ok=true and survivors=6, got ok=%s survivors=%d failed=%s" % [
			str(tc_sd.get("ok")), int(tc_sd.get("survivors", -1)), str(tc_sd.get("failed_rules", []))
		])
		return false

	# Adding a 7th outdoor person must fail T6 (strict MAX_SURVIVORS_HOOD == 6 cap).
	var over_surv: Dictionary = sd_map.duplicate(true)
	var ppl_arr: Array = over_surv.get("people", [])
	ppl_arr.append({
		"id": "pit_test_extra_survivor",
		"name": "Test Visitor",
		"at": [spot.x, spot.y],
		"facing": "S",
		"sprite": "town_man",
		"role": "talk",
		"lines": ["Synthetic cap check line."],
	})
	over_surv["people"] = ppl_arr
	var comp_s := CaricatureMap.compile(sd_area, over_surv, MapConstants.MAP_SEED)
	if not bool(comp_s.get("ok", false)):
		push_error("caricature_pittsburgh_test: [7th survivor falsifier] compile failed: %s" % str(comp_s.get("errors", [])))
		return false
	var tc_s := CaricatureCheck.check_town(comp_s, sd_area)
	if int(tc_s.get("survivors", 0)) != 7:
		push_error("caricature_pittsburgh_test: [7th survivor falsifier] expected survivors=7, got %d" % int(tc_s.get("survivors", 0)))
		return false
	var failed_s: Array = tc_s.get("failed_rules", [])
	if bool(tc_s.get("ok", true)) or not failed_s.has("T6"):
		push_error("caricature_pittsburgh_test: [7th survivor falsifier] survivors=7 must fail T6, got ok=%s failed=%s" % [str(tc_s.get("ok")), str(failed_s)])
		return false

	# Adding a 10th visible item in strip-district's town core (9 -> 10) must fail T6.
	var over_item: Dictionary = sd_map.duplicate(true)
	var rows_copy: Array = over_item.get("rows", [])
	var row_str := str(rows_copy[spot.y])
	rows_copy[spot.y] = row_str.substr(0, spot.x) + "!" + row_str.substr(spot.x + 1)
	over_item["rows"] = rows_copy
	var comp_i := CaricatureMap.compile(sd_area, over_item, MapConstants.MAP_SEED)
	if not bool(comp_i.get("ok", false)):
		push_error("caricature_pittsburgh_test: [10th item falsifier] compile failed: %s" % str(comp_i.get("errors", [])))
		return false
	var tc_i := CaricatureCheck.check_town(comp_i, sd_area)
	if int(tc_i.get("town_items", 0)) != 10:
		push_error("caricature_pittsburgh_test: [10th item falsifier] expected town_items=10, got %d" % int(tc_i.get("town_items", 0)))
		return false
	var failed_i: Array = tc_i.get("failed_rules", [])
	if bool(tc_i.get("ok", true)) or not failed_i.has("T6"):
		push_error("caricature_pittsburgh_test: [10th item falsifier] 10th town item must fail T6, got ok=%s failed=%s" % [str(tc_i.get("ok")), str(failed_i)])
		return false

	# F183 regression + falsifier: promoted 16x8 pit_carnegie_museum passes T6, and a 16x8 pending object passes T6 only when present in area["landmarks"]
	var tc_oak := CaricatureCheck.check_town(oak_comp, oak_area)
	if not bool(tc_oak.get("ok", false)) or int(tc_oak.get("oversized_buildings", -1)) != 0:
		push_error("caricature_pittsburgh_test: [F183 regression] Oakland 16x8 landmark failed check_town: %s" % str(tc_oak))
		return false
	var synth_pend_id := "pit_synthetic_oversized_hall"
	var oak_pend_map: Dictionary = oak_map.duplicate(true)
	var pend_objs: Array = []
	for ov in (oak_pend_map.get("objects", []) as Array):
		var od: Dictionary = (ov as Dictionary).duplicate(true)
		if str(od.get("stamp", "")) == "pit_carnegie_museum":
			od.erase("stamp")
			od["pending"] = synth_pend_id
			od["size"] = [16, 8]
			od["door_col"] = 8
		pend_objs.append(od)
	oak_pend_map["objects"] = pend_objs
	var oak_reg_area: Dictionary = oak_area.duplicate(true)
	var reg_lms: Array = []
	var oak_bad_area: Dictionary = oak_area.duplicate(true)
	var filtered_lms: Array = []
	for lm_v in (oak_area.get("landmarks", []) as Array):
		if lm_v is Dictionary and str((lm_v as Dictionary).get("stamp", "")) == "pit_carnegie_museum":
			var rl: Dictionary = (lm_v as Dictionary).duplicate(true)
			rl["stamp"] = synth_pend_id
			reg_lms.append(rl)
		else:
			reg_lms.append(lm_v)
			filtered_lms.append(lm_v)
	oak_reg_area["landmarks"] = reg_lms
	oak_bad_area["landmarks"] = filtered_lms
	var comp_oak_pend := CaricatureMap.compile(oak_reg_area, oak_pend_map, MapConstants.MAP_SEED)
	if not bool(comp_oak_pend.get("ok", false)):
		push_error("caricature_pittsburgh_test: [F183 regression] pending oak compile failed: %s" % str(comp_oak_pend.get("errors", [])))
		return false
	var tc_oak_pend := CaricatureCheck.check_town(comp_oak_pend, oak_reg_area)
	if not bool(tc_oak_pend.get("ok", false)) or int(tc_oak_pend.get("oversized_buildings", -1)) != 0:
		push_error("caricature_pittsburgh_test: [F183 regression] pending 16x8 registered in landmarks failed check_town: %s" % str(tc_oak_pend))
		return false
	var comp_oak_bad := CaricatureMap.compile(oak_bad_area, oak_pend_map, MapConstants.MAP_SEED)
	if not bool(comp_oak_bad.get("ok", false)):
		push_error("caricature_pittsburgh_test: [F183 falsifier] compile failed: %s" % str(comp_oak_bad.get("errors", [])))
		return false
	var tc_oak_bad := CaricatureCheck.check_town(comp_oak_bad, oak_bad_area)
	var failed_oak_bad: Array = tc_oak_bad.get("failed_rules", [])
	if bool(tc_oak_bad.get("ok", true)) or int(tc_oak_bad.get("oversized_buildings", 0)) < 1 or not failed_oak_bad.has("T6"):
		push_error("caricature_pittsburgh_test: [F183 falsifier] unregistered pending 16x8 must fail T6 oversized_buildings, got %s" % str(tc_oak_bad))
		return false

	return true


func _check_pit_survivors_and_houses_from_files(pit_compiled_by_id: Dictionary) -> bool:
	var checked_hoods := 0
	var house_files_checked: Dictionary = {}
	for a_v in Neighbourhoods.areas_of("city:pittsburgh"):
		var area: Dictionary = a_v
		var aid := str(area.get("id", ""))
		var akind := str(area.get("kind", ""))
		var map_path := CaricatureMap.resolve_map_path(str(area.get("map", "")))
		var map_dict := CaricatureMap.load_map(map_path)
		if map_dict.is_empty():
			push_error("caricature_pittsburgh_test: missing map for %s" % aid)
			return false

		# Item 195 / Decision 144: zero hidden_item note fields across all 20 maps
		for hv in (map_dict.get("hidden_items", []) as Array):
			if hv is Dictionary and (hv as Dictionary).has("note"):
				push_error("caricature_pittsburgh_test: [Decision 144] forbidden note field on hidden item in %s" % aid)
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
				house_files_checked[ipath] = true
				var idoc := InteriorMap.load_json(ipath)
				var ic := InteriorCheck.compile_and_check(idoc)
				if not bool(ic.get("ok", false)):
					push_error("caricature_pittsburgh_test: house %s failed InteriorCheck: %s" % [ipath, str(ic)])
					return false
				for flv in (idoc.get("floors", []) as Array):
					if flv is Dictionary:
						house_npc_count += ((flv as Dictionary).get("npcs", []) as Array).size()

		if akind == "neighbourhood" or aid.begins_with("hood:"):
			checked_hoods += 1
			var expected_survivors := outdoor_count + house_npc_count
			if expected_survivors != 6:
				push_error("caricature_pittsburgh_test: %s expected survivors=6 (outdoor=%d + house=%d)" % [
					aid, outdoor_count, house_npc_count
				])
				return false
			var comp: Dictionary = pit_compiled_by_id[aid]
			var tc := CaricatureCheck.check_town(comp, area)
			if not bool(tc.get("ok", false)) or int(tc.get("survivors", -1)) != expected_survivors:
				push_error("caricature_pittsburgh_test: %s check_town ok=%s survivors=%d != expected=%d (failed=%s)" % [
					aid, str(tc.get("ok")), int(tc.get("survivors", -1)), expected_survivors, str(tc.get("failed_rules", []))
				])
				return false

	if checked_hoods != 8:
		push_error("caricature_pittsburgh_test: expected 8 Pittsburgh neighbourhoods, checked %d" % checked_hoods)
		return false
	if house_files_checked.size() != 85:
		push_error("caricature_pittsburgh_test: expected 85 Pittsburgh house interiors reachable from doors, got %d" % house_files_checked.size())
		return false
	return true


func _check_pit_house_and_landmark_contracts(compiled_by_id: Dictionary) -> bool:
	# City is ready=true from Item 208 onward
	if not Neighbourhoods.is_ready("city:pittsburgh"):
		push_error("caricature_pittsburgh_test: city:pittsburgh must be ready=true from Item 208 onward")
		return false

	# Dr. Abernathy camp_bed & Ferdinand field_kit_lines/tool_line
	var inf_doc := InteriorMap.load_json("res://data/interiors/pittsburgh/houses/camp-infirmary.json")
	var found_bed := false
	for fl_v in (inf_doc.get("floors", []) as Array):
		for npc_v in ((fl_v as Dictionary).get("npcs", []) as Array):
			var npc: Dictionary = npc_v
			if str(npc.get("id", "")) == "pit_camp_doctor" and bool(npc.get("camp_bed", false)):
				found_bed = true
	if not found_bed:
		push_error("caricature_pittsburgh_test: pit_camp_doctor missing camp_bed=true in camp-infirmary.json")
		return false

	var ws_doc := InteriorMap.load_json("res://data/interiors/pittsburgh/houses/camp-foundry-workshop.json")
	var found_kit := false
	for fl_v in (ws_doc.get("floors", []) as Array):
		for npc_v in ((fl_v as Dictionary).get("npcs", []) as Array):
			var npc: Dictionary = npc_v
			if str(npc.get("id", "")) == "pit_camp_machinist":
				var fkl: Array = npc.get("field_kit_lines", [])
				var tl := str(npc.get("tool_line", ""))
				if fkl.size() == 3 and not tl.is_empty():
					found_kit = true
	if not found_kit:
		push_error("caricature_pittsburgh_test: pit_camp_machinist missing field_kit_lines(3) or tool_line in camp-foundry-workshop.json")
		return false

	# Strip District sd-rowhouse-flat.json houses Kazimierz (pit_sd_bogdan_son) for Rowhouse Letters
	var kaz_doc := InteriorMap.load_json("res://data/interiors/pittsburgh/houses/sd-rowhouse-flat.json")
	var found_kaz := false
	for fl_v in (kaz_doc.get("floors", []) as Array):
		for npc_v in ((fl_v as Dictionary).get("npcs", []) as Array):
			if str((npc_v as Dictionary).get("id", "")) == "pit_sd_bogdan_son":
				found_kaz = true
	if not found_kaz:
		push_error("caricature_pittsburgh_test: pit_sd_bogdan_son missing in sd-rowhouse-flat.json")
		return false

	# Strip District boarded bike shop searchable doorway (92, 105) with no interior
	var sd_comp: Dictionary = compiled_by_id.get("hood:pittsburgh:strip-district", {})
	var found_bike_door := false
	for d_v in (sd_comp.get("doors", []) as Array):
		var d: Dictionary = d_v
		if int(d.get("x", -1)) == 92 and int(d.get("y", -1)) == 105 and str(d.get("interior", "")).is_empty() and bool(d.get("is_ordinary", false)):
			found_bike_door = true
			break
	if not found_bike_door:
		push_error("caricature_pittsburgh_test: Strip District boarded bike shop searchable door missing at (92, 105)")
		return false

	# North Shore 6 riverfront bridge plate quest signs west to east
	var ns_comp: Dictionary = compiled_by_id.get("hood:pittsburgh:north-shore", {})
	var plate_specs := [
		[45, 95, "Fort Duquesne Bridge."],
		[56, 91, "Roberto Clemente Bridge."],
		[66, 90, "Andy Warhol Bridge."],
		[76, 93, "Rachel Carson Bridge."],
		[86, 93, "Fort Wayne Railroad Bridge."],
		[97, 93, "16th Street Bridge."],
	]
	for spec_v in plate_specs:
		var spec: Array = spec_v
		var found_p := false
		for s_v in (ns_comp.get("signs", []) as Array):
			var s: Dictionary = s_v
			if int(s.get("x", -1)) == int(spec[0]) and int(s.get("y", -1)) == int(spec[1]) and str(s.get("text", "")).begins_with(str(spec[2])):
				found_p = true
				break
		if not found_p:
			push_error("caricature_pittsburgh_test: North Shore bridge plate sign missing at (%d, %d) for %s" % [int(spec[0]), int(spec[1]), str(spec[2])])
			return false

	# Schenley Park 2 Phipps conservatory stove quest signs
	var sp_comp: Dictionary = compiled_by_id.get("hood:pittsburgh:schenley-park", {})
	var stove_specs := [
		[58, 34, "The conservatory's east stove."],
		[42, 37, "The conservatory's west stove."],
	]
	for st_v in stove_specs:
		var st: Array = st_v
		var found_st := false
		for s_v in (sp_comp.get("signs", []) as Array):
			var s: Dictionary = s_v
			if int(s.get("x", -1)) == int(st[0]) and int(s.get("y", -1)) == int(st[1]) and str(s.get("text", "")).begins_with(str(st[2])):
				found_st = true
				break
		if not found_st:
			push_error("caricature_pittsburgh_test: Schenley Park stove sign missing at (%d, %d) for %s" % [int(st[0]), int(st[1]), str(st[2])])
			return false

	return true


## Decision 175: a city is paved, so its ordinary buildings need the paving behind the see-through edge of their pictures. A cell with such a building
## carries its own ground; and the larger blocks' pictures (215-225) fill exactly the tiles the table gives them.
func _check_buildings_on_paving(compiled: Dictionary, area: Dictionary) -> bool:
	for sid in range(215, 226):
		var def: Dictionary = TileSynth2.STAMP_TABLE.get(sid, {})
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/original/" + str(def.get("path", ""))))
		if img == null or img.get_size() != Vector2i(int(def["w"]), int(def["h"])) * 16:
			push_error("caricature_pittsburgh_test: stamp %d's picture doesn't fill its %s x %s tiles" % [sid, str(def.get("w")), str(def.get("h"))])
			return false
	var paved := 0
	for cell in Neighbourhoods.block_cells(area):
		var res := CaricatureMap.cell_result(compiled, cell, area)
		var tiles: PackedByteArray = res["tiles"]
		var under: PackedByteArray = res.get("under_tiles", PackedByteArray())
		var houses := false
		for i in range(0, tiles.size(), 3):
			houses = houses or (tiles[i] == TileSynth2.TILE_STAMP and str(TileSynth2.get_stamp_def(tiles[i + 1]).get("kind", "")) in ["house", "block"])
		if houses and under.size() == tiles.size():
			for i in range(0, tiles.size(), 3):
				paved += int(tiles[i] == TileSynth2.TILE_STAMP and under[i] in [TileSynth2.TILE_PLAZA, TileSynth2.TILE_ROAD, TileSynth2.TILE_PATH])
	if paved < 1000:
		push_error("caricature_pittsburgh_test: only %d building tiles downtown know the paving they stand on" % paved)
		return false
	return true


func run_test() -> bool:
	Neighbourhoods.set_config_path_for_tests("")
	var areas: Array = Neighbourhoods.areas_of("city:pittsburgh")
	if areas.size() != 20:
		push_error("caricature_pittsburgh_test: expected 20 blocks for city:pittsburgh (camp + 8 neighbourhoods + 11 legs), got %d" % areas.size())
		return false

	var routes: Array = Neighbourhoods.routes_of("city:pittsburgh")
	if routes.size() != 10:
		push_error("caricature_pittsburgh_test: expected 10 routes for city:pittsburgh, got %d" % routes.size())
		return false

	var compiled_by_id: Dictionary = {}
	var measures_by_id: Dictionary = {}
	var sd_area: Dictionary = {}
	var sd_map: Dictionary = {}
	var oak_area: Dictionary = {}
	var oak_map: Dictionary = {}
	var all_ok := true
	for a_var in areas:
		var area: Dictionary = a_var
		var area_id := str(area.get("id", ""))
		var map_path := CaricatureMap.resolve_map_path(str(area.get("map", "")))
		if not FileAccess.file_exists(map_path):
			push_error("caricature_pittsburgh_test: missing map file for %s at %s" % [area_id, map_path])
			return false

		var map_dict := CaricatureMap.load_map(map_path)
		if map_dict.is_empty():
			push_error("caricature_pittsburgh_test: failed to parse map JSON for %s at %s" % [area_id, map_path])
			return false

		if area_id == "hood:pittsburgh:strip-district":
			sd_area = area
			sd_map = map_dict
		elif area_id == "hood:pittsburgh:oakland":
			oak_area = area
			oak_map = map_dict

		var compiled := CaricatureMap.compile(area, map_dict, MapConstants.MAP_SEED)
		if not bool(compiled.get("ok", false)) or not (compiled.get("errors", []) as Array).is_empty():
			push_error("caricature_pittsburgh_test: %s compile failed: %s" % [area_id, str(compiled.get("errors", []))])
			return false

		var m := CaricatureCheck.measure(compiled, area)
		if not bool(m.get("ok", false)):
			push_error("caricature_pittsburgh_test: %s failed playable-size checks (%s): %s" % [area_id, str(m.get("failed_rules", [])), str(m)])
			return false
		var expected_pending := int(EXPECTED_PENDING_AREAS.get(area_id, 0))
		if int(m.get("art_pending", 0)) != expected_pending:
			push_error("caricature_pittsburgh_test: %s has art_pending=%d (expected %d)" % [area_id, int(m.get("art_pending", 0)), expected_pending])
			return false

		compiled_by_id[area_id] = compiled
		measures_by_id[area_id] = m

		var akind := str(area.get("kind", ""))
		var is_camp_a := (akind == "camp" or area_id.begins_with("camp:"))
		var is_route_a := (akind == "route" or area_id.begins_with("route:"))
		if not is_route_a and not bool(compiled.get("has_town_rules", false)):
			push_error("caricature_pittsburgh_test: %s is missing town rects" % area_id)
			return false
		if bool(compiled.get("has_town_rules", false)):
			var tc := CaricatureCheck.check_town(compiled, area)
			if not bool(tc.get("ok", false)):
				push_error("caricature_pittsburgh_test: %s failed check_town (%s): %s" % [area_id, str(tc.get("failed_rules", [])), str(tc)])
				return false
		if not is_camp_a:
			var rgc := CaricatureCheck.check_route_ground(compiled, area)
			if not bool(rgc.get("ok", false)):
				push_error("caricature_pittsburgh_test: %s failed check_route_ground (%s): %s" % [area_id, str(rgc.get("failed_rules", [])), str(rgc)])
				return false

		var cells := Neighbourhoods.block_cells(area)
		var sha1 := _hash_all_cells(compiled, area, cells)
		var compiled2 := CaricatureMap.compile(area, map_dict, MapConstants.MAP_SEED)
		var sha2 := _hash_all_cells(compiled2, area, cells)
		if sha1 != sha2:
			push_error("caricature_pittsburgh_test: %s compilation is non-deterministic (%s vs %s)" % [area_id, sha1, sha2])
			return false

		var expected_sha := str(PINNED_SHA256.get(area_id, ""))
		if expected_sha.is_empty():
			push_error("caricature_pittsburgh_test: PINNED_SHA256[%s] not yet pinned (computed %s)" % [area_id, sha1])
			all_ok = false
		elif sha1 != expected_sha:
			push_error("caricature_pittsburgh_test: %s SHA-256 mismatch: got %s, expected %s" % [area_id, sha1, expected_sha])
			all_ok = false

	for r_var in routes:
		var r_dict: Dictionary = r_var
		var rid := str(r_dict.get("id", ""))
		var rc := CaricatureCheck.check_route(r_dict, compiled_by_id, measures_by_id)
		if not bool(rc.get("ok", false)):
			push_error("caricature_pittsburgh_test: route %s failed checks (%s): %s" % [rid, str(rc.get("failed_rules", [])), str(rc)])
			return false

	for a_var in areas:
		if str((a_var as Dictionary).get("id", "")) == "hood:pittsburgh:the-point" and not _check_buildings_on_paving(compiled_by_id["hood:pittsburgh:the-point"], a_var):
			return false

	var cc := CaricatureCheck.check_city("city:pittsburgh", compiled_by_id)
	if not bool(cc.get("ok", false)):
		push_error("caricature_pittsburgh_test: city:pittsburgh failed C0/C1 checks (%s): %s" % [str(cc.get("failed_rules", [])), str(cc)])
		return false
	if int(cc.get("openings_aligned", 0)) != 21 or int(cc.get("openings_total", 0)) != 21 or int(cc.get("connected", 0)) != 8:
		push_error("caricature_pittsburgh_test: unexpected city check counts: %s" % str(cc))
		return false

	# Decision 81 (F92): uniform tree kind per 4-connected clump & ~30% pine clumps across all 20 Pittsburgh maps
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
					push_error("caricature_pittsburgh_test: [F92] %s tree (%d,%d) differs from south tree" % [aid_t, x_t, y_t])
					return false
				if x_t + 1 < w_t and synth_cls[idx_t + 1] == TileSynth2.TILE_TREE and synth_var[idx_t + 1] != v_t:
					push_error("caricature_pittsburgh_test: [F92] %s tree (%d,%d) differs from east tree" % [aid_t, x_t, y_t])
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
	print("[TREE CLUMPS PIT] total_clumps=%d pine_clumps=%d share=%.3f" % [total_tree_clumps, pine_tree_clumps, pine_share])
	if total_tree_clumps < 50 or pine_share < 0.20 or pine_share > 0.40:
		push_error("caricature_pittsburgh_test: [F92] unexpected pine clump share %.3f (%d/%d)" % [pine_share, pine_tree_clumps, total_tree_clumps])
		return false

	if not _check_t6_falsifiers(sd_area, sd_map, compiled_by_id["hood:pittsburgh:strip-district"] as Dictionary, oak_area, oak_map, compiled_by_id["hood:pittsburgh:oakland"] as Dictionary):
		return false
	if not _check_pit_survivors_and_houses_from_files(compiled_by_id):
		return false
	if not _check_pit_house_and_landmark_contracts(compiled_by_id):
		return false

	return all_ok
