extends Node2D

const ProfilePaths := preload("res://scripts/profile_paths.gd")
const ScreenshotConfig := preload("res://scripts/screenshot_config.gd")
const RomImporterRef := preload("res://rom/importer.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")
const Grid := preload("res://world/grid.gd")
const MapStore := preload("res://world/region_import/map_store.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const InteriorView := preload("res://world/interior/interior_view.gd")
const WorldClock := preload("res://world/world_clock.gd")
const PlayerWalker := preload("res://world/player_walker.gd")
const CaricatureWalkerGrid := preload("res://world/caricature/caricature_walker_grid.gd")

var _warm_map_view: Node = null

# Demo-only Item 74 --walk-bench & --walk-shot harness state (standing constraint 22)
var _wb_active: bool = false
var _wb_phase: String = ""
var _wb_mv: Node = null
var _wb_iv: InteriorView = null
var _wb_plan: Dictionary = {}
var _wb_step_idx: int = 0
var _wb_warmup_frames: int = 0
var _wb_zoom: float = 2.0
var _wb_walk_deltas: Array[float] = []
var _wb_seam_max_ms: float = 0.0
var _wb_seam_watch_frames: int = 0
var _wb_door_enter_max_ms: float = 0.0
var _wb_door_exit_max_ms: float = 0.0
var _wb_door_watch_frames: int = 0
var _wb_indoor_steps_north: int = 0
var _wb_indoor_returning: bool = false
var _wb_timeout_sec: float = 120.0
var _wb_elapsed_sec: float = 0.0

var _ws_active: bool = false
var _ws_mv: Node = null
var _ws_iv: InteriorView = null
var _ws_path: String = ""
var _ws_zoom: float = 2.0
var _ws_frames_left: int = 10
var _ws_timeout_sec: float = 120.0
var _ws_elapsed_sec: float = 0.0
var _tgv_active: bool = false
var _tgv_mv: Node = null
var _tgv_frame: int = 0
var _tgv_warmup: int = 6

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		for ch in get_children():
			if ch.has_method("persist_player_session"):
				ch.persist_player_session()
			if ch.has_method("get_world_clock"):
				var clk = ch.get_world_clock()
				if clk != null and clk.has_method("save_to_db"):
					clk.save_to_db()

static func compute_window_scale_for_rect(usable_rect: Rect2i) -> int:
	var kx := int(floor(float(usable_rect.size.x) / 960.0))
	var ky := int(floor(float(usable_rect.size.y - 48) / 640.0))
	return maxi(1, mini(kx, ky))

static func compute_centered_window_rect_for_scale(usable_rect: Rect2i, k: int) -> Rect2i:
	var scale_k := maxi(1, k)
	var w := 960 * scale_k
	var h := 640 * scale_k
	var px := usable_rect.position.x + int((usable_rect.size.x - w) / 2)
	var py := usable_rect.position.y + int((usable_rect.size.y - h) / 2)
	return Rect2i(px, py, w, h)

static func compute_centered_window_rect(usable_rect: Rect2i) -> Rect2i:
	return compute_centered_window_rect_for_scale(usable_rect, compute_window_scale_for_rect(usable_rect))

static func _parse_window_scale_arg(user_args: PackedStringArray) -> Dictionary:
	var present := false
	var raw := ""
	var i := 0
	while i < user_args.size():
		var a := String(user_args[i]).strip_edges()
		if a.begins_with("--window-scale="):
			present = true
			raw = a.trim_prefix("--window-scale=").strip_edges()
		elif a == "--window-scale":
			present = true
			if i + 1 < user_args.size():
				raw = String(user_args[i + 1]).strip_edges()
				i += 1
			else:
				raw = ""
		i += 1
	if not present:
		return {"present": false, "ok": true, "value": 0, "raw": ""}
	if raw.is_empty() or not raw.is_valid_int():
		return {"present": true, "ok": false, "value": -1, "raw": raw}
	var val := raw.to_int()
	if val < 0 or val > 8:
		return {"present": true, "ok": false, "value": -1, "raw": raw}
	return {"present": true, "ok": true, "value": val, "raw": raw}

## Pure startup window-sizing decision (Item 88 / F112).
## Returns:
##   -1  -> invalid --window-scale argument (caller prints error and quits with code 2)
##    0  -> leave window alone (headless, non-windowed mode, or custom engine --resolution)
##  1..8 -> integer scale factor k to resize window to 960k x 640k centered in usable rect
static func startup_window_scale(
	start_size: Vector2i,
	mode: int,
	headless: bool,
	usable: Rect2i,
	user_args: PackedStringArray
) -> int:
	var parsed := _parse_window_scale_arg(user_args)
	if not bool(parsed["ok"]):
		return -1
	if headless:
		return 0
	if mode != DisplayServer.WINDOW_MODE_WINDOWED:
		return 0
	if usable.size.x <= 0 or usable.size.y <= 0:
		return 0
	var max_k := compute_window_scale_for_rect(usable)
	var req_k := int(parsed["value"])
	if bool(parsed["present"]) and req_k > 0:
		return mini(req_k, max_k)
	# Default / --window-scale=0 (auto): only auto-size when starting at the project's 960x640 size
	if start_size != Vector2i(960, 640):
		return 0
	return max_k

func _apply_startup_integer_window_size(is_headless: bool, user_args: PackedStringArray) -> Dictionary:
	var eff_headless := is_headless or DisplayServer.get_name() == "headless"
	var start_size := Vector2i(960, 640) if eff_headless else DisplayServer.window_get_size()
	var mode := DisplayServer.WINDOW_MODE_WINDOWED if eff_headless else DisplayServer.window_get_mode()
	var usable := Rect2i()
	if not eff_headless:
		var scr := DisplayServer.window_get_current_screen()
		usable = DisplayServer.screen_get_usable_rect(scr)
	var k := startup_window_scale(start_size, mode, eff_headless, usable, user_args)
	if k < 0:
		printerr("[FAIL] --window-scale must be an integer 0..8")
		get_tree().quit(2)
		return {"ok": false, "start_size": start_size}
	if k > 0:
		var parsed := _parse_window_scale_arg(user_args)
		var req_k := int(parsed["value"])
		if bool(parsed["present"]) and req_k > 0 and k < req_k:
			print("NOTE: --window-scale=%d clamped to %d for usable screen %dx%d" % [req_k, k, usable.size.x, usable.size.y])
		var target := compute_centered_window_rect_for_scale(usable, k)
		DisplayServer.window_set_size(target.size)
		DisplayServer.window_set_position(target.position)
	return {"ok": true, "start_size": start_size}

static func decide_rom_boot_action(no_rom_flag: bool, is_demo: bool, is_screenshot: bool, cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, gba_env: String = "", bw_env: String = "", allow_test_user_dir: bool = false) -> Dictionary:
	if no_rom_flag and (is_demo or is_screenshot): return {"action": "bypass_no_rom", "reason": "no_rom_flag"}
	var check := RomImporterRef.validate_rom_import_cache(cache_dir)
	if bool(check.get("ok", false)): return {"action": "proceed_cached", "reason": "cache_complete"}
	var gba_t := gba_env.strip_edges(); var bw_t := bw_env.strip_edges()
	if not gba_t.is_empty() and not bw_t.is_empty():
		var gv := RomImporterRef.validate_gba_rom_file(gba_t, allow_test_user_dir)
		var bv := RomImporterRef.validate_bw_rom_file(bw_t, allow_test_user_dir)
		if bool(gv.get("ok", false)) and bool(bv.get("ok", false)):
			return {"action": "auto_import_env", "reason": str(check.get("reason", "")), "gba_valid": gv, "bw_valid": bv}
		return {"action": "show_rom_screen", "reason": str(check.get("reason", "")), "code": str(check.get("code", "incomplete")), "gba_valid": gv, "bw_valid": bv}
	return {"action": "show_rom_screen", "reason": str(check.get("reason", "")), "code": str(check.get("code", "missing"))}


func _ready() -> void:
	if get_meta("skip_ready_boot", false): return
	var user_args := OS.get_cmdline_user_args()
	var is_headless := DisplayServer.get_name() == "headless" or "--headless" in OS.get_cmdline_args()
	var win_res := _apply_startup_integer_window_size(is_headless, user_args)
	if not bool(win_res.get("ok", false)):
		return
	var start_size: Vector2i = win_res.get("start_size", Vector2i(960, 640))
	var s_cfg: Dictionary = ScreenshotConfig.parse_args(user_args, is_headless)
	if not s_cfg.get("ok", false):
		printerr(s_cfg.get("error", "Invalid arguments"))
		get_tree().quit(s_cfg.get("exit_code", 1))
		return

	# Item 88 (F112): --screenshot captures (not --walk-shot) keep their requested WxH window size
	if s_cfg.get("is_screenshot", false) and str(s_cfg.get("walk_shot", "")).is_empty():
		if start_size != Vector2i(960, 640):
			get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED

	var profile: Dictionary = ProfilePaths.resolve_from_cmdline()
	if not profile.get("ok", false):
		push_error("Failed to resolve profile paths: " + str(profile.get("error", "")))
		get_tree().quit(1)
		return

	var all_args := PackedStringArray()
	all_args.append_array(OS.get_cmdline_args())
	all_args.append_array(user_args)
	if not bool(profile.get("is_demo", false)) and ProfilePaths.is_test_invocation(all_args):
		printerr(ProfilePaths.ERR_TEST_ARGS_ON_REAL_SAVE)
		get_tree().quit(2)
		return

	# Decision 102 (Item 126): demo-only ROM setup screen preview (never opens DB)
	if s_cfg.get("is_screenshot", false) and str(s_cfg.get("screen", "")) == "rom_setup":
		if not bool(profile.get("is_demo", false)):
			printerr(ScreenshotConfig.ERR_ROM_SETUP_NEEDS_DEMO); get_tree().quit(2); return
		var rom_preview := open_rom_screen(AssetDB.DEFAULT_CACHE_DIR, RomImporterRef.ROM_SOURCES_CFG_PATH, false, {})
		if rom_preview == null: printerr("[FAIL] --screen=rom_setup failed"); get_tree().quit(1); return
		if rom_preview.has_method("apply_preview_state"): rom_preview.apply_preview_state(str(s_cfg.get("rom_stage", "empty")))
		if rom_preview.has_method("setup_screenshot"): rom_preview.setup_screenshot(str(s_cfg.get("screenshot_path", "")), int(s_cfg.get("frames", 10)))
		return

	# Decision 102 (Item 126): ROM gate runs before opening any database
	boot_session(profile, s_cfg, AssetDB.DEFAULT_CACHE_DIR, OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges(), OS.get_environment("TENTH_SPRING_ROM_BW").strip_edges(), RomImporterRef.ROM_SOURCES_CFG_PATH, false)


func boot_session(profile: Dictionary, s_cfg: Dictionary, cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, gba_env: String = "", bw_env: String = "", cfg_path: String = RomImporterRef.ROM_SOURCES_CFG_PATH, allow_test_user_dir: bool = false) -> String:
	var decision := decide_rom_boot_action(bool(s_cfg.get("no_rom", false)), bool(profile.get("is_demo", false)), bool(s_cfg.get("is_screenshot", false)), cache_dir, gba_env, bw_env, allow_test_user_dir)
	var action := str(decision.get("action", "show_rom_screen"))
	if action == "bypass_no_rom" or action == "proceed_cached":
		_finish_boot_after_rom_gate(profile, s_cfg); return action
	if action == "auto_import_env":
		if bool(s_cfg.get("is_screenshot", false)) or bool(s_cfg.get("is_walk_bench", false)) or DisplayServer.get_name() == "headless":
			var imp_res := RomImporterRef.import_all_roms(gba_env, bw_env, cache_dir, Callable(), allow_test_user_dir)
			if bool(imp_res.get("ok", false)):
				RomImporterRef.save_rom_sources(gba_env, bw_env, cfg_path)
				_finish_boot_after_rom_gate(profile, s_cfg); return "auto_import_env"
			decision["reason"] = "Automatic ROM import failed: %s" % str(imp_res.get("error", "Unknown error."))
			var err_scr := open_rom_screen(cache_dir, cfg_path, allow_test_user_dir, decision)
			if err_scr != null and err_scr.has_signal("import_completed"): err_scr.import_completed.connect(func(_r: Dictionary): _finish_boot_after_rom_gate(profile, s_cfg))
			return "show_rom_screen"
		var auto_scr := open_rom_screen(cache_dir, cfg_path, allow_test_user_dir, decision)
		if auto_scr != null:
			if auto_scr.has_signal("import_completed"): auto_scr.import_completed.connect(func(_r: Dictionary): _finish_boot_after_rom_gate(profile, s_cfg))
			if auto_scr.has_method("start_auto_import"): auto_scr.start_auto_import(gba_env, bw_env, cache_dir, cfg_path, allow_test_user_dir)
		return "auto_import_env"
	var rom_scr := open_rom_screen(cache_dir, cfg_path, allow_test_user_dir, decision)
	if rom_scr != null and rom_scr.has_signal("import_completed"): rom_scr.import_completed.connect(func(_r: Dictionary): _finish_boot_after_rom_gate(profile, s_cfg))
	return "show_rom_screen"


func _finish_boot_after_rom_gate(profile: Dictionary, s_cfg: Dictionary) -> void:
	DB.configure_paths(profile.db_path, profile.db_tmp_path)
	DB.init_db()
	RevealEngine.apply(DB)

	if bool(s_cfg.get("is_walk_bench", false)):
		_start_walk_bench(s_cfg)
		return

	if s_cfg.get("is_screenshot", false) and not str(s_cfg.get("walk_shot", "")).is_empty():
		_start_walk_shot(s_cfg)
		return

	if not s_cfg.get("is_screenshot", false) and str(s_cfg.get("walk_shot", "")) in ["tall_grass_walk_video", "tall_grass_play"]:
		_start_tall_grass_demo(s_cfg)
		return

	if s_cfg.get("is_screenshot", false):
		var req_screen := str(s_cfg.get("screen", "map"))
		if req_screen == "battle" or req_screen == "starter":
			if not bool(profile.get("is_demo", false)):
				printerr(ScreenshotConfig.ERR_BATTLE_NEEDS_DEMO if req_screen == "battle" else ScreenshotConfig.ERR_STARTER_NEEDS_DEMO)
				get_tree().quit(2)
				return
			var preview_node: Node = open_battle_demo(s_cfg.get("battle_cfg", {}) if s_cfg.get("battle_cfg") is Dictionary else {}, true, bool(s_cfg.get("no_rom", false))) if req_screen == "battle" else open_starter_pick_modal(true, bool(s_cfg.get("no_rom", false)))
			if preview_node == null:
				printerr("[FAIL] --screen=%s failed to open preview scene" % req_screen)
				get_tree().quit(1)
				return
			if preview_node.has_method("setup_screenshot"):
				preview_node.setup_screenshot(str(s_cfg.get("screenshot_path", "")), int(s_cfg.get("frames", 10)))
			return

		var interior_id := str(s_cfg.get("interior", ""))
		if not interior_id.is_empty():
			var use_fallback: bool = bool(s_cfg.get("interior_fallback", false)) or bool(s_cfg.get("no_rom", false))
			var iv := open_interior_view(interior_id, int(s_cfg.get("floor", 0)), use_fallback)
			if iv == null:
				printerr("[FAIL] failed to load interior %s" % interior_id)
				get_tree().quit(1)
				return
			iv.screenshot_timeout_sec = float(s_cfg.get("timeout", 120))
			iv.setup_screenshot(
				str(s_cfg.get("screenshot_path", "")),
				float(s_cfg.get("zoom", 1.0)),
				int(s_cfg.get("frames", 10)),
				str(s_cfg.get("interior_view", "whole"))
			)
			return

		if s_cfg.get("screen", "map") == "hub":
			var hub = open_home_hub()
			var sp_override := int(s_cfg.get("sprite_index", -1))
			if sp_override >= 0 and hub != null and hub.has_method("preview_character"):
				hub.preview_character(clampi(sp_override, 0, 1))
			if hub != null and hub.has_method("setup_screenshot"):
				hub.setup_screenshot(
					str(s_cfg.get("screenshot_path", "")),
					int(s_cfg.get("frames", 10))
				)
			return

		if s_cfg.get("screen", "map") == "town_map":
			var town_map = open_town_map()
			if town_map != null and town_map.has_method("setup_screenshot"):
				town_map.setup_screenshot(
					str(s_cfg.get("screenshot_path", "")),
					int(s_cfg.get("frames", 10))
				)
			return

		if s_cfg.get("screen", "map") == "board":
			var board_place_id := get_resume_place_id()
			if board_place_id.is_empty():
				var starter := DB.get_db_meta("starter_place", "")
				if Neighbourhoods.is_ready(starter):
					board_place_id = starter
				else:
					for de in DB.get_all_distort_entries():
						if de is Dictionary:
							var cand_pid := str((de as Dictionary).get("place_id", ""))
							if Neighbourhoods.is_ready(cand_pid):
								board_place_id = cand_pid
								break
			if board_place_id.is_empty():
				printerr("[FAIL] --screen=board found no ready caricature city in save")
				get_tree().quit(1)
				return
			var map_view_board = open_map_view()
			if map_view_board != null:
				if not map_view_board.load_place(board_place_id, true):
					get_tree().quit(1)
					return
				if map_view_board.has_method("open_board"):
					map_view_board.open_board()
				if map_view_board.has_method("setup_screenshot"):
					map_view_board.screenshot_timeout_sec = float(s_cfg.get("timeout", 120))
					map_view_board.setup_screenshot(
						str(s_cfg.get("screenshot_path", "")),
						float(s_cfg.get("zoom", 1.0)),
						int(s_cfg.get("frames", 10)),
						"waypost"
					)
			return

		if s_cfg.get("screen", "map") == "city":
			var city_place_id := get_resume_place_id()
			if city_place_id.is_empty():
				var starter_c := DB.get_db_meta("starter_place", "")
				if Neighbourhoods.is_ready(starter_c):
					city_place_id = starter_c
				else:
					for de_c in DB.get_all_distort_entries():
						if de_c is Dictionary:
							var cand_c := str((de_c as Dictionary).get("place_id", ""))
							if Neighbourhoods.is_ready(cand_c):
								city_place_id = cand_c
								break
			if city_place_id.is_empty():
				printerr("[FAIL] --screen=city found no ready caricature city in save")
				get_tree().quit(1)
				return
			var map_view_city = open_map_view()
			if map_view_city != null:
				if not map_view_city.load_place(city_place_id, false):
					get_tree().quit(1)
					return
				if map_view_city.has_method("setup_city_screenshot"):
					map_view_city.screenshot_timeout_sec = float(s_cfg.get("timeout", 120))
					map_view_city.setup_city_screenshot(
						str(s_cfg.get("screenshot_path", "")),
						int(s_cfg.get("frames", 10)),
						city_place_id
					)
			return

		var area_id := str(s_cfg.get("area", ""))
		var no_rom := bool(s_cfg.get("no_rom", false))
		var has_tile := bool(s_cfg.get("has_tile", false))
		var tile_pos: Vector2i = s_cfg.get("tile", Vector2i(-1, -1))
		if not area_id.is_empty():
			var area_dict: Dictionary = Neighbourhoods.area(area_id)
			var area_place_id := str(area_dict.get("place_id", ""))
			var force_res := NeighbourhoodProgress.demo_force_open(DB, area_id)
			if not bool(force_res.get("ok", false)):
				printerr("[FAIL] demo_force_open failed for %s: %s" % [area_id, str(force_res.get("error", ""))])
				get_tree().quit(1)
				return
			var map_view_area = open_map_view(no_rom, has_tile, tile_pos)
			if map_view_area != null:
				if map_view_area.has_method("force_caricature_area"):
					map_view_area.force_caricature_area(area_id)
				if not area_place_id.is_empty() and map_view_area.has_method("load_place"):
					if not map_view_area.load_place(area_place_id, false):
						get_tree().quit(1)
						return
				if map_view_area.has_method("setup_screenshot"):
					map_view_area.screenshot_timeout_sec = float(s_cfg.get("timeout", 120))
					map_view_area.setup_screenshot(
						str(s_cfg.get("screenshot_path", "")),
						float(s_cfg.get("zoom", 1.0)),
						int(s_cfg.get("frames", 10)),
						str(s_cfg.get("focus", "area"))
					)
			return

		var resume_place_id := get_resume_place_id()
		var map_view = open_map_view(no_rom)
		if map_view != null:
			if not resume_place_id.is_empty() and map_view.has_method("load_place"):
				map_view.load_place(resume_place_id, false)
			if map_view.has_method("setup_screenshot"):
				map_view.screenshot_timeout_sec = float(s_cfg.get("timeout", 120))
				map_view.setup_screenshot(
					str(s_cfg.get("screenshot_path", "")),
					float(s_cfg.get("zoom", 1.0)),
					int(s_cfg.get("frames", 10)),
					str(s_cfg.get("focus", "most_visited"))
				)
		return

	if bool(s_cfg.get("is_battle_demo", false)):
		if not bool(profile.get("is_demo", false)):
			printerr(ScreenshotConfig.ERR_BATTLE_FLAG_NEEDS_DEMO)
			get_tree().quit(2)
			return
		var b_cfg: Dictionary = s_cfg.get("battle_cfg", {}) if s_cfg.get("battle_cfg") is Dictionary else {}
		var no_rom_b := bool(s_cfg.get("no_rom", false))
		var open_demo_cb := func():
			var b_demo := open_battle_demo(b_cfg, false, no_rom_b)
			if b_demo == null:
				printerr("[FAIL] --battle-demo failed to open BattleScene")
				get_tree().quit(1)
				return
			if b_demo.has_signal("battle_finished"):
				b_demo.battle_finished.connect(func(_outcome: Dictionary): open_home_hub())
		if DisplayServer.get_name() != "headless" and str(b_cfg.get("stage", "")).strip_edges().is_empty():
			_open_battle_demo_from_hub_with_transition(b_cfg, open_demo_cb)
		else:
			open_demo_cb.call()
		return

	# Boot and resume (Decision 86 & Phase 4 §(j)):
	# - if last_place / player_session is active, resume at exact saved tile (or interior) with §5 banner;
	# - otherwise open the home hub.
	var resume_place_id := get_resume_place_id()
	if not resume_place_id.is_empty():
		var resumed_view := resume_from_session()
		if should_open_first_partner_pick_for_db(DB):
			_open_first_partner_overlay(resumed_view)
	else:
		var hub := open_home_hub()
		if should_open_first_partner_pick_for_db(DB):
			_open_first_partner_overlay(hub)
		elif hub != null and hub.has_signal("starter_chosen"):
			hub.starter_chosen.connect(func(_place_id: String):
				if should_open_first_partner_pick_for_db(DB):
					_open_first_partner_overlay(hub)
			)

func _resolve_place_name(place_id: String) -> String:
	for p_var in RevealEngine.load_places():
		if p_var is Dictionary and str((p_var as Dictionary).get("id", "")) == place_id:
			return str((p_var as Dictionary).get("name", place_id))
	return place_id

func distort_to_place(place_id: String, force_no_rom: bool = false, host_override: Node = null) -> Node:
	if not Neighbourhoods.is_ready(place_id):
		return open_map_view_for_place(place_id)
	var host: Node = host_override if host_override != null else self
	if DB.is_open():
		NeighbourhoodProgress.ensure_camp(DB, place_id)
		DB.set_db_meta("last_place", place_id)
	if host == self:
		clear_current_view()
	var map_view_scene = load("res://world/map_view.tscn")
	if map_view_scene == null:
		return null
	var map_view = map_view_scene.instantiate()
	if force_no_rom and map_view.has_method("set_force_no_rom"):
		map_view.set_force_no_rom(true)
	host.add_child(map_view)
	if not map_view.load_place(place_id, false):
		return null
	var city_dict: Dictionary = Neighbourhoods.city(place_id)
	var camp_dict: Dictionary = city_dict.get("camp", {}) if city_dict.get("camp") is Dictionary else {}
	var camp_id := str(camp_dict.get("id", ""))
	if map_view.has_method("enable_walk_mode"):
		map_view.enable_walk_mode(camp_id, Vector2i(-1, -1), "S")
	var pname := _resolve_place_name(place_id)
	if map_view.has_method("show_banner"):
		map_view.show_banner(map_view.format_arrival_banner(pname))
	return map_view

func _is_outdoor_resume_tile_standable(map_view: Node, area_id: String, local_tile: Vector2i) -> bool:
	if not map_view._caricature_compiled_by_area.has(area_id):
		return false
	var comp: Dictionary = map_view._caricature_compiled_by_area[area_id]
	var w: int = int(comp.get("w", 0))
	var h: int = int(comp.get("h", 0))
	if local_tile.x < 0 or local_tile.x >= w or local_tile.y < 0 or local_tile.y >= h:
		return false
	var wgrid: CaricatureWalkerGrid = map_view.get_walker_grid()
	if wgrid == null:
		return false
	var gpos := CaricatureWalkerGrid.local_to_global(comp, local_tile.x, local_tile.y)
	if wgrid.area_at_global(gpos.x, gpos.y) != area_id:
		return false
	for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var nbr: Vector2i = gpos + offset
		var ev: Dictionary = wgrid.evaluate_step(nbr.x, nbr.y, gpos - nbr)
		if str(ev.get("action", "")) == "step" and (ev.get("to", Vector2i(-999999, -999999)) as Vector2i) == gpos and str(ev.get("to_area", "")) == area_id:
			return true
	return false

func _validate_outdoor_resume_tile(map_view: Node, area_id: String, local_tile: Vector2i) -> Vector2i:
	if map_view.get_walker_grid() == null:
		map_view._rebuild_walker_grid()
	if _is_outdoor_resume_tile_standable(map_view, area_id, local_tile):
		return local_tile
	var comp: Dictionary = map_view._caricature_compiled_by_area[area_id]
	var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var visited: Dictionary = {local_tile: 0}
	var queue: Array[Vector2i] = [local_tile]
	var head := 0
	var found := Vector2i(-1, -1)
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var dist: int = int(visited[cur])
		if dist > 0 and _is_outdoor_resume_tile_standable(map_view, area_id, cur):
			found = cur
			break
		if dist >= 8:
			continue
		for d in dirs:
			var nxt: Vector2i = cur + d
			if not visited.has(nxt):
				visited[nxt] = dist + 1
				queue.append(nxt)
	if found.x < 0:
		found = comp.get("arrival", Vector2i(16, 16)) as Vector2i
	print("RESUME_FIXED area=%s (%d, %d) -> (%d, %d)" % [area_id, local_tile.x, local_tile.y, found.x, found.y])
	return found

func resume_from_session(force_no_rom: bool = false, host_override: Node = null) -> Node:
	var resume_place_id := get_resume_place_id()
	if resume_place_id.is_empty():
		return open_home_hub() if host_override == null else null
	if not Neighbourhoods.is_ready(resume_place_id):
		return open_map_view_for_place(resume_place_id)

	var host: Node = host_override if host_override != null else self
	var sess: Dictionary = DB.get_player_session() if (DB.is_open() and DB.has_method("get_player_session")) else {}
	if host == self:
		clear_current_view()
	var map_view_scene = load("res://world/map_view.tscn")
	if map_view_scene == null:
		return null
	var map_view = map_view_scene.instantiate()
	if force_no_rom and map_view.has_method("set_force_no_rom"):
		map_view.set_force_no_rom(true)
	host.add_child(map_view)
	if not map_view.load_place(resume_place_id, false):
		return null

	var pname := _resolve_place_name(resume_place_id)
	var sess_place := str(sess.get("place_id", ""))
	var sess_area := str(sess.get("area_id", ""))
	var interior_id := str(sess.get("interior_id", ""))
	var ret_area := str(sess.get("return_area_id", sess_area))
	var has_compiled_sess: bool = (sess_place == resume_place_id and not sess_area.is_empty() and bool(map_view._caricature_compiled_by_area.has(sess_area)))
	var closed_area := ""
	if has_compiled_sess:
		var sess_area_dict: Dictionary = Neighbourhoods.area(sess_area)
		if NeighbourhoodProgress.reveal_state(DB, sess_area_dict) < 1:
			closed_area = sess_area
		elif not interior_id.is_empty():
			var ret_area_dict: Dictionary = Neighbourhoods.area(ret_area)
			if NeighbourhoodProgress.reveal_state(DB, ret_area_dict) < 1:
				closed_area = ret_area
	var has_valid_sess: bool = has_compiled_sess and closed_area.is_empty()
	if has_valid_sess:
		var tx := int(sess.get("tile_x", -1))
		var ty := int(sess.get("tile_y", -1))
		var facing_str := str(sess.get("facing", "S"))
		var valid_tile := _validate_outdoor_resume_tile(map_view, sess_area, Vector2i(tx, ty))
		tx = valid_tile.x
		ty = valid_tile.y
		map_view.enable_walk_mode(sess_area, Vector2i(tx, ty), facing_str)
		if map_view.has_method("set_route_crossing_state"):
			map_view.set_route_crossing_state(
				str(sess.get("route_origin_area_id", "")),
				str(sess.get("active_route_id", "")),
				int(sess.get("route_time_accum_milli", 0)),
				int(sess.get("route_time_charged_min", 0))
			)
		if not interior_id.is_empty():
			var ifloor := int(sess.get("interior_floor", 0))
			var ipos := Vector2i(int(sess.get("interior_x", -1)), int(sess.get("interior_y", -1)))
			var ret_tile := Vector2i(int(sess.get("return_x", tx)), int(sess.get("return_y", ty)))
			if map_view._caricature_compiled_by_area.has(ret_area):
				ret_tile = _validate_outdoor_resume_tile(map_view, ret_area, ret_tile)
			var ret_info := {
				"place_id": resume_place_id,
				"return_area_id": ret_area,
				"return_x": ret_tile.x,
				"return_y": ret_tile.y,
			}
			var iv := enter_interior_from_map(map_view, interior_id, ret_info, ifloor, ipos, facing_str, host)
			if iv != null:
				return iv
		map_view.show_banner(map_view.format_resume_banner(resume_place_id, sess_area, pname))
	else:
		var city_dict: Dictionary = Neighbourhoods.city(resume_place_id)
		var camp_dict: Dictionary = city_dict.get("camp", {}) if city_dict.get("camp") is Dictionary else {}
		var camp_id := str(camp_dict.get("id", ""))
		if not closed_area.is_empty():
			print("RESUME_FIXED area=%s not open -> %s" % [closed_area, camp_id])
		map_view.enable_walk_mode(camp_id, Vector2i(-1, -1), "S")
		map_view.show_banner(map_view.format_arrival_banner(pname))
	return map_view

func get_resume_place_id(custom_stores: Dictionary = {}) -> String:
	if not DB.is_open():
		return ""
	var last_place: String = DB.get_db_meta("last_place", "")
	if last_place.is_empty():
		return ""
	if Neighbourhoods.is_ready(last_place):
		return last_place
	var stores: Dictionary = custom_stores
	if stores.is_empty():
		stores = RevealEngine.load_installed_stores()
	if stores.has(last_place):
		return last_place
	return ""

var _battle_audio: Node = null

func _ensure_main_battle_audio(cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, no_rom: bool = false) -> Node:
	if _battle_audio == null or not is_instance_valid(_battle_audio):
		var ba_scr := load("res://ui/battle_audio.gd") as GDScript
		if ba_scr != null:
			_battle_audio = ba_scr.new() as Node
			_battle_audio.name = "BattleAudio"
			add_child(_battle_audio)
	if _battle_audio != null and is_instance_valid(_battle_audio):
		_battle_audio.call("set_cache", cache_dir, no_rom)
	return _battle_audio

func clear_current_view(keep_battle_audio: bool = false) -> void:
	_warm_map_view = null
	if not keep_battle_audio and _battle_audio != null and is_instance_valid(_battle_audio):
		_battle_audio.call("stop_all")
	for child in get_children():
		if child is CanvasLayer:
			child.queue_free()
		elif child.name.begins_with("MapViewer") or child.name.begins_with("HomeHub") or child.name.begins_with("TownMap") or child.name.begins_with("InteriorView") or child.name.begins_with("BattleScene") or child.name.begins_with("BattleTransition") or child.name.begins_with("StarterPickModal") or child.name.begins_with("RomScreen"):
			child.queue_free()

func open_rom_screen(cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, cfg_path: String = RomImporterRef.ROM_SOURCES_CFG_PATH, allow_test_user_dir: bool = false, gate_info: Dictionary = {}) -> Node:
	if not ResourceLoader.exists("res://scenes/rom_screen.tscn"): return null
	clear_current_view()
	var rom_res := load("res://scenes/rom_screen.tscn")
	if rom_res == null: return null
	var scr = rom_res.instantiate()
	add_child(scr)
	if scr.has_method("open_gate"): scr.open_gate(cache_dir, cfg_path, allow_test_user_dir, gate_info)
	return scr

func enter_interior_from_map(map_view: Node, interior_id: String, return_info: Dictionary, floor_index: int = 0, spawn_tile: Vector2i = Vector2i(-1, -1), facing_str: String = "N", host_override: Node = null) -> InteriorView:
	if map_view == null or interior_id.is_empty():
		return null
	var host: Node = host_override if host_override != null else (map_view.get_parent() if map_view.get_parent() != null else self)
	_warm_map_view = map_view
	map_view.visible = false
	if map_view.has_method("set_overlays_visible"):
		map_view.set_overlays_visible(false)
	map_view.process_mode = Node.PROCESS_MODE_DISABLED

	var iv := InteriorView.new()
	iv.name = "InteriorView"
	host.add_child(iv)
	var use_fallback := bool(map_view._force_no_rom) if ("_force_no_rom" in map_view) else false
	if not iv.load_interior(interior_id, floor_index, AssetDB.DEFAULT_CACHE_DIR, use_fallback):
		if iv.get_parent() != null:
			iv.get_parent().remove_child(iv)
		iv.queue_free()
		map_view.visible = true
		if map_view.has_method("set_overlays_visible"):
			map_view.set_overlays_visible(true)
		map_view.process_mode = Node.PROCESS_MODE_INHERIT
		_warm_map_view = null
		return null
	var clk = map_view.get_world_clock() if map_view.has_method("get_world_clock") else null
	iv.enable_walking(spawn_tile, facing_str, return_info, clk, DB)
	iv.exit_requested.connect(func(ret_dict: Dictionary): exit_interior_to_map(iv, ret_dict))
	return iv

func exit_interior_to_map(iv: InteriorView, return_info: Dictionary) -> Node:
	if iv != null and is_instance_valid(iv):
		if iv.get_parent() != null:
			iv.get_parent().remove_child(iv)
		iv.queue_free()
	var mv := _warm_map_view
	_warm_map_view = null
	if mv != null and is_instance_valid(mv):
		if mv.has_method("resume_from_interior"):
			mv.resume_from_interior(return_info)
		else:
			mv.visible = true
			mv.process_mode = Node.PROCESS_MODE_INHERIT
	return mv

func open_interior_view(interior_id: String, floor_index: int = 0, force_fallback: bool = false) -> InteriorView:
	clear_current_view()
	var iv := InteriorView.new()
	iv.name = "InteriorView"
	add_child(iv)
	if not iv.load_interior(interior_id, floor_index, AssetDB.DEFAULT_CACHE_DIR, force_fallback):
		iv.queue_free()
		return null
	return iv

func open_map_view(force_no_rom: bool = false, has_tile: bool = false, tile_pos: Vector2i = Vector2i(-1, -1)) -> Node:
	clear_current_view()
	var map_view_scene = load("res://world/map_view.tscn")
	if map_view_scene != null:
		var map_view = map_view_scene.instantiate()
		if map_view.has_method("set_screenshot_options"):
			map_view.set_screenshot_options(force_no_rom, has_tile, tile_pos)
		add_child(map_view)
		return map_view
	return null

func open_map_view_for_place(place_id: String) -> Node:
	if DB.is_open() and not place_id.is_empty():
		DB.set_db_meta("last_place", place_id)
	clear_current_view()
	var map_view_scene = load("res://world/map_view.tscn")
	if map_view_scene != null:
		var map_view = map_view_scene.instantiate()
		add_child(map_view)
		if map_view.has_method("load_place"):
			map_view.load_place(place_id)
		return map_view
	return null

func open_home_hub() -> Node:
	clear_current_view()
	var hub_scene = load("res://scenes/home_hub.tscn")
	if hub_scene != null:
		var hub = hub_scene.instantiate()
		add_child(hub)
		if hub.has_method("_sync_to_viewport"):
			hub._sync_to_viewport()
		return hub
	return null

func open_town_map() -> Node:
	clear_current_view()
	var town_map_scene = load("res://scenes/town_map.tscn")
	if town_map_scene != null:
		var tm = town_map_scene.instantiate()
		tm.size = get_viewport_rect().size
		add_child(tm)
		return tm
	return null

func should_open_first_partner_pick_for_db(db_obj: Object = null) -> bool:
	var target_db: Object = db_obj if db_obj != null else DB
	if target_db == null or not bool(target_db.call("is_open")):
		return false
	# Wait for the starter-city choice ("Where is home?") to finish first on fresh saves.
	var starter_place := str(target_db.call("get_db_meta", "starter_place", "")).strip_edges()
	var last_place := str(target_db.call("get_db_meta", "last_place", "")).strip_edges()
	if starter_place.is_empty() and last_place.is_empty():
		return false
	if ResourceLoader.exists("res://scenes/starter_pick_modal.gd"):
		var modal_script := load("res://scenes/starter_pick_modal.gd")
		if modal_script != null and modal_script.has_method("should_show_starter_pick"):
			return bool(modal_script.call("should_show_starter_pick", target_db))
	var party: Array = target_db.call("get_party") as Array
	var settings: Dictionary = target_db.call("get_battle_settings") as Dictionary
	return party.is_empty() and int(settings.get("starter_chosen", 0)) == 0

func open_battle_demo(demo_cfg: Dictionary = {}, read_only_preview: bool = false, force_no_rom: bool = false) -> Node:
	clear_current_view(true)
	var battle_res = load("res://scenes/battle_scene.tscn")
	if battle_res == null:
		return null
	var bs = battle_res.instantiate()
	add_child(bs)
	var ba := _ensure_main_battle_audio(AssetDB.DEFAULT_CACHE_DIR, force_no_rom)
	if ba != null and bs.has_method("set_battle_audio"):
		bs.set_battle_audio(ba)
	if bs.has_method("start_demo_battle"):
		bs.start_demo_battle(DB, demo_cfg, read_only_preview, force_no_rom)
	return bs


func start_battle_with_transition(capture_img: Image, on_ready_cb: Callable, trans_opts: Dictionary = {}) -> Node:
	if not ResourceLoader.exists("res://scenes/battle_transition.tscn"):
		if on_ready_cb.is_valid(): on_ready_cb.call()
		return null
	var packed := load("res://scenes/battle_transition.tscn") as PackedScene
	var tr: Control = packed.instantiate() as Control
	var layer := CanvasLayer.new(); layer.name = "BattleTransitionLayer"; layer.layer = 60
	add_child(layer); layer.add_child(tr)
	var ba := _ensure_main_battle_audio(str(trans_opts.get("cache_dir", AssetDB.DEFAULT_CACHE_DIR)), bool(trans_opts.get("no_rom", false)))
	if ba != null:
		ba.call("attach_transition", tr)
	var cap_tex: ImageTexture = ImageTexture.create_from_image(capture_img) if (capture_img != null and not capture_img.is_empty()) else null
	var pat := str(trans_opts.get("pattern", ""))
	if pat.is_empty():
		var scr: GDScript = tr.get_script() as GDScript
		pat = str(scr.call("select_wild_transition", str(trans_opts.get("zone", "cemetery")), int(trans_opts.get("enemy_level", 5)), int(trans_opts.get("player_level", 5)), bool(trans_opts.get("is_water", false)), bool(trans_opts.get("is_cave", false)), bool(trans_opts.get("is_flash", false))))
	tr.transition_finished.connect(func():
		if is_instance_valid(layer): layer.queue_free()
		if on_ready_cb.is_valid(): on_ready_cb.call()
	, CONNECT_ONE_SHOT)
	tr.start_transition(cap_tex, pat)
	return tr


func _open_battle_demo_from_hub_with_transition(b_cfg: Dictionary, open_demo_cb: Callable) -> void:
	open_home_hub()
	var lead_lv := 5
	if DB.is_open():
		var p_arr: Array = DB.get_party()
		if not p_arr.is_empty() and p_arr[0] is Object: lead_lv = int((p_arr[0] as Object).get("level"))
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var vp_tex := get_viewport().get_texture()
	var cap: Image = vp_tex.get_image() if vp_tex != null else null
	start_battle_with_transition(cap, open_demo_cb, {
		"zone": str(b_cfg.get("zone", "cemetery")),
		"enemy_level": int(b_cfg.get("wild_level", 5)),
		"player_level": lead_lv,
	})

func open_starter_pick_modal(read_only_preview: bool = false, force_no_rom: bool = false) -> Node:
	if not ResourceLoader.exists("res://scenes/starter_pick_modal.tscn"):
		return null
	clear_current_view()
	var modal_res = load("res://scenes/starter_pick_modal.tscn")
	if modal_res == null:
		return null
	var modal = modal_res.instantiate()
	add_child(modal)
	if modal.has_method("open_for_db"):
		modal.open_for_db(null if read_only_preview else DB, read_only_preview, AssetDB.DEFAULT_CACHE_DIR, force_no_rom)
	return modal

func _open_first_partner_overlay(underlying_view: Node = null) -> Node:
	if not ResourceLoader.exists("res://scenes/starter_pick_modal.tscn"):
		return null
	var modal_res = load("res://scenes/starter_pick_modal.tscn")
	if modal_res == null:
		return null
	var layer := CanvasLayer.new()
	layer.name = "FirstPartnerOverlayLayer"
	layer.layer = 50
	add_child(layer)
	var modal = modal_res.instantiate()
	layer.add_child(modal)
	var prev_mode := Node.PROCESS_MODE_INHERIT
	if underlying_view != null and is_instance_valid(underlying_view):
		prev_mode = underlying_view.process_mode
		underlying_view.process_mode = Node.PROCESS_MODE_DISABLED
	if modal.has_signal("starter_picked"):
		modal.starter_picked.connect(func(_dex: int, _pkmn: RefCounted):
			if is_instance_valid(layer):
				layer.queue_free()
			if underlying_view != null and is_instance_valid(underlying_view):
				underlying_view.process_mode = prev_mode
		)
	if modal.has_method("open_for_db"):
		modal.open_for_db(DB, false, AssetDB.DEFAULT_CACHE_DIR, false)
	return modal

func _process(delta: float) -> void:
	if _wb_active:
		_tick_walk_bench(delta)
	elif _ws_active:
		_tick_walk_shot(delta)
	elif _tgv_active:
		_tick_tall_grass_video()

func _ensure_dc_demo_areas(areas: Array[String]) -> void:
	NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")
	for aid in areas:
		NeighbourhoodProgress.demo_force_open(DB, aid)

func _start_walk_bench(s_cfg: Dictionary) -> void:
	_wb_zoom = float(s_cfg.get("zoom", 2.0))
	_wb_timeout_sec = float(s_cfg.get("timeout", 120))
	_wb_elapsed_sec = 0.0
	var no_rom := bool(s_cfg.get("no_rom", false))
	var t_min := int(s_cfg.get("time_minutes", -1))
	if t_min < 0:
		t_min = 1380 # 23:00 night: stress-test both Option C fog AND night Flash shader
	_ensure_dc_demo_areas(["hood:washington-dc:dupont-circle", "hood:washington-dc:georgetown"])
	var mv = open_map_view(no_rom)
	if mv == null or not mv.load_place("city:washington-dc", false):
		printerr("[FAIL] --walk-bench could not load city:washington-dc")
		get_tree().quit(1)
		return
	mv.enable_walk_mode("hood:washington-dc:dupont-circle", Vector2i(-1, -1), "S")
	mv.set_walk_zoom(_wb_zoom)
	mv.set_time_of_day_override(float(t_min))
	var sp_idx := int(s_cfg.get("sprite_index", -1))
	var walker: PlayerWalker = mv.get_player_walker()
	if walker == null:
		printerr("[FAIL] --walk-bench missing PlayerWalker")
		get_tree().quit(1)
		return
	if sp_idx >= 0:
		walker.set_sprite_index(sp_idx)
	walker.live_input_enabled = false
	walker.set_process(false)

	_wb_plan = mv.find_walk_bench_plan("hood:washington-dc:dupont-circle", "route:washington-dc:q-street#1", 40, 40)
	if not bool(_wb_plan.get("ok", false)):
		printerr("[FAIL] --walk-bench could not build 40+seam+40+door plan: %s" % str(_wb_plan))
		get_tree().quit(1)
		return

	mv.place_player_in_area(str(_wb_plan["start_area"]), _wb_plan["start_local"] as Vector2i, "W", false)
	mv.refresh_time_of_day_and_hud()
	_wb_mv = mv
	_wb_step_idx = 0
	_wb_warmup_frames = 0
	_wb_walk_deltas.clear()
	_wb_seam_max_ms = 0.0
	_wb_seam_watch_frames = 0
	_wb_door_enter_max_ms = 0.0
	_wb_door_exit_max_ms = 0.0
	_wb_door_watch_frames = 0
	_wb_phase = "warmup"
	_wb_active = true

func _tick_walk_bench(delta: float) -> void:
	_wb_elapsed_sec += delta
	if _wb_elapsed_sec > _wb_timeout_sec:
		printerr("[FAIL] --walk-bench timed out in phase %s after %.1fs" % [_wb_phase, _wb_elapsed_sec])
		get_tree().quit(3)
		return
	var frame_ms := delta * 1000.0

	if _wb_phase == "warmup":
		if _wb_mv.pending_cell_count() > 0:
			return
		_wb_warmup_frames += 1
		if _wb_warmup_frames >= 20:
			var vp_px := get_viewport_rect().size
			var scr_scale := DisplayServer.screen_get_scale()
			var log_tile_px := 32.0 * _wb_zoom
			var phys_tile_px := log_tile_px * scr_scale
			var view_w := floori(vp_px.x / log_tile_px)
			var view_h := floori(vp_px.y / log_tile_px)
			print("VIEWPORT_PX: %dx%d" % [int(vp_px.x), int(vp_px.y)])
			print("CONTENT_SCALE_FACTOR: %.2f" % scr_scale)
			print("LOGICAL_TILE_PX: %.1f" % log_tile_px)
			print("PHYSICAL_TILE_PX: %.1f" % phys_tile_px)
			print("VIEW_TILES %dx%d" % [view_w, view_h])
			_wb_phase = "walk_route"
		return

	if _wb_phase == "walk_route":
		var walker: PlayerWalker = _wb_mv.get_player_walker()
		var steps_arr: Array = _wb_plan.get("step_dirs", [])
		var seam_idx := int(_wb_plan.get("seam_step_index", 40))
		_wb_walk_deltas.append(frame_ms)
		if _wb_seam_watch_frames > 0:
			_wb_seam_max_ms = maxf(_wb_seam_max_ms, frame_ms)
			_wb_seam_watch_frames -= 1
		if _wb_step_idx >= steps_arr.size():
			if _wb_seam_watch_frames <= 0:
				_wb_mv.place_player_in_area(str(_wb_plan["door_area"]), _wb_plan["door_step_local"] as Vector2i, "N", false)
				_wb_warmup_frames = 0
				_wb_phase = "door_prep"
			return
		var cur_dir: Vector2i = steps_arr[_wb_step_idx] as Vector2i
		var use_run: bool = (_wb_step_idx >= 20 and _wb_step_idx < seam_idx) or (_wb_step_idx >= seam_idx + 21)
		var prev_pos := walker.grid_pos
		if _wb_step_idx == seam_idx:
			_wb_seam_max_ms = maxf(_wb_seam_max_ms, frame_ms)
		var sim_t0 := Time.get_ticks_usec()
		walker.step_simulation(delta, cur_dir, use_run)
		var sim_ms := float(Time.get_ticks_usec() - sim_t0) / 1000.0
		if walker.grid_pos != prev_pos:
			if _wb_step_idx == seam_idx:
				_wb_seam_max_ms = maxf(_wb_seam_max_ms, maxf(frame_ms, sim_ms))
				_wb_seam_watch_frames = 3
			_wb_step_idx += 1
		return

	if _wb_phase == "door_prep":
		if _wb_mv.pending_cell_count() > 0:
			return
		_wb_warmup_frames += 1
		if _wb_warmup_frames >= 12:
			_wb_phase = "door_enter"
		return

	if _wb_phase == "door_enter":
		var walker: PlayerWalker = _wb_mv.get_player_walker()
		var t0 := Time.get_ticks_usec()
		walker.step_simulation(1.0 / 60.0, Vector2i(0, -1), false)
		var enter_cpu_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		_wb_door_enter_max_ms = maxf(_wb_door_enter_max_ms, maxf(frame_ms, enter_cpu_ms))
		_wb_iv = get_node_or_null("InteriorView") as InteriorView
		if _wb_iv == null:
			printerr("[FAIL] --walk-bench door step did not open InteriorView")
			get_tree().quit(1)
			return
		_wb_iv.set_walk_zoom(_wb_zoom)
		var iv_walker: PlayerWalker = _wb_iv.get_player_walker()
		if iv_walker != null:
			iv_walker.live_input_enabled = false
			iv_walker.set_process(false)
		_wb_door_watch_frames = 3
		_wb_indoor_steps_north = 0
		_wb_indoor_returning = false
		_wb_phase = "door_enter_watch"
		return

	if _wb_phase == "door_enter_watch":
		_wb_door_enter_max_ms = maxf(_wb_door_enter_max_ms, frame_ms)
		_wb_door_watch_frames -= 1
		if _wb_door_watch_frames <= 0:
			_wb_phase = "interior_walk"
		return

	if _wb_phase == "interior_walk":
		if _wb_iv == null or not is_instance_valid(_wb_iv):
			_wb_phase = "door_exit_watch"
			_wb_door_watch_frames = 3
			return
		var iv_walker: PlayerWalker = _wb_iv.get_player_walker()
		if not _wb_indoor_returning:
			if _wb_indoor_steps_north >= 2:
				_wb_indoor_returning = true
				return
			var prev_p := iv_walker.grid_pos
			iv_walker.step_simulation(delta, Vector2i(0, -1), false)
			if iv_walker.grid_pos != prev_p:
				_wb_indoor_steps_north += 1
			elif iv_walker.is_bumping():
				_wb_indoor_returning = true
		else:
			if _wb_indoor_steps_north <= 0:
				_wb_phase = "door_exit"
				return
			var prev_p2 := iv_walker.grid_pos
			iv_walker.step_simulation(delta, Vector2i(0, 1), false)
			if iv_walker.grid_pos != prev_p2:
				_wb_indoor_steps_north -= 1
		return

	if _wb_phase == "door_exit":
		if _wb_iv != null and is_instance_valid(_wb_iv):
			var iv_walker: PlayerWalker = _wb_iv.get_player_walker()
			iv_walker.place_at(iv_walker.grid_pos, "S")
			var t0 := Time.get_ticks_usec()
			iv_walker.step_simulation(1.0 / 60.0, Vector2i(0, 1), false)
			var exit_cpu_ms := float(Time.get_ticks_usec() - t0) / 1000.0
			_wb_door_exit_max_ms = maxf(_wb_door_exit_max_ms, maxf(frame_ms, exit_cpu_ms))
		_wb_iv = null
		_wb_door_watch_frames = 4
		_wb_phase = "door_exit_watch"
		return

	if _wb_phase == "door_exit_watch":
		_wb_door_exit_max_ms = maxf(_wb_door_exit_max_ms, frame_ms)
		_wb_door_watch_frames -= 1
		if _wb_door_watch_frames <= 0:
			_finish_walk_bench()
		return

func _finish_walk_bench() -> void:
	_wb_active = false
	var sorted := _wb_walk_deltas.duplicate()
	sorted.sort()
	var walk_p95 := 0.0
	if not sorted.is_empty():
		var idx := clampi(int(ceil(float(sorted.size()) * 0.95)) - 1, 0, sorted.size() - 1)
		walk_p95 = float(sorted[idx])
	var refresh_rate := DisplayServer.screen_get_refresh_rate()
	if refresh_rate <= 0.0:
		refresh_rate = 60.0
	var vsync_ms := 1000.0 / refresh_rate
	print("VSYNC_MS: %.2f" % vsync_ms)
	print("WALK_FRAME_P95_MS: %.2f" % walk_p95)
	print("SEAM_MAX_FRAME_MS: %.2f" % _wb_seam_max_ms)
	print("DOOR_ENTER_MAX_FRAME_MS: %.2f" % _wb_door_enter_max_ms)
	print("DOOR_EXIT_MAX_FRAME_MS: %.2f" % _wb_door_exit_max_ms)
	var eval: Dictionary = ScreenshotConfig.evaluate_walk_bench_budget(walk_p95, _wb_seam_max_ms, _wb_door_enter_max_ms, _wb_door_exit_max_ms)
	if bool(eval.get("ok", false)):
		print("WALK_BENCH_RESULT: PASS")
		get_tree().quit(0)
	else:
		print("WALK_BENCH_RESULT: FAIL %s" % ", ".join(PackedStringArray(eval.get("fails", []))))
		get_tree().quit(1)

func _start_walk_shot(s_cfg: Dictionary) -> void:
	var scenario := str(s_cfg.get("walk_shot", ""))
	_ws_path = str(s_cfg.get("screenshot_path", ""))
	_ws_zoom = float(s_cfg.get("zoom", 2.0))
	_ws_frames_left = maxi(4, int(s_cfg.get("frames", 10)))
	_ws_timeout_sec = float(s_cfg.get("timeout", 120))
	_ws_elapsed_sec = 0.0
	var no_rom := bool(s_cfg.get("no_rom", false))
	var t_min := int(s_cfg.get("time_minutes", -1))
	var sp_idx := int(s_cfg.get("sprite_index", -1))

	_ensure_dc_demo_areas(["hood:washington-dc:dupont-circle", "hood:washington-dc:georgetown", "hood:washington-dc:national-mall"])
	var mv = open_map_view(no_rom)
	var demo_tile_cache := OS.get_environment("TENTH_SPRING_DEMO_TILE_CACHE").strip_edges()
	if mv != null and demo_tile_cache.begins_with("user://test/") and mv.has_method("set_tile_cache_dir"):
		mv.set_tile_cache_dir(demo_tile_cache)
	if mv == null or not mv.load_place("city:washington-dc", false):
		printerr("[FAIL] --walk-shot could not load city:washington-dc")
		get_tree().quit(1)
		return

	var default_time := 720
	if scenario == "dusk":
		default_time = 1200
	elif scenario == "night":
		default_time = 1380
	if t_min < 0:
		t_min = default_time
	if sp_idx < 0:
		sp_idx = 1 if (scenario == "player_b_step" or scenario == "player_b_run") else 0

	mv.enable_walk_mode("camp:washington-dc", Vector2i(31, 26), "S")
	mv.set_walk_zoom(_ws_zoom)
	mv.get_world_clock().set_minutes(t_min)
	mv.get_world_clock().set_running(false)
	mv.set_time_of_day_override(float(t_min))
	var walker: PlayerWalker = mv.get_player_walker()
	walker.set_sprite_index(sp_idx)
	walker.live_input_enabled = false
	walker.set_process(false)

	_ws_mv = mv
	_ws_iv = null

	match scenario:
		"day", "dusk", "night":
			# 5 tiles east of Dupont Circle lamp [64, 73] so both 4.5-tile Flash circle & 3.5-tile lamp pool show at zoom 2 & 1
			mv.place_player_in_area("hood:washington-dc:dupont-circle", Vector2i(69, 74), "W", false)
		"seam_route":
			# Stepping west across Dupont Circle's W opening onto Q Street #1
			mv.place_player_in_area("hood:washington-dc:dupont-circle", Vector2i(0, 47), "W", false)
			walker.step_simulation(8.0 / 60.0, Vector2i(-1, 0), false)
		"house_interior":
			mv.place_player_in_area("hood:washington-dc:dupont-circle", Vector2i(40, 52), "N", false)
			var ret_info := {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:dupont-circle", "return_x": 40, "return_y": 52}
			var iv := enter_interior_from_map(mv, "dc:dc-brownstone-w", ret_info)
			if iv == null:
				printerr("[FAIL] --walk-shot=house_interior failed to open dc:dc-brownstone-w")
				get_tree().quit(1)
				return
			iv.set_walk_zoom(_ws_zoom)
			var iv_walker: PlayerWalker = iv.get_player_walker()
			iv_walker.set_sprite_index(sp_idx)
			iv_walker.live_input_enabled = false
			iv_walker.set_process(false)
			iv_walker.step_simulation(1.0 / 60.0, Vector2i(0, -1), false)
			iv_walker.step_simulation(15.0 / 60.0, Vector2i.ZERO, false)
			iv_walker.step_simulation(1.0 / 60.0, Vector2i(0, -1), false)
			iv_walker.step_simulation(15.0 / 60.0, Vector2i.ZERO, false)
			iv.set_walk_zoom(_ws_zoom)
			_ws_iv = iv
		"dialogue_sign":
			mv.place_player_in_area("route:washington-dc:q-street#1", Vector2i(155, 14), "N", false)
			mv.trigger_interact_for_walker()
		"dialogue_person":
			mv.place_player_in_area("camp:washington-dc", Vector2i(30, 26), "W", false)
			mv.trigger_interact_for_walker()
		"player_a_step", "player_b_step":
			mv.place_player_in_area("hood:washington-dc:dupont-circle", Vector2i(64, 75), "S", false)
			walker.step_simulation(1.0 / 60.0, Vector2i(0, 1), false)
			walker.step_simulation(3.0 / 60.0, Vector2i.ZERO, false)
		"player_a_run", "player_b_run":
			mv.place_player_in_area("hood:washington-dc:dupont-circle", Vector2i(64, 75), "S", false)
			walker.step_simulation(1.0 / 60.0, Vector2i(0, 1), true)
			walker.step_simulation(1.5 / 60.0, Vector2i.ZERO, true)
		"wall_bump":
			mv.place_player_in_area("hood:washington-dc:dupont-circle", Vector2i(41, 52), "N", false)
			walker.step_simulation(1.0 / 60.0, Vector2i(0, -1), false)
			walker.step_simulation(7.0 / 60.0, Vector2i.ZERO, false)
		"ledge_hop":
			mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(119, 23), "S", false)
			walker.step_simulation(1.0 / 60.0, Vector2i(0, 1), false)
			walker.step_simulation(11.0 / 60.0, Vector2i.ZERO, false)
		"landing_dust":
			mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(119, 23), "S", false)
			walker.step_simulation(1.0 / 60.0, Vector2i(0, 1), false)
			walker.step_simulation(31.0 / 60.0, Vector2i.ZERO, false)
			walker.step_simulation(8.0 / 60.0, Vector2i.ZERO, false)
		"tall_grass_outside":
			mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(105, 54), "E", false)
		"tall_grass_rustle":
			mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(105, 54), "E", false)
			walker.step_simulation(1.0 / 60.0, Vector2i(1, 0), false)
			walker.step_simulation(11.0 / 60.0, Vector2i.ZERO, false)
		"tall_grass_idle":
			mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(108, 54), "S", false)
		"tall_grass_park_spot2":
			mv.place_player_in_area("hood:washington-dc:dupont-circle", Vector2i(10, 53), "E", false)
			walker.step_simulation(16.0 / 60.0, Vector2i(1, 0), false)
			walker.step_simulation(12.0 / 60.0, Vector2i(1, 0), false)

	if _ws_iv == null and _ws_mv != null:
		if _ws_mv._camera != null and walker != null:
			_ws_mv._camera.position = walker.get_camera_target()
		_ws_mv.refresh_time_of_day_and_hud()
	_ws_active = true

func _tick_walk_shot(delta: float) -> void:
	_ws_elapsed_sec += delta
	if _ws_elapsed_sec > _ws_timeout_sec:
		printerr("[FAIL] --walk-shot timed out after %.1fs" % _ws_elapsed_sec)
		get_tree().quit(3)
		return
	if _ws_iv == null and _ws_mv != null:
		if _ws_mv.pending_cell_count() > 0:
			return
	_ws_frames_left -= 1
	if _ws_frames_left > 0:
		return
	_ws_active = false
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		printerr("[FAIL] --walk-shot viewport image empty")
		get_tree().quit(1)
		return
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var xform: Transform2D = get_viewport().get_screen_transform()
	var clear_col: Color = RenderingServer.get_default_clear_color()
	var out_img: Image = img
	if DisplayServer.get_name() != "headless" and win_sz.x > 0 and win_sz.y > 0 and (win_sz.x != img.get_width() or win_sz.y != img.get_height()):
		var sx := maxi(1, int(round(xform.x.x)))
		var sy := maxi(1, int(round(xform.y.y)))
		var scaled := img.duplicate() as Image
		if sx != 1 or sy != 1:
			scaled.resize(img.get_width() * sx, img.get_height() * sy, Image.INTERPOLATE_NEAREST)
		out_img = Image.create(win_sz.x, win_sz.y, false, scaled.get_format())
		out_img.fill(clear_col)
		var ox := int(round(xform.origin.x))
		var oy := int(round(xform.origin.y))
		out_img.blit_rect(scaled, Rect2i(0, 0, scaled.get_width(), scaled.get_height()), Vector2i(ox, oy))
	var out_dir := _ws_path.get_base_dir()
	if not out_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(out_dir)
	var err := out_img.save_png(_ws_path)
	if err != OK:
		printerr("[FAIL] --walk-shot save_png failed: %d" % err)
		get_tree().quit(1)
		return
	var vp_px := get_viewport_rect().size
	var tile_px := 32.0 * _ws_zoom
	print("WINDOW_PX %dx%d" % [win_sz.x, win_sz.y])
	print("VIEWPORT_PX %dx%d" % [int(vp_px.x), int(vp_px.y)])
	print("SCREEN_XFORM %s" % str(xform))
	print("CLEAR_COLOR %s" % str(clear_col))
	print("SCREENSHOT_SAVED %s" % _ws_path.get_file())
	print("VIEW_TILES %dx%d" % [floori(vp_px.x / tile_px), floori(vp_px.y / tile_px)])
	get_tree().quit(0)

func _start_tall_grass_demo(s_cfg: Dictionary) -> void:
	var scenario := str(s_cfg.get("walk_shot", ""))
	var no_rom := bool(s_cfg.get("no_rom", false))
	var t_min := int(s_cfg.get("time_minutes", -1))
	var sp_idx := int(s_cfg.get("sprite_index", 0))
	if t_min < 0:
		t_min = 720
	_ensure_dc_demo_areas(["hood:washington-dc:dupont-circle", "hood:washington-dc:georgetown", "hood:washington-dc:national-mall"])
	var mv = open_map_view(no_rom)
	var demo_tile_cache := OS.get_environment("TENTH_SPRING_DEMO_TILE_CACHE").strip_edges()
	if mv != null and demo_tile_cache.begins_with("user://test/") and mv.has_method("set_tile_cache_dir"):
		mv.set_tile_cache_dir(demo_tile_cache)
	if mv == null or not mv.load_place("city:washington-dc", false):
		printerr("[FAIL] --walk-shot=%s could not load city:washington-dc" % scenario)
		get_tree().quit(1)
		return
	mv.enable_walk_mode("hood:washington-dc:national-mall", Vector2i(104, 54), "E")
	mv.set_walk_zoom(2.0)
	mv.get_world_clock().set_minutes(t_min)
	mv.get_world_clock().set_running(false)
	mv.set_time_of_day_override(float(t_min))
	var walker: PlayerWalker = mv.get_player_walker()
	walker.set_sprite_index(clampi(sp_idx, 0, 1))
	if scenario == "tall_grass_play":
		mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(105, 54), "E", false)
		walker.live_input_enabled = true
		walker.set_process(true)
		mv.refresh_time_of_day_and_hud()
		return
	walker.live_input_enabled = false
	walker.set_process(false)
	mv.refresh_time_of_day_and_hud()
	_tgv_mv = mv
	_tgv_frame = 0
	_tgv_warmup = 6
	_tgv_active = true

func _tick_tall_grass_video() -> void:
	if _tgv_mv == null or not is_instance_valid(_tgv_mv):
		_tgv_active = false
		get_tree().quit(1)
		return
	if _tgv_mv.pending_cell_count() > 0:
		return
	if _tgv_warmup > 0:
		_tgv_warmup -= 1
		return
	var walker: PlayerWalker = _tgv_mv.get_player_walker()
	if walker == null:
		_tgv_active = false
		get_tree().quit(1)
		return
	var held := Vector2i.ZERO
	if _tgv_frame >= 30 and _tgv_frame < 110:
		held = Vector2i(1, 0)
	elif _tgv_frame >= 190 and _tgv_frame < 246:
		held = Vector2i(1, 0)
	walker.step_simulation(1.0 / 60.0, held, false)
	if _tgv_mv._camera != null:
		_tgv_mv._camera.position = walker.get_camera_target()
	_tgv_frame += 1
	if _tgv_frame >= 306:
		_tgv_active = false
		print("TALL_GRASS_VIDEO_DONE frames=%d final_pos=%s" % [_tgv_frame, str(walker.grid_pos)])
		get_tree().quit(0)
