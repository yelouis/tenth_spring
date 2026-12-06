class_name MoveLearnPrompt
extends Control

## Emerald 240x160 (x4 -> 960x640) Post-Battle Learn-a-Move Prompt (Item 143, M204, P6-7).
## Built on Emerald's window_frame / textbox_msg / EmeraldFont / BattleAudio with F137 FOCUS_NONE.

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BattleAudioRef := preload("res://ui/battle_audio.gd")
const BattleTextRef := preload("res://battle/battle_text.gd")
const MovesServiceRef := preload("res://creatures/moves_service.gd")

signal prompt_finished(result: Dictionary)
signal anim_cue(cue_name: String, payload: Dictionary)

const STATE_ASK_FORGET := "ask_forget"; const STATE_PICK_SLOT := "pick_slot"
const STATE_CONFIRM_SKIP := "confirm_skip"; const STATE_RESULT := "result"; const STATE_DONE := "done"
const INK_DARK := Color8(66, 66, 66, 255); const INK_MUTED := Color8(132, 134, 144, 255)
const INK_WHITE := Color8(255, 255, 255, 255); const SHADOW_LIGHT := Color8(214, 206, 214, 255)
const SHADOW_DARK := Color8(48, 56, 72, 255); const SHADOW_MSG := Color8(107, 90, 115, 255)
const FILL_BG := Color8(58, 98, 88, 255); const FILL_HEADER := Color8(46, 84, 108, 255)
const BORDER_HEADER := Color8(24, 42, 58, 255); const FILL_ROW_SEL := Color8(255, 236, 176, 255)
const BORDER_ROW_SEL := Color8(216, 128, 36, 255); const FILL_ROW_SKIP_SEL := Color8(246, 214, 208, 255)
const BORDER_ROW_SKIP := Color8(192, 78, 62, 255); const FILL_BADGE_NEW := Color8(42, 138, 120, 255)
const FILL_BADGE_OLD := Color8(184, 78, 52, 255); const FILL_DIVIDER := Color8(186, 182, 174, 255)
const TYPE_ABBR: Dictionary = {
	"normal": "NORM", "fighting": "FGHT", "flying": "FLY", "poison": "PSN", "ground": "GRND", "rock": "ROCK",
	"bug": "BUG", "ghost": "GHST", "steel": "STL", "fire": "FIRE", "water": "WTR", "grass": "GRS",
	"electric": "ELEC", "psychic": "PSY", "ice": "ICE", "dragon": "DRGN", "dark": "DARK", "fairy": "FRY",
}
const TYPE_COLORS: Dictionary = {
	"normal": Color8(146, 146, 124, 255), "fighting": Color8(184, 52, 44, 255), "flying": Color8(124, 114, 214, 255),
	"poison": Color8(148, 62, 154, 255), "ground": Color8(186, 148, 72, 255), "rock": Color8(162, 142, 60, 255),
	"bug": Color8(138, 162, 34, 255), "ghost": Color8(102, 78, 142, 255), "steel": Color8(132, 136, 162, 255),
	"fire": Color8(216, 102, 38, 255), "water": Color8(72, 128, 218, 255), "grass": Color8(88, 166, 62, 255),
	"electric": Color8(204, 164, 24, 255), "psychic": Color8(214, 74, 120, 255), "ice": Color8(98, 178, 184, 255),
	"dragon": Color8(94, 60, 212, 255), "dark": Color8(98, 78, 66, 255), "fairy": Color8(204, 122, 158, 255),
}
const CAT_ABBR: Dictionary = {"physical": "PHYS", "special": "SPEC", "status": "STAT"}
const CAT_COLORS: Dictionary = {"physical": Color8(196, 82, 36, 255), "special": Color8(64, 108, 192, 255), "status": Color8(116, 124, 138, 255)}
const STAT_SHORT: Dictionary = {
	"atk": "Atk", "def": "Def", "spa": "Sp.Atk", "spd": "Sp.Def", "spe": "Spe",
	"attack": "Atk", "defense": "Def", "special-attack": "Sp.Atk", "special-defense": "Sp.Def", "speed": "Spe",
	"accuracy": "Acc", "evasion": "Eva",
}

@onready var emerald_canvas: Control = $EmeraldCanvas
var _ui_built: bool = false; var _opened: bool = false; var _finished_emitted: bool = false
var _pokemon: RefCounted = null; var _new_move_id: int = 0; var _known_moves: Array[Dictionary] = []
var _mon_label_tpl: String = "Pokémon"; var _mon_label_resolved: String = "Pokémon"
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false; var _read_only_preview: bool = false
var _db: Object = null; var _move_lookup: Callable = Callable(); var _commit_cb: Callable = Callable()
var _battle_audio: Node = null; var _owned_audio: Node = null; var _played_cues: Array[String] = []
var _state: String = STATE_ASK_FORGET; var _skip_return_state: String = STATE_ASK_FORGET
var _slot_idx: int = 0; var _yes_no_idx: int = 0; var _learned: bool = false
var _replaced_slot: int = -1; var _replaced_move_id: int = 0; var _commit_result: Dictionary = {}
var _msg_pages: Array[String] = []; var _msg_style: String = "normal"; var _msg_line_h: int = 15
var _msg_page_idx: int = 0; var _last_msg_text: String = ""
var _bg_tex: TextureRect; var _header_tex: TextureRect; var _header_left: TextureRect; var _header_right: TextureRect
var _ask_stage: Control; var _ask_sprite_frame: NinePatchRect; var _ask_sprite: TextureRect
var _ask_card: NinePatchRect; var _ask_card_nodes: Dictionary = {}
var _pick_stage: Control; var _move_list_panel: NinePatchRect; var _detail_panel: NinePatchRect
var _row_buttons: Array[Button] = []; var _new_card_nodes: Dictionary = {}; var _old_card_nodes: Dictionary = {}
var _keep_note_tex: TextureRect; var _yes_no_box: NinePatchRect; var _yes_btn: Button; var _no_btn: Button
var _yes_no_cursor: TextureRect; var _bottom_tex: TextureRect; var _msg_tex: TextureRect
var _ss_mode: bool = false; var _ss_path: String = ""; var _ss_target: int = 10; var _ss_frames: int = 0
static func sanitize_text(raw: String) -> String:
	return raw.replace("_", " ").replace("|", "/").replace("*", "").replace("~", "-").replace("{", "").replace("}", "").replace("\r", "").replace("\t", " ")
static func fit_text(raw: String, max_w: int, style: String = "small", cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> String:
	var text: String = sanitize_text(raw)
	if max_w <= 0 or text.is_empty() or EmeraldFontRef.measure_text(text, style, cache_dir, no_rom) <= max_w: return text
	var ell: String = "…" if EmeraldFontRef.has_rom_font(cache_dir, no_rom) else ".."
	if EmeraldFontRef.measure_text(ell, style, cache_dir, no_rom) >= max_w: return ""
	for cut in range(text.length() - 1, 0, -1):
		var cand: String = text.substr(0, cut).strip_edges(false, true) + ell
		if EmeraldFontRef.measure_text(cand, style, cache_dir, no_rom) <= max_w: return cand
	return ell
static func paginate_message(raw: String, max_w: int = 208, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> Dictionary:
	var text: String = sanitize_text(raw)
	var nl: Array[String] = EmeraldFontRef.wrap_lines(text, max_w, "normal", cache_dir, no_rom)
	if nl.size() <= 2: return {"style": "normal", "line_h": 15, "pages": ["\n".join(nl)]}
	var sl: Array[String] = EmeraldFontRef.wrap_lines(text, max_w, "small", cache_dir, no_rom)
	var pages: Array[String] = []
	for i in range(0, sl.size(), 3):
		pages.append("\n".join(PackedStringArray(sl.slice(i, mini(i + 3, sl.size())))))
	if pages.is_empty(): pages.append("")
	return {"style": "small", "line_h": 10, "pages": pages}
static func solid_box_tex(w: int, h: int, fill: Color, border: Color = Color(0, 0, 0, 0)) -> ImageTexture:
	var img := Image.create(maxi(1, w), maxi(1, h), false, Image.FORMAT_RGBA8); img.fill(fill)
	if border.a > 0.0:
		for x in range(img.get_width()): img.set_pixel(x, 0, border); img.set_pixel(x, img.get_height() - 1, border)
		for y in range(img.get_height()): img.set_pixel(0, y, border); img.set_pixel(img.get_width() - 1, y, border)
	return ImageTexture.create_from_image(img)
static func mk_tex(parent: Node, n: String, r: Rect2, keep: bool = false, clip: bool = false, vis: bool = true) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = n; tr.position = r.position; tr.size = r.size; tr.visible = vis; tr.clip_contents = clip
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE; tr.focus_mode = Control.FOCUS_NONE
	if keep: tr.stretch_mode = TextureRect.STRETCH_KEEP
	else: tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE
	parent.add_child(tr); return tr
static func mk_rect(parent: Node, n: String, r: Rect2, col: Color, vis: bool = true) -> ColorRect:
	var cr := ColorRect.new()
	cr.name = n; cr.position = r.position; cr.size = r.size; cr.color = col; cr.visible = vis
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE; cr.focus_mode = Control.FOCUS_NONE
	parent.add_child(cr); return cr
static func mk_ctrl(parent: Node, n: String, r: Rect2, mf: Control.MouseFilter = Control.MOUSE_FILTER_IGNORE, vis: bool = true, clip: bool = false) -> Control:
	var c := Control.new()
	c.name = n; c.position = r.position; c.size = r.size; c.visible = vis; c.clip_contents = clip
	c.mouse_filter = mf; c.focus_mode = Control.FOCUS_NONE
	parent.add_child(c); return c
static func measure_vertical_bounds(tex: Texture2D) -> Vector2i:
	var img: Image = tex.get_image() if tex != null else null
	if img == null or img.is_empty(): return Vector2i(16, 75)
	var h: int = img.get_height(); var w: int = img.get_width(); var top: int = -1; var bot: int = -1
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.01: top = y; break
		if top >= 0: break
	if top < 0: return Vector2i(16, 75)
	for y in range(h - 1, top - 1, -1):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.01: bot = y; break
		if bot >= 0: break
	return Vector2i(top, maxi(top, bot))
static func release_stale_focus(node: Node) -> void:
	if node != null and node.is_inside_tree() and node.get_viewport() != null:
		var o := node.get_viewport().gui_get_focus_owner()
		if o != null: o.release_focus()
static func save_viewport_screenshot(node: Node, path: String, tag: String) -> void:
	var img: Image = node.get_viewport().get_texture().get_image()
	if img == null or img.is_empty(): printerr("[FAIL] %s empty viewport" % tag); node.get_tree().quit(1); return
	if not path.get_base_dir().is_empty(): DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err: Error = img.save_png(path)
	if err != OK: printerr("[FAIL] %s save_png error %d" % [tag, err]); node.get_tree().quit(1); return
	print("SCREENSHOT_SAVED %s" % path.get_file()); node.get_tree().quit(0)
static func describe_move_effect(mdata: Dictionary) -> String:
	var explicit: String = str(mdata.get("description", mdata.get("short_effect", ""))).strip_edges()
	if not explicit.is_empty(): return sanitize_text(explicit)
	var parts := PackedStringArray(); var prio: int = int(mdata.get("priority", 0))
	if prio != 0: parts.append("Priority %s%d." % ["+" if prio > 0 else "", prio])
	var pwr: int = int(mdata.get("power", 0)); var acc: int = int(mdata.get("accuracy", 0))
	var dcls: String = str(mdata.get("damage_class", "physical")).strip_edges().to_lower()
	var meta: Dictionary = mdata.get("meta", {}) if mdata.get("meta") is Dictionary else {}
	var drain: int = int(meta.get("drain", 0)); var flinch_c: int = int(meta.get("flinch_chance", 0))
	if drain > 0: parts.append("Drains target HP.")
	elif drain < 0: parts.append("User takes recoil.")
	if int(meta.get("healing", 0)) > 0 or mdata.has("heal"): parts.append("Restores user HP.")
	if int(meta.get("crit_rate", 0)) > 0: parts.append("High critical-hit ratio.")
	if flinch_c > 0: parts.append("%d%% chance to flinch." % flinch_c)
	var sc_v: Variant = mdata.get("stat_changes", [])
	if sc_v is Array and not (sc_v as Array).is_empty() and (sc_v as Array)[0] is Dictionary:
		var fsc: Dictionary = (sc_v as Array)[0] as Dictionary; var chg: int = int(fsc.get("change", 0))
		var slbl: String = str(STAT_SHORT.get(str(fsc.get("stat", "")).strip_edges().to_lower(), "stats"))
		if chg != 0: parts.append("%s %s." % ["Raises" if chg > 0 else "Lowers", slbl])
	elif int(mdata.get("effect_chance", 0)) > 0 and flinch_c <= 0:
		parts.append("%d%% bonus effect." % int(mdata["effect_chance"]))
	if pwr > 0 and acc <= 0: parts.append("Does not miss.")
	if parts.is_empty(): return "Status move." if dcls == "status" else ("Special attack." if dcls == "special" else "Physical attack.")
	return " ".join(parts)
static func format_move_stats(mdata: Dictionary) -> Dictionary:
	var mt: String = str(mdata.get("type", "normal")).strip_edges().to_lower()
	if not TYPE_ABBR.has(mt): mt = "normal"
	var pwr: int = int(mdata.get("power", 0)); var acc: int = int(mdata.get("accuracy", 0))
	var dc: String = str(mdata.get("damage_class", "physical")).strip_edges().to_lower()
	if not CAT_ABBR.has(dc): dc = "status" if pwr <= 0 else "physical"
	return {
		"type": mt, "type_abbr": str(TYPE_ABBR[mt]), "type_color": TYPE_COLORS[mt] as Color,
		"cat": dc, "cat_abbr": str(CAT_ABBR[dc]), "cat_color": CAT_COLORS[dc] as Color,
		"power_str": str(pwr) if pwr > 0 else "---", "acc_str": str(acc) if acc > 0 else "---",
		"pp_max": maxi(1, int(mdata.get("pp", 10))), "effect_line": describe_move_effect(mdata),
	}
func _ready() -> void:
	position = Vector2.ZERO; size = Vector2(960, 640); focus_mode = Control.FOCUS_NONE
	_build_ui_once(); _apply_chrome(); release_stale_focus(self)
	if _opened: _refresh_all()
func _exit_tree() -> void:
	if _owned_audio != null and is_instance_valid(_owned_audio): _owned_audio.call("stop_all")
func _hud(f: String) -> Texture2D: return AssetDBRef.battle_ui_texture("hud/" + f, _cache_dir, _no_rom)
func _tx(s: String, fg: Color, sh: Color, st: String, w: int, lh: int, al: int = HORIZONTAL_ALIGNMENT_LEFT) -> ImageTexture:
	return EmeraldFontRef.render_text_texture(s, fg, sh, st, w, lh, al, _cache_dir, _no_rom)
func _make_pill_tex(w: int, h: int, label: String, bg: Color) -> ImageTexture:
	var img: Image = solid_box_tex(w, h, bg, Color(bg.r * 0.55, bg.g * 0.55, bg.b * 0.55, 1.0)).get_image()
	var ti := EmeraldFontRef.render_text_image(label, INK_WHITE, SHADOW_DARK, "small", w - 2, h - 2, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	var sy: int = 1 if (EmeraldFontRef.has_rom_font(_cache_dir, _no_rom) and ti.get_height() > h - 2) else 0
	img.blend_rect(ti, Rect2i(0, sy, mini(w - 2, ti.get_width()), mini(h - 2, ti.get_height() - sy)), Vector2i(1, 1))
	return ImageTexture.create_from_image(img)
func _mk_frame(parent: Node, n: String, r: Rect2, mf: Control.MouseFilter = Control.MOUSE_FILTER_IGNORE) -> NinePatchRect:
	var np := NinePatchRect.new()
	np.name = n; np.position = r.position; np.size = r.size; np.focus_mode = Control.FOCUS_NONE
	np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; np.mouse_filter = mf
	np.patch_margin_left = 8; np.patch_margin_top = 8; np.patch_margin_right = 8; np.patch_margin_bottom = 8
	parent.add_child(np); return np
func _mk_btn(parent: Node, n: String, r: Rect2, on_press: Callable, on_hover: Callable) -> Button:
	var b := Button.new(); b.name = n; b.position = r.position; b.size = r.size; b.focus_mode = Control.FOCUS_NONE; b.flat = true
	b.pressed.connect(on_press); b.mouse_entered.connect(on_hover); parent.add_child(b); return b
func _mk_card(parent: Node, p: String, y0: float) -> Dictionary:
	return {
		"badge": mk_tex(parent, p + "Badge", Rect2(7, y0, 24, 11)), "name": mk_tex(parent, p + "Name", Rect2(33, y0 + 1, 79, 10), true, true),
		"type": mk_tex(parent, p + "Type", Rect2(7, y0 + 12, 30, 11)), "cat": mk_tex(parent, p + "Cat", Rect2(39, y0 + 12, 28, 11)),
		"pp": mk_tex(parent, p + "Pp", Rect2(69, y0 + 13, 43, 10), true, true), "stats": mk_tex(parent, p + "Stats", Rect2(7, y0 + 24, 105, 10), true, true),
	}
func _build_ui_once() -> void:
	if _ui_built or not is_node_ready(): return
	_ui_built = true; emerald_canvas.focus_mode = Control.FOCUS_NONE
	_bg_tex = mk_tex(emerald_canvas, "BgTex", Rect2(0, 0, 240, 160))
	mk_rect(emerald_canvas, "BgScrim", Rect2(0, 0, 240, 112), Color(0.08, 0.14, 0.16, 0.36))
	_header_tex = mk_tex(emerald_canvas, "HeaderPanel", Rect2(2, 2, 236, 16))
	_header_left = mk_tex(_header_tex, "HeaderLeft", Rect2(6, 3, 148, 10), true, true)
	_header_right = mk_tex(_header_tex, "HeaderRight", Rect2(156, 3, 74, 10), true, true)
	_ask_stage = mk_ctrl(emerald_canvas, "AskStage", Rect2(0, 18, 240, 94))
	_ask_sprite_frame = _mk_frame(_ask_stage, "AskSpriteFrame", Rect2(8, 6, 98, 82))
	var sclip := mk_ctrl(_ask_sprite_frame, "SpriteClip", Rect2(6, 6, 86, 70), Control.MOUSE_FILTER_IGNORE, true, true)
	_ask_sprite = mk_tex(sclip, "AskSprite", Rect2(-5, -14, 96, 96))
	_ask_card = _mk_frame(_ask_stage, "AskMoveCard", Rect2(112, 5, 120, 45))
	_ask_card_nodes = _mk_card(_ask_card, "Ask", 6.0)
	_pick_stage = mk_ctrl(emerald_canvas, "PickStage", Rect2(0, 18, 240, 94), Control.MOUSE_FILTER_PASS, false)
	_move_list_panel = _mk_frame(_pick_stage, "MoveListPanel", Rect2(2, 2, 114, 90), Control.MOUSE_FILTER_PASS)
	_row_buttons.clear()
	for i in range(4):
		var rb := _mk_btn(_move_list_panel, "MoveRow%d" % i, Rect2(6, 6 + i * 15, 102, 14), _on_slot_row_pressed.bind(i), _on_slot_row_hovered.bind(i))
		mk_tex(rb, "BgTex", Rect2(0, 0, 102, 14), false, false, false); mk_tex(rb, "Cursor", Rect2(1, 2, 6, 10), false, false, false)
		mk_rect(rb, "TypeStripe", Rect2(8, 2, 3, 10), TYPE_COLORS["normal"] as Color)
		mk_tex(rb, "NameTex", Rect2(13, 2, 60, 10), true, true); mk_tex(rb, "PpTex", Rect2(74, 2, 26, 10), true, true)
		_row_buttons.append(rb)
	mk_rect(_move_list_panel, "ListDivider", Rect2(8, 67, 98, 1), FILL_DIVIDER)
	var sk := _mk_btn(_move_list_panel, "SkipRow", Rect2(6, 69, 102, 13), _on_slot_row_pressed.bind(4), _on_slot_row_hovered.bind(4))
	mk_tex(sk, "BgTex", Rect2(0, 0, 102, 13), false, false, false); mk_tex(sk, "Cursor", Rect2(1, 1, 6, 10), false, false, false)
	mk_tex(sk, "NameTex", Rect2(10, 2, 90, 10), true, true); _row_buttons.append(sk)
	_detail_panel = _mk_frame(_pick_stage, "DetailPanel", Rect2(118, 2, 120, 90))
	_new_card_nodes = _mk_card(_detail_panel, "New", 6.0)
	mk_rect(_detail_panel, "DetailDivider", Rect2(8, 44, 104, 1), FILL_DIVIDER)
	_old_card_nodes = _mk_card(_detail_panel, "Old", 47.0)
	_keep_note_tex = mk_tex(_detail_panel, "KeepNote", Rect2(7, 54, 106, 24), true, true, false)
	_yes_no_box = _mk_frame(emerald_canvas, "YesNoBox", Rect2(174, 70, 58, 40), Control.MOUSE_FILTER_STOP)
	_yes_no_cursor = mk_tex(_yes_no_box, "YesNoCursor", Rect2(7, 7, 7, 12))
	_yes_btn = _mk_btn(_yes_no_box, "YesButton", Rect2(6, 6, 46, 14), _on_yes_no_activated.bind(0), _set_yes_no_index.bind(0))
	mk_tex(_yes_btn, "LabelTex", Rect2(10, 2, 34, 10), true)
	_no_btn = _mk_btn(_yes_no_box, "NoButton", Rect2(6, 20, 46, 14), _on_yes_no_activated.bind(1), _set_yes_no_index.bind(1))
	mk_tex(_no_btn, "LabelTex", Rect2(10, 2, 34, 10), true)
	var bb := mk_ctrl(emerald_canvas, "BottomBox", Rect2(0, 112, 240, 48), Control.MOUSE_FILTER_STOP)
	bb.gui_input.connect(_on_bottom_box_gui_input)
	_bottom_tex = mk_tex(bb, "PanelTex", Rect2(0, 0, 240, 48)); _msg_tex = mk_tex(bb, "MsgTex", Rect2(16, 8, 208, 32), true, true)
func _apply_chrome() -> void:
	if not _ui_built: return
	var wf := _hud("window_frame.png"); var wf_fb := solid_box_tex(24, 24, Color8(248, 248, 244, 255), INK_DARK)
	var pbg := _hud("party_bg.png"); var t_msg := _hud("textbox_msg.png"); var t_cur := _hud("cursor_arrow.png")
	_bg_tex.texture = pbg if pbg != null else solid_box_tex(240, 160, FILL_BG)
	_header_tex.texture = solid_box_tex(236, 16, FILL_HEADER, BORDER_HEADER)
	for fr in [_ask_sprite_frame, _ask_card, _move_list_panel, _detail_panel, _yes_no_box]: (fr as NinePatchRect).texture = wf if wf != null else wf_fb
	_bottom_tex.texture = t_msg if t_msg != null else solid_box_tex(240, 48, Color8(107, 165, 165, 255), Color8(214, 74, 57, 255))
	var ctex: Texture2D = t_cur if t_cur != null else _tx("▶", INK_DARK, SHADOW_LIGHT, "small", 7, 10)
	_yes_no_cursor.texture = ctex
	(_yes_btn.get_node("LabelTex") as TextureRect).texture = _tx("YES", INK_DARK, SHADOW_LIGHT, "normal", 34, 12)
	(_no_btn.get_node("LabelTex") as TextureRect).texture = _tx("NO", INK_DARK, SHADOW_LIGHT, "normal", 34, 12)
	for i in range(_row_buttons.size()):
		(_row_buttons[i].get_node("Cursor") as TextureRect).texture = ctex
		(_row_buttons[i].get_node("BgTex") as TextureRect).texture = solid_box_tex(102, 13, FILL_ROW_SKIP_SEL, BORDER_ROW_SKIP) if i == 4 else solid_box_tex(102, 14, FILL_ROW_SEL, BORDER_ROW_SEL)
	_keep_note_tex.texture = _tx("Keep current moves.\nSkip new move.", INK_MUTED, SHADOW_LIGHT, "small", 106, 10, HORIZONTAL_ALIGNMENT_CENTER)
func _emit_sfx(sfx_key: String, cue_name: String = "") -> void:
	var cn: String = cue_name if not cue_name.is_empty() else sfx_key
	_played_cues.append(cn); anim_cue.emit(cn, {"sfx": sfx_key})
	if _battle_audio != null and is_instance_valid(_battle_audio):
		_battle_audio.call("play_sfx", str(BattleAudioRef.CUE_TO_SFX.get(sfx_key, sfx_key)), cn)
func _lookup_move(mid: int) -> Dictionary:
	if _move_lookup.is_valid():
		var v: Variant = _move_lookup.call(mid)
		if v is Dictionary: return v as Dictionary
	return AssetDBRef.move(mid, _cache_dir)
func _move_name(mid: int) -> String: return sanitize_text(TextTokensRef.resolve("{move:%d}" % mid, _cache_dir))
func open_prompt(pokemon: RefCounted, new_move_id: int, opts: Dictionary = {}) -> void:
	_pokemon = pokemon; _new_move_id = new_move_id; _cache_dir = str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	_no_rom = bool(opts.get("no_rom", false)); _read_only_preview = bool(opts.get("read_only_preview", false))
	_db = opts.get("db", null) as Object
	_move_lookup = opts["move_lookup"] if opts.get("move_lookup") is Callable else Callable()
	_commit_cb = opts["commit_cb"] if opts.get("commit_cb") is Callable else Callable()
	_played_cues.clear(); _finished_emitted = false; _learned = false; _replaced_slot = -1; _replaced_move_id = 0
	_commit_result.clear(); _slot_idx = 0; _yes_no_idx = 0; _skip_return_state = STATE_ASK_FORGET; _known_moves.clear()
	if _pokemon != null and _pokemon.get("moves") is Array:
		for mv in (_pokemon.get("moves") as Array):
			if mv is Dictionary: _known_moves.append((mv as Dictionary).duplicate(true))
	var nick: String = str(_pokemon.get("nickname")).strip_edges() if _pokemon != null else ""
	var dx: int = int(_pokemon.get("dex")) if _pokemon != null else 0
	_mon_label_tpl = sanitize_text(nick) if not nick.is_empty() else (("{species:%d}" % dx) if dx > 0 else "Pokémon")
	_mon_label_resolved = sanitize_text(TextTokensRef.resolve(_mon_label_tpl, _cache_dir))
	var an: Variant = opts.get("battle_audio", null)
	if an is Node and is_instance_valid(an as Node): _battle_audio = an as Node; _battle_audio.call("set_cache", _cache_dir, _no_rom)
	elif _battle_audio == null or not is_instance_valid(_battle_audio):
		_owned_audio = BattleAudioRef.new(); _owned_audio.name = "MoveLearnAudio"; add_child(_owned_audio)
		_owned_audio.call("set_cache", _cache_dir, _no_rom); _battle_audio = _owned_audio
	_opened = true; _state = STATE_ASK_FORGET
	if is_node_ready(): _build_ui_once(); _apply_chrome(); release_stale_focus(self); _refresh_all()
func _set_message(raw_text: String) -> void:
	var pg: Dictionary = paginate_message(raw_text, 208, _cache_dir, _no_rom)
	_msg_style = str(pg["style"]); _msg_line_h = int(pg["line_h"]); _msg_pages.clear()
	for p in (pg["pages"] as Array): _msg_pages.append(str(p))
	_msg_page_idx = 0; _render_msg_page()
func _render_msg_page() -> void:
	if not _ui_built or _msg_pages.is_empty(): return
	_last_msg_text = _msg_pages[clampi(_msg_page_idx, 0, _msg_pages.size() - 1)]
	var arr: bool = (_msg_page_idx < _msg_pages.size() - 1) or (_state == STATE_RESULT)
	_msg_tex.texture = _tx(_last_msg_text + (" ▼" if arr else ""), INK_WHITE, SHADOW_MSG, _msg_style, 208, _msg_line_h)
func _render_card(nodes: Dictionary, btxt: String, bcol: Color, mid: int, pp_cur: int = -1) -> void:
	var st: Dictionary = format_move_stats(_lookup_move(mid)); var ppm: int = int(st["pp_max"])
	(nodes["badge"] as TextureRect).texture = _make_pill_tex(24, 11, btxt, bcol)
	(nodes["name"] as TextureRect).texture = _tx(fit_text(_move_name(mid), 79, "small", _cache_dir, _no_rom), INK_DARK, SHADOW_LIGHT, "small", 79, 10)
	(nodes["type"] as TextureRect).texture = _make_pill_tex(30, 11, str(st["type_abbr"]), st["type_color"] as Color)
	(nodes["cat"] as TextureRect).texture = _make_pill_tex(28, 11, str(st["cat_abbr"]), st["cat_color"] as Color)
	var pps: String = ("PP %d/%d" % [pp_cur, ppm]) if pp_cur >= 0 else ("PP %d" % ppm)
	(nodes["pp"] as TextureRect).texture = _tx(fit_text(pps, 43, "small", _cache_dir, _no_rom), INK_DARK, SHADOW_LIGHT, "small", 43, 10, HORIZONTAL_ALIGNMENT_RIGHT)
	(nodes["stats"] as TextureRect).texture = _tx(fit_text("PWR %s  ACC %s" % [str(st["power_str"]), str(st["acc_str"])], 105, "small", _cache_dir, _no_rom), INK_DARK, SHADOW_LIGHT, "small", 105, 10)
func _refresh_all() -> void:
	if not _ui_built: return
	if _pokemon != null:
		var fm: String = str(_pokemon.call("effective_form")) if _pokemon.has_method("effective_form") else ""
		var tex: Texture2D = AssetDBRef.sprite_front(int(_pokemon.get("dex")), bool(_pokemon.get("is_shiny")), fm, _cache_dir, _no_rom)
		_ask_sprite.texture = tex; _ask_sprite.position = Vector2(-5.0, float(68 - (clampi(measure_vertical_bounds(tex).y, 0, 95) + 1)))
	else: _ask_sprite.texture = null
	_render_card(_ask_card_nodes, "NEW", FILL_BADGE_NEW, _new_move_id)
	_render_card(_new_card_nodes, "NEW", FILL_BADGE_NEW, _new_move_id)
	for i in range(4):
		var rb := _row_buttons[i]; var stripe := rb.get_node("TypeStripe") as ColorRect
		var nt := rb.get_node("NameTex") as TextureRect; var pt := rb.get_node("PpTex") as TextureRect
		if i < _known_moves.size():
			var mv: Dictionary = _known_moves[i]; var mid: int = int(mv.get("move_id", 0)); var st: Dictionary = format_move_stats(_lookup_move(mid))
			stripe.color = st["type_color"] as Color; stripe.visible = true; rb.disabled = false
			nt.texture = _tx(fit_text(_move_name(mid), 60, "small", _cache_dir, _no_rom), INK_DARK, SHADOW_LIGHT, "small", 60, 10)
			pt.texture = _tx("%d/%d" % [int(mv.get("pp", st["pp_max"])), maxi(1, int(mv.get("pp_max", st["pp_max"])))], INK_DARK, SHADOW_LIGHT, "small", 26, 10, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			stripe.visible = false; rb.disabled = true; pt.texture = null; nt.texture = _tx("-", INK_MUTED, SHADOW_LIGHT, "small", 60, 10)
	(_row_buttons[4].get_node("NameTex") as TextureRect).texture = _tx("DO NOT LEARN", Color8(160, 48, 36, 255), SHADOW_LIGHT, "small", 90, 10)
	if _state == STATE_ASK_FORGET: _enter_ask_forget()
	else: _sync_visibility()
func _sync_visibility() -> void:
	var sp: bool = (_state == STATE_PICK_SLOT) or (_state == STATE_CONFIRM_SKIP and _skip_return_state == STATE_PICK_SLOT)
	_ask_stage.visible = not sp; _pick_stage.visible = sp
	_yes_no_box.visible = (_msg_page_idx >= maxi(0, _msg_pages.size() - 1)) and (_state == STATE_ASK_FORGET or _state == STATE_CONFIRM_SKIP)
	_yes_no_cursor.position = Vector2(7.0, 7.0 if _yes_no_idx == 0 else 21.0)
	var lv: int = int(_pokemon.get("level")) if _pokemon != null else 1
	_header_left.texture = _tx(fit_text("%s  %s%d" % [_mon_label_resolved, EmeraldFontRef.LV_TOKEN, lv], 148, "small", _cache_dir, _no_rom), INK_WHITE, SHADOW_DARK, "small", 148, 10)
	var hint: String = "Z:PICK X:SKIP" if _state == STATE_PICK_SLOT else ("Z:OK X:NO" if _yes_no_box.visible else "Z:NEXT")
	_header_right.texture = _tx(fit_text(hint, 74, "small", _cache_dir, _no_rom), Color8(255, 232, 148, 255), SHADOW_DARK, "small", 74, 10, HORIZONTAL_ALIGNMENT_RIGHT)
	if sp: _refresh_pick_selection()
	else: _yes_no_box.position = Vector2(174.0, 70.0)
func _refresh_pick_selection() -> void:
	for i in range(_row_buttons.size()):
		var sel: bool = (i == _slot_idx)
		(_row_buttons[i].get_node("BgTex") as TextureRect).visible = sel; (_row_buttons[i].get_node("Cursor") as TextureRect).visible = sel
	var on_m: bool = _slot_idx >= 0 and _slot_idx < _known_moves.size()
	var hide_old: bool = (_state == STATE_CONFIRM_SKIP)
	for k in _old_card_nodes.keys(): (_old_card_nodes[k] as Control).visible = on_m and not hide_old
	_keep_note_tex.visible = (not on_m) and not hide_old
	_yes_no_box.position = Vector2(149.0, 67.0) if (hide_old and _skip_return_state == STATE_PICK_SLOT) else Vector2(174.0, 70.0)
	if on_m:
		var mv: Dictionary = _known_moves[_slot_idx]; var mid: int = int(mv.get("move_id", 0))
		_render_card(_old_card_nodes, "OLD", FILL_BADGE_OLD, mid, int(mv.get("pp", 0)))
		if _state == STATE_PICK_SLOT:
			var ne: String = fit_text(str(format_move_stats(_lookup_move(_new_move_id))["effect_line"]), 172, "small", _cache_dir, _no_rom)
			var oe: String = fit_text(str(format_move_stats(_lookup_move(mid))["effect_line"]), 172, "small", _cache_dir, _no_rom)
			_set_message("NEW: %s\nOLD: %s" % [ne, oe])
	elif _state == STATE_PICK_SLOT:
		_set_message("Keep all 4 current moves and skip %s." % _move_name(_new_move_id))
func _enter_ask_forget() -> void:
	_state = STATE_ASK_FORGET; _yes_no_idx = 0
	_set_message(TextTokensRef.resolve(BattleTextRef.move_learn_prompt_ask(_mon_label_tpl, _new_move_id), _cache_dir)); _sync_visibility()
func _enter_pick_slot() -> void:
	_state = STATE_PICK_SLOT; _slot_idx = clampi(_slot_idx, 0, maxi(0, mini(3, _known_moves.size() - 1))); _sync_visibility()
func _enter_confirm_skip(ret: String) -> void:
	_skip_return_state = ret; _state = STATE_CONFIRM_SKIP; _yes_no_idx = 1
	_set_message(TextTokensRef.resolve(BattleTextRef.move_learn_skip_ask(_new_move_id), _cache_dir)); _sync_visibility()
func _commit_replace(slot: int) -> void:
	if slot < 0 or slot >= _known_moves.size(): return
	var old_mid: int = int(_known_moves[slot].get("move_id", 0))
	var res: Dictionary = {"ok": true, "slot": slot, "move_id": _new_move_id, "replaced_move_id": old_mid}
	if _commit_cb.is_valid():
		var v: Variant = _commit_cb.call(slot)
		res = v as Dictionary if v is Dictionary else {"ok": false}
	elif not _read_only_preview and _pokemon != null:
		var mo: Dictionary = {"cache_dir": _cache_dir}
		if _move_lookup.is_valid(): mo["move_lookup"] = _move_lookup
		res = MovesServiceRef._put_move(_pokemon, _new_move_id, slot, mo)
		if bool(res.get("ok", false)) and _db != null and _db.has_method("save_pokemon_instance"):
			res["ok"] = bool(_db.call("save_pokemon_instance", _pokemon))
	_commit_result = res.duplicate(true)
	if not bool(res.get("ok", false)):
		_emit_sfx("menu_cancel"); _state = STATE_RESULT; _learned = false
		_set_message("Could not learn %s." % _move_name(_new_move_id)); _sync_visibility(); return
	var rm_id: int = int(res.get("replaced_move_id", 0))
	_learned = true; _replaced_slot = slot; _replaced_move_id = rm_id if rm_id > 0 else old_mid
	var ppm: int = maxi(1, int(_lookup_move(_new_move_id).get("pp", 10)))
	_known_moves[slot] = {"move_id": _new_move_id, "pp": ppm, "pp_max": ppm}
	_emit_sfx("level_up", "move_learned"); _state = STATE_RESULT
	_set_message(TextTokensRef.resolve(BattleTextRef.move_learn_replaced(_mon_label_tpl, _replaced_move_id, _new_move_id), _cache_dir))
	_sync_visibility()
func _confirm_skip_now() -> void:
	_learned = false; _replaced_slot = -1; _replaced_move_id = 0; _commit_result = {"ok": true, "skipped": true}
	_emit_sfx("menu_cancel", "move_skipped"); _state = STATE_RESULT
	_set_message(TextTokensRef.resolve(BattleTextRef.move_learn_skipped(_mon_label_tpl, _new_move_id), _cache_dir)); _sync_visibility()
func _finish_prompt() -> void:
	if _finished_emitted: return
	_finished_emitted = true; _state = STATE_DONE
	prompt_finished.emit({
		"uid": str(_pokemon.get("uid")) if _pokemon != null else "", "dex": int(_pokemon.get("dex")) if _pokemon != null else 0,
		"move_id": _new_move_id, "learned": _learned, "replaced_slot": _replaced_slot,
		"replaced_move_id": _replaced_move_id, "commit_result": _commit_result.duplicate(true),
	})
func _set_yes_no_index(idx: int) -> void:
	var nv: int = clampi(idx, 0, 1)
	if nv != _yes_no_idx: _yes_no_idx = nv; _yes_no_cursor.position = Vector2(7.0, 7.0 if nv == 0 else 21.0); _emit_sfx("menu_move")
func _on_yes_no_activated(idx: int) -> void:
	if not _yes_no_box.visible: return
	_yes_no_idx = clampi(idx, 0, 1)
	if _state == STATE_ASK_FORGET:
		if _yes_no_idx == 0: _emit_sfx("menu_select"); _enter_pick_slot()
		else: _emit_sfx("menu_cancel"); _enter_confirm_skip(STATE_ASK_FORGET)
	elif _state == STATE_CONFIRM_SKIP:
		if _yes_no_idx == 0: _confirm_skip_now()
		elif _skip_return_state == STATE_PICK_SLOT: _emit_sfx("menu_cancel"); _enter_pick_slot()
		else: _emit_sfx("menu_cancel"); _enter_ask_forget()
func _on_slot_row_hovered(idx: int) -> void:
	if _state == STATE_PICK_SLOT and idx >= 0 and idx < _row_buttons.size() and not _row_buttons[idx].disabled and idx != _slot_idx:
		_slot_idx = idx; _emit_sfx("menu_move"); _refresh_pick_selection()
func _on_slot_row_pressed(idx: int) -> void:
	if _state != STATE_PICK_SLOT or idx < 0 or idx >= _row_buttons.size() or _row_buttons[idx].disabled: return
	_slot_idx = idx
	if idx == 4: _emit_sfx("menu_cancel"); _enter_confirm_skip(STATE_PICK_SLOT)
	else: _commit_replace(idx)
func _move_slot_cursor(delta: int) -> void:
	for step in range(1, _row_buttons.size() + 1):
		var c: int = posmod(_slot_idx + delta * step, _row_buttons.size())
		if not _row_buttons[c].disabled: _slot_idx = c; _emit_sfx("menu_move"); _refresh_pick_selection(); return
func _advance_or_confirm() -> void:
	if _msg_page_idx < _msg_pages.size() - 1:
		_msg_page_idx += 1; _emit_sfx("menu_select"); _render_msg_page(); _sync_visibility(); return
	match _state:
		STATE_ASK_FORGET, STATE_CONFIRM_SKIP: _on_yes_no_activated(_yes_no_idx)
		STATE_PICK_SLOT: _on_slot_row_pressed(_slot_idx)
		STATE_RESULT: _emit_sfx("menu_select"); _finish_prompt()
func _handle_cancel() -> void:
	match _state:
		STATE_ASK_FORGET:
			if _msg_page_idx < _msg_pages.size() - 1: _advance_or_confirm()
			else: _emit_sfx("menu_cancel"); _enter_confirm_skip(STATE_ASK_FORGET)
		STATE_PICK_SLOT: _emit_sfx("menu_cancel"); _enter_confirm_skip(STATE_PICK_SLOT)
		STATE_CONFIRM_SKIP: _on_yes_no_activated(1)
		STATE_RESULT: _advance_or_confirm()
func _on_bottom_box_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if _state == STATE_RESULT or _msg_page_idx < _msg_pages.size() - 1:
			var vp := get_viewport(); if vp != null: vp.set_input_as_handled()
			_advance_or_confirm()
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _opened or _state == STATE_DONE or not (event is InputEventKey): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo or ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed: return
	var vp := get_viewport()
	match ke.keycode:
		KEY_UP, KEY_W:
			if vp != null: vp.set_input_as_handled()
			if _yes_no_box.visible: _set_yes_no_index(posmod(_yes_no_idx - 1, 2))
			elif _state == STATE_PICK_SLOT: _move_slot_cursor(-1)
		KEY_DOWN, KEY_S:
			if vp != null: vp.set_input_as_handled()
			if _yes_no_box.visible: _set_yes_no_index(posmod(_yes_no_idx + 1, 2))
			elif _state == STATE_PICK_SLOT: _move_slot_cursor(1)
		KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D:
			if vp != null: vp.set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			if vp != null: vp.set_input_as_handled()
			_advance_or_confirm()
		KEY_ESCAPE, KEY_X:
			if vp != null: vp.set_input_as_handled()
			_handle_cancel()
func get_state() -> Dictionary:
	var km: Array[int] = []
	for mv in _known_moves: km.append(int(mv.get("move_id", 0)))
	return {
		"state": _state, "slot_idx": _slot_idx, "yes_no_idx": _yes_no_idx,
		"yes_no_visible": _yes_no_box.visible if _yes_no_box != null else false,
		"new_move_id": _new_move_id, "learned": _learned, "replaced_slot": _replaced_slot,
		"replaced_move_id": _replaced_move_id, "message": _last_msg_text, "page_index": _msg_page_idx,
		"page_count": _msg_pages.size(), "mon_uid": str(_pokemon.get("uid")) if _pokemon != null else "",
		"mon_dex": int(_pokemon.get("dex")) if _pokemon != null else 0, "known_move_ids": km, "played_cues": _played_cues.duplicate(),
	}
func apply_preview_stage(stage: String) -> void:
	if not _opened or not _ui_built: return
	match stage.strip_edges().to_lower():
		"ask": _enter_ask_forget()
		"pick": _slot_idx = 1 if _known_moves.size() > 1 else 0; _enter_pick_slot()
		"skip_confirm": _slot_idx = 4; _enter_confirm_skip(STATE_PICK_SLOT)
		"replaced": _read_only_preview = true; _commit_replace(0)
		"skipped": _confirm_skip_now()
func setup_screenshot(path: String, frames: int = 10) -> void:
	_ss_mode = true; _ss_path = path; _ss_target = maxi(2, frames); _ss_frames = 0
	if not RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw): RenderingServer.frame_post_draw.connect(_on_frame_post_draw)
func _on_frame_post_draw() -> void:
	if not _ss_mode: return
	_ss_frames += 1
	if _ss_frames >= _ss_target: _ss_mode = false; save_viewport_screenshot(self, _ss_path, "MoveLearnPrompt")
