extends Node

## Item 129 (M190 — Decision 101): Move Effects for All 778 Moves Using Emerald Particle Graphics.
## Verifies: 778-move sweep & metadata consistency, 18 types x 5 kinds exact 60fps choreography & 0 leaks,
## timeline order (after move message, before hit blink) & headless skip parity, and BPEE particle extraction.

const AssetDBRef := preload("res://rom/asset_db.gd")
const RomImporterRef := preload("res://rom/importer.gd")
const EmeraldBattleUiRef := preload("res://rom/emerald_battle_ui.gd")
const GbaRomRef := preload("res://rom/gba_rom.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const GrowthRef := preload("res://creatures/growth.gd")

const MOVE_EFFECTS_CFG_PATH := "res://config/move_effects.json"
const BATTLE_UI_MAP_PATH := "res://config/emerald_battle_ui_map.json"
const MOVE_META_PATH := "res://config/battle_move_meta_gen8.json"
const MOVE_FX_SCRIPT_PATH := "res://ui/emerald_move_effects.gd"
const BATTLE_SCENE_PATH := "res://scenes/battle_scene.tscn"
const ENGINE_PATH := "res://battle/battle_engine.gd"
const TEST_ROOT := "user://test/item129_move_fx_test"
const EMPTY_CACHE_DIR := TEST_ROOT + "/empty_cache"
const ROM_EXTRACT_CACHE := TEST_ROOT + "/rom_extract"

const EXPECTED_PARTICLE_COUNT := 20
const VALID_TYPES := [
	"normal", "fighting", "flying", "poison", "ground", "rock",
	"bug", "ghost", "steel", "fire", "water", "grass",
	"electric", "psychic", "ice", "dragon", "dark", "fairy",
]
const EXPECTED_KIND_FRAMES: Dictionary = {
	"physical_contact": 36,
	"physical_range": 40,
	"special": 44,
	"status_target": 38,
	"status_user": 34,
}
const USER_STATUS_TARGETS := ["self", "allySide", "allyTeam", "allies", "adjacentAllyOrSelf", "adjacentAlly", "all"]
const SPECIAL_CONTACT_MOVE_IDS := [80, 376, 378, 447, 577, 611]


func _cleanup() -> void:
	AssetDBRef.clear_memory_cache()
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))


func _push_key(kc: Key) -> void:
	for pf in [true, false]:
		var ev := InputEventKey.new(); ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = pf; ev.echo = false
		Input.parse_input_event(ev); Input.flush_buffered_events()


func _synth_sp(dex: int) -> Dictionary:
	return {
		"dex": dex, "types": ["fire"] if dex == 607 else ["normal"], "abilities": [35],
		"base_stats": {"hp": 120, "atk": 65, "def": 70, "spa": 85, "spd": 70, "spe": 90 if dex == 607 else 40},
		"catch_rate": 190, "weight_hg": 500, "base_exp": 120,
		"growth_rate_id": GrowthRef.GROWTH_MEDIUM_SLOW, "gender_rate": 4, "base_happiness": 70, "ev_yield": {"spa": 1},
	}


func _synth_mv(mid: int) -> Dictionary:
	match mid:
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		45: return {"id": 45, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 100, "pp": 40, "priority": 0, "target": "allAdjacentFoes", "flags": ["protect"], "boosts": {"atk": -1}, "meta": {"crit_rate": 0}}
		52: return {"id": 52, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 40, "accuracy": 100, "pp": 25, "priority": 0, "target": "normal", "flags": ["protect"], "secondaries": [{"chance": 100, "status": 4}], "meta": {"crit_rate": 0}}
		150: return {"id": 150, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 30, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}


func _make_mon(uid: String, dex: int, lv: int, move_ids: Array[int]) -> RefCounted:
	var m: RefCounted = PokemonRef.new(); m.uid = uid; m.dex = dex; m.level = lv
	var ivs_a: Array[int] = [31, 31, 31, 31, 31, 31]; var evs_a: Array[int] = [0, 0, 0, 0, 0, 0]
	m.ivs = ivs_a; m.evs = evs_a; m.original_nature = 0; m.mint_nature = -1; m.ability_id = 35; m.ability_slot = 0
	m.gender = 1; m.stamina = 100; m.friendship = 70; m.held_item_id = 0; m.status = 0
	m.exp = GrowthRef.exp_for_level(GrowthRef.GROWTH_MEDIUM_SLOW, lv)
	var mvs: Array[Dictionary] = []
	for mid in move_ids:
		var mpp: int = int(_synth_mv(mid).get("pp", 15)); mvs.append({"move_id": mid, "pp": mpp, "pp_max": mpp})
	m.moves = mvs; m.recalc_stats(_synth_sp(dex)); m.current_hp = int(m.stats["hp"])
	return m


func _case_778_move_sweep_and_schema() -> String:
	if not FileAccess.file_exists(MOVE_EFFECTS_CFG_PATH):
		return "missing %s" % MOVE_EFFECTS_CFG_PATH
	var fx_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(MOVE_EFFECTS_CFG_PATH))
	if not (fx_doc is Dictionary) or not ((fx_doc as Dictionary).get("moves", null) is Dictionary):
		return "malformed %s" % MOVE_EFFECTS_CFG_PATH
	var fx_moves: Dictionary = (fx_doc as Dictionary)["moves"]
	var meta_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(MOVE_META_PATH))
	var ui_map: Variant = JSON.parse_string(FileAccess.get_file_as_string(BATTLE_UI_MAP_PATH))
	if not (meta_doc is Dictionary) or not (ui_map is Dictionary):
		return "failed to parse move meta or battle_ui_map"
	var meta_moves: Dictionary = (meta_doc as Dictionary).get("moves", {})
	var part_list: Variant = (ui_map as Dictionary).get("particles", null)
	if not (part_list is Array) or (part_list as Array).size() != EXPECTED_PARTICLE_COUNT:
		return "emerald_battle_ui_map.json expected %d particles, got %s" % [EXPECTED_PARTICLE_COUNT, str(part_list.size() if part_list is Array else -1)]
	var valid_particles := {}
	for pv in (part_list as Array):
		if pv is Dictionary: valid_particles[str((pv as Dictionary).get("id", ""))] = pv
	if valid_particles.size() != EXPECTED_PARTICLE_COUNT:
		return "duplicate particle ids in emerald_battle_ui_map.json"
	if meta_moves.size() != 778 or fx_moves.size() != 778:
		return "move count mismatch: meta=%d move_effects=%d (expected 778)" % [meta_moves.size(), fx_moves.size()]

	# Optional local data-pack cross-check (active whenever user://rom_cache/data/moves.json exists)
	var pack_moves: Dictionary = {}
	if FileAccess.file_exists(AssetDBRef.DEFAULT_CACHE_DIR.path_join("data/moves.json")):
		pack_moves = AssetDBRef._load_cached_json(AssetDBRef.DEFAULT_CACHE_DIR, "data/moves.json")

	var seen_types := {}; var seen_kinds := {}
	for mid_str in meta_moves.keys():
		if not fx_moves.has(mid_str) or not (fx_moves[mid_str] is Dictionary):
			return "move_effects.json missing move #%s" % str(mid_str)
		var entry: Dictionary = fx_moves[mid_str]
		var me: Dictionary = meta_moves[mid_str]
		var mid := int(mid_str)
		var tid := int(entry.get("type_id", -1))
		var kind := str(entry.get("kind", ""))
		var pkey := str(entry.get("particle", ""))
		if tid < 0 or tid >= 18: return "move #%s invalid type_id=%d" % [str(mid_str), tid]
		if not EXPECTED_KIND_FRAMES.has(kind): return "move #%s invalid kind='%s'" % [str(mid_str), kind]
		if not valid_particles.has(pkey): return "move #%s unknown particle '%s'" % [str(mid_str), pkey]

		var flags: Array = me.get("flags", []) if me.get("flags") is Array else []
		var tgt := str(me.get("target", "normal"))
		var has_contact := flags.has("contact")
		var is_sp_contact := SPECIAL_CONTACT_MOVE_IDS.has(mid)
		var is_user_tgt := USER_STATUS_TARGETS.has(tgt)

		if has_contact and not is_sp_contact and kind != "physical_contact":
			return "move #%s has contact flag in meta but kind='%s' (expected physical_contact)" % [str(mid_str), kind]
		if kind == "physical_contact" and not has_contact:
			return "move #%s kind=physical_contact without contact flag" % str(mid_str)
		if kind == "physical_range" and has_contact:
			return "move #%s kind=physical_range with contact flag" % str(mid_str)
		if kind == "status_user" and (not is_user_tgt or has_contact):
			return "move #%s kind=status_user inconsistent with target='%s'" % [str(mid_str), tgt]
		if kind == "status_target" and (is_user_tgt or has_contact):
			return "move #%s kind=status_target inconsistent with target='%s'" % [str(mid_str), tgt]

		if not pack_moves.is_empty() and pack_moves.has(mid_str):
			var pm: Dictionary = pack_moves[mid_str]
			var exp_tid := VALID_TYPES.find(str(pm.get("type", "")).to_lower())
			var dc := str(pm.get("damage_class", "")).to_lower()
			var exp_kind := ("status_user" if is_user_tgt else "status_target") if dc == "status" else ("special" if dc == "special" else ("physical_contact" if has_contact else "physical_range"))
			if tid != exp_tid or kind != exp_kind:
				return "move #%s pack mismatch: got (%d,%s) expected (%d,%s)" % [str(mid_str), tid, kind, exp_tid, exp_kind]

		seen_types[tid] = true; seen_kinds[kind] = true

	if seen_types.size() != 18 or seen_kinds.size() != 5:
		return "coverage incomplete: types=%d/18 kinds=%d/5" % [seen_types.size(), seen_kinds.size()]
	print("MOVE_EFFECTS_SWEEP_OK moves=%d types=%d kinds=%d particles=%d" % [fx_moves.size(), seen_types.size(), seen_kinds.size(), valid_particles.size()])
	return ""


func _case_18_types_by_5_kinds_playback_and_cleanup() -> String:
	if not ResourceLoader.exists(MOVE_FX_SCRIPT_PATH):
		return "missing %s" % MOVE_FX_SCRIPT_PATH
	var scene: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control
	add_child(scene)
	if not scene.has_method("get_move_effects"):
		scene.free(); return "BattleScene missing get_move_effects()"
	scene.call("set_animations_enabled", true)
	var fx: RefCounted = scene.call("get_move_effects") as RefCounted
	if fx == null: scene.free(); return "BattleScene.get_move_effects() returned null"
	var layer := scene.get_node_or_null("EmeraldCanvas/AnimFxLayer/MoveEffectLayer") as Control
	if layer == null: scene.free(); return "missing EmeraldCanvas/AnimFxLayer/MoveEffectLayer"

	var ps := scene.get_node("EmeraldCanvas/PlayerSprite") as Control
	var es := scene.get_node("EmeraldCanvas/EnemySprite") as Control
	var p_rest := ps.position; var e_rest := es.position

	var cues: Array[Dictionary] = []
	scene.connect("anim_cue", func(cn: String, payload: Dictionary):
		if cn == "move_effect": cues.append(payload)
	)
	var orphan_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var combos := 0
	for tid in range(18):
		for kind in EXPECTED_KIND_FRAMES.keys():
			var side := combos & 1
			var exp_f := int(EXPECTED_KIND_FRAMES[kind])
			cues.clear()
			var ev := {"k": "move", "move_id": 1, "side": side, "target_side": 1 - side, "override_type_id": tid, "override_kind": kind}
			var anim: RefCounted = scene.call("get_animator") as RefCounted
			anim.call("enqueue_step", {"type": "move_effect", "ev": ev})
			var frames := 0; var max_active := 0
			while bool(anim.call("is_busy")) and frames < 120:
				scene.call("step_anim_frame"); frames += 1
				max_active = maxi(max_active, int(fx.call("get_active_particle_count")))
			if frames != exp_f:
				scene.free(); return "type=%d kind=%s took %df, expected %df" % [tid, str(kind), frames, exp_f]
			if max_active <= 0:
				scene.free(); return "type=%d kind=%s produced 0 active particles" % [tid, str(kind)]
			if cues.size() != 1 or int(cues[0].get("type_id", -1)) != tid or str(cues[0].get("kind", "")) != str(kind):
				scene.free(); return "type=%d kind=%s anim_cue mismatch: %s" % [tid, str(kind), str(cues)]
			if bool(fx.call("is_playing")) or int(fx.call("get_active_particle_count")) != 0 or layer.get_child_count() != 0:
				scene.free(); return "type=%d kind=%s leaked state/children after finish" % [tid, str(kind)]
			if not ps.position.is_equal_approx(p_rest) or not es.position.is_equal_approx(e_rest):
				scene.free(); return "type=%d kind=%s did not restore battler sprite rest pos" % [tid, str(kind)]
			combos += 1

	var orphan_after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	scene.free()
	if orphan_after > orphan_before:
		return "orphan nodes increased during 90 move-effect playbacks: %d -> %d" % [orphan_before, orphan_after]
	print("MOVE_EFFECTS_COMBOS_OK combos=%d orphans_delta=%d" % [combos, orphan_after - orphan_before])
	return ""


func _case_timeline_order_and_headless_skip_parity() -> String:
	if not ResourceLoader.exists(MOVE_FX_SCRIPT_PATH):
		return "missing %s" % MOVE_FX_SCRIPT_PATH
	var run_turn := func(anim_on: bool) -> Dictionary:
		var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0})
		var eng: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		eng.call("start_wild_battle", [_make_mon("fx_p0", 607, 18, [33, 52, 45])], _make_mon("fx_w0", 92, 16, [150]), {"field_effects_enabled": 0}, {"seed": 12901, "read_only_preview": true})
		var scene: Control = (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control; add_child(scene)
		scene.call("set_animations_enabled", anim_on)
		var cue_seq: Array[String] = []
		scene.connect("anim_cue", func(cn: String, payload: Dictionary):
			if cn == "move_effect": cue_seq.append("move_effect:%d:%s" % [int(payload.get("move_id", 0)), str(payload.get("kind", ""))])
			elif cn == "hit": cue_seq.append("hit")
		)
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
		drain.call()
		var skip_ret := -1
		if not anim_on:
			skip_ret = int(scene.call("play_move_effect", {"k": "move", "move_id": 52, "side": 0, "target_side": 1}))
		for ch in ["move 1", "move 2", "move 3"]:
			if bool(eng.call("is_ended")): break
			scene.call("_submit_choice", ch)
			drain.call()
		var out := {
			"msgs": (scene.call("get_recorded_messages") as Array).duplicate(),
			"events": (scene.call("get_recorded_events") as Array).duplicate(true),
			"cues": cue_seq, "skip_ret": skip_ret,
		}
		scene.free(); return out

	var a: Dictionary = run_turn.call(true)
	var b: Dictionary = run_turn.call(false)
	if int(b["skip_ret"]) != 0 or not (b["cues"] as Array).is_empty():
		return "headless skip failed: skip_ret=%d cues=%s" % [int(b["skip_ret"]), str(b["cues"])]
	if str(a["msgs"]) != str(b["msgs"]) or str(a["events"]) != str(b["events"]):
		return "animated vs skipped parity diverged"
	var cues_a: Array = a["cues"]
	var i33 := cues_a.find("move_effect:33:physical_contact")
	var i52 := cues_a.find("move_effect:52:special")
	var i45 := cues_a.find("move_effect:45:status_target")
	if i33 < 0 or i52 < 0 or i45 < 0:
		return "missing move_effect cues in animated turn: %s" % str(cues_a)
	if i33 + 1 >= cues_a.size() or str(cues_a[i33 + 1]) != "hit" or i52 + 1 >= cues_a.size() or str(cues_a[i52 + 1]) != "hit":
		return "move_effect must fire strictly before hit_blink: %s" % str(cues_a)
	return ""


func _case_env_gated_particle_rom_extraction() -> String:
	if int(RomImporterRef.IMPORTER_VERSION) < 10:
		return "IMPORTER_VERSION expected >= 10, got %d" % int(RomImporterRef.IMPORTER_VERSION)
	var bu_scr: GDScript = EmeraldBattleUiRef
	if bu_scr.get("EXPECTED_PARTICLE_ASSETS") == null or int(bu_scr.get("EXPECTED_PARTICLE_ASSETS")) != EXPECTED_PARTICLE_COUNT:
		return "EmeraldBattleUi.EXPECTED_PARTICLE_ASSETS expected %d" % EXPECTED_PARTICLE_COUNT
	var gba_env := OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	if gba_env.is_empty() or not FileAccess.file_exists(gba_env):
		print("SKIPPED Item 129 particle ROM extraction — TENTH_SPRING_ROM_GBA not set")
		return ""
	var opened := GbaRomRef.open_rom(gba_env, false, true)
	if not bool(opened.get("ok", false)): return "failed to open GBA ROM"
	var abs_out := ProjectSettings.globalize_path(ROM_EXTRACT_CACHE)
	DataPackImporterRef._remove_dir_recursive(abs_out); DirAccess.make_dir_recursive_absolute(abs_out)
	var res: Dictionary = EmeraldBattleUiRef.extract_battle_ui(opened["rom"], abs_out); opened["rom"].close()
	if not bool(res.get("ok", false)) or int(res.get("particles", 0)) != EXPECTED_PARTICLE_COUNT:
		return "extract_battle_ui particles mismatch: %s" % str(res)
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BATTLE_UI_MAP_PATH))
	for pv in (cfg.get("particles", []) as Array):
		var pd: Dictionary = pv; var pid := str(pd["id"])
		var exp_w := int(pd["tw"]) * 8 * int(pd["frames"]); var exp_h := int(pd["th"]) * 8
		var fpath := abs_out.path_join("battle_ui/particles/%s.png" % pid)
		var img := Image.new()
		if not FileAccess.file_exists(fpath) or img.load_png_from_buffer(FileAccess.get_file_as_bytes(fpath)) != OK:
			return "missing/corrupt particle PNG '%s'" % pid
		if img.get_width() != exp_w or img.get_height() != exp_h:
			return "particle '%s' dims %dx%d != %dx%d" % [pid, img.get_width(), img.get_height(), exp_w, exp_h]
		var opaque := 0
		for y in range(img.get_height()):
			for x in range(img.get_width()):
				if img.get_pixel(x, y).a > 0.05: opaque += 1
		if opaque <= 0:
			return "particle '%s' has 0 opaque pixels" % pid
	print("EMERALD_MOVE_FX_ROM_OK particles=%d" % int(res["particles"]))
	return ""


func run_test() -> bool:
	var ok := true
	for row in [
		["778_move_sweep_and_schema", Callable(self, "_case_778_move_sweep_and_schema")],
		["18_types_by_5_kinds_playback_and_cleanup", Callable(self, "_case_18_types_by_5_kinds_playback_and_cleanup")],
		["timeline_order_and_headless_skip_parity", Callable(self, "_case_timeline_order_and_headless_skip_parity")],
		["env_gated_particle_rom_extraction", Callable(self, "_case_env_gated_particle_rom_extraction")],
	]:
		var err := str((row[1] as Callable).call())
		if err != "": push_error("emerald_move_effects_test [%s]: %s" % [str(row[0]), err]); ok = false
	_cleanup()
	return ok
