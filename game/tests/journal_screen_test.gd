extends Node

## game/tests/journal_screen_test.gd — Item 189 (M251, Decision 143)
## Verifies the Walker's Journal (J in walk mode outdoors/indoors & Home Journal button):
##   (a) J opens QUESTS listing DC's visible quests in engine order with status pills;
##   (b) Q/E and Left/Right cycle all 5 tabs wrapping; empty tabs say "Nothing written here yet.";
##   (c) DC 1 postcard -> "1/3 Washington DC Postcards"; Philadelphia -> "0/3 Philadelphia Postcards";
##   (d) J/X/Esc closes Journal and walker moves on next key;
##   (e) Every drawn string across all tabs/entries in DC & Philadelphia fits its box (naming any overflow).

const MapViewScene := preload("res://world/map_view.tscn")
const HomeHubScene := preload("res://scenes/home_hub.tscn")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")

const TEST_DB_PATH := "user://test/journal_screen_test.db"
const TEST_DB_TMP := "user://test/journal_screen_test.db.tmp"
const JOURNAL_SCRIPT_PATH := "res://ui/journal_screen.gd"


func _cleanup_db() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp"]:
		var abs_p := ProjectSettings.globalize_path(TEST_DB_PATH + str(suf))
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
	QuestEngineRef.set_quests_dir_override("")
	QuestEngineRef.set_lore_dir_override("")
	QuestEngineRef.clear_cache()


func _reset_db(place_id: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
	_cleanup_db()
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", place_id)
	DB.insert_distort_entry(place_id, 100, "starter")
	NeighbourhoodProgressRef.ensure_camp(DB, place_id)


## The key goes in the way the window sends it, so whoever stands in front gets it first (F244). It's let go again, or the next test finds it held.
func _send_key_to(_target: Node, keycode: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.pressed = down
		ev.echo = false
		Input.parse_input_event(ev)
		Input.flush_buffered_events()


func _find_journal(host: Node) -> Node:
	if host == null or not is_instance_valid(host):
		return null
	var layer := host.get_node_or_null("JournalOverlayLayer")
	if layer == null or not is_instance_valid(layer):
		return null
	return layer.get_node_or_null("JournalScreen")


func _audit_contains_text(screen: Node, needle: String) -> bool:
	var audit: Array = screen.call("get_text_audit") as Array
	for e_v in audit:
		if e_v is Dictionary and str((e_v as Dictionary).get("text", "")).contains(needle):
			return true
	return false


## Words too long for the right window go on over the page: Enter turns it, the last page leads back to the first, and nothing is lost on the way.
func _pages_say(screen: Node, whole: String, label: String) -> String:
	var pages := int(screen.call("detail_pages_for_test"))
	var got: Array[String] = []
	for i in pages:
		for e_v in (screen.call("get_text_audit") as Array):
			got.append_array(str((e_v as Dictionary)["text"]).split(" ", false))
		if pages > 1 and not _audit_contains_text(screen, "%d/%d" % [i + 1, pages]):
			return "%s: page %d of %d isn't marked" % [label, i + 1, pages]
		_send_key_to(screen, KEY_ENTER)
	if pages > 1 and not _audit_contains_text(screen, "1/%d" % pages):
		return "%s: the last page doesn't lead back to the first" % label
	var at := 0
	var words := whole.replace("\n", " ").split(" ", false)
	for w in got:
		if at < words.size() and w == words[at]:
			at += 1
	return "" if at == words.size() else "%s: lost the words from '%s'" % [label, " ".join(words.slice(at, at + 6))]


func _audit_all_tabs_and_entries(screen: Node, label: String) -> String:
	var raw_prefixes := ["hood:", "city:", "dc:", "philadelphia:", "{item:", "{move:"]
	for ti in range(5):
		screen.call("switch_tab", ti)
		var cnt := int(screen.call("get_tab_entry_count", ti))
		var checks := maxi(1, cnt)
		for si in range(checks):
			if cnt > 0:
				screen.call("select_entry", si)
			var bad: Array = []
			for _page in int(screen.call("detail_pages_for_test")):
				bad.append_array(screen.call("get_overflow_entries") as Array)
				screen.call("turn_page")
			if not bad.is_empty():
				var first: Dictionary = bad[0] as Dictionary
				return "%s tab=%d sel=%d overflow at %s (w=%d/%d h=%d/%d lines=%d text='%s')" % [
					label, ti, si, str(first.get("source", "")),
					int(first.get("measured_w", 0)), int(first.get("box_w", 0)),
					int(first.get("measured_h", 0)), int(first.get("box_h", 0)),
					int(first.get("line_count", 0)), str(first.get("text", "")).substr(0, 80),
				]
			var audit: Array = screen.call("get_text_audit") as Array
			for e_v in audit:
				if not (e_v is Dictionary):
					continue
				var txt := str((e_v as Dictionary).get("text", ""))
				for rp in raw_prefixes:
					if txt.contains(rp):
						return "%s tab=%d sel=%d raw token '%s' in %s: '%s'" % [
							label, ti, si, rp, str((e_v as Dictionary).get("source", "")), txt,
						]
	return ""


func _check_a_b_d_walk_open_tabs_close_and_move() -> String:
	_reset_db("city:washington-dc")
	# Open 3 DC hoods: 1 completed, 1 active (step 1/3), 1 available (NEW), plus field_kit for The Bicycle
	DB.upsert_neighbourhood_state("hood:washington-dc:national-mall", "city:washington-dc", 2, "pick", 1)
	DB.upsert_neighbourhood_state("hood:washington-dc:tidal-basin", "city:washington-dc", 3, "pick", 1)
	DB.upsert_neighbourhood_state("hood:washington-dc:dupont-circle", "city:washington-dc", 2, "pick", 1)
	DB.upsert_quest_state("dc_main_tidal_basin", "completed", 2, "{}", 1, 2)
	DB.upsert_quest_state("dc_main_national_mall", "active", 1, "{}", 1, 0)
	DB.set_key_item_flag("field_kit", 1, 1)

	var mv: Node = MapViewScene.instantiate()
	mv.set_force_no_rom(true)
	add_child(mv)
	if not mv.load_place("city:washington-dc", true):
		remove_child(mv); mv.free()
		return "(a): MapView failed to load DC"
	if not mv.enable_walk_mode("camp:washington-dc", Vector2i(31, 26), "S"):
		remove_child(mv); mv.free()
		return "(a): MapView failed to enter walk mode"
	mv.get_player_walker().live_input_enabled = false

	# (a) Press J in walk mode -> opens Journal on QUESTS
	_send_key_to(mv, KEY_J)
	var js := _find_journal(mv)
	if js == null or not bool(js.call("is_journal_open")):
		remove_child(mv); mv.free()
		return "(a): pressing J in walk mode did not open Walker's Journal"
	if int(js.call("get_active_tab_index")) != 0 or str(js.call("get_active_tab_id")) != "quests":
		remove_child(mv); mv.free()
		return "(a): Journal did not open on QUESTS tab"

	var visible_qs: Array = js.call("get_visible_quests") as Array
	var got_ids: Array[String] = []
	var pills_by_id: Dictionary = {}
	for q_v in visible_qs:
		var qd: Dictionary = q_v as Dictionary
		var qid := str(qd.get("id", ""))
		got_ids.append(qid)
		pills_by_id[qid] = str(qd.get("pill_text", ""))
	# Engine order within section buckets: main (3 opened), truth, key_item (bicycle), side (4 unlocked).
	# Locked main quests (capitol-hill, georgetown, lincoln-memorial, union-station, woodley-park) stay hidden.
	var expected_order: Array[String] = [
		"dc_main_dupont_circle",
		"dc_main_national_mall",
		"dc_main_tidal_basin",
		"dc_truth_long_summer",
		"dc_key_bicycle",
		"dc_side_dupont_wings",
		"dc_side_lost_signal",
		"dc_side_mall_surveyor_lens",
		"dc_side_station_dispatch",
	]
	if got_ids != expected_order:
		remove_child(mv); mv.free()
		return "(a): visible quests order mismatch: got=%s exp=%s" % [str(got_ids), str(expected_order)]
	for locked_id in ["dc_main_capitol_hill", "dc_main_georgetown", "dc_main_lincoln_memorial", "dc_main_union_station", "dc_main_woodley_park"]:
		if got_ids.has(locked_id):
			remove_child(mv); mv.free()
			return "(a): locked quest %s leaked into QUESTS list" % locked_id
	if str(pills_by_id.get("dc_main_dupont_circle", "")) != "NEW" \
		or str(pills_by_id.get("dc_main_national_mall", "")) != "1/3" \
		or str(pills_by_id.get("dc_main_tidal_basin", "")) != "DONE" \
		or str(pills_by_id.get("dc_truth_long_summer", "")) != "NEW" \
		or str(pills_by_id.get("dc_key_bicycle", "")) != "NEW" \
		or str(pills_by_id.get("dc_side_dupont_wings", "")) != "NEW":
		remove_child(mv); mv.free()
		return "(a): quest pills mismatch: %s" % str(pills_by_id)

	# (b) Q/E and Left/Right cycle all 5 tabs and wrap; empty tabs say "Nothing written here yet."
	var expected_tabs: Array[String] = ["quests", "ledger", "calder_logs", "postcards", "intel"]
	for step_i in range(1, 6):
		_send_key_to(js, KEY_E)
		var exp_tab := expected_tabs[step_i % 5]
		if str(js.call("get_active_tab_id")) != exp_tab:
			remove_child(mv); mv.free()
			return "(b): E step %d expected tab '%s', got '%s'" % [step_i, exp_tab, str(js.call("get_active_tab_id"))]
		if exp_tab == "calder_logs" or exp_tab == "postcards":
			if not _audit_contains_text(js, "Nothing written here yet."):
				remove_child(mv); mv.free()
				return "(b): empty tab '%s' missing 'Nothing written here yet.'" % exp_tab
	_send_key_to(js, KEY_Q)
	if str(js.call("get_active_tab_id")) != "intel":
		remove_child(mv); mv.free()
		return "(b): Q wrap from quests to intel failed"
	_send_key_to(js, KEY_RIGHT)
	if str(js.call("get_active_tab_id")) != "quests":
		remove_child(mv); mv.free()
		return "(b): Right wrap from intel to quests failed"
	_send_key_to(js, KEY_LEFT)
	if str(js.call("get_active_tab_id")) != "intel":
		remove_child(mv); mv.free()
		return "(b): Left wrap from quests to intel failed"

	# (d) While Journal is open walker input is paused; J closes Journal and walker moves immediately on next step
	if bool(mv.get_player_walker().input_enabled):
		remove_child(mv); mv.free()
		return "(d): player walker input_enabled was still true while Journal was open"
	_send_key_to(js, KEY_J)
	if bool(js.call("is_journal_open")):
		remove_child(mv); mv.free()
		return "(d): J did not close Journal"
	if not bool(mv.get_player_walker().input_enabled):
		remove_child(mv); mv.free()
		return "(d): player walker input_enabled not restored after closing Journal"
	var start_tile: Vector2i = mv.get_player_walker().grid_pos
	var moved := false
	for dir_vec in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		mv.get_player_walker().step_simulation(0.6, dir_vec, false)
		if mv.get_player_walker().grid_pos != start_tile:
			moved = true
			break
	if not moved:
		remove_child(mv); mv.free()
		return "(d): player walker could not move on step after closing Journal"

	# Also verify X and Esc close, indoor J works, and Home Hub Journal button opens Journal
	_send_key_to(mv, KEY_J)
	var js_x := _find_journal(mv)
	if js_x == null:
		remove_child(mv); mv.free()
		return "(d): could not reopen Journal after closing"
	_send_key_to(js_x, KEY_ESCAPE)
	if bool(js_x.call("is_journal_open")):
		remove_child(mv); mv.free()
		return "(d): Escape did not close Journal"
	remove_child(mv)
	mv.free()

	var iv := InteriorViewScript.new()
	add_child(iv)
	iv.load_interior("dc:camp-infirmary", 0, "", true)
	iv.enable_walking(Vector2i(5, 6), "N", {"place_id": "city:washington-dc", "return_area_id": "camp:washington-dc"}, null, DB)
	iv.get_player_walker().live_input_enabled = false
	_send_key_to(iv, KEY_J)
	var js_in := _find_journal(iv)
	if js_in == null or not bool(js_in.call("is_journal_open")):
		remove_child(iv); iv.free()
		return "(a): pressing J indoors did not open Journal"
	_send_key_to(js_in, KEY_X)
	if bool(js_in.call("is_journal_open")) or not bool(iv.get_player_walker().input_enabled):
		remove_child(iv); iv.free()
		return "(d): X did not close indoor Journal / restore walker"
	remove_child(iv)
	iv.free()

	var hub: Control = HomeHubScene.instantiate()
	add_child(hub)
	if hub.journal_button == null or hub.journal_button.disabled or hub.journal_button.focus_mode != Control.FOCUS_NONE:
		remove_child(hub); hub.free()
		return "(a): Home Hub Journal button missing, disabled, or focusable (F137)"
	hub.journal_button.pressed.emit()
	var js_home := _find_journal(hub)
	if js_home == null or not bool(js_home.call("is_journal_open")):
		remove_child(hub); hub.free()
		return "(a): Home Hub Journal button did not open Journal"
	_send_key_to(js_home, KEY_J)
	remove_child(hub)
	hub.free()
	return ""


func _check_c_and_e_dc_and_philadelphia_fit() -> String:
	var j_scr := load(JOURNAL_SCRIPT_PATH) as GDScript
	if j_scr == null:
		return "failed to load res://ui/journal_screen.gd"
	var has_rom := EmeraldFontRef.has_rom_font(AssetDBRef.DEFAULT_CACHE_DIR, false)
	var no_rom_modes: Array[bool] = [true]
	if has_rom:
		no_rom_modes.append(false)

	# 1. Washington DC save: 1 postcard found, Calder log collected (691 chars!), all hoods open,
	#    mix of active/available/completed quests, familiarity days, cleared interior, unlocked move tutor.
	_reset_db("city:washington-dc")
	for h_id in [
		"hood:washington-dc:national-mall", "hood:washington-dc:tidal-basin",
		"hood:washington-dc:dupont-circle", "hood:washington-dc:capitol-hill",
		"hood:washington-dc:union-station", "hood:washington-dc:georgetown",
		"hood:washington-dc:woodley-park", "hood:washington-dc:lincoln-memorial",
	]:
		DB.upsert_neighbourhood_state(h_id, "city:washington-dc", 2, "pick", 1)
	for fin_h in [
		"hood:washington-dc:tidal-basin", "hood:washington-dc:dupont-circle",
		"hood:washington-dc:capitol-hill", "hood:washington-dc:union-station",
		"hood:washington-dc:georgetown",
	]:
		DB.upsert_neighbourhood_state(fin_h, "city:washington-dc", 3, "pick", 1)
	DB.set_key_item_flag("field_kit", 1, 1)
	DB.set_key_item_flag("air_space_tutor", 1, 2)
	DB.upsert_quest_state("dc_main_national_mall", "active", 0, "{}", 1, 0)
	DB.upsert_quest_state("dc_main_lincoln_memorial", "active", 2, "{}", 2, 0)
	DB.upsert_quest_state("dc_main_tidal_basin", "completed", 2, "{}", 1, 1)
	DB.upsert_quest_state("dc_key_bicycle", "active", 0, "{}", 1, 0)
	DB.add_journal_log("calder_the_untended", "calder_log", "city:washington-dc", 3)
	DB.add_journal_log("dc_postcard_01", "postcard", "city:washington-dc", 2)
	DB.record_place_familiarity_day("city:washington-dc", 1)
	DB.record_place_familiarity_day("city:washington-dc", 2)
	DB.record_place_familiarity_day("city:washington-dc", 3)
	DB.mark_interior_cleared("dc:washington-monument", "city:washington-dc", 1)

	var long_log := ""
	for log_v in ((JSON.parse_string(FileAccess.get_file_as_string("res://data/lore/washington-dc/calder_logs.json")) as Dictionary).values().filter(func(v: Variant) -> bool: return v is Array)[0] as Array):
		if str((log_v as Dictionary)["id"]) == "calder_the_untended":
			long_log = str((log_v as Dictionary).get("body", (log_v as Dictionary).get("text", "")))
	for nr in no_rom_modes:
		var js: Control = j_scr.new() as Control
		add_child(js)
		js.call("open_for_db", DB, "city:washington-dc", AssetDBRef.DEFAULT_CACHE_DIR, nr)
		# (c) DC with 1 postcard found reads "1/3 Washington DC Postcards"
		js.call("switch_tab", 3)
		if not _audit_contains_text(js, "1/3 Washington DC Postcards"):
			remove_child(js); js.free()
			return "(c): DC POSTCARDS tab missing '1/3 Washington DC Postcards' (no_rom=%s)" % str(nr)
		# Verify 691-char Calder log renders & fits without scrolling
		js.call("switch_tab", 2)
		if not _audit_contains_text(js, "Every city south of the Potomac"):
			remove_child(js); js.free()
			return "(e): DC CALDER LOGS missing calder_the_untended text (no_rom=%s)" % str(nr)
		var dc_err := _pages_say(js, long_log, "DC(no_rom=%s) Calder log" % str(nr))
		if dc_err.is_empty() and nr and int(js.call("detail_pages_for_test")) < 2:
			dc_err = "the longest log must need two pages in the tests' own letters"
		if dc_err.is_empty():
			dc_err = _audit_all_tabs_and_entries(js, "DC(no_rom=%s)" % str(nr))
		remove_child(js)
		js.free()
		if not dc_err.is_empty():
			return "(e): " + dc_err

	# Also audit all 3 DC postcards collected and every step of every DC quest
	for pc_id in ["dc_postcard_02", "dc_postcard_03"]:
		DB.add_journal_log(pc_id, "postcard", "city:washington-dc", 3)
	for nr in no_rom_modes:
		var js_dc3: Control = j_scr.new() as Control
		add_child(js_dc3)
		js_dc3.call("open_for_db", DB, "city:washington-dc", AssetDBRef.DEFAULT_CACHE_DIR, nr)
		js_dc3.call("switch_tab", 3)
		if not _audit_contains_text(js_dc3, "3/3 Washington DC Postcards"):
			remove_child(js_dc3); js_dc3.free()
			return "(c): DC 3/3 POSTCARDS header missing (no_rom=%s)" % str(nr)
		var dc3_err := _audit_all_tabs_and_entries(js_dc3, "DC3(no_rom=%s)" % str(nr))
		remove_child(js_dc3)
		js_dc3.free()
		if not dc3_err.is_empty():
			return "(e): " + dc3_err
	var dc_steps_err := _audit_all_quest_steps(j_scr, "city:washington-dc", no_rom_modes)
	if not dc_steps_err.is_empty():
		return "(e): " + dc_steps_err

	# 2. Philadelphia save: 0 postcards -> "0/3 Philadelphia Postcards", all 8 main hoods open + field_kit
	_reset_db("city:philadelphia")
	for ph_id in [
		"hood:philadelphia:market-east", "hood:philadelphia:logan-square",
		"hood:philadelphia:south-street", "hood:philadelphia:fairmount",
		"hood:philadelphia:university-city", "hood:philadelphia:south-philadelphia",
		"hood:philadelphia:wissahickon", "hood:philadelphia:old-city",
	]:
		DB.upsert_neighbourhood_state(ph_id, "city:philadelphia", 2, "pick", 1)
	for fin_ph in [
		"hood:philadelphia:market-east", "hood:philadelphia:logan-square",
		"hood:philadelphia:south-street", "hood:philadelphia:fairmount",
		"hood:philadelphia:university-city",
	]:
		DB.upsert_neighbourhood_state(fin_ph, "city:philadelphia", 3, "pick", 1)
	DB.set_key_item_flag("field_kit", 1, 1)
	DB.upsert_quest_state("phl_main_south_philadelphia", "active", 0, "{\"seq_idx\": 1}", 1, 0)
	DB.upsert_quest_state("phl_main_old_city", "active", 3, "{}", 2, 0)
	DB.upsert_quest_state("phl_main_market_east", "completed", 5, "{}", 1, 1)

	for nr in no_rom_modes:
		var js_ph: Control = j_scr.new() as Control
		add_child(js_ph)
		js_ph.call("open_for_db", DB, "city:philadelphia", AssetDBRef.DEFAULT_CACHE_DIR, nr)
		js_ph.call("switch_tab", 3)
		if not _audit_contains_text(js_ph, "0/3 Philadelphia Postcards") or not _audit_contains_text(js_ph, "Nothing written here yet."):
			remove_child(js_ph); js_ph.free()
			return "(c): Philadelphia POSTCARDS missing '0/3 Philadelphia Postcards' or empty message (no_rom=%s)" % str(nr)
		var ph_err := _audit_all_tabs_and_entries(js_ph, "PHL(no_rom=%s)" % str(nr))
		remove_child(js_ph)
		js_ph.free()
		if not ph_err.is_empty():
			return "(e): " + ph_err

	# Also check Philadelphia with all 3 postcards collected
	for pc_id in ["phl_postcard_01", "phl_postcard_02", "phl_postcard_03"]:
		DB.add_journal_log(pc_id, "postcard", "city:philadelphia", 2)
	for nr in no_rom_modes:
		var js_ph3: Control = j_scr.new() as Control
		add_child(js_ph3)
		js_ph3.call("open_for_db", DB, "city:philadelphia", AssetDBRef.DEFAULT_CACHE_DIR, nr)
		js_ph3.call("switch_tab", 3)
		if not _audit_contains_text(js_ph3, "3/3 Philadelphia Postcards") or not _audit_contains_text(js_ph3, "pretzels were still warm"):
			remove_child(js_ph3); js_ph3.free()
			return "(c): Philadelphia 3/3 POSTCARDS text missing (no_rom=%s)" % str(nr)
		var ph3_err := _audit_all_tabs_and_entries(js_ph3, "PHL3(no_rom=%s)" % str(nr))
		remove_child(js_ph3)
		js_ph3.free()
		if not ph3_err.is_empty():
			return "(e): " + ph3_err
	var ph_steps_err := _audit_all_quest_steps(j_scr, "city:philadelphia", no_rom_modes)
	if not ph_steps_err.is_empty():
		return "(e): " + ph_steps_err
	return ""


func _audit_all_quest_steps(j_scr: GDScript, place_id: String, no_rom_modes: Array[bool]) -> String:
	var all_q: Array = QuestEngineRef.list_quest_defs(place_id)
	var max_steps := 0
	for q_v in all_q:
		if q_v is Dictionary:
			var steps: Array = (q_v as Dictionary).get("steps", []) as Array
			max_steps = maxi(max_steps, steps.size())
	for step_i in range(max_steps):
		for q_v in all_q:
			if q_v is Dictionary:
				var qd: Dictionary = q_v as Dictionary
				var steps: Array = qd.get("steps", []) as Array
				if step_i < steps.size():
					DB.upsert_quest_state(str(qd.get("id", "")), "active", step_i, "{}", 1, 0)
		for nr in no_rom_modes:
			var js: Control = j_scr.new() as Control
			add_child(js)
			js.call("open_for_db", DB, place_id, AssetDBRef.DEFAULT_CACHE_DIR, nr)
			js.call("switch_tab", 0)
			var cnt := int(js.call("get_tab_entry_count", 0))
			for ei in range(cnt):
				js.call("select_entry", ei)
				var ovs: Array = js.call("get_overflow_entries") as Array
				if not ovs.is_empty():
					var first: Dictionary = ovs[0] as Dictionary
					remove_child(js); js.free()
					return "%s(step=%d,no_rom=%s) text overflow in %s: measured=(%d,%d) box=(%d,%d) text=%s" % [
						place_id, step_i, str(nr), str(first.get("source", "")),
						int(first.get("measured_w", 0)), int(first.get("measured_h", 0)),
						int(first.get("box_w", 0)), int(first.get("box_h", 0)),
						str(first.get("text", "")).substr(0, 80),
					]
			remove_child(js)
			js.free()
	return ""


func run_test() -> bool:
	for fn in [
		Callable(self, "_check_a_b_d_walk_open_tabs_close_and_move"),
		Callable(self, "_check_c_and_e_dc_and_philadelphia_fit"),
	]:
		var err: String = str(fn.call())
		if not err.is_empty():
			push_error("FAIL [journal_screen_test]: " + err)
			_cleanup_db()
			return false
	_cleanup_db()
	var rom_tag := "rom_and_fallback" if EmeraldFontRef.has_rom_font(AssetDBRef.DEFAULT_CACHE_DIR, false) else "fallback"
	print("[JOURNAL SCREEN TEST OK] a_open_quests=PASS b_tabs_wrap_empty=PASS c_postcards_dc_phl=PASS d_close_and_move=PASS e_text_fit=%s" % rom_tag)
	return true
