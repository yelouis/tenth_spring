extends Node

## game/tests/item_descriptions_test.gd — Item 197 (M260, Decision 144) Item Descriptions Tests
## Contract: docs/design_resources_and_base.md §2 ("Descriptions"); docs/agent_execution_guide.md §3.6

const AssetDBRef := preload("res://rom/asset_db.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")

const BAG_SCRIPT_PATH := "res://ui/field_bag_screen.gd"
const TEST_ROOT := "user://test/item_descriptions_test"
const TEST_DB_PATH := "user://test/item_descriptions_test/test.db"
const TEST_TMP_PATH := "user://test/item_descriptions_test/test.db.tmp"


func _write_text_file(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _cleanup(bs: Node = null) -> void:
	if bs != null and is_instance_valid(bs):
		if bs.get_parent() != null:
			bs.get_parent().remove_child(bs)
		bs.free()
	DB.close()
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
	AssetDBRef.clear_memory_cache()


func _find_desc(bs: Control, pocket_idx: int, item_id: int) -> String:
	for rv in (bs.call("get_pocket_rows", pocket_idx) as Array):
		if rv is Dictionary and int((rv as Dictionary).get("item_id", 0)) == item_id:
			return str((rv as Dictionary).get("desc", ""))
	return "<MISSING_ROW_%d>" % item_id


func run_test() -> bool:
	_cleanup()
	var root_abs := ProjectSettings.globalize_path(TEST_ROOT)
	var csv_dir := root_abs.path_join("csv")
	var staged_res := TEST_ROOT + "/staged"
	var staged_abs := ProjectSettings.globalize_path(staged_res)
	var missing_res := TEST_ROOT + "/missing_item_text"
	var missing_abs := ProjectSettings.globalize_path(missing_res)
	DirAccess.make_dir_recursive_absolute(csv_dir)

	var shy := String.chr(0x00AD)
	_write_text_file(csv_dir.path_join("types.csv"), "id,identifier\n1,normal\n")
	_write_text_file(csv_dir.path_join("pokemon_moves.csv"), "pokemon_id,version_group_id,move_id,pokemon_move_method_id,level,order\n")
	_write_text_file(csv_dir.path_join("moves.csv"),
		"id,identifier,generation_id,type_id,power,pp,accuracy,priority,target_id,damage_class_id,effect_id,effect_chance\n"
		+ "33,mv33,1,1,40,35,100,0,10,2,1,\n"
	)
	_write_text_file(csv_dir.path_join("move_names.csv"), "move_id,local_language_id,name\n33,9,SynthMove33\n")
	_write_text_file(csv_dir.path_join("machines.csv"), "machine_number,version_group_id,item_id,move_id\n1,20,305,33\n")
	_write_text_file(csv_dir.path_join("item_categories.csv"),
		"id,pocket_id,identifier\n"
		+ "1,7,stat-boosts\n"
		+ "3,5,medicine\n"
		+ "9,1,collectibles\n"
		+ "11,1,spelunking\n"
		+ "19,1,type-enhancement\n"
		+ "21,8,gameplay\n"
		+ "26,2,vitamins\n"
		+ "27,2,healing\n"
		+ "28,2,pp-recovery\n"
		+ "29,2,revival\n"
		+ "33,3,special-balls\n"
		+ "34,3,standard-balls\n"
		+ "37,4,all-machines\n"
	)
	_write_text_file(csv_dir.path_join("items.csv"),
		"id,identifier,category_id,cost,fling_power\n"
		+ "4,it4,34,200,\n"
		+ "6,it6,33,1000,\n"
		+ "7,it7,33,1000,\n"
		+ "13,it13,33,1000,\n"
		+ "17,it17,27,200,\n"
		+ "24,it24,27,2500,\n"
		+ "26,it26,27,700,\n"
		+ "28,it28,29,2000,\n"
		+ "30,it30,27,200,\n"
		+ "38,it38,28,1200,\n"
		+ "45,it45,26,10000,\n"
		+ "57,it57,1,1000,\n"
		+ "78,it78,11,1000,\n"
		+ "79,it79,11,400,\n"
		+ "126,it126,3,20,\n"
		+ "134,it134,3,20,\n"
		+ "219,it219,19,3000,\n"
		+ "305,it305,37,3000,\n"
		+ "427,it427,21,0,\n"
		+ "4000,it4000,9,500,\n"
	)
	_write_text_file(csv_dir.path_join("item_names.csv"),
		"item_id,local_language_id,name\n"
		+ "4,9,Item4\n6,9,Item6\n7,9,Item7\n13,9,Item13\n17,9,Item17\n"
		+ "24,9,Item24\n26,9,Item26\n28,9,Item28\n30,9,Item30\n38,9,Item38\n"
		+ "45,9,Item45\n57,9,Item57\n78,9,Item78\n79,9,Item79\n126,9,Item126\n"
		+ "134,9,Item134\n219,9,Item219\n305,9,Item305\n427,9,Item427\n4000,9,Item4000\n"
	)
	_write_text_file(csv_dir.path_join("item_flavor_text.csv"),
		"item_id,version_group_id,language_id,flavor_text\n"
		+ "17,18,9,\"Old vg18 synthetic description.\"\n"
		+ "17,20,9,\"Newest vg20 synthetic description.\"\n"
		+ "17,21,9,\"Ignored vg21 future description.\"\n"
		+ "17,20,1,\"Ignored non-English description.\"\n"
		+ "4,20,9,\"A cap" + shy + "\nture\ttool\fwith" + shy + "   multiple\n   spaces.\"\n"
		+ "7,20,9,\"Ignored item 7 game text.\"\n"
		+ "13,20,9,\"Ignored item 13 game text.\"\n"
		+ "78,20,9,\"Ignored item 78 game text.\"\n"
		+ "305,20,9,\"Ignored item 305 game text.\"\n"
		+ "427,20,9,\"Ignored item 427 game text.\"\n"
		+ "126,20,9,\"Berry 126 synthetic line.\"\n"
		+ "134,20,9,\"Berry 134 synthetic line.\"\n"
		+ "30,20,9,\"Snack 30 synthetic line.\"\n"
	)

	var cres := DataPackImporterRef._compile_verified_csvs(csv_dir, staged_abs, "synthetic_commit")
	if not bool(cres.get("ok", false)):
		push_error("FAIL item_descriptions_test: compile failed: %s" % str(cres))
		_cleanup()
		return false

	var item_text_file := staged_abs.path_join("text/en/item_text.json")
	if not FileAccess.file_exists(item_text_file):
		push_error("FAIL item_descriptions_test (a): missing compiled text/en/item_text.json")
		_cleanup()
		return false
	var parsed_text: Variant = JSON.parse_string(FileAccess.get_file_as_string(item_text_file))
	if not (parsed_text is Dictionary):
		push_error("FAIL item_descriptions_test (a): invalid text/en/item_text.json")
		_cleanup()
		return false
	var text_doc := parsed_text as Dictionary
	AssetDBRef.clear_memory_cache()
	var adb := AssetDBRef.new()
	if not adb.has_method("item_description"):
		push_error("FAIL item_descriptions_test (a): AssetDB missing item_description()")
		_cleanup()
		return false

	# (a, falsifying) Newest vg <= 20 English wins; vg >= 21 and non-English ignored
	var got_17 := str(adb.call("item_description", 17, staged_res))
	if got_17 != "Newest vg20 synthetic description.":
		push_error("FAIL item_descriptions_test (a): expected vg20 text for item 17, got '%s'" % got_17)
		_cleanup()
		return false

	# (b) Soft hyphen at line end joins word; breaks, form feeds, and space runs collapse to one space
	var got_4 := str(adb.call("item_description", 4, staged_res))
	if got_4 != "A capture tool with multiple spaces.":
		push_error("FAIL item_descriptions_test (b): expected normalized text for item 4, got '%s'" % got_4)
		_cleanup()
		return false

	# Missing items must not be written into item_text.json
	for absent_k in ["6", "24", "26", "28", "38", "45", "57", "79", "219", "4000"]:
		if text_doc.has(absent_k):
			push_error("FAIL item_descriptions_test (d): missing-CSV item %s unexpectedly in item_text.json" % absent_k)
			_cleanup()
			return false

	# Build a matching manifest.json and verify REQUIRED_DATA_FILES_V2 detects missing text/en/item_text.json
	var man_payload := {
		"importerVersion": AssetDBRef.MIN_DATA_IMPORTER_VERSION,
		"dataPack": {"speciesCount": 905, "moveCount": 778},
	}
	DataPackImporterRef._write_json_file(staged_abs.path_join("manifest.json"), man_payload)
	DataPackImporterRef._write_json_file(missing_abs.path_join("manifest.json"), man_payload)
	for rel in ["data/species.json", "data/learnsets.json", "data/tm_learnsets.json", "data/machines.json", "data/battle_forms.json", "data/moves.json", "data/evolutions.json", "data/items.json"]:
		DataPackImporterRef._write_json_file(missing_abs.path_join(rel), {})
	AssetDBRef.clear_memory_cache()
	if AssetDBRef.is_data_outdated(staged_res):
		push_error("FAIL item_descriptions_test: complete staged cache reported outdated")
		_cleanup()
		return false
	if not AssetDBRef.is_data_outdated(missing_res):
		push_error("FAIL item_descriptions_test: cache without text/en/item_text.json not flagged outdated")
		_cleanup()
		return false

	# (c) & (d) Bag details panel description rules
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		push_error("FAIL item_descriptions_test: DB.assert_test_safe failed")
		_cleanup()
		return false
	DB.init_db()
	for iid in [4, 6, 7, 13, 17, 24, 26, 28, 30, 38, 45, 57, 78, 79, 126, 134, 219, 305, 427, 4000]:
		FieldBagServiceRef.grant_item(DB, iid, 1, staged_res)

	var b_scr := load(BAG_SCRIPT_PATH) as GDScript
	if b_scr == null:
		push_error("FAIL item_descriptions_test: failed to load %s" % BAG_SCRIPT_PATH)
		_cleanup()
		return false
	var bs: Control = b_scr.new() as Control
	add_child(bs)
	bs.call("open_for_db", DB, staged_res, true)

	var expected_cases := [
		[5, 427, "Trips between Wayposts and along roads take half the time.", "(c) item 427"],
		[0, 78, "Takes you straight out of any building.", "(c) item 78"],
		[2, 7, "Catches Pokémon more easily by the water.", "(c) item 7"],
		[2, 13, "Catches more easily at night and in haunted places.", "(c) item 13"],
		[3, 305, "Teaches SynthMove33 to a Pokémon that can learn it.", "(c) item 305"],
		[4, 126, "Berry 126 synthetic line. Plant it in Home's garden: ready in 2 days.", "(c) berry 126"],
		[4, 134, "Berry 134 synthetic line. Plant it in Home's garden: ready in 3 days.", "(c) berry 134"],
		[1, 30, "Snack 30 synthetic line. It rests the Pokémon, too.", "(c) snack 30"],
		[1, 17, "Newest vg20 synthetic description.", "(a) item 17"],
		[2, 4, "A capture tool with multiple spaces.", "(b) item 4"],
		[2, 6, "A ball for catching wild Pokémon.", "(d) ball"],
		[1, 24, "Gives one Pokémon all its HP back.", "(d) hp all"],
		[1, 26, "Gives one Pokémon 60 HP back.", "(d) hp 60"],
		[1, 28, "Brings a fainted Pokémon back with half its HP.", "(d) revive half"],
		[1, 38, "Gives one move 10 PP back.", "(d) pp one"],
		[1, 45, "Trains a Pokémon's HP.", "(d) vitamin"],
		[1, 57, "Raises a Pokémon's Attack for the rest of a battle.", "(d) x item"],
		[0, 79, "Wild Pokémon weaker than your lead stay away for 100 steps.", "(d) repel"],
		[0, 219, "A Pokémon can hold it in battle.", "(d) holdable"],
		[0, 4000, "Something useful to carry.", "(d) other"],
	]
	for ec in expected_cases:
		var got_d := _find_desc(bs, int(ec[0]), int(ec[1]))
		if got_d != str(ec[2]):
			push_error("FAIL item_descriptions_test %s: expected '%s', got '%s'" % [str(ec[3]), str(ec[2]), got_d])
			_cleanup(bs)
			return false

	# Audit overflow on detail panel across all 6 pockets
	for pi in range(6):
		bs.call("switch_pocket", pi)
		var ovs: Array = bs.call("get_overflow_entries") as Array
		if not ovs.is_empty():
			push_error("FAIL item_descriptions_test: FieldBagScreen overflow in pocket %d: %s" % [pi, str(ovs[0])])
			_cleanup(bs)
			return false

	# Env-gated verification of real 37-CSV manifest & compile into isolated user://test/
	var dp_dir := OS.get_environment("TENTH_SPRING_DATA_PACK").strip_edges()
	if dp_dir != "" and DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dp_dir)):
		var real_res := TEST_ROOT + "/real_pack_staged"
		var real_abs := ProjectSettings.globalize_path(real_res)
		var rp := DataPackImporterRef.verify_and_stage_data_pack(real_abs, dp_dir)
		if not bool(rp.get("ok", false)):
			push_error("FAIL item_descriptions_test: real data pack compile failed: %s" % str(rp))
			_cleanup(bs)
			return false
		var it_path := real_abs.path_join("text/en/item_text.json")
		var it_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(it_path))
		if not (it_doc is Dictionary) or (it_doc as Dictionary).size() < 1600:
			push_error("FAIL item_descriptions_test: unexpected real item_text.json count")
			_cleanup(bs)
			return false
		var shy_c := String.chr(0x00AD)
		for k in (it_doc as Dictionary).keys():
			var val := str((it_doc as Dictionary)[k])
			if val.is_empty() or val.contains("\n") or val.contains("\r") or val.contains("\f") or val.contains(shy_c):
				push_error("FAIL item_descriptions_test: unnormalized real description for item %s" % str(k))
				_cleanup(bs)
				return false
		print("[ITEM DESCRIPTIONS REAL PACK OK] item_text=%d" % (it_doc as Dictionary).size())
	else:
		print("SKIPPED real data pack item text audit — TENTH_SPRING_DATA_PACK not set")

	_cleanup(bs)
	print("[ITEM DESCRIPTIONS TEST OK] vg_le_20=PASS normalize=PASS overrides_and_suffixes=PASS kind_fallbacks=PASS")
	return true
