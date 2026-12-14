class_name TravelItemsService
extends RefCounted

## game/explore/travel_items_service.gd — Bicycle (item 427) & Exit Rope (item 78) Rules (Item 163 / M224 / P7-3)
## Contract: docs/agent_execution_guide.md §3.8, docs/design_resources_and_base.md §4,
##           docs/implementation_plan_exploration_and_quests.md §4.8

const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")

const BICYCLE_ITEM_ID: int = 427
const BICYCLE_POCKET_ID: int = 8
const EXIT_ROPE_ITEM_ID: int = 78
const EXIT_ROPE_POCKET_ID: int = 1

const EXIT_ROPE_OUTDOOR_REFUSED_LINE: String = "You can only use that inside a building."
const EXIT_ROPE_MISSING_LINE: String = "You do not have one left to use."
const EXIT_ROPE_NO_RETURN_LINE: String = "There is no doorway back from here."
const EXIT_ROPE_USED_LINE: String = "You followed the line back to the doorway outside."


static func has_bicycle(db: Object) -> bool:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")): return false
	return int(db.call("get_inventory_qty", BICYCLE_ITEM_ID, BICYCLE_POCKET_ID)) > 0


static func get_exit_rope_qty(db: Object) -> int:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")): return 0
	var p1 := int(db.call("get_inventory_qty", EXIT_ROPE_ITEM_ID, EXIT_ROPE_POCKET_ID))
	return p1 if p1 > 0 else int(db.call("get_inventory_qty", EXIT_ROPE_ITEM_ID))


static func _resolve_return_info(db: Object, ctx: Dictionary, iv: Node) -> Dictionary:
	var ret: Dictionary = {}
	if iv != null and is_instance_valid(iv) and "_return_info" in iv and iv.get("_return_info") is Dictionary:
		ret = (iv.get("_return_info") as Dictionary).duplicate(true)
	if ret.is_empty() and ctx.get("return_info") is Dictionary:
		ret = (ctx["return_info"] as Dictionary).duplicate(true)
	if ret.is_empty() and db != null and db.has_method("get_player_session"):
		var sess: Dictionary = db.call("get_player_session") as Dictionary
		var r_aid := str(sess.get("return_area_id", sess.get("area_id", ""))).strip_edges()
		if not r_aid.is_empty():
			var s_pid := str(sess.get("place_id", "")).strip_edges()
			if s_pid.is_empty(): s_pid = NeighbourhoodsRef.place_id_from_area(r_aid)
			ret = {"place_id": s_pid, "return_area_id": r_aid, "return_x": int(sess.get("return_x", sess.get("tile_x", 0))), "return_y": int(sess.get("return_y", sess.get("tile_y", 0)))}
	if str(ret.get("return_area_id", "")).strip_edges().is_empty() and iv != null and is_instance_valid(iv) and "_compiled" in iv and iv.get("_compiled") is Dictionary:
		ret["return_area_id"] = str((iv.get("_compiled") as Dictionary).get("area_id", "")).strip_edges()
	return ret


## Item 78 logic: inside an interior, consumes 1 and exits to that interior's exterior entrance door
## (never Home/Camp unless the interior is in Camp). Outdoors, refuses without consuming.
static func use_exit_rope(db: Object, ctx: Dictionary = {}) -> Dictionary:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return {"ok": false, "reason": "database_not_open", "consumed": false, "exited": false, "remaining_qty": 0, "message": ""}
	var iv: Node = ctx.get("interior_view", null) as Node
	var in_interior := bool(ctx.get("in_interior", false)) or (iv != null and is_instance_valid(iv)) or not str(ctx.get("interior_id", "")).strip_edges().is_empty()
	if not in_interior:
		return {"ok": false, "reason": "not_in_interior", "consumed": false, "exited": false, "remaining_qty": get_exit_rope_qty(db), "message": EXIT_ROPE_OUTDOOR_REFUSED_LINE}
	var p1_qty := int(db.call("get_inventory_qty", EXIT_ROPE_ITEM_ID, EXIT_ROPE_POCKET_ID))
	var any_qty := p1_qty if p1_qty > 0 else int(db.call("get_inventory_qty", EXIT_ROPE_ITEM_ID))
	if any_qty <= 0:
		return {"ok": false, "reason": "no_item", "consumed": false, "exited": false, "remaining_qty": 0, "message": EXIT_ROPE_MISSING_LINE}
	var ret := _resolve_return_info(db, ctx, iv)
	var ret_area := str(ret.get("return_area_id", "")).strip_edges()
	if ret_area.is_empty():
		return {"ok": false, "reason": "missing_return_door", "consumed": false, "exited": false, "remaining_qty": any_qty, "message": EXIT_ROPE_NO_RETURN_LINE}
	var place_id := str(ret.get("place_id", "")).strip_edges()
	if place_id.is_empty(): place_id = NeighbourhoodsRef.place_id_from_area(ret_area)
	if place_id.is_empty():
		printerr("[PLACE MISSING] TravelItemsService.use_exit_rope")
		return {"ok": false, "reason": "place_missing", "consumed": false, "exited": false, "remaining_qty": any_qty, "message": EXIT_ROPE_NO_RETURN_LINE}
	var used_pocket := EXIT_ROPE_POCKET_ID if p1_qty > 0 else -1
	if not bool(db.call("consume_inventory_item", EXIT_ROPE_ITEM_ID, 1, used_pocket)):
		return {"ok": false, "reason": "consume_failed", "consumed": false, "exited": false, "remaining_qty": get_exit_rope_qty(db), "message": EXIT_ROPE_MISSING_LINE}
	var ret_x := int(ret.get("return_x", 0)); var ret_y := int(ret.get("return_y", 0))
	ret["place_id"] = place_id
	if iv != null and is_instance_valid(iv) and iv.has_signal("exit_requested"):
		iv.emit_signal("exit_requested", ret.duplicate(true))
	elif db.has_method("save_player_session"):
		db.call("save_player_session", {"place_id": place_id, "area_id": ret_area, "tile_x": ret_x, "tile_y": ret_y, "facing": "S", "interior_id": "", "interior_floor": 0, "interior_x": 0, "interior_y": 0, "return_area_id": "", "return_x": 0, "return_y": 0, "route_origin_area_id": "", "active_route_id": "", "route_time_accum_milli": 0, "route_time_charged_min": 0})
	return {"ok": true, "reason": "", "consumed": true, "exited": true, "remaining_qty": get_exit_rope_qty(db), "place_id": place_id, "return_area_id": ret_area, "return_x": ret_x, "return_y": ret_y, "return_info": ret, "message": EXIT_ROPE_USED_LINE}
