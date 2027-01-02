class_name InteriorCheck
extends RefCounted

## game/world/interior/interior_check.gd — Interior Measurement & Playable Rules I1..I13 (Items 57, 80, 81, 86, 164, 242, 295)
## Contract: docs/implementation_plan_dc_trial.md §11.3 C & docs/agent_execution_guide.md §3.5, §5

const InteriorTiles := preload("res://world/interior/interior_tiles.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const SpawnDirectorRef := preload("res://encounters/spawn_director.gd")
const AlphaDensRef := preload("res://world/alpha_dens.gd")
const ToolServiceRef := preload("res://explore/tool_service.gd")
const BATTLE_BACKGROUNDS_PATH := "res://config/battle_backgrounds.json"

const RULE_IDS: Array[String] = ["I1", "I2", "I3", "I4", "I5", "I6", "I7", "I8", "I9", "I10", "I11", "I12", "I13"]
const ART_ROOT := "res://assets/original/"
const PICTURE_PX: int = 16

const DIRS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(0, 1),
	Vector2i(1, 0),
	Vector2i(-1, 0),
]

static func with_tools(fd: Dictionary, tools: Array) -> Dictionary:
	var tool_tiles: Array = fd.get("tool_tiles", []) as Array
	var switches: Array = fd.get("switches", []) as Array
	var npcs: Array = fd.get("npcs", []) as Array
	var change_tiles := false
	for tt_v in tool_tiles:
		if tt_v is Dictionary:
			var tname := str((tt_v as Dictionary).get("tool", "")).strip_edges()
			if not tname.is_empty() and tools.has(tname):
				change_tiles = true
				break
	var drop_switches := false
	for sw_v in switches:
		if sw_v is Dictionary:
			var st := str((sw_v as Dictionary).get("tool", "")).strip_edges()
			if not st.is_empty() and not tools.has(st):
				drop_switches = true
				break
	var drop_npcs := false
	for npc_v in npcs:
		if npc_v is Dictionary:
			var nt := str((npc_v as Dictionary).get("tool", "")).strip_edges()
			if not nt.is_empty() and not tools.has(nt):
				drop_npcs = true
				break
	if not change_tiles and not drop_switches and not drop_npcs:
		return fd
	var out: Dictionary = fd.duplicate(false)
	if change_tiles:
		var w := int(fd["w"])
		var h := int(fd["h"])
		var tiles_copy: PackedByteArray = (fd["tiles"] as PackedByteArray).duplicate()
		for tt_v in tool_tiles:
			if not (tt_v is Dictionary):
				continue
			var tt: Dictionary = tt_v
			var tname := str(tt.get("tool", "")).strip_edges()
			if tname.is_empty() or not tools.has(tname):
				continue
			var r_v: Variant = tt.get("rect", null)
			if not (r_v is Rect2i):
				continue
			var r: Rect2i = r_v
			for ty in range(r.position.y, r.position.y + r.size.y):
				for tx in range(r.position.x, r.position.x + r.size.x):
					if _in_bounds(tx, ty, w, h):
						tiles_copy[ty * w + tx] = InteriorTiles.TILE_INT_FLOOR_STONE
		out["tiles"] = tiles_copy
	if drop_switches:
		var kept_sw: Array[Dictionary] = []
		for sw_v in switches:
			if sw_v is Dictionary:
				var st := str((sw_v as Dictionary).get("tool", "")).strip_edges()
				if st.is_empty() or tools.has(st):
					kept_sw.append(sw_v as Dictionary)
		out["switches"] = kept_sw
	if drop_npcs:
		var kept_npcs: Array[Dictionary] = []
		for npc_v in npcs:
			if npc_v is Dictionary:
				var nt := str((npc_v as Dictionary).get("tool", "")).strip_edges()
				if nt.is_empty() or tools.has(nt):
					kept_npcs.append(npc_v as Dictionary)
		out["npcs"] = kept_npcs
	return out

static func _floors_with_tools(floors: Array, tools: Array) -> Array:
	var out: Array = []
	for fd_v in floors:
		out.append(with_tools(fd_v as Dictionary, tools))
	return out

static func _walk_opening_gates(floors: Array, floor_by_id: Dictionary, allow_clearable: bool = true) -> Dictionary:
	var open_gates: Dictionary = {}
	var changed := true
	var bfs_state: Dictionary = {}
	while changed:
		changed = false
		bfs_state = _run_multifloor_bfs(floors, floor_by_id, open_gates, allow_clearable)
		var rset: Dictionary = bfs_state["reached"]
		for f_idx in range(floors.size()):
			var fd: Dictionary = floors[f_idx]
			for sw_v in (fd["switches"] as Array):
				var sw: Dictionary = sw_v
				var sw_at_v: Variant = InteriorMap._parse_vec2i(sw.get("at", null))
				if sw_at_v is Vector2i and _needs_met(sw, open_gates) and _can_interact_point(rset, f_idx, sw_at_v as Vector2i):
					for gid_v in (sw.get("opens", []) as Array):
						var gid := str(gid_v)
						if not gid.is_empty() and not open_gates.has(gid):
							open_gates[gid] = true
							changed = true
	bfs_state["open_gates"] = open_gates
	return bfs_state

static func compile_and_check(doc: Dictionary) -> Dictionary:
	var compiled := InteriorMap.compile(doc)
	return check(compiled)

static func tool_at(fd: Dictionary, x: int, y: int) -> String:
	for tt_v in (fd.get("tool_tiles", []) as Array):
		if not (tt_v is Dictionary):
			continue
		var tt: Dictionary = tt_v
		var r_v: Variant = tt.get("rect", null)
		if r_v is Rect2i and (r_v as Rect2i).has_point(Vector2i(x, y)):
			return str(tt.get("tool", "")).strip_edges()
	return ""

static func _in_bounds(x: int, y: int, w: int, h: int) -> bool:
	return x >= 0 and x < w and y >= 0 and y < h

static func _mark_solid_footprint(mask: PackedByteArray, w: int, h: int, at: Vector2i, sw: int, sh: int, base_rows: int) -> void:
	for ty in range(sh - base_rows, sh):
		for tx in range(sw):
			var gx := at.x + tx
			var gy := at.y + ty
			if _in_bounds(gx, gy, w, h):
				mask[gy * w + gx] = 1

static func _build_block_mask(floor_dict: Dictionary, open_gates: Dictionary, allow_clearable: bool, include_non_gating: bool) -> PackedByteArray:
	var w: int = int(floor_dict["w"])
	var h: int = int(floor_dict["h"])
	var mask := PackedByteArray()
	mask.resize(w * h)
	mask.fill(0)
	for st_v in (floor_dict["stamps"] as Array):
		var st: Dictionary = st_v
		var base_rows := int(st.get("base_rows", 0))
		if base_rows <= 0:
			continue
		var gate_id := str(st.get("gate_id", ""))
		var clearable := bool(st.get("clearable", false))
		var is_gating := (not gate_id.is_empty()) or clearable
		if is_gating:
			if not gate_id.is_empty() and open_gates.has(gate_id):
				continue
			if clearable and allow_clearable:
				continue
		else:
			if not include_non_gating:
				continue
		_mark_solid_footprint(mask, w, h, st["at"] as Vector2i, int(st["w"]), int(st["h"]), base_rows)
	if include_non_gating:
		for fx_v in (floor_dict.get("fixtures", []) as Array):
			var fx: Dictionary = fx_v
			var fbase := int(fx.get("base_rows", 0))
			if fbase <= 0:
				continue
			_mark_solid_footprint(mask, w, h, fx["at"] as Vector2i, int(fx["w"]), int(fx["h"]), fbase)
		for uw_v in (floor_dict.get("unseen_walls", []) as Array):
			if uw_v is Rect2i:
				var uw: Rect2i = uw_v
				_mark_solid_footprint(mask, w, h, uw.position, uw.size.x, uw.size.y, uw.size.y)
	return mask

static func _is_tile_passable(floor_dict: Dictionary, block_mask: PackedByteArray, x: int, y: int) -> bool:
	var w: int = int(floor_dict["w"])
	var h: int = int(floor_dict["h"])
	if not _in_bounds(x, y, w, h):
		return false
	var idx := y * w + x
	if block_mask[idx] != 0:
		return false
	var tiles: PackedByteArray = floor_dict["tiles"]
	return InteriorTiles.is_walkable(int(tiles[idx]))

static func _slide_destination(floor_dict: Dictionary, block_mask: PackedByteArray, start: Vector2i) -> Vector2i:
	var w: int = int(floor_dict["w"])
	var tiles: PackedByteArray = floor_dict["tiles"]
	var cur := start
	var visited_arrows: Dictionary = {}
	while true:
		var cls := int(tiles[cur.y * w + cur.x])
		if not InteriorTiles.is_gust_arrow(cls):
			return cur
		if visited_arrows.has(cur):
			return cur
		visited_arrows[cur] = true
		var delta := InteriorTiles.gust_delta(cls)
		var nxt := cur + delta
		if not _is_tile_passable(floor_dict, block_mask, nxt.x, nxt.y):
			return cur
		cur = nxt
	return cur

static func _count_walkable_components(floor_dict: Dictionary, block_mask: PackedByteArray) -> int:
	var w: int = int(floor_dict["w"])
	var h: int = int(floor_dict["h"])
	var seen := PackedByteArray()
	seen.resize(w * h)
	seen.fill(0)
	var comps := 0
	for y in range(h):
		for x in range(w):
			var idx := y * w + x
			if seen[idx] != 0 or not _is_tile_passable(floor_dict, block_mask, x, y):
				continue
			comps += 1
			var q: Array[Vector2i] = [Vector2i(x, y)]
			seen[idx] = 1
			var head := 0
			while head < q.size():
				var p := q[head]
				head += 1
				for d in DIRS:
					var np := p + d
					if _is_tile_passable(floor_dict, block_mask, np.x, np.y):
						var nidx := np.y * w + np.x
						if seen[nidx] == 0:
							seen[nidx] = 1
							q.append(np)
	return comps

static func _build_live_block_mask(floor_dict: Dictionary, open_gates: Dictionary) -> PackedByteArray:
	# Game's live walkability rules (Item 80 / F99):
	# rubble and boulders stay solid (allow_clearable = false), people and uncollected item balls
	# are solid, and gates open only if present in open_gates.
	var w: int = int(floor_dict["w"])
	var h: int = int(floor_dict["h"])
	var mask := _build_block_mask(floor_dict, open_gates, false, true)
	for npc_v in (floor_dict.get("npcs", []) as Array):
		if npc_v is Dictionary:
			var np_at: Variant = InteriorMap._parse_vec2i((npc_v as Dictionary).get("at", null))
			if np_at is Vector2i and _in_bounds((np_at as Vector2i).x, (np_at as Vector2i).y, w, h):
				mask[(np_at as Vector2i).y * w + (np_at as Vector2i).x] = 1
	for it_v in (floor_dict.get("items", []) as Array):
		if it_v is Dictionary:
			var it_at: Variant = InteriorMap._parse_vec2i((it_v as Dictionary).get("at", null))
			if it_at is Vector2i and _in_bounds((it_at as Vector2i).x, (it_at as Vector2i).y, w, h):
				mask[(it_at as Vector2i).y * w + (it_at as Vector2i).x] = 1
	return mask

static func _run_multifloor_bfs_with_masks(floors: Array, floor_by_id: Dictionary, block_masks: Array) -> Dictionary:
	var link_map: Array[Dictionary] = []
	for f_idx in range(floors.size()):
		var fd: Dictionary = floors[f_idx]
		var ldict: Dictionary = {}
		for tr_list_key in ["stairs", "warps"]:
			for tr_v in (fd[tr_list_key] as Array):
				var tr: Dictionary = tr_v
				var at_v: Variant = InteriorMap._parse_vec2i(tr.get("at", null))
				var to_v: Variant = InteriorMap._parse_vec2i(tr.get("to", null))
				var to_fid := str(tr.get("to_floor", ""))
				if at_v is Vector2i and to_v is Vector2i and floor_by_id.has(to_fid):
					var tf_idx := int(floor_by_id[to_fid])
					if not ldict.has(at_v):
						ldict[at_v] = []
					(ldict[at_v] as Array).append({"floor": tf_idx, "pos": to_v as Vector2i})
		link_map.append(ldict)

	var reached: Dictionary = {}
	var queue: Array[Dictionary] = []
	if not floors.is_empty():
		var f0: Dictionary = floors[0]
		for dm in (f0["door_mats"] as Array):
			var dmp: Vector2i = dm
			if _is_tile_passable(f0, block_masks[0], dmp.x, dmp.y):
				var k0 := "0:%d:%d" % [dmp.x, dmp.y]
				if not reached.has(k0):
					reached[k0] = true
					queue.append({"f": 0, "p": dmp})

	var head := 0
	while head < queue.size():
		var cur: Dictionary = queue[head]
		head += 1
		var fi: int = int(cur["f"])
		var p: Vector2i = cur["p"]
		var fd: Dictionary = floors[fi]
		var bm: PackedByteArray = block_masks[fi]

		for d in DIRS:
			var np := p + d
			if _is_tile_passable(fd, bm, np.x, np.y):
				var landed := _slide_destination(fd, bm, np)
				var kl := "%d:%d:%d" % [fi, landed.x, landed.y]
				if not reached.has(kl):
					reached[kl] = true
					queue.append({"f": fi, "p": landed})

		var ldict_f: Dictionary = link_map[fi]
		if ldict_f.has(p):
			for dest_v in (ldict_f[p] as Array):
				var dest: Dictionary = dest_v
				var tfi := int(dest["floor"])
				var tp: Vector2i = dest["pos"]
				if _is_tile_passable(floors[tfi], block_masks[tfi], tp.x, tp.y):
					var tland := _slide_destination(floors[tfi], block_masks[tfi], tp)
					var kt := "%d:%d:%d" % [tfi, tland.x, tland.y]
					if not reached.has(kt):
						reached[kt] = true
						queue.append({"f": tfi, "p": tland})

	return {"reached": reached, "block_masks": block_masks, "link_map": link_map}

static func _runtime_gates_persist() -> bool:
	var db_scr: Script = load("res://autoloads/db.gd") as Script
	var iv_scr: Script = load("res://world/interior/interior_view.gd") as Script
	if db_scr == null or iv_scr == null:
		return false
	var has_db_mark := false
	var has_db_get := false
	for m in db_scr.get_script_method_list():
		var nm := str((m as Dictionary).get("name", ""))
		if nm == "mark_gate_opened":
			has_db_mark = true
		elif nm == "get_opened_gates_in_interior":
			has_db_get = true
	var has_iv_load := false
	for m in iv_scr.get_script_method_list():
		if str((m as Dictionary).get("name", "")) == "_load_opened_gates":
			has_iv_load = true
	return has_db_mark and has_db_get and has_iv_load

static func check_live_return(compiled: Dictionary, gates_persist: bool = true) -> Dictionary:
	var floors: Array = compiled.get("floors", [])
	var floor_by_id: Dictionary = compiled.get("floor_by_id", {})
	var open_gates: Dictionary = {}
	var changed := true
	var bfs_state: Dictionary = {}
	while changed:
		changed = false
		var masks: Array = []
		for f_idx in range(floors.size()):
			masks.append(_build_live_block_mask(floors[f_idx] as Dictionary, open_gates))
		bfs_state = _run_multifloor_bfs_with_masks(floors, floor_by_id, masks)
		var rset: Dictionary = bfs_state["reached"]
		for f_idx in range(floors.size()):
			var fd: Dictionary = floors[f_idx]
			for sw_v in (fd.get("switches", []) as Array):
				var sw: Dictionary = sw_v
				var sw_at_v: Variant = InteriorMap._parse_vec2i(sw.get("at", null))
				if sw_at_v is Vector2i and _needs_met(sw, open_gates) and _can_interact_point(rset, f_idx, sw_at_v as Vector2i):
					for gid_v in (sw.get("opens", []) as Array):
						var gid := str(gid_v)
						if not gid.is_empty() and not open_gates.has(gid):
							open_gates[gid] = true
							changed = true

	var reached: Dictionary = bfs_state.get("reached", {})
	var before_masks: Array = bfs_state.get("block_masks", [])
	var link_map: Array = bfs_state.get("link_map", [])
	var relaunch_gates: Dictionary = open_gates if gates_persist else {}
	var after_masks: Array = []
	for f_idx in range(floors.size()):
		after_masks.append(_build_live_block_mask(floors[f_idx] as Dictionary, relaunch_gates))

	var trapped_before := _count_trapped(floors, before_masks, link_map, reached)
	var trapped_after := _count_trapped(floors, after_masks, link_map, reached)
	return {
		"ok": (trapped_before == 0 and trapped_after == 0),
		"reached_count": reached.size(),
		"opened_gates": open_gates.keys(),
		"trapped_before": trapped_before,
		"trapped_after": trapped_after,
	}

static func _run_multifloor_bfs(floors: Array, floor_by_id: Dictionary, open_gates: Dictionary, allow_clearable: bool) -> Dictionary:
	var block_masks: Array[PackedByteArray] = []
	var link_map: Array[Dictionary] = []
	for f_idx in range(floors.size()):
		var fd: Dictionary = floors[f_idx]
		block_masks.append(_build_block_mask(fd, open_gates, allow_clearable, true))
		var ldict: Dictionary = {}
		for tr_list_key in ["stairs", "warps"]:
			for tr_v in (fd[tr_list_key] as Array):
				var tr: Dictionary = tr_v
				var at_v: Variant = InteriorMap._parse_vec2i(tr.get("at", null))
				var to_v: Variant = InteriorMap._parse_vec2i(tr.get("to", null))
				var to_fid := str(tr.get("to_floor", ""))
				if at_v is Vector2i and to_v is Vector2i and floor_by_id.has(to_fid):
					var tf_idx := int(floor_by_id[to_fid])
					if not ldict.has(at_v):
						ldict[at_v] = []
					(ldict[at_v] as Array).append({"floor": tf_idx, "pos": to_v as Vector2i})
		link_map.append(ldict)

	var reached: Dictionary = {}
	var queue: Array[Dictionary] = []
	if not floors.is_empty():
		var f0: Dictionary = floors[0]
		for dm in (f0["door_mats"] as Array):
			var dmp: Vector2i = dm
			if _is_tile_passable(f0, block_masks[0], dmp.x, dmp.y):
				var k0 := "0:%d:%d" % [dmp.x, dmp.y]
				if not reached.has(k0):
					reached[k0] = true
					queue.append({"f": 0, "p": dmp})

	var head := 0
	while head < queue.size():
		var cur: Dictionary = queue[head]
		head += 1
		var fi: int = int(cur["f"])
		var p: Vector2i = cur["p"]
		var fd: Dictionary = floors[fi]
		var bm: PackedByteArray = block_masks[fi]

		# Orthogonal steps (with gust arrow slide)
		for d in DIRS:
			var np := p + d
			if _is_tile_passable(fd, bm, np.x, np.y):
				var landed := _slide_destination(fd, bm, np)
				var kl := "%d:%d:%d" % [fi, landed.x, landed.y]
				if not reached.has(kl):
					reached[kl] = true
					queue.append({"f": fi, "p": landed})

		# Cross-floor transitions (stairs & warps)
		var ldict_f: Dictionary = link_map[fi]
		if ldict_f.has(p):
			for dest_v in (ldict_f[p] as Array):
				var dest: Dictionary = dest_v
				var tfi := int(dest["floor"])
				var tp: Vector2i = dest["pos"]
				if _is_tile_passable(floors[tfi], block_masks[tfi], tp.x, tp.y):
					var tland := _slide_destination(floors[tfi], block_masks[tfi], tp)
					var kt := "%d:%d:%d" % [tfi, tland.x, tland.y]
					if not reached.has(kt):
						reached[kt] = true
						queue.append({"f": tfi, "p": tland})

	return {"reached": reached, "block_masks": block_masks, "link_map": link_map}

static func _needs_met(sw: Dictionary, open_gates: Dictionary) -> bool:
	var needs := str(sw.get("needs", ""))
	return needs.is_empty() or open_gates.has(needs)

static func _can_interact_point(reached: Dictionary, fi: int, pt: Vector2i) -> bool:
	if reached.has("%d:%d:%d" % [fi, pt.x, pt.y]):
		return true
	for d in DIRS:
		var np := pt + d
		if reached.has("%d:%d:%d" % [fi, np.x, np.y]):
			return true
	return false

static func _can_interact_rect(reached: Dictionary, fi: int, at: Vector2i, w: int, h: int) -> bool:
	for ty in range(h):
		for tx in range(w):
			if _can_interact_point(reached, fi, Vector2i(at.x + tx, at.y + ty)):
				return true
	return false

static func _is_exit_point(fd: Dictionary, fi: int, p: Vector2i) -> bool:
	if fi == 0:
		var tiles0: PackedByteArray = fd["tiles"]
		var w0 := int(fd["w"])
		if int(tiles0[p.y * w0 + p.x]) == InteriorTiles.TILE_INT_DOOR_MAT:
			return true
	for wv in (fd.get("warps", []) as Array):
		if wv is Dictionary and bool((wv as Dictionary).get("exit_interior", false)):
			var wat: Variant = InteriorMap._parse_vec2i((wv as Dictionary).get("at", null))
			if wat is Vector2i and (wat as Vector2i) == p:
				return true
	return false

static func _can_return_to_exit(floors: Array, block_masks: Array, link_map: Array, start_fi: int, start_p: Vector2i) -> bool:
	var seen: Dictionary = {}
	var q: Array[Dictionary] = [{"f": start_fi, "p": start_p}]
	seen["%d:%d:%d" % [start_fi, start_p.x, start_p.y]] = true
	var head := 0
	while head < q.size():
		var cur: Dictionary = q[head]
		head += 1
		var fi := int(cur["f"])
		var p: Vector2i = cur["p"]
		var fd: Dictionary = floors[fi]
		if _is_exit_point(fd, fi, p):
			return true
		var bm: PackedByteArray = block_masks[fi]
		for d in DIRS:
			var np := p + d
			if _is_tile_passable(fd, bm, np.x, np.y):
				var landed := _slide_destination(fd, bm, np)
				var kl := "%d:%d:%d" % [fi, landed.x, landed.y]
				if not seen.has(kl):
					seen[kl] = true
					q.append({"f": fi, "p": landed})
		var ldict_f: Dictionary = link_map[fi]
		if ldict_f.has(p):
			for dest_v in (ldict_f[p] as Array):
				var dest: Dictionary = dest_v
				var tfi := int(dest["floor"])
				var tp: Vector2i = dest["pos"]
				if _is_tile_passable(floors[tfi], block_masks[tfi], tp.x, tp.y):
					var tland := _slide_destination(floors[tfi], block_masks[tfi], tp)
					var kt := "%d:%d:%d" % [tfi, tland.x, tland.y]
					if not seen.has(kt):
						seen[kt] = true
						q.append({"f": tfi, "p": tland})
	return false

## How many of the tiles in `reached` have no way back to an exit, in two searches however many tiles there are:
## out from all of them at once, then back from the exits that search met. The same answer as asking
## _can_return_to_exit() of each tile in turn, which took a subway line 3 to 5 seconds.
static func _count_trapped(floors: Array, block_masks: Array, link_map: Array, reached: Dictionary) -> int:
	var starts: Array[Vector3i] = []
	for rk in reached.keys():
		var parts := str(rk).split(":")
		starts.append(Vector3i(parts[0].to_int(), parts[1].to_int(), parts[2].to_int()))

	var came_from: Dictionary = {}
	var seen: Dictionary = {}
	var exits: Array[Vector3i] = []
	var queue: Array[Vector3i] = []
	for s in starts:
		seen[s] = true
		queue.append(s)
	var head := 0
	while head < queue.size():
		var cur: Vector3i = queue[head]
		head += 1
		var p := Vector2i(cur.y, cur.z)
		if _is_exit_point(floors[cur.x] as Dictionary, cur.x, p):
			exits.append(cur)
			continue
		var next: Array[Vector3i] = []
		for d in DIRS:
			var np: Vector2i = p + d
			if _is_tile_passable(floors[cur.x], block_masks[cur.x], np.x, np.y):
				var landed := _slide_destination(floors[cur.x], block_masks[cur.x], np)
				next.append(Vector3i(cur.x, landed.x, landed.y))
		for dest_v in ((link_map[cur.x] as Dictionary).get(p, []) as Array):
			var tfi := int((dest_v as Dictionary)["floor"])
			var tp: Vector2i = (dest_v as Dictionary)["pos"]
			if _is_tile_passable(floors[tfi], block_masks[tfi], tp.x, tp.y):
				var tland := _slide_destination(floors[tfi], block_masks[tfi], tp)
				next.append(Vector3i(tfi, tland.x, tland.y))
		for n in next:
			if not came_from.has(n):
				came_from[n] = []
			(came_from[n] as Array).append(cur)
			if not seen.has(n):
				seen[n] = true
				queue.append(n)

	var free: Dictionary = {}
	for e in exits:
		free[e] = true
	head = 0
	while head < exits.size():
		for prev_v in (came_from.get(exits[head], []) as Array):
			var prev: Vector3i = prev_v
			if not free.has(prev):
				free[prev] = true
				exits.append(prev)
		head += 1

	var trapped := 0
	for s in starts:
		if not free.has(s):
			trapped += 1
	return trapped

static func check(compiled: Dictionary) -> Dictionary:
	var rule_errors: Dictionary = (compiled.get("rule_errors", {}) as Dictionary).duplicate(true)
	for r_id in RULE_IDS:
		if not rule_errors.has(r_id):
			rule_errors[r_id] = []

	var floors: Array = compiled.get("floors", [])
	var floor_by_id: Dictionary = compiled.get("floor_by_id", {})
	var has_i1_i2 := not (rule_errors["I1"] as Array).is_empty() or not (rule_errors["I2"] as Array).is_empty()

	# -------------------------------------------------------------
	# I5: Stamp bounds, illegal overlap, & hallway pass lane
	# -------------------------------------------------------------
	if (rule_errors["I1"] as Array).is_empty():
		for f_idx in range(floors.size()):
			var fd: Dictionary = floors[f_idx]
			var fid := str(fd["floor_id"])
			var w := int(fd["w"])
			var h := int(fd["h"])
			var tiles: PackedByteArray = fd["tiles"]
			var solid_occupied := PackedByteArray()
			solid_occupied.resize(w * h)
			solid_occupied.fill(0)

			_validate_placement_list(fd["stamps"] as Array, "stamp", "id", fid, w, h, tiles, solid_occupied, rule_errors)
			_validate_placement_list(fd.get("fixtures", []) as Array, "fixture", "fixture", fid, w, h, tiles, solid_occupied, rule_errors)

			# Hallway pass-lane check: non-gating solid props & fixtures must not increase walkable components
			var empty_gates: Dictionary = {}
			var bm_bare := _build_block_mask(fd, empty_gates, true, false)
			var bm_with_props := _build_block_mask(fd, empty_gates, true, true)
			var comps_bare := _count_walkable_components(fd, bm_bare)
			var comps_props := _count_walkable_components(fd, bm_with_props)
			if comps_props > comps_bare:
				(rule_errors["I5"] as Array).append("floor %s non-gating stamp blocks hallway pass lane (components %d -> %d)" % [fid, comps_bare, comps_props])

			# Also check each non-gating solid prop & fixture has >= 1 walkable pass tile adjacent to its base
			_check_pass_adjacency(fd, fd["stamps"] as Array, "stamp", "id", fid, w, h, bm_with_props, rule_errors)
			_check_pass_adjacency(fd, fd.get("fixtures", []) as Array, "fixture", "fixture", fid, w, h, bm_with_props, rule_errors)

			var ez := str(fd.get("encounter_zone", "")).strip_edges().to_lower()
			if not ez.is_empty():
				var zones_map: Dictionary = SpawnDirectorRef.get_spawn_tables().get("zones", {}) as Dictionary
				if not zones_map.has(ez):
					(rule_errors["I5"] as Array).append("floor %s unknown encounter_zone '%s'" % [fid, ez])

			for p_v in (fd.get("patrol_at", []) as Array):
				if p_v is Vector2i:
					var pt: Vector2i = p_v
					if not _is_tile_passable(fd, bm_with_props, pt.x, pt.y):
						(rule_errors["I5"] as Array).append("floor %s patrol_at %s is blocked or out of bounds" % [fid, str(pt)])

	# -------------------------------------------------------------
	# I3: Valid walkable stair/warp endpoints
	# -------------------------------------------------------------
	if (rule_errors["I1"] as Array).is_empty():
		var open_all_gates: Dictionary = {}
		for fd_g in floors:
			for st_g in ((fd_g as Dictionary)["stamps"] as Array):
				var gid := str((st_g as Dictionary).get("gate_id", ""))
				if not gid.is_empty():
					open_all_gates[gid] = true

		for f_idx in range(floors.size()):
			var fd: Dictionary = floors[f_idx]
			var fid := str(fd["floor_id"])
			var w := int(fd["w"])
			var h := int(fd["h"])
			var tiles: PackedByteArray = fd["tiles"]
			for kind_key in ["stairs", "warps"]:
				for tr_v in (fd[kind_key] as Array):
					var tr: Dictionary = tr_v
					var at_v: Variant = InteriorMap._parse_vec2i(tr.get("at", null))
					var to_v: Variant = InteriorMap._parse_vec2i(tr.get("to", null))
					var to_fid := str(tr.get("to_floor", ""))
					if not (at_v is Vector2i) or not _in_bounds((at_v as Vector2i).x, (at_v as Vector2i).y, w, h):
						(rule_errors["I3"] as Array).append("floor %s %s invalid origin 'at'" % [fid, kind_key])
						continue
					var at_p: Vector2i = at_v
					var src_cls := int(tiles[at_p.y * w + at_p.x])
					if not InteriorTiles.is_walkable(src_cls):
						(rule_errors["I3"] as Array).append("floor %s %s origin %s is non-walkable class %d" % [fid, kind_key, str(at_p), src_cls])
					if kind_key == "warps" and bool(tr.get("exit_interior", false)):
						if tr.has("exit_to"):
							var exit_to_v: Variant = tr.get("exit_to", null)
							if not (exit_to_v is Dictionary):
								(rule_errors["I3"] as Array).append("floor %s warp exit_to must be a dictionary" % fid)
							else:
								var et: Dictionary = exit_to_v
								if str(et.get("area_id", "")).strip_edges().is_empty():
									(rule_errors["I3"] as Array).append("floor %s warp exit_to missing non-empty area_id" % fid)
								if not (InteriorMap._parse_vec2i(et.get("at", null)) is Vector2i):
									(rule_errors["I3"] as Array).append("floor %s warp exit_to missing valid 'at' [x, y]" % fid)
								if et.has("route_id") and typeof(et["route_id"]) != TYPE_STRING:
									(rule_errors["I3"] as Array).append("floor %s warp exit_to 'route_id' must be a string" % fid)
						continue
					if not floor_by_id.has(to_fid):
						(rule_errors["I3"] as Array).append("floor %s %s references unknown target floor '%s'" % [fid, kind_key, to_fid])
						continue
					var t_idx := int(floor_by_id[to_fid])
					var t_fd: Dictionary = floors[t_idx]
					var tw := int(t_fd["w"])
					var th := int(t_fd["h"])
					if not (to_v is Vector2i) or not _in_bounds((to_v as Vector2i).x, (to_v as Vector2i).y, tw, th):
						(rule_errors["I3"] as Array).append("floor %s %s target 'to' out of bounds on %s" % [fid, kind_key, to_fid])
						continue
					var to_p: Vector2i = to_v
					var dst_cls := int((t_fd["tiles"] as PackedByteArray)[to_p.y * tw + to_p.x])
					var dst_bm := _build_block_mask(t_fd, open_all_gates, true, true)
					if not InteriorTiles.is_landing_safe(dst_cls) or dst_bm[to_p.y * tw + to_p.x] != 0:
						(rule_errors["I3"] as Array).append("floor %s %s landing %s on %s is blocked or unsafe (class %d)" % [fid, kind_key, str(to_p), to_fid, dst_cls])

	# -------------------------------------------------------------
	# I4: Multi-floor BFS reachability & zero-deadlock check
	# -------------------------------------------------------------
	var trapped_tiles := 0
	if not has_i1_i2 and (rule_errors["I3"] as Array).is_empty():
		var floors_none := _floors_with_tools(floors, [])
		var bfs_state := _walk_opening_gates(floors_none, floor_by_id, true)
		var reached: Dictionary = bfs_state.get("reached", {})
		var block_masks: Array = bfs_state.get("block_masks", [])
		var link_map: Array = bfs_state.get("link_map", [])

		for f_idx in range(floors.size()):
			var fd: Dictionary = floors[f_idx]
			var fid := str(fd["floor_id"])
			if not str(fd.get("behind", "")).strip_edges().is_empty():
				continue

			# Every floor must have at least 1 reached tile
			var floor_has_reached := false
			for rk in reached.keys():
				if str(rk).begins_with("%d:" % f_idx):
					floor_has_reached = true
					break
			if not floor_has_reached:
				(rule_errors["I4"] as Array).append("floor %s is unreachable from entrance" % fid)

			# Stairs & warps
			for kind_key in ["stairs", "warps"]:
				for tr_v in (fd[kind_key] as Array):
					var tr_d: Dictionary = tr_v
					if not str(tr_d.get("behind", "")).strip_edges().is_empty():
						continue
					var at_v: Variant = InteriorMap._parse_vec2i(tr_d.get("at", null))
					if at_v is Vector2i:
						var p_tr: Vector2i = at_v
						if not reached.has("%d:%d:%d" % [f_idx, p_tr.x, p_tr.y]):
							(rule_errors["I4"] as Array).append("floor %s %s at %s is unreachable" % [fid, kind_key, str(p_tr)])

			# Switches
			for sw_v in (fd["switches"] as Array):
				var sw_d: Dictionary = sw_v
				if not str(sw_d.get("behind", "")).strip_edges().is_empty():
					continue
				var sw_at_v: Variant = InteriorMap._parse_vec2i(sw_d.get("at", null))
				if sw_at_v is Vector2i and not _can_interact_point(reached, f_idx, sw_at_v as Vector2i):
					(rule_errors["I4"] as Array).append("floor %s switch '%s' at %s is unreachable" % [fid, str(sw_d.get("id", "")), str(sw_at_v)])

			# NPCs, items, signs
			var behind_item_pos: Dictionary = {}
			for list_key in ["npcs", "items", "signs"]:
				for obj_v in (fd[list_key] as Array):
					var obj_d: Dictionary = obj_v
					var obj_at_v: Variant = InteriorMap._parse_vec2i(obj_d.get("at", null))
					if not str(obj_d.get("behind", "")).strip_edges().is_empty():
						if list_key == "items" and obj_at_v is Vector2i:
							behind_item_pos[obj_at_v as Vector2i] = true
						continue
					if obj_at_v is Vector2i and not _can_interact_point(reached, f_idx, obj_at_v as Vector2i):
						(rule_errors["I4"] as Array).append("floor %s %s at %s is unreachable" % [fid, list_key, str(obj_at_v)])

			# Patrol tiles
			for p_v in (fd.get("patrol_at", []) as Array):
				if p_v is Vector2i:
					var p_pat: Vector2i = p_v
					if not reached.has("%d:%d:%d" % [f_idx, p_pat.x, p_pat.y]):
						(rule_errors["I4"] as Array).append("floor %s patrol_at %s is unreachable" % [fid, str(p_pat)])

			# Capstone & item-ball stamps
			for st_v in (fd["stamps"] as Array):
				var st: Dictionary = st_v
				var sid := int(st["stamp_id"])
				if sid == 110 and behind_item_pos.has(st["at"] as Vector2i):
					continue
				if bool(st.get("capstone", false)) or sid == 110:
					if not _can_interact_rect(reached, f_idx, st["at"] as Vector2i, int(st["w"]), int(st["h"])):
						(rule_errors["I4"] as Array).append("floor %s objective stamp %s at %s is unreachable" % [fid, str(st["id"]), str(st["at"])])

		# Deadlock check: every reached tile must be able to return to a ground-floor door_mat
		trapped_tiles = _count_trapped(floors_none, block_masks, link_map, reached)
		if trapped_tiles > 0:
			(rule_errors["I4"] as Array).append("%d reachable tile(s) cannot return to entrance door_mat (deadlock)" % trapped_tiles)

	# -------------------------------------------------------------
	# I7: Live-rules reachability & return-to-exit before & after relaunch (Item 80 / F99)
	# -------------------------------------------------------------
	var live_trapped_before := 0
	var live_trapped_after := 0
	if not has_i1_i2 and (rule_errors["I3"] as Array).is_empty():
		var gates_persist := _runtime_gates_persist()
		var floors_none_i7 := _floors_with_tools(floors, [])
		var compiled_none := compiled.duplicate(false)
		compiled_none["floors"] = floors_none_i7
		var live_res := check_live_return(compiled_none, gates_persist)
		live_trapped_before = int(live_res.get("trapped_before", 0))
		live_trapped_after = int(live_res.get("trapped_after", 0))
		if live_trapped_before > 0:
			(rule_errors["I7"] as Array).append("%d live-reachable tile(s) cannot return to door_mat before relaunch" % live_trapped_before)
		if live_trapped_after > 0:
			(rule_errors["I7"] as Array).append("%d live-reachable tile(s) cannot return to door_mat after relaunch" % live_trapped_after)
		var floors_all_i7 := _floors_with_tools(floors, ToolServiceRef.TOOL_ORDER)
		var tools_differ := false
		for f_idx in range(floors.size()):
			if not is_same(floors_none_i7[f_idx], floors_all_i7[f_idx]):
				tools_differ = true
				break
		if tools_differ:
			var compiled_all := compiled.duplicate(false)
			compiled_all["floors"] = floors_all_i7
			var live_res_all := check_live_return(compiled_all, gates_persist)
			var tb_all := int(live_res_all.get("trapped_before", 0))
			var ta_all := int(live_res_all.get("trapped_after", 0))
			live_trapped_before += tb_all
			live_trapped_after += ta_all
			if tb_all > 0:
				(rule_errors["I7"] as Array).append("%d live-reachable tile(s) cannot return to door_mat before relaunch (with tools)" % tb_all)
			if ta_all > 0:
				(rule_errors["I7"] as Array).append("%d live-reachable tile(s) cannot return to door_mat after relaunch (with tools)" % ta_all)

	# -------------------------------------------------------------
	# I8: Every indoor item must carry a non-empty string "name" (Item 81 / F100)
	# -------------------------------------------------------------
	for f_idx in range(floors.size()):
		var fd_i8: Dictionary = floors[f_idx]
		var fid_i8 := str(fd_i8.get("floor_id", str(f_idx)))
		var items_i8: Array = fd_i8.get("items", []) as Array
		for it_idx in range(items_i8.size()):
			var it_v: Variant = items_i8[it_idx]
			if not (it_v is Dictionary):
				(rule_errors["I8"] as Array).append("floor %s item[%d] is not a dictionary" % [fid_i8, it_idx])
				continue
			var it_d: Dictionary = it_v
			var nm_v: Variant = it_d.get("name", null)
			if typeof(nm_v) != TYPE_STRING or str(nm_v).strip_edges().is_empty():
				(rule_errors["I8"] as Array).append("floor %s item[%d] at %s missing non-empty 'name'" % [
					fid_i8, it_idx, str(it_d.get("at", []))
				])

	# -------------------------------------------------------------
	# I9: Every indoor person on every floor must have a non-empty "text" array (Item 86 / F111)
	# -------------------------------------------------------------
	for f_idx in range(floors.size()):
		var fd_i9: Dictionary = floors[f_idx]
		var fid_i9 := str(fd_i9.get("floor_id", str(f_idx)))
		var npcs_i9: Array = fd_i9.get("npcs", []) as Array
		for npc_idx in range(npcs_i9.size()):
			var npc_v: Variant = npcs_i9[npc_idx]
			if not (npc_v is Dictionary):
				(rule_errors["I9"] as Array).append("floor %s npc[%d] is not a dictionary" % [fid_i9, npc_idx])
				continue
			var npc_d: Dictionary = npc_v
			var txt_v: Variant = npc_d.get("text", null)
			var valid_txt := false
			if txt_v is Array and not (txt_v as Array).is_empty():
				valid_txt = true
				for lv in (txt_v as Array):
					if typeof(lv) != TYPE_STRING or str(lv).strip_edges().is_empty():
						valid_txt = false
						break
			if not valid_txt:
				(rule_errors["I9"] as Array).append("floor %s npc '%s' at %s missing non-empty 'text' array" % [
					fid_i9, str(npc_d.get("name", npc_d.get("id", str(npc_idx)))), str(npc_d.get("at", []))
				])

	# -------------------------------------------------------------
	# I10: Puzzle integrity — I10a (gates guard capstone) & I10b (wind floors require gusts) (Item 164 / F154)
	# -------------------------------------------------------------
	var i10a_ok := true
	var i10b_ok := true
	if not has_i1_i2 and (rule_errors["I3"] as Array).is_empty():
		var i10_res := _check_i10(floors, floor_by_id)
		i10a_ok = bool(i10_res.get("i10a_ok", true))
		i10b_ok = bool(i10_res.get("i10b_ok", true))
		for err_msg in (i10_res.get("errors", []) as Array):
			(rule_errors["I10"] as Array).append(str(err_msg))

	# -------------------------------------------------------------
	# I11: A room drawn whole has its picture, exactly as big as the room (Item 242)
	# I12: A dark floor can be lit for good (Decision 168)
	# I13: Tools guard extras, and only extras (Decision 141, Item 295)
	# -------------------------------------------------------------
	for fd_v in floors:
		_check_picture(fd_v as Dictionary, rule_errors["I11"] as Array)
		_check_lights(fd_v as Dictionary, floors, rule_errors["I12"] as Array)
	if (rule_errors["I1"] as Array).is_empty():
		_check_i13(floors, floor_by_id, not has_i1_i2 and (rule_errors["I3"] as Array).is_empty(), rule_errors["I13"] as Array)

	var failed_rules: Array[String] = []
	for r_id in RULE_IDS:
		if not (rule_errors[r_id] as Array).is_empty():
			failed_rules.append(r_id)

	return {
		"ok": failed_rules.is_empty(),
		"id": str(compiled.get("id", "unknown")),
		"floors": floors.size(),
		"stamps": int(compiled.get("total_stamps", 0)),
		"art_pending": int(compiled.get("art_pending", 0)),
		"trapped": trapped_tiles,
		"live_trapped_before": live_trapped_before,
		"live_trapped_after": live_trapped_after,
		"i10a_ok": i10a_ok,
		"i10b_ok": i10b_ok,
		"failed_rules": failed_rules,
		"rule_errors": rule_errors,
		"compiled": compiled,
	}

static func _check_picture(fd: Dictionary, errors: Array) -> void:
	var rel := str(fd.get("picture", ""))
	if rel.is_empty():
		return
	var img := Image.new()
	var bytes := FileAccess.get_file_as_bytes(ART_ROOT + rel)
	if bytes.is_empty() or img.load_png_from_buffer(bytes) != OK:
		errors.append("floor %s picture '%s' is missing" % [str(fd["floor_id"]), rel])
		return
	var want := Vector2i(int(fd["w"]), int(fd["h"])) * PICTURE_PX
	if img.get_size() != want:
		errors.append("floor %s picture '%s' is %s px, the room is %s" % [str(fd["floor_id"]), rel, str(img.get_size()), str(want)])

## A dark floor names its lamps' gate, or one gate a stretch; a switch in the same building opens each; and it has a lamp for every stretch.
static func _check_lights(fd: Dictionary, floors: Array, errors: Array) -> void:
	var fid := str(fd["floor_id"])
	var has_l := fd.get("lights") is Dictionary and not (fd["lights"] as Dictionary).is_empty()
	if not has_l:
		if bool(fd.get("dark", false)):
			errors.append("floor %s is dark and nothing lights it: give it \"lights\", lamps and a lever" % fid)
		return
	if not bool(fd.get("dark", false)):
		errors.append("floor %s has \"lights\" but is not dark" % fid)
	var opened: Dictionary = {}
	for f_v in floors:
		for sw_v in ((f_v as Dictionary).get("switches", []) as Array):
			for g in ((sw_v as Dictionary).get("opens", []) as Array):
				opened[str(g)] = true
	var l: Dictionary = fd["lights"]
	var rows: Array[int] = []
	for st_v in (fd["stamps"] as Array):
		if str((st_v as Dictionary).get("id", "")) == "int_tunnel_lamp":
			rows.append(((st_v as Dictionary)["at"] as Vector2i).y + 2)
	var stretches: Array = l["stretches"] if l.get("stretches") is Array else [{"gate": l.get("gate", "lights"), "to_row": int(fd["h"]) - 1}]
	var from_row := 0
	for s_v in stretches:
		var gate := str((s_v as Dictionary).get("gate", ""))
		var to_row := int((s_v as Dictionary).get("to_row", -1))
		if not opened.has(gate):
			errors.append("floor %s lights wait for gate '%s', which no switch opens" % [fid, gate])
		if not rows.any(func(r: int) -> bool: return r >= from_row and r <= to_row):
			errors.append("floor %s has no lamp in rows %d to %d" % [fid, from_row, to_row])
		from_row = to_row + 1
	if from_row != int(fd["h"]):
		errors.append("floor %s lights stop at row %d of %d" % [fid, from_row, int(fd["h"])])
	for k in ["flicker", "dead"]:
		for n in (l.get(k, []) as Array):
			if int(n) < 0 or int(n) >= rows.size():
				errors.append("floor %s '%s' names lamp %d of %d" % [fid, k, int(n), rows.size()])

static func _has_valid_lines(v: Variant) -> bool:
	if not (v is Array) or (v as Array).is_empty():
		return false
	for lv in (v as Array):
		if typeof(lv) != TYPE_STRING or str(lv).strip_edges().is_empty():
			return false
	return true

static func _first_reached_on_floor(reached: Dictionary, f_idx: int) -> Vector2i:
	var pfx := "%d:" % f_idx
	for rk in reached.keys():
		var s := str(rk)
		if s.begins_with(pfx):
			var parts := s.split(":")
			if parts.size() == 3:
				return Vector2i(parts[1].to_int(), parts[2].to_int())
	return Vector2i(-1, -1)

static func _check_i13(floors: Array, floor_by_id: Dictionary, can_walk: bool, errors: Array) -> void:
	var targets: Array[Dictionary] = []
	for f_idx in range(floors.size()):
		var fd: Dictionary = floors[f_idx]
		var fid := str(fd["floor_id"])
		var w := int(fd["w"])
		var h := int(fd["h"])
		var tiles: PackedByteArray = fd["tiles"]

		var fb := str(fd.get("behind", "")).strip_edges()
		if not fb.is_empty():
			if not ToolServiceRef.TOOL_ORDER.has(fb):
				errors.append("floor %s floor at %s names \"%s\", which no tool there answers to" % [fid, str(Vector2i.ZERO), fb])
			else:
				targets.append({"f": f_idx, "fid": fid, "kind": "floor", "at": Vector2i.ZERO, "step_on": false, "is_floor": true, "behind": fb})
			for st_v in (fd.get("stamps", []) as Array):
				if st_v is Dictionary and bool((st_v as Dictionary).get("capstone", false)):
					errors.append("floor %s has a capstone behind %s: tools guard extras only" % [fid, fb])
					break

		var tool_tiles: Array = fd.get("tool_tiles", []) as Array
		for tt_idx in range(tool_tiles.size()):
			if not (tool_tiles[tt_idx] is Dictionary):
				continue
			var tt: Dictionary = tool_tiles[tt_idx]
			var tt_tool := str(tt.get("tool", "")).strip_edges()
			var r_v: Variant = tt.get("rect", null)
			if not (r_v is Rect2i):
				continue
			var r: Rect2i = r_v
			if tt_tool != ToolServiceRef.TOOL_RIVER_OAR and tt_tool != ToolServiceRef.TOOL_VEIL_LENS:
				errors.append("floor %s tool_tiles[%d] at %s names \"%s\", which no tool there answers to" % [fid, tt_idx, str(r.position), tt_tool])
				continue
			for ty in range(r.position.y, r.position.y + r.size.y):
				for tx in range(r.position.x, r.position.x + r.size.x):
					var cls := int(tiles[ty * w + tx]) if _in_bounds(tx, ty, w, h) else -1
					if tt_tool == ToolServiceRef.TOOL_RIVER_OAR:
						if cls != InteriorTiles.TILE_INT_WATER_CHANNEL:
							errors.append("floor %s tool_tiles[%d] at %s isn't water" % [fid, tt_idx, str(Vector2i(tx, ty))])
					else:
						if cls != InteriorTiles.TILE_INT_WALL_TOP and cls != InteriorTiles.TILE_INT_WALL_FACE:
							errors.append("floor %s tool_tiles[%d] at %s isn't a wall" % [fid, tt_idx, str(Vector2i(tx, ty))])

		var unseen_walls: Array = fd.get("unseen_walls", []) as Array
		for uw_idx in range(unseen_walls.size()):
			if not (unseen_walls[uw_idx] is Rect2i):
				continue
			var ur: Rect2i = unseen_walls[uw_idx]
			for ty in range(ur.position.y, ur.position.y + ur.size.y):
				for tx in range(ur.position.x, ur.position.x + ur.size.x):
					var cls := int(tiles[ty * w + tx]) if _in_bounds(tx, ty, w, h) else -1
					if cls < 0 or not InteriorTiles.is_walkable(cls):
						errors.append("floor %s unseen_walls[%d] at %s isn't a floor" % [fid, uw_idx, str(Vector2i(tx, ty))])

		for sw_v in (fd.get("switches", []) as Array):
			if not (sw_v is Dictionary):
				continue
			var sw: Dictionary = sw_v
			var sw_at_v: Variant = InteriorMap._parse_vec2i(sw.get("at", null))
			var sw_at: Vector2i = sw_at_v as Vector2i if sw_at_v is Vector2i else Vector2i.ZERO
			if sw.has("tool"):
				var sw_tool := str(sw.get("tool", "")).strip_edges()
				if sw_tool != ToolServiceRef.TOOL_LINE_KEY:
					errors.append("floor %s switch at %s names \"%s\", which no tool there answers to" % [fid, str(sw_at), sw_tool])
				if not _has_valid_lines(sw.get("tool_lines", null)):
					errors.append("floor %s switch at %s has a tool and no tool_lines" % [fid, str(sw_at)])

		for npc_v in (fd.get("npcs", []) as Array):
			if not (npc_v is Dictionary):
				continue
			var npc: Dictionary = npc_v
			var npc_at_v: Variant = InteriorMap._parse_vec2i(npc.get("at", null))
			var npc_at: Vector2i = npc_at_v as Vector2i if npc_at_v is Vector2i else Vector2i.ZERO
			if npc.has("tool"):
				var npc_tool := str(npc.get("tool", "")).strip_edges()
				if npc_tool != ToolServiceRef.TOOL_VEIL_LENS:
					errors.append("floor %s npc at %s names \"%s\", which no tool there answers to" % [fid, str(npc_at), npc_tool])

		var kind_specs := [
			["stairs", "stairs", true],
			["warps", "warp", true],
			["switches", "switch", false],
			["npcs", "npc", false],
			["items", "item", false],
			["signs", "sign", false],
		]
		for spec in kind_specs:
			var list_key := str(spec[0])
			var kind_label := str(spec[1])
			var step_on := bool(spec[2])
			for obj_v in (fd.get(list_key, []) as Array):
				if not (obj_v is Dictionary):
					continue
				var obj: Dictionary = obj_v
				var at_v: Variant = InteriorMap._parse_vec2i(obj.get("at", null))
				var at_p: Vector2i = at_v as Vector2i if at_v is Vector2i else Vector2i.ZERO
				var own_b := ""
				if obj.has("behind"):
					own_b = str(obj.get("behind", "")).strip_edges()
					if not ToolServiceRef.TOOL_ORDER.has(own_b):
						errors.append("floor %s %s at %s names \"%s\", which no tool there answers to" % [fid, kind_label, str(at_p), own_b])
						continue
				var eff_b := own_b if not own_b.is_empty() else fb
				if not eff_b.is_empty() and ToolServiceRef.TOOL_ORDER.has(eff_b) and at_v is Vector2i:
					targets.append({"f": f_idx, "fid": fid, "kind": kind_label, "at": at_p, "step_on": step_on, "is_floor": false, "behind": eff_b})

	if not can_walk or targets.is_empty():
		return

	var reached_cache: Dictionary = {}
	for t_idx in range(ToolServiceRef.TOOL_ORDER.size()):
		var t_name: String = ToolServiceRef.TOOL_ORDER[t_idx]
		var group: Array[Dictionary] = []
		for tg in targets:
			if str(tg["behind"]) == t_name:
				group.append(tg)
		if group.is_empty():
			continue
		if not reached_cache.has(t_idx):
			var before_tools: Array = ToolServiceRef.TOOL_ORDER.slice(0, t_idx)
			reached_cache[t_idx] = _walk_opening_gates(_floors_with_tools(floors, before_tools), floor_by_id, true)["reached"]
		if not reached_cache.has(t_idx + 1):
			var upto_tools: Array = ToolServiceRef.TOOL_ORDER.slice(0, t_idx + 1)
			reached_cache[t_idx + 1] = _walk_opening_gates(_floors_with_tools(floors, upto_tools), floor_by_id, true)["reached"]
		var r_before: Dictionary = reached_cache[t_idx] as Dictionary
		var r_upto: Dictionary = reached_cache[t_idx + 1] as Dictionary
		for tg in group:
			var fi := int(tg["f"])
			var fid_t := str(tg["fid"])
			var kind_t := str(tg["kind"])
			var at_t: Vector2i = tg["at"] as Vector2i
			if bool(tg["is_floor"]):
				var hit_before := _first_reached_on_floor(r_before, fi)
				if hit_before != Vector2i(-1, -1):
					errors.append("floor %s floor at %s says it's behind %s, and can be reached without it" % [fid_t, str(hit_before), t_name])
				if _first_reached_on_floor(r_upto, fi) == Vector2i(-1, -1):
					errors.append("floor %s floor at %s can't be reached even with %s" % [fid_t, str(Vector2i.ZERO), t_name])
			else:
				var ok_before := r_before.has("%d:%d:%d" % [fi, at_t.x, at_t.y]) if bool(tg["step_on"]) else _can_interact_point(r_before, fi, at_t)
				var ok_upto := r_upto.has("%d:%d:%d" % [fi, at_t.x, at_t.y]) if bool(tg["step_on"]) else _can_interact_point(r_upto, fi, at_t)
				if ok_before:
					errors.append("floor %s %s at %s says it's behind %s, and can be reached without it" % [fid_t, kind_t, str(at_t), t_name])
				if not ok_upto:
					errors.append("floor %s %s at %s can't be reached even with %s" % [fid_t, kind_t, str(at_t), t_name])

static func _build_i10_block_mask(floor_dict: Dictionary, open_gates: Dictionary, clear_rubble: bool, clear_boulders: bool, block_gusts: bool = false) -> PackedByteArray:
	var w: int = int(floor_dict["w"])
	var h: int = int(floor_dict["h"])
	var mask := PackedByteArray()
	mask.resize(w * h)
	mask.fill(0)
	for st_v in (floor_dict["stamps"] as Array):
		var st: Dictionary = st_v
		var base_rows := int(st.get("base_rows", 0))
		if base_rows <= 0:
			continue
		var gate_id := str(st.get("gate_id", ""))
		var clearable := bool(st.get("clearable", false))
		var sid := int(st.get("stamp_id", -1))
		if not gate_id.is_empty() and open_gates.has(gate_id):
			continue
		if clearable:
			if sid == 115 and clear_rubble:
				continue
			if sid != 115 and clear_boulders:
				continue
		_mark_solid_footprint(mask, w, h, st["at"] as Vector2i, int(st["w"]), int(st["h"]), base_rows)
	for fx_v in (floor_dict.get("fixtures", []) as Array):
		var fx: Dictionary = fx_v
		var fbase := int(fx.get("base_rows", 0))
		if fbase <= 0:
			continue
		_mark_solid_footprint(mask, w, h, fx["at"] as Vector2i, int(fx["w"]), int(fx["h"]), fbase)
	for uw_v in (floor_dict.get("unseen_walls", []) as Array):
		if uw_v is Rect2i:
			var uw: Rect2i = uw_v
			_mark_solid_footprint(mask, w, h, uw.position, uw.size.x, uw.size.y, uw.size.y)
	if block_gusts:
		var tiles: PackedByteArray = floor_dict["tiles"]
		for idx in range(w * h):
			if InteriorTiles.is_gust_arrow(int(tiles[idx])):
				mask[idx] = 1
	return mask

static func _check_i10(floors: Array, floor_by_id: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var i10a_ok := true
	var i10b_ok := true
	var gates_map: Dictionary = {}
	var gate_plain_sw: Dictionary = {}
	var gate_tool_sw: Dictionary = {}
	var capstones: Array[Dictionary] = []
	var switches: Array[Dictionary] = []

	for f_idx in range(floors.size()):
		var fd: Dictionary = floors[f_idx]
		for st_v in (fd.get("stamps", []) as Array):
			var st: Dictionary = st_v
			var gid := str(st.get("gate_id", ""))
			if not gid.is_empty():
				gates_map[gid] = true
			if bool(st.get("capstone", false)):
				capstones.append({"f": f_idx, "st": st})
		for sw_v in (fd.get("switches", []) as Array):
			if sw_v is Dictionary:
				var swd: Dictionary = sw_v as Dictionary
				var sw_tool := str(swd.get("tool", "")).strip_edges()
				for og_v in (swd.get("opens", []) as Array):
					var og := str(og_v)
					if og.is_empty():
						continue
					if sw_tool.is_empty():
						gate_plain_sw[og] = true
					else:
						gate_tool_sw[og] = true
				if sw_tool.is_empty():
					switches.append({"f": f_idx, "sw": swd})

	for tgid in gate_tool_sw.keys():
		if not gate_plain_sw.has(tgid):
			gates_map.erase(tgid)

	# I10a: Every gate guards something (rubble cleared, boulders solid).
	if not gates_map.is_empty() and not capstones.is_empty():
		var shut_masks: Array = []
		for fd_v in floors:
			shut_masks.append(_build_i10_block_mask(fd_v as Dictionary, {}, true, false, false))
		var r_shut: Dictionary = _run_multifloor_bfs_with_masks(floors, floor_by_id, shut_masks)["reached"]
		for cap in capstones:
			var cfi := int(cap["f"])
			var cst: Dictionary = cap["st"]
			if _can_interact_rect(r_shut, cfi, cst["at"] as Vector2i, int(cst["w"]), int(cst["h"])):
				i10a_ok = false
				errors.append("I10a: floor %s capstone %s at %s reachable with all gates shut" % [
					str((floors[cfi] as Dictionary).get("floor_id", str(cfi))), str(cst.get("id", "")), str(cst["at"])
				])
				break

		var gate_ids: Array = gates_map.keys()
		gate_ids.sort()
		for gid_v in gate_ids:
			var gid := str(gid_v)
			# Verify keeping gid shut (even with all other gates open) still blocks capstone
			var other_open: Dictionary = {}
			for og_v in gate_ids:
				var og := str(og_v)
				if og != gid:
					other_open[og] = true
			var no_g_masks: Array = []
			for fd_v in floors:
				no_g_masks.append(_build_i10_block_mask(fd_v as Dictionary, other_open, true, false, false))
			var r_no_g: Dictionary = _run_multifloor_bfs_with_masks(floors, floor_by_id, no_g_masks)["reached"]
			for cap in capstones:
				var cfi2 := int(cap["f"])
				var cst2: Dictionary = cap["st"]
				if _can_interact_rect(r_no_g, cfi2, cst2["at"] as Vector2i, int(cst2["w"]), int(cst2["h"])):
					i10a_ok = false
					errors.append("I10a: gate '%s' bypassed — capstone %s reachable with '%s' shut" % [gid, str(cst2.get("id", "")), gid])
					break

			# Verify each switch opening gid is reachable with gid shut
			var open_without_g: Dictionary = {}
			var changed_g := true
			var r_sw: Dictionary = {}
			while changed_g:
				changed_g = false
				var sw_masks: Array = []
				for fd_v in floors:
					sw_masks.append(_build_i10_block_mask(fd_v as Dictionary, open_without_g, true, false, false))
				r_sw = _run_multifloor_bfs_with_masks(floors, floor_by_id, sw_masks)["reached"]
				for sw_entry in switches:
					var sfi := int(sw_entry["f"])
					var swd: Dictionary = sw_entry["sw"]
					var sw_at: Variant = InteriorMap._parse_vec2i(swd.get("at", null))
					if sw_at is Vector2i and _needs_met(swd, open_without_g) and _can_interact_point(r_sw, sfi, sw_at as Vector2i):
						for og_v2 in (swd.get("opens", []) as Array):
							var og2 := str(og_v2)
							if not og2.is_empty() and og2 != gid and not open_without_g.has(og2):
								open_without_g[og2] = true
								changed_g = true
			var found_sw := false
			for sw_entry2 in switches:
				var swd2: Dictionary = sw_entry2["sw"]
				var opens2: Array = swd2.get("opens", []) as Array
				if opens2.has(gid):
					found_sw = true
					var sfi2 := int(sw_entry2["f"])
					var sw_at2: Variant = InteriorMap._parse_vec2i(swd2.get("at", null))
					if not (sw_at2 is Vector2i) or not _can_interact_point(r_sw, sfi2, sw_at2 as Vector2i):
						i10a_ok = false
						errors.append("I10a: switch '%s' for gate '%s' is unreachable with gate shut" % [str(swd2.get("id", "")), gid])
			if not found_sw:
				i10a_ok = false
				errors.append("I10a: gate '%s' has no switch" % gid)

		# With all gates open (rubble cleared, boulders solid), every capstone CAN be reached
		var open_masks: Array = []
		for fd_v in floors:
			open_masks.append(_build_i10_block_mask(fd_v as Dictionary, gates_map, true, false, false))
		var r_open: Dictionary = _run_multifloor_bfs_with_masks(floors, floor_by_id, open_masks)["reached"]
		for cap3 in capstones:
			var cfi3 := int(cap3["f"])
			var cst3: Dictionary = cap3["st"]
			if not _can_interact_rect(r_open, cfi3, cst3["at"] as Vector2i, int(cst3["w"]), int(cst3["h"])):
				i10a_ok = false
				errors.append("I10a: floor %s capstone %s unreachable with gates open (boulders solid)" % [
					str((floors[cfi3] as Dictionary).get("floor_id", str(cfi3))), str(cst3.get("id", ""))
				])

	# I10b: Every wind floor is a puzzle (with gust arrows as walls, way on unreachable; riding them, reachable).
	for f_idx in range(floors.size()):
		var fd: Dictionary = floors[f_idx]
		var fid := str(fd.get("floor_id", str(f_idx)))
		var w := int(fd["w"])
		var h := int(fd["h"])
		var tiles: PackedByteArray = fd["tiles"]
		var has_gust := false
		for idx in range(w * h):
			if InteriorTiles.is_gust_arrow(int(tiles[idx])):
				has_gust = true
				break
		if not has_gust:
			continue

		var arrivals: Array[Vector2i] = []
		if f_idx == 0:
			for dm in (fd.get("door_mats", []) as Array):
				if dm is Vector2i:
					arrivals.append(dm as Vector2i)
		else:
			for sfi in range(f_idx):
				var sfd: Dictionary = floors[sfi]
				for tr_key in ["stairs", "warps"]:
					for tr_v in (sfd.get(tr_key, []) as Array):
						if tr_v is Dictionary and str((tr_v as Dictionary).get("to_floor", "")) == fid:
							var to_p: Variant = InteriorMap._parse_vec2i((tr_v as Dictionary).get("to", null))
							if to_p is Vector2i and not arrivals.has(to_p as Vector2i):
								arrivals.append(to_p as Vector2i)

		var way_stairs: Array[Vector2i] = []
		for st_v in (fd.get("stairs", []) as Array):
			if st_v is Dictionary:
				var st_d: Dictionary = st_v
				var to_fid := str(st_d.get("to_floor", ""))
				var t_idx := int(floor_by_id.get(to_fid, -1))
				if t_idx > f_idx:
					var at_p: Variant = InteriorMap._parse_vec2i(st_d.get("at", null))
					if at_p is Vector2i:
						way_stairs.append(at_p as Vector2i)
		var way_caps: Array[Dictionary] = []
		for st_v2 in (fd.get("stamps", []) as Array):
			if st_v2 is Dictionary and bool((st_v2 as Dictionary).get("capstone", false)):
				way_caps.append(st_v2 as Dictionary)
		if way_stairs.is_empty() and way_caps.is_empty():
			continue

		var r_no_gust := _single_floor_bfs(fd, arrivals, gates_map, true)
		var r_with_gust := _single_floor_bfs(fd, arrivals, gates_map, false)

		for sp in way_stairs:
			var sk := "0:%d:%d" % [sp.x, sp.y]
			if r_no_gust.has(sk):
				i10b_ok = false
				errors.append("I10b: floor %s stairs up %s reachable without riding gusts" % [fid, str(sp)])
			if not r_with_gust.has(sk):
				i10b_ok = false
				errors.append("I10b: floor %s stairs up %s unreachable even riding gusts" % [fid, str(sp)])
		for cst_f in way_caps:
			if _can_interact_rect(r_no_gust, 0, cst_f["at"] as Vector2i, int(cst_f["w"]), int(cst_f["h"])):
				i10b_ok = false
				errors.append("I10b: floor %s capstone %s reachable without riding gusts" % [fid, str(cst_f.get("id", ""))])
			if not _can_interact_rect(r_with_gust, 0, cst_f["at"] as Vector2i, int(cst_f["w"]), int(cst_f["h"])):
				i10b_ok = false
				errors.append("I10b: floor %s capstone %s unreachable even riding gusts" % [fid, str(cst_f.get("id", ""))])

	return {"i10a_ok": i10a_ok, "i10b_ok": i10b_ok, "errors": errors}

static func _single_floor_bfs(fd: Dictionary, arrivals: Array[Vector2i], open_gates: Dictionary, block_gusts: bool) -> Dictionary:
	var bm := _build_i10_block_mask(fd, open_gates, true, false, block_gusts)
	var reached: Dictionary = {}
	var queue: Array[Vector2i] = []
	for ap in arrivals:
		if _is_tile_passable(fd, bm, ap.x, ap.y):
			var landed := ap if block_gusts else _slide_destination(fd, bm, ap)
			var k := "0:%d:%d" % [landed.x, landed.y]
			if not reached.has(k):
				reached[k] = true
				queue.append(landed)
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		for d in DIRS:
			var np := p + d
			if _is_tile_passable(fd, bm, np.x, np.y):
				var landed2 := np if block_gusts else _slide_destination(fd, bm, np)
				var k2 := "0:%d:%d" % [landed2.x, landed2.y]
				if not reached.has(k2):
					reached[k2] = true
					queue.append(landed2)
	return reached

static func format_summary(res: Dictionary) -> String:
	var id_str := str(res.get("id", "unknown"))
	var n_floors := int(res.get("floors", 0))
	var n_stamps := int(res.get("stamps", 0))
	var n_pending := int(res.get("art_pending", 0))
	var ok := bool(res.get("ok", false))
	var failed: Array = res.get("failed_rules", [])
	var ltb := int(res.get("live_trapped_before", 0))
	var lta := int(res.get("live_trapped_after", 0))
	var i10a := bool(res.get("i10a_ok", true))
	var i10b := bool(res.get("i10b_ok", true))
	var i10_tag := "PASS"
	if not i10a or not i10b:
		var parts: Array[String] = []
		if not i10a:
			parts.append("I10a")
		if not i10b:
			parts.append("I10b")
		i10_tag = "FAIL(" + ",".join(PackedStringArray(parts)) + ")"
	var status := "PASS" if ok else ("FAIL " + ",".join(PackedStringArray(failed)))
	return "INTERIOR %s floors=%d stamps=%d art_pending=%d live_trapped=%d/%d I10=%s %s" % [id_str, n_floors, n_stamps, n_pending, ltb, lta, i10_tag, status]

static func _validate_placement_list(
	items: Array,
	kind_label: String,
	name_key: String,
	fid: String,
	w: int,
	h: int,
	tiles: PackedByteArray,
	solid_occupied: PackedByteArray,
	rule_errors: Dictionary
) -> void:
	for item_v in items:
		var item: Dictionary = item_v
		var at: Vector2i = item["at"]
		var sw := int(item["w"])
		var sh := int(item["h"])
		var sbase := int(item["base_rows"])
		var sname := str(item.get(name_key, ""))

		if at.x < 0 or at.y < 0 or at.x + sw > w or at.y + sh > h:
			(rule_errors["I5"] as Array).append("floor %s %s %s at %s exceeds %dx%d bounds" % [fid, kind_label, sname, str(at), w, h])
			continue

		for ty in range(sh):
			var is_base := (sbase > 0 and ty >= sh - sbase)
			for tx in range(sw):
				var gx := at.x + tx
				var gy := at.y + ty
				var cls := int(tiles[gy * w + gx])
				if cls == InteriorTiles.TILE_INT_VOID_BLACK or cls == InteriorTiles.TILE_INT_DOOR_MAT:
					(rule_errors["I5"] as Array).append("floor %s %s %s overlaps illegal tile class %d at (%d,%d)" % [fid, kind_label, sname, cls, gx, gy])
				if is_base:
					if not InteriorTiles.is_walkable(cls) or cls == InteriorTiles.TILE_INT_STAIRS_UP or cls == InteriorTiles.TILE_INT_STAIRS_DOWN:
						(rule_errors["I5"] as Array).append("floor %s %s %s solid base overlaps non-floor class %d at (%d,%d)" % [fid, kind_label, sname, cls, gx, gy])
					if solid_occupied[gy * w + gx] != 0:
						(rule_errors["I5"] as Array).append("floor %s %s %s solid base overlaps another solid prop at (%d,%d)" % [fid, kind_label, sname, gx, gy])
					solid_occupied[gy * w + gx] = 1
				elif cls == InteriorTiles.TILE_INT_STAIRS_UP or cls == InteriorTiles.TILE_INT_STAIRS_DOWN:
					(rule_errors["I5"] as Array).append("floor %s %s %s overhang overlaps stair tile %d at (%d,%d)" % [fid, kind_label, sname, cls, gx, gy])

static func _check_pass_adjacency(
	fd: Dictionary,
	items: Array,
	kind_label: String,
	name_key: String,
	fid: String,
	w: int,
	h: int,
	bm_with_props: PackedByteArray,
	rule_errors: Dictionary
) -> void:
	for item_v in items:
		var item: Dictionary = item_v
		var sbase := int(item.get("base_rows", 0))
		if sbase <= 0 or not str(item.get("gate_id", "")).is_empty() or bool(item.get("clearable", false)):
			continue
		var at: Vector2i = item["at"]
		var sw := int(item["w"])
		var sh := int(item["h"])
		if at.x < 0 or at.y < 0 or at.x + sw > w or at.y + sh > h:
			continue
		var adj_walk := 0
		for ty in range(sh - sbase, sh):
			for tx in range(sw):
				for d in DIRS:
					var np := Vector2i(at.x + tx, at.y + ty) + d
					if _is_tile_passable(fd, bm_with_props, np.x, np.y):
						adj_walk += 1
		if adj_walk == 0:
			(rule_errors["I5"] as Array).append("floor %s %s %s leaves 0 walkable pass tiles beside base" % [fid, kind_label, str(item.get(name_key, ""))])

static func _load_battle_bg_names(bg_cfg: Variant = null) -> Dictionary:
	var doc: Dictionary = {}
	if bg_cfg is Dictionary:
		doc = bg_cfg as Dictionary
	elif FileAccess.file_exists(BATTLE_BACKGROUNDS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BATTLE_BACKGROUNDS_PATH))
		if parsed is Dictionary:
			doc = parsed as Dictionary
	var names: Dictionary = {}
	for k in ["default_background", "haunted_interior_background"]:
		var v := str(doc.get(k, "")).strip_edges()
		if not v.is_empty():
			names[v] = true
	var orig: Variant = doc.get("original", {})
	if orig is Dictionary:
		for ok in (orig as Dictionary).keys():
			names[str(ok).strip_edges()] = true
	var zones: Variant = doc.get("zones", {})
	if zones is Dictionary:
		for zv in (zones as Dictionary).values():
			var zs := str(zv).strip_edges()
			if not zs.is_empty():
				names[zs] = true
	return names

static func _has_numbered_species_token(text: String) -> bool:
	var idx := text.find("{species:")
	while idx >= 0:
		var end_i := text.find("}", idx + 9)
		if end_i < 0:
			return false
		var inner := text.substr(idx + 9, end_i - (idx + 9))
		if inner != "N":
			return true
		idx = text.find("{species:", end_i + 1)
	return false

static func check_boss_dens(dens_cfg: Variant = null, interior_loader: Callable = Callable(), bg_cfg: Variant = null) -> Dictionary:
	var cfg: Dictionary = dens_cfg as Dictionary if dens_cfg is Dictionary else AlphaDensRef.get_config()
	var dens_v: Variant = cfg.get("dens", [])
	var errors: Array[String] = []
	if not (dens_v is Array):
		errors.append("alpha_dens.json: 'dens' must be an array")
		return {"ok": false, "count": 0, "errors": errors}
	var valid_bgs := _load_battle_bg_names(bg_cfg)
	var seen_ids: Dictionary = {}
	var seen_pairs: Dictionary = {}
	var species_token_lines: Array[String] = ["alpha_meet", "alpha_no_run", "alpha_knocked_out", "alpha_caught"]
	var dens_arr: Array = dens_v as Array
	for d_idx in range(dens_arr.size()):
		if not (dens_arr[d_idx] is Dictionary):
			errors.append("den[%d]: entry must be a dictionary" % d_idx)
			continue
		var den: Dictionary = dens_arr[d_idx] as Dictionary
		var did := str(den.get("id", "")).strip_edges()
		if did.is_empty():
			errors.append("den[%d]: missing non-empty id" % d_idx)
			did = "den[%d]" % d_idx
		elif seen_ids.has(did):
			errors.append("den '%s': duplicate den id" % did)
		else:
			seen_ids[did] = true
		var iid := str(den.get("interior_id", "")).strip_edges()
		if iid.is_empty():
			errors.append("den '%s': missing interior_id" % did)
		else:
			var doc: Dictionary = {}
			if interior_loader.is_valid():
				var loaded_v: Variant = interior_loader.call(iid)
				if loaded_v is Dictionary:
					doc = loaded_v as Dictionary
			else:
				var p := InteriorMap.resolve_interior_path(iid)
				if not p.is_empty():
					doc = InteriorMap.load_json(p)
			if doc.is_empty():
				errors.append("den '%s': interior_id '%s' does not exist" % [did, iid])
			else:
				var floors_v: Variant = doc.get("floors", [])
				var patrol_floors := 0
				var warning_npcs := 0
				if floors_v is Array:
					for f_v in (floors_v as Array):
						if not (f_v is Dictionary):
							continue
						var fd: Dictionary = f_v as Dictionary
						var pat_v: Variant = fd.get("patrol_at", [])
						if pat_v is Array and not (pat_v as Array).is_empty():
							patrol_floors += 1
						var npcs_v: Variant = fd.get("npcs", [])
						if npcs_v is Array:
							for n_v in (npcs_v as Array):
								if n_v is Dictionary and bool((n_v as Dictionary).get("boss_warning", false)):
									warning_npcs += 1
				if patrol_floors != 1:
					errors.append("den '%s': expected exactly 1 floor with patrol_at in '%s', got %d" % [did, iid, patrol_floors])
				if warning_npcs != 1:
					errors.append("den '%s': expected exactly 1 person with boss_warning in '%s', got %d" % [did, iid, warning_npcs])
		var bg := str(den.get("battle_background", "")).strip_edges()
		if bg.is_empty() or not valid_bgs.has(bg):
			errors.append("den '%s': unknown battle_background '%s'" % [did, bg])
		var sp_v: Variant = den.get("species", [])
		if not (sp_v is Array) or (sp_v as Array).size() != 2:
			errors.append("den '%s': expected exactly 2 species, got %d" % [did, (sp_v as Array).size() if sp_v is Array else 0])
		else:
			var sp_arr: Array = sp_v as Array
			var pair_dexes: Array[int] = []
			for s_i in range(2):
				if not (sp_arr[s_i] is Dictionary):
					errors.append("den '%s': species[%d] must be a dictionary" % [did, s_i])
					continue
				var sb: Dictionary = sp_arr[s_i] as Dictionary
				var dex := int(sb.get("dex", 0))
				if not AlphaDensRef.ALLOWED_SPECIES.has(dex):
					errors.append("den '%s': species #%d is not one of the nine allowed boss species" % [did, dex])
				pair_dexes.append(dex)
				var mvs_v: Variant = sb.get("moves", [])
				var moves_ok := (mvs_v is Array and (mvs_v as Array).size() == 4)
				if moves_ok:
					for mv_v in (mvs_v as Array):
						if int(mv_v) <= 0:
							moves_ok = false
							break
				if not moves_ok:
					errors.append("den '%s': species #%d must have exactly 4 positive moves" % [did, dex])
			if pair_dexes.size() == 2:
				if pair_dexes[0] == pair_dexes[1]:
					errors.append("den '%s': species pair must have two distinct species, got [%d, %d]" % [did, pair_dexes[0], pair_dexes[1]])
				else:
					var lo := mini(pair_dexes[0], pair_dexes[1])
					var hi := maxi(pair_dexes[0], pair_dexes[1])
					var pk := "%d:%d" % [lo, hi]
					if seen_pairs.has(pk):
						errors.append("den '%s': duplicate species pair [%d, %d] already used by '%s'" % [did, lo, hi, str(seen_pairs[pk])])
					else:
						seen_pairs[pk] = did
		var lines_v: Variant = den.get("lines", null)
		if not (lines_v is Dictionary):
			errors.append("den '%s': missing lines dictionary" % did)
		else:
			var ldict: Dictionary = lines_v as Dictionary
			for lk in AlphaDensRef.REQUIRED_LINE_KEYS:
				var lv := str(ldict.get(lk, "")).strip_edges()
				if lv.is_empty():
					errors.append("den '%s': missing required line '%s'" % [did, lk])
				else:
					if _has_numbered_species_token(lv):
						errors.append("den '%s': line '%s' must name species only as {species:N}" % [did, lk])
					if species_token_lines.has(lk) and not lv.contains("{species:N}"):
						errors.append("den '%s': line '%s' must contain {species:N}" % [did, lk])
	return {"ok": errors.is_empty(), "count": dens_arr.size(), "errors": errors}
