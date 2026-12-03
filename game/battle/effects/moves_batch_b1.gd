# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch B1 volatile & trapping moves (Item 106 / Slice 5b part 1, 50 moves)
# translated from pokemon-showdown@0.11.11 data/moves.ts and data/mods/gen8/moves.ts:
#   50, 73, 99, 107, 111, 116, 164, 169, 170, 171, 174, 193, 194, 195, 199,
#   212, 213, 227, 259, 268, 269, 275, 281, 286, 288, 316, 335, 357, 373, 377,
#   392, 393, 445, 477, 479, 481, 582, 600, 614, 615, 662, 673, 675, 677, 738,
#   746, 749, 753, 783, 801.
# Gen 8 overrides applied verbatim: #174 (gen8/moves.ts:98-106), #268 (gen8/moves.ts:59-74).
# #481 has only doubles splash (data/moves.ts:5574-5583 adjacentAllies() omitted in singles).
# Doubles-only, CAP, Terastallization, and Z/Max branches are omitted with Showdown line refs.

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const DamageRef := preload("res://battle/damage.gd")

const COND477_IMMUNE_DEXES: Array[int] = [50, 51, 769, 770]
const COND477_IMMUNE_PID: int = 10038
const M783_DEX: int = 877
const M783_ALT_PID: int = 10187


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/effects/moves_batch_b1.gd") as GDScript

	# --- Trapping setters & residual stat-drop trap (8: #169, #212, #335, #615, #662, #677, #746, #753) ---
	for mid in [169, 212, 335]: # :17460, :11495, :1511
		_reg_move(event_core, mid, {"onHit": Callable(scr, "_on_hit_trap_status")})
	_reg_move(event_core, 615, {"onHit": Callable(scr, "_on_hit_trap_active")}) # :19350, gen8:674
	for mid in [662, 677]: # :17614, :376 (gen8:7)
		_reg_move(event_core, mid, {}, {"secondary_on_hit": Callable(scr, "_on_hit_trap_active")})
	_reg_move(event_core, 746, {"onHit": Callable(scr, "_m746_on_hit")}) # :9792
	_reg_move(event_core, 753, {"onTryImmunity": Callable(scr, "_on_try_imm").bind("not_ghost")}) # :12963, gen8:543
	_reg_cond(event_core, "cond_753", {"onResidual": Callable(scr, "_cond753_on_residual"), "onTrapPokemon": Callable(scr, "_cond_trap_self").bind(true)}, {"residual_order": 14})

	# --- Decoy (#164:18298) & residual seed drain (#73:10205, #738:15723) ---
	_reg_move(event_core, 164, {"onTryHit": Callable(scr, "_on_try_hit_gate").bind("m164"), "onHit": Callable(scr, "_m164_on_hit")})
	_reg_cond(event_core, "cond_164", {"onStart": Callable(scr, "_cond164_on_start"), "onTryPrimaryHit": Callable(scr, "_cond164_on_try_primary_hit")}, {"priorities": {"onTryPrimaryHit": -1}})
	_reg_move(event_core, 73, {"onTryImmunity": Callable(scr, "_on_try_imm").bind("not_grass")})
	_reg_move(event_core, 738, {"onHit": Callable(scr, "_m738_on_hit")})
	_reg_cond(event_core, "cond_73", {"onResidual": Callable(scr, "_cond73_on_residual")}, {"residual_order": 8})

	# --- Move-choice restriction & lock volatiles (7: #50, #227, #259, #269, #286, #377, #675) ---
	# Z/Max checks omitted per Decision 36: #50(:3660,:3699), #227(:4739-4744), #259(:19707-19711), #269(:19001), #286(:9516), #377(:8318,:8324,:8335; CAP :8294), #675(:19406,:19412).
	_reg_move(event_core, 50, {"onTryHit": Callable(scr, "_on_try_hit_gate").bind("m50")})
	_reg_cond(event_core, "cond_50", {
		"onStart": Callable(scr, "_cond50_on_start"),
		"onBeforeMove": Callable(scr, "_cond50_on_before_move"),
		"onDisableMove": Callable(scr, "_cond50_on_disable_move"),
	}, {"duration": 5, "no_copy": true, "residual_order": 17, "priorities": {"onBeforeMove": 7}})
	_reg_cond(event_core, "cond_227", {
		"onStart": Callable(scr, "_cond227_on_start"),
		"onOverrideAction": Callable(scr, "_cond227_on_override_action"),
		"onResidual": Callable(scr, "_cond227_on_residual"),
		"onDisableMove": Callable(scr, "_cond227_on_disable_move"),
	}, {"duration": 3, "no_copy": true, "residual_order": 16})
	_reg_cond(event_core, "cond_259", {"onDisableMove": Callable(scr, "_cond259_on_disable_move")}, {"no_copy": true})
	_reg_cond(event_core, "cond_269", {
		"onStart": Callable(scr, "_cond269_on_start"),
		"onDisableMove": Callable(scr, "_cond269_on_disable_move"),
		"onBeforeMove": Callable(scr, "_cond269_on_before_move"),
	}, {"duration": 3, "residual_order": 15, "priorities": {"onBeforeMove": 5}})
	_reg_cond(event_core, "cond_286", {
		"onFoeDisableMove": Callable(scr, "_cond286_on_foe_disable_move"),
		"onFoeBeforeMove": Callable(scr, "_cond286_on_foe_before_move"),
	}, {"no_copy": true, "priorities": {"onFoeBeforeMove": 4}})
	_reg_flag_blocker(event_core, scr, "cond_377", 5, 20, "heal", {
		"onStart": Callable(scr, "_cond377_on_start"),
		"onTryHeal": Callable(scr, "_cond377_on_try_heal"),
		"onRestart": Callable(scr, "_cond377_on_restart"),
	}, {"duration_callback": Callable(scr, "_cond377_duration")})
	_reg_move(event_core, 675, {}, {"secondary_on_hit": Callable(scr, "_m675_sec_on_hit")})
	_reg_flag_blocker(event_core, scr, "cond_675", 2, 22, "sound")

	# --- Countdown, faint-link, sleep-trap, #174, & gender (8: #171, #174, #194, #195, #213, #281, #288, #445) ---
	_reg_cond(event_core, "cond_171", {"onStart": Callable(scr, "_cond171_on_start"), "onResidual": Callable(scr, "_cond_dmg_quarter").bind("cond_171")}, {"no_copy": true, "residual_order": 11}) # :12699
	# #174 Gen 8 override (data/mods/gen8/moves.ts:98-106; base data/moves.ts:3266-3309)
	_reg_move(event_core, 174, {"onModifyMove": Callable(scr, "_m174_on_modify_move"), "onTryHit": Callable(scr, "_m174_on_try_hit"), "onHit": Callable(scr, "_m174_on_hit")})
	_reg_cond(event_core, "cond_174", {"onResidual": Callable(scr, "_cond_dmg_quarter").bind("cond_174")}, {"residual_order": 12})
	# #194 (:3483; Max :3506-3509 omitted) & #288 (:7886, gen8:326; Max :7903 omitted)
	_reg_move(event_core, 194, {"onPrepareHit": Callable(scr, "_m194_on_prepare_hit")})
	_reg_cond(event_core, "cond_194", {
		"onFaint": Callable(scr, "_cond_on_faint").bind("cond_194"),
		"onBeforeMove": Callable(scr, "_cond194_on_before_move"),
		"onMoveAborted": Callable(scr, "_remove_self_cond").bind("cond_194"),
	}, {"no_copy": true, "priorities": {"onBeforeMove": -1}})
	_reg_cond(event_core, "cond_288", {
		"onFaint": Callable(scr, "_cond_on_faint").bind("cond_288"),
		"onBeforeMove": Callable(scr, "_remove_self_cond").bind("cond_288"),
	}, {"priorities": {"onBeforeMove": 100}})
	# #195 (:13236)
	_reg_move(event_core, 195, {"onHitField": Callable(scr, "_m195_on_hit_field")})
	_reg_cond(event_core, "cond_195", {"onEnd": Callable(scr, "_cond_on_end").bind("cond_195")}, {"duration": 4, "residual_order": 24})
	# #213 (:706) & #445 (:2184)
	for mid in [213, 445]:
		_reg_move(event_core, mid, {"onTryImmunity": Callable(scr, "_on_try_imm").bind("opp_gender")})
	_reg_cond(event_core, "cond_213", {
		"onStart": Callable(scr, "_cond213_on_start"),
		"onUpdate": Callable(scr, "_cond213_on_update"),
		"onBeforeMove": Callable(scr, "_cond213_on_before_move"),
	}, {"no_copy": true, "priorities": {"onBeforeMove": 2}})
	# #281 (:21125)
	_reg_move(event_core, 281, {"onTryHit": Callable(scr, "_on_try_hit_gate").bind("m281")})
	_reg_cond(event_core, "cond_281", {"onEnd": Callable(scr, "_cond_on_end").bind("cond_281")}, {"no_copy": true, "duration": 2, "residual_order": 23})

	# --- Grounding, levitation, & residual 1/16 heal (6: #275, #392, #393, #477, #479, #614) ---
	_reg_cond(event_core, "cond_275", { # :9612
		"onResidual": Callable(scr, "_cond_heal_16"),
		"onTrapPokemon": Callable(scr, "_cond_trap_self").bind(false),
		"onDragOut": Callable(scr, "_ret_null"),
	}, {"residual_order": 7})
	_reg_cond(event_core, "cond_392", {"onResidual": Callable(scr, "_cond_heal_16")}, {"residual_order": 6}) # :466
	_reg_move(event_core, 393, {"onTry": Callable(scr, "_on_try_gate").bind("m393")}) # :10856
	_reg_cond(event_core, "cond_393", {"onImmunity": Callable(scr, "_cond_ground_imm")}, {"duration": 5, "residual_order": 18})
	_reg_move(event_core, 477, {"onTry": Callable(scr, "_on_try_gate").bind("m477")}) # :19108
	_reg_cond(event_core, "cond_477", {
		"onStart": Callable(scr, "_cond477_on_start"),
		"onAccuracy": Callable(scr, "_cond477_on_accuracy"),
		"onImmunity": Callable(scr, "_cond_ground_imm"),
		"onUpdate": Callable(scr, "_cond477_on_update"),
	}, {"duration": 3, "residual_order": 19, "priorities": {"onAccuracy": -1}})
	_reg_cond(event_core, "cond_479", {"onStart": Callable(scr, "_cond479_on_start"), "onRestart": Callable(scr, "_cond479_on_restart")}, {"no_copy": true}) # :16948 (CAP :16965 omitted)
	_reg_move(event_core, 614, {"onEffectiveness": Callable(scr, "_m614_on_effectiveness")}) # :19325, gen8:670

	# --- Combat-modifier volatiles, aiming, identification, & utility (18 moves) ---
	_reg_cond(event_core, "cond_99", {"onHit": Callable(scr, "_cond99_on_hit"), "onBeforeMove": Callable(scr, "_remove_self_cond").bind("cond_99")}, {"priorities": {"onBeforeMove": 100}}) # :14546
	_reg_cond(event_core, "cond_107", { # :11920
		"onRestart": Callable(scr, "_ret_null"),
		"onSourceModifyDamage": Callable(scr, "_cond107_on_source_modify_damage"),
		"onAccuracy": Callable(scr, "_cond107_on_accuracy"),
	}, {"no_copy": true})
	_reg_cond(event_core, "cond_111", {"onRestart": Callable(scr, "_ret_null")}, {"no_copy": true}) # :3426
	_reg_cond(event_core, "cond_116", {"onStart": Callable(scr, "_cond116_on_start"), "onModifyCritRatio": Callable(scr, "_cond_crit_mod").bind(2, false)}) # :5972
	_reg_cond(event_core, "cond_673", {"onRestart": Callable(scr, "_cond673_on_restart"), "onModifyCritRatio": Callable(scr, "_cond_crit_mod").bind(5, true)}, {"duration": 2}) # :10015, gen8:380
	for mid in [170, 199]: # :11898 (gen8:502), :10397 (share cond_199)
		_reg_move(event_core, mid, {"onTryHit": Callable(scr, "_on_try_hit_gate").bind("m199"), "onHit": Callable(scr, "_m199_on_hit")})
	_reg_cond(event_core, "cond_199", {
		"onSourceInvulnerability": Callable(scr, "_cond199_on_source_invuln"),
		"onSourceAccuracy": Callable(scr, "_cond199_on_source_accuracy"),
	}, {"no_copy": true, "duration": 2, "priorities": {"onSourceInvulnerability": 1}})
	for pair in [[193, "no_cond_357"], [316, "no_cond_357"], [357, "no_cond_193"]]: # :6093, :12998, :11953
		_reg_move(event_core, int(pair[0]), {"onTryHit": Callable(scr, "_on_try_hit_gate").bind(str(pair[1]))})
	_reg_identify_cond(event_core, scr, "cond_193", "ghost", ["normal", "fighting"])
	_reg_identify_cond(event_core, scr, "cond_357", "dark", ["psychic"])
	# #268 Gen 8 override (data/mods/gen8/moves.ts:59-74; base data/moves.ts:2264-2317)
	_reg_cond(event_core, "cond_268", {
		"onRestart": Callable(scr, "_noop_cb"),
		"onBasePower": Callable(scr, "_cond268_on_base_power"),
		"onMoveAborted": Callable(scr, "_cond268_clear_other"),
		"onAfterMove": Callable(scr, "_cond268_clear_other"),
	}, {"priorities": {"onBasePower": 9}})
	_reg_cond(event_core, "cond_373", {"onStart": Callable(scr, "_cond373_on_start")}, {"duration": 5, "residual_order": 21}) # :4680
	# #481 (:5564-5587): doubles-only adjacentAllies() splash (:5574-5583) omitted in singles.
	_reg_move(event_core, 582, {"onTryHit": Callable(scr, "_on_try_hit_gate").bind("m582")}) # :4557, gen8:128
	_reg_cond(event_core, "cond_582", {"onModifyType": Callable(scr, "_cond582_on_modify_type")}, {"duration": 1, "priorities": {"onModifyType": -2}})
	_reg_cond(event_core, "cond_600", {"onTryMove": Callable(scr, "_cond600_on_try_move")}, {"duration": 1, "priorities": {"onTryMove": -1}}) # :13662
	_reg_cond(event_core, "cond_749", {"onEffectiveness": Callable(scr, "_cond749_on_effectiveness")}, {"priorities": {"onEffectiveness": -2}}) # :18939 (Gen 9 tera :18952 omitted)
	_reg_move(event_core, 783, {"onTry": Callable(scr, "_on_try_gate").bind("m783"), "onModifyType": Callable(scr, "_m783_on_modify_type")}) # :775
	_reg_move(event_core, 801, {"onModifyMove": Callable(scr, "_m801_on_modify_move")}) # :16209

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

static func _reg_flag_blocker(ec: Object, scr: GDScript, ckey: String, dur: int, res_ord: int, flag_name: String, extra_cbs: Dictionary = {}, extra_opts: Dictionary = {}) -> void:
	var cbs: Dictionary = {
		"onDisableMove": Callable(scr, "_cond_disable_flag_moves").bind(flag_name),
		"onBeforeMove": Callable(scr, "_cond_block_flag_move").bind(flag_name, ckey, false),
		"onModifyMove": Callable(scr, "_cond_block_flag_move").bind(flag_name, ckey, true),
	}
	for k in extra_cbs.keys():
		cbs[k] = extra_cbs[k]
	var opts: Dictionary = {"duration": dur, "residual_order": res_ord, "priorities": {"onBeforeMove": 6}}
	for k in extra_opts.keys():
		opts[k] = extra_opts[k]
	_reg_cond(ec, ckey, cbs, opts)

static func _reg_identify_cond(ec: Object, scr: GDScript, ckey: String, def_type: String, atk_types: Array) -> void:
	_reg_cond(ec, ckey, {
		"onNegateImmunity": Callable(scr, "_cond_negate_imm").bind(def_type, atk_types),
		"onModifyBoost": Callable(scr, "_cond_clear_pos_evasion"),
	}, {"no_copy": true})

static func _resolve_ref(v: Variant) -> Object:
	return (v as WeakRef).get_ref() as Object if v is WeakRef else (v as Object if v is Object else null)

static func _noop_cb(_ctx: Dictionary) -> Variant:
	return EventCoreRef.NO_CHANGE

static func _ret_null(_ctx: Dictionary) -> Variant:
	return EventCoreRef.NULL

static func _remove_self_cond(ctx: Dictionary, ckey: String) -> Variant:
	if ctx["target"] is Object:
		(ctx["target"] as Object).call("remove_volatile", ckey)
	return EventCoreRef.NO_CHANGE

static func _record_cant(battle: Object, pkmn: Variant, vol_key: String) -> void:
	if pkmn is Object and (pkmn as Object).get("side") is Object:
		battle.call("record_action", {"side": int(((pkmn as Object).get("side") as Object).get("id")), "kind": "cant", "volatile": vol_key})

static func _norm_gender(v: Variant) -> int:
	if v is String:
		var s: String = (v as String).strip_edges().to_upper()
		return 2 if s == "F" else (1 if s == "M" else 0)
	return int(v)

static func _opposite_gender(a: Variant, b: Variant) -> bool:
	if not (a is Object) or not (b is Object):
		return false
	if (a as Object).has_method("is_opposite_gender"):
		return bool((a as Object).call("is_opposite_gender", b))
	var ga: int = _norm_gender((a as Object).get("gender"))
	var gb: int = _norm_gender((b as Object).get("gender"))
	return (ga == 1 and gb == 2) or (ga == 2 and gb == 1)

# --- Shared move gates (onTry, onTryHit, onTryImmunity) ---

static func _on_try_imm(ctx: Dictionary, kind: String) -> Variant:
	var tgt: Object = ctx["target"]
	match kind:
		"not_grass": return not bool(tgt.call("has_type", "grass"))
		"not_ghost": return not bool(tgt.call("has_type", "ghost"))
		"opp_gender": return _opposite_gender(tgt, ctx["source"])
	return EventCoreRef.NO_CHANGE

static func _on_try_gate(ctx: Dictionary, kind: String) -> Variant:
	var battle: Object = ctx["battle"]
	var src: Object = ctx["target"]
	match kind:
		"m393":
			var vols: Dictionary = src.get("volatiles")
			if vols.has("cond_479") or vols.has("cond_275"): return false
			var fld: Object = battle.get("field")
			if fld != null and bool(fld.call("has_pseudo_weather", "cond_356")):
				_record_cant(battle, src, "cond_356")
				return EventCoreRef.NULL
		"m477":
			var fld: Object = battle.get("field")
			if fld != null and bool(fld.call("has_pseudo_weather", "cond_356")):
				_record_cant(battle, src, "cond_356")
				return EventCoreRef.NULL
		"m783":
			# data/moves.ts:793 source.species.baseSpecies (#877) -> species_dex
			if int(src.get("species_dex")) != M783_DEX:
				battle.call("mark_last_move", "failed", true)
				return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _on_try_hit_gate(ctx: Dictionary, kind: String) -> Variant:
	var tgt: Object = ctx["target"]
	match kind:
		"m50":
			var lmid: int = int((tgt.get("last_move") as Dictionary).get("id", 0))
			if lmid <= 0 or lmid == 165: return false
		"m164":
			var mhp: int = int(tgt.get("max_hp"))
			if (tgt.get("volatiles") as Dictionary).has("cond_164") or float(int(tgt.get("hp"))) <= float(mhp) / 4.0 or mhp == 1:
				(ctx["battle"] as Object).call("mark_last_move", "failed", true)
				return EventCoreRef.NOT_FAIL
		"m199":
			if ((ctx["source"] as Object).get("volatiles") as Dictionary).has("cond_199"): return false
		"m281":
			if int(tgt.get("status")) > 0 or not bool(tgt.call("run_status_immunity", "status:%d" % StatsRef.STATUS_SLP)): return false
		"m582":
			if ((ctx["battle"] as Object).get("queue").call("will_move", tgt) as Dictionary).is_empty() and int(tgt.get("active_turns")) > 0: return false
		"no_cond_357":
			if (tgt.get("volatiles") as Dictionary).has("cond_357"): return false
		"no_cond_193":
			if (tgt.get("volatiles") as Dictionary).has("cond_193"): return false
	return EventCoreRef.NO_CHANGE

# --- Trapping & residual drain/damage ---

static func _on_hit_trap_status(ctx: Dictionary) -> Variant:
	return (ctx["target"] as Object).call("add_volatile", "trapped", ctx["source"], ctx["effect"], "trapper")

static func _on_hit_trap_active(ctx: Dictionary) -> Variant:
	var src: Variant = ctx["source"]
	if src is Object and bool((src as Object).get("is_active")):
		(ctx["target"] as Object).call("add_volatile", "trapped", src, ctx["effect"], "trapper")
	return EventCoreRef.NO_CHANGE

static func _m746_on_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	src.call("add_volatile", "trapped", tgt, ctx["effect"], "trapper")
	tgt.call("add_volatile", "trapped", src, ctx["effect"], "trapper")
	return EventCoreRef.NO_CHANGE

static func _cond_trap_self(ctx: Dictionary, req_src_active: bool) -> Variant:
	if req_src_active:
		var src: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
		if src == null or not bool(src.get("is_active")):
			return EventCoreRef.NO_CHANGE
	(ctx["target"] as Object).call("try_trap")
	return EventCoreRef.NO_CHANGE

static func _cond753_on_residual(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var src: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
	if src != null and (not bool(src.get("is_active")) or int(src.get("hp")) <= 0 or int(src.get("active_turns")) <= 0):
		pkmn.call("erase_volatile_logged", "cond_753", true)
		return EventCoreRef.NO_CHANGE
	battle.call("boost", {"def": -1, "spd": -1}, pkmn, src, battle.call("lookup_move", 753))
	return EventCoreRef.NO_CHANGE

# --- Decoy (#164) & seed drain (#73, #738) ---

static func _m164_on_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	(ctx["battle"] as Object).call("direct_damage", float(int(tgt.get("max_hp"))) / 4.0, tgt, tgt, ctx["effect"])
	return EventCoreRef.NO_CHANGE

static func _cond164_on_start(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	(ctx["state"] as Dictionary)["hp"] = float(int(tgt.get("max_hp")) / 4)
	tgt.call("erase_volatile_logged", "partially_trapped", true)
	return EventCoreRef.NO_CHANGE

static func _cond164_on_try_primary_hit(ctx: Dictionary) -> Variant:
	# data/moves.ts:18334-18363
	var battle: Object = ctx["battle"]
	var ec: Object = ctx["event_core"]
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if tgt == src or BattleActionsRef._has_flag(move, "bypasssub") or bool(move.get("infiltrates", false)):
		return EventCoreRef.NO_CHANGE
	var dmg_res: Dictionary = DamageRef.get_damage(battle, src, tgt, move)
	var raw_d: Variant = dmg_res["result"]
	if not (raw_d is int or raw_d is float):
		battle.call("mark_last_move", "failed", true)
		return EventCoreRef.NULL
	var sub_v: Variant = (tgt.get("volatiles") as Dictionary).get("cond_164", null)
	if not (sub_v is Dictionary):
		return EventCoreRef.NO_CHANGE
	var sub_st: Dictionary = sub_v
	var cur_hp: float = float(sub_st.get("hp", 0.0))
	var dmg: float = float(raw_d)
	if dmg > cur_hp:
		dmg = cur_hp
	sub_st["hp"] = cur_hp - dmg
	src.set("last_damage", int(dmg))
	if float(sub_st["hp"]) <= 0.0:
		tgt.call("remove_volatile", "cond_164")
	else:
		# data/moves.ts:18345
		battle.call("emit_event", "activate", {"cond": "cond_164", "damage": true}, tgt)
	if dmg > 0.0:
		BattleActionsRef.apply_recoil_damage(battle, dmg, move, src)
	var dr: Variant = move.get("drain", null)
	if dr is Array and (dr as Array).size() >= 2:
		battle.call("heal", int(ceil((dmg * float(int((dr as Array)[0]))) / float(int((dr as Array)[1])))), src, tgt, "drain")
	ec.single_event(battle, "AfterSubDamage", move, {}, tgt, src, move, dmg)
	ec.run_event(battle, "AfterSubDamage", tgt, src, move, dmg)
	return BattleActionsRef.HIT_SUBSTITUTE

static func _m738_on_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	if bool(tgt.call("has_type", "grass")):
		return EventCoreRef.NULL
	tgt.call("add_volatile", "cond_73", ctx["source"])
	return EventCoreRef.NO_CHANGE

static func _cond73_on_residual(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var tgt: Object = battle.call("get_at_slot", str((ctx["state"] as Dictionary).get("source_slot", "")))
	if tgt == null or bool(tgt.get("fainted")) or int(tgt.get("hp")) <= 0:
		return EventCoreRef.NO_CHANGE
	var dealt: Variant = battle.call("damage", float(int(pkmn.get("max_hp"))) / 8.0, pkmn, tgt, ctx["event_core"].get_effect("cond_73"))
	if (dealt is int and int(dealt) > 0) or (dealt is float and float(dealt) > 0.0):
		battle.call("heal", dealt, tgt, pkmn)
	return EventCoreRef.NO_CHANGE

# --- Move-choice restriction volatiles (#50, #227, #259, #269, #286, #377, #675) ---

static func _cond50_on_start(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var st: Dictionary = ctx["state"]
	var act_mv: Dictionary = battle.get("active_move")
	if not (battle.get("queue").call("will_move", pkmn) as Dictionary).is_empty() or (pkmn == battle.get("active_pokemon") and not act_mv.is_empty() and not bool(act_mv.get("is_external", false))):
		st["duration"] = int(st.get("duration", 5)) - 1
	var lmid: int = int((pkmn.get("last_move") as Dictionary).get("id", 0))
	if lmid <= 0: return false
	for ms in (pkmn.get("moves") as Array):
		if int((ms as Dictionary).get("move_id", 0)) == lmid and int((ms as Dictionary).get("pp", 0)) <= 0: return false
	st["move"] = lmid
	return EventCoreRef.NO_CHANGE

static func _cond50_on_before_move(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if int(move.get("id", 0)) == int((ctx["state"] as Dictionary).get("move", 0)):
		_record_cant(ctx["battle"], ctx["target"], "cond_50")
		return false
	return EventCoreRef.NO_CHANGE

static func _cond50_on_disable_move(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var dmid: int = int((ctx["state"] as Dictionary).get("move", 0))
	for ms in (pkmn.get("moves") as Array):
		if int((ms as Dictionary).get("move_id", 0)) == dmid:
			pkmn.call("disable_move", dmid)
	return EventCoreRef.NO_CHANGE

static func _cond227_on_start(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var tgt: Object = ctx["target"]
	var st: Dictionary = ctx["state"]
	var lm: Dictionary = tgt.get("last_move")
	var lmid: int = int(lm.get("id", 0))
	if lmid <= 0: return false
	var mv_data: Dictionary = lm if lm.has("flags") else (battle.call("lookup_move", lmid) as Dictionary)
	var ms: Dictionary = tgt.call("get_move_data", lmid)
	if lmid == 165 or BattleActionsRef._has_flag(mv_data, "fails_encore_227") or ms.is_empty() or int(ms.get("pp", 0)) <= 0:
		return false
	st["move"] = lmid
	if (battle.get("queue").call("will_move", tgt) as Dictionary).is_empty():
		st["duration"] = int(st.get("duration", 3)) + 1
	return EventCoreRef.NO_CHANGE

static func _cond227_on_override_action(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var emid: int = int((ctx["state"] as Dictionary).get("move", 0))
	return emid if (emid > 0 and int(move.get("id", 0)) != emid) else EventCoreRef.NO_CHANGE

static func _cond227_on_residual(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var ms: Dictionary = tgt.call("get_move_data", int((ctx["state"] as Dictionary).get("move", 0)))
	if ms.is_empty() or int(ms.get("pp", 0)) <= 0:
		tgt.call("remove_volatile", "cond_227")
	return EventCoreRef.NO_CHANGE

static func _cond227_on_disable_move(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var emid: int = int((ctx["state"] as Dictionary).get("move", 0))
	if emid <= 0 or not bool(pkmn.call("has_move", emid)): return EventCoreRef.NO_CHANGE
	for ms in (pkmn.get("moves") as Array):
		var mid: int = int((ms as Dictionary).get("move_id", 0))
		if mid != emid: pkmn.call("disable_move", mid)
	return EventCoreRef.NO_CHANGE

static func _cond259_on_disable_move(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var lmid: int = int((pkmn.get("last_move") as Dictionary).get("id", 0))
	if lmid > 0 and lmid != 165: pkmn.call("disable_move", lmid)
	return EventCoreRef.NO_CHANGE

static func _cond269_on_start(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	if int(tgt.get("active_turns")) > 0 and ((ctx["battle"] as Object).get("queue").call("will_move", tgt) as Dictionary).is_empty():
		(ctx["state"] as Dictionary)["duration"] = int((ctx["state"] as Dictionary).get("duration", 3)) + 1
	return EventCoreRef.NO_CHANGE

static func _cond269_on_disable_move(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	for ms in (pkmn.get("moves") as Array):
		var mid: int = int((ms as Dictionary).get("move_id", 0))
		if str((battle.call("lookup_move", mid) as Dictionary).get("damage_class", "")).to_lower() == "status" and mid != 382:
			pkmn.call("disable_move", mid)
	return EventCoreRef.NO_CHANGE

static func _cond269_on_before_move(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if str(move.get("damage_class", "")).to_lower() == "status" and int(move.get("id", 0)) != 382:
		_record_cant(ctx["battle"], ctx["target"], "cond_269")
		return false
	return EventCoreRef.NO_CHANGE

static func _cond286_on_foe_disable_move(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var src: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
	if src == null and ctx["effect_holder"] is Object: src = ctx["effect_holder"] as Object
	if src != null:
		for ms in (src.get("moves") as Array):
			var mid: int = int((ms as Dictionary).get("move_id", 0))
			if mid > 0 and mid != 165: pkmn.call("disable_move", mid, true)
	pkmn.set("maybe_disabled", true)
	return EventCoreRef.NO_CHANGE

static func _cond286_on_foe_before_move(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var mid: int = int(move.get("id", 0))
	var src: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
	if src == null and ctx["effect_holder"] is Object: src = ctx["effect_holder"] as Object
	if mid != 165 and src != null and bool(src.call("has_move", mid)):
		_record_cant(ctx["battle"], ctx["target"], "cond_286")
		return false
	return EventCoreRef.NO_CHANGE

static func _cond377_duration(_battle: Object, _target: Variant, _source: Variant, effect: Variant) -> int:
	return 2 if (effect is Dictionary and int((effect as Dictionary).get("id", 0)) == 908) else 5

static func _cond377_on_start(ctx: Dictionary) -> Variant:
	if ctx["source"] is Object: (ctx["source"] as Object).set("move_this_turn_result", true)
	return EventCoreRef.NO_CHANGE

static func _cond377_on_try_heal(ctx: Dictionary) -> Variant:
	var tgt: Variant = ctx["target"]
	var src: Variant = ctx["source"]
	var eff: Variant = ctx["effect"]
	if src is Object and tgt is Object and tgt != src and int((tgt as Object).get("hp")) != int((tgt as Object).get("max_hp")) and eff is Dictionary and int((eff as Dictionary).get("id", 0)) == 676:
		_record_cant(ctx["battle"], src, "cond_377")
		return EventCoreRef.NULL
	return false

static func _cond377_on_restart(ctx: Dictionary) -> Variant:
	if ctx["effect"] is Dictionary and int((ctx["effect"] as Dictionary).get("id", 0)) == 908: return EventCoreRef.NO_CHANGE
	(ctx["battle"] as Object).call("mark_last_move", "failed", true)
	var src: Variant = ctx["source"]
	if src is Object and not ((src as Object).get("move_this_turn_result") is bool and bool((src as Object).get("move_this_turn_result"))):
		(src as Object).set("move_this_turn_result", false)
	return EventCoreRef.NO_CHANGE

static func _m675_sec_on_hit(ctx: Dictionary) -> Variant:
	if ctx["target"] is Object: (ctx["target"] as Object).call("add_volatile", "cond_675")
	return EventCoreRef.NO_CHANGE

static func _cond_disable_flag_moves(ctx: Dictionary, flag_name: String) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	for ms in (pkmn.get("moves") as Array):
		var mid: int = int((ms as Dictionary).get("move_id", 0))
		if BattleActionsRef._has_flag(battle.call("lookup_move", mid), flag_name):
			pkmn.call("disable_move", mid)
	return EventCoreRef.NO_CHANGE

static func _cond_block_flag_move(ctx: Dictionary, flag_name: String, ckey: String, from_modify: bool) -> Variant:
	var mv_v: Variant = (ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]) if from_modify else ctx["effect"]
	if mv_v is Dictionary and BattleActionsRef._has_flag(mv_v as Dictionary, flag_name):
		_record_cant(ctx["battle"], ctx["target"], ckey)
		return false
	return EventCoreRef.NO_CHANGE

# --- Countdown, faint-link, sleep-trap, #174, & gender ---

static func _cond171_on_start(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	return false if (int(pkmn.get("status")) != StatsRef.STATUS_SLP and not bool(pkmn.call("has_ability", 213))) else EventCoreRef.NO_CHANGE

static func _cond_dmg_quarter(ctx: Dictionary, ckey: String) -> Variant:
	var pkmn: Object = ctx["target"]
	(ctx["battle"] as Object).call("damage", float(int(pkmn.get("max_hp"))) / 4.0, pkmn, null, ctx["event_core"].get_effect(ckey))
	return EventCoreRef.NO_CHANGE

static func _m174_on_modify_move(ctx: Dictionary) -> Variant:
	# Gen 8 override (data/mods/gen8/moves.ts:100-104)
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	if not bool((ctx["target"] as Object).call("has_type", "ghost")):
		move["target"] = "self"
	return EventCoreRef.NO_CHANGE

static func _m174_on_try_hit(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Object = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if not bool(src.call("has_type", "ghost")):
		move.erase("volatile")
		move.erase("volatile_status")
		move["_m174_non_ghost"] = true
		move["self"] = {"boosts": {"spe": -1, "atk": 1, "def": 1}}
	elif (str(move.get("volatile", "")) != "" or str(move.get("volatile_status", "")) != "") and (tgt.get("volatiles") as Dictionary).has("cond_174"):
		return false
	return EventCoreRef.NO_CHANGE

static func _m174_on_hit(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if bool(move.get("_m174_non_ghost", false)): return EventCoreRef.NO_CHANGE
	var src: Object = ctx["source"]
	(ctx["battle"] as Object).call("direct_damage", float(int(src.get("max_hp"))) / 2.0, src, src)
	return EventCoreRef.NO_CHANGE

static func _m194_on_prepare_hit(ctx: Dictionary) -> Variant:
	return not bool((ctx["target"] as Object).call("remove_volatile", "cond_194"))

static func _cond194_on_before_move(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if int(move.get("id", 0)) != 194:
		(ctx["target"] as Object).call("remove_volatile", "cond_194")
	return EventCoreRef.NO_CHANGE

static func _cond_on_faint(ctx: Dictionary, ckey: String) -> Variant:
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	var eff: Variant = ctx["effect"]
	if not (src is Object) or not (eff is Dictionary) or (eff as Dictionary).is_empty(): return EventCoreRef.NO_CHANGE
	if EventCoreRef.effect_type_of(eff as Dictionary) != "Move" or BattleActionsRef._has_flag(eff as Dictionary, "future_move"):
		return EventCoreRef.NO_CHANGE
	if ckey == "cond_194":
		if not bool(tgt.call("is_ally", src)):
			# data/moves.ts:3529
			(ctx["battle"] as Object).call("emit_event", "activate", {"cond": "cond_194"}, tgt)
			(src as Object).call("faint")
	elif ckey == "cond_288" and not bool((src as Object).get("fainted")):
		var slmid: int = int(((src as Object).get("last_move") as Dictionary).get("id", 0))
		if slmid > 0:
			for ms in ((src as Object).get("moves") as Array):
				if int((ms as Dictionary).get("move_id", 0)) == slmid: (ms as Dictionary)["pp"] = 0
	return EventCoreRef.NO_CHANGE

static func _m195_on_hit_field(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var ec: Object = ctx["event_core"]
	var src: Object = ctx["source"]
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var result: bool = false
	for pkmn in (battle.call("get_all_active") as Array):
		var inv: Variant = ec.run_event(battle, "Invulnerability", pkmn, src, move)
		if inv is bool and not bool(inv):
			battle.call("mark_last_move", "hit", false)
			result = true
		else:
			var th: Variant = ec.run_event(battle, "TryHit", pkmn, src, move)
			if th is String and str(th) == EventCoreRef.NULL:
				result = true
			elif not ((pkmn as Object).get("volatiles") as Dictionary).has("cond_195"):
				(pkmn as Object).call("add_volatile", "cond_195")
				result = true
	return EventCoreRef.NO_CHANGE if result else false

static func _cond_on_end(ctx: Dictionary, ckey: String) -> Variant:
	if not (ctx["target"] is Object): return EventCoreRef.NO_CHANGE
	var tgt: Object = ctx["target"]
	if ckey == "cond_195":
		tgt.call("faint")
	elif ckey == "cond_281":
		tgt.call("try_set_status", StatsRef.STATUS_SLP, _resolve_ref((ctx["state"] as Dictionary).get("source_ref")))
	return EventCoreRef.NO_CHANGE

static func _cond213_on_start(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if not _opposite_gender(pkmn, src) or EventCoreRef.is_empty_return(ctx["event_core"].run_event(ctx["battle"], "Attract", pkmn, src)):
		return false
	return EventCoreRef.NO_CHANGE

static func _cond213_on_update(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var src: Object = _resolve_ref((ctx["state"] as Dictionary).get("source_ref"))
	if src != null and not bool(src.get("is_active")) and (pkmn.get("volatiles") as Dictionary).has("cond_213"):
		pkmn.call("remove_volatile", "cond_213")
	return EventCoreRef.NO_CHANGE

static func _cond213_on_before_move(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	if bool(battle.get("rng").random_chance(BattleRandomRef.DRAW_COND_213, 1, 2)):
		_record_cant(battle, ctx["target"], "cond_213")
		return false
	return EventCoreRef.NO_CHANGE

# --- Grounding, levitation, & residual heal (#275, #392, #393, #477, #479, #614) ---

static func _cond_heal_16(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	(ctx["battle"] as Object).call("heal", float(int(pkmn.get("max_hp"))) / 16.0, pkmn, pkmn)
	return EventCoreRef.NO_CHANGE

static func _cond_ground_imm(ctx: Dictionary) -> Variant:
	return false if str(ctx["relay_var"]).to_lower() == "ground" else EventCoreRef.NO_CHANGE

static func _cond477_on_start(ctx: Dictionary) -> Variant:
	var tgt: Object = ctx["target"]
	# data/moves.ts:19130-19131 target.baseSpecies.baseSpecies -> base_species_dex; target.baseSpecies.name -> base_pokemon_id
	if int(tgt.get("base_species_dex")) in COND477_IMMUNE_DEXES or int(tgt.get("base_pokemon_id")) == COND477_IMMUNE_PID:
		(ctx["battle"] as Object).call("mark_last_move", "immune", true)
		return EventCoreRef.NULL
	var vols: Dictionary = tgt.get("volatiles")
	return false if (vols.has("cond_479") or vols.has("cond_275")) else EventCoreRef.NO_CHANGE

static func _cond477_on_accuracy(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var ohko_v: Variant = move.get("ohko", null)
	var is_ohko: bool = (ohko_v is bool and bool(ohko_v)) or (ohko_v is String and str(ohko_v) != "")
	return true if (not move.is_empty() and not is_ohko) else EventCoreRef.NO_CHANGE

static func _cond477_on_update(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	# data/moves.ts:19146 pokemon.baseSpecies.name -> base_pokemon_id
	if int(pkmn.get("base_pokemon_id")) == COND477_IMMUNE_PID:
		pkmn.call("erase_volatile_logged", "cond_477", true)
	return EventCoreRef.NO_CHANGE

static func _cond479_on_start(ctx: Dictionary) -> Variant:
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	var vols: Dictionary = pkmn.get("volatiles")
	var fld: Object = battle.get("field")
	var applies: bool = bool(pkmn.call("has_type", "flying")) or bool(pkmn.call("has_ability", 26))
	if bool(pkmn.call("has_item", 255)) or vols.has("cond_275") or (fld != null and bool(fld.call("has_pseudo_weather", "cond_356"))):
		applies = false
	if bool(pkmn.call("remove_volatile", "cond_19")) or bool(pkmn.call("remove_volatile", "cond_340")):
		applies = true
		battle.get("queue").call("cancel_move", pkmn)
		pkmn.call("remove_volatile", "two_turn_move")
	for lift_k in ["cond_393", "cond_477"]:
		if vols.has(lift_k):
			applies = true
			pkmn.call("erase_volatile_logged", lift_k, false)
	return EventCoreRef.NO_CHANGE if applies else false

static func _cond479_on_restart(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if bool(pkmn.call("remove_volatile", "cond_19")) or bool(pkmn.call("remove_volatile", "cond_340")):
		(ctx["battle"] as Object).get("queue").call("cancel_move", pkmn)
		pkmn.call("remove_volatile", "two_turn_move")
	return EventCoreRef.NO_CHANGE

static func _m614_on_effectiveness(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var tgt: Variant = ctx["target"]
	if str(move.get("type", "")).to_lower() == "ground" and tgt is Object and not bool((tgt as Object).call("run_immunity", "ground")) and bool((tgt as Object).call("has_type", "flying")):
		return 0
	return EventCoreRef.NO_CHANGE

# --- Combat-modifier volatiles, aiming, identification, & utility ---

static func _cond99_on_hit(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if ctx["target"] != ctx["source"] and str(move.get("damage_class", "")).to_lower() != "status":
		(ctx["battle"] as Object).call("boost", {"atk": 1}, ctx["target"])
	return EventCoreRef.NO_CHANGE

static func _cond107_on_source_modify_damage(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if BattleActionsRef._has_flag(move, "double_vs_cond_107"):
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE

static func _cond107_on_accuracy(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	return true if BattleActionsRef._has_flag(move, "double_vs_cond_107") else ctx["relay_var"]

static func _cond116_on_start(ctx: Dictionary) -> Variant:
	return false if ((ctx["target"] as Object).get("volatiles") as Dictionary).has("cond_913") else EventCoreRef.NO_CHANGE

static func _cond_crit_mod(ctx: Dictionary, val: int, replace: bool) -> Variant:
	return val if replace else (int(ctx["relay_var"]) + val)

static func _cond673_on_restart(ctx: Dictionary) -> Variant:
	(ctx["state"] as Dictionary)["duration"] = 2
	return EventCoreRef.NO_CHANGE

static func _m199_on_hit(ctx: Dictionary) -> Variant:
	(ctx["source"] as Object).call("add_volatile", "cond_199", ctx["target"])
	return EventCoreRef.NO_CHANGE

static func _cond199_matches(ctx: Dictionary) -> bool:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var st: Dictionary = ctx["state"]
	return not move.is_empty() and ctx["source"] == _resolve_ref(st.get("target_ref")) and ctx["target"] == _resolve_ref(st.get("source_ref"))

static func _cond199_on_source_invuln(ctx: Dictionary) -> Variant:
	return 0 if _cond199_matches(ctx) else EventCoreRef.NO_CHANGE

static func _cond199_on_source_accuracy(ctx: Dictionary) -> Variant:
	return true if _cond199_matches(ctx) else EventCoreRef.NO_CHANGE

static func _cond_negate_imm(ctx: Dictionary, def_type: String, atk_types: Array) -> Variant:
	return false if (bool((ctx["target"] as Object).call("has_type", def_type)) and str(ctx["source"]).to_lower() in atk_types) else EventCoreRef.NO_CHANGE

static func _cond_clear_pos_evasion(ctx: Dictionary) -> Variant:
	if ctx["relay_var"] is Dictionary and int((ctx["relay_var"] as Dictionary).get("evasion", 0)) > 0:
		(ctx["relay_var"] as Dictionary)["evasion"] = 0
	return EventCoreRef.NO_CHANGE

static func _cond268_on_base_power(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if str(move.get("type", "")).to_lower() == "electric":
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE

static func _cond268_clear_other(ctx: Dictionary) -> Variant:
	# Gen 8 override (data/mods/gen8/moves.ts:62-71): clears after any non-#268 move.
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if int(move.get("id", 0)) != 268:
		(ctx["target"] as Object).call("remove_volatile", "cond_268")
	return EventCoreRef.NO_CHANGE

static func _cond373_on_start(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	var iid: int = int(pkmn.get("item_id"))
	if iid > 0:
		ctx["event_core"].single_event(ctx["battle"], "End", ctx["event_core"].get_effect("item:%d" % iid), pkmn.get("item_state"), pkmn)
	return EventCoreRef.NO_CHANGE

static func _cond582_on_modify_type(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	if int(move.get("id", 0)) != 165: move["type"] = "electric"
	return EventCoreRef.NO_CHANGE

static func _cond600_on_try_move(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	if str(move.get("type", "")).to_lower() == "fire":
		var pkmn: Object = ctx["target"]
		var dmg: int = maxi(1, BattleActionsRef._round_half_up_div(int(pkmn.get("max_hp")), 4))
		(ctx["battle"] as Object).call("damage", dmg, pkmn, null, ctx["event_core"].get_effect("cond_600"))
		return false
	return EventCoreRef.NO_CHANGE

static func _cond749_on_effectiveness(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var tgt: Variant = ctx["target"]
	if str(move.get("type", "")).to_lower() != "fire" or not (tgt is Object): return EventCoreRef.NO_CHANGE
	var ts: Array = (tgt as Object).call("get_all_types")
	if ts.is_empty() or str(ctx["source"]).to_lower() != str(ts[0]).to_lower(): return EventCoreRef.NO_CHANGE
	return int(ctx["relay_var"]) + 1

static func _m783_on_modify_type(ctx: Dictionary) -> Variant:
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	# data/moves.ts:802 pokemon.species.name (10187) -> pokemon_id
	move["type"] = "dark" if int((ctx["target"] as Object).get("pokemon_id")) == M783_ALT_PID else "electric"
	return EventCoreRef.NO_CHANGE

static func _m801_on_modify_move(ctx: Dictionary) -> Variant:
	var tgt: Variant = ctx["source"]
	if not (tgt is Object): return EventCoreRef.NO_CHANGE
	var battle: Object = ctx["battle"]
	var move: Dictionary = ctx["relay_var"] if ctx["relay_var"] is Dictionary else ctx["effect"]
	var pkmn: Object = ctx["target"]
	var atk: int = int(pkmn.call("get_stat", "atk", false, true))
	var spa: int = int(pkmn.call("get_stat", "spa", false, true))
	var def_v: int = int((tgt as Object).call("get_stat", "def", false, true))
	var spd_v: int = int((tgt as Object).call("get_stat", "spd", false, true))
	var lv_term: int = (2 * int(pkmn.get("level"))) / 5 + 2
	var physical: int = 0 if def_v <= 0 else (((lv_term * 90 * atk) / def_v) / 50)
	var special: int = 0 if spd_v <= 0 else (((lv_term * 90 * spa) / spd_v) / 50)
	if physical > special or (physical == special and bool(battle.get("rng").random_chance(BattleRandomRef.DRAW_CATEGORY_TIE, 1, 2))):
		move["damage_class"] = "physical"
		var fv: Variant = move.get("flags", null)
		if fv is Array:
			if not (fv as Array).has("contact"): (fv as Array).append("contact")
		elif fv is Dictionary: (fv as Dictionary)["contact"] = true
		else: move["flags"] = ["contact"]
	return EventCoreRef.NO_CHANGE
