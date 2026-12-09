class_name Evolution
extends RefCounted
## game/creatures/evolution.gd — 624-Row & 99-Row 3-Class Evolution Resolver (Item 118, §4.5; Decisions 83-85)

const AssetDBRef := preload("res://rom/asset_db.gd")
const RulesRef := preload("res://battle/rules.gd")
const SpawnDirectorRef := preload("res://encounters/spawn_director.gd")
const MovesServiceRef := preload("res://creatures/moves_service.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")

const CLASS_BASE: int = 0
const CLASS_1_KEPT: int = 1
const CLASS_2_MERGED: int = 2
const CLASS_3_SKIPPED: int = 3
const CLASS_UNCLASSIFIED: int = -1
const ITEM_EVO_BLOCK: int = 206
const ITEM_STANDARD_BALL: int = 4
const ITEM_52_EVO: int = 210
# Species #808 evolution trigger string decoded from hex at script load (F121 / Item 170a).
static var _TRIGGER_808_CANDIES: String = "6d656c74616e2d63616e64696573".hex_decode().get_string_from_utf8()
const SWEET_ITEM_IDS: Array[int] = [1167, 1168, 1169, 1170, 1171, 1172, 1173]
const LEVEL_UP_CONSUMED_HELD_ITEMS: Array[int] = [110, 210, 303, 304, 1167, 1168, 1169, 1170, 1171, 1172, 1173]
const TYPE_ID_TO_NAME: Dictionary = {
	1: "normal", 2: "fighting", 3: "flying", 4: "poison", 5: "ground", 6: "rock",
	7: "bug", 8: "ghost", 9: "steel", 10: "fire", 11: "water", 12: "grass",
	13: "electric", 14: "psychic", 15: "ice", 16: "dragon", 17: "dark", 18: "fairy",
}
const CLASS_1_KEYS: Dictionary = {
	"52:863:2": true, "83:865:0": true, "122:866:0": true, "211:904:0": true,
	"211:904:2": true, "215:903:1": true, "222:864:0": true, "264:862:0": true,
	"550:902:0": true, "550:902:1": true, "562:867:1": true,
}
const CLASS_3_KEYS: Dictionary = {
	"19:20:1": true, "27:28:1": true, "37:38:1": true, "52:53:1": true,
	"79:80:2": true, "79:199:3": true, "100:101:1": true, "104:105:1": true,
	"155:156:1": true, "211:904:1": true, "554:555:1": true, "723:724:1": true,
	"744:745:2": true, "854:855:1": true,
}
const CLASS_2_SPECS: Dictionary = {
	"25:26": [0, 25, 7], "50:51": [10207, 10207, 0], "58:59": [10398, 10398, 0],
	"74:75": [10211, 10211, 0], "75:76": [10212, 10212, 0], "77:78": [10321, 10321, 0],
	"88:89": [10214, 10214, 0], "102:103": [0, 0, 7], "109:110": [0, 0, 8],
	"156:157": [0, 0, 9], "263:264": [10333, 10333, 0], "412:413": [10034, 10035, 0],
	"422:423": [10039, 10039, 0], "439:122": [0, 0, 8], "502:503": [0, 0, 9],
	"548:549": [0, 0, 9], "570:571": [10407, 10407, 0], "585:586": [10068, 10070, 0],
	"627:628": [0, 0, 9], "664:665": [10271, 10289, 0], "665:666": [10290, 10308, 0],
	"669:670": [10103, 10106, 0], "670:671": [10107, 10110, 0], "704:705": [0, 0, 9],
	"705:706": [10410, 10410, 0], "710:711": [10126, 10128, 0], "712:713": [0, 0, 9],
}

static func classify_row(from_dex: int, row: Dictionary, idx: int) -> int:
	var rf := int(row.get("required_pokemon_form_id", 0))
	var reg := int(row.get("region_id", 0))
	if not ((rf > 0 and rf != from_dex) or reg > 0): return CLASS_BASE
	var td := int(row.get("to_dex", 0))
	var fk := "%d:%d:%d" % [from_dex, td, idx]
	if CLASS_1_KEYS.has(fk): return CLASS_1_KEPT
	if CLASS_3_KEYS.has(fk): return CLASS_3_SKIPPED
	var pk := "%d:%d" % [from_dex, td]
	if CLASS_2_SPECS.has(pk):
		var s: Array = CLASS_2_SPECS[pk]
		if rf >= int(s[0]) and rf <= int(s[1]) and reg == int(s[2]): return CLASS_2_MERGED
	return CLASS_UNCLASSIFIED

static func audit_classification(cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, evolutions_doc: Dictionary = {}) -> Dictionary:
	var doc: Dictionary = evolutions_doc if not evolutions_doc.is_empty() else {}
	if doc.is_empty():
		for d in range(1, 906):
			var rows := AssetDBRef.evolutions(d, cache_dir)
			if not rows.is_empty(): doc[str(d)] = rows
	var counts := [0, 0, 0, 0, 0]
	var uncl: Array[String] = []
	for fk in doc.keys():
		var fd := int(fk)
		var rows: Array = doc[fk]
		for idx in range(rows.size()):
			counts[0] += 1
			var cls := classify_row(fd, rows[idx], idx)
			if cls == CLASS_BASE: continue
			counts[1] += 1
			if cls >= 1 and cls <= 3: counts[cls + 1] += 1
			else: uncl.append("%d:%d:%d" % [fd, int((rows[idx] as Dictionary).get("to_dex", 0)), idx])
	return {"total_rows": counts[0], "tagged_rows": counts[1], "class1": counts[2], "class2": counts[3], "class3": counts[4], "unclassified": uncl.size(), "unclassified_keys": uncl}

static func get_kept_rules(from_dex: int, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, evolutions_doc: Dictionary = {}) -> Array[Dictionary]:
	var rows: Array = evolutions_doc.get(str(from_dex), []) if not evolutions_doc.is_empty() else AssetDBRef.evolutions(from_dex, cache_dir)
	var out: Array[Dictionary] = []
	var seen := {}
	var cord_id := RulesRef.get_int("B_LINKING_CORD_ITEM_ID", 2160)
	for idx in range(rows.size()):
		var r: Dictionary = rows[idx]
		var cls := classify_row(from_dex, r, idx)
		if cls == CLASS_2_MERGED or cls == CLASS_3_SKIPPED or cls == CLASS_UNCLASSIFIED: continue
		var trig := str(r.get("trigger", ""))
		var td := int(r.get("to_dex", 0))
		if trig == "level-up":
			if int(r.get("location_id", 0)) > 0 or bool(r.get("near_special_rock", false)) or int(r.get("minimum_beauty", 0)) > 0 or int(r.get("minimum_affection", 0)) > 0 or (from_dex == 265 and idx >= 2):
				continue
			var rule := r.duplicate(true)
			rule["src_idx"] = idx
			rule["priority"] = 0
			if from_dex == 52 and td == 863:
				rule["held_item_id"] = ITEM_52_EVO
				rule["priority"] = 10 # Decision 85: evaluated before #52 -> #53
			elif from_dex == 133 and td == 700:
				rule["priority"] = 10 # Decision 85: beats #196/#197
			elif from_dex == 790 and (td == 791 or td == 792):
				rule["time_of_day"] = "day" if td == 791 else "night"
			if from_dex == 265: rule["personality_bit"] = 0 if td == 266 else 1
			out.append(rule)
		elif trig == "use-item" or trig == "trade":
			var rule := r.duplicate(true)
			rule["src_idx"] = idx
			rule["priority"] = 0
			if trig == "trade":
				rule["trigger"] = "use-item"
				rule["trigger_item_id"] = cord_id
				rule["is_trade_evo"] = true
			elif str(rule.get("time_of_day", "")) == "full-moon":
				rule["time_of_day"] = "night"
			out.append(rule)
		elif trig == "spin" and not seen.has("spin"):
			seen["spin"] = true
			out.append({"to_dex": td, "trigger": "level-up", "held_item_in": SWEET_ITEM_IDS.duplicate(), "src_idx": idx, "priority": 0})
		elif trig == "recoil-damage" and not seen.has("recoil"):
			seen["recoil"] = true
			out.append({"to_dex": td, "trigger": "level-up", "min_recoil_damage": maxi(1, int(r.get("minimum_damage_taken", 294))), "src_idx": idx, "priority": 0})
		elif (trig == "strong-style-move" or trig == "use-move") and not seen.has("umove"):
			seen["umove"] = true
			out.append({"to_dex": td, "trigger": "level-up", "used_move_id": int(r.get("used_move_id", 839)), "min_move_count": maxi(1, int(r.get("minimum_move_count", 20))), "src_idx": idx, "priority": 0})
		elif trig == "agile-style-move":
			out.append({"to_dex": td, "trigger": "level-up", "used_move_id": int(r.get("used_move_id", 828)), "min_move_count": maxi(1, int(r.get("minimum_move_count", 20))), "src_idx": idx, "priority": 0})
		elif trig == "three-critical-hits":
			out.append({"to_dex": td, "trigger": "battle-end", "min_crits": 3, "src_idx": idx, "priority": 0})
		elif trig == "take-damage":
			out.append({"to_dex": td, "trigger": "battle-end", "min_damage_taken": maxi(1, int(r.get("minimum_damage_taken", 49))), "src_idx": idx, "priority": 0})
		elif trig == "shed":
			out.append({"to_dex": td, "trigger": "shed", "minimum_level": 20, "src_idx": idx, "priority": 0})
		elif trig == _TRIGGER_808_CANDIES:
			out.append({"to_dex": td, "trigger": "level-up", "minimum_level": 48, "src_idx": idx, "priority": 0})
		elif trig == "tower-of-darkness" or trig == "tower-of-waters":
			out.append({"to_dex": td, "trigger": "trial", "cleared_trial": "darkness" if trig == "tower-of-darkness" else "waters", "src_idx": idx, "priority": 0})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (int(a["priority"]) > int(b["priority"])) if int(a["priority"]) != int(b["priority"]) else (int(a["src_idx"]) < int(b["src_idx"]))
	)
	return out

static func _matches_tod(req_tod: String, ctx: Dictionary) -> bool:
	if req_tod == "": return true
	var cur := str(ctx.get("time_of_day", ctx.get("time_band", "day"))).strip_edges().to_lower()
	if req_tod == "day": return cur == "day" or cur == "dawn"
	if req_tod == "night" or req_tod == "full-moon": return cur == "night" or cur == "dusk"
	return cur == req_tod

static func _matches_gender(req_gid: int, pkmn_gender: int) -> bool:
	# Pack gender_id: 1=female, 2=male; PokemonInstance.gender: 1=male, 2=female.
	return true if req_gid <= 0 else ((pkmn_gender == 2) if req_gid == 1 else (pkmn_gender == 1 if req_gid == 2 else false))

static func _take_bag(bag: Dictionary, iid: int) -> bool:
	if iid <= 0 or bag.is_empty(): return false
	var key: Variant = iid if bag.has(iid) else (str(iid) if bag.has(str(iid)) else null)
	if key != null and int(bag[key]) > 0:
		bag[key] = int(bag[key]) - 1
		return true
	return false

static func _matches_level_up_rule(pokemon: PokemonRef, rule: Dictionary, ctx: Dictionary) -> bool:
	var cdir: String = str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	if int(rule.get("minimum_level", 0)) > 0 and pokemon.level < int(rule["minimum_level"]): return false
	if int(rule.get("held_item_id", 0)) > 0 and pokemon.held_item_id != int(rule["held_item_id"]): return false
	var held_in: Array = rule.get("held_item_in", [])
	if not held_in.is_empty() and not held_in.has(pokemon.held_item_id): return false
	if int(rule.get("minimum_happiness", 0)) > 0 and pokemon.friendship < int(rule["minimum_happiness"]): return false
	if not _matches_tod(str(rule.get("time_of_day", "")), ctx) or not _matches_gender(int(rule.get("gender_id", 0)), pokemon.gender): return false
	if int(rule.get("known_move_id", 0)) > 0 and not MovesServiceRef.knows_move(pokemon, int(rule["known_move_id"])): return false
	var req_mtype := int(rule.get("known_move_type_id", 0))
	if req_mtype > 0:
		var want_t := str(TYPE_ID_TO_NAME.get(req_mtype, ""))
		var ml: Callable = ctx.get("move_lookup", Callable())
		var ok_t := false
		for m in pokemon.moves:
			if m is Dictionary:
				var mid := int((m as Dictionary).get("move_id", 0))
				var md: Dictionary = ml.call(mid) if ml.is_valid() else AssetDBRef.move(mid, cdir)
				if str(md.get("type", "")).to_lower() == want_t:
					ok_t = true
					break
		if not ok_t: return false
	var party: Array = ctx.get("party", [])
	var req_psp := int(rule.get("party_species_id", 0))
	if req_psp > 0:
		var ok_sp := false
		for p in party:
			if p != null and p != pokemon and int(p.dex) == req_psp:
				ok_sp = true
				break
		if not ok_sp: return false
	var req_pt := int(rule.get("party_type_id", 0))
	if req_pt > 0:
		var want_pt := str(TYPE_ID_TO_NAME.get(req_pt, ""))
		var spl: Callable = ctx.get("species_lookup", Callable())
		var ok_pt := false
		for p in party:
			if p == null or p == pokemon: continue
			var psp: Dictionary = spl.call(int(p.dex)) if spl.is_valid() else AssetDBRef.species(int(p.dex), p.effective_form(), cdir)
			for t in psp.get("types", []):
				if str(t).to_lower() == want_pt:
					ok_pt = true
					break
			if ok_pt: break
		if not ok_pt: return false
	if rule.get("relative_physical_stats", null) != null:
		if int(pokemon.stats.get("atk", 0)) <= 0 or int(pokemon.stats.get("def", 0)) <= 0:
			pokemon.recalc_stats(ctx.get("species_data", {}), cdir)
		var atk_v := int(pokemon.stats.get("atk", 0))
		var def_v := int(pokemon.stats.get("def", 0))
		if (1 if atk_v > def_v else (-1 if atk_v < def_v else 0)) != int(rule["relative_physical_stats"]): return false
	if rule.has("personality_bit") and pokemon.personality_bit != int(rule["personality_bit"]): return false
	if bool(rule.get("needs_overworld_rain", false)) and str(ctx.get("zone", "")).to_lower() != "waterfront" and not bool(ctx.get("battle_had_rain", false)) and not bool(ctx.get("is_raining", false)): return false
	if bool(rule.get("turn_upside_down", false)) and not _matches_tod("night", ctx) and not bool(ctx.get("in_distortion_field", false)): return false
	if int(rule.get("min_recoil_damage", 0)) > 0 and pokemon.recoil_damage_taken < int(rule["min_recoil_damage"]): return false
	if int(rule.get("used_move_id", 0)) > 0 and int(rule.get("min_move_count", 0)) > 0 and pokemon.get_used_move_count(int(rule["used_move_id"])) < int(rule["min_move_count"]): return false
	var nmask := int(rule.get("nature_bitmask", 0))
	if nmask > 0 and ((nmask & (1 << pokemon.original_nature)) == 0): return false
	return true

static func check_level_up_evolution(pokemon: PokemonRef, ctx: Dictionary = {}) -> Dictionary:
	if pokemon.held_item_id == ITEM_EVO_BLOCK: return {"can_evolve": false, "blocked_by_item_206": true}
	var cdir: String = str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	for rule in get_kept_rules(pokemon.dex, cdir, ctx.get("evolutions_doc", {})):
		if str(rule.get("trigger", "")) != "level-up" or not _matches_level_up_rule(pokemon, rule, ctx): continue
		var td := int(rule.get("to_dex", 0))
		var consume_held := int(rule.get("held_item_id", 0)) > 0 or not (rule.get("held_item_in", []) as Array).is_empty()
		var shed_dex := 0
		var consume_bag := 0
		if pokemon.dex == 290 and td == 291:
			var p_size := int(ctx["party_size"]) if ctx.has("party_size") else (ctx.get("party", []) as Array).size()
			var bag: Dictionary = ctx.get("bag", {})
			var bqty := int(bag[ITEM_STANDARD_BALL]) if bag.has(ITEM_STANDARD_BALL) else int(bag.get(str(ITEM_STANDARD_BALL), 0))
			if p_size < 6 and (bool(ctx["has_ball_4"]) if ctx.has("has_ball_4") else (bqty > 0)):
				shed_dex = 292
				consume_bag = ITEM_STANDARD_BALL
		return {"can_evolve": true, "to_dex": td, "rule": rule, "consume_held_item": consume_held, "shed_dex": shed_dex, "consume_bag_item": consume_bag}
	return {"can_evolve": false}

static func check_item_evolution(pokemon: PokemonRef, item_id: int, ctx: Dictionary = {}) -> Dictionary:
	if item_id <= 0: return {"can_evolve": false}
	var cdir: String = str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	for rule in get_kept_rules(pokemon.dex, cdir, ctx.get("evolutions_doc", {})):
		if str(rule.get("trigger", "")) != "use-item" or int(rule.get("trigger_item_id", 0)) != item_id: continue
		var req_held := int(rule.get("held_item_id", 0))
		if (req_held > 0 and pokemon.held_item_id != req_held) or not _matches_gender(int(rule.get("gender_id", 0)), pokemon.gender) or not _matches_tod(str(rule.get("time_of_day", "")), ctx):
			continue
		return {"can_evolve": true, "to_dex": int(rule["to_dex"]), "rule": rule, "consume_trigger_item": item_id, "consume_held_item": req_held > 0}
	return {"can_evolve": false}

static func check_battle_end_evolution(pokemon: PokemonRef, battle_counters: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	if pokemon.held_item_id == ITEM_EVO_BLOCK: return {"can_evolve": false, "blocked_by_item_206": true}
	var cdir: String = str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	for rule in get_kept_rules(pokemon.dex, cdir, ctx.get("evolutions_doc", {})):
		if str(rule.get("trigger", "")) != "battle-end": continue
		if int(rule.get("min_crits", 0)) > 0 and int(battle_counters.get("crits_landed_this_battle", 0)) >= int(rule["min_crits"]):
			return {"can_evolve": true, "to_dex": int(rule["to_dex"]), "rule": rule, "consume_held_item": false}
		if int(rule.get("min_damage_taken", 0)) > 0 and pokemon.current_hp > 0 and int(battle_counters.get("damage_taken_without_fainting", 0)) >= int(rule["min_damage_taken"]):
			return {"can_evolve": true, "to_dex": int(rule["to_dex"]), "rule": rule, "consume_held_item": false}
	return {"can_evolve": false}

static func check_trial_evolution(pokemon: PokemonRef, cleared_trial: String, ctx: Dictionary = {}) -> Dictionary:
	var norm := cleared_trial.strip_edges().to_lower()
	if norm == "": return {"can_evolve": false}
	var cdir: String = str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	for rule in get_kept_rules(pokemon.dex, cdir, ctx.get("evolutions_doc", {})):
		if str(rule.get("trigger", "")) == "trial" and str(rule.get("cleared_trial", "")) == norm:
			return {"can_evolve": true, "to_dex": int(rule["to_dex"]), "rule": rule, "consume_held_item": false}
	return {"can_evolve": false}

static func apply_evolution(pokemon: PokemonRef, evo_result: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	if not bool(evo_result.get("can_evolve", false)): return {"evolved": false}
	var cdir: String = str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var from_dex := pokemon.dex
	var to_dex := int(evo_result.get("to_dex", 0))
	if to_dex <= 0: return {"evolved": false}
	var old_max_hp := pokemon.get_max_hp({}, cdir)
	var consumed_held := 0
	if bool(evo_result.get("consume_held_item", false)) and pokemon.held_item_id > 0:
		consumed_held = pokemon.held_item_id
		pokemon.held_item_id = 0
	var bag: Dictionary = ctx.get("bag", {})
	var trig_item := int(evo_result.get("consume_trigger_item", 0))
	if trig_item > 0: _take_bag(bag, trig_item)
	var bag_item := int(evo_result.get("consume_bag_item", 0))
	var bag_consumed := bag_item if (bag_item > 0 and _take_bag(bag, bag_item)) else 0
	pokemon.dex = to_dex
	var sp: Dictionary = ctx.get("to_species_data", {})
	if sp.is_empty(): sp = AssetDBRef.species(to_dex, pokemon.effective_form(), cdir)
	var abs_arr: Array = sp.get("abilities", [])
	if pokemon.ability_slot == 2 and int(sp.get("hidden_ability_id", 0)) > 0:
		pokemon.ability_id = int(sp["hidden_ability_id"])
	elif pokemon.ability_slot >= 0 and pokemon.ability_slot < abs_arr.size():
		pokemon.ability_id = int(abs_arr[pokemon.ability_slot])
	elif not abs_arr.is_empty():
		pokemon.ability_slot = 0
		pokemon.ability_id = int(abs_arr[0])
	var new_stats := pokemon.recalc_stats(sp, cdir)
	if pokemon.current_hp > 0:
		var nmh := int(new_stats.get("hp", old_max_hp))
		pokemon.current_hp = mini(nmh, pokemon.current_hp + maxi(0, nmh - old_max_hp))
	var shed_pkmn: PokemonRef = null
	if int(evo_result.get("shed_dex", 0)) == 292:
		shed_pkmn = PokemonRef.from_dict(pokemon.to_dict())
		shed_pkmn.uid = "%s_shed292" % pokemon.uid
		shed_pkmn.dex = 292
		shed_pkmn.gender = 0
		shed_pkmn.held_item_id = 0
		shed_pkmn.ball_item_id = ITEM_STANDARD_BALL
		var spl292: Callable = ctx.get("species_lookup", Callable())
		var sp292: Dictionary = spl292.call(292) if spl292.is_valid() else AssetDBRef.species(292, "", cdir)
		var a292: Array = sp292.get("abilities", [])
		shed_pkmn.ability_slot = 0
		shed_pkmn.ability_id = int(a292[0]) if not a292.is_empty() else 25
		shed_pkmn.recalc_stats(sp292, cdir)
		shed_pkmn.current_hp = 1
	var mids: Array[int] = []
	for e in MovesServiceRef.get_effective_learnset(to_dex, pokemon.effective_form(), cdir, ctx.get("to_learnset", [])):
		if e is Dictionary and (int((e as Dictionary).get("level", -1)) == 0 or int((e as Dictionary).get("level", -1)) == pokemon.level):
			mids.append(int((e as Dictionary).get("move_id", 0)))
	var mres := MovesServiceRef.learn_from_entries(pokemon, mids, ctx.get("move_lookup", Callable()), cdir)
	return {
		"evolved": true, "from_dex": from_dex, "to_dex": to_dex, "consumed_held_item": consumed_held,
		"consumed_trigger_item": trig_item, "consumed_bag_item": bag_consumed, "shed_pokemon": shed_pkmn,
		"learned_moves": mres["learned_moves"], "pending_moves": mres["pending_moves"],
	}

static func compute_reachability(seed_pool: Array = [], cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, evolutions_doc: Dictionary = {}) -> Dictionary:
	var tables := SpawnDirectorRef.get_spawn_tables()
	var seeds: Array = seed_pool if not seed_pool.is_empty() else tables.get("non_legendary_field_pool", [])
	var targets: Array = tables.get("evolvable_from_wild_dex", [])
	var reached := {}
	var queue: Array[int] = []
	for s in seeds:
		var d := int(s)
		if not reached.has(d):
			reached[d] = true
			queue.append(d)
	var qi := 0
	while qi < queue.size():
		var cur := queue[qi]
		qi += 1
		for rule in get_kept_rules(cur, cache_dir, evolutions_doc):
			var nxt := int(rule.get("to_dex", 0))
			if nxt > 0 and not reached.has(nxt):
				reached[nxt] = true
				queue.append(nxt)
	var unreachable: Array[int] = []
	var reached_targets := 0
	for t in targets:
		if reached.has(int(t)): reached_targets += 1
		else: unreachable.append(int(t))
	var all_r: Array[int] = []
	for k in reached.keys(): all_r.append(int(k))
	all_r.sort()
	return {"seed_count": seeds.size(), "target_count": targets.size(), "reached_target_count": reached_targets, "unreachable": unreachable, "reached_all": all_r}
