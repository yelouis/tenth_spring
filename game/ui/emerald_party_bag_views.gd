class_name EmeraldPartyBagViews
extends RefCounted

## Emerald 240x160 (x4 -> 960x640) Party Screen & Bag Screen builder/renderer (Item 127b).
## Coordinates verified against BPEE ROM & cited from pret/pokeemerald:
##   Party: sPartyMenuWindowTemplates_Single (0x615810), sMainSlotLayout (0x6156C4), sOtherSlotLayout (0x6156E8)
##   Bag:   sBagWindowTemplates (0x589A70), sAnims_Bag (0x57FADC)

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")

const INK_DARK := Color8(66, 66, 66, 255); const INK_DISABLED := Color8(148, 148, 156, 255); const INK_WHITE := Color8(255, 255, 255, 255)
const SHADOW_LIGHT := Color8(214, 206, 214, 255); const SHADOW_PARTY := Color8(57, 74, 99, 255); const SHADOW_FAINT := Color8(99, 57, 41, 255)
const PARTY_SLOT_RECTS: Array[Rect2] = [Rect2(8, 24, 80, 56), Rect2(96, 8, 144, 24), Rect2(96, 32, 144, 24), Rect2(96, 56, 144, 24), Rect2(96, 80, 144, 24), Rect2(96, 104, 144, 24)]
const BW_MED_ICON_MAP := {17: 11, 18: 12, 20: 14, 27: 18}

var _scene: Control; var _canvas: Control; var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false
var party_screen: Control; var party_bg_tex: TextureRect; var party_slots: Array[Button] = []
var party_prompt_frame: NinePatchRect; var party_prompt_text: TextureRect; var party_cancel_btn: Button
var _party_focus_nodes: Array[Button] = []; var _party_focus_idx: int = 0; var _party_force_switch: bool = false
var _party_bag_target: bool = false; var _party_snapshot_rows: Array = []
var bag_screen: Control; var bag_bg_tex: TextureRect; var bag_pocket_title: TextureRect
var bag_tab_balls: Button; var bag_tab_meds: Button; var bag_pouch_tex: TextureRect; var bag_item_icon: TextureRect
var bag_desc_tex: TextureRect; var bag_list_panel: Control; var bag_cap_label: TextureRect; var bag_cursor: TextureRect
var bag_balls_list: Control; var bag_meds_list: Control; var bag_scroll_up: TextureRect; var bag_scroll_down: TextureRect
var _bag_pocket: String = "balls"; var _bag_pocket_rows: Dictionary = {"balls": [], "medicine": []}
var _bag_row_idx: int = 0; var _bag_scroll: int = 0; var _bag_cap_text: String = ""; var _bag_cap_visible: bool = false
var _bag_cap_val: int = -1; var _bag_used_val: int = 0
var _on_party_slot_cb: Callable; var _on_party_cancel_cb: Callable; var _on_bag_item_cb: Callable; var _on_bag_cancel_cb: Callable

func _init(scene: Control, canvas: Control, callbacks: Dictionary) -> void:
	_scene = scene; _canvas = canvas
	_on_party_slot_cb = callbacks.get("party_slot", Callable()); _on_party_cancel_cb = callbacks.get("party_cancel", Callable())
	_on_bag_item_cb = callbacks.get("bag_item", Callable()); _on_bag_cancel_cb = callbacks.get("bag_cancel", Callable())
	_build_party_screen(); _build_bag_screen()

func set_cache(cache_dir: String, no_rom: bool) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom; apply_chrome()

func _hud(fname: String) -> Texture2D: return AssetDBRef.battle_ui_texture("hud/" + fname, _cache_dir, _no_rom)

func _mk_tex(parent: Node, n: String, r: Rect2, keep: bool = false, clip: bool = false, vis: bool = true) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = n; tr.position = r.position; tr.size = r.size; tr.visible = vis; tr.clip_contents = clip
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if keep: tr.stretch_mode = TextureRect.STRETCH_KEEP
	else: tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE
	parent.add_child(tr); return tr

func _mk_flat_btn(parent: Node, n: String, r: Rect2) -> Button:
	var b := Button.new(); b.name = n; b.position = r.position; b.size = r.size; b.focus_mode = Control.FOCUS_NONE; b.flat = true
	parent.add_child(b); return b

func _solid_box_tex(w: int, h: int, fill: Color, border: Color) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(fill)
	for x in range(w): img.set_pixel(x, 0, border); img.set_pixel(x, h - 1, border)
	for y in range(h): img.set_pixel(0, y, border); img.set_pixel(w - 1, y, border)
	return ImageTexture.create_from_image(img)

func _build_party_screen() -> void:
	party_screen = Control.new(); party_screen.name = "PartyScreen"; party_screen.size = Vector2(240, 160)
	party_screen.visible = false; party_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; _canvas.add_child(party_screen)
	party_bg_tex = _mk_tex(party_screen, "BgTex", Rect2(0, 0, 240, 160)); party_slots.clear()
	for i in range(6):
		var sr: Rect2 = PARTY_SLOT_RECTS[i]; var btn := _mk_flat_btn(party_screen, "PartySlot%d" % i, sr)
		_mk_tex(btn, "PanelTex", Rect2(Vector2.ZERO, sr.size))
		var icon := _mk_tex(btn, "BoxIcon", Rect2(-3, 2, 32, 32) if i == 0 else Rect2(-4, -6, 32, 32), true)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		if i == 0:
			_mk_tex(btn, "NameTex", Rect2(26, 8, 50, 12), true, true); _mk_tex(btn, "LevelTex", Rect2(28, 19, 46, 10), true)
			_mk_tex(btn, "HpBar", Rect2(24, 35, 48, 3)); _mk_tex(btn, "StatusIcon", Rect2(5, 42, 24, 8), false, false, false)
			_mk_tex(btn, "HpNumbers", Rect2(30, 40, 42, 10), true)
		else:
			_mk_tex(btn, "NameTex", Rect2(22, 2, 62, 11), true, true); _mk_tex(btn, "LevelTex", Rect2(22, 12, 34, 10), true)
			_mk_tex(btn, "StatusIcon", Rect2(51, 13, 24, 8), false, false, false)
			_mk_tex(btn, "HpBar", Rect2(88, 10, 48, 3)); _mk_tex(btn, "HpNumbers", Rect2(88, 14, 48, 8), true)
		btn.pressed.connect(func(): _activate_party_slot(i))
		btn.mouse_entered.connect(func(): _hover_party_node(btn))
		party_slots.append(btn)
	party_prompt_frame = NinePatchRect.new(); party_prompt_frame.name = "PromptFrame"
	party_prompt_frame.position = Vector2(4, 130); party_prompt_frame.size = Vector2(176, 26)
	party_prompt_frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; party_prompt_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for m in ["patch_margin_left", "patch_margin_top", "patch_margin_right", "patch_margin_bottom"]: party_prompt_frame.set(m, 8)
	party_screen.add_child(party_prompt_frame)
	party_prompt_text = _mk_tex(party_prompt_frame, "PromptText", Rect2(8, 7, 160, 14), true, true)
	party_cancel_btn = _mk_flat_btn(party_screen, "CancelButton", Rect2(184, 136, 56, 16))
	_mk_tex(party_cancel_btn, "PanelTex", Rect2(0, 0, 56, 16)); _mk_tex(party_cancel_btn, "LabelTex", Rect2(0, 3, 56, 12), true)
	party_cancel_btn.pressed.connect(func(): if not _party_force_switch and _on_party_cancel_cb.is_valid(): _on_party_cancel_cb.call())
	party_cancel_btn.mouse_entered.connect(func(): _hover_party_node(party_cancel_btn))

func _build_bag_screen() -> void:
	bag_screen = Control.new(); bag_screen.name = "BagScreen"; bag_screen.size = Vector2(240, 160)
	bag_screen.visible = false; bag_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; _canvas.add_child(bag_screen)
	bag_bg_tex = _mk_tex(bag_screen, "BgTex", Rect2(0, 0, 240, 160))
	var phead := Control.new(); phead.name = "PocketHeader"; phead.position = Vector2(32, 8); phead.size = Vector2(64, 16); phead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bag_screen.add_child(phead); bag_pocket_title = _mk_tex(phead, "PocketTitle", Rect2(0, 3, 64, 12), true)
	var prev_b := _mk_flat_btn(bag_screen, "PrevPocketBtn", Rect2(28, 8, 8, 16)); _mk_tex(prev_b, "LabelTex", Rect2(0, 3, 8, 12), true)
	prev_b.pressed.connect(func(): switch_bag_pocket(-1))
	var next_b := _mk_flat_btn(bag_screen, "NextPocketBtn", Rect2(92, 8, 8, 16)); _mk_tex(next_b, "LabelTex", Rect2(0, 3, 8, 12), true)
	next_b.pressed.connect(func(): switch_bag_pocket(1))
	var ptabs := Control.new(); ptabs.name = "PocketTabs"; ptabs.position = Vector2(6, 25); ptabs.size = Vector2(98, 11); bag_screen.add_child(ptabs)
	bag_tab_balls = _mk_flat_btn(ptabs, "TabBalls", Rect2(0, 0, 48, 11)); _mk_tex(bag_tab_balls, "BgTex", Rect2(0, 0, 48, 11)); _mk_tex(bag_tab_balls, "LabelTex", Rect2(0, 1, 48, 10), true)
	bag_tab_balls.pressed.connect(func(): set_bag_pocket("balls"))
	bag_tab_meds = _mk_flat_btn(ptabs, "TabMedicine", Rect2(50, 0, 48, 11)); _mk_tex(bag_tab_meds, "BgTex", Rect2(0, 0, 48, 11)); _mk_tex(bag_tab_meds, "LabelTex", Rect2(0, 1, 48, 10), true)
	bag_tab_meds.pressed.connect(func(): set_bag_pocket("medicine"))
	bag_pouch_tex = _mk_tex(bag_screen, "PouchSprite", Rect2(38, 36, 64, 64))
	bag_item_icon = _mk_tex(bag_screen, "ItemIconTex", Rect2(4, 68, 32, 28), true); bag_item_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	var dbox := Control.new(); dbox.name = "DescriptionBox"; dbox.position = Vector2(4, 102); dbox.size = Vector2(104, 52); dbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bag_screen.add_child(dbox); bag_desc_tex = _mk_tex(dbox, "DescriptionText", Rect2(0, 0, 104, 52), true, true)
	bag_list_panel = Control.new(); bag_list_panel.name = "ItemListPanel"; bag_list_panel.position = Vector2(112, 16); bag_list_panel.size = Vector2(120, 128)
	bag_screen.add_child(bag_list_panel)
	bag_cap_label = _mk_tex(bag_list_panel, "MedicineCapLabel", Rect2(2, 0, 116, 12), false, false, false)
	bag_balls_list = Control.new(); bag_balls_list.name = "BallsList"; bag_balls_list.position = Vector2(0, 2); bag_balls_list.size = Vector2(120, 124); bag_list_panel.add_child(bag_balls_list)
	bag_meds_list = Control.new(); bag_meds_list.name = "MedicineList"; bag_meds_list.position = Vector2(0, 2); bag_meds_list.size = Vector2(120, 124); bag_meds_list.visible = false; bag_list_panel.add_child(bag_meds_list)
	bag_cursor = _mk_tex(bag_list_panel, "ItemCursor", Rect2(2, 2, 8, 16))
	bag_scroll_up = _mk_tex(bag_list_panel, "ScrollUp", Rect2(110, 0, 8, 8), true, false, false)
	bag_scroll_down = _mk_tex(bag_list_panel, "ScrollDown", Rect2(110, 120, 8, 8), true, false, false)

func apply_chrome() -> void:
	var pbg := _hud("party_bg.png"); var wf := _hud("window_frame.png"); var bbg := _hud("bag_bg.png"); var t_cur := _hud("cursor_arrow.png")
	party_bg_tex.texture = pbg if pbg != null else _solid_box_tex(240, 160, Color8(123, 156, 115, 255), Color8(74, 90, 57, 255))
	party_prompt_frame.texture = wf if wf != null else _solid_box_tex(24, 24, Color8(248, 248, 248, 255), INK_DARK)
	(party_cancel_btn.get_node("LabelTex") as TextureRect).texture = EmeraldFontRef.render_text_texture("CANCEL", INK_WHITE, SHADOW_PARTY, "small", 56, 10, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	bag_bg_tex.texture = bbg if bbg != null else _make_fallback_bag_bg()
	bag_cursor.texture = t_cur if t_cur != null else EmeraldFontRef.render_text_texture("▶", INK_DARK, SHADOW_LIGHT, "normal", 8, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	(bag_screen.get_node("PrevPocketBtn/LabelTex") as TextureRect).texture = EmeraldFontRef.render_text_texture("◀", INK_DARK, SHADOW_LIGHT, "small", 8, 10, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	(bag_screen.get_node("NextPocketBtn/LabelTex") as TextureRect).texture = EmeraldFontRef.render_text_texture("▶", INK_DARK, SHADOW_LIGHT, "small", 8, 10, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	bag_scroll_up.texture = EmeraldFontRef.render_text_texture("▲", INK_DARK, SHADOW_LIGHT, "small", 8, 8, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	bag_scroll_down.texture = EmeraldFontRef.render_text_texture("▼", INK_DARK, SHADOW_LIGHT, "small", 8, 8, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)

func _make_fallback_bag_bg() -> ImageTexture:
	var img := Image.create(240, 160, false, Image.FORMAT_RGBA8); img.fill(Color8(74, 131, 255, 255))
	img.fill_rect(Rect2i(32, 8, 64, 16), Color8(255, 230, 139, 255)); img.fill_rect(Rect2i(4, 68, 32, 28), Color8(255, 255, 255, 255))
	img.fill_rect(Rect2i(0, 98, 110, 60), Color8(255, 255, 255, 255)); img.fill_rect(Rect2i(110, 14, 124, 134), Color8(255, 255, 205, 255))
	return ImageTexture.create_from_image(img)

func hide_all() -> void:
	if party_screen != null: party_screen.visible = false
	if bag_screen != null: bag_screen.visible = false

func _build_party_hp_bar_tex(hp: int, max_hp: int) -> ImageTexture:
	var m: Dictionary = _scene.call("compute_hp_bar_metrics", hp, max_hp, 48) as Dictionary
	var px := int(m.get("pixels", 0)); var tier := str(m.get("tier", "empty"))
	var img := Image.create(48, 3, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	if px <= 0: return ImageTexture.create_from_image(img)
	var c_top := Color8(90, 213, 131, 255) if tier == "green" else (Color8(205, 172, 8, 255) if tier == "yellow" else Color8(197, 57, 0, 255))
	var c_mid := Color8(115, 255, 172, 255) if tier == "green" else (Color8(255, 230, 57, 255) if tier == "yellow" else Color8(255, 115, 49, 255))
	for x in range(mini(48, px)): img.set_pixel(x, 0, c_top); img.set_pixel(x, 1, c_mid); img.set_pixel(x, 2, c_mid)
	return ImageTexture.create_from_image(img)

func _load_party_icon(icon_tr: TextureRect, dex: int) -> void:
	var bw_tex := AssetDBRef.pokemon_box_icon(dex, _cache_dir, _no_rom)
	if bw_tex != null:
		icon_tr.texture = bw_tex; icon_tr.set_meta("icon_source", "bw_box_icon"); icon_tr.visible = true; return
	var sp := AssetDBRef.sprite_front(dex, false, "", _cache_dir, _no_rom)
	if sp != null:
		var simg := sp.get_image()
		if simg != null and not simg.is_empty():
			var r := simg.get_used_rect()
			if r.size.x > 0 and r.size.y > 0:
				var side := maxi(r.size.x, r.size.y); var sq := Image.create(side, side, false, Image.FORMAT_RGBA8); sq.fill(Color(0, 0, 0, 0))
				sq.blit_rect(simg.get_region(r), Rect2i(Vector2i.ZERO, r.size), Vector2i((side - r.size.x) / 2, (side - r.size.y) / 2))
				sq.resize(20, 20, Image.INTERPOLATE_NEAREST)
				var pad := Image.create(32, 32, false, Image.FORMAT_RGBA8); pad.fill(Color(0, 0, 0, 0))
				pad.blit_rect(sq, Rect2i(0, 0, 20, 20), Vector2i(6, 8)); icon_tr.texture = ImageTexture.create_from_image(pad)
			else: icon_tr.texture = sp
		else: icon_tr.texture = sp
		icon_tr.set_meta("icon_source", "gen5_sprite_fallback"); icon_tr.visible = true
	else: icon_tr.texture = null; icon_tr.set_meta("icon_source", "none"); icon_tr.visible = false

func _slot_panel_tex(is_lead: bool, occupied: bool, fainted: bool, selected: bool) -> Texture2D:
	if not occupied:
		var et := _hud("party_slot_bench_empty.png")
		return et if et != null else _solid_box_tex(144, 24, Color8(139, 148, 123, 255), Color8(74, 74, 98, 255))
	var kind := "lead" if is_lead else "bench"
	var st_s := ("fainted_selected" if selected else "fainted") if fainted else ("selected" if selected else "normal")
	var t := _hud("party_slot_%s_%s.png" % [kind, st_s])
	if t != null: return t
	var fill := (Color8(255, 189, 148, 255) if selected else Color8(197, 106, 16, 255)) if fainted else (Color8(123, 213, 238, 255) if selected else Color8(57, 148, 222, 255))
	return _solid_box_tex(80 if is_lead else 144, 56 if is_lead else 24, fill, Color8(255, 115, 49, 255) if selected else Color8(74, 74, 98, 255))

func set_party_prompt(msg: String) -> void:
	party_prompt_text.texture = EmeraldFontRef.render_text_texture(msg, INK_DARK, SHADOW_LIGHT, "small", 160, 12, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)

func render_party(snap: Dictionary, force_switch: bool, bag_target: bool, pending_item_name: String) -> void:
	hide_all(); party_screen.visible = true; _party_force_switch = force_switch; _party_bag_target = bag_target
	_party_snapshot_rows = snap.get("party", []) if snap.get("party") is Array else []; _party_focus_nodes.clear()
	party_cancel_btn.visible = not force_switch; party_cancel_btn.disabled = force_switch
	set_party_prompt(("Use %s on which Pokémon?" % pending_item_name) if bag_target else ("Choose your next Pokémon." if force_switch else "Choose a Pokémon."))
	var first_able_idx := -1
	for i in range(6):
		var btn := party_slots[i]; var occupied := i < _party_snapshot_rows.size() and _party_snapshot_rows[i] is Dictionary
		btn.disabled = not occupied
		if occupied:
			var pd: Dictionary = _party_snapshot_rows[i]; var hp := maxi(0, int(pd.get("hp", 0))); var mhp := maxi(1, int(pd.get("max_hp", 1)))
			var fnt := bool(pd.get("fainted", hp <= 0)); var sh := SHADOW_FAINT if fnt else SHADOW_PARTY
			var g := int(pd.get("gender", 0)); var g_sym := "♂" if g == 1 else ("♀" if g == 2 else "")
			_load_party_icon(btn.get_node("BoxIcon") as TextureRect, int(pd.get("dex", 0)))
			(btn.get_node("NameTex") as TextureRect).texture = EmeraldFontRef.render_text_texture(str(_scene.call("_resolve_name", pd)), INK_WHITE, sh, "small", 0, 10, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
			(btn.get_node("LevelTex") as TextureRect).texture = EmeraldFontRef.render_text_texture("%s%d%s" % [EmeraldFontRef.LV_TOKEN, int(pd.get("level", 1)), g_sym], INK_WHITE, sh, "small", 0, 10, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom, true)
			(btn.get_node("HpBar") as TextureRect).texture = _build_party_hp_bar_tex(hp, mhp)
			(btn.get_node("HpNumbers") as TextureRect).texture = EmeraldFontRef.render_text_texture("%d/%d" % [hp, mhp], INK_WHITE, sh, "small", 42 if i == 0 else 48, 8, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
			_scene.call("_render_status_icon", btn.get_node("StatusIcon") as TextureRect, "" if fnt else str(pd.get("status_label", "")))
			for n in ["BoxIcon", "NameTex", "LevelTex", "HpBar", "HpNumbers"]: (btn.get_node(n) as Control).visible = true
			if first_able_idx < 0 and bool(pd.get("can_switch_in", false)): first_able_idx = _party_focus_nodes.size()
			_party_focus_nodes.append(btn)
		else:
			for n in ["BoxIcon", "NameTex", "LevelTex", "HpBar", "StatusIcon", "HpNumbers"]: (btn.get_node(n) as Control).visible = false
	if not force_switch: _party_focus_nodes.append(party_cancel_btn)
	_party_focus_idx = first_able_idx if (force_switch and first_able_idx >= 0) else 0
	_refresh_party_focus_visuals()

func _refresh_party_focus_visuals() -> void:
	var cur_btn: Button = _party_focus_nodes[_party_focus_idx] if (_party_focus_idx >= 0 and _party_focus_idx < _party_focus_nodes.size()) else null
	for i in range(6):
		var btn := party_slots[i]; var occ := i < _party_snapshot_rows.size() and _party_snapshot_rows[i] is Dictionary
		var fnt := occ and (bool((_party_snapshot_rows[i] as Dictionary).get("fainted", false)) or int((_party_snapshot_rows[i] as Dictionary).get("hp", 0)) <= 0)
		(btn.get_node("PanelTex") as TextureRect).texture = _slot_panel_tex(i == 0, occ, fnt, btn == cur_btn)
	var c_sel := (cur_btn == party_cancel_btn); var c_tex := _hud("party_cancel_selected.png" if c_sel else "party_cancel_normal.png")
	(party_cancel_btn.get_node("PanelTex") as TextureRect).texture = c_tex if c_tex != null else _solid_box_tex(56, 16, Color8(164, 115, 246, 255) if c_sel else Color8(115, 90, 180, 255), Color8(255, 115, 49, 255) if c_sel else INK_DARK)

func _hover_party_node(btn: Button) -> void:
	if not party_screen.visible or btn.disabled: return
	var idx := _party_focus_nodes.find(btn)
	if idx >= 0 and idx != _party_focus_idx: _party_focus_idx = idx; _refresh_party_focus_visuals()

func _activate_party_slot(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _party_snapshot_rows.size(): return
	if _party_bag_target:
		if _on_party_slot_cb.is_valid(): _on_party_slot_cb.call(slot_idx)
		return
	var pd: Dictionary = _party_snapshot_rows[slot_idx]
	if not bool(pd.get("can_switch_in", false)):
		var nm: String = str(_scene.call("_resolve_name", pd))
		if bool(pd.get("is_active", false)): set_party_prompt("%s is already in battle!" % nm)
		elif bool(pd.get("fainted", int(pd.get("hp", 0)) <= 0)): set_party_prompt("%s has no energy left!" % nm)
		elif bool(pd.get("is_exhausted", false)): set_party_prompt("%s is too weary to battle!" % nm)
		else: set_party_prompt("Cannot switch out right now!")
		return
	if _on_party_slot_cb.is_valid(): _on_party_slot_cb.call(slot_idx)

func _emit_cue(cname: String, payload: Dictionary = {}) -> void:
	if _scene != null and _scene.has_signal("anim_cue"): _scene.emit_signal("anim_cue", cname, payload)

func handle_party_key(kc: Key) -> bool:
	if not party_screen.visible: return false
	var n := _party_focus_nodes.size()
	match kc:
		KEY_DOWN, KEY_S:
			if n > 0: _party_focus_idx = posmod(_party_focus_idx + 1, n); _refresh_party_focus_visuals(); _emit_cue("menu_move", {"menu": "party"})
			return true
		KEY_UP, KEY_W:
			if n > 0: _party_focus_idx = posmod(_party_focus_idx - 1, n); _refresh_party_focus_visuals(); _emit_cue("menu_move", {"menu": "party"})
			return true
		KEY_RIGHT, KEY_D:
			if n > 1: _party_focus_idx = 1 if _party_focus_idx == 0 else posmod(_party_focus_idx + 1, n); _refresh_party_focus_visuals(); _emit_cue("menu_move", {"menu": "party"})
			return true
		KEY_LEFT, KEY_A:
			if n > 0: _party_focus_idx = 0 if _party_focus_idx > 0 else n - 1; _refresh_party_focus_visuals(); _emit_cue("menu_move", {"menu": "party"})
			return true
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			if _party_focus_idx >= 0 and _party_focus_idx < n and not _party_focus_nodes[_party_focus_idx].disabled:
				_party_focus_nodes[_party_focus_idx].pressed.emit()
			return true
		KEY_ESCAPE, KEY_X:
			if not _party_force_switch and _on_party_cancel_cb.is_valid(): _on_party_cancel_cb.call()
			return true
	return false

static func describe_bag_item(it: Dictionary) -> String:
	var iid := int(it.get("item_id", 0))
	if str(it.get("category", "")) == "ball":
		match iid:
			1: return "Catches any wild Pokémon without fail."
			2: return "High-grade ball with 2x catch rate."
			3: return "Good ball with 1.5x catch rate."
			4: return "A device for catching wild Pokémon."
			7: return "Works best near waterfronts (3.5x)."
			13: return "Better at night or haunted interiors."
			15: return "High catch rate on the first turn."
			_: return "A device for catching wild Pokémon."
	if BagActionsRef.HP_HEAL_AMOUNTS.has(iid):
		var amt := int(BagActionsRef.HP_HEAL_AMOUNTS[iid])
		return "Fully restores HP and cures status." if iid == 23 else ("Fully restores a Pokémon's HP." if amt < 0 else ("Restores %d HP to one Pokémon." % amt))
	if BagActionsRef.STATUS_CURE_MAP.has(iid): return "Cures all status problems." if iid == 27 else "Cures a specific status condition."
	if BagActionsRef.REVIVE_ITEMS.has(iid): return "Revives a fainted Pokémon to full HP." if iid == 29 else "Revives a fainted Pokémon to half HP."
	if BagActionsRef.PP_ITEMS.has(iid): return "Restores move PP in battle."
	return "Escape safely from a wild battle." if BagActionsRef.ESCAPE_DOLL_ITEMS.has(iid) else "Boosts a stat during this battle."

func _load_bag_item_icon(iid: int, is_balls: bool) -> Texture2D:
	var icon_idx := (iid - 1) if (is_balls and iid >= 1 and iid <= 9) else int(BW_MED_ICON_MAP.get(iid, -1))
	if icon_idx >= 0 and not _no_rom:
		var raw_tex := AssetDBRef.item_icon(icon_idx, _cache_dir)
		if raw_tex != null and not bool(raw_tex.get_meta("is_placeholder", false)):
			var simg := raw_tex.get_image()
			if simg != null and not simg.is_empty():
				var r := simg.get_used_rect()
				if r.size.x > 0 and r.size.y > 0: return ImageTexture.create_from_image(simg.get_region(r))
			return raw_tex
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0)); var bdr := Color8(48, 48, 64, 255)
	if is_balls:
		for y in range(4, 20):
			for x in range(4, 20):
				var dx := float(x) - 11.5; var dy := float(y) - 11.5; var d2 := dx * dx + dy * dy
				if d2 <= 56.0:
					img.set_pixel(x, y, bdr if (d2 >= 38.0 or absf(dy) <= 1.0) else (Color8(248, 248, 248, 255) if (d2 <= 6.0 or dy >= 0.0) else Color8(224, 64, 56, 255)))
	else:
		for y in range(6, 20):
			for x in range(7, 17): img.set_pixel(x, y, bdr if (x == 7 or x == 16 or y == 6 or y == 19) else (Color8(136, 96, 208, 255) if y >= 10 else Color8(232, 224, 240, 255)))
	return ImageTexture.create_from_image(img)

func render_bag(snap: Dictionary, keep_pocket: bool = false) -> void:
	hide_all(); bag_screen.visible = true
	if not keep_pocket: _bag_pocket = "balls"
	_bag_cap_val = int(snap.get("medicine_cap", -1)); _bag_used_val = int(snap.get("medicine_used", 0))
	for list_c in [bag_balls_list, bag_meds_list]:
		for ch in list_c.get_children(): list_c.remove_child(ch); ch.queue_free()
	_bag_pocket_rows = {"balls": [], "medicine": []}
	for iv in (snap.get("bag", []) if snap.get("bag") is Array else []):
		if not (iv is Dictionary): continue
		var it: Dictionary = iv; var iid := int(it.get("item_id", 0)); var cat := str(it.get("category", "medicine"))
		var pkey := "balls" if cat == "ball" else "medicine"; var host := bag_balls_list if pkey == "balls" else bag_meds_list
		var iname := TextTokensRef.resolve(str(it.get("name", it.get("name_template", "{item:%d}" % iid))), _cache_dir)
		var qty := int(it.get("qty", 0)); var usable := bool(it.get("usable", qty > 0))
		if pkey == "medicine" and _bag_cap_val >= 0 and _bag_used_val >= _bag_cap_val: usable = false
		var btn := _mk_flat_btn(host, "BagItem_%d" % iid, Rect2(0, 0, 120, 16)); btn.disabled = not usable
		var col := INK_DARK if usable else INK_DISABLED
		_mk_tex(btn, "NameTex", Rect2(12, 2, 78, 12), true, true).texture = EmeraldFontRef.render_text_texture(iname, col, SHADOW_LIGHT, "small", 0, 12, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
		_mk_tex(btn, "QtyTex", Rect2(90, 2, 26, 12), true).texture = EmeraldFontRef.render_text_texture("×%d" % qty, col, SHADOW_LIGHT, "small", 26, 12, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
		var row_i := (_bag_pocket_rows[pkey] as Array).size()
		var choice_pref := str(it.get("choice_prefix", ("ball %d" if cat == "ball" else "bag %d") % iid))
		var needs_t := bool(it.get("needs_party_target", cat != "ball"))
		btn.pressed.connect(func(): if not btn.disabled and _on_bag_item_cb.is_valid(): _on_bag_item_cb.call(iid, iname, needs_t, choice_pref))
		btn.mouse_entered.connect(func(): if _bag_pocket == pkey: _bag_row_idx = row_i; _refresh_bag_view())
		(_bag_pocket_rows[pkey] as Array).append({"btn": btn, "item": it, "name": iname, "usable": usable, "is_cancel": false})
	for pkey in ["balls", "medicine"]:
		var host := bag_balls_list if pkey == "balls" else bag_meds_list
		var cbtn := _mk_flat_btn(host, "BagCancel_" + pkey, Rect2(0, 0, 120, 16))
		_mk_tex(cbtn, "NameTex", Rect2(12, 2, 96, 12), true).texture = EmeraldFontRef.render_text_texture("CANCEL", INK_DARK, SHADOW_LIGHT, "small", 0, 12, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
		var c_idx := (_bag_pocket_rows[pkey] as Array).size()
		cbtn.pressed.connect(func(): if _on_bag_cancel_cb.is_valid(): _on_bag_cancel_cb.call())
		cbtn.mouse_entered.connect(func(): if _bag_pocket == pkey: _bag_row_idx = c_idx; _refresh_bag_view())
		(_bag_pocket_rows[pkey] as Array).append({"btn": cbtn, "item": {}, "name": "CANCEL", "usable": true, "is_cancel": true})
	_bag_row_idx = 0; _bag_scroll = 0; _refresh_bag_view()

func set_bag_pocket(pkey: String) -> void:
	if not bag_screen.visible: return
	var target := "medicine" if pkey == "medicine" else "balls"
	if target != _bag_pocket: _bag_pocket = target; _bag_row_idx = 0; _bag_scroll = 0; _refresh_bag_view(); _emit_cue("menu_move", {"menu": "bag", "pocket": target})

func switch_bag_pocket(delta: int) -> void:
	set_bag_pocket("medicine" if (_bag_pocket == "balls" and delta != 0) else "balls")

func _render_medicine_cap_banner() -> void:
	_bag_cap_visible = (_bag_pocket == "medicine" and _bag_cap_val >= 0); bag_cap_label.visible = _bag_cap_visible
	if not _bag_cap_visible: _bag_cap_text = ""; return
	var capped := (_bag_cap_val == 0 or _bag_used_val >= _bag_cap_val)
	_bag_cap_text = "MEDICINE LIMIT REACHED" if capped else ("MEDICINE LEFT: %d/%d" % [maxi(0, _bag_cap_val - _bag_used_val), _bag_cap_val])
	var img := Image.create(116, 12, false, Image.FORMAT_RGBA8)
	var bg := Color8(197, 57, 0, 255) if capped else Color8(255, 230, 139, 255); var bd := Color8(115, 24, 0, 255) if capped else Color8(189, 156, 90, 255)
	img.fill(bg)
	for x in range(116): img.set_pixel(x, 0, bd); img.set_pixel(x, 11, bd)
	for y in range(12): img.set_pixel(0, y, bd); img.set_pixel(115, y, bd)
	var txt := EmeraldFontRef.render_text_image(_bag_cap_text, INK_WHITE if capped else INK_DARK, Color(0, 0, 0, 0) if capped else SHADOW_LIGHT, "small", 112, 10, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	img.blend_rect(txt, Rect2i(0, 0, mini(112, txt.get_width()), mini(10, txt.get_height())), Vector2i(2, 2))
	bag_cap_label.texture = ImageTexture.create_from_image(img)

func _refresh_bag_view() -> void:
	var is_balls := (_bag_pocket == "balls")
	bag_pocket_title.texture = EmeraldFontRef.render_text_texture("POKé BALLS" if is_balls else "MEDICINE", INK_DARK, SHADOW_LIGHT, "small", 64, 12, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	for pair in [[bag_tab_balls, "BALLS", is_balls], [bag_tab_meds, "MEDICINE", not is_balls]]:
		var tb: Button = pair[0] as Button; var act: bool = bool(pair[2])
		(tb.get_node("BgTex") as TextureRect).texture = _solid_box_tex(48, 11, Color8(255, 230, 139, 255) if act else Color8(57, 106, 139, 255), Color8(255, 115, 49, 255) if act else Color8(41, 57, 65, 255))
		(tb.get_node("LabelTex") as TextureRect).texture = EmeraldFontRef.render_text_texture(str(pair[1]), INK_DARK if act else INK_WHITE, SHADOW_LIGHT if act else SHADOW_PARTY, "small", 48, 10, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	var pouch := _hud("bag_pouch_balls.png" if is_balls else "bag_pouch_medicine.png")
	bag_pouch_tex.texture = pouch if pouch != null else _solid_box_tex(48, 48, Color8(82, 197, 106, 255), Color8(32, 82, 41, 255))
	_render_medicine_cap_banner()
	bag_balls_list.visible = is_balls; bag_meds_list.visible = not is_balls
	var list_y := 14 if _bag_cap_visible else 2; var max_rows := 6 if _bag_cap_visible else 7
	bag_balls_list.position.y = 2.0; bag_meds_list.position.y = float(list_y)
	var rows: Array = _bag_pocket_rows.get(_bag_pocket, [])
	_bag_row_idx = clampi(_bag_row_idx, 0, maxi(0, rows.size() - 1))
	if _bag_row_idx < _bag_scroll: _bag_scroll = _bag_row_idx
	elif _bag_row_idx >= _bag_scroll + max_rows: _bag_scroll = _bag_row_idx - max_rows + 1
	_bag_scroll = clampi(_bag_scroll, 0, maxi(0, rows.size() - max_rows))
	for i in range(rows.size()):
		var b: Button = (rows[i] as Dictionary)["btn"] as Button
		var vis := (i >= _bag_scroll and i < _bag_scroll + max_rows); b.visible = vis
		if vis: b.position = Vector2(0.0, float((i - _bag_scroll) * 16))
	bag_scroll_up.visible = _bag_scroll > 0; bag_scroll_down.visible = _bag_scroll + max_rows < rows.size()
	bag_cursor.position = Vector2(2.0, float(list_y - 1 + (_bag_row_idx - _bag_scroll) * 16)); bag_cursor.visible = not rows.is_empty()
	if _bag_row_idx >= 0 and _bag_row_idx < rows.size():
		var rd: Dictionary = rows[_bag_row_idx]
		if bool(rd.get("is_cancel", false)):
			bag_item_icon.texture = null
			bag_desc_tex.texture = EmeraldFontRef.render_text_texture("Close the Bag and return to battle.", INK_DARK, SHADOW_LIGHT, "small", 104, 11, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
		else:
			var it: Dictionary = rd["item"] as Dictionary
			bag_item_icon.texture = _load_bag_item_icon(int(it.get("item_id", 0)), is_balls)
			var desc := describe_bag_item(it)
			if not bool(rd.get("usable", true)):
				if not is_balls and _bag_cap_val >= 0 and _bag_used_val >= _bag_cap_val: desc = "Medicine limit reached for this battle."
				elif not str(it.get("reason", "")).is_empty(): desc = str(it.get("reason", "")).capitalize() + "."
			bag_desc_tex.texture = EmeraldFontRef.render_text_texture(desc, INK_DARK, SHADOW_LIGHT, "small", 104, 11, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)

func handle_bag_key(kc: Key) -> bool:
	if not bag_screen.visible: return false
	var rows: Array = _bag_pocket_rows.get(_bag_pocket, [])
	match kc:
		KEY_LEFT, KEY_A: switch_bag_pocket(-1); return true
		KEY_RIGHT, KEY_D: switch_bag_pocket(1); return true
		KEY_DOWN, KEY_S:
			if not rows.is_empty(): _bag_row_idx = posmod(_bag_row_idx + 1, rows.size()); _refresh_bag_view(); _emit_cue("menu_move", {"menu": "bag"})
			return true
		KEY_UP, KEY_W:
			if not rows.is_empty(): _bag_row_idx = posmod(_bag_row_idx - 1, rows.size()); _refresh_bag_view(); _emit_cue("menu_move", {"menu": "bag"})
			return true
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			if _bag_row_idx >= 0 and _bag_row_idx < rows.size():
				var b: Button = (rows[_bag_row_idx] as Dictionary)["btn"] as Button
				if b != null and not b.disabled: b.pressed.emit()
			return true
		KEY_ESCAPE, KEY_X:
			if _on_bag_cancel_cb.is_valid(): _on_bag_cancel_cb.call()
			return true
	return false

func get_state() -> Dictionary:
	var sel_iid := -1; var rows: Array = _bag_pocket_rows.get(_bag_pocket, [])
	if bag_screen.visible and _bag_row_idx >= 0 and _bag_row_idx < rows.size() and not bool((rows[_bag_row_idx] as Dictionary).get("is_cancel", false)):
		sel_iid = int(((rows[_bag_row_idx] as Dictionary)["item"] as Dictionary).get("item_id", -1))
	return {
		"party_visible": party_screen != null and party_screen.visible, "bag_visible": bag_screen != null and bag_screen.visible,
		"bag_pocket": _bag_pocket, "medicine_cap_visible": _bag_cap_visible, "medicine_cap_text": _bag_cap_text,
		"bag_selected_item_id": sel_iid, "party_focus_index": _party_focus_idx,
	}
