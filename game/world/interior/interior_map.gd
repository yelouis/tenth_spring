class_name InteriorMap
extends RefCounted

## game/world/interior/interior_map.gd — Interior JSON Loader, Registry & Floor Compiler (Item 57)
## Contract: docs/implementation_plan_dc_trial.md §11.3 C & docs/design_neighbourhoods_and_caricature.md §7.7

const InteriorTiles := preload("res://world/interior/interior_tiles.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")

const INTERIORS_ROOT_DIR := "res://data/interiors"
const MIN_WIDTH: int = 12
const MIN_HEIGHT: int = 10

static var _interiors_dir_override: String = ""

static func set_interiors_dir_override(dir_path: String) -> void:
	_interiors_dir_override = dir_path.strip_edges()

static func interiors_root_dir() -> String:
	return _interiors_dir_override if not _interiors_dir_override.is_empty() else INTERIORS_ROOT_DIR

static func interior_dir_for_place(place_id: String) -> String:
	var sl := NeighbourhoodsRef.place_slug(place_id)
	if sl.is_empty():
		printerr("[PLACE MISSING] InteriorMap.interior_dir_for_place")
		return ""
	return interiors_root_dir().path_join(sl)

const CAPSTONE_STAMP_IDS: Dictionary = {
	119: true, # int_obs_slit_window
	122: true, # int_radio_console
	127: true, # int_calder_cipher_desk
	130: true, # int_sanctum_dais
	132: true, # int_keystone_pedestal
}

static var _stamp_num_by_id: Dictionary = {}

static func _ensure_stamp_lookup() -> void:
	if _stamp_num_by_id.size() == TileSynth2.STAMP_TABLE.size():
		return
	_stamp_num_by_id.clear()
	for k in TileSynth2.STAMP_TABLE.keys():
		var sdef: Dictionary = TileSynth2.STAMP_TABLE[k]
		var aid := str(sdef.get("id", ""))
		if not aid.is_empty():
			_stamp_num_by_id[aid] = int(k)

## A piece a room may hold: one of the table's first 137 rows, or a later one drawn for rooms (its id starts with "int_").
static func is_indoor_stamp(sid: int) -> bool:
	return TileSynth2.STAMP_TABLE.has(sid) and (sid <= 137 or str(TileSynth2.STAMP_TABLE[sid]["id"]).begins_with("int_"))

## The tiles a switch answers on: its own, and the ones in "also_at" when its box is wider than a tile.
static func switch_tiles(sw: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var rows: Array = [sw.get("at", null)]
	if sw.get("also_at") is Array:
		rows.append_array(sw["also_at"] as Array)
	for r in rows:
		var p: Variant = _parse_vec2i(r)
		if p is Vector2i:
			out.append(p as Vector2i)
	return out

static func resolve_stamp_id(raw_stamp: Variant) -> int:
	_ensure_stamp_lookup()
	if typeof(raw_stamp) == TYPE_INT or (typeof(raw_stamp) == TYPE_FLOAT and float(raw_stamp) == floor(float(raw_stamp))):
		var sid := int(raw_stamp)
		return sid if is_indoor_stamp(sid) else -1
	if typeof(raw_stamp) == TYPE_STRING:
		var s := str(raw_stamp).strip_edges()
		if s.is_valid_int():
			var sid_s := s.to_int()
			return sid_s if is_indoor_stamp(sid_s) else -1
		return int(_stamp_num_by_id.get(s, -1))
	return -1

static func _list_json_files_in_dir(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	if dir_path.is_empty():
		return out
	var da := DirAccess.open(dir_path)
	if da == null:
		return out
	var names: Array[String] = []
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if not da.current_is_dir() and fn.ends_with(".json"):
			names.append(fn)
		fn = da.get_next()
	da.list_dir_end()
	names.sort()
	for n in names:
		out.append(dir_path.path_join(n))
	return out

static func list_place_interior_paths(place_id: String) -> Array[String]:
	var pdir := interior_dir_for_place(place_id)
	return _list_json_files_in_dir(pdir)

static func list_place_house_interior_paths(place_id: String) -> Array[String]:
	return list_place_subdir_interior_paths(place_id, "houses")

static func list_all_place_interior_paths(place_id: String) -> Array[String]:
	return _collect_place_interior_paths(interior_dir_for_place(place_id))

static func list_all_interior_paths() -> Array[String]:
	var out: Array[String] = []
	var root := interiors_root_dir()
	var da := DirAccess.open(root)
	if da == null:
		return out
	var subdirs: Array[String] = []
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if da.current_is_dir() and not fn.begins_with("."):
			subdirs.append(fn)
		fn = da.get_next()
	da.list_dir_end()
	subdirs.sort()
	for sd in subdirs:
		for p in _collect_place_interior_paths(root.path_join(sd)):
			out.append(p)
	return out

static func list_place_subdir_interior_paths(place_id: String, subdir: String) -> Array[String]:
	var pdir := interior_dir_for_place(place_id)
	if pdir.is_empty():
		return []
	return _list_json_files_in_dir(pdir.path_join(subdir))

static func list_place_line_interior_paths(place_id: String) -> Array[String]:
	return list_place_subdir_interior_paths(place_id, "lines")

# Thin compatibility wrappers kept for existing DC tests and check_interior.gd (Item 179 §3.1 step 3).
static func list_dc_interior_paths() -> Array[String]:
	return list_place_interior_paths("city:washington-dc")

static func list_all_dc_interior_paths() -> Array[String]:
	return list_all_place_interior_paths("city:washington-dc")

static func _collect_place_interior_paths(pdir: String) -> Array[String]:
	var out := _list_json_files_in_dir(pdir)
	for sub in ["houses", "lines"]:
		for sp in _list_json_files_in_dir(pdir.path_join(sub)):
			out.append(sp)
	return out

static func resolve_interior_path(interior_key: String) -> String:
	var k := interior_key.strip_edges()
	if k.is_empty():
		return ""
	if k.begins_with("res://") or k.begins_with("user://"):
		return k if FileAccess.file_exists(k) else ""
	var ci := k.find(":")
	if ci > 0:
		var pfx := k.substr(0, ci).strip_edges()
		var fname := k.substr(ci + 1).strip_edges()
		if fname.ends_with(".json"):
			fname = fname.trim_suffix(".json")
		var pid := NeighbourhoodsRef.place_id_from_interior(k)
		var place_sl := NeighbourhoodsRef.place_slug(pid) if not pid.is_empty() else pfx
		var pdir := interiors_root_dir().path_join(place_sl)
		var direct := pdir.path_join(fname + ".json")
		if FileAccess.file_exists(direct):
			return direct
		var house_direct := pdir.path_join("houses").path_join(fname + ".json")
		if FileAccess.file_exists(house_direct):
			return house_direct
		var line_stem := fname.trim_prefix("line-") if fname.begins_with("line-") else fname
		var line_direct := pdir.path_join("lines").path_join(line_stem + ".json")
		if FileAccess.file_exists(line_direct):
			return line_direct
		var line_exact := pdir.path_join("lines").path_join(fname + ".json")
		if FileAccess.file_exists(line_exact):
			return line_exact
		if not pid.is_empty():
			for p in list_all_place_interior_paths(pid):
				var doc := load_json(p)
				if str(doc.get("id", "")) == k:
					return p
		return ""
	var stem := k.trim_suffix(".json")
	for p in list_all_interior_paths():
		if p.get_file().get_basename() == stem:
			return p
		var doc := load_json(p)
		if str(doc.get("id", "")) == k:
			return p
	return ""

static func load_json(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	if txt.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}

static func _is_int(v: Variant) -> bool:
	if typeof(v) == TYPE_INT:
		return true
	if typeof(v) == TYPE_FLOAT:
		return float(v) == floor(float(v))
	return false

static func _parse_vec2i(v: Variant) -> Variant:
	if v is Array and (v as Array).size() == 2:
		var a: Array = v
		if _is_int(a[0]) and _is_int(a[1]):
			return Vector2i(int(a[0]), int(a[1]))
	return null

static func _parse_rect2i(v: Variant) -> Variant:
	if v is Array and (v as Array).size() == 4:
		var a: Array = v
		if _is_int(a[0]) and _is_int(a[1]) and _is_int(a[2]) and _is_int(a[3]):
			var rw := int(a[2])
			var rh := int(a[3])
			if rw > 0 and rh > 0:
				return Rect2i(int(a[0]), int(a[1]), rw, rh)
	return null

static func compile(doc: Dictionary) -> Dictionary:
	_ensure_stamp_lookup()
	var rule_errors: Dictionary = {
		"I1": [],
		"I2": [],
		"I3": [],
		"I4": [],
		"I5": [],
		"I6": [],
	}
	var interior_id := str(doc.get("id", "unknown"))
	var area_id := str(doc.get("area_id", ""))
	var title := str(doc.get("title", interior_id))
	var atmosphere := str(doc.get("atmosphere", "normal"))
	var art_pending := 0
	var total_stamps := 0

	var floors_v: Variant = doc.get("floors", null)
	if not (floors_v is Array) or (floors_v as Array).is_empty():
		(rule_errors["I1"] as Array).append("floors must be a non-empty array")
		return {
			"ok": false,
			"id": interior_id,
			"area_id": area_id,
			"title": title,
			"atmosphere": atmosphere,
			"floors": [],
			"floor_by_id": {},
			"total_stamps": 0,
			"art_pending": 0,
			"rule_errors": rule_errors,
		}

	var floors_raw: Array = floors_v
	var compiled_floors: Array[Dictionary] = []
	var floor_by_id: Dictionary = {}

	for f_idx in range(floors_raw.size()):
		var f_v: Variant = floors_raw[f_idx]
		if not (f_v is Dictionary):
			(rule_errors["I1"] as Array).append("floor %d is not a dictionary" % f_idx)
			continue
		var fd: Dictionary = f_v
		var fid := str(fd.get("floor_id", str(f_idx)))
		var label := str(fd.get("label", fid))
		var theme := str(fd.get("theme", "stone"))
		var encounter_zone := ""
		if fd.has("encounter_zone"):
			var ez_v: Variant = fd.get("encounter_zone", null)
			if typeof(ez_v) != TYPE_STRING:
				(rule_errors["I1"] as Array).append("floor %s 'encounter_zone' must be a string" % fid)
			else:
				encounter_zone = str(ez_v).strip_edges().to_lower()
		var patrol_arr: Array[Vector2i] = []
		if fd.has("patrol_at"):
			var pat_v: Variant = fd.get("patrol_at", null)
			if not (pat_v is Array):
				(rule_errors["I1"] as Array).append("floor %s 'patrol_at' must be an array" % fid)
			else:
				for p_idx in range((pat_v as Array).size()):
					var pv: Variant = _parse_vec2i((pat_v as Array)[p_idx])
					if not (pv is Vector2i):
						(rule_errors["I1"] as Array).append("floor %s patrol_at[%d] must be [x, y] integers" % [fid, p_idx])
					else:
						patrol_arr.append(pv as Vector2i)
		var kit := str(fd.get("kit", "")).strip_edges()
		if not kit.is_empty() and not InteriorTiles.has_kit(kit):
			(rule_errors["I6"] as Array).append("floor %s unknown kit '%s'" % [fid, kit])
		var is_dark := false
		if fd.has("dark"):
			var dark_v: Variant = fd.get("dark", null)
			if typeof(dark_v) != TYPE_BOOL or not bool(dark_v):
				(rule_errors["I1"] as Array).append("floor %s 'dark' must be boolean true when present" % fid)
			else:
				is_dark = true
		var w_v: Variant = fd.get("width", 0)
		var h_v: Variant = fd.get("height", 0)
		if not _is_int(w_v) or not _is_int(h_v):
			(rule_errors["I1"] as Array).append("floor %s width/height must be integers" % fid)
			continue
		var w := int(w_v)
		var h := int(h_v)
		if w < MIN_WIDTH or h < MIN_HEIGHT:
			(rule_errors["I1"] as Array).append("floor %s size %dx%d < minimum %dx%d" % [fid, w, h, MIN_WIDTH, MIN_HEIGHT])

		var grid_v: Variant = fd.get("grid", null)
		var grid_ok := true
		if not (grid_v is Array) or (grid_v as Array).size() != h:
			(rule_errors["I1"] as Array).append("floor %s grid row count does not match height %d" % [fid, h])
			grid_ok = false
		var tiles := PackedByteArray()
		tiles.resize(maxi(1, w * h))
		tiles.fill(InteriorTiles.TILE_INT_VOID_BLACK)
		var door_mats: Array[Vector2i] = []

		if grid_ok:
			var grid_arr: Array = grid_v
			for y in range(h):
				var row_v: Variant = grid_arr[y]
				if typeof(row_v) != TYPE_STRING or str(row_v).length() != w:
					(rule_errors["I1"] as Array).append("floor %s row %d length != width %d" % [fid, y, w])
					grid_ok = false
					break
				var r_str: String = row_v
				for x in range(w):
					var ch: String = r_str[x]
					if not InteriorTiles.TOKEN_TO_CLASS.has(ch):
						(rule_errors["I2"] as Array).append("floor %s unknown token '%s' at (%d,%d)" % [fid, ch, x, y])
						tiles[y * w + x] = InteriorTiles.TILE_INT_VOID_BLACK
					else:
						var cls: int = int(InteriorTiles.TOKEN_TO_CLASS[ch])
						tiles[y * w + x] = cls
						if cls == InteriorTiles.TILE_INT_DOOR_MAT:
							door_mats.append(Vector2i(x, y))

		if f_idx == 0 and grid_ok and door_mats.is_empty():
			(rule_errors["I2"] as Array).append("ground floor %s has no door_mat ('D')" % fid)

		var stamps_compiled: Array[Dictionary] = []
		var stamps_v: Variant = fd.get("stamps", [])
		if stamps_v is Array:
			for st_v in (stamps_v as Array):
				if not (st_v is Dictionary):
					continue
				var std: Dictionary = st_v
				if str(std.get("art", "")) == "pending":
					art_pending += 1
					(rule_errors["I6"] as Array).append("floor %s stamp has art=pending" % fid)
				var sid := resolve_stamp_id(std.get("stamp", null))
				if not is_indoor_stamp(sid):
					(rule_errors["I6"] as Array).append("floor %s stamp '%s' is not an indoor piece" % [fid, str(std.get("stamp", ""))])
					continue
				var at_p: Variant = _parse_vec2i(std.get("at", null))
				if not (at_p is Vector2i):
					(rule_errors["I5"] as Array).append("floor %s stamp %d invalid 'at'" % [fid, sid])
					continue
				var sdef: Dictionary = TileSynth2.get_stamp_def(sid)
				var sw := int(sdef.get("w", 1))
				var sh := int(sdef.get("h", 1))
				var sbase := int(sdef.get("base_rows", sh))
				var gate_id := str(std.get("gate_id", ""))
				var clearable := bool(std.get("clearable", false))
				var capstone := bool(std.get("capstone", CAPSTONE_STAMP_IDS.has(sid)))
				stamps_compiled.append({
					"stamp_id": sid,
					"id": str(sdef.get("id", "")),
					"path": str(sdef.get("path", "")),
					"at": at_p as Vector2i,
					"w": sw,
					"h": sh,
					"base_rows": sbase,
					"gate_id": gate_id,
					"clearable": clearable,
					"capstone": capstone,
				})
				total_stamps += 1

		var stairs_arr: Array[Dictionary] = []
		for sv in (fd.get("stairs", []) as Array):
			if sv is Dictionary:
				var sd: Dictionary = sv
				if str(sd.get("art", "")) == "pending":
					art_pending += 1
					(rule_errors["I6"] as Array).append("floor %s stair has art=pending" % fid)
				stairs_arr.append(sd)

		var warps_arr: Array[Dictionary] = []
		for wv in (fd.get("warps", []) as Array):
			if wv is Dictionary:
				var wd: Dictionary = wv
				if str(wd.get("art", "")) == "pending":
					art_pending += 1
					(rule_errors["I6"] as Array).append("floor %s warp has art=pending" % fid)
				warps_arr.append(wd)

		var switches_arr: Array[Dictionary] = []
		for swv in (fd.get("switches", []) as Array):
			if swv is Dictionary:
				switches_arr.append(swv as Dictionary)

		var npcs_arr: Array[Dictionary] = []
		for nv in (fd.get("npcs", []) as Array):
			if nv is Dictionary:
				var nd: Dictionary = nv
				if str(nd.get("art", "")) == "pending":
					art_pending += 1
					(rule_errors["I6"] as Array).append("floor %s npc has art=pending" % fid)
				npcs_arr.append(nd)

		var items_arr: Array[Dictionary] = []
		for iv in (fd.get("items", []) as Array):
			if iv is Dictionary:
				items_arr.append(iv as Dictionary)

		var signs_arr: Array[Dictionary] = []
		for sgv in (fd.get("signs", []) as Array):
			if sgv is Dictionary:
				signs_arr.append(sgv as Dictionary)

		var fixtures_compiled: Array[Dictionary] = []
		var fixtures_v: Variant = fd.get("fixtures", [])
		if fixtures_v is Array:
			for fx_v in (fixtures_v as Array):
				if not (fx_v is Dictionary):
					continue
				var fxd := fx_v as Dictionary
				if str(fxd.get("art", "")) == "pending":
					art_pending += 1
					(rule_errors["I6"] as Array).append("floor %s fixture has art=pending" % fid)
				var fx_id := str(fxd.get("fixture", "")).strip_edges()
				if fx_id.is_empty() or not InteriorTiles.has_fixture(fx_id):
					(rule_errors["I6"] as Array).append("floor %s invalid fixture '%s'" % [fid, fx_id])
					continue
				var at_fx: Variant = _parse_vec2i(fxd.get("at", null))
				if not (at_fx is Vector2i):
					(rule_errors["I5"] as Array).append("floor %s fixture %s invalid 'at'" % [fid, fx_id])
					continue
				var fdef := InteriorTiles.get_fixture_def(fx_id)
				fixtures_compiled.append({
					"fixture": fx_id,
					"at": at_fx as Vector2i,
					"w": int(fdef.get("w", 1)),
					"h": int(fdef.get("h", 1)),
					"base_rows": int(fdef.get("base_rows", 1)),
					"layer": str(fdef.get("layer", "l1")),
				})

		var tool_tiles_arr: Array[Dictionary] = []
		if fd.has("tool_tiles"):
			var tt_v: Variant = fd.get("tool_tiles", null)
			if not (tt_v is Array):
				(rule_errors["I1"] as Array).append("floor %s 'tool_tiles' must be an array" % fid)
			else:
				for tt_idx in range((tt_v as Array).size()):
					var entry_v: Variant = (tt_v as Array)[tt_idx]
					if not (entry_v is Dictionary):
						(rule_errors["I1"] as Array).append("floor %s tool_tiles[%d] must be a dictionary" % [fid, tt_idx])
						continue
					var entry: Dictionary = entry_v
					var rv: Variant = _parse_rect2i(entry.get("rect", null))
					if not (rv is Rect2i):
						(rule_errors["I1"] as Array).append("floor %s tool_tiles[%d] 'rect' must be [x, y, w, h] integers" % [fid, tt_idx])
						continue
					tool_tiles_arr.append({
						"tool": str(entry.get("tool", "")).strip_edges(),
						"rect": rv as Rect2i,
					})
		var unseen_walls_arr: Array[Rect2i] = []
		if fd.has("unseen_walls"):
			var uw_v: Variant = fd.get("unseen_walls", null)
			if not (uw_v is Array):
				(rule_errors["I1"] as Array).append("floor %s 'unseen_walls' must be an array" % fid)
			else:
				for uw_idx in range((uw_v as Array).size()):
					var uw_rv: Variant = _parse_rect2i((uw_v as Array)[uw_idx])
					if not (uw_rv is Rect2i):
						(rule_errors["I1"] as Array).append("floor %s unseen_walls[%d] must be [x, y, w, h] integers" % [fid, uw_idx])
						continue
					unseen_walls_arr.append(uw_rv as Rect2i)
		var floor_behind := ""
		if fd.has("behind"):
			var bh_v: Variant = fd.get("behind", null)
			if typeof(bh_v) != TYPE_STRING:
				(rule_errors["I1"] as Array).append("floor %s 'behind' must be a string" % fid)
			else:
				floor_behind = str(bh_v).strip_edges()

		var cf := {
			"index": f_idx,
			"floor_id": fid,
			"label": label,
			"theme": theme,
			"kit": kit,
			"dark": is_dark,
			"picture": str(fd.get("picture", "")).strip_edges(),
			"lights": fd.get("lights", {}),
			"encounter_zone": encounter_zone,
			"patrol_at": patrol_arr,
			"tool_tiles": tool_tiles_arr,
			"unseen_walls": unseen_walls_arr,
			"behind": floor_behind,
			"w": w,
			"h": h,
			"grid_ok": grid_ok,
			"tiles": tiles,
			"door_mats": door_mats,
			"stamps": stamps_compiled,
			"fixtures": fixtures_compiled,
			"stairs": stairs_arr,
			"warps": warps_arr,
			"switches": switches_arr,
			"npcs": npcs_arr,
			"items": items_arr,
			"signs": signs_arr,
		}
		compiled_floors.append(cf)
		floor_by_id[fid] = f_idx

	return {
		"ok": true,
		"id": interior_id,
		"area_id": area_id,
		"title": title,
		"atmosphere": atmosphere,
		"floors": compiled_floors,
		"floor_by_id": floor_by_id,
		"total_stamps": total_stamps,
		"art_pending": art_pending,
		"rule_errors": rule_errors,
	}
