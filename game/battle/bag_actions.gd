class_name BagActions
extends RefCounted

# In-battle bag action validation and execution at action order 20 (Plan §4.3).
# Supports difficulty medicine caps (-1 unlimited, 3 challenging, 0 balls-only).

const StatsRef := preload("res://creatures/stats.gd")
const CatchRef := preload("res://battle/catch.gd")

const HP_HEAL_AMOUNTS: Dictionary = {
	17: 20, 26: 60, 25: 120, 24: -1, 23: -1,
	30: 30, 31: 50, 32: 70, 33: 100, 34: 60, 35: 120, 43: 20,
}
const ALL_STATUS_IDS: Array = [
	StatsRef.STATUS_PAR, StatsRef.STATUS_SLP, StatsRef.STATUS_FRZ,
	StatsRef.STATUS_BRN, StatsRef.STATUS_PSN, StatsRef.STATUS_TOX,
]
const ALL_STATUS_CURE_ITEMS: Array[int] = [27, 36, 42]
const STATUS_CURE_MAP: Dictionary = {
	18: [StatsRef.STATUS_PSN, StatsRef.STATUS_TOX], 19: [StatsRef.STATUS_BRN],
	20: [StatsRef.STATUS_FRZ], 21: [StatsRef.STATUS_SLP], 22: [StatsRef.STATUS_PAR],
	27: ALL_STATUS_IDS, 36: ALL_STATUS_IDS, 42: ALL_STATUS_IDS,
}
const REVIVE_ITEMS: Array[int] = [28, 29, 37]
const FULL_REVIVE_ITEMS: Array[int] = [29, 37]
const PP_ITEMS: Dictionary = {38: [10, false], 39: [-1, false], 40: [10, true], 41: [-1, true]}
const STAT_BOOST_MAP: Dictionary = {57: "atk", 58: "def", 59: "spe", 60: "accuracy", 61: "spa", 62: "spd"}
const ESCAPE_DOLL_ITEMS: Array[int] = [63, 64, 618]


static func is_medicine_item(item_id: int) -> bool:
	return HP_HEAL_AMOUNTS.has(item_id) or STATUS_CURE_MAP.has(item_id) or REVIVE_ITEMS.has(item_id) \
		or PP_ITEMS.has(item_id) or STAT_BOOST_MAP.has(item_id) or item_id == 55 or item_id == 56 \
		or ESCAPE_DOLL_ITEMS.has(item_id)


static func is_supported_item(item_id: int) -> bool:
	return CatchRef.is_ball_item(item_id) or is_medicine_item(item_id)


static func _get_target(battle: Object, side_idx: int, target_slot: int) -> Object:
	if battle == null: return null
	var sides: Array = battle.get("sides")
	if side_idx < 0 or side_idx >= sides.size(): return null
	var pokes: Array = sides[side_idx].get("pokemon")
	return pokes[target_slot] as Object if (target_slot >= 0 and target_slot < pokes.size()) else null


static func _pp_move_list(target: Object) -> Array:
	return target.get("base_moves") as Array if bool(target.get("transformed")) else target.get("moves") as Array


static func _resolve_pp_slot(target: Object, move_slot: int) -> int:
	var arr: Array = _pp_move_list(target)
	if move_slot >= 0:
		if move_slot >= arr.size(): return -1
		var ms: Dictionary = arr[move_slot]
		return move_slot if int(ms.get("pp", 0)) < int(ms.get("max_pp", 0)) else -1
	for i in range(arr.size()):
		if int((arr[i] as Dictionary).get("pp", 0)) < int((arr[i] as Dictionary).get("max_pp", 0)): return i
	return -1


static func can_use_item(battle: Object, side_idx: int, item_id: int, target_slot: int = 0, move_slot: int = -1) -> Dictionary:
	if battle == null or bool(battle.get("ended")):
		return {"ok": false, "error": "battle already ended"}
	if CatchRef.is_ball_item(item_id):
		if not bool(battle.get("is_wild")):
			return {"ok": false, "error": "cannot use ball item in trainer battle"}
		var sides: Array = battle.get("sides")
		var wild: Object = sides[1].call("active_battler") if sides.size() > 1 else null
		return {"ok": true} if (wild != null and not bool(wild.get("fainted"))) else {"ok": false, "error": "no active wild target"}
	if not is_medicine_item(item_id):
		return {"ok": false, "error": "unsupported bag item %d" % item_id}
	var cap: int = int(battle.get("medicine_cap"))
	var used: int = int(battle.get("medicine_used_count"))
	if cap >= 0 and used >= cap:
		return {"ok": false, "error": "medicine cap reached (%d/%d)" % [used, cap]}
	if ESCAPE_DOLL_ITEMS.has(item_id):
		return {"ok": true} if (bool(battle.get("is_wild")) and (bool(battle.get("can_flee")) or bool(battle.get("is_alpha_battle")))) else {"ok": false, "error": "cannot use escape item in this battle"}
	var t: Object = _get_target(battle, side_idx, target_slot)
	if t == null: return {"ok": false, "error": "invalid target slot %d" % target_slot}
	var hp: int = int(t.get("hp")); var mhp: int = int(t.get("max_hp"))
	var st: int = int(t.get("status")); var vols: Dictionary = t.get("volatiles")
	if REVIVE_ITEMS.has(item_id):
		return {"ok": true} if (bool(t.get("fainted")) or hp <= 0) else {"ok": false, "error": "target is not fainted"}
	if bool(t.get("fainted")) or hp <= 0: return {"ok": false, "error": "target is fainted"}
	if HP_HEAL_AMOUNTS.has(item_id):
		var needs_23: bool = item_id == 23 and (st != StatsRef.STATUS_NONE or vols.has("confusion"))
		return {"ok": true} if (hp < mhp or needs_23) else {"ok": false, "error": "target already at full HP"}
	if STATUS_CURE_MAP.has(item_id):
		var ok_st: bool = (STATUS_CURE_MAP[item_id] as Array).has(st) or (ALL_STATUS_CURE_ITEMS.has(item_id) and vols.has("confusion"))
		return {"ok": true} if ok_st else {"ok": false, "error": "target has no matching status"}
	if PP_ITEMS.has(item_id):
		var is_all: bool = bool((PP_ITEMS[item_id] as Array)[1])
		var ok_pp: bool = _pp_move_list(t).any(func(m): return int((m as Dictionary).get("pp", 0)) < int((m as Dictionary).get("max_pp", 0))) if is_all else (_resolve_pp_slot(t, move_slot) >= 0)
		return {"ok": true} if ok_pp else {"ok": false, "error": "no PP to restore"}
	if not bool(t.get("is_active")): return {"ok": false, "error": "stat item requires active target"}
	if item_id == 55:
		var s: Object = t.get("side")
		return {"ok": false, "error": "cond_54 already active"} if (s != null and (s.get("side_conditions") as Dictionary).has("cond_54")) else {"ok": true}
	if item_id == 56: return {"ok": false, "error": "cond_116 already active"} if vols.has("cond_116") else {"ok": true}
	if STAT_BOOST_MAP.has(item_id):
		return {"ok": false, "error": "stat already maxed"} if int((t.get("boosts") as Dictionary).get(str(STAT_BOOST_MAP[item_id]), 0)) >= 6 else {"ok": true}
	return {"ok": false, "error": "unsupported bag item %d" % item_id}


static func _has_major_status(target: Object) -> bool:
	var st: int = int(target.get("status"))
	return st >= StatsRef.STATUS_PAR and st <= StatsRef.STATUS_TOX


static func _apply_hospital_bag_heal(target: Object, battle: Object = null) -> int:
	# Hospital side rule (Plan §5.2, Decision 94): bag cure of major status 1..6 heals max(1, floor(max_hp / 10)).
	var cur_hp: int = int(target.get("hp"))
	var mhp: int = int(target.get("max_hp"))
	if cur_hp <= 0 or cur_hp >= mhp:
		return 0
	var new_hp: int = mini(mhp, cur_hp + maxi(1, mhp / 10))
	target.set("hp", new_hp)
	if battle != null and new_hp > cur_hp:
		battle.call("emit_event", "heal", {"hp": new_hp, "max_hp": mhp, "amount": new_hp - cur_hp, "from": "hospital_cure"}, target)
	return new_hp - cur_hp


static func _clear_status_and_confusion(target: Object, clear_confusion: bool, battle: Object = null, item_id: int = 0) -> bool:
	var changed: bool = false
	var st: int = int(target.get("status"))
	if st != StatsRef.STATUS_NONE:
		if battle != null:
			battle.call("emit_event", "curestatus", {"status": st, "from": "bag:%d" % item_id}, target)
		if st == StatsRef.STATUS_SLP: target.call("erase_volatile_logged", "cond_171", true)
		target.set("status", StatsRef.STATUS_NONE); target.set("status_state", {}); changed = true
	if clear_confusion and (target.get("volatiles") as Dictionary).has("confusion"):
		target.call("erase_volatile_logged", "confusion", false); changed = true
	return changed


static func _restore_slot_pp(target: Object, slot_idx: int, amount: int) -> int:
	var bm_arr: Array = target.get("base_moves")
	var arr: Array = _pp_move_list(target)
	if slot_idx < 0 or slot_idx >= arr.size(): return 0
	var ms: Dictionary = arr[slot_idx]
	var cur_pp: int = int(ms.get("pp", 0)); var max_pp: int = int(ms.get("max_pp", 0))
	if cur_pp >= max_pp: return 0
	var new_pp: int = max_pp if amount < 0 else mini(max_pp, cur_pp + amount)
	ms["pp"] = new_pp
	if not bool(target.get("transformed")) and slot_idx < bm_arr.size(): (bm_arr[slot_idx] as Dictionary)["pp"] = new_pp
	return new_pp - cur_pp


static func execute_item(battle: Object, side_idx: int, item_id: int, target_slot: int = 0, move_slot: int = -1, context: Dictionary = {}) -> Dictionary:
	var chk: Dictionary = can_use_item(battle, side_idx, item_id, target_slot, move_slot)
	if not bool(chk.get("ok", false)): return chk
	if CatchRef.is_ball_item(item_id):
		var merged_ctx: Dictionary = (battle.get("catch_context") as Dictionary).duplicate(true)
		for k in context.keys(): merged_ctx[k] = context[k]
		var res: Dictionary = CatchRef.attempt_catch(CatchRef.build_params_from_battle(battle, item_id, merged_ctx), battle.get("rng"))
		var fetched: bool = false
		if bool(res.get("caught", false)):
			battle.set("caught_pokemon", (battle.get("sides")[1] as Object).call("active_battler"))
			battle.set("caught_ball_id", item_id); battle.set("last_catch_result", res)
			battle.call("record_action", {"side": side_idx, "kind": "ball", "item_id": item_id, "caught": true, "is_crit": bool(res["is_crit"]), "shakes": int(res["shakes"])})
			battle.call("emit_event", "ball", {"side": side_idx, "slot": 0, "item_id": item_id, "caught": true, "is_crit": bool(res["is_crit"]), "shakes": int(res["shakes"]), "ball_fetched": false})
			battle.call("end_wild_battle", "caught", side_idx)
		else:
			# Ability #237 retrieves first failed ball if active user holds no item (Plan §4.1.4).
			var ap: Object = (battle.get("sides")[side_idx] as Object).call("active_battler")
			if not bool(battle.get("ability_237_used")) and ap != null and not bool(ap.get("fainted")) and bool(ap.call("has_ability", 237)) and int(ap.get("item_id")) == 0:
				ap.call("set_item", item_id); battle.set("ability_237_used", true); fetched = true
			res["ball_fetched"] = fetched; battle.set("last_catch_result", res)
			battle.call("record_action", {"side": side_idx, "kind": "ball", "item_id": item_id, "caught": false, "is_crit": bool(res["is_crit"]), "shakes": int(res["shakes"]), "ball_fetched": fetched})
			battle.call("emit_event", "ball", {"side": side_idx, "slot": 0, "item_id": item_id, "caught": false, "is_crit": bool(res["is_crit"]), "shakes": int(res["shakes"]), "ball_fetched": fetched})
		return {"ok": true, "consumed": true, "kind": "ball", "item_id": item_id, "catch_result": res}
	battle.set("medicine_used_count", int(battle.get("medicine_used_count")) + 1)
	battle.call("emit_event", "bag", {"side": side_idx, "slot": 0, "item_id": item_id, "target_slot": target_slot})
	if ESCAPE_DOLL_ITEMS.has(item_id):
		battle.call("record_action", {"side": side_idx, "kind": "bag", "item_id": item_id, "escaped": true})
		battle.call("emit_event", "run", {"side": side_idx, "slot": 0, "escaped": true, "from": "bag:%d" % item_id})
		battle.call("end_wild_battle", "player_fled", -1)
		return {"ok": true, "consumed": true, "kind": "escape_doll", "item_id": item_id, "escaped": true}
	var t: Object = _get_target(battle, side_idx, target_slot)
	var out: Dictionary = {"ok": true, "consumed": true, "item_id": item_id, "target_slot": target_slot}
	if REVIVE_ITEMS.has(item_id):
		var new_hp: int = int(t.get("max_hp")) if FULL_REVIVE_ITEMS.has(item_id) else maxi(1, int(t.get("max_hp")) / 2)
		t.set("fainted", false); t.set("faint_queued", false); t.set("status", StatsRef.STATUS_NONE); t.set("status_state", {}); t.set("hp", new_hp)
		var s: Object = t.get("side")
		if s != null: s.set("pokemon_left", int(s.get("pokemon_left")) + 1)
		battle.call("emit_event", "heal", {"hp": new_hp, "max_hp": int(t.get("max_hp")), "amount": new_hp, "from": "bag:%d" % item_id}, t)
		out["kind"] = "revive"; out["healed"] = new_hp
	elif HP_HEAL_AMOUNTS.has(item_id):
		var amt: int = int(HP_HEAL_AMOUNTS[item_id]); var cur_hp: int = int(t.get("hp")); var mhp: int = int(t.get("max_hp"))
		var new_hp: int = mhp if amt < 0 else mini(mhp, cur_hp + amt)
		t.set("hp", new_hp); out["kind"] = "heal"; out["healed"] = new_hp - cur_hp
		if new_hp > cur_hp:
			battle.call("emit_event", "heal", {"hp": new_hp, "max_hp": mhp, "amount": new_hp - cur_hp, "from": "bag:%d" % item_id}, t)
		if item_id == 23:
			var had_major23: bool = _has_major_status(t)
			out["cured_status"] = _clear_status_and_confusion(t, true, battle, item_id)
			if had_major23 and bool(battle.call("has_place_side_rule", "status_cure_plus_10pct_hp")):
				var bonus23: int = _apply_hospital_bag_heal(t, battle)
				if bonus23 > 0: out["healed"] = int(out["healed"]) + bonus23
	elif STATUS_CURE_MAP.has(item_id):
		var had_major: bool = _has_major_status(t)
		out["kind"] = "status_cure"; out["cured_status"] = _clear_status_and_confusion(t, ALL_STATUS_CURE_ITEMS.has(item_id), battle, item_id)
		if had_major and bool(battle.call("has_place_side_rule", "status_cure_plus_10pct_hp")):
			out["healed"] = _apply_hospital_bag_heal(t, battle)
	elif PP_ITEMS.has(item_id):
		var pinfo: Array = PP_ITEMS[item_id]; var total_pp: int = 0
		if bool(pinfo[1]):
			for mi in range(_pp_move_list(t).size()): total_pp += _restore_slot_pp(t, mi, int(pinfo[0]))
		else: total_pp = _restore_slot_pp(t, _resolve_pp_slot(t, move_slot), int(pinfo[0]))
		out["kind"] = "pp_restore"; out["pp_restored"] = total_pp
	elif item_id == 55:
		(t.get("side") as Object).call("add_side_condition", "cond_54", t); out["kind"] = "side_guard"
	elif item_id == 56:
		t.call("add_volatile", "cond_116", t); out["kind"] = "crit_boost"
	elif STAT_BOOST_MAP.has(item_id):
		var sk: String = str(STAT_BOOST_MAP[item_id])
		battle.call("boost", {sk: 2}, t, t); out["kind"] = "stat_boost"; out["stat"] = sk; out["stages"] = 2
	battle.call("record_action", {"side": side_idx, "kind": "bag", "item_id": item_id, "effect_kind": str(out.get("kind", ""))})
	return out
