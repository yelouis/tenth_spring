extends Node

## game/tests/dexnav_test.gd — Item 141 (Phase 6 Slice P6-5: DexNav Search Bar & Rustling Patch)
## Contract: docs/implementation_plan_encounters_and_catching.md §4.4, §6.2, §7 P6-5, §7h;
##           Decision 97A, Decision 108, F137 real Input.parse_input_event keyboard tests.

const DexNavServiceScr := preload("res://encounters/dexnav_service.gd")
const DexNavBarScr := preload("res://ui/dexnav_bar.gd")
const EncounterRollerScr := preload("res://encounters/encounter_roller.gd")
const SpawnDirectorScr := preload("res://encounters/spawn_director.gd")
const TileSynth2Scr := preload("res://world/tile_synth/tile_synth2.gd")
const PlayerSpritesScr := preload("res://world/player_sprites.gd")
const WalkerGridScr := preload("res://world/caricature/caricature_walker_grid.gd")
const MapViewScene := preload("res://world/map_view.tscn")

const TEST_DB := "user://test/dexnav_test.db"
const TEST_TMP := "user://test/dexnav_test.db.tmp"
const BATTLE_UI_CFG := "res://config/emerald_battle_ui_map.json"

func _cleanup_db_files() -> void:
	DB.close()
	for p in [TEST_DB, TEST_DB + "-wal", TEST_DB + "-shm", TEST_TMP]:
		var gp := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(gp): DirAccess.remove_absolute(gp)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _open_test_db(fresh: bool) -> bool:
	if fresh: _cleanup_db_files()
	else: DB.close()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
	DB.configure_paths(TEST_DB, TEST_TMP)
	if not DB.assert_test_safe(): return false
	DB.init_db()
	return DB.is_open()

func _cleanup() -> void:
	PlayerSpritesScr.clear_tall_grass_test_textures()
	DexNavBarScr.clear_icon_cache()
	_cleanup_db_files()

func _fail(msg: String) -> bool:
	push_error("FAIL dexnav_test: " + msg); _cleanup(); return false

func _send_key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode; ev.physical_keycode = keycode; ev.pressed = true; ev.echo = false
	Input.parse_input_event(ev); Input.flush_buffered_events()
	var up := InputEventKey.new()
	up.keycode = keycode; up.physical_keycode = keycode; up.pressed = false
	Input.parse_input_event(up); Input.flush_buffered_events()

func _synth_sp(dex: int) -> Dictionary:
	return {"dex": dex, "types": ["normal"], "base_stats": {"hp": 50, "atk": 55, "def": 45, "spa": 40, "spd": 40, "spe": 60}, "gender_rate": 4, "ability_ids": [51, 0], "hidden_ability_id": 120, "catch_rate": 255, "base_exp": 49, "growth_rate": "medium-slow", "ev_yield": {"spe": 1}}

func _synth_mv(mid: int) -> Dictionary:
	return {"id": mid, "type": "normal", "category": "physical", "power": 40, "accuracy": 100, "pp": 35}

func _make_rustle_frames() -> Dictionary:
	var out := {}
	for i in range(5):
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
		var c := Color8(48 + i * 24, 164 + i * 12, 52 + i * 8, 255)
		for y in range(16, 32):
			for x in range(4, 28): img.set_pixel(x, y, c)
		out[i] = ImageTexture.create_from_image(img)
	return out

func _make_synth_map(w: int, h: int, fill_cls: int = TileSynth2Scr.TILE_GRASS) -> Dictionary:
	var cls := PackedByteArray(); cls.resize(w * h); cls.fill(fill_cls)
	var vbuf := PackedByteArray(); vbuf.resize(w * h); vbuf.fill(0)
	var mbuf := PackedByteArray(); mbuf.resize(w * h); mbuf.fill(0)
	var solid := PackedByteArray(); solid.resize(w * h); solid.fill(0)
	return {"w": w, "h": h, "origin": Vector2i.ZERO, "rows": 1, "class": cls, "variant": vbuf, "mask": mbuf, "solid_mask": solid, "openings": [], "street_pokemon": []}

func _set_tile(comp: Dictionary, x: int, y: int, cls_val: int, is_solid: int = 0) -> void:
	var w := int(comp["w"]); var idx := y * w + x
	var cb: PackedByteArray = comp["class"]; cb[idx] = cls_val; comp["class"] = cb
	var sb: PackedByteArray = comp["solid_mask"]; sb[idx] = is_solid; comp["solid_mask"] = sb

func _check_focus_none_recursive(node: Node) -> String:
	if node is Control and (node as Control).focus_mode != Control.FOCUS_NONE:
		return "F137 focus_mode != FOCUS_NONE on %s" % node.name
	for ch in node.get_children():
		var err := _check_focus_none_recursive(ch)
		if err != "": return err
	return ""

func _load_charmap() -> Dictionary:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(BATTLE_UI_CFG))
	return ((doc as Dictionary).get("fonts", {}) as Dictionary).get("charmap", {}) if doc is Dictionary else {}

func _case_species_list_and_bonuses() -> String:
	var pmap := {43: {"seen": 1, "caught": 0, "search_level": 12}, 396: {"seen": 1, "caught": 1, "search_level": 1200}}
	var day_list := DexNavServiceScr.build_area_species_list({"zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "day"}, null, pmap)
	if day_list.size() != 89: return "parkland day size=%d expected 89" % day_list.size()
	var seen_set := {}; var leg_arr: Array = SpawnDirectorScr.get_spawn_tables().get("excluded_legendary_mythical_dex", [])
	var share_sum := 0.0; var e43 := {}; var e163 := {}; var e396 := {}; var e10 := {}
	for e in day_list:
		var dx := int(e["dex"])
		if seen_set.has(dx): return "duplicate dex #%d" % dx
		seen_set[dx] = true
		if dx in [328, 607, 856]: return "excluded first partner #%d leaked" % dx
		if leg_arr.has(dx): return "legendary #%d leaked" % dx
		share_sum += float(e["effective_share"])
		if dx == 43: e43 = e
		elif dx == 163: e163 = e
		elif dx == 396: e396 = e
		elif dx == 10: e10 = e
	if absf(share_sum - 1.0) > 0.001: return "share_sum=%f != 1.0" % share_sum
	if absf(float(e43["effective_share"]) - 0.020928) > 0.0001: return "V-Pool day #43 mismatch: %s" % str(e43)
	if int(day_list[0]["dex"]) != 163 or str(e163.get("pool", "")) != "both" or absf(float(e163.get("effective_share", 0.0)) - 0.026301) > 0.0001: return "V-Pool day #163 mismatch: %s" % str(day_list[0])
	if bool(e43["is_silhouette"]) or bool(e43["caught"]) or int(e43["search_level"]) != 12: return "seen entry flags wrong"
	if bool(e396["is_silhouette"]) or not bool(e396["caught"]) or int(e396["search_level"]) != 999: return "caught/clamp flags wrong"
	if not bool(e10.get("is_silhouette", false)): return "unseen entry #10 not silhouette"

	var night_list := DexNavServiceScr.build_area_species_list({"zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "night"})
	if int(night_list[0]["dex"]) != 163 or int(night_list[1]["dex"]) != 10: return "V-Pool night top2 mismatch: %s %s" % [str(night_list[0]), str(night_list[1])]
	if not DexNavServiceScr.build_area_species_list({"zone": "", "area_kind": "camp"}).is_empty(): return "camp list must be empty"
	if not DexNavServiceScr.build_area_species_list({"zone": "ruins", "in_haunted_interior": true}).is_empty(): return "haunted interior list must be empty"

	var vecs := [[0,0,0,0.0,0,0],[4,0,0,0.0,0,0],[5,0,1,0.0,0,0],[5,5,2,0.0,1,1],[10,0,1,0.15,0,0],[25,5,3,0.20,1,1],[50,5,3,0.25,1,1],[50,20,3,0.25,4,2],[50,50,3,0.25,10,4],[50,60,3,0.25,10,4]]
	for v in vecs:
		if DexNavServiceScr.compute_potential_stars(v[0], v[1]) != v[2]: return "V-Bonus iv31 fail %s" % str(v)
		if absf(DexNavServiceScr.compute_ha_chance(v[0]) - float(v[3])) > 0.001: return "V-Bonus ha fail %s" % str(v)
		if DexNavServiceScr.compute_level_boost(v[1]) != v[4]: return "V-Bonus lv+ fail %s" % str(v)
		if DexNavServiceScr.compute_shiny_rerolls(v[1]) != v[5]: return "V-Bonus shiny+ fail %s" % str(v)
	if str(DexNavServiceScr.format_direction_hint(Vector2i(5, 5), Vector2i(5, 5))["label"]) != "HERE": return "hint HERE fail"
	if str(DexNavServiceScr.format_direction_hint(Vector2i(5, 5), Vector2i(11, 4))["label"]) != "E 7t": return "hint E 7t fail"
	if str(DexNavServiceScr.format_direction_hint(Vector2i(5, 5), Vector2i(9, 2))["label"]) != "NE 7t": return "hint NE 7t fail"
	return ""

func _case_reachability_and_street_pokemon() -> String:
	var comp := _make_synth_map(24, 24, TileSynth2Scr.TILE_ROAD)
	var player_l := Vector2i(6, 10)
	var player_g := WalkerGridScr.local_to_global(comp, player_l.x, player_l.y)
	# Solid grass tile (prop), water, walled-off grass pocket surrounded by water
	_set_tile(comp, 10, 10, TileSynth2Scr.TILE_TALL_GRASS, 1)
	for wy in range(5, 8):
		for wx in range(14, 17): _set_tile(comp, wx, wy, TileSynth2Scr.TILE_WATER)
	_set_tile(comp, 15, 6, TileSynth2Scr.TILE_TALL_GRASS)
	# Uncleared street mon on grass, plus cleared street mon on grass blocking 1-tile corridor to valid grass (14,12)
	for wy in range(11, 14): _set_tile(comp, 12, wy, TileSynth2Scr.TILE_WATER)
	for wx in range(12, 16): _set_tile(comp, wx, 11, TileSynth2Scr.TILE_WATER); _set_tile(comp, wx, 13, TileSynth2Scr.TILE_WATER)
	_set_tile(comp, 15, 12, TileSynth2Scr.TILE_WATER)
	_set_tile(comp, 12, 12, TileSynth2Scr.TILE_TALL_GRASS) # cleared street mon corridor tile
	_set_tile(comp, 13, 12, TileSynth2Scr.TILE_GRASS)
	_set_tile(comp, 14, 12, TileSynth2Scr.TILE_TALL_GRASS) # ONLY reachable valid tall grass!
	_set_tile(comp, 10, 12, TileSynth2Scr.TILE_TALL_GRASS) # uncleared street mon tile
	comp["street_pokemon"] = [{"x": 10, "y": 12, "dex": 25}, {"x": 12, "y": 12, "dex": 52}]

	var rng := RandomNumberGenerator.new(); rng.seed = 14101
	var blocked_pick := DexNavServiceScr.pick_target_tile(comp, "synth:a", player_g, rng)
	if bool(blocked_pick.get("ok", true)): return "uncleared corridor street mon falsely traversed: %s" % str(blocked_pick)
	for _i in range(30):
		var p := DexNavServiceScr.pick_target_tile(comp, "synth:a", player_g, rng, {"cleared_street_local_tiles": [Vector2i(12, 12)]})
		if not bool(p.get("ok", false)) or p["local_tile"] != Vector2i(14, 12):
			return "expected only (14,12) reachable non-street grass, got %s" % str(p)

	# Verify real CaricatureWalkerGrid with Item 140 mark_street_pokemon_cleared: traversed yet never picked
	var wg := WalkerGridScr.new()
	wg.setup({"synth:a": comp}, {Vector2i.ZERO: {"compiled": comp, "area": {"id": "synth:a", "place_id": "city:washington-dc"}}}, Callable(), {}, "")
	if bool(DexNavServiceScr.pick_target_tile(wg, "synth:a", player_g, rng).get("ok", true)):
		return "real WalkerGrid uncleared street mon traversed"
	wg.mark_street_pokemon_cleared("synth:a", 12, 12)
	for _i in range(15):
		var pgw := DexNavServiceScr.pick_target_tile(wg, "synth:a", player_g, rng)
		if not bool(pgw.get("ok", false)) or pgw["local_tile"] != Vector2i(14, 12):
			return "real WalkerGrid picked cleared street tile or failed: %s" % str(pgw)

	# Reject player's own grass tile + area with zero tall grass
	var no_grass := _make_synth_map(16, 16, TileSynth2Scr.TILE_ROAD)
	_set_tile(no_grass, 8, 8, TileSynth2Scr.TILE_TALL_GRASS)
	var p_self := DexNavServiceScr.pick_target_tile(no_grass, "synth:empty", WalkerGridScr.local_to_global(no_grass, 8, 8), rng)
	if bool(p_self.get("ok", true)) or str(p_self.get("message", "")) != DexNavServiceScr.MSG_NO_TALL_GRASS:
		return "no-grass/self-tile failure wrong: %s" % str(p_self)

	# Tier fallback: Tier 3 far tile rejected when max_search_dist=14, accepted when unrestricted
	var far_map := _make_synth_map(28, 12, TileSynth2Scr.TILE_GRASS)
	_set_tile(far_map, 23, 6, TileSynth2Scr.TILE_TALL_GRASS)
	var fp_lim := DexNavServiceScr.pick_target_tile(far_map, "synth:far", WalkerGridScr.local_to_global(far_map, 4, 6), rng, {"max_search_dist": 14})
	if bool(fp_lim.get("ok", true)): return "max_search_dist=14 ignored"
	var fp_ok := DexNavServiceScr.pick_target_tile(far_map, "synth:far", WalkerGridScr.local_to_global(far_map, 4, 6), rng)
	if not bool(fp_ok.get("ok", false)) or int(fp_ok.get("tier", 0)) != 3: return "tier 3 fallback failed: %s" % str(fp_ok)

	# Excluded starter rejected by start_search
	var svc := DexNavServiceScr.new()
	for sdx in [328, 607, 856]:
		var sr := svc.start_search(sdx, "synth:far", WalkerGridScr.local_to_global(far_map, 4, 6), far_map, {"zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "day"}, null, rng)
		if bool(sr.get("ok", true)) or str(sr.get("reason", "")) != "species_not_in_area": return "starter #%d allowed in start_search" % sdx
	return ""

func _case_encounter_chain_and_db_persistence() -> String:
	if not _open_test_db(true): return "failed to open temp DB"
	DB.set_pokedex_search_level(396, 50)
	DB.set_pokedex_search_level(664, 998)
	var comp := _make_synth_map(20, 20, TileSynth2Scr.TILE_GRASS)
	_set_tile(comp, 11, 10, TileSynth2Scr.TILE_TALL_GRASS)
	var pg := WalkerGridScr.local_to_global(comp, 6, 10)
	var tg := WalkerGridScr.local_to_global(comp, 11, 10)
	var area_ctx := {"zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "day"}
	var svc := DexNavServiceScr.new()
	var rng := RandomNumberGenerator.new(); rng.seed = 14102

	# The search is only for Pokémon the player has met: a "???" is refused and nothing starts (Decision 159).
	var nm := svc.start_search(396, "hood:washington-dc:national-mall", pg, comp, area_ctx, DB, rng)
	if bool(nm.get("ok", true)) or str(nm.get("reason", "")) != "not_met" or str(nm.get("message", "")) != "You haven't met this Pokémon yet." or svc.is_active(): return "an unmet species was searched for: %s" % str(nm)
	for dx in [396, 664, 163]: DB.mark_pokedex_seen(dx)

	# Build chain to 5 across caught & ko(winner=0)
	for ci in range(5):
		var sr := svc.start_search(396, "hood:washington-dc:national-mall", pg, comp, area_ctx, DB, rng)
		if not bool(sr.get("ok", false)) or sr["target_tile"] != tg: return "start_search fail at %d: %s" % [ci, str(sr)]
		svc.on_step_resolved(tg, "hood:washington-dc:national-mall", {"triggered": true, "from_dexnav": true, "dex": 396}, null)
		var bres := svc.on_battle_finished("caught" if (ci % 2 == 0) else {"end_reason": "ko", "winner": 0})
		if int(bres["chain"]) != ci + 1: return "chain expected %d got %s" % [ci + 1, str(bres)]

	# Guaranteed encounter bypassing Repel + level + IVs + HA at SL=50, chain=5
	var s5 := svc.start_search(396, "hood:washington-dc:national-mall", pg, comp, area_ctx, DB, rng)
	if not bool(s5.get("ok", false)) or int(s5["search_level"]) != 50 or int(s5["chain"]) != 5: return "SL/chain mismatch: %s" % str(s5)
	var payload := svc.build_step_ctx_payload("hood:washington-dc:national-mall")
	if bool(svc.build_step_ctx_payload("hood:washington-dc:tidal-basin").get("active", true)): return "cross-area payload active"
	var step_ctx := {"area_id": "hood:washington-dc:national-mall", "starter_place_id": "city:washington-dc", "zone": "parkland", "biome": "city", "region": "South Atlantic", "time_band": "day", "trainer_level": 10, "tile_class": TileSynth2Scr.TILE_TALL_GRASS, "player_tile": tg, "repel_steps": 50, "lead_party_level": 80, "dexnav": payload, "species_lookup": Callable(self, "_synth_sp"), "move_lookup": Callable(self, "_synth_mv")}
	var ha_hits := 0; var last_er := {}
	for _i in range(40):
		var er := EncounterRollerScr.on_player_step(step_ctx, rng)
		var wi: RefCounted = er.get("wild_instance", null)
		if not bool(er.get("triggered", false)) or not bool(er.get("from_dexnav", false)) or bool(er.get("repelled", true)) or int(er.get("dex", 0)) != 396 or wi == null:
			return "DexNav encounter failed: %s" % str(er)
		var lv := int(er["level"])
		if lv < 3 or lv > 11: return "level %d not in [3,11]" % lv
		var iv31 := 0
		for iv in (wi.get("ivs") as Array):
			if int(iv) == 31: iv31 += 1
		if iv31 < 3: return "expected >=3 31-IVs, got %d" % iv31
		if int(wi.get("ability_slot")) == 2: ha_hits += 1
		last_er = er
	if ha_hits < 1: return "HA never rolled across 40 trials at SL=50"

	# Persist SL +1 in DB (50 -> 51) + test 999 clamp on #664
	var tr := svc.on_step_resolved(tg, "hood:washington-dc:national-mall", last_er, DB)
	if str(tr["event"]) != "dexnav_encounter" or int(tr["search_level"]) != 51 or svc.is_active(): return "on_step_resolved DB write fail: %s" % str(tr)
	# ko(winner=1) blackout + double-KO blacked_out=true + player_fled + wild_fled + fled all reset chain
	if int(svc.on_battle_finished({"end_reason": "ko", "winner": 1})["chain"]) != 0: return "winner=1 defeat did not reset chain"
	for rst_case in [{"end_reason": "ko", "winner": 0, "blacked_out": true}, {"end_reason": "player_fled", "winner": -1}, {"end_reason": "wild_fled", "winner": -1}, "fled"]:
		svc.start_search(396, "hood:washington-dc:national-mall", pg, comp, area_ctx, DB, rng)
		svc.on_step_resolved(tg, "hood:washington-dc:national-mall", {"triggered": true, "from_dexnav": true, "dex": 396}, null)
		svc.on_battle_finished("caught")
		svc.start_search(396, "hood:washington-dc:national-mall", pg, comp, area_ctx, DB, rng)
		svc.on_step_resolved(tg, "hood:washington-dc:national-mall", {"triggered": true, "from_dexnav": true, "dex": 396}, null)
		if int(svc.on_battle_finished(rst_case)["chain"]) != 0: return "reset case failed: %s" % str(rst_case)
	# 999 clamp on #664 + non-target wild, interior, timeout resets
	svc.start_search(664, "hood:washington-dc:national-mall", pg, comp, area_ctx, DB, rng)
	svc.on_step_resolved(tg, "hood:washington-dc:national-mall", {"triggered": true, "from_dexnav": true, "dex": 664}, DB) # 998->999
	svc.on_battle_finished("caught") # chain=1
	svc.start_search(664, "hood:washington-dc:national-mall", pg, comp, area_ctx, DB, rng)
	svc.on_step_resolved(tg, "hood:washington-dc:national-mall", {"triggered": true, "from_dexnav": true, "dex": 664}, DB) # 999->999
	if int(svc.on_battle_finished("player_fled")["chain"]) != 0: return "player_fled did not reset chain"
	svc.start_search(163, "hood:washington-dc:national-mall", pg, comp, area_ctx, DB, rng, {"timeout_steps": 3})
	var bud := svc.get_steps_remaining() # max(3, 5+20) = 25
	var ev_t := {}
	for _s in range(bud): ev_t = svc.on_step_resolved(pg, "hood:washington-dc:national-mall", {}, DB)
	if str(ev_t.get("event", "")) != "timeout" or svc.is_active(): return "timeout transition failed: %s" % str(ev_t)
	svc.start_search(163, "hood:washington-dc:national-mall", pg, comp, area_ctx, DB, rng)
	if str(svc.on_step_resolved(pg, "hood:washington-dc:national-mall", {"triggered": true, "from_dexnav": false, "dex": 43}, DB).get("event", "")) != "interrupted": return "non-target interrupt fail"
	svc.start_search(163, "hood:washington-dc:national-mall", pg, comp, area_ctx, DB, rng)
	svc.on_enter_interior()
	if svc.is_active() or svc.get_last_cancel_reason() != "entered_interior": return "enter interior did not cancel"

	# Close & reopen DB to prove search_level persists
	if not _open_test_db(false): return "failed to reopen temp DB"
	if DB.get_pokedex_search_level(396) != 51 or DB.get_pokedex_search_level(664) != 999:
		return "search_level lost after DB reopen: #396=%d #664=%d" % [DB.get_pokedex_search_level(396), DB.get_pokedex_search_level(664)]
	return ""

func _free_mv(mv: Node2D) -> void:
	if mv != null and is_instance_valid(mv):
		if mv.get_parent() != null: mv.get_parent().remove_child(mv)
		mv.free()

func _case_map_view_f137_and_rustle() -> String:
	if not _open_test_db(true): return "failed to open temp DB for MapView"
	DB.upsert_neighbourhood_state("camp:washington-dc", "city:washington-dc", 2, "camp", 100)
	DB.upsert_neighbourhood_state("hood:washington-dc:national-mall", "city:washington-dc", 2, "pick", 100)
	DB.mark_pokedex_caught(163, 0, 0, "parkland", 1)
	DB.set_pokedex_search_level(163, 25)
	var frames := _make_rustle_frames()
	PlayerSpritesScr.set_tall_grass_test_textures(frames)
	var mv: Node2D = MapViewScene.instantiate()
	mv.set_force_no_rom(true)
	add_child(mv)
	if not mv.load_place("city:washington-dc", false): _free_mv(mv); return "load_place(city:washington-dc) failed"
	if not mv.enable_walk_mode("hood:washington-dc:national-mall"): _free_mv(mv); return "enable_walk_mode(national-mall) failed"
	var rng := RandomNumberGenerator.new(); rng.seed = 14103
	mv.set_dexnav_rng(rng)

	# Press real N -> picker opens, walker locked, FOCUS_NONE everywhere
	_send_key(KEY_N)
	var bar: Control = mv.get_dexnav_bar()
	if not bool(bar.call("is_picker_open")): _free_mv(mv); return "KEY_N did not open DexNavBar"
	if bool(mv.get_player_walker().get("input_enabled")): _free_mv(mv); return "walker not locked while picker open"
	var ferr := _check_focus_none_recursive(bar)
	if ferr != "": _free_mv(mv); return ferr
	if get_viewport().gui_get_focus_owner() != null: _free_mv(mv); return "stale GUI focus owner present"

	# Layout bounds & zero overlap with HUD/Banner/DistortionChip/Attribution/Player at 960x640
	var pr: Rect2 = bar.call("get_picker_screen_rect")
	var tr: Rect2 = bar.call("get_tracker_screen_rect")
	if pr != Rect2(10, 422, 368, 208) or tr != Rect2(10, 562, 296, 68): _free_mv(mv); return "rects wrong: %s %s" % [str(pr), str(tr)]
	for forbidden in [Rect2(10, 10, 420, 32), Rect2(120, 50, 720, 38), Rect2(590, 8, 360, 64), Rect2(700, 610, 250, 23), Rect2(448, 256, 64, 96)]:
		if pr.intersects(forbidden) or tr.intersects(forbidden): _free_mv(mv); return "overlap with %s" % str(forbidden)
	var charmap := _load_charmap()
	for tk in (bar.call("get_rendered_texts") as Dictionary).values():
		var s := str(tk)
		for ci in range(s.length()):
			var ch := s.substr(ci, 1)
			if not charmap.is_empty() and not charmap.has(ch): _free_mv(mv); return "unsupported EmeraldFont glyph '%s' in '%s'" % [ch, s]

	# Caught ball on slot 0 (#163), silhouette tint + "???" on unseen slot 1 (#401)
	if not (bar.get_node("PickerRoot/DexSlot0/CaughtBall") as TextureRect).visible: _free_mv(mv); return "caught ball missing on #163"
	var sil_tex: Texture2D = (bar.get_node("PickerRoot/DexSlot1/Icon") as TextureRect).texture
	if sil_tex != null:
		var simg := sil_tex.get_image()
		for sy in range(simg.get_height()):
			for sx in range(simg.get_width()):
				var spx := simg.get_pixel(sx, sy)
				if spx.a >= 0.5 and (absf(spx.r - DexNavBarScr.SILHOUETTE_COLOR.r) > 0.02 or absf(spx.g - DexNavBarScr.SILHOUETTE_COLOR.g) > 0.02):
					_free_mv(mv); return "unseen slot 1 pixel not tinted silhouette"
	_send_key(KEY_RIGHT)
	if int(bar.call("get_selected_index")) != 1 or str((bar.call("get_rendered_texts") as Dictionary).get("info_name", "")) != "???":
		_free_mv(mv); return "KEY_RIGHT or unseen silhouette label fail: %s" % str(bar.call("get_rendered_texts"))
	_send_key(KEY_DOWN)
	if int(bar.call("get_selected_index")) != 6: _free_mv(mv); return "KEY_DOWN expected idx 6"
	_send_key(KEY_E)
	if int(bar.call("get_page_index")) != 1: _free_mv(mv); return "KEY_E page next failed"
	_send_key(KEY_Q); _send_key(KEY_LEFT); _send_key(KEY_UP)
	if int(bar.call("get_selected_dex")) != 163: _free_mv(mv); return "cursor return to #163 failed: got %d" % int(bar.call("get_selected_dex"))

	# Real Enter -> starts search, spawns rustling patch on valid reachable national-mall grass, collapses to tracker
	_send_key(KEY_ENTER)
	var svc = mv.get_dexnav_service()
	var patch: Node2D = mv.get_dexnav_patch_node()
	if not svc.is_active() or bool(bar.call("is_picker_open")) or not bool(bar.call("is_tracker_visible")):
		_free_mv(mv); return "KEY_ENTER search start/collapse failed"
	if not bool(mv.get_player_walker().get("input_enabled")): _free_mv(mv); return "walker stayed locked after search start"
	if patch == null or not patch.visible: _free_mv(mv); return "DexNavPatchNode not visible"
	var tgt: Vector2i = svc.get_target_tile()
	var grid = mv.get("_walker_grid")
	if grid.area_at_global(tgt.x, tgt.y) != "hood:washington-dc:national-mall" or grid.tile_class_at_global(tgt.x, tgt.y) != TileSynth2Scr.TILE_TALL_GRASS:
		_free_mv(mv); return "DC target tile invalid: %s" % str(tgt)
	var rustle_sp := patch.get_node("RustleSprite") as Sprite2D
	if rustle_sp.texture != frames[1]: _free_mv(mv); return "initial rustle frame expected 1"
	mv.step_dexnav_patch_anim(8.0 / 60.0)
	if rustle_sp.texture != frames[2]: _free_mv(mv); return "second rustle frame expected 2"

	# Evaluate target step on MapView via live Item 139 _evaluate_outdoor_step_encounter -> wild_encounter_triggered!
	var lead_mon: RefCounted = (load("res://creatures/pokemon.gd") as GDScript).call("generate_wild", 607, 80, rng, {"species_data": _synth_sp(607), "move_lookup": Callable(self, "_synth_mv")}) as RefCounted
	DB.save_pokemon_instance(lead_mon); DB.set_party_slot(0, str(lead_mon.get("uid")))
	DB.set_battle_setting_repel(79, 20); mv.call("reload_repel_from_db")
	mv.set("_encounter_species_lookup", Callable(self, "_synth_sp")); mv.set("_encounter_move_lookup", Callable(self, "_synth_mv"))
	var emitted: Array[Dictionary] = []
	mv.connect("wild_encounter_triggered", func(p: Dictionary) -> void: emitted.append(p))
	mv.call("_evaluate_outdoor_step_encounter", tgt, "hood:washington-dc:national-mall", {"to_class": TileSynth2Scr.TILE_TALL_GRASS})
	if emitted.size() != 1 or not bool(emitted[0].get("from_dexnav", false)) or int((emitted[0]["wild_instance"] as Object).get("dex")) != 163 or DB.get_pokedex_search_level(163) != 26 or patch.visible:
		_free_mv(mv); return "live MapView DexNav signal failed: emitted=%d sl=%d" % [emitted.size(), DB.get_pokedex_search_level(163)]
	if int(mv.on_dexnav_battle_finished("caught")["chain"]) != 1: _free_mv(mv); return "MapView chain increment failed"

	# Start another search, then cancel via Esc; restart, then leave area -> cancels & resets chain
	_send_key(KEY_N); _send_key(KEY_ENTER)
	if not svc.is_active(): _free_mv(mv); return "restart search failed"
	_send_key(KEY_ESCAPE)
	if svc.is_active() or patch.visible or svc.get_chain() != 1: _free_mv(mv); return "KEY_ESCAPE cancel failed"
	_send_key(KEY_N); _send_key(KEY_ENTER)
	mv.place_player_in_area("camp:washington-dc")
	if svc.is_active() or patch.visible or svc.get_chain() != 0: _free_mv(mv); return "leaving area did not cancel/reset chain"

	# Camp has no tall grass: N + Enter shows clean message, zero crash
	_send_key(KEY_N); _send_key(KEY_ENTER)
	if str(bar.call("get_status_message")) != DexNavServiceScr.MSG_NO_TALL_GRASS or svc.is_active():
		_free_mv(mv); return "camp no-tall-grass msg wrong: '%s'" % str(bar.call("get_status_message"))
	_send_key(KEY_X)
	if bool(bar.call("is_picker_open")): _free_mv(mv); return "KEY_X did not close camp picker"
	var audio_node: Node = bar.call("get_audio")
	if (audio_node.call("get_played_cues") as Array).is_empty() or int(audio_node.call("get_actual_play_calls")) != 0:
		_free_mv(mv); return "BattleAudio headless silence/cue check failed"
	_free_mv(mv)
	return ""

func run_test() -> bool:
	_cleanup()
	for pair in [
		["species_list_and_bonuses", Callable(self, "_case_species_list_and_bonuses")],
		["reachability_and_street_pokemon", Callable(self, "_case_reachability_and_street_pokemon")],
		["encounter_chain_and_db_persistence", Callable(self, "_case_encounter_chain_and_db_persistence")],
		["map_view_f137_and_rustle", Callable(self, "_case_map_view_f137_and_rustle")],
	]:
		var err: String = (pair[1] as Callable).call()
		if err != "": return _fail("[%s] %s" % [str(pair[0]), err])
	_cleanup()
	return true
