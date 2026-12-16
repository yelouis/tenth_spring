class_name ItemIcons
extends RefCounted

## game/ui/item_icons.gd — Field Bag & Garden Item Icon Lookup (Item 190 / M252).
## Reads game/config/item_icon_map.json and trims cached item icons via get_used_rect(),
## matching emerald_party_bag_views.gd's trim & fallback stand-ins without altering battle bag.

const AssetDBRef := preload("res://rom/asset_db.gd")
const CatchRef := preload("res://battle/catch.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")

const DEFAULT_MAP_PATH := "res://config/item_icon_map.json"
const KEY_ITEM_ICON_PATHS := {
	"field_kit": "res://assets/original/icons/key_field_kit.png",
	"lift_gloves": "res://assets/original/icons/key_lift_gloves.png",
}

static var _map_path_override: String = ""
static var _map_cache: Dictionary = {}
static var _map_cache_path: String = ""
static var _trimmed_cache: Dictionary = {}
static var _fallback_ball_tex: ImageTexture = null
static var _fallback_item_tex: ImageTexture = null
static var _fallback_pouch_balls_tex: ImageTexture = null
static var _fallback_pouch_other_tex: ImageTexture = null


static func set_map_path_for_tests(path: String) -> void:
	_map_path_override = path.strip_edges()
	_map_cache.clear()
	_map_cache_path = ""


static func clear_cache() -> void:
	_map_cache.clear()
	_map_cache_path = ""
	_trimmed_cache.clear()


static func map_path() -> String:
	return _map_path_override if not _map_path_override.is_empty() else DEFAULT_MAP_PATH


static func load_icon_map() -> Dictionary:
	var p := map_path()
	if _map_cache_path == p and not _map_cache.is_empty():
		return _map_cache
	_map_cache.clear()
	_map_cache_path = p
	if not FileAccess.file_exists(p):
		return _map_cache
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	if parsed is Dictionary:
		for k in (parsed as Dictionary).keys():
			var ks := str(k).strip_edges()
			if ks.is_valid_int():
				_map_cache[ks.to_int()] = int((parsed as Dictionary)[k])
	return _map_cache


static func icon_index_for(item_id: int) -> int:
	if item_id <= 0:
		return -1
	var m := load_icon_map()
	return int(m[item_id]) if m.has(item_id) else -1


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
		return _fallback_ball_tex
	for y in range(6, 20):
		for x in range(7, 17):
			img.set_pixel(x, y, bdr if (x == 7 or x == 16 or y == 6 or y == 19) else (Color8(136, 96, 208, 255) if y >= 10 else Color8(232, 224, 240, 255)))
	_fallback_item_tex = ImageTexture.create_from_image(img)
	return _fallback_item_tex


static func _trim_from_image(img: Image, fallback_tex: Texture2D = null) -> Texture2D:
	if img != null and not img.is_empty():
		var r := img.get_used_rect()
		if r.size.x > 0 and r.size.y > 0:
			return ImageTexture.create_from_image(img.get_region(r))
		if fallback_tex == null:
			return ImageTexture.create_from_image(img)
	return fallback_tex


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
	var icon_idx := icon_index_for(item_id)
	if icon_idx >= 0 and not no_rom:
		var ckey := "%s|%d" % [cache_dir, icon_idx]
		if _trimmed_cache.has(ckey):
			return _trimmed_cache[ckey] as Texture2D
		var raw_tex := AssetDBRef.item_icon(icon_idx, cache_dir)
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
