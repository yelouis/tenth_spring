class_name Growth
extends RefCounted
## game/creatures/growth.gd — Gen 8 Scaled EXP, 6 Growth Curves & EVs (Item 118, §4.4; Decisions 32, 83, 84)

const StatsRef := preload("res://creatures/stats.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const RulesRef := preload("res://battle/rules.gd")
const MovesServiceRef := preload("res://creatures/moves_service.gd")

const GROWTH_SLOW: int = 1
const GROWTH_MEDIUM_FAST: int = 2
const GROWTH_FAST: int = 3
const GROWTH_MEDIUM_SLOW: int = 4
const GROWTH_ERRATIC: int = 5
const GROWTH_FLUCTUATING: int = 6

const ITEM_EXP_BOOST: int = 208
const ITEM_EV_DOUBLE: int = 192
const POWER_ITEM_EV_BONUS: int = 8
const POWER_ITEM_STAT_INDEX: Dictionary = {271: 0, 266: 1, 267: 2, 268: 3, 269: 4, 270: 5}

static func poke_round(value: int, mod4096: int) -> int:
	return ((value * mod4096) + 2047) / 4096

static func exp_for_level(growth_rate_id: int, level: int) -> int:
	var n := StatsRef.clamp_int(level, 1, 100)
	if n <= 1:
		return 0
	var n3 := n * n * n
	match growth_rate_id:
		GROWTH_SLOW: return (5 * n3) / 4
		GROWTH_MEDIUM_FAST: return n3
		GROWTH_FAST: return (4 * n3) / 5
		GROWTH_MEDIUM_SLOW: return (6 * n3) / 5 - 15 * n * n + 100 * n - 140
		GROWTH_ERRATIC:
			if n < 50: return (n3 * (100 - n)) / 50
			if n < 68: return (n3 * (150 - n)) / 100
			if n < 98: return (n3 * ((1911 - 10 * n) / 3)) / 500
			return (n3 * (160 - n)) / 100
		GROWTH_FLUCTUATING:
			if n < 15: return (n3 * (((n + 1) / 3) + 24)) / 50
			if n < 36: return (n3 * (n + 14)) / 50
			return (n3 * ((n / 2) + 32)) / 50
		_: return n3

static func level_for_exp(growth_rate_id: int, total_exp: int) -> int:
	if total_exp <= 0:
		return 1
	var lo := 1
	var hi := 100
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if exp_for_level(growth_rate_id, mid) <= total_exp:
			lo = mid
		else:
			hi = mid - 1
	return lo

static func calc_exp_gain(defeated_base_exp: int, defeated_level: int, recipient_level: int, participated: bool, held_item_id: int = 0, is_fainted: bool = false) -> int:
	if is_fainted or defeated_base_exp <= 0 or defeated_level <= 0:
		return 0
	# Gen 7-8 scaled formula: a = 1 (no trainer 1.5x), always-on party EXP sharing (100%/50%).
	var base_int := (defeated_base_exp * defeated_level) / (5 if participated else 10)
	var ratio := float(2 * defeated_level + 10) / float(defeated_level + recipient_level + 10)
	var gained := int(floor(float(base_int) * pow(ratio, 2.5))) + 1
	if held_item_id == ITEM_EXP_BOOST:
		gained = poke_round(gained, 6144)
	return maxi(1, gained)

static func apply_ev_yield(evs: Array, defeated_ev_yield: Dictionary, held_item_id: int = 0, is_fainted: bool = false) -> Array[int]:
	var out: Array[int] = [0, 0, 0, 0, 0, 0]
	for i in range(6):
		out[i] = int(evs[i]) if i < evs.size() else 0
	if is_fainted:
		return out
	var cap_stat := RulesRef.get_int("B_EV_CAP_PER_STAT", 252)
	var cap_total := RulesRef.get_int("B_EV_CAP_TOTAL", 510)
	var total := 0
	for i in range(6):
		out[i] = StatsRef.clamp_int(out[i], 0, cap_stat)
		total += out[i]
	if total >= cap_total:
		return out
	var gains: Array[int] = [0, 0, 0, 0, 0, 0]
	for i in range(6):
		gains[i] = maxi(0, int(defeated_ev_yield.get(StatsRef.STAT_KEYS[i], 0)))
	if POWER_ITEM_STAT_INDEX.has(held_item_id):
		gains[int(POWER_ITEM_STAT_INDEX[held_item_id])] += POWER_ITEM_EV_BONUS
	if held_item_id == ITEM_EV_DOUBLE:
		for i in range(6):
			gains[i] *= 2
	for i in range(6):
		if gains[i] > 0 and total < cap_total:
			var add_v := mini(gains[i], mini(cap_stat - out[i], cap_total - total))
			out[i] += add_v
			total += add_v
	return out

static func apply_exp_and_level_up(pokemon: RefCounted, exp_gained: int, opts: Dictionary = {}) -> Dictionary:
	var cdir: String = str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var sp: Dictionary = opts.get("species_data", {})
	if sp.is_empty():
		sp = AssetDBRef.species(int(pokemon.dex), str(pokemon.effective_form()), cdir)
	var gr_id := int(sp.get("growth_rate_id", GROWTH_MEDIUM_FAST))
	var old_lv := int(pokemon.level)
	var old_exp := int(pokemon.exp)
	if pokemon.stats.is_empty(): pokemon.recalc_stats(sp, cdir)
	var old_stats: Dictionary = pokemon.stats.duplicate(true)
	var old_max_hp := int(pokemon.get_max_hp(sp, cdir))
	var new_exp := mini(exp_for_level(gr_id, 100), maxi(0, old_exp + maxi(0, exp_gained)))
	var actual_gain := new_exp - old_exp
	pokemon.exp = new_exp
	var new_lv := maxi(old_lv, level_for_exp(gr_id, new_exp))
	pokemon.level = new_lv
	var new_stats: Dictionary = pokemon.recalc_stats(sp, cdir)
	var stat_deltas: Dictionary = {}
	for sk in ["hp", "atk", "def", "spa", "spd", "spe"]:
		stat_deltas[sk] = int(new_stats.get(sk, 0)) - int(old_stats.get(sk, 0))
	if new_lv > old_lv and int(pokemon.current_hp) > 0:
		var nmh := int(new_stats.get("hp", old_max_hp))
		pokemon.current_hp = mini(nmh, int(pokemon.current_hp) + maxi(0, nmh - old_max_hp))
	var move_res := {"learned_moves": [] as Array[int], "pending_moves": [] as Array[int]}
	if new_lv > old_lv:
		var mids: Array[int] = []
		for e in MovesServiceRef.get_effective_learnset(int(pokemon.dex), str(pokemon.effective_form()), cdir, opts.get("learnset", [])):
			if e is Dictionary and int((e as Dictionary).get("level", 0)) > old_lv and int((e as Dictionary).get("level", 0)) <= new_lv:
				mids.append(int((e as Dictionary).get("move_id", 0)))
		move_res = MovesServiceRef.learn_from_entries(pokemon, mids, opts.get("move_lookup", Callable()), cdir)
	return {
		"old_level": old_lv, "new_level": new_lv, "levels_gained": new_lv - old_lv,
		"old_exp": old_exp, "new_exp": new_exp, "growth_rate_id": gr_id,
		"old_stats": old_stats, "new_stats": new_stats.duplicate(true), "stat_deltas": stat_deltas,
		"exp_gained": actual_gain, "learned_moves": move_res["learned_moves"], "pending_moves": move_res["pending_moves"],
	}

static func award_defeat_rewards(party: Array, participated_uids: Array, defeated_species_data: Dictionary, defeated_level: int, opts: Dictionary = {}) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var base_exp := int(defeated_species_data.get("base_exp", 0))
	var ev_yield: Dictionary = defeated_species_data.get("ev_yield", {})
	var per_sp: Dictionary = opts.get("party_species_by_dex", {})
	for m in party:
		if m == null:
			continue
		var fainted := int(m.current_hp) <= 0
		var part := participated_uids.has(str(m.uid))
		m.evs = apply_ev_yield(m.evs, ev_yield, int(m.held_item_id), fainted)
		var gained := calc_exp_gain(base_exp, defeated_level, int(m.level), part, int(m.held_item_id), fainted)
		var m_opts := opts.duplicate(false)
		if per_sp.has(int(m.dex)):
			m_opts["species_data"] = per_sp[int(m.dex)]
		var res := apply_exp_and_level_up(m, gained, m_opts)
		res["uid"] = str(m.uid)
		res["participated"] = part
		res["fainted"] = fainted
		results.append(res)
	return results
