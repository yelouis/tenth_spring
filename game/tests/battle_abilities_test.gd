extends Node

# Unit tests for Slice 7 ability machinery & abilities (Item 111), verified on
# pokemon-showdown@0.11.11 (sim/pokemon.ts:560-639,864-883,1915-1968;
# sim/battle.ts:1311-1342; sim/battle-actions.ts:1585-1650;
# data/abilities.ts:345,1876,2301,5206; data/mods/gen8/abilities.ts:482,1203).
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
		89: return {"id": 89, "effect_type": "Move", "type": "ground", "damage_class": "physical", "power": 100, "accuracy": 100, "pp": 10, "priority": 0, "target": "allAdjacent", "flags": ["protect", "mirror", "nonsky"], "meta": {"crit_rate": 0}}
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


func run_test() -> bool:
	var all_ok := true
	for pair in [
		["ability_meta_schema", Callable(self, "_case_ability_meta_schema")],
		["ab4_draws_crit_roll_and_blocks_crit", Callable(self, "_case_ab4_draws_crit_roll_and_blocks_crit")],
		["ab109_ignores_foe_boosts_keeps_own", Callable(self, "_case_ab109_ignores_foe_boosts_keeps_own")],
		["ignoring_ability_flags", Callable(self, "_case_ignoring_ability_flags")],
		["skill_swap_37_and_26", Callable(self, "_case_skill_swap_37_and_26")],
	]:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_abilities_test [%s]: %s" % [pair[0], err])
			all_ok = false
	return all_ok
