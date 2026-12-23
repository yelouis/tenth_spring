extends Node

## street_people_test.gd — Street people sprite coverage, uniqueness, error reporting, and ROM atlas integrity (Item 230 / M303, F209)
## Contract: docs/agent_execution_guide.md §3.2, docs/design_art_direction.md §1.

const PeopleSprites := preload("res://world/people_sprites.gd")
const TrainerPictures := preload("res://world/trainer_pictures.gd")
const RomImporter := preload("res://rom/importer.gd")
const AssetDB := preload("res://rom/asset_db.gd")

const TILE_MAP_PATH := "res://config/emerald_tile_map.json"
const DATA_DIRS := [
	"res://data/caricature",
	"res://data/interiors",
	"res://data/quests",
]
const TEST_FAKE_ROM_CACHE := "user://test/street_people_test_fake_rom"
const TEST_ROM_CACHE := "user://test/street_people_test_rom"
const PERSON_ARRAY_KEYS := ["people", "npcs", "stage_npcs", "faction_guards"]


func _fail(msg: String) -> bool:
	push_error("street_people_test: " + msg)
	_cleanup()
	return false


func _rm_tree(path: String) -> void:
	var g := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(g):
		return
	var da := DirAccess.open(g)
	if da == null:
		return
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		if name != "." and name != "..":
			var sub := g.path_join(name)
			if da.current_is_dir():
				_rm_tree(sub)
			else:
				DirAccess.remove_absolute(sub)
		name = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(g)


func _cleanup() -> void:
	PeopleSprites.clear_cache()
	TrainerPictures.clear_cache()
	AssetDB.clear_tile_atlas_cache()
	_rm_tree(TEST_FAKE_ROM_CACHE)
	_rm_tree(TEST_ROM_CACHE)


func _list_json_files(dir_path: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var full := dir_path.path_join(fn)
			if da.current_is_dir():
				_list_json_files(full, out)
			elif fn.ends_with(".json"):
				out.append(full)
		fn = da.get_next()
	da.list_dir_end()


func _scan_value(val: Variant, file_path: String, known: Dictionary, missing: Dictionary, bad_empty_roles: Array[String], seen_sprites: Dictionary, counters: Dictionary, is_person_item: bool = false) -> void:
	if val is Dictionary:
		var d: Dictionary = val
		if d.has("sprite"):
			counters["sprite_fields"] = int(counters["sprite_fields"]) + 1
			var s := str(d.get("sprite", "")).strip_edges().to_lower()
			if s.is_empty():
				var role := str(d.get("role", "")).strip_edges().to_lower()
				var resolved := PeopleSprites.resolve_sprite_key("", role)
				if not (role.is_empty() or role == "talk" or PeopleSprites.ROLE_TO_SPRITE.has(role)) or not known.has(resolved):
					bad_empty_roles.append("%s (role='%s' -> '%s')" % [file_path, role, resolved])
			else:
				seen_sprites[s] = true
				if not known.has(s):
					missing[s] = true
		elif is_person_item:
			counters["empty_people"] = int(counters["empty_people"]) + 1
			var role := str(d.get("role", "")).strip_edges().to_lower()
			var resolved := PeopleSprites.resolve_sprite_key("", role)
			if not (role.is_empty() or role == "talk" or PeopleSprites.ROLE_TO_SPRITE.has(role)) or not known.has(resolved):
				bad_empty_roles.append("%s (id=%s role='%s' -> '%s')" % [file_path, str(d.get("id", d.get("npc_id", ""))), role, resolved])

		for k_v in d.keys():
			var k := str(k_v)
			var child: Variant = d[k_v]
			if k in PERSON_ARRAY_KEYS and child is Array:
				for item in (child as Array):
					_scan_value(item, file_path, known, missing, bad_empty_roles, seen_sprites, counters, true)
			elif k == "npc" and child is Dictionary:
				_scan_value(child, file_path, known, missing, bad_empty_roles, seen_sprites, counters, true)
			else:
				_scan_value(child, file_path, known, missing, bad_empty_roles, seen_sprites, counters, false)
	elif val is Array:
		for item in (val as Array):
			_scan_value(item, file_path, known, missing, bad_empty_roles, seen_sprites, counters, is_person_item)


func _check_data_sprites(ppl_table: Dictionary) -> bool:
	var known := {}
	for k in ppl_table.keys():
		known[str(k)] = true
	for tk in TrainerPictures.trainer_ids().keys():
		known[str(tk)] = true

	var files: Array[String] = []
	for root_dir in DATA_DIRS:
		_list_json_files(root_dir, files)
	files.sort()
	if files.is_empty():
		return _fail("no JSON files found under data directories")

	var missing := {}
	var bad_empty_roles: Array[String] = []
	var seen_sprites := {}
	var counters := {"sprite_fields": 0, "empty_people": 0}
	for fp in files:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(fp))
		if parsed == null:
			return _fail("failed to parse JSON: %s" % fp)
		_scan_value(parsed, fp, known, missing, bad_empty_roles, seen_sprites, counters, false)

	if not missing.is_empty():
		var miss_list: Array[String] = []
		for mk in missing.keys():
			miss_list.append(str(mk))
		miss_list.sort()
		return _fail("unknown street sprite name(s) in data (%d): %s" % [miss_list.size(), ", ".join(miss_list)])

	if not bad_empty_roles.is_empty():
		return _fail("empty sprite with uncovered role: %s" % ", ".join(bad_empty_roles))

	if int(counters["sprite_fields"]) < 300:
		return _fail("expected >= 300 sprite fields in game data, got %d" % int(counters["sprite_fields"]))

	return true


func _check_table_uniqueness(ppl_table: Dictionary) -> bool:
	var by_first_frame := {}
	for k_v in ppl_table.keys():
		var k := str(k_v)
		var spec: Variant = ppl_table[k_v]
		if not (spec is Dictionary):
			return _fail("people_sprites[%s] must be a Dictionary" % k)
		var d: Dictionary = spec
		var offs: Variant = d.get("frame_offsets", [])
		var pal := int(d.get("palette_offset", 0))
		if not (offs is Array) or (offs as Array).size() < 3 or pal <= 0:
			return _fail("people_sprites[%s] needs >= 3 frame_offsets and palette_offset > 0" % k)
		var f0 := int((offs as Array)[0])
		if f0 <= 0:
			return _fail("people_sprites[%s] has invalid first frame offset %d" % [k, f0])
		if not by_first_frame.has(f0):
			by_first_frame[f0] = []
		(by_first_frame[f0] as Array).append(k)

	for f0_v in by_first_frame.keys():
		var names: Array = by_first_frame[f0_v]
		if names.size() > 1:
			names.sort()
			if names != ["boy_1", "child_boy"]:
				return _fail("duplicate first frame %d shared by %s (only boy_1 and child_boy may share)" % [int(f0_v), ", ".join(names)])

	if not ppl_table.has("child_boy") or not ppl_table.has("boy_1"):
		return _fail("people_sprites must define both child_boy and boy_1")
	var cb0 := int(((ppl_table["child_boy"] as Dictionary)["frame_offsets"] as Array)[0])
	var b10 := int(((ppl_table["boy_1"] as Dictionary)["frame_offsets"] as Array)[0])
	if cb0 != b10:
		return _fail("child_boy (%d) and boy_1 (%d) must share the same first frame" % [cb0, b10])

	return true


func _check_unknown_and_fallback(ppl_table: Dictionary) -> bool:
	PeopleSprites.clear_cache()
	var bogus := "unknown_street_person_230"

	# Unknown name must return null in fallback mode and be reported once
	var tex_fb := PeopleSprites.resolve_texture(bogus, "S", "", true)
	if tex_fb != null:
		return _fail("unknown sprite '%s' must draw nothing in fallback mode, got %s" % [bogus, str(tex_fb)])
	var ps_scr: Script = PeopleSprites
	var has_reported_fn := ps_scr.get_script_method_list().any(func(m: Dictionary) -> bool: return str(m.get("name", "")) == "reported_unknown_keys")
	if not has_reported_fn or not (ps_scr.call("reported_unknown_keys") as Dictionary).has(bogus):
		return _fail("unknown sprite '%s' was not recorded as reported" % bogus)
	var direct_fb := PeopleSprites._build_fallback_texture(bogus, "S")
	if direct_fb != null:
		return _fail("_build_fallback_texture('%s') must return null for unknown names" % bogus)

	# Unknown name must ALSO return null when a ROM people atlas exists (no quiet town_woman fallback)
	var fake_tiles := ProjectSettings.globalize_path(TEST_FAKE_ROM_CACHE + "/tiles")
	DirAccess.make_dir_recursive_absolute(fake_tiles)
	var dummy_img := Image.create(128, 64, false, Image.FORMAT_RGBA8)
	dummy_img.fill(Color8(120, 140, 180, 255))
	dummy_img.save_png(fake_tiles.path_join("emerald_people_v1.png"))
	var jf := FileAccess.open(fake_tiles.path_join("emerald_people_v1.json"), FileAccess.WRITE)
	jf.store_string(JSON.stringify({
		"format": "emerald_people_v1",
		"sprite_w": 32,
		"sprite_h": 64,
		"people": {
			"town_woman": {"S": [0, 0, 32, 64], "N": [32, 0, 32, 64], "W": [64, 0, 32, 64], "E": [96, 0, 32, 64]},
		},
	}))
	jf.close()
	AssetDB.clear_tile_atlas_cache()
	var tex_rom := PeopleSprites.resolve_texture(bogus, "S", "", false, TEST_FAKE_ROM_CACHE)
	if tex_rom != null:
		return _fail("unknown sprite '%s' must draw nothing even when ROM atlas has town_woman" % bogus)

	# Every known table name resolves to 32x64 in all 4 facings
	for k_v in ppl_table.keys():
		var k := str(k_v)
		for dir in ["S", "N", "W", "E"]:
			var t := PeopleSprites.resolve_texture(k, dir, "", true)
			if t == null or t.get_width() != 32 or t.get_height() != 64:
				return _fail("known sprite '%s' facing %s failed fallback resolution" % [k, dir])

	# Empty sprite falls back via ROLE_TO_SPRITE / default for the 6 empty-sprite people
	for role in ["warden", "scholar", "talk"]:
		var rt := PeopleSprites.resolve_texture("", "S", role, true)
		if rt == null or rt.get_width() != 32 or rt.get_height() != 64:
			return _fail("empty sprite with role '%s' failed resolution" % role)

	if int(RomImporter.IMPORTER_VERSION) < 16:
		return _fail("RomImporter.IMPORTER_VERSION must be >= 16, got %d" % int(RomImporter.IMPORTER_VERSION))

	return true


func _opaque_pixel_count(img: Image) -> int:
	var n := 0
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.5:
				n += 1
	return n


func _check_rom_atlas(ppl_table: Dictionary) -> bool:
	var rom_env := OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	if rom_env.is_empty():
		print("[SKIP] street_people_test ROM check (TENTH_SPRING_ROM_GBA unset)")
		return true

	AssetDB.clear_tile_atlas_cache()
	PeopleSprites.clear_cache()
	var imp_res: Dictionary = RomImporter.import_gba_rom(rom_env, TEST_ROM_CACHE)
	if not bool(imp_res.get("ok", false)):
		return _fail("ROM import_gba_rom failed: %s" % str(imp_res))

	var atlas_v: Variant = AssetDB.people_sprite_atlas(TEST_ROM_CACHE)
	if not (atlas_v is Dictionary):
		return _fail("AssetDB.people_sprite_atlas returned null after ROM import")
	var ppl_meta: Dictionary = ((atlas_v as Dictionary).get("json", {}) as Dictionary).get("people", {})
	var by_pixels := {}
	var keys := ppl_table.keys()
	keys.sort()
	for k_v in keys:
		var k := str(k_v)
		if not ppl_meta.has(k):
			return _fail("ROM emerald_people_v1 atlas missing '%s'" % k)
		var imgs := {}
		for dir in ["S", "N", "W", "E"]:
			var tex := PeopleSprites.resolve_texture(k, dir, "", false, TEST_ROM_CACHE)
			if tex == null or tex.get_width() != 32 or tex.get_height() != 64:
				return _fail("ROM sprite '%s' facing %s missing or wrong size" % [k, dir])
			var img := tex.get_image()
			if img == null or _opaque_pixel_count(img) == 0:
				return _fail("ROM sprite '%s' facing %s is empty" % [k, dir])
			imgs[dir] = img
		var s_bytes: PackedByteArray = (imgs["S"] as Image).get_data()
		var n_bytes: PackedByteArray = (imgs["N"] as Image).get_data()
		var w_img: Image = imgs["W"]
		var e_img: Image = imgs["E"]
		if s_bytes == n_bytes or s_bytes == w_img.get_data():
			return _fail("ROM sprite '%s' S/N/W frames are not distinct" % k)
		for y in range(64):
			for x in range(32):
				if e_img.get_pixel(31 - x, y) != w_img.get_pixel(x, y):
					return _fail("ROM sprite '%s' E frame is not horizontal mirror of W at (%d,%d)" % [k, x, y])
		var h := Marshalls.raw_to_base64(s_bytes)
		if not by_pixels.has(h):
			by_pixels[h] = []
		(by_pixels[h] as Array).append(k)

	for h_v in by_pixels.keys():
		var grp: Array = by_pixels[h_v]
		if grp.size() > 1:
			grp.sort()
			if grp != ["boy_1", "child_boy"]:
				return _fail("ROM sprites share identical pixels: %s" % ", ".join(grp))

	var bogus_rom := PeopleSprites.resolve_texture("unknown_street_person_230", "S", "", false, TEST_ROM_CACHE)
	if bogus_rom != null:
		return _fail("unknown sprite returned non-null against real ROM atlas")

	print("STREET_PEOPLE_ROM_OK count=%d distinct=%d" % [keys.size(), by_pixels.size()])
	return true


func run_test() -> bool:
	_cleanup()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TILE_MAP_PATH))
	if not (parsed is Dictionary):
		return _fail("failed to parse " + TILE_MAP_PATH)
	var ppl_table: Dictionary = (parsed as Dictionary).get("people_sprites", {})
	if ppl_table.is_empty():
		return _fail("emerald_tile_map.json people_sprites is empty")

	if not _check_data_sprites(ppl_table):
		return false
	if not _check_table_uniqueness(ppl_table):
		return false
	if not _check_unknown_and_fallback(ppl_table):
		return false
	if not _check_rom_atlas(ppl_table):
		return false

	_cleanup()
	print("PASS: street_people_test")
	return true
