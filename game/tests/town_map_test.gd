extends Node

# town_map_test.gd — Town Map, Home Hub & Return Home Verification (Item 20)
# Contract: docs/implementation_plan_famous_places.md §5, docs/agent_execution_guide.md §7.4

const Grid := preload("res://world/grid.gd")
const MapStore := preload("res://world/region_import/map_store.gd")
const RegionConverter := preload("res://world/region_import/region_converter.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")

const FIXTURE_PBF: String = "res://tests/fixtures/synthetic_neighborhood.osm.pbf"
const FIXTURE_CONFIG: String = "res://tests/fixtures/famous_places_fixture.json"

const TEST_DB_PATH: String = "user://test/tenth_spring_town_map_test.db"
const TEST_TMP_PATH: String = "user://test/tenth_spring_town_map_test.db.tmp"
const TEST_CITY_DB: String = "user://test/map_data/fixture_city_town_map.db"
const TEST_SITE_DB: String = "user://test/map_data/fixture_park_town_map.db"
const TEST_NH_PATH: String = "user://test/tenth_spring_town_map_nh.json"

func _cleanup_path(path: String) -> void:
	for suffix in ["", "-wal", "-shm", ".tmp"]:
		var p: String = path + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

func _cleanup() -> void:
	Neighbourhoods.set_config_path_for_tests("")
	_cleanup_path(TEST_DB_PATH)
	_cleanup_path(TEST_TMP_PATH)
	_cleanup_path(TEST_CITY_DB)
	_cleanup_path(TEST_SITE_DB)
	_cleanup_path(TEST_NH_PATH)

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		push_error("FAIL: DB.assert_test_safe failed; active path was not isolated")
		return false

	_cleanup()

	# Convert fixture stores for testing
	var conv := RegionConverter.new()
	var res_city := conv.convert(FIXTURE_PBF, TEST_CITY_DB, null, null, "city:fixture-city", FIXTURE_CONFIG)
	if not res_city.get("ok", false):
		push_error("FAIL: Failed to convert fixture city: %s" % res_city.get("error", "unknown"))
		_cleanup()
		return false

	var res_site := conv.convert(FIXTURE_PBF, TEST_SITE_DB, null, null, "site:fixture-park", FIXTURE_CONFIG)
	if not res_site.get("ok", false):
		push_error("FAIL: Failed to convert fixture site: %s" % res_site.get("error", "unknown"))
		_cleanup()
		return false

	var city_store := MapStore.new(TEST_CITY_DB)
	city_store.open_store(false)
	var site_store := MapStore.new(TEST_SITE_DB)
	site_store.open_store(false)

	var stores := {
		"city:fixture-city": city_store,
		"site:fixture-park": site_store
	}

	DB.init_db()

	# -------------------------------------------------------------
	# 1. Town Map scene: Locked markers cannot be opened (falsifier)
	# -------------------------------------------------------------
	var town_map_scene = load("res://scenes/town_map.tscn")
	if town_map_scene == null:
		push_error("FAIL: Could not load town_map.tscn")
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	var tm = town_map_scene.instantiate()
	add_child(tm)
	tm.load_places_from_config(FIXTURE_CONFIG)

	if tm.is_place_lit("city:fixture-city"):
		push_error("FAIL (falsifier): city:fixture-city should be locked initially")
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	var locked_btn = tm.get_marker("city:fixture-city")
	if locked_btn == null or not locked_btn.disabled:
		push_error("FAIL (falsifier): Locked marker button should be disabled")
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	var select_locked_ok: bool = tm.select_place("city:fixture-city")
	if select_locked_ok:
		push_error("FAIL (falsifier): Opening locked marker succeeded; must fail")
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# -------------------------------------------------------------
	# 2. Lit marker: Unlocked place can be opened & emits waypost coords
	# (Mark synthetic city:fixture-city ready ONLY during Section 2; Item 180)
	# -------------------------------------------------------------
	var nh_abs := ProjectSettings.globalize_path(TEST_NH_PATH)
	DirAccess.make_dir_recursive_absolute(nh_abs.get_base_dir())
	var nh_f := FileAccess.open(nh_abs, FileAccess.WRITE)
	if nh_f != null:
		nh_f.store_string(JSON.stringify({
			"schema": 1,
			"cities": [{"place_id": "city:fixture-city", "ready": true, "camp": {}, "neighbourhoods": [], "routes": []}]
		}))
		nh_f.close()
	Neighbourhoods.set_config_path_for_tests(TEST_NH_PATH)
	var now := int(Time.get_unix_time_from_system())
	DB.insert_distort_entry("city:fixture-city", now, "visited")
	tm.refresh_markers()

	if not tm.is_place_lit("city:fixture-city"):
		push_error("FAIL: city:fixture-city should be lit after adding to distort_list")
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	var lit_btn = tm.get_marker("city:fixture-city")
	if lit_btn == null or lit_btn.disabled:
		push_error("FAIL: Lit marker button should be enabled")
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	var selection := {"id": "", "lat": 0.0, "lon": 0.0}
	tm.place_selected.connect(func(pid: String, lat: float, lon: float):
		selection["id"] = pid
		selection["lat"] = lat
		selection["lon"] = lon
	)

	var select_lit_ok: bool = tm.select_place("city:fixture-city")
	if not select_lit_ok or selection["id"] != "city:fixture-city":
		push_error("FAIL: Selecting lit place failed: ok=%s, id=%s" % [str(select_lit_ok), selection["id"]])
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	if not is_equal_approx(selection["lat"], 0.0103486) or not is_equal_approx(selection["lon"], 0.0080489):
		push_error("FAIL: Waypost coordinates mismatch on lit place selection: (%f, %f)" % [selection["lat"], selection["lon"]])
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# -------------------------------------------------------------
	# 3. Ringed marker: Fully unlocked city has ring; site does not
	# -------------------------------------------------------------
	Neighbourhoods.set_config_path_for_tests("")
	if tm.is_place_ringed("city:fixture-city"):
		push_error("FAIL: city:fixture-city should not be ringed before area_reveal city entry")
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	DB.insert_area_reveal("city:fixture-city", "city", now)
	tm.refresh_markers()

	if not tm.is_place_ringed("city:fixture-city"):
		push_error("FAIL: city:fixture-city should be ringed after area_reveal city entry")
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# Site on distort_list and area_reveal (sites do not get rings)
	DB.insert_distort_entry("site:fixture-park", now, "visited")
	DB.insert_area_reveal("site:fixture-park", "site", now)
	tm.refresh_markers()

	if not tm.is_place_lit("site:fixture-park"):
		push_error("FAIL: site:fixture-park should be lit")
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	if tm.is_place_ringed("site:fixture-park"):
		push_error("FAIL: site:fixture-park should NOT be ringed; rings are for cities only")
		tm.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	tm.queue_free()

	# -------------------------------------------------------------
	# 4. Return Home Button in map_view:
	# Visible only when camera is within 1 cell of the Waypost
	# -------------------------------------------------------------
	var map_view_scene = load("res://world/map_view.tscn")
	if map_view_scene == null:
		push_error("FAIL: Could not load map_view.tscn")
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	var mv = map_view_scene.instantiate()
	add_child(mv)

	# Load fixture city
	var loaded: bool = mv.load_place("city:fixture-city")
	if not loaded:
		push_error("FAIL: map_view.load_place failed for city:fixture-city")
		mv.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# Fixture Town Hall Waypost is at cell (3, 4)
	if mv._active_waypost_cell != Vector2i(3, 4):
		push_error("FAIL: Expected waypost cell (3, 4), got %s" % str(mv._active_waypost_cell))
		mv.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# (a) At Waypost cell (3, 4): Return home button MUST be visible
	mv.focus_on_cell(3, 4)
	if not mv._return_home_button.visible:
		push_error("FAIL: Return home button should be visible at Waypost cell (3, 4)")
		mv.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# (b) Within 1 cell (e.g. cell (4, 4) or (3, 5)): Return home button MUST be visible
	mv.focus_on_cell(4, 4)
	if not mv._return_home_button.visible:
		push_error("FAIL: Return home button should be visible within 1 cell at (4, 4)")
		mv.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# (c) Away from Waypost (> 1 cell distance, e.g. cell (7, 4)): Return home button MUST be hidden
	mv.focus_on_cell(7, 4)
	if mv._return_home_button.visible:
		push_error("FAIL: Return home button should be hidden away from Waypost at cell (7, 4)")
		mv.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	mv.queue_free()

	# -------------------------------------------------------------
	# 5. Home Hub Scene (with starter_place set):
	# Buttons exist, Rest/PC Box/Garden disabled with tooltips, Distort enabled
	# -------------------------------------------------------------
	DB.set_db_meta("starter_place", "city:fixture-city")
	var hub_scene = load("res://scenes/home_hub.tscn")
	if hub_scene == null:
		push_error("FAIL: Could not load home_hub.tscn")
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	var hub = hub_scene.instantiate()
	add_child(hub)

	if hub.distort_button == null or hub.distort_button.disabled:
		push_error("FAIL: Distort button missing or disabled in home_hub")
		hub.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# Home Safehouse Rest button is enabled via ExpeditionRecovery (Item 163 / Decision 118).
	if hub.rest_button == null or hub.rest_button.disabled or hub.rest_button.tooltip_text == "Not open yet.":
		push_error("FAIL [ExpeditionRecovery]: Rest button should be enabled at Home, got disabled=%s tooltip='%s'" % [str(hub.rest_button.disabled if hub.rest_button != null else true), (hub.rest_button.tooltip_text if hub.rest_button != null else "<null>")])
		hub.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	if hub.pc_box_button == null or hub.pc_box_button.disabled or hub.pc_box_button.tooltip_text != "":
		push_error("FAIL [Item 142]: PC Box button should be enabled with empty tooltip, got disabled=%s tooltip='%s'" % [str(hub.pc_box_button.disabled) if hub.pc_box_button != null else "<null>", hub.pc_box_button.tooltip_text if hub.pc_box_button != null else "<null>"])
		hub.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	if hub.garden_button == null or hub.garden_button.disabled or hub.garden_button.tooltip_text != "":
		push_error("FAIL [Item 191]: Garden button should be enabled with empty tooltip, got disabled=%s tooltip='%s'" % [str(hub.garden_button.disabled) if hub.garden_button != null else "<null>", hub.garden_button.tooltip_text if hub.garden_button != null else "<null>"])
		hub.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	if hub._resolve_place_name("city:washington-dc") != "Washington DC":
		push_error("FAIL [F101]: HomeHub _resolve_place_name('city:washington-dc') returned '%s'" % hub._resolve_place_name("city:washington-dc"))
		hub.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false
	# Verify live status_label resolves starter DC to "Starter City: Washington DC" (no internal id)
	DB.set_db_meta("starter_place", "city:washington-dc")
	DB.insert_distort_entry("city:washington-dc", 1700000001, "starter")
	var hub_dc = hub_scene.instantiate()
	add_child(hub_dc)
	var dc_status := str(hub_dc.status_label.text) if hub_dc.status_label != null else ""
	hub_dc.queue_free()
	if not dc_status.contains("Starter City: Washington DC") or dc_status.contains("city:"):
		push_error("FAIL [F101]: HomeHub status_label should show 'Starter City: Washington DC', got '%s'" % dc_status)
		hub.queue_free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	hub.queue_free()

	# -------------------------------------------------------------
	# 6. Boot and Resume in main.gd (explore plan §4.4 & §4.6):
	# - last_place set and installed -> returns place_id;
	# - last_place not set -> returns empty.
	# -------------------------------------------------------------
	var main_node = load("res://scenes/main.gd").new()

	# Case A: last_place set and installed (set by mv.load_place("city:fixture-city") earlier)
	DB.set_db_meta("last_place", "city:fixture-city")
	var resume_place_a: String = main_node.get_resume_place_id(stores)
	if resume_place_a != "city:fixture-city":
		push_error("FAIL (boot resume A): Expected city:fixture-city, got '%s'" % resume_place_a)
		main_node.free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# Case B: last_place not set (deleted by Return home) -> returns empty
	DB.delete_db_meta("last_place")
	var resume_place_b: String = main_node.get_resume_place_id(stores)
	if not resume_place_b.is_empty():
		push_error("FAIL (boot resume B): Expected empty resume_place_id when last_place not set, got '%s'" % resume_place_b)
		main_node.free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# Case C: last_place set to an uninstalled store -> returns empty
	DB.set_db_meta("last_place", "city:uninstalled")
	var resume_place_c: String = main_node.get_resume_place_id(stores)
	if not resume_place_c.is_empty():
		push_error("FAIL (boot resume C): Expected empty resume_place_id when store not installed, got '%s'" % resume_place_c)
		main_node.free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# Case D (Item 50 / plan §7.4): last_place set to a ready caricature city (Washington DC) with NO store -> returns city:washington-dc
	DB.set_db_meta("last_place", "city:washington-dc")
	var resume_place_d: String = main_node.get_resume_place_id({})
	if resume_place_d != "city:washington-dc":
		push_error("FAIL (boot resume D): Expected ready caricature city city:washington-dc with no store, got '%s'" % resume_place_d)
		main_node.free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false

	# Case E (Item 50 / plan §7.4): Town Map rings caricature city only when city_complete, with 'Status: City Complete'
	var tm_dc = town_map_scene.instantiate()
	add_child(tm_dc)
	DB.insert_distort_entry("city:washington-dc", now, "starter")
	# Even an old area_reveal('city:washington-dc') must not ring a ready caricature city before city_complete
	DB.insert_area_reveal("city:washington-dc", "city", now)
	tm_dc.load_places_from_config()
	if not tm_dc.is_place_lit("city:washington-dc") or tm_dc.is_place_ringed("city:washington-dc"):
		push_error("FAIL (TownMap DC): Expected DC lit and NOT ringed before Lincoln Memorial finished")
		tm_dc.queue_free()
		main_node.free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false
	DB.upsert_neighbourhood_state("hood:washington-dc:lincoln-memorial", "city:washington-dc", 3, "finale", now)
	tm_dc.refresh_markers()
	var dc_btn = tm_dc.get_marker("city:washington-dc")
	if not tm_dc.is_place_ringed("city:washington-dc") or dc_btn == null or not dc_btn.tooltip_text.contains("Status: City Complete"):
		push_error("FAIL (TownMap DC): Expected DC ringed with 'Status: City Complete' once finale is finished, got '%s'" % (dc_btn.tooltip_text if dc_btn != null else "null"))
		tm_dc.queue_free()
		main_node.free()
		city_store.close()
		site_store.close()
		_cleanup()
		return false
	tm_dc.queue_free()

	main_node.free()

	# Cleanup
	city_store.close()
	site_store.close()
	_cleanup()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

	print("PASS: town_map_test")
	return true
