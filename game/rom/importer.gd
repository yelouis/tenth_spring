class_name RomImporter
extends RefCounted

## Phase 2 Production Importer Orchestrator & §7 Validation Suite (Item 45).
## Contract: docs/design_rom_asset_pipeline.md §3, §6–7 & docs/implementation_plan_rom_importer.md §2–4, §6.

const NdsFsRef := preload("res://rom/nds_fs.gd")
const NarcArchiveRef := preload("res://rom/narc.gd")
const NitroLzRef := preload("res://rom/lz.gd")
const NitroGfxRef := preload("res://rom/nitro_gfx.gd")
const Gen5CellsRef := preload("res://rom/gen5_cells.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")
const FanSpritesImporterRef := preload("res://rom/fan_sprites.gd")
const GbaRomRef := preload("res://rom/gba_rom.gd")
const TileAtlasBuilderRef := preload("res://rom/tile_atlas_builder.gd")
const EmeraldBattleUiRef := preload("res://rom/emerald_battle_ui.gd")
const GbaM4aRendererRef := preload("res://rom/gba_m4a_renderer.gd")
const NdsSdatCriesRef := preload("res://rom/nds_sdat_cries.gd")

const DEFAULT_CACHE_DIR := "user://rom_cache"
const IMPORTER_VERSION := 19
const MIN_BW_ITEM_ICON_TABLE_ENTRIES := 600
const ROM_IMPORT_MANIFEST_NAME := "rom_import.json"
const ROM_SOURCES_CFG_PATH := "user://rom_sources.cfg"
const EXPECTED_BW_SPECIES_COUNT := 649
const EXPECTED_BW_SPRITE_VARIANTS := 4
const EXPECTED_BW_SPRITE_FILES := 2596
const REQUIRED_MAP_TILE_ATLAS_STEMS := [
	"emerald_v1",
	"emerald_indoor_v1",
	"emerald_outdoor_fx_v1",
	"emerald_people_v1",
	"emerald_player_v1",
]
const REQUIRED_FIELD_EFFECT_ATLAS_STEMS := [
	"emerald_field_effects_v1",
]

const EXPECTED_TYPING_CHECKS := {
	"36": ["fairy"],
	"282": ["psychic", "fairy"],
	"778": ["ghost", "fairy"],
	"887": ["dragon", "ghost"],
	"487": ["ghost", "dragon"],
	"442": ["ghost", "dark"],
	"94": ["ghost", "poison"],
	"609": ["ghost", "fire"],
	"593": ["water", "ghost"],
	"623": ["ground", "ghost"],
}

const ROM_METRIC_SPOT_DEX := [1, 94, 487, 593, 609, 623, 649]

static func _copy_dir_recursive(src_dir: String, dst_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(src_dir):
		return
	if not DirAccess.dir_exists_absolute(dst_dir):
		DirAccess.make_dir_recursive_absolute(dst_dir)
	var da := DirAccess.open(src_dir)
	if da == null:
		return
	da.list_dir_begin()
	var entry := da.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var s_path := src_dir.path_join(entry)
			var d_path := dst_dir.path_join(entry)
			if da.current_is_dir():
				_copy_dir_recursive(s_path, d_path)
			else:
				var bytes := FileAccess.get_file_as_bytes(s_path)
				var fh := FileAccess.open(d_path, FileAccess.WRITE)
				if fh != null:
					fh.store_buffer(bytes)
					fh.close()
		entry = da.get_next()
	da.list_dir_end()

static func _copy_dir_matching_ext(src_dir: String, dst_dir: String, ext: String) -> void:
	if not DirAccess.dir_exists_absolute(src_dir):
		return
	var da := DirAccess.open(src_dir)
	if da == null:
		return
	var created := false
	da.list_dir_begin()
	var entry := da.get_next()
	while entry != "":
		if not da.current_is_dir() and entry.to_lower().ends_with(ext):
			if not created:
				if not DirAccess.dir_exists_absolute(dst_dir):
					DirAccess.make_dir_recursive_absolute(dst_dir)
				created = true
			var bytes := FileAccess.get_file_as_bytes(src_dir.path_join(entry))
			var fh := FileAccess.open(dst_dir.path_join(entry), FileAccess.WRITE)
			if fh != null:
				fh.store_buffer(bytes)
				fh.close()
		entry = da.get_next()
	da.list_dir_end()

static func _prepare_staging_dir(cache_dir: String) -> String:
	var clean_cache := ProjectSettings.globalize_path(cache_dir.trim_suffix("/"))
	var staging_dir := clean_cache + ".tmp"
	DataPackImporterRef._remove_dir_recursive(staging_dir)
	DirAccess.make_dir_recursive_absolute(staging_dir)
	if DirAccess.dir_exists_absolute(clean_cache) and (
		FileAccess.file_exists(clean_cache.path_join("manifest.json"))
		or FileAccess.file_exists(clean_cache.path_join(ROM_IMPORT_MANIFEST_NAME))
	):
		_copy_dir_recursive(clean_cache, staging_dir)
	elif DirAccess.dir_exists_absolute(clean_cache.path_join("audio/cries")):
		_copy_dir_matching_ext(clean_cache.path_join("audio/cries"), staging_dir.path_join("audio/cries"), ".ogg")
	return staging_dir

static func _promote_staging_dir(staging_dir: String, cache_dir: String) -> bool:
	var clean_cache := ProjectSettings.globalize_path(cache_dir.trim_suffix("/"))
	var backup_dir := clean_cache + ".old"
	DataPackImporterRef._remove_dir_recursive(backup_dir)
	if DirAccess.dir_exists_absolute(clean_cache):
		if DirAccess.rename_absolute(clean_cache, backup_dir) != OK:
			DataPackImporterRef._remove_dir_recursive(clean_cache)
	var err := DirAccess.rename_absolute(staging_dir, clean_cache)
	if err != OK:
		if DirAccess.dir_exists_absolute(backup_dir):
			DirAccess.rename_absolute(backup_dir, clean_cache)
		return false
	DataPackImporterRef._remove_dir_recursive(backup_dir)
	return true

static func _read_manifest_or_default(dir_path: String) -> Dictionary:
	var mpath := dir_path.path_join("manifest.json")
	if FileAccess.file_exists(mpath):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(mpath))
		if parsed is Dictionary:
			return parsed
	return {
		"importerVersion": IMPORTER_VERSION,
		"rom": null,
		"dataPack": null,
		"tiles": null,
	}


static func import_gba_rom(
	rom_path: String = "",
	cache_dir: String = DEFAULT_CACHE_DIR,
	allow_test_user_dir: bool = false
) -> Dictionary:
	var effective_path := rom_path.strip_edges()
	if effective_path.is_empty():
		effective_path = OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	var is_test_dir := allow_test_user_dir or cache_dir.strip_edges().begins_with("user://test/")
	var opened := GbaRomRef.open_rom(effective_path, is_test_dir, true)
	if not bool(opened.get("ok", false)):
		return opened
	var rom: Variant = opened["rom"]
	var staging_dir := _prepare_staging_dir(cache_dir)
	var build_res := TileAtlasBuilderRef.build_emerald_atlas(rom, staging_dir)
	if not bool(build_res.get("ok", false)):
		rom.close()
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return build_res
	var bu_res := EmeraldBattleUiRef.extract_battle_ui(rom, staging_dir)
	if not bool(bu_res.get("ok", false)):
		rom.close()
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return bu_res
	var au_res := GbaM4aRendererRef.extract_all_gba_audio(rom, staging_dir)
	rom.close()
	if not bool(au_res.get("ok", false)):
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return au_res

	var manifest := _read_manifest_or_default(staging_dir)
	if manifest.get("dataPack", null) == null:
		manifest["importerVersion"] = IMPORTER_VERSION
	manifest["tiles"] = {
		"format": "emerald_v1",
		"gameCode": str(opened.get("game_code", GbaRomRef.EXPECTED_GAME_CODE)),
		"sha1": str(opened.get("sha1", "")),
		"isClean": bool(opened.get("is_clean", false)),
		"tilesWritten": int(build_res.get("tiles_written", 0)),
	}
	var mf := FileAccess.open(staging_dir.path_join("manifest.json"), FileAccess.WRITE)
	if mf == null:
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return {"ok": false, "error": "Cannot write manifest.json in GBA staging dir."}
	mf.store_string(JSON.stringify(manifest, "\t") + "\n")
	mf.close()

	if not _promote_staging_dir(staging_dir, cache_dir):
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return {"ok": false, "error": "Failed to promote GBA tile cache directory."}

	var asset_db_script := load("res://rom/asset_db.gd")
	if asset_db_script != null:
		asset_db_script.call("clear_tile_atlas_cache")

	return {
		"ok": true,
		"cache_dir": cache_dir,
		"sha1": str(opened.get("sha1", "")),
		"tiles_written": int(build_res.get("tiles_written", 0)),
		"field_effects_written": int(build_res.get("field_effects_written", 0)),
	}

## Locate the Black/White item-to-picture table across ARM9 + overlays using:
## (a) the 9-ball signature (2,3)..(18,19) for BW item indices 1..9, and
## (b) archive-bounds check (>= 600 consecutive entries whose pic and pal are < item_archive_file_count).
static func locate_bw_item_icon_table(buffers: Array, item_archive_file_count: int) -> Dictionary:
	if item_archive_file_count < 20:
		return {
			"ok": false,
			"match_count": 0,
			"signature_matches": 0,
			"entries": [],
			"error": "Item archive file count too small (%d)." % item_archive_file_count,
		}
	var valid_tables: Array = []
	var sig_hits := 0
	for buf_var in buffers:
		var buf: PackedByteArray = buf_var if buf_var is PackedByteArray else PackedByteArray()
		if buf.size() < 36:
			continue
		var limit := buf.size() - 36
		var pos := 0
		while pos <= limit:
			if buf[pos] == 2 and buf[pos + 1] == 0 and buf[pos + 2] == 3 and buf[pos + 3] == 0:
				var sig_ok := true
				for b in range(1, 9):
					var p := pos + b * 4
					if buf[p] != 2 + b * 2 or buf[p + 1] != 0 or buf[p + 2] != 3 + b * 2 or buf[p + 3] != 0:
						sig_ok = false
						break
				if sig_ok:
					sig_hits += 1
					var entries: Array[Vector2i] = []
					var cursor := pos
					while cursor + 4 <= buf.size():
						var pic_id := int(buf.decode_u16(cursor))
						var pal_id := int(buf.decode_u16(cursor + 2))
						if pic_id >= item_archive_file_count or pal_id >= item_archive_file_count:
							break
						entries.append(Vector2i(pic_id, pal_id))
						cursor += 4
					if entries.size() >= MIN_BW_ITEM_ICON_TABLE_ENTRIES:
						valid_tables.append(entries)
			pos += 1
	if valid_tables.size() != 1:
		return {
			"ok": false,
			"match_count": valid_tables.size(),
			"signature_matches": sig_hits,
			"entries": [],
			"error": "Expected exactly 1 BW item icon table after bounds check (got %d valid from %d signature matches)." % [valid_tables.size(), sig_hits],
		}
	return {
		"ok": true,
		"match_count": 1,
		"signature_matches": sig_hits,
		"entries": valid_tables[0],
	}

## The games keep one byte per box picture that says which of the three shared palettes it uses (the same number in both
## halves: 0x00, 0x11 or 0x22). It is the only run of such bytes as long as the archive's own count of pictures, and it
## starts on a multiple of four. Entry 0 is the blank picture, entry n is species n, the forms follow.
static func locate_bw_box_icon_palettes(buffers: Array, picture_count: int, palette_count: int) -> Dictionary:
	var found: Array = []
	if picture_count <= EXPECTED_BW_SPECIES_COUNT or palette_count < 1:
		return {"ok": false, "match_count": 0, "palettes": PackedByteArray(), "error": "Box icon archive holds too few pictures (%d)." % picture_count}
	for buf_var in buffers:
		var buf: PackedByteArray = buf_var if buf_var is PackedByteArray else PackedByteArray()
		var probe := picture_count - 1          # a run this long can't hide between two probes
		while probe < buf.size():
			if not _is_palette_pair(buf[probe], palette_count): probe += picture_count; continue
			var lo := probe; var hi := probe + 1; var seen := {}
			while lo > 0 and _is_palette_pair(buf[lo - 1], palette_count): lo -= 1
			while hi < buf.size() and _is_palette_pair(buf[hi], palette_count): hi += 1
			var start := (lo + 3) & ~3
			if hi - start >= picture_count:
				var table := buf.slice(start, start + picture_count)
				for i in range(table.size()):
					table[i] = table[i] & 15; seen[table[i]] = true
				if seen.size() == palette_count: found.append(table)
			probe = hi + picture_count - 1
	if found.size() != 1:
		return {"ok": false, "match_count": found.size(), "palettes": PackedByteArray(), "error": "Expected exactly 1 BW box icon palette list (got %d)." % found.size()}
	return {"ok": true, "match_count": 1, "palettes": found[0]}

static func _is_palette_pair(v: int, palette_count: int) -> bool:
	return (v >> 4) == (v & 15) and (v & 15) < palette_count

static func _load_bw_code_buffers(fh: FileAccess, hdr: Dictionary, fat: Array[Vector2i]) -> Dictionary:
	var buffers: Array[PackedByteArray] = []
	var arm9_raw := NdsFsRef.read_arm9(fh, hdr)
	if not arm9_raw.is_empty():
		var a9_res := NitroLzRef.decompress_arm9(arm9_raw, int(hdr.get("arm9_ram_address", 0)))
		if not bool(a9_res.get("ok", false)):
			return {"ok": false, "error": "Failed to decompress DS ARM9 binary."}
		buffers.append(a9_res["data"] as PackedByteArray)
	for ov in NdsFsRef.read_overlay_entries(fh, hdr):
		var fid := int(ov.get("file_id", -1))
		if fid < 0 or fid >= fat.size():
			continue
		var span: Vector2i = fat[fid]
		if span.y <= span.x:
			continue
		fh.seek(span.x)
		var ov_raw := fh.get_buffer(span.y - span.x)
		if (int(ov.get("flags", 0)) & NitroLzRef.BLZ_OVERLAY_COMPRESSED_FLAG) != 0:
			var ov_res := NitroLzRef.decompress_blz(ov_raw)
			if not bool(ov_res.get("ok", false)):
				return {"ok": false, "error": "Failed to decompress DS overlay."}
			ov_raw = ov_res["data"] as PackedByteArray
		buffers.append(ov_raw)
	return {"ok": true, "buffers": buffers}

static func _prepare_bw_item_icon_import(fh: FileAccess, hdr: Dictionary, fat: Array[Vector2i]) -> Dictionary:
	var item_fid := NdsFsRef.resolve_archive_id(
		fh, hdr, fat, NdsFsRef.ITEM_ICON_NARC_PATH, NdsFsRef.ITEM_ICON_NARC_FALLBACK_ID
	)
	if item_fid < 0 or item_fid >= fat.size():
		return {"ok": false, "error": "Could not locate item icon archive in DS ROM."}
	var item_span := fat[item_fid]
	var item_narc := NarcArchiveRef.parse(fh, item_span.x, item_span.y)
	if item_narc == null or item_narc.file_count() < 20:
		return {"ok": false, "error": "Invalid or truncated item icon archive in DS ROM."}
	var icon_ncer_lz := NitroLzRef.decompress(item_narc.read_subfile(fh, 1))
	if not bool(icon_ncer_lz.get("ok", false)):
		return {"ok": false, "error": "Failed to decompress shared item icon NCER."}
	var icon_ncer := Gen5CellsRef.parse_ncer(icon_ncer_lz["data"])
	if not bool(icon_ncer.get("ok", false)) or (icon_ncer["banks"] as Array).is_empty():
		return {"ok": false, "error": "Invalid shared item icon NCER."}
	var code_res := _load_bw_code_buffers(fh, hdr, fat)
	if not bool(code_res.get("ok", false)):
		return code_res
	var table_res := locate_bw_item_icon_table(code_res["buffers"] as Array, item_narc.file_count())
	if not bool(table_res.get("ok", false)):
		return table_res
	return {
		"ok": true,
		"item_narc": item_narc,
		"item_oams": icon_ncer["banks"][0],
		"entries": table_res["entries"],
		"code_buffers": code_res["buffers"],
	}

static func bw_item_icon_file_name(entry_index: int) -> String:
	return "%d.png" % (entry_index + 1)

static func _decode_bw_item_icon_entry(
	fh: FileAccess,
	item_narc: Variant,
	item_oams: Array,
	pic_id: int,
	pal_id: int
) -> Image:
	var nfiles := int(item_narc.file_count())
	if pic_id < 0 or pal_id < 0 or pic_id >= nfiles or pal_id >= nfiles:
		return null
	var cg_lz := NitroLzRef.decompress(item_narc.read_subfile(fh, pic_id))
	var cl_lz := NitroLzRef.decompress(item_narc.read_subfile(fh, pal_id))
	if not bool(cg_lz.get("ok", false)) or not bool(cl_lz.get("ok", false)):
		return null
	var cg := NitroGfxRef.parse_ncgr(cg_lz["data"])
	var cl := NitroGfxRef.parse_nclr(cl_lz["data"])
	if not bool(cg.get("ok", false)) or cl.size() < 16:
		return null
	return Gen5CellsRef.assemble_sprite_image(cg["tile_bytes"], cl, item_oams, 32, 32)

static func import_bw_rom(
	rom_path: String,
	cache_dir: String = DEFAULT_CACHE_DIR,
	allow_test_user_dir: bool = false
) -> Dictionary:
	var hdr := NdsFsRef.read_header(rom_path, true, allow_test_user_dir)
	if not bool(hdr.get("ok", false)):
		return hdr

	var abs_path := str(hdr["path"])
	var fh := FileAccess.open(abs_path, FileAccess.READ)
	if fh == null:
		return {"ok": false, "error": "Cannot open ROM file."}

	var fat := NdsFsRef.read_fat(fh, int(hdr["fat_offset"]), int(hdr["fat_size"]))
	var sprite_fid := NdsFsRef.resolve_archive_id(
		fh, hdr, fat, NdsFsRef.SPRITE_NARC_PATH, NdsFsRef.SPRITE_NARC_FALLBACK_ID
	)
	if sprite_fid < 0:
		fh.close()
		return {"ok": false, "error": "Could not locate /a/0/0/4 sprite NARC in ROM."}

	var sp_span := fat[sprite_fid]
	var sp_narc := NarcArchiveRef.parse(fh, sp_span.x, sp_span.y)
	if sp_narc == null or sp_narc.file_count() < 649 * 20 + 20:
		fh.close()
		return {"ok": false, "error": "Invalid or truncated /a/0/0/4 NARC."}

	var shared_ncer_lz := NitroLzRef.decompress(sp_narc.read_subfile(fh, 4))
	if not bool(shared_ncer_lz.get("ok", false)):
		fh.close()
		return {"ok": false, "error": "Failed to decompress shared NCER."}
	var shared_ncer := Gen5CellsRef.parse_ncer(shared_ncer_lz["data"])
	if not bool(shared_ncer.get("ok", false)) or (shared_ncer["banks"] as Array).is_empty():
		fh.close()
		return {"ok": false, "error": "Invalid shared NCER in /a/0/0/4."}
	var shared_oams: Array = shared_ncer["banks"][0]

	var item_prep := _prepare_bw_item_icon_import(fh, hdr, fat)
	if not bool(item_prep.get("ok", false)):
		fh.close()
		return item_prep

	var staging_dir := _prepare_staging_dir(cache_dir)
	for sub in ["front", "back", "front_shiny", "back_shiny"]:
		var sdir := staging_dir.path_join("sprites").path_join(sub)
		if not DirAccess.dir_exists_absolute(sdir):
			DirAccess.make_dir_recursive_absolute(sdir)

	var front_decoded := 0
	var back_decoded := 0

	for dex in range(1, 650):
		var base := dex * 20
		var front_lz := NitroLzRef.decompress(sp_narc.read_subfile(fh, base + 0))
		var back_lz := NitroLzRef.decompress(sp_narc.read_subfile(fh, base + 9))
		var pal_norm_lz := NitroLzRef.decompress(sp_narc.read_subfile(fh, base + 18))
		var pal_shiny_lz := NitroLzRef.decompress(sp_narc.read_subfile(fh, base + 19))
		if not (bool(front_lz.get("ok", false)) and bool(back_lz.get("ok", false)) and bool(pal_norm_lz.get("ok", false)) and bool(pal_shiny_lz.get("ok", false))):
			fh.close()
			DataPackImporterRef._remove_dir_recursive(staging_dir)
			return {"ok": false, "error": "LZ decompression failed for species #%d" % dex, "failed_dex": dex}

		var front_ncgr := NitroGfxRef.parse_ncgr(front_lz["data"])
		var back_ncgr := NitroGfxRef.parse_ncgr(back_lz["data"])
		var pal_norm := NitroGfxRef.parse_nclr(pal_norm_lz["data"])
		var pal_shiny := NitroGfxRef.parse_nclr(pal_shiny_lz["data"])
		if not bool(front_ncgr.get("ok", false)) or not bool(back_ncgr.get("ok", false)) or pal_norm.size() < 16 or pal_shiny.size() < 16:
			fh.close()
			DataPackImporterRef._remove_dir_recursive(staging_dir)
			return {"ok": false, "error": "NCGR/NCLR parse failed for species #%d" % dex, "failed_dex": dex}

		var front_tiles: PackedByteArray = front_ncgr["tile_bytes"]
		var back_tiles: PackedByteArray = back_ncgr["tile_bytes"]

		var front_canvas := Gen5CellsRef.assemble_indexed_canvas(front_tiles, shared_oams, 96, 96)
		var back_canvas := Gen5CellsRef.assemble_indexed_canvas(back_tiles, shared_oams, 96, 96)
		var img_f := Gen5CellsRef.colorize_indexed_canvas(front_canvas, pal_norm, 96, 96)
		var img_b := Gen5CellsRef.colorize_indexed_canvas(back_canvas, pal_norm, 96, 96)
		var img_fs := Gen5CellsRef.colorize_indexed_canvas(front_canvas, pal_shiny, 96, 96)
		var img_bs := Gen5CellsRef.colorize_indexed_canvas(back_canvas, pal_shiny, 96, 96)

		img_f.save_png(staging_dir.path_join("sprites/front/%d.png" % dex))
		img_b.save_png(staging_dir.path_join("sprites/back/%d.png" % dex))
		img_fs.save_png(staging_dir.path_join("sprites/front_shiny/%d.png" % dex))
		img_bs.save_png(staging_dir.path_join("sprites/back_shiny/%d.png" % dex))
		front_decoded += 1
		back_decoded += 1

	# Extract item icons using the ROM's item-to-picture table -> icons/items/bw/<game_index>.png
	var item_icons_decoded := 0
	var failed_item_game_indices: Array[int] = []
	var item_narc: Variant = item_prep["item_narc"]
	var item_oams: Array = item_prep["item_oams"]
	var item_entries: Array = item_prep["entries"]
	DataPackImporterRef._remove_dir_recursive(staging_dir.path_join("icons/items"))
	var bw_icons_dir := staging_dir.path_join("icons/items/bw")
	DirAccess.make_dir_recursive_absolute(bw_icons_dir)
	for idx in range(item_entries.size()):
		var entry: Vector2i = item_entries[idx]
		var icon_img := _decode_bw_item_icon_entry(fh, item_narc, item_oams, entry.x, entry.y)
		if icon_img == null:
			failed_item_game_indices.append(idx + 1)
			continue
		icon_img.save_png(bw_icons_dir.path_join(bw_item_icon_file_name(idx)))
		item_icons_decoded += 1

	var box_icons_decoded := 0
	var box_fid := NdsFsRef.resolve_archive_id(
		fh, hdr, fat, NdsFsRef.BOX_ICON_NARC_PATH, NdsFsRef.BOX_ICON_NARC_FALLBACK_ID
	)
	if box_fid >= 0:
		var box_span := fat[box_fid]
		var box_narc := NarcArchiveRef.parse(fh, box_span.x, box_span.y)
		if box_narc != null and box_narc.file_count() > 7 + 649 * 2:
			var box_pal_lz := NitroLzRef.decompress(box_narc.read_subfile(fh, 0))
			var box_palettes := NitroGfxRef.parse_nclr_multi(box_pal_lz["data"], 8) if bool(box_pal_lz.get("ok", false)) else []
			var box_list := locate_bw_box_icon_palettes(item_prep["code_buffers"], (box_narc.file_count() - 7) / 2, box_palettes.size())
			if bool(box_list["ok"]):
				var box_dir := staging_dir.path_join("icons/pokemon_box")
				DirAccess.make_dir_recursive_absolute(box_dir)
				for dex in range(1, 650):
					if _extract_box_icon_to_dir(fh, box_narc, box_palettes, box_list["palettes"], dex, box_dir):
						box_icons_decoded += 1

	var cries_res := NdsSdatCriesRef.extract_all_cries_from_rom(fh, hdr, fat, staging_dir)
	var cries_decoded := int(cries_res.get("cries_decoded", 0)) if bool(cries_res.get("ok", false)) else 0

	fh.close()

	var val_res := validate_rom_staging(staging_dir)
	if not bool(val_res.get("ok", false)):
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return val_res

	var manifest := _read_manifest_or_default(staging_dir)
	if manifest.get("dataPack", null) == null:
		manifest["importerVersion"] = IMPORTER_VERSION
	manifest["rom"] = {
		"gameCode": str(hdr["game_code"]),
		"title": str(hdr["title"]),
		"sha1": str(hdr["sha1"]),
		"status": str(hdr["status"]),
		"notice": str(hdr["notice"]),
		"importedAt": Time.get_datetime_string_from_system(true) + "Z",
		"frontSpritesDecoded": front_decoded,
		"backSpritesDecoded": back_decoded,
		"boxIconsDecoded": box_icons_decoded,
		"itemIconsDecoded": item_icons_decoded,
		"failedItemGameIndices": failed_item_game_indices,
		"criesDecoded": cries_decoded,
	}
	if not DataPackImporterRef._write_json_file(staging_dir.path_join("manifest.json"), manifest):
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return {"ok": false, "error": "Failed to write manifest.json"}

	if not _promote_staging_dir(staging_dir, cache_dir):
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return {"ok": false, "error": "Failed to promote staging directory"}

	return {
		"ok": true,
		"game_code": str(hdr["game_code"]),
		"sha1": str(hdr["sha1"]),
		"status": str(hdr["status"]),
		"notice": str(hdr["notice"]),
		"front_sprites_decoded": front_decoded,
		"back_sprites_decoded": back_decoded,
		"box_icons_decoded": box_icons_decoded,
		"item_icons_decoded": item_icons_decoded,
		"failed_item_game_indices": failed_item_game_indices,
	}

static func import_data_pack(
	local_pack_dir: String = "",
	fetcher: Variant = null,
	cache_dir: String = DEFAULT_CACHE_DIR
) -> Dictionary:
	var resolved_local := local_pack_dir.strip_edges()
	if resolved_local == "":
		resolved_local = OS.get_environment("TENTH_SPRING_DATA_PACK").strip_edges()
	if resolved_local != "":
		resolved_local = ProjectSettings.globalize_path(resolved_local).simplify_path()

	var staging_dir := _prepare_staging_dir(cache_dir)

	var dp_res := DataPackImporterRef.verify_and_stage_data_pack(staging_dir, resolved_local, fetcher)
	if not bool(dp_res.get("ok", false)):
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return dp_res

	var fs_res := FanSpritesImporterRef.verify_and_stage_fan_sprites(staging_dir, resolved_local, fetcher)
	if not bool(fs_res.get("ok", false)):
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return fs_res

	var val_res := validate_data_staging(staging_dir)
	if not bool(val_res.get("ok", false)):
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return val_res

	var manifest := _read_manifest_or_default(staging_dir)
	manifest["importerVersion"] = IMPORTER_VERSION
	manifest["dataPack"] = {
		"pokeapiCommit": str(dp_res.get("source_commit", "")),
		"spritesCommit": str(fs_res.get("source_commit", "")),
		"importedAt": Time.get_datetime_string_from_system(true) + "Z",
		"speciesCount": int(dp_res.get("species_count", 0)),
		"megaFormCount": int(dp_res.get("mega_form_count", 0)),
		"battleFormCount": int(dp_res.get("battle_form_count", 0)),
		"genderFormCount": int(dp_res.get("gender_form_count", 0)),
		"moveCount": int(dp_res.get("move_count", 0)),
		"tmSpeciesCount": int(dp_res.get("tm_species_count", 0)),
		"machineCount": int(dp_res.get("machine_count", 0)),
		"fanSpritesPresent": int(fs_res.get("target_count", 0)),
		"pendingSpeciesDex": fs_res.get("pending_species_dex", []),
		"pendingMegaPokemonIds": fs_res.get("pending_mega_pokemon_ids", []),
	}
	if not DataPackImporterRef._write_json_file(staging_dir.path_join("manifest.json"), manifest):
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return {"ok": false, "error": "Failed to write manifest.json"}

	if not _promote_staging_dir(staging_dir, cache_dir):
		DataPackImporterRef._remove_dir_recursive(staging_dir)
		return {"ok": false, "error": "Failed to promote staging directory"}

	return {
		"ok": true,
		"species_count": int(dp_res.get("species_count", 0)),
		"mega_form_count": int(dp_res.get("mega_form_count", 0)),
		"battle_form_count": int(dp_res.get("battle_form_count", 0)),
		"gender_form_count": int(dp_res.get("gender_form_count", 0)),
		"move_count": int(dp_res.get("move_count", 0)),
		"tm_species_count": int(dp_res.get("tm_species_count", 0)),
		"machine_count": int(dp_res.get("machine_count", 0)),
		"fan_sprites_present": int(fs_res.get("target_count", 0)),
		"normalized_sprites": int(fs_res.get("normalized_count", 0)),
	}

static func validate_rom_staging(staging_dir: String) -> Dictionary:
	for dex in range(1, 650):
		for sub in ["front", "back", "front_shiny", "back_shiny"]:
			var p := staging_dir.path_join("sprites/%s/%d.png" % [sub, dex])
			if not FileAccess.file_exists(p):
				return {"ok": false, "error": "Missing ROM sprite %s/%d.png" % [sub, dex], "failed_check": "rom_sprite_exists"}
	for dex in ROM_METRIC_SPOT_DEX:
		for sub in ["front", "front_shiny"]:
			var p := staging_dir.path_join("sprites/%s/%d.png" % [sub, dex])
			var img := Image.new()
			if img.load_png_from_buffer(FileAccess.get_file_as_bytes(p)) != OK:
				return {"ok": false, "error": "Cannot load PNG %s" % p, "failed_check": "rom_sprite_load"}
			if img.get_width() != 96 or img.get_height() != 96:
				return {"ok": false, "error": "Sprite %s/%d.png is not 96x96" % [sub, dex], "failed_check": "rom_sprite_dims"}
			var metrics := Gen5CellsRef.compute_sprite_metrics(img)
			var mcheck := Gen5CellsRef.validate_sprite_metrics(metrics)
			if not bool(mcheck.get("ok", false)):
				return {
					"ok": false,
					"error": "Sprite #%d (%s) failed metric check: %s" % [dex, sub, str(mcheck.get("error", ""))],
					"failed_check": "rom_sprite_metrics",
				}
	return {"ok": true}

static func validate_data_staging(staging_dir: String) -> Dictionary:
	var sp_path := staging_dir.path_join("data/species.json")
	var mv_path := staging_dir.path_join("data/moves.json")
	var ls_path := staging_dir.path_join("data/learnsets.json")
	var tm_path := staging_dir.path_join("data/tm_learnsets.json")
	var mach_path := staging_dir.path_join("data/machines.json")
	var bf_path := staging_dir.path_join("data/battle_forms.json")
	var evo_path := staging_dir.path_join("data/evolutions.json")
	var bw_num_path := staging_dir.path_join("data/item_bw_numbers.json")
	var en_sp_path := staging_dir.path_join("text/en/species.json")
	if not (FileAccess.file_exists(sp_path) and FileAccess.file_exists(mv_path) and FileAccess.file_exists(ls_path) and FileAccess.file_exists(tm_path) and FileAccess.file_exists(mach_path) and FileAccess.file_exists(bf_path) and FileAccess.file_exists(evo_path) and FileAccess.file_exists(bw_num_path) and FileAccess.file_exists(en_sp_path)):
		return {"ok": false, "error": "Missing compiled data JSON files in staging.", "failed_check": "data_files_exist"}

	var sp_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(sp_path))
	var mv_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(mv_path))
	var ls_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(ls_path))
	var tm_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(tm_path))
	var mach_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(mach_path))
	var bf_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(bf_path))
	var evo_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(evo_path))
	var bw_num_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(bw_num_path))
	var en_sp_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(en_sp_path))
	if not (sp_doc is Dictionary and mv_doc is Dictionary and ls_doc is Dictionary and tm_doc is Dictionary and mach_doc is Dictionary and bf_doc is Dictionary and evo_doc is Dictionary and bw_num_doc is Dictionary and en_sp_doc is Dictionary):
		return {"ok": false, "error": "Malformed JSON in staging.", "failed_check": "data_json_parse"}

	var species_map: Dictionary = sp_doc.get("species", {})
	var mega_map: Dictionary = sp_doc.get("mega_forms", {})
	var gender_map: Dictionary = sp_doc.get("gender_forms", {})
	if species_map.size() != 905:
		return {"ok": false, "error": "Expected 905 species, got %d" % species_map.size(), "failed_check": "species_count"}
	if mega_map.size() != 48:
		return {"ok": false, "error": "Expected 48 Mega forms, got %d" % mega_map.size(), "failed_check": "mega_count"}
	if gender_map.size() != 3 or not (gender_map.has("678") and gender_map.has("876") and gender_map.has("902")):
		return {"ok": false, "error": "Expected 3 female gender_forms (678, 876, 902), got %s" % str(gender_map.keys()), "failed_check": "gender_forms_count"}
	if (mv_doc as Dictionary).size() != 778:
		return {"ok": false, "error": "Expected 778 moves, got %d" % (mv_doc as Dictionary).size(), "failed_check": "move_count"}
	if (bf_doc as Dictionary).is_empty():
		return {"ok": false, "error": "Expected non-empty battle_forms.json", "failed_check": "battle_forms_non_empty"}
	if not ((mach_doc as Dictionary).get("by_item", {}) is Dictionary) or ((mach_doc as Dictionary).get("by_item", {}) as Dictionary).is_empty():
		return {"ok": false, "error": "Expected non-empty machines.json by_item", "failed_check": "machines_non_empty"}

	for dex in range(1, 906):
		var sp_entry: Dictionary = species_map.get(str(dex), {})
		if int(sp_entry.get("weight_hg", 0)) <= 0 or int(sp_entry.get("height_dm", 0)) <= 0:
			return {"ok": false, "error": "Missing positive weight_hg/height_dm for species #%d" % dex, "failed_check": "species_weight_height"}
		var ls_arr: Variant = (ls_doc as Dictionary).get(str(dex), [])
		if not (ls_arr is Array) or (ls_arr as Array).is_empty():
			return {"ok": false, "error": "Empty learnset for species #%d" % dex, "failed_check": "learnsets_non_empty"}

	for mid_key in (mv_doc as Dictionary).keys():
		var m_entry: Dictionary = (mv_doc as Dictionary)[mid_key]
		if not (m_entry.get("flags", null) is Array):
			return {"ok": false, "error": "Missing flags array for move #%s" % str(mid_key), "failed_check": "move_flags"}

	var evo_audit := DataPackImporterRef.audit_evolutions(evo_doc as Dictionary)
	if int(evo_audit.get("level_up_rows_without_condition", -1)) != 0 or bool(evo_audit.get("stat_split_rows_identical", true)):
		return {
			"ok": false,
			"error": "Evolution audit failed: level_up_rows_without_condition=%d stat_split_rows_identical=%s" % [int(evo_audit.get("level_up_rows_without_condition", -1)), str(evo_audit.get("stat_split_rows_identical", true))],
			"failed_check": "evolutions_audit",
		}

	# Item 92 (Decision 87): verify the 4 past-value CSVs are pinned in the manifest and rolled back in staging
	var dp_manifest := DataPackImporterRef.load_json_res(DataPackImporterRef.DATA_PACK_MANIFEST_PATH)
	var manifest_files: Dictionary = dp_manifest.get("files", {})
	for past_csv in ["move_changelog.csv", "pokemon_abilities_past.csv", "pokemon_stats_past.csv", "pokemon_types_past.csv"]:
		if not manifest_files.has(past_csv):
			return {"ok": false, "error": "Missing past-value CSV in data_pack_manifest.json: %s" % past_csv, "failed_check": "past_manifest_" + past_csv}
	var mv296: Dictionary = (mv_doc as Dictionary).get("296", {})
	if int(mv296.get("power", 0)) != 70:
		return {"ok": false, "error": "Expected Gen 8 rollback move #296 power=70, got %s" % str(mv296.get("power", 0)), "failed_check": "gen8_move_296"}
	var sp475: Dictionary = species_map.get("475", {})
	var sp475_abils: Array = sp475.get("abilities", [])
	var sp900: Dictionary = species_map.get("900", {})
	var bf10188: Dictionary = (bf_doc as Dictionary).get("10188", {})
	if sp475_abils.size() != 1 or int(sp475_abils[0]) != 80 or int(sp900.get("hidden_ability_id", 0)) != 80 or int((bf10188.get("base_stats", {}) as Dictionary).get("atk", 0)) != 170:
		return {"ok": false, "error": "Gen 8 species/form rollback spot check failed (#475/#900/10188)", "failed_check": "gen8_species_rollback"}
	# Item 99 (F117): verify female gender forms (#678/#876/#902) and female learnsets (10025, 10186)
	var gf678: Dictionary = gender_map.get("678", {})
	var gf876: Dictionary = gender_map.get("876", {})
	var gf902: Dictionary = gender_map.get("902", {})
	var gf902_ab: Array = gf902.get("abilities", [])
	if int(gf678.get("hidden_ability_id", 0)) != 172 or int((gf876.get("base_stats", {}) as Dictionary).get("hp", 0)) != 70 or int((gf902.get("base_stats", {}) as Dictionary).get("atk", 0)) != 92 or gf902_ab.size() < 2 or int(gf902_ab[0]) != 155:
		return {"ok": false, "error": "Gen 8 female gender_forms spot check failed (#678/#876/#902)", "failed_check": "gender_forms_values"}
	if ((ls_doc as Dictionary).get("10025", []) as Array).is_empty() or ((ls_doc as Dictionary).get("10186", []) as Array).is_empty():
		return {"ok": false, "error": "Missing female form learnsets for 10025/10186", "failed_check": "gender_forms_learnsets"}
	# Item 113 (v5): verify #774 core form (10136) compiled into battle_forms.json
	var bf10136: Dictionary = (bf_doc as Dictionary).get("10136", {})
	var bf10136_bs: Dictionary = bf10136.get("base_stats", {})
	if (bf_doc as Dictionary).size() != 20 or int(bf10136.get("species_dex", 0)) != 774 or int(bf10136_bs.get("spe", 0)) <= 0 or (bf10136.get("types", []) as Array).is_empty() or (bf10136.get("abilities", []) as Array).is_empty():
		return {"ok": false, "error": "Expected 20 battle forms including #774 core (10136), got %d" % (bf_doc as Dictionary).size(), "failed_check": "battle_form_10136"}

	# 10 §7 typing checks
	for dex_str in EXPECTED_TYPING_CHECKS.keys():
		var expected_types: Array = EXPECTED_TYPING_CHECKS[dex_str]
		var sp_entry: Dictionary = species_map.get(dex_str, {})
		var actual_types: Array = sp_entry.get("types", [])
		if actual_types != expected_types:
			return {
				"ok": false,
				"error": "Typing mismatch for #%s: expected %s, got %s" % [dex_str, str(expected_types), str(actual_types)],
				"failed_check": "typing_check_" + dex_str,
			}

	# English name spot checks (#1, #487, #609, #887, #905)
	for check_dex in ["1", "487", "609", "887", "905"]:
		var nm := str((en_sp_doc as Dictionary).get(check_dex, ""))
		if nm == "" or nm.find("\ufffd") != -1:
			return {"ok": false, "error": "Invalid English name for #%s" % check_dex, "failed_check": "name_check_" + check_dex}

	# Fan sprite existence and 96x96 check for #650-905 and 48 Megas
	var target_ids: Array[int] = []
	for d in range(650, 906):
		target_ids.append(d)
	for pid_str in mega_map.keys():
		target_ids.append(int(pid_str))
	for tid in target_ids:
		for sub in ["front", "back", "front_shiny", "back_shiny"]:
			var p := staging_dir.path_join("sprites/%s/%d.png" % [sub, tid])
			if not FileAccess.file_exists(p):
				return {"ok": false, "error": "Missing fan sprite %s/%d.png" % [sub, tid], "failed_check": "fan_sprite_exists"}

	# Check #887 and normalized #796 (back) dimensions & variance
	for check_pair in [["front", 887], ["back", 796], ["back_shiny", 10041]]:
		var p := staging_dir.path_join("sprites/%s/%d.png" % [check_pair[0], int(check_pair[1])])
		var img := Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(p)) != OK:
			return {"ok": false, "error": "Cannot load fan sprite %s" % p, "failed_check": "fan_sprite_load"}
		if img.get_width() != 96 or img.get_height() != 96:
			return {"ok": false, "error": "Fan sprite %s is not 96x96" % p, "failed_check": "fan_sprite_dims"}
		var metrics := Gen5CellsRef.compute_sprite_metrics(img)
		if float(metrics.get("rgb_variance", 0.0)) < 500.0 or int(metrics.get("opaque_px", 0)) < 200:
			return {"ok": false, "error": "Fan sprite %s failed quality gate" % p, "failed_check": "fan_sprite_metrics"}

	return {"ok": true}


static func _extract_box_icon_to_dir(
	fh: FileAccess,
	box_narc: Variant,
	box_palettes: Array,
	palette_list: PackedByteArray,
	dex: int,
	box_dir: String
) -> bool:
	var icon_idx := 7 + dex * 2
	if icon_idx < 0 or icon_idx >= box_narc.file_count() or dex >= palette_list.size():
		return false
	var icon_lz := NitroLzRef.decompress(box_narc.read_subfile(fh, icon_idx))
	if not bool(icon_lz.get("ok", false)):
		return false
	var img := NitroGfxRef.decode_box_icon_32(icon_lz["data"], box_palettes, palette_list[dex])
	if img == null or img.is_empty():
		return false
	return img.save_png(box_dir.path_join("%d.png" % dex)) == OK


static func sanitize_no_path_leak(msg: String, forbidden_paths: Array = []) -> String:
	var out := msg.strip_edges()
	for fp_v in forbidden_paths:
		var fp := str(fp_v).strip_edges()
		if fp.is_empty(): continue
		var abs_fp := ProjectSettings.globalize_path(fp).simplify_path()
		for tok in [abs_fp, fp, abs_fp.get_base_dir(), abs_fp.get_file()]:
			if tok.length() >= 3 and out.contains(tok): out = out.replace(tok, "<file>")
	var rx := RegEx.new()
	if rx.compile("(?:/Users/|/home/|/var/|/tmp/|user://|res://|[A-Za-z]:\\\\)[^\\s'\"]+") == OK:
		out = rx.sub(out, "<file>", true)
	return out.strip_edges()


static func load_saved_rom_sources(cfg_path: String = ROM_SOURCES_CFG_PATH) -> Dictionary:
	var out := {"gba_path": "", "bw_path": ""}
	var abs_cfg := ProjectSettings.globalize_path(cfg_path.strip_edges())
	if abs_cfg.is_empty() or not FileAccess.file_exists(abs_cfg): return out
	var cfg := ConfigFile.new()
	if cfg.load(abs_cfg) != OK: return out
	out["gba_path"] = str(cfg.get_value("rom_sources", "gba_path", "")).strip_edges()
	out["bw_path"] = str(cfg.get_value("rom_sources", "bw_path", "")).strip_edges()
	return out


static func save_rom_sources(gba_path: String, bw_path: String, cfg_path: String = ROM_SOURCES_CFG_PATH) -> bool:
	var abs_cfg := ProjectSettings.globalize_path(cfg_path.strip_edges())
	if abs_cfg.is_empty(): return false
	var dp := abs_cfg.get_base_dir()
	if not DirAccess.dir_exists_absolute(dp): DirAccess.make_dir_recursive_absolute(dp)
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(abs_cfg): cfg.load(abs_cfg)
	if not gba_path.strip_edges().is_empty(): cfg.set_value("rom_sources", "gba_path", gba_path.strip_edges())
	if not bw_path.strip_edges().is_empty(): cfg.set_value("rom_sources", "bw_path", bw_path.strip_edges())
	return cfg.save(abs_cfg) == OK


static func validate_gba_rom_file(rom_path: String, allow_test_user_dir: bool = false) -> Dictionary:
	var opened := GbaRomRef.open_rom(rom_path, allow_test_user_dir, true)
	if not bool(opened.get("ok", false)):
		var e := sanitize_no_path_leak(str(opened.get("error", "Invalid GBA ROM file.")), [rom_path])
		return {"ok": false, "error": e, "status_label": e}
	if opened.get("rom", null) != null: opened["rom"].close()
	var code := str(opened.get("game_code", GbaRomRef.EXPECTED_GAME_CODE))
	return {"ok": true, "game_code": code, "sha1": str(opened.get("sha1", "")), "is_clean": bool(opened.get("is_clean", false)), "status_label": "US Emerald ROM verified (%s)" % code}


static func validate_bw_rom_file(rom_path: String, allow_test_user_dir: bool = false) -> Dictionary:
	var hdr := NdsFsRef.read_header(rom_path, true, allow_test_user_dir)
	if not bool(hdr.get("ok", false)):
		var e := sanitize_no_path_leak(str(hdr.get("error", "Invalid DS ROM file.")), [rom_path])
		return {"ok": false, "error": e, "status_label": e}
	var fh := FileAccess.open(str(hdr.get("path", "")), FileAccess.READ)
	if fh == null: return {"ok": false, "error": "Cannot open DS ROM file.", "status_label": "Cannot open DS ROM file."}
	var fat_off := int(hdr.get("fat_offset", 0)); var fat_sz := int(hdr.get("fat_size", 0))
	if fat_off <= 0 or fat_sz < 8 or fat_off + fat_sz > int(hdr.get("file_size", 0)):
		fh.close(); return {"ok": false, "error": "Invalid or truncated DS file table.", "status_label": "Invalid or truncated DS file table."}
	var fat := NdsFsRef.read_fat(fh, fat_off, fat_sz)
	var sp_fid := NdsFsRef.resolve_archive_id(fh, hdr, fat, NdsFsRef.SPRITE_NARC_PATH, NdsFsRef.SPRITE_NARC_FALLBACK_ID)
	var box_fid := NdsFsRef.resolve_archive_id(fh, hdr, fat, NdsFsRef.BOX_ICON_NARC_PATH, NdsFsRef.BOX_ICON_NARC_FALLBACK_ID)
	if sp_fid < 0 or box_fid < 0:
		fh.close(); return {"ok": false, "error": "ROM is missing required sprite or box icon archives.", "status_label": "ROM is missing required sprite or box icon archives."}
	var sp_narc := NarcArchiveRef.parse(fh, fat[sp_fid].x, fat[sp_fid].y)
	var box_narc := NarcArchiveRef.parse(fh, fat[box_fid].x, fat[box_fid].y)
	fh.close()
	if sp_narc == null or sp_narc.file_count() < EXPECTED_BW_SPECIES_COUNT * 20 + 20:
		return {"ok": false, "error": "Sprite archive inside DS ROM is invalid or truncated.", "status_label": "Sprite archive inside DS ROM is invalid or truncated."}
	if box_narc == null or box_narc.file_count() <= 7 + EXPECTED_BW_SPECIES_COUNT * 2:
		return {"ok": false, "error": "Box icon archive inside DS ROM is invalid or truncated.", "status_label": "Box icon archive inside DS ROM is invalid or truncated."}
	var code := str(hdr.get("game_code", "")); var ed := "Black" if code == "IRBO" else "White"
	var st := str(hdr.get("status", "clean"))
	var lbl := "US %s ROM verified (%s)" % [ed, code] + ("" if st == "clean" else " — modified (sprites only)")
	return {"ok": true, "game_code": code, "sha1": str(hdr.get("sha1", "")), "status": st, "notice": str(hdr.get("notice", "")), "status_label": lbl}


static func write_rom_import_manifest_atomic(dir_path: String, doc: Dictionary) -> bool:
	var abs_dir := ProjectSettings.globalize_path(dir_path.trim_suffix("/"))
	if not DirAccess.dir_exists_absolute(abs_dir): DirAccess.make_dir_recursive_absolute(abs_dir)
	var final_p := abs_dir.path_join(ROM_IMPORT_MANIFEST_NAME); var tmp_p := final_p + ".tmp"
	var fh := FileAccess.open(tmp_p, FileAccess.WRITE)
	if fh == null: return false
	fh.store_string(JSON.stringify(doc, "\t") + "\n"); fh.flush(); fh.close()
	if DirAccess.rename_absolute(tmp_p, final_p) != OK:
		if FileAccess.file_exists(tmp_p): DirAccess.remove_absolute(tmp_p)
		return false
	return true


static func _count_numeric_files_in_range(dir_abs: String, ext: String, min_id: int, max_id: int) -> int:
	if not DirAccess.dir_exists_absolute(dir_abs): return 0
	var da := DirAccess.open(dir_abs)
	if da == null: return 0
	var seen := {}; da.list_dir_begin(); var entry := da.get_next()
	while entry != "":
		if not da.current_is_dir() and entry.ends_with(ext):
			var stem := entry.trim_suffix(ext)
			if stem.is_valid_int():
				var v := stem.to_int()
				if v >= min_id and v <= max_id: seen[v] = true
		entry = da.get_next()
	da.list_dir_end()
	return seen.size()


static func _count_numeric_pngs_in_range(dir_abs: String, min_id: int, max_id: int) -> int:
	return _count_numeric_files_in_range(dir_abs, ".png", min_id, max_id)


static func _count_numeric_wavs_in_range(dir_abs: String, min_id: int, max_id: int) -> int:
	return _count_numeric_files_in_range(dir_abs, ".wav", min_id, max_id)


static func validate_rom_import_cache(cache_dir: String = DEFAULT_CACHE_DIR) -> Dictionary:
	var cdir := cache_dir.strip_edges().trim_suffix("/")
	if cdir.is_empty(): cdir = DEFAULT_CACHE_DIR
	var abs_dir := ProjectSettings.globalize_path(cdir)
	var man_p := abs_dir.path_join(ROM_IMPORT_MANIFEST_NAME)
	if not FileAccess.file_exists(man_p):
		return {"ok": false, "code": "missing", "reason": "First-time setup — select your US Emerald and Black or White files to begin.", "manifest": {}}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(man_p))
	if not (parsed is Dictionary):
		return {"ok": false, "code": "incomplete", "reason": "Local ROM cache manifest is unreadable — choose both files to rebuild.", "manifest": {}}
	var doc: Dictionary = parsed; var ver := int(doc.get("importer_version", 0))
	if ver < IMPORTER_VERSION:
		return {"ok": false, "code": "outdated", "reason": "An update needs fresh game assets (v%d -> v%d) — confirm your files and import." % [ver, IMPORTER_VERSION], "manifest": doc}
	var cats_v: Variant = doc.get("categories", null)
	if not (cats_v is Dictionary):
		return {"ok": false, "code": "incomplete", "reason": "Local ROM cache is missing category metadata.", "manifest": doc}
	var cats: Dictionary = cats_v
	for req in ["map_tiles", "field_effects", "battle_ui", "audio", "pokemon_sprites", "pokemon_box_icons"]:
		if not cats.has(req) or not (cats[req] is Dictionary):
			return {"ok": false, "code": "incomplete", "reason": "Local ROM cache is missing '%s' — choose both files to rebuild." % req, "manifest": doc}
	var mt: Dictionary = cats["map_tiles"]; var fe: Dictionary = cats["field_effects"]; var bu: Dictionary = cats["battle_ui"]
	var au: Dictionary = cats["audio"]; var sp: Dictionary = cats["pokemon_sprites"]; var bi: Dictionary = cats["pokemon_box_icons"]
	if str(mt.get("game_code", "")) != GbaRomRef.EXPECTED_GAME_CODE or int(mt.get("count", 0)) < 1:
		return {"ok": false, "code": "incomplete", "reason": "Map tiles manifest entry is incomplete.", "manifest": doc}
	if str(fe.get("game_code", "")) != GbaRomRef.EXPECTED_GAME_CODE or int(fe.get("count", 0)) < TileAtlasBuilderRef.EXPECTED_FIELD_EFFECT_FRAMES:
		return {"ok": false, "code": "incomplete", "reason": "Field effects manifest entry is incomplete.", "manifest": doc}
	if str(bu.get("game_code", "")) != GbaRomRef.EXPECTED_GAME_CODE or int(bu.get("backgrounds", 0)) < EmeraldBattleUiRef.EXPECTED_BACKGROUNDS or int(bu.get("hud_assets", 0)) < EmeraldBattleUiRef.EXPECTED_HUD_ASSETS or int(bu.get("font_sheets", 0)) < EmeraldBattleUiRef.EXPECTED_FONT_SHEETS or int(bu.get("anim_assets", 0)) < EmeraldBattleUiRef.EXPECTED_ANIM_ASSETS or int(bu.get("particles", 0)) < EmeraldBattleUiRef.EXPECTED_PARTICLE_ASSETS:
		return {"ok": false, "code": "incomplete", "reason": "Battle UI manifest entry is incomplete.", "manifest": doc}
	var au_gba := str(au.get("gba_game_code", au.get("game_code", "")))
	var au_bw := str(au.get("bw_game_code", ""))
	if au_gba != GbaRomRef.EXPECTED_GAME_CODE or not NdsFsRef.SUPPORTED_GAME_CODES.has(au_bw) or int(au.get("bgm_count", 0)) < GbaM4aRendererRef.EXPECTED_BGM_COUNT or int(au.get("sfx_count", 0)) < GbaM4aRendererRef.EXPECTED_SFX_COUNT or int(au.get("cries_count", 0)) < NdsSdatCriesRef.EXPECTED_CRY_COUNT:
		return {"ok": false, "code": "incomplete", "reason": "Battle audio manifest entry is incomplete.", "manifest": doc}
	if not NdsFsRef.SUPPORTED_GAME_CODES.has(str(sp.get("game_code", ""))) or int(sp.get("count", 0)) < EXPECTED_BW_SPECIES_COUNT or int(sp.get("files", 0)) < EXPECTED_BW_SPRITE_FILES:
		return {"ok": false, "code": "incomplete", "reason": "Creature sprites manifest entry is incomplete.", "manifest": doc}
	if not NdsFsRef.SUPPORTED_GAME_CODES.has(str(bi.get("game_code", ""))) or int(bi.get("count", 0)) < EXPECTED_BW_SPECIES_COUNT:
		return {"ok": false, "code": "incomplete", "reason": "Box icons manifest entry is incomplete.", "manifest": doc}
	var tdir := abs_dir.path_join("tiles")
	for stem in REQUIRED_MAP_TILE_ATLAS_STEMS + REQUIRED_FIELD_EFFECT_ATLAS_STEMS:
		if not FileAccess.file_exists(tdir.path_join(stem + ".png")) or not FileAccess.file_exists(tdir.path_join(stem + ".json")):
			return {"ok": false, "code": "incomplete", "reason": "Missing cached atlas '%s'." % stem, "manifest": doc}
	var fe_doc_v: Variant = JSON.parse_string(FileAccess.get_file_as_string(tdir.path_join("emerald_field_effects_v1.json")))
	var fe_effects: Dictionary = (fe_doc_v as Dictionary).get("effects", {}) if (fe_doc_v is Dictionary and (fe_doc_v as Dictionary).get("effects") is Dictionary) else {}
	for eff_k in TileAtlasBuilderRef.REQUIRED_FIELD_EFFECT_COUNTS.keys():
		var exp_n: int = int(TileAtlasBuilderRef.REQUIRED_FIELD_EFFECT_COUNTS[eff_k])
		var eff_entry: Variant = fe_effects.get(eff_k, null)
		var eff_frames: Array = (eff_entry as Dictionary).get("frames", []) if (eff_entry is Dictionary and (eff_entry as Dictionary).get("frames") is Array) else []
		if eff_frames.size() < exp_n:
			return {"ok": false, "code": "incomplete", "reason": "Missing cached field effect '%s' (%d/%d)." % [str(eff_k), eff_frames.size(), exp_n], "manifest": doc}
	var budir := abs_dir.path_join("battle_ui")
	for bg_id in EmeraldBattleUiRef.REQUIRED_BG_IDS:
		if not FileAccess.file_exists(budir.path_join("bg/%s.png" % bg_id)):
			return {"ok": false, "code": "incomplete", "reason": "Missing cached battle background '%s'." % bg_id, "manifest": doc}
	for hud_f in EmeraldBattleUiRef.REQUIRED_HUD_FILES:
		if not FileAccess.file_exists(budir.path_join("hud/" + hud_f)):
			return {"ok": false, "code": "incomplete", "reason": "Missing cached battle HUD '%s'." % hud_f, "manifest": doc}
	for anim_f in EmeraldBattleUiRef.REQUIRED_ANIM_FILES:
		if not FileAccess.file_exists(budir.path_join("anim/" + anim_f)):
			return {"ok": false, "code": "incomplete", "reason": "Missing cached battle animation '%s'." % anim_f, "manifest": doc}
	for part_f in EmeraldBattleUiRef.REQUIRED_PARTICLE_FILES:
		if not FileAccess.file_exists(budir.path_join("particles/" + part_f)):
			return {"ok": false, "code": "incomplete", "reason": "Missing cached battle particle '%s'." % part_f, "manifest": doc}
	for font_f in ["font_normal.png", "font_small.png", "font_metrics.json"]:
		if not FileAccess.file_exists(budir.path_join("font/" + font_f)):
			return {"ok": false, "code": "incomplete", "reason": "Missing cached Emerald font '%s'." % font_f, "manifest": doc}
	var audir := abs_dir.path_join("audio")
	if not FileAccess.file_exists(audir.path_join("audio_manifest.json")):
		return {"ok": false, "code": "incomplete", "reason": "Missing cached audio_manifest.json.", "manifest": doc}
	for bgm_f in GbaM4aRendererRef.REQUIRED_BGM_FILES:
		if not FileAccess.file_exists(audir.path_join("bgm/" + bgm_f)):
			return {"ok": false, "code": "incomplete", "reason": "Missing cached battle music '%s'." % bgm_f, "manifest": doc}
	for sfx_f in GbaM4aRendererRef.REQUIRED_SFX_FILES:
		if not FileAccess.file_exists(audir.path_join("sfx/" + sfx_f)):
			return {"ok": false, "code": "incomplete", "reason": "Missing cached battle SFX '%s'." % sfx_f, "manifest": doc}
	var cries_got := _count_numeric_wavs_in_range(audir.path_join("cries"), 1, NdsSdatCriesRef.EXPECTED_CRY_COUNT)
	if cries_got < NdsSdatCriesRef.EXPECTED_CRY_COUNT:
		return {"ok": false, "code": "incomplete", "reason": "Missing cached creature cries (%d/%d)." % [cries_got, NdsSdatCriesRef.EXPECTED_CRY_COUNT], "manifest": doc}
	for sub in ["front", "back", "front_shiny", "back_shiny"]:
		var got := _count_numeric_pngs_in_range(abs_dir.path_join("sprites").path_join(sub), 1, EXPECTED_BW_SPECIES_COUNT)
		if got < EXPECTED_BW_SPECIES_COUNT:
			return {"ok": false, "code": "incomplete", "reason": "Missing cached creature sprites (%s: %d/%d)." % [sub, got, EXPECTED_BW_SPECIES_COUNT], "manifest": doc}
	var box_got := _count_numeric_pngs_in_range(abs_dir.path_join("icons/pokemon_box"), 1, EXPECTED_BW_SPECIES_COUNT)
	if box_got < EXPECTED_BW_SPECIES_COUNT:
		return {"ok": false, "code": "incomplete", "reason": "Missing cached box icons (%d/%d)." % [box_got, EXPECTED_BW_SPECIES_COUNT], "manifest": doc}
	return {"ok": true, "code": "complete", "reason": "", "manifest": doc}


static func is_cache_complete(cache_dir: String = DEFAULT_CACHE_DIR) -> bool:
	return bool(validate_rom_import_cache(cache_dir).get("ok", false))


static func _close_job_handles(job: Dictionary, remove_staging: bool = false) -> void:
	if job.get("gba_rom", null) != null: job["gba_rom"].close(); job["gba_rom"] = null
	if job.get("bw_fh", null) != null: (job["bw_fh"] as FileAccess).close(); job["bw_fh"] = null
	if remove_staging and not str(job.get("staging_dir", "")).is_empty():
		DataPackImporterRef._remove_dir_recursive(str(job["staging_dir"])); job["staging_dir"] = ""


static func _fail_job(job: Dictionary, err: String) -> Dictionary:
	_close_job_handles(job, true); job["ok"] = false; job["done"] = true; job["error"] = sanitize_no_path_leak(err)
	return job


static func begin_unified_import(gba_path: String, bw_path: String, cache_dir: String = DEFAULT_CACHE_DIR, allow_test_user_dir: bool = false) -> Dictionary:
	var is_test := allow_test_user_dir or cache_dir.strip_edges().begins_with("user://test/")
	var gba_open := GbaRomRef.open_rom(gba_path, is_test, true)
	if not bool(gba_open.get("ok", false)):
		return {"ok": false, "done": true, "error": sanitize_no_path_leak(str(gba_open.get("error", "Invalid GBA ROM.")), [gba_path])}
	var bw_hdr := NdsFsRef.read_header(bw_path, true, is_test)
	if not bool(bw_hdr.get("ok", false)):
		gba_open["rom"].close(); return {"ok": false, "done": true, "error": sanitize_no_path_leak(str(bw_hdr.get("error", "Invalid DS ROM.")), [bw_path])}
	var bw_fh := FileAccess.open(str(bw_hdr["path"]), FileAccess.READ)
	if bw_fh == null: gba_open["rom"].close(); return {"ok": false, "done": true, "error": "Cannot open DS ROM file."}
	var fat := NdsFsRef.read_fat(bw_fh, int(bw_hdr["fat_offset"]), int(bw_hdr["fat_size"]))
	var sp_fid := NdsFsRef.resolve_archive_id(bw_fh, bw_hdr, fat, NdsFsRef.SPRITE_NARC_PATH, NdsFsRef.SPRITE_NARC_FALLBACK_ID)
	var box_fid := NdsFsRef.resolve_archive_id(bw_fh, bw_hdr, fat, NdsFsRef.BOX_ICON_NARC_PATH, NdsFsRef.BOX_ICON_NARC_FALLBACK_ID)
	if sp_fid < 0 or box_fid < 0:
		gba_open["rom"].close(); bw_fh.close(); return {"ok": false, "done": true, "error": "Could not locate sprite or box icon archives in DS ROM."}
	var sp_narc := NarcArchiveRef.parse(bw_fh, fat[sp_fid].x, fat[sp_fid].y)
	var box_narc := NarcArchiveRef.parse(bw_fh, fat[box_fid].x, fat[box_fid].y)
	var ncer_lz: Dictionary = NitroLzRef.decompress(sp_narc.read_subfile(bw_fh, 4)) if sp_narc != null else {}
	var ncer: Dictionary = Gen5CellsRef.parse_ncer(ncer_lz["data"]) if bool(ncer_lz.get("ok", false)) else {}
	var bpal_lz: Dictionary = NitroLzRef.decompress(box_narc.read_subfile(bw_fh, 0)) if box_narc != null else {}
	var box_pals: Array = NitroGfxRef.parse_nclr_multi(bpal_lz["data"], 8) if bool(bpal_lz.get("ok", false)) else []
	if sp_narc == null or sp_narc.file_count() < EXPECTED_BW_SPECIES_COUNT * 20 + 20 or box_narc == null or box_narc.file_count() <= 7 + EXPECTED_BW_SPECIES_COUNT * 2 or not bool(ncer.get("ok", false)) or (ncer.get("banks", []) as Array).is_empty() or box_pals.is_empty():
		gba_open["rom"].close(); bw_fh.close(); return {"ok": false, "done": true, "error": "Invalid or truncated sprite/icon archives in DS ROM."}
	var sdat_fid := NdsFsRef.resolve_sdat_id(bw_fh, bw_hdr, fat)
	var sdat_idx: Dictionary = NdsSdatCriesRef.parse_sdat_index_from_file(bw_fh, fat[sdat_fid].x, fat[sdat_fid].y - fat[sdat_fid].x) if (sdat_fid >= 0 and sdat_fid < fat.size()) else {}
	if not bool(sdat_idx.get("ok", false)) or (sdat_idx.get("spans", {}) as Dictionary).size() < NdsSdatCriesRef.EXPECTED_CRY_COUNT:
		gba_open["rom"].close(); bw_fh.close(); return {"ok": false, "done": true, "error": "Invalid or missing sound archive (/wb_sound_data.sdat) in DS ROM."}
	var item_prep := _prepare_bw_item_icon_import(bw_fh, bw_hdr, fat)
	if not bool(item_prep.get("ok", false)):
		gba_open["rom"].close(); bw_fh.close(); return {"ok": false, "done": true, "error": str(item_prep.get("error", "Failed to locate BW item icon table."))}
	var box_list := locate_bw_box_icon_palettes(item_prep["code_buffers"], (box_narc.file_count() - 7) / 2, box_pals.size())
	if not bool(box_list["ok"]):
		gba_open["rom"].close(); bw_fh.close(); return {"ok": false, "done": true, "error": str(box_list["error"])}
	var item_narc: Variant = item_prep["item_narc"]; var item_oams: Array = item_prep["item_oams"]; var item_entries: Array = item_prep["entries"]
	var staging_dir := _prepare_staging_dir(cache_dir)
	for sub in ["front", "back", "front_shiny", "back_shiny"]: DirAccess.make_dir_recursive_absolute(staging_dir.path_join("sprites").path_join(sub))
	DirAccess.make_dir_recursive_absolute(staging_dir.path_join("icons/pokemon_box"))
	DirAccess.make_dir_recursive_absolute(staging_dir.path_join("audio/sfx"))
	DirAccess.make_dir_recursive_absolute(staging_dir.path_join("audio/cries"))
	DataPackImporterRef._remove_dir_recursive(staging_dir.path_join("icons/items"))
	DirAccess.make_dir_recursive_absolute(staging_dir.path_join("icons/items/bw"))
	return {
		"ok": true, "done": false, "stage": "gba_tiles", "progress": 0.0, "stage_label": "Importing map tiles and field effects…",
		"cache_dir": cache_dir, "staging_dir": staging_dir, "gba_rom": gba_open["rom"], "bw_fh": bw_fh,
		"gba_meta": {"game_code": str(gba_open.get("game_code", "BPEE")), "sha1": str(gba_open.get("sha1", "")), "is_clean": bool(gba_open.get("is_clean", false))},
		"bw_meta": {"game_code": str(bw_hdr.get("game_code", "")), "title": str(bw_hdr.get("title", "")), "sha1": str(bw_hdr.get("sha1", "")), "status": str(bw_hdr.get("status", "clean")), "notice": str(bw_hdr.get("notice", ""))},
		"sp_narc": sp_narc, "box_narc": box_narc, "shared_oams": ncer["banks"][0], "box_palettes": box_pals, "box_palette_list": box_list["palettes"], "sdat_index": sdat_idx,
		"item_narc": item_narc, "item_oams": item_oams, "item_table_entries": item_entries, "failed_item_game_indices": [] as Array[int],
		"sprite_dex": 1, "box_dex": 1, "cry_dex": 1, "item_idx": 0, "bgm_idx": 0, "sfx_idx": 0,
		"front_decoded": 0, "back_decoded": 0, "box_icons_decoded": 0, "item_icons_decoded": 0, "cries_decoded": 0,
		"tile_res": {}, "battle_ui_res": {}, "bgm_entries": {}, "sfx_entries": {}, "audio_res": {},
	}


static func step_unified_import(job: Dictionary, batch_size: int = 16) -> Dictionary:
	if bool(job.get("done", true)): return job
	var stage := str(job.get("stage", "")); var staging_dir := str(job.get("staging_dir", ""))
	if stage == "gba_tiles":
		var build_res := TileAtlasBuilderRef.build_emerald_atlas(job.get("gba_rom", null), staging_dir)
		if not bool(build_res.get("ok", false)): return _fail_job(job, str(build_res.get("error", "Emerald tile build failed.")))
		if int(build_res.get("field_effects_written", 0)) < TileAtlasBuilderRef.EXPECTED_FIELD_EFFECT_FRAMES:
			return _fail_job(job, "Emerald field effects incomplete (%d/%d)." % [int(build_res.get("field_effects_written", 0)), TileAtlasBuilderRef.EXPECTED_FIELD_EFFECT_FRAMES])
		job["tile_res"] = build_res; job["stage"] = "gba_battle_ui"; job["progress"] = 10.0
		job["stage_label"] = "Importing Emerald battle UI and font…"
		return job
	if stage == "gba_battle_ui":
		var bu_res := EmeraldBattleUiRef.extract_battle_ui(job.get("gba_rom", null), staging_dir)
		if not bool(bu_res.get("ok", false)): return _fail_job(job, str(bu_res.get("error", "Emerald battle UI extraction failed.")))
		job["battle_ui_res"] = bu_res; job["stage"] = "gba_audio_bgm"; job["progress"] = 16.0
		job["stage_label"] = "Rendering Emerald battle music (0 / %d)…" % GbaM4aRendererRef.EXPECTED_BGM_COUNT
		return job
	if stage == "gba_audio_bgm":
		var cfg := GbaM4aRendererRef.load_audio_map_config()
		if cfg.is_empty(): return _fail_job(job, "Missing or malformed emerald_audio_map.json.")
		var keys := GbaM4aRendererRef.REQUIRED_BGM_KEYS
		var bi := int(job.get("bgm_idx", 0))
		if bi < keys.size():
			var bkey: String = str(keys[bi])
			var r_bgm := GbaM4aRendererRef.render_bgm_key(job.get("gba_rom", null), cfg, bkey, staging_dir)
			if not bool(r_bgm.get("ok", false)): return _fail_job(job, str(r_bgm.get("error", "Emerald BGM render failed.")))
			(job["bgm_entries"] as Dictionary)[bkey] = r_bgm
			bi += 1
			job["bgm_idx"] = bi
			job["progress"] = 16.0 + (float(bi) / float(keys.size())) * 8.0
			job["stage_label"] = "Rendering Emerald battle music (%d / %d)…" % [bi, keys.size()]
		if bi >= keys.size():
			job["stage"] = "gba_audio_sfx"; job["progress"] = 24.0
			job["stage_label"] = "Rendering Emerald battle SFX (0 / %d)…" % GbaM4aRendererRef.EXPECTED_SFX_COUNT
		return job
	if stage == "gba_audio_sfx":
		var cfg := GbaM4aRendererRef.load_audio_map_config()
		if cfg.is_empty(): return _fail_job(job, "Missing or malformed emerald_audio_map.json.")
		var skeys := GbaM4aRendererRef.REQUIRED_SFX_KEYS
		var si := int(job.get("sfx_idx", 0))
		var end_si := mini(skeys.size(), si + 6)
		for idx in range(si, end_si):
			var skey: String = str(skeys[idx])
			var r_sfx := GbaM4aRendererRef.render_sfx_key(job.get("gba_rom", null), cfg, skey, staging_dir)
			if not bool(r_sfx.get("ok", false)): return _fail_job(job, str(r_sfx.get("error", "Emerald SFX render failed.")))
			(job["sfx_entries"] as Dictionary)[skey] = r_sfx
		job["sfx_idx"] = end_si
		job["progress"] = 24.0 + (float(end_si) / float(skeys.size())) * 10.0
		job["stage_label"] = "Rendering Emerald battle SFX (%d / %d)…" % [end_si, skeys.size()]
		if end_si >= skeys.size():
			var sr := int(cfg.get("sample_rate", GbaM4aRendererRef.DEFAULT_SAMPLE_RATE))
			if job.get("gba_rom", null) != null: job["gba_rom"].close(); job["gba_rom"] = null
			job["audio_res"] = {"ok": true, "bgm_count": (job["bgm_entries"] as Dictionary).size(), "sfx_count": (job["sfx_entries"] as Dictionary).size(), "sample_rate": sr}
			job["stage"] = "bw_sprites"; job["progress"] = 34.0
			job["stage_label"] = "Importing creature sprites (0 / %d)…" % EXPECTED_BW_SPECIES_COUNT
		return job
	if stage == "bw_sprites":
		var fh: FileAccess = job["bw_fh"]; var sp_narc: Variant = job["sp_narc"]; var oams: Array = job["shared_oams"]
		var end_dex := mini(EXPECTED_BW_SPECIES_COUNT, int(job["sprite_dex"]) + maxi(1, batch_size) - 1)
		for dex in range(int(job["sprite_dex"]), end_dex + 1):
			var b := dex * 20
			var flz := NitroLzRef.decompress(sp_narc.read_subfile(fh, b + 0)); var blz := NitroLzRef.decompress(sp_narc.read_subfile(fh, b + 9))
			var pnlz := NitroLzRef.decompress(sp_narc.read_subfile(fh, b + 18)); var pslz := NitroLzRef.decompress(sp_narc.read_subfile(fh, b + 19))
			if not (bool(flz.get("ok", false)) and bool(blz.get("ok", false)) and bool(pnlz.get("ok", false)) and bool(pslz.get("ok", false))):
				return _fail_job(job, "LZ decompression failed for species #%d." % dex)
			var fcg := NitroGfxRef.parse_ncgr(flz["data"]); var bcg := NitroGfxRef.parse_ncgr(blz["data"])
			var pn := NitroGfxRef.parse_nclr(pnlz["data"]); var ps := NitroGfxRef.parse_nclr(pslz["data"])
			if not bool(fcg.get("ok", false)) or not bool(bcg.get("ok", false)) or pn.size() < 16 or ps.size() < 16:
				return _fail_job(job, "Sprite decode failed for species #%d." % dex)
			var fc := Gen5CellsRef.assemble_indexed_canvas(fcg["tile_bytes"], oams, 96, 96)
			var bc := Gen5CellsRef.assemble_indexed_canvas(bcg["tile_bytes"], oams, 96, 96)
			Gen5CellsRef.colorize_indexed_canvas(fc, pn, 96, 96).save_png(staging_dir.path_join("sprites/front/%d.png" % dex))
			Gen5CellsRef.colorize_indexed_canvas(bc, pn, 96, 96).save_png(staging_dir.path_join("sprites/back/%d.png" % dex))
			Gen5CellsRef.colorize_indexed_canvas(fc, ps, 96, 96).save_png(staging_dir.path_join("sprites/front_shiny/%d.png" % dex))
			Gen5CellsRef.colorize_indexed_canvas(bc, ps, 96, 96).save_png(staging_dir.path_join("sprites/back_shiny/%d.png" % dex))
			job["front_decoded"] = int(job["front_decoded"]) + 1; job["back_decoded"] = int(job["back_decoded"]) + 1
		job["sprite_dex"] = end_dex + 1; job["progress"] = 34.0 + (float(end_dex) / float(EXPECTED_BW_SPECIES_COUNT)) * 34.0
		job["stage_label"] = "Importing creature sprites (%d / %d)…" % [end_dex, EXPECTED_BW_SPECIES_COUNT]
		if end_dex >= EXPECTED_BW_SPECIES_COUNT:
			job["stage"] = "bw_box_icons"; job["stage_label"] = "Importing box icons (0 / %d)…" % EXPECTED_BW_SPECIES_COUNT
		return job
	if stage == "bw_box_icons":
		var fh: FileAccess = job["bw_fh"]; var box_dir := staging_dir.path_join("icons/pokemon_box")
		var end_dex := mini(EXPECTED_BW_SPECIES_COUNT, int(job["box_dex"]) + maxi(1, batch_size * 2) - 1)
		for dex in range(int(job["box_dex"]), end_dex + 1):
			if not _extract_box_icon_to_dir(fh, job["box_narc"], job["box_palettes"], job["box_palette_list"], dex, box_dir):
				return _fail_job(job, "Box icon decode failed for species #%d." % dex)
			job["box_icons_decoded"] = int(job["box_icons_decoded"]) + 1
		job["box_dex"] = end_dex + 1; job["progress"] = 68.0 + (float(end_dex) / float(EXPECTED_BW_SPECIES_COUNT)) * 12.0
		job["stage_label"] = "Importing box icons (%d / %d)…" % [end_dex, EXPECTED_BW_SPECIES_COUNT]
		if end_dex >= EXPECTED_BW_SPECIES_COUNT:
			job["stage"] = "bw_cries"; job["stage_label"] = "Importing creature cries (0 / %d)…" % NdsSdatCriesRef.EXPECTED_CRY_COUNT
		return job
	if stage == "bw_cries":
		var fh: FileAccess = job["bw_fh"]; var cries_dir := staging_dir.path_join("audio/cries")
		var end_dex := mini(NdsSdatCriesRef.EXPECTED_CRY_COUNT, int(job["cry_dex"]) + maxi(1, batch_size * 2) - 1)
		for dex in range(int(job["cry_dex"]), end_dex + 1):
			var cres := NdsSdatCriesRef.extract_cry_from_file(fh, job["sdat_index"] as Dictionary, dex, cries_dir)
			if not bool(cres.get("ok", false)):
				return _fail_job(job, "Cry decode failed for species #%d." % dex)
			job["cries_decoded"] = int(job["cries_decoded"]) + 1
		job["cry_dex"] = end_dex + 1; job["progress"] = 80.0 + (float(end_dex) / float(NdsSdatCriesRef.EXPECTED_CRY_COUNT)) * 13.0
		job["stage_label"] = "Importing creature cries (%d / %d)…" % [end_dex, NdsSdatCriesRef.EXPECTED_CRY_COUNT]
		if end_dex >= NdsSdatCriesRef.EXPECTED_CRY_COUNT:
			var table_entries: Array = job.get("item_table_entries", [])
			job["stage"] = "bw_item_icons" if (not table_entries.is_empty() and job["item_narc"] != null) else "finalize"
			job["stage_label"] = "Importing item icons…" if job["stage"] == "bw_item_icons" else "Verifying imported cache…"
		return job
	if stage == "bw_item_icons":
		var fh: FileAccess = job["bw_fh"]; var item_narc: Variant = job["item_narc"]; var entries: Array = job["item_table_entries"]
		var failed_list: Array[int] = job["failed_item_game_indices"]
		var bw_icons_dir := staging_dir.path_join("icons/items/bw")
		var end_idx := mini(entries.size() - 1, int(job["item_idx"]) + maxi(1, batch_size * 4) - 1)
		for idx in range(int(job["item_idx"]), end_idx + 1):
			var entry: Vector2i = entries[idx]
			var icon_img := _decode_bw_item_icon_entry(fh, item_narc, job["item_oams"], entry.x, entry.y)
			if icon_img == null:
				failed_list.append(idx + 1)
				continue
			icon_img.save_png(bw_icons_dir.path_join(bw_item_icon_file_name(idx)))
			job["item_icons_decoded"] = int(job["item_icons_decoded"]) + 1
		job["item_idx"] = end_idx + 1; job["progress"] = 93.0 + (float(end_idx + 1) / float(maxi(1, entries.size()))) * 5.0
		if end_idx + 1 >= entries.size(): job["stage"] = "finalize"; job["stage_label"] = "Verifying imported cache…"
		return job
	if stage == "finalize":
		_close_job_handles(job, false)
		var val_res := validate_rom_staging(staging_dir)
		if not bool(val_res.get("ok", false)): return _fail_job(job, str(val_res.get("error", "ROM cache validation failed.")))
		var gm: Dictionary = job["gba_meta"]; var bm: Dictionary = job["bw_meta"]; var tr: Dictionary = job["tile_res"]; var bur: Dictionary = job.get("battle_ui_res", {}); var aur: Dictionary = job.get("audio_res", {})
		var au_sr := int(aur.get("sample_rate", GbaM4aRendererRef.DEFAULT_SAMPLE_RATE))
		if not GbaM4aRendererRef.write_audio_manifest(staging_dir, au_sr, job["bgm_entries"] as Dictionary, job["sfx_entries"] as Dictionary, {"count": int(job.get("cries_decoded", 0)), "range": "1..649"}):
			return _fail_job(job, "Failed to write audio/audio_manifest.json.")
		var now_iso := Time.get_datetime_string_from_system(true) + "Z"
		var manifest := _read_manifest_or_default(staging_dir)
		if manifest.get("dataPack", null) == null: manifest["importerVersion"] = IMPORTER_VERSION
		manifest["tiles"] = {"format": "emerald_v1", "gameCode": str(gm["game_code"]), "sha1": str(gm["sha1"]), "isClean": bool(gm["is_clean"]), "tilesWritten": int(tr.get("tiles_written", 0))}
		manifest["rom"] = {"gameCode": str(bm["game_code"]), "title": str(bm["title"]), "sha1": str(bm["sha1"]), "status": str(bm["status"]), "notice": str(bm["notice"]), "importedAt": now_iso, "frontSpritesDecoded": int(job["front_decoded"]), "backSpritesDecoded": int(job["back_decoded"]), "boxIconsDecoded": int(job["box_icons_decoded"]), "itemIconsDecoded": int(job["item_icons_decoded"]), "failedItemGameIndices": job.get("failed_item_game_indices", []), "criesDecoded": int(job.get("cries_decoded", 0))}
		if not DataPackImporterRef._write_json_file(staging_dir.path_join("manifest.json"), manifest): return _fail_job(job, "Failed to write manifest.json.")
		var rom_import_doc := {
			"importer_version": IMPORTER_VERSION, "imported_at": now_iso,
			"sources": {"gba": {"game_code": str(gm["game_code"]), "sha1": str(gm["sha1"]), "is_clean": bool(gm["is_clean"])}, "bw": {"game_code": str(bm["game_code"]), "sha1": str(bm["sha1"]), "status": str(bm["status"])}},
			"categories": {
				"map_tiles": {"count": int(tr.get("tiles_written", 0)), "indoor_count": int(tr.get("indoor_tiles_written", 0)), "outdoor_fx_count": int(tr.get("outdoor_fx_written", 0)), "people_count": int(tr.get("people_written", 0)), "player_count": int(tr.get("player_written", 0)), "atlases": REQUIRED_MAP_TILE_ATLAS_STEMS.size(), "game_code": str(gm["game_code"])},
				"field_effects": {"count": int(tr.get("field_effects_written", 0)), "atlases": REQUIRED_FIELD_EFFECT_ATLAS_STEMS.size(), "game_code": str(gm["game_code"])},
				"battle_ui": {"backgrounds": int(bur.get("backgrounds", 0)), "hud_assets": int(bur.get("hud_assets", 0)), "font_sheets": int(bur.get("font_sheets", 0)), "anim_assets": int(bur.get("anim_assets", 0)), "particles": int(bur.get("particles", 0)), "game_code": str(gm["game_code"])},
				"audio": {"bgm_count": int(aur.get("bgm_count", 0)), "sfx_count": int(aur.get("sfx_count", 0)), "cries_count": int(job.get("cries_decoded", 0)), "sample_rate": au_sr, "game_code": str(gm["game_code"]), "gba_game_code": str(gm["game_code"]), "bw_game_code": str(bm["game_code"])},
				"pokemon_sprites": {"count": int(job["front_decoded"]), "variants": EXPECTED_BW_SPRITE_VARIANTS, "files": int(job["front_decoded"]) * EXPECTED_BW_SPRITE_VARIANTS, "game_code": str(bm["game_code"])},
				"pokemon_box_icons": {"count": int(job["box_icons_decoded"]), "game_code": str(bm["game_code"])},
			},
			"optional_categories": {"item_icons": {"count": int(job["item_icons_decoded"]), "failed_game_indices": job.get("failed_item_game_indices", []), "game_code": str(bm["game_code"])}},
		}
		if not write_rom_import_manifest_atomic(staging_dir, rom_import_doc): return _fail_job(job, "Failed to write rom_import.json.")
		if not _promote_staging_dir(staging_dir, str(job["cache_dir"])): return _fail_job(job, "Failed to promote imported ROM cache directory.")
		var adb := load("res://rom/asset_db.gd")
		if adb != null: adb.call("clear_memory_cache")
		job["ok"] = true; job["done"] = true; job["progress"] = 100.0; job["stage_label"] = "Import complete!"; job["manifest"] = rom_import_doc
		return job
	return _fail_job(job, "Unknown import stage.")


static func import_all_roms(gba_path: String, bw_path: String, cache_dir: String = DEFAULT_CACHE_DIR, progress_cb: Callable = Callable(), allow_test_user_dir: bool = false) -> Dictionary:
	var job := begin_unified_import(gba_path, bw_path, cache_dir, allow_test_user_dir)
	if not bool(job.get("ok", false)): return job
	if progress_cb.is_valid(): progress_cb.call(0.0, str(job.get("stage_label", "")))
	while not bool(job.get("done", false)):
		step_unified_import(job, 32)
		if progress_cb.is_valid(): progress_cb.call(float(job.get("progress", 0.0)), str(job.get("stage_label", "")))
	if not bool(job.get("ok", false)): return {"ok": false, "error": str(job.get("error", "Unified ROM import failed."))}
	return {
		"ok": true, "cache_dir": cache_dir, "manifest": job.get("manifest", {}),
		"front_sprites_decoded": int(job.get("front_decoded", 0)), "back_sprites_decoded": int(job.get("back_decoded", 0)),
		"box_icons_decoded": int(job.get("box_icons_decoded", 0)), "item_icons_decoded": int(job.get("item_icons_decoded", 0)),
		"failed_item_game_indices": job.get("failed_item_game_indices", []),
		"tiles_written": int((job.get("tile_res", {}) as Dictionary).get("tiles_written", 0)),
		"field_effects_written": int((job.get("tile_res", {}) as Dictionary).get("field_effects_written", 0)),
		"audio_bgm_count": int((job.get("audio_res", {}) as Dictionary).get("bgm_count", 0)),
		"audio_sfx_count": int((job.get("audio_res", {}) as Dictionary).get("sfx_count", 0)),
		"audio_cries_count": int(job.get("cries_decoded", 0)),
	}
