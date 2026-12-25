extends Node

## game/tests/dark_room_test.gd — Item 209 (M271 / Decision 143) Dark Rooms & Soft Lantern Glow Tests
## Contract: docs/agent_execution_guide.md §3.17; docs/design_art_direction.md §3a; docs/design_interiors_and_quests.md §5.6.

const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const InteriorView := preload("res://world/interior/interior_view.gd")
const PlayerWalkerRef := preload("res://world/player_walker.gd")

const TEST_DB_PATH := "user://test/dark_room_test.db"
const TEST_DB_TMP := "user://test/dark_room_test.db.tmp"
const FIXTURE_PATH := "user://test/dark_room_fixture.json"


func _fail(msg: String) -> bool:
	push_error("FAIL [dark_room_test]: " + msg)
	return false


func _cleanup(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_DB_TMP, FIXTURE_PATH]:
		var abs_p := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _build_fixture_doc() -> Dictionary:
	var grid: Array[String] = []
	grid.append("####################")
	for y in range(1, 14):
		grid.append("#..................#")
	grid.append("#.........D........#")
	grid.append("####################")
	return {
		"schema": 1,
		"id": "fixture:dark_room",
		"area_id": "camp:washington-dc",
		"title": "Fixture Tunnel",
		"atmosphere": "normal",
		"floors": [
			{
				"floor_id": "1F",
				"label": "",
				"theme": "stone",
				"width": 20,
				"height": 16,
				"grid": grid.duplicate(),
				"warps": [],
				"stairs": [{"at": [2, 2], "to_floor": "B1F", "to": [2, 2], "dir": "down"}],
				"switches": [],
				"stamps": [],
				"npcs": [],
				"items": [],
				"signs": [],
			},
			{
				"floor_id": "B1F",
				"label": "",
				"theme": "stone",
				"dark": true,
				"width": 20,
				"height": 16,
				"grid": grid.duplicate(),
				"warps": [],
				"stairs": [{"at": [2, 2], "to_floor": "1F", "to": [2, 2], "dir": "up"}],
				"lights": {"gate": "lights"},                  # rule I12: every dark floor can be lit for good; here nobody has yet
				"switches": [{"id": "lamps", "at": [17, 0], "opens": ["lights"]}],
				"stamps": [{"stamp": "int_switch_box", "at": [17, 0]}, {"stamp": "int_tunnel_lamp", "at": [17, 11]}],
				"npcs": [],
				"items": [],
				"signs": [],
			},
		],
	}


func _write_json(user_path: String, doc: Dictionary) -> bool:
	var abs_p := ProjectSettings.globalize_path(user_path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(user_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(doc, "  "))
	f.close()
	return true


func _spawn_view_in_960x640(floor_idx: int) -> Dictionary:
	var sv := SubViewport.new()
	sv.size = Vector2i(960, 640)
	add_child(sv)
	var iv := InteriorView.new()
	sv.add_child(iv)
	var ok := iv.load_interior(FIXTURE_PATH, floor_idx, "res://assets/fallback_does_not_exist", true)
	if not ok:
		return {"ok": false, "sv": sv, "iv": iv}
	iv.enable_walking(Vector2i(9, 8), "S", {"place_id": "city:washington-dc", "return_area_id": "camp:washington-dc"}, null, DB)
	iv._process(0.016)
	return {"ok": true, "sv": sv, "iv": iv}


func _world_to_screen(iv: InteriorView, world_px: Vector2) -> Vector2:
	var vp_sz := Vector2(960.0, 640.0)
	if iv.is_inside_tree() and iv.get_viewport() != null:
		var rsz := iv.get_viewport().get_visible_rect().size
		if rsz.x > 1.0 and rsz.y > 1.0:
			vp_sz = rsz
	var cam_pos := iv._camera.position if iv._camera != null else (vp_sz * 0.5)
	var cam_zoom := iv._camera.zoom if iv._camera != null else Vector2.ONE
	return (world_px - cam_pos) * cam_zoom + vp_sz * 0.5


func _screen_to_world(iv: InteriorView, screen_px: Vector2) -> Vector2:
	var vp_sz := Vector2(960.0, 640.0)
	if iv.is_inside_tree() and iv.get_viewport() != null:
		var rsz := iv.get_viewport().get_visible_rect().size
		if rsz.x > 1.0 and rsz.y > 1.0:
			vp_sz = rsz
	var cam_pos := iv._camera.position if iv._camera != null else (vp_sz * 0.5)
	var cam_zoom := iv._camera.zoom if iv._camera != null else Vector2.ONE
	return cam_pos + Vector2(
		(screen_px.x - vp_sz.x * 0.5) / maxf(0.0001, cam_zoom.x),
		(screen_px.y - vp_sz.y * 0.5) / maxf(0.0001, cam_zoom.y)
	)


func _player_sprite_center(iv: InteriorView) -> Vector2:
	if iv.has_method("get_player_sprite_screen_center"):
		return iv.call("get_player_sprite_screen_center") as Vector2
	var pw := iv.get_player_walker()
	var sp := pw.get_player_sprite() if pw != null else null
	var world_center := (pw.position + (sp.offset if sp != null else Vector2(0.0, -64.0)) + Vector2(16.0, 32.0)) if pw != null else Vector2.ZERO
	return _world_to_screen(iv, world_center)


func _sample_frame_px(iv: InteriorView, screen_px: Vector2) -> Color:
	if iv.has_method("sample_dark_floor_frame_pixel"):
		return iv.call("sample_dark_floor_frame_pixel", screen_px) as Color
	return iv.sample_rendered_pixel_at_world(_screen_to_world(iv, screen_px))


func run_test() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
	_cleanup()
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	if not DB.assert_test_safe():
		return _fail("DB.assert_test_safe failed")
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")

	var doc := _build_fixture_doc()
	if not _write_json(FIXTURE_PATH, doc):
		_cleanup()
		return _fail("failed to write dark room fixture JSON")

	# 1. Field validation: accepts "dark": true and omitted "dark" (negative values checked after (d) so R1 hits (a) on pre-209 code).
	var chk_ok := InteriorCheck.compile_and_check(doc)
	if not bool(chk_ok.get("ok", false)):
		_cleanup()
		return _fail("InteriorCheck refused valid dark=true fixture: %s" % str(chk_ok.get("rule_errors", {})))

	# 2. Load dark floor (index 1) and lit floor (index 0) inside 960x640 SubViewports
	var dark_pack := _spawn_view_in_960x640(1)
	var lit_pack := _spawn_view_in_960x640(0)
	var sv_dark: SubViewport = dark_pack["sv"]
	var iv_dark: InteriorView = dark_pack["iv"]
	var sv_lit: SubViewport = lit_pack["sv"]
	var iv_lit: InteriorView = lit_pack["iv"]
	if not bool(dark_pack["ok"]) or not bool(lit_pack["ok"]):
		_cleanup([sv_dark, sv_lit])
		return _fail("failed to load dark/lit InteriorView fixtures")

	# (a) On dark floor: 40 px keeps color, 150 px is pure black, 96 px is strictly in between
	var center_px: Vector2 = _player_sprite_center(iv_dark)
	var p40: Vector2 = center_px + Vector2(40.0, 0.0)
	var p96: Vector2 = center_px + Vector2(96.0, 0.0)
	var p150: Vector2 = center_px + Vector2(150.0, 0.0)
	var black := Color8(0, 0, 0, 255)

	var d40: Color = _sample_frame_px(iv_dark, p40)
	var l40: Color = _sample_frame_px(iv_lit, p40)
	var d96: Color = _sample_frame_px(iv_dark, p96)
	var l96: Color = _sample_frame_px(iv_lit, p96)
	var d150: Color = _sample_frame_px(iv_dark, p150)
	var l150: Color = _sample_frame_px(iv_lit, p150)

	if l40 == black or l96 == black or l150 == black:
		_cleanup([sv_dark, sv_lit])
		return _fail("(a): expected non-black stone floor on lit reference, got %s / %s / %s" % [str(l40), str(l96), str(l150)])
	if d40 != l40:
		_cleanup([sv_dark, sv_lit])
		return _fail("(a): 40 px pixel darkened on dark floor: dark=%s lit=%s" % [str(d40), str(l40)])
	if d150 != black:
		_cleanup([sv_dark, sv_lit])
		return _fail("(a): 150 px pixel not pure black on dark floor: got %s" % str(d150))
	if not (d96.r8 > 0 and d96.r8 < l96.r8 and d96.g8 > 0 and d96.g8 < l96.g8 and d96.b8 > 0 and d96.b8 < l96.b8):
		_cleanup([sv_dark, sv_lit])
		return _fail("(a): 96 px pixel not strictly in between black and lit: dark=%s lit=%s" % [str(d96), str(l96)])

	var d_canvas: CanvasLayer = iv_dark.call("get_darkness_canvas") as CanvasLayer if iv_dark.has_method("get_darkness_canvas") else null
	var d_rect: ColorRect = iv_dark.call("get_darkness_rect") as ColorRect if iv_dark.has_method("get_darkness_rect") else null
	var h_canvas: CanvasLayer = iv_dark.call("get_hud_canvas") as CanvasLayer if iv_dark.has_method("get_hud_canvas") else iv_dark.get("_hud_canvas") as CanvasLayer
	var is_dark_floor: bool = bool(iv_dark.call("is_current_floor_dark")) if iv_dark.has_method("is_current_floor_dark") else false
	if d_canvas == null or d_rect == null or h_canvas == null:
		_cleanup([sv_dark, sv_lit])
		return _fail("missing DarknessLayer / DarknessRect / HUD CanvasLayer")
	if not is_dark_floor or not d_canvas.visible or d_canvas.layer >= h_canvas.layer:
		_cleanup([sv_dark, sv_lit])
		return _fail("darkness layer ordering/visibility wrong: dark=%s vis=%s d_layer=%d hud_layer=%d" % [
			str(is_dark_floor), str(d_canvas.visible), d_canvas.layer, h_canvas.layer
		])
	if not (d_rect.material is ShaderMaterial):
		_cleanup([sv_dark, sv_lit])
		return _fail("DarknessRect missing ShaderMaterial")
	var sm := d_rect.material as ShaderMaterial
	if sm.shader == null or str(sm.shader.resource_path) != "res://world/shaders/dark_room.gdshader":
		_cleanup([sv_dark, sv_lit])
		return _fail("DarknessRect shader mismatch: %s" % str(sm.shader.resource_path if sm.shader != null else "null"))
	if not is_equal_approx(float(sm.get_shader_parameter("inner_radius_px")), 52.0) \
		or not is_equal_approx(float(sm.get_shader_parameter("outer_radius_px")), 140.0) \
		or (sm.get_shader_parameter("viewport_size_px") as Vector2) != Vector2(960.0, 640.0):
		_cleanup([sv_dark, sv_lit])
		return _fail("DarknessRect shader uniforms wrong: inner=%s outer=%s vp=%s" % [
			str(sm.get_shader_parameter("inner_radius_px")),
			str(sm.get_shader_parameter("outer_radius_px")),
			str(sm.get_shader_parameter("viewport_size_px")),
		])

	# (b) On lit floor, nothing is darkened
	var lit_canvas: CanvasLayer = iv_lit.call("get_darkness_canvas") as CanvasLayer if iv_lit.has_method("get_darkness_canvas") else null
	if lit_canvas == null or lit_canvas.visible:
		_cleanup([sv_dark, sv_lit])
		return _fail("(b): lit floor DarknessLayer should be hidden")
	if _sample_frame_px(iv_lit, p150) != iv_lit.get_untinted_base_pixel_at_world(_screen_to_world(iv_lit, p150)):
		_cleanup([sv_dark, sv_lit])
		return _fail("(b): lit floor pixel was unexpectedly altered")

	# (c) Banner, talk box & screens sit on CanvasLayers strictly above DarknessLayer
	var dlg_dark := iv_dark.open_dialogue(["A lantern keeps the tunnel close."], "Scout")
	var dlg_lit := iv_lit.open_dialogue(["A lantern keeps the tunnel close."], "Scout")
	if dlg_dark == null or dlg_lit == null:
		_cleanup([sv_dark, sv_lit])
		return _fail("(c): failed to open DialogueBox")
	if dlg_dark.get_parent() != h_canvas or iv_dark._banner.get_parent() != h_canvas or h_canvas.layer <= d_canvas.layer:
		_cleanup([sv_dark, sv_lit])
		return _fail("(c): banner/dialogue parent layer not above DarknessLayer")
	if dlg_dark.get_global_rect() != dlg_lit.get_global_rect() or iv_dark._banner.get_global_rect() != iv_lit._banner.get_global_rect():
		_cleanup([sv_dark, sv_lit])
		return _fail("(c): banner or dialogue rect shifted on dark floor")
	var j_scr := iv_dark.request_journal()
	var b_scr := iv_dark.request_field_bag()
	if j_scr != null and (j_scr.get_parent() as CanvasLayer).layer <= d_canvas.layer:
		_cleanup([sv_dark, sv_lit])
		return _fail("(c): JournalScreen CanvasLayer not above DarknessLayer")
	if b_scr != null and (b_scr.get_parent() as CanvasLayer).layer <= d_canvas.layer:
		_cleanup([sv_dark, sv_lit])
		return _fail("(c): FieldBagScreen CanvasLayer not above DarknessLayer")
	if j_scr != null:
		j_scr.call("close_journal")
	if b_scr != null:
		b_scr.call("close")
	dlg_dark.call("close")
	dlg_lit.call("close")
	iv_dark._sync_modal_input_lock()

	# (d) Glow follows the player every frame, walking and running
	var walker := iv_dark.get_player_walker()
	walker.live_input_enabled = false
	var w_ahead: Vector2 = _screen_to_world(iv_dark, p150)
	var w_behind: Vector2 = _screen_to_world(iv_dark, center_px - Vector2(80.0, 0.0))
	if _sample_frame_px(iv_dark, _world_to_screen(iv_dark, w_ahead)) != black:
		_cleanup([sv_dark, sv_lit])
		return _fail("(d): w_ahead should start black before stepping")
	if _sample_frame_px(iv_dark, _world_to_screen(iv_dark, w_behind)) == black:
		_cleanup([sv_dark, sv_lit])
		return _fail("(d): w_behind at 80 px should start lit/in-between before stepping")

	# Face East first so walking step moves immediately, then check half-step and completed walk step
	walker.place_at(walker.grid_pos, "E", false)
	var half_walk := PlayerWalkerRef.walk_step_duration() * 0.5
	walker.step_simulation(half_walk, Vector2i(1, 0), false)
	var mid_glow := sm.get_shader_parameter("glow_center_px") as Vector2
	var s_ahead_mid := _world_to_screen(iv_dark, w_ahead)
	if absf((s_ahead_mid.x - mid_glow.x) - (150.0 - 32.0)) > 3.0:
		_cleanup([sv_dark, sv_lit])
		return _fail("(d): glow did not track mid-walk frame (dx=%.2f)" % (s_ahead_mid.x - mid_glow.x))

	walker.step_simulation(PlayerWalkerRef.walk_step_duration() - half_walk + 0.002, Vector2i.ZERO, false)
	iv_dark._process(0.016)
	if walker.grid_pos != Vector2i(10, 8) or walker.is_moving():
		_cleanup([sv_dark, sv_lit])
		return _fail("(d): expected idle at (10,8) after 1 walk step, got %s moving=%s" % [str(walker.grid_pos), str(walker.is_moving())])
	var after_walk_ahead: Color = _sample_frame_px(iv_dark, _world_to_screen(iv_dark, w_ahead))
	var after_walk_behind: Color = _sample_frame_px(iv_dark, _world_to_screen(iv_dark, w_behind))
	if after_walk_ahead == black or after_walk_ahead.r8 >= l150.r8:
		_cleanup([sv_dark, sv_lit])
		return _fail("(d): w_ahead should brighten into mid-band (~86 px) after 1 step East, got %s (lit=%s)" % [str(after_walk_ahead), str(l150)])
	if after_walk_behind != black:
		_cleanup([sv_dark, sv_lit])
		return _fail("(d): w_behind should fall into black (>=144 px) after 1 step East, got %s" % str(after_walk_behind))

	# Running step East checks frame-by-frame update while running and full brightness inside 52 px
	var half_run := PlayerWalkerRef.run_step_duration() * 0.5
	walker.step_simulation(half_run, Vector2i(1, 0), true)
	var mid_run_glow := sm.get_shader_parameter("glow_center_px") as Vector2
	var s_ahead_midrun := _world_to_screen(iv_dark, w_ahead)
	if absf((s_ahead_midrun.x - mid_run_glow.x) - (86.0 - 32.0)) > 3.0:
		_cleanup([sv_dark, sv_lit])
		return _fail("(d): glow did not track mid-run frame (dx=%.2f)" % (s_ahead_midrun.x - mid_run_glow.x))

	walker.step_simulation(PlayerWalkerRef.run_step_duration() - half_run + 0.002, Vector2i.ZERO, true)
	iv_dark._process(0.016)
	if walker.grid_pos != Vector2i(11, 8) or walker.is_moving():
		_cleanup([sv_dark, sv_lit])
		return _fail("(d): expected idle at (11,8) after run step, got %s moving=%s" % [str(walker.grid_pos), str(walker.is_moving())])
	var after_run_ahead: Color = _sample_frame_px(iv_dark, _world_to_screen(iv_dark, w_ahead))
	if after_run_ahead != l150:
		_cleanup([sv_dark, sv_lit])
		return _fail("(d): w_ahead (~22 px) should be fully lit after 2nd step East: got %s expected %s" % [str(after_run_ahead), str(l150)])

	# Floor transition toggles darkness off on lit floor and back on dark floor
	var switched_0: bool = iv_dark.switch_floor(0, Vector2i(9, 8), "S")
	var d_canvas_0: CanvasLayer = iv_dark.call("get_darkness_canvas") as CanvasLayer if iv_dark.has_method("get_darkness_canvas") else null
	if not switched_0 or d_canvas_0 == null or d_canvas_0.visible:
		_cleanup([sv_dark, sv_lit])
		return _fail("switching to lit floor 0 should hide DarknessLayer")
	var switched_1: bool = iv_dark.switch_floor(1, Vector2i(9, 8), "S")
	var d_canvas_1: CanvasLayer = iv_dark.call("get_darkness_canvas") as CanvasLayer if iv_dark.has_method("get_darkness_canvas") else null
	if not switched_1 or d_canvas_1 == null or not d_canvas_1.visible:
		_cleanup([sv_dark, sv_lit])
		return _fail("switching back to dark floor 1 should show DarknessLayer")

	# Negative field validation: any value other than boolean true for "dark" is refused under I1
	for bad_val in [false, "yes", 1, "true", null]:
		var bad_doc := doc.duplicate(true)
		(bad_doc["floors"] as Array)[1]["dark"] = bad_val
		var chk_bad := InteriorCheck.compile_and_check(bad_doc)
		if bool(chk_bad.get("ok", true)) or not (chk_bad.get("failed_rules", []) as Array).has("I1"):
			_cleanup([sv_dark, sv_lit])
			return _fail("InteriorCheck should refuse non-true 'dark' value %s under I1, got: %s" % [str(bad_val), str(chk_bad)])

	print("[DARK ROOM TEST OK] field=PASS a_dark_glow=PASS b_lit_clear=PASS c_hud_above=PASS d_walk_run_follow=PASS")
	_cleanup([sv_dark, sv_lit])
	return true
