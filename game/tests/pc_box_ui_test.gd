extends Node

## The PC Box: where things stand, every key and every click, the search, letting one go, sending from outside,
## and that every name the game has fits in the games' letters (Item 155, F137, F153; the look is Decision 185's).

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
	AssetDBRef.clear_memory_cache()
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
	AssetDBRef.clear_memory_cache()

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
	AssetDBRef.clear_memory_cache()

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

func _said(sc: Control, source: String) -> String:
	for e in (sc.call("get_text_audit") as Array):
		if str((e as Dictionary)["source"]) == source: return str((e as Dictionary)["text"])
	return ""

func _spots(sc: Control, what: String) -> Array:
	return (sc.call("get_layout_rects") as Dictionary)[what] as Array

func _mode_of(sc: Control) -> String:
	return str((sc.call("get_ui_state") as Dictionary)["mode"])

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
	var over: Array = sc.call("get_overflow_entries") as Array
	if not over.is_empty(): return "words don't fit: %s" % str(over[0])
	for e in (sc.call("get_text_audit") as Array):
		var txt := str((e as Dictionary)["text"])
		for bad in ["{species:", "{move:", "{ability:", "{item:", "*", "|", "_"]:
			if txt.contains(bad): return "'%s' in %s: '%s'" % [bad, str((e as Dictionary)["source"]), txt]
	return ""

func _case_layout_icons_tokens_and_nature() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster()
	# A full team and the box's corners, so a menu can open at every edge.
	for pk in [["p3", 328], ["p4", 607], ["p5", 856]]:
		DB.add_to_party_or_box(_make_mon(str(pk[0]), int(pk[1]), 10, 25))
	for bk in [["b0_4", 92, 0, 4], ["b0_5", 92, 0, 5], ["b0_29", 92, 0, 29]]:
		var bm := _make_mon(str(bk[0]), int(bk[1]), 10, 25); bm.location = "pc_box"; bm.box_index = int(bk[2]); bm.box_slot = int(bk[3]); DB.save_pokemon_instance(bm)
	var sv := SubViewport.new(); sv.size = Vector2i(960, 640); add_child(sv)
	var sc := (load("res://scenes/pc_box_screen.tscn") as PackedScene).instantiate() as Control
	sv.add_child(sc); sc.call("open_for_db", DB, true, SYNTH_CACHE, false, false)
	var screen := Rect2(0, 0, 960, 640)
	if Rect2(sc.position, sc.size) != screen: sv.free(); return "the page doesn't fill the screen"
	# Everything that can be chosen stands on the screen, and nothing stands on anything else.
	var lr: Dictionary = sc.call("get_layout_rects") as Dictionary
	var spots: Array = [lr["prev_box_btn"], lr["next_box_btn"], lr["filter_btn"]] + (lr["party_slots"] as Array) + (lr["box_slots"] as Array)
	if spots.size() != 3 + 6 + 30: sv.free(); return "expected 39 things to choose, got %d" % spots.size()
	for i in range(spots.size()):
		if not screen.encloses(spots[i]): sv.free(); return "%s leaves the screen" % str(spots[i])
		for j in range(i):
			if (spots[i] as Rect2).intersects(spots[j]): sv.free(); return "%s lies over %s" % [str(spots[i]), str(spots[j])]
	# The menu opens on the screen beside the place it belongs to, at home and away.
	for mv in [[true, "box", 0], [true, "box", 4], [true, "box", 5], [true, "box", 29], [true, "party", 0], [true, "party", 5], [false, "box", 29], [false, "party", 0]]:
		sc.call("open_for_db", DB, bool(mv[0]), SYNTH_CACHE, false, false)
		sc.set("_zone", str(mv[1])); sc.set("_party_idx" if str(mv[1]) == "party" else "_box_slot", int(mv[2])); sc.call("_open_action_menu")
		var from: Rect2 = _spots(sc, "party_slots" if str(mv[1]) == "party" else "box_slots")[int(mv[2])]
		var rows := _spots(sc, "rows")
		if rows.size() != ((sc.call("get_ui_state") as Dictionary)["action_ids"] as Array).size(): sv.free(); return "the menu at %s shows %d lines" % [str(mv), rows.size()]
		for row in rows:
			if not screen.encloses(row) or from.intersects(row): sv.free(); return "the menu at %s stands wrong: %s" % [str(mv), str(row)]
	sc.call("open_for_db", DB, true, SYNTH_CACHE, false, false)
	# The marks: an item held, one that fainted, one that is ill.
	if _said(sc, "party_status_0") != "" or _said(sc, "party_status_1") != "FNT" or _said(sc, "party_status_2") != "PAR": sv.free(); return "the team's marks are wrong"
	# A picture larger than its corner is made to fit it (#355 is 110 dots wide here).
	sc.set("_zone", "box"); sc.set("_box_slot", 1); sc.call("_refresh_all")
	var large := sc.call("_picture_of", sc.call("_get_focused_mon"), true) as Texture2D
	if large == null or large.get_width() <= 70: sv.free(); return "expected a picture larger than its corner"
	for ch in (sc.get("_facts_layer") as Node).get_children():
		if ch is TextureRect and (ch as TextureRect).texture == large and (ch as Control).size.x > 70.0: sv.free(); return "the large picture runs out of its corner"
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
	# The mouse: the next box, the box before, the search, the first of the team, the first of the box.
	var b_before := int((sc.call("get_ui_state") as Dictionary)["box_idx"])
	_push_left_click((sc.call("get_layout_rects")["next_box_btn"] as Rect2).get_center())
	if int((sc.call("get_ui_state") as Dictionary)["box_idx"]) != posmod(b_before + 1, 18): _free_node(sc); return "next box click failed"
	_push_left_click((sc.call("get_layout_rects")["prev_box_btn"] as Rect2).get_center())
	if int((sc.call("get_ui_state") as Dictionary)["box_idx"]) != b_before: _free_node(sc); return "box before click failed"
	_push_left_click((sc.call("get_layout_rects")["filter_btn"] as Rect2).get_center())
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "filter": _free_node(sc); return "filter click failed"
	_push_key(KEY_ESCAPE)
	_push_left_click((_spots(sc, "party_slots")[0] as Rect2).get_center())
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "action" or str((sc.call("get_ui_state") as Dictionary)["zone"]) != "party": _free_node(sc); return "first of the team click failed"
	_push_key(KEY_ESCAPE)
	_push_left_click((_spots(sc, "box_slots")[0] as Rect2).get_center())
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "action" or str((sc.call("get_ui_state") as Dictionary)["zone"]) != "box": _free_node(sc); return "first of the box click failed"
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
	# (the pictures of the ones that don't match are drawn faint)
	if (sc.get("_box_layer").get_node("Mon4") as Control).modulate.a < 0.99: _free_node(sc); return "the match is drawn faint"
	sc.call("set_filter", "waz", "all"); sc.set("_box_idx", 0); sc.call("_refresh_all")
	if (sc.get("_box_layer").get_node("Mon0") as Control).modulate.a > 0.5: _free_node(sc); return "one that doesn't match isn't drawn faint"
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
	_push_left_click((_spots(sc, "rows")[1] as Rect2).get_center()) # a real click on NO stops step 2
	if DB.load_pokemon_instance("p2") == null or str((sc.call("get_ui_state") as Dictionary)["mode"]) != "browse": _free_node(sc); return "step 2 NO click failed"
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

## The games' letters are never stretched: each picture of words is as large as it was drawn, on whole dots of a page shown twice as large.
func _letters_are_whole(sc: Control, tag: String) -> String:
	if (sc.get("_page") as Control).scale != Vector2(2, 2): return "[%s] the page isn't shown twice as large" % tag
	var seen := 0
	for layer in ["_head_layer", "_team_layer", "_box_layer", "_facts_layer", "_over_layer"]:
		for ch in (sc.get(layer) as Node).get_children():
			if not ch.has_meta("text"): continue
			var c := ch as TextureRect; seen += 1
			if c.size != c.texture.get_size() or c.position != c.position.floor(): return "[%s] '%s' is stretched or stands between dots" % [tag, str(c.get_meta("text"))]
	return "" if seen > 20 else "[%s] only %d words on the page" % [tag, seen]

func _case_letters_are_whole() -> String:
	_build_synth_dual_height_font_cache()
	var caches: Array[String] = [SYNTH_FONT_CACHE]
	if EmeraldFontRef.has_rom_font(AssetDBRef.DEFAULT_CACHE_DIR, false): caches.append(AssetDBRef.DEFAULT_CACHE_DIR)
	for cdir in caches:
		var err := _open_fresh_db()
		if err != "": return err
		_seed_roster(); AssetDBRef.clear_memory_cache()
		var sc := (load("res://scenes/pc_box_screen.tscn") as PackedScene).instantiate() as Control
		add_child(sc); sc.call("open_for_db", DB, true, cdir, false, false)
		for act in ["", "_open_action_menu", "open_filter_popup"]:
			if act != "": sc.call(act)
			err = _letters_are_whole(sc, cdir.get_file() + act)
			if err == "": err = _check_text_audit(sc)
			if err != "": _free_node(sc); return err
			if _mode_of(sc) == "action": sc.call("_close_action_menu")
		_free_node(sc)
	return ""

## Every name the game has, put where the page puts it. In the games' letters none may be cut short; the tests' stand-in letters
## are wider, so there a long one may end in dots, but nothing may run out of its box.
func _audit_exhaustive_fit(cdir: String, no_rom: bool, has_real: bool, tag: String) -> String:
	var err := _open_fresh_db()
	if err != "": return err
	var sc := (load("res://scenes/pc_box_screen.tscn") as PackedScene).instantiate() as Control
	add_child(sc); sc.call("open_for_db", DB, true, cdir, no_rom, false)
	var whole := EmeraldFontRef.has_rom_font(cdir, no_rom) and has_real
	var moves: Array = ((AssetDBRef.move_meta_doc() as Dictionary).get("moves", {}) as Dictionary).keys()
	if moves.size() != 778: _free_node(sc); return "[%s] expected 778 moves, got %d" % [tag, moves.size()]
	var abilities: Array = ((AssetDBRef.ability_meta_doc() as Dictionary).get("abilities", {}) as Dictionary).keys()
	var items: Array = ((AssetDBRef.item_meta_doc() as Dictionary).get("items", {}) as Dictionary).keys()
	var layer := sc.get("_facts_layer") as Control
	var jobs: Array = []
	for d in range(1, 906): jobs.append(["{species:%d}♂" % d, PcBoxScreenRef.FACT_W - 34]); jobs.append(["{species:%d}♀" % d, 83])
	for a in abilities: jobs.append(["{ability:%d}" % int(a), PcBoxScreenRef.KEEP_W - PcBoxScreenRef.KEEP_LABEL])
	for i in items: jobs.append(["{item:%d}" % int(i), PcBoxScreenRef.KEEP_W - PcBoxScreenRef.KEEP_LABEL])
	for m in moves: jobs.append(["{move:%d}" % int(m), PcBoxScreenRef.MOVES_W - PcBoxScreenRef.PP_W])
	for n in range(25): jobs.append([PcBoxScreenRef.format_nature_label(n, (n + 1) % 25, cdir), PcBoxScreenRef.FACT_W - PcBoxScreenRef.FACT_LABEL])
	for c in NeighbourhoodsRef.city_ids():
		for a in NeighbourhoodsRef.areas_of(c) + NeighbourhoodsRef.routes_of(c):
			var place := str((a as Dictionary).get("name", ""))
			if (sc.call("lines_of", place, PcBoxScreenRef.KEEP_W, "small") as Array).size() > 2: _free_node(sc); return "[%s] the place '%s' doesn't fit on two lines" % [tag, place]
	var w := "WWWWWWWWWW"
	for s in ["No Pokémon match this filter.", "Holding %s - pick target slot." % w, "Reorder %s - pick party slot." % w, "Sent %s to Box 18!" % w, "Withdrew %s to party!" % w,
		"Goodbye, %s!" % w, "Pick a party slot to reorder.", "Moved %s to Box 18!" % w, "Swapped in Box 18!", "Pick a slot to place %s. (X: cancel)" % w, "REMOTE PC: Deposit party members (X: close)"]: jobs.append([s, 440])
	for r_v in [["stranded_not_at_home", "withdraw"], ["pc_sealed", "move"], ["cannot_leave_zero_able", "deposit"], ["cannot_leave_zero_able", "release"], ["cannot_leave_zero_able", "swap"], ["party_full", "withdraw"], ["pc_boxes_full", "deposit"], ["box_full", "move"], ["box_slot_empty", "move"], ["box_slot_occupied", "move"], ["database_not_open", "move"], ["unknown", "move"]]:
		jobs.append([PcBoxScreenRef.reason_to_message(str(r_v[0]), str(r_v[1])), 440])
	for j in jobs:
		(sc.get("_text_audit") as Array).clear(); sc.call("clear_layer", layer)
		sc.call("_put", layer, "try", Rect2(0, 0, int(j[1]), 16), str(j[0]))
		var e: Dictionary = (sc.get("_text_audit") as Array)[0]
		if bool(e["overflow_w"]) or bool(e["overflow_h"]): _free_node(sc); return "[%s] '%s' runs out of %d" % [tag, str(e["text"]), int(j[1])]
		if whole and str(e["text"]) != str(sc.call("_sanitize_text", TextTokensRef.resolve(str(j[0]), cdir))): _free_node(sc); return "[%s] '%s' is cut short at %d" % [tag, str(e["text"]), int(j[1])]
	for ty in PcBoxScreenRef.TYPE_ORDER:
		if EmeraldFontRef.measure_text(str(ty).to_upper(), "small", cdir, no_rom) > 48: _free_node(sc); return "[%s] type %s runs out of its plate" % [tag, str(ty)]
	if EmeraldFontRef.measure_text("PP 64/64", "small", cdir, no_rom) > PcBoxScreenRef.PP_W: _free_node(sc); return "[%s] PP 64/64 doesn't fit" % tag
	_free_node(sc)
	print("[PC BOX FIT] %s: %d names and lines%s" % [tag, jobs.size(), ", none cut short" if whole else ""])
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

func _orange_edges(layer: Node) -> int:
	return layer.get_children().filter(func(c: Node) -> bool: return c is ColorRect and (c as ColorRect).color == PcBoxScreenRef.PICK).size()

func _case_how_the_states_look() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster(); var sc := _spawn(true, false); var box := sc.get("_box_layer") as Node
	if _orange_edges(box) != 0: return _fail_sc(sc, "a cell is marked while the arrow is in the team")
	sc.set("_zone", "box"); sc.set("_box_slot", 0); sc.call("_refresh_all")
	if _orange_edges(box) != 1: return _fail_sc(sc, "the chosen cell has no orange edge")
	# Picked up: it stays faint in its own place and is drawn once more where the arrow is.
	sc.call("_open_action_menu"); _push_key(KEY_ENTER)
	if _mode_of(sc) != "holding" or (box.get_node("Mon0") as Control).modulate.a > 0.5: return _fail_sc(sc, "the one picked up isn't faint in its own place")
	_push_key(KEY_ESCAPE)
	# Away from home the box is faint and says why.
	if _said(sc, "lock_badge") != "": return _fail_sc(sc, "HOME ONLY shown at home")
	sc.call("open_for_db", DB, false, SYNTH_CACHE, false, false)
	if _said(sc, "lock_badge") != "HOME ONLY" or not _said(sc, "party_header").begins_with("REMOTE") or (box.get_node("Mon0") as Control).modulate.a > 0.5: return _fail_sc(sc, "away from home the box doesn't look locked")
	# How full a health bar is, and its colour.
	for v in [[100, 100, 50, "HP_GREEN"], [40, 100, 20, "HP_YELLOW"], [15, 100, 8, "HP_RED"], [1, 999, 1, "HP_RED"], [0, 100, 0, ""]]:
		var layer := Control.new(); sc.call("bar", layer, Vector2.ZERO, 52, int(v[0]), int(v[1]))
		var got := layer.get_child_count() - 2; var full := layer.get_child(2) as ColorRect if got > 0 else null
		var ok: bool = (full == null) if int(v[2]) == 0 else (full != null and int(full.size.x) == int(v[2]) and full.color == sc.get(str(v[3])))
		layer.free()
		if not ok: return _fail_sc(sc, "health bar %d/%d is wrong" % [int(v[0]), int(v[1])])
	_free_node(sc); return ""

func _case_one_page() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster(); var sc := _spawn(true, false)
	for src in ["summary_name", "summary_level", "summary_type_0", "summary_hp", "summary_nature", "summary_stamina", "summary_ability", "summary_item", "summary_met", "summary_move_0", "summary_move_3", "summary_move_pp_3", "summary_key_line"]:
		if _said(sc, src) == "": return _fail_sc(sc, "'%s' isn't on the page" % src)
	# M, and a click on the facts, do nothing and make no sound.
	var cues := [0]; sc.connect("anim_cue", func(_k: String, _p: Dictionary): cues[0] += 1)
	var before := str(sc.call("get_text_audit")) + str(sc.call("get_ui_state"))
	_push_key(KEY_M); _push_left_click(Vector2(480.0, 520.0))
	if str(sc.call("get_text_audit")) + str(sc.call("get_ui_state")) != before or cues[0] != 0: return _fail_sc(sc, "M or a click on the facts did something")
	# What has just happened stands where the keys were; the facts stay.
	sc.call("_show_message", "Status check.")
	if _said(sc, "status_banner") != "Status check." or _said(sc, "summary_key_line") != "" or _said(sc, "summary_ability") == "": return _fail_sc(sc, "a message must take only the keys' line")
	_push_key(KEY_F); _push_key(KEY_M, 109)
	if str((sc.call("get_ui_state") as Dictionary)["filter_name"]) != "m": return _fail_sc(sc, "typing 'm' in the search failed")
	_push_key(KEY_ESCAPE); sc.call("set_filter", "", "ghost")
	if not _said(sc, "filter_btn").begins_with("F:") or not _said(sc, "summary_key_line").contains("Tab"): return _fail_sc(sc, "a search in use must show in the button and the keys' line")
	sc.call("clear_filter"); sc.set("_zone", "party"); sc.set("_party_idx", 4); sc.call("_refresh_all")
	if not _said(sc, "summary_empty").begins_with("Empty slot") or _said(sc, "summary_key_line") == "": return _fail_sc(sc, "empty place: '%s'" % _said(sc, "summary_empty"))
	sc.set("_party_idx", 0); sc.call("_open_action_menu"); _push_key(KEY_ENTER); _push_key(KEY_DOWN)
	if _said(sc, "summary_key_line") != "Enter  place" or _said(sc, "summary_key_line:out") != "X  cancel": return _fail_sc(sc, "the keys' line while holding: '%s'" % _said(sc, "summary_key_line"))
	var ferr := _check_f137(sc); _free_node(sc); return ferr

## The search with the mouse alone: a click on a side of the type's line turns it, and the words under it can be clicked.
func _case_search_with_the_mouse() -> String:
	var err := _open_fresh_db()
	if err != "": return err
	_seed_roster(); var sc := _spawn(true, false)
	_push_left_click((sc.call("get_layout_rects")["filter_btn"] as Rect2).get_center())
	var line: Rect2 = _spots(sc, "filter_rows")[1]
	_push_left_click(line.position + line.size * Vector2(0.9, 0.5))
	if str((sc.call("get_ui_state") as Dictionary)["filter_type"]) != "normal": return _fail_sc(sc, "a click on the right of the type's line didn't turn it")
	_push_left_click(line.position + line.size * Vector2(0.1, 0.5))
	if str((sc.call("get_ui_state") as Dictionary)["filter_type"]) != "all": return _fail_sc(sc, "a click on its left didn't turn it back")
	sc.call("set_filter", "", "ghost"); _push_left_click((_spots(sc, "filter_action_btns")[0] as Rect2).get_center())
	if _mode_of(sc) != "browse" or int((sc.call("get_ui_state") as Dictionary)["filter_match_count"]) != 4: return _fail_sc(sc, "JUMP didn't go to a match")
	_push_left_click((sc.call("get_layout_rects")["filter_btn"] as Rect2).get_center()); _push_left_click((_spots(sc, "filter_action_btns")[1] as Rect2).get_center())
	if bool((sc.call("get_ui_state") as Dictionary)["filter_active"]): return _fail_sc(sc, "CLEAR didn't clear")
	_free_node(sc); return ""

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
	var sc := _spawn(true, false)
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
	if str(st["mode"]) != "filter" or cues != ["menu_select"]:
		return _fail_sc(sc, "browse FILTER click failed: st=%s cues=%s" % [str(st), str(cues)])
	cues.clear(); _push_left_click(done_c)
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "browse" or cues != ["menu_cancel"]:
		return _fail_sc(sc, "filter DONE button click failed")
	cues.clear(); _push_left_click(b4_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "action" or str(st["zone"]) != "box" or int(st["box_slot"]) != 4 or cues != ["menu_select"]:
		return _fail_sc(sc, "browse box slot 5 click failed: st=%s cues=%s" % [str(st), str(cues)])
	_push_key(KEY_ESCAPE)
	cues.clear(); _push_left_click(p0_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "action" or str(st["zone"]) != "party" or int(st["party_idx"]) != 0 or cues != ["menu_select"]:
		return _fail_sc(sc, "browse party slot 1 click failed: st=%s cues=%s" % [str(st), str(cues)])

	# 2. Action mode — F153 falsifying case: menu open on party slot 1, click box slot 5:
	cues.clear(); _push_left_click(b4_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "browse" or cues != ["menu_cancel"] \
		or str(st["zone"]) != "box" or int(st["box_slot"]) != 4 or str(st["focused_uid"]) != "b0_4":
		return _fail_sc(sc, "F153 falsifier failed: mode=%s cues=%s zone=%s slot=%d uid=%s" % [
			str(st["mode"]), str(cues), str(st["zone"]), int(st["box_slot"]), str(st["focused_uid"])])
	# Enter now opens menu for box slot 5, and RELEASE names box slot 5's Pokemon (WispFaded):
	_push_key(KEY_ENTER)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "action" or str(st["focused_uid"]) != "b0_4":
		return _fail_sc(sc, "Enter after box slot 5 click did not open box slot 5 menu: st=%s" % str(st))
	_push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "release_1" or str(st["confirm_prompt"]) != "Release WispFaded?":
		return _fail_sc(sc, "RELEASE after box slot 5 click wrong prompt: '%s' mode=%s" % [str(st["confirm_prompt"]), str(st["mode"])])
	_push_key(KEY_ESCAPE)

	# 3. Action mode: party slot click, < click, > click, FILTER click, and menu own button click:
	_push_key(KEY_ENTER) # menu open on box slot 5
	cues.clear(); _push_left_click(p1_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "browse" or cues != ["menu_cancel"] \
		or str(st["zone"]) != "party" or int(st["party_idx"]) != 1 or str(st["focused_uid"]) != "p1":
		return _fail_sc(sc, "action mode party slot click failed: st=%s cues=%s" % [str(st), str(cues)])
	_push_left_click(p0_c) # menu open on party slot 1
	cues.clear(); _push_left_click(p0_c) # clicking same slot also closes menu, no menu reopens
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "browse" or str(st["zone"]) != "party" or int(st["party_idx"]) != 0 or cues != ["menu_cancel"]:
		return _fail_sc(sc, "action mode same-slot click failed: mode=%s cues=%s" % [str(st["mode"]), str(cues)])
	_push_left_click(p0_c) # menu open on party slot 1
	cues.clear(); _push_left_click(prev_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "browse" or int(st["box_idx"]) != 0 or cues != ["menu_cancel"]:
		return _fail_sc(sc, "action mode < click failed: mode=%s box=%d cues=%s" % [str(st["mode"]), int(st["box_idx"]), str(cues)])
	_push_left_click(p0_c)
	cues.clear(); _push_left_click(next_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "browse" or int(st["box_idx"]) != 0 or cues != ["menu_cancel"]:
		return _fail_sc(sc, "action mode > click failed: mode=%s box=%d cues=%s" % [str(st["mode"]), int(st["box_idx"]), str(cues)])
	_push_left_click(p0_c)
	cues.clear(); _push_left_click(filt_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "browse" or cues != ["menu_cancel"]:
		return _fail_sc(sc, "action mode FILTER click failed: mode=%s cues=%s" % [str(st["mode"]), str(cues)])
	# Click one of the action menu's own buttons (MOVE/SWAP):
	_push_left_click(p0_c)
	var move_btn_c := (_spots(sc, "rows")[0] as Rect2).get_center()
	cues.clear(); _push_left_click(move_btn_c)
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "holding" or str((st["held"] as Dictionary).get("uid", "")) != "p0" \
		or bool((st["held"] as Dictionary).get("reorder_only", true)) or cues != ["menu_select"]:
		return _fail_sc(sc, "action menu ActBtn_move click failed: st=%s cues=%s" % [str(st), str(cues)])

	# 4. Holding (move) mode: FILTER does nothing; < and > switch box; slot click places Pokemon:
	var hold_snap := _click_guard_snapshot(sc)
	cues.clear(); _push_left_click(filt_c)
	if _click_guard_snapshot(sc) != hold_snap or not cues.is_empty():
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
	_push_left_click((_spots(sc, "rows")[0] as Rect2).get_center())
	cues.clear(); _push_left_click(p2_c)
	if str((sc.call("get_ui_state") as Dictionary)["mode"]) != "browse" or cues != ["use_item"] or DB.get_party_uids() != ["p1", "p2", "p0"]:
		return _fail_sc(sc, "holding(move) party slot place failed: party=%s cues=%s" % [str(DB.get_party_uids()), str(cues)])

	# 5. Holding (reorder_only) mode: box slot, <, >, FILTER do nothing; party slot reorders:
	_push_left_click(p0_c)
	_push_left_click((_spots(sc, "rows")[2] as Rect2).get_center())
	st = sc.call("get_ui_state") as Dictionary
	if str(st["mode"]) != "holding" or not bool((st["held"] as Dictionary).get("reorder_only", false)):
		return _fail_sc(sc, "failed to enter holding(reorder_only)")
	var ro_snap := _click_guard_snapshot(sc)
	for ro_pt in [["box_slot", b4_c], ["prev_box", prev_c], ["next_box", next_c], ["filter", filt_c]]:
		cues.clear(); _push_left_click(ro_pt[1] as Vector2)
		if _click_guard_snapshot(sc) != ro_snap or not cues.is_empty():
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
		if _click_guard_snapshot(sc) != f_snap or not cues.is_empty():
			return _fail_sc(sc, "MODE_FILTER %s click leaked: cues=%s got=%s exp=%s" % [str(pt[0]), str(cues), str(_click_guard_snapshot(sc)), str(f_snap)])
	_push_left_click(done_c) # close filter via DONE button

	_push_left_click(b4_c); _push_key(KEY_DOWN); _push_key(KEY_DOWN); _push_key(KEY_ENTER) # MODE_RELEASE_1 on b0_4
	var r1_snap := _click_guard_snapshot(sc)
	if str(r1_snap["mode"]) != "release_1": return _fail_sc(sc, "failed to enter MODE_RELEASE_1")
	for pt in [["party_slot", p1_c], ["box_slot", b0_c], ["prev_box", prev_c], ["next_box", next_c], ["filter", filt_c]]:
		cues.clear(); _push_left_click(pt[1] as Vector2)
		if _click_guard_snapshot(sc) != r1_snap or not cues.is_empty():
			return _fail_sc(sc, "MODE_RELEASE_1 %s click leaked: cues=%s got=%s exp=%s" % [str(pt[0]), str(cues), str(_click_guard_snapshot(sc)), str(r1_snap)])
	cues.clear(); _push_left_click((_spots(sc, "rows")[0] as Rect2).get_center()) # advance via YES button -> MODE_RELEASE_2
	var r2_snap := _click_guard_snapshot(sc)
	if str(r2_snap["mode"]) != "release_2" or cues != ["menu_select"]:
		return _fail_sc(sc, "release_1 YES button click failed")
	for pt in [["party_slot", p1_c], ["box_slot", b0_c], ["prev_box", prev_c], ["next_box", next_c], ["filter", filt_c]]:
		cues.clear(); _push_left_click(pt[1] as Vector2)
		if _click_guard_snapshot(sc) != r2_snap or not cues.is_empty():
			return _fail_sc(sc, "MODE_RELEASE_2 %s click leaked: cues=%s got=%s exp=%s" % [str(pt[0]), str(cues), str(_click_guard_snapshot(sc)), str(r2_snap)])
	cues.clear(); _push_left_click((_spots(sc, "rows")[1] as Rect2).get_center()) # abort via NO button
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
		["letters_are_whole", Callable(self, "_case_letters_are_whole")],
		["exhaustive_text_fit", Callable(self, "_case_exhaustive_text_fit")],
		["how_the_states_look", Callable(self, "_case_how_the_states_look")],
		["one_page", Callable(self, "_case_one_page")],
		["search_with_the_mouse", Callable(self, "_case_search_with_the_mouse")],
		["clicks_match_keys_in_every_mode", Callable(self, "_case_clicks_match_keys_in_every_mode")],
	]:
		var err := str((row[1] as Callable).call())
		if err != "": push_error("pc_box_ui_test [%s]: %s" % [str(row[0]), err]); ok = false
	_cleanup(); return ok
