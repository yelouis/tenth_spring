# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch C1 type-change, stat-swap/copy, pivot, move-call/copy, and team-cure moves
# (Item 109 / Slice 6a, 38 moves) translated from pokemon-showdown@0.11.11 data/moves.ts:
#   Types (9):         160, 176, 293, 487, 513, 567, 571, 682, 750
#   Stats (9):         144, 244, 379, 384, 385, 391, 470, 471, 683
#   Pivots (3):        100, 226, 575
#   Calls/copies (13): 102, 119, 166, 214, 267, 274, 277, 289, 382, 383, 495, 511, 689
#   Cures/misc (4):    215, 312, 367, 816
# Gen 8 mod entries only change flags/isNonstandard (already in battle_move_meta_gen8.json).
# Doubles-only, Terastallization, Dynamax, and Z/Max branches are omitted with line refs.

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const ALL_TYPE_NAMES: Array[String] = [
	"bug", "dark", "dragon", "electric", "fairy", "fighting",
	"fire", "flying", "ghost", "grass", "ground", "ice",
	"normal", "poison", "psychic", "rock", "steel", "water",
]
const M513_BLOCKED_DEXES: Array[int] = [493, 773]
const CRIT_STAGE_VOLATILES: Array[String] = ["cond_913", "cond_116", "cond_673"]
const BOOST_KEYS: Array[String] = ["atk", "def", "spa", "spd", "spe", "accuracy", "evasion"]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/effects/moves_batch_c1.gd") as GDScript

	# --- Types (9: #160, #176, #293, #487, #513, #567, #571, #682, #750) ---
	_reg_move(event_core, 160, {"onHit": Callable(scr, "_m160_on_hit")}) # :2795-2813
	_reg_move(event_core, 176, {"onHit": Callable(scr, "_m176_on_hit")}) # :2814-2848
	_reg_move(event_core, 293, {"onHit": Callable(scr, "_m293_on_hit")}) # :2154-2183
	_reg_move(event_core, 487, {"onHit": Callable(scr, "_on_hit_set_type").bind("water", true)}) # :17180-17202
	_reg_move(event_core, 513, {"onHit": Callable(scr, "_m513_on_hit")}) # :14878-14909
	_reg_move(event_core, 567, {"onHit": Callable(scr, "_on_hit_add_type").bind("ghost")}) # :19906-19933
	_reg_move(event_core, 571, {"onHit": Callable(scr, "_on_hit_add_type").bind("grass")}) # :6126-6144
	_reg_move(event_core, 682, {"onTryMove": Callable(scr, "_m682_on_try_move")}, {"self_on_hit": Callable(scr, "_m682_self_on_hit")}) # :2092-2117
	_reg_move(event_core, 750, {"onHit": Callable(scr, "_on_hit_set_type").bind("psychic", false)}) # :10741-10756

	# --- Stats swapped or copied (9: #144, #244, #379, #384, #385, #391, #470, #471, #683) ---
	_reg_move(event_core, 144, {"onHit": Callable(scr, "_m144_on_hit")}) # :19822-19838
	_reg_move(event_core, 244, {"onHit": Callable(scr, "_m244_on_hit")}) # :14214-14246
	# #379 (:13814-13853; copied by #226 via onCopy)
	var swap_atk_def := Callable(scr, "_cond379_swap_atk_def")
	_reg_cond(event_core, "cond_379", {
		"onStart": swap_atk_def,
		"onCopy": swap_atk_def,
		"onEnd": swap_atk_def,
		"onRestart": Callable(scr, "_cond379_on_restart"),
	})
	_reg_move(event_core, 384, {"onHit": Callable(scr, "_on_hit_swap_boosts").bind(["atk", "spa"])}) # :13785-13813
	_reg_move(event_core, 385, {"onHit": Callable(scr, "_on_hit_swap_boosts").bind(["def", "spd"])}) # :7975-8003
	_reg_move(event_core, 391, {"onHit": Callable(scr, "_on_hit_swap_boosts").bind(BOOST_KEYS)}) # :8450-8478
	_reg_move(event_core, 470, {"onHit": Callable(scr, "_on_hit_split_stats").bind(["def", "spd"])}) # :7952-7974
	_reg_move(event_core, 471, {"onHit": Callable(scr, "_on_hit_split_stats").bind(["atk", "spa"])}) # :13762-13784
	_reg_move(event_core, 683, {"onHit": Callable(scr, "_m683_on_hit")}) # :17424-17443

	# --- Pivots (3: #100, #226, #575) ---
	_reg_move(event_core, 100, {"onTry": Callable(scr, "_m100_on_try")}) # :19161-19178
	_reg_move(event_core, 226, {"onHit": Callable(scr, "_m226_on_hit")}, {"self_on_hit": Callable(scr, "_m226_self_on_hit")}) # :1092-1118
	_reg_move(event_core, 575, {"onHit": Callable(scr, "_m575_on_hit")}) # :13168-13188

	# --- Calls & copies (13: #102, #119, #166, #214, #267, #274, #277, #289, #382, #383, #495, #511, #689) ---
	_reg_move(event_core, 102, {"onHit": Callable(scr, "_on_hit_copy_move").bind(102, "fails_copied_by_102", false)}) # :11841-11878
	_reg_move(event_core, 119, {"onTryHit": Callable(scr, "_m119_on_try_hit")}) # :12030-12053
	_reg_move(event_core, 166, {"onHit": Callable(scr, "_on_hit_copy_move").bind(166, "not_copied_by_166", true)}) # :16548-16584
	_reg_move(event_core, 214, {"onTry": Callable(scr, "_m214_on_try"), "onHit": Callable(scr, "_m214_on_hit")}) # :16860-16896
	_reg_move(event_core, 267, {"onTryHit": Callable(scr, "_m267_on_try_hit")}) # :12601-12629
	_reg_move(event_core, 274, {"onHit": Callable(scr, "_m274_on_hit")}) # :608-642
	# #277 (:10694-10740)
	_reg_cond(event_core, "cond_277", {
		"onStart": Callable(scr, "_cond277_on_start"),
		"onTryHit": Callable(scr, "_cond277_on_try_hit"),
		"onAllyTryHitSide": Callable(scr, "_cond277_on_ally_try_hit_side"),
	}, {"duration": 1, "priorities": {"onTryHit": 2}})
	# #289 (:17098-17131)
	_reg_cond(event_core, "cond_289", {
		"onAnyPrepareHit": Callable(scr, "_cond289_on_any_prepare_hit"),
	}, {"duration": 1, "priorities": {"onAnyPrepareHit": -1}})
	# #382 (:11530-11568)
	_reg_move(event_core, 382, {"onTryHit": Callable(scr, "_m382_on_try_hit")})
	_reg_cond(event_core, "cond_382", {
		"onBasePower": Callable(scr, "_cond382_on_base_power"),
	}, {"duration": 1, "priorities": {"onBasePower": 12}})
	_reg_move(event_core, 383, {"onHit": Callable(scr, "_m383_on_hit")}) # :2849-2873
	_reg_move(event_core, 495, {"onHit": Callable(scr, "_on_hit_queue_order").bind(true)}) # :195-218
	_reg_move(event_core, 511, {"onHit": Callable(scr, "_on_hit_queue_order").bind(false)}) # :14449-14470
	_reg_move(event_core, 689, {"onHit": Callable(scr, "_m689_on_hit")}) # :9644-9677

	# --- Team cures & misc (4: #215, #312, #367, #816) ---
	_reg_move(event_core, 215, {"onHit": Callable(scr, "_on_hit_team_cure").bind(43, false)}) # :8243-8275
	_reg_move(event_core, 312, {"onHit": Callable(scr, "_on_hit_team_cure").bind(157, true)}) # :556-590
	_reg_move(event_core, 367, {"onHit": Callable(scr, "_m367_on_hit")}) # :137-167
	_reg_move(event_core, 816, {"onHit": Callable(scr, "_m816_on_hit")}) # :9859-9874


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

static func _resolve_ref(v: Variant) -> Object:
	return (v as WeakRef).get_ref() as Object if v is WeakRef else (v as Object if v is Object else null)

static func _move_with_flags(battle: Object, mv: Dictionary, mid: int) -> Dictionary:
	return mv if mv.has("flags") else (battle.call("lookup_move", mid) as Dictionary)

static func _set_single_type(battle: Object, tgt: Object, new_type: String, return_null_on_fail: bool) -> Variant:
	var cur: Array = tgt.call("get_types")
	var already_same: bool = cur.size() == 1 and str(cur[0]).to_lower() == new_type
	if already_same or not bool(tgt.call("set_type", new_type)):
		if return_null_on_fail:
			battle.call("mark_last_move", "failed", true)
			return EventCoreRef.NULL
		return false
	return EventCoreRef.NO_CHANGE


# --- Types (#160, #176, #293, #487, #513, #567, #571, #682, #750) ---

static func _m160_on_hit(ctx: Dictionary) -> Variant:
	# #160 (data/moves.ts:2804-2808)
	var tgt: Object = ctx["target"]
	var mlist: Array = tgt.get("moves")
	if mlist.is_empty():
		return false
	var mid0: int = int((mlist[0] as Dictionary).get("move_id", 0))
	var mtype: String = str(((ctx["battle"] as Object).call("lookup_move", mid0) as Dictionary).get("type", "")).to_lower()
	if mtype == "" or bool(tgt.call("has_type", mtype)) or not bool(tgt.call("set_type", mtype)):
		return false
	return EventCoreRef.NO_CHANGE

static func _m176_on_hit(ctx: Dictionary) -> Variant:
	# #176 (data/moves.ts:2823-2843)
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var lmu: Variant = tgt.get("last_move_used")
	var atk_type: String = ""
	if lmu is Dictionary and not (lmu as Dictionary).is_empty():
		atk_type = str((lmu as Dictionary).get("type", "")).to_lower()
	elif lmu is int and int(lmu) > 0:
		atk_type = str((battle.call("lookup_move", int(lmu)) as Dictionary).get("type", "")).to_lower()
	if atk_type == "" or atk_type == "???":
		return false
	var possible: Array[String] = []
	for tname in ALL_TYPE_NAMES:
		if bool(src.call("has_type", tname)):
			continue
		if AssetDBRef.type_effectiveness(atk_type, [tname]) < 0.75:
			possible.append(tname)
	if possible.is_empty():
		return false
	var chosen: String = str(battle.get("rng").sample(BattleRandomRef.DRAW_MOVE_176, possible))
	if not bool(src.call("set_type", chosen)):
		return false
	return EventCoreRef.NO_CHANGE

static func _m293_on_hit(ctx: Dictionary) -> Variant:
	# #293 (data/moves.ts:2164-2178)
	var battle: Object = ctx["battle"]
	var fld: Object = battle.get("field")
	var tid: int = int(fld.get("terrain_id")) if fld != null else FieldStateRef.TERRAIN_NONE
	var new_type: String = "normal"
	match tid:
		FieldStateRef.TERRAIN_ELECTRIC: new_type = "electric"
		FieldStateRef.TERRAIN_GRASSY: new_type = "grass"
		FieldStateRef.TERRAIN_MISTY: new_type = "fairy"
		FieldStateRef.TERRAIN_PSYCHIC: new_type = "psychic"
	return _set_single_type(battle, ctx["target"], new_type, false)

static func _on_hit_set_type(ctx: Dictionary, new_type: String, return_null_on_fail: bool) -> Variant:
	# #487 (:17189-17197) & #750 (:10750-10753)
	return _set_single_type(ctx["battle"], ctx["target"], new_type, return_null_on_fail)

static func _m513_on_hit(ctx: Dictionary) -> Variant:
	# #513 (data/moves.ts:14887-14904; Gen 9 tera check :14889 omitted)
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	# data/moves.ts:14888 source.species.num (493/773) -> species_dex
	if int(src.get("species_dex")) in M513_BLOCKED_DEXES:
		return false
	var new_base: Array[String] = []
	for t in (tgt.call("get_types", true) as Array):
		var lt: String = str(t).to_lower()
		if lt != "???":
			new_base.append(lt)
	var tgt_added: String = str(tgt.get("added_type")).to_lower()
	if new_base.is_empty():
		if tgt_added != "":
			new_base.append("normal")
		else:
			return false
	src.call("set_type", new_base)
	src.set("added_type", tgt_added)
	return EventCoreRef.NO_CHANGE

static func _on_hit_add_type(ctx: Dictionary, add_t: String) -> Variant:
	# #567 (:19916-19928; doubles-only #174 glitch :19921-19927 omitted) & #571 (:6135-6139)
	var tgt: Object = ctx["target"]
	if bool(tgt.call("has_type", add_t)) or not bool(tgt.call("add_type", add_t)):
		return false
	return EventCoreRef.NO_CHANGE

static func _m682_on_try_move(ctx: Dictionary) -> Variant:
	# #682 (data/moves.ts:2102-2107)
	if bool((ctx["target"] as Object).call("has_type", "fire")):
		return EventCoreRef.NO_CHANGE
	(ctx["battle"] as Object).call("mark_last_move", "failed", true)
	return EventCoreRef.NULL

static func _m682_self_on_hit(ctx: Dictionary) -> Variant:
	# #682 (data/moves.ts:2108-2113)
	var pkmn: Object = ctx["target"]
	var next_types: Array[String] = []
	for t in (pkmn.call("get_types", true) as Array):
		var lt: String = str(t).to_lower()
		next_types.append("???" if lt == "fire" else lt)
	pkmn.call("set_type", next_types)
	return EventCoreRef.NO_CHANGE


# --- Stats swapped or copied (#144, #244, #379, #384, #385, #391, #470, #471, #683) ---

static func _m144_on_hit(ctx: Dictionary) -> Variant:
	# #144 (data/moves.ts:19831-19833)
	return bool((ctx["source"] as Object).call("transform_into", ctx["target"]))

static func _m244_on_hit(ctx: Dictionary) -> Variant:
	# #244 (data/moves.ts:14223-14241; Max crit volatile :14229,:14236 omitted)
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var tb: Dictionary = tgt.get("boosts")
	var sb: Dictionary = src.get("boosts")
	for k in tb.keys():
		sb[k] = int(tb[k])
	# data/moves.ts:14225
	(ctx["battle"] as Object).call("emit_event", "copyboost", {"target_side": int((tgt.get("side") as Object).get("id")), "from": "move:244"}, src)
	for vk in CRIT_STAGE_VOLATILES:
		src.call("remove_volatile", vk)
	var tvols: Dictionary = tgt.get("volatiles")
	for vk in CRIT_STAGE_VOLATILES:
		if tvols.has(vk):
			src.call("add_volatile", vk)
			var svols: Dictionary = src.get("volatiles")
			if vk == "cond_913" and svols.has(vk) and tvols[vk] is Dictionary:
				(svols[vk] as Dictionary)["has_dragon_type"] = bool((tvols[vk] as Dictionary).get("has_dragon_type", false))
	return EventCoreRef.NO_CHANGE

static func _cond379_swap_atk_def(ctx: Dictionary) -> Variant:
	# #379 (data/moves.ts:13825-13844)
	var ss: Dictionary = (ctx["target"] as Object).get("stored_stats")
	var tmp: int = int(ss.get("atk", 1))
	ss["atk"] = int(ss.get("def", 1))
	ss["def"] = tmp
	return EventCoreRef.NO_CHANGE

static func _cond379_on_restart(ctx: Dictionary) -> Variant:
	# #379 (data/moves.ts:13845-13847)
	(ctx["target"] as Object).call("remove_volatile", "cond_379")
	return EventCoreRef.NO_CHANGE

static func _on_hit_swap_boosts(ctx: Dictionary, keys: Array) -> Variant:
	# #384 (:13794-13808), #385 (:7984-7998), #391 (:8459-8473)
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var tb: Dictionary = tgt.get("boosts")
	var sb: Dictionary = src.get("boosts")
	var to_src: Dictionary = {}
	var to_tgt: Dictionary = {}
	for k in keys:
		to_src[k] = int(tb.get(k, 0))
		to_tgt[k] = int(sb.get(k, 0))
	src.call("set_boost", to_src)
	tgt.call("set_boost", to_tgt)
	# data/moves.ts:13807,7997,8472
	var battle: Object = ctx["battle"]
	battle.call("emit_event", "swapboost", {"target_side": int((tgt.get("side") as Object).get("id")), "stats": keys.duplicate(), "from": battle.call("format_effect_id", ctx["effect"])}, src)
	return EventCoreRef.NO_CHANGE

static func _on_hit_split_stats(ctx: Dictionary, keys: Array) -> Variant:
	# #470 (:7961-7969) & #471 (:13771-13779)
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	if int(src.get("alpha_mult")) > 1 or int(tgt.get("alpha_mult")) > 1:
		return false
	var ts: Dictionary = tgt.get("stored_stats")
	var ss: Dictionary = src.get("stored_stats")
	for k in keys:
		var avg: int = (int(ts.get(k, 1)) + int(ss.get(k, 1))) / 2
		ts[k] = avg
		ss[k] = avg
	return EventCoreRef.NO_CHANGE

static func _m683_on_hit(ctx: Dictionary) -> Variant:
	# #683 (data/moves.ts:17433-17438)
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	if int(src.get("alpha_mult")) > 1 or int(tgt.get("alpha_mult")) > 1:
		return false
	var ts: Dictionary = tgt.get("stored_stats")
	var ss: Dictionary = src.get("stored_stats")
	var tmp: int = int(ts.get("spe", 1))
	ts["spe"] = int(ss.get("spe", 1))
	ss["spe"] = tmp
	return EventCoreRef.NO_CHANGE


# --- Pivots (#100, #226, #575) ---

static func _m100_on_try(ctx: Dictionary) -> Variant:
	# #100 (data/moves.ts:19170-19172)
	return int((ctx["battle"] as Object).call("can_switch", (ctx["target"] as Object).get("side"))) > 0

static func _m226_on_hit(ctx: Dictionary) -> Variant:
	# #226 (data/moves.ts:1101-1107; Gen 9 commanding check :1102 omitted)
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	if int(battle.call("can_switch", tgt.get("side"))) <= 0:
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NOT_FAIL
	return EventCoreRef.NO_CHANGE

static func _m226_self_on_hit(ctx: Dictionary) -> Variant:
	# #226 (data/moves.ts:1108-1112)
	(ctx["target"] as Object).set("skip_before_switch_out_event_flag", true)
	return EventCoreRef.NO_CHANGE

static func _m575_on_hit(ctx: Dictionary) -> Variant:
	# #575 (data/moves.ts:13177-13182; ability #240 branch preserved)
	var tgt: Object = ctx["target"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var res: Variant = (ctx["battle"] as Object).call("boost", {"atk": -1, "spa": -1}, tgt, ctx["source"])
	if not (res is bool and bool(res)) and not bool(tgt.call("has_ability", 240)):
		move.erase("self_switch")
	return EventCoreRef.NO_CHANGE


# --- Calls & copies (#102, #119, #166, #214, #267, #274, #277, #289, #382, #383, #495, #511, #689) ---

static func _on_hit_copy_move(ctx: Dictionary, own_id: int, block_flag: String, permanent: bool) -> Variant:
	# #102 (:11853-11873) & #166 (:16561-16579); Z/Max checks (:11858,:16564) omitted.
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var lm: Dictionary = tgt.get("last_move")
	var lmid: int = int(lm.get("id", 0))
	if bool(src.get("transformed")) or lmid <= 0 or bool(src.call("has_move", lmid)):
		return false
	var mv_data: Dictionary = _move_with_flags(battle, lm, lmid)
	if BattleActionsRef._has_flag(mv_data, block_flag):
		return false
	var src_moves: Array = src.get("moves")
	var slot_idx: int = -1
	for i in range(src_moves.size()):
		if int((src_moves[i] as Dictionary).get("move_id", 0)) == own_id:
			slot_idx = i
			break
	if slot_idx < 0:
		return false
	var base_mv: Dictionary = battle.call("lookup_move", lmid)
	var pp: int = int(base_mv.get("pp", lm.get("pp", 5)))
	var new_slot: Dictionary = {
		"move_id": lmid,
		"pp": pp,
		"max_pp": pp,
		"disabled": false,
		"disabled_hidden": false,
		"disabled_source": "",
		"used": false,
	}
	if not permanent:
		new_slot["virtual"] = true
	src_moves[slot_idx] = new_slot
	if permanent:
		var base_moves: Array = src.get("base_moves")
		if slot_idx < base_moves.size():
			base_moves[slot_idx] = new_slot
	return EventCoreRef.NO_CHANGE

static func _m119_on_try_hit(ctx: Dictionary) -> Variant:
	# #119 (data/moves.ts:12040-12047; Z/Max :12042 omitted)
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var lm: Dictionary = tgt.get("last_move")
	var lmid: int = int(lm.get("id", 0))
	if lmid <= 0:
		return false
	if not BattleActionsRef._has_flag(_move_with_flags(battle, lm, lmid), "mirror"):
		return false
	BattleActionsRef.use_move(battle, battle.call("lookup_move", lmid), ctx["source"], {"target": tgt})
	return EventCoreRef.NULL

static func _m214_on_try(ctx: Dictionary) -> Variant:
	# #214 (data/moves.ts:16870-16872; ability #213 branch preserved)
	var src: Object = ctx["target"]
	return int(src.get("status")) == StatsRef.STATUS_SLP or bool(src.call("has_ability", 213))

static func _m214_on_hit(ctx: Dictionary) -> Variant:
	# #214 (data/moves.ts:16873-16890; Z/Max :16879 omitted)
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var choices: Array[int] = []
	for ms in (pkmn.get("moves") as Array):
		var mid: int = int((ms as Dictionary).get("move_id", 0))
		if mid <= 0:
			continue
		var mv: Dictionary = battle.call("lookup_move", mid)
		if BattleActionsRef._has_flag(mv, "not_called_by_214") or BattleActionsRef._has_flag(mv, "charge"):
			continue
		choices.append(mid)
	if choices.is_empty():
		return false
	var chosen_id: int = int(battle.get("rng").sample(BattleRandomRef.DRAW_MOVE_214, choices))
	BattleActionsRef.use_move(battle, battle.call("lookup_move", chosen_id), pkmn)
	return EventCoreRef.NO_CHANGE

static func _m267_on_try_hit(ctx: Dictionary) -> Variant:
	# #267 (data/moves.ts:12611-12624)
	var battle: Object = ctx["battle"]
	var fld: Object = battle.get("field")
	var tid: int = int(fld.get("terrain_id")) if fld != null else FieldStateRef.TERRAIN_NONE
	var call_id: int = 161
	match tid:
		FieldStateRef.TERRAIN_ELECTRIC: call_id = 85
		FieldStateRef.TERRAIN_GRASSY: call_id = 412
		FieldStateRef.TERRAIN_MISTY: call_id = 585
		FieldStateRef.TERRAIN_PSYCHIC: call_id = 94
	BattleActionsRef.use_move(battle, battle.call("lookup_move", call_id), ctx["source"], {"target": ctx["target"]})
	return EventCoreRef.NULL

static func _m274_on_hit(ctx: Dictionary) -> Variant:
	# #274 (data/moves.ts:618-637; Z/Max :625 omitted)
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var choices: Array[int] = []
	var t_side: Object = tgt.get("side")
	if t_side != null:
		for ally in (t_side.get("pokemon") as Array):
			if ally == tgt or not (ally is Object):
				continue
			for ms in ((ally as Object).get("moves") as Array):
				var mid: int = int((ms as Dictionary).get("move_id", 0))
				if mid <= 0:
					continue
				var mv: Dictionary = battle.call("lookup_move", mid)
				if BattleActionsRef._has_flag(mv, "not_called_by_274"):
					continue
				choices.append(mid)
	if choices.is_empty():
		return false
	var chosen_id: int = int(battle.get("rng").sample(BattleRandomRef.DRAW_MOVE_274, choices))
	BattleActionsRef.use_move(battle, battle.call("lookup_move", chosen_id), tgt)
	return EventCoreRef.NO_CHANGE

static func _cond277_on_start(ctx: Dictionary) -> Variant:
	# #277 (data/moves.ts:10707-10712)
	var eff: Variant = ctx["effect"]
	if eff is Dictionary and EventCoreRef.effect_type_of(eff as Dictionary) == "Move":
		(ctx["state"] as Dictionary)["ability_158_boosted"] = bool((eff as Dictionary).get("ability_158_boosted", false))
	return EventCoreRef.NO_CHANGE

static func _cond277_on_try_hit(ctx: Dictionary) -> Variant:
	# #277 (data/moves.ts:10714-10723)
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if tgt == src or bool(move.get("has_bounced", false)) or not BattleActionsRef._has_flag(move, "reflectable") or bool(tgt.call("is_semi_invulnerable")):
		return EventCoreRef.NO_CHANGE
	var battle: Object = ctx["battle"]
	var new_mv: Dictionary = (battle.call("lookup_move", int(move.get("id", 0))) as Dictionary).duplicate(true)
	new_mv["has_bounced"] = true
	new_mv["ability_158_boosted"] = bool((ctx["state"] as Dictionary).get("ability_158_boosted", false))
	BattleActionsRef.use_move(battle, new_mv, tgt, {"target": src})
	return EventCoreRef.NULL

static func _cond277_on_ally_try_hit_side(ctx: Dictionary) -> Variant:
	# #277 (data/moves.ts:10724-10734)
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if bool(tgt.call("is_ally", src)) or bool(move.get("has_bounced", false)) or not BattleActionsRef._has_flag(move, "reflectable") or bool(tgt.call("is_semi_invulnerable")):
		return EventCoreRef.NO_CHANGE
	var battle: Object = ctx["battle"]
	var holder: Object = _resolve_ref((ctx["state"] as Dictionary).get("target_ref"))
	if holder == null:
		holder = ctx["effect_holder"] as Object
	var new_mv: Dictionary = (battle.call("lookup_move", int(move.get("id", 0))) as Dictionary).duplicate(true)
	new_mv["has_bounced"] = true
	new_mv["ability_158_boosted"] = false
	BattleActionsRef.use_move(battle, new_mv, holder, {"target": src})
	move["has_bounced"] = true
	return EventCoreRef.NULL

static func _cond289_on_any_prepare_hit(ctx: Dictionary) -> Variant:
	# #289 (data/moves.ts:17115-17125; Z/Max :17118 omitted)
	var user: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
	if user == null:
		user = ctx["effect_holder"] as Object
	if user == null or bool(user.call("_is_cond_507_lifted")):
		return EventCoreRef.NO_CHANGE
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if move.is_empty() or not BattleActionsRef._has_flag(move, "snatch") or str(move.get("source_effect", "")) == "cond_289":
		return EventCoreRef.NO_CHANGE
	user.call("remove_volatile", "cond_289")
	var battle: Object = ctx["battle"]
	BattleActionsRef.use_move(battle, battle.call("lookup_move", int(move.get("id", 0))), user)
	return EventCoreRef.NULL

static func _m382_on_try_hit(ctx: Dictionary) -> Variant:
	# #382 (data/moves.ts:11544-11555; Z/Max :11548 omitted)
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var pkmn: Object = ctx["source"]
	var act: Dictionary = battle.get("queue").call("will_move", tgt)
	if act.is_empty():
		return false
	var act_mv: Dictionary = act.get("move", {}) if act.get("move", null) is Dictionary else {}
	var mid: int = int(act_mv.get("id", 0))
	if mid <= 0 or (tgt.get("volatiles") as Dictionary).has("must_recharge"):
		return false
	var mv: Dictionary = battle.call("lookup_move", mid)
	if str(mv.get("damage_class", "")).to_lower() == "status" or BattleActionsRef._has_flag(mv, "fails_called_by_382"):
		return false
	pkmn.call("add_volatile", "cond_382")
	BattleActionsRef.use_move(battle, mv, pkmn, {"target": tgt})
	return EventCoreRef.NULL

static func _cond382_on_base_power(ctx: Dictionary) -> Variant:
	# #382 (data/moves.ts:11559-11561)
	ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	return EventCoreRef.NO_CHANGE

static func _m383_on_hit(ctx: Dictionary) -> Variant:
	# #383 (data/moves.ts:2858-2867; Z/Max :2862-2863 omitted)
	var battle: Object = ctx["battle"]
	var lm: Dictionary = battle.get("last_move")
	var lmid: int = int(lm.get("id", 0))
	if lmid <= 0:
		return EventCoreRef.NO_CHANGE
	if BattleActionsRef._has_flag(_move_with_flags(battle, lm, lmid), "fails_called_by_383"):
		return false
	BattleActionsRef.use_move(battle, battle.call("lookup_move", lmid), ctx["target"])
	return EventCoreRef.NO_CHANGE

static func _on_hit_queue_order(ctx: Dictionary, prioritize: bool) -> Variant:
	# #495 (:204-213) & #511 (:14458-14465)
	var battle: Object = ctx["battle"]
	if int(battle.get("active_per_half")) == 1:
		return false
	var act: Dictionary = battle.get("queue").call("will_move", ctx["target"])
	if act.is_empty():
		return false
	if prioritize:
		battle.get("queue").call("prioritize_action", act)
	else:
		act["order"] = 201
	return EventCoreRef.NO_CHANGE

static func _m689_on_hit(ctx: Dictionary) -> Variant:
	# #689 (data/moves.ts:9653-9672; Dynamax/Z/Max :9654,:9658 omitted)
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var lm: Dictionary = tgt.get("last_move")
	var lmid: int = int(lm.get("id", 0))
	if lmid <= 0:
		return false
	var mv_data: Dictionary = _move_with_flags(battle, lm, lmid)
	var vols: Dictionary = tgt.get("volatiles")
	var ms: Dictionary = tgt.call("get_move_data", lmid)
	if BattleActionsRef._has_flag(mv_data, "fails_instruct_689") or BattleActionsRef._has_flag(mv_data, "charge") or BattleActionsRef._has_flag(mv_data, "recharge") \
		or vols.has("cond_690") or vols.has("cond_264") or vols.has("cond_704") \
		or (not ms.is_empty() and int(ms.get("pp", 0)) <= 0):
		return false
	var q: Object = battle.get("queue")
	var res_acts: Array = q.call("resolve_actions", battle, {
		"choice": "move",
		"pokemon": tgt,
		"move": battle.call("lookup_move", lmid),
		"target_loc": int(tgt.get("last_move_target_loc")),
	})
	if not res_acts.is_empty():
		q.call("prioritize_action", res_acts[0])
	return EventCoreRef.NO_CHANGE


# --- Team cures & misc (#215, #312, #367, #816) ---

static func _on_hit_team_cure(ctx: Dictionary, block_ab: int, check_sub: bool) -> Variant:
	# #215 (:8252-8270; abilities #43/#283) & #312 (:566-585; abilities #157/#283 + cond_164)
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var t_side: Object = tgt.get("side")
	var success: bool = false
	if t_side != null:
		for ally in (t_side.get("pokemon") as Array):
			if not (ally is Object):
				continue
			var a: Object = ally
			if a != src and not bool(battle.call("suppressing_ability", a)):
				if bool(a.call("has_ability", block_ab)) or bool(a.call("has_ability", 283)):
					continue
				if check_sub and (a.get("volatiles") as Dictionary).has("cond_164") and not bool(move.get("infiltrates", false)):
					continue
			if bool(a.call("cure_status")):
				success = true
	if success and t_side != null:
		# data/moves.ts:8255,571
		battle.call("emit_event", "cureteam", {"side": int(t_side.get("id")), "from": battle.call("format_effect_id", move)})
	return success

static func _m367_on_hit(ctx: Dictionary) -> Variant:
	# #367 (data/moves.ts:146-162)
	var tgt: Object = ctx["target"]
	var boosts: Dictionary = tgt.get("boosts")
	var stats: Array[String] = []
	for sk in BOOST_KEYS:
		if int(boosts.get(sk, 0)) < 6:
			stats.append(sk)
	if stats.is_empty():
		return false
	var battle: Object = ctx["battle"]
	var chosen: String = str(battle.get("rng").sample(BattleRandomRef.DRAW_MOVE_367, stats))
	battle.call("boost", {chosen: 2}, tgt, ctx["source"], ctx["effect"])
	return EventCoreRef.NO_CHANGE

static func _m816_on_hit(ctx: Dictionary) -> Variant:
	# #816 (data/moves.ts:9868-9871)
	var pkmn: Object = ctx["target"]
	var h_res: Variant = (ctx["battle"] as Object).call("heal", EventCoreRef.modify(int(pkmn.get("max_hp")), 0.25), pkmn, ctx["source"], ctx["effect"])
	var healed: bool = (h_res is int and int(h_res) > 0) or (h_res is float and float(h_res) > 0.0) or (h_res is bool and bool(h_res))
	var cured: bool = bool(pkmn.call("cure_status"))
	return cured or healed
