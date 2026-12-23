class_name TrainerPictures
extends RefCounted

## Resolves Tenth Spring's own named trainer pictures (Decision 157, Item 232):
##   - <id>_street.png: 48x32 (front/back/side-left, 16x32 each), enlarged 2x nearest to 32x64;
##   - <id>_battle.png: 64x64 battle portrait for the animator's 0.75 scale.
## Contract: docs/design_art_direction.md §3d, docs/agent_execution_guide.md §3.3.

const ROOT := "res://assets/original/trainers"
const STREET_W := 48
const STREET_H := 32
const FRAME_W := 16
const FRAME_H := 32
const DEFAULT_BATTLE_SIZE := 64

static var _index_cache: Dictionary = {}
static var _street_cache: Dictionary = {}
static var _battle_cache: Dictionary = {}
static var _reported_errors: Dictionary = {}


static func clear_cache() -> void:
	_index_cache.clear()
	_street_cache.clear()
	_battle_cache.clear()
	_reported_errors.clear()


static func reported_errors() -> Dictionary:
	return _reported_errors.duplicate()


static func _normalize_root(root: String) -> String:
	var r := root.strip_edges()
	if r.is_empty():
		r = ROOT
	while r.length() > 1 and r.ends_with("/") and not r.ends_with("://"):
		r = r.substr(0, r.length() - 1)
	return r


static func _normalize_facing(facing: String) -> String:
	var f := facing.strip_edges().to_upper()
	if f in ["S", "N", "W", "E"]:
		return f
	return "S"


static func _load_index(root: String = ROOT) -> Dictionary:
	var norm := _normalize_root(root)
	if _index_cache.has(norm):
		return _index_cache[norm] as Dictionary
	var entry := {"battle_size": DEFAULT_BATTLE_SIZE, "ids": {}}
	var abs_p := ProjectSettings.globalize_path(norm.path_join("trainers.json"))
	if FileAccess.file_exists(abs_p):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(abs_p))
		if parsed is Dictionary:
			var d := parsed as Dictionary
			var bsize := int(d.get("battle_size", DEFAULT_BATTLE_SIZE))
			if bsize > 0:
				entry["battle_size"] = bsize
			var rows: Variant = d.get("trainers", [])
			if rows is Array:
				var ids: Dictionary = entry["ids"]
				for row_v in (rows as Array):
					if row_v is Dictionary:
						var tid := str((row_v as Dictionary).get("id", "")).strip_edges().to_lower()
						if not tid.is_empty():
							ids[tid] = true
	_index_cache[norm] = entry
	return entry


static func trainer_ids(root: String = ROOT) -> Dictionary:
	return (_load_index(root).get("ids", {}) as Dictionary).duplicate()


static func has(id: String, root: String = ROOT) -> bool:
	var clean := id.strip_edges().to_lower()
	if clean.is_empty():
		return false
	return (_load_index(root).get("ids", {}) as Dictionary).has(clean)


static func _report_once(err_key: String, msg: String) -> void:
	if not _reported_errors.has(err_key):
		_reported_errors[err_key] = msg
		push_error(msg)


static func _load_png(abs_path: String, err_key: String, label: String, exp_w: int, exp_h: int) -> Image:
	if not FileAccess.file_exists(abs_path):
		_report_once(err_key, "Missing trainer %s picture: %s" % [label, abs_path])
		return null
	var bytes := FileAccess.get_file_as_bytes(abs_path)
	if bytes.is_empty():
		_report_once(err_key, "Empty trainer %s picture: %s" % [label, abs_path])
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK or img.is_empty():
		_report_once(err_key, "Invalid trainer %s PNG: %s" % [label, abs_path])
		return null
	if img.get_width() != exp_w or img.get_height() != exp_h:
		_report_once(err_key, "Wrong size for trainer %s picture (%dx%d, want %dx%d): %s" % [label, img.get_width(), img.get_height(), exp_w, exp_h, abs_path])
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


static func street_texture(id: String, facing: String = "S", root: String = ROOT) -> Texture2D:
	var clean := id.strip_edges().to_lower()
	if not has(clean, root):
		return null
	var norm := _normalize_root(root)
	var dir := _normalize_facing(facing)
	var ckey := "%s|%s|%s" % [norm, clean, dir]
	if _street_cache.has(ckey):
		return _street_cache[ckey] as Texture2D

	var abs_p := ProjectSettings.globalize_path(norm.path_join("%s_street.png" % clean))
	var err_key := "street|%s|%s" % [norm, clean]
	var sheet := _load_png(abs_p, err_key, "street '%s'" % clean, STREET_W, STREET_H)
	if sheet == null:
		return null

	var frame_idx := 0
	var mirror := false
	if dir == "N":
		frame_idx = 1
	elif dir == "W":
		frame_idx = 2
	elif dir == "E":
		frame_idx = 2
		mirror = true

	var frame := sheet.get_region(Rect2i(frame_idx * FRAME_W, 0, FRAME_W, FRAME_H))
	if mirror:
		frame.flip_x()

	var out := Image.create(FRAME_W * 2, FRAME_H * 2, false, Image.FORMAT_RGBA8)
	for y in range(FRAME_H):
		for x in range(FRAME_W):
			var c := frame.get_pixel(x, y)
			var dx := x * 2
			var dy := y * 2
			out.set_pixel(dx, dy, c)
			out.set_pixel(dx + 1, dy, c)
			out.set_pixel(dx, dy + 1, c)
			out.set_pixel(dx + 1, dy + 1, c)

	var tex := ImageTexture.create_from_image(out)
	_street_cache[ckey] = tex
	return tex


static func battle_texture(id: String, root: String = ROOT) -> Texture2D:
	var clean := id.strip_edges().to_lower()
	if not has(clean, root):
		return null
	var norm := _normalize_root(root)
	var ckey := "%s|%s" % [norm, clean]
	if _battle_cache.has(ckey):
		return _battle_cache[ckey] as Texture2D

	var bsize := int(_load_index(norm).get("battle_size", DEFAULT_BATTLE_SIZE))
	var abs_p := ProjectSettings.globalize_path(norm.path_join("%s_battle.png" % clean))
	var err_key := "battle|%s|%s" % [norm, clean]
	var img := _load_png(abs_p, err_key, "battle '%s'" % clean, bsize, bsize)
	if img == null:
		return null

	var tex := ImageTexture.create_from_image(img)
	_battle_cache[ckey] = tex
	return tex
