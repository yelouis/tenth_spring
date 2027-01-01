class_name EchoFinale
extends RefCounted

## game/story/echo.gd — The Echo Perfected-Mirror Finale Engine (Item 251b)
## Contracts: docs/design_story_and_world.md §5; docs/design_long_game.md §4.1, §4.3; Decision 18, 86.
## Place-neutral: resolves the player's most-walked famous place purely from DB familiarity and distort_list.

const AssetDBRef := preload("res://rom/asset_db.gd")
const BuildsRef := preload("res://battle/builds.gd")
const BattleAIRef := preload("res://battle/ai.gd")
const WardensRef := preload("res://story/wardens.gd")
const PcBoxServiceRef := preload("res://home/pc_box_service.gd")

const ECHO_CLEARED_META_KEY := "echo_finale_cleared"
const ECHO_LEVEL_BONUS := 5
const ECHO_LEVEL_CAP := 100
const ECHO_NAME := "The Echo"


static func _db_open(db: Object) -> bool:
	return db != null and db.has_method("is_open") and bool(db.call("is_open"))


static func is_echo_unlocked(db: Object, wardens_path: String = WardensRef.DEFAULT_CONFIG_PATH) -> bool:
	if not _db_open(db):
		return false
	return WardensRef.anchor_count(db) >= WardensRef.echo_threshold(wardens_path)


static func get_echo_state(db: Object) -> Dictionary:
	var empty := {"cleared": false, "clears": 0, "place_id": ""}
	if not _db_open(db):
		return empty
	var raw := str(db.call("get_db_meta", ECHO_CLEARED_META_KEY, "")).strip_edges()
	if raw.is_empty():
		return empty
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return empty
	var d: Dictionary = parsed as Dictionary
	return {
		"cleared": bool(d.get("cleared", false)),
		"clears": maxi(0, int(d.get("clears", 0))),
		"place_id": str(d.get("place_id", "")),
	}


static func has_defeated_echo(db: Object) -> bool:
	return bool(get_echo_state(db).get("cleared", false))


static func record_echo_defeat(db: Object, place_id: String = "", wardens_path: String = WardensRef.DEFAULT_CONFIG_PATH) -> Dictionary:
	var st := get_echo_state(db)
	st["cleared"] = true
	st["clears"] = int(st.get("clears", 0)) + 1
	var pid := place_id.strip_edges()
	if not pid.is_empty():
		st["place_id"] = pid
	if _db_open(db):
		db.call("set_db_meta", ECHO_CLEARED_META_KEY, JSON.stringify(st))
	var cfg := WardensRef.load_config(wardens_path)
	var echo_d: Dictionary = cfg.get("echo", {}) as Dictionary if cfg.get("echo") is Dictionary else {}
	var dlines: Array = []
	if echo_d.get("defeat_lines") is Array:
		for l_v in (echo_d["defeat_lines"] as Array):
			dlines.append(str(l_v))
	return {
		"ok": true,
		"cleared": true,
		"clears": int(st["clears"]),
		"place_id": str(st["place_id"]),
		"lines": dlines,
	}


static func resolve_echo_place(db: Object) -> String:
	## Design story §5.1: famous place with the most in-game days spent; ties to earliest opened.
	if not _db_open(db):
		return ""
	var entries: Array = db.call("get_all_distort_entries") as Array if db.has_method("get_all_distort_entries") else []
	var best_pid := ""
	var best_days := -1
	var best_unlocked_at := 9223372036854775807
	for ent_v in entries:
		if not (ent_v is Dictionary):
			continue
		var ent: Dictionary = ent_v as Dictionary
		var pid := str(ent.get("place_id", "")).strip_edges()
		if pid.is_empty():
			continue
		var days := int(db.call("get_place_familiarity_days", pid)) if db.has_method("get_place_familiarity_days") else 0
		var unlocked_at := int(ent.get("unlocked_at", 0))
		var better := false
		if days > best_days:
			better = true
		elif days == best_days:
			if unlocked_at < best_unlocked_at:
				better = true
			elif unlocked_at == best_unlocked_at and (best_pid.is_empty() or pid < best_pid):
				better = true
		if better:
			best_pid = pid
			best_days = days
			best_unlocked_at = unlocked_at
	if not best_pid.is_empty():
		return best_pid
	return str(db.call("get_db_meta", "starter_place", "")).strip_edges()


static func build_echo_team(player_party: Array, opts: Dictionary = {}) -> Array:
	## Perfected competitive mirror: same species, level L + 5 capped at 100, 6x31 IVs, 508 EVs,
	## role nature/ability/item/moves generated via Builds (never copying player's weak moves).
	var cdir := str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var sp_l: Callable = opts.get("species_lookup", Callable())
	var mv_l: Callable = opts.get("move_lookup", Callable())
	var ls_l: Callable = opts.get("learnset_lookup", Callable())
	var tm_l: Callable = opts.get("tm_learnset_lookup", Callable())
	var base_seed := int(opts.get("team_seed", 25190))
	var team: Array = []
	for i in range(mini(6, player_party.size())):
		var p_v: Variant = player_party[i]
		if not (p_v is Object):
			continue
		var p_obj: Object = p_v as Object
		var dex := clampi(int(p_obj.get("dex")), 1, AssetDBRef.MAX_SPECIES_DEX)
		var p_lv := clampi(int(p_obj.get("level")), 1, ECHO_LEVEL_CAP)
		var echo_lv := clampi(p_lv + ECHO_LEVEL_BONUS, 5, ECHO_LEVEL_CAP)
		var b_opts := {
			"uid": "echo_%d_%d_%d" % [base_seed, i, dex],
			"seed": base_seed + i * 37 + dex,
			"cache_dir": cdir,
			"species_lookup": sp_l,
			"move_lookup": mv_l,
			"learnset_lookup": ls_l,
			"tm_learnset_lookup": tm_l,
			"competitive": true,
		}
		var form_s := ""
		if p_obj.has_method("effective_form"):
			form_s = str(p_obj.call("effective_form")).strip_edges()
		else:
			var raw_form: Variant = p_obj.get("form")
			if raw_form != null:
				form_s = str(raw_form).strip_edges()
		if not form_s.is_empty() and form_s != "default":
			b_opts["form"] = form_s
			if form_s == "female":
				b_opts["gender"] = int(p_obj.get("gender"))
		team.append(BuildsRef.build_pokemon_instance(dex, echo_lv, b_opts))
	return team


static func build_echo_battle_payload(
	db: Object,
	ctx: Dictionary = {},
	wardens_path: String = WardensRef.DEFAULT_CONFIG_PATH
) -> Dictionary:
	var req_anchors := WardensRef.echo_threshold(wardens_path)
	var held_anchors := WardensRef.anchor_count(db)
	if not bool(ctx.get("ignore_unlock_gate", false)) and held_anchors < req_anchors:
		return {
			"ok": false,
			"reason": "anchors_required",
			"anchors_held": held_anchors,
			"anchors_required": req_anchors,
		}
	var party: Array = ctx.get("player_party", []) as Array if ctx.get("player_party") is Array else (db.call("get_party") as Array if _db_open(db) else [])
	if party.is_empty():
		return {"ok": false, "reason": "empty_party"}
	var echo_team := build_echo_team(party, ctx)
	if echo_team.is_empty():
		return {"ok": false, "reason": "empty_echo_team"}

	var place_id := str(ctx.get("place_id", "")).strip_edges()
	if place_id.is_empty():
		place_id = resolve_echo_place(db)
	var cdir := str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var zone := str(ctx.get("zone", "downtown"))
	var engine_opts: Dictionary = {
		"zone": zone,
		"encounter_zone": zone,
		"place_field_id": zone,
		"in_distortion_field": true,
		"is_night": bool(ctx.get("is_night", false)),
		"is_haunted_interior": false,
		"cache_dir": cdir,
		"trainer_name": ECHO_NAME,
		"trainer_sprite": "walker_echo",
		"trainer_pic": -1,
		"trainer_role": "talk",
		"ai_tier": BattleAIRef.TIER_TACTICAL,
		"medicine_cap_override": 0,
		"enemy_mega_allowed": true,
		"can_flee": false,
		"is_echo": true,
	}
	return {
		"ok": true,
		"source": str(ctx.get("source", "map")),
		"is_trainer": true,
		"is_echo": true,
		"battle_id": "echo:the_last_walk",
		"quest_id": "",
		"trainer_name": ECHO_NAME,
		"place_id": place_id,
		"area_id": str(ctx.get("area_id", "")),
		"able_party_count": PcBoxServiceRef.count_able_in_party(party),
		"enemy_instances": echo_team,
		"engine_opts": engine_opts,
		"transition_opts": {
			"zone": zone,
			"enemy_level": int((echo_team[0] as Object).get("level")),
			"player_level": int((party[0] as Object).get("level")),
			"is_water": false,
			"is_cave": false,
			"is_flash": true,
			"cache_dir": cdir,
			"no_rom": bool(ctx.get("no_rom", false)),
		},
		"commit_ctx": {"caught_game_day": int(ctx.get("game_day", 1))},
		"return_snapshot": (ctx.get("return_snapshot", {}) as Dictionary).duplicate(true),
		"species_lookup": ctx.get("species_lookup", Callable()),
		"move_lookup": ctx.get("move_lookup", Callable()),
		"no_rom": bool(ctx.get("no_rom", false)),
	}
