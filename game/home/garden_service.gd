class_name GardenService
extends RefCounted

## game/home/garden_service.gd — Home Berry Garden Logic (Item 191 / M253, Decisions 121 & 143).
## Contract: docs/agent_execution_guide.md §3.8c; docs/design_resources_and_base.md §3.
## Uses existing garden_plot table (db.gd:1339, plots 0..7) and WorldClock game day.

const AssetDBRef := preload("res://rom/asset_db.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")
const WorldClockRef := preload("res://world/world_clock.gd")

const PLOT_COUNT: int = 8
const COMMON_BERRY_MIN_ID: int = 126
const COMMON_BERRY_MAX_ID: int = 133
const COMMON_GROWTH_DAYS: int = 2
const RARE_GROWTH_DAYS: int = 3
const BASE_YIELD: int = 2


static func _db_open(db: Object) -> bool:
	return db != null and db.has_method("is_open") and bool(db.call("is_open"))


static func _begin_tx(db: Object) -> Dictionary:
	if not _db_open(db):
		return {"ok": false, "owned": false, "reason": "db_not_open"}
	if bool(db.get("_in_transaction")):
		return {"ok": true, "owned": false, "reason": ""}
	if not bool(db.call("begin_transaction")):
		return {"ok": false, "owned": false, "reason": str(db.get("last_error"))}
	return {"ok": true, "owned": true, "reason": ""}


static func _end_tx(db: Object, owned: bool, ok: bool) -> bool:
	if not owned:
		return ok
	if ok:
		return bool(db.call("commit_transaction"))
	db.call("rollback_transaction")
	return false


static func is_berry_item(item_id: int, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> bool:
	return item_id > 0 and FieldBagServiceRef.resolve_canonical_pocket(item_id, cache_dir) == 5


static func growth_days(berry_id: int) -> int:
	return COMMON_GROWTH_DAYS if (berry_id >= COMMON_BERRY_MIN_ID and berry_id <= COMMON_BERRY_MAX_ID) else RARE_GROWTH_DAYS


static func current_game_day(db: Object) -> int:
	if not _db_open(db):
		return 1
	var clk := WorldClockRef.new()
	clk.load_from_db(db)
	return maxi(1, clk.day_number())


static func plot_state(row: Dictionary, game_day: int) -> Dictionary:
	var p_idx := int(row.get("plot_index", -1))
	var berry_id := int(row.get("berry_item_id", 0))
	if row.is_empty() or berry_id <= 0:
		return {
			"plot_index": p_idx,
			"state": "empty",
			"berry_item_id": 0,
			"planted_game_day": 0,
			"growth_days_required": 0,
			"days_elapsed": 0,
			"days_left": 0,
			"water_count": 0,
			"last_watered_day": 0,
			"watered_today": false,
			"can_water": false,
			"can_pick": false,
			"yield_qty": 0,
		}
	var planted_day := int(row.get("planted_game_day", game_day))
	var req_days := int(row.get("growth_days_required", 0))
	if req_days <= 0:
		req_days = growth_days(berry_id)
	var elapsed := maxi(0, game_day - planted_day)
	var days_left := maxi(0, req_days - elapsed)
	var water_count := clampi(int(row.get("water_count", 0)), 0, req_days)
	var last_watered := int(row.get("last_watered_day", 0))
	var watered_today := (water_count > 0 and last_watered == game_day)
	var st := "ready" if days_left == 0 else ("planted" if elapsed == 0 else "growing")
	var can_water := (days_left > 0 and not watered_today and water_count < req_days)
	var can_pick := (days_left == 0)
	return {
		"plot_index": p_idx,
		"state": st,
		"berry_item_id": berry_id,
		"planted_game_day": planted_day,
		"growth_days_required": req_days,
		"days_elapsed": elapsed,
		"days_left": days_left,
		"water_count": water_count,
		"last_watered_day": last_watered,
		"watered_today": watered_today,
		"can_water": can_water,
		"can_pick": can_pick,
		"yield_qty": BASE_YIELD + water_count,
	}


static func get_all_plot_states(db: Object, game_day: int = -1) -> Array[Dictionary]:
	var gday := game_day if game_day > 0 else current_game_day(db)
	var by_idx: Dictionary = {}
	if _db_open(db) and db.has_method("get_all_garden_plots"):
		for rv in (db.call("get_all_garden_plots") as Array):
			if rv is Dictionary:
				var pi := int((rv as Dictionary).get("plot_index", -1))
				if pi >= 0 and pi < PLOT_COUNT:
					by_idx[pi] = rv as Dictionary
	var out: Array[Dictionary] = []
	for i in range(PLOT_COUNT):
		var row: Dictionary = by_idx.get(i, {"plot_index": i}) as Dictionary
		var st := plot_state(row, gday)
		st["plot_index"] = i
		out.append(st)
	return out


static func get_bag_berries(db: Object) -> Array[Dictionary]:
	if not _db_open(db):
		return []
	return FieldBagServiceRef.get_pocket_entries(db, FieldBagServiceRef.POCKET_BERRIES)


static func plant(db: Object, plot_index: int, berry_id: int, game_day: int = -1, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	if not _db_open(db) or plot_index < 0 or plot_index >= PLOT_COUNT:
		return {"ok": false, "reason": "invalid_plot"}
	if not is_berry_item(berry_id, cache_dir):
		return {"ok": false, "reason": "not_a_berry"}
	var existing: Dictionary = db.call("get_garden_plot", plot_index) as Dictionary
	if int(existing.get("berry_item_id", 0)) > 0:
		return {"ok": false, "reason": "plot_occupied"}
	if int(db.call("get_inventory_qty", berry_id, 5)) <= 0:
		return {"ok": false, "reason": "not_in_bag"}
	var gday := game_day if game_day > 0 else current_game_day(db)
	var req := growth_days(berry_id)
	var tx := _begin_tx(db)
	if not bool(tx["ok"]):
		return {"ok": false, "reason": str(tx["reason"])}
	var ok_op := bool(db.call("consume_inventory_item", berry_id, 1, 5)) and bool(db.call("upsert_garden_plot", plot_index, berry_id, gday, req, 0, 0))
	if not _end_tx(db, bool(tx["owned"]), ok_op):
		return {"ok": false, "reason": "db_commit_failed"}
	return {
		"ok": true,
		"plot_index": plot_index,
		"berry_item_id": berry_id,
		"planted_game_day": gday,
		"growth_days_required": req,
		"message": "You planted one {item:%d}." % berry_id,
	}


static func water(db: Object, plot_index: int, game_day: int = -1) -> Dictionary:
	if not _db_open(db) or plot_index < 0 or plot_index >= PLOT_COUNT:
		return {"ok": false, "reason": "invalid_plot"}
	var row: Dictionary = db.call("get_garden_plot", plot_index) as Dictionary
	var gday := game_day if game_day > 0 else current_game_day(db)
	var ps := plot_state(row, gday)
	var st := str(ps["state"])
	if st == "empty":
		return {"ok": false, "reason": "plot_empty"}
	if st == "ready":
		return {"ok": false, "reason": "already_ready"}
	if bool(ps["watered_today"]) or not bool(ps["can_water"]):
		return {"ok": false, "reason": "already_watered_today"}
	var next_w := int(ps["water_count"]) + 1
	var bid := int(ps["berry_item_id"])
	if not bool(db.call("upsert_garden_plot", plot_index, bid, int(ps["planted_game_day"]), int(ps["growth_days_required"]), next_w, gday)):
		return {"ok": false, "reason": "db_write_failed"}
	return {
		"ok": true,
		"plot_index": plot_index,
		"berry_item_id": bid,
		"water_count": next_w,
		"last_watered_day": gday,
		"message": "You watered the {item:%d}." % bid,
	}


static func format_pick_message(qty: int, berry_id: int) -> String:
	if qty == 1:
		return "You picked one {item:%d}." % berry_id
	return "You picked %d {items:%d}." % [qty, berry_id]


static func pick(db: Object, plot_index: int, game_day: int = -1, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	if not _db_open(db) or plot_index < 0 or plot_index >= PLOT_COUNT:
		return {"ok": false, "reason": "invalid_plot"}
	var row: Dictionary = db.call("get_garden_plot", plot_index) as Dictionary
	var gday := game_day if game_day > 0 else current_game_day(db)
	var ps := plot_state(row, gday)
	var st := str(ps["state"])
	if st == "empty":
		return {"ok": false, "reason": "plot_empty"}
	if st != "ready":
		return {"ok": false, "reason": "not_ready"}
	var bid := int(ps["berry_item_id"])
	var qty := int(ps["yield_qty"])
	var tx := _begin_tx(db)
	if not bool(tx["ok"]):
		return {"ok": false, "reason": str(tx["reason"])}
	var gr := FieldBagServiceRef.grant_item(db, bid, qty, cache_dir)
	var ok_op := bool(gr.get("ok", false)) and bool(db.call("clear_garden_plot", plot_index))
	if not _end_tx(db, bool(tx["owned"]), ok_op):
		return {"ok": false, "reason": "db_commit_failed"}
	return {
		"ok": true,
		"plot_index": plot_index,
		"berry_item_id": bid,
		"picked_qty": qty,
		"added": int(gr.get("added", qty)),
		"overflow": int(gr.get("overflow", 0)),
		"message": format_pick_message(qty, bid),
	}
