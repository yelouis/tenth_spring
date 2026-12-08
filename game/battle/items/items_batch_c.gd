# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Gen 8 Batch C held items (Item 116 / Slice 11a: 47 berries + 18 gems, plus
# item_186 and cond_gem conditions) translated from pokemon-showdown@0.11.11
# data/items.ts and data/conditions.ts (:463-472).
#   Status & confusion cure berries (7): 126 (:836), 127 (:877), 128 (:4493),
#     129 (:5064), 130 (:292), 133 (:4514), 134 (:3533).
#   PP & heal berries (8): 131 (:3348), 132 (:4393), 135 (:5740),
#     136 (:2041), 137 (:7724), 138 (:3700), 139 (:159), 140 (:2909).
#   Type-resist berries (18): 161-177, 723 (177 halves any normal hit).
#   Pinch stat / crit / random-stat berries (7): 178 (:3380), 179 (:2382),
#     180 (:5482), 181 (:4533), 182 (:262), 183 (:3249), 184 (:5985).
#   Reactive & special berries (7): 185 (:1842), 186 (:4068 + item_186),
#     187 (:1235), 188 (:3084), 189 (:5380), 724 (:3173), 725 (:3783).
#   Non-battle berries (20, Item 160 / P7-0): 141-160 (data/items.ts, onEat: false).
#   Gems (18): 591-605, 668, 669, 731 (+ cond_gem, data/conditions.ts:463).

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")

const CORE_STATS: Array[String] = ["atk", "def", "spa", "spd", "spe"]
const PICKY_DISLIKED: Dictionary = {
	136: "atk", 137: "spa", 138: "spe", 139: "spd", 140: "def",
}
const RESIST_BERRIES: Dictionary = {
	161: "fire", 162: "water", 163: "electric", 164: "grass", 165: "ice", 166: "fighting",
	167: "poison", 168: "ground", 169: "flying", 170: "psychic", 171: "bug", 172: "rock",
	173: "ghost", 174: "dragon", 175: "dark", 176: "steel", 177: "normal", 723: "fairy",
}
const PINCH_STAT_BERRIES: Dictionary = {
	178: "atk", 179: "def", 180: "spe", 181: "spa", 182: "spd",
}
const GEMS: Dictionary = {
	591: "fire", 592: "water", 593: "electric", 594: "grass", 595: "ice", 596: "fighting",
	597: "poison", 598: "ground", 599: "flying", 600: "psychic", 601: "bug", 602: "rock",
	603: "ghost", 604: "dark", 605: "steel", 668: "dragon", 669: "normal", 731: "fairy",
}
const COMBO_CHECK_GEMS: Array[int] = [591, 592, 593, 594, 669]


static func register_all(event_core: Object) -> void:
	var scr: GDScript = load("res://battle/items/items_batch_c.gd") as GDScript
	var noop_cb := Callable(scr, "_noop")
	var pinch_upd := Callable(scr, "_pinch_eat_on_update")
	var half_upd := Callable(scr, "_half_hp_eat_on_update")

	# --- Status & confusion cure berries (7) ---
	for spec in [
		[126, [StatsRef.STATUS_PAR]],
		[127, [StatsRef.STATUS_SLP]],
		[128, [StatsRef.STATUS_PSN, StatsRef.STATUS_TOX]],
		[129, [StatsRef.STATUS_BRN]],
		[130, [StatsRef.STATUS_FRZ]],
	]:
		var st_ids: Array = spec[1]
		_reg_item(event_core, int(spec[0]), {
			"onUpdate": Callable(scr, "_status_berry_on_update").bind(st_ids),
			"onEat": Callable(scr, "_status_berry_on_eat").bind(st_ids),
		})
	_reg_item(event_core, 133, {
		"onUpdate": Callable(scr, "_item133_on_update"),
		"onEat": Callable(scr, "_item133_on_eat"),
	})
	_reg_item(event_core, 134, {
		"onAfterSetStatus": Callable(scr, "_item134_on_after_set_status"),
		"onUpdate": Callable(scr, "_item134_on_update"),
		"onEat": Callable(scr, "_item134_on_eat"),
	}, {"onAfterSetStatus": -1})

	# --- PP & heal berries (8) ---
	_reg_item(event_core, 131, {
		"onUpdate": Callable(scr, "_item131_on_update"),
		"onEat": Callable(scr, "_item131_on_eat"),
	})
	_reg_item(event_core, 132, {
		"onUpdate": half_upd,
		"onTryEatItem": Callable(scr, "_flat_heal_try_eat").bind(10),
		"onEat": Callable(scr, "_flat_heal_on_eat").bind(10),
	})
	_reg_item(event_core, 135, {
		"onUpdate": half_upd,
		"onTryEatItem": Callable(scr, "_frac_heal_try_eat").bind(4.0),
		"onEat": Callable(scr, "_frac_heal_on_eat").bind(4.0),
	})
	var third_try := Callable(scr, "_frac_heal_try_eat").bind(3.0)
	for iid_v in PICKY_DISLIKED.keys():
		_reg_item(event_core, int(iid_v), {
			"onUpdate": pinch_upd,
			"onTryEatItem": third_try,
			"onEat": Callable(scr, "_picky_heal_on_eat").bind(str(PICKY_DISLIKED[iid_v])),
		})

	# --- Type-resist berries (18) ---
	for iid_v in RESIST_BERRIES.keys():
		var iid: int = int(iid_v)
		_reg_item(event_core, iid, {
			"onSourceModifyDamage": Callable(scr, "_resist_on_src_mod_dmg").bind(str(RESIST_BERRIES[iid_v]), iid != 177),
			"onEat": noop_cb,
		})

	# --- Pinch stat / crit / random-stat berries (7) ---
	for iid_v in PINCH_STAT_BERRIES.keys():
		_reg_item(event_core, int(iid_v), {
			"onUpdate": pinch_upd,
			"onEat": Callable(scr, "_boost_stat_on_eat").bind(str(PINCH_STAT_BERRIES[iid_v]), 1),
		})
	_reg_item(event_core, 183, {
		"onUpdate": pinch_upd,
		"onEat": Callable(scr, "_add_vol_on_eat").bind("cond_116"),
	})
	_reg_item(event_core, 184, {
		"onUpdate": pinch_upd,
		"onEat": Callable(scr, "_item184_on_eat"),
	})

	# --- Reactive & special berries (7) + item_186 condition ---
	_reg_item(event_core, 185, {
		"onHit": Callable(scr, "_item185_on_hit"),
		"onTryEatItem": Callable(scr, "_frac_heal_try_eat").bind(4.0),
		"onEat": noop_cb,
	})
	_reg_item(event_core, 186, {
		"onResidual": pinch_upd,
		"onEat": Callable(scr, "_add_vol_on_eat").bind("item_186"),
	})
	event_core.register_effect("item_186", {
		"id": "item_186", "effect_type": "Condition", "duration": 2,
		"callbacks": {"onSourceAccuracy": Callable(scr, "_cond186_on_src_acc")},
	})
	_reg_item(event_core, 187, {
		"onFractionalPriority": Callable(scr, "_item187_on_frac_pri"),
		"onEat": noop_cb,
	}, {"onFractionalPriority": -2})
	_reg_item(event_core, 188, {
		"onDamagingHit": Callable(scr, "_recoil_berry_on_dmg_hit").bind("physical"),
		"onEat": noop_cb,
	})
	_reg_item(event_core, 189, {
		"onDamagingHit": Callable(scr, "_recoil_berry_on_dmg_hit").bind("special"),
		"onEat": noop_cb,
	})
	_reg_item(event_core, 724, {
		"onAfterMoveSecondary": Callable(scr, "_cat_berry_on_after_move_sec").bind("physical", true),
		"onEat": Callable(scr, "_boost_stat_on_eat").bind("def", 1),
	})
	_reg_item(event_core, 725, {
		"onAfterMoveSecondary": Callable(scr, "_cat_berry_on_after_move_sec").bind("special", false),
		"onEat": Callable(scr, "_boost_stat_on_eat").bind("spd", 1),
	})

	# --- Non-battle berries (20, Item 160 / P7-0): 141-160 (data/items.ts, onEat: false) ---
	for iid in range(141, 161):
		_reg_item(event_core, iid, {"onEat": false})

	# --- Gems (18) + cond_gem condition (data/conditions.ts:463-472) ---
	for iid_v in GEMS.keys():
		var iid: int = int(iid_v)
		_reg_item(event_core, iid, {
			"onSourceTryPrimaryHit": Callable(scr, "_gem_on_src_try_primary_hit").bind(str(GEMS[iid_v]), iid in COMBO_CHECK_GEMS),
		})
	event_core.register_effect("cond_gem", {
		"id": "cond_gem", "effect_type": "Condition",
		"duration": 1, "affects_fainted": true,
		"priorities": {"onBasePower": 14},
		"callbacks": {"onBasePower": Callable(scr, "_cond_gem_on_bp")},
	})


static func _reg_item(ec: Object, iid: int, cbs: Dictionary, priorities: Dictionary = {}) -> void:
	var d: Dictionary = {"id": "item:%d" % iid, "effect_type": "Item", "callbacks": cbs}
	if not priorities.is_empty():
		d["priorities"] = priorities
	ec.register_effect("item:%d" % iid, d)


static func _noop(_ctx: Dictionary) -> Variant:
	return EventCoreRef.NO_CHANGE


static func _is_pinch_hp(pkmn: Object) -> bool:
	var hp: int = int(pkmn.get("hp"))
	var mhp: int = int(pkmn.get("max_hp"))
	if hp * 4 <= mhp:
		return true
	if hp * 2 <= mhp and bool(pkmn.call("has_ability", 82)):
		return bool((pkmn.get("ability_state") as Dictionary).get("pinch_82", false))
	return false


static func _pinch_eat_on_update(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if _is_pinch_hp(pkmn):
		pkmn.call("eat_item")
	return EventCoreRef.NO_CHANGE


static func _half_hp_eat_on_update(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("hp")) * 2 <= int(pkmn.get("max_hp")):
		pkmn.call("eat_item")
	return EventCoreRef.NO_CHANGE


# --- Status & confusion cure handlers ---

static func _status_berry_on_update(ctx: Dictionary, st_ids: Array) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("status")) in st_ids:
		pkmn.call("eat_item")
	return EventCoreRef.NO_CHANGE


static func _status_berry_on_eat(ctx: Dictionary, st_ids: Array) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("status")) in st_ids:
		pkmn.call("cure_status")
	return EventCoreRef.NO_CHANGE


static func _item133_on_update(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if (pkmn.get("volatiles") as Dictionary).has("confusion"):
		pkmn.call("eat_item")
	return EventCoreRef.NO_CHANGE


static func _item133_on_eat(ctx: Dictionary) -> Variant:
	(ctx["target"] as Object).call("remove_volatile", "confusion")
	return EventCoreRef.NO_CHANGE


static func _item134_on_after_set_status(ctx: Dictionary) -> Variant:
	(ctx["target"] as Object).call("eat_item")
	return EventCoreRef.NO_CHANGE


static func _item134_on_update(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("status")) > 0 or (pkmn.get("volatiles") as Dictionary).has("confusion"):
		pkmn.call("eat_item")
	return EventCoreRef.NO_CHANGE


static func _item134_on_eat(ctx: Dictionary) -> Variant:
	var pkmn: Object = ctx["target"]
	pkmn.call("cure_status")
	pkmn.call("remove_volatile", "confusion")
	return EventCoreRef.NO_CHANGE


# --- PP & healing handlers ---

static func _item131_on_update(ctx: Dictionary) -> Variant:
	# data/items.ts:3356-3361
	var pkmn: Object = ctx["target"]
	if int(pkmn.get("hp")) <= 0:
		return EventCoreRef.NO_CHANGE
	for ms in (pkmn.get("moves") as Array):
		if int((ms as Dictionary).get("pp", 0)) == 0:
			pkmn.call("eat_item")
			break
	return EventCoreRef.NO_CHANGE


static func _item131_on_eat(ctx: Dictionary) -> Variant:
	# data/items.ts:3362-3369
	var pkmn: Object = ctx["target"]
	var chosen: Dictionary = {}
	for ms in (pkmn.get("moves") as Array):
		if int((ms as Dictionary).get("pp", 0)) == 0:
			chosen = ms
			break
	if chosen.is_empty():
		for ms in (pkmn.get("moves") as Array):
			var d: Dictionary = ms
			if int(d.get("pp", 0)) < int(d.get("max_pp", 0)):
				chosen = d
				break
	if chosen.is_empty():
		return EventCoreRef.NO_CHANGE
	var add_pp: int = 20 if bool(pkmn.call("has_ability", 247)) else 10
	chosen["pp"] = mini(int(chosen["pp"]) + add_pp, int(chosen["max_pp"]))
	return EventCoreRef.NO_CHANGE


static func _flat_heal_try_eat(ctx: Dictionary, amt: int) -> Variant:
	var battle: Object = ctx["battle"]
	if EventCoreRef.is_empty_return(ctx["event_core"].run_event(battle, "TryHeal", ctx["target"], null, battle.get("current_effect"), amt)):
		return false
	return EventCoreRef.NO_CHANGE


static func _flat_heal_on_eat(ctx: Dictionary, amt: int) -> Variant:
	(ctx["battle"] as Object).call("heal", amt)
	return EventCoreRef.NO_CHANGE


static func _frac_heal_try_eat(ctx: Dictionary, denom: float) -> Variant:
	var pkmn: Object = ctx["target"]
	var battle: Object = ctx["battle"]
	var amt: float = float(int(pkmn.get("max_hp"))) / denom
	if EventCoreRef.is_empty_return(ctx["event_core"].run_event(battle, "TryHeal", pkmn, null, battle.get("current_effect"), amt)):
		return false
	return EventCoreRef.NO_CHANGE


static func _frac_heal_on_eat(ctx: Dictionary, denom: float) -> Variant:
	var pkmn: Object = ctx["target"]
	(ctx["battle"] as Object).call("heal", float(int(pkmn.get("max_hp"))) / denom)
	return EventCoreRef.NO_CHANGE


static func _picky_heal_on_eat(ctx: Dictionary, disliked_stat: String) -> Variant:
	# Gen 8 1/3 heal (data/items.ts:2058-2063, :7741, :3717, :176, :2926)
	var pkmn: Object = ctx["target"]
	(ctx["battle"] as Object).call("heal", float(int(pkmn.get("max_hp"))) / 3.0)
	var dislikes: bool = false
	if pkmn.has_method("dislikes_flavor_stat"):
		dislikes = bool(pkmn.call("dislikes_flavor_stat", disliked_stat))
	else:
		var nid: int = StatsRef.clamp_int(int(pkmn.get("nature")), 0, 24)
		var inc_i: int = nid / 5
		var dec_i: int = nid % 5
		dislikes = (inc_i != dec_i) and StatsRef.NATURE_STAT_ORDER[dec_i] == disliked_stat
	if dislikes:
		pkmn.call("add_volatile", "confusion")
	return EventCoreRef.NO_CHANGE


# --- Type-resist, pinch, reactive, and gem handlers ---

static func _resist_on_src_mod_dmg(ctx: Dictionary, req_type: String, req_se: bool) -> Variant:
	# data/items.ts:4351-4362 (161-176, 723) & :906-917 (177 neutral allowed)
	var tgt: Variant = ctx["source"]
	var mv: Variant = ctx["effect"]
	if not (tgt is Object) or not (mv is Dictionary):
		return EventCoreRef.NO_CHANGE
	var md: Dictionary = mv
	if str(md.get("type", "")).to_lower() != req_type:
		return EventCoreRef.NO_CHANGE
	var t_obj: Object = tgt
	if req_se and int((t_obj.call("get_move_hit_data", md) as Dictionary).get("type_mod", 0)) <= 0:
		return EventCoreRef.NO_CHANGE
	var hit_sub: bool = (t_obj.get("volatiles") as Dictionary).has("cond_164") \
		and not BattleActionsRef._has_flag(md, "bypasssub") \
		and not (bool(md.get("infiltrates", false)) and int((ctx["battle"] as Object).get("gen")) >= 6)
	if hit_sub:
		return EventCoreRef.NO_CHANGE
	if bool(t_obj.call("eat_item")):
		ctx["event_core"].chain_modify(ctx["battle"], 0.5)
	return EventCoreRef.NO_CHANGE


static func _boost_stat_on_eat(ctx: Dictionary, stat_key: String, stages: int) -> Variant:
	(ctx["battle"] as Object).call("boost", {stat_key: stages})
	return EventCoreRef.NO_CHANGE


static func _add_vol_on_eat(ctx: Dictionary, vol_key: String) -> Variant:
	(ctx["target"] as Object).call("add_volatile", vol_key)
	return EventCoreRef.NO_CHANGE


static func _item184_on_eat(ctx: Dictionary) -> Variant:
	# data/items.ts:5999-6013
	var pkmn: Object = ctx["target"]
	var boosts_d: Dictionary = pkmn.get("boosts")
	var stats: Array = []
	for s in CORE_STATS:
		if int(boosts_d.get(s, 0)) < 6:
			stats.append(s)
	if not stats.is_empty():
		var battle: Object = ctx["battle"]
		var chosen: String = str(battle.get("rng").sample("item_184", stats))
		battle.call("boost", {chosen: 2})
	return EventCoreRef.NO_CHANGE


static func _item185_on_hit(ctx: Dictionary) -> Variant:
	# data/items.ts:1850-1856
	var tgt: Object = ctx["target"]
	var mv: Variant = ctx["effect"]
	if mv is Dictionary and int((tgt.call("get_move_hit_data", mv) as Dictionary).get("type_mod", 0)) > 0:
		if bool(tgt.call("eat_item")):
			(ctx["battle"] as Object).call("heal", float(int(tgt.get("max_hp"))) / 4.0)
	return EventCoreRef.NO_CHANGE


static func _cond186_on_src_acc(ctx: Dictionary) -> Variant:
	# data/items.ts:4087-4095
	var mv: Dictionary = ctx["effect"] if ctx["effect"] is Dictionary else {}
	var ohko: Variant = mv.get("ohko", null)
	var is_ohko: bool = (ohko is bool and bool(ohko)) or (ohko is String and str(ohko) != "")
	if not is_ohko:
		var src: Variant = ctx["source"]
		if src is Object:
			(src as Object).call("remove_volatile", "item_186")
		var acc: Variant = ctx["relay_var"]
		if acc is int or acc is float:
			ctx["event_core"].chain_modify(ctx["battle"], 4915.0, 4096.0)
	return EventCoreRef.NO_CHANGE


static func _item187_on_frac_pri(ctx: Dictionary) -> Variant:
	# data/items.ts:1244-1256 (Gen 9 ability branch omitted)
	var pkmn: Object = ctx["target"]
	if float(ctx["relay_var"]) <= 0.0 and _is_pinch_hp(pkmn) and bool(pkmn.call("eat_item")):
		return 0.1
	return EventCoreRef.NO_CHANGE


static func _recoil_berry_on_dmg_hit(ctx: Dictionary, req_cat: String) -> Variant:
	# data/items.ts:3092-3098 (188) & :5388-5394 (189)
	var tgt: Object = ctx["target"]
	var src: Variant = ctx["source"]
	var mv: Variant = ctx["effect"]
	if src is Object and mv is Dictionary \
		and str((mv as Dictionary).get("damage_class", "")).to_lower() == req_cat \
		and int((src as Object).get("hp")) > 0 and bool((src as Object).get("is_active")) \
		and not bool((src as Object).call("has_ability", 98)):
		if bool(tgt.call("eat_item")):
			var div: float = 4.0 if bool(tgt.call("has_ability", 247)) else 8.0
			(ctx["battle"] as Object).call("damage", float(int((src as Object).get("max_hp"))) / div, src, tgt)
	return EventCoreRef.NO_CHANGE


static func _cat_berry_on_after_move_sec(ctx: Dictionary, req_cat: String, skip_m217_heal: bool) -> Variant:
	# data/items.ts:3181-3186 (724) & :3791-3795 (725)
	var mv: Variant = ctx["effect"]
	if mv is Dictionary and str((mv as Dictionary).get("damage_class", "")).to_lower() == req_cat:
		var md: Dictionary = mv
		if skip_m217_heal and int(md.get("id", 0)) == 217 and md.get("heal", null) != null:
			return EventCoreRef.NO_CHANGE
		(ctx["target"] as Object).call("eat_item")
	return EventCoreRef.NO_CHANGE


static func _gem_on_src_try_primary_hit(ctx: Dictionary, req_type: String, check_combo: bool) -> Variant:
	# data/items.ts:2071-2076 (591-594, 669) & :1942-1947 (595-605, 668, 731)
	var tgt: Variant = ctx["target"]
	var src: Variant = ctx["source"]
	var mv: Variant = ctx["effect"]
	if not (src is Object) or not (mv is Dictionary) or tgt == src:
		return EventCoreRef.NO_CHANGE
	var md: Dictionary = mv
	if str(md.get("damage_class", "")).to_lower() == "status":
		return EventCoreRef.NO_CHANGE
	if check_combo and BattleActionsRef._has_flag(md, "combo_518_519_520"):
		return EventCoreRef.NO_CHANGE
	if str(md.get("type", "")).to_lower() == req_type and bool((src as Object).call("use_item")):
		(src as Object).call("add_volatile", "cond_gem")
	return EventCoreRef.NO_CHANGE


static func _cond_gem_on_bp(ctx: Dictionary) -> Variant:
	# data/conditions.ts:468-471
	ctx["event_core"].chain_modify(ctx["battle"], 5325.0, 4096.0)
	return EventCoreRef.NO_CHANGE
