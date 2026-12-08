extends Node

# Unit tests for Slices 7–9 ability machinery & abilities (Items 111–113), verified on
# pokemon-showdown@0.11.11 (sim/pokemon.ts:560-639,864-883,1433-1512,1715,1915-1968;
# sim/battle.ts:1311-1342,1902-1966,2667-2700; sim/battle-actions.ts:62-192,476,1585-1650;
# sim/field.ts:101-116; data/conditions.ts:68; data/abilities.ts:90,345,1116,1876,2105,
# 2301,3375,3427,4229,5206; data/mods/gen8/abilities.ts:482,521,1203).
# Self-contained synthetic species/moves so CI runs without local data cache.

const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const ABILITY_META_PATH: String = "res://config/battle_ability_meta_gen8.json"
const EXPECTED_FLAGS: Array[String] = [
	"breakable", "cant_suppress", "fails_copied_by_272", "fails_swapped_by_285",
	"not_copied_by_ability_222", "not_copied_by_ability_36", "not_given_by_494", "off_while_transformed",
]

var _species_overrides: Dictionary = {}


func _synth_species(dex: int) -> Dictionary:
	var cfg: Dictionary = _species_overrides.get(dex, {})
	return {
		"dex": dex,
		"base_stats": {
			"hp": int(cfg.get("hp", 100)), "atk": int(cfg.get("atk", 100)), "def": int(cfg.get("def", 100)),
			"spa": int(cfg.get("spa", 100)), "spd": int(cfg.get("spd", 100)), "spe": int(cfg.get("spe", 100)),
		},
		"types": cfg.get("types", ["psychic"]), "weight_hg": int(cfg.get("weight_hg", 500)),
	}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		55: return {"id": 55, "effect_type": "Move", "type": "water", "damage_class": "special", "power": 40, "accuracy": 100, "pp": 25, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		89: return {"id": 89, "effect_type": "Move", "type": "ground", "damage_class": "physical", "power": 100, "accuracy": 100, "pp": 10, "priority": 0, "target": "allAdjacent", "flags": ["protect", "mirror", "nonsky"], "meta": {"crit_rate": 0}}
		92: return {"id": 92, "effect_type": "Move", "type": "poison", "damage_class": "status", "power": 0, "accuracy": 90, "pp": 10, "priority": 0, "target": "normal", "status": 6, "flags": ["protect", "reflectable", "mirror"], "meta": {"crit_rate": 0}}
		161: return {"id": 161, "effect_type": "Move", "type": "normal", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "secondaries": [{"chance": 20}], "meta": {"crit_rate": 0}}
		240: return {"id": 240, "effect_type": "Move", "type": "water", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "all", "weather": 1, "flags": [], "meta": {"crit_rate": 0}}
		285: return {"id": 285, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "mirror", "bypasssub"], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle(rng: RefCounted = null) -> RefCounted:
	var r: RefCounted = rng if rng != null else BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0})
	return BattleStateRef.new(r, AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _case_ability_meta_schema() -> String:
	if not FileAccess.file_exists(ABILITY_META_PATH): return "missing %s" % ABILITY_META_PATH
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(ABILITY_META_PATH))
	if not (doc is Dictionary): return "invalid JSON in %s" % ABILITY_META_PATH
	var d: Dictionary = doc
	if str(d.get("oracle_package", "")) != "pokemon-showdown" or str(d.get("oracle_version", "")) != "0.11.11": return "invalid oracle header"
	if str(d.get("generator_sha256", "")).length() != 64 or int(d.get("schema_version", 0)) != 1 or int(d.get("ability_count", 0)) != 254:
		return "invalid header metadata"
	var fn_map: Variant = d.get("flag_names", null)
	var abs_map: Variant = d.get("abilities", null)
	if not (fn_map is Dictionary) or (fn_map as Dictionary).size() != EXPECTED_FLAGS.size() or not (abs_map is Dictionary) or (abs_map as Dictionary).size() != 254:
		return "flag_names or abilities size mismatch"
	for fl in EXPECTED_FLAGS:
		if not (fn_map as Dictionary).has(fl): return "flag_names missing %s" % fl
	var weather_sup: Array[int] = []
	for k in (abs_map as Dictionary).keys():
		var entry: Variant = (abs_map as Dictionary)[k]
		if not (entry is Dictionary) or not ((entry as Dictionary).get("flags", null) is Array): return "ability #%s missing flags" % str(k)
		for fl in ((entry as Dictionary)["flags"] as Array):
			if not EXPECTED_FLAGS.has(str(fl)): return "ability #%s unknown flag %s" % [str(k), str(fl)]
		if bool((entry as Dictionary).get("suppresses_weather", false)): weather_sup.append(int(k))
	weather_sup.sort()
	if weather_sup != [13, 76]: return "suppresses_weather got=%s exp=[13, 76]" % str(weather_sup)
	var ab25: Array = ((abs_map as Dictionary).get("25", {}) as Dictionary).get("flags", [])
	if ab25.has("not_given_by_494") or not ab25.has("fails_copied_by_272") or not ab25.has("fails_swapped_by_285"):
		return "Gen 8 #25 flags mismatch: %s" % str(ab25)
	if not (((abs_map as Dictionary).get("35", {}) as Dictionary).get("flags", []) as Array).is_empty(): return "Gen 8 #35 flags non-empty"
	var adb_scr: GDScript = AssetDBRef
	if not adb_scr.get_script_method_list().any(func(m): return str(m.get("name", "")) == "ability_meta"): return "AssetDB missing ability_meta"
	if not bool((adb_scr.call("ability_meta", 13) as Dictionary).get("suppresses_weather", false)): return "AssetDB.ability_meta(13) mismatch"
	return ""


func _case_ab4_draws_crit_roll_and_blocks_crit() -> String:
	# Showdown sim/battle-actions.ts:1623-1650 & data/abilities.ts:345 verified on pokemon-showdown@0.11.11:
	#   L50 base-100 Psychic (HP 175) #33 roll=100 forced crit=true: #35 -> crit=true hp=147; #4 -> crit drawn, crit=false hp=156.
	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["psychic"], "spe": 90}}
	for row in [[35, true, 147], [4, false, 156]]:
		var ab: int = int(row[0])
		var rng := BattleRandomRef.create_sequence([{"d": "crit", "num": 1, "den": 24, "v": true}, {"d": "damage_roll", "v": 100}], 0)
		var b := _make_battle(rng)
		b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 35, "moves": [33]}], [{"dex": 9902, "level": 50, "ability_id": ab, "moves": [150]}])
		var snap: Dictionary = b.make_choices("move 1", "move 1")
		if not rng.unforced_draws.is_empty(): return "ab=%d unforced=%s" % [ab, str(rng.unforced_draws)]
		var left: Array = rng.call("leftover_draws")
		if not left.is_empty(): return "ab=%d crit roll not drawn; leftover=%s" % [ab, str(left)]
		var act0: Dictionary = (snap["action_order"] as Array)[0]
		var got_hp: int = int(snap["sides"][1]["active"]["hp"])
		if bool(act0.get("crit", false)) != bool(row[1]) or got_hp != int(row[2]):
			return "ab=%d got crit=%s hp=%d exp crit=%s hp=%d" % [ab, str(act0.get("crit")), got_hp, str(row[1]), int(row[2])]
	return ""


func _case_ab109_ignores_foe_boosts_keeps_own() -> String:
	# Showdown sim/pokemon.ts:581,616 & data/abilities.ts:5206 verified on pokemon-showdown@0.11.11:
	#   [atk_ab, atk_stage, def_ab, def_stage, exp_hp] on L50 base-100 Psychic (HP 175) #33 roll=100 non-crit.
	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["psychic"], "spe": 90}}
	for row in [[35, 6, 35, 0, 103], [35, 6, 109, 0, 156], [35, 6, 109, 2, 165], [35, 0, 35, 6, 169], [109, 0, 35, 6, 156], [109, 2, 35, 6, 138]]:
		var b := _make_battle()
		b.setup_sides(
			[{"dex": 9901, "level": 50, "ability_id": int(row[0]), "moves": [33], "stages": [int(row[1]), 0, 0, 0, 0, 0, 0]}],
			[{"dex": 9902, "level": 50, "ability_id": int(row[2]), "moves": [150], "stages": [0, int(row[3]), 0, 0, 0, 0, 0]}]
		)
		var got_hp: int = int(b.make_choices("move 1", "move 1")["sides"][1]["active"]["hp"])
		if got_hp != int(row[4]): return "#109 case %s hp got=%d exp=%d" % [str(row), got_hp, int(row[4])]
	return ""


func _case_ignoring_ability_flags() -> String:
	# Showdown sim/pokemon.ts:864-883 verified on pokemon-showdown@0.11.11: off_while_transformed before cant_suppress.
	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["psychic"], "spe": 90}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 37, "moves": [33]}], [{"dex": 9902, "level": 50, "ability_id": 209, "moves": [33]}])
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	var checks := [
		[p0, 37, true, false, true], [p1, 209, true, false, false], [p1, 209, true, true, true],
		[p1, 209, false, true, true], [p1, 121, false, true, false], [p1, 121, true, true, false], [p1, 258, false, true, true],
	]
	for row in checks:
		var pk: Object = row[0]
		pk.set("ability_id", int(row[1]))
		var vols: Dictionary = pk.get("volatiles")
		if bool(row[2]): vols["cond_380"] = {"id": "cond_380"}
		else: vols.erase("cond_380")
		pk.set("transformed", bool(row[3]))
		if bool(pk.call("ignoring_ability")) != bool(row[4]):
			return "ignoring_ability ab=%d cond_380=%s tf=%s exp=%s" % [int(row[1]), str(row[2]), str(row[3]), str(row[4])]
	return ""


func _case_skill_swap_37_and_26() -> String:
	# Showdown sim/battle.ts:1311-1342 verified on pokemon-showdown@0.11.11:
	#   T1: #285 swaps #37<->#26; #89 Ground blocked by swapped #26 (hp 175, immune_ability=26).
	#   T2: Side 0 (#26) #33 deals 26 (hp 209/235); Side 1 (#37+STAB) #33 deals 60 (hp 115/175).
	_species_overrides = {
		9901: {"hp": 100, "atk": 100, "def": 100, "spa": 100, "spd": 100, "spe": 100, "types": ["psychic"]},
		9902: {"hp": 160, "atk": 110, "def": 65, "spa": 65, "spd": 110, "spe": 30, "types": ["normal"]},
	}
	var b := _make_battle()
	if not b.has_method("skill_swap"): return "BattleState missing skill_swap"
	b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 37, "moves": [285, 33]}], [{"dex": 9902, "level": 50, "ability_id": 26, "moves": [89, 33]}])
	var s1: Dictionary = b.make_choices("move 1", "move 1")
	if int(s1["sides"][0]["active"]["ability_id"]) != 26 or int(s1["sides"][1]["active"]["ability_id"]) != 37:
		return "T1 swap mismatch: %d / %d" % [int(s1["sides"][0]["active"]["ability_id"]), int(s1["sides"][1]["active"]["ability_id"])]
	var acts1: Array = s1["action_order"]
	if acts1.size() < 2 or not bool((acts1[1] as Dictionary).get("immune", false)) or int((acts1[1] as Dictionary).get("immune_ability", 0)) != 26 or int(s1["sides"][0]["active"]["hp"]) != 175:
		return "T1 swapped #26 did not block #89: %s" % str(acts1)
	var s2: Dictionary = b.make_choices("move 2", "move 2")
	if int(s2["sides"][0]["active"]["hp"]) != 115 or int(s2["sides"][1]["active"]["hp"]) != 209:
		return "T2 post-swap HP got %d/%d exp 115/209" % [int(s2["sides"][0]["active"]["hp"]), int(s2["sides"][1]["active"]["hp"])]
	return ""


func _case_start_order_tied_leads_zero_rolls() -> String:
	# Showdown sim/battle.ts:1902-1966,2667-2700 verified on pokemon-showdown@0.11.11:
	#   Tied L50 leads #150 vs #234: tie_pref=0 -> s0 atk=+1, s1 atk=+1; tie_pref=1 -> s0 atk=+2, s1 atk=+1.
	#   Tied L50 leads #150 vs #22:  tie_pref=0 -> s0 atk=-1, s1 atk=-1; tie_pref=1 -> s0 atk=0,  s1 atk=-1.
	#   Zero rolls consumed in sequence mode for start Speed ties.
	_species_overrides = {9901: {"types": ["psychic"], "spe": 100}, 9902: {"types": ["psychic"], "spe": 100}}
	for row in [[234, 0, 1, 1], [234, 1, 2, 1], [22, 0, -1, -1], [22, 1, 0, -1]]:
		var ab1: int = int(row[0])
		var tp: int = int(row[1])
		var rng := BattleRandomRef.create_sequence([], tp)
		var b := _make_battle(rng)
		b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 150, "moves": [150]}], [{"dex": 9902, "level": 50, "ability_id": ab1, "moves": [33]}])
		if not rng.unforced_draws.is_empty(): return "start ab1=%d tp=%d unforced=%s" % [ab1, tp, str(rng.unforced_draws)]
		if not (rng.call("leftover_draws") as Array).is_empty(): return "start ab1=%d tp=%d unexpected leftover" % [ab1, tp]
		var p0: Object = b.sides[0].active_battler()
		var p1: Object = b.sides[1].active_battler()
		var atk0: int = int((p0.get("boosts") as Dictionary).get("atk", 0))
		var atk1: int = int((p1.get("boosts") as Dictionary).get("atk", 0))
		if not bool(p0.get("transformed")) or int(p0.get("ability_id")) != ab1 or atk0 != int(row[2]) or atk1 != int(row[3]):
			return "start ab1=%d tp=%d got tf=%s ab=%d atk=%d/%d exp %d/%d" % [ab1, tp, str(p0.get("transformed")), int(p0.get("ability_id")), atk0, atk1, int(row[2]), int(row[3])]
	return ""


func _case_ab46_spends_2_pp() -> String:
	# Showdown sim/battle-actions.ts:476 & data/abilities.ts:3427 verified on pokemon-showdown@0.11.11:
	#   #33 (35 PP) vs #35 -> 34 PP, vs #46 -> 33 PP (2 PP spent); self-target #150 (40 PP) -> 39 PP either way.
	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["psychic"], "spe": 90}}
	for row in [[35, 34, 39], [46, 33, 39]]:
		var b := _make_battle()
		b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 35, "moves": [33, 150]}], [{"dex": 9902, "level": 50, "ability_id": int(row[0]), "moves": [150]}])
		var s1: Dictionary = b.make_choices("move 1", "move 1")
		var s2: Dictionary = b.make_choices("move 2", "move 1")
		var pp1: Array = s1["sides"][0]["active"]["moves_pp"]
		var pp2: Array = s2["sides"][0]["active"]["moves_pp"]
		if int(pp1[0]) != int(row[1]) or int(pp2[1]) != int(row[2]):
			return "#46 def_ab=%d got pp=%s/%s exp %d/%d" % [int(row[0]), str(pp1), str(pp2), int(row[1]), int(row[2])]
	return ""


func _case_ab212_poisons_steel_type() -> String:
	# Showdown sim/pokemon.ts:1715 verified on pokemon-showdown@0.11.11:
	#   L50 base-100 Steel/Poison (HP 175) hit by #92: #35 -> immune (st=0, hp=175); #212 -> st=6, tox=1, hp=165.
	_species_overrides = {
		9901: {"types": ["psychic"], "spe": 110},
		9903: {"types": ["steel"], "spe": 90},
		9904: {"types": ["poison"], "spe": 90},
	}
	for row in [[35, 9903, 0, 0, 175], [212, 9903, 6, 1, 165], [35, 9904, 0, 0, 175], [212, 9904, 6, 1, 165]]:
		var b := _make_battle()
		b.setup_sides([{"dex": 9901, "level": 50, "ability_id": int(row[0]), "moves": [92]}], [{"dex": int(row[1]), "level": 50, "ability_id": 35, "moves": [150]}])
		var act1: Dictionary = b.make_choices("move 1", "move 1")["sides"][1]["active"]
		if int(act1["status"]) != int(row[2]) or int(act1["toxic_stage"]) != int(row[3]) or int(act1["hp"]) != int(row[4]):
			return "#212 case %s got st=%d tox=%d hp=%d" % [str(row), int(act1["status"]), int(act1["toxic_stage"]), int(act1["hp"])]
	return ""


func _case_ab48_sleep_counts_down_twice() -> String:
	# Showdown data/conditions.ts:68 verified on pokemon-showdown@0.11.11:
	#   Initial sleep=4: #35 -> T1 rem=3, T2 rem=2, T3 rem=1, T4 wakes & hits (foe hp 175->156);
	#   #48 (init=4) -> T1 rem=2, T2 wakes & hits (156); #48 (init=3) -> T1 rem=1, T2 wakes & hits (156).
	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["psychic"], "spe": 90}}
	for row in [[35, 4, [3, 2, 1, 0]], [48, 4, [2, 0]], [48, 3, [1, 0]]]:
		var ab: int = int(row[0])
		var init_t: int = int(row[1])
		var exp_rems: Array = row[2]
		var rng := BattleRandomRef.create_sequence([{"d": "sleep_turns", "v": init_t}, {"d": "crit", "num": 1, "den": 24, "v": false}, {"d": "damage_roll", "v": 100}], 0)
		var b := _make_battle(rng)
		b.setup_sides([{"dex": 9901, "level": 50, "ability_id": ab, "status": 2, "moves": [33]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
		for ti in range(exp_rems.size()):
			var snap: Dictionary = b.make_choices("move 1", "move 1")
			var rem: int = int(snap["sides"][0]["active"]["sleep_turns_left"])
			var foe_hp: int = int(snap["sides"][1]["active"]["hp"])
			var exp_hp: int = 156 if ti == exp_rems.size() - 1 else 175
			if rem != int(exp_rems[ti]) or foe_hp != exp_hp:
				return "#48 ab=%d init=%d T%d got rem=%d hp=%d exp rem=%d hp=%d" % [ab, init_t, ti + 1, rem, foe_hp, int(exp_rems[ti]), exp_hp]
		if not rng.unforced_draws.is_empty() or not (rng.call("leftover_draws") as Array).is_empty():
			return "#48 ab=%d init=%d draw mismatch unforced=%s leftover=%s" % [ab, init_t, str(rng.unforced_draws), str(rng.call("leftover_draws"))]
	return ""


func _case_forme_change_permanent_and_ab211_max_hp() -> String:
	# Showdown sim/pokemon.ts:1433-1512 & data/abilities.ts:3375 verified on pokemon-showdown@0.11.11:
	#   Non-permanent form change keeps status/boosts and reverts on switch;
	#   Permanent #718 -> 10120 (L50 31 IVs 0 EVs Hardy): max_hp 183->291, hp 90->198, spa 101->111, spe 115->105,
	#   keeps par + atk +2 immediately, and retains form/max_hp/stats after switch out & back.
	_species_overrides = {
		9910: {"hp": 60, "atk": 50, "def": 140, "spa": 50, "spd": 140, "spe": 60, "types": ["steel", "ghost"]},
		718: {"hp": 108, "atk": 100, "def": 121, "spa": 81, "spd": 95, "spe": 95, "types": ["dragon", "ground"]},
		9902: {"types": ["normal"], "spe": 50},
	}
	var b1 := _make_battle()
	b1.setup_sides([{"dex": 9910, "level": 50, "ability_id": 35, "moves": [150]}, {"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
	var p0: Object = b1.sides[0].active_battler()
	if not p0.has_method("forme_change"): return "BattlerState missing forme_change"
	p0.call("set_status", 1)
	(p0.get("boosts") as Dictionary)["atk"] = 2
	var temp_form := {"dex": 9910, "pokemon_id": 10026, "base_stats": {"hp": 60, "atk": 140, "def": 50, "spa": 140, "spd": 50, "spe": 60}, "types": ["steel", "ghost"], "weight_hg": 530}
	if not bool(p0.call("forme_change", temp_form, null, false)): return "non-permanent forme_change returned false"
	if int(p0.get("pokemon_id")) != 10026 or int((p0.get("stored_stats") as Dictionary).get("atk", 0)) != 160 or int(p0.get("status")) != 1 or int((p0.get("boosts") as Dictionary).get("atk", 0)) != 2:
		return "non-permanent form state mismatch: pid=%d atk=%d st=%d b=%d" % [int(p0.get("pokemon_id")), int((p0.get("stored_stats") as Dictionary).get("atk", 0)), int(p0.get("status")), int((p0.get("boosts") as Dictionary).get("atk", 0))]
	b1.make_choices("switch 2", "move 1")
	b1.make_choices("switch 2", "move 1")
	p0 = b1.sides[0].active_battler()
	if int(p0.get("pokemon_id")) != 9910 or int((p0.get("stored_stats") as Dictionary).get("atk", 0)) != 70 or int(p0.get("status")) != 1:
		return "non-permanent form failed to revert on switch: pid=%d atk=%d" % [int(p0.get("pokemon_id")), int((p0.get("stored_stats") as Dictionary).get("atk", 0))]

	var b2 := _make_battle()
	b2.setup_sides([{"dex": 718, "level": 50, "ability_id": 211, "moves": [150], "status": 1, "stages": [2, 0, 0, 0, 0, 0, 0], "start_hp": 90}, {"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
	var z: Object = b2.sides[0].active_battler()
	if int(z.get("max_hp")) != 183 or int(z.get("hp")) != 90: return "#718 init hp=%d/%d exp 90/183" % [int(z.get("hp")), int(z.get("max_hp"))]
	var perm_form := {"dex": 718, "pokemon_id": 10120, "base_stats": {"hp": 216, "atk": 100, "def": 121, "spa": 91, "spd": 95, "spe": 85}, "types": ["dragon", "ground"], "abilities": [211], "weight_hg": 6100}
	if not bool(z.call("forme_change", perm_form, {"id": "ability:211", "effect_type": "Ability"}, true)): return "permanent forme_change returned false"
	var zst: Dictionary = z.get("stored_stats")
	if int(z.get("pokemon_id")) != 10120 or int(z.get("max_hp")) != 291 or int(z.get("hp")) != 198 or int(z.get("status")) != 1 or int((z.get("boosts") as Dictionary).get("atk", 0)) != 2 or int(zst.get("spa", 0)) != 111 or int(zst.get("spe", 0)) != 105:
		return "#211 perm mismatch: pid=%d hp=%d/%d st=%d atk_b=%d spa=%d spe=%d" % [int(z.get("pokemon_id")), int(z.get("hp")), int(z.get("max_hp")), int(z.get("status")), int((z.get("boosts") as Dictionary).get("atk", 0)), int(zst.get("spa", 0)), int(zst.get("spe", 0))]
	b2.make_choices("switch 2", "move 1")
	b2.make_choices("switch 2", "move 1")
	z = b2.sides[0].active_battler()
	zst = z.get("stored_stats")
	if int(z.get("pokemon_id")) != 10120 or int(z.get("max_hp")) != 291 or int(z.get("hp")) != 198 or int(z.get("status")) != 1 or int((z.get("boosts") as Dictionary).get("atk", 0)) != 0 or int(zst.get("spa", 0)) != 111 or int(zst.get("spe", 0)) != 105:
		return "#211 post-switch mismatch: pid=%d hp=%d/%d st=%d spa=%d spe=%d" % [int(z.get("pokemon_id")), int(z.get("hp")), int(z.get("max_hp")), int(z.get("status")), int(zst.get("spa", 0)), int(zst.get("spe", 0))]
	return ""


func _case_sp774_core_form_read_from_pack() -> String:
	# Verifies #774 core form numbers come from battle_forms.json ("10136") via AssetDB, never hardcoded.
	var tmp_dir := "user://test/ab_pack_774"
	var data_dir := tmp_dir.path_join("data")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(data_dir))
	var sp_f := FileAccess.open(data_dir.path_join("species.json"), FileAccess.WRITE)
	sp_f.store_string(JSON.stringify({"species": {"774": {"dex": 774, "base_stats": {"hp": 60, "atk": 60, "def": 100, "spa": 60, "spd": 100, "spe": 60}, "types": ["rock", "flying"], "weight_hg": 400, "gender_rate": -1, "abilities": [197]}}}))
	sp_f.close()
	var bf_f := FileAccess.open(data_dir.path_join("battle_forms.json"), FileAccess.WRITE)
	bf_f.store_string(JSON.stringify({"10136": {"species_dex": 774, "pokemon_id": 10136, "base_stats": {"hp": 70, "atk": 111, "def": 55, "spa": 111, "spd": 55, "spe": 133}, "types": ["rock", "flying"], "weight_hg": 7, "abilities": [197]}}))
	bf_f.close()
	AssetDBRef.clear_memory_cache()
	var err := ""
	var rng := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0})
	var b := BattleStateRef.new(rng, tmp_dir, Callable(), Callable(self, "_synth_move"))
	b.setup_sides([{"dex": 774, "level": 50, "ability_id": 35, "moves": [150]}], [{"dex": 774, "level": 50, "ability_id": 35, "moves": [150]}])
	var p0: Object = b.sides[0].active_battler()
	var bs: Dictionary = p0.get("base_stats")
	if int(p0.get("pokemon_id")) != 10136 or int(bs.get("hp", 0)) != 70 or int(bs.get("atk", 0)) != 111 or int(bs.get("spe", 0)) != 133 or int(p0.get("weight_hg")) != 7:
		err = "synthetic pack #774 core not read from battle_forms.json: pid=%d bs=%s wt=%d" % [int(p0.get("pokemon_id")), str(bs), int(p0.get("weight_hg"))]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(data_dir.path_join("species.json")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(data_dir.path_join("battle_forms.json")))
	AssetDBRef.clear_memory_cache()
	if err != "": return err
	if AssetDBRef.is_data_ready():
		var bf: Dictionary = AssetDBRef.battle_form(10136)
		var sp_met: Dictionary = AssetDBRef.species(774)
		if bf.is_empty() or int(bf.get("species_dex", 0)) != 774 or int(bf.get("pokemon_id", 0)) != 10136:
			return "local v5 pack missing battle_form(10136): %s" % str(bf)
		if (bf.get("base_stats", {}) as Dictionary) == (sp_met.get("base_stats", {}) as Dictionary):
			return "local v5 pack 10136 base_stats identical to base 774"
		var b_real := BattleStateRef.new(rng)
		b_real.setup_sides([{"dex": 774, "level": 50, "ability_id": 35, "moves": [150]}], [{"dex": 143, "level": 50, "ability_id": 35, "moves": [150]}])
		var pr: Object = b_real.sides[0].active_battler()
		var pr_bs: Dictionary = pr.get("base_stats")
		var bf_bs: Dictionary = bf["base_stats"]
		var bs_ok: bool = int(pr.get("pokemon_id")) == 10136 and int(pr.get("weight_hg")) == int(bf.get("weight_hg", -1))
		for sk in ["hp", "atk", "def", "spa", "spd", "spe"]:
			if int(pr_bs.get(sk, -1)) != int(bf_bs.get(sk, -2)): bs_ok = false
		if not bs_ok:
			return "real pack #774 start mismatch: pid=%d bs=%s exp=%s" % [int(pr.get("pokemon_id")), str(pr_bs), str(bf_bs)]
	return ""


func _case_suppressing_weather_ab76() -> String:
	# Showdown sim/field.ts:101-116 & data/abilities.ts:90 verified on pokemon-showdown@0.11.11:
	#   L50 base-100 Psychic (HP 175) #55 Water Special (BP 40) in weather 1:
	#   with #76 active -> suppressing_weather=true, effective_weather=0, dmg=19 (hp 156);
	#   after #76 leaves -> suppressing_weather=false, effective_weather=1, dmg=28 (hp 147);
	#   with #76 under cond_380 -> suppressing_weather=false.
	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["psychic"], "spe": 90}}
	var b := _make_battle()
	if (b.event_core.get_effect("ability:76") as Dictionary).is_empty(): return "ability:76 not registered"
	b.setup_sides(
		[{"dex": 9901, "level": 50, "ability_id": 35, "moves": [240, 55, 150]}],
		[{"dex": 9902, "level": 50, "ability_id": 76, "moves": [150]}, {"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}]
	)
	b.make_choices("move 1", "move 1")
	if int(b.field.weather_id) != 1 or not bool(b.field.suppressing_weather()) or int(b.field.effective_weather()) != 0 or bool(b.field.is_weather(1)):
		return "#76 failed to suppress weather 1: wid=%d sup=%s eff=%d" % [int(b.field.weather_id), str(b.field.suppressing_weather()), int(b.field.effective_weather())]
	var s2: Dictionary = b.make_choices("move 2", "move 1")
	if int(s2["sides"][1]["active"]["hp"]) != 156:
		return "#76 suppressed weather #55 hp got=%d exp=156" % int(s2["sides"][1]["active"]["hp"])
	var p1: Object = b.sides[1].active_battler()
	(p1.get("volatiles") as Dictionary)["cond_380"] = {"id": "cond_380"}
	var sup_under_380: bool = bool(b.field.suppressing_weather())
	(p1.get("volatiles") as Dictionary).erase("cond_380")
	if sup_under_380: return "#76 under cond_380 still suppressed weather"
	b.make_choices("move 3", "switch 2")
	if int(b.field.weather_id) != 1 or bool(b.field.suppressing_weather()) or int(b.field.effective_weather()) != 1 or not bool(b.field.is_weather(1)):
		return "weather 1 did not resume after #76 left: wid=%d sup=%s eff=%d" % [int(b.field.weather_id), str(b.field.suppressing_weather()), int(b.field.effective_weather())]
	var s4: Dictionary = b.make_choices("move 2", "move 1")
	if int(s4["sides"][1]["active"]["hp"]) != 147:
		return "unsuppressed weather #55 hp got=%d exp=147" % int(s4["sides"][1]["active"]["hp"])
	return ""


func _case_ab1_flinch_no_move_secondary_inherit_f156() -> String:
	# F156: ability #1 appends a 10% flinch secondary without inheriting move secondary_on_hit (e.g. #161).
	# When both secondaries pass (15<20 and 3<10), move_161 must roll ONCE (not twice) and defender flinches.
	_species_overrides = {9901: {"types": ["normal"], "spe": 120}, 9902: {"types": ["psychic"], "hp": 160, "spe": 80}}
	var rng := BattleRandomRef.create_sequence([
		{"d": "crit", "num": 1, "den": 24, "v": false},
		{"d": "damage_roll", "v": 100},
		{"d": "secondary", "v": 15},
		{"d": "move_161", "v": 0},
		{"d": "secondary", "v": 3},
	], 0)
	var b := _make_battle(rng)
	b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 1, "moves": [161]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [33]}])
	var snap: Dictionary = b.make_choices("move 1", "move 1")
	if not rng.unforced_draws.is_empty(): return "F156 unexpected extra draw: %s" % str(rng.unforced_draws)
	var left: Array = rng.call("leftover_draws")
	if not left.is_empty(): return "F156 leftover draws: %s" % str(left)
	var flinched := false
	for ev in (snap.get("events", []) as Array):
		if ev is Dictionary and str((ev as Dictionary).get("k", "")) == "cant" and str((ev as Dictionary).get("reason", "")) == "flinch":
			flinched = true
	if not flinched: return "F156 defender did not flinch from ability #1"
	var p1: Object = b.sides[1].active_battler()
	if int(p1.get("status")) <= 0: return "F156 move #161 status did not apply"
	return ""


func run_test() -> bool:
	var all_ok := true
	for pair in [
		["ability_meta_schema", Callable(self, "_case_ability_meta_schema")],
		["ab4_draws_crit_roll_and_blocks_crit", Callable(self, "_case_ab4_draws_crit_roll_and_blocks_crit")],
		["ab109_ignores_foe_boosts_keeps_own", Callable(self, "_case_ab109_ignores_foe_boosts_keeps_own")],
		["ignoring_ability_flags", Callable(self, "_case_ignoring_ability_flags")],
		["skill_swap_37_and_26", Callable(self, "_case_skill_swap_37_and_26")],
		["start_order_tied_leads_zero_rolls", Callable(self, "_case_start_order_tied_leads_zero_rolls")],
		["ab46_spends_2_pp", Callable(self, "_case_ab46_spends_2_pp")],
		["ab212_poisons_steel_type", Callable(self, "_case_ab212_poisons_steel_type")],
		["ab48_sleep_counts_down_twice", Callable(self, "_case_ab48_sleep_counts_down_twice")],
		["forme_change_permanent_and_ab211_max_hp", Callable(self, "_case_forme_change_permanent_and_ab211_max_hp")],
		["sp774_core_form_read_from_pack", Callable(self, "_case_sp774_core_form_read_from_pack")],
		["suppressing_weather_ab76", Callable(self, "_case_suppressing_weather_ab76")],
		["ab1_flinch_no_move_secondary_inherit_f156", Callable(self, "_case_ab1_flinch_no_move_secondary_inherit_f156")],
	]:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_abilities_test [%s]: %s" % [pair[0], err])
			all_ok = false
	return all_ok
