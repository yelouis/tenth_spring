# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch A held items (Item 114 / Slice 10a: 127 items + item_254 volatile)
# translated from pokemon-showdown@0.11.11 data/items.ts and
# data/mods/gen8/items.ts (item 442 Gen 8 onTakeItem override :146-156).
#   Type boosters (22): 199, 210, 214-228, 231, 291, 292, 294, 295
#   Plates (17): 275-290, 684
#   Memories (17): 902-918
#   Drives (4): 563-566
#   Species items (12): 112, 113, 202-204, 213, 233-236, 251, 442
#   Stat & damage modifiers (13): 190, 209, 232, 242-245, 247, 253, 303, 581, 582, 683
#   Choice items (3): 197, 264, 274
#   Speed-halving training items (7): 192, 266-271 (ignore_klutz in item meta)
#   Bad held items (6): 249, 250, 255, 256, 265, 293
#   Items read by other code (15): 246, 259-263, 272, 273, 586, 587, 690, 896, 897, 1178, 1181
#   Residual & reactive items (11): 194, 198, 207, 211, 230, 252, 254, 257, 258, 304, 583

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")

const TYPE_BOOSTERS: Dictionary = {
	199: "bug", 210: "steel", 214: "ground", 215: "rock", 216: "grass", 217: "dark",
	218: "fighting", 219: "electric", 220: "water", 221: "flying", 222: "poison", 223: "ice",
	224: "ghost", 225: "psychic", 226: "fire", 227: "dragon", 228: "normal", 231: "water",
	291: "psychic", 292: "rock", 294: "water", 295: "grass",
}
const PLATES: Dictionary = {
	275: "fire", 276: "water", 277: "electric", 278: "grass", 279: "ice", 280: "fighting",
	281: "poison", 282: "ground", 283: "flying", 284: "psychic", 285: "bug", 286: "rock",
	287: "ghost", 288: "dragon", 289: "dark", 290: "steel", 684: "fairy",
}
const MEMORIES: Array[int] = [
	902, 903, 904, 905, 906, 907, 908, 909, 910, 911, 912, 913, 914, 915, 916, 917, 918,
]
const DRIVES: Array[int] = [563, 564, 565, 566]
const SPEED_HALVERS: Array[int] = [192, 266, 267, 268, 269, 270, 271]
const CORE_ONLY_ITEMS: Array[int] = [246, 259, 260, 261, 262, 263, 587, 896, 897, 1178]
const ITEM273_HEALS: Array[String] = ["drain", "cond_73", "cond_275", "cond_392", "668", "move:668"]
const CALLS_MOVE_IDS: Array[int] = [118, 119, 214, 267, 274, 382, 383]
const ITEM254_MODS: Array[int] = [4096, 4915, 5734, 6553, 7372, 8192]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/items/items_batch_a.gd") as GDScript
	var half_spe := Callable(scr, "_chain_mod").bind(0.5, 1.0)
	var boost_15 := Callable(scr, "_chain_mod").bind(1.5, 1.0)
	var crit_plus_1 := Callable(scr, "_add_crit_1")

	# --- Type boosters (22) ---
	for iid_v in TYPE_BOOSTERS.keys():
		var iid: int = int(iid_v)
		_reg_item(event_core, iid, {"onBasePower": Callable(scr, "_type_boost_on_bp").bind(str(TYPE_BOOSTERS[iid_v]))}, {"onBasePower": 15})

	# --- Plates (17; plate_type lives in AssetDB.item_meta) ---
	var deny_493 := Callable(scr, "_deny_take_species").bind(493)
	for iid_v in PLATES.keys():
		var iid: int = int(iid_v)
		_reg_item(event_core, iid, {
			"onBasePower": Callable(scr, "_type_boost_on_bp").bind(str(PLATES[iid_v])),
			"onTakeItem": deny_493,
		}, {"onBasePower": 15})

	# --- Memories (17; memory_type lives in AssetDB.item_meta) ---
	var deny_773 := Callable(scr, "_deny_take_species").bind(773)
	for iid in MEMORIES:
		_reg_item(event_core, iid, {"onTakeItem": deny_773})

	# --- Drives (4; drive_type lives in AssetDB.item_meta) ---
	var deny_649 := Callable(scr, "_deny_take_species").bind(649)
	for iid in DRIVES:
		_reg_item(event_core, iid, {"onTakeItem": deny_649})

	# --- Species items (12) ---
	# 112 (:95), 113 (:3612), 202 (:5879), 442 (:2676, gen8 :146)
	_reg_item(event_core, 112, {"onBasePower": Callable(scr, "_species_orb_on_bp").bind([483], ["steel", "dragon"])}, {"onBasePower": 15})
	_reg_item(event_core, 113, {"onBasePower": Callable(scr, "_species_orb_on_bp").bind([484], ["water", "dragon"])}, {"onBasePower": 15})
	_reg_item(event_core, 202, {"onBasePower": Callable(scr, "_species_orb_on_bp").bind([380, 381], ["psychic", "dragon"])}, {"onBasePower": 15})
	_reg_item(event_core, 442, {
		"onBasePower": Callable(scr, "_species_orb_on_bp").bind([487], ["ghost", "dragon"]),
		"onTakeItem": Callable(scr, "_deny_take_species").bind(487),
	}, {"onBasePower": 15})
	# 203 (:1361), 204 (:1344)
	var sp366_2x := Callable(scr, "_base_pid_stat_2x").bind(366)
	_reg_item(event_core, 203, {"onModifySpA": sp366_2x}, {"onModifySpA": 1})
	_reg_item(event_core, 204, {"onModifySpD": sp366_2x}, {"onModifySpD": 2})
	# 213 (:3417)
	var sp25_2x := Callable(scr, "_base_dex_stat_2x").bind([25])
	_reg_item(event_core, 213, {"onModifyAtk": sp25_2x, "onModifySpA": sp25_2x}, {"onModifyAtk": 1, "onModifySpA": 1})
	# 233 (:3517), 234 (:3972), 235 (:6288), 236 (:3318), 251 (:5002)
	_reg_item(event_core, 233, {"onModifyCritRatio": Callable(scr, "_item233_on_crit")})
	var sp132_untrans_2x := Callable(scr, "_cur_pid_untransformed_2x").bind(132)
	_reg_item(event_core, 234, {"onModifyDef": sp132_untrans_2x}, {"onModifyDef": 2})
	_reg_item(event_core, 235, {"onModifyAtk": Callable(scr, "_base_dex_stat_2x").bind([104, 105])}, {"onModifyAtk": 1})
	_reg_item(event_core, 236, {"onModifyCritRatio": Callable(scr, "_item236_on_crit")})
	_reg_item(event_core, 251, {"onModifySpe": sp132_untrans_2x})

	# --- Stat & damage modifiers (13) ---
	var acc_down := Callable(scr, "_num_acc_mod").bind(3686, 4096)
	for iid in [190, 232]: # :659, :3293
		_reg_item(event_core, iid, {"onModifyAccuracy": acc_down}, {"onModifyAccuracy": -2})
	for iid in [209, 303]: # :5550, :5085
		_reg_item(event_core, iid, {"onModifyCritRatio": crit_plus_1})
	_reg_item(event_core, 242, {"onSourceModifyAccuracy": Callable(scr, "_num_acc_mod").bind(4505, 4096)}, {"onSourceModifyAccuracy": -2}) # :7709
	_reg_item(event_core, 243, {"onBasePower": Callable(scr, "_cat_boost_on_bp").bind("physical")}, {"onBasePower": 16}) # :4235
	_reg_item(event_core, 244, {"onBasePower": Callable(scr, "_cat_boost_on_bp").bind("special")}, {"onBasePower": 16}) # :7750
	_reg_item(event_core, 245, {"onModifyDamage": Callable(scr, "_item245_on_mod_dmg")}) # :1897
	_reg_item(event_core, 247, { # :3400
		"onModifyDamage": Callable(scr, "_chain_mod").bind(5324.0, 4096.0),
		"onAfterMoveSecondarySelf": Callable(scr, "_item247_on_after_move_sec_self"),
	})
	_reg_item(event_core, 253, {"onSourceModifyAccuracy": Callable(scr, "_item253_on_src_mod_acc")}, {"onSourceModifyAccuracy": -2}) # :7821
	var item581_cb := Callable(scr, "_item581_on_mod_def")
	_reg_item(event_core, 581, {"onModifyDef": item581_cb, "onModifySpD": item581_cb}, {"onModifyDef": 2, "onModifySpD": 2}) # :1864
	_reg_item(event_core, 582, {"onModifyWeight": Callable(scr, "_item582_on_mod_weight")}) # :2173
	_reg_item(event_core, 683, { # :313
		"onModifySpD": boost_15,
		"onDisableMove": Callable(scr, "_item683_on_disable_move"),
	}, {"onModifySpD": 1})

	# --- Choice items (3): 197 (:959), 264 (:983), 274 (:1006) ---
	var ch_start := Callable(scr, "_choice_on_start")
	var ch_mod_mv := Callable(scr, "_choice_on_mod_move")
	_reg_item(event_core, 197, {"onStart": ch_start, "onModifyMove": ch_mod_mv, "onModifyAtk": boost_15}, {"onModifyAtk": 1})
	_reg_item(event_core, 264, {"onStart": ch_start, "onModifyMove": ch_mod_mv, "onModifySpe": boost_15})
	_reg_item(event_core, 274, {"onStart": ch_start, "onModifyMove": ch_mod_mv, "onModifySpA": boost_15}, {"onModifySpA": 1})

	# --- Speed-halving training items (7): 192 (:3646), 266-271 (:4719-4813) ---
	for iid in SPEED_HALVERS:
		_reg_item(event_core, iid, {"onModifySpe": half_spe})

	# --- Bad held items (6) ---
	_reg_item(event_core, 249, {"onResidual": Callable(scr, "_orb_on_residual").bind(StatsRef.STATUS_TOX)}, {}, 28, 3) # :6338
	_reg_item(event_core, 250, {"onResidual": Callable(scr, "_orb_on_residual").bind(StatsRef.STATUS_BRN)}, {}, 28, 3) # :2138
	_reg_item(event_core, 255, {"onEffectiveness": Callable(scr, "_item255_on_effectiveness"), "onModifySpe": half_spe}) # :3046
	_reg_item(event_core, 256, {"onFractionalPriority": -0.1}) # :3239 (plain value)
	_reg_item(event_core, 265, {"onResidual": Callable(scr, "_item265_on_residual"), "onHit": Callable(scr, "_item265_on_hit")}, {}, 28, 3) # :6108
	_reg_item(event_core, 293, {"onFractionalPriority": -0.1}) # :2341 (plain value)

	# --- Items read by other code (15) ---
	for iid in CORE_ONLY_ITEMS:
		_reg_item(event_core, iid, {})
	_reg_item(event_core, 272, { # :5629
		"onTrapPokemon": Callable(scr, "_item272_untrap").bind("trapped"),
		"onMaybeTrapPokemon": Callable(scr, "_item272_untrap").bind("maybe_trapped"),
	}, {"onTrapPokemon": -10, "onMaybeTrapPokemon": -10})
	_reg_item(event_core, 273, {"onTryHeal": Callable(scr, "_item273_on_try_heal")}, {"onTryHeal": 1}) # :482
	_reg_item(event_core, 586, {"onNegateImmunity": false}) # :5223 (plain value)
	_reg_item(event_core, 690, { # :5454
		"onImmunity": Callable(scr, "_item690_on_immunity"),
		"onTryHit": Callable(scr, "_item690_on_try_hit"),
	})
	_reg_item(event_core, 1181, { # :7436
		"onStart": Callable(scr, "_item1181_on_start"),
		"onUpdate": Callable(scr, "_item1181_on_update"),
		"onEnd": Callable(scr, "_item1181_on_end"),
	})

	# --- Residual & reactive items (11) ---
	_reg_item(event_core, 194, {"onFractionalPriority": Callable(scr, "_item194_on_frac_pri")}, {"onFractionalPriority": -2}) # :4985
	var flinch_cb := Callable(scr, "_flinch_item_on_mod_move")
	for iid in [198, 304]: # :3205, :5097
		_reg_item(event_core, iid, {"onModifyMove": flinch_cb}, {"onModifyMove": -1})
	_reg_item(event_core, 207, {"onDamage": Callable(scr, "_item207_on_damage")}, {"onDamage": -40}) # :2249
	_reg_item(event_core, 211, {"onResidual": Callable(scr, "_item211_on_residual")}, {}, 5, 4) # :3334
	_reg_item(event_core, 230, {"onAfterMoveSecondarySelf": Callable(scr, "_item230_on_after_move_sec_self")}, {"onAfterMoveSecondarySelf": -1}) # :5646
	_reg_item(event_core, 252, {"onDamage": Callable(scr, "_item252_on_damage")}, {"onDamage": -40}) # :2265
	_reg_item(event_core, 254, {"onStart": Callable(scr, "_item254_on_start")}) # :3989
	event_core.register_effect("item_254", {
		"id": "item_254", "effect_type": "Condition",
		"priorities": {"onTryMove": -2},
		"callbacks": {
			"onStart": Callable(scr, "_cond254_on_start"),
			"onTryMove": Callable(scr, "_cond254_on_try_move"),
			"onModifyDamage": Callable(scr, "_cond254_on_mod_dmg"),
		},
	})
	_reg_item(event_core, 257, {"onAttract": Callable(scr, "_item257_on_attract")}, {"onAttract": -100}) # :1390
	_reg_item(event_core, 258, {"onResidual": Callable(scr, "_item258_on_residual")}, {}, 5, 4) # :538
	_reg_item(event_core, 583, {"onDamagingHit": Callable(scr, "_item583_on_dmg_hit")}, {}, -1, -1, {"onDamagingHit": 2}) # :5291


# --- Registration & shared helpers ---

static func _reg_item(ec: Object, iid: int, cbs: Dictionary, priorities: Dictionary = {}, res_ord: int = -1, res_sub: int = -1, orders: Dictionary = {}) -> void:
	var d: Dictionary = {"id": "item:%d" % iid, "effect_type": "Item", "callbacks": cbs}
	if not priorities.is_empty(): d["priorities"] = priorities
	if res_ord >= 0: d["residual_order"] = res_ord
	if res_sub >= 0: d["residual_sub_order"] = res_sub
	if not orders.is_empty(): d["orders"] = orders
	ec.register_effect("item:%d" % iid, d)

static func _move_type(ctx: Dictionary) -> String:
	return str((ctx["effect"] as Dictionary).get("type", "")).to_lower() if ctx.get("effect", null) is Dictionary else ""

static func _move_cat(ctx: Dictionary) -> String:
	return str((ctx["effect"] as Dictionary).get("damage_class", "")).to_lower() if ctx.get("effect", null) is Dictionary else ""

static func _is_undef(v: Variant) -> bool:
	return v == null or (v is String and v == EventCoreRef.NO_CHANGE)

static func _chain_mod(ctx: Dictionary, num: float, den: float) -> Variant:
	ctx["event_core"].chain_modify(ctx["battle"], num, den)
	return EventCoreRef.NO_CHANGE

static func _add_crit_1(ctx: Dictionary) -> Variant:
	return int(ctx["relay_var"]) + 1


# --- Type boosters, plates, memories, drives & species items ---

static func _type_boost_on_bp(ctx: Dictionary, req_type: String) -> Variant:
	if _move_type(ctx) == req_type:
		ctx["event_core"].chain_modify(ctx["battle"], 4915, 4096)
	return EventCoreRef.NO_CHANGE

static func _deny_take_species(ctx: Dictionary, req_dex: int) -> Variant:
	# R8: (source?.baseSpecies.num === N) || pokemon.baseSpecies.num === N -> base_species_dex
	#   (data/items.ts:2164 plates 493, :2018 memories 773, :1438 drives 649; data/mods/gen8/items.ts:149 item 442 -> 487)
	var src: Variant = ctx["source"]
	var tgt: Variant = ctx["target"]
	if (src is Object and int((src as Object).get("base_species_dex")) == req_dex) \
		or (tgt is Object and int((tgt as Object).get("base_species_dex")) == req_dex):
		return false
	return true

static func _species_orb_on_bp(ctx: Dictionary, req_dexes: Array, req_types: Array) -> Variant:
	# R8: user.baseSpecies.num === N -> base_species_dex (data/items.ts:103, :3620, :5888, :2684)
	var user: Variant = ctx["target"]
	if user is Object and int((user as Object).get("base_species_dex")) in req_dexes and _move_type(ctx) in req_types:
		ctx["event_core"].chain_modify(ctx["battle"], 4915, 4096)
	return EventCoreRef.NO_CHANGE

static func _base_pid_stat_2x(ctx: Dictionary, req_pid: int) -> Variant:
	# R8: pokemon.baseSpecies.name === species:366 -> base_pokemon_id (data/items.ts:1369 item 203, :1352 item 204)
	if ctx["target"] is Object and int((ctx["target"] as Object).get("base_pokemon_id")) == req_pid:
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE

static func _base_dex_stat_2x(ctx: Dictionary, req_dexes: Array) -> Variant:
	# R8: pokemon.baseSpecies.baseSpecies === species:N -> base_species_dex (data/items.ts:3426,:3432 item 213; :6296 item 235)
	if ctx["target"] is Object and int((ctx["target"] as Object).get("base_species_dex")) in req_dexes:
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE

static func _cur_pid_untransformed_2x(ctx: Dictionary, req_pid: int) -> Variant:
	# R8: pokemon.species.name === species:132 && !pokemon.transformed -> pokemon_id (data/items.ts:3980 item 234, :5009 item 251)
	var pkmn: Variant = ctx["target"]
	if pkmn is Object and int((pkmn as Object).get("pokemon_id")) == req_pid and not bool((pkmn as Object).get("transformed")):
		ctx["event_core"].chain_modify(ctx["battle"], 2)
	return EventCoreRef.NO_CHANGE

static func _item233_on_crit(ctx: Dictionary) -> Variant:
	# R8: user.baseSpecies.name === species:113 -> base_pokemon_id (data/items.ts:3524)
	if ctx["target"] is Object and int((ctx["target"] as Object).get("base_pokemon_id")) == 113:
		return int(ctx["relay_var"]) + 2
	return EventCoreRef.NO_CHANGE

static func _item236_on_crit(ctx: Dictionary) -> Variant:
	# R8: [species:83, species:865].includes(user.baseSpecies.baseSpecies) -> base_species_dex (data/items.ts:3325)
	if ctx["target"] is Object and int((ctx["target"] as Object).get("base_species_dex")) in [83, 865]:
		return int(ctx["relay_var"]) + 2
	return EventCoreRef.NO_CHANGE


# --- Stat, accuracy & damage modifiers ---

static func _num_acc_mod(ctx: Dictionary, num: int, den: int) -> Variant:
	var rv: Variant = ctx["relay_var"]
	if rv is int or rv is float:
		ctx["event_core"].chain_modify(ctx["battle"], num, den)
	return EventCoreRef.NO_CHANGE

static func _cat_boost_on_bp(ctx: Dictionary, req_cat: String) -> Variant:
	if _move_cat(ctx) == req_cat:
		ctx["event_core"].chain_modify(ctx["battle"], 4505, 4096)
	return EventCoreRef.NO_CHANGE

static func _item245_on_mod_dmg(ctx: Dictionary) -> Variant:
	# data/items.ts:1903-1907 (ModifyDamage: ctx["source"] is defender)
	if ctx["source"] is Object and ctx["effect"] is Dictionary \
		and int(((ctx["source"] as Object).call("get_move_hit_data", ctx["effect"]) as Dictionary).get("type_mod", 0)) > 0:
		ctx["event_core"].chain_modify(ctx["battle"], 4915, 4096)
	return EventCoreRef.NO_CHANGE

static func _item247_on_after_move_sec_self(ctx: Dictionary) -> Variant:
	# data/items.ts:3409-3413 (ability #125 suppression handled in battle_actions.gd:332)
	var src: Variant = ctx["target"]
	var tgt: Variant = ctx["source"]
	var mv: Variant = ctx["effect"]
	if src is Object and src != tgt and mv is Dictionary \
		and str((mv as Dictionary).get("damage_class", "")).to_lower() != "status" \
		and not bool((src as Object).get("force_switch_flag")):
		var ec: Object = ctx["event_core"]
		(ctx["battle"] as Object).call("damage", float(int((src as Object).get("max_hp"))) / 10.0, src, src, ec.get_effect("item:247"))
	return EventCoreRef.NO_CHANGE

static func _item253_on_src_mod_acc(ctx: Dictionary) -> Variant:
	# data/items.ts:7828-7833
	var rv: Variant = ctx["relay_var"]
	var tgt: Variant = ctx["target"]
	var q: Object = (ctx["battle"] as Object).get("queue")
	if (rv is int or rv is float) and tgt is Object and (q == null or (q.call("will_move", tgt) as Dictionary).is_empty()):
		ctx["event_core"].chain_modify(ctx["battle"], 4915, 4096)
	return EventCoreRef.NO_CHANGE

static func _item581_on_mod_def(ctx: Dictionary) -> Variant:
	# R8: pokemon.baseSpecies.nfe -> base_species_dex via BattlerState.is_nfe() (data/items.ts:1872,:1878)
	if ctx["target"] is Object and bool((ctx["target"] as Object).call("is_nfe")):
		ctx["event_core"].chain_modify(ctx["battle"], 1.5)
	return EventCoreRef.NO_CHANGE

static func _item582_on_mod_weight(ctx: Dictionary) -> Variant:
	return int(int(ctx["relay_var"]) / 2)

static func _item683_on_disable_move(ctx: Dictionary) -> Variant:
	# data/items.ts:323-330 (exempts move #382)
	var battle: Object = ctx["battle"]
	var pkmn: Object = ctx["target"]
	for ms in (pkmn.get("moves") as Array):
		var mid: int = int((ms as Dictionary).get("move_id", 0))
		if mid != 382 and str((battle.call("lookup_move", mid) as Dictionary).get("damage_class", "")).to_lower() == "status":
			pkmn.call("disable_move", mid)
	return EventCoreRef.NO_CHANGE


# --- Choice items ---

static func _choice_on_start(ctx: Dictionary) -> Variant:
	(ctx["target"] as Object).call("remove_volatile", "choice_lock")
	return EventCoreRef.NO_CHANGE

static func _choice_on_mod_move(ctx: Dictionary) -> Variant:
	(ctx["target"] as Object).call("add_volatile", "choice_lock")
	return EventCoreRef.NO_CHANGE


# --- Bad held items & items read by other code ---

static func _orb_on_residual(ctx: Dictionary, status_id: int) -> Variant:
	var pkmn: Object = ctx["target"]
	pkmn.call("try_set_status", status_id, pkmn)
	return EventCoreRef.NO_CHANGE

static func _item255_on_effectiveness(ctx: Dictionary) -> Variant:
	# data/items.ts:3052-3056
	var tgt: Variant = ctx["target"]
	if not (tgt is Object): return EventCoreRef.NO_CHANGE
	var vols: Dictionary = (tgt as Object).get("volatiles")
	var fld: Object = (ctx["battle"] as Object).get("field")
	if vols.has("cond_275") or vols.has("cond_479") or (fld != null and bool(fld.call("has_pseudo_weather", "cond_356"))):
		return EventCoreRef.NO_CHANGE
	if _move_type(ctx) == "ground" and bool((tgt as Object).call("has_type", "flying")):
		return 0
	return EventCoreRef.NO_CHANGE

static func _item265_on_residual(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	(ctx["battle"] as Object).call("damage", float(int(pkmn.get("max_hp"))) / 8.0)
	return EventCoreRef.NO_CHANGE

static func _item265_on_hit(ctx: Dictionary) -> Variant:
	# data/items.ts:6119-6126
	var tgt: Variant = ctx["target"]
	var src: Variant = ctx["source"]
	var mv: Variant = ctx["effect"]
	if src is Object and tgt is Object and src != tgt and int((src as Object).get("item_id")) <= 0 \
		and mv is Dictionary and bool((ctx["battle"] as Object).call("check_move_makes_contact", mv, src, tgt)):
		var taken: Variant = (tgt as Object).call("take_item")
		var tid: int = int((taken as Dictionary).get("item_id", 0)) if taken is Dictionary else (int(taken) if taken is int else 0)
		if tid > 0:
			(src as Object).call("set_item", tid)
	return EventCoreRef.NO_CHANGE

static func _item272_untrap(ctx: Dictionary, prop_name: String) -> Variant:
	(ctx["target"] as Object).set(prop_name, false)
	return EventCoreRef.NO_CHANGE

static func _item273_on_try_heal(ctx: Dictionary) -> Variant:
	# data/items.ts:489-494
	if ctx["effect"] is Dictionary and str((ctx["effect"] as Dictionary).get("id", "")) in ITEM273_HEALS:
		ctx["event_core"].chain_modify(ctx["battle"], 5324, 4096)
	return EventCoreRef.NO_CHANGE

static func _item690_on_immunity(ctx: Dictionary) -> Variant:
	var k: String = str(ctx["relay_var"])
	return false if (k == "weather:3" or k == "weather:4" or k == "powder") else EventCoreRef.NO_CHANGE

static func _item690_on_try_hit(ctx: Dictionary) -> Variant:
	# data/items.ts:5463-5468 (-activate, not -immune; returns null)
	var tgt: Object = ctx["target"]
	if tgt != ctx["source"] and ctx["effect"] is Dictionary \
		and BattleActionsRef._has_flag(ctx["effect"] as Dictionary, "powder") and not bool(tgt.call("has_type", "grass")):
		return EventCoreRef.NULL
	return EventCoreRef.NO_CHANGE

static func _item1181_weather_change(ctx: Dictionary) -> void:
	var battle: Object = ctx["battle"]
	var fld: Object = battle.get("field")
	if fld != null and int(fld.call("effective_weather")) in [1, 2]:
		var pkmn: Object = ctx["target"]
		var ec: Object = ctx["event_core"]
		ec.run_event(battle, "WeatherChange", pkmn, pkmn, ec.get_effect("item:1181"))

static func _item1181_on_start(ctx: Dictionary) -> Variant:
	# data/items.ts:7443-7448
	if bool((ctx["target"] as Object).call("ignoring_item")):
		_item1181_weather_change(ctx)
	return EventCoreRef.NO_CHANGE

static func _item1181_on_update(ctx: Dictionary) -> Variant:
	# data/items.ts:7449-7455
	var st: Dictionary = ctx["state"]
	if bool(st.get("inactive", false)):
		st["inactive"] = false
		_item1181_weather_change(ctx)
	return EventCoreRef.NO_CHANGE

static func _item1181_on_end(ctx: Dictionary) -> Variant:
	# data/items.ts:7456-7461
	_item1181_weather_change(ctx)
	(ctx["state"] as Dictionary)["inactive"] = true
	return EventCoreRef.NO_CHANGE


# --- Residual & reactive items ---

static func _item194_on_frac_pri(ctx: Dictionary) -> Variant:
	# data/items.ts:4987-4993
	if float(ctx["relay_var"]) <= 0.0 and bool((ctx["battle"] as Object).get("rng").random_chance("item_194", 1, 5)):
		return 0.1
	return EventCoreRef.NO_CHANGE

static func _flinch_item_on_mod_move(ctx: Dictionary) -> Variant:
	# data/items.ts:3213-3224 (198), :5105-5116 (304)
	var mv: Variant = ctx["relay_var"]
	if not (mv is Dictionary) or str((mv as Dictionary).get("damage_class", "")).to_lower() == "status":
		return EventCoreRef.NO_CHANGE
	var md: Dictionary = mv
	if not (md.get("secondaries", null) is Array):
		md["secondaries"] = []
	var secs: Array = md["secondaries"]
	for s in secs:
		if s is Dictionary and str((s as Dictionary).get("volatile", (s as Dictionary).get("volatile_status", ""))) == "flinch":
			return EventCoreRef.NO_CHANGE
	secs.append({"chance": 10, "volatile": "flinch", "callbacks": {"onHit": Callable()}})
	return EventCoreRef.NO_CHANGE

static func _item207_on_damage(ctx: Dictionary) -> Variant:
	# data/items.ts:2256-2261 (randomChance MUST evaluate before hp/effect checks to match JS && order)
	var tgt: Object = ctx["target"]
	var hp: int = int(tgt.get("hp"))
	if bool((ctx["battle"] as Object).get("rng").random_chance("item_207", 1, 10)) \
		and float(ctx["relay_var"]) >= float(hp) \
		and ctx["effect"] is Dictionary and EventCoreRef.effect_type_of(ctx["effect"] as Dictionary) == "Move":
		# data/items.ts:2259
		(ctx["battle"] as Object).call("emit_event", "activate", {"cond": "item:207"}, tgt)
		return hp - 1
	return EventCoreRef.NO_CHANGE

static func _item211_on_residual(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	(ctx["battle"] as Object).call("heal", float(int(pkmn.get("max_hp"))) / 16.0)
	return EventCoreRef.NO_CHANGE

static func _item230_on_after_move_sec_self(ctx: Dictionary) -> Variant:
	# data/items.ts:5653-5657
	var pkmn: Object = ctx["target"]
	var td: int = int((ctx["effect"] as Dictionary).get("total_damage", 0)) if ctx["effect"] is Dictionary else 0
	if td > 0 and not bool(pkmn.get("force_switch_flag")):
		(ctx["battle"] as Object).call("heal", float(td) / 8.0, pkmn)
	return EventCoreRef.NO_CHANGE

static func _item252_on_damage(ctx: Dictionary) -> Variant:
	# data/items.ts:2272-2278
	var tgt: Object = ctx["target"]
	var hp: int = int(tgt.get("hp"))
	if hp == int(tgt.get("max_hp")) and float(ctx["relay_var"]) >= float(hp) \
		and ctx["effect"] is Dictionary and EventCoreRef.effect_type_of(ctx["effect"] as Dictionary) == "Move":
		if bool(tgt.call("use_item")):
			# data/items.ts:2276
			(ctx["battle"] as Object).call("emit_event", "activate", {"cond": "item:252"}, tgt)
			return hp - 1
	return EventCoreRef.NO_CHANGE

static func _item254_on_start(ctx: Dictionary) -> Variant:
	(ctx["target"] as Object).call("add_volatile", "item_254")
	return EventCoreRef.NO_CHANGE

static func _cond254_on_start(ctx: Dictionary) -> Variant:
	var st: Dictionary = ctx["state"]
	st["last_move"] = 0
	st["num_consecutive"] = 0
	return EventCoreRef.NO_CHANGE

static func _cond254_on_try_move(ctx: Dictionary) -> Variant:
	# data/items.ts:4004-4022
	var pkmn: Object = ctx["target"]
	if not bool(pkmn.call("has_item", 254)):
		pkmn.call("remove_volatile", "item_254")
		return EventCoreRef.NO_CHANGE
	var mv: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var mid: int = int(mv.get("id", 0))
	if mid in CALLS_MOVE_IDS:
		return EventCoreRef.NO_CHANGE
	var st: Dictionary = ctx["state"]
	var mltr: Variant = pkmn.get("move_last_turn_result")
	var last_ok: bool = not _is_undef(mltr) and not EventCoreRef.is_empty_return(mltr)
	if int(st.get("last_move", 0)) == mid and last_ok:
		st["num_consecutive"] = int(st.get("num_consecutive", 0)) + 1
	elif (pkmn.get("volatiles") as Dictionary).has("two_turn_move"):
		st["num_consecutive"] = 1 if int(st.get("last_move", 0)) != mid else (int(st.get("num_consecutive", 0)) + 1)
	else:
		st["num_consecutive"] = 0
	st["last_move"] = mid
	return EventCoreRef.NO_CHANGE

static func _cond254_on_mod_dmg(ctx: Dictionary) -> Variant:
	# data/items.ts:4023-4028
	var n: int = mini(5, int((ctx["state"] as Dictionary).get("num_consecutive", 0)))
	ctx["event_core"].chain_modify(ctx["battle"], ITEM254_MODS[n], 4096)
	return EventCoreRef.NO_CHANGE

static func _item257_on_attract(ctx: Dictionary) -> Variant:
	# data/items.ts:1396-1401
	var tgt: Variant = ctx["target"]
	var src: Variant = ctx["source"]
	if src is Object and src != tgt and not ((src as Object).get("volatiles") as Dictionary).has("cond_213"):
		(src as Object).call("add_volatile", "cond_213", tgt)
	return EventCoreRef.NO_CHANGE

static func _item258_on_residual(ctx: Dictionary) -> Variant:
	# data/items.ts:546-552
	var pkmn: Object = ctx["target"]
	var mhp: float = float(int(pkmn.get("max_hp")))
	if bool(pkmn.call("has_type", "poison")):
		(ctx["battle"] as Object).call("heal", mhp / 16.0)
	else:
		(ctx["battle"] as Object).call("damage", mhp / 8.0)
	return EventCoreRef.NO_CHANGE

static func _item583_on_dmg_hit(ctx: Dictionary) -> Variant:
	# data/items.ts:5298-5302
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	if src is Object and ctx["effect"] is Dictionary \
		and bool((ctx["battle"] as Object).call("check_move_makes_contact", ctx["effect"], src, tgt)):
		(ctx["battle"] as Object).call("damage", float(int((src as Object).get("max_hp"))) / 6.0, src, tgt)
	return EventCoreRef.NO_CHANGE
