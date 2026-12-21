extends Node

## game/tests/quest_ready_city_test.gd — Item 216 (M278, F187–F189)
## Verifies:
##   (a, falsifying) Rowhouse Letters stays locked/unoffered and omitted from Journal AVAILABLE while
##                   Pittsburgh is ready=false, and becomes available/offered when Pittsburgh is ready=true;
##   (b) An already-started cross-city quest stays active and advances even if its step's city is unready;
##   (c, falsifying) Kazimierz (pit_sd_bogdan_son) says his own two lines before deliver_letters,
##                   and says his two npc_after_lines after deliver_letters and after completion;
##   (d, falsifying) A lit-but-unbuilt marker on TownMap is enabled ("●", "Status: Not built yet")
##                   and pressing it sets InfoLabel to "Not built yet: <name>".

const QuestEngineRef := preload("res://quests/quest_engine.gd")
const JournalServiceRef := preload("res://quests/journal_service.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const TownMapScene := preload("res://scenes/town_map.tscn")
const JournalScreenScript := preload("res://ui/journal_screen.gd")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")

const TEST_ROOT := "user://test/quest_ready_city_test"
const TEST_DB_PATH := "user://test/quest_ready_city_test/test.db"
const TEST_DB_TMP := "user://test/quest_ready_city_test/test.db.tmp"
const TEST_NH_PATH := "user://test/quest_ready_city_test/neighbourhoods_pit_unready.json"

const KAZIMIERZ_OWN_LINES: Array[String] = [
	"I came here for a job at the terminal the week before the grid went. I never got home to Philadelphia.",
	"My father's still there, I hope. Ten winters, and no road east I'd trust. I think of him every morning.",
]

const KAZIMIERZ_AFTER_LINES: Array[String] = [
	"I read one of his letters every morning now. He writes about the bakery queue, the weather, the neighbours' dogs.",
	"He's alive, and he never stopped writing. One day, when the roads hold that far, I'll walk east and knock on his door.",
]


func _cleanup() -> void:
	DB.close()
	NeighbourhoodsRef.set_config_path_for_tests("")
	QuestEngineRef.set_quests_dir_override("")
	QuestEngineRef.set_lore_dir_override("")
	QuestEngineRef.clear_cache()
	var abs_root := ProjectSettings.globalize_path(TEST_ROOT)
	if DirAccess.dir_exists_absolute(abs_root):
		DataPackImporterRef._remove_dir_recursive(abs_root)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _reset_db() -> void:
	_cleanup()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", "city:philadelphia")
	DB.insert_distort_entry("city:philadelphia", 100, "starter")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:philadelphia")
	DB.upsert_neighbourhood_state("hood:philadelphia:south-philadelphia", "city:philadelphia", 2, "pick", 1)


func _write_pit_unready_roster() -> String:
	var doc := JSON.parse_string(FileAccess.get_file_as_string("res://config/neighbourhoods.json")) as Dictionary
	var cities: Array = doc.get("cities", []) as Array
	for i in range(cities.size()):
		if cities[i] is Dictionary and str((cities[i] as Dictionary).get("place_id", "")) == "city:pittsburgh":
			var c: Dictionary = (cities[i] as Dictionary).duplicate(true)
			c["ready"] = false
			cities[i] = c
	doc["cities"] = cities
	var abs_p := ProjectSettings.globalize_path(TEST_NH_PATH)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var fh := FileAccess.open(abs_p, FileAccess.WRITE)
	if fh != null:
		fh.store_string(JSON.stringify(doc))
		fh.close()
	return TEST_NH_PATH


func _has_static_method(scr: Script, method_name: String) -> bool:
	for m in scr.get_script_method_list():
		if str(m.get("name", "")) == method_name:
			return true
	return false


func _journal_available_ids(place_id: String) -> Array[String]:
	var out: Array[String] = []
	var sum := JournalServiceRef.get_quests_summary(DB, place_id, AssetDBRef.DEFAULT_CACHE_DIR)
	for entry_v in (sum.get("available", []) as Array):
		if entry_v is Dictionary:
			out.append(str((entry_v as Dictionary).get("id", "")))
	return out


func _journal_screen_visible_ids(place_id: String) -> Array[String]:
	var j_scr := load("res://ui/journal_screen.gd") as GDScript
	var js: Control = j_scr.new() as Control
	add_child(js)
	js.call("open_for_db", DB, place_id, AssetDBRef.DEFAULT_CACHE_DIR, true)
	var out: Array[String] = []
	for q_v in (js.call("get_visible_quests") as Array):
		if q_v is Dictionary:
			out.append(str((q_v as Dictionary).get("id", "")))
	remove_child(js)
	js.free()
	return out


func _dialog_lines_str(dlg_lines: Array) -> Array[String]:
	var out: Array[String] = []
	for l in dlg_lines:
		out.append(str(l))
	return out


func _check_a_ready_city_gating() -> String:
	_reset_db()
	NeighbourhoodsRef.set_config_path_for_tests("")
	if not NeighbourhoodsRef.is_ready("city:pittsburgh"):
		return "(a): precondition expected city:pittsburgh ready=true in default roster"

	NeighbourhoodsRef.set_config_path_for_tests(_write_pit_unready_roster())
	var st_locked := str(QuestEngineRef.get_quest_status(DB, "phl_side_rowhouse_letters", {"place_id": "city:philadelphia"}).get("status", ""))
	if st_locked != "locked":
		return "(a): Rowhouse Letters status='%s' expected 'locked' while Pittsburgh ready=false" % st_locked
	if _journal_available_ids("city:philadelphia").has("phl_side_rowhouse_letters"):
		return "(a): JournalService listed Rowhouse Letters as available while Pittsburgh ready=false"
	if _journal_screen_visible_ids("city:philadelphia").has("phl_side_rowhouse_letters"):
		return "(a): JournalScreen listed Rowhouse Letters while Pittsburgh ready=false"
	var bogdan_blocked := QuestEngineRef.on_talk_npc(DB, "phl_sp_letter_writer", {"place_id": "city:philadelphia", "game_day": 1})
	if bool(bogdan_blocked.get("started", false)) or bool(bogdan_blocked.get("handled", false)):
		return "(a): Bogdan offered Rowhouse Letters while Pittsburgh ready=false: %s" % str(bogdan_blocked)

	var rl_def := QuestEngineRef.get_quest_def("phl_side_rowhouse_letters")
	var qe_scr: Script = QuestEngineRef
	if not _has_static_method(qe_scr, "steps_reach_ready_places"):
		return "(a): QuestEngine missing static func steps_reach_ready_places"
	if bool(qe_scr.call("steps_reach_ready_places", rl_def)):
		return "(a): steps_reach_ready_places returned true while Pittsburgh ready=false"

	NeighbourhoodsRef.set_config_path_for_tests("")
	if not bool(qe_scr.call("steps_reach_ready_places", rl_def)):
		return "(a): steps_reach_ready_places returned false when Pittsburgh ready=true"
	var st_avail := str(QuestEngineRef.get_quest_status(DB, "phl_side_rowhouse_letters", {"place_id": "city:philadelphia"}).get("status", ""))
	if st_avail != "available":
		return "(a): Rowhouse Letters status='%s' expected 'available' when Pittsburgh ready=true" % st_avail
	if not _journal_available_ids("city:philadelphia").has("phl_side_rowhouse_letters"):
		return "(a): JournalService omitted Rowhouse Letters when Pittsburgh ready=true"
	if not _journal_screen_visible_ids("city:philadelphia").has("phl_side_rowhouse_letters"):
		return "(a): JournalScreen omitted Rowhouse Letters when Pittsburgh ready=true"
	var bogdan_ok := QuestEngineRef.on_talk_npc(DB, "phl_sp_letter_writer", {"place_id": "city:philadelphia", "game_day": 1})
	if not bool(bogdan_ok.get("started", false)) or str(bogdan_ok.get("quest_id", "")) != "phl_side_rowhouse_letters":
		return "(a): Bogdan failed to start Rowhouse Letters when Pittsburgh ready=true: %s" % str(bogdan_ok)
	return ""


func _check_b_active_quest_continues_if_unready() -> String:
	_reset_db()
	NeighbourhoodsRef.set_config_path_for_tests("")
	var st := QuestEngineRef.on_talk_npc(DB, "phl_sp_letter_writer", {"place_id": "city:philadelphia", "game_day": 1})
	if not bool(st.get("started", false)):
		return "(b): failed to start Rowhouse Letters with Pittsburgh ready=true"

	NeighbourhoodsRef.set_config_path_for_tests(_write_pit_unready_roster())
	if NeighbourhoodsRef.is_ready("city:pittsburgh"):
		return "(b): failed to override city:pittsburgh ready=false"
	var st_act := str(QuestEngineRef.get_quest_status(DB, "phl_side_rowhouse_letters", {"place_id": "city:philadelphia"}).get("status", ""))
	if st_act != "active":
		return "(b): started quest lost active status when Pittsburgh became unready: '%s'" % st_act

	DB.insert_distort_entry("city:pittsburgh", 120, "spread")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:pittsburgh")
	DB.upsert_neighbourhood_state("hood:pittsburgh:strip-district", "city:pittsburgh", 2, "pick", 1)
	var adv := QuestEngineRef.on_talk_npc(DB, "pit_sd_bogdan_son", {"place_id": "city:pittsburgh", "game_day": 2})
	NeighbourhoodsRef.set_config_path_for_tests("")
	if not bool(adv.get("handled", false)) or int(adv.get("step_index", -1)) != 1 or bool(adv.get("completed", true)):
		return "(b): active quest step deliver_letters failed to advance when Pittsburgh ready=false: %s" % str(adv)
	return ""


func _check_c_kazimierz_after_lines() -> String:
	_reset_db()
	NeighbourhoodsRef.set_config_path_for_tests("")
	DB.insert_distort_entry("city:pittsburgh", 120, "spread")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:pittsburgh")
	DB.upsert_neighbourhood_state("hood:pittsburgh:strip-district", "city:pittsburgh", 2, "pick", 1)

	var iv: Node2D = InteriorViewScript.new()
	add_child(iv)
	if not iv.load_interior("pittsburgh:sd-rowhouse-flat", 0, "", true):
		remove_child(iv); iv.free()
		return "(c): failed to load pittsburgh:sd-rowhouse-flat"
	iv.enable_walking(Vector2i(8, 6), "N", {"place_id": "city:pittsburgh", "return_area_id": "hood:pittsburgh:strip-district"}, null, DB)
	iv.get_player_walker().live_input_enabled = false

	# Before deliver_letters: Kazimierz speaks his own two lines from sd-rowhouse-flat.json
	var pre_q := QuestEngineRef.on_talk_npc(DB, "pit_sd_bogdan_son", {"place_id": "city:pittsburgh", "game_day": 1})
	if bool(pre_q.get("handled", false)):
		remove_child(iv); iv.free()
		return "(c): QuestEngine handled pit_sd_bogdan_son before Rowhouse Letters started: %s" % str(pre_q)
	iv.trigger_interact_for_walker()
	var pre_lines := _dialog_lines_str(iv.get_dialogue_box().get_all_lines() as Array)
	iv.get_dialogue_box().close()
	if pre_lines != KAZIMIERZ_OWN_LINES:
		remove_child(iv); iv.free()
		return "(c): pre-quest lines mismatch: got=%s exp=%s" % [str(pre_lines), str(KAZIMIERZ_OWN_LINES)]

	# Start Rowhouse Letters and advance step 0 (deliver_letters) via InteriorView talk
	var started := QuestEngineRef.on_talk_npc(DB, "phl_sp_letter_writer", {"place_id": "city:philadelphia", "game_day": 1})
	if not bool(started.get("started", false)):
		remove_child(iv); iv.free()
		return "(c): failed to start Rowhouse Letters"
	iv.trigger_interact_for_walker()
	iv.get_dialogue_box().close()
	var mid_st := QuestEngineRef.get_quest_status(DB, "phl_side_rowhouse_letters", {"place_id": "city:philadelphia"})
	if str(mid_st.get("status", "")) != "active" or int(mid_st.get("step_index", -1)) != 1:
		remove_child(iv); iv.free()
		return "(c): deliver_letters did not advance to bring_reply (step 1): %s" % str(mid_st)

	# After deliver_letters while quest is active on bring_reply: Kazimierz says npc_after_lines
	iv.trigger_interact_for_walker()
	var mid_lines := _dialog_lines_str(iv.get_dialogue_box().get_all_lines() as Array)
	iv.get_dialogue_box().close()
	if mid_lines != KAZIMIERZ_AFTER_LINES:
		remove_child(iv); iv.free()
		return "(c): active-after-step Kazimierz lines mismatch: got=%s exp=%s" % [str(mid_lines), str(KAZIMIERZ_AFTER_LINES)]
	var mid_q := QuestEngineRef.on_talk_npc(DB, "pit_sd_bogdan_son", {"place_id": "city:pittsburgh", "game_day": 1})
	if not bool(mid_q.get("handled", false)) or str(mid_q.get("speaker", "")) != "Kazimierz" or _dialog_lines_str(mid_q.get("lines", []) as Array) != KAZIMIERZ_AFTER_LINES:
		remove_child(iv); iv.free()
		return "(c): active-after-step on_talk_npc mismatch: %s" % str(mid_q)

	# After quest completes: Kazimierz keeps saying npc_after_lines for good
	var comp := QuestEngineRef.on_talk_npc(DB, "phl_sp_letter_writer", {"place_id": "city:philadelphia", "game_day": 2})
	if not bool(comp.get("completed", false)):
		remove_child(iv); iv.free()
		return "(c): Rowhouse Letters failed to complete on bring_reply: %s" % str(comp)
	iv.trigger_interact_for_walker()
	var done_lines := _dialog_lines_str(iv.get_dialogue_box().get_all_lines() as Array)
	iv.get_dialogue_box().close()
	remove_child(iv); iv.free()
	if done_lines != KAZIMIERZ_AFTER_LINES:
		return "(c): post-completion Kazimierz lines mismatch: got=%s exp=%s" % [str(done_lines), str(KAZIMIERZ_AFTER_LINES)]
	var done_q := QuestEngineRef.on_talk_npc(DB, "pit_sd_bogdan_son", {"place_id": "city:pittsburgh", "game_day": 2})
	if not bool(done_q.get("handled", false)) or str(done_q.get("speaker", "")) != "Kazimierz" or _dialog_lines_str(done_q.get("lines", []) as Array) != KAZIMIERZ_AFTER_LINES:
		return "(c): post-completion on_talk_npc mismatch: %s" % str(done_q)
	return ""


func _check_d_town_map_unbuilt_click() -> String:
	_reset_db()
	NeighbourhoodsRef.set_config_path_for_tests("")
	DB.insert_distort_entry("city:providence", 121, "spread")
	var tm: Control = TownMapScene.instantiate() as Control
	add_child(tm)
	tm.call("load_places_from_config", "res://config/famous_places.json")
	var emitted := {"count": 0}
	tm.connect("place_selected", func(_pid: String, _lat: float, _lon: float): emitted["count"] += 1)
	var btn: Button = tm.call("get_marker", "city:providence") as Button
	var errs: Array[String] = []
	if btn == null:
		errs.append("missing city:providence marker")
	else:
		if btn.disabled:
			errs.append("lit-unbuilt marker must be enabled (disabled=false)")
		if btn.text != "●":
			errs.append("lit-unbuilt marker text='%s' expected '●'" % btn.text)
		if not btn.tooltip_text.contains("Status: Not built yet"):
			errs.append("lit-unbuilt tooltip missing 'Status: Not built yet': '%s'" % btn.tooltip_text)
		btn.pressed.emit()
		if int(emitted["count"]) != 0:
			errs.append("pressing lit-unbuilt marker emitted place_selected")
		var info_txt := str(tm.info_label.text) if tm.info_label != null else "<null>"
		if info_txt != "Not built yet: Providence":
			errs.append("info_label='%s' expected 'Not built yet: Providence'" % info_txt)
	remove_child(tm)
	tm.free()
	if not errs.is_empty():
		return "(d): " + "; ".join(PackedStringArray(errs))
	return ""


func run_test() -> bool:
	var errors: Array[String] = []
	for err in [
		_check_a_ready_city_gating(),
		_check_b_active_quest_continues_if_unready(),
		_check_c_kazimierz_after_lines(),
		_check_d_town_map_unbuilt_click(),
	]:
		if not err.is_empty():
			errors.append(err)
	_cleanup()
	if not errors.is_empty():
		for e in errors:
			push_error("FAIL [quest_ready_city_test]: " + e)
		return false
	print("[QUEST READY CITY TEST OK] a_ready_gate=PASS b_active_continues=PASS c_kazimierz_after_lines=PASS d_unbuilt_click=PASS")
	return true
