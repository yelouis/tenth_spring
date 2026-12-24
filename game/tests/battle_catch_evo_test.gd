extends Node

# Unit & Pack Verification Tests for Slice 12 (Item 118a + F131):
# PokemonInstance, Gen 8 catching (26 balls, 6 CC bands, 3 vectors), Bag actions (order 20),
# wild-battle rules (order 10 run, phazing, #100, #237, wild theft), F131 (#251 post-Mega set.species),
# Growth (EXP/EVs/6 curves), Evolution (Decision 85 priority/consumption, 99-row audit, 415/415, all kept rules),
# and Decision 83 conveniences (TMs, relearner, 21 mints, repel service, PlayerWalker.auto_run).
# CI-safe: synthetic suites run everywhere; pack suites run when AssetDB.is_data_ready().

const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const ActionQueueRef := preload("res://battle/action_queue.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const PlayerWalkerRef := preload("res://world/player_walker.gd")

const MINT_MAP: Dictionary = {1289: 1, 1290: 3, 1291: 4, 1292: 2, 1293: 5, 1294: 8, 1295: 9, 1296: 7, 1297: 15, 1298: 16, 1299: 19, 1300: 17, 1301: 20, 1302: 21, 1303: 23, 1304: 22, 1305: 10, 1306: 11, 1307: 13, 1308: 14, 1309: 12}
const GEN8_BALLS: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 449, 450, 451, 452, 453, 454, 455, 457, 617, 887]

var _sp_ovr: Dictionary = {}

func _load_scr(path: String) -> GDScript:
	if not ResourceLoader.exists(path): return null
	var r: Variant = load(path)
	return r as GDScript if r is GDScript else null

func _synth_sp(dex: int) -> Dictionary:
	var c: Dictionary = _sp_ovr.get(dex, {})
	var b := {"hp": int(c.get("hp", 100)), "atk": int(c.get("atk", 100)), "def": int(c.get("def", 100)), "spa": int(c.get("spa", 100)), "spd": int(c.get("spd", 100)), "spe": int(c.get("spe", 100))}
	var out := {"dex": int(c.get("dex", dex)), "base_stats": b, "types": c.get("types", ["normal"]), "abilities": c.get("abilities", [35]), "catch_rate": int(c.get("catch_rate", 45)), "weight_hg": int(c.get("weight_hg", 500)), "base_exp": int(c.get("base_exp", 62)), "growth_rate_id": int(c.get("growth_rate_id", 2)), "gender_rate": int(c.get("gender_rate", 4)), "base_happiness": int(c.get("base_happiness", 50)), "ev_yield": c.get("ev_yield", {"spa": 1})}
	if c.has("mega_forms"): out["mega_forms"] = c["mega_forms"]
	return out

func _synth_mv(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		46: return {"id": 46, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": -6, "target": "normal", "flags": ["sound", "authentic", "reflectable"], "force_switch": true, "meta": {"crit_rate": 0}}
		100: return {"id": 100, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": -6, "target": "self", "flags": [], "self_switch": true, "meta": {"crit_rate": 0}}
		168: return {"id": 168, "effect_type": "Move", "type": "dark", "damage_class": "physical", "power": 60, "accuracy": 100, "pp": 25, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		251: return {"id": 251, "effect_type": "Move", "type": "dark", "damage_class": "physical", "power": 0, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		525: return {"id": 525, "effect_type": "Move", "type": "dragon", "damage_class": "physical", "power": 60, "accuracy": 90, "pp": 10, "priority": -6, "target": "normal", "flags": ["contact", "protect"], "force_switch": true, "meta": {"crit_rate": 0}}
		585: return {"id": 585, "effect_type": "Move", "type": "fairy", "damage_class": "special", "power": 95, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		620: return {"id": 620, "effect_type": "Move", "type": "flying", "damage_class": "physical", "power": 120, "accuracy": 100, "pp": 5, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}

func _make_battle(rng: RefCounted = null) -> RefCounted:
	var r: RefCounted = rng if rng != null else BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0, "confusion_turns": 3, "confusion_self_hit": "never"})
	return BattleStateRef.new(r, AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))

func _mv_arr(mid: int) -> Array[Dictionary]:
	var a: Array[Dictionary] = [{"move_id": mid, "pp": 15, "pp_max": 15}]; return a

func _case_pokemon_instance() -> String:
	var P := _load_scr("res://creatures/pokemon.gd")
	if P == null: return "missing res://creatures/pokemon.gd"
	var rng := RandomNumberGenerator.new(); rng.seed = 11801
	var sp := {"dex": 876, "base_stats": {"hp": 70, "atk": 55, "def": 65, "spa": 95, "spd": 105, "spe": 85}, "types": ["psychic", "normal"], "abilities": [20, 28], "growth_rate_id": 3, "gender_rate": 8, "base_happiness": 140}
	var ls := [{"level": 1, "move_id": 33}, {"level": 5, "move_id": 46}, {"level": 10, "move_id": 100}, {"level": 15, "move_id": 168}, {"level": 20, "move_id": 585}, {"level": 25, "move_id": 525}]
	var p: Object = P.call("generate_wild", 876, 20, rng, {"species_data": sp, "learnset": ls, "move_lookup": Callable(self, "_synth_mv"), "caught_category": "cemetery", "caught_game_day": 3})
	var mvs: Array = p.get("moves")
	if int(p.get("dex")) != 876 or int(p.get("level")) != 20 or int(p.get("stamina")) != 100 or int(p.get("friendship")) != 140 or int(p.get("mint_nature")) != -1 or int(p.get("gender")) != 2 or str(p.call("effective_form")) != "female" or mvs.size() != 4 or int((mvs[0] as Dictionary)["move_id"]) != 46 or int((mvs[3] as Dictionary)["move_id"]) != 585: return "field/learnset mismatch"
	for v in (p.get("ivs") as Array):
		if int(v) < 0 or int(v) > 31: return "iv out of range"
	if not [20, 28].has(int(p.get("ability_id"))) or not [0, 1].has(int(p.get("ability_slot"))) or not [0, 1].has(int(p.get("personality_bit"))): return "ability/personality invalid"
	(mvs[0] as Dictionary)["pp"] = 999; p.set("status", 2); p.set("sleep_turns", 2); p.set("recoil_damage_taken", 120); p.call("increment_used_move_count", 839, 5)
	var spec: Dictionary = p.call("to_battle_spec", Callable(self, "_synth_mv")); var sm0: Dictionary = (spec["moves"] as Array)[0]; var umc: Dictionary = spec.get("used_move_counts", {}); p.call("reset_recoil_on_faint")
	if int(p.call("get_used_move_count", 839)) != 5 or int(p.get("recoil_damage_taken")) != 0 or int(spec["gender"]) != 2 or int(spec["status"]) != 2 or int(sm0["pp"]) != int(sm0["pp_max"]) or int(spec.get("recoil_damage_taken", -1)) != 120 or int(umc.get(839, 0)) != 5: return "to_battle_spec mismatch"
	var rt: Object = P.call("from_dict", p.call("to_dict"))
	return "" if (int(rt.get("dex")) == 876 and int(rt.call("get_used_move_count", 839)) == 5 and int(rt.get("gender")) == 2) else "dict roundtrip failed"

func _case_catch_vectors_and_balls() -> String:
	var C := _load_scr("res://battle/catch.gd")
	if C == null: return "missing res://battle/catch.gd"
	for bid in GEN8_BALLS:
		if not bool(C.call("is_ball_item", bid)): return "Gen 8 ball %d missing" % bid
	if bool(C.call("is_ball_item", 456)) or bool(C.call("is_ball_item", 17)): return "invalid ball accepted"
	for vec in [[{"ball_id": 13, "wild_dex": 487, "wild_level": 50, "max_hp": 225, "cur_hp": 1, "catch_rate": 3, "wild_status": 2, "dex_caught": 650, "is_night": true}, 91885, 22, 41547, 9], [{"ball_id": 4, "wild_dex": 92, "wild_level": 5, "max_hp": 18, "cur_hp": 18, "catch_rate": 190, "wild_status": 0, "dex_caught": 10}, 648532, 158, 59934, 0], [{"ball_id": 4, "wild_dex": 92, "wild_level": 20, "max_hp": 50, "cur_hp": 50, "catch_rate": 190, "wild_status": 0, "dex_caught": 200}, 259413, 63, 50473, 10]]:
		var r: Dictionary = C.call("compute", vec[0])
		if int(r["a"]) != int(vec[1]) or int(r["x_int"]) != int(vec[2]) or int(r["b"]) != int(vec[3]) or int(r["cc_threshold"]) != int(vec[4]): return "catch vector mismatch: %s" % str(r)
	for ch in [[2, {}, 8192], [3, {}, 6144], [4, {}, 4096], [5, {}, 4096], [11, {}, 4096], [12, {}, 4096], [14, {}, 4096], [16, {}, 4096], [454, {}, 4096], [457, {}, 4096], [6, {"wild_types": ["water"]}, 14336], [6, {"wild_types": ["bug"]}, 14336], [6, {"wild_types": ["fire"]}, 4096], [7, {}, 4096], [7, {"is_water_encounter": true}, 14336], [8, {"wild_level": 1}, 16384], [8, {"wild_level": 29}, 4915], [8, {"wild_level": 30}, 4096], [9, {"species_already_caught": true}, 14336], [9, {"species_already_caught": false}, 4096], [10, {"turn": 1}, 4096], [10, {"turn": 2}, 5325], [10, {"turn": 11}, 16384], [13, {"is_night": true}, 12288], [13, {"is_haunted_interior": true}, 12288], [13, {"is_dark_place": true}, 12288], [13, {"is_dark_place": false}, 4096], [13, {"is_night": false}, 4096], [15, {"turn": 1}, 20480], [15, {"turn": 2}, 4096], [449, {}, 4096], [449, {"is_fishing": true}, 16384], [450, {"player_level": 40, "wild_level": 10}, 32768], [450, {"player_level": 20, "wild_level": 10}, 16384], [450, {"player_level": 11, "wild_level": 10}, 8192], [450, {"player_level": 10, "wild_level": 10}, 4096], [451, {"wild_dex": 35}, 16384], [451, {"wild_dex": 92}, 4096], [453, {"wild_base_spe": 100}, 16384], [453, {"wild_base_spe": 99}, 4096], [455, {"player_dex": 92, "wild_dex": 92, "player_gender": 1, "wild_gender": 2}, 32768], [455, {"player_dex": 92, "wild_dex": 92, "player_gender": 1, "wild_gender": 1}, 4096], [617, {"wild_status": 2}, 16384], [617, {"wild_status": 0, "wild_ability_id": 213}, 16384], [617, {"wild_status": 0}, 4096], [887, {"wild_dex": 793}, 20480], [887, {"wild_dex": 92}, 410], [2, {"wild_dex": 793}, 410]]:
		if int((C.call("ball_modifiers", int(ch[0]), ch[1]) as Dictionary)["mult_4096"]) != int(ch[2]): return "ball %d mult mismatch" % int(ch[0])
	if not bool((C.call("ball_modifiers", 1, {"wild_dex": 793}) as Dictionary)["guaranteed"]): return "ball 1 guaranteed failed"
	for hw in [[500, -20], [1500, 0], [2500, 20], [3500, 30]]:
		if int((C.call("ball_modifiers", 452, {"wild_weight_hg": int(hw[0])}) as Dictionary)["catch_rate_delta"]) != int(hw[1]): return "ball 452 delta mismatch"
	for band in [[0, 0], [30, 0], [31, 1], [150, 1], [151, 2], [300, 2], [301, 3], [450, 3], [451, 4], [600, 4], [601, 5]]:
		if int(C.call("get_crit_dex_mult_x2", int(band[0]))) != int(band[1]): return "CC band %d mismatch" % int(band[0])
	var p3 := {"ball_id": 4, "wild_dex": 92, "wild_level": 20, "max_hp": 50, "cur_hp": 50, "catch_rate": 190, "wild_status": 0, "dex_caught": 200}
	var res_ok: Dictionary = C.call("attempt_catch", p3, BattleRandomRef.create_sequence([{"d": "crit_capture", "v": 200}, {"d": "catch_shake", "v": 100}, {"d": "catch_shake", "v": 100}, {"d": "catch_shake", "v": 100}, {"d": "catch_shake", "v": 100}]))
	var res_cc: Dictionary = C.call("attempt_catch", p3, BattleRandomRef.create_sequence([{"d": "crit_capture", "v": 0}, {"d": "catch_shake", "v": 100}]))
	var r_m := BattleRandomRef.create_sequence([]); var res_m: Dictionary = C.call("attempt_catch", {"ball_id": 1, "wild_dex": 487, "wild_level": 50, "max_hp": 225, "cur_hp": 225, "catch_rate": 3}, r_m)
	return "" if (bool(res_ok["caught"]) and not bool(res_ok["is_crit"]) and int(res_ok["shakes"]) == 4 and bool(res_cc["caught"]) and bool(res_cc["is_crit"]) and int(res_cc["shakes"]) == 1 and bool(res_m["caught"]) and r_m.unforced_draws.is_empty()) else "attempt_catch mismatch"

func _case_bag_actions() -> String:
	var BA := _load_scr("res://battle/bag_actions.gd")
	if BA == null: return "missing res://battle/bag_actions.gd"
	if int(ActionQueueRef.ORDERS.get("run", 0)) != 10 or int(ActionQueueRef.ORDERS.get("bag", 0)) != 20 or int(ActionQueueRef.ORDERS.get("ball", 0)) != 20: return "ActionQueue orders mismatch"
	_sp_ovr = {9001: {"hp": 200, "types": ["normal"]}, 9002: {"hp": 200, "types": ["normal"]}}
	var b := _make_battle()
	if not b.has_method("can_run"): return "BattleState missing wild methods"
	b.set("is_wild", true); b.setup_sides([{"dex": 9001, "level": 50, "moves": [33, 46]}, {"dex": 9001, "level": 50, "moves": [33]}], [{"dex": 9002, "level": 50, "moves": [33]}])
	var p0: Object = b.sides[0].active_battler(); var p1: Object = b.sides[0].pokemon[1]; p0.set("hp", 10)
	for step in [[17, 30], [26, 90], [25, 210], [24, int(p0.get("max_hp"))]]:
		BA.call("execute_item", b, 0, int(step[0]), 0)
		if int(p0.get("hp")) != int(step[1]): return "heal %d mismatch" % int(step[0])
	for st_c in [[18, 5], [19, 4], [20, 3], [21, 2], [22, 1], [27, 4]]:
		p0.set("status", int(st_c[1])); BA.call("execute_item", b, 0, int(st_c[0]), 0)
		if int(p0.get("status")) != 0: return "cure %d failed" % int(st_c[0])
	p0.set("hp", 50); p0.set("status", 1); p0.call("add_volatile", "confusion", p0); BA.call("execute_item", b, 0, 23, 0)
	if int(p0.get("hp")) != int(p0.get("max_hp")) or int(p0.get("status")) != 0 or (p0.get("volatiles") as Dictionary).has("confusion"): return "item 23 failed"
	for rv in [[28, int(p1.get("max_hp")) / 2], [29, int(p1.get("max_hp"))]]:
		p1.set("hp", 0); p1.set("fainted", true); p1.set("status", 7); b.sides[0].set("pokemon_left", 1); BA.call("execute_item", b, 0, int(rv[0]), 1)
		if bool(p1.get("fainted")) or int(p1.get("hp")) != int(rv[1]) or int(b.sides[0].get("pokemon_left")) != 2: return "revive %d failed" % int(rv[0])
	var m0: Dictionary = (p0.get("moves") as Array)[0]; var m1: Dictionary = (p0.get("moves") as Array)[1]
	m0["pp"] = 5; m1["pp"] = 2; BA.call("execute_item", b, 0, 38, 0, 0); BA.call("execute_item", b, 0, 40, 0)
	if int(m0["pp"]) != 25 or int(m1["pp"]) != 12: return "PP 38/40 failed"
	BA.call("execute_item", b, 0, 41, 0)
	if int(m0["pp"]) != int(m0["max_pp"]) or int(m1["pp"]) != int(m1["max_pp"]): return "PP 41 failed"
	for xs in [[57, "atk"], [58, "def"], [59, "spe"], [60, "accuracy"], [61, "spa"], [62, "spd"]]:
		BA.call("execute_item", b, 0, int(xs[0]), 0)
		if int((p0.get("boosts") as Dictionary)[str(xs[1])]) != 2: return "stat item %d +2 failed" % int(xs[0])
	for cap in [[3, 3], [0, 0]]:
		b.set("medicine_cap", int(cap[0])); b.set("medicine_used_count", int(cap[1]))
		if bool((BA.call("can_use_item", b, 0, 17, 0) as Dictionary)["ok"]) or not bool((BA.call("can_use_item", b, 0, 4, 0) as Dictionary)["ok"]): return "cap=%d check failed" % int(cap[0])
	b.set("is_wild", false)
	if bool((BA.call("can_use_item", b, 0, 4, 0) as Dictionary)["ok"]) or bool((BA.call("can_use_item", b, 0, 63, 0) as Dictionary)["ok"]): return "trainer must block ball/63"
	b.set("is_wild", true); b.set("medicine_cap", -1); BA.call("execute_item", b, 0, 63, 0)
	return "" if bool(b.get("ended")) else "item 63 wild flee failed"

func _case_wild_battle_rules() -> String:
	var BA := _load_scr("res://battle/bag_actions.gd")
	if BA == null: return "missing res://battle/bag_actions.gd"
	_sp_ovr = {9010: {"hp": 120, "spe": 40, "types": ["normal"]}, 9011: {"hp": 120, "spe": 80, "types": ["normal"]}}
	for tc in [[10, 50, 0, 35, 46, true], [50, 10, 1, 35, 46, false], [50, 50, 1, 35, 46, true], [10, 50, 0, 21, 46, false], [30, 50, 0, 35, 525, true]]:
		var bw := _make_battle(); bw.set("is_wild", true)
		bw.setup_sides([{"dex": 9010, "level": int(tc[0]), "ability_id": 35, "moves": [int(tc[4]), 150]}], [{"dex": 9011, "level": int(tc[1]), "ability_id": int(tc[3]), "moves": [int(tc[4]), 150]}])
		bw.make_choices("move 1" if int(tc[2]) == 0 else "move 2", "move 1" if int(tc[2]) == 1 else "move 2")
		if bool(bw.get("ended")) != bool(tc[5]): return "wild phaze %s mismatch" % str(tc)
	var bt := _make_battle(); bt.set("is_wild", true); bt.setup_sides([{"dex": 9010, "level": 30, "moves": [100]}], [{"dex": 9011, "level": 30, "ability_id": 71, "moves": [33]}]); bt.make_choices("move 1", "move 1")
	if not bool(bt.get("ended")): return "wild #100 failed while trapped"
	var br := _make_battle(BattleRandomRef.create_sequence([{"d": "escape", "v": 94}, {"d": "escape", "v": 123}])); br.set("is_wild", true)
	br.setup_sides([{"dex": 9010, "level": 50, "moves": [33]}], [{"dex": 9011, "level": 50, "moves": [33]}])
	br.sides[0].active_battler().set("stored_stats", {"atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 40}); br.sides[1].active_battler().set("stored_stats", {"atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 80})
	var e1: Dictionary = br.call("attempt_escape", 0); var e2: Dictionary = br.call("attempt_escape", 0)
	if bool(e1["escaped"]) or int(e1["f"]) != 94 or not bool(e2["escaped"]) or int(e2["f"]) != 124: return "escape F=94/124 mismatch"
	var bp := _make_battle(); bp.setup_sides([{"dex": 9010, "level": 50, "item_id": 272, "moves": [33]}], [{"dex": 9011, "level": 50, "ability_id": 23, "moves": [33]}])
	if bool((bp.call("can_run", 0) as Dictionary)["ok"]): return "run allowed in trainer battle"
	bp.set("is_wild", true)
	if bool((bp.call("can_run", 0) as Dictionary)["ok"]): return "item 272 must not bypass run trap"
	var a0: Object = bp.sides[0].active_battler(); a0.set("item_id", 205)
	if not bool((bp.call("can_run", 0) as Dictionary)["ok"]): return "item 205 must bypass run trap"
	a0.set("item_id", 0); a0.set("ability_id", 50)
	if not bool((bp.call("can_run", 0) as Dictionary)["ok"]): return "ability #50 must bypass run trap"
	a0.set("ability_id", 35); a0.call("set_type", "ghost")
	if not bool((bp.call("can_run", 0) as Dictionary)["ok"]): return "ghost type must bypass run trap"
	var bf := _make_battle(BattleRandomRef.create_sequence([{"d": "crit_capture", "v": 255}, {"d": "catch_shake", "v": 65535}, {"d": "crit_capture", "v": 255}, {"d": "catch_shake", "v": 65535}])); bf.set("is_wild", true)
	bf.setup_sides([{"dex": 9010, "level": 50, "ability_id": 237, "item_id": 0, "moves": [33]}], [{"dex": 9011, "level": 50, "moves": [33]}]); BA.call("execute_item", bf, 0, 2, 0)
	if int(bf.sides[0].active_battler().get("item_id")) != 2 or not bool(bf.get("ability_237_used")): return "#237 1st fail mismatch"
	bf.sides[0].active_battler().set("item_id", 0); BA.call("execute_item", bf, 0, 2, 0)
	if int(bf.sides[0].active_battler().get("item_id")) != 0: return "#237 fired twice"
	for is_w in [true, false]:
		var bth := _make_battle(); bth.set("is_wild", is_w); bth.setup_sides([{"dex": 9010, "level": 50, "item_id": 0, "moves": [168]}], [{"dex": 9011, "level": 50, "item_id": 211, "moves": [33]}]); bth.make_choices("move 1", "move 1")
		if int((bth.call("resolve_post_battle_items", 0, true) as Array)[0]) != (211 if is_w else 0): return "theft is_wild=%s mismatch" % str(is_w)
	return ""

func _case_f131_m251_mega() -> String:
	# F131 (Showdown data/moves.ts:1155): #251 uses pre-Mega set.species base Atk (150 -> bp 20 -> 16 dmg, hp 179), not Mega 180 (bp 23 -> 18 dmg, hp 177).
	_sp_ovr = {384: {"hp": 105, "atk": 150, "def": 90, "spa": 150, "spd": 90, "spe": 95, "types": ["dragon", "flying"], "mega_forms": [{"pokemon_id": 10079, "form": "mega", "base_stats": {"hp": 105, "atk": 180, "def": 100, "spa": 180, "spd": 100, "spe": 115}, "types": ["dragon", "flying"], "ability_id": 35, "weight_hg": 3920}]}, 10079: {"dex": 384, "hp": 105, "atk": 180, "def": 100, "spa": 180, "spd": 100, "spe": 115, "types": ["dragon", "flying"], "weight_hg": 3920}, 9010: {"hp": 120, "atk": 50, "def": 100, "spa": 50, "spd": 100, "spe": 40, "types": ["normal"]}}
	var b := _make_battle()
	b.setup_sides([{"dex": 384, "level": 50, "nature": 0, "ivs": [31, 31, 31, 31, 31, 31], "evs": [0, 0, 0, 0, 0, 0], "ability_id": 35, "moves": [620, 251]}], [{"dex": 9010, "level": 50, "nature": 0, "ivs": [31, 31, 31, 31, 31, 31], "evs": [0, 0, 0, 0, 0, 0], "ability_id": 35, "moves": [150]}])
	b.make_choices("move 2 mega", "move 1")
	var hp: int = int(b.sides[1].active_battler().get("hp"))
	return "" if hp == 179 else ("F131 #251 post-Mega wrong base Atk: hp=%d exp=179" % hp)

func _case_growth_and_evs() -> String:
	var G := _load_scr("res://creatures/growth.gd")
	if G == null: return "missing res://creatures/growth.gd"
	for ev in [[20, true, 0, false, 386], [20, false, 0, false, 193], [20, true, 208, false, 579], [20, true, 0, true, 0], [70, true, 0, false, 77], [70, false, 0, false, 39]]:
		if int(G.call("calc_exp_gain", 62, 25, int(ev[0]), bool(ev[1]), int(ev[2]), bool(ev[3]))) != int(ev[4]): return "EXP vector mismatch"
	var curves := {1: [0, 10, 156250, 1250000], 2: [0, 8, 125000, 1000000], 3: [0, 6, 100000, 800000], 4: [0, 9, 117360, 1059860], 5: [0, 15, 125000, 600000], 6: [0, 4, 142500, 1640000]}
	for gid in curves.keys():
		var e: Array = curves[gid]; var lvs := [1, 2, 50, 100]
		for i in range(4):
			var got: int = int(G.call("exp_for_level", int(gid), int(lvs[i])))
			if got != int(e[i]) or int(G.call("level_for_exp", int(gid), got)) != int(lvs[i]): return "curve %d L%d mismatch" % [int(gid), int(lvs[i])]
	if int((G.call("apply_ev_yield", [0, 248, 0, 0, 0, 0], {"atk": 2}, 192, false) as Array)[1]) != 252 or int((G.call("apply_ev_yield", [252, 252, 0, 0, 0, 0], {"spe": 1}, 270, false) as Array)[5]) != 6: return "EV clamp failed"
	var pwr := {271: 0, 266: 1, 267: 2, 268: 3, 269: 4, 270: 5}
	for pid in pwr.keys():
		if int((G.call("apply_ev_yield", [0, 0, 0, 0, 0, 0], {}, int(pid), false) as Array)[int(pwr[pid])]) != 8: return "EV item %d +8 failed" % int(pid)
	return "" if int((G.call("apply_ev_yield", [0, 0, 0, 0, 0, 0], {"spa": 2}, 192, true) as Array)[3]) == 0 else "fainted EV != 0"

func _case_evolution_synthetic() -> String:
	var E := _load_scr("res://creatures/evolution.gd"); var P := _load_scr("res://creatures/pokemon.gd")
	if E == null or P == null: return "missing evolution.gd or pokemon.gd"
	var doc := {
		"52": [{"to_dex": 53, "trigger": "level-up", "minimum_level": 28, "required_pokemon_form_id": 0, "region_id": 0}, {"to_dex": 53, "trigger": "level-up", "minimum_happiness": 160, "required_pokemon_form_id": 10209, "region_id": 0}, {"to_dex": 863, "trigger": "level-up", "minimum_level": 28, "required_pokemon_form_id": 10320, "region_id": 0}],
		"83": [{"to_dex": 865, "trigger": "three-critical-hits", "required_pokemon_form_id": 10325, "region_id": 0}],
		"133": [{"to_dex": 196, "trigger": "level-up", "minimum_happiness": 160, "time_of_day": "day", "required_pokemon_form_id": 133, "region_id": 0}, {"to_dex": 197, "trigger": "level-up", "minimum_happiness": 160, "time_of_day": "night", "required_pokemon_form_id": 133, "region_id": 0}, {"to_dex": 700, "trigger": "level-up", "minimum_happiness": 160, "known_move_type_id": 18, "required_pokemon_form_id": 133, "region_id": 0}],
		"211": [{"to_dex": 904, "trigger": "strong-style-move", "used_move_id": 839, "minimum_move_count": 20, "required_pokemon_form_id": 10403, "region_id": 0}, {"to_dex": 904, "trigger": "level-up", "known_move_id": 839, "required_pokemon_form_id": 10403, "region_id": 0}],
		"215": [{"to_dex": 461, "trigger": "level-up", "held_item_id": 303, "time_of_day": "night", "required_pokemon_form_id": 0, "region_id": 0}, {"to_dex": 903, "trigger": "level-up", "held_item_id": 303, "time_of_day": "day", "required_pokemon_form_id": 10404, "region_id": 0}],
		"234": [{"to_dex": 899, "trigger": "agile-style-move", "used_move_id": 828, "minimum_move_count": 20, "required_pokemon_form_id": 0, "region_id": 0}],
		"290": [{"to_dex": 291, "trigger": "level-up", "minimum_level": 20, "required_pokemon_form_id": 0, "region_id": 0}, {"to_dex": 292, "trigger": "shed", "minimum_level": 20, "required_pokemon_form_id": 0, "region_id": 0}],
		"349": [{"to_dex": 350, "trigger": "trade", "held_item_id": 580, "required_pokemon_form_id": 0, "region_id": 0}],
		"550": [{"to_dex": 902, "trigger": "recoil-damage", "minimum_damage_taken": 294, "gender_id": 2, "required_pokemon_form_id": 10416, "region_id": 0}],
		"562": [{"to_dex": 563, "trigger": "level-up", "minimum_level": 34, "required_pokemon_form_id": 0, "region_id": 0}, {"to_dex": 867, "trigger": "take-damage", "minimum_damage_taken": 49, "location_id": 890, "required_pokemon_form_id": 10338, "region_id": 0}],
		"868": [{"to_dex": 869, "trigger": "spin", "held_item_id": 1167, "required_pokemon_form_id": 0, "region_id": 0}],
	}
	var ctx := {"evolutions_doc": doc, "move_lookup": Callable(self, "_synth_mv")}
	var m52: Object = P.new(); m52.set("dex", 52); m52.set("level", 28)
	if int((E.call("check_level_up_evolution", m52, ctx) as Dictionary).get("to_dex", 0)) != 53: return "#52 w/o 210 must evolve to #53"
	m52.set("held_item_id", 210); var r52: Dictionary = E.call("check_level_up_evolution", m52, ctx); E.call("apply_evolution", m52, r52, {"species_data": _synth_sp(863)})
	if int(r52.get("to_dex", 0)) != 863 or not bool(r52.get("consume_held_item", false)) or int(m52.get("dex")) != 863 or int(m52.get("held_item_id")) != 0: return "#52->#863 did not consume 210"
	var m206: Object = P.new(); m206.set("dex", 52); m206.set("level", 28); m206.set("held_item_id", 206)
	if bool((E.call("check_level_up_evolution", m206, ctx) as Dictionary).get("can_evolve", false)): return "item 206 failed to block"
	var e133: Object = P.new(); e133.set("dex", 133); e133.set("level", 20); e133.set("friendship", 160); e133.set("moves", _mv_arr(585))
	for tod in ["day", "night"]:
		var c1 := ctx.duplicate(); c1["time_of_day"] = tod
		if int((E.call("check_level_up_evolution", e133, c1) as Dictionary).get("to_dex", 0)) != 700: return "#133 %s lost to #196/#197" % tod
	for pair in [["day", 903], ["night", 461]]:
		var p215: Object = P.new(); p215.set("dex", 215); p215.set("level", 20); p215.set("held_item_id", 303); var c2 := ctx.duplicate(); c2["time_of_day"] = str(pair[0])
		var r215: Dictionary = E.call("check_level_up_evolution", p215, c2); E.call("apply_evolution", p215, r215, {"species_data": _synth_sp(int(pair[1]))})
		if int(r215.get("to_dex", 0)) != int(pair[1]) or int(p215.get("held_item_id")) != 0: return "#215 %s mismatch/unconsumed" % str(pair[0])
	var c3a: Object = P.new(); c3a.set("dex", 52); c3a.set("level", 5); c3a.set("friendship", 220); var c3b: Object = P.new(); c3b.set("dex", 211); c3b.set("level", 20); c3b.set("moves", _mv_arr(839))
	if bool((E.call("check_level_up_evolution", c3a, ctx) as Dictionary).get("can_evolve", false)) or bool((E.call("check_level_up_evolution", c3b, ctx) as Dictionary).get("can_evolve", false)): return "Class 3 row fired"
	c3b.call("increment_used_move_count", 839, 20); var p234: Object = P.new(); p234.set("dex", 234); p234.set("level", 20); p234.call("increment_used_move_count", 828, 20)
	var p550: Object = P.new(); p550.set("dex", 550); p550.set("level", 20); p550.set("recoil_damage_taken", 294); p550.set("gender", 2)
	var p83: Object = P.new(); p83.set("dex", 83); var p562: Object = P.new(); p562.set("dex", 562); p562.set("current_hp", 10)
	var p290: Object = P.new(); p290.set("dex", 290); p290.set("level", 20); var c290 := ctx.duplicate(); c290["party"] = [p290]; c290["bag"] = {4: 2}
	var p349: Object = P.new(); p349.set("dex", 349); p349.set("held_item_id", 580); var p868: Object = P.new(); p868.set("dex", 868); p868.set("level", 10); p868.set("held_item_id", 1167)
	var r290: Dictionary = E.call("check_level_up_evolution", p290, c290); var r349: Dictionary = E.call("check_item_evolution", p349, 2160, ctx)
	if int((E.call("check_level_up_evolution", c3b, ctx) as Dictionary).get("to_dex", 0)) != 904 or int((E.call("check_level_up_evolution", p234, ctx) as Dictionary).get("to_dex", 0)) != 899 or int((E.call("check_level_up_evolution", p550, ctx) as Dictionary).get("to_dex", 0)) != 902 or int((E.call("check_battle_end_evolution", p83, {"crits_landed_this_battle": 3}, ctx) as Dictionary).get("to_dex", 0)) != 865 or int((E.call("check_battle_end_evolution", p562, {"damage_taken_without_fainting": 49}, ctx) as Dictionary).get("to_dex", 0)) != 867 or int(r290.get("to_dex", 0)) != 291 or int(r290.get("shed_dex", 0)) != 292 or int(r290.get("consume_bag_item", 0)) != 4 or int(r349.get("to_dex", 0)) != 350 or not bool(r349.get("consume_held_item", false)) or int((E.call("check_level_up_evolution", p868, ctx) as Dictionary).get("to_dex", 0)) != 869: return "special/shed/trade evo failed"
	return ""

func _case_conveniences() -> String:
	var P := _load_scr("res://creatures/pokemon.gd"); var MS := _load_scr("res://creatures/moves_service.gd"); var MI := _load_scr("res://creatures/mints.gd"); var RS := _load_scr("res://encounters/repel_service.gd")
	if P == null or MS == null or MI == null or RS == null: return "missing convenience scripts"
	var p: Object = P.new(); p.set("dex", 211); p.set("level", 14); p.set("moves", _mv_arr(33)); var bag := {305: 1}
	var tm_r: Dictionary = MS.call("teach_tm", p, 305, -1, bag, {"machine_move_id": 168, "tm_learnset": [168], "move_lookup": Callable(self, "_synth_mv")})
	if not bool(tm_r.get("ok", false)) or int(bag[305]) != 1 or (MS.call("get_relearnable_moves", p, {"learnset": [{"level": 1, "move_id": 33}]}) as Array).has(839): return "TM/relearn L14 failed"
	p.set("level", 15)
	if not (MS.call("get_relearnable_moves", p, {"learnset": [{"level": 1, "move_id": 33}]}) as Array).has(839) or not bool((MS.call("relearn_move", p, 839, -1, {"learnset": [{"level": 1, "move_id": 33}], "move_lookup": Callable(self, "_synth_mv")}) as Dictionary).get("ok", false)): return "#211 L15 #839 relearn failed"
	for mid in MINT_MAP.keys():
		if not bool(MI.call("is_mint_item", int(mid))) or int(MI.call("nature_for_mint", int(mid))) != int(MINT_MAP[mid]): return "mint %d mismatch" % int(mid)
	p.set("original_nature", 0); p.set("mint_nature", -1); var mbag := {1297: 2}
	if not bool((MI.call("apply_mint", p, 1297, mbag, {"species_data": _synth_sp(211)}) as Dictionary)["ok"]) or int(p.get("mint_nature")) != 15 or int(p.get("original_nature")) != 0 or int(mbag[1297]) != 1: return "apply_mint failed"
	if int(RS.call("steps_for_item", 79)) != 100 or int(RS.call("steps_for_item", 76)) != 200 or int(RS.call("steps_for_item", 77)) != 250: return "repel steps mismatch"
	var rep: Object = RS.new(); var rbag := {79: 2}; rep.call("activate", 79, rbag); rep.set("steps_remaining", 1); var st: Dictionary = rep.call("on_step", rbag)
	if not bool(st["expired"]) or not bool(st["prompt_reuse"]) or int(st["reuse_item_id"]) != 79 or not bool((rep.call("confirm_reuse", rbag) as Dictionary)["ok"]) or int(rep.get("steps_remaining")) != 100 or int(rbag[79]) != 0: return "repel reuse failed"
	var w: Node = PlayerWalkerRef.new(); add_child(w); var err := ""
	if not ("auto_run" in w) or not w.has_method("toggle_auto_run") or not w.has_method("is_running_for_shift") or bool(w.get("auto_run")) or bool(w.call("is_running_for_shift", false)) or not bool(w.call("is_running_for_shift", true)): err = "auto_run default wrong"
	else:
		w.call("toggle_auto_run")
		if not bool(w.get("auto_run")) or not bool(w.call("is_running_for_shift", false)) or bool(w.call("is_running_for_shift", true)): err = "auto_run toggle wrong"
		w.call("set_auto_run", false); w.call("set_force_no_rom", true); w.call("set_step_evaluator", func(ft: Vector2i, d: Vector2i): return {"action": "step", "to": ft + d}); w.call("place_at", Vector2i(5, 5), "S"); w.call("step_simulation", 0.05, Vector2i(0, 1), false)
		if str(w.call("current_anim_mode")) != "walk": err = "default walk altered"
	remove_child(w); w.free()
	return err

func _build_rule_mon_and_ctx(P: GDScript, dex: int, rule: Dictionary) -> Array:
	var p: Object = P.new(); p.set("dex", dex); p.set("level", maxi(1, int(rule.get("minimum_level", 0)))); p.set("friendship", int(rule.get("minimum_happiness", 0))); p.set("personality_bit", int(rule.get("personality_bit", 0)))
	var held_in: Array = rule.get("held_item_in", []); p.set("held_item_id", int(held_in[0]) if not held_in.is_empty() else int(rule.get("held_item_id", 0)))
	var gid: int = int(rule.get("gender_id", 0)); p.set("gender", 2 if gid == 1 else (1 if gid == 2 else 1))
	var nmask: int = int(rule.get("nature_bitmask", 0))
	if nmask > 0:
		for nid in range(25):
			if (nmask & (1 << nid)) != 0: p.set("original_nature", nid); break
	if rule.get("relative_physical_stats", null) != null:
		var rel: int = int(rule["relative_physical_stats"]); var iv_a: Array[int] = [0, 31 if rel > 0 else 0, 31 if rel < 0 else 0, 0, 0, 0]; var ev_a: Array[int] = [0, 252 if rel > 0 else 0, 252 if rel < 0 else 0, 0, 0, 0]
		p.set("original_nature", 0); p.set("ivs", iv_a); p.set("evs", ev_a)
	var moves: Array[Dictionary] = []
	if int(rule.get("known_move_id", 0)) > 0: moves.append({"move_id": int(rule["known_move_id"]), "pp": 10, "pp_max": 10})
	if int(rule.get("known_move_type_id", 0)) == 18: moves.append({"move_id": 585, "pp": 15, "pp_max": 15})
	if int(rule.get("used_move_id", 0)) > 0: p.call("increment_used_move_count", int(rule["used_move_id"]), maxi(20, int(rule.get("min_move_count", 20))))
	if int(rule.get("min_recoil_damage", 0)) > 0: p.set("recoil_damage_taken", int(rule["min_recoil_damage"]))
	p.set("moves", moves); p.call("recalc_stats", AssetDBRef.species(dex)); p.set("current_hp", maxi(1, int(p.call("get_max_hp"))))
	var tod: String = str(rule.get("time_of_day", "")); var ctx := {"time_of_day": "night" if tod == "full-moon" else tod, "bag": {4: 5}}; var party: Array = [p]
	if bool(rule.get("needs_overworld_rain", false)): ctx["battle_had_rain"] = true
	if bool(rule.get("turn_upside_down", false)): ctx["in_distortion_field"] = true
	if int(rule.get("party_species_id", 0)) > 0: var ally: Object = P.new(); ally.set("dex", int(rule["party_species_id"])); party.append(ally)
	if int(rule.get("party_type_id", 0)) == 17: var d_ally: Object = P.new(); d_ally.set("dex", 197); party.append(d_ally)
	ctx["party"] = party
	return [p, ctx]

func _case_pack_evolution_full() -> String:
	if not AssetDBRef.is_data_ready(): print("SKIPPED pack evolution audit/reachability/every-kept-rule — no local data cache present"); return ""
	var E := _load_scr("res://creatures/evolution.gd"); var P := _load_scr("res://creatures/pokemon.gd")
	if E == null or P == null: return "missing evolution.gd or pokemon.gd"
	var aud: Dictionary = E.call("audit_classification"); var reach: Dictionary = E.call("compute_reachability")
	if int(aud["total_rows"]) != 624 or int(aud["tagged_rows"]) != 99 or int(aud["class1"]) != 11 or int(aud["class2"]) != 74 or int(aud["class3"]) != 14 or int(aud["unclassified"]) != 0: return "audit mismatch: %s" % str(aud)
	if int(reach["seed_count"]) != 397 or int(reach["target_count"]) != 415 or int(reach["reached_target_count"]) != 415 or not (reach["unreachable"] as Array).is_empty(): return "reach != 415/415"
	var tested: int = 0; var held_ok: int = 0; var cord_ok: int = 0
	for dex in range(1, 906):
		for r_var in (E.call("get_kept_rules", dex) as Array):
			var rule: Dictionary = r_var; var pair := _build_rule_mon_and_ctx(P, dex, rule); var mon: Object = pair[0]; var ctx: Dictionary = pair[1]; var trig: String = str(rule.get("trigger", "level-up")); var res: Dictionary = {}
			if trig == "use-item":
				var tid: int = int(rule.get("trigger_item_id", 0))
				if tid == 2160: cord_ok += 1
				res = E.call("check_item_evolution", mon, tid, ctx)
			elif trig == "battle-end": res = E.call("check_battle_end_evolution", mon, {"crits_landed_this_battle": 3 if dex == 83 else 0, "damage_taken_without_fainting": 49 if dex == 562 else 0}, ctx)
			elif trig == "trial": res = E.call("check_trial_evolution", mon, str(rule.get("cleared_trial", "")), ctx)
			elif trig == "shed":
				res = E.call("check_level_up_evolution", mon, ctx)
				if not bool(res.get("can_evolve", false)) or int(res.get("shed_dex", 0)) != int(rule["to_dex"]): return "shed failed #%d" % dex
				tested += 1; continue
			else: res = E.call("check_level_up_evolution", mon, ctx)
			if not bool(res.get("can_evolve", false)) or int(res.get("to_dex", 0)) != int(rule["to_dex"]): return "kept rule failed #%d->#%d: %s" % [dex, int(rule["to_dex"]), str(res)]
			if int(rule.get("held_item_id", 0)) > 0 or not (rule.get("held_item_in", []) as Array).is_empty():
				E.call("apply_evolution", mon, res, ctx)
				if int(mon.get("held_item_id")) != 0: return "held item not consumed on #%d->#%d" % [dex, int(rule["to_dex"])]
				held_ok += 1
			tested += 1
	for pair in [[19, 1], [104, 1], [155, 1], [723, 1], [744, 2]]:
		if (E.call("get_kept_rules", int(pair[0])) as Array).size() != int(pair[1]): return "Class 3 leaked #%d" % int(pair[0])
	var m52c: Object = P.new(); m52c.set("dex", 52); m52c.set("level", 5); m52c.set("friendship", 220); var m211c: Object = P.new(); m211c.set("dex", 211); m211c.set("level", 20); m211c.set("moves", _mv_arr(839))
	if bool((E.call("check_level_up_evolution", m52c, {}) as Dictionary)["can_evolve"]) or bool((E.call("check_level_up_evolution", m211c, {}) as Dictionary)["can_evolve"]): return "pack Class 3 fired"
	for ic3 in [[27, 885], [37, 885], [79, 1633], [79, 1643], [100, 85], [554, 885], [854, 1312]]:
		var m2: Object = P.new(); m2.set("dex", int(ic3[0])); m2.set("level", 20)
		if bool((E.call("check_item_evolution", m2, int(ic3[1]), {}) as Dictionary)["can_evolve"]): return "pack Class 3 item %d fired" % int(ic3[1])
	var gc := {1: 0, 2: 0, 3: 0, 4: 0, 5: 0, 6: 0}
	for dex in range(1, 906): var gid: int = int(AssetDBRef.species(dex).get("growth_rate_id", 0)); gc[gid] = int(gc.get(gid, 0)) + 1
	if gc != {1: 207, 2: 375, 3: 62, 4: 222, 5: 25, 6: 14}: return "pack growth counts mismatch"
	print("evo_audit 99/99 (c1=11, c2=74, c3=14, unclassified=0) reach=415/415 kept_rules=%d/%d cord=%d held_consumed=%d" % [tested, tested, cord_ok, held_ok])
	return ""

func _case_slice12b_ball7_and_ball449() -> String:
	# Item 121 Part C (Slice 12b, Decision 92): ball 7 waterfront 3.5x (14336) independent of field_effects_enabled; ball 449 fishing-only (16384).
	var C := _load_scr("res://battle/catch.gd")
	var P := _load_scr("res://creatures/pokemon.gd")
	if C == null or P == null: return "missing res://battle/catch.gd or res://creatures/pokemon.gd"
	for ch in [
		[7, {"encounter_zone": "waterfront"}, 14336],
		[7, {"encounter_zone": "parkland"}, 4096],
		[7, {"encounter_zone": "waterfront", "field_effects_enabled": false}, 14336],
		[7, {"is_water_encounter": true}, 14336],
		[7, {"is_fishing": true}, 14336],
		[449, {"encounter_zone": "waterfront"}, 4096],
		[449, {"is_fishing": true}, 16384],
	]:
		var got_m: int = int((C.call("ball_modifiers", int(ch[0]), ch[1]) as Dictionary)["mult_4096"])
		if got_m != int(ch[2]):
			return "slice12b ball %d params=%s mult got=%d exp=%d" % [int(ch[0]), str(ch[1]), got_m, int(ch[2])]
	# Full hand-worked Catch.compute vector for ball 7 at waterfront (Build notes Item 121 §4.6a).
	var wf_vec: Dictionary = C.call("compute", {
		"ball_id": 7, "encounter_zone": "waterfront", "wild_dex": 131, "wild_level": 30,
		"max_hp": 110, "cur_hp": 40, "catch_rate": 45, "wild_status": 1, "dex_caught": 350,
	})
	if bool(wf_vec["guaranteed"]) or int(wf_vec["ball_mod_4096"]) != 14336 or int(wf_vec["status_mod_4096"]) != 6144 or int(wf_vec["low_level_mod_4096"]) != 4096 or int(wf_vec["a"]) != 733090 or int(wf_vec["x_int"]) != 178 or int(wf_vec["b"]) != 61327 or int(wf_vec["cc_threshold"]) != 44:
		return "slice12b waterfront Catch.compute vector mismatch: %s" % str(wf_vec)
	# Companion parkland vector with identical inputs -> ball_mod=4096, a=209454, x_int=51, b=48488, cc_threshold=12.
	var pk_vec: Dictionary = C.call("compute", {
		"ball_id": 7, "encounter_zone": "parkland", "wild_dex": 131, "wild_level": 30,
		"max_hp": 110, "cur_hp": 40, "catch_rate": 45, "wild_status": 1, "dex_caught": 350,
	})
	if bool(pk_vec["guaranteed"]) or int(pk_vec["ball_mod_4096"]) != 4096 or int(pk_vec["a"]) != 209454 or int(pk_vec["x_int"]) != 51 or int(pk_vec["b"]) != 48488 or int(pk_vec["cc_threshold"]) != 12:
		return "slice12b parkland Catch.compute vector mismatch: %s" % str(pk_vec)
	# Verify setup_wild_from_party wires encounter_zone independently of field_effects_enabled=false.
	_sp_ovr = {
		607: {"hp": 80, "atk": 60, "def": 60, "spa": 65, "spd": 60, "spe": 50, "types": ["ghost", "fire"], "catch_rate": 190},
		131: {"hp": 130, "atk": 85, "def": 80, "spa": 85, "spd": 95, "spe": 60, "types": ["water", "ice"], "catch_rate": 45},
	}
	var p_inst: Object = P.new()
	p_inst.set("uid", "s12b_p"); p_inst.set("dex", 607); p_inst.set("level", 30)
	p_inst.set("moves", _mv_arr(33)); p_inst.call("recalc_stats", _synth_sp(607)); p_inst.set("current_hp", int(p_inst.call("get_max_hp", _synth_sp(607))))
	var w_inst: Object = P.new()
	w_inst.set("uid", "s12b_w"); w_inst.set("dex", 131); w_inst.set("level", 30)
	w_inst.set("moves", _mv_arr(33)); w_inst.call("recalc_stats", _synth_sp(131)); w_inst.set("current_hp", int(w_inst.call("get_max_hp", _synth_sp(131))))
	var b := _make_battle()
	b.call("setup_wild_from_party", [p_inst], w_inst, {"difficulty": "standard", "has_keystone": 0, "field_effects_enabled": 0}, {"encounter_zone": "waterfront", "weariness_enabled": false})
	if bool(b.get("field_effects_enabled")):
		return "slice12b setup_wild_from_party expected field_effects_enabled=false"
	var built_params: Dictionary = C.call("build_params_from_battle", b, 7)
	var built_res: Dictionary = C.call("compute", built_params)
	if int(built_res["ball_mod_4096"]) != 14336:
		return "slice12b setup_wild_from_party(waterfront, field_effects=false) ball 7 got=%d exp=14336" % int(built_res["ball_mod_4096"])
	return ""

func run_test() -> bool:
	var all_ok := true
	for row in [["pokemon_instance", Callable(self, "_case_pokemon_instance")], ["catch_vectors_and_balls", Callable(self, "_case_catch_vectors_and_balls")], ["slice12b_ball7_and_ball449", Callable(self, "_case_slice12b_ball7_and_ball449")], ["bag_actions", Callable(self, "_case_bag_actions")], ["wild_battle_rules", Callable(self, "_case_wild_battle_rules")], ["f131_m251_mega", Callable(self, "_case_f131_m251_mega")], ["growth_and_evs", Callable(self, "_case_growth_and_evs")], ["evolution_synthetic", Callable(self, "_case_evolution_synthetic")], ["conveniences", Callable(self, "_case_conveniences")], ["pack_evolution_full", Callable(self, "_case_pack_evolution_full")]]:
		var err: String = str((row[1] as Callable).call())
		if err != "": push_error("battle_catch_evo_test [%s]: %s" % [str(row[0]), err]); all_ok = false
	return all_ok
