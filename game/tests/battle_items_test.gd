extends Node

# Unit tests for Slice 10a–11b held-item machinery, item meta, item moves, crowned start,
# eat_item & berries, Mega Evolution gates, and move #118 pool (Items 114–117), verified on
# pokemon-showdown@0.11.11 (sim/pokemon.ts:885-892,1773-1912; sim/battle.ts:1131-1136,1674,
# 2371-2376,2675-2677,2710-2712; sim/battle-actions.ts:1869-1916; data/conditions.ts:324-363,
# 852-939; data/items.ts:1864-1884,2041-2066; data/moves.ts:5734,9962,11843-11852,19859).
# CI-safe synthetic data.

const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const MovesBatchERef := preload("res://battle/effects/moves_batch_e.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")

const ITEM_META_PATH: String = "res://config/battle_item_meta_gen8.json"
const MOVE_META_PATH: String = "res://config/battle_move_meta_gen8.json"
const EXPECTED_FLAGS: Array[String] = ["berry", "choice", "gem", "ignore_klutz"]
const OVERLAY_ONLY_IDS: Array[int] = [193, 195, 200, 201, 205, 206, 208, 296, 297, 616]
const PATCHED_NFE_SPECIES: Array[int] = [83, 122, 211, 217, 222, 234, 264, 550, 808]
const ITEM160_BERRIES_NG: Dictionary = {
	141: [80, "steel"], 142: [90, "fire"], 143: [90, "water"], 144: [90, "electric"], 145: [90, "grass"],
	146: [90, "ice"], 147: [90, "fighting"], 148: [90, "poison"], 149: [90, "ground"], 150: [90, "flying"],
	151: [90, "psychic"], 152: [90, "bug"], 153: [90, "rock"], 154: [90, "ghost"], 155: [90, "dragon"],
	156: [90, "dark"], 157: [90, "steel"], 158: [100, "fire"], 159: [100, "water"], 160: [100, "electric"],
}

var _species_overrides: Dictionary = {}


func _synth_species(dex: int) -> Dictionary:
	var cfg: Dictionary = _species_overrides.get(dex, {})
	var out := {
		"dex": int(cfg.get("dex", dex)),
		"base_stats": {"hp": int(cfg.get("hp", 100)), "atk": int(cfg.get("atk", 100)), "def": int(cfg.get("def", 100)), "spa": int(cfg.get("spa", 100)), "spd": int(cfg.get("spd", 100)), "spe": int(cfg.get("spe", 100))},
		"types": cfg.get("types", ["psychic"]), "weight_hg": int(cfg.get("weight_hg", 500)),
	}
	for k in ["nfe", "pokemon_id", "species_dex", "abilities", "ability_id", "form_identifier", "mega_forms"]:
		if cfg.has(k): out[k] = cfg[k]
	return out


func _synth_move(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		55: return {"id": 55, "effect_type": "Move", "type": "water", "damage_class": "special", "power": 40, "accuracy": 100, "pp": 25, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		118: return {"id": 118, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}
		271: return {"id": 271, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		282: return {"id": 282, "effect_type": "Move", "type": "dark", "damage_class": "physical", "power": 65, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		363: return {"id": 363, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 0, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		365: return {"id": 365, "effect_type": "Move", "type": "flying", "damage_class": "physical", "power": 60, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		373: return {"id": 373, "effect_type": "Move", "type": "dark", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "volatile": "cond_373", "flags": ["protect", "reflectable", "mirror"], "meta": {"crit_rate": 0}}
		374: return {"id": 374, "effect_type": "Move", "type": "dark", "damage_class": "physical", "power": 0, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		377: return {"id": 377, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 15, "priority": 0, "target": "allAdjacentFoes", "volatile": "cond_377", "flags": ["protect", "reflectable", "mirror"], "meta": {"crit_rate": 0}}
		442: return {"id": 442, "effect_type": "Move", "type": "steel", "damage_class": "physical", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		450: return {"id": 450, "effect_type": "Move", "type": "bug", "damage_class": "physical", "power": 60, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		478: return {"id": 478, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "all", "pseudo_weather": "cond_478", "flags": ["mirror"], "meta": {"crit_rate": 0}}
		510: return {"id": 510, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 60, "accuracy": 100, "pp": 15, "priority": 0, "target": "allAdjacentFoes", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		562: return {"id": 562, "effect_type": "Move", "type": "poison", "damage_class": "special", "power": 120, "accuracy": 90, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		620: return {"id": 620, "effect_type": "Move", "type": "flying", "damage_class": "physical", "power": 120, "accuracy": 100, "pp": 5, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		747: return {"id": 747, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "flags": ["snatch"], "meta": {"crit_rate": 0}}
		752: return {"id": 752, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "all", "flags": ["bypasssub"], "meta": {"crit_rate": 0}}
		781: return {"id": 781, "effect_type": "Move", "type": "steel", "damage_class": "physical", "power": 100, "accuracy": 100, "pp": 5, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		782: return {"id": 782, "effect_type": "Move", "type": "steel", "damage_class": "physical", "power": 100, "accuracy": 100, "pp": 5, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle(rng: RefCounted = null) -> RefCounted:
	var r: RefCounted = rng if rng != null else BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0, "confusion_turns": 3, "confusion_self_hit": "never"})
	return BattleStateRef.new(r, AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _has_static(scr: GDScript, mname: String) -> bool:
	return scr.get_script_method_list().any(func(m): return str(m.get("name", "")) == mname)


func _case_item_meta_schema() -> String:
	if not FileAccess.file_exists(ITEM_META_PATH): return "missing %s" % ITEM_META_PATH
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(ITEM_META_PATH))
	if not (doc is Dictionary): return "invalid JSON in %s" % ITEM_META_PATH
	var d: Dictionary = doc
	if str(d.get("oracle_package", "")) != "pokemon-showdown" or str(d.get("oracle_version", "")) != "0.11.11" or str(d.get("generator_sha256", "")).length() != 64 or int(d.get("schema_version", 0)) != 1 or int(d.get("item_count", 0)) != 292:
		return "invalid header metadata"
	var fn_map: Variant = d.get("flag_names", null)
	var items_map: Variant = d.get("items", null)
	if not (fn_map is Dictionary) or (fn_map as Dictionary).size() != EXPECTED_FLAGS.size() or not (items_map is Dictionary) or (items_map as Dictionary).size() != 292:
		return "flag_names or items size mismatch"
	for fl in EXPECTED_FLAGS:
		if not (fn_map as Dictionary).has(fl): return "flag_names missing %s" % fl
	for omit_id in [889, 890, 891, 892]:
		if (items_map as Dictionary).has(str(omit_id)): return "non-held item #%d present" % omit_id
	var c := {"overlay": 0, "berry": 0, "gem": 0, "choice": 0, "ignore_klutz": 0, "mega": 0, "plate": 0, "memory": 0, "drive": 0}
	for k in (items_map as Dictionary).keys():
		var e: Dictionary = (items_map as Dictionary)[k]
		if bool(e.get("overlay_only", false)):
			c["overlay"] += 1
			if str(e.get("source", "")) != "bulbapedia" or not OVERLAY_ONLY_IDS.has(int(k)): return "bad overlay_only #%s" % str(k)
		for fl in (e.get("flags", []) as Array):
			if not EXPECTED_FLAGS.has(str(fl)): return "item #%s unknown flag %s" % [str(k), str(fl)]
			c[str(fl)] += 1
		if e.has("mega"): c["mega"] += 1
		if e.has("plate_type"): c["plate"] += 1
		if e.has("memory_type"): c["memory"] += 1
		if e.has("drive_type"): c["drive"] += 1
	if c != {"overlay": 10, "berry": 67, "gem": 18, "choice": 3, "ignore_klutz": 7, "mega": 47, "plate": 17, "memory": 17, "drive": 4}:
		return "item meta counts mismatch: %s" % str(c)
	var e43: Dictionary = (items_map as Dictionary).get("43", {})
	if e43.is_empty() or not (e43.get("flags", []) as Array).is_empty() or int((e43.get("fling", {}) as Dictionary).get("power", 0)) != 30:
		return "item 43 meta mismatch: %s" % str(e43)
	for bid_v in ITEM160_BERRIES_NG.keys():
		var bid: int = int(bid_v)
		var be: Dictionary = (items_map as Dictionary).get(str(bid), {})
		var ng: Dictionary = be.get("natural_gift", {})
		var fl: Dictionary = be.get("fling", {})
		var exp_ng: Array = ITEM160_BERRIES_NG[bid]
		if be.get("flags", []) != ["berry"] or int(fl.get("power", 0)) != 10 or str(fl.get("effect", "")) != "eaten" or int(ng.get("power", 0)) != int(exp_ng[0]) or str(ng.get("type", "")) != str(exp_ng[1]):
			return "berry %d meta mismatch: %s" % [bid, str(be)]
	if ((items_map as Dictionary)["193"] as Dictionary).has("fling"): return "item 193 must have no fling"
	for row in [[195, 10], [296, 10], [297, 10], [200, 30], [201, 30], [205, 30], [206, 30], [208, 30], [616, 30]]:
		if int((((items_map as Dictionary)[str(row[0])] as Dictionary).get("fling", {}) as Dictionary).get("power", 0)) != int(row[1]):
			return "overlay item %d fling power != %d" % [int(row[0]), int(row[1])]
	var adb_scr: GDScript = AssetDBRef
	if not _has_static(adb_scr, "item_meta") or not _has_static(adb_scr, "item_has_flag"): return "AssetDB missing item_meta/item_has_flag"
	if str((adb_scr.call("item_meta", 275) as Dictionary).get("plate_type", "")) != "fire" or not bool(adb_scr.call("item_has_flag", 197, "choice")) or not bool(adb_scr.call("item_has_flag", 192, "ignore_klutz")) or bool(adb_scr.call("item_has_flag", 211, "choice")):
		return "AssetDB item_meta/item_has_flag mismatch"
	var mdoc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MOVE_META_PATH))
	var pool118: int = 0
	for mv in (mdoc.get("moves", {}) as Dictionary).values():
		if mv is Dictionary and (mv as Dictionary).get("flags", []).has("called_by_118") and not bool((mv as Dictionary).get("unavailable_in_gen8", false)): pool118 += 1
	return "" if pool118 == 553 else ("move #118 Gen 8 pool got=%d exp=553" % pool118)


func _case_take_item_event_order() -> String:
	# Showdown sim/pokemon.ts:1856-1871: TakeItem -> clear -> End -> AfterTakeItem; false blocks End & AfterTakeItem.
	_species_overrides = {9901: {"types": ["psychic"]}, 9902: {"types": ["psychic"]}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 35, "moves": [150]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	if not p0.has_method("take_item"): return "BattlerState missing take_item"
	var log: Array[String] = []
	var block := [true]
	b.event_core.register_effect("item:9901", {"id": "item:9901", "effect_type": "Item", "item_id": 9901, "callbacks": {
		"onTakeItem": func(_ctx: Dictionary):
			log.append("TakeItem")
			return false if block[0] else true,
		"onEnd": func(_ctx: Dictionary): log.append("End"),
	}})
	b.event_core.register_effect("ability:9991", {"id": "ability:9991", "effect_type": "Ability", "callbacks": {"onAfterTakeItem": func(_ctx: Dictionary): log.append("AfterTakeItem")}})
	p0.set("ability_id", 9991); p0.set("item_id", 9901); p0.set("item_state", {"id": "item:9901", "target_kind": "pokemon"})
	var blk: Variant = p0.call("take_item", p1)
	if not (blk is bool and not bool(blk)) or int(p0.get("item_id")) != 9901 or log != ["TakeItem"]:
		return "blocked take_item mismatch: ret=%s item=%d log=%s" % [str(blk), int(p0.get("item_id")), str(log)]
	log.clear(); block[0] = false
	var taken: Variant = p0.call("take_item", p1)
	if not (taken is Dictionary) or int((taken as Dictionary).get("item_id", 0)) != 9901 or int(p0.get("item_id")) != 0 or log != ["TakeItem", "End", "AfterTakeItem"]:
		return "allowed take_item mismatch: ret=%s item=%d log=%s" % [str(taken), int(p0.get("item_id")), str(log)]
	return ""


func _case_set_item_ends_old_before_new() -> String:
	# Showdown sim/pokemon.ts:1873-1894: update item_id & fresh item_state, End old item, Start new item; clear_item -> set_item(0).
	_species_overrides = {9901: {"types": ["psychic"]}, 9902: {"types": ["psychic"]}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 35, "moves": [150]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
	var p0: Object = b.sides[0].active_battler()
	if not p0.has_method("set_item"): return "BattlerState missing set_item"
	var log: Array[String] = []
	b.event_core.register_effect("item:9902", {"id": "item:9902", "effect_type": "Item", "item_id": 9902, "callbacks": {"onStart": func(_ctx: Dictionary): log.append("Start:9902"), "onEnd": func(ctx: Dictionary): log.append("End:9902@%d" % int((ctx["target"] as Object).get("item_id")))}})
	b.event_core.register_effect("item:9903", {"id": "item:9903", "effect_type": "Item", "item_id": 9903, "callbacks": {"onStart": func(_ctx: Dictionary): log.append("Start:9903"), "onEnd": func(_ctx: Dictionary): log.append("End:9903")}})
	if not bool(p0.call("set_item", 9902)): return "set_item(9902) failed"
	var ord1: int = int((p0.get("item_state") as Dictionary).get("effect_order", -1))
	if not bool(p0.call("set_item", 9903)): return "set_item(9903) failed"
	var ord2: int = int((p0.get("item_state") as Dictionary).get("effect_order", -1))
	if log != ["Start:9902", "End:9902@9903", "Start:9903"] or int(p0.get("item_id")) != 9903 or ord2 <= ord1:
		return "set_item mismatch: log=%s item=%d ord=%d->%d" % [str(log), int(p0.get("item_id")), ord1, ord2]
	p0.call("clear_item")
	return "" if (int(p0.get("item_id")) == 0 and log == ["Start:9902", "End:9902@9903", "Start:9903", "End:9903"]) else ("clear_item mismatch: log=%s" % str(log))


func _case_use_item_fields_and_order() -> String:
	# Showdown sim/pokemon.ts:1816-1855 & sim/battle.ts:1674: UseItem -> Use -> last_item_id/used_item_this_turn -> AfterUseItem; reset next turn.
	_species_overrides = {9901: {"types": ["psychic"]}, 9902: {"types": ["psychic"]}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 35, "moves": [150]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
	var p0: Object = b.sides[0].active_battler()
	if not p0.has_method("use_item"): return "BattlerState missing use_item"
	var log: Array[String] = []
	var block := [true]
	b.event_core.register_effect("item:9904", {"id": "item:9904", "effect_type": "Item", "item_id": 9904, "callbacks": {"onUse": func(ctx: Dictionary): log.append("Use@%d" % int((ctx["target"] as Object).get("item_id")))}})
	b.event_core.register_effect("ability:9992", {"id": "ability:9992", "effect_type": "Ability", "callbacks": {
		"onUseItem": func(_ctx: Dictionary):
			log.append("UseItem")
			return false if block[0] else true,
		"onAfterUseItem": func(ctx: Dictionary):
			var t: Object = ctx["target"]
			log.append("AfterUseItem@%d/%d/%s" % [int(t.get("item_id")), int(t.get("last_item_id")), str(bool(t.get("used_item_this_turn")))]),
	}})
	p0.set("ability_id", 9992); p0.set("item_id", 9904); p0.set("item_state", {"id": "item:9904", "target_kind": "pokemon"})
	if bool(p0.call("use_item")) or int(p0.get("item_id")) != 9904 or bool(p0.get("used_item_this_turn")) or log != ["UseItem"]:
		return "blocked use_item mismatch: log=%s" % str(log)
	log.clear(); block[0] = false
	if not bool(p0.call("use_item")): return "use_item returned false"
	if log != ["UseItem", "Use@9904", "AfterUseItem@0/9904/true"] or int(p0.get("item_id")) != 0 or int(p0.get("last_item_id")) != 9904 or not bool(p0.get("used_item_this_turn")):
		return "allowed use_item mismatch: log=%s last=%d" % [str(log), int(p0.get("last_item_id"))]
	b.make_choices("move 1", "move 1")
	return "" if not bool(p0.get("used_item_this_turn")) else "used_item_this_turn not reset after turn"


func _case_ignoring_item_flags_and_rooms() -> String:
	# Showdown sim/pokemon.ts:885-892: inactive, cond_373, cond_478, ability #103 (except ignore_klutz unless move #374 arg is true).
	_species_overrides = {9901: {"types": ["psychic"]}, 9902: {"types": ["psychic"]}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 35, "item_id": 211, "moves": [150]}, {"dex": 9901, "level": 50, "ability_id": 35, "item_id": 211, "moves": [150]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
	var p0: Object = b.sides[0].active_battler()
	if not bool(b.sides[0].pokemon[1].call("ignoring_item")): return "benched pokemon should ignore item"
	for row in [
		[211, 35, false, false, false, false], [211, 103, false, false, false, true],
		[211, 35, true, false, false, true], [211, 35, false, true, false, true],
		[192, 103, false, false, false, false], [192, 103, false, false, true, true],
		[192, 103, true, false, false, true], [192, 103, false, true, false, true],
	]:
		p0.set("item_id", int(row[0])); p0.set("ability_id", int(row[1]))
		var vols: Dictionary = p0.get("volatiles")
		if bool(row[2]): vols["cond_373"] = {"id": "cond_373"}
		else: vols.erase("cond_373")
		var pw: Dictionary = b.field.pseudo_weather
		if bool(row[3]): pw["cond_478"] = {"id": "cond_478", "duration": 5}
		else: pw.erase("cond_478")
		var got: bool = bool(p0.call("ignoring_item", true)) if bool(row[4]) else bool(p0.call("ignoring_item"))
		if got != bool(row[5]): return "ignoring_item case %s got=%s exp=%s" % [str(row), str(got), str(row[5])]
	return ""


func _case_sp493_plate_type_with_and_without_ab121() -> String:
	# Showdown data/conditions.ts:852-880 verified on pokemon-showdown@0.11.11.
	_species_overrides = {493: {"hp": 120, "atk": 120, "def": 120, "spa": 120, "spd": 120, "spe": 120, "types": ["normal"]}, 773: {"hp": 95, "atk": 95, "def": 95, "spa": 95, "spd": 95, "spe": 95, "types": ["normal"]}, 9902: {"types": ["normal"]}}
	for row in [
		[493, 121, 275, false, ["fire"]], [493, 121, 277, false, ["electric"]], [493, 121, 0, false, ["normal"]],
		[493, 35, 275, false, ["normal"]], [493, 121, 275, true, ["normal"]], [773, 225, 910, false, ["fire"]], [773, 35, 910, false, ["normal"]],
	]:
		var b := _make_battle()
		b.setup_sides([{"dex": int(row[0]), "level": 50, "ability_id": int(row[1]), "item_id": int(row[2]), "moves": [150]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
		var p0: Object = b.sides[0].active_battler()
		if bool(row[3]): p0.set("transformed", true)
		if p0.call("get_types") != row[4]: return "species #%d ab=%d item=%d tf=%s got=%s exp=%s" % [int(row[0]), int(row[1]), int(row[2]), str(row[3]), str(p0.call("get_types")), str(row[4])]
	return ""


func _case_item_581_on_patched_nfe_species() -> String:
	# Showdown data/items.ts:1864-1884 + pack evolves_from_dex verified on pokemon-showdown@0.11.11:
	#   Synthetic base-100 L50 Psychic (HP 175) hit by #33 & #55 w/ 581: nfe=true -> 162/149; nfe=false -> 156/137.
	var adb_scr: GDScript = AssetDBRef
	if not _has_static(adb_scr, "is_nfe"): return "AssetDB missing is_nfe"
	var tmp_dir := "user://test/item_nfe_pack"
	var data_dir := tmp_dir.path_join("data")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(data_dir))
	var sp_f := FileAccess.open(data_dir.path_join("species.json"), FileAccess.WRITE)
	sp_f.store_string(JSON.stringify({"species": {"217": {"dex": 217, "evolves_from_dex": 216}, "901": {"dex": 901, "evolves_from_dex": 217}, "143": {"dex": 143, "evolves_from_dex": 446}}}))
	sp_f.close()
	AssetDBRef.clear_memory_cache()
	var nfe_217: bool = bool(adb_scr.call("is_nfe", 217, tmp_dir))
	var nfe_143: bool = bool(adb_scr.call("is_nfe", 143, tmp_dir))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(data_dir.path_join("species.json")))
	AssetDBRef.clear_memory_cache()
	if not nfe_217 or nfe_143: return "synthetic AssetDB.is_nfe mismatch: 217=%s 143=%s" % [str(nfe_217), str(nfe_143)]

	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 217: {"types": ["psychic"], "spe": 90, "nfe": true}, 143: {"types": ["psychic"], "spe": 90, "nfe": false}}
	for row in [[217, 162, 149], [143, 156, 137]]:
		var b := _make_battle()
		b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 35, "moves": [33, 55]}], [{"dex": int(row[0]), "level": 50, "ability_id": 35, "item_id": 581, "moves": [150]}])
		var hp1: int = int(b.make_choices("move 1", "move 1")["sides"][1]["active"]["hp"])
		var hp2: int = int(b.make_choices("move 2", "move 1")["sides"][1]["active"]["hp"])
		if hp1 != int(row[1]) or hp2 != int(row[2]): return "item 581 dex=%d got hp=%d/%d exp=%d/%d" % [int(row[0]), hp1, hp2, int(row[1]), int(row[2])]

	if AssetDBRef.is_data_ready():
		for pdex in PATCHED_NFE_SPECIES:
			if not bool(adb_scr.call("is_nfe", pdex)): return "local AssetDB.is_nfe(%d) false" % pdex
		if bool(adb_scr.call("is_nfe", 143)): return "local AssetDB.is_nfe(143) true"
		for r in [[217, 149, 133], [143, 209, 191]]:
			var br := BattleStateRef.new(BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0}))
			br.setup_sides([{"dex": 151, "level": 50, "ability_id": 35, "moves": [33, 55]}], [{"dex": int(r[0]), "level": 50, "ability_id": 35, "item_id": 581, "moves": [150]}])
			var rhp1: int = int(br.make_choices("move 1", "move 1")["sides"][1]["active"]["hp"])
			var rhp2: int = int(br.make_choices("move 2", "move 1")["sides"][1]["active"]["hp"])
			if rhp1 != int(r[1]) or rhp2 != int(r[2]): return "real item 581 dex=%d got=%d/%d exp=%d/%d" % [int(r[0]), rhp1, rhp2, int(r[1]), int(r[2])]
	return ""


func _case_move_271_event_order() -> String:
	# Showdown data/moves.ts:19859-19890: onTryImmunity (#60), then target.takeItem -> source.takeItem
	# -> singleEvent(TakeItem, myItem, target) -> singleEvent(TakeItem, yourItem, source)
	# -> target.setItem(myItem) -> source.setItem(yourItem); blocked singleEvent rolls both back.
	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["normal"], "spe": 90}}
	var b := _make_battle()
	b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 35, "moves": [271]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[1].active_battler()
	var log: Array[String] = []
	var block_9911_on_p1 := [false]
	var sidx := func(ctx: Dictionary) -> int: return int((ctx["target"] as Object).get("side").get("id"))
	b.event_core.register_effect("item:9911", {"id": "item:9911", "effect_type": "Item", "item_id": 9911, "callbacks": {
		"onTakeItem": func(ctx: Dictionary):
			var si: int = sidx.call(ctx); log.append("Take:9911@%d" % si)
			return false if (block_9911_on_p1[0] and si == 1) else true,
		"onEnd": func(ctx: Dictionary): log.append("End:9911@%d" % sidx.call(ctx)),
		"onStart": func(ctx: Dictionary): log.append("Start:9911@%d" % sidx.call(ctx)),
	}})
	b.event_core.register_effect("item:9912", {"id": "item:9912", "effect_type": "Item", "item_id": 9912, "callbacks": {
		"onTakeItem": func(ctx: Dictionary): log.append("Take:9912@%d" % sidx.call(ctx)); return true,
		"onEnd": func(ctx: Dictionary): log.append("End:9912@%d" % sidx.call(ctx)),
		"onStart": func(ctx: Dictionary): log.append("Start:9912@%d" % sidx.call(ctx)),
	}})
	b.event_core.register_effect("ability:9993", {"id": "ability:9993", "effect_type": "Ability", "callbacks": {"onAfterTakeItem": func(ctx: Dictionary): log.append("AfterTake@%d" % sidx.call(ctx))}})
	p0.set("ability_id", 9993); p1.set("ability_id", 9993)
	p0.set("item_id", 9911); p0.set("item_state", {"id": "item:9911", "target_kind": "pokemon"})
	p1.set("item_id", 9912); p1.set("item_state", {"id": "item:9912", "target_kind": "pokemon"})
	b.make_choices("move 1", "move 1")
	var exp_order: Array[String] = ["Take:9912@1", "End:9912@1", "AfterTake@1", "Take:9911@0", "End:9911@0", "AfterTake@0", "Take:9911@1", "Take:9912@0", "Start:9911@1", "Start:9912@0"]
	if log != exp_order or int(p0.get("item_id")) != 9912 or int(p1.get("item_id")) != 9911:
		return "swap order/items mismatch: items=%d/%d log=%s" % [int(p0.get("item_id")), int(p1.get("item_id")), str(log)]
	# Rollback when target cannot receive myItem (singleEvent TakeItem returns false)
	log.clear(); block_9911_on_p1[0] = true
	p0.set("item_id", 9911); p0.set("item_state", {"id": "item:9911", "target_kind": "pokemon"})
	p1.set("item_id", 9912); p1.set("item_state", {"id": "item:9912", "target_kind": "pokemon"})
	var snap_rb: Dictionary = b.make_choices("move 1", "move 1")
	if int(p0.get("item_id")) != 9911 or int(p1.get("item_id")) != 9912 or not bool((snap_rb["action_order"][0] as Dictionary).get("failed", false)):
		return "rollback mismatch: items=%d/%d act=%s" % [int(p0.get("item_id")), int(p1.get("item_id")), str(snap_rb["action_order"])]
	# Ability #60 blocks #271 at onTryImmunity before any TakeItem runs
	log.clear(); block_9911_on_p1[0] = false; p1.set("ability_id", 60); p1.set("ability_state", {"id": "ability:60", "target_kind": "pokemon"})
	var snap_imm: Dictionary = b.make_choices("move 1", "move 1")
	if not log.is_empty() or not bool((snap_imm["action_order"][0] as Dictionary).get("immune", false)):
		return "ability #60 immunity mismatch: log=%s act=%s" % [str(log), str(snap_imm["action_order"])]
	return ""


func _case_move_282_boost_removable_only() -> String:
	# Showdown data/moves.ts:9962 verified on pokemon-showdown@0.11.11: base-100 L50 Psychic #282 vs Normal (HP 175):
	#   no item / unremovable (275 on #493, 695 on #94, 1161 on #888) -> hp=145 (dmg 30, 1.0x);
	#   removable (219, 695 on #9902, or 219 under #60) -> hp=131 (dmg 44, 1.5x).
	_species_overrides = {
		9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["normal"], "spe": 90},
		493: {"types": ["normal"], "spe": 90}, 94: {"types": ["normal"], "spe": 90},
		888: {"types": ["normal"], "spe": 90}, 10188: {"dex": 888, "pokemon_id": 10188, "types": ["normal"], "spe": 90, "abilities": [35]},
	}
	for row in [
		[9902, 35, 0, 145, 0], [9902, 35, 219, 131, 0], [9902, 60, 219, 131, 219],
		[493, 35, 275, 145, 275], [94, 35, 695, 145, 695], [9902, 35, 695, 131, 0], [888, 35, 1161, 145, 1161],
	]:
		var b := _make_battle()
		b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 35, "moves": [282]}], [{"dex": int(row[0]), "level": 50, "ability_id": int(row[1]), "item_id": int(row[2]), "moves": [150]}])
		var act1: Dictionary = b.make_choices("move 1", "move 1")["sides"][1]["active"]
		if int(act1["hp"]) != int(row[3]) or int(act1["item_id"]) != int(row[4]):
			return "move #282 case %s got hp=%d item=%d" % [str(row), int(act1["hp"]), int(act1["item_id"])]
	return ""


func _case_move_374_power_from_meta() -> String:
	# Showdown data/moves.ts:5734 verified on pokemon-showdown@0.11.11: base-100 L50 Psychic #374 vs Normal (HP 175):
	#   211 (10 BP)->169; 250 (30 BP+brn)->150; 222 (70 BP+psn)->122; 255 (130 BP)->116; 193/1161/192+#103->fail (175).
	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["normal"], "spe": 90}}
	for row in [
		[211, 35, 169, 0, 0, 211, false], [250, 35, 150, 4, 0, 250, false], [222, 35, 122, 5, 0, 222, false],
		[255, 35, 116, 0, 0, 255, false], [193, 35, 175, 0, 193, 0, true], [1161, 35, 175, 0, 1161, 0, true],
		[192, 103, 175, 0, 192, 0, true],
	]:
		var b := _make_battle()
		b.setup_sides([{"dex": 9901, "level": 50, "ability_id": int(row[1]), "item_id": int(row[0]), "moves": [374]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
		var snap: Dictionary = b.make_choices("move 1", "move 1")
		var p0: Object = b.sides[0].active_battler()
		var act1: Dictionary = snap["sides"][1]["active"]
		var failed: bool = false
		for a_v in (snap["action_order"] as Array):
			if a_v is Dictionary and int((a_v as Dictionary).get("side", -1)) == 0 and str((a_v as Dictionary).get("kind", "")) == "move":
				failed = bool((a_v as Dictionary).get("failed", false)); break
		if int(act1["hp"]) != int(row[2]) or int(act1["status"]) != int(row[3]) or int(p0.get("item_id")) != int(row[4]) or int(p0.get("last_item_id")) != int(row[5]) or failed != bool(row[6]):
			return "move #374 case %s got hp=%d st=%d item=%d last=%d fail=%s" % [str(row), int(act1["hp"]), int(act1["status"]), int(p0.get("item_id")), int(p0.get("last_item_id")), str(failed)]
	return ""


func _case_crowned_move_swap_pp() -> String:
	# Showdown data/conditions.ts:882-939 & sim/battle.ts:2371-2376 verified on pokemon-showdown@0.11.11:
	#   #888+1161 -> 10188 (#442->#781), #889+1162 -> 10189 (#442->#782); PP = 5*(5+pp_ups)/5 = 5/6/7/8.
	_species_overrides = {
		888: {"types": ["fairy"], "abilities": [234]}, 889: {"types": ["fighting"], "abilities": [235]},
		10188: {"dex": 888, "species_dex": 888, "pokemon_id": 10188, "form_identifier": "crowned", "types": ["fairy", "steel"], "abilities": [234], "atk": 170, "spe": 148},
		10189: {"dex": 889, "species_dex": 889, "pokemon_id": 10189, "form_identifier": "crowned", "types": ["fighting", "steel"], "abilities": [235], "def": 145, "spe": 128},
		9902: {"types": ["normal"]},
	}
	for ups in [0, 1, 2, 3]:
		var b := _make_battle()
		b.setup_sides(
			[{"dex": 888, "level": 50, "ability_id": 234, "item_id": 1161, "moves": [442, 33], "pp_ups": [ups, 0]}],
			[{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}, {"dex": 889, "level": 50, "ability_id": 235, "item_id": 1162, "moves": [442, 33], "pp_ups": [ups, 0]}]
		)
		var p0: Object = b.sides[0].active_battler()
		var p1b: Object = b.sides[1].pokemon[1]
		var exp_pp: int = 5 + ups
		var m0: Dictionary = (p0.get("moves") as Array)[0]
		var m1: Dictionary = (p1b.get("moves") as Array)[0]
		if int(p0.get("pokemon_id")) != 10188 or int(p0.get("base_pokemon_id")) != 10188 or int(m0["move_id"]) != 781 or int(m0["pp"]) != exp_pp or int(m0["max_pp"]) != exp_pp:
			return "crowned #888 ups=%d mismatch: pid=%d/%d mv=%s" % [ups, int(p0.get("pokemon_id")), int(p0.get("base_pokemon_id")), str(m0)]
		if int(p1b.get("pokemon_id")) != 10189 or int(p1b.get("base_pokemon_id")) != 10189 or int(m1["move_id"]) != 782 or int(m1["pp"]) != exp_pp or int(m1["max_pp"]) != exp_pp:
			return "crowned bench #889 ups=%d mismatch: pid=%d/%d mv=%s" % [ups, int(p1b.get("pokemon_id")), int(p1b.get("base_pokemon_id")), str(m1)]
	# Without item 1161/1162, #888/#889 stay uncrowned and keep #442 (with its own PP Ups: 15*(5+3)/5 = 24)
	var bu := _make_battle()
	bu.setup_sides([{"dex": 888, "level": 50, "ability_id": 234, "item_id": 0, "moves": [442], "pp_ups": [3]}], [{"dex": 889, "level": 50, "ability_id": 235, "item_id": 1162, "moves": [33]}])
	var u0: Object = bu.sides[0].active_battler()
	var u1: Object = bu.sides[1].active_battler()
	var um0: Dictionary = (u0.get("moves") as Array)[0]
	var um1: Dictionary = (u1.get("moves") as Array)[0]
	if int(u0.get("pokemon_id")) != 888 or int(um0["move_id"]) != 442 or int(um0["max_pp"]) != 24:
		return "uncrowned #888 mismatch: pid=%d mv=%s" % [int(u0.get("pokemon_id")), str(um0)]
	if int(u1.get("pokemon_id")) != 10189 or int(um1["move_id"]) != 33:
		return "crowned #889 without #442 mismatch: pid=%d mv=%s" % [int(u1.get("pokemon_id")), str(um1)]
	return ""


func _case_eat_item_event_order() -> String:
	# Showdown sim/pokemon.ts:1773-1814: UseItem -> (if !force: TryEatItem) -> Eat -> EatItem ->
	# clear item & set last_item_id/used_item_this_turn/ate_berry -> AfterUseItem; 0 HP allowed for 188/189.
	_species_overrides = {9901: {"types": ["psychic"]}, 9902: {"types": ["psychic"]}}
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 9901, "level": 50, "ability_id": 35, "moves": [150]}, {"dex": 9901, "level": 50, "ability_id": 35, "moves": [150]}],
		[{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}]
	)
	var p0: Object = b.sides[0].active_battler()
	if not p0.has_method("eat_item"): return "BattlerState missing eat_item"
	var log: Array[String] = []
	var blk_use := [true]
	var blk_try := [true]
	b.event_core.register_effect("item:9905", {"id": "item:9905", "effect_type": "Item", "item_id": 9905, "callbacks": {
		"onEat": func(ctx: Dictionary): log.append("Eat@%d" % int((ctx["target"] as Object).get("item_id"))),
	}})
	b.event_core.register_effect("ability:9994", {"id": "ability:9994", "effect_type": "Ability", "callbacks": {
		"onUseItem": func(_ctx: Dictionary):
			log.append("UseItem")
			return false if blk_use[0] else true,
		"onTryEatItem": func(_ctx: Dictionary):
			log.append("TryEatItem")
			return false if blk_try[0] else true,
		"onEatItem": func(ctx: Dictionary): log.append("EatItem@%d" % int((ctx["target"] as Object).get("item_id"))),
		"onAfterUseItem": func(ctx: Dictionary):
			var t: Object = ctx["target"]
			log.append("AfterUseItem@%d/%d/%s/%s" % [int(t.get("item_id")), int(t.get("last_item_id")), str(bool(t.get("used_item_this_turn"))), str(bool(t.get("ate_berry")))]),
	}})
	p0.set("ability_id", 9994); p0.set("item_id", 9905); p0.set("item_state", {"id": "item:9905", "target_kind": "pokemon"})
	if bool(p0.call("eat_item")) or int(p0.get("item_id")) != 9905 or bool(p0.get("ate_berry")) or log != ["UseItem"]:
		return "blocked UseItem mismatch: log=%s" % str(log)
	log.clear(); blk_use[0] = false
	if bool(p0.call("eat_item")) or int(p0.get("item_id")) != 9905 or bool(p0.get("ate_berry")) or log != ["UseItem", "TryEatItem"]:
		return "blocked TryEatItem mismatch: log=%s" % str(log)
	# Normal (non-forced) eat: full 5-event sequence with item cleared between EatItem and AfterUseItem
	log.clear(); blk_try[0] = false
	if not bool(p0.call("eat_item")): return "eat_item returned false"
	var exp_seq: Array[String] = ["UseItem", "TryEatItem", "Eat@9905", "EatItem@9905", "AfterUseItem@0/9905/true/true"]
	if log != exp_seq or int(p0.get("item_id")) != 0 or int(p0.get("last_item_id")) != 9905 or not bool(p0.get("used_item_this_turn")) or not bool(p0.get("ate_berry")):
		return "eat_item order/fields mismatch: log=%s last=%d ate=%s" % [str(log), int(p0.get("last_item_id")), str(p0.get("ate_berry"))]
	# Forced eat skips TryEatItem even when blocked; ate_berry persists across switch, used_item_this_turn resets
	log.clear(); blk_try[0] = true; p0.set("item_id", 9905); p0.set("item_state", {"id": "item:9905", "target_kind": "pokemon"})
	if not bool(p0.call("eat_item", true)) or log != ["UseItem", "Eat@9905", "EatItem@9905", "AfterUseItem@0/9905/true/true"]:
		return "forced eat_item mismatch: log=%s" % str(log)
	b.make_choices("switch 2", "move 1")
	if bool(p0.get("used_item_this_turn")) or not bool(p0.get("ate_berry")):
		return "post-switch flags mismatch: used=%s ate=%s" % [str(p0.get("used_item_this_turn")), str(p0.get("ate_berry"))]
	# 0 HP guard: normal item blocked, 188 allowed
	var p0b: Object = b.sides[0].active_battler()
	p0b.set("hp", 0); p0b.set("item_id", 9905); p0b.set("item_state", {"id": "item:9905", "target_kind": "pokemon"})
	if bool(p0b.call("eat_item", true)): return "0 HP normal item should not eat"
	p0b.set("item_id", 188); p0b.set("item_state", {"id": "item:188", "target_kind": "pokemon"})
	return "" if bool(p0b.call("eat_item", true)) else "0 HP item 188 should eat"


func _case_item_136_gen8_third_vs_gen7_half() -> String:
	# Showdown data/items.ts:2041-2066 verified on pokemon-showdown@0.11.11 (gen8customgame vs gen7customgame):
	#   Base-100 L50 (max HP 175) holding item 136:
	#   start 43 -> Gen 8 heals floor(175/3)=58 -> HP 101 (Gen 7 1/2 would give 130); nature 15 (-atk) confuses;
	#   start 44 -> not eaten; with ability #82: start 87 -> eaten (HP 145), start 88 -> not eaten.
	_species_overrides = {9901: {"types": ["psychic"]}, 9902: {"types": ["psychic"]}}
	for row in [
		[44, 0, 35, 44, 136, false], [43, 0, 35, 101, 0, false], [43, 15, 35, 101, 0, true],
		[87, 0, 82, 145, 0, false], [88, 0, 82, 88, 136, false],
	]:
		var b := _make_battle()
		b.setup_sides(
			[{"dex": 9901, "level": 50, "nature": int(row[1]), "ability_id": int(row[2]), "item_id": 136, "start_hp": int(row[0]), "moves": [150]}],
			[{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}]
		)
		var snap: Dictionary = b.make_choices("move 1", "move 1")
		var act0: Dictionary = snap["sides"][0]["active"]
		var has_conf: bool = (b.sides[0].active_battler().get("volatiles") as Dictionary).has("confusion")
		if int(act0["hp"]) != int(row[3]) or int(act0["item_id"]) != int(row[4]) or has_conf != bool(row[5]):
			return "item 136 case %s got hp=%d item=%d conf=%s" % [str(row), int(act0["hp"]), int(act0["item_id"]), str(has_conf)]
	return ""


func _mega_synth_overrides() -> Dictionary:
	return {
		3: {"hp": 80, "atk": 82, "def": 83, "spa": 100, "spd": 100, "spe": 80, "types": ["grass", "poison"]},
		6: {"hp": 78, "atk": 84, "def": 78, "spa": 109, "spd": 85, "spe": 100, "types": ["fire", "flying"]},
		9: {"hp": 79, "atk": 83, "def": 100, "spa": 85, "spd": 105, "spe": 78, "types": ["water"]},
		384: {"hp": 105, "atk": 150, "def": 90, "spa": 150, "spd": 90, "spe": 95, "types": ["dragon", "flying"], "mega_forms": [{"pokemon_id": 10079}]},
		10033: {"dex": 3, "species_dex": 3, "pokemon_id": 10033, "form_identifier": "mega", "hp": 80, "atk": 100, "def": 123, "spa": 122, "spd": 120, "spe": 80, "types": ["grass", "poison"], "ability_id": 47},
		10034: {"dex": 6, "species_dex": 6, "pokemon_id": 10034, "form_identifier": "mega-x", "hp": 78, "atk": 130, "def": 111, "spa": 130, "spd": 85, "spe": 100, "types": ["fire", "dragon"], "ability_id": 181},
		10036: {"dex": 9, "species_dex": 9, "pokemon_id": 10036, "form_identifier": "mega", "hp": 79, "atk": 103, "def": 120, "spa": 135, "spd": 115, "spe": 78, "types": ["water"], "ability_id": 178},
		10079: {"dex": 384, "species_dex": 384, "pokemon_id": 10079, "form_identifier": "mega", "hp": 105, "atk": 180, "def": 100, "spa": 180, "spd": 100, "spe": 115, "types": ["dragon", "flying"], "ability_id": 191},
		9902: {"hp": 100, "atk": 100, "def": 100, "spa": 100, "spd": 100, "spe": 100, "types": ["psychic"]},
	}


func _case_second_mega_same_side_refused() -> String:
	# Showdown sim/battle-actions.ts:1898-1916 & sim/side.ts:528 verified on pokemon-showdown@0.11.11:
	#   First Mega on side 0 succeeds & clears can_mega_evo for entire side; ally refuses 2nd Mega; side 1 independent.
	_species_overrides = _mega_synth_overrides()
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 3, "level": 50, "ability_id": 35, "item_id": 698, "moves": [55]}, {"dex": 6, "level": 50, "ability_id": 35, "item_id": 699, "moves": [55]}],
		[{"dex": 9902, "level": 50, "ability_id": 35, "item_id": 698, "moves": [150]}, {"dex": 9, "level": 50, "ability_id": 35, "item_id": 700, "moves": [55]}]
	)
	var r0: Dictionary = b.request_snapshot()
	if not r0.has("can_mega_evo") or r0["can_mega_evo"] != [true, false]:
		return "initial can_mega_evo mismatch: %s" % str(r0)
	if bool(b.make_choices("move 1", "move 1 mega").get("ok", true)):
		return "non-owner holding item 698 should refuse mega"
	var s1: Dictionary = b.make_choices("move 1 mega", "move 1")
	if not bool(s1.get("ok", false)) or int(s1["sides"][0]["active"].get("pokemon_id", 0)) != 10033:
		return "side 0 first mega failed: %s" % str(s1)
	if (s1["request"] as Dictionary).get("can_mega_evo", []) != [false, false]:
		return "post-mega can_mega_evo should be [false, false], got %s" % str(s1["request"])
	var s2: Dictionary = b.make_choices("switch 2", "switch 2")
	if (s2["request"] as Dictionary).get("can_mega_evo", []) != [false, true]:
		return "after switch can_mega_evo should be [false, true], got %s" % str(s2["request"])
	if bool(b.make_choices("move 1 mega", "move 1").get("ok", true)):
		return "second mega on side 0 should be refused"
	var s3: Dictionary = b.make_choices("move 1", "move 1 mega")
	if not bool(s3.get("ok", false)) or int(s3["sides"][0]["active"].get("pokemon_id", 0)) != 6 or int(s3["sides"][1]["active"].get("pokemon_id", 0)) != 10036:
		return "side 1 independent mega failed: s0=%d s1=%d" % [int(s3["sides"][0]["active"].get("pokemon_id", 0)), int(s3["sides"][1]["active"].get("pokemon_id", 0))]
	return ""


func _case_mega_allowed_gate() -> String:
	# Per-side mega_allowed gate blocks can_mega_evo & "move N mega" when false; independent per side.
	_species_overrides = _mega_synth_overrides()
	var b := _make_battle()
	if not b.has_method("is_mega_allowed"):
		return "BattleState missing is_mega_allowed / mega_allowed gate"
	b.set("mega_allowed", [false, true] as Array[bool])
	b.setup_sides(
		[{"dex": 3, "level": 50, "ability_id": 35, "item_id": 698, "moves": [55]}],
		[{"dex": 9, "level": 50, "ability_id": 35, "item_id": 700, "moves": [55]}]
	)
	if b.request_snapshot().get("can_mega_evo", []) != [false, true]:
		return "mega_allowed [false, true] request mismatch: %s" % str(b.request_snapshot())
	if bool(b.make_choices("move 1 mega", "move 1").get("ok", true)):
		return "side 0 with mega_allowed=false should refuse mega"
	var s1: Dictionary = b.make_choices("move 1", "move 1 mega")
	if not bool(s1.get("ok", false)) or int(s1["sides"][0]["active"].get("pokemon_id", 0)) != 3 or int(s1["sides"][1]["active"].get("pokemon_id", 0)) != 10036:
		return "side 1 mega with [false, true] failed"
	b.set("mega_allowed", [true, true] as Array[bool])
	b.make_request("move")
	if b.request_snapshot().get("can_mega_evo", []) != [true, false]:
		return "re-enabling side 0 mega_allowed mismatch: %s" % str(b.request_snapshot())
	var s2: Dictionary = b.make_choices("move 1 mega", "move 1")
	if not bool(s2.get("ok", false)) or int(s2["sides"][0]["active"].get("pokemon_id", 0)) != 10033:
		return "side 0 mega after enabling gate failed"
	var b2 := _make_battle()
	b2.set("mega_allowed", [false, false] as Array[bool])
	b2.setup_sides(
		[{"dex": 3, "level": 50, "ability_id": 35, "item_id": 698, "moves": [55]}],
		[{"dex": 9, "level": 50, "ability_id": 35, "item_id": 700, "moves": [55]}]
	)
	if b2.request_snapshot().get("can_mega_evo", []) != [false, false] or bool(b2.make_choices("move 1", "move 1 mega").get("ok", true)):
		return "mega_allowed [false, false] failed to block both sides"
	return ""


func _case_move_118_pool_553_sorted_no_unavail() -> String:
	# Showdown data/moves.ts:11843-11852 verified on pokemon-showdown@0.11.11:
	#   Exact 553-move Gen 8 pool (called_by_118 && !unavailable_in_gen8), ascending sorted [1..826].
	var mbe_scr: GDScript = MovesBatchERef
	if not _has_static(mbe_scr, "get_move_118_pool"):
		return "MovesBatchE missing get_move_118_pool"
	var pool: Array = mbe_scr.call("get_move_118_pool")
	if pool.size() != 553:
		return "move #118 pool size got=%d exp=553" % pool.size()
	for i in range(1, pool.size()):
		if int(pool[i]) <= int(pool[i - 1]):
			return "move #118 pool not strictly ascending at idx %d (%d <= %d)" % [i, int(pool[i]), int(pool[i - 1])]
	if pool.slice(0, 5) != [1, 5, 6, 7, 8] or pool.slice(pool.size() - 5, pool.size()) != [812, 813, 814, 815, 826]:
		return "move #118 pool boundary mismatch: first=%s last=%s" % [str(pool.slice(0, 5)), str(pool.slice(pool.size() - 5, pool.size()))]
	for excl in [2, 13, 26, 118, 149, 165, 222]:
		if pool.has(excl):
			return "move #118 pool must exclude #%d" % excl
	var mdoc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MOVE_META_PATH))
	var moves_map: Dictionary = mdoc.get("moves", {})
	for mid_v in pool:
		var md: Dictionary = moves_map.get(str(int(mid_v)), {})
		if bool(md.get("unavailable_in_gen8", false)) or not (md.get("flags", []) as Array).has("called_by_118"):
			return "move #118 pool invalid entry #%d" % int(mid_v)
	if not BattleRandomRef.is_known_draw("move_118"):
		return "BattleRandom missing known draw move_118"
	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["normal"], "spe": 90}}
	var rng := BattleRandomRef.create_sequence([
		{"d": "move_118", "v": 33}, {"d": "crit", "num": 1, "den": 24, "v": false}, {"d": "damage_roll", "v": 100},
	])
	var b := _make_battle(rng)
	b.setup_sides([{"dex": 9901, "level": 50, "ability_id": 35, "moves": [118]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
	var snap: Dictionary = b.make_choices("move 1", "move 1")
	var acts: Array = snap.get("action_order", [])
	if acts.size() < 2 or int((acts[0] as Dictionary).get("move_id", 0)) != 118 or int((acts[1] as Dictionary).get("move_id", 0)) != 33:
		return "move #118 execution order mismatch: %s" % str(acts)
	if int(snap["sides"][1]["active"]["hp"]) >= int(snap["sides"][1]["active"]["max_hp"]) or not rng.unforced_draws.is_empty() or not (rng.call("leftover_draws") as Array).is_empty():
		return "move #118 damage/draws mismatch: hp=%d unforced=%s left=%s" % [int(snap["sides"][1]["active"]["hp"]), str(rng.unforced_draws), str(rng.call("leftover_draws"))]
	return ""


func _case_sp384_m620_mega_no_stone() -> String:
	# Showdown sim/battle-actions.ts:1870-1878 (+tag:past) verified on pokemon-showdown@0.11.11:
	#   #384 knowing #620 with no stone (or held item 211) Megas to 10079 (Spe 115->135 > foe 120, ab #191, weather 5);
	#   without #620, can_mega_evo is false & "move 1 mega" refused.
	_species_overrides = _mega_synth_overrides()
	var b := _make_battle()
	b.setup_sides(
		[{"dex": 384, "level": 50, "ability_id": 35, "item_id": 0, "moves": [620, 33]}],
		[{"dex": 9902, "level": 50, "ability_id": 35, "moves": [33]}]
	)
	if b.request_snapshot().get("can_mega_evo", []) != [true, false]:
		return "#384 with #620 should allow mega: %s" % str(b.request_snapshot())
	if int((b.sides[0].active_battler().get("stored_stats") as Dictionary).get("spe", 0)) != 115:
		return "#384 base Spe mismatch"
	var snap: Dictionary = b.make_choices("move 2 mega", "move 1")
	var a0: Dictionary = snap["sides"][0]["active"]
	var acts: Array = snap["action_order"]
	if not bool(snap.get("ok", false)) or int(a0.get("pokemon_id", 0)) != 10079 or int(a0.get("ability_id", 0)) != 191 or int((a0.get("stats", {}) as Dictionary).get("spe", 0)) != 135 or int((snap["field"] as Dictionary).get("weather_id", 0)) != 5:
		return "#384 Mega form/stats/weather mismatch: active=%s field=%s" % [str(a0), str(snap["field"])]
	if acts.size() < 3 or str((acts[0] as Dictionary).get("kind", "")) != "mega" or int((acts[1] as Dictionary).get("side", -1)) != 0 or int((acts[2] as Dictionary).get("side", -1)) != 1:
		return "#384 Mega Gen 8 Speed re-sort failed: acts=%s" % str(acts)
	# Holding a non-stone item (211) still Megas & keeps item
	var b_item := _make_battle()
	b_item.setup_sides([{"dex": 384, "level": 50, "ability_id": 35, "item_id": 211, "moves": [620, 33]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}])
	var si: Dictionary = b_item.make_choices("move 2 mega", "move 1")
	if not bool(si.get("ok", false)) or int(si["sides"][0]["active"].get("pokemon_id", 0)) != 10079 or int(si["sides"][0]["active"].get("item_id", 0)) != 211:
		return "#384 with item 211 mega mismatch"
	# Without #620, cannot Mega
	var b_no := _make_battle()
	b_no.setup_sides([{"dex": 384, "level": 50, "ability_id": 35, "item_id": 0, "moves": [33]}], [{"dex": 9902, "level": 50, "ability_id": 35, "moves": [33]}])
	if b_no.request_snapshot().get("can_mega_evo", []) != [false, false] or bool(b_no.make_choices("move 1 mega", "move 1").get("ok", true)):
		return "#384 without #620 must refuse mega"
	return ""


func _case_item_43_threshold_m374_and_suppression() -> String:
	# Item 160 / P7-0: pokemon-showdown@0.11.11 data/items.ts:447-463
	#   Odd max_hp 175 (floor=87): 87->107 consumed (ate_berry=false); 88->88 kept.
	#   Even max_hp 136 (floor=68): 68->88 consumed; 69->69 kept.
	#   Move #374 BP 30 (Atk 120 vs Def 120, HP 175 -> dmg 15 -> HP 160).
	#   Blocked by #373, #103, #478, #377; not a berry (#127/#247/#167/#450).
	_species_overrides = {
		9901: {"types": ["psychic"], "spe": 110},
		9902: {"types": ["normal"], "spe": 90},
		9903: {"hp": 60, "types": ["normal"], "spe": 90},
	}
	# Odd & even exact threshold vs half + 1
	for row in [
		[9901, [0, 0, 0, 0, 0, 0], 87, 107, 0, 43],
		[9901, [0, 0, 0, 0, 0, 0], 88, 88, 43, 0],
		[9903, [4, 0, 0, 0, 0, 0], 68, 88, 0, 43],
		[9903, [4, 0, 0, 0, 0, 0], 69, 69, 43, 0],
	]:
		var b := _make_battle()
		b.setup_sides(
			[{"dex": int(row[0]), "level": 50, "evs": row[1], "ability_id": 35, "item_id": 43, "start_hp": int(row[2]), "moves": [150]}],
			[{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}]
		)
		var snap: Dictionary = b.make_choices("move 1", "move 1")
		var p0: Object = b.sides[0].active_battler()
		var act0: Dictionary = snap["sides"][0]["active"]
		if int(act0["hp"]) != int(row[3]) or int(act0["item_id"]) != int(row[4]) or int(p0.get("last_item_id")) != int(row[5]) or bool(p0.get("ate_berry")):
			return "item 43 threshold %s got hp=%d item=%d last=%d ate=%s" % [str(row), int(act0["hp"]), int(act0["item_id"]), int(p0.get("last_item_id")), str(bool(p0.get("ate_berry")))]

	# Mid-battle damage crossing floor(175/2)=87 triggers item 43 & ability #84
	var bd := _make_battle()
	bd.setup_sides(
		[{"dex": 9901, "level": 50, "ability_id": 35, "moves": [33]}],
		[{"dex": 9902, "level": 50, "ability_id": 84, "item_id": 43, "start_hp": 100, "moves": [150]}]
	)
	var sd: Dictionary = bd.make_choices("move 1", "move 1")
	# #33 40 BP Normal w/ STAB? No, 9901 is Psychic -> 19 dmg (100->81<=87) -> +20 -> 101
	var p1d: Object = bd.sides[1].active_battler()
	if int(sd["sides"][1]["active"]["hp"]) != 101 or int(p1d.get("item_id")) != 0 or not (p1d.get("volatiles") as Dictionary).has("ability_84"):
		return "item 43 mid-battle trigger mismatch: hp=%d item=%d vols=%s" % [int(sd["sides"][1]["active"]["hp"]), int(p1d.get("item_id")), str(p1d.get("volatiles"))]

	# Move #374 BP 30 -> 175 - 15 = 160
	var bf := _make_battle()
	bf.setup_sides(
		[{"dex": 9901, "level": 50, "ability_id": 35, "item_id": 43, "moves": [374]}],
		[{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}]
	)
	var sf: Dictionary = bf.make_choices("move 1", "move 1")
	if int(sf["sides"][1]["active"]["hp"]) != 160 or int(bf.sides[0].active_battler().get("item_id")) != 0 or int(bf.sides[0].active_battler().get("last_item_id")) != 43:
		return "item 43 move #374 mismatch: foe_hp=%d item=%d last=%d" % [int(sf["sides"][1]["active"]["hp"]), int(bf.sides[0].active_battler().get("item_id")), int(bf.sides[0].active_battler().get("last_item_id"))]

	# Blocked under moves #373, #377, #478 and ability #103
	for blk_mv in [373, 377, 478]:
		var bb := _make_battle()
		bb.setup_sides(
			[{"dex": 9901, "level": 50, "ability_id": 35, "moves": [blk_mv, 33]}],
			[{"dex": 9902, "level": 50, "ability_id": 35, "item_id": 43, "start_hp": 100, "moves": [150]}]
		)
		bb.make_choices("move 1", "move 1")
		var sb: Dictionary = bb.make_choices("move 2", "move 1")
		if int(sb["sides"][1]["active"]["hp"]) != 81 or int(sb["sides"][1]["active"]["item_id"]) != 43:
			return "item 43 not blocked by move #%d: hp=%d item=%d" % [blk_mv, int(sb["sides"][1]["active"]["hp"]), int(sb["sides"][1]["active"]["item_id"])]
	var bk := _make_battle()
	bk.setup_sides(
		[{"dex": 9901, "level": 50, "ability_id": 103, "item_id": 43, "start_hp": 50, "moves": [374]}],
		[{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}]
	)
	var sk: Dictionary = bk.make_choices("move 1", "move 1")
	if int(sk["sides"][0]["active"]["hp"]) != 50 or int(sk["sides"][0]["active"]["item_id"]) != 43 or int(sk["sides"][1]["active"]["hp"]) != 175:
		return "item 43 not blocked by ability #103: s0=%s s1_hp=%d" % [str(sk["sides"][0]["active"]), int(sk["sides"][1]["active"]["hp"])]

	# Non-berry behavior: unaffected by abilities #127, #247, #167 and move #450
	for nb_row in [[35, 127], [247, 35], [167, 35]]:
		var bnb := _make_battle()
		bnb.setup_sides(
			[{"dex": 9901, "level": 50, "ability_id": int(nb_row[0]), "item_id": 43, "start_hp": 87, "moves": [150]}],
			[{"dex": 9902, "level": 50, "ability_id": int(nb_row[1]), "moves": [150]}]
		)
		var snb: Dictionary = bnb.make_choices("move 1", "move 1")
		if int(snb["sides"][0]["active"]["hp"]) != 107 or int(snb["sides"][0]["active"]["item_id"]) != 0 or bool(bnb.sides[0].active_battler().get("ate_berry")):
			return "item 43 non-berry %s mismatch: hp=%d item=%d" % [str(nb_row), int(snb["sides"][0]["active"]["hp"]), int(snb["sides"][0]["active"]["item_id"])]
	var b450 := _make_battle()
	b450.setup_sides(
		[{"dex": 9901, "level": 50, "ability_id": 35, "moves": [450]}],
		[{"dex": 9902, "level": 50, "ability_id": 35, "item_id": 43, "moves": [150]}]
	)
	var s450: Dictionary = b450.make_choices("move 1", "move 1")
	if int(s450["sides"][1]["active"]["item_id"]) != 43:
		return "item 43 must not be eaten by move #450, got item=%d" % int(s450["sides"][1]["active"]["item_id"])
	return ""


func _case_items_141_to_160_berries_and_on_eat_false() -> String:
	# Item 160 / P7-0: pokemon-showdown@0.11.11 data/items.ts (141..160: isBerry, onEat: false, naturalGift, move #374 BP 10)
	_species_overrides = {9901: {"types": ["psychic"], "spe": 110}, 9902: {"types": ["normal"], "spe": 90}}
	# Move #363 exact damage: 141 (80 BP)->138, 146 (90 BP)->134, 158 (100 BP)->129
	for row in [[141, 138], [146, 134], [158, 129]]:
		var b := _make_battle()
		b.setup_sides(
			[{"dex": 9901, "level": 50, "ability_id": 35, "item_id": int(row[0]), "moves": [363]}],
			[{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}]
		)
		var s: Dictionary = b.make_choices("move 1", "move 1")
		if int(s["sides"][1]["active"]["hp"]) != int(row[1]) or int(s["sides"][0]["active"]["item_id"]) != 0:
			return "berry %d #363 mismatch: foe_hp=%d exp=%d item=%d" % [int(row[0]), int(s["sides"][1]["active"]["hp"]), int(row[1]), int(s["sides"][0]["active"]["item_id"])]
	# Suppressed #363 under ability #103 keeps berry
	var bsup := _make_battle()
	bsup.setup_sides(
		[{"dex": 9901, "level": 50, "ability_id": 103, "item_id": 141, "moves": [363]}],
		[{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}]
	)
	var ssup: Dictionary = bsup.make_choices("move 1", "move 1")
	if int(ssup["sides"][1]["active"]["hp"]) != 175 or int(ssup["sides"][0]["active"]["item_id"]) != 141:
		return "berry 141 #363 under #103 should fail and keep item"
	# Moves #374 (BP 10 -> 6 dmg) & #450 / #365: onEat: false blocks ability #167 heal and ate_berry
	for bid in [141, 146]:
		var bfl := _make_battle()
		bfl.setup_sides(
			[{"dex": 9901, "level": 50, "ability_id": 35, "item_id": bid, "moves": [374]}],
			[{"dex": 9902, "level": 50, "ability_id": 167, "start_hp": 100, "moves": [150]}]
		)
		var sfl: Dictionary = bfl.make_choices("move 1", "move 1")
		if int(sfl["sides"][1]["active"]["hp"]) != 94 or int(sfl["sides"][0]["active"]["item_id"]) != 0 or bool(bfl.sides[1].active_battler().get("ate_berry")):
			return "berry %d #374 onEat:false mismatch: foe_hp=%d item=%d ate=%s" % [bid, int(sfl["sides"][1]["active"]["hp"]), int(sfl["sides"][0]["active"]["item_id"]), str(bool(bfl.sides[1].active_battler().get("ate_berry")))]
		var bbb := _make_battle()
		bbb.setup_sides(
			[{"dex": 9901, "level": 50, "ability_id": 167, "start_hp": 100, "moves": [450]}],
			[{"dex": 9902, "level": 50, "ability_id": 35, "item_id": bid, "moves": [150]}]
		)
		var sbb: Dictionary = bbb.make_choices("move 1", "move 1")
		if int(sbb["sides"][0]["active"]["hp"]) != 100 or int(sbb["sides"][1]["active"]["item_id"]) != 0 or bool(bbb.sides[0].active_battler().get("ate_berry")):
			return "berry %d #450 onEat:false mismatch: src_hp=%d foe_item=%d ate=%s" % [bid, int(sbb["sides"][0]["active"]["hp"]), int(sbb["sides"][1]["active"]["item_id"]), str(bool(bbb.sides[0].active_battler().get("ate_berry")))]
	# Move #747 calls eat_item(true): runs EatItem (ability #167 heals floor(175/3)=58 -> 158) & sets ate_berry=true
	var bsc := _make_battle()
	bsc.setup_sides(
		[{"dex": 9901, "level": 50, "ability_id": 167, "item_id": 141, "start_hp": 100, "moves": [747, 562]}],
		[{"dex": 9902, "level": 50, "ability_id": 35, "moves": [150]}]
	)
	var ssc: Dictionary = bsc.make_choices("move 1", "move 1")
	if int(ssc["sides"][0]["active"]["hp"]) != 158 or int(ssc["sides"][0]["active"]["item_id"]) != 0 or not bool(bsc.sides[0].active_battler().get("ate_berry")):
		return "berry 141 #747 eat_item(true) mismatch: hp=%d item=%d ate=%s" % [int(ssc["sides"][0]["active"]["hp"]), int(ssc["sides"][0]["active"]["item_id"]), str(bool(bsc.sides[0].active_battler().get("ate_berry")))]
	# All 20 berries registered with plain onEat == false and usable by #363
	var bchk := _make_battle()
	for iid in range(141, 161):
		var eff: Dictionary = bchk.event_core.get_effect("item:%d" % iid)
		var cbs: Dictionary = eff.get("callbacks", {})
		if not cbs.has("onEat") or not (cbs["onEat"] is bool) or bool(cbs["onEat"]):
			return "item:%d missing plain onEat:false handler: %s" % [iid, str(cbs)]
	return ""


func _case_bag_actions_gen8_items_30_to_37_42_43() -> String:
	# Item 160 / P7-0: Gen 8 BagActions values (30->30, 31->50, 32->70, 33->100, 34->60, 35->120, 43->20; 36/42 all status+confusion; 37 full-HP revive)
	_species_overrides = {9901: {"hp": 125, "types": ["normal"]}, 9902: {"hp": 125, "types": ["normal"]}}
	var b := _make_battle()
	b.set("is_wild", true)
	b.setup_sides(
		[{"dex": 9901, "level": 50, "moves": [33]}, {"dex": 9901, "level": 50, "moves": [33]}],
		[{"dex": 9902, "level": 50, "moves": [33]}]
	)
	var p0: Object = b.sides[0].active_battler()
	var p1: Object = b.sides[0].pokemon[1]
	var mhp: int = int(p0.get("max_hp"))
	if mhp != 200:
		return "expected synthetic max_hp=200, got %d" % mhp
	for iid in [30, 31, 32, 33, 34, 35, 36, 37, 42, 43]:
		if not BagActionsRef.is_medicine_item(iid) or not BagActionsRef.is_supported_item(iid):
			return "BagActions missing medicine support for item %d" % iid
	# HP restorers: exact Gen 8 amounts, clamping, and full-HP refusal
	for row in [[30, 30], [31, 50], [32, 70], [33, 100], [34, 60], [35, 120], [43, 20]]:
		var iid: int = int(row[0]); var amt: int = int(row[1])
		p0.set("hp", 10)
		var res: Dictionary = BagActionsRef.execute_item(b, 0, iid, 0)
		if not bool(res.get("ok", false)) or int(res.get("healed", -1)) != amt or int(p0.get("hp")) != 10 + amt:
			return "BagActions item %d heal mismatch: res=%s hp=%d exp=%d" % [iid, str(res), int(p0.get("hp")), 10 + amt]
		p0.set("hp", mhp - 5)
		var rc: Dictionary = BagActionsRef.execute_item(b, 0, iid, 0)
		if not bool(rc.get("ok", false)) or int(rc.get("healed", -1)) != 5 or int(p0.get("hp")) != mhp:
			return "BagActions item %d clamp mismatch: res=%s hp=%d" % [iid, str(rc), int(p0.get("hp"))]
		if bool(BagActionsRef.can_use_item(b, 0, iid, 0).get("ok", true)):
			return "BagActions item %d must refuse at full HP" % iid
	# Status cures 36 & 42: all 6 major statuses + confusion + Hospital side rule (+20 on major, +0 on confusion-only)
	b.set("place_field_id", "hospital"); b.set("field_effects_enabled", true)
	for cid in [36, 42]:
		p0.set("status", 0); (p0.get("volatiles") as Dictionary).erase("confusion")
		if bool(BagActionsRef.can_use_item(b, 0, cid, 0).get("ok", true)):
			return "BagActions item %d must refuse when healthy" % cid
		for st_code in [1, 2, 3, 4, 5, 6]:
			p0.set("hp", 100); p0.set("status", st_code)
			var rs: Dictionary = BagActionsRef.execute_item(b, 0, cid, 0)
			if not bool(rs.get("ok", false)) or int(p0.get("status")) != 0 or int(p0.get("hp")) != 120:
				return "BagActions item %d status %d cure/hospital mismatch: res=%s hp=%d" % [cid, st_code, str(rs), int(p0.get("hp"))]
		p0.set("hp", 100); p0.call("add_volatile", "confusion", p0)
		var rcf: Dictionary = BagActionsRef.execute_item(b, 0, cid, 0)
		if not bool(rcf.get("ok", false)) or (p0.get("volatiles") as Dictionary).has("confusion") or int(p0.get("hp")) != 100:
			return "BagActions item %d confusion cure mismatch: res=%s hp=%d" % [cid, str(rcf), int(p0.get("hp"))]
	b.set("field_effects_enabled", false)
	# Item 37: full-HP revive (refused when alive)
	if bool(BagActionsRef.can_use_item(b, 0, 37, 1).get("ok", true)):
		return "BagActions item 37 must refuse on non-fainted target"
	p1.set("hp", 0); p1.set("fainted", true); p1.set("status", 7); b.sides[0].set("pokemon_left", 1)
	var r37: Dictionary = BagActionsRef.execute_item(b, 0, 37, 1)
	if not bool(r37.get("ok", false)) or bool(p1.get("fainted")) or int(p1.get("hp")) != mhp or int(b.sides[0].get("pokemon_left")) != 2:
		return "BagActions item 37 revive mismatch: res=%s hp=%d left=%d" % [str(r37), int(p1.get("hp")), int(b.sides[0].get("pokemon_left"))]
	# Difficulty medicine caps apply to all 10 new items
	p0.set("hp", 10); p0.set("status", 1); p1.set("hp", 0); p1.set("fainted", true)
	for cap_row in [[3, 3], [0, 0]]:
		b.set("medicine_cap", int(cap_row[0])); b.set("medicine_used_count", int(cap_row[1]))
		for iid in [30, 31, 32, 33, 34, 35, 36, 42, 43]:
			if bool(BagActionsRef.can_use_item(b, 0, iid, 0).get("ok", true)):
				return "BagActions cap=%d failed to block item %d" % [int(cap_row[0]), iid]
		if bool(BagActionsRef.can_use_item(b, 0, 37, 1).get("ok", true)):
			return "BagActions cap=%d failed to block item 37" % int(cap_row[0])
	return ""


func run_test() -> bool:
	var all_ok := true
	for pair in [
		["item_meta_schema", Callable(self, "_case_item_meta_schema")],
		["take_item_event_order", Callable(self, "_case_take_item_event_order")],
		["set_item_ends_old_before_new", Callable(self, "_case_set_item_ends_old_before_new")],
		["use_item_fields_and_order", Callable(self, "_case_use_item_fields_and_order")],
		["ignoring_item_flags_and_rooms", Callable(self, "_case_ignoring_item_flags_and_rooms")],
		["sp493_plate_type_with_and_without_ab121", Callable(self, "_case_sp493_plate_type_with_and_without_ab121")],
		["item_581_on_patched_nfe_species", Callable(self, "_case_item_581_on_patched_nfe_species")],
		["move_271_event_order", Callable(self, "_case_move_271_event_order")],
		["move_282_boost_removable_only", Callable(self, "_case_move_282_boost_removable_only")],
		["move_374_power_from_meta", Callable(self, "_case_move_374_power_from_meta")],
		["crowned_move_swap_pp", Callable(self, "_case_crowned_move_swap_pp")],
		["eat_item_event_order", Callable(self, "_case_eat_item_event_order")],
		["item_136_gen8_third_vs_gen7_half", Callable(self, "_case_item_136_gen8_third_vs_gen7_half")],
		["second_mega_same_side_refused", Callable(self, "_case_second_mega_same_side_refused")],
		["mega_allowed_gate", Callable(self, "_case_mega_allowed_gate")],
		["move_118_pool_553_sorted_no_unavail", Callable(self, "_case_move_118_pool_553_sorted_no_unavail")],
		["sp384_m620_mega_no_stone", Callable(self, "_case_sp384_m620_mega_no_stone")],
		["item_43_threshold_m374_and_suppression", Callable(self, "_case_item_43_threshold_m374_and_suppression")],
		["items_141_to_160_berries_and_on_eat_false", Callable(self, "_case_items_141_to_160_berries_and_on_eat_false")],
		["bag_actions_gen8_items_30_to_37_42_43", Callable(self, "_case_bag_actions_gen8_items_30_to_37_42_43")],
	]:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_items_test [%s]: %s" % [pair[0], err])
			all_ok = false
	return all_ok
