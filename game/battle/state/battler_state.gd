# Translated from Pokémon Showdown (MIT); see CREDITS.md.
extends RefCounted

# Active/party battler state mirroring pokemon-showdown@0.11.11 sim/pokemon.ts.

const StatsRef := preload("res://creatures/stats.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const EventCoreRef := preload("res://battle/event_core.gd")

const FEMALE_BATTLE_FORM_DEXES: Array[int] = [678, 876, 902]
const HP_TYPES: Array[String] = [
	"fighting", "flying", "poison", "ground", "rock", "bug", "ghost", "steel",
	"fire", "water", "grass", "electric", "psychic", "ice", "dragon", "dark",
]
const SEMI_INVULNERABLE_VOLATILES: Array[String] = [
	"cond_19", "cond_91", "cond_291", "cond_340", "cond_467", "cond_566",
]
const CRIT_VOLATILES: Array[String] = ["cond_116", "cond_673"]
const SILENT_VOLATILES: Array[String] = [
	"stall", "locked_move", "two_turn_move", "choice_lock", "cond_gem",
	"cond_374", "cond_664", "item_254", "ability_54", "ability_84", "ability_161",
]

var _side_ref: WeakRef = null
var side: Object:
	get:
		return _side_ref.get_ref() if _side_ref != null else null
	set(v):
		_side_ref = weakref(v) if v != null else null
var slot: int = 0
var uid: String = ""
var from_saved: bool = false
var fainted_in_battle: bool = false
var species_dex: int = 0
var base_species_dex: int = 0
var effective_form: String = ""
var base_effective_form: String = ""
var pokemon_id: int = 0
var base_pokemon_id: int = 0
var level: int = 50
var alpha_mult: int = 1
var max_hp: int = 1
var hp: int = 1
var base_stats: Dictionary = {"hp": 1, "atk": 1, "def": 1, "spa": 1, "spd": 1, "spe": 1}
var orig_base_stats: Dictionary = {"hp": 1, "atk": 1, "def": 1, "spa": 1, "spd": 1, "spe": 1}
var set_base_atk: int = 50
var ivs: Array[int] = [31, 31, 31, 31, 31, 31]
var evs: Array[int] = [0, 0, 0, 0, 0, 0]
var nature: int = 0
var stored_stats: Dictionary = {"atk": 1, "def": 1, "spa": 1, "spd": 1, "spe": 1}
var base_stored_stats: Dictionary = {"atk": 1, "def": 1, "spa": 1, "spd": 1, "spe": 1}
var speed: int = 0
var boosts: Dictionary = {
	"atk": 0, "def": 0, "spa": 0, "spd": 0, "spe": 0, "accuracy": 0, "evasion": 0,
}
var types: Array[String] = []
var base_types: Array[String] = []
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
var ate_berry: bool = false
var item_knocked_off: bool = false
var item_state: Dictionary = {}
var species_state: Dictionary = {}
var moves: Array[Dictionary] = []
var base_moves: Array[Dictionary] = []
var pp_ups: Array[int] = []
var weight_hg: int = 100
var base_weight_hg: int = 100
var gender: int = 1
var happiness: int = 255
var hp_type: String = "dark"
var base_hp_type: String = "dark"
var hp_power: int = 60
var base_hp_power: int = 60
var is_active: bool = false
var is_started: bool = false
var fainted: bool = false
var faint_queued: bool = false
var switch_flag: Variant = false
var force_switch_flag: bool = false
var skip_before_switch_out_event_flag: bool = false
var newly_switched: bool = false
var previously_switched_in: int = 0
var orig_slot: int = 0
var active_turns: int = 0
var move_this_turn: int = 0
var move_this_turn_result: Variant = null
var move_last_turn_result: Variant = null
var last_move: Dictionary = {}
var last_move_used: Dictionary = {}
var last_move_target_loc: int = 0
var last_damage: int = 0
var hurt_this_turn: int = 0
var active_move_actions: int = 0
var being_called_back: bool = false
var trapped: bool = false
var maybe_trapped: bool = false
var maybe_disabled: bool = false
var transformed: bool = false
var move_hit_data: Dictionary = {}
var stats_raised_this_turn: bool = false
var stats_lowered_this_turn: bool = false
var times_attacked: int = 0
var attacked_by: Array[Dictionary] = []
var crits_landed_this_battle: int = 0
var damage_taken_without_fainting: int = 0
var recoil_damage_taken: int = 0
var used_move_counts: Dictionary = {}
var initial_item_id: int = 0
var stamina: int = 100
var participated_in_battle: bool = false
var _illusion_ref: WeakRef = null
var illusion: Object:
	get:
		return _illusion_ref.get_ref() if _illusion_ref != null else null
	set(v):
		_illusion_ref = weakref(v) if v != null else null
var forme_regression: bool = false
var can_mega_evo_pid: int = 0
var fog_swollen: bool = false
var swollen_aura_stats: Array[String] = []
var swollen_aura_applied: bool = false
var swollen_veil_active: bool = false
var swollen_veil_se_hits: int = 0
var swollen_extra_action_used_turn: int = -1
var _init_species_data: Dictionary = {}
var _init_ability_id: int = 0


static func compute_iv_type(iv_arr: Array) -> Dictionary:
	# sim/dex.ts:350-385 (Gen 6+: power 60; bit order hp, atk, def, spe, spa, spd)
	var iv_order: Array[int] = [int(iv_arr[0]), int(iv_arr[1]), int(iv_arr[2]), int(iv_arr[5]), int(iv_arr[3]), int(iv_arr[4])]
	var type_x: int = 0
	var bit: int = 1
	for iv in iv_order:
		type_x += bit * (iv % 2)
		bit *= 2
	return {"type": HP_TYPES[(type_x * 15) / 63], "power": 60}


static func parse_gender(val: Variant, fallback: int = 1) -> int:
	if val is int or val is float:
		var iv: int = int(val)
		return iv if (iv >= 0 and iv <= 2) else fallback
	if val is String:
		var s: String = str(val).strip_edges().to_upper()
		if s == "M": return 1
		if s == "F": return 2
		if s == "N" or s == "": return 0
	return fallback


static func resolve_effective_form(spec: Dictionary) -> String:
	var explicit := str(spec.get("form", "")).strip_edges().to_lower()
	if explicit != "":
		return explicit
	var dex: int = int(spec.get("dex", 0))
	var gen_val: int = parse_gender(spec.get("gender", 1), 1)
	if dex in FEMALE_BATTLE_FORM_DEXES and gen_val == 2:
		return "female"
	if dex == 774:
		return "core"
	return ""


static func _scaled_stats_from_calc(calc: Dictionary, mult: int) -> Dictionary:
	var m: int = maxi(1, mult)
	return {
		"atk": int(calc["atk"]) * m,
		"def": int(calc["def"]) * m,
		"spa": int(calc["spa"]) * m,
		"spd": int(calc["spd"]) * m,
		"spe": int(calc["spe"]) * m,
	}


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
	b.orig_slot = slot_idx
	b.uid = str(spec.get("uid", ""))
	var is_saved: bool = bool(spec.get("from_saved", false))
	b.from_saved = is_saved
	b.species_dex = int(spec.get("dex", species_data.get("dex", 0)))
	b.base_species_dex = b.species_dex
	if spec.has("gender"):
		b.gender = parse_gender(spec["gender"], 1)
	else:
		var gr: int = int(species_data.get("gender_rate", 4))
		b.gender = 0 if gr < 0 else (2 if gr == 8 else 1)
	b.happiness = StatsRef.clamp_int(int(spec.get("happiness", 255)), 0, 255)
	b.effective_form = resolve_effective_form(spec)
	b.base_effective_form = b.effective_form
	b.pokemon_id = int(spec.get("pokemon_id", species_data.get("pokemon_id", b.species_dex)))
	b.base_pokemon_id = b.pokemon_id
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
	b.orig_base_stats = b.base_stats.duplicate()
	b.set_base_atk = int(b.base_stats["atk"])
	var raw_ivs: Array = spec.get("ivs", [31, 31, 31, 31, 31, 31])
	var raw_evs: Array = spec.get("evs", [0, 0, 0, 0, 0, 0])
	var iv_typed: Array[int] = [int(raw_ivs[0]), int(raw_ivs[1]), int(raw_ivs[2]), int(raw_ivs[3]), int(raw_ivs[4]), int(raw_ivs[5])]
	var ev_typed: Array[int] = [int(raw_evs[0]), int(raw_evs[1]), int(raw_evs[2]), int(raw_evs[3]), int(raw_evs[4]), int(raw_evs[5])]
	b.ivs = iv_typed
	b.evs = ev_typed
	var hp_data := compute_iv_type(b.ivs)
	var spec_hpt: String = str(spec.get("hp_type", "")).strip_edges().to_lower()
	b.hp_type = spec_hpt if spec_hpt != "" else str(hp_data["type"])
	b.base_hp_type = b.hp_type
	b.hp_power = int(hp_data["power"])
	b.base_hp_power = b.hp_power

	var b_alpha_mult: int = maxi(1, int(spec.get("alpha_mult", 1)))
	b.alpha_mult = b_alpha_mult
	b.fog_swollen = bool(spec.get("fog_swollen", false))
	b.swollen_veil_active = b.fog_swollen
	b.swollen_aura_applied = false
	b.swollen_veil_se_hits = 0
	b.swollen_extra_action_used_turn = -1
	b.swollen_aura_stats.clear()
	if b.fog_swollen:
		var raw_aura: Variant = spec.get("swollen_aura_stats", [])
		if raw_aura is Array:
			for sv in (raw_aura as Array):
				var sk := str(sv).strip_edges().to_lower()
				if sk in ["atk", "def", "spa", "spd", "spe"] and not b.swollen_aura_stats.has(sk):
					b.swollen_aura_stats.append(sk)
					if b.swollen_aura_stats.size() >= 2:
						break
		if b.swollen_aura_stats.is_empty():
			b.swollen_aura_stats.append("def")
			b.swollen_aura_stats.append("spd")
	var calc := StatsRef.calc_all_stats(b.base_stats, b.ivs, b.evs, b.level, b.nature, b.species_dex)
	b.max_hp = int(calc["hp"]) * b.alpha_mult
	if is_saved:
		var saved_hp: int = int(spec.get("start_hp", b.max_hp))
		b.hp = StatsRef.clamp_int(saved_hp, 0, b.max_hp)
		if b.hp <= 0 or bool(spec.get("fainted", false)):
			b.hp = 0
			b.fainted = true
	else:
		var start_hp: int = int(spec.get("start_hp", 0)) if apply_initial_status else 0
		b.hp = start_hp if (start_hp > 0 and start_hp < b.max_hp) else b.max_hp
	b.stored_stats = _scaled_stats_from_calc(calc, b.alpha_mult)
	b.base_stored_stats = b.stored_stats.duplicate()

	b.types.clear()
	for t in species_data.get("types", []):
		b.types.append(str(t).to_lower())
	b.base_types = b.types.duplicate()
	b.weight_hg = int(species_data.get("weight_hg", 100))
	b.base_weight_hg = b.weight_hg
	if is_saved:
		if not b.fainted:
			var saved_st: int = StatsRef.clamp_int(int(spec.get("status", StatsRef.STATUS_NONE)), 0, 6)
			if saved_st > 0:
				b.status = saved_st
				b.status_state = {"id": "status:%d" % saved_st, "target_kind": "pokemon"}
				if saved_st == StatsRef.STATUS_SLP:
					var slp_t: int = int(spec.get("sleep_turns", 0))
					if slp_t <= 0:
						slp_t = 2
					b.status_state["start_time"] = slp_t
					b.status_state["time"] = slp_t
				elif saved_st == StatsRef.STATUS_TOX:
					b.status_state["stage"] = 0
	elif apply_initial_status:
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
	b.initial_item_id = b.item_id
	b.stamina = StatsRef.clamp_int(int(spec.get("stamina", 100)), 0, 100)
	b.recoil_damage_taken = int(spec.get("recoil_damage_taken", 0))
	var spec_umc: Variant = spec.get("used_move_counts", null)
	if spec_umc is Dictionary:
		for mk in (spec_umc as Dictionary).keys():
			b.used_move_counts[int(mk)] = int((spec_umc as Dictionary)[mk])
	if b.item_id > 0:
		b.item_state = {"id": "item:%d" % b.item_id, "target_kind": "pokemon"}
	if b.base_species_dex > 0:
		b.species_state = {"id": "species:%d" % b.base_species_dex, "target_kind": "pokemon"}

	if apply_initial_status and spec.has("stages") and spec["stages"] is Array:
		var st_arr: Array = spec["stages"]
		var st_keys: Array[String] = ["atk", "def", "spa", "spd", "spe", "accuracy", "evasion"]
		for i in range(mini(st_arr.size(), st_keys.size())):
			b.boosts[st_keys[i]] = StatsRef.clamp_int(int(st_arr[i]), -6, 6)

	b.base_moves.clear()
	b.pp_ups.clear()
	var spec_pp: Variant = spec.get("moves_pp", null)
	var spec_ups: Variant = spec.get("pp_ups", null)
	var m_idx: int = 0
	for m_entry in spec.get("moves", []):
		var mid: int = int(m_entry) if (m_entry is int or m_entry is float) else int((m_entry as Dictionary).get("move_id", 0))
		var mdata: Dictionary = move_lookup.call(mid) if move_lookup.is_valid() else {}
		var base_pp: int = int(mdata.get("pp", 10))
		var ups: int = int((m_entry as Dictionary)["pp_ups"]) if (m_entry is Dictionary and (m_entry as Dictionary).has("pp_ups")) else (int((spec_ups as Array)[m_idx]) if (spec_ups is Array and m_idx < (spec_ups as Array).size()) else 0)
		ups = maxi(0, ups)
		b.pp_ups.append(ups)
		var max_pp: int = base_pp if (ups == 0 or bool(mdata.get("no_pp_boosts", false))) else ((base_pp * (5 + ups)) / 5)
		var pp: int = int((m_entry as Dictionary)["pp"]) if (m_entry is Dictionary and (m_entry as Dictionary).has("pp")) else (int((spec_pp as Array)[m_idx]) if (spec_pp is Array and m_idx < (spec_pp as Array).size()) else max_pp)
		if is_saved:
			pp = StatsRef.clamp_int(pp, 0, max_pp)
		b.base_moves.append({
			"move_id": mid,
			"pp": pp,
			"max_pp": max_pp,
			"disabled": false,
			"disabled_hidden": false,
			"disabled_source": "",
			"used": false,
		})
		m_idx += 1
	b.moves = b.base_moves.duplicate(false)
	b._init_species_data = {
		"dex": b.base_species_dex,
		"effective_form": b.base_effective_form,
		"pokemon_id": b.base_pokemon_id,
		"base_stats": b.orig_base_stats.duplicate(),
		"types": b.base_types.duplicate(),
		"weight_hg": b.base_weight_hg,
	}
	b._init_ability_id = b.base_ability_id
	# sim/pokemon.ts:504 -> clearVolatile -> setSpecies:1424 sets speed = storedStats.spe.
	b.speed = int(b.stored_stats["spe"])
	return b


func has_switch_flag() -> bool:
	if switch_flag is bool:
		return bool(switch_flag)
	if switch_flag is int:
		return int(switch_flag) > 0
	if switch_flag is String:
		return str(switch_flag) != ""
	return switch_flag != null


func get_slot() -> String:
	# Unique active slot identifier mirroring sim/pokemon.ts:520-524
	var s_id: int = int(side.get("id")) if side != null else 0
	return "%d:%d" % [s_id, slot]


func get_field_position_value() -> int:
	# sim/pokemon.ts:526-529
	var s_id: int = int(side.get("id")) if side != null else 0
	var b := _get_battle()
	var n_sides: int = (b.get("sides") as Array).size() if b != null else 2
	return s_id + n_sides * slot


func is_ally(other: Object) -> bool:
	# sim/pokemon.ts:737-739
	return other != null and side != null and other.get("side") == side


func is_adjacent(other: Object) -> bool:
	# sim/pokemon.ts:741-746
	if other == null or fainted or bool(other.get("fainted")):
		return false
	var b := _get_battle()
	if b == null or int(b.get("active_per_half")) <= 2:
		return self != other
	if other.get("side") == side:
		return abs(slot - int(other.get("slot"))) == 1
	var act_len: int = (side.get("active") as Array).size() if side != null else 1
	return abs(slot + int(other.get("slot")) + 1 - act_len) <= 1


func get_at_loc(target_loc: int) -> Object:
	# sim/pokemon.ts:770-778 (F141)
	if target_loc == 0 or side == null:
		return null
	var b := _get_battle()
	if b == null:
		return null
	var b_sides: Array = b.get("sides")
	var s_id: int = int(side.get("id"))
	var t_idx: int = (s_id % 2) if target_loc < 0 else ((s_id + 1) % 2)
	if t_idx < 0 or t_idx >= b_sides.size():
		return null
	var t_side: Object = b_sides[t_idx]
	var loc: int = absi(target_loc)
	var act: Array = t_side.get("active")
	if loc <= 0 or loc > act.size():
		return null
	return act[loc - 1]


func get_loc_of(target: Object) -> int:
	# sim/pokemon.ts:784-789 (F141): positive for foe, negative for ally/self.
	if target == null:
		return 0
	var t_side: Variant = target.get("side")
	var s_id: int = int(side.get("id")) if side != null else 0
	var t_id: int = int((t_side as Object).get("id")) if t_side is Object else 0
	var act_len: int = ((t_side as Object).get("active") as Array).size() if t_side is Object else 1
	var pos_off: int = (t_id >> 1) * act_len
	var pos: int = int(target.get("slot")) + pos_off + 1
	var same_half: bool = (s_id % 2) == (t_id % 2)
	return -pos if same_half else pos


func try_trap(is_hidden: bool = false) -> bool:
	# sim/pokemon.ts:1613-1618
	if not run_status_immunity("trapped"):
		return false
	if trapped and is_hidden:
		return true
	trapped = true
	return true


func gender_code() -> String:
	return "M" if gender == 1 else ("F" if gender == 2 else "N")


func is_opposite_gender(other: Object) -> bool:
	if other == null:
		return false
	var og: int = parse_gender(other.get("gender"), 0)
	return (gender == 1 and og == 2) or (gender == 2 and og == 1)


func has_move(move_id: int) -> bool:
	# sim/pokemon.ts:1620-1629
	for m in moves:
		if int(m.get("move_id", 0)) == move_id:
			return true
	return false


func disable_move(move_id: int, is_hidden: bool = false, source_effect: Variant = null) -> void:
	# sim/pokemon.ts:1631-1643
	if source_effect == null:
		var b := _get_battle()
		if b != null and not (b.get("event") as Dictionary).is_empty():
			var cur_eff: Dictionary = b.get("current_effect")
			if not cur_eff.is_empty():
				source_effect = cur_eff
	for m in moves:
		var hard_disabled: bool = bool(m.get("disabled", false)) and not bool(m.get("disabled_hidden", false))
		if int(m.get("move_id", 0)) == move_id and not hard_disabled:
			m["disabled"] = true
			m["disabled_hidden"] = is_hidden
			m["disabled_source"] = str((source_effect as Dictionary).get("id", "")) if source_effect is Dictionary else str(move_id)


func set_type(new_type: Variant, enforce: bool = false) -> bool:
	# sim/pokemon.ts:2114-2134 (Gen 9 branches omitted per Gen 8)
	var new_types: Array[String] = []
	if new_type is String:
		if str(new_type) != "":
			new_types.append(str(new_type).to_lower())
	elif new_type is Array:
		for t in (new_type as Array):
			new_types.append(str(t).to_lower())
	if not enforce:
		var b := _get_battle()
		var b_gen: int = int(b.get("gen")) if b != null else 8
		# sim/pokemon.ts:2119 this.species.num (493/773) -> species_dex
		if (b_gen >= 5 and (species_dex == 493 or species_dex == 773)) or (b_gen == 4 and has_ability(121)):
			return false
	if new_types.is_empty():
		push_error("BattlerState.set_type: must pass type to set_type")
		return false
	types = new_types
	added_type = ""
	if not enforce:
		var b2 := _get_battle()
		if b2 != null:
			var tc_d: Dictionary = {"types": new_types.duplicate()}
			var tcf: String = str(b2.call("format_effect_id", b2.get("current_effect")))
			if tcf != "": tc_d["from"] = tcf
			b2.call("emit_event", "typechange", tc_d, self)
	return true


func add_type(new_type: String) -> bool:
	# sim/pokemon.ts:2137-2141 (Gen 9 branch omitted per Gen 8)
	added_type = new_type.to_lower()
	var b := _get_battle()
	if b != null:
		var ta_d: Dictionary = {"type": added_type}
		var taf: String = str(b.call("format_effect_id", b.get("current_effect")))
		if taf != "": ta_d["from"] = taf
		b.call("emit_event", "typeadd", ta_d, self)
	return true


func get_types(exclude_added: bool = false) -> Array[String]:
	# sim/pokemon.ts:2143-2151 (Tera omitted per Gen 8)
	var base_t: Array[String] = types.duplicate()
	var b := _get_battle()
	var res_types: Array[String] = base_t
	if b != null:
		var ev_res: Variant = b.get("event_core").run_event(b, "Type", self, null, null, base_t)
		if ev_res is Array:
			res_types = []
			for t in (ev_res as Array):
				res_types.append(str(t).to_lower())
	if res_types.is_empty():
		res_types.append("normal" if (b == null or int(b.get("gen")) >= 5) else "???")
	if not exclude_added and added_type != "":
		res_types.append(added_type.to_lower())
	return res_types


func has_type(type_name: String) -> bool:
	# sim/pokemon.ts:1568-1578
	var low := type_name.to_lower()
	for t in get_types(false):
		if t.to_lower() == low:
			return true
	return false


func get_all_types() -> Array[String]:
	return get_types(false)


func has_ability(id: int) -> bool:
	# sim/pokemon.ts:1957-1964
	if ability_id != id:
		return false
	return not ignoring_ability()


func _item_effect(id: int) -> Dictionary:
	if id <= 0:
		return {}
	var b := _get_battle()
	var eff: Dictionary = {}
	if b != null:
		var ec: Object = b.get("event_core")
		if ec != null:
			var reg: Variant = ec.call("get_effect", "item:%d" % id)
			if reg is Dictionary and not (reg as Dictionary).is_empty():
				eff = (reg as Dictionary).duplicate(false)
	var meta: Dictionary = AssetDBRef.item_meta(id)
	for k in meta.keys():
		if not eff.has(k):
			eff[k] = meta[k]
	eff["id"] = "item:%d" % id
	eff["item_id"] = id
	eff["effect_type"] = "Item"
	eff["exists"] = true
	return eff


func get_item() -> Dictionary:
	# sim/pokemon.ts:1896-1898
	return _item_effect(item_id)


func has_item(id_or_array: Variant) -> bool:
	# sim/pokemon.ts:1900-1907
	if id_or_array is Array:
		var found: bool = false
		for v in (id_or_array as Array):
			if int(v) == item_id:
				found = true
				break
		if not found:
			return false
	elif int(id_or_array) != item_id:
		return false
	return not ignoring_item()


func ignoring_ability() -> bool:
	# sim/pokemon.ts:864-883 (Gen 9 branches omitted)
	var b := _get_battle()
	if (b == null or int(b.get("gen")) >= 5) and not is_active:
		return true
	if transformed and AssetDBRef.ability_has_flag(ability_id, "off_while_transformed"):
		return true
	if AssetDBRef.ability_has_flag(ability_id, "cant_suppress"):
		return false
	if volatiles.has("cond_380"):
		return true
	if ability_id == 256:
		return false
	if b != null:
		for p in b.call("get_all_active"):
			if p is Object and int((p as Object).get("ability_id")) == 256:
				var pv: Dictionary = (p as Object).get("volatiles")
				var pas: Dictionary = (p as Object).get("ability_state")
				if not pv.has("cond_380") and not bool((p as Object).get("transformed")) and not bool(pas.get("ending", false)):
					return true
	return false


func ignoring_item(is_fling: bool = false) -> bool:
	# sim/pokemon.ts:885-892 (Primal orbs omitted per Decision 36)
	var b := _get_battle()
	if (b == null or int(b.get("gen")) >= 5) and not is_active:
		return true
	if volatiles.has("cond_373"):
		return true
	if b != null:
		var fld: Object = b.get("field")
		if fld != null and bool(fld.call("is_move_478_active")):
			return true
	if is_fling:
		return (b == null or int(b.get("gen")) >= 5) and has_ability(103)
	return not AssetDBRef.item_has_flag(item_id, "ignore_klutz") and has_ability(103)


func is_nfe() -> bool:
	# data/items.ts:1872,1878 pokemon.baseSpecies.nfe -> base_species_dex (412 pack species incl. 9 patched)
	if base_species_dex <= 0:
		return false
	var b := _get_battle()
	if b != null:
		if bool(b.get("_has_custom_species_lookup")):
			var sp: Dictionary = b.call("lookup_species", base_species_dex)
			if sp.has("nfe"):
				return bool(sp["nfe"])
		return AssetDBRef.is_nfe(base_species_dex, str(b.get("_cache_dir")))
	return AssetDBRef.is_nfe(base_species_dex)


func get_nature_minus_stat() -> String:
	# sim/pokemon.ts:1970-1972 (getNature().minus): neutral when inc == dec -> ""
	var nid: int = StatsRef.clamp_int(nature, 0, 24)
	var inc_idx: int = nid / 5
	var dec_idx: int = nid % 5
	if inc_idx == dec_idx:
		return ""
	return StatsRef.NATURE_STAT_ORDER[dec_idx]


func dislikes_flavor_stat(stat_key: String) -> bool:
	var minus_stat: String = get_nature_minus_stat()
	return minus_stat != "" and minus_stat == stat_key.to_lower()


func eat_item(force: bool = false, source: Variant = null, source_effect: Variant = null) -> bool:
	# sim/pokemon.ts:1773-1814 (staleness clause omitted)
	if item_id <= 0:
		return false
	if (hp <= 0 and item_id != 188 and item_id != 189) or not is_active:
		return false
	var b := _get_battle()
	var ec: Object = b.get("event_core") if b != null else null
	if source_effect == null and b != null and not (b.get("current_effect") as Dictionary).is_empty():
		source_effect = b.get("current_effect")
	if source == null and b != null and not (b.get("event") as Dictionary).is_empty():
		source = (b.get("event") as Dictionary).get("target", null)
	var item_eff: Dictionary = get_item()
	if source_effect is Dictionary and EventCoreRef.effect_type_of(source_effect as Dictionary) == "Item":
		if str((source_effect as Dictionary).get("id", "")) != str(item_eff.get("id", "")) and source == self:
			return false
	if ec != null:
		var ui: Variant = ec.run_event(b, "UseItem", self, null, null, item_eff)
		if EventCoreRef.is_empty_return(ui):
			return false
		if not force:
			var tei: Variant = ec.run_event(b, "TryEatItem", self, null, null, item_eff)
			if EventCoreRef.is_empty_return(tei):
				return false
		if b != null:
			# sim/pokemon.ts:1798
			var eat_ev: Dictionary = {"item_id": item_id, "cause": "eat"}
			var ef: String = str(b.call("format_effect_id", source_effect))
			if ef != "" and ef != ("item:%d" % item_id):
				eat_ev["from"] = ef
			b.call("emit_event", "enditem", eat_ev, self)
		ec.single_event(b, "Eat", item_eff, item_state, self, source, source_effect)
		ec.run_event(b, "EatItem", self, source, source_effect, item_eff)
	elif b != null:
		b.call("emit_event", "enditem", {"item_id": item_id, "cause": "eat"}, self)
	last_item_id = item_id
	item_id = 0
	item_state = {}
	used_item_this_turn = true
	ate_berry = true
	if ec != null:
		ec.run_event(b, "AfterUseItem", self, null, null, item_eff)
	return true


func use_item(source: Variant = null, source_effect: Variant = null) -> bool:
	# sim/pokemon.ts:1816-1854
	if (hp <= 0 and not AssetDBRef.item_has_flag(item_id, "gem")) or not is_active:
		return false
	if item_id <= 0:
		return false
	var b := _get_battle()
	var ec: Object = b.get("event_core") if b != null else null
	if source_effect == null and b != null and not (b.get("current_effect") as Dictionary).is_empty():
		source_effect = b.get("current_effect")
	if source == null and b != null and not (b.get("event") as Dictionary).is_empty():
		source = (b.get("event") as Dictionary).get("target", null)
	var item_eff: Dictionary = get_item()
	if source_effect is Dictionary and EventCoreRef.effect_type_of(source_effect as Dictionary) == "Item":
		if str((source_effect as Dictionary).get("id", "")) != str(item_eff.get("id", "")) and source == self:
			return false
	if ec != null:
		var ui: Variant = ec.run_event(b, "UseItem", self, null, null, item_eff)
		if EventCoreRef.is_empty_return(ui):
			return false
	if b != null:
		# sim/pokemon.ts:1833-1840
		var u_ev: Dictionary = {"item_id": item_id, "cause": "gem" if AssetDBRef.item_has_flag(item_id, "gem") else "use"}
		var uf: String = str(b.call("format_effect_id", source_effect))
		if uf != "" and uf != ("item:%d" % item_id):
			u_ev["from"] = uf
		b.call("emit_event", "enditem", u_ev, self)
	var raw_boosts: Variant = item_eff.get("boosts", null)
	if raw_boosts is Dictionary and not (raw_boosts as Dictionary).is_empty() and b != null:
		b.call("boost", raw_boosts, self, source, item_eff)
	if ec != null:
		ec.single_event(b, "Use", item_eff, item_state, self, source, source_effect)
	last_item_id = item_id
	item_id = 0
	item_state = {}
	used_item_this_turn = true
	if ec != null:
		ec.run_event(b, "AfterUseItem", self, null, null, item_eff)
	return true


func take_item(source: Variant = null) -> Variant:
	# sim/pokemon.ts:1856-1871 (pendingStaleness omitted)
	if source == null:
		source = self
	var b := _get_battle()
	if b != null and int(b.get("gen")) <= 4 and (item_knocked_off or (source is Object and bool((source as Object).get("item_knocked_off")))):
		return false
	if item_id <= 0:
		return null
	var ec: Object = b.get("event_core") if b != null else null
	var item_eff: Dictionary = get_item()
	if ec != null:
		var tk: Variant = ec.run_event(b, "TakeItem", self, source, null, item_eff)
		if EventCoreRef.is_empty_return(tk):
			return false
	var old_iid: int = item_id
	var old_state: Dictionary = item_state
	item_id = 0
	item_state = {}
	if b != null:
		# sim/pokemon.ts:1868 (generic cause names per R11)
		var tf: String = str(b.call("format_effect_id", b.get("current_effect")))
		var cause: String = "take"
		if tf == "move:282": cause = "removed"
		elif tf in ["move:168", "move:343", "ability:124", "ability:170"]: cause = "stolen"
		elif tf in ["move:271", "move:415"]: cause = "swapped"
		elif tf == "move:510": cause = "destroyed"
		var tk_ev: Dictionary = {"item_id": old_iid, "cause": cause}
		if tf != "": tk_ev["from"] = tf
		b.call("emit_event", "enditem", tk_ev, self)
	if ec != null:
		ec.single_event(b, "End", item_eff, old_state, self)
		ec.run_event(b, "AfterTakeItem", self, null, null, item_eff)
	return item_eff


func set_item(new_item_id: int, source: Variant = null, effect: Variant = null) -> bool:
	# sim/pokemon.ts:1873-1894 (pendingStaleness omitted)
	if hp <= 0 or not is_active:
		return false
	var b := _get_battle()
	var ec: Object = b.get("event_core") if b != null else null
	var old_iid: int = item_id
	var old_item: Dictionary = get_item()
	var old_state: Dictionary = item_state
	item_id = new_item_id
	item_state = {"id": "item:%d" % item_id, "target_kind": "pokemon", "effect_order": int(b.call("next_effect_order")) if b != null else 0} if item_id > 0 else {}
	if b != null:
		var sf: String = str(b.call("format_effect_id", effect if effect != null else b.get("current_effect")))
		if item_id > 0:
			# sim/pokemon.ts:1886
			var it_ev: Dictionary = {"item_id": item_id}
			if sf != "": it_ev["from"] = sf
			b.call("emit_event", "item", it_ev, self)
		elif old_iid > 0:
			var ei_ev: Dictionary = {"item_id": old_iid, "cause": "thrown" if sf == "cond_374" else "use"}
			if sf != "": ei_ev["from"] = sf
			b.call("emit_event", "enditem", ei_ev, self)
	if ec != null:
		if not old_item.is_empty():
			ec.single_event(b, "End", old_item, old_state, self)
		if item_id > 0:
			ec.single_event(b, "Start", get_item(), item_state, self, source, effect)
	return true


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
	if (status_key == "powder" and has_type("grass")) or (status_key == "trapped" and has_type("ghost")) or (status_key == "weather:4" and has_type("ice")) or (status_key == "weather:3" and (has_type("ground") or has_type("rock") or has_type("steel"))):
		return false
	var b := _get_battle()
	if b != null:
		var imm: Variant = b.get("event_core").run_event(b, "Immunity", self, null, null, status_key)
		if EventCoreRef.is_empty_return(imm):
			return false
	return true


func try_set_status(status_id: int, source: Variant = null, source_effect: Variant = null) -> Variant:
	return set_status(status if status > 0 else status_id, source, source_effect)


func set_status(status_id: int, source: Variant = null, source_effect: Variant = null, ignore_immunities: bool = false) -> Variant:
	# sim/pokemon.ts:1690-1755 (F122c: missing source_effect defaults from battle.current_effect)
	if hp <= 0:
		return false
	var b := _get_battle()
	if b != null:
		var ev: Dictionary = b.get("event")
		if not ev.is_empty():
			if source == null:
				source = ev.get("source", null)
			if source_effect == null and not (b.get("current_effect") as Dictionary).is_empty():
				source_effect = b.get("current_effect")
	if source == null:
		source = self
	var src_mv_st: int = int((source_effect as Dictionary).get("status", 0)) if source_effect is Dictionary else 0
	if status == status_id:
		if src_mv_st > 0 and b != null:
			b.call("mark_last_move", "failed", true)
		return false
	if swollen_veil_active and status_id > 0 and source != self:
		if b != null:
			b.call("emit_event", "swollen_veil_block", {"kind": "status"}, self)
		return false
	if not ignore_immunities and status_id > 0:
		var has_ab212: bool = source is Object and source.has_method("has_ability") and bool(source.call("has_ability", 212))
		if not (has_ab212 and (status_id == StatsRef.STATUS_PSN or status_id == StatsRef.STATUS_TOX)):
			var imm_key: String = "status:%d" % (StatsRef.STATUS_PSN if status_id == StatsRef.STATUS_TOX else status_id)
			if not run_status_immunity(imm_key):
				if src_mv_st > 0 and b != null:
					b.call("mark_last_move", "immune", true)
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
		if b != null:
			# sim/pokemon.ts:1735 (before AfterSetStatus)
			var st_ev: Dictionary = {"status": status_id}
			var sf: String = str(b.call("format_effect_id", source_effect))
			if sf != "": st_ev["from"] = sf
			b.call("emit_event", "status", st_ev, self)
		if ev_core != null:
			var after_res: Variant = ev_core.run_event(b, "AfterSetStatus", self, source, source_effect, eff)
			if EventCoreRef.is_empty_return(after_res):
				return false
	return true


func _apply_hospital_cure_heal() -> int:
	# Hospital side rule (Plan §5.2, Decision 94): active status cure heals max(1, floor(max_hp / 10)).
	var b := _get_battle()
	if b == null or not bool(b.call("has_place_side_rule", "status_cure_plus_10pct_hp")):
		return 0
	if hp <= 0 or hp >= max_hp:
		return 0
	var res: Variant = heal(maxi(1, max_hp / 10))
	var amt: int = int(res) if (res is int or res is float) else 0
	if amt > 0:
		b.call("emit_event", "heal", {"hp": hp, "max_hp": max_hp, "amount": amt, "from": "hospital_cure"}, self)
	return amt


func _resolve_cure_from(b: Object, is_clear: bool) -> String:
	if b == null:
		return "cure"
	var ce_f: String = str(b.call("format_effect_id", b.get("current_effect")))
	if ce_f == "status:2":
		return "wake"
	if ce_f == "status:3":
		var am: Dictionary = b.get("active_move")
		if is_clear and not am.is_empty():
			var am_f: String = str(b.call("format_effect_id", am))
			if am_f != "":
				return am_f
		return "thaw"
	if ce_f != "":
		return ce_f
	var am2: Dictionary = b.get("active_move")
	if not am2.is_empty():
		var am2_f: String = str(b.call("format_effect_id", am2))
		if am2_f != "":
			return am2_f
	return "cure"


func cure_status(silent: bool = false, is_active_cure: bool = true) -> bool:
	# sim/pokemon.ts:1680-1688: emits cure record, calls set_status(0) — NO End event.
	if hp <= 0 or status == StatsRef.STATUS_NONE:
		return false
	var cured_st: int = status
	var b := _get_battle()
	if b != null:
		if not silent and side != null:
			b.call("record_action", {"side": int(side.get("id")), "kind": "cure", "status": cured_st})
		var c_ev: Dictionary = {"status": cured_st, "from": _resolve_cure_from(b, false)}
		if silent: c_ev["silent"] = true
		b.call("emit_event", "curestatus", c_ev, self)
	if cured_st == StatsRef.STATUS_SLP:
		remove_volatile("cond_171")
	set_status(StatsRef.STATUS_NONE)
	if is_active_cure and cured_st >= StatsRef.STATUS_PAR and cured_st <= StatsRef.STATUS_TOX:
		_apply_hospital_cure_heal()
	return true


func clear_status(is_active_cure: bool = false) -> bool:
	# sim/pokemon.ts:1760-1767: silent clear, calls set_status(0) — NO End event.
	if hp <= 0 or status == StatsRef.STATUS_NONE:
		return false
	var cured_st: int = status
	var b := _get_battle()
	if b != null:
		var c_ev: Dictionary = {"status": cured_st, "from": _resolve_cure_from(b, true)}
		if not (cured_st == StatsRef.STATUS_FRZ and str(b.call("format_effect_id", b.get("current_effect"))) == "status:3"):
			c_ev["silent"] = true
		b.call("emit_event", "curestatus", c_ev, self)
	if cured_st == StatsRef.STATUS_SLP:
		remove_volatile("cond_171")
	set_status(StatsRef.STATUS_NONE)
	if is_active_cure and cured_st >= StatsRef.STATUS_PAR and cured_st <= StatsRef.STATUS_TOX:
		_apply_hospital_cure_heal()
	return true


func add_volatile(cond_id: String, source: Variant = null, source_effect: Variant = null, linked_status: String = "") -> Variant:
	# sim/pokemon.ts:1974-2032
	var b := _get_battle()
	var ev_core: Object = b.get("event_core") if b != null else null
	var eff: Dictionary = ev_core.get_effect(cond_id) if ev_core != null else {}
	if eff.is_empty():
		eff = {"id": cond_id, "effect_type": "Condition"}
	if hp <= 0 and not bool(eff.get("affects_fainted", false)):
		return false
	if linked_status != "" and source is Object and int((source as Object).get("hp")) <= 0:
		return false
	if b != null:
		var ev: Dictionary = b.get("event")
		if not ev.is_empty():
			if source == null:
				source = ev.get("source", null)
			if source_effect == null and not (b.get("current_effect") as Dictionary).is_empty():
				source_effect = b.get("current_effect")
	if source == null:
		source = self
	if volatiles.has(cond_id):
		var cbs: Dictionary = eff.get("callbacks", {})
		if ev_core != null and cbs.has("onRestart"):
			var r_res: Variant = ev_core.single_event(b, "Restart", eff, volatiles[cond_id], self, source, source_effect)
			if b != null and cond_id == "cond_254" and not EventCoreRef.is_empty_return(r_res) and volatiles.has(cond_id):
				b.call("emit_event", "start", {"cond": cond_id, "layers": int((volatiles[cond_id] as Dictionary).get("layers", 1))}, self)
			return r_res
		return false
	if not run_status_immunity(cond_id):
		if source_effect is Dictionary and int((source_effect as Dictionary).get("status", 0)) > 0 and b != null:
			b.call("mark_last_move", "immune", true)
		return false
	if ev_core != null:
		var try_res: Variant = ev_core.run_event(b, "TryAddVolatile", self, source, source_effect, eff)
		if EventCoreRef.is_empty_return(try_res):
			return try_res
	var st: Dictionary = {"id": cond_id, "target_kind": "pokemon", "target_ref": weakref(self)}
	if source is Object:
		st["source_ref"] = weakref(source)
		if source.has_method("get_slot"):
			st["source_slot"] = str(source.call("get_slot"))
	if source_effect != null:
		st["source_effect"] = source_effect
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
	if b != null:
		if cond_id == "must_recharge":
			# data/conditions.ts:367
			b.call("emit_event", "mustrecharge", {}, self)
		else:
			# sim/pokemon.ts:2017
			var v_ev: Dictionary = {"cond": cond_id}
			var vf: String = str(b.call("format_effect_id", source_effect))
			if vf != "" and vf != cond_id:
				v_ev["from"] = vf
			if cond_id in SILENT_VOLATILES:
				v_ev["silent"] = true
			b.call("emit_event", "start", v_ev, self)
	if linked_status != "" and source is Object:
		var src_obj: Object = source
		var src_vols: Dictionary = src_obj.get("volatiles")
		if not src_vols.has(linked_status):
			src_obj.call("add_volatile", linked_status, self, source_effect)
			if src_vols.has(linked_status):
				(src_vols[linked_status] as Dictionary)["linked_pokemon"] = [weakref(self)]
				(src_vols[linked_status] as Dictionary)["linked_status"] = cond_id
		else:
			var src_st: Dictionary = src_vols[linked_status]
			var src_lp: Array = src_st.get("linked_pokemon", [])
			src_lp.append(weakref(self))
			src_st["linked_pokemon"] = src_lp
			if str(src_st.get("linked_status", "")) == "":
				src_st["linked_status"] = cond_id
		st["linked_pokemon"] = [weakref(src_obj)]
		st["linked_status"] = linked_status
	return true


func remove_volatile(cond_id: String) -> bool:
	# sim/pokemon.ts:2040-2051: HP check required; removes linked partner volatiles.
	if hp <= 0 or not volatiles.has(cond_id):
		return false
	var vst: Dictionary = volatiles[cond_id] if volatiles[cond_id] is Dictionary else {}
	var linked_pokemon: Array = (vst.get("linked_pokemon", []) as Array).duplicate() if vst.get("linked_pokemon", null) is Array else []
	var linked_status: String = str(vst.get("linked_status", ""))
	var b := _get_battle()
	if b != null:
		b.get("event_core").single_event(b, "End", b.get("event_core").get_effect(cond_id), volatiles[cond_id], self)
	volatiles.erase(cond_id)
	if b != null:
		# sim/pokemon.ts:2048
		var e_ev: Dictionary = {"cond": cond_id}
		var ef: String = str(b.call("format_effect_id", b.get("current_effect")))
		if ef != "" and ef != cond_id:
			e_ev["from"] = ef
		if cond_id in SILENT_VOLATILES or cond_id == "must_recharge":
			e_ev["silent"] = true
		b.call("emit_event", "end", e_ev, self)
	if not linked_pokemon.is_empty() and linked_status != "":
		remove_linked_volatiles(linked_status, linked_pokemon)
	return true


func erase_volatile_logged(cond_id: String, silent: bool = true) -> bool:
	if not volatiles.has(cond_id):
		return false
	volatiles.erase(cond_id)
	var b := _get_battle()
	if b != null:
		var e_ev: Dictionary = {"cond": cond_id}
		if silent:
			e_ev["silent"] = true
		b.call("emit_event", "end", e_ev, self)
	return true


func remove_linked_volatiles(linked_status: String, linked_pokemon: Array) -> void:
	# sim/pokemon.ts:2053-2063
	for entry in linked_pokemon.duplicate():
		var lp_obj: Object = (entry as WeakRef).get_ref() as Object if entry is WeakRef else (entry as Object if entry is Object else null)
		if lp_obj == null:
			continue
		var p_vols: Dictionary = lp_obj.get("volatiles")
		if not p_vols.has(linked_status):
			continue
		var vdata: Dictionary = p_vols[linked_status]
		var links: Array = vdata.get("linked_pokemon", [])
		var kept: Array = []
		var removed_one: bool = false
		for r in links:
			var ro: Object = (r as WeakRef).get_ref() as Object if r is WeakRef else (r as Object if r is Object else null)
			if ro == null:
				continue
			if not removed_one and ro == self:
				removed_one = true
				continue
			kept.append(r)
		vdata["linked_pokemon"] = kept
		if kept.is_empty():
			lp_obj.call("remove_volatile", linked_status)


func deduct_pp(move_id: int, amount: int = 1, _slot_hint: int = -1) -> int:
	# sim/pokemon.ts:894-908: always resolves via getMoveData (linear scan from slot 0).
	var slot_dict: Dictionary = get_move_data(move_id)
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


func move_used(move_or_id: Variant, target_loc: int = 0) -> void:
	# sim/pokemon.ts:910-921 (last_move_used is set in BattleActions.use_move_inner)
	if move_or_id is Dictionary:
		last_move = move_or_id
		move_this_turn = int((move_or_id as Dictionary).get("id", 0))
	else:
		move_this_turn = int(move_or_id)
	if move_this_turn > 0:
		used_move_counts[move_this_turn] = int(used_move_counts.get(move_this_turn, 0)) + 1
	last_move_target_loc = target_loc


func get_weight() -> int:
	# sim/pokemon.ts:685-688
	var b := _get_battle()
	var w: int = weight_hg
	if b != null:
		w = int(b.get("event_core").run_event(b, "ModifyWeight", self, null, null, w))
	return maxi(1, w)


func get_move_data(move_id: int) -> Dictionary:
	# sim/pokemon.ts:690-698
	for m in moves:
		if int(m.get("move_id", 0)) == move_id:
			return m
	return {}


func positive_boosts() -> int:
	# sim/pokemon.ts:1264-1271
	var total: int = 0
	for v in boosts.values():
		if int(v) > 0:
			total += int(v)
	return total


func effective_weather() -> int:
	# sim/pokemon.ts:2195-2212 (item #1181 ignores sun/rain)
	var b := _get_battle()
	var fld: Object = b.get("field") if b != null else null
	if fld == null:
		return 0
	var wid: int = int(fld.call("effective_weather"))
	if (wid == 1 or wid == 2) and has_item(1181):
		return 0
	return wid


func got_attacked(move: Dictionary, dmg: Variant, source: Object) -> void:
	# sim/pokemon.ts:923-934
	attacked_by.append({
		"source_ref": weakref(source) if source != null else null,
		"damage": int(dmg) if (dmg is int or dmg is float) else 0,
		"move_id": int(move.get("id", 0)),
		"this_turn": true,
		"slot": str(source.call("get_slot")) if source != null else "",
		"damage_value": dmg,
	})


func get_last_attacked_by() -> Dictionary:
	# sim/pokemon.ts:936-939
	return {} if attacked_by.is_empty() else attacked_by[attacked_by.size() - 1]


func get_last_damaged_by(filter_out_same_side: Variant = null) -> Dictionary:
	# sim/pokemon.ts:941-948
	for i in range(attacked_by.size() - 1, -1, -1):
		var entry: Dictionary = attacked_by[i]
		var dv: Variant = entry.get("damage_value", null)
		if not (dv is int or dv is float):
			continue
		if filter_out_same_side != null:
			var sr: Variant = entry.get("source_ref", null)
			var src_obj: Object = (sr as WeakRef).get_ref() as Object if sr is WeakRef else (sr as Object if sr is Object else null)
			if src_obj != null and is_ally(src_obj):
				continue
		return entry
	return {}


func get_locked_move() -> Variant:
	# sim/pokemon.ts:955-958
	var b := _get_battle()
	if b == null:
		return null
	var lm: Variant = b.get("event_core").priority_event(b, "LockMove", self)
	if (lm is bool and bool(lm)) or EventCoreRef.is_empty_return(lm) or (lm is String and lm == EventCoreRef.NO_CHANGE):
		return null
	return lm


func get_move_hit_data(move: Dictionary) -> Dictionary:
	if not (move.get("move_hit_data", null) is Dictionary):
		move["move_hit_data"] = {}
	var mhd: Dictionary = move["move_hit_data"]
	var skey: String = "%d:%d" % [int(side.get("id")) if side != null else 0, slot]
	if not mhd.has(skey):
		mhd[skey] = {"crit": false, "type_mod": 0, "bypass_protect": false}
	return mhd[skey]


func _is_cond_507_lifted() -> bool:
	# sim/pokemon.ts:2172-2180
	if volatiles.has("cond_507"):
		return true
	var f_side: Object = side.call("foe_side") if side != null else null
	if f_side != null:
		for foe_act in f_side.get("active"):
			if foe_act is Object and (foe_act.get("volatiles") as Dictionary).has("cond_507"):
				var sr: Variant = ((foe_act.get("volatiles") as Dictionary)["cond_507"] as Dictionary).get("source_ref", null)
				var src_obj: Object = (sr as WeakRef).get_ref() as Object if sr is WeakRef else (sr as Object if sr is Object else null)
				if src_obj == self:
					return true
	return false


func is_cond_507_lifted() -> bool:
	return _is_cond_507_lifted()


func is_semi_invulnerable() -> bool:
	# sim/pokemon.ts:2167-2170
	for vid in SEMI_INVULNERABLE_VOLATILES:
		if volatiles.has(vid):
			return true
	return _is_cond_507_lifted()


func get_move_targets(move: Dictionary, target: Object) -> Dictionary:
	# sim/pokemon.ts:791-862 for singles
	var targets: Array = []
	var mt: String = str(move.get("target", "normal"))
	var b := _get_battle()
	var foe_s: Object = side.call("foe_side") if side != null else null
	var foe_act: Object = foe_s.call("active_battler") if foe_s != null else null
	var fv: Variant = move.get("flags", [])
	var has_fut: bool = (fv is Array and (fv as Array).has("future_move")) or (fv is Dictionary and bool((fv as Dictionary).get("future_move", false)))
	var has_mp: bool = (fv is Array and (fv as Array).has("ability_46_always_applies")) or (fv is Dictionary and bool((fv as Dictionary).get("ability_46_always_applies", false)))
	if mt in ["all", "foeSide", "allySide", "allyTeam"]:
		if not mt.begins_with("foe") and hp > 0: targets.append(self)
		if not mt.begins_with("ally") and foe_act != null: targets.append(foe_act)
	elif mt == "allAdjacent" or mt == "allAdjacentFoes":
		if foe_act != null and int(foe_act.get("hp")) > 0: targets.append(foe_act)
	elif mt == "allies":
		if hp > 0: targets.append(self)
	else:
		var cur_t: Object = target
		if cur_t == null or (bool(cur_t.get("fainted")) and cur_t.get("side") != side):
			cur_t = b.call("get_random_target", self, move) if b != null else null
			if cur_t == null: return {"targets": [], "pressure_targets": []}
		if bool(move.get("smart_target", false)): move["smart_target"] = false
		targets.append(cur_t)
		if bool(cur_t.get("fainted")) and not has_fut: return {"targets": [], "pressure_targets": []}
	var pt: Array = [] if mt == "foeSide" else targets
	if has_mp: pt = [foe_act] if (foe_act != null and int(foe_act.get("hp")) > 0) else []
	return {"targets": targets, "pressure_targets": pt}


func clear_ability() -> Variant:
	# sim/pokemon.ts:1966-1968
	return set_ability(0)


func clear_item() -> bool:
	# sim/pokemon.ts:1909-1911
	return set_item(0)


func calculate_stat(stat_name: String, boost: int, modifier: float = 1.0, stat_user: Object = null) -> int:
	# sim/pokemon.ts:560-594
	var actual_stat: String = stat_name
	var b := _get_battle()
	var fld: Object = b.get("field") if b != null else null
	if fld != null and bool(fld.call("has_pseudo_weather", "cond_472")):
		if actual_stat == "def":
			actual_stat = "spd"
		elif actual_stat == "spd":
			actual_stat = "def"
	var eff_boost: int = boost
	if b != null:
		var b_map: Dictionary = {stat_name: boost}
		var mod_b: Variant = b.get("event_core").run_event(b, "ModifyBoost", stat_user if stat_user != null else self, null, null, b_map)
		if mod_b is Dictionary:
			eff_boost = int((mod_b as Dictionary).get(stat_name, eff_boost))
	var val: int = StatsRef.apply_stage(int(stored_stats.get(actual_stat, 1)), eff_boost)
	return EventCoreRef.modify(val, modifier) if modifier != 1.0 else val


func get_stat(stat_name: String, unboosted: bool = false, unmodified: bool = false) -> int:
	# sim/pokemon.ts:596-639
	var b := _get_battle()
	var val: int = int(stored_stats.get(stat_name, 1))
	var boost_stat: String = stat_name
	if unmodified and b != null:
		var fld: Object = b.get("field")
		if fld != null and bool(fld.call("has_pseudo_weather", "cond_472")):
			if boost_stat == "def":
				boost_stat = "spd"
			elif boost_stat == "spd":
				boost_stat = "def"
	if not unboosted:
		var cur_boosts: Dictionary = boosts
		if not unmodified and b != null:
			var mod_b: Variant = b.get("event_core").run_event(b, "ModifyBoost", self, null, null, boosts.duplicate())
			if mod_b is Dictionary:
				cur_boosts = mod_b
		val = StatsRef.apply_stage(val, int(cur_boosts.get(boost_stat, 0)))
	if not unmodified and b != null:
		var ev_core: Object = b.get("event_core")
		var ev_map := {"atk": "ModifyAtk", "def": "ModifyDef", "spa": "ModifySpA", "spd": "ModifySpD", "spe": "ModifySpe"}
		if ev_map.has(stat_name):
			val = int(ev_core.run_event(b, ev_map[stat_name], self, null, null, val))
	if stat_name == "spe" and val > 10000:
		val = 10000
	return val


func get_best_stat(unboosted: bool = false, unmodified: bool = false) -> String:
	# sim/pokemon.ts:656-668
	var stat_name: String = "atk"
	var best_stat: int = 0
	for sk in ["atk", "def", "spa", "spd", "spe"]:
		var val: int = get_stat(sk, unboosted, unmodified)
		if val > best_stat:
			stat_name = sk
			best_stat = val
	return stat_name


func get_action_speed() -> int:
	# sim/pokemon.ts:641-649
	var spe: int = get_stat("spe", false, false)
	var b := _get_battle()
	var fld: Object = b.get("field") if b != null else null
	if fld != null and not (fld.call("get_pseudo_weather", "cond_433") as Dictionary).is_empty():
		spe = 10000 - spe
	return StatsRef.trunc_int(spe, 13)


func update_speed() -> int:
	speed = get_action_speed()
	return speed


func is_grounded(negate_immunity: bool = false) -> Variant:
	# sim/pokemon.ts:2153-2165 (items 255 & 584; ability #26 returns null)
	var b := _get_battle()
	var fld: Object = b.get("field") if b != null else null
	if fld != null and bool(fld.call("has_pseudo_weather", "cond_356")):
		return true
	if volatiles.has("cond_275") and (b == null or int(b.get("gen")) >= 4):
		return true
	if volatiles.has("cond_479"):
		return true
	var eff_item: int = 0 if ignoring_item() else item_id
	if eff_item == 255:
		return true
	if not negate_immunity and has_type("flying") and not (has_type("???") and volatiles.has("cond_355")):
		return false
	if has_ability(26) and (b == null or not bool(b.call("suppressing_ability", self))):
		return null
	if volatiles.has("cond_393"):
		return false
	if volatiles.has("cond_477"):
		return false
	return eff_item != 584


func run_immunity(source: Variant, message: bool = false) -> bool:
	# sim/pokemon.ts:2242-2273
	if source == null: return true
	var mtype: String = str((source as Dictionary).get("type", "???")).to_lower() if source is Dictionary else str(source).to_lower()
	if source is Dictionary:
		var ign: Variant = (source as Dictionary).get("ignore_immunity", null)
		if ign is bool and bool(ign): return true
		if ign is Dictionary:
			for k in (ign as Dictionary).keys():
				if str(k).to_lower() == mtype and bool((ign as Dictionary)[k]): return true
	if mtype == "" or mtype == "???": return true
	var b := _get_battle()
	var neg: bool = b != null and EventCoreRef.is_empty_return(b.get("event_core").run_event(b, "NegateImmunity", self, mtype))
	var not_immune: Variant = is_grounded(neg) if mtype == "ground" else (neg or AssetDBRef.type_effectiveness(mtype, get_all_types()) > 0.0)
	if not_immune is bool and bool(not_immune): return true
	if message and b != null:
		b.call("mark_last_move", "immune", true)
		if not_immune == null and has_ability(26):
			b.call("mark_last_move", "immune_ability", 26)
	return false


func run_effectiveness(move: Dictionary) -> int:
	# sim/pokemon.ts:2214-2239: per-type Effectiveness singleEvent + runEvent
	var mtype: String = str(move.get("type", "???")).to_lower()
	if mtype == "???":
		return 0
	var b := _get_battle()
	var ec: Object = b.get("event_core") if b != null else null
	var total_mod: int = 0
	for dt in get_all_types():
		var type_mod: int = 0
		var single: float = AssetDBRef.type_effectiveness(mtype, [dt])
		if single > 1.5:
			type_mod = 1
		elif single > 0.0 and single < 0.75:
			type_mod = -1
		if ec != null:
			var sr: Variant = ec.single_event(b, "Effectiveness", move, {}, self, dt, move, type_mod)
			if sr is int or sr is float:
				type_mod = int(sr)
			var rr: Variant = ec.run_event(b, "Effectiveness", self, dt, move, type_mod)
			if rr is int or rr is float:
				type_mod = int(rr)
		total_mod += type_mod
	return total_mod


func get_capped_boost(boost_map: Dictionary) -> Dictionary:
	# sim/pokemon.ts:1216-1225
	var capped := {}
	for k in boost_map.keys():
		var bk: String = str(k)
		var val: int = int(boost_map[k])
		if val != 0 and boosts.has(bk):
			capped[bk] = StatsRef.clamp_int(int(boosts[bk]) + val, -6, 6) - int(boosts[bk])
	return capped


func boost_by(boost_map: Dictionary) -> int:
	# sim/pokemon.ts:1227-1236
	var capped := get_capped_boost(boost_map)
	var delta: int = 0
	for k in capped.keys():
		delta = int(capped[k])
		boosts[str(k)] = int(boosts[str(k)]) + delta
	return delta


func set_boost(boost_map: Dictionary) -> void:
	for k in boost_map.keys():
		if boosts.has(str(k)): boosts[str(k)] = int(boost_map[k])


func clear_boosts() -> void:
	for k in boosts.keys():
		boosts[k] = 0


func set_ability(new_ability_id: int, source: Variant = null, source_effect: Variant = null, is_from_forme_change: bool = false, is_transform: bool = false) -> Variant:
	# sim/pokemon.ts:1915-1951
	if hp <= 0:
		return false
	var b := _get_battle()
	var ec: Object = b.get("event_core") if b != null else null
	if source_effect == null and b != null and not (b.get("current_effect") as Dictionary).is_empty():
		source_effect = b.get("current_effect")
	var old_id: int = ability_id
	if not is_from_forme_change:
		if AssetDBRef.ability_has_flag(new_ability_id, "cant_suppress") or AssetDBRef.ability_has_flag(old_id, "cant_suppress"):
			return false
	var new_eff: Dictionary = ec.get_effect("ability:%d" % new_ability_id) if (ec != null and new_ability_id > 0) else {}
	if new_eff.is_empty():
		new_eff = {"id": "ability:%d" % new_ability_id if new_ability_id > 0 else "", "effect_type": "Ability", "num": new_ability_id}
	if not is_from_forme_change and not is_transform and ec != null:
		var sa_res: Variant = ec.run_event(b, "SetAbility", self, source, source_effect, new_eff)
		if EventCoreRef.is_empty_return(sa_res):
			return sa_res
	if ec != null and old_id > 0:
		ec.single_event(b, "End", ec.get_effect("ability:%d" % old_id), ability_state, self, source)
	ability_id = new_ability_id
	ability_state = {"id": "ability:%d" % ability_id, "target_kind": "pokemon", "effect_order": int(b.call("next_effect_order")) if (b != null and is_active) else 0} if ability_id > 0 else {}
	if b != null and not is_transform and not is_from_forme_change and ability_id != old_id:
		# sim/pokemon.ts:1945
		var ab_f: String = str(b.call("format_effect_id", source_effect))
		if ability_id > 0:
			var ab_ev: Dictionary = {"ability_id": ability_id, "old_ability_id": old_id}
			if ab_f != "": ab_ev["from"] = ab_f
			b.call("emit_event", "ability", ab_ev, self)
		elif old_id > 0:
			var ea_ev: Dictionary = {"ability_id": old_id}
			if ab_f != "": ea_ev["from"] = ab_f
			b.call("emit_event", "endability", ea_ev, self)
	if ec != null and ability_id > 0 and (b == null or int(b.get("gen")) > 3) and (not is_transform or old_id != ability_id or (b != null and int(b.get("gen")) <= 4)):
		ec.single_event(b, "Start", ec.get_effect("ability:%d" % ability_id), ability_state, self, source)
	return old_id


func set_species(sp_data: Dictionary, source: Variant = null, is_transform: bool = false) -> bool:
	# sim/pokemon.ts:1393-1426
	var b := _get_battle()
	var sp: Variant = sp_data
	if b != null:
		var ev_src: Variant = source if source != null else b.get("current_effect")
		sp = b.get("event_core").run_event(b, "ModifySpecies", self, null, ev_src, sp_data)
		if EventCoreRef.is_empty_return(sp) or not (sp is Dictionary):
			return false
	var spd: Dictionary = sp as Dictionary
	species_dex = int(spd.get("dex", species_dex))
	effective_form = str(spd.get("effective_form", spd.get("form", "")))
	pokemon_id = int(spd.get("pokemon_id", species_dex))
	var raw_bs: Variant = spd.get("base_stats", null)
	if raw_bs is Dictionary and not (raw_bs as Dictionary).is_empty():
		for k in ["hp", "atk", "def", "spa", "spd", "spe"]:
			base_stats[k] = int((raw_bs as Dictionary).get(k, base_stats.get(k, 50)))
	var sp_types: Variant = spd.get("types", [])
	if sp_types is Array and not (sp_types as Array).is_empty():
		set_type(sp_types, true)
	added_type = str(spd.get("added_type", "")).to_lower()
	weight_hg = int(spd.get("weight_hg", base_weight_hg))
	var calc := StatsRef.calc_all_stats(base_stats, ivs, evs, level, nature, species_dex)
	var new_stats := _scaled_stats_from_calc(calc, alpha_mult)
	if not is_transform:
		base_stored_stats = new_stats.duplicate()
	for sk in ["atk", "def", "spa", "spd", "spe"]:
		stored_stats[sk] = int(new_stats[sk])
	speed = int(stored_stats["spe"])
	return true


func update_max_hp() -> void:
	# sim/pokemon.ts:1504-1512 (no Dynamax per Decision 36; base_max_hp == max_hp)
	var calc := StatsRef.calc_all_stats(base_stats, ivs, evs, level, nature, species_dex)
	var new_max_hp: int = int(calc["hp"]) * maxi(1, alpha_mult)
	if new_max_hp == max_hp:
		return
	var old_hp: int = hp
	hp = 0 if hp <= 0 else maxi(1, new_max_hp - (max_hp - hp))
	max_hp = new_max_hp
	var b := _get_battle()
	if b != null and hp != old_hp:
		if hp > old_hp:
			b.call("emit_event", "heal", {"hp": hp, "max_hp": max_hp, "amount": hp - old_hp, "from": "formechange", "silent": true}, self)
		else:
			b.call("emit_event", "damage", {"hp": hp, "max_hp": max_hp, "amount": old_hp - hp, "from": "formechange", "silent": true}, self)


func regress_base_form() -> void:
	# sim/battle.ts:2555-2559: restore initial set base form & ability before clear_volatile on faint
	if not _init_species_data.is_empty():
		base_species_dex = int(_init_species_data.get("dex", base_species_dex))
		base_effective_form = str(_init_species_data.get("effective_form", ""))
		base_pokemon_id = int(_init_species_data.get("pokemon_id", base_species_dex))
		orig_base_stats = (_init_species_data.get("base_stats", orig_base_stats) as Dictionary).duplicate()
		base_types = []
		for t in (_init_species_data.get("types", []) as Array):
			base_types.append(str(t))
		base_weight_hg = int(_init_species_data.get("weight_hg", base_weight_hg))
	base_ability_id = _init_ability_id


func _resolve_form_data(form_id: Variant) -> Dictionary:
	var b := _get_battle()
	if form_id is Dictionary:
		var d: Dictionary = (form_id as Dictionary).duplicate(true)
		if not d.has("dex"): d["dex"] = int(d.get("species_dex", species_dex))
		if not d.has("pokemon_id"): d["pokemon_id"] = int(d["dex"])
		if not d.has("effective_form"): d["effective_form"] = str(d.get("form_identifier", d.get("form", "")))
		return d
	var use_bf: bool = false
	var pid: int = 0
	if form_id is int or form_id is float:
		pid = int(form_id)
		use_bf = pid >= 10000
	elif form_id is String:
		var s: String = str(form_id).strip_edges()
		if s == "":
			pid = base_pokemon_id if base_pokemon_id >= 10000 else base_species_dex
			use_bf = pid >= 10000
		elif s.begins_with("bf:"):
			pid = int(s.substr(3))
			use_bf = true
		elif s.is_valid_int():
			pid = int(s)
			use_bf = pid >= 10000
	if pid <= 0:
		return {}
	var raw: Dictionary = {}
	if use_bf:
		raw = b.call("lookup_battle_form", pid) if (b != null and b.has_method("lookup_battle_form")) else AssetDBRef.battle_form(pid)
		if not raw.is_empty():
			raw = raw.duplicate(true)
			raw["dex"] = int(raw.get("species_dex", raw.get("dex", species_dex)))
			raw["pokemon_id"] = int(raw.get("pokemon_id", pid))
			var ef: String = str(raw.get("effective_form", raw.get("form_identifier", "")))
			raw["effective_form"] = ef if ef != "" else ("bf_%d" % pid)
	else:
		raw = b.call("lookup_species", pid, "") if (b != null and b.has_method("lookup_species")) else AssetDBRef.species(pid)
		if not raw.is_empty():
			raw = raw.duplicate(true)
			raw["dex"] = int(raw.get("dex", pid))
			raw["pokemon_id"] = int(raw.get("pokemon_id", pid))
			raw["effective_form"] = ""
	return raw


func forme_change(form_id: Variant, source: Variant = null, is_permanent: bool = false, ability_slot: Variant = 0) -> bool:
	# sim/pokemon.ts:1433-1502 (Gen 8; keeps status, boosts, volatiles, moves)
	var b := _get_battle()
	if source == null and b != null and not (b.get("current_effect") as Dictionary).is_empty():
		source = b.get("current_effect")
	var raw_sp: Dictionary = _resolve_form_data(form_id)
	if raw_sp.is_empty():
		return false
	if not set_species(raw_sp, source, false):
		return false
	if b != null and int(b.get("gen")) <= 2:
		return true
	var is_mega_item: bool = is_permanent and source is Dictionary and EventCoreRef.effect_type_of(source as Dictionary) == "Item"
	if is_permanent:
		base_species_dex = species_dex
		base_effective_form = effective_form
		base_pokemon_id = pokemon_id
		orig_base_stats = base_stats.duplicate()
		base_types = types.duplicate()
		base_weight_hg = weight_hg
		update_max_hp()
		# sim/pokemon.ts:1456-1474: permanent item-source change (Mega Evo) records action, sets move_this_turn_result & forme_regression
		if is_mega_item:
			move_this_turn_result = true
			forme_regression = true
			if b != null and side != null:
				b.call("record_action", {"side": int(side.get("id")), "kind": "mega", "pokemon_id": pokemon_id})
	if b != null:
		if is_mega_item:
			# sim/pokemon.ts:1463
			b.call("emit_event", "mega", {"pokemon_id": pokemon_id, "form": effective_form, "item_id": item_id}, self)
		else:
			# sim/pokemon.ts:1489
			var fc_ev: Dictionary = {"pokemon_id": pokemon_id, "form": effective_form}
			var fcf: String = str(b.call("format_effect_id", source))
			if fcf != "": fc_ev["from"] = fcf
			b.call("emit_event", "formechange", fc_ev, self)
	var src_id: String = str((source as Dictionary).get("id", "")) if source is Dictionary else ""
	if is_permanent and src_id != "ability:209" and src_id != "ability:248":
		var new_ab: int = 0
		var ab_list: Variant = raw_sp.get("abilities", null)
		var sl_str: String = str(ability_slot).strip_edges().to_upper()
		if sl_str == "H" or sl_str == "2":
			new_ab = int(raw_sp.get("hidden_ability_id", 0))
		if new_ab <= 0 and ab_list is Array and not (ab_list as Array).is_empty():
			var sl_idx: int = 1 if sl_str == "1" else 0
			new_ab = int((ab_list as Array)[sl_idx]) if sl_idx < (ab_list as Array).size() else int((ab_list as Array)[0])
		if new_ab <= 0:
			new_ab = int(raw_sp.get("ability_id", 0))
		if new_ab > 0:
			if illusion != null and source != null:
				ability_id = 0
			if source != null or not AssetDBRef.ability_has_flag(ability_id, "cant_suppress"):
				set_ability(new_ab, null, null, true)
			base_ability_id = new_ab
	return true


func transform_into(target_pkmn: Object, effect: Variant = null) -> bool:
	# sim/pokemon.ts:1276-1386 (Gen 8; keeps HP/max_hp & gender; fails on active #149 illusion or alpha_mult > 1)
	if target_pkmn == null or bool(target_pkmn.get("fainted")) or int(target_pkmn.get("alpha_mult")) > 1 or illusion != null or target_pkmn.get("illusion") != null:
		return false
	var b := _get_battle()
	var b_gen: int = int(b.get("gen")) if b != null else 8
	var t_vols: Dictionary = target_pkmn.get("volatiles")
	if (t_vols.has("cond_164") and b_gen >= 5) or (bool(target_pkmn.get("transformed")) and b_gen >= 2) or (transformed and b_gen >= 5):
		return false
	var t_base_types: Array = (target_pkmn.get("base_types") as Array).duplicate()
	if t_base_types.is_empty():
		t_base_types = (target_pkmn.get("types") as Array).duplicate()
	var sp_dict := {
		"dex": int(target_pkmn.get("species_dex")),
		"effective_form": str(target_pkmn.get("effective_form")),
		"pokemon_id": int(target_pkmn.get("pokemon_id")),
		"base_stats": (target_pkmn.get("base_stats") as Dictionary).duplicate(),
		"types": t_base_types,
		"weight_hg": int(target_pkmn.get("base_weight_hg")),
	}
	if not set_species(sp_dict, effect, true):
		return false
	transformed = true
	weight_hg = int(target_pkmn.get("weight_hg"))
	var t_types: Variant = target_pkmn.call("get_types", true)
	if t_vols.has("cond_355") and t_vols["cond_355"] is Dictionary and (t_vols["cond_355"] as Dictionary).has("type_was"):
		t_types = (t_vols["cond_355"] as Dictionary)["type_was"]
	set_type(t_types, true)
	added_type = str(target_pkmn.get("added_type"))
	var t_stats: Dictionary = target_pkmn.get("stored_stats")
	for sk in ["atk", "def", "spa", "spd", "spe"]:
		stored_stats[sk] = int(t_stats.get(sk, 1))
	times_attacked = int(target_pkmn.get("times_attacked"))
	moves = []
	for ms in (target_pkmn.get("moves") as Array):
		var msd: Dictionary = ms as Dictionary
		var mid: int = int(msd.get("move_id", 0))
		var base_pp: int = int(msd.get("max_pp", 5))
		if b != null:
			var mdata: Dictionary = b.call("lookup_move", mid)
			if not mdata.is_empty():
				base_pp = int(mdata.get("pp", base_pp))
		var pp: int = mini(5, base_pp)
		moves.append({
			"move_id": mid,
			"pp": pp,
			"max_pp": pp,
			"disabled": false,
			"disabled_hidden": false,
			"disabled_source": "",
			"used": false,
			"virtual": true,
		})
	var t_boosts: Dictionary = target_pkmn.get("boosts")
	for bk in boosts.keys():
		boosts[bk] = int(t_boosts.get(bk, 0))
	if b_gen >= 6:
		for cv in CRIT_VOLATILES:
			remove_volatile(cv)
		for cv in CRIT_VOLATILES:
			if t_vols.has(cv):
				add_volatile(cv)
	if b_gen > 2:
		set_ability(int(target_pkmn.get("ability_id")), self, null, true, true)
	if b != null:
		# sim/pokemon.ts:1383 (kind "transformed" per R11)
		var tr_ev: Dictionary = {"pokemon_id": pokemon_id, "form": effective_form}
		if target_pkmn.get("side") != null:
			tr_ev["target_side"] = int((target_pkmn.get("side") as Object).get("id"))
		var trf: String = str(b.call("format_effect_id", effect if effect != null else b.get("current_effect")))
		if trf != "": tr_ev["from"] = trf
		b.call("emit_event", "transformed", tr_ev, self)
	return true


func copy_volatile_from(source_pkmn: Object, switch_cause: Variant = null) -> void:
	# sim/pokemon.ts:1252-1274 (Gen 9 #880 branch gated on "copy_164")
	clear_volatile()
	if source_pkmn == null:
		return
	var cause_str: String = str(switch_cause) if switch_cause is String else ""
	if cause_str != "copy_164":
		boosts = (source_pkmn.get("boosts") as Dictionary).duplicate()
	var b := _get_battle()
	var ec: Object = b.get("event_core") if b != null else null
	var src_vols: Dictionary = source_pkmn.get("volatiles")
	for vk in src_vols.keys():
		var cond_id: String = str(vk)
		if cause_str == "copy_164" and cond_id != "cond_164":
			continue
		var eff: Dictionary = ec.get_effect(cond_id) if ec != null else {}
		if bool(eff.get("no_copy", false)):
			continue
		var old_st: Variant = src_vols[vk]
		var new_st: Dictionary = (old_st as Dictionary).duplicate(false) if old_st is Dictionary else {"id": cond_id}
		new_st["target_kind"] = "pokemon"
		new_st["target_ref"] = weakref(self)
		volatiles[cond_id] = new_st
		if new_st.get("linked_pokemon", null) is Array:
			var lp_arr: Array = (new_st["linked_pokemon"] as Array).duplicate()
			new_st["linked_pokemon"] = lp_arr
			var ls: String = str(new_st.get("linked_status", ""))
			if old_st is Dictionary:
				(old_st as Dictionary).erase("linked_pokemon")
				(old_st as Dictionary).erase("linked_status")
			for entry in lp_arr:
				var lp_obj: Object = (entry as WeakRef).get_ref() as Object if entry is WeakRef else (entry as Object if entry is Object else null)
				if lp_obj == null or ls == "":
					continue
				var lp_vols: Dictionary = lp_obj.get("volatiles")
				if not lp_vols.has(ls) or not (lp_vols[ls] is Dictionary):
					continue
				var partner_links: Array = (lp_vols[ls] as Dictionary).get("linked_pokemon", [])
				for idx in range(partner_links.size()):
					var r: Variant = partner_links[idx]
					var ro: Object = (r as WeakRef).get_ref() as Object if r is WeakRef else (r as Object if r is Object else null)
					if ro == source_pkmn:
						partner_links[idx] = weakref(self)
						break
	source_pkmn.call("clear_volatile")
	if b != null and ec != null:
		for vk in volatiles.keys().duplicate():
			var cond_id: String = str(vk)
			if volatiles.has(cond_id):
				ec.single_event(b, "Copy", ec.get_effect(cond_id), volatiles[cond_id], self)


func clear_volatile(include_switch_flags: bool = true) -> void:
	# sim/pokemon.ts:1514-1566 (status stays)
	clear_boosts()
	moves = base_moves.duplicate(false)
	transformed = false
	ability_id = base_ability_id
	hp_type = base_hp_type
	hp_power = base_hp_power
	var link_pairs: Array = []
	for vk in volatiles.keys():
		var vst: Variant = volatiles[vk]
		if vst is Dictionary:
			var ls: String = str((vst as Dictionary).get("linked_status", ""))
			var lp: Variant = (vst as Dictionary).get("linked_pokemon", null)
			if ls != "" and lp is Array and not (lp as Array).is_empty():
				link_pairs.append([ls, (lp as Array).duplicate()])
	volatiles = {}
	for pair in link_pairs:
		remove_linked_volatiles(str(pair[0]), pair[1] as Array)
	if include_switch_flags:
		switch_flag = false
		force_switch_flag = false
	last_move = {}
	last_move_used = {}
	move_this_turn = 0
	move_last_turn_result = null
	move_this_turn_result = null
	last_damage = 0
	attacked_by.clear()
	hurt_this_turn = 0
	newly_switched = true
	being_called_back = false
	ability_state.erase("started")
	item_state.erase("started")
	# sim/pokemon.ts:1565 -> setSpecies(this.baseSpecies) restores species, types, weight, stored_stats, speed.
	if not base_types.is_empty() or base_species_dex > 0:
		set_species({
			"dex": base_species_dex,
			"effective_form": base_effective_form,
			"pokemon_id": base_pokemon_id,
			"base_stats": orig_base_stats,
			"types": base_types,
			"weight_hg": base_weight_hg,
		})
	else:
		added_type = ""
		weight_hg = base_weight_hg
		stored_stats = base_stored_stats.duplicate()
		speed = int(stored_stats.get("spe", 0))


func faint(source: Variant = null, effect: Variant = null) -> int:
	# sim/pokemon.ts:1587-1599: sets hp to 0 and queues faint.
	if fainted or faint_queued: return 0
	var d: int = hp
	hp = 0
	damage_taken_without_fainting = 0
	recoil_damage_taken = 0
	switch_flag = false
	faint_queued = true
	var b := _get_battle()
	if b != null: (b.get("faint_queue") as Array).append({"target": self, "source": source, "effect": effect})
	return d


func damage(d: Variant, source: Variant = null, effect: Variant = null) -> int:
	# sim/pokemon.ts:1601-1612
	var amt: float = float(d)
	if hp <= 0 or is_nan(amt) or amt <= 0.0: return 0
	if amt < 1.0: amt = 1.0
	var dmg: int = int(amt)
	hp -= dmg
	if hp <= 0:
		dmg += hp
		faint(source, effect)
	else:
		damage_taken_without_fainting += dmg
	return dmg


func apply_damage(amount: int) -> int:
	return damage(amount)


func heal(d: Variant, _source: Variant = null, _effect: Variant = null) -> Variant:
	# sim/pokemon.ts:1646-1658
	var amt_f: float = float(d)
	if hp <= 0 or is_nan(amt_f) or int(amt_f) <= 0 or hp >= max_hp: return false
	var heal_amt: int = int(amt_f)
	# Cemetery side rule (Plan §5.2, Decision 94): non-Ghost in-battle HP gain is 0.75x (min 1).
	var b := _get_battle()
	if b != null and bool(b.call("has_place_side_rule", "non_ghost_heal_0_75x")) and not has_type("ghost"):
		heal_amt = maxi(1, (heal_amt * 3) / 4)
	var amt: int = mini(heal_amt, max_hp - hp)
	hp += amt
	return amt


func sethp(d: Variant) -> int:
	# sim/pokemon.ts:1661-1673
	if hp <= 0:
		return 0
	var amt_f: float = float(d)
	if is_nan(amt_f):
		return 0
	var target_hp: int = maxi(1, int(amt_f))
	var delta: int = target_hp - hp
	hp += delta
	if hp > max_hp:
		delta -= hp - max_hp
		hp = max_hp
	return delta


func team_snapshot() -> Dictionary:
	return {
		"dex": species_dex,
		"pokemon_id": pokemon_id,
		"hp": hp,
		"max_hp": max_hp,
		"status": status,
		"fainted": fainted,
	}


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
			if (vst as Dictionary).has("counter"):
				entry["counter"] = int((vst as Dictionary)["counter"])
			if (vst as Dictionary).has("hp"):
				entry["hp"] = int((vst as Dictionary)["hp"])
			if (vst as Dictionary).has("layers"):
				entry["layers"] = int((vst as Dictionary)["layers"])
		vol_list.append(entry)
	var move_ids: Array[int] = []
	var moves_pp: Array[int] = []
	for m in moves:
		move_ids.append(int(m.get("move_id", 0)))
		moves_pp.append(int(m.get("pp", 0)))
	return {
		"dex": species_dex,
		"pokemon_id": pokemon_id,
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
		"moves": move_ids,
		"moves_pp": moves_pp,
		"stats": {
			"atk": int(stored_stats.get("atk", 1)),
			"def": int(stored_stats.get("def", 1)),
			"spa": int(stored_stats.get("spa", 1)),
			"spd": int(stored_stats.get("spd", 1)),
			"spe": int(stored_stats.get("spe", 1)),
		},
		"fainted": fainted,
	}


func clone_snapshot(new_side: Object) -> RefCounted:
	# Deep scalar/collection clone for read-only AI scoring; WeakRefs are remapped by BattleState.clone_readonly_snapshot.
	var scr: GDScript = load("res://battle/state/battler_state.gd") as GDScript
	var c: RefCounted = scr.new()
	c.side = new_side
	for k in [
		"slot", "orig_slot", "uid", "from_saved", "fainted_in_battle", "species_dex", "base_species_dex", "effective_form", "base_effective_form",
		"pokemon_id", "base_pokemon_id", "level", "alpha_mult", "max_hp", "hp", "set_base_atk", "nature", "speed",
		"added_type", "status", "ability_id", "base_ability_id", "item_id", "last_item_id", "initial_item_id",
		"used_item_this_turn", "ate_berry", "item_knocked_off", "weight_hg", "base_weight_hg", "gender",
		"happiness", "hp_type", "base_hp_type", "hp_power", "base_hp_power", "is_active", "is_started",
		"fainted", "faint_queued", "switch_flag", "force_switch_flag", "skip_before_switch_out_event_flag",
		"newly_switched", "previously_switched_in", "active_turns", "move_this_turn", "move_this_turn_result",
		"move_last_turn_result", "last_move_target_loc", "last_damage", "hurt_this_turn", "active_move_actions",
		"being_called_back", "trapped", "maybe_trapped", "maybe_disabled", "transformed",
		"stats_raised_this_turn", "stats_lowered_this_turn", "times_attacked", "crits_landed_this_battle",
		"damage_taken_without_fainting", "recoil_damage_taken", "stamina", "participated_in_battle",
		"forme_regression", "can_mega_evo_pid", "_init_ability_id",
		"fog_swollen", "swollen_aura_applied", "swollen_veil_active", "swollen_veil_se_hits", "swollen_extra_action_used_turn",
	]:
		c.set(k, get(k))
	c.swollen_aura_stats = swollen_aura_stats.duplicate()
	c.base_stats = base_stats.duplicate()
	c.orig_base_stats = orig_base_stats.duplicate()
	c.ivs = ivs.duplicate()
	c.evs = evs.duplicate()
	c.stored_stats = stored_stats.duplicate()
	c.base_stored_stats = base_stored_stats.duplicate()
	c.boosts = boosts.duplicate()
	c.types = types.duplicate()
	c.base_types = base_types.duplicate()
	c.pp_ups = pp_ups.duplicate()
	c.base_moves.clear()
	for bm in base_moves:
		c.base_moves.append((bm as Dictionary).duplicate(true))
	if not transformed:
		c.moves = c.base_moves.duplicate(false)
	else:
		c.moves.clear()
		for mv in moves:
			c.moves.append((mv as Dictionary).duplicate(true))
	c.last_move = last_move.duplicate(true)
	c.last_move_used = last_move_used.duplicate(true)
	c.used_move_counts = used_move_counts.duplicate()
	c._init_species_data = _init_species_data.duplicate(true)
	c.move_hit_data = {}
	return c
