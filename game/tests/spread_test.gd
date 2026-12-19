extends Node

## game/tests/spread_test.gd — City Completion Spread, Catch-Up & Not-Built-Yet Guards (Item 180 / M242)
## Contract: docs/agent_execution_guide.md §3.2 step 7(a)-(e); docs/implementation_plan_caricature_rollout.md §4.2-§4.3.

const SPREAD_SERVICE_PATH := "res://world/spread_service.gd"
const MainScript := preload("res://scenes/main.gd")
const TownMapScene := preload("res://scenes/town_map.tscn")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")

const TEST_ROOT := "user://test/spread"
const TEST_DB_PATH := "user://test/spread/test.db"
const TEST_DB_TMP := "user://test/spread/test.db.tmp"

const DC_EXPECTED_NEIGHBOURS: Array[String] = [
	"city:philadelphia",
	"city:pittsburgh",
	"site:cherry-springs",
	"site:wright-brothers",
	"site:cape-hatteras",
]


static func _rm_tree(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path):
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
		return
	var da := DirAccess.open(abs_path)
	if da != null:
		da.list_dir_begin()
		var fn := da.get_next()
		while not fn.is_empty():
			if fn != "." and fn != "..":
				var child := abs_path.path_join(fn)
				if da.current_is_dir():
					_rm_tree(child)
				else:
					DirAccess.remove_absolute(child)
			fn = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(abs_path)


func _cleanup_db() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var abs_p := ProjectSettings.globalize_path(TEST_DB_PATH + str(suf))
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)


func _teardown() -> void:
	_cleanup_db()
	_rm_tree(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _reset_db() -> void:
	_cleanup_db()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	DB.insert_distort_entry("city:washington-dc", 100, "starter")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:washington-dc")


func _seed_dc_five_finished() -> void:
	var hoods := [
		"hood:washington-dc:national-mall",
		"hood:washington-dc:dupont-circle",
		"hood:washington-dc:tidal-basin",
		"hood:washington-dc:capitol-hill",
		"hood:washington-dc:union-station",
	]
	for i in range(hoods.size()):
		DB.upsert_neighbourhood_state(hoods[i], "city:washington-dc", 3, "pick", 100 + i)
	DB.upsert_neighbourhood_state("hood:washington-dc:lincoln-memorial", "city:washington-dc", 2, "finale", 110)


func _spread_entries_map() -> Dictionary:
	var out: Dictionary = {}
	for row_v in DB.get_all_distort_entries():
		if row_v is Dictionary:
			var row: Dictionary = row_v as Dictionary
			if str(row.get("reason", "")) == "spread":
				out[str(row.get("place_id", ""))] = row
	return out


func _sorted_keys(d: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k in d.keys():
		out.append(str(k))
	out.sort()
	return out


func _expected_dc_sorted() -> Array[String]:
	var out: Array[String] = DC_EXPECTED_NEIGHBOURS.duplicate()
	out.sort()
	return out


func _free_node(n: Node) -> void:
	if n != null and is_instance_valid(n):
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		n.free()


## (a, falsifying) Finishing DC's finale through QuestEngine adds exactly DC's 5 neighbours with reason "spread".
func _check_a_finish_dc_spreads() -> String:
	_reset_db()
	_seed_dc_five_finished()
	var fin := QuestEngineRef.finish_neighbourhood_shared(
		DB, "hood:washington-dc:lincoln-memorial", {"game_day": 1, "place_id": "city:washington-dc"}
	)
	if not bool(fin.get("ok", false)) or not bool(fin.get("city_complete", false)):
		return "(a): DC finale did not complete: %s" % str(fin)
	var spread_map := _spread_entries_map()
	var got := _sorted_keys(spread_map)
	var exp := _expected_dc_sorted()
	if got != exp:
		return "(a): expected 5 DC spread entries %s, got %s" % [str(exp), str(got)]
	var starter_row: Dictionary = DB.get_distort_entry("city:washington-dc")
	if str(starter_row.get("reason", "")) != "starter":
		return "(a): DC starter entry mutated: %s" % str(starter_row)
	return ""


## (b) Finishing DC again or calling catch_up twice adds nothing more and removes nothing.
func _check_b_idempotent() -> String:
	if not ResourceLoader.exists(SPREAD_SERVICE_PATH):
		return "(b): missing res://world/spread_service.gd"
	var ss_scr: Script = load(SPREAD_SERVICE_PATH) as Script
	if ss_scr == null:
		return "(b): failed to load res://world/spread_service.gd"
	_reset_db()
	_seed_dc_five_finished()
	QuestEngineRef.finish_neighbourhood_shared(
		DB, "hood:washington-dc:lincoln-memorial", {"game_day": 1, "place_id": "city:washington-dc"}
	)
	var before_all: Array = DB.get_all_distort_entries()
	QuestEngineRef.finish_neighbourhood_shared(
		DB, "hood:washington-dc:lincoln-memorial", {"game_day": 2, "place_id": "city:washington-dc"}
	)
	var added1: Array = ss_scr.call("catch_up", DB, 500) as Array
	var added2: Array = ss_scr.call("catch_up", DB, 501) as Array
	var after_all: Array = DB.get_all_distort_entries()
	if not added1.is_empty() or not added2.is_empty():
		return "(b): catch_up added duplicates: run1=%s run2=%s" % [str(added1), str(added2)]
	if before_all.size() != 6 or after_all.size() != 6:
		return "(b): distort_list count changed (%d -> %d, expected 6)" % [before_all.size(), after_all.size()]
	if _sorted_keys(_spread_entries_map()) != _expected_dc_sorted():
		return "(b): spread entries altered after repeat finish/catch_up"
	return ""


## (c, falsifying) A save with DC complete and no spread rows gets the 5 from catch_up (and open_home_hub).
func _check_c_catch_up() -> String:
	_reset_db()
	_seed_dc_five_finished()
	DB.upsert_neighbourhood_state("hood:washington-dc:lincoln-memorial", "city:washington-dc", 3, "finale", 120)
	if not _spread_entries_map().is_empty():
		return "(c): unexpected pre-existing spread rows"

	if ResourceLoader.exists(SPREAD_SERVICE_PATH):
		var ss_scr: Script = load(SPREAD_SERVICE_PATH) as Script
		var added: Array = ss_scr.call("catch_up", DB, 900) as Array
		var added_sorted: Array[String] = []
		for a in added:
			added_sorted.append(str(a))
		added_sorted.sort()
		if added_sorted != _expected_dc_sorted():
			return "(c): catch_up returned %s, expected %s" % [str(added_sorted), str(_expected_dc_sorted())]
		if _sorted_keys(_spread_entries_map()) != _expected_dc_sorted():
			return "(c): catch_up did not persist all 5 spread entries"
		# Also verify open_home_hub runs catch_up automatically on a legacy completed-DC save
		DB.execute_query("DELETE FROM distort_list WHERE reason = 'spread';")
	var main_node: Node = MainScript.new()
	main_node.set_meta("skip_ready_boot", true)
	add_child(main_node)
	var hub: Node = main_node.open_home_hub("res://assets", true)
	var got_after_hub := _sorted_keys(_spread_entries_map())
	_free_node(hub)
	_free_node(main_node)
	if got_after_hub != _expected_dc_sorted():
		return "(c): open_home_hub catch_up gave %s, expected %s" % [str(got_after_hub), str(_expected_dc_sorted())]
	return ""


## (d, falsifying) On TownMap, city:providence (lit, not ready) stays enabled ("●", Status: Not built yet)
## and clicking it sets "Not built yet: Providence", while DC (complete, ready) stays ◎ with Status: City Complete.
func _check_d_town_map_states() -> String:
	_reset_db()
	_seed_dc_five_finished()
	DB.upsert_neighbourhood_state("hood:washington-dc:lincoln-memorial", "city:washington-dc", 3, "finale", 120)
	DB.insert_distort_entry("city:providence", 121, "spread")

	var tm: Control = TownMapScene.instantiate() as Control
	add_child(tm)
	tm.call("load_places_from_config", "res://config/famous_places.json")

	var prov_btn: Button = tm.call("get_marker", "city:providence") as Button
	var dc_btn: Button = tm.call("get_marker", "city:washington-dc") as Button
	var errs: Array[String] = []
	if prov_btn == null:
		errs.append("missing city:providence marker")
	else:
		if prov_btn.disabled:
			errs.append("city:providence button must remain enabled (disabled=false)")
		if prov_btn.text != "●":
			errs.append("city:providence text='%s' expected '●'" % prov_btn.text)
		if not prov_btn.tooltip_text.contains("Status: Not built yet"):
			errs.append("city:providence tooltip missing 'Status: Not built yet': '%s'" % prov_btn.tooltip_text)
		prov_btn.pressed.emit()
		if tm.info_label == null or tm.info_label.text != "Not built yet: Providence":
			errs.append("city:providence click info_label='%s' expected 'Not built yet: Providence'" % (tm.info_label.text if tm.info_label != null else "<null>"))
	if dc_btn == null:
		errs.append("missing city:washington-dc marker")
	else:
		if dc_btn.disabled:
			errs.append("city:washington-dc button must remain enabled")
		if dc_btn.text != "◎":
			errs.append("city:washington-dc text='%s' expected '◎'" % dc_btn.text)
		if not dc_btn.tooltip_text.contains("Status: City Complete"):
			errs.append("city:washington-dc tooltip missing 'Status: City Complete': '%s'" % dc_btn.tooltip_text)
	_free_node(tm)
	if not errs.is_empty():
		return "(d): " + "; ".join(PackedStringArray(errs))
	return ""


## (e, falsifying) distort_to_place("city:providence") returns null & opens no map view;
## select_place("city:providence") returns false, emits no place_selected, sets "Not built yet: Providence".
func _check_e_unbuilt_refused() -> String:
	_reset_db()
	DB.insert_distort_entry("city:providence", 125, "spread")
	var main_node: Node = MainScript.new()
	main_node.set_meta("skip_ready_boot", true)
	add_child(main_node)
	var before_children := main_node.get_child_count()
	var mv: Node = main_node.distort_to_place("city:providence", true)
	var after_children := main_node.get_child_count()
	var errs: Array[String] = []
	if mv != null:
		errs.append("distort_to_place('city:providence') returned non-null node %s" % str(mv))
		_free_node(mv)
	if after_children != before_children:
		errs.append("distort_to_place('city:providence') changed child count (%d -> %d)" % [before_children, after_children])

	var tm: Control = TownMapScene.instantiate() as Control
	main_node.add_child(tm)
	tm.call("load_places_from_config", "res://config/famous_places.json")
	var emitted := {"count": 0}
	tm.connect("place_selected", func(_pid: String, _lat: float, _lon: float): emitted["count"] += 1)
	var sel_ok: bool = bool(tm.call("select_place", "city:providence"))
	if sel_ok:
		errs.append("select_place('city:providence') returned true")
	if int(emitted["count"]) != 0:
		errs.append("select_place('city:providence') emitted place_selected (%d)" % int(emitted["count"]))
	if tm.info_label == null or tm.info_label.text != "Not built yet: Providence":
		errs.append("info_label='%s' expected 'Not built yet: Providence'" % (tm.info_label.text if tm.info_label != null else "<null>"))
	_free_node(tm)
	_free_node(main_node)
	if not errs.is_empty():
		return "(e): " + "; ".join(PackedStringArray(errs))
	return ""


func run_test() -> bool:
	var errors: Array[String] = []
	for err in [
		_check_a_finish_dc_spreads(),
		_check_b_idempotent(),
		_check_c_catch_up(),
		_check_d_town_map_states(),
		_check_e_unbuilt_refused(),
	]:
		if not err.is_empty():
			errors.append(err)
	_teardown()
	if not errors.is_empty():
		for e in errors:
			push_error("FAIL [spread_test]: " + e)
		return false
	print("[SPREAD TEST OK] a_finish_spread=PASS b_idempotent=PASS c_catch_up=PASS d_town_map=PASS e_unbuilt_refused=PASS")
	return true
