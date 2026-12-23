class_name DexNavService
extends RefCounted

## game/encounters/dexnav_service.gd — Pure DexNav-Style Search Service (Item 141, Phase 6 Slice P6-5)
## Contract: docs/implementation_plan_encounters_and_catching.md §4.4, §6.2, §7 P6-5, §7h;
##           Decision 97 Option A, Decision 108 (Item 144 first-partner pool exclusion).

const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const SpawnDirector := preload("res://encounters/spawn_director.gd")
const CaricatureCheck := preload("res://world/caricature/caricature_check.gd")
const CaricatureWalkerGrid := preload("res://world/caricature/caricature_walker_grid.gd")

const MAX_SEARCH_LEVEL: int = 999
## Decision 108 / Item 144: first-partner first forms leave every zone pool (Distortion Fields only).
const EXCLUDED_FIRST_PARTNER_DEXES: Array[int] = [328, 607, 856]
const PRIMARY_MIN_DIST: int = 4
const PRIMARY_MAX_DIST: int = 10
const FALLBACK_MIN_DIST: int = 2
const FALLBACK_MAX_DIST: int = 14
const WIDE_BAND_SPAN: int = 6
const DEFAULT_TIMEOUT_STEPS: int = 36
const TIMEOUT_BFS_MARGIN: int = 20

const MSG_NO_TALL_GRASS := "No tall grass nearby to search."
const MSG_NOT_IN_AREA := "That species cannot be found here."
const MSG_NOT_MET := "You haven't met this Pokémon yet."
const MSG_LEFT_AREA := "Search ended - left the area."
const MSG_ENTERED_INTERIOR := "Search ended - entered a building."
const MSG_INTERRUPTED := "A wild encounter interrupted the search."
const MSG_TIMEOUT := "The rustling stopped..."
const MSG_CANCELLED := "Search cancelled."

const _CARDINAL_DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
static var _legendary_set_cache: Dictionary = {}

var _active: bool = false
var _target_dex: int = 0
var _target_tile: Vector2i = Vector2i(-1, -1)
var _area_id: String = ""
var _search_level: int = 0
var _chain: int = 0
var _chain_area_id: String = ""
var _steps_taken: int = 0
var _step_budget: int = DEFAULT_TIMEOUT_STEPS
var _target_bfs_dist: int = 0
var _pending_encounter_from_dexnav: bool = false
var _pending_encounter_dex: int = 0
var _last_message: String = ""
var _last_cancel_reason: String = ""

static func _get_legendary_set() -> Dictionary:
	if _legendary_set_cache.is_empty():
		var arr_v: Variant = SpawnDirector.get_spawn_tables().get("excluded_legendary_mythical_dex", [])
		if arr_v is Array:
			for dv in (arr_v as Array): _legendary_set_cache[int(dv)] = true
	return _legendary_set_cache

static func is_excluded_first_partner(dex: int) -> bool:
	return EXCLUDED_FIRST_PARTNER_DEXES.has(dex)

## Bonus preview helpers matching EncounterRoller._roll_dexnav_encounter (encounter_roller.gd:125-141).
static func compute_potential_stars(search_level: int, chain: int = 0) -> int:
	var sl := maxi(0, search_level); var ch := maxi(0, chain)
	var base_31 := 3 if sl >= 50 else (2 if sl >= 25 else (1 if sl >= 5 else 0))
	var chain_31 := 1 if (ch > 0 and (ch % 5) == 0) else 0
	return mini(3, base_31 + chain_31)

static func compute_ha_chance(search_level: int) -> float:
	var sl := maxi(0, search_level)
	return 0.25 if sl >= 50 else (0.20 if sl >= 25 else (0.15 if sl >= 10 else 0.0))

static func compute_level_boost(chain: int) -> int:
	return mini(10, floori(float(maxi(0, chain)) / 5.0))

static func compute_shiny_rerolls(chain: int) -> int:
	var ch := maxi(0, chain)
	return 4 if ch >= 50 else (2 if ch >= 20 else (1 if ch >= 5 else 0))

static func format_direction_hint(from_tile: Vector2i, to_tile: Vector2i) -> Dictionary:
	var dx := to_tile.x - from_tile.x; var dy := to_tile.y - from_tile.y
	var adx: int = abs(dx); var ady: int = abs(dy); var manhattan := adx + ady
	if manhattan == 0:
		return {"dx": 0, "dy": 0, "manhattan": 0, "compass": "HERE", "label": "HERE"}
	var ns := ("N" if dy < 0 else "S") if (ady * 2 >= adx and dy != 0) else ""
	var ew := ("W" if dx < 0 else "E") if (adx * 2 >= ady and dx != 0) else ""
	var compass := ns + ew
	if compass.is_empty():
		compass = ("N" if dy < 0 else "S") if ady >= adx else ("W" if dx < 0 else "E")
	return {"dx": dx, "dy": dy, "manhattan": manhattan, "compass": compass, "label": "%s %dt" % [compass, manhattan]}

static func _build_pokedex_lookup(db: Object, pokedex_map: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in pokedex_map.keys():
		if pokedex_map[k] is Dictionary: out[int(k)] = pokedex_map[k]
	if db != null and db.has_method("is_open") and bool(db.call("is_open")) and db.has_method("get_all_pokedex_entries"):
		var rows_v: Variant = db.call("get_all_pokedex_entries")
		if rows_v is Array:
			for rv in (rows_v as Array):
				if rv is Dictionary: out[int((rv as Dictionary).get("dex", 0))] = rv
	return out

static func _merge_pool_entries(merged: Dictionary, raw: Array[Dictionary], leg_set: Dictionary, weight_key: String, pool_share: float) -> void:
	if pool_share <= 0.0: return
	var clean: Array[Dictionary] = []
	var total_w := 0
	for e in raw:
		var dx := int(e.get("dex", 0))
		if dx < 1 or dx > 905 or leg_set.has(dx) or EXCLUDED_FIRST_PARTNER_DEXES.has(dx): continue
		var w := maxi(1, int(e.get("weight", 1)))
		clean.append({"dex": dx, "w": w}); total_w += w
	if total_w <= 0: return
	for c in clean:
		var dx := int(c["dex"]); var w := int(c["w"])
		var share := pool_share * (float(w) / float(total_w))
		if not merged.has(dx):
			merged[dx] = {"weight_regular": 0, "weight_haunted": 0, "effective_share": 0.0}
		var cur: Dictionary = merged[dx]
		cur[weight_key] = int(cur[weight_key]) + w
		cur["effective_share"] = float(cur["effective_share"]) + share

static func _sort_species_entries(a: Dictionary, b: Dictionary) -> bool:
	var sa := int(a.get("_share_micro", 0)); var sb := int(b.get("_share_micro", 0))
	return sa > sb if sa != sb else int(a.get("dex", 0)) < int(b.get("dex", 0))

## Builds current outdoor area's searchable species list respecting biome/region/time_band and excluding #328/#607/#856 + legendaries.
static func build_area_species_list(ctx: Dictionary, db: Object = null, pokedex_map: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if bool(ctx.get("in_haunted_interior", false)) or str(ctx.get("area_kind", "")).strip_edges().to_lower() == "camp":
		return out
	var zone := str(ctx.get("zone", "")).strip_edges()
	var zones_dict: Dictionary = SpawnDirector.get_spawn_tables().get("zones", {})
	if zone.is_empty() or not zones_dict.has(zone):
		return out
	var biome := str(ctx.get("biome", "city")).strip_edges()
	var region := str(ctx.get("region", "South Atlantic")).strip_edges()
	var time_band := str(ctx.get("time_band", "day")).strip_edges().to_lower()
	var gs := SpawnDirector.compute_ghost_share(zone, time_band, maxi(0, int(ctx.get("haunt_stage", 0))))
	var leg_set := _get_legendary_set()
	var merged: Dictionary = {}
	_merge_pool_entries(merged, SpawnDirector.filter_pool(zone, "regular", biome, region), leg_set, "weight_regular", 1.0 - gs)
	_merge_pool_entries(merged, SpawnDirector.filter_pool(zone, "haunted", biome, region), leg_set, "weight_haunted", gs)
	var dex_lookup := _build_pokedex_lookup(db, pokedex_map)
	var sortable: Array[Dictionary] = []
	for dx_v in merged.keys():
		var dx := int(dx_v); var m: Dictionary = merged[dx_v]
		var wr := int(m["weight_regular"]); var wh := int(m["weight_haunted"])
		var prow: Dictionary = dex_lookup.get(dx, {}) if dex_lookup.get(dx) is Dictionary else {}
		var is_caught := int(prow.get("caught", 0)) == 1
		var is_seen := is_caught or int(prow.get("seen", 0)) == 1
		var eff := float(m["effective_share"])
		sortable.append({
			"dex": dx, "pool": "both" if (wr > 0 and wh > 0) else ("haunted" if wh > 0 else "regular"),
			"weight_regular": wr, "weight_haunted": wh, "effective_share": eff,
			"_share_micro": roundi(eff * 1000000.0), "seen": is_seen, "caught": is_caught,
			"is_silhouette": (not is_seen and not is_caught),
			"search_level": clampi(int(prow.get("search_level", 0)), 0, MAX_SEARCH_LEVEL),
		})
	sortable.sort_custom(Callable(DexNavService, "_sort_species_entries"))
	for entry in sortable:
		entry.erase("_share_micro"); out.append(entry)
	return out

static func _sort_vec2i(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y if a.y != b.y else a.x < b.x

static func _is_synth_walkable(comp: Dictionary, lx: int, ly: int, w: int, h: int, omask: PackedByteArray, uncleared: Dictionary, balls: Dictionary, skip_border: bool) -> bool:
	if skip_border:
		if lx < 0 or lx >= w or ly < 0 or ly >= h: return false
	elif not CaricatureCheck._in_play_bounds(lx, ly, w, h, omask):
		return false
	var idx := ly * w + lx
	var solid: PackedByteArray = comp.get("solid_mask", PackedByteArray())
	if (solid.size() == w * h and solid[idx] == 1) or uncleared.has(Vector2i(lx, ly)): return false
	var cls := int((comp["class"] as PackedByteArray)[idx])
	if cls == TileSynth2.TILE_ITEM_BALL: return balls.has(Vector2i(lx, ly))
	var vbuf: PackedByteArray = comp.get("variant", PackedByteArray())
	var mbuf: PackedByteArray = comp.get("mask", PackedByteArray())
	return TileSynth2.is_walkable(cls, int(vbuf[idx]) if idx < vbuf.size() else 0, int(mbuf[idx]) if idx < mbuf.size() else 0)

## BFS/flood-fill strictly inside area_id selecting a reachable standable TILE_TALL_GRASS tile.
## Excludes player_tile, road, water, solid props, cleared/uncleared street Pokemon tiles, and out-of-area tiles.
static func pick_target_tile(grid_or_compiled: Variant, area_id: String, player_global_tile: Vector2i, rng: RandomNumberGenerator = null, opts: Dictionary = {}) -> Dictionary:
	var fail := {"ok": false, "reason": "no_tall_grass", "message": MSG_NO_TALL_GRASS, "tile": Vector2i(-1, -1)}
	var grid: CaricatureWalkerGrid = grid_or_compiled as CaricatureWalkerGrid if (grid_or_compiled is CaricatureWalkerGrid) else null
	var comp: Dictionary = grid_or_compiled as Dictionary if (grid_or_compiled is Dictionary) else (opts["compiled"] as Dictionary if opts.get("compiled") is Dictionary else {})
	if comp.is_empty() and grid != null:
		var cba: Variant = grid.get("_compiled_by_area")
		if cba is Dictionary and (cba as Dictionary).has(area_id): comp = (cba as Dictionary)[area_id] as Dictionary
	var w := int(comp.get("w", 0)); var h := int(comp.get("h", 0))
	var cls_buf: PackedByteArray = comp.get("class", PackedByteArray())
	if comp.is_empty() or w <= 0 or h <= 0 or cls_buf.size() != w * h or not comp.has("origin") or not comp.has("rows"): return fail
	var start_l := CaricatureWalkerGrid.global_to_local(comp, player_global_tile.x, player_global_tile.y)
	if start_l.x < 0 or start_l.x >= w or start_l.y < 0 or start_l.y >= h: return fail
	var var_buf: PackedByteArray = comp.get("variant", PackedByteArray())
	var mask_buf: PackedByteArray = comp.get("mask", PackedByteArray())
	var skip_border := bool(opts.get("skip_border_margin", false))
	var omask := CaricatureCheck._build_opening_mask(w, h, comp.get("openings", []) as Array) if (grid == null and not skip_border) else PackedByteArray()

	var all_street := {}; var cleared_st := {}; var uncleared_st := {}; var balls := {}; var extra_ex := {}
	for sp_v in (comp.get("street_pokemon", []) as Array):
		if sp_v is Dictionary: all_street[Vector2i(int((sp_v as Dictionary).get("x", -1)), int((sp_v as Dictionary).get("y", -1)))] = true
	for ct_v in (opts.get("cleared_street_local_tiles", []) as Array):
		if ct_v is Vector2i: cleared_st[ct_v] = true; all_street[ct_v] = true
	for k in all_street.keys():
		if not cleared_st.has(k): uncleared_st[k] = true
	for cb_v in (opts.get("collected_ball_local_tiles", []) as Array):
		if cb_v is Vector2i: balls[cb_v] = true
	for eb_v in (opts.get("extra_excluded_global_tiles", []) as Array):
		if eb_v is Vector2i: extra_ex[eb_v] = true

	var dist := PackedInt32Array(); dist.resize(w * h); dist.fill(-1)
	var queue: Array[Vector2i] = [start_l]; dist[start_l.y * w + start_l.x] = 0
	var t1: Array[Vector2i] = []; var t2: Array[Vector2i] = []; var t3: Array[Vector2i] = []
	var min_wide := 1000000; var max_sd := int(opts.get("max_search_dist", -1)); var head := 0
	while head < queue.size():
		var cur := queue[head]; head += 1
		var cidx := cur.y * w + cur.x; var dcur := dist[cidx]
		if cur != start_l and int(cls_buf[cidx]) == TileSynth2.TILE_TALL_GRASS and not all_street.has(cur):
			var standable := grid.is_local_tile_walkable(area_id, cur.x, cur.y, false) if grid != null else _is_synth_walkable(comp, cur.x, cur.y, w, h, omask, uncleared_st, balls, skip_border)
			if standable and not extra_ex.has(CaricatureWalkerGrid.local_to_global(comp, cur.x, cur.y)):
				var md: int = abs(cur.x - start_l.x) + abs(cur.y - start_l.y)
				if max_sd < 0 or md <= max_sd:
					if md >= PRIMARY_MIN_DIST and md <= PRIMARY_MAX_DIST: t1.append(cur)
					elif md >= FALLBACK_MIN_DIST and md <= FALLBACK_MAX_DIST: t2.append(cur)
					t3.append(cur); min_wide = mini(min_wide, md)
		for dv in _CARDINAL_DIRS:
			var nx := cur.x + dv.x; var ny := cur.y + dv.y
			if nx < 0 or nx >= w or ny < 0 or ny >= h: continue
			var nidx := ny * w + nx
			var nw := grid.is_local_tile_walkable(area_id, nx, ny, false) if grid != null else _is_synth_walkable(comp, nx, ny, w, h, omask, uncleared_st, balls, skip_border)
			if nw:
				if dist[nidx] < 0: dist[nidx] = dcur + 1; queue.append(Vector2i(nx, ny))
			elif int(cls_buf[nidx]) == TileSynth2.TILE_LEDGE:
				var lx2 := cur.x + dv.x * 2; var ly2 := cur.y + dv.y * 2
				if lx2 < 0 or lx2 >= w or ly2 < 0 or ly2 >= h: continue
				var lw := grid.is_local_tile_walkable(area_id, lx2, ly2, false) if grid != null else _is_synth_walkable(comp, lx2, ly2, w, h, omask, uncleared_st, balls, skip_border)
				if lw:
					var lidx2 := ly2 * w + lx2
					var lcls := int(cls_buf[lidx2])
					var lmask := int(mask_buf[lidx2]) if lidx2 < mask_buf.size() else 0
					if lcls == TileSynth2.TILE_ITEM_BALL: lcls = TileSynth2.TILE_GRASS; lmask = 0
					if TileSynth2.can_jump_ledge(TileSynth2.TILE_LEDGE, int(var_buf[nidx]) if nidx < var_buf.size() else 0, lcls, lmask, dv) and dist[lidx2] < 0:
						dist[lidx2] = dcur + 2; queue.append(Vector2i(lx2, ly2))

	var pool: Array[Vector2i] = []
	var tier := 3
	if not t1.is_empty(): pool = t1; tier = 1
	elif not t2.is_empty(): pool = t2; tier = 2
	elif not t3.is_empty():
		for pt in t3:
			if abs(pt.x - start_l.x) + abs(pt.y - start_l.y) <= min_wide + WIDE_BAND_SPAN: pool.append(pt)
	if pool.is_empty(): return fail
	pool.sort_custom(Callable(DexNavService, "_sort_vec2i"))
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null: r.randomize()
	var pick_l: Vector2i = pool[r.randi_range(0, pool.size() - 1)]
	return {
		"ok": true, "reason": "", "message": "", "area_id": area_id, "local_tile": pick_l,
		"tile": CaricatureWalkerGrid.local_to_global(comp, pick_l.x, pick_l.y),
		"bfs_dist": int(dist[pick_l.y * w + pick_l.x]),
		"manhattan_dist": int(abs(pick_l.x - start_l.x) + abs(pick_l.y - start_l.y)),
		"tier": tier, "candidate_count": pool.size(),
	}

func is_active() -> bool: return _active
func get_target_dex() -> int: return _target_dex if _active else 0
func get_target_tile() -> Vector2i: return _target_tile if _active else Vector2i(-1, -1)
func get_area_id() -> String: return _area_id
func get_search_level() -> int: return _search_level
func get_chain() -> int: return _chain
func get_steps_remaining() -> int: return maxi(0, _step_budget - _steps_taken) if _active else 0
func get_last_message() -> String: return _last_message
func get_last_cancel_reason() -> String: return _last_cancel_reason
func has_pending_encounter() -> bool: return _pending_encounter_from_dexnav

func get_state_snapshot(player_tile: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	return {
		"active": _active, "target_dex": get_target_dex(), "target_tile": get_target_tile(),
		"area_id": _area_id, "chain_area_id": _chain_area_id, "search_level": _search_level,
		"chain": _chain, "steps_taken": _steps_taken, "step_budget": _step_budget,
		"steps_remaining": get_steps_remaining(),
		"potential_stars": compute_potential_stars(_search_level, _chain),
		"ha_chance": compute_ha_chance(_search_level), "level_boost": compute_level_boost(_chain),
		"shiny_rerolls": compute_shiny_rerolls(_chain),
		"hint": format_direction_hint(player_tile, _target_tile) if (_active and player_tile != Vector2i(-1, -1)) else {},
		"pending_encounter": _pending_encounter_from_dexnav,
		"last_message": _last_message, "last_cancel_reason": _last_cancel_reason,
	}

func start_search(target_dex: int, area_id: String, player_global_tile: Vector2i, grid_or_compiled: Variant, area_ctx: Dictionary, db: Object = null, rng: RandomNumberGenerator = null, opts: Dictionary = {}) -> Dictionary:
	if target_dex < 1 or target_dex > 905 or EXCLUDED_FIRST_PARTNER_DEXES.has(target_dex):
		_last_message = MSG_NOT_IN_AREA
		return {"ok": false, "reason": "species_not_in_area", "message": MSG_NOT_IN_AREA}
	var pmap: Dictionary = opts.get("pokedex_map", {}) if opts.get("pokedex_map") is Dictionary else {}
	if not bool(opts.get("allow_unchecked_dex", false)):
		var found: Dictionary = {}
		for e in build_area_species_list(area_ctx, db, pmap):
			if int(e.get("dex", 0)) == target_dex: found = e; break
		if found.is_empty():
			_last_message = MSG_NOT_IN_AREA
			return {"ok": false, "reason": "species_not_in_area", "message": MSG_NOT_IN_AREA}
		# A "???" is there, but the search is only for Pokémon you've met (Decision 159).
		if bool(found.get("is_silhouette", false)):
			_last_message = MSG_NOT_MET
			return {"ok": false, "reason": "not_met", "message": MSG_NOT_MET}
	var pick := pick_target_tile(grid_or_compiled, area_id, player_global_tile, rng, opts)
	if not bool(pick.get("ok", false)):
		_active = false; _target_tile = Vector2i(-1, -1)
		_last_message = str(pick.get("message", MSG_NO_TALL_GRASS))
		return {"ok": false, "reason": str(pick.get("reason", "no_tall_grass")), "message": _last_message}
	if area_id != _chain_area_id:
		_chain = 0; _chain_area_id = area_id
	var sl := 0
	if db != null and db.has_method("is_open") and bool(db.call("is_open")) and db.has_method("get_pokedex_search_level"):
		sl = clampi(int(db.call("get_pokedex_search_level", target_dex)), 0, MAX_SEARCH_LEVEL)
	elif pmap.has(target_dex) and pmap[target_dex] is Dictionary:
		sl = clampi(int((pmap[target_dex] as Dictionary).get("search_level", 0)), 0, MAX_SEARCH_LEVEL)
	var bfs_d := int(pick.get("bfs_dist", 0))
	_active = true; _target_dex = target_dex; _target_tile = pick["tile"] as Vector2i
	_area_id = area_id; _search_level = sl; _steps_taken = 0; _target_bfs_dist = bfs_d
	_step_budget = maxi(maxi(1, int(opts.get("timeout_steps", DEFAULT_TIMEOUT_STEPS))), bfs_d + TIMEOUT_BFS_MARGIN)
	_pending_encounter_from_dexnav = false; _pending_encounter_dex = 0
	_last_cancel_reason = ""; _last_message = ""
	return {
		"ok": true, "reason": "", "message": "", "target_dex": _target_dex, "target_tile": _target_tile,
		"local_tile": pick.get("local_tile", Vector2i(-1, -1)), "area_id": _area_id,
		"search_level": _search_level, "chain": _chain, "bfs_dist": bfs_d,
		"manhattan_dist": int(pick.get("manhattan_dist", 0)), "tier": int(pick.get("tier", 1)),
		"step_budget": _step_budget, "potential_stars": compute_potential_stars(_search_level, _chain),
		"ha_chance": compute_ha_chance(_search_level), "level_boost": compute_level_boost(_chain),
		"shiny_rerolls": compute_shiny_rerolls(_chain), "hint": format_direction_hint(player_global_tile, _target_tile),
	}

## Exact Plan §4.4 step_ctx["dexnav"] contract consumed by EncounterRoller.
func build_step_ctx_payload(current_area_id: String = "") -> Dictionary:
	if not _active or (not current_area_id.is_empty() and current_area_id != _area_id):
		return {"active": false}
	return {"active": true, "target_dex": _target_dex, "target_tile": _target_tile, "search_level": _search_level, "chain": _chain}

func cancel_search(reason: String = "cancelled", reset_chain: bool = false, message: String = "") -> Dictionary:
	var was_active := _active; var prev_chain := _chain
	_active = false; _target_tile = Vector2i(-1, -1); _steps_taken = 0
	if reset_chain:
		_chain = 0; _pending_encounter_from_dexnav = false; _pending_encounter_dex = 0
	if was_active or (reset_chain and prev_chain > 0):
		_last_cancel_reason = reason
		_last_message = message if not message.is_empty() else MSG_CANCELLED
	return {"was_active": was_active, "reason": reason, "chain": _chain, "message": _last_message}

func on_area_changed(new_area_id: String) -> Dictionary:
	if (_active and new_area_id != _area_id) or (_chain > 0 and new_area_id != _chain_area_id):
		var res := cancel_search("left_area", true, MSG_LEFT_AREA)
		_chain_area_id = new_area_id; _area_id = new_area_id
		return res
	_chain_area_id = new_area_id
	return {"was_active": false, "reason": "", "chain": _chain, "message": ""}

func on_enter_interior() -> Dictionary:
	var res := cancel_search("entered_interior", true, MSG_ENTERED_INTERIOR)
	_chain_area_id = ""
	return res

func on_step_resolved(player_tile: Vector2i, current_area_id: String, encounter_result: Dictionary = {}, db: Object = null) -> Dictionary:
	if not current_area_id.is_empty() and ((_active and current_area_id != _area_id) or (_chain > 0 and current_area_id != _chain_area_id)):
		var left := on_area_changed(current_area_id); left["event"] = "cancelled"; return left
	if bool(encounter_result.get("triggered", false)):
		if bool(encounter_result.get("from_dexnav", false)):
			var enc_dex := clampi(int(encounter_result.get("dex", _target_dex)), 1, 905)
			var next_sl := mini(MAX_SEARCH_LEVEL, _search_level + 1)
			if db != null and db.has_method("is_open") and bool(db.call("is_open")) and db.has_method("increment_pokedex_search_level"):
				next_sl = clampi(int(db.call("increment_pokedex_search_level", enc_dex, 1)), 0, MAX_SEARCH_LEVEL)
			_search_level = next_sl; _active = false; _target_tile = Vector2i(-1, -1); _steps_taken = 0
			_pending_encounter_from_dexnav = true; _pending_encounter_dex = enc_dex
			_last_cancel_reason = ""; _last_message = ""
			return {"event": "dexnav_encounter", "dex": enc_dex, "search_level": _search_level, "chain": _chain}
		if _active or _chain > 0:
			var inter := cancel_search("non_target_encounter", true, MSG_INTERRUPTED); inter["event"] = "interrupted"; return inter
		return {"event": "idle", "chain": _chain}
	if not _active: return {"event": "idle", "chain": _chain}
	_steps_taken += 1
	if _steps_taken >= _step_budget:
		var tout := cancel_search("timeout", true, MSG_TIMEOUT); tout["event"] = "timeout"; return tout
	return {"event": "tracking", "steps_taken": _steps_taken, "steps_left": _step_budget - _steps_taken, "hint": format_direction_hint(player_tile, _target_tile), "chain": _chain}

func on_battle_finished(outcome: Variant) -> Dictionary:
	var reason := ""; var winner := -1; var explicit_dn := false; var blacked_out := false
	if outcome is String:
		reason = (outcome as String).strip_edges().to_lower()
	elif outcome is Dictionary:
		var od: Dictionary = outcome as Dictionary
		reason = "caught" if bool(od.get("caught", false)) else str(od.get("end_reason", od.get("outcome", ""))).strip_edges().to_lower()
		winner = int(od.get("winner", -1)); explicit_dn = bool(od.get("from_dexnav", false)); blacked_out = bool(od.get("blacked_out", false))
	if not _pending_encounter_from_dexnav and not explicit_dn:
		return {"event": "ignored", "chain": _chain, "search_level": _search_level}
	var enc_dex := _pending_encounter_dex; _pending_encounter_from_dexnav = false; _pending_encounter_dex = 0
	if reason == "caught" or ((reason == "ko" or reason == "win") and winner != 1 and not blacked_out):
		_chain += 1
		if not _area_id.is_empty(): _chain_area_id = _area_id
		return {"event": "chain_incremented", "dex": enc_dex, "chain": _chain, "search_level": _search_level, "outcome": "caught" if reason == "caught" else "ko"}
	_chain = 0
	return {"event": "chain_reset", "dex": enc_dex, "chain": 0, "search_level": _search_level, "outcome": reason if not reason.is_empty() else "fled"}
