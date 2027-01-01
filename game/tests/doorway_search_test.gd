extends Node

## game/tests/doorway_search_test.gd — Item 162 (P7-2) Doorway Search, Item Tables,
## 409 DC Pickups, Old-Save Back-Grant, and 1,000-Trial Exploration Stress Batch.
## Contract: docs/agent_execution_guide.md §3.6–§3.7; Phase 7 plan §3, §4.1, §4.6.

const AssetDBRef := preload("res://rom/asset_db.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const CaricatureWalkerGrid := preload("res://world/caricature/caricature_walker_grid.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorView := preload("res://world/interior/interior_view.gd")
const MapConstants := preload("res://world/map_constants.gd")
const MapViewScript := preload("res://world/map_view.gd")
const MainScript := preload("res://scenes/main.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const StatsRef := preload("res://creatures/stats.gd")
const WardensRef := preload("res://story/wardens.gd")

const TEST_DB_PATH: String = "user://test/doorway_search_test.db"
const TEST_TMP_PATH: String = "user://test/doorway_search_test.db.tmp"
const ITEM_TABLES_PATH: String = "res://config/item_tables.json"
const SEARCH_SVC_PATH: String = "res://explore/doorway_search_service.gd"
const BAG_SVC_PATH: String = "res://inventory/field_bag_service.gd"

const ALL_10_CATEGORIES: Array[String] = ["medical", "grocery", "hardware", "roadside", "civic", "bigbox", "park", "haunted", "landmark", "ruin"]
const HOLDABLE_PACK_CATS: Array[String] = [
	"held-items", "choice", "type-enhancement", "plates", "memories", "species-specific",
	"type-protection", "in-a-pinch", "picky-healing", "bad-held-items", "training",
	"effort-training", "mega-stones", "medicine", "other", "jewels", "baking-only", "effort-drop",
]
const FORBIDDEN_PACK_CATS: Array[String] = [
	"z-crystals", "unused", "scarves", "catching-bonus", "all-mail",
	"event-items", "plot-advancement", "gameplay", "dynamax-crystals", "tera-shard",
]
const FORBIDDEN_ITEM_IDS: Array[int] = [534, 535, 889, 890, 891, 892]
const DEFAULT_STRESS_SEED: int = 202616202

func _cleanup(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null: n.get_parent().remove_child(n)
			n.free()
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _reset_db() -> void:
	_cleanup(); DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH); DB.init_db()

func _fail(msg: String, nodes: Array = []) -> bool:
	push_error("FAIL [doorway_search_test]: %s" % msg); _cleanup(nodes); return false

func _bag_total() -> int:
	var tot := 0
	for r in DB.get_all_inventory(): tot += int((r as Dictionary)["qty"])
	return tot

func _compile_all_dc_areas() -> Dictionary:
	var out: Dictionary = {}
	for a_v in Neighbourhoods.areas_of("city:washington-dc"):
		if not (a_v is Dictionary): continue
		var a: Dictionary = a_v
		var mdoc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/caricature/" + str(a.get("map", ""))))
		if mdoc is Dictionary: out[str(a.get("id", ""))] = CaricatureMap.compile(a, mdoc as Dictionary, MapConstants.MAP_SEED)
	return out

func _check_item_tables_schema(SearchSvc: Variant) -> String:
	if not FileAccess.file_exists(ITEM_TABLES_PATH): return "Missing %s" % ITEM_TABLES_PATH
	var doc: Dictionary = SearchSvc.call("load_item_tables", ITEM_TABLES_PATH)
	if int(doc.get("schema_version", 0)) != 1: return "Expected schema_version == 1"
	var cats: Variant = doc.get("categories", {})
	if not (cats is Dictionary) or (cats as Dictionary).size() != 10: return "Expected 10 categories"
	var cats_d: Dictionary = cats
	var bmeta: Dictionary = AssetDBRef.item_meta_doc().get("items", {})
	var has_pack: bool = AssetDBRef.is_data_ready()
	var machines_by_item: Dictionary = AssetDBRef.machines().get("by_item", {}) if has_pack else {}
	var total_entries := 0; var distinct_ids := {}
	for cat_name in ALL_10_CATEGORIES:
		if not cats_d.has(cat_name): return "Missing PlaceCategory '%s'" % cat_name
		var tiers_v: Variant = (cats_d[cat_name] as Dictionary).get("tiers", {})
		if not (tiers_v is Dictionary): return "Missing tiers in '%s'" % cat_name
		for t_str in ["1", "2", "3"]:
			var arr_v: Variant = (tiers_v as Dictionary).get(t_str, [])
			if not (arr_v is Array) or (arr_v as Array).is_empty(): return "Empty tier %s in '%s'" % [t_str, cat_name]
			var seen_t := {}
			for ent_v in (arr_v as Array):
				if not (ent_v is Dictionary): return "Non-dict entry in %s t%s" % [cat_name, t_str]
				var ent: Dictionary = ent_v
				var iid: int = int(ent.get("item_id", 0)); var w: int = int(ent.get("weight", 0))
				var mn: int = int(ent.get("min_qty", 0)); var mx: int = int(ent.get("max_qty", 0))
				if iid <= 0 or w <= 0 or mn < 1 or mx < mn or mx > 999: return "Invalid entry %s in %s t%s" % [str(ent), cat_name, t_str]
				if seen_t.has(iid): return "Duplicate item_id %d in %s t%s" % [iid, cat_name, t_str]
				seen_t[iid] = true; distinct_ids[iid] = true; total_entries += 1
				if FORBIDDEN_ITEM_IDS.has(iid): return "Forbidden item_id %d in %s t%s" % [iid, cat_name, t_str]
				if (iid == 43 or (iid >= 126 and iid <= 189) or iid == 724 or iid == 725) and not bmeta.has(str(iid)):
					return "Holdable/berry item %d missing in battle_item_meta_gen8.json" % iid
				if has_pack:
					var pit: Dictionary = AssetDBRef.item(iid)
					if pit.is_empty(): return "item_id %d missing in pack items.json" % iid
					var p_id: int = int(pit.get("pocket_id", 0)); var p_cat: String = str(pit.get("category", ""))
					if p_id == 8: return "Key item %d forbidden in item_tables.json" % iid
					if FORBIDDEN_PACK_CATS.has(p_cat): return "Forbidden category '%s' on item %d" % [p_cat, iid]
					if (p_id == 5 or HOLDABLE_PACK_CATS.has(p_cat) or iid == 43) and not bmeta.has(str(iid)):
						return "Holdable item %d (%s) missing in battle_item_meta_gen8.json" % [iid, p_cat]
					if p_id == 4 and not machines_by_item.has(str(iid)): return "TM item %d missing in machines.json" % iid
	print("[SCHEMA OK] item_tables.json: 10x3 pools, entries=%d distinct=%d pack_checked=%s bmeta=%d" % [total_entries, distinct_ids.size(), str(has_pack), bmeta.size()])
	return ""

func _run_exploration_stress_batch(SearchSvc: Variant, BagSvc: Variant, compiled_dc: Dictionary, ord_sites: Array, lm_sites: Array) -> String:
	var env_seed: String = OS.get_environment("TENTH_SPRING_EXPLORE_SEED").strip_edges()
	var seed_val: int = env_seed.to_int() if (not env_seed.is_empty() and env_seed.is_valid_int()) else DEFAULT_STRESS_SEED
	var rng := RandomNumberGenerator.new(); rng.seed = seed_val

	var ball_samples: Array = []
	for aid_v in compiled_dc.keys():
		var comp: Dictionary = compiled_dc[aid_v]; var w: int = int(comp["w"]); var h: int = int(comp["h"]); var cls_b: PackedByteArray = comp["class"]
		for y in range(h):
			for x in range(w):
				if cls_b[y * w + x] == TileSynth2.TILE_ITEM_BALL:
					ball_samples.append([str(aid_v), x, y])
					if ball_samples.size() >= 40: break
			if ball_samples.size() >= 40: break
		if ball_samples.size() >= 40: break

	var sp_opt := {"species_data": {"base_stats": {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80}}}
	var total_searches := 0; var total_landmarks := 0; var total_pickups := 0; var total_bag_ops := 0; var max_stack_seen := 0
	var num_trials := 1000
	for t_idx in range(num_trials):
		if t_idx % 25 == 0:
			DB.begin_transaction()
			for tbl in ["inventory_item", "collected_item", "site_search_state", "key_item_flag", "neighbourhood_state", "party_slot", "pokemon_instance", "map_cell"]:
				DB.execute_query("DELETE FROM %s;" % tbl)
			DB.commit_transaction()
			BagSvc.call("grant_item", DB, 427, 1)
			var mon := PokemonRef.new()
			mon.uid = "stress_mon_%d" % t_idx; mon.dex = 328; mon.level = 30
			mon.ivs = [12, 12, 12, 12, 12, 12]; mon.evs = [0, 0, 0, 0, 0, 0]; mon.gender = 1; mon.stamina = 60
			mon.moves = [{"move_id": 33, "pp": 5, "pp_max": 35, "pp_ups": 0}]
			mon.recalc_stats(sp_opt["species_data"]); mon.current_hp = 20; mon.status = StatsRef.STATUS_PAR
			DB.save_pokemon_instance(mon); DB.set_party_slot(0, mon.uid)

		var act := rng.randi_range(0, 4)
		if act == 0 or act == 1:
			var s_rec: Dictionary = ord_sites[rng.randi_range(0, ord_sites.size() - 1)]
			var aid_s: String = str(s_rec["area_id"])
			var sres: Dictionary = SearchSvc.call("interact_locked_door", DB, aid_s, compiled_dc[aid_s], Vector2i(int(s_rec["x"]), int(s_rec["y"])), 1 + (t_idx % 10), AssetDBRef.DEFAULT_CACHE_DIR, MapConstants.MAP_SEED)
			if not bool(sres.get("ok", false)): return "Stress trial %d search failed: %s" % [t_idx, str(sres)]
			total_searches += 1
		elif act == 2:
			var l_rec: Dictionary = lm_sites[rng.randi_range(0, lm_sites.size() - 1)]
			var laid: String = str(l_rec["area_id"])
			var lres: Dictionary = SearchSvc.call("interact_locked_door", DB, laid, compiled_dc[laid], Vector2i(int(l_rec["x"]), int(l_rec["y"])), 1, AssetDBRef.DEFAULT_CACHE_DIR, MapConstants.MAP_SEED)
			if not bool(lres.get("ok", false)): return "Stress trial %d landmark failed: %s" % [t_idx, str(lres)]
			total_landmarks += 1
		elif act == 3:
			var b_rec: Array = ball_samples[rng.randi_range(0, ball_samples.size() - 1)]
			var baid: String = str(b_rec[0]); var bx: int = int(b_rec[1]); var by: int = int(b_rec[2])
			var mv_cls: Script = MapViewScript
			var biid: int = int(mv_cls.call("resolve_outdoor_ball_item_id", baid, bx, by))
			BagSvc.call("collect_pickup_atomic", DB, CaricatureWalkerGrid.ball_item_key(baid, bx, by), baid, "ball", "Item #%d" % biid, biid, "", AssetDBRef.DEFAULT_CACHE_DIR, 1)
			total_pickups += 1
		else:
			var sub := rng.randi_range(0, 3)
			if sub == 0: BagSvc.call("grant_item", DB, 30, 1); BagSvc.call("use_item_on_party", DB, 0, 30, -1, sp_opt)
			elif sub == 1: BagSvc.call("grant_item", DB, 224, 1); BagSvc.call("give_held_item", DB, 0, 224)
			elif sub == 2: BagSvc.call("take_held_item", DB, 0)
			else: BagSvc.call("grant_item", DB, 17, 999); BagSvc.call("grant_item", DB, 17, 50)
			total_bag_ops += 1

		if DB.get_inventory_qty(427, 8) != 1: return "Stress trial %d lost key item 427!" % t_idx
		for row_v in DB.get_all_inventory():
			var q: int = int((row_v as Dictionary).get("qty", -1))
			if q < 1 or q > 999: return "Stress trial %d out-of-bounds stack qty=%d" % [t_idx, q]
			if q > max_stack_seen: max_stack_seen = q
		if not DB.query_rows("SELECT 1 FROM map_cell LIMIT 1;").is_empty(): return "Stress trial %d GI1 violation" % t_idx

	print("[EXPLORE BATCH PASS] trials=%d/%d seed=%d searches=%d landmarks=%d pickups=%d bag_ops=%d max_stack=%d key_drops=0 gi1_ok=true" % [num_trials, num_trials, seed_val, total_searches, total_landmarks, total_pickups, total_bag_ops, max_stack_seen])
	return ""

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe(): return _fail("DB.assert_test_safe failed")
	if not FileAccess.file_exists(ITEM_TABLES_PATH): return _fail("Missing %s" % ITEM_TABLES_PATH)
	if not ResourceLoader.exists(SEARCH_SVC_PATH): return _fail("Missing %s" % SEARCH_SVC_PATH)
	if not ResourceLoader.exists(BAG_SVC_PATH): return _fail("Missing %s" % BAG_SVC_PATH)
	var SearchSvc: Variant = load(SEARCH_SVC_PATH); var BagSvc: Variant = load(BAG_SVC_PATH)
	if SearchSvc == null or BagSvc == null: return _fail("Failed to load services")

	# 1. Schema validation (items.json + battle_item_meta_gen8.json + machines.json).
	var schema_err := _check_item_tables_schema(SearchSvc)
	if not schema_err.is_empty(): return _fail(schema_err)

	# 2. Exact 263 ordinary sites + 5 landmark doors across all 21 DC maps (no double-counting).
	var compiled_dc := _compile_all_dc_areas()
	if compiled_dc.size() != 21: return _fail("Expected 21 DC areas, got %d" % compiled_dc.size())
	var enum_res: Dictionary = SearchSvc.call("enumerate_dc_locked_sites", compiled_dc)
	var ord_sites: Array = enum_res.get("ordinary", []); var lm_sites: Array = enum_res.get("landmarks", [])
	if ord_sites.size() != 263: return _fail("Expected exact 263 ordinary locked sites across DC, got %d" % ord_sites.size())
	if int(enum_res.get("ordinary_door_tiles", 0)) != 294: return _fail("Expected 294 ordinary locked door tiles, got %d" % int(enum_res.get("ordinary_door_tiles", 0)))
	if lm_sites.size() != 5: return _fail("Expected exact 5 locked landmark doors, got %d" % lm_sites.size())

	var pin_key: String = str(SearchSvc.get("DUPONT_BICYCLE_HARDWARE_SITE_KEY"))
	var found_pin := false; var cat_counts := {}
	for s_v in ord_sites:
		var s: Dictionary = s_v; var c: String = str(s["category"])
		cat_counts[c] = int(cat_counts.get(c, 0)) + 1
		if str(s["site_key"]) == pin_key:
			found_pin = true
			if c != "hardware": return _fail("Pinned Dupont site expected hardware, got %s" % c)
	if not found_pin: return _fail("Pinned Dupont hardware site %s not found" % pin_key)
	for l_v in lm_sites:
		var lc: String = str((l_v as Dictionary)["category"]); cat_counts[lc] = int(cat_counts.get(lc, 0)) + 1
	for req_cat in ALL_10_CATEGORIES:
		if int(cat_counts.get(req_cat, 0)) <= 0: return _fail("R5 gap: category '%s' missing (%s)" % [req_cat, str(cat_counts)])

	# 3. Hand-worked vectors: state 0 -> 1 -> 2 -> picked clean, and double-door canonicalization.
	_reset_db()
	var dup_comp: Dictionary = compiled_dc["hood:washington-dc:dupont-circle"]
	var r1: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(53, 46), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if not bool(r1.get("ok", false)) or int(r1.get("state", -1)) != 1 or (r1.get("finds", []) as Array).size() != 2: return _fail("Pinned 1st search failed")
	var f1a: Dictionary = (r1["finds"] as Array)[0]; var f1b: Dictionary = (r1["finds"] as Array)[1]
	if int(f1a["item_id"]) != 4 or int(f1a["qty"]) != 3 or int(f1b["item_id"]) != 12 or int(f1b["qty"]) != 1 or r1["lines"] != ["You found {item:4} x 3!", "You found {item:12}!"]:
		return _fail("Pinned 1st vector mismatch: %s" % str(r1))
	if DB.get_inventory_qty(4, 3) != 3 or DB.get_inventory_qty(12, 3) != 1: return _fail("Pinned 1st search did not grant items")
	var r2: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(53, 46), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if int(r2.get("state", -1)) != 2 or (r2.get("finds", []) as Array).size() != 1 or int(((r2["finds"] as Array)[0] as Dictionary)["item_id"]) != 12 or DB.get_inventory_qty(12, 3) != 2:
		return _fail("Pinned 2nd vector mismatch: %s" % str(r2))
	var r3: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(53, 46), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if not bool(r3.get("picked_clean", false)) or not (r3.get("finds", []) as Array).is_empty() or r3["lines"] != ["Picked clean. Nothing left here."] or DB.get_inventory_qty(12, 3) != 2:
		return _fail("Pinned 3rd search mismatch: %s" % str(r3))

	var dd1: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(42, 88), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	var dd2: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(43, 88), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	var dd3: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(42, 88), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if str(dd1.get("site_key", "")) != "hood:washington-dc:dupont-circle:42,88" or str(dd2.get("site_key", "")) != "hood:washington-dc:dupont-circle:42,88" or str(dd1.get("category", "")) != "grocery" or int(dd1["state"]) != 1 or int(dd2["state"]) != 2 or not bool(dd3.get("picked_clean", false)):
		return _fail("Double door canonicalization/state mismatch")
	if int(((dd1["finds"] as Array)[0] as Dictionary)["item_id"]) != 127 or int(((dd1["finds"] as Array)[1] as Dictionary)["item_id"]) != 132 or int(((dd2["finds"] as Array)[0] as Dictionary)["item_id"]) != 128:
		return _fail("Double door vector mismatch")

	# 3b. Item 281 (F230): Salvage perk (+1 find per search, duplicate items grouped into one line).
	var base_d1: Array = (r1["finds"] as Array).duplicate(true)
	var base_d2: Array = (r2["finds"] as Array).duplicate(true)
	var base_dd1: Array = (dd1["finds"] as Array).duplicate(true)
	var base_dd2: Array = (dd2["finds"] as Array).duplicate(true)
	_reset_db()
	var nm_comp: Dictionary = compiled_dc["hood:washington-dc:national-mall"]
	var base_lm_res: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:national-mall", nm_comp, Vector2i(71, 34), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	var base_lm: Array = (base_lm_res["finds"] as Array).duplicate(true)
	if base_lm.size() != 1:
		return _fail("Salvage baseline famous door expected 1 find, got %d" % base_lm.size())

	_reset_db()
	WardensRef.record_warden_win(DB, "warden_middle_atlantic", false, 0)
	var s1: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(53, 46), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if (s1["finds"] as Array).size() != 3:
		return _fail("Salvage 1st search at (53,46) expected 3 finds, got %d" % (s1["finds"] as Array).size())
	for bi in range(base_d1.size()):
		if (s1["finds"] as Array)[bi] != base_d1[bi]:
			return _fail("Salvage 1st search altered baseline find %d: %s vs %s" % [bi, str((s1["finds"] as Array)[bi]), str(base_d1[bi])])
	if s1["lines"] != ["You found {item:4} x 3!", "You found {item:12} x 2!"]:
		return _fail("Salvage 1st search lines mismatch: %s" % str(s1["lines"]))
	var s2: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(53, 46), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if (s2["finds"] as Array).size() != 2 or (s2["finds"] as Array)[0] != base_d2[0]:
		return _fail("Salvage 2nd search at (53,46) mismatch: %s" % str(s2))
	if s2["lines"] != ["You found {item:12}!", "You found {item:4} x 2!"]:
		return _fail("Salvage 2nd search lines mismatch: %s" % str(s2["lines"]))
	var s3: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(53, 46), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if not bool(s3.get("picked_clean", false)) or not (s3["finds"] as Array).is_empty():
		return _fail("Salvage 3rd search at (53,46) not picked clean: %s" % str(s3))
	if DB.get_inventory_qty(4, 3) != 5 or DB.get_inventory_qty(12, 3) != 3 or _bag_total() != 8:
		return _fail("Salvage (53,46) bag mismatch: item4=%d item12=%d total=%d" % [DB.get_inventory_qty(4, 3), DB.get_inventory_qty(12, 3), _bag_total()])

	_reset_db()
	WardensRef.record_warden_win(DB, "warden_middle_atlantic", false, 0)
	var sd1: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(42, 88), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if (sd1["finds"] as Array).size() != 3 or (sd1["finds"] as Array)[0] != base_dd1[0] or (sd1["finds"] as Array)[1] != base_dd1[1]:
		return _fail("Salvage 1st search at (42,88) mismatch: %s" % str(sd1))
	if sd1["lines"] != ["You found {item:127}!", "You found {item:132} x 3!"]:
		return _fail("Salvage 1st search at (42,88) lines mismatch: %s" % str(sd1["lines"]))
	var sd2: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(43, 88), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if (sd2["finds"] as Array).size() != 2 or (sd2["finds"] as Array)[0] != base_dd2[0]:
		return _fail("Salvage 2nd search at (42,88) mismatch: %s" % str(sd2))
	if sd2["lines"] != ["You found {item:128} x 2!", "You found {item:31}!"]:
		return _fail("Salvage 2nd search at (42,88) lines mismatch: %s" % str(sd2["lines"]))
	var sd3: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(42, 88), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if not bool(sd3.get("picked_clean", false)) or not (sd3["finds"] as Array).is_empty():
		return _fail("Salvage 3rd search at (42,88) not picked clean")
	if DB.get_inventory_qty(127, 5) != 1 or DB.get_inventory_qty(132, 5) != 3 or DB.get_inventory_qty(128, 5) != 2 or DB.get_inventory_qty(31, 2) != 1 or _bag_total() != 7:
		return _fail("Salvage (42,88) bag mismatch: total=%d" % _bag_total())

	_reset_db()
	WardensRef.record_warden_win(DB, "warden_middle_atlantic", false, 0)
	var slm1: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:national-mall", nm_comp, Vector2i(71, 34), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if (slm1["finds"] as Array).size() != 2 or (slm1["finds"] as Array)[0] != base_lm[0] or int(slm1.get("state", -1)) != 2:
		return _fail("Salvage famous door mismatch: %s" % str(slm1))
	var slm_exp := {}
	for sf in (slm1["finds"] as Array):
		slm_exp[int(sf["item_id"])] = int(slm_exp.get(int(sf["item_id"]), 0)) + int(sf["qty"])
	var slm_exp_tot := 0
	for k in slm_exp: slm_exp_tot += int(slm_exp[k])
	if _bag_total() != slm_exp_tot:
		return _fail("Salvage famous door bag total mismatch: got %d expected %d" % [_bag_total(), slm_exp_tot])
	var slm2: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:national-mall", nm_comp, Vector2i(71, 34), 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
	if not bool(slm2.get("picked_clean", false)) or not (slm2["finds"] as Array).is_empty():
		return _fail("Salvage famous door 2nd search not picked clean")

	# 4. Decision 117 tiers at 0, 1, 2, 4, 5 finished hoods + haunted + Lincoln Memorial.
	_reset_db()
	if int(SearchSvc.call("resolve_loot_tier", DB, "hood:washington-dc:dupont-circle", "hardware")) != 1 or int(SearchSvc.call("resolve_loot_tier", DB, "hood:washington-dc:dupont-circle", "haunted")) != 3 or int(SearchSvc.call("resolve_loot_tier", DB, "hood:washington-dc:lincoln-memorial", "medical")) != 3:
		return _fail("Tier baseline (0 hoods / haunted / Lincoln) failed")
	var dc_hoods := ["hood:washington-dc:national-mall", "hood:washington-dc:tidal-basin", "hood:washington-dc:dupont-circle", "hood:washington-dc:capitol-hill", "hood:washington-dc:union-station"]
	DB.upsert_neighbourhood_state(dc_hoods[0], "city:washington-dc", 3, "first_pick", 100)
	if int(SearchSvc.call("resolve_loot_tier", DB, "hood:washington-dc:dupont-circle", "hardware")) != 1: return _fail("Expected tier 1 at 1 hood")
	DB.upsert_neighbourhood_state(dc_hoods[1], "city:washington-dc", 3, "first_pick", 101)
	if int(SearchSvc.call("resolve_loot_tier", DB, "hood:washington-dc:dupont-circle", "hardware")) != 2: return _fail("Expected tier 2 at 2 hoods")
	DB.upsert_neighbourhood_state(dc_hoods[2], "city:washington-dc", 3, "pick", 102); DB.upsert_neighbourhood_state(dc_hoods[3], "city:washington-dc", 3, "pick", 103)
	if int(SearchSvc.call("resolve_loot_tier", DB, "hood:washington-dc:dupont-circle", "hardware")) != 2: return _fail("Expected tier 2 at 4 hoods")
	DB.upsert_neighbourhood_state(dc_hoods[4], "city:washington-dc", 3, "pick", 104)
	if int(SearchSvc.call("resolve_loot_tier", DB, "hood:washington-dc:dupont-circle", "hardware")) != 3: return _fail("Expected tier 3 at 5 hoods")

	# 5. R4 Determinism across fresh saves & traversal order + all 10x3 category/tier draws (R5).
	_reset_db()
	var det_a1: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(53, 46), 1, AssetDBRef.DEFAULT_CACHE_DIR, 4242)
	var det_b1: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(42, 88), 1, AssetDBRef.DEFAULT_CACHE_DIR, 4242)
	_reset_db()
	var det_b2: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(42, 88), 1, AssetDBRef.DEFAULT_CACHE_DIR, 4242)
	var det_a2: Dictionary = SearchSvc.call("interact_locked_door", DB, "hood:washington-dc:dupont-circle", dup_comp, Vector2i(53, 46), 1, AssetDBRef.DEFAULT_CACHE_DIR, 4242)
	if JSON.stringify(det_a1["finds"]) != JSON.stringify(det_a2["finds"]) or JSON.stringify(det_b1["finds"]) != JSON.stringify(det_b2["finds"]):
		return _fail("R4 determinism failed across reversed traversal order")
	for c_all in ALL_10_CATEGORIES:
		for t_all in [1, 2, 3]:
			var df: Array = SearchSvc.call("roll_finds", c_all, t_all, 1, 0, "test:%s:%d" % [c_all, t_all], 0)
			if df.size() != 1 or int((df[0] as Dictionary).get("item_id", 0)) <= 0: return _fail("R5 draw failed for %s t%d" % [c_all, t_all])

	# 6. Five landmark doors: bespoke line + 1st-time one-time draw -> stripped(2), 2nd bespoke line only.
	_reset_db()
	for l_v in lm_sites:
		var lm: Dictionary = l_v; var laid: String = str(lm["area_id"]); var lpos := Vector2i(int(lm["x"]), int(lm["y"]))
		var pre_bag := _bag_total()
		var lr1: Dictionary = SearchSvc.call("interact_locked_door", DB, laid, compiled_dc[laid], lpos, 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
		var llines1: Array = lr1.get("lines", [])
		if not bool(lr1.get("ok", false)) or int(lr1.get("state", -1)) != 2 or (lr1.get("finds", []) as Array).size() != 1 or llines1.size() != 2 or str(llines1[0]) == "The door is locked." or str(llines1[0]).length() < 20:
			return _fail("Landmark 1st interact failed for %s: %s" % [str(lm["site_key"]), str(lr1)])
		if str(lm["site_key"]) == "hood:washington-dc:national-mall:71,34" and int(((lr1["finds"] as Array)[0] as Dictionary)["item_id"]) != 29:
			return _fail("Castle landmark vector expected item 29")
		var mid_bag := _bag_total()
		if mid_bag <= pre_bag: return _fail("Landmark 1st interact did not grant item")
		var lr2: Dictionary = SearchSvc.call("interact_locked_door", DB, laid, compiled_dc[laid], lpos, 1, AssetDBRef.DEFAULT_CACHE_DIR, 0)
		var llines2: Array = lr2.get("lines", [])
		if not (lr2.get("finds", []) as Array).is_empty() or llines2.size() != 1 or str(llines2[0]) != str(llines1[0]) or _bag_total() != mid_bag:
			return _fail("Landmark 2nd interact failed for %s" % str(lm["site_key"]))

	# 7. All 409 DC pickups reach bag (136 balls + 219 hidden + 53 indoor items, the old station's four among them, + 1 move_scroll_533).
	_reset_db()
	var n_balls := 0; var n_hidden := 0; var n_indoor := 0; var mv_cls2: Script = MapViewScript
	for aid_v in compiled_dc.keys():
		var aid_p: String = str(aid_v); var comp_p: Dictionary = compiled_dc[aid_v]
		var w_p: int = int(comp_p["w"]); var h_p: int = int(comp_p["h"]); var cls_p: PackedByteArray = comp_p["class"]
		for py in range(h_p):
			for px in range(w_p):
				if cls_p[py * w_p + px] == TileSynth2.TILE_ITEM_BALL:
					var biid: int = int(mv_cls2.call("resolve_outdoor_ball_item_id", aid_p, px, py))
					var bres: Dictionary = BagSvc.call("collect_pickup_atomic", DB, CaricatureWalkerGrid.ball_item_key(aid_p, px, py), aid_p, "ball", "Item #%d" % biid, biid, "", AssetDBRef.DEFAULT_CACHE_DIR, 1)
					if not bool(bres.get("collected", false)): return _fail("Ball pickup failed")
					n_balls += 1
		for hi_v in comp_p.get("hidden_items", []):
			var hi: Dictionary = hi_v; var hiid: int = int(BagSvc.call("parse_item_token_id", str(hi.get("item", ""))))
			if hiid <= 0 or not bool((BagSvc.call("collect_pickup_atomic", DB, MapViewScript.hidden_item_key(aid_p, int(hi["x"]), int(hi["y"])), aid_p, "hidden", str(hi.get("item", "")), hiid, "", AssetDBRef.DEFAULT_CACHE_DIR, 1) as Dictionary).get("collected", false)):
				return _fail("Hidden pickup failed in %s" % aid_p)
			n_hidden += 1
	for ipath in InteriorMap.list_all_dc_interior_paths():
		var idoc := InteriorMap.load_json(ipath); var int_id: String = str(idoc.get("id", ""))
		for fl_v in (idoc.get("floors", []) as Array):
			var fl: Dictionary = fl_v; var fid: String = str(fl.get("floor_id", "0"))
			for it_v in (fl.get("items", []) as Array):
				var it_d: Dictionary = it_v; var raw_nm: String = str(it_d.get("name", ""))
				var flag_k: String = "move_scroll_533" if (str(it_d.get("id", "")) == "dc_lincoln_b1_sacred" or raw_nm.contains("{move:533}")) else ""
				var iiid: int = 0 if not flag_k.is_empty() else int(BagSvc.call("parse_item_token_id", raw_nm))
				if (flag_k.is_empty() and iiid <= 0) or not bool((BagSvc.call("collect_pickup_atomic", DB, InteriorView.indoor_item_key(int_id, fid, it_d), int_id, "indoor", raw_nm, iiid, flag_k, AssetDBRef.DEFAULT_CACHE_DIR, 1) as Dictionary).get("collected", false)):
					return _fail("Indoor pickup failed in %s" % int_id)
				n_indoor += 1
	if n_balls != 136 or n_hidden != 219 or n_indoor != 54 or _bag_total() != 408 or not DB.has_key_item_flag("move_scroll_533"):
		return _fail("409 pickup totals mismatch: b=%d h=%d i=%d bag=%d" % [n_balls, n_hidden, n_indoor, _bag_total()])

	# 8. One-time old-save back-grant (pickups_granted_v1) on a v10 save copy with collected rows.
	_reset_db()
	DB.mark_item_collected("ball:hood:washington-dc:national-mall:16:26", "hood:washington-dc:national-mall", "ball", "Item #17", 1000)
	DB.mark_item_collected("hidden:camp:washington-dc:53:15", "camp:washington-dc", "hidden", "Item #17", 1001)
	DB.mark_item_collected("indoor:dc:washington-monument:dc_mon_1f_item", "dc:washington-monument", "indoor", "Item #210", 1002)
	DB.mark_item_collected("indoor:dc:lincoln-memorial:dc_lincoln_b1_sacred", "dc:lincoln-memorial", "indoor", "{move:533} Scroll", 1003)
	var bg1: Dictionary = BagSvc.call("backgrant_collected_pickups_if_needed", DB, AssetDBRef.DEFAULT_CACHE_DIR, 1)
	if not bool(bg1.get("ran", false)) or int(bg1.get("granted_items", 0)) != 3 or int(bg1.get("granted_flags", 0)) != 1 or not DB.has_key_item_flag("pickups_granted_v1") or not DB.has_key_item_flag("move_scroll_533") or DB.get_inventory_qty(210, 1) != 1 or _bag_total() != 3:
		return _fail("Back-grant 1st run failed: %s" % str(bg1))
	if bool((BagSvc.call("backgrant_collected_pickups_if_needed", DB, AssetDBRef.DEFAULT_CACHE_DIR, 1) as Dictionary).get("ran", false)) or _bag_total() != 3:
		return _fail("Back-grant must run only once")

	# 9. Live MapView + InteriorView integration test (doorway search, landmark door, ball, indoor scroll).
	_reset_db()
	var main_node: Node2D = MainScript.new()
	var mv: Node = main_node.distort_to_place("city:washington-dc", true, self)
	if mv == null: return _fail("distort_to_place failed", [main_node])
	mv.get_player_walker().live_input_enabled = false
	DB.upsert_neighbourhood_state("hood:washington-dc:dupont-circle", "city:washington-dc", 2, "first_pick", 100)
	DB.upsert_neighbourhood_state("hood:washington-dc:national-mall", "city:washington-dc", 2, "first_pick", 100)
	mv.place_player_in_area("hood:washington-dc:dupont-circle", Vector2i(53, 47), "N")
	if not mv.trigger_interact_for_walker(): return _fail("MapView Dupont door interact failed", [mv, main_node])
	var dbox: Control = mv.get_dialogue_box()
	if not str(dbox.current_text()).begins_with("You found "): return _fail("Expected 'You found ...'", [mv, main_node])
	dbox.close(); mv.trigger_interact_for_walker(); dbox.close(); mv.trigger_interact_for_walker()
	if str(dbox.current_text()) != "Picked clean. Nothing left here.": return _fail("Expected 'Picked clean.'", [mv, main_node])
	dbox.close()
	mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(71, 35), "N")
	if not mv.trigger_interact_for_walker() or not str(dbox.current_text()).contains("Smithsonian Castle"): return _fail("Castle landmark mismatch", [mv, main_node])
	dbox.close()
	mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(16, 27), "N")
	var ball16_id: int = int(mv_cls2.call("resolve_outdoor_ball_item_id", "hood:washington-dc:national-mall", 16, 26))
	var pre_b16: int = DB.get_inventory_qty(ball16_id)
	if not mv.trigger_interact_for_walker() or DB.get_inventory_qty(ball16_id) != pre_b16 + 1: return _fail("MapView ball pickup failed", [mv, main_node])
	dbox.close()
	var iv := InteriorView.new(); add_child(iv)
	iv.load_interior("dc:lincoln-memorial", 1, AssetDBRef.DEFAULT_CACHE_DIR, true)
	iv.enable_walking(Vector2i(-1, -1), "N", {}, null, DB)
	iv.get_player_walker().live_input_enabled = false; iv.get_player_walker().place_at(Vector2i(15, 11), "E", false)
	if not iv.trigger_interact_for_walker() or not DB.has_key_item_flag("move_scroll_533"): return _fail("InteriorView scroll failed", [iv, mv, main_node])
	iv.get_dialogue_box().close(); remove_child(iv); iv.free(); remove_child(mv); mv.free(); main_node.free()

	# 10. Seeded 1,000-trial exploration stress batch (§3.6:420-427).
	_reset_db()
	var stress_err := _run_exploration_stress_batch(SearchSvc, BagSvc, compiled_dc, ord_sites, lm_sites)
	if not stress_err.is_empty(): return _fail(stress_err)

	print("[DOORWAY SEARCH TEST PASS] 263 sites, 5 landmarks, 409 pickups, back-grant, live MapView/InteriorView, 1000-trial batch OK")
	_cleanup()
	return true
