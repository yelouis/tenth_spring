# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Battle state & Slice 1 minimal turn/move runner mirroring
# pokemon-showdown@0.11.11 sim/battle.ts & sim/battle-actions.ts.

const RulesRef := preload("res://battle/rules.gd")
const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const EventCoreRef := preload("res://battle/event_core.gd")
const ConditionsRef := preload("res://battle/conditions.gd")
const SideConditionsRef := preload("res://battle/side_conditions.gd")
const FieldConditionsRef := preload("res://battle/field_conditions.gd")
const BattleActionsRef := preload("res://battle/battle_actions.gd")
const ActionQueueRef := preload("res://battle/action_queue.gd")
const DamageRef := preload("res://battle/damage.gd")
const FieldStateRef := preload("res://battle/state/field_state.gd")
const SideStateRef := preload("res://battle/state/side_state.gd")
const BattlerStateRef := preload("res://battle/state/battler_state.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")
const FieldEffectsRef := preload("res://battle/field_effects.gd")
const WearinessRef := preload("res://battle/weariness.gd")
const BattleAIRef := preload("res://battle/ai.gd")
const GrowthRef := preload("res://creatures/growth.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const PACK_MOVE_FIELDS: Array[String] = ["id", "power", "accuracy", "pp", "priority", "type", "damage_class"]
static var _meta_checked: bool = false
static var _has_move_meta: bool = false

var gen: int = 8
var turn: int = 0
var request_state: String = ""
var mid_turn: bool = false
var active_per_half: int = 1
var speed_order: Array[int] = [0, 1]
var sides: Array = []
var field: RefCounted = null
var queue: RefCounted = null
var rng: RefCounted = null
var event_core: RefCounted = null

var active_pokemon: Object = null
var active_target: Object = null
var active_move: Dictionary = {}
var event: Dictionary = {}
var current_effect: Dictionary = {}
var current_effect_state: Dictionary = {}
var event_depth: int = 0
var faint_queue: Array[Dictionary] = []
var _effect_order: int = 0
var last_move: Dictionary = {}
var last_successful_move_this_turn: int = 0
var ended: bool = false
var winner: int = -1

# Tenth Spring overlay switches (OFF during Showdown parity scenarios)
var field_effects_enabled: bool = false
var place_field_id: String = ""
var in_distortion_field: bool = false
var difficulty_id: String = "standard"
var weariness_enabled: bool = false
# Per-side Mega Evolution gate (default true for parity; Item 120 wires Keystone setting)
var mega_allowed: Array[bool] = [true, true]
# Tenth Spring wild-battle & bag overlay state (is_wild defaults false; parity 100% unchanged)
const ALPHA_STAT_MULT: int = 4
var is_wild: bool = false
var is_alpha_battle: bool = false
var fog_bank_active: bool = false
var permanent_weather_id: int = 0
var can_flee: bool = true
var end_reason: String = ""
var escape_attempts: int = 0
var ability_237_used: bool = false
var medicine_cap: int = -1
var medicine_used_count: int = 0
var consumed_bag_items: Array[int] = []
var catch_context: Dictionary = {}
var last_catch_result: Dictionary = {}
var caught_pokemon: Object = null
var caught_ball_id: int = 0
var payday_coins: int = 0
var move_603_used: bool = false
var prize_money_doubled_item: bool = false

var _species_lookup: Callable = Callable()
var _has_custom_species_lookup: bool = false
var _move_lookup: Callable = Callable()
var _has_custom_move_lookup: bool = false
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _turn_action_records: Array[Dictionary] = []
var _last_move_record: Dictionary = {}
var events: Array[Dictionary] = []
var _suppress_events: bool = false


func _init(random_source: RefCounted = null, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, custom_species_lookup: Callable = Callable(), custom_move_lookup: Callable = Callable(), shared_event_core: RefCounted = null) -> void:
	_cache_dir = cache_dir
	rng = random_source if random_source != null else BattleRandomRef.create_seeded(1)
	if shared_event_core != null:
		event_core = shared_event_core
	else:
		event_core = EventCoreRef.new()
		ConditionsRef.register_all(event_core)
		SideConditionsRef.register_all(event_core)
		FieldConditionsRef.register_all(event_core)
		BattleActionsRef.register_move_handlers(event_core)
	queue = ActionQueueRef.new()
	field = FieldStateRef.new()
	field.battle = self
	_has_custom_species_lookup = custom_species_lookup.is_valid()
	_species_lookup = custom_species_lookup if _has_custom_species_lookup else Callable(self, "_default_species_lookup")
	_has_custom_move_lookup = custom_move_lookup.is_valid()
	_move_lookup = custom_move_lookup if _has_custom_move_lookup else Callable(self, "_default_move_lookup")


func _default_species_lookup(dex: int, form: String = "") -> Dictionary:
	return AssetDBRef.species(dex, form, _cache_dir)


func lookup_species(dex: int, form: String = "") -> Dictionary:
	if _has_custom_species_lookup:
		return _species_lookup.call(dex)
	var sp := AssetDBRef.species(dex, form, _cache_dir)
	if dex == 774 and form == "core":
		# Showdown's base #774 is the core form (pokemon 10136 in battle_forms.json, Data Pack v5).
		var bf := AssetDBRef.battle_form(10136, _cache_dir)
		if not bf.is_empty():
			sp = sp.duplicate(true)
			sp["dex"] = 774
			sp["pokemon_id"] = int(bf.get("pokemon_id", 10136))
			sp["effective_form"] = "core"
			if bf.get("base_stats", null) is Dictionary and not (bf["base_stats"] as Dictionary).is_empty():
				sp["base_stats"] = (bf["base_stats"] as Dictionary).duplicate(true)
			if bf.get("types", null) is Array and not (bf["types"] as Array).is_empty():
				sp["types"] = (bf["types"] as Array).duplicate(true)
			if bf.get("abilities", null) is Array and not (bf["abilities"] as Array).is_empty():
				sp["abilities"] = (bf["abilities"] as Array).duplicate(true)
			sp["hidden_ability_id"] = int(bf.get("hidden_ability_id", 0))
			if int(bf.get("weight_hg", 0)) > 0:
				sp["weight_hg"] = int(bf["weight_hg"])
			if int(bf.get("height_dm", 0)) > 0:
				sp["height_dm"] = int(bf["height_dm"])
	return sp


func lookup_battle_form(pid: int) -> Dictionary:
	if _has_custom_species_lookup:
		var custom: Variant = _species_lookup.call(pid)
		if custom is Dictionary and not (custom as Dictionary).is_empty():
			return custom
	var bf := AssetDBRef.battle_form(pid, _cache_dir)
	if not bf.is_empty():
		var out: Dictionary = bf.duplicate(true)
		out["dex"] = int(out.get("species_dex", pid))
		out["effective_form"] = str(out.get("form_identifier", ""))
		return out
	# Mega forms (48 pack entries in AssetDB.species(dex).mega_forms; Item 117)
	if pid >= 10033:
		var sp_mega := AssetDBRef.species(pid, "", _cache_dir)
		if not sp_mega.is_empty():
			for mf_v in (sp_mega.get("mega_forms", []) as Array):
				if mf_v is Dictionary and int((mf_v as Dictionary).get("pokemon_id", 0)) == pid:
					var mf: Dictionary = mf_v
					var ab_id: int = int(mf.get("ability_id", 0))
					var s_dex: int = int(mf.get("species_dex", sp_mega.get("dex", pid)))
					var f_str: String = str(mf.get("form", "mega"))
					return {
						"dex": s_dex, "species_dex": s_dex, "pokemon_id": pid,
						"effective_form": f_str, "form_identifier": f_str,
						"base_stats": (mf.get("base_stats", {}) as Dictionary).duplicate(true),
						"types": (mf.get("types", []) as Array).duplicate(true),
						"abilities": [ab_id] if ab_id > 0 else [], "ability_id": ab_id,
						"weight_hg": int(mf.get("weight_hg", sp_mega.get("weight_hg", 100))),
						"height_dm": int(mf.get("height_dm", sp_mega.get("height_dm", 10))),
					}
	return {}


static func _fetch_move_meta(move_id: int) -> Dictionary:
	var scr: GDScript = AssetDBRef
	if not _meta_checked:
		_meta_checked = true
		_has_move_meta = scr.get_script_method_list().any(func(m): return str(m.get("name", "")) == "move_meta")
	var res: Variant = scr.call("move_meta", move_id) if _has_move_meta else {}
	return res if res is Dictionary else {}


func _default_move_lookup(move_id: int) -> Dictionary:
	var mv: Dictionary = AssetDBRef.move(move_id, _cache_dir)
	if mv.is_empty() and move_id == 165:
		mv = {"id": 165, "power": 50, "accuracy": 0, "pp": 1, "priority": 0, "type": "normal", "damage_class": "physical", "target": "randomNormal", "struggle_recoil": true, "flags": ["contact", "fails_encore_227", "protect"]}
	var meta: Dictionary = _fetch_move_meta(move_id)
	for k in meta.keys():
		if not (str(k) in PACK_MOVE_FIELDS): mv[k] = meta[k]
	if not mv.is_empty(): mv["effect_type"] = "Move"
	return mv


func lookup_move(move_id: int) -> Dictionary:
	var mv: Dictionary = _move_lookup.call(move_id) if _move_lookup.is_valid() else {}
	if move_id == 165 and _has_custom_move_lookup and not bool(mv.get("struggle_recoil", false)):
		return {"id": 165, "power": 50, "accuracy": 0, "pp": 1, "priority": 0, "type": "normal", "damage_class": "physical", "target": "randomNormal", "struggle_recoil": true, "flags": ["contact", "fails_encore_227", "protect"], "effect_type": "Move"}
	return mv


func setup_sides(side0_specs: Array, side1_specs: Array) -> void:
	sides.clear()
	turn = 0
	request_state = ""
	mid_turn = false
	speed_order = [0, 1]
	queue.clear()
	ended = false
	winner = -1
	end_reason = ""
	escape_attempts = 0
	ability_237_used = false
	medicine_used_count = 0
	consumed_bag_items.clear()
	last_catch_result = {}
	caught_pokemon = null
	caught_ball_id = 0
	payday_coins = 0
	move_603_used = false
	prize_money_doubled_item = false
	_effect_order = 0
	faint_queue.clear()
	current_effect = {}
	current_effect_state = {}
	last_move = {}
	last_successful_move_this_turn = 0
	_turn_action_records.clear()
	_last_move_record = {}
	events.clear()
	_suppress_events = false
	var s0 := SideStateRef.new()
	var s1 := SideStateRef.new()
	sides = [s0, s1]
	s0.setup(0, self, side0_specs, _species_lookup, _move_lookup)
	s1.setup(1, self, side1_specs, _species_lookup, _move_lookup)
	# sim/pokemon.ts:490: compute each battler's Mega Evolution target before battle start
	for s in sides:
		for pkmn in (s.get("pokemon") as Array):
			(pkmn as Object).set("can_mega_evo_pid", BattleActionsRef.compute_mega_evo_target(self, pkmn))
	# Mirror Showdown start() (sim/battle.ts:1963-1965, :2667-2700): leads begin inactive,
	# then "start" switches each lead in and runs queued runSwitch actions in Speed order.
	for s in sides:
		var act_arr: Array = s.get("active")
		for i in range(act_arr.size()):
			var p: Variant = act_arr[i]
			if p is Object:
				(p as Object).set("is_active", false)
				(p as Object).set("is_started", false)
				(p as Object).set("active_turns", 0)
			act_arr[i] = null
	var has_rng_sup: bool = rng is Object and "suppress_speed_tie_draws" in rng
	if has_rng_sup:
		rng.set("suppress_speed_tie_draws", true)
	queue.add_choice(self, event_core, {"choice": "start"})
	mid_turn = true
	turn_loop()
	if has_rng_sup:
		rng.set("suppress_speed_tie_draws", false)
	_turn_action_records.clear()
	_last_move_record = {}
	# Apply initial statuses, volatiles, non-zero stages, and start_hp after battle start
	_suppress_events = true
	var all_specs := [side0_specs, side1_specs]
	var st_keys: Array[String] = ["atk", "def", "spa", "spd", "spe", "accuracy", "evasion"]
	for s_idx in range(2):
		var specs: Array = all_specs[s_idx]
		var mons: Array = sides[s_idx].get("pokemon")
		for i in range(mons.size()):
			var pkmn: Object = mons[i]
			var sp_idx: int = int(pkmn.get("orig_slot"))
			if sp_idx < 0 or sp_idx >= specs.size():
				continue
			var spec: Dictionary = specs[sp_idx]
			if bool(spec.get("from_saved", false)):
				continue
			var spec_pp: Variant = spec.get("moves_pp", null)
			var spec_mvs: Variant = spec.get("moves", null)
			if spec_pp is Array and spec_mvs is Array:
				var bm_arr: Array = pkmn.get("base_moves")
				var mv_arr: Array = pkmn.get("moves")
				var is_tr: bool = bool(pkmn.get("transformed"))
				for mk in range(mini(mini((spec_pp as Array).size(), (spec_mvs as Array).size()), bm_arr.size())):
					var me: Variant = (spec_mvs as Array)[mk]
					var orig_mid: int = int(me) if (me is int or me is float) else int((me as Dictionary).get("move_id", 0))
					var bms: Dictionary = bm_arr[mk]
					if int(bms.get("move_id", 0)) != orig_mid:
						var clamped_pp: int = mini(int((spec_pp as Array)[mk]), int(bms.get("max_pp", 5)))
						bms["pp"] = clamped_pp
						if not is_tr and mk < mv_arr.size():
							(mv_arr[mk] as Dictionary)["pp"] = clamped_pp
			var init_st: int = int(spec.get("status", StatsRef.STATUS_NONE))
			if init_st > 0:
				pkmn.call("set_status", init_st)
			if bool(spec.get("confused", false)):
				pkmn.call("add_volatile", "confusion")
			var init_vols: Variant = spec.get("volatiles", [])
			if init_vols is Array:
				for v in init_vols:
					pkmn.call("add_volatile", str(v))
			if spec.has("stages") and spec["stages"] is Array:
				var st_arr: Array = spec["stages"]
				var cur_boosts: Dictionary = pkmn.get("boosts")
				for k in range(mini(st_arr.size(), st_keys.size())):
					var sv: int = int(st_arr[k])
					if sv != 0:
						cur_boosts[st_keys[k]] = StatsRef.clamp_int(sv, -6, 6)
			var start_hp: int = int(spec.get("start_hp", 0))
			var mhp: int = int(pkmn.get("max_hp"))
			if start_hp > 0 and start_hp < mhp:
				pkmn.set("hp", start_hp)
		# F140 (sim/battle.ts:2996, sim/pokemon.ts:1276-1386): Showdown does not call updateSpeed()
		# after start's turnLoop(), so a battle-start #150 copy retains its prior speed until Turn 1.
		# Keep the refresh only for non-copied from_saved battlers whose entry item cured status.
		var act: Object = sides[s_idx].call("active_battler")
		if act != null and bool(act.get("from_saved")) and not bool(act.get("transformed")):
			act.call("update_speed")
	_suppress_events = false
	if not ended and request_state == "move":
		make_request("move")


static func format_effect_id(eff: Variant) -> String:
	if eff is String:
		return str(eff)
	if not (eff is Dictionary) or (eff as Dictionary).is_empty():
		return ""
	var d: Dictionary = eff
	var raw_id: Variant = d.get("id", "")
	var sid: String = str(raw_id)
	var et: String = EventCoreRef.effect_type_of(d)
	if sid == "confusion_self_hit":
		return "confusion"
	if et == "Move":
		if sid.begins_with("move:"):
			return sid
		if raw_id is int or raw_id is float or sid.is_valid_int():
			var mid: int = int(raw_id)
			return ("move:%d" % mid) if mid > 0 else ""
		return sid
	if et == "Item":
		if sid.begins_with("item:"):
			return sid
		var iid: int = int(d.get("item_id", raw_id if (raw_id is int or raw_id is float or sid.is_valid_int()) else 0))
		return ("item:%d" % iid) if iid > 0 else sid
	if et == "Ability":
		if sid.begins_with("ability:"):
			return sid
		var aid: int = int(d.get("num", raw_id if (raw_id is int or raw_id is float or sid.is_valid_int()) else 0))
		return ("ability:%d" % aid) if aid > 0 else sid
	return sid


func emit_event(kind: String, data: Dictionary = {}, target: Variant = null) -> void:
	if _suppress_events:
		return
	var ev: Dictionary = {"k": kind}
	if target is Object and (target as Object).get("side") != null:
		ev["side"] = int(((target as Object).get("side") as Object).get("id"))
		ev["slot"] = int((target as Object).get("slot"))
	for k in data.keys():
		if data[k] != null:
			ev[k] = data[k]
	events.append(ev)


func record_action(rec: Dictionary) -> void:
	_turn_action_records.append(rec)
	var k: String = str(rec.get("kind", ""))
	if k == "move":
		_last_move_record = rec
		# sim/battle-actions.ts:457
		var mv_d: Dictionary = {"side": int(rec.get("side", 0)), "slot": int(active_pokemon.get("slot")) if active_pokemon != null else 0, "move_id": int(rec.get("move_id", 0))}
		if active_target is Object and (active_target as Object).get("side") != null:
			mv_d["target_side"] = int(((active_target as Object).get("side") as Object).get("id"))
		var mv_from: String = format_effect_id(active_move.get("source_effect", ""))
		if mv_from != "":
			mv_d["from"] = mv_from
		emit_event("move", mv_d)
		if bool(rec.get("failed", false)):
			emit_event("fail", {"side": int(rec.get("side", 0)), "slot": mv_d["slot"]})
	elif k == "cant":
		_last_move_record = {}
		var r_str: String = ("status:%d" % int(rec["status"])) if rec.has("status") else str(rec.get("volatile", rec.get("reason", "")))
		if r_str == "ability_54":
			r_str = "ability:54"
		var c_d: Dictionary = {"side": int(rec.get("side", 0)), "slot": int(active_pokemon.get("slot")) if active_pokemon != null else 0, "reason": r_str}
		var am_id: int = int(active_move.get("id", 0))
		if am_id > 0:
			c_d["move_id"] = am_id
		emit_event("cant", c_d)
	elif k == "confusion_hit":
		emit_event("cant", {"side": int(rec.get("side", 0)), "slot": int(active_pokemon.get("slot")) if active_pokemon != null else 0, "reason": "confusion"})
	elif k in ["switch", "drag", "mega"]:
		_last_move_record = {}


func mark_last_move(key: String, val: Variant) -> void:
	if not _last_move_record.is_empty():
		_last_move_record[key] = val
	if _suppress_events:
		return
	if key == "failed" and bool(val):
		var t_obj: Variant = active_target if active_target is Object else active_pokemon
		var fd: Dictionary = {}
		var ce_t: String = EventCoreRef.effect_type_of(current_effect)
		if ce_t in ["Ability", "Item", "Condition", "Status"]:
			fd["from"] = format_effect_id(current_effect)
		emit_event("fail", fd, t_obj)
	elif key == "immune" and bool(val):
		var ev_t: Variant = event.get("target", null)
		var t_obj: Variant = ev_t if ev_t is Object else (active_target if active_target is Object else active_pokemon)
		var imd: Dictionary = {}
		var ce_t: String = EventCoreRef.effect_type_of(current_effect)
		if ce_t in ["Ability", "Item", "Condition", "Status"]:
			imd["from"] = format_effect_id(current_effect)
		emit_event("immune", imd, t_obj)
	elif key == "immune_ability" and int(val) > 0:
		if not events.is_empty() and str(events[events.size() - 1].get("k", "")) == "immune":
			events[events.size() - 1]["from"] = "ability:%d" % int(val)
	elif key == "hit" and val is bool and not bool(val):
		var md: Dictionary = {}
		if active_target is Object and (active_target as Object).get("side") != null:
			md["target_side"] = int(((active_target as Object).get("side") as Object).get("id"))
		emit_event("miss", md, active_pokemon)
	elif key == "protected" and bool(val):
		var t_obj: Variant = event.get("target", active_target)
		var pd: Dictionary = {}
		var pf: String = format_effect_id(current_effect)
		if pf != "":
			pd["from"] = pf
		emit_event("protected", pd, t_obj)
	elif key == "prepared" and bool(val):
		emit_event("prepare", {"move_id": int(active_move.get("id", 0))}, active_pokemon)
	elif key == "hits" and (val is int or val is float):
		emit_event("hitcount", {"hits": int(val)}, active_target if active_target is Object else active_pokemon)


func set_active_move(move: Dictionary, pokemon: Object = null, target: Object = null) -> void:
	active_move = move
	active_pokemon = pokemon
	active_target = target


func clear_active_move(failed: bool = false) -> void:
	# sim/battle.ts:376-385
	if not active_move.is_empty():
		active_move.erase("hit_targets")
		if not failed:
			last_move = active_move
		active_move = {}
		active_pokemon = null
		active_target = null


func next_effect_order() -> int:
	_effect_order += 1
	return _effect_order


func get_overflowed_turn_count() -> int:
	# sim/battle.ts:3315-3317
	return StatsRef.trunc_int(turn - 1, 8) if gen >= 8 else (turn - 1)


func calculate_pp(move: Dictionary, pp_ups: int = 0) -> int:
	# sim/battle.ts:2371-2376
	var base_pp: int = int(move.get("pp", 5))
	if bool(move.get("no_pp_boosts", false)):
		return base_pp
	var pp: int = (base_pp * (5 + pp_ups)) / 5
	if gen <= 2 and base_pp == 40:
		pp -= pp_ups
	return pp


func get_at_slot(slot_key: String) -> Object:
	# sim/battle.ts:1608-1614
	if slot_key == "":
		return null
	var parts := slot_key.split(":")
	if parts.size() != 2:
		return null
	var s_idx: int = int(parts[0])
	var pos: int = int(parts[1])
	if s_idx < 0 or s_idx >= sides.size():
		return null
	var act: Array = sides[s_idx].get("active")
	if pos < 0 or pos >= act.size():
		return null
	return act[pos] as Object


func check_move_makes_contact(move: Dictionary, attacker: Object, _defender: Object, announce_pads: bool = false) -> bool:
	# sim/battle.ts:1289-1298 (item 897 suppresses contact)
	var has_contact: bool = BattleActionsRef._has_flag(move, "contact")
	if has_contact and attacker != null and bool(attacker.call("has_item", 897)):
		if announce_pads:
			emit_event("activate", {"cond": "item:897"}, attacker)
		return false
	return has_contact


func check_move_bypasses_protect(move: Dictionary, attacker: Object, defender: Object, block_status: bool = true) -> bool:
	# sim/battle.ts:1300-1310 (Z/Max branch stays out per §4)
	var is_status: bool = str(move.get("damage_class", "")).to_lower() == "status"
	if (not is_status or block_status) and BattleActionsRef._has_flag(move, "protect"):
		if not EventCoreRef.is_empty_return(event_core.run_event(self, "HitProtect", attacker, defender, move)):
			return false
	return true


func _ability_effect_or_stub(aid: int) -> Dictionary:
	var eff: Dictionary = event_core.get_effect("ability:%d" % aid) if aid > 0 else {}
	if eff.is_empty():
		eff = {"id": "ability:%d" % aid if aid > 0 else "", "effect_type": "Ability", "num": aid}
	return eff


func move_285(source: Object, target: Object) -> Variant:
	# sim/battle.ts:1311-1342 (Dynamax omitted per Gen 8 rules)
	if source == null or target == null or bool(source.get("fainted")) or bool(target.get("fainted")):
		return false
	var src_aid: int = int(source.get("ability_id"))
	var tgt_aid: int = int(target.get("ability_id"))
	if AssetDBRef.ability_has_flag(src_aid, "fails_swapped_by_285") or AssetDBRef.ability_has_flag(tgt_aid, "fails_swapped_by_285"):
		return false
	if gen <= 5 and src_aid == tgt_aid:
		return false
	var src_eff: Dictionary = _ability_effect_or_stub(src_aid)
	var tgt_eff: Dictionary = _ability_effect_or_stub(tgt_aid)
	var sw_eff: Dictionary = {"id": "cond_285", "effect_type": "Condition"}
	var target_ok: Variant = event_core.run_event(self, "SetAbility", target, source, sw_eff, src_eff)
	if EventCoreRef.is_empty_return(target_ok):
		return target_ok
	var source_ok: Variant = event_core.run_event(self, "SetAbility", source, source, sw_eff, tgt_eff)
	if EventCoreRef.is_empty_return(source_ok):
		return source_ok
	if src_aid > 0:
		event_core.single_event(self, "End", src_eff, source.get("ability_state"), source)
	if tgt_aid > 0:
		event_core.single_event(self, "End", tgt_eff, target.get("ability_state"), target)
	source.set("ability_id", tgt_aid)
	target.set("ability_id", src_aid)
	source.set("ability_state", {"id": "ability:%d" % tgt_aid, "target_kind": "pokemon", "effect_order": next_effect_order()} if tgt_aid > 0 else {})
	target.set("ability_state", {"id": "ability:%d" % src_aid, "target_kind": "pokemon", "effect_order": next_effect_order()} if src_aid > 0 else {})
	# sim/battle.ts:1326-1328
	emit_event("activate", {"cond": "cond_285", "target_side": int((target.get("side") as Object).get("id"))}, source)
	emit_event("ability", {"ability_id": tgt_aid, "old_ability_id": src_aid, "from": "move:285"}, source)
	emit_event("ability", {"ability_id": src_aid, "old_ability_id": tgt_aid, "from": "move:285"}, target)
	if gen > 3:
		if src_aid > 0:
			event_core.single_event(self, "Start", src_eff, target.get("ability_state"), target)
		if tgt_aid > 0:
			event_core.single_event(self, "Start", tgt_eff, source.get("ability_state"), source)
	return true


func suppressing_ability(target: Variant = null) -> bool:
	# sim/battle.ts:365-368: Gen 8 active_pokemon never suppresses itself
	if active_pokemon == null or not bool(active_pokemon.get("is_active")):
		return false
	if active_pokemon == target and gen >= 8:
		return false
	return bool(active_move.get("ignore_ability", false))


func is_ability_active_on_field(target_ability_id: int) -> bool:
	for s in sides:
		for b in s.get("active"):
			if b != null and not bool(b.get("fainted")) and int(b.get("ability_id")) == target_ability_id:
				return true
	return false


func get_place_field_mod_4096(move_type: String) -> int:
	# Place Field Effect overlay (Plan §5.2; OFF during Showdown parity runs).
	if not field_effects_enabled:
		return FieldEffectsRef.NEUTRAL_MOD_4096
	return FieldEffectsRef.get_type_mod_4096(place_field_id, in_distortion_field, move_type)


func has_place_side_rule(rule_id: String) -> bool:
	# Place Field Effect side rules (Plan §5.2, Decision 94; OFF during Showdown parity runs).
	if not field_effects_enabled:
		return false
	return FieldEffectsRef.has_side_rule(place_field_id, in_distortion_field, rule_id)


func apply_difficulty(diff_id: String) -> Dictionary:
	var cfg: Dictionary = WearinessRef.get_difficulty(diff_id)
	if cfg.is_empty():
		return {}
	difficulty_id = str(cfg.get("id", "standard"))
	medicine_cap = int(cfg.get("medicine_cap", -1))
	return cfg


func can_battler_enter(pkmn: Object) -> bool:
	if pkmn == null or bool(pkmn.get("fainted")):
		return false
	if weariness_enabled and not WearinessRef.can_send_out(int(pkmn.get("stamina"))):
		return false
	return true


func get_random_target(pokemon: Object, move: Dictionary) -> Object:
	var mt: String = str(move.get("target", "normal"))
	if mt in ["self", "all", "allySide", "allyTeam", "adjacentAllyOrSelf"]: return pokemon
	if mt == "adjacentAlly": return null
	var f_side: Object = (pokemon.get("side") as Object).call("foe_side") if pokemon.get("side") != null else null
	return f_side.call("active_battler") if f_side != null else null


func get_target(pokemon: Object, move: Dictionary, target_loc: int = 0, original_target: Object = null) -> Object:
	# sim/battle.ts:2434-2484 (F141: #239/#242 track originalTarget; smart_target & selfLoc checks)
	var tracks_target: bool = bool(move.get("tracks_target", false))
	if bool(pokemon.call("has_ability", 242)) or bool(pokemon.call("has_ability", 239)):
		tracks_target = true
	if tracks_target and original_target != null and bool(original_target.get("is_active")):
		return original_target
	if bool(move.get("smart_target", false)) and target_loc != 0:
		var cur_t: Variant = pokemon.call("get_at_loc", target_loc)
		return cur_t if (cur_t is Object and not bool((cur_t as Object).get("fainted"))) else get_random_target(pokemon, move)
	var self_loc: int = int(pokemon.call("get_loc_of", pokemon))
	var mt: String = str(move.get("target", "normal"))
	var p_vols: Dictionary = pokemon.get("volatiles")
	if mt in ["adjacentAlly", "any", "normal"] and target_loc == self_loc \
		and not p_vols.has("two_turn_move") and not p_vols.has("cond_301") and not p_vols.has("cond_205"):
		return pokemon if BattleActionsRef._has_flag(move, "future_move") else null
	return get_random_target(pokemon, move)


func get_all_active(include_fainted: bool = false) -> Array:
	# sim/battle.ts:1363-1372
	var out: Array = []
	for s in sides:
		for b in s.get("active"):
			if b != null and (include_fainted or not bool(b.get("fainted"))):
				out.append(b)
	return out


func can_switch(side: Object) -> int:
	# sim/battle.ts:1563-1565 (filters exhausted bench when weariness_enabled)
	if side == null:
		return 0
	if not weariness_enabled:
		return int(side.call("can_switch"))
	var cnt: int = 0
	for p in (side.call("possible_switches") as Array):
		if can_battler_enter(p):
			cnt += 1
	return cnt


func get_random_switchable(side: Object) -> Object:
	# sim/battle.ts:1567-1570
	if side == null:
		return null
	var candidates: Array = side.call("possible_switches")
	if weariness_enabled:
		candidates = candidates.filter(func(p): return can_battler_enter(p))
	if candidates.is_empty():
		return null
	var indices: Array = []
	for i in range(candidates.size()):
		indices.append(i)
	var chosen_idx: int = int(rng.sample(BattleRandomRef.DRAW_SWITCH_IN, indices))
	if chosen_idx < 0 or chosen_idx >= candidates.size():
		return candidates[0]
	return candidates[chosen_idx]


func update_speed() -> void:
	# sim/battle.ts:387-391: only active non-fainted pokemon update speed.
	for b in get_all_active(false):
		b.call("update_speed")


func get_action_speed(action: Dictionary) -> void:
	# sim/battle.ts:2616-2660
	var ch: String = str(action.get("choice", ""))
	var pkmn: Variant = action.get("pokemon", null)
	if ch == "move":
		var mv_v: Variant = action.get("move", null)
		if mv_v is Dictionary:
			var mv: Dictionary = mv_v
			var mid: int = int(mv.get("id", 0))
			var base_mv: Dictionary = lookup_move(mid) if mid > 0 else {}
			var pri: int = int(base_mv.get("priority", mv.get("priority", 0))) if not base_mv.is_empty() else int(action.get("base_priority", mv.get("priority", 0)))
			if not action.has("base_priority"):
				action["base_priority"] = pri
			if pkmn is Object:
				var target: Object = get_target(pkmn, mv, int(action.get("target_loc", 0)), action.get("original_target", null))
				pri = int(event_core.single_event(self, "ModifyPriority", mv, {}, pkmn, target, null, pri))
				pri = int(event_core.run_event(self, "ModifyPriority", pkmn, target, mv, pri))
			action["priority"] = float(pri) + float(action.get("fractional_priority", 0.0))
			if gen > 5:
				mv["priority"] = pri
		else:
			if not action.has("base_priority"):
				action["base_priority"] = float(action.get("priority", 0.0))
			action["priority"] = float(action["base_priority"]) + float(action.get("fractional_priority", 0.0))
	else:
		if not action.has("priority"):
			action["priority"] = 0.0
	if not (pkmn is Object):
		if not action.has("speed"):
			action["speed"] = 1
	else:
		action["speed"] = int((pkmn as Object).call("get_action_speed"))


func is_mega_allowed(side_idx: int) -> bool:
	return side_idx >= 0 and side_idx < mega_allowed.size() and bool(mega_allowed[side_idx])


func can_mega_evo(pokemon: Object) -> int:
	return BattleActionsRef.can_mega_evo(self, pokemon)


func _active_can_mega_evo(s: Object) -> bool:
	# sim/pokemon.ts:728-784 & sim/side.ts:619-622
	if s == null or ended:
		return false
	var pkmn: Object = s.call("active_battler")
	if pkmn == null or bool(pkmn.get("fainted")) or pkmn.call("get_locked_move") != null:
		return false
	var moves_arr: Array = pkmn.get("moves")
	if not moves_arr.any(func(m): return int((m as Dictionary).get("pp", 0)) > 0 and not bool((m as Dictionary).get("disabled", false))):
		return false
	return can_mega_evo(pkmn) > 0


func make_request(req_type: String = "") -> void:
	# sim/battle.ts:1374-1462
	var rtype: String = req_type if req_type != "" else request_state
	if req_type != "":
		request_state = req_type
		for s in sides:
			s.call("clear_choice")
	for s in sides:
		s.set("active_request", {})
		s.set("request_state", "")
	if rtype == "switch":
		for s in sides:
			if int(s.get("pokemon_left")) <= 0:
				s.set("active_request", {"wait": true})
				continue
			var fs: Array[bool] = []
			var any_sw: bool = false
			for p in s.get("active"):
				var flag: bool = p != null and bool(p.call("has_switch_flag"))
				fs.append(flag)
				if flag:
					any_sw = true
			if any_sw:
				s.set("active_request", {"force_switch": fs})
				s.set("request_state", "switch")
			else:
				s.set("active_request", {"wait": true})
	elif rtype == "move":
		for s in sides:
			if int(s.get("pokemon_left")) <= 0:
				s.set("active_request", {"wait": true})
			else:
				for p in s.get("active"):
					if p != null and p.call("get_locked_move") != null:
						p.set("trapped", true)
				s.set("active_request", {"active": true, "can_mega_evo": _active_can_mega_evo(s)})
				s.set("request_state", "move")


func clear_request() -> void:
	# sim/battle.ts:1407-1413
	request_state = ""
	for s in sides:
		s.set("active_request", {})
		s.set("request_state", "")
		s.call("clear_choice")


func request_snapshot() -> Dictionary:
	var can_mega: Array[bool] = [false, false]
	for i in range(mini(2, sides.size())):
		if not ended and str(sides[i].get("request_state")) == "move":
			can_mega[i] = _active_can_mega_evo(sides[i])
	return {
		"state": request_state,
		"force_switch": [
			sides[0].call("force_switch_flags") if sides.size() > 0 else [],
			sides[1].call("force_switch_flags") if sides.size() > 1 else [],
		],
		"can_mega_evo": can_mega,
	}


func _validate_switch_target(s: Object, parts: PackedStringArray, allow_auto: bool) -> Dictionary:
	var pokes: Array = s.get("pokemon")
	var target_slot: int = -1
	if parts.size() >= 2:
		if not parts[1].is_valid_int():
			return {"ok": false, "error": "invalid switch slot: %s" % parts[1]}
		target_slot = int(parts[1]) - 1
	elif allow_auto:
		for i in range((s.get("active") as Array).size(), pokes.size()):
			if can_battler_enter(pokes[i]):
				target_slot = i
				break
	else:
		return {"ok": false, "error": "invalid switch slot"}
	if target_slot < 0 or target_slot >= pokes.size():
		return {"ok": false, "error": "switch slot %d out of range" % (target_slot + 1)}
	if target_slot < (s.get("active") as Array).size():
		return {"ok": false, "error": "cannot switch to active pokemon"}
	var target_p: Object = pokes[target_slot]
	if bool(target_p.get("fainted")):
		return {"ok": false, "error": "cannot switch to fainted pokemon"}
	if weariness_enabled and not WearinessRef.can_send_out(int(target_p.get("stamina"))):
		return {"ok": false, "error": "cannot switch to exhausted pokemon"}
	return {"ok": true, "target": target_p}


static func _make_recharge_move() -> Dictionary:
	return {"id": 0, "pseudo_id": "recharge", "power": 0, "accuracy": 0, "pp": 0, "priority": 0, "type": "normal", "damage_class": "physical", "target": "self", "flags": [], "effect_type": "Move"}


func _validate_side_choice(side_idx: int, raw_choice: String) -> Dictionary:
	# Pure validation with zero state mutation (sim/side.ts:552-1017, 1174-1346).
	if ended:
		return {"ok": false, "error": "battle already ended"}
	var s: Object = sides[side_idx]
	var s_req: String = str(s.get("request_state"))
	var trimmed: String = raw_choice.strip_edges()
	if s_req == "":
		if trimmed == "" or trimmed == "pass":
			return {"ok": true, "actions": []}
		return {"ok": false, "error": "side %d has no pending request" % side_idx}
	var pkmn: Object = s.call("active_battler")
	if pkmn == null:
		return {"ok": false, "error": "side %d has no active pokemon" % side_idx}
	var parts := trimmed.split(" ", false)
	var cmd: String = parts[0].to_lower() if not parts.is_empty() else ""

	if s_req == "switch":
		if cmd == "switch":
			var sw := _validate_switch_target(s, parts, true)
			if not bool(sw.get("ok", false)): return sw
			return {"ok": true, "actions": [{"choice": "instaswitch", "pokemon": pkmn, "target": sw["target"], "side_idx": side_idx}]}
		if cmd == "pass" and int(s.get("forced_passes_left")) > 0:
			return {"ok": true, "actions": [{"choice": "pass", "pokemon": pkmn, "side_idx": side_idx}]}
		return {"ok": false, "error": "side %d requires a switch choice" % side_idx}

	# s_req == "move"
	var locked: Variant = pkmn.call("get_locked_move")
	if cmd == "pass":
		return {"ok": true, "actions": [{"choice": "pass", "pokemon": pkmn, "side_idx": side_idx}]}
	if cmd == "run":
		if locked != null:
			return {"ok": false, "error": "active pokemon is locked"}
		var rc: Dictionary = can_run(side_idx)
		if not bool(rc.get("ok", false)):
			return {"ok": false, "error": str(rc.get("error", "cannot run"))}
		return {"ok": true, "actions": [{"choice": "run", "pokemon": pkmn, "side_idx": side_idx}]}
	if cmd == "ball" or cmd == "bag":
		if locked != null:
			return {"ok": false, "error": "active pokemon is locked"}
		if parts.size() < 2 or not parts[1].is_valid_int():
			return {"ok": false, "error": "invalid bag item id"}
		var item_id: int = int(parts[1])
		if cmd == "ball" and not BagActionsRef.CatchRef.is_ball_item(item_id):
			return {"ok": false, "error": "item %d is not a ball" % item_id}
		var t_slot: int = int(pkmn.get("slot"))
		if parts.size() >= 3:
			if not parts[2].is_valid_int():
				return {"ok": false, "error": "invalid target slot: %s" % parts[2]}
			t_slot = int(parts[2]) - 1
		var m_slot: int = -1
		if parts.size() >= 4:
			if not parts[3].is_valid_int():
				return {"ok": false, "error": "invalid move slot: %s" % parts[3]}
			m_slot = int(parts[3]) - 1
		var bc: Dictionary = BagActionsRef.can_use_item(self, side_idx, item_id, t_slot, m_slot)
		if not bool(bc.get("ok", false)):
			return bc
		var act_ch: String = "ball" if BagActionsRef.CatchRef.is_ball_item(item_id) else "bag"
		return {"ok": true, "actions": [{"choice": act_ch, "pokemon": pkmn, "side_idx": side_idx, "item_id": item_id, "target_slot": t_slot, "move_slot": m_slot}]}
	if cmd == "switch":
		var sw := _validate_switch_target(s, parts, false)
		if not bool(sw.get("ok", false)): return sw
		if bool(pkmn.get("trapped")) or locked != null:
			return {"ok": false, "error": "active pokemon is trapped"}
		return {"ok": true, "actions": [{"choice": "switch", "pokemon": pkmn, "target": sw["target"], "side_idx": side_idx}]}
	if cmd == "move":
		# sim/side.ts:555,768,1208-1220: parse optional trailing "mega" modifier
		var want_mega: bool = false
		var m_parts: Array[String] = []
		for pi in range(1, parts.size()):
			m_parts.append(parts[pi])
		while not m_parts.is_empty():
			if m_parts[m_parts.size() - 1].to_lower() == "mega":
				if want_mega:
					return {"ok": false, "error": "conflicting mega argument"}
				want_mega = true
				m_parts.pop_back()
			else:
				break
		if m_parts.size() > 1:
			return {"ok": false, "error": "unrecognized move arguments: %s" % raw_choice}
		var moves_arr: Array = pkmn.get("moves")
		if locked != null:
			if want_mega:
				return {"ok": false, "error": "cannot mega evolve while locked"}
			# sim/side.ts:575-584, 675-689: locked request exposes single move slot 1
			var req_slot: int = 0
			if not m_parts.is_empty():
				if not m_parts[0].is_valid_int():
					return {"ok": false, "error": "invalid move slot: %s" % m_parts[0]}
				req_slot = int(m_parts[0]) - 1
			if req_slot != 0:
				return {"ok": false, "error": "move slot %d out of range" % (req_slot + 1)}
			if locked is String and str(locked) == "recharge":
				return {"ok": true, "actions": [{"choice": "move", "pokemon": pkmn, "side_idx": side_idx, "move_slot": -1, "move": _make_recharge_move()}]}
			var lmid: int = int(locked)
			var lslot: int = -1
			for mi in range(moves_arr.size()):
				if int((moves_arr[mi] as Dictionary).get("move_id", 0)) == lmid:
					lslot = mi
					break
			var locked_target_loc: int = int(pkmn.get("last_move_target_loc")) # sim/side.ts:677-681 (F141)
			var l_vols: Dictionary = pkmn.get("volatiles")
			var l_ckey: String = "cond_%d" % lmid
			if l_vols.has(l_ckey) and l_vols[l_ckey] is Dictionary and int((l_vols[l_ckey] as Dictionary).get("target_loc", 0)) != 0:
				locked_target_loc = int((l_vols[l_ckey] as Dictionary)["target_loc"])
			return {"ok": true, "actions": [{"choice": "move", "pokemon": pkmn, "side_idx": side_idx, "move_slot": lslot, "target_loc": locked_target_loc, "move": lookup_move(lmid)}]}
		if not moves_arr.any(func(m): return int((m as Dictionary).get("pp", 0)) > 0 and not bool((m as Dictionary).get("disabled", false))):
			if want_mega:
				return {"ok": false, "error": "cannot mega evolve without usable moves"}
			return {"ok": true, "actions": [{"choice": "move", "pokemon": pkmn, "side_idx": side_idx, "move_slot": -1, "move": lookup_move(165)}]}
		var slot_idx: int = 0
		if not m_parts.is_empty():
			if not m_parts[0].is_valid_int():
				return {"ok": false, "error": "invalid move slot: %s" % m_parts[0]}
			slot_idx = int(m_parts[0]) - 1
		if slot_idx < 0 or slot_idx >= moves_arr.size():
			return {"ok": false, "error": "move slot %d out of range" % (slot_idx + 1)}
		var mslot: Dictionary = moves_arr[slot_idx]
		if int(mslot.get("pp", 0)) <= 0 or bool(mslot.get("disabled", false)):
			return {"ok": false, "error": "move slot %d is disabled or out of PP" % (slot_idx + 1)}
		if want_mega and can_mega_evo(pkmn) <= 0:
			return {"ok": false, "error": "active pokemon cannot mega evolve"}
		var mv_act: Dictionary = {"choice": "move", "pokemon": pkmn, "side_idx": side_idx, "move_slot": slot_idx, "move": lookup_move(int(mslot["move_id"]))}
		if want_mega:
			mv_act["mega"] = true
		return {"ok": true, "actions": [mv_act]}
	return {"ok": false, "error": "unrecognized choice: %s" % raw_choice}


func _resolve_eff(effect: Variant) -> Dictionary:
	if effect is Dictionary: return effect
	if effect is String and str(effect) != "":
		var reg: Dictionary = event_core.get_effect(str(effect))
		return reg if not reg.is_empty() else {"id": str(effect), "effect_type": "Condition"}
	return {}


func _event_defaults(target: Variant, source: Variant, effect: Variant) -> Array:
	if not event.is_empty():
		if target == null: target = event.get("target", null)
		if source == null: source = event.get("source", null)
		if effect == null and not current_effect.is_empty(): effect = current_effect
	return [target, source, effect]


func boost(boost_map: Dictionary, target: Variant = null, source: Variant = null, effect: Variant = null, _is_secondary: bool = false, _is_self: bool = false) -> Variant:
	# sim/battle.ts:2017-2086 (F122c)
	var d := _event_defaults(target, source, effect)
	target = d[0]; source = d[1]; effect = _resolve_eff(d[2]) if d[2] is String else d[2]
	if not (target is Object) or int((target as Object).get("hp")) <= 0: return 0
	if not bool((target as Object).get("is_active")): return false
	var t_side: Object = (target as Object).get("side")
	if gen > 5 and t_side != null and int(t_side.call("foe_pokemon_left")) <= 0: return false
	var cur: Dictionary = boost_map.duplicate()
	if bool((target as Object).get("swollen_veil_active")) and source != target:
		var blocked_neg := false
		for bk_chk in cur.keys():
			if int(cur[bk_chk]) < 0:
				cur.erase(bk_chk)
				blocked_neg = true
		if blocked_neg:
			emit_event("swollen_veil_block", {"kind": "unboost"}, target)
		if cur.is_empty():
			return false
	var cb: Variant = event_core.run_event(self, "ChangeBoost", target, source, effect, cur)
	cur = cb if cb is Dictionary else {}
	var pre_cap: Dictionary = cur.duplicate()
	cur = (target as Object).call("get_capped_boost", cur)
	var tb: Variant = event_core.run_event(self, "TryBoost", target, source, effect, cur.duplicate())
	cur = tb if tb is Dictionary else {}
	var success: Variant = EventCoreRef.NULL
	var eff_from: String = format_effect_id(effect)
	var eff_t: String = EventCoreRef.effect_type_of(effect as Dictionary) if effect is Dictionary else ""
	for bk_v in cur.keys():
		var bk: String = str(bk_v)
		var bv: int = int(cur[bk_v])
		var delta: int = int((target as Object).call("boost_by", {bk: bv}))
		if delta != 0:
			success = true
			# sim/battle.ts:2056-2067
			if eff_from == "move:187" or eff_from == "ability:83":
				emit_event("setboost", {"stat": bk, "stage": int(((target as Object).get("boosts") as Dictionary).get(bk, 0)), "from": eff_from}, target)
			else:
				var b_ev: Dictionary = {"stat": bk, "amount": absi(delta)}
				if eff_from != "" and eff_t != "Move":
					b_ev["from"] = eff_from
				emit_event("boost" if delta > 0 else "unboost", b_ev, target)
			event_core.run_event(self, "AfterEachBoost", target, source, effect, {bk: bv})
		elif not _is_secondary and not _is_self and pre_cap.has(bk_v):
			var req_v: int = int(pre_cap[bk_v])
			if req_v != 0:
				# sim/battle.ts:2068-2076 (stat capped at +/-6)
				emit_event("boost" if req_v > 0 else "unboost", {"stat": bk, "amount": 0}, target)
	event_core.run_event(self, "AfterBoost", target, source, effect, cur)
	if success is bool and bool(success):
		var any_pos := false
		var any_neg := false
		for bv_v in cur.values():
			if int(bv_v) > 0: any_pos = true
			elif int(bv_v) < 0: any_neg = true
		if any_pos: (target as Object).set("stats_raised_this_turn", true)
		if any_neg: (target as Object).set("stats_lowered_this_turn", true)
	return success


func spread_damage(damages: Array, target_array: Array, source: Variant = null, effect: Variant = null, instafaint: bool = false) -> Array:
	# sim/battle.ts:2088-2190 (with Gen 5+ drain :2167-2170 & instafaint)
	if target_array.is_empty():
		return [0]
	var ret_vals: Array = []
	var eff: Dictionary = _resolve_eff(effect)
	var eff_id: String = str(eff.get("id", ""))
	var eff_type: String = EventCoreRef.effect_type_of(eff)
	for i in range(damages.size()):
		var target: Variant = target_array[i] if i < target_array.size() else null
		var cur_dmg: Variant = damages[i]
		var z: bool = (cur_dmg is int and int(cur_dmg) == 0) or (cur_dmg is float and float(cur_dmg) == 0.0)
		if not z and (cur_dmg == null or EventCoreRef.is_empty_return(cur_dmg) or (cur_dmg is String and cur_dmg == EventCoreRef.NO_CHANGE)):
			ret_vals.append(cur_dmg)
			continue
		if not (target is Object) or int((target as Object).get("hp")) <= 0:
			ret_vals.append(0)
			continue
		if not bool((target as Object).get("is_active")):
			ret_vals.append(false)
			continue
		var td_f: float = float(cur_dmg)
		var td: int = 0 if td_f == 0.0 else maxi(1, int(floor(td_f)))
		if eff_id != "recoil_165":
			if eff_type == "Weather" and not bool((target as Object).call("run_status_immunity", eff_id)):
				ret_vals.append(0)
				continue
			var ev_res: Variant = event_core.run_event(self, "Damage", target, source, eff, td, true)
			var ez: bool = (ev_res is int and int(ev_res) == 0) or (ev_res is float and float(ev_res) == 0.0)
			if not ez and (ev_res == null or EventCoreRef.is_empty_return(ev_res) or (ev_res is String and ev_res == EventCoreRef.NO_CHANGE)):
				ret_vals.append(EventCoreRef.NO_CHANGE if (cur_dmg is bool and bool(cur_dmg)) else ev_res)
				continue
			td_f = float(ev_res)
			td = 0 if td_f == 0.0 else maxi(1, int(floor(td_f)))
		var dealt: int = int((target as Object).call("damage", td, source, eff))
		if dealt != 0:
			(target as Object).set("hurt_this_turn", int((target as Object).get("hp")))
			# sim/battle.ts:2141-2155
			var from_d: String = "confusion" if eff_id == "confusion_self_hit" else (format_effect_id(eff) if eff_type != "Move" else "")
			var dmg_ev: Dictionary = {"hp": int((target as Object).get("hp")), "max_hp": int((target as Object).get("max_hp")), "amount": dealt}
			if from_d != "":
				dmg_ev["from"] = from_d
			emit_event("damage", dmg_ev, target)
		if source is Object and eff_type == "Move":
			(source as Object).set("last_damage", dealt)
			var dr: Variant = eff.get("drain", null)
			if dealt > 0 and dr is Array and (dr as Array).size() >= 2:
				var d_num: int = int((dr as Array)[0])
				var d_den: int = int((dr as Array)[1])
				# Parkland side rule (Plan §5.2, Decision 94): [1, 2] drain becomes [3, 5]; [3, 4] unchanged.
				if d_num == 1 and d_den == 2 and has_place_side_rule("drain_60pct"):
					d_num = 3
					d_den = 5
				heal(BattleActionsRef._round_half_up_div(dealt * d_num, d_den), source, target, "drain")
		if dealt > 0 and bool((target as Object).get("swollen_veil_active")):
			check_swollen_veil_hp_break(target)
		ret_vals.append(dealt)
	if instafaint:
		for i in range(target_array.size()):
			var t: Variant = target_array[i]
			if i < ret_vals.size() and not EventCoreRef.is_empty_return(ret_vals[i]) and t is Object and int((t as Object).get("hp")) <= 0:
				faint_messages(true)
	return ret_vals


func damage(d: Variant, target: Variant = null, source: Variant = null, effect: Variant = null, instafaint: bool = false) -> Variant:
	# sim/battle.ts:2192-2202 (F122c)
	var a := _event_defaults(target, source, effect)
	return spread_damage([d], [a[0]], a[1], a[2], instafaint)[0]


func direct_damage(amount: Variant, target: Variant = null, source: Variant = null, effect: Variant = null) -> int:
	# sim/battle.ts:2204-2256 (Gen 1 branch omitted; F122c)
	var a := _event_defaults(target, source, effect)
	target = a[0]; source = a[1]; effect = a[2]
	if not (target is Object) or int((target as Object).get("hp")) <= 0 or float(amount) == 0.0: return 0
	var dd_eff: Dictionary = _resolve_eff(effect)
	var dealt: int = int((target as Object).call("damage", maxi(1, int(floor(float(amount)))), source, dd_eff))
	if dealt > 0:
		if bool((target as Object).get("swollen_veil_active")):
			check_swollen_veil_hp_break(target)
		# sim/battle.ts:2245-2251
		var from_dd: String = format_effect_id(dd_eff)
		if from_dd == "":
			from_dd = format_effect_id(current_effect if not current_effect.is_empty() else active_move)
		var dd_ev: Dictionary = {"hp": int((target as Object).get("hp")), "max_hp": int((target as Object).get("max_hp")), "amount": dealt}
		if from_dd != "":
			dd_ev["from"] = from_dd
		emit_event("damage", dd_ev, target)
	if bool((target as Object).get("fainted")): faint(target)
	return dealt


func heal(amount: Variant, target: Variant = null, source: Variant = null, effect: Variant = null) -> Variant:
	# sim/battle.ts:2258-2300 (F122c)
	var a := _event_defaults(target, source, effect)
	target = a[0]; source = a[1]; effect = a[2]
	var eff: Dictionary = _resolve_eff(effect)
	var amt_f: float = float(amount)
	if amt_f != 0.0 and amt_f <= 1.0: amt_f = 1.0
	var th: Variant = event_core.run_event(self, "TryHeal", target, source, eff, int(amt_f))
	if EventCoreRef.is_empty_return(th): return th
	if not (target is Object) or int((target as Object).get("hp")) <= 0 or not bool((target as Object).get("is_active")) or int((target as Object).get("hp")) >= int((target as Object).get("max_hp")):
		return false
	var healed: Variant = (target as Object).call("heal", int(th), source, eff)
	if (healed is int and int(healed) > 0) or (healed is float and float(healed) > 0.0):
		# sim/battle.ts:2277-2294
		var from_h: String = format_effect_id(eff)
		if from_h == "" and not current_effect.is_empty():
			from_h = format_effect_id(current_effect)
		if from_h == "" and not active_move.is_empty():
			from_h = format_effect_id(active_move)
		var h_ev: Dictionary = {"hp": int((target as Object).get("hp")), "max_hp": int((target as Object).get("max_hp")), "amount": int(healed)}
		if from_h != "":
			h_ev["from"] = from_h
		emit_event("heal", h_ev, target)
	event_core.run_event(self, "Heal", target, source, eff, healed)
	return healed


func get_confusion_damage(pkmn: Object, base_power: int = 40) -> int:
	# sim/battle-actions.ts:1850-1862: calculate_stat with boosts & no events, 16-bit trunc, damage roll, min 1
	var boosts_d: Dictionary = pkmn.get("boosts")
	var atk: int = int(pkmn.call("calculate_stat", "atk", int(boosts_d.get("atk", 0))))
	var def_val: int = int(pkmn.call("calculate_stat", "def", int(boosts_d.get("def", 0))))
	var lvl: int = int(pkmn.get("level"))
	var base_dmg: int = (0 if def_val == 0 else (((((2 * lvl) / 5 + 2) * base_power * atk) / def_val) / 50)) + 2
	var dmg: int = StatsRef.trunc_int(base_dmg, 16)
	var roll: int = int(rng.damage_roll())
	dmg = (dmg * roll) / 100
	return maxi(1, dmg)


func snapshot() -> Dictionary:
	var action_order: Array[Dictionary] = _turn_action_records.duplicate(true)
	return {
		"ok": true,
		"turn": turn,
		"request": request_snapshot(),
		"action_order": action_order,
		"events": events.duplicate(true),
		"sides": [sides[0].call("snapshot"), sides[1].call("snapshot")],
		"field": field.call("snapshot"),
		"ended": ended,
		"winner": winner,
	}


func make_choices(c0: String, c1: String) -> Dictionary:
	# sim/battle.ts:2982-3028
	if sides.size() < 2:
		return {"ok": false, "error": "sides not initialized"}
	var v0 := _validate_side_choice(0, c0)
	if not bool(v0.get("ok", false)):
		return v0
	var v1 := _validate_side_choice(1, c1)
	if not bool(v1.get("ok", false)):
		return v1
	_turn_action_records.clear()
	_last_move_record = {}
	events.clear()
	_suppress_events = false
	sides[0].set("choice_actions", v0["actions"])
	sides[1].set("choice_actions", v1["actions"])
	_commit_choices()
	return snapshot()


func run_turn(choice_s0: String, choice_s1: String) -> Dictionary:
	return make_choices(choice_s0, choice_s1)


func _commit_choices() -> void:
	# sim/battle.ts:2995-3024
	update_speed()
	var old_queue: Array[Dictionary] = queue.list.duplicate()
	queue.clear()
	for s in sides:
		for act in (s.get("choice_actions") as Array):
			queue.push_choice(self, act)
	clear_request()
	queue.sort(self, event_core)
	for old_act in old_queue:
		queue.push(old_act)
	request_state = ""
	for s in sides:
		s.set("active_request", {})
		s.set("request_state", "")
	turn_loop()


func turn_loop() -> void:
	# sim/battle.ts:2935-2955
	if request_state != "":
		request_state = ""
	if not mid_turn:
		queue.insert_choice(self, {"choice": "beforeTurn"})
		queue.push_choice(self, {"choice": "residual"})
		mid_turn = true
	while not queue.is_empty():
		var action: Dictionary = queue.shift()
		run_action(action)
		if request_state != "" or ended:
			return
	end_turn()
	mid_turn = false
	queue.clear()


func run_action(action: Dictionary) -> bool:
	# sim/battle.ts:2662-2926
	var ch: String = str(action.get("choice", ""))
	var act_pkmn: Variant = action.get("pokemon", null)
	var pkmn_orig_hp: int = int((act_pkmn as Object).get("hp")) if act_pkmn is Object else 0
	var residual_pokemon: Array = []

	match ch:
		"start":
			# sim/battle.ts:2667-2700
			for s in sides:
				var pokes: Array = s.get("pokemon")
				var alive_cnt: int = 0
				for p in pokes:
					if p != null and not bool(p.get("fainted")):
						alive_cnt += 1
				s.set("pokemon_left", alive_cnt)
			for s in sides:
				for pkmn in (s.get("pokemon") as Array):
					# R8: sim/battle.ts:2676 pokemon.species.id -> pokemon_id
					var sp_eff: Dictionary = event_core.get_effect("species:%d" % int((pkmn as Object).get("pokemon_id")))
					if not sp_eff.is_empty():
						event_core.single_event(self, "BattleStart", sp_eff, (pkmn as Object).get("species_state"), pkmn)
			for s in sides:
				var pokes: Array = s.get("pokemon")
				var act_arr: Array = s.get("active")
				for i in range(act_arr.size()):
					if i >= pokes.size():
						continue
					if int(s.get("pokemon_left")) <= 0:
						act_arr[i] = pokes[i]
						pokes[i].set("fainted", true)
						pokes[i].set("hp", 0)
					else:
						if bool(pokes[i].get("fainted")) or (weariness_enabled and not can_battler_enter(pokes[i])):
							var swap_k: int = -1
							for k in range(i + 1, pokes.size()):
								if can_battler_enter(pokes[k]):
									swap_k = k
									break
							if swap_k >= 0:
								var tmp_p: Object = pokes[i]
								pokes[i] = pokes[swap_k]
								pokes[swap_k] = tmp_p
								pokes[i].set("slot", i)
								pokes[swap_k].set("slot", swap_k)
						if not bool(pokes[i].get("fainted")) and (not weariness_enabled or can_battler_enter(pokes[i])):
							switch_in(pokes[i], i, null, false)
			mid_turn = true
		"move":
			if not (act_pkmn is Object) or not bool((act_pkmn as Object).get("is_active")):
				return false
			if bool((act_pkmn as Object).get("fainted")):
				return false
			BattleActionsRef.run_move(self, action.get("move", {}), act_pkmn, null, {
				"move_slot": int(action.get("move_slot", -1)),
				"target_loc": int(action.get("target_loc", 0)),
				"source_effect": action.get("source_effect", null),
				"original_target": action.get("original_target", null),
			})
		"megaEvo":
			# sim/battle.ts:2710-2712
			if act_pkmn is Object:
				BattleActionsRef.run_mega_evo(self, act_pkmn)
		"beforeTurnMove":
			# sim/battle.ts:2727-2735
			if not (act_pkmn is Object) or not bool((act_pkmn as Object).get("is_active")) or bool((act_pkmn as Object).get("fainted")):
				return false
			var btm_mv: Dictionary = action.get("move", {})
			var btm_tgt: Object = get_target(act_pkmn, btm_mv, int(action.get("target_loc", 0)), action.get("original_target", null))
			if btm_tgt == null:
				return false
			var btm_cb: Variant = event_core.get_callback(btm_mv, "beforeTurnCallback")
			if btm_cb is Callable and (btm_cb as Callable).is_valid():
				(btm_cb as Callable).call(self, act_pkmn, btm_tgt, btm_mv)
		"priorityChargeMove":
			# sim/battle.ts:2736-2742
			if not (act_pkmn is Object) or not bool((act_pkmn as Object).get("is_active")) or bool((act_pkmn as Object).get("fainted")):
				return false
			var pcm_mv: Dictionary = action.get("move", {})
			var pcm_cb: Variant = event_core.get_callback(pcm_mv, "priorityChargeCallback")
			if pcm_cb is Callable and (pcm_cb as Callable).is_valid():
				(pcm_cb as Callable).call(self, act_pkmn, pcm_mv)
		"run":
			attempt_escape(int(action.get("side_idx", 0)))
			if ended:
				return true
		"bag", "ball":
			var bag_side: int = int(action.get("side_idx", 0))
			var bag_item_id: int = int(action.get("item_id", 0))
			var bag_res: Dictionary = BagActionsRef.execute_item(self, bag_side, bag_item_id, int(action.get("target_slot", 0)), int(action.get("move_slot", -1)))
			if bag_side == 0 and bool(bag_res.get("ok", false)) and bool(bag_res.get("consumed", false)):
				consumed_bag_items.append(int(bag_res.get("item_id", bag_item_id)))
			if ended:
				return true
		"pass":
			return false
		"instaswitch", "switch":
			var target_p: Variant = action.get("target", null)
			if act_pkmn is Object and target_p is Object:
				var sw_res: Variant = switch_in(target_p, int((act_pkmn as Object).get("slot")), action.get("source_effect", null), false)
				if sw_res is String and str(sw_res) == "cond_228_faint":
					# Gen 5+: switch cancelled when old active faints before switching out (sim/battle.ts:2763-2776).
					pass
		"runSwitch":
			if act_pkmn is Object:
				run_switch(act_pkmn)
		"beforeTurn":
			event_core.each_event(self, "BeforeTurn")
		"residual":
			if _run_swollen_extra_actions():
				return true
			_last_move_record = {}
			clear_active_move(true)
			update_speed()
			for rp in get_all_active(false):
				residual_pokemon.append([rp, int((rp as Object).get("hp"))])
			event_core.field_event(self, "Residual")

	# Phazing loop (sim/battle.ts:2818-2826)
	for s in sides:
		for b in s.get("active"):
			if b != null and bool(b.get("force_switch_flag")):
				if int(b.get("hp")) > 0:
					drag_in(b.get("side"), int(b.get("slot")))
				b.set("force_switch_flag", false)

	clear_active_move()

	# Fainting (sim/battle.ts:2832-2833)
	faint_messages()
	if ended:
		return true

	# Check fainted when queue is empty (sim/battle.ts:2837-2855)
	var next_act: Dictionary = queue.peek()
	if next_act.is_empty():
		check_fainted()
	elif str(next_act.get("choice", "")) == "instaswitch":
		return false

	# Update pass after every action except start (sim/battle.ts:2857-2865)
	if gen >= 5 and ch != "start":
		event_core.each_event(self, "Update")
		for pair in residual_pokemon:
			var rp: Object = pair[0]
			var r_orig_hp: int = int(pair[1])
			var r_mhp: int = int(rp.get("max_hp"))
			var r_hp: int = int(rp.get("hp"))
			if r_hp > 0 and r_hp * 2 <= r_mhp and r_orig_hp * 2 > r_mhp:
				event_core.run_event(self, "Ability194", rp)

	# Ability194 after runSwitch (sim/battle.ts:2867-2872)
	if ch == "runSwitch" and act_pkmn is Object:
		var mhp: int = int((act_pkmn as Object).get("max_hp"))
		var chp: int = int((act_pkmn as Object).get("hp"))
		if chp > 0 and chp * 2 <= mhp and pkmn_orig_hp * 2 > mhp:
			event_core.run_event(self, "Ability194", act_pkmn)

	# Switch requests (sim/battle.ts:2874-2912)
	var switches: Array[bool] = []
	for s in sides:
		var need_sw: bool = false
		for b in s.get("active"):
			if b != null and bool(b.call("has_switch_flag")):
				need_sw = true
				break
		switches.append(need_sw)

	for i in range(sides.size()):
		if switches[i] and can_switch(sides[i]) <= 0:
			for b in sides[i].get("active"):
				if b != null:
					b.set("switch_flag", false)
			switches[i] = false
		elif switches[i]:
			for b in sides[i].get("active"):
				if b != null and int(b.get("hp")) > 0 and bool(b.call("has_switch_flag")) and not bool(b.get("skip_before_switch_out_event_flag")):
					event_core.run_event(self, "BeforeSwitchOut", b)
					b.set("skip_before_switch_out_event_flag", true)
					faint_messages()
					if ended:
						return true
					if bool(b.get("fainted")):
						var still_sw: bool = false
						for sb in sides[i].get("active"):
							if sb != null and bool(sb.call("has_switch_flag")):
								still_sw = true
								break
						switches[i] = still_sw

	for need_sw in switches:
		if need_sw:
			make_request("switch")
			return true

	# Gen 8 dynamic speed re-sort when next action is a move (sim/battle.ts:2916-2923)
	var peek_after: Dictionary = queue.peek()
	if gen >= 8 and str(peek_after.get("choice", "")) == "move":
		update_speed()
		for qa in queue.list:
			if qa.get("pokemon", null) is Object:
				get_action_speed(qa)
		queue.sort(self, event_core)

	return false


func end_turn() -> void:
	# sim/battle.ts:1620-1798
	turn += 1
	if permanent_weather_id > 0 and int(field.get("weather_id")) != permanent_weather_id:
		field.call("set_weather", permanent_weather_id, null, null)
		(field.get("weather_state") as Dictionary).erase("duration")
	last_successful_move_this_turn = 0
	for s in sides:
		for b in s.get("active"):
			if b == null:
				continue
			b.set("move_this_turn", 0)
			b.set("newly_switched", false)
			b.set("move_last_turn_result", b.get("move_this_turn_result"))
			b.set("move_this_turn_result", EventCoreRef.NO_CHANGE)
			if turn != 1:
				b.set("used_item_this_turn", false)
				b.set("stats_raised_this_turn", false)
				b.set("stats_lowered_this_turn", false)
				b.set("hurt_this_turn", 0)
			b.set("maybe_disabled", false)
			for ms in (b.get("moves") as Array):
				(ms as Dictionary)["disabled"] = false
				(ms as Dictionary)["disabled_hidden"] = false
				(ms as Dictionary)["disabled_source"] = ""
			event_core.run_event(self, "DisableMove", b)
			for ms in (b.get("moves") as Array):
				var mid: int = int((ms as Dictionary).get("move_id", 0))
				var amv: Dictionary = lookup_move(mid)
				if not amv.is_empty():
					event_core.single_event(self, "DisableMove", amv, {}, b)
			var atk_by: Array = b.get("attacked_by")
			for i in range(atk_by.size() - 1, -1, -1):
				var atk: Dictionary = atk_by[i]
				var sr: Variant = atk.get("source_ref", null)
				var src_obj: Variant = (sr as WeakRef).get_ref() if sr is WeakRef else null
				if src_obj is Object and bool((src_obj as Object).get("is_active")):
					atk["this_turn"] = false
				else:
					atk_by.remove_at(i)
			b.set("trapped", false)
			b.set("maybe_trapped", false)
			event_core.run_event(self, "TrapPokemon", b)
			if not bool(b.call("has_type", "ghost")):
				event_core.run_event(self, "MaybeTrapPokemon", b)
			if bool(b.get("fainted")):
				continue
			b.set("active_turns", int(b.get("active_turns")) + 1)
		s.set("fainted_last_turn", bool(s.get("fainted_this_turn")))
		s.set("fainted_this_turn", false)
	make_request("move")


func switch_in(pokemon: Object, pos: int, source_effect: Variant = null, is_drag: bool = false) -> Variant:
	# sim/battle-actions.ts:62-161 (Gen 8; ability #149 waits for Slice 7/9)
	if pokemon == null or bool(pokemon.get("is_active")):
		return false
	if weariness_enabled and not WearinessRef.can_send_out(int(pokemon.get("stamina"))):
		return false
	var s: Object = pokemon.get("side")
	var active_arr: Array = s.get("active")
	if pos < 0 or pos >= active_arr.size():
		push_error("BattleState.switch_in: invalid switch position %d / %d" % [pos, active_arr.size()])
		return false
	var old_active: Object = active_arr[pos]
	var unfainted_active: Object = old_active if (old_active != null and int(old_active.get("hp")) > 0) else null
	if unfainted_active != null:
		old_active.set("being_called_back", true)
		var switch_copy_flag: String = ""
		if source_effect is Dictionary:
			var ss: Variant = (source_effect as Dictionary).get("self_switch", false)
			if ss is String and str(ss) != "":
				switch_copy_flag = str(ss)
		if not bool(old_active.get("skip_before_switch_out_event_flag")) and not is_drag:
			event_core.run_event(self, "BeforeSwitchOut", old_active)
			if gen >= 5:
				event_core.each_event(self, "Update")
		old_active.set("skip_before_switch_out_event_flag", false)
		if EventCoreRef.is_empty_return(event_core.run_event(self, "SwitchOut", old_active)):
			return false
		if int(old_active.get("hp")) <= 0:
			# Gen 5+: old active fainted before switching out (sim/battle-actions.ts:96-99).
			return "cond_228_faint"
		if int(old_active.get("ability_id")) > 0:
			event_core.single_event(self, "End", event_core.get_effect("ability:%d" % int(old_active.get("ability_id"))), old_active.get("ability_state"), old_active)
		if int(old_active.get("item_id")) > 0:
			event_core.single_event(self, "End", event_core.get_effect("item:%d" % int(old_active.get("item_id"))), old_active.get("item_state"), old_active)
		queue.cancel_action(old_active)
		if not is_drag:
			# sim/battle-actions.ts:110
			var so_d: Dictionary = {"side": int(s.get("id")), "slot": pos, "pokemon_id": int(old_active.get("pokemon_id")), "dex": int(old_active.get("species_dex"))}
			var so_from: String = format_effect_id(source_effect)
			if so_from != "":
				so_d["from"] = so_from
			emit_event("switch_out", so_d)
		if switch_copy_flag != "":
			pokemon.call("copy_volatile_from", old_active, switch_copy_flag)
		old_active.call("clear_volatile")
	if old_active != null:
		old_active.set("is_active", false)
		old_active.set("is_started", false)
		old_active.set("used_item_this_turn", false)
		old_active.set("stats_raised_this_turn", false)
		old_active.set("stats_lowered_this_turn", false)
		var new_old_pos: int = int(pokemon.get("slot"))
		old_active.set("slot", new_old_pos)
		if bool(old_active.get("fainted")):
			old_active.set("status", StatsRef.STATUS_NONE)
		pokemon.set("slot", pos)
		var pokes: Array = s.get("pokemon")
		pokes[pos] = pokemon
		pokes[new_old_pos] = old_active
	pokemon.set("is_active", true)
	pokemon.set("participated_in_battle", true)
	if int(s.get("id")) == 0 and (int(pokemon.get("item_id")) == 200 or int(pokemon.get("item_id")) == 296):
		prize_money_doubled_item = true
	pokemon.set("newly_switched", true)
	active_arr[pos] = pokemon
	var weary_dropped: bool = false
	if weariness_enabled and WearinessRef.is_weary(int(pokemon.get("stamina"))):
		weary_dropped = int(pokemon.call("boost_by", {"spe": -1})) != 0
		pokemon.call("update_speed")
	var swollen_boosts_applied: Array[String] = []
	if bool(pokemon.get("fog_swollen")) and not bool(pokemon.get("swollen_aura_applied")):
		pokemon.set("swollen_aura_applied", true)
		var a_stats: Array = pokemon.get("swollen_aura_stats") as Array
		for sv in a_stats:
			var sk := str(sv)
			if int(pokemon.call("boost_by", {sk: 1})) != 0:
				swollen_boosts_applied.append(sk)
		if not swollen_boosts_applied.is_empty():
			pokemon.call("update_speed")
	pokemon.set("active_turns", 0)
	pokemon.set("active_move_actions", 0)
	for ms in (pokemon.get("moves") as Array):
		(ms as Dictionary)["used"] = false
	var ab_id: int = int(pokemon.get("ability_id"))
	pokemon.set("ability_state", {"id": "ability:%d" % ab_id, "target_kind": "pokemon", "effect_order": next_effect_order()} if ab_id > 0 else {})
	var it_id: int = int(pokemon.get("item_id"))
	pokemon.set("item_state", {"id": "item:%d" % it_id, "target_kind": "pokemon", "effect_order": next_effect_order()} if it_id > 0 else {})
	if bool(pokemon.get("from_saved")):
		pokemon.call("update_speed")
	event_core.run_event(self, "BeforeSwitchIn", pokemon)
	var ill: Variant = pokemon.get("illusion")
	var shown_dex: int = int((ill as Object).get("species_dex")) if ill is Object else int(pokemon.get("species_dex"))
	var shown_pid: int = int((ill as Object).get("pokemon_id")) if ill is Object else int(pokemon.get("pokemon_id"))
	record_action({
		"side": int(s.get("id")),
		"kind": "drag" if is_drag else "switch",
		"dex": shown_dex,
	})
	# sim/battle-actions.ts:146-148
	var sw_ev: Dictionary = {"side": int(s.get("id")), "slot": pos, "pokemon_id": shown_pid, "dex": shown_dex, "hp": int(pokemon.get("hp")), "max_hp": int(pokemon.get("max_hp"))}
	var sw_from: String = format_effect_id(source_effect)
	if sw_from != "":
		sw_ev["from"] = sw_from
	emit_event("drag" if is_drag else "switch", sw_ev)
	if weary_dropped:
		emit_event("unboost", {"stat": "spe", "amount": 1, "from": "weariness"}, pokemon)
	if not swollen_boosts_applied.is_empty():
		emit_event("swollen_aura", {"stats": swollen_boosts_applied.duplicate()}, pokemon)
		for sb_k in swollen_boosts_applied:
			emit_event("boost", {"stat": sb_k, "amount": 1, "from": "swollen"}, pokemon)
	pokemon.set("previously_switched_in", int(pokemon.get("previously_switched_in")) + 1)
	if is_drag and gen >= 5:
		run_switch(pokemon)
	else:
		queue.insert_choice(self, {"choice": "runSwitch", "pokemon": pokemon})
	return true


func drag_in(side: Object, pos: int) -> bool:
	# sim/battle-actions.ts:162-174
	var pokemon: Object = get_random_switchable(side)
	if pokemon == null or bool(pokemon.get("is_active")):
		return false
	var active_arr: Array = side.get("active")
	if pos < 0 or pos >= active_arr.size() or active_arr[pos] == null:
		return false
	var old_active: Object = active_arr[pos]
	if int(old_active.get("hp")) <= 0:
		return false
	if EventCoreRef.is_empty_return(event_core.run_event(self, "DragOut", old_active)):
		return false
	var sw_res: Variant = switch_in(pokemon, pos, null, true)
	return sw_res is bool and bool(sw_res)


func run_switch(pokemon: Object) -> bool:
	# sim/battle-actions.ts:175-192
	var switchers_in: Array = [pokemon]
	while str(queue.peek().get("choice", "")) == "runSwitch":
		var next_sw: Dictionary = queue.shift()
		var next_p: Variant = next_sw.get("pokemon", null)
		if next_p is Object:
			switchers_in.append(next_p)
	var all_active: Array = get_all_active(true)
	event_core.speed_sort(self, all_active, func(a, b): return int(b.get("speed")) - int(a.get("speed")))
	speed_order.clear()
	for a in all_active:
		speed_order.append(int(a.call("get_field_position_value")))
	event_core.field_event(self, "SwitchIn", switchers_in)
	for p in switchers_in:
		if int(p.get("hp")) <= 0:
			continue
		p.set("is_started", true)
	return true


func check_fainted() -> void:
	# sim/battle.ts:2521-2530
	for s in sides:
		for b in s.get("active"):
			if b != null and bool(b.get("fainted")):
				b.set("status", StatsRef.STATUS_FNT)
				b.set("switch_flag", true)


func faint(pokemon: Object, source: Variant = null, effect: Variant = null) -> void:
	if pokemon != null: pokemon.call("faint", source, effect)


func faint_messages(last_first: bool = false, force_check: bool = false, do_check_win: bool = true) -> bool:
	# sim/battle.ts:2532-2601
	if ended: return false
	var length: int = faint_queue.size()
	if length == 0: return force_check and check_win()
	if last_first: faint_queue.push_front(faint_queue.pop_back())
	var faint_data: Dictionary = {}
	while not faint_queue.is_empty():
		var q_left: int = faint_queue.size()
		faint_data = faint_queue.pop_front()
		var pkmn: Object = faint_data.get("target", null)
		if pkmn == null or bool(pkmn.get("fainted")): continue
		if not EventCoreRef.is_empty_return(event_core.run_event(self, "BeforeFaint", pkmn, faint_data.get("source", null), faint_data.get("effect", null))):
			var ps: Object = pkmn.get("side")
			record_action({"side": int(ps.get("id")), "kind": "faint"})
			# sim/battle.ts:2549
			emit_event("faint", {}, pkmn)
			if int(ps.get("pokemon_left")) > 0: ps.set("pokemon_left", int(ps.get("pokemon_left")) - 1)
			if int(ps.get("total_fainted")) < 100: ps.set("total_fainted", int(ps.get("total_fainted")) + 1)
			event_core.run_event(self, "Faint", pkmn, faint_data.get("source", null), faint_data.get("effect", null))
			if int(pkmn.get("ability_id")) > 0:
				event_core.single_event(self, "End", event_core.get_effect("ability:%d" % int(pkmn.get("ability_id"))), pkmn.get("ability_state"), pkmn)
			if int(pkmn.get("item_id")) > 0:
				event_core.single_event(self, "End", event_core.get_effect("item:%d" % int(pkmn.get("item_id"))), pkmn.get("item_state"), pkmn)
			if bool(pkmn.get("forme_regression")) and not bool(pkmn.get("transformed")):
				pkmn.call("regress_base_form")
			pkmn.call("clear_volatile", false)
			pkmn.set("fainted", true)
			pkmn.set("fainted_in_battle", true)
			pkmn.set("illusion", null)
			pkmn.set("is_active", false)
			pkmn.set("is_started", false)
			if bool(pkmn.get("forme_regression")):
				pkmn.call("update_max_hp")
				pkmn.set("forme_regression", false)
			ps.set("fainted_this_turn", true)
			if faint_queue.size() >= q_left: do_check_win = true
	if do_check_win and check_win(faint_data): return true
	if not faint_data.is_empty() and length > 0:
		event_core.run_event(self, "AfterFaint", faint_data.get("target", null), faint_data.get("source", null), faint_data.get("effect", null), length)
	return false


func check_faints() -> void:
	faint_messages()


func _finish_battle(win_side: int) -> bool:
	ended = true
	winner = win_side
	if end_reason == "":
		end_reason = "ko"
	request_state = ""
	for s in sides:
		s.set("active_request", {})
		s.set("request_state", "")
	return true


func end_wild_battle(reason: String, win_side: int = -1) -> bool:
	end_reason = reason
	return _finish_battle(win_side)


static func calc_escape_f(player_eff_spe: int, wild_eff_spe: int, attempts: int) -> int:
	# Bulbapedia Gen V-VIII escape formula (Plan §4.1.3)
	return (player_eff_spe * 32) / maxi(1, wild_eff_spe / 4) + 30 * maxi(1, attempts)


func is_trapped_from_running(pkmn: Object) -> bool:
	# Plan §4.1.3: ghost / item 205 / ability #50 bypass trapping; item 272 does NOT bypass run trapping.
	if pkmn == null or (RulesRef.get_bool("B_GHOST_IMMUNE_TO_TRAP", true) and bool(pkmn.call("has_type", "ghost"))): return false
	if bool(pkmn.call("has_item", 205)) or bool(pkmn.call("has_ability", 50)): return false
	if not bool(pkmn.call("has_item", 272)) and bool(pkmn.get("trapped")): return true
	var vols: Dictionary = pkmn.get("volatiles")
	for tv in ["trapped", "partially_trapped", "cond_275", "cond_748", "cond_753"]:
		if vols.has(tv): return true
	if field != null and bool(field.call("has_pseudo_weather", "cond_587")): return true
	var fs: Object = (pkmn.get("side") as Object).call("foe_side") if pkmn.get("side") != null else null
	var foe: Object = fs.call("active_battler") if fs != null else null
	if foe != null and not bool(foe.get("fainted")):
		if (bool(foe.call("has_ability", 23)) and not bool(pkmn.call("has_ability", 23))) \
			or (bool(foe.call("has_ability", 71)) and bool(pkmn.call("is_grounded"))) \
			or (bool(foe.call("has_ability", 42)) and bool(pkmn.call("has_type", "steel"))): return true
	return false


func can_run(side_idx: int = 0) -> Dictionary:
	if not is_wild or (not can_flee and not is_alpha_battle):
		return {"ok": false, "trapped": false, "guaranteed": false, "reason": "forbidden", "error": "cannot run from this battle"}
	var pkmn: Object = sides[side_idx].call("active_battler") if (side_idx >= 0 and side_idx < sides.size()) else null
	if pkmn == null or bool(pkmn.get("fainted")):
		return {"ok": false, "trapped": false, "guaranteed": false, "reason": "no_active", "error": "no active pokemon"}
	if is_alpha_battle:
		if bool(pkmn.call("has_item", 205)):
			return {"ok": true, "trapped": false, "guaranteed": true, "reason": "item_205", "error": ""}
		return {"ok": false, "trapped": false, "guaranteed": false, "reason": "alpha_no_run", "error": "cannot run from alpha battle"}
	if RulesRef.get_bool("B_GHOST_IMMUNE_TO_TRAP", true) and bool(pkmn.call("has_type", "ghost")):
		return {"ok": true, "trapped": false, "guaranteed": true, "reason": "ghost", "error": ""}
	if bool(pkmn.call("has_item", 205)):
		return {"ok": true, "trapped": false, "guaranteed": true, "reason": "item_205", "error": ""}
	if bool(pkmn.call("has_ability", 50)):
		return {"ok": true, "trapped": false, "guaranteed": true, "reason": "ability_50", "error": ""}
	if is_trapped_from_running(pkmn):
		return {"ok": false, "trapped": true, "guaranteed": false, "reason": "trapped", "error": "active pokemon is trapped"}
	return {"ok": true, "trapped": false, "guaranteed": false, "reason": "formula", "error": ""}


func attempt_escape(side_idx: int = 0) -> Dictionary:
	var chk: Dictionary = can_run(side_idx)
	if not bool(chk.get("ok", false)):
		record_action({"side": side_idx, "kind": "run", "escaped": false, "reason": str(chk["reason"])})
		emit_event("run", {"side": side_idx, "slot": 0, "escaped": false, "reason": str(chk["reason"])})
		return {"escaped": false, "blocked": true, "guaranteed": false, "reason": str(chk["reason"]), "f": 0, "attempts": escape_attempts, "roll": -1}
	if bool(chk.get("guaranteed", false)):
		record_action({"side": side_idx, "kind": "run", "escaped": true, "reason": str(chk["reason"])})
		emit_event("run", {"side": side_idx, "slot": 0, "escaped": true, "reason": str(chk["reason"])})
		end_wild_battle("player_fled", -1)
		return {"escaped": true, "blocked": false, "guaranteed": true, "reason": str(chk["reason"]), "f": 256, "attempts": escape_attempts, "roll": -1}
	var pkmn: Object = sides[side_idx].call("active_battler")
	var foe_s: Object = sides[side_idx].call("foe_side")
	var foe: Object = foe_s.call("active_battler") if foe_s != null else null
	var p_spe: int = int(pkmn.call("get_stat", "spe", false, false))
	var w_spe: int = int(foe.call("get_stat", "spe", false, false)) if (foe != null and not bool(foe.get("fainted"))) else 0
	if foe == null or bool(foe.get("fainted")) or p_spe >= w_spe:
		record_action({"side": side_idx, "kind": "run", "escaped": true, "reason": "faster"})
		emit_event("run", {"side": side_idx, "slot": 0, "escaped": true, "reason": "faster"})
		end_wild_battle("player_fled", -1)
		return {"escaped": true, "blocked": false, "guaranteed": true, "reason": "faster", "f": 256, "attempts": escape_attempts, "roll": -1}
	escape_attempts += 1
	var f_val: int = calc_escape_f(p_spe, w_spe, escape_attempts)
	if f_val >= 256:
		record_action({"side": side_idx, "kind": "run", "escaped": true, "reason": "formula_cap", "f": f_val})
		emit_event("run", {"side": side_idx, "slot": 0, "escaped": true, "reason": "formula_cap"})
		end_wild_battle("player_fled", -1)
		return {"escaped": true, "blocked": false, "guaranteed": true, "reason": "formula_cap", "f": f_val, "attempts": escape_attempts, "roll": -1}
	var roll: int = int(rng.random_int(BattleRandomRef.DRAW_ESCAPE, 0, 255))
	var ok: bool = roll < f_val
	record_action({"side": side_idx, "kind": "run", "escaped": ok, "reason": "escaped" if ok else "failed", "f": f_val, "roll": roll})
	emit_event("run", {"side": side_idx, "slot": 0, "escaped": ok, "reason": "escaped" if ok else "failed"})
	if ok: end_wild_battle("player_fled", -1)
	return {"escaped": ok, "blocked": false, "guaranteed": false, "reason": "escaped" if ok else "failed", "f": f_val, "attempts": escape_attempts, "roll": roll}


func resolve_post_battle_items(side_idx: int = 0, apply_revert: bool = true) -> Array[int]:
	# Plan §4.1.5: wild theft/consumption/fetch persists; trainer battles revert to initial_item_id.
	var out: Array[int] = []
	if side_idx < 0 or side_idx >= sides.size(): return out
	var pokes: Array = (sides[side_idx].get("pokemon") as Array).duplicate()
	pokes.sort_custom(func(a: Object, b: Object) -> bool: return int(a.get("orig_slot")) < int(b.get("orig_slot")))
	for p in pokes:
		var resolved_id: int = int((p as Object).get("item_id")) if is_wild else int((p as Object).get("initial_item_id"))
		if not is_wild and apply_revert: (p as Object).set("item_id", resolved_id)
		out.append(resolved_id)
	return out


func get_post_battle_hooks(side_idx: int = 0) -> Dictionary:
	# Plan §4.1.6: post-battle payout and scavenging hook counters for Phase 7.
	var pickup_slots: Array[int] = []; var honey_slots: Array[int] = []
	if side_idx >= 0 and side_idx < sides.size():
		var pokes: Array = (sides[side_idx].get("pokemon") as Array).duplicate()
		pokes.sort_custom(func(a: Object, b: Object) -> bool: return int(a.get("orig_slot")) < int(b.get("orig_slot")))
		for p in pokes:
			if bool((p as Object).get("fainted")) or int((p as Object).get("item_id")) != 0: continue
			var ab: int = int((p as Object).get("base_ability_id"))
			if ab == 53: pickup_slots.append(int((p as Object).get("orig_slot")))
			elif ab == 118: honey_slots.append(int((p as Object).get("orig_slot")))
	return {"payday_coins": payday_coins, "move_603_used": move_603_used, "prize_money_doubled_item": prize_money_doubled_item, "prize_money_mult": (2 if move_603_used else 1) * (2 if prize_money_doubled_item else 1), "pickup_candidates": pickup_slots, "ability_118_candidates": honey_slots}


func check_win(faint_data: Dictionary = {}) -> bool:
	# sim/battle.ts:2603-2614: Gen 5+ last-fainted side wins when all sides are out.
	if ended: return true
	if sides.all(func(s): return int(s.get("pokemon_left")) <= 0):
		var t_obj: Variant = faint_data.get("target", null)
		var w: int = int((t_obj as Object).get("side").get("id")) if (gen > 4 and t_obj is Object and (t_obj as Object).get("side") != null) else -1
		return _finish_battle(w)
	for s in sides:
		if int(s.call("foe_pokemon_left")) <= 0:
			return _finish_battle(int(s.get("id")))
	return false


static func _clone_state_val(v: Variant, ref_map: Dictionary) -> Variant:
	if v is WeakRef:
		var obj: Variant = (v as WeakRef).get_ref()
		return weakref(ref_map[obj]) if (obj is Object and ref_map.has(obj)) else v
	if v is Object and ref_map.has(v):
		return ref_map[v]
	if v is Dictionary:
		var out: Dictionary = {}
		for k in (v as Dictionary).keys():
			out[k] = _clone_state_val((v as Dictionary)[k], ref_map)
		return out
	if v is Array:
		var out_a: Array = []
		for it in (v as Array):
			out_a.append(_clone_state_val(it, ref_map))
		return out_a
	return v


func clone_readonly_snapshot(scripted_rng: RefCounted = null) -> RefCounted:
	# Isolated read-only battle snapshot for BattleAI damage evaluation (Plan §5.1).
	var snap_rng: RefCounted = scripted_rng if scripted_rng != null else BattleRandomRef.create_policy({
		"damage_roll": 92, "crit_mode": "never", "accuracy_mode": "always", "speed_tie": 0, "all_chances": "never",
	})
	var custom_sp: Callable = _species_lookup if _has_custom_species_lookup else Callable()
	var custom_mv: Callable = _move_lookup if _has_custom_move_lookup else Callable()
	var clone: RefCounted = get_script().new(snap_rng, _cache_dir, custom_sp, custom_mv, event_core)
	clone._suppress_events = true
	for k in [
		"gen", "turn", "request_state", "mid_turn", "active_per_half", "ended", "winner", "_effect_order",
		"last_successful_move_this_turn", "field_effects_enabled", "place_field_id", "in_distortion_field",
		"difficulty_id", "weariness_enabled", "is_wild", "is_alpha_battle", "fog_bank_active", "permanent_weather_id", "can_flee", "end_reason", "escape_attempts",
		"ability_237_used", "medicine_cap", "medicine_used_count",
	]:
		clone.set(k, get(k))
	clone.speed_order = speed_order.duplicate()
	clone.mega_allowed = mega_allowed.duplicate()
	clone.last_move = last_move.duplicate(true)
	var ref_map: Dictionary = {self: clone, field: clone.field}
	var cloned_sides: Array = []
	for orig_s in sides:
		var cs := SideStateRef.new()
		cs.id = int(orig_s.get("id"))
		cs.battle = clone
		ref_map[orig_s] = cs
		for fk in ["fainted_last_turn", "fainted_this_turn", "total_fainted", "pokemon_left", "mega_used", "request_state", "forced_switches_left", "forced_passes_left"]:
			cs.set(fk, orig_s.get(fk))
		cs.active_request = (orig_s.get("active_request") as Dictionary).duplicate(true)
		var cpokes: Array = []
		for orig_b in (orig_s.get("pokemon") as Array):
			var cb: RefCounted = orig_b.call("clone_snapshot", cs)
			ref_map[orig_b] = cb
			cpokes.append(cb)
		cs.pokemon = cpokes
		cloned_sides.append(cs)
	clone.sides = cloned_sides
	for si in range(sides.size()):
		var orig_s: Object = sides[si]
		var cs: Object = cloned_sides[si]
		var act_arr: Array = []
		for ab in (orig_s.get("active") as Array):
			act_arr.append(ref_map.get(ab, null) if ab is Object else null)
		cs.active = act_arr
		cs.side_conditions = _clone_state_val(orig_s.get("side_conditions"), ref_map) as Dictionary
		var cslots: Array[Dictionary] = []
		for sl in (orig_s.get("slot_conditions") as Array):
			cslots.append(_clone_state_val(sl, ref_map) as Dictionary)
		cs.slot_conditions = cslots
		var orig_pokes: Array = orig_s.get("pokemon")
		var c_pokes: Array = cs.pokemon
		for bi in range(orig_pokes.size()):
			var ob: Object = orig_pokes[bi]
			var cb: Object = c_pokes[bi]
			cb.status_state = _clone_state_val(ob.get("status_state"), ref_map) as Dictionary
			cb.volatiles = _clone_state_val(ob.get("volatiles"), ref_map) as Dictionary
			cb.ability_state = _clone_state_val(ob.get("ability_state"), ref_map) as Dictionary
			cb.item_state = _clone_state_val(ob.get("item_state"), ref_map) as Dictionary
			cb.species_state = _clone_state_val(ob.get("species_state"), ref_map) as Dictionary
			var cab: Array[Dictionary] = []
			for ab_e in (ob.get("attacked_by") as Array):
				cab.append(_clone_state_val(ab_e, ref_map) as Dictionary)
			cb.attacked_by = cab
			var o_ill: Variant = ob.get("illusion")
			if o_ill is Object and ref_map.has(o_ill):
				cb.illusion = ref_map[o_ill]
	clone.field.weather_id = int(field.get("weather_id"))
	clone.field.weather_state = _clone_state_val(field.get("weather_state"), ref_map) as Dictionary
	clone.field.terrain_id = int(field.get("terrain_id"))
	clone.field.terrain_state = _clone_state_val(field.get("terrain_state"), ref_map) as Dictionary
	clone.field.pseudo_weather = _clone_state_val(field.get("pseudo_weather"), ref_map) as Dictionary
	return clone


static func _to_bool_setting(v: Variant, default_val: bool) -> bool:
	if v is bool:
		return bool(v)
	if v is int or v is float:
		return int(v) != 0
	return default_val


func get_consumed_bag_item_counts() -> Dictionary:
	var counts: Dictionary = {}
	for iid in consumed_bag_items:
		counts[iid] = int(counts.get(iid, 0)) + 1
	return counts


func setup_wild_from_party(party_instances: Array, wild_instance: Object, settings: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	# Headless wild battle bootstrap from saved PokemonInstance party & battle_settings (Item 120, §3.7).
	if party_instances.is_empty() or wild_instance == null:
		return {"ok": false, "error": "empty_party_or_wild"}
	var db: Variant = opts.get("db", null)
	var eff_settings: Dictionary = settings
	if eff_settings.is_empty() and db is Object and (db as Object).has_method("get_battle_settings"):
		eff_settings = (db as Object).call("get_battle_settings") as Dictionary
	var alpha_mode: bool = bool(opts.get("alpha", false))
	is_wild = true
	is_alpha_battle = alpha_mode
	can_flee = false if alpha_mode else bool(opts.get("can_flee", true))
	var has_keystone: bool = _to_bool_setting(eff_settings.get("has_keystone", false), false)
	mega_allowed = [has_keystone, false]
	field_effects_enabled = bool(opts["field_effects_enabled"]) if opts.has("field_effects_enabled") else _to_bool_setting(eff_settings.get("field_effects_enabled", true), true)
	var enc_zone: String = str(opts.get("encounter_zone", opts.get("zone", opts.get("place_field_id", "")))).strip_edges()
	place_field_id = str(opts.get("place_field_id", opts.get("zone", enc_zone)))
	in_distortion_field = bool(opts.get("in_distortion_field", false))
	apply_difficulty(str(eff_settings.get("difficulty", "standard")))
	_apply_trial_battle_opts(opts)
	weariness_enabled = bool(opts.get("weariness_enabled", true))
	var c_ctx: Dictionary = (opts.get("catch_context", {}) as Dictionary).duplicate(true) if opts.get("catch_context", null) is Dictionary else {}
	if not c_ctx.has("encounter_zone"):
		c_ctx["encounter_zone"] = enc_zone
	for ck in ["is_night", "is_haunted_interior", "is_water_encounter", "is_fishing", "dex_caught", "species_already_caught"]:
		if opts.has(ck) and not c_ctx.has(ck):
			c_ctx[ck] = opts[ck]
	if db is Object and (db as Object).has_method("get_pokedex_caught_count"):
		if not c_ctx.has("dex_caught"):
			c_ctx["dex_caught"] = int((db as Object).call("get_pokedex_caught_count"))
		if not c_ctx.has("species_already_caught") and (db as Object).has_method("get_pokedex_entry"):
			var pe: Dictionary = (db as Object).call("get_pokedex_entry", int(wild_instance.get("dex"))) as Dictionary
			c_ctx["species_already_caught"] = int(pe.get("caught", 0)) == 1
	catch_context = c_ctx
	var ml: Callable = _move_lookup if _has_custom_move_lookup else Callable()
	var party_specs: Array = []
	for p_v in party_instances:
		if p_v is Object:
			party_specs.append((p_v as Object).call("to_battle_spec", ml, _cache_dir))
	if party_specs.is_empty():
		return {"ok": false, "error": "empty_party_specs"}
	var wild_spec: Dictionary = wild_instance.call("to_battle_spec", ml, _cache_dir) as Dictionary
	if bool(opts.get("fog_swollen", false)):
		wild_spec["fog_swollen"] = true
		if opts.has("swollen_aura_stats") and opts["swollen_aura_stats"] is Array:
			wild_spec["swollen_aura_stats"] = (opts["swollen_aura_stats"] as Array).duplicate()
	if is_alpha_battle:
		wild_spec["alpha_mult"] = ALPHA_STAT_MULT
		if wild_spec.has("start_hp") and int(wild_spec["start_hp"]) > 0:
			wild_spec["start_hp"] = int(wild_spec["start_hp"]) * ALPHA_STAT_MULT
	setup_sides(party_specs, [wild_spec])
	_apply_permanent_weather_if_set()
	var enc_kind: String = "boss_legendary" if (is_alpha_battle or bool(opts.get("fog_swollen", false)) or bool(opts.get("is_boss_legendary", false))) else "wild"
	return {
		"ok": true,
		"wild_tier": BattleAIRef.get_tier_for_encounter(difficulty_id, enc_kind),
		"has_keystone": has_keystone,
		"difficulty_id": difficulty_id,
		"field_effects_enabled": field_effects_enabled,
	}


func setup_trainer_from_party(party_instances: Array, enemy_instances: Array, settings: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	# Headless map trainer battle bootstrap from saved PokemonInstance party & quest team (Item 165a / §3.10).
	if party_instances.is_empty() or enemy_instances.is_empty():
		return {"ok": false, "error": "empty_party_or_enemy"}
	var db: Variant = opts.get("db", null)
	var eff_settings: Dictionary = settings
	if eff_settings.is_empty() and db is Object and (db as Object).has_method("get_battle_settings"):
		eff_settings = (db as Object).call("get_battle_settings") as Dictionary
	is_wild = false
	is_alpha_battle = false
	can_flee = false
	var has_keystone: bool = _to_bool_setting(eff_settings.get("has_keystone", false), false)
	var enemy_mega: bool = bool(opts.get("enemy_mega_allowed", false))
	mega_allowed = [has_keystone, enemy_mega]
	field_effects_enabled = bool(opts["field_effects_enabled"]) if opts.has("field_effects_enabled") else _to_bool_setting(eff_settings.get("field_effects_enabled", true), true)
	var enc_zone: String = str(opts.get("encounter_zone", opts.get("zone", opts.get("place_field_id", "")))).strip_edges()
	place_field_id = str(opts.get("place_field_id", opts.get("zone", enc_zone)))
	in_distortion_field = bool(opts.get("in_distortion_field", false))
	apply_difficulty(str(eff_settings.get("difficulty", "standard")))
	_apply_trial_battle_opts(opts)
	weariness_enabled = bool(opts.get("weariness_enabled", true))
	catch_context = {}
	var ml: Callable = _move_lookup if _has_custom_move_lookup else Callable()
	var party_specs: Array = []
	for p_v in party_instances:
		if p_v is Object:
			party_specs.append((p_v as Object).call("to_battle_spec", ml, _cache_dir))
	var enemy_specs: Array = []
	for e_v in enemy_instances:
		if e_v is Object:
			enemy_specs.append((e_v as Object).call("to_battle_spec", ml, _cache_dir))
	if party_specs.is_empty() or enemy_specs.is_empty():
		return {"ok": false, "error": "empty_battle_specs"}
	setup_sides(party_specs, enemy_specs)
	_apply_permanent_weather_if_set()
	return {
		"ok": true,
		"trainer_tier": BattleAIRef.get_tier_for_encounter(difficulty_id, "trainer"),
		"has_keystone": has_keystone,
		"difficulty_id": difficulty_id,
		"field_effects_enabled": field_effects_enabled,
	}


func _apply_trial_battle_opts(opts: Dictionary) -> void:
	fog_bank_active = bool(opts.get("fog_bank", false))
	permanent_weather_id = maxi(0, int(opts.get("permanent_weather", 0)))
	if opts.has("medicine_cap_override"):
		var ov_cap: int = int(opts["medicine_cap_override"])
		if ov_cap >= 0:
			medicine_cap = ov_cap if medicine_cap < 0 else mini(medicine_cap, ov_cap)


func _apply_permanent_weather_if_set() -> void:
	if permanent_weather_id > 0:
		field.call("set_weather", permanent_weather_id, null, null)
		(field.get("weather_state") as Dictionary).erase("duration")


func check_swollen_veil_hp_break(target: Object) -> void:
	if target == null or not bool(target.get("swollen_veil_active")):
		return
	var hp_v: int = int(target.get("hp"))
	var mhp_v: int = maxi(1, int(target.get("max_hp")))
	if hp_v * 2 <= mhp_v:
		target.set("swollen_veil_active", false)
		emit_event("swollen_veil_break", {"se_hits": int(target.get("swollen_veil_se_hits")), "low_hp": true}, target)


func record_swollen_se_hit(target: Object) -> void:
	if target == null or not bool(target.get("swollen_veil_active")):
		return
	var next_hits: int = int(target.get("swollen_veil_se_hits")) + 1
	target.set("swollen_veil_se_hits", next_hits)
	if next_hits >= 3:
		target.set("swollen_veil_active", false)
		emit_event("swollen_veil_break", {"se_hits": next_hits, "low_hp": false}, target)


func _run_swollen_extra_actions() -> bool:
	# Design long game §4.5: fog-swollen Pokémon act twice per turn at or below half HP.
	for s in sides:
		var side_id: int = int(s.get("id"))
		for b_v in (s.get("active") as Array):
			if not (b_v is Object):
				continue
			var pkmn: Object = b_v as Object
			if not bool(pkmn.get("fog_swollen")) or bool(pkmn.get("fainted")):
				continue
			var hp_v: int = int(pkmn.get("hp"))
			var mhp_v: int = maxi(1, int(pkmn.get("max_hp")))
			if hp_v <= 0 or hp_v * 2 > mhp_v:
				continue
			if int(pkmn.get("swollen_extra_action_used_turn")) == turn:
				continue
			var foe_side: Object = sides[1 - side_id] if sides.size() > 1 else null
			var foe_act: Object = foe_side.call("active_battler") if foe_side != null else null
			if foe_act == null or bool(foe_act.get("fainted")):
				continue
			pkmn.set("swollen_extra_action_used_turn", turn)
			var pick: Dictionary = BattleAIRef.choose_action(self, side_id, BattleAIRef.TIER_BOSS_LEGENDARY, rng)
			var mid: int = int(pick.get("move_id", 0))
			var slot_idx: int = int(pick.get("slot", -1))
			if mid <= 0:
				var legal: Array = BattleAIRef.get_legal_move_slots(self, side_id)
				if legal.is_empty():
					continue
				mid = int((legal[0] as Dictionary).get("move_id", 165))
				slot_idx = int((legal[0] as Dictionary).get("slot", -1))
			var mv_data: Dictionary = lookup_move(mid)
			if mv_data.is_empty():
				continue
			emit_event("swollen_extra_action", {}, pkmn)
			BattleActionsRef.run_move(self, mv_data, pkmn, foe_act, {"move_slot": slot_idx, "target_loc": 1})
			for ph_s in sides:
				for ph_b in (ph_s.get("active") as Array):
					if ph_b != null and bool(ph_b.get("force_switch_flag")):
						if int(ph_b.get("hp")) > 0:
							drag_in(ph_b.get("side"), int(ph_b.get("slot")))
						ph_b.set("force_switch_flag", false)
			clear_active_move()
			faint_messages()
			if ended:
				return true
			check_fainted()
			for sw_s in sides:
				for sw_b in (sw_s.get("active") as Array):
					if sw_b is Object and bool((sw_b as Object).call("has_switch_flag")) and can_switch(sw_s) > 0:
						queue.push_choice(self, {"choice": "residual"})
						make_request("switch")
						return true
	return false


static func _sync_battler_moves_to_instance(battler: Object, inst: Object, restore_full_pp: bool = false) -> void:
	var b_moves: Array = battler.get("base_moves")
	var i_moves: Array = inst.get("moves")
	for k in range(mini(b_moves.size(), i_moves.size())):
		if b_moves[k] is Dictionary and i_moves[k] is Dictionary:
			var bm: Dictionary = b_moves[k]
			var im: Dictionary = i_moves[k]
			var max_pp: int = maxi(1, int(bm.get("max_pp", im.get("pp_max", 10))))
			im["pp"] = max_pp if restore_full_pp else StatsRef.clamp_int(int(bm.get("pp", max_pp)), 0, max_pp)
			im["pp_max"] = max_pp


func apply_outcome_to_party_and_db(db: Object, party_instances: Array, wild_instance: Object, ctx: Dictionary = {}) -> Dictionary:
	# Write post-battle party state, EXP/EVs, caught Pokemon, bag deductions, and Pokedex back to SQLite (Item 120).
	if sides.size() < 2:
		return {"ok": false, "error": "sides_not_initialized"}
	var resolved_items: Array[int] = resolve_post_battle_items(0, false)
	var participated_uids: Array = []
	for b_v in (sides[0].get("pokemon") as Array):
		if not (b_v is Object):
			continue
		var b: Object = b_v
		var oslot: int = int(b.get("orig_slot"))
		if oslot < 0 or oslot >= party_instances.size():
			continue
		var inst: Object = party_instances[oslot]
		if inst == null:
			continue
		var is_fainted: bool = bool(b.get("fainted")) or int(b.get("hp")) <= 0
		inst.set("current_hp", 0 if is_fainted else StatsRef.clamp_int(int(b.get("hp")), 0, int(b.get("max_hp"))))
		var b_st: int = int(b.get("status"))
		if is_fainted or b_st == StatsRef.STATUS_FNT or b_st <= 0:
			inst.set("status", StatsRef.STATUS_NONE)
			inst.set("sleep_turns", 0)
		else:
			inst.set("status", StatsRef.clamp_int(b_st, 0, 6))
			var s_st: Dictionary = b.get("status_state")
			inst.set("sleep_turns", StatsRef.clamp_int(int(s_st.get("time", 0)), 0, 4) if int(inst.get("status")) == StatsRef.STATUS_SLP else 0)
		_sync_battler_moves_to_instance(b, inst)
		if oslot < resolved_items.size():
			inst.set("held_item_id", int(resolved_items[oslot]))
		var part: bool = bool(b.get("participated_in_battle"))
		if part:
			participated_uids.append(str(inst.get("uid")))
		if weariness_enabled:
			inst.set("stamina", WearinessRef.apply_battle_cost(int(inst.get("stamina")), part, bool(b.get("fainted_in_battle")), difficulty_id))
		inst.set("recoil_damage_taken", 0 if is_fainted else maxi(0, int(b.get("recoil_damage_taken"))))
		var umc: Variant = b.get("used_move_counts")
		if umc is Dictionary:
			var str_counts: Dictionary = {}
			for mk in (umc as Dictionary).keys():
				var cnt: int = int((umc as Dictionary)[mk])
				if int(mk) > 0 and cnt > 0:
					str_counts[str(int(mk))] = cnt
			inst.set("used_move_counts_json", JSON.stringify(str_counts))
	var wild_pokes: Array = sides[1].get("pokemon")
	var wild_b: Object = wild_pokes[0] if (not wild_pokes.is_empty() and wild_pokes[0] is Object) else null
	var wild_defeated: bool = (end_reason == "ko" and winner == 0) or (wild_b != null and bool(wild_b.get("fainted")))
	var enemy_list: Array = ctx.get("enemy_instances", []) as Array if ctx.get("enemy_instances") is Array else []
	var exp_results: Array[Dictionary] = []
	var per_sp: Dictionary = (ctx.get("party_species_by_dex", {}) as Dictionary).duplicate(false) if ctx.get("party_species_by_dex", null) is Dictionary else {}
	if _has_custom_species_lookup:
		for inst_v in party_instances:
			if inst_v is Object:
				var pdex: int = int((inst_v as Object).get("dex"))
				if not per_sp.has(pdex):
					per_sp[pdex] = lookup_species(pdex, str((inst_v as Object).call("effective_form")))
	var g_opts: Dictionary = {
		"cache_dir": _cache_dir,
		"party_species_by_dex": per_sp,
		"move_lookup": _move_lookup if _has_custom_move_lookup else Callable(),
	}
	if ctx.has("learnset"):
		g_opts["learnset"] = ctx["learnset"]
	if not enemy_list.is_empty():
		for eb_v in wild_pokes:
			if not (eb_v is Object): continue
			var eb: Object = eb_v as Object
			if not (bool(eb.get("fainted")) or int(eb.get("hp")) <= 0): continue
			var eslot: int = int(eb.get("orig_slot"))
			if eslot < 0 or eslot >= enemy_list.size() or not (enemy_list[eslot] is Object): continue
			var ein: Object = enemy_list[eslot] as Object
			var esp: Dictionary = lookup_species(int(ein.get("dex")), str(ein.call("effective_form")))
			var er_sub: Array[Dictionary] = GrowthRef.award_defeat_rewards(party_instances, participated_uids, esp, int(ein.get("level")), g_opts)
			exp_results.append_array(er_sub)
	elif (wild_defeated or end_reason == "caught") and wild_instance != null:
		var wild_sp: Dictionary = ctx.get("wild_species_data", {})
		if wild_sp.is_empty():
			wild_sp = lookup_species(int(wild_instance.get("dex")), str(wild_instance.call("effective_form")))
		exp_results = GrowthRef.award_defeat_rewards(party_instances, participated_uids, wild_sp, int(wild_instance.get("level")), g_opts)
	var is_caught: bool = (end_reason == "caught" and caught_pokemon != null and wild_instance != null)
	if is_caught:
		var cb: Object = caught_pokemon
		var post_catch: Dictionary = last_catch_result.get("post_catch", {}) if last_catch_result.get("post_catch", null) is Dictionary else {}
		var bid: int = caught_ball_id if caught_ball_id > 0 else int(post_catch.get("ball_item_id", 4))
		wild_instance.set("ball_item_id", maxi(1, bid))
		var amult: int = maxi(1, int(cb.get("alpha_mult")))
		var save_max_hp: int = maxi(1, int(cb.get("max_hp")) / amult)
		if bool(post_catch.get("heal_full", false)):
			wild_instance.set("current_hp", save_max_hp)
			wild_instance.set("status", StatsRef.STATUS_NONE)
			wild_instance.set("sleep_turns", 0)
		else:
			var raw_hp: int = int(cb.get("hp"))
			var saved_hp: int = ceili(float(raw_hp) / float(amult)) if amult > 1 else raw_hp
			wild_instance.set("current_hp", StatsRef.clamp_int(saved_hp, 1, save_max_hp))
			var wst: int = StatsRef.clamp_int(int(cb.get("status")), 0, 6)
			wild_instance.set("status", wst)
			var ws_st: Dictionary = cb.get("status_state")
			wild_instance.set("sleep_turns", StatsRef.clamp_int(int(ws_st.get("time", 0)), 0, 4) if wst == StatsRef.STATUS_SLP else 0)
		var set_fr: int = int(post_catch.get("set_friendship", -1))
		if set_fr >= 0:
			wild_instance.set("friendship", StatsRef.clamp_int(set_fr, 0, 255))
		_sync_battler_moves_to_instance(cb, wild_instance, amult > 1)
		wild_instance.set("held_item_id", maxi(0, int(cb.get("item_id"))))
		if amult > 1 and wild_instance.has_method("recalc_stats"):
			var c_sp: Dictionary = ctx.get("wild_species_data", {})
			if c_sp.is_empty():
				c_sp = lookup_species(int(wild_instance.get("dex")), str(wild_instance.call("effective_form")))
			wild_instance.call("recalc_stats", c_sp, _cache_dir)
		if ctx.has("caught_area_id"): wild_instance.set("caught_area_id", str(ctx["caught_area_id"]))
		if ctx.has("caught_cell_x"): wild_instance.set("caught_cell_x", int(ctx["caught_cell_x"]))
		if ctx.has("caught_cell_y"): wild_instance.set("caught_cell_y", int(ctx["caught_cell_y"]))
		if ctx.has("caught_category"): wild_instance.set("caught_category", str(ctx["caught_category"]))
		if ctx.has("caught_game_day"): wild_instance.set("caught_game_day", maxi(0, int(ctx["caught_game_day"])))
	var caught_placement: Dictionary = {}
	var bag_shortfalls: Array[int] = []
	if db != null and bool(db.call("is_open")):
		var own_tx: bool = not bool(db.get("_in_transaction"))
		if own_tx and not bool(db.call("begin_transaction")):
			return {"ok": false, "error": str(db.get("last_error"))}
		var ok: bool = true
		for inst_v in party_instances:
			if inst_v is Object:
				if not bool(db.call("save_pokemon_instance", inst_v)):
					ok = false
					break
		if ok and bool(ctx.get("consume_bag_items", true)):
			for iid in consumed_bag_items:
				if not bool(db.call("consume_inventory_item", iid, 1)):
					bag_shortfalls.append(iid)
		if ok and is_caught:
			caught_placement = db.call("add_to_party_or_box", wild_instance) as Dictionary
			if not bool(caught_placement.get("ok", false)):
				ok = false
			elif not bool(db.call("mark_pokedex_caught", int(wild_instance.get("dex")), int(wild_instance.get("caught_cell_x")), int(wild_instance.get("caught_cell_y")), str(wild_instance.get("caught_category")), int(wild_instance.get("caught_game_day")))):
				ok = false
		elif ok and not enemy_list.is_empty():
			for ein_v in enemy_list:
				if ein_v is Object and not bool(db.call("mark_pokedex_seen", int((ein_v as Object).get("dex")))):
					ok = false
					break
		elif ok and wild_instance != null:
			if not bool(db.call("mark_pokedex_seen", int(wild_instance.get("dex")))):
				ok = false
			if ok and wild_defeated and bool(ctx.get("is_legendary", false)):
				if not bool(db.call("mark_pokedex_defeated_legendary", int(wild_instance.get("dex")))):
					ok = false
		if own_tx:
			if ok:
				db.call("commit_transaction")
			else:
				db.call("rollback_transaction")
		if not ok:
			return {"ok": false, "error": str(db.get("last_error")), "caught_placement": caught_placement}
	return {
		"ok": true,
		"end_reason": end_reason,
		"winner": winner,
		"exp_results": exp_results,
		"consumed_items": consumed_bag_items.duplicate(),
		"bag_shortfalls": bag_shortfalls,
		"caught_placement": caught_placement,
		"post_battle_hooks": get_post_battle_hooks(0),
	}
