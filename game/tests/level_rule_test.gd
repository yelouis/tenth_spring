extends Node

## game/tests/level_rule_test.gd — Relative Trainer & Wild Level Rule Tests (Item 187 / M249, Decision 142)
## Contract: docs/agent_execution_guide.md §3.1a; docs/implementation_plan_caricature_rollout.md §5.11.

const LEVEL_RULE_PATH := "res://encounters/level_rule.gd"
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const TrainerBattleServiceRef := preload("res://quests/trainer_battle_service.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")

const TEST_ROOT := "user://test/level_rule"
const TEST_DB_PATH := "user://test/level_rule/test.db"
const TEST_DB_TMP := "user://test/level_rule/test.db.tmp"
const TEST_NH_PATH := "user://test/level_rule/neighbourhoods.json"

static func _fake_species(dex: int) -> Dictionary:
	return {
		"dex": dex, "types": ["normal"], "gender_rate": 4, "base_exp": 64, "growth_rate_id": 4, "ev_yield": {"atk": 1},
		"base_stats": {"hp": 60, "atk": 60, "def": 60, "spa": 60, "spd": 60, "spe": 60},
		"abilities": [1],
	}

static func _fake_move(mid: int) -> Dictionary:
	return {"id": mid, "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "type": "normal", "damage_class": "physical", "target": "normal", "flags": ["contact"]}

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

func _cleanup_db() -> void:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var abs_p := ProjectSettings.globalize_path(TEST_DB_PATH + str(suf))
		if FileAccess.file_exists(abs_p): DirAccess.remove_absolute(abs_p)

func _teardown() -> void:
	NeighbourhoodsRef.set_config_path_for_tests("")
	_cleanup_db()
	_rm_tree(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _reset_db(starter_place: String = "city:washington-dc") -> void:
	_cleanup_db()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(TEST_DB_PATH, TEST_DB_TMP)
	DB.assert_test_safe()
	DB.init_db()
	DB.set_db_meta("starter_place", starter_place)

func _make_mon(uid: String, dex: int, lv: int, hp_override: int = -1) -> RefCounted:
	var rng := RandomNumberGenerator.new(); rng.seed = 18701 + lv
	var m := PokemonRef.generate_wild(dex, lv, rng, {"uid": uid, "species_data": _fake_species(dex), "move_lookup": Callable(self, "_fake_move")})
	m.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}]
	if hp_override >= 0: m.current_hp = hp_override
	return m

func _write_two_city_fixture() -> String:
	var dc_root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/neighbourhoods.json")) as Dictionary
	var raw_cities: Array = dc_root.get("cities", []) as Array
	var cities: Array = [(raw_cities[0] as Dictionary).duplicate(true)]
	cities.append({
		"place_id": "city:philadelphia", "ready": true,
		"camp": {"id": "camp:philadelphia", "name": "City Hall Waypost", "anchor": {"lat": 39.9526, "lon": -75.1638}, "cells": [2, 2], "ruin_level": "camp", "map": "philadelphia/camp.json"},
		"neighbourhoods": [
			{"id": "hood:philadelphia:old-city", "name": "Old City", "role": "finale", "anchor": {"lat": 39.9500, "lon": -75.1470}, "cells": [4, 4], "zone": "institutional", "ruin_level": "near", "haunt_site": "", "borders": [], "landmarks": [], "map": "philadelphia/old-city.json"},
		],
		"routes": [],
	})
	var abs_p := ProjectSettings.globalize_path(TEST_NH_PATH)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "cities": cities}, "  "))
	f.close()
	return TEST_NH_PATH

func _check_a_step_table(lr: Script) -> String:
	var ns := [0, 1, 2, 3, 4, 7, 8, 13, 14, 20]
	var expected := [16, 16, 18, 18, 20, 20, 22, 22, 24, 24]
	for i in range(ns.size()):
		var got := int(lr.call("trainer_level", 20, int(ns[i])))
		if got != int(expected[i]):
			return "(a): trainer_level(20, %d) got %d expected %d" % [int(ns[i]), got, int(expected[i])]
	return ""

func _check_b_floor_cap_empty(lr: Script) -> String:
	var fl := int(lr.call("trainer_level", 5, 0))
	var cp := int(lr.call("trainer_level", 98, 14))
	var emp_top := int(lr.call("party_top_level", []))
	var emp_t := int(lr.call("trainer_level", emp_top, 0))
	var null_t := int(lr.call("trainer_level_for_db", null))
	if fl != 5 or cp != 100 or emp_top != 5 or emp_t != 5 or null_t != 5:
		return "(b): floor/cap/empty mismatch: fl=%d cp=%d emp_top=%d emp_t=%d null_t=%d" % [fl, cp, emp_top, emp_t, null_t]
	return ""

func _check_c_wild_band(lr: Script) -> String:
	var b1: Vector2i = lr.call("wild_band", 16, false, "day", 0)
	var b2: Vector2i = lr.call("wild_band", 8, false, "day", 0)
	var b3: Vector2i = lr.call("wild_band", 16, true, "night", 1)
	if b1 != Vector2i(6, 16) or b2 != Vector2i(2, 8) or b3 != Vector2i(10, 20):
		return "(c): wild_band mismatch: b1=%s b2=%s b3=%s" % [str(b1), str(b2), str(b3)]
	return ""

func _check_d_cities_complete(lr: Script) -> String:
	_reset_db("city:washington-dc")
	NeighbourhoodsRef.set_config_path_for_tests(_write_two_city_fixture())
	var c0 := int(lr.call("cities_complete", DB))
	DB.upsert_neighbourhood_state("hood:washington-dc:lincoln-memorial", "city:washington-dc", 3, "pick", 1)
	var c1 := int(lr.call("cities_complete", DB))
	DB.upsert_neighbourhood_state("hood:philadelphia:old-city", "city:philadelphia", 3, "pick", 1)
	var c2 := int(lr.call("cities_complete", DB))
	NeighbourhoodsRef.set_config_path_for_tests("")
	if c0 != 0 or c1 != 1 or c2 != 2:
		return "(d): cities_complete expected 0,1,2 got %d,%d,%d" % [c0, c1, c2]
	return ""

func _check_e_fainted_top_level(lr: Script) -> String:
	var fainted_30 := _make_mon("lr_f30", 396, 30, 0)
	var alive_12 := _make_mon("lr_a12", 506, 12)
	var top := int(lr.call("party_top_level", [fainted_30, alive_12]))
	if top != 30:
		return "(e): fainted Lv 30 + Lv 12 expected top=30, got %d" % top
	return ""

func _check_f_falsifying_payload_starters() -> String:
	var spec := {
		"quest_id": "test_q", "battle_id": "test_dupont_187", "npc_id": "test_npc",
		"npc_name": "Tester", "area_id": "hood:washington-dc:dupont-circle",
		"team": [{"dex": 396, "moves": [33]}],
	}
	var got_by_starter := {}
	for spid in ["city:washington-dc", "city:seattle"]:
		_reset_db(spid)
		var m := _make_mon("lr_p20", 607, 20)
		DB.save_pokemon_instance(m)
		DB.set_party_slots([m.uid])
		var pay := TrainerBattleServiceRef.build_battle_payload(DB, spec, {
			"place_id": "city:washington-dc", "area_id": "hood:washington-dc:dupont-circle",
			"species_lookup": Callable(self, "_fake_species"), "move_lookup": Callable(self, "_fake_move"),
		})
		var enemies: Array = pay.get("enemy_instances", []) as Array
		if enemies.size() != 1:
			return "(f): expected 1 enemy for starter=%s, got %d" % [spid, enemies.size()]
		got_by_starter[spid] = int((enemies[0] as Object).get("level"))
	if int(got_by_starter["city:washington-dc"]) != 16 or int(got_by_starter["city:seattle"]) != 16:
		return "(f): expected enemy level 16 for both starters (top=20, n=0), got dc=%d seattle=%d" % [int(got_by_starter["city:washington-dc"]), int(got_by_starter["city:seattle"])]
	return ""

func _check_g_floor_config_and_team(lr: Script) -> String:
	var cfg := lr.call("_get_config") as Node
	if cfg == null or not ("trainer_level_floor" in cfg):
		return "(g): Config autoload missing trainer_level_floor"
	var prev_floor: Variant = cfg.get("trainer_level_floor")
	cfg.set("trainer_level_floor", 7)
	var custom_fl := int(lr.call("trainer_level", 5, 0))
	cfg.set("trainer_level_floor", prev_floor)
	if custom_fl != 7:
		return "(g): expected trainer_level(5, 0) == 7 with floor=7, got %d" % custom_fl
	var ctx_lv := int(lr.call("resolve_ctx_trainer_level", {"trainer_level": 3}, "level_rule_test"))
	if ctx_lv != 5:
		return "(g): expected resolve_ctx_trainer_level(3) == 5, got %d" % ctx_lv
	var team: Array = TrainerBattleServiceRef.build_trainer_team(
		[{"dex": 396, "moves": [33]}],
		3,
		19301,
		"",
		Callable(self, "_fake_species"),
		Callable(self, "_fake_move")
	)
	if team.size() != 1:
		return "(g): expected 1 team member for trainer_level=3, got %d" % team.size()
	var got_lv := int((team[0] as Object).get("level"))
	if got_lv != 5:
		return "(g): expected build_trainer_team(..., 3) member level 5, got %d" % got_lv
	return ""


func run_test() -> bool:
	var errors: Array[String] = []
	var err_f := _check_f_falsifying_payload_starters()
	if not err_f.is_empty():
		errors.append(err_f)
		push_error("FAIL [level_rule_test]: " + err_f)
	if not ResourceLoader.exists(LEVEL_RULE_PATH):
		var err_m := "missing " + LEVEL_RULE_PATH
		errors.append(err_m)
		push_error("FAIL [level_rule_test]: " + err_m)
	else:
		var lr := load(LEVEL_RULE_PATH) as Script
		for fn in [
			Callable(self, "_check_a_step_table"),
			Callable(self, "_check_b_floor_cap_empty"),
			Callable(self, "_check_c_wild_band"),
			Callable(self, "_check_d_cities_complete"),
			Callable(self, "_check_e_fainted_top_level"),
			Callable(self, "_check_g_floor_config_and_team"),
		]:
			var err: String = str(fn.call(lr))
			if not err.is_empty():
				errors.append(err)
				push_error("FAIL [level_rule_test]: " + err)
	_teardown()
	if not errors.is_empty():
		return false
	print("[LEVEL RULE TEST OK] a_steps=PASS b_bounds=PASS c_wild=PASS d_cities=PASS e_fainted=PASS f_starters=PASS g_floor=PASS")
	return true
