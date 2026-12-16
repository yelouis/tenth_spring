extends Node

## game/tests/hidden_find_test.gd — Item 195 / M258 / Decision 144 Hidden Find Tests
## Contract: docs/design_resources_and_base.md line 63; docs/agent_execution_guide.md §3.4

const MapViewScene := preload("res://world/map_view.tscn")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const MapConstants := preload("res://world/map_constants.gd")
const TextTokens := preload("res://ui/text_tokens.gd")
const AssetDB := preload("res://rom/asset_db.gd")

const CARICATURE_ROOT := "res://data/caricature"
const TEST_ROOT := "user://test/hidden_find_test"
const TEST_DB_PATH := "user://test/hidden_find_test/test.db"
const TEST_TMP_PATH := "user://test/hidden_find_test/test.db.tmp"
const TEST_NH_PATH := "user://test/hidden_find_test/neighbourhoods.json"
const TEST_MAP_PATH := "user://test/hidden_find_test/camp.json"

func _collect_json_files(dir_path: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var nm := da.get_next()
	while nm != "":
		if nm != "." and nm != "..":
			var sub := dir_path.path_join(nm)
			if da.current_is_dir():
				_collect_json_files(sub, out)
			elif nm.ends_with(".json"):
				out.append(sub)
		nm = da.get_next()
	da.list_dir_end()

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

func _cleanup(mv: Node = null) -> void:
	Neighbourhoods.set_config_path_for_tests("")
	if mv != null and is_instance_valid(mv):
		if mv.get_parent() != null:
			mv.get_parent().remove_child(mv)
		mv.free()
	DB.close()
	_rm_tree(TEST_ROOT)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _fail(errs: Array[String]) -> bool:
	for e in errs:
		push_error("FAIL hidden_find_test: %s" % e)
	return false

func run_test() -> bool:
	var errs: Array[String] = []
	Neighbourhoods.set_config_path_for_tests("")

	# (a, falsifying) Every JSON map under res://data/caricature/ has 0 hidden items carrying "note"
	var map_files: Array[String] = []
	_collect_json_files(CARICATURE_ROOT, map_files)
	map_files.sort()
	if map_files.size() < 41:
		errs.append("(a) expected >= 41 map JSON files under %s, found %d" % [CARICATURE_ROOT, map_files.size()])
	var note_count := 0
	var first_note_file := ""
	for mp in map_files:
		var md := CaricatureMap.load_map(mp)
		if md.is_empty():
			errs.append("(a) failed to load caricature map %s" % mp)
			continue
		var hi_v: Variant = md.get("hidden_items", [])
		if not (hi_v is Array):
			errs.append("(a) non-array hidden_items in %s" % mp)
			continue
		for hi in (hi_v as Array):
			if hi is Dictionary and (hi as Dictionary).has("note"):
				note_count += 1
				if first_note_file.is_empty():
					first_note_file = mp
	if note_count > 0:
		errs.append("(a) found %d hidden_items with 'note' key (first in %s)" % [note_count, first_note_file])

	# (b) Compiling a scratch map dict whose hidden_items carry "note" drops "note" from compiled output
	var camp_area := Neighbourhoods.area("camp:washington-dc")
	var camp_map := CaricatureMap.load_map(CaricatureMap.resolve_map_path(str(camp_area.get("map", ""))))
	var scratch_map := camp_map.duplicate(true)
	var scratch_hi: Array = scratch_map.get("hidden_items", [])
	if camp_area.is_empty() or scratch_map.is_empty() or scratch_hi.is_empty():
		errs.append("(b) could not load camp:washington-dc fixture map")
	else:
		var target_injected := false
		for i in range(scratch_hi.size()):
			if scratch_hi[i] is Dictionary:
				var d: Dictionary = scratch_hi[i]
				d["note"] = "R2 scratch note"
				var at_v: Variant = d.get("at", [])
				if at_v is Array and (at_v as Array).size() == 2 and int(at_v[0]) == 53 and int(at_v[1]) == 16:
					target_injected = true
		if not target_injected:
			errs.append("(b) expected hidden item at [53, 16] in camp map")
		var compiled := CaricatureMap.compile(camp_area, scratch_map, MapConstants.MAP_SEED)
		if not bool(compiled.get("ok", false)):
			errs.append("(b) compile failed: %s" % str(compiled.get("errors", [])))
		else:
			var out_hi: Array = compiled.get("hidden_items", [])
			if out_hi.is_empty():
				errs.append("(b) compiled hidden_items empty")
			for oh in out_hi:
				if oh is Dictionary and (oh as Dictionary).has("note"):
					errs.append("(b) compiled hidden_items entry still carries 'note'")
					break

	# (c) In an isolated test save, picking up a hidden item from a scratch map holding "note"
	# still shows only "Found a hidden %s!" with nothing after it.
	var mv: Node = null
	var abs_root := ProjectSettings.globalize_path(TEST_ROOT)
	_rm_tree(TEST_ROOT)
	DirAccess.make_dir_recursive_absolute(abs_root)
	var nh_txt := FileAccess.get_file_as_string("res://config/neighbourhoods.json")
	var nh_parsed: Variant = JSON.parse_string(nh_txt)
	if not (nh_parsed is Dictionary):
		errs.append("(c) failed to parse res://config/neighbourhoods.json")
	else:
		var nh_dict: Dictionary = nh_parsed
		var cities: Array = nh_dict.get("cities", [])
		var updated_dc := false
		for c_v in cities:
			if c_v is Dictionary and str((c_v as Dictionary).get("place_id", "")) == "city:washington-dc":
				var dc_camp: Dictionary = (c_v as Dictionary).get("camp", {})
				dc_camp["map"] = TEST_MAP_PATH
				updated_dc = true
				break
		if not updated_dc:
			errs.append("(c) could not locate city:washington-dc in neighbourhoods.json")
		else:
			var mf := FileAccess.open(TEST_MAP_PATH, FileAccess.WRITE)
			var nf := FileAccess.open(TEST_NH_PATH, FileAccess.WRITE)
			if mf == null or nf == null:
				if mf != null:
					mf.close()
				if nf != null:
					nf.close()
				errs.append("(c) failed to write scratch map/roster under %s" % TEST_ROOT)
			else:
				mf.store_string(JSON.stringify(scratch_map, "  "))
				mf.close()
				nf.store_string(JSON.stringify(nh_dict, "  "))
				nf.close()
				Neighbourhoods.set_config_path_for_tests(TEST_NH_PATH)
				DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
				if not DB.assert_test_safe():
					errs.append("(c) DB.assert_test_safe failed")
				else:
					DB.init_db()
					NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")
					mv = MapViewScene.instantiate()
					mv.set_force_no_rom(true)
					add_child(mv)
					if not mv.load_place("city:washington-dc", true):
						errs.append("(c) MapView.load_place failed on scratch camp map")
					else:
						mv.place_player_in_area("camp:washington-dc", Vector2i(53, 16), "N")
						if not mv.trigger_interact_for_walker():
							errs.append("(c) trigger_interact_for_walker returned false at scratch camp [53, 16]")
						else:
							var dlg: Control = mv.get_dialogue_box()
							var exp_item := TextTokens.resolve("{item:26}", AssetDB.DEFAULT_CACHE_DIR)
							var exp_msg := "Found a hidden %s!" % exp_item
							var got_msg := str(dlg.call("current_text")) if dlg != null else "<null>"
							if got_msg != exp_msg:
								errs.append("(c) dialogue mismatch: got '%s', expected '%s'" % [got_msg, exp_msg])

	_cleanup(mv)
	if not errs.is_empty():
		return _fail(errs)
	print("hidden_find_test: verified 0 notes across %d maps, compiler drops note, runtime shows exact 'Found a hidden <item>!'." % map_files.size())
	return true
