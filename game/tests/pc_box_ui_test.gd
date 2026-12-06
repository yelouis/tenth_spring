extends Node

## Item 142 (M203, Phase 6 Slice P6-6): PC Box Screen & Remote "Send to PC" F137 UI tests.

const AssetDBRef := preload("res://rom/asset_db.gd")
const DataPackRef := preload("res://rom/data_pack.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const PcBoxScreenRef := preload("res://scenes/pc_box_screen.gd")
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
	_write_json(root.path_join("text/en/species.json"), {"92": "SpecterNine", "328": "DuneQuest", "355": "WispFaded", "607": "WaxCandle", "856": "LongSyntheticSpecies"})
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
	if aids.is_empty() or str(aids[0]) != "deposit" or aids.has("move"): _free_node(sc); return "remote actions wrong: %s" % str(aids)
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

func run_test() -> bool:
	_build_synth_cache(); var ok := true
	for row in [
		["layout_icons_tokens_and_nature", Callable(self, "_case_layout_icons_tokens_and_nature")],
		["box_switch_and_atomic_moves_reload", Callable(self, "_case_box_switch_and_atomic_moves_reload")],
		["filter_across_18_boxes_f137", Callable(self, "_case_filter_across_18_boxes_f137")],
		["double_confirm_release", Callable(self, "_case_double_confirm_release")],
		["remote_send_to_pc_and_stranded_rule", Callable(self, "_case_remote_send_to_pc_and_stranded_rule")],
		["home_hub_and_overlay_hooks", Callable(self, "_case_home_hub_and_overlay_hooks")],
	]:
		var err := str((row[1] as Callable).call())
		if err != "": push_error("pc_box_ui_test [%s]: %s" % [str(row[0]), err]); ok = false
	_cleanup(); return ok
