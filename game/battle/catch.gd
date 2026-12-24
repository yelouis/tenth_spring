class_name Catch
extends RefCounted

# Gen 8 4096-scale capture formula and critical capture (Plan §4.2, Decision 84).
# Sources: Cave of Dragonflies Gen VIII Capture Mechanics; game/config/battle_rules.json.

const RulesRef := preload("res://battle/rules.gd")
const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")

const MAX_A: int = 1044480 # 255 * 4096
const BALL_IDS: Array[int] = [
	1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
	449, 450, 451, 452, 453, 454, 455, 457, 617, 887,
]
# 16 species in the 6 item-81 evolution chains (verified against evolutions.json).
const ITEM81_FAMILY_DEXES: Array[int] = [29, 30, 31, 32, 33, 34, 35, 36, 39, 40, 173, 174, 300, 301, 517, 518]
# 11 extradimensional species for ball 887 / 410-override rule.
const SPECIAL_887_DEXES: Array[int] = [793, 794, 795, 796, 797, 798, 799, 803, 804, 805, 806]


static func is_ball_item(item_id: int) -> bool: return BALL_IDS.has(item_id)
static func is_ultra_beast(dex: int) -> bool: return SPECIAL_887_DEXES.has(dex)


static func get_crit_dex_mult_x2(dex_caught: int) -> int:
	var bands: Array[int] = RulesRef.get_int_array("B_CATCH_CRIT_DEX_BANDS")
	if bands.size() < 5: bands = [30, 150, 300, 450, 600]
	for i in range(bands.size()):
		if dex_caught <= bands[i]: return i
	return bands.size()


static func status_mod_4096(status: int, ability_id: int = 0) -> int:
	if status == StatsRef.STATUS_SLP or status == StatsRef.STATUS_FRZ or ability_id == 213:
		return RulesRef.get_int("B_CATCH_STATUS_SLEEP_FREEZE_4096", 10240)
	if status in [StatsRef.STATUS_PAR, StatsRef.STATUS_BRN, StatsRef.STATUS_PSN, StatsRef.STATUS_TOX]:
		return RulesRef.get_int("B_CATCH_STATUS_MINOR_4096", 6144)
	return 4096


static func low_level_mod_4096(wild_level: int) -> int:
	var max_lv: int = RulesRef.get_int("B_CATCH_LOW_LEVEL_MAX", 20)
	return ((30 - clampi(wild_level, 1, max_lv - 1)) * 4096) / 10 if wild_level < max_lv else 4096


static func _has_any_type(types_arr: Array, wanted: Array[String]) -> bool:
	for t in types_arr:
		if wanted.has(str(t).to_lower()): return true
	return false


static func ball_modifiers(ball_id: int, params: Dictionary) -> Dictionary:
	if ball_id == 1:
		return {"guaranteed": true, "mult_4096": 4096, "catch_rate_delta": 0}
	var wild_dex: int = int(params.get("wild_dex", 0))
	if is_ultra_beast(wild_dex):
		return {"guaranteed": false, "mult_4096": 20480 if ball_id == 887 else 410, "catch_rate_delta": 0}
	var w_lv: int = maxi(1, int(params.get("wild_level", 1)))
	var p_lv: int = maxi(1, int(params.get("player_level", 1)))
	var turn: int = maxi(1, int(params.get("turn", 1)))
	var mult: int = 4096
	var delta: int = 0
	match ball_id:
		2: mult = 8192
		3: mult = 6144
		6:
			var wt: Variant = params.get("wild_types", [])
			if wt is Array and _has_any_type(wt as Array, ["water", "bug"]): mult = 14336
		7:
			# Decision 92 (Slice 12b): 3.5x at waterfront zone, or on water/fishing encounters.
			if str(params.get("encounter_zone", "")).strip_edges().to_lower() == "waterfront" or bool(params.get("is_water_encounter", false)) or bool(params.get("is_fishing", false)):
				mult = 14336
		8:
			if w_lv < 30: mult = ((41 - w_lv) * 4096) / 10
		9:
			if bool(params.get("species_already_caught", false)): mult = 14336
		10: mult = mini(16384, 4096 + maxi(0, turn - 1) * 1229)
		13:
			if bool(params.get("is_night", false)) or bool(params.get("is_haunted_interior", false)) or bool(params.get("is_dark_place", false)):
				mult = RulesRef.get_int("B_ITEM_13_MULT_4096", 12288)
		15:
			if turn == 1: mult = RulesRef.get_int("B_ITEM_15_MULT_4096", 20480)
		449:
			# Decision 92 (Slice 12b): 4.0x only on fishing encounters (waterfront stays 4096).
			if bool(params.get("is_fishing", false)): mult = 16384
		450:
			mult = 32768 if p_lv >= 4 * w_lv else (16384 if p_lv >= 2 * w_lv else (8192 if p_lv > w_lv else 4096))
		451:
			if ITEM81_FAMILY_DEXES.has(wild_dex): mult = 16384
		452:
			var w_hg: int = int(params.get("wild_weight_hg", 100))
			delta = -20 if w_hg < 1000 else (0 if w_hg < 2000 else (20 if w_hg < 3000 else 30))
		453:
			if int(params.get("wild_base_spe", 0)) >= 100: mult = 16384
		455:
			var p_dex: int = int(params.get("player_dex", 0))
			var p_g: int = int(params.get("player_gender", 0))
			var w_g: int = int(params.get("wild_gender", 0))
			if p_dex > 0 and p_dex == wild_dex and ((p_g == 1 and w_g == 2) or (p_g == 2 and w_g == 1)): mult = 32768
		617:
			if int(params.get("wild_status", 0)) == StatsRef.STATUS_SLP or int(params.get("wild_ability_id", 0)) == 213: mult = 16384
		887: mult = 410
	return {"guaranteed": false, "mult_4096": mult, "catch_rate_delta": delta}


static func compute(params: Dictionary) -> Dictionary:
	var bm: Dictionary = ball_modifiers(int(params.get("ball_id", 4)), params)
	if bool(bm.get("guaranteed", false)):
		return {"guaranteed": true, "a": MAX_A, "x_int": 255, "b": 65536, "cc_threshold": 0, "ball_mod_4096": 4096, "status_mod_4096": 4096, "low_level_mod_4096": 4096, "effective_catch_rate": 255}
	var max_hp: int = maxi(1, int(params.get("max_hp", 1)))
	var cur_hp: int = clampi(int(params.get("cur_hp", max_hp)), 1, max_hp)
	var eff_cr: int = clampi(int(params.get("catch_rate", 45)) + int(bm["catch_rate_delta"]), 1, 255)
	var b_mod: int = int(bm["mult_4096"])
	var st_mod: int = status_mod_4096(int(params.get("wild_status", 0)), int(params.get("wild_ability_id", 0)))
	var ll_mod: int = low_level_mod_4096(maxi(1, int(params.get("wild_level", 1))))
	var a: int = maxi(1, EventCoreRef.poke_round(EventCoreRef.poke_round(((3 * max_hp - 2 * cur_hp) * eff_cr * b_mod) / (3 * max_hp), st_mod), ll_mod))
	var x_int: int = mini(255, a / 4096)
	var b_val: int = 65536 if a >= MAX_A else clampi(int(floor(65536.0 / pow(255.0 / (float(a) / 4096.0), 0.1875))), 0, 65535)
	var cc_threshold: int = (x_int * get_crit_dex_mult_x2(int(params.get("dex_caught", 0)))) / 12
	return {"guaranteed": a >= MAX_A, "a": a, "x_int": x_int, "b": b_val, "cc_threshold": cc_threshold, "ball_mod_4096": b_mod, "status_mod_4096": st_mod, "low_level_mod_4096": ll_mod, "effective_catch_rate": eff_cr}


static func attempt_catch(params: Dictionary, rng: RefCounted) -> Dictionary:
	var ball_id: int = int(params.get("ball_id", 4))
	var res: Dictionary = compute(params)
	res["post_catch"] = {"ball_item_id": ball_id, "heal_full": ball_id == 14, "set_friendship": 150 if ball_id == 454 else -1, "luxury_bonus": ball_id == 11}
	if bool(res["guaranteed"]) or int(res["a"]) >= MAX_A:
		res["caught"] = true; res["is_crit"] = false; res["shakes"] = 4
		return res
	var is_crit: bool = int(rng.random_int(BattleRandomRef.DRAW_CRIT_CAPTURE, 0, 255)) < int(res["cc_threshold"])
	var shakes: int = 0
	var caught: bool = true
	for _i in range(1 if is_crit else 4):
		if int(rng.random_int(BattleRandomRef.DRAW_CATCH_SHAKE, 0, 65535)) < int(res["b"]): shakes += 1
		else: caught = false; break
	res["caught"] = caught; res["is_crit"] = is_crit; res["shakes"] = shakes
	return res


static func build_params_from_battle(battle: Object, ball_id: int, context: Dictionary = {}) -> Dictionary:
	var sides: Array = battle.get("sides")
	var player: Object = sides[0].call("active_battler") if sides.size() > 0 else null
	var wild: Object = sides[1].call("active_battler") if sides.size() > 1 else null
	var b_ctx: Variant = battle.get("catch_context")
	var params: Dictionary = (b_ctx as Dictionary).duplicate(true) if b_ctx is Dictionary else {}
	for k in context.keys():
		params[k] = context[k]
	params["ball_id"] = ball_id
	params["turn"] = maxi(1, int(params.get("turn", battle.get("turn"))))
	if wild != null:
		var w_dex: int = int(wild.get("species_dex"))
		var sp: Dictionary = battle.call("lookup_species", w_dex, str(wild.get("effective_form")))
		params["wild_dex"] = w_dex; params["wild_level"] = int(wild.get("level"))
		params["max_hp"] = int(wild.get("max_hp")); params["cur_hp"] = int(wild.get("hp"))
		params["wild_status"] = int(wild.get("status")); params["wild_ability_id"] = int(wild.get("ability_id"))
		params["wild_gender"] = int(wild.get("gender")); params["wild_types"] = wild.call("get_all_types")
		params["wild_weight_hg"] = int(wild.get("weight_hg"))
		params["wild_base_spe"] = int((wild.get("base_stats") as Dictionary).get("spe", 0))
		if not params.has("catch_rate"): params["catch_rate"] = int(sp.get("catch_rate", 45))
	if player != null:
		params["player_dex"] = int(player.get("species_dex")); params["player_level"] = int(player.get("level"))
		params["player_gender"] = int(player.get("gender"))
	return params
