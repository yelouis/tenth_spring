extends Node

# trainer_scaling_and_builds_test.gd — Competitive Build Generator & Trainer Scaling Verification (Item 250)
# Contract: docs/design_long_game.md §4.3; Decision 142 + trainer evolution & build scaling.
# Runs self-contained on synthetic data (CI-safe) plus real data-pack verification when cached locally.

const AssetDBRef := preload("res://rom/asset_db.gd")
const TrainerBattleServiceRef := preload("res://quests/trainer_battle_service.gd")

const EMPTY_CACHE_DIR := "user://__item250_empty_cache__"
const BUILDS_SCRIPT_PATH := "res://battle/builds.gd"


func _synth_species(dex: int) -> Dictionary:
	match dex:
		396:
			return {"dex": 396, "pokemon_id": 396, "base_stats": {"hp": 40, "atk": 55, "def": 30, "spa": 30, "spd": 30, "spe": 60}, "types": ["normal", "flying"], "abilities": [51], "hidden_ability_id": 120, "gender_rate": 4, "growth_rate_id": 4, "base_happiness": 70}
		397:
			return {"dex": 397, "pokemon_id": 397, "base_stats": {"hp": 55, "atk": 75, "def": 50, "spa": 40, "spd": 40, "spe": 80}, "types": ["normal", "flying"], "abilities": [22], "hidden_ability_id": 120, "gender_rate": 4, "growth_rate_id": 4, "base_happiness": 70}
		398:
			return {"dex": 398, "pokemon_id": 398, "base_stats": {"hp": 85, "atk": 120, "def": 70, "spa": 50, "spd": 60, "spe": 100}, "types": ["normal", "flying"], "abilities": [22], "hidden_ability_id": 120, "gender_rate": 4, "growth_rate_id": 4, "base_happiness": 70}
		92:
			return {"dex": 92, "pokemon_id": 92, "base_stats": {"hp": 30, "atk": 35, "def": 30, "spa": 100, "spd": 35, "spe": 80}, "types": ["ghost", "poison"], "abilities": [26], "hidden_ability_id": 0, "gender_rate": 4, "growth_rate_id": 4, "base_happiness": 70}
		93:
			return {"dex": 93, "pokemon_id": 93, "base_stats": {"hp": 45, "atk": 50, "def": 45, "spa": 115, "spd": 55, "spe": 95}, "types": ["ghost", "poison"], "abilities": [26], "hidden_ability_id": 0, "gender_rate": 4, "growth_rate_id": 4, "base_happiness": 70}
		94:
			return {"dex": 94, "pokemon_id": 94, "base_stats": {"hp": 60, "atk": 65, "def": 60, "spa": 130, "spd": 75, "spe": 110}, "types": ["ghost", "poison"], "abilities": [130], "hidden_ability_id": 0, "gender_rate": 4, "growth_rate_id": 4, "base_happiness": 70}
		447:
			return {"dex": 447, "pokemon_id": 447, "base_stats": {"hp": 40, "atk": 70, "def": 40, "spa": 35, "spd": 40, "spe": 60}, "types": ["fighting"], "abilities": [80, 39], "hidden_ability_id": 158, "gender_rate": 1, "growth_rate_id": 4, "base_happiness": 70}
		448:
			return {"dex": 448, "pokemon_id": 448, "base_stats": {"hp": 70, "atk": 110, "def": 70, "spa": 115, "spd": 70, "spe": 90}, "types": ["fighting", "steel"], "abilities": [80, 39], "hidden_ability_id": 154, "gender_rate": 1, "growth_rate_id": 4, "base_happiness": 70}
		609:
			return {"dex": 609, "pokemon_id": 609, "base_stats": {"hp": 60, "atk": 55, "def": 90, "spa": 145, "spd": 90, "spe": 55}, "types": ["ghost", "fire"], "abilities": [18, 49], "hidden_ability_id": 151, "gender_rate": 4, "growth_rate_id": 4, "base_happiness": 70}
		748:
			return {"dex": 748, "pokemon_id": 748, "base_stats": {"hp": 100, "atk": 63, "def": 152, "spa": 53, "spd": 142, "spe": 35}, "types": ["poison", "water"], "abilities": [144, 7], "hidden_ability_id": 144, "gender_rate": 4, "growth_rate_id": 2, "base_happiness": 70}
		80:
			return {"dex": 80, "pokemon_id": 80, "base_stats": {"hp": 95, "atk": 75, "def": 110, "spa": 80, "spd": 80, "spe": 30}, "types": ["water", "psychic"], "abilities": [12, 20], "hidden_ability_id": 144, "gender_rate": 4, "growth_rate_id": 2, "base_happiness": 70}
		_:
			return {"dex": dex, "pokemon_id": dex, "base_stats": {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80}, "types": ["normal"], "abilities": [35], "hidden_ability_id": 0, "gender_rate": 4, "growth_rate_id": 2, "base_happiness": 70}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35}
		98: return {"id": 98, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 30}
		38: return {"id": 38, "type": "normal", "damage_class": "physical", "power": 120, "accuracy": 100, "pp": 15}
		413: return {"id": 413, "type": "flying", "damage_class": "physical", "power": 120, "accuracy": 100, "pp": 15}
		370: return {"id": 370, "type": "fighting", "damage_class": "physical", "power": 120, "accuracy": 100, "pp": 5}
		14: return {"id": 14, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20}
		247: return {"id": 247, "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15}
		188: return {"id": 188, "type": "poison", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 10}
		53: return {"id": 53, "type": "fire", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15}
		411: return {"id": 411, "type": "fighting", "damage_class": "special", "power": 120, "accuracy": 70, "pp": 5}
		412: return {"id": 412, "type": "grass", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 10}
		417: return {"id": 417, "type": "dark", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20}
		347: return {"id": 347, "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20}
		503: return {"id": 503, "type": "water", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15}
		94: return {"id": 94, "type": "psychic", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 10}
		58: return {"id": 58, "type": "ice", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 10}
		105: return {"id": 105, "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10}
		92: return {"id": 92, "type": "poison", "damage_class": "status", "power": 0, "accuracy": 90, "pp": 10}
		390: return {"id": 390, "type": "poison", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20}
		446: return {"id": 446, "type": "rock", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20}
		_: return {"id": mid, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35}


func _synth_learnset(dex: int) -> Array:
	match dex:
		396, 397, 398:
			return [{"level": 1, "move_id": 33}, {"level": 5, "move_id": 98}, {"level": 28, "move_id": 38}, {"level": 34, "move_id": 413}]
		92, 93, 94:
			return [{"level": 1, "move_id": 33}, {"level": 25, "move_id": 247}, {"level": 33, "move_id": 188}]
		609:
			return [{"level": 1, "move_id": 247}, {"level": 1, "move_id": 53}]
		748:
			return [{"level": 1, "move_id": 503}, {"level": 15, "move_id": 105}, {"level": 25, "move_id": 390}]
		80:
			return [{"level": 1, "move_id": 503}, {"level": 20, "move_id": 94}, {"level": 30, "move_id": 105}]
		_:
			return [{"level": 1, "move_id": 33}]


func _synth_tm_learnset(dex: int) -> Array[int]:
	match dex:
		396, 397, 398:
			return [370, 14, 413, 38]
		92, 93, 94:
			return [411, 417, 247, 188, 53]
		609:
			return [412, 347, 247, 53]
		748:
			return [503, 188, 92, 105, 390]
		80:
			return [58, 347, 446, 503, 94]
		_:
			return []


func _synth_evos(dex: int) -> Array:
	match dex:
		396: return [{"to_dex": 397, "minimum_level": 14, "trigger": "level-up"}]
		397: return [{"to_dex": 398, "minimum_level": 34, "trigger": "level-up"}]
		92: return [{"to_dex": 93, "minimum_level": 25, "trigger": "level-up"}]
		93: return [{"to_dex": 94, "minimum_level": 0, "trigger": "trade"}]
		447: return [{"to_dex": 448, "minimum_level": 0, "minimum_happiness": 160, "trigger": "level-up"}]
		133: return [
			{"to_dex": 134, "minimum_level": 0, "trigger": "use-item", "trigger_item_id": 84},
			{"to_dex": 135, "minimum_level": 0, "trigger": "use-item", "trigger_item_id": 83},
			{"to_dex": 136, "minimum_level": 0, "trigger": "use-item", "trigger_item_id": 82},
		]
		# Synthetic cycle guard check
		901: return [{"to_dex": 902, "minimum_level": 1, "trigger": "level-up"}]
		902: return [{"to_dex": 901, "minimum_level": 1, "trigger": "level-up"}]
		_: return []


func _ev_sum(evs: Array) -> int:
	var s := 0
	for v in evs:
		s += int(v)
	return s


func _case_a_competitive_builds_roles_and_determinism() -> String:
	if not ResourceLoader.exists(BUILDS_SCRIPT_PATH):
		return "(a): missing %s" % BUILDS_SCRIPT_PATH
	var Builds: GDScript = load(BUILDS_SCRIPT_PATH) as GDScript
	if Builds == null:
		return "(a): failed to load %s" % BUILDS_SCRIPT_PATH

	var lookups := {
		"cache_dir": EMPTY_CACHE_DIR,
		"species_lookup": Callable(self, "_synth_species"),
		"move_lookup": Callable(self, "_synth_move"),
		"learnset_lookup": Callable(self, "_synth_learnset"),
		"tm_learnset_lookup": Callable(self, "_synth_tm_learnset"),
		"competitive": true,
	}

	# 1. Fast physical attacker (#398: atk=120, spa=50, spe=100)
	var b_phys: Dictionary = Builds.call("generate_build", 398, 75, lookups)
	if str(b_phys.get("role", "")) != "physical":
		return "(a): #398 role=%s expected physical" % str(b_phys.get("role", ""))
	if b_phys.get("ivs") != [31, 31, 31, 31, 31, 31]:
		return "(a): #398 ivs=%s expected all 31" % str(b_phys.get("ivs"))
	if b_phys.get("evs") != [4, 252, 0, 0, 0, 252]:
		return "(a): #398 evs=%s expected [4,252,0,0,0,252]" % str(b_phys.get("evs"))
	if int(b_phys.get("nature", -1)) != 13:
		return "(a): #398 nature=%d expected 13 (+spe/-spa)" % int(b_phys.get("nature", -1))
	if int(b_phys.get("held_item_id", 0)) != 247:
		return "(a): #398 item=%d expected 247" % int(b_phys.get("held_item_id", 0))
	var m_phys: Array = b_phys.get("moves", [])
	if m_phys.size() != 4 or not m_phys.has(413) or not m_phys.has(38) or not m_phys.has(370) or not m_phys.has(14):
		return "(a): #398 moves=%s expected [413, 38, 370, 14]" % str(m_phys)

	# 2. Slow special attacker (#609: atk=55, spa=145, spe=55)
	var b_spa: Dictionary = Builds.call("generate_build", 609, 75, lookups)
	if str(b_spa.get("role", "")) != "special":
		return "(a): #609 role=%s expected special" % str(b_spa.get("role", ""))
	if b_spa.get("evs") != [252, 0, 0, 252, 4, 0]:
		return "(a): #609 evs=%s expected [252,0,0,252,4,0]" % str(b_spa.get("evs"))
	if int(b_spa.get("nature", -1)) != 15:
		return "(a): #609 nature=%d expected 15 (+spa/-atk)" % int(b_spa.get("nature", -1))
	var m_spa: Array = b_spa.get("moves", [])
	if m_spa.size() != 4 or not m_spa.has(247) or not m_spa.has(53) or not m_spa.has(412) or not m_spa.has(347):
		return "(a): #609 moves=%s expected [247, 53, 412, 347]" % str(m_spa)

	# 3. Bulky Poison (#748 -> item 258) & Bulky non-Poison (#80 -> item 211)
	var b_blk_p: Dictionary = Builds.call("generate_build", 748, 75, lookups)
	var b_blk_w: Dictionary = Builds.call("generate_build", 80, 75, lookups)
	if str(b_blk_p.get("role", "")) != "bulky" or int(b_blk_p.get("held_item_id", 0)) != 258:
		return "(a): #748 expected bulky/258 got %s/%s" % [str(b_blk_p.get("role")), str(b_blk_p.get("held_item_id"))]
	if str(b_blk_w.get("role", "")) != "bulky" or int(b_blk_w.get("held_item_id", 0)) != 211:
		return "(a): #80 expected bulky/211 got %s/%s" % [str(b_blk_w.get("role")), str(b_blk_w.get("held_item_id"))]
	if b_blk_w.get("evs") != [252, 0, 252, 0, 4, 0]:
		return "(a): #80 evs=%s expected [252,0,252,0,4,0]" % str(b_blk_w.get("evs"))
	if not (b_blk_w.get("moves", []) as Array).has(105):
		return "(a): #80 bulky moves missing recovery 105: %s" % str(b_blk_w.get("moves"))

	# 4. Determinism
	var b_phys_2: Dictionary = Builds.call("generate_build", 398, 75, lookups)
	if JSON.stringify(b_phys) != JSON.stringify(b_phys_2):
		return "(a): generate_build not deterministic"

	# 5. Every emitted held item ID is present in battle_item_meta_gen8.json
	var im_doc: Dictionary = AssetDBRef.item_meta_doc()
	var im_map: Dictionary = im_doc.get("items", {}) as Dictionary
	for b_d in [b_phys, b_spa, b_blk_p, b_blk_w]:
		var iid := int((b_d as Dictionary).get("held_item_id", 0))
		if iid > 0 and not im_map.has(str(iid)):
			return "(a): emitted item %d missing from battle_item_meta_gen8.json" % iid
	return ""


func _case_b_evolution_chain_walking() -> String:
	var Builds: GDScript = load(BUILDS_SCRIPT_PATH) as GDScript
	var ev_l := Callable(self, "_synth_evos")
	if int(Builds.call("evolve_dex_for_level", 396, 10, 100, EMPTY_CACHE_DIR, ev_l)) != 396:
		return "(b): #396 evolved too early at Lv 10"
	if int(Builds.call("evolve_dex_for_level", 396, 20, 100, EMPTY_CACHE_DIR, ev_l)) != 397:
		return "(b): #396 did not evolve to #397 at Lv 20"
	if int(Builds.call("evolve_dex_for_level", 396, 34, 100, EMPTY_CACHE_DIR, ev_l)) != 398:
		return "(b): #396 did not reach #398 at Lv 34"
	if int(Builds.call("evolve_dex_for_level", 92, 24, 100, EMPTY_CACHE_DIR, ev_l)) != 92:
		return "(b): #92 evolved before Lv 25"
	if int(Builds.call("evolve_dex_for_level", 92, 25, 100, EMPTY_CACHE_DIR, ev_l)) != 93:
		return "(b): #92 did not evolve to #93 at Lv 25"
	if int(Builds.call("evolve_dex_for_level", 92, 36, 100, EMPTY_CACHE_DIR, ev_l)) != 94:
		return "(b): #92 did not reach trade evo #94 at Lv 36"
	if int(Builds.call("evolve_dex_for_level", 447, 18, 100, EMPTY_CACHE_DIR, ev_l)) != 447:
		return "(b): #447 happiness evo triggered before Lv 22"
	if int(Builds.call("evolve_dex_for_level", 447, 22, 100, EMPTY_CACHE_DIR, ev_l)) != 448:
		return "(b): #447 happiness evo did not trigger at Lv 22"
	var ee_a: int = int(Builds.call("evolve_dex_for_level", 133, 30, 777, EMPTY_CACHE_DIR, ev_l))
	var ee_b: int = int(Builds.call("evolve_dex_for_level", 133, 30, 777, EMPTY_CACHE_DIR, ev_l))
	if not (ee_a in [134, 135, 136]) or ee_a != ee_b:
		return "(b): branching evo #133 not deterministic: %d vs %d" % [ee_a, ee_b]
	var cyc: int = int(Builds.call("evolve_dex_for_level", 901, 50, 1, EMPTY_CACHE_DIR, ev_l))
	if not (cyc in [901, 902]):
		return "(b): cycle guard returned unexpected dex %d" % cyc
	return ""


func _case_c_trainer_team_scaling_tiers() -> String:
	var extra := {
		"learnset_lookup": Callable(self, "_synth_learnset"),
		"tm_learnset_lookup": Callable(self, "_synth_tm_learnset"),
		"evolutions_lookup": Callable(self, "_synth_evos"),
	}
	var team_defs := [{"dex": 396}, {"dex": 92}]

	# Tier 1: Lv 10 (early game) -> unevolved, 0 EVs, no item
	var t10: Array = TrainerBattleServiceRef.build_trainer_team(team_defs, 10, 25001, EMPTY_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"), extra)
	if t10.size() != 2 or int(t10[0].get("dex")) != 396 or int(t10[1].get("dex")) != 92:
		return "(c): Lv10 team unexpectedly evolved: %s" % str([t10[0].get("dex"), t10[1].get("dex")])
	if _ev_sum(t10[0].get("evs")) != 0 or int(t10[0].get("held_item_id")) != 0:
		return "(c): Lv10 team should have 0 EVs and no item: evs=%s item=%s" % [str(t10[0].get("evs")), str(t10[0].get("held_item_id"))]

	# Tier 2: Lv 35 (mid game) -> evolved (398 & 93), partial EVs, mid-tier held item, role nature
	var t35: Array = TrainerBattleServiceRef.build_trainer_team(team_defs, 35, 25001, EMPTY_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"), extra)
	if int(t35[0].get("dex")) != 398 or int(t35[1].get("dex")) != 93:
		return "(c): Lv35 team evolution mismatch: got [%d, %d] expected [398, 93]" % [int(t35[0].get("dex")), int(t35[1].get("dex"))]
	if _ev_sum(t35[0].get("evs")) < 150 or int(t35[0].get("held_item_id")) != 243:
		return "(c): Lv35 physical mid-tier build mismatch: ev_sum=%d item=%d" % [_ev_sum(t35[0].get("evs")), int(t35[0].get("held_item_id"))]
	if int(t35[1].get("held_item_id")) != 244:
		return "(c): Lv35 special mid-tier item=%d expected 244" % int(t35[1].get("held_item_id"))

	# Tier 3: Lv 70 (late/overleveled) -> fully evolved (398 & 94), 31 IVs, 508 EVs, competitive items & moves
	var t70: Array = TrainerBattleServiceRef.build_trainer_team(team_defs, 70, 25001, EMPTY_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"), extra)
	if int(t70[0].get("dex")) != 398 or int(t70[1].get("dex")) != 94:
		return "(c): Lv70 team evolution mismatch: got [%d, %d] expected [398, 94]" % [int(t70[0].get("dex")), int(t70[1].get("dex"))]
	for idx in range(2):
		var m: Object = t70[idx]
		if m.get("ivs") != [31, 31, 31, 31, 31, 31]:
			return "(c): Lv70 member %d ivs=%s expected all 31" % [idx, str(m.get("ivs"))]
		if _ev_sum(m.get("evs")) != 508:
			return "(c): Lv70 member %d ev_sum=%d expected 508" % [idx, _ev_sum(m.get("evs"))]
		if int(m.get("held_item_id")) != 247:
			return "(c): Lv70 fast attacker %d item=%d expected 247" % [idx, int(m.get("held_item_id"))]
	var m0_ids: Array[int] = []
	for mv in (t70[0].get("moves") as Array):
		m0_ids.append(int((mv as Dictionary).get("move_id", 0)))
	if not m0_ids.has(413) or not m0_ids.has(370) or not m0_ids.has(14):
		return "(c): Lv70 #398 missing curated STAB/coverage/setup moves: %s" % str(m0_ids)

	# Explicit overrides respected
	var t_ovr: Array = TrainerBattleServiceRef.build_trainer_team(
		[{"dex": 396, "no_evolve": true, "moves": [33], "held_item_id": 211}],
		70, 25002, EMPTY_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"), extra
	)
	if int(t_ovr[0].get("dex")) != 396 or int(t_ovr[0].get("held_item_id")) != 211 or (t_ovr[0].get("moves") as Array).size() != 1:
		return "(c): explicit overrides not respected: dex=%s item=%s moves=%s" % [str(t_ovr[0].get("dex")), str(t_ovr[0].get("held_item_id")), str(t_ovr[0].get("moves"))]
	return ""


func _case_d_real_datapack_smoke() -> String:
	if not AssetDBRef.is_data_ready():
		return ""
	# Real PokéAPI data verification: base quest species evolve to final stages at Lv 60 with 508 EVs & valid items
	var checks := [[396, 398], [506, 508], [92, 94], [447, 448], [296, 297], [532, 534], [599, 601], [81, 462], [304, 306]]
	var team_defs: Array = []
	for pair in checks:
		team_defs.append({"dex": int(pair[0])})
	var built: Array = TrainerBattleServiceRef.build_trainer_team(team_defs, 60, 25099)
	if built.size() != checks.size():
		return "(d): real datapack built size=%d expected %d" % [built.size(), checks.size()]
	var im_map: Dictionary = AssetDBRef.item_meta_doc().get("items", {}) as Dictionary
	for i in range(checks.size()):
		var mon: Object = built[i]
		var exp_dex: int = int(checks[i][1])
		if int(mon.get("dex")) != exp_dex:
			return "(d): real datapack %d at Lv 60 -> %d expected %d" % [int(checks[i][0]), int(mon.get("dex")), exp_dex]
		if _ev_sum(mon.get("evs")) != 508:
			return "(d): real datapack %d ev_sum=%d expected 508" % [exp_dex, _ev_sum(mon.get("evs"))]
		var iid := int(mon.get("held_item_id"))
		if iid <= 0 or not im_map.has(str(iid)):
			return "(d): real datapack %d invalid held item %d" % [exp_dex, iid]
		if (mon.get("moves") as Array).size() < 2:
			return "(d): real datapack %d too few moves: %s" % [exp_dex, str(mon.get("moves"))]
	return ""


func run_test() -> bool:
	var cases: Array[Array] = [
		["a_competitive_builds_roles_and_determinism", Callable(self, "_case_a_competitive_builds_roles_and_determinism")],
		["b_evolution_chain_walking", Callable(self, "_case_b_evolution_chain_walking")],
		["c_trainer_team_scaling_tiers", Callable(self, "_case_c_trainer_team_scaling_tiers")],
		["d_real_datapack_smoke", Callable(self, "_case_d_real_datapack_smoke")],
	]
	var status: Array[String] = []
	var failed := false
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if not err.is_empty():
			push_error("FAIL [trainer_scaling_and_builds_test]: %s" % err)
			failed = true
			break
		status.append("%s=PASS" % str(pair[0]))
	if failed:
		return false
	print("[TRAINER SCALING AND BUILDS TEST OK] %s" % " ".join(status))
	return true
