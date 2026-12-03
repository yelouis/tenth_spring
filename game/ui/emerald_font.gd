class_name EmeraldFont
extends RefCounted

## Pixel-exact Emerald bitmap font renderer (Item 127a, Decision 101).
## Reads extracted FONT_NORMAL / FONT_SMALL glyph sheets & widths via AssetDB;
## uses a built-in 5x7 fallback strictly in --no-rom test/CI runs.

const AssetDBRef := preload("res://rom/asset_db.gd")
const LV_TOKEN := "\u2460"
const COLOR_MALE := Color8(66, 206, 255, 255)
const COLOR_FEMALE := Color8(255, 108, 108, 255)

const FALLBACK_5X7: Dictionary = {
	" ": [0,0,0,0,0,0,0], "!": [4,4,4,4,4,0,4], "?": [14,17,1,2,4,0,4], ".": [0,0,0,0,0,12,12], ",": [0,0,0,0,0,4,8], ":": [0,4,4,0,4,4,0], "-": [0,0,0,14,0,0,0], "/": [1,2,2,4,8,8,16], "+": [0,4,4,31,4,4,0], "'": [4,4,8,0,0,0,0], "(": [2,4,8,8,8,4,2], ")": [8,4,2,2,2,4,8],
	"0": [14,17,19,21,25,17,14], "1": [4,12,4,4,4,4,14], "2": [14,17,1,6,8,16,31], "3": [30,1,1,14,1,1,30], "4": [2,6,10,18,31,2,2], "5": [31,16,30,1,1,17,14], "6": [14,16,30,17,17,17,14], "7": [31,1,2,4,8,8,8], "8": [14,17,17,14,17,17,14], "9": [14,17,17,15,1,2,12],
	"A": [14,17,17,31,17,17,17], "B": [30,17,17,30,17,17,30], "C": [14,17,16,16,16,17,14], "D": [30,17,17,17,17,17,30], "E": [31,16,16,30,16,16,31], "F": [31,16,16,30,16,16,16], "G": [14,17,16,23,17,17,14], "H": [17,17,17,31,17,17,17], "I": [14,4,4,4,4,4,14],
	"J": [7,2,2,2,18,18,12], "K": [17,18,20,24,20,18,17], "L": [16,16,16,16,16,16,31], "M": [17,27,21,21,17,17,17], "N": [17,25,21,19,17,17,17], "O": [14,17,17,17,17,17,14], "P": [30,17,17,30,16,16,16], "Q": [14,17,17,17,21,18,13], "R": [30,17,17,30,20,18,17],
	"S": [15,16,16,14,1,1,30], "T": [31,4,4,4,4,4,4], "U": [17,17,17,17,17,17,14], "V": [17,17,17,17,17,10,4], "W": [17,17,17,21,21,27,17], "X": [17,17,10,4,10,17,17], "Y": [17,17,10,4,4,4,4], "Z": [31,1,2,4,8,16,31],
	"♂": [7,3,5,14,17,17,14], "♀": [14,17,17,14,4,14,4], "▶": [16,24,28,30,28,24,16], "▼": [0,31,14,4,0,0,0], "■": [0,14,14,14,14,0,0], "é": [2,4,14,17,31,16,14], "\u2460": [16,16,16,16,16,16,31],
}

static func has_rom_font(cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> bool:
	if no_rom: return false
	var fdata: Variant = AssetDBRef.battle_ui_font_data(cache_dir, false)
	return fdata is Dictionary and not (fdata as Dictionary).is_empty()

static func _char_code(ch: String, charmap: Dictionary) -> int:
	if charmap.has(ch): return int(charmap[ch])
	if ch == "’" or ch == "‘": return int(charmap.get("'", 180))
	if ch == "—" or ch == "–": return int(charmap.get("-", 174))
	return int(charmap.get(" ", 0))

static func _glyph_width(code: int, widths: Array) -> int:
	return maxi(1, int(widths[code])) if (code >= 0 and code < widths.size()) else 6

static func measure_text(text: String, style: String = "normal", cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> int:
	if text.is_empty(): return 0
	var fdata: Variant = AssetDBRef.battle_ui_font_data(cache_dir, no_rom)
	if fdata is Dictionary and not (fdata as Dictionary).is_empty():
		var metrics: Dictionary = (fdata as Dictionary).get("metrics", {})
		var charmap: Dictionary = metrics.get("charmap", {})
		var widths: Array = (metrics.get(style, metrics.get("normal", {})) as Dictionary).get("widths", [])
		var total := 0
		for i in range(text.length()):
			var ch := text.substr(i, 1)
			if ch == "\n": break
			total += _glyph_width(_char_code(ch, charmap), widths)
		return total
	return text.length() * (5 if style == "small" else 6)

static func wrap_lines(text: String, max_width: int, style: String = "normal", cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> Array[String]:
	var out: Array[String] = []
	for para in text.split("\n"):
		if max_width <= 0 or measure_text(para, style, cache_dir, no_rom) <= max_width: out.append(para); continue
		var cur := ""
		for word in para.split(" ", false):
			var cand := word if cur.is_empty() else (cur + " " + word)
			if measure_text(cand, style, cache_dir, no_rom) <= max_width: cur = cand
			else:
				if not cur.is_empty(): out.append(cur)
				cur = word
		if not cur.is_empty(): out.append(cur)
	if out.is_empty(): out.append("")
	return out

static func _blit_rom_glyph(dst: Image, sheet: Image, code: int, dx: int, dy: int, fg: Color, shadow: Color) -> void:
	var sx0 := (code % 16) * 16; var sy0 := (code / 16) * 16; var dw := dst.get_width(); var dh := dst.get_height()
	for py in range(16):
		var ty := dy + py
		if ty < 0 or ty >= dh: continue
		for px in range(16):
			var tx := dx + px
			if tx < 0 or tx >= dw: continue
			var c := sheet.get_pixel(sx0 + px, sy0 + py)
			if c.a >= 0.5: dst.set_pixel(tx, ty, fg if c.r > 0.75 else shadow)

static func _blit_fallback_glyph(dst: Image, ch: String, dx: int, dy: int, fg: Color, shadow: Color) -> int:
	var rows: Array = FALLBACK_5X7.get(ch if FALLBACK_5X7.has(ch) else ch.to_upper(), FALLBACK_5X7[" "])
	var dw := dst.get_width(); var dh := dst.get_height()
	for pass_i in range(2):
		var col := shadow if pass_i == 0 else fg; var off := 1 if pass_i == 0 else 0
		for ry in range(7):
			var mask := int(rows[ry])
			for rx in range(5):
				if (mask & (16 >> rx)) != 0:
					var tx := dx + rx + off; var ty := dy + ry + off
					if tx >= 0 and tx < dw and ty >= 0 and ty < dh: dst.set_pixel(tx, ty, col)
	return 6

static func render_text_image(
	text: String, fg_color: Color = Color8(66, 66, 66, 255), shadow_color: Color = Color8(214, 206, 214, 255),
	style: String = "normal", max_width: int = 0, line_height: int = 0, align: int = HORIZONTAL_ALIGNMENT_LEFT,
	cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false, color_gender: bool = false
) -> Image:
	var lines := wrap_lines(text, max_width, style, cache_dir, no_rom)
	var fdata: Variant = AssetDBRef.battle_ui_font_data(cache_dir, no_rom)
	var has_rom := (fdata is Dictionary and not (fdata as Dictionary).is_empty())
	var cell_h := (12 if style == "small" else 15) if has_rom else 10
	var lh := line_height if line_height > 0 else (cell_h + 1)
	var max_line_w := 1; var line_widths: Array[int] = []
	for ln in lines:
		var lw := measure_text(ln, style, cache_dir, no_rom)
		line_widths.append(lw); max_line_w = maxi(max_line_w, lw)
	var img_w := max_width if max_width > 0 else maxi(1, max_line_w + 1)
	var img_h := maxi(cell_h, (lines.size() - 1) * lh + cell_h + 1)
	var img := Image.create(img_w, img_h, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	var sheet: Image = (fdata as Dictionary).get("sheet_" + style, (fdata as Dictionary).get("sheet_normal", null)) as Image if has_rom else null
	var metrics: Dictionary = (fdata as Dictionary).get("metrics", {}) if has_rom else {}
	var charmap: Dictionary = metrics.get("charmap", {}) if has_rom else {}
	var widths: Array = (metrics.get(style, metrics.get("normal", {})) as Dictionary).get("widths", []) if has_rom else []
	var y_off := (-3 if style == "small" else -2) if sheet != null else 1
	for li in range(lines.size()):
		var ln := lines[li]; var lw := line_widths[li]
		var x := maxi(0, img_w - lw) if align == HORIZONTAL_ALIGNMENT_RIGHT else (maxi(0, (img_w - lw) / 2) if align == HORIZONTAL_ALIGNMENT_CENTER else 0)
		var y := li * lh + y_off
		for ci in range(ln.length()):
			var ch := ln.substr(ci, 1)
			var c_fg := COLOR_MALE if (color_gender and ch == "♂") else (COLOR_FEMALE if (color_gender and ch == "♀") else fg_color)
			if sheet != null:
				var code := _char_code(ch, charmap)
				_blit_rom_glyph(img, sheet, code, x, y, c_fg, shadow_color)
				x += _glyph_width(code, widths)
			else:
				x += _blit_fallback_glyph(img, ch, x, y, c_fg, shadow_color)
	return img


static func render_text_texture(
	text: String, fg_color: Color = Color8(66, 66, 66, 255), shadow_color: Color = Color8(214, 206, 214, 255),
	style: String = "normal", max_width: int = 0, line_height: int = 0, align: int = HORIZONTAL_ALIGNMENT_LEFT,
	cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false, color_gender: bool = false
) -> ImageTexture:
	return ImageTexture.create_from_image(render_text_image(text, fg_color, shadow_color, style, max_width, line_height, align, cache_dir, no_rom, color_gender))
