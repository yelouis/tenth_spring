extends Node

# Item 125a (M186 Part A): BattleState ordered numeric event log proof suite.
# - Always runs synthetic unit cases (incl. CI without data cache) covering all 10 event
#   categories, F135 sleep-before-cant ordering, boost/cap/set/clear/invert, heal sources,
#   weather start/upkeep/end, and the state-change explanation invariant.
# - When the local data cache is ready, proves that AFTER EVERY DECISION of ALL 21 parity
#   fixtures AND a fresh 600-battle seeded random team batch, EVERY state change (active HP,
#   status, stat stages, volatiles, item, ability, form, side conditions, weather, terrain,
#   pseudo-weathers) has an event that explains it, every heal has a non-empty source, and
#   every continuing weather turn emits an upkeep event.

const StatsRef := preload("res://creatures/stats.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const ConditionsRef := preload("res://battle/conditions.gd")
const SideConditionsRef := preload("res://battle/side_conditions.gd")
const FieldConditionsRef := preload("res://battle/field_conditions.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const STAT_KEYS: Array[String] = ["atk", "def", "spa", "spd", "spe", "accuracy", "evasion"]
const MOVE_META_PATH: String = "res://config/battle_move_meta_gen8.json"
const ABILITY_META_PATH: String = "res://config/battle_ability_meta_gen8.json"
const ITEM_META_PATH: String = "res://config/battle_item_meta_gen8.json"
const RANDOM_BATCH_COUNT: int = 600
const RANDOM_BATCH_SEED: int = 202612501
const RANDOM_MAX_DECISIONS: int = 40

const PARITY_FIXTURES: Array[Array] = [
	["slice1", "res://tests/fixtures/battle_parity_gen8/slice1.json"],
	["slice2", "res://tests/fixtures/battle_parity_gen8/slice2.json"],
	["slice3a", "res://tests/fixtures/battle_parity_gen8/slice3a.json"],
	["slice3b", "res://tests/fixtures/battle_parity_gen8/slice3b.json"],
	["slice3c", "res://tests/fixtures/battle_parity_gen8/slice3c.json"],
	["slice4", "res://tests/fixtures/battle_parity_gen8/slice4.json"],
	["slice5a", "res://tests/fixtures/battle_parity_gen8/slice5a.json"],
	["slice5b1", "res://tests/fixtures/battle_parity_gen8/slice5b1.json"],
	["slice5b2", "res://tests/fixtures/battle_parity_gen8/slice5b2.json"],
	["fixes", "res://tests/fixtures/battle_parity_gen8/fixes.json"],
	["slice6a", "res://tests/fixtures/battle_parity_gen8/slice6a.json"],
	["slice6b", "res://tests/fixtures/battle_parity_gen8/slice6b.json"],
	["slice7", "res://tests/fixtures/battle_parity_gen8/slice7.json"],
	["slice8", "res://tests/fixtures/battle_parity_gen8/slice8.json"],
	["slice9", "res://tests/fixtures/battle_parity_gen8/slice9.json"],
	["fixes130", "res://tests/fixtures/battle_parity_gen8/fixes130.json"],
	["slice10a", "res://tests/fixtures/battle_parity_gen8/slice10a.json"],
	["slice10b", "res://tests/fixtures/battle_parity_gen8/slice10b.json"],
	["slice11a", "res://tests/fixtures/battle_parity_gen8/slice11a.json"],
	["slice11b", "res://tests/fixtures/battle_parity_gen8/slice11b.json"],
	["interactions", "res://tests/fixtures/battle_parity_gen8/interactions.json"],
	["fixes134", "res://tests/fixtures/battle_parity_gen8/fixes134.json"],
]

var _shared_ec: RefCounted = null
var _species_cfg: Dictionary = {}


func _get_shared_ec() -> RefCounted:
	if _shared_ec == null:
		_shared_ec = EventCoreRef.new()
		ConditionsRef.register_all(_shared_ec)
		SideConditionsRef.register_all(_shared_ec)
		FieldConditionsRef.register_all(_shared_ec)
		BattleActionsRef.register_move_handlers(_shared_ec)
	return _shared_ec


func _synth_species(dex: int) -> Dictionary:
	var c: Dictionary = _species_cfg.get(dex, {})
	return {
		"dex": dex,
		"pokemon_id": int(c.get("pokemon_id", dex)),
		"base_stats": {
			"hp": int(c.get("hp", 120)),
			"atk": int(c.get("atk", 90)),
			"def": int(c.get("def", 90)),
			"spa": int(c.get("spa", 90)),
			"spd": int(c.get("spd", 90)),
			"spe": int(c.get("spe", 80)),
		},
		"types": c.get("types", ["normal"]),
		"weight_hg": int(c.get("weight_hg", 400)),
		"abilities": c.get("abilities", [0]),
	}


func _synth_move(mid: int) -> Dictionary:
	var mv: Dictionary = {}
	match mid:
		14: mv = {"id": 14, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "self", "boosts": {"atk": 2}, "flags": []}
		19: mv = {"id": 19, "type": "flying", "damage_class": "physical", "power": 90, "accuracy": 95, "pp": 15, "priority": 0, "target": "normal", "flags": ["contact", "charge", "protect"]}
		32: mv = {"id": 32, "type": "normal", "damage_class": "physical", "power": 0, "accuracy": 30, "pp": 5, "priority": 0, "target": "normal", "ohko": true, "flags": ["contact", "protect"]}
		33: mv = {"id": 33, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"]}
		38: mv = {"id": 38, "type": "normal", "damage_class": "physical", "power": 120, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "recoil": [33, 100], "flags": ["contact", "protect"]}
		45: mv = {"id": 45, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 40, "priority": 0, "target": "allAdjacentFoes", "boosts": {"atk": -1}, "flags": ["protect", "sound"]}
		46: mv = {"id": 46, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": -6, "target": "normal", "force_switch": true, "flags": ["sound"]}
		50: mv = {"id": 50, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "volatile": "cond_50", "flags": ["protect"]}
		53: mv = {"id": 53, "type": "fire", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"]}
		63: mv = {"id": 63, "type": "normal", "damage_class": "special", "power": 150, "accuracy": 90, "pp": 5, "priority": 0, "target": "normal", "self": {"volatile": "must_recharge"}, "flags": ["protect", "recharge"]}
		73: mv = {"id": 73, "type": "grass", "damage_class": "status", "power": 0, "accuracy": 90, "pp": 10, "priority": 0, "target": "normal", "volatile": "cond_73", "flags": ["protect"]}
		89: mv = {"id": 89, "type": "ground", "damage_class": "physical", "power": 100, "accuracy": 100, "pp": 10, "priority": 0, "target": "allAdjacent", "flags": ["protect"]}
		95: mv = {"id": 95, "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "status": StatsRef.STATUS_SLP, "flags": ["protect"]}
		100: mv = {"id": 100, "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": -6, "target": "self", "self_switch": true, "flags": []}
		105: mv = {"id": 105, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "heal": [1, 2], "flags": ["heal"]}
		109: mv = {"id": 109, "type": "ghost", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "volatile": "confusion", "flags": ["protect"]}
		114: mv = {"id": 114, "type": "ice", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 30, "priority": 0, "target": "all", "flags": []}
		115: mv = {"id": 115, "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "allySide", "side_condition": "cond_115", "flags": []}
		144: mv = {"id": 144, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "normal", "flags": []}
		164: mv = {"id": 164, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "volatile": "cond_164", "flags": []}
		182: mv = {"id": 182, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 4, "target": "self", "volatile": "cond_182", "flags": []}
		187: mv = {"id": 187, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "self", "flags": []}
		191: mv = {"id": 191, "type": "ground", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foeSide", "side_condition": "cond_191", "flags": []}
		194: mv = {"id": 194, "type": "ghost", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "self", "volatile": "cond_194", "flags": []}
		202: mv = {"id": 202, "type": "grass", "damage_class": "special", "power": 75, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "drain": [1, 2], "flags": ["protect", "heal"]}
		203: mv = {"id": 203, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 4, "target": "self", "volatile": "cond_203", "flags": []}
		215: mv = {"id": 215, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "allyTeam", "flags": ["sound"]}
		220: mv = {"id": 220, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"]}
		240: mv = {"id": 240, "type": "water", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "all", "weather": 1, "flags": []}
		269: mv = {"id": 269, "type": "dark", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "volatile": "cond_269", "flags": ["protect"]}
		282: mv = {"id": 282, "type": "dark", "damage_class": "physical", "power": 65, "accuracy": 100, "pp": 20, "priority": 0, "target": "normal", "flags": ["contact", "protect"]}
		331: mv = {"id": 331, "type": "grass", "damage_class": "physical", "power": 25, "accuracy": 100, "pp": 30, "priority": 0, "target": "normal", "multihit": [2, 5], "flags": ["protect"]}
		356: mv = {"id": 356, "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": 0, "target": "all", "pseudo_weather": "cond_356", "flags": []}
		433: mv = {"id": 433, "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 5, "priority": -7, "target": "all", "pseudo_weather": "cond_433", "flags": []}
		446: mv = {"id": 446, "type": "rock", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "foeSide", "side_condition": "cond_446", "flags": []}
		576: mv = {"id": 576, "type": "dark", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "normal", "flags": ["protect"]}
		580: mv = {"id": 580, "type": "grass", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "all", "terrain": 2, "flags": []}
		_: mv = {"id": mid, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": []}
	mv["effect_type"] = "Move"
	if not mv.has("meta"):
		mv["meta"] = {"crit_rate": 0}
	return mv


func _make_synth_battle(pol: Dictionary = {}) -> RefCounted:
	var p: Dictionary = {
		"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 92, "speed_tie": 0,
		"sleep_turns": 3, "paralysis": "never", "thaw": "never",
		"confusion_turns": 3, "confusion_self_hit": "always", "multihit": 3,
	}
	for k in pol.keys():
		p[k] = pol[k]
	return BattleStateRef.new(BattleRandomRef.create_policy(p), AssetDBRef.DEFAULT_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"), _get_shared_ec())


# --- Core State-Change Explanation Invariant ---

static func _capture_state(battle: Object) -> Dictionary:
	var side_states: Array = []
	for s_idx in range(2):
		var s: Object = battle.get("sides")[s_idx]
		var act: Object = s.call("active_battler")
		var sc_raw: Dictionary = s.get("side_conditions")
		var sc_copy: Dictionary = {}
		for ck in sc_raw.keys():
			var st: Variant = sc_raw[ck]
			sc_copy[str(ck)] = int((st as Dictionary).get("layers", 1)) if st is Dictionary else 1
		var act_d: Dictionary = {}
		if act != null:
			var v_keys: Array[String] = []
			for vk in (act.get("volatiles") as Dictionary).keys():
				v_keys.append(str(vk))
			v_keys.sort()
			act_d = {
				"ref_id": act.get_instance_id(),
				"hp": int(act.get("hp")),
				"max_hp": int(act.get("max_hp")),
				"fainted": bool(act.get("fainted")),
				"status": int(act.get("status")),
				"boosts": (act.get("boosts") as Dictionary).duplicate(),
				"volatiles": v_keys,
				"item_id": int(act.get("item_id")),
				"ability_id": int(act.get("ability_id")),
				"pokemon_id": int(act.get("pokemon_id")),
				"effective_form": str(act.get("effective_form")),
			}
		side_states.append({"active": act_d, "sc": sc_copy})
	var fld: Object = battle.get("field")
	var pw_keys: Array[String] = []
	if fld != null:
		for pk in (fld.get("pseudo_weather") as Dictionary).keys():
			pw_keys.append(str(pk))
		pw_keys.sort()
	return {
		"turn": int(battle.get("turn")),
		"request_state": str(battle.get("request_state")),
		"ended": bool(battle.get("ended")),
		"sides": side_states,
		"weather_id": int(fld.get("weather_id")) if fld != null else 0,
		"weather_turns": int((fld.get("weather_state") as Dictionary).get("duration", 0)) if fld != null else 0,
		"terrain_id": int(fld.get("terrain_id")) if fld != null else 0,
		"pseudo_weather": pw_keys,
	}


static func _has_event(events: Array, pred: Callable) -> bool:
	for ev_v in events:
		if ev_v is Dictionary and bool(pred.call(ev_v)):
			return true
	return false


static func _ev_has_k_side(evs: Array, k: String, s_idx: int) -> bool:
	for ev_v in evs:
		if ev_v is Dictionary and str((ev_v as Dictionary).get("k", "")) == k and int((ev_v as Dictionary).get("side", -1)) == s_idx:
			return true
	return false


static func _ev_has_k_cond(evs: Array, k: String, cond: String, s_idx: int = -2) -> bool:
	for ev_v in evs:
		if ev_v is Dictionary:
			var e: Dictionary = ev_v
			if str(e.get("k", "")) == k and str(e.get("cond", "")) == cond and (s_idx == -2 or int(e.get("side", -1)) == s_idx):
				return true
	return false


static func _ev_has_field_phase(evs: Array, k: String, id_key: String, id_val: int, phase: String) -> bool:
	for ev_v in evs:
		if ev_v is Dictionary:
			var e: Dictionary = ev_v
			if str(e.get("k", "")) == k and int(e.get(id_key, 0)) == id_val and str(e.get("phase", "")) == phase:
				return true
	return false


static func _ev_explains_stat(evs: Array, s_idx: int, sk: String, vb: int, va: int) -> bool:
	for ev_v in evs:
		if not (ev_v is Dictionary):
			continue
		var e: Dictionary = ev_v
		var ek: String = str(e.get("k", ""))
		if ek == "clearallboost":
			return true
		if ek == "swapboost":
			if int(e.get("side", -1)) == s_idx or int(e.get("target_side", -1)) == s_idx:
				return true
			continue
		if int(e.get("side", -1)) != s_idx:
			continue
		if va > vb and ek == "boost" and str(e.get("stat", "")) == sk and int(e.get("amount", 0)) > 0:
			return true
		if va < vb and ek == "unboost" and str(e.get("stat", "")) == sk and int(e.get("amount", 0)) > 0:
			return true
		if ek == "setboost" and str(e.get("stat", "")) == sk:
			return true
		if ek in ["copyboost", "clearboost", "clearnegativeboost", "clearpositiveboost", "invertboost", "transformed"]:
			return true
	return false


static func _check_decision_invariants(before: Dictionary, after: Dictionary, events: Variant, ctx: String) -> String:
	if not (events is Array):
		return "%s: missing events array in make_choices result" % ctx
	var evs: Array = events
	# Validate every event entry + require non-empty "from" on every heal (Falsifier 2)
	for i in range(evs.size()):
		if not (evs[i] is Dictionary):
			return "%s: event[%d] is not a Dictionary" % [ctx, i]
		var ev: Dictionary = evs[i]
		var k: String = str(ev.get("k", ""))
		if k == "":
			return "%s: event[%d] missing kind 'k'" % [ctx, i]
		if k == "heal" and str(ev.get("from", "")).strip_edges() == "":
			return "%s: heal event[%d] missing heal source 'from': %s" % [ctx, i, str(ev)]

	# Weather upkeep invariant (Falsifier 3): if weather's residual ticked and weather persisted, upkeep must be logged
	var w_before: int = int(before["weather_id"])
	var w_after: int = int(after["weather_id"])
	var wt_before: int = int(before["weather_turns"])
	var wt_after: int = int(after["weather_turns"])
	var weather_ticked: bool = (w_before > 0 and w_after == w_before and wt_after < wt_before) \
		or (w_after > 0 and w_before == 0 and str(before["request_state"]) == "move" and int(after["turn"]) > int(before["turn"]))
	if weather_ticked and not bool(after["ended"]):
		if not _ev_has_field_phase(evs, "weather", "weather_id", w_after, "upkeep"):
			return "%s: weather %d persisted across turn without weather upkeep event" % [ctx, w_after]

	# Field weather change
	if w_after != w_before:
		if w_after > 0:
			if not _ev_has_field_phase(evs, "weather", "weather_id", w_after, "start"):
				return "%s: weather changed %d -> %d without weather start event" % [ctx, w_before, w_after]
		else:
			if not _ev_has_field_phase(evs, "weather", "weather_id", w_before, "end"):
				return "%s: weather cleared %d -> 0 without weather end event" % [ctx, w_before]

	# Field terrain change
	var t_before: int = int(before["terrain_id"])
	var t_after: int = int(after["terrain_id"])
	if t_after != t_before:
		if t_after > 0:
			if not _ev_has_field_phase(evs, "terrain", "terrain_id", t_after, "start"):
				return "%s: terrain changed %d -> %d without terrain start event" % [ctx, t_before, t_after]
		else:
			if not _ev_has_field_phase(evs, "terrain", "terrain_id", t_before, "end"):
				return "%s: terrain cleared %d -> 0 without terrain end event" % [ctx, t_before]

	# Field pseudo-weather changes
	var pw_b: Array = before["pseudo_weather"]
	var pw_a: Array = after["pseudo_weather"]
	for pk in pw_a:
		if not pw_b.has(pk) and not _ev_has_k_cond(evs, "fieldstart", str(pk)):
			return "%s: pseudo_weather added '%s' without fieldstart event" % [ctx, str(pk)]
	for pk in pw_b:
		if not pw_a.has(pk) and not _ev_has_k_cond(evs, "fieldend", str(pk)):
			return "%s: pseudo_weather removed '%s' without fieldend event" % [ctx, str(pk)]

	# Per-side & per-active checks
	for s_idx in range(2):
		var sb: Dictionary = before["sides"][s_idx]
		var sa: Dictionary = after["sides"][s_idx]
		# Side conditions added / layered / removed
		var sc_b: Dictionary = sb["sc"]
		var sc_a: Dictionary = sa["sc"]
		for ck in sc_a.keys():
			if (not sc_b.has(ck) or int(sc_a[ck]) > int(sc_b[ck])) and not _ev_has_k_cond(evs, "sidestart", str(ck), s_idx):
				return "%s: side %d side_condition '%s' added/layered without sidestart event" % [ctx, s_idx, str(ck)]
		for ck in sc_b.keys():
			if not sc_a.has(ck) and not _ev_has_k_cond(evs, "sideend", str(ck), s_idx):
				return "%s: side %d side_condition '%s' removed without sideend event" % [ctx, s_idx, str(ck)]

		var ab: Dictionary = sb["active"]
		var aa: Dictionary = sa["active"]
		if ab.is_empty() or aa.is_empty():
			continue
		var had_switch_ev: bool = _ev_has_k_side(evs, "switch", s_idx) or _ev_has_k_side(evs, "drag", s_idx)
		if int(ab["ref_id"]) != int(aa["ref_id"]):
			if not had_switch_ev:
				return "%s: side %d active battler switched without switch/drag event" % [ctx, s_idx]
			continue

		var fainted_now: bool = (not bool(ab["fainted"])) and bool(aa["fainted"])
		if fainted_now and not _ev_has_k_side(evs, "faint", s_idx):
			return "%s: side %d active fainted without faint event" % [ctx, s_idx]

		# HP changes
		var hp_b: int = int(ab["hp"])
		var hp_a: int = int(aa["hp"])
		if hp_a < hp_b:
			if not (_ev_has_k_side(evs, "damage", s_idx) or _ev_has_k_side(evs, "sethp", s_idx) or (fainted_now and _ev_has_k_side(evs, "faint", s_idx))):
				return "%s: side %d hp dropped %d -> %d without damage/sethp event" % [ctx, s_idx, hp_b, hp_a]
		elif hp_a > hp_b:
			var ok_heal: bool = _ev_has_k_side(evs, "sethp", s_idx)
			if not ok_heal:
				for ev_v in evs:
					if ev_v is Dictionary:
						var e: Dictionary = ev_v
						if str(e.get("k", "")) == "heal" and int(e.get("side", -1)) == s_idx and str(e.get("from", "")) != "":
							ok_heal = true
							break
			if not ok_heal:
				return "%s: side %d hp increased %d -> %d without heal/sethp event" % [ctx, s_idx, hp_b, hp_a]

		# Status changes (ignore STATUS_FNT=7 when fainted)
		var st_b: int = int(ab["status"])
		var st_a: int = int(aa["status"])
		if st_a != st_b and not (bool(aa["fainted"]) and st_a == StatsRef.STATUS_FNT):
			if st_a >= 1 and st_a <= 6:
				var ok_st: bool = false
				for ev_v in evs:
					if ev_v is Dictionary and str((ev_v as Dictionary).get("k", "")) == "status" and int((ev_v as Dictionary).get("side", -1)) == s_idx and int((ev_v as Dictionary).get("status", 0)) == st_a:
						ok_st = true
						break
				if not ok_st:
					return "%s: side %d status changed %d -> %d without status event" % [ctx, s_idx, st_b, st_a]
			elif st_a == 0 and st_b >= 1 and st_b <= 6:
				var ok_cu: bool = _ev_has_k_side(evs, "cureteam", s_idx)
				if not ok_cu:
					for ev_v in evs:
						if ev_v is Dictionary and str((ev_v as Dictionary).get("k", "")) == "curestatus" and int((ev_v as Dictionary).get("side", -1)) == s_idx and int((ev_v as Dictionary).get("status", 0)) == st_b:
							ok_cu = true
							break
				if not ok_cu:
					return "%s: side %d status cured %d -> 0 without curestatus/cureteam event" % [ctx, s_idx, st_b]

		# Skip fainted-wipe or round-trip switch+drag checks (clear_volatile runs on faint/switch_out)
		if bool(aa["fainted"]) or had_switch_ev:
			continue

		# Stat stage changes (Falsifier 1 target!)
		var bb: Dictionary = ab["boosts"]
		var ba: Dictionary = aa["boosts"]
		for sk in STAT_KEYS:
			var vb: int = int(bb.get(sk, 0))
			var va: int = int(ba.get(sk, 0))
			if va != vb and not _ev_explains_stat(evs, s_idx, sk, vb, va):
				return "%s: side %d boosts.%s changed %d -> %d without boost/stat event" % [ctx, s_idx, sk, vb, va]

		# Volatile changes
		var vb_list: Array = ab["volatiles"]
		var va_list: Array = aa["volatiles"]
		for vk in va_list:
			if not vb_list.has(vk):
				var vks: String = str(vk)
				var ok_va: bool = _ev_has_k_cond(evs, "start", vks, s_idx) or (vks == "must_recharge" and _ev_has_k_side(evs, "mustrecharge", s_idx))
				if not ok_va:
					return "%s: side %d volatile added '%s' without start event" % [ctx, s_idx, vks]
		for vk in vb_list:
			if not va_list.has(vk):
				var vks: String = str(vk)
				var ok_vr: bool = _ev_has_k_cond(evs, "end", vks, s_idx)
				if not ok_vr and vks == "must_recharge":
					for ev_v in evs:
						if ev_v is Dictionary and str((ev_v as Dictionary).get("k", "")) == "cant" and int((ev_v as Dictionary).get("side", -1)) == s_idx and str((ev_v as Dictionary).get("reason", "")) == "must_recharge":
							ok_vr = true
							break
				if not ok_vr:
					return "%s: side %d volatile removed '%s' without end event" % [ctx, s_idx, vks]

		# Item changes
		var it_b: int = int(ab["item_id"])
		var it_a: int = int(aa["item_id"])
		if it_a != it_b:
			if it_a == 0 and it_b > 0:
				var ok_ei: bool = false
				for ev_v in evs:
					if ev_v is Dictionary and str((ev_v as Dictionary).get("k", "")) == "enditem" and int((ev_v as Dictionary).get("side", -1)) == s_idx and int((ev_v as Dictionary).get("item_id", 0)) == it_b:
						ok_ei = true
						break
				if not ok_ei:
					return "%s: side %d item lost %d -> 0 without enditem event" % [ctx, s_idx, it_b]
			elif it_a > 0:
				var ok_it: bool = false
				for ev_v in evs:
					if ev_v is Dictionary and str((ev_v as Dictionary).get("k", "")) == "item" and int((ev_v as Dictionary).get("side", -1)) == s_idx and int((ev_v as Dictionary).get("item_id", 0)) == it_a:
						ok_it = true
						break
				if not ok_it:
					return "%s: side %d item changed %d -> %d without item event" % [ctx, s_idx, it_b, it_a]

		# Ability changes
		var ab_b: int = int(ab["ability_id"])
		var ab_a: int = int(aa["ability_id"])
		if ab_a != ab_b:
			var ok_ab: bool = _ev_has_k_side(evs, "transformed", s_idx) or _ev_has_k_side(evs, "mega", s_idx) or _ev_has_k_side(evs, "formechange", s_idx)
			if not ok_ab:
				for ev_v in evs:
					if ev_v is Dictionary and str((ev_v as Dictionary).get("k", "")) == "ability" and int((ev_v as Dictionary).get("side", -1)) == s_idx and int((ev_v as Dictionary).get("ability_id", -1)) == ab_a:
						ok_ab = true
						break
			if not ok_ab:
				return "%s: side %d ability changed %d -> %d without ability/transformed event" % [ctx, s_idx, ab_b, ab_a]

		# Form changes
		if int(ab["pokemon_id"]) != int(aa["pokemon_id"]) or str(ab["effective_form"]) != str(aa["effective_form"]):
			if not (_ev_has_k_side(evs, "mega", s_idx) or _ev_has_k_side(evs, "formechange", s_idx) or _ev_has_k_side(evs, "transformed", s_idx)):
				return "%s: side %d form changed %d/%s -> %d/%s without mega/formechange/transformed event" % [ctx, s_idx, int(ab["pokemon_id"]), str(ab["effective_form"]), int(aa["pokemon_id"]), str(aa["effective_form"])]
	return ""


func _step_and_check(battle: Object, c0: String, c1: String, ctx: String) -> Dictionary:
	var before := _capture_state(battle)
	var snap: Dictionary = battle.call("make_choices", c0, c1)
	if not bool(snap.get("ok", false)):
		return {"err": "%s: make_choices refused: %s" % [ctx, str(snap)], "snap": snap}
	var after := _capture_state(battle)
	var err := _check_decision_invariants(before, after, snap.get("events", null), ctx)
	return {"err": err, "snap": snap}


func _find_idx(events: Array, pred: Callable) -> int:
	for i in range(events.size()):
		if events[i] is Dictionary and bool(pred.call(events[i])):
			return i
	return -1


# --- Always-on Synthetic Cases (CI + Mac) ---

func _case_f135_sleep_ordering_and_clearing() -> String:
	_species_cfg = {9701: {"spe": 120}, 9702: {"spe": 50}}
	var b := _make_synth_battle()
	b.setup_sides([{"dex": 9701, "level": 50, "moves": [95, 33]}], [{"dex": 9702, "level": 50, "moves": [33]}])
	var r1 := _step_and_check(b, "move 1", "move 1", "f135_sleep_t1")
	if r1["err"] != "":
		return r1["err"]
	var evs: Array = r1["snap"]["events"]
	var i_mv := _find_idx(evs, func(e): return str(e.get("k", "")) == "move" and int(e.get("move_id", 0)) == 95)
	var i_st := _find_idx(evs, func(e): return str(e.get("k", "")) == "status" and int(e.get("side", -1)) == 1 and int(e.get("status", 0)) == StatsRef.STATUS_SLP)
	var i_cant := _find_idx(evs, func(e): return str(e.get("k", "")) == "cant" and int(e.get("side", -1)) == 1 and str(e.get("reason", "")) == "status:2")
	if i_mv < 0 or i_st < 0 or i_cant < 0:
		return "f135_sleep_t1 missing move/status/cant: %s" % str(evs)
	if not (i_mv < i_st and i_st < i_cant):
		return "f135_sleep_t1 wrong order move=%d status=%d cant=%d" % [i_mv, i_st, i_cant]
	# Next decision must clear previous turn's events
	var r2 := _step_and_check(b, "pass", "pass", "f135_clear_t2")
	if r2["err"] != "":
		return r2["err"]
	if not (r2["snap"]["events"] as Array).is_empty():
		return "f135_clear_t2 expected empty events on pass/pass, got %s" % str(r2["snap"]["events"])
	return ""


func _case_boosts_caps_set_clear_invert() -> String:
	_species_cfg = {9701: {"spe": 120}, 9702: {"spe": 50}}
	var b := _make_synth_battle()
	b.setup_sides(
		[{"dex": 9701, "level": 50, "moves": [14, 187, 576, 114]}],
		[{"dex": 9702, "level": 50, "moves": [45, 14]}]
	)
	for t in range(3):
		var r := _step_and_check(b, "move 1", "pass", "boost_t%d" % (t + 1))
		if r["err"] != "":
			return r["err"]
		var evs: Array = r["snap"]["events"]
		if not _has_event(evs, func(e): return str(e.get("k", "")) == "boost" and int(e.get("side", -1)) == 0 and str(e.get("stat", "")) == "atk" and int(e.get("amount", 0)) == 2):
			return "boost_t%d missing +2 atk boost: %s" % [t + 1, str(evs)]
	# 4th use at +6 -> amount 0 ("won't go any higher")
	var r_cap := _step_and_check(b, "move 1", "move 1", "boost_cap")
	if r_cap["err"] != "":
		return r_cap["err"]
	var ev_cap: Array = r_cap["snap"]["events"]
	if not _has_event(ev_cap, func(e): return str(e.get("k", "")) == "boost" and int(e.get("side", -1)) == 0 and str(e.get("stat", "")) == "atk" and int(e.get("amount", -1)) == 0):
		return "boost_cap missing amount=0 boost: %s" % str(ev_cap)
	if not _has_event(ev_cap, func(e): return str(e.get("k", "")) == "unboost" and int(e.get("side", -1)) == 0 and str(e.get("stat", "")) == "atk" and int(e.get("amount", 0)) == 1):
		return "boost_cap missing -1 atk unboost: %s" % str(ev_cap)
	# Invert + clearall
	var r_inv := _step_and_check(b, "move 3", "move 2", "boost_invert_prep")
	if r_inv["err"] != "":
		return r_inv["err"]
	var r_inv2 := _step_and_check(b, "move 3", "pass", "boost_invert")
	if r_inv2["err"] != "":
		return r_inv2["err"]
	if not _has_event(r_inv2["snap"]["events"], func(e): return str(e.get("k", "")) == "invertboost" and int(e.get("side", -1)) == 1):
		return "boost_invert missing invertboost: %s" % str(r_inv2["snap"]["events"])
	var r_clr := _step_and_check(b, "move 4", "pass", "boost_clearall")
	if r_clr["err"] != "":
		return r_clr["err"]
	if not _has_event(r_clr["snap"]["events"], func(e): return str(e.get("k", "")) == "clearallboost"):
		return "boost_clearall missing clearallboost: %s" % str(r_clr["snap"]["events"])
	# Move #187 setboost
	var r_bd := _step_and_check(b, "move 2", "pass", "boost_setboost")
	if r_bd["err"] != "":
		return r_bd["err"]
	if not _has_event(r_bd["snap"]["events"], func(e): return str(e.get("k", "")) == "setboost" and int(e.get("side", -1)) == 0 and int(e.get("stage", 0)) == 6 and str(e.get("from", "")) == "move:187"):
		return "boost_setboost missing move:187 setboost: %s" % str(r_bd["snap"]["events"])
	return ""


func _case_heals_sources_and_sethp() -> String:
	_species_cfg = {9701: {"hp": 160, "spe": 120}, 9702: {"hp": 160, "spe": 50}}
	var b := _make_synth_battle()
	b.setup_sides(
		[
			{"dex": 9701, "level": 50, "item_id": 211, "ability_id": 144, "start_hp": 100, "moves": [202, 105, 220, 33]},
			{"dex": 9701, "level": 50, "moves": [33]},
		],
		[{"dex": 9702, "level": 50, "moves": [33]}]
	)
	# T1: Drain (#202) + end-of-turn heal item (item:211)
	var r1 := _step_and_check(b, "move 1", "pass", "heal_drain_item211")
	if r1["err"] != "":
		return r1["err"]
	var e1: Array = r1["snap"]["events"]
	if not _has_event(e1, func(e): return str(e.get("k", "")) == "heal" and str(e.get("from", "")) == "drain"):
		return "heal_drain_item211 missing drain heal: %s" % str(e1)
	if not _has_event(e1, func(e): return str(e.get("k", "")) == "heal" and str(e.get("from", "")) == "item:211"):
		return "heal_drain_item211 missing item:211 heal: %s" % str(e1)
	# T2: Direct heal move (#105)
	(b.sides[0].active_battler() as Object).set("hp", 60)
	var r2 := _step_and_check(b, "move 2", "pass", "heal_move105")
	if r2["err"] != "":
		return r2["err"]
	if not _has_event(r2["snap"]["events"], func(e): return str(e.get("k", "")) == "heal" and str(e.get("from", "")) == "move:105"):
		return "heal_move105 missing move:105 heal: %s" % str(r2["snap"]["events"])
	# T3: HP-averaging move (#220) -> sethp
	(b.sides[0].active_battler() as Object).set("hp", 40)
	var r3 := _step_and_check(b, "move 3", "pass", "heal_sethp220")
	if r3["err"] != "":
		return r3["err"]
	if not _has_event(r3["snap"]["events"], func(e): return str(e.get("k", "")) == "sethp" and str(e.get("from", "")) == "move:220"):
		return "heal_sethp220 missing move:220 sethp: %s" % str(r3["snap"]["events"])
	# T4: Switch out with switch-heal ability (ability:144)
	(b.sides[0].active_battler() as Object).set("hp", 60)
	var r4 := _step_and_check(b, "switch 2", "pass", "heal_ability144")
	if r4["err"] != "":
		return r4["err"]
	if not _has_event(r4["snap"]["events"], func(e): return str(e.get("k", "")) == "heal" and str(e.get("from", "")) == "ability:144"):
		return "heal_ability144 missing ability:144 heal: %s" % str(r4["snap"]["events"])
	return ""


func _case_weather_upkeep_terrain_rooms_sides() -> String:
	_species_cfg = {9701: {"hp": 160, "spe": 120}, 9702: {"hp": 160, "spe": 50}}
	var b := _make_synth_battle()
	b.setup_sides(
		[{"dex": 9701, "level": 50, "moves": [240, 580, 433, 356]}],
		[{"dex": 9702, "level": 50, "moves": [115, 191, 446]}]
	)
	var r1 := _step_and_check(b, "move 1", "move 1", "field_t1")
	if r1["err"] != "":
		return r1["err"]
	var e1: Array = r1["snap"]["events"]
	if not _has_event(e1, func(e): return str(e.get("k", "")) == "weather" and int(e.get("weather_id", 0)) == 1 and str(e.get("phase", "")) == "start"):
		return "field_t1 missing weather start: %s" % str(e1)
	if not _has_event(e1, func(e): return str(e.get("k", "")) == "weather" and int(e.get("weather_id", 0)) == 1 and str(e.get("phase", "")) == "upkeep"):
		return "field_t1 missing weather upkeep: %s" % str(e1)
	if not _has_event(e1, func(e): return str(e.get("k", "")) == "sidestart" and int(e.get("side", -1)) == 1 and str(e.get("cond", "")) == "cond_115"):
		return "field_t1 missing sidestart cond_115: %s" % str(e1)
	# T2: Terrain #2 + side hazard cond_191 layer 1
	var r2 := _step_and_check(b, "move 2", "move 2", "field_t2")
	if r2["err"] != "":
		return r2["err"]
	if not _has_event(r2["snap"]["events"], func(e): return str(e.get("k", "")) == "terrain" and int(e.get("terrain_id", 0)) == 2 and str(e.get("phase", "")) == "start"):
		return "field_t2 missing terrain start: %s" % str(r2["snap"]["events"])
	# T3: Pseudo-weather cond_433 + cond_191 layer 2
	var r3 := _step_and_check(b, "move 3", "move 2", "field_t3")
	if r3["err"] != "":
		return r3["err"]
	if not _has_event(r3["snap"]["events"], func(e): return str(e.get("k", "")) == "fieldstart" and str(e.get("cond", "")) == "cond_433"):
		return "field_t3 missing fieldstart cond_433: %s" % str(r3["snap"]["events"])
	# T4: Pseudo-weather cond_356 + side hazard cond_446
	var r4 := _step_and_check(b, "move 4", "move 3", "field_t4")
	if r4["err"] != "":
		return r4["err"]
	# T5: Weather 1 & cond_115 expire
	var r5 := _step_and_check(b, "pass", "pass", "field_t5")
	if r5["err"] != "":
		return r5["err"]
	if not _has_event(r5["snap"]["events"], func(e): return str(e.get("k", "")) == "weather" and int(e.get("weather_id", 0)) == 1 and str(e.get("phase", "")) == "end"):
		return "field_t5 missing weather end: %s" % str(r5["snap"]["events"])
	if not _has_event(r5["snap"]["events"], func(e): return str(e.get("k", "")) == "sideend" and int(e.get("side", -1)) == 1 and str(e.get("cond", "")) == "cond_115"):
		return "field_t5 missing sideend cond_115: %s" % str(r5["snap"]["events"])
	return ""


func _case_all_remaining_categories() -> String:
	# Immunity ability:26, cond_182 block, cond_164 decoy hit/break, confusion self-hit,
	# item removal (#282), switch-in ability:22, two-turn prepare (#19), wild run & bag item #17
	_species_cfg = {
		9701: {"hp": 160, "spe": 120, "types": ["normal"]},
		9702: {"hp": 160, "spe": 50, "types": ["grass"]},
	}
	var b := _make_synth_battle({"crit_mode": "always"})
	b.setup_sides(
		[{"dex": 9701, "level": 50, "ability_id": 22, "moves": [89, 53, 331, 19]}],
		[{"dex": 9702, "level": 50, "ability_id": 26, "item_id": 211, "moves": [182, 164, 109, 282]}]
	)
	# Switch-in ability:22 logged during setup_sides
	var init_evs: Variant = b.get("events")
	if not (init_evs is Array) or not _has_event(init_evs as Array, func(e): return str(e.get("k", "")) == "ability" and int(e.get("ability_id", 0)) == 22):
		return "setup_sides missing ability:22 event: %s" % str(init_evs)
	# T1: Protected (#182)
	var r1 := _step_and_check(b, "move 2", "move 1", "cat_protect")
	if r1["err"] != "":
		return r1["err"]
	if not _has_event(r1["snap"]["events"], func(e): return str(e.get("k", "")) == "protected" and int(e.get("side", -1)) == 1):
		return "cat_protect missing protected event: %s" % str(r1["snap"]["events"])
	# T2: Ground immunity (ability #26 vs move #89) + decoy (#164)
	var r2 := _step_and_check(b, "move 1", "move 2", "cat_ab26_decoy")
	if r2["err"] != "":
		return r2["err"]
	var e2: Array = r2["snap"]["events"]
	if not _has_event(e2, func(e): return str(e.get("k", "")) == "immune" and int(e.get("side", -1)) == 1 and str(e.get("from", "")) == "ability:26"):
		return "cat_ab26_decoy missing ability:26 immune event: %s" % str(e2)
	if not _has_event(e2, func(e): return str(e.get("k", "")) == "start" and int(e.get("side", -1)) == 1 and str(e.get("cond", "")) == "cond_164"):
		return "cat_ab26_decoy missing cond_164 start event: %s" % str(e2)
	# T3: Fire move (#53) hits & breaks cond_164 + supereffective + crit + confusion move (#109)
	var r3 := _step_and_check(b, "move 2", "move 3", "cat_decoy_hit_confuse")
	if r3["err"] != "":
		return r3["err"]
	var e3: Array = r3["snap"]["events"]
	if not _has_event(e3, func(e): return str(e.get("k", "")) == "supereffective") or not _has_event(e3, func(e): return str(e.get("k", "")) == "crit"):
		return "cat_decoy_hit_confuse missing supereffective/crit: %s" % str(e3)
	if not _has_event(e3, func(e): return str(e.get("k", "")) == "end" and str(e.get("cond", "")) == "cond_164"):
		return "cat_decoy_hit_confuse missing cond_164 break end: %s" % str(e3)
	# T4: Confusion self-hit + item-removing move (#282)
	var r4 := _step_and_check(b, "move 3", "move 4", "cat_confusion_self")
	if r4["err"] != "":
		return r4["err"]
	var e4: Array = r4["snap"]["events"]
	if not _has_event(e4, func(e): return str(e.get("k", "")) == "cant" and str(e.get("reason", "")) == "confusion") \
		or not _has_event(e4, func(e): return str(e.get("k", "")) == "damage" and str(e.get("from", "")) == "confusion"):
		return "cat_confusion_self missing confusion cant/damage: %s" % str(e4)
	# T5: Wild battle run + bag item #17 + two-turn move (#19)
	var bw := _make_synth_battle()
	bw.is_wild = true
	bw.can_flee = true
	bw.setup_sides([{"dex": 9701, "level": 50, "start_hp": 100, "moves": [19, 63, 331, 46]}], [{"dex": 9702, "level": 50, "moves": [33]}])
	var rb1 := _step_and_check(bw, "bag 17 1", "pass", "cat_bag_item17")
	if rb1["err"] != "":
		return rb1["err"]
	if not _has_event(rb1["snap"]["events"], func(e): return str(e.get("k", "")) == "bag" and int(e.get("item_id", 0)) == 17):
		return "cat_bag_item17 missing bag event: %s" % str(rb1["snap"]["events"])
	var rb2 := _step_and_check(bw, "move 1", "pass", "cat_two_turn_prepare")
	if rb2["err"] != "":
		return rb2["err"]
	if not _has_event(rb2["snap"]["events"], func(e): return str(e.get("k", "")) == "prepare" and int(e.get("move_id", 0)) == 19):
		return "cat_two_turn_prepare missing prepare event: %s" % str(rb2["snap"]["events"])
	var rb3 := _step_and_check(bw, "move 1", "pass", "cat_two_turn_hit")
	if rb3["err"] != "":
		return rb3["err"]
	var rb4 := _step_and_check(bw, "run", "pass", "cat_wild_run")
	if rb4["err"] != "":
		return rb4["err"]
	if not _has_event(rb4["snap"]["events"], func(e): return str(e.get("k", "")) == "run" and bool(e.get("escaped", false))):
		return "cat_wild_run missing run event: %s" % str(rb4["snap"]["events"])
	return ""


# --- Data-Pack Full Proof: All 21 Parity Fixtures ---

func _case_all_21_parity_fixtures() -> Dictionary:
	var ec := _get_shared_ec()
	var total_scenarios: int = 0
	var total_decisions: int = 0
	var total_events: int = 0
	for pair in PARITY_FIXTURES:
		var label: String = str(pair[0])
		var path: String = str(pair[1])
		var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (doc is Dictionary):
			return {"err": "invalid fixture JSON: %s" % path}
		var schema_ver: int = int((doc as Dictionary).get("schema_version", 2))
		var seq_mode: bool = schema_ver >= 4
		var scenarios: Array = (doc as Dictionary).get("scenarios", [])
		for sc_v in scenarios:
			var sc: Dictionary = sc_v
			var sc_id: int = int(sc.get("id", 0))
			var rng: RefCounted = BattleRandomRef.create_sequence(sc.get("draws", []), int(sc.get("tie_pref", 0))) if seq_mode else BattleRandomRef.create_policy(sc.get("policy", {}))
			var battle := BattleStateRef.new(rng, AssetDBRef.DEFAULT_CACHE_DIR, Callable(), Callable(), ec)
			var sides_cfg: Array = sc.get("sides", [[], []])
			battle.setup_sides(sides_cfg[0], sides_cfg[1])
			var steps: Array = sc.get("decisions", []) if seq_mode else sc.get("turns", [])
			var expected_steps: Array = sc.get("expected_decisions", []) if seq_mode else sc.get("expected_turns", [])
			for t_idx in range(expected_steps.size()):
				var ch: Array = steps[t_idx]
				var ctx := "parity:%s#%d dec %d" % [label, sc_id, t_idx + 1]
				var r := _step_and_check(battle, str(ch[0]), str(ch[1]), ctx)
				if r["err"] != "":
					return {"err": r["err"]}
				total_decisions += 1
				total_events += (r["snap"]["events"] as Array).size()
			total_scenarios += 1
		scenarios = []
		doc = null
	return {"err": "", "scenarios": total_scenarios, "decisions": total_decisions, "events": total_events}


# --- Data-Pack Full Proof: Fresh 600-Battle Seeded Random Team Batch ---

static func _load_json_keys_as_ints(path: String, top_key: String) -> Array[int]:
	var out: Array[int] = []
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if doc is Dictionary and (doc as Dictionary).get(top_key, null) is Dictionary:
		for k in ((doc as Dictionary)[top_key] as Dictionary).keys():
			if str(k).is_valid_int():
				out.append(int(k))
	out.sort()
	return out


static func _pick_legal_choice(battle: Object, side_idx: int, rng: RandomNumberGenerator) -> String:
	var s: Object = battle.get("sides")[side_idx]
	var s_req: String = str(s.get("request_state"))
	if s_req == "":
		return "pass"
	var pkmn: Object = s.call("active_battler")
	if pkmn == null:
		return "pass"
	if s_req == "switch":
		var pokes: Array = s.get("pokemon")
		var sw_slots: Array[int] = []
		for i in range(1, pokes.size()):
			if not bool((pokes[i] as Object).get("fainted")):
				sw_slots.append(i + 1)
		if sw_slots.is_empty():
			return "pass"
		return "switch %d" % sw_slots[rng.randi_range(0, sw_slots.size() - 1)]
	var locked: Variant = pkmn.call("get_locked_move")
	if locked != null:
		return "move 1"
	# 15% switch chance if legal
	if not bool(pkmn.get("trapped")) and rng.randf() < 0.15:
		var pokes: Array = s.get("pokemon")
		var sw_slots: Array[int] = []
		for i in range(1, pokes.size()):
			if not bool((pokes[i] as Object).get("fainted")):
				sw_slots.append(i + 1)
		if not sw_slots.is_empty():
			return "switch %d" % sw_slots[rng.randi_range(0, sw_slots.size() - 1)]
	var moves_arr: Array = pkmn.get("moves")
	var legal_slots: Array[int] = []
	for i in range(moves_arr.size()):
		var ms: Dictionary = moves_arr[i]
		if int(ms.get("pp", 0)) > 0 and not bool(ms.get("disabled", false)):
			legal_slots.append(i + 1)
	if legal_slots.is_empty():
		return "move 1"
	var chosen_slot: int = legal_slots[rng.randi_range(0, legal_slots.size() - 1)]
	var can_mega: bool = int(battle.call("can_mega_evo", pkmn)) > 0
	return "move %d mega" % chosen_slot if (can_mega and rng.randf() < 0.75) else "move %d" % chosen_slot


func _case_random_600_battles() -> Dictionary:
	var ec := _get_shared_ec()
	var move_ids := _load_json_keys_as_ints(MOVE_META_PATH, "moves")
	var ab_ids := _load_json_keys_as_ints(ABILITY_META_PATH, "abilities")
	var item_ids := _load_json_keys_as_ints(ITEM_META_PATH, "items")
	if move_ids.is_empty() or ab_ids.is_empty() or item_ids.is_empty():
		return {"err": "random600: failed to load move/ability/item meta tables"}
	var g := RandomNumberGenerator.new()
	g.seed = RANDOM_BATCH_SEED
	var total_decisions: int = 0
	var total_events: int = 0
	for b_idx in range(RANDOM_BATCH_COUNT):
		var sides_cfg: Array = [[], []]
		for s_idx in range(2):
			var team_n: int = g.randi_range(1, 6)
			for _m in range(team_n):
				var dex: int = g.randi_range(1, 905)
				var sp: Dictionary = AssetDBRef.species(dex)
				var sp_abs: Array = sp.get("abilities", [])
				var aid: int = int(sp_abs[0]) if (not sp_abs.is_empty() and g.randf() < 0.4) else ab_ids[g.randi_range(0, ab_ids.size() - 1)]
				var iid: int = item_ids[g.randi_range(0, item_ids.size() - 1)] if g.randf() < 0.7 else 0
				var mvs: Array[int] = []
				while mvs.size() < 4:
					var mid: int = move_ids[g.randi_range(0, move_ids.size() - 1)]
					if not mvs.has(mid):
						mvs.append(mid)
				sides_cfg[s_idx].append({
					"dex": dex,
					"level": g.randi_range(35, 100),
					"ability_id": aid,
					"item_id": iid,
					"gender": g.randi_range(1, 2),
					"moves": mvs,
				})
		var brng := BattleRandomRef.create_seeded(RANDOM_BATCH_SEED + b_idx * 31 + 7)
		var battle := BattleStateRef.new(brng, AssetDBRef.DEFAULT_CACHE_DIR, Callable(), Callable(), ec)
		battle.setup_sides(sides_cfg[0], sides_cfg[1])
		var dec: int = 0
		while not bool(battle.get("ended")) and dec < RANDOM_MAX_DECISIONS:
			dec += 1
			var c0 := _pick_legal_choice(battle, 0, g)
			var c1 := _pick_legal_choice(battle, 1, g)
			var ctx := "random600#%d dec %d (%s | %s)" % [b_idx + 1, dec, c0, c1]
			var r := _step_and_check(battle, c0, c1, ctx)
			if r["err"] != "":
				return {"err": r["err"]}
			total_decisions += 1
			total_events += (r["snap"]["events"] as Array).size()
	return {"err": "", "battles": RANDOM_BATCH_COUNT, "decisions": total_decisions, "events": total_events}


func run_test() -> bool:
	var cases: Array = [
		["f135_sleep_order", Callable(self, "_case_f135_sleep_ordering_and_clearing")],
		["boosts_caps_set_clear_invert", Callable(self, "_case_boosts_caps_set_clear_invert")],
		["heals_sources_and_sethp", Callable(self, "_case_heals_sources_and_sethp")],
		["weather_upkeep_terrain_rooms_sides", Callable(self, "_case_weather_upkeep_terrain_rooms_sides")],
		["all_remaining_categories", Callable(self, "_case_all_remaining_categories")],
	]
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if err != "":
			push_error("battle_event_log_test [%s]: %s" % [str(pair[0]), err])
			return false
	if not AssetDBRef.is_data_ready():
		print("SKIPPED data-pack event_log parity+random600 (5/5 synthetic PASS) — no local data cache present")
		return true
	var t0: int = Time.get_ticks_msec()
	var pr := _case_all_21_parity_fixtures()
	if str(pr["err"]) != "":
		push_error("battle_event_log_test [parity_all]: %s" % str(pr["err"]))
		return false
	var rr := _case_random_600_battles()
	if str(rr["err"]) != "":
		push_error("battle_event_log_test [random_600]: %s" % str(rr["err"]))
		return false
	print("event_log synthetic=5/5 parity=%d/%d (%d decisions, %d events) random=%d/%d (seed=%d, %d decisions, %d events) ms=%d PASS" % [
		int(pr["scenarios"]), int(pr["scenarios"]), int(pr["decisions"]), int(pr["events"]),
		int(rr["battles"]), RANDOM_BATCH_COUNT, RANDOM_BATCH_SEED, int(rr["decisions"]), int(rr["events"]),
		Time.get_ticks_msec() - t0,
	])
	_shared_ec = null
	return true
