class_name ExpeditionRecovery
extends RefCounted

## game/explore/expedition_recovery.gd — Home Rest, Camp Bed & Blackout BagCache (Item 163 / M224 / P7-3)
const StatsRef := preload("res://creatures/stats.gd")
const WearinessRef := preload("res://battle/weariness.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const PcBoxServiceRef := preload("res://home/pc_box_service.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")

const KEY_ITEM_POCKET: int = 8
const MAX_ITEM_STACK: int = 999
const DEFAULT_DECAY_DAYS: int = 3
const EXPIRED_NOTICE_META_KEY: String = "bag_cache_expired_notice"

const ZERO_ABLE_NOTICE: String = "Your party has no energy left to fight."
const REST_HEALED_MESSAGE: String = "Your party rested and is back to full strength."
const REST_EMPTY_PARTY_MESSAGE: String = "You have no Pokémon in your party yet."
const BLACKOUT_LINE_1: String = "Your party has no energy left to fight."
const BLACKOUT_LINE_2: String = "You made it home, and your party rested."
const BLACKOUT_LINE_3_TEMPLATE: String = "Your bag stayed where you fell. It will keep for %d days."
const BAG_CACHE_RECOVERED_LINE: String = "You picked up your dropped bag. Everything inside is back."
const BAG_CACHE_RECOVERED_OVERFLOW_LINE: String = "You picked up your dropped bag. What could fit is back."
const BAG_CACHE_EXPIRED_LINE: String = "Your dropped bag is gone. The fog took what you left behind."
const CAMP_BED_PROMPT: String = "Take a cot for a while to steady your team?"
const CAMP_BED_RESTED_LINE: String = "Your team caught its breath on the cot. Full healing still waits at home."
const CAMP_BED_ALREADY_USED_LINE: String = "You already took a cot here today. Try again tomorrow."
const CAMP_BED_DECLINED_LINE: String = "The cot will be here if your team wears thin."
const CAMP_BED_NO_BED_LINE: String = "There is no camp bed here. You can only rest properly at home."

static func _db_open(db: Object) -> bool:
	return db != null and db.has_method("is_open") and bool(db.call("is_open"))

static func _get_config() -> Node:
	var ml := Engine.get_main_loop()
	return (ml as SceneTree).root.get_node_or_null("/root/Config") if (ml is SceneTree and (ml as SceneTree).root != null) else null

static func get_bag_cache_decay_days(override_days: int = -1) -> int:
	if override_days > 0: return override_days
	var cfg := _get_config()
	if cfg != null and "bag_cache_decay_game_days" in cfg and int(cfg.get("bag_cache_decay_game_days")) > 0:
		return int(cfg.get("bag_cache_decay_game_days"))
	return DEFAULT_DECAY_DAYS

static func _get_stamina_max() -> int:
	var cfg := _get_config()
	if cfg != null and "stamina_max" in cfg and int(cfg.get("stamina_max")) > 0: return int(cfg.get("stamina_max"))
	return WearinessRef._max_stamina()

static func _get_waypost_bed_restore() -> int:
	var cfg := _get_config()
	if cfg != null and "stamina_waypost_bed_restore" in cfg and int(cfg.get("stamina_waypost_bed_restore")) > 0:
		return int(cfg.get("stamina_waypost_bed_restore"))
	return int(WearinessRef.load_tuning().get("stamina_waypost_bed_restore", WearinessRef.DEFAULT_WAYPOST_BED_RESTORE))

static func encode_interior_floor(interior_id: String, floor_id: String = "") -> String:
	var ci := interior_id.strip_edges()
	if ci.is_empty() or ci.find("|") >= 0: return ci
	var cf := floor_id.strip_edges()
	return ci if cf.is_empty() else ("%s|%s" % [ci, cf])

static func parse_interior_floor(encoded: String) -> Dictionary:
	var clean := encoded.strip_edges()
	if clean.is_empty(): return {"interior_id": "", "floor_id": ""}
	var sep := clean.find("|")
	if sep < 0: return {"interior_id": clean, "floor_id": ""}
	return {"interior_id": clean.substr(0, sep).strip_edges(), "floor_id": clean.substr(sep + 1).strip_edges()}

static func parse_cache_items(cache: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if cache.is_empty(): return out
	var raw_v: Variant = cache.get("items", null)
	if raw_v == null:
		var s := str(cache.get("items_json", "[]")).strip_edges()
		if not s.is_empty(): raw_v = JSON.parse_string(s)
	if not (raw_v is Array): return out
	for entry_v in (raw_v as Array):
		if not (entry_v is Dictionary): continue
		var d: Dictionary = entry_v as Dictionary
		var iid := int(d.get("item_id", 0)); var pid := int(d.get("pocket_id", d.get("pocket", -1))); var qty := int(d.get("qty", 0))
		if iid > 0 and pid >= 0 and qty > 0: out.append({"item_id": iid, "pocket_id": pid, "qty": mini(MAX_ITEM_STACK, qty)})
	return out

static func _merge_item_lists(base_items: Array, extra_items: Array) -> Array[Dictionary]:
	var by_key: Dictionary = {}
	for src in [base_items, extra_items]:
		for entry_v in (src as Array):
			if not (entry_v is Dictionary): continue
			var d: Dictionary = entry_v as Dictionary
			var iid := int(d.get("item_id", 0)); var pid := int(d.get("pocket_id", d.get("pocket", -1))); var qty := int(d.get("qty", 0))
			if iid <= 0 or pid < 0 or pid == KEY_ITEM_POCKET or qty <= 0: continue
			var k := "%d:%d" % [pid, iid]
			var prev: Dictionary = by_key.get(k, {"item_id": iid, "pocket_id": pid, "qty": 0})
			prev["qty"] = mini(MAX_ITEM_STACK, int(prev["qty"]) + qty); by_key[k] = prev
	var out: Array[Dictionary] = []
	for v in by_key.values(): out.append(v as Dictionary)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["item_id"]) < int(b["item_id"]) if int(a["item_id"]) != int(b["item_id"]) else int(a["pocket_id"]) < int(b["pocket_id"])
	)
	return out

static func is_party_blacked_out(db: Object) -> bool:
	if not _db_open(db): return false
	var party: Array = db.call("get_party") as Array
	return not party.is_empty() and PcBoxServiceRef.count_able_in_party(party) <= 0

static func heal_pokemon_instance(inst: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, species_lookup: Callable = Callable()) -> bool:
	if inst == null: return false
	var sp_data: Dictionary = {}
	if species_lookup.is_valid():
		var looked: Variant = species_lookup.call(int(inst.get("dex")))
		if looked is Dictionary: sp_data = looked as Dictionary
	var max_hp := 1
	if inst.has_method("recalc_stats"):
		var st_d: Variant = inst.call("recalc_stats", sp_data, cache_dir)
		if st_d is Dictionary: max_hp = maxi(1, int((st_d as Dictionary).get("hp", 1)))
	elif inst.has_method("get_max_hp"):
		max_hp = maxi(1, int(inst.call("get_max_hp", sp_data, cache_dir)))
	inst.set("current_hp", max_hp); inst.set("status", StatsRef.STATUS_NONE); inst.set("sleep_turns", 0)
	inst.set("stamina", _get_stamina_max()); inst.set("recoil_damage_taken", 0)
	var moves_v: Variant = inst.get("moves")
	if moves_v is Array:
		for m_v in (moves_v as Array):
			if m_v is Dictionary:
				var md: Dictionary = m_v as Dictionary
				var mpp := maxi(1, int(md.get("pp_max", md.get("pp", 10))))
				md["pp_max"] = mpp; md["pp"] = mpp
	return true

## Home Safehouse full rest — the ONLY full heal in the game; resets trip_progress streak to 0.
static func rest_at_home(db: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, species_lookup: Callable = Callable()) -> Dictionary:
	if not _db_open(db): return {"ok": false, "reason": "database_not_open", "healed_count": 0, "party_size": 0, "trip_streak_reset": false, "message": ""}
	var party: Array = db.call("get_party") as Array
	var own_tx: bool = not bool(db.get("_in_transaction"))
	if own_tx and not bool(db.call("begin_transaction")): return {"ok": false, "reason": "tx_begin_failed", "healed_count": 0, "party_size": party.size(), "trip_streak_reset": false, "message": ""}
	var ok := true; var healed := 0
	for p_v in party:
		if not (p_v is Object): continue
		heal_pokemon_instance(p_v as Object, cache_dir, species_lookup)
		if not bool(db.call("save_pokemon_instance", p_v)): ok = false; break
		healed += 1
	if ok and db.has_method("set_trip_progress"): ok = bool(db.call("set_trip_progress", 0, 0))
	if own_tx:
		if ok: ok = bool(db.call("commit_transaction"))
		else: db.call("rollback_transaction")
	if not ok: return {"ok": false, "reason": "db_write_failed", "healed_count": 0, "party_size": party.size(), "trip_streak_reset": false, "message": ""}
	if party.is_empty(): return {"ok": true, "reason": "empty_party", "healed_count": 0, "party_size": 0, "trip_streak_reset": true, "message": REST_EMPTY_PARTY_MESSAGE}
	return {"ok": true, "reason": "", "healed_count": healed, "party_size": party.size(), "trip_streak_reset": true, "message": REST_HEALED_MESSAGE}

static func blackout_lines(dropped_bag: bool, decay_days: int = -1) -> Array[String]:
	var lines: Array[String] = [BLACKOUT_LINE_1, BLACKOUT_LINE_2]
	if dropped_bag: lines.append(BLACKOUT_LINE_3_TEMPLATE % get_bag_cache_decay_days(decay_days))
	return lines

## Decision 118 blackout: drops non-pocket-8 items at exact tile/indoor floor, purges expired cache, merges surviving cache (cap 999), heals at Home, resets streak.
static func blackout_to_home(db: Object, ctx: Dictionary = {}, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, species_lookup: Callable = Callable()) -> Dictionary:
	if not _db_open(db): return {"ok": false, "reason": "database_not_open", "wake_destination": "home", "lines": [], "cache_written": false}
	var area_id := str(ctx.get("area_id", "")).strip_edges()
	var place_id := str(ctx.get("place_id", "")).strip_edges()
	if place_id.is_empty() and not area_id.is_empty():
		place_id = NeighbourhoodsRef.place_id_from_area(area_id)
	if place_id.is_empty():
		printerr("[PLACE MISSING] ExpeditionRecovery.blackout_to_home")
		return {"ok": false, "reason": "place_missing", "wake_destination": "home", "lines": [], "cache_written": false}
	if area_id.is_empty():
		area_id = NeighbourhoodsRef.camp_area_id(place_id)
	var encoded_interior := encode_interior_floor(str(ctx.get("interior_id", "")), str(ctx.get("floor_id", "")))
	var tile_x := int(ctx.get("tile_x", 0)); var tile_y := int(ctx.get("tile_y", 0))
	var game_day := maxi(0, int(ctx.get("game_day", 1))); var decay_days := get_bag_cache_decay_days(int(ctx.get("decay_days", -1)))
	var own_tx: bool = not bool(db.get("_in_transaction"))
	if own_tx and not bool(db.call("begin_transaction")): return {"ok": false, "reason": "tx_begin_failed", "wake_destination": "home", "lines": [], "cache_written": false}
	var ok := true; var expired_previous := false; var merged_previous := false; var existing_items: Array[Dictionary] = []
	var prev_cache: Dictionary = db.call("get_bag_cache") as Dictionary
	if not prev_cache.is_empty():
		if game_day - int(prev_cache.get("dropped_game_day", 0)) >= decay_days:
			ok = bool(db.call("clear_bag_cache")); expired_previous = true
		else:
			existing_items = parse_cache_items(prev_cache)
	var newly_dropped: Array[Dictionary] = []; var kept_key_stacks := 0
	if ok:
		for row_v in (db.call("get_all_inventory") as Array):
			if not (row_v is Dictionary): continue
			var row: Dictionary = row_v as Dictionary
			var pid := int(row.get("pocket", -1)); var iid := int(row.get("item_id", 0)); var qty := int(row.get("qty", 0))
			if iid <= 0 or pid < 0 or qty <= 0: continue
			if pid == KEY_ITEM_POCKET: kept_key_stacks += 1; continue
			newly_dropped.append({"item_id": iid, "pocket_id": pid, "qty": qty})
			if not bool(db.call("set_inventory_item", pid, iid, 0)): ok = false; break
	var merged_items := _merge_item_lists(existing_items, newly_dropped)
	if not existing_items.is_empty() and not merged_items.is_empty(): merged_previous = true
	var cache_written := false; var saved_cache: Dictionary = {}
	if ok:
		if not merged_items.is_empty():
			ok = bool(db.call("save_bag_cache", {"place_id": place_id, "area_id": area_id, "interior_id": encoded_interior, "tile_x": tile_x, "tile_y": tile_y, "dropped_game_day": game_day, "items": merged_items}))
			if ok:
				cache_written = true; saved_cache = db.call("get_bag_cache") as Dictionary
				if db.has_method("delete_db_meta"): db.call("delete_db_meta", EXPIRED_NOTICE_META_KEY)
		elif not prev_cache.is_empty():
			ok = bool(db.call("clear_bag_cache"))
	var heal_res: Dictionary = {}
	if ok: heal_res = rest_at_home(db, cache_dir, species_lookup); ok = bool(heal_res.get("ok", false))
	if ok:
		if db.has_method("delete_db_meta"): db.call("delete_db_meta", "last_place")
		if db.has_method("clear_player_session_place"): ok = bool(db.call("clear_player_session_place"))
	if own_tx:
		if ok: ok = bool(db.call("commit_transaction"))
		else: db.call("rollback_transaction")
	if not ok: return {"ok": false, "reason": "db_write_failed", "wake_destination": "home", "lines": [], "cache_written": false}
	var dropped_total := 0
	for it in merged_items: dropped_total += int(it.get("qty", 0))
	return {
		"ok": true, "reason": "", "wake_destination": "home", "lines": blackout_lines(cache_written, decay_days),
		"healed_count": int(heal_res.get("healed_count", 0)), "party_size": int(heal_res.get("party_size", 0)),
		"trip_streak_reset": true, "cache_written": cache_written, "dropped_count": dropped_total,
		"dropped_stacks": merged_items.size(), "newly_dropped_stacks": newly_dropped.size(), "kept_key_stacks": kept_key_stacks,
		"merged_previous": merged_previous, "expired_previous": expired_previous, "bag_cache": saved_cache,
	}

static func check_bag_cache_expiry(db: Object, current_game_day: int, decay_days_override: int = -1, defer_notice_for_map: bool = false) -> Dictionary:
	if not _db_open(db): return {"had_cache": false, "expired": false, "days_remaining": 0, "cache": {}, "message": ""}
	var cache: Dictionary = db.call("get_bag_cache") as Dictionary
	if cache.is_empty(): return {"had_cache": false, "expired": false, "days_remaining": 0, "cache": {}, "message": ""}
	var d_days := get_bag_cache_decay_days(decay_days_override); var elapsed := current_game_day - int(cache.get("dropped_game_day", 0))
	if elapsed >= d_days:
		db.call("clear_bag_cache")
		if defer_notice_for_map and db.has_method("set_db_meta"): db.call("set_db_meta", EXPIRED_NOTICE_META_KEY, "1")
		return {"had_cache": true, "expired": true, "days_remaining": 0, "cache": {}, "message": BAG_CACHE_EXPIRED_LINE}
	return {"had_cache": true, "expired": false, "days_remaining": maxi(1, d_days - maxi(0, elapsed)), "cache": cache, "message": ""}

static func consume_pending_expiry_notice(db: Object) -> String:
	if not _db_open(db) or not db.has_method("get_db_meta") or not db.has_method("delete_db_meta"): return ""
	if str(db.call("get_db_meta", EXPIRED_NOTICE_META_KEY, "")).strip_edges().is_empty(): return ""
	db.call("delete_db_meta", EXPIRED_NOTICE_META_KEY)
	return BAG_CACHE_EXPIRED_LINE

static func recover_bag_cache(db: Object, current_game_day: int = -1, decay_days_override: int = -1) -> Dictionary:
	if not _db_open(db): return {"ok": false, "reason": "database_not_open", "recovered_stacks": 0, "recovered_total": 0, "overflow_total": 0, "message": ""}
	var cache: Dictionary = db.call("get_bag_cache") as Dictionary
	if cache.is_empty(): return {"ok": false, "reason": "no_cache", "recovered_stacks": 0, "recovered_total": 0, "overflow_total": 0, "message": ""}
	if current_game_day >= 0 and bool(check_bag_cache_expiry(db, current_game_day, decay_days_override, false).get("expired", false)):
		return {"ok": false, "reason": "expired", "expired": true, "recovered_stacks": 0, "recovered_total": 0, "overflow_total": 0, "message": BAG_CACHE_EXPIRED_LINE}
	var items := parse_cache_items(cache); var own_tx: bool = not bool(db.get("_in_transaction"))
	if own_tx and not bool(db.call("begin_transaction")): return {"ok": false, "reason": "tx_begin_failed", "recovered_stacks": 0, "recovered_total": 0, "overflow_total": 0, "message": ""}
	var ok := true; var recovered_total := 0; var overflow_total := 0; var recovered_items: Array[Dictionary] = []
	for it in items:
		var iid := int(it["item_id"]); var pid := int(it["pocket_id"]); var qty := int(it["qty"])
		var cur := int(db.call("get_inventory_qty", iid, pid)); var next_qty := mini(MAX_ITEM_STACK, cur + qty)
		var added := maxi(0, next_qty - cur); var overflow := maxi(0, qty - added)
		if not bool(db.call("set_inventory_item", pid, iid, next_qty)): ok = false; break
		recovered_total += added; overflow_total += overflow
		recovered_items.append({"item_id": iid, "pocket_id": pid, "added": added, "overflow": overflow, "qty_after": next_qty})
	if ok: ok = bool(db.call("clear_bag_cache"))
	if own_tx:
		if ok: ok = bool(db.call("commit_transaction"))
		else: db.call("rollback_transaction")
	if not ok: return {"ok": false, "reason": "db_write_failed", "recovered_stacks": 0, "recovered_total": 0, "overflow_total": 0, "message": ""}
	return {
		"ok": true, "reason": "", "recovered_items": recovered_items, "recovered_stacks": recovered_items.size(),
		"recovered_total": recovered_total, "overflow_total": overflow_total,
		"message": BAG_CACHE_RECOVERED_OVERFLOW_LINE if overflow_total > 0 else BAG_CACHE_RECOVERED_LINE,
	}

static func has_rested_at_camp_bed_today(db: Object, place_id: String, game_day: int) -> bool:
	if not _db_open(db): return false
	var cp := place_id.strip_edges()
	if cp.is_empty():
		printerr("[PLACE MISSING] ExpeditionRecovery.has_rested_at_camp_bed_today")
		return false
	return bool(db.call("has_waypost_bed_rested", cp, maxi(0, game_day)))

## Waypost camp bed (+50 stamina ONLY via Weariness.rest_at_waypost, once/day/place, clock & streak untouched).
static func rest_at_camp_bed(db: Object, place_id: String, game_day: int) -> Dictionary:
	if not _db_open(db): return {"ok": false, "reason": "database_not_open", "updated_count": 0, "restored_total": 0, "clock_advanced": 0, "trip_streak_preserved": true, "message": ""}
	var cp := place_id.strip_edges()
	if cp.is_empty():
		printerr("[PLACE MISSING] ExpeditionRecovery.rest_at_camp_bed")
		return {"ok": false, "reason": "place_missing", "updated_count": 0, "restored_total": 0, "clock_advanced": 0, "trip_streak_preserved": true, "message": ""}
	var day := maxi(0, game_day); var cap := _get_stamina_max(); var amt := _get_waypost_bed_restore()
	var probe := WearinessRef.rest_at_waypost(0, cp, false, cap, amt)
	if not bool(probe.get("ok", false)) and str(probe.get("reason", "")) == "no_bed_in_park":
		return {"ok": false, "reason": "no_bed_in_park", "updated_count": 0, "restored_total": 0, "clock_advanced": 0, "trip_streak_preserved": true, "message": CAMP_BED_NO_BED_LINE}
	if bool(db.call("has_waypost_bed_rested", cp, day)):
		return {"ok": false, "reason": "already_rested_today", "updated_count": 0, "restored_total": 0, "clock_advanced": 0, "trip_streak_preserved": true, "message": CAMP_BED_ALREADY_USED_LINE}
	var party: Array = db.call("get_party") as Array
	if party.is_empty(): return {"ok": false, "reason": "empty_party", "updated_count": 0, "restored_total": 0, "clock_advanced": 0, "trip_streak_preserved": true, "message": REST_EMPTY_PARTY_MESSAGE}
	var own_tx: bool = not bool(db.get("_in_transaction"))
	if own_tx and not bool(db.call("begin_transaction")): return {"ok": false, "reason": "tx_begin_failed", "updated_count": 0, "restored_total": 0, "clock_advanced": 0, "trip_streak_preserved": true, "message": ""}
	var ok := true; var updated := 0; var restored_total := 0
	for p_v in party:
		if not (p_v is Object): continue
		var mon := p_v as Object
		var wr := WearinessRef.rest_at_waypost(int(mon.get("stamina")), cp, false, cap, amt)
		if not bool(wr.get("ok", false)): ok = false; break
		mon.set("stamina", int(wr["stamina"]))
		if not bool(db.call("save_pokemon_instance", mon)): ok = false; break
		updated += 1; restored_total += int(wr.get("restored", 0))
	if ok: ok = bool(db.call("record_waypost_bed_rest", cp, day))
	if own_tx:
		if ok: ok = bool(db.call("commit_transaction"))
		else: db.call("rollback_transaction")
	if not ok: return {"ok": false, "reason": "db_write_failed", "updated_count": 0, "restored_total": 0, "clock_advanced": 0, "trip_streak_preserved": true, "message": ""}
	return {"ok": true, "reason": "", "updated_count": updated, "party_size": party.size(), "restored_total": restored_total, "clock_advanced": 0, "trip_streak_preserved": true, "message": CAMP_BED_RESTED_LINE}
