extends Node

## game/tests/street_pokemon_test.gd — Item 140 (Phase 6 Slice P6-4) Street Pokémon Battles & Permanent Clearing
## Contract: docs/implementation_plan_encounters_and_catching.md §3.1, §4.2, §4.5, §4.7, §6.2, §7 P6-4, §7g;
##           Decisions 96B & 103; F136 / F137.

const MainScript := preload("res://scenes/main.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const PokemonInstanceRef := preload("res://creatures/pokemon.gd")
const EncounterRoller := preload("res://encounters/encounter_roller.gd")
const LevelRule := preload("res://encounters/level_rule.gd")
const ExpeditionRecovery := preload("res://explore/expedition_recovery.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const CaricatureWalkerGrid := preload("res://world/caricature/caricature_walker_grid.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")

const TEST_DB_PATH := "user://test/street_pokemon_test.db"
const TEST_TMP_PATH := "user://test/street_pokemon_test.db.tmp"
const TEST_ICON_CACHE_DIR := "user://test/street_pokemon_icon_cache"
const MALL_AREA := "hood:washington-dc:national-mall"
const GEORGETOWN_AREA := "hood:washington-dc:georgetown"

func _fail(msg: String) -> bool:
	push_error("FAIL [street_pokemon_test]: " + msg)
	return false

func _rm_test_files() -> void:
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	for dex in [396, 406, 401, 52, 10]:
		var ip := ProjectSettings.globalize_path(TEST_ICON_CACHE_DIR + "/icons/pokemon_box/%d.png" % dex)
		if FileAccess.file_exists(ip):
			DirAccess.remove_absolute(ip)

func _ensure_test_icons(dexes: Array[int]) -> bool:
	var dir_abs := ProjectSettings.globalize_path(TEST_ICON_CACHE_DIR + "/icons/pokemon_box")
	DirAccess.make_dir_recursive_absolute(dir_abs)
	for dex in dexes:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for y in range(6, 28):
			for x in range(6, 26):
				img.set_pixel(x, y, Color8(48 + (dex % 150), 120, 190, 255))
		if img.save_png(dir_abs.path_join("%d.png" % dex)) != OK:
			return false
	AssetDBRef.clear_memory_cache()
	return true

func _reset_db() -> void:
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")

func _free_nodes(nodes: Array) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()

func _cleanup(nodes: Array = []) -> void:
	_free_nodes(nodes)
	DB.close()
	_rm_test_files()
	AssetDBRef.clear_memory_cache()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

static func _stub_species(dex: int) -> Dictionary:
	var gr := -1 if dex == 81 else 4
	return {
		"dex": dex,
		"types": ["fire"] if dex == 607 else ["normal"],
		"gender_rate": gr,
		"capture_rate": 255,
		"base_exp": 64,
		"growth_rate_id": 2,
		"abilities": [18 if dex == 607 else 50],
		"hidden_ability_id": 0,
		"base_stats": {"hp": 45, "atk": 65, "def": 45, "spa": 65, "spd": 45, "spe": 75 if dex == 607 else 50},
		"ev_yield": {"hp": 0, "atk": 1, "def": 0, "spa": 0, "spd": 0, "spe": 0},
	}

static func _stub_move(mid: int) -> Dictionary:
	if mid == 999:
		return {"id": 999, "type": "normal", "damage_class": "physical", "power": 250, "accuracy": 100, "pp": 10, "priority": 2, "target": "selected-pokemon"}
	if mid == 150:
		return {"id": 150, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "user"}
	return {"id": mid, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "selected-pokemon"}

func _make_mon(uid: String, dex: int, lv: int, hp_override: int = -1, move_ids: Array[int] = [33]) -> RefCounted:
	var r := RandomNumberGenerator.new()
	r.seed = abs(uid.hash()) + 17
	var sp := _stub_species(dex)
	var inst := PokemonInstanceRef.generate_wild(dex, lv, r, {"uid": uid, "species_data": sp, "move_lookup": Callable(self, "_stub_move"), "learnset": []})
	var ms: Array[Dictionary] = []
	for mid in move_ids:
		var pp := int(_stub_move(mid)["pp"])
		ms.append({"move_id": mid, "pp": pp, "pp_max": pp})
	inst.moves = ms
	inst.recalc_stats(sp)
	inst.current_hp = hp_override if hp_override >= 0 else int(inst.stats["hp"])
	return inst

func _send_key(kc: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = true; ev.echo = false
	Input.parse_input_event(ev); Input.flush_buffered_events()
	var rel := InputEventKey.new()
	rel.keycode = kc; rel.physical_keycode = kc; rel.pressed = false
	Input.parse_input_event(rel); Input.flush_buffered_events()

func _step_walker(w: PlayerWalker, dir: Vector2i) -> void:
	w.step_simulation(PlayerWalker.walk_step_duration() + 0.002, dir, false)

func _mount_main_dc(open_areas: Array[String], rng_seed: int = 0) -> Array:
	var now := int(Time.get_unix_time_from_system())
	for aid in open_areas:
		DB.upsert_neighbourhood_state(aid, "city:washington-dc", 2, "pick", now)
	var m: Node2D = MainScript.new()
	m.set_meta("skip_ready_boot", true)
	add_child(m)
	var mv: Node = m.distort_to_place("city:washington-dc", true)
	mv.set_tile_cache_dir(TEST_ICON_CACHE_DIR)
	mv.set_data_cache_dir(TEST_ICON_CACHE_DIR)
	var erng: RandomNumberGenerator = null
	if rng_seed > 0:
		erng = RandomNumberGenerator.new()
		erng.seed = rng_seed
	mv.set_encounter_rng_for_test(erng, Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	return [m, mv]

func _render_street_cell_for_tile(mv: Node, area_id: String, local_tile: Vector2i) -> void:
	var comp: Dictionary = mv._caricature_compiled_by_area[area_id]
	var gpos := CaricatureWalkerGrid.local_to_global(comp, local_tile.x, local_tile.y)
	var cell := CaricatureWalkerGrid.global_tile_to_cell(gpos.x, gpos.y)
	var c0 := cell.x * 32
	var r0 := (-cell.y - 1) * 32
	var cell_sp: Array = []
	for kv in (comp.get("street_pokemon", []) as Array):
		var k: Dictionary = kv
		var gx := int(k.get("anchor_gx", 0))
		var gy := int(k.get("anchor_gy", 0))
		if gx >= c0 and gx < c0 + 32 and gy >= r0 and gy < r0 + 32:
			cell_sp.append(k)
	var prev_no_rom := bool(mv._force_no_rom)
	mv._force_no_rom = false
	mv.call("_render_cell_stamps", cell.x, cell.y, {"street_pokemon": cell_sp, "reveal_state": 2})
	mv._force_no_rom = prev_no_rom

func _drain_battle_dialogue(bs: Node) -> void:
	for _i in range(140):
		if bs == null or not is_instance_valid(bs) or not bs.is_inside_tree():
			return
		bs.call("_process", 0.1)
		if bs == null or not is_instance_valid(bs) or not bs.is_inside_tree():
			return
		var sm: Dictionary = bs.call("get_submenus_state") as Dictionary
		if bool(sm.get("dialogue_open", false)) or bool(bs.call("is_animating")):
			_send_key(KEY_ENTER)
		elif not bool(bs.get("_end_fade_active")):
			return

func _flee_active_battle(m: Node2D) -> bool:
	for _i in range(12):
		if not m.is_battle_handoff_active():
			return true
		var bs: Node = m.get_active_battle_scene()
		if bs == null or not is_instance_valid(bs):
			return not m.is_battle_handoff_active()
		_drain_battle_dialogue(bs)
		if not m.is_battle_handoff_active():
			return true
		_send_key(KEY_RIGHT); _send_key(KEY_DOWN); _send_key(KEY_ENTER)
		_drain_battle_dialogue(bs)
	return not m.is_battle_handoff_active()

func _find_standable_neighbor(grid: CaricatureWalkerGrid, area_id: String, target: Vector2i) -> Dictionary:
	for ch in [[Vector2i(0, 1), "N"], [Vector2i(0, -1), "S"], [Vector2i(-1, 0), "E"], [Vector2i(1, 0), "W"]]:
		var stand: Vector2i = target + (ch[0] as Vector2i)
		if grid.is_local_tile_walkable(area_id, stand.x, stand.y):
			return {"stand": stand, "facing": str(ch[1]), "step_dir": -(ch[0] as Vector2i)}
	return {}

func _test_all_155_dc_street_keys_and_walkability() -> bool:
	_reset_db()
	var pair := _mount_main_dc([MALL_AREA, GEORGETOWN_AREA])
	var m: Node2D = pair[0]; var mv: Node = pair[1]
	var compiled_map: Dictionary = mv._caricature_compiled_by_area
	if compiled_map.size() != 21:
		_free_nodes([m]); return _fail("expected 21 compiled DC areas, got %d" % compiled_map.size())
	var grid: CaricatureWalkerGrid = mv.get_walker_grid()
	var keys_seen: Dictionary = {}
	var total := 0
	var local_differs_from_global := 0
	for aid_v in compiled_map.keys():
		var aid := str(aid_v)
		var comp: Dictionary = compiled_map[aid_v]
		var w := int(comp.get("w", 0)); var h := int(comp.get("h", 0))
		var solid_mask: PackedByteArray = comp["solid_mask"]
		for sp_v in (comp.get("street_pokemon", []) as Array):
			var sp: Dictionary = sp_v
			var dex := int(sp.get("dex", 0))
			var lx := int(sp.get("x", -1)); var ly := int(sp.get("y", -1))
			if dex < 1 or dex > 905 or lx < 3 or ly < 3 or lx >= w - 3 or ly >= h - 3:
				_free_nodes([m]); return _fail("invalid street_pokemon %s in %s" % [str(sp), aid])
			var key := DB.make_street_key(aid, lx, ly)
			var expected := "%s@%d,%d" % [aid, lx, ly]
			if key.is_empty() or key != expected or key != CaricatureWalkerGrid.street_pokemon_key(aid, lx, ly):
				_free_nodes([m]); return _fail("street_key mismatch: got '%s', expected '%s'" % [key, expected])
			if keys_seen.has(key):
				_free_nodes([m]); return _fail("duplicate street_key '%s'" % key)
			keys_seen[key] = true
			total += 1
			var gpos := CaricatureWalkerGrid.local_to_global(comp, lx, ly)
			if gpos != Vector2i(lx, ly):
				local_differs_from_global += 1
			if grid.is_local_tile_walkable(aid, lx, ly):
				_free_nodes([m]); return _fail("uncleared street tile %s was walkable!" % key)
			var solid_before := int(solid_mask[ly * w + lx])
			grid.mark_street_pokemon_cleared(aid, lx, ly)
			if not grid.is_local_tile_walkable(aid, lx, ly):
				_free_nodes([m]); return _fail("cleared street tile %s stayed stuck solid!" % key)
			if int(solid_mask[ly * w + lx]) != solid_before:
				_free_nodes([m]); return _fail("compiled solid_mask was mutated for %s" % key)
	if total != 155 or keys_seen.size() != 155:
		_free_nodes([m]); return _fail("expected 155 unique DC street keys, got total=%d unique=%d" % [total, keys_seen.size()])
	if local_differs_from_global < 100:
		_free_nodes([m]); return _fail("expected local != global for non-origin DC areas, got %d" % local_differs_from_global)
	_free_nodes([m])
	return true

func _test_should_clear_truth_table() -> bool:
	var cases := [
		["caught", 0, false, true], ["caught", 0, true, true],
		["ko", 0, false, true], ["win", 0, false, true],
		["fled", -1, false, false], ["fled", 0, false, false],
		["player_fled", -1, false, false], ["wild_fled", -1, false, false],
		["ko", 1, true, false], ["ko", 1, false, false],
		["ko", 0, true, false], ["win", 0, true, false],
		["loss", 1, true, false], ["defeat", 1, true, false],
		["", -1, false, false],
	]
	for c in cases:
		var got := bool(MainScript.should_clear_street_pokemon(str(c[0]), int(c[1]), bool(c[2])))
		if got != bool(c[3]):
			return _fail("should_clear_street_pokemon(%s,%d,%s)=%s expected %s" % [str(c[0]), int(c[1]), str(c[2]), str(got), str(c[3])])
	return true

func _test_level_bands_overworld_abilities_and_f136() -> bool:
	var r := RandomNumberGenerator.new()
	for s in range(1, 21):
		r.seed = 14000 + s
		var rm := EncounterRoller.build_street_pokemon_encounter(396, {
			"area_id": MALL_AREA, "starter_place_id": "city:washington-dc", "zone": "parkland", "time_band": "day", "trainer_level": 10,
			"species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move"),
		}, r)
		var lvm := int(rm.get("level", 0))
		if int(rm.get("dex", 0)) != 396 or (rm.get("level_band", Vector2i.ZERO) as Vector2i) != Vector2i(2, 10) or lvm < 2 or lvm > 10:
			return _fail("national-mall band/dex mismatch: %s" % str(rm))
		var rg := EncounterRoller.build_street_pokemon_encounter(52, {
			"area_id": GEORGETOWN_AREA, "starter_place_id": "city:washington-dc", "zone": "retail", "time_band": "night", "trainer_level": 22,
			"species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move"),
		}, r)
		var lvg := int(rg.get("level", 0))
		if int(rg.get("dex", 0)) != 52 or (rg.get("level_band", Vector2i.ZERO) as Vector2i) != Vector2i(12, 22) or lvg < 12 or lvg > 22:
			return _fail("georgetown band/dex mismatch: %s" % str(rg))
	# Ability #28 nature lock (fainted lead, ignores mint_nature)
	var fainted_sync := {"ability_id": 28, "original_nature": 3, "mint_nature": 15, "gender": 1, "level": 10, "current_hp": 0}
	for s2 in range(1, 13):
		r.seed = 24000 + s2
		var rs := EncounterRoller.build_street_pokemon_encounter(396, {
			"area_id": MALL_AREA, "starter_place_id": "city:washington-dc", "zone": "parkland", "trainer_level": 10, "lead_pokemon": fainted_sync,
			"species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move"),
		}, r)
		var wi: Object = rs["wild_instance"] as Object
		if int(wi.get("original_nature")) != 3:
			return _fail("ability #28 nature lock failed on street encounter: got nature %d" % int(wi.get("original_nature")))
	# Ability #56 opposite-gender lure (dual-gender vs genderless #81)
	var cc_lead := {"ability_id": 56, "original_nature": 0, "gender": 1, "level": 10}
	var female_hits := 0
	for s3 in range(1, 31):
		r.seed = 34000 + s3
		var rcc := EncounterRoller.build_street_pokemon_encounter(396, {
			"area_id": MALL_AREA, "starter_place_id": "city:washington-dc", "zone": "parkland", "trainer_level": 10, "lead_pokemon": cc_lead,
			"species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move"),
		}, r)
		if int((rcc["wild_instance"] as Object).get("gender")) == 2:
			female_hits += 1
	if female_hits < 12:
		return _fail("ability #56 female_hits too low: %d/30" % female_hits)
	r.seed = 34099
	var rgl := EncounterRoller.build_street_pokemon_encounter(81, {
		"area_id": GEORGETOWN_AREA, "starter_place_id": "city:washington-dc", "zone": "retail", "trainer_level": 10, "lead_pokemon": cc_lead,
		"species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move"),
	}, r)
	if int((rgl["wild_instance"] as Object).get("gender")) != 0:
		return _fail("ability #56 mutated genderless #81")
	# Ability #14 wild held-item boost
	var ce_hits := 0; var base_hits := 0
	var tbl := {"common": 17, "rare": 0}
	for s4 in range(1, 81):
		var r1 := RandomNumberGenerator.new(); r1.seed = 44000 + s4
		var r2 := RandomNumberGenerator.new(); r2.seed = 44000 + s4
		var w_ce: Object = EncounterRoller.build_street_pokemon_encounter(396, {
			"area_id": MALL_AREA, "starter_place_id": "city:washington-dc", "trainer_level": 10, "lead_pokemon": {"ability_id": 14, "level": 10},
			"wild_held_item_table": tbl, "species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move"),
		}, r1)["wild_instance"] as Object
		var w_base: Object = EncounterRoller.build_street_pokemon_encounter(396, {
			"area_id": MALL_AREA, "starter_place_id": "city:washington-dc", "trainer_level": 10, "lead_pokemon": {"ability_id": 50, "level": 10},
			"wild_held_item_table": tbl, "species_lookup": Callable(self, "_stub_species"), "move_lookup": Callable(self, "_stub_move"),
		}, r2)["wild_instance"] as Object
		if int(w_ce.get("held_item_id")) == 17: ce_hits += 1
		if int(w_base.get("held_item_id")) == 17: base_hits += 1
	if ce_hits <= base_hits:
		return _fail("ability #14 did not raise held item hits (ce=%d base=%d)" % [ce_hits, base_hits])
	return true

func _test_empty_and_zero_able_party_guards() -> bool:
	_reset_db()
	var pair := _mount_main_dc([MALL_AREA], 14011)
	var m: Node2D = pair[0]; var mv: Node = pair[1]
	var sp_tile := Vector2i(33, 33)
	var key := DB.make_street_key(MALL_AREA, sp_tile.x, sp_tile.y)
	_render_street_cell_for_tile(mv, MALL_AREA, sp_tile)
	if mv.get_street_pokemon_sprite_nodes(key).size() != 2:
		_free_nodes([m]); return _fail("expected 2 Sprite2D nodes for %s before guard test" % key)
	mv.place_player_in_area(MALL_AREA, Vector2i(33, 34), "N", false)
	_send_key(KEY_ENTER)
	if str(mv.get_dialogue_box().call("current_text")) != "A wild #396 watches you quietly.":
		_free_nodes([m]); return _fail("unexpected street line: '%s'" % str(mv.get_dialogue_box().call("current_text")))
	_send_key(KEY_ENTER)
	if m.is_battle_handoff_active() or m.get_node_or_null("FirstPartnerOverlayLayer") == null:
		_free_nodes([m]); return _fail("empty party street interact must open StarterPickModal")
	if DB.is_street_pokemon_cleared(key) or mv.get_walker_grid().is_local_tile_walkable(MALL_AREA, sp_tile.x, sp_tile.y) or mv.get_street_pokemon_sprite_nodes(key).size() != 2:
		_free_nodes([m]); return _fail("empty party guard wrongly cleared street sprite")
	var fpo := m.get_node("FirstPartnerOverlayLayer"); m.remove_child(fpo); fpo.free()
	mv.process_mode = Node.PROCESS_MODE_INHERIT
	# 0-able party guard via KEY_SPACE
	var fnt := _make_mon("sp_fnt", 607, 10, 0)
	DB.save_pokemon_instance(fnt); DB.set_party_slot(0, fnt.uid); DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	_send_key(KEY_SPACE)
	_send_key(KEY_SPACE)
	if m.is_battle_handoff_active() or str(mv.get_dialogue_box().call("current_text")) != ExpeditionRecovery.ZERO_ABLE_NOTICE:
		_free_nodes([m]); return _fail("0-able party street interact must show ZERO_ABLE_NOTICE, got '%s'" % str(mv.get_dialogue_box().call("current_text")))
	if DB.is_street_pokemon_cleared(key) or mv.get_walker_grid().is_local_tile_walkable(MALL_AREA, sp_tile.x, sp_tile.y) or mv.get_street_pokemon_sprite_nodes(key).size() != 2:
		_free_nodes([m]); return _fail("0-able party guard wrongly cleared street sprite")
	_free_nodes([m])
	return true

func _test_flee_ko_catch_blackout_and_reload() -> bool:
	_reset_db()
	var lead := _make_mon("sp_lead", 607, 40, -1, [999, 33])
	DB.save_pokemon_instance(lead); DB.set_party_slot(0, lead.uid)
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	DB.add_inventory_item(0, 79, 2); DB.set_battle_setting_repel(79, 5)
	DB.add_inventory_item(1, 1, 2)

	var pair := _mount_main_dc([MALL_AREA, GEORGETOWN_AREA])
	var m: Node2D = pair[0]; var mv: Node = pair[1]
	mv.get_world_clock().set_minutes(1920, true) # Day 2 (08:00)
	var grid: CaricatureWalkerGrid = mv.get_walker_grid()
	var w: PlayerWalker = mv.get_player_walker()
	var mall_comp: Dictionary = mv._caricature_compiled_by_area[MALL_AREA]

	var t396 := Vector2i(33, 33); var k396 := DB.make_street_key(MALL_AREA, 33, 33)
	var t406 := Vector2i(28, 52); var k406 := DB.make_street_key(MALL_AREA, 28, 52)
	var t401 := Vector2i(41, 51); var k401 := DB.make_street_key(MALL_AREA, 41, 51)
	var t52 := Vector2i(20, 46); var k52 := DB.make_street_key(GEORGETOWN_AREA, 20, 46)
	_render_street_cell_for_tile(mv, MALL_AREA, t396)
	_render_street_cell_for_tile(mv, MALL_AREA, t406)
	_render_street_cell_for_tile(mv, MALL_AREA, t401)
	_render_street_cell_for_tile(mv, GEORGETOWN_AREA, t52)
	var pre_nodes_396: Array[Sprite2D] = mv.get_street_pokemon_sprite_nodes(k396)
	if pre_nodes_396.size() != 2 or mv.get_street_pokemon_sprite_nodes(k406).size() != 2:
		_free_nodes([m]); return _fail("missing rendered street pokemon Sprite2D halves before battle")

	# 1. Real KEY_Z interact facing #396 -> exact dex & Lv 2..10, Repel untouched -> FLEE keeps sprite solid & uncleared
	mv.place_player_in_area(MALL_AREA, Vector2i(33, 34), "N", false)
	_send_key(KEY_Z); _send_key(KEY_Z)
	if not m.is_battle_handoff_active():
		_free_nodes([m]); return _fail("KEY_Z interact did not launch street battle for #396")
	var snap1: Dictionary = m.get_active_battle_engine().call("get_ui_snapshot") as Dictionary
	var en1: Dictionary = snap1["enemy"] as Dictionary
	var seed1 := int(snap1.get("seed", 0))
	var exp_b1: Vector2i = LevelRule.wild_band(LevelRule.trainer_level_for_db(DB), false, "day", 0)
	if int(en1.get("dex", 0)) != 396 or int(en1.get("level", 0)) < exp_b1.x or int(en1.get("level", 0)) > exp_b1.y:
		_free_nodes([m]); return _fail("wrong street species/level for #396 (expected %s): %s" % [str(exp_b1), str(en1)])
	if int(DB.get_battle_settings().get("repel_steps_remaining", -1)) != 5:
		_free_nodes([m]); return _fail("street interaction wrongly modified active Repel steps")
	if not _flee_active_battle(m):
		_free_nodes([m]); return _fail("failed to flee #396 street battle")
	var sf: Dictionary = m.get_last_battle_summary()
	if str(sf.get("end_reason", "")) != "player_fled" or bool(sf.get("street_pokemon_cleared", true)) or DB.is_street_pokemon_cleared(k396):
		_free_nodes([m]); return _fail("flee wrongly cleared street pokemon %s: %s" % [k396, str(sf)])
	if grid.is_local_tile_walkable(MALL_AREA, 33, 33) or mv.get_street_pokemon_sprite_nodes(k396).size() != 2:
		_free_nodes([m]); return _fail("flee wrongly hid or unblocked %s" % k396)
	var pre_g := w.grid_pos
	_step_walker(w, Vector2i(0, -1))
	if w.grid_pos != pre_g:
		_free_nodes([m]); return _fail("player walked onto uncleared fled street pokemon!")
	w.clear_movement_input_state(false)

	# 2. Re-interact via KEY_ENTER -> fresh F136 seed -> DEFEAT (KO) permanently clears, hides sprites, unblocks tile
	_send_key(KEY_ENTER); _send_key(KEY_ENTER)
	if not m.is_battle_handoff_active():
		_free_nodes([m]); return _fail("re-interact after flee failed")
	var bs_ko: Node = m.get_active_battle_scene()
	var seed2 := int((m.get_active_battle_engine().call("get_ui_snapshot") as Dictionary).get("seed", 0))
	if seed2 == seed1 or seed2 == 20261201:
		_free_nodes([m]); return _fail("F136 seed reused across consecutive street battles: %d == %d" % [seed1, seed2])
	_drain_battle_dialogue(bs_ko); bs_ko.call("_submit_choice", "move 1"); _drain_battle_dialogue(bs_ko)
	var sk_sum: Dictionary = m.get_last_battle_summary()
	if str(sk_sum.get("end_reason", "")) != "ko" or int(sk_sum.get("winner", -1)) != 0 or not bool(sk_sum.get("street_pokemon_cleared", false)):
		_free_nodes([m]); return _fail("KO win did not mark street_pokemon_cleared: %s" % str(sk_sum))
	if not DB.is_street_pokemon_cleared(k396) or DB.is_street_pokemon_cleared(MALL_AREA + ":0"):
		_free_nodes([m]); return _fail("DB street_key mismatch after KO (must be @33,33, never :0)")
	var rows_ko: Array = DB.query_rows("SELECT street_key, area_id, cleared_game_day FROM cleared_street_pokemon WHERE street_key = ?;", [k396])
	if rows_ko.size() != 1 or int((rows_ko[0] as Dictionary).get("cleared_game_day", -1)) != 2:
		_free_nodes([m]); return _fail("cleared_street_pokemon row wrong: %s" % str(rows_ko))
	if not mv.get_street_pokemon_sprite_nodes(k396).is_empty():
		_free_nodes([m]); return _fail("cleared #396 sprite nodes still tracked")
	for sn in pre_nodes_396:
		if is_instance_valid(sn) and (sn.visible or sn.get_parent() != null):
			_free_nodes([m]); return _fail("cleared #396 Sprite2D stayed visible or attached")
	if not grid.is_local_tile_walkable(MALL_AREA, 33, 33):
		_free_nodes([m]); return _fail("stuck solid ghost tile after KO at %s" % k396)
	_step_walker(w, Vector2i(0, -1))
	var stood_ko := CaricatureWalkerGrid.global_to_local(mall_comp, w.grid_pos.x, w.grid_pos.y)
	if stood_ko != t396:
		_free_nodes([m]); return _fail("walker could not step onto KO-cleared tile %s, got %s" % [str(t396), str(stood_ko)])
	mv.place_player_in_area(MALL_AREA, Vector2i(33, 34), "N", false)
	if mv.trigger_interact_for_walker():
		_free_nodes([m]); return _fail("interacting with cleared street tile still triggered action")

	# 3. CATCH #406 at (28, 52) -> clears permanently, removes sprites, tile becomes walkable
	var nb406 := _find_standable_neighbor(grid, MALL_AREA, t406)
	mv.place_player_in_area(MALL_AREA, nb406["stand"], nb406["facing"], false)
	_send_key(KEY_ENTER); _send_key(KEY_ENTER)
	if not m.is_battle_handoff_active():
		_free_nodes([m]); return _fail("failed to start street battle for #406")
	var en406: Dictionary = (m.get_active_battle_engine().call("get_ui_snapshot") as Dictionary)["enemy"] as Dictionary
	if int(en406.get("dex", 0)) != 406 or int(en406.get("level", 0)) < exp_b1.x or int(en406.get("level", 0)) > exp_b1.y:
		_free_nodes([m]); return _fail("wrong species/level for #406 (expected %s): %s" % [str(exp_b1), str(en406)])
	var bs_cat: Node = m.get_active_battle_scene()
	_drain_battle_dialogue(bs_cat); bs_cat.call("_submit_choice", "ball 1"); _drain_battle_dialogue(bs_cat)
	if str(m.get_last_battle_summary().get("end_reason", "")) != "caught" or not bool(m.get_last_battle_summary().get("street_pokemon_cleared", false)):
		_free_nodes([m]); return _fail("catch did not clear #406: %s" % str(m.get_last_battle_summary()))
	_send_key(KEY_ENTER) # close catch destination dialogue
	if not DB.is_street_pokemon_cleared(k406) or DB.is_street_pokemon_cleared(MALL_AREA + ":1") or DB.get_party().size() != 2:
		_free_nodes([m]); return _fail("DB state wrong after catching #406")
	if not mv.get_street_pokemon_sprite_nodes(k406).is_empty() or not grid.is_local_tile_walkable(MALL_AREA, 28, 52):
		_free_nodes([m]); return _fail("caught #406 sprite/walkability not cleared")
	_step_walker(w, nb406["step_dir"])
	if CaricatureWalkerGrid.global_to_local(mall_comp, w.grid_pos.x, w.grid_pos.y) != t406:
		_free_nodes([m]); return _fail("walker could not step onto catch-cleared tile %s" % str(t406))

	# 4. BLACKOUT vs Georgetown #52 at (20, 46) (Lv 8..22) -> wakes at Home, keeps #52 uncleared, visible & solid
	var weak := _make_mon("sp_weak", 19, 1, 1, [150])
	DB.save_pokemon_instance(weak)
	DB.set_party_slots([weak.uid])
	var nb52 := _find_standable_neighbor(grid, GEORGETOWN_AREA, t52)
	mv.place_player_in_area(GEORGETOWN_AREA, nb52["stand"], nb52["facing"], false)
	_send_key(KEY_ENTER); _send_key(KEY_ENTER)
	if not m.is_battle_handoff_active():
		_free_nodes([m]); return _fail("failed to start Georgetown #52 street battle")
	var en52: Dictionary = (m.get_active_battle_engine().call("get_ui_snapshot") as Dictionary)["enemy"] as Dictionary
	var exp_b52: Vector2i = LevelRule.wild_band(LevelRule.trainer_level_for_db(DB), false, "day", 0)
	if int(en52.get("dex", 0)) != 52 or int(en52.get("level", 0)) < exp_b52.x or int(en52.get("level", 0)) > exp_b52.y:
		_free_nodes([m]); return _fail("wrong Georgetown #52 species/level (expected %s): %s" % [str(exp_b52), str(en52)])
	var bs_loss: Node = m.get_active_battle_scene()
	for _t in range(10):
		if not m.is_battle_handoff_active():
			break
		_drain_battle_dialogue(bs_loss)
		if not m.is_battle_handoff_active():
			break
		bs_loss.call("_submit_choice", "move 1")
		_drain_battle_dialogue(bs_loss)
	if m.is_battle_handoff_active() or not bool(m.get_last_battle_summary().get("blacked_out", false)) or bool(m.get_last_battle_summary().get("street_pokemon_cleared", true)):
		_free_nodes([m]); return _fail("blackout summary wrong: %s" % str(m.get_last_battle_summary()))
	if DB.is_street_pokemon_cleared(k52) or grid.is_local_tile_walkable(GEORGETOWN_AREA, 20, 46) or mv.get_street_pokemon_sprite_nodes(k52).size() != 2:
		_free_nodes([m]); return _fail("blackout wrongly cleared/unblocked/hid %s" % k52)

	# 5. Full teardown + SQLite close/reopen + fresh MapView reload -> cleared absent & walkable, uncleared present & solid
	_free_nodes([m])
	DB.close(); DB.init_db()
	var mall_cleared: Array = DB.get_cleared_street_pokemon_for_area(MALL_AREA)
	if mall_cleared != [k406, k396]:
		return _fail("reopened DB cleared keys mismatch: got %s expected %s" % [str(mall_cleared), str([k406, k396])])
	if not DB.get_cleared_street_pokemon_for_area(GEORGETOWN_AREA).is_empty():
		return _fail("reopened DB wrongly recorded Georgetown blackout sprite")
	var pair2 := _mount_main_dc([MALL_AREA, GEORGETOWN_AREA])
	var m2: Node2D = pair2[0]; var mv2: Node = pair2[1]
	var g2: CaricatureWalkerGrid = mv2.get_walker_grid()
	var w2: PlayerWalker = mv2.get_player_walker()
	var mc2: Dictionary = mv2._caricature_compiled_by_area[MALL_AREA]
	_render_street_cell_for_tile(mv2, MALL_AREA, t396)
	_render_street_cell_for_tile(mv2, MALL_AREA, t406)
	_render_street_cell_for_tile(mv2, MALL_AREA, t401)
	_render_street_cell_for_tile(mv2, GEORGETOWN_AREA, t52)
	if not mv2.get_street_pokemon_sprite_nodes(k396).is_empty() or not mv2.get_street_pokemon_sprite_nodes(k406).is_empty():
		_free_nodes([m2]); return _fail("cleared street sprite reappeared after reload!")
	if not g2.is_local_tile_walkable(MALL_AREA, 33, 33) or not g2.is_local_tile_walkable(MALL_AREA, 28, 52):
		_free_nodes([m2]); return _fail("cleared street tile became solid again after reload!")
	mv2.place_player_in_area(MALL_AREA, Vector2i(33, 34), "N", false)
	_step_walker(w2, Vector2i(0, -1))
	if CaricatureWalkerGrid.global_to_local(mc2, w2.grid_pos.x, w2.grid_pos.y) != t396:
		_free_nodes([m2]); return _fail("cannot walk onto cleared tile after DB reload")
	if mv2.get_street_pokemon_sprite_nodes(k401).size() != 2 or g2.is_local_tile_walkable(MALL_AREA, 41, 51):
		_free_nodes([m2]); return _fail("uncleared #401 missing or walkable after reload")
	if mv2.get_street_pokemon_sprite_nodes(k52).size() != 2 or g2.is_local_tile_walkable(GEORGETOWN_AREA, 20, 46):
		_free_nodes([m2]); return _fail("blackout #52 missing or walkable after reload")
	_free_nodes([m2])
	return true

func _test_colocated_person_remains_solid_on_clear() -> bool:
	var w := 12; var h := 12; var total := w * h
	var cls := PackedByteArray(); cls.resize(total); cls.fill(TileSynth2.TILE_GRASS)
	var vbuf := PackedByteArray(); vbuf.resize(total); vbuf.fill(0)
	var mbuf := PackedByteArray(); mbuf.resize(total); mbuf.fill(0)
	var sm := PackedByteArray(); sm.resize(total); sm.fill(0)
	sm[5 * w + 5] = 1; sm[5 * w + 6] = 1
	var comp := {
		"w": w, "h": h, "origin": Vector2i.ZERO, "cols": 1, "rows": 1,
		"class": cls, "variant": vbuf, "mask": mbuf, "solid_mask": sm,
		"openings": [], "doors": [], "fixtures": [],
		"people": [{"x": 5, "y": 5, "name": "NPC"}],
		"street_pokemon": [{"dex": 10, "x": 5, "y": 5}, {"dex": 16, "x": 6, "y": 5}],
	}
	var area_id := "hood:test:overlap"
	var grid := CaricatureWalkerGrid.new()
	grid.setup({area_id: comp}, {Vector2i.ZERO: {"compiled": comp, "area": {"id": area_id}}})
	grid.mark_street_pokemon_cleared(area_id, 5, 5)
	grid.mark_street_pokemon_cleared(area_id, 6, 5)
	if grid.is_local_tile_walkable(area_id, 5, 5):
		return _fail("clearing street pokemon wrongly unblocked co-located person!")
	if not grid.is_local_tile_walkable(area_id, 6, 5):
		return _fail("clearing standalone synthetic street pokemon stayed blocked!")
	return true

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return _fail("DB.assert_test_safe failed")
	if not _ensure_test_icons([396, 406, 401, 52, 10]):
		return _fail("failed to write synthetic test icons")
	var cases := [
		["all_155_dc_street_keys_and_walkability", Callable(self, "_test_all_155_dc_street_keys_and_walkability")],
		["should_clear_truth_table", Callable(self, "_test_should_clear_truth_table")],
		["level_bands_overworld_abilities_and_f136", Callable(self, "_test_level_bands_overworld_abilities_and_f136")],
		["empty_and_zero_able_party_guards", Callable(self, "_test_empty_and_zero_able_party_guards")],
		["flee_ko_catch_blackout_and_reload", Callable(self, "_test_flee_ko_catch_blackout_and_reload")],
		["colocated_person_remains_solid_on_clear", Callable(self, "_test_colocated_person_remains_solid_on_clear")],
	]
	for pair in cases:
		var ok: bool = bool((pair[1] as Callable).call())
		if not ok:
			_cleanup()
			return false
		print("  [PASS] street_pokemon_test::%s" % str(pair[0]))
	_cleanup()
	print("[PASS] street_pokemon_test (%d/%d)" % [cases.size(), cases.size()])
	return true
