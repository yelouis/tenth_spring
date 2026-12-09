extends Node

## game/tests/expedition_recovery_test.gd — Item 163 (M224 / P7-3) ExpeditionRecovery, BagCache & Camp Bed Tests
const MapViewScene := preload("res://world/map_view.tscn")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const WorldClock := preload("res://world/world_clock.gd")

const TEST_DB_PATH: String = "user://test/expedition_recovery_test.db"
const TEST_TMP_PATH: String = "user://test/expedition_recovery_test.db.tmp"
const EXPEDITION_RECOVERY_PATH: String = "res://explore/expedition_recovery.gd"
const FAMILIARITY_PATH: String = "res://explore/familiarity_service.gd"
const TRAVEL_ITEMS_PATH: String = "res://explore/travel_items_service.gd"

func _fail(msg: String) -> bool:
	push_error("FAIL [expedition_recovery_test]: " + msg)
	return false

func _rm_db_files() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var p := TEST_DB_PATH + str(suf)
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)

func _cleanup(nodes: Array = []) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null: n.get_parent().remove_child(n)
			n.free()
	_rm_db_files()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _reset_db() -> void:
	_rm_db_files()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	NeighbourhoodProgress.ensure_camp(DB, "city:washington-dc")

func _stub_species(dex: int) -> Dictionary:
	return {"dex": dex, "types": ["normal"], "abilities": [1], "base_stats": {"hp": 50, "atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 50}, "gender_rate": 4, "growth_rate_id": 2}

func _make_mon(uid: String, dex: int, lv: int, hp: int, st: int = 100, status_val: int = 0, pp_val: int = 35, pp_max_val: int = 35) -> RefCounted:
	var p := PokemonRef.new()
	p.uid = uid; p.dex = dex; p.level = lv; p.ability_id = 1; p.gender = 1; p.stamina = st; p.status = status_val
	p.sleep_turns = 2 if status_val == 2 else 0
	p.ivs = [15, 15, 15, 15, 15, 15] as Array[int]; p.evs = [0, 0, 0, 0, 0, 0] as Array[int]
	p.moves = [{"move_id": 33, "pp": pp_val, "pp_max": pp_max_val}] as Array[Dictionary]
	p.recalc_stats(_stub_species(dex))
	p.current_hp = hp if hp >= 0 else int(p.stats.get("hp", 20))
	return p

func _send_key(kc: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = true; ev.echo = false
	get_viewport().push_input(ev)

func _scan_dir(abs_dir: String, needles: Array[String], hits: Array[String]) -> void:
	var da := DirAccess.open(abs_dir)
	if da == null: return
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if fn != "." and fn != ".." and fn != ".godot" and fn != ".import":
			var full := abs_dir.path_join(fn)
			if da.current_is_dir(): _scan_dir(full, needles, hits)
			elif fn.ends_with(".gd") or fn.ends_with(".tscn") or fn.ends_with(".tres") or fn.ends_with(".json") or fn.ends_with(".py"):
				var txt := FileAccess.get_file_as_string(full)
				for nd in needles:
					if txt.find(nd) >= 0: hits.append("%s (%s)" % [full.get_file(), nd])
		fn = da.get_next()
	da.list_dir_end()

func _load_rec() -> Script:
	return load(EXPEDITION_RECOVERY_PATH) as Script if ResourceLoader.exists(EXPEDITION_RECOVERY_PATH) else null

func _case_no_legacy_interim_recovery_references() -> bool:
	var old_file := "res://encounters/" + "phase6_" + "interim_recovery.gd"
	if FileAccess.file_exists(old_file) or ResourceLoader.exists(old_file):
		return _fail("old temporary helper still exists: " + old_file)
	var hits: Array[String] = []
	_scan_dir(ProjectSettings.globalize_path("res://"), ["Phase6" + "InterimRecovery", "phase6_" + "interim_recovery"], hits)
	if not hits.is_empty(): return _fail("leftover interim recovery references found: %s" % str(hits))
	if _load_rec() == null: return _fail("missing " + EXPEDITION_RECOVERY_PATH)
	return true

func _case_home_rest_and_trip_streak_reset() -> bool:
	var rec := _load_rec()
	if rec == null: return _fail("missing " + EXPEDITION_RECOVERY_PATH)
	_reset_db()
	var sp_cb := Callable(self, "_stub_species")
	var empty_res: Dictionary = rec.call("rest_at_home", DB, "", sp_cb)
	if not bool(empty_res.get("ok", false)) or str(empty_res.get("reason", "")) != "empty_party":
		return _fail("empty party home rest mismatch: %s" % str(empty_res))
	var p0 := _make_mon("hr_0", 607, 12, 0, 15, 5, 1, 35)
	var p1 := _make_mon("hr_1", 328, 12, 4, 40, 2, 0, 25)
	var pc0 := _make_mon("pc_0", 856, 10, 5, 50, 1, 2, 20)
	pc0.location = "pc_box"; pc0.box_index = 0; pc0.box_slot = 0
	DB.save_pokemon_instance(p0); DB.save_pokemon_instance(p1); DB.save_pokemon_instance(pc0)
	DB.set_party_slots([p0.uid, p1.uid])
	DB.add_inventory_item(2, 17, 4); DB.add_inventory_item(8, 427, 1); DB.set_trip_progress(3, 2)
	var res: Dictionary = rec.call("rest_at_home", DB, "", sp_cb)
	if not bool(res.get("ok", false)) or int(res.get("healed_count", 0)) != 2 or not bool(res.get("trip_streak_reset", false)) or int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != 0:
		return _fail("home rest/streak reset failed: %s" % str(res))
	for m_v in DB.get_party():
		var mo := m_v as Object
		var mv0: Dictionary = (mo.get("moves") as Array)[0] as Dictionary
		if int(mo.get("current_hp")) <= 4 or int(mo.get("status")) != 0 or int(mo.get("sleep_turns")) != 0 or int(mo.get("stamina")) != 100 or int(mv0["pp"]) != int(mv0["pp_max"]):
			return _fail("home rest left party unhealed: %s" % str(mo.get("uid")))
	var pc_after := DB.load_pokemon_instance("pc_0")
	if pc_after == null or int(pc_after.get("current_hp")) != 5 or DB.get_inventory_qty(17, 2) != 4 or DB.get_inventory_qty(427, 8) != 1:
		return _fail("home rest unexpectedly modified PC box or inventory")
	return true

func _case_blackout_drop_survival_recovery_and_decay_vectors() -> bool:
	var rec := _load_rec()
	if rec == null: return _fail("missing " + EXPEDITION_RECOVERY_PATH)
	_reset_db()
	var sp_cb := Callable(self, "_stub_species")
	var p0 := _make_mon("bo_0", 607, 12, 0, 20, 5, 1, 35)
	var pc0 := _make_mon("bo_pc", 328, 10, 20, 90, 0, 20, 20)
	pc0.location = "pc_box"; pc0.box_index = 0; pc0.box_slot = 0
	DB.save_pokemon_instance(p0); DB.save_pokemon_instance(pc0); DB.set_party_slots([p0.uid])
	DB.mark_pokedex_caught(607, 1, 1, "parkland", 1)
	DB.record_place_familiarity_day("city:washington-dc", 1); DB.record_place_familiarity_day("city:washington-dc", 4)
	DB.upsert_quest_state("dc_main_national_mall", "active", 1, "{}", 1, 0)
	DB.add_journal_log("dc_postcard_01", "postcard", "city:washington-dc", 2)
	DB.mark_interior_cleared("dc:washington-monument", "city:washington-dc", 2, 119)
	DB.mark_gate_opened("dc:washington-monument", "gate_monument_lift")
	DB.set_key_item_flag("field_kit", 1, 2); DB.set_trip_progress(2, 1); DB.set_db_meta("last_place", "city:washington-dc")
	DB.add_inventory_item(2, 17, 5); DB.add_inventory_item(3, 4, 3); DB.add_inventory_item(8, 427, 1)

	var bo_ctx := {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:georgetown", "tile_x": 40, "tile_y": 50, "game_day": 4}
	var res: Dictionary = rec.call("blackout_to_home", DB, bo_ctx, "", sp_cb)
	var exp_lines: Array[String] = ["Your party has no energy left to fight.", "You made it home, and your party rested.", "Your bag stayed where you fell. It will keep for 3 days."]
	if not bool(res.get("ok", false)) or str(res.get("wake_destination", "")) != "home" or not bool(res.get("cache_written", false)) or res.get("lines", []) != exp_lines:
		return _fail("blackout_to_home/lines mismatch: %s" % str(res))
	if DB.get_inventory_qty(427, 8) != 1:
		return _fail("[survival] pocket 8 key item 427 dropped on blackout!")
	if DB.get_inventory_qty(17, 2) != 0 or DB.get_inventory_qty(4, 3) != 0:
		return _fail("non-key items not removed from bag on blackout")
	var cache: Dictionary = DB.get_bag_cache()
	var c_items: Array = rec.call("parse_cache_items", cache)
	for ci in c_items:
		if int((ci as Dictionary).get("pocket_id", -1)) == 8:
			return _fail("[survival] pocket 8 item appeared inside bag_cache!")
	if str(cache.get("area_id", "")) != "hood:washington-dc:georgetown" or str(cache.get("interior_id", "x")) != "" or int(cache.get("tile_x", -1)) != 40 or int(cache.get("tile_y", -1)) != 50 or int(cache.get("dropped_game_day", -1)) != 4:
		return _fail("bag_cache metadata mismatch: %s" % str(cache))
	if c_items.size() != 2 or int(c_items[0]["item_id"]) != 4 or int(c_items[0]["qty"]) != 3 or int(c_items[1]["item_id"]) != 17 or int(c_items[1]["qty"]) != 5:
		return _fail("bag_cache items mismatch: %s" % str(c_items))
	if DB.get_party().size() != 1 or int((DB.get_party()[0] as Object).get("current_hp")) <= 0 or int((DB.get_party()[0] as Object).get("stamina")) != 100:
		return _fail("blackout did not heal party")
	if DB.load_pokemon_instance("bo_pc") == null or DB.get_pokedex_caught_count() != 1 or DB.get_place_familiarity_days("city:washington-dc") != 2 \
			or str(DB.get_quest_state("dc_main_national_mall").get("status", "")) != "active" or not DB.has_journal_log("dc_postcard_01") \
			or not DB.is_interior_cleared("dc:washington-monument") or not DB.is_gate_opened("dc:washington-monument", "gate_monument_lift") \
			or not DB.has_key_item_flag("field_kit") or int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != 0 or DB.get_db_meta("last_place", "") != "":
		return _fail("survival/reset invariant failed after blackout")
	# Day 6 recovers (6 - 4 = 2 < 3)
	var exp6: Dictionary = rec.call("check_bag_cache_expiry", DB, 6)
	var rec6: Dictionary = rec.call("recover_bag_cache", DB, 6)
	if bool(exp6.get("expired", true)) or int(exp6.get("days_remaining", 0)) != 1 or not bool(rec6.get("ok", false)) or DB.get_inventory_qty(17, 2) != 5 or DB.get_inventory_qty(4, 3) != 3 or not DB.get_bag_cache().is_empty():
		return _fail("day 6 recovery failed: exp=%s rec=%s" % [str(exp6), str(rec6)])
	# Day 7 expires (7 - 4 = 3 >= 3)
	rec.call("blackout_to_home", DB, bo_ctx, "", sp_cb)
	var exp7: Dictionary = rec.call("check_bag_cache_expiry", DB, 7)
	if not bool(exp7.get("expired", false)) or not DB.get_bag_cache().is_empty() or DB.get_inventory_qty(427, 8) != 1:
		return _fail("day 7 expiry failed: %s" % str(exp7))
	# Empty-bag blackout (only pocket-8 key item) -> 2 lines, no cache
	var empty_bo: Dictionary = rec.call("blackout_to_home", DB, {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:georgetown", "tile_x": 40, "tile_y": 50, "game_day": 8}, "", sp_cb)
	if bool(empty_bo.get("cache_written", true)) or not DB.get_bag_cache().is_empty() or (empty_bo.get("lines", []) as Array).size() != 2:
		return _fail("empty-bag blackout should return 2 lines and no cache: %s" % str(empty_bo))
	return true

func _case_second_blackout_merge_999_cap_and_expired_purge() -> bool:
	var rec := _load_rec()
	if rec == null: return _fail("missing " + EXPEDITION_RECOVERY_PATH)
	_reset_db()
	var sp_cb := Callable(self, "_stub_species")
	var p0 := _make_mon("mg_0", 607, 12, 0)
	DB.save_pokemon_instance(p0); DB.set_party_slots([p0.uid])
	DB.add_inventory_item(2, 17, 600); DB.add_inventory_item(3, 4, 3); DB.add_inventory_item(8, 427, 1)
	rec.call("blackout_to_home", DB, {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:georgetown", "tile_x": 40, "tile_y": 50, "game_day": 4}, "", sp_cb)
	DB.add_inventory_item(2, 17, 500)
	var res2: Dictionary = rec.call("blackout_to_home", DB, {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:national-mall", "interior_id": "dc:washington-monument", "floor_id": "2F", "tile_x": 8, "tile_y": 10, "game_day": 5}, "", sp_cb)
	var c2: Dictionary = DB.get_bag_cache()
	var parsed: Dictionary = rec.call("parse_interior_floor", str(c2.get("interior_id", "")))
	var items2: Array = rec.call("parse_cache_items", c2)
	if not bool(res2.get("ok", false)) or not bool(res2.get("merged_previous", false)) or str(c2.get("interior_id", "")) != "dc:washington-monument|2F" \
			or str(parsed.get("interior_id", "")) != "dc:washington-monument" or str(parsed.get("floor_id", "")) != "2F" \
			or int(c2.get("tile_x", -1)) != 8 or int(c2.get("tile_y", -1)) != 10 or int(c2.get("dropped_game_day", -1)) != 5 \
			or items2.size() != 2 or int(items2[0]["item_id"]) != 4 or int(items2[0]["qty"]) != 3 or int(items2[1]["item_id"]) != 17 or int(items2[1]["qty"]) != 999:
		return _fail("2nd blackout merge/999-cap/indoor encoding failed: res=%s c2=%s items=%s" % [str(res2), str(c2), str(items2)])
	if bool((rec.call("check_bag_cache_expiry", DB, 7) as Dictionary).get("expired", true)):
		return _fail("merged cache expired too early on day 7")
	DB.add_inventory_item(2, 26, 2)
	var res3: Dictionary = rec.call("blackout_to_home", DB, {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:national-mall", "tile_x": 78, "tile_y": 47, "game_day": 8}, "", sp_cb)
	var items3: Array = rec.call("parse_cache_items", DB.get_bag_cache())
	if not bool(res3.get("expired_previous", false)) or bool(res3.get("merged_previous", true)) or items3.size() != 1 or int(items3[0]["item_id"]) != 26 or int(items3[0]["qty"]) != 2:
		return _fail("expired cache not purged before day-8 blackout: res=%s items=%s" % [str(res3), str(items3)])
	return true

func _case_outdoor_and_monument_2f_marker_interact_and_expiry_ui() -> bool:
	var rec := _load_rec()
	if rec == null: return _fail("missing " + EXPEDITION_RECOVERY_PATH)
	_reset_db()
	var sp_cb := Callable(self, "_stub_species"); var now := int(Time.get_unix_time_from_system())
	DB.upsert_neighbourhood_state("hood:washington-dc:georgetown", "city:washington-dc", 2, "pick", now)
	DB.upsert_neighbourhood_state("hood:washington-dc:national-mall", "city:washington-dc", 2, "pick", now)
	var p0 := _make_mon("mk_0", 607, 12, 20); DB.save_pokemon_instance(p0); DB.set_party_slots([p0.uid])
	DB.add_inventory_item(2, 17, 4); DB.set_world_clock_minutes(3 * 1440 + 600)
	rec.call("blackout_to_home", DB, {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:georgetown", "tile_x": 40, "tile_y": 52, "game_day": 4}, "", sp_cb)

	var mv := MapViewScene.instantiate(); mv.set_force_no_rom(true); add_child(mv)
	if not mv.load_place("city:washington-dc", true): _cleanup([mv]); return _fail("MapView.load_place failed")
	mv.get_player_walker().live_input_enabled = false
	var m_info: Dictionary = mv.get_bag_cache_marker_info()
	if mv.get_bag_cache_marker_sprite() == null or not bool(m_info.get("visible", false)) or str(m_info.get("area_id", "")) != "hood:washington-dc:georgetown" or m_info.get("local_tile", Vector2i.ZERO) != Vector2i(40, 52):
		_cleanup([mv]); return _fail("outdoor bag_cache marker missing/wrong: %s" % str(m_info))
	mv.place_player_in_area("hood:washington-dc:georgetown", Vector2i(40, 53), "N", false)
	if not mv.trigger_interact_for_walker() or DB.get_inventory_qty(17, 2) != 4 or not DB.get_bag_cache().is_empty() or mv.get_bag_cache_marker_sprite() != null \
			or str(mv.get_dialogue_box().call("current_text")) != str(rec.get("BAG_CACHE_RECOVERED_LINE")):
		_cleanup([mv]); return _fail("outdoor bag_cache interact recovery failed")
	mv.get_dialogue_box().call("close")

	# Outdoor expiry on day change
	rec.call("blackout_to_home", DB, {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:georgetown", "tile_x": 40, "tile_y": 52, "game_day": 4}, "", sp_cb)
	mv.sync_bag_cache_state(true)
	mv.get_world_clock().set_minutes(6 * 1440 + 600, true) # Day 7
	mv.refresh_time_of_day_and_hud()
	if not DB.get_bag_cache().is_empty() or mv.get_bag_cache_marker_sprite() != null or str(mv.get_dialogue_box().call("current_text")) != str(rec.get("BAG_CACHE_EXPIRED_LINE")):
		_cleanup([mv]); return _fail("outdoor day-7 expiry failed: '%s'" % str(mv.get_dialogue_box().call("current_text")))
	mv.get_dialogue_box().call("close")

	# Indoor Monument 2F -> marker ONLY on Monument 2F (NOT outdoor, NOT 1F, NOT 3F, NOT other interior)
	DB.add_inventory_item(3, 4, 6); mv.get_world_clock().set_minutes(3 * 1440 + 600, true)
	rec.call("blackout_to_home", DB, {"place_id": "city:washington-dc", "area_id": "hood:washington-dc:national-mall", "interior_id": "dc:washington-monument", "floor_id": "2F", "tile_x": 8, "tile_y": 10, "game_day": 4}, "", sp_cb)
	mv.sync_bag_cache_state(false)
	if mv.get_bag_cache_marker_sprite() != null: _cleanup([mv]); return _fail("indoor cache drew outdoor marker!")
	var iv := InteriorViewScript.new(); add_child(iv)
	iv.load_interior("dc:washington-monument", 0, "", true)
	iv.enable_walking(Vector2i(-1, -1), "N", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:national-mall", "return_x": 78, "return_y": 47}, mv.get_world_clock(), DB)
	iv.get_player_walker().live_input_enabled = false
	if iv.get_bag_cache_marker_sprite() != null: _cleanup([iv, mv]); return _fail("Monument 2F cache drew on 1F!")
	iv.switch_floor(1, Vector2i(15, 2), "S")
	if iv.get_bag_cache_marker_sprite() == null or not iv.get_bag_cache_marker_sprite().visible or iv.get_bag_cache_marker_tile() != Vector2i(8, 10):
		_cleanup([iv, mv]); return _fail("Monument 2F marker missing/wrong on 2F: %s" % str(iv.get_bag_cache_marker_tile()))
	iv.switch_floor(2, Vector2i(2, 2), "S")
	if iv.get_bag_cache_marker_sprite() != null: _cleanup([iv, mv]); return _fail("Monument 2F cache drew on 3F!")
	var iv_o := InteriorViewScript.new(); add_child(iv_o)
	iv_o.load_interior("dc:georgetown-ruins", 0, "", true)
	iv_o.enable_walking(Vector2i(-1, -1), "N", {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:georgetown", "return_x": 40, "return_y": 52}, mv.get_world_clock(), DB)
	if iv_o.get_bag_cache_marker_sprite() != null: _cleanup([iv_o, iv, mv]); return _fail("Monument 2F cache drew in georgetown-ruins!")
	remove_child(iv_o); iv_o.free()
	iv.switch_floor(1, Vector2i(8, 11), "N")
	if not iv.trigger_interact_for_walker() or DB.get_inventory_qty(4, 3) != 6 or not DB.get_bag_cache().is_empty() or iv.get_bag_cache_marker_sprite() != null:
		_cleanup([iv, mv]); return _fail("Monument 2F interact recovery failed")
	remove_child(iv); iv.free(); remove_child(mv); mv.free()
	return true

func _case_camp_bed_nurse_odette_yes_no_once_per_day_and_streak() -> bool:
	var rec := _load_rec()
	if rec == null: return _fail("missing " + EXPEDITION_RECOVERY_PATH)
	_reset_db()
	var p_a := _make_mon("cb_a", 607, 12, 5, 20, 5, 1, 35); var p_b := _make_mon("cb_b", 328, 12, 12, 75, 0, 10, 20)
	DB.save_pokemon_instance(p_a); DB.save_pokemon_instance(p_b); DB.set_party_slots([p_a.uid, p_b.uid]); DB.set_trip_progress(2, 1)
	var clk := WorldClock.new(); clk.set_minutes(600, true); clk.set_running(false)
	var iv := InteriorViewScript.new(); add_child(iv)
	iv.load_interior("dc:camp-infirmary", 0, "", true)
	iv.enable_walking(Vector2i(6, 4), "N", {"place_id": "city:washington-dc", "return_area_id": "camp:washington-dc", "return_x": 31, "return_y": 26}, clk, DB)
	iv.get_player_walker().live_input_enabled = false
	var dlg := iv.get_dialogue_box()
	# 1. Decline (NO)
	if not iv.trigger_interact_for_walker(): _cleanup([iv]); return _fail("could not talk to Nurse Odette")
	while dlg != null and dlg.is_open(): dlg.advance_or_close()
	var pr: Control = iv.get_camp_bed_prompt()
	if pr == null or not bool(pr.call("is_open")) or str(pr.call("get_prompt_text")) != str(rec.get("CAMP_BED_PROMPT")):
		_cleanup([iv]); return _fail("Nurse Odette did not open camp bed Yes/No prompt")
	_send_key(KEY_DOWN); _send_key(KEY_ENTER)
	if str(dlg.call("current_speaker")) != "Nurse Odette":
		_cleanup([iv]); return _fail("camp bed decline speaker mismatch: got '%s'" % str(dlg.call("current_speaker")))
	if DB.has_waypost_bed_rested("city:washington-dc", 1) or int((DB.get_party()[0] as Object).get("stamina")) != 20:
		_cleanup([iv]); return _fail("declining camp bed wrongly rested party")
	dlg.call("close")
	# 2. Accept (YES): +50 stamina ONLY, HP/PP/status/clock/streak untouched
	iv.trigger_interact_for_walker()
	while dlg != null and dlg.is_open(): dlg.advance_or_close()
	_send_key(KEY_ENTER)
	var r1: Dictionary = iv.get_last_camp_bed_result()
	var pa := DB.load_pokemon_instance("cb_a"); var pb := DB.load_pokemon_instance("cb_b")
	if not bool(r1.get("ok", false)) or str(dlg.call("current_speaker")) != "Nurse Odette" or str(dlg.call("current_text")) != str(rec.get("CAMP_BED_RESTED_LINE")) \
			or int(pa.get("stamina")) != 70 or int(pb.get("stamina")) != 100 or int(pa.get("current_hp")) != 5 or int(pa.get("status")) != 5 \
			or int(((pa.get("moves") as Array)[0] as Dictionary)["pp"]) != 1 or int(clk.game_epoch_minutes) != 600 \
			or int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != 2 or not DB.has_waypost_bed_rested("city:washington-dc", 1):
		_cleanup([iv]); return _fail("camp bed Yes mismatch: r1=%s" % str(r1))
	dlg.call("close")
	# 3. Second try same day refused
	iv.trigger_interact_for_walker()
	while dlg != null and dlg.is_open(): dlg.advance_or_close()
	_send_key(KEY_ENTER)
	var r2: Dictionary = iv.get_last_camp_bed_result()
	if bool(r2.get("ok", true)) or str(r2.get("reason", "")) != "already_rested_today" or str(dlg.call("current_speaker")) != "Nurse Odette" or str(dlg.call("current_text")) != str(rec.get("CAMP_BED_ALREADY_USED_LINE")) or int(DB.load_pokemon_instance("cb_a").get("stamina")) != 70:
		_cleanup([iv]); return _fail("2nd same-day camp bed rest not refused: %s" % str(r2))
	remove_child(iv); iv.free()
	# 4. Day 2 succeeds; park camp (site:*) refused (Decision 88)
	var r_d2: Dictionary = rec.call("rest_at_camp_bed", DB, "city:washington-dc", 2)
	var r_pk: Dictionary = rec.call("rest_at_camp_bed", DB, "site:yellowstone", 2)
	if not bool(r_d2.get("ok", false)) or int(DB.load_pokemon_instance("cb_a").get("stamina")) != 100 or bool(r_pk.get("ok", true)) or str(r_pk.get("reason", "")) != "no_bed_in_park":
		return _fail("Day 2 or park camp bed check failed: d2=%s pk=%s" % [str(r_d2), str(r_pk)])
	return true

func _run_seeded_batch(rec: Script, fam: Script, trv: Script, trial_count: int, seed_val: int) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = seed_val
	var sp_cb := Callable(self, "_stub_species")
	var areas := ["hood:washington-dc:national-mall", "hood:washington-dc:georgetown", "hood:washington-dc:capitol-hill", "hood:washington-dc:dupont-circle"]
	var floors := [["dc:washington-monument", "1F"], ["dc:washington-monument", "2F"], ["dc:washington-monument", "3F"], ["dc:georgetown-ruins", "1F"]]
	var pool := [[1, 78], [1, 79], [2, 17], [2, 26], [3, 4], [3, 3], [5, 132]]
	var stats := {"trials": 0, "blackouts": 0, "merges": 0, "recoveries": 0, "expiries": 0, "camp_beds": 0, "home_rests": 0, "digest": 0}
	_reset_db()
	var p0 := _make_mon("st_0", 607, 15, 30, 100); var pc0 := _make_mon("st_pc", 328, 12, 25, 100)
	pc0.location = "pc_box"; pc0.box_index = 0; pc0.box_slot = 0
	DB.save_pokemon_instance(p0); DB.save_pokemon_instance(pc0); DB.set_party_slots([p0.uid]); DB.set_inventory_item(8, 427, 1)
	var ar0 := int((DB.query_rows("SELECT COUNT(*) AS c FROM area_reveal;")[0] as Dictionary).get("c", 0))
	var mc0 := int((DB.query_rows("SELECT COUNT(*) AS c FROM map_cell;")[0] as Dictionary).get("c", 0))
	var vl0 := int((DB.query_rows("SELECT COUNT(*) AS c FROM visit_log;")[0] as Dictionary).get("c", 0))
	var cur_day := 1
	for t in range(trial_count):
		cur_day += rng.randi_range(0, 2)
		var op := rng.randi_range(0, 6)
		var pk: Array = pool[rng.randi_range(0, pool.size() - 1)]
		DB.add_inventory_item(int(pk[0]), int(pk[1]), rng.randi_range(1, 250))
		fam.call("record_visit_day", DB, "city:washington-dc", cur_day)
		if op == 0 or op == 1:
			var ctx := {"place_id": "city:washington-dc", "area_id": areas[rng.randi_range(0, areas.size() - 1)], "tile_x": rng.randi_range(2, 16), "tile_y": rng.randi_range(2, 10), "game_day": cur_day}
			if op == 1:
				var fl: Array = floors[rng.randi_range(0, floors.size() - 1)]
				ctx["interior_id"] = str(fl[0]); ctx["floor_id"] = str(fl[1])
			var br: Dictionary = rec.call("blackout_to_home", DB, ctx, "", sp_cb)
			if not bool(br.get("ok", false)) or int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != 0:
				return {"ok": false, "error": "trial %d blackout failed" % t}
			stats["blackouts"] = int(stats["blackouts"]) + 1
			if bool(br.get("merged_previous", false)): stats["merges"] = int(stats["merges"]) + 1
		elif op == 2:
			var rr: Dictionary = rec.call("recover_bag_cache", DB, cur_day)
			if bool(rr.get("ok", false)): stats["recoveries"] = int(stats["recoveries"]) + 1
			elif bool(rr.get("expired", false)): stats["expiries"] = int(stats["expiries"]) + 1
		elif op == 3:
			if bool((rec.call("check_bag_cache_expiry", DB, cur_day) as Dictionary).get("expired", false)): stats["expiries"] = int(stats["expiries"]) + 1
		elif op == 4:
			var sb := rng.randi_range(1, 3); DB.set_trip_progress(sb, cur_day)
			var mon := DB.load_pokemon_instance("st_0"); mon.set("stamina", rng.randi_range(5, 80)); DB.save_pokemon_instance(mon)
			if bool((rec.call("rest_at_camp_bed", DB, "city:washington-dc", cur_day) as Dictionary).get("ok", false)): stats["camp_beds"] = int(stats["camp_beds"]) + 1
			if int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != sb: return {"ok": false, "error": "trial %d camp bed altered streak" % t}
		elif op == 5:
			DB.set_trip_progress(2, cur_day)
			if not bool((rec.call("rest_at_home", DB, "", sp_cb) as Dictionary).get("ok", false)) or int(DB.get_trip_progress().get("main_quests_this_trip", -1)) != 0:
				return {"ok": false, "error": "trial %d home rest failed" % t}
			stats["home_rests"] = int(stats["home_rests"]) + 1
		else:
			if rng.randi_range(0, 1) == 0:
				trv.call("use_exit_rope", DB, {"in_interior": true, "return_info": {"place_id": "city:washington-dc", "return_area_id": "hood:washington-dc:national-mall", "return_x": 78, "return_y": 47}})
			else:
				var pre78 := DB.get_inventory_qty(78)
				if bool((trv.call("use_exit_rope", DB, {"in_interior": false}) as Dictionary).get("consumed", true)) or DB.get_inventory_qty(78) != pre78:
					return {"ok": false, "error": "trial %d outdoor exit rope consumed item" % t}
		if DB.get_inventory_qty(427, 8) != 1 or not bool(trv.call("has_bicycle", DB)) or DB.get_party().size() != 1 or DB.load_pokemon_instance("st_pc") == null:
			return {"ok": false, "error": "trial %d key item or pokemon lost" % t}
		for rv in DB.get_all_inventory():
			var q := int((rv as Dictionary).get("qty", 0))
			if q < 1 or q > 999: return {"ok": false, "error": "trial %d inv qty out of range: %d" % [t, q]}
		var bc: Dictionary = DB.get_bag_cache()
		for ci in rec.call("parse_cache_items", bc):
			var cq := int((ci as Dictionary).get("qty", 0))
			if int((ci as Dictionary).get("pocket_id", -1)) == 8 or cq < 1 or cq > 999: return {"ok": false, "error": "trial %d invalid bag_cache entry" % t}
		stats["trials"] = int(stats["trials"]) + 1
		stats["digest"] = (int(stats["digest"]) * 31 + DB.get_all_inventory().size() + (1 if not bc.is_empty() else 0)) & 0x7FFFFFFF
	if int((DB.query_rows("SELECT COUNT(*) AS c FROM area_reveal;")[0] as Dictionary).get("c", -1)) != ar0 or int((DB.query_rows("SELECT COUNT(*) AS c FROM map_cell;")[0] as Dictionary).get("c", -1)) != mc0 or int((DB.query_rows("SELECT COUNT(*) AS c FROM visit_log;")[0] as Dictionary).get("c", -1)) != vl0:
		return {"ok": false, "error": "GI1 violation: area_reveal, map_cell, or visit_log mutated"}
	stats["ok"] = true
	return stats

func _case_r4_determinism_and_r6_1000_trial_exploration_batch() -> bool:
	var rec := _load_rec()
	var fam := load(FAMILIARITY_PATH) as Script if ResourceLoader.exists(FAMILIARITY_PATH) else null
	var trv := load(TRAVEL_ITEMS_PATH) as Script if ResourceLoader.exists(TRAVEL_ITEMS_PATH) else null
	if rec == null or fam == null or trv == null: return _fail("missing explore services for exploration batch")
	var d1 := _run_seeded_batch(rec, fam, trv, 25, 202616302)
	var d2 := _run_seeded_batch(rec, fam, trv, 25, 202616302)
	if not bool(d1.get("ok", false)) or d1 != d2: return _fail("R4 determinism mismatch: d1=%s d2=%s" % [str(d1), str(d2)])
	var b := _run_seeded_batch(rec, fam, trv, 1000, 202616302)
	if not bool(b.get("ok", false)) or int(b.get("trials", 0)) != 1000: return _fail("R6 1000-trial batch failed: %s" % str(b))
	print("[EXPLORATION BATCH OK] %d/1000 trials seed=202616302 blackouts=%d merges=%d recoveries=%d expiries=%d camp_beds=%d home_rests=%d digest=%d" % [
		int(b["trials"]), int(b["blackouts"]), int(b["merges"]), int(b["recoveries"]), int(b["expiries"]), int(b["camp_beds"]), int(b["home_rests"]), int(b["digest"]),
	])
	return true

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe(): return _fail("DB.assert_test_safe failed")
	var cases := [
		["no_legacy_interim_recovery_references", Callable(self, "_case_no_legacy_interim_recovery_references")],
		["home_rest_and_trip_streak_reset", Callable(self, "_case_home_rest_and_trip_streak_reset")],
		["blackout_drop_survival_recovery_and_decay_vectors", Callable(self, "_case_blackout_drop_survival_recovery_and_decay_vectors")],
		["second_blackout_merge_999_cap_and_expired_purge", Callable(self, "_case_second_blackout_merge_999_cap_and_expired_purge")],
		["outdoor_and_monument_2f_marker_interact_and_expiry_ui", Callable(self, "_case_outdoor_and_monument_2f_marker_interact_and_expiry_ui")],
		["camp_bed_nurse_odette_yes_no_once_per_day_and_streak", Callable(self, "_case_camp_bed_nurse_odette_yes_no_once_per_day_and_streak")],
		["r4_determinism_and_r6_1000_trial_exploration_batch", Callable(self, "_case_r4_determinism_and_r6_1000_trial_exploration_batch")],
	]
	for pair in cases:
		if not bool((pair[1] as Callable).call()): _cleanup(); return false
		print("  [PASS] expedition_recovery_test::%s" % str(pair[0]))
	_cleanup()
	print("[EXPEDITION RECOVERY OK] %d/%d cases" % [cases.size(), cases.size()])
	return true
