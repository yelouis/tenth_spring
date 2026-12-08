extends Node

## Item 155 (M216, Decision 115): PC Box 960x640 1:1 Emerald letter size, dark panels,
## single-page summary, dynamic menu placement, caps-top/fit checks & F137 real-input tests.

const AssetDBRef := preload("res://rom/asset_db.gd")
const DataPackRef := preload("res://rom/data_pack.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const PcBoxScreenRef := preload("res://scenes/pc_box_screen.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const InteriorViewRef := preload("res://world/interior/interior_view.gd")
const PlayerWalkerRef := preload("res://world/player_walker.gd")

const TEST_ROOT := "user://test/item155_pc_box_ui_test"
const SYNTH_CACHE := TEST_ROOT + "/synth_cache"
const SYNTH_FONT_CACHE := TEST_ROOT + "/synth_font_cache"
const TEST_DB := TEST_ROOT + "/pc_box.db"

func _cleanup() -> void:
	DB.close(); DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)
	AssetDBRef.clear_memory_cache(); PcBoxScreenRef.clear_icon_cache()
	DataPackRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))

func _write_json(abs_path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(data)); f.close()

func _write_png(abs_path: String, w: int, h: int, fill: Color) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(w / 4, h / 4, maxi(2, w / 2), maxi(2, h / 2)), fill); img.save_png(abs_path)

func _build_synth_cache() -> void:
	var root := ProjectSettings.globalize_path(SYNTH_CACHE)
	DataPackRef._remove_dir_recursive(root)
	# Strictly synthetic fictional labels (R11 zero real species/move/ability/item names).
	_write_json(root.path_join("text/en/species.json"), {"1": "Zex", "2": "Korbix", "92": "SpecterNine", "328": "DuneQuest", "355": "WispFaded", "607": "WaxCandle", "856": "LongSyntheticSpecies"})
	_write_json(root.path_join("text/en/moves.json"), {"33": "BumpHit", "52": "CinderPop", "93": "MindTap", "247": "DuskOrb"})
	_write_json(root.path_join("text/en/abilities.json"), {"18": "HearthSkin", "26": "AirFloat", "52": "KeenGrip", "131": "CalmWard"})
	_write_json(root.path_join("text/en/items.json"), {"4": "OrbStd", "234": "TestCharm", "1290": "Bravo Mint", "1297": "Clara Mint"})
	_write_json(root.path_join("data/species.json"), {
		"species": {
			"92": {"dex": 92, "types": ["ghost", "poison"], "base_stats": {"hp": 30, "atk": 35, "def": 30, "spa": 100, "spd": 35, "spe": 80}, "abilities": [26]},
			"328": {"dex": 328, "types": ["ground"], "base_stats": {"hp": 45, "atk": 100, "def": 45, "spa": 45, "spd": 45, "spe": 10}, "abilities": [52]},
			"355": {"dex": 355, "types": ["ghost"], "base_stats": {"hp": 20, "atk": 40, "def": 90, "spa": 30, "spd": 90, "spe": 25}, "abilities": [26]},
			"607": {"dex": 607, "types": ["ghost", "fire"], "base_stats": {"hp": 50, "atk": 30, "def": 55, "spa": 65, "spd": 55, "spe": 20}, "abilities": [18]},
			"856": {"dex": 856, "types": ["electric", "fighting"], "base_stats": {"hp": 42, "atk": 30, "def": 45, "spa": 56, "spd": 53, "spe": 39}, "abilities": [131]},
		},
		"mega_forms": {}, "gender_forms": {},
	})
	var smoves := {
		"33": {"id": 33, "type": "normal", "pp": 35}, "52": {"id": 52, "type": "fire", "pp": 25},
		"93": {"id": 93, "type": "psychic", "pp": 25}, "247": {"id": 247, "type": "ghost", "pp": 15},
	}
	for ov_k in (AssetDBRef.battle_data_overrides().get("moves", {}) as Dictionary).keys():
		if not smoves.has(str(ov_k)): smoves[str(ov_k)] = {"id": int(ov_k), "type": "normal", "pp": 10, "power": 0, "accuracy": 100}
	_write_json(root.path_join("data/moves.json"), smoves)
	_write_png(root.path_join("icons/pokemon_box/328.png"), 32, 32, Color8(204, 148, 68, 255))
	_write_png(root.path_join("icons/pokemon_box/607.png"), 32, 32, Color8(136, 98, 214, 255))
	_write_png(root.path_join("icons/pokemon_box/92.png"), 32, 32, Color8(92, 64, 148, 255))
	_write_png(root.path_join("sprites/front/328.png"), 96, 96, Color8(204, 148, 68, 255))
	_write_png(root.path_join("sprites/front/607.png"), 96, 96, Color8(136, 98, 214, 255))
	_write_png(root.path_join("sprites/front/856.png"), 96, 96, Color8(224, 118, 168, 255))
	_write_png(root.path_join("sprites/front/92.png"), 96, 96, Color8(92, 64, 148, 255))
	_write_png(root.path_join("sprites/front/355.png"), 220, 220, Color8(112, 88, 152, 255))
	_write_png(root.path_join("battle_ui/hud/status_par.png"), 24, 8, Color8(184, 184, 24, 255))
	AssetDBRef.clear_memory_cache(); PcBoxScreenRef.clear_icon_cache()

func _build_synth_dual_height_font_cache() -> void:
	var root := ProjectSettings.globalize_path(SYNTH_FONT_CACHE)
	DataPackRef._remove_dir_recursive(root)
	DirAccess.make_dir_recursive_absolute(root.path_join("battle_ui/font"))
	_write_json(root.path_join("text/en/species.json"), {"92": "ALPHA", "328": "BRAVO", "607": "CHARLIE", "856": "DELTA"})
	_write_json(root.path_join("text/en/moves.json"), {"33": "BUMP HIT", "52": "CINDER POP", "93": "MIND TAP", "247": "DUSK ORB"})
	_write_json(root.path_join("text/en/abilities.json"), {"18": "HEARTH", "26": "FLOAT", "52": "GRIP", "131": "WARD"})
	_write_json(root.path_join("text/en/items.json"), {"4": "ORB", "234": "CHARM"})
	_write_json(root.path_join("data/species.json"), {
		"species": {
			"92": {"dex": 92, "types": ["ghost", "poison"], "base_stats": {"hp": 30, "atk": 35, "def": 30, "spa": 100, "spd": 35, "spe": 80}},
			"328": {"dex": 328, "types": ["ground"], "base_stats": {"hp": 45, "atk": 100, "def": 45, "spa": 45, "spd": 45, "spe": 10}},
			"607": {"dex": 607, "types": ["ghost", "fire"], "base_stats": {"hp": 50, "atk": 30, "def": 55, "spa": 65, "spd": 55, "spe": 20}},
		}, "mega_forms": {}, "gender_forms": {},
	})
	var fmoves := {"33": {"id": 33, "type": "normal", "pp": 35}, "247": {"id": 247, "type": "ghost", "pp": 15}}
	for ov_k in (AssetDBRef.battle_data_overrides().get("moves", {}) as Dictionary).keys():
		if not fmoves.has(str(ov_k)): fmoves[str(ov_k)] = {"id": int(ov_k), "type": "normal", "pp": 10, "power": 0, "accuracy": 100}
	_write_json(root.path_join("data/moves.json"), fmoves)
	var sn := Image.create(256, 256, false, Image.FORMAT_RGBA8); sn.fill(Color(0, 0, 0, 0))
	var ss := Image.create(256, 256, false, Image.FORMAT_RGBA8); ss.fill(Color(0, 0, 0, 0))
	for code in range(1, 256):
		var gx := (code % 16) * 16; var gy := (code / 16) * 16
		for py in range(3, 12): sn.set_pixel(gx + 1, gy + py, Color8(255, 255, 255, 255)); sn.set_pixel(gx + 2, gy + py + 1, Color8(128, 128, 128, 255))
		for py in range(4, 11): ss.set_pixel(gx + 1, gy + py, Color8(255, 255, 255, 255)); ss.set_pixel(gx + 2, gy + py + 1, Color8(128, 128, 128, 255))
	sn.save_png(root.path_join("battle_ui/font/font_normal.png")); ss.save_png(root.path_join("battle_ui/font/font_small.png"))
	var wn: Array[int] = []; var ws: Array[int] = []
	for _i in range(256): wn.append(6); ws.append(5)
	wn[0] = 3; ws[0] = 3
	var cmap := {" ": 0, "é": 1, "♂": 2, "♀": 3, "■": 4, "\u2460": 5, "…": 6, "•": 7}
	for ac in range(33, 127): cmap[char(ac)] = ac
	_write_json(root.path_join("battle_ui/font/font_metrics.json"), {"normal": {"height": 15, "widths": wn}, "small": {"height": 12, "widths": ws}, "charmap": cmap})
	AssetDBRef.clear_memory_cache(); PcBoxScreenRef.clear_icon_cache()

func _open_fresh_db() -> String:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var p: String = TEST_DB + str(suf)
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	DB.configure_paths(TEST_DB, TEST_DB + ".tmp")
	if not DB.assert_test_safe(): return "DB.assert_test_safe rejected test DB"
	DB.init_db(); return "" if DB.is_open() else "DB.init_db failed"

func _make_mon(uid: String, dex: int, lv: int, cur_hp: int, opts: Dictionary = {}) -> RefCounted:
	var m := PokemonRef.new(); m.uid = uid; m.dex = dex; m.level = lv
	m.nickname = str(opts.get("nickname", "")); m.ivs = [15, 15, 15, 15, 15, 15]; m.evs = [0, 0, 0, 0, 0, 0]
	m.original_nature = int(opts.get("nature", 3)); m.mint_nature = int(opts.get("mint", -1))
	m.ability_id = int(opts.get("ability_id", 26)); m.gender = int(opts.get("gender", 1))
	m.is_shiny = bool(opts.get("shiny", false)); m.current_hp = cur_hp; m.status = int(opts.get("status", 0))
	m.stamina = int(opts.get("stamina", 100)); m.held_item_id = int(opts.get("held_item_id", 0))
	m.caught_area_id = str(opts.get("caught_area_id", ""))
	m.caught_category = str(opts.get("caught_category", "parkland")); m.caught_game_day = int(opts.get("caught_game_day", 1))
	var typed_moves: Array[Dictionary] = []
	for mv in (opts.get("moves", [{"move_id": 33, "pp": 35, "pp_max": 35}, {"move_id": 52, "pp": 25, "pp_max": 25}, {"move_id": 93, "pp": 25, "pp_max": 25}, {"move_id": 247, "pp": 15, "pp_max": 15}]) as Array):
		if mv is Dictionary: typed_moves.append(mv as Dictionary)
	m.moves = typed_moves; return m

func _seed_roster() -> void:
	DB.add_to_party_or_box(_make_mon("p0", 328, 12, 34, {"ability_id": 52, "held_item_id": 234, "nature": 3, "gender": 1, "caught_game_day": 2}))
	DB.add_to_party_or_box(_make_mon("p1", 607, 14, 0, {"ability_id": 18, "nature": 15, "mint": 3, "gender": 2, "shiny": true}))
	DB.add_to_party_or_box(_make_mon("p2", 856, 15, 36, {"ability_id": 131, "nature": 0, "status": 1, "stamina": 72, "gender": 2}))
	for row in [["b0_0", 92, 10, 28, 0, 0, {"ability_id": 26, "held_item_id": 4, "nature": 15}], ["b0_1", 355, 11, 0, 0, 1, {"ability_id": 26, "nature": 6}], ["b2_4", 607, 22, 55, 2, 4, {"ability_id": 18, "nickname": "WazQuex"}], ["b17_29", 856, 30, 70, 17, 29, {"ability_id": 131}]]:
		var bm := _make_mon(str(row[0]), int(row[1]), int(row[2]), int(row[3]), row[6] as Dictionary)
		bm.location = "pc_box"; bm.box_index = int(row[4]); bm.box_slot = int(row[5]); DB.save_pokemon_instance(bm)

func _spawn(at_home: bool, no_rom: bool = false, pc_sealed: bool = false) -> Control:
	var sc := (load("res://scenes/pc_box_screen.tscn") as PackedScene).instantiate() as Control
	add_child(sc); sc.call("open_for_db", DB, at_home, SYNTH_CACHE, no_rom, pc_sealed); return sc

func _free_node(n: Node) -> void:
	if n != null and is_instance_valid(n):
		if n.get_parent() != null: n.get_parent().remove_child(n)
		n.free()

func _push_key(kc: Key, unicode_val: int = 0, shift: bool = false, ctrl: bool = false) -> void:
	for pf in [true, false]:
		var ev := InputEventKey.new(); ev.keycode = kc; ev.physical_keycode = kc
		ev.unicode = unicode_val if pf else 0; ev.shift_pressed = shift; ev.ctrl_pressed = ctrl; ev.pressed = pf; ev.echo = false
		Input.parse_input_event(ev); Input.flush_buffered_events()

func _push_left_click(screen_pos: Vector2) -> void:
	for pf in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT; mb.position = screen_pos; mb.global_position = screen_pos
		mb.pressed = pf; Input.parse_input_event(mb); Input.flush_buffered_events()

func _col8_eq(a: Color, b: Color, tol: int = 0) -> bool:
	return absi(a.r8 - b.r8) <= tol and absi(a.g8 - b.g8) <= tol and absi(a.b8 - b.b8) <= tol and absi(a.a8 - b.a8) <= tol

func _ink_y_span(img: Image, r: Rect2i, col: Color, tol: int = 0) -> Vector2i:
	var top := -1; var bot := -1
	var x1 := mini(img.get_width(), r.end.x); var y1 := mini(img.get_height(), r.end.y)
	for py in range(maxi(0, r.position.y), y1):
		for px in range(maxi(0, r.position.x), x1):
			if _col8_eq(img.get_pixel(px, py), col, tol):
				if top < 0: top = py
				bot = py; break
	return Vector2i(top, bot)

func _count_bar_filled(img: Image, empty_col: Color) -> int:
	var cnt := 0
	for x in range(img.get_width()):
		if not _col8_eq(img.get_pixel(x, 0), empty_col, 0): cnt += 1
	return cnt

func _has_ellipsis(txt: String) -> bool:
	return txt.contains("…") or txt.ends_with("..")

func _check_f137(root: Node) -> String:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Control and (cur as Control).focus_mode != Control.FOCUS_NONE:
			return "F137 violation: '%s' focus_mode=%d" % [cur.name, (cur as Control).focus_mode]
		for ch in cur.get_children(): stack.append(ch)
	if get_viewport() != null and get_viewport().gui_get_focus_owner() != null:
		return "F137 violation: gui_get_focus_owner=%s" % get_viewport().gui_get_focus_owner().name
	return ""

func _check_text_audit(sc: Control) -> String:
	var audit: Dictionary = sc.call("get_rendered_text_audit") as Dictionary
	for k in audit.keys():
		var rec: Dictionary = audit[k]; var txt := str(rec.get("text", ""))
		var mw := int(rec.get("measured_w", 0)); var max_w := int(rec.get("max_w", 0))
		if max_w > 0 and mw > max_w: return "Text overflow '%s': '%s' %d>%d" % [str(k), txt, mw, max_w]
		if txt.contains("{species:") or txt.contains("{move:") or txt.contains("{ability:") or txt.contains("{item:"):
			return "Unresolved TextToken '%s': '%s'" % [str(k), txt]
		if txt.contains("*") or txt.contains("|") or txt.contains("_"):
			return "Unsupported charmap glyph '%s': '%s'" % [str(k), txt]
	return ""

func _rect_eq(a: Rect2, b: Rect2) -> bool:
	return absf(a.position.x - b.position.x) <= 0.01 and absf(a.position.y - b.position.y) <= 0.01 and absf(a.size.x - b.size.x) <= 0.01 and absf(a.size.y - b.size.y) <= 0.01

func _case_layout_icons_tokens_and_nature() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster()
	# Add party slots 3..5 & box slots 4, 5, 29 so all 8 pinned menu places can open live.
	for pk in [["p3", 328], ["p4", 607], ["p5", 856]]:
		DB.add_to_party_or_box(_make_mon(str(pk[0]), int(pk[1]), 10, 25))
	for bk in [["b0_4", 92, 0, 4], ["b0_5", 92, 0, 5], ["b0_29", 92, 0, 29]]:
		var bm := _make_mon(str(bk[0]), int(bk[1]), 10, 25); bm.location = "pc_box"; bm.box_index = int(bk[2]); bm.box_slot = int(bk[3]); DB.save_pokemon_instance(bm)
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var sc := (load("res://scenes/pc_box_screen.tscn") as PackedScene).instantiate() as Control
	sv.add_child(sc); sc.call("open_for_db", DB, true, SYNTH_CACHE, false, false)
	var lr: Dictionary = sc.call("get_layout_rects") as Dictionary
	if not _rect_eq(lr["root"] as Rect2, Rect2(0, 0, 960, 640)) or not _rect_eq(lr["emerald_canvas"] as Rect2, Rect2(0, 0, 960, 640)) or (lr["emerald_scale"] as Vector2) != Vector2(1, 1):
		sv.free(); return "root or EmeraldCanvas 960x640 x1 mismatch: canvas=%s scale=%s" % [str(lr["emerald_canvas"]), str(lr["emerald_scale"])]
	var canvas := sc.get_node("EmeraldCanvas") as Control
	var exp_nodes := [
		["PartyHeader", "party_header", Rect2(8, 8, 304, 24)], ["BoxHeader", "box_header", Rect2(320, 8, 440, 24)],
		["PrevBoxBtn", "prev_box_btn", Rect2(320, 8, 32, 24)], ["NextBoxBtn", "next_box_btn", Rect2(728, 8, 32, 24)],
		["FilterButton", "filter_btn", Rect2(768, 8, 184, 24)], ["PartyPanel", "party_panel", Rect2(8, 40, 304, 384)],
		["BoxPanel", "box_panel", Rect2(320, 40, 632, 384)], ["BoxPanel/LockedBadge", "locked_badge", Rect2(576, 402, 120, 20)],
		["SummaryPanel", "summary_panel", Rect2(8, 432, 944, 200)], ["SummaryPanel/SummaryPortrait", "summary_portrait", Rect2(24, 448, 104, 176)],
		["SummaryPanel/SummaryShinyPip", "summary_shiny_pip", Rect2(12, 436, 8, 8)], ["SummaryPanel/SummaryName", "summary_name", Rect2(136, 447, 152, 16)],
		["SummaryPanel/SummaryLevel", "summary_level", Rect2(288, 447, 32, 16)], ["SummaryPanel/SummaryType1", "summary_type1", Rect2(136, 466, 64, 16)],
		["SummaryPanel/SummaryType2", "summary_type2", Rect2(204, 466, 64, 16)], ["SummaryPanel/SummaryHpLabel", "summary_hp_label", Rect2(136, 492, 16, 13)],
		["SummaryPanel/SummaryHpBar", "summary_hp_bar", Rect2(152, 494, 104, 4)], ["SummaryPanel/SummaryHpText", "summary_hp_text", Rect2(256, 489, 64, 16)],
		["SummaryPanel/SummaryStaminaLabel", "summary_stamina_label", Rect2(136, 511, 120, 16)], ["SummaryPanel/SummaryStamina", "summary_stamina", Rect2(256, 511, 64, 16)],
		["SummaryPanel/SummaryNatureLabel", "summary_nature_label", Rect2(136, 527, 64, 16)], ["SummaryPanel/SummaryNature", "summary_nature", Rect2(200, 527, 120, 16)],
		["SummaryPanel/SummaryAbility", "summary_ability", Rect2(360, 463, 216, 16)], ["SummaryPanel/SummaryItem", "summary_item", Rect2(360, 503, 216, 16)],
		["SummaryPanel/SummaryMemoir", "summary_memoir", Rect2(360, 543, 216, 16)], ["SummaryPanel/SummaryKeyLine", "summary_key_line", Rect2(24, 611, 912, 13)],
		["StatusBanner", "status_banner", Rect2(16, 600, 928, 24)], ["FilterPopup", "filter_popup", Rect2(344, 120, 400, 160)],
		["FilterPopup/FilterNameBg", "filter_name_bg", Rect2(360, 154, 368, 20)], ["FilterPopup/FilterTypeBg", "filter_type_bg", Rect2(360, 182, 368, 20)],
		["ConfirmMsgBox", "confirm_msg_box", Rect2(8, 432, 944, 200)], ["ConfirmChoiceBox", "confirm_choice_box", Rect2(816, 448, 120, 64)],
		["ConfirmChoiceBox/YesButton", "confirm_yes_btn", Rect2(824, 456, 104, 22)], ["ConfirmChoiceBox/NoButton", "confirm_no_btn", Rect2(824, 482, 104, 22)],
	]
	for row in exp_nodes:
		var nd := canvas.get_node_or_null(str(row[0])) as Control
		var er: Rect2 = row[2] as Rect2
		if nd == null or not _rect_eq(lr[str(row[1])] as Rect2, er) or not _rect_eq(nd.get_global_rect(), er):
			var got_g := str(nd.get_global_rect()) if nd != null else "null"
			sv.free(); return "node '%s' rect mismatch: lr=%s global=%s exp=%s" % [str(row[0]), str(lr.get(str(row[1]), null)), got_g, str(er)]
	for mi in range(4):
		var em := Rect2(584, 462 + 22 * mi, 352, 20)
		if not _rect_eq((lr["summary_moves"] as Array)[mi] as Rect2, em) or not _rect_eq((canvas.get_node("SummaryPanel/SummaryMove%d" % mi) as Control).get_global_rect(), em):
			sv.free(); return "SummaryMove%d rect mismatch" % mi
	for fi in range(3):
		var ef := Rect2(360 + 128 * fi, 240, 112, 24)
		if not _rect_eq((lr["filter_action_btns"] as Array)[fi] as Rect2, ef) or not _rect_eq((canvas.get_node("FilterPopup/FilterAct%d" % fi) as Control).get_global_rect(), ef):
			sv.free(); return "FilterAct%d rect mismatch" % fi
	var p_slots: Array = lr["party_slots"]; var b_slots: Array = lr["box_slots"]
	if p_slots.size() != 6 or b_slots.size() != 30: sv.free(); return "slot count mismatch"
	for i in range(6):
		var er := Rect2(16, 49 + 62 * i, 288, 56)
		if not _rect_eq(p_slots[i] as Rect2, er) or not _rect_eq((canvas.get_node("PartyPanel/PartySlot%d" % i) as Control).get_global_rect(), er):
			sv.free(); return "PartySlot%d rect mismatch: %s != %s" % [i, str(p_slots[i]), str(er)]
	for s in range(30):
		var er := Rect2(338 + (s % 6) * 100, 64 + (s / 6) * 68, 96, 64)
		if not _rect_eq(b_slots[s] as Rect2, er) or not _rect_eq((canvas.get_node("BoxPanel/BoxSlot%d" % s) as Control).get_global_rect(), er):
			sv.free(); return "BoxSlot%d rect mismatch: %s != %s" % [s, str(b_slots[s]), str(er)]
	for legacy_path in ["SummaryPanel/SummaryPageHint", "ActionPopup/ActionCursor", "FilterPopup/FilterCursor", "ConfirmChoiceBox/ConfirmCursor"]:
		if canvas.get_node_or_null(legacy_path) != null:
			sv.free(); return "legacy node '%s' must be removed" % legacy_path
	# Verify all 8 pinned menu places live via ActionPopup global rect!
	var menu_vecs := [
		[true, "box", 0, Rect2(440, 72, 120, 84), "home box slot 1"],
		[true, "box", 4, Rect2(612, 72, 120, 84), "home box slot 5"],
		[true, "box", 5, Rect2(712, 72, 120, 84), "home box slot 6"],
		[true, "box", 29, Rect2(712, 340, 120, 84), "home box slot 30"],
		[true, "party", 0, Rect2(310, 57, 120, 102), "home party slot 1"],
		[true, "party", 5, Rect2(310, 322, 120, 102), "home party slot 6"],
		[false, "box", 29, Rect2(712, 344, 120, 66), "remote box slot 30"],
		[false, "party", 0, Rect2(310, 57, 120, 84), "remote party slot 1"],
	]
	for mv in menu_vecs:
		sc.call("open_for_db", DB, bool(mv[0]), SYNTH_CACHE, false, false)
		sc.set("_zone", str(mv[1]))
		if str(mv[1]) == "party": sc.set("_party_idx", int(mv[2]))
		else: sc.set("_box_slot", int(mv[2]))
		sc.call("_open_action_menu")
		var got_ar := (canvas.get_node("ActionPopup") as Control).get_global_rect()
		if not _rect_eq(got_ar, mv[3] as Rect2):
			sv.free(); return "ActionPopup %s got %s != expected %s" % [str(mv[4]), str(got_ar), str(mv[3])]
	# Verify icons, status, pips, oversized portrait shrink, and nature labels:
	sc.call("open_for_db", DB, true, SYNTH_CACHE, false, false)
	if str((canvas.get_node("PartyPanel/PartySlot0/IconTex") as TextureRect).get_meta("icon_source")) != "bw_box_icon": sv.free(); return "expected bw_box_icon for #328"
	if str((canvas.get_node("PartyPanel/PartySlot2/IconTex") as TextureRect).get_meta("icon_source")) != "fan_sprite": sv.free(); return "expected fan_sprite for #856"
	if not (canvas.get_node("PartyPanel/PartySlot0/ItemPip") as Control).visible or not (canvas.get_node("PartyPanel/PartySlot1/StatusTex") as Control).visible or not (canvas.get_node("PartyPanel/PartySlot1/ShinyPip") as Control).visible:
		sv.free(); return "held item, FNT status, or shiny pip not visible"
	if str((canvas.get_node("PartyPanel/PartySlot2/StatusTex") as TextureRect).get_meta("status_source")) != "rom_hud":
		sv.free(); return "expected rom_hud 24x8 status_par.png on party slot 2"
	# Box slot 1 (#355) has a 220x220 synthetic front sprite -> must shrink by integer k=3 to <=104x176:
	sc.set("_zone", "box"); sc.set("_box_slot", 1); sc.call("_refresh_all")
	var ptex := (canvas.get_node("SummaryPanel/SummaryPortrait") as TextureRect).texture
	if ptex == null or ptex.get_width() > 104 or ptex.get_height() > 176:
		sv.free(); return "oversized SummaryPortrait not shrunk to <=104x176"
	if PcBoxScreenRef.format_nature_label(3, -1, SYNTH_CACHE) != "Bravo" or PcBoxScreenRef.format_nature_label(15, 3, SYNTH_CACHE) != "Bravo (M)" or PcBoxScreenRef.format_nature_label(0, -1, SYNTH_CACHE) != "Hardy":
		sv.free(); return "nature label mismatch"
	var aerr := _check_text_audit(sc); var ferr := _check_f137(sc); sv.free()
	if aerr != "" or ferr != "": return aerr if aerr != "" else ferr
	var sc_nr := _spawn(true, true); var nr_err := _check_text_audit(sc_nr); _free_node(sc_nr); return nr_err

func _case_box_switch_and_atomic_moves_reload() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster(); var sc := _spawn(true, false)
	_push_key(KEY_Q)
	if int((sc.call("get_ui_state") as Dictionary)["box_idx"]) != 17: _free_node(sc); return "Q wrap 0->17 failed"
	_push_key(KEY_E)
	if int((sc.call("get_ui_state") as Dictionary)["box_idx"]) != 0: _free_node(sc); return "E wrap 17->0 failed"
	_push_key(KEY_RIGHT); _push_key(KEY_UP)
	if str((sc.call("get_ui_state") as Dictionary)["zone"]) != "header": _free_node(sc); return "header entry failed"
	_push_key(KEY_LEFT)
	if int((sc.call("get_ui_state") as Dictionary)["box_idx"]) != 17: _free_node(sc); return "header Left wrap failed"
	_push_key(KEY_RIGHT); _push_key(KEY_DOWN)
	# Withdraw b0_0 -> Deposit p2 -> Reorder party 0<->2 -> Cross-box move p2 (0,0)->(1,2) -> Swap p0<->(1,2):
	_push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	if DB.get_party_uids() != ["p0", "p1", "p2", "b0_0"]: _free_node(sc); return "withdraw failed"
	_push_key(KEY_LEFT); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	if DB.get_party_uids() != ["p0", "p1", "b0_0"]: _free_node(sc); return "deposit failed"
	var dm := DB.load_pokemon_instance("p2")
	if dm == null or dm.location != "pc_box" or dm.box_index != 0 or dm.box_slot != 0: _free_node(sc); return "deposited slot wrong"
	_push_key(KEY_UP); _push_key(KEY_UP); _push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	_push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	if DB.get_party_uids() != ["b0_0", "p1", "p0"]: _free_node(sc); return "reorder failed"
	_push_key(KEY_UP); _push_key(KEY_UP); _push_key(KEY_RIGHT); _push_key(KEY_ENTER); _push_key(KEY_ENTER)
	_push_key(KEY_E); _push_key(KEY_RIGHT); _push_key(KEY_RIGHT); _push_key(KEY_ENTER)
	var mv := DB.load_pokemon_instance("p2")
	if mv == null or mv.box_index != 1 or mv.box_slot != 2: _free_node(sc); return "cross-box move failed"
	_push_key(KEY_ENTER); _push_key(KEY_ENTER); _push_key(KEY_LEFT); _push_key(KEY_LEFT); _push_key(KEY_LEFT); _push_key(KEY_ENTER)
	if DB.get_party_uids() != ["p2", "p1", "p0"] or DB.load_pokemon_instance("b0_0").box_index != 1: _free_node(sc); return "swap failed"
	# Zero-able swap blocked: deposit p0 (party=[p2(36),p1(0)], cursor clamps 2->1), try swap p2 <-> fainted b0_1(0,1):
	_push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	_push_key(KEY_Q); _push_key(KEY_UP); _push_key(KEY_ENTER); _push_key(KEY_ENTER); _push_key(KEY_RIGHT); _push_key(KEY_RIGHT); _push_key(KEY_ENTER)
	if DB.get_party_uids() != ["p2", "p1"] or not str((sc.call("get_ui_state") as Dictionary)["last_message"]).contains("healthy"):
		_free_node(sc); return "zero-able swap not blocked"
	# Real mouse clicks at the new 960x640 rectangles: NextBoxBtn (744,20), PrevBoxBtn (336,20), FilterButton (860,20):
	var b_before := int((sc.call("get_ui_state") as Dictionary)["box_idx"])
	_push_left_click(Vector2(744.0, 20.0))
	if int((sc.call("get_ui_state") as Dictionary)["box_idx"]) != posmod(b_before + 1, 18): _free_node(sc); return "NextBoxBtn click failed"
	_push_left_click(Vector2(336.0, 20.0))
	if int((sc.call("get_ui_state") as Dictionary)["box_idx"]) != b_before: _free_node(sc); return "PrevBoxBtn click failed"
	_push_left_click(Vector2(860.0, 20.0))
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "filter": _free_node(sc); return "FilterButton click failed"
	_push_key(KEY_ESCAPE)
	_push_left_click(Vector2(160.0, 77.0))
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "action" or str((sc.call("get_ui_state") as Dictionary)["zone"]) != "party": _free_node(sc); return "PartySlot0 click failed"
	_push_key(KEY_ESCAPE)
	_push_left_click(Vector2(386.0, 96.0))
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "action" or str((sc.call("get_ui_state") as Dictionary)["zone"]) != "box": _free_node(sc); return "BoxSlot0 click failed"
	_push_key(KEY_ESCAPE)
	var ferr := _check_f137(sc); _free_node(sc)
	if ferr != "": return ferr
	DB.close(); DB.configure_paths(TEST_DB, TEST_DB + ".tmp"); DB.init_db()
	return "" if (DB.get_party_uids() == ["p2", "p1"] and DB.load_pokemon_instance("b0_0").box_index == 1) else "DB reload mismatch"

func _case_filter_across_18_boxes_f137() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster(); var sc := _spawn(true, false)
	_push_key(KEY_F)
	var st: Dictionary = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "filter" or int(st["filter_row"]) != 0: _free_node(sc); return "F did not open filter"
	# Typing W/A/Z/Q must NOT trigger nav/cancel/box-switch:
	_push_key(KEY_W, 119); _push_key(KEY_A, 97); _push_key(KEY_Z, 122); _push_key(KEY_Q, 113)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "filter" or str(st["filter_name"]) != "wazq" or int(st["box_idx"]) != 0 or int(st["filter_match_count"]) != 1:
		_free_node(sc); return "filter typing leaked nav key: %s" % str(st)
	_push_key(KEY_BACKSPACE)
	if str((sc.call("get_ui_state") as Dictionary)["filter_name"]) != "waz": _free_node(sc); return "backspace failed"
	var ferr_t := _check_f137(sc)
	if ferr_t != "": _free_node(sc); return ferr_t
	_push_key(KEY_ENTER)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "browse" or str(st["zone"]) != "box" or int(st["box_idx"]) != 2 or int(st["box_slot"]) != 4:
		_free_node(sc); return "filter jump failed"
	var canvas := sc.get_node("EmeraldCanvas") as Control
	if (canvas.get_node("BoxPanel/BoxSlot4") as Button).modulate.a < 0.99 or (canvas.get_node("PartyPanel/PartySlot0") as Button).modulate.a > 0.8:
		_free_node(sc); return "filter highlight/dim wrong"
	sc.call("set_filter", "", "ghost")
	if int((sc.call("get_ui_state") as Dictionary)["filter_match_count"]) != 4: _free_node(sc); return "expected 4 ghost matches"
	sc.call("set_filter", "candle", "fire")
	if int((sc.call("get_ui_state") as Dictionary)["filter_match_count"]) != 2: _free_node(sc); return "expected 2 candle+fire matches"
	_push_key(KEY_TAB); var u1 := str((sc.call("get_ui_state") as Dictionary)["focused_uid"])
	_push_key(KEY_TAB); var u2 := str((sc.call("get_ui_state") as Dictionary)["focused_uid"])
	if u1 == u2 or not (u1 in ["p1", "b2_4"]) or not (u2 in ["p1", "b2_4"]): _free_node(sc); return "Tab cycle failed"
	sc.call("clear_filter"); _push_key(KEY_F); _push_key(KEY_DOWN); _push_key(KEY_RIGHT)
	if str((sc.call("get_ui_state") as Dictionary)["filter_type"]) != "normal": _free_node(sc); return "type cycle Right failed"
	_push_key(KEY_LEFT)
	if str((sc.call("get_ui_state") as Dictionary)["filter_type"]) != "all": _free_node(sc); return "type cycle Left failed"
	sc.call("set_filter", "", "water")
	if int((sc.call("get_ui_state") as Dictionary)["filter_match_count"]) != 0: _free_node(sc); return "expected 0 water matches"
	_push_key(KEY_ESCAPE)
	var aerr := _check_text_audit(sc); var ferr := _check_f137(sc); _free_node(sc)
	return aerr if aerr != "" else ferr

func _case_double_confirm_release() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster(); var sc := _spawn(true, false)
	# Party release step 1 (default NO=1):
	_push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	var st: Dictionary = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "release_1" or int(st["confirm_idx"]) != 1 or not str(st["confirm_prompt"]).begins_with("Release "):
		_free_node(sc); return "release step 1 default != NO"
	_push_key(KEY_ENTER) # NO aborts
	if DB.load_pokemon_instance("p2") == null: _free_node(sc); return "step 1 NO deleted mon"
	# Step 2 (must reset default cursor to NO=1!):
	_push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER); _push_key(KEY_UP); _push_key(KEY_ENTER)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "release_2" or int(st["confirm_idx"]) != 1 or str(st["confirm_prompt"]) != "Are you sure? It cannot come back.":
		_free_node(sc); return "release step 2 prompt or default NO wrong"
	var aerr := _check_text_audit(sc)
	if aerr != "": _free_node(sc); return aerr
	_push_left_click(Vector2(876.0, 493.0)) # real click on NoButton (824,482,104,22) aborts step 2
	if DB.load_pokemon_instance("p2") == null or str((sc.call("get_ui_state") as Dictionary)["mode"]) != "browse": _free_node(sc); return "step 2 NoButton click failed"
	# YES -> YES deletes p2; cursor clamps 2->1:
	_push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	_push_key(KEY_UP); _push_key(KEY_ENTER); _push_key(KEY_UP); _push_key(KEY_ENTER)
	if DB.load_pokemon_instance("p2") != null or DB.get_party_uids() != ["p0", "p1"]: _free_node(sc); return "double-confirm party release failed"
	# Last healthy p0 (slot 0) refused:
	_push_key(KEY_UP); _push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	if DB.load_pokemon_instance("p0") == null or not str((sc.call("get_ui_state") as Dictionary)["last_message"]).contains("last healthy"):
		_free_node(sc); return "allowed releasing last healthy mon"
	# Boxed release at home (b0_0 at (0,0), action idx 2=release): YES -> YES deletes:
	_push_key(KEY_RIGHT); _push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	_push_key(KEY_UP); _push_key(KEY_ENTER); _push_key(KEY_UP); _push_key(KEY_ENTER)
	if DB.load_pokemon_instance("b0_0") != null: _free_node(sc); return "boxed release at home failed"
	var ferr := _check_f137(sc); _free_node(sc); return ferr

func _case_remote_send_to_pc_and_stranded_rule() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster(); var sc := _spawn(false, false) # at_home = false
	_push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	var aids: Array = (sc.call("get_ui_state") as Dictionary)["action_ids"]
	if aids.is_empty() or str(aids[0]) != "deposit" or aids.has("move") or not aids.has("release"):
		_free_node(sc); return "remote actions wrong (Decision 111 keeps release): %s" % str(aids)
	_push_key(KEY_ENTER) # SEND TO PC -> first free (0,2), cursor clamps 2->1
	var sent := DB.load_pokemon_instance("p2")
	if DB.get_party_uids() != ["p0", "p1"] or sent == null or sent.box_index != 0 or sent.box_slot != 2:
		_free_node(sc); return "remote Send to PC failed"
	_push_key(KEY_UP); _push_key(KEY_ENTER); _push_key(KEY_ENTER) # last healthy p0 refused
	if DB.get_party_uids() != ["p0", "p1"] or not str((sc.call("get_ui_state") as Dictionary)["last_message"]).contains("last healthy"):
		_free_node(sc); return "remote allowed depositing last healthy"
	_push_key(KEY_RIGHT); _push_key(KEY_ENTER); _push_key(KEY_ENTER) # muted WITHDRAW refused
	if not str((sc.call("get_ui_state") as Dictionary)["last_message"]).contains("away from home"):
		_free_node(sc); return "stranded withdraw not refused"
	_push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_ENTER) # muted SWAP refused
	if not str((sc.call("get_ui_state") as Dictionary)["last_message"]).contains("away from home"):
		_free_node(sc); return "stranded swap not refused"
	var closed_flag := [false]; sc.connect("closed", func(): closed_flag[0] = true)
	_push_key(KEY_ESCAPE)
	if not closed_flag[0] or sc.visible: _free_node(sc); return "Esc did not close"
	_free_node(sc)
	var sc_seal := _spawn(true, false, true) # pc_sealed=true
	_push_key(KEY_RIGHT); _push_key(KEY_ENTER); _push_key(KEY_ENTER)
	if not str((sc_seal.call("get_ui_state") as Dictionary)["last_message"]).contains("sealed"): _free_node(sc_seal); return "pc_sealed not blocked"
	_free_node(sc_seal)
	for k in range(4): DB.add_to_party_or_box(_make_mon("px_%d" % k, 328, 5, 20))
	var sc_full := _spawn(true, false, false) # party 6/6 full
	_push_key(KEY_RIGHT); _push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	if DB.get_party().size() != 6 or not str((sc_full.call("get_ui_state") as Dictionary)["last_message"]).contains("full"):
		_free_node(sc_full); return "party_full not refused"
	if not PcBoxScreenRef.reason_to_message("pc_boxes_full", "deposit").contains("540/540"):
		_free_node(sc_full); return "pc_boxes_full message mismatch"
	var ferr := _check_f137(sc_full); _free_node(sc_full); return ferr

func _case_home_hub_and_overlay_hooks() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	DB.set_db_meta("starter_place", "city:washington-dc"); _seed_roster()
	var hub := (load("res://scenes/home_hub.tscn") as PackedScene).instantiate() as Control; add_child(hub)
	var pc_btn := hub.get("pc_box_button") as Button
	if pc_btn == null or pc_btn.disabled or pc_btn.tooltip_text != "": _free_node(hub); return "pc_box_button disabled"
	var sig_ok := [false]; hub.connect("pc_box_requested", func(): sig_ok[0] = true); pc_btn.emit_signal("pressed")
	if not sig_ok[0]: _free_node(hub); return "pc_box_requested not emitted"
	var ov := PcBoxScreenRef.open_overlay(self, DB, true, hub, {"cache_dir": SYNTH_CACHE, "no_rom": true})
	if ov == null or hub.process_mode != Node.PROCESS_MODE_DISABLED: _free_node(hub); return "open_overlay did not pause view"
	_push_key(KEY_ESCAPE)
	if hub.process_mode != Node.PROCESS_MODE_INHERIT: _free_node(hub); return "close did not restore view"
	_free_node(get_node_or_null("PcBoxOverlayLayer")); _free_node(hub)
	# Verify InteriorView remote_pc_requested emits & respects repel prompt modal lock:
	var iv := InteriorViewRef.new(); add_child(iv)
	var iv_sig := [0]; iv.connect("remote_pc_requested", func(): iv_sig[0] += 1); iv.call("request_remote_pc_box")
	var iv_rp := iv.call("get_repel_prompt") as Control
	iv.set("_walk_mode", true); iv.set("_camera", Camera2D.new()); iv_rp.visible = true
	_push_key(KEY_P) # blocked while repel prompt visible!
	var iv_cam: Node = iv.get("_camera") as Node
	iv.set("_camera", null)
	if iv_cam != null and iv_cam.get_parent() == null: iv_cam.free()
	_free_node(iv)
	if iv_sig[0] != 1: return "InteriorView remote_pc_requested count mismatch (%d)" % iv_sig[0]
	# Verify MapView KEY_P blocks when DexNav picker or Repel prompt is open:
	var mv := (load("res://world/map_view.tscn") as PackedScene).instantiate() as Node; add_child(mv)
	var mv_sig := [0]; mv.connect("remote_pc_requested", func(): mv_sig[0] += 1)
	var w_dummy := PlayerWalkerRef.new()
	mv.set("_walk_mode_active", true); mv.set("_player_walker", w_dummy); w_dummy.input_enabled = true
	var dn_bar := mv.call("get_dexnav_bar") as Control; dn_bar.set("_picker_open", true)
	_push_key(KEY_P) # blocked by DexNav picker!
	dn_bar.set("_picker_open", false)
	var rp := Control.new(); rp.visible = true; mv.set("_repel_prompt", rp)
	_push_key(KEY_P) # blocked by Repel prompt!
	rp.visible = false; _push_key(KEY_P, 0, false, true) # blocked by Ctrl!
	_push_key(KEY_P) # allowed when no modal open!
	mv.set("_repel_prompt", null); mv.set("_player_walker", null); rp.free(); w_dummy.free(); _free_node(mv)
	return "" if mv_sig[0] == 1 else "MapView KEY_P modal-lock check failed (got %d)" % mv_sig[0]

func _first_glyph_y_span(img: Image, r: Rect2i, col: Color) -> Vector2i:
	var x0 := -1; var x1 := mini(img.get_width(), r.end.x); var y1 := mini(img.get_height(), r.end.y)
	for px in range(maxi(0, r.position.x), x1):
		for py in range(maxi(0, r.position.y), y1):
			if _col8_eq(img.get_pixel(px, py), col, 0): x0 = px; break
		if x0 >= 0: break
	if x0 < 0: return Vector2i(-1, -1)
	return _ink_y_span(img, Rect2i(x0, r.position.y, mini(4, x1 - x0), r.size.y), col)

func _verify_caps_and_sizes(cache_dir: String, tag: String) -> String:
	var err := _open_fresh_db()
	if err != "": return err
	var m_p := _make_mon("cp0", 328, 12, 34, {"ability_id": 52, "held_item_id": 234, "nature": 3, "gender": 1, "moves": [{"move_id": 33, "pp": 35, "pp_max": 35}, {"move_id": 247, "pp": 15, "pp_max": 15}]})
	var m_b := _make_mon("cb0", 92, 10, 28, {"ability_id": 26, "held_item_id": 4, "nature": 10, "gender": 1, "moves": [{"move_id": 247, "pp": 15, "pp_max": 15}]})
	DB.add_to_party_or_box(m_p)
	m_b.location = "pc_box"; m_b.box_index = 0; m_b.box_slot = 0; DB.save_pokemon_instance(m_b)
	AssetDBRef.clear_memory_cache(); PcBoxScreenRef.clear_icon_cache()
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var sc := (load("res://scenes/pc_box_screen.tscn") as PackedScene).instantiate() as Control
	sv.add_child(sc); sc.call("open_for_db", DB, true, cache_dir, false, false)
	var c := sc.get_node("EmeraldCanvas") as Control
	var white := Color8(255, 255, 255, 255); var hp_ink := Color8(248, 176, 64, 255); var muted := Color8(168, 172, 190, 255)
	# [label, TextureRect, screen_y, color, scan_rect, exp_caps_top, exp_h, first_glyph]
	var checks: Array = [
		["PartyHeader", c.get_node("PartyHeader/LabelTex"), 15, white, Rect2i(0, 0, 304, 16), 16, 9, true],
		["BoxTitle", c.get_node("BoxTitle"), 15, white, Rect2i(0, 0, 440, 16), 16, 9, true],
		["FilterButton", c.get_node("FilterButton/LabelTex"), 15, white, Rect2i(0, 0, 184, 16), 16, 9, true],
		["PartySlot0 Name", c.get_node("PartyPanel/PartySlot0/NameTex"), 58, white, Rect2i(0, 0, 200, 16), 59, 9, true],
		["PartySlot0 Level", c.get_node("PartyPanel/PartySlot0/LevelTex"), 58, white, Rect2i(0, 0, 32, 16), 59, 9, false],
		["PartySlot0 HpText", c.get_node("PartyPanel/PartySlot0/HpText"), 76, white, Rect2i(0, 0, 64, 16), 77, 9, true],
		["PartySlot0 HpLabel", c.get_node("PartyPanel/PartySlot0/HpLabelTex"), 78, hp_ink, Rect2i(0, 0, 16, 13), 79, 7, true],
		["SummaryName", c.get_node("SummaryPanel/SummaryName"), 447, white, Rect2i(0, 0, 152, 16), 448, 9, true],
		["SummaryStamina", c.get_node("SummaryPanel/SummaryStaminaLabel"), 511, white, Rect2i(0, 0, 120, 16), 512, 9, true],
		["SummaryMove0 Name", c.get_node("SummaryPanel/SummaryMove0"), 462, white, Rect2i(10, 0, 180, 20), 468, 9, true],
		["SummaryMove0 PP", c.get_node("SummaryPanel/SummaryMove0"), 462, white, Rect2i(296, 0, 48, 20), 470, 7, true],
		["SummaryKeyLine", c.get_node("SummaryPanel/SummaryKeyLine"), 611, muted, Rect2i(0, 0, 912, 13), 612, 7, true],
	]
	for ck in checks:
		var tr := ck[1] as TextureRect
		if tr == null or tr.texture == null: sv.free(); return "[%s] missing tex for %s" % [tag, str(ck[0])]
		var img := tr.texture.get_image()
		var sp := _first_glyph_y_span(img, ck[4] as Rect2i, ck[3] as Color) if bool(ck[7]) else _ink_y_span(img, ck[4] as Rect2i, ck[3] as Color)
		var got_cap := int(ck[2]) + sp.x; var got_h := sp.y - sp.x + 1
		if sp.x < 0 or got_cap != int(ck[5]) or got_h != int(ck[6]):
			sv.free(); return "[%s] %s caps=%d h=%d != expected (%d, %d)" % [tag, str(ck[0]), got_cap, got_h, int(ck[5]), int(ck[6])]
	# ActionPopup row 0, FilterPopup title, ConfirmChoiceBox YES caps-top checks:
	sc.set("_zone", "box"); sc.set("_box_slot", 0); sc.call("_open_action_menu")
	var act_tr := c.get_node("ActionPopup/ActBtn_move/LabelTex") as TextureRect
	var sp_a := _first_glyph_y_span(act_tr.texture.get_image(), Rect2i(0, 0, 104, 16), white)
	if 81 + sp_a.x != 82 or (sp_a.y - sp_a.x + 1) != 9:
		sv.free(); return "[%s] ActionPopup row0 caps=%d h=%d != (82, 9)" % [tag, 81 + sp_a.x, sp_a.y - sp_a.x + 1]
	sc.call("open_filter_popup")
	var ft_tr := c.get_node("FilterPopup/FilterTitle") as TextureRect
	var sp_f := _first_glyph_y_span(ft_tr.texture.get_image(), Rect2i(0, 0, 400, 16), white)
	if 131 + sp_f.x != 132 or (sp_f.y - sp_f.x + 1) != 9:
		sv.free(); return "[%s] FilterTitle caps=%d h=%d != (132, 9)" % [tag, 131 + sp_f.x, sp_f.y - sp_f.x + 1]
	sc.call("close_filter_popup")
	sc.call("_begin_release_prompt", m_b)
	var yes_tr := c.get_node("ConfirmChoiceBox/YesButton/LabelTex") as TextureRect
	var sp_y := _first_glyph_y_span(yes_tr.texture.get_image(), Rect2i(0, 0, 104, 16), white)
	if 461 + sp_y.x != 462 or (sp_y.y - sp_y.x + 1) != 9:
		sv.free(); return "[%s] YesButton caps=%d h=%d != (462, 9)" % [tag, 461 + sp_y.x, sp_y.y - sp_y.x + 1]
	# One size per row audit across all audited keys:
	sc.call("_cancel_release"); sc.call("_show_message", "Status check.")
	var audit: Dictionary = sc.call("get_rendered_text_audit") as Dictionary
	for k in audit.keys():
		var ks := str(k); var st := str((audit[k] as Dictionary).get("style", ""))
		var want_small := (ks == "party_hp_label" or ks == "summary_hp_label" or ks == "summary_key_line" or ks.begins_with("summary_move_pp_") or ks.begins_with("party_status_") or ks == "summary_status")
		var exp_st := "small" if want_small else "normal"
		if st != exp_st:
			sv.free(); return "[%s] one-size-per-row violation on '%s': style='%s' != '%s'" % [tag, ks, st, exp_st]
	sv.free(); return ""

func _case_caps_top_and_font_sizes_per_row() -> String:
	_build_synth_dual_height_font_cache()
	var e1 := _verify_caps_and_sizes(SYNTH_FONT_CACHE, "synth_font")
	if e1 != "": return e1
	var rom_caches: Array[String] = []
	var ov := OS.get_environment("TENTH_SPRING_OVERFLOW_CACHE").strip_edges()
	if not ov.is_empty() and EmeraldFontRef.has_rom_font(ov, false): rom_caches.append(ov)
	if EmeraldFontRef.has_rom_font(AssetDBRef.DEFAULT_CACHE_DIR, false) and not rom_caches.has(AssetDBRef.DEFAULT_CACHE_DIR):
		rom_caches.append(AssetDBRef.DEFAULT_CACHE_DIR)
	for rc in rom_caches:
		var er := _verify_caps_and_sizes(rc, "rom_live")
		if er != "": return er
		print("[PC BOX D115 CAPS] rom_live 15/15 caps-top + one-size-per-row OK")
	return ""

func _audit_exhaustive_fit(cdir: String, no_rom: bool, has_real: bool, tag: String) -> String:
	var err := _open_fresh_db()
	if err != "": return err
	var sc := (load("res://scenes/pc_box_screen.tscn") as PackedScene).instantiate() as Control
	add_child(sc); sc.call("open_for_db", DB, true, cdir, no_rom, false)
	var sp_max := 0; var ab_max := 0; var it_max := 0; var mv_max := 0; var nat_max := 0
	for d in range(1, 906):
		var nm := str(sc.call("_sanitize_text", TextTokensRef.resolve("{species:%d}" % d, cdir)))
		var gs: Array = ["", "♂", "♀"]
		if has_real:
			var gr := int((AssetDBRef.species(d, "", cdir) as Dictionary).get("gender_rate", 4))
			gs = [""] if gr == -1 else (["♂"] if gr == 0 else (["♀"] if gr == 8 else ["♂", "♀"]))
		for g in gs:
			var w := EmeraldFontRef.measure_text(nm + str(g), "normal", cdir, no_rom)
			sp_max = maxi(sp_max, w)
			if w > 152 or w > 200: _free_node(sc); return "[%s] species #%d '%s' w=%d > 152" % [tag, d, nm + str(g), w]
	for lv in [1, 50, 100]:
		var lw := EmeraldFontRef.measure_text("%s%d" % [EmeraldFontRef.LV_TOKEN, lv], "normal", cdir, no_rom)
		if lw > 32: _free_node(sc); return "[%s] Lv%d w=%d > 32" % [tag, lv, lw]
	var w10 := "WWWWWWWWWW♂"
	if EmeraldFontRef.measure_text(w10, "normal", cdir, no_rom) > 152:
		_free_node(sc); return "[%s] 10xW+male > 152" % tag
	var ab_ids: Array = ((AssetDBRef.ability_meta_doc() as Dictionary).get("abilities", {}) as Dictionary).keys()
	if has_real and FileAccess.file_exists(cdir.path_join("text/en/abilities.json")):
		var ab_raw := FileAccess.get_file_as_string(cdir.path_join("text/en/abilities.json"))
		var ab_p: Variant = JSON.parse_string(ab_raw)
		if ab_p is Dictionary: ab_ids = (ab_p as Dictionary).keys()
	for ak in ab_ids:
		var an := str(sc.call("_sanitize_text", TextTokensRef.resolve("{ability:%d}" % int(ak), cdir)))
		var aw := EmeraldFontRef.measure_text(an, "normal", cdir, no_rom)
		ab_max = maxi(ab_max, aw)
		if aw > 216: _free_node(sc); return "[%s] ability #%s w=%d > 216" % [tag, str(ak), aw]
	var it_ids: Array = ((AssetDBRef.item_meta_doc() as Dictionary).get("items", {}) as Dictionary).keys()
	if has_real and FileAccess.file_exists(cdir.path_join("text/en/items.json")):
		var it_raw := FileAccess.get_file_as_string(cdir.path_join("text/en/items.json"))
		var it_p: Variant = JSON.parse_string(it_raw)
		if it_p is Dictionary: it_ids = (it_p as Dictionary).keys()
	for ik in it_ids:
		var itn := str(sc.call("_sanitize_text", TextTokensRef.resolve("{item:%d}" % int(ik), cdir)))
		var iw := EmeraldFontRef.measure_text(itn, "normal", cdir, no_rom)
		it_max = maxi(it_max, iw)
		if iw > 216: _free_node(sc); return "[%s] item #%s w=%d > 216" % [tag, str(ik), iw]
	var mv_meta: Dictionary = (AssetDBRef.move_meta_doc() as Dictionary).get("moves", {}) as Dictionary
	if mv_meta.size() != 778: _free_node(sc); return "[%s] expected 778 moves, got %d" % [tag, mv_meta.size()]
	for mk in mv_meta.keys():
		var mn := str(sc.call("_sanitize_text", TextTokensRef.resolve("{move:%d}" % int(mk), cdir)))
		var mw := EmeraldFontRef.measure_text(mn, "normal", cdir, no_rom)
		mv_max = maxi(mv_max, mw)
		if mw > 286: _free_node(sc); return "[%s] move #%s w=%d > 286" % [tag, str(mk), mw]
	for pps in ["PP 0/64", "PP 64/64"]:
		if EmeraldFontRef.measure_text(pps, "small", cdir, no_rom) > 48: _free_node(sc); return "[%s] %s > 48" % [tag, pps]
	for ty in PcBoxScreenRef.TYPE_ORDER:
		if EmeraldFontRef.measure_text(str(ty).to_upper(), "normal", cdir, no_rom) > 60: _free_node(sc); return "[%s] type %s > 60" % [tag, str(ty)]
	for nat in range(25):
		for mint_n in [-1, (nat + 1) % 25]:
			var nl := PcBoxScreenRef.format_nature_label(nat, mint_n, cdir)
			var nw := EmeraldFontRef.measure_text(nl, "normal", cdir, no_rom)
			nat_max = maxi(nat_max, nw)
			if nw > 120: _free_node(sc); return "[%s] nature '%s' w=%d > 120" % [tag, nl, nw]
	for vec in [["999/999", 64], ["BOX 18/18 (30)", 384], ["BOX 18 SEALED", 384], ["REMOTE 6/6", 304], ["PARTY 6/6", 304], ["F:546", 184], ["HOME ONLY", 120],
		["MOVE/SWAP", 104], ["WITHDRAW", 104], ["DEPOSIT", 104], ["SEND TO PC", 104], ["REORDER", 104], ["RELEASE", 104], ["SWAP", 104], ["CANCEL", 104],
		["Release WWWWWWWWWW?", 776], ["Are you sure? It cannot come back.", 776]]:
		var vw := EmeraldFontRef.measure_text(str(vec[0]), "normal", cdir, no_rom)
		if vw > int(vec[1]): _free_node(sc); return "[%s] '%s' w=%d > %d" % [tag, str(vec[0]), vw, int(vec[1])]
	var wname := "WWWWWWWWWW"
	var msgs: Array[String] = [
		"No Pokémon match this filter.", "Holding %s - pick target slot." % wname, "Reorder %s - pick party slot." % wname,
		"Sent %s to Box 18!" % wname, "Withdrew %s to party!" % wname, "Goodbye, %s!" % wname, "Pick a party slot to reorder.",
		"Move cancelled.", "Reordered party.", "Swapped %s!" % wname, "Swapped in Box 18!", "Moved %s to Box 18!" % wname,
	]
	for r_v in [["stranded_not_at_home", "withdraw"], ["pc_sealed", "move"], ["cannot_leave_zero_able", "deposit"], ["cannot_leave_zero_able", "release"], ["cannot_leave_zero_able", "swap"], ["party_full", "withdraw"], ["pc_boxes_full", "deposit"], ["box_full", "move"], ["box_slot_empty", "move"], ["box_slot_occupied", "move"], ["database_not_open", "move"], ["unknown", "move"]]:
		msgs.append(PcBoxScreenRef.reason_to_message(str(r_v[0]), str(r_v[1])))
	for msg in msgs:
		if EmeraldFontRef.measure_text(msg, "normal", cdir, no_rom) > 912: _free_node(sc); return "[%s] msg '%s' > 912" % [tag, msg]
	# Truncation check for caught note (216 px) and filter count line (384 px):
	var ell := "…" if EmeraldFontRef.has_rom_font(cdir, no_rom) else ".."
	var long_met := str(sc.call("_fit_text", "Day 999, Very Long Synthetic Neighbourhood Area Name That Overflows", 216, "normal"))
	var long_cnt := str(sc.call("_fit_text", "Matches: 546 (P,B1,B2,B3,B4,B5,B6,B7,B8,B9,B10,B11,B12,B13,B14,B15,B16,B17,B18)", 384, "normal"))
	if not long_met.ends_with(ell) or EmeraldFontRef.measure_text(long_met, "normal", cdir, no_rom) > 216:
		_free_node(sc); return "[%s] long caught note not truncated cleanly: '%s'" % [tag, long_met]
	if not long_cnt.ends_with(ell) or EmeraldFontRef.measure_text(long_cnt, "normal", cdir, no_rom) > 384:
		_free_node(sc); return "[%s] long count line not truncated cleanly: '%s'" % [tag, long_cnt]
	_free_node(sc)
	print("[PC BOX D115 FIT] %s sp=%d<=152 ab=%d<=216 it=%d<=216 mv=%d<=286 nat=%d<=120" % [tag, sp_max, ab_max, it_max, mv_max, nat_max])
	return ""

func _case_exhaustive_text_fit() -> String:
	var e1 := _audit_exhaustive_fit(SYNTH_CACHE, true, false, "standin_synth")
	if e1 != "": return e1
	var rom_caches: Array[String] = []
	var ov := OS.get_environment("TENTH_SPRING_OVERFLOW_CACHE").strip_edges()
	if not ov.is_empty() and EmeraldFontRef.has_rom_font(ov, false): rom_caches.append(ov)
	if EmeraldFontRef.has_rom_font(AssetDBRef.DEFAULT_CACHE_DIR, false) and not rom_caches.has(AssetDBRef.DEFAULT_CACHE_DIR):
		rom_caches.append(AssetDBRef.DEFAULT_CACHE_DIR)
	for rc in rom_caches:
		var has_real := FileAccess.file_exists(rc.path_join("text/en/species.json"))
		var e2 := _audit_exhaustive_fit(rc, false, has_real, "rom_live")
		if e2 != "": return e2
		var e3 := _audit_exhaustive_fit(rc, true, has_real, "standin_real")
		if e3 != "": return e3
	return ""

func _case_six_mockup_states_colors_bars_stripes_x2() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster()
	var sc := _spawn(true, false); var c := sc.get_node("EmeraldCanvas") as Control
	# 1. Background stripe rows:
	var bg := (c.get_node("BgTex") as TextureRect).texture.get_image()
	for ry in [0, 4, 8, 636]:
		if not _col8_eq(bg.get_pixel(10, ry), Color8(28, 32, 46, 255)): _free_node(sc); return "bg stripe row %d mismatch" % ry
	for ry in [1, 2, 3, 5, 639]:
		if not _col8_eq(bg.get_pixel(10, ry), Color8(24, 28, 40, 255)): _free_node(sc); return "bg base row %d mismatch" % ry
	# 2. Browse state (box slot 0 selected -> 2-px orange cut-corner edge, x2 icon 64x64 2x2 blocks):
	sc.set("_zone", "box"); sc.set("_box_slot", 0); sc.call("_refresh_all")
	var ph := (c.get_node("PartyHeader") as TextureRect).texture.get_image()
	if ph.get_pixel(0, 0).a8 != 0 or not _col8_eq(ph.get_pixel(1, 0), Color8(110, 120, 150, 255)) or not _col8_eq(ph.get_pixel(5, 5), Color8(18, 22, 34, 255)):
		_free_node(sc); return "PartyHeader cut-corner/edge/fill mismatch"
	var ps0 := (c.get_node("PartyPanel/PartySlot0/SlotBg") as TextureRect).texture.get_image()
	var ps1 := (c.get_node("PartyPanel/PartySlot1/SlotBg") as TextureRect).texture.get_image()
	var ps3 := (c.get_node("PartyPanel/PartySlot3/SlotBg") as TextureRect).texture.get_image()
	if not _col8_eq(ps0.get_pixel(5, 5), Color8(44, 50, 68, 255)) or not _col8_eq(ps0.get_pixel(5, 0), Color8(96, 106, 134, 255)) \
		or not _col8_eq(ps1.get_pixel(5, 5), Color8(92, 52, 40, 255)) or not _col8_eq(ps3.get_pixel(5, 5), Color8(30, 34, 48, 255)):
		_free_node(sc); return "PartySlot normal/fainted/empty fill mismatch"
	var bc0 := (c.get_node("BoxPanel/BoxSlot0/SlotBg") as TextureRect).texture.get_image()
	var bc1 := (c.get_node("BoxPanel/BoxSlot1/SlotBg") as TextureRect).texture.get_image()
	if bc0.get_pixel(0, 0).a8 != 0 or not _col8_eq(bc0.get_pixel(2, 0), Color8(255, 115, 49, 255)) or not _col8_eq(bc0.get_pixel(2, 1), Color8(255, 115, 49, 255)) \
		or not _col8_eq(bc0.get_pixel(1, 1), Color8(36, 42, 58, 255)) or not _col8_eq(bc1.get_pixel(2, 0), Color8(60, 68, 90, 255)):
		_free_node(sc); return "BoxSlot 2-px orange cursor / cell edge mismatch"
	var bi0 := (c.get_node("BoxPanel/BoxSlot0/IconTex") as TextureRect).texture.get_image()
	if bi0.get_size() != Vector2i(64, 64): _free_node(sc); return "BoxSlot0 icon not 64x64"
	var opaque_blocks := 0
	for by in range(0, 64, 2):
		for bx in range(0, 64, 2):
			var p00 := bi0.get_pixel(bx, by)
			if p00.a8 > 0: opaque_blocks += 1
			if not (_col8_eq(p00, bi0.get_pixel(bx + 1, by)) and _col8_eq(p00, bi0.get_pixel(bx, by + 1)) and _col8_eq(p00, bi0.get_pixel(bx + 1, by + 1))):
				_free_node(sc); return "BoxSlot0 icon not exact x2 (2x2 block broken at %d,%d)" % [bx, by]
	if opaque_blocks == 0: _free_node(sc); return "BoxSlot0 icon empty"
	var mv0 := (c.get_node("SummaryPanel/SummaryMove0") as TextureRect).texture.get_image()
	if not _col8_eq(mv0.get_pixel(5, 0), Color8(96, 106, 134, 255)) or not _col8_eq(mv0.get_pixel(2, 2), Color8(168, 168, 120, 255)):
		_free_node(sc); return "SummaryMove0 edge/type stripe mismatch"
	# 3. Party fainted-selected state:
	sc.set("_zone", "party"); sc.set("_party_idx", 1); sc.call("_refresh_all")
	var ps1_s := (c.get_node("PartyPanel/PartySlot1/SlotBg") as TextureRect).texture.get_image()
	if not _col8_eq(ps1_s.get_pixel(5, 5), Color8(120, 70, 52, 255)) or not _col8_eq(ps1_s.get_pixel(5, 0), Color8(255, 115, 49, 255)):
		_free_node(sc); return "Party fainted-selected fill/edge mismatch"
	# 4. Action popup state:
	sc.set("_zone", "box"); sc.set("_box_slot", 0); sc.call("_open_action_menu")
	var ap := (c.get_node("ActionPopup") as TextureRect).texture.get_image()
	var ab0 := (c.get_node("ActionPopup/ActBtn_move/BgTex") as TextureRect).texture.get_image()
	if not _col8_eq(ap.get_pixel(5, 5), Color8(30, 34, 48, 255)) or not _col8_eq(ap.get_pixel(5, 0), Color8(110, 120, 150, 255)) \
		or not _col8_eq(ab0.get_pixel(5, 5), Color8(70, 66, 60, 255)) or not _col8_eq(ab0.get_pixel(5, 0), Color8(255, 115, 49, 255)):
		_free_node(sc); return "ActionPopup fill/edge/highlight mismatch"
	# 5. Filter popup state (ghost type):
	sc.call("set_filter", "", "ghost"); sc.call("open_filter_popup")
	var fn_i := (c.get_node("FilterPopup/FilterNameBg") as TextureRect).texture.get_image()
	var ft_i := (c.get_node("FilterPopup/FilterTypeBg") as TextureRect).texture.get_image()
	var fa0_i := (c.get_node("FilterPopup/FilterAct0/BgTex") as TextureRect).texture.get_image()
	if not _col8_eq(fn_i.get_pixel(5, 0), Color8(255, 115, 49, 255)) or not _col8_eq(ft_i.get_pixel(5, 5), Color8(112, 88, 152, 255)) \
		or not _col8_eq(ft_i.get_pixel(5, 0), Color8(110, 120, 150, 255)) or not _col8_eq(fa0_i.get_pixel(5, 0), Color8(110, 120, 150, 255)):
		_free_node(sc); return "FilterPopup name/type/btn colours mismatch"
	sc.call("clear_filter"); sc.call("close_filter_popup")
	# 6. Confirm release state (NO highlighted, YES idle):
	sc.call("_begin_release_prompt", sc.call("_get_focused_mon"))
	var yes_i := (c.get_node("ConfirmChoiceBox/YesButton/BgTex") as TextureRect).texture.get_image()
	var no_i := (c.get_node("ConfirmChoiceBox/NoButton/BgTex") as TextureRect).texture.get_image()
	if not _col8_eq(yes_i.get_pixel(5, 5), Color8(44, 50, 68, 255)) or not _col8_eq(yes_i.get_pixel(5, 0), Color8(96, 106, 134, 255)) \
		or not _col8_eq(no_i.get_pixel(5, 5), Color8(70, 66, 60, 255)) or not _col8_eq(no_i.get_pixel(5, 0), Color8(255, 115, 49, 255)):
		_free_node(sc); return "ConfirmChoiceBox YES/NO colours mismatch"
	# 7. Remote state (HOME ONLY badge + 45% box icon alpha):
	sc.call("open_for_db", DB, false, SYNTH_CACHE, false, false)
	var lb_i := (c.get_node("BoxPanel/LockedBadge") as TextureRect).texture.get_image()
	if not (c.get_node("BoxPanel/LockedBadge") as Control).visible or not _col8_eq(lb_i.get_pixel(5, 5), Color8(68, 44, 38, 255)) \
		or not _col8_eq(lb_i.get_pixel(5, 0), Color8(224, 168, 92, 255)) or absf((c.get_node("BoxPanel/BoxSlot0/IconTex") as Control).modulate.a - 0.45) > 0.01:
		_free_node(sc); return "Remote LockedBadge or 45%% box icon opacity mismatch"
	# 8. HP bars at 3 fractions + 0 on both 120x4 (party) and 104x4 (details):
	var empty_c := Color8(64, 64, 80, 255)
	for bar_w in [120, 104]:
		for vec in [
			[100, 100, bar_w, Color8(112, 248, 168, 255), Color8(88, 208, 128, 255)],
			[40, 100, (40 * bar_w) / 100, Color8(248, 224, 56, 255), Color8(200, 168, 8, 255)],
			[15, 100, (15 * bar_w) / 100, Color8(248, 88, 56, 255), Color8(168, 64, 72, 255)],
		]:
			var hi := (sc.call("_make_hp_bar_tex", int(vec[0]), int(vec[1]), bar_w, 4) as ImageTexture).get_image()
			if hi.get_size() != Vector2i(bar_w, 4) or _count_bar_filled(hi, empty_c) != int(vec[2]) \
				or not _col8_eq(hi.get_pixel(0, 0), vec[3] as Color) or not _col8_eq(hi.get_pixel(0, 2), vec[3] as Color) \
				or not _col8_eq(hi.get_pixel(0, 3), vec[4] as Color):
				_free_node(sc); return "HP bar %dx4 %d/%d mismatch" % [bar_w, int(vec[0]), int(vec[1])]
		var h0 := (sc.call("_make_hp_bar_tex", 0, 100, bar_w, 4) as ImageTexture).get_image()
		if _count_bar_filled(h0, empty_c) != 0: _free_node(sc); return "HP bar %dx4 0/100 not empty" % bar_w
	_free_node(sc); return ""

func _snapshot_summary_bytes(sp: Control) -> PackedByteArray:
	var out := PackedByteArray()
	for ch in sp.get_children():
		out.append(1 if (ch as Control).visible else 0)
		if ch is TextureRect and (ch as TextureRect).texture != null:
			out.append_array((ch as TextureRect).texture.get_image().get_data())
	return out

func _case_one_page_and_m_click_noop() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster()
	var sc := _spawn(true, false); var c := sc.get_node("EmeraldCanvas") as Control
	var sp := c.get_node("SummaryPanel") as Control
	# Legacy two-page API & state gone:
	if sc.has_method("toggle_summary_page") or sc.has_method("set_summary_page") or sc.has_method("get_summary_page") \
		or (sc.call("get_ui_state") as Dictionary).has("summary_page") or sp.get_node_or_null("SummaryPageHint") != null:
		_free_node(sc); return "legacy two-page summary method/state/hint still present"
	# Ability, item, caught note & all 4 move rows show at once on one page:
	for nm in ["SummaryAbility", "SummaryItem", "SummaryMemoir", "SummaryMove0", "SummaryMove1", "SummaryMove2", "SummaryMove3", "SummaryKeyLine"]:
		if not (sp.get_node(nm) as Control).visible:
			_free_node(sc); return "one-page detail '%s' not visible simultaneously" % nm
	# M and click on SummaryPanel leave the drawn screen & state identical, with zero SFX:
	var sfx_n := [0]; sc.connect("anim_cue", func(_k: String, _p: Dictionary): sfx_n[0] += 1)
	var before := _snapshot_summary_bytes(sp); var st_before := str(sc.call("get_ui_state"))
	_push_key(KEY_M)
	if _snapshot_summary_bytes(sp) != before or str(sc.call("get_ui_state")) != st_before or sfx_n[0] != 0:
		_free_node(sc); return "KEY_M changed screen or emitted SFX (must be no-op)"
	_push_left_click(Vector2(480.0, 520.0))
	if _snapshot_summary_bytes(sp) != before or str(sc.call("get_ui_state")) != st_before or sfx_n[0] != 0:
		_free_node(sc); return "click on SummaryPanel changed screen or emitted SFX (must be no-op)"
	# StatusBanner covers key line while keeping all details visible:
	sc.call("_show_message", "Status check.")
	if not (c.get_node("StatusBanner") as Control).visible or (sp.get_node("SummaryKeyLine") as Control).visible \
		or not (sp.get_node("SummaryAbility") as Control).visible or not (sp.get_node("SummaryMove0") as Control).visible:
		_free_node(sc); return "StatusBanner must hide only SummaryKeyLine and keep details visible"
	# FilterPopup row 0 still accepts 'm' cleanly; active filter updates FilterButton & key line + keeps cursor orange on dimmed slot:
	_push_key(KEY_F); _push_key(KEY_M, 109)
	if str((sc.call("get_ui_state") as Dictionary)["filter_name"]) != "m": _free_node(sc); return "FilterPopup 'm' failed"
	_push_key(KEY_ESCAPE)
	sc.call("set_filter", "", "ghost")
	var fb_bg := (c.get_node("FilterButton/BgTex") as TextureRect).texture.get_image()
	if not _col8_eq(fb_bg.get_pixel(5, 5), Color8(186, 128, 24, 255)) or not str((sc.call("get_rendered_text_audit") as Dictionary)["summary_key_line"]["text"]).contains("Tab"):
		_free_node(sc); return "active filter header or Tab key line missing"
	# Party slot 0 (#328, non-ghost) is under cursor: SlotBg stays bright (btn.modulate.a == 1) while IconTex dims!
	if (c.get_node("PartyPanel/PartySlot0") as Control).modulate.a < 0.99 or (c.get_node("PartyPanel/PartySlot0/IconTex") as Control).modulate.a > 0.7:
		_free_node(sc); return "dimmed slot under cursor did not keep crisp border + dimmed content"
	sc.call("clear_filter")
	# Empty slot shows new line + keeps key line visible:
	sc.set("_zone", "party"); sc.set("_party_idx", 4); sc.call("_refresh_all")
	var emp_txt := str((sc.call("get_rendered_text_audit") as Dictionary).get("summary_empty", {}).get("text", ""))
	if not (sp.get_node("SummaryEmpty") as Control).visible or not (sp.get_node("SummaryKeyLine") as Control).visible or not emp_txt.begins_with("Empty slot"):
		_free_node(sc); return "empty slot line or key line wrong: '%s'" % emp_txt
	# Holding mode shows teal edge and holding key line:
	sc.set("_party_idx", 0); sc.call("_open_action_menu"); _push_key(KEY_ENTER)
	var held_bg := (c.get_node("PartyPanel/PartySlot0/SlotBg") as TextureRect).texture.get_image()
	if not _col8_eq(held_bg.get_pixel(5, 0), Color8(64, 232, 192, 255)) or str((sc.call("get_rendered_text_audit") as Dictionary)["summary_key_line"]["text"]) != "Enter  place       X  cancel":
		_free_node(sc); return "holding teal edge or key line mismatch"
	var ferr := _check_f137(sc); _free_node(sc); return ferr

func _fail_sc(sc: Node, msg: String) -> String:
	_free_node(sc); return msg

func _click_guard_snapshot(sc: Control) -> Dictionary:
	var st: Dictionary = sc.call("get_ui_state") as Dictionary
	return {
		"mode": str(st["mode"]), "zone": str(st["zone"]),
		"party_idx": int(st["party_idx"]), "box_slot": int(st["box_slot"]), "box_idx": int(st["box_idx"]),
		"held": str(st["held"]), "last_message": str(st["last_message"]), "banner_visible": bool(st["banner_visible"]),
		"confirm_idx": int(st["confirm_idx"]), "confirm_prompt": str(st["confirm_prompt"]),
		"filter_name": str(st["filter_name"]), "filter_type": str(st["filter_type"]),
	}

func _case_clicks_match_keys_in_every_mode() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster()
	# Seed box slot 5 (index 4) with a distinct synthetic species (#355 WispFaded) for the F153 falsifying case:
	var b4 := _make_mon("b0_4", 355, 16, 35, {"ability_id": 26, "nature": 6, "gender": 1})
	b4.location = "pc_box"; b4.box_index = 0; b4.box_slot = 4; DB.save_pokemon_instance(b4)
	var sc := _spawn(true, false); var c := sc.get_node("EmeraldCanvas") as Control
	var action_pop := c.get_node("ActionPopup") as Control
	var filter_pop := c.get_node("FilterPopup") as Control
	var confirm_msg := c.get_node("ConfirmMsgBox") as Control
	var confirm_choice := c.get_node("ConfirmChoiceBox") as Control
	var cues: Array[String] = []
	sc.connect("anim_cue", func(k: String, _p: Dictionary): cues.append(k))
	var lr: Dictionary = sc.call("get_layout_rects") as Dictionary
	var p0_c := ((lr["party_slots"] as Array)[0] as Rect2).get_center()
	var p1_c := ((lr["party_slots"] as Array)[1] as Rect2).get_center()
	var p2_c := ((lr["party_slots"] as Array)[2] as Rect2).get_center()
	var b0_c := ((lr["box_slots"] as Array)[0] as Rect2).get_center()
	var b4_c := ((lr["box_slots"] as Array)[4] as Rect2).get_center()
	var b5_c := ((lr["box_slots"] as Array)[5] as Rect2).get_center()
	var prev_c := (lr["prev_box_btn"] as Rect2).get_center()
	var next_c := (lr["next_box_btn"] as Rect2).get_center()
	var filt_c := (lr["filter_btn"] as Rect2).get_center()
	var done_c := ((lr["filter_action_btns"] as Array)[2] as Rect2).get_center()
	var yes_c := (lr["confirm_yes_btn"] as Rect2).get_center()
	var no_c := (lr["confirm_no_btn"] as Rect2).get_center()
	if p0_c != Vector2(160, 77) or p1_c != Vector2(160, 139) or p2_c != Vector2(160, 201) \
		or b0_c != Vector2(386, 96) or b4_c != Vector2(786, 96) or b5_c != Vector2(886, 96) \
		or prev_c != Vector2(336, 20) or next_c != Vector2(744, 20) or filt_c != Vector2(860, 20):
		return _fail_sc(sc, "control centre geometry mismatch")

	# 1. Browse mode: <, >, FILTER, and slot click work unchanged:
	cues.clear(); _push_left_click(prev_c)
	var st: Dictionary = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "browse" or int(st["box_idx"]) != 17 or cues != ["menu_move"]:
		return _fail_sc(sc, "browse < click failed: st=%s cues=%s" % [str(st), str(cues)])
	cues.clear(); _push_left_click(next_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "browse" or int(st["box_idx"]) != 0 or cues != ["menu_move"]:
		return _fail_sc(sc, "browse > click failed: st=%s cues=%s" % [str(st), str(cues)])
	cues.clear(); _push_left_click(filt_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "filter" or not filter_pop.visible or cues != ["menu_select"]:
		return _fail_sc(sc, "browse FILTER click failed: st=%s cues=%s" % [str(st), str(cues)])
	cues.clear(); _push_left_click(done_c)
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "browse" or filter_pop.visible or cues != ["menu_cancel"]:
		return _fail_sc(sc, "filter DONE button click failed")
	cues.clear(); _push_left_click(b4_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "action" or not action_pop.visible or str(st["zone"]) != "box" or int(st["box_slot"]) != 4 or cues != ["menu_select"]:
		return _fail_sc(sc, "browse box slot 5 click failed: st=%s cues=%s" % [str(st), str(cues)])
	_push_key(KEY_ESCAPE)
	cues.clear(); _push_left_click(p0_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "action" or not action_pop.visible or str(st["zone"]) != "party" or int(st["party_idx"]) != 0 or cues != ["menu_select"]:
		return _fail_sc(sc, "browse party slot 1 click failed: st=%s cues=%s" % [str(st), str(cues)])

	# 2. Action mode — F153 falsifying case: menu open on party slot 1, click box slot 5:
	cues.clear(); _push_left_click(b4_c)
	st = sc.call("get_ui_state") as Dictionary
	if action_pop.visible or str(st["mode"]) != "browse" or cues != ["menu_cancel"] \
		or str(st["zone"]) != "box" or int(st["box_slot"]) != 4 or str(st["focused_uid"]) != "b0_4":
		return _fail_sc(sc, "F153 falsifier failed: vis=%s mode=%s cues=%s zone=%s slot=%d uid=%s" % [
			str(action_pop.visible), str(st["mode"]), str(cues), str(st["zone"]), int(st["box_slot"]), str(st["focused_uid"])])
	# Enter now opens menu for box slot 5, and RELEASE names box slot 5's Pokemon (WispFaded):
	_push_key(KEY_ENTER)
	st = sc.call("get_ui_state") as Dictionary
	if not action_pop.visible or str(st["mode"]) != "action" or str(st["focused_uid"]) != "b0_4" \
		or not _rect_eq(action_pop.get_global_rect(), Rect2(612, 72, 120, 84)):
		return _fail_sc(sc, "Enter after box slot 5 click did not open box slot 5 menu: st=%s rect=%s" % [str(st), str(action_pop.get_global_rect())])
	_push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "release_1" or str(st["confirm_prompt"]) != "Release WispFaded?":
		return _fail_sc(sc, "RELEASE after box slot 5 click wrong prompt: '%s' mode=%s" % [str(st["confirm_prompt"]), str(st["mode"])])
	_push_key(KEY_ESCAPE)

	# 3. Action mode: party slot click, < click, > click, FILTER click, and menu own button click:
	_push_key(KEY_ENTER) # menu open on box slot 5
	cues.clear(); _push_left_click(p1_c)
	st = sc.call("get_ui_state") as Dictionary
	if action_pop.visible or str(st["mode"]) != "browse" or cues != ["menu_cancel"] \
		or str(st["zone"]) != "party" or int(st["party_idx"]) != 1 or str(st["focused_uid"]) != "p1":
		return _fail_sc(sc, "action mode party slot click failed: st=%s cues=%s" % [str(st), str(cues)])
	_push_left_click(p0_c) # menu open on party slot 1
	cues.clear(); _push_left_click(p0_c) # clicking same slot also closes menu, no menu reopens
	st = sc.call("get_ui_state") as Dictionary
	if action_pop.visible or str(st["mode"]) != "browse" or str(st["zone"]) != "party" or int(st["party_idx"]) != 0 or cues != ["menu_cancel"]:
		return _fail_sc(sc, "action mode same-slot click failed: vis=%s mode=%s cues=%s" % [str(action_pop.visible), str(st["mode"]), str(cues)])
	_push_left_click(p0_c) # menu open on party slot 1
	cues.clear(); _push_left_click(prev_c)
	st = sc.call("get_ui_state") as Dictionary
	if action_pop.visible or str(st["mode"]) != "browse" or int(st["box_idx"]) != 0 or cues != ["menu_cancel"]:
		return _fail_sc(sc, "action mode < click failed: vis=%s mode=%s box=%d cues=%s" % [str(action_pop.visible), str(st["mode"]), int(st["box_idx"]), str(cues)])
	_push_left_click(p0_c)
	cues.clear(); _push_left_click(next_c)
	st = sc.call("get_ui_state") as Dictionary
	if action_pop.visible or str(st["mode"]) != "browse" or int(st["box_idx"]) != 0 or cues != ["menu_cancel"]:
		return _fail_sc(sc, "action mode > click failed: vis=%s mode=%s box=%d cues=%s" % [str(action_pop.visible), str(st["mode"]), int(st["box_idx"]), str(cues)])
	_push_left_click(p0_c)
	cues.clear(); _push_left_click(filt_c)
	st = sc.call("get_ui_state") as Dictionary
	if action_pop.visible or filter_pop.visible or str(st["mode"]) != "browse" or cues != ["menu_cancel"]:
		return _fail_sc(sc, "action mode FILTER click failed: ap=%s fp=%s mode=%s cues=%s" % [str(action_pop.visible), str(filter_pop.visible), str(st["mode"]), str(cues)])
	# Click one of the action menu's own buttons (MOVE/SWAP):
	_push_left_click(p0_c)
	var move_btn_c := (c.get_node("ActionPopup/ActBtn_move") as Control).get_global_rect().get_center()
	cues.clear(); _push_left_click(move_btn_c)
	st = sc.call("get_ui_state") as Dictionary
	if action_pop.visible or str(st["mode"]) != "holding" or str((st["held"] as Dictionary).get("uid", "")) != "p0" \
		or bool((st["held"] as Dictionary).get("reorder_only", true)) or cues != ["menu_select"]:
		return _fail_sc(sc, "action menu ActBtn_move click failed: st=%s cues=%s" % [str(st), str(cues)])

	# 4. Holding (move) mode: FILTER does nothing; < and > switch box; slot click places Pokemon:
	var hold_snap := _click_guard_snapshot(sc)
	cues.clear(); _push_left_click(filt_c)
	if _click_guard_snapshot(sc) != hold_snap or filter_pop.visible or not cues.is_empty():
		return _fail_sc(sc, "holding(move) FILTER click mutated state or emitted cue: cues=%s snap=%s" % [str(cues), str(_click_guard_snapshot(sc))])
	cues.clear(); _push_left_click(prev_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "holding" or int(st["box_idx"]) != 17 or str((st["held"] as Dictionary).get("uid", "")) != "p0" or cues != ["menu_move"]:
		return _fail_sc(sc, "holding(move) < click failed: st=%s cues=%s" % [str(st), str(cues)])
	cues.clear(); _push_left_click(next_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "holding" or int(st["box_idx"]) != 0 or cues != ["menu_move"]:
		return _fail_sc(sc, "holding(move) > click failed")
	cues.clear(); _push_left_click(b5_c) # deposit p0 to empty BoxSlot5
	st = sc.call("get_ui_state") as Dictionary
	var p0_moved := DB.load_pokemon_instance("p0")
	if str(st["mode"]) != "browse" or not (st["held"] as Dictionary).is_empty() or cues != ["use_item"] \
		or p0_moved == null or p0_moved.location != "pc_box" or p0_moved.box_index != 0 or p0_moved.box_slot != 5:
		return _fail_sc(sc, "holding(move) box slot place failed: st=%s cues=%s" % [str(st), str(cues)])
	# Hold p0 from BoxSlot5 and place onto empty PartySlot2 -> withdraws back to party [p1, p2, p0]:
	_push_left_click(b5_c)
	_push_left_click((c.get_node("ActionPopup/ActBtn_move") as Control).get_global_rect().get_center())
	cues.clear(); _push_left_click(p2_c)
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "browse" or cues != ["use_item"] or DB.get_party_uids() != ["p1", "p2", "p0"]:
		return _fail_sc(sc, "holding(move) party slot place failed: party=%s cues=%s" % [str(DB.get_party_uids()), str(cues)])

	# 5. Holding (reorder_only) mode: box slot, <, >, FILTER do nothing; party slot reorders:
	_push_left_click(p0_c)
	_push_left_click((c.get_node("ActionPopup/ActBtn_reorder") as Control).get_global_rect().get_center())
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "holding" or not bool((st["held"] as Dictionary).get("reorder_only", false)):
		return _fail_sc(sc, "failed to enter holding(reorder_only)")
	var ro_snap := _click_guard_snapshot(sc)
	for ro_pt in [["box_slot", b4_c], ["prev_box", prev_c], ["next_box", next_c], ["filter", filt_c]]:
		cues.clear(); _push_left_click(ro_pt[1] as Vector2)
		if _click_guard_snapshot(sc) != ro_snap or filter_pop.visible or not cues.is_empty():
			return _fail_sc(sc, "holding(reorder_only) %s click mutated state or emitted cue: cues=%s got=%s exp=%s" % [
				str(ro_pt[0]), str(cues), str(_click_guard_snapshot(sc)), str(ro_snap)])
	cues.clear(); _push_left_click(p2_c) # swap party 0 (p1) <-> party 2 (p0) -> [p0, p2, p1]
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "browse" or cues != ["use_item"] or DB.get_party_uids() != ["p0", "p2", "p1"]:
		return _fail_sc(sc, "holding(reorder_only) party slot click failed: party=%s cues=%s" % [str(DB.get_party_uids()), str(cues)])

	# 6. Filter, release_1, and release_2: clicks on party slot, box slot, <, >, FILTER all do nothing (0 cues):
	_push_left_click(filt_c) # enter MODE_FILTER on zone=party, party_idx=2, box_idx=0, box_slot=5
	var f_snap := _click_guard_snapshot(sc)
	for pt in [["party_slot", p1_c], ["box_slot", b4_c], ["prev_box", prev_c], ["next_box", next_c], ["filter", filt_c]]:
		cues.clear(); _push_left_click(pt[1] as Vector2)
		if _click_guard_snapshot(sc) != f_snap or not filter_pop.visible or not cues.is_empty():
			return _fail_sc(sc, "MODE_FILTER %s click leaked: cues=%s got=%s exp=%s" % [str(pt[0]), str(cues), str(_click_guard_snapshot(sc)), str(f_snap)])
	_push_left_click(done_c) # close filter via DONE button

	_push_left_click(b4_c); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER) # MODE_RELEASE_1 on b0_4
	var r1_snap := _click_guard_snapshot(sc)
	if str(r1_snap["mode"]) != "release_1": return _fail_sc(sc, "failed to enter MODE_RELEASE_1")
	for pt in [["party_slot", p1_c], ["box_slot", b0_c], ["prev_box", prev_c], ["next_box", next_c], ["filter", filt_c]]:
		cues.clear(); _push_left_click(pt[1] as Vector2)
		if _click_guard_snapshot(sc) != r1_snap or not confirm_msg.visible or not confirm_choice.visible or not cues.is_empty():
			return _fail_sc(sc, "MODE_RELEASE_1 %s click leaked: cues=%s got=%s exp=%s" % [str(pt[0]), str(cues), str(_click_guard_snapshot(sc)), str(r1_snap)])
	cues.clear(); _push_left_click(yes_c) # advance via YES button -> MODE_RELEASE_2
	var r2_snap := _click_guard_snapshot(sc)
	if str(r2_snap["mode"]) != "release_2" or cues != ["menu_select"]:
		return _fail_sc(sc, "release_1 YES button click failed")
	for pt in [["party_slot", p1_c], ["box_slot", b0_c], ["prev_box", prev_c], ["next_box", next_c], ["filter", filt_c]]:
		cues.clear(); _push_left_click(pt[1] as Vector2)
		if _click_guard_snapshot(sc) != r2_snap or not confirm_msg.visible or not confirm_choice.visible or not cues.is_empty():
			return _fail_sc(sc, "MODE_RELEASE_2 %s click leaked: cues=%s got=%s exp=%s" % [str(pt[0]), str(cues), str(_click_guard_snapshot(sc)), str(r2_snap)])
	cues.clear(); _push_left_click(no_c) # abort via NO button
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "browse" or cues != ["menu_cancel"] or DB.load_pokemon_instance("b0_4") == null:
		return _fail_sc(sc, "release_2 NO button click failed")

	var aerr := _check_text_audit(sc); var ferr := _check_f137(sc); _free_node(sc)
	return aerr if aerr != "" else ferr

func run_test() -> bool:
	_build_synth_cache(); var ok := true
	for row in [
		["layout_icons_tokens_and_nature", Callable(self, "_case_layout_icons_tokens_and_nature")],
		["box_switch_and_atomic_moves_reload", Callable(self, "_case_box_switch_and_atomic_moves_reload")],
		["filter_across_18_boxes_f137", Callable(self, "_case_filter_across_18_boxes_f137")],
		["double_confirm_release", Callable(self, "_case_double_confirm_release")],
		["remote_send_to_pc_and_stranded_rule", Callable(self, "_case_remote_send_to_pc_and_stranded_rule")],
		["home_hub_and_overlay_hooks", Callable(self, "_case_home_hub_and_overlay_hooks")],
		["caps_top_and_font_sizes_per_row", Callable(self, "_case_caps_top_and_font_sizes_per_row")],
		["exhaustive_text_fit", Callable(self, "_case_exhaustive_text_fit")],
		["six_mockup_states_colors_bars_stripes_x2", Callable(self, "_case_six_mockup_states_colors_bars_stripes_x2")],
		["one_page_and_m_click_noop", Callable(self, "_case_one_page_and_m_click_noop")],
		["clicks_match_keys_in_every_mode", Callable(self, "_case_clicks_match_keys_in_every_mode")],
	]:
		var err := str((row[1] as Callable).call())
		if err != "": push_error("pc_box_ui_test [%s]: %s" % [str(row[0]), err]); ok = false
	_cleanup(); return ok
