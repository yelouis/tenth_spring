extends Node

# phase8_wardens_and_echo_test.gd — Nine Wardens, Anchors, Live Middle Atlantic Trial & Echo Finale (Item 251b)
# Contracts: docs/design_story_and_world.md §4-§5; docs/design_long_game.md §4.1, §4.3; Decision 18, 26, 35, 36.

const DBRef := preload("res://autoloads/db.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleEngineRef := preload("res://battle/battle_engine.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const InteriorViewRef := preload("res://world/interior/interior_view.gd")
const TrainerPicturesRef := preload("res://world/trainer_pictures.gd")

const EMPTY_CACHE_DIR := "user://__item251b_empty_cache__"
const TEST_DB_PATH := "user://test/phase8_wardens_echo/test.db"

var _captured_warden_payload: Dictionary = {}


func _open_clean_db() -> Object:
	var dir_abs := ProjectSettings.globalize_path("user://test/phase8_wardens_echo")
	DirAccess.make_dir_recursive_absolute(dir_abs)
	for suf in ["", "-wal", "-shm", ".tmp"]:
		var p := ProjectSettings.globalize_path(TEST_DB_PATH + suf)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	var db := DBRef.new()
	db.configure_paths(TEST_DB_PATH, TEST_DB_PATH + ".tmp")
	db.assert_test_safe()
	db.init_db()
	return db


func _close_db(db: Object) -> void:
	if db != null:
		if db.has_method("close"):
			db.call("close")
		if db is Node:
			(db as Node).free()


func _save_party_to_db(db: Object, party: Array) -> void:
	var uids: Array[String] = []
	for i in range(party.size()):
		var pm: Object = party[i] as Object
		pm.set("location", "party")
		pm.set("box_index", 0)
		pm.set("box_slot", i)
		db.call("save_pokemon_instance", pm)
		uids.append(str(pm.get("uid")))
	db.call("set_party_slots", uids)


func _synth_species(dex: int) -> Dictionary:
	match dex:
		376:
			return {
				"dex": 376, "pokemon_id": 376,
				"base_stats": {"hp": 80, "atk": 135, "def": 130, "spa": 95, "spd": 90, "spe": 70},
				"types": ["steel", "psychic"], "abilities": [29], "catch_rate": 3,
				"weight_hg": 5500, "base_exp": 270, "growth_rate_id": 1, "gender_rate": -1, "base_happiness": 35,
				"mega_forms": [{
					"pokemon_id": 10076, "form": "mega",
					"base_stats": {"hp": 80, "atk": 145, "def": 150, "spa": 105, "spd": 110, "spe": 110},
					"types": ["steel", "psychic"], "ability_id": 181,
				}],
			}
		10076:
			return {
				"dex": 376, "species_dex": 376, "pokemon_id": 10076, "form": "mega",
				"base_stats": {"hp": 80, "atk": 145, "def": 150, "spa": 105, "spd": 110, "spe": 110},
				"types": ["steel", "psychic"], "abilities": [181], "ability_id": 181,
				"weight_hg": 9429, "base_exp": 270, "growth_rate_id": 1, "gender_rate": -1, "base_happiness": 35,
			}
		65:
			return {
				"dex": 65, "pokemon_id": 65,
				"base_stats": {"hp": 55, "atk": 50, "def": 45, "spa": 135, "spd": 95, "spe": 120},
				"types": ["psychic"], "abilities": [28, 98], "catch_rate": 50,
				"weight_hg": 480, "base_exp": 225, "growth_rate_id": 4, "gender_rate": 2, "base_happiness": 70,
			}
		328, 330:
			return {
				"dex": dex, "pokemon_id": dex,
				"base_stats": {"hp": 80, "atk": 100, "def": 80, "spa": 80, "spd": 80, "spe": 100},
				"types": ["ground", "dragon"], "abilities": [26], "catch_rate": 45,
				"weight_hg": 820, "base_exp": 234, "growth_rate_id": 4, "gender_rate": 4, "base_happiness": 70,
			}
		609:
			return {
				"dex": 609, "pokemon_id": 609,
				"base_stats": {"hp": 60, "atk": 55, "def": 90, "spa": 145, "spd": 90, "spe": 80},
				"types": ["ghost", "fire"], "abilities": [18, 49, 151], "catch_rate": 45,
				"weight_hg": 343, "base_exp": 234, "growth_rate_id": 4, "gender_rate": 4, "base_happiness": 70,
			}
		858:
			return {
				"dex": 858, "pokemon_id": 858,
				"base_stats": {"hp": 57, "atk": 90, "def": 95, "spa": 136, "spd": 103, "spe": 29},
				"types": ["psychic", "fairy"], "abilities": [131, 156], "catch_rate": 45,
				"weight_hg": 51, "base_exp": 255, "growth_rate_id": 1, "gender_rate": 8, "base_happiness": 50,
			}
		_:
			return {
				"dex": dex, "pokemon_id": dex,
				"base_stats": {"hp": 90, "atk": 105, "def": 95, "spa": 85, "spd": 90, "spe": 95},
				"types": ["steel"], "abilities": [29], "catch_rate": 45,
				"weight_hg": 500, "base_exp": 180, "growth_rate_id": 2, "gender_rate": 4, "base_happiness": 70,
			}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		89: return {"id": 89, "effect_type": "Move", "type": "ground", "damage_class": "physical", "power": 100, "accuracy": 100, "pp": 10, "priority": 0, "target": "allAdjacent", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		94: return {"id": 94, "effect_type": "Move", "type": "psychic", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		53: return {"id": 53, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		247: return {"id": 247, "effect_type": "Move", "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		309: return {"id": 309, "effect_type": "Move", "type": "steel", "damage_class": "physical", "power": 90, "accuracy": 90, "pp": 10, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		337: return {"id": 337, "effect_type": "Move", "type": "dragon", "damage_class": "physical", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		347: return {"id": 347, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "self", "boosts": {"spa": 1, "spd": 1}, "flags": ["snatch"], "meta": {"crit_rate": 0}}
		349: return {"id": 349, "effect_type": "Move", "type": "dragon", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "self", "boosts": {"atk": 1, "spe": 1}, "flags": ["snatch"], "meta": {"crit_rate": 0}}
		418: return {"id": 418, "effect_type": "Move", "type": "steel", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 30, "priority": 1, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		585: return {"id": 585, "effect_type": "Move", "type": "fairy", "damage_class": "special", "power": 95, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 50, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}


func _synth_learnset(dex: int) -> Array:
	match dex:
		330:
			return [{"level": 1, "move_id": 33}, {"level": 20, "move_id": 89}, {"level": 35, "move_id": 337}, {"level": 45, "move_id": 349}]
		609:
			return [{"level": 1, "move_id": 33}, {"level": 25, "move_id": 53}, {"level": 35, "move_id": 247}, {"level": 45, "move_id": 347}]
		858:
			return [{"level": 1, "move_id": 33}, {"level": 25, "move_id": 94}, {"level": 35, "move_id": 585}, {"level": 45, "move_id": 347}]
		_:
			return [{"level": 1, "move_id": 33}, {"level": 25, "move_id": 309}, {"level": 35, "move_id": 89}, {"level": 45, "move_id": 418}]


func _synth_tm_learnset(_dex: int) -> Array:
	return [89, 94, 53, 247, 347, 349]


func _make_weak_mon(uid: String, dex: int, lv: int) -> Object:
	var rng := RandomNumberGenerator.new()
	rng.seed = 25150 + dex + lv
	return PokemonRef.generate_wild(dex, lv, rng, {
		"uid": uid,
		"species_data": _synth_species(dex),
		"move_lookup": Callable(self, "_synth_move"),
		"moves": [33],
		"nature": 0,
		"ivs": [10, 10, 10, 10, 10, 10],
		"evs": [0, 0, 0, 0, 0, 0],
		"held_item_id": 0,
		"cache_dir": EMPTY_CACHE_DIR,
	})


func _complete_city_for_test(db: Object, place_id: String) -> void:
	var fin_area := NeighbourhoodsRef.finale_area_id(place_id)
	if fin_area.is_empty():
		fin_area = "hood:%s:finale" % place_id.trim_prefix("city:")
	db.upsert_neighbourhood_state(fin_area, place_id, 3, "test", 100)


func _load_story_modules() -> Dictionary:
	if not ResourceLoader.exists("res://story/wardens.gd"):
		return {"ok": false, "error": "missing res://story/wardens.gd"}
	if not ResourceLoader.exists("res://story/echo.gd"):
		return {"ok": false, "error": "missing res://story/echo.gd"}
	var w_scr := load("res://story/wardens.gd")
	var e_scr := load("res://story/echo.gd")
	if w_scr == null or e_scr == null:
		return {"ok": false, "error": "failed to load story scripts"}
	return {"ok": true, "Wardens": w_scr, "Echo": e_scr}


func _case_a_wardens_config_and_item_meta() -> String:
	var mods := _load_story_modules()
	if not bool(mods.get("ok", false)):
		return "(a): %s" % str(mods.get("error", ""))
	var Wardens = mods["Wardens"]
	var cfg: Dictionary = Wardens.load_config()
	if cfg.is_empty():
		return "(a): wardens.json failed to load"
	var ws: Array = Wardens.list_wardens()
	if ws.size() != 9:
		return "(a): expected 9 wardens, got %d" % ws.size()

	var fp_txt := FileAccess.get_file_as_string("res://config/famous_places.json")
	var fp_arr: Variant = JSON.parse_string(fp_txt)
	if not (fp_arr is Array):
		return "(a): failed to parse famous_places.json"
	var cities_by_region: Dictionary = {}
	for p_v in (fp_arr as Array):
		if p_v is Dictionary and str((p_v as Dictionary).get("kind", "")) == "city":
			var reg := str((p_v as Dictionary).get("region", ""))
			if not cities_by_region.has(reg):
				cities_by_region[reg] = []
			(cities_by_region[reg] as Array).append(str((p_v as Dictionary).get("id", "")))

	var meta_txt := FileAccess.get_file_as_string("res://config/battle_item_meta_gen8.json")
	var meta_root: Variant = JSON.parse_string(meta_txt)
	var meta_items: Dictionary = (meta_root as Dictionary).get("items", {}) as Dictionary if meta_root is Dictionary else {}

	var seen_ids := {}
	var seen_regions := {}
	var seen_anchors := {}
	var seen_perks := {}
	for w_v in ws:
		if not (w_v is Dictionary):
			return "(a): non-dict warden entry"
		var w: Dictionary = w_v as Dictionary
		var wid := str(w.get("id", ""))
		var reg := str(w.get("region", ""))
		var aid := str(w.get("anchor_id", ""))
		var pid := str(w.get("perk_id", ""))
		if wid.is_empty() or seen_ids.has(wid):
			return "(a): duplicate or empty warden id '%s'" % wid
		if reg.is_empty() or seen_regions.has(reg) or not cities_by_region.has(reg):
			return "(a): invalid or duplicate region '%s'" % reg
		if aid.is_empty() or seen_anchors.has(aid):
			return "(a): invalid or duplicate anchor_id '%s'" % aid
		if pid.is_empty() or seen_perks.has(pid):
			return "(a): invalid or duplicate perk_id '%s'" % pid
		seen_ids[wid] = true; seen_regions[reg] = true; seen_anchors[aid] = true; seen_perks[pid] = true
		if int(w.get("level", 0)) != 75 or int(w.get("rematch_level", 0)) != 90:
			return "(a): warden '%s' levels must be 75/90" % wid
		var req_cities: Array = w.get("required_cities", []) as Array
		var exp_cities: Array = cities_by_region[reg] as Array
		if req_cities.size() != 3:
			return "(a): warden '%s' expected 3 required_cities, got %d" % [wid, req_cities.size()]
		for rc in req_cities:
			if not exp_cities.has(str(rc)):
				return "(a): warden '%s' required city '%s' not in region '%s'" % [wid, str(rc), reg]
		var ace_dex := int(w.get("mega_ace_dex", 0))
		var ace_item := int(w.get("mega_ace_item_id", 0))
		var item_meta: Dictionary = meta_items.get(str(ace_item), {}) as Dictionary
		var mega_info: Dictionary = item_meta.get("mega", {}) as Dictionary
		if int(mega_info.get("species_dex", 0)) != ace_dex:
			return "(a): warden '%s' mega stone %d does not match ace dex %d (meta=%s)" % [wid, ace_item, ace_dex, str(mega_info)]
		var team: Array = w.get("team", []) as Array
		if team.is_empty():
			return "(a): warden '%s' empty team" % wid
		var last_slot: Dictionary = team[team.size() - 1] as Dictionary
		if int(last_slot.get("dex", 0)) != ace_dex or int(last_slot.get("held_item_id", 0)) != ace_item:
			return "(a): warden '%s' last team slot must be Mega ace %d holding %d" % [wid, ace_dex, ace_item]
		var dlg: Dictionary = w.get("dialogue", {}) as Dictionary
		for dk in dlg.keys():
			var dv: Variant = dlg[dk]
			var lines: Array = dv if dv is Array else ([str(dv)] if dv is String else [])
			for ln_v in lines:
				var ln := str(ln_v)
				if ln.length() > 120:
					return "(a): warden '%s' dialogue '%s' exceeds 120 chars (%d)" % [wid, str(dk), ln.length()]
				if ln.to_lower().find("phase") >= 0:
					return "(a): warden '%s' dialogue '%s' contains forbidden word" % [wid, str(dk)]
	if seen_regions.size() != 9:
		return "(a): expected 9 unique regions, got %d" % seen_regions.size()
	return ""


func _case_b_middle_atlantic_unlock_and_keystone_gate() -> String:
	var mods := _load_story_modules()
	if not bool(mods.get("ok", false)):
		return "(b): %s" % str(mods.get("error", ""))
	var Wardens = mods["Wardens"]
	var db := _open_clean_db()

	if Wardens.is_warden_unlocked(db, "warden_middle_atlantic"):
		_close_db(db); return "(b): Dex Ocampo unlocked with 0 cities complete"
	_complete_city_for_test(db, "city:new-york")
	if Wardens.is_warden_unlocked(db, "warden_middle_atlantic"):
		_close_db(db); return "(b): Dex Ocampo unlocked with only 1 city complete"
	_complete_city_for_test(db, "city:philadelphia")
	if Wardens.is_warden_unlocked(db, "warden_middle_atlantic"):
		_close_db(db); return "(b): Dex Ocampo unlocked with only 2 cities complete"
	_complete_city_for_test(db, "city:pittsburgh")
	if not Wardens.is_warden_unlocked(db, "warden_middle_atlantic"):
		_close_db(db); return "(b): Dex Ocampo stayed locked after all 3 Middle Atlantic cities completed"

	# Wave 1 of Amos Whitlock's Climb does not award anchor yet; blackout resets wave back to 1; Wave 2 awards anchor
	var c1: Dictionary = Wardens.record_warden_win(db, "warden_east_south_central", false, 1)
	if bool(c1.get("anchor_awarded", true)) or int(c1.get("next_wave", 0)) != 2:
		_close_db(db); return "(b): Climb wave 1 should advance to wave 2 without anchor: %s" % str(c1)
	if Wardens.get_next_climb_wave(db, "warden_east_south_central") != 2:
		_close_db(db); return "(b): expected next climb wave 2 after wave 1 win"
	Wardens.reset_climb_wave(db, "warden_east_south_central")
	if Wardens.get_next_climb_wave(db, "warden_east_south_central") != 1:
		_close_db(db); return "(b): reset_climb_wave failed to reset back to wave 1"
	Wardens.record_warden_win(db, "warden_east_south_central", false, 1)
	if Wardens.anchor_count(db) != 0:
		_close_db(db); return "(b): anchor_count after wave 1 expected 0"
	var c2: Dictionary = Wardens.record_warden_win(db, "warden_east_south_central", false, 2)
	if not bool(c2.get("anchor_awarded", false)) or Wardens.anchor_count(db) != 1:
		_close_db(db); return "(b): Climb wave 2 did not award anchor: %s" % str(c2)

	# 4 anchors -> has_keystone still 0; 5th anchor -> automatically sets has_keystone = 1
	var order := ["warden_new_england", "warden_middle_atlantic", "warden_south_atlantic", "warden_west_south_central"]
	for i in range(order.size()):
		var res: Dictionary = Wardens.record_warden_win(db, order[i], false, 0)
		var exp_count := i + 2
		if Wardens.anchor_count(db) != exp_count:
			_close_db(db); return "(b): expected anchor_count=%d got %d" % [exp_count, Wardens.anchor_count(db)]
		var ks := int((db.get_battle_settings() as Dictionary).get("has_keystone", 0))
		if exp_count < 5 and ks != 0:
			_close_db(db); return "(b): keystone unlocked prematurely at %d anchors" % exp_count
		if exp_count == 5:
			if ks != 1 or not bool(res.get("keystone_unlocked", false)):
				_close_db(db); return "(b): 5th anchor failed to unlock keystone (ks=%d res=%s)" % [ks, str(res)]
	if not Wardens.has_perk(db, "salvage"):
		_close_db(db); return "(b): missing salvage perk after beating Dex Ocampo"

	# Rematch win keeps anchor_count unchanged and records rematch
	var rm: Dictionary = Wardens.record_warden_win(db, "warden_middle_atlantic", true, 0)
	if Wardens.anchor_count(db) != 5 or not bool(rm.get("is_rematch", false)):
		_close_db(db); return "(b): rematch altered anchor count or flag: %s" % str(rm)
	_close_db(db)
	return ""


func _case_c_all_nine_trial_rules_and_live_dex_battle() -> String:
	var mods := _load_story_modules()
	if not bool(mods.get("ok", false)):
		return "(c): %s" % str(mods.get("error", ""))
	var Wardens = mods["Wardens"]
	var db := _open_clean_db()

	var p_party: Array = [
		_make_weak_mon("p1", 330, 72),
		_make_weak_mon("p2", 609, 72),
		_make_weak_mon("p3", 858, 72),
		_make_weak_mon("p4", 330, 70),
		_make_weak_mon("p5", 609, 70),
		_make_weak_mon("p6", 858, 70),
	]
	_save_party_to_db(db, p_party)

	var base_ctx := {
		"cache_dir": EMPTY_CACHE_DIR,
		"species_lookup": Callable(self, "_synth_species"),
		"move_lookup": Callable(self, "_synth_move"),
		"learnset_lookup": Callable(self, "_synth_learnset"),
		"tm_learnset_lookup": Callable(self, "_synth_tm_learnset"),
		"player_party": p_party,
		"is_night": false,
	}

	# 1. Maren Ashby (Long Night): blocked in daytime, allowed at night with medicine_cap_override=0
	var maren_day: Dictionary = Wardens.build_warden_battle_payload(db, "warden_new_england", base_ctx)
	if bool(maren_day.get("ok", true)) or str(maren_day.get("reason", "")) != "night_only":
		_close_db(db); return "(c1): Maren Ashby should require night: %s" % str(maren_day)
	var night_ctx := base_ctx.duplicate()
	night_ctx["is_night"] = true
	var maren_night: Dictionary = Wardens.build_warden_battle_payload(db, "warden_new_england", night_ctx)
	if not bool(maren_night.get("ok", false)) or int((maren_night["engine_opts"] as Dictionary).get("medicine_cap_override", -1)) != 0:
		_close_db(db); return "(c1): Maren Ashby night payload invalid: %s" % str(maren_night)

	# 2. Dex Ocampo (Brownout): party_limit=3, Lv 75, enemy_mega_allowed=true, 6 competitive Steel mons
	var dex_pay: Dictionary = Wardens.build_warden_battle_payload(db, "warden_middle_atlantic", base_ctx)
	var dex_eopts: Dictionary = dex_pay.get("engine_opts", {}) as Dictionary
	var dex_team: Array = dex_pay.get("enemy_instances", []) as Array
	if not bool(dex_pay.get("ok", false)) or int(dex_eopts.get("party_limit", 0)) != 3 or dex_team.size() != 6:
		_close_db(db); return "(c2): Dex Ocampo payload mismatch"
	if not bool(dex_eopts.get("enemy_mega_allowed", false)) or str(dex_eopts.get("ai_tier", "")) != "TACTICAL":
		_close_db(db); return "(c2): Dex Ocampo missing enemy_mega_allowed/tactical AI"
	var dex_ace: Object = dex_team[5] as Object
	if int(dex_ace.get("dex")) != 376 or int(dex_ace.get("held_item_id")) != 799 or int(dex_ace.get("level")) != 75:
		_close_db(db); return "(c2): Dex Ocampo ace mismatch"
	for iv_v in (dex_ace.get("ivs") as Array):
		if int(iv_v) != 31:
			_close_db(db); return "(c2): Dex Ocampo ace missing 31 IVs"

	# Rematch level 90 check
	var rm_ctx := base_ctx.duplicate()
	rm_ctx["is_rematch"] = true
	var dex_rm: Dictionary = Wardens.build_warden_battle_payload(db, "warden_middle_atlantic", rm_ctx)
	if int(((dex_rm["enemy_instances"] as Array)[0] as Object).get("level")) != 90:
		_close_db(db); return "(c2): Warden rematch level expected 90"

	# 3-8. Remaining trial modifiers
	var lucia: Dictionary = Wardens.build_warden_battle_payload(db, "warden_south_atlantic", base_ctx)
	if int((lucia["engine_opts"] as Dictionary).get("medicine_cap_override", -1)) != 2:
		_close_db(db); return "(c3): Lucia Rationing cap expected 2"

	var amos_w1: Dictionary = Wardens.build_warden_battle_payload(db, "warden_east_south_central", base_ctx)
	var amos2_ctx := base_ctx.duplicate(); amos2_ctx["wave"] = 2
	var amos_w2: Dictionary = Wardens.build_warden_battle_payload(db, "warden_east_south_central", amos2_ctx)
	if (amos_w1["enemy_instances"] as Array).size() != 3 or (amos_w2["enemy_instances"] as Array).size() != 3:
		_close_db(db); return "(c4): Amos Climb expected 3+3 waves"
	if int(((amos_w2["enemy_instances"] as Array)[2] as Object).get("held_item_id")) != 712:
		_close_db(db); return "(c4): Amos wave 2 ace missing Mega Stone 712"

	var rosa: Dictionary = Wardens.build_warden_battle_payload(db, "warden_west_south_central", base_ctx)
	if int((rosa["engine_opts"] as Dictionary).get("permanent_weather", 0)) != FieldStateRef.WEATHER_SUN:
		_close_db(db); return "(c5): Rosa Drought permanent weather mismatch"
	var ingrid: Dictionary = Wardens.build_warden_battle_payload(db, "warden_east_north_central", base_ctx)
	if int((ingrid["engine_opts"] as Dictionary).get("permanent_weather", 0)) != FieldStateRef.WEATHER_RAIN:
		_close_db(db); return "(c6): Ingrid Storm Season permanent weather mismatch"
	var calla: Dictionary = Wardens.build_warden_battle_payload(db, "warden_west_north_central", base_ctx)
	if int((calla["engine_opts"] as Dictionary).get("permanent_weather", 0)) != FieldStateRef.WEATHER_HAIL:
		_close_db(db); return "(c7): Calla Whiteout permanent weather mismatch"
	var silas: Dictionary = Wardens.build_warden_battle_payload(db, "warden_mountain", base_ctx)
	if not bool((silas["engine_opts"] as Dictionary).get("fog_bank", false)):
		_close_db(db); return "(c8): Silas Fog Bank flag missing"

	# 9. June Okafor (The Mirror): 4 fixed + 2 competitive copies of player party species
	var june: Dictionary = Wardens.build_warden_battle_payload(db, "warden_pacific", base_ctx)
	var june_team: Array = june.get("enemy_instances", []) as Array
	if june_team.size() != 6:
		_close_db(db); return "(c9): June Okafor expected 6 mons (4 fixed + 2 mirrors), got %d" % june_team.size()
	var mirror_dexes: Array[int] = []
	for jm in june_team:
		mirror_dexes.append(int((jm as Object).get("dex")))
	if not mirror_dexes.has(330) or not mirror_dexes.has(609):
		_close_db(db); return "(c9): June Okafor team missing player mirror species 330/609: %s" % str(mirror_dexes)
	if int((june_team[5] as Object).get("dex")) != 65 or int((june_team[5] as Object).get("held_item_id")) != 718:
		_close_db(db); return "(c9): June Okafor ace must remain #65 holding 718"

	# Live BattleEngine execution vs Dex Ocampo: confirms party_limit=3 trimming AND Mega Evolution of ace #376 -> #10076
	var eng := BattleEngineRef.new(
		BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "all_chances": "never", "secondary": 99}),
		EMPTY_CACHE_DIR,
		Callable(self, "_synth_species"),
		Callable(self, "_synth_move")
	)
	var dex_live_opts: Dictionary = dex_eopts.duplicate(true)
	dex_live_opts["field_effects_enabled"] = 0
	dex_live_opts["seed"] = 25160
	var st: Dictionary = eng.call("start_trainer_battle", p_party, [dex_ace], {"difficulty": "standard", "field_effects_enabled": 0}, dex_live_opts)
	if not bool(st.get("ok", false)):
		_close_db(db); return "(c_live): start_trainer_battle failed: %s" % str(st)
	var b: Object = eng.get("battle")
	var s0_pokes: Array = (b.get("sides")[0] as Object).get("pokemon") as Array
	if s0_pokes.size() != 3:
		_close_db(db); return "(c_live): Brownout party_limit=3 expected 3 player battlers, got %d" % s0_pokes.size()
	eng.call("submit_player_choice", "move 1")
	var e_act: Object = (b.get("sides")[1] as Object).call("active_battler")
	if int(e_act.get("pokemon_id")) != 10076:
		_close_db(db); return "(c_live): Dex Ocampo ace #376 did not Mega Evolve to #10076 (got %d)" % int(e_act.get("pokemon_id"))
	_close_db(db)
	return ""


func _drop_iv(iv: Node2D) -> void:
	if iv != null and is_instance_valid(iv):
		if iv.get_parent() != null:
			iv.get_parent().remove_child(iv)
		iv.free()


func _person_id_at(iv: Node2D, tile: Vector2i) -> String:
	var entry: Dictionary = (iv.get("_npc_entries_by_pos") as Dictionary).get(tile, {})
	return str((entry.get("npc", {}) as Dictionary).get("id", ""))


## A Warden who can be met is somebody you can see (F246): drawn, solid, turned the right way, and in nobody's way.
func _check_warden_stands(iv: Node2D, at: Vector2i, id: String, sprite: String, facing: String) -> String:
	if _person_id_at(iv, at) != id:
		return "%s isn't standing at %s" % [id, str(at)]
	var drawn: Sprite2D = ((iv.get("_npc_entries_by_pos") as Dictionary)[at] as Dictionary)["sprite"]
	var want: Texture2D = TrainerPicturesRef.street_texture(sprite, facing)
	if want == null or drawn.texture == null or drawn.texture.get_image().get_data() != want.get_image().get_data():
		return "%s isn't drawn as their own street figure facing %s" % [id, facing]
	var fd: Dictionary = ((iv.get("_compiled") as Dictionary)["floors"] as Array)[int(iv.get("_floor_index"))]
	var w := int(fd["w"])
	var mask: PackedByteArray = (iv.get("_block_mask") as PackedByteArray).duplicate()
	if mask[at.y * w + at.x] != 1:
		return "%s can be walked through" % id
	var with_them := _reach(mask, w, (fd["door_mats"] as Array)[0])
	mask[at.y * w + at.x] = 0
	var without := _reach(mask, w, (fd["door_mats"] as Array)[0])
	if without - with_them != 1:
		return "%s cuts off %d tiles of the room" % [id, without - with_them - 1]
	return ""


func _reach(mask: PackedByteArray, w: int, from: Vector2i) -> int:
	var seen := {from: true}
	var todo: Array[Vector2i] = [from]
	while not todo.is_empty():
		var t: Vector2i = todo.pop_back()
		for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n := t + d
			if n.x < 0 or n.y < 0 or n.x >= w or n.y * w + n.x >= mask.size() or seen.has(n) or mask[n.y * w + n.x] != 0:
				continue
			seen[n] = true
			todo.append(n)
	return seen.size()


func _case_d_grand_central_live_warden_trigger() -> String:
	var mods := _load_story_modules()
	if not bool(mods.get("ok", false)):
		return "(d): %s" % str(mods.get("error", ""))
	var db := _open_clean_db()
	_save_party_to_db(db, [_make_weak_mon("gp1", 330, 75), _make_weak_mon("gp2", 609, 75), _make_weak_mon("gp3", 858, 75), _make_weak_mon("gp4", 330, 75)])

	var iv: Node2D = InteriorViewRef.new()
	add_child(iv)
	iv.set("_encounter_species_lookup", Callable(self, "_synth_species"))
	iv.set("_encounter_move_lookup", Callable(self, "_synth_move"))
	var ok_load: bool = bool(iv.call("load_interior", "new-york:grand-central", 0, EMPTY_CACHE_DIR, true))
	if not ok_load:
		_drop_iv(iv); _close_db(db); return "(d): failed to load new-york:grand-central"
	iv.call("enable_walking", Vector2i(6, 13), "N", {"place_id": "city:new-york", "return_area_id": "hood:new-york:grand-central"}, null, db)
	var pw: Object = iv.call("get_player_walker")
	if pw != null:
		pw.set("live_input_enabled", false)

	_captured_warden_payload = {}
	iv.connect("trainer_battle_requested", func(pl: Dictionary): _captured_warden_payload = pl.duplicate(true))

	# 1. Before the Middle Atlantic is complete nobody stands there, and the staff door is a sign
	if _person_id_at(iv, Vector2i(6, 13)) != "":
		_drop_iv(iv); _close_db(db); return "(d1): Dex Ocampo stands in the hall before their cities are done"
	var hit_locked: bool = bool(iv.call("trigger_interact_for_walker"))
	if not hit_locked:
		_drop_iv(iv); _close_db(db); return "(d1): trigger_interact_for_walker returned false at Grand Central staff door"
	var dlg1: Control = iv.get("_dialogue_box") as Control
	var locked_txt := str(dlg1.call("current_text")) if (dlg1 != null and dlg1.has_method("current_text")) else ""
	if locked_txt.find("staff door") < 0:
		_drop_iv(iv); _close_db(db); return "(d1): expected original staff door sign when locked, got '%s'" % locked_txt
	if dlg1 != null and dlg1.has_method("close"):
		dlg1.call("close")
	var p_warden_locked: Dictionary = iv.get("_pending_warden_prompt") as Dictionary
	if not p_warden_locked.is_empty():
		_drop_iv(iv); _close_db(db); return "(d1): pending warden prompt populated while locked"

	# 2. Complete all 3 Middle Atlantic cities -> Dex Ocampo stands in front of the staff door and offers the trial
	_complete_city_for_test(db, "city:new-york")
	_complete_city_for_test(db, "city:philadelphia")
	_complete_city_for_test(db, "city:pittsburgh")
	iv.call("trigger_interact_for_walker")
	if not (iv.get("_pending_warden_prompt") as Dictionary).is_empty() or str((iv.get("_dialogue_box") as Control).call("current_text")).find("staff door") < 0:
		_drop_iv(iv); _close_db(db); return "(d2): a Warden nobody can see answered"
	(iv.get("_dialogue_box") as Control).call("close")
	iv.call("enable_walking", Vector2i(5, 13), "E", {"place_id": "city:new-york", "return_area_id": "hood:new-york:grand-central"}, null, db)
	var stands := _check_warden_stands(iv, Vector2i(6, 13), "warden_middle_atlantic", "ocampo", "S")
	if not stands.is_empty():
		_drop_iv(iv); _close_db(db); return "(d2): " + stands

	var hit_open: bool = bool(iv.call("trigger_interact_for_walker"))
	stands = _check_warden_stands(iv, Vector2i(6, 13), "warden_middle_atlantic", "ocampo", "W")
	if not stands.is_empty():
		_drop_iv(iv); _close_db(db); return "(d2): after speaking, " + stands
	if not hit_open:
		_drop_iv(iv); _close_db(db); return "(d2): trigger_interact_for_walker returned false when Dex Ocampo unlocked"
	var dlg2: Control = iv.get("_dialogue_box") as Control
	if dlg2 == null or not dlg2.visible:
		_drop_iv(iv); _close_db(db); return "(d2): Dex Ocampo intro dialogue did not open"
	# Advance intro dialogue to close -> opens Yes/No trial prompt
	var guard := 0
	while dlg2.visible and guard < 10:
		guard += 1
		if dlg2.has_method("advance_or_close"):
			dlg2.call("advance_or_close")
		elif dlg2.has_method("close"):
			dlg2.call("close")
			break
	var prompt: Control = iv.call("get_trainer_battle_prompt") as Control
	if prompt == null or not prompt.visible:
		_drop_iv(iv); _close_db(db); return "(d2): Dex Ocampo Yes/No battle prompt did not open after intro dialogue"
	# Decline once -> decline dialogue appears, no battle emitted
	iv.call("_on_trainer_battle_prompt_decided", false)
	if not _captured_warden_payload.is_empty():
		_drop_iv(iv); _close_db(db); return "(d2): declining Dex Ocampo still emitted battle payload"
	if dlg2 != null and dlg2.visible and dlg2.has_method("close"):
		dlg2.call("close")

	# Interact again and accept -> emits Dex Ocampo trial payload
	iv.call("trigger_interact_for_walker")
	guard = 0
	while dlg2 != null and dlg2.visible and guard < 10:
		guard += 1
		dlg2.call("advance_or_close")
	iv.call("_on_trainer_battle_prompt_decided", true)
	if str(_captured_warden_payload.get("warden_id", "")) != "warden_middle_atlantic":
		_drop_iv(iv); _close_db(db); return "(d2): trainer_battle_requested missing warden_middle_atlantic: %s" % str(_captured_warden_payload)
	if int((_captured_warden_payload.get("engine_opts", {}) as Dictionary).get("party_limit", 0)) != 3:
		_drop_iv(iv); _close_db(db); return "(d2): live Dex Ocampo payload missing party_limit=3"
	if int(_captured_warden_payload.get("able_party_count", 0)) != 4:
		_drop_iv(iv); _close_db(db); return "(d2): live Dex Ocampo payload expected able_party_count=4, got %s" % str(_captured_warden_payload.get("able_party_count", 0))
	if (_captured_warden_payload.get("enemy_instances", []) as Array).size() != 6:
		_drop_iv(iv); _close_db(db); return "(d2): live Dex Ocampo payload expected 6 mons"

	_drop_iv(iv)
	_close_db(db)
	return ""


func _case_e_echo_perfected_mirror_and_place_resolution() -> String:
	var mods := _load_story_modules()
	if not bool(mods.get("ok", false)):
		return "(e): %s" % str(mods.get("error", ""))
	var Wardens = mods["Wardens"]
	var Echo = mods["Echo"]
	var db := _open_clean_db()

	var party: Array = [
		_make_weak_mon("ep1", 330, 72),
		_make_weak_mon("ep2", 609, 97),
		_make_weak_mon("ep3", 858, 100),
	]
	_save_party_to_db(db, party)

	# 8 anchors -> Echo locked
	var all_ws: Array = Wardens.list_wardens()
	for i in range(8):
		var wid := str((all_ws[i] as Dictionary).get("id", ""))
		Wardens.record_warden_win(db, wid, false, 2 if wid == "warden_east_south_central" else 0)
	if Echo.is_echo_unlocked(db):
		_close_db(db); return "(e1): Echo unlocked at 8 anchors"
	var locked_pl: Dictionary = Echo.build_echo_battle_payload(db, {"cache_dir": EMPTY_CACHE_DIR})
	if bool(locked_pl.get("ok", true)) or str(locked_pl.get("reason", "")) != "anchors_required":
		_close_db(db); return "(e1): Echo payload did not refuse at 8 anchors: %s" % str(locked_pl)

	# 9th anchor -> Echo unlocked
	var last_wid := str((all_ws[8] as Dictionary).get("id", ""))
	Wardens.record_warden_win(db, last_wid, false, 0)
	if not Echo.is_echo_unlocked(db):
		_close_db(db); return "(e2): Echo still locked at 9 anchors"

	# Place resolution: most in-game days wins; ties break to earliest unlocked_at
	db.insert_distort_entry("city:philadelphia", 200, "spread")
	db.insert_distort_entry("city:new-york", 100, "starter")
	db.insert_distort_entry("city:pittsburgh", 300, "spread")
	db.record_place_familiarity_day("city:new-york", 1)
	db.record_place_familiarity_day("city:new-york", 2)
	db.record_place_familiarity_day("city:philadelphia", 1)
	db.record_place_familiarity_day("city:philadelphia", 2)
	db.record_place_familiarity_day("city:pittsburgh", 1)
	if Echo.resolve_echo_place(db) != "city:new-york":
		_close_db(db); return "(e3): tie-break expected earliest opened city:new-york, got '%s'" % Echo.resolve_echo_place(db)
	db.record_place_familiarity_day("city:philadelphia", 3)
	if Echo.resolve_echo_place(db) != "city:philadelphia":
		_close_db(db); return "(e3): most-days expected city:philadelphia, got '%s'" % Echo.resolve_echo_place(db)

	# Perfected mirror team + battle payload
	var echo_pl: Dictionary = Echo.build_echo_battle_payload(db, {
		"cache_dir": EMPTY_CACHE_DIR,
		"species_lookup": Callable(self, "_synth_species"),
		"move_lookup": Callable(self, "_synth_move"),
		"learnset_lookup": Callable(self, "_synth_learnset"),
		"tm_learnset_lookup": Callable(self, "_synth_tm_learnset"),
		"player_party": party,
	})
	if not bool(echo_pl.get("ok", false)) or str(echo_pl.get("place_id", "")) != "city:philadelphia":
		_close_db(db); return "(e4): Echo payload failed or wrong place_id: %s" % str(echo_pl)
	var eo: Dictionary = echo_pl.get("engine_opts", {}) as Dictionary
	if str(eo.get("ai_tier", "")) != "TACTICAL" or int(eo.get("medicine_cap_override", -1)) != 0 or bool(eo.get("can_flee", true)):
		_close_db(db); return "(e4): Echo battle rules mismatch: %s" % str(eo)

	var et: Array = echo_pl.get("enemy_instances", []) as Array
	var exp_dexes: Array[int] = [330, 609, 858]
	var exp_levels: Array[int] = [77, 100, 100]
	if et.size() != 3:
		_close_db(db); return "(e4): Echo team size expected 3, got %d" % et.size()
	for i in range(3):
		var em: Object = et[i] as Object
		if int(em.get("dex")) != exp_dexes[i] or int(em.get("level")) != exp_levels[i]:
			_close_db(db); return "(e4): Echo slot %d expected dex=%d lv=%d got dex=%d lv=%d" % [i, exp_dexes[i], exp_levels[i], int(em.get("dex")), int(em.get("level"))]
		for iv_v in (em.get("ivs") as Array):
			if int(iv_v) != 31:
				_close_db(db); return "(e4): Echo slot %d missing 31 IVs" % i
		var ev_sum := 0
		for ev_v in (em.get("evs") as Array):
			ev_sum += int(ev_v)
		if ev_sum != 508:
			_close_db(db); return "(e4): Echo slot %d expected 508 EVs, got %d" % [i, ev_sum]
		if int(em.get("held_item_id")) <= 0:
			_close_db(db); return "(e4): Echo slot %d missing competitive held item" % i
		var mv_ids: Array[int] = []
		for mv_d in (em.get("moves") as Array):
			mv_ids.append(int((mv_d as Dictionary).get("move_id", 0)))
		if mv_ids.size() < 3 or (mv_ids.size() == 1 and mv_ids[0] == 33):
			_close_db(db); return "(e4): Echo slot %d did not generate competitive moveset: %s" % [i, str(mv_ids)]

	# Original player party untouched; female battle-form species (#678, gender=2) preserves effective_form() cleanly
	if int((party[0] as Object).get("level")) != 72 or int((party[0] as Object).get("held_item_id")) != 0:
		_close_db(db); return "(e5): player party mutated by build_echo_team"
	var fem_mon := _make_weak_mon("ep_fem", 678, 80)
	fem_mon.set("gender", 2)
	var fem_echo: Array = Echo.build_echo_team([fem_mon], {
		"cache_dir": EMPTY_CACHE_DIR,
		"species_lookup": Callable(self, "_synth_species"),
		"move_lookup": Callable(self, "_synth_move"),
		"learnset_lookup": Callable(self, "_synth_learnset"),
		"tm_learnset_lookup": Callable(self, "_synth_tm_learnset"),
	})
	if fem_echo.is_empty() or str((fem_echo[0] as Object).call("effective_form")) != "female":
		_close_db(db); return "(e5): female battle-form species #678 did not preserve female form"
	if str((et[0] as Object).call("effective_form")) == "<null>":
		_close_db(db); return "(e5): standard Echo mon received invalid <null> form"

	# Record Echo defeat persistence
	if Echo.has_defeated_echo(db):
		_close_db(db); return "(e5): Echo marked defeated before win"
	var def_res: Dictionary = Echo.record_echo_defeat(db, "city:philadelphia")
	if not Echo.has_defeated_echo(db) or int(def_res.get("clears", 0)) != 1:
		_close_db(db); return "(e5): Echo defeat did not persist: %s" % str(def_res)

	_close_db(db)
	return ""


func _case_f_every_warden_you_can_meet_keeps_their_promise() -> String:
	var mods := _load_story_modules()
	if not bool(mods.get("ok", false)):
		return "(f): %s" % str(mods.get("error", ""))
	var Wardens = mods["Wardens"]
	if not (Wardens as Script).get_script_constant_map().has("BUILT_PERKS"):
		return "(f): cannot read BUILT_PERKS on Wardens"
	var built: Array = Wardens.BUILT_PERKS
	var meetable := 0
	for w_v in Wardens.list_wardens():
		if not (w_v is Dictionary):
			continue
		var w: Dictionary = w_v as Dictionary
		var req: Array = w.get("required_cities", []) as Array
		if req.is_empty():
			continue
		var all_ready := true
		for cid_v in req:
			if not NeighbourhoodsRef.is_ready(str(cid_v)):
				all_ready = false
				break
		if all_ready:
			meetable += 1
			var perk_id := str(w.get("perk_id", "")).strip_edges().to_lower()
			if not built.has(perk_id):
				return "%s can be met, but the perk '%s' does nothing: build it first (F230)" % [str(w.get("name", "")), perk_id]
	if meetable != 1:
		return "(f): expected exactly 1 meetable Warden today, got %d" % meetable
	var db := _open_clean_db()
	Wardens.record_warden_win(db, "warden_new_england", false, 0)
	if not Wardens.has_anchor(db, "anchor_new_england"):
		_close_db(db); return "(f): New England Anchor was not recorded"
	if Wardens.has_perk(db, "lamp"):
		_close_db(db); return "(f): unbuilt perk 'lamp' must return false even with New England Anchor held"
	_close_db(db)
	return ""


func _case_g_wardens_words_and_keystone_lines() -> String:
	var mods := _load_story_modules()
	if not bool(mods.get("ok", false)):
		return "(g): %s" % str(mods.get("error", ""))
	var Wardens = mods["Wardens"]
	var Echo = mods["Echo"]
	var cfg: Dictionary = Wardens.load_config()
	var cfg_kl: Array = cfg.get("keystone_lines", []) as Array if cfg.get("keystone_lines") is Array else []
	var cfg_echo_d: Dictionary = cfg.get("echo", {}) as Dictionary if cfg.get("echo") is Dictionary else {}
	var cfg_el: Array = cfg_echo_d.get("defeat_lines", []) as Array if cfg_echo_d.get("defeat_lines") is Array else []
	if cfg_kl.size() != 2 or cfg_el.size() != 2:
		return "(g): wardens.json missing keystone_lines (%d) or echo.defeat_lines (%d)" % [cfg_kl.size(), cfg_el.size()]
	var db := _open_clean_db()
	var w1: Dictionary = Wardens.record_warden_win(db, "warden_east_south_central", false, 1)
	if str(w1.get("speaker", "")) != "Amos Whitlock" or not (w1.get("keystone_lines", ["x"]) as Array).is_empty():
		_close_db(db); return "(g): wave 1 answer missing speaker or non-empty keystone_lines: %s" % str(w1)
	Wardens.record_warden_win(db, "warden_east_south_central", false, 2)
	for wid in ["warden_new_england", "warden_south_atlantic", "warden_west_south_central"]:
		var r_pre: Dictionary = Wardens.record_warden_win(db, wid, false, 0)
		if str(r_pre.get("speaker", "")).is_empty() or not (r_pre.get("keystone_lines", ["x"]) as Array).is_empty():
			_close_db(db); return "(g): pre-5th anchor win malformed: %s" % str(r_pre)
	var r5: Dictionary = Wardens.record_warden_win(db, "warden_middle_atlantic", false, 0)
	if not bool(r5.get("keystone_unlocked", false)) or str(r5.get("speaker", "")) != "Dex Ocampo":
		_close_db(db); return "(g): 5th anchor win speaker/unlock mismatch: %s" % str(r5)
	if (r5.get("keystone_lines", []) as Array) != cfg_kl:
		_close_db(db); return "(g): 5th anchor keystone_lines mismatch: %s vs %s" % [str(r5.get("keystone_lines", [])), str(cfg_kl)]
	var r5_lines: Array = r5.get("lines", []) as Array
	for kl_v in cfg_kl:
		if r5_lines.has(str(kl_v)):
			_close_db(db); return "(g): 5th anchor lines must not contain keystone_lines: %s" % str(r5_lines)
	for ln_v in r5_lines:
		if str(ln_v).contains("Keystone") or str(ln_v).contains("Mega Evolution"):
			_close_db(db); return "(g): 5th anchor lines still hold Keystone narrator text: %s" % str(ln_v)
	var eres: Dictionary = Echo.record_echo_defeat(db, "city:philadelphia")
	if (eres.get("lines", []) as Array) != cfg_el:
		_close_db(db); return "(g): Echo defeat lines mismatch: %s vs %s" % [str(eres.get("lines", [])), str(cfg_el)]
	_close_db(db)
	return ""


func run_test() -> bool:
	var cases: Array[Array] = [
		["every_warden_you_can_meet_keeps_their_promise", Callable(self, "_case_f_every_warden_you_can_meet_keeps_their_promise")],
		["wardens_words_and_keystone_lines", Callable(self, "_case_g_wardens_words_and_keystone_lines")],
		["a_wardens_config_and_item_meta", Callable(self, "_case_a_wardens_config_and_item_meta")],
		["b_middle_atlantic_unlock_and_keystone_gate", Callable(self, "_case_b_middle_atlantic_unlock_and_keystone_gate")],
		["c_all_nine_trial_rules_and_live_dex_battle", Callable(self, "_case_c_all_nine_trial_rules_and_live_dex_battle")],
		["d_grand_central_live_warden_trigger", Callable(self, "_case_d_grand_central_live_warden_trigger")],
		["e_echo_perfected_mirror_and_place_resolution", Callable(self, "_case_e_echo_perfected_mirror_and_place_resolution")],
	]
	var status: Array[String] = []
	var failed := false
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if not err.is_empty():
			push_error("FAIL [phase8_wardens_and_echo_test]: %s" % err)
			failed = true
			break
		status.append("%s=PASS" % str(pair[0]))
	if failed:
		return false
	print("[PHASE8 WARDENS AND ECHO TEST OK] %s" % " ".join(status))
	return true
