extends Node

## Synthetic + integration tests (a)-(e) for Item 222 — Faction Streets (Decision 152, Guide §3.9).
## Strictly isolated to user://test/item222_faction/ (never touches user://rom_cache/ or real saves).

const LevelRuleRef := preload("res://encounters/level_rule.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const SpawnDirectorRef := preload("res://encounters/spawn_director.gd")
const EncounterRollerRef := preload("res://encounters/encounter_roller.gd")
const TrainerBattleServiceRef := preload("res://quests/trainer_battle_service.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const CaricatureMapRef := preload("res://world/caricature/caricature_map.gd")
const CaricatureCheckRef := preload("res://world/caricature/caricature_check.gd")
const CaricatureWalkerGridRef := preload("res://world/caricature/caricature_walker_grid.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const RevealEngineRef := preload("res://world/reveal_engine.gd")
const MapViewPacked := preload("res://world/map_view.tscn")

const TEST_DIR := "user://test/item222_faction"
const TEST_DB_PATH := "user://test/item222_faction/test.db"
const TEST_DB_TMP := "user://test/item222_faction/test.db.tmp"
const ROUTE_MAP_PATH := "res://data/caricature/washington-dc/routes/connecticut-avenue.json"
const ROUTE_LEG_ID := "route:washington-dc:connecticut-avenue#1"
const FRAME_DT := 1.0 / 60.0

const GUARD_ID := "ny_guard_seawall_test"
const GUARD_BATTLE_ID := "ny_guard_seawall_battle_test"
const GUARD_NAME := "Bridge Guard"
const GUARD_PROMPT := "Battle Bridge Guard?"
const GUARD_PERSON_LINES := ["The stone parapet overlooks the river bend."]
const GUARD_INTRO := ["Seawall controls this crossing.", "Step back or settle it."]
const GUARD_DECLINE := ["Then stay off the span."]
const GUARD_WIN := ["Fair enough. Cross when you want."]
const GUARD_AFTER := "The span stays clear for you."


static func _has_static_method(script_obj: Script, method_name: String) -> bool:
	for md in script_obj.get_script_method_list():
		if md is Dictionary and str((md as Dictionary).get("name", "")) == method_name:
			return true
	return false


func _synth_species(dex: int) -> Dictionary:
	return {
		"dex": dex,
		"pokemon_id": dex,
		"types": ["normal"],
		"base_stats": {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80},
		"abilities": [65],
		"catch_rate": 45,
		"growth_rate": 3,
		"base_exp": 100,
		"ev_yield": [0, 0, 0, 0, 0, 0],
		"learnset": [{"level": 1, "move_id": 33}],
	}


func _fake_species(dex: int) -> Dictionary:
	return _synth_species(dex)


func _fake_move(mid: int) -> Dictionary:
	return {
		"id": mid,
		"move_id": mid,
		"type": "normal",
		"category": "Physical",
		"damage_class": "physical",
		"power": 40,
		"accuracy": 100,
		"pp": 35,
		"priority": 0,
		"target": "normal",
		"flags": ["contact"],
	}


func _cleanup_db() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm"]:
		var p := ProjectSettings.globalize_path(TEST_DB_PATH + str(suf))
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	var tp := ProjectSettings.globalize_path(TEST_DB_TMP)
	if FileAccess.file_exists(tp):
		DirAccess.remove_absolute(tp)


func _cleanup_all(nodes: Array = []) -> void:
	var cm: Script = CaricatureMapRef
	if cm.has_method("clear_test_map_overrides"):
		cm.call("clear_test_map_overrides")
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_db()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _init_test_db(open_dupont_and_woodley: bool = true) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_cleanup_db()
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:washington-dc")
	if open_dupont_and_woodley:
		DB.upsert_neighbourhood_state("hood:washington-dc:dupont-circle", "city:washington-dc", 2, "pick", 1)
		DB.upsert_neighbourhood_state("hood:washington-dc:woodley-park", "city:washington-dc", 2, "pick", 1)
		DB.upsert_neighbourhood_state("route:washington-dc:connecticut-avenue", "city:washington-dc", 2, "route", 1)
	RevealEngineRef.apply(DB)


func _seed_party(levels: Array[int]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 22201
	var uids: Array[String] = []
	for i in range(levels.size()):
		var dex := 25 + i
		var mon: RefCounted = PokemonRef.generate_wild(dex, levels[i], rng, {
			"uid": "f222_p_%d" % i,
			"species_data": _synth_species(dex),
		})
		mon.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}] as Array[Dictionary]
		DB.save_pokemon_instance(mon)
		uids.append(mon.uid)
	DB.set_party_slots(uids)


func _tap_key(kc: Key) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var down := InputEventKey.new()
	down.keycode = kc
	down.physical_keycode = kc
	down.pressed = true
	down.echo = false
	vp.push_input(down)
	var up := InputEventKey.new()
	up.keycode = kc
	up.physical_keycode = kc
	up.pressed = false
	up.echo = false
	vp.push_input(up)


func _make_fixture_faction_route() -> Dictionary:
	var base := CaricatureMapRef.load_map(ROUTE_MAP_PATH).duplicate(true)
	var rows: Array = (base.get("rows", []) as Array).duplicate()
	# Barricade row 10 across play columns (4..27), leaving only gap x=15 ('.') for the guard.
	# Ensure row 11 at x=14 and x=15 is clear ground ('.') for aside_at=[14, 11] and player=[15, 11].
	rows[10] = "TTTTTTTTTTTTTTT.TTTTTTTTTTTTTTTT"
	var row11: String = str(rows[11])
	row11 = row11.substr(0, 14) + ".." + row11.substr(16)
	rows[11] = row11
	var row9: String = str(rows[9])
	row9 = row9.substr(0, 15) + "." + row9.substr(16)
	rows[9] = row9
	base["rows"] = rows
	base["faction"] = "seawall"
	var people: Array = []
	people.append({
		"id": GUARD_ID,
		"name": GUARD_NAME,
		"at": [15, 10],
		"facing": "S",
		"sprite": "npc_hiker",
		"role": "trainer",
		"lines": GUARD_PERSON_LINES,
		"guard": {
			"faction": "seawall",
			"battle_id": GUARD_BATTLE_ID,
			"team": [
				{"dex": 95}, {"dex": 208}, {"dex": 306},
				{"dex": 526}, {"dex": 565}, {"dex": 689},
			],
			"trainer_pic": 4,
			"prompt_text": GUARD_PROMPT,
			"intro_lines": GUARD_INTRO,
			"decline_lines": GUARD_DECLINE,
			"win_lines": GUARD_WIN,
			"after_line": GUARD_AFTER,
			"aside_at": [14, 11],
		},
	})
	base["people"] = people
	return base


func _open_fixture_route() -> Node:
	var cm: Script = CaricatureMapRef
	if cm.has_method("set_test_map_override"):
		cm.call("set_test_map_override", ROUTE_MAP_PATH, _make_fixture_faction_route())
	var mv: Node = MapViewPacked.instantiate()
	add_child(mv)
	mv.call("load_place", "city:washington-dc", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 22202
	mv.call("set_encounter_rng_for_test", rng, Callable(self, "_fake_species"), Callable(self, "_fake_move"))
	mv.call("enable_walk_mode", ROUTE_LEG_ID, Vector2i(15, 11), "N")
	var clk = mv.call("get_world_clock")
	if clk != null:
		clk.call("set_running", false)
		clk.call("set_minutes", 720, false)
	return mv


func _case_a_faction_level() -> String:
	var lr: Script = LevelRuleRef
	if not _has_static_method(lr, "faction_level"):
		return "(a): missing LevelRule.faction_level"
	var bad_levels: Array[String] = []
	var pairs := [[1, 11], [20, 30], [63, 73], [64, 74], [70, 74], [100, 74]]
	for pr in pairs:
		var top: int = int(pr[0])
		var exp: int = int(pr[1])
		var got: int = int(lr.call("faction_level", top))
		if got != exp:
			bad_levels.append("top=%d->%d(exp %d)" % [top, got, exp])
	if not bad_levels.is_empty():
		return "(a): faction_level mismatch: %s" % ", ".join(bad_levels)
	var cfg := get_tree().root.get_node_or_null("/root/Config")
	if cfg == null or cfg.get("faction_level_bonus") == null or int(cfg.get("faction_level_bonus")) != 10:
		return "(a): Config.faction_level_bonus != 10 (got %s)" % str(cfg.get("faction_level_bonus") if cfg != null else null)
	if cfg.get("faction_level_cap") == null or int(cfg.get("faction_level_cap")) != 74:
		return "(a): Config.faction_level_cap != 74 (got %s)" % str(cfg.get("faction_level_cap") if cfg != null else null)
	return ""


func _case_b_faction_wild_band() -> String:
	var lr: Script = LevelRuleRef
	if not _has_static_method(lr, "faction_wild_band"):
		return "(b): missing LevelRule.faction_wild_band"
	var wb: Vector2i = lr.call("faction_wild_band", 30)
	if wb != Vector2i(38, 40):
		return "(b): faction_wild_band(30)=%s expected (38, 40)" % str(wb)
	if lr.call("faction_wild_band", 70) != Vector2i(72, 74):
		return "(b): faction_wild_band(70)=%s expected (72, 74)" % str(lr.call("faction_wild_band", 70))

	var rng := RandomNumberGenerator.new()
	rng.seed = 22210
	for tb in ["day", "night"]:
		for hs in [0, 4]:
			var r: Dictionary = SpawnDirectorRef.roll_encounter({
				"area_id": ROUTE_LEG_ID,
				"starter_place_id": "city:washington-dc",
				"zone": "residential",
				"biome": "city",
				"region": "South Atlantic",
				"time_band": tb,
				"haunt_stage": hs,
				"in_distortion_field": (hs > 0),
				"faction": "seawall",
				"party_top_level": 30,
				"trainer_level": 26,
				"species_lookup": Callable(self, "_fake_species"),
			}, rng)
			var got_band: Vector2i = r.get("level_band", Vector2i.ZERO) as Vector2i
			var got_lv: int = int(r.get("level", 0))
			if got_band != Vector2i(38, 40) or got_lv < 38 or got_lv > 40:
				return "(b): SpawnDirector faction band (%s, hs=%d) got band=%s lv=%d expected (38, 40)" % [tb, hs, str(got_band), got_lv]

	var lead := PokemonRef.generate_wild(25, 30, rng, {"species_data": _synth_species(25)})
	var er_street: Dictionary = EncounterRollerRef.build_street_pokemon_encounter(25, {
		"zone": "residential",
		"time_band": "night",
		"haunt_stage": 3,
		"is_haunted_pool": true,
		"faction": "seawall",
		"party_top_level": 30,
		"trainer_level": 26,
		"lead_pokemon": lead,
		"species_lookup": Callable(self, "_fake_species"),
		"move_lookup": Callable(self, "_fake_move"),
	}, rng)
	if (er_street.get("level_band", Vector2i.ZERO) as Vector2i) != Vector2i(38, 40):
		return "(b): street encounter faction band got %s expected (38, 40)" % str(er_street.get("level_band"))

	var er_dn: Dictionary = EncounterRollerRef.on_player_step({
		"tile_class": 1,
		"zone": "residential",
		"time_band": "night",
		"haunt_stage": 2,
		"faction": "seawall",
		"party_top_level": 30,
		"trainer_level": 26,
		"lead_pokemon": lead,
		"player_tile": Vector2i(5, 5),
		"dexnav": {"active": true, "target_dex": 25, "target_tile": Vector2i(5, 5), "search_level": 1, "chain": 0},
		"species_lookup": Callable(self, "_fake_species"),
		"move_lookup": Callable(self, "_fake_move"),
	}, rng)
	if (er_dn.get("level_band", Vector2i.ZERO) as Vector2i) != Vector2i(38, 40):
		return "(b): dexnav encounter faction band got %s expected (38, 40)" % str(er_dn.get("level_band"))
	return ""


func _case_c_and_d_guard_flow_and_team() -> String:
	var cm: Script = CaricatureMapRef
	if not cm.has_method("set_test_map_override"):
		return "(c): missing CaricatureMap.set_test_map_override / faction route support"
	_init_test_db(true)
	_seed_party([20])

	var mv: Node = _open_fixture_route()
	var comp: Dictionary = mv._caricature_compiled_by_area.get(ROUTE_LEG_ID, {}) as Dictionary
	if str(comp.get("faction", "")) != "seawall":
		_cleanup_all([mv])
		return "(c): compiled fixture route missing faction='seawall' (got '%s')" % str(comp.get("faction", ""))

	var grid = mv.get("_walker_grid")
	if grid == null or grid.is_local_tile_walkable(ROUTE_LEG_ID, 15, 10):
		_cleanup_all([mv])
		return "(c): undefeated guard tile (15, 10) must block the barricade gap"

	var walker: PlayerWalker = mv.call("get_player_walker") as PlayerWalker
	var pre_eval: Dictionary = grid.evaluate_step(walker.grid_pos.x, walker.grid_pos.y, Vector2i(0, -1))
	if str(pre_eval.get("action", "")) != "blocked" or str(pre_eval.get("reason", "")) == "fog":
		_cleanup_all([mv])
		return "(c): unexpected pre-win step eval on guard gap: %s" % str(pre_eval)
	walker.step_simulation(FRAME_DT, Vector2i(0, -1), false)
	if not walker.is_bumping() or CaricatureWalkerGridRef.global_to_local(comp, walker.grid_pos.x, walker.grid_pos.y) != Vector2i(15, 11):
		_cleanup_all([mv])
		return "(c): walking onto undefeated guard must bump and remain at (15, 11)"
	for _bi in range(36):
		walker.step_simulation(FRAME_DT, Vector2i.ZERO, false)

	var payloads: Array[Dictionary] = []
	mv.connect("trainer_battle_requested", func(p: Dictionary) -> void:
		payloads.append(p.duplicate(true))
	)

	# Talk -> 2 intro lines -> prompt -> Decline ("No") -> no battle
	_tap_key(KEY_ENTER)
	var dlg: Control = mv.call("get_dialogue_box") as Control
	if dlg == null or not bool(dlg.call("is_open")):
		_cleanup_all([mv])
		return "(c): Enter did not open guard intro dialogue"
	var seen_intro: Array[String] = []
	for _i in range(8):
		if not bool(dlg.call("is_open")):
			break
		seen_intro.append(str(dlg.call("current_text")))
		_tap_key(KEY_ENTER)
	if seen_intro.size() != 2 or seen_intro[0] != GUARD_INTRO[0] or seen_intro[1] != GUARD_INTRO[1] or seen_intro.has(GUARD_PERSON_LINES[0]):
		_cleanup_all([mv])
		return "(c): intro lines mismatch got=%s" % str(seen_intro)
	var pr: Control = mv.call("get_trainer_battle_prompt") as Control
	if pr == null or not bool(pr.call("is_open")):
		_cleanup_all([mv])
		return "(c): guard prompt did not open after intro lines"
	_tap_key(KEY_DOWN)
	_tap_key(KEY_ENTER)
	if not payloads.is_empty():
		_cleanup_all([mv])
		return "(c): declining guard prompt emitted battle payload"
	if not bool(dlg.call("is_open")) or str(dlg.call("current_text")) != GUARD_DECLINE[0]:
		_cleanup_all([mv])
		return "(c): decline line mismatch got=%s" % str(dlg.call("current_text") if dlg != null else "<null>")
	_tap_key(KEY_ENTER)

	# Talk again -> Yes -> verify payload & (d) 6-mon team at faction_level(20)=30
	_tap_key(KEY_ENTER)
	for _i in range(8):
		if not bool(dlg.call("is_open")):
			break
		_tap_key(KEY_ENTER)
	if pr == null or not bool(pr.call("is_open")):
		_cleanup_all([mv])
		return "(c): guard prompt did not reopen on second talk"
	_tap_key(KEY_ENTER)
	if payloads.size() != 1:
		_cleanup_all([mv])
		return "(c): accepting guard prompt did not emit trainer_battle_requested (count=%d)" % payloads.size()
	var pl: Dictionary = payloads[0]
	var enemies: Array = pl.get("enemy_instances", []) as Array
	if enemies.size() != 6:
		_cleanup_all([mv])
		return "(d): guard team size=%d expected 6" % enemies.size()
	for ev in enemies:
		var lv := int((ev as Object).get("level"))
		if lv != 30:
			_cleanup_all([mv])
			return "(d): guard member level=%d expected 30 (faction_level(20))" % lv

	# Separate check of (d) cap 74 at top=70 (cities_complete=0 where ordinary T=66)
	_seed_party([70])
	var capped_pl: Dictionary = TrainerBattleServiceRef.build_battle_payload(DB, {
		"faction": true,
		"battle_id": "cap_check",
		"npc_id": "cap_guard",
		"npc_name": "Cap Guard",
		"team": [
			{"dex": 95}, {"dex": 208}, {"dex": 306},
			{"dex": 526}, {"dex": 565}, {"dex": 689},
		],
	}, {"species_lookup": Callable(self, "_fake_species"), "move_lookup": Callable(self, "_fake_move")})
	var c_enemies: Array = capped_pl.get("enemy_instances", []) as Array
	if c_enemies.size() != 6:
		_cleanup_all([mv])
		return "(d): capped team size=%d expected 6" % c_enemies.size()
	for ce in c_enemies:
		if int((ce as Object).get("level")) != 74:
			_cleanup_all([mv])
			return "(d): capped guard level=%d expected 74" % int((ce as Object).get("level"))

	# Win battle -> db_meta["faction_guards_beaten"] stores guard id, win_lines plays, guard moves to aside_at [14, 11]
	var wres: Dictionary = mv.call("on_quest_trainer_battle_won", GUARD_BATTLE_ID, "") as Dictionary
	if not bool(wres.get("handled", false)):
		_cleanup_all([mv])
		return "(c): on_quest_trainer_battle_won did not handle guard battle %s" % str(wres)
	var raw_meta := DB.get_db_meta("faction_guards_beaten", "")
	var parsed: Variant = JSON.parse_string(raw_meta)
	if not (parsed is Array) or not (parsed as Array).has(GUARD_ID):
		_cleanup_all([mv])
		return "(c): faction_guards_beaten missing '%s' (got '%s')" % [GUARD_ID, raw_meta]
	if not bool(dlg.call("is_open")) or str(dlg.call("current_text")) != GUARD_WIN[0]:
		_cleanup_all([mv])
		return "(c): win_lines not displayed (got '%s')" % str(dlg.call("current_text") if dlg != null else "<null>")
	for _i in range(4):
		if not bool(dlg.call("is_open")):
			break
		_tap_key(KEY_ENTER)

	if not grid.is_local_tile_walkable(ROUTE_LEG_ID, 15, 10) or grid.is_local_tile_walkable(ROUTE_LEG_ID, 14, 11):
		_cleanup_all([mv])
		return "(c): post-win tile walkability wrong (gap15,10=%s aside14,11=%s)" % [
			str(grid.is_local_tile_walkable(ROUTE_LEG_ID, 15, 10)),
			str(grid.is_local_tile_walkable(ROUTE_LEG_ID, 14, 11)),
		]

	# Player walks cleanly through the open gap (15, 11) -> (15, 10) -> (15, 9)
	for _fi in range(28):
		if CaricatureWalkerGridRef.global_to_local(comp, walker.grid_pos.x, walker.grid_pos.y) == Vector2i(15, 10):
			break
		walker.step_simulation(FRAME_DT, Vector2i(0, -1), false)
	var loc_gap := CaricatureWalkerGridRef.global_to_local(comp, walker.grid_pos.x, walker.grid_pos.y)
	if loc_gap != Vector2i(15, 10):
		var dbg := "loc=%s facing=%s input=%s moving=%s bumping=%s eval=%s walk15_10=%s" % [
			str(loc_gap), str(walker.facing), str(walker.input_enabled),
			str(walker.is_moving()), str(walker.is_bumping()),
			str(grid.evaluate_step(walker.grid_pos.x, walker.grid_pos.y, Vector2i(0, -1))),
			str(grid.is_local_tile_walkable(ROUTE_LEG_ID, 15, 10)),
		]
		_cleanup_all([mv])
		return "(c): player failed to walk into cleared gap (15, 10): %s" % dbg
	for _fi in range(28):
		if CaricatureWalkerGridRef.global_to_local(comp, walker.grid_pos.x, walker.grid_pos.y) == Vector2i(15, 9):
			break
		walker.step_simulation(FRAME_DT, Vector2i(0, -1), false)
	var loc_past := CaricatureWalkerGridRef.global_to_local(comp, walker.grid_pos.x, walker.grid_pos.y)
	if loc_past != Vector2i(15, 9):
		_cleanup_all([mv])
		return "(c): player failed to walk past barricade to (15, 9), at %s" % str(loc_past)

	# Stand at (15, 11) facing West toward aside_at (14, 11) -> says after_line cleanly (no prompt)
	mv.place_player_in_area(ROUTE_LEG_ID, Vector2i(15, 11), "W")
	_tap_key(KEY_ENTER)
	if not bool(dlg.call("is_open")) or str(dlg.call("current_text")) != GUARD_AFTER:
		_cleanup_all([mv])
		return "(c): post-win guard at aside_at did not say after_line (got '%s')" % str(dlg.call("current_text") if dlg != null else "<null>")
	_tap_key(KEY_ENTER)
	if pr != null and bool(pr.call("is_open")):
		_cleanup_all([mv])
		return "(c): post-win guard must not reopen battle prompt"

	# Save and reload DB -> new MapView starts guard at aside_at, keeps gap open, says after_line
	mv.get_parent().remove_child(mv)
	mv.free()
	DB.close()
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.init_db()
	var mv2: Node = _open_fixture_route()
	var grid2 = mv2.get("_walker_grid")
	if grid2 == null or not grid2.is_local_tile_walkable(ROUTE_LEG_ID, 15, 10) or grid2.is_local_tile_walkable(ROUTE_LEG_ID, 14, 11):
		_cleanup_all([mv2])
		return "(c): after reload gap/aside walkability wrong (gap=%s aside=%s)" % [
			str(grid2.is_local_tile_walkable(ROUTE_LEG_ID, 15, 10) if grid2 != null else null),
			str(grid2.is_local_tile_walkable(ROUTE_LEG_ID, 14, 11) if grid2 != null else null),
		]
	_tap_key(KEY_LEFT)
	mv2.place_player_in_area(ROUTE_LEG_ID, Vector2i(15, 11), "W")
	_tap_key(KEY_ENTER)
	var dlg2: Control = mv2.call("get_dialogue_box") as Control
	if dlg2 == null or not bool(dlg2.call("is_open")) or str(dlg2.call("current_text")) != GUARD_AFTER:
		_cleanup_all([mv2])
		return "(c): after reload guard did not say after_line"
	_tap_key(KEY_ENTER)
	var pr2: Control = mv2.call("get_trainer_battle_prompt") as Control
	if pr2 != null and bool(pr2.call("is_open")):
		_cleanup_all([mv2])
		return "(c): after reload guard reopened prompt"

	_cleanup_all([mv2])
	return ""


func _case_f_missing_guard_talk_fields_open_nothing() -> String:
	var cm: Script = CaricatureMapRef
	if not cm.has_method("set_test_map_override"):
		return "(f): missing CaricatureMap.set_test_map_override"

	# 1. Defeated guard without after_line/after_lines opens no dialogue (never says "Move along.").
	_init_test_db(true)
	_seed_party([20])
	TrainerBattleServiceRef.mark_faction_guard_beaten(DB, GUARD_ID)
	var no_after := _make_fixture_faction_route()
	var g_after: Dictionary = ((no_after["people"] as Array)[0] as Dictionary)["guard"] as Dictionary
	g_after.erase("after_line")
	g_after.erase("after_lines")
	cm.call("set_test_map_override", ROUTE_MAP_PATH, no_after)
	var mv_after: Node = MapViewPacked.instantiate()
	add_child(mv_after)
	mv_after.call("load_place", "city:washington-dc", true)
	mv_after.call("enable_walk_mode", ROUTE_LEG_ID, Vector2i(15, 11), "W")
	_tap_key(KEY_ENTER)
	var dlg_after: Control = mv_after.call("get_dialogue_box") as Control
	if dlg_after != null and bool(dlg_after.call("is_open")):
		var got_txt := str(dlg_after.call("current_text"))
		_cleanup_all([mv_after])
		return "(f): beaten guard without after_line opened dialogue '%s'" % got_txt
	_cleanup_all([mv_after])

	# 2. Guard without prompt_text opens no prompt and emits no battle payload.
	_init_test_db(true)
	_seed_party([20])
	var no_prompt := _make_fixture_faction_route()
	var g_prompt: Dictionary = ((no_prompt["people"] as Array)[0] as Dictionary)["guard"] as Dictionary
	g_prompt.erase("prompt_text")
	cm.call("set_test_map_override", ROUTE_MAP_PATH, no_prompt)
	var mv_prompt: Node = MapViewPacked.instantiate()
	add_child(mv_prompt)
	mv_prompt.call("load_place", "city:washington-dc", true)
	mv_prompt.call("enable_walk_mode", ROUTE_LEG_ID, Vector2i(15, 11), "N")
	var payloads: Array[Dictionary] = []
	mv_prompt.connect("trainer_battle_requested", func(p: Dictionary) -> void:
		payloads.append(p.duplicate(true))
	)
	_tap_key(KEY_ENTER)
	var dlg_p: Control = mv_prompt.call("get_dialogue_box") as Control
	for _i in range(8):
		if dlg_p == null or not bool(dlg_p.call("is_open")):
			break
		_tap_key(KEY_ENTER)
	var pr_p: Control = mv_prompt.call("get_trainer_battle_prompt") as Control
	if pr_p != null and bool(pr_p.call("is_open")):
		_cleanup_all([mv_prompt])
		return "(f): guard without prompt_text opened battle prompt"
	if not payloads.is_empty():
		_cleanup_all([mv_prompt])
		return "(f): guard without prompt_text emitted battle payload"
	_cleanup_all([mv_prompt])

	# 3. No question of the engine's own: a battle that brings no prompt_text has none (F216).
	if QuestEngineRef.prompt_battle_text({"spec": {"npc_id": "t_none"}}) != "":
		return "(f): a battle without prompt_text was given a question of the engine's own"
	return ""


## (g) A guard can have a part in a quest, but only once the player has beaten them (Item 237).
func _case_g_beaten_guard_in_a_quest() -> String:
	var qdir := TEST_DIR + "/quests"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(qdir + "/washington-dc"))
	var f := FileAccess.open(qdir + "/washington-dc/side_t.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({
		"schema": 1, "id": "t_guard_quest", "kind": "side", "place_id": "city:washington-dc", "title": "T", "summary": "T",
		"giver_npc": "t_giver", "giver_name": "T", "requires": [{"type": "guard_beaten", "npc_id": GUARD_ID}],
		"start_trigger": "talk_npc", "start_lines": ["Go."], "completed_lines": ["Done."], "rewards": {"items": []},
		"steps": [{
			"id": "s", "trigger": "trainer_battle", "battle_id": "t_guard_quest_battle", "npc_id": GUARD_ID, "npc_name": GUARD_NAME,
			"team": [{"dex": 342}], "trainer_pic": 4, "objective": "T", "prompt_text": "The quest's battle?",
			"intro_lines": ["The quest's own line."], "decline_lines": ["No."], "win_lines": ["Won."], "after_win_lines": ["After the quest."],
		}],
	}))
	f.close()
	QuestEngineRef.set_quests_dir_override(qdir)
	var err := _guard_quest_talk()
	QuestEngineRef.set_quests_dir_override("")
	_cleanup_all()
	return err


func _guard_quest_talk() -> String:
	_init_test_db(true)
	_seed_party([20])
	var ctx := {"place_id": "city:washington-dc", "game_day": 1}
	if bool(QuestEngineRef.on_talk_npc(DB, "t_giver", ctx).get("handled", false)):
		return "(g): the quest was offered before its guard was beaten"
	TrainerBattleServiceRef.mark_faction_guard_beaten(DB, GUARD_ID)
	if not bool(QuestEngineRef.on_talk_npc(DB, "t_giver", ctx).get("started", false)):
		return "(g): the quest wasn't offered once its guard was beaten"
	# With the quest open, a guard who still holds the street asks for their own battle first.
	DB.set_db_meta(TrainerBattleServiceRef.FACTION_GUARDS_META_KEY, "[]")
	var said := _talk_to_guard("N")
	if said != [GUARD_INTRO[0], GUARD_INTRO[1], GUARD_PROMPT]:
		return "(g): an unbeaten guard with a part in a quest said %s" % str(said)
	TrainerBattleServiceRef.mark_faction_guard_beaten(DB, GUARD_ID)
	said = _talk_to_guard("W")
	if said != ["The quest's own line.", "The quest's battle?"]:
		return "(g): a beaten guard with a part in a quest said %s" % str(said)
	QuestEngineRef.on_trainer_battle_won(DB, "t_guard_quest_battle", ctx)
	said = _talk_to_guard("W")
	if said != ["After the quest."]:
		return "(g): after the quest the guard said %s" % str(said)
	return ""


## Every line the guard says when the player presses Enter, and the battle's question when it comes.
func _talk_to_guard(facing: String) -> Array:
	var mv: Node = _open_fixture_route()
	mv.call("place_player_in_area", ROUTE_LEG_ID, Vector2i(15, 11), facing)
	_tap_key(KEY_ENTER)
	var said: Array = []
	for _i in range(6):
		var dlg: Control = mv.call("get_dialogue_box") as Control
		if dlg == null or not bool(dlg.call("is_open")):
			break
		said.append(str(dlg.call("current_text")))
		_tap_key(KEY_ENTER)
	var pr: Control = mv.call("get_trainer_battle_prompt") as Control
	if pr != null and bool(pr.call("is_open")):
		said.append(str(pr.call("get_prompt_text")))
	remove_child(mv)
	mv.free()
	return said


func _build_grass_variant_rows(base_rows: Array, grass_count: int) -> Array:
	var stripped: Array[String] = []
	var candidates: Array[Vector2i] = []
	for y in range(base_rows.size()):
		var s: String = str(base_rows[y]).replace(",", ".")
		stripped.append(s)
		if y >= 4 and y < base_rows.size() - 4:
			for x in range(4, s.length() - 4):
				if s[x] == ".":
					candidates.append(Vector2i(x, y))
	for i in range(mini(grass_count, candidates.size())):
		var pt: Vector2i = candidates[i]
		var r: String = stripped[pt.y]
		stripped[pt.y] = r.substr(0, pt.x) + "," + r.substr(pt.x + 1)
	var out: Array = []
	for r in stripped:
		out.append(r)
	return out


func _case_e_p5_tall_grass() -> String:
	var route_area := NeighbourhoodsRef.area(ROUTE_LEG_ID)
	var base_doc := CaricatureMapRef.load_map(ROUTE_MAP_PATH)
	if route_area.is_empty() or base_doc.is_empty():
		return "(e): failed to load baseline DC route for P5 fixture"
	var base_rows: Array = base_doc.get("rows", []) as Array
	var base_comp := CaricatureMapRef.compile(route_area, base_doc)
	var base_res := CaricatureCheckRef.measure(base_comp, route_area)
	var reached := maxi(1, int(base_res.get("reached", 2000)))
	var cnt_7 := roundi(0.07 * float(reached))
	var cnt_15 := roundi(0.15 * float(reached))

	var doc_f7 := base_doc.duplicate(true)
	doc_f7["faction"] = "seawall"
	doc_f7["rows"] = _build_grass_variant_rows(base_rows, cnt_7)
	var v_f7 := CaricatureCheckRef.measure(CaricatureMapRef.compile(route_area, doc_f7), route_area)
	if (v_f7.get("failed_rules", []) as Array).has("P5"):
		return "(e): faction route at 7%% grass failed P5 (share=%.3f, fails=%s)" % [float(v_f7.get("tall_grass_share", -1.0)), str(v_f7.get("failed_rules", []))]

	var doc_f15 := base_doc.duplicate(true)
	doc_f15["faction"] = "seawall"
	doc_f15["rows"] = _build_grass_variant_rows(base_rows, cnt_15)
	var v_f15 := CaricatureCheckRef.measure(CaricatureMapRef.compile(route_area, doc_f15), route_area)
	if not (v_f15.get("failed_rules", []) as Array).has("P5"):
		return "(e): faction route at 15%% grass passed P5 (share=%.3f)" % float(v_f15.get("tall_grass_share", -1.0))

	var doc_nf7 := base_doc.duplicate(true)
	doc_nf7["rows"] = _build_grass_variant_rows(base_rows, cnt_7)
	var v_nf7 := CaricatureCheckRef.measure(CaricatureMapRef.compile(route_area, doc_nf7), route_area)
	if not (v_nf7.get("failed_rules", []) as Array).has("P5"):
		return "(e): non-faction route at 7%% grass passed P5 (share=%.3f)" % float(v_nf7.get("tall_grass_share", -1.0))
	return ""


func run_test() -> bool:
	var errs: Array[String] = []
	for msg in [
		_case_a_faction_level(),
		_case_b_faction_wild_band(),
		_case_c_and_d_guard_flow_and_team(),
		_case_e_p5_tall_grass(),
		_case_f_missing_guard_talk_fields_open_nothing(),
		_case_g_beaten_guard_in_a_quest(),
	]:
		if not str(msg).is_empty():
			errs.append(str(msg))
	if not errs.is_empty():
		for e in errs:
			push_error("FAIL [faction_street_test]: %s" % e)
		return false
	print("[FACTION STREET TEST OK] a_faction_level=PASS b_faction_wild_band=PASS c_guard_block_prompt_save=PASS d_guard_six_team=PASS e_p5_grass_share=PASS f_missing_fields_open_nothing=PASS g_beaten_guard_in_a_quest=PASS")
	return true
