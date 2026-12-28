# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Accuracy step and Gen 8 damage pipeline translated from
# pokemon-showdown@0.11.11 sim/battle-actions.ts:690-750 (hitStepAccuracy),
# :1585-1723 (getDamage), and :1724-1835 (modifyDamage).

const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")


static func _str_opt(d: Dictionary, key: String, fallback: String = "") -> String:
	var v: Variant = d.get(key, null)
	return fallback if (v == null or str(v) == "") else str(v)


static func hit_step_accuracy(
	battle: Object,
	attacker: Object,
	defender: Object,
	move: Dictionary,
	out_reason: Array = []
) -> bool:
	var event_core: Object = battle.get("event_core")
	var rng: Object = battle.get("rng")
	battle.set("active_target", defender)
	var acc: Variant = true
	var raw_acc_v: Variant = move.get("accuracy", 0)
	var raw_acc: int = 0 if (raw_acc_v is bool and bool(raw_acc_v)) else int(raw_acc_v)
	var ohko_val: Variant = move.get("ohko", null)
	var is_ohko: bool = (ohko_val is bool and bool(ohko_val)) or (ohko_val is String and str(ohko_val) != "")
	var ohko_type: String = str(ohko_val).to_lower() if (ohko_val is String and str(ohko_val) != "") else _str_opt(move, "ohko_type").to_lower()

	if is_ohko:
		if not bool(defender.call("is_semi_invulnerable")):
			var base_ohko: int = 20 if (ohko_type == "ice" and int(battle.get("gen")) >= 7 and not bool(attacker.call("has_type", "ice"))) else 30
			var atk_lvl: int = int(attacker.get("level"))
			var def_lvl: int = int(defender.get("level"))
			if atk_lvl < def_lvl or (ohko_type != "" and bool(defender.call("has_type", ohko_type))):
				out_reason.append("immune")
				return false
			acc = base_ohko + (atk_lvl - def_lvl)
	else:
		acc = true if raw_acc == 0 else raw_acc
		acc = event_core.run_event(battle, "ModifyAccuracy", defender, attacker, move, acc)
		if not (acc is bool):
			var boost: int = 0
			if not bool(move.get("ignore_accuracy", false)):
				var a_boosts: Dictionary = (attacker.get("boosts") as Dictionary).duplicate()
				var mod_a: Variant = event_core.run_event(battle, "ModifyBoost", attacker, null, null, a_boosts)
				if mod_a is Dictionary:
					a_boosts = mod_a
				boost = StatsRef.clamp_int(int(a_boosts.get("accuracy", 0)), -6, 6)
			if not bool(move.get("ignore_evasion", false)):
				var d_boosts: Dictionary = (defender.get("boosts") as Dictionary).duplicate()
				var mod_d: Variant = event_core.run_event(battle, "ModifyBoost", defender, null, null, d_boosts)
				if mod_d is Dictionary:
					d_boosts = mod_d
				boost = StatsRef.clamp_int(boost - int(d_boosts.get("evasion", 0)), -6, 6)
			acc = StatsRef.apply_accuracy_stage(int(acc), boost)

	var mid: int = int(move.get("id", 0))
	var always_hit: bool = bool(move.get("always_hit", false))
	var is_poison_m92: bool = (mid == 92 and bool(attacker.call("has_type", "poison")))
	var is_self_status: bool = (
		str(move.get("target", "")) == "self"
		and str(move.get("damage_class", "")).to_lower() == "status"
	)
	if always_hit or is_poison_m92 or is_self_status:
		acc = true
	else:
		acc = event_core.run_event(battle, "Accuracy", defender, attacker, move, acc)
		if not (acc is bool) and bool(battle.get("fog_bank_active")):
			acc = maxi(1, (int(acc) * 3) / 5)

	if acc is bool and bool(acc):
		return true
	var ok: bool = bool(rng.random_chance(BattleRandomRef.DRAW_ACCURACY, 0 if acc is bool else int(acc), 100))
	if not ok:
		out_reason.append("miss")
	return ok


static func get_damage(
	battle: Object,
	source: Object,
	target: Object,
	move: Dictionary,
	forced_crit: Variant = null,
	forced_roll: int = -1,
	suppress_messages: bool = false
) -> Dictionary:
	var event_core: Object = battle.get("event_core")
	var rng: Object = battle.get("rng")

	if not bool(target.call("run_immunity", move, not suppress_messages)):
		return {"immune": true, "damage": 0, "crit": false, "type_mod": 0, "result": false}

	# OHKO & fixed/level/callback damage (sim/battle-actions.ts:1606-1621)
	var ohko_v: Variant = move.get("ohko", null)
	if (ohko_v is bool and bool(ohko_v)) or (ohko_v is String and str(ohko_v) != ""):
		var ohko_d: int = int(target.get("max_hp"))
		return {"immune": false, "damage": ohko_d, "crit": false, "type_mod": 0, "result": ohko_d}
	var dmg_cb: Variant = event_core.get_callback(move, "damageCallback")
	if dmg_cb is Callable and (dmg_cb as Callable).is_valid():
		var dcb: Variant = (dmg_cb as Callable).call(battle, source, target, move)
		if dcb is int or dcb is float:
			var df: float = float(dcb)
			return {"immune": false, "damage": 0 if df == 0.0 else maxi(1, int(floor(df))), "crit": false, "type_mod": 0, "result": dcb}
		return {"immune": false, "damage": 0, "crit": false, "type_mod": 0, "result": EventCoreRef.NO_CHANGE if dcb == null else dcb}
	var fixed_v: Variant = move.get("fixed_damage", move.get("damage", null))
	if fixed_v != null:
		if fixed_v is String and str(fixed_v) == "level":
			var lv_d: int = int(source.get("level"))
			return {"immune": false, "damage": lv_d, "crit": false, "type_mod": 0, "result": lv_d}
		if (fixed_v is bool and not bool(fixed_v)) or (fixed_v is String and str(fixed_v) == EventCoreRef.NULL):
			return {"immune": false, "damage": 0, "crit": false, "type_mod": 0, "result": fixed_v}
		if (fixed_v is int and int(fixed_v) > 0) or (fixed_v is float and float(fixed_v) > 0.0):
			return {"immune": false, "damage": int(fixed_v), "crit": false, "type_mod": 0, "result": int(fixed_v)}

	var bp_v: Variant = int(move.get("power", 0))
	var bp_cb: Variant = event_core.get_callback(move, "basePowerCallback")
	if bp_cb is Callable and (bp_cb as Callable).is_valid():
		bp_v = (bp_cb as Callable).call(battle, source, target, move)
	if bp_v == null or (bp_v is String and bp_v == EventCoreRef.NO_CHANGE) or ((bp_v is int or bp_v is float) and float(bp_v) == 0.0):
		return {"immune": false, "damage": 0, "crit": false, "type_mod": 0, "result": EventCoreRef.NO_CHANGE}
	if EventCoreRef.is_empty_return(bp_v):
		return {"immune": false, "damage": 0, "crit": false, "type_mod": 0, "result": bp_v}
	var base_power: int = maxi(1, int(floor(float(bp_v))))

	# Crit calculation (sim/battle-actions.ts:1623-1647; Gen 8 1-indexed critRatio, willCrit skips draw)
	var meta: Dictionary = move.get("meta", {}) if move.get("meta", {}) is Dictionary else {}
	var base_crit_ratio: int = int(move["crit_ratio"]) if (move.has("crit_ratio") and move["crit_ratio"] != null and int(move["crit_ratio"]) > 0) else (1 + int(meta.get("crit_rate", 0)))
	var crit_ratio: int = int(event_core.run_event(battle, "ModifyCritRatio", source, target, move, base_crit_ratio))
	# Distortion overlay side rule (Plan §5.2, Decision 94): +1 stage only when move's own base crit_ratio >= 2.
	if base_crit_ratio >= 2 and bool(battle.call("has_place_side_rule", "high_crit_plus_1_stage")):
		crit_ratio += 1
	crit_ratio = StatsRef.clamp_int(crit_ratio, 0, 4)
	var crit_mult: Array[int] = [0, 24, 8, 2, 1]

	var is_crit: bool = false
	if forced_crit is bool:
		is_crit = bool(forced_crit)
	elif move.has("will_crit") and move["will_crit"] is bool:
		is_crit = bool(move["will_crit"])
	elif crit_ratio > 0:
		is_crit = bool(rng.random_chance(BattleRandomRef.DRAW_CRIT, 1, crit_mult[crit_ratio]))

	var mhd: Dictionary = target.call("get_move_hit_data", move)
	mhd["crit"] = is_crit
	if is_crit and EventCoreRef.is_empty_return(event_core.run_event(battle, "CriticalHit", target, null, move, true)):
		is_crit = false
		mhd["crit"] = false

	# BasePower event runs AFTER crit calculation (sim/battle-actions.ts:1650)
	var bp_res: Variant = event_core.run_event(battle, "BasePower", source, target, move, base_power, true)
	if EventCoreRef.is_empty_return(bp_res):
		return {"immune": false, "damage": 0, "crit": is_crit, "type_mod": 0, "result": 0}
	base_power = maxi(1, int(bp_res))

	var level: int = int(source.get("level"))
	var attacker: Object = target if _str_opt(move, "override_offensive_pokemon") == "target" else source
	var defender: Object = source if _str_opt(move, "override_defensive_pokemon") == "source" else target

	var is_phys: bool = _str_opt(move, "damage_class", "physical").to_lower() == "physical"
	var atk_stat: String = _str_opt(move, "override_offensive_stat", "atk" if is_phys else "spa")
	var def_stat: String = _str_opt(move, "override_defensive_stat", "def" if is_phys else "spd")

	var atk_boost: int = int((attacker.get("boosts") as Dictionary).get(atk_stat, 0))
	var def_boost: int = int((defender.get("boosts") as Dictionary).get(def_stat, 0))

	var ignore_neg_off: bool = bool(move.get("ignore_negative_offensive", false)) or is_crit
	var ignore_pos_def: bool = bool(move.get("ignore_positive_defensive", false)) or is_crit
	if bool(move.get("ignore_offensive", false)) or (ignore_neg_off and atk_boost < 0):
		atk_boost = 0
	if bool(move.get("ignore_defensive", false)) or (ignore_pos_def and def_boost > 0):
		def_boost = 0

	var attack: int = int(attacker.call("calculate_stat", atk_stat, atk_boost, 1.0, source))
	var defense: int = int(defender.call("calculate_stat", def_stat, def_boost, 1.0, target))

	var atk_ev: String = "ModifyAtk" if is_phys else "ModifySpA"
	var def_ev: String = "ModifyDef" if def_stat == "def" else "ModifySpD"
	# sim/battle-actions.ts:1710-1718: no floor-1 clamp; defense == 0 gives base_damage 0 (Infinity >>> 0)
	attack = int(event_core.run_event(battle, atk_ev, source, target, move, attack))
	defense = int(event_core.run_event(battle, def_ev, target, source, move, defense))

	# Base damage (sim/battle-actions.ts:1718): tr(tr(tr(tr(2 * L / 5 + 2) * P * A) / D) / 50)
	var base_damage: int = 0 if defense == 0 else (((((2 * level) / 5 + 2) * base_power * attack) / defense) / 50)
	return modify_damage(battle, base_damage, source, target, move, is_crit, forced_roll, suppress_messages)


static func modify_damage(
	battle: Object,
	base_damage: int,
	source: Object,
	target: Object,
	move: Dictionary,
	is_crit: bool,
	forced_roll: int = -1,
	suppress_messages: bool = false
) -> Dictionary:
	var event_core: Object = battle.get("event_core")
	var rng: Object = battle.get("rng")
	var move_type: String = str(move.get("type", "???")).to_lower()
	var dmg: int = base_damage + 2

	# Ability #185 2nd hit runs before weather (sim/battle-actions.ts:1737-1741)
	if int(move.get("multihit_ability_id", 0)) == 185 and int(move.get("hit", 1)) > 1:
		dmg = EventCoreRef.poke_round(dmg, 1024)

	# Weather modifier (sim/battle-actions.ts:1745)
	dmg = int(event_core.priority_event(battle, "WeatherModifyDamage", source, target, move, dmg))

	# Critical hit: Gen 6-8 1.5x (sim/battle-actions.ts:1751)
	if is_crit:
		dmg = (dmg * 3) / 2

	# Random roll 85..100 (sim/battle-actions.ts:1755)
	var roll: int = forced_roll if (forced_roll >= 85 and forced_roll <= 100) else int(rng.damage_roll())
	dmg = (dmg * roll) / 100

	# STAB (sim/battle-actions.ts:1761-1790)
	if move_type != "???":
		var is_stab: bool = bool(move.get("force_stab", false)) or bool(source.call("has_type", move_type))
		var stab4096: int = 6144 if is_stab else 4096
		stab4096 = int(event_core.run_event(battle, "ModifySTAB", source, target, move, stab4096))
		dmg = EventCoreRef.poke_round(dmg, stab4096)

	# Type effectiveness (sim/battle-actions.ts:1793-1814)
	var type_mod: int = StatsRef.clamp_int(int(target.call("run_effectiveness", move)), -6, 6)
	(target.call("get_move_hit_data", move) as Dictionary)["type_mod"] = type_mod
	if type_mod > 0:
		if not suppress_messages:
			# sim/battle-actions.ts:1800
			battle.call("emit_event", "supereffective", {}, target)
		for _i in range(type_mod):
			dmg *= 2
	elif type_mod < 0:
		if not suppress_messages:
			# sim/battle-actions.ts:1807
			battle.call("emit_event", "resisted", {}, target)
		for _i in range(-type_mod):
			dmg = dmg / 2
	if is_crit and not suppress_messages:
		if battle.has_method("mark_last_move"):
			battle.call("mark_last_move", "crit", true)
		# sim/battle-actions.ts:1814
		battle.call("emit_event", "crit", {}, target)

	# Burn physical halving (sim/battle-actions.ts:1810-1816; bypassed by active ability #62 and move #263)
	var is_phys: bool = str(move.get("damage_class", "physical")).to_lower() == "physical"
	if int(source.get("status")) == StatsRef.STATUS_BRN and is_phys:
		if not bool(source.call("has_ability", 62)) and int(move.get("id", 0)) != 263:
			dmg = EventCoreRef.poke_round(dmg, 2048)

	# Final modifiers (sim/battle-actions.ts:1820)
	dmg = int(event_core.run_event(battle, "ModifyDamage", source, target, move, dmg))

	# Floor clamp to 1 unless immune, then 16-bit truncation (sim/battle-actions.ts:1833-1841)
	if dmg == 0:
		dmg = 1
	dmg = StatsRef.trunc_int(dmg, 16)

	# Tenth Spring Place Field Effect overlay (OFF during all Showdown parity runs)
	if bool(battle.get("field_effects_enabled")):
		var fmod: int = int(battle.call("get_place_field_mod_4096", move_type))
		if fmod != 4096:
			dmg = maxi(1, EventCoreRef.poke_round(dmg, fmod))

	return {"immune": false, "damage": dmg, "crit": is_crit, "type_mod": type_mod, "result": dmg}


static func calc_all_16_rolls(
	battle: Object,
	source: Object,
	target: Object,
	move: Dictionary,
	is_crit: bool = false
) -> Array[int]:
	var out: Array[int] = []
	for roll in range(85, 101):
		var res := get_damage(battle, source, target, move, is_crit, roll, true)
		out.append(int(res["damage"]))
	return out
