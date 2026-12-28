extends Node

# Unit & falsification suite for Alpha mode in battle (Item 220, Decision 152).
# Covers (a)-(f) self-contained on synthetic data so it runs identically in CI and local builds.

const PokemonRef := preload("res://creatures/pokemon.gd")
const StatsRef := preload("res://creatures/stats.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const BattleEngineRef := preload("res://battle/battle_engine.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")
const CatchRef := preload("res://battle/catch.gd")
const AlphaPatrolRef := preload("res://world/alpha_patrol.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BattleSceneScn := preload("res://scenes/battle_scene.tscn")

const EMPTY_CACHE_DIR := "user://__item220_empty_cache__"
const ALPHA_DEX := 635
const ALPHA_NATURE := 10
const ALPHA_EVS: Array[int] = [4, 0, 0, 252, 0, 252]
const ALPHA_ITEM := 211
const ALPHA_MOVES: Array[int] = [399, 434, 53, 414]
const ALPHA_FORME_BF := 10901

const ALPHA_BOX_EDGE := Color8(232, 64, 48, 255)


func _synth_species(dex: int) -> Dictionary:
	match dex:
		635:
			return {
				"dex": 635,
				"pokemon_id": 635,
				"base_stats": {"hp": 92, "atk": 105, "def": 90, "spa": 125, "spd": 90, "spe": 98},
				"types": ["dark", "dragon"],
				"abilities": [26],
				"catch_rate": 45,
				"weight_hg": 1600,
				"base_exp": 300,
				"growth_rate_id": 1,
				"gender_rate": 4,
				"base_happiness": 35,
			}
		ALPHA_FORME_BF:
			return {
				"dex": 635,
				"species_dex": 635,
				"pokemon_id": ALPHA_FORME_BF,
				"effective_form": "alt",
				"form_identifier": "alt",
				"base_stats": {"hp": 110, "atk": 120, "def": 100, "spa": 140, "spd": 100, "spe": 110},
				"types": ["dark", "dragon"],
				"abilities": [26],
				"weight_hg": 1800,
			}
		94:
			return {
				"dex": 94,
				"pokemon_id": 94,
				"base_stats": {"hp": 60, "atk": 65, "def": 60, "spa": 130, "spd": 75, "spe": 110},
				"types": ["ghost", "poison"],
				"abilities": [35],
				"catch_rate": 45,
				"weight_hg": 405,
				"base_exp": 225,
				"growth_rate_id": 4,
				"gender_rate": 4,
				"base_happiness": 70,
			}
		132:
			return {
				"dex": 132,
				"pokemon_id": 132,
				"base_stats": {"hp": 48, "atk": 48, "def": 48, "spa": 48, "spd": 48, "spe": 48},
				"types": ["normal"],
				"abilities": [150],
				"catch_rate": 35,
				"weight_hg": 40,
				"base_exp": 101,
				"growth_rate_id": 2,
				"gender_rate": -1,
				"base_happiness": 70,
			}
		_:
			return {
				"dex": dex,
				"pokemon_id": dex,
				"base_stats": {"hp": 80, "atk": 80, "def": 80, "spa": 80, "spd": 80, "spe": 80},
				"types": ["normal"],
				"abilities": [50],
				"catch_rate": 45,
				"weight_hg": 300,
				"base_exp": 120,
				"growth_rate_id": 2,
				"gender_rate": 4,
				"base_happiness": 70,
			}


func _synth_move(mid: int) -> Dictionary:
	match mid:
		399:
			return {"id": 399, "effect_type": "Move", "type": "dark", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		434:
			return {"id": 434, "effect_type": "Move", "type": "dragon", "damage_class": "special", "power": 130, "accuracy": 90, "pp": 5, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "self": {"boosts": {"spa": -2}}, "meta": {"crit_rate": 0}}
		53:
			return {"id": 53, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		414:
			return {"id": 414, "effect_type": "Move", "type": "ground", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		33:
			return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect", "mirror"], "meta": {"crit_rate": 0}}
		46:
			return {"id": 46, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": -6, "target": "normal", "flags": ["sound", "authentic", "reflectable"], "force_switch": true, "meta": {"crit_rate": 0}}
		100:
			return {"id": 100, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": -6, "target": "self", "flags": [], "self_switch": true, "meta": {"crit_rate": 0}}
		144:
			return {"id": 144, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "normal", "flags": ["mystery"], "meta": {"crit_rate": 0}}
		470:
			return {"id": 470, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		471:
			return {"id": 471, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		683:
			return {"id": 683, "effect_type": "Move", "type": "psychic", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect", "mirror"], "meta": {"crit_rate": 0}}
		_:
			return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 20, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_player_mon(dex: int = 25, level: int = 50, ability_id: int = 35, item_id: int = 0, moves: Array[int] = [33]) -> Object:
	var prng := RandomNumberGenerator.new()
	prng.seed = 22000 + dex + level
	var mon: Object = PokemonRef.generate_wild(dex, level, prng, {
		"uid": "p_%d_%d" % [dex, item_id],
		"species_data": _synth_species(dex),
		"move_lookup": Callable(self, "_synth_move"),
		"moves": moves,
		"nature": 0,
		"held_item_id": item_id,
		"cache_dir": EMPTY_CACHE_DIR,
	})
	mon.set("ability_id", ability_id)
	return mon


func _make_alpha_wild_mon(seed_val: int = 220635) -> Object:
	var prng := RandomNumberGenerator.new()
	prng.seed = seed_val
	var w: Object = PokemonRef.generate_wild(ALPHA_DEX, 50, prng, {
		"uid": "alpha_635",
		"species_data": _synth_species(ALPHA_DEX),
		"move_lookup": Callable(self, "_synth_move"),
		"nature": ALPHA_NATURE,
		"guaranteed_31_ivs": 6,
		"evs": ALPHA_EVS,
		"ability_slot": 0,
		"held_item_id": ALPHA_ITEM,
		"moves": ALPHA_MOVES,
		"cache_dir": EMPTY_CACHE_DIR,
	})
	return w


func _make_engine(rng: RefCounted = null) -> RefCounted:
	var r: RefCounted = rng if rng != null else BattleRandomRef.create_policy({
		"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "all_chances": "never", "secondary": 99,
	})
	return BattleEngineRef.new(r, EMPTY_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _make_battle_state(rng: RefCounted = null) -> RefCounted:
	var r: RefCounted = rng if rng != null else BattleRandomRef.create_policy({
		"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "all_chances": "never", "secondary": 99,
	})
	return BattleStateRef.new(r, EMPTY_CACHE_DIR, Callable(self, "_synth_species"), Callable(self, "_synth_move"))


func _case_a_alpha_stats_and_scene() -> String:
	var w_alpha: Object = _make_alpha_wild_mon()
	var w_plain: Object = _make_alpha_wild_mon()
	# Verify generate_wild evs/moves build (168 / 112 / 110 / 177 / 110 / 165)
	if w_alpha.get("evs") != ALPHA_EVS:
		return "(a): generate_wild did not store evs, got %s" % str(w_alpha.get("evs"))
	var w_mvs: Array = w_alpha.get("moves")
	var got_mids: Array[int] = []
	for mv in w_mvs:
		got_mids.append(int((mv as Dictionary).get("move_id", 0)))
	if got_mids != ALPHA_MOVES:
		return "(a): generate_wild moves mismatch got=%s exp=%s" % [str(got_mids), str(ALPHA_MOVES)]
	if int((w_mvs[1] as Dictionary).get("pp", 0)) != 5 or int((w_mvs[1] as Dictionary).get("pp_max", 0)) != 5:
		return "(a): generate_wild move PP not initialized at full PP"

	var p0: Object = _make_player_mon(25, 50)
	var eng_a: RefCounted = _make_engine()
	var st_a: Dictionary = eng_a.call("start_wild_battle", [p0], w_alpha, {"field_effects_enabled": 0}, {"alpha": true, "seed": 2201})
	if not bool(st_a.get("ok", false)):
		return "(a): alpha wild start failed: %s" % str(st_a)
	var eng_n: RefCounted = _make_engine()
	var st_n: Dictionary = eng_n.call("start_wild_battle", [p0], w_plain, {"field_effects_enabled": 0}, {"seed": 2202})
	if not bool(st_n.get("ok", false)):
		return "(a): plain wild start failed: %s" % str(st_n)

	var ba_state: Object = eng_a.get("battle")
	var bn_state: Object = eng_n.get("battle")
	if ba_state.get("is_alpha_battle") != true or bool(ba_state.get("can_flee")):
		return "(a): alpha battle flags invalid is_alpha=%s can_flee=%s" % [str(ba_state.get("is_alpha_battle")), str(ba_state.get("can_flee"))]

	var fa: Object = ba_state.get("sides")[1].call("active_battler")
	var fn: Object = bn_state.get("sides")[1].call("active_battler")
	if int(fa.get("alpha_mult")) != 4:
		return "(a): alpha_mult=%s expected 4" % str(fa.get("alpha_mult"))
	if int(fn.get("max_hp")) != 168 or int(fa.get("max_hp")) != 672:
		return "(a): max_hp plain=%d alpha=%d expected 168/672" % [int(fn.get("max_hp")), int(fa.get("max_hp"))]
	if int(fa.get("hp")) != 672:
		return "(a): full-HP alpha started at %d/%d expected 672/672" % [int(fa.get("hp")), int(fa.get("max_hp"))]

	var exp_plain := {"atk": 112, "def": 110, "spa": 177, "spd": 110, "spe": 165}
	var sa_d: Dictionary = fa.get("stored_stats")
	var sb_d: Dictionary = fa.get("base_stored_stats")
	var sn_d: Dictionary = fn.get("stored_stats")
	for sk in ["atk", "def", "spa", "spd", "spe"]:
		if int(sn_d.get(sk, -1)) != int(exp_plain[sk]):
			return "(a): plain %s=%d expected %d" % [sk, int(sn_d.get(sk, -1)), int(exp_plain[sk])]
		if int(sa_d.get(sk, -1)) != int(sn_d[sk]) * 4:
			return "(a): alpha stored %s=%d expected 4x (%d)" % [sk, int(sa_d.get(sk, -1)), int(sn_d[sk]) * 4]
		if int(sb_d.get(sk, -1)) != int(sn_d[sk]) * 4:
			return "(a): alpha base_stored %s=%d expected 4x (%d)" % [sk, int(sb_d.get(sk, -1)), int(sn_d[sk]) * 4]

	# BattleScene visual check (§3c)
	var scn: Node = BattleSceneScn.instantiate()
	add_child(scn)
	scn.call("set_animations_enabled", false)
	scn.call("start_with_engine", eng_a, null, true, true)
	var snap_a: Dictionary = st_a.get("snapshot", {})
	if not bool(snap_a.get("is_alpha_battle", false)):
		scn.free()
		return "(a): snapshot missing is_alpha_battle=true"
	var run_btn := scn.get_node_or_null("EmeraldCanvas/BottomBox/MainMenu/ActionMenu/RunButton") as Button
	if run_btn == null or run_btn.disabled:
		scn.free()
		return "(a): RUN button disabled on alpha battle"
	var esp := scn.get("enemy_sprite") as TextureRect
	if esp == null or not is_equal_approx(esp.scale.x, 0.75) or not (esp.material is ShaderMaterial):
		scn.free()
		return "(a): enemy_sprite scale=%s mat=%s" % [str(esp.scale if esp != null else Vector2.ZERO), str(esp.material if esp != null else null)]
	var ehb_box := scn.get_node_or_null("EmeraldCanvas/EnemyHealthbox/BoxTex") as TextureRect
	var box_img: Image = ehb_box.texture.get_image() if (ehb_box != null and ehb_box.texture != null) else null
	if box_img == null or not box_img.get_pixel(175, 1).is_equal_approx(ALPHA_BOX_EDGE):
		scn.free()
		return "(a): foe BoxTex missing red frame %s" % str(box_img.get_pixel(175, 1) if box_img != null else Color.BLACK)
	var alpha_mark_px := 0
	for yy in range(7, 14):
		for xx in range(72, 80):
			if box_img.get_pixel(xx, yy).is_equal_approx(ALPHA_BOX_EDGE):
				alpha_mark_px += 1
	scn.free()
	if alpha_mark_px < 10:
		return "(a): foe BoxTex missing 8x7 red alpha glyph at (72, 7), px=%d" % alpha_mark_px
	return ""


func _case_b_forme_and_hp_update() -> String:
	var b: RefCounted = _make_battle_state()
	b.set("is_wild", true)
	b.set("is_alpha_battle", true)
	b.set("can_flee", false)
	var w_inst: Object = _make_alpha_wild_mon()
	var w_spec: Dictionary = w_inst.call("to_battle_spec", Callable(self, "_synth_move"), EMPTY_CACHE_DIR)
	w_spec["alpha_mult"] = 4
	w_spec["start_hp"] = 672
	var p_spec: Dictionary = _make_player_mon(25, 50).call("to_battle_spec", Callable(self, "_synth_move"), EMPTY_CACHE_DIR)
	b.call("setup_sides", [p_spec], [w_spec])
	var fa: Object = b.get("sides")[1].call("active_battler")
	fa.set("hp", 500)
	if not bool(fa.call("forme_change", ALPHA_FORME_BF, null, true, 0)):
		return "(b): forme_change returned false"
	# New base stats hp=110, atk=120, def=100, spa=140, spd=100, spe=110 (lv50, iv31, ev=[4,0,0,252,0,252], nature=10):
	# hp = 186 -> 744; atk = 126 -> 504; def = 120 -> 480; spa = 192 -> 768; spd = 120 -> 480; spe = 178 -> 712
	var exp_mhp := 186 * 4
	if int(fa.get("max_hp")) != exp_mhp:
		return "(b): after forme update_max_hp=%d expected %d" % [int(fa.get("max_hp")), exp_mhp]
	if int(fa.get("hp")) != 500 + (exp_mhp - 672):
		return "(b): hp shift after forme_change=%d expected %d" % [int(fa.get("hp")), 500 + (exp_mhp - 672)]
	var exp_s := {"atk": 126 * 4, "def": 120 * 4, "spa": 192 * 4, "spd": 120 * 4, "spe": 178 * 4}
	var ss: Dictionary = fa.get("stored_stats")
	for sk in exp_s.keys():
		if int(ss.get(sk, -1)) != int(exp_s[sk]):
			return "(b): forme %s=%d expected %d" % [sk, int(ss.get(sk, -1)), int(exp_s[sk])]
	var bs: Dictionary = fa.get("base_stored_stats")
	if int(bs.get("spa", -1)) != 192 * 4 or int(fa.get("speed")) != 178 * 4:
		return "(b): base_stored_stats/speed missed 4x after forme_change"
	var snap: RefCounted = b.call("clone_readonly_snapshot")
	var snap_fa: Object = snap.get("sides")[1].call("active_battler")
	if int(snap_fa.get("alpha_mult")) != 4 or not bool(snap.get("is_alpha_battle")):
		return "(b): snapshot lost alpha_mult or is_alpha_battle"
	return ""


func _case_c_no_stat_copy_from_alpha() -> String:
	# 1. Moves #144, #470, #471, #683 against alpha must fail without copying/modifying alpha or user stats
	for mid in [144, 470, 471, 683]:
		var b: RefCounted = _make_battle_state()
		var p_mon: Object = _make_player_mon(25, 50, 35, 0, [mid])
		var w_mon: Object = _make_alpha_wild_mon()
		var sr: Dictionary = b.call("setup_wild_from_party", [p_mon], w_mon, {"field_effects_enabled": 0}, {"alpha": true})
		if not bool(sr.get("ok", false)):
			return "(c): setup failed for move %d" % mid
		var p0: Object = b.get("sides")[0].call("active_battler")
		var fa: Object = b.get("sides")[1].call("active_battler")
		var pre_p: Dictionary = (p0.get("stored_stats") as Dictionary).duplicate()
		var pre_a: Dictionary = (fa.get("stored_stats") as Dictionary).duplicate()
		var snap: Dictionary = b.call("make_choices", "move 1", "pass")
		if not bool(snap.get("ok", false)):
			return "(c): make_choices failed for move %d" % mid
		if bool(p0.get("transformed")):
			return "(c): move %d transformed player into alpha" % mid
		if p0.get("stored_stats") != pre_p or fa.get("stored_stats") != pre_a:
			return "(c): move %d altered stats against alpha: p=%s a=%s" % [mid, str(p0.get("stored_stats")), str(fa.get("stored_stats"))]
		var evs: Array = snap.get("events", [])
		var saw_fail := false
		for ev in evs:
			if ev is Dictionary and str((ev as Dictionary).get("k", "")) == "fail":
				saw_fail = true
		if not saw_fail:
			return "(c): move %d did not emit fail event against alpha" % mid

	# 2. Ability #150 switch-in must not transform into alpha
	var b2: RefCounted = _make_battle_state()
	var imposter: Object = _make_player_mon(132, 50, 150, 0, [33])
	var w2: Object = _make_alpha_wild_mon()
	b2.call("setup_wild_from_party", [imposter], w2, {"field_effects_enabled": 0}, {"alpha": true})
	var p_imp: Object = b2.get("sides")[0].call("active_battler")
	if bool(p_imp.get("transformed")) or int(p_imp.get("species_dex")) != 132:
		return "(c): ability #150 transformed into alpha"
	if int((p_imp.get("stored_stats") as Dictionary).get("spa", 0)) >= 200:
		return "(c): ability #150 copied alpha stored_stats"
	return ""


func _case_d_escape_rules() -> String:
	var w_mon: Object = _make_alpha_wild_mon()
	# 1. Ghost active refused RUN
	var eng_g: RefCounted = _make_engine()
	eng_g.call("start_wild_battle", [_make_player_mon(94, 50)], w_mon, {"field_effects_enabled": 0}, {"alpha": true, "seed": 22010})
	var r_g: Dictionary = eng_g.call("submit_player_choice", "run")
	if bool(r_g.get("ok", false)) or bool(eng_g.get("battle").get("ended")):
		return "(d): Ghost allowed RUN in alpha battle"
	var g_msgs: Array = r_g.get("messages", [])
	var expected_no_run := TextTokensRef.resolve("The alpha {species:%d} won't let you get away!" % ALPHA_DEX, EMPTY_CACHE_DIR)
	if g_msgs.is_empty() or str(g_msgs[0]) != expected_no_run:
		return "(d): alpha_no_run mismatch got=%s exp=%s" % [str(g_msgs), expected_no_run]

	# 2. Ability #50 refused RUN
	var eng_ab50: RefCounted = _make_engine()
	eng_ab50.call("start_wild_battle", [_make_player_mon(25, 50, 50)], w_mon, {"field_effects_enabled": 0}, {"alpha": true, "seed": 22011})
	var r_ab50: Dictionary = eng_ab50.call("submit_player_choice", "run")
	if bool(r_ab50.get("ok", false)) or bool(eng_ab50.get("battle").get("ended")):
		return "(d): ability #50 allowed RUN in alpha battle"

	# 3. Item 205 allows RUN even vs alpha
	var eng_205: RefCounted = _make_engine()
	eng_205.call("start_wild_battle", [_make_player_mon(25, 50, 35, 205)], w_mon, {"field_effects_enabled": 0}, {"alpha": true, "seed": 22012})
	var r_205: Dictionary = eng_205.call("submit_player_choice", "run")
	if not bool(r_205.get("ok", false)) or not bool(r_205.get("ended", false)) or str(r_205.get("end_reason", "")) != "player_fled":
		return "(d): item 205 failed to RUN in alpha battle: %s" % str(r_205)

	# 4. Escape item 63 ends alpha battle
	var eng_63: RefCounted = _make_engine()
	eng_63.call("start_wild_battle", [_make_player_mon(25, 50)], w_mon, {"field_effects_enabled": 0}, {"alpha": true, "seed": 22013, "bag_items": {63: 1}})
	var r_63: Dictionary = eng_63.call("submit_player_choice", "bag 63")
	if not bool(r_63.get("ok", false)) or not bool(r_63.get("ended", false)) or str(r_63.get("end_reason", "")) != "player_fled":
		return "(d): item 63 failed to escape alpha battle: %s" % str(r_63)

	# 5. Move #100 and player's #46 fail in alpha battle (item 252 lets the player survive the alpha's boss-AI OHKO at 1 HP)
	for mid in [100, 46]:
		var eng_m: RefCounted = _make_engine()
		eng_m.call("start_wild_battle", [_make_player_mon(25, 100, 35, 252, [mid])], w_mon, {"field_effects_enabled": 0}, {"alpha": true, "seed": 22014 + mid})
		var rm: Dictionary = eng_m.call("submit_player_choice", "move 1")
		if not bool(rm.get("ok", false)) or bool(rm.get("ended", false)):
			return "(d): move %d escaped alpha battle: %s" % [mid, str(rm)]
		var evs: Array = rm.get("events", [])
		var saw_fail := false
		for ev in evs:
			if ev is Dictionary and str((ev as Dictionary).get("k", "")) == "fail":
				saw_fail = true
		if not saw_fail:
			return "(d): move %d did not emit fail event in alpha battle" % mid
	return ""


func _case_e_catch_save() -> String:
	# 1. Caught at battle HP 401 after spending PP on moves -> HP 101, un-multiplied stats, full PP, alpha_caught
	var w1: Object = _make_alpha_wild_mon()
	var p1: Object = _make_player_mon(25, 50)
	var eng1: RefCounted = _make_engine()
	var boss_cr: int = AlphaPatrolRef.catch_rate()
	if boss_cr != 3:
		return "(e): AlphaPatrol.catch_rate()=%d expected 3" % boss_cr
	eng1.call("start_wild_battle", [p1], w1, {"field_effects_enabled": 0}, {"alpha": true, "catch_context": {"catch_rate": boss_cr}, "seed": 22020, "bag_items": {1: 1}})
	var b1: Object = eng1.get("battle")
	var bp1: Dictionary = CatchRef.build_params_from_battle(b1, 2)
	if int(bp1.get("catch_rate", -1)) != 3:
		return "(e): boss catch_context catch_rate=%s expected 3" % str(bp1.get("catch_rate", -1))
	var fa1: Object = b1.get("sides")[1].call("active_battler")
	if b1.get("is_alpha_battle") != true or int(fa1.get("max_hp")) != 672:
		return "(e): setup failed — no alpha battler (is_alpha=%s, max_hp=%s)" % [str(b1.get("is_alpha_battle")), str(fa1.get("max_hp"))]
	fa1.set("hp", 401)
	var fa1_moves: Array = fa1.get("base_moves")
	for m in fa1_moves:
		(m as Dictionary)["pp"] = maxi(0, int((m as Dictionary).get("pp", 1)) - 2)
	var res1: Dictionary = eng1.call("submit_player_choice", "ball 1")
	if not bool(res1.get("ended", false)) or str(res1.get("end_reason", "")) != "caught":
		return "(e): failed to catch alpha with ball 1: %s" % str(res1)
	var expected_caught := TextTokensRef.resolve("The red glow fades from {species:%d}. Its training stays." % ALPHA_DEX, EMPTY_CACHE_DIR)
	if not (res1.get("messages", []) as Array).has(expected_caught):
		return "(e): missing alpha_caught message got=%s exp=%s" % [str(res1.get("messages", [])), expected_caught]
	var c1: Dictionary = eng1.call("commit_outcome_to_db", null, {"wild_species_data": _synth_species(ALPHA_DEX)})
	if not bool(c1.get("ok", false)):
		return "(e): commit_outcome_to_db failed: %s" % str(c1)
	if int(w1.get("current_hp")) != 101:
		return "(e): caught HP=%d expected 101" % int(w1.get("current_hp"))
	if w1.get("evs") != ALPHA_EVS or int(w1.call("effective_nature")) != ALPHA_NATURE or int(w1.get("held_item_id")) != ALPHA_ITEM:
		return "(e): caught build fields altered"
	var exp_stats := {"hp": 168, "atk": 112, "def": 110, "spa": 177, "spd": 110, "spe": 165}
	if w1.get("stats") != exp_stats:
		return "(e): caught stats=%s expected un-multiplied %s" % [str(w1.get("stats")), str(exp_stats)]
	for mw in (w1.get("moves") as Array):
		var md: Dictionary = mw as Dictionary
		if int(md.get("pp", -1)) != int(md.get("pp_max", -2)):
			return "(e): caught move PP not restored to full: %s" % str(md)

	# 2. Caught with heal_full ball (item 14) at HP 401 -> saved HP 168 (max_hp / 4) and status cleared
	var w2: Object = _make_alpha_wild_mon(220636)
	var eng2: RefCounted = _make_engine(BattleRandomRef.create_policy({
		"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "all_chances": "never",
		"crit_capture": 255, "catch_shake": 0,
	}))
	eng2.call("start_wild_battle", [_make_player_mon(25, 50)], w2, {"field_effects_enabled": 0}, {"alpha": true, "bag_items": {14: 1}})
	var fa2: Object = eng2.get("battle").get("sides")[1].call("active_battler")
	fa2.set("hp", 401)
	fa2.set("status", StatsRef.STATUS_PAR)
	var res2: Dictionary = eng2.call("submit_player_choice", "ball 14")
	if not bool(res2.get("ended", false)) or str(res2.get("end_reason", "")) != "caught":
		return "(e): failed to catch with ball 14 under guaranteed shakes: %s" % str(res2)
	eng2.call("commit_outcome_to_db", null, {"wild_species_data": _synth_species(ALPHA_DEX)})
	if int(w2.get("current_hp")) != 168 or int(w2.get("status")) != StatsRef.STATUS_NONE:
		return "(e): heal_full catch saved hp=%d status=%d expected 168/0" % [int(w2.get("current_hp")), int(w2.get("status"))]
	return ""


func _case_f_non_alpha_baseline_unchanged() -> String:
	var w_n: Object = _make_alpha_wild_mon(220637)
	var eng: RefCounted = _make_engine()
	var st: Dictionary = eng.call("start_wild_battle", [_make_player_mon(94, 50)], w_n, {"field_effects_enabled": 0}, {"seed": 22030, "bag_items": {1: 1}})
	if not bool(st.get("ok", false)):
		return "(f): plain wild start failed"
	var b: Object = eng.get("battle")
	if b.get("is_alpha_battle") == true or not bool(b.get("can_flee")):
		return "(f): non-alpha battle altered flags"
	var fn: Object = b.get("sides")[1].call("active_battler")
	if int(fn.get("max_hp")) != 168 or (fn.get("alpha_mult") != null and int(fn.get("alpha_mult")) != 1):
		return "(f): non-alpha max_hp=%d alpha_mult=%s" % [int(fn.get("max_hp")), str(fn.get("alpha_mult"))]
	# Move #144 transforms into non-alpha cleanly; #471 splits normally
	var p_b: RefCounted = _make_battle_state()
	p_b.call("setup_wild_from_party", [_make_player_mon(25, 50, 35, 0, [144])], _make_alpha_wild_mon(220638), {"field_effects_enabled": 0})
	p_b.call("make_choices", "move 1", "pass")
	var pt: Object = p_b.get("sides")[0].call("active_battler")
	if not bool(pt.get("transformed")):
		return "(f): move #144 failed against non-alpha"
	# Ghost runs from plain wild battle
	var r_run: Dictionary = eng.call("submit_player_choice", "run")
	if not bool(r_run.get("ended", false)) or str(r_run.get("end_reason", "")) != "player_fled":
		return "(f): Ghost failed RUN in non-alpha wild battle"
	# Catching non-alpha keeps battle PP loss & caught line without alpha_caught
	var eng_c: RefCounted = _make_engine()
	var wc: Object = _make_alpha_wild_mon(220639)
	eng_c.call("start_wild_battle", [_make_player_mon(25, 50)], wc, {"field_effects_enabled": 0}, {"seed": 22031, "bag_items": {1: 1}})
	var fc: Object = eng_c.get("battle").get("sides")[1].call("active_battler")
	fc.set("hp", 50)
	((fc.get("base_moves") as Array)[0] as Dictionary)["pp"] = 10
	var rc: Dictionary = eng_c.call("submit_player_choice", "ball 1")
	if (rc.get("messages", []) as Array).any(func(m): return str(m).contains("red glow")):
		return "(f): non-alpha catch emitted alpha_caught"
	eng_c.call("commit_outcome_to_db", null, {"wild_species_data": _synth_species(ALPHA_DEX)})
	if int(wc.get("current_hp")) != 50 or int(((wc.get("moves") as Array)[0] as Dictionary).get("pp", 0)) != 10:
		return "(f): non-alpha catch save altered hp/pp: %d/%s" % [int(wc.get("current_hp")), str((wc.get("moves") as Array)[0])]
	# BattleScene for non-alpha has no outline shader & normal frame
	var scn: Node = BattleSceneScn.instantiate()
	add_child(scn)
	scn.call("set_animations_enabled", false)
	var eng_ui: RefCounted = _make_engine()
	eng_ui.call("start_wild_battle", [_make_player_mon(25, 50)], _make_alpha_wild_mon(220640), {"field_effects_enabled": 0}, {"seed": 22032})
	scn.call("start_with_engine", eng_ui, null, true, true)
	var esp := scn.get("enemy_sprite") as TextureRect
	var box_t := scn.get_node_or_null("EmeraldCanvas/EnemyHealthbox/BoxTex") as TextureRect
	var bimg: Image = box_t.texture.get_image() if (box_t != null and box_t.texture != null) else null
	var has_mat := esp != null and esp.material != null
	var red_edge := bimg != null and bimg.get_pixel(175, 1).is_equal_approx(ALPHA_BOX_EDGE)
	scn.free()
	if has_mat or red_edge:
		return "(f): non-alpha BattleScene got alpha outline or red box"
	return ""


func _case_g_alpha_ai_tier_dispatch() -> String:
	# Item 248: Alpha battles must dispatch boss_legendary AI tier (BOSS_LEGENDARY on standard, TACTICAL on challenging/hardcore),
	# while non-alpha wild battles preserve their wild AI tier.
	var checks := [
		["standard", true, "BOSS_LEGENDARY"],
		["challenging", true, "TACTICAL"],
		["hardcore", true, "TACTICAL"],
		["standard", false, "WILD"],
		["challenging", false, "WILD"],
		["hardcore", false, "BOSS_LEGENDARY"],
	]
	for row in checks:
		var diff_id: String = str(row[0])
		var is_alpha: bool = bool(row[1])
		var exp_tier: String = str(row[2])
		var eng: RefCounted = _make_engine()
		var st: Dictionary = eng.call(
			"start_wild_battle",
			[_make_player_mon(25, 50)],
			_make_alpha_wild_mon(24800 + checks.find(row)),
			{"difficulty": diff_id, "field_effects_enabled": 0},
			{"alpha": is_alpha, "seed": 24810 + checks.find(row)}
		)
		if not bool(st.get("ok", false)):
			return "(g): start failed for diff=%s alpha=%s" % [diff_id, str(is_alpha)]
		var got_tier: String = str(st.get("opponent_ai_tier", ""))
		if got_tier != exp_tier:
			return "(g): diff=%s alpha=%s tier=%s expected %s" % [diff_id, str(is_alpha), got_tier, exp_tier]

	# Behavioral proof: Alpha on standard with 3 status/zero-damage moves and 1 lethal move in slot 4
	# deterministically picks move 4 across 8 different seeds (would fail under uniform random WILD tier).
	for s_i in range(8):
		var prng := RandomNumberGenerator.new()
		prng.seed = 24850 + s_i
		var boss_mon: Object = PokemonRef.generate_wild(ALPHA_DEX, 50, prng, {
			"uid": "alpha_ai_beh_%d" % s_i,
			"species_data": _synth_species(ALPHA_DEX),
			"move_lookup": Callable(self, "_synth_move"),
			"nature": ALPHA_NATURE,
			"guaranteed_31_ivs": 6,
			"evs": ALPHA_EVS,
			"ability_slot": 0,
			"held_item_id": ALPHA_ITEM,
			"moves": [100, 144, 470, 53],
			"cache_dir": EMPTY_CACHE_DIR,
		})
		var p_mon: Object = _make_player_mon(94, 50, 35, 0, [33])
		p_mon.set("current_hp", 20)
		var eng_b: RefCounted = _make_engine()
		var st_b: Dictionary = eng_b.call(
			"start_wild_battle",
			[p_mon],
			boss_mon,
			{"difficulty": "standard", "field_effects_enabled": 0},
			{"alpha": true, "seed": 24890 + s_i}
		)
		if not bool(st_b.get("ok", false)):
			return "(g): behavioral start failed seed %d" % s_i
		var turn_res: Dictionary = eng_b.call("submit_player_choice", "move 1")
		var opp_ch: String = str(turn_res.get("opponent_choice", ""))
		if opp_ch != "move 4":
			return "(g): alpha on standard picked '%s' instead of sure-KO 'move 4' on seed %d" % [opp_ch, s_i]
	return ""


func run_test() -> bool:
	var cases: Array[Array] = [
		["a_alpha_stats_and_scene", Callable(self, "_case_a_alpha_stats_and_scene")],
		["b_forme_and_hp_update", Callable(self, "_case_b_forme_and_hp_update")],
		["c_no_stat_copy_from_alpha", Callable(self, "_case_c_no_stat_copy_from_alpha")],
		["d_escape_rules", Callable(self, "_case_d_escape_rules")],
		["e_catch_save", Callable(self, "_case_e_catch_save")],
		["f_non_alpha_baseline_unchanged", Callable(self, "_case_f_non_alpha_baseline_unchanged")],
		["g_alpha_ai_tier_dispatch", Callable(self, "_case_g_alpha_ai_tier_dispatch")],
	]
	var status: Array[String] = []
	var failed := false
	for pair in cases:
		var err: String = str((pair[1] as Callable).call())
		if not err.is_empty():
			push_error("FAIL [alpha_battle_test]: %s" % err)
			failed = true
		else:
			status.append("%s=PASS" % str(pair[0]))
	if failed:
		return false
	print("[ALPHA BATTLE TEST OK] %s" % " ".join(status))
	return true
