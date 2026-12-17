class_name FieldBagService
extends RefCounted

## game/inventory/field_bag_service.gd — Unified 6-Pocket Field Bag, Pickup Grants & Back-Grant (Item 162 / P7-2)
## Contract: docs/agent_execution_guide.md §3.7; Phase 7 plan §4.6; design_resources_and_base.md §2.

const AssetDBRef := preload("res://rom/asset_db.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")
const CatchRef := preload("res://battle/catch.gd")
const WearinessRef := preload("res://battle/weariness.gd")
const RepelServiceRef := preload("res://encounters/repel_service.gd")
const MintsRef := preload("res://creatures/mints.gd")
const StatsRef := preload("res://creatures/stats.gd")
const EmeraldYesNoPromptRef := preload("res://ui/emerald_yes_no_prompt.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const InteriorMapRef := preload("res://world/interior/interior_map.gd")
const MapConstantsRef := preload("res://world/map_constants.gd")

const MAX_STACK: int = 999
const FLAG_PICKUPS_GRANTED_V1: String = "pickups_granted_v1"
const FLAG_MOVE_SCROLL_533: String = "move_scroll_533"

const POCKET_ITEMS: String = "items"
const POCKET_MEDICINE: String = "medicine"
const POCKET_BALLS: String = "balls"
const POCKET_TMS: String = "tms"
const POCKET_BERRIES: String = "berries"
const POCKET_KEY_ITEMS: String = "key_items"

const UI_POCKET_ORDER: Array[String] = [POCKET_ITEMS, POCKET_MEDICINE, POCKET_BALLS, POCKET_TMS, POCKET_BERRIES, POCKET_KEY_ITEMS]
const UI_POCKET_LABELS: Dictionary = {
	POCKET_ITEMS: "Items", POCKET_MEDICINE: "Medicine", POCKET_BALLS: "Balls",
	POCKET_TMS: "TMs & HMs", POCKET_BERRIES: "Berries", POCKET_KEY_ITEMS: "Key Items",
}
const UI_POCKET_TO_PACK_POCKETS: Dictionary = {
	POCKET_ITEMS: [1], POCKET_MEDICINE: [2, 7], POCKET_BALLS: [3],
	POCKET_TMS: [4], POCKET_BERRIES: [5], POCKET_KEY_ITEMS: [8],
}
const OUTDOOR_BALL_ITEM_IDS: Array[int] = [17, 26, 4, 3, 18, 78, 79, 28]
const STAMINA_SNACK_ITEMS: Array[int] = [30, 31, 32, 33, 34, 35, 43]
const EV_VITAMIN_STAT_INDEX: Dictionary = {45: 0, 46: 1, 47: 2, 48: 5, 49: 3, 52: 4}
const EV_VITAMIN_GAIN: int = 10
const EV_STAT_CAP: int = 252
const EV_TOTAL_CAP: int = 510
const EVOLUTION_HELD_ITEM_IDS: Array[int] = [
	110, 212, 229, 298, 299, 300, 301, 302, 580, 686, 687,
	1167, 1168, 1169, 1170, 1171, 1172, 1173,
]

static var _token_rx: RegEx = null
static var _pickup_index_loaded: bool = false
static var _pickup_index: Dictionary = {}
static var _en_name_to_id_by_dir: Dictionary = {}

static func _begin_tx(db: Object) -> Dictionary:
	if db == null or not bool(db.call("is_open")): return {"ok": false, "owned": false, "reason": "db_not_open"}
	if bool(db.get("_in_transaction")): return {"ok": true, "owned": false, "reason": ""}
	if not bool(db.call("begin_transaction")): return {"ok": false, "owned": false, "reason": str(db.get("last_error"))}
	return {"ok": true, "owned": true, "reason": ""}

static func _end_tx(db: Object, owned: bool, ok: bool) -> bool:
	if not owned: return ok
	if ok: return bool(db.call("commit_transaction"))
	db.call("rollback_transaction")
	return false

static func ui_pocket_for_pack_pocket(pack_pocket_id: int) -> String:
	match pack_pocket_id:
		2, 7: return POCKET_MEDICINE
		3: return POCKET_BALLS
		4: return POCKET_TMS
		5: return POCKET_BERRIES
		8: return POCKET_KEY_ITEMS
		_: return POCKET_ITEMS

static func fallback_pocket_for_item(item_id: int) -> int:
	if CatchRef.is_ball_item(item_id): return 3
	if BagActionsRef.HP_HEAL_AMOUNTS.has(item_id) or BagActionsRef.STATUS_CURE_MAP.has(item_id) \
			or BagActionsRef.REVIVE_ITEMS.has(item_id) or BagActionsRef.PP_ITEMS.has(item_id) \
			or (item_id >= 44 and item_id <= 54) or MintsRef.is_mint_item(item_id):
		return 2
	if BagActionsRef.STAT_BOOST_MAP.has(item_id) or item_id == 55 or item_id == 56: return 7
	if AssetDBRef.item_has_flag(item_id, "berry") or (item_id >= 126 and item_id <= 189) or item_id == 724 or item_id == 725: return 5
	if item_id == 427: return 8
	if (item_id >= 305 and item_id <= 404) or (item_id >= 659 and item_id <= 661) or (item_id >= 745 and item_id <= 749) or (item_id >= 1188 and item_id <= 1288) or (item_id >= 1944 and item_id <= 2014) or (item_id >= 2161 and item_id <= 2218): return 4
	return 1

static func resolve_canonical_pocket(item_id: int, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> int:
	if item_id <= 0: return 1
	var pid: int = int(AssetDBRef.item(item_id, cache_dir).get("pocket_id", 0))
	return pid if pid > 0 else fallback_pocket_for_item(item_id)

static func is_holdable_item(item_id: int, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> bool:
	if item_id <= 0: return false
	var pid: int = resolve_canonical_pocket(item_id, cache_dir)
	if pid in [3, 4, 7, 8]: return false
	return (not AssetDBRef.item_meta(item_id).is_empty()) or EVOLUTION_HELD_ITEM_IDS.has(item_id)

static func get_pocket_entries(db: Object, ui_pocket: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if db == null or not bool(db.call("is_open")) or not UI_POCKET_TO_PACK_POCKETS.has(ui_pocket): return out
	for p_v in (UI_POCKET_TO_PACK_POCKETS[ui_pocket] as Array):
		var p_id: int = int(p_v)
		for row_v in (db.call("get_inventory_pocket", p_id) as Array):
			if row_v is Dictionary:
				var iid: int = int((row_v as Dictionary).get("item_id", 0))
				var qty: int = int((row_v as Dictionary).get("qty", 0))
				if iid > 0 and qty > 0:
					out.append({"item_id": iid, "pocket_id": p_id, "qty": qty, "ui_pocket": ui_pocket})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["item_id"]) < int(b["item_id"]) if int(a["item_id"]) != int(b["item_id"]) else int(a["pocket_id"]) < int(b["pocket_id"])
	)
	return out

static func get_all_pockets(db: Object) -> Dictionary:
	var out: Dictionary = {}
	for ui_p in UI_POCKET_ORDER: out[ui_p] = get_pocket_entries(db, ui_p)
	return out

static func grant_item(db: Object, item_id: int, qty: int = 1, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	if db == null or not bool(db.call("is_open")) or item_id <= 0 or qty <= 0:
		return {"ok": false, "reason": "invalid_args", "item_id": item_id, "pocket_id": 0, "ui_pocket": "", "requested": qty, "added": 0, "overflow": maxi(0, qty), "new_qty": 0}
	var pocket_id: int = resolve_canonical_pocket(item_id, cache_dir)
	var cur: int = int(db.call("get_inventory_qty", item_id, pocket_id))
	var added: int = mini(qty, maxi(0, MAX_STACK - cur))
	var new_qty: int = cur + added
	if added > 0:
		var res_qty: int = int(db.call("add_inventory_item", pocket_id, item_id, added))
		if res_qty < 0:
			return {"ok": false, "reason": str(db.get("last_error")), "item_id": item_id, "pocket_id": pocket_id, "ui_pocket": ui_pocket_for_pack_pocket(pocket_id), "requested": qty, "added": 0, "overflow": qty, "new_qty": cur}
		new_qty = res_qty
	return {"ok": true, "item_id": item_id, "pocket_id": pocket_id, "ui_pocket": ui_pocket_for_pack_pocket(pocket_id), "requested": qty, "added": added, "overflow": qty - added, "new_qty": new_qty}

static func _consume_one(db: Object, item_id: int, cache_dir: String) -> bool:
	var canon_p: int = resolve_canonical_pocket(item_id, cache_dir)
	if int(db.call("get_inventory_qty", item_id, canon_p)) > 0:
		return bool(db.call("consume_inventory_item", item_id, 1, canon_p))
	return bool(db.call("consume_inventory_item", item_id, 1, -1))

static func _resolve_pp_slot(moves: Array, move_slot: int, for_item_51: bool = false) -> int:
	if move_slot >= 0:
		if move_slot >= moves.size(): return -1
		var md: Dictionary = moves[move_slot]
		if for_item_51: return move_slot if int(md.get("pp_ups", 0)) < 3 and int(md.get("pp_max", 0)) > 1 else -1
		return move_slot if int(md.get("pp", 0)) < int(md.get("pp_max", 0)) else -1
	for i in range(moves.size()):
		var md2: Dictionary = moves[i]
		if (for_item_51 and int(md2.get("pp_ups", 0)) < 3 and int(md2.get("pp_max", 0)) > 1) \
				or (not for_item_51 and int(md2.get("pp", 0)) < int(md2.get("pp_max", 0))):
			return i
	return -1

static func _base_pp_for_move_entry(md: Dictionary, cache_dir: String) -> int:
	var mdata: Dictionary = AssetDBRef.move(int(md.get("move_id", 0)), cache_dir)
	if not mdata.is_empty() and int(mdata.get("pp", 0)) > 0: return int(mdata["pp"])
	var cur_max: int = maxi(1, int(md.get("pp_max", 1)))
	var old_ups: int = clampi(int(md.get("pp_ups", 0)), 0, 3)
	return maxi(1, int(round(float(cur_max) * 5.0 / float(5 + old_ups))))

static func use_item_on_party(db: Object, party_slot: int, item_id: int, move_slot: int = -1, opts: Dictionary = {}) -> Dictionary:
	if db == null or not bool(db.call("is_open")) or party_slot < 0 or party_slot > 5 or item_id <= 0:
		return {"ok": false, "reason": "invalid_args"}
	if item_id == 50: return {"ok": false, "reason": "deferred_to_bag_screen"}
	var cache_dir: String = str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var sp_data: Dictionary = opts.get("species_data", {}) if opts.get("species_data") is Dictionary else {}
	if int(db.call("get_inventory_qty", item_id, -1)) <= 0: return {"ok": false, "reason": "not_in_bag"}
	var party: Array = db.call("get_party")
	if party_slot >= party.size() or not (party[party_slot] is Object): return {"ok": false, "reason": "empty_party_slot"}
	var mon: Object = party[party_slot]
	mon.call("recalc_stats", sp_data, cache_dir)
	var mhp: int = maxi(1, int(mon.call("get_max_hp", sp_data, cache_dir)))
	var cur_hp: int = int(mon.get("current_hp")); var st: int = int(mon.get("status")); var stam: int = int(mon.get("stamina"))
	var stam_max: int = int(WearinessRef.load_tuning().get("stamina_max", WearinessRef.DEFAULT_STAMINA_MAX))
	var out: Dictionary = {"ok": false, "item_id": item_id, "party_slot": party_slot, "consumed": false}

	if BagActionsRef.REVIVE_ITEMS.has(item_id):
		if cur_hp > 0: return {"ok": false, "reason": "target_not_fainted"}
		var new_hp: int = mhp if BagActionsRef.FULL_REVIVE_ITEMS.has(item_id) else maxi(1, mhp / 2)
		mon.set("current_hp", new_hp); mon.set("status", StatsRef.STATUS_NONE); mon.set("sleep_turns", 0)
		out["kind"] = "revive"; out["healed"] = new_hp; out["ok"] = true
	elif BagActionsRef.HP_HEAL_AMOUNTS.has(item_id):
		if cur_hp <= 0: return {"ok": false, "reason": "target_fainted"}
		var is_snack: bool = STAMINA_SNACK_ITEMS.has(item_id)
		var cures_st: bool = (item_id == 23 and st != StatsRef.STATUS_NONE)
		if cur_hp >= mhp and not cures_st and not (is_snack and stam < stam_max): return {"ok": false, "reason": "no_effect"}
		var amt: int = int(BagActionsRef.HP_HEAL_AMOUNTS[item_id])
		var next_hp: int = mhp if amt < 0 else mini(mhp, cur_hp + amt)
		mon.set("current_hp", next_hp); out["kind"] = "heal"; out["healed"] = next_hp - cur_hp
		if cures_st: mon.set("status", StatsRef.STATUS_NONE); mon.set("sleep_turns", 0); out["cured_status"] = true
		if is_snack:
			var next_stam: int = WearinessRef.restore_with_item(stam)
			mon.set("stamina", next_stam); out["stamina_restored"] = next_stam - stam
		out["ok"] = true
	elif BagActionsRef.STATUS_CURE_MAP.has(item_id):
		if cur_hp <= 0: return {"ok": false, "reason": "target_fainted"}
		if not (BagActionsRef.STATUS_CURE_MAP[item_id] as Array).has(st): return {"ok": false, "reason": "no_matching_status"}
		mon.set("status", StatsRef.STATUS_NONE); mon.set("sleep_turns", 0)
		out["kind"] = "status_cure"; out["cured_status"] = true; out["ok"] = true
	elif BagActionsRef.PP_ITEMS.has(item_id):
		if cur_hp <= 0: return {"ok": false, "reason": "target_fainted"}
		var moves_arr: Array = mon.get("moves"); var pinfo: Array = BagActionsRef.PP_ITEMS[item_id]
		var amt_pp: int = int(pinfo[0]); var restored: int = 0; var all_moves: bool = bool(pinfo[1])
		var restored_slot: int = -1; var restored_move_id: int = 0
		if all_moves:
			for mi in range(moves_arr.size()):
				var md: Dictionary = moves_arr[mi]; var cp: int = int(md.get("pp", 0)); var mp: int = int(md.get("pp_max", 0))
				if cp < mp:
					var np: int = mp if amt_pp < 0 else mini(mp, cp + amt_pp)
					md["pp"] = np; restored += (np - cp)
					if restored_slot < 0: restored_slot = mi; restored_move_id = int(md.get("move_id", 0))
		else:
			var s_idx: int = _resolve_pp_slot(moves_arr, move_slot, false)
			if s_idx >= 0:
				var md2: Dictionary = moves_arr[s_idx]; var cp2: int = int(md2.get("pp", 0)); var mp2: int = int(md2.get("pp_max", 0))
				var np2: int = mp2 if amt_pp < 0 else mini(mp2, cp2 + amt_pp)
				md2["pp"] = np2; restored = np2 - cp2; restored_slot = s_idx; restored_move_id = int(md2.get("move_id", 0))
		if restored <= 0: return {"ok": false, "reason": "no_pp_to_restore"}
		out["kind"] = "pp_restore"; out["pp_restored"] = restored; out["pp_amount"] = amt_pp; out["move_slot"] = restored_slot; out["move_id"] = restored_move_id; out["all_moves"] = all_moves; out["ok"] = true
	elif EV_VITAMIN_STAT_INDEX.has(item_id):
		var ev_idx: int = int(EV_VITAMIN_STAT_INDEX[item_id]); var evs: Array = mon.get("evs"); var tot_ev: int = 0
		for v in evs: tot_ev += int(v)
		var cur_ev: int = int(evs[ev_idx])
		var gain: int = mini(EV_VITAMIN_GAIN, mini(EV_STAT_CAP - cur_ev, EV_TOTAL_CAP - tot_ev))
		if gain <= 0: return {"ok": false, "reason": "ev_capped"}
		evs[ev_idx] = cur_ev + gain
		mon.call("recalc_stats", sp_data, cache_dir)
		var new_mhp: int = maxi(1, int(mon.call("get_max_hp", sp_data, cache_dir)))
		if ev_idx == 0 and cur_hp > 0 and new_mhp > mhp: mon.set("current_hp", mini(new_mhp, cur_hp + (new_mhp - mhp)))
		out["kind"] = "vitamin"; out["ev_index"] = ev_idx; out["ev_gained"] = gain; out["ok"] = true
	elif item_id == 51 or item_id == 53:
		var moves_arr2: Array = mon.get("moves"); var u_idx: int = _resolve_pp_slot(moves_arr2, move_slot, true)
		if u_idx < 0: return {"ok": false, "reason": "pp_ups_maxed"}
		var md3: Dictionary = moves_arr2[u_idx]
		var old_ups: int = clampi(int(md3.get("pp_ups", 0)), 0, 3)
		var base_pp: int = _base_pp_for_move_entry(md3, cache_dir)
		if base_pp <= 1: return {"ok": false, "reason": "move_pp_cannot_increase"}
		var new_ups: int = 3 if item_id == 53 else mini(3, old_ups + 1)
		var old_max: int = int(md3.get("pp_max", base_pp)); var new_max: int = (base_pp * (5 + new_ups)) / 5
		md3["pp_ups"] = new_ups; md3["pp_max"] = new_max
		md3["pp"] = mini(new_max, int(md3.get("pp", 0)) + maxi(0, new_max - old_max))
		out["kind"] = "item_51"; out["move_slot"] = u_idx; out["move_id"] = int(md3.get("move_id", 0)); out["pp_ups"] = new_ups; out["pp_max"] = new_max; out["ok"] = true
	else:
		return {"ok": false, "reason": "unsupported_field_item"}

	var tx := _begin_tx(db)
	if not bool(tx["ok"]): return {"ok": false, "reason": str(tx["reason"])}
	var ok_save: bool = _consume_one(db, item_id, cache_dir) and bool(db.call("save_pokemon_instance", mon))
	if not _end_tx(db, bool(tx["owned"]), ok_save): return {"ok": false, "reason": "db_commit_failed"}
	out["consumed"] = true
	return out

static func use_repel(db: Object, item_id: int, repel_service: Object = null, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	if db == null or not bool(db.call("is_open")) or not RepelServiceRef.is_repel_item(item_id):
		return {"ok": false, "reason": "not_a_repel", "item_id": item_id, "steps_remaining": 0, "consumed": false}
	var repel: Object = repel_service if repel_service != null else RepelServiceRef.new()
	if repel_service == null: EmeraldYesNoPromptRef.sync_repel_from_db(db, repel)
	var act: Dictionary = repel.call("activate", item_id, EmeraldYesNoPromptRef.load_bag_counts(db), true)
	if not bool(act.get("ok", false)):
		return {"ok": false, "reason": str(act.get("reason", "failed")), "item_id": item_id, "steps_remaining": int(act.get("steps_remaining", 0)), "consumed": false}
	var tx := _begin_tx(db)
	if not bool(tx["ok"]): return {"ok": false, "reason": str(tx["reason"]), "item_id": item_id, "steps_remaining": 0, "consumed": false}
	var ok_rep: bool = _consume_one(db, item_id, cache_dir)
	if ok_rep: EmeraldYesNoPromptRef.save_repel_to_db(db, repel)
	if not _end_tx(db, bool(tx["owned"]), ok_rep):
		return {"ok": false, "reason": "db_commit_failed", "item_id": item_id, "steps_remaining": 0, "consumed": false}
	return {"ok": true, "reason": "", "item_id": item_id, "steps_remaining": int(act["steps_remaining"]), "consumed": true}

static func give_held_item(db: Object, party_slot: int, item_id: int, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	if db == null or not bool(db.call("is_open")) or party_slot < 0 or party_slot > 5 or item_id <= 0:
		return {"ok": false, "reason": "invalid_args"}
	if not is_holdable_item(item_id, cache_dir): return {"ok": false, "reason": "not_holdable"}
	if int(db.call("get_inventory_qty", item_id, -1)) <= 0: return {"ok": false, "reason": "not_in_bag"}
	var party: Array = db.call("get_party")
	if party_slot >= party.size() or not (party[party_slot] is Object): return {"ok": false, "reason": "empty_party_slot"}
	var mon: Object = party[party_slot]; var prev_id: int = int(mon.get("held_item_id"))
	if prev_id == item_id: return {"ok": false, "reason": "already_holding"}
	if prev_id > 0 and int(db.call("get_inventory_qty", prev_id, resolve_canonical_pocket(prev_id, cache_dir))) >= MAX_STACK:
		return {"ok": false, "reason": "bag_full_for_previous_item"}
	var tx := _begin_tx(db)
	if not bool(tx["ok"]): return {"ok": false, "reason": str(tx["reason"])}
	var ok := _consume_one(db, item_id, cache_dir)
	if ok and prev_id > 0: ok = bool(grant_item(db, prev_id, 1, cache_dir).get("ok", false))
	if ok: mon.set("held_item_id", item_id); ok = bool(db.call("save_pokemon_instance", mon))
	if not _end_tx(db, bool(tx["owned"]), ok): return {"ok": false, "reason": "db_commit_failed"}
	return {"ok": true, "party_slot": party_slot, "given_item_id": item_id, "returned_item_id": prev_id}

static func take_held_item(db: Object, party_slot: int, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	if db == null or not bool(db.call("is_open")) or party_slot < 0 or party_slot > 5: return {"ok": false, "reason": "invalid_args"}
	var party: Array = db.call("get_party")
	if party_slot >= party.size() or not (party[party_slot] is Object): return {"ok": false, "reason": "empty_party_slot"}
	var mon: Object = party[party_slot]; var held_id: int = int(mon.get("held_item_id"))
	if held_id <= 0: return {"ok": false, "reason": "no_held_item"}
	var pocket_id: int = resolve_canonical_pocket(held_id, cache_dir)
	if int(db.call("get_inventory_qty", held_id, pocket_id)) >= MAX_STACK: return {"ok": false, "reason": "bag_full"}
	var tx := _begin_tx(db)
	if not bool(tx["ok"]): return {"ok": false, "reason": str(tx["reason"])}
	var gr := grant_item(db, held_id, 1, cache_dir)
	var ok := bool(gr.get("ok", false)) and int(gr.get("added", 0)) == 1
	if ok: mon.set("held_item_id", 0); ok = bool(db.call("save_pokemon_instance", mon))
	if not _end_tx(db, bool(tx["owned"]), ok): return {"ok": false, "reason": "db_commit_failed"}
	return {"ok": true, "party_slot": party_slot, "taken_item_id": held_id, "pocket_id": pocket_id}

static func parse_item_token_id(raw_text: String) -> int:
	if raw_text.is_empty(): return 0
	if _token_rx == null: _token_rx = RegEx.new(); _token_rx.compile("^\\{item:(\\d+)\\}$")
	var m := _token_rx.search(raw_text.strip_edges())
	return m.get_string(1).to_int() if m != null else 0

static func resolve_outdoor_ball_item_id(area_id: String, lx: int, ly: int) -> int:
	var h: int = abs(("%s|%d|%d|%d" % [area_id, lx, ly, MapConstantsRef.MAP_SEED]).hash())
	return OUTDOOR_BALL_ITEM_IDS[h % OUTDOOR_BALL_ITEM_IDS.size()]

static func collect_pickup_atomic(db: Object, item_key: String, area_id: String, kind: String, item_name: String, item_id: int, flag_key: String = "", cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, game_day: int = 1) -> Dictionary:
	if db == null or not bool(db.call("is_open")) or item_key.is_empty():
		return {"ok": false, "collected": false, "reason": "invalid_args"}
	var tx := _begin_tx(db)
	if not bool(tx["ok"]): return {"ok": false, "collected": false, "reason": str(tx["reason"])}
	if bool(db.call("is_item_collected", item_key)):
		_end_tx(db, bool(tx["owned"]), true)
		return {"ok": true, "collected": false, "already_collected": true}
	var ok: bool = bool(db.call("mark_item_collected", item_key, area_id, kind, item_name))
	var grant_res: Dictionary = {}
	if ok:
		if not flag_key.is_empty(): ok = bool(db.call("set_key_item_flag", flag_key, 1, maxi(0, game_day)))
		elif item_id > 0:
			grant_res = grant_item(db, item_id, 1, cache_dir); ok = bool(grant_res.get("ok", false))
	if not _end_tx(db, bool(tx["owned"]), ok): return {"ok": false, "collected": false, "reason": "db_commit_failed"}
	return {"ok": true, "collected": true, "item_id": item_id, "flag_key": flag_key, "grant": grant_res}

static func _ensure_pickup_index() -> void:
	if _pickup_index_loaded: return
	_pickup_index_loaded = true
	var all_areas: Array = []
	for pid in NeighbourhoodsRef.city_ids():
		all_areas.append_array(NeighbourhoodsRef.areas_of(pid))
	for a_v in all_areas:
		if not (a_v is Dictionary): continue
		var a: Dictionary = a_v; var aid: String = str(a.get("id", ""))
		var mpath: String = "res://data/caricature/" + str(a.get("map", ""))
		if not FileAccess.file_exists(mpath): continue
		var mdoc: Variant = JSON.parse_string(FileAccess.get_file_as_string(mpath))
		if not (mdoc is Dictionary): continue
		var d: Dictionary = mdoc
		var rows_arr: Array = d.get("rows", []) if d.get("rows") is Array else []
		for ry in range(rows_arr.size()):
			var rstr: String = str(rows_arr[ry])
			for rx in range(rstr.length()):
				if rstr[rx] == "!":
					_pickup_index["ball:%s:%d:%d" % [aid, rx, ry]] = {"item_id": resolve_outdoor_ball_item_id(aid, rx, ry), "flag_key": ""}
		for hi_v in (d.get("hidden_items", []) as Array):
			if hi_v is Dictionary:
				var hi: Dictionary = hi_v; var at_a: Array = hi.get("at", []) if hi.get("at") is Array else []
				var hiid: int = parse_item_token_id(str(hi.get("item", "")))
				if at_a.size() >= 2 and hiid > 0:
					_pickup_index["hidden:%s:%d:%d" % [aid, int(at_a[0]), int(at_a[1])]] = {"item_id": hiid, "flag_key": ""}
	for ipath in InteriorMapRef.list_all_interior_paths():
		var idoc := InteriorMapRef.load_json(ipath); var int_id: String = str(idoc.get("id", ""))
		for fl_v in (idoc.get("floors", []) as Array):
			if not (fl_v is Dictionary): continue
			var fl: Dictionary = fl_v; var fid: String = str(fl.get("floor_id", "0"))
			for it_v in (fl.get("items", []) as Array):
				if not (it_v is Dictionary): continue
				var it_d: Dictionary = it_v; var raw_id: String = str(it_d.get("id", ""))
				var ikey: String = ""
				if not raw_id.is_empty(): ikey = "indoor:%s:%s" % [int_id, raw_id]
				else:
					var at_v: Variant = InteriorMapRef._parse_vec2i(it_d.get("at", null))
					if at_v is Vector2i: ikey = "indoor:%s:%s:%d:%d" % [int_id, fid, (at_v as Vector2i).x, (at_v as Vector2i).y]
				if ikey.is_empty(): continue
				var raw_nm: String = str(it_d.get("name", ""))
				if raw_id == "dc_lincoln_b1_sacred" or raw_nm.contains("{move:533}"):
					_pickup_index[ikey] = {"item_id": 0, "flag_key": FLAG_MOVE_SCROLL_533}
				else:
					var iiid: int = parse_item_token_id(raw_nm)
					if iiid > 0: _pickup_index[ikey] = {"item_id": iiid, "flag_key": ""}

static func _lookup_item_id_by_en_name(en_name: String, cache_dir: String) -> int:
	var norm: String = en_name.strip_edges().to_lower()
	if norm.is_empty(): return 0
	var cdir: String = cache_dir.strip_edges().trim_suffix("/")
	if cdir.is_empty(): cdir = AssetDBRef.DEFAULT_CACHE_DIR
	if not _en_name_to_id_by_dir.has(cdir):
		var rev: Dictionary = {}
		var p: String = ProjectSettings.globalize_path(cdir).path_join("text/en/items.json")
		if FileAccess.file_exists(p):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if parsed is Dictionary:
				for k in (parsed as Dictionary).keys():
					var low: String = str((parsed as Dictionary)[k]).strip_edges().to_lower()
					if not low.is_empty() and not rev.has(low): rev[low] = int(k)
		_en_name_to_id_by_dir[cdir] = rev
	return int((_en_name_to_id_by_dir[cdir] as Dictionary).get(norm, 0))

static func resolve_collected_item_row(row: Dictionary, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	_ensure_pickup_index()
	var ikey: String = str(row.get("item_key", "")).strip_edges()
	if _pickup_index.has(ikey): return (_pickup_index[ikey] as Dictionary).duplicate()
	var nm: String = str(row.get("item_name", "")).strip_edges()
	if ikey.ends_with("dc_lincoln_b1_sacred") or nm.contains("{move:533}"): return {"item_id": 0, "flag_key": FLAG_MOVE_SCROLL_533}
	var tok_id: int = parse_item_token_id(nm)
	if tok_id > 0: return {"item_id": tok_id, "flag_key": ""}
	if nm.begins_with("Item #") and nm.substr(6).is_valid_int(): return {"item_id": nm.substr(6).to_int(), "flag_key": ""}
	if nm.begins_with("item_") and nm.substr(5).is_valid_int(): return {"item_id": nm.substr(5).to_int(), "flag_key": ""}
	var by_name: int = _lookup_item_id_by_en_name(nm, cache_dir)
	return {"item_id": by_name, "flag_key": ""} if by_name > 0 else {"item_id": 0, "flag_key": ""}

static func backgrant_collected_pickups_if_needed(db: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, game_day: int = 1) -> Dictionary:
	if db == null or not bool(db.call("is_open")): return {"ok": false, "ran": false, "granted_items": 0, "granted_flags": 0}
	if bool(db.call("has_key_item_flag", FLAG_PICKUPS_GRANTED_V1)): return {"ok": true, "ran": false, "granted_items": 0, "granted_flags": 0}
	var tx := _begin_tx(db)
	if not bool(tx["ok"]): return {"ok": false, "ran": false, "granted_items": 0, "granted_flags": 0}
	var rows: Array = db.call("query_rows", "SELECT item_key, area_id, kind, item_name, collected_at FROM collected_item ORDER BY item_key ASC;")
	var granted_items := 0; var granted_flags := 0; var ok := true
	for r_v in rows:
		if not (r_v is Dictionary): continue
		var resolved := resolve_collected_item_row(r_v as Dictionary, cache_dir)
		var fk: String = str(resolved.get("flag_key", "")); var iid: int = int(resolved.get("item_id", 0))
		if not fk.is_empty():
			if not bool(db.call("set_key_item_flag", fk, 1, maxi(0, game_day))): ok = false; break
			granted_flags += 1
		elif iid > 0:
			if not bool(grant_item(db, iid, 1, cache_dir).get("ok", false)): ok = false; break
			granted_items += 1
	if ok: ok = bool(db.call("set_key_item_flag", FLAG_PICKUPS_GRANTED_V1, 1, maxi(0, game_day)))
	if not _end_tx(db, bool(tx["owned"]), ok): return {"ok": false, "ran": false, "granted_items": 0, "granted_flags": 0}
	return {"ok": true, "ran": true, "granted_items": granted_items, "granted_flags": granted_flags}
