extends Node

## Item 128 (M189 — Decisions 101 & 98): Emerald Battle Animations, Wild-Battle Transition,
## exact 60 fps frame-count verification (cited from pret/pokeemerald), 2-page B_WIN_LEVEL_UP_BOX,
## FAST-speed typewriter + Enter finish-then-advance, headless skip parity, and BPEE anim extraction.

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const RomImporterRef := preload("res://rom/importer.gd")
const EmeraldBattleUiRef := preload("res://rom/emerald_battle_ui.gd")
const GbaRomRef := preload("res://rom/gba_rom.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const GrowthRef := preload("res://creatures/growth.gd")
const TrainerBattleServiceRef := preload("res://quests/trainer_battle_service.gd")

const TRANSITION_SCENE_PATH := "res://scenes/battle_transition.tscn"
const ANIMATOR_SCRIPT_PATH := "res://ui/emerald_battle_animator.gd"
const BATTLE_SCENE_PATH := "res://scenes/battle_scene.tscn"
const ENGINE_PATH := "res://battle/battle_engine.gd"
const TEST_ROOT := "user://test/item128_anim_test"
const EMPTY_CACHE_DIR := TEST_ROOT + "/empty_cache"
const ROM_EXTRACT_CACHE := TEST_ROOT + "/rom_extract"
const ROM_EXTRACT_CACHE_2 := TEST_ROOT + "/rom_extract_run2"
const ROM_GEO_CACHE := TEST_ROOT + "/rom_geo_cache"


class _SynthGbaRom extends RefCounted:
	var buf: PackedByteArray = PackedByteArray()
	var file_size: int = 0

	func _init(bytes: PackedByteArray) -> void:
		buf = bytes
		file_size = bytes.size()

	func read_bytes(offset: int, length: int) -> PackedByteArray:
		if offset < 0 or length <= 0 or offset + length > file_size:
			return PackedByteArray()
		return buf.slice(offset, offset + length)

	func decompress_lz77(offset: int) -> Dictionary:
		if offset < 0 or offset + 4 > file_size:
			return {"ok": false, "error": "LZ77 offset out of range: %d" % offset}
		return GbaRomRef.decompress_lz77_bytes(buf.slice(offset))

var _sp_ovr: Dictionary = {}

func _cleanup() -> void:
	AssetDBRef.clear_memory_cache()
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))

func _push_key(kc: Key) -> void:
	for pf in [true, false]:
		var ev := InputEventKey.new(); ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = pf; ev.echo = false
		Input.parse_input_event(ev); Input.flush_buffered_events()

func _rect_exact(a: Rect2, b: Rect2) -> bool:
	return absf(a.position.x - b.position.x) <= 0.01 and absf(a.position.y - b.position.y) <= 0.01 \
		and absf(a.size.x - b.size.x) <= 0.01 and absf(a.size.y - b.size.y) <= 0.01

func _synth_sp(dex: int) -> Dictionary:
	var c: Dictionary = _sp_ovr.get(dex, {})
	var out := {
		"dex": int(c.get("dex", dex)), "types": c.get("types", ["normal"]), "abilities": c.get("abilities", [35]),
		"base_stats": {"hp": int(c.get("hp", 80)), "atk": int(c.get("atk", 70)), "def": int(c.get("def", 70)), "spa": int(c.get("spa", 80)), "spd": int(c.get("spd", 70)), "spe": int(c.get("spe", 80))},
		"catch_rate": int(c.get("catch_rate", 190)), "weight_hg": 500, "base_exp": int(c.get("base_exp", 120)),
		"growth_rate_id": GrowthRef.GROWTH_MEDIUM_SLOW, "gender_rate": 4, "base_happiness": 70, "ev_yield": {"spa": 1},
	}
	if c.has("mega_forms"): out["mega_forms"] = c["mega_forms"]
	return out

func _synth_mv(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		45: return {"id": 45, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 40, "priority": 0, "target": "normal", "flags": ["protect"], "boosts": {"atk": -1}, "meta": {"crit_rate": 0}}
		52: return {"id": 52, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 40, "accuracy": 100, "pp": 25, "priority": 0, "target": "normal", "flags": ["protect"], "secondaries": [{"chance": 100, "status": 4}], "meta": {"crit_rate": 0}}
		150: return {"id": 150, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}
		247: return {"id": 247, "effect_type": "Move", "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 30, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}

func _make_mon(uid: String, dex: int, lv: int, move_ids: Array[int], opts: Dictionary = {}) -> RefCounted:
	var m: RefCounted = PokemonRef.new(); m.uid = uid; m.dex = dex; m.level = lv
	var ivs_a: Array[int] = [31, 31, 31, 31, 31, 31]; var evs_a: Array[int] = [0, 0, 0, 0, 0, 0]
	m.ivs = ivs_a; m.evs = evs_a; m.original_nature = 0; m.mint_nature = -1; m.ability_id = 35; m.ability_slot = 0
	m.gender = int(opts.get("gender", 1)); m.stamina = int(opts.get("stamina", 100)); m.friendship = 70
	m.held_item_id = int(opts.get("held_item_id", 0)); m.status = int(opts.get("status", 0))
	m.exp = int(opts.get("exp", GrowthRef.exp_for_level(GrowthRef.GROWTH_MEDIUM_SLOW, lv)))
	var mvs: Array[Dictionary] = []
	for mid in move_ids:
		var mpp: int = int(_synth_mv(mid).get("pp", 15)); mvs.append({"move_id": mid, "pp": mpp, "pp_max": mpp})
	m.moves = mvs; m.recalc_stats(_synth_sp(dex)); m.current_hp = int(opts.get("current_hp", int(m.stats["hp"])))
	return m


func _case_transition_selection_and_exact_frames() -> String:
	if not ResourceLoader.exists(TRANSITION_SCENE_PATH): return "missing %s" % TRANSITION_SCENE_PATH
	var packed := load(TRANSITION_SCENE_PATH) as PackedScene
	var tr := packed.instantiate() as Control
	var scr: GDScript = tr.get_script() as GDScript
	if scr == null or not scr.has_method("select_wild_transition"):
		tr.free(); return "BattleTransition missing select_wild_transition"
	var sel_cases := [
		["parkland", 3, 5, false, false, false, "slice"],
		["parkland", 5, 5, false, false, false, "white_bars_fade"],
		["cemetery", 8, 5, false, false, false, "white_bars_fade"],
		["ruins", 4, 10, false, false, false, "clockwise_wipe"],
		["ruins", 10, 10, false, false, false, "grid_squares"],
		["parkland", 4, 10, false, false, true, "blur"],
		["parkland", 12, 10, false, false, true, "grid_squares"],
		["waterfront", 4, 10, true, false, false, "wave"],
		["waterfront", 10, 10, true, false, false, "ripple"],
	]
	for sc in sel_cases:
		var got := str(scr.call("select_wild_transition", sc[0], sc[1], sc[2], sc[3], sc[4], sc[5]))
		if got != str(sc[6]):
			tr.free(); return "select_wild_transition(%s) got '%s', expected '%s'" % [str(sc), got, str(sc[6])]
	add_child(tr)
	var cap := Image.create(240, 160, false, Image.FORMAT_RGBA8); cap.fill(Color8(80, 140, 90, 255))
	var expected_totals := {"slice": 82, "white_bars_fade": 136, "clockwise_wipe": 98, "grid_squares": 120, "blur": 123, "wave": 83, "ripple": 137}
	for pat in expected_totals.keys():
		var cues: Array[String] = []; var done_count := [0]
		var cue_cb := func(cname: String, _p: Dictionary): cues.append(cname)
		var fin_cb := func(): done_count[0] = int(done_count[0]) + 1
		tr.connect("anim_cue", cue_cb); tr.connect("transition_finished", fin_cb)
		tr.call("start_transition", ImageTexture.create_from_image(cap), str(pat))
		var exp_f := int(expected_totals[pat]); var frames := 0
		while bool(tr.call("is_playing")) and frames < 300:
			tr.call("step_frame"); frames += 1
		tr.disconnect("anim_cue", cue_cb); tr.disconnect("transition_finished", fin_cb)
		if frames != exp_f or int(done_count[0]) != 1 or not cues.has("transition_start"):
			tr.free(); return "BattleTransition '%s' frames=%d (exp %d) done=%d cues=%s" % [str(pat), frames, exp_f, int(done_count[0]), str(cues)]
	var canvas := tr.get_node_or_null("EmeraldCanvas") as Control
	if canvas == null or not _rect_exact(Rect2(canvas.position, canvas.size), Rect2(0, 0, 240, 160)) or not canvas.scale.is_equal_approx(Vector2(4, 4)):
		tr.free(); return "BattleTransition EmeraldCanvas must be 240x160 x4"
	tr.free()
	return ""


func _count_filled_px(tr: TextureRect) -> int:
	if tr == null or tr.texture == null: return -1
	var img := tr.texture.get_image(); var n := 0
	for x in range(img.get_width()):
		var c := img.get_pixel(x, 0)
		if c.r8 != 64 or c.g8 != 64 or c.b8 != 80: n += 1
	return n

func _case_battle_animations_exact_frame_timings() -> String:
	if not ResourceLoader.exists(ANIMATOR_SCRIPT_PATH): return "missing %s" % ANIMATOR_SCRIPT_PATH
	var scene: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(scene)
	if not scene.has_method("set_animations_enabled") or not scene.has_method("step_anim_frame") or not scene.has_method("get_animator"):
		scene.free(); return "BattleScene missing animation API (set_animations_enabled/step_anim_frame/get_animator)"
	scene.call("set_animations_enabled", true)
	var anim: RefCounted = scene.call("get_animator") as RefCounted
	if anim == null: scene.free(); return "BattleScene.get_animator() returned null"

	# 1. Exact FAST typewriter (1f/char) + Enter finish-then-turn-page
	var line1 := "Wild #092 fainted!"
	anim.call("start_typewriter", line1, false)
	for _f in range(10): anim.call("step_frame")
	if not bool(anim.call("is_typing")) or int(anim.call("get_typed_chars")) != 10:
		scene.free(); return "FAST typewriter at f10 expected 10 chars, got %d (typing=%s)" % [int(anim.call("get_typed_chars")), str(anim.call("is_typing"))]
	for _f in range(7): anim.call("step_frame")
	if not bool(anim.call("is_typing")) or int(anim.call("get_typed_chars")) != 17:
		scene.free(); return "FAST typewriter at f17 expected 17 chars while still typing, got %d (typing=%s)" % [int(anim.call("get_typed_chars")), str(anim.call("is_typing"))]
	anim.call("step_frame")
	if bool(anim.call("is_typing")) or int(anim.call("get_typed_chars")) != line1.length():
		scene.free(); return "FAST typewriter at f18 expected full %d chars, got %d (typing=%s)" % [line1.length(), int(anim.call("get_typed_chars")), str(anim.call("is_typing"))]
	anim.call("start_typewriter", line1, false)
	for _f in range(12): anim.call("step_frame")
	if not bool(anim.call("is_typing")) or int(anim.call("get_typed_chars")) != 12:
		scene.free(); return "FAST typewriter at f12 before Enter expected 12 chars typing, got %d (typing=%s)" % [int(anim.call("get_typed_chars")), str(anim.call("is_typing"))]
	if not bool(anim.call("finish_or_advance_text")) or bool(anim.call("is_typing")) or int(anim.call("get_typed_chars")) != line1.length():
		scene.free(); return "first Enter during typing must complete line immediately without advancing page"
	if bool(anim.call("finish_or_advance_text")):
		scene.free(); return "second Enter after typing complete must turn page (return false = advance)"

	# 2. Exact per-animation frame counts on EmeraldBattleAnimator
	var cues: Array[String] = []
	scene.connect("anim_cue", func(cn: String, _p: Dictionary): cues.append(cn))
	var step_until_idle := func(max_f: int = 600) -> int:
		var n := 0
		while bool(anim.call("is_busy")) and n < max_f:
			anim.call("step_frame"); n += 1
		return n

	# Hit blink (32f, toggle every 4f) + healthbox jitter (21f)
	anim.call("enqueue_step", {"type": "hit_blink", "side": 1})
	var es := scene.get_node("EmeraldCanvas/EnemySprite") as Control; es.visible = true
	var vis_toggles := 0; var prev_v := es.visible; var blink_f := 0
	while bool(anim.call("is_busy")) and blink_f < 100:
		anim.call("step_frame"); blink_f += 1
		if es.visible != prev_v: vis_toggles += 1; prev_v = es.visible
	if blink_f != 32 or vis_toggles != 8 or not es.visible:
		var evis := es.visible; scene.free(); return "hit_blink expected 32f & 8 visibility toggles ending visible, got f=%d toggles=%d vis=%s" % [blink_f, vis_toggles, str(evis)]

	# HP drain keeps 64-px frame counts (32 / 16 / 64) while drawing the 116-px bar rounded toward from (Item 151)
	var foe_hp_bar := scene.get_node("EmeraldCanvas/EnemyHealthbox/HpBar") as TextureRect
	for hv in [[100, 50, 100, 32, 58, 1, 115, 16, 87], [50, 75, 100, 16, 87, 1, 59, 8, 72], [100, 0, 100, 64, 0, 1, 115, 32, 58]]:
		anim.call("enqueue_step", {"type": "hp_change", "side": 1, "from_hp": hv[0], "to_hp": hv[1], "max_hp": hv[2]})
		var hf := 0; var mid_a := -1; var mid_b := -1
		while bool(anim.call("is_busy")) and hf < 150:
			anim.call("step_frame"); hf += 1
			if hf == int(hv[5]): mid_a = _count_filled_px(foe_hp_bar)
			if hf == int(hv[7]): mid_b = _count_filled_px(foe_hp_bar)
		var end_px := _count_filled_px(foe_hp_bar)
		if hf != int(hv[3]) or end_px != int(hv[4]) or mid_a != int(hv[6]) or mid_b != int(hv[8]):
			scene.free(); return "hp_change %d->%d/%d got %df end=%d mid=(%d,%d), expected %df end=%d mid=(%d,%d)" % [hv[0], hv[1], hv[2], hf, end_px, mid_a, mid_b, hv[3], hv[4], hv[6], hv[8]]

	# EXP fill from 0 to 160 keeps 108-px frame count: 13 + 108 = 121f, ending exact at 160 px + exp_max cue
	var pl_exp_bar := scene.get_node("EmeraldCanvas/PlayerHealthbox/ExpBar") as TextureRect
	cues.clear(); anim.call("enqueue_step", {"type": "exp_fill", "from_px": 0, "to_px": 160})
	var exp_f := 0; var exp_mid := -1
	while bool(anim.call("is_busy")) and exp_f < 250:
		anim.call("step_frame"); exp_f += 1
		if exp_f == 13 + 54: exp_mid = _count_filled_px(pl_exp_bar)
	var exp_end := _count_filled_px(pl_exp_bar)
	if exp_f != 121 or exp_end != 160 or exp_mid != 80 or not cues.has("exp") or not cues.has("exp_max"):
		scene.free(); return "exp_fill 0->160 expected 121f end=160 mid=80 cues=[exp,exp_max], got %df end=%d mid=%d cues=%s" % [exp_f, exp_end, exp_mid, str(cues)]

	# Faint drop (opp 16f, player 13f) clipped cleanly at platform baseline
	anim.call("enqueue_step", {"type": "faint", "side": 1})
	var opp_faint_f: int = step_until_idle.call(100)
	if opp_faint_f != 16 or es.visible: var evis2 := es.visible; scene.free(); return "opp faint expected 16f ending hidden, got %df vis=%s" % [opp_faint_f, str(evis2)]
	anim.call("enqueue_step", {"type": "faint", "side": 0})
	var ps := scene.get_node("EmeraldCanvas/PlayerSprite") as Control
	var pl_faint_f: int = step_until_idle.call(100)
	if pl_faint_f != 13 or ps.visible: var pvis := ps.visible; scene.free(); return "player faint expected 13f ending hidden, got %df vis=%s" % [pl_faint_f, str(pvis)]

	# Switch out (16f) & switch in (35+16+23 = 74f)
	anim.call("enqueue_step", {"type": "switch_out", "side": 0})
	var sw_out_f: int = step_until_idle.call(100)
	if sw_out_f != 16: scene.free(); return "switch_out expected 16f, got %df" % sw_out_f
	anim.call("enqueue_step", {"type": "switch_in", "side": 0, "dex": 607})
	var sw_in_f: int = step_until_idle.call(200)
	if sw_in_f != 74: scene.free(); return "switch_in expected 74f (35+16+23), got %df" % sw_in_f

	# Stat change overlay (+1 = 60f, -2 = 82f)
	anim.call("enqueue_step", {"type": "stat_change", "side": 0, "stat": "atk", "amount": 1, "is_up": true})
	var st1_f: int = step_until_idle.call(150)
	if st1_f != 60: scene.free(); return "stat_change +1 expected 60f, got %df" % st1_f
	anim.call("enqueue_step", {"type": "stat_change", "side": 1, "stat": "def", "amount": 2, "is_up": false})
	var st2_f: int = step_until_idle.call(150)
	if st2_f != 82: scene.free(); return "stat_change -2 expected 82f, got %df" % st2_f

	# Catch success (3 shakes: 34+49+56+31+3*58+100 = 444f) & Catch breakout (2 shakes: 34+49+56+31+2*58+46 = 332f)
	cues.clear(); anim.call("enqueue_step", {"type": "catch", "item_id": 4, "shakes": 3, "caught": true})
	var c_ok_f: int = step_until_idle.call(600)
	if c_ok_f != 444 or not cues.has("ball_throw") or not cues.has("ball_click") or cues.count("ball_shake") != 3:
		scene.free(); return "catch 3-shake success expected 444f + cues, got %df cues=%s" % [c_ok_f, str(cues)]
	cues.clear(); anim.call("enqueue_step", {"type": "catch", "item_id": 4, "shakes": 2, "caught": false})
	var c_fail_f: int = step_until_idle.call(600)
	if c_fail_f != 332 or not cues.has("ball_breakout") or cues.count("ball_shake") != 2 or not es.visible or not es.scale.is_equal_approx(Vector2(0.75, 0.75)):
		var ev_vis := es.visible; var ev_sc := es.scale; scene.free(); return "catch 2-shake breakout expected 332f + emerge at x3 (0.75), got %df cues=%s vis=%s scale=%s" % [c_fail_f, str(cues), str(ev_vis), str(ev_sc)]

	# Mega Evolution (48f) & Intro slide (80f) + throw/sendout (50f throw w/ ball launch at f31 -> 31+35+16+23 = 105f)
	anim.call("enqueue_step", {"type": "mega", "side": 0, "dex": 94, "pokemon_id": 10038})
	var mega_f: int = step_until_idle.call(120)
	if mega_f != 48: scene.free(); return "mega evolution expected 48f, got %df" % mega_f
	var tr_sp := scene.get_node("EmeraldCanvas/TrainerBackSprite") as Control
	var opp_pl := scene.get_node("EmeraldCanvas/BackgroundLayer/OpponentPlatform") as Control
	var ball_sp := scene.get_node("EmeraldCanvas/AnimFxLayer/BallSprite") as Control
	if absf(tr_sp.get_global_rect().end.y - 584.0) > 0.01:
		var tb0 := tr_sp.get_global_rect().end.y; scene.free(); return "TrainerBackSprite initial bottom %.2f != 584" % tb0
	anim.call("enqueue_step", {"type": "intro_slide", "sprite_index": 0})
	var intro_f := 0
	if tr_sp.visible and absf(tr_sp.get_global_rect().end.y - 584.0) > 0.01:
		var tbi := tr_sp.get_global_rect().end.y; scene.free(); return "intro_slide init trainer bottom %.2f != 584" % tbi
	while bool(anim.call("is_busy")) and intro_f < 150:
		anim.call("step_frame"); intro_f += 1
		if tr_sp.visible and absf(tr_sp.get_global_rect().end.y - 584.0) > 0.01:
			var tbf := tr_sp.get_global_rect().end.y; scene.free(); return "intro_slide f%d trainer bottom %.2f != 584" % [intro_f, tbf]
		if absf(opp_pl.position.y - 48.0) > 0.01:
			var opy := opp_pl.position.y; scene.free(); return "intro_slide f%d OpponentPlatform y=%.2f != 48" % [intro_f, opy]
	var ehb_gr := (scene.get_node("EmeraldCanvas/EnemyHealthbox") as Control).get_global_rect()
	if intro_f != 80 or not _rect_exact(ehb_gr, Rect2(0, 24, 176, 30)) or absf(tr_sp.get_global_rect().end.y - 584.0) > 0.01:
		scene.free(); return "intro_slide expected 80f ending at (0,24,176,30), got %df rect=%s" % [intro_f, str(ehb_gr)]
	anim.call("enqueue_step", {"type": "intro_sendout", "sprite_index": 0})
	if tr_sp.visible and absf(tr_sp.get_global_rect().end.y - 584.0) > 0.01:
		var tbs0 := tr_sp.get_global_rect().end.y; scene.free(); return "intro_sendout init trainer bottom %.2f != 584" % tbs0
	var send_f := 0; var first_ball_pos := Vector2(-1, -1)
	while bool(anim.call("is_busy")) and send_f < 200:
		anim.call("step_frame"); send_f += 1
		if tr_sp.visible and absf(tr_sp.get_global_rect().end.y - 584.0) > 0.01:
			var tbs := tr_sp.get_global_rect().end.y; scene.free(); return "intro_sendout f%d trainer bottom %.2f != 584" % [send_f, tbs]
		if send_f == 31 and ball_sp.visible:
			first_ball_pos = ball_sp.position
	var phb_gr := (scene.get_node("EmeraldCanvas/PlayerHealthbox") as Control).get_global_rect()
	if send_f != 105 or not _rect_exact(phb_gr, Rect2(784, 528, 176, 50)):
		scene.free(); return "intro_sendout expected 105f ending at (784,528,176,50), got %df rect=%s" % [send_f, str(phb_gr)]
	if not first_ball_pos.is_equal_approx(Vector2(24.0, 102.0)):
		scene.free(); return "intro_sendout ball first pos %s != canvas (24, 102)" % str(first_ball_pos)

	# Item 129 play_move_effect hook strictly between move message and hit blink
	var hook_order: Array[String] = []
	anim.call("set_move_effect_hook", func(ev: Dictionary): hook_order.append("move_fx:%d" % int(ev.get("move_id", 0))); return 0)
	var eng: RefCounted = (load(ENGINE_PATH) as GDScript).new(BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0}), EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	_sp_ovr = {607: {"hp": 120, "spe": 90, "types": ["fire"]}, 92: {"hp": 120, "spe": 30, "types": ["normal"]}}
	eng.call("start_wild_battle", [_make_mon("h128_p", 607, 20, [52])], _make_mon("h128_w", 92, 10, [150]), {"field_effects_enabled": 0}, {"seed": 12801, "read_only_preview": true})
	scene.call("start_with_engine", eng, null, true, true)
	for _i in range(400):
		if not bool(scene.call("is_animating")): break
		scene.call("step_anim_frame")
		if bool(anim.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	# Submit Ember (move 52, 100% burn): check status icon stays hidden until status event!
	scene.connect("anim_cue", func(cn: String, _p: Dictionary): if cn == "hit": hook_order.append("hit"))
	scene.call("_submit_choice", "move 1")
	var status_ic := scene.get_node("EmeraldCanvas/EnemyHealthbox/StatusIcon") as Control
	var saw_hidden_before_status := false; var saw_shown_after := false
	for _i in range(600):
		if not bool(scene.call("is_animating")): break
		var cur_step := str(anim.call("get_current_step_type"))
		if cur_step == "hit_blink" or cur_step == "hp_change":
			if not status_ic.visible: saw_hidden_before_status = true
		scene.call("step_anim_frame")
		if bool(anim.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
		if status_ic.visible: saw_shown_after = true
	scene.free()
	if not saw_hidden_before_status or not saw_shown_after:
		return "status icon timing failed: hidden_during_hit=%s shown_after=%s" % [str(saw_hidden_before_status), str(saw_shown_after)]
	var fx_i := hook_order.find("move_fx:52"); var hit_i := hook_order.find("hit")
	if fx_i < 0 or hit_i < 0 or fx_i >= hit_i:
		return "play_move_effect hook order mismatch (expected move_fx:52 before hit): %s" % str(hook_order)
	return ""


func _case_exp_bar_and_two_page_level_up_box() -> String:
	if not ResourceLoader.exists(ANIMATOR_SCRIPT_PATH): return "missing %s" % ANIMATOR_SCRIPT_PATH
	_sp_ovr = {92: {"hp": 35, "atk": 40, "def": 35, "spa": 110, "spd": 40, "spe": 90, "types": ["ghost"], "base_exp": 120}}
	var exp_l25: int = GrowthRef.exp_for_level(GrowthRef.GROWTH_MEDIUM_SLOW, 25)
	var p0: RefCounted = _make_mon("lv_p0", 92, 24, [247], {"exp": exp_l25 - 10})
	var w0: RefCounted = _make_mon("lv_w0", 92, 25, [150])
	var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0})
	var eng: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	eng.call("start_wild_battle", [p0], w0, {"field_effects_enabled": 0}, {"seed": 12802, "read_only_preview": true})
	var scene: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(scene)
	scene.call("set_animations_enabled", true)
	scene.call("start_with_engine", eng, null, true, true)
	var anim: RefCounted = scene.call("get_animator") as RefCounted
	for _i in range(400):
		if not bool(scene.call("is_animating")): break
		scene.call("step_anim_frame")
		if bool(anim.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	# One-shot KO triggers EXP fill + level-up flash + 2-page B_WIN_LEVEL_UP_BOX!
	scene.call("_submit_choice", "move 1")
	var saw_p1 := false; var saw_p2 := false; var p1_rect_ok := false; var p2_rect_ok := false; var p1_lines: Array = []; var p2_lines: Array = []
	for _i in range(1200):
		if not bool(scene.call("is_animating")): break
		scene.call("step_anim_frame")
		var lu_state: Dictionary = anim.call("get_level_up_box_state") as Dictionary
		if bool(lu_state.get("visible", false)):
			var box_node := scene.get_node_or_null("EmeraldCanvas/LevelUpBox") as Control
			var rok := box_node != null and _rect_exact(box_node.get_global_rect(), Rect2(864, 417, 96, 105))
			if int(lu_state.get("page", 0)) == 1 and not saw_p1:
				saw_p1 = true; p1_rect_ok = rok; p1_lines = (lu_state.get("lines", []) as Array).duplicate()
				_push_key(KEY_ENTER)
			elif int(lu_state.get("page", 0)) == 2 and not saw_p2:
				saw_p2 = true; p2_rect_ok = rok; p2_lines = (lu_state.get("lines", []) as Array).duplicate()
				_push_key(KEY_ENTER)
		elif bool(anim.call("is_waiting_for_confirm")):
			_push_key(KEY_ENTER)
	var snap: Dictionary = eng.call("get_ui_snapshot") as Dictionary
	var exp_res: Array = (snap.get("last_outcome", {}) as Dictionary).get("exp_results", []) as Array
	scene.free()
	if exp_res.is_empty() or not (exp_res[0] as Dictionary).has("stat_deltas") or not (exp_res[0] as Dictionary).has("new_stats"):
		return "BattleEngine snapshot last_outcome missing stat_deltas/new_stats: %s" % str(exp_res)
	if not p1_rect_ok or not p2_rect_ok or not saw_p1 or not saw_p2:
		return "LevelUpBox (864,417,96,105) failed: p1_rect=%s p2_rect=%s p1=%s p2=%s" % [str(p1_rect_ok), str(p2_rect_ok), str(saw_p1), str(saw_p2)]
	if p1_lines.size() != 6 or not str(p1_lines[0]).contains("+") or p2_lines.size() != 6 or str(p2_lines[0]).contains("+"):
		return "B_WIN_LEVEL_UP_BOX page content mismatch: p1=%s p2=%s" % [str(p1_lines), str(p2_lines)]
	return ""


func _case_headless_skip_parity_and_input_lock() -> String:
	if not ResourceLoader.exists(ANIMATOR_SCRIPT_PATH): return "missing %s" % ANIMATOR_SCRIPT_PATH
	_sp_ovr = {
		607: {"hp": 110, "atk": 65, "def": 70, "spa": 85, "spd": 70, "spe": 90, "types": ["fire"]},
		708: {"hp": 110, "atk": 65, "def": 70, "spa": 70, "spd": 70, "spe": 60, "types": ["grass"]},
		92: {"hp": 130, "atk": 50, "def": 70, "spa": 50, "spd": 70, "spe": 40, "types": ["normal"]},
	}
	var run_battle := func(anim_on: bool) -> Dictionary:
		var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0})
		var eng: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		eng.call("start_wild_battle", [_make_mon("par_p0", 607, 18, [52, 45]), _make_mon("par_p1", 708, 18, [33])], _make_mon("par_w0", 92, 16, [33]), {"field_effects_enabled": 0}, {"seed": 12803, "read_only_preview": true})
		var scene: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(scene)
		scene.call("set_animations_enabled", anim_on)
		scene.call("start_with_engine", eng, null, true, true)
		var anim: RefCounted = scene.call("get_animator") as RefCounted
		var drain := func():
			if anim_on:
				for _k in range(1000):
					if not bool(scene.call("is_animating")): break
					scene.call("step_anim_frame")
					if bool(anim.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
			else:
				for _k in range(20):
					if not bool((scene.call("get_submenus_state") as Dictionary).get("dialogue_open", false)): break
					_push_key(KEY_ENTER)
		var locked_ok := true
		if anim_on:
			# Verify menu stays hidden & input is locked while intro animates
			if bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)): locked_ok = false
		drain.call()
		for ch in ["move 2", "move 1", "switch 2", "move 1"]:
			if bool(eng.call("is_ended")): break
			scene.call("_submit_choice", ch)
			if anim_on and bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)): locked_ok = false
			drain.call()
		var out := {
			"msgs": (scene.call("get_recorded_messages") as Array).duplicate(),
			"events": (scene.call("get_recorded_events") as Array).duplicate(true),
			"snap": eng.call("get_ui_snapshot"), "locked_ok": locked_ok,
		}
		scene.free(); return out
	var a: Dictionary = run_battle.call(true)
	var b: Dictionary = run_battle.call(false)
	if not bool(a["locked_ok"]): return "BattleScene unlocked menu prematurely during animation"
	if str(a["msgs"]) != str(b["msgs"]): return "animated vs skipped messages diverged:\nA=%s\nB=%s" % [str(a["msgs"]), str(b["msgs"])]
	if str(a["events"]) != str(b["events"]): return "animated vs skipped events diverged"
	return ""


static func _lowest_opaque_row(img: Image) -> int:
	for y in range(img.get_height() - 1, -1, -1):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.0:
				return y
	return -1


static func _pack_lz77_literals(raw: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	var n := raw.size()
	out.append(0x10)
	out.append(n & 0xFF)
	out.append((n >> 8) & 0xFF)
	out.append((n >> 16) & 0xFF)
	var pos := 0
	while pos < n:
		out.append(0x00)
		var end_pos := mini(pos + 8, n)
		for k in range(pos, end_pos):
			out.append(raw[k])
		pos = end_pos
	while (out.size() & 3) != 0:
		out.append(0x00)
	return out


static func _write_u16_le(buf: PackedByteArray, off: int, val: int) -> void:
	buf[off] = val & 0xFF
	buf[off + 1] = (val >> 8) & 0xFF


static func _write_u32_le(buf: PackedByteArray, off: int, val: int) -> void:
	buf[off] = val & 0xFF
	buf[off + 1] = (val >> 8) & 0xFF
	buf[off + 2] = (val >> 16) & 0xFF
	buf[off + 3] = (val >> 24) & 0xFF


static func _count_files_in_dir(abs_dir: String) -> int:
	var d := DirAccess.open(abs_dir)
	if d == null:
		return 0
	var cnt := 0
	d.list_dir_begin()
	var fn := d.get_next()
	while not fn.is_empty():
		if fn != "." and fn != "..":
			cnt += 1
		fn = d.get_next()
	d.list_dir_end()
	return cnt


func _case_env_gated_anim_rom_extraction() -> String:
	if int(RomImporterRef.IMPORTER_VERSION) < 9: return "IMPORTER_VERSION expected >= 9, got %d" % int(RomImporterRef.IMPORTER_VERSION)
	var bu_scr: GDScript = EmeraldBattleUiRef
	if bu_scr.get("EXPECTED_ANIM_ASSETS") == null or int(bu_scr.get("EXPECTED_ANIM_ASSETS")) != 110:
		return "EmeraldBattleUi.EXPECTED_ANIM_ASSETS expected 110, got %s" % str(bu_scr.get("EXPECTED_ANIM_ASSETS"))
	if not bu_scr.has_method("build_required_anim_files"):
		return "EmeraldBattleUi missing build_required_anim_files"
	var req_anim: Array = bu_scr.get("REQUIRED_ANIM_FILES") as Array
	var built_anim: Array = bu_scr.call("build_required_anim_files", 93) as Array
	if req_anim.size() != 110 or req_anim != built_anim or not req_anim.has("trainer_front_000.png") or not req_anim.has("trainer_front_092.png"):
		return "EmeraldBattleUi.REQUIRED_ANIM_FILES mismatch (size=%d)" % req_anim.size()
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/emerald_battle_ui_map.json"))
	if not (cfg is Dictionary) or not (cfg as Dictionary).has("anim_assets"): return "emerald_battle_ui_map.json missing anim_assets"
	var tf_cfg: Dictionary = ((cfg as Dictionary)["anim_assets"] as Dictionary).get("trainer_fronts", {})
	if int(tf_cfg.get("table", 0)) != 3167828 or int(tf_cfg.get("palette_table", 0)) != 3168572 or int(tf_cfg.get("count", 0)) != 93:
		return "emerald_battle_ui_map.json trainer_fronts config mismatch: %s" % str(tf_cfg)
	var gba_env := OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	if gba_env.is_empty() or not FileAccess.file_exists(gba_env): print("SKIPPED Item 128/169 anim ROM extraction — TENTH_SPRING_ROM_GBA not set"); return ""
	var opened := GbaRomRef.open_rom(gba_env, false, true)
	if not bool(opened.get("ok", false)): return "failed to open GBA ROM"
	var abs_out := ProjectSettings.globalize_path(ROM_EXTRACT_CACHE)
	DataPackImporterRef._remove_dir_recursive(abs_out); DirAccess.make_dir_recursive_absolute(abs_out)
	var res: Dictionary = EmeraldBattleUiRef.extract_battle_ui(opened["rom"], abs_out)
	var abs_out2 := ProjectSettings.globalize_path(ROM_EXTRACT_CACHE_2)
	DataPackImporterRef._remove_dir_recursive(abs_out2); DirAccess.make_dir_recursive_absolute(abs_out2)
	var res2: Dictionary = EmeraldBattleUiRef.extract_battle_ui(opened["rom"], abs_out2)
	opened["rom"].close()
	if not bool(res.get("ok", false)) or int(res.get("anim_assets", 0)) != 110:
		return "extract_battle_ui anim_assets mismatch: %s" % str(res)
	if not bool(res2.get("ok", false)) or int(res2.get("anim_assets", 0)) != 110:
		return "extract_battle_ui run 2 anim_assets mismatch: %s" % str(res2)
	var dims := {"trainer_back_0.png": Vector2i(256, 64), "trainer_back_1.png": Vector2i(256, 64), "capture_star.png": Vector2i(24, 16), "stat_up.png": Vector2i(32, 32), "stat_down.png": Vector2i(32, 32)}
	for bi in range(12): dims["ball_%d.png" % bi] = Vector2i(48, 16)
	for fn in dims.keys():
		var p := abs_out.path_join("battle_ui/anim/" + str(fn)); var img := Image.new(); var ed: Vector2i = dims[fn]
		if not FileAccess.file_exists(p) or img.load_png_from_buffer(FileAccess.get_file_as_bytes(p)) != OK or img.get_width() != ed.x or img.get_height() != ed.y:
			return "bad extracted anim PNG '%s'" % str(fn)
	var s0 := FileAccess.get_sha256(abs_out.path_join("battle_ui/anim/trainer_back_0.png"))
	var s1 := FileAccess.get_sha256(abs_out.path_join("battle_ui/anim/trainer_back_1.png"))
	if s0 == s1: return "trainer_back_0.png and trainer_back_1.png must be distinct"
	var expected_rows := {0: 63, 3: 62, 9: 62, 20: 62}
	for ti in range(93):
		var tf_name := "trainer_front_%03d.png" % ti
		var p1 := abs_out.path_join("battle_ui/anim/" + tf_name)
		var p2 := abs_out2.path_join("battle_ui/anim/" + tf_name)
		if not FileAccess.file_exists(p1) or not FileAccess.file_exists(p2):
			return "missing extracted trainer front '%s'" % tf_name
		var h1 := FileAccess.get_sha256(p1)
		var h2 := FileAccess.get_sha256(p2)
		if h1.is_empty() or h1 != h2:
			return "R4 non-deterministic trainer front '%s': %s != %s" % [tf_name, h1, h2]
		var timg := Image.new()
		if timg.load_png_from_buffer(FileAccess.get_file_as_bytes(p1)) != OK or timg.get_width() != 64 or timg.get_height() != 64:
			return "bad extracted trainer front '%s' (expected 64x64)" % tf_name
		if expected_rows.has(ti):
			var low_row := _lowest_opaque_row(timg)
			if low_row != int(expected_rows[ti]):
				return "trainer_front_%03d.png lowest opaque row=%d, expected %d" % [ti, low_row, int(expected_rows[ti])]
	var r1_0 := FileAccess.get_sha256(abs_out.path_join("battle_ui/anim/trainer_front_000.png"))
	var r1_9 := FileAccess.get_sha256(abs_out.path_join("battle_ui/anim/trainer_front_009.png"))
	var r1_92 := FileAccess.get_sha256(abs_out.path_join("battle_ui/anim/trainer_front_092.png"))
	var r2_0 := FileAccess.get_sha256(abs_out2.path_join("battle_ui/anim/trainer_front_000.png"))
	var r2_9 := FileAccess.get_sha256(abs_out2.path_join("battle_ui/anim/trainer_front_009.png"))
	var r2_92 := FileAccess.get_sha256(abs_out2.path_join("battle_ui/anim/trainer_front_092.png"))
	print("TRAINER_FRONTS_R4_SHA256 run1=(0:%s,9:%s,92:%s) run2=(0:%s,9:%s,92:%s)" % [r1_0, r1_9, r1_92, r2_0, r2_9, r2_92])
	print("EMERALD_BATTLE_ANIM_ROM_OK anim=%d" % int(res["anim_assets"]))
	return ""


func _case_trainer_fronts_synthetic_validation() -> String:
	## Item 169 (F161): Pre-write validation of synthetic trainer front tables (ROM-free).
	## Verifies valid 0x800 and 0x1000 entries render 64x64 frame 0 with color 0 transparent,
	## and any bad tag, size, ROM pointer, or decompressed length fails cleanly writing 0 files.
	var bu_scr: GDScript = EmeraldBattleUiRef
	if not bu_scr.has_method("extract_trainer_fronts"):
		return "EmeraldBattleUi missing extract_trainer_fronts"
	var tiles_1f := PackedByteArray(); tiles_1f.resize(0x800); tiles_1f.fill(0)
	tiles_1f[0] = 0x10 # pixel (0,0)=0 (transparent), pixel (1,0)=1 (palette index 1)
	var tiles_2f := PackedByteArray(); tiles_2f.resize(0x1000); tiles_2f.fill(0)
	tiles_2f[0] = 0x20 # frame 0 pixel (1,0)=2
	tiles_2f[0x800] = 0x33 # frame 1 ignored
	var tiles_bad := PackedByteArray(); tiles_bad.resize(0x400); tiles_bad.fill(0)
	var pal_ok := PackedByteArray(); pal_ok.resize(0x20); pal_ok.fill(0)
	_write_u16_le(pal_ok, 0, 0x7FFF) # index 0 (transparent)
	_write_u16_le(pal_ok, 2, 0x001F) # index 1: pure red BGR555
	_write_u16_le(pal_ok, 4, 0x03E0) # index 2: pure green BGR555
	var pal_bad := PackedByteArray(); pal_bad.resize(0x10); pal_bad.fill(0)
	var lz_t1 := _pack_lz77_literals(tiles_1f)
	var lz_t2 := _pack_lz77_literals(tiles_2f)
	var lz_tbad := _pack_lz77_literals(tiles_bad)
	var lz_pok := _pack_lz77_literals(pal_ok)
	var lz_pbad := _pack_lz77_literals(pal_bad)

	var make_rom := func(sp_entries: Array, pal_entries: Array) -> Dictionary:
		var sp_tbl_off := 0x100
		var pal_tbl_off := 0x200
		var data_off := 0x300
		var blobs := PackedByteArray()
		var off_t1 := data_off + blobs.size(); blobs.append_array(lz_t1)
		var off_t2 := data_off + blobs.size(); blobs.append_array(lz_t2)
		var off_tbad := data_off + blobs.size(); blobs.append_array(lz_tbad)
		var off_pok := data_off + blobs.size(); blobs.append_array(lz_pok)
		var off_pbad := data_off + blobs.size(); blobs.append_array(lz_pbad)
		var buf := PackedByteArray(); buf.resize(data_off + blobs.size()); buf.fill(0)
		for bi in range(blobs.size()): buf[data_off + bi] = blobs[bi]
		var ptrs := {"t1": 0x08000000 + off_t1, "t2": 0x08000000 + off_t2, "tbad": 0x08000000 + off_tbad, "pok": 0x08000000 + off_pok, "pbad": 0x08000000 + off_pbad, "oob": 0x08000000 + buf.size() + 64, "low": 0x00000300}
		for i in range(sp_entries.size()):
			var e: Dictionary = sp_entries[i] as Dictionary
			var ptr_v: int = int(ptrs[str(e["ptr"])])
			_write_u32_le(buf, sp_tbl_off + i * 8, ptr_v)
			_write_u16_le(buf, sp_tbl_off + i * 8 + 4, int(e["size"]))
			_write_u16_le(buf, sp_tbl_off + i * 8 + 6, int(e["tag"]))
		for i in range(pal_entries.size()):
			var pe: Dictionary = pal_entries[i] as Dictionary
			var pptr_v: int = int(ptrs[str(pe["ptr"])])
			_write_u32_le(buf, pal_tbl_off + i * 8, pptr_v)
			_write_u16_le(buf, pal_tbl_off + i * 8 + 4, int(pe["tag"]))
			_write_u16_le(buf, pal_tbl_off + i * 8 + 6, 0)
		return {"rom": _SynthGbaRom.new(buf), "cfg": {"table": sp_tbl_off, "palette_table": pal_tbl_off, "count": sp_entries.size()}}

	var ok_pack: Dictionary = make_rom.call(
		[{"ptr": "t1", "size": 0x800, "tag": 0}, {"ptr": "t2", "size": 0x1000, "tag": 1}, {"ptr": "t1", "size": 0x1000, "tag": 2}],
		[{"ptr": "pok", "tag": 0}, {"ptr": "pok", "tag": 1}, {"ptr": "pok", "tag": 2}]
	)
	var ok_dir := ProjectSettings.globalize_path(TEST_ROOT + "/synth_tf_ok")
	DataPackImporterRef._remove_dir_recursive(ok_dir)
	var ok_res: Dictionary = bu_scr.call("extract_trainer_fronts", ok_pack["rom"], ok_pack["cfg"], ok_dir) as Dictionary
	if not bool(ok_res.get("ok", false)) or int(ok_res.get("count", 0)) != 3:
		return "synthetic valid trainer_fronts failed: %s" % str(ok_res)
	var img0 := Image.new(); var img1 := Image.new()
	if img0.load_png_from_buffer(FileAccess.get_file_as_bytes(ok_dir.path_join("trainer_front_000.png"))) != OK or img0.get_width() != 64 or img0.get_height() != 64:
		return "synthetic trainer_front_000.png invalid"
	if img1.load_png_from_buffer(FileAccess.get_file_as_bytes(ok_dir.path_join("trainer_front_001.png"))) != OK or img1.get_width() != 64 or img1.get_height() != 64:
		return "synthetic trainer_front_001.png invalid"
	if img0.get_pixel(0, 0).a != 0.0 or img0.get_pixel(1, 0).r8 < 240 or img0.get_pixel(1, 0).g8 > 8:
		return "synthetic trainer_front_000.png pixel/transparency mismatch: p0=%s p1=%s" % [str(img0.get_pixel(0, 0)), str(img0.get_pixel(1, 0))]
	if img1.get_pixel(0, 0).a != 0.0 or img1.get_pixel(1, 0).g8 < 240 or img1.get_pixel(1, 0).r8 > 8:
		return "synthetic trainer_front_001.png (0x1000 2-frame) frame 0 mismatch: p1=%s" % str(img1.get_pixel(1, 0))

	# Every invalid case keeps entry 0 valid and breaks entry 1 -> MUST fail with reason and write 0 files!
	var bad_cases := [
		["bad_sprite_tag", [{"ptr": "t1", "size": 0x800, "tag": 0}, {"ptr": "t1", "size": 0x800, "tag": 99}], [{"ptr": "pok", "tag": 0}, {"ptr": "pok", "tag": 1}], "tag"],
		["bad_sprite_size", [{"ptr": "t1", "size": 0x800, "tag": 0}, {"ptr": "t1", "size": 0x400, "tag": 1}], [{"ptr": "pok", "tag": 0}, {"ptr": "pok", "tag": 1}], "size"],
		["bad_pal_tag", [{"ptr": "t1", "size": 0x800, "tag": 0}, {"ptr": "t1", "size": 0x800, "tag": 1}], [{"ptr": "pok", "tag": 0}, {"ptr": "pok", "tag": 7}], "tag"],
		["oob_sprite_ptr", [{"ptr": "t1", "size": 0x800, "tag": 0}, {"ptr": "oob", "size": 0x800, "tag": 1}], [{"ptr": "pok", "tag": 0}, {"ptr": "pok", "tag": 1}], "bounds"],
		["low_sprite_ptr", [{"ptr": "t1", "size": 0x800, "tag": 0}, {"ptr": "low", "size": 0x800, "tag": 1}], [{"ptr": "pok", "tag": 0}, {"ptr": "pok", "tag": 1}], "bounds"],
		["bad_decomp_tiles", [{"ptr": "t1", "size": 0x800, "tag": 0}, {"ptr": "tbad", "size": 0x800, "tag": 1}], [{"ptr": "pok", "tag": 0}, {"ptr": "pok", "tag": 1}], "decompressed"],
		["bad_decomp_exceeds", [{"ptr": "t1", "size": 0x800, "tag": 0}, {"ptr": "t2", "size": 0x800, "tag": 1}], [{"ptr": "pok", "tag": 0}, {"ptr": "pok", "tag": 1}], "decompressed"],
		["bad_decomp_pal", [{"ptr": "t1", "size": 0x800, "tag": 0}, {"ptr": "t1", "size": 0x800, "tag": 1}], [{"ptr": "pok", "tag": 0}, {"ptr": "pbad", "tag": 1}], "decompressed"],
	]
	for bc in bad_cases:
		var lbl := str(bc[0]); var bp: Dictionary = make_rom.call(bc[1] as Array, bc[2] as Array)
		var bdir := ProjectSettings.globalize_path(TEST_ROOT + "/synth_tf_" + lbl)
		DataPackImporterRef._remove_dir_recursive(bdir)
		var bres: Dictionary = bu_scr.call("extract_trainer_fronts", bp["rom"], bp["cfg"], bdir) as Dictionary
		var written := _count_files_in_dir(bdir)
		if bool(bres.get("ok", true)) or not str(bres.get("error", "")).to_lower().contains(str(bc[3])) or written != 0:
			return "synthetic negative case '%s' failed: res=%s written=%d" % [lbl, str(bres), written]
	return ""


func _case_trainer_intro_geometry_and_texture() -> String:
	## Item 169 (F161 — falsifying case): Theo Vasquez's trainer intro uses EnemyTrainerSprite
	## at size (64, 64), scale (0.75, 0.75), rest (152, 24) (global Rect2(608, 96, 192, 192)),
	## sliding in from (-88, 24) and out toward (252, 24). With real ROM, texture is trainer_front_009.png.
	var qdoc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/washington-dc/main_dupont_circle.json"))
	if not (qdoc is Dictionary): return "failed to load main_dupont_circle.json"
	var step0: Dictionary = ((qdoc as Dictionary).get("steps", []) as Array)[0] as Dictionary
	var theo_pic: int = int(step0.get("trainer_pic", -1))
	_sp_ovr = {
		607: {"hp": 100, "atk": 60, "def": 60, "spa": 80, "spd": 60, "spe": 80, "types": ["fire"]},
		396: {"hp": 70, "atk": 55, "def": 45, "spa": 40, "spd": 45, "spe": 60, "types": ["normal", "flying"]},
		506: {"hp": 75, "atk": 60, "def": 55, "spa": 35, "spd": 55, "spe": 55, "types": ["normal"]},
	}
	var payload: Dictionary = TrainerBattleServiceRef.build_battle_payload(null, step0, {
		"cache_dir": EMPTY_CACHE_DIR, "no_rom": true, "zone": "residential",
		"species_lookup": Callable(self, "_synth_sp"), "move_lookup": Callable(self, "_synth_mv"),
	})
	var eopts: Dictionary = (payload.get("engine_opts", {}) as Dictionary).duplicate(true)
	eopts["seed"] = 16901; eopts["read_only_preview"] = true
	var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0})
	var eng: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	var start_r: Dictionary = eng.call("start_trainer_battle", [_make_mon("t169_p0", 607, 15, [52])], payload["enemy_instances"], {"field_effects_enabled": 0}, eopts)
	if not bool(start_r.get("ok", false)):
		return "start_trainer_battle failed: %s" % str(start_r)
	var snap0: Dictionary = eng.call("get_ui_snapshot") as Dictionary
	var sc: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(sc)
	sc.call("set_animations_enabled", true)
	sc.call("start_with_engine", eng, null, true, true)
	var anim: RefCounted = sc.call("get_animator") as RefCounted
	var ets := sc.get_node_or_null("EmeraldCanvas/EnemyTrainerSprite") as TextureRect
	var tbs := sc.get_node_or_null("EmeraldCanvas/TrainerBackSprite") as TextureRect
	if ets == null or tbs == null:
		sc.free(); return "missing EnemyTrainerSprite or TrainerBackSprite"
	var start_pos := ets.position
	for _f in range(24): sc.call("step_anim_frame")
	var pos_f24 := ets.position
	for _f in range(56): sc.call("step_anim_frame")
	var rest_gr := ets.get_global_rect()
	if not ets.visible or not ets.size.is_equal_approx(Vector2(64, 64)) or not ets.scale.is_equal_approx(Vector2(0.75, 0.75)) \
		or not ets.position.is_equal_approx(Vector2(152, 24)) or not _rect_exact(rest_gr, Rect2(608, 96, 192, 192)):
		var err1 := "post-slide EnemyTrainerSprite mismatch: vis=%s size=%s scale=%s pos=%s global=%s (expected true, (64,64), (0.75,0.75), (152,24), (608,96,192,192))" % [str(ets.visible), str(ets.size), str(ets.scale), str(ets.position), str(rest_gr)]
		sc.free(); return err1
	if not start_pos.is_equal_approx(Vector2(-88, 24)) or not pos_f24.is_equal_approx(Vector2(32, 24)):
		sc.free(); return "intro_slide trajectory mismatch: start=%s f24=%s (expected (-88,24), (32,24))" % [str(start_pos), str(pos_f24)]
	if theo_pic != 9 or int(payload.get("trainer_pic", -1)) != 9 or int(eopts.get("trainer_pic", -1)) != 9 or int(snap0.get("trainer_pic", -1)) != 9:
		sc.free(); return "trainer_pic=9 plumbing mismatch: step=%d payload=%s eopts=%s snap=%s" % [theo_pic, str(payload.get("trainer_pic", -1)), str(eopts.get("trainer_pic", -1)), str(snap0.get("trainer_pic", -1))]
	if ets.texture == null or ets.texture.get_width() != 64 or ets.texture.get_height() != 64:
		sc.free(); return "no-ROM EnemyTrainerSprite fallback texture must be 64x64"
	if not tbs.position.is_equal_approx(Vector2(40, 82)) or not tbs.size.is_equal_approx(Vector2(64, 64)) or not tbs.scale.is_equal_approx(Vector2.ONE):
		sc.free(); return "TrainerBackSprite geometry unexpectedly changed"
	# Advance past intro message into trainer_sendout slide-out (152 -> 252 at y=24)
	var guard := 0
	while str(anim.call("get_current_step_type")) != "trainer_sendout" and guard < 400:
		guard += 1; sc.call("step_anim_frame")
		if bool(anim.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	if str(anim.call("get_current_step_type")) != "trainer_sendout" or not ets.position.is_equal_approx(Vector2(152, 24)):
		var ep := ets.position; sc.free(); return "trainer_sendout start mismatch: step=%s pos=%s" % [str(anim.call("get_current_step_type")), str(ep)]
	for _f in range(6): sc.call("step_anim_frame")
	if not ets.position.is_equal_approx(Vector2(202, 24)):
		var ep6 := ets.position; sc.free(); return "trainer_sendout f6 pos=%s != (202, 24)" % str(ep6)
	for _f in range(6): sc.call("step_anim_frame")
	if ets.visible:
		sc.free(); return "trainer_sendout f12 EnemyTrainerSprite should be hidden"
	anim.call("reset")
	if ets.visible or not ets.position.is_equal_approx(Vector2(152, 24)) or not ets.scale.is_equal_approx(Vector2(0.75, 0.75)):
		sc.free(); return "reset() did not place EnemyTrainerSprite hidden at (152, 24) scale (0.75, 0.75)"
	sc.free()

	# With real GBA ROM: confirm EnemyTrainerSprite uses exact trainer_front_009.png (and pic 0 uses 000.png!)
	var gba_env := OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	if gba_env.is_empty() or not FileAccess.file_exists(gba_env):
		return ""
	var abs_geo := ProjectSettings.globalize_path(ROM_GEO_CACHE)
	DataPackImporterRef._remove_dir_recursive(abs_geo); DirAccess.make_dir_recursive_absolute(abs_geo)
	var opened := GbaRomRef.open_rom(gba_env, false, true)
	if not bool(opened.get("ok", false)): return "failed to open GBA ROM for geometry test"
	var ext_r: Dictionary = EmeraldBattleUiRef.extract_battle_ui(opened["rom"], abs_geo); opened["rom"].close()
	if not bool(ext_r.get("ok", false)): return "extract_battle_ui failed in geometry test: %s" % str(ext_r)
	AssetDBRef.clear_memory_cache()
	var lincoln_doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/washington-dc/main_lincoln_memorial.json")) as Dictionary
	var lincoln_step2: Dictionary = ((lincoln_doc.get("steps", []) as Array)[2] as Dictionary) if ((lincoln_doc.get("steps", []) as Array).size() > 2) else {"npc_name": "Keeper Roscoe", "sprite": "hiker", "role": "talk", "trainer_pic": 0, "team": [{"dex": 307}]}
	# Both of these people have a picture of their own now, so the way back to Emerald's is tested with two in borrowed clothes (Decision 157).
	var old_elder := step0.duplicate(true); old_elder["sprite"] = "elder_man"
	var old_hiker := lincoln_step2.duplicate(true); old_hiker["sprite"] = "hiker"
	for pair in [[old_elder, 9, "trainer_front_009.png"], [old_hiker, 0, "trainer_front_000.png"]]:
		var pspec: Dictionary = pair[0] as Dictionary; var exp_pic: int = int(pair[1]); var exp_fn: String = str(pair[2])
		var rpay: Dictionary = TrainerBattleServiceRef.build_battle_payload(null, pspec, {
			"cache_dir": ROM_GEO_CACHE, "no_rom": false, "zone": "residential",
			"species_lookup": Callable(self, "_synth_sp"), "move_lookup": Callable(self, "_synth_mv"),
		})
		var ropts: Dictionary = (rpay["engine_opts"] as Dictionary).duplicate(true)
		ropts["seed"] = 16910 + exp_pic; ropts["read_only_preview"] = true
		var reng: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol, ROM_GEO_CACHE, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		reng.call("start_trainer_battle", [_make_mon("t169_rp_%d" % exp_pic, 607, 15, [52])], rpay["enemy_instances"], {"field_effects_enabled": 0}, ropts)
		var rsc: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(rsc)
		rsc.call("set_animations_enabled", true)
		rsc.call("start_with_engine", reng, null, true, false)
		for _f in range(80): rsc.call("step_anim_frame")
		var rets := rsc.get_node("EmeraldCanvas/EnemyTrainerSprite") as TextureRect
		var exp_tex := AssetDBRef.battle_ui_texture("anim/" + exp_fn, ROM_GEO_CACHE, false)
		var disk_img := Image.new()
		var disk_ok := disk_img.load_png_from_buffer(FileAccess.get_file_as_bytes(abs_geo.path_join("battle_ui/anim/" + exp_fn))) == OK
		if disk_ok: disk_img.convert(Image.FORMAT_RGBA8)
		var got_bytes := rets.texture.get_image().get_data() if rets.texture != null else PackedByteArray()
		var geom_ok := rets.visible and rets.size.is_equal_approx(Vector2(64, 64)) and rets.scale.is_equal_approx(Vector2(0.75, 0.75)) \
			and rets.position.is_equal_approx(Vector2(152, 24)) and _rect_exact(rets.get_global_rect(), Rect2(608, 96, 192, 192))
		var tex_ok := exp_tex != null and rets.texture == exp_tex and disk_ok and got_bytes == disk_img.get_data()
		rsc.free()
		if not geom_ok or not tex_ok:
			return "ROM trainer pic %d (%s) check failed: geom_ok=%s tex_ok=%s" % [exp_pic, exp_fn, str(geom_ok), str(tex_ok)]
	print("TRAINER_INTRO_GEOMETRY_ROM_OK pic9=trainer_front_009.png pic0=trainer_front_000.png")
	return ""


func _case_f145_catch_enemy_visibility() -> String:
	## Item 150 (M211 / F145): Wild foe stays visible through _submit_choice, "You threw...",
	## throw arc, and absorb shrink (af 1..38), hides from af 39 through step end & final drain
	## on catch, and re-emerges at full x3 rest rect on breakout.
	if not ResourceLoader.exists(ANIMATOR_SCRIPT_PATH): return "missing %s" % ANIMATOR_SCRIPT_PATH
	var anim_scr: GDScript = load(ANIMATOR_SCRIPT_PATH) as GDScript
	var throw_f: int = int(anim_scr.get("CATCH_THROW_FRAMES"))
	var exp_a20_scale: float = 0.75 * (19.0 / 28.0)
	var exp_a20_px: float = 1368.0 / 7.0
	_sp_ovr = {
		328: {"hp": 80, "spe": 90, "types": ["ground"], "catch_rate": 255},
		327: {"hp": 80, "spe": 40, "types": ["normal"], "catch_rate": 45, "base_exp": 60},
	}
	var cases := [
		{
			"label": "caught_3_shakes",
			"expect_caught": true,
			"exp_shakes": 3,
			"exp_frames": 444,
			"seed": 15001,
			"draws": [
				{"d": "crit_capture", "v": 255},
				{"d": "catch_shake", "v": 0}, {"d": "catch_shake", "v": 0},
				{"d": "catch_shake", "v": 0}, {"d": "catch_shake", "v": 0},
			],
		},
		{
			"label": "breakout_2_shakes",
			"expect_caught": false,
			"exp_shakes": 2,
			"exp_frames": 332,
			"seed": 15002,
			"draws": [
				{"d": "crit_capture", "v": 255},
				{"d": "catch_shake", "v": 0}, {"d": "catch_shake", "v": 0},
				{"d": "catch_shake", "v": 65535},
			],
		},
	]
	for tc in cases:
		var label := str(tc["label"])
		var expect_caught := bool(tc["expect_caught"])
		var rng_seq: RefCounted = BattleRandomRef.create_sequence(tc["draws"] as Array)
		var eng: RefCounted = (load(ENGINE_PATH) as GDScript).new(rng_seq, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		eng.call("start_wild_battle", [_make_mon("f145_p", 328, 20, [33], {"gender": 1})], _make_mon("f145_w", 327, 20, [150], {"gender": 1}), {"field_effects_enabled": 0}, {"seed": int(tc["seed"]), "bag_items": {4: 5}, "read_only_preview": true})
		var scene: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(scene)
		scene.call("set_animations_enabled", true)
		scene.call("start_with_engine", eng, null, true, true)
		var anim: RefCounted = scene.call("get_animator") as RefCounted
		for _i in range(500):
			if not bool(scene.call("is_animating")): break
			scene.call("step_anim_frame")
			if bool(anim.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
		if bool(scene.call("is_animating")):
			scene.free(); return "F145 (%s): intro did not finish within 500f" % label
		var es := scene.get_node("EmeraldCanvas/EnemySprite") as TextureRect
		var rest_rect := es.get_global_rect()
		if not es.visible or not es.scale.is_equal_approx(Vector2(0.75, 0.75)) or not _rect_exact(Rect2(Vector2.ZERO, rest_rect.size), Rect2(0, 0, 288, 288)):
			var rv := es.visible; var rs := es.scale; scene.free()
			return "F145 (%s): unexpected pre-throw rest state vis=%s scale=%s rect=%s" % [label, str(rv), str(rs), str(rest_rect)]
		var cues: Array[String] = []
		scene.connect("anim_cue", func(cn: String, _p: Dictionary): cues.append(cn))
		var res: Dictionary = scene.call("_submit_choice", "ball 4") as Dictionary
		if not bool(res.get("ok", false)) or bool(res.get("ended", false)) != expect_caught or str(res.get("end_reason", "")) != ("caught" if expect_caught else ""):
			scene.free(); return "F145 (%s): unexpected _submit_choice result=%s" % [label, str(res)]
		# 1. Right after _submit_choice returns, foe MUST still be visible (F145 falsifier check).
		if not es.visible:
			scene.free(); return "F145 (%s): EnemySprite hidden right after _submit_choice" % label
		# 2. Every frame of "You threw..." message: foe MUST stay visible.
		var tw_txt := str(anim.get("_tw_text"))
		if str(anim.call("get_current_step_type")) != "message" or not tw_txt.begins_with("You threw"):
			var st0 := str(anim.call("get_current_step_type")); scene.free()
			return "F145 (%s): expected 'You threw...' message step, got step=%s text='%s'" % [label, st0, tw_txt]
		var exp_threw_f := tw_txt.length() * 1 + 8
		var threw_f := 0
		while str(anim.call("get_current_step_type")) == "message" and threw_f < 300:
			scene.call("step_anim_frame"); threw_f += 1
			if not es.visible:
				scene.free(); return "F145 (%s): EnemySprite hidden during 'You threw...' at f=%d" % [label, threw_f]
		if threw_f != exp_threw_f or str(anim.call("get_current_step_type")) != "catch":
			var st1 := str(anim.call("get_current_step_type")); scene.free()
			return "F145 (%s): expected catch step after %df, got %df step=%s" % [label, exp_threw_f, threw_f, st1]
		# 3. Catch step: f1 rest x3, absorb f20 smaller, absorb f39..end hidden (or until breakout).
		var cf := 0; var saw_f1 := false; var saw_a20 := false
		while str(anim.call("get_current_step_type")) == "catch" and cf < 600:
			scene.call("step_anim_frame"); cf += 1
			if cf == 1:
				saw_f1 = true
				var gr1 := es.get_global_rect()
				if not es.visible or not es.scale.is_equal_approx(Vector2(0.75, 0.75)) or not _rect_exact(gr1, rest_rect):
					var v1 := es.visible; var s1 := es.scale; scene.free()
					return "F145 (%s): catch f1 mismatch vis=%s scale=%s rect=%s rest=%s" % [label, str(v1), str(s1), str(gr1), str(rest_rect)]
			elif cf < throw_f + 39:
				if not es.visible:
					scene.free(); return "F145 (%s): EnemySprite hidden early at catch f=%d" % [label, cf]
				if cf == throw_f + 20:
					saw_a20 = true
					var gr20 := es.get_global_rect()
					if gr20.size.x >= rest_rect.size.x or gr20.size.y >= rest_rect.size.y \
						or absf(es.scale.x - exp_a20_scale) > 0.001 or absf(es.scale.y - exp_a20_scale) > 0.001 \
						or absf(gr20.size.x - exp_a20_px) > 0.15 or absf(gr20.size.y - exp_a20_px) > 0.15:
						var s20 := es.scale; scene.free()
						return "F145 (%s): absorb f20 mismatch scale=%s rect=%s rest=%s" % [label, str(s20), str(gr20), str(rest_rect)]
			elif expect_caught or cf <= 316:
				if es.visible:
					scene.free(); return "F145 (%s): EnemySprite visible after absorb f39 at catch f=%d" % [label, cf]
		if not saw_f1 or not saw_a20 or cf != int(tc["exp_frames"]) or cues.count("ball_shake") != int(tc["exp_shakes"]):
			scene.free(); return "F145 (%s): catch timing mismatch f=%d (exp %d) shakes=%d saw_f1=%s saw_a20=%s" % [label, cf, int(tc["exp_frames"]), cues.count("ball_shake"), str(saw_f1), str(saw_a20)]
		if expect_caught:
			if not cues.has("ball_click") or es.visible:
				var vc := es.visible; scene.free(); return "F145 (%s): expected ball_click & hidden at step end, vis=%s cues=%s" % [label, str(vc), str(cues)]
		else:
			var gr_bo := es.get_global_rect()
			if not cues.has("ball_breakout") or not es.visible or not es.scale.is_equal_approx(Vector2(0.75, 0.75)) or not _rect_exact(gr_bo, rest_rect):
				var vb := es.visible; var sb := es.scale; scene.free()
				return "F145 (%s): breakout mismatch vis=%s scale=%s rect=%s rest=%s cues=%s" % [label, str(vb), str(sb), str(gr_bo), str(rest_rect), str(cues)]
		# 4. Drain remaining queue -> _on_anim_queue_drained -> _refresh_from_engine(false) (final_state=true).
		for _i in range(1200):
			if not bool(anim.call("is_busy")): break
			scene.call("step_anim_frame")
			if expect_caught and es.visible:
				scene.free(); return "F145 (%s): EnemySprite became visible during post-catch messages" % label
			if bool(anim.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
		if bool(anim.call("is_busy")):
			scene.free(); return "F145 (%s): animator queue did not drain" % label
		if expect_caught:
			if es.visible: scene.free(); return "F145 (%s): EnemySprite visible after queue drain" % label
		else:
			var gr_d := es.get_global_rect()
			if not es.visible or not es.scale.is_equal_approx(Vector2(0.75, 0.75)) or not _rect_exact(gr_d, rest_rect):
				var vd := es.visible; var sd := es.scale; scene.free()
				return "F145 (%s): post-drain breakout mismatch vis=%s scale=%s rect=%s rest=%s" % [label, str(vd), str(sd), str(gr_d), str(rest_rect)]
		for _i in range(100):
			if not bool(scene.call("is_animating")): break
			scene.call("step_anim_frame")
		if expect_caught and es.visible:
			scene.free(); return "F145 (%s): EnemySprite visible after end fade" % label
		var lo: Array = rng_seq.call("leftover_draws") as Array
		var uf: Array = rng_seq.get("unforced_draws") as Array
		scene.free()
		if not lo.is_empty() or not uf.is_empty():
			return "F145 (%s): RNG sequence mismatch leftover=%s unforced=%s" % [label, str(lo), str(uf)]

	# 5. Direct guard check in _init_step("catch"): pre-hidden EnemySprite must become visible on throw setup.
	var g_scene: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(g_scene)
	g_scene.call("set_animations_enabled", true)
	var g_anim: RefCounted = g_scene.call("get_animator") as RefCounted
	var g_es := g_scene.get_node("EmeraldCanvas/EnemySprite") as TextureRect
	g_es.visible = false
	g_anim.call("enqueue_step", {"type": "catch", "item_id": 4, "shakes": 3, "caught": true, "enemy_dex": 327})
	var vis_setup := g_es.visible
	g_anim.call("step_frame")
	var vis_f1 := g_es.visible
	g_scene.free()
	if not vis_setup or not vis_f1:
		return "F145 (catch_setup_guard): pre-hidden EnemySprite stayed hidden setup=%s f1=%s" % [str(vis_setup), str(vis_f1)]
	return ""


func _case_f151_fainted_healthbox_hide_and_restore() -> String:
	## Item 154 (M215 / F151): fainted Pokemon's healthbox hides on faint's last frame, stays
	## hidden through "fainted", EXP, and post-drain refresh; player bar returns on next send-out
	## burst end at (784, 528); 2-foe opponent shows EnemyHealthbox with new name on apply_card.
	if not ResourceLoader.exists(ANIMATOR_SCRIPT_PATH): return "missing %s" % ANIMATOR_SCRIPT_PATH
	var anim_scr: GDScript = load(ANIMATOR_SCRIPT_PATH) as GDScript
	var burst_end_f: int = int(anim_scr.get("SENDOUT_ARC_FRAMES")) + int(anim_scr.get("SENDOUT_BURST_FRAMES"))

	# 1. Wild foe faint: EnemyHealthbox.visible == false from faint last frame through "fainted", EXP & post-drain.
	_sp_ovr = {
		607: {"hp": 100, "atk": 70, "def": 80, "spa": 140, "spd": 80, "spe": 120, "types": ["fire"]},
		92: {"hp": 30, "atk": 40, "def": 30, "spa": 40, "spd": 30, "spe": 20, "types": ["ghost"], "base_exp": 120},
	}
	var pol1 := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0})
	var eng1: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol1, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	eng1.call("start_wild_battle", [_make_mon("f151_p1", 607, 30, [247])], _make_mon("f151_w1", 92, 10, [150]), {"field_effects_enabled": 0}, {"seed": 15411, "read_only_preview": true})
	var sc1: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(sc1)
	sc1.call("set_animations_enabled", true)
	sc1.call("start_with_engine", eng1, null, true, true)
	var anim1: RefCounted = sc1.call("get_animator") as RefCounted
	for _i in range(500):
		if not bool(sc1.call("is_animating")): break
		sc1.call("step_anim_frame")
		if bool(anim1.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	var ehb1 := sc1.get_node("EmeraldCanvas/EnemyHealthbox") as Control
	var phb1 := sc1.get_node("EmeraldCanvas/PlayerHealthbox") as Control
	if not ehb1.visible or not phb1.visible:
		sc1.free(); return "F151 (wild): expected both healthboxes visible after intro"
	sc1.call("_submit_choice", "move 1")
	var opp_faint_f := 0; var opp_faint_done := false; var saw_fainted_msg := false; var saw_exp := false
	for _i in range(1200):
		if not bool(anim1.call("is_busy")): break
		var prev_s := str(anim1.call("get_current_step_type"))
		sc1.call("step_anim_frame")
		if prev_s == "faint":
			opp_faint_f += 1
			if opp_faint_f < 16 and not ehb1.visible:
				sc1.free(); return "F151 (wild): EnemyHealthbox hid too early at faint f=%d" % opp_faint_f
			if opp_faint_f == 16:
				opp_faint_done = true
				if ehb1.visible:
					sc1.free(); return "F151 (wild): EnemyHealthbox still visible on faint last frame (f=16)"
		if opp_faint_done:
			if ehb1.visible:
				var cs := str(anim1.call("get_current_step_type"))
				sc1.free(); return "F151 (wild): EnemyHealthbox reappeared during step '%s'" % cs
			var cur_s := str(anim1.call("get_current_step_type"))
			var tw_t := str(anim1.get("_tw_text"))
			if cur_s == "message" and tw_t.contains("fainted"): saw_fainted_msg = true
			if cur_s == "exp_fill" or (cur_s == "message" and tw_t.contains("EXP")): saw_exp = true
		if bool(anim1.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	if opp_faint_f != 16 or not opp_faint_done or not saw_fainted_msg or not saw_exp or ehb1.visible or not phb1.visible:
		var ev := ehb1.visible; var pv := phb1.visible; sc1.free()
		return "F151 (wild): faint_f=%d done=%s fmsg=%s exp=%s ehb=%s phb=%s" % [opp_faint_f, str(opp_faint_done), str(saw_fainted_msg), str(saw_exp), str(ev), str(pv)]
	for _i in range(30):
		if not bool(sc1.call("is_animating")): break
		sc1.call("step_anim_frame")
	if ehb1.visible:
		sc1.free(); return "F151 (wild): EnemyHealthbox visible after end fade"
	sc1.free()

	# 2. Player faint w/ 2nd party mon: PlayerHealthbox.visible == false from faint end until next send-out burst ends, then true at (784, 528).
	_sp_ovr = {
		607: {"hp": 40, "atk": 40, "def": 30, "spa": 40, "spd": 30, "spe": 20, "types": ["normal"]},
		708: {"hp": 100, "atk": 70, "def": 80, "spa": 70, "spd": 80, "spe": 60, "types": ["grass"]},
		92: {"hp": 120, "atk": 140, "def": 80, "spa": 80, "spd": 80, "spe": 120, "types": ["normal"]},
	}
	var pol2 := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0})
	var eng2: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol2, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	var pp0 := _make_mon("f151_p2a", 607, 5, [150], {"current_hp": 1})
	var pp1 := _make_mon("f151_p2b", 708, 20, [33])
	var pw0 := _make_mon("f151_w2", 92, 30, [33])
	eng2.call("start_wild_battle", [pp0, pp1], pw0, {"field_effects_enabled": 0}, {"seed": 15412, "read_only_preview": true})
	var sc2: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(sc2)
	sc2.call("set_animations_enabled", true)
	sc2.call("start_with_engine", eng2, null, true, true)
	var anim2: RefCounted = sc2.call("get_animator") as RefCounted
	for _i in range(500):
		if not bool(sc2.call("is_animating")): break
		sc2.call("step_anim_frame")
		if bool(anim2.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	var ehb2 := sc2.get_node("EmeraldCanvas/EnemyHealthbox") as Control
	var phb2 := sc2.get_node("EmeraldCanvas/PlayerHealthbox") as Control
	sc2.call("_submit_choice", "move 1")
	var pl_faint_f := 0; var pl_faint_done := false; var saw_pl_fmsg := false
	for _i in range(1000):
		if not bool(anim2.call("is_busy")): break
		var prev_s := str(anim2.call("get_current_step_type"))
		sc2.call("step_anim_frame")
		if prev_s == "faint":
			pl_faint_f += 1
			if pl_faint_f < 13 and not phb2.visible:
				sc2.free(); return "F151 (player): PlayerHealthbox hid too early at faint f=%d" % pl_faint_f
			if pl_faint_f == 13:
				pl_faint_done = true
				if phb2.visible:
					sc2.free(); return "F151 (player): PlayerHealthbox still visible on faint last frame (f=13)"
		if pl_faint_done:
			if phb2.visible:
				sc2.free(); return "F151 (player): PlayerHealthbox visible after faint during '%s'" % str(anim2.call("get_current_step_type"))
			if str(anim2.call("get_current_step_type")) == "message" and str(anim2.get("_tw_text")).contains("fainted"):
				saw_pl_fmsg = true
		if bool(anim2.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	if pl_faint_f != 13 or not pl_faint_done or not saw_pl_fmsg or phb2.visible or not ehb2.visible \
		or not bool((sc2.call("get_submenus_state") as Dictionary).get("party_visible", false)):
		var pv2 := phb2.visible; sc2.free()
		return "F151 (player): post-faint mismatch f=%d done=%s fmsg=%s phb=%s" % [pl_faint_f, str(pl_faint_done), str(saw_pl_fmsg), str(pv2)]
	# Send out 2nd party mon: PlayerHealthbox stays false until burst ends (f=51), then true at (784, 528).
	sc2.call("_submit_choice", "switch 2")
	if phb2.visible:
		sc2.free(); return "F151 (player): PlayerHealthbox visible immediately after switch 2 submit"
	var sw_in_f := 0; var saw_burst_show := false
	for _i in range(600):
		if not bool(anim2.call("is_busy")): break
		var cur_s := str(anim2.call("get_current_step_type"))
		sc2.call("step_anim_frame")
		if cur_s == "message":
			if phb2.visible:
				sc2.free(); return "F151 (player): PlayerHealthbox visible during 'Go!...' send-out message"
		elif cur_s == "switch_in":
			sw_in_f += 1
			if sw_in_f < burst_end_f and phb2.visible:
				sc2.free(); return "F151 (player): PlayerHealthbox visible before burst end at sw_in f=%d" % sw_in_f
			if sw_in_f >= burst_end_f:
				if not phb2.visible:
					sc2.free(); return "F151 (player): PlayerHealthbox not visible after burst end at sw_in f=%d" % sw_in_f
				if sw_in_f == burst_end_f: saw_burst_show = true
		if bool(anim2.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	var phb2_rect := phb2.get_global_rect()
	var phb2_vis := phb2.visible
	sc2.free()
	if sw_in_f != 74 or not saw_burst_show or not phb2_vis or not _rect_exact(phb2_rect, Rect2(784, 528, 176, 50)):
		return "F151 (player): send-out restore mismatch sw_f=%d burst=%s vis=%s rect=%s" % [sw_in_f, str(saw_burst_show), str(phb2_vis), str(phb2_rect)]

	# 3. 2-foe opponent: after 1st foe faints (EnemyHealthbox hidden) and 2nd foe's apply_card runs,
	#    EnemyHealthbox.visible == true with the 2nd foe's new name rendered.
	var f151_cache := TEST_ROOT + "/f151_cache"
	var abs_f151 := ProjectSettings.globalize_path(f151_cache)
	DirAccess.make_dir_recursive_absolute(abs_f151.path_join("text/en"))
	var fh := FileAccess.open(abs_f151.path_join("text/en/species.json"), FileAccess.WRITE)
	fh.store_string(JSON.stringify({"92": "ALPHA", "708": "BRAVO", "607": "GAMMA"})); fh.close()
	AssetDBRef.clear_memory_cache()
	_sp_ovr = {
		607: {"hp": 120, "atk": 70, "def": 80, "spa": 140, "spd": 80, "spe": 120, "types": ["fire"]},
		92: {"hp": 30, "atk": 40, "def": 30, "spa": 40, "spd": 30, "spe": 20, "types": ["ghost"]},
		708: {"hp": 120, "atk": 60, "def": 80, "spa": 60, "spd": 80, "spe": 40, "types": ["grass"]},
	}
	var pol3 := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0})
	var eng3: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol3, f151_cache, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	var tp0 := _make_mon("f151_t_p0", 607, 40, [247], {"gender": 1})
	var te0 := _make_mon("f151_t_e0", 92, 5, [150], {"gender": 1})
	var te1 := _make_mon("f151_t_e1", 708, 12, [150], {"gender": 2})
	eng3.call("start_wild_battle", [tp0], te0, {"field_effects_enabled": 0}, {"seed": 15413, "read_only_preview": true})
	var bs3: Object = eng3.get("battle") as Object
	bs3.set("is_wild", false); bs3.set("can_flee", false)
	var ml := Callable(self, "_synth_mv")
	bs3.call("setup_sides", [tp0.call("to_battle_spec", ml, f151_cache)], [te0.call("to_battle_spec", ml, f151_cache), te1.call("to_battle_spec", ml, f151_cache)])
	var sc3: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(sc3)
	sc3.call("set_animations_enabled", true)
	sc3.call("start_with_engine", eng3, null, true, true)
	var anim3: RefCounted = sc3.call("get_animator") as RefCounted
	for _i in range(500):
		if not bool(sc3.call("is_animating")): break
		sc3.call("step_anim_frame")
		if bool(anim3.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	var ehb3 := sc3.get_node("EmeraldCanvas/EnemyHealthbox") as Control
	var name_box3 := ehb3.get_node("NameBox") as TextureRect
	if not ehb3.visible:
		sc3.free(); return "F151 (2-foe): EnemyHealthbox not visible after intro"
	var foe1_name_bytes: PackedByteArray = name_box3.texture.get_image().get_data()
	# Turn 1: KO foe 1 (#92 ALPHA) -> EnemyHealthbox hides and stays hidden post-drain.
	sc3.call("_submit_choice", "move 1")
	for _i in range(1000):
		if not bool(anim3.call("is_busy")): break
		sc3.call("step_anim_frame")
		if bool(anim3.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	if bool(eng3.call("is_ended")) or ehb3.visible or str((bs3.get("sides")[1] as Object).get("request_state")) != "switch":
		var ev3 := ehb3.visible; sc3.free()
		return "F151 (2-foe): expected foe 1 fainted with EnemyHealthbox hidden & foe switch requested, vis=%s" % str(ev3)
	# Foe 2 send-out: pass -> BattleAI switches to #708 BRAVO -> apply_card restores EnemyHealthbox with new name!
	sc3.call("_submit_choice", "pass")
	if ehb3.visible:
		sc3.free(); return "F151 (2-foe): EnemyHealthbox visible before foe 2 apply_card"
	for _i in range(600):
		if not bool(anim3.call("is_busy")): break
		var cur_s := str(anim3.call("get_current_step_type"))
		if cur_s == "message" and ehb3.visible:
			sc3.free(); return "F151 (2-foe): EnemyHealthbox visible during foe 2 send-out message"
		sc3.call("step_anim_frame")
		if bool(anim3.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	var snap3: Dictionary = eng3.call("get_ui_snapshot") as Dictionary
	var foe2_name := str((snap3.get("enemy", {}) as Dictionary).get("name", ""))
	var foe2_name_bytes: PackedByteArray = name_box3.texture.get_image().get_data()
	var exp_foe2_bytes: PackedByteArray = EmeraldFontRef.render_text_image("BRAVO♀", Color8(255, 255, 255, 255), Color8(40, 40, 56, 255), "normal", 0, 0, HORIZONTAL_ALIGNMENT_LEFT, f151_cache, true, true).get_data()
	if not ehb3.visible or not _rect_exact(ehb3.get_global_rect(), Rect2(0, 24, 176, 30)) \
		or foe2_name != "BRAVO" or foe2_name_bytes == foe1_name_bytes or foe2_name_bytes != exp_foe2_bytes:
		var ev3b := ehb3.visible; sc3.free()
		return "F151 (2-foe): after apply_card expected visible EnemyHealthbox with 'BRAVO', got vis=%s name='%s' changed=%s match=%s" % [str(ev3b), foe2_name, str(foe2_name_bytes != foe1_name_bytes), str(foe2_name_bytes == exp_foe2_bytes)]
	# Negative guards: _render_healthbox never shows a hidden bar; apply_card with fainted card stays hidden.
	ehb3.visible = false
	sc3.call("_render_healthbox", false, {"dex": 708, "gender": 2, "level": 12, "hp": 50, "max_hp": 50, "fainted": false})
	if ehb3.visible:
		sc3.free(); return "F151 (guard): _render_healthbox unexpectedly showed a hidden EnemyHealthbox"
	anim3.call("enqueue_step", {"type": "apply_card", "side": 1, "card": {"dex": 92, "gender": 1, "level": 5, "hp": 0, "max_hp": 30, "fainted": true}})
	if ehb3.visible:
		sc3.free(); return "F151 (guard): apply_card with fainted foe card showed EnemyHealthbox"
	sc3.free()
	return ""


func run_test() -> bool:
	var ok := true
	for row in [
		["transition_selection_and_exact_frames", Callable(self, "_case_transition_selection_and_exact_frames")],
		["battle_animations_exact_frame_timings", Callable(self, "_case_battle_animations_exact_frame_timings")],
		["exp_bar_and_two_page_level_up_box", Callable(self, "_case_exp_bar_and_two_page_level_up_box")],
		["headless_skip_parity_and_input_lock", Callable(self, "_case_headless_skip_parity_and_input_lock")],
		["env_gated_anim_rom_extraction", Callable(self, "_case_env_gated_anim_rom_extraction")],
		["trainer_fronts_synthetic_validation", Callable(self, "_case_trainer_fronts_synthetic_validation")],
		["trainer_intro_geometry_and_texture", Callable(self, "_case_trainer_intro_geometry_and_texture")],
		["f145_catch_enemy_visibility", Callable(self, "_case_f145_catch_enemy_visibility")],
		["f151_fainted_healthbox_hide_and_restore", Callable(self, "_case_f151_fainted_healthbox_hide_and_restore")],
	]:
		_sp_ovr.clear()
		var err := str((row[1] as Callable).call())
		if err != "": push_error("emerald_battle_anim_test [%s]: %s" % [str(row[0]), err]); ok = false
	_cleanup()
	return ok
