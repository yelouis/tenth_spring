extends Node

## game/tests/garden_test.gd — Item 191 (M253) Berry Garden Service & Screen Tests
## Contract: docs/agent_execution_guide.md §3.8c; design_art_direction.md §3a; design_resources_and_base.md §3.

const HomeHubScene := preload("res://scenes/home_hub.tscn")
const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")
const GardenServiceRef := preload("res://home/garden_service.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")

const TEST_DB_PATH := "user://test/garden_test.db"
const TEST_TMP_PATH := "user://test/garden_test.db.tmp"
const TEST_CACHE_DIR := "user://test/garden_items_cache"
const GARDEN_SCRIPT_PATH := "res://ui/garden_screen.gd"


func _rm_tree(path: String) -> void:
	var g := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(g):
		return
	var da := DirAccess.open(g)
	if da == null:
		return
	da.list_dir_begin()
	var nm := da.get_next()
	while nm != "":
		if nm != "." and nm != "..":
			var sub := g.path_join(nm)
			if da.current_is_dir():
				_rm_tree(sub)
			else:
				DirAccess.remove_absolute(sub)
		nm = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(g)


func _cleanup_db() -> void:
	AssetDBRef.clear_memory_cache()
	_rm_tree(TEST_CACHE_DIR)
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _reset_db() -> void:
	_cleanup_db()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")


func _send_key(gs: Control, kc: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = true; ev.echo = false
	gs.call("_input", ev)


func _audit_has(gs: Control, needle: String) -> bool:
	for e in (gs.call("get_text_audit") as Array):
		if e is Dictionary and str((e as Dictionary).get("text", "")).contains(needle):
			return true
	return false


func _check_a_to_d_service_rules() -> String:
	# (a) Item 132 (common, 2-day) planted on day 1 -> growing 1 day left on day 2, ready on day 3, pick gives 2 and empties plot
	_reset_db()
	FieldBagServiceRef.grant_item(DB, 132, 3)
	var p_res := GardenServiceRef.plant(DB, 0, 132, 1)
	if not bool(p_res.get("ok", false)) or DB.get_inventory_qty(132, 5) != 2:
		return "(a): planting item 132 failed or did not consume 1 from bag: %s" % str(p_res)
	if str(p_res.get("message", "")) != "You planted one {item:132}.":
		return "(a): plant message mismatch: '%s'" % str(p_res.get("message", ""))
	var row0: Dictionary = DB.get_garden_plot(0)
	var st_d1 := GardenServiceRef.plot_state(row0, 1)
	var st_d2 := GardenServiceRef.plot_state(row0, 2)
	var st_d3 := GardenServiceRef.plot_state(row0, 3)
	if str(st_d1["state"]) != "planted" or int(st_d1["days_left"]) != 2:
		return "(a): day 1 state mismatch: %s" % str(st_d1)
	if str(st_d2["state"]) != "growing" or int(st_d2["days_left"]) != 1:
		return "(a): day 2 expected growing/1 day left, got %s" % str(st_d2)
	if str(st_d3["state"]) != "ready" or int(st_d3["days_left"]) != 0 or int(st_d3["yield_qty"]) != 2:
		return "(a): day 3 expected ready/yield=2, got %s" % str(st_d3)
	var pick_res := GardenServiceRef.pick(DB, 0, 3)
	if not bool(pick_res.get("ok", false)) or int(pick_res.get("picked_qty", 0)) != 2:
		return "(a): picking item 132 on day 3 failed: %s" % str(pick_res)
	if DB.get_inventory_qty(132, 5) != 4:
		return "(a): expected bag qty=4 after picking 2, got %d" % DB.get_inventory_qty(132, 5)
	if not DB.get_garden_plot(0).is_empty():
		return "(a): plot 0 was not cleared after picking"

	# (b) Watered on days 1 and 2 -> gives 4; watered twice on day 1 -> gives 3
	_reset_db()
	FieldBagServiceRef.grant_item(DB, 132, 2)
	GardenServiceRef.plant(DB, 0, 132, 1)
	var w1 := GardenServiceRef.water(DB, 0, 1)
	var w2 := GardenServiceRef.water(DB, 0, 2)
	if not bool(w1.get("ok", false)) or not bool(w2.get("ok", false)):
		return "(b): watering plot 0 on days 1 & 2 failed: %s / %s" % [str(w1), str(w2)]
	var pk4 := GardenServiceRef.pick(DB, 0, 3)
	if not bool(pk4.get("ok", false)) or int(pk4.get("picked_qty", 0)) != 4:
		return "(b): expected yield=4 when watered days 1 & 2, got %s" % str(pk4)
	if str(pk4.get("message", "")) != "You picked 4 {items:132}.":
		return "(b): expected 'You picked 4 {items:132}.', got '%s'" % str(pk4.get("message", ""))

	GardenServiceRef.plant(DB, 1, 132, 1)
	var w1a := GardenServiceRef.water(DB, 1, 1)
	var w1b := GardenServiceRef.water(DB, 1, 1)
	if not bool(w1a.get("ok", false)) or bool(w1b.get("ok", false)):
		return "(b): same-day double water should succeed once then fail: %s / %s" % [str(w1a), str(w1b)]
	var pk3 := GardenServiceRef.pick(DB, 1, 3)
	if not bool(pk3.get("ok", false)) or int(pk3.get("picked_qty", 0)) != 3:
		return "(b): expected yield=3 when watered twice on day 1, got %s" % str(pk3)

	# (c) Item 134 (rare, 3-day) ready on day 4; watering once ready does nothing
	_reset_db()
	FieldBagServiceRef.grant_item(DB, 134, 1)
	if GardenServiceRef.growth_days(134) != 3:
		return "(c): item 134 expected growth_days=3 (rare), got %d" % GardenServiceRef.growth_days(134)
	GardenServiceRef.plant(DB, 2, 134, 1)
	var r_d3 := GardenServiceRef.plot_state(DB.get_garden_plot(2), 3)
	var r_d4 := GardenServiceRef.plot_state(DB.get_garden_plot(2), 4)
	if str(r_d3["state"]) != "growing" or int(r_d3["days_left"]) != 1:
		return "(c): item 134 should not be ready on day 3 (expected 1 day left), got %s" % str(r_d3)
	if str(r_d4["state"]) != "ready" or int(r_d4["days_left"]) != 0:
		return "(c): item 134 expected ready on day 4, got %s" % str(r_d4)
	var w_ready := GardenServiceRef.water(DB, 2, 4)
	if bool(w_ready.get("ok", false)):
		return "(c): watering a ready plot should be a no-op, got %s" % str(w_ready)
	if int(GardenServiceRef.plot_state(DB.get_garden_plot(2), 4)["yield_qty"]) != 2:
		return "(c): watering ready plot changed yield"

	# (d) Ready plot is still ready on day 50: berries never wither
	var r_d50 := GardenServiceRef.plot_state(DB.get_garden_plot(2), 50)
	if str(r_d50["state"]) != "ready" or int(r_d50["yield_qty"]) != 2:
		return "(d): ready plot withered or changed on day 50: %s" % str(r_d50)
	# Also verify plot index bounds (0..7 only)
	if bool(GardenServiceRef.plant(DB, 8, 134, 1).get("ok", false)):
		return "(a): plot 8 should be rejected (plots 0..7 only)"
	return ""


func _check_e_and_f_screen_and_home_button() -> String:
	# (e) With 0 berries in bag, PLANT is greyed; with 1 berry, planting takes 1 from bag
	_reset_db()
	var g_scr := load(GARDEN_SCRIPT_PATH) as GDScript
	if g_scr == null:
		return "(e): failed to load res://ui/garden_screen.gd"
	var gs: Control = g_scr.new() as Control
	add_child(gs)
	gs.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, true, 1)
	if bool(gs.call("is_action_enabled", "PLANT")):
		remove_child(gs); gs.free()
		return "(e): PLANT should be disabled/greyed when bag has no berries"
	if not _audit_has(gs, "Empty plot") or not _audit_has(gs, "Plant a berry from your bag."):
		remove_child(gs); gs.free()
		return "(e): empty plot missing verbatim §3 lines"
	remove_child(gs); gs.free()

	# Add berries and plant via screen picker + water + check all plot states & verbatim strings
	FieldBagServiceRef.grant_item(DB, 132, 2)
	FieldBagServiceRef.grant_item(DB, 134, 1)
	var gs2: Control = g_scr.new() as Control
	add_child(gs2)
	gs2.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, true, 1)
	if not bool(gs2.call("is_action_enabled", "PLANT")):
		remove_child(gs2); gs2.free()
		return "(e): PLANT should be enabled when bag holds berries"
	_send_key(gs2, KEY_ENTER) # open picker
	if str(gs2.call("get_mode")) != "picker":
		remove_child(gs2); gs2.free()
		return "(e): Enter on empty plot did not open berry picker"
	_send_key(gs2, KEY_ENTER) # plant item 132 in plot 0
	var exp_planted := "You planted one %s." % TextTokensRef.resolve("{item:132}", AssetDBRef.DEFAULT_CACHE_DIR)
	if DB.get_inventory_qty(132, 5) != 1 or str(gs2.call("get_last_message")) != exp_planted:
		remove_child(gs2); gs2.free()
		return "(e): screen plant mismatch: qty=%d msg='%s' exp='%s'" % [DB.get_inventory_qty(132, 5), str(gs2.call("get_last_message")), exp_planted]
	_send_key(gs2, KEY_ENTER) # dismiss message
	_send_key(gs2, KEY_ENTER) # water plot 0
	var exp_watered := "You watered the %s." % TextTokensRef.resolve("{item:132}", AssetDBRef.DEFAULT_CACHE_DIR)
	if str(gs2.call("get_last_message")) != exp_watered:
		remove_child(gs2); gs2.free()
		return "(e): screen water message mismatch: got='%s' exp='%s'" % [str(gs2.call("get_last_message")), exp_watered]
	_send_key(gs2, KEY_ENTER)
	if not _audit_has(gs2, "WATERED") or not _audit_has(gs2, "Watered 1 of 2 days: it will give 3."):
		remove_child(gs2); gs2.free()
		return "(e): watered plot missing WATERED indicator or verbatim §3 watered line"
	remove_child(gs2); gs2.free()

	# Audit all 5 visual plot states in both fallback and ROM font (when present) for 0 overflows
	DB.upsert_garden_plot(1, 134, 2, 3, 1, 2) # growing, unwatered on day 3 (2 days left)
	DB.upsert_garden_plot(2, 132, 1, 2, 2, 2) # ready on day 3 (gives 4)
	DB.upsert_garden_plot(3, 134, 3, 3, 0, 0) # planted day 3 (sprout, unwatered)
	var has_rom := EmeraldFontRef.has_rom_font(AssetDBRef.DEFAULT_CACHE_DIR, false)
	var modes: Array[bool] = [true]
	if has_rom:
		modes.append(false)
	for nr in modes:
		var gs_aud: Control = g_scr.new() as Control
		add_child(gs_aud)
		gs_aud.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, nr, 3)
		for pi in [0, 1, 2, 3, 4]:
			gs_aud.call("select_plot", pi)
			var ovs: Array = gs_aud.call("get_overflow_entries") as Array
			if not ovs.is_empty():
				remove_child(gs_aud); gs_aud.free()
				return "(e): text overflow in GardenScreen plot=%d no_rom=%s: %s" % [pi, str(nr), str(ovs[0])]
		gs_aud.call("select_plot", 2)
		if not _audit_has(gs_aud, "READY - 4") or not _audit_has(gs_aud, "Ready: it gives 4."):
			remove_child(gs_aud); gs_aud.free()
			return "(e): ready plot missing 'READY - 4' or verbatim ready line"
		gs_aud.call("select_plot", 1)
		if not _audit_has(gs_aud, "2 DAYS LEFT") or not _audit_has(gs_aud, "Watered 1 of 3 days so far: it will give 3. Water it today and it gives 4."):
			remove_child(gs_aud); gs_aud.free()
			return "(e): growing unwatered plot missing '2 DAYS LEFT' or verbatim §3 line"
		remove_child(gs_aud); gs_aud.free()

	# Pick ready plot 2 (yield=4) via GardenScreen and verify "You picked 4 {items:132}."
	var gs_pick: Control = g_scr.new() as Control
	add_child(gs_pick)
	gs_pick.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, true, 3)
	gs_pick.call("select_plot", 2)
	_send_key(gs_pick, KEY_ENTER)
	var exp_picked_4 := "You picked 4 %s." % TextTokensRef.resolve("{items:132}", AssetDBRef.DEFAULT_CACHE_DIR)
	if str(gs_pick.call("get_last_message")) != exp_picked_4:
		remove_child(gs_pick); gs_pick.free()
		return "(e): screen pick 4 mismatch: got='%s' exp='%s'" % [str(gs_pick.call("get_last_message")), exp_picked_4]
	remove_child(gs_pick); gs_pick.free()

	# (f) Home Hub's Garden button is enabled, non-focusable (F137), and opens GardenScreen
	var hub: Control = HomeHubScene.instantiate()
	add_child(hub)
	if hub.garden_button == null or hub.garden_button.disabled or hub.garden_button.tooltip_text != "" or hub.garden_button.focus_mode != Control.FOCUS_NONE:
		remove_child(hub); hub.free()
		return "(f): Home Hub Garden button missing, disabled, non-empty tooltip, or focusable"
	hub.garden_button.pressed.emit()
	var layer := hub.get_node_or_null("GardenOverlayLayer")
	var gs_home: Control = layer.get_node_or_null("GardenScreen") as Control if layer != null else null
	if gs_home == null or not bool(gs_home.call("is_garden_open")):
		remove_child(hub); hub.free()
		return "(f): Home Hub Garden button did not open GardenScreen"
	_send_key(gs_home, KEY_X)
	if bool(gs_home.call("is_garden_open")):
		remove_child(hub); hub.free()
		return "(f): X did not close GardenScreen"
	remove_child(hub); hub.free()
	return ""


func _check_g_items_plural_token() -> String:
	_reset_db()
	var items_path := TEST_CACHE_DIR.path_join("text/en/items.json")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(items_path).get_base_dir())
	var f := FileAccess.open(items_path, FileAccess.WRITE)
	if f == null:
		return "(g): failed to open fixture items.json"
	f.store_string(JSON.stringify({
		"9001": "Test Berry",
		"9002": "Test Box",
		"9003": "Test Glass",
		"9004": "Test Key",
		"9005": "Test Torch",
	}))
	f.close()
	AssetDBRef.clear_memory_cache()

	var plural_cases := [
		["{items:9001}", "Test Berries"],
		["{items:9002}", "Test Boxes"],
		["{items:9003}", "Test Glasses"],
		["{items:9004}", "Test Keys"],
		["{items:9005}", "Test Torches"],
	]
	for pc in plural_cases:
		var got := TextTokensRef.resolve(str(pc[0]), TEST_CACHE_DIR)
		if got != str(pc[1]):
			return "(g): %s expected '%s', got '%s'" % [str(pc[0]), str(pc[1]), got]

	var gs_svc := GardenServiceRef.new()
	if not gs_svc.has_method("format_pick_message"):
		return "(g): GardenService missing format_pick_message(qty, berry_id)"
	var one_msg := TextTokensRef.resolve(str(gs_svc.call("format_pick_message", 1, 9001)), TEST_CACHE_DIR)
	if one_msg != "You picked one Test Berry.":
		return "(g): pick 1 expected 'You picked one Test Berry.', got '%s'" % one_msg
	var four_msg := TextTokensRef.resolve(str(gs_svc.call("format_pick_message", 4, 9001)), TEST_CACHE_DIR)
	if four_msg != "You picked 4 Test Berries.":
		return "(g): pick 4 expected 'You picked 4 Test Berries.', got '%s'" % four_msg
	return ""


func run_test() -> bool:
	for fn in [
		Callable(self, "_check_a_to_d_service_rules"),
		Callable(self, "_check_e_and_f_screen_and_home_button"),
		Callable(self, "_check_g_items_plural_token"),
	]:
		var err: String = str(fn.call())
		if not err.is_empty():
			push_error("FAIL [garden_test]: " + err)
			_cleanup_db()
			return false
	_cleanup_db()
	var rom_tag := "rom_and_fallback" if EmeraldFontRef.has_rom_font(AssetDBRef.DEFAULT_CACHE_DIR, false) else "fallback"
	print("[GARDEN TEST OK] a_common_2d=PASS b_watering=PASS c_rare_3d=PASS d_day50_no_wither=PASS e_plant_ui=%s f_home_btn=PASS g_items_plural=PASS" % rom_tag)
	return true
