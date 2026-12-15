extends Node

## game/tests/place_neutral_test.gd — Place-Neutrality & Multi-City Fixture Tests (Item 179 / M241)
## Contract: docs/implementation_plan_caricature_rollout.md §4.1; docs/agent_execution_guide.md §3.1.

const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const JournalServiceRef := preload("res://quests/journal_service.gd")
const DoorwaySearchServiceRef := preload("res://explore/doorway_search_service.gd")
const InteriorClearServiceRef := preload("res://explore/interior_clear_service.gd")
const InteriorMapRef := preload("res://world/interior/interior_map.gd")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const ExpeditionRecoveryRef := preload("res://explore/expedition_recovery.gd")
const WorldClockRef := preload("res://world/world_clock.gd")

const TEST_ROOT := "user://test/place_neutral"
const TEST_DB_PATH := "user://test/place_neutral/test.db"
const TEST_DB_TMP := "user://test/place_neutral/test.db.tmp"
const PHL_FINALE_OPEN_LINE := "Five neighbourhoods stand firm — Old City is open."
const PHL_COMPLETE_LINE := "Philadelphia stands whole. Word will spread back at camp."
const PHL_LANDMARK_LINE := "The dark glass doors of the hall are barred from inside."
const DC_FINALE_OPEN_LINE := "Five neighbourhoods stand firm — the Lincoln Memorial is open."
const DC_COMPLETE_LINE := "Washington DC stands whole. Word will spread back at camp."
const DC_LANDMARK_LINES := {
	"dc_castle": "The red-sandstone doors of the Smithsonian Castle are bolted from within, ivy knitting through the ironwork.",
	"dc_jefferson": "The marble columns of the Jefferson Memorial stand quiet above the basin. The bronze doors will not budge.",
	"dc_capitol": "Heavy bronze doors seal the Capitol rotunda. Dust drifts down the broad stone steps.",
	"dc_union_station": "The great arched doors of Union Station are chained shut. Beyond the glass, the concourse lies still.",
	"dc_healy_hall": "The heavy timber doors of Healy Hall are swollen tight in their stone frame, while ivy climbs the clock tower overhead.",
}

static func _rm_tree(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path):
		if FileAccess.file_exists(abs_path): DirAccess.remove_absolute(abs_path)
		return
	var da := DirAccess.open(abs_path)
	if da != null:
		da.list_dir_begin(); var fn := da.get_next()
		while not fn.is_empty():
			if fn != "." and fn != "..":
				var child := abs_path.path_join(fn)
				if da.current_is_dir(): _rm_tree(child)
				else: DirAccess.remove_absolute(child)
			fn = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(abs_path)

static func _write_json(path: String, data: Variant) -> void:
	var abs_p := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(data, "  ")); f.close()

func _clear_all_overrides() -> void:
	NeighbourhoodsRef.set_config_path_for_tests("")
	QuestEngineRef.set_quests_dir_override(""); QuestEngineRef.set_lore_dir_override(""); QuestEngineRef.clear_cache()
	DoorwaySearchServiceRef.clear_cache()
	var imap_scr: Script = InteriorMapRef
	if imap_scr.has_method("set_interiors_dir_override"): imap_scr.call("set_interiors_dir_override", "")
	InteriorClearServiceRef.load_meta(true)

func _cleanup_db() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var abs_p := ProjectSettings.globalize_path(TEST_DB_PATH + str(suf))
		if FileAccess.file_exists(abs_p): DirAccess.remove_absolute(abs_p)

func _teardown() -> void:
	_clear_all_overrides(); _cleanup_db(); _rm_tree(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _reset_db(starter_place: String) -> void:
	_cleanup_db(); DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP); DB.assert_test_safe(); DB.init_db()
	DB.set_db_meta("starter_place", starter_place)

func _build_fixture_city() -> Dictionary:
	var hoods: Array = []
	for sp in [
		["market-east", "Market East", "gateway", 39.9533, -75.1590, "downtown", "near"],
		["logan-square", "Logan Square", "gateway", 39.9580, -75.1708, "parkland", "near"],
		["south-street", "South Street", "gateway", 39.9420, -75.1560, "retail", "near"],
		["fairmount", "Fairmount", "gateway", 39.9656, -75.1810, "waterfront", "near"],
		["university-city", "University City", "inner", 39.9545, -75.1880, "industrial", "mid"],
		["south-philadelphia", "South Philadelphia", "inner", 39.9340, -75.1590, "residential", "mid"],
		["wissahickon", "Wissahickon", "inner", 40.0549, -75.2187, "wilds", "far"],
		["old-city", "Old City", "finale", 39.9500, -75.1470, "institutional", "near"],
	]:
		hoods.append({"id": "hood:philadelphia:" + str(sp[0]), "name": str(sp[1]), "role": str(sp[2]), "anchor": {"lat": float(sp[3]), "lon": float(sp[4])}, "cells": [4, 4], "zone": str(sp[5]), "ruin_level": str(sp[6]), "haunt_site": "", "borders": [], "landmarks": [], "map": "philadelphia/" + str(sp[0]) + ".json"})
	return {"place_id": "city:philadelphia", "ready": true, "finale_open_line": PHL_FINALE_OPEN_LINE, "complete_line": PHL_COMPLETE_LINE, "camp": {"id": "camp:philadelphia", "name": "City Hall Waypost", "anchor": {"lat": 39.9526, "lon": -75.1638}, "cells": [2, 2], "ruin_level": "camp", "map": "philadelphia/camp.json"}, "neighbourhoods": hoods, "routes": []}

func _write_fixtures() -> Dictionary:
	_rm_tree(ProjectSettings.globalize_path(TEST_ROOT))
	var dc_root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/neighbourhoods.json")) as Dictionary
	var raw_cities: Array = dc_root.get("cities", []) as Array
	var cities: Array = [(raw_cities[0] as Dictionary).duplicate(true)]; cities.append(_build_fixture_city())
	var nh_path := TEST_ROOT + "/neighbourhoods.json"; _write_json(nh_path, {"version": 1, "cities": cities})
	var q_root := TEST_ROOT + "/quests"; var l_root := TEST_ROOT + "/lore"; var i_root := TEST_ROOT + "/interiors"
	_write_json(q_root + "/philadelphia/main_university_city.json", {
		"id": "phl_main_university_city", "kind": "main", "place_id": "city:philadelphia", "area_id": "hood:philadelphia:university-city",
		"title": "Last Train West", "summary": "Walk the platform lights.", "giver_npc": "phl_test_conductor", "giver_name": "Conductor Fixture",
		"requires": [{"type": "hood_opened", "area_id": "hood:philadelphia:university-city"}], "start_trigger": "talk_npc", "start_lines": ["Follow the platform lamps."],
		"steps": [{"id": "step_finish", "trigger": "talk_npc", "npc_id": "phl_test_conductor", "advance_lines": ["The platform holds."]}],
		"rewards": {"finish_neighbourhood": true, "items": [], "key_item_flags": [], "journal_logs": [], "reward_lines": ["Well done."]},
	})
	_write_json(q_root + "/philadelphia/main_old_city.json", {
		"id": "phl_main_old_city", "kind": "main", "place_id": "city:philadelphia", "area_id": "hood:philadelphia:old-city",
		"title": "The Assembly Room", "summary": "Ring the three bells and check the desk.", "giver_npc": "phl_test_steward", "giver_name": "Steward Fixture",
		"requires": [{"type": "hood_opened", "area_id": "hood:philadelphia:old-city"}, {"type": "hoods_finished_gte", "place_id": "city:philadelphia", "count": 5}],
		"start_trigger": "talk_npc", "start_lines": ["Step inside the Assembly Room."],
		"steps": [{"id": "step_report", "trigger": "talk_npc", "npc_id": "phl_test_steward", "advance_lines": ["The bells are steady."]}],
		"rewards": {"finish_neighbourhood": true, "items": [], "key_item_flags": [], "journal_logs": [], "reward_lines": ["Old City stands clear."]},
	})
	_write_json(q_root + "/philadelphia/camp_growth.json", {
		"place_id": "city:philadelphia", "npc_overrides": [],
		"stages": [
			{"stage": 1, "required_finished": 2, "claim_flag": "phl_camp_stage_1_claimed", "cache_items": [{"item_id": 26, "qty": 2}],
				"npc": {"id": "npc_phl_stage1_scout", "name": "Scout Fixture", "interior_id": "philadelphia:camp-supply", "floor_id": "1F", "at": [5, 5], "facing": "S", "sprite": "ranger", "role": "talk", "first_lines": ["Two neighbourhoods held."], "after_lines": ["Keep walking."]}},
			{"stage": 3, "requires_city_complete": true, "ribbon_flag": "phl_complete_ribbon",
				"npc": {"id": "npc_phl_stage3_chronicler", "name": "Chronicler Fixture", "interior_id": "philadelphia:camp-hall", "floor_id": "1F", "at": [5, 5], "facing": "S", "sprite": "scientist", "role": "scholar", "lines": ["Philadelphia stands whole."]}},
		],
	})
	_write_json(q_root + "/philadelphia/interiors_meta.json", {
		"schema": 1, "place_id": "city:philadelphia", "title": "Philadelphia Signature Interiors",
		"interiors": [
			{"interior_id": "philadelphia:franklin-institute", "place_id": "city:philadelphia", "area_id": "hood:philadelphia:logan-square", "kind": "famous", "required_switches": [], "required_gates": [], "capstone_floor": "1F", "capstone_stamp_id": 122, "clear_line": "Clock turned."},
			{"interior_id": "philadelphia:museum-of-art", "place_id": "city:philadelphia", "area_id": "hood:philadelphia:fairmount", "kind": "famous", "required_switches": [], "required_gates": [], "capstone_floor": "1F", "capstone_stamp_id": 127, "clear_line": "Gallery cleared."},
			{"interior_id": "philadelphia:independence-hall", "place_id": "city:philadelphia", "area_id": "hood:philadelphia:old-city", "kind": "famous", "required_switches": [], "required_gates": [], "capstone_floor": "1F", "capstone_stamp_id": 130, "clear_line": "Assembly cleared."},
		],
	})
	_write_json(l_root + "/philadelphia/postcards.json", {
		"schema": 1, "place_id": "city:philadelphia",
		"postcards": [
			{"id": "phl_pc_01", "entry_id": "phl_pc_01", "kind": "postcard", "place_id": "city:philadelphia", "area_id": "hood:philadelphia:market-east", "at": [4, 4], "title": "Postcard 1", "lines": ["Card 1."]},
			{"id": "phl_pc_02", "entry_id": "phl_pc_02", "kind": "postcard", "place_id": "city:philadelphia", "area_id": "hood:philadelphia:fairmount", "at": [5, 5], "title": "Postcard 2", "lines": ["Card 2."]},
			{"id": "phl_pc_03", "entry_id": "phl_pc_03", "kind": "postcard", "place_id": "city:philadelphia", "area_id": "hood:philadelphia:old-city", "at": [6, 6], "title": "Postcard 3", "lines": ["Card 3."]},
		],
	})
	_write_json(l_root + "/philadelphia/landmark_doors.json", {"independence": PHL_LANDMARK_LINE})
	_write_json(i_root + "/philadelphia/houses/camp-infirmary.json", {
		"schema": 1, "id": "philadelphia:camp-infirmary", "area_id": "camp:philadelphia", "title": "City Hall Infirmary", "atmosphere": "normal",
		"floors": [{"floor_id": "1F", "label": "1F — City Hall Infirmary", "theme": "clinic", "kit": "clinic_clean", "width": 12, "height": 10,
			"grid": ["############", "============", "............", "............", "............", "............", "............", "............", "............", ".....DD....."],
			"warps": [], "stairs": [], "switches": [], "stamps": [], "fixtures": [], "items": [], "signs": [],
			"npcs": [{"id": "phl_camp_doctor", "name": "Dr. Okafor", "at": [6, 3], "facing": "S", "sprite": "healer", "role": "healer", "camp_bed": true, "text": ["Rest a moment on the cot if your team is worn thin."]}]}],
	})
	return {"nh": nh_path, "q_root": q_root, "l_root": l_root, "i_root": i_root}

func _check_assertion_1(fix: Dictionary) -> String:
	NeighbourhoodsRef.set_config_path_for_tests(str(fix["nh"]))
	QuestEngineRef.set_quests_dir_override(str(fix["q_root"]))
	var phl_quests := QuestEngineRef.list_quest_defs("city:philadelphia")
	for qd in phl_quests:
		if str(qd.get("id", "")) == "phl_main_old_city": return ""
	return "A1: fixture quest 'phl_main_old_city' missing from QuestEngine.list_quest_defs('city:philadelphia') (got %d quests)" % phl_quests.size()

func _check_assertion_2(fix: Dictionary) -> String:
	NeighbourhoodsRef.set_config_path_for_tests(str(fix["nh"]))
	_reset_db("city:philadelphia"); NeighbourhoodProgressRef.ensure_camp(DB, "city:philadelphia")
	QuestEngineRef.set_quests_dir_override(str(fix["q_root"]) + "/philadelphia")
	var non_finale := ["hood:philadelphia:market-east", "hood:philadelphia:logan-square", "hood:philadelphia:south-street", "hood:philadelphia:fairmount", "hood:philadelphia:university-city", "hood:philadelphia:south-philadelphia", "hood:philadelphia:wissahickon"]
	for i in range(4): DB.upsert_neighbourhood_state(non_finale[i], "city:philadelphia", 3, "pick", 1)
	DB.upsert_neighbourhood_state(non_finale[4], "city:philadelphia", 2, "pick", 1)
	QuestEngineRef.on_talk_npc(DB, "phl_test_conductor", {"place_id": "city:philadelphia", "game_day": 1})
	var r5 := QuestEngineRef.on_talk_npc(DB, "phl_test_conductor", {"place_id": "city:philadelphia", "game_day": 1})
	var errs: Array[String] = []
	if not (r5.get("lines", []) as Array).has(PHL_FINALE_OPEN_LINE): errs.append("5th hood finale_open_line mismatch (lines=%s)" % str(r5.get("lines", [])))
	DB.upsert_neighbourhood_state(non_finale[5], "city:philadelphia", 3, "pick", 1); DB.upsert_neighbourhood_state(non_finale[6], "city:philadelphia", 3, "pick", 1)
	DB.upsert_neighbourhood_state("hood:philadelphia:old-city", "city:philadelphia", 2, "pick", 1)
	QuestEngineRef.on_talk_npc(DB, "phl_test_steward", {"place_id": "city:philadelphia", "game_day": 1})
	var r8 := QuestEngineRef.on_talk_npc(DB, "phl_test_steward", {"place_id": "city:philadelphia", "game_day": 1})
	if not (r8.get("lines", []) as Array).has(PHL_COMPLETE_LINE): errs.append("finale complete_line mismatch (lines=%s)" % str(r8.get("lines", [])))
	if not DB.has_key_item_flag("phl_complete_ribbon") or DB.has_key_item_flag("dc_complete_ribbon"): errs.append("wrong ribbon flag (phl=%s dc=%s)" % [str(DB.has_key_item_flag("phl_complete_ribbon")), str(DB.has_key_item_flag("dc_complete_ribbon"))])
	if not errs.is_empty(): return "A2: " + "; ".join(PackedStringArray(errs))
	_reset_db("city:philadelphia"); NeighbourhoodProgressRef.ensure_camp(DB, "city:philadelphia")
	QuestEngineRef.set_quests_dir_override(str(fix["q_root"]))
	for h in non_finale: DB.upsert_neighbourhood_state(h, "city:philadelphia", 3, "pick", 1)
	DB.upsert_neighbourhood_state("hood:philadelphia:old-city", "city:philadelphia", 2, "pick", 1)
	QuestEngineRef.on_talk_npc(DB, "phl_test_steward", {"place_id": "city:philadelphia", "game_day": 1})
	var r8_root := QuestEngineRef.on_talk_npc(DB, "phl_test_steward", {"place_id": "city:philadelphia", "game_day": 1})
	if not (r8_root.get("lines", []) as Array).has(PHL_COMPLETE_LINE) or not DB.has_key_item_flag("phl_complete_ribbon") or DB.has_key_item_flag("dc_complete_ribbon"):
		return "A2(root): multi-city root completion failed"
	return ""

func _check_assertion_3(fix: Dictionary) -> String:
	NeighbourhoodsRef.set_config_path_for_tests(str(fix["nh"]))
	_reset_db("city:philadelphia"); NeighbourhoodProgressRef.ensure_camp(DB, "city:philadelphia")
	DB.upsert_neighbourhood_state("hood:philadelphia:market-east", "city:philadelphia", 3, "first_pick", 1)
	DB.upsert_neighbourhood_state("hood:philadelphia:logan-square", "city:philadelphia", 3, "first_pick", 1)
	var non_fin := DoorwaySearchServiceRef.resolve_loot_tier(DB, "hood:philadelphia:south-street", "civic", "city:philadelphia")
	var fin := DoorwaySearchServiceRef.resolve_loot_tier(DB, "hood:philadelphia:old-city", "civic", "city:philadelphia")
	return "" if (non_fin == 2 and fin == 3) else "A3: expected non-finale tier=2 and finale tier=3 for city:philadelphia, got non_finale=%d finale=%d" % [non_fin, fin]

func _check_assertion_4(fix: Dictionary) -> String:
	NeighbourhoodsRef.set_config_path_for_tests(str(fix["nh"])); _reset_db("city:philadelphia")
	QuestEngineRef.set_quests_dir_override(str(fix["q_root"])); QuestEngineRef.set_lore_dir_override(str(fix["l_root"]))
	InteriorClearServiceRef.load_meta(true)
	var pcs := JournalServiceRef.get_postcards(DB, "city:philadelphia")
	if str(pcs.get("completion_label", "")) != "0/3 Philadelphia Postcards" or int(pcs.get("total_count", -1)) != 3:
		return "A4: expected '0/3 Philadelphia Postcards' (total=3), got '%s' (total=%d)" % [str(pcs.get("completion_label", "")), int(pcs.get("total_count", -1))]
	var logs := JournalServiceRef.get_calder_logs(DB, "city:philadelphia")
	if int(logs.get("total_count", -1)) != 0 or not (logs.get("entries", []) as Array).is_empty(): return "A4: missing calder_logs.json should return empty"
	var fam_int := JournalServiceRef.get_familiarity_and_interiors(DB, "city:philadelphia")
	return "" if int(fam_int.get("total_interiors", -1)) == 3 else "A4: expected total_interiors=3, got %d" % int(fam_int.get("total_interiors", -1))

func _check_assertion_5(fix: Dictionary) -> String:
	NeighbourhoodsRef.set_config_path_for_tests(str(fix["nh"])); _reset_db("city:philadelphia")
	QuestEngineRef.set_lore_dir_override(str(fix["l_root"])); DoorwaySearchServiceRef.clear_cache()
	var stamp_id := InteriorMapRef.resolve_stamp_id("independence")
	if stamp_id <= 0: return "A5: could not resolve stamp id for 'independence'"
	var direct_line := DoorwaySearchServiceRef.landmark_door_line(stamp_id)
	var interact_res := DoorwaySearchServiceRef.interact_locked_door(DB, "hood:philadelphia:old-city", {"doors": [{"x": 5, "y": 5, "stamp_id": stamp_id, "interior": "", "is_ordinary": false}]}, Vector2i(5, 5), 1)
	var ilines: Array = interact_res.get("lines", []) as Array
	return "" if (direct_line == PHL_LANDMARK_LINE and not ilines.is_empty() and str(ilines[0]) == PHL_LANDMARK_LINE) else "A5: expected '%s', got direct='%s' interact=%s" % [PHL_LANDMARK_LINE, direct_line, str(ilines)]

func _check_phl_camp_bed_and_interior_resolve(fix: Dictionary) -> String:
	NeighbourhoodsRef.set_config_path_for_tests(str(fix["nh"]))
	var imap_scr: Script = InteriorMapRef
	if not imap_scr.has_method("set_interiors_dir_override"): return "InteriorMap missing set_interiors_dir_override"
	imap_scr.call("set_interiors_dir_override", str(fix["i_root"]))
	var ipath := InteriorMapRef.resolve_interior_path("philadelphia:camp-infirmary")
	if ipath.is_empty() or not ipath.ends_with("/philadelphia/houses/camp-infirmary.json"): return "InteriorMap.resolve_interior_path failed: '%s'" % ipath
	_reset_db("city:philadelphia")
	var clk := WorldClockRef.new(); clk.set_minutes(600, true); clk.set_running(false)
	var iv := InteriorViewScript.new(); add_child(iv)
	iv.load_interior("philadelphia:camp-infirmary", 0, "", true)
	iv.enable_walking(Vector2i(6, 4), "N", {"place_id": "city:philadelphia", "return_area_id": "camp:philadelphia", "return_x": 10, "return_y": 10}, clk, DB)
	iv.get_player_walker().live_input_enabled = false
	var talked := iv.trigger_interact_for_walker(); var dlg := iv.get_dialogue_box()
	while dlg != null and dlg.is_open(): dlg.advance_or_close()
	var pr: Control = iv.get_camp_bed_prompt()
	var ok_prompt := talked and pr != null and bool(pr.call("is_open")) and str(pr.call("get_prompt_text")) == ExpeditionRecoveryRef.CAMP_BED_PROMPT
	var spk := str(iv.call("_resolve_camp_bed_speaker"))
	remove_child(iv); iv.free()
	return "" if (ok_prompt and spk == "Dr. Okafor") else "Philadelphia camp_bed NPC failed: prompt_ok=%s speaker='%s'" % [str(ok_prompt), spk]

func _check_dc_unchanged() -> String:
	_clear_all_overrides(); _reset_db("city:washington-dc"); NeighbourhoodProgressRef.ensure_camp(DB, "city:washington-dc")
	var dc_city := NeighbourhoodsRef.city("city:washington-dc")
	if str(dc_city.get("finale_open_line", "")) != DC_FINALE_OPEN_LINE or str(dc_city.get("complete_line", "")) != DC_COMPLETE_LINE: return "DC engine lines mismatch"
	if QuestEngineRef.list_quest_defs("city:washington-dc").size() != 14: return "DC expected 14 quests"
	if DoorwaySearchServiceRef.resolve_loot_tier(DB, "hood:washington-dc:lincoln-memorial", "civic", "city:washington-dc") != 3: return "DC Lincoln tier != 3"
	if DoorwaySearchServiceRef.resolve_loot_tier(DB, "hood:washington-dc:dupont-circle", "hardware", "city:washington-dc") != 1: return "DC Dupont tier != 1"
	if str(JournalServiceRef.get_postcards(DB, "city:washington-dc").get("completion_label", "")) != "0/3 Washington DC Postcards": return "DC postcard label mismatch"
	if int(JournalServiceRef.get_familiarity_and_interiors(DB, "city:washington-dc").get("total_interiors", -1)) != 6: return "DC total_interiors != 6"
	for sname in DC_LANDMARK_LINES.keys():
		if DoorwaySearchServiceRef.landmark_door_line(InteriorMapRef.resolve_stamp_id(str(sname))) != str(DC_LANDMARK_LINES[sname]): return "DC landmark door '%s' mismatch" % str(sname)
	var dss_scr: Script = DoorwaySearchServiceRef
	var bike_key := str(dss_scr.get("DUPONT_BICYCLE_HARDWARE_SITE_KEY"))
	if bike_key != "hood:washington-dc:dupont-circle:53,46" or DoorwaySearchServiceRef.resolve_site_category("hood:washington-dc:dupont-circle", bike_key, 1) != "hardware": return "DC bicycle site mismatch: '%s'" % bike_key
	var inf_doc := InteriorMapRef.load_json(InteriorMapRef.resolve_interior_path("dc:camp-infirmary")); var hana_has_bed := false
	for fl_v in (inf_doc.get("floors", []) as Array):
		for npc_v in ((fl_v as Dictionary).get("npcs", []) as Array):
			if str((npc_v as Dictionary).get("id", "")) == "npc_camp_nurse_hana" and bool((npc_v as Dictionary).get("camp_bed", false)): hana_has_bed = true
	if not hana_has_bed: return "DC camp-infirmary npc_camp_nurse_hana missing camp_bed=true"
	if InteriorMapRef.list_dc_interior_paths().size() != 6 or InteriorMapRef.list_all_dc_interior_paths().size() != 94: return "DC interior path wrapper counts changed"
	return ""

func run_test() -> bool:
	var fix := _write_fixtures(); var errors: Array[String] = []
	for check_fn in [Callable(self, "_check_assertion_1"), Callable(self, "_check_assertion_2"), Callable(self, "_check_assertion_3"), Callable(self, "_check_assertion_4"), Callable(self, "_check_assertion_5")]:
		var err: String = str(check_fn.call(fix))
		if not err.is_empty(): errors.append(err); push_error("FAIL [place_neutral_test]: " + err)
	if errors.is_empty():
		for extra_fn in [Callable(self, "_check_phl_camp_bed_and_interior_resolve"), Callable(self, "_check_dc_unchanged")]:
			var err2: String = str(extra_fn.call(fix)) if extra_fn.get_method() != "_check_dc_unchanged" else _check_dc_unchanged()
			if not err2.is_empty(): errors.append(err2); push_error("FAIL [place_neutral_test]: " + err2)
	_teardown()
	if not errors.is_empty(): return false
	print("[PLACE NEUTRAL TEST OK] 5_falsifiers=PASS phl_camp_bed=PASS dc_unchanged=PASS")
	return true
