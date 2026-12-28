class_name TrainerBattleService
extends RefCounted

## game/quests/trainer_battle_service.gd — Map Trainer Battle Builder & Party Limiter (Item 165a / §3.10)

const PokemonRef := preload("res://creatures/pokemon.gd")
const BuildsRef := preload("res://battle/builds.gd")
const LevelRuleRef := preload("res://encounters/level_rule.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const PcBoxServiceRef := preload("res://home/pc_box_service.gd")
const EmeraldYesNoPromptRef := preload("res://ui/emerald_yes_no_prompt.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const FACTION_GUARDS_META_KEY := "faction_guards_beaten"

static func load_beaten_faction_guards(db: Object) -> Array[String]:
	var out: Array[String] = []
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return out
	var raw := str(db.call("get_db_meta", FACTION_GUARDS_META_KEY, "")).strip_edges()
	if raw.is_empty():
		return out
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Array:
		for v in (parsed as Array):
			var gid := str(v).strip_edges()
			if not gid.is_empty() and not out.has(gid):
				out.append(gid)
	return out

static func is_faction_guard_beaten(db: Object, guard_id: String) -> bool:
	var gid := guard_id.strip_edges()
	return not gid.is_empty() and load_beaten_faction_guards(db).has(gid)

static func mark_faction_guard_beaten(db: Object, guard_id: String) -> Array[String]:
	var beaten := load_beaten_faction_guards(db)
	var gid := guard_id.strip_edges()
	if not gid.is_empty() and not beaten.has(gid):
		beaten.append(gid)
		if db != null and db.has_method("is_open") and bool(db.call("is_open")):
			db.call("set_db_meta", FACTION_GUARDS_META_KEY, JSON.stringify(beaten))
	return beaten

static func select_party_for_limit(party: Array, party_limit: int = 0) -> Array:
	if party_limit <= 0: return party.duplicate()
	var sel: Array = []
	for p_v in party:
		if p_v is Object and int((p_v as Object).get("current_hp")) > 0:
			sel.append(p_v)
			if sel.size() >= party_limit: break
	return sel

static func _build_move_list(move_ids: Array, cache_dir: String, move_lookup: Callable) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mv_v in move_ids:
		var mid := int(mv_v); if mid <= 0: continue
		var md: Dictionary = move_lookup.call(mid) if move_lookup.is_valid() else AssetDBRef.move(mid, cache_dir)
		var pp := maxi(1, int(md.get("pp", 20)))
		out.append({"move_id": mid, "pp": pp, "pp_max": pp})
	return out

static func _pick_moves_for_level(dex: int, lv: int, cache_dir: String, move_lookup: Callable) -> Array[Dictionary]:
	var learned: Array[int] = []
	for e_v in AssetDBRef.learnset(dex, "", cache_dir):
		if e_v is Dictionary and int((e_v as Dictionary).get("level", 999)) <= lv:
			var mid := int((e_v as Dictionary).get("move_id", 0))
			if mid > 0 and not learned.has(mid): learned.append(mid)
	if learned.is_empty(): learned.append(33)
	return _build_move_list(learned.slice(maxi(0, learned.size() - 4)), cache_dir, move_lookup)

static func build_trainer_team(
	team_defs: Array,
	trainer_level: int,
	seed_val: int = 16501,
	cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR,
	sp_lookup: Callable = Callable(),
	mv_lookup: Callable = Callable(),
	extra_opts: Dictionary = {}
) -> Array:
	var lv := clampi(trainer_level, LevelRuleRef.trainer_level_floor(), 100)
	var evo_lookup: Callable = extra_opts.get("evolutions_lookup", Callable())
	var ls_lookup: Callable = extra_opts.get("learnset_lookup", Callable())
	var tm_lookup: Callable = extra_opts.get("tm_learnset_lookup", Callable())
	var global_no_evolve := bool(extra_opts.get("no_evolve", false))
	var global_comp := bool(extra_opts.get("competitive", false))
	var team: Array = []
	for i in range(team_defs.size()):
		if not (team_defs[i] is Dictionary): continue
		var td: Dictionary = team_defs[i] as Dictionary
		var base_dex := clampi(int(td.get("dex", 1)), 1, 905)
		var mon_lv := clampi(int(td.get("level", lv)), 1, 100)
		var dex := base_dex
		if not global_no_evolve and not bool(td.get("no_evolve", false)):
			dex = BuildsRef.evolve_dex_for_level(base_dex, mon_lv, seed_val + i * 17, cache_dir, evo_lookup)
		var sp_data: Dictionary = sp_lookup.call(dex) if sp_lookup.is_valid() else (AssetDBRef.species(dex, "", cache_dir) if not cache_dir.strip_edges().is_empty() else {})
		var b_opts := {
			"uid": "trainer_%d_%d_%d" % [seed_val, i, dex],
			"seed": seed_val + i * 31 + dex,
			"cache_dir": cache_dir,
			"species_lookup": sp_lookup,
			"move_lookup": mv_lookup,
			"learnset_lookup": ls_lookup,
			"tm_learnset_lookup": tm_lookup,
			"competitive": bool(td.get("competitive", global_comp)),
		}
		if not sp_data.is_empty(): b_opts["species_data"] = sp_data
		if td.has("gender"): b_opts["gender"] = int(td["gender"])
		if td.has("nature"): b_opts["nature"] = int(td["nature"])
		if td.has("ability_slot"): b_opts["ability_slot"] = int(td["ability_slot"])
		if td.has("ability_id"): b_opts["ability_id"] = int(td["ability_id"])
		if td.has("ivs") and td["ivs"] is Array: b_opts["ivs"] = td["ivs"]
		if td.has("evs") and td["evs"] is Array: b_opts["evs"] = td["evs"]
		if td.has("held_item_id"): b_opts["held_item_id"] = int(td["held_item_id"])
		elif td.has("item"): b_opts["held_item_id"] = int(td["item"])
		var cm: Array = td.get("moves", []) if td.get("moves") is Array else []
		if not cm.is_empty(): b_opts["moves"] = cm
		var inst: RefCounted = BuildsRef.build_pokemon_instance(dex, mon_lv, b_opts)
		team.append(inst)
	return team

static func build_battle_payload(db: Object, spec: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	var aid := str(spec.get("area_id", ctx.get("area_id", ""))).strip_edges()
	var pid := str(ctx.get("place_id", "")).strip_edges()
	if pid.is_empty() and not aid.is_empty(): pid = NeighbourhoodsRef.place_id_from_area(aid)
	var db_ok := db != null and db.has_method("is_open") and bool(db.call("is_open"))
	var cdir := str(ctx.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)); var sp_l: Callable = ctx.get("species_lookup", Callable()); var mv_l: Callable = ctx.get("move_lookup", Callable())
	var bid := str(spec.get("battle_id", "quest_trainer")); var seed_val := int(ctx.get("team_seed", absi(bid.hash()) + 16500))
	var is_faction := bool(spec.get("faction", ctx.get("faction", false)))
	var trainer_lv := LevelRuleRef.faction_level_for_db(db) if is_faction else LevelRuleRef.trainer_level_for_db(db)
	var extra_build_opts := {}
	for k in ["evolutions_lookup", "learnset_lookup", "tm_learnset_lookup", "no_evolve", "competitive"]:
		if ctx.has(k): extra_build_opts[k] = ctx[k]
		elif spec.has(k): extra_build_opts[k] = spec[k]
	var enemies := build_trainer_team(spec.get("team", []) if spec.get("team") is Array else [], trainer_lv, seed_val, cdir, sp_l, mv_l, extra_build_opts)
	var zone := str(ctx.get("zone", "residential")); var plim := maxi(0, int(spec.get("party_limit", 0)))
	var party: Array = db.call("get_party") as Array if db_ok else []
	var tname := str(spec.get("npc_name", "Trainer")); var tspr := str(spec.get("sprite", "")); var trole := str(spec.get("role", "talk")); var tpic := int(spec.get("trainer_pic", -1))
	return {
		"source": str(ctx.get("source", "map")), "is_trainer": true, "quest_id": str(spec.get("quest_id", "")), "battle_id": bid,
		"trainer_npc_id": str(spec.get("npc_id", "")), "trainer_name": tname, "trainer_sprite": tspr, "trainer_pic": tpic, "trainer_role": trole,
		"party_limit": plim, "able_party_count": PcBoxServiceRef.count_able_in_party(party), "place_id": pid, "area_id": aid, "enemy_instances": enemies,
		"engine_opts": {"zone": zone, "encounter_zone": zone, "place_field_id": zone, "is_night": bool(ctx.get("is_night", false)), "is_haunted_interior": false, "cache_dir": cdir, "trainer_name": tname, "trainer_sprite": tspr, "trainer_pic": tpic, "trainer_role": trole, "party_limit": plim},
		"transition_opts": {"zone": zone, "enemy_level": int((enemies[0] as Object).get("level")) if not enemies.is_empty() else 10, "player_level": int((party[0] as Object).get("level")) if not party.is_empty() else 5, "is_water": false, "is_cave": str(ctx.get("source", "")) == "interior", "is_flash": false, "cache_dir": cdir, "no_rom": bool(ctx.get("no_rom", false))},
		"commit_ctx": {"caught_game_day": int(ctx.get("game_day", 1))}, "return_snapshot": (ctx.get("return_snapshot", {}) as Dictionary).duplicate(true),
		"species_lookup": sp_l, "move_lookup": mv_l, "no_rom": bool(ctx.get("no_rom", false)),
	}

static func ensure_prompt(existing: Control, parent: Node, cache_dir: String, no_rom: bool, ui_audio: Node, on_decided: Callable, on_closed: Callable) -> Control:
	var pr := existing
	if pr == null or not is_instance_valid(pr):
		pr = EmeraldYesNoPromptRef.new(); pr.name = "TrainerBattleYesNoPrompt"; parent.add_child(pr)
		pr.call("set_battle_ui_cache", cache_dir, no_rom)
		if ui_audio != null and is_instance_valid(ui_audio): pr.call("set_battle_audio", ui_audio)
		pr.decided.connect(on_decided); pr.closed.connect(on_closed)
	return pr
