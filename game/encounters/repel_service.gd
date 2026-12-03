class_name RepelService
extends RefCounted
## game/encounters/repel_service.gd — Pure Repel Counter & Reuse Prompt Service (Item 118, §5.3; Phase 6 wiring)

const EncounterRollerRef := preload("res://encounters/encounter_roller.gd")
const ITEM_REPEL_100: int = 79
const ITEM_REPEL_200: int = 76
const ITEM_REPEL_250: int = 77
const REPEL_STEPS: Dictionary = {79: 100, 76: 200, 77: 250}

var steps_remaining: int = 0
var last_repel_item_id: int = 0

static func steps_for_item(item_id: int) -> int:
	return int(REPEL_STEPS.get(item_id, 0))

static func is_repel_item(item_id: int) -> bool:
	return REPEL_STEPS.has(item_id)

static func _bag_qty(bag: Dictionary, iid: int) -> int:
	return int(bag[iid]) if bag.has(iid) else int(bag.get(str(iid), 0))

func is_active() -> bool:
	return steps_remaining > 0

func activate(item_id: int, bag: Dictionary = {}, require_in_bag: bool = false) -> Dictionary:
	var steps := steps_for_item(item_id)
	if steps <= 0:
		return {"ok": false, "reason": "not_a_repel", "item_id": item_id, "steps_remaining": steps_remaining}
	if steps_remaining > 0:
		return {"ok": false, "reason": "already_active", "item_id": item_id, "steps_remaining": steps_remaining}
	var check_bag := require_in_bag or not bag.is_empty()
	var key: Variant = item_id if bag.has(item_id) else (str(item_id) if bag.has(str(item_id)) else null)
	if check_bag and (key == null or int(bag[key]) <= 0):
		return {"ok": false, "reason": "not_in_bag", "item_id": item_id, "steps_remaining": steps_remaining}
	if check_bag and key != null:
		bag[key] = int(bag[key]) - 1
	steps_remaining = steps
	last_repel_item_id = item_id
	return {"ok": true, "reason": "", "item_id": item_id, "steps_remaining": steps_remaining}

func on_step(bag: Dictionary = {}) -> Dictionary:
	if steps_remaining <= 0:
		return {"was_active": false, "steps_remaining": 0, "expired": false, "prompt_reuse": false, "reuse_item_id": 0}
	steps_remaining -= 1
	var expired := steps_remaining == 0
	var prompt_reuse := expired and last_repel_item_id > 0 and _bag_qty(bag, last_repel_item_id) > 0
	return {"was_active": true, "steps_remaining": steps_remaining, "expired": expired, "prompt_reuse": prompt_reuse, "reuse_item_id": last_repel_item_id if prompt_reuse else 0}

func confirm_reuse(bag: Dictionary) -> Dictionary:
	if last_repel_item_id <= 0:
		return {"ok": false, "reason": "no_previous_repel", "item_id": 0, "steps_remaining": steps_remaining}
	return activate(last_repel_item_id, bag, true)

func step_with_encounter_roller(step_ctx: Dictionary, bag: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var ctx := step_ctx.duplicate(false)
	ctx["repel_steps"] = steps_remaining
	var res := EncounterRollerRef.on_player_step(ctx, rng)
	var tick := on_step(bag)
	res["repel_steps_remaining"] = int(tick["steps_remaining"])
	res["repel_expired"] = bool(tick["expired"])
	res["prompt_reuse"] = bool(tick["prompt_reuse"])
	res["reuse_item_id"] = int(tick["reuse_item_id"])
	res["defer_repel_expiry"] = bool(tick["expired"]) and bool(res.get("triggered", false))
	return res

func to_dict() -> Dictionary:
	return {"last_repel_item_id": last_repel_item_id, "repel_steps_remaining": steps_remaining}

func from_dict(d: Dictionary) -> void:
	last_repel_item_id = int(d.get("last_repel_item_id", 0))
	steps_remaining = maxi(0, int(d.get("repel_steps_remaining", 0)))
