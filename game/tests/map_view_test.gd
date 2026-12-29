extends Node

# map_view_test.gd — Scene Tree, Layers, Shaders, Inward Feathering, Overview, LRU & Camera Tests
# Contract: docs/implementation_plan_world_generation_slice2.md §6, §8

const MapViewScene := preload("res://world/map_view.tscn")
const MapStoreClass := preload("res://world/region_import/map_store.gd")
const ProfilePathsClass := preload("res://scripts/profile_paths.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const SynthWorkerScript := preload("res://world/synth_worker.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const CaricatureMap := preload("res://world/caricature/caricature_map.gd")
const ScreenshotConfig := preload("res://scripts/screenshot_config.gd")

func run_test() -> bool:
	var map_view = MapViewScene.instantiate()
	add_child(map_view)
	map_view.set_map_data_dir("user://test/map_data")

	# 1. Scene-Tree & Layer Assertions (§8)
	var background_layer := map_view.get_node_or_null("BackgroundLayer") as ColorRect
	var world_known := map_view.get_node_or_null("WorldKnown") as TileMapLayer
	var world_cleared := map_view.get_node_or_null("WorldCleared") as TileMapLayer
	var fog_layer := map_view.get_node_or_null("FogLayer") as ColorRect
	var overview_layer := map_view.get_node_or_null("OverviewLayer") as Node2D

	if background_layer == null:
		push_error("BackgroundLayer missing from scene tree")
		map_view.queue_free()
		return false
	if world_known == null:
		push_error("WorldKnown TileMapLayer missing from scene tree")
		map_view.queue_free()
		return false
	if world_cleared == null:
		push_error("WorldCleared TileMapLayer missing from scene tree")
		map_view.queue_free()
		return false
	if fog_layer == null:
		push_error("FogLayer ColorRect missing from scene tree")
		map_view.queue_free()
		return false
	if overview_layer == null:
		push_error("OverviewLayer Node2D missing from scene tree")
		map_view.queue_free()
		return false

	# Verify shaders on WorldKnown and FogLayer
	if world_known.material == null or not (world_known.material is ShaderMaterial):
		push_error("WorldKnown material must be a ShaderMaterial (known_tint.gdshader)")
		map_view.queue_free()
		return false
	if world_cleared.material != null:
		push_error("WorldCleared must have no shader material")
		map_view.queue_free()
		return false
	if fog_layer.material == null or not (fog_layer.material is ShaderMaterial):
		push_error("FogLayer material must be a ShaderMaterial (distortion_fog.gdshader)")
		map_view.queue_free()
		return false

	var attribution_label := map_view.get_node_or_null("AttributionUI/AttributionLabel") as Label
	if attribution_label == null:
		push_error("AttributionLabel node missing from scene tree")
		map_view.queue_free()
		return false

	var expected_attr := "© OpenStreetMap contributors"
	if attribution_label.text != expected_attr:
		push_error("AttributionLabel text mismatch: expected '%s', got '%s'" % [expected_attr, attribution_label.text])
		map_view.queue_free()
		return false

	var demo_badge := map_view.get_node_or_null("AttributionUI/DemoBadge") as Label
	if demo_badge == null:
		push_error("DemoBadge node missing from scene tree")
		map_view.queue_free()
		return false

	# Badge and --preview-cleared logic (§6, §8)
	map_view.set_demo_mode(false)
	if demo_badge.visible != false:
		push_error("DemoBadge should be hidden when demo mode is false")
		map_view.queue_free()
		return false

	# Refusal: --preview-cleared without --demo is refused
	map_view.set_preview_cleared(true)
	if map_view._preview_cleared != false:
		push_error("--preview-cleared without --demo should be refused")
		map_view.queue_free()
		return false

	map_view.set_demo_mode(true)
	if demo_badge.visible != true or demo_badge.text != "DEMO MODE":
		push_error("DemoBadge should show 'DEMO MODE' when demo is true and preview_cleared is false")
		map_view.queue_free()
		return false

	map_view.set_preview_cleared(true)
	if map_view._preview_cleared != true or demo_badge.text != "DEMO MODE — preview: cleared look":
		push_error("DemoBadge should show 'DEMO MODE — preview: cleared look' when preview_cleared is true")
		map_view.queue_free()
		return false
	map_view.set_preview_cleared(false)
	map_view.set_demo_mode(false)

	# 2. LRU Cache Assertion (§6: capacity 1024)
	var cache = map_view.get_lru_cache()
	cache.clear()
	for i in range(1100):
		var coord := Vector2i(i, i)
		cache.put(coord, {"buf": PackedByteArray(), "has_data": true})

	if cache.size() > 1024:
		push_error("LRU cache exceeded capacity 1024: size is %d" % cache.size())
		map_view.queue_free()
		return false
	if cache.size() != 1024:
		push_error("LRU cache expected size 1024 after 1100 insertions, got %d" % cache.size())
		map_view.queue_free()
		return false

	for i in range(76):
		if cache.has(Vector2i(i, i)):
			push_error("Key (%d, %d) should have been evicted from LRU" % [i, i])
			map_view.queue_free()
			return false
	for i in range(76, 1100):
		if not cache.has(Vector2i(i, i)):
			push_error("Key (%d, %d) should be present in LRU" % [i, i])
			map_view.queue_free()
			return false

	# 3. Camera Initial Focus (CELL_SIZE_PX = 1024.0)
	map_view.focus_on_cell(4, 5)
	var cam := map_view.get_node_or_null("MapCamera") as Camera2D
	if cam == null:
		push_error("MapCamera node missing")
		map_view.queue_free()
		return false

	var expected_pos := Vector2((4.0 + 0.5) * 1024.0, (-5.0 - 0.5) * 1024.0)
	if (cam.position - expected_pos).length() > 0.01:
		push_error("Camera position mismatch: expected %s, got %s" % [expected_pos, cam.position])
		map_view.queue_free()
		return false

	# 4. Unmapped Chip Assertion
	var unmapped_chip := map_view.get_node_or_null("AttributionUI/UnmappedChip") as PanelContainer
	if unmapped_chip == null:
		push_error("UnmappedChip node missing from scene tree")
		map_view.queue_free()
		return false

	var chip_label := unmapped_chip.get_node_or_null("ChipLabel") as Label
	if chip_label == null:
		push_error("ChipLabel node missing from UnmappedChip")
		map_view.queue_free()
		return false

	var expected_chip_text := "Unmapped — no map data installed for this area"
	if chip_label.text != expected_chip_text:
		push_error("ChipLabel text mismatch: expected '%s', got '%s'" % [expected_chip_text, chip_label.text])
		map_view.queue_free()
		return false

	# 5. Integration check: synthetic map store v2 + revealed cell focus + F9 FRAME_P95_MS
	var test_db_path := "user://test/map_view_test.db"
	var test_tmp_path := "user://test/map_view_test.db.tmp"
	var test_store_path := "user://test/map_data/synthetic_neighborhood.db"
	if FileAccess.file_exists(test_db_path):
		DirAccess.remove_absolute(test_db_path)

	DB.configure_paths(test_db_path, test_tmp_path)
	if not DB.assert_test_safe():
		push_error("DB.assert_test_safe failed in map_view_test")
		DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
		map_view.queue_free()
		return false

	DB.init_db()
	DB.upsert_map_cell(4, 4, 1, 0)
	DB.upsert_place_node({
		"id": "osm:test_park",
		"name": "Synthetic Park",
		"category": 1,
		"cell_x": 4,
		"cell_y": 4,
		"reveal_state": 1,
		"visit_count": 3
	})

	var converter = load("res://world/region_import/region_converter.gd").new()
	var conv_res: Dictionary = converter.convert("res://tests/fixtures/synthetic_neighborhood.osm.pbf", test_store_path)
	if not conv_res.get("ok", false):
		push_error("Failed to convert synthetic PBF in map_view_test")
		DB.close()
		DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
		map_view.queue_free()
		return false

	map_view.set_map_data_dir("user://test/map_data")
	map_view._load_map_stores()
	map_view._focus_initial_cell()

	var expected_focus := Vector2((4.0 + 0.5) * 1024.0, (-4.0 - 0.5) * 1024.0)
	if (cam.position - expected_focus).length() > 0.01:
		push_error("Initial focus cell mismatch: expected %s, got %s" % [expected_focus, cam.position])
		DB.close()
		DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
		map_view.queue_free()
		return false

	map_view.get_lru_cache().clear()
	map_view._clear_rendered_layers()
	map_view._frame_times.clear()
	for frame_idx in range(60):
		map_view._process(0.0)
		cam.position += Vector2(16.0, 8.0)

	var f9_ev := InputEventKey.new()
	f9_ev.pressed = true
	f9_ev.keycode = KEY_F9
	map_view._unhandled_input(f9_ev)

	var p95: float = map_view.get_frame_p95_ms()
	if p95 > 16.7:
		push_error("Frame P95 time exceeded target 16.7ms: %.2f ms" % p95)
		DB.close()
		DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
		map_view.queue_free()
		return false

	# 5b. Worker synthesis verification (F52 / Item 15)
	var worker = map_view.get_synth_worker()
	if worker == null or not worker.is_running():
		push_error("SynthWorker is not running")
		_cleanup(map_view, test_db_path, test_store_path, "")
		return false

	# Wait a brief moment for worker to complete pending background tasks
	for i in range(10):
		map_view._process(0.0)
		OS.delay_msec(5)

	# Verify each synthesized result records thread that made it, and it isn't main thread
	var found_worker_result := false
	var lru = map_view.get_lru_cache()
	for cell_k in lru._map.keys():
		var c_data = lru._map[cell_k]
		if c_data is Dictionary and c_data.has("thread_id"):
			var tid: int = c_data["thread_id"]
			if tid == OS.get_main_thread_id():
				push_error("Synthesized cell %s thread_id matches main thread!" % str(cell_k))
				_cleanup(map_view, test_db_path, test_store_path, "")
				return false
			elif tid != 0:
				found_worker_result = true
	if not found_worker_result:
		push_error("No worker-synthesized cells found in cache with worker thread_id")
		_cleanup(map_view, test_db_path, test_store_path, "")
		return false

	# Verify blit throttle: no frame blits more than 2 cells
	var max_blits: int = int(map_view.get_max_blits_per_frame())
	if max_blits > 2:
		push_error("Blit throttle failed: max blits per frame was %d, expected <= 2" % max_blits)
		_cleanup(map_view, test_db_path, test_store_path, "")
		return false

	# Verify request queue limits and camera jump pruning:
	# Populate visible cells at (200..209, 200..209)
	for y in range(200, 210):
		for x in range(200, 210):
			DB.upsert_map_cell(x, y, 1, 0)
	map_view.focus_on_cell(204, 204)
	map_view._clear_rendered_layers()
	map_view._process(0.0)

	# Jump camera far away: (1000, 1000)
	map_view.focus_on_cell(1000, 1000)
	map_view._process(0.0)

	var q_size: int = int(worker.get_request_queue_size())
	if q_size > 64:
		push_error("Request queue exceeded 64 after camera jump: got %d" % q_size)
		_cleanup(map_view, test_db_path, test_store_path, "")
		return false

	var queued_cells: Array = worker.get_request_queue_cells()
	for c in queued_cells:
		if c.x < 500 or c.y < 500:
			push_error("Stale request for cell %s was not dropped after camera jump to (1000, 1000)" % str(c))
			_cleanup(map_view, test_db_path, test_store_path, "")
			return false

	# 6. Which layer a cell goes to (§6, §8):
	# reveal_state 0 -> opaque shader fog outside firm ground
	# 1 (known) -> WorldKnown
	# >= 2 (cleared) -> WorldCleared
	DB.query_rows("DELETE FROM map_cell;")
	DB.upsert_map_cell(1, 1, 0, 0) # unknown
	DB.upsert_map_cell(2, 2, 1, 0) # known
	DB.upsert_map_cell(3, 3, 2, 0) # cleared

	map_view.get_lru_cache().clear()
	map_view._clear_rendered_layers()
	map_view.focus_on_cell(2, 2)

	map_view._render_cell(1, 1)
	var st_11 := Vector2(map_view._screen_tile(1, 1, 10, 10)) + Vector2(0.5, 0.5)
	var fog_11: Dictionary = map_view.evaluate_fog_at_tile(st_11, 0.0)
	if not bool(fog_11.get("outside", false)) or float(fog_11.get("alpha", 0.0)) < 0.99:
		push_error("Unknown cell (1, 1) should evaluate as opaque shader fog, got %s" % str(fog_11))
		map_view.queue_free()
		return false
	var c11: Color = fog_11.get("color", Color.BLACK)
	var r11 := int(round(c11.r * 255.0))
	var g11 := int(round(c11.g * 255.0))
	var b11 := int(round(c11.b * 255.0))
	if r11 < 92 or r11 > 168 or g11 < 96 or g11 > 172 or b11 < 110 or b11 > 184:
		push_error("Unknown cell (1, 1) fog color (%d,%d,%d) outside grey fog range [92..168, 96..172, 110..184]" % [r11, g11, b11])
		map_view.queue_free()
		return false
	if world_known.get_cell_atlas_coords(map_view._screen_tile(1, 1, 10, 10)) != Vector2i(-1, -1):
		push_error("Unknown cell (1, 1) should have no tiles on WorldKnown")
		map_view.queue_free()
		return false

	map_view._render_cell(2, 2)
	var known_tile: Vector2i = world_known.get_cell_atlas_coords(map_view._screen_tile(2, 2, 10, 10))
	if known_tile == Vector2i(-1, -1):
		push_error("Known cell (2, 2) should have tiles on WorldKnown")
		map_view.queue_free()
		return false
	if world_cleared.get_cell_atlas_coords(map_view._screen_tile(2, 2, 10, 10)) != Vector2i(-1, -1):
		push_error("Known cell (2, 2) should have no tiles on WorldCleared")
		map_view.queue_free()
		return false

	map_view._render_cell(3, 3)
	var cleared_tile: Vector2i = world_cleared.get_cell_atlas_coords(map_view._screen_tile(3, 3, 10, 10))
	if cleared_tile == Vector2i(-1, -1):
		push_error("Cleared cell (3, 3) should have tiles on WorldCleared")
		map_view.queue_free()
		return false
	if world_known.get_cell_atlas_coords(map_view._screen_tile(3, 3, 10, 10)) != Vector2i(-1, -1):
		push_error("Cleared cell (3, 3) should have no tiles on WorldKnown")
		map_view.queue_free()
		return false

	# 7. Decision 72 9-tile smooth shader edge fog (replaces legacy 3 dithered rows):
	# Cell (2, 2) is revealed (known). Its north neighbour (2, 3) is unknown (hidden).
	var f_edge0: Dictionary = map_view.evaluate_fog_at_tile(Vector2(map_view._screen_tile(2, 2, 16, 0)) + Vector2(0.5, 0.5), 0.0)
	var f_edge4: Dictionary = map_view.evaluate_fog_at_tile(Vector2(map_view._screen_tile(2, 2, 16, 4)) + Vector2(0.5, 0.5), 0.0)
	var f_edge10: Dictionary = map_view.evaluate_fog_at_tile(Vector2(map_view._screen_tile(2, 2, 16, 10)) + Vector2(0.5, 0.5), 0.0)
	if float(f_edge0["a_edge"]) <= float(f_edge4["a_edge"]) or float(f_edge4["a_edge"]) <= 0.01:
		push_error("9-tile edge fog should decay smoothly inward from edge: d0=%s d4=%s" % [str(f_edge0["a_edge"]), str(f_edge4["a_edge"])])
		map_view.queue_free()
		return false
	if float(f_edge10["a_edge"]) > 0.0001 or float(f_edge10["alpha"]) > 0.0001:
		push_error("World map tile > 9 tiles from fog edge should have 0 fog opacity, got %s" % str(f_edge10))
		map_view.queue_free()
		return false

	# 8. Overview Mode at zoom 1/16 (§6, §8) — FogLayer stays visible over OverviewLayer
	map_view._set_zoom_step(0.0625) # zoom 1/16
	if overview_layer.visible != true:
		push_error("OverviewLayer should be visible at zoom 1/16")
		map_view.queue_free()
		return false
	if world_known.visible != false or world_cleared.visible != false or fog_layer.visible != true:
		push_error("Tile layers should be hidden and FogLayer visible at zoom 1/16")
		map_view.queue_free()
		return false

	# Check overview chunk sprite exists for chunk (0, 0) (which covers cell (2, 2)) and is scaled 32x32 (§11.5 step 2)
	var s: Sprite2D = map_view._overview_sprites.get(Vector2i(0, 0), null)
	if s == null:
		push_error("OverviewLayer should have a Sprite2D for chunk (0, 0) covering cell (2, 2)")
		map_view.queue_free()
		return false
	if s.scale != Vector2(32, 32):
		push_error("Overview Sprite2D scale expected (32, 32), got %s" % str(s.scale))
		map_view.queue_free()
		return false

	map_view._set_zoom_step(1.0)
	if overview_layer.visible != false or world_known.visible != true:
		push_error("OverviewLayer should be hidden and WorldKnown visible at zoom 1.0")
		map_view.queue_free()
		return false

	# 9. F43 Orientation Assertions (§3, §8)
	var test_f43_store_path := "user://test/map_data/f43_test.db"
	for suffix in ["", "-wal", "-shm", ".tmp"]:
		if FileAccess.file_exists(test_f43_store_path + suffix):
			DirAccess.remove_absolute(test_f43_store_path + suffix)

	var f43_store = MapStoreClass.new(test_f43_store_path)
	if not f43_store.open_store(false):
		push_error("Failed to open f43_test.db")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# Polygon in store y in [8, 16] (north half in store units 0..16)
	var ring := PackedVector2Array([Vector2(0, 8), Vector2(16, 8), Vector2(16, 16), Vector2(0, 16)])
	f43_store.insert_poly(0, 0, "water", MapStoreClass.pack_rings([ring]))
	f43_store.set_state("schema_version", "5")
	f43_store.set_state("coverage", "0,0,2,2")
	f43_store.close()

	map_view._load_map_stores()
	DB.init_db()
	DB.upsert_map_cell(0, 0, 1, 0)
	DB.upsert_map_cell(0, 1, 1, 0)

	map_view.get_lru_cache().clear()
	map_view._clear_rendered_layers()
	map_view._render_cell(0, 0)

	# North half (row 2) is WATER (class 4, atlas row 8); South half (row 20) is GRASS (class 1, atlas row 1..4)
	var top_half_atlas: Vector2i = world_known.get_cell_atlas_coords(map_view._screen_tile(0, 0, 3, 2))
	var bottom_half_atlas: Vector2i = world_known.get_cell_atlas_coords(map_view._screen_tile(0, 0, 3, 20))
	if top_half_atlas.y != 8: # WATER row
		push_error("F43 north-first failed: top half expected WATER (atlas row 8), got %s" % str(top_half_atlas))
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	if bottom_half_atlas.y == 8:
		push_error("F43 north-first failed: bottom half should not be WATER")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# (b) With (0, 0) and (0, 1) both revealed, every screen row of (0, 1) is smaller than every row of (0, 0)
	var rows_0: Array[int] = []
	for c in world_known.get_used_cells():
		if not rows_0.has(c.y):
			rows_0.append(c.y)

	map_view._render_cell(0, 1)
	var rows_1: Array[int] = []
	for c in world_known.get_used_cells():
		if not rows_0.has(c.y) and not rows_1.has(c.y):
			rows_1.append(c.y)

	for r1 in rows_1:
		for r0 in rows_0:
			if r1 >= r0:
				push_error("F43 (b) failed: row %d of cell (0, 1) is not smaller than row %d of cell (0, 0)" % [r1, r0])
				_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
				return false

	# (c) focus_on_cell(0, 1).y < focus_on_cell(0, 0).y
	map_view.focus_on_cell(0, 0)
	var cam_pos_0: Vector2 = cam.position
	map_view.focus_on_cell(0, 1)
	var cam_pos_1: Vector2 = cam.position
	if not (cam_pos_1.y < cam_pos_0.y):
		push_error("F43 (c) failed: focus_on_cell(0, 1).y >= focus_on_cell(0, 0).y")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# -------------------------------------------------------------
	# 9. Landmark Atlas Coordinates & Enterable Tooltip (§10.8, Item 22)
	# -------------------------------------------------------------
	var roof_32_coords: Vector2i = map_view.get_atlas_coords(TileSynth2.TILE_ROOF, 32, 0)
	var wall_32_coords: Vector2i = map_view.get_atlas_coords(TileSynth2.TILE_WALL, 32, 0)
	var wall_40_coords: Vector2i = map_view.get_atlas_coords(TileSynth2.TILE_WALL, 40, 0)
	var door_32_coords: Vector2i = map_view.get_atlas_coords(TileSynth2.TILE_DOOR, 32, 0)

	if roof_32_coords.y == 0 or wall_32_coords.y == 0 or wall_40_coords.y == 0 or door_32_coords.y == 0:
		push_error("Landmark atlas coordinates lookup failed: roof=%s, wall32=%s, wall40=%s, door=%s" % [
			str(roof_32_coords), str(wall_32_coords), str(wall_40_coords), str(door_32_coords)
		])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# Verify tooltip logic for landmark sign
	map_view._landmark_names["Test Landmark"] = true
	var mock_tiles := PackedByteArray()
	mock_tiles.resize(32 * 32 * 3)
	mock_tiles.fill(0)
	# Put landmark sign at (col=5, row=5)
	var mock_sign_idx := (5 * 32 + 5) * 3
	mock_tiles[mock_sign_idx] = TileSynth2.TILE_SIGN
	mock_tiles[mock_sign_idx + 1] = 0 # variant 0 -> index in signs
	# Put landmark door at (col=6, row=5)
	var mock_door_idx := (5 * 32 + 6) * 3
	mock_tiles[mock_door_idx] = TileSynth2.TILE_DOOR
	mock_tiles[mock_door_idx + 1] = 32 # variant 32 -> landmark door

	map_view._landmarks_by_cell[Vector2i(10, 10)] = [{"name": "Test Landmark"}]
	map_view.get_lru_cache().put(Vector2i(10, 10), {
		"buf": mock_tiles,
		"signs": ["Test Landmark"],
		"reveal_state": 1
	})

	# 10. Item 25b / F61: the whole-city view finishes loading at zoom 1/16, even when its view extends past the
	#     store's coverage. FALSIFYING: on the pre-25b code the synthesis queue kept 64 requests and forgot the rest,
	#     so the cells it dropped stayed "requested" and pending_cell_count() never reached 0.
	for gx in range(-8, 18):
		for gy in range(-6, 16):
			DB.upsert_map_cell(gx, gy, 1, 0) # far more revealed cells than fit in the queue; the store covers only a few
	var o_default: Dictionary = _load_overview_at_one_sixteenth(MapViewScene, 0)
	print("map_view_test: overview 1/16 loaded %d cells in %.1f s" % [o_default["visible"], o_default["elapsed_sec"]])
	if o_default["visible"] <= SynthWorkerScript.MAX_QUEUED_REQUESTS:
		push_error("(25b) test fixture too small: only %d cells pending at the start (must exceed the %d-request queue)" % [o_default["visible"], SynthWorkerScript.MAX_QUEUED_REQUESTS])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	if o_default["cells"] + o_default["chunks"] != 0:
		push_error("(25b) overview at zoom 1/16 did not finish loading: %d cells and %d chunks still pending after %.1f s (%d were pending at the start)" % [o_default["cells"], o_default["chunks"], o_default["elapsed_sec"], o_default["visible"]])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# 10b. The same view with a cache far smaller than the view (a big window shows more cells than the 1024-cell
	#      synthesis cache holds). FALSIFYING: when a rendered cell whose cache entry was evicted is requested again,
	#      the worker keeps re-synthesizing the nearest cells and the farthest are never reached.
	var o_small: Dictionary = _load_overview_at_one_sixteenth(MapViewScene, 100)
	print("map_view_test: overview 1/16 with a 100-cell cache loaded %d cells in %.1f s" % [o_small["visible"], o_small["elapsed_sec"]])
	if o_small["cells"] + o_small["chunks"] != 0:
		push_error("(25b) overview at zoom 1/16 with a 100-cell synthesis cache did not finish loading: %d cells and %d chunks still pending after %.1f s (%d were pending at the start)" % [o_small["cells"], o_small["chunks"], o_small["elapsed_sec"], o_small["visible"]])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# 11. Item 25c / F63: steady-frame timeout when frame delivery halts after screenshot save.
	# FALSIFYING on old code: old code had no timer after screenshot save; setting _screenshot_saved
	# and delivering no frames never calls _harness_fail, so recorded_fails remains empty.
	var shot_view = MapViewScene.instantiate()
	add_child(shot_view)
	shot_view.set_map_data_dir("user://test/map_data")
	shot_view.setup_screenshot("/tmp/fake_shot.png", 1.0, 10)
	shot_view.screenshot_timeout_sec = 1.0
	var recorded_fails: Array[String] = []
	if "harness_fail_handler" in shot_view:
		shot_view.harness_fail_handler = func(msg: String):
			recorded_fails.append(msg)
	shot_view._screenshot_saved = true

	var start_ms := Time.get_ticks_msec()
	while recorded_fails.is_empty() and (Time.get_ticks_msec() - start_ms) < 3000:
		var elapsed_sec := float(Time.get_ticks_msec() - start_ms) / 1000.0
		if elapsed_sec >= shot_view.screenshot_timeout_sec:
			if shot_view.get("_steady_timer") != null:
				shot_view._steady_timer.emit_signal("timeout")
				break
		OS.delay_msec(10)

	var wait_duration := float(Time.get_ticks_msec() - start_ms) / 1000.0
	shot_view.queue_free()

	if recorded_fails.is_empty():
		push_error("(25c) steady frames timeout failed to call _harness_fail after %.2f s" % wait_duration)
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	var expected_msg := "[FAIL] screenshot harness: 0 of 120 steady frames after 1 s"
	if recorded_fails[0] != expected_msg:
		push_error("(25c) steady frames timeout message mismatch: expected '%s', got '%s'" % [expected_msg, recorded_fails[0]])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# 11b. If 120 steady frames have arrived, the timeout callback is a no-op:
	var completed_view = MapViewScene.instantiate()
	add_child(completed_view)
	completed_view.set_map_data_dir("user://test/map_data")
	completed_view.setup_screenshot("/tmp/fake_shot.png", 1.0, 10)
	completed_view.screenshot_timeout_sec = 1.0
	var noop_fails: Array[String] = []
	if "harness_fail_handler" in completed_view:
		completed_view.harness_fail_handler = func(msg: String):
			noop_fails.append(msg)
	completed_view._screenshot_saved = true
	completed_view._steady_frames_count = 120
	if completed_view.get("_steady_timer") != null:
		completed_view._steady_timer.emit_signal("timeout")
	completed_view.queue_free()

	if not noop_fails.is_empty():
		push_error("(25c) steady frames timeout should be no-op when 120 frames reached, but failed with: %s" % str(noop_fails))
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# 12. Item 33 (§14.2.5): StampBaseLayer (z=1), StampOverhangLayer (z=10), lawn under TILE_STAMP / stamp TILE_DOOR,
	#     and Sprite2D stamp rendering + cleanup.
	var stamp_base: Node2D = map_view.get_node_or_null("StampBaseLayer")
	var stamp_overhang: Node2D = map_view.get_node_or_null("StampOverhangLayer")
	var s_fog_layer: ColorRect = map_view.get_node_or_null("FogLayer")
	var s_overview_layer: Node2D = map_view.get_node_or_null("OverviewLayer")
	if stamp_base == null or stamp_overhang == null or stamp_base.z_index != 1 or stamp_overhang.z_index != 10 or not stamp_base.y_sort_enabled or not stamp_overhang.y_sort_enabled:
		push_error("(33/30) Stamp layers missing, wrong z_index, or y_sort_enabled false: base=%s overhang=%s" % [str(stamp_base), str(stamp_overhang)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	if s_fog_layer == null or s_fog_layer.z_index != 35 or s_overview_layer == null or s_overview_layer.z_index != 30:
		push_error("(33/63) FogLayer/OverviewLayer z_index mismatch: fog=%s overview=%s" % [str(s_fog_layer.z_index if s_fog_layer else -1), str(s_overview_layer.z_index if s_overview_layer else -1)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var grass_0_coords: Vector2i = map_view.get_atlas_coords(TileSynth2.TILE_GRASS, 0, 0)
	var stamp_15_coords: Vector2i = map_view.get_atlas_coords(TileSynth2.TILE_STAMP, 15, TileSynth2.STAMP_FLAG_SOLID)
	var stamp_door_coords: Vector2i = map_view.get_atlas_coords(TileSynth2.TILE_DOOR, 16, 15)
	if stamp_15_coords != grass_0_coords or stamp_door_coords != grass_0_coords:
		push_error("(33) Expected TILE_STAMP and stamp TILE_DOOR (mask>0) to map to TILE_GRASS (0,0) %s, got stamp=%s door=%s" % [str(grass_0_coords), str(stamp_15_coords), str(stamp_door_coords)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var stamp_test_tiles := PackedByteArray()
	stamp_test_tiles.resize(32 * 32 * 3)
	stamp_test_tiles.fill(0)
	DB.upsert_map_cell(12, 12, 1, 0)
	var c12_r0: int = (-12 - 1) * 32
	map_view.get_lru_cache().put(Vector2i(12, 12), {
		"buf": stamp_test_tiles,
		"signs": [],
		"stamps": [
			{"stamp_id": 15, "anchor_gx": 12 * 32 + 4, "anchor_gy": c12_r0 + 6, "w": 4, "h": 4},
			{"stamp_id": 42, "anchor_gx": 12 * 32 + 12, "anchor_gy": c12_r0 + 10, "w": 8, "h": 7}
		],
		"reveal_state": 1
	})
	map_view._render_cell(12, 12)
	if not map_view._cell_stamp_sprites.has(Vector2i(12, 12)):
		push_error("(33) _render_cell did not populate _cell_stamp_sprites for cell (12, 12)")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var cell_12_nodes: Array = map_view._cell_stamp_sprites[Vector2i(12, 12)]
	if cell_12_nodes.size() != 2:
		push_error("(33) Expected 2 Sprite2D nodes for house_s (1) + 8x7 ruined_block (1), got %d" % cell_12_nodes.size())
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view._clear_cell_stamps(Vector2i(12, 12))
	if map_view._cell_stamp_sprites.has(Vector2i(12, 12)):
		push_error("(33) _clear_cell_stamps did not remove _cell_stamp_sprites for cell (12, 12)")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# 13. Item 30 (§14.3.4, §14.3.5, F68 a, f): Cross-cell north-south seam & y-sort position/offset check
	var ns_stamp := {"stamp_id": 13, "anchor_gx": 14, "anchor_gy": -52, "w": 6, "h": 24}
	DB.upsert_map_cell(0, 0, 1, 0)
	DB.upsert_map_cell(0, 1, 1, 0)
	map_view.get_lru_cache().put(Vector2i(0, 0), {
		"buf": stamp_test_tiles, "signs": [], "stamps": [ns_stamp], "reveal_state": 1
	})
	map_view.get_lru_cache().put(Vector2i(0, 1), {
		"buf": stamp_test_tiles, "signs": [], "stamps": [ns_stamp], "reveal_state": 1
	})
	map_view._render_cell(0, 0)
	map_view._render_cell(0, 1)
	var c00_nodes: Array = map_view._cell_stamp_sprites.get(Vector2i(0, 0), [])
	var c01_nodes: Array = map_view._cell_stamp_sprites.get(Vector2i(0, 1), [])
	if c00_nodes.size() != 2 or c01_nodes.size() != 1:
		push_error("(30) Expected 2 slices in cell(0,0) (overhang ty=20 + base ty=21..23) and 1 overhang slice in cell(0,1) (ty=0..19), got %d and %d" % [c00_nodes.size(), c01_nodes.size()])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var sp_c01: Sprite2D = c01_nodes[0]
	var sp_c00_over: Sprite2D = c00_nodes[0]
	var sp_c00_base: Sprite2D = c00_nodes[1]
	# All 3 slices share the exact same y-sort foot position.y == (-52 + 24) * 32 == -896.0
	if not is_equal_approx(sp_c01.position.y, -896.0) or not is_equal_approx(sp_c00_over.position.y, -896.0) or not is_equal_approx(sp_c00_base.position.y, -896.0):
		push_error("(30) Cross-cell slices must share y-sort foot position.y=-896.0, got %f, %f, %f" % [sp_c01.position.y, sp_c00_over.position.y, sp_c00_base.position.y])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	# Verify seamless vertical continuation across cell boundary y = -32 * 32 = -1024.0
	var c01_bottom_y: float = sp_c01.position.y + sp_c01.offset.y * sp_c01.scale.y + sp_c01.region_rect.size.y * sp_c01.scale.y
	var c00_top_y: float = sp_c00_over.position.y + sp_c00_over.offset.y * sp_c00_over.scale.y
	if not is_equal_approx(c01_bottom_y, -1024.0) or not is_equal_approx(c00_top_y, -1024.0):
		push_error("(30) North-south seam gap between cell(0,1) bottom (%f) and cell(0,0) top (%f)" % [c01_bottom_y, c00_top_y])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view._clear_cell_stamps(Vector2i(0, 0))
	map_view._clear_cell_stamps(Vector2i(0, 1))

	# 14. Item 42 (§6.3) + Item 77 (F92): Two-block-tall (1x2) transparent tree base (TreeBaseKnown/Cleared, z=0 over ground)
	#     and canopy overhang layer (TreeTopKnown/Cleared, z=2 above sprites)
	var tree_base_known := map_view.get_node_or_null("TreeBaseKnown") as TileMapLayer
	var tree_base_cleared := map_view.get_node_or_null("TreeBaseCleared") as TileMapLayer
	var tree_top_known := map_view.get_node_or_null("TreeTopKnown") as TileMapLayer
	var tree_top_cleared := map_view.get_node_or_null("TreeTopCleared") as TileMapLayer
	if tree_base_known == null or tree_base_cleared == null or tree_base_known.z_index != 0 or tree_base_cleared.z_index != 0:
		push_error("(77) TreeBaseKnown / TreeBaseCleared missing or wrong z_index: known=%s cleared=%s" % [str(tree_base_known), str(tree_base_cleared)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	if tree_top_known == null or tree_top_cleared == null or tree_top_known.z_index != 2 or tree_top_cleared.z_index != 2:
		push_error("(42) TreeTopKnown / TreeTopCleared missing or wrong z_index: known=%s cleared=%s" % [str(tree_top_known), str(tree_top_cleared)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var tree_test_tiles := PackedByteArray()
	tree_test_tiles.resize(32 * 32 * 3)
	tree_test_tiles.fill(0)
	var tree_idx := (10 * 32 + 8) * 3
	tree_test_tiles[tree_idx] = TileSynth2.TILE_TREE
	tree_test_tiles[tree_idx + 1] = 0 # tree_round (row 6)
	tree_test_tiles[tree_idx + 2] = 13 # mask 13 -> col (13 & 7) = 5 on base, col 5 + 8 = 13 on canopy
	DB.upsert_map_cell(14, 14, 1, 0)
	map_view.get_lru_cache().put(Vector2i(14, 14), {
		"buf": tree_test_tiles, "signs": [], "stamps": [], "reveal_state": 1
	})
	map_view._render_cell(14, 14)
	var tree_st: Vector2i = map_view._screen_tile(14, 14, 8, 10)
	var tree_top_st: Vector2i = tree_st + Vector2i(0, -1)
	var got_ground_tree: Vector2i = world_known.get_cell_atlas_coords(tree_st)
	var got_base_tree: Vector2i = tree_base_known.get_cell_atlas_coords(tree_st)
	var got_top_tree: Vector2i = tree_top_known.get_cell_atlas_coords(tree_top_st)
	if got_ground_tree != Vector2i(0, 1) or got_base_tree != Vector2i(5, 6) or got_top_tree != Vector2i(13, 6):
		push_error("(42/77) Expected TILE_TREE (v=0, m=13) to place grass (0,1) on WorldKnown, base (5,6) on TreeBaseKnown, and canopy (13,6) on TreeTopKnown; got ground=%s base=%s top=%s" % [str(got_ground_tree), str(got_base_tree), str(got_top_tree)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view._unrender_cell(14, 14)
	if tree_base_known.get_cell_atlas_coords(tree_st) != Vector2i(-1, -1) or tree_top_known.get_cell_atlas_coords(tree_top_st) != Vector2i(-1, -1):
		push_error("(42/77) _unrender_cell did not erase tree base/canopy tiles")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# 15. Item 48b (§4.2 step 3): Zoom 0.5 is a tile zoom (not flat-colour overview)
	var has_half_zoom := false
	for z_step in map_view.ZOOM_STEPS:
		if is_equal_approx(float(z_step), 0.5):
			has_half_zoom = true
			break
	if not has_half_zoom:
		push_error("(48b) ZOOM_STEPS missing 0.5: got %s" % str(map_view.ZOOM_STEPS))
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view._set_zoom_step(0.5)
	if overview_layer.visible or not world_known.visible or not world_cleared.visible or not stamp_base.visible or not stamp_overhang.visible:
		push_error("(48b) Zoom 0.5 must show tile and stamp layers (not overview): overview=%s known=%s cleared=%s" % [str(overview_layer.visible), str(world_known.visible), str(world_cleared.visible)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var z05_tiles := PackedByteArray()
	z05_tiles.resize(32 * 32 * 3)
	z05_tiles.fill(0)
	z05_tiles[0] = TileSynth2.TILE_PATH
	DB.upsert_map_cell(15, 15, 1, 0)
	map_view.get_lru_cache().put(Vector2i(15, 15), {
		"buf": z05_tiles, "signs": [], "stamps": [], "reveal_state": 1
	})
	map_view._render_cell(15, 15)
	var z05_st: Vector2i = map_view._screen_tile(15, 15, 0, 0)
	if world_known.get_cell_atlas_coords(z05_st) == Vector2i(-1, -1):
		push_error("(48b) Zoom 0.5 failed to blit tiles into WorldKnown at %s" % str(z05_st))
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view._unrender_cell(15, 15)
	map_view._set_zoom_step(0.25)
	if not overview_layer.visible or world_known.visible:
		push_error("(58) Street-accurate mode at zoom 0.25 must stay overview: overview=%s known=%s" % [str(overview_layer.visible), str(world_known.visible)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view._set_zoom_step(1.0)

	# 16. Item 48b (§4.1, §4.2, §4.3, §9): Worker's two paths (caricature vs store),
	#     fog outside blocks, focus_on_area + BackToCampButton, and --area refusal checks.
	var repo_root := ProjectSettings.globalize_path("res://").simplify_path().get_base_dir()
	var bad_area_no_demo: Dictionary = ScreenshotConfig.parse_args(
		["--screenshot=/tmp/out_test.png", "--area=camp:washington-dc"], false, repo_root
	)
	if bad_area_no_demo.get("ok", true) or int(bad_area_no_demo.get("exit_code", 0)) != 2 or str(bad_area_no_demo.get("error", "")) != "[FAIL] --area needs --demo":
		push_error("(48b) --area without --demo should exit 2 with '[FAIL] --area needs --demo', got %s" % str(bad_area_no_demo))
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var bad_area_unknown: Dictionary = ScreenshotConfig.parse_args(
		["--demo", "--screenshot=/tmp/out_test.png", "--area=hood:washington-dc:no-such-hood"], false, repo_root
	)
	if bad_area_unknown.get("ok", true) or int(bad_area_unknown.get("exit_code", 0)) != 2 or str(bad_area_unknown.get("error", "")) != "[FAIL] unknown area hood:washington-dc:no-such-hood":
		push_error("(48b) --area with unknown id should exit 2 with '[FAIL] unknown area ...', got %s" % str(bad_area_unknown))
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# Record store-path worker bytes for cell (4, 4) before opening caricature mode
	var store_res_before: Dictionary = worker.request_cell_sync(Vector2i(4, 4), false, 1, false)
	var store_tiles_before: PackedByteArray = store_res_before.get("tiles", PackedByteArray())
	if store_tiles_before.size() != 32 * 32 * 3:
		push_error("(48b) Expected 3072 store-path bytes for (4, 4), got %d" % store_tiles_before.size())
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	Neighbourhoods.set_config_path_for_tests("res://tests/fixtures/neighbourhoods_fixture.json")
	var fix_area: Dictionary = Neighbourhoods.area("hood:fixture-city:north-end")
	var fix_raw: Dictionary = CaricatureMap.load_map("res://tests/fixtures/caricature_fixture_map.json")
	var fix_compiled: Dictionary = CaricatureMap.compile(fix_area, fix_raw)
	if not bool(fix_compiled.get("ok", false)):
		push_error("(48b) Fixture caricature map failed to compile: %s" % str(fix_compiled.get("errors", [])))
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var fix_cell: Vector2i = fix_compiled["origin"]
	var expected_cari_cell: Dictionary = CaricatureMap.cell_result(fix_compiled, fix_cell, fix_area)

	# Test worker's two paths directly with identical store & waypost state (§4.1, §9):
	var direct_cari_cells: Dictionary = {}
	for dy in range(int(fix_compiled["rows"])):
		for dx in range(int(fix_compiled["cols"])):
			direct_cari_cells[Vector2i(fix_cell.x + dx, fix_cell.y + dy)] = {
				"compiled": fix_compiled,
				"area": fix_area
			}
	worker.set_caricature(direct_cari_cells)

	var worker_cari_res: Dictionary = worker.request_cell_sync(fix_cell, false, 1, false)
	var got_cari_tiles: PackedByteArray = worker_cari_res.get("tiles", PackedByteArray())
	var exp_cari_tiles: PackedByteArray = expected_cari_cell.get("tiles", PackedByteArray())
	if got_cari_tiles != exp_cari_tiles:
		push_error("(48b) Worker caricature path bytes for %s did not match CaricatureMap.cell_result" % str(fix_cell))
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	var worker_store_after: Dictionary = worker.request_cell_sync(Vector2i(4, 4), false, 1, false)
	var got_store_after: PackedByteArray = worker_store_after.get("tiles", PackedByteArray())
	if got_store_after != store_tiles_before:
		push_error("(48b) Non-caricature cell (4, 4) changed when caricature cells were registered on worker")
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	map_view.force_caricature_area("hood:fixture-city:north-end")
	if not map_view.load_place("city:fixture-city", false):
		push_error("(48b) load_place failed for forced caricature fixture city")
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# Cell (4, 4) is revealed in map_cell (state 1), but outside caricature blocks -> treated as fog (0)
	if map_view._caricature_reveal_state(Vector2i(4, 4)) != 0 or not map_view._is_cell_hidden(4, 4):
		push_error("(48b) Revealed cell (4, 4) outside caricature blocks must report fog (0 / hidden)")
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# Item 50 falsifier (§7.4): With map_cell reveal_state 1 written for every cell of
	# hood:fixture-city:north-end (6..7, 6..7) and NO neighbourhood_state row,
	# the map view must draw it as fog (0), NOT known grey, and _is_cell_hidden must be true.
	var north_end_cells := [Vector2i(6, 6), Vector2i(7, 6), Vector2i(6, 7), Vector2i(7, 7)]
	for nec in north_end_cells:
		DB.upsert_map_cell(nec.x, nec.y, 1)
	map_view._set_zoom_step(1.0)
	map_view.focus_on_area("hood:fixture-city:north-end", true)
	var wait_50_start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wait_50_start < 5000:
		map_view._process(0.0)
		if map_view.pending_cell_count() == 0:
			break
		OS.delay_msec(5)
	map_view._process(0.0)

	var known_tiles_locked := 0
	for nec in north_end_cells:
		for ty_k in 32:
			for tx_k in 32:
				if map_view._world_known.get_cell_source_id(map_view._screen_tile(nec.x, nec.y, tx_k, ty_k)) != -1:
					known_tiles_locked += 1

	for nec in north_end_cells:
		var crs: int = map_view._caricature_reveal_state(nec)
		var hidden_flag: bool = map_view._is_cell_hidden(nec.x, nec.y)
		if crs != 0 or not hidden_flag or known_tiles_locked > 0:
			push_error(
				"(50) [falsifier] Locked neighbourhood cell %s with map_cell=1 and no neighbourhood_state row drew in grey instead of fog: _caricature_reveal_state=%d _is_cell_hidden=%s known_tiles=%d" % [
					str(nec), crs, str(hidden_flag), known_tiles_locked
				]
			)
			Neighbourhoods.set_config_path_for_tests("")
			_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
			return false

	# After NeighbourhoodProgress.open, the same cells draw as known (1) (§9)
	var open_ne_res := NeighbourhoodProgress.open(DB, "hood:fixture-city:north-end")
	if not bool(open_ne_res.get("ok", false)):
		push_error("(50) NeighbourhoodProgress.open failed for hood:fixture-city:north-end: %s" % str(open_ne_res))
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	map_view._process(0.0)
	var wait_50_open := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wait_50_open < 5000:
		map_view._process(0.0)
		if map_view.pending_cell_count() == 0:
			break
		OS.delay_msec(5)
	map_view._process(0.0)

	var known_tiles_opened := 0
	for nec2 in north_end_cells:
		if map_view._caricature_reveal_state(nec2) != 1 or map_view._is_cell_hidden(nec2.x, nec2.y):
			push_error("(50) Opened neighbourhood cell %s did not transition to reveal_state 1 / unhidden" % str(nec2))
			Neighbourhoods.set_config_path_for_tests("")
			_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
			return false
		for ty_k2 in 32:
			for tx_k2 in 32:
				if map_view._world_known.get_cell_source_id(map_view._screen_tile(nec2.x, nec2.y, tx_k2, ty_k2)) != -1:
					known_tiles_opened += 1
	if known_tiles_opened != 4096:
		push_error("(50) Expected 4096 known tiles drawn after opening north-end, got %d" % known_tiles_opened)
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	map_view.focus_on_area("hood:fixture-city:north-end", true)
	var back_btn := map_view.get_node_or_null("AttributionUI/BackToCampButton") as Button
	var board_btn := map_view.get_node_or_null("AttributionUI/BoardButton") as Button
	var ret_btn := map_view.get_node_or_null("AttributionUI/ReturnHomeButton") as Button
	if back_btn == null or board_btn == null or not back_btn.visible or board_btn.visible or ret_btn.visible:
		push_error("(48b) In caricature neighbourhood, BackToCampButton must be visible and ReturnHome/Board hidden")
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view._on_back_to_camp_pressed()
	if not ret_btn.visible or back_btn.visible or not board_btn.visible:
		push_error("(50) After BackToCamp, ReturnHomeButton and BoardButton must be visible and BackToCamp hidden")
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# Decision 58 falsifier: in caricature mode, zoom 0.25 draws tiles & stamps (not flat overview) so 160x128 fits whole
	map_view._set_zoom_step(0.25)
	if overview_layer.visible or not world_known.visible or not world_cleared.visible or not stamp_base.visible or not stamp_overhang.visible:
		push_error("(58) [falsifier] Caricature mode at zoom 0.25 must show tile and stamp layers (not overview): overview=%s known=%s stamp_base=%s" % [str(overview_layer.visible), str(world_known.visible), str(stamp_base.visible)])
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view._set_zoom_step(0.125)
	if not overview_layer.visible or world_known.visible:
		push_error("(58) Caricature mode at zoom 0.125 must show overview: overview=%s known=%s" % [str(overview_layer.visible), str(world_known.visible)])
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view._set_zoom_step(1.0)

	# Item 53 (§10.7, §10.12): on caricature_routes_fixture_roster.json, leg cells take their route's state
	# (fog at no row, known at 1, cleared at 2), 2x2 camp keeps camp HUD across all 4 cells, and --area accepts a leg id.
	Neighbourhoods.set_config_path_for_tests("res://tests/fixtures/caricature_routes_fixture_roster.json")
	var repo_root_mv := ProjectSettings.globalize_path("res://").simplify_path().get_base_dir()
	var leg_arg_res: Dictionary = ScreenshotConfig.parse_args(
		["--demo", "--screenshot=/tmp/out_leg.png", "--area=route:fixture-city:harbor-road#1", "--zoom=0.25"],
		false,
		repo_root_mv
	)
	if not bool(leg_arg_res.get("ok", false)) or str(leg_arg_res.get("area", "")) != "route:fixture-city:harbor-road#1":
		push_error("(53) ScreenshotConfig.parse_args failed to accept leg id in --area: %s" % str(leg_arg_res))
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	DB.execute_query("DELETE FROM neighbourhood_state;")
	DB.execute_query("DELETE FROM map_cell;")
	if not map_view.load_place("city:fixture-city", true):
		push_error("(53) load_place failed on caricature_routes_fixture_roster.json")
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# Item 78 (Decision 81): while walking in camp, ReturnHome/Board/BackToCamp stay hidden;
	# in camera-pan mode (walk mode disabled), camp's 2x2 north-east cell keeps ReturnHome/Board visible.
	if ret_btn.visible or board_btn.visible or back_btn.visible or not map_view.can_return_home():
		push_error("(78) Walking in 2x2 camp must hide ReturnHome/Board/BackToCamp while keeping can_return_home(): ret=%s board=%s back=%s" % [str(ret_btn.visible), str(board_btn.visible), str(back_btn.visible)])
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view.disable_walk_mode()
	var camp_rf_orig := Neighbourhoods.block_origin(Neighbourhoods.area("camp:fixture-city"))
	map_view.focus_on_cell(camp_rf_orig.x + 1, camp_rf_orig.y + 1)
	if not ret_btn.visible or not board_btn.visible or back_btn.visible:
		push_error("(53) 2x2 camp north-east cell did not keep ReturnHome/Board visible in camera mode: ret=%s board=%s back=%s" % [str(ret_btn.visible), str(board_btn.visible), str(back_btn.visible)])
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	var leg_cells := Neighbourhoods.block_cells(Neighbourhoods.area("route:fixture-city:harbor-road#1"))
	for lc in leg_cells:
		if map_view._caricature_reveal_state(lc) != 0 or not map_view._is_cell_hidden(lc.x, lc.y):
			push_error("(53) Locked route leg cell %s should be fog (0 / hidden)" % str(lc))
			Neighbourhoods.set_config_path_for_tests("")
			_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
			return false

	DB.upsert_neighbourhood_state("route:fixture-city:harbor-road", "city:fixture-city", 1, "route", 1000)
	map_view.focus_on_area("route:fixture-city:harbor-road#1", true)
	var wait_53_leg := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wait_53_leg < 5000:
		map_view._process(0.0)
		if map_view.pending_cell_count() == 0:
			break
		OS.delay_msec(5)
	map_view._process(0.0)

	var leg_known_tiles := 0
	for lc2 in leg_cells:
		if map_view._caricature_reveal_state(lc2) != 1 or map_view._is_cell_hidden(lc2.x, lc2.y):
			push_error("(53) Open route (state=1) leg cell %s did not take route state 1 (known)" % str(lc2))
			Neighbourhoods.set_config_path_for_tests("")
			_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
			return false
		for ty_l in 32:
			for tx_l in 32:
				if map_view._world_known.get_cell_source_id(map_view._screen_tile(lc2.x, lc2.y, tx_l, ty_l)) != -1:
					leg_known_tiles += 1
	if leg_known_tiles != 2048:
		push_error("(53) Expected 2048 known tiles on 1x2 open route leg, got %d" % leg_known_tiles)
		Neighbourhoods.set_config_path_for_tests("")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	DB.upsert_neighbourhood_state("route:fixture-city:harbor-road", "city:fixture-city", 2, "route", 1001)
	for lc3 in leg_cells:
		if map_view._caricature_reveal_state(lc3) != 2:
			push_error("(53) Walked route (state=2) leg cell %s did not take route state 2 (cleared)" % str(lc3))
			Neighbourhoods.set_config_path_for_tests("")
			_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
			return false

	Neighbourhoods.set_config_path_for_tests("")

	# 17. Decision 72 (Item 63): Caricature Option C fog — town clear, route mist 10..34%, grey bank 2 tiles past edge, 0 edge fog on open seam
	DB.query_rows("DELETE FROM neighbourhood_state;")
	DB.upsert_neighbourhood_state("hood:washington-dc:georgetown", "city:washington-dc", 2, "hood", 2000)
	if not map_view.load_place("city:washington-dc", false):
		push_error("(63) Failed to load city:washington-dc for fog verification")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view.focus_on_area("hood:washington-dc:georgetown", true)
	map_view._sync_fog_field()
	var gt_comp: Dictionary = map_view._caricature_compiled_by_area["hood:washington-dc:georgetown"]
	var gt_orig: Vector2i = gt_comp["origin"]
	var gt_rows: int = int(gt_comp["rows"])
	var gt_gx0: int = gt_orig.x * 32
	var gt_gy0: int = (-(gt_orig.y + gt_rows - 1) - 1) * 32

	# 17a: 2 tiles past Georgetown east fog edge -> grey within [92..168, 96..172, 110..184]
	var f_past: Dictionary = map_view.evaluate_fog_at_tile(Vector2(float(gt_gx0 + 130) + 0.5, float(gt_gy0 + 95) + 0.5), 1.5)
	var cp: Color = f_past["color"]
	var pr := int(round(cp.r * 255.0))
	var pg := int(round(cp.g * 255.0))
	var pb := int(round(cp.b * 255.0))
	if not bool(f_past["outside"]) or pr < 92 or pr > 168 or pg < 96 or pg > 172 or pb < 110 or pb > 184:
		push_error("(63) 2 tiles past fog edge expected grey in [92..168,96..172,110..184], got (%d,%d,%d) %s" % [pr, pg, pb, str(f_past)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# 17b: Every Georgetown town-part tile > 9 tiles from a fog edge has opacity == 0
	var gt_town: Array = gt_comp["town"][0]
	var tx0: int = int(gt_town[0])
	var ty0: int = int(gt_town[1])
	var tx1: int = tx0 + int(gt_town[2])
	var ty1: int = ty0 + int(gt_town[3])
	for ty_s in range(ty0, ty1, 3):
		for tx_s in range(tx0, tx1, 3):
			if tx_s < 10 or tx_s > 117 or ty_s < 10 or ty_s > 117:
				continue
			var f_t: Dictionary = map_view.evaluate_fog_at_tile(Vector2(float(gt_gx0 + tx_s) + 0.5, float(gt_gy0 + ty_s) + 0.5), 2.0)
			if float(f_t["alpha"]) > 0.0001:
				push_error("(63) Town tile (%d,%d) > 9 from edge should have 0 fog opacity, got %s" % [tx_s, ty_s, str(f_t)])
				_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
				return false

	# 17c: Route ground >= 5 tiles from town part and >= 9 tiles from fog edge has opacity in 10..34%
	for rx_s in [40, 60, 92, 108]:
		for ry_s in [88, 102, 113]:
			var f_r: Dictionary = map_view.evaluate_fog_at_tile(Vector2(float(gt_gx0 + rx_s) + 0.5, float(gt_gy0 + ry_s) + 0.5), 3.0)
			var ra: float = float(f_r["alpha"])
			if ra < 0.10 or ra > 0.3401 or float(f_r["a_edge"]) > 0.0001:
				push_error("(63) Route ground (%d,%d) expected opacity in [0.10, 0.34] with 0 edge fog, got %s" % [rx_s, ry_s, str(f_r)])
				_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
				return false

	# 17d: Open seam (Georgetown S@78 <-> open Potomac Riverfront N@14) has 0 edge fog within 9 tiles of seam
	DB.upsert_neighbourhood_state("hood:washington-dc:lincoln-memorial", "city:washington-dc", 2, "hood", 2001)
	DB.upsert_neighbourhood_state("route:washington-dc:potomac-riverfront", "city:washington-dc", 2, "route", 2001)
	map_view._fog_dirty = true
	map_view._sync_fog_field()
	for dy_s in range(-8, 9):
		var f_seam: Dictionary = map_view.evaluate_fog_at_tile(Vector2(float(gt_gx0 + 79) + 0.5, float(gt_gy0 + 128 + dy_s) + 0.5), 1.0)
		if float(f_seam["a_edge"]) > 0.0001:
			push_error("(63) Open seam dy=%d expected 0 edge fog, got %s" % [dy_s, str(f_seam)])
			_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
			return false

	# 18. S2 (Decision 76): Ground under every DC landmark cell is the map file's own ground (e.g. plaza under Capitol), not plain grass
	var s2_checked := 0
	var s2_mismatches := 0
	var s2_sample := ""
	var grass_coord: Vector2i = map_view.get_atlas_coords(TileSynth2.TILE_GRASS, 0, 0)
	for a_var_s2 in Neighbourhoods.areas_of("city:washington-dc"):
		var a_s2: Dictionary = a_var_s2
		var aid_s2 := str(a_s2.get("id", ""))
		if not map_view._caricature_compiled_by_area.has(aid_s2):
			continue
		var comp_s2: Dictionary = map_view._caricature_compiled_by_area[aid_s2]
		var placed_s2: Array = comp_s2.get("placed_objects", [])
		var has_lm := false
		for po_v in placed_s2:
			var po_d: Dictionary = po_v
			var sid_s2 := int(po_d.get("stamp_id", 0))
			if str(TileSynth2.get_stamp_def(sid_s2).get("kind", "")) == "landmark":
				has_lm = true
				break
		if not has_lm:
			continue
		DB.upsert_neighbourhood_state(aid_s2, "city:washington-dc", 2, "hood", 2002)
		var raw_map_s2: Dictionary = CaricatureMap.load_map(CaricatureMap.resolve_map_path(str(a_s2.get("map", ""))))
		var raw_rows_s2: Array = raw_map_s2.get("rows", [])
		var orig_s2: Vector2i = comp_s2["origin"]
		var rows_s2: int = int(comp_s2["rows"])
		var w_s2: int = int(comp_s2["w"])
		var cls_s2: PackedByteArray = comp_s2["class"]
		var var_s2: PackedByteArray = comp_s2["variant"]
		var mask_s2: PackedByteArray = comp_s2["mask"]
		var rendered_cells: Dictionary = {}
		for po_v in placed_s2:
			var po_d: Dictionary = po_v
			var sid_s2 := int(po_d.get("stamp_id", 0))
			var sdef_s2 := TileSynth2.get_stamp_def(sid_s2)
			if str(sdef_s2.get("kind", "")) != "landmark":
				continue
			var ox_s2: int = int(po_d.get("x", 0))
			var oy_s2: int = int(po_d.get("y", 0))
			var ow_s2: int = int(po_d.get("w", 0))
			var oh_s2: int = int(po_d.get("h", 0))
			for ty_s2 in range(oh_s2):
				for tx_s2 in range(ow_s2):
					var mx := ox_s2 + tx_s2
					var my := oy_s2 + ty_s2
					var midx := my * w_s2 + mx
					var c_tile: int = cls_s2[midx]
					if c_tile != TileSynth2.TILE_STAMP and c_tile != TileSynth2.TILE_DOOR:
						continue
					var c_sid: int = var_s2[midx] if c_tile == TileSynth2.TILE_STAMP else mask_s2[midx]
					if c_sid != sid_s2:
						continue
					var cell_s2 := Vector2i(orig_s2.x + int(mx / 32), orig_s2.y + rows_s2 - 1 - int(my / 32))
					if not rendered_cells.has(cell_s2):
						map_view._render_cell(cell_s2.x, cell_s2.y)
						rendered_cells[cell_s2] = true
					var lx := mx % 32
					var ly := my % 32
					var st_s2: Vector2i = map_view._screen_tile(cell_s2.x, cell_s2.y, lx, ly)
					var got_coord: Vector2i = world_cleared.get_cell_atlas_coords(st_s2)
					var r_ch: String = str(raw_rows_s2[my])[mx]
					var expected_cls: int = int((CaricatureMap.TERRAIN_MAP.get(r_ch, {"cls": TileSynth2.TILE_GRASS}) as Dictionary).get("cls", TileSynth2.TILE_GRASS))
					var c_item_s2: Dictionary = map_view.get_lru_cache().get_item(cell_s2)
					var u_buf_s2: PackedByteArray = c_item_s2.get("under_buf", PackedByteArray())
					var lidx_s2: int = (ly * 32 + lx) * 3
					var expected_coord: Vector2i = map_view.get_atlas_coords(expected_cls, 0, 0)
					if u_buf_s2.size() == 32 * 32 * 3:
						expected_coord = map_view.get_atlas_coords(u_buf_s2[lidx_s2], u_buf_s2[lidx_s2 + 1], u_buf_s2[lidx_s2 + 2])
					s2_checked += 1
					var grass_r0: int = int(map_view.get_atlas_coords(TileSynth2.TILE_GRASS, 0, 0).y)
					var grass_r1: int = int(map_view.get_atlas_coords(TileSynth2.TILE_GRASS, 1, 0).y)
					var grass_r2: int = int(map_view.get_atlas_coords(TileSynth2.TILE_GRASS, 2, 0).y)
					var got_is_grass := (got_coord.y == grass_r0 or got_coord.y == grass_r1 or got_coord.y == grass_r2)
					if got_coord != expected_coord or (expected_cls != TileSynth2.TILE_GRASS and got_is_grass):
						s2_mismatches += 1
						if s2_sample.is_empty():
							s2_sample = "%s %s (%d,%d) raw='%s' expected=%s got=%s" % [aid_s2, str(sdef_s2.get("id", "")), mx, my, r_ch, str(expected_coord), str(got_coord)]
	if s2_checked == 0 or s2_mismatches > 0:
		push_error("(S2) Landmark ground check failed: checked=%d mismatches=%d first=%s" % [s2_checked, s2_mismatches, s2_sample])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false

	# Decision 77: S2 ground layer must ONLY be built for cells holding a landmark or prop stamp.
	var ma_area_s2: Dictionary = Neighbourhoods.area("route:washington-dc:massachusetts-avenue#1")
	if map_view._caricature_compiled_by_area.has("route:washington-dc:massachusetts-avenue#1"):
		var ma_comp_s2: Dictionary = map_view._caricature_compiled_by_area["route:washington-dc:massachusetts-avenue#1"]
		var ma_orig_s2: Vector2i = ma_comp_s2["origin"]
		var ma_res_s2: Dictionary = CaricatureMap.cell_result(ma_comp_s2, ma_orig_s2, ma_area_s2)
		var ma_under_s2: PackedByteArray = ma_res_s2.get("under_tiles", PackedByteArray())
		if not ma_under_s2.is_empty():
			push_error("(S2) Non-landmark cell on massachusetts-avenue#1 built unexpected under_tiles (%d bytes)" % ma_under_s2.size())
			_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
			return false

	# 19. Item 228: See-through '.' cells inside a landmark box over water draw clean under_tiles water (no shore rims);
	# tiles outside every box stay untouched.
	var box_fixture_roster := "res://tests/fixtures/neighbourhoods_fixture.json"
	var box_fixture_map := "res://tests/fixtures/caricature_fixture_map.json"
	var box_raw := CaricatureMap.load_map(box_fixture_map)
	if box_raw.is_empty():
		push_error("(228) Failed to load fixture map for Item 228 check")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var box_rows: Array = box_raw["rows"]
	var water_17 := "~~~~~~~~~~~~~~~~~"
	for by in range(14, 23):
		var br := str(box_rows[by])
		box_rows[by] = br.substr(0, 15) + water_17 + br.substr(32)
	var box_objs: Array = []
	for vo in box_raw["objects"]:
		var od: Dictionary = vo
		var os := str(od.get("stamp", ""))
		if os == "decal_boulder" or os == "decal_rubble" or os == "decal_weeds":
			continue
		if os == "parthenon":
			od["at"] = [20, 18]
		box_objs.append(od)
	box_raw["objects"] = box_objs
	Neighbourhoods.set_config_path_for_tests(box_fixture_roster)
	CaricatureMap.set_test_map_override(box_fixture_map, box_raw)
	DB.upsert_neighbourhood_state("hood:fixture-city:north-end", "city:fixture-city", 2, "hood", 3001)
	map_view.force_caricature_area("hood:fixture-city:north-end")
	if not map_view.load_place("city:fixture-city", false):
		CaricatureMap.clear_test_map_overrides()
		Neighbourhoods.set_config_path_for_tests("")
		push_error("(228) load_place failed for Item 228 fixture map")
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	map_view._render_cell(6, 7)
	var box_item: Dictionary = map_view.get_lru_cache().get_item(Vector2i(6, 7))
	var box_t_buf: PackedByteArray = box_item.get("buf", PackedByteArray())
	var box_u_buf: PackedByteArray = box_item.get("under_buf", PackedByteArray())
	var box_mask: PackedByteArray = box_item.get("under_box_mask", PackedByteArray())
	var plain_water_idx := (16 * 32 + 17) * 3
	var plain_water_coord: Vector2i = map_view.get_tile_atlas_coords(box_t_buf, box_u_buf, plain_water_idx)
	var gap_idx := (18 * 32 + 20) * 3
	var gap_coord: Vector2i = map_view.get_tile_atlas_coords(box_t_buf, box_u_buf, gap_idx, box_mask) if box_item.has("under_box_mask") else map_view.get_tile_atlas_coords(box_t_buf, box_u_buf, gap_idx)
	if gap_coord != plain_water_coord:
		CaricatureMap.clear_test_map_overrides()
		Neighbourhoods.set_config_path_for_tests("")
		push_error("(228) See-through '.' cell inside landmark box over water expected plain water %s, got %s" % [str(plain_water_coord), str(gap_coord)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var gap_st: Vector2i = map_view._screen_tile(6, 7, 20, 18)
	var gap_rendered: Vector2i = world_cleared.get_cell_atlas_coords(gap_st)
	if gap_rendered != plain_water_coord:
		CaricatureMap.clear_test_map_overrides()
		Neighbourhoods.set_config_path_for_tests("")
		push_error("(228) Rendered '.' cell inside landmark box expected plain water %s, got %s" % [str(plain_water_coord), str(gap_rendered)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	var out_idx := (14 * 32 + 15) * 3
	var out_raw: Vector2i = map_view.get_atlas_coords(box_t_buf[out_idx], box_t_buf[out_idx + 1], box_t_buf[out_idx + 2])
	var out_coord: Vector2i = map_view.get_tile_atlas_coords(box_t_buf, box_u_buf, out_idx, box_mask) if box_item.has("under_box_mask") else map_view.get_tile_atlas_coords(box_t_buf, box_u_buf, out_idx)
	var out_rendered: Vector2i = world_cleared.get_cell_atlas_coords(map_view._screen_tile(6, 7, 15, 14))
	if out_coord == plain_water_coord or out_coord != out_raw or out_rendered != out_raw:
		CaricatureMap.clear_test_map_overrides()
		Neighbourhoods.set_config_path_for_tests("")
		push_error("(228) Water shore tile outside box changed: plain=%s raw=%s got=%s rendered=%s" % [str(plain_water_coord), str(out_raw), str(out_coord), str(out_rendered)])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	if box_mask.size() != 1024 or box_u_buf.size() != 3072:
		CaricatureMap.clear_test_map_overrides()
		Neighbourhoods.set_config_path_for_tests("")
		push_error("(228) Expected 1024-byte under_box_mask and 3072-byte under_buf, got %d / %d" % [box_mask.size(), box_u_buf.size()])
		_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
		return false
	if map_view.get_synth_worker() != null and map_view.get_synth_worker().is_running():
		var sw_box: Dictionary = map_view.get_synth_worker().request_cell_sync(Vector2i(6, 7), false, 2, false)
		if sw_box.get("under_box_mask", PackedByteArray()) != box_mask:
			CaricatureMap.clear_test_map_overrides()
			Neighbourhoods.set_config_path_for_tests("")
			push_error("(228) SynthWorker.request_cell_sync under_box_mask mismatch")
			_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
			return false
	CaricatureMap.clear_test_map_overrides()
	Neighbourhoods.set_config_path_for_tests("")

	# 20. Decision 175: an ordinary building on a paved street stands on the paving (its door too). On grass nothing changes.
	var on := PackedByteArray([TileSynth2.TILE_STAMP, 215, 0, TileSynth2.TILE_DOOR, 0, 215])
	for ground in [TileSynth2.TILE_PLAZA, TileSynth2.TILE_ROAD, TileSynth2.TILE_PATH, TileSynth2.TILE_GRASS]:
		var below := PackedByteArray()
		for i in range(2):
			below.append_array(PackedByteArray([ground, 0, 255]))
		var paved: Vector2i = map_view.get_atlas_coords(ground, 0, 255)
		for i in range(2):
			var plain: Vector2i = map_view.get_atlas_coords(on[i * 3], on[i * 3 + 1], on[i * 3 + 2])
			var want := paved if ground != TileSynth2.TILE_GRASS else plain
			var drawn: Vector2i = map_view.get_tile_atlas_coords(on, below, i * 3)
			if drawn != want or (ground != TileSynth2.TILE_GRASS and paved == plain):
				push_error("(175) ground %d under tile %d: drew %s, want %s (paving %s, without the rule %s)" % [ground, i, str(drawn), str(want), str(paved), str(plain)])
				_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
				return false

	_cleanup(map_view, test_db_path, test_store_path, test_f43_store_path)
	print("PASS: map_view_test (Renderer v2, layers, shaders, Decision 72 drifting fog & route mist, overview 1/16, LRU 1024, preview-cleared, F43 North-Up, landmark atlas & tooltips, steady timeout, stamp layers verified)")
	return true



## Item 25b: loads the zoom-1/16 overview in a second map view that has its own 1280 x 720 viewport (the screenshot
## harness's size: about 345 cells, more than the worker's queue). The headless root viewport is too small for that, and
## moving the first view out of the tree would stop its worker. cache_capacity > 0 shrinks the view's synthesis cache.
## The loop waits on the clock, because the headless test advances frames far faster than the worker synthesizes, and
## stops early when nothing has changed for 5 s. Returns {visible, cells, chunks, elapsed_sec}.
func _load_overview_at_one_sixteenth(view_scene: PackedScene, cache_capacity: int) -> Dictionary:
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(sv)
	var view = view_scene.instantiate()
	sv.add_child(view)
	view.set_map_data_dir("user://test/map_data")
	if cache_capacity > 0:
		view.get_lru_cache().capacity = cache_capacity
	view.focus_on_cell(4, 4)
	view._set_zoom_step(0.0625)
	var start_ms := Time.get_ticks_msec()
	var last_change_ms := start_ms
	var last_pending := -1
	var visible := 0
	var frames := 0
	while Time.get_ticks_msec() - start_ms < 90000:
		# delta 0.0: a real delta would run the view's 2 s unmapped-region lookup, which can reach the network.
		view._process(0.0)
		var pending: int = view.pending_cell_count()
		visible = maxi(visible, view.pending_parts().x)
		if pending == 0 and frames > 2:
			break
		if pending != last_pending:
			last_pending = pending
			last_change_ms = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - last_change_ms > 5000:
			break
		OS.delay_msec(5)
		frames += 1
	var parts: Vector2i = view.pending_parts()
	var elapsed_sec := float(Time.get_ticks_msec() - start_ms) / 1000.0
	sv.remove_child(view)
	view.free()
	sv.free()
	return {"visible": visible, "cells": parts.x, "chunks": parts.y, "elapsed_sec": elapsed_sec}

func _cleanup(map_view, test_db_path: String, test_store_path: String, test_f43_store_path: String) -> void:
	if map_view.get_synth_worker() != null:
		map_view.get_synth_worker().stop()
	for store in map_view._map_stores:
		store.close()
	map_view._map_stores.clear()
	DB.close()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
	for suffix in ["", "-wal", "-shm", ".tmp"]:
		if FileAccess.file_exists(test_db_path + suffix):
			DirAccess.remove_absolute(test_db_path + suffix)
		if FileAccess.file_exists(test_store_path + suffix):
			DirAccess.remove_absolute(test_store_path + suffix)
		if FileAccess.file_exists(test_f43_store_path + suffix):
			DirAccess.remove_absolute(test_f43_store_path + suffix)
	map_view.queue_free()
