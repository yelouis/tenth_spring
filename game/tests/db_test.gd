extends Node

# DB Test Suite for PC Engine (Real SQLite Engine)
# Verifies ClassDB SQLite existence, schema version 1, sqlite_master 9 tables,
# disk persistence across restart and independent connection, duplicate rejection with UNIQUE,
# upsert semantics (reveal_state MAX, unchanged first_revealed_at, visit_count increment, last_applied_seq MAX),
# SQL injection immunity with bound parameters (quotes, escapes, double float precision),
# transaction rollback persistence isolation, and execute_query failure on closed handle.

const TEST_DB_PATH: String = "user://test/tenth_spring_test.db"
const TEST_TMP_PATH: String = "user://test/tenth_spring_test.db.tmp"

func _cleanup_test_files() -> void:
	var to_clean = [
		TEST_DB_PATH,
		TEST_DB_PATH + "-wal",
		TEST_DB_PATH + "-shm",
		TEST_TMP_PATH,
		TEST_DB_PATH + ".jsonbak",
		TEST_DB_PATH + ".jsonbak.tmp",
		TEST_DB_PATH + ".jsonbak.1",
		TEST_DB_PATH + ".jsonbak.2"
	]
	for p in to_clean:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		push_error("FAIL: DB.assert_test_safe failed; active path was not isolated")
		return false

	_cleanup_test_files()
	DB.init_db()

	# 1. Verify ClassDB SQLite class exists and schema version
	if not ClassDB.class_exists("SQLite"):
		push_error("FAIL: ClassDB SQLite does not exist")
		_cleanup_test_files()
		return false

	var version = DB.get_schema_version()
	if version != 9:
		push_error("FAIL: Expected schema_version 9, got %d" % version)
		_cleanup_test_files()
		return false

	# 2. Verify sqlite_master lists exactly the twenty-one v9 tables
	var master_rows = DB._rows("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%';")
	var table_names = []
	for r in master_rows:
		table_names.append(r.get("name", ""))
	table_names.sort()
	var expected_tables = ["area_reveal", "base_state", "battle_settings", "cleared_street_pokemon", "collected_item", "distort_list", "inventory_item", "map_cell", "meta", "neighbourhood_state", "opened_gate", "osm_cache", "party_slot", "place_node", "player_profile", "player_session", "pokedex_entry", "pokemon_instance", "sync_peer", "visit_log", "world_clock"]
	expected_tables.sort()
	if table_names != expected_tables:
		push_error("FAIL: Tables in sqlite_master do not match expected 21 tables: " + str(table_names))
		_cleanup_test_files()
		return false

	# 2b. Verify v9 schema columns on cleared_street_pokemon & pokedex_entry (zero REAL cols)
	var csp_cols = DB._rows("PRAGMA table_info(cleared_street_pokemon);")
	if csp_cols.size() != 3:
		push_error("FAIL: cleared_street_pokemon expected 3 columns, got %d" % csp_cols.size())
		_cleanup_test_files()
		return false
	for col in csp_cols:
		if str((col as Dictionary).get("type", "")).to_upper().contains("REAL"):
			push_error("FAIL: Golden Invariant 2 violated — REAL column in cleared_street_pokemon: %s" % str(col))
			_cleanup_test_files()
			return false
	var px_cols = DB._rows("PRAGMA table_info(pokedex_entry);")
	var has_search_level := false
	for col in px_cols:
		if str((col as Dictionary).get("name", "")) == "search_level":
			has_search_level = true
		if str((col as Dictionary).get("type", "")).to_upper().contains("REAL"):
			push_error("FAIL: Golden Invariant 2 violated — REAL column in pokedex_entry: %s" % str(col))
			_cleanup_test_files()
			return false
	if px_cols.size() != 9 or not has_search_level:
		push_error("FAIL: pokedex_entry expected 9 columns including search_level, got %d (has_search_level=%s)" % [px_cols.size(), str(has_search_level)])
		_cleanup_test_files()
		return false

	# 2c. Verify tile-keyed make_street_key ("<area_id>@<x>,<y>", Decision 103) and round-trip
	var sk_mall := str(DB.call("make_street_key", "hood:washington-dc:national-mall", 14, 27))
	var sk_route := str(DB.call("make_street_key", "route:washington-dc:monument-grounds#1", 12, 8))
	if sk_mall != "hood:washington-dc:national-mall@14,27" or sk_route != "route:washington-dc:monument-grounds#1@12,8":
		push_error("FAIL: make_street_key tile format mismatch: mall=%s route=%s" % [sk_mall, sk_route])
		_cleanup_test_files()
		return false
	if str(DB.call("make_street_key", "", 14, 27)) != "" or str(DB.call("make_street_key", "hood:x", -1, 5)) != "" or str(DB.call("make_street_key", "hood:x", 5, -1)) != "":
		push_error("FAIL: make_street_key did not reject empty area or negative tile coord")
		_cleanup_test_files()
		return false
	var sk_mall_early := str(DB.call("make_street_key", "hood:washington-dc:national-mall", 11, 10))
	if not bool(DB.call("mark_street_pokemon_cleared", sk_mall, "hood:washington-dc:national-mall", 2)) or not bool(DB.call("mark_street_pokemon_cleared", sk_mall_early, "hood:washington-dc:national-mall", 4)):
		push_error("FAIL: mark_street_pokemon_cleared failed for tile keys")
		_cleanup_test_files()
		return false
	if not bool(DB.call("is_street_pokemon_cleared", sk_mall)) or (DB.call("get_cleared_street_pokemon_for_area", "hood:washington-dc:national-mall") as Array) != [sk_mall_early, sk_mall]:
		push_error("FAIL: cleared_street_pokemon tile-key lookup/sort mismatch")
		_cleanup_test_files()
		return false

	# 3. Disk persistence: write cell -> close -> init -> read; also check with independent SQLite instance
	DB.upsert_map_cell(5, 7, 1, 42)
	DB.close()
	DB.init_db()
	var cell = DB.get_map_cell(5, 7)
	if cell.get("reveal_state", 0) != 1 or cell.get("cell_seed", 0) != 42:
		push_error("FAIL: Map cell not preserved across restart")
		_cleanup_test_files()
		return false

	var db2 = ClassDB.instantiate("SQLite")
	db2.path = TEST_DB_PATH
	if not db2.open_db():
		push_error("FAIL: Could not open second independent SQLite instance on disk")
		_cleanup_test_files()
		return false
	db2.query_with_bindings("SELECT cell_x, cell_y, reveal_state, cell_seed FROM map_cell WHERE cell_x = ? AND cell_y = ?;", [5, 7])
	var db2_rows = db2.query_result
	db2.close_db()
	if db2_rows.is_empty() or db2_rows[0].get("reveal_state", 0) != 1:
		push_error("FAIL: Independent SQLite instance could not find row on disk")
		_cleanup_test_files()
		return false

	# 4. Engine rejects duplicate with UNIQUE constraint error
	var ok1 = DB._db.query_with_bindings("INSERT INTO visit_log (seq, peer_id, place_id, lat, lon, started_at, dwell_seconds, kind) VALUES (?, ?, ?, ?, ?, ?, ?, ?);", [10, "dup_peer", null, 0.0, 0.0, 100, 0, "visit"])
	if not ok1:
		push_error("FAIL: First raw visit_log insert failed")
		_cleanup_test_files()
		return false
	var ok2 = DB._db.query_with_bindings("INSERT INTO visit_log (seq, peer_id, place_id, lat, lon, started_at, dwell_seconds, kind) VALUES (?, ?, ?, ?, ?, ?, ?, ?);", [10, "dup_peer", null, 0.0, 0.0, 100, 0, "visit"])
	if ok2:
		push_error("FAIL: Second raw visit_log insert succeeded unexpectedly on duplicate PK")
		_cleanup_test_files()
		return false
	if not DB._db.error_message.to_upper().contains("UNIQUE"):
		push_error("FAIL: Expected error_message to contain UNIQUE, got: " + DB._db.error_message)
		_cleanup_test_files()
		return false

	# 5. Upsert semantics:
	# 5a. reveal 2 then 1 -> stays 2; first_revealed_at unchanged on second upsert
	DB.upsert_map_cell(20, 30, 2, 100)
	var cell_u1 = DB.get_map_cell(20, 30)
	var first_rev = cell_u1.get("first_revealed_at", 0)
	DB.upsert_map_cell(20, 30, 1, 100)
	var cell_u2 = DB.get_map_cell(20, 30)
	if cell_u2.get("reveal_state", 0) != 2:
		push_error("FAIL: Upsert downgrade! reveal_state did not stay 2")
		_cleanup_test_files()
		return false
	if cell_u2.get("first_revealed_at", 0) != first_rev:
		push_error("FAIL: first_revealed_at changed on second upsert")
		_cleanup_test_files()
		return false

	# 5b. place_node visit_count 1 -> 2
	DB.upsert_place_node({"id": "node_vc", "name": "Store", "visit_count": 1})
	var p1 = DB.get_place_node("node_vc")
	if p1.get("visit_count", 0) != 1:
		push_error("FAIL: Expected initial visit_count 1")
		_cleanup_test_files()
		return false
	DB.upsert_place_node({"id": "node_vc", "name": "Store", "visit_count": 1})
	var p2 = DB.get_place_node("node_vc")
	if p2.get("visit_count", 0) != 2:
		push_error("FAIL: Expected visit_count to add up to 2, got %d" % p2.get("visit_count", 0))
		_cleanup_test_files()
		return false

	# 5c. sync_peer last_applied_seq 5 then 3 -> stays 5
	DB.update_sync_peer("seq_peer", 5)
	var sp1 = DB.get_sync_peer("seq_peer")
	if sp1.get("last_applied_seq", 0) != 5:
		push_error("FAIL: Expected initial last_applied_seq 5")
		_cleanup_test_files()
		return false
	DB.update_sync_peer("seq_peer", 3)
	var sp2 = DB.get_sync_peer("seq_peer")
	if sp2.get("last_applied_seq", 0) != 5:
		push_error("FAIL: last_applied_seq went backwards from 5 to 3!")
		_cleanup_test_files()
		return false

	# 5d. insert_visit_log binds SQL NULL when lat/lon are omitted or null
	DB.insert_visit_log({"seq": 40, "peer_id": "null_peer", "place_id": "osm:n9104", "lat": null, "lon": null, "started_at": 100, "dwell_seconds": 0, "kind": "explore"})
	var rows_null = DB._rows("SELECT lat, lon FROM visit_log WHERE peer_id = 'null_peer' AND seq = 40;")
	if rows_null.is_empty() or rows_null[0].get("lat") != null or rows_null[0].get("lon") != null:
		push_error("FAIL: insert_visit_log did not bind SQL NULL for missing/null lat/lon: " + str(rows_null))
		_cleanup_test_files()
		return false

	# 6. SQL Injection immunity & precision
	var inj_kind = "visit'); DROP TABLE map_cell;--"
	DB.insert_visit_log({"seq": 50, "peer_id": "inj_peer", "place_id": null, "lat": 0.0, "lon": 0.0, "started_at": 100, "dwell_seconds": 0, "kind": inj_kind})
	var rows_inj = DB._rows("SELECT kind FROM visit_log WHERE peer_id = 'inj_peer' AND seq = 50;")
	if rows_inj.is_empty() or rows_inj[0].get("kind", "") != inj_kind:
		push_error("FAIL: Injection kind was not stored literally")
		_cleanup_test_files()
		return false
	var chk_mc = DB._rows("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'map_cell';")
	if chk_mc.is_empty():
		push_error("FAIL: SQL injection dropped table map_cell!")
		_cleanup_test_files()
		return false

	DB.upsert_place_node({"id": "obrien", "name": "O'Brien's Pub"})
	var ob = DB.get_place_node("obrien")
	if ob.get("name", "") != "O'Brien's Pub":
		push_error("FAIL: O'Brien's Pub name failed to round-trip")
		_cleanup_test_files()
		return false

	DB.insert_visit_log({"seq": 60, "peer_id": "float_peer", "lat": 37.123456789, "lon": -122.123456789, "started_at": 100, "dwell_seconds": 0, "kind": "visit"})
	var rows_flt = DB._rows("SELECT lat, lon FROM visit_log WHERE peer_id = 'float_peer' AND seq = 60;")
	if rows_flt.is_empty():
		push_error("FAIL: float visit_log row missing")
		_cleanup_test_files()
		return false
	var act_lat = float(rows_flt[0].get("lat", 0.0))
	if abs(act_lat - 37.123456789) > 1e-9:
		push_error("FAIL: lat truncation! Expected 37.123456789, got %f" % act_lat)
		_cleanup_test_files()
		return false

	# 7. Rollback: begin -> insert -> rollback -> close/init -> row absent
	DB.begin_transaction()
	DB.insert_visit_log({"seq": 99, "peer_id": "rb_peer", "lat": 0.0, "lon": 0.0, "started_at": 100, "dwell_seconds": 0, "kind": "visit"})
	DB.rollback_transaction()
	DB.close()
	DB.init_db()
	if DB.is_visit_logged("rb_peer", 99):
		push_error("FAIL: Rolled back visit_log row was persisted!")
		_cleanup_test_files()
		return false

	# 8. execute_query after close returns false
	DB.close()
	if DB.execute_query("SELECT 1;"):
		push_error("FAIL: execute_query succeeded after close()")
		_cleanup_test_files()
		return false

	_cleanup_test_files()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

	print("PASS: db_test")
	return true
