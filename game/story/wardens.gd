class_name Wardens
extends RefCounted

## game/story/wardens.gd — Nine Regional Wardens, Survival Trials & Anchor Persistence (Item 251b)
## Contracts: docs/design_story_and_world.md §4; docs/design_long_game.md §4.1, §4.3;
##            docs/design_creatures_and_battles.md §13a (5th Anchor grants Keystone).
## Place-neutral: all region/city/interior mappings live strictly in res://config/wardens.json.

const AssetDBRef := preload("res://rom/asset_db.gd")
const BuildsRef := preload("res://battle/builds.gd")
const BattleAIRef := preload("res://battle/ai.gd")
const NeighbourhoodProgressRef := preload("res://world/neighbourhood_progress.gd")
const PcBoxServiceRef := preload("res://home/pc_box_service.gd")

const DEFAULT_CONFIG_PATH := "res://config/wardens.json"
const ANCHORS_META_KEY := "warden_anchors"
const DEFAULT_KEYSTONE_THRESHOLD := 5
const DEFAULT_ECHO_THRESHOLD := 9
const DEFAULT_WARDEN_LEVEL := 75
const DEFAULT_REMATCH_LEVEL := 90

static var _config_cache: Dictionary = {}


static func clear_cache() -> void:
	_config_cache.clear()


static func load_config(path: String = DEFAULT_CONFIG_PATH) -> Dictionary:
	var clean_path := path.strip_edges()
	if clean_path.is_empty():
		clean_path = DEFAULT_CONFIG_PATH
	if _config_cache.has(clean_path):
		return (_config_cache[clean_path] as Dictionary).duplicate(true)
	if not FileAccess.file_exists(clean_path):
		return {}
	var txt := FileAccess.get_file_as_string(clean_path)
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return {}
	_config_cache[clean_path] = parsed
	return (parsed as Dictionary).duplicate(true)


static func list_wardens(path: String = DEFAULT_CONFIG_PATH) -> Array:
	var cfg := load_config(path)
	var ws: Variant = cfg.get("wardens", [])
	return (ws as Array).duplicate(true) if ws is Array else []


static func get_warden(warden_id: String, path: String = DEFAULT_CONFIG_PATH) -> Dictionary:
	var clean_id := warden_id.strip_edges()
	if clean_id.is_empty():
		return {}
	for w_v in list_wardens(path):
		if w_v is Dictionary and str((w_v as Dictionary).get("id", "")) == clean_id:
			return (w_v as Dictionary).duplicate(true)
	return {}


static func get_warden_for_region(region: String, path: String = DEFAULT_CONFIG_PATH) -> Dictionary:
	var clean_reg := region.strip_edges()
	if clean_reg.is_empty():
		return {}
	for w_v in list_wardens(path):
		if w_v is Dictionary and str((w_v as Dictionary).get("region", "")) == clean_reg:
			return (w_v as Dictionary).duplicate(true)
	return {}


static func keystone_threshold(path: String = DEFAULT_CONFIG_PATH) -> int:
	var cfg := load_config(path)
	return maxi(1, int(cfg.get("keystone_anchor_threshold", DEFAULT_KEYSTONE_THRESHOLD)))


static func echo_threshold(path: String = DEFAULT_CONFIG_PATH) -> int:
	var cfg := load_config(path)
	return maxi(1, int(cfg.get("echo_anchor_threshold", DEFAULT_ECHO_THRESHOLD)))


static func _db_open(db: Object) -> bool:
	return db != null and db.has_method("is_open") and bool(db.call("is_open"))


static func get_warden_state(db: Object) -> Dictionary:
	var empty := {"anchors": [], "rematches": [], "climb_waves": {}}
	if not _db_open(db):
		return empty
	var raw := str(db.call("get_db_meta", ANCHORS_META_KEY, "")).strip_edges()
	if raw.is_empty():
		return empty
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return empty
	var d: Dictionary = parsed as Dictionary
	var anchors: Array = []
	for a_v in (d.get("anchors", []) as Array if d.get("anchors") is Array else []):
		var aid := str(a_v).strip_edges()
		if not aid.is_empty() and not anchors.has(aid):
			anchors.append(aid)
	var rematches: Array = []
	for r_v in (d.get("rematches", []) as Array if d.get("rematches") is Array else []):
		var rid := str(r_v).strip_edges()
		if not rid.is_empty() and not rematches.has(rid):
			rematches.append(rid)
	var climb_waves: Dictionary = {}
	if d.get("climb_waves") is Dictionary:
		for k in (d["climb_waves"] as Dictionary).keys():
			climb_waves[str(k)] = int((d["climb_waves"] as Dictionary)[k])
	return {"anchors": anchors, "rematches": rematches, "climb_waves": climb_waves}


static func _save_warden_state(db: Object, st: Dictionary) -> void:
	if _db_open(db):
		db.call("set_db_meta", ANCHORS_META_KEY, JSON.stringify(st))


static func anchors_held(db: Object) -> Array[String]:
	var st := get_warden_state(db)
	var out: Array[String] = []
	for a_v in (st.get("anchors", []) as Array):
		out.append(str(a_v))
	return out


static func anchor_count(db: Object) -> int:
	return anchors_held(db).size()


static func has_anchor(db: Object, anchor_id: String) -> bool:
	var aid := anchor_id.strip_edges()
	return not aid.is_empty() and anchors_held(db).has(aid)


static func has_warden_cleared(db: Object, warden_id: String, path: String = DEFAULT_CONFIG_PATH) -> bool:
	var w := get_warden(warden_id, path)
	if w.is_empty():
		return false
	return has_anchor(db, str(w.get("anchor_id", "")))


static func has_perk(db: Object, perk_id: String, path: String = DEFAULT_CONFIG_PATH) -> bool:
	var pid := perk_id.strip_edges().to_lower()
	if pid.is_empty():
		return false
	for w_v in list_wardens(path):
		if not (w_v is Dictionary):
			continue
		var w: Dictionary = w_v as Dictionary
		if str(w.get("perk_id", "")).strip_edges().to_lower() == pid:
			return has_anchor(db, str(w.get("anchor_id", "")))
	return false


static func is_warden_unlocked(db: Object, warden_id: String, path: String = DEFAULT_CONFIG_PATH) -> bool:
	if not _db_open(db):
		return false
	var w := get_warden(warden_id, path)
	if w.is_empty():
		return false
	var req_v: Variant = w.get("required_cities", [])
	if not (req_v is Array) or (req_v as Array).is_empty():
		return false
	for cid_v in (req_v as Array):
		var cid := str(cid_v).strip_edges()
		if cid.is_empty() or not NeighbourhoodProgressRef.city_complete(db, cid):
			return false
	return true


static func get_next_climb_wave(db: Object, warden_id: String) -> int:
	var st := get_warden_state(db)
	var cw: Dictionary = st.get("climb_waves", {}) as Dictionary
	var done_wave := int(cw.get(warden_id, 0))
	return 2 if done_wave == 1 else 1


static func reset_climb_wave(db: Object, warden_id: String) -> void:
	var wid := warden_id.strip_edges()
	if wid.is_empty() or not _db_open(db):
		return
	var st := get_warden_state(db)
	var cw: Dictionary = st.get("climb_waves", {}) as Dictionary
	if cw.has(wid):
		cw.erase(wid)
		st["climb_waves"] = cw
		_save_warden_state(db, st)


static func warden_at_interior_tile(
	db: Object,
	interior_id: String,
	floor_id: String,
	tile: Vector2i,
	path: String = DEFAULT_CONFIG_PATH
) -> Dictionary:
	var clean_iid := interior_id.strip_edges()
	var clean_fid := floor_id.strip_edges()
	if clean_iid.is_empty():
		return {}
	for w_v in list_wardens(path):
		if not (w_v is Dictionary):
			continue
		var w: Dictionary = w_v as Dictionary
		if str(w.get("interior_id", "")).strip_edges() != clean_iid:
			continue
		var trig_floor := str(w.get("trigger_floor", "")).strip_edges()
		if not trig_floor.is_empty() and trig_floor != clean_fid:
			continue
		var trig_tile_v: Variant = w.get("trigger_tile", [])
		if not (trig_tile_v is Array) or (trig_tile_v as Array).size() < 2:
			continue
		var tx := int((trig_tile_v as Array)[0])
		var ty := int((trig_tile_v as Array)[1])
		if tile.x != tx or tile.y != ty:
			continue
		var wid := str(w.get("id", ""))
		if not is_warden_unlocked(db, wid, path):
			return {}
		var out := w.duplicate(true)
		out["is_rematch"] = has_warden_cleared(db, wid, path)
		out["next_wave"] = get_next_climb_wave(db, wid)
		return out
	return {}


static func record_warden_win(
	db: Object,
	warden_id: String,
	is_rematch: bool = false,
	wave_index: int = 0,
	path: String = DEFAULT_CONFIG_PATH
) -> Dictionary:
	var w := get_warden(warden_id, path)
	if w.is_empty():
		return {"ok": false, "error": "unknown_warden"}
	var st := get_warden_state(db)
	var rule: Dictionary = w.get("trial_rule", {}) as Dictionary if w.get("trial_rule") is Dictionary else {}
	var waves := maxi(1, int(rule.get("waves", 1)))
	var cw: Dictionary = st["climb_waves"] as Dictionary

	if waves > 1 and wave_index == 1:
		cw[warden_id] = 1
		st["climb_waves"] = cw
		_save_warden_state(db, st)
		var dlg: Dictionary = w.get("dialogue", {}) as Dictionary
		var mid_lines: Array = dlg.get("wave_between_lines", []) as Array if dlg.get("wave_between_lines") is Array else []
		return {
			"ok": true,
			"warden_id": warden_id,
			"anchor_awarded": false,
			"is_rematch": is_rematch,
			"next_wave": 2,
			"anchor_count": (st["anchors"] as Array).size(),
			"keystone_unlocked": false,
			"lines": mid_lines.duplicate(),
		}

	if cw.has(warden_id):
		cw.erase(warden_id)
		st["climb_waves"] = cw

	var aid := str(w.get("anchor_id", "")).strip_edges()
	var anchors: Array = st["anchors"] as Array
	var rematches: Array = st["rematches"] as Array
	var newly_awarded := false
	if not aid.is_empty() and not anchors.has(aid):
		anchors.append(aid)
		newly_awarded = true
	if is_rematch and not rematches.has(warden_id):
		rematches.append(warden_id)
	st["anchors"] = anchors
	st["rematches"] = rematches
	_save_warden_state(db, st)

	var keystone_unlocked := false
	if _db_open(db) and anchors.size() >= keystone_threshold(path):
		var cur_bs: Dictionary = db.call("get_battle_settings") as Dictionary if db.has_method("get_battle_settings") else {}
		if int(cur_bs.get("has_keystone", 0)) == 0 and db.has_method("save_battle_settings"):
			db.call("save_battle_settings", {"has_keystone": 1})
			keystone_unlocked = true

	var dlg_d: Dictionary = w.get("dialogue", {}) as Dictionary if w.get("dialogue") is Dictionary else {}
	var vlines: Array = []
	var src_lines: Variant = dlg_d.get("rematch_victory_lines", []) if is_rematch else dlg_d.get("victory_lines", [])
	if src_lines is Array:
		for l_v in (src_lines as Array):
			vlines.append(str(l_v))
	if keystone_unlocked:
		vlines.append("With five Anchors held, a Keystone resonates in your pack — Mega Evolution is now unlocked!")

	return {
		"ok": true,
		"warden_id": warden_id,
		"anchor_id": aid,
		"anchor_awarded": newly_awarded,
		"perk_id": str(w.get("perk_id", "")),
		"perk_label": str(w.get("perk_label", "")),
		"is_rematch": is_rematch,
		"next_wave": 0,
		"anchor_count": anchors.size(),
		"keystone_unlocked": keystone_unlocked,
		"lines": vlines,
	}


static func _build_competitive_mon(
	dex: int,
	level: int,
	seed_val: int,
	uid: String,
	held_item_id: int,
	ctx: Dictionary
) -> RefCounted:
	var cdir := str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var sp_l: Callable = ctx.get("species_lookup", Callable())
	var mv_l: Callable = ctx.get("move_lookup", Callable())
	var ls_l: Callable = ctx.get("learnset_lookup", Callable())
	var tm_l: Callable = ctx.get("tm_learnset_lookup", Callable())
	var b_opts := {
		"uid": uid,
		"seed": seed_val,
		"cache_dir": cdir,
		"species_lookup": sp_l,
		"move_lookup": mv_l,
		"learnset_lookup": ls_l,
		"tm_learnset_lookup": tm_l,
		"competitive": true,
	}
	if held_item_id > 0:
		b_opts["held_item_id"] = held_item_id
	return BuildsRef.build_pokemon_instance(clampi(dex, 1, AssetDBRef.MAX_SPECIES_DEX), clampi(level, 1, 100), b_opts)


static func _select_mirror_dexes(player_party: Array, count: int) -> Array[int]:
	var out: Array[int] = []
	var fallback: Array[int] = []
	for p_v in player_party:
		if not (p_v is Object):
			continue
		var d := clampi(int((p_v as Object).get("dex")), 1, AssetDBRef.MAX_SPECIES_DEX)
		fallback.append(d)
		if not out.has(d):
			out.append(d)
			if out.size() >= count:
				return out
	var fi := 0
	while out.size() < count and not fallback.is_empty():
		out.append(fallback[fi % fallback.size()])
		fi += 1
	return out


static func build_warden_battle_payload(
	db: Object,
	warden_id: String,
	ctx: Dictionary = {},
	path: String = DEFAULT_CONFIG_PATH
) -> Dictionary:
	var w := get_warden(warden_id, path)
	if w.is_empty():
		return {"ok": false, "reason": "unknown_warden"}
	var rule: Dictionary = w.get("trial_rule", {}) as Dictionary if w.get("trial_rule") is Dictionary else {}
	var dlg: Dictionary = w.get("dialogue", {}) as Dictionary if w.get("dialogue") is Dictionary else {}

	if bool(rule.get("night_only", false)) and not bool(ctx.get("is_night", false)) and not bool(ctx.get("ignore_time_gate", false)):
		return {
			"ok": false,
			"reason": "night_only",
			"warden_id": warden_id,
			"line": str(dlg.get("night_locked_line", "Return after nightfall for this trial.")),
		}

	var is_rematch := bool(ctx.get("is_rematch", has_warden_cleared(db, warden_id, path)))
	var target_lv := int(w.get("rematch_level", DEFAULT_REMATCH_LEVEL)) if is_rematch else int(w.get("level", DEFAULT_WARDEN_LEVEL))
	var base_seed := int(ctx.get("team_seed", absi(warden_id.hash()) + (9000 if is_rematch else 7500)))

	var raw_team: Array = w.get("team", []) as Array if w.get("team") is Array else []
	var waves := maxi(1, int(rule.get("waves", 1)))
	var wave := 0
	var active_defs: Array = []
	if waves > 1:
		wave = clampi(int(ctx.get("wave", get_next_climb_wave(db, warden_id))), 1, waves)
		var wsize := maxi(1, int(rule.get("wave_size", 3)))
		var start_idx := (wave - 1) * wsize
		var end_idx := mini(raw_team.size(), start_idx + wsize)
		for i in range(start_idx, end_idx):
			active_defs.append(raw_team[i])
	else:
		active_defs = raw_team.duplicate(true)

	var party: Array = ctx.get("player_party", []) as Array if ctx.get("player_party") is Array else (db.call("get_party") as Array if _db_open(db) else [])
	var mirror_count := maxi(0, int(rule.get("mirror_count", 0)))
	var enemies: Array = []
	if mirror_count > 0 and not active_defs.is_empty():
		# Insert competitive copies of player's party before the Warden's Mega ace (last slot)
		var ace_def: Dictionary = active_defs[active_defs.size() - 1] as Dictionary
		var prefix_defs: Array = active_defs.slice(0, active_defs.size() - 1)
		for i in range(prefix_defs.size()):
			var td: Dictionary = prefix_defs[i] as Dictionary
			var d := int(td.get("dex", 1))
			enemies.append(_build_competitive_mon(d, target_lv, base_seed + i * 31 + d, "warden_%s_%d_%d" % [warden_id, i, d], int(td.get("held_item_id", 0)), ctx))
		var mirror_dexes := _select_mirror_dexes(party, mirror_count)
		for m_i in range(mirror_dexes.size()):
			var md := mirror_dexes[m_i]
			enemies.append(_build_competitive_mon(md, target_lv, base_seed + 500 + m_i * 41 + md, "warden_%s_mirror_%d_%d" % [warden_id, m_i, md], 0, ctx))
		var ad := int(ace_def.get("dex", 1))
		enemies.append(_build_competitive_mon(ad, target_lv, base_seed + 900 + ad, "warden_%s_ace_%d" % [warden_id, ad], int(ace_def.get("held_item_id", 0)), ctx))
	else:
		for i in range(active_defs.size()):
			var td2: Dictionary = active_defs[i] as Dictionary
			var d2 := int(td2.get("dex", 1))
			enemies.append(_build_competitive_mon(d2, target_lv, base_seed + i * 31 + d2, "warden_%s_%d_%d" % [warden_id, i, d2], int(td2.get("held_item_id", 0)), ctx))

	var cdir := str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var zone := str(ctx.get("zone", "building"))
	var tname := str(w.get("name", "Warden"))
	var tspr := str(w.get("trainer_sprite", "town_man"))
	var party_limit := maxi(0, int(rule.get("party_limit", 0)))
	var engine_opts: Dictionary = {
		"zone": zone,
		"encounter_zone": zone,
		"place_field_id": zone,
		"is_night": bool(ctx.get("is_night", false)),
		"is_haunted_interior": false,
		"cache_dir": cdir,
		"trainer_name": tname,
		"trainer_sprite": tspr,
		"trainer_pic": -1,
		"trainer_role": "talk",
		"ai_tier": BattleAIRef.TIER_TACTICAL,
		"enemy_mega_allowed": true,
		"can_flee": false,
		"party_limit": party_limit,
		"warden_id": warden_id,
		"warden_rematch": is_rematch,
		"warden_wave": wave,
	}
	if rule.has("medicine_cap_override"):
		engine_opts["medicine_cap_override"] = int(rule["medicine_cap_override"])
	if int(rule.get("permanent_weather", 0)) > 0:
		engine_opts["permanent_weather"] = int(rule["permanent_weather"])
	if bool(rule.get("fog_bank", false)):
		engine_opts["fog_bank"] = true

	var place_id := str(ctx.get("place_id", w.get("place_id", ""))).strip_edges()
	var area_id := str(ctx.get("area_id", "")).strip_edges()
	return {
		"ok": true,
		"source": str(ctx.get("source", "interior")),
		"is_trainer": true,
		"is_warden": true,
		"warden_id": warden_id,
		"warden_rematch": is_rematch,
		"warden_wave": wave,
		"trial_name": str(w.get("trial_name", "")),
		"battle_id": "warden:%s%s" % [warden_id, ":rematch" if is_rematch else ""],
		"quest_id": "",
		"trainer_name": tname,
		"trainer_sprite": tspr,
		"party_limit": party_limit,
		"able_party_count": PcBoxServiceRef.count_able_in_party(party),
		"place_id": place_id,
		"area_id": area_id,
		"enemy_instances": enemies,
		"engine_opts": engine_opts,
		"transition_opts": {
			"zone": zone,
			"enemy_level": target_lv,
			"player_level": int((party[0] as Object).get("level")) if (not party.is_empty() and party[0] is Object) else 5,
			"is_water": false,
			"is_cave": str(ctx.get("source", "interior")) == "interior",
			"is_flash": false,
			"cache_dir": cdir,
			"no_rom": bool(ctx.get("no_rom", false)),
		},
		"commit_ctx": {"caught_game_day": int(ctx.get("game_day", 1))},
		"return_snapshot": (ctx.get("return_snapshot", {}) as Dictionary).duplicate(true),
		"species_lookup": ctx.get("species_lookup", Callable()),
		"move_lookup": ctx.get("move_lookup", Callable()),
		"no_rom": bool(ctx.get("no_rom", false)),
	}
