extends Node

## game/tests/tool_service_test.gd — City-Count Tool Grants, Workshop Data & Key-Item Dedup (Item 188 / M250, Decision 141)
## Contract: docs/agent_execution_guide.md §3.1b step 5(a)-(f); docs/implementation_plan_caricature_rollout.md §5.10.

const TOOL_SERVICE_PATH := "res://explore/tool_service.gd"
const FieldObstacleServiceRef := preload("res://explore/field_obstacle_service.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const InteriorMapRef := preload("res://world/interior/interior_map.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const TEST_ROOT := "user://test/tool_service"
const TEST_DB_PATH := "user://test/tool_service/test.db"
const TEST_DB_TMP := "user://test/tool_service/test.db.tmp"
const TEST_NH_PATH := "user://test/tool_service/neighbourhoods.json"
const TEST_INTERIORS_ROOT := "user://test/tool_service/interiors"
const TEST_QUESTS_ROOT := "user://test/tool_service/quests"

const OWEN_TOOL_LINE := "You walked a whole city back from the fog. I keep something on my bench for whoever does that. Here."
const OWEN_FK_LINES: Array[String] = [
	"Take a spare field kit before you head past the lamps — shears for brush and a hammer for cracked stone.",
	"You received the Field Kit!",
	"It won't budge a heavy boulder, mind you, so leave those be for now.",
]
const PHL_FK_LINES: Array[String] = [
	"Take a spare kit from the bench before heading into the fog.",
	"You received the Field Kit!",
]
const PHL_TOOL_LINE := "You cleared a whole city. Take what I set aside on the rack."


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


static func _write_json(user_path: String, payload: Dictionary) -> void:
	var abs_p := ProjectSettings.globalize_path(user_path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "  "))
		f.close()


func _clear_overrides() -> void:
	NeighbourhoodsRef.set_config_path_for_tests("")
	InteriorMapRef.set_interiors_dir_override("")
	QuestEngineRef.set_quests_dir_override("")
	QuestEngineRef.clear_cache()


func _cleanup_db() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var abs_p := ProjectSettings.globalize_path(TEST_DB_PATH + str(suf))
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)


func _teardown() -> void:
	_clear_overrides()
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


func _write_five_city_roster() -> String:
	var dc_root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/neighbourhoods.json")) as Dictionary
	var raw_cities: Array = dc_root.get("cities", []) as Array
	var cities: Array = [(raw_cities[0] as Dictionary).duplicate(true)]
	var extras := [
		["city:philadelphia", "phl", "camp:philadelphia", "hood:philadelphia:old-city", 39.95, -75.16],
		["city:baltimore", "bal", "camp:baltimore", "hood:baltimore:inner-harbor", 39.29, -76.61],
		["city:boston", "bos", "camp:boston", "hood:boston:beacon-hill", 42.36, -71.06],
		["city:miami", "mia", "camp:miami", "hood:miami:south-beach", 25.78, -80.13],
	]
	for ex in extras:
		var pid := str(ex[0])
		var slug := pid.trim_prefix("city:")
		cities.append({
			"place_id": pid,
			"interior_prefix": str(ex[1]),
			"ready": true,
			"camp": {"id": str(ex[2]), "name": "Waypost", "anchor": {"lat": float(ex[4]), "lon": float(ex[5])}, "cells": [2, 2], "ruin_level": "camp", "map": slug + "/camp.json"},
			"neighbourhoods": [
				{"id": str(ex[3]), "name": "Finale", "role": "finale", "anchor": {"lat": float(ex[4]), "lon": float(ex[5])}, "cells": [4, 4], "zone": "institutional", "ruin_level": "near", "haunt_site": "", "borders": [], "landmarks": [], "map": slug + "/finale.json"},
			],
			"routes": [],
		})
	_write_json(TEST_NH_PATH, {"schema": 1, "cities": cities})
	return TEST_NH_PATH


func _write_phl_workshop_fixture() -> Dictionary:
	var npc := {
		"id": "npc_phl_smith",
		"name": "Maren Cole",
		"role": "talk",
		"at": [6, 3],
		"facing": "S",
		"sprite": "work_man",
		"text": ["Bench tools stay oiled here."],
		"field_kit_lines": PHL_FK_LINES,
		"tool_line": PHL_TOOL_LINE,
	}
	var doc := {
		"schema": 1,
		"id": "philadelphia:camp-workshop",
		"area_id": "camp:philadelphia",
		"title": "Foundry Bench",
		"atmosphere": "normal",
		"floors": [{
			"floor_id": "1F",
			"label": "1F — Foundry Bench",
			"theme": "wood",
			"kit": "gallery_wood",
			"width": 10,
			"height": 8,
			"grid": [
				"##########",
				"==========",
				"WWWWWWWWWW",
				"WWWWWWWWWW",
				"WWWWWWWWWW",
				"WWWWWWWWWW",
				"WWWWWWWWWW",
				"WWWWDDWWWW",
			],
			"warps": [],
			"stairs": [],
			"switches": [],
			"stamps": [],
			"signs": [],
			"items": [],
			"npcs": [npc],
		}],
	}
	_write_json(TEST_INTERIORS_ROOT + "/philadelphia/houses/camp-workshop.json", doc)
	return npc


func _write_dedup_quest_fixtures() -> void:
	_write_json(TEST_QUESTS_ROOT + "/philadelphia/key_only.json", {
		"id": "phl_key_bike_only",
		"place_id": "city:philadelphia",
		"area_id": "camp:philadelphia",
		"kind": "key_item",
		"title": "Bench Bicycle",
		"giver_npc": "npc_phl_smith",
		"giver_name": "Maren Cole",
		"requires": [],
		"start_lines": ["Hand me that chain."],
		"steps": [
			{"trigger": "talk_npc", "npc_id": "npc_phl_smith", "advance_lines": ["Good fit."]},
		],
		"rewards": {
			"items": [{"item_id": 427, "qty": 1}],
			"reward_lines": ["Back on two wheels."],
		},
	})
	_write_json(TEST_QUESTS_ROOT + "/philadelphia/key_mixed.json", {
		"id": "phl_key_bike_mixed",
		"place_id": "city:philadelphia",
		"area_id": "camp:philadelphia",
		"kind": "side",
		"title": "Spare Kit",
		"giver_npc": "npc_phl_extra",
		"giver_name": "Sable",
		"requires": [],
		"start_lines": ["Check the crate."],
		"steps": [
			{"trigger": "talk_npc", "npc_id": "npc_phl_extra", "advance_lines": ["All packed."]},
		],
		"rewards": {
			"items": [{"item_id": 427, "qty": 1}, {"item_id": 17, "qty": 2}],
			"reward_lines": ["Take what you still need."],
		},
	})


## (a, falsifying) Fixture camp person with field_kit_lines grants field_kit and returns exact lines.
func _check_a_fixture_field_kit() -> String:
	_clear_overrides()
	_reset_db()
	NeighbourhoodsRef.set_config_path_for_tests(_write_five_city_roster())
	var phl_npc := _write_phl_workshop_fixture()
	InteriorMapRef.set_interiors_dir_override(TEST_INTERIORS_ROOT)
	var fos_scr: Script = FieldObstacleServiceRef
	# String npc_id lookup (also safe on pre-188 main where 3rd param is String)
	var res_s: Dictionary = fos_scr.call("handle_npc_talk", DB, "philadelphia:camp-workshop", "npc_phl_smith", 1) as Dictionary
	if not bool(res_s.get("override", false)) or not bool(res_s.get("granted_field_kit", false)) or not DB.has_key_item_flag("field_kit"):
		return "(a): fixture camp person with field_kit_lines did not grant field_kit: %s" % str(res_s)
	if res_s.get("lines", []) != PHL_FK_LINES:
		return "(a): fixture camp person lines mismatch: got %s expected %s" % [str(res_s.get("lines", [])), str(PHL_FK_LINES)]
	# Also verify passing the full NPC Dictionary (InteriorView path)
	_reset_db()
	var res_d: Dictionary = fos_scr.call("handle_npc_talk", DB, "philadelphia:camp-workshop", phl_npc, 1, "city:philadelphia") as Dictionary
	if not bool(res_d.get("override", false)) or not bool(res_d.get("granted_field_kit", false)) or res_d.get("lines", []) != PHL_FK_LINES:
		return "(a): fixture camp NPC dict path failed: %s" % str(res_d)
	var res_2: Dictionary = fos_scr.call("handle_npc_talk", DB, "philadelphia:camp-workshop", phl_npc, 1, "city:philadelphia") as Dictionary
	if bool(res_2.get("override", false)):
		return "(a): fixture camp NPC re-granted field_kit on 2nd talk"
	return ""


## (b) DC's real Owen Bell entry returns the three verbatim lines from camp-workshop.json.
func _check_b_dc_owen_field_kit() -> String:
	_clear_overrides()
	_reset_db()
	var fos_scr: Script = FieldObstacleServiceRef
	var ow_fk: Dictionary = fos_scr.call("handle_npc_talk", DB, "dc:camp-workshop", "npc_camp_owen_bell", 1) as Dictionary
	if not bool(ow_fk.get("override", false)) or not bool(ow_fk.get("granted_field_kit", false)):
		return "(b): DC Owen Bell failed to grant field_kit: %s" % str(ow_fk)
	if ow_fk.get("lines", []) != OWEN_FK_LINES:
		return "(b): DC Owen Bell field_kit_lines mismatch (expected verbatim from camp-workshop.json): got %s" % str(ow_fk.get("lines", []))
	var ow_fk2: Dictionary = fos_scr.call("handle_npc_talk", DB, "dc:camp-workshop", "npc_camp_owen_bell", 1) as Dictionary
	if bool(ow_fk2.get("override", false)):
		return "(b): DC Owen Bell re-granted field_kit on 2nd talk"
	return ""


## (c, falsifying) With DC complete and field_kit held, Owen Bell sets lift_gloves and returns tool_line + 2 lines;
## a 2nd talk gives nothing; with no city complete (or unfinished city's workshop), gives nothing.
func _check_c_owen_lift_gloves() -> String:
	_clear_overrides()
	_reset_db()
	var fos_scr: Script = FieldObstacleServiceRef
	DB.set_key_item_flag("field_kit", 1, 1)
	# 0 cities complete -> nothing
	var pre: Dictionary = fos_scr.call("handle_npc_talk", DB, "dc:camp-workshop", "npc_camp_owen_bell", 1) as Dictionary
	if bool(pre.get("override", false)) or DB.has_key_item_flag("lift_gloves"):
		return "(c): Owen Bell granted tool with 0 cities complete: %s" % str(pre)

	# Finish DC (1 city complete) -> unfinished Philadelphia workshop must NOT grant Lift Gloves
	NeighbourhoodsRef.set_config_path_for_tests(_write_five_city_roster())
	_write_phl_workshop_fixture()
	InteriorMapRef.set_interiors_dir_override(TEST_INTERIORS_ROOT)
	DB.upsert_neighbourhood_state("hood:washington-dc:lincoln-memorial", "city:washington-dc", 3, "finale", 200)
	var phl_unfin: Dictionary = fos_scr.call("handle_npc_talk", DB, "philadelphia:camp-workshop", "npc_phl_smith", 2) as Dictionary
	if bool(phl_unfin.get("override", false)) or DB.has_key_item_flag("lift_gloves"):
		return "(c): unfinished city workshop must not grant tool: %s" % str(phl_unfin)

	# DC IS complete -> Owen Bell grants lift_gloves with verbatim tool_line + 2 Lift Gloves lines
	InteriorMapRef.set_interiors_dir_override("")
	var ow_t: Dictionary = fos_scr.call("handle_npc_talk", DB, "dc:camp-workshop", "npc_camp_owen_bell", 2) as Dictionary
	var exp_lines: Array = [
		OWEN_TOOL_LINE,
		"You received the Lift Gloves!",
		"Walk into a boulder to push it one step. Boulders slide back when you leave the area.",
	]
	if not bool(ow_t.get("override", false)) or not DB.has_key_item_flag("lift_gloves"):
		return "(c): Owen Bell did not grant lift_gloves after DC complete: %s" % str(ow_t)
	if ow_t.get("lines", []) != exp_lines:
		return "(c): Owen Bell tool grant lines mismatch: got %s" % str(ow_t.get("lines", []))

	# 2nd talk gives nothing
	var ow_t2: Dictionary = fos_scr.call("handle_npc_talk", DB, "dc:camp-workshop", "npc_camp_owen_bell", 2) as Dictionary
	if bool(ow_t2.get("override", false)):
		return "(c): Owen Bell re-granted tool on 2nd talk: %s" % str(ow_t2)
	return ""


## (d) BUILT_TOOLS gate: owed_tools with 2, 3, and 4 cities complete is still only ["lift_gloves"],
## and empty once lift_gloves is held; all 4 tools' verbatim line constants are defined in ToolService.
func _check_d_built_tools_gate() -> String:
	_clear_overrides()
	if not ResourceLoader.exists(TOOL_SERVICE_PATH):
		return "(d): missing res://explore/tool_service.gd"
	var ts_scr: Script = load(TOOL_SERVICE_PATH) as Script
	if ts_scr == null:
		return "(d): failed to load res://explore/tool_service.gd"
	_reset_db()
	NeighbourhoodsRef.set_config_path_for_tests(_write_five_city_roster())

	if not (ts_scr.call("owed_tools", DB) as Array).is_empty():
		return "(d): expected [] at 0 cities complete, got %s" % str(ts_scr.call("owed_tools", DB))

	# 1, 2, 3, and 4 cities complete -> owed_tools stays ["lift_gloves"] (others not yet in BUILT_TOOLS)
	var finales := [
		["hood:washington-dc:lincoln-memorial", "city:washington-dc", 1],
		["hood:philadelphia:old-city", "city:philadelphia", 2],
		["hood:baltimore:inner-harbor", "city:baltimore", 3],
		["hood:boston:beacon-hill", "city:boston", 4],
	]
	for fin in finales:
		DB.upsert_neighbourhood_state(str(fin[0]), str(fin[1]), 3, "finale", 100 + int(fin[2]))
		var owed: Array = ts_scr.call("owed_tools", DB) as Array
		if owed != ["lift_gloves"]:
			return "(d): at %d cities complete expected ['lift_gloves'], got %s" % [int(fin[2]), str(owed)]

	# Grant owed -> returns 2 Lift Gloves lines and empties owed_tools for 4 and 5 cities complete
	var granted_lines: Array = ts_scr.call("grant_owed_tools", DB, 2) as Array
	var exp_lg := [
		"You received the Lift Gloves!",
		"Walk into a boulder to push it one step. Boulders slide back when you leave the area.",
	]
	if granted_lines != exp_lg or not bool(ts_scr.call("has_tool", DB, "lift_gloves")):
		return "(d): grant_owed_tools returned wrong lines or did not set lift_gloves: %s" % str(granted_lines)
	if not (ts_scr.call("owed_tools", DB) as Array).is_empty():
		return "(d): owed_tools non-empty after lift_gloves held (4 cities): %s" % str(ts_scr.call("owed_tools", DB))
	DB.upsert_neighbourhood_state("hood:miami:south-beach", "city:miami", 3, "finale", 105)
	if not (ts_scr.call("owed_tools", DB) as Array).is_empty():
		return "(d): owed_tools non-empty at 5 cities complete: %s" % str(ts_scr.call("owed_tools", DB))

	# Verify all 4 tools' verbatim line constants match rollout plan §5.10
	var exp_all := {
		"lift_gloves": exp_lg,
		"river_oar": ["You received the River Oar!", "Small water inside a place can be crossed now."],
		"line_key": ["You received the Line Key!", "Dead elevators and lifts can be restarted now."],
		"veil_lens": ["You received the Veil Lens!", "Ghosts and their invisible walls can be seen now."],
	}
	for tid in exp_all.keys():
		if ts_scr.call("tool_grant_lines", tid) != exp_all[tid]:
			return "(d): verbatim lines mismatch for %s: %s" % [tid, str(ts_scr.call("tool_grant_lines", tid))]
	return ""


## (e, falsifying) Quest with lacks_item 427 is not offered while 427 is held, and is offered when absent.
func _check_e_lacks_item() -> String:
	_clear_overrides()
	_reset_db()
	DB.set_key_item_flag("field_kit", 1, 1)
	DB.add_inventory_item(8, 427, 1)
	var q_ctx := {"game_day": 1, "cache_dir": AssetDBRef.DEFAULT_CACHE_DIR, "place_id": "city:washington-dc"}
	var bike_blocked: Dictionary = QuestEngineRef.on_talk_npc(DB, "npc_camp_owen_bell", q_ctx)
	if bool(bike_blocked.get("started", false)) or not DB.get_quest_state("dc_key_bicycle").is_empty():
		return "(e): dc_key_bicycle was offered/started despite player already holding item 427"
	DB.execute_query("DELETE FROM inventory_item WHERE item_id = 427;")
	var bike_ok: Dictionary = QuestEngineRef.on_talk_npc(DB, "npc_camp_owen_bell", q_ctx)
	if not bool(bike_ok.get("started", false)) or str(DB.get_quest_state("dc_key_bicycle").get("status", "")) != "active":
		return "(e): dc_key_bicycle failed to start when item 427 is absent: %s" % str(bike_ok)
	return ""


## (f) Quest reward of a held pocket-8 Key Item is never added twice, logs [KEY ITEM HELD], omits from Received line.
func _check_f_key_item_dedup() -> String:
	_clear_overrides()
	_reset_db()
	NeighbourhoodsRef.set_config_path_for_tests(_write_five_city_roster())
	_write_dedup_quest_fixtures()
	QuestEngineRef.set_quests_dir_override(TEST_QUESTS_ROOT)
	QuestEngineRef.clear_cache()
	DB.add_inventory_item(8, 427, 1)
	var p_ctx := {"game_day": 1, "cache_dir": AssetDBRef.DEFAULT_CACHE_DIR, "place_id": "city:philadelphia"}

	# Key-item-only reward
	QuestEngineRef.on_talk_npc(DB, "npc_phl_smith", p_ctx)
	var comp1: Dictionary = QuestEngineRef.on_talk_npc(DB, "npc_phl_smith", p_ctx)
	if not bool(comp1.get("completed", false)):
		return "(f): fixture key_only quest did not complete: %s" % str(comp1)
	if DB.get_inventory_qty(427, 8) != 1:
		return "(f): duplicate Key Item 427 granted (qty=%d expected 1)" % DB.get_inventory_qty(427, 8)
	if not (comp1.get("granted_items", []) as Array).is_empty():
		return "(f): expected empty granted_items when 427 already held, got %s" % str(comp1.get("granted_items", []))
	for ln_v in (comp1.get("lines", []) as Array):
		if str(ln_v).begins_with("Received "):
			return "(f): unexpected Received line when only Key Item was skipped: %s" % str(comp1.get("lines", []))

	# Mixed reward (Key Item 427 already held + Medicine item 17 qty 2)
	QuestEngineRef.on_talk_npc(DB, "npc_phl_extra", p_ctx)
	var comp2: Dictionary = QuestEngineRef.on_talk_npc(DB, "npc_phl_extra", p_ctx)
	if not bool(comp2.get("completed", false)):
		return "(f): fixture key_mixed quest did not complete: %s" % str(comp2)
	if DB.get_inventory_qty(427, 8) != 1 or DB.get_inventory_qty(17, 2) != 2:
		return "(f): mixed reward quantities wrong (427=%d, 17=%d)" % [DB.get_inventory_qty(427, 8), DB.get_inventory_qty(17, 2)]
	var recv_line := ""
	for ln_v2 in (comp2.get("lines", []) as Array):
		if str(ln_v2).begins_with("Received "):
			recv_line = str(ln_v2)
	if recv_line.is_empty() or recv_line.contains("{item:427}") or not recv_line.contains("{item:17}"):
		return "(f): mixed Received line wrong: '%s'" % recv_line
	return ""


static func _tools_named_in_compiled(compiled: Dictionary) -> Array[String]:
	var found: Dictionary = {}
	for f_v in (compiled.get("floors", []) as Array):
		if not (f_v is Dictionary):
			continue
		var fd: Dictionary = f_v as Dictionary
		var fb := str(fd.get("behind", "")).strip_edges()
		if not fb.is_empty():
			found[fb] = true
		for tt_v in (fd.get("tool_tiles", []) as Array):
			if tt_v is Dictionary:
				var tt := str((tt_v as Dictionary).get("tool", "")).strip_edges()
				if not tt.is_empty():
					found[tt] = true
		for lk in ["switches", "npcs", "stairs", "warps", "items", "signs"]:
			for obj_v in (fd.get(lk, []) as Array):
				if obj_v is Dictionary:
					var obj: Dictionary = obj_v as Dictionary
					for k in ["tool", "behind"]:
						var tv := str(obj.get(k, "")).strip_edges()
						if not tv.is_empty():
							found[tv] = true
	var out: Array[String] = []
	for k in found.keys():
		out.append(str(k))
	out.sort()
	return out


## (g, Item 295) Every tool a live room in game/data/interiors/ names is in BUILT_TOOLS.
func _check_g_room_tools_built() -> String:
	_clear_overrides()
	var ts_scr: Script = load(TOOL_SERVICE_PATH) as Script
	if ts_scr == null:
		return "(g): failed to load res://explore/tool_service.gd"
	var built: Array = ts_scr.get("BUILT_TOOLS") as Array
	var house_doc := InteriorMapRef.load_json("res://tests/fixtures/tool_house.json")
	if house_doc.is_empty():
		return "(g): missing res://tests/fixtures/tool_house.json"
	var house_comp := InteriorMapRef.compile(house_doc)
	if not (house_comp["floors"][0] as Dictionary).has("tool_tiles") or str((house_comp["floors"][1] as Dictionary).get("behind", "")) != "line_key":
		return "(g): InteriorMap.compile does not carry tool_tiles/behind"
	var house_tools := _tools_named_in_compiled(house_comp)
	if house_tools != ["line_key", "river_oar", "veil_lens"]:
		return "(g): expected tool_house.json to name [line_key, river_oar, veil_lens], got %s" % str(house_tools)
	var live_paths := InteriorMapRef.list_all_interior_paths()
	if live_paths.is_empty():
		return "(g): found 0 live interiors under res://data/interiors"
	for p in live_paths:
		var comp := InteriorMapRef.compile(InteriorMapRef.load_json(p))
		for tid in _tools_named_in_compiled(comp):
			if not built.has(tid):
				return "(g): live room %s names tool '%s' which is not in BUILT_TOOLS (%s)" % [p, tid, str(built)]
	return ""


func run_test() -> bool:
	var errors: Array[String] = []
	for err in [
		_check_a_fixture_field_kit(),
		_check_b_dc_owen_field_kit(),
		_check_c_owen_lift_gloves(),
		_check_d_built_tools_gate(),
		_check_e_lacks_item(),
		_check_f_key_item_dedup(),
		_check_g_room_tools_built(),
	]:
		if not err.is_empty():
			errors.append(err)
	_teardown()
	if not NeighbourhoodsRef.city("city:baltimore").is_empty():
		errors.append("(teardown): Neighbourhoods override leaked after teardown")
	if not errors.is_empty():
		for e in errors:
			push_error("FAIL [tool_service_test]: " + e)
		return false
	print("[TOOL SERVICE TEST OK] a_fixture_fk=PASS b_owen_fk=PASS c_owen_gloves=PASS d_built_gate=PASS e_lacks_item=PASS f_key_dedup=PASS g_room_tools_built=PASS")
	return true
