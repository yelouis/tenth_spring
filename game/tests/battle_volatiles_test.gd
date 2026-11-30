extends Node

# Unit tests for Slice 5b part 1 linked volatiles, #164 HP thresholds,
# disable_move slot refusal, and #195 countdown (Item 106), verified on
# pokemon-showdown@0.11.11 (sim/pokemon.ts:1631-1643, 1974-2063;
# data/moves.ts:3649, 13236, 18298, 18968).
# Self-contained synthetic species/moves so CI runs without local cache.

const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

var _species_overrides: Dictionary = {}


func _synth_species(dex: int) -> Dictionary:
	var cfg: Dictionary = _species_overrides.get(dex, {})
	return {
		"dex": dex,
		"base_stats": {
			"hp": int(cfg.get("hp", 100)),
			"atk": int(cfg.get("atk", 90)),
			"def": int(cfg.get("def", 90)),
			"spa": int(cfg.get("spa", 90)),
			"spd": int(cfg.get("spd", 90)),
			"spe": int(cfg.get("spe", 80)),
		},
		"types": cfg.get("types", ["normal"]),
		"weight_hg": int(cfg.get("weight_hg", 500)),
	}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		164:
			return {"id": 164, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "volatile": "cond_164", "flags": ["nonsky", "snatch"], "meta": {"crit_rate": 0}}
		195:
			return {"id": 195, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "all", "flags": ["bypasssub", "distance", "sound"], "meta": {"crit_rate": 0}}
		212:
			return {"id": 212, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "normal", "flags": ["mirror", "reflectable"], "meta": {"crit_rate": 0}}
		269:
			return {"id": 269, "effect_type": "Move", "type": "dark", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "volatile": "cond_269", "flags": ["bypasssub", "protect", "reflectable"], "meta": {"crit_rate": 0}}
		9501:
			return {"id": 9501, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		_:
			return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 30, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle() -> RefCounted:
	var pol := {"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0}
	return BattleStateRef.new(BattleRandomRef.create_policy(pol), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _case_linked_pair_removed_either_side() -> String:
	# Showdown sim/pokemon.ts:1974-2063: linked pair (trapped <-> trapper) cleared from either side & on switch-out.
	_species_overrides = {9901: {"spe": 110}, 9902: {"spe": 60}}
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9901, "level": 50, "moves": [212, 9599]}, {"dex": 9901, "level": 50, "moves": [9599]}],
		[{"dex": 9902, "level": 50, "moves": [9599]}, {"dex": 9902, "level": 50, "moves": [9599]}]
	)
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	if not p1.has_method("remove_linked_volatiles"):
		return "BattlerState missing remove_linked_volatiles"
	# 1. Remove from trapped side -> trapper cleared on source
	p1.call("add_volatile", "trapped", p0, null, "trapper")
	if not (p1.get("volatiles") as Dictionary).has("trapped") or not (p0.get("volatiles") as Dictionary).has("trapper"):
		return "linked pair not created on both sides"
	p1.call("remove_volatile", "trapped")
	if (p1.get("volatiles") as Dictionary).has("trapped") or (p0.get("volatiles") as Dictionary).has("trapper"):
		return "removing trapped failed to remove linked trapper"
	# 2. Remove from trapper side -> trapped cleared on target
	p1.call("add_volatile", "trapped", p0, null, "trapper")
	p0.call("remove_volatile", "trapper")
	if (p1.get("volatiles") as Dictionary).has("trapped") or (p0.get("volatiles") as Dictionary).has("trapper"):
		return "removing trapper failed to remove linked trapped"
	# 3. Live #212 traps target (switch refused) and clears when setter switches out
	b.make_choices("move 1", "move 1")
	if not (p1.get("volatiles") as Dictionary).has("trapped") or not (p0.get("volatiles") as Dictionary).has("trapper"):
		return "#212 did not create trapped/trapper pair"
	if bool(b.make_choices("move 2", "switch 2").get("ok", true)):
		return "trapped target was allowed to switch while setter stayed active"
	var sw_out: Dictionary = b.make_choices("switch 2", "move 1")
	if not bool(sw_out.get("ok", false)):
		return "setter switch-out failed: %s" % str(sw_out)
	if (p1.get("volatiles") as Dictionary).has("trapped") or bool(p1.get("trapped")):
		return "trapped survived setter switching out"
	if not bool(b.make_choices("move 1", "switch 2").get("ok", false)):
		return "target still blocked from switching after setter left"
	return ""


func _case_m164_hp_thresholds() -> String:
	# Showdown data/moves.ts:18298: sub hp = floor(maxhp/4), fails at hp <= maxhp/4 or maxhp == 1.
	# Verified on pokemon-showdown@0.11.11:
	#   maxhp=3 start=3 -> ok, sub_hp=0, after_hp=2; maxhp=1 start=1 -> fail
	#   maxhp=4 start=4 -> ok(sub=1,hp=3), start=2 -> ok(sub=1,hp=1), start=1 -> fail(hp=1)
	#   maxhp=401 start=401 -> ok(sub=100,hp=301), start=101 -> ok(sub=100,hp=1), start=100 -> fail(hp=100)
	_species_overrides = {9901: {"spe": 110}, 9902: {"spe": 60}}
	var rows := [
		[3, 3, true, 0, 2],
		[1, 1, false, -1, 1],
		[4, 4, true, 1, 3],
		[4, 2, true, 1, 1],
		[4, 1, false, -1, 1],
		[401, 401, true, 100, 301],
		[401, 101, true, 100, 1],
		[401, 100, false, -1, 100],
	]
	for r in rows:
		var mhp: int = int(r[0])
		var shp: int = int(r[1])
		var exp_ok: bool = bool(r[2])
		var exp_sub: int = int(r[3])
		var exp_hp: int = int(r[4])
		var b := _make_battle()
		b.setup_sides([{"dex": 9901, "level": 50, "moves": [164, 9599]}], [{"dex": 9902, "level": 50, "moves": [9599]}])
		var p0: Object = b.sides[0].active_battler()
		p0.set("max_hp", mhp)
		p0.set("hp", shp)
		b.make_choices("move 1", "move 1")
		var vols: Dictionary = p0.get("volatiles")
		var has_sub: bool = vols.has("cond_164")
		var got_hp: int = int(p0.get("hp"))
		if has_sub != exp_ok or got_hp != exp_hp:
			return "#164 maxhp=%d start=%d got (sub=%s,hp=%d) exp (%s,%d)" % [mhp, shp, str(has_sub), got_hp, str(exp_ok), exp_hp]
		if exp_ok:
			var got_sub: int = int((vols["cond_164"] as Dictionary).get("hp", -1))
			if got_sub != exp_sub:
				return "#164 maxhp=%d start=%d sub_hp got=%d exp=%d" % [mhp, shp, got_sub, exp_sub]
	return ""


func _case_disable_move_refuses_slot() -> String:
	# Showdown sim/pokemon.ts:1631-1643 & data/moves.ts:18968 (#269): disabled slot refused; all disabled -> #165.
	_species_overrides = {9901: {"spe": 110}, 9902: {"spe": 60}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "moves": [269, 9599]}], [{"dex": 9902, "level": 50, "moves": [9599, 9501]}])
	var p1: Object = b.sides[1].active_battler()
	# Direct disable_move refusal + hidden-to-visible upgrade
	p1.call("disable_move", 9599, true)
	if bool(b.make_choices("move 2", "move 1").get("ok", true)):
		return "hidden disabled slot 1 was not refused"
	p1.call("disable_move", 9599, false)
	var m0: Dictionary = (p1.get("moves") as Array)[0]
	if bool(m0.get("disabled_hidden", true)):
		return "non-hidden disable_move failed to upgrade hidden disable"
	if not bool(b.make_choices("move 2", "move 2").get("ok", false)):
		return "enabled slot 2 was wrongly refused"
	# Live #269 disables status slot 1 across end_turn, keeping slot 2 legal
	b.make_choices("move 1", "move 2")
	if bool(b.make_choices("move 2", "move 1").get("ok", true)):
		return "#269 did not refuse status move slot 1 on next turn"
	if not bool(b.make_choices("move 2", "move 2").get("ok", false)):
		return "#269 wrongly refused damaging move slot 2"
	# All slots disabled -> #165 fallback
	var b2 := _make_battle()
	b2.setup_sides([{"dex": 9901, "level": 50, "moves": [269, 9599]}], [{"dex": 9902, "level": 50, "moves": [9599]}])
	b2.make_choices("move 1", "move 1")
	var snap: Dictionary = b2.make_choices("move 2", "move 1")
	if not bool(snap.get("ok", false)):
		return "all-disabled #165 fallback refused"
	var acts: Array = snap.get("action_order", [])
	var saw_165: bool = acts.any(func(a): return a is Dictionary and str((a as Dictionary).get("kind", "")) == "move" and int((a as Dictionary).get("move_id", 0)) == 165)
	if not saw_165:
		return "expected #165 fallback when all slots disabled, got %s" % str(acts)
	return ""


func _case_m195_countdown_3_to_0() -> String:
	# Showdown data/moves.ts:13236: cond_195 duration counts 3 -> 2 -> 1 -> faint (0), faster faints first.
	_species_overrides = {9901: {"spe": 110}, 9902: {"spe": 60}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "moves": [195, 9599]}], [{"dex": 9902, "level": 50, "moves": [9599]}])
	var s1: Dictionary = b.make_choices("move 1", "move 1")
	for step_row in [[s1, 3], [b.make_choices("move 2", "move 1"), 2], [b.make_choices("move 2", "move 1"), 1]]:
		var sn: Dictionary = step_row[0]
		var exp_d: int = int(step_row[1])
		for si in range(2):
			var act: Dictionary = (sn["sides"] as Array)[si]["active"]
			if bool(act.get("fainted", true)):
				return "#195 side%d fainted early at counter=%d" % [si, exp_d]
			var vols: Array = act.get("volatiles", [])
			var found_d: int = -1
			for v in vols:
				if v is Dictionary and str((v as Dictionary).get("name", "")) == "cond_195":
					found_d = int((v as Dictionary).get("duration", -1))
			if found_d != exp_d:
				return "#195 side%d duration got=%d exp=%d (vols=%s)" % [si, found_d, exp_d, str(vols)]
	var s4: Dictionary = b.make_choices("move 2", "move 1")
	if not bool(s4.get("ended", false)) or int(s4.get("winner", -1)) != 1:
		return "#195 counter 0 expected ended=true winner=1, got ended=%s winner=%d" % [str(s4.get("ended")), int(s4.get("winner", -1))]
	for si in range(2):
		var act4: Dictionary = (s4["sides"] as Array)[si]["active"]
		if not bool(act4.get("fainted", false)) or int(act4.get("hp", -1)) != 0:
			return "#195 side%d did not faint at counter 0: %s" % [si, str(act4)]
	return ""


func run_test() -> bool:
	var cases := [
		["linked_pair_removed_either_side", Callable(self, "_case_linked_pair_removed_either_side")],
		["m164_hp_thresholds", Callable(self, "_case_m164_hp_thresholds")],
		["disable_move_refuses_slot", Callable(self, "_case_disable_move_refuses_slot")],
		["m195_countdown_3_to_0", Callable(self, "_case_m195_countdown_3_to_0")],
	]
	var all_ok := true
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_volatiles_test [%s]: %s" % [pair[0], err])
			all_ok = false
	return all_ok
