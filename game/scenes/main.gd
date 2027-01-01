extends Node2D

const ProfilePaths := preload("res://scripts/profile_paths.gd")
const ScreenshotConfig := preload("res://scripts/screenshot_config.gd")
const RomImporterRef := preload("res://rom/importer.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")
const Grid := preload("res://world/grid.gd")
const MapStore := preload("res://world/region_import/map_store.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const SpreadService := preload("res://world/spread_service.gd")
const InteriorView := preload("res://world/interior/interior_view.gd")
const WorldClock := preload("res://world/world_clock.gd")
const PlayerWalker := preload("res://world/player_walker.gd")
const CaricatureWalkerGrid := preload("res://world/caricature/caricature_walker_grid.gd")
const PcBoxService := preload("res://home/pc_box_service.gd")
const ExpeditionRecovery := preload("res://explore/expedition_recovery.gd")
const TravelItemsService := preload("res://explore/travel_items_service.gd")
const BattleTransitionRef := preload("res://scenes/battle_transition.gd")
const PokemonInstanceRef := preload("res://creatures/pokemon.gd")
const DistortionFieldsRef := preload("res://world/distortion_fields.gd")
const FieldBagService := preload("res://inventory/field_bag_service.gd")
const AlphaPatrolRef := preload("res://world/alpha_patrol.gd")
const AlphaDensRef := preload("res://world/alpha_dens.gd")
const BattleTextRef := preload("res://battle/battle_text.gd")
const WardensRef := preload("res://story/wardens.gd")
const EchoFinaleRef := preload("res://story/echo.gd")

signal walking_battle_completed(summary: Dictionary)

var _warm_map_view: Node = null
var _battle_handoff_active: bool = false; var _active_battle_overlay: CanvasLayer = null; var _active_battle_scene: Node = null
var _active_battle_engine: RefCounted = null; var _active_battle_ctx: Dictionary = {}; var _last_battle_summary: Dictionary = {}
var _active_post_battle_flow: Node = null; var _last_transition_pattern: String = ""
var _p6v_active: bool = false; var _p6v_mode: String = "walk"; var _p6v_mv: Node = null; var _p6v_stage: String = ""; var _p6v_frame: int = 0; var _p6v_hold: int = 0; var _p6v_snap_dir: String = ""
var _p6v_street_meta: Dictionary = {}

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
	if not bool(s_cfg.get("is_screenshot", false)):
		var clk_row: Dictionary = DB.get_world_clock()
		var boot_day: int = int(maxi(0, int(clk_row.get("game_epoch_minutes", WorldClock.DEFAULT_START_MINUTES))) / WorldClock.MINUTES_PER_DAY) + 1
		FieldBagService.backgrant_collected_pickups_if_needed(DB, AssetDB.DEFAULT_CACHE_DIR, boot_day)

	if bool(s_cfg.get("is_walk_bench", false)):
		_start_walk_bench(s_cfg)
		return

	if s_cfg.get("is_screenshot", false) and not str(s_cfg.get("walk_shot", "")).is_empty():
		_start_walk_shot(s_cfg)
		return

	if not s_cfg.get("is_screenshot", false) and str(s_cfg.get("walk_shot", "")) in ["tall_grass_walk_video", "tall_grass_play"]:
		_start_tall_grass_demo(s_cfg)
		return

	if not s_cfg.get("is_screenshot", false) and str(s_cfg.get("walk_shot", "")) in ["p6_walk_battle_video", "p6_street_pokemon_video", "p6_dexnav_video", "p6_pc_box_video", "p6_post_battle_video"]:
		var ws_kind := str(s_cfg.get("walk_shot", ""))
		if ws_kind == "p6_street_pokemon_video":
			_start_p6_street_pokemon_video(s_cfg)
		elif ws_kind == "p6_dexnav_video":
			_start_p6_dexnav_video(s_cfg)
		elif ws_kind == "p6_pc_box_video":
			_start_p6_pc_box_video(s_cfg)
		elif ws_kind == "p6_post_battle_video":
			_start_p6_post_battle_video(s_cfg)
		else:
			_start_p6_walk_battle_video(s_cfg)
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

		if req_screen in ScreenshotConfig.FIRST_SCREENS:
			_shoot_first_screen(req_screen, s_cfg)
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

	open_title_screen()

# --- The first screens (Decision 170): title → continue, or the opening, the walker, the home city, the first partner ---

const TitleScreenRef := preload("res://ui/title_screen.gd")
const OpeningScreenRef := preload("res://ui/opening_screen.gd")
const HomePickScreenRef := preload("res://ui/home_pick_screen.gd")
const JourneyService := preload("res://home/journey_service.gd")
const FIRST_NIGHT := "Something has wandered out of the fog and into your garden. It won't leave."

func open_title_screen(cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, force_no_rom: bool = false) -> Node:
	clear_current_view()
	MapMusic.on_home(JourneyService.tune_city(DB))
	var scr := TitleScreenRef.new()
	add_child(scr)
	scr.open_for_db(DB, cache_dir, force_no_rom)
	scr.set_battle_audio(_ensure_main_battle_audio(cache_dir, force_no_rom))
	scr.continue_chosen.connect(enter_game.bind(cache_dir, force_no_rom))
	scr.new_journey_chosen.connect(begin_journey.bind(cache_dir, force_no_rom))
	scr.quit_chosen.connect(func(): get_tree().quit())
	return scr

## A new journey's opening. Never for a save that has one: the title offers it CONTINUE only.
func begin_journey(cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, force_no_rom: bool = false) -> Node:
	if not JourneyService.needs_home(DB):
		return enter_game(cache_dir, force_no_rom)
	clear_current_view()
	var scr := OpeningScreenRef.new()
	add_child(scr)
	scr.open(cache_dir, force_no_rom, DB.get_player_sprite_index())
	scr.set_battle_audio(_ensure_main_battle_audio(cache_dir, force_no_rom))
	scr.finished.connect(func(idx: int, difficulty: String):
		DB.set_player_sprite_index(idx)
		DB.save_battle_settings({"difficulty": difficulty})
		open_home_pick(cache_dir, force_no_rom))
	return scr

func open_home_pick(cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, force_no_rom: bool = false) -> Node:
	clear_current_view()
	var scr := HomePickScreenRef.new()
	add_child(scr)
	scr.open(cache_dir, force_no_rom)
	scr.set_battle_audio(_ensure_main_battle_audio(cache_dir, force_no_rom))
	scr.home_chosen.connect(func(place_id: String):
		if JourneyService.choose_home(DB, place_id):
			enter_game(cache_dir, force_no_rom))
	return scr

## --screenshot --screen=title, opening or home_pick, demo only: the screen as a new player meets it, one picture, then out.
func _shoot_first_screen(which: String, s_cfg: Dictionary) -> void:
	var no_rom := bool(s_cfg.get("no_rom", false))
	if which == "title":
		open_title_screen(AssetDB.DEFAULT_CACHE_DIR, no_rom)
	elif which == "home_pick":
		open_home_pick(AssetDB.DEFAULT_CACHE_DIR, no_rom)
	else:
		clear_current_view()
		var scr := OpeningScreenRef.new()
		add_child(scr)
		scr.open(AssetDB.DEFAULT_CACHE_DIR, no_rom, DB.get_player_sprite_index())
	for _i in maxi(1, int(s_cfg.get("frames", 10))):
		await RenderingServer.frame_post_draw
	var path := str(s_cfg.get("screenshot_path", ""))
	if get_viewport().get_texture().get_image().save_png(path) != OK:
		printerr("[FAIL] Failed to save screenshot to %s" % path)
		get_tree().quit(1)
		return
	print("SCREENSHOT_SAVED %s" % path.get_file())
	get_tree().quit(0)

## Boot and resume (Decision 86 & Phase 4 §(j)): the last place at the exact saved tile, or the home; a save with no home city picks one first.
func enter_game(cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, force_no_rom: bool = false) -> Node:
	if not get_resume_place_id().is_empty():
		var resumed_view := resume_from_session(force_no_rom)
		if should_open_first_partner_pick_for_db(DB):
			_open_first_partner_overlay(resumed_view, force_no_rom)
		return resumed_view
	if JourneyService.needs_home(DB):
		return open_home_pick(cache_dir, force_no_rom)
	var hub := open_home_hub(cache_dir, force_no_rom)
	if should_open_first_partner_pick_for_db(DB):
		var talk: Control = hub.call("open_dialogue", [FIRST_NIGHT])
		talk.connect("closed", func(): _open_first_partner_overlay(hub, force_no_rom), CONNECT_ONE_SHOT)
	return hub

func _resolve_place_name(place_id: String) -> String:
	for p_var in RevealEngine.load_places():
		if p_var is Dictionary and str((p_var as Dictionary).get("id", "")) == place_id:
			return str((p_var as Dictionary).get("name", place_id))
	return place_id

func distort_to_place(place_id: String, force_no_rom: bool = false, host_override: Node = null) -> Node:
	if not Neighbourhoods.is_ready(place_id):
		printerr("[NOT BUILT YET] %s" % place_id)
		return null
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
	_connect_encounter_source(map_view, force_no_rom)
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
	_connect_encounter_source(map_view, force_no_rom)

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
				MapMusic.on_area(str(ret_info.get("place_id", "")), str(ret_info.get("return_area_id", "")), "warp")
				return iv
		map_view.show_banner(map_view.format_resume_banner(resume_place_id, sess_area, pname, TravelItemsService.has_bicycle(DB)))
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
	_battle_handoff_active = false; _active_battle_overlay = null; _active_battle_scene = null; _active_battle_engine = null; _active_post_battle_flow = null; _active_battle_ctx.clear()
	if not keep_battle_audio and _battle_audio != null and is_instance_valid(_battle_audio):
		_battle_audio.call("stop_all")
	for child in get_children():
		if child is CanvasLayer:
			child.queue_free()
		elif child.name.begins_with("MapViewer") or child.name.begins_with("HomeHub") or child.name.begins_with("TitleScreen") or child.name.begins_with("OpeningScreen") or child.name.begins_with("HomePickScreen") or child.name.begins_with("TownMap") or child.name.begins_with("InteriorView") or child.name.begins_with("BattleScene") or child.name.begins_with("BattleTransition") or child.name.begins_with("StarterPickModal") or child.name.begins_with("RomScreen"):
			child.queue_free()
			child.name = "Leaving"      # it stays until the frame ends, and the next screen of its kind needs its name to be cleared by

func open_rom_screen(cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, cfg_path: String = RomImporterRef.ROM_SOURCES_CFG_PATH, allow_test_user_dir: bool = false, gate_info: Dictionary = {}) -> Node:
	if not ResourceLoader.exists("res://scenes/rom_screen.tscn"): return null
	clear_current_view()
	MapMusic.stop_all()
	var rom_res := load("res://scenes/rom_screen.tscn")
	if rom_res == null: return null
	var scr = rom_res.instantiate()
	add_child(scr)
	if scr.has_method("open_gate"): scr.open_gate(cache_dir, cfg_path, allow_test_user_dir, gate_info)
	return scr

func enter_interior_from_map(map_view: Node, interior_id: String, return_info: Dictionary, floor_index: int = 0, spawn_tile: Vector2i = Vector2i(-1, -1), facing_str: String = "N", host_override: Node = null, floor_id: String = "") -> InteriorView:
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
	var target_fid := floor_id.strip_edges()
	if target_fid.is_empty():
		target_fid = str(return_info.get("interior_floor", "")).strip_edges()
	if not iv.load_interior(interior_id, floor_index, AssetDB.DEFAULT_CACHE_DIR, use_fallback, target_fid):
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
	_connect_encounter_source(iv, use_fallback)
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
	_connect_encounter_source(iv, force_fallback)
	return iv

func open_map_view(force_no_rom: bool = false, has_tile: bool = false, tile_pos: Vector2i = Vector2i(-1, -1)) -> Node:
	clear_current_view()
	var map_view_scene = load("res://world/map_view.tscn")
	if map_view_scene != null:
		var map_view = map_view_scene.instantiate()
		if map_view.has_method("set_screenshot_options"):
			map_view.set_screenshot_options(force_no_rom, has_tile, tile_pos)
		add_child(map_view)
		_connect_encounter_source(map_view, force_no_rom)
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
		_connect_encounter_source(map_view, false)
		if map_view.has_method("load_place"):
			map_view.load_place(place_id)
		return map_view
	return null

func open_home_hub(cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, force_no_rom: bool = false) -> Node:
	clear_current_view()
	if DB.is_open():
		SpreadService.catch_up(DB, int(Time.get_unix_time_from_system()))
	var starter := str(DB.get_db_meta("starter_place", "")) if DB.is_open() else ""
	MapMusic.on_home(starter)
	var hub_scene = load("res://scenes/home_hub.tscn")
	if hub_scene != null:
		var hub = hub_scene.instantiate()
		add_child(hub)
		if hub.has_method("set_battle_ui_cache"):
			hub.call("set_battle_ui_cache", cache_dir, force_no_rom)
		if hub.has_method("set_battle_audio"):
			hub.call("set_battle_audio", _ensure_main_battle_audio(cache_dir, force_no_rom))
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
		tm.call("set_battle_audio", _ensure_main_battle_audio())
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
	MapMusic.on_battle_start()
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
	MapMusic.on_battle_start()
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

func is_battle_handoff_active() -> bool: return _battle_handoff_active
func get_active_battle_scene() -> Node: return _active_battle_scene
func get_active_battle_engine() -> RefCounted: return _active_battle_engine
func get_active_post_battle_flow() -> Node: return _active_post_battle_flow
func get_last_battle_summary() -> Dictionary: return _last_battle_summary.duplicate(true)
func get_last_transition_pattern() -> String: return _last_transition_pattern

func _connect_encounter_source(view: Node, force_no_rom: bool = false) -> void:
	if view == null or not is_instance_valid(view): return
	if view.has_method("set_ui_audio") and is_inside_tree():
		view.call("set_ui_audio", _ensure_main_battle_audio(AssetDB.DEFAULT_CACHE_DIR, force_no_rom))
	if view.has_signal("wild_encounter_triggered"):
		var cb := Callable(self, "_on_source_wild_encounter_triggered").bind(view)
		if not view.is_connected("wild_encounter_triggered", cb):
			view.connect("wild_encounter_triggered", cb)
	if view.has_signal("trainer_battle_requested"):
		var tcb := Callable(self, "_on_source_trainer_battle_requested").bind(view)
		if not view.is_connected("trainer_battle_requested", tcb):
			view.connect("trainer_battle_requested", tcb)
	if view.has_signal("walk_area_changed"):
		var mcb := Callable(MapMusic, "on_area")
		if not view.is_connected("walk_area_changed", mcb):
			view.connect("walk_area_changed", mcb)

func _on_source_wild_encounter_triggered(payload: Dictionary, source_view: Node) -> void:
	if _wb_active or _tgv_active or _battle_handoff_active: return
	start_walking_wild_battle(source_view, payload)

func _on_source_trainer_battle_requested(payload: Dictionary, source_view: Node) -> void:
	if _wb_active or _tgv_active or _battle_handoff_active: return
	start_walking_trainer_battle(source_view, payload)

static func should_clear_street_pokemon(end_reason: String, winner: int, blacked_out: bool) -> bool:
	var r := end_reason.strip_edges().to_lower()
	if r == "caught":
		return true
	if blacked_out:
		return false
	return (r == "ko" or r == "win") and winner == 0

func start_walking_trainer_battle(source_view: Node, payload: Dictionary, host_override: Node = null) -> Dictionary:
	var p_copy: Dictionary = payload.duplicate(true)
	p_copy["is_trainer"] = true
	return start_walking_wild_battle(source_view, p_copy, host_override)

func start_walking_wild_battle(source_view: Node, payload: Dictionary, host_override: Node = null) -> Dictionary:
	if _battle_handoff_active: return {"ok": false, "reason": "battle_already_active"}
	if source_view == null or not is_instance_valid(source_view): return {"ok": false, "reason": "invalid_source_view"}
	if not DB.is_open(): return {"ok": false, "reason": "database_not_open"}
	var party: Array = DB.get_party()
	if party.is_empty():
		if should_open_first_partner_pick_for_db(DB) and not _ws_active:
			if get_node_or_null("FirstPartnerOverlayLayer") == null:
				_open_first_partner_overlay(source_view, bool(payload.get("no_rom", false)))
			return {"ok": false, "reason": "starter_required"}
		return {"ok": false, "reason": "empty_party"}
	if PcBoxService.count_able_in_party(party) <= 0:
		if source_view.has_method("open_dialogue"):
			source_view.call("open_dialogue", [ExpeditionRecovery.ZERO_ABLE_NOTICE])
		return {"ok": false, "reason": "zero_able_party"}
	var is_trainer := bool(payload.get("is_trainer", false))
	var wild_inst: Object = payload.get("wild_instance", null) as Object
	var enemy_insts: Array = payload.get("enemy_instances", []) as Array if payload.get("enemy_instances") is Array else []
	if is_trainer and enemy_insts.is_empty(): return {"ok": false, "reason": "missing_enemy_instances"}
	if not is_trainer and wild_inst == null: return {"ok": false, "reason": "missing_wild_instance"}

	_battle_handoff_active = true
	var is_interior := (source_view is InteriorView)
	var walker: PlayerWalker = source_view.get_player_walker() if source_view.has_method("get_player_walker") else null
	if walker != null:
		walker.input_enabled = false; walker.clear_movement_input_state(true)
	var clk = source_view.get_world_clock() if source_view.has_method("get_world_clock") else null
	var was_clk_running := bool(clk.is_running()) if (clk != null and clk.has_method("is_running")) else false
	var saved_clk_min := int(clk.game_epoch_minutes) if (clk != null and "game_epoch_minutes" in clk) else 0
	if clk != null and clk.has_method("set_running"):
		clk.set_running(false)
		if clk.has_method("save_to_db"): clk.save_to_db()
	if is_interior and source_view.has_method("persist_indoor_session"): source_view.call("persist_indoor_session")
	elif source_view.has_method("persist_player_session"): source_view.call("persist_player_session")
	if source_view.has_method("persist_repel_state"): source_view.call("persist_repel_state")
	var wild_dex := int(wild_inst.get("dex")) if wild_inst != null else (int((enemy_insts[0] as Object).get("dex")) if not enemy_insts.is_empty() else 0)
	if is_trainer:
		for ein_v in enemy_insts:
			if ein_v is Object:
				var edex := int((ein_v as Object).get("dex"))
				if edex >= 1 and edex <= 905: DB.mark_pokedex_seen(edex)
	elif wild_dex >= 1 and wild_dex <= 905:
		DB.mark_pokedex_seen(wild_dex)

	var host: Node = host_override if host_override != null else (self if is_inside_tree() else source_view.get_parent())
	var trans_opts: Dictionary = (payload.get("transition_opts", {}) as Dictionary).duplicate(true)
	var pat := str(trans_opts.get("pattern", ""))
	if pat.is_empty():
		var foe_lv := int(wild_inst.get("level")) if wild_inst != null else (int((enemy_insts[0] as Object).get("level")) if not enemy_insts.is_empty() else 10)
		pat = BattleTransitionRef.select_wild_transition(str(trans_opts.get("zone", "parkland")), int(trans_opts.get("enemy_level", foe_lv)), int(trans_opts.get("player_level", int((party[0] as Object).get("level")))), bool(trans_opts.get("is_water", false)), bool(trans_opts.get("is_cave", false)), bool(trans_opts.get("is_flash", false)))
	trans_opts["pattern"] = pat; _last_transition_pattern = pat
	source_view.process_mode = Node.PROCESS_MODE_DISABLED

	var roll_res_v: Variant = payload.get("roll_result", {})
	var is_from_dexnav := bool(payload.get("from_dexnav", false)) or (roll_res_v is Dictionary and bool((roll_res_v as Dictionary).get("from_dexnav", false)))
	var e_opts: Dictionary = (payload.get("engine_opts", {}) as Dictionary).duplicate(true)
	var battle_pid := str(payload.get("place_id", "")).strip_edges()
	if battle_pid.is_empty() and source_view != null and is_instance_valid(source_view):
		if source_view.has_method("get_place_id"):
			battle_pid = str(source_view.call("get_place_id")).strip_edges()
		elif "_active_place_id" in source_view:
			battle_pid = str(source_view._active_place_id).strip_edges()
	if battle_pid.is_empty():
		battle_pid = Neighbourhoods.place_id_from_area(str(payload.get("street_area_id", "")))
	if battle_pid.is_empty():
		var snap_p: Variant = payload.get("return_snapshot", {})
		if snap_p is Dictionary:
			battle_pid = Neighbourhoods.place_id_from_area(str((snap_p as Dictionary).get("area_id", "")))
	if battle_pid.is_empty():
		printerr("[PLACE MISSING] Main.start_walking_wild_battle: missing place_id")
	var commit_ctx: Dictionary = (payload.get("commit_ctx", {}) as Dictionary).duplicate(true)
	var battle_bg := str(payload.get("battle_background", e_opts.get("battle_background", ""))).strip_edges()
	if not battle_bg.is_empty() and not commit_ctx.has("battle_background"):
		commit_ctx["battle_background"] = battle_bg
	_active_battle_ctx = {
		"source_view": source_view, "host": host, "is_interior": is_interior,
		"place_id": battle_pid,
		"is_trainer": is_trainer, "quest_id": str(payload.get("quest_id", "")), "battle_id": str(payload.get("battle_id", "")),
		"warden_id": str(payload.get("warden_id", e_opts.get("warden_id", ""))),
		"warden_rematch": bool(payload.get("warden_rematch", e_opts.get("warden_rematch", false))),
		"warden_wave": int(payload.get("warden_wave", e_opts.get("warden_wave", 0))),
		"is_echo": bool(payload.get("is_echo", e_opts.get("is_echo", false))),
		"wild_dex": wild_dex, "wild_inst": wild_inst, "enemy_instances": enemy_insts, "engine_opts": e_opts,
		"commit_ctx": commit_ctx,
		"battle_background": battle_bg,
		"is_alpha_patrol": bool(payload.get("is_alpha_patrol", false)),
		"alpha_den_id": str(payload.get("alpha_den_id", "")),
		"alpha_dex": int(payload.get("alpha_dex", 0)),
		"alpha_lines": (payload.get("alpha_lines", e_opts.get("alpha_lines", {})) as Dictionary).duplicate() if payload.get("alpha_lines", e_opts.get("alpha_lines", null)) is Dictionary else {},
		"deferred_repel_expiry": (payload.get("deferred_repel_expiry", {}) as Dictionary).duplicate(true),
		"return_snapshot": (payload.get("return_snapshot", {}) as Dictionary).duplicate(true),
		"street_key": str(payload.get("street_key", "")),
		"street_area_id": str(payload.get("street_area_id", "")),
		"street_local_tile": payload.get("street_local_tile", Vector2i(-1, -1)),
		"from_dexnav": is_from_dexnav,
		"species_lookup": payload.get("species_lookup", Callable()),
		"move_lookup": payload.get("move_lookup", Callable()),
		"cache_dir": str(e_opts.get("cache_dir", AssetDB.DEFAULT_CACHE_DIR)),
		"no_rom": bool(payload.get("no_rom", false)),
		"clock": clk, "was_clk_running": was_clk_running, "saved_clk_min": saved_clk_min,
		"transition_pattern": pat,
		"saved_tile": walker.grid_pos if walker != null else Vector2i.ZERO,
		"saved_facing": walker.facing if walker != null else "S",
	}
	if bool(payload.get("skip_transition", false)) or DisplayServer.get_name() == "headless" or _ws_active:
		MapMusic.on_battle_start()
		return _mount_wild_battle_overlay()
	var vp := host.get_viewport() if (host != null and host.is_inside_tree()) else get_viewport()
	var cap: Image = vp.get_texture().get_image() if (vp != null and vp.get_texture() != null) else null
	start_battle_with_transition(cap, Callable(self, "_mount_wild_battle_overlay"), trans_opts)
	return {"ok": true, "transition_started": true, "pattern": pat}

func _mount_wild_battle_overlay() -> Dictionary:
	var ctx := _active_battle_ctx
	var source_view: Node = ctx.get("source_view", null) as Node
	var host: Node = ctx.get("host", self) as Node
	if host == null or not is_instance_valid(host):
		_abort_battle_handoff("invalid_host"); return {"ok": false, "reason": "invalid_host"}
	var c_dir := str(ctx.get("cache_dir", AssetDB.DEFAULT_CACHE_DIR))
	var no_rom := bool(ctx.get("no_rom", false))
	var eng_scr := load("res://battle/battle_engine.gd") as GDScript
	var bs_packed := load("res://scenes/battle_scene.tscn") as PackedScene
	if eng_scr == null or bs_packed == null:
		_abort_battle_handoff("missing_battle_scene"); return {"ok": false, "reason": "missing_battle_scene"}
	var eng: RefCounted = eng_scr.new(null, c_dir, ctx.get("species_lookup", Callable()), ctx.get("move_lookup", Callable()))
	# F136: never inject a constant seed in live play; only explicit test seeds pass through engine_opts.
	var start_res: Dictionary = eng.call("start_trainer_battle_from_db", DB, ctx["enemy_instances"], (ctx.get("engine_opts", {}) as Dictionary).duplicate(true)) as Dictionary if bool(ctx.get("is_trainer", false)) else eng.call("start_wild_battle_from_db", DB, ctx["wild_inst"], (ctx.get("engine_opts", {}) as Dictionary).duplicate(true)) as Dictionary
	if not bool(start_res.get("ok", false)):
		_abort_battle_handoff(str(start_res.get("error", "start_wild_failed"))); return start_res
	if source_view != null and is_instance_valid(source_view) and source_view.has_method("set_overlays_visible"):
		source_view.call("set_overlays_visible", false)
	var layer := CanvasLayer.new(); layer.name = "BattleOverlayLayer"; layer.layer = 55
	host.add_child(layer)
	var bs: Control = bs_packed.instantiate() as Control
	layer.add_child(bs)
	if is_inside_tree():
		var ba := _ensure_main_battle_audio(c_dir, no_rom)
		if ba != null and bs.has_method("set_battle_audio"): bs.call("set_battle_audio", ba)
	_active_battle_overlay = layer; _active_battle_scene = bs; _active_battle_engine = eng
	bs.battle_finished.connect(_on_walking_battle_finished, CONNECT_ONE_SHOT)
	bs.call("start_with_engine", eng, DB, false, no_rom, ctx.get("commit_ctx", {}) as Dictionary)
	return {"ok": true, "seed": int(start_res.get("seed", 0)), "pattern": str(ctx.get("transition_pattern", "")), "engine": eng, "battle_scene": bs}

func _abort_battle_handoff(reason: String) -> void:
	var ctx := _active_battle_ctx.duplicate(false); _active_battle_ctx.clear(); _battle_handoff_active = false
	if _active_battle_overlay != null and is_instance_valid(_active_battle_overlay):
		if _active_battle_overlay.get_parent() != null: _active_battle_overlay.get_parent().remove_child(_active_battle_overlay)
		_active_battle_overlay.queue_free()
	_active_battle_overlay = null; _active_battle_scene = null; _active_battle_engine = null
	var sv: Node = ctx.get("source_view", null) as Node
	if sv != null and is_instance_valid(sv):
		sv.visible = true
		if sv.has_method("set_overlays_visible"): sv.call("set_overlays_visible", true)
		sv.process_mode = Node.PROCESS_MODE_INHERIT
		if sv.has_method("_sync_modal_input_lock"): sv.call("_sync_modal_input_lock")
	var clk = ctx.get("clock", null)
	if clk != null and clk.has_method("set_running"): clk.set_running(bool(ctx.get("was_clk_running", false)))
	push_warning("Walking wild battle aborted: %s" % reason)

func _build_blackout_context(ctx: Dictionary, source_view: Node, is_interior: bool, place_id: String, clk) -> Dictionary:
	var snap: Dictionary = ctx.get("return_snapshot", {}) as Dictionary if ctx.get("return_snapshot") is Dictionary else {}
	var area_id := str(snap.get("area_id", "")).strip_edges()
	var interior_id := str(snap.get("interior_id", "")).strip_edges()
	var floor_id := str(snap.get("floor_id", "")).strip_edges()
	var local_tile: Vector2i = snap.get("local_tile", Vector2i(-1, -1)) if snap.get("local_tile") is Vector2i else Vector2i(-1, -1)
	if is_interior and source_view != null and is_instance_valid(source_view):
		if interior_id.is_empty() and source_view.has_method("get_interior_id"): interior_id = str(source_view.call("get_interior_id")).strip_edges()
		if floor_id.is_empty() and source_view.has_method("get_current_floor_id"): floor_id = str(source_view.call("get_current_floor_id")).strip_edges()
		if area_id.is_empty() and "_compiled" in source_view and source_view._compiled is Dictionary: area_id = str((source_view._compiled as Dictionary).get("area_id", "")).strip_edges()
		if area_id.is_empty() and "_return_info" in source_view and source_view._return_info is Dictionary: area_id = str((source_view._return_info as Dictionary).get("return_area_id", "")).strip_edges()
		if local_tile.x < 0 or local_tile.y < 0: local_tile = ctx.get("saved_tile", Vector2i.ZERO) as Vector2i if ctx.get("saved_tile") is Vector2i else Vector2i.ZERO
	elif not is_interior and source_view != null and is_instance_valid(source_view):
		if area_id.is_empty() and source_view.has_method("get_current_walk_area_id"): area_id = str(source_view.call("get_current_walk_area_id")).strip_edges()
		if (local_tile.x < 0 or local_tile.y < 0) and not area_id.is_empty():
			var g_tile: Vector2i = ctx.get("saved_tile", Vector2i.ZERO) as Vector2i if ctx.get("saved_tile") is Vector2i else Vector2i.ZERO
			local_tile = CaricatureWalkerGrid.global_to_local((source_view._caricature_compiled_by_area as Dictionary)[area_id] as Dictionary, g_tile.x, g_tile.y) if ("_caricature_compiled_by_area" in source_view and (source_view._caricature_compiled_by_area as Dictionary).has(area_id)) else g_tile
	if area_id.is_empty():
		var pid_b := place_id.strip_edges()
		if pid_b.is_empty() and source_view != null and is_instance_valid(source_view):
			if source_view.has_method("get_place_id"):
				pid_b = str(source_view.call("get_place_id")).strip_edges()
			elif "_active_place_id" in source_view:
				pid_b = str(source_view._active_place_id).strip_edges()
		if not pid_b.is_empty():
			area_id = Neighbourhoods.camp_area_id(pid_b)
		if area_id.is_empty():
			printerr("[PLACE MISSING] Main._build_blackout_context: cannot resolve area_id for place_id='%s'" % place_id)
	if local_tile.x < 0 or local_tile.y < 0: local_tile = Vector2i.ZERO
	var game_day := int(clk.day_number()) if (clk != null and clk.has_method("day_number")) else 1
	if clk == null or not clk.has_method("day_number"):
		var tmp_clk := WorldClock.new(); tmp_clk.load_from_db(DB); game_day = tmp_clk.day_number()
	return {"place_id": place_id, "area_id": area_id, "interior_id": interior_id, "floor_id": floor_id, "tile_x": local_tile.x, "tile_y": local_tile.y, "game_day": game_day}

func _on_walking_battle_finished(outcome: Dictionary) -> void:
	var ctx := _active_battle_ctx.duplicate(false); var eng := _active_battle_engine
	var last_out: Dictionary = {}; var battle_seed := 0
	if eng != null and eng.has_method("get_ui_snapshot"):
		var snap: Dictionary = eng.call("get_ui_snapshot") as Dictionary
		last_out = snap.get("last_outcome", {}) as Dictionary if snap.get("last_outcome") is Dictionary else {}
		battle_seed = int(snap.get("seed", 0))
	if _battle_audio != null and is_instance_valid(_battle_audio): _battle_audio.call("stop_bgm")
	if _active_battle_overlay != null and is_instance_valid(_active_battle_overlay):
		if _active_battle_overlay.get_parent() != null: _active_battle_overlay.get_parent().remove_child(_active_battle_overlay)
		_active_battle_overlay.queue_free()
	_active_battle_overlay = null; _active_battle_scene = null; _active_battle_engine = null
	_active_battle_ctx.clear(); _battle_handoff_active = false

	var source_view: Node = ctx.get("source_view", null) as Node
	var is_interior := bool(ctx.get("is_interior", false))
	var place_id := str(ctx.get("place_id", "")).strip_edges()
	if place_id.is_empty() and source_view != null and is_instance_valid(source_view):
		if source_view.has_method("get_place_id"):
			place_id = str(source_view.call("get_place_id")).strip_edges()
		elif "_active_place_id" in source_view:
			place_id = str(source_view._active_place_id).strip_edges()
	if place_id.is_empty():
		place_id = Neighbourhoods.place_id_from_area(str(ctx.get("street_area_id", "")))
	if place_id.is_empty():
		printerr("[PLACE MISSING] Main._on_walking_battle_finished: missing place_id")
	var c_dir := str(ctx.get("cache_dir", AssetDB.DEFAULT_CACHE_DIR))
	var no_rom := bool(ctx.get("no_rom", false))
	var clk = ctx.get("clock", null)
	var saved_clk_min := int(ctx.get("saved_clk_min", 0))
	var was_clk_running := bool(ctx.get("was_clk_running", false))
	var end_reason := str(outcome.get("end_reason", "")); var winner := int(outcome.get("winner", -1))
	var blacked_out := (winner == 1) or ExpeditionRecovery.is_party_blacked_out(DB)
	var street_key := str(ctx.get("street_key", "")).strip_edges()
	var street_area_id := str(ctx.get("street_area_id", "")).strip_edges()
	var street_local: Vector2i = ctx.get("street_local_tile", Vector2i(-1, -1)) if ctx.get("street_local_tile", null) is Vector2i else Vector2i(-1, -1)
	var street_cleared := false
	if not street_key.is_empty() and should_clear_street_pokemon(end_reason, winner, blacked_out):
		var canon_key := street_key
		if not street_area_id.is_empty() and street_local.x >= 0 and street_local.y >= 0:
			var built_key := DB.make_street_key(street_area_id, street_local.x, street_local.y)
			if not built_key.is_empty():
				canon_key = built_key
		var commit_d: Dictionary = ctx.get("commit_ctx", {}) as Dictionary
		var clear_day := int(commit_d.get("caught_game_day", clk.day_number() if (clk != null and clk.has_method("day_number")) else 0))
		if DB.is_open() and not canon_key.is_empty() and not street_area_id.is_empty():
			street_cleared = DB.mark_street_pokemon_cleared(canon_key, street_area_id, clear_day)
		if street_cleared and source_view != null and is_instance_valid(source_view) and source_view.has_method("clear_street_pokemon_runtime") and street_local.x >= 0 and street_local.y >= 0:
			source_view.call("clear_street_pokemon_runtime", street_area_id, street_local)
		street_key = canon_key
	var from_dexnav := bool(ctx.get("from_dexnav", false))
	var dexnav_outcome: Dictionary = {}
	if source_view != null and is_instance_valid(source_view):
		if from_dexnav and source_view.has_method("on_dexnav_battle_finished"):
			dexnav_outcome = source_view.call("on_dexnav_battle_finished", {"end_reason": end_reason, "winner": winner, "blacked_out": blacked_out, "from_dexnav": true}) as Dictionary
		elif not street_key.is_empty() and source_view.has_method("cancel_dexnav_search"):
			source_view.call("cancel_dexnav_search", "non_target_encounter", true, "A wild encounter interrupted the search.")
	var summary: Dictionary = {
		"ended": true, "winner": winner, "end_reason": end_reason, "seed": battle_seed,
		"transition_pattern": str(ctx.get("transition_pattern", "")), "blacked_out": blacked_out,
		"caught_placement": (last_out.get("caught_placement", {}) as Dictionary).duplicate(true) if last_out.get("caught_placement") is Dictionary else {},
		"pending_move_learns": outcome.get("pending_move_learns", []), "pending_evolutions": outcome.get("pending_evolutions", []),
		"street_key": street_key, "street_pokemon_cleared": street_cleared, "from_dexnav": from_dexnav, "dexnav_outcome": dexnav_outcome, "clock_minutes_before": saved_clk_min,
		"clock_minutes_after": int(clk.game_epoch_minutes) if (clk != null and "game_epoch_minutes" in clk) else saved_clk_min,
		"catch_message": "", "recovery": {},
	}
	if blacked_out:
		var blackout_wid := str(ctx.get("warden_id", "")).strip_edges()
		if not blackout_wid.is_empty():
			WardensRef.reset_climb_wave(DB, blackout_wid)
		if clk != null:
			clk.set_minutes(saved_clk_min, true)
			clk.set_running(false)
		var b_ctx := _build_blackout_context(ctx, source_view, is_interior, place_id, clk)
		var rec := ExpeditionRecovery.blackout_to_home(DB, b_ctx, c_dir, ctx.get("species_lookup", Callable()))
		summary["recovery"] = rec
		var host: Node = ctx.get("host", self) as Node
		var hub: Node = null
		if host == self or host == null or not is_instance_valid(host):
			hub = open_home_hub(c_dir, no_rom)
		else:
			if source_view != null and is_instance_valid(source_view):
				source_view.visible = false
				source_view.queue_free()
			if _warm_map_view != null and is_instance_valid(_warm_map_view):
				_warm_map_view.visible = false
				_warm_map_view.queue_free()
			_warm_map_view = null
			var hub_scene = load("res://scenes/home_hub.tscn")
			if hub_scene != null:
				hub = hub_scene.instantiate()
				host.add_child(hub)
				if hub.has_method("set_battle_ui_cache"):
					hub.call("set_battle_ui_cache", c_dir, no_rom)
				MapMusic.on_home(str(DB.get_db_meta("starter_place", "")) if DB.is_open() else "")
		var b_lines: Array = rec.get("lines", ExpeditionRecovery.blackout_lines(false)) as Array
		if hub != null and is_instance_valid(hub) and hub.has_method("open_dialogue"):
			hub.call("open_dialogue", b_lines)
		summary["wake_destination"] = "home"
		summary["home_hub"] = hub
		summary["blackout_lines"] = b_lines.duplicate()
		summary["returned_area_id"] = ""
		summary["returned_facing"] = ""
		_last_battle_summary = summary; walking_battle_completed.emit(summary); return

	var den_id := str(ctx.get("alpha_den_id", "")).strip_edges()
	var is_boss_battle := bool(ctx.get("is_alpha_patrol", false)) or not den_id.is_empty()
	if is_boss_battle and not blacked_out:
		var adex := int(ctx.get("alpha_dex", 0))
		var alines: Dictionary = ctx.get("alpha_lines", {}) as Dictionary if ctx.get("alpha_lines", null) is Dictionary else {}
		if end_reason == "caught":
			if not den_id.is_empty():
				AlphaDensRef.record_outcome(DB, clk, den_id, adex, "caught")
			else:
				AlphaPatrolRef.record_outcome(DB, clk, adex, "caught")
		elif end_reason == "ko" and winner == 0:
			if not den_id.is_empty():
				AlphaDensRef.record_outcome(DB, clk, den_id, adex, "ko")
			else:
				AlphaPatrolRef.record_outcome(DB, clk, adex, "ko")
			ctx["alpha_post_line"] = BattleTextRef.alpha_line("alpha_knocked_out", adex, alines)
	var has_pb: bool = (outcome.get("pending_move_learns", []) is Array and not (outcome.get("pending_move_learns", []) as Array).is_empty()) or (outcome.get("pending_evolutions", []) is Array and not (outcome.get("pending_evolutions", []) as Array).is_empty())
	if has_pb:
		var commit_d: Dictionary = ctx.get("commit_ctx", {}) as Dictionary
		var pb_opts: Dictionary = {"cache_dir": c_dir, "no_rom": no_rom}
		for k in ["species_lookup", "move_lookup", "learnset_lookup", "auto_tick"]:
			if ctx.has(k): pb_opts[k] = ctx[k]
			elif commit_d.has(k): pb_opts[k] = commit_d[k]
		if clk != null and clk.has_method("day_number"): pb_opts["game_day"] = int(clk.day_number())
		_battle_handoff_active = true
		var resumed: Array[bool] = [false]
		var pbf := open_post_battle_flow_overlay(outcome, func(ps: Dictionary):
			resumed[0] = true; _finish_walking_battle_resume(ctx, summary, ps)
		, null, pb_opts)
		if pbf != null and not resumed[0]: _active_post_battle_flow = pbf; return
		if resumed[0]: return
	_finish_walking_battle_resume(ctx, summary)

func _finish_walking_battle_resume(ctx: Dictionary, summary: Dictionary, pb_summary: Dictionary = {}) -> void:
	_active_post_battle_flow = null; _battle_handoff_active = false; summary["post_battle"] = pb_summary
	var source_view: Node = ctx.get("source_view", null) as Node; var clk = ctx.get("clock", null)
	var was_clk_running := bool(ctx.get("was_clk_running", false)); var end_reason := str(summary.get("end_reason", ""))
	if clk != null and "game_epoch_minutes" in clk: summary["clock_minutes_after"] = int(clk.game_epoch_minutes)
	if source_view != null and is_instance_valid(source_view):
		source_view.visible = true
		if source_view.has_method("set_overlays_visible"): source_view.call("set_overlays_visible", true)
		source_view.process_mode = Node.PROCESS_MODE_INHERIT
		var w: PlayerWalker = source_view.get_player_walker() if source_view.has_method("get_player_walker") else null
		if w != null:
			w.clear_movement_input_state(true)
			if "_camera" in source_view and source_view._camera != null:
				source_view._camera.position = w.get_camera_target(); source_view._camera.make_current()
			summary["returned_tile"] = w.grid_pos; summary["returned_facing"] = w.facing
		if clk != null and clk.has_method("set_running"): clk.set_running(was_clk_running)
		if source_view.has_method("reload_repel_from_db"): source_view.call("reload_repel_from_db")
		if source_view.has_method("refresh_alpha_patrol_state"): source_view.call("refresh_alpha_patrol_state")
		if source_view.has_method("_sync_modal_input_lock"): source_view.call("_sync_modal_input_lock")
		var catch_msg := ""; var cp: Dictionary = summary["caught_placement"]
		if end_reason == "caught" and bool(cp.get("ok", false)):
			var wd := int(ctx.get("wild_dex", 0))
			catch_msg = ("{species:%d} was sent to Box %d!" % [wd, int(cp.get("box_index", 0)) + 1]) if str(cp.get("location", "party")) == "pc_box" else ("{species:%d} joined your party!" % wd)
			summary["catch_message"] = catch_msg
		var other_lines: Array = []
		if not catch_msg.is_empty():
			other_lines.append(catch_msg)
		var alpha_post := str(ctx.get("alpha_post_line", "")).strip_edges()
		if not alpha_post.is_empty():
			other_lines.append(alpha_post)
		var warden_lines: Array = []
		var warden_speaker := ""
		var keystone_lines: Array = []
		var warden_id_done := str(ctx.get("warden_id", "")).strip_edges()
		var is_echo_done := bool(ctx.get("is_echo", false))
		if int(summary.get("winner", -1)) == 0:
			if not warden_id_done.is_empty():
				var wres := WardensRef.record_warden_win(DB, warden_id_done, bool(ctx.get("warden_rematch", false)), int(ctx.get("warden_wave", 0)))
				summary["warden_result"] = wres
				warden_speaker = str(wres.get("speaker", "")).strip_edges()
				for wl in (wres.get("lines", []) as Array if wres.get("lines") is Array else []):
					if not str(wl).strip_edges().is_empty():
						warden_lines.append(str(wl))
				for kl in (wres.get("keystone_lines", []) as Array if wres.get("keystone_lines") is Array else []):
					if not str(kl).strip_edges().is_empty():
						keystone_lines.append(str(kl))
			elif is_echo_done:
				var eres := EchoFinaleRef.record_echo_defeat(DB, str(ctx.get("place_id", "")))
				summary["echo_result"] = eres
				for el in (eres.get("lines", []) as Array if eres.get("lines") is Array else []):
					if not str(el).strip_edges().is_empty():
						other_lines.append(str(el))
		var post_boxes: Array = []
		if not other_lines.is_empty():
			post_boxes.append({"lines": other_lines, "speaker": ""})
		if not warden_lines.is_empty():
			post_boxes.append({"lines": warden_lines, "speaker": warden_speaker})
		if not keystone_lines.is_empty():
			post_boxes.append({"lines": keystone_lines, "speaker": ""})
		var def_repel: Dictionary = ctx.get("deferred_repel_expiry", {}) as Dictionary
		_open_post_battle_dialogue_chain(source_view, post_boxes, 0, def_repel)
		if bool(ctx.get("is_trainer", false)) and warden_id_done.is_empty() and not is_echo_done and int(summary.get("winner", -1)) == 0 and source_view.has_method("on_quest_trainer_battle_won"):
			summary["quest_result"] = source_view.call("on_quest_trainer_battle_won", str(ctx.get("battle_id", "")), str(ctx.get("quest_id", "")))
		MapMusic.on_battle_end()
	_last_battle_summary = summary; walking_battle_completed.emit(summary)


func _open_post_battle_dialogue_chain(source_view: Node, boxes: Array, index: int, def_repel: Dictionary) -> void:
	if not is_instance_valid(source_view):
		return
	if index < boxes.size() and source_view.has_method("open_dialogue"):
		var box: Dictionary = boxes[index] as Dictionary
		var blines: Array = box.get("lines", []) as Array
		var bspeaker: String = str(box.get("speaker", ""))
		var dlg: Control = source_view.call("open_dialogue", blines, bspeaker) as Control
		if dlg != null and dlg.has_signal("closed"):
			if index + 1 < boxes.size():
				dlg.closed.connect(func():
					_open_post_battle_dialogue_chain(source_view, boxes, index + 1, def_repel)
				, CONNECT_ONE_SHOT)
			elif bool(def_repel.get("expired", false)):
				dlg.closed.connect(func():
					if is_instance_valid(source_view) and source_view.has_method("show_repel_expiry_prompt"):
						source_view.call("show_repel_expiry_prompt", def_repel)
				, CONNECT_ONE_SHOT)
	elif bool(def_repel.get("expired", false)) and source_view.has_method("show_repel_expiry_prompt"):
		source_view.call("show_repel_expiry_prompt", def_repel)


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

func _open_first_partner_overlay(underlying_view: Node = null, force_no_rom: bool = false) -> Node:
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
		modal.open_for_db(DB, false, AssetDB.DEFAULT_CACHE_DIR, force_no_rom)
	return modal

func open_pc_box_overlay(underlying_view: Node = null, at_home: bool = true, opts: Dictionary = {}) -> Node:
	if (_active_battle_overlay != null and is_instance_valid(_active_battle_overlay)) or (_active_post_battle_flow != null and is_instance_valid(_active_post_battle_flow)):
		return null
	if not ResourceLoader.exists("res://scenes/pc_box_screen.gd"):
		return null
	var pc_script := load("res://scenes/pc_box_screen.gd") as GDScript
	if pc_script == null:
		return null
	var call_opts := opts.duplicate()
	var cdir := str(call_opts.get("cache_dir", AssetDB.DEFAULT_CACHE_DIR))
	var no_rom := bool(call_opts.get("no_rom", false))
	if not call_opts.has("battle_audio") and has_method("_ensure_main_battle_audio"):
		call_opts["battle_audio"] = _ensure_main_battle_audio(cdir, no_rom)
	return pc_script.call("open_overlay", self, DB, at_home, underlying_view, call_opts) as Node

func open_journal_overlay(underlying_view: Node = null, place_id: String = "", opts: Dictionary = {}) -> Node:
	if (_active_battle_overlay != null and is_instance_valid(_active_battle_overlay)) or (_active_post_battle_flow != null and is_instance_valid(_active_post_battle_flow)):
		return null
	if not ResourceLoader.exists("res://ui/journal_screen.gd"):
		return null
	var j_script := load("res://ui/journal_screen.gd") as GDScript
	if j_script == null:
		return null
	var pid := place_id.strip_edges()
	if pid.is_empty() and DB != null and DB.is_open():
		pid = str(DB.get_db_meta("starter_place", "")).strip_edges()
	var call_opts := opts.duplicate()
	var cdir := str(call_opts.get("cache_dir", AssetDB.DEFAULT_CACHE_DIR))
	var no_rom := bool(call_opts.get("no_rom", false))
	if not call_opts.has("battle_audio") and has_method("_ensure_main_battle_audio"):
		call_opts["battle_audio"] = _ensure_main_battle_audio(cdir, no_rom)
	return j_script.call("open_overlay", self, DB, pid, underlying_view, call_opts) as Node

func open_field_bag_overlay(underlying_view: Node = null, opts: Dictionary = {}) -> Node:
	if (_active_battle_overlay != null and is_instance_valid(_active_battle_overlay)) or (_active_post_battle_flow != null and is_instance_valid(_active_post_battle_flow)):
		return null
	if not ResourceLoader.exists("res://ui/field_bag_screen.gd"):
		return null
	var b_script := load("res://ui/field_bag_screen.gd") as GDScript
	if b_script == null:
		return null
	var call_opts := opts.duplicate()
	var cdir := str(call_opts.get("cache_dir", AssetDB.DEFAULT_CACHE_DIR))
	var no_rom := bool(call_opts.get("no_rom", false))
	if not call_opts.has("battle_audio") and has_method("_ensure_main_battle_audio"):
		call_opts["battle_audio"] = _ensure_main_battle_audio(cdir, no_rom)
	if not call_opts.has("repel_service") and underlying_view != null and is_instance_valid(underlying_view) and underlying_view.has_method("get_repel_service"):
		call_opts["repel_service"] = underlying_view.call("get_repel_service")
	return b_script.call("open_overlay", self, DB, underlying_view, call_opts) as Node

func open_garden_overlay(underlying_view: Node = null, opts: Dictionary = {}) -> Node:
	if (_active_battle_overlay != null and is_instance_valid(_active_battle_overlay)) or (_active_post_battle_flow != null and is_instance_valid(_active_post_battle_flow)):
		return null
	if not ResourceLoader.exists("res://ui/garden_screen.gd"):
		return null
	var g_script := load("res://ui/garden_screen.gd") as GDScript
	if g_script == null:
		return null
	var call_opts := opts.duplicate()
	var cdir := str(call_opts.get("cache_dir", AssetDB.DEFAULT_CACHE_DIR))
	var no_rom := bool(call_opts.get("no_rom", false))
	if not call_opts.has("battle_audio") and has_method("_ensure_main_battle_audio"):
		call_opts["battle_audio"] = _ensure_main_battle_audio(cdir, no_rom)
	return g_script.call("open_overlay", self, DB, underlying_view, call_opts) as Node

func open_post_battle_flow_overlay(outcome: Dictionary, on_done: Callable = Callable(), underlying_view: Node = null, opts: Dictionary = {}) -> Node:
	if not ResourceLoader.exists("res://scenes/post_battle_flow.gd"):
		if on_done.is_valid(): on_done.call({})
		return null
	var flow_script := load("res://scenes/post_battle_flow.gd") as GDScript
	if flow_script == null:
		if on_done.is_valid(): on_done.call({})
		return null
	var call_opts := opts.duplicate()
	var cdir := str(call_opts.get("cache_dir", AssetDB.DEFAULT_CACHE_DIR)); var no_rom := bool(call_opts.get("no_rom", false))
	if not call_opts.has("battle_audio") and has_method("_ensure_main_battle_audio"):
		call_opts["battle_audio"] = _ensure_main_battle_audio(cdir, no_rom)
	return flow_script.call("open_overlay", self, DB, outcome, on_done, underlying_view, call_opts) as Node

func _process(delta: float) -> void:
	if _wb_active:
		_tick_walk_bench(delta)
	elif _ws_active:
		_tick_walk_shot(delta)
	elif _tgv_active:
		_tick_tall_grass_video()
	elif _p6v_active:
		if _p6v_mode == "street":
			_tick_p6_street_pokemon_video()
		elif _p6v_mode == "dexnav":
			_tick_p6_dexnav_video()
		elif _p6v_mode == "pc_box":
			_tick_p6_pc_box_video()
		else:
			_tick_p6_walk_battle_video()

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
		"p6_distortion_field":
			mv.get_world_clock().set_minutes(480, false); mv.set_time_of_day_override(480.0)
			var nm_rc := DistortionFieldsRef._area_cell_rect(Neighbourhoods.area("hood:washington-dc:national-mall"))
			mv.set_active_distortion_field({"active": true, "area_id": "hood:washington-dc:national-mall", "leg_area_ids": ["hood:washington-dc:national-mall"], "cell_rects": [nm_rc], "min_cell": nm_rc.position, "max_cell": nm_rc.position + nm_rc.size - Vector2i.ONE, "hours_left": 16, "chip_text": DistortionFieldsRef.format_chip_text(16), "place_id": "city:washington-dc"})
			mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(106, 54), "S", false)
		"p6_distortion_2leg":
			_ensure_dc_demo_areas(["hood:washington-dc:tidal-basin", "hood:washington-dc:lincoln-memorial"])
			mv.get_world_clock().set_minutes(480, false); mv.set_time_of_day_override(480.0)
			var l1 := DistortionFieldsRef._area_cell_rect(Neighbourhoods.area("route:washington-dc:west-potomac-park#1"))
			var l2 := DistortionFieldsRef._area_cell_rect(Neighbourhoods.area("route:washington-dc:west-potomac-park#2"))
			mv.set_active_distortion_field({"active": true, "area_id": "route:washington-dc:west-potomac-park", "leg_area_ids": ["route:washington-dc:west-potomac-park#1", "route:washington-dc:west-potomac-park#2"], "cell_rects": [l1, l2], "min_cell": l1.position, "max_cell": l2.position + l2.size - Vector2i.ONE, "hours_left": 16, "chip_text": DistortionFieldsRef.format_chip_text(16), "place_id": "city:washington-dc"})
			mv.place_player_in_area("route:washington-dc:west-potomac-park#1", Vector2i(16, 16), "S", false)
			mv.set_walk_zoom(0.25)
		"p6_repel_prompt":
			mv.set_active_distortion_field({"active": false})
			mv.place_player_in_area("hood:washington-dc:national-mall", Vector2i(106, 54), "E", false)
			DB.add_inventory_item(0, 79, 3)
			mv.show_repel_expiry_prompt({"expired": true, "prompt_reuse": true, "reuse_item_id": 79})
		"p6_home_rest":
			DB.set_db_meta("starter_place", "city:washington-dc")
			if DB.get_party().is_empty():
				var st_rng := RandomNumberGenerator.new(); st_rng.seed = 13901
				var st_mon := PokemonInstanceRef.generate_wild(607, 8, st_rng, {"cache_dir": AssetDB.DEFAULT_CACHE_DIR})
				st_mon.current_hp = 2; DB.save_pokemon_instance(st_mon); DB.set_party_slot(0, st_mon.uid)
			var hub := open_home_hub()
			if hub != null:
				hub._focus_index = mini(2, hub._focus_buttons.size() - 1); hub._refresh_focus_visuals(); hub.call("rest_party", true)
			_ws_mv = null; _ws_iv = null
		"p6_haunted_interior":
			mv.place_player_in_area("hood:washington-dc:georgetown", Vector2i(40, 52), "N", false)
			var hiv := enter_interior_from_map(mv, "dc:georgetown-ruins", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:georgetown", "return_x": 40, "return_y": 52}, 0, Vector2i(9, 10), "N")
			if hiv != null:
				hiv.set_walk_zoom(_ws_zoom)
				var hw := hiv.get_player_walker()
				if hw != null: hw.live_input_enabled = false; hw.set_process(false)
				_ws_iv = hiv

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

func _start_p6_walk_battle_video(s_cfg: Dictionary) -> void:
	var no_rom := bool(s_cfg.get("no_rom", false))
	_p6v_snap_dir = OS.get_environment("TENTH_SPRING_P6_SNAP_DIR").strip_edges()
	DB.set_db_meta("starter_place", "city:washington-dc")
	if DB.get_party().is_empty():
		var prng := RandomNumberGenerator.new(); prng.seed = 139607
		var mon := PokemonInstanceRef.generate_wild(607, 25, prng, {"cache_dir": AssetDB.DEFAULT_CACHE_DIR})
		DB.save_pokemon_instance(mon); DB.set_party_slot(0, mon.uid); DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	_ensure_dc_demo_areas(["hood:washington-dc:national-mall"])
	var mv := open_map_view(no_rom)
	if mv == null or not mv.load_place("city:washington-dc", false): get_tree().quit(1); return
	mv.enable_walk_mode("hood:washington-dc:national-mall", Vector2i(104, 54), "E")
	mv.set_walk_zoom(2.0); mv.get_world_clock().set_minutes(480, true); mv.get_world_clock().set_running(false); mv.set_time_of_day_override(480.0)
	mv.set_active_distortion_field({"active": false})
	var erng := RandomNumberGenerator.new()
	for cand in range(1, 500):
		erng.seed = cand
		if erng.randf() < 0.08: erng.seed = cand; break
	mv.set_encounter_rng_for_test(erng)
	var w: PlayerWalker = mv.get_player_walker()
	w.live_input_enabled = false; w.set_process(false); mv.refresh_time_of_day_and_hud()
	_p6v_mode = "walk"; _p6v_mv = mv; _p6v_stage = "warmup"; _p6v_frame = 0; _p6v_hold = 10; _p6v_active = true

func _send_demo_key(kc: Key) -> void:
	var ev := InputEventKey.new(); ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = true; Input.parse_input_event(ev)
	var rel := InputEventKey.new(); rel.keycode = kc; rel.physical_keycode = kc; rel.pressed = false; Input.parse_input_event(rel)

func _save_p6_snap(fname: String) -> void:
	if _p6v_snap_dir.is_empty(): return
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		DirAccess.make_dir_recursive_absolute(_p6v_snap_dir); img.save_png(_p6v_snap_dir.path_join(fname))

func _tick_p6_walk_battle_video() -> void:
	_p6v_frame += 1
	if _p6v_frame > 1800: printerr("[FAIL] p6_walk_battle_video timeout"); get_tree().quit(3); return
	match _p6v_stage:
		"warmup":
			if _p6v_mv.pending_cell_count() > 0: return
			_p6v_hold -= 1
			if _p6v_hold <= 0: _p6v_stage = "walk"; _p6v_hold = 20
		"walk":
			if _battle_handoff_active: _p6v_stage = "transition"; _p6v_hold = 56; return
			if _p6v_hold > 0: _p6v_hold -= 1; return
			var w: PlayerWalker = _p6v_mv.get_player_walker()
			w.step_simulation(1.0 / 60.0, Vector2i(1, 0), false)
			if _p6v_mv._camera != null: _p6v_mv._camera.position = w.get_camera_target()
		"transition":
			_p6v_hold -= 1
			if _p6v_hold == 0: _save_p6_snap("139_01_transition.png")
			if _active_battle_scene != null and is_instance_valid(_active_battle_scene): _p6v_stage = "battle_intro"; _p6v_hold = 0
		"battle_intro":
			var bs := _active_battle_scene
			if bs == null or not is_instance_valid(bs): _p6v_stage = "returned"; _p6v_hold = 45; return
			var sm: Dictionary = bs.call("get_submenus_state") as Dictionary
			if bool(sm.get("main_visible", false)) and not bool(bs.call("is_animating")):
				_save_p6_snap("139_01b_battle_turn1.png"); _p6v_stage = "select_run"; _p6v_hold = 24
			elif _p6v_frame % 18 == 0: _send_demo_key(KEY_ENTER)
		"select_run":
			_p6v_hold -= 1
			if _p6v_hold == 16: _send_demo_key(KEY_RIGHT)
			elif _p6v_hold == 8: _send_demo_key(KEY_DOWN)
			elif _p6v_hold == 0: _send_demo_key(KEY_ENTER); _p6v_stage = "fleeing"
		"fleeing":
			if not _battle_handoff_active: _p6v_stage = "returned"; _p6v_hold = 45; return
			if _active_battle_scene != null and is_instance_valid(_active_battle_scene):
				var smf: Dictionary = _active_battle_scene.call("get_submenus_state") as Dictionary
				if bool(smf.get("main_visible", false)) and not bool(_active_battle_scene.call("is_animating")):
					_send_demo_key(KEY_ENTER); return
			if _p6v_frame % 18 == 0: _send_demo_key(KEY_ENTER)
		"returned":
			_p6v_hold -= 1
			if _p6v_hold == 20: _save_p6_snap("139_01c_returned_exact_tile.png")
			if _p6v_hold <= 0:
				_p6v_active = false
				var w: PlayerWalker = _p6v_mv.get_player_walker()
				print("P6_WALK_BATTLE_VIDEO_DONE frames=%d tile=%s facing=%s clk=%d" % [_p6v_frame, str(w.grid_pos), w.facing, int(_p6v_mv.get_world_clock().game_epoch_minutes)])
				get_tree().quit(0)

func _start_p6_street_pokemon_video(s_cfg: Dictionary) -> void:
	var no_rom := bool(s_cfg.get("no_rom", false))
	_p6v_snap_dir = OS.get_environment("TENTH_SPRING_P6_SNAP_DIR").strip_edges()
	DB.set_db_meta("starter_place", "city:washington-dc")
	if DB.get_party().is_empty():
		var prng := RandomNumberGenerator.new(); prng.seed = 140607
		var mon := PokemonInstanceRef.generate_wild(607, 35, prng, {"cache_dir": AssetDB.DEFAULT_CACHE_DIR})
		# Put a non-Ghost damaging move in slot 0 so FIGHT -> slot 0 KOs #396 cleanly.
		var found_ko := false
		for mi in range(mon.moves.size()):
			var mv_d: Dictionary = AssetDB.move(int((mon.moves[mi] as Dictionary).get("move_id", 0)), AssetDB.DEFAULT_CACHE_DIR)
			var mtype := str(mv_d.get("type", "")).to_lower()
			var macc := int(mv_d.get("accuracy", 100))
			if int(mv_d.get("power", 0)) >= 40 and mtype != "ghost" and (macc == 0 or macc >= 95):
				var chosen: Dictionary = mon.moves[mi]; mon.moves[mi] = mon.moves[0]; mon.moves[0] = chosen; found_ko = true; break
		if not found_ko and not mon.moves.is_empty():
			mon.moves[0] = {"move_id": 52, "pp": 25, "pp_max": 25}
		DB.save_pokemon_instance(mon); DB.set_party_slot(0, mon.uid); DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	var aid := "hood:washington-dc:national-mall"
	var sp_local := Vector2i(33, 33) # #396 on open lawn in National Mall
	_ensure_dc_demo_areas([aid])
	var mv := open_map_view(no_rom)
	if mv == null or not mv.load_place("city:washington-dc", false): get_tree().quit(1); return
	mv.enable_walk_mode(aid, Vector2i(33, 34), "N")
	mv.set_walk_zoom(2.0); mv.get_world_clock().set_minutes(540, true); mv.get_world_clock().set_running(false); mv.set_time_of_day_override(540.0)
	mv.set_active_distortion_field({"active": false})
	var w: PlayerWalker = mv.get_player_walker()
	w.live_input_enabled = false; w.set_process(false); mv.refresh_time_of_day_and_hud()
	_p6v_street_meta = {"area_id": aid, "local_tile": sp_local, "key": DB.make_street_key(aid, sp_local.x, sp_local.y), "dex": 0, "lv": 0}
	_p6v_mode = "street"; _p6v_mv = mv; _p6v_stage = "warmup"; _p6v_frame = 0; _p6v_hold = 16; _p6v_active = true

func _tick_p6_street_pokemon_video() -> void:
	_p6v_frame += 1
	if _p6v_frame > 2400: printerr("[FAIL] p6_street_pokemon_video timeout stage=%s" % _p6v_stage); get_tree().quit(3); return
	var w: PlayerWalker = _p6v_mv.get_player_walker()
	match _p6v_stage:
		"warmup":
			if _p6v_mv.pending_cell_count() > 0: return
			_p6v_hold -= 1
			if _p6v_hold <= 0:
				_save_p6_snap("140_01_before_talk.png")
				_p6v_stage = "pre_talk"; _p6v_hold = 24
		"pre_talk":
			_p6v_hold -= 1
			if _p6v_hold <= 0:
				w.live_input_enabled = true; _send_demo_key(KEY_ENTER); Input.flush_buffered_events()
				_p6v_stage = "dialogue_hold"; _p6v_hold = 54
		"dialogue_hold":
			w.live_input_enabled = false
			_p6v_hold -= 1
			if _p6v_hold <= 0:
				_send_demo_key(KEY_ENTER); _p6v_stage = "transition"; _p6v_hold = 0
		"transition":
			if _active_battle_scene != null and is_instance_valid(_active_battle_scene):
				var snap: Dictionary = _active_battle_engine.call("get_ui_snapshot") as Dictionary
				var en: Dictionary = snap.get("enemy", {}) as Dictionary
				_p6v_street_meta["dex"] = int(en.get("dex", 0)); _p6v_street_meta["lv"] = int(en.get("level", 0))
				_p6v_stage = "battle_intro"; _p6v_hold = 0
		"battle_intro":
			var bs := _active_battle_scene
			if bs == null or not is_instance_valid(bs): _p6v_stage = "post_clear"; _p6v_hold = 30; return
			var sm: Dictionary = bs.call("get_submenus_state") as Dictionary
			if bool(sm.get("main_visible", false)) and not bool(bs.call("is_animating")):
				_save_p6_snap("140_02_street_battle_turn1.png"); _p6v_stage = "select_fight"; _p6v_hold = 24
			elif _p6v_frame % 16 == 0: _send_demo_key(KEY_ENTER)
		"select_fight":
			_p6v_hold -= 1
			if _p6v_hold == 12: _send_demo_key(KEY_ENTER)
			elif _p6v_hold == 0: _send_demo_key(KEY_ENTER); _p6v_stage = "fighting"
		"fighting":
			if not _battle_handoff_active: _p6v_stage = "post_clear"; _p6v_hold = 30; return
			var bs2 := _active_battle_scene
			if bs2 != null and is_instance_valid(bs2) and _p6v_frame % 16 == 0:
				var smf: Dictionary = bs2.call("get_submenus_state") as Dictionary
				if (bool(smf.get("main_visible", false)) or bool(smf.get("fight_visible", false))) and not bool(bs2.call("is_animating")):
					_send_demo_key(KEY_ENTER); return
			if _p6v_frame % 16 == 0: _send_demo_key(KEY_ENTER)
		"post_clear":
			_p6v_hold -= 1
			if _p6v_hold <= 0: _p6v_stage = "step_onto"; _p6v_hold = 0
		"step_onto":
			var comp: Dictionary = _p6v_mv._caricature_compiled_by_area[str(_p6v_street_meta["area_id"])]
			var target_g := CaricatureWalkerGrid.local_to_global(comp, 33, 33)
			var dir := Vector2i(0, -1) if (w.grid_pos != target_g and not w.is_moving()) else Vector2i.ZERO
			w.step_simulation(1.0 / 60.0, dir, false)
			if _p6v_mv._camera != null: _p6v_mv._camera.position = w.get_camera_target()
			_p6v_hold += 1
			if w.grid_pos == target_g and not w.is_moving():
				_p6v_stage = "done_hold"; _p6v_hold = 36
			elif _p6v_hold > 90:
				printerr("[FAIL] p6_street_pokemon_video could not step onto vacated tile pos=%s target=%s" % [str(w.grid_pos), str(target_g)])
				get_tree().quit(4)
		"done_hold":
			_p6v_hold -= 1
			if _p6v_hold == 20: _save_p6_snap("140_03_after_cleared_walkable.png")
			if _p6v_hold <= 0:
				_p6v_active = false
				var sk := str(_p6v_street_meta["key"])
				var comp2: Dictionary = _p6v_mv._caricature_compiled_by_area[str(_p6v_street_meta["area_id"])]
				var fin_l := CaricatureWalkerGrid.global_to_local(comp2, w.grid_pos.x, w.grid_pos.y)
				print("P6_STREET_POKEMON_VIDEO_DONE frames=%d key=%s cleared=%s tile=%s dex=%d lv=%d" % [
					_p6v_frame, sk, str(DB.is_street_pokemon_cleared(sk)), str(fin_l), int(_p6v_street_meta["dex"]), int(_p6v_street_meta["lv"])
				])
				get_tree().quit(0)

func _bfs_path_in_area(grid: CaricatureWalkerGrid, aid: String, start_g: Vector2i, goal_g: Vector2i) -> Array[Vector2i]:
	var q: Array[Vector2i] = [start_g]; var parent := {start_g: start_g}; var head := 0
	var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
	while head < q.size():
		var cur := q[head]; head += 1
		if cur == goal_g: break
		for d in dirs:
			var ev := grid.evaluate_step(cur.x, cur.y, d)
			if str(ev.get("action", "")) == "step" and str(ev.get("to_area", "")) == aid:
				var nxt: Vector2i = ev["to"]
				if not parent.has(nxt): parent[nxt] = cur; q.append(nxt)
	var waypoints: Array[Vector2i] = []
	if not parent.has(goal_g): return waypoints
	var p := goal_g
	while p != start_g:
		waypoints.push_front(p); p = parent[p] as Vector2i
	return waypoints

func _start_p6_dexnav_video(s_cfg: Dictionary) -> void:
	var no_rom := bool(s_cfg.get("no_rom", false))
	_p6v_snap_dir = OS.get_environment("TENTH_SPRING_P6_SNAP_DIR").strip_edges()
	DB.set_db_meta("starter_place", "city:washington-dc")
	if DB.get_party().is_empty():
		var prng := RandomNumberGenerator.new(); prng.seed = 141607
		var mon := PokemonInstanceRef.generate_wild(607, 35, prng, {"cache_dir": AssetDB.DEFAULT_CACHE_DIR})
		mon.moves[0] = {"move_id": 52, "pp": 25, "pp_max": 25}
		DB.save_pokemon_instance(mon); DB.set_party_slot(0, mon.uid); DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 607})
	DB.mark_pokedex_caught(43, 0, 0, "parkland", 1); DB.set_pokedex_search_level(43, 25)
	DB.mark_pokedex_seen(396); DB.set_pokedex_search_level(396, 12)
	DB.mark_pokedex_seen(163); DB.set_pokedex_search_level(163, 5)
	DB.set_battle_setting_repel(79, 100) # Prove target tile bypasses active Repel!
	var aid := "hood:washington-dc:national-mall"
	_ensure_dc_demo_areas([aid])
	var mv := open_map_view(no_rom)
	if mv == null or not mv.load_place("city:washington-dc", false): get_tree().quit(1); return
	var comp: Dictionary = mv._caricature_compiled_by_area[aid]; var grid: CaricatureWalkerGrid = mv._walker_grid
	var cw := int(comp["w"]); var ch := int(comp["h"]); var cbuf: PackedByteArray = comp["class"]
	var start_l := Vector2i(33, 34); var picked := false
	for ly in range(8, ch - 8):
		for lx in range(8, cw - 8):
			if int(cbuf[ly * cw + lx]) != 1 or not grid.is_local_tile_walkable(aid, lx, ly, false): continue
			var gc := 0
			for gx in range(lx + 2, mini(cw - 4, lx + 6)):
				for gy in range(ly - 2, ly + 2):
					if int(cbuf[gy * cw + gx]) == 2 and grid.is_local_tile_walkable(aid, gx, gy, false): gc += 1
			if gc >= 10: start_l = Vector2i(lx, ly); picked = true; break
		if picked: break
	mv.enable_walk_mode(aid, start_l, "E")
	mv.set_walk_zoom(2.0); mv.get_world_clock().set_minutes(540, true); mv.get_world_clock().set_running(false); mv.set_time_of_day_override(540.0)
	mv.set_active_distortion_field({"active": false})
	var drng := RandomNumberGenerator.new()
	var sg := CaricatureWalkerGrid.local_to_global(comp, start_l.x, start_l.y)
	var chosen_seed := 14101
	var dn_scr := load("res://encounters/dexnav_service.gd") as GDScript
	for try_s in range(14101, 14180):
		var tr := RandomNumberGenerator.new(); tr.seed = try_s
		var pk: Dictionary = dn_scr.call("pick_target_tile", grid, aid, sg, tr)
		if bool(pk.get("ok", false)):
			var dt: Vector2i = (pk["tile"] as Vector2i) - sg
			if dt.x >= 2 and dt.x <= 5 and abs(dt.y) <= 2: chosen_seed = try_s; break
	drng.seed = chosen_seed; mv.set_dexnav_rng(drng)
	var w: PlayerWalker = mv.get_player_walker()
	w.live_input_enabled = false; w.set_process(false); mv.refresh_time_of_day_and_hud()
	_p6v_street_meta = {"aid": aid, "path": [], "step_i": 0, "dex": 0, "sl_after": 0}
	_p6v_mode = "dexnav"; _p6v_mv = mv; _p6v_stage = "warmup"; _p6v_frame = 0; _p6v_hold = 18; _p6v_active = true

func _tick_p6_dexnav_video() -> void:
	_p6v_frame += 1
	if _p6v_frame > 2400: printerr("[FAIL] p6_dexnav_video timeout stage=%s" % _p6v_stage); get_tree().quit(3); return
	var w: PlayerWalker = _p6v_mv.get_player_walker()
	match _p6v_stage:
		"warmup":
			if _p6v_mv.pending_cell_count() > 0: return
			_p6v_hold -= 1
			if _p6v_hold <= 0: _send_demo_key(KEY_N); Input.flush_buffered_events(); _p6v_stage = "picker_hold"; _p6v_hold = 42
		"picker_hold":
			_p6v_hold -= 1
			if _p6v_hold == 24: _save_p6_snap("141_01_picker_open.png")
			elif _p6v_hold <= 0: _send_demo_key(KEY_RIGHT); Input.flush_buffered_events(); _p6v_stage = "unseen_hold"; _p6v_hold = 36
		"unseen_hold":
			_p6v_hold -= 1
			if _p6v_hold == 18: _save_p6_snap("141_02_picker_unseen.png")
			elif _p6v_hold <= 0: _send_demo_key(KEY_LEFT); Input.flush_buffered_events(); _p6v_stage = "start_search"; _p6v_hold = 14
		"start_search":
			_p6v_hold -= 1
			if _p6v_hold <= 0:
				_send_demo_key(KEY_ENTER); Input.flush_buffered_events()
				var tgt: Vector2i = _p6v_mv.get_dexnav_service().get_target_tile()
				_p6v_street_meta["path"] = _bfs_path_in_area(_p6v_mv._walker_grid, str(_p6v_street_meta["aid"]), w.grid_pos, tgt)
				_p6v_street_meta["step_i"] = 0; _p6v_stage = "rustle_hold"; _p6v_hold = 110
		"rustle_hold":
			_p6v_hold -= 1
			if _p6v_hold == 88: _save_p6_snap("141_03_tracker_and_rustle.png")
			elif _p6v_hold <= 0: _p6v_stage = "walk_to_patch"
		"walk_to_patch":
			if _battle_handoff_active: _p6v_stage = "wait_battle"; _p6v_hold = 0; return
			var path: Array = _p6v_street_meta["path"]; var si := int(_p6v_street_meta["step_i"])
			while si < path.size() and w.grid_pos == (path[si] as Vector2i):
				si += 1; _p6v_street_meta["step_i"] = si
			var d := Vector2i.ZERO
			if si < path.size() and not w.is_moving():
				d = (path[si] as Vector2i) - w.grid_pos
			w.step_simulation(1.0 / 60.0, d, false)
			if _p6v_mv._camera != null: _p6v_mv._camera.position = w.get_camera_target()
		"wait_battle":
			if _active_battle_scene != null and is_instance_valid(_active_battle_scene):
				var sm: Dictionary = _active_battle_scene.call("get_submenus_state") as Dictionary
				if bool(sm.get("main_visible", false)) and not bool(_active_battle_scene.call("is_animating")):
					_p6v_street_meta["dex"] = int(_active_battle_ctx.get("wild_dex", 0))
					_p6v_street_meta["sl_after"] = DB.get_pokedex_search_level(43)
					_save_p6_snap("141_04_dexnav_battle_turn1.png")
					_p6v_stage = "ko_battle"; _p6v_hold = 24
				elif _p6v_frame % 16 == 0: _send_demo_key(KEY_ENTER)
		"ko_battle":
			if not _battle_handoff_active: _p6v_stage = "post_return"; _p6v_hold = 24; return
			if _p6v_frame % 14 == 0: _send_demo_key(KEY_ENTER)
		"post_return":
			_p6v_hold -= 1
			if _p6v_hold == 14: _send_demo_key(KEY_N); Input.flush_buffered_events()
			elif _p6v_hold == 4: _save_p6_snap("141_05_after_return_chain.png")
			elif _p6v_hold <= 0:
				_send_demo_key(KEY_ESCAPE); Input.flush_buffered_events()
				_p6v_mv.place_player_in_area("camp:washington-dc", Vector2i(31, 26), "S")
				_p6v_stage = "camp_shot"; _p6v_hold = 24
		"camp_shot":
			_p6v_hold -= 1
			if _p6v_hold == 16: _send_demo_key(KEY_N); Input.flush_buffered_events()
			elif _p6v_hold == 6: _save_p6_snap("141_06_camp_no_grass.png")
			elif _p6v_hold <= 0:
				_p6v_active = false
				print("P6_DEXNAV_VIDEO_DONE frames=%d dex=%d sl_after=%d chain=%d" % [_p6v_frame, int(_p6v_street_meta["dex"]), int(_p6v_street_meta["sl_after"]), _p6v_mv.get_dexnav_service().get_chain()])
				get_tree().quit(0)

func _start_p6_pc_box_video(s_cfg: Dictionary) -> void:
	var no_rom := bool(s_cfg.get("no_rom", false))
	_p6v_snap_dir = OS.get_environment("TENTH_SPRING_P6_SNAP_DIR").strip_edges()
	DB.set_db_meta("starter_place", "city:washington-dc")
	if DB.get_party().is_empty():
		var prng := RandomNumberGenerator.new(); prng.seed = 142001
		var p_specs := [[328, 12, -1, 234, 3, -1, 0, 100, false, 1], [607, 14, 0, 0, 15, 3, 0, 88, true, 2], [856, 15, -1, 0, 0, -1, 1, 72, false, 2], [25, 11, -1, 0, 13, -1, 0, 96, false, 1]]
		for i in range(p_specs.size()):
			var sp: Array = p_specs[i]
			var m := PokemonInstanceRef.generate_wild(int(sp[0]), int(sp[1]), prng, {"cache_dir": AssetDB.DEFAULT_CACHE_DIR, "nature": int(sp[4]), "gender": int(sp[9]), "is_shiny": bool(sp[8]), "held_item_id": int(sp[3]), "stamina": int(sp[7]), "caught_area_id": "hood:washington-dc:national-mall", "caught_category": "parkland", "caught_game_day": i + 1})
			m.mint_nature = int(sp[5]); m.status = int(sp[6])
			if int(sp[2]) >= 0: m.current_hp = int(sp[2])
			DB.save_pokemon_instance(m); DB.set_party_slot(i, m.uid)
		DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 328})
		var b_specs := [[0, 0, 92, 10, -1, 4], [0, 1, 355, 11, 0, 0], [0, 2, 133, 9, -1, 0], [0, 3, 396, 8, -1, 0], [0, 4, 708, 12, -1, 0], [0, 5, 778, 14, -1, 0], [0, 6, 821, 7, -1, 0], [0, 7, 43, 6, -1, 0], [0, 8, 163, 9, -1, 0], [0, 9, 592, 13, -1, 0], [1, 0, 302, 18, -1, 0], [1, 1, 442, 20, -1, 0], [2, 4, 607, 22, -1, 0], [2, 5, 133, 16, -1, 0], [17, 29, 856, 30, -1, 0]]
		for bs in b_specs:
			var bm := PokemonInstanceRef.generate_wild(int(bs[2]), int(bs[3]), prng, {"cache_dir": AssetDB.DEFAULT_CACHE_DIR, "held_item_id": int(bs[5]), "caught_category": "parkland", "caught_game_day": 2})
			if int(bs[4]) >= 0: bm.current_hp = int(bs[4])
			bm.location = "pc_box"; bm.box_index = int(bs[0]); bm.box_slot = int(bs[1]); DB.save_pokemon_instance(bm)
	open_home_hub()
	var steps: Array = [
		[16, "key", KEY_DOWN], [10, "key", KEY_DOWN], [10, "key", KEY_DOWN], [16, "snap", "142_01_home_hub_pc_enabled.png"],
		[10, "key", KEY_ENTER], [28, "snap", "142_02_home_pc_split.png"],
		[18, "key", KEY_DOWN], [18, "key", KEY_DOWN], [18, "key", KEY_E], [16, "key", KEY_Q],
		[14, "key", KEY_F], [10, "key", KEY_DOWN],
		[4, "key", KEY_RIGHT], [4, "key", KEY_RIGHT], [4, "key", KEY_RIGHT], [4, "key", KEY_RIGHT],
		[4, "key", KEY_RIGHT], [4, "key", KEY_RIGHT], [4, "key", KEY_RIGHT], [4, "key", KEY_RIGHT],
		[22, "snap", "142_03_filter_active.png"], [12, "key", KEY_ENTER],
		[8, "key", KEY_TAB], [8, "key", KEY_TAB], [8, "key", KEY_TAB], [8, "key", KEY_TAB],
		[8, "key", KEY_TAB], [8, "key", KEY_TAB], [8, "key", KEY_TAB], [8, "key", KEY_TAB],
		[22, "snap", "142_04_filter_jumped.png"],
		[10, "key", KEY_F], [6, "key", KEY_DOWN], [6, "key", KEY_DOWN], [6, "key", KEY_RIGHT], [6, "key", KEY_ENTER], [6, "key", KEY_RIGHT], [6, "key", KEY_ENTER],
		[8, "key", KEY_LEFT], [4, "key", KEY_LEFT], [4, "key", KEY_LEFT], [4, "key", KEY_LEFT], [4, "key", KEY_LEFT],
		[6, "key", KEY_DOWN], [6, "key", KEY_DOWN], [6, "key", KEY_DOWN],
		[10, "key", KEY_ENTER], [6, "key", KEY_DOWN], [6, "key", KEY_DOWN], [6, "key", KEY_DOWN], [8, "key", KEY_ENTER],
		[22, "snap", "142_05_release_confirm_1.png"], [10, "key", KEY_UP], [10, "key", KEY_ENTER],
		[24, "snap", "142_06_release_confirm_2.png"], [10, "key", KEY_UP], [10, "key", KEY_ENTER],
		[20, "key", KEY_ESCAPE], [8, "walk", no_rom],
		[20, "key", KEY_P], [16, "key", KEY_DOWN], [8, "key", KEY_DOWN], [10, "key", KEY_ENTER],
		[24, "snap", "142_07_remote_send_to_pc.png"], [12, "key", KEY_ENTER],
		[18, "key", KEY_UP], [10, "key", KEY_ENTER], [10, "key", KEY_ENTER],
		[24, "snap", "142_08_last_healthy_refusal.png"],
		[10, "key", KEY_RIGHT], [10, "key", KEY_ENTER], [10, "key", KEY_ENTER],
		[24, "snap", "142_09_stranded_refusal.png"], [12, "key", KEY_ESCAPE], [20, "done", ""],
	]
	_p6v_street_meta = {"steps": steps, "idx": 0}; _p6v_mode = "pc_box"; _p6v_mv = null
	_p6v_stage = "run"; _p6v_frame = 0; _p6v_hold = int((steps[0] as Array)[0]); _p6v_active = true

func _tick_p6_pc_box_video() -> void:
	_p6v_frame += 1
	if _p6v_frame > 2400: printerr("[FAIL] p6_pc_box_video timeout"); get_tree().quit(3); return
	if _p6v_mv != null and is_instance_valid(_p6v_mv) and _p6v_mv.pending_cell_count() > 0: return
	_p6v_hold -= 1
	if _p6v_hold > 0: return
	var steps: Array = _p6v_street_meta["steps"]; var idx: int = int(_p6v_street_meta["idx"])
	if idx >= steps.size(): _p6v_active = false; get_tree().quit(0); return
	var st: Array = steps[idx]; var op := str(st[1])
	if op == "key": _send_demo_key(int(st[2]) as Key); Input.flush_buffered_events()
	elif op == "snap": _save_p6_snap(str(st[2]))
	elif op == "walk":
		var aid := "hood:washington-dc:national-mall"; _ensure_dc_demo_areas([aid])
		var mv := open_map_view(bool(st[2]))
		if mv == null or not mv.load_place("city:washington-dc", false): get_tree().quit(1); return
		mv.enable_walk_mode(aid, Vector2i(32, 32), "S"); mv.set_walk_zoom(2.0)
		mv.get_world_clock().set_minutes(540, true); mv.get_world_clock().set_running(false); mv.set_time_of_day_override(540.0)
		mv.set_active_distortion_field({"active": false}); mv.refresh_time_of_day_and_hud(); _p6v_mv = mv
	elif op == "done":
		_p6v_active = false
		if str(_p6v_street_meta.get("tag", "")) == "post_battle":
			print("P6_POST_BATTLE_VIDEO_DONE frames=%d party=%d ball4=%d d92=%d d290=%d d856=%d" % [_p6v_frame, DB.get_party().size(), DB.get_inventory_qty(4), int(DB.load_pokemon_instance("p6_pb_92").get("dex")), int(DB.load_pokemon_instance("p6_pb_290").get("dex")), int(DB.load_pokemon_instance("p6_pb_856").get("dex"))])
		else: print("P6_PC_BOX_VIDEO_DONE frames=%d party=%d" % [_p6v_frame, DB.get_party().size()])
		get_tree().quit(0); return
	idx += 1; _p6v_street_meta["idx"] = idx
	if idx < steps.size(): _p6v_hold = int((steps[idx] as Array)[0])

func _start_p6_post_battle_video(s_cfg: Dictionary) -> void:
	var no_rom := bool(s_cfg.get("no_rom", false))
	_p6v_snap_dir = OS.get_environment("TENTH_SPRING_P6_SNAP_DIR").strip_edges()
	DB.set_db_meta("starter_place", "city:washington-dc"); DB.set_world_clock_minutes(2 * WorldClock.MINUTES_PER_DAY + 540)
	var aid := "hood:washington-dc:national-mall"; _ensure_dc_demo_areas([aid])
	var prng := RandomNumberGenerator.new(); prng.seed = 143001
	for s in [[0, "p6_pb_92", 92, 25, [122, 109, 101, 247]], [1, "p6_pb_290", 290, 20, [10, 104, 103, 189]], [2, "p6_pb_856", 856, 32, [93, 574]]]:
		var m := PokemonInstanceRef.generate_wild(int(s[2]), int(s[3]), prng, {"uid": str(s[1]), "cache_dir": AssetDB.DEFAULT_CACHE_DIR, "caught_category": "cemetery", "caught_game_day": 1})
		var mvs: Array[Dictionary] = []
		for mid in (s[4] as Array):
			var pp := maxi(1, int(AssetDB.move(int(mid)).get("pp", 15))); mvs.append({"move_id": int(mid), "pp": pp, "pp_max": pp})
		m.moves = mvs; DB.save_pokemon_instance(m); DB.set_party_slot(int(s[0]), m.uid)
	DB.set_inventory_item(1, 4, 2); DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 328})
	var mv := open_map_view(no_rom)
	if mv == null or not mv.load_place("city:washington-dc", false): get_tree().quit(1); return
	mv.enable_walk_mode(aid, Vector2i(32, 32), "S"); mv.set_walk_zoom(2.0); var d3m: int = 2 * WorldClock.MINUTES_PER_DAY + 540
	mv.get_world_clock().set_minutes(d3m, true); mv.get_world_clock().set_running(false)
	mv.set_time_of_day_override(540.0); mv.set_active_distortion_field({"active": false}); mv.refresh_time_of_day_and_hud(); mv.visible = false; mv.process_mode = Node.PROCESS_MODE_DISABLED
	if mv.has_method("set_overlays_visible"): mv.call("set_overlays_visible", false)
	var out: Dictionary = {
		"ended": true, "winner": 0, "end_reason": "ko", "zone": "cemetery",
		"pending_move_learns": [{"uid": "p6_pb_92", "dex": 92, "move_id": 188}],
		"pending_evolutions": [
			{"uid": "p6_pb_290", "from_dex": 290, "to_dex": 291, "trigger": "level-up", "evo_result": {"can_evolve": true, "to_dex": 291}},
			{"uid": "p6_pb_92", "from_dex": 92, "to_dex": 93, "trigger": "level-up", "evo_result": {"can_evolve": true, "to_dex": 93}},
			{"uid": "p6_pb_856", "from_dex": 856, "to_dex": 857, "trigger": "level-up", "evo_result": {"can_evolve": true, "to_dex": 857}},
		],
	}
	_active_battle_ctx = {"source_view": mv, "is_interior": false, "place_id": "city:washington-dc", "cache_dir": AssetDB.DEFAULT_CACHE_DIR, "no_rom": no_rom, "clock": mv.get_world_clock(), "saved_clk_min": d3m, "was_clk_running": false, "deferred_repel_expiry": {}}
	_on_walking_battle_finished(out)
	var steps: Array = [
		[18, "snap", "143_01_move_ask.png"], [16, "key", KEY_ENTER], [10, "key", KEY_DOWN], [18, "snap", "143_02_move_compare.png"],
		[16, "key", KEY_ESCAPE], [18, "snap", "143_03_move_skip_confirm.png"], [14, "key", KEY_ENTER], [10, "key", KEY_Z],
		[22, "snap", "143_04_move_replaced.png"], [22, "key", KEY_Z],
		[22, "snap", "143_05_evo_intro.png"], [12, "key", KEY_Z], [52, "snap", "143_06_evo_pulse.png"],
		[136, "snap", "143_07_evo_done.png"], [44, "key", KEY_Z], [20, "snap", "143_08_evo_shed292.png"], [24, "key", KEY_Z],
		[16, "key", KEY_ESCAPE], [10, "key", KEY_UP], [10, "key", KEY_Z], [18, "key", KEY_Z],
		[22, "key", KEY_Z], [44, "key", KEY_X], [22, "snap", "143_09_evo_cancelled.png"], [28, "key", KEY_Z],
		[20, "key", KEY_Z], [188, "snap", "143_10_evo_gen8_done.png"], [46, "key", KEY_Z], [24, "key", KEY_Z], [24, "done", ""],
	]
	_p6v_street_meta = {"steps": steps, "idx": 0, "tag": "post_battle"}; _p6v_mode = "pc_box"; _p6v_mv = null; _p6v_stage = "run"; _p6v_frame = 0; _p6v_hold = int((steps[0] as Array)[0]); _p6v_active = true
