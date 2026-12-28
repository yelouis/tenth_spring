class_name Builds
extends RefCounted

## game/battle/builds.gd — Competitive & Scaled Build Generator + Evolution Chain Resolver (Item 250)
## Contract: docs/design_long_game.md §4.3; Decision 142 trainer species & build scaling.
## All moves, items, abilities, and natures are referenced strictly by numeric ID.

const AssetDBRef := preload("res://rom/asset_db.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const StatsRef := preload("res://creatures/stats.gd")

const NO_CACHE_SENTINEL := "user://__builds_no_cache__"

const ROLE_PHYSICAL := "physical"
const ROLE_SPECIAL := "special"
const ROLE_BULKY := "bulky"

const ALL_TYPES: Array[String] = [
	"normal", "fire", "water", "electric", "grass", "ice",
	"fighting", "poison", "ground", "flying", "psychic", "bug",
	"rock", "ghost", "dragon", "dark", "steel", "fairy",
]

# Verified Gen 8 held-item IDs from game/config/battle_item_meta_gen8.json
const ITEM_MID_PHYSICAL := 243
const ITEM_MID_SPECIAL := 244
const ITEM_MID_BULKY := 135
const ITEM_COMP_OFFENSE_FAST := 247
const ITEM_COMP_OFFENSE_COVERAGE := 245
const ITEM_COMP_BULKY := 211
const ITEM_COMP_BULKY_POISON := 258
const ITEM_COMP_BULKY_NFE := 581

# Fixed per-role priority tables of support/setup/recovery move IDs (design_long_game.md §4.3)
const PHYSICAL_SUPPORT_MOVES: Array[int] = [349, 508, 14, 489, 339, 504, 97, 397, 182, 164, 269, 446]
const SPECIAL_SUPPORT_MOVES: Array[int] = [483, 417, 504, 347, 97, 397, 105, 355, 182, 164, 269, 261, 92]
const BULKY_SUPPORT_MOVES: Array[int] = [
	105, 355, 135, 303, 659, 234, 235, 236, 273, 446, 191, 390,
	147, 79, 261, 92, 86, 137, 73, 182, 115, 113, 694, 334, 133, 269, 432, 164,
]

# Fixed priority list of high-impact competitive ability IDs (standard or hidden)
const PREFERRED_ABILITY_IDS: Array[int] = [
	22, 26, 144, 151, 158, 136, 168, 2, 70, 45, 117, 18, 11, 10, 31, 157,
	114, 98, 156, 37, 74, 101, 89, 130, 120, 125, 153, 3, 132, 181, 184, 182,
	177, 178, 226, 227, 228, 229, 5, 135, 163, 104, 231, 62, 137, 240,
]

# Non-level-up evolution milestones (stone / trade / happiness / special)
const NON_LEVEL_EVO_STAGE_0_LV := 22
const NON_LEVEL_EVO_STAGE_1_LV := 36


static func classify_role(base_stats: Dictionary) -> String:
	var atk := int(base_stats.get("atk", 50))
	var spa := int(base_stats.get("spa", 50))
	var def_s := int(base_stats.get("def", 50))
	var spd_s := int(base_stats.get("spd", 50))
	var max_off := maxi(atk, spa)
	var max_def := maxi(def_s, spd_s)
	if max_off < 75 and max_def >= max_off + 20:
		return ROLE_BULKY
	if atk >= spa + 10:
		return ROLE_PHYSICAL
	if spa >= atk + 10:
		return ROLE_SPECIAL
	return ROLE_BULKY


static func evolve_dex_for_level(
	base_dex: int,
	target_level: int,
	seed_val: int = 0,
	cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR,
	evo_lookup: Callable = Callable()
) -> int:
	var cur_dex := clampi(base_dex, 1, AssetDBRef.MAX_SPECIES_DEX)
	var lv := clampi(target_level, 1, 100)
	var has_disk := not cache_dir.strip_edges().is_empty()
	var visited: Dictionary = {cur_dex: true}
	for stage in range(3):
		var raw_edges: Variant = evo_lookup.call(cur_dex) if evo_lookup.is_valid() else (AssetDBRef.evolutions(cur_dex, cache_dir) if has_disk else [])
		if not (raw_edges is Array) or (raw_edges as Array).is_empty():
			break
		var eligible: Array[int] = []
		for edge_v in (raw_edges as Array):
			if not (edge_v is Dictionary):
				continue
			var edge: Dictionary = edge_v as Dictionary
			var to_dex := int(edge.get("to_dex", 0))
			if to_dex < 1 or to_dex > AssetDBRef.MAX_SPECIES_DEX or visited.has(to_dex):
				continue
			var req_form := int(edge.get("required_pokemon_form_id", 0))
			var evo_form := int(edge.get("evolved_pokemon_form_id", 0))
			if req_form > AssetDBRef.MAX_SPECIES_DEX or evo_form > AssetDBRef.MAX_SPECIES_DEX:
				continue
			var min_lv := int(edge.get("minimum_level", 0))
			var req_lv := min_lv if min_lv > 0 else (NON_LEVEL_EVO_STAGE_0_LV if stage == 0 else NON_LEVEL_EVO_STAGE_1_LV)
			if lv >= req_lv and not eligible.has(to_dex):
				eligible.append(to_dex)
		if eligible.is_empty():
			break
		eligible.sort()
		var pick_idx := posmod(seed_val + cur_dex * 31, eligible.size())
		cur_dex = eligible[pick_idx]
		visited[cur_dex] = true
	return cur_dex


static func scale_profile_for_level(level: int, competitive: bool = false) -> Dictionary:
	var lv := clampi(level, 1, 100)
	if competitive:
		return {
			"iv": 31,
			"ev_ratio": 1.0,
			"use_role_nature": true,
			"item_tier": 2,
			"use_curated_moves": true,
			"include_tm": true,
			"allow_hidden_ability": true,
		}
	if lv < 15:
		return {
			"iv": clampi(15 + maxi(0, lv - 5) / 3, 15, 18),
			"ev_ratio": 0.0,
			"use_role_nature": false,
			"item_tier": 0,
			"use_curated_moves": false,
			"include_tm": false,
			"allow_hidden_ability": false,
		}
	if lv < 30:
		return {
			"iv": clampi(18 + ((lv - 15) * 5) / 14, 18, 23),
			"ev_ratio": clampf(float(lv - 14) / 38.0, 0.0, 0.40),
			"use_role_nature": lv >= 25,
			"item_tier": 0,
			"use_curated_moves": lv >= 25,
			"include_tm": lv >= 25,
			"allow_hidden_ability": false,
		}
	if lv < 50:
		return {
			"iv": clampi(24 + ((lv - 30) * 4) / 19, 24, 28),
			"ev_ratio": clampf(0.40 + float(lv - 30) / 50.0, 0.40, 0.80),
			"use_role_nature": true,
			"item_tier": 1,
			"use_curated_moves": true,
			"include_tm": true,
			"allow_hidden_ability": false,
		}
	if lv < 60:
		return {
			"iv": clampi(29 + (lv - 50) / 5, 29, 30),
			"ev_ratio": clampf(0.80 + float(lv - 50) / 50.0, 0.80, 0.98),
			"use_role_nature": true,
			"item_tier": 2,
			"use_curated_moves": true,
			"include_tm": true,
			"allow_hidden_ability": true,
		}
	return {
		"iv": 31,
		"ev_ratio": 1.0,
		"use_role_nature": true,
		"item_tier": 2,
		"use_curated_moves": true,
		"include_tm": true,
		"allow_hidden_ability": true,
	}


static func _role_evs(role: String, base_stats: Dictionary, ev_ratio: float) -> Array[int]:
	var full: Array[int] = [252, 0, 252, 0, 4, 0]
	var spe := int(base_stats.get("spe", 50))
	var def_s := int(base_stats.get("def", 50))
	var spd_s := int(base_stats.get("spd", 50))
	if role == ROLE_PHYSICAL:
		if spe >= 65:
			full = [4, 252, 0, 0, 0, 252]
		else:
			full = [252, 252, 0, 0, 4, 0]
	elif role == ROLE_SPECIAL:
		if spe >= 65:
			full = [4, 0, 0, 252, 0, 252]
		else:
			full = [252, 0, 0, 252, 4, 0]
	else:
		if def_s >= spd_s:
			full = [252, 0, 252, 0, 4, 0]
		else:
			full = [252, 0, 4, 0, 252, 0]
	if ev_ratio <= 0.0:
		return [0, 0, 0, 0, 0, 0]
	if ev_ratio >= 0.999:
		return full
	var out: Array[int] = [0, 0, 0, 0, 0, 0]
	var budget := 510
	for i in range(6):
		var scaled := (int(round(float(full[i]) * ev_ratio)) / 4) * 4
		scaled = clampi(scaled, 0, mini(252, budget))
		out[i] = scaled
		budget -= scaled
	return out


static func _role_nature(role: String, base_stats: Dictionary) -> int:
	# NATURE_STAT_ORDER = ["atk"(0), "def"(1), "spe"(2), "spa"(3), "spd"(4)], id = inc*5 + dec
	var atk := int(base_stats.get("atk", 50))
	var spa := int(base_stats.get("spa", 50))
	var def_s := int(base_stats.get("def", 50))
	var spd_s := int(base_stats.get("spd", 50))
	var spe := int(base_stats.get("spe", 50))
	if role == ROLE_PHYSICAL:
		return 13 if spe >= 85 else 3
	if role == ROLE_SPECIAL:
		return 10 if spe >= 85 else 15
	var dump_idx := 0 if spa >= atk else 3
	var boost_idx := 1 if def_s >= spd_s else 4
	return boost_idx * 5 + dump_idx


static func _pick_ability(sp_data: Dictionary, allow_hidden: bool) -> Dictionary:
	var std_abs: Array = sp_data.get("abilities", []) if sp_data.get("abilities") is Array else []
	var hidden_id := int(sp_data.get("hidden_ability_id", 0))
	var candidates: Array[Dictionary] = []
	for i in range(std_abs.size()):
		var aid := int(std_abs[i])
		if aid > 0:
			candidates.append({"ability_id": aid, "ability_slot": i})
	if allow_hidden and hidden_id > 0:
		candidates.append({"ability_id": hidden_id, "ability_slot": 2})
	if candidates.is_empty():
		return {"ability_id": 0, "ability_slot": 0}
	for pref in PREFERRED_ABILITY_IDS:
		for c in candidates:
			if int(c["ability_id"]) == pref:
				return c
	return candidates[0]


static func _pick_held_item(role: String, base_stats: Dictionary, types_norm: Array[String], item_tier: int, is_nfe_flag: bool) -> int:
	if item_tier <= 0:
		return 0
	if item_tier == 1:
		if role == ROLE_PHYSICAL:
			return ITEM_MID_PHYSICAL
		if role == ROLE_SPECIAL:
			return ITEM_MID_SPECIAL
		return ITEM_MID_BULKY
	var spe := int(base_stats.get("spe", 50))
	var hp := int(base_stats.get("hp", 50))
	if role == ROLE_BULKY:
		if is_nfe_flag:
			return ITEM_COMP_BULKY_NFE
		if types_norm.has("poison"):
			return ITEM_COMP_BULKY_POISON
		return ITEM_COMP_BULKY
	if spe >= 80:
		return ITEM_COMP_OFFENSE_FAST
	if hp >= 90:
		return ITEM_COMP_BULKY
	return ITEM_COMP_OFFENSE_COVERAGE


static func _is_avoidable_damaging_move(mid: int) -> bool:
	var mm: Dictionary = AssetDBRef.move_meta(mid)
	if mm.is_empty():
		return false
	if mm.has("selfdestruct") and mm["selfdestruct"] != null and str(mm["selfdestruct"]) != "":
		return true
	var flags_v: Variant = mm.get("flags", [])
	if flags_v is Array:
		var fl := flags_v as Array
		if fl.has("recharge") or fl.has("charge"):
			return true
	return false


static func _damaging_score(mv: Dictionary, pref_class: String) -> float:
	var dclass := str(mv.get("damage_class", "")).strip_edges().to_lower()
	var power := int(mv.get("power", 0))
	if dclass == "status" or power <= 0:
		return -1.0
	var acc := int(mv.get("accuracy", 100))
	var eff_acc := 100.0 if acc <= 0 else clampf(float(acc), 1.0, 100.0)
	var score := float(power) * (eff_acc / 100.0)
	if dclass != pref_class:
		score *= 0.55
	return score


static func _collect_candidate_moves(
	dex: int,
	form: String,
	level: int,
	competitive: bool,
	include_tm: bool,
	cache_dir: String,
	opts: Dictionary
) -> Array[int]:
	var seen: Dictionary = {}
	var out: Array[int] = []
	var has_disk := not cache_dir.strip_edges().is_empty()
	var ls_lookup: Callable = opts.get("learnset_lookup", Callable())
	var raw_ls: Array = ls_lookup.call(dex) if ls_lookup.is_valid() else (AssetDBRef.learnset(dex, form, cache_dir) if has_disk else [])
	for entry_v in raw_ls:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var req_lv := int(entry.get("level", 0))
		if not competitive and req_lv > level:
			continue
		var mid := int(entry.get("move_id", 0))
		if mid > 0 and not seen.has(mid):
			seen[mid] = true
			out.append(mid)
	if include_tm or competitive:
		var tm_lookup: Callable = opts.get("tm_learnset_lookup", Callable())
		var raw_tm: Array = tm_lookup.call(dex) if tm_lookup.is_valid() else (AssetDBRef.tm_learnset(dex, form, cache_dir) if has_disk else [])
		for mid_v in raw_tm:
			var mid := int(mid_v)
			if mid > 0 and not seen.has(mid):
				seen[mid] = true
				out.append(mid)
	out.sort()
	return out


static func _pick_levelup_moves(dex: int, form: String, level: int, cache_dir: String, opts: Dictionary) -> Array[int]:
	var has_disk := not cache_dir.strip_edges().is_empty()
	var ls_lookup: Callable = opts.get("learnset_lookup", Callable())
	var raw_ls: Array = ls_lookup.call(dex) if ls_lookup.is_valid() else (AssetDBRef.learnset(dex, form, cache_dir) if has_disk else [])
	var elig: Array[int] = []
	for entry_v in raw_ls:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		if int(entry.get("level", 999)) <= level:
			var mid := int(entry.get("move_id", 0))
			if mid > 0:
				var prev := elig.find(mid)
				if prev >= 0:
					elig.remove_at(prev)
				elig.append(mid)
	if elig.is_empty():
		return [33]
	return elig.slice(maxi(0, elig.size() - 4))


static func _pick_curated_moves(
	cand_ids: Array[int],
	role: String,
	base_stats: Dictionary,
	types_norm: Array[String],
	cache_dir: String,
	mv_lookup: Callable
) -> Array[int]:
	if cand_ids.is_empty():
		return [33]
	var pref_class := "physical"
	if role == ROLE_SPECIAL:
		pref_class = "special"
	elif role == ROLE_BULKY:
		pref_class = "special" if int(base_stats.get("spa", 50)) > int(base_stats.get("atk", 50)) else "physical"

	var mv_by_id: Dictionary = {}
	var stab_entries: Array[Dictionary] = []
	var cov_entries: Array[Dictionary] = []
	var fallback_damaging: Array[Dictionary] = []
	var has_disk := not cache_dir.strip_edges().is_empty()
	for mid in cand_ids:
		var md: Dictionary = mv_lookup.call(mid) if mv_lookup.is_valid() else (AssetDBRef.move(mid, cache_dir) if has_disk else {})
		if md.is_empty():
			continue
		mv_by_id[mid] = md
		var sc := _damaging_score(md, pref_class)
		if sc <= 0.0:
			continue
		var mtype := str(md.get("type", "normal")).strip_edges().to_lower()
		var item := {"move_id": mid, "type": mtype, "score": sc}
		if _is_avoidable_damaging_move(mid):
			fallback_damaging.append(item)
		elif types_norm.has(mtype):
			stab_entries.append(item)
		else:
			cov_entries.append(item)

	var sort_by_score := func(a: Dictionary, b: Dictionary) -> bool:
		var sa := float(a["score"])
		var sb := float(b["score"])
		if not is_equal_approx(sa, sb):
			return sa > sb
		return int(a["move_id"]) < int(b["move_id"])

	stab_entries.sort_custom(sort_by_score)
	cov_entries.sort_custom(sort_by_score)
	fallback_damaging.sort_custom(sort_by_score)

	var chosen: Array[int] = []
	var chosen_types: Array[String] = []

	# 1. Up to 2 strongest STAB moves (preferring distinct STAB types for dual-type species)
	for st in types_norm:
		for e in stab_entries:
			if str(e["type"]) == st and not chosen.has(int(e["move_id"])):
				chosen.append(int(e["move_id"]))
				if not chosen_types.has(st):
					chosen_types.append(st)
				break
		if chosen.size() >= 2:
			break
	if chosen.size() < 2:
		for e in stab_entries:
			var mid := int(e["move_id"])
			if not chosen.has(mid):
				chosen.append(mid)
				var mt := str(e["type"])
				if not chosen_types.has(mt):
					chosen_types.append(mt)
				if chosen.size() >= 2:
					break

	# 2. Best coverage move hitting the most types that chosen STABs don't hit super-effectively
	var stab_se_covered: Dictionary = {}
	for dt in ALL_TYPES:
		for ct in chosen_types:
			if AssetDBRef.type_effectiveness(ct, [dt]) >= 2.0:
				stab_se_covered[dt] = true
				break
	var best_cov_mid := 0
	var best_cov_gain := -1
	var best_cov_score := -1.0
	for e in cov_entries:
		var mid := int(e["move_id"])
		if chosen.has(mid):
			continue
		var mt := str(e["type"])
		var gain := 0
		for dt in ALL_TYPES:
			if not stab_se_covered.has(dt) and AssetDBRef.type_effectiveness(mt, [dt]) >= 2.0:
				gain += 1
		var sc := float(e["score"])
		if gain > best_cov_gain or (gain == best_cov_gain and (sc > best_cov_score or (is_equal_approx(sc, best_cov_score) and (best_cov_mid == 0 or mid < best_cov_mid)))):
			best_cov_gain = gain
			best_cov_score = sc
			best_cov_mid = mid
	if best_cov_mid > 0 and chosen.size() < 4:
		chosen.append(best_cov_mid)
		var c_type := str((mv_by_id[best_cov_mid] as Dictionary).get("type", "")).strip_edges().to_lower()
		if not c_type.is_empty() and not chosen_types.has(c_type):
			chosen_types.append(c_type)

	# 3. One status / setup / recovery move from role priority table
	var sup_list: Array[int] = BULKY_SUPPORT_MOVES
	if role == ROLE_PHYSICAL:
		sup_list = PHYSICAL_SUPPORT_MOVES
	elif role == ROLE_SPECIAL:
		sup_list = SPECIAL_SUPPORT_MOVES
	for smid in sup_list:
		if cand_ids.has(smid) and not chosen.has(smid) and chosen.size() < 4:
			chosen.append(smid)
			break

	# 4. Pad up to 4 with next best distinct-type attacks, then any remaining attacks
	var pad_pools: Array = [cov_entries, stab_entries, fallback_damaging]
	for pool_v in pad_pools:
		for e in (pool_v as Array):
			if chosen.size() >= 4:
				break
			var mid := int((e as Dictionary)["move_id"])
			var mt := str((e as Dictionary)["type"])
			if not chosen.has(mid) and not chosen_types.has(mt):
				chosen.append(mid)
				chosen_types.append(mt)
	for pool_v in pad_pools:
		for e in (pool_v as Array):
			if chosen.size() >= 4:
				break
			var mid := int((e as Dictionary)["move_id"])
			if not chosen.has(mid):
				chosen.append(mid)
	if chosen.is_empty():
		chosen.append(cand_ids[0])
	return chosen


static func generate_build(dex: int, level: int, opts: Dictionary = {}) -> Dictionary:
	var clean_dex := clampi(dex, 1, AssetDBRef.MAX_SPECIES_DEX)
	var clean_lv := clampi(level, 1, 100)
	var form := str(opts.get("form", "")).strip_edges().to_lower()
	var cdir := str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var sp_lookup: Callable = opts.get("species_lookup", Callable())
	var mv_lookup: Callable = opts.get("move_lookup", Callable())
	var competitive := bool(opts.get("competitive", false))

	var has_disk := not cdir.strip_edges().is_empty()
	var sp_data: Dictionary = opts.get("species_data", {}) as Dictionary if opts.get("species_data") is Dictionary else {}
	if sp_data.is_empty():
		sp_data = sp_lookup.call(clean_dex) if sp_lookup.is_valid() else (AssetDBRef.species(clean_dex, form, cdir) if has_disk else {})
	var base_stats: Dictionary = sp_data.get("base_stats", {"hp": 50, "atk": 50, "def": 50, "spa": 50, "spd": 50, "spe": 50}) as Dictionary
	var types_norm: Array[String] = []
	for tv in (sp_data.get("types", ["normal"]) as Array):
		var ts := str(tv).strip_edges().to_lower()
		if not ts.is_empty() and not types_norm.has(ts):
			types_norm.append(ts)
	if types_norm.is_empty():
		types_norm.append("normal")

	var role := classify_role(base_stats)
	var prof := scale_profile_for_level(clean_lv, competitive)
	var iv_val := int(prof["iv"])
	var ivs: Array[int] = [iv_val, iv_val, iv_val, iv_val, iv_val, iv_val]
	var evs := _role_evs(role, base_stats, float(prof["ev_ratio"]))
	var nature := _role_nature(role, base_stats) if bool(prof["use_role_nature"]) else -1
	var ab_pick := _pick_ability(sp_data, bool(prof["allow_hidden_ability"]))
	var is_nfe_flag := bool(opts.get("is_nfe", AssetDBRef.is_nfe(clean_dex, cdir) if has_disk else false))
	var held_item := _pick_held_item(role, base_stats, types_norm, int(prof["item_tier"]), is_nfe_flag)

	var move_ids: Array[int]
	if bool(prof["use_curated_moves"]):
		var cands := _collect_candidate_moves(clean_dex, form, clean_lv, competitive, bool(prof["include_tm"]), cdir, opts)
		move_ids = _pick_curated_moves(cands, role, base_stats, types_norm, cdir, mv_lookup)
	else:
		move_ids = _pick_levelup_moves(clean_dex, form, clean_lv, cdir, opts)

	return {
		"dex": clean_dex,
		"form": form,
		"level": clean_lv,
		"role": role,
		"ivs": ivs,
		"evs": evs,
		"nature": nature,
		"ability_id": int(ab_pick["ability_id"]),
		"ability_slot": int(ab_pick["ability_slot"]),
		"held_item_id": held_item,
		"moves": move_ids,
	}


static func build_pokemon_instance(dex: int, level: int, opts: Dictionary = {}) -> RefCounted:
	var cdir := str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var sp_lookup: Callable = opts.get("species_lookup", Callable())
	var mv_lookup: Callable = opts.get("move_lookup", Callable())
	var b := generate_build(dex, level, opts)
	var clean_dex := int(b["dex"])
	var clean_lv := int(b["level"])
	var has_disk := not cdir.strip_edges().is_empty()
	var safe_cdir := cdir if has_disk else NO_CACHE_SENTINEL
	var sp_data: Dictionary = opts.get("species_data", {}) as Dictionary if opts.get("species_data") is Dictionary else {}
	if sp_data.is_empty():
		sp_data = sp_lookup.call(clean_dex) if sp_lookup.is_valid() else (AssetDBRef.species(clean_dex, str(b["form"]), cdir) if has_disk else {})

	var rng := RandomNumberGenerator.new()
	rng.seed = int(opts.get("seed", 25000 + clean_dex * 97 + clean_lv * 13))
	var gen_opts := {
		"uid": str(opts.get("uid", "build_%d_%d" % [clean_dex, clean_lv])),
		"cache_dir": safe_cdir,
		"is_shiny": false,
		"stamina": 100,
		"evs": opts.get("evs", b["evs"]) if opts.get("evs") is Array else b["evs"],
		"held_item_id": int(opts.get("held_item_id", b["held_item_id"])),
		"move_lookup": mv_lookup,
		"moves": opts.get("moves", b["moves"]),
	}
	if not sp_data.is_empty():
		gen_opts["species_data"] = sp_data
	if opts.has("gender"):
		gen_opts["gender"] = int(opts["gender"])
	if opts.has("nature"):
		gen_opts["nature"] = int(opts["nature"])
	elif int(b["nature"]) >= 0:
		gen_opts["nature"] = int(b["nature"])
	if opts.has("ability_slot"):
		gen_opts["ability_slot"] = int(opts["ability_slot"])
	else:
		gen_opts["ability_slot"] = int(b["ability_slot"])

	var inst: RefCounted = PokemonRef.generate_wild(clean_dex, clean_lv, rng, gen_opts)
	var ivs_use: Array = opts.get("ivs", b["ivs"]) as Array if opts.get("ivs") is Array else b["ivs"]
	var ivs_typed: Array[int] = [31, 31, 31, 31, 31, 31]
	for i in range(mini(6, ivs_use.size())):
		ivs_typed[i] = clampi(int(ivs_use[i]), 0, 31)
	inst.set("ivs", ivs_typed)
	if opts.has("ability_id") and int(opts["ability_id"]) > 0:
		inst.set("ability_id", int(opts["ability_id"]))
	elif int(b["ability_id"]) > 0 and not opts.has("ability_slot"):
		inst.set("ability_id", int(b["ability_id"]))
	inst.call("recalc_stats", sp_data, safe_cdir)
	var st_d: Dictionary = inst.get("stats") as Dictionary
	inst.set("current_hp", maxi(1, int(st_d.get("hp", 1))))
	return inst
