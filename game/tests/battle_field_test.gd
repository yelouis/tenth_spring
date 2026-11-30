extends Node

# Unit tests for Slice 5a field weather, terrain, rooms, and future-attack turn overflow (Item 105),
# verified on pokemon-showdown@0.11.11 (sim/field.ts, sim/pokemon.ts:560-649,
# sim/battle.ts:3315-3317, data/conditions.ts:379-700, data/moves.ts).
# Self-contained synthetic species/moves so CI runs without local cache.

const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const DamageRef := preload("res://battle/damage.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

var _species_overrides: Dictionary = {}


func _synth_species(dex: int) -> Dictionary:
	var cfg: Dictionary = _species_overrides.get(dex, {})
	return {
		"dex": dex,
		"base_stats": {
			"hp": int(cfg.get("hp", 200)),
			"atk": int(cfg.get("atk", 95)),
			"def": int(cfg.get("def", 95)),
			"spa": int(cfg.get("spa", 95)),
			"spd": int(cfg.get("spd", 95)),
			"spe": int(cfg.get("spe", 80)),
		},
		"types": cfg.get("types", ["normal"]),
		"weight_hg": int(cfg.get("weight_hg", 500)),
	}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		59:
			return {"id": 59, "effect_type": "Move", "type": "ice", "damage_class": "special", "power": 110, "accuracy": 70, "pp": 5, "priority": 0, "target": "allAdjacentFoes", "flags": ["protect"], "meta": {"crit_rate": 0}}
		248:
			return {"id": 248, "effect_type": "Move", "type": "psychic", "damage_class": "special", "power": 120, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["future_move"], "ignore_immunity": true, "meta": {"crit_rate": 0}}
		433:
			return {"id": 433, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": -7, "target": "all", "pseudo_weather": "cond_433", "flags": [], "meta": {"crit_rate": 0}}
		9501:
			return {"id": 9501, "effect_type": "Move", "type": "water", "damage_class": "special", "power": 75, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9502:
			return {"id": 9502, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 75, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9503:
			return {"id": 9503, "effect_type": "Move", "type": "normal", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9504:
			return {"id": 9504, "effect_type": "Move", "type": "electric", "damage_class": "special", "power": 60, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9505:
			return {"id": 9505, "effect_type": "Move", "type": "electric", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		9506:
			return {"id": 9506, "effect_type": "Move", "type": "electric", "damage_class": "special", "power": 120, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		_:
			return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle() -> RefCounted:
	var pol := {"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0}
	return BattleStateRef.new(BattleRandomRef.create_policy(pol), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _case_weather_w1_w2_modifiers() -> String:
	# Showdown data/conditions.ts:476-591: weather 1 & 2 x1.5 and x0.5 on pre-weather 35 (BP 75) & 37 (BP 80).
	var z := [0, 0, 0, 0, 0, 0]
	_species_overrides = {9901: {"spa": 95, "types": ["normal"]}, 9902: {"spd": 95, "types": ["normal"]}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "ivs": z, "evs": z, "moves": [9501, 9502]}], [{"dex": 9902, "level": 50, "ivs": z, "evs": z, "moves": [9599]}])
	var fld: Object = b.field
	if not fld.has_method("set_weather") or not fld.has_method("is_weather"):
		return "FieldState missing set_weather/is_weather"
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	var w75 := _synth_move(9501)
	var f75 := _synth_move(9502)
	var w80 := w75.duplicate(); w80["power"] = 80
	var f80 := f75.duplicate(); f80["power"] = 80
	if int(DamageRef.get_damage(b, p0, p1, w75, false, 100, true)["damage"]) != 35:
		return "clear BP75 expected 35"
	fld.call("set_weather", 1, p0)
	if not bool(fld.call("is_weather", 1)) or int(fld.call("effective_weather")) != 1:
		return "weather 1 not active"
	var rw75: int = int(DamageRef.get_damage(b, p0, p1, w75, false, 100, true)["damage"])
	var rf75: int = int(DamageRef.get_damage(b, p0, p1, f75, false, 100, true)["damage"])
	var rw80: int = int(DamageRef.get_damage(b, p0, p1, w80, false, 100, true)["damage"])
	var rf80: int = int(DamageRef.get_damage(b, p0, p1, f80, false, 100, true)["damage"])
	if rw75 != 52 or rf75 != 17 or rw80 != 55 or rf80 != 18:
		return "weather 1 dmg got (%d,%d,%d,%d) exp (52,17,55,18)" % [rw75, rf75, rw80, rf80]
	fld.call("set_weather", 2, p0)
	var sf75: int = int(DamageRef.get_damage(b, p0, p1, f75, false, 100, true)["damage"])
	var sw75: int = int(DamageRef.get_damage(b, p0, p1, w75, false, 100, true)["damage"])
	var sf80: int = int(DamageRef.get_damage(b, p0, p1, f80, false, 100, true)["damage"])
	var sw80: int = int(DamageRef.get_damage(b, p0, p1, w80, false, 100, true)["damage"])
	if sf75 != 52 or sw75 != 17 or sf80 != 55 or sw80 != 18:
		return "weather 2 dmg got (%d,%d,%d,%d) exp (52,17,55,18)" % [sf75, sw75, sf80, sw80]
	fld.call("clear_weather")
	if int(fld.call("effective_weather")) != 0:
		return "clear_weather did not reset weather"
	return ""


func _case_weather_w3_rock_spd_modify_rounding() -> String:
	# Showdown data/conditions.ts:640-645: Rock SpD x1.5 via modify() rounds .5 down (101->151, 103->154, 105->157).
	var z := [0, 0, 0, 0, 0, 0]
	_species_overrides = {9901: {"spa": 95, "types": ["normal"]}, 9902: {"spd": 96, "types": ["rock"]}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "ivs": z, "evs": z, "moves": [9503]}], [{"dex": 9902, "level": 50, "ivs": z, "evs": z, "moves": [9599]}])
	var fld: Object = b.field
	if not fld.has_method("set_weather"):
		return "FieldState missing set_weather"
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	fld.call("set_weather", 3, p0)
	for pair in [[100, 150], [101, 151], [103, 154], [105, 157]]:
		(p1.get("stored_stats") as Dictionary)["spd"] = int(pair[0])
		var got_spd: int = int(p1.call("get_stat", "spd", false, false))
		if got_spd != int(pair[1]):
			return "weather 3 Rock SpD=%d got %d exp %d" % [pair[0], got_spd, pair[1]]
	(p1.get("stored_stats") as Dictionary)["spd"] = 101
	var sand_dmg: int = int(DamageRef.get_damage(b, p0, p1, _synth_move(9503), false, 100, true)["damage"])
	if sand_dmg != 18:
		return "weather 3 Rock SpD=101 dmg got %d exp 18" % sand_dmg
	fld.call("clear_weather")
	if int(p1.call("get_stat", "spd", false, false)) != 101:
		return "clear weather Rock SpD=101 expected 101"
	_species_overrides[9902] = {"spd": 96, "types": ["normal"]}
	var b2 := _make_battle()
	b2.setup_sides([{"dex": 9901, "level": 50, "ivs": z, "evs": z, "moves": [9503]}], [{"dex": 9902, "level": 50, "ivs": z, "evs": z, "moves": [9599]}])
	b2.field.call("set_weather", 3, b2.sides[0].active_battler())
	if int(b2.sides[1].active_battler().call("get_stat", "spd", false, false)) != 101:
		return "non-Rock SpD should not boost in weather 3"
	return ""


func _case_terrain_boost_5325_4096() -> String:
	# Showdown Gen 8 terrain x1.3 (5325/4096): BP 60->78 (dmg 36), 80->104 (dmg 47), 120->156 (dmg 70); airborne unboosted.
	var z := [0, 0, 0, 0, 0, 0]
	var rows := [[9504, 60, 78, 36, 28], [9505, 80, 104, 47, 37], [9506, 120, 156, 70, 54]]
	for grounded in [true, false]:
		_species_overrides = {
			9901: {"spa": 95, "types": ["normal"] if grounded else ["flying"]},
			9902: {"spd": 95, "types": ["normal"]},
		}
		var b := _make_battle()
		b.setup_sides([{"dex": 9901, "level": 50, "ivs": z, "evs": z, "moves": [9504, 9505, 9506]}], [{"dex": 9902, "level": 50, "ivs": z, "evs": z, "moves": [9599]}])
		var fld: Object = b.field
		if not fld.has_method("set_terrain") or not fld.has_method("is_terrain"):
			return "FieldState missing set_terrain/is_terrain"
		var p0: Object = b.sides[0].active_battler()
		var p1: Object = b.sides[1].active_battler()
		fld.call("set_terrain", 1, p0)
		if not bool(fld.call("is_terrain", 1)):
			return "terrain 1 not active"
		for r in rows:
			var mv := _synth_move(int(r[0]))
			var mod_bp: int = int(b.event_core.run_event(b, "BasePower", p0, p1, mv, int(r[1]), true))
			var dmg: int = int(DamageRef.get_damage(b, p0, p1, mv, false, 100, true)["damage"])
			var exp_bp: int = int(r[2]) if grounded else int(r[1])
			var exp_dmg: int = int(r[3]) if grounded else int(r[4])
			if mod_bp != exp_bp or dmg != exp_dmg:
				return "terrain grounded=%s BP=%d got (bp=%d,dmg=%d) exp (%d,%d)" % [str(grounded), r[1], mod_bp, dmg, exp_bp, exp_dmg]
	return ""


func _case_cond433_inversion_and_13bit_trunc() -> String:
	# Showdown sim/pokemon.ts:641-649 + sim/dex.ts:391: 10000 - speed truncated to 13 bits at spe 1, 5000, 9999.
	var z := [0, 0, 0, 0, 0, 0]
	_species_overrides = {9901: {"spe": 30, "types": ["normal"]}, 9902: {"spe": 130, "types": ["normal"]}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "ivs": z, "evs": z, "moves": [433, 9503]}], [{"dex": 9902, "level": 50, "ivs": z, "evs": z, "moves": [9503]}])
	var fld: Object = b.field
	if not fld.has_method("add_pseudo_weather") or not fld.has_method("get_pseudo_weather"):
		return "FieldState missing add_pseudo_weather/get_pseudo_weather"
	var p0: Object = b.sides[0].active_battler()
	for row in [[1, 1, 1807], [5000, 5000, 5000], [9999, 1807, 1]]:
		(p0.get("stored_stats") as Dictionary)["spe"] = int(row[0])
		var no_tr: int = int(p0.call("get_action_speed"))
		fld.call("add_pseudo_weather", "cond_433", p0)
		var with_tr: int = int(p0.call("get_action_speed"))
		fld.call("remove_pseudo_weather", "cond_433")
		if no_tr != int(row[1]) or with_tr != int(row[2]):
			return "cond_433 spe=%d got (no=%d,yes=%d) exp (%d,%d)" % [row[0], no_tr, with_tr, row[1], row[2]]
	# Verify live turn order reversal under #433
	(p0.get("stored_stats") as Dictionary)["spe"] = 35
	b.make_choices("move 1", "move 1")
	if (fld.call("get_pseudo_weather", "cond_433") as Dictionary).is_empty():
		return "#433 did not activate cond_433"
	var s2: Dictionary = b.make_choices("move 2", "move 1")
	var acts: Array = s2.get("action_order", [])
	if acts.size() < 2 or int((acts[0] as Dictionary).get("side", -1)) != 0:
		return "#433 failed to invert turn order: %s" % str(acts)
	return ""


func _case_overflowed_turn_count_and_m248() -> String:
	# Showdown sim/battle.ts:3315-3317 & data/conditions.ts:379-423: 8-bit turn overflow & #248 resolution.
	var z := [0, 0, 0, 0, 0, 0]
	_species_overrides = {9901: {"spa": 95, "spe": 110, "types": ["normal"]}, 9902: {"hp": 200, "spd": 95, "spe": 70, "types": ["normal"]}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "ivs": z, "evs": z, "moves": [248, 9599]}], [{"dex": 9902, "level": 50, "ivs": z, "evs": z, "moves": [9599]}])
	for row in [[1, 0], [2, 1], [3, 2], [254, 253], [255, 254], [256, 255], [257, 0]]:
		b.turn = int(row[0])
		if int(b.get_overflowed_turn_count()) != int(row[1]):
			return "get_overflowed_turn_count(turn=%d) got %d exp %d" % [row[0], int(b.get_overflowed_turn_count()), row[1]]
	# Cast #248 on turn 1 -> resolves at end of turn 3 (ending_turn = 2)
	b.turn = 1
	var d: Object = b.sides[1].active_battler()
	var max_hp: int = int(d.get("max_hp"))
	b.make_choices("move 1", "move 1")
	var sl0: Dictionary = (b.sides[1].get("slot_conditions") as Array)[0]
	if not sl0.has("future_move") or int((sl0["future_move"] as Dictionary).get("ending_turn", -1)) != 2:
		return "#248 T1 missing future_move(ending_turn=2): %s" % str(sl0)
	b.make_choices("move 2", "move 1")
	if int(d.get("hp")) != max_hp:
		return "#248 resolved early on T2"
	b.make_choices("move 2", "move 1")
	if int(d.get("hp")) >= max_hp or ((b.sides[1].get("slot_conditions") as Array)[0] as Dictionary).has("future_move"):
		return "#248 did not resolve cleanly on T3: hp=%d/%d" % [int(d.get("hp")), max_hp]
	# Cast #248 on turn 255 -> ending_turn=256, overflows to 0 on T257 so never resolves in Gen 8
	d.set("hp", max_hp)
	b.turn = 255
	b.make_choices("move 1", "move 1")
	b.make_choices("move 2", "move 1")
	b.make_choices("move 2", "move 1")
	if int(d.get("hp")) != max_hp or not ((b.sides[1].get("slot_conditions") as Array)[0] as Dictionary).has("future_move"):
		return "#248 cast on turn 255 should never resolve under Gen 8 8-bit overflow"
	return ""


func _case_m59_gen8_weather4_only() -> String:
	# Showdown data/mods/gen8/moves.ts:37-42 vs base data/moves.ts: #59 bypasses accuracy only in weather 4 (not Gen 9 weather 8).
	var z := [0, 0, 0, 0, 0, 0]
	_species_overrides = {9901: {"spa": 95, "spe": 110, "types": ["normal"]}, 9902: {"hp": 200, "spd": 95, "spe": 70, "types": ["normal"]}}
	for row in [[4, true], [0, false], [8, false]]:
		var pol := {"accuracy_mode": "never", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0}
		var b := BattleStateRef.new(BattleRandomRef.create_policy(pol), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))
		b.setup_sides([{"dex": 9901, "level": 50, "ivs": z, "evs": z, "moves": [59]}], [{"dex": 9902, "level": 50, "ivs": z, "evs": z, "moves": [9599]}])
		b.field.weather_id = int(row[0])
		var snap: Dictionary = b.make_choices("move 1", "move 1")
		var act0: Dictionary = (snap["action_order"] as Array)[0]
		if bool(act0.get("hit", false)) != bool(row[1]):
			return "#59 weather=%d hit=%s exp=%s" % [row[0], str(act0.get("hit", false)), str(row[1])]
	return ""


func run_test() -> bool:
	var cases := [
		["weather_w1_w2_modifiers", Callable(self, "_case_weather_w1_w2_modifiers")],
		["weather_w3_rock_spd_modify_rounding", Callable(self, "_case_weather_w3_rock_spd_modify_rounding")],
		["terrain_boost_5325_4096", Callable(self, "_case_terrain_boost_5325_4096")],
		["cond433_inversion_and_13bit_trunc", Callable(self, "_case_cond433_inversion_and_13bit_trunc")],
		["overflowed_turn_count_and_m248", Callable(self, "_case_overflowed_turn_count_and_m248")],
		["m59_gen8_weather4_only", Callable(self, "_case_m59_gen8_weather4_only")],
	]
	var all_ok := true
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_field_test [%s]: %s" % [pair[0], err])
			all_ok = false
	return all_ok
