extends Node

# DB Autoload Singleton for Tenth Spring PC Engine
# Canonical persistence via vendored godot-sqlite v4.4 GDExtension.
# Uses WAL journal mode, synchronous FULL, bound parameters on all queries,
# and one-time legacy JSON import without runtime fallback.

const CURRENT_SCHEMA_VERSION: int = 10
const DEFAULT_DB_PATH: String = "user://tenth_spring.db"
const DEFAULT_DB_TMP_PATH: String = "user://tenth_spring.db.tmp"
const JSON_BAK_PATH: String = "user://tenth_spring.db.jsonbak"
const PC_BOX_COUNT: int = 18
const PC_BOX_SLOTS: int = 30
const MAX_ITEM_STACK: int = 999
const MAX_SEARCH_LEVEL: int = 999

const Grid := preload("res://world/grid.gd")
const PlacesPack := preload("res://world/places_pack.gd")
const PokemonInstanceRef := preload("res://creatures/pokemon.gd")

var DB_PATH: String = DEFAULT_DB_PATH
var DB_TMP_PATH: String = DEFAULT_DB_TMP_PATH

var _db: Object = null
var _in_transaction: bool = false
var last_error: String = ""
var _active_bak_path: String = ""
var neighbourhood_state_revision: int = 0

const MIGRATIONS: Array = [
	{
		"version": 2,
		"statements": [
			"CREATE TABLE IF NOT EXISTS area_reveal (area_key TEXT PRIMARY KEY, kind TEXT NOT NULL, unlocked_at INTEGER NOT NULL);",
			"CREATE TABLE IF NOT EXISTS distort_list (place_id TEXT PRIMARY KEY, unlocked_at INTEGER NOT NULL, reason TEXT NOT NULL);"
		]
	},
	{
		"version": 3,
		"statements": [],
		"custom": "_apply_migration_3"
	},
	{
		"version": 4,
		"statements": [],
		"custom": "_apply_migration_4"
	},
	{
		"version": 5,
		"statements": [
			"CREATE TABLE IF NOT EXISTS neighbourhood_state (area_id TEXT PRIMARY KEY, place_id TEXT NOT NULL, state INTEGER NOT NULL, opened_at INTEGER NOT NULL, opened_by TEXT NOT NULL, entered_at INTEGER, finished_at INTEGER);"
		]
	},
	{
		"version": 6,
		"statements": [
			"CREATE TABLE IF NOT EXISTS player_session (id INTEGER PRIMARY KEY CHECK (id = 1), place_id TEXT NOT NULL DEFAULT '', area_id TEXT NOT NULL DEFAULT '', tile_x INTEGER NOT NULL DEFAULT 0, tile_y INTEGER NOT NULL DEFAULT 0, facing TEXT NOT NULL DEFAULT 'S', interior_id TEXT NOT NULL DEFAULT '', interior_floor INTEGER NOT NULL DEFAULT 0, interior_x INTEGER NOT NULL DEFAULT 0, interior_y INTEGER NOT NULL DEFAULT 0, return_area_id TEXT NOT NULL DEFAULT '', return_x INTEGER NOT NULL DEFAULT 0, return_y INTEGER NOT NULL DEFAULT 0, route_origin_area_id TEXT NOT NULL DEFAULT '', active_route_id TEXT NOT NULL DEFAULT '', route_time_accum_milli INTEGER NOT NULL DEFAULT 0, route_time_charged_min INTEGER NOT NULL DEFAULT 0);",
			"INSERT OR IGNORE INTO player_session (id) VALUES (1);",
			"CREATE TABLE IF NOT EXISTS collected_item (item_key TEXT PRIMARY KEY, area_id TEXT NOT NULL, kind TEXT NOT NULL, item_name TEXT NOT NULL, collected_at INTEGER NOT NULL);"
		],
		"custom": "_apply_migration_6"
	},
	{
		"version": 7,
		"statements": [
			"CREATE TABLE IF NOT EXISTS opened_gate (interior_id TEXT NOT NULL, gate_id TEXT NOT NULL, opened_at INTEGER NOT NULL, PRIMARY KEY (interior_id, gate_id));"
		]
	},
	{
		"version": 8,
		"statements": [
			"CREATE TABLE IF NOT EXISTS pokemon_instance (uid TEXT PRIMARY KEY, dex INTEGER NOT NULL, nickname TEXT NOT NULL DEFAULT '', level INTEGER NOT NULL DEFAULT 1, exp INTEGER NOT NULL DEFAULT 0, iv_hp INTEGER NOT NULL DEFAULT 0, iv_atk INTEGER NOT NULL DEFAULT 0, iv_def INTEGER NOT NULL DEFAULT 0, iv_spa INTEGER NOT NULL DEFAULT 0, iv_spd INTEGER NOT NULL DEFAULT 0, iv_spe INTEGER NOT NULL DEFAULT 0, ev_hp INTEGER NOT NULL DEFAULT 0, ev_atk INTEGER NOT NULL DEFAULT 0, ev_def INTEGER NOT NULL DEFAULT 0, ev_spa INTEGER NOT NULL DEFAULT 0, ev_spd INTEGER NOT NULL DEFAULT 0, ev_spe INTEGER NOT NULL DEFAULT 0, original_nature INTEGER NOT NULL DEFAULT 0, mint_nature INTEGER NOT NULL DEFAULT -1, ability_id INTEGER NOT NULL DEFAULT 0, ability_slot INTEGER NOT NULL DEFAULT 0, gender INTEGER NOT NULL DEFAULT 0, is_shiny INTEGER NOT NULL DEFAULT 0, personality_bit INTEGER NOT NULL DEFAULT 0, moves_json TEXT NOT NULL DEFAULT '[]', current_hp INTEGER NOT NULL DEFAULT 1, status INTEGER NOT NULL DEFAULT 0, sleep_turns INTEGER NOT NULL DEFAULT 0, stamina INTEGER NOT NULL DEFAULT 100, friendship INTEGER NOT NULL DEFAULT 70, held_item_id INTEGER NOT NULL DEFAULT 0, recoil_damage_taken INTEGER NOT NULL DEFAULT 0, used_move_counts_json TEXT NOT NULL DEFAULT '{}', ball_item_id INTEGER NOT NULL DEFAULT 4, location TEXT NOT NULL DEFAULT 'party', box_index INTEGER NOT NULL DEFAULT -1, box_slot INTEGER NOT NULL DEFAULT -1, caught_area_id TEXT NOT NULL DEFAULT '', caught_cell_x INTEGER NOT NULL DEFAULT 0, caught_cell_y INTEGER NOT NULL DEFAULT 0, caught_category TEXT NOT NULL DEFAULT '', caught_game_day INTEGER NOT NULL DEFAULT 0);",
			"CREATE TABLE IF NOT EXISTS party_slot (slot INTEGER PRIMARY KEY CHECK (slot >= 0 AND slot <= 5), pokemon_uid TEXT NOT NULL UNIQUE REFERENCES pokemon_instance(uid) ON DELETE CASCADE);",
			"CREATE TABLE IF NOT EXISTS inventory_item (pocket INTEGER NOT NULL, item_id INTEGER NOT NULL, qty INTEGER NOT NULL DEFAULT 0 CHECK (qty >= 0), PRIMARY KEY (pocket, item_id));",
			"CREATE TABLE IF NOT EXISTS pokedex_entry (dex INTEGER PRIMARY KEY CHECK (dex >= 1 AND dex <= 905), seen INTEGER NOT NULL DEFAULT 0, caught INTEGER NOT NULL DEFAULT 0, defeated_legendary INTEGER NOT NULL DEFAULT 0, first_caught_cell_x INTEGER, first_caught_cell_y INTEGER, first_caught_category TEXT NOT NULL DEFAULT '', first_caught_game_day INTEGER NOT NULL DEFAULT 0);",
			"CREATE TABLE IF NOT EXISTS battle_settings (id INTEGER PRIMARY KEY CHECK (id = 1), difficulty TEXT NOT NULL DEFAULT 'standard', auto_run INTEGER NOT NULL DEFAULT 0, has_keystone INTEGER NOT NULL DEFAULT 0, field_effects_enabled INTEGER NOT NULL DEFAULT 1, starter_chosen INTEGER NOT NULL DEFAULT 0, starter_dex INTEGER NOT NULL DEFAULT 0, last_repel_item_id INTEGER NOT NULL DEFAULT 0, repel_steps_remaining INTEGER NOT NULL DEFAULT 0);",
			"INSERT OR IGNORE INTO battle_settings (id) VALUES (1);"
		]
	},
	{
		"version": 9,
		"statements": [
			"CREATE TABLE IF NOT EXISTS cleared_street_pokemon (street_key TEXT PRIMARY KEY, area_id TEXT NOT NULL, cleared_game_day INTEGER NOT NULL DEFAULT 0);"
		],
		"custom": "_apply_migration_9"
	},
	{
		"version": 10,
		"statements": [],
		"custom": "_migrate_v9_to_v10"
	}
]

func configure_paths(new_db_path: String, new_tmp_path: String) -> void:
	DB_PATH = new_db_path
	DB_TMP_PATH = new_tmp_path
	if _db != null:
		_db.path = DB_PATH

func assert_test_safe() -> bool:
	if DB_PATH == DEFAULT_DB_PATH or DB_TMP_PATH == DEFAULT_DB_TMP_PATH or DB_PATH.begins_with("user://walk_dc/") or DB_TMP_PATH.begins_with("user://walk_dc/"):
		push_error("FAIL: active save path points to a protected save file (%s); test cannot run against protected player state" % DB_PATH)
		return false
	return true

func _ready() -> void:
	pass

func init_db() -> void:
	var legacy_pending = _detect_and_rotate_legacy_store()

	if not ClassDB.can_instantiate("SQLite"):
		print("storage: UNAVAILABLE — SQLite extension missing")
		push_error("storage: UNAVAILABLE — SQLite extension missing")
		_db = null
		return

	var base_dir = DB_PATH.get_base_dir()
	if base_dir != "" and not DirAccess.dir_exists_absolute(base_dir):
		DirAccess.make_dir_recursive_absolute(base_dir)

	_db = ClassDB.instantiate("SQLite")
	_db.path = DB_PATH
	_db.foreign_keys = true
	_db.verbosity_level = 1
	if not _db.open_db():
		var err_msg = _db.error_message
		print("storage: UNAVAILABLE — cannot open " + DB_PATH + ": " + err_msg)
		push_error("storage: UNAVAILABLE — cannot open " + DB_PATH + ": " + err_msg)
		_db = null
		return

	_q("PRAGMA journal_mode=WAL;")
	_q("PRAGMA synchronous=FULL;")
	print("storage: SQLite extension")

	_run_migrations(MIGRATIONS)
	neighbourhood_state_revision += 1

	if legacy_pending or _has_unimported_legacy_bak():
		_run_legacy_import()

func _q(sql: String, params: Array = []) -> bool:
	if _db == null:
		last_error = "storage: database not open"
		push_error(last_error)
		return false
	var ok: bool = _db.query_with_bindings(sql, params)
	if not ok:
		last_error = _db.error_message
		push_error("SQLite query failed: " + last_error)
	return ok

func _rows(sql: String, params: Array = []) -> Array:
	if not _q(sql, params):
		return []
	var res = _db.query_result
	return res.duplicate(true) if typeof(res) == TYPE_ARRAY else []

func is_open() -> bool:
	return _db != null

func query_rows(sql: String, params: Array = []) -> Array:
	if _db == null:
		return []
	return _rows(sql, params)

func execute_query(sql: String) -> bool:
	return _q(sql)

func begin_transaction() -> bool:
	if _in_transaction:
		last_error = "Nested transaction not allowed"
		push_error(last_error)
		return false
	var ok = _q("BEGIN IMMEDIATE;")
	if ok:
		_in_transaction = true
	return ok

func commit_transaction() -> bool:
	_in_transaction = false
	return _q("COMMIT;")

func rollback_transaction() -> bool:
	_in_transaction = false
	return _q("ROLLBACK;")

func _run_migrations(migrations: Array = MIGRATIONS) -> void:
	if _db == null:
		return

	var meta_rows = _rows("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'meta';")
	if meta_rows.is_empty():
		if not begin_transaction():
			return
		var ddl_statements = [
			"CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);",
			"CREATE TABLE IF NOT EXISTS world_clock (id INTEGER PRIMARY KEY CHECK (id = 1), game_epoch_minutes INTEGER NOT NULL DEFAULT 0, last_wall_sync INTEGER NOT NULL DEFAULT 0);",
			"CREATE TABLE IF NOT EXISTS map_cell (cell_x INTEGER NOT NULL, cell_y INTEGER NOT NULL, reveal_state INTEGER NOT NULL DEFAULT 0, tile_blob BLOB, first_revealed_at INTEGER, cell_seed INTEGER NOT NULL, PRIMARY KEY (cell_x, cell_y));",
			"CREATE TABLE IF NOT EXISTS place_node (id TEXT PRIMARY KEY, name TEXT, category INTEGER NOT NULL, cell_x INTEGER, cell_y INTEGER, tile_x INTEGER, tile_y INTEGER, reveal_state INTEGER NOT NULL DEFAULT 1, visit_count INTEGER NOT NULL DEFAULT 0, last_real_visit_at INTEGER, loot_state INTEGER NOT NULL DEFAULT 0, danger_tier INTEGER NOT NULL DEFAULT 1);",
			"CREATE TABLE IF NOT EXISTS visit_log (seq INTEGER NOT NULL, peer_id TEXT NOT NULL, place_id TEXT, lat REAL, lon REAL, started_at INTEGER, dwell_seconds INTEGER, kind TEXT NOT NULL, PRIMARY KEY (peer_id, seq));",
			"CREATE TABLE IF NOT EXISTS sync_peer (peer_id TEXT PRIMARY KEY, device_token_hash BLOB, last_applied_seq INTEGER NOT NULL DEFAULT 0, last_body_lat REAL, last_body_lon REAL, last_body_ts INTEGER);",
			"CREATE TABLE IF NOT EXISTS player_profile (id INTEGER PRIMARY KEY CHECK (id = 1), trainer_name TEXT, sprite_index INTEGER DEFAULT 0, pos_tile_x INTEGER, pos_tile_y INTEGER);",
			"CREATE TABLE IF NOT EXISTS base_state (id INTEGER PRIMARY KEY CHECK (id = 1), home_cell_x INTEGER, home_cell_y INTEGER);",
			"CREATE TABLE IF NOT EXISTS osm_cache (cell_x INTEGER, cell_y INTEGER, fetched_at INTEGER, payload BLOB, PRIMARY KEY (cell_x, cell_y));",
			"INSERT OR IGNORE INTO world_clock (id, game_epoch_minutes, last_wall_sync) VALUES (1, 0, 0);",
			"INSERT OR IGNORE INTO player_profile (id, trainer_name, sprite_index, pos_tile_x, pos_tile_y) VALUES (1, NULL, 0, 0, 0);",
			"INSERT OR IGNORE INTO base_state (id, home_cell_x, home_cell_y) VALUES (1, 0, 0);",
			"INSERT INTO meta (key, value) VALUES ('schema_version', '1');"
		]
		for stmt in ddl_statements:
			if not _q(stmt):
				var err = last_error
				rollback_transaction()
				print("storage: UNAVAILABLE — migration 1 failed: " + err)
				close()
				return
		commit_transaction()

	var current_version = get_schema_version()
	var sorted_migrations = migrations.duplicate(true)
	sorted_migrations.sort_custom(func(a, b): return a.get("version", 0) < b.get("version", 0))

	for mig in sorted_migrations:
		var v = int(mig.get("version", 0))
		if v > current_version:
			if not begin_transaction():
				return
			var stmts = mig.get("statements", [])
			for stmt in stmts:
				if not _q(stmt):
					var err = last_error
					rollback_transaction()
					print("storage: UNAVAILABLE — migration " + str(v) + " failed: " + err)
					close()
					return
			var custom_fn: String = str(mig.get("custom", ""))
			if custom_fn != "":
				if not has_method(custom_fn) or not call(custom_fn):
					var err = last_error if last_error != "" else ("custom migration failed: " + custom_fn)
					rollback_transaction()
					print("storage: UNAVAILABLE — migration " + str(v) + " failed: " + err)
					close()
					return
			if not _q("UPDATE meta SET value = ? WHERE key = 'schema_version';", [str(v)]):
				var err = last_error
				rollback_transaction()
				print("storage: UNAVAILABLE — migration " + str(v) + " failed: " + err)
				close()
				return
			commit_transaction()
			current_version = v

func _apply_migration_3() -> bool:
	var v_rows: Array = _rows("SELECT peer_id, seq, lat, lon FROM visit_log WHERE lat IS NOT NULL AND lon IS NOT NULL;")
	for r in v_rows:
		var r_lat = float(r.get("lat", 0.0))
		var r_lon = float(r.get("lon", 0.0))
		var cell: Vector2i = Grid.latlon_to_cell(r_lat, r_lon)
		var hit: Variant = PlacesPack.lookup_cell(cell.x, cell.y)
		if hit != null and typeof(hit) == TYPE_DICTIONARY and not hit.is_empty():
			var area_key: String = str(hit.get("area_key", ""))
			if area_key != "":
				if not _q("UPDATE visit_log SET kind = 'explore', place_id = ? WHERE peer_id = ? AND seq = ?;", [
					area_key, str(r.get("peer_id", "")), int(r.get("seq", 0))
				]):
					return false
	if not _q("UPDATE visit_log SET lat = NULL, lon = NULL;"):
		return false
	if not _q("UPDATE sync_peer SET last_body_lat = NULL, last_body_lon = NULL, last_body_ts = NULL;"):
		return false

	var hc_rows: Array = _rows("SELECT value FROM meta WHERE key = 'home_cell';")
	if not hc_rows.is_empty():
		var hc_val: String = str(hc_rows[0].get("value", ""))
		var parts: PackedStringArray = hc_val.split(",")
		if parts.size() == 2:
			var p0 := parts[0].strip_edges()
			var p1 := parts[1].strip_edges()
			if p0.is_valid_int() and p1.is_valid_int():
				var center: Vector2 = Grid.cell_center_latlon(Vector2i(int(p0), int(p1)))
				var starter_id: String = PlacesPack.nearest_city(center.x, center.y)
				if starter_id != "":
					if not _q("INSERT INTO meta (key, value) VALUES ('starter_place', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value;", [starter_id]):
						return false
		if not _q("DELETE FROM meta WHERE key = 'home_cell';"):
			return false

	if not _q("UPDATE base_state SET home_cell_x = NULL, home_cell_y = NULL;"):
		return false
	if not _q("UPDATE place_node SET visit_count = 0, last_real_visit_at = NULL;"):
		return false
	return true

func _apply_migration_4() -> bool:
	var cols: Array = _rows("PRAGMA table_info(map_cell);")
	var existing: Dictionary = {}
	for col in cols:
		if col is Dictionary:
			existing[str(col.get("name", ""))] = true
	if not existing.has("zone"):
		if not _q("ALTER TABLE map_cell ADD COLUMN zone TEXT NOT NULL DEFAULT 'wilds';"):
			return false
	if not existing.has("biome"):
		if not _q("ALTER TABLE map_cell ADD COLUMN biome TEXT NOT NULL DEFAULT 'plains';"):
			return false
	if not existing.has("region"):
		if not _q("ALTER TABLE map_cell ADD COLUMN region TEXT NOT NULL DEFAULT 'South Atlantic';"):
			return false
	if not existing.has("haunt_stage"):
		if not _q("ALTER TABLE map_cell ADD COLUMN haunt_stage INTEGER NOT NULL DEFAULT 0;"):
			return false
	return true

func _detect_and_rotate_legacy_store() -> bool:
	_active_bak_path = ""
	if not FileAccess.file_exists(DB_PATH):
		return false
	var fa = FileAccess.open(DB_PATH, FileAccess.READ)
	if fa == null:
		return false
	var header = fa.get_buffer(16)
	fa.close()
	var sqlite_magic = PackedByteArray([0x53, 0x51, 0x4c, 0x69, 0x74, 0x65, 0x20, 0x66, 0x6f, 0x72, 0x6d, 0x61, 0x74, 0x20, 0x33, 0x00])
	if header == sqlite_magic:
		return false

	var base_bak = DB_PATH + ".jsonbak"
	var target_bak = base_bak
	if FileAccess.file_exists(target_bak):
		var idx = 1
		while FileAccess.file_exists(base_bak + "." + str(idx)):
			idx += 1
		target_bak = base_bak + "." + str(idx)

	var err = DirAccess.rename_absolute(DB_PATH, target_bak)
	if err != OK:
		push_error("Failed to rename legacy store to bak: " + target_bak)
		return false

	_active_bak_path = target_bak
	if FileAccess.file_exists(DB_TMP_PATH):
		DirAccess.rename_absolute(DB_TMP_PATH, target_bak + ".tmp")
	return true

func _has_unimported_legacy_bak() -> bool:
	var rows = _rows("SELECT value FROM meta WHERE key = 'legacy_import';")
	if not rows.is_empty():
		return false
	var base_bak = DB_PATH + ".jsonbak"
	return FileAccess.file_exists(base_bak)

func _get_candidate_bak_path() -> String:
	if _active_bak_path != "" and FileAccess.file_exists(_active_bak_path):
		return _active_bak_path
	var base_bak = DB_PATH + ".jsonbak"
	if FileAccess.file_exists(base_bak):
		return base_bak
	return ""

func _fail_legacy_import(reason: String) -> void:
	if _in_transaction:
		rollback_transaction()
	var err_msg = "storage: UNAVAILABLE — legacy import failed: " + reason
	print(err_msg)
	push_error(err_msg)
	close()

func _run_legacy_import() -> void:
	var rows = _rows("SELECT value FROM meta WHERE key = 'legacy_import';")
	if not rows.is_empty():
		return

	var bak_path = _get_candidate_bak_path()
	if bak_path == "":
		return

	var data = null
	if FileAccess.file_exists(bak_path):
		var text = FileAccess.get_file_as_string(bak_path)
		if text.strip_edges() != "":
			data = JSON.parse_string(text)
	if (data == null or typeof(data) != TYPE_DICTIONARY) and FileAccess.file_exists(bak_path + ".tmp"):
		var tmp_text = FileAccess.get_file_as_string(bak_path + ".tmp")
		if tmp_text.strip_edges() != "":
			data = JSON.parse_string(tmp_text)

	if data == null or typeof(data) != TYPE_DICTIONARY:
		var bak_filename = bak_path.get_file()
		var unreadable_meta = bak_filename + " (unreadable — kept)"
		if not begin_transaction():
			_fail_legacy_import(last_error)
			return
		if not _q("INSERT INTO meta (key, value) VALUES ('legacy_import', ?);", [unreadable_meta]):
			_fail_legacy_import(last_error)
			return
		commit_transaction()
		print("storage: legacy save unreadable — kept at " + bak_path)
		return

	var cell_check_rows = _rows("SELECT COUNT(*) as c FROM map_cell;")
	var visit_check_rows = _rows("SELECT COUNT(*) as c FROM visit_log;")
	var existing_cells = int(cell_check_rows[0].get("c", 0)) if not cell_check_rows.is_empty() else 0
	var existing_visits = int(visit_check_rows[0].get("c", 0)) if not visit_check_rows.is_empty() else 0
	if existing_cells > 0 or existing_visits > 0:
		var blocked_msg = "storage: UNAVAILABLE — legacy import blocked: database already has rows"
		print(blocked_msg)
		push_error(blocked_msg)
		close()
		return

	if not begin_transaction():
		_fail_legacy_import(last_error)
		return

	var wc = data.get("world_clock", {})
	if typeof(wc) == TYPE_DICTIONARY and not wc.is_empty():
		if not _q("UPDATE world_clock SET game_epoch_minutes = ?, last_wall_sync = ? WHERE id = 1;", [
			int(wc.get("game_epoch_minutes", 0)),
			int(wc.get("last_wall_sync", 0))
		]):
			_fail_legacy_import(last_error)
			return

	var prof = data.get("player_profile", {})
	if typeof(prof) == TYPE_DICTIONARY and not prof.is_empty():
		var t_name = prof.get("survivor_name", prof.get("trainer_name", null))
		if not _q("UPDATE player_profile SET trainer_name = ?, sprite_index = ?, pos_tile_x = ?, pos_tile_y = ? WHERE id = 1;", [
			t_name,
			int(prof.get("sprite_index", 0)),
			int(prof.get("pos_tile_x", 0)),
			int(prof.get("pos_tile_y", 0))
		]):
			_fail_legacy_import(last_error)
			return

	var bs = data.get("base_state", {})
	if typeof(bs) == TYPE_DICTIONARY and not bs.is_empty():
		if not _q("UPDATE base_state SET home_cell_x = ?, home_cell_y = ? WHERE id = 1;", [
			int(bs.get("home_cell_x", 0)),
			int(bs.get("home_cell_y", 0))
		]):
			_fail_legacy_import(last_error)
			return

	var cells = data.get("map_cell", {})
	if typeof(cells) == TYPE_DICTIONARY:
		for cell_key in cells:
			var c = cells[cell_key]
			var cx = int(c.get("cell_x", 0))
			var cy = int(c.get("cell_y", 0))
			var rev = int(c.get("reveal_state", 0))
			var seed_val = int(c.get("cell_seed", 0))
			var first_rev = int(c.get("first_revealed_at", Time.get_unix_time_from_system()))
			if not _q("INSERT INTO map_cell (cell_x, cell_y, reveal_state, first_revealed_at, cell_seed) VALUES (?, ?, ?, ?, ?) ON CONFLICT(cell_x, cell_y) DO UPDATE SET reveal_state = MAX(map_cell.reveal_state, excluded.reveal_state);", [
				cx, cy, rev, first_rev, seed_val
			]):
				_fail_legacy_import(last_error)
				return

	var places = data.get("place_node", {})
	if typeof(places) == TYPE_DICTIONARY:
		for pid in places:
			var p = places[pid]
			if not _q("INSERT INTO place_node (id, name, category, cell_x, cell_y, reveal_state, visit_count, last_real_visit_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET visit_count = place_node.visit_count + excluded.visit_count, last_real_visit_at = excluded.last_real_visit_at, reveal_state = MAX(place_node.reveal_state, excluded.reveal_state);", [
				str(p.get("id", pid)),
				str(p.get("name", "")),
				int(p.get("category", 1)),
				int(p.get("cell_x", 0)),
				int(p.get("cell_y", 0)),
				int(p.get("reveal_state", 1)),
				int(p.get("visit_count", 1)),
				int(p.get("last_real_visit_at", Time.get_unix_time_from_system()))
			]):
				_fail_legacy_import(last_error)
				return

	var visits = data.get("visit_log", {})
	if typeof(visits) == TYPE_DICTIONARY:
		for vkey in visits:
			var v = visits[vkey]
			if not _q("INSERT INTO visit_log (seq, peer_id, place_id, lat, lon, started_at, dwell_seconds, kind) VALUES (?, ?, ?, ?, ?, ?, ?, ?);", [
				int(v.get("seq", 0)),
				str(v.get("peer_id", "")),
				v.get("place_id", null),
				float(v.get("lat", 0.0)),
				float(v.get("lon", 0.0)),
				int(v.get("started_at", 0)),
				int(v.get("dwell_seconds", 0)),
				str(v.get("kind", "visit"))
			]):
				_fail_legacy_import(last_error)
				return

	var peers = data.get("sync_peer", {})
	if typeof(peers) == TYPE_DICTIONARY:
		for peer_id in peers:
			var sp = peers[peer_id]
			if not _q("INSERT INTO sync_peer (peer_id, last_applied_seq, last_body_lat, last_body_lon, last_body_ts) VALUES (?, ?, ?, ?, ?) ON CONFLICT(peer_id) DO UPDATE SET last_applied_seq = MAX(sync_peer.last_applied_seq, excluded.last_applied_seq), last_body_lat = excluded.last_body_lat, last_body_lon = excluded.last_body_lon, last_body_ts = excluded.last_body_ts;", [
				str(sp.get("peer_id", peer_id)),
				int(sp.get("last_applied_seq", 0)),
				float(sp.get("last_body_lat", 0.0)),
				float(sp.get("last_body_lon", 0.0)),
				int(sp.get("last_body_ts", 0))
			]):
				_fail_legacy_import(last_error)
				return

	var inv = data.get("inventory_item", [])
	if typeof(inv) == TYPE_ARRAY and inv.size() > 0:
		print("legacy import: dropped " + str(inv.size()) + " inventory_item entries")

	var bak_filename = bak_path.get_file()
	if not _q("INSERT INTO meta (key, value) VALUES ('legacy_import', ?);", [bak_filename]):
		_fail_legacy_import(last_error)
		return

	var cell_count_rows = _rows("SELECT COUNT(*) as c FROM map_cell;")
	var place_count_rows = _rows("SELECT COUNT(*) as c FROM place_node;")
	var visit_count_rows = _rows("SELECT COUNT(*) as c FROM visit_log;")
	var peer_count_rows = _rows("SELECT COUNT(*) as c FROM sync_peer;")

	var exp_cells = cells.size() if typeof(cells) == TYPE_DICTIONARY else 0
	var exp_places = places.size() if typeof(places) == TYPE_DICTIONARY else 0
	var exp_visits = visits.size() if typeof(visits) == TYPE_DICTIONARY else 0
	var exp_peers = peers.size() if typeof(peers) == TYPE_DICTIONARY else 0

	var act_cells = int(cell_count_rows[0].get("c", 0)) if not cell_count_rows.is_empty() else 0
	var act_places = int(place_count_rows[0].get("c", 0)) if not place_count_rows.is_empty() else 0
	var act_visits = int(visit_count_rows[0].get("c", 0)) if not visit_count_rows.is_empty() else 0
	var act_peers = int(peer_count_rows[0].get("c", 0)) if not peer_count_rows.is_empty() else 0

	if act_cells != exp_cells:
		var reason = "count mismatch map_cell expected " + str(exp_cells) + " got " + str(act_cells)
		_fail_legacy_import(reason)
		return
	if act_places != exp_places:
		var reason = "count mismatch place_node expected " + str(exp_places) + " got " + str(act_places)
		_fail_legacy_import(reason)
		return
	if act_visits != exp_visits:
		var reason = "count mismatch visit_log expected " + str(exp_visits) + " got " + str(act_visits)
		_fail_legacy_import(reason)
		return
	if act_peers != exp_peers:
		var reason = "count mismatch sync_peer expected " + str(exp_peers) + " got " + str(act_peers)
		_fail_legacy_import(reason)
		return

	if not _apply_migration_3():
		_fail_legacy_import(last_error)
		return
	if not _apply_migration_4():
		_fail_legacy_import(last_error)
		return

	commit_transaction()

func get_map_cell(cell_x: int, cell_y: int) -> Dictionary:
	var rows = _rows("SELECT cell_x, cell_y, reveal_state, first_revealed_at, cell_seed, zone, biome, region, haunt_stage FROM map_cell WHERE cell_x = ? AND cell_y = ?;", [cell_x, cell_y])
	return rows[0] if not rows.is_empty() else {}

func upsert_map_cell(cell_x: int, cell_y: int, reveal_state: int, cell_seed: int = 0) -> void:
	last_error = ""
	var now = int(Time.get_unix_time_from_system())
	_q("INSERT INTO map_cell (cell_x, cell_y, reveal_state, first_revealed_at, cell_seed) VALUES (?, ?, ?, ?, ?) ON CONFLICT(cell_x, cell_y) DO UPDATE SET reveal_state = MAX(map_cell.reveal_state, excluded.reveal_state);", [
		cell_x, cell_y, reveal_state, now, cell_seed
	])

func upsert_map_cell_metadata(cell_x: int, cell_y: int, zone: String, biome: String, region: String, haunt_stage: int = 0) -> bool:
	last_error = ""
	var now = int(Time.get_unix_time_from_system())
	return _q("INSERT INTO map_cell (cell_x, cell_y, reveal_state, first_revealed_at, cell_seed, zone, biome, region, haunt_stage) VALUES (?, ?, 0, ?, 0, ?, ?, ?, ?) ON CONFLICT(cell_x, cell_y) DO UPDATE SET zone = excluded.zone, biome = excluded.biome, region = excluded.region, haunt_stage = MAX(0, excluded.haunt_stage);", [
		cell_x, cell_y, now, zone, biome, region, maxi(0, haunt_stage)
	])

func get_place_node(id: String) -> Dictionary:
	var rows = _rows("SELECT * FROM place_node WHERE id = ?;", [id])
	return rows[0] if not rows.is_empty() else {}

func upsert_place_node(node: Dictionary) -> void:
	last_error = ""
	var id = str(node.get("id", ""))
	if id == "":
		return
	var name = str(node.get("name", ""))
	var category = int(node.get("category", 1))
	var cell_x = int(node.get("cell_x", 0))
	var cell_y = int(node.get("cell_y", 0))
	var reveal_state = int(node.get("reveal_state", 1))
	var visit_count = int(node.get("visit_count", 1))
	var last_real_visit_at = int(node.get("last_real_visit_at", Time.get_unix_time_from_system()))
	_q("INSERT INTO place_node (id, name, category, cell_x, cell_y, reveal_state, visit_count, last_real_visit_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET visit_count = place_node.visit_count + excluded.visit_count, last_real_visit_at = excluded.last_real_visit_at, reveal_state = MAX(place_node.reveal_state, excluded.reveal_state);", [
		id, name, category, cell_x, cell_y, reveal_state, visit_count, last_real_visit_at
	])

func is_visit_logged(peer_id: String, seq: int) -> bool:
	var rows = _rows("SELECT 1 FROM visit_log WHERE peer_id = ? AND seq = ?;", [peer_id, seq])
	return not rows.is_empty()

func insert_visit_log(row: Dictionary) -> bool:
	last_error = ""
	var peer_id = str(row.get("peer_id", ""))
	var seq = int(row.get("seq", 0))
	if is_visit_logged(peer_id, seq):
		return false
	var place_id = row.get("place_id", null)
	var raw_lat = row.get("lat", null)
	var raw_lon = row.get("lon", null)
	var lat = float(raw_lat) if raw_lat != null else null
	var lon = float(raw_lon) if raw_lon != null else null
	var started_at = int(row.get("started_at", 0))
	var dwell_seconds = int(row.get("dwell_seconds", 0))
	var kind = str(row.get("kind", "visit"))
	return _q("INSERT INTO visit_log (seq, peer_id, place_id, lat, lon, started_at, dwell_seconds, kind) VALUES (?, ?, ?, ?, ?, ?, ?, ?);", [
		seq, peer_id, place_id, lat, lon, started_at, dwell_seconds, kind
	])

func get_sync_peer(peer_id: String) -> Dictionary:
	var rows = _rows("SELECT * FROM sync_peer WHERE peer_id = ?;", [peer_id])
	return rows[0] if not rows.is_empty() else {}

func update_sync_peer_seq(peer_id: String, last_applied_seq: int) -> void:
	last_error = ""
	_q("INSERT INTO sync_peer (peer_id, last_applied_seq) VALUES (?, ?) ON CONFLICT(peer_id) DO UPDATE SET last_applied_seq = MAX(sync_peer.last_applied_seq, excluded.last_applied_seq);", [
		peer_id, last_applied_seq
	])

func update_sync_peer(peer_id: String, last_applied_seq: int) -> void:
	update_sync_peer_seq(peer_id, last_applied_seq)

func set_peer_token_hash(peer_id: String, token_hash: PackedByteArray) -> bool:
	last_error = ""
	return _q("INSERT INTO sync_peer (peer_id, device_token_hash) VALUES (?, ?) ON CONFLICT(peer_id) DO UPDATE SET device_token_hash = excluded.device_token_hash;", [
		peer_id, token_hash
	])

func clear_other_peer_tokens(peer_id: String) -> bool:
	last_error = ""
	return _q("UPDATE sync_peer SET device_token_hash = NULL WHERE peer_id != ?;", [peer_id])

func get_base_state() -> Dictionary:
	var rows = _rows("SELECT * FROM base_state WHERE id = 1;")
	return rows[0] if not rows.is_empty() else {}

func set_player_tile(tile_x: int, tile_y: int) -> void:
	last_error = ""
	_q("UPDATE player_profile SET pos_tile_x = ?, pos_tile_y = ? WHERE id = 1;", [tile_x, tile_y])

func get_schema_version() -> int:
	if _db == null:
		return 0
	var rows = _rows("SELECT value FROM meta WHERE key = 'schema_version';")
	if rows.is_empty():
		return 0
	return int(rows[0].get("value", 0))

func get_db_meta(key: String, default_val: String = "") -> String:
	if _db == null:
		return default_val
	var rows = _rows("SELECT value FROM meta WHERE key = ?;", [key])
	return str(rows[0]["value"]) if not rows.is_empty() else default_val

func set_db_meta(key: String, val: String) -> bool:
	last_error = ""
	return _q("INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value;", [key, val])

func delete_db_meta(key: String) -> bool:
	last_error = ""
	return _q("DELETE FROM meta WHERE key = ?;", [key])

func get_area_reveal(area_key: String) -> Dictionary:
	if _db == null:
		return {}
	var rows = _rows("SELECT area_key, kind, unlocked_at FROM area_reveal WHERE area_key = ?;", [area_key])
	return rows[0] if not rows.is_empty() else {}

func insert_area_reveal(area_key: String, kind: String, unlocked_at: int) -> bool:
	last_error = ""
	return _q("INSERT OR IGNORE INTO area_reveal (area_key, kind, unlocked_at) VALUES (?, ?, ?);", [area_key, kind, unlocked_at])

func get_all_area_reveals() -> Array:
	if _db == null:
		return []
	return _rows("SELECT area_key, kind, unlocked_at FROM area_reveal ORDER BY area_key;")

func get_distort_entry(place_id: String) -> Dictionary:
	if _db == null:
		return {}
	var rows = _rows("SELECT place_id, unlocked_at, reason FROM distort_list WHERE place_id = ?;", [place_id])
	return rows[0] if not rows.is_empty() else {}

func insert_distort_entry(place_id: String, unlocked_at: int, reason: String) -> bool:
	last_error = ""
	return _q("INSERT OR IGNORE INTO distort_list (place_id, unlocked_at, reason) VALUES (?, ?, ?);", [place_id, unlocked_at, reason])

func get_all_distort_entries() -> Array:
	if _db == null:
		return []
	return _rows("SELECT place_id, unlocked_at, reason FROM distort_list ORDER BY place_id;")

func get_neighbourhood_state(area_id: String) -> Dictionary:
	if _db == null:
		return {}
	var rows = _rows("SELECT area_id, place_id, state, opened_at, opened_by, entered_at, finished_at FROM neighbourhood_state WHERE area_id = ?;", [area_id])
	return rows[0] if not rows.is_empty() else {}

func get_neighbourhood_states(place_id: String) -> Array:
	if _db == null:
		return []
	return _rows("SELECT area_id, place_id, state, opened_at, opened_by, entered_at, finished_at FROM neighbourhood_state WHERE place_id = ? ORDER BY area_id;", [place_id])

func upsert_neighbourhood_state(area_id: String, place_id: String, state: int, opened_by: String, ts: int) -> bool:
	last_error = ""
	var entered_val: Variant = ts if state >= 2 else null
	var finished_val: Variant = ts if state >= 3 else null
	var ok := _q("INSERT INTO neighbourhood_state (area_id, place_id, state, opened_at, opened_by, entered_at, finished_at) VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT(area_id) DO UPDATE SET state = MAX(neighbourhood_state.state, excluded.state), entered_at = COALESCE(neighbourhood_state.entered_at, excluded.entered_at), finished_at = COALESCE(neighbourhood_state.finished_at, excluded.finished_at);", [
		area_id, place_id, state, ts, opened_by, entered_val, finished_val
	])
	if ok:
		neighbourhood_state_revision += 1
	return ok

func _apply_migration_6() -> bool:
	return _q("UPDATE world_clock SET game_epoch_minutes = 480 WHERE id = 1 AND game_epoch_minutes = 0 AND last_wall_sync = 0;")

func get_world_clock() -> Dictionary:
	if _db == null:
		return {}
	var rows = _rows("SELECT id, game_epoch_minutes, last_wall_sync FROM world_clock WHERE id = 1;")
	return rows[0] if not rows.is_empty() else {}

func set_world_clock_minutes(game_epoch_minutes: int, last_wall_sync: int = -1) -> bool:
	last_error = ""
	var wall_ts: int = last_wall_sync if last_wall_sync >= 0 else int(Time.get_unix_time_from_system())
	return _q("INSERT INTO world_clock (id, game_epoch_minutes, last_wall_sync) VALUES (1, ?, ?) ON CONFLICT(id) DO UPDATE SET game_epoch_minutes = excluded.game_epoch_minutes, last_wall_sync = excluded.last_wall_sync;", [
		maxi(0, game_epoch_minutes), wall_ts
	])

func get_player_session() -> Dictionary:
	if _db == null:
		return {}
	var rows = _rows("SELECT id, place_id, area_id, tile_x, tile_y, facing, interior_id, interior_floor, interior_x, interior_y, return_area_id, return_x, return_y, route_origin_area_id, active_route_id, route_time_accum_milli, route_time_charged_min FROM player_session WHERE id = 1;")
	return rows[0] if not rows.is_empty() else {}

func save_player_session(session: Dictionary) -> bool:
	last_error = ""
	var facing_str := str(session.get("facing", "S"))
	if facing_str != "N" and facing_str != "S" and facing_str != "E" and facing_str != "W":
		facing_str = "S"
	return _q("INSERT INTO player_session (id, place_id, area_id, tile_x, tile_y, facing, interior_id, interior_floor, interior_x, interior_y, return_area_id, return_x, return_y, route_origin_area_id, active_route_id, route_time_accum_milli, route_time_charged_min) VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET place_id = excluded.place_id, area_id = excluded.area_id, tile_x = excluded.tile_x, tile_y = excluded.tile_y, facing = excluded.facing, interior_id = excluded.interior_id, interior_floor = excluded.interior_floor, interior_x = excluded.interior_x, interior_y = excluded.interior_y, return_area_id = excluded.return_area_id, return_x = excluded.return_x, return_y = excluded.return_y, route_origin_area_id = excluded.route_origin_area_id, active_route_id = excluded.active_route_id, route_time_accum_milli = excluded.route_time_accum_milli, route_time_charged_min = excluded.route_time_charged_min;", [
		str(session.get("place_id", "")),
		str(session.get("area_id", "")),
		int(session.get("tile_x", 0)),
		int(session.get("tile_y", 0)),
		facing_str,
		str(session.get("interior_id", "")),
		int(session.get("interior_floor", 0)),
		int(session.get("interior_x", 0)),
		int(session.get("interior_y", 0)),
		str(session.get("return_area_id", "")),
		int(session.get("return_x", 0)),
		int(session.get("return_y", 0)),
		str(session.get("route_origin_area_id", "")),
		str(session.get("active_route_id", "")),
		int(session.get("route_time_accum_milli", 0)),
		int(session.get("route_time_charged_min", 0)),
	])

func clear_player_session_place() -> bool:
	return save_player_session({
		"place_id": "",
		"area_id": "",
		"tile_x": 0,
		"tile_y": 0,
		"facing": "S",
		"interior_id": "",
		"interior_floor": 0,
		"interior_x": 0,
		"interior_y": 0,
		"return_area_id": "",
		"return_x": 0,
		"return_y": 0,
		"route_origin_area_id": "",
		"active_route_id": "",
		"route_time_accum_milli": 0,
		"route_time_charged_min": 0,
	})

func is_item_collected(item_key: String) -> bool:
	if _db == null or item_key.is_empty():
		return false
	var rows = _rows("SELECT 1 FROM collected_item WHERE item_key = ?;", [item_key])
	return not rows.is_empty()

func mark_item_collected(item_key: String, area_id: String, kind: String, item_name: String, collected_at: int = -1) -> bool:
	last_error = ""
	var ts: int = collected_at if collected_at >= 0 else int(Time.get_unix_time_from_system())
	return _q("INSERT OR IGNORE INTO collected_item (item_key, area_id, kind, item_name, collected_at) VALUES (?, ?, ?, ?, ?);", [
		item_key, area_id, kind, item_name, ts
	])

func get_collected_items_in_area(area_id: String) -> Array:
	if _db == null:
		return []
	return _rows("SELECT item_key, area_id, kind, item_name, collected_at FROM collected_item WHERE area_id = ? ORDER BY item_key;", [area_id])

func is_gate_opened(interior_id: String, gate_id: String) -> bool:
	if _db == null or interior_id.is_empty() or gate_id.is_empty():
		return false
	var rows = _rows("SELECT 1 FROM opened_gate WHERE interior_id = ? AND gate_id = ?;", [interior_id, gate_id])
	return not rows.is_empty()

func mark_gate_opened(interior_id: String, gate_id: String, opened_at: int = -1) -> bool:
	last_error = ""
	if interior_id.is_empty() or gate_id.is_empty():
		return false
	var ts: int = opened_at if opened_at >= 0 else int(Time.get_unix_time_from_system())
	return _q("INSERT OR IGNORE INTO opened_gate (interior_id, gate_id, opened_at) VALUES (?, ?, ?);", [
		interior_id, gate_id, ts
	])

func get_opened_gates_in_interior(interior_id: String) -> Array:
	if _db == null or interior_id.is_empty():
		return []
	return _rows("SELECT gate_id, opened_at FROM opened_gate WHERE interior_id = ? ORDER BY gate_id;", [interior_id])

func get_player_sprite_index() -> int:
	if _db == null:
		return 0
	var rows = _rows("SELECT sprite_index FROM player_profile WHERE id = 1;")
	if rows.is_empty():
		return 0
	return clampi(int(rows[0].get("sprite_index", 0)), 0, 1)

func set_player_sprite_index(sprite_index: int) -> bool:
	last_error = ""
	return _q("UPDATE player_profile SET sprite_index = ? WHERE id = 1;", [clampi(sprite_index, 0, 1)])

# --- Migration 8: Pokemon instances, party, PC box, bag inventory, Pokedex & battle settings ---

static func _to_flag_int(v: Variant, fallback: int = 0) -> int:
	if v is bool:
		return 1 if bool(v) else 0
	if v is int or v is float:
		return 1 if int(v) != 0 else 0
	return fallback

func _coerce_pokemon_row(pokemon: Variant) -> Dictionary:
	if pokemon == null:
		return {}
	if pokemon is Object and (pokemon as Object).has_method("to_db_row"):
		return (pokemon as Object).call("to_db_row") as Dictionary
	if pokemon is Dictionary:
		var d: Dictionary = pokemon
		if d.has("ivs") or d.has("moves"):
			return PokemonInstanceRef.from_dict(d).to_db_row()
		return PokemonInstanceRef.from_db_row(d).to_db_row()
	return {}

func save_pokemon_instance(pokemon: Variant) -> bool:
	last_error = ""
	if _db == null:
		last_error = "storage: database not open"
		return false
	var row: Dictionary = _coerce_pokemon_row(pokemon)
	var uid_str: String = str(row.get("uid", "")).strip_edges()
	var dex_val: int = int(row.get("dex", 0))
	if uid_str.is_empty() or dex_val < 1 or dex_val > 905:
		last_error = "invalid pokemon instance uid or dex"
		return false
	return _q("INSERT INTO pokemon_instance (uid, dex, nickname, level, exp, iv_hp, iv_atk, iv_def, iv_spa, iv_spd, iv_spe, ev_hp, ev_atk, ev_def, ev_spa, ev_spd, ev_spe, original_nature, mint_nature, ability_id, ability_slot, gender, is_shiny, personality_bit, moves_json, current_hp, status, sleep_turns, stamina, friendship, held_item_id, recoil_damage_taken, used_move_counts_json, ball_item_id, location, box_index, box_slot, caught_area_id, caught_cell_x, caught_cell_y, caught_category, caught_game_day) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(uid) DO UPDATE SET dex = excluded.dex, nickname = excluded.nickname, level = excluded.level, exp = excluded.exp, iv_hp = excluded.iv_hp, iv_atk = excluded.iv_atk, iv_def = excluded.iv_def, iv_spa = excluded.iv_spa, iv_spd = excluded.iv_spd, iv_spe = excluded.iv_spe, ev_hp = excluded.ev_hp, ev_atk = excluded.ev_atk, ev_def = excluded.ev_def, ev_spa = excluded.ev_spa, ev_spd = excluded.ev_spd, ev_spe = excluded.ev_spe, original_nature = excluded.original_nature, mint_nature = excluded.mint_nature, ability_id = excluded.ability_id, ability_slot = excluded.ability_slot, gender = excluded.gender, is_shiny = excluded.is_shiny, personality_bit = excluded.personality_bit, moves_json = excluded.moves_json, current_hp = excluded.current_hp, status = excluded.status, sleep_turns = excluded.sleep_turns, stamina = excluded.stamina, friendship = excluded.friendship, held_item_id = excluded.held_item_id, recoil_damage_taken = excluded.recoil_damage_taken, used_move_counts_json = excluded.used_move_counts_json, ball_item_id = excluded.ball_item_id, location = excluded.location, box_index = excluded.box_index, box_slot = excluded.box_slot, caught_area_id = excluded.caught_area_id, caught_cell_x = excluded.caught_cell_x, caught_cell_y = excluded.caught_cell_y, caught_category = excluded.caught_category, caught_game_day = excluded.caught_game_day;", [
		uid_str,
		dex_val,
		str(row.get("nickname", "")),
		int(row.get("level", 1)),
		int(row.get("exp", 0)),
		int(row.get("iv_hp", 0)),
		int(row.get("iv_atk", 0)),
		int(row.get("iv_def", 0)),
		int(row.get("iv_spa", 0)),
		int(row.get("iv_spd", 0)),
		int(row.get("iv_spe", 0)),
		int(row.get("ev_hp", 0)),
		int(row.get("ev_atk", 0)),
		int(row.get("ev_def", 0)),
		int(row.get("ev_spa", 0)),
		int(row.get("ev_spd", 0)),
		int(row.get("ev_spe", 0)),
		int(row.get("original_nature", 0)),
		int(row.get("mint_nature", -1)),
		int(row.get("ability_id", 0)),
		int(row.get("ability_slot", 0)),
		int(row.get("gender", 0)),
		int(row.get("is_shiny", 0)),
		int(row.get("personality_bit", 0)),
		str(row.get("moves_json", "[]")),
		int(row.get("current_hp", 1)),
		int(row.get("status", 0)),
		int(row.get("sleep_turns", 0)),
		int(row.get("stamina", 100)),
		int(row.get("friendship", 70)),
		int(row.get("held_item_id", 0)),
		int(row.get("recoil_damage_taken", 0)),
		str(row.get("used_move_counts_json", "{}")),
		int(row.get("ball_item_id", 4)),
		str(row.get("location", "party")),
		int(row.get("box_index", -1)),
		int(row.get("box_slot", -1)),
		str(row.get("caught_area_id", "")),
		int(row.get("caught_cell_x", 0)),
		int(row.get("caught_cell_y", 0)),
		str(row.get("caught_category", "")),
		int(row.get("caught_game_day", 0)),
	])

func get_pokemon_row(uid: String) -> Dictionary:
	if _db == null or uid.is_empty():
		return {}
	var rows: Array = _rows("SELECT uid, dex, nickname, level, exp, iv_hp, iv_atk, iv_def, iv_spa, iv_spd, iv_spe, ev_hp, ev_atk, ev_def, ev_spa, ev_spd, ev_spe, original_nature, mint_nature, ability_id, ability_slot, gender, is_shiny, personality_bit, moves_json, current_hp, status, sleep_turns, stamina, friendship, held_item_id, recoil_damage_taken, used_move_counts_json, ball_item_id, location, box_index, box_slot, caught_area_id, caught_cell_x, caught_cell_y, caught_category, caught_game_day FROM pokemon_instance WHERE uid = ?;", [uid])
	return rows[0] if not rows.is_empty() else {}

func load_pokemon_instance(uid: String) -> RefCounted:
	var row: Dictionary = get_pokemon_row(uid)
	if row.is_empty():
		return null
	return PokemonInstanceRef.from_db_row(row)

func delete_pokemon_instance(uid: String) -> bool:
	last_error = ""
	if _db == null or uid.is_empty():
		return false
	return _q("DELETE FROM pokemon_instance WHERE uid = ?;", [uid])

func get_party_uids() -> Array[String]:
	var out: Array[String] = []
	if _db == null:
		return out
	var rows: Array = _rows("SELECT pokemon_uid FROM party_slot ORDER BY slot ASC;")
	for r in rows:
		if r is Dictionary:
			out.append(str((r as Dictionary).get("pokemon_uid", "")))
	return out

func get_party() -> Array:
	var out: Array = []
	if _db == null:
		return out
	var rows: Array = _rows("SELECT p.uid, p.dex, p.nickname, p.level, p.exp, p.iv_hp, p.iv_atk, p.iv_def, p.iv_spa, p.iv_spd, p.iv_spe, p.ev_hp, p.ev_atk, p.ev_def, p.ev_spa, p.ev_spd, p.ev_spe, p.original_nature, p.mint_nature, p.ability_id, p.ability_slot, p.gender, p.is_shiny, p.personality_bit, p.moves_json, p.current_hp, p.status, p.sleep_turns, p.stamina, p.friendship, p.held_item_id, p.recoil_damage_taken, p.used_move_counts_json, p.ball_item_id, p.location, p.box_index, p.box_slot, p.caught_area_id, p.caught_cell_x, p.caught_cell_y, p.caught_category, p.caught_game_day FROM party_slot s JOIN pokemon_instance p ON p.uid = s.pokemon_uid ORDER BY s.slot ASC;")
	for r in rows:
		if r is Dictionary:
			out.append(PokemonInstanceRef.from_db_row(r as Dictionary))
	return out

func clear_party_slot(slot: int) -> bool:
	last_error = ""
	if _db == null or slot < 0 or slot > 5:
		return false
	return _q("DELETE FROM party_slot WHERE slot = ?;", [slot])

func set_party_slot(slot: int, pokemon_uid: String) -> bool:
	last_error = ""
	if _db == null or slot < 0 or slot > 5:
		return false
	var uid_str: String = pokemon_uid.strip_edges()
	if uid_str.is_empty():
		return clear_party_slot(slot)
	if get_pokemon_row(uid_str).is_empty():
		last_error = "pokemon_uid not found in pokemon_instance"
		return false
	var own_tx: bool = not _in_transaction
	if own_tx and not begin_transaction():
		return false
	var ok: bool = _q("DELETE FROM party_slot WHERE pokemon_uid = ? AND slot != ?;", [uid_str, slot])
	if ok:
		ok = _q("INSERT INTO party_slot (slot, pokemon_uid) VALUES (?, ?) ON CONFLICT(slot) DO UPDATE SET pokemon_uid = excluded.pokemon_uid;", [slot, uid_str])
	if ok:
		ok = _q("UPDATE pokemon_instance SET location = 'party', box_index = -1, box_slot = -1 WHERE uid = ?;", [uid_str])
	if own_tx:
		if ok:
			commit_transaction()
		else:
			rollback_transaction()
	return ok

func set_party_slots(uids: Array) -> bool:
	last_error = ""
	if _db == null or uids.size() > 6:
		return false
	var seen: Dictionary = {}
	var clean: Array[String] = []
	for u_v in uids:
		var u: String = str(u_v).strip_edges()
		if u.is_empty() or seen.has(u) or get_pokemon_row(u).is_empty():
			last_error = "invalid or duplicate pokemon_uid in party list"
			return false
		seen[u] = true
		clean.append(u)
	var own_tx: bool = not _in_transaction
	if own_tx and not begin_transaction():
		return false
	var ok: bool = _q("DELETE FROM party_slot;")
	for i in range(clean.size()):
		if not ok:
			break
		ok = _q("INSERT INTO party_slot (slot, pokemon_uid) VALUES (?, ?);", [i, clean[i]])
		if ok:
			ok = _q("UPDATE pokemon_instance SET location = 'party', box_index = -1, box_slot = -1 WHERE uid = ?;", [clean[i]])
	if own_tx:
		if ok:
			commit_transaction()
		else:
			rollback_transaction()
	return ok

func find_first_free_pc_slot() -> Dictionary:
	if _db == null:
		return {"ok": false, "box_index": -1, "box_slot": -1}
	var rows: Array = _rows("SELECT box_index, box_slot FROM pokemon_instance WHERE location = 'pc_box' AND box_index >= 0 AND box_slot >= 0;")
	var used: Dictionary = {}
	for r in rows:
		if r is Dictionary:
			var key: String = str(int((r as Dictionary).get("box_index", -1))) + ":" + str(int((r as Dictionary).get("box_slot", -1)))
			used[key] = true
	for bi in range(PC_BOX_COUNT):
		for bs in range(PC_BOX_SLOTS):
			var k: String = str(bi) + ":" + str(bs)
			if not used.has(k):
				return {"ok": true, "box_index": bi, "box_slot": bs}
	return {"ok": false, "box_index": -1, "box_slot": -1}

func set_pc_box_slot(box_index: int, box_slot: int, pokemon_uid: String) -> bool:
	last_error = ""
	var uid_str: String = pokemon_uid.strip_edges()
	if _db == null or uid_str.is_empty() or box_index < 0 or box_index >= PC_BOX_COUNT or box_slot < 0 or box_slot >= PC_BOX_SLOTS:
		return false
	if get_pokemon_row(uid_str).is_empty():
		last_error = "pokemon_uid not found in pokemon_instance"
		return false
	var occ: Array = _rows("SELECT uid FROM pokemon_instance WHERE location = 'pc_box' AND box_index = ? AND box_slot = ? AND uid != ?;", [box_index, box_slot, uid_str])
	if not occ.is_empty():
		last_error = "PC box slot already occupied"
		return false
	var own_tx: bool = not _in_transaction
	if own_tx and not begin_transaction():
		return false
	var ok: bool = _q("DELETE FROM party_slot WHERE pokemon_uid = ?;", [uid_str])
	if ok:
		ok = _q("UPDATE pokemon_instance SET location = 'pc_box', box_index = ?, box_slot = ? WHERE uid = ?;", [box_index, box_slot, uid_str])
	if own_tx:
		if ok:
			commit_transaction()
		else:
			rollback_transaction()
	return ok

func get_pc_box(box_index: int) -> Array:
	var out: Array = []
	if _db == null or box_index < 0 or box_index >= PC_BOX_COUNT:
		return out
	var rows: Array = _rows("SELECT uid, dex, nickname, level, exp, iv_hp, iv_atk, iv_def, iv_spa, iv_spd, iv_spe, ev_hp, ev_atk, ev_def, ev_spa, ev_spd, ev_spe, original_nature, mint_nature, ability_id, ability_slot, gender, is_shiny, personality_bit, moves_json, current_hp, status, sleep_turns, stamina, friendship, held_item_id, recoil_damage_taken, used_move_counts_json, ball_item_id, location, box_index, box_slot, caught_area_id, caught_cell_x, caught_cell_y, caught_category, caught_game_day FROM pokemon_instance WHERE location = 'pc_box' AND box_index = ? ORDER BY box_slot ASC;", [box_index])
	for r in rows:
		if r is Dictionary:
			out.append(PokemonInstanceRef.from_db_row(r as Dictionary))
	return out

func add_to_party_or_box(pokemon: Variant) -> Dictionary:
	last_error = ""
	if _db == null:
		return {"ok": false, "error": "database_not_open"}
	var row: Dictionary = _coerce_pokemon_row(pokemon)
	var uid_str: String = str(row.get("uid", "")).strip_edges()
	if uid_str.is_empty():
		return {"ok": false, "error": "empty_uid"}
	var own_tx: bool = not _in_transaction
	if own_tx and not begin_transaction():
		return {"ok": false, "error": last_error}
	if not save_pokemon_instance(pokemon):
		if own_tx:
			rollback_transaction()
		return {"ok": false, "error": last_error, "uid": uid_str}
	var taken_rows: Array = _rows("SELECT slot FROM party_slot ORDER BY slot ASC;")
	var taken: Dictionary = {}
	for r in taken_rows:
		if r is Dictionary:
			taken[int((r as Dictionary).get("slot", -1))] = true
	var free_party_slot: int = -1
	for s_idx in range(6):
		if not taken.has(s_idx):
			free_party_slot = s_idx
			break
	if free_party_slot >= 0:
		var ok_p: bool = set_party_slot(free_party_slot, uid_str)
		if own_tx:
			if ok_p:
				commit_transaction()
			else:
				rollback_transaction()
		if not ok_p:
			return {"ok": false, "error": last_error, "uid": uid_str}
		if pokemon is Object:
			(pokemon as Object).set("location", "party")
			(pokemon as Object).set("box_index", -1)
			(pokemon as Object).set("box_slot", -1)
		return {"ok": true, "location": "party", "slot": free_party_slot, "box_index": -1, "box_slot": -1, "uid": uid_str}
	var free_pc: Dictionary = find_first_free_pc_slot()
	if not bool(free_pc.get("ok", false)):
		if own_tx:
			rollback_transaction()
		return {"ok": false, "error": "party_and_boxes_full", "uid": uid_str}
	var bi: int = int(free_pc["box_index"])
	var bs: int = int(free_pc["box_slot"])
	var ok_b: bool = set_pc_box_slot(bi, bs, uid_str)
	if own_tx:
		if ok_b:
			commit_transaction()
		else:
			rollback_transaction()
	if not ok_b:
		return {"ok": false, "error": last_error, "uid": uid_str}
	if pokemon is Object:
		(pokemon as Object).set("location", "pc_box")
		(pokemon as Object).set("box_index", bi)
		(pokemon as Object).set("box_slot", bs)
	return {"ok": true, "location": "pc_box", "slot": -1, "box_index": bi, "box_slot": bs, "uid": uid_str}

func get_inventory_qty(item_id: int, pocket: int = -1) -> int:
	if _db == null or item_id <= 0:
		return 0
	var rows: Array = _rows("SELECT qty FROM inventory_item WHERE pocket = ? AND item_id = ?;", [pocket, item_id]) if pocket >= 0 else _rows("SELECT COALESCE(SUM(qty), 0) AS qty FROM inventory_item WHERE item_id = ?;", [item_id])
	return int((rows[0] as Dictionary).get("qty", 0)) if not rows.is_empty() else 0

func get_inventory_pocket(pocket: int) -> Array:
	if _db == null or pocket < 0:
		return []
	return _rows("SELECT pocket, item_id, qty FROM inventory_item WHERE pocket = ? ORDER BY item_id ASC;", [pocket])

func get_all_inventory() -> Array:
	if _db == null:
		return []
	return _rows("SELECT pocket, item_id, qty FROM inventory_item ORDER BY pocket ASC, item_id ASC;")

func set_inventory_item(pocket: int, item_id: int, qty: int) -> bool:
	last_error = ""
	if _db == null or pocket < 0 or item_id <= 0:
		return false
	if qty <= 0:
		return _q("DELETE FROM inventory_item WHERE pocket = ? AND item_id = ?;", [pocket, item_id])
	var clamped: int = mini(MAX_ITEM_STACK, qty)
	return _q("INSERT INTO inventory_item (pocket, item_id, qty) VALUES (?, ?, ?) ON CONFLICT(pocket, item_id) DO UPDATE SET qty = excluded.qty;", [pocket, item_id, clamped])

func add_inventory_item(pocket: int, item_id: int, delta: int = 1) -> int:
	last_error = ""
	if _db == null or pocket < 0 or item_id <= 0:
		return -1
	var cur: int = get_inventory_qty(item_id, pocket)
	var next_qty: int = clampi(cur + delta, 0, MAX_ITEM_STACK)
	if not set_inventory_item(pocket, item_id, next_qty):
		return -1
	return next_qty

func consume_inventory_item(item_id: int, amount: int = 1, pocket: int = -1) -> bool:
	last_error = ""
	if _db == null or item_id <= 0 or amount <= 0:
		return false
	var rows: Array = _rows("SELECT pocket, qty FROM inventory_item WHERE pocket = ? AND item_id = ?;", [pocket, item_id]) if pocket >= 0 else _rows("SELECT pocket, qty FROM inventory_item WHERE item_id = ? ORDER BY pocket ASC LIMIT 1;", [item_id])
	if rows.is_empty():
		return false
	var found_pocket: int = int((rows[0] as Dictionary).get("pocket", -1))
	var cur_qty: int = int((rows[0] as Dictionary).get("qty", 0))
	if cur_qty < amount:
		return false
	var rem: int = cur_qty - amount
	if rem <= 0:
		return _q("DELETE FROM inventory_item WHERE pocket = ? AND item_id = ?;", [found_pocket, item_id])
	return _q("UPDATE inventory_item SET qty = ? WHERE pocket = ? AND item_id = ?;", [rem, found_pocket, item_id])

func get_pokedex_entry(dex: int) -> Dictionary:
	if _db == null or dex < 1 or dex > 905:
		return {}
	var rows: Array = _rows("SELECT dex, seen, caught, defeated_legendary, first_caught_cell_x, first_caught_cell_y, first_caught_category, first_caught_game_day, search_level FROM pokedex_entry WHERE dex = ?;", [dex])
	return rows[0] if not rows.is_empty() else {}

func get_all_pokedex_entries() -> Array:
	if _db == null:
		return []
	return _rows("SELECT dex, seen, caught, defeated_legendary, first_caught_cell_x, first_caught_cell_y, first_caught_category, first_caught_game_day, search_level FROM pokedex_entry ORDER BY dex ASC;")

func get_pokedex_seen_count() -> int:
	if _db == null:
		return 0
	var rows: Array = _rows("SELECT COUNT(*) AS c FROM pokedex_entry WHERE seen = 1;")
	return int((rows[0] as Dictionary).get("c", 0)) if not rows.is_empty() else 0

func get_pokedex_caught_count() -> int:
	if _db == null:
		return 0
	var rows: Array = _rows("SELECT COUNT(*) AS c FROM pokedex_entry WHERE caught = 1;")
	return int((rows[0] as Dictionary).get("c", 0)) if not rows.is_empty() else 0

func mark_pokedex_seen(dex: int) -> bool:
	last_error = ""
	if _db == null or dex < 1 or dex > 905:
		return false
	return _q("INSERT INTO pokedex_entry (dex, seen) VALUES (?, 1) ON CONFLICT(dex) DO UPDATE SET seen = 1;", [dex])

func mark_pokedex_caught(dex: int, cell_x: int = 0, cell_y: int = 0, category: String = "", game_day: int = 0) -> bool:
	last_error = ""
	if _db == null or dex < 1 or dex > 905:
		return false
	return _q("INSERT INTO pokedex_entry (dex, seen, caught, first_caught_cell_x, first_caught_cell_y, first_caught_category, first_caught_game_day) VALUES (?, 1, 1, ?, ?, ?, ?) ON CONFLICT(dex) DO UPDATE SET seen = 1, caught = 1, first_caught_cell_x = CASE WHEN pokedex_entry.caught = 1 THEN pokedex_entry.first_caught_cell_x ELSE excluded.first_caught_cell_x END, first_caught_cell_y = CASE WHEN pokedex_entry.caught = 1 THEN pokedex_entry.first_caught_cell_y ELSE excluded.first_caught_cell_y END, first_caught_category = CASE WHEN pokedex_entry.caught = 1 THEN pokedex_entry.first_caught_category ELSE excluded.first_caught_category END, first_caught_game_day = CASE WHEN pokedex_entry.caught = 1 THEN pokedex_entry.first_caught_game_day ELSE excluded.first_caught_game_day END;", [
		dex, cell_x, cell_y, category, maxi(0, game_day),
	])

func mark_pokedex_defeated_legendary(dex: int) -> bool:
	last_error = ""
	if _db == null or dex < 1 or dex > 905:
		return false
	return _q("INSERT INTO pokedex_entry (dex, seen, defeated_legendary) VALUES (?, 1, 1) ON CONFLICT(dex) DO UPDATE SET seen = 1, defeated_legendary = 1;", [dex])

func get_battle_settings() -> Dictionary:
	if _db == null:
		return {}
	var rows: Array = _rows("SELECT id, difficulty, auto_run, has_keystone, field_effects_enabled, starter_chosen, starter_dex, last_repel_item_id, repel_steps_remaining FROM battle_settings WHERE id = 1;")
	return rows[0] if not rows.is_empty() else {}

func save_battle_settings(settings: Dictionary) -> bool:
	last_error = ""
	if _db == null:
		return false
	var cur: Dictionary = get_battle_settings()
	var diff_str: String = str(settings.get("difficulty", cur.get("difficulty", "standard"))).strip_edges().to_lower()
	if diff_str != "standard" and diff_str != "challenging" and diff_str != "hardcore":
		diff_str = "standard"
	var auto_run_val: int = _to_flag_int(settings["auto_run"], 0) if settings.has("auto_run") else int(cur.get("auto_run", 0))
	var keystone_val: int = _to_flag_int(settings["has_keystone"], 0) if settings.has("has_keystone") else int(cur.get("has_keystone", 0))
	var fe_val: int = _to_flag_int(settings["field_effects_enabled"], 1) if settings.has("field_effects_enabled") else int(cur.get("field_effects_enabled", 1))
	var sc_val: int = _to_flag_int(settings["starter_chosen"], 0) if settings.has("starter_chosen") else int(cur.get("starter_chosen", 0))
	var sd_val: int = clampi(int(settings["starter_dex"]) if settings.has("starter_dex") else int(cur.get("starter_dex", 0)), 0, 905)
	var repel_id: int = maxi(0, int(settings["last_repel_item_id"]) if settings.has("last_repel_item_id") else int(cur.get("last_repel_item_id", 0)))
	var repel_steps: int = maxi(0, int(settings["repel_steps_remaining"]) if settings.has("repel_steps_remaining") else int(cur.get("repel_steps_remaining", 0)))
	return _q("INSERT INTO battle_settings (id, difficulty, auto_run, has_keystone, field_effects_enabled, starter_chosen, starter_dex, last_repel_item_id, repel_steps_remaining) VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET difficulty = excluded.difficulty, auto_run = excluded.auto_run, has_keystone = excluded.has_keystone, field_effects_enabled = excluded.field_effects_enabled, starter_chosen = excluded.starter_chosen, starter_dex = excluded.starter_dex, last_repel_item_id = excluded.last_repel_item_id, repel_steps_remaining = excluded.repel_steps_remaining;", [
		diff_str, auto_run_val, keystone_val, fe_val, sc_val, sd_val, repel_id, repel_steps,
	])

func set_auto_run_enabled(enabled: bool) -> bool:
	return save_battle_settings({"auto_run": 1 if enabled else 0})

func set_battle_setting_repel(last_repel_item_id: int, repel_steps_remaining: int) -> bool:
	return save_battle_settings({
		"last_repel_item_id": maxi(0, last_repel_item_id),
		"repel_steps_remaining": maxi(0, repel_steps_remaining),
	})

# --- Migration 9: Cleared street Pokemon & Pokedex search level (Decisions 96B & 97A) ---

func _apply_migration_9() -> bool:
	var cols: Array = _rows("PRAGMA table_info(pokedex_entry);")
	var existing: Dictionary = {}
	for col in cols:
		if col is Dictionary:
			existing[str((col as Dictionary).get("name", ""))] = true
	if not existing.has("search_level"):
		if not _q("ALTER TABLE pokedex_entry ADD COLUMN search_level INTEGER NOT NULL DEFAULT 0;"):
			return false
	return true

static func make_street_key(area_id: String, tile_x: int, tile_y: int) -> String:
	var clean_area: String = area_id.strip_edges()
	if clean_area.is_empty() or tile_x < 0 or tile_y < 0:
		return ""
	return "%s@%d,%d" % [clean_area, tile_x, tile_y]

func mark_street_pokemon_cleared(street_key: String, area_id: String, cleared_game_day: int = 0) -> bool:
	last_error = ""
	var clean_key: String = street_key.strip_edges()
	var clean_area: String = area_id.strip_edges()
	if _db == null or clean_key.is_empty() or clean_area.is_empty():
		return false
	return _q("INSERT OR IGNORE INTO cleared_street_pokemon (street_key, area_id, cleared_game_day) VALUES (?, ?, ?);", [
		clean_key, clean_area, maxi(0, cleared_game_day),
	])

func is_street_pokemon_cleared(street_key: String) -> bool:
	var clean_key: String = street_key.strip_edges()
	if _db == null or clean_key.is_empty():
		return false
	var rows: Array = _rows("SELECT 1 FROM cleared_street_pokemon WHERE street_key = ?;", [clean_key])
	return not rows.is_empty()

func get_cleared_street_pokemon_for_area(area_id: String) -> Array[String]:
	var out: Array[String] = []
	var clean_area: String = area_id.strip_edges()
	if _db == null or clean_area.is_empty():
		return out
	var rows: Array = _rows("SELECT street_key FROM cleared_street_pokemon WHERE area_id = ? ORDER BY street_key ASC;", [clean_area])
	for r in rows:
		if r is Dictionary:
			out.append(str((r as Dictionary).get("street_key", "")))
	return out

func get_pokedex_search_level(dex_id: int) -> int:
	if _db == null or dex_id < 1 or dex_id > 905:
		return 0
	var rows: Array = _rows("SELECT search_level FROM pokedex_entry WHERE dex = ?;", [dex_id])
	if rows.is_empty():
		return 0
	return clampi(int((rows[0] as Dictionary).get("search_level", 0)), 0, MAX_SEARCH_LEVEL)

func set_pokedex_search_level(dex_id: int, level: int) -> bool:
	last_error = ""
	if _db == null or dex_id < 1 or dex_id > 905:
		return false
	var clamped: int = clampi(level, 0, MAX_SEARCH_LEVEL)
	return _q("INSERT INTO pokedex_entry (dex, search_level) VALUES (?, ?) ON CONFLICT(dex) DO UPDATE SET search_level = excluded.search_level;", [dex_id, clamped])

func increment_pokedex_search_level(dex_id: int, delta: int = 1) -> int:
	last_error = ""
	if _db == null or dex_id < 1 or dex_id > 905:
		return 0
	var cur: int = get_pokedex_search_level(dex_id)
	var next_level: int = clampi(cur + delta, 0, MAX_SEARCH_LEVEL)
	if not set_pokedex_search_level(dex_id, next_level):
		return cur
	return next_level

# --- Migration 10: Exploration, interiors, quests, journal, familiarity, bag cache, garden & trip progress (Decision 124) ---

const MIGRATION_10_STATEMENTS: Array[String] = [
	"CREATE TABLE IF NOT EXISTS site_search_state (site_key TEXT PRIMARY KEY, area_id TEXT NOT NULL, category TEXT NOT NULL, state INTEGER NOT NULL DEFAULT 0, search_count INTEGER NOT NULL DEFAULT 0, last_search_day INTEGER NOT NULL DEFAULT 0);",
	"CREATE INDEX IF NOT EXISTS idx_site_search_area ON site_search_state(area_id);",
	"CREATE TABLE IF NOT EXISTS cleared_interior (interior_id TEXT PRIMARY KEY, place_id TEXT NOT NULL, cleared_game_day INTEGER NOT NULL, capstone_stamp_id INTEGER NOT NULL DEFAULT 0);",
	"CREATE TABLE IF NOT EXISTS quest_state (quest_id TEXT PRIMARY KEY, status TEXT NOT NULL DEFAULT 'locked', step_index INTEGER NOT NULL DEFAULT 0, progress_json TEXT NOT NULL DEFAULT '{}', accepted_game_day INTEGER NOT NULL DEFAULT 0, completed_game_day INTEGER NOT NULL DEFAULT 0);",
	"CREATE TABLE IF NOT EXISTS journal_log (entry_id TEXT PRIMARY KEY, kind TEXT NOT NULL, place_id TEXT NOT NULL DEFAULT '', collected_game_day INTEGER NOT NULL);",
	"CREATE TABLE IF NOT EXISTS key_item_flag (flag_key TEXT PRIMARY KEY, value_int INTEGER NOT NULL DEFAULT 1, acquired_game_day INTEGER NOT NULL DEFAULT 0);",
	"CREATE TABLE IF NOT EXISTS place_familiarity (place_id TEXT NOT NULL, game_day INTEGER NOT NULL, PRIMARY KEY (place_id, game_day));",
	"CREATE TABLE IF NOT EXISTS bag_cache (id INTEGER PRIMARY KEY CHECK (id = 1), place_id TEXT NOT NULL, area_id TEXT NOT NULL, interior_id TEXT NOT NULL DEFAULT '', tile_x INTEGER NOT NULL, tile_y INTEGER NOT NULL, dropped_game_day INTEGER NOT NULL, items_json TEXT NOT NULL DEFAULT '[]');",
	"CREATE TABLE IF NOT EXISTS garden_plot (plot_index INTEGER PRIMARY KEY, berry_item_id INTEGER NOT NULL DEFAULT 0, planted_game_day INTEGER NOT NULL DEFAULT 0, growth_days_required INTEGER NOT NULL DEFAULT 0, water_count INTEGER NOT NULL DEFAULT 0, last_watered_day INTEGER NOT NULL DEFAULT 0);",
	"CREATE TABLE IF NOT EXISTS waypost_bed_rest (place_id TEXT NOT NULL, game_day INTEGER NOT NULL, PRIMARY KEY (place_id, game_day));",
	"CREATE TABLE IF NOT EXISTS trip_progress (id INTEGER PRIMARY KEY CHECK (id = 1), main_quests_this_trip INTEGER NOT NULL DEFAULT 0, trip_start_game_day INTEGER NOT NULL DEFAULT 0);"
]

func _migrate_v9_to_v10() -> bool:
	for stmt in MIGRATION_10_STATEMENTS:
		if not _q(stmt):
			return false
	return true

# 1. site_search_state
func get_site_search_state(site_key: String) -> Dictionary:
	var clean_key: String = site_key.strip_edges()
	if _db == null or clean_key.is_empty():
		return {}
	var rows: Array = _rows("SELECT site_key, area_id, category, state, search_count, last_search_day FROM site_search_state WHERE site_key = ?;", [clean_key])
	return rows[0] if not rows.is_empty() else {}

func get_site_search_states_in_area(area_id: String) -> Array:
	var clean_area: String = area_id.strip_edges()
	if _db == null or clean_area.is_empty():
		return []
	return _rows("SELECT site_key, area_id, category, state, search_count, last_search_day FROM site_search_state WHERE area_id = ? ORDER BY site_key ASC;", [clean_area])

func upsert_site_search_state(site_key: String, area_id: String, category: String, state: int, search_count: int, last_search_day: int) -> bool:
	last_error = ""
	var clean_key: String = site_key.strip_edges()
	var clean_area: String = area_id.strip_edges()
	var clean_cat: String = category.strip_edges().to_lower()
	if _db == null or clean_key.is_empty() or clean_area.is_empty() or clean_cat.is_empty():
		return false
	return _q("INSERT INTO site_search_state (site_key, area_id, category, state, search_count, last_search_day) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT(site_key) DO UPDATE SET area_id = excluded.area_id, category = excluded.category, state = excluded.state, search_count = excluded.search_count, last_search_day = excluded.last_search_day;", [
		clean_key, clean_area, clean_cat, clampi(state, 0, 3), maxi(0, search_count), maxi(0, last_search_day),
	])

func clear_site_search_state(site_key: String) -> bool:
	last_error = ""
	var clean_key: String = site_key.strip_edges()
	if _db == null or clean_key.is_empty():
		return false
	return _q("DELETE FROM site_search_state WHERE site_key = ?;", [clean_key])

# 2. cleared_interior
func is_interior_cleared(interior_id: String) -> bool:
	var clean_id: String = interior_id.strip_edges()
	if _db == null or clean_id.is_empty():
		return false
	var rows: Array = _rows("SELECT 1 FROM cleared_interior WHERE interior_id = ?;", [clean_id])
	return not rows.is_empty()

func get_cleared_interior(interior_id: String) -> Dictionary:
	var clean_id: String = interior_id.strip_edges()
	if _db == null or clean_id.is_empty():
		return {}
	var rows: Array = _rows("SELECT interior_id, place_id, cleared_game_day, capstone_stamp_id FROM cleared_interior WHERE interior_id = ?;", [clean_id])
	return rows[0] if not rows.is_empty() else {}

func get_cleared_interiors_for_place(place_id: String = "") -> Array:
	if _db == null:
		return []
	var clean_place: String = place_id.strip_edges()
	if clean_place.is_empty():
		return _rows("SELECT interior_id, place_id, cleared_game_day, capstone_stamp_id FROM cleared_interior ORDER BY interior_id ASC;")
	return _rows("SELECT interior_id, place_id, cleared_game_day, capstone_stamp_id FROM cleared_interior WHERE place_id = ? ORDER BY interior_id ASC;", [clean_place])

func mark_interior_cleared(interior_id: String, place_id: String, cleared_game_day: int, capstone_stamp_id: int = 0) -> bool:
	last_error = ""
	var clean_id: String = interior_id.strip_edges()
	var clean_place: String = place_id.strip_edges()
	if _db == null or clean_id.is_empty() or clean_place.is_empty():
		return false
	return _q("INSERT OR IGNORE INTO cleared_interior (interior_id, place_id, cleared_game_day, capstone_stamp_id) VALUES (?, ?, ?, ?);", [
		clean_id, clean_place, maxi(0, cleared_game_day), maxi(0, capstone_stamp_id),
	])

func clear_cleared_interior(interior_id: String) -> bool:
	last_error = ""
	var clean_id: String = interior_id.strip_edges()
	if _db == null or clean_id.is_empty():
		return false
	return _q("DELETE FROM cleared_interior WHERE interior_id = ?;", [clean_id])

# 3. quest_state
func get_quest_state(quest_id: String) -> Dictionary:
	var clean_id: String = quest_id.strip_edges()
	if _db == null or clean_id.is_empty():
		return {}
	var rows: Array = _rows("SELECT quest_id, status, step_index, progress_json, accepted_game_day, completed_game_day FROM quest_state WHERE quest_id = ?;", [clean_id])
	return rows[0] if not rows.is_empty() else {}

func get_all_quest_states(status_filter: String = "") -> Array:
	if _db == null:
		return []
	var clean_status: String = status_filter.strip_edges().to_lower()
	if clean_status.is_empty():
		return _rows("SELECT quest_id, status, step_index, progress_json, accepted_game_day, completed_game_day FROM quest_state ORDER BY quest_id ASC;")
	if clean_status != "locked" and clean_status != "available" and clean_status != "active" and clean_status != "completed":
		return []
	return _rows("SELECT quest_id, status, step_index, progress_json, accepted_game_day, completed_game_day FROM quest_state WHERE status = ? ORDER BY quest_id ASC;", [clean_status])

func upsert_quest_state(quest_id: String, status: String, step_index: int = 0, progress_json: String = "{}", accepted_game_day: int = 0, completed_game_day: int = 0) -> bool:
	last_error = ""
	var clean_id: String = quest_id.strip_edges()
	var clean_status: String = status.strip_edges().to_lower()
	if _db == null or clean_id.is_empty():
		return false
	if clean_status != "locked" and clean_status != "available" and clean_status != "active" and clean_status != "completed":
		last_error = "invalid quest status"
		return false
	var prog_str: String = progress_json if not progress_json.strip_edges().is_empty() else "{}"
	return _q("INSERT INTO quest_state (quest_id, status, step_index, progress_json, accepted_game_day, completed_game_day) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT(quest_id) DO UPDATE SET status = excluded.status, step_index = excluded.step_index, progress_json = excluded.progress_json, accepted_game_day = excluded.accepted_game_day, completed_game_day = excluded.completed_game_day;", [
		clean_id, clean_status, maxi(0, step_index), prog_str, maxi(0, accepted_game_day), maxi(0, completed_game_day),
	])

func clear_quest_state(quest_id: String) -> bool:
	last_error = ""
	var clean_id: String = quest_id.strip_edges()
	if _db == null or clean_id.is_empty():
		return false
	return _q("DELETE FROM quest_state WHERE quest_id = ?;", [clean_id])

# 4. journal_log
func has_journal_log(entry_id: String) -> bool:
	var clean_id: String = entry_id.strip_edges()
	if _db == null or clean_id.is_empty():
		return false
	var rows: Array = _rows("SELECT 1 FROM journal_log WHERE entry_id = ?;", [clean_id])
	return not rows.is_empty()

func get_journal_log(entry_id: String) -> Dictionary:
	var clean_id: String = entry_id.strip_edges()
	if _db == null or clean_id.is_empty():
		return {}
	var rows: Array = _rows("SELECT entry_id, kind, place_id, collected_game_day FROM journal_log WHERE entry_id = ?;", [clean_id])
	return rows[0] if not rows.is_empty() else {}

func get_journal_logs(kind: String = "", place_id: String = "") -> Array:
	if _db == null:
		return []
	var clean_kind: String = kind.strip_edges().to_lower()
	var clean_place: String = place_id.strip_edges()
	if not clean_kind.is_empty() and clean_kind != "calder_log" and clean_kind != "postcard":
		return []
	if clean_kind.is_empty() and clean_place.is_empty():
		return _rows("SELECT entry_id, kind, place_id, collected_game_day FROM journal_log ORDER BY collected_game_day ASC, entry_id ASC;")
	if not clean_kind.is_empty() and clean_place.is_empty():
		return _rows("SELECT entry_id, kind, place_id, collected_game_day FROM journal_log WHERE kind = ? ORDER BY collected_game_day ASC, entry_id ASC;", [clean_kind])
	if clean_kind.is_empty() and not clean_place.is_empty():
		return _rows("SELECT entry_id, kind, place_id, collected_game_day FROM journal_log WHERE place_id = ? ORDER BY collected_game_day ASC, entry_id ASC;", [clean_place])
	return _rows("SELECT entry_id, kind, place_id, collected_game_day FROM journal_log WHERE kind = ? AND place_id = ? ORDER BY collected_game_day ASC, entry_id ASC;", [clean_kind, clean_place])

func add_journal_log(entry_id: String, kind: String, place_id: String, collected_game_day: int) -> bool:
	last_error = ""
	var clean_id: String = entry_id.strip_edges()
	var clean_kind: String = kind.strip_edges().to_lower()
	var clean_place: String = place_id.strip_edges()
	if _db == null or clean_id.is_empty():
		return false
	if clean_kind != "calder_log" and clean_kind != "postcard":
		last_error = "invalid journal_log kind"
		return false
	return _q("INSERT OR IGNORE INTO journal_log (entry_id, kind, place_id, collected_game_day) VALUES (?, ?, ?, ?);", [
		clean_id, clean_kind, clean_place, maxi(0, collected_game_day),
	])

func clear_journal_log(entry_id: String) -> bool:
	last_error = ""
	var clean_id: String = entry_id.strip_edges()
	if _db == null or clean_id.is_empty():
		return false
	return _q("DELETE FROM journal_log WHERE entry_id = ?;", [clean_id])

# 5. key_item_flag
func has_key_item_flag(flag_key: String) -> bool:
	var clean_key: String = flag_key.strip_edges()
	if _db == null or clean_key.is_empty():
		return false
	var rows: Array = _rows("SELECT value_int FROM key_item_flag WHERE flag_key = ?;", [clean_key])
	return not rows.is_empty() and int((rows[0] as Dictionary).get("value_int", 0)) != 0

func get_key_item_flag(flag_key: String) -> Dictionary:
	var clean_key: String = flag_key.strip_edges()
	if _db == null or clean_key.is_empty():
		return {}
	var rows: Array = _rows("SELECT flag_key, value_int, acquired_game_day FROM key_item_flag WHERE flag_key = ?;", [clean_key])
	return rows[0] if not rows.is_empty() else {}

func get_key_item_flag_value(flag_key: String, default_val: int = 0) -> int:
	var row: Dictionary = get_key_item_flag(flag_key)
	if row.is_empty():
		return default_val
	return int(row.get("value_int", default_val))

func get_all_key_item_flags() -> Array:
	if _db == null:
		return []
	return _rows("SELECT flag_key, value_int, acquired_game_day FROM key_item_flag ORDER BY flag_key ASC;")

func set_key_item_flag(flag_key: String, value_int: int = 1, acquired_game_day: int = 0) -> bool:
	last_error = ""
	var clean_key: String = flag_key.strip_edges()
	if _db == null or clean_key.is_empty():
		return false
	return _q("INSERT INTO key_item_flag (flag_key, value_int, acquired_game_day) VALUES (?, ?, ?) ON CONFLICT(flag_key) DO UPDATE SET value_int = excluded.value_int, acquired_game_day = CASE WHEN key_item_flag.acquired_game_day > 0 THEN key_item_flag.acquired_game_day ELSE excluded.acquired_game_day END;", [
		clean_key, value_int, maxi(0, acquired_game_day),
	])

func clear_key_item_flag(flag_key: String) -> bool:
	last_error = ""
	var clean_key: String = flag_key.strip_edges()
	if _db == null or clean_key.is_empty():
		return false
	return _q("DELETE FROM key_item_flag WHERE flag_key = ?;", [clean_key])

# 6. place_familiarity
func record_place_familiarity_day(place_id: String, game_day: int) -> bool:
	last_error = ""
	var clean_place: String = place_id.strip_edges()
	if _db == null or clean_place.is_empty() or game_day < 0:
		return false
	return _q("INSERT OR IGNORE INTO place_familiarity (place_id, game_day) VALUES (?, ?);", [clean_place, game_day])

func get_place_familiarity_days(place_id: String) -> int:
	var clean_place: String = place_id.strip_edges()
	if _db == null or clean_place.is_empty():
		return 0
	var rows: Array = _rows("SELECT COUNT(*) AS c FROM place_familiarity WHERE place_id = ?;", [clean_place])
	return int((rows[0] as Dictionary).get("c", 0)) if not rows.is_empty() else 0

func get_place_familiarity_day_list(place_id: String) -> Array[int]:
	var out: Array[int] = []
	var clean_place: String = place_id.strip_edges()
	if _db == null or clean_place.is_empty():
		return out
	var rows: Array = _rows("SELECT game_day FROM place_familiarity WHERE place_id = ? ORDER BY game_day ASC;", [clean_place])
	for r in rows:
		if r is Dictionary:
			out.append(int((r as Dictionary).get("game_day", 0)))
	return out

func clear_place_familiarity(place_id: String) -> bool:
	last_error = ""
	var clean_place: String = place_id.strip_edges()
	if _db == null or clean_place.is_empty():
		return false
	return _q("DELETE FROM place_familiarity WHERE place_id = ?;", [clean_place])

# 7. bag_cache (singleton id = 1; stacks capped at MAX_ITEM_STACK = 999)
static func _sanitize_bag_cache_items(raw_items: Variant) -> Dictionary:
	var arr: Array = []
	if raw_items == null:
		arr = []
	elif raw_items is String:
		var trimmed: String = (raw_items as String).strip_edges()
		if trimmed.is_empty():
			arr = []
		else:
			var parsed: Variant = JSON.parse_string(trimmed)
			if typeof(parsed) != TYPE_ARRAY:
				return {"ok": false, "items": []}
			arr = parsed as Array
	elif raw_items is Array:
		arr = raw_items as Array
	else:
		return {"ok": false, "items": []}
	var merged: Dictionary = {}
	for entry in arr:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var iid: int = int(d.get("item_id", 0))
		var pid: int = int(d.get("pocket_id", d.get("pocket", -1)))
		var qty_val: int = int(d.get("qty", 0))
		if iid <= 0 or pid < 0 or qty_val <= 0:
			continue
		var k: String = str(pid) + ":" + str(iid)
		var prev: Dictionary = merged.get(k, {"item_id": iid, "pocket_id": pid, "qty": 0})
		prev["qty"] = mini(MAX_ITEM_STACK, int(prev["qty"]) + qty_val)
		merged[k] = prev
	var clean: Array = merged.values()
	clean.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ai: int = int(a["item_id"])
		var bi: int = int(b["item_id"])
		if ai != bi:
			return ai < bi
		return int(a["pocket_id"]) < int(b["pocket_id"])
	)
	return {"ok": true, "items": clean}

func get_bag_cache() -> Dictionary:
	if _db == null:
		return {}
	var rows: Array = _rows("SELECT id, place_id, area_id, interior_id, tile_x, tile_y, dropped_game_day, items_json FROM bag_cache WHERE id = 1;")
	return rows[0] if not rows.is_empty() else {}

func save_bag_cache(cache: Dictionary) -> bool:
	last_error = ""
	if _db == null:
		return false
	var clean_place: String = str(cache.get("place_id", "")).strip_edges()
	var clean_area: String = str(cache.get("area_id", "")).strip_edges()
	var clean_interior: String = str(cache.get("interior_id", "")).strip_edges()
	if clean_place.is_empty() or clean_area.is_empty():
		return false
	var raw_items: Variant = cache["items"] if cache.has("items") else cache.get("items_json", [])
	var sanitized: Dictionary = _sanitize_bag_cache_items(raw_items)
	if not bool(sanitized.get("ok", false)):
		last_error = "invalid bag_cache items_json"
		return false
	var items_str: String = JSON.stringify(sanitized["items"], "", true)
	return _q("INSERT INTO bag_cache (id, place_id, area_id, interior_id, tile_x, tile_y, dropped_game_day, items_json) VALUES (1, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET place_id = excluded.place_id, area_id = excluded.area_id, interior_id = excluded.interior_id, tile_x = excluded.tile_x, tile_y = excluded.tile_y, dropped_game_day = excluded.dropped_game_day, items_json = excluded.items_json;", [
		clean_place,
		clean_area,
		clean_interior,
		int(cache.get("tile_x", 0)),
		int(cache.get("tile_y", 0)),
		maxi(0, int(cache.get("dropped_game_day", 0))),
		items_str,
	])

func clear_bag_cache() -> bool:
	last_error = ""
	if _db == null:
		return false
	return _q("DELETE FROM bag_cache WHERE id = 1;")

# 8. garden_plot (0..7 in Phase 7; 8..9 reserved for Phase 8 Anchor perk)
func get_garden_plot(plot_index: int) -> Dictionary:
	if _db == null or plot_index < 0 or plot_index > 9:
		return {}
	var rows: Array = _rows("SELECT plot_index, berry_item_id, planted_game_day, growth_days_required, water_count, last_watered_day FROM garden_plot WHERE plot_index = ?;", [plot_index])
	return rows[0] if not rows.is_empty() else {}

func get_all_garden_plots() -> Array:
	if _db == null:
		return []
	return _rows("SELECT plot_index, berry_item_id, planted_game_day, growth_days_required, water_count, last_watered_day FROM garden_plot ORDER BY plot_index ASC;")

func upsert_garden_plot(plot_index: int, berry_item_id: int, planted_game_day: int, growth_days_required: int, water_count: int = 0, last_watered_day: int = 0) -> bool:
	last_error = ""
	if _db == null or plot_index < 0 or plot_index > 9:
		return false
	return _q("INSERT INTO garden_plot (plot_index, berry_item_id, planted_game_day, growth_days_required, water_count, last_watered_day) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT(plot_index) DO UPDATE SET berry_item_id = excluded.berry_item_id, planted_game_day = excluded.planted_game_day, growth_days_required = excluded.growth_days_required, water_count = excluded.water_count, last_watered_day = excluded.last_watered_day;", [
		plot_index, maxi(0, berry_item_id), maxi(0, planted_game_day), maxi(0, growth_days_required), maxi(0, water_count), maxi(0, last_watered_day),
	])

func clear_garden_plot(plot_index: int) -> bool:
	last_error = ""
	if _db == null or plot_index < 0 or plot_index > 9:
		return false
	return _q("DELETE FROM garden_plot WHERE plot_index = ?;", [plot_index])

# 9. waypost_bed_rest
func has_waypost_bed_rested(place_id: String, game_day: int) -> bool:
	var clean_place: String = place_id.strip_edges()
	if _db == null or clean_place.is_empty() or game_day < 0:
		return false
	var rows: Array = _rows("SELECT 1 FROM waypost_bed_rest WHERE place_id = ? AND game_day = ?;", [clean_place, game_day])
	return not rows.is_empty()

func record_waypost_bed_rest(place_id: String, game_day: int) -> bool:
	last_error = ""
	var clean_place: String = place_id.strip_edges()
	if _db == null or clean_place.is_empty() or game_day < 0:
		return false
	return _q("INSERT OR IGNORE INTO waypost_bed_rest (place_id, game_day) VALUES (?, ?);", [clean_place, game_day])

func get_waypost_bed_rest_days(place_id: String) -> Array[int]:
	var out: Array[int] = []
	var clean_place: String = place_id.strip_edges()
	if _db == null or clean_place.is_empty():
		return out
	var rows: Array = _rows("SELECT game_day FROM waypost_bed_rest WHERE place_id = ? ORDER BY game_day ASC;", [clean_place])
	for r in rows:
		if r is Dictionary:
			out.append(int((r as Dictionary).get("game_day", 0)))
	return out

func clear_waypost_bed_rest(place_id: String, game_day: int = -1) -> bool:
	last_error = ""
	var clean_place: String = place_id.strip_edges()
	if _db == null or clean_place.is_empty():
		return false
	if game_day >= 0:
		return _q("DELETE FROM waypost_bed_rest WHERE place_id = ? AND game_day = ?;", [clean_place, game_day])
	return _q("DELETE FROM waypost_bed_rest WHERE place_id = ?;", [clean_place])

# 10. trip_progress (singleton id = 1)
func get_trip_progress() -> Dictionary:
	if _db == null:
		return {}
	var rows: Array = _rows("SELECT id, main_quests_this_trip, trip_start_game_day FROM trip_progress WHERE id = 1;")
	return rows[0] if not rows.is_empty() else {}

func set_trip_progress(main_quests_this_trip: int, trip_start_game_day: int = 0) -> bool:
	last_error = ""
	if _db == null:
		return false
	return _q("INSERT INTO trip_progress (id, main_quests_this_trip, trip_start_game_day) VALUES (1, ?, ?) ON CONFLICT(id) DO UPDATE SET main_quests_this_trip = excluded.main_quests_this_trip, trip_start_game_day = excluded.trip_start_game_day;", [
		maxi(0, main_quests_this_trip), maxi(0, trip_start_game_day),
	])

func increment_trip_main_quests(current_game_day: int = 0) -> int:
	last_error = ""
	if _db == null:
		return -1
	var cur: Dictionary = get_trip_progress()
	var next_count: int = maxi(0, int(cur.get("main_quests_this_trip", 0))) + 1
	var cur_start: int = int(cur.get("trip_start_game_day", 0))
	var start_day: int = cur_start if (not cur.is_empty() and cur_start > 0) else maxi(0, current_game_day)
	if not set_trip_progress(next_count, start_day):
		return -1
	return next_count

func clear_trip_progress() -> bool:
	last_error = ""
	if _db == null:
		return false
	return _q("DELETE FROM trip_progress WHERE id = 1;")

func close() -> void:
	if _db != null:
		_db.close_db()
		_db = null
	_in_transaction = false
