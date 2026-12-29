extends Node

## Item 126 (M187 — Decision 102): ROM Setup Gate, rom_import.json Manifest,
## Unified One-Shot Importer, Zero On-Demand AssetDB Reads, Privacy & F137 Input Tests.
## Strictly isolated to user://test/item126_* paths (never touches user://rom_cache/ or real saves).

const RomImporterRef := preload("res://rom/importer.gd")
const TileAtlasBuilderRef := preload("res://rom/tile_atlas_builder.gd")
const EmeraldBattleUiRef := preload("res://rom/emerald_battle_ui.gd")
const GbaM4aRendererRef := preload("res://rom/gba_m4a_renderer.gd")
const NdsSdatCriesRef := preload("res://rom/nds_sdat_cries.gd")
const WallTopsTest := preload("res://tests/wall_tops_test.gd")
const MapLabelsTest := preload("res://tests/map_labels_test.gd")
const HomeRoomTest := preload("res://tests/home_room_test.gd")
const FirstScreensTest := preload("res://tests/first_screens_test.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const PlayerSpritesRef := preload("res://world/player_sprites.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")
const ScreenshotConfigRef := preload("res://scripts/screenshot_config.gd")
const MainScript := preload("res://scenes/main.gd")

const ROM_SCREEN_SCENE_PATH := "res://scenes/rom_screen.tscn"
const TEST_ROOT := "user://test/item126_gate_test"
const EMPTY_CACHE_DIR := TEST_ROOT + "/empty_cache"
const COMPLETE_CACHE_DIR := TEST_ROOT + "/complete_cache"
const REAL_IMPORT_CACHE := TEST_ROOT + "/real_import_cache"
const GATE_DB_PATH := TEST_ROOT + "/gate_profile/tenth_spring.db"
const COMPLETE_DB_PATH := TEST_ROOT + "/complete_profile/tenth_spring.db"
const TEST_CFG_PATH := TEST_ROOT + "/rom_sources.cfg"
const CANARY_DIR_NAME := "item126_secret_dir_canary"
const CANARY_DIR := TEST_ROOT + "/" + CANARY_DIR_NAME
const REQUIRED_ATLAS_STEMS := ["emerald_v1", "emerald_indoor_v1", "emerald_outdoor_fx_v1", "emerald_people_v1", "emerald_player_v1", "emerald_field_effects_v1"]


func _imp_scr() -> GDScript: return RomImporterRef
func _main_scr() -> GDScript: return MainScript


func _script_has_method(scr: GDScript, mname: String) -> bool:
	return scr.get_script_method_list().any(func(m: Dictionary) -> bool: return str(m.get("name", "")) == mname)


func _cleanup_all() -> void:
	DB.close(); DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
	AssetDBRef.clear_memory_cache()
	PlayerSpritesRef.clear_cache()
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))


func _write_bytes(abs_path: String, bytes: PackedByteArray) -> void:
	var d := abs_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(d): DirAccess.make_dir_recursive_absolute(d)
	var fh := FileAccess.open(abs_path, FileAccess.WRITE)
	if fh != null: fh.store_buffer(bytes); fh.close()


func _write_json(abs_path: String, doc: Dictionary) -> void:
	_write_bytes(abs_path, (JSON.stringify(doc, "\t") + "\n").to_utf8_buffer())


func _populate_complete_standin_cache(cache_dir: String) -> void:
	var abs_dir := ProjectSettings.globalize_path(cache_dir)
	DataPackImporterRef._remove_dir_recursive(abs_dir)
	var tiles_dir := abs_dir.path_join("tiles"); DirAccess.make_dir_recursive_absolute(tiles_dir)
	var tiny := PackedByteArray([0x89, 0x50, 0x4E, 0x47])
	for stem in REQUIRED_ATLAS_STEMS:
		_write_bytes(tiles_dir.path_join(stem + ".png"), tiny)
		_write_json(tiles_dir.path_join(stem + ".json"), {"format": stem})
	_write_json(tiles_dir.path_join("emerald_field_effects_v1.json"), {
		"format": "emerald_field_effects_v1",
		"effects": {
			"ground_impact_dust": {"frames": [[0, 0, 32, 16], [32, 0, 32, 16], [64, 0, 32, 16]], "frame_duration_frames": 8},
			"shadow_medium": {"frames": [[96, 0, 32, 16]], "frame_duration_frames": 8},
			"tall_grass_rustle": {"frames": [[128, 0, 32, 32], [160, 0, 32, 32], [192, 0, 32, 32], [224, 0, 32, 32], [256, 0, 32, 32]], "frame_duration_frames": 10},
		},
	})
	for sub in ["front", "back", "front_shiny", "back_shiny"]:
		var sdir := abs_dir.path_join("sprites").path_join(sub); DirAccess.make_dir_recursive_absolute(sdir)
		for dex in range(1, 650): _write_bytes(sdir.path_join("%d.png" % dex), tiny)
	var bdir := abs_dir.path_join("icons/pokemon_box"); DirAccess.make_dir_recursive_absolute(bdir)
	for dex in range(1, 650): _write_bytes(bdir.path_join("%d.png" % dex), tiny)
	var budir := abs_dir.path_join("battle_ui")
	for bg_id in EmeraldBattleUiRef.REQUIRED_BG_IDS: _write_bytes(budir.path_join("bg/%s.png" % bg_id), tiny)
	for hud_f in EmeraldBattleUiRef.REQUIRED_HUD_FILES: _write_bytes(budir.path_join("hud/" + hud_f), tiny)
	for anim_f in EmeraldBattleUiRef.REQUIRED_ANIM_FILES: _write_bytes(budir.path_join("anim/" + anim_f), tiny)
	for part_f in EmeraldBattleUiRef.REQUIRED_PARTICLE_FILES: _write_bytes(budir.path_join("particles/" + part_f), tiny)
	_write_bytes(budir.path_join("font/font_normal.png"), tiny)
	_write_bytes(budir.path_join("font/font_small.png"), tiny)
	_write_json(budir.path_join("font/font_metrics.json"), {"normal": {"height": 15, "widths": []}, "small": {"height": 12, "widths": []}, "charmap": {}})
	var audir := abs_dir.path_join("audio")
	for bgm_f in GbaM4aRendererRef.REQUIRED_BGM_FILES: _write_bytes(audir.path_join("bgm/" + bgm_f), tiny)
	for sfx_f in GbaM4aRendererRef.REQUIRED_SFX_FILES: _write_bytes(audir.path_join("sfx/" + sfx_f), tiny)
	var cries_dir := audir.path_join("cries"); DirAccess.make_dir_recursive_absolute(cries_dir)
	for dex in range(1, 650): _write_bytes(cries_dir.path_join("%d.wav" % dex), tiny)
	_write_json(audir.path_join("audio_manifest.json"), {"format": "emerald_m4a_v1", "sample_rate": 22050, "bgm_count": GbaM4aRendererRef.EXPECTED_BGM_COUNT, "sfx_count": GbaM4aRendererRef.EXPECTED_SFX_COUNT, "cries_count": NdsSdatCriesRef.EXPECTED_CRY_COUNT, "bgm": {}, "sfx": {}, "cries": {"count": NdsSdatCriesRef.EXPECTED_CRY_COUNT}})
	_write_json(abs_dir.path_join("rom_import.json"), {
		"importer_version": RomImporterRef.IMPORTER_VERSION, "imported_at": "2026-12-03T00:00:00Z",
		"sources": {"gba": {"game_code": "BPEE", "sha1": "f3ae088181bf583e55daf962a92bb46f4f1d07b7", "is_clean": true}, "bw": {"game_code": "IRBO", "sha1": "26ad0b9967aa279c4a266ee6fb952b9cae6bb812", "status": "clean"}},
		"categories": {
			"map_tiles": {"count": 100, "indoor_count": 50, "atlases": 5, "game_code": "BPEE"},
			"field_effects": {"count": TileAtlasBuilderRef.EXPECTED_FIELD_EFFECT_FRAMES, "atlases": 1, "game_code": "BPEE"},
			"battle_ui": {"backgrounds": EmeraldBattleUiRef.EXPECTED_BACKGROUNDS, "hud_assets": EmeraldBattleUiRef.EXPECTED_HUD_ASSETS, "font_sheets": EmeraldBattleUiRef.EXPECTED_FONT_SHEETS, "anim_assets": EmeraldBattleUiRef.EXPECTED_ANIM_ASSETS, "particles": EmeraldBattleUiRef.EXPECTED_PARTICLE_ASSETS, "game_code": "BPEE"},
			"audio": {"bgm_count": GbaM4aRendererRef.EXPECTED_BGM_COUNT, "sfx_count": GbaM4aRendererRef.EXPECTED_SFX_COUNT, "cries_count": NdsSdatCriesRef.EXPECTED_CRY_COUNT, "sample_rate": 22050, "game_code": "BPEE", "gba_game_code": "BPEE", "bw_game_code": "IRBO"},
			"pokemon_sprites": {"count": 649, "variants": 4, "files": 2596, "game_code": "IRBO"},
			"pokemon_box_icons": {"count": 649, "game_code": "IRBO"},
		},
		"optional_categories": {"item_icons": {"count": 0, "game_code": "IRBO"}},
	})


func _collect_ui_texts(node: Node, out: Array[String]) -> void:
	if node is Label: out.append((node as Label).text)
	elif node is RichTextLabel: out.append((node as RichTextLabel).text)
	elif node is Button: out.append((node as Button).text)
	for ch in node.get_children(): _collect_ui_texts(ch, out)


func _send_key(keycode: Key) -> void:
	for pressed_flag in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = keycode; ev.physical_keycode = keycode; ev.pressed = pressed_flag; ev.echo = false
		Input.parse_input_event(ev); Input.flush_buffered_events()


func _case_no_rom_gate_and_db_isolation() -> String:
	var mscr := _main_scr()
	if not ResourceLoader.exists(ROM_SCREEN_SCENE_PATH): return "missing %s" % ROM_SCREEN_SCENE_PATH
	if not _script_has_method(mscr, "decide_rom_boot_action") or not _script_has_method(mscr, "boot_session"):
		return "main.gd missing decide_rom_boot_action or boot_session"
	var main_src := FileAccess.get_file_as_string("res://scenes/main.gd")
	var tail := main_src.substr(main_src.find("func _ready()"))
	var f133_i := tail.find("ProfilePaths.is_test_invocation"); var gate_i := tail.find("boot_session("); var init_i := tail.find("DB.init_db()")
	if f133_i == -1 or gate_i == -1 or init_i == -1 or not (f133_i < gate_i and gate_i < init_i):
		return "main.gd boot order violation: f133=%d gate=%d init=%d" % [f133_i, gate_i, init_i]

	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(EMPTY_CACHE_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EMPTY_CACHE_DIR))
	DB.close()
	var gate_db_abs := ProjectSettings.globalize_path(GATE_DB_PATH)
	DataPackImporterRef._remove_dir_recursive(gate_db_abs.get_base_dir())

	for is_demo_flag in [false, true]:
		var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
		var host := Node2D.new(); host.set_meta("skip_ready_boot", true); host.set_script(MainScript); sv.add_child(host)
		var prof := {"ok": true, "is_demo": is_demo_flag, "db_path": GATE_DB_PATH, "db_tmp_path": GATE_DB_PATH + ".tmp", "map_data_dir": TEST_ROOT + "/gate_profile/map_data"}
		var s_cfg := {"ok": true, "is_screenshot": false, "is_walk_bench": false, "no_rom": false, "is_battle_demo": false}
		var action := str(host.call("boot_session", prof, s_cfg, EMPTY_CACHE_DIR, "", "", TEST_CFG_PATH, true))
		var has_rom := false; var has_play := false
		for ch in host.get_children():
			if ch.name.begins_with("RomScreen"): has_rom = true
			if ch.name.begins_with("HomeHub") or ch.name.begins_with("MapViewer"): has_play = true
		var db_hit := DB.is_open() or FileAccess.file_exists(gate_db_abs)
		sv.free()
		if action != "show_rom_screen" or not has_rom or has_play or db_hit:
			return "no-ROM gate failed (is_demo=%s): action=%s rom=%s play=%s db_hit=%s" % [str(is_demo_flag), action, str(has_rom), str(has_play), str(db_hit)]

	if str((mscr.call("decide_rom_boot_action", true, false, false, EMPTY_CACHE_DIR, "", "", true) as Dictionary).get("action", "")) != "show_rom_screen":
		return "--no-rom without --demo/--screenshot must NOT bypass ROM gate"
	if str((mscr.call("decide_rom_boot_action", true, true, false, EMPTY_CACHE_DIR, "", "", true) as Dictionary).get("action", "")) != "bypass_no_rom":
		return "--demo --no-rom must return bypass_no_rom"
	if str((mscr.call("decide_rom_boot_action", true, false, true, EMPTY_CACHE_DIR, "", "", true) as Dictionary).get("action", "")) != "bypass_no_rom":
		return "--screenshot --no-rom must return bypass_no_rom"

	var repo_root := ProjectSettings.globalize_path("res://").simplify_path().get_base_dir()
	var r_nd := ScreenshotConfigRef.parse_args(["--screenshot=/tmp/item126.png", "--screen=rom_setup"], false, repo_root)
	if bool(r_nd.get("ok", true)) or int(r_nd.get("exit_code", 0)) != 2: return "--screen=rom_setup without --demo must fail exit 2"
	var r_bs := ScreenshotConfigRef.parse_args(["--demo", "--screenshot=/tmp/item126.png", "--screen=rom_setup", "--rom-stage=bogus"], false, repo_root)
	if bool(r_bs.get("ok", true)) or int(r_bs.get("exit_code", 0)) != 2: return "unknown --rom-stage must fail exit 2"
	for stg in ["empty", "one_chosen", "importing", "wrong_file"]:
		var r_ok := ScreenshotConfigRef.parse_args(["--demo", "--screenshot=/tmp/item126.png", "--screen=rom_setup", "--rom-stage=" + stg], false, repo_root)
		if not bool(r_ok.get("ok", false)) or str(r_ok.get("screen", "")) != "rom_setup" or str(r_ok.get("rom_stage", "")) != stg:
			return "valid --screen=rom_setup --rom-stage=%s failed" % stg
	return ""


func _case_complete_standin_cache_skips_gate() -> String:
	var iscr := _imp_scr(); var mscr := _main_scr()
	if not _script_has_method(iscr, "is_cache_complete") or not _script_has_method(iscr, "validate_rom_import_cache"):
		return "RomImporter missing is_cache_complete"
	if int(RomImporterRef.IMPORTER_VERSION) < 13: return "RomImporter.IMPORTER_VERSION expected >= 13, got %d" % int(RomImporterRef.IMPORTER_VERSION)
	if int(TileAtlasBuilderRef.EXPECTED_FIELD_EFFECT_FRAMES) != 9: return "TileAtlasBuilder.EXPECTED_FIELD_EFFECT_FRAMES expected 9"

	_populate_complete_standin_cache(COMPLETE_CACHE_DIR)
	if not bool(iscr.call("is_cache_complete", COMPLETE_CACHE_DIR)): return "complete stand-in cache failed is_cache_complete"
	if str((mscr.call("decide_rom_boot_action", false, false, false, COMPLETE_CACHE_DIR, "", "", true) as Dictionary).get("action", "")) != "proceed_cached":
		return "complete cache expected action proceed_cached"

	var man_abs := ProjectSettings.globalize_path(COMPLETE_CACHE_DIR).path_join("rom_import.json")
	var orig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(man_abs))
	var old_doc := orig.duplicate(true); old_doc["importer_version"] = 5; _write_json(man_abs, old_doc)
	if bool(iscr.call("is_cache_complete", COMPLETE_CACHE_DIR)): return "outdated v5 cache must fail is_cache_complete"
	var v12_doc := orig.duplicate(true); v12_doc["importer_version"] = 12; _write_json(man_abs, v12_doc)
	var v12_chk: Dictionary = iscr.call("validate_rom_import_cache", COMPLETE_CACHE_DIR)
	if bool(v12_chk.get("ok", true)) or str(v12_chk.get("code", "")) != "outdated":
		return "outdated v12 cache must fail validate_rom_import_cache with code=outdated, got %s" % str(v12_chk)
	var fe4_doc := orig.duplicate(true); (fe4_doc["categories"]["field_effects"] as Dictionary)["count"] = 4; _write_json(man_abs, fe4_doc)
	var fe4_chk: Dictionary = iscr.call("validate_rom_import_cache", COMPLETE_CACHE_DIR)
	if bool(fe4_chk.get("ok", true)) or str(fe4_chk.get("code", "")) != "incomplete":
		return "field_effects count=4 (< 9) must fail validate_rom_import_cache with code=incomplete, got %s" % str(fe4_chk)
	var no_sp := orig.duplicate(true); (no_sp["categories"] as Dictionary).erase("pokemon_sprites"); _write_json(man_abs, no_sp)
	if bool(iscr.call("is_cache_complete", COMPLETE_CACHE_DIR)): return "manifest missing pokemon_sprites must fail is_cache_complete"
	_write_json(man_abs, orig)

	var fe_json_abs := ProjectSettings.globalize_path(COMPLETE_CACHE_DIR).path_join("tiles/emerald_field_effects_v1.json")
	var fe_orig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fe_json_abs))
	var fe_no_tg := fe_orig.duplicate(true); (fe_no_tg["effects"] as Dictionary).erase("tall_grass_rustle"); _write_json(fe_json_abs, fe_no_tg)
	if bool(iscr.call("is_cache_complete", COMPLETE_CACHE_DIR)): return "emerald_field_effects_v1.json missing tall_grass_rustle must fail is_cache_complete"
	var fe_short_tg := fe_orig.duplicate(true); ((fe_short_tg["effects"]["tall_grass_rustle"] as Dictionary)["frames"] as Array).resize(4); _write_json(fe_json_abs, fe_short_tg)
	if bool(iscr.call("is_cache_complete", COMPLETE_CACHE_DIR)): return "emerald_field_effects_v1.json with 4/5 tall_grass_rustle frames must fail is_cache_complete"
	_write_json(fe_json_abs, fe_orig)

	var tiny := PackedByteArray([0x89, 0x50, 0x4E, 0x47])
	for rel in ["sprites/back_shiny/649.png", "icons/pokemon_box/649.png", "tiles/emerald_field_effects_v1.png", "audio/bgm/wild_battle.wav", "audio/sfx/hit_super_effective.wav", "audio/cries/649.wav"]:
		var fp := ProjectSettings.globalize_path(COMPLETE_CACHE_DIR).path_join(rel)
		DirAccess.remove_absolute(fp)
		if bool(iscr.call("is_cache_complete", COMPLETE_CACHE_DIR)): return "missing %s must fail is_cache_complete" % rel
		_write_bytes(fp, tiny)
	if not bool(iscr.call("is_cache_complete", COMPLETE_CACHE_DIR)): return "restored complete cache failed is_cache_complete"
	var opt_ogg := ProjectSettings.globalize_path(COMPLETE_CACHE_DIR).path_join("audio/cries/856.ogg")
	_write_bytes(opt_ogg, PackedByteArray([0x4F, 0x67, 0x67, 0x53]))
	if not bool(iscr.call("is_cache_complete", COMPLETE_CACHE_DIR)): return "optional 856.ogg must not break is_cache_complete"

	DB.close()
	var comp_db_abs := ProjectSettings.globalize_path(COMPLETE_DB_PATH)
	DataPackImporterRef._remove_dir_recursive(comp_db_abs.get_base_dir())
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var host := Node2D.new(); host.set_meta("skip_ready_boot", true); host.set_script(MainScript); sv.add_child(host)
	var prof := {"ok": true, "is_demo": true, "db_path": COMPLETE_DB_PATH, "db_tmp_path": COMPLETE_DB_PATH + ".tmp", "map_data_dir": TEST_ROOT + "/complete_profile/map_data"}
	var s_cfg := {"ok": true, "is_screenshot": false, "is_walk_bench": false, "no_rom": false, "is_battle_demo": false}
	var act := str(host.call("boot_session", prof, s_cfg, COMPLETE_CACHE_DIR, "", "", TEST_CFG_PATH, true))
	var has_rom := false
	for ch in host.get_children():
		if ch.name.begins_with("RomScreen"): has_rom = true
	var db_ok := DB.is_open() and FileAccess.file_exists(comp_db_abs)
	sv.free(); DB.close(); DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
	if act != "proceed_cached" or has_rom or not db_ok:
		return "complete cache boot_session failed: act=%s rom=%s db_ok=%s" % [act, str(has_rom), str(db_ok)]
	return ""


func _case_wrong_file_refusal_and_privacy() -> String:
	var iscr := _imp_scr()
	for req in ["validate_gba_rom_file", "validate_bw_rom_file", "save_rom_sources", "load_saved_rom_sources"]:
		if not _script_has_method(iscr, req): return "RomImporter missing %s" % req
	if not ResourceLoader.exists(ROM_SCREEN_SCENE_PATH): return "missing %s" % ROM_SCREEN_SCENE_PATH

	var cdir := ProjectSettings.globalize_path(CANARY_DIR)
	DataPackImporterRef._remove_dir_recursive(cdir); DirAccess.make_dir_recursive_absolute(cdir)
	var bad_gba_sz := cdir.path_join("wrong_size_canary.gba")
	var sb := PackedByteArray(); sb.resize(1024); sb.fill(0); _write_bytes(bad_gba_sz, sb)
	var bad_gba_code := cdir.path_join("wrong_code_canary.gba")
	var bb := PackedByteArray(); bb.resize(16777216); bb.fill(0)
	for i in range(4): bb[0xAC + i] = "BPRE".to_ascii_buffer()[i]
	_write_bytes(bad_gba_code, bb)
	var bad_gba_sha := cdir.path_join("wrong_sha_canary.gba")
	for i in range(4): bb[0xAC + i] = "BPEE".to_ascii_buffer()[i]
	_write_bytes(bad_gba_sha, bb)
	var bad_nds_code := cdir.path_join("wrong_code_canary.nds")
	var nb := PackedByteArray(); nb.resize(1024); nb.fill(0)
	for i in range(4): nb[0x0C + i] = "IREO".to_ascii_buffer()[i]
	_write_bytes(bad_nds_code, nb)
	var tiny_nds := cdir.path_join("tiny_canary.nds")
	var tb := PackedByteArray(); tb.resize(128); _write_bytes(tiny_nds, tb)
	var miss := cdir.path_join("does_not_exist_canary.nds")

	for pair in [
		["gba_sz", iscr.call("validate_gba_rom_file", bad_gba_sz, true)],
		["gba_code", iscr.call("validate_gba_rom_file", bad_gba_code, true)],
		["gba_sha", iscr.call("validate_gba_rom_file", bad_gba_sha, true)],
		["gba_miss", iscr.call("validate_gba_rom_file", miss, true)],
		["gba_repo", iscr.call("validate_gba_rom_file", "res://project.godot", false)],
		["nds_code", iscr.call("validate_bw_rom_file", bad_nds_code, true)],
		["nds_tiny", iscr.call("validate_bw_rom_file", tiny_nds, true)],
		["nds_miss", iscr.call("validate_bw_rom_file", miss, true)],
		["nds_repo", iscr.call("validate_bw_rom_file", "res://project.godot", false)],
	]:
		var res: Dictionary = pair[1] as Dictionary
		var err_s := str(res.get("error", ""))
		if bool(res.get("ok", true)) or err_s.is_empty(): return "expected non-empty refusal for %s" % str(pair[0])
		if err_s.contains(CANARY_DIR_NAME) or err_s.contains("/Users/") or err_s.contains("canary"):
			return "privacy violation in %s: '%s'" % [str(pair[0]), err_s]

	var packed: PackedScene = load(ROM_SCREEN_SCENE_PATH) as PackedScene
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var scr: Control = packed.instantiate() as Control; sv.add_child(scr)
	scr.call("open_gate", EMPTY_CACHE_DIR, TEST_CFG_PATH, true, {"reason": "First-time setup."})
	scr.call("select_gba_file", bad_gba_sz); scr.call("select_bw_file", bad_nds_code)
	var imp_btn := scr.find_child("ImportButton", true, false) as Button
	if imp_btn == null or not imp_btn.disabled: sv.free(); return "ImportButton must stay disabled for wrong files"
	var texts: Array[String] = []; _collect_ui_texts(scr, texts)
	for t in texts:
		if t.contains(CANARY_DIR_NAME) or t.contains("/Users/") or t.contains("canary"):
			sv.free(); return "privacy violation: RomScreen UI leaked path in '%s'" % t
	sv.free()

	if not bool(iscr.call("save_rom_sources", bad_gba_sz, bad_nds_code, TEST_CFG_PATH)): return "save_rom_sources failed"
	var loaded: Dictionary = iscr.call("load_saved_rom_sources", TEST_CFG_PATH)
	if str(loaded.get("gba_path", "")) != bad_gba_sz or str(loaded.get("bw_path", "")) != bad_nds_code: return "rom_sources.cfg round-trip mismatch"
	return ""


func _case_zero_on_demand_reads_in_asset_db() -> String:
	var src := FileAccess.get_file_as_string("res://rom/asset_db.gd")
	for forbidden in ["TENTH_SPRING_ROM_GBA", "TENTH_SPRING_ROM_BW", "import_gba_rom", "import_bw_rom", "import_bw_pokemon_sprites", "import_bw_pokemon_icons", "import_all_roms", "res://rom/importer.gd", "_auto_import_", "cfg_sha256", "emerald_tile_map.json", "TileAtlasBuilder", "_build_field_effects_atlas_files"]:
		if src.contains(forbidden): return "AssetDB still contains on-demand token '%s'" % forbidden
	if _script_has_method(RomImporterRef, "import_bw_pokemon_icons") or _script_has_method(RomImporterRef, "import_bw_pokemon_sprites"):
		return "RomImporter still exposes dead on-demand helper import_bw_pokemon_icons/sprites"
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(EMPTY_CACHE_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EMPTY_CACHE_DIR))
	AssetDBRef.clear_memory_cache()
	if AssetDBRef.tile_atlas(EMPTY_CACHE_DIR) != null or AssetDBRef.field_effects_atlas(EMPTY_CACHE_DIR) != null or AssetDBRef.pokemon_box_icon(25, EMPTY_CACHE_DIR, false) != null:
		return "AssetDB returned non-null tile/field_effect/icon on empty cache"
	var sp := AssetDBRef.sprite_front(609, false, "", EMPTY_CACHE_DIR, false)
	if sp == null or not bool(sp.get_meta("is_placeholder", false)): return "AssetDB sprite_front expected placeholder on empty cache"
	var d := DirAccess.open(ProjectSettings.globalize_path(EMPTY_CACHE_DIR))
	if d != null:
		d.list_dir_begin(); var e := d.get_next()
		while e != "":
			if e != "." and e != "..": d.list_dir_end(); return "AssetDB wrote '%s' into empty cache on demand!" % e
			e = d.get_next()
		d.list_dir_end()
	# Stale v12-style field-effects atlas (mismatched cfg_sha256, no tall_grass_rustle) must NEVER trigger on-demand rebuild
	var stale_dir := TEST_ROOT + "/stale_v12_tiles"
	var stale_tiles_abs := ProjectSettings.globalize_path(stale_dir).path_join("tiles")
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(stale_dir))
	DirAccess.make_dir_recursive_absolute(stale_tiles_abs)
	var px := Image.create(32, 32, false, Image.FORMAT_RGBA8); px.fill(Color(0, 0, 0, 0))
	px.save_png(stale_tiles_abs.path_join("emerald_v1.png"))
	px.save_png(stale_tiles_abs.path_join("emerald_field_effects_v1.png"))
	_write_json(stale_tiles_abs.path_join("emerald_v1.json"), {"cfg_sha256": "stale_v12_sha", "tile_px": 32, "rows": []})
	var stale_fe_path := stale_tiles_abs.path_join("emerald_field_effects_v1.json")
	_write_json(stale_fe_path, {"format": "emerald_field_effects_v1", "cfg_sha256": "stale_v12_sha", "effects": {"shadow_medium": {"frames": [[0, 0, 32, 16]], "frame_duration_frames": 8}}})
	var before_txt := FileAccess.get_file_as_string(stale_fe_path)
	AssetDBRef.clear_memory_cache()
	PlayerSpritesRef.clear_cache()
	var stale_fe: Variant = AssetDBRef.field_effects_atlas(stale_dir)
	if not (stale_fe is Dictionary) or PlayerSpritesRef.resolve_tall_grass_rustle_texture(0, stale_dir, false) != null:
		return "stale v12 cache unexpectedly resolved tall_grass_rustle on demand"
	if FileAccess.get_file_as_string(stale_fe_path) != before_txt:
		return "AssetDB mutated stale v12 emerald_field_effects_v1.json on demand!"
	return ""


func _case_rom_screen_layout_and_f137_keyboard() -> String:
	if not ResourceLoader.exists(ROM_SCREEN_SCENE_PATH): return "missing %s" % ROM_SCREEN_SCENE_PATH
	var scr: Control = (load(ROM_SCREEN_SCENE_PATH) as PackedScene).instantiate() as Control
	add_child(scr); scr.call("open_gate", EMPTY_CACHE_DIR, TEST_CFG_PATH, true, {"reason": "First-time setup."})
	var bounds := Rect2(0.0, 0.0, 960.0, 640.0)
	if not Rect2(scr.position, scr.size).is_equal_approx(bounds): scr.free(); return "RomScreen root != 960x640"
	var mp := scr.get_node_or_null("MainPanel") as Control
	var gr := scr.get_node_or_null("MainPanel/GbaRowPanel") as Control
	var br := scr.get_node_or_null("MainPanel/BwRowPanel") as Control
	var pp := scr.get_node_or_null("MainPanel/ProgressPanel") as Control
	var ib := scr.get_node_or_null("MainPanel/ImportButton") as Button
	if mp == null or gr == null or br == null or pp == null or ib == null or not bounds.encloses(mp.get_rect()):
		scr.free(); return "RomScreen layout nodes missing or overflow 960x640"
	var rs: Array[Rect2] = [gr.get_rect(), br.get_rect(), pp.get_rect(), ib.get_rect()]
	for i in range(rs.size()):
		for j in range(i + 1, rs.size()):
			if rs[i].intersects(rs[j]): scr.free(); return "RomScreen panels overlap"
	for bn in mp.find_children("*", "Button", true, false):
		if (bn as Button).focus_mode != Control.FOCUS_NONE:
			var bname := bn.name; scr.free(); return "F137 violation on button %s" % bname

	if int(scr.call("get_selected_index")) != 0: scr.free(); return "initial selected index != 0"
	_send_key(KEY_DOWN)
	if int(scr.call("get_selected_index")) != 1: scr.free(); return "F137 KEY_DOWN expected 1"
	_send_key(KEY_DOWN)
	if int(scr.call("get_selected_index")) != 0: scr.free(); return "F137 KEY_DOWN wrap with Import disabled expected 0"
	_send_key(KEY_UP)
	if int(scr.call("get_selected_index")) != 1: scr.free(); return "F137 KEY_UP wrap expected 1"
	_send_key(KEY_ESCAPE); _send_key(KEY_X)
	if not scr.visible: scr.free(); return "Esc/X must never dismiss RomScreen"

	var hits := {"n": 0}
	scr.call("set_test_ready_for_input", func(): hits["n"] = int(hits["n"]) + 1)
	if ib.disabled: scr.free(); return "set_test_ready_for_input did not enable ImportButton"
	_send_key(KEY_DOWN)
	if int(scr.call("get_selected_index")) != 2: scr.free(); return "F137 KEY_DOWN to enabled ImportButton expected 2"
	_send_key(KEY_ENTER); _send_key(KEY_Z)
	if int(hits["n"]) != 2: scr.free(); return "F137 Enter/Z activation expected 2 hits, got %d" % int(hits["n"])

	for stg in ["empty", "one_chosen", "importing", "wrong_file"]:
		scr.call("apply_preview_state", stg)
		var texts: Array[String] = []; _collect_ui_texts(scr, texts)
		for t in texts:
			if t.contains("/Users/") or t.contains("/home/") or t.contains("C:\\"):
				scr.free(); return "privacy violation in preview '%s': '%s'" % [stg, t]
	scr.free(); return ""


## Every window of the first screens, of Home and over the map against its own words, each asked on a new test of its own. The run with the ROMs asks
## it with the player's letters; every other run asks it with the test's own, so that the way there is walked on every machine (F238).
func _windows_error(cache_dir: String, no_rom: bool) -> String:
	for scr in [HomeRoomTest, FirstScreensTest, MapLabelsTest]:
		var asker: Node = scr.new(); add_child(asker)
		var cut := str(asker.call("real_letters_error", cache_dir, no_rom)); asker.free()
		if not cut.is_empty(): return cut
	return ""

func _case_windows_without_a_rom() -> String:
	return _windows_error(AssetDBRef.DEFAULT_CACHE_DIR, true)


func _case_env_gated_real_unified_import() -> String:
	var iscr := _imp_scr(); var mscr := _main_scr()
	var gba_env := OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	var bw_env := OS.get_environment("TENTH_SPRING_ROM_BW").strip_edges()
	if gba_env.is_empty() or bw_env.is_empty() or not FileAccess.file_exists(gba_env) or not FileAccess.file_exists(bw_env):
		print("SKIPPED real unified ROM import — TENTH_SPRING_ROM_GBA/BW not set"); return ""
	if not _script_has_method(iscr, "import_all_roms"): return "RomImporter missing import_all_roms"
	if str((mscr.call("decide_rom_boot_action", false, false, false, EMPTY_CACHE_DIR, gba_env, bw_env, false) as Dictionary).get("action", "")) != "auto_import_env":
		return "expected auto_import_env when both valid ROM envs set"

	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(REAL_IMPORT_CACHE))
	var ogg_canary := PackedByteArray([0x4F, 0x67, 0x67, 0x53, 0x00, 0x02, 0x38, 0x35, 0x36])
	var ogg_canary_p := ProjectSettings.globalize_path(REAL_IMPORT_CACHE).path_join("audio/cries/856.ogg")
	_write_bytes(ogg_canary_p, ogg_canary)
	var pvals: Array[float] = []
	var t0 := Time.get_ticks_msec()
	var res: Dictionary = iscr.call("import_all_roms", gba_env, bw_env, REAL_IMPORT_CACHE, func(pct: float, _s: String): pvals.append(pct), false)
	var ms := Time.get_ticks_msec() - t0
	if not bool(res.get("ok", false)): return "import_all_roms failed: %s" % str(res.get("error", ""))
	if pvals.size() < 4 or pvals[pvals.size() - 1] < 99.9: return "progress_cb did not reach 100%"
	for i in range(1, pvals.size()):
		if pvals[i] < pvals[i - 1] - 0.01: return "progress went backwards"

	var man_p := ProjectSettings.globalize_path(REAL_IMPORT_CACHE).path_join("rom_import.json")
	if not FileAccess.file_exists(man_p): return "rom_import.json missing"
	var man_txt := FileAccess.get_file_as_string(man_p)
	if man_txt.contains("/Users/") or man_txt.contains(gba_env) or man_txt.contains(bw_env): return "privacy leak in rom_import.json"
	var man: Dictionary = JSON.parse_string(man_txt)
	var cats: Dictionary = man.get("categories", {})
	var mt: Dictionary = cats.get("map_tiles", {}); var fe: Dictionary = cats.get("field_effects", {}); var bu: Dictionary = cats.get("battle_ui", {}); var au: Dictionary = cats.get("audio", {})
	var sp: Dictionary = cats.get("pokemon_sprites", {}); var bi: Dictionary = cats.get("pokemon_box_icons", {})
	if int(man.get("importer_version", 0)) != int(RomImporterRef.IMPORTER_VERSION) or str(mt.get("game_code", "")) != "BPEE" or int(mt.get("count", 0)) < 100 \
		or str(fe.get("game_code", "")) != "BPEE" or int(fe.get("count", 0)) < TileAtlasBuilderRef.EXPECTED_FIELD_EFFECT_FRAMES \
		or str(bu.get("game_code", "")) != "BPEE" or int(bu.get("backgrounds", 0)) != 11 or int(bu.get("hud_assets", 0)) < EmeraldBattleUiRef.EXPECTED_HUD_ASSETS or int(bu.get("font_sheets", 0)) != 2 or int(bu.get("anim_assets", 0)) < EmeraldBattleUiRef.EXPECTED_ANIM_ASSETS or int(bu.get("particles", 0)) < EmeraldBattleUiRef.EXPECTED_PARTICLE_ASSETS \
		or str(au.get("gba_game_code", "")) != "BPEE" or not (str(au.get("bw_game_code", "")) in ["IRBO", "IRAO"]) \
		or int(au.get("bgm_count", 0)) < GbaM4aRendererRef.EXPECTED_BGM_COUNT or int(au.get("sfx_count", 0)) < GbaM4aRendererRef.EXPECTED_SFX_COUNT or int(au.get("cries_count", 0)) < NdsSdatCriesRef.EXPECTED_CRY_COUNT \
		or int(sp.get("count", 0)) != 649 or int(sp.get("files", 0)) != 2596 or int(bi.get("count", 0)) != 649:
		return "rom_import.json counts invalid: %s" % str(cats)
	if not bool(iscr.call("is_cache_complete", REAL_IMPORT_CACHE)): return "real imported cache failed is_cache_complete"

	AssetDBRef.clear_memory_cache()
	var walls := WallTopsTest.real_tiles_error(REAL_IMPORT_CACHE)
	if not walls.is_empty(): return "imported walls and railings: " + walls
	var cut := _windows_error(REAL_IMPORT_CACHE, false)
	if not cut.is_empty(): return "windows with the ROM's own letters: " + cut

	AssetDBRef.clear_memory_cache()
	var atlas: Variant = AssetDBRef.tile_atlas(REAL_IMPORT_CACHE)
	var fe_bundle: Variant = AssetDBRef.field_effects_atlas(REAL_IMPORT_CACHE)
	var fe_tex: Texture2D = (fe_bundle as Dictionary).get("texture", null) if (fe_bundle is Dictionary) else null
	var fe_eff: Dictionary = ((fe_bundle as Dictionary).get("json", {}) as Dictionary).get("effects", {}) if (fe_bundle is Dictionary) else {}
	var tg_frames: Array = (fe_eff.get("tall_grass_rustle", {}) as Dictionary).get("frames", [])
	var tg0 := PlayerSpritesRef.resolve_tall_grass_rustle_texture(0, REAL_IMPORT_CACHE, false)
	var sp_f := AssetDBRef.sprite_front(609, false, "", REAL_IMPORT_CACHE, false)
	var sp_bs := AssetDBRef.sprite_back(609, true, "", REAL_IMPORT_CACHE, false)
	var box25 := AssetDBRef.pokemon_box_icon(25, REAL_IMPORT_CACHE, false)
	var bgm_wb := AssetDBRef.battle_audio_stream("wild_battle", REAL_IMPORT_CACHE, false)
	var sfx_se := AssetDBRef.battle_audio_stream("hit_super_effective", REAL_IMPORT_CACHE, false)
	var cry25 := AssetDBRef.pokemon_cry_stream(25, REAL_IMPORT_CACHE, false) as AudioStreamWAV
	if not (atlas is Dictionary) or fe_tex == null or fe_tex.get_width() != 288 or fe_tex.get_height() != 32 or tg_frames.size() != 5 or tg0 == null or sp_f == null or bool(sp_f.get_meta("is_placeholder", true)) or sp_bs == null or bool(sp_bs.get_meta("is_placeholder", true)) or box25 == null or box25.get_width() != 32 or bgm_wb == null or bgm_wb.loop_mode != AudioStreamWAV.LOOP_FORWARD or sfx_se == null or cry25 == null or cry25.stereo:
		return "AssetDB failed to serve real cached assets"
	if FileAccess.get_file_as_bytes(ogg_canary_p) != ogg_canary:
		return "unified ROM import failed to preserve existing audio/cries/856.ogg"
	print("REAL_UNIFIED_IMPORT_OK elapsed_ms=%d map_tiles=%d field_effects=%d audio_bgm=%d audio_sfx=%d audio_cries=%d sprites=%d(files=%d) box_icons=%d" % [ms, int(mt["count"]), int(fe["count"]), int(au["bgm_count"]), int(au["sfx_count"]), int(au["cries_count"]), int(sp["count"]), int(sp["files"]), int(bi["count"])])
	return ""


func _case_f142_rom_screen_updated_asset_descriptions() -> String:
	if not ResourceLoader.exists(ROM_SCREEN_SCENE_PATH): return "missing %s" % ROM_SCREEN_SCENE_PATH
	var scr: Control = (load(ROM_SCREEN_SCENE_PATH) as PackedScene).instantiate() as Control
	add_child(scr)
	var sub_l := scr.get_node_or_null("MainPanel/SubtitleLabel") as Label
	var gba_l := scr.get_node_or_null("MainPanel/GbaRowPanel/GbaDescLabel") as Label
	var bw_l := scr.get_node_or_null("MainPanel/BwRowPanel/BwDescLabel") as Label
	if sub_l == null or gba_l == null or bw_l == null:
		scr.free(); return "F142(4): missing SubtitleLabel/GbaDescLabel/BwDescLabel"
	var sub_t := sub_l.text.to_lower()
	var gba_t := gba_l.text.to_lower()
	var bw_t := bw_l.text.to_lower()
	for req in ["map", "battle screen", "music", "sound effects"]:
		if not gba_t.contains(req):
			scr.free(); return "F142(4): GbaDescLabel missing '%s': '%s'" % [req, gba_t]
	for req in ["pictures", "box icons", "cries"]:
		if not bw_t.contains(req):
			scr.free(); return "F142(4): BwDescLabel missing '%s': '%s'" % [req, bw_t]
	for req in ["map", "battle screen", "music", "sound effects", "pictures", "box icons", "cries"]:
		if not sub_t.contains(req):
			scr.free(); return "F142(4): SubtitleLabel missing '%s': '%s'" % [req, sub_t]
	for raw_t in [sub_l.text, gba_l.text, bw_l.text]:
		if raw_t.contains("/Users/") or raw_t.contains("/home/") or raw_t.contains("C:\\"):
			scr.free(); return "F142(4): ROM screen leaked path in '%s'" % raw_t
	scr.free()
	return ""


func run_test() -> bool:
	var ok := true
	for row in [
		["no_rom_gate_and_db_isolation", Callable(self, "_case_no_rom_gate_and_db_isolation")],
		["complete_standin_cache_skips_gate", Callable(self, "_case_complete_standin_cache_skips_gate")],
		["wrong_file_refusal_and_privacy", Callable(self, "_case_wrong_file_refusal_and_privacy")],
		["zero_on_demand_reads_in_asset_db", Callable(self, "_case_zero_on_demand_reads_in_asset_db")],
		["rom_screen_layout_and_f137_keyboard", Callable(self, "_case_rom_screen_layout_and_f137_keyboard")],
		["f142_rom_screen_updated_asset_descriptions", Callable(self, "_case_f142_rom_screen_updated_asset_descriptions")],
		["windows_without_a_rom", Callable(self, "_case_windows_without_a_rom")],
		["env_gated_real_unified_import", Callable(self, "_case_env_gated_real_unified_import")],
	]:
		var err := str((row[1] as Callable).call())
		if err != "": push_error("rom_gate_and_import_test [%s]: %s" % [str(row[0]), err]); ok = false
	_cleanup_all()
	return ok
