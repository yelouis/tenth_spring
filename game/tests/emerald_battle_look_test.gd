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

func _col8_exact(a: Color, b: Color, tol: int = 1) -> bool:
	return absi(a.r8 - b.r8) <= tol and absi(a.g8 - b.g8) <= tol and absi(a.b8 - b.b8) <= tol and absi(a.a8 - b.a8) <= tol

func _push_click(pos: Vector2) -> void:
	for pf in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pf; ev.position = pos; ev.global_position = pos
		Input.parse_input_event(ev); Input.flush_buffered_events()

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
	if zones_map.size() != 13: return "expected 13 zone entries, got %d" % zones_map.size()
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
	var abs_bg := ProjectSettings.globalize_path(SYNTH_CACHE_DIR + "_bg")
	DataPackImporterRef._remove_dir_recursive(abs_bg)
	DirAccess.make_dir_recursive_absolute(abs_bg.path_join("battle_ui/bg"))
	var sky_img := Image.create(240, 112, false, Image.FORMAT_RGBA8); sky_img.fill(Color8(190, 235, 195, 255))
	for ry in range(96, 112):
		sky_img.fill_rect(Rect2i(0, ry, 240, 1), Color8(120 + (ry - 96) * 5, 200, 150, 255))
	sky_img.save_png(abs_bg.path_join("battle_ui/bg/grass_sky.png"))
	var opp_p := Image.create(128, 32, false, Image.FORMAT_RGBA8); opp_p.fill(Color(0, 0, 0, 0))
	opp_p.fill_rect(Rect2i(8, 0, 112, 16), Color8(90, 190, 95, 255))
	opp_p.fill_rect(Rect2i(12, 16, 104, 16), Color8(65, 160, 75, 255))
	opp_p.save_png(abs_bg.path_join("battle_ui/bg/grass_platform_opp.png"))
	var pl_p := Image.create(128, 16, false, Image.FORMAT_RGBA8); pl_p.fill(Color(0, 0, 0, 0))
	pl_p.fill_rect(Rect2i(4, 0, 120, 16), Color8(110, 210, 115, 255))
	pl_p.save_png(abs_bg.path_join("battle_ui/bg/grass_platform_player.png"))
	AssetDBRef.clear_memory_cache()

	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control; sv.add_child(scene)
	scene.call("set_battle_cache_dir", SYNTH_CACHE_DIR + "_bg", false)
	scene.call("apply_zone_background", "parkland", true, false)
	var err := ""
	var canvas := scene.get_node_or_null("EmeraldCanvas") as Control
	if not _rect_exact(Rect2(scene.position, scene.size), Rect2(0, 0, 960, 640)) or canvas == null \
		or not _rect_exact(Rect2(canvas.position, canvas.size), Rect2(0, 0, 240, 160)) \
		or not _vec_exact(canvas.scale, Vector2(4.0, 4.0)) or canvas.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		err = "BattleScene 960x640 / EmeraldCanvas 240x160 x4 NEAREST check failed"
	var expected_screen_rects: Dictionary = {
		"BackgroundLayer": Rect2(0, 0, 960, 640), "BackgroundLayer/BgFallback": Rect2(0, 0, 960, 640),
		"BackgroundLayer/BgSky": Rect2(0, 0, 960, 448), "BackgroundLayer/BgSkyTail": Rect2(0, 448, 960, 192),
		"BackgroundLayer/OpponentPlatform": Rect2(448, 192, 512, 128), "BackgroundLayer/PlayerPlatform": Rect2(0, 384, 512, 128),
		"DistortionOverlay": Rect2(0, 0, 960, 640),
		"EnemyHealthbox": Rect2(0, 24, 176, 30), "EnemyHealthbox/BoxTex": Rect2(0, 24, 176, 30),
		"EnemyHealthbox/NameBox": Rect2(8, 28, 126, 16), "EnemyHealthbox/LevelBox": Rect2(136, 28, 32, 16),
		"EnemyHealthbox/StatusIcon": Rect2(8, 42, 24, 8), "EnemyHealthbox/CaughtBallIcon": Rect2(8, 42, 8, 8),
		"EnemyHealthbox/HpLabelTex": Rect2(34, 41, 16, 13), "EnemyHealthbox/HpBar": Rect2(52, 43, 116, 4),
		"PlayerHealthbox": Rect2(784, 528, 176, 50), "PlayerHealthbox/BoxTex": Rect2(784, 528, 176, 50),
		"PlayerHealthbox/NameBox": Rect2(792, 532, 126, 16), "PlayerHealthbox/LevelBox": Rect2(920, 532, 32, 16),
		"PlayerHealthbox/StatusIcon": Rect2(792, 546, 24, 8), "PlayerHealthbox/HpLabelTex": Rect2(818, 545, 16, 13),
		"PlayerHealthbox/HpBar": Rect2(836, 547, 116, 4), "PlayerHealthbox/HpNumbers": Rect2(888, 555, 64, 16),
		"PlayerHealthbox/ExpBar": Rect2(792, 569, 160, 2), "PlayerHealthbox/WearinessBar": Rect2(792, 572, 160, 2),
		"BottomBox": Rect2(0, 584, 960, 56), "BottomBox/MessagePanel/MsgWindow": Rect2(16, 598, 700, 32),
		"BottomBox/MainMenu/ActionPrompt": Rect2(16, 598, 600, 32), "BottomBox/MainMenu/ActionMenu": Rect2(744, 588, 204, 48),
		"BottomBox/MainMenu/ActionMenu/FightButton": Rect2(744, 588, 100, 22), "BottomBox/MainMenu/ActionMenu/BagButton": Rect2(848, 588, 100, 22),
		"BottomBox/MainMenu/ActionMenu/PokemonButton": Rect2(744, 614, 100, 22), "BottomBox/MainMenu/ActionMenu/RunButton": Rect2(848, 614, 100, 22),
		"BottomBox/FightMenu/MoveButton0": Rect2(12, 588, 176, 22), "BottomBox/FightMenu/MoveButton1": Rect2(192, 588, 176, 22),
		"BottomBox/FightMenu/MoveButton2": Rect2(12, 614, 176, 22), "BottomBox/FightMenu/MoveButton3": Rect2(192, 614, 176, 22),
		"BottomBox/FightMenu/MoveTypeLabel": Rect2(744, 588, 100, 22),
		"BottomBox/FightMenu/MegaLine": Rect2(848, 588, 100, 22), "BottomBox/FightMenu/BackButton": Rect2(848, 614, 100, 22),
		"LevelUpBox": Rect2(864, 417, 96, 105),
	}
	if err == "":
		for npath in expected_screen_rects.keys():
			var nd := canvas.get_node_or_null(str(npath)) as Control
			var exp_r: Rect2 = expected_screen_rects[npath] as Rect2
			if nd == null or not _rect_exact(nd.get_global_rect(), exp_r):
				err = "EmeraldCanvas/%s screen rect %s != expected %s" % [str(npath), str(nd.get_global_rect()) if nd != null else "null", str(exp_r)]; break
	if err == "":
		if canvas.get_node_or_null("BottomBox/MainMenu/ActionCursor") != null or canvas.get_node_or_null("BottomBox/FightMenu/MoveCursor") != null:
			err = "ActionCursor / MoveCursor must be removed (orange edge is the cursor)"
		elif canvas.get_node_or_null("BottomBox/FightMenu/PpLabel") != null:
			err = "BottomBox/FightMenu/PpLabel must be removed (PP lives inside MoveButton0..3)"
		elif not _vec_exact(scene.get("HUD_SCALE") as Vector2, Vector2(0.25, 0.25)):
			err = "HUD_SCALE must be Vector2(0.25, 0.25) for 1:1 frame pixels"
		elif canvas.get_node("DistortionOverlay").get_index() >= canvas.get_node("EnemyHealthbox").get_index():
			err = "DistortionOverlay must draw under healthbars"
		elif not _rect_exact((scene.get_node("BattleDialogueBox/BoxPanel") as Control).get_global_rect(), Rect2(0, 584, 960, 56)):
			err = "BattleDialogueBox/BoxPanel click panel != (0, 584, 960, 56)"
		elif sv.gui_snap_controls_to_pixels:
			err = "BattleScene must disable Viewport.gui_snap_controls_to_pixels so fractional canvas coords (104.25, 8.25, 5.25, 4.5) render at exact integer screen pixels"
	if err == "":
		# Verify BgSkyTail repeats rows 96..111 3x and PlayerPlatform composites 128x32 (top player + bottom opp).
		var tail_tex := (canvas.get_node("BackgroundLayer/BgSkyTail") as TextureRect).texture
		var pp_tex := (canvas.get_node("BackgroundLayer/PlayerPlatform") as TextureRect).texture
		if tail_tex == null or tail_tex.get_size() != Vector2(240, 48):
			err = "BgSkyTail texture missing or != 240x48"
		elif pp_tex == null or pp_tex.get_size() != Vector2(128, 32):
			err = "PlayerPlatform texture missing or != 128x32 (got %s)" % str(pp_tex.get_size() if pp_tex != null else Vector2.ZERO)
		else:
			var t_img := tail_tex.get_image(); var p_img := pp_tex.get_image()
			for rep in range(3):
				if not _col8_exact(t_img.get_pixel(10, rep * 16 + 7), Color8(155, 200, 150, 255), 0):
					err = "BgSkyTail repeat %d row 7 color mismatch" % rep; break
			if err == "" and (not _col8_exact(p_img.get_pixel(64, 8), Color8(110, 210, 115, 255), 0) or not _col8_exact(p_img.get_pixel(64, 24), Color8(65, 160, 75, 255), 0)):
				err = "PlayerPlatform 128x32 must combine player top 0..15 + opp bottom 16..31"
	if err == "":
		var es := canvas.get_node_or_null("EnemySprite") as TextureRect; var ps := canvas.get_node_or_null("PlayerSprite") as TextureRect
		if es == null or ps == null or not _vec_exact(es.size, Vector2(96, 96)) or not _vec_exact(ps.size, Vector2(96, 96)) \
			or not _vec_exact(es.scale, Vector2(0.75, 0.75)) or not _vec_exact(ps.scale, Vector2.ONE) \
			or not _vec_exact(es.get_global_rect().size, Vector2(288, 288)) or not _vec_exact(ps.get_global_rect().size, Vector2(384, 384)) \
			or es.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST or ps.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST \
			or not es.self_modulate.is_equal_approx(Color.WHITE) or not ps.self_modulate.is_equal_approx(Color.WHITE):
			err = "EnemySprite must be 288x288 (x3) and PlayerSprite 384x384 (x4) NEAREST un-recoloured"
	if err == "":
		if int(scene.get("HP_BAR_PIXELS")) != 116 or int(scene.get("EXP_BAR_PIXELS")) != 160:
			err = "HP_BAR_PIXELS/EXP_BAR_PIXELS must be 116/160"
		else:
			for vec in [[100, 100, 116, "green"], [51, 100, 59, "green"], [50, 100, 58, "yellow"], [45, 100, 52, "yellow"], [21, 100, 24, "yellow"], [20, 100, 23, "red"], [15, 100, 17, "red"], [245, 714, 39, "yellow"], [31, 34, 105, "green"], [88, 102, 100, "green"], [1, 500, 1, "red"], [0, 100, 0, "empty"]]:
				var hp_info: Dictionary = scene.call("compute_hp_bar_metrics", int(vec[0]), int(vec[1])) as Dictionary
				if int(hp_info.get("pixels", -1)) != int(vec[2]) or str(hp_info.get("tier", "")) != str(vec[3]):
					err = "HP bar vector %d/%d mismatch: %s" % [int(vec[0]), int(vec[1]), str(hp_info)]; break
			var party_hp: Dictionary = scene.call("compute_hp_bar_metrics", 75, 100, 48) as Dictionary
			if err == "" and (int(party_hp.get("pixels", -1)) != 36 or str(party_hp.get("tier", "")) != "green"):
				err = "Party 48-px HP bar preservation mismatch: %s" % str(party_hp)
			var drain_hp: Dictionary = scene.call("compute_hp_bar_metrics", 50, 100, 64) as Dictionary
			if err == "" and (int(drain_hp.get("pixels", -1)) != 32 or str(drain_hp.get("tier", "")) != "yellow"):
				err = "Drain 64-px timing HP bar mismatch: %s" % str(drain_hp)
	var restore_ok := true
	scene.free()
	if not sv.gui_snap_controls_to_pixels:
		restore_ok = false
	sv.free()
	if err == "" and not restore_ok:
		err = "BattleScene._exit_tree must restore Viewport.gui_snap_controls_to_pixels"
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
	if canvas.get_node_or_null("BottomBox/MainMenu/ActionCursor") != null or canvas.get_node_or_null("BottomBox/FightMenu/MoveCursor") != null:
		scene.free(); return "ActionCursor/MoveCursor must not exist"
	var st_m: Dictionary = scene.call("get_submenus_state") as Dictionary
	if not bool(st_m.get("main_visible", false)) or str(st_m.get("focus_button_name", "")) != "FightButton":
		scene.free(); return "MainMenu initial focus != FightButton: %s" % str(st_m)
	_push_key(KEY_RIGHT)
	if str((scene.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "BagButton":
		scene.free(); return "MainMenu Right != BagButton"
	var bag_img := (canvas.get_node("BottomBox/MainMenu/ActionMenu/BagButton/LabelTex") as TextureRect).texture.get_image()
	var fight_img := (canvas.get_node("BottomBox/MainMenu/ActionMenu/FightButton/LabelTex") as TextureRect).texture.get_image()
	if not _col8_exact(bag_img.get_pixel(5, 0), Color8(255, 115, 49, 255), 0) or not _col8_exact(fight_img.get_pixel(5, 0), Color8(96, 106, 134, 255), 0):
		scene.free(); return "Highlighted orange border mismatch on BagButton/FightButton"
	_push_key(KEY_ENTER)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("bag_visible", false)): scene.free(); return "Right->Enter failed Bag"
	_push_key(KEY_ESCAPE); _push_key(KEY_DOWN)
	if str((scene.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "PokemonButton":
		scene.free(); return "MainMenu Down != PokemonButton"
	_push_key(KEY_ENTER)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("party_visible", false)): scene.free(); return "Down->Enter failed Party"
	_push_key(KEY_ESCAPE); _push_key(KEY_ENTER)
	var st_f: Dictionary = scene.call("get_submenus_state") as Dictionary
	if not bool(st_f.get("fight_visible", false)) or not bool(st_f.get("mega_visible", false)) or str(st_f.get("focus_button_name", "")) != "MoveButton0":
		scene.free(); return "FightMenu/MegaLine initial state mismatch: %s" % str(st_f)
	# Arrows must NEVER land on BackButton or MegaLine across full cycling in all 4 directions.
	for dir_k in [KEY_RIGHT, KEY_LEFT, KEY_DOWN, KEY_UP]:
		for _step in range(12):
			_push_key(dir_k)
			var fnm := str((scene.call("get_submenus_state") as Dictionary).get("focus_button_name", ""))
			if fnm == "BackButton" or fnm == "MegaLine" or not fnm.begins_with("MoveButton"):
				scene.free(); return "F137 arrow key landed on forbidden button '%s'" % fnm
	_push_key(KEY_M)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("mega_armed", false)): scene.free(); return "KEY_M did not arm Mega"
	var m_armed := (canvas.get_node("BottomBox/FightMenu/MegaLine/LabelTex") as TextureRect).texture.get_image()
	if not _col8_exact(m_armed.get_pixel(2, 2), Color8(255, 231, 57, 255), 0): scene.free(); return "Armed MEGA fill mismatch"
	_push_key(KEY_M)
	if bool((scene.call("get_submenus_state") as Dictionary).get("mega_armed", true)): scene.free(); return "Second KEY_M did not disarm Mega"
	# X and Esc return to MainMenu; mouse click on BackButton returns to MainMenu.
	_push_key(KEY_X)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)): scene.free(); return "KEY_X did not return to MainMenu"
	_push_key(KEY_ENTER); _push_key(KEY_ESCAPE)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)): scene.free(); return "KEY_ESCAPE did not return to MainMenu"
	_push_key(KEY_ENTER)
	var back_btn := canvas.get_node("BottomBox/FightMenu/BackButton") as Button
	_push_click(back_btn.get_global_rect().get_center())
	if not bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)): scene.free(); return "Mouse click on BackButton did not return to MainMenu"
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
	var rom_caps_err := _verify_drawn_caps_and_font_sizes(ROM_EXTRACT_CACHE, "rom_extracted")
	if rom_caps_err != "": return rom_caps_err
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


func _count_bar_filled(img: Image, row: int, empty_col: Color) -> int:
	var n := 0
	for x in range(img.get_width()):
		if not _col8_exact(img.get_pixel(x, row), empty_col, 0): n += 1
	return n


func _opaque_overlap_area(img: Image, s: int, origin: Vector2i, r: Rect2i) -> int:
	var n := 0
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a <= 0.01: continue
			var inter := Rect2i(origin + Vector2i(x * s, y * s), Vector2i(s, s)).intersection(r)
			n += inter.size.x * inter.size.y
	return n


func _case_decision110_sprite_origin_x3_and_animations() -> String:
	var abs_synth := ProjectSettings.globalize_path(SYNTH_CACHE_DIR + "_d110")
	DataPackImporterRef._remove_dir_recursive(abs_synth)
	# 5 hand vectors from §3.3:320: [dex, top, bottom, exp_screen_y, exp_drawn_top, exp_center_y]
	var vectors := [
		[716, 0, 95, 0.0, 0, 144.0],
		[327, 22, 71, 72.0, 138, 213.0],
		[321, 11, 84, 33.0, 66, 177.0],
		[384, 6, 88, 21.0, 39, 163.5],
		[740, 8, 89, 18.0, 42, 165.0],
	]
	for v in vectors:
		_save_synth_sprite_png(abs_synth.path_join("sprites/front/%d.png" % int(v[0])), int(v[1]), int(v[2]), Color8(80, 140, 220, 255))
	_save_synth_sprite_png(abs_synth.path_join("sprites/back/716.png"), 0, 95, Color8(80, 140, 220, 255))
	AssetDBRef.clear_memory_cache()

	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control
	sv.add_child(scene)
	scene.call("set_battle_cache_dir", SYNTH_CACHE_DIR + "_d110", false)
	scene.call("set_animations_enabled", true)
	var canvas := scene.get_node("EmeraldCanvas") as Control
	var es := canvas.get_node("EnemySprite") as TextureRect
	var ps := canvas.get_node("PlayerSprite") as TextureRect
	var ehb := canvas.get_node("EnemyHealthbox") as Control
	var phb := canvas.get_node("PlayerHealthbox") as Control
	var fx: RefCounted = scene.call("get_move_effects") as RefCounted

	for v in vectors:
		var dex := int(v[0]); var top_r := int(v[1]); var bot_r := int(v[2])
		var exp_sy := float(v[3]); var exp_dt := int(v[4]); var exp_cy := float(v[5])
		var o_no_top: Vector2 = scene.call("compute_battler_sprite_origin", false, bot_r, -1) as Vector2
		var o_with_top: Vector2 = scene.call("compute_battler_sprite_origin", false, bot_r, top_r) as Vector2
		if not _vec_exact(o_no_top, o_with_top) or not _vec_exact(o_no_top * 4.0, Vector2(560.0, exp_sy)):
			sv.free(); return "compute_battler_sprite_origin #%d mismatch: %s / %s != screen (560, %.1f)" % [dex, str(o_no_top), str(o_with_top), exp_sy]
		scene.call("_render_healthbox", false, {"dex": dex, "gender": 0 if dex in [716, 384] else 1, "hp": 100, "max_hp": 100, "level": 50})
		var gr := es.get_global_rect()
		if not _rect_exact(gr, Rect2(560.0, exp_sy, 288.0, 288.0)) or not _vec_exact(es.scale, Vector2(0.75, 0.75)):
			var sc := es.scale; sv.free(); return "front #%d global rect=%s scale=%s != (560,%.1f,288,288) x0.75" % [dex, str(gr), str(sc), exp_sy]
		var drawn_top := int(round(gr.position.y)) + top_r * 3
		if drawn_top != exp_dt or drawn_top < 0:
			sv.free(); return "front #%d drawn_top=%d != %d" % [dex, drawn_top, exp_dt]
		# Move-effect endpoints aimed at foe (side=0) and from foe (side=1) use (704, 288 - 1.5*vis_h).
		fx.call("start_effect", {"move_id": 33, "side": 0, "override_kind": "special"})
		var dst_s: Vector2 = (fx.call("get_endpoints") as Dictionary)["dst_screen"] as Vector2
		fx.call("start_effect", {"move_id": 33, "side": 1, "override_kind": "special"})
		var src_s: Vector2 = (fx.call("get_endpoints") as Dictionary)["src_screen"] as Vector2
		fx.call("reset")
		if not _vec_exact(dst_s, Vector2(704.0, exp_cy)) or not _vec_exact(src_s, Vector2(704.0, exp_cy)):
			sv.free(); return "move effect foe center #%d got dst=%s src=%s != (704, %.2f)" % [dex, str(dst_s), str(src_s), exp_cy]

	# Synthetic front overflow check: at x3 #716 drawn_top == 0 (never past top).
	if not _vec_exact(scene.call("compute_battler_sprite_origin", true, 65) as Vector2, Vector2(24, 54)) \
		or not _vec_exact(scene.call("compute_battler_sprite_origin", true, 95) as Vector2, Vector2(24, 24)):
		sv.free(); return "player back sprite origin vector mismatch"
	# Both sides stand equally deep on their circles: the feet are as many rows below the circle's top on one side as on the other.
	var own_depth := float((scene.get("PLAYER_FOOT_CENTER") as Vector2i).y) - (canvas.get_node("BackgroundLayer/PlayerPlatform") as Control).position.y
	var foe_depth := float((scene.get("OPP_FOOT_CENTER") as Vector2i).y) - (canvas.get_node("BackgroundLayer/OpponentPlatform") as Control).position.y
	if own_depth != foe_depth:
		sv.free(); return "your side stands %.0f rows down its circle, the foe %.0f" % [own_depth, foe_depth]
	# A foe that Mega Evolves keeps its own number: the picture never comes from your side.
	scene.call("_enqueue_timeline", [{"ev": {"k": "mega", "side": 1, "pokemon_id": 10076}, "messages": []}], {"player": {"dex": 716}, "enemy": {"dex": 376}})
	var mega_steps: Array = [(scene.call("get_animator") as RefCounted).get("_cur")] + ((scene.call("get_animator") as RefCounted).get("_queue") as Array)     # the first step starts at once, so it's no longer in the queue
	mega_steps = mega_steps.filter(func(st: Dictionary) -> bool: return str(st.get("type", "")) == "mega")
	if mega_steps.size() != 1 or int((mega_steps[0] as Dictionary).get("dex", 0)) != 376:
		sv.free(); return "a foe's Mega Evolution drew %s, not the foe's #376" % str(mega_steps)
	var mega_x := (scene.call("mega_picture", 6, 10034) as Dictionary).get("sprite", {}) as Dictionary
	var mega_y := (scene.call("mega_picture", 6, 10035) as Dictionary).get("sprite", {}) as Dictionary
	if int(mega_x.get("dex", 0)) != 10034 or int(mega_y.get("dex", 0)) != 10035:
		sv.free(); return "#6's two Megas ask for the same picture: %s and %s" % [str(mega_x), str(mega_y)]
	(scene.call("get_animator") as RefCounted).call("reset")
	scene.call("_render_healthbox", true, {"dex": 716, "gender": 0, "hp": 100, "max_hp": 100, "level": 50})
	if not _rect_exact(ps.get_global_rect(), Rect2(96, 96, 384, 384)):
		var bgr := ps.get_global_rect(); sv.free(); return "player back #716 global rect=%s != (96,96,384,384)" % str(bgr)

	# Animator checks: intro slide, sendout/switch_in slide, hit_blink jitter, stat_change mask, break-free x3 rest, faint strict crop.
	var anim: RefCounted = scene.call("get_animator") as RefCounted
	scene.call("_render_healthbox", false, {"dex": 321, "gender": 2, "hp": 100, "max_hp": 100, "level": 30})
	var rest_321 := es.get_global_rect()
	anim.call("enqueue_step", {"type": "intro_slide", "sprite_index": 0, "enemy_dex": 321})
	while bool(anim.call("is_busy")): anim.call("step_frame")
	if not _rect_exact(ehb.get_global_rect(), Rect2(0, 24, 176, 30)) or not _rect_exact(es.get_global_rect(), rest_321):
		var eg := ehb.get_global_rect(); var sg := es.get_global_rect(); sv.free(); return "intro_slide end mismatch: ehb=%s es=%s" % [str(eg), str(sg)]
	anim.call("enqueue_step", {"type": "switch_in", "side": 0, "dex": 716})
	while bool(anim.call("is_busy")): anim.call("step_frame")
	if not _rect_exact(phb.get_global_rect(), Rect2(784, 528, 176, 50)):
		var pg := phb.get_global_rect(); sv.free(); return "switch_in player bar end mismatch: %s" % str(pg)
	# Hit blink jitters +-4 screen px and returns to rest y (24 foe, 528 player).
	anim.call("enqueue_step", {"type": "hit_blink", "side": 1})
	var saw_jitter := false
	while bool(anim.call("is_busy")):
		anim.call("step_frame")
		if absf(ehb.get_global_rect().position.y - 24.0 - 4.0) <= 0.01: saw_jitter = true
	if not saw_jitter or not _rect_exact(ehb.get_global_rect(), Rect2(0, 24, 176, 30)):
		sv.free(); return "hit_blink foe bar jitter +-4 screen px failed"
	anim.call("enqueue_step", {"type": "hit_blink", "side": 0})
	var saw_pj := false
	while bool(anim.call("is_busy")):
		anim.call("step_frame")
		if absf(phb.get_global_rect().position.y - 528.0 - 4.0) <= 0.01: saw_pj = true
	if not saw_pj or not _rect_exact(phb.get_global_rect(), Rect2(784, 528, 176, 50)):
		sv.free(); return "hit_blink player bar jitter +-4 screen px failed"
	# Stat change sweep inherits x3 and covers full 0..96 local drawn rect.
	anim.call("enqueue_step", {"type": "stat_change", "side": 1, "stat": "atk", "amount": 1, "is_up": true})
	anim.call("step_frame")
	var sm := es.get_node("StatMask") as TextureRect
	if es.clip_children != CanvasItem.CLIP_CHILDREN_AND_DRAW or not sm.visible or sm.position.y > 0.0 or sm.position.y + sm.size.y < 96.0:
		sv.free(); return "stat_change sweep did not cover EnemySprite local rect"
	while bool(anim.call("is_busy")): anim.call("step_frame")
	# Catch break-free restores exact x3 (0.75) rest rectangle.
	anim.call("enqueue_step", {"type": "catch", "item_id": 4, "shakes": 2, "caught": false, "enemy_dex": 321})
	while bool(anim.call("is_busy")): anim.call("step_frame")
	if not es.visible or not _vec_exact(es.scale, Vector2(0.75, 0.75)) or not _rect_exact(es.get_global_rect(), rest_321):
		var bg_sc := es.scale; var bg_r := es.get_global_rect(); sv.free(); return "catch break-free did not restore x3 rest rect: scale=%s rect=%s exp=%s" % [str(bg_sc), str(bg_r), str(rest_321)]
	# Faint crops strictly at y=288 (foe) and y=480 (player) on every single frame and ends hidden.
	for fdex in [716, 327]:
		scene.call("_render_healthbox", false, {"dex": fdex, "gender": 0 if fdex == 716 else 1, "hp": 100, "max_hp": 100, "level": 50})
		anim.call("enqueue_step", {"type": "faint", "side": 1, "dex": fdex})
		while bool(anim.call("is_busy")):
			anim.call("step_frame")
			if es.visible and es.get_global_rect().end.y > 288.01:
				var by := es.get_global_rect().end.y; sv.free(); return "foe #%d faint drew below feet line 288: %.2f" % [fdex, by]
		if es.visible or not _vec_exact(es.scale, Vector2(0.75, 0.75)):
			sv.free(); return "foe #%d faint did not end hidden at x3" % fdex
	scene.call("_render_healthbox", true, {"dex": 716, "gender": 0, "hp": 100, "max_hp": 100, "level": 50})
	anim.call("enqueue_step", {"type": "faint", "side": 0, "dex": 716})
	while bool(anim.call("is_busy")):
		anim.call("step_frame")
		if ps.visible and ps.get_global_rect().end.y > 480.01:
			var pby := ps.get_global_rect().end.y; sv.free(); return "player faint drew below feet line 480: %.2f" % pby
	if ps.visible: sv.free(); return "player faint did not end hidden"
	# LevelUpBox draws above bars and strip.
	var lub := canvas.get_node("LevelUpBox")
	if lub.get_index() <= ehb.get_index() or lub.get_index() <= phb.get_index() or lub.get_index() <= canvas.get_node("BottomBox").get_index():
		sv.free(); return "LevelUpBox must draw above bars and bottom strip"
	sv.free()
	return ""


func _case_decision110_five_mockup_states_and_bars() -> String:
	var font_scr: GDScript = load("res://ui/emerald_font.gd") as GDScript
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control
	sv.add_child(scene)
	scene.call("set_battle_cache_dir", EMPTY_CACHE_DIR, true)
	var canvas := scene.get_node("EmeraldCanvas") as Control
	var ehb := canvas.get_node("EnemyHealthbox") as Control
	var phb := canvas.get_node("PlayerHealthbox") as Control
	var empty_c := Color8(64, 64, 80, 255)

	# 1. Verify all 18 pinned TYPE_COLORS + unknown fallback.
	var exp_types := {
		"normal": Color8(168, 168, 120), "fire": Color8(240, 128, 48), "water": Color8(104, 144, 240), "electric": Color8(248, 208, 48),
		"grass": Color8(120, 200, 80), "ice": Color8(152, 216, 216), "fighting": Color8(192, 48, 40), "poison": Color8(160, 64, 160),
		"ground": Color8(224, 192, 104), "flying": Color8(168, 144, 240), "psychic": Color8(248, 88, 136), "bug": Color8(168, 184, 32),
		"rock": Color8(184, 160, 56), "ghost": Color8(112, 88, 152), "dragon": Color8(112, 56, 248), "dark": Color8(112, 88, 72),
		"steel": Color8(184, 184, 208), "fairy": Color8(238, 153, 172),
	}
	var got_types: Dictionary = scene.get("TYPE_COLORS") as Dictionary
	if got_types.size() != 18: sv.free(); return "TYPE_COLORS expected 18 entries, got %d" % got_types.size()
	for tk in exp_types.keys():
		if not got_types.has(tk) or not _col8_exact(got_types[tk] as Color, exp_types[tk] as Color, 0):
			sv.free(); return "TYPE_COLORS[%s] mismatch" % str(tk)
	var unk_tag: Image = (scene.call("_build_type_tag_texture", "cosmic") as Texture2D).get_image()
	if not _col8_exact(unk_tag.get_pixel(1, 1), Color8(150, 150, 150, 255), 0):
		sv.free(); return "unknown type tag fallback != (150,150,150)"

	# 2. Panel fill, border, cut corners & flush edges (176x30 foe, 176x50 player, 960x56 strip, 96x105 LevelUpBox).
	var e_box := (ehb.get_node("BoxTex") as TextureRect).texture.get_image()
	var p_box := (phb.get_node("BoxTex") as TextureRect).texture.get_image()
	var s_box := (canvas.get_node("BottomBox/MessagePanel/PanelTex") as TextureRect).texture.get_image()
	var l_box := (canvas.get_node("LevelUpBox") as TextureRect).texture.get_image()
	if e_box.get_size() != Vector2i(176, 30) or not _col8_exact(e_box.get_pixel(0, 10), Color8(18, 22, 34, 205), 0) or not _col8_exact(e_box.get_pixel(175, 10), Color8(110, 120, 150, 230), 0) \
		or e_box.get_pixel(175, 0).a8 != 0 or e_box.get_pixel(175, 29).a8 != 0 or e_box.get_pixel(0, 0).a8 != 230:
		sv.free(); return "EnemyHealthbox panel edges/cut-corners mismatch"
	if p_box.get_size() != Vector2i(176, 50) or not _col8_exact(p_box.get_pixel(175, 10), Color8(18, 22, 34, 205), 0) or not _col8_exact(p_box.get_pixel(0, 10), Color8(110, 120, 150, 230), 0) \
		or p_box.get_pixel(0, 0).a8 != 0 or p_box.get_pixel(0, 49).a8 != 0 or p_box.get_pixel(175, 0).a8 != 230:
		sv.free(); return "PlayerHealthbox panel edges/cut-corners mismatch"
	if s_box.get_size() != Vector2i(960, 56) or not _col8_exact(s_box.get_pixel(10, 0), Color8(110, 120, 150, 230), 0) or not _col8_exact(s_box.get_pixel(10, 20), Color8(18, 22, 34, 205), 0):
		sv.free(); return "BottomBox strip edge/fill mismatch"
	if l_box.get_size() != Vector2i(96, 105) or not _col8_exact(l_box.get_pixel(95, 20), Color8(18, 22, 34, 205), 0) or not _col8_exact(l_box.get_pixel(0, 20), Color8(110, 120, 150, 230), 0) \
		or l_box.get_pixel(0, 0).a8 != 0 or l_box.get_pixel(0, 104).a8 != 0 or l_box.get_pixel(95, 0).a8 != 230 or l_box.get_pixel(95, 104).a8 != 230:
		sv.free(); return "LevelUpBox dark panel edges/cut-corners mismatch"

	# 3. Draw all 4 Decision 113 mockup states (main, moves, moves_long, msg; strictly valid species genders!).
	var states := [
		{"id": "main", "bg": "grass", "foe": {"dex": 716, "gender": 0, "level": 50, "hp": 100, "max_hp": 100, "status_label": "", "species_caught": true}, "me": {"dex": 328, "gender": 1, "level": 5, "hp": 20, "max_hp": 20, "exp_ratio": 0.3, "stamina": 100, "stamina_max": 100, "status_label": ""}, "mode": "main"},
		{"id": "moves", "bg": "grass", "foe": {"dex": 740, "gender": 1, "level": 100, "hp": 15, "max_hp": 100, "status_label": "BRN"}, "me": {"dex": 740, "gender": 2, "level": 100, "hp": 245, "max_hp": 714, "exp_ratio": 0.85, "stamina": 30, "stamina_max": 100, "status_label": "PAR"}, "mode": "moves", "mega": true, "moves": [
			{"move_id": 707, "name_template": "{move:707}", "type": "ground", "pp": 0, "max_pp": 10, "usable": false},
			{"move_id": 717, "name_template": "{move:717}", "type": "fairy", "pp": 5, "max_pp": 5, "usable": true},
			{"move_id": 53, "name_template": "{move:53}", "type": "fire", "pp": 15, "max_pp": 15, "usable": true},
		]},
		{"id": "moves_long", "bg": "pond", "foe": {"dex": 321, "gender": 2, "level": 30, "hp": 45, "max_hp": 100, "status_label": ""}, "me": {"dex": 856, "gender": 2, "level": 12, "hp": 31, "max_hp": 34, "exp_ratio": 0.7, "stamina": 100, "stamina_max": 100, "status_label": ""}, "mode": "moves", "mega": false, "moves": [
			{"move_id": 93, "name_template": "{move:93}", "type": "psychic", "pp": 25, "max_pp": 25, "usable": true},
			{"move_id": 574, "name_template": "{move:574}", "type": "fairy", "pp": 13, "max_pp": 15, "usable": true},
			{"move_id": 345, "name_template": "{move:345}", "type": "grass", "pp": 20, "max_pp": 20, "usable": true},
			{"move_id": 270, "name_template": "{move:270}", "type": "normal", "pp": 20, "max_pp": 20, "usable": true},
		]},
		{"id": "msg", "bg": "plain", "foe": {"dex": 384, "gender": 0, "level": 70, "hp": 100, "max_hp": 100, "status_label": "PAR", "species_caught": true}, "me": {"dex": 607, "gender": 1, "level": 41, "hp": 88, "max_hp": 102, "exp_ratio": 0.1, "stamina": 62, "stamina_max": 100, "status_label": ""}, "mode": "msg"},
	]
	for st in states:
		var fd: Dictionary = st["foe"]; var md: Dictionary = st["me"]
		var snap := {"is_wild": true, "can_flee": true, "enemy": fd, "player": md, "moves": st.get("moves", []), "can_mega_evo": bool(st.get("mega", false)), "has_keystone": bool(st.get("mega", false))}
		scene.set("_last_snapshot", snap)
		scene.call("apply_background_id", str(st["bg"]), false)
		scene.call("_render_healthbox", false, fd); scene.call("_render_healthbox", true, md)
		if str(st["id"]) == "main" and not (ehb.get_node("CaughtBallIcon") as Control).visible:
			sv.free(); return "main CaughtBallIcon should show when wild caught with no status"
		if str(st["id"]) == "msg" and ((ehb.get_node("CaughtBallIcon") as Control).visible or not (ehb.get_node("StatusIcon") as Control).visible):
			sv.free(); return "msg StatusIcon must replace CaughtBallIcon when status present"
		var mode := str(st["mode"])
		scene.call("_hide_menus")
		(scene.get("_focus_buttons") as Array).clear()
		if mode == "main":
			scene.call("_render_main_menu", snap); scene.call("_focus_first_enabled")
			var fb_i := (canvas.get_node("BottomBox/MainMenu/ActionMenu/FightButton/LabelTex") as TextureRect).texture.get_image()
			var bb_i := (canvas.get_node("BottomBox/MainMenu/ActionMenu/BagButton/LabelTex") as TextureRect).texture.get_image()
			if fb_i.get_size() != Vector2i(100, 22) or not _col8_exact(fb_i.get_pixel(5, 0), Color8(255, 115, 49, 255), 0) or not _col8_exact(fb_i.get_pixel(2, 2), Color8(70, 66, 60, 245), 0) \
				or not _col8_exact(bb_i.get_pixel(5, 0), Color8(96, 106, 134, 255), 0) or not _col8_exact(bb_i.get_pixel(2, 2), Color8(44, 50, 68, 235), 0):
				sv.free(); return "main button colours/size mismatch"
		elif mode == "moves":
			scene.set("_mega_armed", bool(st.get("mega", false)))
			scene.call("_render_fight_menu", snap); scene.call("_focus_first_enabled")
			var is_m_zero := (str(st["id"]) == "moves")
			var sel_slot := 1 if is_m_zero else 0
			var ms_i := (canvas.get_node("BottomBox/FightMenu/MoveButton%d/LabelTex" % sel_slot) as TextureRect).texture.get_image()
			var ms_ty := str(((st["moves"] as Array)[sel_slot] as Dictionary)["type"])
			var tc: Color = exp_types[ms_ty] as Color
			var exp_fill := Color8(44, 50, 68, 235).lerp(tc, 0.30); exp_fill.a = Color8(44, 50, 68, 235).a
			if ms_i.get_size() != Vector2i(176, 22) or not _col8_exact(ms_i.get_pixel(5, 0), Color8(255, 115, 49, 255), 0) \
				or not _col8_exact(ms_i.get_pixel(2, 2), tc, 0) or not _col8_exact(ms_i.get_pixel(4, 19), tc, 0) \
				or not _col8_exact(ms_i.get_pixel(6, 10), exp_fill, 1):
				sv.free(); return "%s MoveButton%d edge/stripe/tint mismatch" % [str(st["id"]), sel_slot]
			var tag_i := (canvas.get_node("BottomBox/FightMenu/MoveTypeLabel") as TextureRect).texture.get_image()
			if tag_i.get_size() != Vector2i(100, 22) or not _col8_exact(tag_i.get_pixel(5, 0), Color8(30, 30, 40, 255), 0) or not _col8_exact(tag_i.get_pixel(1, 1), tc, 0):
				sv.free(); return "%s type tag colour/size mismatch" % str(st["id"])
			# Verify inline PP ink directly inside MoveButton0 (red at 0 PP, white otherwise).
			var m0_i := (canvas.get_node("BottomBox/FightMenu/MoveButton0/LabelTex") as TextureRect).texture.get_image()
			var want_pp := Color8(248, 88, 56, 255) if int(((st["moves"] as Array)[0] as Dictionary)["pp"]) <= 0 else Color8(255, 255, 255, 255)
			if not _has_color_in_rect(m0_i, Rect2i(122, 6, 48, 14), want_pp):
				sv.free(); return "%s MoveButton0 inline PP ink mismatch" % str(st["id"])
			if is_m_zero:
				if not _has_color_in_rect(ms_i, Rect2i(122, 6, 48, 14), Color8(255, 255, 255, 255)):
					sv.free(); return "moves MoveButton1 white inline PP missing"
				var m3_i := (canvas.get_node("BottomBox/FightMenu/MoveButton3/LabelTex") as TextureRect).texture.get_image()
				if not _col8_exact(m3_i.get_pixel(50, 10), Color8(44, 50, 68, 235), 0) or _has_color_in_rect(m3_i, Rect2i(122, 6, 48, 14), Color8(255, 255, 255, 255)):
					sv.free(); return "moves empty MoveButton3 fill/no-PP mismatch"
				var mg_i := (canvas.get_node("BottomBox/FightMenu/MegaLine/LabelTex") as TextureRect).texture.get_image()
				if mg_i.get_size() != Vector2i(100, 22) or not _col8_exact(mg_i.get_pixel(5, 0), Color8(173, 115, 24, 255), 0) \
					or not _col8_exact(mg_i.get_pixel(2, 2), Color8(255, 231, 57, 255), 0) \
					or not _has_color_in_rect(mg_i, Rect2i(20, 4, 60, 16), Color8(66, 66, 66, 255)) \
					or not _has_color_in_rect(mg_i, Rect2i(20, 4, 60, 16), Color8(206, 173, 8, 255)):
					sv.free(); return "moves armed MEGA colours/shadow (206,173,8) mismatch"
				var bk_i := (canvas.get_node("BottomBox/FightMenu/BackButton/LabelTex") as TextureRect).texture.get_image()
				if bk_i.get_size() != Vector2i(100, 22) or not _col8_exact(bk_i.get_pixel(5, 0), Color8(96, 106, 134, 255), 0) or not _col8_exact(bk_i.get_pixel(2, 2), Color8(44, 50, 68, 235), 0):
					sv.free(); return "moves BackButton plain colours mismatch"
		else:
			(canvas.get_node("BottomBox/MessagePanel") as Control).visible = true
			scene.call("_render_msg_window_text", "Wild #384 appeared!", true)
		var lv_s := "%s%d" % [str(font_scr.get("LV_TOKEN")), int(fd["level"])]
		var hp_s := "%d/%d" % [int(md["hp"]), int(md["max_hp"])]
		var nm_s := "#%d" % int(fd["dex"]) + ("♂" if int(fd["gender"]) == 1 else ("♀" if int(fd["gender"]) == 2 else ""))
		if int(font_scr.call("measure_text", nm_s, "normal", EMPTY_CACHE_DIR, true)) > 126 \
			or int(font_scr.call("measure_text", lv_s, "normal", EMPTY_CACHE_DIR, true)) > 32 \
			or int(font_scr.call("measure_text", hp_s, "normal", EMPTY_CACHE_DIR, true)) > 64:
			sv.free(); return "%s text width exceeded box" % str(st["id"])

	# 4. Sampled bar filled-pixel counts & two-tone rows at 3+ fractions each (HP 116, EXP 160, Weariness 160).
	for hpv in [[100, 100, 116, Color8(112, 248, 168), Color8(88, 208, 128)], [45, 100, 52, Color8(248, 224, 56), Color8(200, 168, 8)], [15, 100, 17, Color8(248, 88, 56), Color8(168, 64, 72)]]:
		scene.call("_render_healthbox", false, {"dex": 327, "gender": 1, "level": 10, "hp": int(hpv[0]), "max_hp": int(hpv[1])})
		var hi := (ehb.get_node("HpBar") as TextureRect).texture.get_image()
		if hi.get_size() != Vector2i(116, 4) or _count_bar_filled(hi, 0, empty_c) != int(hpv[2]) \
			or not _col8_exact(hi.get_pixel(0, 0), hpv[3] as Color, 0) or not _col8_exact(hi.get_pixel(0, 2), hpv[3] as Color, 0) \
			or not _col8_exact(hi.get_pixel(0, 3), hpv[4] as Color, 0):
			sv.free(); return "HP bar pixels/two-tone mismatch for %d/%d" % [int(hpv[0]), int(hpv[1])]
	for expv in [[0.1, 16], [0.3, 48], [0.7, 112], [0.85, 136]]:
		scene.call("_render_healthbox", true, {"dex": 328, "gender": 1, "level": 10, "hp": 20, "max_hp": 20, "exp_ratio": float(expv[0]), "stamina": 100, "stamina_max": 100})
		var ei := (phb.get_node("ExpBar") as TextureRect).texture.get_image()
		if ei.get_size() != Vector2i(160, 2) or _count_bar_filled(ei, 0, empty_c) != int(expv[1]) \
			or not _col8_exact(ei.get_pixel(0, 0), Color8(64, 200, 248), 0) or not _col8_exact(ei.get_pixel(0, 1), Color8(40, 128, 216), 0):
			sv.free(); return "EXP bar pixels/colors mismatch for %.2f" % float(expv[0])
	for wv in [[100, 160, Color8(115, 255, 173), Color8(90, 214, 132)], [62, 99, Color8(115, 255, 173), Color8(90, 214, 132)], [30, 48, Color8(255, 231, 57), Color8(206, 173, 8)], [15, 24, Color8(255, 90, 57), Color8(173, 66, 74)]]:
		scene.call("_render_healthbox", true, {"dex": 328, "gender": 1, "level": 10, "hp": 20, "max_hp": 20, "exp_ratio": 0.0, "stamina": int(wv[0]), "stamina_max": 100})
		var wi := (phb.get_node("WearinessBar") as TextureRect).texture.get_image()
		if wi.get_size() != Vector2i(160, 2) or _count_bar_filled(wi, 0, empty_c) != int(wv[1]) \
			or not _col8_exact(wi.get_pixel(0, 0), wv[2] as Color, 0) or not _col8_exact(wi.get_pixel(0, 1), wv[3] as Color, 0):
			sv.free(); return "Weariness bar mismatch for stamina=%d" % int(wv[0])

	# 5. Optional read-only 905-species overflow report check (ALL ZEROS under Decision 113!).
	var ov_cache := OS.get_environment("TENTH_SPRING_OVERFLOW_CACHE").strip_edges()
	if not ov_cache.is_empty() and FileAccess.file_exists(ov_cache.path_join("sprites/front/716.png")) and FileAccess.file_exists(ov_cache.path_join("sprites/front/905.png")):
		var foe_r := Rect2i(0, 24, 176, 30); var own_r := Rect2i(784, 528, 176, 50); var strip_r := Rect2i(0, 584, 960, 56); var lu_r := Rect2i(864, 417, 96, 105)
		var ft := 0; var f_foe := 0; var f_own := 0; var f_st := 0; var f_lu := 0
		var bt := 0; var b_foe := 0; var b_own := 0; var b_st := 0; var b_lu := 0; var max_b := 0
		var es_scale_s := int(round((canvas.get_node("EnemySprite") as Control).scale.x * 4.0))
		for dex in range(1, 906):
			var fi := (AssetDBRef.sprite_front(dex, false, "", ov_cache, false) as Texture2D).get_image()
			var bi := (AssetDBRef.sprite_back(dex, false, "", ov_cache, false) as Texture2D).get_image()
			var fb: Vector2i = scene.call("_measure_texture_vertical_bounds", ImageTexture.create_from_image(fi)) as Vector2i
			var bb: Vector2i = scene.call("_measure_texture_vertical_bounds", ImageTexture.create_from_image(bi)) as Vector2i
			var fo := Vector2i(704 - fi.get_width() * es_scale_s / 2, 288 - (fb.y + 1) * es_scale_s)
			var bo := Vector2i(288 - bi.get_width() * 4 / 2, 480 - (bb.y + 1) * 4)
			if fo.y + fb.x * es_scale_s < 0: ft += 1
			if bo.y + bb.x * 4 < 0: bt += 1
			if _opaque_overlap_area(fi, es_scale_s, fo, foe_r) > 0: f_foe += 1
			if _opaque_overlap_area(fi, es_scale_s, fo, own_r) > 0: f_own += 1
			if _opaque_overlap_area(fi, es_scale_s, fo, strip_r) > 0: f_st += 1
			if _opaque_overlap_area(fi, es_scale_s, fo, lu_r) > 0: f_lu += 1
			var ba := _opaque_overlap_area(bi, 4, bo, foe_r)
			if ba > 0: b_foe += 1; max_b = maxi(max_b, ba)
			if _opaque_overlap_area(bi, 4, bo, own_r) > 0: b_own += 1
			if _opaque_overlap_area(bi, 4, bo, strip_r) > 0: b_st += 1
			if _opaque_overlap_area(bi, 4, bo, lu_r) > 0: b_lu += 1
		if ft != 0 or f_foe != 0 or f_own != 0 or f_st != 0 or f_lu != 0 or bt != 0 or b_foe != 0 or b_own != 0 or b_st != 0 or b_lu != 0 or max_b != 0:
			sv.free(); return "905 overflow expected all zeros: front=(%d,%d,%d,%d,lu=%d) back=(%d,%d,%d,%d,lu=%d) max=%d" % [ft, f_foe, f_own, f_st, f_lu, bt, b_foe, b_own, b_st, b_lu, max_b]
		print("OVERFLOW_905_OK front=0/0/0/0 back=0/0/0/0 lu=0/0 max_px=0")
	else:
		print("SKIPPED 905 overflow check — TENTH_SPRING_OVERFLOW_CACHE not set")
	sv.free()
	return ""


func _has_color_in_rect(img: Image, r: Rect2i, col: Color, tol: int = 0) -> bool:
	var x1 := mini(img.get_width(), r.end.x); var y1 := mini(img.get_height(), r.end.y)
	for py in range(maxi(0, r.position.y), y1):
		for px in range(maxi(0, r.position.x), x1):
			if _col8_exact(img.get_pixel(px, py), col, tol): return true
	return false


func _ink_y_span(img: Image, r: Rect2i, col: Color, tol: int = 0) -> Vector2i:
	var top := -1; var bot := -1
	var x1 := mini(img.get_width(), r.end.x); var y1 := mini(img.get_height(), r.end.y)
	for py in range(maxi(0, r.position.y), y1):
		for px in range(maxi(0, r.position.x), x1):
			if _col8_exact(img.get_pixel(px, py), col, tol):
				if top < 0: top = py
				bot = py; break
	return Vector2i(top, bot)


func _first_glyph_y_span(img: Image, r: Rect2i, col: Color) -> Vector2i:
	var x0 := -1; var x1 := mini(img.get_width(), r.end.x); var y1 := mini(img.get_height(), r.end.y)
	for px in range(maxi(0, r.position.x), x1):
		for py in range(maxi(0, r.position.y), y1):
			if _col8_exact(img.get_pixel(px, py), col, 0): x0 = px; break
		if x0 >= 0: break
	if x0 < 0: return Vector2i(-1, -1)
	return _ink_y_span(img, Rect2i(x0, r.position.y, mini(4, x1 - x0), r.size.y), col)


func _verify_drawn_caps_and_font_sizes(cache_dir: String, tag: String) -> String:
	var white := Color8(255, 255, 255, 255); var hp_ink := Color8(248, 176, 64, 255)
	var pp_red := Color8(248, 88, 56, 255); var dark := Color8(66, 66, 66, 255); var dis := Color8(148, 148, 156, 255)
	var mega_idle := Color8(200, 196, 212, 255)
	AssetDBRef.clear_memory_cache()
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control
	sv.add_child(scene); scene.call("set_battle_cache_dir", cache_dir, false)
	var c := scene.get_node("EmeraldCanvas") as Control
	var ehb := c.get_node("EnemyHealthbox") as Control; var phb := c.get_node("PlayerHealthbox") as Control
	var snap := {
		"is_wild": true, "can_flee": true, "can_mega_evo": true, "has_keystone": true,
		"enemy": {"dex": 716, "name": "ALPHA", "gender": 0, "level": 50, "hp": 100, "max_hp": 100},
		"player": {"dex": 328, "name": "BRAVO", "gender": 1, "level": 100, "hp": 245, "max_hp": 714, "exp_ratio": 0.3, "stamina": 100, "stamina_max": 100},
		"moves": [
			{"move_id": 707, "name": "ALPHA HIT", "type": "ground", "pp": 0, "max_pp": 10, "usable": false},
			{"move_id": 717, "name": "BRAVO RAY", "type": "fairy", "pp": 5, "max_pp": 5, "usable": true},
			{"move_id": 53, "name": "GAMMA BEAM", "type": "fire", "pp": 15, "max_pp": 15, "usable": true},
		],
	}
	scene.set("_last_snapshot", snap)
	scene.call("_render_healthbox", false, snap["enemy"]); scene.call("_render_healthbox", true, snap["player"])
	# [label, TextureRect, screen_y, color, scan_rect, exp_caps_top, exp_h, first_glyph_only]
	var checks: Array = [
		["foe NameBox", ehb.get_node("NameBox"), 28, white, Rect2i(0, 0, 126, 16), 29, 9, false],
		["foe LevelBox", ehb.get_node("LevelBox"), 28, white, Rect2i(0, 0, 32, 16), 29, 9, false],
		["foe HpLabelTex", ehb.get_node("HpLabelTex"), 41, hp_ink, Rect2i(0, 0, 16, 13), 42, 7, false],
		["player NameBox", phb.get_node("NameBox"), 532, white, Rect2i(0, 0, 126, 16), 533, 9, false],
		["player LevelBox", phb.get_node("LevelBox"), 532, white, Rect2i(0, 0, 32, 16), 533, 9, false],
		["player HpLabelTex", phb.get_node("HpLabelTex"), 545, hp_ink, Rect2i(0, 0, 16, 13), 546, 7, false],
		["player HpNumbers", phb.get_node("HpNumbers"), 555, white, Rect2i(0, 0, 64, 16), 556, 9, true],
	]
	scene.call("_render_msg_window_text", "Wild ALPHA appeared!", true)
	var mw_1 := (c.get_node("BottomBox/MessagePanel/MsgWindow") as TextureRect).texture.get_image()
	var sp_w := _first_glyph_y_span(mw_1, Rect2i(0, 0, 16, 32), white)
	if 598 + sp_w.x != 607 or (sp_w.y - sp_w.x + 1) != 9:
		sv.free(); return "[%s] MsgWindow 1-line 'Wild' caps=%d span=%d != (607, 9)" % [tag, 598 + sp_w.x, sp_w.y - sp_w.x + 1]
	scene.call("_render_msg_window_text", "FIRST LINE\nSECOND LINE", false)
	var mw_2 := (c.get_node("BottomBox/MessagePanel/MsgWindow") as TextureRect).texture.get_image()
	var s2a := _ink_y_span(mw_2, Rect2i(0, 0, 120, 16), white); var s2b := _ink_y_span(mw_2, Rect2i(0, 16, 120, 16), white)
	if 598 + s2a.x != 599 or 598 + s2b.x != 615 or (s2a.y - s2a.x + 1) != 9 or (s2b.y - s2b.x + 1) != 9:
		sv.free(); return "[%s] MsgWindow 2-line caps=(%d,%d) != (599,615)" % [tag, 598 + s2a.x, 598 + s2b.x]
	scene.call("_render_main_menu", snap); scene.call("_focus_first_enabled")
	var ap_i := (c.get_node("BottomBox/MainMenu/ActionPrompt") as TextureRect).texture.get_image()
	var sp_ap := _first_glyph_y_span(ap_i, Rect2i(0, 0, 16, 32), white)
	if 598 + sp_ap.x != 607 or (sp_ap.y - sp_ap.x + 1) != 9 or _has_color_in_rect(ap_i, Rect2i(0, 0, 600, 8), white) or _has_color_in_rect(ap_i, Rect2i(0, 22, 600, 10), white):
		sv.free(); return "[%s] ActionPrompt single-line caps=%d span=%d != (607, 9)" % [tag, 598 + sp_ap.x, sp_ap.y - sp_ap.x + 1]
	for bspec in [["FightButton", 588], ["BagButton", 588], ["PokemonButton", 614], ["RunButton", 614]]:
		var b_tr := c.get_node("BottomBox/MainMenu/ActionMenu/%s/LabelTex" % str(bspec[0])) as TextureRect
		var by := int(bspec[1])
		checks.append([str(bspec[0]), b_tr, by, white, Rect2i(10, 1, 80, 20), by + 6, 9, false])
	scene.set("_mega_armed", false); scene.call("_hide_menus"); (scene.get("_focus_buttons") as Array).clear()
	scene.call("_render_fight_menu", snap); scene.call("_focus_first_enabled")
	var mi_span := _ink_y_span((c.get_node("BottomBox/FightMenu/MegaLine/LabelTex") as TextureRect).texture.get_image(), Rect2i(10, 1, 80, 20), mega_idle)
	if 588 + mi_span.x != 594 or (mi_span.y - mi_span.x + 1) != 9:
		sv.free(); return "[%s] MegaLine idle caps=%d h=%d != (594, 9)" % [tag, 588 + mi_span.x, mi_span.y - mi_span.x + 1]
	scene.set("_mega_armed", true); scene.call("_render_mega_line")
	checks.append(["MoveButton0 name", c.get_node("BottomBox/FightMenu/MoveButton0/LabelTex"), 588, dis, Rect2i(10, 1, 100, 20), 594, 9, false])
	checks.append(["MoveButton0 PP", c.get_node("BottomBox/FightMenu/MoveButton0/LabelTex"), 588, pp_red, Rect2i(122, 1, 48, 20), 596, 7, true])
	checks.append(["MoveButton1 name", c.get_node("BottomBox/FightMenu/MoveButton1/LabelTex"), 588, white, Rect2i(10, 1, 100, 20), 594, 9, false])
	checks.append(["MoveButton1 PP", c.get_node("BottomBox/FightMenu/MoveButton1/LabelTex"), 588, white, Rect2i(122, 1, 48, 20), 596, 7, true])
	checks.append(["MoveButton2 name", c.get_node("BottomBox/FightMenu/MoveButton2/LabelTex"), 614, white, Rect2i(10, 1, 100, 20), 620, 9, false])
	checks.append(["MoveButton2 PP", c.get_node("BottomBox/FightMenu/MoveButton2/LabelTex"), 614, white, Rect2i(122, 1, 48, 20), 622, 7, true])
	checks.append(["MoveTypeLabel", c.get_node("BottomBox/FightMenu/MoveTypeLabel"), 588, white, Rect2i(10, 1, 80, 20), 594, 9, false])
	checks.append(["MegaLine armed", c.get_node("BottomBox/FightMenu/MegaLine/LabelTex"), 588, dark, Rect2i(10, 1, 80, 20), 594, 9, false])
	checks.append(["BackButton", c.get_node("BottomBox/FightMenu/BackButton/LabelTex"), 614, white, Rect2i(10, 1, 80, 20), 620, 9, false])
	for ck in checks:
		var tr := ck[1] as TextureRect
		if tr == null or tr.texture == null:
			sv.free(); return "[%s] %s texture is null" % [tag, str(ck[0])]
		var img := tr.texture.get_image()
		var span := _first_glyph_y_span(img, ck[4] as Rect2i, ck[3] as Color) if bool(ck[7]) else _ink_y_span(img, ck[4] as Rect2i, ck[3] as Color)
		var got_cap := int(ck[2]) + span.x; var got_h := span.y - span.x + 1
		if span.x < 0 or got_cap != int(ck[5]) or got_h != int(ck[6]):
			sv.free(); return "[%s] %s caps=%d h=%d != expected (%d, %d)" % [tag, str(ck[0]), got_cap, got_h, int(ck[5]), int(ck[6])]
	# Also verify dynamic _apply_visual_hp & _apply_visual_level_up stay in 'normal' (span=9).
	scene.call("_apply_visual_hp", true, 123, 714, 20); scene.call("_apply_visual_level_up", 99, 123, 714)
	var vhp_s := _first_glyph_y_span((phb.get_node("HpNumbers") as TextureRect).texture.get_image(), Rect2i(0, 0, 64, 16), white)
	var vlv_s := _ink_y_span((phb.get_node("LevelBox") as TextureRect).texture.get_image(), Rect2i(0, 0, 32, 16), white)
	if 555 + vhp_s.x != 556 or (vhp_s.y - vhp_s.x + 1) != 9 or 532 + vlv_s.x != 533 or (vlv_s.y - vlv_s.x + 1) != 9:
		sv.free(); return "[%s] _apply_visual_hp/level_up font size regressed from normal" % tag
	# Also verify LevelUpBox all 6 rows on page 1 & page 2 (caps 417 + 8 + 16*r, span 9).
	var anim: RefCounted = scene.call("get_animator") as RefCounted
	anim.call("enqueue_step", {"type": "level_up_box", "stat_deltas": {"hp": 99, "atk": 12, "def": 8, "spa": 5, "spd": 3, "spe": 1}, "new_stats": {"hp": 999, "atk": 300, "def": 250, "spa": 200, "spd": 180, "spe": 150}})
	for pg in [1, 2]:
		var st_i := (c.get_node("LevelUpBox/StatsText") as TextureRect).texture.get_image()
		for r in range(6):
			var ls := _ink_y_span(st_i, Rect2i(8, 7 + r * 16, 56, 16), white)
			var vs := _ink_y_span(st_i, Rect2i(64, 7 + r * 16, 24, 16), white)
			var exp_c := 417 + 8 + r * 16
			if 417 + ls.x != exp_c or (ls.y - ls.x + 1) != 9 or 417 + vs.x != exp_c or (vs.y - vs.x + 1) != 9:
				sv.free(); return "[%s] LevelUpBox p%d r%d label=(%d,%d) val=(%d,%d) != (%d,9)" % [tag, pg, r, 417 + ls.x, ls.y - ls.x + 1, 417 + vs.x, vs.y - vs.x + 1, exp_c]
		anim.call("handle_confirm_input")
	sv.free()
	return ""


func _case_decision113_caps_top_one_size_and_fit() -> String:
	var font_scr: GDScript = load("res://ui/emerald_font.gd") as GDScript
	var tok_scr: GDScript = load("res://ui/text_tokens.gd") as GDScript
	# 1. Synthetic dual-height font cache (normal 9-px caps rows 3..11 -> 1..9; small 7-px caps rows 4..10 -> 1..7).
	var abs_f := ProjectSettings.globalize_path(SYNTH_CACHE_DIR + "_d113_font")
	DataPackImporterRef._remove_dir_recursive(abs_f)
	DirAccess.make_dir_recursive_absolute(abs_f.path_join("battle_ui/font"))
	var sn := Image.create(256, 256, false, Image.FORMAT_RGBA8); sn.fill(Color(0, 0, 0, 0))
	var ss := Image.create(256, 256, false, Image.FORMAT_RGBA8); ss.fill(Color(0, 0, 0, 0))
	for code in range(1, 256):
		var gx := (code % 16) * 16; var gy := (code / 16) * 16
		for py in range(3, 12): sn.set_pixel(gx + 1, gy + py, Color8(255, 255, 255, 255)); sn.set_pixel(gx + 2, gy + py + 1, Color8(128, 128, 128, 255))
		for py in range(4, 11): ss.set_pixel(gx + 1, gy + py, Color8(255, 255, 255, 255)); ss.set_pixel(gx + 2, gy + py + 1, Color8(128, 128, 128, 255))
	sn.save_png(abs_f.path_join("battle_ui/font/font_normal.png")); ss.save_png(abs_f.path_join("battle_ui/font/font_small.png"))
	var wn: Array[int] = []; var ws: Array[int] = []
	for _i in range(256): wn.append(6); ws.append(5)
	wn[0] = 3; ws[0] = 3
	var cmap := {" ": 0, "é": 1, "♂": 2, "♀": 3, "▼": 4, "\u2460": 5}
	for ac in range(33, 127): cmap[char(ac)] = ac
	var fh := FileAccess.open(abs_f.path_join("battle_ui/font/font_metrics.json"), FileAccess.WRITE)
	fh.store_string(JSON.stringify({"normal": {"height": 15, "widths": wn}, "small": {"height": 12, "widths": ws}, "charmap": cmap})); fh.close()
	var serr := _verify_drawn_caps_and_font_sizes(SYNTH_CACHE_DIR + "_d113_font", "synth_font")
	if serr != "": return serr

	# 2. Exhaustive fit check with stand-in font (runs in CI without ROMs) + optional full ROM cache check.
	var meta_moves: Dictionary = (AssetDBRef.move_meta_doc() as Dictionary).get("moves", {}) as Dictionary
	var types_18 := ["normal", "fire", "water", "electric", "grass", "ice", "fighting", "poison", "ground", "flying", "psychic", "bug", "rock", "ghost", "dragon", "dark", "steel", "fairy"]
	var lu_labels := ["MAX. HP", "ATTACK", "DEFENSE", "SP. ATK", "SP. DEF", "SPEED"]
	var check_fit := func(cdir: String, no_rom: bool, has_names: bool) -> Dictionary:
		var sp_max := 0; var mv_max := 0
		for d in range(1, 906):
			var nm := str(tok_scr.call("resolve", "{species:%d}" % d, cdir))
			var gs: Array = ["", "♂", "♀"]
			if has_names:
				var gr := int((AssetDBRef.species(d, "", cdir) as Dictionary).get("gender_rate", 4))
				gs = [""] if gr == -1 else (["♂"] if gr == 0 else (["♀"] if gr == 8 else ["♂", "♀"]))
			for g in gs:
				var w := int(font_scr.call("measure_text", nm + str(g), "normal", cdir, no_rom))
				sp_max = maxi(sp_max, w)
				if w > 126: return {"err": "species #%d width %d > 126" % [d, w]}
			var pw := int(font_scr.call("measure_text", "What will %s do?" % nm, "normal", cdir, no_rom))
			if pw > 600: return {"err": "prompt #%d width %d > 600" % [d, pw]}
		for lv in [1, 50, 100]:
			var lw := int(font_scr.call("measure_text", "%s%d" % [str(font_scr.get("LV_TOKEN")), lv], "normal", cdir, no_rom))
			if lw > 32: return {"err": "Lv%d width %d > 32" % [lv, lw]}
		if int(font_scr.call("measure_text", "999/999", "normal", cdir, no_rom)) > 64: return {"err": "999/999 > 64"}
		for mk in meta_moves.keys():
			var mid := int(mk); var mn := str(tok_scr.call("resolve", "{move:%d}" % mid, cdir))
			var mw := int(font_scr.call("measure_text", mn, "normal", cdir, no_rom))
			mv_max = maxi(mv_max, mw)
			if mw > 112: return {"err": "move #%d width %d > 112" % [mid, mw]}
			var mpp := int((AssetDBRef.move(mid, cdir) as Dictionary).get("pp", 40)) if has_names else 40
			for pps in ["PP 0/%d" % mpp, "PP 64/64"]:
				var ppw := int(font_scr.call("measure_text", pps, "small", cdir, no_rom))
				if ppw > 48: return {"err": "%s width %d > 48" % [pps, ppw]}
		for ty in types_18:
			if int(font_scr.call("measure_text", str(ty).to_upper(), "normal", cdir, no_rom)) > 100: return {"err": "type %s > 100" % str(ty)}
		for bw in ["FIGHT", "BAG", "POKéMON", "RUN", "MEGA", "BACK"]:
			if int(font_scr.call("measure_text", bw, "normal", cdir, no_rom)) > 100: return {"err": "btn %s > 100" % bw}
		for ll in lu_labels:
			if int(font_scr.call("measure_text", ll, "normal", cdir, no_rom)) > 56: return {"err": "lu %s > 56" % ll}
		for lv_s in ["+99", "999"]:
			if int(font_scr.call("measure_text", lv_s, "normal", cdir, no_rom)) > 24: return {"err": "lu val %s > 24" % lv_s}
		return {"err": "", "sp_max": sp_max, "mv_max": mv_max}
	var ci_res: Dictionary = check_fit.call(EMPTY_CACHE_DIR, true, false) as Dictionary
	if str(ci_res.get("err", "")) != "": return "stand-in fit: " + str(ci_res["err"])
	var ov_cache := OS.get_environment("TENTH_SPRING_OVERFLOW_CACHE").strip_edges()
	if not ov_cache.is_empty() and bool(font_scr.call("has_rom_font", ov_cache, false)):
		var rerr := _verify_drawn_caps_and_font_sizes(ov_cache, "rom_live")
		if rerr != "": return rerr
		var rr: Dictionary = check_fit.call(ov_cache, false, true) as Dictionary
		if str(rr.get("err", "")) != "": return "ROM fit: " + str(rr["err"])
		var fr: Dictionary = check_fit.call(ov_cache, true, true) as Dictionary
		if str(fr.get("err", "")) != "": return "stand-in real-names fit: " + str(fr["err"])
		print("ROM_FONT_CAPS_AND_FIT_OK species=905 moves=%d sp_max=%d/%d mv_max=%d/%d" % [meta_moves.size(), int(rr["sp_max"]), int(fr["sp_max"]), int(rr["mv_max"]), int(fr["mv_max"])])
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


func _case_item154_non_wrap_disabled_move_look_and_strip_filter() -> String:
	## Item 154 (M215 / F149 & F150): non-wrapping 2x2 grid in BattleScene, disabled 0-PP move
	## accepts arrow highlight with grey ink + orange border + updated type tag, ignores hover,
	## and MessagePanel has MOUSE_FILTER_STOP.
	_sp_ovr = {
		94: {"hp": 120, "types": ["ghost", "poison"]},
		92: {"hp": 120, "types": ["normal"]},
	}
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control
	add_child(scene)
	var eng: RefCounted = (load("res://battle/battle_engine.gd") as GDScript).new(null, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	var p0: RefCounted = _make_mon("i154_p0", 94, 30, [247, 188, 33])
	(p0.get("moves")[0] as Dictionary)["pp"] = 0 # Slot 0 (ghost) 0-PP unusable
	eng.call("start_wild_battle", [p0], _make_mon("i154_w0", 92, 10, [33]), {"field_effects_enabled": 0}, {"seed": 15409, "read_only_preview": true})
	scene.call("set_animations_enabled", false)
	scene.call("start_with_engine", eng, null, true, true)
	for _k in range(8):
		if not bool((scene.call("get_submenus_state") as Dictionary).get("dialogue_open", false)): break
		_push_key(KEY_ENTER)
	var canvas := scene.get_node("EmeraldCanvas") as Control
	var mp := canvas.get_node("BottomBox/MessagePanel") as Control
	# MainMenu non-wrap check: Up & Left on FightButton stay FightButton.
	_push_key(KEY_UP); _push_key(KEY_LEFT)
	if str((scene.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "FightButton":
		var got_fb := str((scene.call("get_submenus_state") as Dictionary).get("focus_button_name", ""))
		scene.free(); return "Item 154: Up/Left wrapped off FightButton to %s" % got_fb
	if mp.mouse_filter != Control.MOUSE_FILTER_STOP:
		var mf := mp.mouse_filter; scene.free(); return "Item 154: MessagePanel mouse_filter=%d != MOUSE_FILTER_STOP" % mf
	# FightMenu opens on first enabled move (MoveButton1, poison); Left reaches 0-PP MoveButton0 (ghost).
	_push_key(KEY_ENTER)
	if str((scene.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "MoveButton1":
		scene.free(); return "Item 154: FightMenu did not open on first usable MoveButton1"
	# Hover on disabled MoveButton0 must NOT move focus off MoveButton1.
	scene.call("_on_button_hovered", canvas.get_node("BottomBox/FightMenu/MoveButton0") as Button)
	if str((scene.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "MoveButton1":
		scene.free(); return "Item 154: hover on disabled MoveButton0 moved focus"
	# Arrow Left lands on disabled MoveButton0 with orange border, grey ink, red PP, and ghost type tag.
	_push_key(KEY_LEFT)
	if str((scene.call("get_submenus_state") as Dictionary).get("focus_button_name", "")) != "MoveButton0":
		scene.free(); return "Item 154: Left did not move to disabled MoveButton0"
	var m0_img := (canvas.get_node("BottomBox/FightMenu/MoveButton0/LabelTex") as TextureRect).texture.get_image()
	var tag_img := (canvas.get_node("BottomBox/FightMenu/MoveTypeLabel") as TextureRect).texture.get_image()
	var ghost_c: Color = (scene.get("TYPE_COLORS") as Dictionary)["ghost"] as Color
	if not _col8_exact(m0_img.get_pixel(5, 0), Color8(255, 115, 49, 255), 0) \
		or not _has_color_in_rect(m0_img, Rect2i(10, 1, 110, 20), Color8(148, 148, 156, 255)) \
		or not _has_color_in_rect(m0_img, Rect2i(122, 6, 48, 14), Color8(248, 88, 56, 255)) \
		or not _col8_exact(tag_img.get_pixel(1, 1), ghost_c, 0):
		scene.free(); return "Item 154: disabled MoveButton0 highlight/grey-ink/red-PP/ghost-tag mismatch"
	# Updated for Item 159 (M220 / F152): Enter on 0-PP MoveButton0 shows refusal line, then
	# confirm returns to FightMenu on MoveButton0 with no turn taken.
	var bstate: Object = eng.get("battle") as Object
	var turn_before := int(bstate.get("turn"))
	_push_key(KEY_ENTER)
	if not mp.visible or bool((scene.call("get_submenus_state") as Dictionary).get("fight_visible", true)) \
		or str(scene.call("get_last_rendered_message")) != "There's no PP left for this move!" \
		or int(bstate.get("turn")) != turn_before:
		var lm := str(scene.call("get_last_rendered_message")); scene.free()
		return "Item 154/159: Enter on 0-PP MoveButton0 bad refusal line '%s' or mutated turn" % lm
	_push_key(KEY_ENTER)
	var st_back: Dictionary = scene.call("get_submenus_state") as Dictionary
	if not bool(st_back.get("fight_visible", false)) or str(st_back.get("focus_button_name", "")) != "MoveButton0" \
		or int(bstate.get("turn")) != turn_before:
		scene.free(); return "Item 154/159: confirm refusal did not return to MoveButton0 with no turn: %s" % str(st_back)
	scene.free()
	return ""


func run_test() -> bool:
	var ok := true
	for row in [
		["background_table_and_zone_mapping", Callable(self, "_case_background_table_and_zone_mapping")],
		["emerald_battle_canvas_pixel_exact_coords", Callable(self, "_case_emerald_battle_canvas_pixel_exact_coords")],
		["f137_real_input_keyboard_and_mega", Callable(self, "_case_f137_real_input_keyboard_and_mega")],
		["item154_non_wrap_disabled_move_look_and_strip_filter", Callable(self, "_case_item154_non_wrap_disabled_move_look_and_strip_filter")],
		["shared_dialogue_box_emerald_style_and_fallback", Callable(self, "_case_shared_dialogue_box_emerald_style_and_fallback")],
		["decision110_sprite_origin_x3_and_animations", Callable(self, "_case_decision110_sprite_origin_x3_and_animations")],
		["decision110_five_mockup_states_and_bars", Callable(self, "_case_decision110_five_mockup_states_and_bars")],
		["decision113_caps_top_one_size_and_fit", Callable(self, "_case_decision113_caps_top_one_size_and_fit")],
		["f142_no_battle_ended_text_and_fade_out", Callable(self, "_case_f142_no_battle_ended_text_and_fade_out")],
		["env_gated_battle_ui_rom_extraction", Callable(self, "_case_env_gated_battle_ui_rom_extraction")],
	]:
		_sp_ovr.clear()
		var err := str((row[1] as Callable).call())
		if err != "": push_error("emerald_battle_look_test [%s]: %s" % [str(row[0]), err]); ok = false
	_cleanup()
	return ok
