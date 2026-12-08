extends Node

# Unit & Integration Tests for Slice 14 (Item 120: Migration 8 & Wild Battle Persistence).
# 100% CI-safe (synthetic lookups only; zero ROM / data-pack dependency; zero Nintendo names).
# Covers: Migration 7->8 round trip & Golden Invariant 2 (0 REAL cols, non_null_real_count=0),
# full CRUD save/close/reopen/reload across all 5 tables, pre-start saved-creature battler contract
# (SwitchIn speed order, item 134 entry cure, abilities #95/#62, sleep_turns, fainted lead, PP cap,
# gender), Walker's Keystone Mega gate, headless wild battles (fight+catch & fight+KO->EXP/EV/stamina),
# and auto_run + repel settings persistence without altering PlayerWalker default auto_run == false.

const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const BattleAIRef := preload("res://battle/ai.gd")
const CatchRef := preload("res://battle/catch.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const RepelRef := preload("res://encounters/repel_service.gd")
const PlayerWalkerRef := preload("res://world/player_walker.gd")

const MIG_DB_PATH: String = "user://test/item120_mig/mig.db"
const CRUD_DB_PATH: String = "user://test/item120_crud/crud.db"
const WILD_DB_PATH: String = "user://test/item120_wild/wild.db"
const NEW_TABLES_COL_COUNTS: Dictionary = {
	"pokemon_instance": 42,
	"party_slot": 2,
	"inventory_item": 3,
	"pokedex_entry": 9,
	"battle_settings": 9,
	"cleared_street_pokemon": 3,
	"site_search_state": 6,
	"cleared_interior": 4,
	"quest_state": 6,
	"journal_log": 4,
	"key_item_flag": 3,
	"place_familiarity": 2,
	"bag_cache": 8,
	"garden_plot": 6,
	"waypost_bed_rest": 2,
	"trip_progress": 3,
}

var _sp_ovr: Dictionary = {}


func _synth_sp(dex: int) -> Dictionary:
	var c: Dictionary = _sp_ovr.get(dex, {})
	var b := {
		"hp": int(c.get("hp", 80)), "atk": int(c.get("atk", 80)), "def": int(c.get("def", 80)),
		"spa": int(c.get("spa", 80)), "spd": int(c.get("spd", 80)), "spe": int(c.get("spe", 80)),
	}
	var out := {
		"dex": int(c.get("dex", dex)), "base_stats": b, "types": c.get("types", ["normal"]),
		"abilities": c.get("abilities", [35]), "catch_rate": int(c.get("catch_rate", 190)),
		"weight_hg": int(c.get("weight_hg", 500)), "base_exp": int(c.get("base_exp", 62)),
		"growth_rate_id": int(c.get("growth_rate_id", 2)), "gender_rate": int(c.get("gender_rate", 4)),
		"base_happiness": int(c.get("base_happiness", 70)), "ev_yield": c.get("ev_yield", {"spa": 1}),
	}
	if c.has("mega_forms"):
		out["mega_forms"] = c["mega_forms"]
	return out


func _synth_mv(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		85: return {"id": 85, "effect_type": "Move", "type": "electric", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		150: return {"id": 150, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}
		247: return {"id": 247, "effect_type": "Move", "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		525: return {"id": 525, "effect_type": "Move", "type": "dragon", "damage_class": "physical", "power": 60, "accuracy": 90, "pp": 10, "priority": -6, "target": "normal", "flags": ["contact", "protect"], "force_switch": true, "meta": {"crit_rate": 0}}
		9210: return {"id": 9210, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 20, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "secondaries": [{"chance": 100, "status": 1}], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_battle(rng: RefCounted = null) -> RefCounted:
	var r: RefCounted = rng if rng != null else BattleRandomRef.create_policy({
		"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100,
		"speed_tie": 0, "secondary": 0, "paralysis": "never", "crit_capture": 255, "catch_shake": 0,
	})
	return BattleStateRef.new(r, AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))


func _clean_db_files(db_path: String) -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var p: String = db_path + suf
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _restore_default_db() -> void:
	DB.close()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _open_isolated_db(db_path: String, wipe_first: bool = true) -> String:
	if wipe_first:
		_clean_db_files(db_path)
	else:
		DB.close()
	DB.configure_paths(db_path, db_path + ".tmp")
	if not DB.assert_test_safe():
		return "DB.assert_test_safe rejected %s" % db_path
	DB.init_db()
	return "" if DB.is_open() else "failed to open isolated DB %s" % db_path


func _reopen_isolated_db(db_path: String) -> String:
	DB.close()
	DB.configure_paths(db_path, db_path + ".tmp")
	if not DB.assert_test_safe():
		return "DB.assert_test_safe rejected %s on reopen" % db_path
	DB.init_db()
	return "" if DB.is_open() else "failed to reopen isolated DB %s" % db_path


func _make_mon(uid: String, dex: int, lv: int, moves_ids: Array[int], opts: Dictionary = {}) -> RefCounted:
	var m: RefCounted = PokemonRef.new()
	m.uid = uid
	m.dex = dex
	m.level = lv
	var iv_arr: Array[int] = [31, 31, 31, 31, 31, 31]
	var ev_arr: Array[int] = [0, 0, 0, 0, 0, 0]
	m.ivs = iv_arr
	m.evs = ev_arr
	m.original_nature = int(opts.get("nature", 0))
	m.mint_nature = int(opts.get("mint_nature", -1))
	m.ability_id = int(opts.get("ability_id", 35))
	m.ability_slot = int(opts.get("ability_slot", 0))
	m.gender = int(opts.get("gender", 1))
	m.stamina = int(opts.get("stamina", 100))
	m.friendship = int(opts.get("friendship", 70))
	m.held_item_id = int(opts.get("held_item_id", 0))
	m.status = int(opts.get("status", 0))
	m.sleep_turns = int(opts.get("sleep_turns", 0))
	m.exp = int(opts.get("exp", 0))
	var mvs: Array[Dictionary] = []
	for mid in moves_ids:
		var mpp: int = int(_synth_mv(mid).get("pp", 10))
		mvs.append({"move_id": mid, "pp": mpp, "pp_max": mpp})
	m.moves = mvs
	m.recalc_stats(_synth_sp(dex))
	m.current_hp = int(opts.get("current_hp", int(m.stats["hp"])))
	return m


func _seed_v7_db_raw(db_path: String) -> String:
	_clean_db_files(db_path)
	var base_dir: String = db_path.get_base_dir()
	if base_dir != "" and not DirAccess.dir_exists_absolute(base_dir):
		DirAccess.make_dir_recursive_absolute(base_dir)
	var raw: Object = ClassDB.instantiate("SQLite")
	raw.path = db_path
	if not raw.open_db():
		return "cannot open raw v7 SQLite db"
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
		"INSERT INTO meta (key, value) VALUES ('schema_version', '7');",
		"INSERT INTO world_clock (id, game_epoch_minutes, last_wall_sync) VALUES (1, 777, 99999);",
		"INSERT INTO player_profile (id, trainer_name, sprite_index, pos_tile_x, pos_tile_y) VALUES (1, 'Walker', 1, 12, 34);",
		"INSERT INTO base_state (id, home_cell_x, home_cell_y) VALUES (1, NULL, NULL);",
		"INSERT INTO map_cell (cell_x, cell_y, reveal_state, first_revealed_at, cell_seed, zone, biome, region, haunt_stage) VALUES (4, 4, 2, 1000, 12345, 'downtown', 'city', 'South Atlantic', 1);",
		"INSERT INTO area_reveal (area_key, kind, unlocked_at) VALUES ('osm:n9104', 'neighbourhood', 1000);",
		"INSERT INTO distort_list (place_id, unlocked_at, reason) VALUES ('city:washington-dc', 900, 'starter'), ('site:yellowstone', 1500, 'opened');",
		"INSERT INTO neighbourhood_state (area_id, place_id, state, opened_at, opened_by, entered_at, finished_at) VALUES ('hood:washington-dc:georgetown', 'city:washington-dc', 2, 1000, 'first_pick', 2000, NULL);",
		"INSERT INTO player_session (id, place_id, area_id, tile_x, tile_y, facing, interior_id, interior_floor, interior_x, interior_y, return_area_id, return_x, return_y, route_origin_area_id, active_route_id, route_time_accum_milli, route_time_charged_min) VALUES (1, 'city:washington-dc', 'hood:washington-dc:georgetown', 42, 19, 'E', '', 0, 0, 0, '', 0, 0, '', '', 0, 0);",
		"INSERT INTO collected_item (item_key, area_id, kind, item_name, collected_at) VALUES ('ball:camp:washington-dc:5:6', 'camp:washington-dc', 'ball', 'item_17', 5000);",
		"INSERT INTO opened_gate (interior_id, gate_id, opened_at) VALUES ('dc:georgetown-ruins', 'gate_canal_1', 6000);",
	]
	for s in stmts:
		if not raw.query(s):
			var em: String = str(raw.error_message)
			raw.close_db()
			return "v7 seed SQL failed: %s" % em
	raw.close_db()
	return ""


func _case_migration_v7_to_v8_and_gi2() -> String:
	var serr: String = _seed_v7_db_raw(MIG_DB_PATH)
	if serr != "":
		return serr
	var oerr: String = _open_isolated_db(MIG_DB_PATH, false)
	if oerr != "":
		return oerr
	if DB.get_schema_version() != 10 or DB.CURRENT_SCHEMA_VERSION != 10:
		return "expected schema_version 10 after v7->v8->v9->v10 migration, got ver=%d const=%d" % [DB.get_schema_version(), DB.CURRENT_SCHEMA_VERSION]
	# Pre-existing v7 rows must be 100% preserved.
	var prof: Array = DB.query_rows("SELECT trainer_name, sprite_index, pos_tile_x, pos_tile_y FROM player_profile WHERE id = 1;")
	var wc: Dictionary = DB.get_world_clock()
	var mc: Dictionary = DB.get_map_cell(4, 4)
	var dl: Array = DB.get_all_distort_entries()
	var ns: Dictionary = DB.get_neighbourhood_state("hood:washington-dc:georgetown")
	var ps: Dictionary = DB.get_player_session()
	var ci: Array = DB.get_collected_items_in_area("camp:washington-dc")
	var og: Array = DB.get_opened_gates_in_interior("dc:georgetown-ruins")
	if prof.is_empty() or str(prof[0]["trainer_name"]) != "Walker" or int(prof[0]["sprite_index"]) != 1 or int(prof[0]["pos_tile_x"]) != 12 or int(prof[0]["pos_tile_y"]) != 34:
		return "player_profile row altered during migration 8"
	if int(wc.get("game_epoch_minutes", 0)) != 777 or int(mc.get("cell_seed", 0)) != 12345 or dl.size() != 2 or int(ns.get("state", 0)) != 2 or int(ns.get("entered_at", 0)) != 2000:
		return "world_clock/map_cell/distort_list/neighbourhood_state altered during migration 8"
	if str(ps.get("area_id", "")) != "hood:washington-dc:georgetown" or int(ps.get("tile_x", 0)) != 42 or str(ps.get("facing", "")) != "E":
		return "player_session altered during migration 8"
	if ci.size() != 1 or str(ci[0].get("item_key", "")) != "ball:camp:washington-dc:5:6" or og.size() != 1 or str(og[0].get("gate_id", "")) != "gate_canal_1":
		return "collected_item or opened_gate altered during migration 8"
	# Verify all 5 new tables: exact column counts, NO level_cap_mode, ZERO REAL columns.
	for t_name in NEW_TABLES_COL_COUNTS.keys():
		var cols: Array = DB.query_rows("PRAGMA table_info(" + str(t_name) + ");")
		if cols.size() != int(NEW_TABLES_COL_COUNTS[t_name]):
			return "table %s col count=%d exp=%d" % [str(t_name), cols.size(), int(NEW_TABLES_COL_COUNTS[t_name])]
		for col in cols:
			var cname: String = str((col as Dictionary).get("name", ""))
			var ctype: String = str((col as Dictionary).get("type", "")).to_upper()
			if cname.to_lower().find("level_cap") != -1:
				return "forbidden level_cap column in %s: %s" % [str(t_name), cname]
			if ctype.contains("REAL"):
				return "Golden Invariant 2 violation: REAL column %s.%s" % [str(t_name), cname]
	# Verify non_null_real_count == 0 across ALL tables in the migrated DB.
	var all_tbls: Array = DB.query_rows("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%';")
	if all_tbls.size() != 31:
		return "expected 31 tables in v10 schema, got %d" % all_tbls.size()
	for tr in all_tbls:
		var tn: String = str((tr as Dictionary).get("name", ""))
		for col in DB.query_rows("PRAGMA table_info(" + tn + ");"):
			if str((col as Dictionary).get("type", "")).to_upper().contains("REAL"):
				var cn: String = str((col as Dictionary).get("name", ""))
				var cr: Array = DB.query_rows("SELECT COUNT(*) AS c FROM " + tn + " WHERE " + cn + " IS NOT NULL;")
				if not cr.is_empty() and int(cr[0].get("c", 0)) != 0:
					return "non-NULL REAL value in %s.%s" % [tn, cn]
	# Verify default battle_settings id=1 row and idempotent migration re-run.
	var bs_rows: Array = DB.query_rows("SELECT * FROM battle_settings WHERE id = 1;")
	if bs_rows.size() != 1:
		return "missing default battle_settings id=1 row"
	var bs: Dictionary = bs_rows[0]
	if str(bs.get("difficulty", "")) != "standard" or int(bs.get("auto_run", -1)) != 0 or int(bs.get("has_keystone", -1)) != 0 or int(bs.get("field_effects_enabled", -1)) != 1 or int(bs.get("starter_chosen", -1)) != 0 or int(bs.get("starter_dex", -1)) != 0 or int(bs.get("last_repel_item_id", -1)) != 0 or int(bs.get("repel_steps_remaining", -1)) != 0:
		return "battle_settings default row mismatch: %s" % str(bs)
	DB._run_migrations(DB.MIGRATIONS)
	return "" if DB.get_schema_version() == 10 else "migration 10 not idempotent"


func _case_crud_save_close_reopen_reload() -> String:
	var oerr: String = _open_isolated_db(CRUD_DB_PATH, true)
	if oerr != "":
		return oerr
	for mname in ["save_pokemon_instance", "load_pokemon_instance", "get_party", "set_party_slots", "add_inventory_item", "consume_inventory_item", "mark_pokedex_caught", "get_battle_settings", "save_battle_settings", "add_to_party_or_box"]:
		if not DB.has_method(mname):
			return "DB missing Migration 8 method %s" % mname
	# 1. PokemonInstance all 42 columns + party_slot + PC box + upsert without FK cascade delete.
	var m1: RefCounted = PokemonRef.new()
	m1.uid = "uid_full_876"; m1.dex = 876; m1.nickname = "Scout"; m1.level = 37; m1.exp = 42123
	var m1_ivs: Array[int] = [31, 12, 24, 30, 19, 28]
	var m1_evs: Array[int] = [4, 0, 20, 252, 10, 224]
	m1.ivs = m1_ivs; m1.evs = m1_evs
	m1.original_nature = 3; m1.mint_nature = 15; m1.ability_id = 28; m1.ability_slot = 1
	m1.gender = 2; m1.is_shiny = true; m1.personality_bit = 1
	var mv_list: Array[Dictionary] = [{"move_id": 247, "pp": 9, "pp_max": 15}, {"move_id": 33, "pp": 30, "pp_max": 42, "pp_ups": 1}]
	m1.moves = mv_list; m1.current_hp = 77; m1.status = 2; m1.sleep_turns = 2; m1.stamina = 64
	m1.friendship = 188; m1.held_item_id = 134; m1.recoil_damage_taken = 145
	m1.increment_used_move_count(839, 12); m1.increment_used_move_count(828, 4)
	m1.ball_item_id = 13; m1.set("location", "party"); m1.set("box_index", -1); m1.set("box_slot", -1)
	m1.caught_area_id = "hood:washington-dc:georgetown"; m1.caught_cell_x = 123; m1.caught_cell_y = -456
	m1.caught_category = "cemetery"; m1.caught_game_day = 7
	var m2: RefCounted = _make_mon("uid_party_2", 607, 15, [247, 33], {"gender": 1, "current_hp": 35})
	var m3: RefCounted = _make_mon("uid_box_1", 708, 18, [33], {"gender": 2, "current_hp": 40})
	var m_del: RefCounted = _make_mon("uid_del_tmp", 592, 5, [33])
	if not bool(DB.call("save_pokemon_instance", m1)) or not bool(DB.call("save_pokemon_instance", m2)) or not bool(DB.call("save_pokemon_instance", m3)) or not bool(DB.call("save_pokemon_instance", m_del)):
		return "save_pokemon_instance failed"
	if not bool(DB.call("set_party_slots", ["uid_party_2", "uid_full_876", "uid_del_tmp"])):
		return "set_party_slots failed"
	if not bool(DB.call("set_party_slots", ["uid_full_876", "uid_party_2", "uid_del_tmp"])):
		return "set_party_slots reorder failed"
	# Upsert m1 must keep party_slot intact (ON CONFLICT DO UPDATE, not REPLACE cascade).
	m1.friendship = 190
	if not bool(DB.call("save_pokemon_instance", m1)) or (DB.call("get_party_uids") as Array).size() != 3:
		return "save_pokemon_instance update broke party_slot FK"
	if not bool(DB.call("delete_pokemon_instance", "uid_del_tmp")) or (DB.call("get_party_uids") as Array) != ["uid_full_876", "uid_party_2"]:
		return "delete_pokemon_instance cascade failed"
	if not bool(DB.call("set_pc_box_slot", 2, 11, "uid_box_1")):
		return "set_pc_box_slot failed"
	# 2. inventory_item: add, 999 clamp, consume, insufficient refusal, zero-delete.
	if int(DB.call("add_inventory_item", 3, 2, 5)) != 5 or int(DB.call("add_inventory_item", 2, 17, 1200)) != 999:
		return "add_inventory_item / 999 clamp failed"
	if bool(DB.call("consume_inventory_item", 2, 6, 3)) or int(DB.call("get_inventory_qty", 2, 3)) != 5:
		return "consume_inventory_item mutated on insufficient qty"
	if not bool(DB.call("consume_inventory_item", 2, 2, 3)) or int(DB.call("get_inventory_qty", 2, 3)) != 3:
		return "consume_inventory_item decrement failed"
	if not bool(DB.call("add_inventory_item", 2, 18, 2)) or not bool(DB.call("consume_inventory_item", 18, 2, 2)):
		return "consume_inventory_item to zero failed"
	if not DB.query_rows("SELECT 1 FROM inventory_item WHERE item_id = 18;").is_empty():
		return "zero-qty inventory_item row was not deleted"
	# 3. pokedex_entry: monotonic flags & first_caught_* immutability (incl. cell (0,0)).
	DB.call("mark_pokedex_seen", 92)
	DB.call("mark_pokedex_caught", 92, 0, 0, "cemetery", 3)
	DB.call("mark_pokedex_caught", 92, 99, 99, "ruins", 9)
	DB.call("mark_pokedex_seen", 487)
	DB.call("mark_pokedex_defeated_legendary", 487)
	# 4. battle_settings: full save + partial merge.
	if not bool(DB.call("save_battle_settings", {"difficulty": "challenging", "auto_run": 1, "has_keystone": 1, "field_effects_enabled": 0, "starter_chosen": 1, "starter_dex": 607, "last_repel_item_id": 76, "repel_steps_remaining": 185})):
		return "save_battle_settings full failed"
	if not bool(DB.call("save_battle_settings", {"repel_steps_remaining": 170})):
		return "save_battle_settings partial merge failed"
	# 5. cleared_street_pokemon tile-key round-trip (Decision 103).
	var st_key := str(DB.call("make_street_key", "hood:washington-dc:national-mall", 14, 27))
	if st_key != "hood:washington-dc:national-mall@14,27":
		return "make_street_key expected hood:washington-dc:national-mall@14,27, got %s" % st_key
	if not bool(DB.call("mark_street_pokemon_cleared", st_key, "hood:washington-dc:national-mall", 5)):
		return "mark_street_pokemon_cleared failed for %s" % st_key
	# CLOSE -> REOPEN -> RELOAD & VERIFY EVERYTHING.
	var rerr: String = _reopen_isolated_db(CRUD_DB_PATH)
	if rerr != "":
		return rerr
	var p_arr: Array = DB.call("get_party")
	if p_arr.size() != 2 or str(p_arr[0].get("uid")) != "uid_full_876" or str(p_arr[1].get("uid")) != "uid_party_2":
		return "party order mismatch after reload"
	var r1: Object = p_arr[0]
	var r1_mvs: Array = r1.get("moves")
	if int(r1.get("dex")) != 876 or str(r1.get("nickname")) != "Scout" or int(r1.get("level")) != 37 or int(r1.get("exp")) != 42123 or (r1.get("ivs") as Array) != [31, 12, 24, 30, 19, 28] or (r1.get("evs") as Array) != [4, 0, 20, 252, 10, 224] or int(r1.get("original_nature")) != 3 or int(r1.get("mint_nature")) != 15 or int(r1.get("ability_id")) != 28 or int(r1.get("ability_slot")) != 1 or int(r1.get("gender")) != 2 or not bool(r1.get("is_shiny")) or int(r1.get("personality_bit")) != 1:
		return "PokemonInstance identity/stats fields mismatch after reload"
	if int(r1.get("current_hp")) != 77 or int(r1.get("status")) != 2 or int(r1.get("sleep_turns")) != 2 or int(r1.get("stamina")) != 64 or int(r1.get("friendship")) != 190 or int(r1.get("held_item_id")) != 134 or int(r1.get("recoil_damage_taken")) != 145 or int(r1.call("get_used_move_count", 839)) != 12 or int(r1.call("get_used_move_count", 828)) != 4:
		return "PokemonInstance battle/counter fields mismatch after reload"
	if int(r1.get("ball_item_id")) != 13 or str(r1.get("location")) != "party" or int(r1.get("box_index")) != -1 or int(r1.get("box_slot")) != -1 or str(r1.get("caught_area_id")) != "hood:washington-dc:georgetown" or int(r1.get("caught_cell_x")) != 123 or int(r1.get("caught_cell_y")) != -456 or str(r1.get("caught_category")) != "cemetery" or int(r1.get("caught_game_day")) != 7:
		return "PokemonInstance origin/location fields mismatch after reload"
	if r1_mvs.size() != 2 or int((r1_mvs[0] as Dictionary)["move_id"]) != 247 or int((r1_mvs[0] as Dictionary)["pp"]) != 9 or int((r1_mvs[1] as Dictionary).get("pp_ups", 0)) != 1:
		return "PokemonInstance moves mismatch after reload"
	var box2: Array = DB.call("get_pc_box", 2)
	if box2.size() != 1 or str(box2[0].get("uid")) != "uid_box_1" or str(box2[0].get("location")) != "pc_box" or int(box2[0].get("box_index")) != 2 or int(box2[0].get("box_slot")) != 11:
		return "PC box reload mismatch"
	if int(DB.call("get_inventory_qty", 2, 3)) != 3 or int(DB.call("get_inventory_qty", 17, 2)) != 999 or int(DB.call("get_inventory_qty", 18)) != 0:
		return "inventory reload mismatch"
	var px92: Dictionary = DB.call("get_pokedex_entry", 92)
	var px487: Dictionary = DB.call("get_pokedex_entry", 487)
	if int(px92.get("seen", 0)) != 1 or int(px92.get("caught", 0)) != 1 or int(px92.get("first_caught_cell_x", -1)) != 0 or int(px92.get("first_caught_cell_y", -1)) != 0 or str(px92.get("first_caught_category", "")) != "cemetery" or int(px92.get("first_caught_game_day", 0)) != 3 or int(px92.get("search_level", -1)) != 0:
		return "pokedex #92 first_caught/search_level mismatch after reload: %s" % str(px92)
	if int(px487.get("seen", 0)) != 1 or int(px487.get("caught", -1)) != 0 or int(px487.get("defeated_legendary", 0)) != 1 or int(px487.get("search_level", -1)) != 0 or int(DB.call("get_pokedex_seen_count")) != 2 or int(DB.call("get_pokedex_caught_count")) != 1:
		return "pokedex #487/counts mismatch after reload"
	var bs: Dictionary = DB.call("get_battle_settings")
	if str(bs.get("difficulty", "")) != "challenging" or int(bs.get("auto_run", 0)) != 1 or int(bs.get("has_keystone", 0)) != 1 or int(bs.get("field_effects_enabled", 1)) != 0 or int(bs.get("starter_chosen", 0)) != 1 or int(bs.get("starter_dex", 0)) != 607 or int(bs.get("last_repel_item_id", 0)) != 76 or int(bs.get("repel_steps_remaining", 0)) != 170:
		return "battle_settings reload mismatch: %s" % str(bs)
	if not bool(DB.call("is_street_pokemon_cleared", st_key)) or (DB.call("get_cleared_street_pokemon_for_area", "hood:washington-dc:national-mall") as Array) != ["hood:washington-dc:national-mall@14,27"]:
		return "cleared_street_pokemon tile-key reload mismatch"
	# Verify add_to_party_or_box fills party slots 2..5 then overflows 7th into box 0 slot 0.
	for i in range(4):
		var d_p: Dictionary = DB.call("add_to_party_or_box", _make_mon("uid_fill_%d" % i, 607, 10, [33]))
		if not bool(d_p.get("ok", false)) or str(d_p.get("location", "")) != "party":
			return "add_to_party_or_box party slot %d failed" % (i + 2)
	var d_ov: Dictionary = DB.call("add_to_party_or_box", _make_mon("uid_overflow_7", 708, 10, [33]))
	if not bool(d_ov.get("ok", false)) or str(d_ov.get("location", "")) != "pc_box" or int(d_ov.get("box_index", -1)) != 0 or int(d_ov.get("box_slot", -1)) != 0:
		return "7th creature did not overflow to box 0 slot 0: %s" % str(d_ov)
	return ""


func _case_prestart_saved_battler_contract() -> String:
	_sp_ovr = {
		607: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 100, "types": ["normal"], "abilities": [2], "gender_rate": 4},
		708: {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80, "types": ["normal"], "abilities": [70], "gender_rate": 4},
	}
	# Test A1: Pre-start PAR halves Speed (120 -> 60 < 100) BEFORE SwitchIn so foe sets weather 2 first, player sets weather 1 second.
	var p_par: RefCounted = _make_mon("pre_par", 607, 50, [33], {"ability_id": 2, "status": 1})
	var spec_par: Dictionary = p_par.call("to_battle_spec", Callable(self, "_synth_mv"))
	if not bool(spec_par.get("from_saved", false)):
		return "PokemonInstance.to_battle_spec missing from_saved=true"
	var foe_sp: Dictionary = _make_mon("foe_w2", 708, 50, [33], {"ability_id": 70}).call("to_battle_spec", Callable(self, "_synth_mv"))
	var b_par := _make_battle()
	b_par.setup_sides([spec_par], [foe_sp])
	var bp0: Object = b_par.sides[0].active_battler()
	if int(b_par.field.get("weather_id")) != 1 or int(bp0.get("speed")) != 60 or int(bp0.get("status")) != 1:
		return "pre-start PAR did not slow SwitchIn before start: weather=%d exp=1 speed=%d exp=60" % [int(b_par.field.get("weather_id")), int(bp0.get("speed"))]
	# Control (status=0): player (120) sets weather 1 first, foe (100) overwrites with weather 2.
	var p_ok: RefCounted = _make_mon("pre_ok", 607, 50, [33], {"ability_id": 2, "status": 0})
	var b_ctrl := _make_battle()
	b_ctrl.setup_sides([p_ok.call("to_battle_spec", Callable(self, "_synth_mv"))], [foe_sp])
	if int(b_ctrl.field.get("weather_id")) != 2 or int(b_ctrl.sides[0].active_battler().get("speed")) != 120:
		return "control healthy SwitchIn weather/speed mismatch"
	# Test A2: Pre-start PAR + cure-all berry item 134 -> SwitchIn sees PAR (weather 1), Update eats 134 before Turn 1.
	var p_134: RefCounted = _make_mon("pre_134", 607, 50, [33], {"ability_id": 2, "status": 1, "held_item_id": 134})
	var b_134 := _make_battle()
	b_134.setup_sides([p_134.call("to_battle_spec", Callable(self, "_synth_mv"))], [foe_sp])
	var b134_p: Object = b_134.sides[0].active_battler()
	if int(b_134.field.get("weather_id")) != 1 or int(b134_p.get("status")) != 0 or int(b134_p.get("item_id")) != 0 or int(b134_p.get("last_item_id")) != 134 or not bool(b134_p.get("ate_berry")) or int(b134_p.get("speed")) != 120:
		return "pre-start PAR + item 134 entry cure failed: w=%d st=%d item=%d last=%d ate=%s spe=%d" % [int(b_134.field.get("weather_id")), int(b134_p.get("status")), int(b134_p.get("item_id")), int(b134_p.get("last_item_id")), str(b134_p.get("ate_berry")), int(b134_p.get("speed"))]
	# Test A3: Pre-start status + ability #95 (120 -> 180 Spe) & ability #62 (BRN, 100 -> 150 Atk) immediately before Turn 1.
	var p_ab95: RefCounted = _make_mon("pre_95", 607, 50, [33], {"ability_id": 95, "status": 1})
	var p_ab62: RefCounted = _make_mon("pre_62", 607, 50, [33], {"ability_id": 62, "status": 4})
	var b_abs := _make_battle()
	b_abs.setup_sides([p_ab95.call("to_battle_spec", Callable(self, "_synth_mv"))], [p_ab62.call("to_battle_spec", Callable(self, "_synth_mv"))])
	var ba0: Object = b_abs.sides[0].active_battler(); var ba1: Object = b_abs.sides[1].active_battler()
	if int(ba0.get("speed")) != 180 or int(ba0.call("get_stat", "spe")) != 180 or int(ba1.call("get_stat", "atk")) != 150:
		return "pre-start ability #95/#62 mismatch: ab95_spe=%d/%d ab62_atk=%d" % [int(ba0.get("speed")), int(ba0.call("get_stat", "spe")), int(ba1.call("get_stat", "atk"))]
	# Test A4: Pre-start SLP sleep_turns=2 preserved & fainted slot 0 auto-skips to living slot 1.
	var p_fnt: RefCounted = _make_mon("pre_fnt", 607, 50, [33], {"current_hp": 0})
	var p_slp: RefCounted = _make_mon("pre_slp", 607, 50, [33], {"status": 2, "sleep_turns": 2, "current_hp": 80})
	var b_slp := _make_battle()
	b_slp.setup_sides([p_fnt.call("to_battle_spec", Callable(self, "_synth_mv")), p_slp.call("to_battle_spec", Callable(self, "_synth_mv"))], [foe_sp])
	var bs0: Object = b_slp.sides[0].active_battler()
	if int(b_slp.sides[0].get("pokemon_left")) != 1 or int(bs0.get("hp")) != 80 or int(bs0.get("status")) != 2 or int((bs0.get("status_state") as Dictionary).get("time", 0)) != 2:
		return "pre-start fainted-lead skip or sleep_turns=2 failed"
	# Test B: Over-cap pp=99 on 10-PP move (#525) capped at 10 (both via to_battle_spec AND direct from_saved spec), gender=2 preserved.
	var p_pp: RefCounted = _make_mon("pre_pp", 607, 50, [525], {"gender": 2})
	(p_pp.moves[0] as Dictionary)["pp"] = 99; (p_pp.moves[0] as Dictionary)["pp_max"] = 99
	var raw_saved_spec: Dictionary = p_pp.call("to_battle_spec", Callable(self, "_synth_mv"))
	if int(((raw_saved_spec["moves"] as Array)[0] as Dictionary)["pp"]) != 10:
		return "to_battle_spec did not cap over-cap PP to 10"
	((raw_saved_spec["moves"] as Array)[0] as Dictionary)["pp"] = 99
	var b_pp := _make_battle()
	b_pp.setup_sides([raw_saved_spec], [foe_sp])
	var bpp0: Object = b_pp.sides[0].active_battler()
	var bm0: Dictionary = (bpp0.get("moves") as Array)[0]
	if int(bm0.get("pp", -1)) != 10 or int(bm0.get("max_pp", -1)) != 10 or int(bpp0.get("gender")) != 2:
		return "BattlerState from_saved PP cap or gender failed: pp=%d max=%d gender=%d" % [int(bm0.get("pp", -1)), int(bm0.get("max_pp", -1)), int(bpp0.get("gender"))]
	return ""


func _case_keystone_mega_gate() -> String:
	var oerr: String = _open_isolated_db(WILD_DB_PATH, true)
	if oerr != "":
		return oerr
	_sp_ovr = {
		306: {"hp": 70, "atk": 110, "def": 180, "spa": 60, "spd": 60, "spe": 50, "types": ["steel", "rock"], "mega_forms": [{"pokemon_id": 10053, "form": "mega", "base_stats": {"hp": 70, "atk": 140, "def": 230, "spa": 60, "spd": 80, "spe": 50}, "types": ["steel"], "ability_id": 35, "weight_hg": 3950}]},
		10053: {"dex": 306, "hp": 70, "atk": 140, "def": 230, "spa": 60, "spd": 80, "spe": 50, "types": ["steel"], "weight_hg": 3950},
		708: {"hp": 120, "atk": 60, "def": 80, "spa": 60, "spd": 80, "spe": 40, "types": ["normal"]},
	}
	var b_chk := _make_battle()
	if not b_chk.has_method("setup_wild_from_party") or not DB.has_method("save_battle_settings"):
		return "BattleState missing setup_wild_from_party or DB missing battle_settings"
	var p306: RefCounted = _make_mon("key_306", 306, 50, [33], {"held_item_id": 706})
	var w708: RefCounted = _make_mon("key_w708", 708, 50, [150])
	# has_keystone == 0 -> mega_allowed[0] == false -> mega choice refused.
	DB.call("save_battle_settings", {"has_keystone": 0})
	if _reopen_isolated_db(WILD_DB_PATH) != "":
		return "reopen failed for keystone=0"
	var b0 := _make_battle()
	b0.call("setup_wild_from_party", [p306], w708, DB.call("get_battle_settings"), {"weariness_enabled": false})
	var ma0: Array = b0.get("mega_allowed")
	var r0: Dictionary = b0.make_choices("move 1 mega", "move 1")
	if bool(ma0[0]) or bool(r0.get("ok", true)):
		return "Keystone gate failed: has_keystone=0 allowed mega (ma=%s res=%s)" % [str(ma0), str(r0)]
	# has_keystone == 1 -> mega_allowed[0] == true -> mega choice succeeds and evolves to 10053.
	DB.call("save_battle_settings", {"has_keystone": 1})
	if _reopen_isolated_db(WILD_DB_PATH) != "":
		return "reopen failed for keystone=1"
	var b1 := _make_battle()
	b1.call("setup_wild_from_party", [p306], w708, DB.call("get_battle_settings"), {"weariness_enabled": false})
	var ma1: Array = b1.get("mega_allowed")
	var r1: Dictionary = b1.make_choices("move 1 mega", "move 1")
	if not bool(ma1[0]) or bool(ma1[1]) or not bool(r1.get("ok", false)) or int(b1.sides[0].active_battler().get("pokemon_id")) != 10053:
		return "Keystone gate failed: has_keystone=1 rejected mega (ma=%s res=%s)" % [str(ma1), str(r1)]
	return ""


func _case_wild_battle_fight_and_catch_roundtrip() -> String:
	var oerr: String = _open_isolated_db(WILD_DB_PATH, true)
	if oerr != "":
		return oerr
	var b_chk := _make_battle()
	if not DB.has_method("save_pokemon_instance") or not b_chk.has_method("setup_wild_from_party") or not b_chk.has_method("apply_outcome_to_party_and_db"):
		return "missing DB or BattleState wild persistence methods"
	_sp_ovr = {
		607: {"hp": 90, "atk": 65, "def": 70, "spa": 70, "spd": 70, "spe": 90, "types": ["normal"], "catch_rate": 190},
		708: {"hp": 110, "atk": 60, "def": 70, "spa": 50, "spd": 70, "spe": 50, "types": ["normal"], "catch_rate": 255},
	}
	var p0: RefCounted = _make_mon("wild_p0", 607, 20, [33, 247], {"gender": 1, "stamina": 100})
	DB.call("save_pokemon_instance", p0)
	DB.call("set_party_slots", ["wild_p0"])
	DB.call("add_inventory_item", 3, 2, 5)
	DB.call("save_battle_settings", {"difficulty": "standard", "has_keystone": 0, "field_effects_enabled": 0})
	if _reopen_isolated_db(WILD_DB_PATH) != "":
		return "reopen before battle 1 failed"
	var party: Array = DB.call("get_party")
	var settings: Dictionary = DB.call("get_battle_settings")
	var wild: RefCounted = _make_mon("wild_c_708", 708, 12, [9210], {"gender": 2})
	var start_p_hp: int = int(party[0].get("current_hp"))
	var start_w_hp: int = int(wild.get("current_hp"))
	var b := _make_battle()
	b.call("setup_wild_from_party", party, wild, settings, {"db": DB, "weariness_enabled": true})
	var ai_rng := RandomNumberGenerator.new(); ai_rng.seed = 12001
	var w_ch1: String = str((BattleAIRef.choose_action(b, 1, "WILD", ai_rng) as Dictionary).get("choice", "move 1"))
	var t1: Dictionary = b.make_choices("move 1", w_ch1)
	if not bool(t1.get("ok", false)) or bool(b.get("ended")):
		return "battle 1 turn 1 failed: %s" % str(t1)
	var mid_p_hp: int = int(b.sides[0].active_battler().get("hp"))
	var mid_w_hp: int = int(b.sides[1].active_battler().get("hp"))
	if mid_p_hp >= start_p_hp or mid_w_hp >= start_w_hp or int(b.sides[0].active_battler().get("status")) != 1:
		return "battle 1 turn 1 did not deal damage/inflict status: p=%d/%d w=%d/%d st=%d" % [mid_p_hp, start_p_hp, mid_w_hp, start_w_hp, int(b.sides[0].active_battler().get("status"))]
	var w_ch2: String = str((BattleAIRef.choose_action(b, 1, "WILD", ai_rng) as Dictionary).get("choice", "move 1"))
	var t2: Dictionary = b.make_choices("ball 2", w_ch2)
	if not bool(t2.get("ok", false)) or not bool(b.get("ended")) or str(b.get("end_reason")) != "caught":
		return "battle 1 catch turn failed: %s end=%s" % [str(t2), str(b.get("end_reason"))]
	var out: Dictionary = b.call("apply_outcome_to_party_and_db", DB, party, wild, {
		"caught_area_id": "hood:washington-dc:georgetown", "caught_cell_x": 14, "caught_cell_y": -22,
		"caught_category": "cemetery", "caught_game_day": 5, "learnset": [],
	})
	if not bool(out.get("ok", false)):
		return "apply_outcome_to_party_and_db battle 1 failed: %s" % str(out)
	# Close & reopen fresh DB and verify every persisted outcome.
	if _reopen_isolated_db(WILD_DB_PATH) != "":
		return "reopen after battle 1 failed"
	var p_re: Array = DB.call("get_party")
	if p_re.size() != 2:
		return "expected party size 2 after catch, got %d" % p_re.size()
	var rp0: Object = p_re[0]; var rp1: Object = p_re[1]
	var rp0_m0: Dictionary = (rp0.get("moves") as Array)[0]
	if int(rp0.get("current_hp")) != mid_p_hp or int(rp0.get("status")) != 1 or int(rp0_m0["pp"]) != 34 or int(rp0.get("stamina")) != 96:
		return "player slot 0 reload mismatch: hp=%d st=%d pp=%d stam=%d" % [int(rp0.get("current_hp")), int(rp0.get("status")), int(rp0_m0["pp"]), int(rp0.get("stamina"))]
	if int(DB.call("get_inventory_qty", 2, 3)) != 4:
		return "bag ball qty expected 4 after throw, got %d" % int(DB.call("get_inventory_qty", 2, 3))
	if int(rp1.get("dex")) != 708 or int(rp1.get("current_hp")) != mid_w_hp or int(rp1.get("ball_item_id")) != 2 or str(rp1.get("caught_area_id")) != "hood:washington-dc:georgetown" or int(rp1.get("caught_cell_x")) != 14 or int(rp1.get("caught_cell_y")) != -22 or str(rp1.get("caught_category")) != "cemetery" or int(rp1.get("caught_game_day")) != 5:
		return "caught creature slot 1 reload mismatch"
	var px: Dictionary = DB.call("get_pokedex_entry", 708)
	if int(px.get("seen", 0)) != 1 or int(px.get("caught", 0)) != 1 or int(px.get("first_caught_cell_x", 0)) != 14 or int(px.get("first_caught_cell_y", 0)) != -22 or str(px.get("first_caught_category", "")) != "cemetery" or int(px.get("first_caught_game_day", 0)) != 5:
		return "pokedex #708 reload mismatch: %s" % str(px)
	return ""


func _case_wild_battle_ko_exp_level_ev_weariness_roundtrip() -> String:
	var oerr: String = _open_isolated_db(WILD_DB_PATH, true)
	if oerr != "":
		return oerr
	var b_chk := _make_battle()
	if not DB.has_method("save_pokemon_instance") or not b_chk.has_method("setup_wild_from_party") or not b_chk.has_method("apply_outcome_to_party_and_db"):
		return "missing DB or BattleState wild persistence methods"
	# Exact V3 vector: #92 L20 (exp=6200, max_hp=48, spa=51) KOs wild #92 L25 -> +386 EXP -> L21 (exp=6586, max_hp=50, spa=53, evs[3]=1, stamina=96).
	_sp_ovr = {
		92: {"hp": 30, "atk": 35, "def": 30, "spa": 100, "spd": 35, "spe": 80, "types": ["ghost", "poison"], "abilities": [26], "base_exp": 62, "growth_rate_id": 4, "ev_yield": {"spa": 1}},
	}
	var p92: RefCounted = _make_mon("ko_p92", 92, 20, [247, 33, 150, 85], {"ability_id": 26, "exp": 6200, "stamina": 100})
	if int(p92.stats["hp"]) != 48 or int(p92.stats["spa"]) != 51:
		return "V3 initial stats mismatch: %s" % str(p92.stats)
	DB.call("save_pokemon_instance", p92)
	DB.call("set_party_slots", ["ko_p92"])
	DB.call("save_battle_settings", {"difficulty": "standard", "has_keystone": 0, "field_effects_enabled": 0})
	if _reopen_isolated_db(WILD_DB_PATH) != "":
		return "reopen before battle 2 failed"
	var party: Array = DB.call("get_party")
	var wild: RefCounted = _make_mon("ko_w92", 92, 25, [33], {"ability_id": 26})
	var b := _make_battle()
	b.call("setup_wild_from_party", party, wild, DB.call("get_battle_settings"), {"db": DB, "weariness_enabled": true})
	var ai_rng := RandomNumberGenerator.new(); ai_rng.seed = 12002
	var w_ch: String = str((BattleAIRef.choose_action(b, 1, "WILD", ai_rng) as Dictionary).get("choice", "move 1"))
	var t1: Dictionary = b.make_choices("move 1", w_ch)
	if not bool(t1.get("ok", false)) or not bool(b.get("ended")) or int(b.get("winner")) != 0:
		return "battle 2 KO turn failed: %s ended=%s winner=%d" % [str(t1), str(b.get("ended")), int(b.get("winner"))]
	var out: Dictionary = b.call("apply_outcome_to_party_and_db", DB, party, wild, {"learnset": []})
	if not bool(out.get("ok", false)):
		return "apply_outcome_to_party_and_db battle 2 failed: %s" % str(out)
	if _reopen_isolated_db(WILD_DB_PATH) != "":
		return "reopen after battle 2 failed"
	var rp: Object = (DB.call("get_party") as Array)[0]
	var rstats: Dictionary = rp.call("recalc_stats", _synth_sp(92))
	var px: Dictionary = DB.call("get_pokedex_entry", 92)
	if int(rp.get("exp")) != 6586 or int(rp.get("level")) != 21 or (rp.get("evs") as Array) != [0, 0, 0, 1, 0, 0] or int(rstats["hp"]) != 50 or int(rstats["spa"]) != 53 or int(rp.get("stamina")) != 96 or int(((rp.get("moves") as Array)[0] as Dictionary)["pp"]) != 14:
		return "V3 KO reload mismatch: exp=%d lv=%d evs=%s stats=%s stam=%d" % [int(rp.get("exp")), int(rp.get("level")), str(rp.get("evs")), str(rstats), int(rp.get("stamina"))]
	if int(px.get("seen", 0)) != 1 or int(px.get("caught", -1)) != 0:
		return "V3 pokedex #92 seen=1/caught=0 mismatch: %s" % str(px)
	return ""


func _case_auto_run_and_repel_settings_persistence() -> String:
	var oerr: String = _open_isolated_db(CRUD_DB_PATH, true)
	if oerr != "":
		return oerr
	var w1: Node = PlayerWalkerRef.new()
	if bool(w1.get("auto_run")):
		w1.free()
		return "PlayerWalker default auto_run must remain false"
	if not DB.has_method("get_battle_settings") or not w1.has_method("load_auto_run_from_db") or not w1.has_method("save_auto_run_to_db"):
		w1.free()
		return "missing DB battle_settings or PlayerWalker DB auto_run helpers"
	w1.call("toggle_auto_run")
	if not bool(w1.call("save_auto_run_to_db", DB)):
		w1.free()
		return "save_auto_run_to_db failed"
	w1.free()
	var rep1: RefCounted = RepelRef.new()
	var bag := {76: 2}
	rep1.call("activate", 76, bag)
	for _i in range(15):
		rep1.call("on_step", bag)
	if not bool(DB.call("save_battle_settings", rep1.call("to_dict"))):
		return "save_battle_settings repel dict failed"
	if _reopen_isolated_db(CRUD_DB_PATH) != "":
		return "reopen for settings persistence failed"
	var w2: Node = PlayerWalkerRef.new()
	var default_off: bool = not bool(w2.get("auto_run"))
	var loaded_on: bool = bool(w2.call("load_auto_run_from_db", DB))
	var after_on: bool = bool(w2.get("auto_run"))
	w2.free()
	if not default_off or not loaded_on or not after_on:
		return "PlayerWalker auto_run reload failed: def_off=%s loaded=%s after=%s" % [str(default_off), str(loaded_on), str(after_on)]
	var rep2: RefCounted = RepelRef.new()
	rep2.call("from_dict", DB.call("get_battle_settings"))
	if int(rep2.get("last_repel_item_id")) != 76 or int(rep2.get("steps_remaining")) != 185:
		return "RepelService reload mismatch: item=%d steps=%d" % [int(rep2.get("last_repel_item_id")), int(rep2.get("steps_remaining"))]
	return ""


func _case_f134_catch_awards_exp_evs_and_fainted_zero() -> String:
	# Item 121 Part B (F134, extended V4): catching wild #92 L25 WITHOUT award_exp_on_catch awards
	# +386 EXP (6200 -> 6586, L21, max_hp=50, spa=53) & +1 spa EV to active participant #92 L20,
	# +193 EXP (6200 -> 6393, L20) & +1 spa EV to living bench ally, and 0 EXP / 0 EVs to ally that
	# fainted earlier in the same battle; close/reopen reload matches identically.
	var oerr: String = _open_isolated_db(WILD_DB_PATH, true)
	if oerr != "":
		return oerr
	_sp_ovr = {
		92: {
			"hp": 30, "atk": 35, "def": 30, "spa": 100, "spd": 35, "spe": 80,
			"types": ["ghost", "poison"], "abilities": [26], "base_exp": 62,
			"growth_rate_id": 4, "ev_yield": {"spa": 1}, "catch_rate": 190,
		},
	}
	var p_faint: RefCounted = _make_mon("f134_faint", 92, 20, [150], {"ability_id": 26, "exp": 6200, "current_hp": 1, "stamina": 100})
	var p_catch: RefCounted = _make_mon("f134_catch", 92, 20, [150, 33], {"ability_id": 26, "exp": 6200, "stamina": 100})
	var p_bench: RefCounted = _make_mon("f134_bench", 92, 20, [150], {"ability_id": 26, "exp": 6200, "stamina": 100})
	if int(p_catch.stats["hp"]) != 48 or int(p_catch.stats["spa"]) != 51:
		return "F134 initial #92 L20 stats mismatch: %s" % str(p_catch.stats)
	DB.call("save_pokemon_instance", p_faint)
	DB.call("save_pokemon_instance", p_catch)
	DB.call("save_pokemon_instance", p_bench)
	DB.call("set_party_slots", ["f134_faint", "f134_catch", "f134_bench"])
	DB.call("add_inventory_item", 3, 2, 5)
	DB.call("save_battle_settings", {"difficulty": "standard", "has_keystone": 0, "field_effects_enabled": 0})
	if _reopen_isolated_db(WILD_DB_PATH) != "":
		return "F134 reopen before battle failed"
	var party: Array = DB.call("get_party")
	var settings: Dictionary = DB.call("get_battle_settings")
	var wild: RefCounted = _make_mon("f134_w92", 92, 25, [247, 150], {"ability_id": 26})
	var b := _make_battle()
	b.call("setup_wild_from_party", party, wild, settings, {"db": DB, "weariness_enabled": false})
	# Turn 1: faster wild #92 L25 KOs 1-HP slot 0 with move #247 -> forced switch to slot 1.
	var t1: Dictionary = b.make_choices("move 1", "move 1")
	if not bool(t1.get("ok", false)) or bool(b.get("ended")) or str(b.get("request_state")) != "switch":
		return "F134 turn 1 expected forced switch after ally faint: %s req=%s" % [str(t1), str(b.get("request_state"))]
	var sw: Dictionary = b.make_choices("switch 2", "pass")
	if not bool(sw.get("ok", false)) or bool(b.get("ended")):
		return "F134 forced switch to f134_catch failed: %s" % str(sw)
	# Turn 2: catch wild #92 L25 with ball 2.
	var t2: Dictionary = b.make_choices("ball 2", "move 2")
	if not bool(t2.get("ok", false)) or not bool(b.get("ended")) or str(b.get("end_reason")) != "caught":
		return "F134 catch turn failed: %s end=%s" % [str(t2), str(b.get("end_reason"))]
	# Apply outcome WITHOUT passing award_exp_on_catch.
	var out: Dictionary = b.call("apply_outcome_to_party_and_db", DB, party, wild, {"learnset": []})
	if not bool(out.get("ok", false)):
		return "F134 apply_outcome_to_party_and_db failed: %s" % str(out)
	if _reopen_isolated_db(WILD_DB_PATH) != "":
		return "F134 reopen after catch failed"
	var p_re: Array = DB.call("get_party")
	if p_re.size() != 4:
		return "F134 expected party size 4 after catch, got %d" % p_re.size()
	var rf: Object = p_re[0]
	var rc: Object = p_re[1]
	var rb: Object = p_re[2]
	var rw: Object = p_re[3]
	var rc_stats: Dictionary = rc.call("recalc_stats", _synth_sp(92))
	if int(rc.get("exp")) != 6586 or int(rc.get("level")) != 21 or (rc.get("evs") as Array) != [0, 0, 0, 1, 0, 0] or int(rc_stats["hp"]) != 50 or int(rc_stats["spa"]) != 53 or int(rc.get("current_hp")) != 50:
		return "F134 catcher reload mismatch: exp=%d lv=%d evs=%s stats=%s hp=%d (exp 6586/21/[0,0,0,1,0,0]/hp50/spa53)" % [int(rc.get("exp")), int(rc.get("level")), str(rc.get("evs")), str(rc_stats), int(rc.get("current_hp"))]
	if int(rf.get("current_hp")) != 0 or int(rf.get("exp")) != 6200 or int(rf.get("level")) != 20 or (rf.get("evs") as Array) != [0, 0, 0, 0, 0, 0]:
		return "F134 fainted ally gained EXP/EVs: hp=%d exp=%d lv=%d evs=%s" % [int(rf.get("current_hp")), int(rf.get("exp")), int(rf.get("level")), str(rf.get("evs"))]
	if int(rb.get("exp")) != 6393 or int(rb.get("level")) != 20 or (rb.get("evs") as Array) != [0, 0, 0, 1, 0, 0]:
		return "F134 living bench reload mismatch: exp=%d lv=%d evs=%s (exp 6393/20/[0,0,0,1,0,0])" % [int(rb.get("exp")), int(rb.get("level")), str(rb.get("evs"))]
	if int(rw.get("dex")) != 92 or int(rw.get("level")) != 25 or int(rw.get("ball_item_id")) != 2 or int(DB.call("get_inventory_qty", 2, 3)) != 4:
		return "F134 caught wild or bag qty mismatch"
	var px: Dictionary = DB.call("get_pokedex_entry", 92)
	if int(px.get("seen", 0)) != 1 or int(px.get("caught", 0)) != 1:
		return "F134 pokedex #92 mismatch: %s" % str(px)
	return ""


func _case_slice12b_ball7_zone_wiring() -> String:
	# Item 121 Part C (Slice 12b, Decision 92): setup_wild_from_party wires encounter_zone
	# independently of field_effects_enabled so ball 7 gets 14336 at waterfront even when
	# field_effects_enabled == false, 4096 at parkland, and ball 449 stays 4096 at waterfront.
	var oerr: String = _open_isolated_db(WILD_DB_PATH, true)
	if oerr != "":
		return oerr
	_sp_ovr = {
		607: {"hp": 80, "atk": 60, "def": 60, "spa": 65, "spd": 60, "spe": 50, "types": ["ghost", "fire"], "catch_rate": 190},
		131: {"hp": 130, "atk": 85, "def": 80, "spa": 85, "spd": 95, "spe": 60, "types": ["water", "ice"], "abilities": [11], "catch_rate": 45},
	}
	var p0: RefCounted = _make_mon("s12b_p0", 607, 30, [150])
	DB.call("save_pokemon_instance", p0)
	DB.call("set_party_slots", ["s12b_p0"])
	DB.call("save_battle_settings", {"difficulty": "standard", "has_keystone": 0, "field_effects_enabled": 0})
	if _reopen_isolated_db(WILD_DB_PATH) != "":
		return "slice12b reopen failed"
	var party: Array = DB.call("get_party")
	var settings_off: Dictionary = DB.call("get_battle_settings")
	var wild: RefCounted = _make_mon("s12b_w131", 131, 30, [150], {"ability_id": 11})

	# A. encounter_zone="waterfront" with DB field_effects_enabled=0 -> ball 7 gets 14336, ball 449 gets 4096.
	var b1 := _make_battle()
	b1.call("setup_wild_from_party", party, wild, settings_off, {"db": DB, "encounter_zone": "waterfront", "weariness_enabled": false})
	if bool(b1.get("field_effects_enabled")):
		return "slice12b expected field_effects_enabled=false from settings"
	var cctx1: Dictionary = b1.get("catch_context")
	if str(cctx1.get("encounter_zone", "")) != "waterfront":
		return "slice12b catch_context missing encounter_zone='waterfront': %s" % str(cctx1)
	var p7_wf: Dictionary = CatchRef.build_params_from_battle(b1, 7)
	var r7_wf: Dictionary = CatchRef.compute(p7_wf)
	var r449_wf: Dictionary = CatchRef.compute(CatchRef.build_params_from_battle(b1, 449))
	if int(r7_wf["ball_mod_4096"]) != 14336 or int(r449_wf["ball_mod_4096"]) != 4096:
		return "slice12b waterfront (field_effects=false) ball_mod mismatch: ball7=%d ball449=%d" % [int(r7_wf["ball_mod_4096"]), int(r449_wf["ball_mod_4096"])]
	var throw_r: Dictionary = b1.make_choices("ball 7", "move 1")
	var last_cr: Dictionary = b1.get("last_catch_result")
	if not bool(throw_r.get("ok", false)) or int(last_cr.get("ball_mod_4096", 0)) != 14336:
		return "slice12b live ball 7 throw at waterfront (field_effects=false) got ball_mod=%d exp=14336" % int(last_cr.get("ball_mod_4096", 0))

	# B. zone="waterfront" fallback with explicit field_effects_enabled=false -> ball 7 still gets 14336.
	var b2 := _make_battle()
	b2.call("setup_wild_from_party", party, wild, {"difficulty": "standard", "field_effects_enabled": 1}, {"zone": "waterfront", "field_effects_enabled": false, "weariness_enabled": false})
	if bool(b2.get("field_effects_enabled")) or int((CatchRef.compute(CatchRef.build_params_from_battle(b2, 7)) as Dictionary)["ball_mod_4096"]) != 14336:
		return "slice12b zone='waterfront' + opts field_effects_enabled=false did not give ball 7 14336"

	# C. encounter_zone="parkland" with field_effects_enabled=true -> ball 7 gets 4096.
	var b3 := _make_battle()
	b3.call("setup_wild_from_party", party, wild, {"difficulty": "standard", "field_effects_enabled": 1}, {"encounter_zone": "parkland", "weariness_enabled": false})
	if int((CatchRef.compute(CatchRef.build_params_from_battle(b3, 7)) as Dictionary)["ball_mod_4096"]) != 4096:
		return "slice12b parkland ball 7 expected 4096"
	return ""


func run_test() -> bool:
	var all_ok := true
	for row in [
		["migration_v7_to_v8_and_gi2", Callable(self, "_case_migration_v7_to_v8_and_gi2")],
		["crud_save_close_reopen_reload", Callable(self, "_case_crud_save_close_reopen_reload")],
		["prestart_saved_battler_contract", Callable(self, "_case_prestart_saved_battler_contract")],
		["keystone_mega_gate", Callable(self, "_case_keystone_mega_gate")],
		["wild_battle_fight_and_catch_roundtrip", Callable(self, "_case_wild_battle_fight_and_catch_roundtrip")],
		["wild_battle_ko_exp_level_ev_weariness_roundtrip", Callable(self, "_case_wild_battle_ko_exp_level_ev_weariness_roundtrip")],
		["auto_run_and_repel_settings_persistence", Callable(self, "_case_auto_run_and_repel_settings_persistence")],
		["f134_catch_awards_exp_evs_and_fainted_zero", Callable(self, "_case_f134_catch_awards_exp_evs_and_fainted_zero")],
		["slice12b_ball7_zone_wiring", Callable(self, "_case_slice12b_ball7_zone_wiring")],
	]:
		var err: String = str((row[1] as Callable).call())
		if err != "":
			push_error("battle_persistence_test [%s]: %s" % [str(row[0]), err])
			all_ok = false
	for p in [MIG_DB_PATH, CRUD_DB_PATH, WILD_DB_PATH]:
		_clean_db_files(p)
	_restore_default_db()
	return all_ok
