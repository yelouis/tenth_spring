# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Active/party battler state mirroring pokemon-showdown@0.11.11 sim/pokemon.ts.

const StatsRef := preload("res://creatures/stats.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const EventCoreRef := preload("res://battle/event_core.gd")

const FEMALE_BATTLE_FORM_DEXES: Array[int] = [678, 876, 902]

var _side_ref: WeakRef = null
var side: Object:
	get:
		return _side_ref.get_ref() if _side_ref != null else null
	set(v):
		_side_ref = weakref(v) if v != null else null
var slot: int = 0
var species_dex: int = 0
var effective_form: String = ""
var pokemon_id: int = 0
var level: int = 50
var max_hp: int = 1
var hp: int = 1
var base_stats: Dictionary = {"hp": 1, "atk": 1, "def": 1, "spa": 1, "spd": 1, "spe": 1}
var ivs: Array[int] = [31, 31, 31, 31, 31, 31]
var evs: Array[int] = [0, 0, 0, 0, 0, 0]
var nature: int = 0
var stored_stats: Dictionary = {"atk": 1, "def": 1, "spa": 1, "spd": 1, "spe": 1}
var speed: int = 0
var boosts: Dictionary = {
	"atk": 0, "def": 0, "spa": 0, "spd": 0, "spe": 0, "accuracy": 0, "evasion": 0,
}
var types: Array[String] = []
var added_type: String = ""
var status: int = StatsRef.STATUS_NONE
var status_state: Dictionary = {}
var volatiles: Dictionary = {}
var ability_id: int = 0
var base_ability_id: int = 0
var ability_state: Dictionary = {}
var item_id: int = 0
var last_item_id: int = 0
var used_item_this_turn: bool = false
var item_state: Dictionary = {}
var moves: Array[Dictionary] = []
var weight_hg: int = 100
var gender: int = 1
var is_active: bool = false
var fainted: bool = false
var switch_flag: bool = false
var active_turns: int = 0
var move_this_turn: int = 0
var move_this_turn_result: Variant = null
var last_move_used: int = 0
var last_damage: int = 0
var hurt_this_turn: int = 0
var active_move_actions: int = 0
var being_called_back: bool = false
var trapped: bool = false
var maybe_trapped: bool = false
var transformed: bool = false
var move_hit_data: Dictionary = {}
var crits_landed_this_battle: int = 0
var damage_taken_without_fainting: int = 0


static func resolve_effective_form(spec: Dictionary) -> String:
	var explicit := str(spec.get("form", "")).strip_edges().to_lower()
	if explicit != "":
		return explicit
	var dex: int = int(spec.get("dex", 0))
	var gen_val: int = int(spec.get("gender", 1))
	if dex in FEMALE_BATTLE_FORM_DEXES and gen_val == 2:
		return "female"
	return ""


static func from_spec(
	spec: Dictionary,
	species_data: Dictionary,
	move_lookup: Callable,
	side_ref: Object = null,
	slot_idx: int = 0,
	apply_initial_status: bool = true
) -> RefCounted:
	var scr: GDScript = load("res://battle/state/battler_state.gd") as GDScript
	var b: RefCounted = scr.new()
	b.side = side_ref
	b.slot = slot_idx
	b.species_dex = int(spec.get("dex", species_data.get("dex", 0)))
	b.gender = int(spec.get("gender", 1))
	b.effective_form = resolve_effective_form(spec)
	b.pokemon_id = int(spec.get("pokemon_id", species_data.get("pokemon_id", b.species_dex)))
	b.level = int(spec.get("level", 50))
	b.nature = int(spec.get("nature", 0))

	var raw_bs: Dictionary = species_data.get("base_stats", {})
	b.base_stats = {
		"hp": int(raw_bs.get("hp", 50)),
		"atk": int(raw_bs.get("atk", 50)),
		"def": int(raw_bs.get("def", 50)),
		"spa": int(raw_bs.get("spa", 50)),
		"spd": int(raw_bs.get("spd", 50)),
		"spe": int(raw_bs.get("spe", 50)),
	}
	var raw_ivs: Array = spec.get("ivs", [31, 31, 31, 31, 31, 31])
	var raw_evs: Array = spec.get("evs", [0, 0, 0, 0, 0, 0])
	var iv_typed: Array[int] = [int(raw_ivs[0]), int(raw_ivs[1]), int(raw_ivs[2]), int(raw_ivs[3]), int(raw_ivs[4]), int(raw_ivs[5])]
	var ev_typed: Array[int] = [int(raw_evs[0]), int(raw_evs[1]), int(raw_evs[2]), int(raw_evs[3]), int(raw_evs[4]), int(raw_evs[5])]
	b.ivs = iv_typed
	b.evs = ev_typed

	var calc := StatsRef.calc_all_stats(b.base_stats, b.ivs, b.evs, b.level, b.nature, b.species_dex)
	b.max_hp = int(calc["hp"])
	var start_hp: int = int(spec.get("start_hp", 0))
	b.hp = start_hp if (start_hp > 0 and start_hp < b.max_hp) else b.max_hp
	b.stored_stats = {
		"atk": int(calc["atk"]),
		"def": int(calc["def"]),
		"spa": int(calc["spa"]),
		"spd": int(calc["spd"]),
		"spe": int(calc["spe"]),
	}

	b.types.clear()
	for t in species_data.get("types", []):
		b.types.append(str(t).to_lower())
	b.weight_hg = int(species_data.get("weight_hg", 100))
	if apply_initial_status:
		b.status = int(spec.get("status", StatsRef.STATUS_NONE))
		if b.status > 0:
			b.status_state = {"id": "status:%d" % b.status, "target_kind": "pokemon"}
	var ab_id: int = int(spec.get("ability_id", 0))
	if ab_id <= 0 and spec.has("ability_slot"):
		var ab_slot: int = int(spec["ability_slot"])
		if ab_slot == 2:
			ab_id = int(species_data.get("hidden_ability_id", 0))
		else:
			var sp_abs: Array = species_data.get("abilities", [])
			if ab_slot >= 0 and ab_slot < sp_abs.size():
				ab_id = int(sp_abs[ab_slot])
			elif not sp_abs.is_empty():
				ab_id = int(sp_abs[0])
	b.ability_id = ab_id
	b.base_ability_id = b.ability_id
	if b.ability_id > 0:
		b.ability_state = {"id": "ability:%d" % b.ability_id, "target_kind": "pokemon"}
	b.item_id = int(spec.get("item_id", 0))
	if b.item_id > 0:
		b.item_state = {"id": "item:%d" % b.item_id, "target_kind": "pokemon"}

	if spec.has("stages") and spec["stages"] is Array:
		var st_arr: Array = spec["stages"]
		var st_keys: Array[String] = ["atk", "def", "spa", "spd", "spe", "accuracy", "evasion"]
		for i in range(mini(st_arr.size(), st_keys.size())):
			b.boosts[st_keys[i]] = StatsRef.clamp_int(int(st_arr[i]), -6, 6)

	b.moves.clear()
	for m_entry in spec.get("moves", []):
		var mid: int = int(m_entry) if (m_entry is int or m_entry is float) else int((m_entry as Dictionary).get("move_id", 0))
		var mdata: Dictionary = move_lookup.call(mid) if move_lookup.is_valid() else {}
		var pp: int = int(mdata.get("pp", 10))
		b.moves.append({
			"move_id": mid,
			"pp": pp,
			"max_pp": pp,
			"disabled": false,
			"used": false,
		})
	b.speed = StatsRef.apply_stage(int(b.stored_stats["spe"]), int(b.boosts["spe"]))
	return b


func has_type(type_name: String) -> bool:
	var low := type_name.to_lower()
	if added_type != "" and added_type.to_lower() == low:
		return true
	for t in types:
		if t.to_lower() == low:
			return true
	return false


func get_all_types() -> Array[String]:
	var out: Array[String] = types.duplicate()
	if added_type != "" and not out.has(added_type):
		out.append(added_type)
	return out


func has_ability(id: int) -> bool:
	# sim/pokemon.ts:1957-1964
	if ability_id != id:
		return false
	return not ignoring_ability()


func ignoring_ability() -> bool:
	if volatiles.has("cond_380"):
		return true
	if side != null and side.get("battle") != null:
		var battle: Object = side.get("battle")
		if bool(battle.call("is_ability_active_on_field", 256)) and ability_id != 256:
			return true
	return false


func ignoring_item() -> bool:
	if has_ability(103):
		return true
	if volatiles.has("cond_373"):
		return true
	if side != null and side.get("battle") != null:
		var battle: Object = side.get("battle")
		var fld: Object = battle.get("field")
		if fld != null and bool(fld.call("is_magic_room_active")):
			return true
	return false


func _get_battle() -> Object:
	return side.get("battle") if side != null else null


func run_status_immunity(status_key: String) -> bool:
	# sim/pokemon.ts:2275-2294 & data/typechart.ts (:79, :153, :283, :332-333, :410-411)
	if fainted:
		return false
	if status_key == "":
		return true
	if status_key == "status:1" and has_type("electric"):
		return false
	if status_key == "status:4" and has_type("fire"):
		return false
	if status_key == "status:3" and has_type("ice"):
		return false
	if (status_key == "status:5" or status_key == "status:6") and (has_type("poison") or has_type("steel")):
		return false
	var b := _get_battle()
	if b != null:
		var imm: Variant = b.get("event_core").run_event(b, "Immunity", self, null, null, status_key)
		if EventCoreRef.is_empty_return(imm):
			return false
	return true


func set_status(status_id: int, source: Variant = null, source_effect: Variant = null, ignore_immunities: bool = false) -> Variant:
	# sim/pokemon.ts:1690-1758
	if hp <= 0:
		return false
	var b := _get_battle()
	if b != null:
		var ev: Dictionary = b.get("event")
		if not ev.is_empty():
			if source == null:
				source = ev.get("source", null)
			if source_effect == null:
				source_effect = ev.get("effect", null)
	if source == null:
		source = self
	if status == status_id:
		return false
	if not ignore_immunities and status_id > 0:
		var has_corrosion: bool = source is Object and source.has_method("has_ability") and bool(source.call("has_ability", 212))
		if not (has_corrosion and (status_id == StatsRef.STATUS_PSN or status_id == StatsRef.STATUS_TOX)):
			var imm_key: String = "status:%d" % (StatsRef.STATUS_PSN if status_id == StatsRef.STATUS_TOX else status_id)
			if not run_status_immunity(imm_key):
				return false
	var prev_status: int = status
	var prev_state: Dictionary = status_state
	var ev_core: Object = b.get("event_core") if b != null else null
	var eff: Dictionary = ev_core.get_effect("status:%d" % status_id) if (ev_core != null and status_id > 0) else {}
	if status_id > 0 and ev_core != null:
		var set_res: Variant = ev_core.run_event(b, "SetStatus", self, source, source_effect, eff)
		if EventCoreRef.is_empty_return(set_res):
			return set_res
	status = status_id
	status_state = {"id": "status:%d" % status_id, "target_kind": "pokemon"} if status_id > 0 else {}
	if status_id > 0:
		if eff.has("duration"):
			status_state["duration"] = int(eff["duration"])
		if eff.has("duration_callback") and eff["duration_callback"] is Callable:
			status_state["duration"] = int((eff["duration_callback"] as Callable).call(b, self, source, source_effect))
		if ev_core != null:
			var start_res: Variant = ev_core.single_event(b, "Start", eff, status_state, self, source, source_effect)
			if EventCoreRef.is_empty_return(start_res):
				status = prev_status
				status_state = prev_state
				return false
			var after_res: Variant = ev_core.run_event(b, "AfterSetStatus", self, source, source_effect, eff)
			if EventCoreRef.is_empty_return(after_res):
				return false
	return true


func cure_status(silent: bool = false) -> bool:
	# sim/pokemon.ts:1680-1688: emits cure record, calls set_status(0) — NO End event.
	if hp <= 0 or status == StatsRef.STATUS_NONE:
		return false
	var cured_st: int = status
	var b := _get_battle()
	if not silent and b != null and side != null:
		b.call("record_action", {"side": int(side.get("id")), "kind": "cure", "status": cured_st})
	if cured_st == StatsRef.STATUS_SLP:
		remove_volatile("cond_171")
	set_status(StatsRef.STATUS_NONE)
	return true


func clear_status() -> bool:
	# sim/pokemon.ts:1760-1767: silent clear, calls set_status(0) — NO End event.
	if hp <= 0 or status == StatsRef.STATUS_NONE:
		return false
	if status == StatsRef.STATUS_SLP:
		remove_volatile("cond_171")
	set_status(StatsRef.STATUS_NONE)
	return true


func add_volatile(cond_id: String, source: Variant = null, source_effect: Variant = null) -> Variant:
	# sim/pokemon.ts:1974-2038
	var b := _get_battle()
	var ev_core: Object = b.get("event_core") if b != null else null
	var eff: Dictionary = ev_core.get_effect(cond_id) if ev_core != null else {}
	if hp <= 0 and not bool(eff.get("affects_fainted", false)):
		return false
	if b != null:
		var ev: Dictionary = b.get("event")
		if not ev.is_empty():
			if source == null:
				source = ev.get("source", null)
			if source_effect == null:
				source_effect = ev.get("effect", null)
	if source == null:
		source = self
	if volatiles.has(cond_id):
		var cbs: Dictionary = eff.get("callbacks", {})
		if ev_core != null and cbs.has("onRestart"):
			return ev_core.single_event(b, "Restart", eff, volatiles[cond_id], self, source, source_effect)
		return false
	if not run_status_immunity(cond_id):
		return false
	if ev_core != null:
		var try_res: Variant = ev_core.run_event(b, "TryAddVolatile", self, source, source_effect, eff)
		if EventCoreRef.is_empty_return(try_res):
			return try_res
	var st: Dictionary = {"id": cond_id, "target_kind": "pokemon"}
	if eff.has("duration"):
		st["duration"] = int(eff["duration"])
	if eff.has("duration_callback") and eff["duration_callback"] is Callable:
		st["duration"] = int((eff["duration_callback"] as Callable).call(b, self, source, source_effect))
	volatiles[cond_id] = st
	if ev_core != null:
		var start_res: Variant = ev_core.single_event(b, "Start", eff, st, self, source, source_effect)
		if EventCoreRef.is_empty_return(start_res):
			volatiles.erase(cond_id)
			return start_res
	return true


func remove_volatile(cond_id: String) -> bool:
	# sim/pokemon.ts:2040-2053: HP check required.
	if hp <= 0 or not volatiles.has(cond_id):
		return false
	var b := _get_battle()
	if b != null:
		b.get("event_core").single_event(b, "End", b.get("event_core").get_effect(cond_id), volatiles[cond_id], self)
	volatiles.erase(cond_id)
	return true


func deduct_pp(move_id: int, amount: int = 1, slot_hint: int = -1) -> int:
	# sim/pokemon.ts:894
	var slot_dict: Dictionary = {}
	if slot_hint >= 0 and slot_hint < moves.size() and int(moves[slot_hint].get("move_id", 0)) == move_id:
		slot_dict = moves[slot_hint]
	else:
		for m in moves:
			if int(m.get("move_id", 0)) == move_id:
				slot_dict = m
				break
	if slot_dict.is_empty():
		return 0
	slot_dict["used"] = true
	var cur_pp: int = int(slot_dict.get("pp", 0))
	if cur_pp <= 0:
		return 0
	var take: int = amount if amount > 0 else 1
	cur_pp -= take
	if cur_pp < 0:
		take += cur_pp
		cur_pp = 0
	slot_dict["pp"] = cur_pp
	return take


func move_used(move_id: int) -> void:
	# sim/pokemon.ts:908-917
	last_move_used = move_id
	move_this_turn = move_id


func clear_ability() -> void:
	ability_id = 0
	ability_state = {}


func clear_item() -> void:
	item_id = 0
	item_state = {}


func calculate_stat(stat_name: String, boost: int) -> int:
	var actual_stat: String = stat_name
	if side != null and side.get("battle") != null:
		var fld: Object = (side.get("battle") as Object).get("field")
		if fld != null and bool(fld.call("is_wonder_room_active")):
			if actual_stat == "def":
				actual_stat = "spd"
			elif actual_stat == "spd":
				actual_stat = "def"
	var base_val: int = int(stored_stats.get(actual_stat, 1))
	return StatsRef.apply_stage(base_val, boost)


func get_stat(stat_name: String, unboosted: bool = false, unmodified: bool = false) -> int:
	var boost: int = 0 if unboosted else int(boosts.get(stat_name, 0))
	var val: int = calculate_stat(stat_name, boost)
	if not unmodified and side != null and side.get("battle") != null:
		var battle: Object = side.get("battle")
		var ev_core: Object = battle.get("event_core")
		var ev_map := {"atk": "ModifyAtk", "def": "ModifyDef", "spa": "ModifySpA", "spd": "ModifySpD", "spe": "ModifySpe"}
		if ev_map.has(stat_name):
			val = int(ev_core.run_event(battle, ev_map[stat_name], self, null, null, val))
	return maxi(1, val)


func get_action_speed() -> int:
	var spe: int = get_stat("spe", false, false)
	var tr_active: bool = false
	if side != null and side.get("battle") != null:
		var fld: Object = (side.get("battle") as Object).get("field")
		if fld != null:
			tr_active = bool(fld.call("is_trick_room_active"))
	return StatsRef.calc_action_speed(spe, tr_active)


func update_speed() -> int:
	speed = get_action_speed()
	return speed


func run_immunity(move: Dictionary) -> bool:
	var mtype: String = str(move.get("type", "???")).to_lower()
	if mtype == "???":
		return true
	var eff: float = AssetDBRef.type_effectiveness(mtype, get_all_types())
	return eff > 0.0


func run_effectiveness(move: Dictionary) -> int:
	# Returns integer step sum in [-6..+6]: +1 per 2x type, -1 per 0.5x type (sim/pokemon.ts)
	var mtype: String = str(move.get("type", "???")).to_lower()
	if mtype == "???":
		return 0
	var total_mod: int = 0
	for dt in get_all_types():
		var single: float = AssetDBRef.type_effectiveness(mtype, [dt])
		if single > 1.5:
			total_mod += 1
		elif single > 0.0 and single < 0.75:
			total_mod -= 1
	return total_mod


func clear_boosts() -> void:
	for k in boosts.keys():
		boosts[k] = 0


func damage(d: Variant, _source: Variant = null, _effect: Variant = null) -> int:
	# sim/pokemon.ts:1601-1612 (faint stays immediate in apply_damage until Slice 3 faint queue)
	var amt: float = float(d)
	if hp <= 0 or is_nan(amt) or amt <= 0.0:
		return 0
	if amt < 1.0 and amt > 0.0:
		amt = 1.0
	return apply_damage(int(amt))


func apply_damage(amount: int) -> int:
	if fainted or amount <= 0:
		return 0
	var dealt: int = mini(hp, amount)
	hp -= dealt
	hurt_this_turn += dealt
	if hp <= 0:
		hp = 0
		fainted = true
		is_active = false
		clear_boosts()
		volatiles.clear()
		if side != null:
			side.set("fainted_this_turn", true)
			side.set("total_fainted", int(side.get("total_fainted")) + 1)
	else:
		damage_taken_without_fainting += dealt
	return dealt


func snapshot() -> Dictionary:
	var sleep_left: int = int(status_state.get("time", 0)) if status == StatsRef.STATUS_SLP else 0
	var tox_stage: int = int(status_state.get("stage", 0)) if status == StatsRef.STATUS_TOX else 0
	var vol_keys: Array = volatiles.keys()
	vol_keys.sort()
	var vol_list: Array = []
	for vk in vol_keys:
		var vst: Variant = volatiles[vk]
		var entry := {"name": str(vk)}
		if vst is Dictionary:
			if (vst as Dictionary).has("time"):
				entry["time"] = int((vst as Dictionary)["time"])
			elif (vst as Dictionary).has("duration"):
				entry["duration"] = int((vst as Dictionary)["duration"])
		vol_list.append(entry)
	var moves_pp: Array[int] = []
	for m in moves:
		moves_pp.append(int(m.get("pp", 0)))
	return {
		"dex": species_dex,
		"hp": hp,
		"max_hp": max_hp,
		"status": status,
		"sleep_turns_left": sleep_left,
		"toxic_stage": tox_stage,
		"boosts": boosts.duplicate(),
		"volatiles": vol_list,
		"item_id": item_id,
		"ability_id": ability_id,
		"types": get_all_types(),
		"moves_pp": moves_pp,
		"fainted": fainted,
	}
