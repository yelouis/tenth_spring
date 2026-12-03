class_name EmeraldBattleUi
extends RefCounted

## Extracts Emerald battle terrains, stadium_ghost, HP boxes, bars, status icons,
## textboxes, 9-slice window frame, and bitmap fonts from BPEE into <dir>/battle_ui/ (Item 127a).

const Gen3TilesRef := preload("res://rom/gen3_tiles.gd")
const MAP_CONFIG_PATH := "res://config/emerald_battle_ui_map.json"
const EXPECTED_BACKGROUNDS := 11
const EXPECTED_HUD_ASSETS := 19
const EXPECTED_FONT_SHEETS := 2
const REQUIRED_HUD_FILES := [
	"hpbox_player.png", "hpbox_opponent.png", "hp_label.png",
	"hp_bar_green.png", "hp_bar_yellow.png", "hp_bar_red.png", "exp_bar.png", "caught_ball.png",
	"status_psn.png", "status_par.png", "status_slp.png", "status_frz.png", "status_brn.png", "status_tox.png",
	"textbox_msg.png", "textbox_action.png", "textbox_moves.png", "cursor_arrow.png", "window_frame.png",
]
const REQUIRED_BG_IDS := [
	"grass", "long_grass", "sand", "underwater", "water",
	"pond", "mountain", "cave", "building", "plain", "stadium_ghost",
]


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

static func _lz(rom: Variant, offset: int) -> PackedByteArray:
	var dec: Dictionary = rom.decompress_lz77(offset)
	return dec["data"] if bool(dec.get("ok", false)) else PackedByteArray()


static func extract_battle_ui(rom: Variant, staging_dir: String) -> Dictionary:
	if rom == null or not FileAccess.file_exists(MAP_CONFIG_PATH):
		return {"ok": false, "error": "Missing GBA ROM or emerald_battle_ui_map.json."}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP_CONFIG_PATH))
	if not (parsed is Dictionary): return {"ok": false, "error": "Malformed emerald_battle_ui_map.json."}
	var cfg: Dictionary = parsed

	var root_dir := staging_dir.path_join("battle_ui")
	var bg_dir := root_dir.path_join("bg"); var hud_dir := root_dir.path_join("hud"); var font_dir := root_dir.path_join("font")
	for d in [bg_dir, hud_dir, font_dir]: DirAccess.make_dir_recursive_absolute(d)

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
		m_fh.store_string(JSON.stringify({"schema_version": 1, "game_code": "BPEE", "backgrounds": bg_count, "hud_assets": hud_count, "font_sheets": font_sheets}, "\t") + "\n"); m_fh.close()
	return {"ok": true, "backgrounds": bg_count, "hud_assets": hud_count, "font_sheets": font_sheets}
