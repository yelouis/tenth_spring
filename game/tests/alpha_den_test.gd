extends Node

## game/tests/alpha_den_test.gd — Unit & Falsification Suite for Boss Dens, Catch Rate 3 & F211 (Item 235 / M308, Decisions 160 & 161)
## Contract: docs/design_encounters_and_haunted_zones.md §4b, docs/design_creatures_and_battles.md §9 & §9a,
##           docs/agent_execution_guide.md §3.8; docs/content_philadelphia_talk.md §6.9 (the live den, Item 246)

const MainScript := preload("res://scenes/main.gd")
const WorldClock := preload("res://world/world_clock.gd")
const PokemonInstanceRef := preload("res://creatures/pokemon.gd")
const PlayerWalker := preload("res://world/player_walker.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const AlphaPatrolRef := preload("res://world/alpha_patrol.gd")
const AlphaDensRef := preload("res://world/alpha_dens.gd")
const CatchRef := preload("res://battle/catch.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleTextRef := preload("res://battle/battle_text.gd")
const StatsRef := preload("res://creatures/stats.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")

const TEST_DB := "user://test/alpha_den_test.db"
const TEST_DB_TMP := "user://test/alpha_den_test.db.tmp"
const TEST_ROOT := "user://test/alpha_den_test_data"
const TEST_INTERIORS_DIR := "user://test/alpha_den_test_data/interiors"
const TEST_LORE_DIR := "user://test/alpha_den_test_data/lore"

const DEN_ID := "test-den"
const DEN_INTERIOR_ID := "philadelphia:test-den"
const DEN_PLACE := "city:philadelphia"
const AREA_MALL := "hood:washington-dc:national-mall"

const DEN_SPECIES_0 := 784
const DEN_SPECIES_1 := 248

const PINNED_1_TO_60: Array = [
	[2, 0], [5, 1], [11, 1], [15, 0], [19, 0],
	[21, 1], [28, 1], [30, 0], [36, 0], [37, 1],
	[41, 0], [47, 0], [49, 0], [54, 0], [59, 0],
]

## The dens the game has, each played on a sleeping day and on a waking one (Items 246 and 255). "days" are the waking days
## of its first sixty with that city as the starter's: [day, 0 for the first of its pair, 1 for the second].
## "guide", "lever" and "box" are where the player stands to talk or pull, "way" the tile the lever opens, "down" the landing.
const LIVE_DENS: Array[Dictionary] = [
	{
		"id": "eastern-state", "interior": "philadelphia:eastern-state", "place": "city:philadelphia", "area": "hood:philadelphia:fairmount",
		"door": Vector2i(140, 52), "background": "stone_prison", "asleep": 2, "awake": 1,
		"guide": [Vector2i(8, 19), "N"], "lever": [Vector2i(1, 11), "N"], "lever_says": "one more door", "way": Vector2i(10, 5),
		"down": Vector2i(8, 2), "box": [Vector2i(13, 6), "N"], "lamps": [3, 4], "walk": [Vector2i(8, 7), Vector2i(0, 1), 3],
		"days": [
			[1, 1], [5, 0], [9, 0], [13, 0], [20, 0],
			[23, 0], [28, 1], [32, 1], [35, 1], [40, 1],
			[43, 0], [47, 0], [52, 0], [55, 0], [59, 1],
		],
	},
	{
		"id": "streetcar-station", "interior": "dc:streetcar-station", "place": "city:washington-dc", "area": "hood:washington-dc:dupont-circle",
		"door": Vector2i(69, 59), "background": "streetcar_platform", "asleep": 2, "awake": 1,
		"guide": [Vector2i(9, 4), "N"], "lever": [Vector2i(7, 3), "N"], "lever_says": "platform gate folds back", "way": Vector2i(15, 4),
		"down": Vector2i(13, 12), "box": [Vector2i(3, 13), "N"], "lamps": [3, 4], "walk": [Vector2i(16, 9), Vector2i(1, 0), 3],
		"days": [
			[1, 0], [5, 1], [11, 1], [13, 1], [20, 1],
			[22, 1], [28, 0], [31, 1], [34, 0], [40, 0],
			[42, 1], [47, 1], [49, 1], [55, 1], [58, 1],
		],
	},
]

func _rm_tree(path: String) -> void:
	var abs_p := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(abs_p):
		return
	var da := DirAccess.open(abs_p)
	if da != null:
		da.list_dir_begin()
		var nm := da.get_next()
		while not nm.is_empty():
			if nm != "." and nm != "..":
				var child := path.path_join(nm)
				if da.current_is_dir():
					_rm_tree(child)
				else:
					DirAccess.remove_absolute(ProjectSettings.globalize_path(child))
			nm = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(abs_p)

func _write_json(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "  "))
		f.close()

func _reset_db(starter_pid: String = DEN_PLACE) -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak"]:
		var ap := ProjectSettings.globalize_path(TEST_DB + suf)
		if FileAccess.file_exists(ap):
			DirAccess.remove_absolute(ap)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DB.get_base_dir()))
	DB.configure_paths(TEST_DB, TEST_DB_TMP)
	DB.init_db()
	DB.set_db_meta("starter_place", starter_pid)
	DB.set_db_meta("alpha_dens", "")
	DB.set_db_meta("alpha_patrol", "")

func _cleanup(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	AlphaDensRef.set_config_override_for_tests({})
	InteriorMap.set_interiors_dir_override("")
	QuestEngineRef.set_lore_dir_override("")
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak"]:
		var ap := ProjectSettings.globalize_path(TEST_DB + suf)
		if FileAccess.file_exists(ap):
			DirAccess.remove_absolute(ap)
	_rm_tree(TEST_ROOT)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _fail_clean(msg: String, nodes: Array = []) -> bool:
	push_error("FAIL [alpha_den_test]: %s" % msg)
	_cleanup(nodes)
	return false

func _stub_species(dex: int) -> Dictionary:
	return {
		"dex": dex,
		"pokemon_id": dex,
		"base_stats": {"hp": 85, "atk": 110, "def": 100, "spa": 100, "spd": 95, "spe": 85},
		"types": ["dragon", "fighting"] if dex == DEN_SPECIES_0 else ["rock", "dark"],
		"abilities": [35],
		"catch_rate": 45,
		"weight_hg": 800,
		"base_exp": 270,
		"growth_rate_id": 1,
		"gender_rate": 4,
		"base_happiness": 35,
	}

func _stub_move(mid: int) -> Dictionary:
	return {"move_id": mid, "type": "normal", "category": "physical", "power": 80, "accuracy": 100, "pp": 15, "priority": 0}

func _make_mon(uid: String, dex: int, lv: int) -> RefCounted:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("alpha_den_mon:%s:%d:%d" % [uid, dex, lv])
	return PokemonInstanceRef.generate_wild(dex, lv, rng, {
		"uid": uid,
		"species_data": _stub_species(dex),
		"move_lookup": Callable(self, "_stub_move"),
		"moves": [33, 33, 33, 33],
	})

func _make_test_den_dict(den_id: String = DEN_ID, iid: String = DEN_INTERIOR_ID) -> Dictionary:
	return {
		"id": den_id,
		"place_id": DEN_PLACE,
		"interior_id": iid,
		"species": [
			{"dex": DEN_SPECIES_0, "nature": 13, "evs": [4, 252, 0, 0, 0, 252], "item": 247, "moves": [370, 337, 89, 398]},
			{"dex": DEN_SPECIES_1, "nature": 3, "evs": [252, 252, 0, 0, 4, 0], "item": 211, "moves": [157, 242, 280, 89]},
		],
		"zone": "",
		"battle_background": "mountain",
		"lines": {
			"alpha_warning": "Test den warning: something heavy stirs under the stone floor today.",
			"alpha_stair_notice": "Test den stair notice: the cold lifts and the stone steps tremble.",
			"alpha_meet": "Test den meet: an alpha {species:N} steps out from the vault!",
			"alpha_no_run": "Test den no run: the alpha {species:N} blocks the exit!",
			"alpha_knocked_out": "Test den KO: the alpha {species:N} retreated into the deep cells.",
			"alpha_caught": "Test den caught: the red glow fades from {species:N} inside the vault.",
		},
	}

func _make_test_den_interior(iid: String = DEN_INTERIOR_ID) -> Dictionary:
	var g1: Array = [
		"############",
		"#===d======#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#####DD#####",
	]
	var g2: Array = [
		"############",
		"#===U======#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"############",
	]
	return {
		"schema": 1,
		"id": iid,
		"area_id": AREA_MALL,
		"title": "Test Den Hall",
		"atmosphere": "subdued",
		"battle_background": "mountain",
		"floors": [
			{
				"floor_id": "1F", "label": "1F — Entry", "theme": "stone", "width": 12, "height": 9, "grid": g1,
				"warps": [], "stairs": [{"at": [4, 1], "to_floor": "B1", "to": [4, 2], "dir": "down"}],
				"switches": [], "stamps": [], "fixtures": [], "items": [], "signs": [],
				"npcs": [
					{
						"id": "td_warden", "name": "Keeper Ward", "sprite": "gentleman", "at": [3, 6], "facing": "S",
						"role": "talk", "boss_warning": true,
						"text": ["Ordinary line one.", "Ordinary line two."],
					},
					{
						"id": "td_other", "name": "Quiet Visitor", "sprite": "town_man", "at": [8, 6], "facing": "S",
						"role": "talk",
						"text": ["Visitor line one.", "Visitor line two."],
					},
				],
			},
			{
				"floor_id": "B1", "label": "B1 — Cellar", "theme": "stone", "dark": true,
				"patrol_at": [[4, 5], [5, 5]], "width": 12, "height": 9, "grid": g2,
				"warps": [], "stairs": [{"at": [4, 1], "to_floor": "1F", "to": [4, 2], "dir": "up"}],
				"switches": [], "stamps": [], "fixtures": [], "npcs": [], "items": [], "signs": [],
			},
		],
	}

func _make_dark_and_lit_encounter_interior(iid: String) -> Dictionary:
	var g_lit: Array = [
		"############",
		"#===d======#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#####DD#####",
	]
	var g_dark: Array = [
		"############",
		"#===U======#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"#..........#",
		"############",
	]
	return {
		"schema": 1,
		"id": iid,
		"area_id": AREA_MALL,
		"title": "Dark/Lit Wild Probe",
		"atmosphere": "subdued",
		"floors": [
			{
				"floor_id": "LIT", "label": "Lit Floor", "theme": "stone", "encounter_zone": "industrial",
				"width": 12, "height": 9, "grid": g_lit,
				"warps": [], "stairs": [{"at": [4, 1], "to_floor": "DARK", "to": [4, 2], "dir": "down"}],
				"switches": [], "stamps": [], "fixtures": [], "npcs": [], "items": [], "signs": [],
			},
			{
				"floor_id": "DARK", "label": "Dark Tunnel", "theme": "stone", "dark": true, "encounter_zone": "industrial",
				"width": 12, "height": 9, "grid": g_dark,
				"warps": [], "stairs": [{"at": [4, 1], "to_floor": "LIT", "to": [4, 2], "dir": "up"}],
				"switches": [], "stamps": [], "fixtures": [], "npcs": [], "items": [], "signs": [],
			},
		],
	}

func _step_walker(w: PlayerWalker, dir: Vector2i) -> void:
	w.step_simulation(PlayerWalker.walk_step_duration() + 0.002, dir, false)

func _walk_dir(w: PlayerWalker, dir: Vector2i, steps: int) -> void:
	var fstr := "S"
	if dir == Vector2i(0, -1): fstr = "N"
	elif dir == Vector2i(1, 0): fstr = "E"
	elif dir == Vector2i(-1, 0): fstr = "W"
	if w.facing != fstr:
		_step_walker(w, dir)
	for _i in range(steps):
		_step_walker(w, dir)

func _find_low_rng(limit: float) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	for s in range(1, 5000):
		r.seed = s
		if r.randf() < limit:
			r.seed = s
			return r
	r.seed = 1
	return r

func _mount_world() -> Array:
	var now := int(Time.get_unix_time_from_system())
	DB.upsert_neighbourhood_state(AREA_MALL, "city:washington-dc", 2, "pick", now)
	var m: Node2D = MainScript.new()
	m.set_meta("skip_ready_boot", true)
	add_child(m)
	var mv: Node = m.distort_to_place("city:washington-dc", true)
	return [m, mv]

# (a) Schedule: exact 15 pinned awake days in 1..60, 100/400 awake, max sleep <= 6, reload determinism
func _case_a_schedule_pinned_and_bounds() -> bool:
	_reset_db(DEN_PLACE)
	var den := _make_test_den_dict()
	AlphaDensRef.set_config_override_for_tests({"wake_one_day_in": 4, "away_days": 3, "dens": [den]})

	var clk := WorldClock.new()
	var got_1_60: Array = []
	var awake_count := 0
	var cur_sleep := 0
	var max_sleep := 0
	for d in range(1, 401):
		clk.set_minutes((d - 1) * 1440 + 720, true)
		var res := AlphaDensRef.today(DB, clk, den)
		# Reload on same day must give identical answer
		var res_reload := AlphaDensRef.today(DB, clk, den)
		if res != res_reload:
			return _fail_clean("(a) same-day reload mismatch on day %d: %s vs %s" % [d, str(res), str(res_reload)])
		if res.is_empty():
			cur_sleep += 1
			max_sleep = maxi(max_sleep, cur_sleep)
		else:
			awake_count += 1
			cur_sleep = 0
			var dex := int(res.get("dex", 0))
			var sp_idx := 0 if dex == DEN_SPECIES_0 else (1 if dex == DEN_SPECIES_1 else -1)
			if sp_idx < 0:
				return _fail_clean("(a) unexpected species dex %d on day %d" % [dex, d])
			if d <= 60:
				got_1_60.append([d, sp_idx])

	if got_1_60 != PINNED_1_TO_60:
		return _fail_clean("(a) pinned days 1..60 mismatch:\n  got=%s\n  exp=%s" % [str(got_1_60), str(PINNED_1_TO_60)])
	if awake_count != 100:
		return _fail_clean("(a) expected exactly 100 awake days in 1..400, got %d" % awake_count)
	if max_sleep > 6:
		return _fail_clean("(a) max consecutive sleep %d > 6" % max_sleep)

	_cleanup()
	return true

# (b) Awake day vs sleeping day: NPC warning, floor notice once, patrol_at battle, bg, lines, catch_context
func _case_b_awake_and_sleeping_play() -> bool:
	_reset_db(DEN_PLACE)
	var den := _make_test_den_dict()
	AlphaDensRef.set_config_override_for_tests({"wake_one_day_in": 4, "away_days": 3, "dens": [den]})
	_write_json(TEST_INTERIORS_DIR + "/philadelphia/test-den.json", _make_test_den_interior())
	InteriorMap.set_interiors_dir_override(TEST_INTERIORS_DIR)
	QuestEngineRef.set_lore_dir_override(TEST_LORE_DIR)

	var p_top := _make_mon("p_den_50", 607, 50)
	DB.save_pokemon_instance(p_top)
	DB.set_party_slots([p_top.uid])
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	DB.add_inventory_item(0, 1, 2)
	DB.add_inventory_item(0, 63, 2)

	var pair := _mount_world()
	var m: Node2D = pair[0]
	var mv: Node = pair[1]
	mv.get_world_clock().set_running(false)

	# --- Sleeping day (day 1) ---
	mv.get_world_clock().set_minutes(720, true) # Day 1
	var iv_sleep: Node = m.enter_interior_from_map(mv, DEN_INTERIOR_ID, {"place_id": DEN_PLACE, "return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})
	if iv_sleep == null:
		return _fail_clean("(b) failed to enter den on sleeping day", [m])
	if iv_sleep.is_current_floor_dark() or iv_sleep.get_dialogue_box().visible:
		return _fail_clean("(b) sleeping day 1F should be lit and show no notice", [m])
	iv_sleep.get_player_walker().place_at(Vector2i(4, 6), "W", false)
	iv_sleep.trigger_interact_for_walker()
	var sl_lines: Array = iv_sleep.get_dialogue_box().get_all_lines() as Array
	if sl_lines != ["Ordinary line one.", "Ordinary line two."]:
		return _fail_clean("(b) sleeping day door NPC wrong lines: %s" % str(sl_lines), [m])
	iv_sleep.get_dialogue_box().close()
	iv_sleep.switch_floor(1, Vector2i(4, 2), "S")
	if not iv_sleep.is_current_floor_dark() or iv_sleep.get_dialogue_box().visible:
		return _fail_clean("(b) sleeping day B1 must be dark with no notice", [m])
	_walk_dir(iv_sleep.get_player_walker(), Vector2i(0, 1), 3) # (4,2) -> (4,5) patrol_at
	if m.is_battle_handoff_active() or iv_sleep.get_dialogue_box().visible:
		return _fail_clean("(b) sleeping day triggered boss on patrol_at", [m])
	m.exit_interior_to_map(iv_sleep, {"return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})

	# --- Awake day (day 2 -> DEN_SPECIES_0) ---
	mv.get_world_clock().set_minutes(1440 + 720, true) # Day 2
	var iv_aw: Node = m.enter_interior_from_map(mv, DEN_INTERIOR_ID, {"place_id": DEN_PLACE, "return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})
	if iv_aw == null:
		return _fail_clean("(b) failed to enter den on awake day", [m])
	if iv_aw.is_current_floor_dark():
		return _fail_clean("(b) awake day 1F must stay lit", [m])
	if iv_aw.get_dialogue_box().visible:
		return _fail_clean("(b) awake day 1F must not show cellar stair notice yet", [m])
	# Door NPC with boss_warning says alpha_warning
	iv_aw.get_player_walker().place_at(Vector2i(4, 6), "W", false)
	iv_aw.trigger_interact_for_walker()
	var aw_lines: Array = iv_aw.get_dialogue_box().get_all_lines() as Array
	if aw_lines != [str(den["lines"]["alpha_warning"])]:
		return _fail_clean("(b) awake day warning NPC mismatch: %s" % str(aw_lines), [m])
	iv_aw.get_dialogue_box().close()
	# Non-warning NPC still says ordinary lines
	iv_aw.get_player_walker().place_at(Vector2i(7, 6), "E", false)
	iv_aw.trigger_interact_for_walker()
	var oth_lines: Array = iv_aw.get_dialogue_box().get_all_lines() as Array
	if oth_lines != ["Visitor line one.", "Visitor line two."]:
		return _fail_clean("(b) awake day non-warning NPC altered: %s" % str(oth_lines), [m])
	iv_aw.get_dialogue_box().close()

	# Go down to B1 -> alpha_stair_notice shows ONCE
	iv_aw.set_encounter_rng_for_test(RandomNumberGenerator.new(), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	iv_aw.switch_floor(1, Vector2i(4, 2), "S")
	var dlg_st: Control = iv_aw.get_dialogue_box()
	if not dlg_st.visible or str(dlg_st.current_text()) != str(den["lines"]["alpha_stair_notice"]):
		return _fail_clean("(b) awake day B1 missing alpha_stair_notice: got '%s'" % str(dlg_st.current_text()), [m])
	dlg_st.close()
	# Going up and back down must NOT repeat the stair notice
	iv_aw.switch_floor(0, Vector2i(4, 2), "S")
	iv_aw.switch_floor(1, Vector2i(4, 2), "S")
	if iv_aw.get_dialogue_box().visible:
		return _fail_clean("(b) alpha_stair_notice repeated on second entry to B1", [m])

	# Step onto patrol_at -> guaranteed meeting (chance = 1.0) with den's alpha_meet
	_walk_dir(iv_aw.get_player_walker(), Vector2i(0, 1), 3) # (4,2) -> (4,5) patrol_at
	var dlg_m: Control = iv_aw.get_dialogue_box()
	var exp_meet := TextTokensRef.resolve(BattleTextRef.alpha_line("alpha_meet", DEN_SPECIES_0, den["lines"]), "")
	if not dlg_m.visible or str(dlg_m.current_text()) != exp_meet:
		return _fail_clean("(b) alpha_meet mismatch: got '%s' exp '%s'" % [str(dlg_m.current_text()), exp_meet], [m])
	dlg_m.close()
	if not m.is_battle_handoff_active():
		return _fail_clean("(b) den battle did not start after closing alpha_meet", [m])

	var eng: Object = m.get_active_battle_engine()
	var bs: Node = m.get_active_battle_scene()
	var snap: Dictionary = eng.call("get_ui_snapshot") as Dictionary
	var sm: Dictionary = bs.call("get_submenus_state") as Dictionary
	if not bool(snap.get("is_alpha_battle", false)):
		return _fail_clean("(b) den battle missing is_alpha_battle=true", [m])
	if str(sm.get("background_id", "")) != "mountain":
		return _fail_clean("(b) den background mismatch: got '%s' exp 'mountain'" % str(sm.get("background_id", "")), [m])
	var wild_inst: Object = m._active_battle_ctx.get("wild_inst", null) as Object
	if wild_inst == null or int(wild_inst.get("dex")) != DEN_SPECIES_0 or int(wild_inst.get("level")) != 50:
		return _fail_clean("(b) den boss species/level mismatch", [m])
	var c_ctx: Dictionary = eng.get("battle").get("catch_context") as Dictionary
	if int(c_ctx.get("catch_rate", -1)) != 3 or not bool(c_ctx.get("is_dark_place", false)):
		return _fail_clean("(b) den catch_context mismatch: %s" % str(c_ctx), [m])

	# Verify RUN gives den's custom alpha_no_run
	var r_run: Dictionary = eng.call("submit_player_choice", "run") as Dictionary
	var exp_nr := TextTokensRef.resolve(BattleTextRef.alpha_line("alpha_no_run", DEN_SPECIES_0, den["lines"]), "")
	if bool(r_run.get("ok", false)) or (r_run.get("messages", []) as Array).is_empty() or str((r_run.get("messages", []) as Array)[0]) != exp_nr:
		return _fail_clean("(b) den alpha_no_run mismatch: %s vs %s" % [str(r_run.get("messages", [])), exp_nr], [m])

	# Escape with item 63 -> boss MUST remain in den today!
	var r_esc: Dictionary = eng.call("submit_player_choice", "bag 63") as Dictionary
	if not bool(r_esc.get("ended", false)) or str(r_esc.get("end_reason", "")) != "player_fled":
		return _fail_clean("(b) item 63 escape failed: %s" % str(r_esc), [m])
	m._on_walking_battle_finished({"end_reason": "player_fled", "winner": 0})
	var after_esc := AlphaDensRef.today(DB, mv.get_world_clock(), den)
	if after_esc.is_empty() or int(after_esc.get("dex", 0)) != DEN_SPECIES_0:
		return _fail_clean("(b) escape item cleared den boss: %s" % str(after_esc), [m])

	# Re-enter B1 -> catch with item 1 -> verify den's custom alpha_caught
	iv_aw.switch_floor(0, Vector2i(4, 2), "S")
	iv_aw.switch_floor(1, Vector2i(4, 2), "S")
	_walk_dir(iv_aw.get_player_walker(), Vector2i(0, 1), 3)
	iv_aw.get_dialogue_box().close()
	var eng2: Object = m.get_active_battle_engine()
	var r_cap: Dictionary = eng2.call("submit_player_choice", "ball 1") as Dictionary
	var exp_cap := TextTokensRef.resolve(BattleTextRef.alpha_line("alpha_caught", DEN_SPECIES_0, den["lines"]), "")
	if not bool(r_cap.get("ended", false)) or not (r_cap.get("messages", []) as Array).has(exp_cap):
		return _fail_clean("(b) den alpha_caught mismatch: got %s exp %s" % [str(r_cap.get("messages", [])), exp_cap], [m])
	m._on_walking_battle_finished({"end_reason": "caught", "winner": 0})
	if not AlphaDensRef.today(DB, mv.get_world_clock(), den).is_empty():
		return _fail_clean("(b) den not emptied after catch", [m])

	_cleanup([m])
	return true

# (c) Outcomes: KO 3-day away (other species can come meanwhile), caught never returns, both caught never wakes
func _case_c_ko_cooldown_and_caught_permanence() -> bool:
	_reset_db(DEN_PLACE)
	var den := _make_test_den_dict()
	AlphaDensRef.set_config_override_for_tests({"wake_one_day_in": 4, "away_days": 3, "dens": [den]})
	_write_json(TEST_INTERIORS_DIR + "/philadelphia/test-den.json", _make_test_den_interior())
	InteriorMap.set_interiors_dir_override(TEST_INTERIORS_DIR)
	QuestEngineRef.set_lore_dir_override(TEST_LORE_DIR)

	var p_top := _make_mon("p_den_ko", 607, 50)
	DB.save_pokemon_instance(p_top)
	DB.set_party_slots([p_top.uid])
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})

	var pair := _mount_world()
	var m: Node2D = pair[0]
	var mv: Node = pair[1]
	mv.get_world_clock().set_running(false)

	# On day 2 (awake DEN_SPECIES_0), walk & KO via main.gd -> den empties today, alpha_knocked_out shown
	mv.get_world_clock().set_minutes(1440 + 720, true) # Day 2
	var iv: Node = m.enter_interior_from_map(mv, DEN_INTERIOR_ID, {"place_id": DEN_PLACE, "return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})
	iv.set_encounter_rng_for_test(RandomNumberGenerator.new(), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	iv.switch_floor(1, Vector2i(4, 2), "S")
	iv.get_dialogue_box().close()
	_walk_dir(iv.get_player_walker(), Vector2i(0, 1), 3)
	iv.get_dialogue_box().close()
	m._on_walking_battle_finished({"end_reason": "ko", "winner": 0})
	if not AlphaDensRef.today(DB, mv.get_world_clock(), den).is_empty():
		return _fail_clean("(c) KO did not empty den for rest of day 2", [m])
	var exp_ko := TextTokensRef.resolve(BattleTextRef.alpha_line("alpha_knocked_out", DEN_SPECIES_0, den["lines"]), "")
	if not iv.get_dialogue_box().visible or str(iv.get_dialogue_box().current_text()) != exp_ko:
		return _fail_clean("(c) den alpha_knocked_out mismatch: got '%s' exp '%s'" % [str(iv.get_dialogue_box().current_text()), exp_ko], [m])

	# Test 3-day away window specifically: KO DEN_SPECIES_0 on day 35 -> away_until = 38.
	# Day 36 is an awake day (normally DEN_SPECIES_0 per pinned table!), so on day 36 DEN_SPECIES_1 must appear instead!
	var clk := WorldClock.new()
	DB.set_db_meta("alpha_dens", "")
	clk.set_minutes((35 - 1) * 1440 + 720, true) # Day 35
	AlphaDensRef.record_outcome(DB, clk, DEN_ID, DEN_SPECIES_0, "ko")
	clk.set_minutes((36 - 1) * 1440 + 720, true) # Day 36 (36 < 38 -> DEN_SPECIES_0 away!)
	var d36 := AlphaDensRef.today(DB, clk, den)
	if d36.is_empty() or int(d36.get("dex", 0)) != DEN_SPECIES_1:
		return _fail_clean("(c) expected other species %d on day 36 while %d is away, got %s" % [DEN_SPECIES_1, DEN_SPECIES_0, str(d36)], [m])
	# Also KO DEN_SPECIES_1 on day 36 -> away_until = 39; day 37 is awake day but BOTH away (37 < 38 and 37 < 39) -> sleeps!
	AlphaDensRef.record_outcome(DB, clk, DEN_ID, DEN_SPECIES_1, "ko")
	clk.set_minutes((37 - 1) * 1440 + 720, true) # Day 37
	if not AlphaDensRef.today(DB, clk, den).is_empty():
		return _fail_clean("(c) expected sleep on day 37 while both away", [m])
	# On day 41 (41 >= 38 and 41 >= 39), DEN_SPECIES_0 is eligible again (pinned 41:0)
	clk.set_minutes((41 - 1) * 1440 + 720, true)
	var d41 := AlphaDensRef.today(DB, clk, den)
	if d41.is_empty() or int(d41.get("dex", 0)) != DEN_SPECIES_0:
		return _fail_clean("(c) expected %d back on day 41, got %s" % [DEN_SPECIES_0, str(d41)], [m])

	# Catch DEN_SPECIES_0 -> never appears again across days 42..100 (only DEN_SPECIES_1 appears)
	AlphaDensRef.record_outcome(DB, clk, DEN_ID, DEN_SPECIES_0, "caught")
	var saw_sp1 := 0
	for d in range(42, 101):
		clk.set_minutes((d - 1) * 1440 + 720, true)
		var pd := AlphaDensRef.today(DB, clk, den)
		if not pd.is_empty():
			if int(pd.get("dex", 0)) == DEN_SPECIES_0:
				return _fail_clean("(c) caught species %d returned on day %d" % [DEN_SPECIES_0, d], [m])
			if int(pd.get("dex", 0)) == DEN_SPECIES_1:
				saw_sp1 += 1
	if saw_sp1 == 0:
		return _fail_clean("(c) remaining uncaught species never woke over days 42..100", [m])

	# Catch DEN_SPECIES_1 too -> never wakes across days 101..160
	clk.set_minutes((100 - 1) * 1440 + 720, true)
	AlphaDensRef.record_outcome(DB, clk, DEN_ID, DEN_SPECIES_1, "caught")
	for d in range(101, 161):
		clk.set_minutes((d - 1) * 1440 + 720, true)
		var pd2 := AlphaDensRef.today(DB, clk, den)
		if not pd2.is_empty():
			return _fail_clean("(c) den woke on day %d after both species caught: %s" % [d, str(pd2)], [m])

	_cleanup([m])
	return true

# (d) Checker falsifiers & live config invariants
func _case_d_checker_falsifiers_and_configs() -> bool:
	var live_patrol: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/alpha_patrol.json"))
	if not (live_patrol is Dictionary) or int((live_patrol as Dictionary).get("catch_rate", -1)) != 3:
		return _fail_clean("(d) live alpha_patrol.json missing top-level catch_rate=3")
	for sp_v in ((live_patrol as Dictionary).get("species", []) as Array):
		if sp_v is Dictionary and (sp_v as Dictionary).has("catch_rate"):
			return _fail_clean("(d) live alpha_patrol.json species row still has per-species catch_rate")
	if AlphaPatrolRef.catch_rate() != 3:
		return _fail_clean("(d) AlphaPatrol.catch_rate() != 3")

	var live_dens_res := InteriorCheck.check_boss_dens()
	if not bool(live_dens_res.get("ok", false)):
		return _fail_clean("(d) live alpha_dens.json failed check_boss_dens: %s" % str(live_dens_res))

	var base_doc := _make_test_den_interior()
	var loader := func(iid: String) -> Dictionary:
		if iid == DEN_INTERIOR_ID or iid == "philadelphia:test-den-2":
			var copy := base_doc.duplicate(true)
			copy["id"] = iid
			return copy
		return {}

	var ok_res := InteriorCheck.check_boss_dens({"dens": [_make_test_den_dict()]}, loader)
	if not bool(ok_res.get("ok", false)):
		return _fail_clean("(d) valid test-den failed checker: %s" % str(ok_res))

	# 1. One species
	var d_one := _make_test_den_dict()
	d_one["species"] = [d_one["species"][0]]
	var r_one := InteriorCheck.check_boss_dens({"dens": [d_one]}, loader)
	if bool(r_one.get("ok", true)) or not "\n".join(PackedStringArray(r_one["errors"])).contains("expected exactly 2 species"):
		return _fail_clean("(d) 1-species falsifier mismatch: %s" % str(r_one))

	# 2. Species outside the nine
	var d_badsp := _make_test_den_dict()
	(d_badsp["species"][1] as Dictionary)["dex"] = 25
	var r_badsp := InteriorCheck.check_boss_dens({"dens": [d_badsp]}, loader)
	if bool(r_badsp.get("ok", true)) or not "\n".join(PackedStringArray(r_badsp["errors"])).contains("not one of the nine"):
		return _fail_clean("(d) non-allowed-species falsifier mismatch: %s" % str(r_badsp))

	# 3. Duplicate pair (reversed order)
	var d_dup1 := _make_test_den_dict("den-a", DEN_INTERIOR_ID)
	var d_dup2 := _make_test_den_dict("den-b", "philadelphia:test-den-2")
	d_dup2["species"] = [d_dup2["species"][1], d_dup2["species"][0]]
	var r_dup := InteriorCheck.check_boss_dens({"dens": [d_dup1, d_dup2]}, loader)
	if bool(r_dup.get("ok", true)) or not "\n".join(PackedStringArray(r_dup["errors"])).contains("duplicate species pair"):
		return _fail_clean("(d) duplicate-pair falsifier mismatch: %s" % str(r_dup))

	# 4. Missing line
	var d_noline := _make_test_den_dict()
	(d_noline["lines"] as Dictionary).erase("alpha_caught")
	var r_noline := InteriorCheck.check_boss_dens({"dens": [d_noline]}, loader)
	if bool(r_noline.get("ok", true)) or not "\n".join(PackedStringArray(r_noline["errors"])).contains("missing required line 'alpha_caught'"):
		return _fail_clean("(d) missing-line falsifier mismatch: %s" % str(r_noline))

	# 5. Concrete {species:248} token forbidden, unknown bg, bad patrol_at count, bad boss_warning count
	var d_tok := _make_test_den_dict()
	(d_tok["lines"] as Dictionary)["alpha_meet"] = "An alpha {species:248} appears!"
	var r_tok := InteriorCheck.check_boss_dens({"dens": [d_tok]}, loader)
	if bool(r_tok.get("ok", true)) or not "\n".join(PackedStringArray(r_tok["errors"])).contains("{species:N}"):
		return _fail_clean("(d) concrete species token falsifier mismatch: %s" % str(r_tok))

	var d_bg := _make_test_den_dict()
	d_bg["battle_background"] = "unknown_bg_xyz"
	var r_bg := InteriorCheck.check_boss_dens({"dens": [d_bg]}, loader)
	if bool(r_bg.get("ok", true)) or not "\n".join(PackedStringArray(r_bg["errors"])).contains("unknown battle_background"):
		return _fail_clean("(d) unknown-bg falsifier mismatch: %s" % str(r_bg))

	var no_warn_loader := func(_iid: String) -> Dictionary:
		var c := base_doc.duplicate(true)
		(c["floors"][0]["npcs"][0] as Dictionary)["boss_warning"] = false
		return c
	var r_nw := InteriorCheck.check_boss_dens({"dens": [_make_test_den_dict()]}, no_warn_loader)
	if bool(r_nw.get("ok", true)) or not "\n".join(PackedStringArray(r_nw["errors"])).contains("boss_warning"):
		return _fail_clean("(d) missing boss_warning falsifier mismatch: %s" % str(r_nw))

	return true

# (e) 20,000 seeded item-2 throws (1 HP, asleep): Gen 8 catch.gd formula (Decision 84, pinned in battle_catch_evo_test:76):
#     boss catch_rate=3 -> a=61235, b=38503, theoretical 11.91% (+/- 1.0%); wild catch_rate=45 -> a=918527, b=63975, theoretical 90.81% (+/- 1.0%)
func _case_e_catch_rate_20000_throws() -> bool:
	var trials := 20000
	var boss_rng := BattleRandomRef.create_seeded(235001)
	var wild_rng := BattleRandomRef.create_seeded(235002)
	var boss_params := {
		"ball_id": 2, "wild_dex": DEN_SPECIES_0, "wild_level": 50,
		"max_hp": 200, "cur_hp": 1, "catch_rate": AlphaPatrolRef.catch_rate(),
		"wild_status": StatsRef.STATUS_SLP, "dex_caught": 0,
	}
	var wild_params := boss_params.duplicate()
	wild_params["catch_rate"] = 45
	var b_comp: Dictionary = CatchRef.compute(boss_params)
	var w_comp: Dictionary = CatchRef.compute(wild_params)
	if int(b_comp["a"]) != 61235 or int(b_comp["b"]) != 38503 or int(b_comp["effective_catch_rate"]) != 3:
		return _fail_clean("(e) boss Catch.compute mismatch: %s" % str(b_comp))
	if int(w_comp["a"]) != 918527 or int(w_comp["b"]) != 63975 or int(w_comp["effective_catch_rate"]) != 45:
		return _fail_clean("(e) wild Catch.compute mismatch: %s" % str(w_comp))
	var boss_hits := 0
	var wild_hits := 0
	for _i in range(trials):
		if bool((CatchRef.attempt_catch(boss_params, boss_rng) as Dictionary).get("caught", false)):
			boss_hits += 1
		if bool((CatchRef.attempt_catch(wild_params, wild_rng) as Dictionary).get("caught", false)):
			wild_hits += 1
	var boss_pct := 100.0 * float(boss_hits) / float(trials)
	var wild_pct := 100.0 * float(wild_hits) / float(trials)
	if boss_pct < 10.91 or boss_pct > 12.91:
		return _fail_clean("(e) boss catch rate 3 item-2 pct=%.2f%% outside [10.91, 12.91]" % boss_pct)
	if wild_pct < 89.81 or wild_pct > 91.81:
		return _fail_clean("(e) wild catch rate 45 item-2 pct=%.2f%% outside [89.81, 91.81]" % wild_pct)
	print("[ALPHA DEN CATCH RATE OK] trials=%d boss_rate3=%.2f%% (%d) wild_rate45=%.2f%% (%d)" % [trials, boss_pct, boss_hits, wild_pct, wild_hits])
	return true

# (f) F211: ordinary wild meeting at noon carries is_dark_place=true in dark tunnel, false in lit room
func _case_f_f211_dark_tunnel_noon_meeting() -> bool:
	_reset_db(DEN_PLACE)
	var iid := "philadelphia:dark-lit-probe"
	_write_json(TEST_INTERIORS_DIR + "/philadelphia/dark-lit-probe.json", _make_dark_and_lit_encounter_interior(iid))
	InteriorMap.set_interiors_dir_override(TEST_INTERIORS_DIR)
	QuestEngineRef.set_lore_dir_override(TEST_LORE_DIR)

	var p1 := _make_mon("p_f211_20", 607, 20)
	DB.save_pokemon_instance(p1)
	DB.set_party_slots([p1.uid])
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})

	var pair := _mount_world()
	var m: Node2D = pair[0]
	var mv: Node = pair[1]
	mv.get_world_clock().set_minutes(720, true) # Noon (day)
	mv.get_world_clock().set_running(false)

	var iv: Node = m.enter_interior_from_map(mv, iid, {"place_id": DEN_PLACE, "return_area_id": AREA_MALL, "return_x": 105, "return_y": 54})
	if iv == null:
		return _fail_clean("(f) failed to enter dark-lit-probe", [m])

	var captured: Array[Dictionary] = []
	iv.wild_encounter_triggered.connect(func(pl: Dictionary): captured.append(pl))
	# Prevent Main from hijacking our probe signal by disconnecting Main or inspecting _active_battle_ctx
	# Main is already connected, so inspect m._active_battle_ctx after a triggered step!

	# 1. Lit floor at noon -> is_dark_place == false -> item 13 mult == 4096
	iv.set_encounter_rng_for_test(_find_low_rng(0.01), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_walk_dir(iv.get_player_walker(), Vector2i(0, -1), 1)
	if captured.is_empty():
		return _fail_clean("(f) lit floor did not trigger ordinary wild encounter", [m])
	var lit_eo: Dictionary = (captured[0].get("engine_opts", {}) as Dictionary)
	var lit_cc: Dictionary = lit_eo.get("catch_context", {}) as Dictionary
	if bool(lit_eo.get("is_night", true)) or bool(lit_cc.get("is_dark_place", true)):
		return _fail_clean("(f) lit floor at noon must have is_night=false and is_dark_place=false, got eo=%s" % str(lit_eo), [m])
	var lit_eng: Object = m.get_active_battle_engine()
	if lit_eng != null:
		var lit_p: Dictionary = CatchRef.build_params_from_battle(lit_eng.get("battle"), 13)
		var lit_m: int = int((CatchRef.ball_modifiers(13, lit_p) as Dictionary)["mult_4096"])
		if lit_m != 4096:
			return _fail_clean("(f) lit floor noon item 13 mult got %d expected 4096" % lit_m, [m])
		m._on_walking_battle_finished({"end_reason": "player_fled", "winner": 0})

	# 2. Dark tunnel at noon -> is_dark_place == true -> item 13 mult == 12288
	captured.clear()
	iv.switch_floor(1, Vector2i(4, 2), "S")
	iv.set_encounter_rng_for_test(_find_low_rng(0.01), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	_walk_dir(iv.get_player_walker(), Vector2i(0, 1), 1)
	if captured.is_empty():
		return _fail_clean("(f) dark tunnel did not trigger ordinary wild encounter", [m])
	var dk_eo: Dictionary = (captured[0].get("engine_opts", {}) as Dictionary)
	var dk_cc: Dictionary = dk_eo.get("catch_context", {}) as Dictionary
	if bool(dk_eo.get("is_night", true)) or not bool(dk_cc.get("is_dark_place", false)):
		return _fail_clean("(f) dark tunnel at noon must have is_night=false and is_dark_place=true, got eo=%s" % str(dk_eo), [m])
	var dk_eng: Object = m.get_active_battle_engine()
	if dk_eng == null:
		return _fail_clean("(f) dark tunnel battle engine missing", [m])
	var dk_p: Dictionary = CatchRef.build_params_from_battle(dk_eng.get("battle"), 13)
	var dk_m: int = int((CatchRef.ball_modifiers(13, dk_p) as Dictionary)["mult_4096"])
	if dk_m != 12288:
		return _fail_clean("(f) dark tunnel noon item 13 mult got %d expected 12288" % dk_m, [m])
	m._on_walking_battle_finished({"end_reason": "player_fled", "winner": 0})

	_cleanup([m])
	return true

func _say(iv: Node, stand: Vector2i, facing: String) -> Array:
	iv.get_player_walker().place_at(stand, facing, false)
	iv.trigger_interact_for_walker()
	var out: Array = (iv.get_dialogue_box().get_all_lines() as Array).duplicate() if iv.get_dialogue_box().visible else []
	iv.get_dialogue_box().close()
	return out

# (g) One of the game's own dens: its days, its lever and lamps, a sleeping day and a waking one (Items 246 and 255)
func _case_g_live_den(d: Dictionary) -> bool:
	var tag := "(g) %s: " % str(d["id"])
	var place := str(d["place"])
	var iid := str(d["interior"])
	_reset_db(place)
	AlphaDensRef.clear_cache()
	var den := AlphaDensRef.for_id(str(d["id"]))
	if str(den.get("interior_id", "")) != iid or (den.get("species", []) as Array).size() != 2:
		return _fail_clean(tag + "it is missing from alpha_dens.json: %s" % str(den))
	var pair_dex: Array = (den["species"] as Array).map(func(sp: Dictionary) -> int: return int(sp["dex"]))
	var clk := WorldClock.new()
	var days: Array = []
	for n in range(1, 61):
		clk.set_minutes((n - 1) * 1440 + 720, true)
		var res := AlphaDensRef.today(DB, clk, den)
		if not res.is_empty():
			days.append([n, pair_dex.find(int(res.get("dex", 0)))])
	if days != (d["days"] as Array):
		return _fail_clean(tag + "its days 1..60:\n  got=%s\n  exp=%s" % [str(days), str(d["days"])])
	DB.set_db_meta("alpha_dens", "")

	var p_top := _make_mon("p_live_50", 607, 50)
	DB.save_pokemon_instance(p_top)
	DB.set_party_slots([p_top.uid])
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	DB.upsert_neighbourhood_state(str(d["area"]), place, 2, "pick", int(Time.get_unix_time_from_system()))
	var m: Node2D = MainScript.new()
	m.set_meta("skip_ready_boot", true)
	add_child(m)
	var mv: Node = m.distort_to_place(place, true)
	mv.get_world_clock().set_running(false)
	var door: Vector2i = d["door"]
	var back := {"place_id": place, "return_area_id": str(d["area"]), "return_x": door.x, "return_y": door.y}
	var lines: Dictionary = den["lines"]
	var guide: Array = d["guide"]
	var lever: Array = d["lever"]
	var box: Array = d["box"]
	var walk: Array = d["walk"]
	var way: Vector2i = d["way"]

	# --- A sleeping day. The lever opens the way, the platform's or the cellar's own lights it for good, and nothing waits. ---
	mv.get_world_clock().set_minutes((int(d["asleep"]) - 1) * 1440 + 720, true)
	var iv: Node = m.enter_interior_from_map(mv, iid, back)
	if iv == null:
		return _fail_clean(tag + "couldn't walk in", [m])
	var said := _say(iv, guide[0], str(guide[1]))
	if said.size() != 2 or said.has(str(lines["alpha_warning"])):
		return _fail_clean(tag + "on a sleeping day the one at the door said %s" % str(said), [m])
	if iv.is_tile_passable_for_walker(way.x, way.y):
		return _fail_clean(tag + "the way down is open before its lever", [m])
	said = _say(iv, lever[0], str(lever[1]))
	if said.size() != 2 or not " ".join(PackedStringArray(said)).contains(str(d["lever_says"])) or not iv.is_tile_passable_for_walker(way.x, way.y):
		return _fail_clean(tag + "the lever said %s, and the way is open: %s" % [str(said), str(iv.is_tile_passable_for_walker(way.x, way.y))], [m])
	iv.switch_floor(1, d["down"], "S")
	var lamps: Object = iv.get_lamp_lights()
	if not iv.is_current_floor_dark() or iv.get_dialogue_box().visible or lamps == null or int(lamps.lamps_burning()) != 0:
		return _fail_clean(tag + "down there it must start dark and silent on a sleeping day", [m])
	said = _say(iv, box[0], str(box[1]))
	lamps.call("_process", 5.0)
	if said.size() != 2 or iv.is_current_floor_dark() or [int(lamps.lamps_burning()), int(lamps.lamp_count())] != (d["lamps"] as Array):
		return _fail_clean(tag + "the lamps' lever said %s; dark %s, lamps %d of %d" % [str(said), str(iv.is_current_floor_dark()), int(lamps.lamps_burning()), int(lamps.lamp_count())], [m])
	iv.get_player_walker().place_at(walk[0], "S", false)
	_walk_dir(iv.get_player_walker(), walk[1], int(walk[2])) # onto its ground, where it waits on a waking day
	if iv.get_player_walker().grid_pos != (walk[0] as Vector2i) + (walk[1] as Vector2i) * int(walk[2]):
		return _fail_clean(tag + "the walk onto its ground stopped at %s" % str(iv.get_player_walker().grid_pos), [m])
	if m.is_battle_handoff_active() or iv.get_dialogue_box().visible:
		return _fail_clean(tag + "something met the player on a sleeping day", [m])
	m.exit_interior_to_map(iv, back)

	# --- A waking day. The lamps are still on, and they tremble. ---
	mv.get_world_clock().set_minutes((int(d["awake"]) - 1) * 1440 + 720, true)
	iv = m.enter_interior_from_map(mv, iid, back)
	said = _say(iv, guide[0], str(guide[1]))
	if said != [str(lines["alpha_warning"])]:
		return _fail_clean(tag + "on a waking day the one at the door said %s" % str(said), [m])
	iv.set_encounter_rng_for_test(RandomNumberGenerator.new(), Callable(self, "_stub_species"), Callable(self, "_stub_move"))
	iv.switch_floor(1, d["down"], "S")
	if str(iv.get_dialogue_box().current_text()) != str(lines["alpha_stair_notice"]):
		return _fail_clean(tag + "no line on the stairs: '%s'" % str(iv.get_dialogue_box().current_text()), [m])
	iv.get_dialogue_box().close()
	if iv.is_current_floor_dark() or not bool(iv.get_lamp_lights().get("_tremble")):
		return _fail_clean(tag + "the lamps must stay on for good, and tremble while it is awake", [m])
	iv.get_player_walker().place_at(walk[0], "S", false)
	_walk_dir(iv.get_player_walker(), walk[1], int(walk[2]))
	var dex := 0
	for dv in (d["days"] as Array):
		if int((dv as Array)[0]) == int(d["awake"]):
			dex = int(pair_dex[int((dv as Array)[1])])
	var met := str(iv.get_dialogue_box().current_text()) if iv.get_dialogue_box().visible else ""
	if met != TextTokensRef.resolve(BattleTextRef.alpha_line("alpha_meet", dex, lines), ""):
		return _fail_clean(tag + "the meeting said '%s'" % met, [m])
	iv.get_dialogue_box().close()
	if not m.is_battle_handoff_active():
		return _fail_clean(tag + "no battle after the meeting", [m])
	var shown: Dictionary = m.get_active_battle_scene().call("get_submenus_state") as Dictionary
	if str(shown.get("background_id", "")) != str(d["background"]):
		return _fail_clean(tag + "the battle is in front of '%s'" % str(shown.get("background_id", "")), [m])
	var no_run: Dictionary = m.get_active_battle_engine().call("submit_player_choice", "run") as Dictionary
	if bool(no_run.get("ok", false)) or not (no_run.get("messages", []) as Array).has(TextTokensRef.resolve(BattleTextRef.alpha_line("alpha_no_run", dex, lines), "")):
		return _fail_clean(tag + "RUN said %s" % str(no_run.get("messages", [])), [m])
	_cleanup([m])
	return true

func run_test() -> bool:
	if LIVE_DENS.size() != AlphaDensRef.dens().size():
		return _fail_clean("(g) the game has %d dens, and this test plays %d" % [AlphaDensRef.dens().size(), LIVE_DENS.size()])
	for d in LIVE_DENS:
		if not _case_g_live_den(d):
			return false
	if not _case_a_schedule_pinned_and_bounds():
		return false
	if not _case_b_awake_and_sleeping_play():
		return false
	if not _case_c_ko_cooldown_and_caught_permanence():
		return false
	if not _case_d_checker_falsifiers_and_configs():
		return false
	if not _case_e_catch_rate_20000_throws():
		return false
	if not _case_f_f211_dark_tunnel_noon_meeting():
		return false
	print("[ALPHA DEN TEST OK] a_schedule=PASS b_awake_sleep=PASS c_outcomes=PASS d_checker=PASS e_catch_rate=PASS f_f211_dark=PASS g_live_dens=%d" % LIVE_DENS.size())
	return true
