extends Node

## game/tests/field_bag_test.gd — Item 162 (P7-2) FieldBagService Unit Tests
## Contract: docs/agent_execution_guide.md §3.7; Phase 7 plan §4.6.

const AssetDBRef := preload("res://rom/asset_db.gd")
const StatsRef := preload("res://creatures/stats.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const RepelServiceRef := preload("res://encounters/repel_service.gd")
const BattleEngineRef := preload("res://battle/battle_engine.gd")

const TEST_DB_PATH: String = "user://test/field_bag_test.db"
const TEST_TMP_PATH: String = "user://test/field_bag_test.db.tmp"
const FIELD_BAG_PATH: String = "res://inventory/field_bag_service.gd"

func _cleanup() -> void:
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _reset_db() -> void:
	_cleanup(); DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH); DB.init_db()

func _make_test_mon(uid: String, dex: int, lv: int, hp_override: int = -1, st: int = StatsRef.STATUS_NONE, stam: int = 100) -> PokemonRef:
	var mon := PokemonRef.new()
	mon.uid = uid; mon.dex = dex; mon.level = lv
	mon.ivs = [15, 15, 15, 15, 15, 15]; mon.evs = [0, 0, 0, 0, 0, 0]
	mon.original_nature = 0; mon.gender = 1; mon.stamina = stam; mon.status = st
	mon.sleep_turns = 2 if st == StatsRef.STATUS_SLP else 0
	mon.moves = [{"move_id": 33, "pp": 5, "pp_max": 35, "pp_ups": 0}, {"move_id": 53, "pp": 2, "pp_max": 15, "pp_ups": 0}]
	mon.recalc_stats({"base_stats": {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80}})
	var mhp: int = int(mon.stats["hp"])
	mon.current_hp = mhp if hp_override < 0 else clampi(hp_override, 0, mhp)
	return mon

func _fail(msg: String) -> bool:
	push_error("FAIL [field_bag_test]: %s" % msg); _cleanup(); return false

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe(): return _fail("DB.assert_test_safe failed")
	if not ResourceLoader.exists(FIELD_BAG_PATH): return _fail("Missing %s" % FIELD_BAG_PATH)
	var BagSvc: Variant = load(FIELD_BAG_PATH)
	if BagSvc == null: return _fail("Could not load %s" % FIELD_BAG_PATH)

	_reset_db()

	# 1. Six logical pockets over canonical pack pocket_ids (Plan §4.6).
	for sg in [[78, 1, "items"], [17, 2, "medicine"], [57, 7, "medicine"], [4, 3, "balls"], [318, 4, "tms"], [132, 5, "berries"], [427, 8, "key_items"]]:
		var gr: Dictionary = BagSvc.call("grant_item", DB, int(sg[0]), 2)
		if not bool(gr.get("ok", false)) or int(gr.get("pocket_id", -1)) != int(sg[1]) or str(gr.get("ui_pocket", "")) != str(sg[2]):
			return _fail("Pocket mapping mismatch for item %d: %s" % [int(sg[0]), str(gr)])
	var all_p: Dictionary = BagSvc.call("get_all_pockets", DB)
	if all_p.size() != 6 or (all_p.get("medicine", []) as Array).size() != 2:
		return _fail("Unexpected 6-pocket layout: %s" % str(all_p))
	for ui_k in ["items", "balls", "tms", "berries", "key_items"]:
		if (all_p.get(ui_k, []) as Array).size() != 1: return _fail("Expected 1 entry in %s" % ui_k)
	for tm_chk in [318, 659, 745, 1188, 1944, 2161]:
		if int(BagSvc.call("fallback_pocket_for_item", tm_chk)) != 4:
			return _fail("Expected TM fallback pocket 4 for item %d" % tm_chk)
	if AssetDBRef.is_data_ready():
		for chk_id in [2, 3, 4, 13, 17, 18, 23, 28, 30, 35, 38, 43, 45, 51, 52, 53, 55, 57, 63, 76, 78, 79, 85, 88, 108, 126, 141, 160, 198, 224, 302, 318, 427, 582, 659, 745, 1188, 1289, 1944, 2160, 2161]:
			if int(AssetDBRef.item(chk_id).get("pocket_id", 0)) != int(BagSvc.call("fallback_pocket_for_item", chk_id)):
				return _fail("Fallback pocket mismatch for item %d" % chk_id)

	# 2. Stack cap 999 returning {added, overflow}.
	_reset_db()
	var g1: Dictionary = BagSvc.call("grant_item", DB, 17, 995)
	var g2: Dictionary = BagSvc.call("grant_item", DB, 17, 10)
	var g3: Dictionary = BagSvc.call("grant_item", DB, 17, 5)
	if int(g1.get("added", 0)) != 995 or int(g1.get("overflow", -1)) != 0 or int(g2.get("added", 0)) != 4 or int(g2.get("overflow", -1)) != 6 or int(g3.get("added", -1)) != 0 or int(g3.get("overflow", -1)) != 5 or int(g3.get("new_qty", 0)) != 999:
		return _fail("999 cap vectors failed: %s / %s / %s" % [str(g1), str(g2), str(g3)])
	if bool((BagSvc.call("grant_item", DB, 17, 0) as Dictionary).get("ok", false)): return _fail("Zero-qty grant should fail")

	# 3. Field healing, stamina snacks, status cures, revives, PP, vitamins & pp_ups (items 51, 53).
	_reset_db()
	var sp_opt := {"species_data": {"base_stats": {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80}}}
	var mon0 := _make_test_mon("fb_mon_0", 328, 50, 10, StatsRef.STATUS_PAR, 60)
	var mon1 := _make_test_mon("fb_mon_1", 607, 50, 0, StatsRef.STATUS_NONE, 80)
	DB.save_pokemon_instance(mon0); DB.save_pokemon_instance(mon1)
	DB.set_party_slot(0, mon0.uid); DB.set_party_slot(1, mon1.uid)
	var mhp0: int = int(mon0.stats["hp"])

	for pair in [[17, 20], [26, 60], [30, 30], [31, 50], [32, 70], [33, 100], [34, 60], [35, 120], [43, 20]]:
		var iid: int = int(pair[0]); var exp_h: int = int(pair[1])
		mon0 = DB.load_pokemon_instance("fb_mon_0"); mon0.current_hp = 10; mon0.stamina = 60; DB.save_pokemon_instance(mon0)
		BagSvc.call("grant_item", DB, iid, 1)
		var ures: Dictionary = BagSvc.call("use_item_on_party", DB, 0, iid, -1, sp_opt)
		var rel := DB.load_pokemon_instance("fb_mon_0")
		if not bool(ures.get("ok", false)) or rel.current_hp != mini(mhp0, 10 + exp_h) or DB.get_inventory_qty(iid, 2) != 0:
			return _fail("Heal item %d failed: %s" % [iid, str(ures)])
		if iid in [30, 31, 32, 33, 34, 35, 43] and rel.stamina != 85:
			return _fail("Stamina snack %d expected 85, got %d" % [iid, rel.stamina])

	# Stamina snack usable at full HP when weary; refused when both full.
	mon0 = DB.load_pokemon_instance("fb_mon_0"); mon0.current_hp = mhp0; mon0.stamina = 70; DB.save_pokemon_instance(mon0)
	BagSvc.call("grant_item", DB, 30, 2)
	var st_ok: Dictionary = BagSvc.call("use_item_on_party", DB, 0, 30, -1, sp_opt)
	if not bool(st_ok.get("ok", false)) or int(st_ok.get("stamina_restored", 0)) != 25: return _fail("Item 30 stamina-only failed")
	mon0 = DB.load_pokemon_instance("fb_mon_0"); mon0.stamina = 100; DB.save_pokemon_instance(mon0)
	if bool((BagSvc.call("use_item_on_party", DB, 0, 30, -1, sp_opt) as Dictionary).get("ok", false)) or DB.get_inventory_qty(30, 2) != 1:
		return _fail("Item 30 should refuse when HP & stamina full")

	# Items 25 (+120), 24 (full HP), 23 (full HP + status)
	mon0 = DB.load_pokemon_instance("fb_mon_0"); mon0.current_hp = 5; mon0.status = StatsRef.STATUS_BRN; DB.save_pokemon_instance(mon0)
	BagSvc.call("grant_item", DB, 25, 1); BagSvc.call("grant_item", DB, 24, 1); BagSvc.call("grant_item", DB, 23, 1)
	if not bool((BagSvc.call("use_item_on_party", DB, 0, 25, -1, sp_opt) as Dictionary).get("ok", false)) or DB.load_pokemon_instance("fb_mon_0").current_hp != 125:
		return _fail("Item 25 failed")
	if not bool((BagSvc.call("use_item_on_party", DB, 0, 24, -1, sp_opt) as Dictionary).get("ok", false)) or DB.load_pokemon_instance("fb_mon_0").current_hp != mhp0 or DB.load_pokemon_instance("fb_mon_0").status != StatsRef.STATUS_BRN:
		return _fail("Item 24 failed")
	if not bool((BagSvc.call("use_item_on_party", DB, 0, 23, -1, sp_opt) as Dictionary).get("ok", false)) or DB.load_pokemon_instance("fb_mon_0").status != StatsRef.STATUS_NONE:
		return _fail("Item 23 failed")

	# Status cures 18..22, 27, 36, 42
	for sc in [[18, StatsRef.STATUS_PSN], [19, StatsRef.STATUS_BRN], [20, StatsRef.STATUS_FRZ], [21, StatsRef.STATUS_SLP], [22, StatsRef.STATUS_PAR], [27, StatsRef.STATUS_TOX], [36, StatsRef.STATUS_PAR], [42, StatsRef.STATUS_BRN]]:
		mon0 = DB.load_pokemon_instance("fb_mon_0"); mon0.status = int(sc[1]); mon0.sleep_turns = 2 if int(sc[1]) == StatsRef.STATUS_SLP else 0; DB.save_pokemon_instance(mon0)
		BagSvc.call("grant_item", DB, int(sc[0]), 1)
		var cres: Dictionary = BagSvc.call("use_item_on_party", DB, 0, int(sc[0]), -1, sp_opt)
		var rmon := DB.load_pokemon_instance("fb_mon_0")
		if not bool(cres.get("ok", false)) or rmon.status != StatsRef.STATUS_NONE or rmon.sleep_turns != 0:
			return _fail("Status cure %d failed" % int(sc[0]))

	# Revives 28 (half), 29 (full), 37 (full) + refuse on non-fainted
	for rv in [[28, mhp0 / 2], [29, mhp0], [37, mhp0]]:
		mon1 = DB.load_pokemon_instance("fb_mon_1"); mon1.current_hp = 0; DB.save_pokemon_instance(mon1)
		BagSvc.call("grant_item", DB, int(rv[0]), 2)
		if not bool((BagSvc.call("use_item_on_party", DB, 1, int(rv[0]), -1, sp_opt) as Dictionary).get("ok", false)) or DB.load_pokemon_instance("fb_mon_1").current_hp != int(rv[1]):
			return _fail("Revive %d failed" % int(rv[0]))
		if bool((BagSvc.call("use_item_on_party", DB, 1, int(rv[0]), -1, sp_opt) as Dictionary).get("ok", false)):
			return _fail("Revive %d should refuse non-fainted" % int(rv[0]))

	# PP items 38, 39, 40, 41
	mon0 = DB.load_pokemon_instance("fb_mon_0")
	mon0.moves = [{"move_id": 33, "pp": 5, "pp_max": 35, "pp_ups": 0}, {"move_id": 53, "pp": 2, "pp_max": 15, "pp_ups": 0}]
	DB.save_pokemon_instance(mon0)
	for pid_pp in [38, 39, 40, 41]: BagSvc.call("grant_item", DB, pid_pp, 1)
	if not bool((BagSvc.call("use_item_on_party", DB, 0, 38, 0, sp_opt) as Dictionary).get("ok", false)) or int(DB.load_pokemon_instance("fb_mon_0").moves[0]["pp"]) != 15: return _fail("Item 38 failed")
	if not bool((BagSvc.call("use_item_on_party", DB, 0, 39, 0, sp_opt) as Dictionary).get("ok", false)) or int(DB.load_pokemon_instance("fb_mon_0").moves[0]["pp"]) != 35: return _fail("Item 39 failed")
	mon0 = DB.load_pokemon_instance("fb_mon_0"); mon0.moves[0]["pp"] = 10; mon0.moves[1]["pp"] = 1; DB.save_pokemon_instance(mon0)
	if not bool((BagSvc.call("use_item_on_party", DB, 0, 40, -1, sp_opt) as Dictionary).get("ok", false)) or int(DB.load_pokemon_instance("fb_mon_0").moves[0]["pp"]) != 20 or int(DB.load_pokemon_instance("fb_mon_0").moves[1]["pp"]) != 11: return _fail("Item 40 failed")
	if not bool((BagSvc.call("use_item_on_party", DB, 0, 41, -1, sp_opt) as Dictionary).get("ok", false)) or int(DB.load_pokemon_instance("fb_mon_0").moves[0]["pp"]) != 35 or int(DB.load_pokemon_instance("fb_mon_0").moves[1]["pp"]) != 15: return _fail("Item 41 failed")

	# Vitamins 45..49, 52 + 252 cap + items 51 & 53 (pp_ups) + item 50 deferred
	mon0 = DB.load_pokemon_instance("fb_mon_0"); mon0.evs = [245, 0, 0, 0, 0, 0]; DB.save_pokemon_instance(mon0)
	BagSvc.call("grant_item", DB, 45, 2)
	var v45: Dictionary = BagSvc.call("use_item_on_party", DB, 0, 45, -1, sp_opt)
	if not bool(v45.get("ok", false)) or int(v45.get("ev_gained", 0)) != 7 or DB.load_pokemon_instance("fb_mon_0").evs[0] != 252:
		return _fail("Item 45 EV 245->252 failed: %s" % str(v45))
	if bool((BagSvc.call("use_item_on_party", DB, 0, 45, -1, sp_opt) as Dictionary).get("ok", false)): return _fail("Item 45 should refuse at 252")
	for vp in [[46, 1], [47, 2], [49, 3], [52, 4], [48, 5]]:
		BagSvc.call("grant_item", DB, int(vp[0]), 1)
		if not bool((BagSvc.call("use_item_on_party", DB, 0, int(vp[0]), -1, sp_opt) as Dictionary).get("ok", false)) or DB.load_pokemon_instance("fb_mon_0").evs[int(vp[1])] != 10:
			return _fail("Vitamin %d failed" % int(vp[0]))
	BagSvc.call("grant_item", DB, 51, 1); BagSvc.call("grant_item", DB, 53, 2); BagSvc.call("grant_item", DB, 50, 1)
	if not bool((BagSvc.call("use_item_on_party", DB, 0, 51, 1, sp_opt) as Dictionary).get("ok", false)) or int(DB.load_pokemon_instance("fb_mon_0").moves[1]["pp_max"]) != 18: return _fail("Item 51 failed")
	if not bool((BagSvc.call("use_item_on_party", DB, 0, 53, 1, sp_opt) as Dictionary).get("ok", false)) or int(DB.load_pokemon_instance("fb_mon_0").moves[1]["pp_max"]) != 24: return _fail("Item 53 failed")
	if bool((BagSvc.call("use_item_on_party", DB, 0, 53, 1, sp_opt) as Dictionary).get("ok", false)): return _fail("Item 53 should refuse at pp_ups==3")
	if bool((BagSvc.call("use_item_on_party", DB, 0, 50, -1, sp_opt) as Dictionary).get("ok", false)) or DB.get_inventory_qty(50, 2) != 1: return _fail("Item 50 should defer")

	# 4. Repels (79, 76, 77) via RepelService + DB persistence.
	var repel := RepelServiceRef.new()
	BagSvc.call("grant_item", DB, 79, 2); BagSvc.call("grant_item", DB, 76, 1); BagSvc.call("grant_item", DB, 77, 1)
	var rep1: Dictionary = BagSvc.call("use_repel", DB, 79, repel)
	var bs_rep: Dictionary = DB.get_battle_settings()
	if not bool(rep1.get("ok", false)) or int(rep1.get("steps_remaining", 0)) != 100 or DB.get_inventory_qty(79, 1) != 1 or int(bs_rep.get("last_repel_item_id", 0)) != 79 or int(bs_rep.get("repel_steps_remaining", 0)) != 100:
		return _fail("Repel 79 failed: %s / %s" % [str(rep1), str(bs_rep)])
	if bool((BagSvc.call("use_repel", DB, 76, repel) as Dictionary).get("ok", false)) or DB.get_inventory_qty(76, 1) != 1: return _fail("Repel should refuse while active")
	repel.steps_remaining = 0
	if int((BagSvc.call("use_repel", DB, 76, repel) as Dictionary).get("steps_remaining", 0)) != 200: return _fail("Repel 76 failed")
	repel.steps_remaining = 0
	if int((BagSvc.call("use_repel", DB, 77, repel) as Dictionary).get("steps_remaining", 0)) != 250: return _fail("Repel 77 failed")

	# 5. Give & Take held item (swap across pockets, refuse key/TM & 999 overflow).
	for hi in [224, 132, 43, 427, 318]: BagSvc.call("grant_item", DB, hi, 1)
	if not bool((BagSvc.call("give_held_item", DB, 0, 224) as Dictionary).get("ok", false)) or DB.load_pokemon_instance("fb_mon_0").held_item_id != 224: return _fail("give 224 failed")
	var gh2: Dictionary = BagSvc.call("give_held_item", DB, 0, 132)
	if not bool(gh2.get("ok", false)) or int(gh2.get("returned_item_id", 0)) != 224 or DB.get_inventory_qty(224, 1) != 1 or DB.get_inventory_qty(132, 5) != 0: return _fail("swap 224->132 failed")
	if not bool((BagSvc.call("give_held_item", DB, 0, 43) as Dictionary).get("ok", false)) or DB.get_inventory_qty(132, 5) != 1: return _fail("swap 132->43 failed")
	BagSvc.call("grant_item", DB, 43, 999)
	if bool((BagSvc.call("take_held_item", DB, 0) as Dictionary).get("ok", false)): return _fail("take should refuse at 999")
	DB.consume_inventory_item(43, 1, 2)
	if not bool((BagSvc.call("take_held_item", DB, 0) as Dictionary).get("ok", false)) or DB.load_pokemon_instance("fb_mon_0").held_item_id != 0 or DB.get_inventory_qty(43, 2) != 999: return _fail("take 43 failed")
	if bool((BagSvc.call("take_held_item", DB, 0) as Dictionary).get("ok", false)): return _fail("take empty should refuse")
	if bool((BagSvc.call("give_held_item", DB, 0, 427) as Dictionary).get("ok", false)) or bool((BagSvc.call("give_held_item", DB, 0, 318) as Dictionary).get("ok", false)):
		return _fail("give must refuse key/TM")

	# 6. BattleEngine unified inventory_item visibility check.
	BagSvc.call("grant_item", DB, 3, 4)
	var battle_bag: Dictionary = BattleEngineRef.new()._load_bag_from_db(DB)
	if int(battle_bag.get(3, 0)) != 4 or int(battle_bag.get(43, 0)) != 999: return _fail("BattleEngine bag visibility mismatch")

	print("[FIELD BAG TEST PASS] 6 pockets, 999 cap, field heals/status/revive/PP/vitamins/pp_ups/repel/give-take OK")
	_cleanup()
	return true
