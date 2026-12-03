# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch B2 healing, cure, PP-drain, and stat-trick moves (Item 107 / Slice 5b part 2, 29 moves)
# translated from pokemon-showdown@0.11.11 data/moves.ts and data/mods/gen8/moves.ts:
#   156, 180, 187, 220, 254, 255, 256, 287, 355, 361, 375, 461, 475, 499, 505,
#   563, 576, 579, 599, 664, 668, 685, 686, 722, 739, 740, 748, 775, 826.
# Gen 8 overrides for #156 and #355 (pp 10) live in battle_data_overrides.json.
# Dynamax, Terastallization, and Z-Move branches are omitted with Showdown line refs.

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")

const M256_HEAL_FACTORS: Array[float] = [0.25, 0.5, 1.0]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/effects/moves_batch_b2.gd") as GDScript

	# --- Healing, full-sleep, type-drop heal, and slot-heal sacrifices (8: #156, #220, #355, #361, #461, #505, #668, #685) ---
	# #156 (data/moves.ts:14952-14989; gen8 pp:10 in overrides)
	_reg_move(event_core, 156, {
		"onTry": Callable(scr, "_m156_on_try"),
		"onHit": Callable(scr, "_m156_on_hit"),
	})
	# #220 (:13131-13153; Dynamax HP scaling omitted)
	_reg_move(event_core, 220, {"onHit": Callable(scr, "_m220_on_hit")})
	# #355 (:15423-15458; gen8 pp:10 in overrides; Tera check :15440 omitted)
	_reg_cond(event_core, "cond_355", {
		"onType": Callable(scr, "_cond355_on_type"),
	}, {"duration": 1, "residual_order": 25, "priorities": {"onType": -1}})
	# #361 (:8351-8385) & #461 (:10566-10609)
	for mid in [361, 461]:
		_reg_move(event_core, mid, {"onTryHit": Callable(scr, "_on_try_hit_need_switch")})
	_reg_cond(event_core, "cond_361", {
		"onSwitchIn": Callable(scr, "_slot_heal_on_switch_in").bind("cond_361"),
		"onSwap": Callable(scr, "_slot_heal_on_swap").bind("cond_361", false),
	})
	_reg_cond(event_core, "cond_461", {
		"onSwitchIn": Callable(scr, "_slot_heal_on_switch_in").bind("cond_461"),
		"onSwap": Callable(scr, "_slot_heal_on_swap").bind("cond_461", true),
	})
	# #505 (:8402-8431)
	_reg_move(event_core, 505, {"onHit": Callable(scr, "_m505_on_hit")})
	# #668 (:18168-18187)
	_reg_move(event_core, 668, {"onHit": Callable(scr, "_m668_on_hit")})
	# #685 (:14349-14371)
	_reg_move(event_core, 685, {"onHit": Callable(scr, "_m685_on_hit")})

	# --- Stored-layer trio (3: #254, #255, #256) ---
	# #254 (:17954-18006)
	_reg_move(event_core, 254, {"onTry": Callable(scr, "_m254_on_try")})
	_reg_cond(event_core, "cond_254", {
		"onStart": Callable(scr, "_cond254_on_start"),
		"onRestart": Callable(scr, "_cond254_on_restart"),
		"onEnd": Callable(scr, "_cond254_on_end"),
	}, {"no_copy": true})
	# #255 (:17656-17678)
	_reg_move(event_core, 255, {
		"basePowerCallback": Callable(scr, "_m255_base_power"),
		"onTry": Callable(scr, "_m255_on_try"),
		"onAfterMove": Callable(scr, "_m255_on_after_move"),
	})
	# #256 (:18567-18592)
	_reg_move(event_core, 256, {
		"onTry": Callable(scr, "_m256_on_try"),
		"onHit": Callable(scr, "_m256_on_hit"),
	})

	# --- Status cures & transfer (4: #287, #375, #664, #740) ---
	# #287 (:14910-14928)
	_reg_move(event_core, 287, {"onHit": Callable(scr, "_m287_on_hit")})
	# #375 (:14190-14213)
	_reg_move(event_core, 375, {
		"onTryHit": Callable(scr, "_m375_on_try_hit"),
	}, {"self_on_hit": Callable(scr, "_m375_self_on_hit")})
	# #664 (:17351-17382)
	_reg_move(event_core, 664, {"onAfterMove": Callable(scr, "_m664_on_after_move")})
	_reg_cond(event_core, "cond_664", {})
	# #740 (:17383-17407)
	_reg_move(event_core, 740, {}, {"self_on_hit": Callable(scr, "_m740_self_on_hit")})

	# --- PP drain (2: #180, #826) ---
	# #180 (:17633-17655; Z/Max checks :17644-17645 omitted)
	_reg_move(event_core, 180, {"onHit": Callable(scr, "_m180_on_hit")})
	# #826 (:4459-4483; Z/Max checks :4473-4474 omitted)
	_reg_move(event_core, 826, {}, {"secondary_on_hit": Callable(scr, "_m826_sec_on_hit")})

	# --- Stat tricks, weight loss, field buffs, & dynamic type/category (12: #187, #475, #499, #563, #576, #579, #599, #686, #722, #739, #748, #775) ---
	# #187 (:1216-1236)
	_reg_move(event_core, 187, {"onHit": Callable(scr, "_m187_on_hit")})
	# #475 (:878-907)
	_reg_move(event_core, 475, {
		"onTryHit": Callable(scr, "_m475_on_try_hit"),
		"onHit": Callable(scr, "_m475_on_hit"),
	})
	# #499 (:2554-2570)
	_reg_move(event_core, 499, {"onHit": Callable(scr, "_m499_on_hit")})
	# #563 (:15459-15492)
	_reg_move(event_core, 563, {"onHitField": Callable(scr, "_m563_on_hit_field")})
	# #576 (:19649-19673)
	_reg_move(event_core, 576, {"onHit": Callable(scr, "_m576_on_hit")})
	# #579 (:5849-5881; max guard :5864 omitted)
	_reg_move(event_core, 579, {"onHitField": Callable(scr, "_m579_on_hit_field")})
	# #599 (:20330-20350)
	_reg_move(event_core, 599, {"onHit": Callable(scr, "_m599_on_hit")})
	# #686 (:15028-15047)
	_reg_move(event_core, 686, {"onModifyType": Callable(scr, "_m686_on_modify_type")})
	# #722 (:13339-13355)
	_reg_move(event_core, 722, {"onModifyMove": Callable(scr, "_m722_on_modify_move")})
	# #739 (:6223-6242)
	_reg_move(event_core, 739, {"onHit": Callable(scr, "_m739_on_hit")})
	# #748 (:12790-12823)
	_reg_move(event_core, 748, {"onTry": Callable(scr, "_m748_on_try")})
	_reg_cond(event_core, "cond_748", {"onTrapPokemon": Callable(scr, "_cond748_on_trap_pokemon")})
	# #775 (:2498-2526)
	_reg_move(event_core, 775, {
		"onTry": Callable(scr, "_m775_on_try"),
		"onTryHit": Callable(scr, "_m775_on_try_hit"),
		"onHit": Callable(scr, "_m775_on_hit"),
	})

# --- Registration & shared helpers ---

static func _reg_move(ec: Object, mid: int, cbs: Dictionary, extra: Dictionary = {}) -> void:
	var d: Dictionary = {"id": mid, "effect_type": "Move", "callbacks": cbs}
	for k in extra.keys():
		d[k] = extra[k]
	ec.register_effect("move:%d" % mid, d)

static func _reg_cond(ec: Object, ckey: String, cbs: Dictionary, opts: Dictionary = {}) -> void:
	var d: Dictionary = {"id": ckey, "effect_type": "Condition", "callbacks": cbs}
	for k in opts.keys():
		d[k] = opts[k]
	ec.register_effect(ckey, d)

static func _is_healed(res: Variant) -> bool:
	return (res is int and int(res) > 0) or (res is float and float(res) > 0.0) or (res is bool and bool(res))

# --- Healing, full-sleep, type-drop heal, and slot-heal sacrifices ---

static func _m156_on_try(ctx: Dictionary) -> Variant:
	# #156 (data/moves.ts:14961-14977; abilities #213/#15/#72)
	var battle: Object = ctx["battle"]
	var src: Object = ctx["target"]
	if int(src.get("status")) == StatsRef.STATUS_SLP or bool(src.call("has_ability", 213)):
		return false
	if int(src.get("hp")) == int(src.get("max_hp")):
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NULL
	if bool(src.call("has_ability", 15)) or bool(src.call("has_ability", 72)):
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _m156_on_hit(ctx: Dictionary) -> Variant:
	# #156 (data/moves.ts:14978-14984): set_status still rolls sleep_turns, then forces time=start_time=3.
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var result: Variant = target.call("set_status", StatsRef.STATUS_SLP, ctx["source"], ctx["effect"])
	if EventCoreRef.is_empty_return(result):
		return result
	var st: Dictionary = target.get("status_state")
	st["time"] = 3
	st["start_time"] = 3
	battle.call("heal", int(target.get("max_hp")), target, ctx["source"], ctx["effect"])
	return EventCoreRef.NO_CHANGE

static func _m220_on_hit(ctx: Dictionary) -> Variant:
	# #220 (data/moves.ts:13140-13148)
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var source: Object = ctx["source"]
	var avg_hp: int = maxi(1, (int(target.get("hp")) + int(source.get("hp"))) / 2)
	target.call("sethp", avg_hp)
	source.call("sethp", avg_hp)
	battle.call("emit_event", "sethp", {"hp": int(target.get("hp")), "max_hp": int(target.get("max_hp")), "from": "move:220"}, target)
	battle.call("emit_event", "sethp", {"hp": int(source.get("hp")), "max_hp": int(source.get("max_hp")), "from": "move:220"}, source)
	return EventCoreRef.NO_CHANGE

static func _cond355_on_type(ctx: Dictionary) -> Variant:
	# #355 (data/moves.ts:15449-15452)
	var raw_types: Variant = ctx["relay_var"]
	if not (raw_types is Array):
		return EventCoreRef.NO_CHANGE
	var orig: Array = (raw_types as Array).duplicate()
	(ctx["state"] as Dictionary)["type_was"] = orig
	var out: Array[String] = []
	for t in orig:
		var lt: String = str(t).to_lower()
		if lt != "flying":
			out.append(lt)
	return out

static func _on_try_hit_need_switch(ctx: Dictionary) -> Variant:
	# #361 (:8360-8366) & #461 (:10575-10581)
	var battle: Object = ctx["battle"]
	var src: Object = ctx["target"]
	if int(battle.call("can_switch", src.get("side"))) <= 0:
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NOT_FAIL
	return EventCoreRef.NO_CHANGE

static func _slot_heal_on_switch_in(ctx: Dictionary, cond_id: String) -> Variant:
	# #361 (:8370-8372) & #461 (:10585-10587)
	var ec: Object = ctx["event_core"]
	ec.single_event(ctx["battle"], "Swap", ec.get_effect(cond_id), ctx["state"], ctx["target"])
	return EventCoreRef.NO_CHANGE

static func _slot_heal_on_swap(ctx: Dictionary, cond_id: String, restore_pp: bool) -> Variant:
	# #361 (:8373-8380) & #461 (:10588-10604)
	var target: Variant = ctx["target"]
	if not (target is Object) or bool((target as Object).get("fainted")):
		return EventCoreRef.NO_CHANGE
	var t: Object = target
	var needs_pp: bool = false
	if restore_pp:
		for ms in (t.get("moves") as Array):
			if int((ms as Dictionary).get("pp", 0)) < int((ms as Dictionary).get("max_pp", 0)):
				needs_pp = true
				break
	if int(t.get("hp")) < int(t.get("max_hp")) or int(t.get("status")) != StatsRef.STATUS_NONE or needs_pp:
		var h_amt: Variant = t.call("heal", int(t.get("max_hp")))
		if (h_amt is int and int(h_amt) > 0) or (h_amt is float and float(h_amt) > 0.0):
			(ctx["battle"] as Object).call("emit_event", "heal", {"hp": int(t.get("hp")), "max_hp": int(t.get("max_hp")), "amount": int(h_amt), "from": cond_id}, t)
		t.call("clear_status")
		if restore_pp:
			for ms in (t.get("moves") as Array):
				(ms as Dictionary)["pp"] = int((ms as Dictionary).get("max_pp", 0))
		var t_side: Object = t.get("side")
		if t_side != null:
			t_side.call("remove_slot_condition", t, cond_id)
	return EventCoreRef.NO_CHANGE

static func _m505_on_hit(ctx: Dictionary) -> Variant:
	# #505 (data/moves.ts:8411-8426; ability #178)
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var source: Object = ctx["source"]
	var mhp: int = int(target.get("max_hp"))
	var amt: int = EventCoreRef.modify(mhp, 0.75) if bool(source.call("has_ability", 178)) else int(ceil(float(mhp) * 0.5))
	var ok: bool = _is_healed(battle.call("heal", amt, target, source, ctx["effect"]))
	if not ok:
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NOT_FAIL
	return true

static func _m668_on_hit(ctx: Dictionary) -> Variant:
	# #668 (data/moves.ts:18177-18182): reads unmodified boosted Atk BEFORE dropping Atk -1.
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var source: Object = ctx["source"]
	if int((target.get("boosts") as Dictionary).get("atk", 0)) == -6:
		return false
	var atk: int = int(target.call("get_stat", "atk", false, true))
	var b_res: Variant = battle.call("boost", {"atk": -1}, target, source, null, false, true)
	var b_ok: bool = b_res is bool and bool(b_res)
	var h_ok: bool = _is_healed(battle.call("heal", atk, source, target))
	return h_ok or b_ok

static func _m685_on_hit(ctx: Dictionary) -> Variant:
	# #685 (data/moves.ts:14359-14366)
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var source: Object = ctx["source"]
	if not bool(target.call("cure_status")):
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NOT_FAIL
	battle.call("heal", int(ceil(float(int(source.get("max_hp"))) * 0.5)), source)
	return EventCoreRef.NO_CHANGE

# --- Stored-layer trio (#254, #255, #256) ---

static func _m254_on_try(ctx: Dictionary) -> Variant:
	var vols: Dictionary = (ctx["target"] as Object).get("volatiles")
	if vols.has("cond_254") and int((vols["cond_254"] as Dictionary).get("layers", 0)) >= 3:
		return false
	return EventCoreRef.NO_CHANGE

static func _cond254_apply_boosts(battle: Object, target: Object, st: Dictionary) -> void:
	var b_dict: Dictionary = target.get("boosts")
	var cur_def: int = int(b_dict.get("def", 0))
	var cur_spd: int = int(b_dict.get("spd", 0))
	battle.call("boost", {"def": 1, "spd": 1}, target, target)
	if cur_def != int(b_dict.get("def", 0)):
		st["def"] = int(st.get("def", 0)) - 1
	if cur_spd != int(b_dict.get("spd", 0)):
		st["spd"] = int(st.get("spd", 0)) - 1

static func _cond254_on_start(ctx: Dictionary) -> Variant:
	# #254 (data/moves.ts:17969-17978)
	var st: Dictionary = ctx["state"]
	st["layers"] = 1
	st["def"] = 0
	st["spd"] = 0
	_cond254_apply_boosts(ctx["battle"], ctx["target"], st)
	return EventCoreRef.NO_CHANGE

static func _cond254_on_restart(ctx: Dictionary) -> Variant:
	# #254 (data/moves.ts:17979-17988)
	var st: Dictionary = ctx["state"]
	if int(st.get("layers", 0)) >= 3:
		return false
	st["layers"] = int(st.get("layers", 0)) + 1
	_cond254_apply_boosts(ctx["battle"], ctx["target"], st)
	return EventCoreRef.NO_CHANGE

static func _cond254_on_end(ctx: Dictionary) -> Variant:
	# #254 (data/moves.ts:17989-18000)
	var st: Dictionary = ctx["state"]
	var d_def: int = int(st.get("def", 0))
	var d_spd: int = int(st.get("spd", 0))
	if d_def != 0 or d_spd != 0:
		var bmap: Dictionary = {}
		if d_def != 0:
			bmap["def"] = d_def
		if d_spd != 0:
			bmap["spd"] = d_spd
		(ctx["battle"] as Object).call("boost", bmap, ctx["target"], ctx["target"])
	return EventCoreRef.NO_CHANGE

static func _m255_base_power(_battle: Object, source: Object, _target: Object, _move: Dictionary) -> Variant:
	# #255 (data/moves.ts:17660-17663): 100 * layers
	var vols: Dictionary = source.get("volatiles")
	var layers: int = int((vols["cond_254"] as Dictionary).get("layers", 0)) if vols.has("cond_254") else 0
	return false if layers <= 0 else (layers * 100)

static func _m255_on_try(ctx: Dictionary) -> Variant:
	return ((ctx["target"] as Object).get("volatiles") as Dictionary).has("cond_254")

static func _m255_on_after_move(ctx: Dictionary) -> Variant:
	(ctx["target"] as Object).call("remove_volatile", "cond_254")
	return EventCoreRef.NO_CHANGE

static func _m256_on_try(ctx: Dictionary) -> Variant:
	# #256 (data/moves.ts:18576-18579; #289 source bypass)
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var se_id: Variant = move.get("source_effect", null)
	if (se_id is int and int(se_id) == 289) or str(se_id) == "move:289" or str(se_id) == "cond_289":
		return EventCoreRef.NO_CHANGE
	return ((ctx["target"] as Object).get("volatiles") as Dictionary).has("cond_254")

static func _m256_on_hit(ctx: Dictionary) -> Variant:
	# #256 (data/moves.ts:18580-18587)
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var vols: Dictionary = pkmn.get("volatiles")
	var layers: int = int((vols["cond_254"] as Dictionary).get("layers", 1)) if vols.has("cond_254") else 1
	layers = clampi(layers, 1, 3)
	var amt: int = EventCoreRef.modify(int(pkmn.get("max_hp")), M256_HEAL_FACTORS[layers - 1])
	var ok: bool = _is_healed(battle.call("heal", amt, pkmn, pkmn, ctx["effect"]))
	if not ok:
		battle.call("mark_last_move", "failed", true)
	pkmn.call("remove_volatile", "cond_254")
	return true if ok else EventCoreRef.NOT_FAIL

# --- Status cures & transfer (#287, #375, #664, #740) ---

static func _m287_on_hit(ctx: Dictionary) -> Variant:
	# #287 (data/moves.ts:14920-14923)
	var pkmn: Object = ctx["target"]
	var st: int = int(pkmn.get("status"))
	if st == StatsRef.STATUS_NONE or st == StatsRef.STATUS_SLP or st == StatsRef.STATUS_FRZ:
		return false
	pkmn.call("cure_status")
	return EventCoreRef.NO_CHANGE

static func _m375_on_try_hit(ctx: Dictionary) -> Variant:
	# #375 (data/moves.ts:14200-14203)
	var src: Object = ctx["source"]
	var st: int = int(src.get("status"))
	if st == StatsRef.STATUS_NONE:
		return false
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	move["status"] = st
	return EventCoreRef.NO_CHANGE

static func _m375_self_on_hit(ctx: Dictionary) -> Variant:
	# #375 (data/moves.ts:14205-14207)
	(ctx["target"] as Object).call("cure_status")
	return EventCoreRef.NO_CHANGE

static func _m664_on_after_move(ctx: Dictionary) -> Variant:
	# #664 (data/moves.ts:17364-17378)
	var battle: Object = ctx["battle"]
	var user: Object = ctx["target"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if bool(user.get("fainted")) or not move.has("hit_targets") or bool(move.get("has_ability_125_suppress", false)):
		for pkmn in (battle.call("get_all_active") as Array):
			if pkmn is Object:
				(pkmn as Object).call("erase_volatile_logged", "cond_664", true)
		return EventCoreRef.NO_CHANGE
	var hit_targets: Array = move.get("hit_targets", [])
	var num_targets: int = hit_targets.size()
	for pkmn in hit_targets:
		if not (pkmn is Object):
			continue
		var p: Object = pkmn
		if p != user and bool(p.get("is_active")):
			var had_vol: bool = bool(p.call("remove_volatile", "cond_664"))
			if (had_vol or num_targets > 1) and int(p.get("status")) == StatsRef.STATUS_BRN:
				p.call("cure_status")
	return EventCoreRef.NO_CHANGE

static func _m740_self_on_hit(ctx: Dictionary) -> Variant:
	# #740 (data/moves.ts:17394-17402)
	var src: Object = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var s: Object = src.get("side")
	if s != null:
		var cured_any: bool = false
		for ally in (s.get("pokemon") as Array):
			if not (ally is Object):
				continue
			if ally != src and ((ally as Object).get("volatiles") as Dictionary).has("cond_164") and not bool(move.get("infiltrates", false)):
				continue
			if bool((ally as Object).call("cure_status")):
				cured_any = true
		if cured_any:
			(ctx["battle"] as Object).call("emit_event", "cureteam", {"side": int(s.get("id")), "from": "move:740"})
	return EventCoreRef.NO_CHANGE

# --- PP drain (#180, #826) ---

static func _m180_on_hit(ctx: Dictionary) -> Variant:
	# #180 (data/moves.ts:17642-17650)
	var target: Object = ctx["target"]
	var lmid: int = int((target.get("last_move") as Dictionary).get("id", 0))
	if lmid <= 0:
		return false
	if int(target.call("deduct_pp", lmid, 4)) <= 0:
		return false
	return EventCoreRef.NO_CHANGE

static func _m826_sec_on_hit(ctx: Dictionary) -> Variant:
	# #826 (data/moves.ts:4470-4479)
	var target: Object = ctx["target"]
	if int(target.get("hp")) <= 0:
		return EventCoreRef.NO_CHANGE
	var lmid: int = int((target.get("last_move") as Dictionary).get("id", 0))
	if lmid <= 0:
		return EventCoreRef.NO_CHANGE
	target.call("deduct_pp", lmid, 3)
	return EventCoreRef.NO_CHANGE

# --- Stat tricks, weight loss, field buffs, & dynamic type/category ---

static func _m187_on_hit(ctx: Dictionary) -> Variant:
	# #187 (data/moves.ts:1225-1231)
	var battle: Object = ctx["battle"]
	var target: Object = ctx["target"]
	var mhp: int = int(target.get("max_hp"))
	if int(target.get("hp")) * 2 <= mhp or int((target.get("boosts") as Dictionary).get("atk", 0)) >= 6 or mhp == 1:
		return false
	battle.call("direct_damage", float(mhp) / 2.0, target, target, ctx["effect"])
	battle.call("boost", {"atk": 12}, target)
	return EventCoreRef.NO_CHANGE

static func _m475_on_try_hit(ctx: Dictionary) -> Variant:
	# #475 (data/moves.ts:888-893; ability #126)
	var pkmn: Object = ctx["target"]
	var has_contrary: bool = bool(pkmn.call("has_ability", 126))
	var spe_b: int = int((pkmn.get("boosts") as Dictionary).get("spe", 0))
	if (not has_contrary and spe_b == 6) or (has_contrary and spe_b == -6):
		return false
	return EventCoreRef.NO_CHANGE

static func _m475_on_hit(ctx: Dictionary) -> Variant:
	# #475 (data/moves.ts:897-902)
	var pkmn: Object = ctx["target"]
	var w: int = int(pkmn.get("weight_hg"))
	if w > 1:
		pkmn.set("weight_hg", maxi(1, w - 1000))
	return EventCoreRef.NO_CHANGE

static func _m499_on_hit(ctx: Dictionary) -> Variant:
	# #499 (data/moves.ts:2563-2566)
	var tgt: Object = ctx["target"]
	tgt.call("clear_boosts")
	(ctx["battle"] as Object).call("emit_event", "clearboost", {"from": "move:499"}, tgt)
	return EventCoreRef.NO_CHANGE

static func _m563_on_hit_field(ctx: Dictionary) -> Variant:
	# #563 (data/moves.ts:15469-15487)
	var battle: Object = ctx["battle"]
	var source: Object = ctx["source"]
	var targets: Array = []
	var any_airborne: bool = false
	for pkmn in (battle.call("get_all_active") as Array):
		if not (pkmn is Object):
			continue
		if not bool((pkmn as Object).call("run_immunity", "ground", false)):
			battle.call("mark_last_move", "immune", true)
			any_airborne = true
			continue
		if bool((pkmn as Object).call("has_type", "grass")):
			targets.append(pkmn)
	if targets.is_empty() and not any_airborne:
		return false
	for pkmn in targets:
		battle.call("boost", {"atk": 1, "spa": 1}, pkmn, source)
	return EventCoreRef.NO_CHANGE

static func _m576_on_hit(ctx: Dictionary) -> Variant:
	# #576 (data/moves.ts:19658-19668)
	var boosts: Dictionary = (ctx["target"] as Object).get("boosts")
	var success: bool = false
	for k in boosts.keys():
		var v: int = int(boosts[k])
		if v == 0:
			continue
		boosts[k] = -v
		success = true
	if success:
		(ctx["battle"] as Object).call("emit_event", "invertboost", {"from": "move:576"}, ctx["target"])
	return EventCoreRef.NO_CHANGE if success else false

static func _m579_on_hit_field(ctx: Dictionary) -> Variant:
	# #579 (data/moves.ts:5859-5876)
	var battle: Object = ctx["battle"]
	var source: Object = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var targets: Array = []
	for pkmn in (battle.call("get_all_active") as Array):
		if pkmn is Object and bool((pkmn as Object).call("has_type", "grass")):
			targets.append(pkmn)
	var success: bool = false
	for target in targets:
		var r: Variant = battle.call("boost", {"def": 1}, target, source, move)
		if r is bool and bool(r):
			success = true
	return success

static func _m599_on_hit(ctx: Dictionary) -> Variant:
	# #599 (data/moves.ts:20340-20345)
	var target: Object = ctx["target"]
	var st: int = int(target.get("status"))
	if st == StatsRef.STATUS_PSN or st == StatsRef.STATUS_TOX:
		var r: Variant = (ctx["battle"] as Object).call("boost", {"atk": -1, "spa": -1, "spe": -1}, target, ctx["source"], ctx["effect"])
		return r is bool and bool(r)
	return false

static func _m686_on_modify_type(ctx: Dictionary) -> Variant:
	# #686 (data/moves.ts:15037-15043)
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var types_arr: Array = (ctx["target"] as Object).call("get_types")
	if not types_arr.is_empty():
		var mtype: String = str(types_arr[0]).to_lower()
		if mtype == "???" and types_arr.size() > 1:
			mtype = str(types_arr[1]).to_lower()
		move["type"] = mtype
	return EventCoreRef.NO_CHANGE

static func _m722_on_modify_move(ctx: Dictionary) -> Variant:
	# #722 (data/moves.ts:13348-13350)
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var pkmn: Object = ctx["target"]
	if int(pkmn.call("get_stat", "atk", false, true)) > int(pkmn.call("get_stat", "spa", false, true)):
		move["damage_class"] = "physical"
	return EventCoreRef.NO_CHANGE

static func _m739_on_hit(ctx: Dictionary) -> Variant:
	# #739 (data/moves.ts:6233-6238)
	var battle: Object = ctx["battle"]
	battle.call("emit_event", "clearallboost", {"from": "move:739"})
	for pkmn in (battle.call("get_all_active") as Array):
		if pkmn is Object:
			(pkmn as Object).call("clear_boosts")
	return EventCoreRef.NO_CHANGE

static func _m748_on_try(ctx: Dictionary) -> Variant:
	# #748 (data/moves.ts:12800-12805)
	var src: Object = ctx["target"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var vols: Dictionary = src.get("volatiles")
	if vols.has("cond_748"):
		return false
	if vols.has("trapped"):
		move.erase("volatile")
		move.erase("volatile_status")
	return EventCoreRef.NO_CHANGE

static func _cond748_on_trap_pokemon(ctx: Dictionary) -> Variant:
	# #748 (data/moves.ts:12810-12812)
	(ctx["target"] as Object).call("try_trap")
	return EventCoreRef.NO_CHANGE

static func _m775_on_try(ctx: Dictionary) -> Variant:
	# #775 (data/moves.ts:2507-2509)
	var src: Object = ctx["target"]
	var mhp: int = int(src.get("max_hp"))
	if int(src.get("hp")) * 100 <= mhp * 33 or mhp == 1:
		return false
	return EventCoreRef.NO_CHANGE

static func _m775_on_try_hit(ctx: Dictionary) -> Variant:
	# #775 (data/moves.ts:2510-2513)
	var pkmn: Object = ctx["target"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var b_res: Variant = (ctx["battle"] as Object).call("boost", move.get("boosts", {}), pkmn, pkmn, move)
	if not (b_res is bool and bool(b_res)):
		return EventCoreRef.NULL
	move.erase("boosts")
	return EventCoreRef.NO_CHANGE

static func _m775_on_hit(ctx: Dictionary) -> Variant:
	# #775 (data/moves.ts:2514-2516)
	var pkmn: Object = ctx["target"]
	(ctx["battle"] as Object).call("direct_damage", float(int(pkmn.get("max_hp")) * 33) / 100.0, pkmn, pkmn, ctx["effect"])
	return EventCoreRef.NO_CHANGE
