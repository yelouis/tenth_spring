extends Node

# Item 125b (M186 Part B) tests: BattleText 57-kind coverage, F135 ordered event messages,
# F136 fresh OS-seeded dice & deterministic replay, F137 real Input.parse_input_event
# keyboard ownership on BattleScene & StarterPickModal, trapped Run ("Can't escape!"),
# and 220-battle random wild-battle fuzz verification.
# Zero Nintendo names; zero protected real-save access; CI ROM-free safe.

const BattleRandomRef := preload("res://battle/battle_random.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const GrowthRef := preload("res://creatures/growth.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const ConditionsRef := preload("res://battle/conditions.gd")

const BATTLE_TEXT_PATH: String = "res://battle/battle_text.gd"
const ENGINE_PATH: String = "res://battle/battle_engine.gd"
const BATTLE_SCENE_PATH: String = "res://scenes/battle_scene.tscn"
const STARTER_SCENE_PATH: String = "res://scenes/starter_pick_modal.tscn"
const EMPTY_CACHE_DIR: String = "user://test/item125b_empty_cache"

const ALL_57_KINDS: Array[String] = [
	"ability", "activate", "bag", "ball", "boost", "cant", "clearallboost", "clearboost",
	"clearnegativeboost", "clearpositiveboost", "copyboost", "crit", "curestatus", "cureteam",
	"damage", "drag", "end", "endability", "enditem", "fail", "faint", "fieldend", "fieldstart",
	"formechange", "heal", "hitcount", "immune", "invertboost", "item", "mega", "miss", "move",
	"mustrecharge", "ohko", "prepare", "protected", "resisted", "run", "setboost", "sethp",
	"sideend", "sidestart", "slotend", "slotstart", "start", "status", "supereffective",
	"swapboost", "switch", "switch_out", "terrain", "transformed", "typeadd", "typechange",
	"unboost", "weather", "wild_fled",
]

var _sp_ovr: Dictionary = {}


func _synth_sp(dex: int) -> Dictionary:
	var c: Dictionary = _sp_ovr.get(dex, {})
	var b := {
		"hp": int(c.get("hp", 90)), "atk": int(c.get("atk", 70)), "def": int(c.get("def", 80)),
		"spa": int(c.get("spa", 70)), "spd": int(c.get("spd", 80)), "spe": int(c.get("spe", 70)),
	}
	var out := {
		"dex": int(c.get("dex", dex)), "base_stats": b, "types": c.get("types", ["normal"]),
		"abilities": c.get("abilities", [35]), "catch_rate": int(c.get("catch_rate", 190)),
		"weight_hg": int(c.get("weight_hg", 500)), "base_exp": int(c.get("base_exp", 62)),
		"growth_rate_id": GrowthRef.GROWTH_MEDIUM_SLOW, "gender_rate": 4, "base_happiness": 70,
		"ev_yield": {"spa": 1},
	}
	if c.has("mega_forms"):
		out["mega_forms"] = c["mega_forms"]
	return out


func _synth_mv(mid: int) -> Dictionary:
	match mid:
		19: return {"id": 19, "effect_type": "Move", "type": "flying", "damage_class": "physical", "power": 90, "accuracy": 95, "pp": 15, "priority": 0, "target": "normal", "flags": ["charge", "contact", "gravity", "protect"], "meta": {"crit_rate": 0}}
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		39: return {"id": 39, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 30, "priority": 0, "target": "normal", "flags": ["protect"], "boosts": {"def": -1}, "meta": {"crit_rate": 0}}
		45: return {"id": 45, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 40, "priority": 0, "target": "normal", "flags": ["protect", "sound"], "boosts": {"atk": -1}, "meta": {"crit_rate": 0}}
		50: return {"id": 50, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["bypasssub", "protect"], "volatile": "cond_50", "meta": {"crit_rate": 0}}
		52: return {"id": 52, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 40, "accuracy": 100, "pp": 25, "priority": 0, "target": "normal", "flags": ["protect"], "secondaries": [{"chance": 100, "status": 4}], "meta": {"crit_rate": 0}}
		73: return {"id": 73, "effect_type": "Move", "type": "grass", "damage_class": "status", "power": 0, "accuracy": 90, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect"], "volatile_status": "cond_73", "meta": {"crit_rate": 0}}
		95: return {"id": 95, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "status": 2, "meta": {"crit_rate": 0}}
		105: return {"id": 105, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "flags": ["heal"], "heal": [1, 2], "meta": {"crit_rate": 0}}
		109: return {"id": 109, "effect_type": "Move", "type": "ghost", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect"], "volatile_status": "confusion", "meta": {"crit_rate": 0}}
		115: return {"id": 115, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "ally_side", "flags": [], "side_condition": "cond_115", "meta": {"crit_rate": 0}}
		150: return {"id": 150, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}
		164: return {"id": 164, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "flags": [], "volatile_status": "cond_164", "meta": {"crit_rate": 0}}
		182: return {"id": 182, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 4, "target": "self", "flags": [], "volatile_status": "cond_182", "meta": {"crit_rate": 0}}
		191: return {"id": 191, "effect_type": "Move", "type": "ground", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foe_side", "flags": [], "side_condition": "cond_191", "meta": {"crit_rate": 0}}
		240: return {"id": 240, "effect_type": "Move", "type": "water", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "all", "flags": [], "weather": 1, "meta": {"crit_rate": 0}}
		247: return {"id": 247, "effect_type": "Move", "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		259: return {"id": 259, "effect_type": "Move", "type": "dark", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["bypasssub", "protect"], "volatile": "cond_259", "meta": {"crit_rate": 0}}
		269: return {"id": 269, "effect_type": "Move", "type": "dark", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"], "volatile_status": "cond_269", "meta": {"crit_rate": 0}}
		286: return {"id": 286, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "flags": ["bypasssub"], "volatile": "cond_286", "meta": {"crit_rate": 0}}
		356: return {"id": 356, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "all", "flags": ["nonsky"], "pseudo_weather": "cond_356", "meta": {"crit_rate": 0}}
		377: return {"id": 377, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "volatile": "cond_377", "meta": {"crit_rate": 0}}
		675: return {"id": 675, "effect_type": "Move", "type": "dark", "damage_class": "physical", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "secondaries": [{"chance": 100}], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 30, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}


func _make_mon(uid: String, dex: int, lv: int, move_ids: Array[int], opts: Dictionary = {}) -> RefCounted:
	var m: RefCounted = PokemonRef.new()
	m.uid = uid; m.dex = dex; m.level = lv
	var ivs_arr: Array[int] = [31, 31, 31, 31, 31, 31]
	var evs_arr: Array[int] = [0, 0, 0, 0, 0, 0]
	m.ivs = ivs_arr; m.evs = evs_arr
	m.original_nature = int(opts.get("nature", 0)); m.mint_nature = -1
	m.ability_id = int(opts.get("ability_id", 35)); m.ability_slot = 0
	m.gender = 1; m.stamina = int(opts.get("stamina", 100))
	m.friendship = 70; m.held_item_id = int(opts.get("held_item_id", 0))
	m.status = int(opts.get("status", 0))
	m.exp = GrowthRef.exp_for_level(GrowthRef.GROWTH_MEDIUM_SLOW, lv)
	var mvs: Array[Dictionary] = []
	for mid in move_ids:
		var mpp: int = int(_synth_mv(mid).get("pp", 15))
		mvs.append({"move_id": mid, "pp": mpp, "pp_max": mpp})
	m.moves = mvs
	m.recalc_stats(_synth_sp(dex))
	m.current_hp = int(opts.get("current_hp", int(m.stats["hp"])))
	return m


func _push_key(kc: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = kc
	down.physical_keycode = kc
	down.pressed = true
	down.echo = false
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	var up := InputEventKey.new()
	up.keycode = kc
	up.physical_keycode = kc
	up.pressed = false
	up.echo = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()


func _push_click(pos: Vector2) -> void:
	for pf in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pf
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)
		Input.flush_buffered_events()


func _drain_anim(scene: Control, max_frames: int = 800) -> bool:
	var anim: RefCounted = scene.call("get_animator") as RefCounted
	for _i in range(max_frames):
		if not bool(scene.call("is_animating")):
			return true
		scene.call("step_anim_frame")
		if anim != null and bool(anim.call("is_waiting_for_confirm")):
			_push_key(KEY_ENTER)
	return not bool(scene.call("is_animating"))


func _col8_exact(a: Color, b: Color, tol: int = 0) -> bool:
	return absi(a.r8 - b.r8) <= tol and absi(a.g8 - b.g8) <= tol and absi(a.b8 - b.b8) <= tol and absi(a.a8 - b.a8) <= tol


func _has_color_in_rect(img: Image, r: Rect2i, col: Color, tol: int = 0) -> bool:
	var x1 := mini(img.get_width(), r.end.x)
	var y1 := mini(img.get_height(), r.end.y)
	for py in range(maxi(0, r.position.y), y1):
		for px in range(maxi(0, r.position.x), x1):
			if _col8_exact(img.get_pixel(px, py), col, tol):
				return true
	return false


func _has_unresolved_token(txt: String) -> bool:
	return txt.contains("{") or txt.contains("}")


func _collect_buttons(root: Node, out: Array[Button]) -> void:
	for ch in root.get_children():
		if ch is Button:
			out.append(ch as Button)
		_collect_buttons(ch, out)


func _case_battle_text_57_kinds_and_clean_tokens() -> String:
	if not ResourceLoader.exists(BATTLE_TEXT_PATH):
		return "missing %s" % BATTLE_TEXT_PATH
	var src: String = FileAccess.get_file_as_string(BATTLE_TEXT_PATH)
	for forbidden in ["SceneTree", "MapViewer", "PlayerWalker"]:
		if src.contains(forbidden):
			return "headless isolation violation in %s: '%s'" % [BATTLE_TEXT_PATH, forbidden]
	var bt: GDScript = load(BATTLE_TEXT_PATH) as GDScript
	if bt == null:
		return "failed to load %s" % BATTLE_TEXT_PATH
	var known: Array = bt.get("KNOWN_EVENT_KINDS") as Array
	for k in ALL_57_KINDS:
		if not known.has(k):
			return "KNOWN_EVENT_KINDS missing kind '%s'" % k

	var ctx: Dictionary = {"labels": ["{species:607}", "Wild {species:92}"], "is_wild": true, "wild_dex": 92}
	var samples: Dictionary = {
		"ability": {"k": "ability", "side": 0, "ability_id": 22},
		"activate": {"k": "activate", "side": 0, "cond": "cond_164", "damage": true},
		"bag": {"k": "bag", "side": 0, "item_id": 17, "target_slot": 0},
		"ball": {"k": "ball", "side": 0, "item_id": 4, "caught": false, "is_crit": true, "shakes": 2, "ball_fetched": true},
		"boost": {"k": "boost", "side": 0, "stat": "atk", "amount": 2},
		"cant": {"k": "cant", "side": 1, "reason": "status:2"},
		"clearallboost": {"k": "clearallboost", "from": "move:114"},
		"clearboost": {"k": "clearboost", "side": 1, "from": "move:499"},
		"clearnegativeboost": {"k": "clearnegativeboost", "side": 0, "from": "item:191"},
		"clearpositiveboost": {"k": "clearpositiveboost", "side": 1, "from": "move:712"},
		"copyboost": {"k": "copyboost", "side": 0, "target_side": 1, "from": "move:244"},
		"crit": {"k": "crit", "side": 1},
		"curestatus": {"k": "curestatus", "side": 0, "status": 2, "from": "wake"},
		"cureteam": {"k": "cureteam", "side": 0, "from": "move:215"},
		"damage": {"k": "damage", "side": 0, "amount": 10, "hp": 20, "max_hp": 30, "from": "status:4"},
		"drag": {"k": "drag", "side": 0, "dex": 708},
		"end": {"k": "end", "side": 0, "cond": "confusion"},
		"endability": {"k": "endability", "side": 1, "ability_id": 256},
		"enditem": {"k": "enditem", "side": 0, "item_id": 158, "cause": "eat"},
		"fail": {"k": "fail", "side": 0},
		"faint": {"k": "faint", "side": 1},
		"fieldend": {"k": "fieldend", "cond": "cond_433"},
		"fieldstart": {"k": "fieldstart", "cond": "cond_433"},
		"formechange": {"k": "formechange", "side": 0, "pokemon_id": 10026, "form": "blade"},
		"heal": {"k": "heal", "side": 0, "amount": 12, "hp": 30, "max_hp": 30, "from": "drain"},
		"hitcount": {"k": "hitcount", "side": 1, "hits": 3},
		"immune": {"k": "immune", "side": 1, "from": "ability:26"},
		"invertboost": {"k": "invertboost", "side": 1, "from": "move:576"},
		"item": {"k": "item", "side": 1, "item_id": 211, "from": "ability:119"},
		"mega": {"k": "mega", "side": 0, "pokemon_id": 10038, "item_id": 695},
		"miss": {"k": "miss", "side": 0, "target_side": 1},
		"move": {"k": "move", "side": 0, "move_id": 247, "target_side": 1},
		"mustrecharge": {"k": "mustrecharge", "side": 0},
		"ohko": {"k": "ohko", "side": 1},
		"prepare": {"k": "prepare", "side": 0, "move_id": 19},
		"protected": {"k": "protected", "side": 1, "from": "cond_182"},
		"resisted": {"k": "resisted", "side": 1},
		"run": {"k": "run", "side": 0, "escaped": false, "reason": "failed"},
		"setboost": {"k": "setboost", "side": 0, "stat": "atk", "stage": 6, "from": "move:187"},
		"sethp": {"k": "sethp", "side": 0, "hp": 25, "max_hp": 40, "from": "move:220"},
		"sideend": {"k": "sideend", "side": 0, "cond": "cond_115"},
		"sidestart": {"k": "sidestart", "side": 0, "cond": "cond_115"},
		"slotend": {"k": "slotend", "side": 0, "slot": 0, "cond": "cond_273"},
		"slotstart": {"k": "slotstart", "side": 0, "slot": 0, "cond": "cond_273"},
		"start": {"k": "start", "side": 1, "cond": "confusion"},
		"status": {"k": "status", "side": 1, "status": 2},
		"supereffective": {"k": "supereffective", "side": 1},
		"swapboost": {"k": "swapboost", "side": 0, "target_side": 1, "stats": ["atk"], "from": "move:391"},
		"switch": {"k": "switch", "side": 0, "dex": 708},
		"switch_out": {"k": "switch_out", "side": 0, "dex": 607},
		"terrain": {"k": "terrain", "terrain_id": 1, "phase": "start"},
		"transformed": {"k": "transformed", "side": 0, "target_side": 1, "pokemon_id": 92},
		"typeadd": {"k": "typeadd", "side": 1, "type": "ghost"},
		"typechange": {"k": "typechange", "side": 0, "types": ["water"]},
		"unboost": {"k": "unboost", "side": 1, "stat": "atk", "amount": 1},
		"weather": {"k": "weather", "weather_id": 1, "phase": "start"},
		"wild_fled": {"k": "wild_fled", "side": 1, "from": "move:100"},
	}
	for k in ALL_57_KINDS:
		var lines: Array = bt.call("format_event", samples[k], ctx) as Array
		if lines.is_empty():
			return "missing battle_text template for event kind '%s'" % k
		for lv in lines:
			var resolved: String = TextTokensRef.resolve(str(lv), EMPTY_CACHE_DIR).strip_edges()
			if resolved.is_empty() or _has_unresolved_token(resolved):
				return "unresolved/empty text for kind '%s': raw='%s' resolved='%s'" % [k, str(lv), resolved]

	# Key variant assertions (boost amounts, weather phases, terrain phases, weariness, heal sources, silent).
	for amt_case in [[0, "won't go any higher"], [1, "rose!"], [2, "rose sharply!"], [3, "rose drastically!"]]:
		var bl: Array = bt.call("format_event", {"k": "boost", "side": 0, "stat": "atk", "amount": int(amt_case[0])}, ctx) as Array
		if bl.is_empty() or not str(bl[0]).contains(str(amt_case[1])):
			return "boost amount %d mismatch: %s" % [int(amt_case[0]), str(bl)]
	for u_case in [[0, "won't go any lower"], [1, "fell!"], [2, "fell harshly!"], [3, "fell severely!"]]:
		var ul: Array = bt.call("format_event", {"k": "unboost", "side": 1, "stat": "atk", "amount": int(u_case[0])}, ctx) as Array
		if ul.is_empty() or not str(ul[0]).contains(str(u_case[1])):
			return "unboost amount %d mismatch: %s" % [int(u_case[0]), str(ul)]
	var wl: Array = bt.call("format_event", {"k": "unboost", "side": 0, "stat": "spe", "amount": 1, "from": "weariness"}, ctx) as Array
	if wl.is_empty() or not str(wl[0]).to_lower().contains("weary"):
		return "weariness unboost mismatch: %s" % str(wl)
	for wid in [1, 2, 3, 4, 5]:
		for ph in ["start", "upkeep", "end"]:
			var wres: Array = bt.call("format_event", {"k": "weather", "weather_id": wid, "phase": ph}, ctx) as Array
			if wres.is_empty():
				return "missing weather template id=%d phase=%s" % [wid, ph]
	for tid in [1, 2, 3, 4]:
		for ph in ["start", "end"]:
			var tres: Array = bt.call("format_event", {"k": "terrain", "terrain_id": tid, "phase": ph}, ctx) as Array
			if tres.is_empty():
				return "missing terrain template id=%d phase=%s" % [tid, ph]
	var sil: Array = bt.call("format_event", {"k": "heal", "side": 0, "amount": 10, "from": "ability:144", "silent": true}, ctx) as Array
	if not sil.is_empty():
		return "silent heal should produce 0 lines, got %s" % str(sil)
	var coal: Array = bt.call("format_events", [
		{"k": "sethp", "side": 1, "hp": 25, "max_hp": 40, "from": "move:220"},
		{"k": "sethp", "side": 0, "hp": 25, "max_hp": 40, "from": "move:220"},
	], ctx) as Array
	if coal.size() != 1:
		return "expected adjacent move:220 sethp pair to coalesce into 1 line, got %s" % str(coal)
	return ""


func _case_f135_ordered_battle_messages_from_events() -> String:
	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	_sp_ovr = {
		607: {"hp": 120, "atk": 60, "def": 90, "spa": 60, "spd": 90, "spe": 120, "types": ["normal"], "abilities": [35]},
		92: {"hp": 150, "atk": 50, "def": 90, "spa": 50, "spd": 90, "spe": 40, "types": ["normal"], "abilities": [22]},
	}
	var pol := BattleRandomRef.create_policy({
		"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100,
		"speed_tie": 0, "secondary": 0, "sleep_turns": 3, "confusion_turns": 3, "confusion_self_hit": "never",
	})
	var p0: RefCounted = _make_mon("f135_p", 607, 20, [95, 45, 240, 109], {"stamina": 20})
	var w0: RefCounted = _make_mon("f135_w", 92, 20, [33], {"ability_id": 22})
	var eng: RefCounted = eng_script.new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	var sr: Dictionary = eng.call("start_wild_battle", [p0], w0, {"field_effects_enabled": 0}, {"seed": 12501, "weariness_enabled": true}) as Dictionary
	if not bool(sr.get("ok", false)):
		return "start_wild_battle failed: %s" % str(sr)

	# Switch-in intro must include ability #22, Attack drop, and weariness Speed drop.
	var intro_tpls: Array = (eng.call("get_ui_snapshot") as Dictionary).get("pending_message_templates", []) as Array
	var intro_joined: String = " || ".join(intro_tpls)
	if not intro_joined.contains("{ability:22}") or not intro_joined.contains("Attack fell!") or not intro_joined.to_lower().contains("weary"):
		return "missing battle-start ability/stat/weariness intro lines: %s" % str(intro_tpls)

	# F135 core ordering: fast sleep move inflicts sleep BEFORE slow foe fails to move ("is fast asleep.").
	var t1: Dictionary = eng.call("submit_player_choice", "move 1") as Dictionary
	if not t1.has("events"):
		return "submit_player_choice result missing 'events' array"
	var tpls1: Array = t1.get("message_templates", []) as Array
	var idx_fell: int = -1
	var idx_fast: int = -1
	for i in range(tpls1.size()):
		var s: String = str(tpls1[i])
		if s.contains("fell asleep!"): idx_fell = i
		elif s.contains("is fast asleep."): idx_fast = i
	if idx_fell < 0 or idx_fast < 0 or idx_fell >= idx_fast:
		return "F135 sleep order violated (fell=%d fast=%d): %s" % [idx_fell, idx_fast, str(tpls1)]

	# Turn 2: move #45 (stat drop message) while foe sleeps.
	var t2: Dictionary = eng.call("submit_player_choice", "move 2") as Dictionary
	if not (" || ".join(t2.get("message_templates", []))).contains("Attack fell!"):
		return "Turn 2 missing stat drop message: %s" % str(t2.get("message_templates", []))

	# Turn 3: move #240 (weather start).
	var t3: Dictionary = eng.call("submit_player_choice", "move 3") as Dictionary
	if not (" || ".join(t3.get("message_templates", []))).contains("It started to rain!"):
		return "Turn 3 missing rain start message: %s" % str(t3.get("message_templates", []))

	# Turn 4: move #109 (confusion start) + rain upkeep!
	var t4: Dictionary = eng.call("submit_player_choice", "move 4") as Dictionary
	var j4: String = " || ".join(t4.get("message_templates", []))
	if not j4.contains("became confused!") or not j4.contains("Rain continues to fall."):
		return "Turn 4 missing confusion/rain-upkeep message: %s" % str(t4.get("message_templates", []))

	# Second mini-battle: burn + burn residual damage, #164, #115, #191, #105 heal.
	var p1: RefCounted = _make_mon("f135_p2", 607, 25, [52, 164, 115, 191])
	var w1: RefCounted = _make_mon("f135_w2", 92, 20, [150])
	var eng2: RefCounted = eng_script.new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	eng2.call("start_wild_battle", [p1], w1, {"field_effects_enabled": 0}, {"seed": 12502, "weariness_enabled": false})
	var b1: String = " || ".join((eng2.call("submit_player_choice", "move 1") as Dictionary).get("message_templates", []))
	if not b1.contains("was burned!") or not b1.contains("hurt by its burn!"):
		return "missing burn inflict/residual messages: %s" % b1
	var b2: String = " || ".join((eng2.call("submit_player_choice", "move 2") as Dictionary).get("message_templates", []))
	if not b2.contains("substitute"):
		return "missing substitute message: %s" % b2
	var b3: String = " || ".join((eng2.call("submit_player_choice", "move 3") as Dictionary).get("message_templates", []))
	if not b3.contains("{move:115}"):
		return "missing screen message: %s" % b3
	var b4: String = " || ".join((eng2.call("submit_player_choice", "move 4") as Dictionary).get("message_templates", []))
	if not b4.contains("{move:191}"):
		return "missing hazard message: %s" % b4

	var p2: RefCounted = _make_mon("f135_p3", 607, 25, [105], {"current_hp": 30})
	var w2: RefCounted = _make_mon("f135_w3", 92, 20, [150])
	var eng3: RefCounted = eng_script.new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	eng3.call("start_wild_battle", [p2], w2, {"field_effects_enabled": 0}, {"seed": 12503, "weariness_enabled": false})
	var h_msgs: Array = (eng3.call("submit_player_choice", "move 1") as Dictionary).get("messages", []) as Array
	var h_join: String = " || ".join(h_msgs)
	if not h_join.contains("regained health"):
		return "missing heal message: %s" % str(h_msgs)
	if _has_unresolved_token(h_join):
		return "unresolved token in heal messages: %s" % h_join
	return ""


func _case_f136_fresh_dice_and_deterministic_replay() -> String:
	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	_sp_ovr = {
		607: {"hp": 110, "atk": 70, "def": 70, "spa": 70, "spd": 70, "spe": 70, "types": ["normal"]},
		92: {"hp": 110, "atk": 70, "def": 70, "spa": 70, "spd": 70, "spe": 70, "types": ["normal"]},
	}
	var seen_seeds: Dictionary = {}
	var first_seed: int = -1
	for i in range(6):
		var eng: RefCounted = eng_script.new(null, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		var p: RefCounted = _make_mon("f136_p_%d" % i, 607, 15, [33, 45, 39])
		var w: RefCounted = _make_mon("f136_w_%d" % i, 92, 15, [33, 45, 39])
		var opts: Dictionary = {"seed": null} if i == 5 else {}
		var sr: Dictionary = eng.call("start_wild_battle", [p], w, {"field_effects_enabled": 0}, opts) as Dictionary
		if not bool(sr.get("ok", false)) or not sr.has("seed"):
			return "F136 start_wild_battle missing returned 'seed': %s" % str(sr)
		var sv: int = int(sr["seed"])
		if i == 0:
			first_seed = sv
		seen_seeds[sv] = true
	if seen_seeds.size() < 2:
		return "F136 unseeded battles reused identical seed across 6 calls: %s" % str(seen_seeds.keys())

	# Same BattleEngine instance called twice without seed must also roll fresh seeds.
	var reused: RefCounted = eng_script.new(null, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	var rs_set: Dictionary = {}
	for j in range(4):
		var rr: Dictionary = reused.call("start_wild_battle", [_make_mon("rp_%d" % j, 607, 15, [33])], _make_mon("rw_%d" % j, 92, 15, [33]), {"field_effects_enabled": 0}, {}) as Dictionary
		rs_set[int(rr.get("seed", -1))] = true
	if rs_set.size() < 2:
		return "F136 reused BattleEngine did not draw fresh unseeded seeds: %s" % str(rs_set.keys())

	# Deterministic replay when the drawn seed is passed back in opts["seed"].
	var logs: Array = []
	for rep in range(2):
		var er: RefCounted = eng_script.new(null, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		var pr: RefCounted = _make_mon("rep_p", 607, 15, [33, 45, 39])
		var wr: RefCounted = _make_mon("rep_w", 92, 15, [33, 45, 39])
		var sres: Dictionary = er.call("start_wild_battle", [pr], wr, {"field_effects_enabled": 0}, {"seed": first_seed}) as Dictionary
		if int(sres.get("seed", -1)) != first_seed:
			return "F136 explicit seed not echoed back: got=%s exp=%d" % [str(sres.get("seed")), first_seed]
		var rec: Array = []
		for _t in range(4):
			if bool(er.call("is_ended")): break
			var tr: Dictionary = er.call("submit_player_choice", "move 1") as Dictionary
			var snap: Dictionary = tr.get("snapshot", {}) as Dictionary
			rec.append([
				str(tr.get("opponent_choice", "")),
				int((snap.get("player", {}) as Dictionary).get("hp", -1)),
				int((snap.get("enemy", {}) as Dictionary).get("hp", -1)),
				str(tr.get("messages", [])),
			])
		logs.append(str(rec))
	if logs[0] != logs[1]:
		return "F136 deterministic replay diverged for seed %d:\nA=%s\nB=%s" % [first_seed, str(logs[0]), str(logs[1])]
	return ""


func _case_f137_battle_scene_real_input_events_and_trapped_run() -> String:
	var packed: PackedScene = load(BATTLE_SCENE_PATH) as PackedScene
	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	_sp_ovr = {
		94: {"hp": 120, "atk": 65, "def": 80, "spa": 110, "spd": 80, "spe": 90, "types": ["normal"], "mega_forms": [{"pokemon_id": 10038, "form": "mega", "base_stats": {"hp": 120, "atk": 65, "def": 90, "spa": 140, "spd": 95, "spe": 120}, "types": ["normal"], "ability_id": 35, "weight_hg": 405}]},
		10038: {"dex": 94, "hp": 120, "atk": 65, "def": 90, "spa": 140, "spd": 95, "spe": 120, "types": ["normal"]},
		607: {"hp": 90, "atk": 50, "def": 60, "spa": 60, "spd": 60, "spe": 50, "types": ["normal"]},
		92: {"hp": 120, "atk": 50, "def": 80, "spa": 50, "spd": 80, "spe": 40, "types": ["normal"]},
	}
	var scene: Control = packed.instantiate() as Control
	add_child(scene)
	var eng: RefCounted = eng_script.new(null, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	var p0: RefCounted = _make_mon("in_p0", 94, 36, [33, 45], {"held_item_id": 695})
	var p1: RefCounted = _make_mon("in_p1", 607, 10, [33])
	var w0: RefCounted = _make_mon("in_w0", 92, 10, [150])
	eng.call("start_wild_battle", [p0, p1], w0, {"difficulty": "standard", "has_keystone": 1, "field_effects_enabled": 0}, {"seed": 13701, "bag_items": {4: 5}, "read_only_preview": true})
	scene.call("start_with_engine", eng, null, true, true)

	# Advance 2-page intro using real Enter then Space; verify no key leak into FightMenu.
	var st0: Dictionary = scene.call("get_submenus_state") as Dictionary
	if not bool(st0.get("dialogue_open", false)):
		scene.free(); return "expected intro dialogue open"
	_push_key(KEY_ENTER)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("dialogue_open", false)):
		scene.free(); return "first Enter should advance to page 2, not close 2-page intro"
	_push_key(KEY_SPACE)
	var st_main: Dictionary = scene.call("get_submenus_state") as Dictionary
	if bool(st_main.get("dialogue_open", true)) or not bool(st_main.get("main_visible", false)):
		scene.free(); return "second key should close intro to MainMenu without leak: %s" % str(st_main)

	# Verify F137 real-key navigation: Right -> Enter MUST open Bag (and highlight BagButton).
	_push_key(KEY_RIGHT)
	var st_after_r: Dictionary = scene.call("get_submenus_state") as Dictionary
	var bag_btn := scene.find_child("BagButton", true, false) as Button
	if str(st_after_r.get("focus_button_name", "")) != "BagButton":
		scene.free(); return "F137 after Right expected BagButton highlighted, got state=%s" % str(st_after_r)
	_push_key(KEY_ENTER)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("bag_visible", false)):
		scene.free(); return "F137 Right then Enter failed to open Bag: %s" % str(scene.call("get_submenus_state"))

	# Esc returns to MainMenu.
	_push_key(KEY_ESCAPE)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)):
		scene.free(); return "F137 Esc from Bag failed to return to MainMenu"

	# Down -> Enter opens Party.
	_push_key(KEY_DOWN)
	_push_key(KEY_ENTER)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("party_visible", false)):
		scene.free(); return "F137 Down then Enter failed to open Party: %s" % str(scene.call("get_submenus_state"))

	# X returns to MainMenu.
	_push_key(KEY_X)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)):
		scene.free(); return "F137 X from Party failed to return to MainMenu"

	# Z opens highlighted Fight (index 0); M toggles Mega; KP_Enter activates Back; Space opens Fight.
	_push_key(KEY_Z)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("fight_visible", false)):
		scene.free(); return "F137 Z on Fight failed to open FightMenu"
	_push_key(KEY_M)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("mega_armed", false)):
		scene.free(); return "F137 M failed to arm Mega"
	_push_key(KEY_ESCAPE)
	_push_key(KEY_RIGHT)
	_push_key(KEY_KP_ENTER)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("bag_visible", false)):
		scene.free(); return "F137 KP_Enter failed to open Bag"
	_push_key(KEY_ESCAPE)

	# Verify EVERY button has FOCUS_NONE and viewport has zero focus owner.
	var all_btns: Array[Button] = []
	_collect_buttons(scene, all_btns)
	for b in all_btns:
		if b.focus_mode != Control.FOCUS_NONE:
			scene.free(); return "F137 button '%s' has focus_mode=%d != FOCUS_NONE" % [b.name, b.focus_mode]
	if bag_btn != null and scene.get_viewport().gui_get_focus_owner() != null:
		scene.free(); return "F137 unexpected GUI focus owner: %s" % str(scene.get_viewport().gui_get_focus_owner().name)

	# Run while trapped: shows "Can't escape!" and stays on MainMenu without advancing turn.
	var bstate: Object = eng.get("battle") as Object
	var act0: Object = (bstate.get("sides")[0] as Object).call("active_battler") as Object
	act0.set("trapped", true)
	var turn_before: int = int(bstate.get("turn"))
	_push_key(KEY_RIGHT)
	_push_key(KEY_DOWN)
	_push_key(KEY_ENTER)
	var dlg := scene.get_node("BattleDialogueBox") as Control
	if not bool(dlg.call("is_open")) or str(dlg.call("current_text")) != "Can't escape!":
		scene.free(); return "trapped Run did not show 'Can't escape!': open=%s text='%s'" % [str(dlg.call("is_open")), str(dlg.call("current_text"))]
	if int(bstate.get("turn")) != turn_before:
		scene.free(); return "trapped Run should not advance turn (%d -> %d)" % [turn_before, int(bstate.get("turn"))]
	_push_key(KEY_ENTER)
	var st_post_trap: Dictionary = scene.call("get_submenus_state") as Dictionary
	if bool(st_post_trap.get("dialogue_open", true)) or not bool(st_post_trap.get("main_visible", false)):
		scene.free(); return "dismissing 'Can't escape!' did not return to MainMenu: %s" % str(st_post_trap)

	# Also verify Run while locked-move shows "Can't escape!" and stays on MainMenu.
	act0.set("trapped", false)
	(act0.get("volatiles") as Dictionary)["must_recharge"] = {"id": "must_recharge", "duration": 2}
	_push_key(KEY_RIGHT)
	_push_key(KEY_DOWN)
	_push_key(KEY_SPACE)
	if not bool(dlg.call("is_open")) or str(dlg.call("current_text")) != "Can't escape!":
		scene.free(); return "locked Run did not show 'Can't escape!': open=%s text='%s'" % [str(dlg.call("is_open")), str(dlg.call("current_text"))]
	_push_key(KEY_Z)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)):
		scene.free(); return "dismissing locked 'Can't escape!' did not return to MainMenu"

	scene.free()
	return ""


func _case_f137_starter_pick_real_input_events() -> String:
	var packed: PackedScene = load(STARTER_SCENE_PATH) as PackedScene
	var modal: Control = packed.instantiate() as Control
	add_child(modal)
	modal.call("open_for_db", null, true, EMPTY_CACHE_DIR, true)

	var picked: Array[int] = []
	modal.connect("starter_picked", func(dex: int, _pkmn: RefCounted): picked.append(dex))

	# Push real Right, Right, Enter via Input.parse_input_event: MUST open Yes/No confirm for #856 WITHOUT picking yet!
	_push_key(KEY_RIGHT)
	_push_key(KEY_RIGHT)
	var sel_dex: int = int(modal.call("get_selected_dex"))
	if sel_dex != 856:
		modal.free(); return "F137 starter Right, Right expected selected dex #856, got #%d" % sel_dex
	_push_key(KEY_ENTER)
	if not bool(modal.call("is_confirm_open")) or not picked.is_empty():
		modal.free(); return "F137 starter Right, Right, Enter must open confirm before saving, picked=%s" % str(picked)
	# Esc cancels confirm cleanly without picking; Down + Enter (NO) cancels cleanly without picking.
	_push_key(KEY_ESCAPE)
	if bool(modal.call("is_confirm_open")) or not picked.is_empty():
		modal.free(); return "F137 starter Esc did not cancel confirm without picking"
	_push_key(KEY_ENTER)
	_push_key(KEY_DOWN)
	_push_key(KEY_ENTER)
	if bool(modal.call("is_confirm_open")) or not picked.is_empty():
		modal.free(); return "F137 starter NO did not cancel confirm without picking"
	# Enter (opens confirm defaulting to YES) + Enter (confirms YES) picks #856!
	_push_key(KEY_ENTER)
	_push_key(KEY_ENTER)
	if picked.is_empty() or picked[0] != 856:
		modal.free(); return "F137 starter Right, Right, Enter, Enter expected picked #856, got %s" % str(picked)

	# Verify Left + Space + Space picks #607, Left + Z + Z picks #328.
	_push_key(KEY_LEFT)
	_push_key(KEY_SPACE)
	_push_key(KEY_SPACE)
	if picked.size() < 2 or picked[1] != 607:
		modal.free(); return "F137 starter Left + Space + Space expected #607, got %s" % str(picked)
	_push_key(KEY_LEFT)
	_push_key(KEY_Z)
	_push_key(KEY_Z)
	if picked.size() < 3 or picked[2] != 328:
		modal.free(); return "F137 starter Left + Z + Z expected #328, got %s" % str(picked)

	var btns: Array[Button] = []
	_collect_buttons(modal, btns)
	for b in btns:
		if b.focus_mode != Control.FOCUS_NONE:
			modal.free(); return "F137 starter button '%s' focus_mode=%d != FOCUS_NONE" % [b.name, b.focus_mode]
	if modal.get_viewport().gui_get_focus_owner() != null:
		modal.free(); return "F137 starter unexpected GUI focus owner: %s" % str(modal.get_viewport().gui_get_focus_owner().name)
	modal.free()
	return ""


func _case_fuzz_220_random_wild_battles() -> String:
	if not ResourceLoader.exists(BATTLE_TEXT_PATH):
		return "missing %s" % BATTLE_TEXT_PATH
	var bt: GDScript = load(BATTLE_TEXT_PATH) as GDScript
	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	var known: Dictionary = {}
	for k in (bt.get("KNOWN_EVENT_KINDS") as Array):
		known[str(k)] = true

	var shared_ec: RefCounted = EventCoreRef.new()
	ConditionsRef.register_all(shared_ec)
	var has_pack: bool = FileAccess.file_exists(AssetDBRef.DEFAULT_CACHE_DIR.path_join("data/species.json"))
	var cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR if has_pack else EMPTY_CACHE_DIR
	var sp_cb: Callable = Callable() if has_pack else Callable(self, "_synth_sp")
	var mv_cb: Callable = Callable() if has_pack else Callable(self, "_synth_mv")

	var gen := RandomNumberGenerator.new()
	gen.seed = 20261255
	var synth_pool: Array[int] = [33, 39, 45, 52, 73, 95, 105, 109, 115, 164, 182, 191, 240, 247, 269]
	var dex_pool: Array[int] = [607, 708, 592, 92, 94, 25, 1, 4, 7, 133, 212, 248, 282, 376, 445, 479, 530, 681, 778, 887]
	var seeds_seen: Dictionary = {}
	var total_events: int = 0
	var total_msgs: int = 0
	var replay_samples: Array[Dictionary] = []

	for b_idx in range(220):
		var p_dex: int = dex_pool[gen.randi_range(0, dex_pool.size() - 1)]
		var w_dex: int = dex_pool[gen.randi_range(0, dex_pool.size() - 1)]
		var p_lv: int = gen.randi_range(10, 45)
		var w_lv: int = gen.randi_range(10, 45)
		var p_mon: RefCounted = null
		var w_mon: RefCounted = null
		var p_moves_ids: Array[int] = []
		var w_moves_ids: Array[int] = []
		var mon_seed: int = int(gen.randi())
		var mgen := RandomNumberGenerator.new(); mgen.seed = mon_seed
		if has_pack:
			p_mon = PokemonRef.generate_wild(p_dex, p_lv, mgen, {"cache_dir": cache_dir, "stamina": gen.randi_range(20, 100)})
			w_mon = PokemonRef.generate_wild(w_dex, w_lv, mgen, {"cache_dir": cache_dir})
			if (p_mon.get("moves") as Array).is_empty(): p_mon.set("moves", [{"move_id": 33, "pp": 35, "pp_max": 35}])
			if (w_mon.get("moves") as Array).is_empty(): w_mon.set("moves", [{"move_id": 33, "pp": 35, "pp_max": 35}])
		else:
			for _m in range(4):
				p_moves_ids.append(synth_pool[mgen.randi_range(0, synth_pool.size() - 1)])
				w_moves_ids.append(synth_pool[mgen.randi_range(0, synth_pool.size() - 1)])
			p_mon = _make_mon("fz_p_%d" % b_idx, p_dex, p_lv, p_moves_ids, {"stamina": gen.randi_range(20, 100)})
			w_mon = _make_mon("fz_w_%d" % b_idx, w_dex, w_lv, w_moves_ids)
		var eng: RefCounted = eng_script.new(null, cache_dir, sp_cb, mv_cb, shared_ec)
		var sr: Dictionary = eng.call("start_wild_battle", [p_mon], w_mon, {"field_effects_enabled": 1}, {"zone": "cemetery", "read_only_preview": true}) as Dictionary
		if not bool(sr.get("ok", false)) or not sr.has("seed"):
			return "fuzz battle %d start failed: %s" % [b_idx, str(sr)]
		var b_seed: int = int(sr["seed"])
		seeds_seen[b_seed] = true
		var intro_msgs: Array = (eng.call("get_ui_snapshot") as Dictionary).get("pending_messages", []) as Array
		if intro_msgs.is_empty():
			return "fuzz battle %d produced empty intro messages" % b_idx
		for im in intro_msgs:
			if _has_unresolved_token(str(im)):
				return "fuzz battle %d unresolved intro token: '%s'" % [b_idx, str(im)]
		total_msgs += intro_msgs.size()

		var turn_sig: Array[String] = []
		var chosen_moves: Array[String] = []
		for _t in range(6):
			if bool(eng.call("is_ended")): break
			var m_view: Array = (eng.call("get_ui_snapshot") as Dictionary).get("moves", []) as Array
			var usable_ch: Array[String] = []
			for mv in m_view:
				if mv is Dictionary and bool((mv as Dictionary).get("usable", false)):
					usable_ch.append(str((mv as Dictionary).get("choice", "move 1")))
			var ch: String = usable_ch[gen.randi_range(0, usable_ch.size() - 1)] if not usable_ch.is_empty() else "move 1"
			chosen_moves.append(ch)
			var tr: Dictionary = eng.call("submit_player_choice", ch) as Dictionary
			if not bool(tr.get("ok", false)):
				return "fuzz battle %d choice '%s' failed: %s" % [b_idx, ch, str(tr)]
			var evs: Array = tr.get("events", []) as Array
			var msgs: Array = tr.get("messages", []) as Array
			total_events += evs.size()
			total_msgs += msgs.size()
			var expected_non_quiet: int = 0
			for ev_v in evs:
				if not (ev_v is Dictionary): continue
				var ev: Dictionary = ev_v
				var ek: String = str(ev.get("k", ""))
				if not known.has(ek):
					return "fuzz battle %d unknown event kind '%s': %s" % [b_idx, ek, str(ev)]
				if not bool(bt.call("is_quiet_event", ev)):
					expected_non_quiet += 1
			if expected_non_quiet > 0 and msgs.is_empty():
				return "fuzz battle %d had %d non-quiet events but 0 messages" % [b_idx, expected_non_quiet]
			for msg_v in msgs:
				var ms: String = str(msg_v)
				if ms.strip_edges().is_empty() or _has_unresolved_token(ms):
					return "fuzz battle %d bad message: '%s'" % [b_idx, ms]
			turn_sig.append(str(msgs))
		if b_idx < 5:
			replay_samples.append({"seed": b_seed, "mon_seed": mon_seed, "p_dex": p_dex, "w_dex": w_dex, "p_lv": p_lv, "w_lv": w_lv, "p_m": p_moves_ids, "w_m": w_moves_ids, "stam": int(p_mon.get("stamina")), "choices": chosen_moves, "sig": str(turn_sig)})

	if seeds_seen.size() < 200:
		return "fuzz expected >=200 distinct OS seeds out of 220 battles, got %d" % seeds_seen.size()
	for rs in replay_samples:
		var rp: RefCounted = null
		var rw: RefCounted = null
		if has_pack:
			var rmgen := RandomNumberGenerator.new(); rmgen.seed = int(rs["mon_seed"])
			rp = PokemonRef.generate_wild(int(rs["p_dex"]), int(rs["p_lv"]), rmgen, {"cache_dir": cache_dir, "stamina": int(rs["stam"])})
			rw = PokemonRef.generate_wild(int(rs["w_dex"]), int(rs["w_lv"]), rmgen, {"cache_dir": cache_dir})
			if (rp.get("moves") as Array).is_empty(): rp.set("moves", [{"move_id": 33, "pp": 35, "pp_max": 35}])
			if (rw.get("moves") as Array).is_empty(): rw.set("moves", [{"move_id": 33, "pp": 35, "pp_max": 35}])
		else:
			rp = _make_mon("r_p", int(rs["p_dex"]), int(rs["p_lv"]), rs["p_m"] as Array[int], {"stamina": int(rs["stam"])})
			rw = _make_mon("r_w", int(rs["w_dex"]), int(rs["w_lv"]), rs["w_m"] as Array[int])
		var reng: RefCounted = eng_script.new(null, cache_dir, sp_cb, mv_cb, shared_ec)
		reng.call("start_wild_battle", [rp], rw, {"field_effects_enabled": 1}, {"zone": "cemetery", "seed": int(rs["seed"]), "read_only_preview": true})
		var rsig: Array[String] = []
		for ch in (rs["choices"] as Array):
			var rtr: Dictionary = reng.call("submit_player_choice", str(ch)) as Dictionary
			rsig.append(str(rtr.get("messages", [])))
		if str(rsig) != str(rs["sig"]):
			return "fuzz replay mismatch for seed %d" % int(rs["seed"])
	print("INFO battle_messages_and_input_test: fuzz=220 pack=%s distinct_seeds=%d events=%d msgs=%d" % [str(has_pack), seeds_seen.size(), total_events, total_msgs])
	return ""


func _case_f142_catch_no_shake_text_and_four_break_free_lines() -> String:
	if not ResourceLoader.exists(BATTLE_TEXT_PATH):
		return "missing %s" % BATTLE_TEXT_PATH
	var bt: GDScript = load(BATTLE_TEXT_PATH) as GDScript
	var ctx: Dictionary = {"labels": ["{species:607}", "Wild {species:92}"], "is_wild": true, "wild_dex": 92}
	var seen_bf: Dictionary = {}
	var lines_by_shake: Array[String] = []
	for sh in [0, 1, 2, 3]:
		var lines: Array = bt.call("format_event", {"k": "ball", "side": 0, "item_id": 4, "caught": false, "shakes": sh}, ctx) as Array
		for lv in lines:
			if str(lv).contains("The ball shook"):
				return "F142(3): forbidden per-shake line emitted for shakes=%d: %s" % [sh, str(lines)]
		if lines.size() != 2:
			return "F142(3): expected exactly 2 lines (throw + break-free) for shakes=%d, got %s" % [sh, str(lines)]
		var bf_raw := str(lines[1]).strip_edges()
		var bf_res := TextTokensRef.resolve(bf_raw, EMPTY_CACHE_DIR).strip_edges()
		if bf_res.is_empty() or _has_unresolved_token(bf_res):
			return "F142(3): empty/unresolved break-free line for shakes=%d: '%s'" % [sh, bf_raw]
		seen_bf[bf_raw] = true
		lines_by_shake.append(bf_raw)
	if seen_bf.size() != 4:
		return "F142(3): expected 4 distinct break-free lines for shakes 0..3, got %d: %s" % [seen_bf.size(), str(lines_by_shake)]
	# Out-of-range shakes clamp cleanly to [0, 3].
	var lo: Array = bt.call("format_event", {"k": "ball", "side": 0, "item_id": 4, "caught": false, "shakes": -1}, ctx) as Array
	var hi: Array = bt.call("format_event", {"k": "ball", "side": 0, "item_id": 4, "caught": false, "shakes": 9}, ctx) as Array
	if lo.size() != 2 or str(lo[1]) != lines_by_shake[0] or hi.size() != 2 or str(hi[1]) != lines_by_shake[3]:
		return "F142(3): shake clamp failed: lo=%s hi=%s" % [str(lo), str(hi)]
	# Caught emits zero "The ball shook" lines.
	var caught_lines: Array = bt.call("format_event", {"k": "ball", "side": 0, "item_id": 4, "caught": true, "shakes": 3}, ctx) as Array
	if caught_lines.size() != 2 or not str(caught_lines[1]).contains("Gotcha!"):
		return "F142(3): caught expected 2 lines without shake text, got %s" % str(caught_lines)
	# Critical capture breakout + ball_fetched preserves both messages with zero shake text.
	var crit_lines: Array = bt.call("format_event", {"k": "ball", "side": 0, "item_id": 4, "caught": false, "is_crit": true, "shakes": 1, "ball_fetched": true}, ctx) as Array
	if crit_lines.size() != 4 or str(crit_lines[2]) != lines_by_shake[1] or not str(crit_lines[3]).contains("retrieved"):
		return "F142(3): crit+fetched breakout mismatch: %s" % str(crit_lines)
	return ""


func _case_f149_emerald_battle_menu_grid_and_reachability() -> String:
	## Item 154 (M215 / F149): 2x2 Emerald menu grid without wrap or diagonal,
	## RUN-disabled blocking, menu_move cue counting, 4/3/1 move layouts,
	## all 15 usable/unusable patterns reachability, and disabled-move highlight/Enter/hover.
	var packed: PackedScene = load(BATTLE_SCENE_PATH) as PackedScene
	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	_sp_ovr = {
		607: {"hp": 120, "atk": 70, "def": 80, "spa": 90, "spd": 80, "spe": 95, "types": ["fire"]},
		92: {"hp": 120, "atk": 60, "def": 80, "spa": 60, "spd": 80, "spe": 40, "types": ["normal"]},
	}
	var mk_scene := func(moves: Array, opts_extra: Dictionary = {}, pp_mask: int = 15) -> Array:
		var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0})
		var eng: RefCounted = eng_script.new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		var typed_moves: Array[int] = []
		for mv_v in moves:
			typed_moves.append(int(mv_v))
		var p0: RefCounted = _make_mon("f149_p", 607, 20, typed_moves)
		var pm: Array = p0.get("moves") as Array
		for bi in range(pm.size()):
			if (pp_mask & (1 << bi)) == 0:
				(pm[bi] as Dictionary)["pp"] = 0
		var w0: RefCounted = _make_mon("f149_w", 92, 15, [150])
		var opts: Dictionary = {"seed": 15401, "read_only_preview": true}
		for k in opts_extra.keys():
			opts[k] = opts_extra[k]
		eng.call("start_wild_battle", [p0], w0, {"field_effects_enabled": 0}, opts)
		var sc: Control = packed.instantiate() as Control
		add_child(sc)
		sc.call("set_animations_enabled", true)
		sc.call("start_with_engine", eng, null, true, true)
		return [sc, eng]

	# 1. Action menu (wild battle, RUN enabled): all 16 arrow cases + menu_move cue counts.
	var pair1: Array = mk_scene.call([33, 52, 73, 247]) as Array
	var sc1: Control = pair1[0] as Control
	var move_cues := [0]
	sc1.connect("anim_cue", func(cn: String, _p: Dictionary): if cn == "menu_move": move_cues[0] = int(move_cues[0]) + 1)
	if not _drain_anim(sc1):
		sc1.free(); return "F149: intro did not drain (action 16)"
	var act_names: Array[String] = ["FightButton", "BagButton", "PokemonButton", "RunButton"]
	var act_table: Array = [
		[0, KEY_UP, 0, 0], [0, KEY_LEFT, 0, 0], [0, KEY_RIGHT, 1, 1], [0, KEY_DOWN, 2, 1],
		[1, KEY_UP, 1, 0], [1, KEY_RIGHT, 1, 0], [1, KEY_LEFT, 0, 1], [1, KEY_DOWN, 3, 1],
		[2, KEY_LEFT, 2, 0], [2, KEY_DOWN, 2, 0], [2, KEY_UP, 0, 1], [2, KEY_RIGHT, 3, 1],
		[3, KEY_RIGHT, 3, 0], [3, KEY_DOWN, 3, 0], [3, KEY_LEFT, 2, 1], [3, KEY_UP, 1, 1],
	]
	for row in act_table:
		var s_idx: int = int(row[0]); var kc: Key = row[1] as Key; var e_idx: int = int(row[2]); var e_cues: int = int(row[3])
		# Navigate cleanly from slot 0 -> s_idx
		if (s_idx & 1) == 1: _push_key(KEY_RIGHT)
		if (s_idx >> 1) == 1: _push_key(KEY_DOWN)
		if str((sc1.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != act_names[s_idx]:
			var got_s := str((sc1.call("get_submenus_state") as Dictionary).get("focus_button_name", ""))
			sc1.free(); return "F149 action setup expected %s, got %s" % [act_names[s_idx], got_s]
		move_cues[0] = 0
		_push_key(kc)
		var st_a: Dictionary = sc1.call("get_submenus_state") as Dictionary
		if str(st_a.get("focus_button_name", "")) != act_names[e_idx] or int(move_cues[0]) != e_cues:
			sc1.free(); return "F149 action %s + key %d: got %s (cues=%d), expected %s (cues=%d)" % [act_names[s_idx], int(kc), str(st_a.get("focus_button_name", "")), int(move_cues[0]), act_names[e_idx], e_cues]
		# Return cleanly to slot 0
		var cur_i: int = int(st_a.get("focus_index", 0))
		if (cur_i & 1) == 1: _push_key(KEY_LEFT)
		if (cur_i >> 1) == 1: _push_key(KEY_UP)
	# WASD check on FightButton (W stays, A stays, D moves to Bag, D stays)
	move_cues[0] = 0; _push_key(KEY_W); _push_key(KEY_A)
	if str((sc1.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "FightButton" or int(move_cues[0]) != 0:
		sc1.free(); return "F149 WASD wrap detected on FightButton"
	_push_key(KEY_D); _push_key(KEY_D)
	if str((sc1.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "BagButton" or int(move_cues[0]) != 1:
		sc1.free(); return "F149 KEY_D mismatch on BagButton"
	_push_key(KEY_A)

	# 2. Moves menu (4 moves): all 16 cases + menu_move cue counts.
	_push_key(KEY_ENTER)
	if not bool((sc1.call("get_submenus_state") as Dictionary).get("fight_visible", false)):
		sc1.free(); return "F149 failed to open 4-move FightMenu"
	var mv_names: Array[String] = ["MoveButton0", "MoveButton1", "MoveButton2", "MoveButton3"]
	for row in act_table:
		var s_idx: int = int(row[0]); var kc: Key = row[1] as Key; var e_idx: int = int(row[2]); var e_cues: int = int(row[3])
		if (s_idx & 1) == 1: _push_key(KEY_RIGHT)
		if (s_idx >> 1) == 1: _push_key(KEY_DOWN)
		move_cues[0] = 0
		_push_key(kc)
		var st_m: Dictionary = sc1.call("get_submenus_state") as Dictionary
		if str(st_m.get("focus_button_name", "")) != mv_names[e_idx] or int(move_cues[0]) != e_cues:
			sc1.free(); return "F149 4-move %s + key %d: got %s (cues=%d), expected %s (cues=%d)" % [mv_names[s_idx], int(kc), str(st_m.get("focus_button_name", "")), int(move_cues[0]), mv_names[e_idx], e_cues]
		var cur_m: int = int(st_m.get("focus_index", 0))
		if (cur_m & 1) == 1: _push_key(KEY_LEFT)
		if (cur_m >> 1) == 1: _push_key(KEY_UP)
	sc1.free()

	# 3. Action menu with RUN disabled (can_flee = false): Down on BAG stays BAG, Right on POKEMON stays POKEMON.
	var pair_nr: Array = mk_scene.call([33], {"can_flee": false, "seed": 15402}) as Array
	var sc_nr: Control = pair_nr[0] as Control
	var nr_cues := [0]
	sc_nr.connect("anim_cue", func(cn: String, _p: Dictionary): if cn == "menu_move": nr_cues[0] = int(nr_cues[0]) + 1)
	if not _drain_anim(sc_nr):
		sc_nr.free(); return "F149: intro did not drain (RUN disabled)"
	var run_btn := sc_nr.find_child("RunButton", true, false) as Button
	if run_btn == null or not run_btn.disabled:
		sc_nr.free(); return "F149 expected RunButton disabled when can_flee=false"
	_push_key(KEY_RIGHT)
	nr_cues[0] = 0
	_push_key(KEY_DOWN)
	if str((sc_nr.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "BagButton" or int(nr_cues[0]) != 0:
		sc_nr.free(); return "F149 RUN-disabled Down on BAG did not stay on BagButton w/ 0 cues"
	_push_key(KEY_LEFT)
	_push_key(KEY_DOWN)
	nr_cues[0] = 0
	_push_key(KEY_RIGHT)
	if str((sc_nr.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "PokemonButton" or int(nr_cues[0]) != 0:
		sc_nr.free(); return "F149 RUN-disabled Right on POKEMON did not stay on PokemonButton w/ 0 cues"
	# 1-move menu on the same scene: every arrow stays on MoveButton0 w/ 0 cues.
	_push_key(KEY_UP); _push_key(KEY_ENTER)
	nr_cues[0] = 0
	for k1 in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		_push_key(k1)
		if str((sc_nr.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "MoveButton0":
			sc_nr.free(); return "F149 1-move arrow %d left MoveButton0" % int(k1)
	if int(nr_cues[0]) != 0:
		sc_nr.free(); return "F149 1-move emitted %d menu_move cues, expected 0" % int(nr_cues[0])
	sc_nr.free()

	# 4. 3-move menu: Down on M1 stays M1, Right on M2 stays M2 (0 cues).
	var pair3: Array = mk_scene.call([33, 52, 73], {"seed": 15403}) as Array
	var sc3: Control = pair3[0] as Control
	var c3 := [0]
	sc3.connect("anim_cue", func(cn: String, _p: Dictionary): if cn == "menu_move": c3[0] = int(c3[0]) + 1)
	if not _drain_anim(sc3):
		sc3.free(); return "F149: intro did not drain (3-move)"
	_push_key(KEY_ENTER)
	_push_key(KEY_RIGHT)
	c3[0] = 0; _push_key(KEY_DOWN)
	if str((sc3.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "MoveButton1" or int(c3[0]) != 0:
		sc3.free(); return "F149 3-move Down on M1 did not stay M1 w/ 0 cues"
	_push_key(KEY_LEFT); _push_key(KEY_DOWN)
	c3[0] = 0; _push_key(KEY_RIGHT)
	if str((sc3.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "MoveButton2" or int(c3[0]) != 0:
		sc3.free(); return "F149 3-move Right on M2 did not stay M2 w/ 0 cues"
	sc3.free()

	# 5. ALL 15 patterns (mask 1..15) of usable/unusable over 4 moves:
	#    every usable move reachable from _focus_first_enabled using arrows alone (both axis orders),
	#    plus disabled move keeps grey ink, updates type tag, and ignores Enter/Z/Space/KP_Enter.
	var move_types: Array[String] = ["normal", "fire", "grass", "ghost"]
	for mask in range(1, 16):
		var pm_pair: Array = mk_scene.call([33, 52, 73, 247], {"seed": 15410 + mask}, mask) as Array
		var scp: Control = pm_pair[0] as Control
		var engp: RefCounted = pm_pair[1] as RefCounted
		if not _drain_anim(scp):
			scp.free(); return "F149 mask %d: intro did not drain" % mask
		_push_key(KEY_ENTER)
		var first_u: int = -1
		for b in range(4):
			if (mask & (1 << b)) != 0:
				first_u = b; break
		if int((scp.call("get_submenus_state") as Dictionary).get("focus_index", -1)) != first_u:
			var gi := int((scp.call("get_submenus_state") as Dictionary).get("focus_index", -1))
			scp.free(); return "F149 mask %d: _focus_first_enabled got %d != %d" % [mask, gi, first_u]
		for target in range(4):
			if (mask & (1 << target)) == 0:
				continue
			for horiz_first in [true, false]:
				_push_key(KEY_ESCAPE); _push_key(KEY_ENTER)
				var h_key: Key = KEY_RIGHT if (first_u & 1) == 0 else KEY_LEFT
				var v_key: Key = KEY_DOWN if (first_u >> 1) == 0 else KEY_UP
				if horiz_first:
					if (first_u & 1) != (target & 1): _push_key(h_key)
					if (first_u >> 1) != (target >> 1): _push_key(v_key)
				else:
					if (first_u >> 1) != (target >> 1): _push_key(v_key)
					if (first_u & 1) != (target & 1): _push_key(h_key)
				var got_t := int((scp.call("get_submenus_state") as Dictionary).get("focus_index", -1))
				if got_t != target:
					scp.free(); return "F149 mask %d: usable slot %d unreachable from %d (hf=%s), landed on %d" % [mask, target, first_u, str(horiz_first), got_t]
		if mask < 15:
			var dis_slot: int = -1
			for b in range(4):
				if (mask & (1 << b)) == 0:
					dis_slot = b; break
			_push_key(KEY_ESCAPE); _push_key(KEY_ENTER)
			if (first_u & 1) != (dis_slot & 1): _push_key(KEY_RIGHT if (first_u & 1) == 0 else KEY_LEFT)
			if (first_u >> 1) != (dis_slot >> 1): _push_key(KEY_DOWN if (first_u >> 1) == 0 else KEY_UP)
			var st_d: Dictionary = scp.call("get_submenus_state") as Dictionary
			if int(st_d.get("focus_index", -1)) != dis_slot:
				scp.free(); return "F149 mask %d: failed to highlight disabled slot %d (got %s)" % [mask, dis_slot, str(st_d)]
			var m_img := (scp.get_node("EmeraldCanvas/BottomBox/FightMenu/MoveButton%d/LabelTex" % dis_slot) as TextureRect).texture.get_image()
			var t_img := (scp.get_node("EmeraldCanvas/BottomBox/FightMenu/MoveTypeLabel") as TextureRect).texture.get_image()
			var tc: Color = (scp.get("TYPE_COLORS") as Dictionary)[move_types[dis_slot]] as Color
			if not _col8_exact(m_img.get_pixel(5, 0), Color8(255, 115, 49, 255), 0) \
				or not _has_color_in_rect(m_img, Rect2i(10, 1, 110, 20), Color8(148, 148, 156, 255)) \
				or not _col8_exact(t_img.get_pixel(1, 1), tc, 0):
				scp.free(); return "F149 mask %d: disabled slot %d visual/type-tag mismatch" % [mask, dis_slot]
			var bstate: Object = engp.get("battle") as Object
			var turn_before: int = int(bstate.get("turn"))
			var msgs_before: int = (scp.call("get_recorded_messages") as Array).size()
			var animp: RefCounted = scp.call("get_animator") as RefCounted
			# Updated for Item 159 (M220 / F152): confirm key on 0-PP move shows refusal line,
			# never advances turn or mutates engine, then confirm returns highlight to same move.
			for ck in [KEY_ENTER, KEY_Z, KEY_SPACE, KEY_KP_ENTER]:
				_push_key(ck)
				var st_ref: Dictionary = scp.call("get_submenus_state") as Dictionary
				if bool(st_ref.get("fight_visible", true)) or not bool(scp.call("is_animating")) \
					or str(animp.call("get_current_step_type")) != "message" \
					or str(animp.get("_tw_text")) != "There's no PP left for this move!" \
					or int(bstate.get("turn")) != turn_before or (scp.call("get_recorded_messages") as Array).size() != msgs_before:
					scp.free(); return "F149/F152 mask %d: confirm key %d on 0-PP slot %d bad refusal state" % [mask, int(ck), dis_slot]
				_push_key(ck); _push_key(ck)
				var st_after: Dictionary = scp.call("get_submenus_state") as Dictionary
				if not bool(st_after.get("fight_visible", false)) or bool(scp.call("is_animating")) \
					or int(st_after.get("focus_index", -1)) != dis_slot \
					or int(bstate.get("turn")) != turn_before or (scp.call("get_recorded_messages") as Array).size() != msgs_before:
					scp.free(); return "F149/F152 mask %d: dismissing refusal for key %d did not restore slot %d with no turn" % [mask, int(ck), dis_slot]
			if mask == 6:
				# Hover on disabled slot 0 must NOT pull focus off usable slot 1.
				_push_key(KEY_ESCAPE); _push_key(KEY_ENTER)
				var dis_btn := scp.get_node("EmeraldCanvas/BottomBox/FightMenu/MoveButton0") as Button
				scp.call("_on_button_hovered", dis_btn)
				if str((scp.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "MoveButton1":
					scp.free(); return "F149 mask 6: hover on disabled MoveButton0 stole highlight"
		scp.free()
	return ""


func _case_f150_message_panel_click_and_field_noop() -> String:
	## Item 154 (M215 / F150): MessagePanel click at (480, 612) finishes typing & advances waiting
	## identically to Enter; field click at (480, 300) does nothing; FIGHT click at (794, 599) opens moves.
	var packed: PackedScene = load(BATTLE_SCENE_PATH) as PackedScene
	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	_sp_ovr = {
		607: {"hp": 120, "atk": 60, "def": 80, "spa": 65, "spd": 80, "spe": 95, "types": ["fire"]},
		92: {"hp": 150, "atk": 50, "def": 80, "spa": 50, "spd": 80, "spe": 40, "types": ["normal"]},
	}
	var start_turn1_to_wait_msg := func() -> Array:
		var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0})
		var eng: RefCounted = eng_script.new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		eng.call("start_wild_battle", [_make_mon("f150_p", 607, 20, [52, 33])], _make_mon("f150_w", 92, 20, [33]), {"field_effects_enabled": 0}, {"seed": 15450, "read_only_preview": true})
		var sc: Control = packed.instantiate() as Control
		add_child(sc)
		sc.call("set_animations_enabled", true)
		sc.call("start_with_engine", eng, null, true, true)
		return [sc, eng]

	# 1. Enter baseline: record exact step state after finishing typing and after advancing waiting message.
	var pa: Array = start_turn1_to_wait_msg.call() as Array
	var sca: Control = pa[0] as Control
	var anima: RefCounted = sca.call("get_animator") as RefCounted
	if not _drain_anim(sca):
		sca.free(); return "F150 (enter): intro did not drain"
	_push_key(KEY_ENTER); _push_key(KEY_ENTER) # FightMenu -> move 1 (move 52, 100% burn)
	var found_a := false
	for _i in range(600):
		if str(anima.call("get_current_step_type")) == "message" and not bool(anima.get("_tw_auto")):
			found_a = true; break
		sca.call("step_anim_frame")
	if not found_a:
		sca.free(); return "F150 (enter): never reached waiting burn message"
	var msg_txt: String = str(anima.get("_tw_text"))
	if msg_txt.length() <= 8:
		sca.free(); return "F150 (enter): expected msg_txt.length() > 8, got %d ('%s')" % [msg_txt.length(), msg_txt]
	for _f in range(8): sca.call("step_anim_frame")
	if not bool(anima.call("is_typing")) or int(anima.call("get_typed_chars")) != 8:
		sca.free(); return "F150 (enter): expected typing at 8 chars, got typing=%s chars=%d" % [str(anima.call("is_typing")), int(anima.call("get_typed_chars"))]
	_push_key(KEY_ENTER)
	if bool(anima.call("is_typing")) or not bool(anima.call("is_waiting_for_confirm")) or int(anima.call("get_typed_chars")) != msg_txt.length():
		sca.free(); return "F150 (enter): Enter while typing did not finish line"
	_push_key(KEY_ENTER)
	var enter_next_step := str(anima.call("get_current_step_type"))
	var enter_next_text := str(anima.get("_tw_text"))
	var enter_next_typing := bool(anima.call("is_typing"))
	var enter_next_waiting := bool(anima.call("is_waiting_for_confirm"))
	var enter_next_busy := bool(anima.call("is_busy"))
	sca.free()
	if enter_next_step == "message" and enter_next_text == msg_txt:
		return "F150 (enter): Enter while waiting did not advance past '%s'" % msg_txt

	# 2. Mouse click path on identical battle: FIGHT click (794, 599), field noop (480, 300), strip click (480, 612).
	var pb: Array = start_turn1_to_wait_msg.call() as Array
	var scb: Control = pb[0] as Control
	var animb: RefCounted = scb.call("get_animator") as RefCounted
	if not _drain_anim(scb):
		scb.free(); return "F150 (click): intro did not drain"
	var msg_panel := scb.get_node("EmeraldCanvas/BottomBox/MessagePanel") as Control
	if msg_panel.visible:
		scb.free(); return "F150 (click): MessagePanel should be hidden on MainMenu"
	# Click FIGHT centre (794, 599) opens moves.
	_push_click(Vector2(794, 599))
	if not bool((scb.call("get_submenus_state") as Dictionary).get("fight_visible", false)):
		scb.free(); return "F150 (click): click at FIGHT centre (794, 599) did not open FightMenu"
	_push_key(KEY_ENTER)
	var found_b := false
	for _i in range(600):
		if str(animb.call("get_current_step_type")) == "message" and not bool(animb.get("_tw_auto")):
			found_b = true; break
		scb.call("step_anim_frame")
	if not found_b or not msg_panel.visible or str(animb.get("_tw_text")) != msg_txt:
		scb.free(); return "F150 (click): failed to reach identical waiting message"
	# Let line finish naturally first so we test waiting-click (exact §3.3 falsifier), then test typing-click on next waiting message!
	for _f in range(msg_txt.length() * 4 + 4):
		if not bool(animb.call("is_typing")): break
		scb.call("step_anim_frame")
	if not bool(animb.call("is_waiting_for_confirm")):
		scb.free(); return "F150 (click): expected animator waiting for confirm"
	# Click on field (480, 300) while waiting -> does nothing.
	_push_click(Vector2(480, 300))
	if not bool(animb.call("is_waiting_for_confirm")) or str(animb.call("get_current_step_type")) != "message" or str(animb.get("_tw_text")) != msg_txt:
		scb.free(); return "F150 (click): field click (480, 300) advanced waiting message"
	# Click on MessagePanel strip (480, 612) while waiting -> moves to EXACT same next step as Enter.
	_push_click(Vector2(480, 612))
	if bool(animb.call("is_waiting_for_confirm")) and str(animb.call("get_current_step_type")) == "message" and str(animb.get("_tw_text")) == msg_txt:
		scb.free(); return "F150 (click): strip click (480, 612) left animator waiting on '%s'" % msg_txt
	var clk_step := str(animb.call("get_current_step_type"))
	var clk_text := str(animb.get("_tw_text"))
	var clk_typing := bool(animb.call("is_typing"))
	var clk_waiting := bool(animb.call("is_waiting_for_confirm"))
	var clk_busy := bool(animb.call("is_busy"))
	if clk_step != enter_next_step or clk_text != enter_next_text or clk_typing != enter_next_typing or clk_waiting != enter_next_waiting or clk_busy != enter_next_busy:
		scb.free()
		return "F150 (click): strip click next step mismatch click=(%s,'%s',t=%s,w=%s,b=%s) vs enter=(%s,'%s',t=%s,w=%s,b=%s)" % [
			clk_step, clk_text, str(clk_typing), str(clk_waiting), str(clk_busy),
			enter_next_step, enter_next_text, str(enter_next_typing), str(enter_next_waiting), str(enter_next_busy),
		]
	if msg_panel.mouse_filter != Control.MOUSE_FILTER_STOP:
		var mf := msg_panel.mouse_filter; scb.free()
		return "F150 (click): MessagePanel mouse_filter=%d != MOUSE_FILTER_STOP" % mf
	scb.free()

	# 3. Click on strip (480, 612) while a line is still typing finishes it as Enter does; field click (480, 300) while typing does nothing.
	var pc: Array = start_turn1_to_wait_msg.call() as Array
	var scc: Control = pc[0] as Control
	var animc: RefCounted = scc.call("get_animator") as RefCounted
	if not _drain_anim(scc):
		scc.free(); return "F150 (typing-click): intro did not drain"
	_push_key(KEY_ENTER); _push_key(KEY_ENTER)
	var found_c := false
	for _i in range(600):
		if str(animc.call("get_current_step_type")) == "message" and not bool(animc.get("_tw_auto")):
			found_c = true; break
		scc.call("step_anim_frame")
	if not found_c:
		scc.free(); return "F150 (typing-click): failed to reach message"
	var msg_txt_c: String = str(animc.get("_tw_text"))
	if msg_txt_c.length() <= 8:
		scc.free(); return "F150 (typing-click): expected msg_txt.length() > 8, got %d ('%s')" % [msg_txt_c.length(), msg_txt_c]
	for _f in range(8): scc.call("step_anim_frame")
	# Click on field (480, 300) while typing -> does nothing.
	_push_click(Vector2(480, 300))
	if not bool(animc.call("is_typing")) or int(animc.call("get_typed_chars")) != 8:
		scc.free(); return "F150 (typing-click): field click (480, 300) interfered while typing (typing=%s chars=%d)" % [str(animc.call("is_typing")), int(animc.call("get_typed_chars"))]
	# Click on MessagePanel strip (480, 612) while typing -> finishes line identically to Enter.
	_push_click(Vector2(480, 612))
	if bool(animc.call("is_typing")) or not bool(animc.call("is_waiting_for_confirm")) or int(animc.call("get_typed_chars")) != msg_txt.length():
		scc.free(); return "F150 (typing-click): strip click (480, 612) while typing did not finish line"
	scc.free()
	return ""


class _F152StubEngine extends RefCounted:
	var state: String = "MENU"
	var snap: Dictionary = {}
	var calls: Array[String] = []
	var submitted: Array[String] = []

	func get_ui_snapshot() -> Dictionary:
		var out := snap.duplicate(true)
		out["state"] = state
		return out

	func open_submenu(m: String) -> bool:
		calls.append("open_submenu:" + m)
		state = m
		return true

	func back_to_menu() -> bool:
		calls.append("back_to_menu")
		state = "MENU"
		return true

	func submit_player_choice(ch: String) -> Dictionary:
		calls.append("submit_player_choice:" + ch)
		submitted.append(ch)
		state = "MENU"
		return {"ok": true, "events": [], "messages": [], "ended": false}

	func acknowledge_messages() -> String:
		calls.append("acknowledge_messages")
		return state

	func advance_message() -> Dictionary:
		calls.append("advance_message")
		return {"has_more": false, "state": state}

	func is_ended() -> bool:
		return false


func _case_f152_selection_refusal_lines_and_seven_real_sources() -> String:
	## Item 159 (M220 / F152): BattleText.no_moves_left & selection_refusal_line (disabled checked
	## before PP, fallback to cond_50, nopp), plus all 7 real engine disable sources (#50, #259,
	## #269, #286, #356, #377, #675) verified end-to-end through BattleEngine._build_moves_view.
	var bt: GDScript = load(BATTLE_TEXT_PATH) as GDScript
	var eng_script: GDScript = load(ENGINE_PATH) as GDScript

	# 1. Direct BattleText unit checks.
	if not bt.has_method("no_moves_left") or not bt.has_method("selection_refusal_line"):
		return "F152 BattleText missing no_moves_left/selection_refusal_line"
	if str(bt.call("no_moves_left", "Starter")) != "Starter has no moves left!":
		return "F152 no_moves_left mismatch: '%s'" % str(bt.call("no_moves_left", "Starter"))
	var direct_cases: Array = [
		[{"move_id": 52, "pp": 0, "disabled": true, "disabled_source": "cond_50"}, "Starter's {move:52} is disabled!"],
		[{"move_id": 33, "pp": 10, "disabled": true, "disabled_source": "cond_259"}, "Starter can't use the same move twice!"],
		[{"move_id": 39, "pp": 10, "disabled": true, "disabled_source": "cond_269"}, "Starter can't use {move:39} after {move:269}!"],
		[{"move_id": 33, "pp": 10, "disabled": true, "disabled_source": "cond_286"}, "Starter can't use its sealed {move:33}!"],
		[{"move_id": 19, "pp": 10, "disabled": true, "disabled_source": "cond_356"}, "Starter can't use {move:19} because of gravity!"],
		[{"move_id": 105, "pp": 10, "disabled": true, "disabled_source": "cond_377"}, "Starter can't use healing moves!"],
		[{"move_id": 45, "pp": 10, "disabled": true, "disabled_source": "cond_675"}, "Starter can't use sound moves!"],
		[{"move_id": 33, "pp": 10, "disabled": true, "disabled_source": "cond_227"}, "Starter's {move:33} is disabled!"],
		[{"move_id": 33, "pp": 0, "disabled": true, "disabled_source": ""}, "Starter's {move:33} is disabled!"],
		[{"move_id": 247, "pp": 0, "disabled": false, "disabled_source": ""}, "There's no PP left for this move!"],
		[{"move_id": 247, "pp": 10, "disabled": false, "disabled_source": ""}, ""],
	]
	for dc in direct_cases:
		var got_l: String = str(bt.call("selection_refusal_line", "Starter", dc[0] as Dictionary))
		if got_l != str(dc[1]):
			return "F152 selection_refusal_line(%s) got '%s', expected '%s'" % [str(dc[0]), got_l, str(dc[1])]

	# 2. All 7 real engine sources (#50, #259, #269, #286, #356, #377, #675).
	_sp_ovr = {
		607: {"hp": 220, "atk": 40, "def": 140, "spa": 40, "spd": 140, "spe": 100, "types": ["fire"]},
		92: {"hp": 220, "atk": 40, "def": 140, "spa": 40, "spd": 140, "spe": 50, "types": ["normal"]},
	}
	var src_cases: Array = [
		{"src_mv": 50, "p_mvs": [33, 52], "f_mvs": [50], "f_zero": [], "chk_slot": 0, "exp_src": "cond_50", "exp_line": "Starter's {move:33} is disabled!"},
		{"src_mv": 259, "p_mvs": [33, 52], "f_mvs": [259], "f_zero": [], "chk_slot": 0, "exp_src": "cond_259", "exp_line": "Starter can't use the same move twice!"},
		{"src_mv": 269, "p_mvs": [33, 39], "f_mvs": [269], "f_zero": [], "chk_slot": 1, "exp_src": "cond_269", "exp_line": "Starter can't use {move:39} after {move:269}!"},
		{"src_mv": 286, "p_mvs": [33, 52], "f_mvs": [286, 33], "f_zero": [1], "chk_slot": 0, "exp_src": "cond_286", "exp_line": "Starter can't use its sealed {move:33}!"},
		{"src_mv": 356, "p_mvs": [33, 19], "f_mvs": [356], "f_zero": [], "chk_slot": 1, "exp_src": "cond_356", "exp_line": "Starter can't use {move:19} because of gravity!"},
		{"src_mv": 377, "p_mvs": [33, 105], "f_mvs": [377], "f_zero": [], "chk_slot": 1, "exp_src": "cond_377", "exp_line": "Starter can't use healing moves!"},
		{"src_mv": 675, "p_mvs": [33, 45], "f_mvs": [675], "f_zero": [], "chk_slot": 1, "exp_src": "cond_675", "exp_line": "Starter can't use sound moves!"},
	]
	for sc_d in src_cases:
		var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 85, "speed_tie": 0, "secondary": 0})
		var eng: RefCounted = eng_script.new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		var pmvs: Array[int] = []
		for mv_v in (sc_d["p_mvs"] as Array): pmvs.append(int(mv_v))
		var fmvs: Array[int] = []
		for mv_v in (sc_d["f_mvs"] as Array): fmvs.append(int(mv_v))
		var p_mon := _make_mon("f152_p_%d" % int(sc_d["src_mv"]), 607, 20, pmvs)
		var f_mon := _make_mon("f152_f_%d" % int(sc_d["src_mv"]), 92, 20, fmvs)
		for zi in (sc_d["f_zero"] as Array):
			((f_mon.get("moves") as Array)[int(zi)] as Dictionary)["pp"] = 0
		eng.call("start_wild_battle", [p_mon], f_mon, {"field_effects_enabled": 0}, {"seed": 15900 + int(sc_d["src_mv"]), "read_only_preview": true})
		eng.call("acknowledge_messages")
		var tr: Dictionary = eng.call("submit_player_choice", "move 1") as Dictionary
		if not bool(tr.get("ok", false)):
			return "F152 real source #%d turn 1 failed: %s" % [int(sc_d["src_mv"]), str(tr)]
		var mview: Array = (eng.call("get_ui_snapshot") as Dictionary).get("moves", []) as Array
		var slot: int = int(sc_d["chk_slot"])
		if slot >= mview.size() or not (mview[slot] is Dictionary):
			return "F152 real source #%d missing move slot %d: %s" % [int(sc_d["src_mv"]), slot, str(mview)]
		var md: Dictionary = mview[slot] as Dictionary
		if not bool(md.get("disabled", false)) or str(md.get("disabled_source", "")) != str(sc_d["exp_src"]):
			return "F152 real source #%d expected disabled=true source='%s', got %s" % [int(sc_d["src_mv"]), str(sc_d["exp_src"]), str(md)]
		var line: String = str(bt.call("selection_refusal_line", "Starter", md))
		if line != str(sc_d["exp_line"]):
			return "F152 real source #%d line got '%s', expected '%s'" % [int(sc_d["src_mv"]), line, str(sc_d["exp_line"])]
	return ""


func _case_f152_no_usable_moves_fallback_and_mega() -> String:
	## Item 159 (M220 / F152):
	##  1. Falsifying trainer battle (1 mon, 4 moves at 0 PP): Enter & click (794,599) on FIGHT ->
	##     1 menu_select, "<name> has no moves left!" in strip, FightMenu never visible -> confirm
	##     submits #165 and turn count advances by 1.
	##  2. 2 moves at 0 PP (real engine, non-Mega & Mega-stone holder per Showdown Gen 8): no 3rd
	##     PP 1/1 button, can_mega_evo==false & "move 1 mega" rejected by battle_state.gd:939,
	##     FIGHT -> no_moves_left -> #165.
	##  3. Defensive Mega + all-unusable UI branch (scene-level stub): FightMenu opens 2 grey moves
	##     + MEGA with no 3rd button, Enter/2/click submits "move 1 mega" with no refusal line.
	var packed: PackedScene = load(BATTLE_SCENE_PATH) as PackedScene
	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	_sp_ovr = {
		94: {"hp": 140, "atk": 80, "def": 80, "spa": 120, "spd": 80, "spe": 110, "types": ["ghost", "poison"], "mega_forms": [{"pokemon_id": 10038}]},
		10038: {"dex": 94, "species_dex": 94, "pokemon_id": 10038, "form_identifier": "mega", "hp": 140, "atk": 80, "def": 90, "spa": 160, "spd": 95, "spe": 130, "types": ["ghost", "poison"], "abilities": [23]},
		607: {"hp": 140, "atk": 70, "def": 80, "spa": 90, "spd": 80, "spe": 95, "types": ["fire"]},
		92: {"hp": 180, "atk": 40, "def": 90, "spa": 40, "spd": 90, "spe": 40, "types": ["normal"]},
	}

	# 1. Falsifying case: trainer battle, 1 mon, 4 moves at 0 PP, tested with BOTH Enter and click (794, 599).
	for use_click in [false, true]:
		var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 85, "speed_tie": 0, "secondary": 0})
		var eng: RefCounted = eng_script.new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		var p0 := _make_mon("f152_tr_p", 607, 20, [33, 52, 73, 247])
		for mv_d in (p0.get("moves") as Array): (mv_d as Dictionary)["pp"] = 0
		var e0 := _make_mon("f152_tr_e", 92, 20, [150])
		eng.call("start_wild_battle", [p0], e0, {"field_effects_enabled": 0}, {"can_flee": false, "seed": 15911, "read_only_preview": true})
		var bstate: Object = eng.get("battle") as Object
		bstate.set("is_wild", false); bstate.set("can_flee", false)
		var sc: Control = packed.instantiate() as Control
		add_child(sc)
		sc.call("set_animations_enabled", true)
		sc.call("start_with_engine", eng, null, true, true)
		if not _drain_anim(sc):
			sc.free(); return "F152 trainer 4x0PP (click=%s): intro did not drain" % str(use_click)
		var select_cues := [0]
		sc.connect("anim_cue", func(cn: String, _p: Dictionary): if cn == "menu_select": select_cues[0] = int(select_cues[0]) + 1)
		var fight_menu := sc.get_node("EmeraldCanvas/BottomBox/FightMenu") as Control
		var fight_ever_visible := [false]
		fight_menu.visibility_changed.connect(func(): if is_instance_valid(fight_menu) and fight_menu.visible: fight_ever_visible[0] = true)
		var turn_before := int(bstate.get("turn"))
		var expected_line := "%s has no moves left!" % TextTokensRef.resolve("{species:607}", EMPTY_CACHE_DIR)
		if use_click: _push_click(Vector2(794, 599))
		else: _push_key(KEY_ENTER)
		var anim: RefCounted = sc.call("get_animator") as RefCounted
		if int(select_cues[0]) != 1 or bool(fight_ever_visible[0]) or fight_menu.visible:
			var fvis_now := fight_menu.visible
			sc.free(); return "F152 trainer 4x0PP (click=%s): cues=%d fight_ever=%s fight_vis=%s" % [str(use_click), int(select_cues[0]), str(fight_ever_visible[0]), str(fvis_now)]
		if not bool(sc.call("is_animating")) or str(anim.call("get_current_step_type")) != "message" \
			or str(anim.get("_tw_text")) != expected_line or not bool(anim.get("_tw_is_last")):
			sc.free(); return "F152 trainer 4x0PP (click=%s): bad strip step type=%s text='%s' is_last=%s" % [str(use_click), str(anim.call("get_current_step_type")), str(anim.get("_tw_text")), str(anim.get("_tw_is_last"))]
		# Let typing finish, verify waiting, then confirm via Enter or strip click (480, 612).
		for _f in range(expected_line.length() * 4 + 4):
			if not bool(anim.call("is_typing")): break
			sc.call("step_anim_frame")
		if not bool(anim.call("is_waiting_for_confirm")):
			sc.free(); return "F152 trainer 4x0PP (click=%s): expected waiting for confirm" % str(use_click)
		if use_click: _push_click(Vector2(480, 612))
		else: _push_key(KEY_ENTER)
		if int(bstate.get("turn")) != turn_before + 1:
			var t_got := int(bstate.get("turn")); sc.free()
			return "F152 trainer 4x0PP (click=%s): turn %d -> %d, expected +1" % [str(use_click), turn_before, t_got]
		if bool(fight_ever_visible[0]):
			sc.free(); return "F152 trainer 4x0PP (click=%s): FightMenu became visible" % str(use_click)
		var saw_165 := false
		for ev_v in (sc.call("get_recorded_events") as Array):
			if ev_v is Dictionary and str((ev_v as Dictionary).get("k", "")) == "move" and int((ev_v as Dictionary).get("side", -1)) == 0 and int((ev_v as Dictionary).get("move_id", 0)) == 165:
				saw_165 = true; break
		if not saw_165:
			sc.free(); return "F152 trainer 4x0PP (click=%s): move #165 missing from turn events" % str(use_click)
		if not _drain_anim(sc):
			sc.free(); return "F152 trainer 4x0PP (click=%s): turn anim did not drain" % str(use_click)
		sc.free()

	# 2. 2 moves both at 0 PP (real engine, including Mega Stone + Keystone -> Showdown Gen 8 forbids Mega on #165).
	for with_mega_gear in [false, true]:
		var pol2 := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 85, "speed_tie": 0, "secondary": 0})
		var eng2: RefCounted = eng_script.new(pol2, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		var p2 := _make_mon("f152_2m_p", 94, 30, [247, 52], {"held_item_id": 695 if with_mega_gear else 0})
		for mv_d in (p2.get("moves") as Array): (mv_d as Dictionary)["pp"] = 0
		var e2 := _make_mon("f152_2m_e", 92, 20, [150])
		eng2.call("start_wild_battle", [p2], e2, {"field_effects_enabled": 0, "has_keystone": 1 if with_mega_gear else 0}, {"can_flee": false, "seed": 15921, "read_only_preview": true})
		var snap2: Dictionary = eng2.call("get_ui_snapshot") as Dictionary
		if with_mega_gear:
			# Verify Showdown Gen 8 engine rule (battle_state.gd:730-733,937-940): cannot Mega without usable moves.
			if bool(snap2.get("can_mega_evo", true)):
				return "F152 2x0PP mega-gear expected can_mega_evo=false (Showdown Gen 8)"
			var bad_mega: Dictionary = eng2.call("submit_player_choice", "move 1 mega") as Dictionary
			if bool(bad_mega.get("ok", true)):
				return "F152 2x0PP mega-gear expected 'move 1 mega' rejected by battle_state.gd:939"
		var sc2: Control = packed.instantiate() as Control
		add_child(sc2)
		sc2.call("set_animations_enabled", true)
		sc2.call("start_with_engine", eng2, null, true, true)
		if not _drain_anim(sc2):
			sc2.free(); return "F152 2x0PP (mega=%s): intro did not drain" % str(with_mega_gear)
		# Even if _render_fight_menu is called directly with the 2+struggle snapshot, MoveButton2 MUST stay disabled empty "-".
		sc2.call("_render_fight_menu", eng2.call("get_ui_snapshot") as Dictionary)
		var mb2 := sc2.get_node("EmeraldCanvas/BottomBox/FightMenu/MoveButton2") as Button
		var mb2_img := (mb2.get_node("LabelTex") as TextureRect).texture.get_image()
		if not mb2.disabled or _has_color_in_rect(mb2_img, Rect2i(122, 6, 48, 14), Color8(255, 255, 255, 255)):
			sc2.free(); return "F152 2x0PP (mega=%s): MoveButton2 drew fallback button / white PP 1/1!" % str(with_mega_gear)
		sc2.call("_refresh_from_engine", false)
		var b2: Object = eng2.get("battle") as Object
		var t2_before := int(b2.get("turn"))
		_push_key(KEY_ENTER)
		var anim2: RefCounted = sc2.call("get_animator") as RefCounted
		if str(anim2.get("_tw_text")) != ("%s has no moves left!" % TextTokensRef.resolve("{species:94}", EMPTY_CACHE_DIR)):
			sc2.free(); return "F152 2x0PP (mega=%s): expected no_moves_left line, got '%s'" % [str(with_mega_gear), str(anim2.get("_tw_text"))]
		_push_key(KEY_ENTER); _push_key(KEY_ENTER)
		if int(b2.get("turn")) != t2_before + 1:
			sc2.free(); return "F152 2x0PP (mega=%s): turn did not advance" % str(with_mega_gear)
		sc2.free()

	# 3. Defensive Mega + all-unusable UI branch (Option A / #1323): scene-level stub engine with
	#    can_mega_evo=true, has_keystone=true, 2 grey moves + is_struggle -> opens 2 grey moves + MEGA,
	#    no 3rd button, Enter/2/click submits "move 1 mega" with no refusal line.
	for trigger in ["enter", "key2", "click1"]:
		var stub := _F152StubEngine.new()
		stub.snap = {
			"state": "MENU", "ended": false, "is_wild": false, "can_flee": false,
			"has_keystone": true, "can_mega_evo": true, "zone": "cemetery", "field": {"zone": "cemetery"},
			"player": {"dex": 94, "name": "{species:94}", "level": 30, "gender": 1, "hp": 100, "max_hp": 100, "stamina": 100, "stamina_max": 100, "exp_ratio": 0.2, "fainted": false},
			"enemy": {"dex": 92, "name": "{species:92}", "level": 20, "gender": 2, "hp": 100, "max_hp": 100, "fainted": false},
			"moves": [
				{"slot": 0, "choice": "move 1", "move_id": 247, "name": "{move:247}", "type": "ghost", "pp": 0, "max_pp": 15, "disabled": false, "disabled_source": "", "usable": false, "is_locked": false, "is_struggle": false},
				{"slot": 1, "choice": "move 2", "move_id": 52, "name": "{move:52}", "type": "fire", "pp": 0, "max_pp": 25, "disabled": false, "disabled_source": "", "usable": false, "is_locked": false, "is_struggle": false},
				{"slot": 0, "choice": "move 1", "move_id": 165, "name": "{move:165}", "type": "normal", "pp": 1, "max_pp": 1, "disabled": false, "usable": true, "is_locked": false, "is_struggle": true},
			],
			"pending_messages": [], "last_events": [], "last_timeline": [],
		}
		var sc3: Control = packed.instantiate() as Control
		add_child(sc3)
		sc3.call("set_animations_enabled", true)
		sc3.call("start_with_engine", stub, null, true, true)
		_push_key(KEY_ENTER)
		var st3: Dictionary = sc3.call("get_submenus_state") as Dictionary
		if not bool(st3.get("fight_visible", false)) or not bool(st3.get("mega_visible", false)) or bool(sc3.call("is_animating")):
			sc3.free(); return "F152 mega-stub (%s): FIGHT did not open FightMenu + MEGA: %s" % [trigger, str(st3)]
		var mb2_s := sc3.get_node("EmeraldCanvas/BottomBox/FightMenu/MoveButton2") as Button
		var mb2_si := (mb2_s.get_node("LabelTex") as TextureRect).texture.get_image()
		if not mb2_s.disabled or (sc3.get("_focus_buttons") as Array).size() != 2 or _has_color_in_rect(mb2_si, Rect2i(122, 6, 48, 14), Color8(255, 255, 255, 255)):
			sc3.free(); return "F152 mega-stub (%s): unexpected 3rd move button drawn" % trigger
		_push_key(KEY_M)
		if not bool((sc3.call("get_submenus_state") as Dictionary).get("mega_armed", false)):
			sc3.free(); return "F152 mega-stub (%s): KEY_M did not arm MEGA" % trigger
		if trigger == "enter": _push_key(KEY_ENTER)
		elif trigger == "key2": _push_key(KEY_2)
		else: _push_click(Vector2(280, 599))
		if stub.submitted != ["move 1 mega"] or bool(sc3.call("is_animating")):
			var subs := str(stub.submitted); sc3.free()
			return "F152 mega-stub (%s): expected ['move 1 mega'] w/ no refusal anim, got %s" % [trigger, subs]
		sc3.free()
	return ""


func _case_f152_unusable_move_refusal_and_zero_engine_calls() -> String:
	## Item 159 (M220 / F152): [usable, 0 PP, disabled by #50, usable] + Mega armed preserved across
	## refusal; Enter on M1 (no-PP), Key 3 & click M2 (disabled resolved via TextTokens),
	## disabled+0PP shows disabled line, hover skips unusable, and refusal makes ZERO engine calls.
	var packed: PackedScene = load(BATTLE_SCENE_PATH) as PackedScene
	var eng_script: GDScript = load(ENGINE_PATH) as GDScript
	_sp_ovr = {
		94: {"hp": 220, "atk": 40, "def": 140, "spa": 40, "spd": 140, "spe": 100, "types": ["ghost", "poison"], "mega_forms": [{"pokemon_id": 10038}]},
		10038: {"dex": 94, "species_dex": 94, "pokemon_id": 10038, "form_identifier": "mega", "hp": 220, "atk": 40, "def": 150, "spa": 80, "spd": 150, "spe": 120, "types": ["ghost", "poison"], "abilities": [23]},
		92: {"hp": 220, "atk": 40, "def": 140, "spa": 40, "spd": 140, "spe": 50, "types": ["normal"]},
	}
	var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 85, "speed_tie": 0, "secondary": 0})
	var eng: RefCounted = eng_script.new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	var p0 := _make_mon("f152_ref_p", 94, 30, [33, 52, 73, 247], {"held_item_id": 695})
	((p0.get("moves") as Array)[1] as Dictionary)["pp"] = 0 # M1 (#52): 0 PP
	var e0 := _make_mon("f152_ref_e", 92, 20, [50])
	eng.call("start_wild_battle", [p0], e0, {"field_effects_enabled": 0, "has_keystone": 1}, {"seed": 15931, "read_only_preview": true})
	eng.call("acknowledge_messages")
	# Turn 1: player uses slot 3 (#73) so foe's #50 disables M2 (#73) in the real engine!
	var t1: Dictionary = eng.call("submit_player_choice", "move 3") as Dictionary
	if not bool(t1.get("ok", false)):
		return "F152 refusal setup turn 1 failed: %s" % str(t1)
	eng.call("acknowledge_messages")

	var sc: Control = packed.instantiate() as Control
	add_child(sc)
	sc.call("set_animations_enabled", true)
	sc.call("start_with_engine", eng, null, true, true)
	var bstate: Object = eng.get("battle") as Object
	var anim: RefCounted = sc.call("get_animator") as RefCounted
	var sel_cues := [0]
	sc.connect("anim_cue", func(cn: String, _p: Dictionary): if cn == "menu_select": sel_cues[0] = int(sel_cues[0]) + 1)

	# Open FightMenu -> arm MEGA -> Right to M1 (0 PP) -> Enter!
	_push_key(KEY_ENTER)
	_push_key(KEY_M)
	_push_key(KEY_RIGHT)
	if int((sc.call("get_submenus_state") as Dictionary).get("focus_index", -1)) != 1 \
		or not bool((sc.call("get_submenus_state") as Dictionary).get("mega_armed", false)):
		sc.free(); return "F152 refusal setup failed to focus M1 with MEGA armed"
	var turn_b := int(bstate.get("turn"))
	var req_b := str(bstate.call("request_snapshot"))
	var pmsg_b := str(eng.get("pending_messages"))
	sel_cues[0] = 0
	_push_key(KEY_ENTER)
	if int(sel_cues[0]) != 1 or bool((sc.call("get_submenus_state") as Dictionary).get("fight_visible", true)) \
		or not bool(sc.call("is_animating")) or str(anim.get("_tw_text")) != "There's no PP left for this move!" \
		or not bool(anim.get("_tw_is_last")):
		sc.free(); return "F152 M1 Enter refusal mismatch: cues=%d text='%s'" % [int(sel_cues[0]), str(anim.get("_tw_text"))]
	if int(bstate.get("turn")) != turn_b or str(bstate.call("request_snapshot")) != req_b or str(eng.get("pending_messages")) != pmsg_b:
		sc.free(); return "F152 M1 refusal mutated engine state!"
	_push_key(KEY_ENTER); _push_key(KEY_ENTER)
	var st_m1: Dictionary = sc.call("get_submenus_state") as Dictionary
	if not bool(st_m1.get("fight_visible", false)) or int(st_m1.get("focus_index", -1)) != 1 \
		or not bool(st_m1.get("mega_armed", false)) or int(bstate.get("turn")) != turn_b:
		sc.free(); return "F152 M1 confirm did not restore M1 + MEGA armed: %s" % str(st_m1)

	# Key 3 -> M2 (disabled by real #50): resolved through TextTokens, strip click dismisses back to M2 + MEGA armed.
	var exp_dis := TextTokensRef.resolve("%s's {move:73} is disabled!" % TextTokensRef.resolve("{species:94}", EMPTY_CACHE_DIR), EMPTY_CACHE_DIR)
	if _has_unresolved_token(exp_dis):
		sc.free(); return "F152 unresolved expected disabled line: '%s'" % exp_dis
	_push_key(KEY_3)
	if str(anim.get("_tw_text")) != exp_dis or _has_unresolved_token(str(anim.get("_tw_text"))):
		sc.free(); return "F152 Key 3 expected '%s', got '%s'" % [exp_dis, str(anim.get("_tw_text"))]
	_push_click(Vector2(480, 612)); _push_click(Vector2(480, 612))
	var st_m2k: Dictionary = sc.call("get_submenus_state") as Dictionary
	if not bool(st_m2k.get("fight_visible", false)) or int(st_m2k.get("focus_index", -1)) != 2 \
		or not bool(st_m2k.get("mega_armed", false)):
		sc.free(); return "F152 Key 3 strip click did not restore M2 + MEGA armed: %s" % str(st_m2k)

	# Move highlight to M0, hover M2 (must skip!), then click M2 centre (100, 625) -> disabled line -> confirm returns to M2!
	_push_key(KEY_UP)
	if int((sc.call("get_submenus_state") as Dictionary).get("focus_index", -1)) != 0:
		sc.free(); return "F152 Up from M2 did not reach M0"
	sc.call("_on_button_hovered", sc.get_node("EmeraldCanvas/BottomBox/FightMenu/MoveButton2") as Button)
	if int((sc.call("get_submenus_state") as Dictionary).get("focus_index", -1)) != 0:
		sc.free(); return "F152 hover on unusable M2 stole focus from M0"
	_push_click(Vector2(100, 625))
	if str(anim.get("_tw_text")) != exp_dis:
		sc.free(); return "F152 click M2 (100,625) expected '%s', got '%s'" % [exp_dis, str(anim.get("_tw_text"))]
	_push_key(KEY_ENTER); _push_key(KEY_ENTER)
	if int((sc.call("get_submenus_state") as Dictionary).get("focus_index", -1)) != 2:
		sc.free(); return "F152 click M2 confirm did not return highlight to M2"

	# Disabled + 0 PP on M2 -> STILL shows disabled line (disabled checked before PP!).
	var p_act: Object = (bstate.get("sides")[0] as Object).call("active_battler") as Object
	((p_act.get("moves") as Array)[2] as Dictionary)["pp"] = 0
	_push_key(KEY_ESCAPE); _push_key(KEY_ENTER)
	_push_key(KEY_3)
	if str(anim.get("_tw_text")) != exp_dis:
		sc.free(); return "F152 disabled+0PP expected disabled line '%s', got '%s'" % [exp_dis, str(anim.get("_tw_text"))]
	_push_key(KEY_ENTER); _push_key(KEY_ENTER)
	sc.free()

	# Spy engine check: refusal + confirm calls ZERO engine methods (no acknowledge_messages/submit/back/open).
	var spy := _F152StubEngine.new()
	spy.snap = {
		"state": "MENU", "ended": false, "is_wild": true, "can_flee": true,
		"has_keystone": false, "can_mega_evo": false, "zone": "cemetery", "field": {"zone": "cemetery"},
		"player": {"dex": 607, "name": "{species:607}", "level": 20, "gender": 1, "hp": 100, "max_hp": 100, "stamina": 100, "stamina_max": 100, "exp_ratio": 0.2, "fainted": false},
		"enemy": {"dex": 92, "name": "{species:92}", "level": 20, "gender": 2, "hp": 100, "max_hp": 100, "fainted": false},
		"moves": [
			{"slot": 0, "choice": "move 1", "move_id": 33, "name": "{move:33}", "type": "normal", "pp": 35, "max_pp": 35, "disabled": false, "disabled_source": "", "usable": true, "is_locked": false, "is_struggle": false},
			{"slot": 1, "choice": "move 2", "move_id": 52, "name": "{move:52}", "type": "fire", "pp": 0, "max_pp": 25, "disabled": false, "disabled_source": "", "usable": false, "is_locked": false, "is_struggle": false},
		],
		"pending_messages": [], "last_events": [], "last_timeline": [],
	}
	var sc_spy: Control = packed.instantiate() as Control
	add_child(sc_spy)
	sc_spy.call("set_animations_enabled", true)
	sc_spy.call("start_with_engine", spy, null, true, true)
	_push_key(KEY_ENTER) # open_submenu:FIGHT
	spy.calls.clear()
	_push_key(KEY_RIGHT); _push_key(KEY_ENTER) # refusal on M1
	_push_key(KEY_ENTER); _push_key(KEY_ENTER) # finish typing + confirm
	if not spy.calls.is_empty():
		var bad_c := str(spy.calls); sc_spy.free()
		return "F152 refusal called engine methods: %s" % bad_c
	sc_spy.free()
	return ""


func run_test() -> bool:
	var all_ok := true
	for row in [
		["battle_text_57_kinds_and_clean_tokens", Callable(self, "_case_battle_text_57_kinds_and_clean_tokens")],
		["f142_catch_no_shake_text_and_four_break_free_lines", Callable(self, "_case_f142_catch_no_shake_text_and_four_break_free_lines")],
		["f135_ordered_battle_messages_from_events", Callable(self, "_case_f135_ordered_battle_messages_from_events")],
		["f136_fresh_dice_and_deterministic_replay", Callable(self, "_case_f136_fresh_dice_and_deterministic_replay")],
		["f137_battle_scene_real_input_events_and_trapped_run", Callable(self, "_case_f137_battle_scene_real_input_events_and_trapped_run")],
		["f137_starter_pick_real_input_events", Callable(self, "_case_f137_starter_pick_real_input_events")],
		["f149_emerald_battle_menu_grid_and_reachability", Callable(self, "_case_f149_emerald_battle_menu_grid_and_reachability")],
		["f150_message_panel_click_and_field_noop", Callable(self, "_case_f150_message_panel_click_and_field_noop")],
		["f152_selection_refusal_lines_and_seven_real_sources", Callable(self, "_case_f152_selection_refusal_lines_and_seven_real_sources")],
		["f152_no_usable_moves_fallback_and_mega", Callable(self, "_case_f152_no_usable_moves_fallback_and_mega")],
		["f152_unusable_move_refusal_and_zero_engine_calls", Callable(self, "_case_f152_unusable_move_refusal_and_zero_engine_calls")],
		["fuzz_220_random_wild_battles", Callable(self, "_case_fuzz_220_random_wild_battles")],
	]:
		_sp_ovr.clear()
		var err: String = str((row[1] as Callable).call())
		if err != "":
			push_error("battle_messages_and_input_test [%s]: %s" % [str(row[0]), err])
			all_ok = false
	return all_ok
