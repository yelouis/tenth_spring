class_name ItemIcons
extends RefCounted

## game/ui/item_icons.gd — Field Bag, Battle Bag & Garden Item Icon Lookup (Item 190 / Item 200).
## Resolves each item_id -> Gen-5 game_index via AssetDB.item_bw_number() and trims
## icons/items/bw/<game_index>.png via get_used_rect(), falling back to stand-ins.

const AssetDBRef := preload("res://rom/asset_db.gd")
const CatchRef := preload("res://battle/catch.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")

const KEY_ITEM_ICON_PATHS := {
	"field_kit": "res://assets/original/icons/key_field_kit.png",
	"lift_gloves": "res://assets/original/icons/key_lift_gloves.png",
}

static var _trimmed_cache: Dictionary = {}
static var _fallback_ball_tex: ImageTexture = null
static var _fallback_item_tex: ImageTexture = null
static var _fallback_pouch_balls_tex: ImageTexture = null
static var _fallback_pouch_other_tex: ImageTexture = null


static func clear_cache() -> void:
	_trimmed_cache.clear()


static func _fallback_standin(is_ball: bool) -> Texture2D:
	if is_ball and _fallback_ball_tex != null:
		return _fallback_ball_tex
	if not is_ball and _fallback_item_tex != null:
		return _fallback_item_tex
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var bdr := Color8(48, 48, 64, 255)
	if is_ball:
		for y in range(4, 20):
			for x in range(4, 20):
				var dx := float(x) - 11.5
				var dy := float(y) - 11.5
				var d2 := dx * dx + dy * dy
				if d2 <= 56.0:
					img.set_pixel(x, y, bdr if (d2 >= 38.0 or absf(dy) <= 1.0) else (Color8(248, 248, 248, 255) if (d2 <= 6.0 or dy >= 0.0) else Color8(224, 64, 56, 255)))
		_fallback_ball_tex = ImageTexture.create_from_image(img)
		_fallback_ball_tex.set_meta("is_placeholder", true)
		return _fallback_ball_tex
	for y in range(6, 20):
		for x in range(7, 17):
			img.set_pixel(x, y, bdr if (x == 7 or x == 16 or y == 6 or y == 19) else (Color8(136, 96, 208, 255) if y >= 10 else Color8(232, 224, 240, 255)))
	_fallback_item_tex = ImageTexture.create_from_image(img)
	_fallback_item_tex.set_meta("is_placeholder", true)
	return _fallback_item_tex


static func _trim_from_image(img: Image, fallback_tex: Texture2D = null) -> Texture2D:
	var out: Texture2D = null
	if img != null and not img.is_empty():
		var r := img.get_used_rect()
		if r.size.x > 0 and r.size.y > 0:
			out = ImageTexture.create_from_image(img.get_region(r))
		elif fallback_tex == null:
			out = ImageTexture.create_from_image(img)
		else:
			out = fallback_tex
	else:
		out = fallback_tex
	if out != null:
		out.set_meta("is_placeholder", false)
	return out


static func icon_for_key_flag(flag: String) -> Texture2D:
	var key := flag.strip_edges()
	if not KEY_ITEM_ICON_PATHS.has(key):
		return null
	var ckey := "key|" + key
	if _trimmed_cache.has(ckey):
		return _trimmed_cache[ckey] as Texture2D
	var res_path := str(KEY_ITEM_ICON_PATHS[key])
	var abs_path := ProjectSettings.globalize_path(res_path)
	var img: Image = Image.load_from_file(abs_path) if FileAccess.file_exists(abs_path) else null
	var fallback_tex: Texture2D = null
	if (img == null or img.is_empty()) and ResourceLoader.exists(res_path):
		var loaded := load(res_path)
		if loaded is Texture2D:
			fallback_tex = loaded as Texture2D
			img = fallback_tex.get_image()
	var tex := _trim_from_image(img, fallback_tex)
	if tex != null:
		_trimmed_cache[ckey] = tex
	return tex


static func icon_for(item_id: int, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> Texture2D:
	if not no_rom:
		var bw_num := AssetDBRef.item_bw_number(item_id, cache_dir)
		if bw_num >= 0:
			var cdir := AssetDBRef._norm_dir(cache_dir)
			var ckey := "%s|%d" % [cdir, bw_num]
			if _trimmed_cache.has(ckey):
				return _trimmed_cache[ckey] as Texture2D
			var raw_tex := AssetDBRef.bw_item_icon(bw_num, cache_dir)
			if raw_tex != null and not bool(raw_tex.get_meta("is_placeholder", false)):
				var trimmed := _trim_from_image(raw_tex.get_image(), raw_tex)
				_trimmed_cache[ckey] = trimmed
				return trimmed
	return _fallback_standin(CatchRef.is_ball_item(item_id))


static func pocket_pouch_texture(ui_pocket: String, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> Texture2D:
	var is_balls := (ui_pocket == FieldBagServiceRef.POCKET_BALLS)
	if not no_rom:
		var rel := "hud/bag_pouch_balls.png" if is_balls else "hud/bag_pouch_medicine.png"
		var tex := AssetDBRef.battle_ui_texture(rel, cache_dir, false)
		if tex != null:
			return tex
	if is_balls and _fallback_pouch_balls_tex != null:
		return _fallback_pouch_balls_tex
	if not is_balls and _fallback_pouch_other_tex != null:
		return _fallback_pouch_other_tex
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var fill := Color8(184, 72, 64, 255) if is_balls else Color8(72, 148, 96, 255)
	var rim := Color8(240, 212, 124, 255)
	var bdr := Color8(28, 32, 46, 255)
	for y in range(12, 56):
		for x in range(10, 54):
			var edge := (x == 10 or x == 53 or y == 12 or y == 55)
			var flap := (y >= 13 and y <= 24 and x > 10 and x < 53)
			img.set_pixel(x, y, bdr if edge else (rim if (y == 24 or (y >= 21 and y <= 27 and x >= 28 and x <= 35)) else (fill.darkened(0.18) if flap else fill)))
	var out := ImageTexture.create_from_image(img)
	if is_balls:
		_fallback_pouch_balls_tex = out
	else:
		_fallback_pouch_other_tex = out
	return out
