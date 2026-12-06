extends Node

## Item 142 (M203, Phase 6 Slice P6-6): PC Box Screen & Remote "Send to PC" F137 UI tests.

const AssetDBRef := preload("res://rom/asset_db.gd")
const DataPackRef := preload("res://rom/data_pack.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const PcBoxScreenRef := preload("res://scenes/pc_box_screen.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const InteriorViewRef := preload("res://world/interior/interior_view.gd")
const PlayerWalkerRef := preload("res://world/player_walker.gd")

const TEST_ROOT := "user://test/item142_pc_box_ui_test"
const SYNTH_CACHE := TEST_ROOT + "/synth_cache"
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
	_write_png(root.path_join("icons/pokemon_box/328.png"), 32, 32, Color8(204, 148, 68, 255))
	_write_png(root.path_join("icons/pokemon_box/607.png"), 32, 32, Color8(136, 98, 214, 255))
	_write_png(root.path_join("icons/pokemon_box/92.png"), 32, 32, Color8(92, 64, 148, 255))
	_write_png(root.path_join("sprites/front/328.png"), 96, 96, Color8(204, 148, 68, 255))
	_write_png(root.path_join("sprites/front/607.png"), 96, 96, Color8(136, 98, 214, 255))
	_write_png(root.path_join("sprites/front/856.png"), 96, 96, Color8(224, 118, 168, 255))
	_write_png(root.path_join("battle_ui/hud/window_frame.png"), 24, 24, Color8(248, 248, 244, 255))
	_write_png(root.path_join("battle_ui/hud/cursor_arrow.png"), 8, 16, Color8(66, 66, 66, 255))
	_write_png(root.path_join("battle_ui/hud/party_bg.png"), 240, 160, Color8(72, 128, 96, 255))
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

func _last_opaque_x(tr: TextureRect) -> int:
	if tr == null or tr.texture == null: return -1
	var img := tr.texture.get_image()
	if img == null or img.is_empty(): return -1
	var lim_x := mini(img.get_width(), int(round(tr.size.x)))
	var lim_y := mini(img.get_height(), int(round(tr.size.y)))
	for x in range(lim_x - 1, -1, -1):
		for y in range(lim_y):
			if img.get_pixel(x, y).a >= 0.5: return int(round(tr.position.x)) + x
	return -1

func _first_opaque_x(tr: TextureRect) -> int:
	if tr == null or tr.texture == null: return -1
	var img := tr.texture.get_image()
	if img == null or img.is_empty(): return -1
	var lim_x := mini(img.get_width(), int(round(tr.size.x)))
	var lim_y := mini(img.get_height(), int(round(tr.size.y)))
	for x in range(lim_x):
		for y in range(lim_y):
			if img.get_pixel(x, y).a >= 0.5: return int(round(tr.position.x)) + x
	return -1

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
	_seed_roster(); var sc := _spawn(true, false); var lr: Dictionary = sc.call("get_layout_rects") as Dictionary
	if not _rect_eq(lr["root"] as Rect2, Rect2(0, 0, 960, 640)) or not _rect_eq(lr["emerald_canvas"] as Rect2, Rect2(0, 0, 240, 160)) or (lr["emerald_scale"] as Vector2) != Vector2(4, 4):
		_free_node(sc); return "root or EmeraldCanvas 240x160 x4 mismatch"
	var p_slots: Array = lr["party_slots"]; var b_slots: Array = lr["box_slots"]
	var p_panel := lr["party_panel"] as Rect2; var b_panel := lr["box_panel"] as Rect2; var s_panel := lr["summary_panel"] as Rect2
	if p_slots.size() != 6 or b_slots.size() != 30 or not _rect_eq(p_panel, Rect2(2, 17, 76, 88)) or not _rect_eq(b_panel, Rect2(80, 17, 158, 88)) or not _rect_eq(s_panel, Rect2(2, 106, 236, 52)):
		_free_node(sc); return "panel rect or slot count mismatch"
	for i in range(6):
		var r: Rect2 = p_slots[i]
		if r.position.x < 0 or r.position.y < 0 or r.end.x > p_panel.size.x or r.end.y > p_panel.size.y: _free_node(sc); return "PartySlot%d OOB" % i
		for j in range(i + 1, 6):
			if r.intersects(p_slots[j] as Rect2): _free_node(sc); return "PartySlot overlap %d/%d" % [i, j]
	for i in range(30):
		var r: Rect2 = b_slots[i]
		if r.position.x < 0 or r.position.y < 0 or r.end.x > b_panel.size.x or r.end.y > b_panel.size.y: _free_node(sc); return "BoxSlot%d OOB" % i
		for j in range(i + 1, 30):
			if r.intersects(b_slots[j] as Rect2): _free_node(sc); return "BoxSlot overlap %d/%d" % [i, j]
	if absf((p_slots[5] as Rect2).end.y - 85.0) > 0.01 or absf((b_slots[29] as Rect2).end.x - 156.0) > 0.01 or absf((b_slots[29] as Rect2).end.y - 86.0) > 0.01:
		_free_node(sc); return "V-Layout endpoint mismatch"
	var canvas := sc.get_node("EmeraldCanvas") as Control
	if str((canvas.get_node("PartyPanel/PartySlot0/IconTex") as TextureRect).get_meta("icon_source")) != "bw_box_icon": _free_node(sc); return "expected bw_box_icon for #328"
	if str((canvas.get_node("PartyPanel/PartySlot2/IconTex") as TextureRect).get_meta("icon_source")) != "fan_sprite": _free_node(sc); return "expected fan_sprite for #856"
	if not (canvas.get_node("PartyPanel/PartySlot0/ItemPip") as Control).visible or not (canvas.get_node("PartyPanel/PartySlot1/FaintPip") as Control).visible:
		_free_node(sc); return "held item or fainted pip not visible"
	if PcBoxScreenRef.format_nature_label(3, -1, SYNTH_CACHE) != "Bravo" or PcBoxScreenRef.format_nature_label(15, 3, SYNTH_CACHE) != "Bravo (M)" or PcBoxScreenRef.format_nature_label(0, -1, SYNTH_CACHE) != "Hardy":
		_free_node(sc); return "nature label mismatch"
	_push_key(KEY_DOWN); _push_key(KEY_DOWN) # focus long-named dual-type #856
	var aerr := _check_text_audit(sc); var ferr := _check_f137(sc); _free_node(sc)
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
	_push_key(KEY_ENTER) # NO aborts
	if DB.load_pokemon_instance("p2") == null: _free_node(sc); return "step 2 NO deleted mon"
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

func _audit_party_strip_sweep(cache_dir: String, no_rom: bool, tag: String) -> String:
	var err := _open_fresh_db()
	if err != "": return err
	var sc := (load("res://scenes/pc_box_screen.tscn") as PackedScene).instantiate() as Control
	add_child(sc); sc.call("open_for_db", DB, true, cache_dir, no_rom, false)
	var canvas := sc.get_node("EmeraldCanvas") as Control
	var is_rom := EmeraldFontRef.has_rom_font(cache_dir, no_rom)
	var ell := "…" if is_rom else ".."
	# Direct check of #328 at Lv.12 & Lv.100 first so falsifiers report crisp F144 lines.
	var probe_mons: Array = [_make_mon("pr_328_12", 328, 12, 34), _make_mon("pr_740_100", 740, 100, 200)]
	sc.set("_party_mons", probe_mons); sc.call("_refresh_party")
	var pr0 := canvas.get_node("PartyPanel/PartySlot0") as Button
	var pr0_gap := _first_opaque_x(pr0.get_node("LevelTex") as TextureRect) - _last_opaque_x(pr0.get_node("NameTex") as TextureRect) - 1
	var pr1_lv := canvas.get_node("PartyPanel/PartySlot1/LevelTex") as TextureRect
	var lv100_str := "%s100" % EmeraldFontRef.LV_TOKEN
	var lv100_mw := EmeraldFontRef.measure_text(lv100_str, "small", cache_dir, no_rom)
	if absf(pr1_lv.size.x - float(lv100_mw)) > 0.01:
		var pr1_w := pr1_lv.size.x
		_free_node(sc); return "%s dex=#740 lv=100: LevelTex width %.0f != measured %d (Lv100 clipped)" % [tag, pr1_w, lv100_mw]
	if pr0_gap < 2:
		_free_node(sc); return "%s dex=#328 lv=12: opaque pixel gap %d < 2" % [tag, pr0_gap]
	if is_rom:
		for lv_exp in [[5, 13], [12, 18], [100, 23]]:
			var lvs := "%s%d" % [EmeraldFontRef.LV_TOKEN, int(lv_exp[0])]
			var mw := EmeraldFontRef.measure_text(lvs, "small", cache_dir, false)
			if mw != int(lv_exp[1]):
				_free_node(sc); return "%s ROM small width for %s = %d != expected %d" % [tag, lvs, mw, int(lv_exp[1])]
			var unc := EmeraldFontRef.render_text_image(lvs, Color.WHITE, Color.BLACK, "small", 0, 10, HORIZONTAL_ALIGNMENT_LEFT, cache_dir, false)
			var used := unc.get_used_rect()
			if used.size.x > 0 and used.end.x > mw:
				_free_node(sc); return "%s ROM glyph drop-shadow clipped for %s: used_end=%d > mw=%d" % [tag, lvs, used.end.x, mw]
	var lv_list: Array[int] = [5, 12, 100]
	var min_gap := 999; var checked := 0
	for base_dex in range(1, 906, 6):
		var batch: Array = []
		var count := mini(6, 906 - base_dex)
		for bi in range(count):
			batch.append(_make_mon("sw_%d" % (base_dex + bi), base_dex + bi, 5, 30))
		sc.set("_party_mons", batch)
		for lv in lv_list:
			var lvs := "%s%d" % [EmeraldFontRef.LV_TOKEN, lv]
			var lv_mw := EmeraldFontRef.measure_text(lvs, "small", cache_dir, no_rom)
			for bi in range(count): (batch[bi] as Object).set("level", lv)
			sc.call("_refresh_party")
			var audit: Dictionary = sc.call("get_rendered_text_audit") as Dictionary
			for bi in range(count):
				var dex := base_dex + bi
				var btn := canvas.get_node("PartyPanel/PartySlot%d" % bi) as Button
				var n_tr := btn.get_node("NameTex") as TextureRect
				var l_tr := btn.get_node("LevelTex") as TextureRect
				if absf(l_tr.size.x - float(lv_mw)) > 0.01 or absf(l_tr.position.x + l_tr.size.x - 69.0) > 0.01:
					var got_lr := str(l_tr.get_rect())
					_free_node(sc); return "%s dex=#%d lv=%d: LevelTex rect %s != (%d,0,%d,10)" % [tag, dex, lv, got_lr, 69 - lv_mw, lv_mw]
				if l_tr.texture == null or l_tr.texture.get_width() != lv_mw:
					_free_node(sc); return "%s dex=#%d lv=%d: LevelTex drawn width != measured %d" % [tag, dex, lv, lv_mw]
				var lv_rec: Dictionary = audit.get("party_lv_%d" % bi, {})
				if str(lv_rec.get("text", "")) != lvs:
					_free_node(sc); return "%s dex=#%d lv=%d: level text truncated '%s'" % [tag, dex, lv, str(lv_rec.get("text", ""))]
				var exp_nw := int(round(l_tr.position.x)) - 2 - 13
				if absf(n_tr.position.x - 13.0) > 0.01 or absf(n_tr.size.x - float(exp_nw)) > 0.01:
					var got_nr := str(n_tr.get_rect())
					_free_node(sc); return "%s dex=#%d lv=%d: NameTex rect %s != (13,0,%d,10)" % [tag, dex, lv, got_nr, exp_nw]
				var full_nm := str(sc.call("_sanitize_text", TextTokensRef.resolve("{species:%d}" % dex, cache_dir)))
				var drawn_nm := str((audit.get("party_name_%d" % bi, {}) as Dictionary).get("text", ""))
				if drawn_nm != full_nm and not drawn_nm.ends_with(ell):
					_free_node(sc); return "%s dex=#%d lv=%d: name '%s' neither whole nor ends in '%s'" % [tag, dex, lv, drawn_nm, ell]
				if EmeraldFontRef.measure_text(drawn_nm, "small", cache_dir, no_rom) > exp_nw:
					_free_node(sc); return "%s dex=#%d lv=%d: name '%s' overflows %d" % [tag, dex, lv, drawn_nm, exp_nw]
				var lx := _last_opaque_x(n_tr); var fx := _first_opaque_x(l_tr)
				if lx < 13 or fx < 13:
					_free_node(sc); return "%s dex=#%d lv=%d: missing opaque pixels (name=%d lv=%d)" % [tag, dex, lv, lx, fx]
				var gap := fx - lx - 1
				if gap < 2:
					_free_node(sc); return "%s dex=#%d lv=%d: opaque pixel gap %d < 2 (name_end=%d lv_start=%d)" % [tag, dex, lv, gap, lx, fx]
				if gap < min_gap: min_gap = gap
				checked += 1
	_free_node(sc)
	if checked != 2715: return "%s expected 2715 combos, got %d" % [tag, checked]
	print("[PC BOX F144 PARTY] %s checked=%d/2715 min_gap=%dpx" % [tag, checked, min_gap])
	return ""

func _case_party_strip_all_species_levels_f144() -> String:
	var has_real_sp := FileAccess.file_exists(AssetDBRef.DEFAULT_CACHE_DIR + "/text/en/species.json")
	var std_cache := AssetDBRef.DEFAULT_CACHE_DIR if has_real_sp else SYNTH_CACHE
	var e1 := _audit_party_strip_sweep(std_cache, true, "standin")
	if e1 != "": return e1
	if EmeraldFontRef.has_rom_font(AssetDBRef.DEFAULT_CACHE_DIR, false):
		var e2 := _audit_party_strip_sweep(AssetDBRef.DEFAULT_CACHE_DIR, false, "rom")
		if e2 != "": return e2
	return ""

func _case_summary_two_pages_moves_and_memoir_f144() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	# 142_02-like 4-move mon (long synthetic moves when no real text cache), plus 2-move & 0-move mons.
	var has_real_mv := FileAccess.file_exists(AssetDBRef.DEFAULT_CACHE_DIR + "/text/en/moves.json")
	var has_rom_font := EmeraldFontRef.has_rom_font(AssetDBRef.DEFAULT_CACHE_DIR, false)
	var test_cache := AssetDBRef.DEFAULT_CACHE_DIR if has_real_mv else SYNTH_CACHE
	if not has_real_mv:
		var root := ProjectSettings.globalize_path(SYNTH_CACHE)
		_write_json(root.path_join("text/en/moves.json"), {
			"33": "BumpHit", "52": "CinderPop", "93": "MindTap", "247": "DuskOrb",
			"310": "StartleStrike", "673": "FocusSightBeam", "44": "ChompFang", "189": "SiltSplash",
		})
		AssetDBRef.clear_memory_cache()
	var m_four := _make_mon("m4", 328, 12, 35, {
		"ability_id": 71 if has_real_mv else 52, "held_item_id": 234, "nature": 3, "gender": 1,
		"caught_area_id": "hood:washington-dc:national-mall", "caught_category": "parkland", "caught_game_day": 1,
		"moves": [{"move_id": 310, "pp": 15, "pp_max": 15}, {"move_id": 673, "pp": 30, "pp_max": 30}, {"move_id": 44, "pp": 25, "pp_max": 25}, {"move_id": 189, "pp": 10, "pp_max": 10}],
	})
	var m_two := _make_mon("m2", 607, 14, 38, {
		"ability_id": 18, "gender": 2, "caught_area_id": "", "caught_category": "", "caught_game_day": 7,
		"moves": [{"move_id": 33, "pp": 35, "pp_max": 35}, {"move_id": 52, "pp": 25, "pp_max": 25}],
	})
	var m_zero := _make_mon("m0", 856, 15, 36, {
		"ability_id": 131, "gender": 2, "caught_area_id": "hood:washington-dc:dupont-circle", "caught_category": "", "caught_game_day": 0,
		"moves": [],
	})
	var m_leg := _make_mon("ml", 92, 10, 28, {
		"ability_id": 26, "gender": 1, "caught_area_id": "route:washington-dc:west-potomac-park#1", "caught_category": "parkland", "caught_game_day": 4,
		"moves": [{"move_id": 93, "pp": 25, "pp_max": 25}],
	})
	DB.add_to_party_or_box(m_four); DB.add_to_party_or_box(m_two); DB.add_to_party_or_box(m_zero)
	m_leg.location = "pc_box"; m_leg.box_index = 0; m_leg.box_slot = 0; DB.save_pokemon_instance(m_leg)
	var sc := (load("res://scenes/pc_box_screen.tscn") as PackedScene).instantiate() as Control
	add_child(sc); sc.call("open_for_db", DB, true, test_cache, not has_rom_font, false)
	var sp := sc.get_node("EmeraldCanvas/SummaryPanel") as Control
	# Fail crisply on old single-line SummaryMoves (R1 RED & R2 falsifier #2):
	var old_mv := sp.get_node_or_null("SummaryMoves") as TextureRect
	if old_mv != null:
		var old_txt := str(((sc.call("get_rendered_text_audit") as Dictionary).get("summary_moves", {}) as Dictionary).get("text", ""))
		_free_node(sc); return "legacy single-line SummaryMoves still present (ellipsis=%s text='%s')" % [str(_has_ellipsis(old_txt)), old_txt]
	var portrait := sp.get_node_or_null("SummaryPortrait") as TextureRect
	var hint := sp.get_node_or_null("SummaryPageHint") as TextureRect
	var ab_tr := sp.get_node_or_null("SummaryAbility") as TextureRect
	var it_tr := sp.get_node_or_null("SummaryItem") as TextureRect
	var mem_tr := sp.get_node_or_null("SummaryMemoir") as TextureRect
	if portrait == null or not _rect_eq(portrait.get_rect(), Rect2(8, 4, 32, 32)):
		var got_pr := str(portrait.get_rect()) if portrait != null else "null"
		_free_node(sc); return "SummaryPortrait rect mismatch: %s" % got_pr
	if hint == null or not _rect_eq(hint.get_rect(), Rect2(6, 37, 37, 10)):
		var got_hr := str(hint.get_rect()) if hint != null else "null"
		_free_node(sc); return "SummaryPageHint rect mismatch: %s" % got_hr
	if ab_tr == null or not _rect_eq(ab_tr.get_rect(), Rect2(45, 25, 92, 10)) or it_tr == null or not _rect_eq(it_tr.get_rect(), Rect2(139, 25, 90, 10)):
		_free_node(sc); return "SummaryAbility/Item rect mismatch"
	if mem_tr == null or not _rect_eq(mem_tr.get_rect(), Rect2(45, 35, 184, 10)):
		var got_mr := str(mem_tr.get_rect()) if mem_tr != null else "null"
		_free_node(sc); return "SummaryMemoir rect mismatch: %s" % got_mr
	var exp_mrects: Array[Rect2] = [Rect2(45, 25, 92, 10), Rect2(139, 25, 90, 10), Rect2(45, 35, 92, 10), Rect2(139, 35, 90, 10)]
	var m_trs: Array[TextureRect] = []
	for mi in range(4):
		var mt := sp.get_node_or_null("SummaryMove%d" % mi) as TextureRect
		if mt == null or not _rect_eq(mt.get_rect(), exp_mrects[mi]):
			_free_node(sc); return "SummaryMove%d rect mismatch" % mi
		m_trs.append(mt)
	# Opens on Page 1:
	var audit: Dictionary = sc.call("get_rendered_text_audit") as Dictionary
	if int((sc.call("get_ui_state") as Dictionary).get("summary_page", 0)) != 1 or not ab_tr.visible or not it_tr.visible or not mem_tr.visible or not hint.visible:
		_free_node(sc); return "screen did not open on page 1"
	for mt in m_trs:
		if mt.visible: _free_node(sc); return "move cell visible on page 1"
	if str((audit.get("summary_page_hint", {}) as Dictionary).get("text", "")) != "M:MOVES":
		_free_node(sc); return "page 1 hint mismatch: '%s'" % str((audit.get("summary_page_hint", {}) as Dictionary).get("text", ""))
	var mem1 := str((audit.get("summary_memoir", {}) as Dictionary).get("text", ""))
	if mem1 != "Day 1, National Mall" or _has_ellipsis(mem1):
		_free_node(sc); return "memoir day+area mismatch: '%s'" % mem1
	# Check Day-only, area-only, and route-leg memoir formatting:
	_push_key(KEY_DOWN)
	if str(((sc.call("get_rendered_text_audit") as Dictionary).get("summary_memoir", {}) as Dictionary).get("text", "")) != "Day 7":
		_free_node(sc); return "memoir day-only mismatch"
	_push_key(KEY_DOWN)
	if str(((sc.call("get_rendered_text_audit") as Dictionary).get("summary_memoir", {}) as Dictionary).get("text", "")) != "Dupont Circle":
		_free_node(sc); return "memoir area-only mismatch"
	_push_key(KEY_UP); _push_key(KEY_UP); _push_key(KEY_RIGHT)
	if str(((sc.call("get_rendered_text_audit") as Dictionary).get("summary_memoir", {}) as Dictionary).get("text", "")) != "Day 4, West Potomac Park":
		_free_node(sc); return "memoir route-leg mismatch"
	_push_key(KEY_LEFT)
	# Flip to Page 2 via real KEY_M (F137):
	_push_key(KEY_M)
	audit = sc.call("get_rendered_text_audit") as Dictionary
	if int((sc.call("get_ui_state") as Dictionary).get("summary_page", 0)) != 2 or ab_tr.visible or it_tr.visible or mem_tr.visible or not hint.visible:
		_free_node(sc); return "KEY_M did not flip to page 2"
	if str((audit.get("summary_page_hint", {}) as Dictionary).get("text", "")) != "M:INFO":
		_free_node(sc); return "page 2 hint mismatch: '%s'" % str((audit.get("summary_page_hint", {}) as Dictionary).get("text", ""))
	for mi in range(4):
		var mtxt := str((audit.get("summary_move_%d" % mi, {}) as Dictionary).get("text", ""))
		if not m_trs[mi].visible or mtxt.is_empty() or mtxt == "-" or _has_ellipsis(mtxt):
			_free_node(sc); return "page 2 move %d invalid/ellipsis: '%s'" % [mi, mtxt]
	# Move ink matches light cream window_frame contrast (not invisible white-on-white):
	var mv0_img := m_trs[0].texture.get_image()
	var found_dark := false
	for py in range(mv0_img.get_height()):
		for px in range(mv0_img.get_width()):
			var c := mv0_img.get_pixel(px, py)
			if c.a >= 0.9 and c.r < 0.4 and c.g < 0.4 and c.b < 0.4: found_dark = true; break
		if found_dark: break
	if not found_dark: _free_node(sc); return "SummaryMove0 missing dark readable ink on cream panel"
	# Page holds across cursor moves (2-move -> 0-move -> empty -> box -> back):
	_push_key(KEY_DOWN)
	audit = sc.call("get_rendered_text_audit") as Dictionary
	if int((sc.call("get_ui_state") as Dictionary).get("summary_page", 0)) != 2 or str(audit["summary_move_2"]["text"]) != "-" or str(audit["summary_move_3"]["text"]) != "-":
		_free_node(sc); return "page 2 did not hold or empty move '-' missing"
	_push_key(KEY_DOWN)
	audit = sc.call("get_rendered_text_audit") as Dictionary
	for mi in range(4):
		if str(audit["summary_move_%d" % mi]["text"]) != "-": _free_node(sc); return "0-move slot %d != '-'" % mi
	_push_key(KEY_DOWN) # empty slot 3
	if hint.visible or m_trs[0].visible: _free_node(sc); return "empty slot left page 2 nodes visible"
	_push_key(KEY_UP); _push_key(KEY_UP); _push_key(KEY_UP) # back to slot 0
	if int((sc.call("get_ui_state") as Dictionary).get("summary_page", 0)) != 2 or not m_trs[0].visible:
		_free_node(sc); return "page 2 lost after visiting empty slot"
	# StatusBanner hides active page 2 rows & hint cleanly:
	sc.call("_show_message", "Status check.")
	if hint.visible or m_trs[0].visible or ab_tr.visible or mem_tr.visible:
		_free_node(sc); return "StatusBanner did not hide page 2 rows and hint"
	# Mouse click on SummaryPanel flips page 2 -> 1 (and clears banner without taking focus):
	_push_left_click(Vector2(480.0, 520.0))
	if int((sc.call("get_ui_state") as Dictionary).get("summary_page", 0)) != 1 or not mem_tr.visible or m_trs[0].visible:
		_free_node(sc); return "click on SummaryPanel did not flip page 2->1"
	_push_left_click(Vector2(480.0, 520.0))
	if int((sc.call("get_ui_state") as Dictionary).get("summary_page", 0)) != 2 or not m_trs[0].visible:
		_free_node(sc); return "click on SummaryPanel did not flip page 1->2"
	# FilterPopup Name typing 'm' must type into filter instead of flipping summary page:
	_push_key(KEY_F); _push_key(KEY_M, 109)
	var fst: Dictionary = sc.call("get_ui_state") as Dictionary
	if str(fst["mode"]) != "filter" or str(fst["filter_name"]) != "m" or int(fst["summary_page"]) != 2:
		_free_node(sc); return "FilterPopup 'm' leaked into summary page flip: %s" % str(fst)
	_push_key(KEY_ESCAPE)
	# Reopening resets to page 1:
	sc.call("open_for_db", DB, true, test_cache, not has_rom_font, false)
	if int((sc.call("get_ui_state") as Dictionary).get("summary_page", 0)) != 1 or not mem_tr.visible or m_trs[0].visible:
		_free_node(sc); return "reopening screen did not reset to page 1"
	# Sweep ALL 778 moves in battle_move_meta_gen8.json & ALL DC area names (stand-in + ROM when present):
	var mm_raw := FileAccess.get_file_as_string("res://config/battle_move_meta_gen8.json")
	var mm_parsed: Variant = JSON.parse_string(mm_raw)
	if not (mm_parsed is Dictionary) or not ((mm_parsed as Dictionary).get("moves") is Dictionary):
		_free_node(sc); return "failed to parse battle_move_meta_gen8.json"
	var moves_dict: Dictionary = (mm_parsed as Dictionary)["moves"]
	if moves_dict.size() != 778: _free_node(sc); return "expected 778 moves, got %d" % moves_dict.size()
	var area_names: Array[String] = []
	for a_v in NeighbourhoodsRef.areas_of("city:washington-dc"):
		var nm := str((a_v as Dictionary).get("name", "")).strip_edges()
		if not nm.is_empty() and not area_names.has(nm): area_names.append(nm)
	for r_v in NeighbourhoodsRef.routes_of("city:washington-dc"):
		var rnm := str((r_v as Dictionary).get("name", "")).strip_edges()
		if not rnm.is_empty() and not area_names.has(rnm): area_names.append(rnm)
	if area_names.size() < 19: _free_node(sc); return "expected >=19 DC area names, got %d" % area_names.size()
	var modes: Array = [[test_cache, true, "standin"]]
	if has_rom_font: modes.append([AssetDBRef.DEFAULT_CACHE_DIR, false, "rom"])
	for md in modes:
		var cdir := str(md[0]); var nr := bool(md[1]); var mtag := str(md[2])
		sc.set("_cache_dir", cdir); sc.set("_no_rom", nr)
		for htxt in ["M:MOVES", "M:INFO"]:
			var hw := EmeraldFontRef.measure_text(htxt, "small", cdir, nr)
			var hf := str(sc.call("_fit_text", htxt, 37, "small"))
			if hw > 37 or hf != htxt or _has_ellipsis(hf):
				_free_node(sc); return "%s hint '%s' overflow (%d > 37)" % [mtag, htxt, hw]
		var max_mw := 0
		for mid_k in moves_dict.keys():
			var mn := str(sc.call("_sanitize_text", TextTokensRef.resolve("{move:%d}" % int(mid_k), cdir)))
			var mw := EmeraldFontRef.measure_text(mn, "small", cdir, nr)
			var mf := str(sc.call("_fit_text", mn, 90, "small"))
			if mw > 90 or mf != mn or _has_ellipsis(mf):
				_free_node(sc); return "%s move #%s '%s' overflows 90px (%d)" % [mtag, str(mid_k), mn, mw]
			if mw > max_mw: max_mw = mw
		# Synthetic 16-char upper bound probe for CI without text/en/moves.json:
		if EmeraldFontRef.measure_text("Abcdefghijklmnop", "small", cdir, nr) > 90:
			_free_node(sc); return "%s 16-char move probe exceeded 90px" % mtag
		var max_aw := 0
		for anm in area_names:
			var full_m := "Day 999, %s" % anm
			var aw := EmeraldFontRef.measure_text(full_m, "small", cdir, nr)
			var af := str(sc.call("_fit_text", full_m, 184, "small"))
			if aw > 184 or af != full_m or _has_ellipsis(af):
				_free_node(sc); return "%s DC memoir '%s' overflows 184px (%d)" % [mtag, full_m, aw]
			if aw > max_aw: max_aw = aw
		print("[PC BOX F144 SUMMARY] %s moves=778/778 max_move_w=%d<=90 areas=%d max_memoir_w=%d<=184 hint_moves_w=%d<=37 hint_info_w=%d<=37" % [
			mtag, max_mw, area_names.size(), max_aw, EmeraldFontRef.measure_text("M:MOVES", "small", cdir, nr), EmeraldFontRef.measure_text("M:INFO", "small", cdir, nr)])
	var ferr := _check_f137(sc); var aerr := _check_text_audit(sc); _free_node(sc)
	_build_synth_cache() # restore clean synthetic move map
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
		["party_strip_all_species_levels_f144", Callable(self, "_case_party_strip_all_species_levels_f144")],
		["summary_two_pages_moves_and_memoir_f144", Callable(self, "_case_summary_two_pages_moves_and_memoir_f144")],
	]:
		var err := str((row[1] as Callable).call())
		if err != "": push_error("pc_box_ui_test [%s]: %s" % [str(row[0]), err]); ok = false
	_cleanup(); return ok
