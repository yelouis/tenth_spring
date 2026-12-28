extends Node

# phase8_battle_pillars_test.gd — Fog-Swollen Boss Mechanics, Warden Trial Modifiers & Park +5 Scaling (Item 251a)
# Contracts: docs/design_long_game.md §4.2, §4.5; docs/design_story_and_world.md §4; Decision 88.

const PokemonRef := preload("res://creatures/pokemon.gd")
const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const BattleEngineRef := preload("res://battle/battle_engine.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")
const DamageRef := preload("res://battle/damage.gd")
const LevelRuleRef := preload("res://encounters/level_rule.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const EMPTY_CACHE_DIR := "user://__item251a_empty_cache__"


func _synth_species(dex: int) -> Dictionary:
	match dex:
		212:
			return {
				"dex": 212, "pokemon_id": 212,
				"base_stats": {"hp": 70, "atk": 130, "def": 100, "spa": 55, "spd": 80, "spe": 65},
				"types": ["bug", "steel"], "abilities": [101], "catch_rate": 25,
				"weight_hg": 1180, "base_exp": 175, "growth_rate_id": 2, "gender_rate": 4, "base_happiness": 70,
				"mega_forms": [{
					"pokemon_id": 10046, "form": "mega",
					"base_stats": {"hp": 70, "atk": 150, "def": 140, "spa": 65, "spd": 100, "spe": 75},
					"types": ["bug", "steel"], "ability_id": 101,
				}],
			}
		10046:
			return {
				"dex": 212, "species_dex": 212, "pokemon_id": 10046, "form": "mega",
				"base_stats": {"hp": 70, "atk": 150, "def": 140, "spa": 65, "spd": 100, "spe": 75},
				"types": ["bug", "steel"], "abilities": [101], "ability_id": 101,
				"weight_hg": 1250, "base_exp": 175, "growth_rate_id": 2, "gender_rate": 4, "base_happiness": 70,
			}
		477:
			return {
				"dex": 477, "pokemon_id": 477,
				"base_stats": {"hp": 150, "atk": 90, "def": 135, "spa": 65, "spd": 135, "spe": 45},
				"types": ["ghost"], "abilities": [46], "catch_rate": 45,
				"weight_hg": 1066, "base_exp": 236, "growth_rate_id": 3, "gender_rate": 4, "base_happiness": 35,
			}
		_:
			return {
				"dex": dex, "pokemon_id": dex,
				"base_stats": {"hp": 140, "atk": 90, "def": 100, "spa": 90, "spd": 100, "spe": 95},
				"types": ["normal"], "abilities": [35], "catch_rate": 45,
				"weight_hg": 300, "base_exp": 120, "growth_rate_id": 2, "gender_rate": 4, "base_happiness": 70,
			}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		45: return {"id": 45, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 40, "priority": 0, "target": "normal", "boosts": {"atk": -1}, "flags": ["protect", "reflectable", "mirror", "sound"], "meta": {"crit_rate": 0}}
		92: return {"id": 92, "effect_type": "Move", "type": "poison", "damage_class": "status", "power": 0, "accuracy": 90, "pp": 10, "priority": 0, "target": "normal", "status": StatsRef.STATUS_TOX, "flags": ["protect", "reflectable", "mirror"], "meta": {"crit_rate": 0}}
		242: return {"id": 242, "effect_type": "Move", "type": "dark", "damage_class": "physical", "power": 25, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		399: return {"id": 399, "effect_type": "Move", "type": "dark", "damage_class": "special", "power": 110, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		418: return {"id": 418, "effect_type": "Move", "type": "steel", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 30, "priority": 1, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		105: return {"id": 105, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "heal": [1, 2], "flags": ["snatch", "heal"], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}


func _make_mon(uid: String, dex: int, lv: int, moves: Array[int], item_id: int = 0) -> Object:
	var rng := RandomNumberGenerator.new()
	rng.seed = 25100 + dex + lv
	return PokemonRef.generate_wild(dex, lv, rng, {
		"uid": uid,
		"species_data": _synth_species(dex),
		"move_lookup": Callable(self, "_synth_move"),
		"moves": moves,
		"nature": 0,
		"guaranteed_31_ivs": 6,
		"held_item_id": item_id,
		"cache_dir": EMPTY_CACHE_DIR,
	})


func _make_engine(rng: RefCounted = null) -> RefCounted:
	var r: RefCounted = rng if rng != null else BattleRandomRef.create_policy({
		"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "all_chances": "never", "secondary": 99,
	})
	return BattleEngineRef.new(r, EMPTY_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _case_a_swollen_aura_and_veil_blocks() -> String:
	var p := _make_mon("p_a", 25, 60, [92, 45, 242, 399])
	var boss := _make_mon("boss_a", 477, 60, [33])
	var eng := _make_engine()
	var st: Dictionary = eng.call("start_wild_battle", [p], boss, {"field_effects_enabled": 0}, {
		"fog_swollen": true,
		"swollen_aura_stats": ["def", "spd"],
		"seed": 25101,
	})
	if not bool(st.get("ok", false)):
		return "(a): start failed: %s" % str(st)
	var b: Object = eng.get("battle")
	var foe: Object = b.get("sides")[1].call("active_battler")
	if not bool(foe.get("fog_swollen")) or not bool(foe.get("swollen_veil_active")):
		return "(a): foe missing fog_swollen/swollen_veil_active flags"
	var boosts: Dictionary = foe.get("boosts") as Dictionary
	if int(boosts.get("def", 0)) != 1 or int(boosts.get("spd", 0)) != 1:
		return "(a): aura did not grant +1 def/+1 spd, got %s" % str(boosts)
	var snap: Dictionary = st.get("snapshot", {}) as Dictionary
	var ecard: Dictionary = snap.get("enemy", {}) as Dictionary
	if not bool(ecard.get("fog_swollen", false)) or not bool(ecard.get("swollen_veil_active", false)):
		return "(a): UI snapshot enemy card missing fog_swollen/swollen_veil_active"

	# Veil blocks status move #92
	var r_tox: Dictionary = eng.call("submit_player_choice", "move 1")
	if int(foe.get("status")) != StatsRef.STATUS_NONE:
		return "(a): veil failed to block status #92"
	var saw_block_st := false
	for ev in (r_tox.get("events", []) as Array):
		if ev is Dictionary and str((ev as Dictionary).get("k", "")) == "swollen_veil_block":
			saw_block_st = true
	if not saw_block_st:
		return "(a): missing swollen_veil_block event on status"

	# Veil blocks stat-drop move #45
	var pre_atk := int((foe.get("boosts") as Dictionary).get("atk", 0))
	var r_grw: Dictionary = eng.call("submit_player_choice", "move 2")
	if int((foe.get("boosts") as Dictionary).get("atk", 0)) != pre_atk:
		return "(a): veil failed to block stat drop #45"
	var saw_block_ub := false
	for ev in (r_grw.get("events", []) as Array):
		if ev is Dictionary and str((ev as Dictionary).get("k", "")) == "swollen_veil_block":
			saw_block_ub = true
	if not saw_block_ub:
		return "(a): missing swollen_veil_block event on unboost"
	return ""


func _case_b_swollen_veil_break_3_se_or_half_hp() -> String:
	# Path 1: 3 weak super-effective hits break veil while HP > 50%
	var p1 := _make_mon("p_b1", 25, 60, [242, 92])
	var boss1 := _make_mon("boss_b1", 477, 60, [105])
	var eng1 := _make_engine()
	eng1.call("start_wild_battle", [p1], boss1, {"field_effects_enabled": 0}, {"fog_swollen": true, "seed": 25102})
	var foe1: Object = eng1.get("battle").get("sides")[1].call("active_battler")
	eng1.call("submit_player_choice", "move 1")
	eng1.call("submit_player_choice", "move 1")
	if not bool(foe1.get("swollen_veil_active")) or int(foe1.get("swollen_veil_se_hits")) != 2:
		return "(b1): veil should remain active at 2 SE hits: active=%s hits=%s hp=%d/%d" % [str(foe1.get("swollen_veil_active")), str(foe1.get("swollen_veil_se_hits")), int(foe1.get("hp")), int(foe1.get("max_hp"))]
	var r3: Dictionary = eng1.call("submit_player_choice", "move 1")
	if bool(foe1.get("swollen_veil_active")):
		return "(b1): veil did not break on 3rd SE hit"
	var saw_break := false
	for ev in (r3.get("events", []) as Array):
		if ev is Dictionary and str((ev as Dictionary).get("k", "")) == "swollen_veil_break":
			saw_break = true
	if not saw_break:
		return "(b1): missing swollen_veil_break event on 3rd SE hit"
	# Status now lands after veil breaks
	eng1.call("submit_player_choice", "move 2")
	if int(foe1.get("status")) != StatsRef.STATUS_TOX:
		return "(b1): status #92 failed after veil broke"

	# Path 2: Dropping to <= 50% HP breaks veil immediately
	var p2 := _make_mon("p_b2", 25, 60, [399, 92])
	var boss2 := _make_mon("boss_b2", 477, 60, [105])
	var eng2 := _make_engine()
	eng2.call("start_wild_battle", [p2], boss2, {"field_effects_enabled": 0}, {"fog_swollen": true, "seed": 25103})
	var foe2: Object = eng2.get("battle").get("sides")[1].call("active_battler")
	foe2.set("hp", (int(foe2.get("max_hp")) / 2) + 5)
	var r_drop: Dictionary = eng2.call("submit_player_choice", "move 1")
	if bool(foe2.get("swollen_veil_active")):
		return "(b2): veil did not break when HP dropped below half (%d/%d)" % [int(foe2.get("hp")), int(foe2.get("max_hp"))]
	var saw_break2 := false
	for ev in (r_drop.get("events", []) as Array):
		if ev is Dictionary and str((ev as Dictionary).get("k", "")) == "swollen_veil_break":
			saw_break2 = true
	if not saw_break2:
		return "(b2): missing swollen_veil_break event on half-HP drop"
	return ""


func _case_c_swollen_double_action_below_half() -> String:
	var p := _make_mon("p_c", 25, 60, [33])
	var boss := _make_mon("boss_c", 477, 60, [418])
	var eng := _make_engine()
	eng.call("start_wild_battle", [p], boss, {"field_effects_enabled": 0}, {"fog_swollen": true, "seed": 25104})
	var foe: Object = eng.get("battle").get("sides")[1].call("active_battler")

	# Above 50% HP -> only 1 boss move event
	var t1: Dictionary = eng.call("submit_player_choice", "move 1")
	var boss_moves_t1 := 0
	for ev in (t1.get("events", []) as Array):
		if ev is Dictionary and str((ev as Dictionary).get("k", "")) == "move" and int((ev as Dictionary).get("side", -1)) == 1:
			boss_moves_t1 += 1
	if boss_moves_t1 != 1:
		return "(c): above half HP expected 1 boss move, got %d" % boss_moves_t1

	# Below 50% HP -> 2 boss move events + swollen_extra_action event in a single turn
	var p_act: Object = eng.get("battle").get("sides")[0].call("active_battler")
	p_act.set("hp", int(p_act.get("max_hp")))
	foe.set("hp", int(foe.get("max_hp")) / 3)
	var t2: Dictionary = eng.call("submit_player_choice", "move 1")
	var boss_moves_t2 := 0
	var extra_evs := 0
	for ev in (t2.get("events", []) as Array):
		if ev is Dictionary:
			var k := str((ev as Dictionary).get("k", ""))
			if k == "move" and int((ev as Dictionary).get("side", -1)) == 1:
				boss_moves_t2 += 1
			elif k == "swollen_extra_action":
				extra_evs += 1
	if boss_moves_t2 != 2 or extra_evs != 1:
		return "(c): below half HP expected 2 boss moves + 1 swollen_extra_action, got moves=%d extra=%d" % [boss_moves_t2, extra_evs]

	# Regression: KO on swollen extra action forces switch WITHOUT skipping Residual weather damage
	var pk1 := _make_mon("p_c1", 25, 60, [45])
	var pk2 := _make_mon("p_c2", 25, 60, [45])
	var boss_k := _make_mon("boss_ck", 477, 60, [418])
	var eng_k := _make_engine()
	eng_k.call("start_wild_battle", [pk1, pk2], boss_k, {"field_effects_enabled": 0}, {
		"fog_swollen": true,
		"permanent_weather": FieldStateRef.WEATHER_SAND,
		"seed": 25105,
	})
	var bk: Object = eng_k.get("battle")
	var fk: Object = bk.get("sides")[1].call("active_battler")
	var pa1: Object = bk.get("sides")[0].call("active_battler")
	# Set boss below half HP and player lead HP so 1st boss move survives and 2nd (extra) move KOs lead
	fk.set("hp", int(fk.get("max_hp")) / 3)
	pa1.set("hp", 35)
	var rk1: Dictionary = eng_k.call("submit_player_choice", "move 1")
	if str(bk.get("request_state")) != "switch":
		return "(c2): expected forced switch after swollen extra action KO, state=%s hp1=%d" % [str(bk.get("request_state")), int(pa1.get("hp"))]
	var fk_hp_before_sw := int(fk.get("hp"))
	var rk2: Dictionary = eng_k.call("submit_player_choice", "switch 2")
	var fk_hp_after_sw := int(fk.get("hp"))
	if fk_hp_after_sw >= fk_hp_before_sw:
		return "(c2): Residual skipped after swollen extra-action forced switch (boss hp %d -> %d, events=%s)" % [fk_hp_before_sw, fk_hp_after_sw, str(rk2.get("events", []))]
	return ""


func _case_d_warden_trial_modifiers_and_enemy_mega() -> String:
	# 1. Rationing medicine_cap_override=2 on standard (otherwise -1 unlimited)
	var p1 := _make_mon("p_d1", 25, 60, [33])
	p1.set("current_hp", 40)
	var e1 := _make_mon("e_d1", 477, 60, [33])
	var eng1 := _make_engine()
	eng1.call("start_trainer_battle", [p1], [e1], {"difficulty": "standard", "field_effects_enabled": 0}, {
		"medicine_cap_override": 2,
		"bag_items": {17: 5},
		"seed": 25110,
	})
	if int(eng1.get("battle").get("medicine_cap")) != 2:
		return "(d1): medicine_cap_override=2 yielded %s" % str(eng1.get("battle").get("medicine_cap"))
	eng1.call("submit_player_choice", "bag 17 1")
	eng1.call("submit_player_choice", "bag 17 1")
	var chk3: Dictionary = BagActionsRef.can_use_item(eng1.get("battle"), 0, 17, 0)
	if bool(chk3.get("ok", true)):
		return "(d1): 3rd medicine allowed under medicine_cap_override=2"

	# 2. No-bag-items medicine_cap_override=0
	var eng0 := _make_engine()
	eng0.call("start_trainer_battle", [p1], [e1], {"difficulty": "standard", "field_effects_enabled": 0}, {
		"medicine_cap_override": 0,
		"bag_items": {17: 5},
		"seed": 25111,
	})
	var chk0: Dictionary = BagActionsRef.can_use_item(eng0.get("battle"), 0, 17, 0)
	if bool(chk0.get("ok", true)):
		return "(d2): medicine allowed under medicine_cap_override=0"

	# 3. Permanent weather persists beyond 5 turns (Sun=2)
	var p3 := _make_mon("p_d3", 25, 60, [105])
	var e3 := _make_mon("e_d3", 477, 60, [105])
	var eng3 := _make_engine()
	eng3.call("start_trainer_battle", [p3], [e3], {"difficulty": "standard", "field_effects_enabled": 0}, {
		"permanent_weather": FieldStateRef.WEATHER_SUN,
		"seed": 25112,
	})
	for _t in range(7):
		eng3.call("submit_player_choice", "move 1")
	if int(eng3.get("battle").get("field").get("weather_id")) != FieldStateRef.WEATHER_SUN:
		return "(d3): permanent sun expired after 7 turns"

	# 4. Fog Bank lowers 100%-accuracy move to 60%
	var b_fog := BattleStateRef.new(
		BattleRandomRef.create_seeded(25113),
		EMPTY_CACHE_DIR,
		Callable(self, "_synth_species"),
		Callable(self, "_synth_move")
	)
	b_fog.call("setup_trainer_from_party", [_make_mon("p_f", 25, 60, [33])], [_make_mon("e_f", 477, 60, [33])], {"field_effects_enabled": 0}, {"fog_bank": true})
	var atk_f: Object = b_fog.get("sides")[0].call("active_battler")
	var def_f: Object = b_fog.get("sides")[1].call("active_battler")
	var hits := 0
	var trials := 400
	var mv33 := _synth_move(33)
	for _i in range(trials):
		if DamageRef.hit_step_accuracy(b_fog, atk_f, def_f, mv33):
			hits += 1
	if hits < 200 or hits > 280:
		return "(d4): fog_bank 100-acc hit rate %d/%d outside [200..280] (~60 pct)" % [hits, trials]

	# 5. Opponent Mega Evolution (enemy_mega_allowed=true with Mega Stone item 709 for #212 -> #10046)
	var mega_ace := _make_mon("e_mega", 212, 75, [418], 709)
	var p_m := _make_mon("p_m", 25, 75, [33])
	var eng_m := _make_engine()
	eng_m.call("start_trainer_battle", [p_m], [mega_ace], {"difficulty": "standard", "field_effects_enabled": 0}, {
		"enemy_mega_allowed": true,
		"seed": 25114,
	})
	var r_m: Dictionary = eng_m.call("submit_player_choice", "move 1")
	var e_act: Object = eng_m.get("battle").get("sides")[1].call("active_battler")
	if int(e_act.get("pokemon_id")) != 10046:
		return "(d5): opponent ace did not Mega Evolve to #10046 (got %d, choice=%s)" % [int(e_act.get("pokemon_id")), str(r_m.get("opponent_choice", ""))]
	return ""


func _case_e_park_level_bonus() -> String:
	if LevelRuleRef.park_level_bonus() != 5:
		return "(e): park_level_bonus expected 5, got %d" % LevelRuleRef.park_level_bonus()
	if not LevelRuleRef.is_park_place("site:yellowstone") or LevelRuleRef.is_park_place("city:new-york"):
		return "(e): is_park_place classification failed"
	if LevelRuleRef.trainer_level(50, 0, false) != 46 or LevelRuleRef.trainer_level(50, 0, true) != 51:
		return "(e): trainer_level park bonus mismatch: city=%d park=%d" % [LevelRuleRef.trainer_level(50, 0, false), LevelRuleRef.trainer_level(50, 0, true)]
	if LevelRuleRef.trainer_level(98, 4, true) != 100:
		return "(e): park trainer_level exceeded 100"
	var wb_city := LevelRuleRef.wild_band(46, false, "day", 0, false)
	var wb_park := LevelRuleRef.wild_band(46, false, "day", 0, true)
	if wb_city != Vector2i(36, 46) or wb_park != Vector2i(41, 51):
		return "(e): wild_band mismatch city=%s park=%s" % [str(wb_city), str(wb_park)]
	var ctx_park := LevelRuleRef.resolve_ctx_wild_band({"trainer_level": 46, "place_id": "site:yellowstone"}, false, "day", 0, "phase8_test")
	var ctx_city := LevelRuleRef.resolve_ctx_wild_band({"trainer_level": 46, "place_id": "city:new-york"}, false, "day", 0, "phase8_test")
	if ctx_park != Vector2i(41, 51) or ctx_city != Vector2i(36, 46):
		return "(e): resolve_ctx_wild_band place_id mismatch park=%s city=%s" % [str(ctx_park), str(ctx_city)]
	return ""


func _case_f_baseline_unchanged() -> String:
	var p := _make_mon("p_f0", 25, 60, [92])
	var w := _make_mon("w_f0", 477, 60, [33])
	var eng := _make_engine()
	eng.call("start_wild_battle", [p], w, {"field_effects_enabled": 0}, {"seed": 25120})
	var foe: Object = eng.get("battle").get("sides")[1].call("active_battler")
	if bool(foe.get("fog_swollen")) or bool(foe.get("swollen_veil_active")) or bool(eng.get("battle").get("fog_bank_active")):
		return "(f): baseline wild battle unexpectedly gained swollen/fog flags"
	eng.call("submit_player_choice", "move 1")
	if int(foe.get("status")) != StatsRef.STATUS_TOX:
		return "(f): baseline status #92 blocked on non-swollen foe"
	return ""


func run_test() -> bool:
	var cases: Array[Array] = [
		["a_swollen_aura_and_veil_blocks", Callable(self, "_case_a_swollen_aura_and_veil_blocks")],
		["b_swollen_veil_break_3_se_or_half_hp", Callable(self, "_case_b_swollen_veil_break_3_se_or_half_hp")],
		["c_swollen_double_action_below_half", Callable(self, "_case_c_swollen_double_action_below_half")],
		["d_warden_trial_modifiers_and_enemy_mega", Callable(self, "_case_d_warden_trial_modifiers_and_enemy_mega")],
		["e_park_level_bonus", Callable(self, "_case_e_park_level_bonus")],
		["f_baseline_unchanged", Callable(self, "_case_f_baseline_unchanged")],
	]
	var status: Array[String] = []
	var failed := false
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if not err.is_empty():
			push_error("FAIL [phase8_battle_pillars_test]: %s" % err)
			failed = true
			break
		status.append("%s=PASS" % str(pair[0]))
	if failed:
		return false
	print("[PHASE8 BATTLE PILLARS TEST OK] %s" % " ".join(status))
	return true
