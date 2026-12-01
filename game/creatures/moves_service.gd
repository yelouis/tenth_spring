class_name MovesService
extends RefCounted
## game/creatures/moves_service.gd — Reusable TMs & Move Relearner (Item 118, §5.3; Decision 83)

const AssetDBRef := preload("res://rom/asset_db.gd")
const EXTRA_LEARNSET_ENTRIES: Dictionary = {211: [{"level": 15, "move_id": 839}]}

static func get_effective_learnset(dex: int, form: String = "", cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, base_learnset: Array = []) -> Array:
	var src: Array = base_learnset.duplicate(true) if not base_learnset.is_empty() else AssetDBRef.learnset(dex, form, cache_dir)
	var extras: Variant = EXTRA_LEARNSET_ENTRIES.get(dex, null)
	if not (extras is Array) or (extras as Array).is_empty():
		return src
	var seen := {}
	for e in src:
		if e is Dictionary:
			seen["%d_%d" % [int(e.get("level", 0)), int(e.get("move_id", 0))]] = true
	var merged: Array = src.duplicate(true)
	for ex in (extras as Array):
		var lv := int((ex as Dictionary).get("level", 0))
		var mid := int((ex as Dictionary).get("move_id", 0))
		if seen.has("%d_%d" % [lv, mid]):
			continue
		seen["%d_%d" % [lv, mid]] = true
		var idx := merged.size()
		for i in range(merged.size()):
			if int((merged[i] as Dictionary).get("level", 0)) > lv:
				idx = i
				break
		merged.insert(idx, {"level": lv, "move_id": mid})
	return merged

static func lookup_move_pp(move_id: int, move_lookup: Callable, cache_dir: String) -> int:
	var mdata: Dictionary = move_lookup.call(move_id) if move_lookup.is_valid() else AssetDBRef.move(move_id, cache_dir)
	return maxi(1, int(mdata.get("pp", 10)))

static func knows_move(pokemon: RefCounted, move_id: int) -> bool:
	for m in pokemon.moves:
		if m is Dictionary and int((m as Dictionary).get("move_id", 0)) == move_id:
			return true
	return false

static func learn_from_entries(pokemon: RefCounted, entries: Array, move_lookup: Callable, cache_dir: String) -> Dictionary:
	var learned: Array[int] = []
	var pending: Array[int] = []
	for e in entries:
		var mid := int(e)
		if mid <= 0 or knows_move(pokemon, mid) or pending.has(mid):
			continue
		if pokemon.moves.size() < 4:
			var pp := lookup_move_pp(mid, move_lookup, cache_dir)
			pokemon.moves.append({"move_id": mid, "pp": pp, "pp_max": pp})
			learned.append(mid)
		else:
			pending.append(mid)
	return {"learned_moves": learned, "pending_moves": pending}

static func can_teach_tm(pokemon: RefCounted, tm_item_id: int, opts: Dictionary = {}) -> Dictionary:
	var cdir: String = str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var mid: int = int(opts["machine_move_id"]) if opts.has("machine_move_id") else AssetDBRef.machine_move_for_item(tm_item_id, cdir)
	if mid <= 0:
		return {"ok": false, "reason": "unknown_machine", "move_id": 0}
	var tm_list: Array = opts["tm_learnset"] if opts.has("tm_learnset") else AssetDBRef.tm_learnset(int(pokemon.dex), str(pokemon.effective_form()), cdir)
	var ok := false
	for v in tm_list:
		if int(v) == mid:
			ok = true
			break
	if not ok:
		return {"ok": false, "reason": "incompatible", "move_id": mid}
	if knows_move(pokemon, mid):
		return {"ok": false, "reason": "already_known", "move_id": mid}
	return {"ok": true, "reason": "", "move_id": mid}

static func _put_move(pokemon: RefCounted, mid: int, replace_slot: int, opts: Dictionary) -> Dictionary:
	var pp := lookup_move_pp(mid, opts.get("move_lookup", Callable()), str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)))
	var entry := {"move_id": mid, "pp": pp, "pp_max": pp}
	if pokemon.moves.size() < 4:
		pokemon.moves.append(entry)
		return {"ok": true, "move_id": mid, "replaced_move_id": 0, "slot": pokemon.moves.size() - 1}
	if replace_slot < 0 or replace_slot >= pokemon.moves.size():
		return {"ok": false, "reason": "needs_replace_slot", "move_id": mid, "replaced_move_id": 0}
	var old_mid := int((pokemon.moves[replace_slot] as Dictionary).get("move_id", 0))
	pokemon.moves[replace_slot] = entry
	return {"ok": true, "move_id": mid, "replaced_move_id": old_mid, "slot": replace_slot}

static func teach_tm(pokemon: RefCounted, tm_item_id: int, replace_slot: int = -1, bag: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var qty := int(bag[tm_item_id]) if bag.has(tm_item_id) else int(bag.get(str(tm_item_id), 0))
	if (bool(opts.get("require_in_bag", false)) or not bag.is_empty()) and qty <= 0:
		return {"ok": false, "reason": "not_in_bag", "move_id": 0, "replaced_move_id": 0, "tm_consumed": false}
	var chk := can_teach_tm(pokemon, tm_item_id, opts)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "reason": str(chk["reason"]), "move_id": int(chk["move_id"]), "replaced_move_id": 0, "tm_consumed": false}
	var res := _put_move(pokemon, int(chk["move_id"]), replace_slot, opts) # Reusable TM: never decrements bag qty.
	res["tm_consumed"] = false
	return res

static func get_relearnable_moves(pokemon: RefCounted, opts: Dictionary = {}) -> Array[int]:
	var cdir: String = str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var out: Array[int] = []
	var seen := {}
	for e in get_effective_learnset(int(pokemon.dex), str(pokemon.effective_form()), cdir, opts.get("learnset", [])):
		if e is Dictionary and int((e as Dictionary).get("level", 0)) <= int(pokemon.level):
			var mid := int((e as Dictionary).get("move_id", 0))
			if mid > 0 and not seen.has(mid) and not knows_move(pokemon, mid):
				seen[mid] = true
				out.append(mid)
	return out

static func relearn_move(pokemon: RefCounted, move_id: int, replace_slot: int = -1, opts: Dictionary = {}) -> Dictionary:
	if not get_relearnable_moves(pokemon, opts).has(move_id):
		return {"ok": false, "reason": "not_relearnable", "move_id": move_id, "replaced_move_id": 0}
	return _put_move(pokemon, move_id, replace_slot, opts)
