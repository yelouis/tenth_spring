class_name DistortionFields
extends RefCounted

## game/world/distortion_fields.gd — Deterministic Distortion Field Scheduler & Placement (Slice 3, Item 46)
## Contract: docs/implementation_plan_world_generation_slice3.md §5,
##           docs/design_encounters_and_haunted_zones.md §3a

const Grid := preload("res://world/grid.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")

const DEFAULT_INTERVAL_DAYS: int = 3
const ESCALATED_INTERVAL_DAYS: int = 2
const DURATION_MINUTES: int = 1440 # 24 game hours = 1 game day
const FIELD_SIZE_CELLS: int = 5 # 5x5 cells (radius 2 around center)
const FIELD_HALF_EXTENT: int = 2
const RADIUS_MILES: float = 10.0
const METERS_PER_MILE: float = 1609.344
const FOREIGN_SHARE: float = 0.40
const ULTRA_BEAST_SHARE: float = 0.02 # 1 in 50 of foreign draws
const SALT_FIELD_PICK: int = 301


static func _get_config() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		return (ml as SceneTree).root.get_node_or_null("/root/Config")
	return null


static func get_interval_days(anchors_held: int = 0) -> int:
	var cfg := _get_config()
	if anchors_held >= 6:
		if cfg != null and "distortion_field_interval_escalated_game_days" in cfg:
			return maxi(1, int(cfg.get("distortion_field_interval_escalated_game_days")))
		return ESCALATED_INTERVAL_DAYS
	if cfg != null and "distortion_field_interval_game_days" in cfg:
		return maxi(1, int(cfg.get("distortion_field_interval_game_days")))
	return DEFAULT_INTERVAL_DAYS


static func get_duration_minutes() -> int:
	var cfg := _get_config()
	if cfg != null and "distortion_field_duration_game_days" in cfg:
		return maxi(1, int(cfg.get("distortion_field_duration_game_days"))) * DURATION_MINUTES
	return DURATION_MINUTES


static func get_foreign_share() -> float:
	var cfg := _get_config()
	if cfg != null and "distortion_field_foreign_share" in cfg:
		return clampf(float(cfg.get("distortion_field_foreign_share")), 0.0, 1.0)
	return FOREIGN_SHARE


static func get_ultra_beast_share() -> float:
	var cfg := _get_config()
	if cfg != null and "ultra_beast_field_share" in cfg:
		return clampf(float(cfg.get("ultra_beast_field_share")), 0.0, 1.0)
	return ULTRA_BEAST_SHARE


static func is_field_day(game_epoch_minutes: int, anchors_held: int = 0) -> bool:
	var interval_days: int = get_interval_days(anchors_held)
	var game_day: int = floori(float(maxi(0, game_epoch_minutes)) / float(DURATION_MINUTES))
	return posmod(game_day, interval_days) == 0


static func hours_left_in_field(game_epoch_minutes: int) -> int:
	var dur_min: int = get_duration_minutes()
	var min_in_day: int = posmod(maxi(0, game_epoch_minutes), dur_min)
	return maxi(1, ceili(float(dur_min - min_in_day) / 60.0))

static func format_chip_text(hours_left: int) -> String:
	return "Distortion Field — %d h left" % maxi(1, hours_left)

static func is_cell_in_field(cell: Vector2i, field_center: Vector2i) -> bool:
	return absi(cell.x - field_center.x) <= FIELD_HALF_EXTENT and absi(cell.y - field_center.y) <= FIELD_HALF_EXTENT

static func get_field_cells(field_center: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in range(-FIELD_HALF_EXTENT, FIELD_HALF_EXTENT + 1):
		for dx in range(-FIELD_HALF_EXTENT, FIELD_HALF_EXTENT + 1):
			out.append(Vector2i(field_center.x + dx, field_center.y + dy))
	return out

static func select_field_center(
	world_seed: int,
	game_epoch_minutes: int,
	player_cell: Vector2i,
	candidate_cells: Array[Vector2i],
	max_radius_miles: float = RADIUS_MILES
) -> Variant:
	if candidate_cells.is_empty():
		return null
	var p_ll: Vector2 = Grid.cell_center_latlon(player_cell)
	var max_dist_m: float = max_radius_miles * METERS_PER_MILE
	var valid: Array[Vector2i] = []
	var seen: Dictionary = {}
	for c in candidate_cells:
		if seen.has(c):
			continue
		seen[c] = true
		var c_ll: Vector2 = Grid.cell_center_latlon(c)
		var d_m: float = Grid.ground_distance_m(p_ll.x, p_ll.y, c_ll.x, c_ll.y)
		if d_m <= max_dist_m + 1e-3:
			valid.append(c)

	if valid.is_empty():
		return null

	valid.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)

	var game_day: int = floori(float(maxi(0, game_epoch_minutes)) / float(DURATION_MINUTES))
	var h: int = TileSynth2.fnv1a32([world_seed, game_day, SALT_FIELD_PICK])
	var idx: int = posmod(h, valid.size())
	return valid[idx]

static func get_active_field(
	world_seed: int,
	game_epoch_minutes: int,
	current_place_id: String,
	player_cell: Vector2i,
	revealed_grass_cells: Array[Vector2i],
	anchors_held: int = 0
) -> Dictionary:
	if current_place_id.is_empty() or current_place_id == "home":
		return {"active": false}
	if not is_field_day(game_epoch_minutes, anchors_held):
		return {"active": false}

	var center_var: Variant = select_field_center(world_seed, game_epoch_minutes, player_cell, revealed_grass_cells)
	if center_var == null:
		return {"active": false}
	var center: Vector2i = center_var
	var h_left: int = hours_left_in_field(game_epoch_minutes)
	return {
		"active": true,
		"center": center,
		"min_cell": Vector2i(center.x - FIELD_HALF_EXTENT, center.y - FIELD_HALF_EXTENT),
		"max_cell": Vector2i(center.x + FIELD_HALF_EXTENT, center.y + FIELD_HALF_EXTENT),
		"hours_left": h_left,
		"chip_text": format_chip_text(h_left),
		"place_id": current_place_id,
	}


static func _extract_open_area_ids(place_id: String, open_area_states_or_db: Variant) -> Dictionary:
	var open_ids: Dictionary = {}
	if open_area_states_or_db is Object and (open_area_states_or_db as Object).has_method("get_neighbourhood_states"):
		var rows: Variant = (open_area_states_or_db as Object).call("get_neighbourhood_states", place_id)
		if rows is Array:
			for r_v in (rows as Array):
				if r_v is Dictionary and int((r_v as Dictionary).get("state", 0)) >= 1:
					var aid := str((r_v as Dictionary).get("area_id", "")).strip_edges()
					if not aid.is_empty():
						open_ids[aid] = true
	elif open_area_states_or_db is Dictionary:
		for k in (open_area_states_or_db as Dictionary).keys():
			var v: Variant = (open_area_states_or_db as Dictionary)[k]
			var is_open := false
			if v is Dictionary:
				is_open = int((v as Dictionary).get("state", 0)) >= 1
			elif v is bool:
				is_open = bool(v)
			else:
				is_open = int(v) >= 1
			if is_open:
				var aid := str(k).strip_edges()
				if not aid.is_empty():
					open_ids[aid] = true
	elif open_area_states_or_db is Array:
		for item in (open_area_states_or_db as Array):
			var aid := str(item).strip_edges()
			if not aid.is_empty():
				open_ids[aid] = true
	return open_ids


static func _area_cell_rect(area_dict: Dictionary) -> Rect2i:
	var orig: Vector2i = Neighbourhoods.block_origin(area_dict)
	var cells_v: Variant = area_dict.get("cells", [1, 1])
	var cols := 1
	var rows := 1
	if cells_v is Array:
		var carr: Array = cells_v
		cols = maxi(1, int(carr[0])) if carr.size() >= 1 else 1
		rows = maxi(1, int(carr[1])) if carr.size() >= 2 else 1
	return Rect2i(orig.x, orig.y, cols, rows)


## Deterministic daily whole-neighbourhood / route Distortion Field selector for caricature cities (Item 131).
static func get_active_city_field(
	world_seed: int,
	game_epoch_minutes: int,
	place_id: String,
	open_area_states_or_db: Variant,
	anchors_held: int = 0
) -> Dictionary:
	if place_id.is_empty() or place_id == "home" or not Neighbourhoods.has_city(place_id):
		return {"active": false}
	if not is_field_day(game_epoch_minutes, anchors_held):
		return {"active": false}

	var open_ids := _extract_open_area_ids(place_id, open_area_states_or_db)
	if open_ids.is_empty():
		return {"active": false}

	var city_dict: Dictionary = Neighbourhoods.city(place_id)
	var candidates: Array[String] = []
	# Collect open non-camp outdoor areas: neighbourhoods and routes (camp excluded; 0 tall grass).
	var hoods_v: Variant = city_dict.get("neighbourhoods", [])
	if hoods_v is Array:
		for h_v in (hoods_v as Array):
			if h_v is Dictionary:
				var hid := str((h_v as Dictionary).get("id", ""))
				if not hid.is_empty() and open_ids.has(hid):
					candidates.append(hid)

	var routes_v: Variant = city_dict.get("routes", [])
	if routes_v is Array:
		for r_v in (routes_v as Array):
			if not (r_v is Dictionary):
				continue
			var r_d: Dictionary = r_v
			var rid := str(r_d.get("id", ""))
			if rid.is_empty():
				continue
			var route_open := open_ids.has(rid)
			if not route_open:
				var legs_v: Variant = r_d.get("legs", [])
				if legs_v is Array:
					for li in range((legs_v as Array).size()):
						if open_ids.has("%s#%d" % [rid, li + 1]):
							route_open = true
							break
			if route_open:
				candidates.append(rid)

	if candidates.is_empty():
		return {"active": false}
	candidates.sort()

	var game_day: int = floori(float(maxi(0, game_epoch_minutes)) / float(DURATION_MINUTES))
	var h: int = TileSynth2.fnv1a32([world_seed, game_day, SALT_FIELD_PICK])
	var idx: int = posmod(h, candidates.size())
	var picked_id: String = candidates[idx]

	var leg_area_ids: Array[String] = []
	var cell_rects: Array[Rect2i] = []
	var route_dict: Dictionary = Neighbourhoods.route(picked_id)
	if not route_dict.is_empty():
		var legs_arr: Array = route_dict.get("legs", [])
		for li in range(legs_arr.size()):
			var leg_id := "%s#%d" % [picked_id, li + 1]
			leg_area_ids.append(leg_id)
			var leg_area: Dictionary = Neighbourhoods.area(leg_id)
			if not leg_area.is_empty():
				cell_rects.append(_area_cell_rect(leg_area))
	else:
		leg_area_ids.append(picked_id)
		var hood_area: Dictionary = Neighbourhoods.area(picked_id)
		if not hood_area.is_empty():
			cell_rects.append(_area_cell_rect(hood_area))

	var min_cell := Vector2i.ZERO
	var max_cell := Vector2i.ZERO
	if not cell_rects.is_empty():
		min_cell = cell_rects[0].position
		max_cell = cell_rects[0].position + cell_rects[0].size - Vector2i.ONE
		for ri in range(1, cell_rects.size()):
			var rc: Rect2i = cell_rects[ri]
			min_cell.x = mini(min_cell.x, rc.position.x)
			min_cell.y = mini(min_cell.y, rc.position.y)
			max_cell.x = maxi(max_cell.x, rc.position.x + rc.size.x - 1)
			max_cell.y = maxi(max_cell.y, rc.position.y + rc.size.y - 1)

	var h_left: int = hours_left_in_field(game_epoch_minutes)
	return {
		"active": true,
		"area_id": picked_id,
		"leg_area_ids": leg_area_ids,
		"cell_rects": cell_rects,
		"min_cell": min_cell,
		"max_cell": max_cell,
		"hours_left": h_left,
		"chip_text": format_chip_text(h_left),
		"place_id": place_id,
	}


static func is_area_in_city_field(field_info: Dictionary, area_id: String) -> bool:
	if not bool(field_info.get("active", false)) or area_id.is_empty():
		return false
	var target := str(field_info.get("area_id", ""))
	if area_id == target:
		return true
	var legs: Array = field_info.get("leg_area_ids", [])
	if legs.has(area_id):
		return true
	var bare := area_id.split("#")[0] if area_id.contains("#") else area_id
	return bare == target
