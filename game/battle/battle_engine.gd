class_name BattleEngine
extends RefCounted

# Headless battle session controller & UI snapshot adapter (Plan §6, Item 123).
# Pure RefCounted: zero UI-tree or overworld-controller dependency.
# All player-facing names resolve at runtime via TextTokens.resolve.

const BattleStateRef := preload("res://battle/state/battle_state.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleAIRef := preload("res://battle/ai.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")
const CatchRef := preload("res://battle/catch.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")
const WearinessRef := preload("res://battle/weariness.gd")
const StatsRef := preload("res://creatures/stats.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const GrowthRef := preload("res://creatures/growth.gd")
const EvolutionRef := preload("res://creatures/evolution.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BattleTextRef := preload("res://battle/battle_text.gd")
const PcBoxServiceRef := preload("res://home/pc_box_service.gd")

const ERR_STORAGE_FULL: String = "Party and PC Boxes are full"
const MSG_STORAGE_FULL: String = "Party and PC Boxes are full! You can't catch any more Pokémon."

static var _os_seed_counter: int = 0

const STATE_INIT: String = "INIT"
const STATE_INTRO: String = "INTRO"
const STATE_MENU: String = "MENU"
const STATE_FIGHT: String = "FIGHT"
const STATE_BAG: String = "BAG"
const STATE_PARTY: String = "PARTY"
const STATE_RESOLVE_TURN: String = "RESOLVE_TURN"
const STATE_MESSAGE_QUEUE: String = "MESSAGE_QUEUE"
const STATE_FORCE_SWITCH: String = "FORCE_SWITCH"
const STATE_ENDED: String = "ENDED"

const STARTER_DEXES: Array[int] = [328, 607, 856]
const DEMO_DEFAULT_BAG: Dictionary = {4: 10, 3: 5, 2: 3, 13: 3, 17: 5, 26: 3, 27: 2}
const DEMO_MEGA_DEX: int = 94
const DEMO_MEGA_ITEM_ID: int = 695
const DEMO_MEGA_MOVES: Array[int] = [247, 188, 95, 194]

const STATUS_BADGES: Dictionary = {0: "", 1: "PAR", 2: "SLP", 3: "FRZ", 4: "BRN", 5: "PSN", 6: "TOX"}
const WEATHER_LABELS: Dictionary = {0: "", 1: "Rain", 2: "Harsh Sun", 3: "Sand", 4: "Hail", 5: "Strong Winds"}
const TERRAIN_MOVE_IDS: Dictionary = {1: 604, 2: 580, 3: 581, 4: 678}

# Exact 20 battle forms (user://rom_cache/data/battle_forms.json) + 3 female forms (Plan §3.1a)
# whose sprites fall back to their base species sprite until a later importer item adds them.
const BATTLE_FORM_FALLBACK_MAP: Dictionary = {
	421: 421, 716: 716, 10013: 351, 10014: 351, 10015: 351,
	10017: 555, 10018: 648, 10026: 681, 10117: 658, 10120: 718,
	10127: 746, 10136: 774, 10143: 778, 10178: 555, 10182: 845,
	10183: 845, 10185: 875, 10187: 877, 10188: 888, 10189: 889,
}
const FEMALE_FORM_FALLBACK_MAP: Dictionary = {10025: 678, 10186: 876, 10248: 902}

var state: String = STATE_INIT
var _post_message_state: String = STATE_MENU
var battle: RefCounted = null
var rng: RefCounted = null
var _ai_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _custom_species_lookup: Callable = Callable()
var _custom_move_lookup: Callable = Callable()
var _shared_event_core: RefCounted = null

var _db: Object = null
var _party_instances: Array = []
var _wild_instance: Object = null
var _enemy_instances: Array = []
var _trainer_name: String = ""
var _trainer_sprite: String = ""
var _trainer_pic: int = -1
var _trainer_role: String = "talk"
var _settings: Dictionary = {}
var _bag_inventory: Dictionary = {}
var _enforce_bag_qty: bool = false
var _read_only_preview: bool = false
var _battle_had_rain: bool = false
var _outcome_committed: bool = false
var _outcome_result: Dictionary = {}
var _pre_turn_cards: Dictionary = {}
var _last_events: Array = []
var _last_timeline: Array[Dictionary] = []
var _player_sprite_index: int = 0
var _alpha_lines: Dictionary = {}

var opponent_ai_tier: String = BattleAIRef.TIER_WILD
var is_ghost_encounter: bool = false
var _is_haunted_interior: bool = false
var _enemy_caught_override: int = -1
var last_battle_seed: int = 0
var pending_messages: Array[String] = []
var pending_message_templates: Array[String] = []
var pending_move_learns: Array[Dictionary] = []
var pending_evolutions: Array[Dictionary] = []


static func _draw_os_seed() -> int:
	_os_seed_counter += 1
	var os_rng := RandomNumberGenerator.new()
	os_rng.randomize()
	var mixed := int(os_rng.randi()) ^ (_os_seed_counter * 2654435761) ^ int(Time.get_ticks_usec())
	var out := mixed & 0x7FFFFFFF
	return out if out != 0 else _os_seed_counter


func _has_catch_storage_space() -> bool:
	if _read_only_preview or _db == null or not _db.has_method("is_open") or not bool(_db.call("is_open")): return true
	return bool(PcBoxServiceRef.has_storage_space(_db).get("ok", false))


static func _parse_ball_choice_id(choice_str: String) -> int:
	var parts: PackedStringArray = choice_str.strip_edges().split(" ", false)
	if parts.size() >= 2 and parts[1].is_valid_int():
		var head := parts[0].to_lower(); var iid := int(parts[1])
		if head == "ball" or (head == "bag" and CatchRef.is_ball_item(iid)): return iid
	return 0


func _init(random_source: RefCounted = null, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, custom_species_lookup: Callable = Callable(), custom_move_lookup: Callable = Callable(), shared_event_core: RefCounted = null) -> void:
	_cache_dir = cache_dir
	_custom_species_lookup = custom_species_lookup
	_custom_move_lookup = custom_move_lookup
	_shared_event_core = shared_event_core
	var init_seed: int = _draw_os_seed()
	last_battle_seed = init_seed
	rng = random_source if random_source != null else BattleRandomRef.create_seeded(init_seed)
	_ai_rng.seed = init_seed


static func get_form_sprite_fallback_map() -> Dictionary:
	var out: Dictionary = BATTLE_FORM_FALLBACK_MAP.duplicate()
	for pid in FEMALE_FORM_FALLBACK_MAP.keys():
		out[int(pid)] = int(FEMALE_FORM_FALLBACK_MAP[pid])
	return out


static func resolve_sprite_target(species_dex: int, pokemon_id: int = 0, form: String = "") -> Dictionary:
	var eff_pid: int = pokemon_id if pokemon_id > 0 else species_dex
	var norm_form: String = form.strip_edges().to_lower()
	if eff_pid >= 10033 and eff_pid <= 10090:
		return {"dex": eff_pid, "base_dex": species_dex, "form": "", "pokemon_id": eff_pid, "is_mega": true, "uses_base_fallback": false}
	if norm_form.begins_with("mega"):
		return {"dex": species_dex, "base_dex": species_dex, "form": norm_form, "pokemon_id": eff_pid, "is_mega": true, "uses_base_fallback": false}
	if FEMALE_FORM_FALLBACK_MAP.has(eff_pid) or norm_form == "female":
		var base_f: int = int(FEMALE_FORM_FALLBACK_MAP.get(eff_pid, species_dex))
		return {"dex": base_f, "base_dex": base_f, "form": "", "pokemon_id": eff_pid, "is_mega": false, "uses_base_fallback": true}
	if BATTLE_FORM_FALLBACK_MAP.has(eff_pid) and (eff_pid >= 10000 or not norm_form.is_empty()):
		var base_b: int = int(BATTLE_FORM_FALLBACK_MAP[eff_pid])
		return {"dex": base_b, "base_dex": base_b, "form": "", "pokemon_id": eff_pid, "is_mega": false, "uses_base_fallback": true}
	return {"dex": species_dex, "base_dex": species_dex, "form": "", "pokemon_id": eff_pid, "is_mega": false, "uses_base_fallback": false}


func _resolve_text(template: String) -> String:
	return TextTokensRef.resolve(template, _cache_dir)


func _queue_template(template: String) -> void:
	var clean_tpl: String = template.strip_edges()
	if clean_tpl.is_empty(): return
	pending_message_templates.append(clean_tpl)
	pending_messages.append(_resolve_text(clean_tpl))


func _inst_label_template(inst: Object) -> String:
	if inst == null: return "Pokémon"
	var nick: String = str(inst.get("nickname")).strip_edges()
	return nick if not nick.is_empty() else "{species:%d}" % int(inst.get("dex"))


func _battler_label_template(battler: Object, side_idx: int) -> String:
	if battler == null: return "Pokémon"
	if side_idx == 0:
		var oslot: int = int(battler.get("orig_slot"))
		if oslot >= 0 and oslot < _party_instances.size() and _party_instances[oslot] is Object:
			return _inst_label_template(_party_instances[oslot] as Object)
	var dex_val: int = int(battler.get("species_dex"))
	return ("Wild {species:%d}" if (side_idx == 1 and battle != null and bool(battle.get("is_wild"))) else "{species:%d}") % dex_val


func _load_bag_from_db(db: Object) -> Dictionary:
	var out: Dictionary = {}
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")) or not db.has_method("get_all_inventory"):
		return out
	for row_v in (db.call("get_all_inventory") as Array):
		if row_v is Dictionary:
			var iid: int = int((row_v as Dictionary).get("item_id", 0))
			var qty: int = int((row_v as Dictionary).get("qty", 0))
			if iid > 0 and qty > 0:
				out[iid] = int(out.get(iid, 0)) + qty
	return out


func _ensure_nonempty_moves(inst: Object, fallback_moves: Array[int] = [33]) -> void:
	if inst == null or not (inst.get("moves") as Array).is_empty(): return
	var ml: Callable = _custom_move_lookup if _custom_move_lookup.is_valid() else Callable()
	var built: Array[Dictionary] = []
	for mid in fallback_moves:
		var md: Dictionary = ml.call(mid) if ml.is_valid() else AssetDBRef.move(mid, _cache_dir)
		var pp: int = maxi(1, int(md.get("pp", 20)))
		built.append({"move_id": mid, "pp": pp, "pp_max": pp})
	inst.set("moves", built)


func _make_demo_mon(dex: int, lv: int, gen_rng: RandomNumberGenerator, extra_opts: Dictionary = {}, fallback_moves: Array[int] = [33]) -> RefCounted:
	var opts: Dictionary = {
		"ability_slot": 0, "stamina": 100, "ball_item_id": 4,
		"caught_category": "home_garden", "caught_game_day": 1, "cache_dir": _cache_dir,
	}
	for k in extra_opts.keys(): opts[k] = extra_opts[k]
	var inst: RefCounted = PokemonRef.generate_wild(dex, lv, gen_rng, opts)
	_ensure_nonempty_moves(inst, fallback_moves)
	return inst


func start_wild_battle(party_instances: Array, wild_instance: Object, settings: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	if party_instances.is_empty() or wild_instance == null:
		return {"ok": false, "error": "empty_party_or_wild"}
	_party_instances = party_instances.duplicate()
	_wild_instance = wild_instance
	_enemy_instances.clear(); _trainer_name = ""; _trainer_sprite = ""; _trainer_pic = -1; _trainer_role = "talk"
	_db = opts.get("db", null) as Object
	_read_only_preview = bool(opts.get("read_only_preview", false))
	_is_haunted_interior = bool(opts.get("is_haunted_interior", false))
	_alpha_lines = (opts.get("alpha_lines", {}) as Dictionary).duplicate() if opts.get("alpha_lines", null) is Dictionary else {}
	_enemy_caught_override = (1 if bool(opts["enemy_caught"]) else 0) if opts.has("enemy_caught") else -1
	_outcome_committed = false
	_outcome_result = {}
	_pre_turn_cards = {}
	_last_events = []
	_last_timeline = []
	_battle_had_rain = false
	_player_sprite_index = clampi(int(opts.get("player_sprite_index", _db.call("get_player_sprite_index") if (_db != null and _db.has_method("is_open") and bool(_db.call("is_open")) and _db.has_method("get_player_sprite_index")) else 0)), 0, 1)
	pending_messages.clear(); pending_message_templates.clear()
	pending_move_learns.clear(); pending_evolutions.clear()

	var seed_val: int = int(opts["seed"]) if (opts.has("seed") and opts["seed"] != null) else _draw_os_seed()
	last_battle_seed = seed_val
	var keep_scripted_rng: bool = rng != null and str(rng.get("mode")) in ["policy", "sequence"] and not bool(opts.get("reseed_rng", false))
	if not keep_scripted_rng:
		rng = BattleRandomRef.create_seeded(seed_val)
	_ai_rng.seed = seed_val

	_settings = settings.duplicate(true)
	if _settings.is_empty() and _db != null and _db.has_method("get_battle_settings"):
		_settings = (_db.call("get_battle_settings") as Dictionary).duplicate(true)

	_bag_inventory.clear()
	_enforce_bag_qty = false
	if opts.has("bag_items") and opts["bag_items"] is Dictionary:
		for k in (opts["bag_items"] as Dictionary).keys():
			var iid: int = int(k); var q: int = int((opts["bag_items"] as Dictionary)[k])
			if iid > 0 and q > 0: _bag_inventory[iid] = q
		_enforce_bag_qty = true
	elif _db != null and _db.has_method("is_open") and bool(_db.call("is_open")):
		_bag_inventory = _load_bag_from_db(_db)
		_enforce_bag_qty = true

	battle = BattleStateRef.new(rng, _cache_dir, _custom_species_lookup, _custom_move_lookup, _shared_event_core)
	var setup_res: Dictionary = battle.call("setup_wild_from_party", _party_instances, _wild_instance, _settings, opts)
	if not bool(setup_res.get("ok", false)): return setup_res

	opponent_ai_tier = str(opts.get("ai_tier", setup_res.get("wild_tier", BattleAIRef.TIER_WILD)))
	var foe_act: Object = (battle.get("sides")[1] as Object).call("active_battler")
	var player_act: Object = (battle.get("sides")[0] as Object).call("active_battler")
	is_ghost_encounter = foe_act != null and bool(foe_act.call("has_type", "ghost"))
	if battle.get("field") != null and int(battle.get("field").get("weather_id")) == FieldStateRef.WEATHER_RAIN:
		_battle_had_rain = true

	var intro_w_tpl := BattleTextRef.intro_wild(int(_wild_instance.get("dex")))
	_queue_template(intro_w_tpl)
	_last_timeline.append({"ev": {"k": "intro_wild", "dex": int(_wild_instance.get("dex"))}, "messages": [_resolve_text(intro_w_tpl)]})
	if player_act != null:
		var intro_p_tpl := BattleTextRef.intro_send_out(_battler_label_template(player_act, 0))
		_queue_template(intro_p_tpl)
		_last_timeline.append({"ev": {"k": "intro_send_out", "dex": int(player_act.get("species_dex"))}, "messages": [_resolve_text(intro_p_tpl)]})
	_pre_turn_cards = {"player": _build_battler_card(player_act, 0), "enemy": _build_battler_card(foe_act, 1)}
	var raw_setup_events: Array = battle.get("events") as Array if battle.get("events") is Array else []
	var lead_sw_seen: Dictionary = {0: false, 1: false}
	var post_lead_events: Array = []
	for sev_v in raw_setup_events:
		if not (sev_v is Dictionary): continue
		var sev: Dictionary = sev_v
		if str(sev.get("k", "")) == "switch":
			var sws: int = clampi(int(sev.get("side", 0)), 0, 1)
			if not bool(lead_sw_seen.get(sws, false)):
				lead_sw_seen[sws] = true
				continue
		post_lead_events.append(sev)
	_last_events = post_lead_events.duplicate(true)
	if not post_lead_events.is_empty():
		var setup_ctx: Dictionary = _build_text_ctx([_battler_label_template(player_act, 0), _battler_label_template(foe_act, 1)])
		var stl := _build_event_timeline(post_lead_events, setup_ctx)
		for stpl in (stl["templates"] as Array): _queue_template(str(stpl))
		for sitem in (stl["timeline"] as Array): _last_timeline.append(sitem as Dictionary)
	state = STATE_INTRO
	_post_message_state = STATE_ENDED if bool(battle.get("ended")) else STATE_MENU
	return {"ok": true, "seed": seed_val, "state": state, "is_ghost_encounter": is_ghost_encounter, "opponent_ai_tier": opponent_ai_tier, "snapshot": get_ui_snapshot()}


func start_wild_battle_from_db(db: Object, wild_instance: Object, opts: Dictionary = {}) -> Dictionary:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return {"ok": false, "error": "database_not_open"}
	var party: Array = db.call("get_party") as Array
	if party.is_empty(): return {"ok": false, "error": "empty_party"}
	var merged: Dictionary = opts.duplicate(true)
	merged["db"] = db
	return start_wild_battle(party, wild_instance, db.call("get_battle_settings") as Dictionary, merged)


func start_trainer_battle(party_instances: Array, enemy_instances: Array, settings: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	if party_instances.is_empty() or enemy_instances.is_empty(): return {"ok": false, "error": "empty_party_or_enemy"}
	var p_limit := maxi(0, int(opts.get("party_limit", 0)))
	if p_limit > 0:
		var trimmed: Array = []
		for p_v in party_instances:
			if p_v is Object and int((p_v as Object).get("current_hp")) > 0:
				trimmed.append(p_v)
				if trimmed.size() >= p_limit: break
		if trimmed.is_empty(): return {"ok": false, "error": "zero_able_party"}
		_party_instances = trimmed
	else: _party_instances = party_instances.duplicate()
	_wild_instance = null; _enemy_instances = enemy_instances.duplicate()
	_trainer_name = str(opts.get("trainer_name", "Challenger")).strip_edges()
	_trainer_sprite = str(opts.get("trainer_sprite", "")); _trainer_pic = int(opts.get("trainer_pic", -1)); _trainer_role = str(opts.get("trainer_role", "talk"))
	_db = opts.get("db", null) as Object; _read_only_preview = bool(opts.get("read_only_preview", false))
	_is_haunted_interior = false; _enemy_caught_override = 0; _alpha_lines = {}
	_outcome_committed = false; _outcome_result = {}; _pre_turn_cards = {}; _last_events = []; _last_timeline = []; _battle_had_rain = false
	_player_sprite_index = clampi(int(opts.get("player_sprite_index", _db.call("get_player_sprite_index") if (_db != null and _db.has_method("is_open") and bool(_db.call("is_open")) and _db.has_method("get_player_sprite_index")) else 0)), 0, 1)
	pending_messages.clear(); pending_message_templates.clear(); pending_move_learns.clear(); pending_evolutions.clear()
	var seed_val: int = int(opts["seed"]) if (opts.has("seed") and opts["seed"] != null) else _draw_os_seed()
	last_battle_seed = seed_val
	if not (rng != null and str(rng.get("mode")) in ["policy", "sequence"] and not bool(opts.get("reseed_rng", false))):
		rng = BattleRandomRef.create_seeded(seed_val)
	_ai_rng.seed = seed_val; _settings = settings.duplicate(true)
	if _settings.is_empty() and _db != null and _db.has_method("get_battle_settings"): _settings = (_db.call("get_battle_settings") as Dictionary).duplicate(true)
	_bag_inventory.clear(); _enforce_bag_qty = false
	if opts.has("bag_items") and opts["bag_items"] is Dictionary:
		for k in (opts["bag_items"] as Dictionary).keys():
			if int(k) > 0 and int((opts["bag_items"] as Dictionary)[k]) > 0: _bag_inventory[int(k)] = int((opts["bag_items"] as Dictionary)[k])
		_enforce_bag_qty = true
	elif _db != null and _db.has_method("is_open") and bool(_db.call("is_open")):
		_bag_inventory = _load_bag_from_db(_db); _enforce_bag_qty = true
	battle = BattleStateRef.new(rng, _cache_dir, _custom_species_lookup, _custom_move_lookup, _shared_event_core)
	var setup_res: Dictionary = battle.call("setup_trainer_from_party", _party_instances, _enemy_instances, _settings, opts)
	if not bool(setup_res.get("ok", false)): return setup_res
	opponent_ai_tier = str(opts.get("ai_tier", setup_res.get("trainer_tier", BattleAIRef.TIER_TACTICAL)))
	var foe_act: Object = (battle.get("sides")[1] as Object).call("active_battler")
	var player_act: Object = (battle.get("sides")[0] as Object).call("active_battler")
	is_ghost_encounter = false
	if battle.get("field") != null and int(battle.get("field").get("weather_id")) == FieldStateRef.WEATHER_RAIN: _battle_had_rain = true
	var intro_t_tpl := BattleTextRef.intro_trainer(_trainer_name); _queue_template(intro_t_tpl)
	_last_timeline.append({"ev": {"k": "intro_trainer", "trainer_name": _trainer_name, "trainer_sprite": _trainer_sprite, "trainer_pic": _trainer_pic, "trainer_role": _trainer_role}, "messages": [_resolve_text(intro_t_tpl)]})
	var foe_dex := int(foe_act.get("species_dex")) if foe_act != null else int((_enemy_instances[0] as Object).get("dex"))
	var send_t_tpl := BattleTextRef.trainer_send_out(_trainer_name, foe_dex); _queue_template(send_t_tpl)
	_last_timeline.append({"ev": {"k": "trainer_send_out", "dex": foe_dex}, "messages": [_resolve_text(send_t_tpl)]})
	if player_act != null:
		var intro_p_tpl := BattleTextRef.intro_send_out(_battler_label_template(player_act, 0)); _queue_template(intro_p_tpl)
		_last_timeline.append({"ev": {"k": "intro_send_out", "dex": int(player_act.get("species_dex"))}, "messages": [_resolve_text(intro_p_tpl)]})
	_pre_turn_cards = {"player": _build_battler_card(player_act, 0), "enemy": _build_battler_card(foe_act, 1)}
	var lead_sw: Dictionary = {0: false, 1: false}; var post_lead: Array = []
	for sev_v in (battle.get("events") as Array if battle.get("events") is Array else []):
		if not (sev_v is Dictionary): continue
		var sev: Dictionary = sev_v
		if str(sev.get("k", "")) == "switch":
			var sws := clampi(int(sev.get("side", 0)), 0, 1)
			if not bool(lead_sw.get(sws, false)): lead_sw[sws] = true; continue
		post_lead.append(sev)
	_last_events = post_lead.duplicate(true)
	if not post_lead.is_empty():
		var stl := _build_event_timeline(post_lead, _build_text_ctx([_battler_label_template(player_act, 0), _battler_label_template(foe_act, 1)]))
		for stpl in (stl["templates"] as Array): _queue_template(str(stpl))
		for sitem in (stl["timeline"] as Array): _last_timeline.append(sitem as Dictionary)
	state = STATE_INTRO; _post_message_state = STATE_ENDED if bool(battle.get("ended")) else STATE_MENU
	return {"ok": true, "seed": seed_val, "state": state, "is_trainer": true, "opponent_ai_tier": opponent_ai_tier, "snapshot": get_ui_snapshot()}


func start_trainer_battle_from_db(db: Object, enemy_instances: Array, opts: Dictionary = {}) -> Dictionary:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")): return {"ok": false, "error": "database_not_open"}
	var party: Array = db.call("get_party") as Array
	if party.is_empty(): return {"ok": false, "error": "empty_party"}
	var merged: Dictionary = opts.duplicate(true); merged["db"] = db
	return start_trainer_battle(party, enemy_instances, db.call("get_battle_settings") as Dictionary, merged)


func start_demo_battle(db: Object = null, demo_cfg: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var zone: String = str(demo_cfg.get("zone", "cemetery")).strip_edges().to_lower()
	if zone.is_empty(): zone = "cemetery"
	var wild_dex: int = clampi(int(demo_cfg.get("wild_dex", 92)), 1, 905)
	var wild_level: int = clampi(int(demo_cfg.get("wild_level", 5)), 1, 100)
	var seed_val: int = int(demo_cfg.get("seed", 20261201))
	var stage: String = str(demo_cfg.get("stage", "")).strip_edges().to_lower()

	rng = BattleRandomRef.create_seeded(seed_val)
	_ai_rng.seed = seed_val
	var gen_rng := RandomNumberGenerator.new()
	gen_rng.seed = seed_val

	var settings: Dictionary = {"difficulty": "standard", "has_keystone": 0, "field_effects_enabled": 1}
	var party: Array = []
	if db != null and db.has_method("is_open") and bool(db.call("is_open")):
		var db_set: Dictionary = db.call("get_battle_settings") as Dictionary
		if not db_set.is_empty(): settings = db_set.duplicate(true)
		if stage != "mega" and not bool(opts.get("force_demo_starters", false)):
			var db_party: Array = db.call("get_party") as Array
			if not db_party.is_empty(): party = db_party

	if stage == "mega":
		settings["has_keystone"] = 1
		party = [_make_demo_mon(DEMO_MEGA_DEX, 36, gen_rng, {"held_item_id": DEMO_MEGA_ITEM_ID}, DEMO_MEGA_MOVES)]
		for sdex in STARTER_DEXES: party.append(_make_demo_mon(sdex, 5, gen_rng))
	elif party.is_empty():
		for sdex in STARTER_DEXES: party.append(_make_demo_mon(sdex, 5, gen_rng))

	var wild_inst: RefCounted = PokemonRef.generate_wild(wild_dex, wild_level, gen_rng, {"cache_dir": _cache_dir})
	_ensure_nonempty_moves(wild_inst, [33])

	var bag_map: Dictionary = _load_bag_from_db(db)
	var has_usable: bool = false
	for iid in bag_map.keys():
		if int(bag_map[iid]) > 0 and BagActionsRef.is_supported_item(int(iid)):
			has_usable = true; break
	if not has_usable: bag_map = DEMO_DEFAULT_BAG.duplicate()

	var merged: Dictionary = opts.duplicate(true)
	merged["db"] = db; merged["zone"] = zone; merged["encounter_zone"] = zone; merged["place_field_id"] = zone
	merged["in_distortion_field"] = bool(demo_cfg.get("in_distortion_field", false))
	merged["is_haunted_interior"] = bool(demo_cfg.get("is_haunted_interior", false))
	if demo_cfg.has("enemy_caught"): merged["enemy_caught"] = bool(demo_cfg["enemy_caught"])
	merged["seed"] = seed_val; merged["bag_items"] = bag_map
	return start_wild_battle(party, wild_inst, settings, merged)


func is_ended() -> bool:
	return battle != null and bool(battle.get("ended"))


func open_submenu(menu_state: String) -> bool:
	if is_ended(): return false
	if state == STATE_FORCE_SWITCH: return menu_state == STATE_PARTY
	if state in [STATE_MENU, STATE_FIGHT, STATE_BAG, STATE_PARTY] and menu_state in [STATE_MENU, STATE_FIGHT, STATE_BAG, STATE_PARTY]:
		state = menu_state
		return true
	return false


func back_to_menu() -> bool:
	if state in [STATE_FIGHT, STATE_BAG, STATE_PARTY]:
		state = STATE_MENU
		return true
	return false


func advance_message() -> Dictionary:
	if pending_messages.is_empty():
		if state in [STATE_INTRO, STATE_MESSAGE_QUEUE]:
			state = STATE_ENDED if is_ended() else _post_message_state
		return {"has_more": false, "message": "", "template": "", "state": state}
	var msg: String = pending_messages.pop_front()
	var tpl: String = pending_message_templates.pop_front() if not pending_message_templates.is_empty() else msg
	if pending_messages.is_empty() and state in [STATE_INTRO, STATE_MESSAGE_QUEUE]:
		state = STATE_ENDED if is_ended() else _post_message_state
	return {"has_more": not pending_messages.is_empty(), "message": msg, "template": tpl, "state": state}


func acknowledge_messages() -> String:
	pending_messages.clear(); pending_message_templates.clear()
	if state in [STATE_INTRO, STATE_MESSAGE_QUEUE]:
		state = STATE_ENDED if is_ended() else _post_message_state
	return state


func _item_needs_party_target(item_id: int) -> bool:
	if CatchRef.is_ball_item(item_id) or BagActionsRef.ESCAPE_DOLL_ITEMS.has(item_id): return false
	return BagActionsRef.HP_HEAL_AMOUNTS.has(item_id) or BagActionsRef.STATUS_CURE_MAP.has(item_id) \
		or BagActionsRef.REVIVE_ITEMS.has(item_id) or BagActionsRef.PP_ITEMS.has(item_id)


func get_available_bag_items() -> Array[Dictionary]:
	var balls: Array[Dictionary] = []; var meds: Array[Dictionary] = []
	if battle == null: return balls
	var ids: Array = _bag_inventory.keys(); ids.sort()
	var p_count: int = (battle.get("sides")[0].get("pokemon") as Array).size()
	var has_space: bool = _has_catch_storage_space()
	for iid_v in ids:
		var iid: int = int(iid_v); var qty: int = int(_bag_inventory.get(iid_v, 0))
		if qty <= 0 or not BagActionsRef.is_supported_item(iid): continue
		var is_ball: bool = CatchRef.is_ball_item(iid)
		var needs_t: bool = _item_needs_party_target(iid)
		var usable: bool = false; var reason: String = ""
		if needs_t:
			for sl in range(p_count):
				var chk: Dictionary = BagActionsRef.can_use_item(battle, 0, iid, sl, -1)
				if bool(chk.get("ok", false)): usable = true; break
				elif reason.is_empty(): reason = str(chk.get("error", ""))
		else:
			var chk: Dictionary = BagActionsRef.can_use_item(battle, 0, iid, 0, -1)
			usable = bool(chk.get("ok", false)); reason = "" if usable else str(chk.get("error", ""))
			if is_ball and usable and not has_space:
				usable = false
				reason = ERR_STORAGE_FULL
		var tpl: String = "{item:%d}" % iid
		var entry: Dictionary = {
			"item_id": iid, "name": _resolve_text(tpl), "name_template": tpl, "qty": qty,
			"category": "ball" if is_ball else "medicine", "usable": usable, "reason": reason,
			"needs_party_target": needs_t, "choice_prefix": ("ball %d" if is_ball else "bag %d") % iid,
		}
		if is_ball: balls.append(entry)
		else: meds.append(entry)
	balls.append_array(meds)
	return balls


func get_party_view() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if battle == null: return out
	var s0: Object = battle.get("sides")[0]; var pokes: Array = s0.get("pokemon")
	var act: Object = s0.call("active_battler")
	var trapped: bool = act != null and (bool(act.get("trapped")) or act.call("get_locked_move") != null)
	var is_force: bool = str(s0.get("request_state")) == "switch"
	var st_max: int = WearinessRef._max_stamina()
	for i in range(pokes.size()):
		var b: Object = pokes[i]
		var hp: int = int(b.get("hp")); var mhp: int = maxi(1, int(b.get("max_hp")))
		var st_v: int = int(b.get("stamina")); var is_act: bool = bool(b.get("is_active"))
		var is_fnt: bool = bool(b.get("fainted")) or hp <= 0
		var is_exh: bool = bool(battle.get("weariness_enabled")) and WearinessRef.is_exhausted(st_v)
		var st_c: int = int(b.get("status")); var lbl: String = _battler_label_template(b, 0)
		var dv: int = int(b.get("species_dex")); var pv: int = int(b.get("pokemon_id")); var fv: String = str(b.get("effective_form"))
		out.append({
			"slot": i, "orig_slot": int(b.get("orig_slot")), "uid": str(b.get("uid")),
			"dex": dv, "pokemon_id": pv, "effective_form": fv, "name": _resolve_text(lbl), "name_template": lbl,
			"level": int(b.get("level")), "gender": int(b.get("gender")), "hp": hp, "max_hp": mhp, "hp_ratio": clampf(float(hp) / float(mhp), 0.0, 1.0),
			"status": st_c, "status_label": str(STATUS_BADGES.get(st_c, "")), "stamina": st_v, "stamina_max": st_max,
			"is_active": is_act, "fainted": is_fnt, "is_weary": WearinessRef.is_weary(st_v), "is_exhausted": is_exh,
			"can_switch_in": (not is_act) and (not is_fnt) and (not is_exh) and (is_force or not trapped),
			"choice": "switch %d" % (i + 1), "sprite": resolve_sprite_target(dv, pv, fv),
		})
	return out


func _build_moves_view(pkmn: Object) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if pkmn == null or battle == null: return out
	var locked: Variant = pkmn.call("get_locked_move")
	if locked != null:
		var is_r: bool = (locked is String and str(locked) == "recharge")
		var lmid: int = 0 if is_r else int(locked)
		var tpl: String = "Recharge" if is_r else "{move:%d}" % lmid
		var md: Dictionary = battle.call("lookup_move", lmid) if lmid > 0 else {}
		return [{"slot": 0, "choice": "move 1", "move_id": lmid, "name": _resolve_text(tpl), "name_template": tpl, "type": str(md.get("type", "normal")), "damage_class": str(md.get("damage_class", "physical")), "pp": 1, "max_pp": 1, "disabled": false, "usable": true, "is_locked": true, "is_struggle": false}]
	var m_arr: Array = pkmn.get("moves"); var any_u: bool = false
	for i in range(m_arr.size()):
		var ms: Dictionary = m_arr[i]; var mid: int = int(ms.get("move_id", 0))
		var pp: int = int(ms.get("pp", 0)); var mpp: int = maxi(1, int(ms.get("max_pp", 1)))
		var dis: bool = bool(ms.get("disabled", false)); var usable: bool = pp > 0 and not dis
		if usable: any_u = true
		var md: Dictionary = battle.call("lookup_move", mid); var tpl: String = "{move:%d}" % mid
		out.append({"slot": i, "choice": "move %d" % (i + 1), "move_id": mid, "name": _resolve_text(tpl), "name_template": tpl, "type": str(md.get("type", "normal")), "damage_class": str(md.get("damage_class", "physical")), "pp": pp, "max_pp": mpp, "disabled": dis, "disabled_source": str(ms.get("disabled_source", "")), "usable": usable, "is_locked": false, "is_struggle": false})
	if not any_u:
		out.append({"slot": 0, "choice": "move 1", "move_id": 165, "name": _resolve_text("{move:165}"), "name_template": "{move:165}", "type": "normal", "damage_class": "physical", "pp": 1, "max_pp": 1, "disabled": false, "usable": true, "is_locked": false, "is_struggle": true})
	return out


func _build_field_view() -> Dictionary:
	var zid: String = str(battle.get("place_field_id")).strip_edges().to_lower()
	var zlbl: String = zid.capitalize() if not zid.is_empty() else "Field"
	var fe_on: bool = bool(battle.get("field_effects_enabled")); var dist: bool = bool(battle.get("in_distortion_field"))
	var f: Object = battle.get("field")
	var wid: int = int(f.get("weather_id")) if f != null else 0
	var wt: int = int((f.get("weather_state") as Dictionary).get("duration", 0)) if f != null else 0
	var tid: int = int(f.get("terrain_id")) if f != null else 0
	var tt: int = int((f.get("terrain_state") as Dictionary).get("duration", 0)) if f != null else 0
	var wlbl: String = str(WEATHER_LABELS.get(wid, "")); var tlbl: String = ""
	if TERRAIN_MOVE_IDS.has(tid):
		var rt: String = _resolve_text("{move:%d}" % int(TERRAIN_MOVE_IDS[tid]))
		tlbl = ("Terrain %d" % tid) if rt.begins_with("Move #") else rt
	var parts: Array[String] = ["Zone: %s%s" % [zlbl, " + Distortion" if dist else ""] if fe_on else "Zone: %s (Field Off)" % zlbl]
	if not wlbl.is_empty(): parts.append("Weather: %s%s" % [wlbl, (" (%dt)" % wt) if wt > 0 else ""])
	if not tlbl.is_empty(): parts.append("Terrain: %s%s" % [tlbl, (" (%dt)" % tt) if tt > 0 else ""])
	return {"zone": zid, "zone_label": zlbl, "in_distortion_field": dist, "is_haunted_interior": _is_haunted_interior, "field_effects_enabled": fe_on, "weather_id": wid, "weather_label": wlbl, "weather_turns": wt, "terrain_id": tid, "terrain_label": tlbl, "terrain_turns": tt, "pill_text": "  |  ".join(parts)}


func _is_enemy_species_caught(dex_val: int) -> bool:
	if _enemy_caught_override >= 0:
		return _enemy_caught_override == 1
	if _db != null and _db.has_method("is_open") and bool(_db.call("is_open")) and _db.has_method("get_pokedex_entry"):
		var px: Variant = _db.call("get_pokedex_entry", dex_val)
		if px is Dictionary:
			return int((px as Dictionary).get("caught", 0)) > 0
	return false


func _build_battler_card(b: Object, side_idx: int) -> Dictionary:
	if b == null: return {}
	var dv: int = int(b.get("species_dex")); var pv: int = int(b.get("pokemon_id")); var fv: String = str(b.get("effective_form"))
	var hp: int = int(b.get("hp")); var mhp: int = maxi(1, int(b.get("max_hp")))
	var st_c: int = int(b.get("status")); var lv: int = int(b.get("level"))
	var lbl: String = _battler_label_template(b, side_idx)
	var shiny: bool = false; var exp_v: int = 0; var exp_f: int = 0; var exp_n: int = 1; var exp_r: float = 0.0
	if side_idx == 0:
		var os: int = int(b.get("orig_slot"))
		if os >= 0 and os < _party_instances.size() and _party_instances[os] is Object:
			var inst: Object = _party_instances[os] as Object
			var sp_d: Dictionary = battle.call("lookup_species", int(inst.get("dex")), str(inst.call("effective_form")))
			if _outcome_committed:
				lv = maxi(lv, int(inst.get("level")))
				hp = int(inst.get("current_hp"))
				mhp = maxi(1, int(inst.call("get_max_hp", sp_d, _cache_dir)))
			shiny = bool(inst.get("is_shiny")); exp_v = int(inst.get("exp"))
			var gr: int = int(sp_d.get("growth_rate_id", GrowthRef.GROWTH_MEDIUM_FAST))
			exp_f = GrowthRef.exp_for_level(gr, lv); exp_n = GrowthRef.exp_for_level(gr, mini(100, lv + 1))
			exp_r = 1.0 if lv >= 100 else clampf(float(exp_v - exp_f) / float(maxi(1, exp_n - exp_f)), 0.0, 1.0)
	elif _wild_instance != null:
		shiny = bool(_wild_instance.get("is_shiny"))
	var st_v: int = int(b.get("stamina")); var st_max: int = WearinessRef._max_stamina()
	return {
		"slot": int(b.get("slot")), "orig_slot": int(b.get("orig_slot")), "uid": str(b.get("uid")),
		"dex": dv, "pokemon_id": pv, "effective_form": fv, "name": _resolve_text(lbl), "name_template": lbl,
		"level": lv, "gender": int(b.get("gender")), "species_caught": (side_idx == 1 and _is_enemy_species_caught(dv)),
		"hp": hp, "max_hp": mhp, "hp_ratio": clampf(float(hp) / float(mhp), 0.0, 1.0),
		"status": st_c, "status_label": str(STATUS_BADGES.get(st_c, "")),
		"stamina": st_v, "stamina_max": st_max, "stamina_ratio": clampf(float(st_v) / float(maxi(1, st_max)), 0.0, 1.0),
		"is_weary": WearinessRef.is_weary(st_v), "exp": exp_v, "exp_floor": exp_f, "exp_next": exp_n, "exp_ratio": exp_r,
		"types": b.call("get_all_types"), "is_shiny": shiny, "fainted": bool(b.get("fainted")) or hp <= 0,
		"fog_swollen": bool(b.get("fog_swollen")), "swollen_veil_active": bool(b.get("swollen_veil_active")),
		"trapped": bool(b.get("trapped")), "can_mega_evo": side_idx == 0 and bool(battle.call("_active_can_mega_evo", battle.get("sides")[0])),
		"sprite": resolve_sprite_target(dv, pv, fv),
	}


func get_ui_snapshot() -> Dictionary:
	if battle == null: return {"state": state, "ended": false}
	var s0: Object = battle.get("sides")[0]; var s1: Object = battle.get("sides")[1]
	var p_act: Object = s0.call("active_battler"); var e_act: Object = s1.call("active_battler")
	var has_ks: bool = bool(battle.call("is_mega_allowed", 0))
	return {
		"state": state, "post_message_state": _post_message_state, "seed": last_battle_seed, "turn": int(battle.get("turn")),
		"ended": bool(battle.get("ended")), "winner": int(battle.get("winner")), "end_reason": str(battle.get("end_reason")),
		"is_wild": bool(battle.get("is_wild")), "is_alpha_battle": bool(battle.get("is_alpha_battle")), "can_flee": bool(battle.get("can_flee")),
		"is_trainer": not bool(battle.get("is_wild")), "trainer_name": _trainer_name,
		"trainer_sprite": _trainer_sprite, "trainer_pic": _trainer_pic, "trainer_role": _trainer_role,
		"is_ghost_encounter": is_ghost_encounter, "difficulty_id": str(battle.get("difficulty_id")),
		"opponent_ai_tier": opponent_ai_tier, "has_keystone": has_ks,
		"can_mega_evo": has_ks and bool(battle.call("_active_can_mega_evo", s0)), "mega_used": bool(s0.get("mega_used")),
		"zone": str(battle.get("place_field_id")), "in_distortion_field": bool(battle.get("in_distortion_field")),
		"is_haunted_interior": _is_haunted_interior,
		"field_effects_enabled": bool(battle.get("field_effects_enabled")), "field": _build_field_view(),
		"enemy": _build_battler_card(e_act, 1), "player": _build_battler_card(p_act, 0),
		"moves": _build_moves_view(p_act), "bag": get_available_bag_items(), "party": get_party_view(),
		"medicine_used": int(battle.get("medicine_used_count")), "medicine_cap": int(battle.get("medicine_cap")),
		"pending_messages": pending_messages.duplicate(), "pending_message_templates": pending_message_templates.duplicate(),
		"pending_move_learns": pending_move_learns.duplicate(true), "pending_evolutions": pending_evolutions.duplicate(true),
		"player_sprite_index": _player_sprite_index, "pre_turn_cards": _pre_turn_cards.duplicate(true),
		"last_events": _last_events.duplicate(true), "last_timeline": _last_timeline.duplicate(true),
		"last_outcome": _outcome_result.duplicate(true),
	}


func _check_bag_choice_qty(choice_str: String) -> Dictionary:
	if not _enforce_bag_qty: return {"ok": true}
	var parts: PackedStringArray = choice_str.strip_edges().split(" ", false)
	if parts.size() >= 2 and (parts[0].to_lower() == "bag" or parts[0].to_lower() == "ball") and parts[1].is_valid_int():
		var iid: int = int(parts[1])
		if int(_bag_inventory.get(iid, 0)) <= 0:
			return {"ok": false, "error": "item %d not in bag" % iid}
	return {"ok": true}


func _build_text_ctx(side_labels: Array[String], pre_party_slot_labels: Array[String] = []) -> Dictionary:
	var by_dex: Dictionary = {}
	for inst_v in _party_instances:
		if inst_v is Object:
			var inst: Object = inst_v
			var dx: int = int(inst.get("dex"))
			if not by_dex.has(dx):
				by_dex[dx] = _inst_label_template(inst)
	var slot_labels: Array[String] = pre_party_slot_labels.duplicate()
	if slot_labels.is_empty() and battle != null and (battle.get("sides") as Array).size() > 0:
		for bp_v in (battle.get("sides")[0].get("pokemon") as Array):
			slot_labels.append(_battler_label_template(bp_v as Object, 0))
	return {
		"labels": [side_labels[0], side_labels[1]],
		"party_slot_labels": slot_labels,
		"party_label_by_dex": by_dex,
		"is_wild": battle != null and bool(battle.get("is_wild")),
		"is_alpha_battle": battle != null and bool(battle.get("is_alpha_battle")),
		"alpha_lines": _alpha_lines,
		"trainer_name": _trainer_name,
		"wild_dex": int(_wild_instance.get("dex")) if _wild_instance != null else 0,
	}


func _build_event_timeline(events: Array, ctx: Dictionary) -> Dictionary:
	var templates: Array[String] = []; var timeline: Array[Dictionary] = []
	var work_ctx: Dictionary = ctx.duplicate(true)
	if not (work_ctx.get("labels", null) is Array): work_ctx["labels"] = ["Pokémon", "Wild Pokémon"]
	var i: int = 0
	while i < events.size():
		var ev_v: Variant = events[i]; i += 1
		if not (ev_v is Dictionary): continue
		var ev: Dictionary = ev_v; var k: String = str(ev.get("k", ""))
		if k == "switch" or k == "drag":
			var sw_side: int = clampi(int(ev.get("side", 0)), 0, 1)
			(work_ctx["labels"] as Array)[sw_side] = BattleTextRef._switch_label_for(sw_side, int(ev.get("dex", 0)), work_ctx)
		if k == "sethp" and str(ev.get("from", "")) == "move:220":
			var pair_ev: Array = [ev]
			if i < events.size() and events[i] is Dictionary and str((events[i] as Dictionary).get("k", "")) == "sethp" and str((events[i] as Dictionary).get("from", "")) == "move:220":
				pair_ev.append(events[i]); i += 1
			var p_tpl := "The battlers shared their pain!"
			templates.append(p_tpl)
			timeline.append({"ev": ev, "paired": pair_ev, "messages": [_resolve_text(p_tpl)]})
			continue
		var lines: Array[String] = BattleTextRef.format_event(ev, work_ctx)
		var r_msgs: Array[String] = []
		for line in lines:
			if not line.is_empty():
				templates.append(line); r_msgs.append(_resolve_text(line))
		timeline.append({"ev": ev, "messages": r_msgs})
	return {"templates": templates, "timeline": timeline}


func _translate_events(events: Array, pre_lbl: Array[String], pre_slot_lbls: Array[String]) -> Array[String]:
	var ctx: Dictionary = _build_text_ctx(pre_lbl, pre_slot_lbls)
	var built := _build_event_timeline(events, ctx)
	var tpls: Array[String] = built["templates"]
	_last_timeline = built["timeline"]
	if bool(battle.get("ended")) and str(battle.get("end_reason")) == "ko" and int(battle.get("winner")) == 1:
		var btpl := BattleTextRef.battle_blackout()
		tpls.append(btpl)
		_last_timeline.append({"ev": {"k": "blackout"}, "messages": [_resolve_text(btpl)]})
	return tpls


func submit_player_choice(choice_str: String) -> Dictionary:
	if battle == null: return {"ok": false, "error": "battle_not_started"}
	if bool(battle.get("ended")): state = STATE_ENDED; return {"ok": false, "error": "battle_already_ended"}
	if state in [STATE_INTRO, STATE_MESSAGE_QUEUE]: acknowledge_messages()

	var trimmed: String = choice_str.strip_edges()
	var qty_chk: Dictionary = _check_bag_choice_qty(trimmed)
	if not bool(qty_chk.get("ok", false)): return qty_chk
	if _parse_ball_choice_id(trimmed) > 0 and not _has_catch_storage_space():
		var sf_msg: String = _resolve_text(MSG_STORAGE_FULL); _queue_template(MSG_STORAGE_FULL)
		_last_events = []; _last_timeline = [{"ev": {"k": "post_msg"}, "messages": [sf_msg]}]
		_post_message_state = STATE_MENU; state = STATE_MESSAGE_QUEUE
		return {"ok": false, "error": ERR_STORAGE_FULL, "storage_full": true, "state": state, "post_message_state": _post_message_state, "messages": [sf_msg], "message_templates": [MSG_STORAGE_FULL], "events": [], "snapshot": get_ui_snapshot()}
	var val0: Dictionary = battle.call("_validate_side_choice", 0, trimmed)
	if not bool(val0.get("ok", false)):
		var err_s: String = str(val0.get("error", ""))
		if trimmed.to_lower() == "run" and (err_s == "active pokemon is trapped" or err_s == "active pokemon is locked" or err_s == "cannot run from this battle" or err_s == "cannot run from alpha battle"):
			var ce_tpl: String = BattleTextRef.cant_escape()
			if err_s == "cannot run from alpha battle":
				var wd_no_run: int = int(_wild_instance.get("dex")) if _wild_instance != null else 0
				ce_tpl = BattleTextRef.alpha_line("alpha_no_run", wd_no_run, _alpha_lines)
			elif err_s == "cannot run from this battle":
				ce_tpl = BattleTextRef.cant_run_trainer()
			var ce_msg: String = _resolve_text(ce_tpl)
			_queue_template(ce_tpl)
			_last_events = []
			_last_timeline = [{"ev": {"k": "run", "side": 0, "escaped": false}, "messages": [ce_msg]}]
			_post_message_state = STATE_MENU
			state = STATE_MESSAGE_QUEUE
			return {
				"ok": false, "error": err_s,
				"trapped": (err_s == "active pokemon is trapped"),
				"locked": (err_s == "active pokemon is locked"),
				"state": state, "post_message_state": _post_message_state,
				"messages": [ce_msg], "message_templates": [ce_tpl], "events": [],
				"snapshot": get_ui_snapshot(),
			}
		return val0

	var s0: Object = battle.get("sides")[0]; var s1: Object = battle.get("sides")[1]
	var p_act: Object = s0.call("active_battler"); var e_act: Object = s1.call("active_battler")
	var pre_p_by_dex: Dictionary = {}
	for bp_c in (s0.get("pokemon") as Array):
		if bp_c is Object: pre_p_by_dex[int((bp_c as Object).get("species_dex"))] = _build_battler_card(bp_c as Object, 0)
	_pre_turn_cards = {"player": _build_battler_card(p_act, 0), "enemy": _build_battler_card(e_act, 1), "party_by_dex": pre_p_by_dex}
	var pre_lbl: Array[String] = [_battler_label_template(p_act, 0), _battler_label_template(e_act, 1)]
	var pre_slot_lbls: Array[String] = []
	for bp_v in (s0.get("pokemon") as Array):
		pre_slot_lbls.append(_battler_label_template(bp_v as Object, 0))
	var pre_cons: int = (battle.get("consumed_bag_items") as Array).size()

	var opp_choice: String = ""
	if str(s1.get("request_state")) != "":
		opp_choice = str(BattleAIRef.choose_action(battle, 1, opponent_ai_tier, _ai_rng).get("choice", "pass"))
		if opp_choice.begins_with("move ") and not opp_choice.ends_with(" mega") and bool(battle.call("is_mega_allowed", 1)) and bool(battle.call("_active_can_mega_evo", s1)):
			opp_choice += " mega"

	state = STATE_RESOLVE_TURN
	var snap: Dictionary = battle.call("make_choices", trimmed, opp_choice)
	if not bool(snap.get("ok", false)):
		state = STATE_FORCE_SWITCH if str(s0.get("request_state")) == "switch" else STATE_MENU
		return snap

	if battle.get("field") != null and int(battle.get("field").get("weather_id")) == FieldStateRef.WEATHER_RAIN:
		_battle_had_rain = true
	var consumed_arr: Array = battle.get("consumed_bag_items")
	for ci in range(pre_cons, consumed_arr.size()):
		var ciid: int = int(consumed_arr[ci])
		if _bag_inventory.has(ciid):
			_bag_inventory[ciid] = maxi(0, int(_bag_inventory[ciid]) - 1)
			if int(_bag_inventory[ciid]) <= 0: _bag_inventory.erase(ciid)

	var turn_events: Array = (snap.get("events", []) as Array).duplicate(true) if snap.get("events") is Array else []
	var sw_guard := 0
	while not _enemy_instances.is_empty() and not bool(battle.get("ended")) and str(s0.get("request_state")) == "" and str(s1.get("request_state")) == "switch" and sw_guard < 8:
		sw_guard += 1
		var opp_sw: String = str(BattleAIRef.choose_action(battle, 1, opponent_ai_tier, _ai_rng).get("choice", "switch 2"))
		var sw_snap: Dictionary = battle.call("make_choices", "", opp_sw)
		if not bool(sw_snap.get("ok", false)): break
		if sw_snap.get("events") is Array: turn_events.append_array(sw_snap["events"] as Array)
	_last_events = turn_events.duplicate(true)
	var new_tpls: Array[String] = _translate_events(turn_events, pre_lbl, pre_slot_lbls)
	var new_msgs: Array[String] = []
	for tpl in new_tpls:
		_queue_template(tpl)
		new_msgs.append(_resolve_text(tpl))

	_post_message_state = STATE_ENDED if bool(battle.get("ended")) else (STATE_FORCE_SWITCH if str(s0.get("request_state")) == "switch" else STATE_MENU)
	state = STATE_MESSAGE_QUEUE if not pending_messages.is_empty() else _post_message_state
	return {
		"ok": true, "state": state, "post_message_state": _post_message_state, "opponent_choice": opp_choice,
		"messages": new_msgs, "message_templates": new_tpls, "events": turn_events,
		"ended": bool(battle.get("ended")), "winner": int(battle.get("winner")),
		"end_reason": str(battle.get("end_reason")), "snapshot": get_ui_snapshot(),
	}


func commit_outcome_to_db(db: Object = null, ctx: Dictionary = {}) -> Dictionary:
	if battle == null: return {"ok": false, "error": "battle_not_started"}
	if _outcome_committed: return _outcome_result.duplicate(true)
	var eff_db: Object = null if _read_only_preview else (db if db != null else _db)
	var eff_ctx: Dictionary = ctx.duplicate(true)
	if not _enemy_instances.is_empty(): eff_ctx["enemy_instances"] = _enemy_instances
	var res: Dictionary = battle.call("apply_outcome_to_party_and_db", eff_db, _party_instances, _wild_instance, eff_ctx)
	if not bool(res.get("ok", false)): return res
	_outcome_committed = true

	var out_tpls: Array[String] = []; var out_tl: Array[Dictionary] = []; var inst_by_uid: Dictionary = {}; var b_by_uid: Dictionary = {}
	var active_p_uid := ""
	var p_act_o: Object = (battle.get("sides")[0] as Object).call("active_battler")
	if p_act_o != null: active_p_uid = str(p_act_o.get("uid"))
	for v in _party_instances:
		if v is Object: inst_by_uid[str((v as Object).get("uid"))] = v
	for v in (battle.get("sides")[0].get("pokemon") as Array):
		if v is Object: b_by_uid[str((v as Object).get("uid"))] = v

	var evo_ctx: Dictionary = ctx.duplicate(true)
	evo_ctx["cache_dir"] = _cache_dir; evo_ctx["zone"] = str(battle.get("place_field_id"))
	evo_ctx["in_distortion_field"] = bool(battle.get("in_distortion_field"))
	evo_ctx["battle_had_rain"] = _battle_had_rain; evo_ctx["party"] = _party_instances; evo_ctx["bag"] = _bag_inventory
	if _custom_species_lookup.is_valid(): evo_ctx["species_lookup"] = _custom_species_lookup
	if _custom_move_lookup.is_valid(): evo_ctx["move_lookup"] = _custom_move_lookup

	var checked_uids: Dictionary = {}
	for er_v in (res.get("exp_results", []) as Array):
		if not (er_v is Dictionary): continue
		var er: Dictionary = er_v; var uid_s: String = str(er.get("uid", ""))
		var inst: Object = inst_by_uid.get(uid_s, null); var lbl: String = _inst_label_template(inst)
		var is_act_u: bool = (uid_s == active_p_uid)
		if int(er.get("exp_gained", 0)) > 0:
			var etpl := BattleTextRef.exp_gained(lbl, int(er["exp_gained"]))
			out_tpls.append(etpl)
			out_tl.append({"ev": {"k": "exp_gain", "uid": uid_s, "is_active": is_act_u, "exp_result": er.duplicate(true)}, "messages": [_resolve_text(etpl)]})
		if int(er.get("levels_gained", 0)) > 0:
			var ltpl := BattleTextRef.level_up(lbl, int(er.get("new_level", 1)))
			out_tpls.append(ltpl)
			out_tl.append({"ev": {"k": "level_up", "uid": uid_s, "is_active": is_act_u, "exp_result": er.duplicate(true)}, "messages": [_resolve_text(ltpl)]})
		for mid_v in (er.get("learned_moves", []) as Array):
			var mtpl := BattleTextRef.move_learned(lbl, int(mid_v))
			out_tpls.append(mtpl); out_tl.append({"ev": {"k": "post_msg"}, "messages": [_resolve_text(mtpl)]})
		for pmid_v in (er.get("pending_moves", []) as Array):
			var pmid: int = int(pmid_v)
			pending_move_learns.append({"uid": uid_s, "dex": int(inst.get("dex")) if inst != null else 0, "move_id": pmid})
			var ptpl := BattleTextRef.move_learn_pending(lbl, pmid)
			out_tpls.append(ptpl); out_tl.append({"ev": {"k": "pending_move_learn", "uid": uid_s, "move_id": pmid}, "messages": [_resolve_text(ptpl)]})
		if int(er.get("levels_gained", 0)) > 0 and inst is PokemonRef and int(inst.get("current_hp")) > 0:
			var evo_r: Dictionary = EvolutionRef.check_level_up_evolution(inst as PokemonRef, evo_ctx)
			if bool(evo_r.get("can_evolve", false)):
				checked_uids[uid_s] = true; var td: int = int(evo_r.get("to_dex", 0))
				pending_evolutions.append({"uid": uid_s, "from_dex": int(inst.get("dex")), "to_dex": td, "trigger": "level-up", "evo_result": evo_r})
				var evtpl := BattleTextRef.evolution_pending(lbl, td)
				out_tpls.append(evtpl); out_tl.append({"ev": {"k": "pending_evolution", "uid": uid_s, "to_dex": td, "trigger": "level-up"}, "messages": [_resolve_text(evtpl)]})

	if str(battle.get("end_reason")) == "caught" or (str(battle.get("end_reason")) == "ko" and int(battle.get("winner")) == 0):
		for inst_v in _party_instances:
			if not (inst_v is PokemonRef): continue
			var inst: PokemonRef = inst_v as PokemonRef; var uid_s: String = str(inst.get("uid"))
			if checked_uids.has(uid_s) or int(inst.get("current_hp")) <= 0: continue
			var bo: Object = b_by_uid.get(uid_s, null)
			var ctrs: Dictionary = {
				"crits_landed_this_battle": int(bo.get("crits_landed_this_battle")) if bo != null else 0,
				"damage_taken_without_fainting": int(bo.get("damage_taken_without_fainting")) if bo != null else 0,
			}
			var be_evo: Dictionary = EvolutionRef.check_battle_end_evolution(inst, ctrs, evo_ctx)
			if bool(be_evo.get("can_evolve", false)):
				var td: int = int(be_evo.get("to_dex", 0))
				pending_evolutions.append({"uid": uid_s, "from_dex": int(inst.get("dex")), "to_dex": td, "trigger": "battle-end", "evo_result": be_evo})
				var bvtpl := BattleTextRef.evolution_pending(_inst_label_template(inst), td)
				out_tpls.append(bvtpl); out_tl.append({"ev": {"k": "pending_evolution", "uid": uid_s, "to_dex": td, "trigger": "battle-end"}, "messages": [_resolve_text(bvtpl)]})

	var out_msgs: Array[String] = []
	for tpl in out_tpls:
		_queue_template(tpl)
		out_msgs.append(_resolve_text(tpl))
	res["messages"] = out_msgs; res["message_templates"] = out_tpls; res["outcome_timeline"] = out_tl
	res["pending_move_learns"] = pending_move_learns.duplicate(true)
	res["pending_evolutions"] = pending_evolutions.duplicate(true)
	_outcome_result = res.duplicate(true)
	return res
