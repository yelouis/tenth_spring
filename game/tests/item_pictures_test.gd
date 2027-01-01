extends Node

## game/tests/item_pictures_test.gd — Item 200 Item Picture Lookup & BW Table Tests
## Contract: docs/agent_execution_guide.md §3.2; design_rom_asset_pipeline.md §2a & /a/0/2/5.

const AssetDBRef := preload("res://rom/asset_db.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")
const RomImporterRef := preload("res://rom/importer.gd")
const NdsFsRef := preload("res://rom/nds_fs.gd")
const NitroLzRef := preload("res://rom/lz.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")
const ItemIconsRef := preload("res://ui/item_icons.gd")
const EmeraldPartyBagViewsScript := preload("res://ui/emerald_party_bag_views.gd")
const CatchRef := preload("res://battle/catch.gd")

const BAG_SCRIPT_PATH := "res://ui/field_bag_screen.gd"
const TEST_ROOT := "user://test/item_pictures_test"
const TEST_DB_PATH := "user://test/item_pictures_test/test.db"
const TEST_TMP_PATH := "user://test/item_pictures_test/test.db.tmp"


func _write_text_file(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _write_rgba_icon_png(path: String, w: int, h: int, rect: Rect2i, col: Color) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			img.set_pixel(x, y, col)
	img.save_png(path)


func _cleanup(extra_nodes: Array = []) -> void:
	for nd in extra_nodes:
		if nd != null and is_instance_valid(nd):
			if (nd as Node).get_parent() != null:
				(nd as Node).get_parent().remove_child(nd as Node)
			(nd as Node).free()
	DB.close()
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
	AssetDBRef.clear_memory_cache()


func _append_pair(buf: PackedByteArray, pic_id: int, pal_id: int) -> void:
	buf.append(pic_id & 0xFF)
	buf.append((pic_id >> 8) & 0xFF)
	buf.append(pal_id & 0xFF)
	buf.append((pal_id >> 8) & 0xFF)


func _append_nine_ball_sig(buf: PackedByteArray) -> void:
	for b in range(9):
		_append_pair(buf, 2 + b * 2, 3 + b * 2)


func _collect_ids_from_variant(v: Variant, rx: RegEx, out_set: Dictionary) -> void:
	if v is Dictionary:
		var d := v as Dictionary
		if d.has("item_id") and (d["item_id"] is int or d["item_id"] is float):
			out_set[int(d["item_id"])] = true
		for val in d.values():
			_collect_ids_from_variant(val, rx, out_set)
	elif v is Array:
		for el in (v as Array):
			_collect_ids_from_variant(el, rx, out_set)
	elif v is String:
		for m in rx.search_all(v as String):
			out_set[m.get_string(1).to_int()] = true


func _scan_json_dir_for_item_ids(dir_path: String, rx: RegEx, out_set: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fn := dir.get_next()
	while not fn.is_empty():
		if not fn.begins_with("."):
			var full := dir_path.path_join(fn)
			if dir.current_is_dir():
				_scan_json_dir_for_item_ids(full, rx, out_set)
			elif fn.ends_with(".json"):
				var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full))
				if parsed != null:
					_collect_ids_from_variant(parsed, rx, out_set)
		fn = dir.get_next()
	dir.list_dir_end()


func _compute_holdable_item_ids() -> Dictionary:
	var out: Dictionary = {427: true}
	var rx := RegEx.new()
	rx.compile("\\{item:(\\d+)\\}")
	var tbl: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/item_tables.json"))
	if tbl != null:
		_collect_ids_from_variant(tbl, rx, out)
	_scan_json_dir_for_item_ids("res://data", rx, out)
	return out


func _case_a_bw_number_lookup_and_ui() -> String:
	if FileAccess.file_exists("res://config/item_icon_map.json"):
		return "(a): deleted res://config/item_icon_map.json still exists"

	var cache_res := TEST_ROOT + "/staged_a"
	var cache_abs := ProjectSettings.globalize_path(cache_res)
	DataPackImporterRef._write_json_file(cache_abs.path_join("data/item_bw_numbers.json"), {
		"17": 17,
		"20": 20,
		"132": 7,
	})
	DataPackImporterRef._write_json_file(cache_abs.path_join("data/items.json"), {
		"17": {"id": 17, "pocket": "medicine", "name": "Item17"},
		"20": {"id": 20, "pocket": "medicine", "name": "Item20"},
		"132": {"id": 132, "pocket": "berries", "name": "Item132"},
	})
	DataPackImporterRef._write_json_file(cache_abs.path_join("text/en/items.json"), {
		"17": "Item17",
		"20": "Item20",
		"132": "Item132",
	})
	DataPackImporterRef._write_json_file(cache_abs.path_join("text/en/item_text.json"), {
		"17": "Synthetic medicine 17.",
		"20": "Synthetic medicine 20.",
		"132": "Synthetic berry 132.",
	})
	var col_7 := Color8(24, 180, 96, 255)
	var col_17 := Color8(72, 112, 224, 255)
	var col_20 := Color8(224, 72, 152, 255)
	_write_rgba_icon_png(cache_abs.path_join("icons/items/bw/7.png"), 32, 32, Rect2i(6, 8, 12, 10), col_7)
	_write_rgba_icon_png(cache_abs.path_join("icons/items/bw/17.png"), 32, 32, Rect2i(4, 4, 14, 14), col_17)
	_write_rgba_icon_png(cache_abs.path_join("icons/items/bw/20.png"), 32, 32, Rect2i(8, 6, 10, 12), col_20)
	AssetDBRef.clear_memory_cache()

	var adb := AssetDBRef.new()
	if not adb.has_method("item_bw_number") or not adb.has_method("bw_item_icon"):
		return "(a): AssetDB missing item_bw_number/bw_item_icon"
	if int(adb.call("item_bw_number", 132, cache_res)) != 7:
		return "(a): expected item_bw_number(132) == 7"
	var tex_132 := ItemIconsRef.icon_for(132, cache_res, false)
	if tex_132 == null or bool(tex_132.get_meta("is_placeholder", false)):
		return "(a): ItemIcons.icon_for(132) returned placeholder"
	if Vector2i(tex_132.get_size()) != Vector2i(12, 10):
		return "(a): expected trimmed size (12, 10) for bw/7.png, got %s" % str(tex_132.get_size())
	if tex_132.get_image().get_pixel(0, 0) != col_7:
		return "(a): pixel mismatch for ItemIcons.icon_for(132)"

	var adb_tex_132: Texture2D = adb.call("item_icon", 132, cache_res, false) as Texture2D
	if adb_tex_132 != tex_132 or bool(adb_tex_132.get_meta("is_placeholder", false)):
		return "(a): AssetDB.item_icon(132) did not match ItemIcons.icon_for(132)"

	var no_rom_132 := ItemIconsRef.icon_for(132, cache_res, true)
	if not bool(no_rom_132.get_meta("is_placeholder", false)) or (adb.call("item_icon", 132, cache_res, true) as Texture2D) != no_rom_132:
		return "(a): no_rom=true did not return stand-in"

	# FieldBagScreen renders item 132 with tex_132
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return "(a): DB.assert_test_safe failed"
	DB.init_db()
	FieldBagServiceRef.grant_item(DB, 132, 2, cache_res)
	var b_scr := load(BAG_SCRIPT_PATH) as GDScript
	if b_scr == null:
		return "(a): failed to load %s" % BAG_SCRIPT_PATH
	var bs: Control = b_scr.new() as Control
	add_child(bs)
	bs.call("open_for_db", DB, cache_res, false)
	bs.call("switch_pocket", 4)
	var found_in_bag := false
	for ch in bs.find_children("*", "TextureRect", true, false):
		if (ch as TextureRect).texture == tex_132:
			found_in_bag = true
			break
	bs.get_parent().remove_child(bs)
	bs.free()
	if not found_in_bag:
		return "(a): FieldBagScreen did not display tex_132 for item 132"

	# EmeraldPartyBagViews battle bag renders item 20 from icons/items/bw/20.png (via ItemIcons.icon_for)
	var host := Control.new()
	add_child(host)
	var canvas := Control.new()
	host.add_child(canvas)
	var views: RefCounted = EmeraldPartyBagViewsScript.new(host, canvas, {})
	views.call("set_cache", cache_res, false)
	views.call("render_bag", {
		"bag": [{"item_id": 20, "category": "medicine", "qty": 1, "name": "Item20", "usable": true}],
		"medicine_cap": 5,
		"medicine_used": 0,
	}, false)
	views.call("set_bag_pocket", "medicine")
	var icon_tr: TextureRect = views.get("bag_item_icon") as TextureRect
	var btex: Texture2D = icon_tr.texture if icon_tr != null else null
	host.get_parent().remove_child(host)
	host.free()
	var tex_20 := ItemIconsRef.icon_for(20, cache_res, false)
	if btex == null or btex != tex_20 or Vector2i(btex.get_size()) != Vector2i(10, 12) or btex.get_image().get_pixel(0, 0) != col_20:
		return "(a): EmeraldPartyBagViews battle bag did not use bw/20.png via ItemIcons.icon_for"
	return ""


func _case_b_missing_number_and_missing_png_standins() -> String:
	var cache_res := TEST_ROOT + "/staged_b"
	var cache_abs := ProjectSettings.globalize_path(cache_res)
	DataPackImporterRef._write_json_file(cache_abs.path_join("data/item_bw_numbers.json"), {
		"17": 999,
		"20": 20,
	})
	# Legacy icons/items/20.png must NOT be read (only icons/items/bw/<idx>.png is valid)
	_write_rgba_icon_png(cache_abs.path_join("icons/items/20.png"), 32, 32, Rect2i(2, 2, 8, 8), Color8(255, 0, 0, 255))
	AssetDBRef.clear_memory_cache()

	# 1. Missing BW number -> ball stand-in vs medicine stand-in
	var ball_fb := ItemIconsRef.icon_for(450, cache_res, false)
	var item_fb := ItemIconsRef.icon_for(1258, cache_res, false)
	if ball_fb == null or not bool(ball_fb.get_meta("is_placeholder", false)) or Vector2i(ball_fb.get_size()) != Vector2i(24, 24):
		return "(b): expected 24x24 placeholder stand-in for unmapped ball 450"
	if item_fb == null or not bool(item_fb.get_meta("is_placeholder", false)) or Vector2i(item_fb.get_size()) != Vector2i(24, 24):
		return "(b): expected 24x24 placeholder stand-in for unmapped item 1258"
	if ball_fb == item_fb:
		return "(b): expected ball stand-in to differ from non-ball stand-in"
	var adb_b := AssetDBRef.new()
	if not CatchRef.is_ball_item(450) or (adb_b.call("item_icon", 1258, cache_res, false) as Texture2D) != item_fb:
		return "(b): AssetDB.item_icon(1258) mismatch with stand-in"

	# 2. Has BW number (999) but bw/999.png missing -> stand-in
	var missing_png_tex := ItemIconsRef.icon_for(17, cache_res, false)
	if missing_png_tex != item_fb or not bool(missing_png_tex.get_meta("is_placeholder", false)):
		return "(b): missing bw/999.png should fall back to stand-in"

	# 3. Has legacy icons/items/20.png only -> must fall back to stand-in
	var legacy_only_tex := ItemIconsRef.icon_for(20, cache_res, false)
	if legacy_only_tex != item_fb or not bool(legacy_only_tex.get_meta("is_placeholder", false)):
		return "(b): legacy icons/items/20.png should no longer be used"
	return ""


func _case_c_gen5_csv_compile_and_required_files() -> String:
	var root_abs := ProjectSettings.globalize_path(TEST_ROOT + "/case_c")
	var csv_dir := root_abs.path_join("csv")
	var staged_res := TEST_ROOT + "/case_c/staged"
	var staged_abs := ProjectSettings.globalize_path(staged_res)
	var missing_res := TEST_ROOT + "/case_c/missing_bw_numbers"
	var missing_abs := ProjectSettings.globalize_path(missing_res)
	DirAccess.make_dir_recursive_absolute(csv_dir)

	_write_text_file(csv_dir.path_join("types.csv"), "id,identifier\n1,normal\n")
	_write_text_file(csv_dir.path_join("pokemon_moves.csv"), "pokemon_id,version_group_id,move_id,pokemon_move_method_id,level,order\n")
	_write_text_file(csv_dir.path_join("moves.csv"), "id,identifier,generation_id,type_id,power,pp,accuracy,priority,target_id,damage_class_id,effect_id,effect_chance\n33,mv33,1,1,40,35,100,0,10,2,1,\n")
	_write_text_file(csv_dir.path_join("move_names.csv"), "move_id,local_language_id,name\n33,9,Mv33\n")
	_write_text_file(csv_dir.path_join("machines.csv"), "machine_number,version_group_id,item_id,move_id\n")
	_write_text_file(csv_dir.path_join("item_categories.csv"), "id,pocket_id,identifier\n27,2,healing\n")
	_write_text_file(csv_dir.path_join("items.csv"), "id,identifier,category_id,cost,fling_power\n17,it17,27,200,\n203,it203,27,200,\n204,it204,27,200,\n999,it999,27,200,\n")
	_write_text_file(csv_dir.path_join("item_names.csv"), "item_id,local_language_id,name\n17,9,Item17\n203,9,Item203\n204,9,Item204\n999,9,Item999\n")
	_write_text_file(csv_dir.path_join("item_game_indices.csv"),
		"item_id,generation_id,game_index\n"
		+ "17,3,13\n"
		+ "17,4,17\n"
		+ "17,5,17\n"
		+ "17,6,17\n"
		+ "203,4,226\n"
		+ "203,5,226\n"
		+ "203,5,227\n"
		+ "204,5,227\n"
		+ "999,4,500\n"
		+ "999,6,501\n"
	)

	var cres := DataPackImporterRef._compile_verified_csvs(csv_dir, staged_abs, "synthetic_commit")
	if not bool(cres.get("ok", false)):
		return "(c): compile failed: %s" % str(cres)
	if int(cres.get("item_bw_number_count", -1)) != 3:
		return "(c): expected 3 Gen-5 entries compiled, got %d" % int(cres.get("item_bw_number_count", -1))

	var bw_path := staged_abs.path_join("data/item_bw_numbers.json")
	if not FileAccess.file_exists(bw_path):
		return "(c): missing compiled data/item_bw_numbers.json"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(bw_path))
	if not (parsed is Dictionary):
		return "(c): item_bw_numbers.json is not a Dictionary"
	var bw_doc := parsed as Dictionary
	if bw_doc.size() != 3 or int(bw_doc.get("17", -1)) != 17 or int(bw_doc.get("203", -1)) != 226 or int(bw_doc.get("204", -1)) != 227 or bw_doc.has("999"):
		return "(c): unexpected compiled item_bw_numbers.json contents: %s" % str(bw_doc)

	AssetDBRef.clear_memory_cache()
	var adb := AssetDBRef.new()
	if not adb.has_method("item_bw_number"):
		return "(c): AssetDB missing item_bw_number"
	if int(adb.call("item_bw_number", 203, staged_res)) != 226 or int(adb.call("item_bw_number", 999, staged_res)) != -1:
		return "(c): AssetDB.item_bw_number lookup mismatch"

	# REQUIRED_DATA_FILES_V2 must contain data/item_bw_numbers.json and flag missing caches outdated
	if not AssetDBRef.REQUIRED_DATA_FILES_V2.has("data/item_bw_numbers.json"):
		return "(c): REQUIRED_DATA_FILES_V2 missing data/item_bw_numbers.json"
	var man_payload := {
		"importerVersion": AssetDBRef.MIN_DATA_IMPORTER_VERSION,
		"dataPack": {"speciesCount": 905, "moveCount": 778},
	}
	DataPackImporterRef._write_json_file(staged_abs.path_join("manifest.json"), man_payload)
	DataPackImporterRef._write_json_file(missing_abs.path_join("manifest.json"), man_payload)
	for rel in AssetDBRef.REQUIRED_DATA_FILES_V2:
		if str(rel) != "data/item_bw_numbers.json":
			DataPackImporterRef._write_json_file(missing_abs.path_join(str(rel)), {})
	AssetDBRef.clear_memory_cache()
	if AssetDBRef.is_data_outdated(staged_res):
		return "(c): complete staged_res unexpectedly flagged outdated"
	if not AssetDBRef.is_data_outdated(missing_res):
		return "(c): cache missing data/item_bw_numbers.json not flagged outdated"
	return ""


func _case_d_synthetic_table_finder_decoy_rejection() -> String:
	var archive_count := 1005

	# Buffer 1 (overlay decoy): 9-ball signature followed on 10th entry by out-of-range ids >= archive_count
	var decoy_buf := PackedByteArray([0xAA, 0xBB, 0xCC, 0xDD])
	_append_nine_ball_sig(decoy_buf)
	_append_pair(decoy_buf, archive_count, 543) # 10th entry out of bounds -> length 9 < 600
	_append_pair(decoy_buf, 20, 21)

	# Buffer 2 (ARM9 real): 9-ball signature followed by 605 consecutive valid entries (< archive_count)
	var valid_buf := PackedByteArray([0x11, 0x22, 0x33, 0x44])
	_append_pair(valid_buf, 1001, 1002)
	_append_nine_ball_sig(valid_buf)
	for k in range(9, 605):
		if k == 19:
			_append_pair(valid_buf, 30, 29) # BW item 20 = (30, 29)
		else:
			_append_pair(valid_buf, 20 + (k % 950), 21 + (k % 950))
	_append_pair(valid_buf, 9953, 514) # table terminator >= archive_count

	var rom_imp := RomImporterRef.new()
	if not rom_imp.has_method("locate_bw_item_icon_table"):
		return "(d): RomImporter missing locate_bw_item_icon_table"
	var res: Dictionary = rom_imp.call("locate_bw_item_icon_table", [decoy_buf, valid_buf], archive_count)
	if not bool(res.get("ok", false)):
		return "(d): expected single valid table match, got error: %s" % str(res.get("error", ""))
	if int(res.get("match_count", 0)) != 1 or int(res.get("signature_matches", 0)) != 2:
		return "(d): expected match_count=1 signature_matches=2, got %s" % str(res)
	var entries: Array = res.get("entries", [])
	if entries.size() != 605 or entries[0] != Vector2i(2, 3) or entries[8] != Vector2i(18, 19) or entries[19] != Vector2i(30, 29):
		return "(d): parsed table entries mismatch (size=%d)" % entries.size()

	# Negative falsifiers: 0 valid tables and 2 valid tables must both fail cleanly
	var zero_res: Dictionary = rom_imp.call("locate_bw_item_icon_table", [decoy_buf], archive_count)
	if bool(zero_res.get("ok", false)) or int(zero_res.get("match_count", -1)) != 0:
		return "(d): decoy-only buffer should have failed with match_count=0"
	var dup_res: Dictionary = rom_imp.call("locate_bw_item_icon_table", [valid_buf, valid_buf.duplicate()], archive_count)
	if bool(dup_res.get("ok", false)) or int(dup_res.get("match_count", -1)) != 2:
		return "(d): duplicate valid tables should have failed with match_count=2"

	# Verify BLZ decompressor rejects truncated streams cleanly
	var nlz := NitroLzRef.new()
	if not nlz.has_method("decompress_blz"):
		return "(d): NitroLz missing decompress_blz"
	var bad_blz: Dictionary = nlz.call("decompress_blz", PackedByteArray([1, 2, 3]))
	if bool(bad_blz.get("ok", false)):
		return "(d): decompress_blz should fail on truncated input"
	return ""


func _images_pixel_identical(a: Image, b: Image) -> bool:
	if a == null or b == null or a.get_size() != b.get_size():
		return false
	for y in range(a.get_height()):
		for x in range(a.get_width()):
			var pa := a.get_pixel(x, y)
			var pb := b.get_pixel(x, y)
			if pa.r8 != pb.r8 or pa.g8 != pb.g8 or pa.b8 != pb.b8 or pa.a8 != pb.a8:
				return false
	return true


func _case_g_box_palette_list() -> String:
	var n := 712; var list := PackedByteArray(); list.resize(n)
	for i in range(n): list[i] = [0x00, 0x22, 0x11][i % 3] if i > 0 else 0
	var buf := PackedByteArray(); buf.resize(4003); buf.fill(0x7F); buf[2003] = 0          # one stray zero in front, as in the real program
	for i in range(n): buf[2004 + i] = list[i]
	var plain := PackedByteArray(); plain.resize(5000)                                       # a long empty stretch is no list
	var r: Dictionary = RomImporterRef.locate_bw_box_icon_palettes([plain, buf], n, 3)
	if not bool(r["ok"]): return "(g): %s" % str(r["error"])
	var got: PackedByteArray = r["palettes"]
	if got.size() != n or got[0] != 0 or got[1] != 2 or got[2] != 1 or got[711] != 0: return "(g): the list is read out of step"
	if bool(RomImporterRef.locate_bw_box_icon_palettes([plain], n, 3)["ok"]): return "(g): an empty stretch passed for the list"
	if int(RomImporterRef.locate_bw_box_icon_palettes([buf, buf.duplicate()], n, 3)["match_count"]) != 2: return "(g): two lists must stop the import"
	return ""


func _case_e_real_rom_and_data_pack() -> String:
	var bw_rom := OS.get_environment("TENTH_SPRING_ROM_BW").strip_edges()
	if bw_rom.is_empty() or not FileAccess.file_exists(bw_rom):
		print("SKIPPED real BW ROM item picture verification — TENTH_SPRING_ROM_BW not set")
		return ""

	var hdr := NdsFsRef.read_header(bw_rom, false, false)
	if not bool(hdr.get("ok", false)):
		return "(e): invalid BW ROM header: %s" % str(hdr.get("error", ""))
	var fh := FileAccess.open(str(hdr["path"]), FileAccess.READ)
	if fh == null:
		return "(e): failed to open BW ROM"
	var fat := NdsFsRef.read_fat(fh, int(hdr["fat_offset"]), int(hdr["fat_size"]))
	var rom_imp := RomImporterRef.new()
	if not rom_imp.has_method("_prepare_bw_item_icon_import"):
		fh.close()
		return "(e): RomImporter missing _prepare_bw_item_icon_import"
	var prep: Dictionary = rom_imp.call("_prepare_bw_item_icon_import", fh, hdr, fat)
	fh.close()
	if not bool(prep.get("ok", false)):
		return "(e): real ROM table search failed: %s" % str(prep.get("error", ""))
	var entries: Array = prep.get("entries", [])
	if entries.size() < 600:
		return "(e): real ROM item table too short: %d" % entries.size()
	if entries[19] != Vector2i(30, 29):
		return "(e): expected item 20 entry == (30, 29), got %s" % str(entries[19])

	# Run production BW ROM import into isolated user://test/ and inspect icons/items/bw/
	var bw_cache_res := TEST_ROOT + "/real_bw_cache"
	var bw_cache_abs := ProjectSettings.globalize_path(bw_cache_res)
	# Seed stale v14 legacy file to verify v15 cleans it up
	_write_rgba_icon_png(bw_cache_abs.path_join("icons/items/0.png"), 32, 32, Rect2i(0, 0, 8, 8), Color8(255, 0, 0, 255))
	var imp := RomImporterRef.import_bw_rom(bw_rom, bw_cache_res, false)
	if not bool(imp.get("ok", false)):
		return "(e): import_bw_rom failed: %s" % str(imp.get("error", ""))
	if FileAccess.file_exists(bw_cache_abs.path_join("icons/items/0.png")):
		return "(e): stale legacy icons/items/0.png survived v15 import"
	if not rom_imp.has_method("_decode_bw_item_icon_entry"):
		return "(e): RomImporter missing _decode_bw_item_icon_entry"
	var item_narc: Variant = prep.get("item_narc", null)
	var item_oams: Array = prep.get("item_oams", [])
	var dec_fh := FileAccess.open(str(hdr["path"]), FileAccess.READ)
	if dec_fh == null:
		return "(e): failed to reopen BW ROM for pixel verification"
	for check_pair in [[0, "1.png"], [8, "9.png"], [19, "20.png"]]:
		var entry_idx := int(check_pair[0])
		var png_name := str(check_pair[1])
		var entry: Vector2i = entries[entry_idx]
		var exp_img: Image = rom_imp.call("_decode_bw_item_icon_entry", dec_fh, item_narc, item_oams, entry.x, entry.y) as Image
		if exp_img == null or exp_img.is_empty() or exp_img.get_size() != Vector2i(32, 32):
			dec_fh.close()
			return "(e): failed to decode reference BW entry[%d] (%s)" % [entry_idx, str(entry)]
		var got_img := Image.load_from_file(bw_cache_abs.path_join("icons/items/bw").path_join(png_name))
		if got_img == null or got_img.is_empty() or got_img.get_size() != Vector2i(32, 32):
			dec_fh.close()
			return "(e): missing or non-32x32 icons/items/bw/%s" % png_name
		if not _images_pixel_identical(got_img, exp_img):
			dec_fh.close()
			return "(e): icons/items/bw/%s pixel mismatch vs entry[%d] (%s)" % [png_name, entry_idx, str(entry)]
	dec_fh.close()
	var failed_idx: Array = imp.get("failed_item_game_indices", [])
	var decoded_n := int(imp.get("item_icons_decoded", 0))

	# If TENTH_SPRING_DATA_PACK is also available, verify every holdable item with a Gen-5 number has a real icon
	var adb := AssetDBRef.new()
	if not adb.has_method("item_bw_number"):
		return "(e): AssetDB missing item_bw_number"
	var dp_dir := OS.get_environment("TENTH_SPRING_DATA_PACK").strip_edges()
	var with_bw_n := 0
	var without_bw_n := 0
	if not dp_dir.is_empty() and DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dp_dir)):
		var rp := DataPackImporterRef.verify_and_stage_data_pack(bw_cache_abs, dp_dir)
		if not bool(rp.get("ok", false)):
			return "(e): real data pack compile failed: %s" % str(rp)
		AssetDBRef.clear_memory_cache()
		if int(adb.call("item_bw_number", 203, bw_cache_res)) != 226 or int(adb.call("item_bw_number", 204, bw_cache_res)) != 227:
			return "(e): expected item 203->226 & 204->227 in real data pack"
		var holdable := _compute_holdable_item_ids()
		for iid_v in holdable.keys():
			var iid := int(iid_v)
			var bw_num := int(adb.call("item_bw_number", iid, bw_cache_res))
			var tex := ItemIconsRef.icon_for(iid, bw_cache_res, false)
			if bw_num > 0 and bw_num <= entries.size() and not failed_idx.has(bw_num):
				with_bw_n += 1
				if tex == null or bool(tex.get_meta("is_placeholder", false)):
					return "(e): item %d (bw=%d) unexpectedly fell back to placeholder" % [iid, bw_num]
				if (adb.call("item_icon", iid, bw_cache_res, false) as Texture2D) != tex:
					return "(e): AssetDB.item_icon(%d) mismatch with ItemIcons.icon_for" % iid
			else:
				without_bw_n += 1
				if tex == null or not bool(tex.get_meta("is_placeholder", false)):
					return "(e): item %d without valid BW icon did not return stand-in" % iid
	print("[ITEM PICTURES REAL ROM OK] entries=%d decoded=%d failed=%s holdable_with_icon=%d holdable_standin=%d" % [entries.size(), decoded_n, str(failed_idx), with_bw_n, without_bw_n])
	return ""


func _case_f_bw_item_icon_file_name() -> String:
	var rom_imp := RomImporterRef.new()
	if not rom_imp.has_method("bw_item_icon_file_name"):
		return "(f): RomImporter missing bw_item_icon_file_name"
	var fn0: String = str(rom_imp.call("bw_item_icon_file_name", 0))
	var fn19: String = str(rom_imp.call("bw_item_icon_file_name", 19))
	if fn0 != "1.png":
		return "(f): expected bw_item_icon_file_name(0) == '1.png', got '%s'" % fn0
	if fn19 != "20.png":
		return "(f): expected bw_item_icon_file_name(19) == '20.png', got '%s'" % fn19
	return ""


func run_test() -> bool:
	_cleanup()
	for fn in [
		Callable(self, "_case_a_bw_number_lookup_and_ui"),
		Callable(self, "_case_b_missing_number_and_missing_png_standins"),
		Callable(self, "_case_c_gen5_csv_compile_and_required_files"),
		Callable(self, "_case_d_synthetic_table_finder_decoy_rejection"),
		Callable(self, "_case_e_real_rom_and_data_pack"),
		Callable(self, "_case_g_box_palette_list"),
		Callable(self, "_case_f_bw_item_icon_file_name"),
	]:
		var err: String = str(fn.call())
		if not err.is_empty():
			push_error("FAIL [item_pictures_test]: " + err)
			_cleanup()
			return false
	_cleanup()
	print("[ITEM PICTURES TEST OK] a_lookup_ui=PASS b_standin=PASS c_gen5_csv=PASS d_table_finder=PASS e_real_rom=PASS f_icon_file_name=PASS")
	return true
