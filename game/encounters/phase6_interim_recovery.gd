class_name Phase6InterimRecovery
extends RefCounted

## game/encounters/phase6_interim_recovery.gd — TEMPORARY Phase 6 Interim Recovery Helper (Item 139 / Decision 100 Option A)
## TEMPORARY PHASE 6 HELPER — TODO(Phase 7): replace this entire file with Phase 7 blackout
## (BagCache drop/recovery) and Home safehouse full rest. Both 0-able-party camp blackout and
## Home Hub Rest intentionally share this single helper so Phase 7 replaces both in one place.

const StatsRef := preload("res://creatures/stats.gd")
const WearinessRef := preload("res://battle/weariness.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const PcBoxServiceRef := preload("res://home/pc_box_service.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")

const BLACKOUT_MESSAGE: String = "Your party has no energy left to fight. Returning to camp to regroup."
const ZERO_ABLE_NOTICE: String = "Your party has no energy left to fight."
const REST_HEALED_MESSAGE: String = "Your party rested and is back to full strength."
const REST_EMPTY_PARTY_MESSAGE: String = "You have no Pokémon in your party yet."
const DEFAULT_CAMP_AREA_ID: String = "camp:washington-dc"
const DEFAULT_CAMP_FACING: String = "S"

## TEMPORARY Phase 6 helper — restores HP, move PP, status, sleep_turns, stamina, and recoil on one instance.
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
	inst.set("current_hp", max_hp)
	inst.set("status", StatsRef.STATUS_NONE)
	inst.set("sleep_turns", 0)
	inst.set("stamina", WearinessRef._max_stamina())
	inst.set("recoil_damage_taken", 0)
	var moves_v: Variant = inst.get("moves")
	if moves_v is Array:
		for m_v in (moves_v as Array):
			if m_v is Dictionary:
				var md: Dictionary = m_v
				var mpp := maxi(1, int(md.get("pp_max", md.get("pp", 10))))
				md["pp_max"] = mpp; md["pp"] = mpp
	return true

## TEMPORARY Phase 6 helper — heals every party member atomically in SQLite (shared by blackout & Home Rest).
static func heal_party_in_db(db: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, species_lookup: Callable = Callable()) -> Dictionary:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return {"ok": false, "reason": "database_not_open", "healed_count": 0, "party_size": 0, "message": ""}
	var party: Array = db.call("get_party") as Array
	if party.is_empty():
		return {"ok": true, "reason": "empty_party", "healed_count": 0, "party_size": 0, "message": REST_EMPTY_PARTY_MESSAGE}
	var own_tx: bool = not bool(db.get("_in_transaction"))
	if own_tx and not bool(db.call("begin_transaction")):
		return {"ok": false, "reason": "tx_begin_failed", "healed_count": 0, "party_size": party.size(), "message": ""}
	var ok := true; var healed := 0
	for p_v in party:
		if not (p_v is Object): continue
		heal_pokemon_instance(p_v as Object, cache_dir, species_lookup)
		if not bool(db.call("save_pokemon_instance", p_v)): ok = false; break
		healed += 1
	if own_tx:
		if ok: ok = bool(db.call("commit_transaction"))
		else: db.call("rollback_transaction")
	if not ok:
		return {"ok": false, "reason": "db_write_failed", "healed_count": 0, "party_size": party.size(), "message": ""}
	return {"ok": true, "reason": "", "healed_count": healed, "party_size": party.size(), "message": REST_HEALED_MESSAGE}

static func is_party_blacked_out(db: Object) -> bool:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")): return false
	var party: Array = db.call("get_party") as Array
	return not party.is_empty() and PcBoxServiceRef.count_able_in_party(party) <= 0

static func camp_area_id_for_place(place_id: String = "city:washington-dc") -> String:
	var pid := place_id.strip_edges()
	if not pid.is_empty() and NeighbourhoodsRef.has_city(pid):
		var camp_v: Variant = NeighbourhoodsRef.city(pid).get("camp", {})
		if camp_v is Dictionary and not str((camp_v as Dictionary).get("id", "")).strip_edges().is_empty():
			return str((camp_v as Dictionary)["id"]).strip_edges()
	return DEFAULT_CAMP_AREA_ID

## TEMPORARY Phase 6 helper — heals party and returns camp arrival metadata on blackout (TODO(Phase 7): replace).
static func recover_from_blackout(db: Object, place_id: String = "city:washington-dc", cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, species_lookup: Callable = Callable()) -> Dictionary:
	var h := heal_party_in_db(db, cache_dir, species_lookup)
	return {"ok": bool(h.get("ok", false)), "reason": str(h.get("reason", "")), "camp_area_id": camp_area_id_for_place(place_id), "facing": DEFAULT_CAMP_FACING, "healed_count": int(h.get("healed_count", 0)), "party_size": int(h.get("party_size", 0)), "message": BLACKOUT_MESSAGE, "interim_phase6": true}
