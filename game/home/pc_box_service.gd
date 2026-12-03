class_name PcBoxService
extends RefCounted

## game/home/pc_box_service.gd — Headless 18x30 PC Box & Stranded-Rule Service (Item 131, Phase 6 P6-1)
## Contract: docs/design_game_state_and_models.md:63,70,
##           docs/design_creatures_and_battles.md:150-155,
##           docs/implementation_plan_encounters_and_catching.md §4.8.
## Uses Migration 8 DB APIs only (zero schema changes).

const MAX_PARTY_SIZE: int = 6
const PC_BOX_COUNT: int = 18
const PC_BOX_SLOTS: int = 30
const TOTAL_CAPACITY: int = 546
const DEFAULT_BASE_ACCESS_METERS: float = 500.0


static func _base_access_meters() -> float:
	var ml := Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		var cfg := (ml as SceneTree).root.get_node_or_null("/root/Config")
		if cfg != null and "base_access_meters" in cfg:
			return float(cfg.get("base_access_meters"))
	return DEFAULT_BASE_ACCESS_METERS


static func can_withdraw_or_swap(at_home: bool, distance_to_home_m: float = -1.0, pc_sealed: bool = false) -> bool:
	if pc_sealed or not at_home:
		return false
	if distance_to_home_m >= 0.0:
		return distance_to_home_m <= _base_access_meters()
	return true


static func count_able_in_party(party: Array) -> int:
	var able := 0
	for p in party:
		if p is Object and int((p as Object).get("current_hp")) > 0:
			able += 1
		elif p is Dictionary and int((p as Dictionary).get("current_hp", 0)) > 0:
			able += 1
	return able


static func has_storage_space(db) -> Dictionary:
	if db == null or not db.is_open():
		return {"ok": false, "party_count": 0, "has_party_space": false, "has_box_space": false, "next_box_slot": {"ok": false, "box_index": -1, "box_slot": -1}}
	var party: Array = db.get_party()
	var has_party := party.size() < MAX_PARTY_SIZE
	var next_box: Dictionary = db.find_first_free_pc_slot()
	var has_box := bool(next_box.get("ok", false))
	return {
		"ok": has_party or has_box,
		"party_count": party.size(),
		"has_party_space": has_party,
		"has_box_space": has_box,
		"next_box_slot": next_box,
	}


static func _begin_tx(db) -> Dictionary:
	if db == null or not db.is_open():
		return {"ok": false, "owned": false, "reason": "database_not_open"}
	if bool(db.get("_in_transaction")):
		return {"ok": true, "owned": false, "reason": ""}
	if not db.begin_transaction():
		return {"ok": false, "owned": false, "reason": "tx_begin_failed"}
	return {"ok": true, "owned": true, "reason": ""}


static func _end_tx(db, owned: bool, ok: bool) -> bool:
	if not owned:
		return ok
	if ok:
		return db.commit_transaction()
	db.rollback_transaction()
	return false


static func _find_boxed_at(db, box_index: int, box_slot: int) -> RefCounted:
	if box_index < 0 or box_index >= PC_BOX_COUNT or box_slot < 0 or box_slot >= PC_BOX_SLOTS:
		return null
	for mon in db.get_pc_box(box_index):
		if mon is Object and int((mon as Object).get("box_slot")) == box_slot:
			return mon
	return null


static func _find_free_slot_in_box(db, box_index: int) -> int:
	if box_index < 0 or box_index >= PC_BOX_COUNT:
		return -1
	var used := {}
	for mon in db.get_pc_box(box_index):
		if mon is Object:
			used[int((mon as Object).get("box_slot"))] = true
	for s in range(PC_BOX_SLOTS):
		if not used.has(s):
			return s
	return -1


static func deposit_from_party(db, party_slot: int, target_box: int = -1, target_slot: int = -1) -> Dictionary:
	if db == null or not db.is_open():
		return {"ok": false, "reason": "database_not_open"}
	var party: Array = db.get_party()
	if party_slot < 0 or party_slot >= party.size():
		return {"ok": false, "reason": "invalid_party_slot"}
	if party.size() <= 1:
		return {"ok": false, "reason": "cannot_leave_zero_able"}

	var remaining_uids: Array[String] = []
	var remaining_able := 0
	var dep_uid := ""
	for i in range(party.size()):
		var mon: Object = party[i]
		var uid_s := str(mon.get("uid"))
		if i == party_slot:
			dep_uid = uid_s
		else:
			remaining_uids.append(uid_s)
			if int(mon.get("current_hp")) > 0:
				remaining_able += 1
	if remaining_able <= 0:
		return {"ok": false, "reason": "cannot_leave_zero_able"}

	var bi := target_box
	var bs := target_slot
	if bi >= 0 and bs >= 0:
		if bi >= PC_BOX_COUNT or bs >= PC_BOX_SLOTS:
			return {"ok": false, "reason": "invalid_box_slot"}
		if _find_boxed_at(db, bi, bs) != null:
			return {"ok": false, "reason": "box_slot_occupied"}
	elif bi >= 0:
		if bi >= PC_BOX_COUNT:
			return {"ok": false, "reason": "invalid_box_slot"}
		bs = _find_free_slot_in_box(db, bi)
		if bs < 0:
			return {"ok": false, "reason": "box_full"}
	else:
		var free_pc: Dictionary = db.find_first_free_pc_slot()
		if not bool(free_pc.get("ok", false)):
			return {"ok": false, "reason": "pc_boxes_full"}
		bi = int(free_pc["box_index"])
		bs = int(free_pc["box_slot"])

	var tx := _begin_tx(db)
	if not bool(tx["ok"]):
		return {"ok": false, "reason": str(tx["reason"])}
	var ok: bool = db.set_pc_box_slot(bi, bs, dep_uid) and db.set_party_slots(remaining_uids)
	if not _end_tx(db, bool(tx["owned"]), ok) or not ok:
		return {"ok": false, "reason": "db_write_failed"}
	return {"ok": true, "reason": "", "uid": dep_uid, "box_index": bi, "box_slot": bs, "party_size": remaining_uids.size()}


static func withdraw_to_party(db, box_index: int, box_slot: int, at_home: bool, pc_sealed: bool = false) -> Dictionary:
	if not can_withdraw_or_swap(at_home, -1.0, pc_sealed):
		return {"ok": false, "reason": "pc_sealed" if pc_sealed else "stranded_not_at_home"}
	if db == null or not db.is_open():
		return {"ok": false, "reason": "database_not_open"}
	if box_index < 0 or box_index >= PC_BOX_COUNT or box_slot < 0 or box_slot >= PC_BOX_SLOTS:
		return {"ok": false, "reason": "invalid_box_slot"}
	var party_uids: Array[String] = db.get_party_uids()
	if party_uids.size() >= MAX_PARTY_SIZE:
		return {"ok": false, "reason": "party_full"}
	var boxed := _find_boxed_at(db, box_index, box_slot)
	if boxed == null:
		return {"ok": false, "reason": "box_slot_empty"}
	var box_uid := str(boxed.get("uid"))
	var next_uids := party_uids.duplicate()
	next_uids.append(box_uid)

	var tx := _begin_tx(db)
	if not bool(tx["ok"]):
		return {"ok": false, "reason": str(tx["reason"])}
	var ok: bool = db.set_party_slots(next_uids)
	if not _end_tx(db, bool(tx["owned"]), ok) or not ok:
		return {"ok": false, "reason": "db_write_failed"}
	return {"ok": true, "reason": "", "uid": box_uid, "party_slot": next_uids.size() - 1, "party_size": next_uids.size()}


static func swap_party_and_box(db, party_slot: int, box_index: int, box_slot: int, at_home: bool, pc_sealed: bool = false) -> Dictionary:
	if not can_withdraw_or_swap(at_home, -1.0, pc_sealed):
		return {"ok": false, "reason": "pc_sealed" if pc_sealed else "stranded_not_at_home"}
	if db == null or not db.is_open():
		return {"ok": false, "reason": "database_not_open"}
	var party: Array = db.get_party()
	if party_slot < 0 or party_slot >= party.size():
		return {"ok": false, "reason": "invalid_party_slot"}
	if box_index < 0 or box_index >= PC_BOX_COUNT or box_slot < 0 or box_slot >= PC_BOX_SLOTS:
		return {"ok": false, "reason": "invalid_box_slot"}
	var boxed := _find_boxed_at(db, box_index, box_slot)
	if boxed == null:
		return {"ok": false, "reason": "box_slot_empty"}

	var post_able := 1 if int(boxed.get("current_hp")) > 0 else 0
	for i in range(party.size()):
		if i != party_slot and int((party[i] as Object).get("current_hp")) > 0:
			post_able += 1
	if post_able <= 0:
		return {"ok": false, "reason": "cannot_leave_zero_able"}

	var party_uid := str((party[party_slot] as Object).get("uid"))
	var box_uid := str(boxed.get("uid"))
	var tx := _begin_tx(db)
	if not bool(tx["ok"]):
		return {"ok": false, "reason": str(tx["reason"])}
	# Move boxed mon into party_slot first (frees box slot), then place former party mon into that box slot.
	var ok: bool = db.set_party_slot(party_slot, box_uid) and db.set_pc_box_slot(box_index, box_slot, party_uid)
	if not _end_tx(db, bool(tx["owned"]), ok) or not ok:
		return {"ok": false, "reason": "db_write_failed"}
	return {"ok": true, "reason": "", "to_party_uid": box_uid, "to_box_uid": party_uid, "party_slot": party_slot, "box_index": box_index, "box_slot": box_slot}


static func move_within_boxes(db, from_box: int, from_slot: int, to_box: int, to_slot: int, at_home: bool, pc_sealed: bool = false) -> Dictionary:
	if not can_withdraw_or_swap(at_home, -1.0, pc_sealed):
		return {"ok": false, "reason": "pc_sealed" if pc_sealed else "stranded_not_at_home"}
	if db == null or not db.is_open():
		return {"ok": false, "reason": "database_not_open"}
	if from_box < 0 or from_box >= PC_BOX_COUNT or from_slot < 0 or from_slot >= PC_BOX_SLOTS or to_box < 0 or to_box >= PC_BOX_COUNT or to_slot < 0 or to_slot >= PC_BOX_SLOTS:
		return {"ok": false, "reason": "invalid_box_slot"}
	var src := _find_boxed_at(db, from_box, from_slot)
	if src == null:
		return {"ok": false, "reason": "source_slot_empty"}
	if from_box == to_box and from_slot == to_slot:
		return {"ok": true, "reason": "", "swapped": false, "uid": str(src.get("uid"))}
	var dst := _find_boxed_at(db, to_box, to_slot)
	var tx := _begin_tx(db)
	if not bool(tx["ok"]):
		return {"ok": false, "reason": str(tx["reason"])}
	var ok := false
	if dst == null:
		ok = db.set_pc_box_slot(to_box, to_slot, str(src.get("uid")))
	else:
		src.set("location", "pc_box")
		src.set("box_index", to_box)
		src.set("box_slot", to_slot)
		dst.set("location", "pc_box")
		dst.set("box_index", from_box)
		dst.set("box_slot", from_slot)
		ok = db.save_pokemon_instance(src) and db.save_pokemon_instance(dst)
	if not _end_tx(db, bool(tx["owned"]), ok) or not ok:
		return {"ok": false, "reason": "db_write_failed"}
	return {"ok": true, "reason": "", "swapped": dst != null, "uid": str(src.get("uid"))}


static func reorder_party(db, slot_a: int, slot_b: int) -> Dictionary:
	if db == null or not db.is_open():
		return {"ok": false, "reason": "database_not_open"}
	var uids: Array[String] = db.get_party_uids()
	if slot_a < 0 or slot_a >= uids.size() or slot_b < 0 or slot_b >= uids.size():
		return {"ok": false, "reason": "invalid_party_slot"}
	if slot_a == slot_b:
		return {"ok": true, "reason": "", "party_uids": uids}
	var tmp := uids[slot_a]
	uids[slot_a] = uids[slot_b]
	uids[slot_b] = tmp
	var ok: bool = db.set_party_slots(uids)
	return {"ok": ok, "reason": "" if ok else "db_write_failed", "party_uids": uids}


static func release_pokemon(db, uid: String, at_home: bool, pc_sealed: bool = false) -> Dictionary:
	if db == null or not db.is_open():
		return {"ok": false, "reason": "database_not_open"}
	var uid_s := uid.strip_edges()
	if uid_s.is_empty():
		return {"ok": false, "reason": "empty_uid"}
	var inst: RefCounted = db.load_pokemon_instance(uid_s)
	if inst == null:
		return {"ok": false, "reason": "pokemon_not_found"}
	var loc := str(inst.get("location"))
	if loc == "pc_box":
		if not can_withdraw_or_swap(at_home, -1.0, pc_sealed):
			return {"ok": false, "reason": "pc_sealed" if pc_sealed else "stranded_not_at_home"}
		var ok_b: bool = db.delete_pokemon_instance(uid_s)
		return {"ok": ok_b, "reason": "" if ok_b else "db_write_failed", "uid": uid_s, "previous_location": "pc_box"}

	var party: Array = db.get_party()
	var remaining_uids: Array[String] = []
	var remaining_able := 0
	for mon in party:
		var m_uid := str((mon as Object).get("uid"))
		if m_uid == uid_s:
			continue
		remaining_uids.append(m_uid)
		if int((mon as Object).get("current_hp")) > 0:
			remaining_able += 1
	if remaining_uids.is_empty() or remaining_able <= 0:
		return {"ok": false, "reason": "cannot_leave_zero_able"}

	var tx := _begin_tx(db)
	if not bool(tx["ok"]):
		return {"ok": false, "reason": str(tx["reason"])}
	var ok: bool = db.set_party_slots(remaining_uids) and db.delete_pokemon_instance(uid_s)
	if not _end_tx(db, bool(tx["owned"]), ok) or not ok:
		return {"ok": false, "reason": "db_write_failed"}
	return {"ok": true, "reason": "", "uid": uid_s, "previous_location": "party"}
