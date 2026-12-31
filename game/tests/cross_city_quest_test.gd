extends Node

## game/tests/cross_city_quest_test.gd — Item 203 (M265) Cross-City Quest Steps & Journal Tests
## Contract: docs/agent_execution_guide.md §3.11; docs/design_interiors_and_quests.md §5.6; docs/design_art_direction.md §3a.

const QuestEngineRef := preload("res://quests/quest_engine.gd")
const JournalServiceRef := preload("res://quests/journal_service.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")

const TEST_ROOT := "user://test/cross_city_quest_test"
const TEST_QUESTS_DIR := "user://test/cross_city_quest_test/quests"
const TEST_DB_PATH := "user://test/cross_city_quest_test/test.db"
const TEST_DB_TMP := "user://test/cross_city_quest_test/test.db.tmp"
const JOURNAL_SCRIPT_PATH := "res://ui/journal_screen.gd"


func _cleanup() -> void:
	DB.close()
	QuestEngineRef.set_quests_dir_override("")
	QuestEngineRef.set_lore_dir_override("")
	QuestEngineRef.clear_cache()
	var abs_root := ProjectSettings.globalize_path(TEST_ROOT)
	if DirAccess.dir_exists_absolute(abs_root):
		DataPackImporterRef._remove_dir_recursive(abs_root)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _reset_db(init_phl: bool = true) -> void:
	_cleanup()
	var abs_q := ProjectSettings.globalize_path(TEST_QUESTS_DIR)
	DirAccess.make_dir_recursive_absolute(abs_q.path_join("washington-dc"))
	DirAccess.make_dir_recursive_absolute(abs_q.path_join("philadelphia"))
	_write_fixture_quests(abs_q)
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	DB.insert_distort_entry("city:washington-dc", 100, "starter")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:washington-dc")
	DB.upsert_neighbourhood_state("hood:washington-dc:national-mall", "city:washington-dc", 2, "pick", 1)
	if init_phl:
		DB.insert_distort_entry("city:philadelphia", 200, "spread")
		NeighbourhoodProgressRef.ensure_camp(DB, "city:philadelphia")
		DB.upsert_neighbourhood_state("hood:philadelphia:old-city", "city:philadelphia", 2, "pick", 1)
		DB.upsert_neighbourhood_state("hood:philadelphia:south-philadelphia", "city:philadelphia", 2, "pick", 1)
	QuestEngineRef.set_quests_dir_override(TEST_QUESTS_DIR)
	QuestEngineRef.set_lore_dir_override("")
	QuestEngineRef.clear_cache()


func _talk_step0_area() -> String:
	return "hood:philadelphia:old-city"


func _write_json(path: String, doc: Dictionary) -> void:
	var fh := FileAccess.open(path, FileAccess.WRITE)
	if fh != null:
		fh.store_string(JSON.stringify(doc, "\t") + "\n")
		fh.close()


func _write_fixture_quests(abs_q: String) -> void:
	_write_json(abs_q.path_join("washington-dc/cc_talk_quest.json"), {
		"id": "cc_talk_quest",
		"kind": "side",
		"place_id": "city:washington-dc",
		"area_id": "hood:washington-dc:national-mall",
		"title": "Faraway Courier",
		"summary": "Carry a test parcel from Washington DC to Philadelphia and back.",
		"giver_npc": "cc_dc_giver",
		"giver_name": "Test Courier",
		"start_trigger": "talk_npc",
		"start_lines": ["Please take this parcel to Old City."],
		"reminder_lines": ["Have you delivered it yet?"],
		"steps": [
			{
				"trigger": "talk_npc",
				"npc_id": "cc_phl_contact",
				"area_id": _talk_step0_area(),
				"speaker": "Test Contact",
				"objective": "Speak with the contact in Old City.",
				"advance_lines": ["Passed the letter along."]
			},
			{
				"trigger": "talk_npc",
				"npc_id": "cc_dc_giver",
				"area_id": "hood:washington-dc:national-mall",
				"speaker": "Test Courier",
				"objective": "Return to Test Courier in DC.",
				"advance_lines": ["Got the reply."]
			}
		],
		"rewards": {
			"items": [{"item_id": 17, "qty": 1}],
			"reward_lines": ["Thanks for making the trip."]
		}
	})
	_write_json(abs_q.path_join("washington-dc/cc_cap_quest.json"), {
		"id": "cc_cap_quest",
		"kind": "side",
		"place_id": "city:washington-dc",
		"area_id": "hood:washington-dc:dupont-circle",
		"title": "Faraway Plaque",
		"summary": "Inspect a distant capstone in another city.",
		"giver_npc": "cc_dc_cap_giver",
		"giver_name": "Test Archivist",
		"start_trigger": "talk_npc",
		"start_lines": ["Check the plaque in Philadelphia."],
		"steps": [
			{
				"trigger": "interact_capstone",
				"interior_id": "philadelphia:independence-hall",
				"stamp_id": 99,
				"objective": "Inspect the plaque inside the hall.",
				"advance_lines": ["Examined the far-end plaque."]
			}
		],
		"rewards": {"reward_lines": ["Note recorded."]}
	})
	_write_json(abs_q.path_join("philadelphia/cc_phl_local.json"), {
		"id": "cc_phl_local",
		"kind": "side",
		"place_id": "city:philadelphia",
		"area_id": "hood:philadelphia:south-philadelphia",
		"title": "Local Errand",
		"summary": "A local task in Philadelphia.",
		"giver_npc": "cc_phl_local_npc",
		"giver_name": "Test Neighbour",
		"start_trigger": "talk_npc",
		"start_lines": ["Check back soon."],
		"steps": [
			{
				"trigger": "talk_npc",
				"npc_id": "cc_phl_local_npc",
				"area_id": "hood:philadelphia:south-philadelphia",
				"objective": "Speak again with Test Neighbour.",
				"advance_lines": ["Local task done."]
			}
		]
	})


func _send_key_to(target: Node, keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	ev.echo = false
	if target != null and is_instance_valid(target):
		target.call("_input" if target.has_method("_input") else "_unhandled_input", ev)


func _audit_contains(screen: Node, needle: String) -> bool:
	for e_v in (screen.call("get_text_audit") as Array):
		if e_v is Dictionary and str((e_v as Dictionary).get("text", "")).contains(needle):
			return true
	return false


func _free_screen(screen: Node) -> void:
	if screen != null and is_instance_valid(screen):
		if screen.get_parent() == self:
			remove_child(screen)
		screen.free()


func _check_a_c_talk_and_nonstart() -> String:
	_reset_db(true)
	# (c) Before quest starts, far-end person says ordinary lines and quest does not start in city B
	var pre := QuestEngineRef.on_talk_npc(DB, "cc_phl_contact", {"place_id": "city:philadelphia"})
	if bool(pre.get("handled", true)):
		return "(c): expected unhandled talk in B before quest starts, got %s" % str(pre)
	var st_pre := QuestEngineRef.get_quest_status(DB, "cc_talk_quest", {"place_id": "city:washington-dc"})
	if str(st_pre.get("status", "")) != "available":
		return "(c): quest status changed before start: %s" % str(st_pre)

	# (a, falsifying) Start in DC -> advance step 0 in Philadelphia -> complete step 1 back in DC
	var start_res := QuestEngineRef.on_talk_npc(DB, "cc_dc_giver", {"place_id": "city:washington-dc"})
	if not bool(start_res.get("handled", false)) or not bool(start_res.get("started", false)):
		return "(a): failed to start cc_talk_quest in DC: %s" % str(start_res)
	# Talking to far-end NPC id while context is still DC must NOT fire step 0 (unless in PHL)
	var wrong_city := QuestEngineRef.on_talk_npc(DB, "cc_phl_contact", {"place_id": "city:washington-dc"})
	if bool(wrong_city.get("handled", true)):
		return "(a): step 0 fired in wrong city DC instead of waiting for B"
	# Giver in DC still gives reminder without blocking DC
	var rem := QuestEngineRef.on_talk_npc(DB, "cc_dc_giver", {"place_id": "city:washington-dc"})
	if not bool(rem.get("handled", false)) or (rem.get("lines", []) as Array) != ["Have you delivered it yet?"]:
		return "(c): unexpected giver reminder in DC: %s" % str(rem)

	var step0_res := QuestEngineRef.on_talk_npc(DB, "cc_phl_contact", {"place_id": "city:philadelphia"})
	if not bool(step0_res.get("handled", false)) or str(step0_res.get("quest_id", "")) != "cc_talk_quest" or int(step0_res.get("step_index", -1)) != 1:
		return "(a): expected step 0 in Philadelphia to advance cc_talk_quest to step 1, got %s" % str(step0_res)
	if (step0_res.get("lines", []) as Array) != ["Passed the letter along."]:
		return "(a): unexpected advance lines in B: %s" % str(step0_res)

	var fin_res := QuestEngineRef.on_talk_npc(DB, "cc_dc_giver", {"place_id": "city:washington-dc"})
	if not bool(fin_res.get("completed", false)) or DB.get_inventory_qty(17, 2) != 1:
		return "(a): return step 1 in DC did not complete quest or grant reward: %s" % str(fin_res)
	return ""


func _check_b_interact_capstone_in_b() -> String:
	_reset_db(true)
	var sres := QuestEngineRef.on_talk_npc(DB, "cc_dc_cap_giver", {"place_id": "city:washington-dc"})
	if not bool(sres.get("started", false)):
		return "(b): failed to start cc_cap_quest in DC"
	var cres := QuestEngineRef.on_interior_capstone(DB, "philadelphia:independence-hall", 99, false, {"place_id": "city:philadelphia"})
	if not bool(cres.get("handled", false)) or str(cres.get("quest_id", "")) != "cc_cap_quest" or not bool(cres.get("completed", false)):
		return "(b): interact_capstone in city B interior failed: %s" % str(cres)
	return ""


func _check_d_both_visit_orders() -> String:
	# Order 1: B visited BEFORE A's quest starts
	_reset_db(true)
	QuestEngineRef.on_talk_npc(DB, "cc_dc_giver", {"place_id": "city:washington-dc"})
	var r1 := QuestEngineRef.on_talk_npc(DB, "cc_phl_contact", {"place_id": "city:philadelphia"})
	if not bool(r1.get("handled", false)) or int(r1.get("step_index", -1)) != 1:
		return "(d:1): B visited before A start failed: %s" % str(r1)

	# Order 2: B visited AFTER A's quest starts
	_reset_db(false)
	QuestEngineRef.on_talk_npc(DB, "cc_dc_giver", {"place_id": "city:washington-dc"})
	DB.insert_distort_entry("city:philadelphia", 200, "spread")
	NeighbourhoodProgressRef.ensure_camp(DB, "city:philadelphia")
	DB.upsert_neighbourhood_state("hood:philadelphia:old-city", "city:philadelphia", 2, "pick", 1)
	var r2 := QuestEngineRef.on_talk_npc(DB, "cc_phl_contact", {"place_id": "city:philadelphia"})
	if not bool(r2.get("handled", false)) or int(r2.get("step_index", -1)) != 1:
		return "(d:2): B visited after A start failed: %s" % str(r2)
	return ""


func _check_e_f_journal_listing_and_place_line() -> String:
	_reset_db(true)
	QuestEngineRef.on_talk_npc(DB, "cc_dc_giver", {"place_id": "city:washington-dc"})
	QuestEngineRef.on_talk_npc(DB, "cc_phl_local_npc", {"place_id": "city:philadelphia"})

	# (e) In city B (Philadelphia), cross-city quest is listed AFTER B's own quests with "<A's name> - <its place>"
	var sum_b := JournalServiceRef.get_quests_summary(DB, "city:philadelphia", AssetDBRef.DEFAULT_CACHE_DIR)
	var by_id_b: Dictionary = sum_b.get("by_id", {}) as Dictionary
	if not by_id_b.has("cc_talk_quest") or not by_id_b.has("cc_phl_local"):
		return "(e): JournalService in B missing cross-city or local quest: %s" % str(by_id_b.keys())

	var j_scr := load(JOURNAL_SCRIPT_PATH) as GDScript
	if j_scr == null:
		return "(e): failed to load res://ui/journal_screen.gd"
	var screen: Node = j_scr.new() as Node
	add_child(screen)
	screen.call("open_for_db", DB, "city:philadelphia", AssetDBRef.DEFAULT_CACHE_DIR, true)

	var vis_b: Array = screen.call("get_visible_quests") as Array
	var idx_local := -1
	var idx_cross := -1
	for i in range(vis_b.size()):
		var qid := str((vis_b[i] as Dictionary).get("id", ""))
		if qid == "cc_phl_local":
			idx_local = i
		elif qid == "cc_talk_quest":
			idx_cross = i
	if idx_local < 0 or idx_cross < 0 or idx_cross <= idx_local:
		_free_screen(screen)
		return "(e): expected cross-city quest after B's local quest, got local=%d cross=%d" % [idx_local, idx_cross]
	var cross_ent: Dictionary = vis_b[idx_cross] as Dictionary
	var exp_place_line := "Washington DC - National Mall"
	if str(cross_ent.get("area_name", "")) != exp_place_line:
		var got_an := str(cross_ent.get("area_name", ""))
		_free_screen(screen)
		return "(e): expected cross-city place line '%s', got '%s'" % [exp_place_line, got_an]
	# Move cursor down to cross-city quest so details panel renders it too
	for _k in range(idx_cross):
		_send_key_to(screen, KEY_DOWN)
	if not _audit_contains(screen, exp_place_line):
		_free_screen(screen)
		return "(e): JournalScreen audit missing '%s'" % exp_place_line
	var ov_b: Array = screen.call("get_overflow_entries") as Array
	if not ov_b.is_empty():
		_free_screen(screen)
		return "(e): text overflow in B JournalScreen: %s" % str(ov_b[0])

	# Still listed in home city A with A's own place name ("National Mall")
	screen.call("open_for_db", DB, "city:washington-dc", AssetDBRef.DEFAULT_CACHE_DIR, true)
	var vis_a: Array = screen.call("get_visible_quests") as Array
	var found_a := false
	for q_v in vis_a:
		var qd: Dictionary = q_v as Dictionary
		if str(qd.get("id", "")) == "cc_talk_quest":
			found_a = true
			if str(qd.get("area_name", "")) != "National Mall":
				var got_a := str(qd.get("area_name", ""))
				_free_screen(screen)
				return "(e): expected home city A place 'National Mall', got '%s'" % got_a
		if str(qd.get("id", "")) == "cc_phl_local":
			_free_screen(screen)
			return "(f): city B local quest unexpectedly listed in city A"
	if not found_a:
		_free_screen(screen)
		return "(e): cc_talk_quest missing from home city A Journal"

	# (f) Advance step 0 so current step is now step 1 (in DC / city A): NOT listed in B, STILL listed in A
	QuestEngineRef.on_talk_npc(DB, "cc_phl_contact", {"place_id": "city:philadelphia"})
	var sum_b_after := JournalServiceRef.get_quests_summary(DB, "city:philadelphia", AssetDBRef.DEFAULT_CACHE_DIR)
	if (sum_b_after.get("by_id", {}) as Dictionary).has("cc_talk_quest"):
		_free_screen(screen)
		return "(f): quest whose current step is in A is still in B JournalService"
	screen.call("open_for_db", DB, "city:philadelphia", AssetDBRef.DEFAULT_CACHE_DIR, true)
	for q_v in (screen.call("get_visible_quests") as Array):
		if str((q_v as Dictionary).get("id", "")) == "cc_talk_quest":
			_free_screen(screen)
			return "(f): quest whose current step is in A is still visible in B JournalScreen"
	var sum_a_after := JournalServiceRef.get_quests_summary(DB, "city:washington-dc", AssetDBRef.DEFAULT_CACHE_DIR)
	if not (sum_a_after.get("by_id", {}) as Dictionary).has("cc_talk_quest"):
		_free_screen(screen)
		return "(f): quest missing from home city A after step moved back to A"

	_free_screen(screen)
	return ""


func run_test() -> bool:
	for fn in [
		Callable(self, "_check_a_c_talk_and_nonstart"),
		Callable(self, "_check_b_interact_capstone_in_b"),
		Callable(self, "_check_d_both_visit_orders"),
		Callable(self, "_check_e_f_journal_listing_and_place_line"),
	]:
		var err: String = str(fn.call())
		if not err.is_empty():
			push_error("FAIL [cross_city_quest_test]: " + err)
			_cleanup()
			return false
	_cleanup()
	print("[CROSS CITY QUEST TEST OK] a_talk=PASS b_capstone=PASS c_ordinary_wait=PASS d_both_orders=PASS e_journal_b=PASS f_in_a_hidden_in_b=PASS")
	return true
