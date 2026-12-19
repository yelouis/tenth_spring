class_name PokemonInstance
extends RefCounted
## game/creatures/pokemon.gd — Persistent Creature Instance Model (Item 118, §3.1, §3.1a, §5.4)

const StatsRef := preload("res://creatures/stats.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const RulesRef := preload("res://battle/rules.gd")
const GrowthRef := preload("res://creatures/growth.gd")
const MovesServiceRef := preload("res://creatures/moves_service.gd")
const OverworldAbilitiesRef := preload("res://encounters/overworld_abilities.gd")

const FEMALE_BATTLE_FORM_DEXES: Array[int] = [678, 876, 902]
const SCALAR_INT_FIELDS: Array[String] = [
	"dex", "level", "exp", "original_nature", "mint_nature", "ability_id", "ability_slot",
	"gender", "personality_bit", "current_hp", "status", "sleep_turns", "stamina",
	"friendship", "held_item_id", "recoil_damage_taken", "ball_item_id",
	"box_index", "box_slot", "caught_cell_x", "caught_cell_y", "caught_game_day",
]
const SCALAR_STR_FIELDS: Array[String] = ["uid", "nickname", "used_move_counts_json", "location", "caught_area_id", "caught_category"]

var uid: String = ""
var dex: int = 1
var nickname: String = ""
var level: int = 1
var exp: int = 0
var ivs: Array[int] = [0, 0, 0, 0, 0, 0]
var evs: Array[int] = [0, 0, 0, 0, 0, 0]
var original_nature: int = 0
var mint_nature: int = -1
var ability_id: int = 0
var ability_slot: int = 0
var gender: int = 0 # 0=none, 1=male, 2=female
var is_shiny: bool = false
var personality_bit: int = 0 # 0 | 1, fixed on creation for species #265
var moves: Array[Dictionary] = []
var current_hp: int = 1
var status: int = StatsRef.STATUS_NONE
var sleep_turns: int = 0
var stamina: int = 100
var friendship: int = 70
var held_item_id: int = 0
var recoil_damage_taken: int = 0
var used_move_counts_json: String = "{}"
var ball_item_id: int = 4
var location: String = "party" # "party" | "pc_box"
var box_index: int = -1
var box_slot: int = -1
var caught_area_id: String = ""
var caught_cell_x: int = 0
var caught_cell_y: int = 0
var caught_category: String = ""
var caught_game_day: int = 0
var stats: Dictionary = {"hp": 1, "atk": 1, "def": 1, "spa": 1, "spd": 1, "spe": 1}

func effective_nature() -> int:
	return mint_nature if (mint_nature >= 0 and mint_nature <= 24) else StatsRef.clamp_int(original_nature, 0, 24)

func effective_form() -> String:
	return "female" if (dex in FEMALE_BATTLE_FORM_DEXES and gender == 2) else ""

func get_display_name(cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> String:
	return nickname if not nickname.strip_edges().is_empty() else AssetDBRef.display_name("species", dex, cache_dir)

func recalc_stats(species_data: Dictionary = {}, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	var sp := species_data if not species_data.is_empty() else AssetDBRef.species(dex, effective_form(), cache_dir)
	var bs: Dictionary = sp.get("base_stats", {"hp": 50, "atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 50})
	stats = StatsRef.calc_all_stats(bs, ivs, evs, level, effective_nature(), dex)
	current_hp = StatsRef.clamp_int(current_hp, 0, maxi(1, int(stats.get("hp", 1))))
	return stats

func get_max_hp(species_data: Dictionary = {}, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> int:
	if not species_data.is_empty():
		var bs: Dictionary = species_data.get("base_stats", {})
		if not bs.is_empty():
			return StatsRef.calc_hp(int(bs.get("hp", 50)), int(ivs[0]), int(evs[0]), level, dex)
	if int(stats.get("hp", 0)) > 0:
		return int(stats["hp"])
	recalc_stats(species_data, cache_dir)
	return maxi(1, int(stats.get("hp", 1)))

func get_used_move_counts() -> Dictionary:
	var p: Variant = JSON.parse_string(used_move_counts_json)
	var out := {}
	if p is Dictionary:
		for k in (p as Dictionary).keys():
			var mid := int(k)
			var cnt := int((p as Dictionary)[k])
			if mid > 0 and cnt > 0:
				out[mid] = cnt
	return out

func get_used_move_count(move_id: int) -> int:
	return int(get_used_move_counts().get(move_id, 0))

func increment_used_move_count(move_id: int, delta: int = 1) -> int:
	var p: Variant = JSON.parse_string(used_move_counts_json)
	var counts: Dictionary = p if p is Dictionary else {}
	var nv := maxi(0, int(counts.get(str(move_id), 0)) + delta)
	counts[str(move_id)] = nv
	used_move_counts_json = JSON.stringify(counts)
	return nv

func reset_recoil_on_faint() -> void:
	recoil_damage_taken = 0

static func generate_wild(p_dex: int, p_level: int, rng: RandomNumberGenerator = null, opts: Dictionary = {}) -> PokemonInstance:
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var cdir: String = str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var inst := PokemonInstance.new()
	inst.dex = StatsRef.clamp_int(p_dex, 1, 905)
	inst.level = StatsRef.clamp_int(p_level, 1, 100)
	inst.uid = str(opts.get("uid", "pkmn_%d_%d" % [inst.dex, r.randi()]))
	inst.nickname = str(opts.get("nickname", ""))
	var base_sp: Dictionary = opts.get("species_data", {})
	if base_sp.is_empty():
		base_sp = AssetDBRef.species(inst.dex, "", cdir)
	inst.ivs = [r.randi_range(0, 31), r.randi_range(0, 31), r.randi_range(0, 31), r.randi_range(0, 31), r.randi_range(0, 31), r.randi_range(0, 31)]
	var guar_31 := StatsRef.clamp_int(int(opts.get("guaranteed_31_ivs", 0)), 0, 6)
	if guar_31 > 0:
		var idx_pool: Array[int] = [0, 1, 2, 3, 4, 5]
		for gi in range(guar_31):
			var pick_pos := r.randi_range(gi, idx_pool.size() - 1)
			var stat_idx := idx_pool[pick_pos]
			idx_pool[pick_pos] = idx_pool[gi]
			idx_pool[gi] = stat_idx
			inst.ivs[stat_idx] = 31
	inst.original_nature = int(opts["nature"]) if opts.has("nature") else r.randi_range(0, 24)
	if opts.has("gender"):
		inst.gender = StatsRef.clamp_int(int(opts["gender"]), 0, 2)
	else:
		var gr := int(base_sp.get("gender_rate", 4))
		inst.gender = 0 if gr < 0 else (1 if gr == 0 else (2 if gr >= 8 else (2 if r.randi_range(0, 7) < gr else 1)))
	var shiny_denom := maxi(1, RulesRef.get_int("B_SHINY_DENOM", 4096))
	if opts.has("is_shiny"):
		inst.is_shiny = bool(opts["is_shiny"])
	else:
		inst.is_shiny = (r.randi_range(0, shiny_denom - 1) == 0)
		var extra_shiny := maxi(0, int(opts.get("shiny_rerolls", 0)))
		if extra_shiny > 0 and not inst.is_shiny:
			for _sr in range(extra_shiny):
				if r.randi_range(0, shiny_denom - 1) == 0:
					inst.is_shiny = true
					break
	inst.personality_bit = (int(opts["personality_bit"]) & 1) if opts.has("personality_bit") else r.randi_range(0, 1)
	var sp: Dictionary = opts.get("species_data", {})
	if sp.is_empty():
		sp = AssetDBRef.species(inst.dex, inst.effective_form(), cdir)
	var std_abs: Array = sp.get("abilities", [])
	inst.ability_slot = StatsRef.clamp_int(int(opts["ability_slot"]), 0, 2) if opts.has("ability_slot") else (r.randi_range(0, std_abs.size() - 1) if std_abs.size() >= 2 else 0)
	if inst.ability_slot == 2 and int(sp.get("hidden_ability_id", 0)) > 0:
		inst.ability_id = int(sp["hidden_ability_id"])
	elif inst.ability_slot >= 0 and inst.ability_slot < std_abs.size():
		inst.ability_id = int(std_abs[inst.ability_slot])
	elif not std_abs.is_empty():
		inst.ability_slot = 0
		inst.ability_id = int(std_abs[0])
	inst.exp = GrowthRef.exp_for_level(int(sp.get("growth_rate_id", GrowthRef.GROWTH_MEDIUM_FAST)), inst.level)
	inst.friendship = StatsRef.clamp_int(int(sp.get("base_happiness", 70)), 0, 255)
	for k in ["stamina", "held_item_id", "ball_item_id", "caught_cell_x", "caught_cell_y", "caught_game_day"]:
		if opts.has(k): inst.set(k, int(opts[k]))
	if not opts.has("held_item_id"):
		var held_tbl: Variant = opts.get("wild_held_item_table", sp.get("wild_held_items", {}))
		if held_tbl is Dictionary and not (held_tbl as Dictionary).is_empty():
			inst.held_item_id = OverworldAbilitiesRef.roll_wild_held_item(
				held_tbl as Dictionary,
				bool(opts.get("wild_held_item_boost", false)),
				r
			)
	for k in ["caught_area_id", "caught_category"]:
		if opts.has(k): inst.set(k, str(opts[k]))
	inst.evs = [0, 0, 0, 0, 0, 0]
	if opts.has("evs") and opts["evs"] is Array:
		var raw_evs: Array = opts["evs"] as Array
		var ev_cap: int = maxi(0, RulesRef.get_int("B_EV_CAP_PER_STAT", 252))
		var ev_budget: int = maxi(0, RulesRef.get_int("B_EV_CAP_TOTAL", 510))
		var norm_evs: Array[int] = [0, 0, 0, 0, 0, 0]
		for ei in range(mini(6, raw_evs.size())):
			var ev_v: int = StatsRef.clamp_int(int(raw_evs[ei]), 0, mini(ev_cap, ev_budget))
			norm_evs[ei] = ev_v
			ev_budget -= ev_v
		inst.evs = norm_evs
	var ml: Callable = opts.get("move_lookup", Callable())
	if opts.has("moves") and opts["moves"] is Array and not (opts["moves"] as Array).is_empty():
		for mv_v in (opts["moves"] as Array):
			if inst.moves.size() >= 4:
				break
			var mid: int = int(mv_v)
			if mid > 0:
				var pp := MovesServiceRef.lookup_move_pp(mid, ml, cdir)
				inst.moves.append({"move_id": mid, "pp": pp, "pp_max": pp})
	else:
		var elig: Array[int] = []
		for e in MovesServiceRef.get_effective_learnset(inst.dex, inst.effective_form(), cdir, opts.get("learnset", [])):
			if e is Dictionary and int((e as Dictionary).get("level", 0)) <= inst.level:
				var mid := int((e as Dictionary).get("move_id", 0))
				if mid > 0:
					var prev := elig.find(mid)
					if prev >= 0: elig.remove_at(prev)
					elig.append(mid)
		for i in range(maxi(0, elig.size() - 4), elig.size()):
			var pp := MovesServiceRef.lookup_move_pp(elig[i], ml, cdir)
			inst.moves.append({"move_id": elig[i], "pp": pp, "pp_max": pp})
	inst.recalc_stats(sp, cdir)
	inst.current_hp = int(inst.stats.get("hp", 1))
	return inst

func to_battle_spec(move_lookup: Callable = Callable(), cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	var spec_moves: Array[Dictionary] = []
	for m in moves:
		if not (m is Dictionary): continue
		var mid := int((m as Dictionary).get("move_id", 0))
		if mid <= 0: continue
		var pp_max := maxi(1, int((m as Dictionary).get("pp_max", 10)))
		var ups := StatsRef.clamp_int(int((m as Dictionary).get("pp_ups", 0)), 0, 3)
		var mdata: Dictionary = move_lookup.call(mid) if move_lookup.is_valid() else AssetDBRef.move(mid, cache_dir)
		if not mdata.is_empty() and int(mdata.get("pp", 0)) > 0:
			var bpp := int(mdata["pp"])
			pp_max = mini(pp_max, bpp if ups == 0 else ((bpp * (5 + ups)) / 5))
		var ms := {"move_id": mid, "pp": StatsRef.clamp_int(int((m as Dictionary).get("pp", pp_max)), 0, pp_max), "pp_max": pp_max}
		if ups > 0: ms["pp_ups"] = ups
		spec_moves.append(ms)
	return {
		"from_saved": true,
		"uid": uid, "dex": dex, "form": effective_form(), "level": level, "nature": effective_nature(),
		"ivs": ivs.duplicate(), "evs": evs.duplicate(), "ability_id": ability_id, "ability_slot": ability_slot,
		"gender": gender, "happiness": friendship, "item_id": held_item_id,
		"start_hp": maxi(0, current_hp), "fainted": current_hp <= 0,
		"status": status, "sleep_turns": sleep_turns, "stamina": stamina, "moves": spec_moves,
		"recoil_damage_taken": recoil_damage_taken, "used_move_counts": get_used_move_counts(),
	}

static func _parse_moves_array(raw_moves: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (raw_moves is Array):
		return out
	for m in (raw_moves as Array):
		if m is Dictionary:
			var md: Dictionary = m
			var entry: Dictionary = {
				"move_id": int(md.get("move_id", 0)),
				"pp": maxi(0, int(md.get("pp", 0))),
				"pp_max": maxi(1, int(md.get("pp_max", 10))),
			}
			var ups: int = StatsRef.clamp_int(int(md.get("pp_ups", 0)), 0, 3)
			if ups > 0:
				entry["pp_ups"] = ups
			out.append(entry)
	return out

func to_dict() -> Dictionary:
	var out := {"ivs": ivs.duplicate(), "evs": evs.duplicate(), "is_shiny": is_shiny, "moves": moves.duplicate(true)}
	for k in SCALAR_INT_FIELDS: out[k] = int(get(k))
	for k in SCALAR_STR_FIELDS: out[k] = str(get(k))
	return out

static func from_dict(d: Dictionary) -> PokemonInstance:
	var inst := PokemonInstance.new()
	for k in SCALAR_INT_FIELDS:
		if d.has(k): inst.set(k, int(d[k]))
	for k in SCALAR_STR_FIELDS:
		if d.has(k): inst.set(k, str(d[k]))
	inst.personality_bit = inst.personality_bit & 1
	inst.is_shiny = bool(d.get("is_shiny", false))
	var r_ivs: Array = d.get("ivs", [0, 0, 0, 0, 0, 0])
	var r_evs: Array = d.get("evs", [0, 0, 0, 0, 0, 0])
	inst.ivs = [
		int(r_ivs[0]) if r_ivs.size() > 0 else 0, int(r_ivs[1]) if r_ivs.size() > 1 else 0,
		int(r_ivs[2]) if r_ivs.size() > 2 else 0, int(r_ivs[3]) if r_ivs.size() > 3 else 0,
		int(r_ivs[4]) if r_ivs.size() > 4 else 0, int(r_ivs[5]) if r_ivs.size() > 5 else 0,
	]
	inst.evs = [
		int(r_evs[0]) if r_evs.size() > 0 else 0, int(r_evs[1]) if r_evs.size() > 1 else 0,
		int(r_evs[2]) if r_evs.size() > 2 else 0, int(r_evs[3]) if r_evs.size() > 3 else 0,
		int(r_evs[4]) if r_evs.size() > 4 else 0, int(r_evs[5]) if r_evs.size() > 5 else 0,
	]
	inst.moves = _parse_moves_array(d.get("moves", []))
	return inst

func to_db_row() -> Dictionary:
	var loc: String = "pc_box" if location == "pc_box" else "party"
	var clean_moves: Array[Dictionary] = _parse_moves_array(moves)
	return {
		"uid": uid,
		"dex": StatsRef.clamp_int(dex, 1, 905),
		"nickname": nickname,
		"level": StatsRef.clamp_int(level, 1, 100),
		"exp": maxi(0, exp),
		"iv_hp": StatsRef.clamp_int(int(ivs[0]) if ivs.size() > 0 else 0, 0, 31),
		"iv_atk": StatsRef.clamp_int(int(ivs[1]) if ivs.size() > 1 else 0, 0, 31),
		"iv_def": StatsRef.clamp_int(int(ivs[2]) if ivs.size() > 2 else 0, 0, 31),
		"iv_spa": StatsRef.clamp_int(int(ivs[3]) if ivs.size() > 3 else 0, 0, 31),
		"iv_spd": StatsRef.clamp_int(int(ivs[4]) if ivs.size() > 4 else 0, 0, 31),
		"iv_spe": StatsRef.clamp_int(int(ivs[5]) if ivs.size() > 5 else 0, 0, 31),
		"ev_hp": StatsRef.clamp_int(int(evs[0]) if evs.size() > 0 else 0, 0, 252),
		"ev_atk": StatsRef.clamp_int(int(evs[1]) if evs.size() > 1 else 0, 0, 252),
		"ev_def": StatsRef.clamp_int(int(evs[2]) if evs.size() > 2 else 0, 0, 252),
		"ev_spa": StatsRef.clamp_int(int(evs[3]) if evs.size() > 3 else 0, 0, 252),
		"ev_spd": StatsRef.clamp_int(int(evs[4]) if evs.size() > 4 else 0, 0, 252),
		"ev_spe": StatsRef.clamp_int(int(evs[5]) if evs.size() > 5 else 0, 0, 252),
		"original_nature": StatsRef.clamp_int(original_nature, 0, 24),
		"mint_nature": StatsRef.clamp_int(mint_nature, -1, 24),
		"ability_id": maxi(0, ability_id),
		"ability_slot": StatsRef.clamp_int(ability_slot, 0, 2),
		"gender": StatsRef.clamp_int(gender, 0, 2),
		"is_shiny": 1 if is_shiny else 0,
		"personality_bit": personality_bit & 1,
		"moves_json": JSON.stringify(clean_moves),
		"current_hp": maxi(0, current_hp),
		"status": StatsRef.clamp_int(status, 0, 6),
		"sleep_turns": StatsRef.clamp_int(sleep_turns, 0, 4),
		"stamina": StatsRef.clamp_int(stamina, 0, 100),
		"friendship": StatsRef.clamp_int(friendship, 0, 255),
		"held_item_id": maxi(0, held_item_id),
		"recoil_damage_taken": maxi(0, recoil_damage_taken),
		"used_move_counts_json": used_move_counts_json if not used_move_counts_json.is_empty() else "{}",
		"ball_item_id": maxi(1, ball_item_id),
		"location": loc,
		"box_index": box_index if loc == "pc_box" else -1,
		"box_slot": box_slot if loc == "pc_box" else -1,
		"caught_area_id": caught_area_id,
		"caught_cell_x": caught_cell_x,
		"caught_cell_y": caught_cell_y,
		"caught_category": caught_category,
		"caught_game_day": maxi(0, caught_game_day),
	}

static func from_db_row(row: Dictionary) -> PokemonInstance:
	var inst := PokemonInstance.new()
	inst.uid = str(row.get("uid", ""))
	inst.dex = StatsRef.clamp_int(int(row.get("dex", 1)), 1, 905)
	inst.nickname = str(row.get("nickname", ""))
	inst.level = StatsRef.clamp_int(int(row.get("level", 1)), 1, 100)
	inst.exp = maxi(0, int(row.get("exp", 0)))
	inst.ivs = [
		StatsRef.clamp_int(int(row.get("iv_hp", 0)), 0, 31),
		StatsRef.clamp_int(int(row.get("iv_atk", 0)), 0, 31),
		StatsRef.clamp_int(int(row.get("iv_def", 0)), 0, 31),
		StatsRef.clamp_int(int(row.get("iv_spa", 0)), 0, 31),
		StatsRef.clamp_int(int(row.get("iv_spd", 0)), 0, 31),
		StatsRef.clamp_int(int(row.get("iv_spe", 0)), 0, 31),
	]
	inst.evs = [
		StatsRef.clamp_int(int(row.get("ev_hp", 0)), 0, 252),
		StatsRef.clamp_int(int(row.get("ev_atk", 0)), 0, 252),
		StatsRef.clamp_int(int(row.get("ev_def", 0)), 0, 252),
		StatsRef.clamp_int(int(row.get("ev_spa", 0)), 0, 252),
		StatsRef.clamp_int(int(row.get("ev_spd", 0)), 0, 252),
		StatsRef.clamp_int(int(row.get("ev_spe", 0)), 0, 252),
	]
	inst.original_nature = StatsRef.clamp_int(int(row.get("original_nature", 0)), 0, 24)
	inst.mint_nature = StatsRef.clamp_int(int(row.get("mint_nature", -1)), -1, 24)
	inst.ability_id = maxi(0, int(row.get("ability_id", 0)))
	inst.ability_slot = StatsRef.clamp_int(int(row.get("ability_slot", 0)), 0, 2)
	inst.gender = StatsRef.clamp_int(int(row.get("gender", 0)), 0, 2)
	inst.is_shiny = int(row.get("is_shiny", 0)) != 0
	inst.personality_bit = int(row.get("personality_bit", 0)) & 1
	var parsed_moves: Variant = JSON.parse_string(str(row.get("moves_json", "[]")))
	inst.moves = _parse_moves_array(parsed_moves)
	inst.current_hp = maxi(0, int(row.get("current_hp", 1)))
	inst.status = StatsRef.clamp_int(int(row.get("status", 0)), 0, 6)
	inst.sleep_turns = StatsRef.clamp_int(int(row.get("sleep_turns", 0)), 0, 4)
	inst.stamina = StatsRef.clamp_int(int(row.get("stamina", 100)), 0, 100)
	inst.friendship = StatsRef.clamp_int(int(row.get("friendship", 70)), 0, 255)
	inst.held_item_id = maxi(0, int(row.get("held_item_id", 0)))
	inst.recoil_damage_taken = maxi(0, int(row.get("recoil_damage_taken", 0)))
	inst.used_move_counts_json = str(row.get("used_move_counts_json", "{}"))
	inst.ball_item_id = maxi(1, int(row.get("ball_item_id", 4)))
	inst.location = str(row.get("location", "party"))
	inst.box_index = int(row.get("box_index", -1))
	inst.box_slot = int(row.get("box_slot", -1))
	inst.caught_area_id = str(row.get("caught_area_id", ""))
	inst.caught_cell_x = int(row.get("caught_cell_x", 0))
	inst.caught_cell_y = int(row.get("caught_cell_y", 0))
	inst.caught_category = str(row.get("caught_category", ""))
	inst.caught_game_day = maxi(0, int(row.get("caught_game_day", 0)))
	return inst
