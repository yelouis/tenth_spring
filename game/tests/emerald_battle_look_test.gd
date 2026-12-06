extends Node

## Item 127a (M188 Part A — Decision 101): Emerald Battle Look (240x160 x4 -> 960x640),
## battle_ui ROM extraction, battle_backgrounds.json mapping, shared dialogue_box Emerald style,
## unlifted/unshrunk sprite feet placement, and F137 real-input keyboard checks.

const AssetDBRef := preload("res://rom/asset_db.gd")
const RomImporterRef := preload("res://rom/importer.gd")
const GbaRomRef := preload("res://rom/gba_rom.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const GrowthRef := preload("res://creatures/growth.gd")

const TEST_ROOT := "user://test/item127a_battle_look_test"
const EMPTY_CACHE_DIR := TEST_ROOT + "/empty_cache"
const SYNTH_CACHE_DIR := TEST_ROOT + "/synth_cache"
const ROM_EXTRACT_CACHE := TEST_ROOT + "/rom_extract_cache"

const EXPECTED_ZONE_BGS: Dictionary = {
	"parkland": "grass", "wilds": "long_grass", "waterfront": "sand",
	"residential": "plain", "downtown": "plain", "retail": "plain", "industrial": "plain", "institutional": "plain",
	"cemetery": "stadium_ghost", "ruins": "mountain", "hospital": "building",
}
const ALL_TERRAINS: Array[String] = [
	"grass", "long_grass", "sand", "underwater", "water", "pond", "mountain", "cave", "building", "plain", "stadium_ghost",
]

var _sp_ovr: Dictionary = {}

func _cleanup() -> void:
	AssetDBRef.clear_memory_cache()
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))

func _rect_exact(a: Rect2, b: Rect2) -> bool:
	return absf(a.position.x - b.position.x) <= 0.01 and absf(a.position.y - b.position.y) <= 0.01 and absf(a.size.x - b.size.x) <= 0.01 and absf(a.size.y - b.size.y) <= 0.01

func _vec_exact(a: Vector2, b: Vector2) -> bool: return absf(a.x - b.x) <= 0.01 and absf(a.y - b.y) <= 0.01

func _canvas_rect(node: Control, canvas: Control) -> Rect2:
	var pos := node.position; var cur := node.get_parent()
	while cur != null and cur != canvas:
		if cur is Control: pos += (cur as Control).position
		cur = cur.get_parent()
	return Rect2(pos, node.size)

func _push_key(kc: Key) -> void:
	for pf in [true, false]:
		var ev := InputEventKey.new(); ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = pf; ev.echo = false
		Input.parse_input_event(ev); Input.flush_buffered_events()

func _synth_sp(dex: int) -> Dictionary:
	var c: Dictionary = _sp_ovr.get(dex, {})
	var out := {"dex": int(c.get("dex", dex)), "types": c.get("types", ["normal"]), "abilities": c.get("abilities", [35]), "base_stats": {"hp": int(c.get("hp", 90)), "atk": int(c.get("atk", 70)), "def": int(c.get("def", 80)), "spa": int(c.get("spa", 70)), "spd": int(c.get("spd", 80)), "spe": int(c.get("spe", 70))}, "catch_rate": 190, "weight_hg": 500, "base_exp": 62, "growth_rate_id": GrowthRef.GROWTH_MEDIUM_SLOW, "gender_rate": 4, "base_happiness": 70, "ev_yield": {"spa": 1}}
	if c.has("mega_forms"): out["mega_forms"] = c["mega_forms"]
	return out

func _synth_mv(mid: int) -> Dictionary:
	if mid == 188: return {"id": 188, "effect_type": "Move", "type": "poison", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 10, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
	if mid == 247: return {"id": 247, "effect_type": "Move", "type": "ghost", "damage_class": "special", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
	return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}

func _make_mon(uid: String, dex: int, lv: int, move_ids: Array[int], opts: Dictionary = {}) -> RefCounted:
	var m: RefCounted = PokemonRef.new(); m.uid = uid; m.dex = dex; m.level = lv
	var ivs_a: Array[int] = [31, 31, 31, 31, 31, 31]; var evs_a: Array[int] = [0, 0, 0, 0, 0, 0]
	m.ivs = ivs_a; m.evs = evs_a; m.original_nature = 0; m.mint_nature = -1; m.ability_id = 35; m.ability_slot = 0
	m.gender = int(opts.get("gender", 1)); m.stamina = int(opts.get("stamina", 100)); m.friendship = 70
	m.held_item_id = int(opts.get("held_item_id", 0)); m.status = int(opts.get("status", 0)); m.exp = GrowthRef.exp_for_level(GrowthRef.GROWTH_MEDIUM_SLOW, lv)
	var mvs: Array[Dictionary] = []
	for mid in move_ids:
		var mpp: int = int(_synth_mv(mid).get("pp", 15)); mvs.append({"move_id": mid, "pp": mpp, "pp_max": mpp})
	m.moves = mvs; m.recalc_stats(_synth_sp(dex)); m.current_hp = int(opts.get("current_hp", int(m.stats["hp"])))
	return m


func _case_background_table_and_zone_mapping() -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/battle_backgrounds.json"))
	if not (parsed is Dictionary): return "missing/malformed battle_backgrounds.json"
	var doc: Dictionary = parsed
	if bool(doc.get("night_tint_enabled", true)) or str(doc.get("haunted_interior_background", "")) != "building":
		return "battle_backgrounds.json night_tint_enabled or haunted_interior_background mismatch"
	var zones_map: Dictionary = doc.get("zones", {}) if doc.get("zones") is Dictionary else {}
	if zones_map.size() != 11: return "expected 11 zone entries, got %d" % zones_map.size()
	var adb_scr: GDScript = AssetDBRef
	for zid in EXPECTED_ZONE_BGS.keys():
		var exp_bg := str(EXPECTED_ZONE_BGS[zid])
		if str(zones_map.get(zid, "")) != exp_bg: return "zone '%s' mapped to '%s', expected '%s'" % [zid, str(zones_map.get(zid, "")), exp_bg]
		if str(adb_scr.call("resolve_battle_background_id", zid, false)) != exp_bg or str(adb_scr.call("resolve_battle_background_id", zid, true)) != "building":
			return "AssetDB.resolve_battle_background_id mismatch for '%s'" % zid
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control; sv.add_child(scene)
	for zid in EXPECTED_ZONE_BGS.keys():
		scene.call("apply_zone_background", zid, false, false)
		var st: Dictionary = scene.call("get_submenus_state") as Dictionary
		if str(st.get("background_id", "")) != str(EXPECTED_ZONE_BGS[zid]) or bool(st.get("distortion_visible", true)):
			sv.free(); return "BattleScene zone '%s' bg mismatch: %s" % [zid, str(st)]
	scene.call("apply_zone_background", "parkland", true, true)
	var st_hd: Dictionary = scene.call("get_submenus_state") as Dictionary
	sv.free()
	return "" if (str(st_hd.get("background_id", "")) == "building" and bool(st_hd.get("distortion_visible", false))) else "haunted+distortion mismatch"


func _case_emerald_battle_canvas_pixel_exact_coords() -> String:
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control; sv.add_child(scene)
	var err := ""
	var canvas := scene.get_node_or_null("EmeraldCanvas") as Control
	if not _rect_exact(Rect2(scene.position, scene.size), Rect2(0, 0, 960, 640)) or canvas == null \
		or not _rect_exact(Rect2(canvas.position, canvas.size), Rect2(0, 0, 240, 160)) \
		or not _vec_exact(canvas.scale, Vector2(4.0, 4.0)) or canvas.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		err = "BattleScene 960x640 / EmeraldCanvas 240x160 x4 NEAREST check failed"
	var expected_rects: Dictionary = {
		"BackgroundLayer": Rect2(0, 0, 240, 112), "EnemyHealthbox": Rect2(12, 14, 128, 32), "EnemyHealthbox/NameBox": Rect2(20, 17, 56, 13), "EnemyHealthbox/LevelBox": Rect2(76, 17, 24, 13),
		"EnemyHealthbox/HpLabelTex": Rect2(36, 30, 16, 8), "EnemyHealthbox/HpBar": Rect2(52, 30, 48, 8), "EnemyHealthbox/CaughtBallIcon": Rect2(26, 30, 8, 8), "EnemyHealthbox/StatusIcon": Rect2(16, 30, 24, 8),
		"PlayerHealthbox": Rect2(126, 72, 128, 40), "PlayerHealthbox/NameBox": Rect2(142, 75, 56, 13), "PlayerHealthbox/LevelBox": Rect2(198, 75, 24, 13), "PlayerHealthbox/HpLabelTex": Rect2(158, 88, 16, 8),
		"PlayerHealthbox/HpBar": Rect2(174, 88, 48, 8), "PlayerHealthbox/HpNumbers": Rect2(186, 96, 36, 8), "PlayerHealthbox/StatusIcon": Rect2(142, 96, 24, 8), "PlayerHealthbox/ExpBar": Rect2(158, 104, 64, 8),
		"PlayerHealthbox/WearinessBar": Rect2(158, 109, 64, 3), "BottomBox": Rect2(0, 112, 240, 48), "BottomBox/MessagePanel/MsgWindow": Rect2(16, 120, 208, 32), "BottomBox/MainMenu/ActionPrompt": Rect2(14, 120, 104, 32),
		"BottomBox/MainMenu/ActionMenu": Rect2(136, 120, 96, 32), "BottomBox/FightMenu/MoveButton0": Rect2(16, 120, 64, 16), "BottomBox/FightMenu/MoveButton1": Rect2(88, 120, 64, 16), "BottomBox/FightMenu/MoveButton2": Rect2(16, 136, 64, 16),
		"BottomBox/FightMenu/MoveButton3": Rect2(88, 136, 64, 16), "BottomBox/FightMenu/PpLabel": Rect2(168, 120, 32, 16), "BottomBox/FightMenu/PpRemaining": Rect2(200, 120, 32, 16), "BottomBox/FightMenu/MoveTypeLabel": Rect2(168, 133, 64, 12), "BottomBox/FightMenu/MegaLine": Rect2(166, 143, 68, 10),
	}
	if err == "":
		for npath in expected_rects.keys():
			var nd := canvas.get_node_or_null(str(npath)) as Control
			if nd == null or not _rect_exact(_canvas_rect(nd, canvas), expected_rects[npath] as Rect2):
				err = "EmeraldCanvas/%s rect %s != expected %s" % [str(npath), str(_canvas_rect(nd, canvas)) if nd != null else "null", str(expected_rects[npath])]; break
	if err == "":
		var es := canvas.get_node_or_null("EnemySprite") as TextureRect; var ps := canvas.get_node_or_null("PlayerSprite") as TextureRect
		if es == null or ps == null or not _vec_exact(es.size, Vector2(96, 96)) or not _vec_exact(ps.size, Vector2(96, 96)) \
			or not _vec_exact(es.scale, Vector2.ONE) or not _vec_exact(ps.scale, Vector2.ONE) \
			or es.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST or ps.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST \
			or not es.self_modulate.is_equal_approx(Color.WHITE) or not ps.self_modulate.is_equal_approx(Color.WHITE):
			err = "battler sprites must stay 96x96 1:1 NEAREST un-recoloured"
		elif not _vec_exact(scene.call("compute_battler_sprite_origin", false, 65) as Vector2, Vector2(128, 6)) \
			or not _vec_exact(scene.call("compute_battler_sprite_origin", true, 65) as Vector2, Vector2(24, 46)) \
			or not _vec_exact(scene.call("compute_battler_sprite_origin", false, 95) as Vector2, Vector2(128, -24)) \
			or not _vec_exact(scene.call("compute_battler_sprite_origin", true, 95) as Vector2, Vector2(24, 16)):
			err = "feet placement vector mismatch"
	if err == "":
		for vec in [[53, 100, 25, "green"], [51, 100, 24, "yellow"], [21, 100, 10, "yellow"], [20, 100, 9, "red"], [1, 500, 1, "red"], [0, 100, 0, "empty"]]:
			var hp_info: Dictionary = scene.call("compute_hp_bar_metrics", int(vec[0]), int(vec[1])) as Dictionary
			if int(hp_info.get("pixels", -1)) != int(vec[2]) or str(hp_info.get("tier", "")) != str(vec[3]):
				err = "HP bar vector %d/%d mismatch: %s" % [int(vec[0]), int(vec[1]), str(hp_info)]; break
	sv.free()
	return err


func _case_f137_real_input_keyboard_and_mega() -> String:
	_sp_ovr = {
		94: {"hp": 120, "atk": 65, "def": 80, "spa": 110, "spd": 80, "spe": 90, "types": ["ghost", "poison"], "mega_forms": [{"pokemon_id": 10038, "form": "mega", "base_stats": {"hp": 120, "atk": 65, "def": 90, "spa": 140, "spd": 95, "spe": 120}, "types": ["ghost", "poison"], "ability_id": 23, "weight_hg": 405}]},
		10038: {"dex": 94, "hp": 120, "atk": 65, "def": 90, "spa": 140, "spd": 95, "spe": 120, "types": ["ghost", "poison"]},
		607: {"hp": 90, "types": ["ghost", "fire"]}, 92: {"hp": 120, "types": ["ghost", "poison"]},
	}
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control; add_child(scene)
	var eng: RefCounted = (load("res://battle/battle_engine.gd") as GDScript).new(null, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	eng.call("start_wild_battle", [_make_mon("e127_p0", 94, 36, [247, 188, 33], {"held_item_id": 695, "stamina": 30}), _make_mon("e127_p1", 607, 10, [33])], _make_mon("e127_w0", 92, 10, [33], {"status": 5}), {"difficulty": "standard", "has_keystone": 1, "field_effects_enabled": 1}, {"zone": "cemetery", "seed": 12701, "bag_items": {4: 5}, "read_only_preview": true, "enemy_caught": true})
	scene.call("start_with_engine", eng, null, true, true)
	for kc in [KEY_ENTER, KEY_SPACE, KEY_Z, KEY_ENTER]:
		if not bool((scene.call("get_submenus_state") as Dictionary).get("dialogue_open", false)): break
		_push_key(kc)
	var canvas := scene.get_node("EmeraldCanvas") as Control
	var a_cur := canvas.get_node_or_null("BottomBox/MainMenu/ActionCursor") as Control
	if not bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)) or a_cur == null or not _vec_exact(_canvas_rect(a_cur, canvas).position, Vector2(128, 120)):
		scene.free(); return "MainMenu or ActionCursor initial pos != (128, 120)"
	_push_key(KEY_RIGHT)
	if not _vec_exact(_canvas_rect(a_cur, canvas).position, Vector2(184, 120)): scene.free(); return "ActionCursor Right != (184, 120)"
	_push_key(KEY_ENTER)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("bag_visible", false)): scene.free(); return "Right->Enter failed Bag"
	_push_key(KEY_ESCAPE); _push_key(KEY_DOWN)
	if not _vec_exact(_canvas_rect(a_cur, canvas).position, Vector2(128, 136)): scene.free(); return "ActionCursor Down != (128, 136)"
	_push_key(KEY_ENTER)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("party_visible", false)): scene.free(); return "Down->Enter failed Party"
	_push_key(KEY_ESCAPE); _push_key(KEY_ENTER)
	var st_f: Dictionary = scene.call("get_submenus_state") as Dictionary
	var m_cur := canvas.get_node_or_null("BottomBox/FightMenu/MoveCursor") as Control
	if not bool(st_f.get("fight_visible", false)) or not bool(st_f.get("mega_visible", false)) or m_cur == null or not _vec_exact(_canvas_rect(m_cur, canvas).position, Vector2(8, 120)):
		scene.free(); return "FightMenu/MegaLine/MoveCursor initial state mismatch"
	_push_key(KEY_RIGHT)
	if not _vec_exact(_canvas_rect(m_cur, canvas).position, Vector2(80, 120)): scene.free(); return "MoveCursor Right != (80, 120)"
	_push_key(KEY_M)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("mega_armed", false)): scene.free(); return "KEY_M did not arm Mega"
	for bn in scene.find_children("*", "Button", true, false):
		if (bn as Button).focus_mode != Control.FOCUS_NONE: var bnm := bn.name; scene.free(); return "F137 button '%s' != FOCUS_NONE" % bnm
	if scene.get_viewport().gui_get_focus_owner() != null: scene.free(); return "F137 unexpected GUI focus owner"
	scene.free()
	return ""


func _case_shared_dialogue_box_emerald_style_and_fallback() -> String:
	var font_scr: GDScript = load("res://ui/emerald_font.gd") as GDScript
	var abs_synth := ProjectSettings.globalize_path(SYNTH_CACHE_DIR)
	DataPackImporterRef._remove_dir_recursive(abs_synth)
	DirAccess.make_dir_recursive_absolute(abs_synth.path_join("battle_ui/hud")); DirAccess.make_dir_recursive_absolute(abs_synth.path_join("battle_ui/font"))
	var frame_img := Image.create(24, 24, false, Image.FORMAT_RGBA8); frame_img.fill(Color8(255, 255, 255, 255))
	for y in range(24):
		for x in range(24):
			if x < 4 or x >= 20 or y < 4 or y >= 20: frame_img.set_pixel(x, y, Color8(74, 74, 107, 255))
	frame_img.save_png(abs_synth.path_join("battle_ui/hud/window_frame.png"))
	var sheet := Image.create(256, 256, false, Image.FORMAT_RGBA8); sheet.fill(Color(0, 0, 0, 0))
	for code in range(256):
		var gx := (code % 16) * 16; var gy := (code / 16) * 16
		for py in range(3, 12): sheet.set_pixel(gx + 1, gy + py, Color8(255, 255, 255, 255)); sheet.set_pixel(gx + 2, gy + py, Color8(128, 128, 128, 255))
	sheet.save_png(abs_synth.path_join("battle_ui/font/font_normal.png")); sheet.save_png(abs_synth.path_join("battle_ui/font/font_small.png"))
	var widths: Array[int] = []; for _i in range(256): widths.append(6)
	widths[0] = 3
	var fh := FileAccess.open(abs_synth.path_join("battle_ui/font/font_metrics.json"), FileAccess.WRITE)
	fh.store_string(JSON.stringify({"normal": {"height": 15, "widths": widths}, "small": {"height": 12, "widths": widths}, "charmap": {" ": 0, "A": 0xBB, "B": 0xBC, "C": 0xBD, "H": 0xC2, "i": 0xDD, "!": 0xAB}}))
	fh.close(); AssetDBRef.clear_memory_cache()
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var dlg: Control = (load("res://scenes/dialogue_box.tscn") as PackedScene).instantiate() as Control; sv.add_child(dlg)
	dlg.call("set_battle_ui_cache", SYNTH_CACHE_DIR, false); dlg.call("open_lines", ["Hi!"], "ABC")
	var sb: Variant = (dlg.get_node("BoxPanel") as Control).get_theme_stylebox("panel")
	var ok_style: bool = (sb is StyleBoxTexture) and (sb as StyleBoxTexture).texture != null and bool(dlg.call("is_using_emerald_style"))
	var tex_img: Image = font_scr.call("render_text_image", "Hi!", Color.BLACK, Color.GRAY, "normal", 0, 0, HORIZONTAL_ALIGNMENT_LEFT, SYNTH_CACHE_DIR, false) as Image
	var fb_img: Image = font_scr.call("render_text_image", "Hi!", Color.WHITE, Color.BLACK, "normal", 0, 0, HORIZONTAL_ALIGNMENT_LEFT, EMPTY_CACHE_DIR, true) as Image
	sv.free()
	return "" if (ok_style and tex_img != null and not tex_img.is_empty() and fb_img != null and not fb_img.is_empty()) else "DialogueBox Emerald style or font fallback failed"

func _case_env_gated_battle_ui_rom_extraction() -> String:
	if not FileAccess.file_exists("res://config/emerald_battle_ui_map.json") or int(RomImporterRef.IMPORTER_VERSION) < 7: return "missing map config or IMPORTER_VERSION < 7"
	var gba_env := OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	if gba_env.is_empty() or not FileAccess.file_exists(gba_env): print("SKIPPED battle_ui ROM extraction — TENTH_SPRING_ROM_GBA not set"); return ""
	var opened := GbaRomRef.open_rom(gba_env, false, true)
	if not bool(opened.get("ok", false)): return "failed to open GBA ROM"
	var abs_out := ProjectSettings.globalize_path(ROM_EXTRACT_CACHE)
	DataPackImporterRef._remove_dir_recursive(abs_out); DirAccess.make_dir_recursive_absolute(abs_out)
	var res: Dictionary = (load("res://rom/emerald_battle_ui.gd") as GDScript).call("extract_battle_ui", opened["rom"], abs_out) as Dictionary
	opened["rom"].close()
	if not bool(res.get("ok", false)) or int(res.get("backgrounds", 0)) != 11 or int(res.get("font_sheets", 0)) != 2 or int(res.get("hud_assets", 0)) < 19:
		return "extract_battle_ui counts mismatch: %s" % str(res)
	var seen_bg: Dictionary = {}
	for bg_id in ALL_TERRAINS:
		var p := abs_out.path_join("battle_ui/bg/%s.png" % bg_id); var img := Image.new()
		if not FileAccess.file_exists(p) or img.load_png_from_buffer(FileAccess.get_file_as_bytes(p)) != OK or img.get_width() != 240 or img.get_height() != 112: return "bad bg '%s'" % bg_id
		seen_bg[FileAccess.get_sha256(p)] = true
		for suf in ["_sky", "_platform_opp", "_platform_player"]:
			if not FileAccess.file_exists(abs_out.path_join("battle_ui/bg/%s%s.png" % [bg_id, suf])): return "missing layer %s%s" % [bg_id, suf]
	if seen_bg.size() != 11: return "expected 11 distinct bg PNGs, got %d" % seen_bg.size()
	var hud_dims := {"hpbox_player.png": Vector2i(128, 64), "hpbox_opponent.png": Vector2i(128, 32), "hp_label.png": Vector2i(16, 8), "hp_bar_green.png": Vector2i(72, 8), "hp_bar_yellow.png": Vector2i(72, 8), "hp_bar_red.png": Vector2i(72, 8), "exp_bar.png": Vector2i(72, 8), "caught_ball.png": Vector2i(8, 8), "status_psn.png": Vector2i(24, 8), "status_par.png": Vector2i(24, 8), "status_slp.png": Vector2i(24, 8), "status_frz.png": Vector2i(24, 8), "status_brn.png": Vector2i(24, 8), "status_tox.png": Vector2i(24, 8), "textbox_msg.png": Vector2i(240, 48), "textbox_action.png": Vector2i(240, 48), "textbox_moves.png": Vector2i(240, 48), "cursor_arrow.png": Vector2i(8, 16), "window_frame.png": Vector2i(24, 24)}
	for fn in hud_dims.keys():
		var hp := abs_out.path_join("battle_ui/hud/" + str(fn)); var himg := Image.new(); var exp_d: Vector2i = hud_dims[fn]
		if not FileAccess.file_exists(hp) or himg.load_png_from_buffer(FileAccess.get_file_as_bytes(hp)) != OK or himg.get_width() != exp_d.x or himg.get_height() != exp_d.y: return "bad HUD '%s'" % str(fn)
	var fscr: GDScript = load("res://ui/emerald_font.gd") as GDScript; AssetDBRef.clear_memory_cache()
	if int(fscr.call("measure_text", "A", "normal", ROM_EXTRACT_CACHE, false)) != 6 or int(fscr.call("measure_text", "A", "small", ROM_EXTRACT_CACHE, false)) != 5: return "extracted font metrics mismatch"
	var r_f: Image = fscr.call("render_text_image", "FIGHT", Color.BLACK, Color.GRAY, "normal", 0, 0, HORIZONTAL_ALIGNMENT_LEFT, ROM_EXTRACT_CACHE, false) as Image
	if r_f == null or r_f.get_width() < 28: return "extracted font render failed"
	print("EMERALD_BATTLE_UI_ROM_OK bgs=%d hud=%d fonts=%d" % [int(res["backgrounds"]), int(res["hud_assets"]), int(res["font_sheets"])])
	return ""

func _save_synth_sprite_png(abs_path: String, top_row: int, bottom_row: int, col: Color) -> void:
	var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(top_row, bottom_row + 1):
		for x in range(28, 68):
			img.set_pixel(x, y, col)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	img.save_png(abs_path)


func _case_decision107_front_sprite_lift_and_animator() -> String:
	var abs_synth := ProjectSettings.globalize_path(SYNTH_CACHE_DIR + "_d107")
	DataPackImporterRef._remove_dir_recursive(abs_synth)
	_save_synth_sprite_png(abs_synth.path_join("sprites/front/716.png"), 0, 95, Color8(80, 140, 220, 255))
	_save_synth_sprite_png(abs_synth.path_join("sprites/front/717.png"), 10, 95, Color8(210, 60, 70, 255))
	_save_synth_sprite_png(abs_synth.path_join("sprites/front/794.png"), 24, 95, Color8(220, 90, 90, 255))
	_save_synth_sprite_png(abs_synth.path_join("sprites/front/607.png"), 30, 65, Color8(180, 160, 230, 255))
	_save_synth_sprite_png(abs_synth.path_join("sprites/back/716.png"), 0, 95, Color8(80, 140, 220, 255))
	AssetDBRef.clear_memory_cache()

	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control
	sv.add_child(scene)
	scene.call("set_battle_cache_dir", SYNTH_CACHE_DIR + "_d107", false)
	var es := scene.get_node("EmeraldCanvas/EnemySprite") as TextureRect
	var ps := scene.get_node("EmeraldCanvas/PlayerSprite") as TextureRect

	var front_cases := [
		[716, 0, Vector2(128, 0)],
		[717, 10, Vector2(128, -10)],
		[794, 24, Vector2(128, -24)],
		[607, 30, Vector2(128, 6)],
	]
	for fc in front_cases:
		var dex := int(fc[0]); var top_r := int(fc[1]); var exp_pos: Vector2 = fc[2] as Vector2
		scene.call("_render_healthbox", false, {"dex": dex, "hp": 100, "max_hp": 100, "level": 50})
		var drawn_top := int(round(es.position.y)) + top_r
		if not _vec_exact(es.position, exp_pos):
			var got_p := es.position; sv.free()
			return "Decision 107 front #%d pos=%s (drawn_top_y=%d), expected %s" % [dex, str(got_p), drawn_top, str(exp_pos)]
		if drawn_top < 0:
			sv.free(); return "Decision 107 front #%d drawn_top_y=%d < 0" % [dex, drawn_top]

	# Back sprite stays at exact original Emerald y = 112 - (95 + 1) = 16 (never shifted).
	scene.call("_render_healthbox", true, {"dex": 716, "hp": 100, "max_hp": 100, "level": 50})
	if not _vec_exact(ps.position, Vector2(24, 16)):
		var got_bp := ps.position; sv.free()
		return "Decision 107 back #716 shifted unexpectedly: %s != (24, 16)" % str(got_bp)

	# Verify static helper vectors & RID cache (zero per-frame scan).
	if not scene.has_method("_measure_texture_vertical_bounds"):
		sv.free(); return "BattleScene missing _measure_texture_vertical_bounds helper"
	var t716 := AssetDBRef.sprite_front(716, false, "", SYNTH_CACHE_DIR + "_d107", false)
	var b716: Vector2i = scene.call("_measure_texture_vertical_bounds", t716) as Vector2i
	if b716 != Vector2i(0, 95):
		sv.free(); return "vertical bounds #716 expected (0,95), got %s" % str(b716)
	var bcache: Variant = scene.get("_sprite_bounds_cache")
	if not (bcache is Dictionary) or (t716.get_rid().get_id() != 0 and not (bcache as Dictionary).has(t716.get_rid().get_id())):
		sv.free(); return "vertical bounds texture RID cache miss"
	for hv in [
		[false, 95, 0, Vector2(128, 0)], [false, 95, 10, Vector2(128, -10)],
		[false, 95, 24, Vector2(128, -24)], [false, 65, 30, Vector2(128, 6)],
		[true, 95, 0, Vector2(24, 16)], [true, 65, 30, Vector2(24, 46)],
	]:
		var got_o: Vector2 = scene.call("compute_battler_sprite_origin", bool(hv[0]), int(hv[1]), int(hv[2])) as Vector2
		if not _vec_exact(got_o, hv[3] as Vector2):
			sv.free(); return "compute_battler_sprite_origin(%s,%d,%d)=%s != %s" % [str(hv[0]), int(hv[1]), int(hv[2]), str(got_o), str(hv[3])]

	# Animator steps (intro_slide, hit_blink, catch breakout, faint) preserve lifted y=0.
	scene.call("_render_healthbox", false, {"dex": 716, "hp": 100, "max_hp": 100, "level": 50})
	var anim: RefCounted = scene.call("get_animator") as RefCounted
	for step_cfg in [
		{"type": "intro_slide", "sprite_index": 0, "enemy_dex": 716},
		{"type": "hit_blink", "side": 1},
		{"type": "catch", "item_id": 4, "shakes": 2, "caught": false, "enemy_dex": 716},
		{"type": "faint", "side": 1, "dex": 716},
	]:
		anim.call("enqueue_step", step_cfg)
		for _f in range(500):
			if not bool(anim.call("is_busy")): break
			anim.call("step_frame")
		if not _vec_exact(es.position, Vector2(128, 0)):
			var ep := es.position; sv.free()
			return "animator step '%s' failed to preserve lifted y=0: got %s" % [str(step_cfg["type"]), str(ep)]

	# Isolated review cache check (#716, #717, #794, #607) when populated in user://test/.
	var rev_cache := "user://test/item136_review_cache"
	if FileAccess.file_exists(rev_cache + "/sprites/front/716.png") \
		and FileAccess.file_exists(rev_cache + "/sprites/front/717.png") \
		and FileAccess.file_exists(rev_cache + "/sprites/front/794.png") \
		and FileAccess.file_exists(rev_cache + "/sprites/front/607.png"):
		scene.call("set_battle_cache_dir", rev_cache, false)
		for tall_dex in [716, 717, 794]:
			var tf := AssetDBRef.sprite_front(tall_dex, false, "", rev_cache, false)
			var bf: Vector2i = scene.call("_measure_texture_vertical_bounds", tf) as Vector2i
			scene.call("_render_healthbox", false, {"dex": tall_dex, "hp": 100, "max_hp": 100, "level": 50})
			var dt := int(round(es.position.y)) + bf.x
			if dt != 0:
				var ep2 := es.position; sv.free()
				return "real isolated sprite #%d front drawn_top_y=%d != 0 (pos=%s bounds=%s)" % [tall_dex, dt, str(ep2), str(bf)]
			var tb := AssetDBRef.sprite_back(tall_dex, false, "", rev_cache, false)
			var bb: Vector2i = scene.call("_measure_texture_vertical_bounds", tb) as Vector2i
			scene.call("_render_healthbox", true, {"dex": tall_dex, "hp": 100, "max_hp": 100, "level": 50})
			var exp_by := float(112 - (bb.y + 1))
			if absf(ps.position.y - exp_by) > 0.01:
				var bp2 := ps.position; sv.free()
				return "real isolated sprite #%d back shifted: y=%.1f != %.1f" % [tall_dex, bp2.y, exp_by]
		var t607 := AssetDBRef.sprite_front(607, false, "", rev_cache, false)
		var b607: Vector2i = scene.call("_measure_texture_vertical_bounds", t607) as Vector2i
		scene.call("_render_healthbox", false, {"dex": 607, "hp": 100, "max_hp": 100, "level": 50})
		var exp_607_y := float(72 - (b607.y + 1))
		if absf(es.position.y - exp_607_y) > 0.01:
			var p607 := es.position; sv.free()
			return "real isolated sprite #607 normal front shifted: y=%.1f != %.1f" % [p607.y, exp_607_y]
		print("DECISION_107_ISOLATED_CACHE_OK #716/#717/#794 drawn_top_y=0 #607 delta=0")
	else:
		print("SKIPPED Decision 107 real cache check — user://test/item136_review_cache not populated")

	sv.free()
	return ""


func _case_f142_no_battle_ended_text_and_fade_out() -> String:
	var eng_scr: GDScript = load("res://battle/battle_engine.gd") as GDScript
	var b_rand_scr: GDScript = load("res://battle/battle_random.gd") as GDScript
	_sp_ovr = {
		607: {"hp": 120, "atk": 90, "def": 80, "spa": 140, "spd": 80, "spe": 120, "types": ["fire"]},
		92: {"hp": 25, "atk": 140, "def": 25, "spa": 140, "spd": 25, "spe": 20, "types": ["normal"]},
	}
	var outcomes_checked: Array[String] = []
	for mode in ["flee", "flee_anim", "victory_anim", "defeat", "caught"]:
		var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control
		add_child(scene)
		var anim_on: bool = (mode == "victory_anim" or mode == "flee_anim")
		scene.call("set_animations_enabled", anim_on)
		var finished_list: Array = []
		scene.connect("battle_finished", func(out: Dictionary): finished_list.append(out))

		var p_lv := 40 if mode != "defeat" else 5
		var w_lv := 5 if mode != "defeat" else 50
		var p_hp_opt := {"current_hp": 1} if mode == "defeat" else {}
		var p_mon := _make_mon("end_p_" + mode, 607, p_lv, [188 if mode != "defeat" else 33], p_hp_opt)
		var w_mon := _make_mon("end_w_" + mode, 92, w_lv, [33])
		var pol: RefCounted = b_rand_scr.call("create_policy", {"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0, "crit_capture": 255, "catch_shake": 0}) as RefCounted
		var eng: RefCounted = eng_scr.new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
		eng.call("start_wild_battle", [p_mon], w_mon, {"field_effects_enabled": 0}, {"zone": "parkland", "seed": 13600 + outcomes_checked.size(), "bag_items": {1: 3}, "read_only_preview": true})
		scene.call("start_with_engine", eng, null, true, true)
		var anim: RefCounted = scene.call("get_animator") as RefCounted
		if anim_on:
			for _k in range(500):
				if not bool(scene.call("is_animating")): break
				scene.call("step_anim_frame")
				if bool(anim.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
		else:
			for _k in range(10):
				if not bool((scene.call("get_submenus_state") as Dictionary).get("dialogue_open", false)): break
				_push_key(KEY_ENTER)

		var choice := "run" if (mode == "flee" or mode == "flee_anim") else ("ball 1" if mode == "caught" else "move 1")
		scene.call("_submit_choice", choice)
		var fade_ov := scene.get_node_or_null("EmeraldCanvas/EndFadeOverlay") as ColorRect
		if fade_ov == null:
			scene.free(); return "F142(2) [%s]: missing EmeraldCanvas/EndFadeOverlay" % mode

		if anim_on:
			for _k in range(900):
				if not bool(anim.call("is_busy")): break
				scene.call("step_anim_frame")
				if bool(anim.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
			var st_f0: Dictionary = scene.call("get_submenus_state") as Dictionary
			if not bool(st_f0.get("end_fade_active", false)) or float(st_f0.get("end_fade_alpha", 1.0)) > 0.01 or not finished_list.is_empty():
				scene.free(); return "F142(2) [victory_anim]: fade should start at alpha=0 before battle_finished, got %s fin=%d" % [str(st_f0), finished_list.size()]
			for _sf in range(8):
				scene.call("step_anim_frame")
			var mid_a := fade_ov.color.a
			if absf(mid_a - 0.50) > 0.05 or not finished_list.is_empty():
				scene.free(); return "F142(2) [victory_anim]: mid-fade alpha expected ~0.50, got %.3f fin=%d" % [mid_a, finished_list.size()]
			for _sf in range(8):
				scene.call("step_anim_frame")
			if absf(fade_ov.color.a - 1.0) > 0.01 or bool((scene.call("get_submenus_state") as Dictionary).get("end_fade_active", true)):
				var fa := fade_ov.color.a; scene.free()
				return "F142(2) [victory_anim]: end fade did not finish at alpha=1.0 in 16f, got %.3f" % fa
		else:
			for _k in range(16):
				if not bool((scene.call("get_submenus_state") as Dictionary).get("dialogue_open", false)): break
				_push_key(KEY_ENTER)
			if not fade_ov.visible or absf(fade_ov.color.a - 1.0) > 0.01:
				var fv := fade_ov.visible; var fa2 := fade_ov.color.a; scene.free()
				return "F142(2) [%s]: headless end fade must reach black immediately, vis=%s a=%.2f" % [mode, str(fv), fa2]

		if finished_list.size() != 1:
			scene.free(); return "F142(2) [%s]: expected battle_finished emitted once, got %d" % [mode, finished_list.size()]
		for mv in (scene.call("get_recorded_messages") as Array):
			if str(mv).contains("Battle ended"):
				scene.free(); return "F142(2) [%s]: forbidden recorded message '%s'" % [mode, str(mv)]
		if scene.has_method("get_last_rendered_message") and str(scene.call("get_last_rendered_message")).contains("Battle ended"):
			var lm := str(scene.call("get_last_rendered_message")); scene.free()
			return "F142(2) [%s]: forbidden rendered message '%s'" % [mode, lm]
		outcomes_checked.append(mode)
		scene.free()
	if FileAccess.get_file_as_string("res://scenes/battle_scene.gd").contains("Battle ended"):
		return "F142(2): battle_scene.gd still contains 'Battle ended' literal"
	return ""


func run_test() -> bool:
	var ok := true
	for row in [
		["background_table_and_zone_mapping", Callable(self, "_case_background_table_and_zone_mapping")],
		["emerald_battle_canvas_pixel_exact_coords", Callable(self, "_case_emerald_battle_canvas_pixel_exact_coords")],
		["f137_real_input_keyboard_and_mega", Callable(self, "_case_f137_real_input_keyboard_and_mega")],
		["shared_dialogue_box_emerald_style_and_fallback", Callable(self, "_case_shared_dialogue_box_emerald_style_and_fallback")],
		["decision107_front_sprite_lift_and_animator", Callable(self, "_case_decision107_front_sprite_lift_and_animator")],
		["f142_no_battle_ended_text_and_fade_out", Callable(self, "_case_f142_no_battle_ended_text_and_fade_out")],
		["env_gated_battle_ui_rom_extraction", Callable(self, "_case_env_gated_battle_ui_rom_extraction")],
	]:
		_sp_ovr.clear()
		var err := str((row[1] as Callable).call())
		if err != "": push_error("emerald_battle_look_test [%s]: %s" % [str(row[0]), err]); ok = false
	_cleanup()
	return ok
