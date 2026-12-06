extends Node

## game/tests/tall_grass_rustle_test.gd — Item 132 / Item 137 (Phase 6 Slice P6-2: F87 Emerald Tall-Grass Rustle on Unified v13 Import)
## Contract: docs/implementation_plan_encounters_and_catching.md §4.6, §7 P6-2, §7b, §7e; Decisions 102 & 104

const Gen3TilesScr: GDScript = preload("res://rom/gen3_tiles.gd")
const TileAtlasBuilderScr: GDScript = preload("res://rom/tile_atlas_builder.gd")
const RomImporterScr: GDScript = preload("res://rom/importer.gd")
const AssetDBScr: GDScript = preload("res://rom/asset_db.gd")
const PlayerSpritesScr: GDScript = preload("res://world/player_sprites.gd")
const PlayerWalkerScr: GDScript = preload("res://world/player_walker.gd")
const TileSynth2Scr: GDScript = preload("res://world/tile_synth/tile_synth2.gd")
const MapViewScene := preload("res://world/map_view.tscn")
const InteriorViewScr: GDScript = preload("res://world/interior/interior_view.gd")

const EMERALD_MAP_JSON := "res://config/emerald_tile_map.json"
const CACHE_EMPTY := "user://test/item132_empty"
const CACHE_SYNTH := "user://test/item132_synth"
const CACHE_IMPORT := "user://test/item132_cache"
const TEST_DB_PATH := "user://test/tall_grass_rustle_test.db"
const TEST_TMP_PATH := "user://test/tall_grass_rustle_test.db.tmp"

const EXPECTED_FRAME_OFFSETS: Array[int] = [5211960, 5212088, 5212216, 5212344, 5212472]
const EXPECTED_PALETTE_OFFSET: int = 5208024
const EXPECTED_SEQUENCE: Array[int] = [1, 2, 3, 4, 0]
const EXPECTED_STEP_FRAMES: int = 10
const EXPECTED_TOTAL_FRAMES: int = 50


class MockGbaRom extends RefCounted:
	var _chunks: Dictionary = {}

	func put_bytes(offset: int, data: PackedByteArray) -> void:
		_chunks[offset] = data

	func read_bytes(offset: int, length: int) -> PackedByteArray:
		if _chunks.has(offset):
			var raw: PackedByteArray = _chunks[offset]
			if raw.size() >= length:
				return raw.slice(0, length)
		var empty := PackedByteArray()
		empty.resize(length)
		empty.fill(0)
		return empty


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
	if PlayerSpritesScr.has_method("clear_tall_grass_test_textures"):
		PlayerSpritesScr.call("clear_tall_grass_test_textures")
	PlayerSpritesScr.call("clear_cache")
	AssetDBScr.call("clear_tile_atlas_cache")
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
	_rm_tree(CACHE_EMPTY)
	_rm_tree(CACHE_SYNTH)
	_rm_tree(CACHE_IMPORT)


func _fail(msg: String) -> bool:
	push_error("FAIL tall_grass_rustle_test: " + msg)
	_cleanup()
	return false


func _count_opaque(img: Image, y0: int = 0, y1: int = -1) -> int:
	var h := img.get_height() if y1 < 0 else mini(img.get_height(), y1)
	var n := 0
	for y in range(maxi(0, y0), h):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.05:
				n += 1
	return n


func _make_test_frames() -> Dictionary:
	var out: Dictionary = {}
	for i in range(5):
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var c := Color8(40 + i * 25, 160 + i * 15, 50 + i * 10, 255)
		for y in range(16, 32):
			for x in range(2, 30):
				img.set_pixel(x, y, c)
		out[i] = ImageTexture.create_from_image(img)
	return out


func _build_mock_rom(fe_cfg: Dictionary) -> MockGbaRom:
	var rom := MockGbaRom.new()
	var pal := PackedByteArray()
	pal.resize(32)
	for i in range(16):
		var c16 := 0 if i == 0 else ((3 + i) | ((12 + (i % 16)) << 5) | ((2 + (i % 8)) << 10))
		pal[i * 2] = c16 & 0xFF
		pal[i * 2 + 1] = (c16 >> 8) & 0xFF
	rom.put_bytes(EXPECTED_PALETTE_OFFSET, pal)
	rom.put_bytes(5207992, pal)
	for k in fe_cfg.keys():
		var spec: Dictionary = fe_cfg[k]
		var w := int(spec.get("w", 16))
		var h := int(spec.get("h", 8))
		var offs: Array = spec.get("frame_offsets", [])
		for fi in range(offs.size()):
			var foff := int(offs[fi])
			var byte_len := 128 if (w == 16 and h == 16) else 64
			var buf := PackedByteArray()
			buf.resize(byte_len)
			buf.fill(0)
			var start_b := 64 if byte_len == 128 else 32
			for bi in range(start_b, byte_len):
				var nib := ((fi + 1 + (bi % 7)) % 14) + 1
				buf[bi] = nib | (nib << 4)
			rom.put_bytes(foff, buf)
	return rom


func _case_config_and_rom_extraction() -> String:
	var cfg_v: Variant = JSON.parse_string(FileAccess.get_file_as_string(EMERALD_MAP_JSON))
	if not (cfg_v is Dictionary):
		return "cannot parse emerald_tile_map.json"
	var cfg: Dictionary = cfg_v
	var fe: Dictionary = cfg.get("field_effects", {})
	if not fe.has("tall_grass_rustle"):
		return "emerald_tile_map.json missing field_effects.tall_grass_rustle"
	var spec: Dictionary = fe["tall_grass_rustle"]
	if int(spec.get("w", 0)) != 16 or int(spec.get("h", 0)) != 16:
		return "tall_grass_rustle expected 16x16, got %dx%d" % [int(spec.get("w", 0)), int(spec.get("h", 0))]
	if int(spec.get("palette_offset", 0)) != EXPECTED_PALETTE_OFFSET:
		return "tall_grass_rustle palette_offset expected %d, got %d" % [EXPECTED_PALETTE_OFFSET, int(spec.get("palette_offset", 0))]
	if int(spec.get("frame_duration_frames", 0)) != EXPECTED_STEP_FRAMES:
		return "tall_grass_rustle frame_duration_frames expected %d, got %d" % [EXPECTED_STEP_FRAMES, int(spec.get("frame_duration_frames", 0))]
	var raw_offs: Array = spec.get("frame_offsets", [])
	var got_offs: Array[int] = []
	for v in raw_offs:
		got_offs.append(int(v))
	if got_offs != EXPECTED_FRAME_OFFSETS:
		return "tall_grass_rustle frame_offsets mismatch: got=%s exp=%s" % [str(got_offs), str(EXPECTED_FRAME_OFFSETS)]

	if not Gen3TilesScr.has_method("render_field_effect_16x16_32"):
		return "Gen3Tiles missing render_field_effect_16x16_32"
	if not PlayerSpritesScr.has_method("resolve_tall_grass_rustle_texture"):
		return "PlayerSprites missing resolve_tall_grass_rustle_texture"

	# Decision 102: ROM-free must return null (NO procedural fallback for players!)
	if PlayerSpritesScr.call("resolve_tall_grass_rustle_texture", 0, CACHE_EMPTY, false) != null:
		return "Decision 102 violation: ROM-free resolve_tall_grass_rustle_texture returned non-null fallback"
	if PlayerSpritesScr.call("resolve_tall_grass_rustle_texture", 1, CACHE_EMPTY, true) != null:
		return "Decision 102 violation: force_no_rom resolve_tall_grass_rustle_texture returned non-null"

	# Synthetic mock ROM check (runs in ROM-free CI as well as locally): exact 288x32 packing & 5-frame decode
	var mock_rom := _build_mock_rom(fe)
	var synth_tiles_dir := ProjectSettings.globalize_path(CACHE_SYNTH).path_join("tiles")
	DirAccess.make_dir_recursive_absolute(synth_tiles_dir)
	var synth_res: Dictionary = TileAtlasBuilderScr.call("_build_field_effects_atlas_files", mock_rom, cfg, synth_tiles_dir, "synth_sha")
	if not bool(synth_res.get("ok", false)):
		return "synthetic _build_field_effects_atlas_files failed: %s" % str(synth_res)
	var imp_ver := int(RomImporterScr.get_script_constant_map().get("IMPORTER_VERSION", 0))
	if imp_ver < 13:
		return "RomImporter.IMPORTER_VERSION expected >= 13 for unified tall_grass_rustle import, got %d" % imp_ver
	var tab_consts: Dictionary = TileAtlasBuilderScr.get_script_constant_map()
	if int(tab_consts.get("EXPECTED_FIELD_EFFECT_FRAMES", 0)) != 9:
		return "TileAtlasBuilder.EXPECTED_FIELD_EFFECT_FRAMES expected 9, got %d" % int(tab_consts.get("EXPECTED_FIELD_EFFECT_FRAMES", 0))
	if int(synth_res.get("written", 0)) != 9:
		return "synthetic _build_field_effects_atlas_files written expected 9 (3 dust + 1 shadow + 5 rustle), got %d" % int(synth_res.get("written", 0))
	var synth_png := Image.load_from_file(str(synth_res.get("png", "")))
	if synth_png == null or synth_png.get_width() != 288 or synth_png.get_height() != 32:
		return "synthetic field effects atlas expected 288x32, got %s" % (str(synth_png.get_size()) if synth_png != null else "null")
	var synth_meta_v: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(synth_res.get("json", ""))))
	if not (synth_meta_v is Dictionary):
		return "synthetic field effects json invalid"
	var synth_eff: Dictionary = (synth_meta_v as Dictionary).get("effects", {})
	var tg_meta: Dictionary = synth_eff.get("tall_grass_rustle", {})
	var tg_frames: Array = tg_meta.get("frames", [])
	if tg_frames.size() != 5 or int(tg_meta.get("frame_duration_frames", 0)) != 10:
		return "synthetic tall_grass_rustle metadata mismatch: %s" % str(tg_meta)
	for i in range(5):
		var exp_rect := [128 + i * 32, 0, 32, 32]
		var got_r: Array = tg_frames[i]
		if got_r.size() != 4 or int(got_r[0]) != exp_rect[0] or int(got_r[1]) != exp_rect[1] or int(got_r[2]) != exp_rect[2] or int(got_r[3]) != exp_rect[3]:
			return "synthetic frame %d rect mismatch: got=%s exp=%s" % [i, str(got_r), str(exp_rect)]
		var sub := synth_png.get_region(Rect2i(exp_rect[0], exp_rect[1], 32, 32))
		if _count_opaque(sub, 16, 32) <= 0 or _count_opaque(sub, 0, 16) != 0:
			return "synthetic frame %d pixel layout invalid (top=%d bottom=%d)" % [i, _count_opaque(sub, 0, 16), _count_opaque(sub, 16, 32)]

	# Real BPEE ROM extraction check into isolated user://test/item132_cache (NEVER touches user://rom_cache/)
	var rom_env := OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	if rom_env.is_empty() or not FileAccess.file_exists(rom_env):
		print("[SKIP] tall_grass_rustle_test real-ROM extraction check (TENTH_SPRING_ROM_GBA unset)")
		return ""
	var bw_env := OS.get_environment("TENTH_SPRING_ROM_BW").strip_edges()
	var used_unified := false
	if not bw_env.is_empty() and FileAccess.file_exists(bw_env):
		var u_imp: Dictionary = RomImporterScr.call("import_all_roms", rom_env, bw_env, CACHE_IMPORT, Callable(), true)
		if not bool(u_imp.get("ok", false)):
			return "import_all_roms into %s failed: %s" % [CACHE_IMPORT, str(u_imp.get("error", ""))]
		if int(u_imp.get("field_effects_written", 0)) != 9:
			return "import_all_roms field_effects_written expected 9, got %d" % int(u_imp.get("field_effects_written", 0))
		var man_v: Variant = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(CACHE_IMPORT).path_join("rom_import.json")))
		if not (man_v is Dictionary):
			return "unified import missing readable rom_import.json"
		var man: Dictionary = man_v
		var fe_cat: Dictionary = (man.get("categories", {}) as Dictionary).get("field_effects", {})
		if int(man.get("importer_version", 0)) != imp_ver or int(fe_cat.get("count", 0)) != 9:
			return "rom_import.json expected v%d and field_effects.count=9, got v=%d fe=%s" % [imp_ver, int(man.get("importer_version", 0)), str(fe_cat)]
		if not bool(RomImporterScr.call("is_cache_complete", CACHE_IMPORT)):
			return "unified v13 cache failed is_cache_complete"
		used_unified = true
	else:
		var imp: Dictionary = RomImporterScr.call("import_gba_rom", rom_env, CACHE_IMPORT, true)
		if not bool(imp.get("ok", false)):
			return "import_gba_rom into %s failed: %s" % [CACHE_IMPORT, str(imp)]
		if int(imp.get("field_effects_written", 0)) != 9:
			return "import_gba_rom field_effects_written expected 9, got %d" % int(imp.get("field_effects_written", 0))
	AssetDBScr.call("clear_tile_atlas_cache")
	PlayerSpritesScr.call("clear_cache")
	var fe_bundle: Variant = AssetDBScr.call("field_effects_atlas", CACHE_IMPORT)
	if not (fe_bundle is Dictionary):
		return "AssetDB.field_effects_atlas(%s) returned null" % CACHE_IMPORT
	var fe_tex: Texture2D = (fe_bundle as Dictionary).get("texture", null)
	if fe_tex == null or fe_tex.get_width() != 288 or fe_tex.get_height() != 32:
		return "ROM emerald_field_effects_v1.png expected 288x32, got %s" % (str(fe_tex.get_size()) if fe_tex != null else "null")
	var rom_hashes: Dictionary = {}
	for i in range(5):
		var t: Texture2D = PlayerSpritesScr.call("resolve_tall_grass_rustle_texture", i, CACHE_IMPORT, false)
		if t == null:
			return "ROM resolve_tall_grass_rustle_texture(%d) returned null" % i
		var im := t.get_image()
		if im == null or im.get_width() != 32 or im.get_height() != 32:
			return "ROM tall_grass_rustle frame %d expected 32x32" % i
		var op := _count_opaque(im)
		if op <= 0 or op >= 1024:
			return "ROM tall_grass_rustle frame %d expected 0 < opaque < 1024, got %d" % [i, op]
		rom_hashes[im.get_data().hex_encode().sha256_text()] = true
		if i == 0:
			var lower_op := _count_opaque(im, 16, 32)
			if lower_op <= 0:
				return "ROM resting frame 0 has no grass blade pixels in lower half"
	if rom_hashes.size() < 2:
		return "ROM tall_grass_rustle frames 0..4 are all identical"
	# force_no_rom=true must STILL return null even when ROM cache exists (Decision 102)
	if PlayerSpritesScr.call("resolve_tall_grass_rustle_texture", 0, CACHE_IMPORT, true) != null:
		return "Decision 102 violation: force_no_rom=true returned texture from cache"
	# Confirm existing shadow & dust in same atlas remain valid 32x16
	var sh_im := (PlayerSpritesScr.call("resolve_shadow_texture", false, CACHE_IMPORT) as Texture2D).get_image()
	if sh_im.get_width() != 32 or sh_im.get_height() != 16 or _count_opaque(sh_im) < 40:
		return "ROM shadow_medium regressed in packed 288x32 atlas"
	for df in range(3):
		var d_im := (PlayerSpritesScr.call("resolve_dust_texture", df, false, CACHE_IMPORT) as Texture2D).get_image()
		if d_im.get_width() != 32 or d_im.get_height() != 16 or _count_opaque(d_im) < 12:
			return "ROM ground_impact_dust frame %d regressed in packed 288x32 atlas" % df
	print("[TALL GRASS ROM OK] 5 frames (288x32 atlas), %d distinct hashes, shadow+dust intact, field_effects=9, mode=%s" % [rom_hashes.size(), "unified_v13" if used_unified else "gba_only"])
	return ""


func _case_timing_and_sequence() -> String:
	if not PlayerWalkerScr.has_method("tall_grass_rustle_duration"):
		return "PlayerWalker missing tall_grass_rustle_duration"
	var cmap: Dictionary = PlayerWalkerScr.get_script_constant_map()
	var seq: Array = cmap.get("TALL_GRASS_FRAME_SEQUENCE", [])
	var seq_i: Array[int] = []
	for v in seq:
		seq_i.append(int(v))
	if seq_i != EXPECTED_SEQUENCE:
		return "TALL_GRASS_FRAME_SEQUENCE mismatch: got=%s exp=%s" % [str(seq_i), str(EXPECTED_SEQUENCE)]
	if int(cmap.get("TALL_GRASS_FRAME_DURATION_FRAMES", 0)) != EXPECTED_STEP_FRAMES or int(cmap.get("TALL_GRASS_TOTAL_FRAMES", 0)) != EXPECTED_TOTAL_FRAMES:
		return "TALL_GRASS timing constants mismatch"
	if not is_equal_approx(float(PlayerWalkerScr.call("tall_grass_rustle_duration")), 50.0 / 60.0):
		return "tall_grass_rustle_duration expected 50/60"

	var test_tex := _make_test_frames()
	PlayerSpritesScr.call("set_tall_grass_test_textures", test_tex)

	var w: Node2D = PlayerWalkerScr.new()
	add_child(w)
	w.call("set_force_no_rom", true)
	w.call("set_tile_class_provider", func(tile: Vector2i) -> int:
		return TileSynth2Scr.TILE_TALL_GRASS if tile.x >= 11 else TileSynth2Scr.TILE_GRASS
	)
	w.call("set_step_evaluator", func(from_t: Vector2i, dir: Vector2i) -> Dictionary:
		var nxt := from_t + dir
		var cls := TileSynth2Scr.TILE_TALL_GRASS if nxt.x >= 11 else TileSynth2Scr.TILE_GRASS
		return {"action": "step", "to": nxt, "to_class": cls}
	)
	w.call("place_at", Vector2i(10, 10), "E")
	if bool(w.call("is_tall_grass_overlay_visible")) or bool(w.call("is_tall_grass_rustling")) or int(w.call("current_tall_grass_frame")) != -1:
		w.queue_free()
		return "non-grass start tile should have no grass overlay"

	# Start walking E onto tall grass (11,10) at t=0
	w.call("step_simulation", 0.0, Vector2i(1, 0), false)
	if not bool(w.call("is_tall_grass_overlay_visible")) or not bool(w.call("is_tall_grass_rustling")) or int(w.call("current_tall_grass_frame")) != 1:
		w.queue_free()
		return "tick 0 entering tall grass expected visible=true rustling=true frame=1, got vis=%s rust=%s f=%d" % [
			str(w.call("is_tall_grass_overlay_visible")), str(w.call("is_tall_grass_rustling")), int(w.call("current_tall_grass_frame"))
		]
	var ov: Sprite2D = w.call("get_tall_grass_overlay")
	if ov == null or ov.texture != test_tex[1]:
		w.queue_free()
		return "tick 0 overlay texture mismatch for frame 1"

	for tick in range(1, 56):
		w.call("step_simulation", 1.0 / 60.0, Vector2i.ZERO, false)
		var exp_rustling := tick < 50
		var exp_frame: int = EXPECTED_SEQUENCE[mini(int(tick / 10), 4)] if exp_rustling else 0
		var got_rustling := bool(w.call("is_tall_grass_rustling"))
		var got_frame := int(w.call("current_tall_grass_frame"))
		var got_vis := bool(w.call("is_tall_grass_overlay_visible"))
		if not got_vis or got_rustling != exp_rustling or got_frame != exp_frame:
			w.queue_free()
			return "tick %d expected vis=true rust=%s f=%d, got vis=%s rust=%s f=%d" % [
				tick, str(exp_rustling), exp_frame, str(got_vis), str(got_rustling), got_frame
			]
		if ov.texture != test_tex[exp_frame]:
			w.queue_free()
			return "tick %d overlay texture mismatch for frame %d" % [tick, exp_frame]

	w.queue_free()
	PlayerSpritesScr.call("clear_tall_grass_test_textures")
	return ""


func _case_zorder_rect_and_ysort() -> String:
	var w: Node2D = PlayerWalkerScr.new()
	add_child(w)
	w.call("set_force_no_rom", true)
	w.call("set_render_origin_tile", Vector2i(96, 32))
	w.call("set_tile_class_provider", func(tile: Vector2i) -> int:
		return TileSynth2Scr.TILE_TALL_GRASS if (tile == Vector2i(106, 54) or tile == Vector2i(11, 10)) else TileSynth2Scr.TILE_GRASS
	)
	w.call("set_step_evaluator", func(from_t: Vector2i, dir: Vector2i) -> Dictionary:
		var nxt := from_t + dir
		var cls := TileSynth2Scr.TILE_TALL_GRASS if (nxt == Vector2i(106, 54) or nxt == Vector2i(11, 10)) else TileSynth2Scr.TILE_GRASS
		return {"action": "step", "to": nxt, "to_class": cls}
	)
	w.call("place_at", Vector2i(106, 54), "S")
	var ov: Sprite2D = w.call("get_tall_grass_overlay")
	var ps: Sprite2D = w.call("get_player_sprite")
	if ov == null or ps == null:
		w.queue_free()
		return "missing TallGrassOverlay or PlayerSprite node"
	if ov.z_index <= ps.z_index or ov.z_index <= w.z_index:
		w.queue_free()
		return "overlay z_index (%d) must be strictly > player sprite z_index (%d) and walker z_index (%d)" % [ov.z_index, ps.z_index, w.z_index]
	if ov.centered or ov.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		w.queue_free()
		return "overlay must be centered=false and TEXTURE_FILTER_NEAREST"

	# Hand-worked V-Rect: tile (106,54), origin (96,32) -> foot (320,736), player (320,672,32,64), overlay (320,704,32,32)
	var got_rect: Rect2 = w.call("get_tall_grass_overlay_render_rect")
	var exp_rect := Rect2(320.0, 704.0, 32.0, 32.0)
	if not got_rect.is_equal_approx(exp_rect):
		w.queue_free()
		return "overlay render rect mismatch: got=%s exp=%s" % [str(got_rect), str(exp_rect)]
	var player_top_y: float = w.position.y + ps.offset.y
	if not is_equal_approx(player_top_y, 672.0) or not is_equal_approx(got_rect.position.y - player_top_y, 32.0):
		w.queue_free()
		return "overlay must cover lower 32px only (upper 32px torso/head above): player_top=%.1f ov_top=%.1f" % [player_top_y, got_rect.position.y]

	# Floating-origin recenter to (100,40) -> overlay rect shifts pixel-exact to (192,448,32,32)
	w.call("set_render_origin_tile", Vector2i(100, 40))
	var got_rect2: Rect2 = w.call("get_tall_grass_overlay_render_rect")
	if not got_rect2.is_equal_approx(Rect2(192.0, 448.0, 32.0, 32.0)):
		w.queue_free()
		return "overlay render rect drifted after set_render_origin_tile: got=%s" % str(got_rect2)

	# North entry into tall grass (11,11) -> (11,10): behind player face mid-step, in front on arrival
	w.call("set_render_origin_tile", Vector2i.ZERO)
	w.call("place_at", Vector2i(11, 11), "N")
	w.call("step_simulation", 4.0 / 60.0, Vector2i(0, -1), false)
	if not bool(w.call("is_tall_grass_overlay_visible")):
		w.queue_free()
		return "North entry into tall grass should activate rustle"
	if ov.z_index > ps.z_index or (ov.z_index == ps.z_index and ov.get_index() > ps.get_index()):
		w.queue_free()
		return "North entry mid-step must keep overlay behind player face (ov.z=%d idx=%d, ps.z=%d idx=%d)" % [ov.z_index, ov.get_index(), ps.z_index, ps.get_index()]
	w.call("step_simulation", 13.0 / 60.0, Vector2i.ZERO, false) # arrived on (11,10)
	if (w.get("grid_pos") as Vector2i) != Vector2i(11, 10) or ov.z_index <= ps.z_index:
		w.queue_free()
		return "North entry arrival expected pos=(11,10) and ov.z_index > ps.z_index; got pos=%s ov.z=%d" % [str(w.get("grid_pos")), ov.z_index]

	# South exit while still rustling -> trailing sprite behind player head, current overlay immediately hidden
	w.call("step_simulation", 8.0 / 60.0, Vector2i(0, 1), false) # turn S
	w.call("step_simulation", 4.0 / 60.0, Vector2i(0, 1), false) # step S onto non-grass (11,11)
	if bool(w.call("is_tall_grass_overlay_visible")):
		w.queue_free()
		return "South exit onto non-grass must clear leg-hiding overlay immediately"
	var trails: Array = w.call("get_trailing_rustle_sprites")
	if trails.size() != 1:
		w.queue_free()
		return "South exit from mid-rustle grass expected 1 trailing rustle, got %d" % trails.size()
	var tr: Sprite2D = trails[0]
	if tr.z_index > ps.z_index or (tr.z_index == ps.z_index and tr.get_index() > ps.get_index()):
		w.queue_free()
		return "South exit trailing rustle must sort behind player head (tr.z=%d idx=%d, ps.z=%d idx=%d)" % [tr.z_index, tr.get_index(), ps.z_index, ps.get_index()]

	w.queue_free()
	return ""


func _case_spawn_in_grass_and_ledge_hop() -> String:
	var w: Node2D = PlayerWalkerScr.new()
	add_child(w)
	w.call("set_force_no_rom", true)
	w.call("set_tile_class_provider", func(tile: Vector2i) -> int:
		return TileSynth2Scr.TILE_TALL_GRASS if (tile == Vector2i(11, 10) or tile == Vector2i(10, 17)) else TileSynth2Scr.TILE_GRASS
	)
	w.call("set_step_evaluator", func(from_t: Vector2i, dir: Vector2i) -> Dictionary:
		var nxt := from_t + dir
		if nxt == Vector2i(10, 16) and dir == Vector2i(0, 1):
			return {"action": "ledge", "over": nxt, "to": Vector2i(10, 17), "landing_class": TileSynth2Scr.TILE_TALL_GRASS}
		return {"action": "step", "to": nxt, "to_class": TileSynth2Scr.TILE_GRASS}
	)

	# Spawn directly on tall grass -> immediate resting frame 0, no burst
	w.call("place_at", Vector2i(11, 10), "S")
	if not bool(w.call("is_tall_grass_overlay_visible")) or bool(w.call("is_tall_grass_rustling")) or int(w.call("current_tall_grass_frame")) != 0:
		w.queue_free()
		return "spawn on tall grass expected visible=true rustling=false frame=0, got vis=%s rust=%s f=%d" % [
			str(w.call("is_tall_grass_overlay_visible")), str(w.call("is_tall_grass_rustling")), int(w.call("current_tall_grass_frame"))
		]
	w.call("step_simulation", 20.0 / 60.0, Vector2i.ZERO, false)
	if bool(w.call("is_tall_grass_rustling")) or int(w.call("current_tall_grass_frame")) != 0:
		w.queue_free()
		return "spawn on tall grass should stay resting on frame 0 without bursting"

	# Ledge hop landing on tall grass -> hidden while airborne, rustles on landing with zero dust
	w.call("place_at", Vector2i(10, 15), "S")
	w.call("step_simulation", 15.0 / 60.0, Vector2i(0, 1), false)
	if bool(w.call("is_tall_grass_overlay_visible")):
		w.queue_free()
		return "ledge hop mid-air must not show tall grass overlay"
	w.call("step_simulation", 18.0 / 60.0, Vector2i.ZERO, false) # total 33/60 -> landed on (10,17)
	if (w.get("grid_pos") as Vector2i) != Vector2i(10, 17) or bool(w.call("is_dust_visible")) or not bool(w.call("is_tall_grass_overlay_visible")) or not bool(w.call("is_tall_grass_rustling")) or int(w.call("current_tall_grass_frame")) != 1:
		w.queue_free()
		return "ledge landing on tall grass expected pos=(10,17) dust=false vis=true rust=true f=1; got pos=%s dust=%s vis=%s rust=%s f=%d" % [
			str(w.get("grid_pos")), str(w.call("is_dust_visible")), str(w.call("is_tall_grass_overlay_visible")), str(w.call("is_tall_grass_rustling")), int(w.call("current_tall_grass_frame"))
		]

	w.queue_free()
	return ""


func _case_non_grass_silence_and_zero_node_leaks() -> String:
	var w: Node2D = PlayerWalkerScr.new()
	add_child(w)
	w.call("set_force_no_rom", true)
	var grass_x_min := 20
	var grass_x_max := 29
	w.call("set_tile_class_provider", func(tile: Vector2i) -> int:
		if tile.x >= grass_x_min and tile.x <= grass_x_max:
			return TileSynth2Scr.TILE_TALL_GRASS
		match tile.x % 4:
			0: return TileSynth2Scr.TILE_GRASS
			1: return TileSynth2Scr.TILE_PATH
			2: return TileSynth2Scr.TILE_ROAD
			_: return TileSynth2Scr.TILE_PLAZA
	)
	w.call("set_step_evaluator", func(from_t: Vector2i, dir: Vector2i) -> Dictionary:
		var nxt := from_t + dir
		var cls := TileSynth2Scr.TILE_TALL_GRASS if (nxt.x >= grass_x_min and nxt.x <= grass_x_max) else TileSynth2Scr.TILE_PATH
		return {"action": "step", "to": nxt, "to_class": cls}
	)
	var base_children := w.get_child_count()
	if base_children != 4:
		w.queue_free()
		return "expected 4 baseline children on PlayerWalker (shadow, sprite, dust, tall_grass), got %d" % base_children

	# 1. Non-grass silence across 10 steps
	w.call("place_at", Vector2i(0, 5), "E")
	for _i in range(10):
		w.call("step_simulation", 16.0 / 60.0, Vector2i(1, 0), false)
		if bool(w.call("is_tall_grass_overlay_visible")) or int(w.call("current_tall_grass_frame")) != -1 or int(w.call("get_trailing_rustle_count")) != 0:
			w.queue_free()
			return "non-grass tiles triggered tall-grass overlay or trailing rustle"

	# 2. 60+ tile crossings (walk + fast run + back-and-forth onto rustling tiles) -> zero leaked nodes
	w.call("place_at", Vector2i(19, 5), "E")
	var crossings := 0
	for lap in range(4):
		var running := (lap % 2 == 1)
		var step_dt := (8.0 / 60.0) if running else (16.0 / 60.0)
		var guard := 0
		while (w.get("grid_pos") as Vector2i).x < 30 and guard < 40:
			w.call("step_simulation", step_dt, Vector2i(1, 0), running)
			guard += 1
			crossings += 1
		w.call("step_simulation", step_dt, Vector2i.ZERO, false)
		guard = 0
		while (w.get("grid_pos") as Vector2i).x > 19 and guard < 40:
			w.call("step_simulation", step_dt, Vector2i(-1, 0), running)
			guard += 1
			crossings += 1
		w.call("step_simulation", step_dt, Vector2i.ZERO, false)
	if crossings < 60 or (w.get("grid_pos") as Vector2i).x > 19:
		w.queue_free()
		return "expected >= 60 crossings ending on non-grass x<=19, got crossings=%d pos=%s" % [crossings, str(w.get("grid_pos"))]

	# Step onto non-grass (19,5) and let all trailing rustles settle (60/60s > 50/60s)
	w.call("step_simulation", 60.0 / 60.0, Vector2i.ZERO, false)
	if bool(w.call("is_tall_grass_overlay_visible")) or int(w.call("current_tall_grass_frame")) != -1:
		w.queue_free()
		return "after exiting tall grass, overlay stayed active"
	if int(w.call("get_trailing_rustle_count")) != 0:
		w.queue_free()
		return "trailing rustles leaked after settle: %d" % int(w.call("get_trailing_rustle_count"))
	if w.get_child_count() != base_children:
		w.queue_free()
		return "node leak detected on PlayerWalker after %d crossings: children=%d baseline=%d" % [crossings, w.get_child_count(), base_children]

	w.queue_free()
	return ""


func _make_key_event(keycode: Key, pressed: bool = true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	ev.echo = false
	return ev


func _case_live_mapview_and_auto_run_persistence() -> String:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return "DB.assert_test_safe failed"
	DB.init_db()
	var NbProgress: GDScript = load("res://world/neighbourhood_progress.gd")
	NbProgress.call("ensure_camp", DB, "city:washington-dc")
	var now := int(Time.get_unix_time_from_system())
	for aid in ["hood:washington-dc:national-mall", "hood:washington-dc:dupont-circle"]:
		DB.upsert_neighbourhood_state(aid, "city:washington-dc", 2, "pick", now)

	var mv := MapViewScene.instantiate()
	var use_rom := FileAccess.file_exists(ProjectSettings.globalize_path(CACHE_IMPORT).path_join("tiles/emerald_field_effects_v1.png"))
	if use_rom and mv.has_method("set_tile_cache_dir"):
		mv.call("set_tile_cache_dir", CACHE_IMPORT)
		mv.set_force_no_rom(false)
	else:
		mv.set_force_no_rom(true)
	add_child(mv)
	if not mv.load_place("city:washington-dc", false):
		mv.queue_free()
		return "MapView.load_place(city:washington-dc) failed"

	# 1. National Mall (105,54) '.' -> step E into (106,54) ',' tall grass
	if not mv.enable_walk_mode("hood:washington-dc:national-mall", Vector2i(105, 54), "E"):
		mv.queue_free()
		return "enable_walk_mode on national-mall failed"
	var pw: Node2D = mv.get_player_walker()
	if pw == null:
		mv.queue_free()
		return "MapView PlayerWalker null"
	pw.set("live_input_enabled", false)
	pw.set_process(false)
	if bool(pw.call("is_tall_grass_overlay_visible")):
		mv.queue_free()
		return "national-mall (105,54) '.' should not trigger tall grass overlay"

	# Verify layer z_index hierarchy in live MapView
	var sbase: Node2D = mv.get_node_or_null("StampBaseLayer") as Node2D
	var sover: Node2D = mv.get_node_or_null("StampOverhangLayer") as Node2D
	var ttop: TileMapLayer = mv.get_node_or_null("TreeTopCleared") as TileMapLayer
	if sbase == null or sover == null or ttop == null or sbase.z_index != 1 or ttop.z_index != 2 or sover.z_index != 10:
		mv.queue_free()
		return "MapView layer z_index hierarchy unexpected"
	if ttop.get_index() <= sbase.get_index():
		mv.queue_free()
		return "TreeTopCleared must follow StampBaseLayer in scene tree so canopies draw above grass overlay"

	# Step E into (106,54) tall grass
	pw.call("step_simulation", 4.0 / 60.0, Vector2i(1, 0), false)
	if not bool(pw.call("is_tall_grass_overlay_visible")) or not bool(pw.call("is_tall_grass_rustling")) or int(pw.call("current_tall_grass_frame")) != 1:
		mv.queue_free()
		return "stepping into national-mall (106,54) tall grass failed to trigger frame 1 rustle"
	var ov: Sprite2D = pw.call("get_tall_grass_overlay")
	var ps: Sprite2D = pw.call("get_player_sprite")
	if ov.z_index <= ps.z_index:
		mv.queue_free()
		return "live MapView overlay z_index (%d) not > player sprite z_index (%d)" % [ov.z_index, ps.z_index]
	if use_rom and ov.texture == null:
		mv.queue_free()
		return "live MapView with ROM cache expected non-null Emerald tall-grass texture"

	# Spawn directly on tall grass (108,54) -> immediate frame 0, no burst
	mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(108, 54), "S", false)
	if not bool(pw.call("is_tall_grass_overlay_visible")) or bool(pw.call("is_tall_grass_rustling")) or int(pw.call("current_tall_grass_frame")) != 0:
		mv.queue_free()
		return "place_player_in_area onto tall grass (108,54) expected immediate frame 0 idle leg-hiding"

	# Second DC park spot: Dupont Circle (10,53) -> step E twice into tall grass
	mv.place_player_in_area("hood:washington-dc:dupont-circle", Vector2i(10, 53), "E", false)
	pw.call("step_simulation", 16.0 / 60.0, Vector2i(1, 0), false)
	pw.call("step_simulation", 8.0 / 60.0, Vector2i(1, 0), false)
	if not bool(pw.call("is_tall_grass_overlay_visible")) or int(pw.call("get_trailing_rustle_count")) < 1:
		mv.queue_free()
		return "Dupont Circle multi-tile tall-grass walk expected active overlay + trailing rustle"

	# F137 real-input KEY_R auto-run toggle + DB persistence across MapView reload & InteriorView
	if bool(pw.get("auto_run")):
		mv.queue_free()
		return "MapView default auto_run expected false"
	pw.set("live_input_enabled", true)
	pw._unhandled_input(_make_key_event(KEY_R, true))
	if not bool(pw.get("auto_run")):
		mv.queue_free()
		return "KEY_R did not toggle PlayerWalker.auto_run to true"
	if int(DB.get_battle_settings().get("auto_run", 0)) != 1:
		mv.queue_free()
		return "KEY_R toggle did not persist auto_run=1 in DB"
	mv.queue_free()

	# Fresh MapView reloads auto_run == true from DB
	var mv2 := MapViewScene.instantiate()
	mv2.set_force_no_rom(true)
	add_child(mv2)
	mv2.load_place("city:washington-dc", false)
	mv2.enable_walk_mode("camp:washington-dc", Vector2i(31, 26), "S")
	var pw2: Node2D = mv2.get_player_walker()
	if pw2 == null or not bool(pw2.get("auto_run")):
		mv2.queue_free()
		return "Fresh MapView did not load auto_run=true from DB"
	# InteriorView also loads auto_run == true and toggles back to false via KEY_R
	var iv: Node2D = InteriorViewScr.new()
	add_child(iv)
	if bool(iv.call("load_interior", "dc:dc-brownstone-w", 0, AssetDBScr.DEFAULT_CACHE_DIR, true)):
		iv.call("enable_walking", Vector2i(-1, -1), "N", {}, null, DB)
		var iw: Node2D = iv.call("get_player_walker")
		if iw == null or not bool(iw.get("auto_run")):
			iv.queue_free()
			mv2.queue_free()
			return "InteriorView did not load auto_run=true from DB"
		iw._unhandled_input(_make_key_event(KEY_R, true))
		if bool(iw.get("auto_run")) or int(DB.get_battle_settings().get("auto_run", 1)) != 0:
			iv.queue_free()
			mv2.queue_free()
			return "InteriorView KEY_R toggle did not persist auto_run=0 to DB"
	iv.queue_free()
	mv2.queue_free()
	return ""


func run_test() -> bool:
	_cleanup()
	var cases := [
		["config_and_rom_extraction", Callable(self, "_case_config_and_rom_extraction")],
		["timing_and_sequence", Callable(self, "_case_timing_and_sequence")],
		["zorder_rect_and_ysort", Callable(self, "_case_zorder_rect_and_ysort")],
		["spawn_in_grass_and_ledge_hop", Callable(self, "_case_spawn_in_grass_and_ledge_hop")],
		["non_grass_silence_and_zero_node_leaks", Callable(self, "_case_non_grass_silence_and_zero_node_leaks")],
		["live_mapview_and_auto_run_persistence", Callable(self, "_case_live_mapview_and_auto_run_persistence")],
	]
	for entry in cases:
		var cname: String = str(entry[0])
		var err: String = str((entry[1] as Callable).call())
		if not err.is_empty():
			return _fail("[%s] %s" % [cname, err])
	print("[TALL GRASS RUSTLE OK] 6/6 cases passed (ROM/no-fallback, [1,2,3,4,0]@10f=50f, z-order/rect/ysort, spawn/ledge, 60+ crossings 0 leaks, MapView+InteriorView auto_run)")
	_cleanup()
	return true
