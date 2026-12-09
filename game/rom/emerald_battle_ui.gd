class_name EmeraldBattleUi
extends RefCounted

## Extracts Emerald battle terrains, stadium_ghost, HP boxes, bars, status icons,
## textboxes, 9-slice window frame, and bitmap fonts from BPEE into <dir>/battle_ui/ (Item 127a).

const Gen3TilesRef := preload("res://rom/gen3_tiles.gd")
const MAP_CONFIG_PATH := "res://config/emerald_battle_ui_map.json"
const EXPECTED_BACKGROUNDS := 11
const EXPECTED_HUD_ASSETS := 34
const EXPECTED_FONT_SHEETS := 2
const TRAINER_FRONT_COUNT := 93
const EXPECTED_ANIM_ASSETS := 17 + TRAINER_FRONT_COUNT
const EXPECTED_PARTICLE_ASSETS := 20
const ROM_ADDR_BASE := 0x08000000
const TRAINER_FRONT_TILE_SIZES := [0x800, 0x1000]
const TRAINER_FRONT_PAL_BYTES := 0x20
const BALL_ITEM_TO_EMERALD_INDEX: Dictionary = {
	4: 0, 3: 1, 5: 2, 2: 3, 1: 4, 6: 5, 7: 6, 8: 7, 9: 8, 10: 9, 11: 10, 12: 11,
}
const REQUIRED_PARTICLE_FILES := [
	"impact_splat.png", "heavy_impact.png", "cut_arc.png", "wind_wave.png", "violet_flame.png",
	"earth_shard.png", "boulder.png", "jagged_spark.png", "dark_orb.png", "flame_burst.png",
	"water_drop.png", "leaf_flutter.png", "bolt_strike.png", "psy_ring.png", "frost_shard.png",
	"spirit_flame.png", "dark_smoke.png", "shimmer.png", "star_flare.png", "pulse_ring.png",
]
const BASE_REQUIRED_ANIM_FILES := [
	"trainer_back_0.png", "trainer_back_1.png",
	"ball_0.png", "ball_1.png", "ball_2.png", "ball_3.png", "ball_4.png", "ball_5.png",
	"ball_6.png", "ball_7.png", "ball_8.png", "ball_9.png", "ball_10.png", "ball_11.png",
	"capture_star.png", "stat_up.png", "stat_down.png",
]
static var REQUIRED_ANIM_FILES: Array[String] = build_required_anim_files(TRAINER_FRONT_COUNT)
const REQUIRED_HUD_FILES := [
	"hpbox_player.png", "hpbox_opponent.png", "hp_label.png",
	"hp_bar_green.png", "hp_bar_yellow.png", "hp_bar_red.png", "exp_bar.png", "caught_ball.png",
	"status_psn.png", "status_par.png", "status_slp.png", "status_frz.png", "status_brn.png", "status_tox.png",
	"textbox_msg.png", "textbox_action.png", "textbox_moves.png", "cursor_arrow.png", "window_frame.png",
	"party_bg.png", "party_slot_lead_normal.png", "party_slot_lead_selected.png",
	"party_slot_lead_fainted.png", "party_slot_lead_fainted_selected.png",
	"party_slot_bench_normal.png", "party_slot_bench_selected.png",
	"party_slot_bench_fainted.png", "party_slot_bench_fainted_selected.png",
	"party_slot_bench_empty.png", "party_cancel_normal.png", "party_cancel_selected.png",
	"bag_bg.png", "bag_pouch_balls.png", "bag_pouch_medicine.png",
]
const REQUIRED_BG_IDS := [
	"grass", "long_grass", "sand", "underwater", "water",
	"pond", "mountain", "cave", "building", "plain", "stadium_ghost",
]


static func build_required_anim_files(trainer_front_count: int = TRAINER_FRONT_COUNT) -> Array[String]:
	var out: Array[String] = []
	for fn in BASE_REQUIRED_ANIM_FILES:
		out.append(str(fn))
	for i in range(maxi(0, trainer_front_count)):
		out.append("trainer_front_%03d.png" % i)
	return out


static func _read_u16_le(buf: PackedByteArray, off: int) -> int:
	return int(buf[off]) | (int(buf[off + 1]) << 8)


static func _read_u32_le(buf: PackedByteArray, off: int) -> int:
	return int(buf[off]) | (int(buf[off + 1]) << 8) | (int(buf[off + 2]) << 16) | (int(buf[off + 3]) << 24)


static func _validate_and_decode_trainer_fronts(rom: Variant, tf_cfg: Dictionary) -> Dictionary:
	if rom == null:
		return {"ok": false, "error": "Missing GBA ROM for trainer fronts."}
	if not tf_cfg.has("table") or not tf_cfg.has("palette_table") or not tf_cfg.has("count"):
		return {"ok": false, "error": "Missing trainer_fronts table config."}
	var table_off := int(tf_cfg.get("table", -1))
	var pal_table_off := int(tf_cfg.get("palette_table", -1))
	var count := int(tf_cfg.get("count", 0))
	var rom_size := int(rom.get("file_size")) if rom.get("file_size") != null else 0
	if count <= 0:
		return {"ok": false, "error": "Invalid trainer_fronts count %d." % count}
	if rom_size <= 0:
		return {"ok": false, "error": "Invalid ROM size %d for trainer fronts." % rom_size}
	var table_bytes := count * 8
	if table_off < 0 or table_off + table_bytes > rom_size:
		return {"ok": false, "error": "Trainer fronts sprite table 0x%x (+%d) out of ROM bounds (%d)." % [table_off, table_bytes, rom_size]}
	if pal_table_off < 0 or pal_table_off + table_bytes > rom_size:
		return {"ok": false, "error": "Trainer fronts palette table 0x%x (+%d) out of ROM bounds (%d)." % [pal_table_off, table_bytes, rom_size]}
	var sp_tbl: PackedByteArray = rom.read_bytes(table_off, table_bytes)
	var pal_tbl: PackedByteArray = rom.read_bytes(pal_table_off, table_bytes)
	if sp_tbl.size() != table_bytes or pal_tbl.size() != table_bytes:
		return {"ok": false, "error": "Truncated trainer fronts tables (got %d/%d bytes)." % [sp_tbl.size(), pal_tbl.size()]}
	var decoded: Array[Dictionary] = []
	for i in range(count):
		var eoff := i * 8
		var sp_ptr := _read_u32_le(sp_tbl, eoff)
		var sp_size := _read_u16_le(sp_tbl, eoff + 4)
		var sp_tag := _read_u16_le(sp_tbl, eoff + 6)
		if sp_tag != i:
			return {"ok": false, "error": "Trainer front #%d sprite tag mismatch (got %d, expected %d)." % [i, sp_tag, i]}
		if not (sp_size in TRAINER_FRONT_TILE_SIZES):
			return {"ok": false, "error": "Trainer front #%d invalid sprite size 0x%x (expected 0x800 or 0x1000)." % [i, sp_size]}
		var sp_off := sp_ptr - ROM_ADDR_BASE
		if sp_ptr < ROM_ADDR_BASE or sp_off < 0 or sp_off + 4 > rom_size:
			return {"ok": false, "error": "Trainer front #%d sprite pointer 0x%08x out of ROM bounds." % [i, sp_ptr]}
		var pal_ptr := _read_u32_le(pal_tbl, eoff)
		var pal_tag := _read_u16_le(pal_tbl, eoff + 4)
		if pal_tag != i:
			return {"ok": false, "error": "Trainer front #%d palette tag mismatch (got %d, expected %d)." % [i, pal_tag, i]}
		var pal_off := pal_ptr - ROM_ADDR_BASE
		if pal_ptr < ROM_ADDR_BASE or pal_off < 0 or pal_off + 4 > rom_size:
			return {"ok": false, "error": "Trainer front #%d palette pointer 0x%08x out of ROM bounds." % [i, pal_ptr]}
		var tiles := _lz(rom, sp_off)
		if not (tiles.size() in TRAINER_FRONT_TILE_SIZES) or tiles.size() > sp_size:
			return {"ok": false, "error": "Trainer front #%d tiles decompressed to %d bytes (invalid for table size %d)." % [i, tiles.size(), sp_size]}
		var pal_bytes := _lz(rom, pal_off)
		if pal_bytes.size() != TRAINER_FRONT_PAL_BYTES:
			return {"ok": false, "error": "Trainer front #%d palette decompressed to %d bytes (expected %d)." % [i, pal_bytes.size(), TRAINER_FRONT_PAL_BYTES]}
		var pals := _parse_palettes_bytes(pal_bytes)
		if pals.is_empty():
			return {"ok": false, "error": "Trainer front #%d palette parse failed." % i}
		decoded.append({"index": i, "tiles": tiles, "pal": pals[0]})
	return {"ok": true, "entries": decoded}


static func extract_trainer_fronts(rom: Variant, tf_cfg: Dictionary, anim_dir: String, pre_decoded: Array = []) -> Dictionary:
	var entries: Array = pre_decoded
	if entries.is_empty():
		var vres := _validate_and_decode_trainer_fronts(rom, tf_cfg)
		if not bool(vres.get("ok", false)):
			return vres
		entries = vres["entries"] as Array
	DirAccess.make_dir_recursive_absolute(anim_dir)
	var count := 0
	for item_v in entries:
		var item: Dictionary = item_v as Dictionary
		var idx := int(item["index"])
		var img := _render_oam_64x64_frame(item["tiles"] as PackedByteArray, item["pal"] as Array, 0)
		var err := img.save_png(anim_dir.path_join("trainer_front_%03d.png" % idx))
		if err != OK:
			return {"ok": false, "error": "Failed to write trainer_front_%03d.png (err=%d)." % [idx, err]}
		count += 1
	return {"ok": true, "count": count}


static func _parse_palettes_bytes(raw: PackedByteArray) -> Array:
	var pals: Array = []
	for p in range(raw.size() / 32):
		var pal: Array[Color] = []; var base := p * 32
		for c in range(16): pal.append(Gen3TilesRef.bgr555_to_color(int(raw[base + c * 2]) | (int(raw[base + c * 2 + 1]) << 8)))
		pals.append(pal)
	return pals

static func _render_tilemap(tiles: PackedByteArray, tmap: PackedByteArray, pals: Array, pal_base: int, sb: int, row0: int, nrows: int, ncols: int, bg_col: Variant) -> Image:
	var img := Image.create(ncols * 8, nrows * 8, false, Image.FORMAT_RGBA8); var tr := (bg_col == null)
	img.fill(Color(0, 0, 0, 0) if tr else (bg_col as Color))
	for r in range(nrows):
		var row_off := sb * 2048 + (row0 + r) * 64
		for c in range(ncols):
			var off := row_off + c * 2
			if off + 1 >= tmap.size(): continue
			var entry := int(tmap[off]) | (int(tmap[off + 1]) << 8); var pidx := ((entry >> 12) & 0x0F) - pal_base
			if pidx >= 0 and pidx < pals.size():
				Gen3TilesRef._blit_4bpp_tile(img, tiles, (entry & 0x3FF) * 32, pals[pidx], c * 8, r * 8, ((entry >> 10) & 1) != 0, ((entry >> 11) & 1) != 0, tr)
	return img

static func _extract_platform_cutout(img_sb0: Image, img_sb1: Image, rect: Rect2i) -> Image:
	var out := Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8); out.fill(Color(0, 0, 0, 0))
	for ry in range(rect.size.y):
		var sy := rect.position.y + ry; var min_x := rect.size.x; var max_x := -1
		for rx in range(rect.size.x):
			if img_sb0.get_pixel(rect.position.x + rx, sy) != img_sb1.get_pixel(rect.position.x + rx, sy):
				min_x = mini(min_x, rx); max_x = maxi(max_x, rx)
		for rx in range(min_x, max_x + 1): out.set_pixel(rx, ry, img_sb0.get_pixel(rect.position.x + rx, sy))
	return out

static func _render_oam_pair(tiles: PackedByteArray, pal: Array, rows: int) -> Image:
	var img := Image.create(128, rows * 8, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	for half in range(2):
		for ty in range(rows):
			for tx in range(8): Gen3TilesRef._blit_4bpp_tile(img, tiles, (half * 8 * rows + ty * 8 + tx) * 32, pal, half * 64 + tx * 8, ty * 8, false, false, true)
	return img

static func _render_tile_strip(tiles: PackedByteArray, tile_indices: Array, pal: Array, transparent_idx: int = 0) -> Image:
	var img := Image.create(tile_indices.size() * 8, 8, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	for i in range(tile_indices.size()):
		var t_off := int(tile_indices[i]) * 32
		if t_off < 0 or t_off + 32 > tiles.size(): continue
		for y in range(8):
			for x in range(8):
				var b := int(tiles[t_off + y * 4 + (x >> 1)]); var ci := (b & 0x0F) if (x & 1) == 0 else (b >> 4)
				if ci != transparent_idx: img.set_pixel(i * 8 + x, y, pal[ci])
	return img

static func _decode_latfont_sheet(glyph_bytes: PackedByteArray, glyph_count: int) -> Image:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	var fg := Color8(255, 255, 255, 255); var sh := Color8(128, 128, 128, 255)
	const SUB_OFFS := [Vector2i(0, 0), Vector2i(8, 0), Vector2i(0, 8), Vector2i(8, 8)]
	for code in range(mini(glyph_count, 256)):
		var gbase := code * 64
		if gbase + 64 > glyph_bytes.size(): break
		var dst_x := (code % 16) * 16; var dst_y := (code / 16) * 16
		for st in range(4):
			var st_off := gbase + st * 16; var so: Vector2i = SUB_OFFS[st]
			for y in range(8):
				var word := int(glyph_bytes[st_off + y * 2]) | (int(glyph_bytes[st_off + y * 2 + 1]) << 8)
				for x in range(8):
					var px := (word >> ((7 - x) * 2)) & 3
					if px == 1: img.set_pixel(dst_x + so.x + x, dst_y + so.y + y, fg)
					elif px == 2: img.set_pixel(dst_x + so.x + x, dst_y + so.y + y, sh)
	return img

static func _render_u8_tilegrid(tiles: PackedByteArray, idx_bytes: PackedByteArray, pal: Array, ncols: int, nrows: int) -> Image:
	var img := Image.create(ncols * 8, nrows * 8, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	for r in range(nrows):
		for c in range(ncols):
			var k := r * ncols + c
			if k < idx_bytes.size():
				Gen3TilesRef._blit_4bpp_tile(img, tiles, int(idx_bytes[k]) * 32, pal, c * 8, r * 8, false, false, true)
	return img

static func _render_u16_tilegrid(tiles: PackedByteArray, raw_u16: PackedByteArray, pal: Array, ncols: int, nrows: int) -> Image:
	var img := Image.create(ncols * 8, nrows * 8, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	for r in range(nrows):
		for c in range(ncols):
			var off := (r * ncols + c) * 2
			if off + 1 >= raw_u16.size(): continue
			var e := int(raw_u16[off]) | (int(raw_u16[off + 1]) << 8)
			Gen3TilesRef._blit_4bpp_tile(img, tiles, (e & 0x3FF) * 32, pal, c * 8, r * 8, ((e >> 10) & 1) != 0, ((e >> 11) & 1) != 0, true)
	return img

static func _render_oam_64x64_frame(tiles: PackedByteArray, pal: Array, frame_idx: int) -> Image:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	var base_tile := frame_idx * 64
	for ty in range(8):
		for tx in range(8):
			Gen3TilesRef._blit_4bpp_tile(img, tiles, (base_tile + ty * 8 + tx) * 32, pal, tx * 8, ty * 8, false, false, true)
	return img

static func _extract_party_and_bag_ui(rom: Variant, cfg: Dictionary, hud_dir: String) -> Dictionary:
	var pm: Dictionary = cfg.get("party_menu", {}); var bm: Dictionary = cfg.get("bag_menu", {})
	var pm_tiles := _lz(rom, int(pm.get("tiles", 0))); var pm_map := _lz(rom, int(pm.get("map", 0))); var pm_pal_b := _lz(rom, int(pm.get("pal", 0)))
	var lead_tm: PackedByteArray = rom.read_bytes(int(pm.get("lead_tilemap", 0)), 70)
	var bench_tm: PackedByteArray = rom.read_bytes(int(pm.get("bench_tilemap", 0)), 54)
	var empty_tm: PackedByteArray = rom.read_bytes(int(pm.get("bench_empty_tilemap", 0)), 54)
	var csel_tm: PackedByteArray = rom.read_bytes(int(pm.get("cancel_selected_tilemap", 0)), 28)
	var cnorm_tm: PackedByteArray = rom.read_bytes(int(pm.get("cancel_normal_tilemap", 0)), 28)
	if pm_tiles.is_empty() or pm_map.size() < 2048 or pm_pal_b.size() < 352 or lead_tm.size() < 70 or bench_tm.size() < 54 or empty_tm.size() < 54 or csel_tm.size() < 28 or cnorm_tm.size() < 28:
		return {"ok": false, "error": "Failed to decompress Emerald party menu graphics."}
	var pm_pals := _parse_palettes_bytes(pm_pal_b)
	var pm_bg := _render_tilemap(pm_tiles, pm_map, pm_pals, 0, 0, 0, 20, 30, pm_pals[0][0])
	# Clear baked cancel pill cells (rows 17..18, cols 23..29 + left shadow col 22 row 18) with bg tile 14 (pal 1).
	for cr in [17, 18]:
		for cc in range(23, 30):
			Gen3TilesRef._blit_4bpp_tile(pm_bg, pm_tiles, 14 * 32, pm_pals[1], cc * 8, cr * 8, false, false, false)
	Gen3TilesRef._blit_4bpp_tile(pm_bg, pm_tiles, 14 * 32, pm_pals[1], 22 * 8, 18 * 8, false, false, false)
	var count := 0
	pm_bg.save_png(hud_dir.path_join("party_bg.png")); count += 1
	for spec in [["party_slot_lead_normal.png", 3], ["party_slot_lead_selected.png", 7], ["party_slot_lead_fainted.png", 5], ["party_slot_lead_fainted_selected.png", 9]]:
		_render_u8_tilegrid(pm_tiles, lead_tm, pm_pals[int(spec[1])], 10, 7).save_png(hud_dir.path_join(str(spec[0]))); count += 1
	for spec in [["party_slot_bench_normal.png", 3], ["party_slot_bench_selected.png", 7], ["party_slot_bench_fainted.png", 5], ["party_slot_bench_fainted_selected.png", 9]]:
		_render_u8_tilegrid(pm_tiles, bench_tm, pm_pals[int(spec[1])], 18, 3).save_png(hud_dir.path_join(str(spec[0]))); count += 1
	_render_u8_tilegrid(pm_tiles, empty_tm, pm_pals[1], 18, 3).save_png(hud_dir.path_join("party_slot_bench_empty.png")); count += 1
	_render_u16_tilegrid(pm_tiles, cnorm_tm, pm_pals[1], 7, 2).save_png(hud_dir.path_join("party_cancel_normal.png")); count += 1
	_render_u16_tilegrid(pm_tiles, csel_tm, pm_pals[2], 7, 2).save_png(hud_dir.path_join("party_cancel_selected.png")); count += 1

	var bm_tiles := _lz(rom, int(bm.get("tiles", 0))); var bm_map := _lz(rom, int(bm.get("map", 0))); var bm_pal_b := _lz(rom, int(bm.get("pal_male", 0)))
	var pouch_tiles := _lz(rom, int(bm.get("pouch_male_tiles", 0))); var pouch_pal_b := _lz(rom, int(bm.get("pouch_pal", 0)))
	if bm_tiles.is_empty() or bm_map.size() < 2048 or bm_pal_b.size() < 64 or pouch_tiles.size() < 6 * 2048 or pouch_pal_b.size() < 32:
		return {"ok": false, "error": "Failed to decompress Emerald bag screen graphics."}
	var bm_pals := _parse_palettes_bytes(bm_pal_b); var pouch_pal: Array = _parse_palettes_bytes(pouch_pal_b)[0]
	var bm_bg := _render_tilemap(bm_tiles, bm_map, bm_pals, 0, 0, 0, 20, 30, bm_pals[0][0])
	# Replace 5-pocket dot row (row 3, cols 5..9) with stripe tile 2 (pal 0) for our 2-pocket tabs.
	for cc in range(5, 10):
		Gen3TilesRef._blit_4bpp_tile(bm_bg, bm_tiles, 2 * 32, bm_pals[0], cc * 8, 24, false, false, false)
	bm_bg.save_png(hud_dir.path_join("bag_bg.png")); count += 1
	_render_oam_64x64_frame(pouch_tiles, pouch_pal, int(bm.get("pouch_balls_frame", 3))).save_png(hud_dir.path_join("bag_pouch_balls.png")); count += 1
	_render_oam_64x64_frame(pouch_tiles, pouch_pal, int(bm.get("pouch_medicine_frame", 1))).save_png(hud_dir.path_join("bag_pouch_medicine.png")); count += 1
	return {"ok": true, "count": count}


static func _render_stat_mask_32x32(tiles: PackedByteArray, tmap: PackedByteArray, pal: Array) -> Image:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	for ty in range(4):
		for tx in range(4):
			var off := (ty * 32 + tx) * 2
			if off + 1 >= tmap.size(): continue
			var e := int(tmap[off]) | (int(tmap[off + 1]) << 8)
			var tid := (e & 0x3FF) * 32; var hf := ((e >> 10) & 1) != 0; var vf := ((e >> 11) & 1) != 0
			for py in range(8):
				var ry := (7 - py) if vf else py
				for px in range(8):
					var rx := (7 - px) if hf else px
					var b := int(tiles[tid + ry * 4 + (rx >> 1)])
					var ci := (b & 0x0F) if (rx & 1) == 0 else (b >> 4)
					if ci == 0: continue
					var col: Color = pal[ci] if ci < pal.size() else Color.WHITE
					col.a = 0.22 if ci == 4 else (1.0 if ci <= 3 else 0.78)
					img.set_pixel(tx * 8 + px, ty * 8 + py, col)
	return img


static func _extract_anim_assets(rom: Variant, cfg: Dictionary, anim_dir: String, pre_decoded_fronts: Array = []) -> Dictionary:
	var acfg: Dictionary = cfg.get("anim_assets", {})
	var count := 0
	for tb_v in (acfg.get("trainer_backs", []) as Array):
		var tb: Dictionary = tb_v; var frames := maxi(1, int(tb.get("frames", 4)))
		var tbytes: PackedByteArray = rom.read_bytes(int(tb.get("tiles", 0)), frames * 2048)
		var pbytes := _lz(rom, int(tb.get("pal", 0)))
		if tbytes.size() < frames * 2048 or pbytes.size() < 32:
			return {"ok": false, "error": "Failed to read Emerald trainer back '%s'." % str(tb.get("id", ""))}
		var pal: Array = _parse_palettes_bytes(pbytes)[0]
		var sheet := Image.create(frames * 64, 64, false, Image.FORMAT_RGBA8); sheet.fill(Color(0, 0, 0, 0))
		for fi in range(frames):
			var fimg := _render_oam_64x64_frame(tbytes, pal, fi)
			sheet.blit_rect(fimg, Rect2i(0, 0, 64, 64), Vector2i(fi * 64, 0))
		sheet.save_png(anim_dir.path_join(str(tb.get("id", "trainer_back_0")) + ".png")); count += 1
	for b_v in (acfg.get("balls", []) as Array):
		var bd: Dictionary = b_v; var btiles := _lz(rom, int(bd.get("tiles", 0))); var bpal_b := _lz(rom, int(bd.get("pal", 0)))
		if btiles.size() < 384 or bpal_b.size() < 32:
			return {"ok": false, "error": "Failed to decompress Emerald ball #%d." % int(bd.get("index", 0))}
		var bpal: Array = _parse_palettes_bytes(bpal_b)[0]
		var bimg := Image.create(48, 16, false, Image.FORMAT_RGBA8); bimg.fill(Color(0, 0, 0, 0))
		var f2_nz := false
		for bi in range(256, 384):
			if btiles[bi] != 0: f2_nz = true; break
		for fi in range(3):
			var src_f := fi if (fi < 2 or f2_nz) else 1
			for ty in range(2):
				for tx in range(2):
					Gen3TilesRef._blit_4bpp_tile(bimg, btiles, (src_f * 4 + ty * 2 + tx) * 32, bpal, fi * 16 + tx * 8, ty * 8, false, false, true)
		bimg.save_png(anim_dir.path_join("ball_%d.png" % int(bd.get("index", 0)))); count += 1
	var cs: Dictionary = acfg.get("capture_star", {})
	var cs_tiles := _lz(rom, int(cs.get("tiles", 0))); var cs_pal_b := _lz(rom, int(cs.get("pal", 0)))
	if cs_tiles.size() < 192 or cs_pal_b.size() < 32:
		return {"ok": false, "error": "Failed to decompress Emerald capture star."}
	var cs_pal: Array = _parse_palettes_bytes(cs_pal_b)[0]
	var cs_img := Image.create(24, 16, false, Image.FORMAT_RGBA8); cs_img.fill(Color(0, 0, 0, 0))
	for sp in [[0, 0, 0], [1, 8, 0], [2, 0, 8], [3, 8, 8], [4, 16, 0], [5, 16, 8]]:
		Gen3TilesRef._blit_4bpp_tile(cs_img, cs_tiles, int(sp[0]) * 32, cs_pal, int(sp[1]), int(sp[2]), false, false, true)
	cs_img.save_png(anim_dir.path_join("capture_star.png")); count += 1
	var sm: Dictionary = acfg.get("stat_masks", {})
	var sm_tiles := _lz(rom, int(sm.get("tiles", 0))); var sm_up := _lz(rom, int(sm.get("map_up", 0)))
	var sm_dn := _lz(rom, int(sm.get("map_down", 0))); var sm_pal_b := _lz(rom, int(sm.get("pal", 0)))
	if sm_tiles.size() < 2048 or sm_up.size() < 2048 or sm_dn.size() < 2048 or sm_pal_b.size() < 32:
		return {"ok": false, "error": "Failed to decompress Emerald stat mask graphics."}
	var sm_pal: Array = _parse_palettes_bytes(sm_pal_b)[0]
	_render_stat_mask_32x32(sm_tiles, sm_up, sm_pal).save_png(anim_dir.path_join("stat_up.png")); count += 1
	_render_stat_mask_32x32(sm_tiles, sm_dn, sm_pal).save_png(anim_dir.path_join("stat_down.png")); count += 1
	var tf_cfg: Dictionary = acfg.get("trainer_fronts", {}) if acfg.get("trainer_fronts") is Dictionary else {}
	var tf_res := extract_trainer_fronts(rom, tf_cfg, anim_dir, pre_decoded_fronts)
	if not bool(tf_res.get("ok", false)):
		return tf_res
	count += int(tf_res.get("count", 0))
	return {"ok": true, "count": count}


static func _extract_particles(rom: Variant, cfg: Dictionary, part_dir: String) -> Dictionary:
	var count := 0
	for p_v in (cfg.get("particles", []) as Array):
		if not (p_v is Dictionary): continue
		var pd: Dictionary = p_v
		var pid := str(pd.get("id", "")).strip_edges()
		var tw := maxi(1, int(pd.get("tw", 4))); var th := maxi(1, int(pd.get("th", 4)))
		var frames := maxi(1, int(pd.get("frames", 1)))
		var tiles := _lz(rom, int(pd.get("tiles", 0)))
		var pal_b := _lz(rom, int(pd.get("pal", 0)))
		var need_bytes := tw * th * frames * 32
		if pid.is_empty() or tiles.size() < need_bytes or pal_b.size() < 32:
			return {"ok": false, "error": "Failed to decompress Emerald particle '%s'." % pid}
		var pal: Array = _parse_palettes_bytes(pal_b)[0]
		var fw := tw * 8; var fh := th * 8
		var sheet := Image.create(fw * frames, fh, false, Image.FORMAT_RGBA8)
		sheet.fill(Color(0, 0, 0, 0))
		var tpf := tw * th
		for fi in range(frames):
			var base_tile := fi * tpf
			for ty in range(th):
				for tx in range(tw):
					Gen3TilesRef._blit_4bpp_tile(sheet, tiles, (base_tile + ty * tw + tx) * 32, pal, fi * fw + tx * 8, ty * 8, false, false, true)
		sheet.save_png(part_dir.path_join(pid + ".png")); count += 1
	return {"ok": true, "count": count}


static func _lz(rom: Variant, offset: int) -> PackedByteArray:
	var dec: Dictionary = rom.decompress_lz77(offset)
	return dec["data"] if bool(dec.get("ok", false)) else PackedByteArray()


static func extract_battle_ui(rom: Variant, staging_dir: String) -> Dictionary:
	if rom == null or not FileAccess.file_exists(MAP_CONFIG_PATH):
		return {"ok": false, "error": "Missing GBA ROM or emerald_battle_ui_map.json."}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP_CONFIG_PATH))
	if not (parsed is Dictionary): return {"ok": false, "error": "Malformed emerald_battle_ui_map.json."}
	var cfg: Dictionary = parsed
	var acfg_pre: Dictionary = cfg.get("anim_assets", {}) if cfg.get("anim_assets") is Dictionary else {}
	var tf_cfg_pre: Dictionary = acfg_pre.get("trainer_fronts", {}) if acfg_pre.get("trainer_fronts") is Dictionary else {}
	if int(tf_cfg_pre.get("count", 0)) != TRAINER_FRONT_COUNT:
		return {"ok": false, "error": "emerald_battle_ui_map.json trainer_fronts count expected %d, got %d." % [TRAINER_FRONT_COUNT, int(tf_cfg_pre.get("count", 0))]}
	var tf_val := _validate_and_decode_trainer_fronts(rom, tf_cfg_pre)
	if not bool(tf_val.get("ok", false)):
		return tf_val

	var root_dir := staging_dir.path_join("battle_ui")
	var bg_dir := root_dir.path_join("bg"); var hud_dir := root_dir.path_join("hud"); var font_dir := root_dir.path_join("font"); var anim_dir := root_dir.path_join("anim"); var part_dir := root_dir.path_join("particles")
	for d in [bg_dir, hud_dir, font_dir, anim_dir, part_dir]: DirAccess.make_dir_recursive_absolute(d)

	var prects: Dictionary = cfg.get("platform_rects", {})
	var op_a: Array = prects.get("opponent", [112, 48, 128, 32]); var pl_a: Array = prects.get("player", [0, 96, 128, 16])
	var opp_rect := Rect2i(int(op_a[0]), int(op_a[1]), int(op_a[2]), int(op_a[3]))
	var pl_rect := Rect2i(int(pl_a[0]), int(pl_a[1]), int(pl_a[2]), int(pl_a[3]))

	var bg_count := 0; var bg_entries: Array = []
	for t in (cfg.get("terrains", []) as Array): bg_entries.append(t)
	for s in (cfg.get("stadiums", []) as Array): bg_entries.append(s)
	for entry_v in bg_entries:
		if not (entry_v is Dictionary): continue
		var e: Dictionary = entry_v; var bg_id := str(e.get("id", ""))
		var tiles := _lz(rom, int(e.get("tiles", 0))); var tmap := _lz(rom, int(e.get("map", 0))); var pal_b := _lz(rom, int(e.get("pal", 0)))
		if tiles.is_empty() or tmap.size() < 4096 or pal_b.size() < 96:
			return {"ok": false, "error": "Failed to decompress battle bg '%s'." % bg_id}
		var pals := _parse_palettes_bytes(pal_b)
		var img_full := _render_tilemap(tiles, tmap, pals, 2, 0, 0, 14, 30, pals[0][0])
		var img_sky := _render_tilemap(tiles, tmap, pals, 2, 1, 0, 14, 30, pals[0][0])
		img_full.save_png(bg_dir.path_join(bg_id + ".png"))
		img_sky.save_png(bg_dir.path_join(bg_id + "_sky.png"))
		_extract_platform_cutout(img_full, img_sky, opp_rect).save_png(bg_dir.path_join(bg_id + "_platform_opp.png"))
		_extract_platform_cutout(img_full, img_sky, pl_rect).save_png(bg_dir.path_join(bg_id + "_platform_player.png"))
		if e.has("anim_tiles") and e.has("anim_map"):
			var atiles := _lz(rom, int(e["anim_tiles"])); var amap := _lz(rom, int(e["anim_map"]))
			if not atiles.is_empty() and amap.size() >= 2048:
				_render_tilemap(atiles, amap, pals, 2, 0, 0, 14, 30, null).save_png(bg_dir.path_join(bg_id + "_entry.png"))
		bg_count += 1

	var hb: Dictionary = cfg.get("healthboxes", {})
	var hp_p := _lz(rom, int(hb.get("player_tiles", 0))); var hp_e := _lz(rom, int(hb.get("opponent_tiles", 0)))
	var pal_hb_raw: PackedByteArray = rom.read_bytes(int(hb.get("healthbox_pal", 0)), 32)
	var pal_bar_raw: PackedByteArray = rom.read_bytes(int(hb.get("healthbar_pal", 0)), 32)
	var elem_tiles: PackedByteArray = rom.read_bytes(int(hb.get("elements_tiles", 0)), 120 * 32)
	if hp_p.size() < 4096 or hp_e.size() < 2048 or pal_hb_raw.size() < 32 or pal_bar_raw.size() < 32 or elem_tiles.size() < 71 * 32:
		return {"ok": false, "error": "Failed to read Emerald healthbox graphics."}
	var pal_hb: Array = _parse_palettes_bytes(pal_hb_raw)[0]; var pal_bar: Array = _parse_palettes_bytes(pal_bar_raw)[0]

	var hud_count := 0
	_render_oam_pair(hp_p, pal_hb, 8).save_png(hud_dir.path_join("hpbox_player.png")); hud_count += 1
	_render_oam_pair(hp_e, pal_hb, 4).save_png(hud_dir.path_join("hpbox_opponent.png")); hud_count += 1
	_render_tile_strip(elem_tiles, hb.get("hp_label_tiles", [1, 2]), pal_bar, 0).save_png(hud_dir.path_join("hp_label.png")); hud_count += 1
	var seg_cnt := int(hb.get("bar_segment_count", 9))
	for bar_spec in [["hp_bar_green.png", int(hb.get("hp_bar_green_start", 3)), pal_bar], ["hp_bar_yellow.png", int(hb.get("hp_bar_yellow_start", 47)), pal_bar], ["hp_bar_red.png", int(hb.get("hp_bar_red_start", 56)), pal_bar], ["exp_bar.png", int(hb.get("exp_bar_start", 12)), pal_hb]]:
		var idxs: Array = []
		for k in range(seg_cnt): idxs.append(int(bar_spec[1]) + k)
		_render_tile_strip(elem_tiles, idxs, bar_spec[2], 0).save_png(hud_dir.path_join(str(bar_spec[0]))); hud_count += 1
	_render_tile_strip(elem_tiles, [int(hb.get("caught_ball_tile", 70))], pal_bar, 0).save_png(hud_dir.path_join("caught_ball.png")); hud_count += 1
	for st_v in (hb.get("status_icons", []) as Array):
		var st: Dictionary = st_v; var rgb: Array = st.get("rgb", [198, 99, 198]); var st_pal: Array = pal_hb.duplicate()
		st_pal[12] = Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]), 255)
		var idxs: Array = []
		for k in range(int(st.get("tile_count", 3))): idxs.append(int(st.get("start_tile", 21)) + k)
		var simg := _render_tile_strip(elem_tiles, idxs, st_pal, 0)
		for py in range(8):
			for px in range(20, 24): simg.set_pixel(px, py, Color(0, 0, 0, 0))
		for corner in [Vector2i(0, 0), Vector2i(19, 0), Vector2i(0, 7), Vector2i(19, 7)]: simg.set_pixel(corner.x, corner.y, Color(0, 0, 0, 0))
		simg.save_png(hud_dir.path_join("status_%s.png" % str(st["id"]))); hud_count += 1

	var tb: Dictionary = cfg.get("textboxes", {})
	var tb_tiles := _lz(rom, int(tb.get("tiles", 0))); var tb_map := _lz(rom, int(tb.get("map", 0))); var tb_pal_raw := _lz(rom, int(tb.get("pal", 0)))
	if tb_tiles.is_empty() or tb_map.size() < 4096 or tb_pal_raw.size() < 64:
		return {"ok": false, "error": "Failed to decompress Emerald battle textbox."}
	var tb_pals := _parse_palettes_bytes(tb_pal_raw)
	for p_v in (tb.get("panels", []) as Array):
		var p: Dictionary = p_v
		_render_tilemap(tb_tiles, tb_map, tb_pals, 0, int(p["sb"]), int(p["row"]), int(p["rows"]), 30, tb_pals[0][0]).save_png(hud_dir.path_join(str(p["id"]) + ".png"))
		hud_count += 1
	var cur_tiles: Array = tb.get("cursor_tiles", [1, 2]); var cur_img := Image.create(8, 16, false, Image.FORMAT_RGBA8); cur_img.fill(Color(0, 0, 0, 0))
	for ci_idx in range(mini(2, cur_tiles.size())):
		var t_off := int(cur_tiles[ci_idx]) * 32
		for y in range(8):
			for x in range(8):
				var b := int(tb_tiles[t_off + y * 4 + (x >> 1)]); var ci := (b & 0x0F) if (x & 1) == 0 else (b >> 4)
				if ci != 0 and ci != 1: cur_img.set_pixel(x, ci_idx * 8 + y, tb_pals[0][ci])
	cur_img.save_png(hud_dir.path_join("cursor_arrow.png")); hud_count += 1

	var wf: Dictionary = cfg.get("window_frame", {})
	var wf_tiles: PackedByteArray = rom.read_bytes(int(wf.get("tiles", 0)), 9 * 32); var wf_pal_raw: PackedByteArray = rom.read_bytes(int(wf.get("pal", 0)), 32)
	if wf_tiles.size() < 9 * 32 or wf_pal_raw.size() < 32: return {"ok": false, "error": "Failed to read Emerald window frame."}
	var wf_pal: Array = _parse_palettes_bytes(wf_pal_raw)[0]; var wf_img := Image.create(24, 24, false, Image.FORMAT_RGBA8); wf_img.fill(Color(0, 0, 0, 0))
	for i in range(9): Gen3TilesRef._blit_4bpp_tile(wf_img, wf_tiles, i * 32, wf_pal, (i % 3) * 8, (i / 3) * 8, false, false, true)
	wf_img.save_png(hud_dir.path_join("window_frame.png")); hud_count += 1

	var pb_res := _extract_party_and_bag_ui(rom, cfg, hud_dir)
	if not bool(pb_res.get("ok", false)): return pb_res
	hud_count += int(pb_res.get("count", 0))
	var anim_res := _extract_anim_assets(rom, cfg, anim_dir, tf_val["entries"] as Array)
	if not bool(anim_res.get("ok", false)): return anim_res
	var anim_count := int(anim_res.get("count", 0))
	var part_res := _extract_particles(rom, cfg, part_dir)
	if not bool(part_res.get("ok", false)): return part_res
	var part_count := int(part_res.get("count", 0))

	var fcfg: Dictionary = cfg.get("fonts", {}); var font_metrics := {"charmap": fcfg.get("charmap", {})}; var font_sheets := 0
	for fname in ["normal", "small"]:
		var fd: Dictionary = fcfg.get(fname, {}); var gcount := int(fd.get("glyph_count", 256))
		var gbytes: PackedByteArray = rom.read_bytes(int(fd.get("glyphs", 0)), gcount * 64); var wbytes: PackedByteArray = rom.read_bytes(int(fd.get("widths", 0)), gcount)
		if gbytes.size() < gcount * 64 or wbytes.size() < gcount: return {"ok": false, "error": "Failed to read Emerald font '%s'." % fname}
		_decode_latfont_sheet(gbytes, gcount).save_png(font_dir.path_join("font_%s.png" % fname))
		var w_arr: Array[int] = []
		for i in range(gcount): w_arr.append(int(wbytes[i]))
		font_metrics[fname] = {"height": int(fd.get("height", 15)), "widths": w_arr}; font_sheets += 1

	var fm_fh := FileAccess.open(font_dir.path_join("font_metrics.json"), FileAccess.WRITE)
	if fm_fh == null: return {"ok": false, "error": "Failed to write font_metrics.json."}
	fm_fh.store_string(JSON.stringify(font_metrics) + "\n"); fm_fh.close()
	var m_fh := FileAccess.open(root_dir.path_join("battle_ui_manifest.json"), FileAccess.WRITE)
	if m_fh != null:
		m_fh.store_string(JSON.stringify({"schema_version": 1, "game_code": "BPEE", "backgrounds": bg_count, "hud_assets": hud_count, "font_sheets": font_sheets, "anim_assets": anim_count, "particles": part_count}, "\t") + "\n"); m_fh.close()
	return {"ok": true, "backgrounds": bg_count, "hud_assets": hud_count, "font_sheets": font_sheets, "anim_assets": anim_count, "particles": part_count}
