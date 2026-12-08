extends Node

# Migration Runner Test Suite (Items 19, 28 / explore plan §4.2 & §4.6)
# Verifies sequential migration execution (v1 -> v2 -> v3),
# v2 -> v3 coordinate scrubbing & unlock preservation on fixture places,
# idempotent re-run behavior, and atomic rollback on failed migration statements.

const Grid := preload("res://world/grid.gd")
const PlacesPack := preload("res://world/places_pack.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")

const TEST_DB_PATH: String = "user://test/tenth_spring_test.db"
const TEST_TMP_PATH: String = "user://test/tenth_spring_test.db.tmp"
const V8_TEST_DB_PATH: String = "user://test/migration9_v8_raw/v8.db"
const V8_TEST_TMP_PATH: String = "user://test/migration9_v8_raw/v8.db.tmp"
const V9_TEST_DB_PATH: String = "user://test/migration10_v9_raw/v9.db"
const V9_TEST_TMP_PATH: String = "user://test/migration10_v9_raw/v9.db.tmp"
const MIG10_EXPECTED_TABLES: Dictionary = {
	"site_search_state": ["site_key", "area_id", "category", "state", "search_count", "last_search_day"],
	"cleared_interior": ["interior_id", "place_id", "cleared_game_day", "capstone_stamp_id"],
	"quest_state": ["quest_id", "status", "step_index", "progress_json", "accepted_game_day", "completed_game_day"],
	"journal_log": ["entry_id", "kind", "place_id", "collected_game_day"],
	"key_item_flag": ["flag_key", "value_int", "acquired_game_day"],
	"place_familiarity": ["place_id", "game_day"],
	"bag_cache": ["id", "place_id", "area_id", "interior_id", "tile_x", "tile_y", "dropped_game_day", "items_json"],
	"garden_plot": ["plot_index", "berry_item_id", "planted_game_day", "growth_days_required", "water_count", "last_watered_day"],
	"waypost_bed_rest": ["place_id", "game_day"],
	"trip_progress": ["id", "main_quests_this_trip", "trip_start_game_day"],
}

func _cleanup_test_files() -> void:
	DB.close()
	var to_clean = [
		TEST_DB_PATH,
		TEST_DB_PATH + "-wal",
		TEST_DB_PATH + "-shm",
		TEST_TMP_PATH,
		TEST_DB_PATH + ".jsonbak",
		TEST_DB_PATH + ".jsonbak.tmp",
		TEST_DB_PATH + ".jsonbak.1",
		TEST_DB_PATH + ".jsonbak.2",
		V8_TEST_DB_PATH,
		V8_TEST_DB_PATH + "-wal",
		V8_TEST_DB_PATH + "-shm",
		V8_TEST_TMP_PATH,
		V9_TEST_DB_PATH,
		V9_TEST_DB_PATH + "-wal",
		V9_TEST_DB_PATH + "-shm",
		V9_TEST_TMP_PATH,
	]
	for p in to_clean:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	PlacesPack.reset_active_pack_path()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _seed_raw_v8_db(db_path: String) -> String:
	for suf in ["", "-wal", "-shm", ".tmp"]:
		var p: String = db_path + suf
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	var base_dir: String = db_path.get_base_dir()
	if base_dir != "" and not DirAccess.dir_exists_absolute(base_dir):
		DirAccess.make_dir_recursive_absolute(base_dir)
	var raw: Object = ClassDB.instantiate("SQLite")
	raw.path = db_path
	if not raw.open_db():
		return "cannot open raw v8 SQLite db"
	var stmts: Array[String] = [
		"CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);",
		"CREATE TABLE world_clock (id INTEGER PRIMARY KEY CHECK (id = 1), game_epoch_minutes INTEGER NOT NULL DEFAULT 0, last_wall_sync INTEGER NOT NULL DEFAULT 0);",
		"CREATE TABLE map_cell (cell_x INTEGER NOT NULL, cell_y INTEGER NOT NULL, reveal_state INTEGER NOT NULL DEFAULT 0, tile_blob BLOB, first_revealed_at INTEGER, cell_seed INTEGER NOT NULL, zone TEXT NOT NULL DEFAULT 'wilds', biome TEXT NOT NULL DEFAULT 'plains', region TEXT NOT NULL DEFAULT 'South Atlantic', haunt_stage INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (cell_x, cell_y));",
		"CREATE TABLE place_node (id TEXT PRIMARY KEY, name TEXT, category INTEGER NOT NULL, cell_x INTEGER, cell_y INTEGER, tile_x INTEGER, tile_y INTEGER, reveal_state INTEGER NOT NULL DEFAULT 1, visit_count INTEGER NOT NULL DEFAULT 0, last_real_visit_at INTEGER, loot_state INTEGER NOT NULL DEFAULT 0, danger_tier INTEGER NOT NULL DEFAULT 1);",
		"CREATE TABLE visit_log (seq INTEGER NOT NULL, peer_id TEXT NOT NULL, place_id TEXT, lat REAL, lon REAL, started_at INTEGER, dwell_seconds INTEGER, kind TEXT NOT NULL, PRIMARY KEY (peer_id, seq));",
		"CREATE TABLE sync_peer (peer_id TEXT PRIMARY KEY, device_token_hash BLOB, last_applied_seq INTEGER NOT NULL DEFAULT 0, last_body_lat REAL, last_body_lon REAL, last_body_ts INTEGER);",
		"CREATE TABLE player_profile (id INTEGER PRIMARY KEY CHECK (id = 1), trainer_name TEXT, sprite_index INTEGER DEFAULT 0, pos_tile_x INTEGER, pos_tile_y INTEGER);",
		"CREATE TABLE base_state (id INTEGER PRIMARY KEY CHECK (id = 1), home_cell_x INTEGER, home_cell_y INTEGER);",
		"CREATE TABLE osm_cache (cell_x INTEGER, cell_y INTEGER, fetched_at INTEGER, payload BLOB, PRIMARY KEY (cell_x, cell_y));",
		"CREATE TABLE area_reveal (area_key TEXT PRIMARY KEY, kind TEXT NOT NULL, unlocked_at INTEGER NOT NULL);",
		"CREATE TABLE distort_list (place_id TEXT PRIMARY KEY, unlocked_at INTEGER NOT NULL, reason TEXT NOT NULL);",
		"CREATE TABLE neighbourhood_state (area_id TEXT PRIMARY KEY, place_id TEXT NOT NULL, state INTEGER NOT NULL, opened_at INTEGER NOT NULL, opened_by TEXT NOT NULL, entered_at INTEGER, finished_at INTEGER);",
		"CREATE TABLE player_session (id INTEGER PRIMARY KEY CHECK (id = 1), place_id TEXT NOT NULL DEFAULT '', area_id TEXT NOT NULL DEFAULT '', tile_x INTEGER NOT NULL DEFAULT 0, tile_y INTEGER NOT NULL DEFAULT 0, facing TEXT NOT NULL DEFAULT 'S', interior_id TEXT NOT NULL DEFAULT '', interior_floor INTEGER NOT NULL DEFAULT 0, interior_x INTEGER NOT NULL DEFAULT 0, interior_y INTEGER NOT NULL DEFAULT 0, return_area_id TEXT NOT NULL DEFAULT '', return_x INTEGER NOT NULL DEFAULT 0, return_y INTEGER NOT NULL DEFAULT 0, route_origin_area_id TEXT NOT NULL DEFAULT '', active_route_id TEXT NOT NULL DEFAULT '', route_time_accum_milli INTEGER NOT NULL DEFAULT 0, route_time_charged_min INTEGER NOT NULL DEFAULT 0);",
		"CREATE TABLE collected_item (item_key TEXT PRIMARY KEY, area_id TEXT NOT NULL, kind TEXT NOT NULL, item_name TEXT NOT NULL, collected_at INTEGER NOT NULL);",
		"CREATE TABLE opened_gate (interior_id TEXT NOT NULL, gate_id TEXT NOT NULL, opened_at INTEGER NOT NULL, PRIMARY KEY (interior_id, gate_id));",
		"CREATE TABLE pokemon_instance (uid TEXT PRIMARY KEY, dex INTEGER NOT NULL, nickname TEXT NOT NULL DEFAULT '', level INTEGER NOT NULL DEFAULT 1, exp INTEGER NOT NULL DEFAULT 0, iv_hp INTEGER NOT NULL DEFAULT 0, iv_atk INTEGER NOT NULL DEFAULT 0, iv_def INTEGER NOT NULL DEFAULT 0, iv_spa INTEGER NOT NULL DEFAULT 0, iv_spd INTEGER NOT NULL DEFAULT 0, iv_spe INTEGER NOT NULL DEFAULT 0, ev_hp INTEGER NOT NULL DEFAULT 0, ev_atk INTEGER NOT NULL DEFAULT 0, ev_def INTEGER NOT NULL DEFAULT 0, ev_spa INTEGER NOT NULL DEFAULT 0, ev_spd INTEGER NOT NULL DEFAULT 0, ev_spe INTEGER NOT NULL DEFAULT 0, original_nature INTEGER NOT NULL DEFAULT 0, mint_nature INTEGER NOT NULL DEFAULT -1, ability_id INTEGER NOT NULL DEFAULT 0, ability_slot INTEGER NOT NULL DEFAULT 0, gender INTEGER NOT NULL DEFAULT 0, is_shiny INTEGER NOT NULL DEFAULT 0, personality_bit INTEGER NOT NULL DEFAULT 0, moves_json TEXT NOT NULL DEFAULT '[]', current_hp INTEGER NOT NULL DEFAULT 1, status INTEGER NOT NULL DEFAULT 0, sleep_turns INTEGER NOT NULL DEFAULT 0, stamina INTEGER NOT NULL DEFAULT 100, friendship INTEGER NOT NULL DEFAULT 70, held_item_id INTEGER NOT NULL DEFAULT 0, recoil_damage_taken INTEGER NOT NULL DEFAULT 0, used_move_counts_json TEXT NOT NULL DEFAULT '{}', ball_item_id INTEGER NOT NULL DEFAULT 4, location TEXT NOT NULL DEFAULT 'party', box_index INTEGER NOT NULL DEFAULT -1, box_slot INTEGER NOT NULL DEFAULT -1, caught_area_id TEXT NOT NULL DEFAULT '', caught_cell_x INTEGER NOT NULL DEFAULT 0, caught_cell_y INTEGER NOT NULL DEFAULT 0, caught_category TEXT NOT NULL DEFAULT '', caught_game_day INTEGER NOT NULL DEFAULT 0);",
		"CREATE TABLE party_slot (slot INTEGER PRIMARY KEY CHECK (slot >= 0 AND slot <= 5), pokemon_uid TEXT NOT NULL UNIQUE REFERENCES pokemon_instance(uid) ON DELETE CASCADE);",
		"CREATE TABLE inventory_item (pocket INTEGER NOT NULL, item_id INTEGER NOT NULL, qty INTEGER NOT NULL DEFAULT 0 CHECK (qty >= 0), PRIMARY KEY (pocket, item_id));",
		"CREATE TABLE pokedex_entry (dex INTEGER PRIMARY KEY CHECK (dex >= 1 AND dex <= 905), seen INTEGER NOT NULL DEFAULT 0, caught INTEGER NOT NULL DEFAULT 0, defeated_legendary INTEGER NOT NULL DEFAULT 0, first_caught_cell_x INTEGER, first_caught_cell_y INTEGER, first_caught_category TEXT NOT NULL DEFAULT '', first_caught_game_day INTEGER NOT NULL DEFAULT 0);",
		"CREATE TABLE battle_settings (id INTEGER PRIMARY KEY CHECK (id = 1), difficulty TEXT NOT NULL DEFAULT 'standard', auto_run INTEGER NOT NULL DEFAULT 0, has_keystone INTEGER NOT NULL DEFAULT 0, field_effects_enabled INTEGER NOT NULL DEFAULT 1, starter_chosen INTEGER NOT NULL DEFAULT 0, starter_dex INTEGER NOT NULL DEFAULT 0, last_repel_item_id INTEGER NOT NULL DEFAULT 0, repel_steps_remaining INTEGER NOT NULL DEFAULT 0);",
		"INSERT INTO meta (key, value) VALUES ('schema_version', '8');",
		"INSERT INTO world_clock (id, game_epoch_minutes, last_wall_sync) VALUES (1, 900, 123456);",
		"INSERT INTO player_profile (id, trainer_name, sprite_index, pos_tile_x, pos_tile_y) VALUES (1, 'Walker', 1, 20, 30);",
		"INSERT INTO base_state (id, home_cell_x, home_cell_y) VALUES (1, NULL, NULL);",
		"INSERT INTO map_cell (cell_x, cell_y, reveal_state, first_revealed_at, cell_seed, zone, biome, region, haunt_stage) VALUES (4, 4, 2, 1000, 555, 'downtown', 'city', 'South Atlantic', 1);",
		"INSERT INTO area_reveal (area_key, kind, unlocked_at) VALUES ('osm:n9104', 'neighbourhood', 1000);",
		"INSERT INTO distort_list (place_id, unlocked_at, reason) VALUES ('city:washington-dc', 900, 'starter');",
		"INSERT INTO neighbourhood_state (area_id, place_id, state, opened_at, opened_by, entered_at, finished_at) VALUES ('hood:washington-dc:georgetown', 'city:washington-dc', 2, 1000, 'first_pick', 2000, NULL);",
		"INSERT INTO player_session (id, place_id, area_id, tile_x, tile_y, facing, interior_id, interior_floor, interior_x, interior_y, return_area_id, return_x, return_y, route_origin_area_id, active_route_id, route_time_accum_milli, route_time_charged_min) VALUES (1, 'city:washington-dc', 'hood:washington-dc:georgetown', 12, 14, 'N', '', 0, 0, 0, '', 0, 0, '', '', 0, 0);",
		"INSERT INTO collected_item (item_key, area_id, kind, item_name, collected_at) VALUES ('ball:dc:1', 'hood:washington-dc:georgetown', 'ball', 'item_17', 5000);",
		"INSERT INTO opened_gate (interior_id, gate_id, opened_at) VALUES ('dc:georgetown-ruins', 'gate_1', 6000);",
		"INSERT INTO pokemon_instance (uid, dex, nickname, level, exp, current_hp) VALUES ('uid_v8_1', 607, 'Lantern', 15, 1200, 38);",
		"INSERT INTO party_slot (slot, pokemon_uid) VALUES (0, 'uid_v8_1');",
		"INSERT INTO inventory_item (pocket, item_id, qty) VALUES (3, 2, 7);",
		"INSERT INTO battle_settings (id, difficulty, auto_run, has_keystone, field_effects_enabled, starter_chosen, starter_dex, last_repel_item_id, repel_steps_remaining) VALUES (1, 'challenging', 1, 1, 1, 1, 607, 76, 120);",
		"INSERT INTO pokedex_entry (dex, seen, caught, defeated_legendary, first_caught_cell_x, first_caught_cell_y, first_caught_category, first_caught_game_day) VALUES (92, 1, 1, 0, 0, 0, 'cemetery', 3);",
		"INSERT INTO pokedex_entry (dex, seen, caught, defeated_legendary, first_caught_cell_x, first_caught_cell_y, first_caught_category, first_caught_game_day) VALUES (487, 1, 0, 1, NULL, NULL, '', 0);",
		"INSERT INTO pokedex_entry (dex, seen, caught, defeated_legendary, first_caught_cell_x, first_caught_cell_y, first_caught_category, first_caught_game_day) VALUES (607, 1, 0, 0, NULL, NULL, '', 0);",
	]
	for s in stmts:
		if not raw.query(s):
			var em: String = str(raw.error_message)
			raw.close_db()
			return "v8 seed SQL failed: %s" % em
	raw.close_db()
	return ""

func _test_migration_v8_to_v9() -> String:
	DB.close()
	var serr: String = _seed_raw_v8_db(V8_TEST_DB_PATH)
	if serr != "":
		return serr
	DB.configure_paths(V8_TEST_DB_PATH, V8_TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return "assert_test_safe failed for v8 raw migration db"
	DB.init_db()
	if not DB.is_open():
		return "DB failed to open raw v8 db for v8->v9 migration"
	# Check cleared_street_pokemon table and columns (naming table explicitly on failure).
	var csp_cols: Array = DB._rows("PRAGMA table_info(cleared_street_pokemon);")
	if csp_cols.size() != 3:
		return "cleared_street_pokemon table missing or wrong columns after v8->v9 migration (got %d cols)" % csp_cols.size()
	var csp_names: Array[String] = []
	for col in csp_cols:
		var ctype: String = str((col as Dictionary).get("type", "")).to_upper()
		if ctype.contains("REAL"):
			return "Golden Invariant 2 violated — REAL column in cleared_street_pokemon: %s" % str(col)
		csp_names.append(str((col as Dictionary).get("name", "")))
	if csp_names != ["street_key", "area_id", "cleared_game_day"]:
		return "cleared_street_pokemon columns mismatch: %s" % str(csp_names)
	var csp_init_cnt := DB._rows("SELECT COUNT(*) AS c FROM cleared_street_pokemon;")
	if csp_init_cnt.is_empty() or int(csp_init_cnt[0].get("c", -1)) != 0:
		return "cleared_street_pokemon must start empty after v8->v9 migration"
	# Check pokedex_entry.search_level column (naming search_level explicitly on failure).
	var px_cols: Array = DB._rows("PRAGMA table_info(pokedex_entry);")
	var found_search_level := false
	for col in px_cols:
		var cname: String = str((col as Dictionary).get("name", ""))
		var ctype: String = str((col as Dictionary).get("type", "")).to_upper()
		if ctype.contains("REAL"):
			return "Golden Invariant 2 violated — REAL column in pokedex_entry: %s" % str(col)
		if cname == "search_level":
			found_search_level = true
			if not ctype.contains("INT"):
				return "pokedex_entry.search_level expected INTEGER, got %s" % ctype
	if not found_search_level or px_cols.size() != 9:
		return "pokedex_entry missing search_level column after v8->v9 migration (cols=%d)" % px_cols.size()
	if DB.get_schema_version() != 10 or DB.CURRENT_SCHEMA_VERSION != 10:
		return "expected schema_version 10 after v8->v9->v10 migration, got ver=%d const=%d" % [DB.get_schema_version(), DB.CURRENT_SCHEMA_VERSION]
	# Verify 31 tables, integrity_check == ok, non_null_real_count == 0.
	var tbls: Array = DB._rows("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%';")
	if tbls.size() != 31:
		return "expected 31 tables after v8->v9->v10 migration, got %d" % tbls.size()
	var ic: Array = DB._rows("PRAGMA integrity_check;")
	if ic.is_empty() or str((ic[0] as Dictionary).get("integrity_check", "")) != "ok":
		return "PRAGMA integrity_check failed after v8->v9 migration: %s" % str(ic)
	for t in tbls:
		var tn: String = str((t as Dictionary).get("name", ""))
		for col in DB._rows("PRAGMA table_info(" + tn + ");"):
			if str((col as Dictionary).get("type", "")).to_upper().contains("REAL"):
				var cn: String = str((col as Dictionary).get("name", ""))
				var cr: Array = DB._rows("SELECT COUNT(*) AS c FROM " + tn + " WHERE " + cn + " IS NOT NULL;")
				if not cr.is_empty() and int(cr[0].get("c", 0)) != 0:
					return "non-NULL REAL value in %s.%s" % [tn, cn]
	# Verify every pre-existing v8 row is intact and all 3 pokedex rows default search_level == 0.
	var wc := DB.get_world_clock()
	var mc := DB.get_map_cell(4, 4)
	var ps := DB.get_player_session()
	var bs := DB.get_battle_settings()
	if int(wc.get("game_epoch_minutes", 0)) != 900 or int(mc.get("cell_seed", 0)) != 555 or str(ps.get("facing", "")) != "N" or str(bs.get("difficulty", "")) != "challenging" or int(DB.get_inventory_qty(2, 3)) != 7 or DB.get_party_uids() != ["uid_v8_1"]:
		return "pre-existing v8 rows altered during v8->v9 migration"
	var px92 := DB.get_pokedex_entry(92)
	var px487 := DB.get_pokedex_entry(487)
	var px607 := DB.get_pokedex_entry(607)
	if int(px92.get("seen", 0)) != 1 or int(px92.get("caught", 0)) != 1 or int(px92.get("first_caught_cell_x", -1)) != 0 or int(px92.get("first_caught_cell_y", -1)) != 0 or str(px92.get("first_caught_category", "")) != "cemetery" or int(px92.get("first_caught_game_day", 0)) != 3 or int(px92.get("search_level", -1)) != 0:
		return "v8->v9 pokedex #92 mismatch: %s" % str(px92)
	if int(px487.get("defeated_legendary", 0)) != 1 or int(px487.get("search_level", -1)) != 0 or int(px607.get("seen", 0)) != 1 or int(px607.get("search_level", -1)) != 0:
		return "v8->v9 pokedex #487/#607 mismatch: %s / %s" % [str(px487), str(px607)]
	var all_px := DB.get_all_pokedex_entries()
	if all_px.size() != 3 or not (all_px[0] as Dictionary).has("search_level"):
		return "get_all_pokedex_entries missing search_level or row count mismatch: %s" % str(all_px)
	# Verify double-open idempotency.
	DB.close()
	DB.init_db()
	DB._run_migrations(DB.MIGRATIONS)
	if DB.get_schema_version() != 10 or DB.get_all_pokedex_entries().size() != 3:
		return "v8->v9->v10 double-open not idempotent"
	# Verify all 7 Migration 9 helper methods exist.
	for mname in ["make_street_key", "mark_street_pokemon_cleared", "is_street_pokemon_cleared", "get_cleared_street_pokemon_for_area", "get_pokedex_search_level", "set_pokedex_search_level", "increment_pokedex_search_level"]:
		if not DB.has_method(mname):
			return "DB missing Migration 9 helper method %s" % mname
	# V-Key vectors (tile-keyed "<area_id>@<x>,<y>", Decision 103).
	var vk_mall := str(DB.call("make_street_key", "hood:washington-dc:national-mall", 14, 27))
	if vk_mall != "hood:washington-dc:national-mall@14,27":
		return "V-Key national-mall@14,27 mismatch: got %s" % vk_mall
	var vk_zero := str(DB.call("make_street_key", "hood:washington-dc:national-mall", 0, 0))
	if vk_zero != "hood:washington-dc:national-mall@0,0":
		return "V-Key national-mall@0,0 mismatch: got %s" % vk_zero
	var vk_trim := str(DB.call("make_street_key", "  hood:dc:a  ", 3, 5))
	if vk_trim != "hood:dc:a@3,5":
		return "V-Key whitespace trim mismatch: got %s" % vk_trim
	var vk_route := str(DB.call("make_street_key", "route:washington-dc:monument-grounds#1", 12, 8))
	if vk_route != "route:washington-dc:monument-grounds#1@12,8":
		return "V-Key route#1@12,8 mismatch: got %s" % vk_route
	if str(DB.call("make_street_key", "", 0, 0)) != "" or str(DB.call("make_street_key", "   ", 14, 27)) != "" or str(DB.call("make_street_key", "hood:x", -1, 0)) != "" or str(DB.call("make_street_key", "hood:x", 0, -1)) != "" or str(DB.call("make_street_key", "hood:x", -3, -4)) != "":
		return "V-Key invalid input guard failed"
	# V-Street vectors (tile keys, idempotent earliest day, negative clamp, sorted per-area isolation, SQLi).
	var k_a2 := str(DB.call("make_street_key", "hood:dc:a", 14, 27))
	var k_a1 := str(DB.call("make_street_key", "hood:dc:a", 11, 10))
	var k_a3 := str(DB.call("make_street_key", "hood:dc:a", 14, 20))
	var k_b1 := str(DB.call("make_street_key", "hood:dc:b", 12, 15))
	if bool(DB.call("is_street_pokemon_cleared", k_a2)):
		return "V-Street uncleared key reported cleared"
	if bool(DB.call("mark_street_pokemon_cleared", "", "hood:dc:a", 1)) or bool(DB.call("mark_street_pokemon_cleared", k_a1, "", 1)):
		return "V-Street accepted empty key or area_id"
	if not bool(DB.call("mark_street_pokemon_cleared", k_a2, "hood:dc:a", 3)) or not bool(DB.call("mark_street_pokemon_cleared", k_a2, "hood:dc:a", 9)):
		return "V-Street mark_street_pokemon_cleared failed"
	var day_rows := DB._rows("SELECT cleared_game_day FROM cleared_street_pokemon WHERE street_key = ?;", [k_a2])
	if day_rows.is_empty() or int(day_rows[0].get("cleared_game_day", -1)) != 3:
		return "V-Street re-mark did not preserve earliest cleared_game_day=3: %s" % str(day_rows)
	if not bool(DB.call("mark_street_pokemon_cleared", k_a1, "hood:dc:a", -5)):
		return "V-Street negative day mark failed"
	var neg_rows := DB._rows("SELECT cleared_game_day FROM cleared_street_pokemon WHERE street_key = ?;", [k_a1])
	if neg_rows.is_empty() or int(neg_rows[0].get("cleared_game_day", -1)) != 0:
		return "V-Street negative cleared_game_day not clamped to 0: %s" % str(neg_rows)
	if not bool(DB.call("mark_street_pokemon_cleared", k_a3, "hood:dc:a", 5)):
		return "V-Street second same-x tile mark failed"
	DB.call("mark_street_pokemon_cleared", k_b1, "hood:dc:b", 4)
	if not bool(DB.call("is_street_pokemon_cleared", k_a2)) or not bool(DB.call("is_street_pokemon_cleared", k_a1)) or not bool(DB.call("is_street_pokemon_cleared", k_a3)):
		return "V-Street is_street_pokemon_cleared mismatch"
	if bool(DB.call("is_street_pokemon_cleared", "hood:dc:a:0")) or bool(DB.call("is_street_pokemon_cleared", "hood:dc:a:14,27")):
		return "V-Street matched legacy colon key unexpectedly"
	var area_a: Array = DB.call("get_cleared_street_pokemon_for_area", "hood:dc:a")
	if area_a != ["hood:dc:a@11,10", "hood:dc:a@14,20", "hood:dc:a@14,27"]:
		return "V-Street get_cleared_street_pokemon_for_area mismatch: %s" % str(area_a)
	var inj_key := "inj'); DROP TABLE pokedex_entry;--"
	if not bool(DB.call("mark_street_pokemon_cleared", inj_key, "hood:dc:inj", 1)) or not bool(DB.call("is_street_pokemon_cleared", inj_key)):
		return "V-Street SQLi literal round-trip failed"
	if DB._rows("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'pokedex_entry';").is_empty():
		return "V-Street SQLi dropped pokedex_entry"
	# V-Search vectors (absent, upsert without inflating seen/caught, preservation on mark_pokedex_*, clamp 0..999, bounds 1..905).
	if int(DB.call("get_pokedex_search_level", 396)) != 0:
		return "V-Search absent #396 expected 0"
	if int(DB.call("increment_pokedex_search_level", 396, 1)) != 1:
		return "V-Search inc(396, 1) expected 1"
	var px396 := DB.get_pokedex_entry(396)
	if int(px396.get("seen", -1)) != 0 or int(px396.get("caught", -1)) != 0 or int(px396.get("search_level", -1)) != 1 or DB.get_pokedex_seen_count() != 3 or DB.get_pokedex_caught_count() != 1:
		return "V-Search upsert inflated seen/caught counts: %s" % str(px396)
	if int(DB.call("increment_pokedex_search_level", 396, 4)) != 5:
		return "V-Search inc(396, 4) expected 5"
	DB.mark_pokedex_caught(396, 1, 2, "parkland", 4)
	px396 = DB.get_pokedex_entry(396)
	if int(px396.get("search_level", -1)) != 5 or int(px396.get("caught", 0)) != 1 or int(px396.get("first_caught_cell_x", -1)) != 1 or int(px396.get("first_caught_cell_y", -1)) != 2:
		return "V-Search mark_pokedex_caught did not preserve search_level=5: %s" % str(px396)
	DB.call("set_pokedex_search_level", 487, 7)
	DB.mark_pokedex_seen(487)
	DB.mark_pokedex_defeated_legendary(487)
	if int(DB.call("get_pokedex_search_level", 487)) != 7:
		return "V-Search mark_pokedex_seen/defeated_legendary altered search_level"
	if int(DB.call("increment_pokedex_search_level", 396, -10)) != 0 or int(DB.get_pokedex_entry(396).get("caught", 0)) != 1:
		return "V-Search negative delta clamp or caught preservation failed"
	if not bool(DB.call("set_pokedex_search_level", 396, 1500)) or int(DB.call("get_pokedex_search_level", 396)) != 999:
		return "V-Search upper clamp 999 failed"
	if not bool(DB.call("set_pokedex_search_level", 396, -3)) or int(DB.call("get_pokedex_search_level", 396)) != 0:
		return "V-Search lower clamp 0 failed"
	if int(DB.call("get_pokedex_search_level", 0)) != 0 or int(DB.call("increment_pokedex_search_level", 0, 1)) != 0 or bool(DB.call("set_pokedex_search_level", 0, 5)) or int(DB.call("get_pokedex_search_level", 906)) != 0 or int(DB.call("increment_pokedex_search_level", 906, 1)) != 0 or bool(DB.call("set_pokedex_search_level", 906, 5)):
		return "V-Search out-of-range dex guard (0 / 906) failed"
	# Persist across close -> closed-DB guards -> reopen.
	DB.call("set_pokedex_search_level", 396, 42)
	DB.close()
	if bool(DB.call("is_street_pokemon_cleared", k_a2)) or bool(DB.call("mark_street_pokemon_cleared", "hood:dc:c@10,10", "hood:dc:c", 1)) or not (DB.call("get_cleared_street_pokemon_for_area", "hood:dc:a") as Array).is_empty() or int(DB.call("get_pokedex_search_level", 396)) != 0 or bool(DB.call("set_pokedex_search_level", 396, 5)) or int(DB.call("increment_pokedex_search_level", 396, 1)) != 0:
		return "Migration 9 helpers did not guard closed DB safely"
	DB.init_db()
	if not bool(DB.call("is_street_pokemon_cleared", k_a2)) or (DB.call("get_cleared_street_pokemon_for_area", "hood:dc:a") as Array) != ["hood:dc:a@11,10", "hood:dc:a@14,20", "hood:dc:a@14,27"] or int(DB.call("get_pokedex_search_level", 396)) != 42 or int(DB.call("get_pokedex_search_level", 487)) != 7 or int(DB.get_pokedex_entry(396).get("search_level", -1)) != 42:
		return "Migration 9 close/reopen persistence check failed"
	DB.close()
	return ""

func _seed_raw_v9_db(db_path: String) -> String:
	for suf in ["", "-wal", "-shm", ".tmp"]:
		var p: String = db_path + suf
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	var base_dir: String = db_path.get_base_dir()
	if base_dir != "" and not DirAccess.dir_exists_absolute(base_dir):
		DirAccess.make_dir_recursive_absolute(base_dir)
	var raw: Object = ClassDB.instantiate("SQLite")
	raw.path = db_path
	if not raw.open_db():
		return "cannot open raw v9 SQLite db"
	var stmts: Array[String] = [
		"CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);",
		"CREATE TABLE world_clock (id INTEGER PRIMARY KEY CHECK (id = 1), game_epoch_minutes INTEGER NOT NULL DEFAULT 0, last_wall_sync INTEGER NOT NULL DEFAULT 0);",
		"CREATE TABLE map_cell (cell_x INTEGER NOT NULL, cell_y INTEGER NOT NULL, reveal_state INTEGER NOT NULL DEFAULT 0, tile_blob BLOB, first_revealed_at INTEGER, cell_seed INTEGER NOT NULL, zone TEXT NOT NULL DEFAULT 'wilds', biome TEXT NOT NULL DEFAULT 'plains', region TEXT NOT NULL DEFAULT 'South Atlantic', haunt_stage INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (cell_x, cell_y));",
		"CREATE TABLE place_node (id TEXT PRIMARY KEY, name TEXT, category INTEGER NOT NULL, cell_x INTEGER, cell_y INTEGER, tile_x INTEGER, tile_y INTEGER, reveal_state INTEGER NOT NULL DEFAULT 1, visit_count INTEGER NOT NULL DEFAULT 0, last_real_visit_at INTEGER, loot_state INTEGER NOT NULL DEFAULT 0, danger_tier INTEGER NOT NULL DEFAULT 1);",
		"CREATE TABLE visit_log (seq INTEGER NOT NULL, peer_id TEXT NOT NULL, place_id TEXT, lat REAL, lon REAL, started_at INTEGER, dwell_seconds INTEGER, kind TEXT NOT NULL, PRIMARY KEY (peer_id, seq));",
		"CREATE TABLE sync_peer (peer_id TEXT PRIMARY KEY, device_token_hash BLOB, last_applied_seq INTEGER NOT NULL DEFAULT 0, last_body_lat REAL, last_body_lon REAL, last_body_ts INTEGER);",
		"CREATE TABLE player_profile (id INTEGER PRIMARY KEY CHECK (id = 1), trainer_name TEXT, sprite_index INTEGER DEFAULT 0, pos_tile_x INTEGER, pos_tile_y INTEGER);",
		"CREATE TABLE base_state (id INTEGER PRIMARY KEY CHECK (id = 1), home_cell_x INTEGER, home_cell_y INTEGER);",
		"CREATE TABLE osm_cache (cell_x INTEGER, cell_y INTEGER, fetched_at INTEGER, payload BLOB, PRIMARY KEY (cell_x, cell_y));",
		"CREATE TABLE area_reveal (area_key TEXT PRIMARY KEY, kind TEXT NOT NULL, unlocked_at INTEGER NOT NULL);",
		"CREATE TABLE distort_list (place_id TEXT PRIMARY KEY, unlocked_at INTEGER NOT NULL, reason TEXT NOT NULL);",
		"CREATE TABLE neighbourhood_state (area_id TEXT PRIMARY KEY, place_id TEXT NOT NULL, state INTEGER NOT NULL, opened_at INTEGER NOT NULL, opened_by TEXT NOT NULL, entered_at INTEGER, finished_at INTEGER);",
		"CREATE TABLE player_session (id INTEGER PRIMARY KEY CHECK (id = 1), place_id TEXT NOT NULL DEFAULT '', area_id TEXT NOT NULL DEFAULT '', tile_x INTEGER NOT NULL DEFAULT 0, tile_y INTEGER NOT NULL DEFAULT 0, facing TEXT NOT NULL DEFAULT 'S', interior_id TEXT NOT NULL DEFAULT '', interior_floor INTEGER NOT NULL DEFAULT 0, interior_x INTEGER NOT NULL DEFAULT 0, interior_y INTEGER NOT NULL DEFAULT 0, return_area_id TEXT NOT NULL DEFAULT '', return_x INTEGER NOT NULL DEFAULT 0, return_y INTEGER NOT NULL DEFAULT 0, route_origin_area_id TEXT NOT NULL DEFAULT '', active_route_id TEXT NOT NULL DEFAULT '', route_time_accum_milli INTEGER NOT NULL DEFAULT 0, route_time_charged_min INTEGER NOT NULL DEFAULT 0);",
		"CREATE TABLE collected_item (item_key TEXT PRIMARY KEY, area_id TEXT NOT NULL, kind TEXT NOT NULL, item_name TEXT NOT NULL, collected_at INTEGER NOT NULL);",
		"CREATE TABLE opened_gate (interior_id TEXT NOT NULL, gate_id TEXT NOT NULL, opened_at INTEGER NOT NULL, PRIMARY KEY (interior_id, gate_id));",
		"CREATE TABLE pokemon_instance (uid TEXT PRIMARY KEY, dex INTEGER NOT NULL, nickname TEXT NOT NULL DEFAULT '', level INTEGER NOT NULL DEFAULT 1, exp INTEGER NOT NULL DEFAULT 0, iv_hp INTEGER NOT NULL DEFAULT 0, iv_atk INTEGER NOT NULL DEFAULT 0, iv_def INTEGER NOT NULL DEFAULT 0, iv_spa INTEGER NOT NULL DEFAULT 0, iv_spd INTEGER NOT NULL DEFAULT 0, iv_spe INTEGER NOT NULL DEFAULT 0, ev_hp INTEGER NOT NULL DEFAULT 0, ev_atk INTEGER NOT NULL DEFAULT 0, ev_def INTEGER NOT NULL DEFAULT 0, ev_spa INTEGER NOT NULL DEFAULT 0, ev_spd INTEGER NOT NULL DEFAULT 0, ev_spe INTEGER NOT NULL DEFAULT 0, original_nature INTEGER NOT NULL DEFAULT 0, mint_nature INTEGER NOT NULL DEFAULT -1, ability_id INTEGER NOT NULL DEFAULT 0, ability_slot INTEGER NOT NULL DEFAULT 0, gender INTEGER NOT NULL DEFAULT 0, is_shiny INTEGER NOT NULL DEFAULT 0, personality_bit INTEGER NOT NULL DEFAULT 0, moves_json TEXT NOT NULL DEFAULT '[]', current_hp INTEGER NOT NULL DEFAULT 1, status INTEGER NOT NULL DEFAULT 0, sleep_turns INTEGER NOT NULL DEFAULT 0, stamina INTEGER NOT NULL DEFAULT 100, friendship INTEGER NOT NULL DEFAULT 70, held_item_id INTEGER NOT NULL DEFAULT 0, recoil_damage_taken INTEGER NOT NULL DEFAULT 0, used_move_counts_json TEXT NOT NULL DEFAULT '{}', ball_item_id INTEGER NOT NULL DEFAULT 4, location TEXT NOT NULL DEFAULT 'party', box_index INTEGER NOT NULL DEFAULT -1, box_slot INTEGER NOT NULL DEFAULT -1, caught_area_id TEXT NOT NULL DEFAULT '', caught_cell_x INTEGER NOT NULL DEFAULT 0, caught_cell_y INTEGER NOT NULL DEFAULT 0, caught_category TEXT NOT NULL DEFAULT '', caught_game_day INTEGER NOT NULL DEFAULT 0);",
		"CREATE TABLE party_slot (slot INTEGER PRIMARY KEY CHECK (slot >= 0 AND slot <= 5), pokemon_uid TEXT NOT NULL UNIQUE REFERENCES pokemon_instance(uid) ON DELETE CASCADE);",
		"CREATE TABLE inventory_item (pocket INTEGER NOT NULL, item_id INTEGER NOT NULL, qty INTEGER NOT NULL DEFAULT 0 CHECK (qty >= 0), PRIMARY KEY (pocket, item_id));",
		"CREATE TABLE pokedex_entry (dex INTEGER PRIMARY KEY CHECK (dex >= 1 AND dex <= 905), seen INTEGER NOT NULL DEFAULT 0, caught INTEGER NOT NULL DEFAULT 0, defeated_legendary INTEGER NOT NULL DEFAULT 0, first_caught_cell_x INTEGER, first_caught_cell_y INTEGER, first_caught_category TEXT NOT NULL DEFAULT '', first_caught_game_day INTEGER NOT NULL DEFAULT 0, search_level INTEGER NOT NULL DEFAULT 0);",
		"CREATE TABLE battle_settings (id INTEGER PRIMARY KEY CHECK (id = 1), difficulty TEXT NOT NULL DEFAULT 'standard', auto_run INTEGER NOT NULL DEFAULT 0, has_keystone INTEGER NOT NULL DEFAULT 0, field_effects_enabled INTEGER NOT NULL DEFAULT 1, starter_chosen INTEGER NOT NULL DEFAULT 0, starter_dex INTEGER NOT NULL DEFAULT 0, last_repel_item_id INTEGER NOT NULL DEFAULT 0, repel_steps_remaining INTEGER NOT NULL DEFAULT 0);",
		"CREATE TABLE cleared_street_pokemon (street_key TEXT PRIMARY KEY, area_id TEXT NOT NULL, cleared_game_day INTEGER NOT NULL DEFAULT 0);",
		"INSERT INTO meta (key, value) VALUES ('schema_version', '9');",
		"INSERT INTO world_clock (id, game_epoch_minutes, last_wall_sync) VALUES (1, 1440, 222222);",
		"INSERT INTO player_profile (id, trainer_name, sprite_index, pos_tile_x, pos_tile_y) VALUES (1, 'Walker', 1, 18, 22);",
		"INSERT INTO base_state (id, home_cell_x, home_cell_y) VALUES (1, NULL, NULL);",
		"INSERT INTO map_cell (cell_x, cell_y, reveal_state, first_revealed_at, cell_seed, zone, biome, region, haunt_stage) VALUES (5, 5, 2, 1100, 888, 'downtown', 'city', 'South Atlantic', 1);",
		"INSERT INTO area_reveal (area_key, kind, unlocked_at) VALUES ('osm:n9104', 'neighbourhood', 1100);",
		"INSERT INTO distort_list (place_id, unlocked_at, reason) VALUES ('city:washington-dc', 950, 'starter');",
		"INSERT INTO neighbourhood_state (area_id, place_id, state, opened_at, opened_by, entered_at, finished_at) VALUES ('hood:washington-dc:national-mall', 'city:washington-dc', 2, 1100, 'first_pick', 2100, NULL);",
		"INSERT INTO player_session (id, place_id, area_id, tile_x, tile_y, facing, interior_id, interior_floor, interior_x, interior_y, return_area_id, return_x, return_y, route_origin_area_id, active_route_id, route_time_accum_milli, route_time_charged_min) VALUES (1, 'city:washington-dc', 'hood:washington-dc:national-mall', 31, 41, 'E', '', 0, 0, 0, '', 0, 0, '', '', 0, 0);",
		"INSERT INTO collected_item (item_key, area_id, kind, item_name, collected_at) VALUES ('ball:dc:9', 'hood:washington-dc:national-mall', 'ball', 'item_17', 5100);",
		"INSERT INTO opened_gate (interior_id, gate_id, opened_at) VALUES ('dc:washington-monument', 'gate_monument_lift', 6100);",
		"INSERT INTO pokemon_instance (uid, dex, nickname, level, exp, current_hp) VALUES ('uid_v9_1', 607, 'Ember', 18, 2400, 44);",
		"INSERT INTO party_slot (slot, pokemon_uid) VALUES (0, 'uid_v9_1');",
		"INSERT INTO inventory_item (pocket, item_id, qty) VALUES (3, 4, 12);",
		"INSERT INTO battle_settings (id, difficulty, auto_run, has_keystone, field_effects_enabled, starter_chosen, starter_dex, last_repel_item_id, repel_steps_remaining) VALUES (1, 'standard', 1, 0, 1, 1, 607, 79, 80);",
		"INSERT INTO pokedex_entry (dex, seen, caught, defeated_legendary, first_caught_cell_x, first_caught_cell_y, first_caught_category, first_caught_game_day, search_level) VALUES (607, 1, 1, 0, 1, 2, 'cemetery', 2, 7);",
		"INSERT INTO cleared_street_pokemon (street_key, area_id, cleared_game_day) VALUES ('hood:washington-dc:national-mall@14,27', 'hood:washington-dc:national-mall', 2);",
	]
	for s in stmts:
		if not raw.query(s):
			var em: String = str(raw.error_message)
			raw.close_db()
			return "v9 seed SQL failed: %s" % em
	raw.close_db()
	return ""

func _test_migration_v9_to_v10() -> String:
	DB.close()
	var serr: String = _seed_raw_v9_db(V9_TEST_DB_PATH)
	if serr != "":
		return serr
	DB.configure_paths(V9_TEST_DB_PATH, V9_TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return "assert_test_safe failed for v9 raw migration db"
	DB.init_db()
	if not DB.is_open():
		return "DB failed to open raw v9 db for v9->v10 migration"
	if DB.get_schema_version() != 10 or DB.CURRENT_SCHEMA_VERSION != 10:
		return "expected schema_version 10 after v9->v10 migration, got ver=%d const=%d" % [DB.get_schema_version(), DB.CURRENT_SCHEMA_VERSION]
	var tbls: Array = DB._rows("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%';")
	if tbls.size() != 31:
		return "expected 31 tables after v9->v10 migration, got %d" % tbls.size()
	var idx_rows: Array = DB._rows("SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_site_search_area' AND tbl_name = 'site_search_state';")
	if idx_rows.is_empty():
		return "idx_site_search_area index missing on site_search_state after v9->v10 migration"
	# Verify all 10 new tables: exact ordered columns, strictly INTEGER/TEXT (zero REAL, GI2), and 0 rows initially.
	for t_name in MIG10_EXPECTED_TABLES.keys():
		var exp_cols: Array = MIG10_EXPECTED_TABLES[t_name]
		var cols: Array = DB._rows("PRAGMA table_info(" + str(t_name) + ");")
		if cols.size() != exp_cols.size():
			return "%s table missing or wrong column count after v9->v10 migration (got %d, exp %d)" % [str(t_name), cols.size(), exp_cols.size()]
		var got_names: Array = []
		for col in cols:
			var cname: String = str((col as Dictionary).get("name", ""))
			var ctype: String = str((col as Dictionary).get("type", "")).to_upper()
			if ctype.contains("REAL"):
				return "Golden Invariant 2 violated — REAL column in %s: %s" % [str(t_name), str(col)]
			if ctype != "INTEGER" and ctype != "TEXT":
				return "%s.%s expected INTEGER or TEXT, got %s" % [str(t_name), cname, ctype]
			got_names.append(cname)
		if got_names != exp_cols:
			return "%s columns mismatch: got=%s exp=%s" % [str(t_name), str(got_names), str(exp_cols)]
		var cnt_r: Array = DB._rows("SELECT COUNT(*) AS c FROM " + str(t_name) + ";")
		if cnt_r.is_empty() or int(cnt_r[0].get("c", -1)) != 0:
			return "%s must start empty (0 rows) after v9->v10 migration" % str(t_name)
	var ic: Array = DB._rows("PRAGMA integrity_check;")
	if ic.is_empty() or str((ic[0] as Dictionary).get("integrity_check", "")) != "ok":
		return "PRAGMA integrity_check failed after v9->v10 migration: %s" % str(ic)
	for t in tbls:
		var tn: String = str((t as Dictionary).get("name", ""))
		for col in DB._rows("PRAGMA table_info(" + tn + ");"):
			if str((col as Dictionary).get("type", "")).to_upper().contains("REAL"):
				var cn: String = str((col as Dictionary).get("name", ""))
				var cr: Array = DB._rows("SELECT COUNT(*) AS c FROM " + tn + " WHERE " + cn + " IS NOT NULL;")
				if not cr.is_empty() and int(cr[0].get("c", 0)) != 0:
					return "non-NULL REAL value in %s.%s" % [tn, cn]
	# Verify pre-existing v9 rows intact.
	var wc := DB.get_world_clock()
	var mc := DB.get_map_cell(5, 5)
	var ps := DB.get_player_session()
	var px := DB.get_pokedex_entry(607)
	if int(wc.get("game_epoch_minutes", 0)) != 1440 or int(mc.get("cell_seed", 0)) != 888 or str(ps.get("facing", "")) != "E" or int(DB.get_inventory_qty(4, 3)) != 12 or DB.get_party_uids() != ["uid_v9_1"] or int(px.get("search_level", -1)) != 7 or not DB.is_street_pokemon_cleared("hood:washington-dc:national-mall@14,27"):
		return "pre-existing v9 rows altered during v9->v10 migration"
	# Verify idempotent double-open on v10 save.
	DB.close()
	DB.init_db()
	DB._run_migrations(DB.MIGRATIONS)
	if DB.get_schema_version() != 10 or DB._rows("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%';").size() != 31:
		return "v9->v10 double-open not idempotent"
	# Verify all Migration 10 CRUD helper methods exist.
	var mig10_methods: Array[String] = [
		"get_site_search_state", "get_site_search_states_in_area", "upsert_site_search_state", "clear_site_search_state",
		"is_interior_cleared", "get_cleared_interior", "get_cleared_interiors_for_place", "mark_interior_cleared", "clear_cleared_interior",
		"get_quest_state", "get_all_quest_states", "upsert_quest_state", "clear_quest_state",
		"has_journal_log", "get_journal_log", "get_journal_logs", "add_journal_log", "clear_journal_log",
		"has_key_item_flag", "get_key_item_flag", "get_key_item_flag_value", "get_all_key_item_flags", "set_key_item_flag", "clear_key_item_flag",
		"record_place_familiarity_day", "get_place_familiarity_days", "get_place_familiarity_day_list", "clear_place_familiarity",
		"get_bag_cache", "save_bag_cache", "clear_bag_cache",
		"get_garden_plot", "get_all_garden_plots", "upsert_garden_plot", "clear_garden_plot",
		"has_waypost_bed_rested", "record_waypost_bed_rest", "get_waypost_bed_rest_days", "clear_waypost_bed_rest",
		"get_trip_progress", "set_trip_progress", "increment_trip_main_quests", "clear_trip_progress",
	]
	for mname in mig10_methods:
		if not DB.has_method(mname):
			return "DB missing Migration 10 helper method %s" % mname
	# 1. site_search_state CRUD + clamps + SQLi.
	if not (DB.call("get_site_search_state", "hood:washington-dc:national-mall:10,20") as Dictionary).is_empty():
		return "site_search_state absent key not empty"
	if bool(DB.call("upsert_site_search_state", "", "hood:dc:a", "medical", 1, 1, 2)):
		return "site_search_state accepted empty site_key"
	if not bool(DB.call("upsert_site_search_state", "hood:washington-dc:national-mall:10,20", "hood:washington-dc:national-mall", "Medical", 9, -2, -5)):
		return "upsert_site_search_state clamp insert failed"
	var ss1: Dictionary = DB.call("get_site_search_state", "hood:washington-dc:national-mall:10,20")
	if str(ss1.get("category", "")) != "medical" or int(ss1.get("state", -1)) != 3 or int(ss1.get("search_count", -1)) != 0 or int(ss1.get("last_search_day", -1)) != 0:
		return "site_search_state clamp mismatch: %s" % str(ss1)
	DB.call("upsert_site_search_state", "hood:washington-dc:national-mall:10,20", "hood:washington-dc:national-mall", "medical", 2, 2, 4)
	DB.call("upsert_site_search_state", "hood:washington-dc:national-mall:05,12", "hood:washington-dc:national-mall", "hardware", 1, 1, 3)
	var ss_area: Array = DB.call("get_site_search_states_in_area", "hood:washington-dc:national-mall")
	if ss_area.size() != 2 or str((ss_area[0] as Dictionary).get("site_key", "")) != "hood:washington-dc:national-mall:05,12":
		return "get_site_search_states_in_area sort/count mismatch: %s" % str(ss_area)
	var sqli_s: String = "x'); DROP TABLE quest_state;--"
	if not bool(DB.call("upsert_site_search_state", sqli_s, "hood:dc:inj", "ruin", 1, 1, 1)) or (DB.call("get_site_search_state", sqli_s) as Dictionary).is_empty():
		return "site_search_state SQLi literal round-trip failed"
	if DB._rows("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'quest_state';").is_empty():
		return "site_search_state SQLi dropped quest_state"
	if not bool(DB.call("clear_site_search_state", sqli_s)) or not (DB.call("get_site_search_state", sqli_s) as Dictionary).is_empty():
		return "clear_site_search_state failed"
	# 2. cleared_interior CRUD + INSERT OR IGNORE earliest preservation.
	if bool(DB.call("is_interior_cleared", "dc:washington-monument")):
		return "cleared_interior absent reported cleared"
	if not bool(DB.call("mark_interior_cleared", "dc:washington-monument", "city:washington-dc", 3, 119)):
		return "mark_interior_cleared failed"
	DB.call("mark_interior_cleared", "dc:washington-monument", "city:washington-dc", 9, 999)
	var ci_row: Dictionary = DB.call("get_cleared_interior", "dc:washington-monument")
	if not bool(DB.call("is_interior_cleared", "dc:washington-monument")) or int(ci_row.get("cleared_game_day", -1)) != 3 or int(ci_row.get("capstone_stamp_id", -1)) != 119:
		return "cleared_interior earliest preservation mismatch: %s" % str(ci_row)
	DB.call("mark_interior_cleared", "dc:air-and-space", "city:washington-dc", 4, 122)
	var ci_list: Array = DB.call("get_cleared_interiors_for_place", "city:washington-dc")
	if ci_list.size() != 2 or str((ci_list[0] as Dictionary).get("interior_id", "")) != "dc:air-and-space":
		return "get_cleared_interiors_for_place mismatch: %s" % str(ci_list)
	if not bool(DB.call("clear_cleared_interior", "dc:air-and-space")) or bool(DB.call("is_interior_cleared", "dc:air-and-space")):
		return "clear_cleared_interior failed"
	# 3. quest_state CRUD + status validation + filter.
	if bool(DB.call("upsert_quest_state", "dc_main_national_mall", "bogus", 0, "{}", 1, 0)):
		return "quest_state accepted invalid status"
	if not bool(DB.call("upsert_quest_state", "dc_main_national_mall", "active", 2, "", 3, 0)):
		return "upsert_quest_state failed"
	var qs1: Dictionary = DB.call("get_quest_state", "dc_main_national_mall")
	if str(qs1.get("status", "")) != "active" or int(qs1.get("step_index", -1)) != 2 or str(qs1.get("progress_json", "")) != "{}":
		return "quest_state read mismatch: %s" % str(qs1)
	DB.call("upsert_quest_state", "dc_main_national_mall", "completed", 4, "{\"done\":1}", 3, 5)
	DB.call("upsert_quest_state", "dc_main_tidal_basin", "available", 0, "{}", 0, 0)
	if (DB.call("get_all_quest_states", "completed") as Array).size() != 1 or (DB.call("get_all_quest_states") as Array).size() != 2:
		return "get_all_quest_states filter mismatch"
	if not bool(DB.call("clear_quest_state", "dc_main_tidal_basin")) or not (DB.call("get_quest_state", "dc_main_tidal_basin") as Dictionary).is_empty():
		return "clear_quest_state failed"
	# 4. journal_log CRUD + kind validation + INSERT OR IGNORE + filters.
	if bool(DB.call("add_journal_log", "bad_entry", "unknown", "city:washington-dc", 1)):
		return "journal_log accepted invalid kind"
	if not bool(DB.call("add_journal_log", "calder_the_untended", "calder_log", "city:washington-dc", 5)):
		return "add_journal_log calder_log failed"
	DB.call("add_journal_log", "calder_the_untended", "calder_log", "city:washington-dc", 99)
	DB.call("add_journal_log", "dc_postcard_01", "postcard", "city:washington-dc", 2)
	var jl1: Dictionary = DB.call("get_journal_log", "calder_the_untended")
	if not bool(DB.call("has_journal_log", "calder_the_untended")) or int(jl1.get("collected_game_day", -1)) != 5:
		return "journal_log earliest day preservation mismatch: %s" % str(jl1)
	if (DB.call("get_journal_logs", "postcard", "city:washington-dc") as Array).size() != 1 or (DB.call("get_journal_logs") as Array).size() != 2:
		return "get_journal_logs filter mismatch"
	if not bool(DB.call("clear_journal_log", "dc_postcard_01")) or bool(DB.call("has_journal_log", "dc_postcard_01")):
		return "clear_journal_log failed"
	# 5. key_item_flag CRUD + acquired_game_day preservation.
	if bool(DB.call("has_key_item_flag", "field_kit")) or int(DB.call("get_key_item_flag_value", "field_kit", -1)) != -1:
		return "key_item_flag absent guard failed"
	if not bool(DB.call("set_key_item_flag", "field_kit", 1, 4)):
		return "set_key_item_flag failed"
	DB.call("set_key_item_flag", "field_kit", 2, 12)
	var kf1: Dictionary = DB.call("get_key_item_flag", "field_kit")
	if not bool(DB.call("has_key_item_flag", "field_kit")) or int(kf1.get("value_int", 0)) != 2 or int(kf1.get("acquired_game_day", 0)) != 4:
		return "key_item_flag update/day preservation mismatch: %s" % str(kf1)
	DB.call("set_key_item_flag", "temp_zero", 0, 1)
	if bool(DB.call("has_key_item_flag", "temp_zero")):
		return "key_item_flag value_int=0 reported truthy"
	if not bool(DB.call("clear_key_item_flag", "temp_zero")) or not (DB.call("get_key_item_flag", "temp_zero") as Dictionary).is_empty():
		return "clear_key_item_flag failed"
	# 6. place_familiarity CRUD + distinct days.
	if bool(DB.call("record_place_familiarity_day", "city:washington-dc", -1)):
		return "place_familiarity accepted negative game_day"
	DB.call("record_place_familiarity_day", "city:washington-dc", 1)
	DB.call("record_place_familiarity_day", "city:washington-dc", 1)
	DB.call("record_place_familiarity_day", "city:washington-dc", 2)
	DB.call("record_place_familiarity_day", "city:washington-dc", 3)
	if int(DB.call("get_place_familiarity_days", "city:washington-dc")) != 3 or (DB.call("get_place_familiarity_day_list", "city:washington-dc") as Array) != [1, 2, 3]:
		return "place_familiarity distinct count/list mismatch"
	DB.call("record_place_familiarity_day", "city:tmp", 1)
	if not bool(DB.call("clear_place_familiarity", "city:tmp")) or int(DB.call("get_place_familiarity_days", "city:tmp")) != 0:
		return "clear_place_familiarity failed"
	# 7. bag_cache CRUD + singleton + MAX_ITEM_STACK (999) merge/clamp + indoor floor encoding.
	if not (DB.call("get_bag_cache") as Dictionary).is_empty():
		return "bag_cache initially non-empty"
	if bool(DB.call("save_bag_cache", {"place_id": "city:washington-dc", "area_id": "hood:dc:a", "items_json": "not-json"})):
		return "save_bag_cache accepted malformed items_json"
	if not bool(DB.call("save_bag_cache", {
		"place_id": "city:washington-dc",
		"area_id": "hood:washington-dc:georgetown",
		"interior_id": "dc:washington-monument|2F",
		"tile_x": 8,
		"tile_y": 5,
		"dropped_game_day": 4,
		"items": [
			{"item_id": 17, "pocket_id": 2, "qty": 600},
			{"item_id": 17, "pocket_id": 2, "qty": 500},
			{"item_id": 4, "pocket_id": 3, "qty": 3},
		],
	})):
		return "save_bag_cache failed"
	var bc1: Dictionary = DB.call("get_bag_cache")
	var expected_bc_json: String = "[{\"item_id\":4,\"pocket_id\":3,\"qty\":3},{\"item_id\":17,\"pocket_id\":2,\"qty\":999}]"
	if int(bc1.get("id", 0)) != 1 or str(bc1.get("interior_id", "")) != "dc:washington-monument|2F" or int(bc1.get("dropped_game_day", -1)) != 4 or str(bc1.get("items_json", "")) != expected_bc_json:
		return "bag_cache read/999-clamp mismatch: %s" % str(bc1)
	# 8. garden_plot CRUD + 0..9 bounds.
	if bool(DB.call("upsert_garden_plot", -1, 158, 1, 3, 0, 0)) or bool(DB.call("upsert_garden_plot", 10, 158, 1, 3, 0, 0)):
		return "garden_plot accepted out-of-range plot_index"
	if not bool(DB.call("upsert_garden_plot", 0, 158, 2, 3, 1, 2)) or not bool(DB.call("upsert_garden_plot", 9, 132, 3, 2, 0, 0)):
		return "upsert_garden_plot valid 0..9 failed"
	var gp0: Dictionary = DB.call("get_garden_plot", 0)
	if int(gp0.get("berry_item_id", 0)) != 158 or int(gp0.get("water_count", -1)) != 1 or (DB.call("get_all_garden_plots") as Array).size() != 2:
		return "garden_plot read mismatch: %s" % str(gp0)
	if not bool(DB.call("clear_garden_plot", 9)) or not (DB.call("get_garden_plot", 9) as Dictionary).is_empty():
		return "clear_garden_plot failed"
	# 9. waypost_bed_rest CRUD + single-day & all-days clear.
	if bool(DB.call("record_waypost_bed_rest", "city:washington-dc", -1)):
		return "waypost_bed_rest accepted negative game_day"
	DB.call("record_waypost_bed_rest", "city:washington-dc", 4)
	DB.call("record_waypost_bed_rest", "city:washington-dc", 4)
	DB.call("record_waypost_bed_rest", "city:washington-dc", 6)
	if not bool(DB.call("has_waypost_bed_rested", "city:washington-dc", 4)) or (DB.call("get_waypost_bed_rest_days", "city:washington-dc") as Array) != [4, 6]:
		return "waypost_bed_rest read/idempotency mismatch"
	if not bool(DB.call("clear_waypost_bed_rest", "city:washington-dc", 6)) or (DB.call("get_waypost_bed_rest_days", "city:washington-dc") as Array) != [4]:
		return "clear_waypost_bed_rest single-day failed"
	# 10. trip_progress CRUD + increment + clear.
	if not (DB.call("get_trip_progress") as Dictionary).is_empty():
		return "trip_progress initially non-empty"
	if int(DB.call("increment_trip_main_quests", 4)) != 1 or int(DB.call("increment_trip_main_quests", 5)) != 2:
		return "increment_trip_main_quests sequence mismatch"
	var tp1: Dictionary = DB.call("get_trip_progress")
	if int(tp1.get("main_quests_this_trip", 0)) != 2 or int(tp1.get("trip_start_game_day", 0)) != 4:
		return "trip_progress start_day preservation mismatch: %s" % str(tp1)
	# Verify CHECK (id = 1) singletons reject id != 1.
	if DB._db.query_with_bindings("INSERT INTO bag_cache (id, place_id, area_id, interior_id, tile_x, tile_y, dropped_game_day, items_json) VALUES (?, ?, ?, ?, ?, ?, ?, ?);", [2, "city:washington-dc", "hood:dc:a", "", 0, 0, 1, "[]"]):
		return "bag_cache CHECK (id = 1) failed to reject id = 2"
	if DB._db.query_with_bindings("INSERT INTO trip_progress (id, main_quests_this_trip, trip_start_game_day) VALUES (?, ?, ?);", [2, 1, 1]):
		return "trip_progress CHECK (id = 1) failed to reject id = 2"
	# Close -> closed-DB guards -> reopen persistence across all 10 tables -> clear singletons.
	DB.close()
	if not (DB.call("get_site_search_state", "hood:washington-dc:national-mall:10,20") as Dictionary).is_empty() or bool(DB.call("is_interior_cleared", "dc:washington-monument")) or not (DB.call("get_quest_state", "dc_main_national_mall") as Dictionary).is_empty() or bool(DB.call("has_journal_log", "calder_the_untended")) or bool(DB.call("has_key_item_flag", "field_kit")) or int(DB.call("get_place_familiarity_days", "city:washington-dc")) != 0 or not (DB.call("get_bag_cache") as Dictionary).is_empty() or not (DB.call("get_garden_plot", 0) as Dictionary).is_empty() or bool(DB.call("has_waypost_bed_rested", "city:washington-dc", 4)) or int(DB.call("increment_trip_main_quests", 1)) != -1:
		return "Migration 10 helpers did not guard closed DB safely"
	DB.init_db()
	if int((DB.call("get_site_search_state", "hood:washington-dc:national-mall:10,20") as Dictionary).get("state", -1)) != 2 or not bool(DB.call("is_interior_cleared", "dc:washington-monument")) or str((DB.call("get_quest_state", "dc_main_national_mall") as Dictionary).get("status", "")) != "completed" or not bool(DB.call("has_journal_log", "calder_the_untended")) or int(DB.call("get_key_item_flag_value", "field_kit", 0)) != 2 or int(DB.call("get_place_familiarity_days", "city:washington-dc")) != 3 or str((DB.call("get_bag_cache") as Dictionary).get("items_json", "")) != expected_bc_json or int((DB.call("get_garden_plot", 0) as Dictionary).get("berry_item_id", 0)) != 158 or not bool(DB.call("has_waypost_bed_rested", "city:washington-dc", 4)) or int((DB.call("get_trip_progress") as Dictionary).get("main_quests_this_trip", 0)) != 2:
		return "Migration 10 close/reopen persistence check failed"
	if not bool(DB.call("clear_bag_cache")) or not (DB.call("get_bag_cache") as Dictionary).is_empty() or not bool(DB.call("clear_trip_progress")) or not (DB.call("get_trip_progress") as Dictionary).is_empty() or not bool(DB.call("clear_waypost_bed_rest", "city:washington-dc")) or not (DB.call("get_waypost_bed_rest_days", "city:washington-dc") as Array).is_empty():
		return "Migration 10 clear_bag_cache/clear_trip_progress/clear_waypost_bed_rest failed"
	DB.close()
	return ""

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		push_error("FAIL: DB.assert_test_safe failed; active path was not isolated")
		return false

	_cleanup_test_files()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	PlacesPack.set_active_pack_path(PlacesPack.FIXTURE_PACK_PATH)
	DB.init_db()

	if DB.get_schema_version() != 10:
		push_error("FAIL: Expected initial schema_version 10 on fresh DB, got %d" % DB.get_schema_version())
		_cleanup_test_files()
		return false

	# -------------------------------------------------------------
	# 1. Revert to schema version 2 and seed v2 fixture state:
	# - visit row inside Old Town (osm:n9104)
	# - corridor row inside Fixture Park (site:fixture-park)
	# - visit row outside both places
	# - meta('home_cell') = '1,5'
	# - sync_peer with body coordinates
	# - base_state with home_cell_x/y
	# - place_node with visit_count > 0 and last_real_visit_at
	# -------------------------------------------------------------
	DB.execute_query("UPDATE meta SET value = '2' WHERE key = 'schema_version';")
	DB.execute_query("DELETE FROM meta WHERE key = 'starter_place';")
	if DB.get_schema_version() != 2:
		push_error("FAIL: Expected schema_version 2 for v2 -> v3 migration test")
		_cleanup_test_files()
		return false

	var ot_ll := Grid.wm_to_latlon(Vector2(1152.0, 1152.0)) # Old Town cell (4, 4) -> osm:n9104
	var park_ll := Grid.wm_to_latlon(Vector2(2688.0, 1152.0)) # Fixture Park cell (10, 4) -> site:fixture-park
	var out_ll := Grid.wm_to_latlon(Vector2(5248.0, 5248.0)) # Outside cell (20, 20)

	DB.insert_visit_log({
		"seq": 1,
		"peer_id": "mig_peer",
		"place_id": null,
		"lat": ot_ll.x,
		"lon": ot_ll.y,
		"started_at": 1000,
		"dwell_seconds": 60,
		"kind": "visit"
	})
	DB.insert_visit_log({
		"seq": 2,
		"peer_id": "mig_peer",
		"place_id": null,
		"lat": park_ll.x,
		"lon": park_ll.y,
		"started_at": 2000,
		"dwell_seconds": 0,
		"kind": "corridor"
	})
	DB.insert_visit_log({
		"seq": 3,
		"peer_id": "mig_peer",
		"place_id": null,
		"lat": out_ll.x,
		"lon": out_ll.y,
		"started_at": 3000,
		"dwell_seconds": 120,
		"kind": "visit"
	})

	DB.set_db_meta("home_cell", "1,5")
	DB._q("INSERT INTO sync_peer (peer_id, last_applied_seq, last_body_lat, last_body_lon, last_body_ts) VALUES ('mig_peer', 3, ?, ?, 3000);", [ot_ll.x, ot_ll.y])
	DB._q("UPDATE base_state SET home_cell_x = 1, home_cell_y = 5 WHERE id = 1;")
	DB.upsert_place_node({
		"id": "poi_1",
		"name": "Old Bakery",
		"category": 1,
		"cell_x": 4,
		"cell_y": 4,
		"reveal_state": 1,
		"visit_count": 3,
		"last_real_visit_at": 1000
	})

	# Pre-migration v2 unlocks
	DB.insert_area_reveal("osm:n9104", "neighbourhood", 1000)
	DB.insert_area_reveal("site:fixture-park", "site", 2000)
	DB.insert_distort_entry("city:fixture-city", 900, "starter")
	DB.insert_distort_entry("site:fixture-park", 2000, "visited")

	var ar_before := DB.get_all_area_reveals()
	var dl_before := DB.get_all_distort_entries()

	# -------------------------------------------------------------
	# 2. Run migration v2 -> v3 -> v4 -> v5 -> v6
	# -------------------------------------------------------------
	DB._run_migrations(DB.MIGRATIONS)

	if DB.get_schema_version() != 10:
		push_error("FAIL: Expected schema_version 10 after migration, got %d" % DB.get_schema_version())
		_cleanup_test_files()
		return false

	# Verify starter_place is set and home_cell is gone
	if DB.get_db_meta("starter_place", "") != "city:fixture-city":
		push_error("FAIL: Expected starter_place = city:fixture-city after migration 3, got '%s'" % DB.get_db_meta("starter_place", ""))
		_cleanup_test_files()
		return false

	var hc_check := DB._rows("SELECT 1 FROM meta WHERE key = 'home_cell';")
	if not hc_check.is_empty():
		push_error("FAIL: home_cell meta row was not deleted by migration 3")
		_cleanup_test_files()
		return false

	# Verify base_state home_cell_x/y are NULL
	var bs := DB.get_base_state()
	if bs.get("home_cell_x") != null or bs.get("home_cell_y") != null:
		push_error("FAIL: base_state home_cell_x/y not NULL after migration 3: %s" % str(bs))
		_cleanup_test_files()
		return false

	# Verify place_node visit_count = 0 and last_real_visit_at = NULL
	var pn := DB.get_place_node("poi_1")
	if int(pn.get("visit_count", -1)) != 0 or pn.get("last_real_visit_at") != null:
		push_error("FAIL: place_node visit trace not cleared by migration 3: %s" % str(pn))
		_cleanup_test_files()
		return false

	# Verify zero non-NULL REAL values across all tables
	var tables := DB._rows("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%';")
	for t in tables:
		var t_name := str(t.get("name", ""))
		var cols := DB._rows("PRAGMA table_info(" + t_name + ");")
		for col in cols:
			var col_type := str(col.get("type", "")).to_upper()
			if col_type.contains("REAL"):
				var col_name := str(col.get("name", ""))
				var cnt_rows := DB._rows("SELECT count(*) as c FROM " + t_name + " WHERE " + col_name + " IS NOT NULL;")
				var c_val := int(cnt_rows[0].get("c", 0)) if not cnt_rows.is_empty() else 0
				if c_val != 0:
					push_error("FAIL: Non-NULL REAL value remains in %s.%s (%d rows)" % [t_name, col_name, c_val])
					_cleanup_test_files()
					return false

	var peer_after := DB.get_sync_peer("mig_peer")
	if peer_after.get("last_body_ts") != null:
		push_error("FAIL: sync_peer.last_body_ts not NULL after migration 3: %s" % str(peer_after))
		_cleanup_test_files()
		return false

	# Verify visit_log rows were preserved (3 rows) and inside-place rows converted to 'explore'
	var v_rows := DB._rows("SELECT seq, place_id, lat, lon, kind FROM visit_log ORDER BY seq ASC;")
	if v_rows.size() != 3:
		push_error("FAIL: Expected 3 visit_log rows after migration 3, got %d" % v_rows.size())
		_cleanup_test_files()
		return false
	if str(v_rows[0]["kind"]) != "explore" or str(v_rows[0]["place_id"]) != "osm:n9104":
		push_error("FAIL: Row 1 was not migrated to explore osm:n9104: %s" % str(v_rows[0]))
		_cleanup_test_files()
		return false
	if str(v_rows[1]["kind"]) != "explore" or str(v_rows[1]["place_id"]) != "site:fixture-park":
		push_error("FAIL: Row 2 was not migrated to explore site:fixture-park: %s" % str(v_rows[1]))
		_cleanup_test_files()
		return false

	# Verify unlocks are identical before and after migration + RevealEngine.apply
	DB.execute_query("DELETE FROM area_reveal;")
	DB.execute_query("DELETE FROM distort_list;")
	var rev_res := RevealEngine.apply(DB)
	if not rev_res.get("ok", false):
		push_error("FAIL: RevealEngine.apply after migration 3 failed: %s" % str(rev_res))
		_cleanup_test_files()
		return false

	var ar_after := DB.get_all_area_reveals()
	var dl_after := DB.get_all_distort_entries()
	if ar_before.size() != ar_after.size() or dl_before.size() != dl_after.size():
		push_error("FAIL: Unlocks changed across migration 3! before=(%s, %s), after=(%s, %s)" % [str(ar_before), str(dl_before), str(ar_after), str(dl_after)])
		_cleanup_test_files()
		return false
	for i in range(ar_before.size()):
		if str(ar_before[i]["area_key"]) != str(ar_after[i]["area_key"]) or str(ar_before[i]["kind"]) != str(ar_after[i]["kind"]):
			push_error("FAIL: area_reveal mismatch at index %d: %s vs %s" % [i, str(ar_before[i]), str(ar_after[i])])
			_cleanup_test_files()
			return false
	for i in range(dl_before.size()):
		if str(dl_before[i]["place_id"]) != str(dl_after[i]["place_id"]) or str(dl_before[i]["reason"]) != str(dl_after[i]["reason"]):
			push_error("FAIL: distort_list mismatch at index %d: %s vs %s" % [i, str(dl_before[i]), str(dl_after[i])])
			_cleanup_test_files()
			return false

	# -------------------------------------------------------------
	# 2b. Explicit v4 -> v5 migration check (Item 50 / plan §7.1 & §9):
	# Drop neighbourhood_state, set schema_version = '4', seed map_cell + area_reveal + distort_list,
	# run migrations -> version 5, neighbourhood_state exists, every earlier row intact.
	# -------------------------------------------------------------
	DB.execute_query("DROP TABLE IF EXISTS neighbourhood_state;")
	DB.execute_query("UPDATE meta SET value = '4' WHERE key = 'schema_version';")
	DB.upsert_map_cell(4, 4, 2, 777)
	DB.upsert_map_cell_metadata(4, 4, "downtown", "city", "South Atlantic", 0)
	var v4_ar := DB.get_all_area_reveals()
	var v4_dl := DB.get_all_distort_entries()
	var v4_mc := DB.get_map_cell(4, 4)

	DB._run_migrations(DB.MIGRATIONS)
	if DB.get_schema_version() != 10:
		push_error("FAIL: Expected schema_version 10 after v4 -> v5 -> v6 -> v7 -> v8 -> v9 -> v10 migration, got %d" % DB.get_schema_version())
		_cleanup_test_files()
		return false
	var v5_tbl := DB._rows("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'neighbourhood_state';")
	if v5_tbl.is_empty():
		push_error("FAIL: neighbourhood_state table missing after v4 -> v5 -> v6 migration")
		_cleanup_test_files()
		return false
	if DB.get_all_area_reveals() != v4_ar or DB.get_all_distort_entries() != v4_dl or DB.get_map_cell(4, 4) != v4_mc:
		push_error("FAIL: Earlier rows altered during v4 -> v5 -> v6 migration")
		_cleanup_test_files()
		return false

	# Verify upsert_neighbourhood_state monotonic & timestamp invariants (§7.1)
	if not DB.upsert_neighbourhood_state("hood:fixture-city:north-end", "city:fixture-city", 1, "first_pick", 1000):
		push_error("FAIL: initial upsert_neighbourhood_state failed")
		_cleanup_test_files()
		return false
	var ns1 := DB.get_neighbourhood_state("hood:fixture-city:north-end")
	if int(ns1.get("state", 0)) != 1 or int(ns1.get("opened_at", 0)) != 1000 or str(ns1.get("opened_by", "")) != "first_pick" or ns1.get("entered_at") != null or ns1.get("finished_at") != null:
		push_error("FAIL: ns1 mismatch: %s" % str(ns1))
		_cleanup_test_files()
		return false
	# Entering sets entered_at once and preserves opened_at / opened_by
	DB.upsert_neighbourhood_state("hood:fixture-city:north-end", "city:fixture-city", 2, "pick", 2500)
	DB.upsert_neighbourhood_state("hood:fixture-city:north-end", "city:fixture-city", 2, "pick", 2900)
	var ns2 := DB.get_neighbourhood_state("hood:fixture-city:north-end")
	if int(ns2.get("state", 0)) != 2 or int(ns2.get("opened_at", 0)) != 1000 or str(ns2.get("opened_by", "")) != "first_pick" or int(ns2.get("entered_at", 0)) != 2500 or ns2.get("finished_at") != null:
		push_error("FAIL: ns2 mismatch: %s" % str(ns2))
		_cleanup_test_files()
		return false
	# Finishing sets finished_at once, and lowering state to 1 is a no-op on state
	DB.upsert_neighbourhood_state("hood:fixture-city:north-end", "city:fixture-city", 3, "finale", 4000)
	DB.upsert_neighbourhood_state("hood:fixture-city:north-end", "city:fixture-city", 1, "demo", 9999)
	var ns3 := DB.get_neighbourhood_state("hood:fixture-city:north-end")
	if int(ns3.get("state", 0)) != 3 or int(ns3.get("opened_at", 0)) != 1000 or str(ns3.get("opened_by", "")) != "first_pick" or int(ns3.get("entered_at", 0)) != 2500 or int(ns3.get("finished_at", 0)) != 4000:
		push_error("FAIL: ns3 monotonic/timestamp check failed: %s" % str(ns3))
		_cleanup_test_files()
		return false

	# -------------------------------------------------------------
	# 2c. Explicit v5 -> v6 migration check (Item 67 / travel plan §(l)):
	# Test both fresh v5 save (world_clock 0/0 -> 480) and active v5 save (1234 stays 1234),
	# player_session singleton row, collected_item table, zero REAL columns, and CRUD helpers.
	# -------------------------------------------------------------
	DB.execute_query("DROP TABLE IF EXISTS player_session;")
	DB.execute_query("DROP TABLE IF EXISTS collected_item;")
	DB.execute_query("UPDATE world_clock SET game_epoch_minutes = 0, last_wall_sync = 0 WHERE id = 1;")
	DB.execute_query("UPDATE meta SET value = '5' WHERE key = 'schema_version';")
	DB._run_migrations(DB.MIGRATIONS)
	if DB.get_schema_version() != 10:
		push_error("FAIL: Expected schema_version 10 after v5 -> v6 -> v7 -> v8 -> v9 -> v10 fresh migration, got %d" % DB.get_schema_version())
		_cleanup_test_files()
		return false
	var wc_fresh := DB.get_world_clock()
	if int(wc_fresh.get("game_epoch_minutes", -1)) != 480:
		push_error("FAIL: Expected fresh v5->v6 world_clock to initialize to 480 (08:00), got %s" % str(wc_fresh))
		_cleanup_test_files()
		return false

	# Existing non-zero v5 clock must NOT be overwritten by Migration 6
	DB.execute_query("DROP TABLE IF EXISTS player_session;")
	DB.execute_query("DROP TABLE IF EXISTS collected_item;")
	DB.execute_query("UPDATE world_clock SET game_epoch_minutes = 1234, last_wall_sync = 55555 WHERE id = 1;")
	DB.execute_query("UPDATE meta SET value = '5' WHERE key = 'schema_version';")
	DB._run_migrations(DB.MIGRATIONS)
	var wc_existing := DB.get_world_clock()
	if int(wc_existing.get("game_epoch_minutes", -1)) != 1234 or int(wc_existing.get("last_wall_sync", -1)) != 55555:
		push_error("FAIL: Migration 6 overwrote existing world_clock: %s" % str(wc_existing))
		_cleanup_test_files()
		return false

	# Verify player_session & collected_item have ZERO REAL columns (Golden Invariant 2)
	for new_tbl in ["player_session", "collected_item"]:
		var cols6 := DB._rows("PRAGMA table_info(" + new_tbl + ");")
		if cols6.is_empty():
			push_error("FAIL: Table %s missing after v5 -> v6 migration" % new_tbl)
			_cleanup_test_files()
			return false
		for col in cols6:
			if str(col.get("type", "")).to_upper().contains("REAL"):
				push_error("FAIL: Golden Invariant 2 violated — REAL column in %s: %s" % [new_tbl, str(col)])
				_cleanup_test_files()
				return false

	# Verify player_session singleton exists and round-trips cleanly
	var ps_init := DB.get_player_session()
	if int(ps_init.get("id", 0)) != 1 or str(ps_init.get("facing", "")) != "S" or str(ps_init.get("place_id", "x")) != "":
		push_error("FAIL: Initial player_session mismatch: %s" % str(ps_init))
		_cleanup_test_files()
		return false
	if not DB.save_player_session({
		"place_id": "city:washington-dc",
		"area_id": "hood:washington-dc:georgetown",
		"tile_x": 55,
		"tile_y": 62,
		"facing": "W",
		"interior_id": "dc:georgetown-ruins",
		"interior_floor": 1,
		"interior_x": 7,
		"interior_y": 9,
		"return_area_id": "hood:washington-dc:georgetown",
		"return_x": 55,
		"return_y": 63,
		"route_origin_area_id": "hood:washington-dc:dupont-circle",
		"active_route_id": "route:washington-dc:q-street",
		"route_time_accum_milli": 430,
		"route_time_charged_min": 2,
	}):
		push_error("FAIL: save_player_session failed")
		_cleanup_test_files()
		return false
	var ps_saved := DB.get_player_session()
	if str(ps_saved.get("area_id", "")) != "hood:washington-dc:georgetown" or int(ps_saved.get("tile_x", -1)) != 55 or int(ps_saved.get("route_time_accum_milli", -1)) != 430 or int(ps_saved.get("interior_floor", -1)) != 1:
		push_error("FAIL: saved player_session mismatch: %s" % str(ps_saved))
		_cleanup_test_files()
		return false
	if not DB.clear_player_session_place():
		push_error("FAIL: clear_player_session_place failed")
		_cleanup_test_files()
		return false
	var ps_cleared := DB.get_player_session()
	if str(ps_cleared.get("place_id", "x")) != "" or str(ps_cleared.get("interior_id", "x")) != "" or int(ps_cleared.get("route_time_accum_milli", -1)) != 0:
		push_error("FAIL: cleared player_session mismatch: %s" % str(ps_cleared))
		_cleanup_test_files()
		return false

	# Verify collected_item CRUD
	if DB.is_item_collected("ball:camp:washington-dc:10:12"):
		push_error("FAIL: Uncollected item reported as collected")
		_cleanup_test_files()
		return false
	if not DB.mark_item_collected("ball:camp:washington-dc:10:12", "camp:washington-dc", "ball", "Potion", 123456):
		push_error("FAIL: mark_item_collected failed")
		_cleanup_test_files()
		return false
	if not DB.is_item_collected("ball:camp:washington-dc:10:12"):
		push_error("FAIL: Collected item not found")
		_cleanup_test_files()
		return false
	var area_items := DB.get_collected_items_in_area("camp:washington-dc")
	if area_items.size() != 1 or str(area_items[0].get("item_name", "")) != "Potion":
		push_error("FAIL: get_collected_items_in_area mismatch: %s" % str(area_items))
		_cleanup_test_files()
		return false

	# Verify player_profile.sprite_index CRUD
	if DB.get_player_sprite_index() != 0:
		push_error("FAIL: Expected default player sprite_index 0")
		_cleanup_test_files()
		return false
	if not DB.set_player_sprite_index(1) or DB.get_player_sprite_index() != 1:
		push_error("FAIL: Failed to persist player sprite_index 1")
		_cleanup_test_files()
		return false
	DB.set_player_sprite_index(0)

	# 2d. Explicit v6 -> v7 migration check (Item 80 / F99 opened_gate table)
	DB.execute_query("DROP TABLE IF EXISTS opened_gate;")
	DB.execute_query("UPDATE meta SET value = '6' WHERE key = 'schema_version';")
	DB._run_migrations(DB.MIGRATIONS)
	if DB.get_schema_version() != 10:
		push_error("FAIL: Expected schema_version 10 after v6 -> v7 -> v8 -> v9 -> v10 migration, got %d" % DB.get_schema_version())
		_cleanup_test_files()
		return false
	var og_cols := DB._rows("PRAGMA table_info(opened_gate);")
	if og_cols.is_empty():
		push_error("FAIL: opened_gate table missing after v6 -> v7 migration")
		_cleanup_test_files()
		return false
	for col in og_cols:
		if str(col.get("type", "")).to_upper().contains("REAL"):
			push_error("FAIL: Golden Invariant 2 violated — REAL column in opened_gate: %s" % str(col))
			_cleanup_test_files()
			return false
	if DB.is_gate_opened("dc:georgetown-ruins", "gate_canal_keystone"):
		push_error("FAIL: Fresh opened_gate table should start with every gate closed")
		_cleanup_test_files()
		return false
	if not DB.mark_gate_opened("dc:georgetown-ruins", "gate_canal_keystone", 222222):
		push_error("FAIL: mark_gate_opened failed")
		_cleanup_test_files()
		return false
	if not DB.is_gate_opened("dc:georgetown-ruins", "gate_canal_keystone"):
		push_error("FAIL: Opened gate not persisted in opened_gate")
		_cleanup_test_files()
		return false
	var og_rows := DB.get_opened_gates_in_interior("dc:georgetown-ruins")
	if og_rows.size() != 1 or str(og_rows[0].get("gate_id", "")) != "gate_canal_keystone":
		push_error("FAIL: get_opened_gates_in_interior mismatch: %s" % str(og_rows))
		_cleanup_test_files()
		return false

	# 2e. Explicit v8 -> v9 migration check (Item 133 / Decisions 96 & 97)
	var m9_err := _test_migration_v8_to_v9()
	if m9_err != "":
		push_error("FAIL: Migration 9 test failed: %s" % m9_err)
		_cleanup_test_files()
		return false
	# 2f. Explicit v9 -> v10 migration check (Item 161 / Decision 124)
	var m10_err := _test_migration_v9_to_v10()
	if m10_err != "":
		push_error("FAIL: Migration 10 test failed: %s" % m10_err)
		_cleanup_test_files()
		return false
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		push_error("FAIL: DB.assert_test_safe failed restoring TEST_DB_PATH")
		_cleanup_test_files()
		return false
	DB.init_db()

	# 3. Re-running migration v10 is a no-op (idempotent)
	DB._run_migrations(DB.MIGRATIONS)
	if DB.get_schema_version() != 10 or DB.get_neighbourhood_states("city:fixture-city").size() != 1:
		push_error("FAIL: Expected schema_version to remain 10 with rows intact on idempotent re-run")
		_cleanup_test_files()
		return false

	# 4. Failing migration statement rolls back and leaves version at 10
	var mig_fail = [
		{
			"version": 11,
			"statements": [
				"ALTER TABLE map_cell ADD COLUMN valid_col INTEGER;",
				"SYNTAX ERROR INVALID SQL STATEMENT;"
			]
		}
	]
	DB._run_migrations(mig_fail)
	DB.init_db()

	if DB.get_schema_version() != 10:
		push_error("FAIL: Expected schema_version to remain 10 after failed migration, got %d" % DB.get_schema_version())
		_cleanup_test_files()
		return false

	_cleanup_test_files()
	print("PASS: db_migration_test")
	return true
