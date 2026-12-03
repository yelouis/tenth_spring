# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Battle field state mirroring pokemon-showdown@0.11.11 sim/field.ts:39-230.

const EventCoreRef := preload("res://battle/event_core.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const WEATHER_NONE: int = 0
const WEATHER_RAIN: int = 1
const WEATHER_SUN: int = 2
const WEATHER_SAND: int = 3
const WEATHER_HAIL: int = 4
const WEATHER_STRONG_WIND: int = 5

const TERRAIN_NONE: int = 0
const TERRAIN_ELECTRIC: int = 1
const TERRAIN_GRASSY: int = 2
const TERRAIN_MISTY: int = 3
const TERRAIN_PSYCHIC: int = 4

var _battle_ref: WeakRef = null
var battle: Object:
	get:
		return _battle_ref.get_ref() if _battle_ref != null else null
	set(v):
		_battle_ref = weakref(v) if v != null else null
var weather_id: int = WEATHER_NONE
var weather_state: Dictionary = {}
var terrain_id: int = TERRAIN_NONE
var terrain_state: Dictionary = {}
var pseudo_weather: Dictionary = {}


func _resolve_source(source: Variant) -> Variant:
	if source == null and battle != null and not (battle.get("event") as Dictionary).is_empty():
		source = (battle.get("event") as Dictionary).get("target", null)
	if source is String and str(source) == "debug" and battle != null and not (battle.get("sides") as Array).is_empty():
		source = (battle.get("sides") as Array)[0].call("active_battler")
	return source


func _resolve_source_effect(source_effect: Variant) -> Variant:
	if source_effect == null and battle != null and not (battle.get("current_effect") as Dictionary).is_empty():
		return battle.get("current_effect")
	return source_effect


func _init_field_state(eff_key: String, status: Dictionary, source: Variant, source_effect: Variant) -> Dictionary:
	# Leave target_kind unset until first run_event (sim/field.ts + F119).
	var st: Dictionary = {"id": eff_key, "effect_order": int(battle.call("next_effect_order")) if battle != null else 0}
	if source is Object:
		st["source_ref"] = weakref(source)
		if (source as Object).has_method("get_slot"): st["source_slot"] = str((source as Object).call("get_slot"))
	if status.has("duration"): st["duration"] = int(status["duration"])
	if status.has("duration_callback") and status["duration_callback"] is Callable:
		st["duration"] = int((status["duration_callback"] as Callable).call(battle, source, source, source_effect))
	return st


static func _matches_id(cur: int, target_val: Variant) -> bool:
	if target_val is Array:
		for v in (target_val as Array):
			if cur == int(v): return true
		return false
	return cur == int(target_val)


func set_weather(wid: int, source: Variant = null, source_effect: Variant = null) -> Variant:
	# sim/field.ts:39-89
	if wid <= WEATHER_NONE: return false
	source_effect = _resolve_source_effect(source_effect)
	source = _resolve_source(source)
	var eff_key: String = "weather:%d" % wid
	var ec: Object = battle.get("event_core") if battle != null else null
	var status: Dictionary = ec.get_effect(eff_key) if ec != null else {}
	if status.is_empty(): status = {"id": eff_key, "effect_type": "Weather", "duration": 5}
	if weather_id == wid:
		var se_type: String = EventCoreRef.effect_type_of(source_effect as Dictionary) if source_effect is Dictionary else ""
		if se_type == "Ability":
			if (battle == null or int(battle.get("gen")) > 5) or int(weather_state.get("duration", 0)) == 0: return false
		elif (battle == null or int(battle.get("gen")) > 2) or wid == WEATHER_SAND: return false
	if source is Object and ec != null:
		var res: Variant = ec.run_event(battle, "SetWeather", source, source, status)
		if EventCoreRef.is_empty_return(res):
			if res is bool and not bool(res) and source_effect is Dictionary and int((source_effect as Dictionary).get("weather", 0)) > 0:
				battle.call("mark_last_move", "failed", true)
			return EventCoreRef.NULL
	var prev_w: int = weather_id
	var prev_st: Dictionary = weather_state
	weather_id = wid
	weather_state = _init_field_state(eff_key, status, source, source_effect)
	if ec != null:
		if EventCoreRef.is_empty_return(ec.single_event(battle, "FieldStart", status, weather_state, self, source, source_effect)):
			weather_id = prev_w; weather_state = prev_st; return false
		if battle != null:
			# data/conditions.ts:499,572,647,677,741
			var w_ev: Dictionary = {"weather_id": wid, "phase": "start"}
			var wf: String = str(battle.call("format_effect_id", source_effect))
			if wf != "": w_ev["from"] = wf
			battle.call("emit_event", "weather", w_ev)
		ec.each_event(battle, "WeatherChange", source_effect)
	elif battle != null:
		battle.call("emit_event", "weather", {"weather_id": wid, "phase": "start"})
	return true


func clear_weather() -> bool:
	# sim/field.ts:91-99
	if weather_id == WEATHER_NONE: return false
	var prev_id: int = weather_id
	var prev_st: Dictionary = weather_state
	if battle != null:
		battle.get("event_core").single_event(battle, "FieldEnd", battle.get("event_core").get_effect("weather:%d" % prev_id), prev_st, self)
	weather_id = WEATHER_NONE
	weather_state = {}
	if battle != null:
		# data/conditions.ts:511,589,660,690,749
		battle.call("emit_event", "weather", {"weather_id": prev_id, "phase": "end"})
		battle.get("event_core").each_event(battle, "WeatherChange")
	return true


func effective_weather() -> int:
	# sim/field.ts:101-104
	return WEATHER_NONE if suppressing_weather() else weather_id


func suppressing_weather() -> bool:
	# sim/field.ts:106-116: active non-fainted battler whose ability has suppresses_weather
	if battle == null: return false
	for s in battle.get("sides"):
		for p in s.get("active"):
			if p != null and not bool(p.get("fainted")) and not bool(p.call("ignoring_ability")):
				var aid: int = int(p.get("ability_id"))
				if aid > 0 and bool(AssetDBRef.ability_meta(aid).get("suppresses_weather", false)) and not bool((p.get("ability_state") as Dictionary).get("ending", false)):
					return true
	return false


func is_weather(weather: Variant) -> bool:
	# sim/field.ts:118-124
	return _matches_id(effective_weather(), weather)


func get_weather() -> Dictionary:
	return battle.get("event_core").get_effect("weather:%d" % weather_id) if (weather_id != WEATHER_NONE and battle != null) else {}


func set_terrain(tid: int, source: Variant = null, source_effect: Variant = null) -> bool:
	# sim/field.ts:130-157
	if tid <= TERRAIN_NONE: return false
	source_effect = _resolve_source_effect(source_effect)
	source = _resolve_source(source)
	if terrain_id == tid: return false
	var eff_key: String = "terrain:%d" % tid
	var ec: Object = battle.get("event_core") if battle != null else null
	var status: Dictionary = ec.get_effect(eff_key) if ec != null else {}
	if status.is_empty(): status = {"id": eff_key, "effect_type": "Terrain", "duration": 5}
	var prev_t: int = terrain_id
	var prev_st: Dictionary = terrain_state
	terrain_id = tid
	terrain_state = _init_field_state(eff_key, status, source, source_effect)
	if ec != null:
		if EventCoreRef.is_empty_return(ec.single_event(battle, "FieldStart", status, terrain_state, self, source, source_effect)):
			terrain_id = prev_t; terrain_state = prev_st; return false
		if battle != null:
			# data/moves.ts:4525,7701,12181,14125
			var t_ev: Dictionary = {"terrain_id": tid, "phase": "start"}
			var tf: String = str(battle.call("format_effect_id", source_effect))
			if tf != "": t_ev["from"] = tf
			battle.call("emit_event", "terrain", t_ev)
		ec.each_event(battle, "TerrainChange", source_effect)
	elif battle != null:
		battle.call("emit_event", "terrain", {"terrain_id": tid, "phase": "start"})
	return true


func clear_terrain() -> bool:
	# sim/field.ts:159-167
	if terrain_id == TERRAIN_NONE: return false
	var prev_id: int = terrain_id
	var prev_st: Dictionary = terrain_state
	if battle != null:
		battle.get("event_core").single_event(battle, "FieldEnd", battle.get("event_core").get_effect("terrain:%d" % prev_id), prev_st, self)
	terrain_id = TERRAIN_NONE
	terrain_state = {}
	if battle != null:
		# data/moves.ts:4546,7722,12202,14147
		battle.call("emit_event", "terrain", {"terrain_id": prev_id, "phase": "end"})
		battle.get("event_core").each_event(battle, "TerrainChange")
	return true


func effective_terrain(target: Variant = null) -> int:
	# sim/field.ts:169-172
	if battle != null:
		if target == null and not (battle.get("event") as Dictionary).is_empty():
			target = (battle.get("event") as Dictionary).get("target", null)
		if EventCoreRef.is_empty_return(battle.get("event_core").run_event(battle, "TryTerrain", target)):
			return TERRAIN_NONE
	return terrain_id


func is_terrain(terrain: Variant, target: Variant = null) -> bool:
	# sim/field.ts:174-180
	return _matches_id(effective_terrain(target), terrain)


func get_terrain() -> Dictionary:
	return battle.get("event_core").get_effect("terrain:%d" % terrain_id) if (terrain_id != TERRAIN_NONE and battle != null) else {}


func add_pseudo_weather(cond_id: String, source: Variant = null, source_effect: Variant = null) -> Variant:
	# sim/field.ts:186-216
	if cond_id == "": return false
	source = _resolve_source(source)
	var ec: Object = battle.get("event_core") if battle != null else null
	var status: Dictionary = ec.get_effect(cond_id) if ec != null else {}
	if status.is_empty(): status = {"id": cond_id, "effect_type": "Condition"}
	if pseudo_weather.has(cond_id):
		if ec == null or not ec.has_callback(status, "onFieldRestart"): return false
		return ec.single_event(battle, "FieldRestart", status, pseudo_weather[cond_id], self, source, source_effect)
	var st: Dictionary = _init_field_state(cond_id, status, source, source_effect)
	pseudo_weather[cond_id] = st
	if ec != null:
		if EventCoreRef.is_empty_return(ec.single_event(battle, "FieldStart", status, st, self, source, source_effect)):
			pseudo_weather.erase(cond_id); return false
		if battle != null:
			# data/moves.ts:7778,10777,19956,20985
			var pw_ev: Dictionary = {"cond": cond_id}
			var pwf: String = str(battle.call("format_effect_id", source_effect))
			if pwf != "": pw_ev["from"] = pwf
			battle.call("emit_event", "fieldstart", pw_ev)
		ec.run_event(battle, "PseudoWeatherChange", source, source, status)
	elif battle != null:
		battle.call("emit_event", "fieldstart", {"cond": cond_id})
	return true


func get_pseudo_weather(cond_id: String) -> Dictionary:
	# sim/field.ts:218-221
	if not pseudo_weather.has(cond_id): return {}
	var eff: Dictionary = battle.get("event_core").get_effect(cond_id) if battle != null else {}
	return eff if not eff.is_empty() else {"id": cond_id, "effect_type": "Condition"}


func remove_pseudo_weather(cond_id: String) -> bool:
	# sim/field.ts:223-230
	if not pseudo_weather.has(cond_id): return false
	if battle != null:
		battle.get("event_core").single_event(battle, "FieldEnd", battle.get("event_core").get_effect(cond_id), pseudo_weather[cond_id], self)
	pseudo_weather.erase(cond_id)
	if battle != null:
		# data/moves.ts:7835,10792,19967,21004
		battle.call("emit_event", "fieldend", {"cond": cond_id})
	return true


func has_pseudo_weather(cond_id: String) -> bool: return pseudo_weather.has(cond_id)
func is_trick_room_active() -> bool: return pseudo_weather.has("cond_433")
func is_wonder_room_active() -> bool: return pseudo_weather.has("cond_472")
func is_magic_room_active() -> bool: return pseudo_weather.has("cond_478")


func snapshot() -> Dictionary:
	var pw_keys: Array = pseudo_weather.keys()
	pw_keys.sort()
	var pw_list: Array[Dictionary] = []
	for pk in pw_keys:
		var st: Dictionary = pseudo_weather[pk]
		var entry: Dictionary = {"name": str(pk)}
		if st.has("duration") and int(st["duration"]) > 0: entry["duration"] = int(st["duration"])
		pw_list.append(entry)
	return {
		"weather_id": weather_id,
		"weather_turns": int(weather_state.get("duration", 0)),
		"terrain_id": terrain_id,
		"terrain_turns": int(terrain_state.get("duration", 0)),
		"pseudo_weather_count": pseudo_weather.size(),
		"pseudo_weather_list": pw_list,
	}
