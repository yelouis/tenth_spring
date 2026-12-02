class_name FieldEffects
extends RefCounted

# Tenth Spring Place Field Effect loader and 4096-scale type multiplier resolver
# (Plan §5.2; 11 spawn zones + Distortion Field overlay; OFF in Showdown parity runs).

const EventCoreRef := preload("res://battle/event_core.gd")

const FIELD_EFFECTS_PATH: String = "res://config/field_effects.json"
const NEUTRAL_MOD_4096: int = 4096
const ZONE_IDS: Array[String] = [
	"cemetery",
	"ruins",
	"hospital",
	"institutional",
	"retail",
	"downtown",
	"parkland",
	"wilds",
	"waterfront",
	"industrial",
	"residential",
]

static var _cache: Dictionary = {}


static func load_config(path: String = FIELD_EFFECTS_PATH) -> Dictionary:
	if path == FIELD_EFFECTS_PATH and not _cache.is_empty():
		return _cache
	if not FileAccess.file_exists(path):
		push_error("FieldEffects: missing config file %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_error("FieldEffects: invalid JSON in %s" % path)
		return {}
	if path == FIELD_EFFECTS_PATH:
		_cache = parsed
	return parsed


static func clear_cache() -> void:
	_cache.clear()


static func get_zone_ids(path: String = FIELD_EFFECTS_PATH) -> Array[String]:
	var cfg: Dictionary = load_config(path)
	var zones: Variant = cfg.get("zones", {})
	var out: Array[String] = []
	if zones is Dictionary:
		for zid in ZONE_IDS:
			if (zones as Dictionary).has(zid):
				out.append(zid)
		for k in (zones as Dictionary).keys():
			var ks: String = str(k)
			if not out.has(ks):
				out.append(ks)
	return out


static func get_zone_config(zone_id: String, path: String = FIELD_EFFECTS_PATH) -> Dictionary:
	var key: String = zone_id.strip_edges().to_lower()
	if key == "":
		return {}
	var cfg: Dictionary = load_config(path)
	var zones: Variant = cfg.get("zones", {})
	if zones is Dictionary and (zones as Dictionary).has(key):
		var zc: Variant = (zones as Dictionary)[key]
		return zc if zc is Dictionary else {}
	return {}


static func get_zone_type_mod_4096(zone_id: String, move_type: String, path: String = FIELD_EFFECTS_PATH) -> int:
	var mt: String = move_type.strip_edges().to_lower()
	if mt == "" or mt == "???":
		return NEUTRAL_MOD_4096
	var zc: Dictionary = get_zone_config(zone_id, path)
	var tmods: Variant = zc.get("type_mods_4096", {})
	if tmods is Dictionary and (tmods as Dictionary).has(mt):
		return int((tmods as Dictionary)[mt])
	return NEUTRAL_MOD_4096


static func get_distortion_type_mod_4096(move_type: String, path: String = FIELD_EFFECTS_PATH) -> int:
	var mt: String = move_type.strip_edges().to_lower()
	if mt == "" or mt == "???":
		return NEUTRAL_MOD_4096
	var cfg: Dictionary = load_config(path)
	var ov: Variant = cfg.get("overlay_distortion", {})
	if ov is Dictionary:
		var tmods: Variant = (ov as Dictionary).get("type_mods_4096", {})
		if tmods is Dictionary and (tmods as Dictionary).has(mt):
			return int((tmods as Dictionary)[mt])
	return NEUTRAL_MOD_4096


static func get_type_mod_4096(
	zone_id: String,
	in_distortion_field: bool,
	move_type: String,
	path: String = FIELD_EFFECTS_PATH
) -> int:
	var mt: String = move_type.strip_edges().to_lower()
	if mt == "" or mt == "???":
		return NEUTRAL_MOD_4096
	var mod: int = get_zone_type_mod_4096(zone_id, mt, path)
	if in_distortion_field:
		var dist_mod: int = get_distortion_type_mod_4096(mt, path)
		if dist_mod != NEUTRAL_MOD_4096:
			mod = EventCoreRef.chain_mod(mod, dist_mod)
	return mod


static func get_side_rules(
	zone_id: String,
	in_distortion_field: bool,
	path: String = FIELD_EFFECTS_PATH
) -> Array[String]:
	var out: Array[String] = []
	var zc: Dictionary = get_zone_config(zone_id, path)
	var z_rules: Variant = zc.get("side_rules_119b", [])
	if z_rules is Array:
		for r in (z_rules as Array):
			var rs: String = str(r).strip_edges()
			if rs != "" and not out.has(rs):
				out.append(rs)
	if in_distortion_field:
		var cfg: Dictionary = load_config(path)
		var ov: Variant = cfg.get("overlay_distortion", {})
		if ov is Dictionary:
			var d_rules: Variant = (ov as Dictionary).get("side_rules_119b", [])
			if d_rules is Array:
				for r in (d_rules as Array):
					var rs: String = str(r).strip_edges()
					if rs != "" and not out.has(rs):
						out.append(rs)
	return out


static func has_side_rule(
	zone_id: String,
	in_distortion_field: bool,
	rule_id: String,
	path: String = FIELD_EFFECTS_PATH
) -> bool:
	var target: String = rule_id.strip_edges()
	if target == "":
		return false
	var zc: Dictionary = get_zone_config(zone_id, path)
	var z_rules: Variant = zc.get("side_rules_119b", [])
	if z_rules is Array and (z_rules as Array).has(target):
		return true
	if in_distortion_field:
		var cfg: Dictionary = load_config(path)
		var ov: Variant = cfg.get("overlay_distortion", {})
		if ov is Dictionary:
			var d_rules: Variant = (ov as Dictionary).get("side_rules_119b", [])
			if d_rules is Array and (d_rules as Array).has(target):
				return true
	return false
