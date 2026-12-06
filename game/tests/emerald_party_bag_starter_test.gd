extends Node

## Item 127b (M188 Part B — Decision 101): Emerald Party Screen (6-slot exact coords + BW box icons),
## Emerald Bag Screen (Poké Balls & Medicine pockets + difficulty medicine cap line),
## Emerald-Style First-Partner Pick (240x160 x4 grass stage + Yes/No confirm BEFORE DB write),
## and Party/Bag BPEE ROM extraction checks.

const AssetDBRef := preload("res://rom/asset_db.gd")
const RomImporterRef := preload("res://rom/importer.gd")
const EmeraldBattleUiRef := preload("res://rom/emerald_battle_ui.gd")
const GbaRomRef := preload("res://rom/gba_rom.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const GrowthRef := preload("res://creatures/growth.gd")

const TEST_ROOT := "user://test/item127b_party_bag_starter_test"
const SYNTH_CACHE_DIR := TEST_ROOT + "/synth_cache"
const ROM_EXTRACT_CACHE := TEST_ROOT + "/rom_extract_cache"
const STARTER_DB_PATH := TEST_ROOT + "/starter.db"

var _sp_ovr: Dictionary = {}

func _cleanup() -> void:
	DB.close(); DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH); AssetDBRef.clear_memory_cache()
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
	return {"dex": int(c.get("dex", dex)), "types": c.get("types", ["ghost"]), "abilities": c.get("abilities", [35]), "base_stats": {"hp": int(c.get("hp", 90)), "atk": int(c.get("atk", 70)), "def": int(c.get("def", 80)), "spa": int(c.get("spa", 70)), "spd": int(c.get("spd", 80)), "spe": int(c.get("spe", 70))}, "catch_rate": 190, "weight_hg": 500, "base_exp": 62, "growth_rate_id": GrowthRef.GROWTH_MEDIUM_SLOW, "gender_rate": 4, "base_happiness": 70, "ev_yield": {"spa": 1}}

func _synth_mv(mid: int) -> Dictionary:
	if mid == 150: return {"id": 150, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}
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

func _prepare_synth_box_icons() -> void:
	var abs_box := ProjectSettings.globalize_path(SYNTH_CACHE_DIR).path_join("icons/pokemon_box")
	DirAccess.make_dir_recursive_absolute(abs_box)
	for dex in [94, 607, 592, 92]:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
		img.fill_rect(Rect2i(6, 6, 20, 20), Color8(120 + (dex % 80), 90, 180, 255)); img.save_png(abs_box.path_join("%d.png" % dex))
	AssetDBRef.clear_memory_cache()

func _check_f137_clean(root: Node) -> String:
	for bn in root.find_children("*", "Button", true, false):
		if (bn as Button).focus_mode != Control.FOCUS_NONE: return "F137 button '%s' != FOCUS_NONE" % bn.name
	if root.get_viewport() != null and root.get_viewport().gui_get_focus_owner() != null:
		return "F137 unexpected GUI focus owner"
	return ""

func _case_party_bag_rom_config_and_extraction() -> String:
	if int(RomImporterRef.IMPORTER_VERSION) < 8 or int(EmeraldBattleUiRef.EXPECTED_HUD_ASSETS) < 34: return "IMPORTER_VERSION < 8 or EXPECTED_HUD_ASSETS < 34"
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/emerald_battle_ui_map.json"))
	if not (cfg is Dictionary) or not (cfg as Dictionary).has("party_menu") or not (cfg as Dictionary).has("bag_menu"): return "emerald_battle_ui_map.json missing party_menu or bag_menu"
	var gba_env := OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	if gba_env.is_empty() or not FileAccess.file_exists(gba_env): print("SKIPPED Party/Bag ROM extraction — TENTH_SPRING_ROM_GBA not set"); return ""
	var opened := GbaRomRef.open_rom(gba_env, false, true)
	if not bool(opened.get("ok", false)): return "failed to open GBA ROM"
	var abs_out := ProjectSettings.globalize_path(ROM_EXTRACT_CACHE)
	DataPackImporterRef._remove_dir_recursive(abs_out); DirAccess.make_dir_recursive_absolute(abs_out)
	var res: Dictionary = EmeraldBattleUiRef.extract_battle_ui(opened["rom"], abs_out); opened["rom"].close()
	if not bool(res.get("ok", false)) or int(res.get("hud_assets", 0)) < 34: return "extract_battle_ui Party/Bag counts mismatch: %s" % str(res)
	var dims := {"party_bg.png": Vector2i(240, 160), "party_slot_lead_normal.png": Vector2i(80, 56), "party_slot_lead_selected.png": Vector2i(80, 56), "party_slot_lead_fainted.png": Vector2i(80, 56), "party_slot_lead_fainted_selected.png": Vector2i(80, 56), "party_slot_bench_normal.png": Vector2i(144, 24), "party_slot_bench_selected.png": Vector2i(144, 24), "party_slot_bench_fainted.png": Vector2i(144, 24), "party_slot_bench_fainted_selected.png": Vector2i(144, 24), "party_slot_bench_empty.png": Vector2i(144, 24), "party_cancel_normal.png": Vector2i(56, 16), "party_cancel_selected.png": Vector2i(56, 16), "bag_bg.png": Vector2i(240, 160), "bag_pouch_balls.png": Vector2i(64, 64), "bag_pouch_medicine.png": Vector2i(64, 64)}
	for fn in dims.keys():
		var p := abs_out.path_join("battle_ui/hud/" + str(fn)); var img := Image.new(); var ed: Vector2i = dims[fn]
		if not FileAccess.file_exists(p) or img.load_png_from_buffer(FileAccess.get_file_as_bytes(p)) != OK or img.get_width() != ed.x or img.get_height() != ed.y: return "bad extracted Party/Bag PNG '%s'" % str(fn)
	print("EMERALD_PARTY_BAG_ROM_OK hud=%d" % int(res["hud_assets"]))
	return ""

func _case_party_screen_exact_coords_box_icons_and_f137() -> String:
	_prepare_synth_box_icons()
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control; add_child(scene)
	var eng: RefCounted = (load("res://battle/battle_engine.gd") as GDScript).new(null, SYNTH_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	eng.call("start_wild_battle", [_make_mon("p127b_0", 94, 30, [33], {"gender": 1, "status": 5, "current_hp": 55}), _make_mon("p127b_1", 607, 15, [33], {"gender": 2, "status": 1, "current_hp": 25}), _make_mon("p127b_2", 592, 12, [33], {"gender": 1, "current_hp": 0})], _make_mon("w127b_0", 92, 10, [150]), {"difficulty": "standard", "field_effects_enabled": 0}, {"seed": 12721, "bag_items": {4: 5}, "read_only_preview": true})
	scene.call("start_with_engine", eng, null, true, false)
	for _i in range(4):
		if not bool((scene.call("get_submenus_state") as Dictionary).get("dialogue_open", false)): break
		_push_key(KEY_ENTER)
	_push_key(KEY_DOWN); _push_key(KEY_ENTER)
	var canvas := scene.get_node("EmeraldCanvas") as Control; var party_scr := canvas.get_node_or_null("PartyScreen") as Control
	if not bool((scene.call("get_submenus_state") as Dictionary).get("party_visible", false)) or party_scr == null or not _rect_exact(_canvas_rect(party_scr, canvas), Rect2(0, 0, 240, 160)):
		scene.free(); return "EmeraldCanvas/PartyScreen missing or != Rect2(0, 0, 240, 160)"
	var exp_slots: Array[Rect2] = [Rect2(8, 24, 80, 56), Rect2(96, 8, 144, 24), Rect2(96, 32, 144, 24), Rect2(96, 56, 144, 24), Rect2(96, 80, 144, 24), Rect2(96, 104, 144, 24)]
	for i in range(6):
		var sl := party_scr.get_node_or_null("PartySlot%d" % i) as Control
		if sl == null or not _rect_exact(_canvas_rect(sl, canvas), exp_slots[i]): scene.free(); return "PartySlot%d rect mismatch" % i
		var hp_bar := sl.get_node_or_null("HpBar") as Control
		if hp_bar == null or not _rect_exact(Rect2(hp_bar.position, hp_bar.size), Rect2(24, 35, 48, 3) if i == 0 else Rect2(88, 10, 48, 3)): scene.free(); return "PartySlot%d/HpBar mismatch" % i
	for si in [0, 1]:
		var ic := party_scr.get_node_or_null("PartySlot%d/BoxIcon" % si) as TextureRect
		if ic == null or ic.texture == null or str(ic.get_meta("icon_source", "")) != "bw_box_icon": scene.free(); return "PartySlot%d missing BW box icon" % si
	var cancel_btn := party_scr.get_node_or_null("CancelButton") as Button
	if cancel_btn == null or not cancel_btn.visible or not _rect_exact(_canvas_rect(cancel_btn, canvas), Rect2(184, 136, 56, 16)): scene.free(); return "CancelButton rect mismatch"
	_push_key(KEY_ESCAPE)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)): scene.free(); return "Party Esc did not return to MainMenu"
	_push_key(KEY_DOWN); _push_key(KEY_ENTER); _push_key(KEY_DOWN); _push_key(KEY_ENTER)
	for _j in range(5):
		if not bool((scene.call("get_submenus_state") as Dictionary).get("dialogue_open", false)): break
		_push_key(KEY_ENTER)
	if int(((eng.call("get_ui_snapshot") as Dictionary).get("player", {}) as Dictionary).get("dex", 0)) != 607: scene.free(); return "F137 Party switch to slot 1 (#607) failed"
	((eng.get("battle") as Object).get("sides")[0] as Object).set("request_state", "switch"); eng.set("state", "FORCE_SWITCH"); scene.call("_refresh_from_engine", false)
	if cancel_btn.visible or not cancel_btn.disabled: scene.free(); return "FORCE_SWITCH must hide/disable CancelButton"
	_push_key(KEY_ESCAPE)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("party_visible", false)): scene.free(); return "Esc dismissed PartyScreen during FORCE_SWITCH"
	var err := _check_f137_clean(scene); scene.free(); return err

func _case_bag_screen_pockets_medicine_cap_and_f137() -> String:
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control; add_child(scene)
	var eng: RefCounted = (load("res://battle/battle_engine.gd") as GDScript).new(null, SYNTH_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	eng.call("start_wild_battle", [_make_mon("b127b_0", 94, 25, [33], {"current_hp": 40})], _make_mon("bw127b_0", 92, 10, [150]), {"difficulty": "challenging", "field_effects_enabled": 0}, {"seed": 12722, "bag_items": {4: 5, 2: 3, 17: 4, 26: 2}, "read_only_preview": true})
	scene.call("start_with_engine", eng, null, true, true)
	for _i in range(4):
		if not bool((scene.call("get_submenus_state") as Dictionary).get("dialogue_open", false)): break
		_push_key(KEY_ENTER)
	_push_key(KEY_RIGHT); _push_key(KEY_ENTER)
	var canvas := scene.get_node("EmeraldCanvas") as Control; var bag_scr := canvas.get_node_or_null("BagScreen") as Control
	var list_panel := bag_scr.get_node_or_null("ItemListPanel") as Control if bag_scr != null else null
	var st0: Dictionary = scene.call("get_submenus_state") as Dictionary
	if bag_scr == null or not _rect_exact(_canvas_rect(bag_scr, canvas), Rect2(0, 0, 240, 160)) or list_panel == null or not _rect_exact(_canvas_rect(list_panel, canvas), Rect2(112, 16, 120, 128)) or str(st0.get("bag_pocket", "")) != "balls" or bool(st0.get("medicine_cap_visible", true)):
		scene.free(); return "BagScreen initial layout/pocket mismatch"
	_push_key(KEY_RIGHT)
	var st_med: Dictionary = scene.call("get_submenus_state") as Dictionary
	if str(st_med.get("bag_pocket", "")) != "medicine" or not bool(st_med.get("medicine_cap_visible", false)) or str(st_med.get("medicine_cap_text", "")) != "MEDICINE LEFT: 3/3":
		scene.free(); return "BagScreen Right->Medicine cap mismatch: %s" % str(st_med)
	_push_key(KEY_LEFT)
	var first_item := int((scene.call("get_submenus_state") as Dictionary).get("bag_selected_item_id", -1)); _push_key(KEY_DOWN)
	var second_item := int((scene.call("get_submenus_state") as Dictionary).get("bag_selected_item_id", -1))
	if str((scene.call("get_submenus_state") as Dictionary).get("bag_pocket", "")) != "balls" or first_item <= 0 or second_item <= 0 or first_item == second_item:
		scene.free(); return "BagScreen Left/Down pocket or item highlight mismatch"
	(eng.get("battle") as Object).set("medicine_used_count", 3); scene.call("_refresh_from_engine", false); _push_key(KEY_RIGHT)
	if str((scene.call("get_submenus_state") as Dictionary).get("medicine_cap_text", "")) != "MEDICINE LIMIT REACHED": scene.free(); return "BagScreen capped text mismatch"
	_push_key(KEY_ENTER)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("bag_visible", false)) or bool((scene.call("get_submenus_state") as Dictionary).get("party_visible", false)):
		scene.free(); return "Capped medicine item must remain blocked on Enter"
	_push_key(KEY_ESCAPE)
	if not bool((scene.call("get_submenus_state") as Dictionary).get("main_visible", false)): scene.free(); return "Bag Esc did not return to MainMenu"
	var err := _check_f137_clean(scene); scene.free(); return err

func _case_starter_pick_emerald_layout_and_yesno_confirm_gate() -> String:
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp", ".jsonbak", ".jsonbak.tmp"]:
		var p: String = STARTER_DB_PATH + str(suf)
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
	DB.configure_paths(STARTER_DB_PATH, STARTER_DB_PATH + ".tmp")
	if not DB.assert_test_safe(): return "DB.assert_test_safe rejected starter test DB"
	DB.init_db()
	var modal: Control = (load("res://scenes/starter_pick_modal.tscn") as PackedScene).instantiate() as Control; add_child(modal)
	modal.call("open_for_db", DB, false, SYNTH_CACHE_DIR, true)
	var picked: Array[int] = []; modal.connect("starter_picked", func(dex: int, _p: RefCounted): picked.append(dex))
	var canvas := modal.get_node_or_null("EmeraldCanvas") as Control
	var stage_bg := canvas.get_node_or_null("StageBg") as Control if canvas != null else null
	var bot_box := canvas.get_node_or_null("BottomBox") as Control if canvas != null else null
	var conf_box := canvas.get_node_or_null("ConfirmBox") as Control if canvas != null else null
	if not _rect_exact(Rect2(modal.position, modal.size), Rect2(0, 0, 960, 640)) or canvas == null or not _rect_exact(Rect2(canvas.position, canvas.size), Rect2(0, 0, 240, 160)) or not _vec_exact(canvas.scale, Vector2(4.0, 4.0)) or canvas.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST or stage_bg == null or not _rect_exact(_canvas_rect(stage_bg, canvas), Rect2(0, 0, 240, 112)) or bot_box == null or not _rect_exact(_canvas_rect(bot_box, canvas), Rect2(0, 112, 240, 48)) or conf_box == null or conf_box.visible or not _rect_exact(_canvas_rect(conf_box, canvas), Rect2(180, 68, 56, 44)):
		modal.free(); return "StarterPickModal Emerald 240x160 x4 layout or ConfirmBox check failed"
	_push_key(KEY_RIGHT); _push_key(KEY_RIGHT); _push_key(KEY_ENTER)
	if int(modal.call("get_selected_dex")) != 856 or not bool(modal.call("is_confirm_open")) or int(modal.call("get_confirm_index")) != 0 or not str(modal.call("get_confirm_prompt_text")).contains("Do you choose"):
		var got_dex := int(modal.call("get_selected_dex"))
		modal.free(); return "Right, Right, Enter did not open Yes/No confirm for #856 (got #%d)" % got_dex
	if not (DB.call("get_party") as Array).is_empty() or int((DB.call("get_battle_settings") as Dictionary).get("starter_chosen", 0)) != 0 or not picked.is_empty():
		modal.free(); return "StarterPickModal wrote to DB before YES confirm!"
	_push_key(KEY_DOWN); _push_key(KEY_ENTER)
	if bool(modal.call("is_confirm_open")) or not modal.visible or not (DB.call("get_party") as Array).is_empty() or not picked.is_empty():
		modal.free(); return "Choosing NO did not cleanly cancel without DB write"
	_push_key(KEY_ENTER); _push_key(KEY_ESCAPE)
	if bool(modal.call("is_confirm_open")) or not modal.visible or not (DB.call("get_party") as Array).is_empty() or not picked.is_empty():
		modal.free(); return "Esc did not cleanly cancel confirm without DB write"
	_push_key(KEY_ENTER); _push_key(KEY_ENTER)
	var party: Array = DB.call("get_party") as Array; var bs: Dictionary = DB.call("get_battle_settings") as Dictionary
	if modal.visible or picked != [856] or party.size() != 1 or int((party[0] as Object).get("dex")) != 856 or int(bs.get("starter_chosen", 0)) != 1 or int(bs.get("starter_dex", 0)) != 856:
		modal.free(); return "Confirming YES failed to commit #856"
	var err := _check_f137_clean(modal); modal.free(); return err

func run_test() -> bool:
	var ok := true
	for row in [["party_bag_rom_config_and_extraction", Callable(self, "_case_party_bag_rom_config_and_extraction")], ["party_screen_exact_coords_box_icons_and_f137", Callable(self, "_case_party_screen_exact_coords_box_icons_and_f137")], ["bag_screen_pockets_medicine_cap_and_f137", Callable(self, "_case_bag_screen_pockets_medicine_cap_and_f137")], ["starter_pick_emerald_layout_and_yesno_confirm_gate", Callable(self, "_case_starter_pick_emerald_layout_and_yesno_confirm_gate")]]:
		_sp_ovr.clear()
		var err := str((row[1] as Callable).call())
		if err != "": push_error("emerald_party_bag_starter_test [%s]: %s" % [str(row[0]), err]); ok = false
	_cleanup(); return ok
