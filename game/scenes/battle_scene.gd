extends Control

## game/scenes/battle_scene.gd — Emerald 240x160 (x4 -> 960x640) Battle Screen (Item 127a / Decision 101)
## Coordinates cited from pret/pokeemerald (battle_anim_mons.c, battle_interface.c, battle_bg.c, battle_controller_player.c).

const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")

signal battle_finished(outcome: Dictionary)

const DISTORTION_OVERLAY_COLOR := Color(0.28, 0.14, 0.36, 0.28)
const GHOST_FOG_BASE_COLOR := Color(0.62, 0.58, 0.78, 0.85)
const GHOST_FOG_DURATION_SEC: float = 0.65
const GHOST_FOG_PREVIEW_ALPHA: float = 0.55

const OPP_FOOT_CENTER := Vector2i(176, 72); const PLAYER_FOOT_CENTER := Vector2i(72, 112); const HP_BAR_PIXELS := 48; const EXP_BAR_PIXELS := 64
const INK_DARK := Color8(66, 66, 66, 255); const INK_DISABLED := Color8(148, 148, 156, 255); const SHADOW_LIGHT := Color8(214, 206, 214, 255)
const SHADOW_HB := Color8(222, 214, 181, 255); const INK_WHITE := Color8(255, 255, 255, 255); const SHADOW_MSG := Color8(107, 90, 115, 255)
const MEGA_ARMED_BG := Color8(255, 231, 57, 255); const MEGA_ARMED_BORDER := Color8(173, 115, 24, 255); const MEGA_IDLE_FG := Color8(120, 116, 132, 255)

const BG_FALLBACK_COLORS: Dictionary = {
	"grass": Color(0.76, 0.93, 0.77), "long_grass": Color(0.64, 0.87, 0.63), "sand": Color(0.93, 0.88, 0.68),
	"underwater": Color(0.28, 0.48, 0.72), "water": Color(0.56, 0.82, 0.94), "pond": Color(0.58, 0.86, 0.82),
	"mountain": Color(0.84, 0.78, 0.68), "cave": Color(0.42, 0.38, 0.36), "building": Color(0.82, 0.84, 0.88),
	"plain": Color(0.86, 0.88, 0.86), "stadium_ghost": Color(0.76, 0.70, 0.86),
}
const STATUS_FALLBACK_RGB: Dictionary = {
	"PSN": Color8(198, 99, 198, 255), "TOX": Color8(198, 99, 198, 255), "PAR": Color8(189, 181, 24, 255),
	"SLP": Color8(165, 165, 140, 255), "FRZ": Color8(140, 181, 231, 255), "BRN": Color8(231, 115, 82, 255),
}
const FALLBACK_FORM_IDS: Dictionary = {
	421: 421, 716: 716, 10013: 351, 10014: 351, 10015: 351, 10017: 555, 10018: 648, 10025: 678,
	10026: 681, 10117: 658, 10120: 718, 10127: 746, 10136: 774, 10143: 778, 10178: 555, 10182: 845,
	10183: 845, 10185: 875, 10186: 876, 10187: 877, 10188: 888, 10189: 889, 10248: 902,
}

@onready var emerald_canvas: Control = $EmeraldCanvas
@onready var bg_layer: Control = $EmeraldCanvas/BackgroundLayer
@onready var distortion_overlay: ColorRect = $EmeraldCanvas/DistortionOverlay
@onready var enemy_sprite: TextureRect = $EmeraldCanvas/EnemySprite
@onready var ghost_fog_veil: ColorRect = $EmeraldCanvas/GhostFogVeil
@onready var player_sprite: TextureRect = $EmeraldCanvas/PlayerSprite
@onready var enemy_hb: Control = $EmeraldCanvas/EnemyHealthbox
@onready var player_hb: Control = $EmeraldCanvas/PlayerHealthbox
@onready var bottom_box: Control = $EmeraldCanvas/BottomBox
@onready var submenu_overlay: Panel = $SubmenuOverlay
@onready var dialogue_box: Control = $BattleDialogueBox

static var _sprite_bottom_cache: Dictionary = {}

var _ui: Dictionary = {}
var _main_buttons: Array[Button] = []
var _move_buttons: Array[Button] = []
var _party_buttons: Array[Button] = []
var _focus_buttons: Array[Button] = []
var _focus_index: int = -1
var _engine: RefCounted = null
var _db: Object = null
var _commit_ctx: Dictionary = {}
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _read_only_preview: bool = false
var _no_rom: bool = false
var _last_snapshot: Dictionary = {}
var _current_bg_id: String = "stadium_ghost"
var _mega_armed: bool = false
var _pending_bag: Dictionary = {}
var _outcome_committed: bool = false
var _finish_emitted: bool = false
var _active_dialogue_open: bool = false
var _ghost_fog_active: bool = false
var _ghost_fog_elapsed: float = 0.0
var _ghost_fog_hold_alpha: float = -1.0
var _screenshot_mode: bool = false
var _screenshot_path: String = ""
var _screenshot_target_frames: int = 10
var _screenshot_frames: int = 0
var _ui_built: bool = false
var _pending_demo_stage: String = ""
var _preview_overrides: Dictionary = {}

var bg_fallback: ColorRect; var bg_sky: TextureRect; var opp_platform: TextureRect; var player_platform: TextureRect
var msg_panel: Control; var msg_window: TextureRect; var main_menu: Control; var action_prompt: TextureRect
var action_cursor: TextureRect; var fight_menu: Control; var move_cursor: TextureRect
var pp_label: TextureRect; var pp_remaining: TextureRect; var move_type_label: TextureRect; var mega_line: Button

static func compute_battler_sprite_origin(is_player: bool, bottom_row: int) -> Vector2:
	var foot := PLAYER_FOOT_CENTER if is_player else OPP_FOOT_CENTER
	return Vector2(float(foot.x - 48), float(foot.y - (clampi(bottom_row, 0, 95) + 1)))

static func compute_hp_bar_metrics(hp: int, max_hp: int) -> Dictionary:
	var mhp := maxi(1, max_hp); var chp := clampi(hp, 0, mhp)
	var px := maxi(1, int((chp * HP_BAR_PIXELS) / mhp)) if chp > 0 else 0
	var tier := "green" if px > (HP_BAR_PIXELS * 50 / 100) else ("yellow" if px > (HP_BAR_PIXELS * 20 / 100) else ("red" if px > 0 else "empty"))
	return {"pixels": px, "tier": tier}

static func _measure_texture_bottom_row(tex: Texture2D) -> int:
	if tex == null: return 75
	var rid := tex.get_rid().get_id()
	if rid != 0 and _sprite_bottom_cache.has(rid): return int(_sprite_bottom_cache[rid])
	var img := tex.get_image()
	if img == null or img.is_empty(): return 75
	var bot := 75
	for y in range(img.get_height() - 1, -1, -1):
		var found := false
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.01: bot = y; found = true; break
		if found: break
	if rid != 0: _sprite_bottom_cache[rid] = bot
	return bot

func _ready() -> void:
	size = Vector2(960.0, 640.0); _build_ui_once(); _apply_static_emerald_chrome(); _configure_dialogue_box(); _release_stale_focus()
	if _engine != null:
		_refresh_from_engine(true)
		if not _pending_demo_stage.is_empty():
			var stg := _pending_demo_stage; _pending_demo_stage = ""; apply_demo_stage(stg)

func _mk_tex(parent: Node, n: String, r: Rect2, keep: bool = false, clip: bool = false, vis: bool = true) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = n; tr.position = r.position; tr.size = r.size; tr.visible = vis; tr.clip_contents = clip
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if keep: tr.stretch_mode = TextureRect.STRETCH_KEEP
	else: tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE
	parent.add_child(tr); return tr

func _mk_flat_btn(parent: Node, n: String, r: Rect2, cb: Callable, toggle: bool = false) -> Button:
	var b := Button.new()
	b.name = n; b.position = r.position; b.size = r.size; b.focus_mode = Control.FOCUS_NONE; b.flat = true; b.toggle_mode = toggle
	if toggle: b.toggled.connect(cb)
	else: b.pressed.connect(cb)
	b.mouse_entered.connect(_on_button_hovered.bind(b)); _mk_tex(b, "LabelTex", Rect2(Vector2.ZERO, r.size), true)
	parent.add_child(b); return b

func _mk_btn(txt: String, fsize: int = 12) -> Button:
	var b := Button.new()
	b.text = txt; b.focus_mode = Control.FOCUS_NONE; b.clip_text = true; b.add_theme_font_size_override("font_size", fsize)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.mouse_entered.connect(_on_button_hovered.bind(b)); return b


func _build_ui_once() -> void:
	if _ui_built or not is_node_ready() or bottom_box == null: return
	_ui_built = true
	bg_fallback = ColorRect.new(); bg_fallback.name = "BgFallback"; bg_fallback.size = Vector2(240, 112); bg_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_layer.add_child(bg_fallback)
	bg_sky = _mk_tex(bg_layer, "BgSky", Rect2(0, 0, 240, 112))
	opp_platform = _mk_tex(bg_layer, "OpponentPlatform", Rect2(112, 48, 128, 32))
	player_platform = _mk_tex(bg_layer, "PlayerPlatform", Rect2(0, 96, 128, 16))

	# Opponent & Player Emerald healthbox nodes (exact cited pokeemerald offsets on 240x160)
	for sp in [["BoxTex", Rect2(0,0,128,32), false, false, true], ["NameBox", Rect2(8,3,56,13), true, true, true], ["LevelBox", Rect2(64,3,24,13), true, false, true], ["HpLabelTex", Rect2(24,16,16,8), false, false, true], ["HpBar", Rect2(40,16,48,8), false, false, true], ["CaughtBallIcon", Rect2(14,16,8,8), false, false, false], ["StatusIcon", Rect2(4,16,24,8), false, false, false]]:
		_mk_tex(enemy_hb, str(sp[0]), sp[1] as Rect2, bool(sp[2]), bool(sp[3]), bool(sp[4]))
	for sp in [["BoxTex", Rect2(0,0,128,64), false, false, true], ["NameBox", Rect2(16,3,56,13), true, true, true], ["LevelBox", Rect2(72,3,24,13), true, false, true], ["HpLabelTex", Rect2(32,16,16,8), false, false, true], ["HpBar", Rect2(48,16,48,8), false, false, true], ["HpNumbers", Rect2(60,24,36,8), true, false, true], ["StatusIcon", Rect2(16,24,24,8), false, false, false], ["ExpBar", Rect2(32,32,64,8), false, false, true], ["WearinessBar", Rect2(32,37,64,3), false, false, true]]:
		_mk_tex(player_hb, str(sp[0]), sp[1] as Rect2, bool(sp[2]), bool(sp[3]), bool(sp[4]))
	# Bottom 240x48 panels: MessagePanel, MainMenu, FightMenu
	msg_panel = Control.new(); msg_panel.name = "MessagePanel"; msg_panel.size = Vector2(240, 48); msg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE; bottom_box.add_child(msg_panel)
	_mk_tex(msg_panel, "PanelTex", Rect2(0, 0, 240, 48)); msg_window = _mk_tex(msg_panel, "MsgWindow", Rect2(16, 8, 208, 32), true)
	main_menu = Control.new(); main_menu.name = "MainMenu"; main_menu.size = Vector2(240, 48); main_menu.visible = false; bottom_box.add_child(main_menu)
	_mk_tex(main_menu, "PanelTex", Rect2(0, 0, 240, 48)); action_prompt = _mk_tex(main_menu, "ActionPrompt", Rect2(14, 8, 104, 32), true)
	var am := Control.new(); am.name = "ActionMenu"; am.position = Vector2(136, 8); am.size = Vector2(96, 32); main_menu.add_child(am)
	for sp in [["FightButton", Rect2(0,0,48,16), _open_menu.bind("FIGHT")], ["BagButton", Rect2(56,0,40,16), _open_menu.bind("BAG")], ["PokemonButton", Rect2(0,16,56,16), _open_menu.bind("PARTY")], ["RunButton", Rect2(56,16,40,16), _on_run_pressed]]:
		_main_buttons.append(_mk_flat_btn(am, str(sp[0]), sp[1] as Rect2, sp[2] as Callable))
	action_cursor = _mk_tex(main_menu, "ActionCursor", Rect2(128, 8, 8, 16))
	fight_menu = Control.new(); fight_menu.name = "FightMenu"; fight_menu.size = Vector2(240, 48); fight_menu.visible = false; bottom_box.add_child(fight_menu)
	_mk_tex(fight_menu, "PanelTex", Rect2(0, 0, 240, 48))
	for i in range(4): _move_buttons.append(_mk_flat_btn(fight_menu, "MoveButton%d" % i, Rect2(float(16 + 72 * (i & 1)), float(8 + 16 * ((i >> 1) & 1)), 64, 16), _on_move_pressed.bind(i)))
	move_cursor = _mk_tex(fight_menu, "MoveCursor", Rect2(8, 8, 8, 16))
	pp_label = _mk_tex(fight_menu, "PpLabel", Rect2(168, 8, 32, 16), true); pp_remaining = _mk_tex(fight_menu, "PpRemaining", Rect2(200, 8, 32, 16), true)
	move_type_label = _mk_tex(fight_menu, "MoveTypeLabel", Rect2(168, 21, 64, 12), true)
	mega_line = _mk_flat_btn(fight_menu, "MegaLine", Rect2(166, 31, 68, 10), func(on: bool): _mega_armed = on; _render_mega_line(), true); mega_line.visible = false
	_ui["main_menu"] = main_menu; _ui["fight_menu"] = fight_menu; _ui["mega_btn"] = mega_line; _build_bag_party_overlays()


func _build_bag_party_overlays() -> void:
	var dm := MarginContainer.new(); dm.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["margin_left", "margin_top", "margin_right", "margin_bottom"]: dm.add_theme_constant_override(k, 14)
	submenu_overlay.add_child(dm)
	var bag_m := HBoxContainer.new(); bag_m.name = "BagMenu"; bag_m.visible = false; bag_m.add_theme_constant_override("separation", 10)
	var bscr := ScrollContainer.new(); bscr.focus_mode = Control.FOCUS_NONE; bscr.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bscr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bg := GridContainer.new(); bg.columns = 3; bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg.add_theme_constant_override("h_separation", 6); bg.add_theme_constant_override("v_separation", 4)
	bscr.add_child(bg); bag_m.add_child(bscr)
	var bs := VBoxContainer.new(); bs.custom_minimum_size = Vector2(180, 0); bs.add_theme_constant_override("separation", 6)
	var bcap := Label.new(); bcap.text = "Medicine: Unlimited"; bcap.size_flags_vertical = Control.SIZE_EXPAND_FILL; bcap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; bcap.add_theme_color_override("font_color", INK_DARK)
	var bback := _mk_btn("Back [Esc]", 13); bback.size_flags_vertical = 0; bback.custom_minimum_size = Vector2(0, 34); bback.pressed.connect(_on_back_pressed)
	bs.add_child(bcap); bs.add_child(bback); bag_m.add_child(bs); dm.add_child(bag_m)
	var party_m := HBoxContainer.new(); party_m.name = "PartyMenu"; party_m.visible = false; party_m.add_theme_constant_override("separation", 10)
	var pg := GridContainer.new(); pg.columns = 3; pg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pg.add_theme_constant_override("h_separation", 6); pg.add_theme_constant_override("v_separation", 6)
	for i in range(6):
		var pb := _mk_btn("—", 11); pb.name = "PartyButton%d" % i; pb.pressed.connect(_on_party_slot_pressed.bind(i))
		pg.add_child(pb); _party_buttons.append(pb)
	party_m.add_child(pg)
	var ps := VBoxContainer.new(); ps.custom_minimum_size = Vector2(160, 0); ps.add_theme_constant_override("separation", 6)
	var phint := Label.new(); phint.text = "Choose a Pokémon"; phint.size_flags_vertical = Control.SIZE_EXPAND_FILL; phint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; phint.add_theme_color_override("font_color", INK_DARK)
	var pback := _mk_btn("Back [Esc]", 13); pback.size_flags_vertical = 0; pback.custom_minimum_size = Vector2(0, 34); pback.pressed.connect(_on_party_back_pressed)
	ps.add_child(phint); ps.add_child(pback); party_m.add_child(ps); dm.add_child(party_m)
	_ui["bag_menu"] = bag_m; _ui["bag_grid"] = bg; _ui["bag_cap"] = bcap; _ui["bag_back"] = bback
	_ui["party_menu"] = party_m; _ui["party_hint"] = phint; _ui["party_back"] = pback


func _hud_tex(fname: String) -> Texture2D: return AssetDBRef.battle_ui_texture("hud/" + fname, _cache_dir, _no_rom)

func _make_solid_tex(w: int, h: int, fill: Color, border: Color = Color(0, 0, 0, 0)) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(fill)
	if border.a > 0.0:
		for x in range(w): img.set_pixel(x, 0, border); img.set_pixel(x, h - 1, border)
		for y in range(h): img.set_pixel(0, y, border); img.set_pixel(w - 1, y, border)
	return ImageTexture.create_from_image(img)

func _apply_static_emerald_chrome() -> void:
	if not _ui_built: return
	var t_msg := _hud_tex("textbox_msg.png"); var t_act := _hud_tex("textbox_action.png"); var t_mov := _hud_tex("textbox_moves.png")
	(msg_panel.get_node("PanelTex") as TextureRect).texture = t_msg if t_msg != null else _make_solid_tex(240, 48, Color8(107, 165, 165, 255), Color8(214, 74, 57, 255))
	(main_menu.get_node("PanelTex") as TextureRect).texture = t_act if t_act != null else _make_solid_tex(240, 48, Color8(248, 248, 248, 255), Color8(74, 66, 82, 255))
	(fight_menu.get_node("PanelTex") as TextureRect).texture = t_mov if t_mov != null else _make_solid_tex(240, 48, Color8(248, 248, 248, 255), Color8(74, 66, 82, 255))
	var t_cur := _hud_tex("cursor_arrow.png"); var cur_fb := EmeraldFontRef.render_text_texture("▶", INK_DARK, SHADOW_LIGHT, "normal", 8, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	action_cursor.texture = t_cur if t_cur != null else cur_fb; move_cursor.texture = action_cursor.texture
	var t_hbe := _hud_tex("hpbox_opponent.png"); var t_hbp := _hud_tex("hpbox_player.png"); var t_hpl := _hud_tex("hp_label.png"); var t_ball := _hud_tex("caught_ball.png")
	(enemy_hb.get_node("BoxTex") as TextureRect).texture = t_hbe if t_hbe != null else _make_solid_tex(102, 29, Color8(255, 255, 222, 255), INK_DARK)
	(player_hb.get_node("BoxTex") as TextureRect).texture = t_hbp if t_hbp != null else _make_solid_tex(104, 37, Color8(255, 255, 222, 255), INK_DARK)
	var hpl_t := t_hpl if t_hpl != null else EmeraldFontRef.render_text_texture("HP", Color8(231, 115, 82, 255), INK_DARK, "small", 16, 8, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	(enemy_hb.get_node("HpLabelTex") as TextureRect).texture = hpl_t; (player_hb.get_node("HpLabelTex") as TextureRect).texture = hpl_t
	(enemy_hb.get_node("CaughtBallIcon") as TextureRect).texture = t_ball if t_ball != null else _make_solid_tex(8, 8, Color8(214, 74, 57, 255), INK_DARK)
	pp_label.texture = EmeraldFontRef.render_text_texture("PP", INK_DARK, SHADOW_LIGHT, "normal", 32, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	_render_action_labels()

func _render_action_labels() -> void:
	var words := ["FIGHT", "BAG", "POKéMON", "RUN"]
	for i in range(mini(4, _main_buttons.size())):
		var b := _main_buttons[i]; var tr := b.get_node_or_null("LabelTex") as TextureRect
		if tr != null: tr.texture = EmeraldFontRef.render_text_texture(words[i], INK_DISABLED if b.disabled else INK_DARK, SHADOW_LIGHT, "normal", int(b.size.x), 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)


func _configure_dialogue_box() -> void:
	if dialogue_box == null:
		return
	if dialogue_box.has_method("set_battle_ui_cache"): dialogue_box.call("set_battle_ui_cache", _cache_dir, _no_rom)
	if dialogue_box.has_method("set_battle_mode"): dialogue_box.call("set_battle_mode", true)
	var bp := dialogue_box.get_node_or_null("BoxPanel") as Control
	if bp != null:
		bp.anchor_left = 0.0; bp.anchor_top = 0.0; bp.anchor_right = 0.0; bp.anchor_bottom = 0.0
		bp.offset_left = 0.0; bp.offset_top = 448.0; bp.offset_right = 960.0; bp.offset_bottom = 640.0
		bp.position = Vector2(0.0, 448.0); bp.size = Vector2(960.0, 192.0)
		bp.mouse_filter = Control.MOUSE_FILTER_STOP
		if not bp.gui_input.is_connected(_on_dialogue_panel_gui_input):
			bp.gui_input.connect(_on_dialogue_panel_gui_input)
	if dialogue_box.has_signal("advanced") and not dialogue_box.advanced.is_connected(_on_dialogue_advanced):
		dialogue_box.advanced.connect(_on_dialogue_advanced)
	if dialogue_box.has_signal("closed") and not dialogue_box.closed.is_connected(_on_dialogue_closed):
		dialogue_box.closed.connect(_on_dialogue_closed)
	if dialogue_box.has_signal("text_changed") and not dialogue_box.text_changed.is_connected(_on_dialogue_text_changed):
		dialogue_box.text_changed.connect(_on_dialogue_text_changed)


func _on_dialogue_text_changed(txt: String, is_last: bool) -> void:
	if msg_window != null:
		msg_window.texture = EmeraldFontRef.render_text_texture(txt + ("" if is_last else " ▼"), INK_WHITE, SHADOW_MSG, "normal", 208, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)


func get_layout_rects() -> Dictionary:
	return {
		"root": Rect2(Vector2.ZERO, size), "emerald_canvas": Rect2(emerald_canvas.position, emerald_canvas.size),
		"emerald_scale": emerald_canvas.scale, "enemy_healthbox": enemy_hb.get_rect(),
		"player_healthbox": player_hb.get_rect(), "enemy_sprite": enemy_sprite.get_rect(),
		"player_sprite": player_sprite.get_rect(), "bottom_box": bottom_box.get_rect(),
	}


func get_focus_index() -> int:
	return _focus_index


func get_focused_button() -> Button:
	if _focus_index >= 0 and _focus_index < _focus_buttons.size():
		var b := _focus_buttons[_focus_index]
		if b != null and is_instance_valid(b):
			return b
	return null


func get_submenus_state() -> Dictionary:
	var mb: Button = _ui.get("mega_btn") as Button
	var fb: Button = get_focused_button()
	return {
		"main_visible": bool((_ui.get("main_menu") as Control).visible) if _ui.has("main_menu") else false,
		"fight_visible": bool((_ui.get("fight_menu") as Control).visible) if _ui.has("fight_menu") else false,
		"bag_visible": bool((_ui.get("bag_menu") as Control).visible) if _ui.has("bag_menu") else false,
		"party_visible": bool((_ui.get("party_menu") as Control).visible) if _ui.has("party_menu") else false,
		"dialogue_open": bool(dialogue_box.call("is_open")) if dialogue_box != null else false,
		"focus_index": _focus_index,
		"focus_button_name": str(fb.name) if fb != null else "",
		"mega_visible": mb.visible if mb != null else false,
		"mega_enabled": (not mb.disabled) if mb != null else false,
		"mega_armed": _mega_armed,
		"ghost_fog_visible": ghost_fog_veil.visible if ghost_fog_veil != null else false,
		"ghost_fog_alpha": ghost_fog_veil.color.a if ghost_fog_veil != null else 0.0,
		"background_id": _current_bg_id,
		"distortion_visible": distortion_overlay.visible if distortion_overlay != null else false,
	}

func apply_zone_background(zone_id: String, in_distortion: bool = false, is_haunted_interior: bool = false) -> void:
	var bg_id := AssetDBRef.resolve_battle_background_id(zone_id, is_haunted_interior)
	_current_bg_id = bg_id
	if _ui_built:
		bg_fallback.color = BG_FALLBACK_COLORS.get(bg_id, BG_FALLBACK_COLORS["plain"]) as Color
		var sky_t := AssetDBRef.battle_ui_texture("bg/%s_sky.png" % bg_id, _cache_dir, _no_rom)
		var po_t := AssetDBRef.battle_ui_texture("bg/%s_platform_opp.png" % bg_id, _cache_dir, _no_rom)
		var pp_t := AssetDBRef.battle_ui_texture("bg/%s_platform_player.png" % bg_id, _cache_dir, _no_rom)
		if sky_t != null and po_t != null and pp_t != null:
			bg_sky.texture = sky_t; opp_platform.texture = po_t; player_platform.texture = pp_t
			opp_platform.visible = true; player_platform.visible = true
		else:
			bg_sky.texture = AssetDBRef.battle_ui_texture("bg/%s.png" % bg_id, _cache_dir, _no_rom)
			opp_platform.visible = false; player_platform.visible = false
	distortion_overlay.visible = in_distortion
	distortion_overlay.color = DISTORTION_OVERLAY_COLOR

func set_battle_cache_dir(cache_dir: String, no_rom: bool = false) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR; _no_rom = no_rom
	if is_node_ready(): _apply_static_emerald_chrome(); _configure_dialogue_box()

func start_with_engine(engine_obj: RefCounted, db_obj: Object = null, read_only_preview: bool = false, no_rom: bool = false, commit_ctx: Dictionary = {}) -> void:
	_engine = engine_obj; _db = db_obj; _read_only_preview = read_only_preview; _no_rom = no_rom
	_commit_ctx = commit_ctx.duplicate(true); _mega_armed = false; _pending_bag.clear()
	_outcome_committed = false; _finish_emitted = false; _ghost_fog_hold_alpha = -1.0
	_pending_demo_stage = ""
	if _engine != null and _engine.get("_cache_dir") != null and not str(_engine.get("_cache_dir")).is_empty():
		_cache_dir = str(_engine.get("_cache_dir"))
	if is_node_ready():
		_build_ui_once()
		_apply_static_emerald_chrome(); _configure_dialogue_box()
		_refresh_from_engine(true)

func start_demo_battle(db_obj: Object = null, demo_cfg: Dictionary = {}, read_only_preview: bool = false, no_rom: bool = false) -> Dictionary:
	if not ResourceLoader.exists("res://battle/battle_engine.gd"):
		push_error("BattleScene: res://battle/battle_engine.gd not found")
		return {"ok": false, "error": "missing battle_engine.gd"}
	var eng: RefCounted = load("res://battle/battle_engine.gd").new(null, _cache_dir)
	var start_res: Variant = eng.call("start_demo_battle", db_obj, demo_cfg, {"read_only_preview": read_only_preview, "no_rom": no_rom})
	start_with_engine(eng, db_obj, read_only_preview, no_rom)
	var stage := str(demo_cfg.get("stage", "")).strip_edges().to_lower()
	if not stage.is_empty():
		apply_demo_stage(stage)
	return start_res if start_res is Dictionary else {"ok": true}

func apply_demo_stage(stage: String) -> void:
	if _engine == null:
		return
	if not is_node_ready(): _pending_demo_stage = stage; return
	_build_ui_once()
	var st := stage.strip_edges().to_lower()
	_ghost_fog_hold_alpha = -1.0
	if st == "ghost_fog":
		_ghost_fog_active = false; _ghost_fog_hold_alpha = GHOST_FOG_PREVIEW_ALPHA
		_refresh_from_engine(false)
		ghost_fog_veil.visible = true
		ghost_fog_veil.color = Color(GHOST_FOG_BASE_COLOR.r, GHOST_FOG_BASE_COLOR.g, GHOST_FOG_BASE_COLOR.b, GHOST_FOG_PREVIEW_ALPHA)
		return
	_ghost_fog_active = false
	_ghost_fog_hold_alpha = -1.0
	if ghost_fog_veil != null:
		ghost_fog_veil.visible = false
	_drain_messages_silently()
	match st:
		"start": _engine.call("back_to_menu")
		"moves": _engine.call("open_submenu", "FIGHT")
		"message": _engine.call("submit_player_choice", "move 1")
		"bag": _engine.call("open_submenu", "BAG")
		"party": _engine.call("open_submenu", "PARTY")
		"catch": _prepare_catch_demo_stage(); return
		"end": _prepare_end_demo_stage(); return
		"mega": _engine.call("open_submenu", "FIGHT"); _mega_armed = true
	_refresh_from_engine(false)

func _drain_messages_silently() -> void:
	if dialogue_box != null and bool(dialogue_box.call("is_open")):
		_active_dialogue_open = false; dialogue_box.visible = false
	if _engine != null and _engine.has_method("acknowledge_messages"):
		_engine.call("acknowledge_messages")

func _prepare_catch_demo_stage() -> void:
	var ball_choice: String = "ball 4"
	for ev in (_engine.call("get_available_bag_items") as Array):
		if ev is Dictionary and str((ev as Dictionary).get("category", "")) == "ball" and bool((ev as Dictionary).get("usable", false)):
			ball_choice = str((ev as Dictionary).get("choice_prefix", "ball %d" % int((ev as Dictionary).get("item_id", 4))))
			break
	_engine.call("submit_player_choice", ball_choice)
	_refresh_from_engine(false)
	if dialogue_box != null and bool(dialogue_box.call("is_open")):
		var lines: Array = dialogue_box.call("get_all_lines") as Array
		var target_idx := mini(lines.size() - 1, 1)
		for idx in range(lines.size()):
			var ls := str(lines[idx])
			if ls.contains("Gotcha!") or ls.contains("broke free"):
				target_idx = idx
				break
		for _step in range(target_idx):
			if bool(dialogue_box.call("is_open")):
				dialogue_box.call("advance_or_close")

func _prepare_end_demo_stage() -> void:
	for _t in range(16):
		var snap := _get_snapshot()
		if bool(snap.get("ended", false)): break
		if str(snap.get("state", "")) == "FORCE_SWITCH":
			var sw := false
			for pv in (snap.get("party", []) as Array):
				if pv is Dictionary and bool((pv as Dictionary).get("can_switch_in", false)):
					_engine.call("submit_player_choice", str((pv as Dictionary).get("choice", "switch %d" % (int((pv as Dictionary).get("slot", 0)) + 1)))); sw = true; break
			if not sw: break
		else: _engine.call("submit_player_choice", "move 1")
	if not bool(_get_snapshot().get("ended", false)): _engine.call("submit_player_choice", "run")
	_commit_if_ended(); _refresh_from_engine(false)
	if dialogue_box != null and bool(dialogue_box.call("is_open")):
		var lines: Array = dialogue_box.call("get_all_lines") as Array
		for _step in range(maxi(0, lines.size() - 1)):
			if bool(dialogue_box.call("is_open")):
				dialogue_box.call("advance_or_close")

func _get_snapshot() -> Dictionary:
	if _engine == null or not _engine.has_method("get_ui_snapshot"): return {}
	var v: Variant = _engine.call("get_ui_snapshot")
	return v as Dictionary if v is Dictionary else {}

func _refresh_from_engine(trigger_ghost_intro: bool = false) -> void:
	if _engine == null or not is_node_ready(): return
	_build_ui_once()
	var snap := _get_snapshot()
	_last_snapshot = snap
	if snap.is_empty(): return
	var fd: Dictionary = snap.get("field", {}) if snap.get("field") is Dictionary else {}
	var zid := str(fd.get("zone", snap.get("zone", "cemetery")))
	apply_zone_background(zid, bool(fd.get("in_distortion_field", snap.get("in_distortion_field", false))), bool(fd.get("is_haunted_interior", snap.get("is_haunted_interior", false))))
	_render_healthbox(false, snap.get("enemy", {}) if snap.get("enemy") is Dictionary else {})
	_render_healthbox(true, snap.get("player", {}) if snap.get("player") is Dictionary else {})
	if trigger_ghost_intro and bool(snap.get("is_ghost_encounter", false)) and _ghost_fog_hold_alpha < 0.0:
		_ghost_fog_active = true; _ghost_fog_elapsed = 0.0; ghost_fog_veil.visible = true; ghost_fog_veil.color = GHOST_FOG_BASE_COLOR
	elif _ghost_fog_hold_alpha >= 0.0:
		ghost_fog_veil.visible = true; ghost_fog_veil.color = Color(GHOST_FOG_BASE_COLOR.r, GHOST_FOG_BASE_COLOR.g, GHOST_FOG_BASE_COLOR.b, _ghost_fog_hold_alpha)
	if bool(snap.get("ended", false)):
		_commit_if_ended(); snap = _get_snapshot(); _last_snapshot = snap
	var msgs: Array = snap.get("pending_messages", []) if snap.get("pending_messages") is Array else []
	var st := str(snap.get("state", "MENU"))
	if not msgs.is_empty() and (st == "INTRO" or st == "MESSAGE_QUEUE" or st == "ENDED"):
		_hide_menus(); msg_panel.visible = true; _active_dialogue_open = true; dialogue_box.call("open_lines", msgs); return
	if bool(dialogue_box.call("is_open")):
		_active_dialogue_open = false; dialogue_box.visible = false
	if st == "ENDED":
		_show_ended_dock(snap); _emit_finished_once(snap); return
	_render_dock(st, snap)


func _build_bar_texture(strip_name: String, total_px: int, filled_px: int, fallback_fill: Color) -> ImageTexture:
	var dst := Image.create(total_px, 8, false, Image.FORMAT_RGBA8); dst.fill(Color(0, 0, 0, 0))
	var strip_tex := _hud_tex(strip_name); var strip_img: Image = strip_tex.get_image() if strip_tex != null else null
	if strip_img != null and strip_img.get_width() >= 72 and strip_img.get_height() >= 8:
		for t in range(total_px / 8): dst.blit_rect(strip_img, Rect2i(clampi(filled_px - t * 8, 0, 8) * 8, 0, 8, 8), Vector2i(t * 8, 0))
		return ImageTexture.create_from_image(dst)
	for y in range(2, 6):
		for x in range(total_px): dst.set_pixel(x, y, fallback_fill if x < filled_px else Color8(66, 66, 74, 255))
	return ImageTexture.create_from_image(dst)

func _build_weariness_bar_texture(stamina: int, stamina_max: int) -> ImageTexture:
	var img := Image.create(EXP_BAR_PIXELS, 3, false, Image.FORMAT_RGBA8)
	var fill_top := Color8(255, 90, 57, 255) if stamina <= 15 else (Color8(255, 231, 57, 255) if stamina < 40 else Color8(115, 255, 173, 255))
	var fill_bot := Color8(173, 66, 74, 255) if stamina <= 15 else (Color8(206, 173, 8, 255) if stamina < 40 else Color8(90, 214, 132, 255))
	var filled := clampi(int(floor(float(maxi(0, stamina)) * float(EXP_BAR_PIXELS) / float(maxi(1, stamina_max)))), 0, EXP_BAR_PIXELS)
	for x in range(EXP_BAR_PIXELS):
		img.set_pixel(x, 0, Color8(57, 82, 66, 255))
		var tc := Color8(198, 189, 115, 255) if (x % 2 == 1) else Color8(82, 107, 99, 255)
		img.set_pixel(x, 1, fill_top if x < filled else tc); img.set_pixel(x, 2, fill_bot if x < filled else tc)
	return ImageTexture.create_from_image(img)

func _render_status_icon(tr: TextureRect, status_label: String) -> bool:
	var st := status_label.strip_edges().to_upper()
	if st.is_empty() or st == "NONE" or st == "FNT": tr.visible = false; return false
	var tex := _hud_tex("status_%s.png" % st.to_lower())
	if tex == null:
		var img := Image.create(24, 8, false, Image.FORMAT_RGBA8); img.fill(STATUS_FALLBACK_RGB.get(st, Color8(165, 165, 140, 255)) as Color)
		var txt := EmeraldFontRef.render_text_image(st, INK_WHITE, Color(0, 0, 0, 0), "small", 24, 8, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, true)
		img.blend_rect(txt, Rect2i(0, 0, mini(24, txt.get_width()), mini(8, txt.get_height())), Vector2i(0, 0))
		tex = ImageTexture.create_from_image(img)
	tr.texture = tex; tr.visible = true; return true

func _render_healthbox(is_player: bool, bd: Dictionary) -> void:
	var hb := player_hb if is_player else enemy_hb; var g := int(bd.get("gender", 0))
	var nm_full := _resolve_healthbox_name(bd) + ("♂" if g == 1 else ("♀" if g == 2 else ""))
	(hb.get_node("NameBox") as TextureRect).texture = EmeraldFontRef.render_text_texture(nm_full, INK_DARK, SHADOW_HB, "small", 0, 12, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom, true)
	(hb.get_node("LevelBox") as TextureRect).texture = EmeraldFontRef.render_text_texture("%s%d" % [EmeraldFontRef.LV_TOKEN, int(bd.get("level", 1))], INK_DARK, SHADOW_HB, "small", 24, 12, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
	var hp := maxi(0, int(bd.get("hp", 0))); var mhp := maxi(1, int(bd.get("max_hp", 1)))
	var hpm := compute_hp_bar_metrics(hp, mhp); var tier := str(hpm["tier"])
	var strip := "hp_bar_green.png" if tier == "green" else ("hp_bar_yellow.png" if tier == "yellow" else "hp_bar_red.png")
	var fb_col := Color8(90, 214, 132, 255) if tier == "green" else (Color8(255, 231, 57, 255) if tier == "yellow" else Color8(255, 90, 57, 255))
	(hb.get_node("HpBar") as TextureRect).texture = _build_bar_texture(strip, HP_BAR_PIXELS, int(hpm["pixels"]), fb_col)
	var has_status := _render_status_icon(hb.get_node("StatusIcon") as TextureRect, str(bd.get("status_label", "")))
	if not is_player:
		(hb.get_node("CaughtBallIcon") as TextureRect).visible = bool(_last_snapshot.get("is_wild", true)) and bool(bd.get("species_caught", false)) and not has_status
	else:
		(hb.get_node("HpNumbers") as TextureRect).texture = EmeraldFontRef.render_text_texture("%d/%d" % [hp, mhp], INK_DARK, SHADOW_HB, "small", 36, 8, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
		var exp_px := clampi(int(floor(clampf(float(bd.get("exp_ratio", 0.0)), 0.0, 1.0) * float(EXP_BAR_PIXELS))), 0, EXP_BAR_PIXELS)
		(hb.get_node("ExpBar") as TextureRect).texture = _build_bar_texture("exp_bar.png", EXP_BAR_PIXELS, exp_px, Color8(66, 206, 255, 255))
		(hb.get_node("WearinessBar") as TextureRect).texture = _build_weariness_bar_texture(int(bd.get("stamina", 100)), int(bd.get("stamina_max", 100)))
	var sp_rect := player_sprite if is_player else enemy_sprite
	sp_rect.visible = not (bool(bd.get("fainted", false)) or hp <= 0 or ((not is_player) and str(_last_snapshot.get("end_reason", "")) == "caught"))
	var tex := _load_battler_sprite(not is_player, bd)
	sp_rect.texture = tex; sp_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp_rect.self_modulate = Color.WHITE; sp_rect.size = Vector2(96.0, 96.0); sp_rect.scale = Vector2.ONE
	sp_rect.position = compute_battler_sprite_origin(is_player, _measure_texture_bottom_row(tex))
	if not is_player: ghost_fog_veil.position = sp_rect.position; ghost_fog_veil.size = sp_rect.size

func _resolve_name(bd: Dictionary) -> String:
	var nm := str(bd.get("name", "")).strip_edges()
	if not nm.is_empty(): return TextTokensRef.resolve(nm, _cache_dir)
	var tpl := str(bd.get("name_template", "")).strip_edges()
	if not tpl.is_empty(): return TextTokensRef.resolve(tpl, _cache_dir)
	var dex := int(bd.get("dex", 0))
	return TextTokensRef.resolve("{species:%d}" % dex, _cache_dir) if dex > 0 else "Pokémon"

func _resolve_healthbox_name(bd: Dictionary) -> String:
	var nm := _resolve_name(bd); return nm.substr(5).strip_edges() if nm.begins_with("Wild ") else nm


func _load_battler_sprite(is_front: bool, bd: Dictionary) -> Texture2D:
	var dex := int(bd.get("dex", bd.get("species_dex", 0)))
	var pid := int(bd.get("pokemon_id", dex))
	var form_str := str(bd.get("effective_form", ""))
	var is_shiny := bool(bd.get("is_shiny", false))
	var sp: Dictionary = bd.get("sprite", {}) if bd.get("sprite") is Dictionary else {}
	var tdex := int(sp.get("dex", dex)); var tform := str(sp.get("form", ""))
	if sp.is_empty():
		if FALLBACK_FORM_IDS.has(pid): tdex = int(FALLBACK_FORM_IDS[pid]); tform = ""
		elif form_str.begins_with("mega"): tform = form_str
		elif pid >= 10033 and pid <= 10090: tform = str(pid)
	if tdex <= 0: return null
	return AssetDBRef.sprite_front(tdex, is_shiny, tform, _cache_dir, _no_rom) if is_front else AssetDBRef.sprite_back(tdex, is_shiny, tform, _cache_dir, _no_rom)

func _hide_menus() -> void:
	msg_panel.visible = false; submenu_overlay.visible = false
	for k in ["main_menu", "fight_menu", "bag_menu", "party_menu"]:
		(_ui[k] as Control).visible = false


func _render_dock(st: String, snap: Dictionary) -> void:
	_hide_menus(); _focus_buttons.clear(); _release_stale_focus()
	if not _pending_bag.is_empty(): _render_party_menu(snap, false, true)
	elif st == "FIGHT": _render_fight_menu(snap)
	elif st == "BAG": _render_bag_menu(snap)
	elif st == "PARTY": _render_party_menu(snap, false, false)
	elif st == "FORCE_SWITCH": _render_party_menu(snap, true, false)
	else: _render_main_menu(snap)
	_focus_first_enabled()


func _render_main_menu(snap: Dictionary) -> void:
	main_menu.visible = true
	var pname := _resolve_healthbox_name(snap.get("player", {}) if snap.get("player") is Dictionary else {})
	action_prompt.texture = EmeraldFontRef.render_text_texture("What will\n%s do?" % pname, INK_WHITE, SHADOW_MSG, "normal", 104, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	for i in range(3): _main_buttons[i].disabled = false
	_main_buttons[3].disabled = not (bool(snap.get("is_wild", true)) and bool(snap.get("can_flee", true)))
	_render_action_labels(); _focus_buttons = _main_buttons.duplicate()


func _render_fight_menu(snap: Dictionary) -> void:
	fight_menu.visible = true
	var moves: Array = snap.get("moves", []) if snap.get("moves") is Array else []
	for i in range(4):
		var btn := _move_buttons[i]; var tr := btn.get_node("LabelTex") as TextureRect
		if i < moves.size() and moves[i] is Dictionary:
			var md: Dictionary = moves[i]
			var mname := TextTokensRef.resolve(str(md.get("name", md.get("name_template", "-"))), _cache_dir)
			btn.disabled = not bool(md.get("usable", (not bool(md.get("disabled", false))) and int(md.get("pp", 0)) > 0))
			var st_font := "small" if EmeraldFontRef.measure_text(mname, "normal", _cache_dir, _no_rom) > 64 else "normal"
			tr.texture = EmeraldFontRef.render_text_texture(mname, INK_DISABLED if btn.disabled else INK_DARK, SHADOW_LIGHT, st_font, 64, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
			_focus_buttons.append(btn)
		else:
			btn.disabled = true
			tr.texture = EmeraldFontRef.render_text_texture("-", INK_DISABLED, SHADOW_LIGHT, "normal", 64, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	var can_mega := bool(snap.get("can_mega_evo", false)) and bool(snap.get("has_keystone", false))
	mega_line.visible = can_mega; mega_line.disabled = not can_mega
	if not can_mega: _mega_armed = false
	mega_line.set_pressed_no_signal(_mega_armed); _render_mega_line()


func _render_mega_line() -> void:
	var tr := mega_line.get_node_or_null("LabelTex") as TextureRect
	if tr == null: return
	var txt_img := EmeraldFontRef.render_text_image("MEGA: press M", INK_DARK if _mega_armed else MEGA_IDLE_FG, SHADOW_LIGHT, "small", 66, 9, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	if _mega_armed:
		var pill := Image.create(68, 10, false, Image.FORMAT_RGBA8); pill.fill(MEGA_ARMED_BG)
		for x in range(68): pill.set_pixel(x, 0, MEGA_ARMED_BORDER); pill.set_pixel(x, 9, MEGA_ARMED_BORDER)
		for y in range(10): pill.set_pixel(0, y, MEGA_ARMED_BORDER); pill.set_pixel(67, y, MEGA_ARMED_BORDER)
		pill.blend_rect(txt_img, Rect2i(0, 0, mini(66, txt_img.get_width()), mini(8, txt_img.get_height())), Vector2i(1, 1))
		tr.texture = ImageTexture.create_from_image(pill)
	else: tr.texture = ImageTexture.create_from_image(txt_img)


func _refresh_selected_move_info() -> void:
	if not fight_menu.visible: return
	var moves: Array = _last_snapshot.get("moves", []) if _last_snapshot.get("moves") is Array else []
	var fb := get_focused_button(); var slot := maxi(0, _move_buttons.find(fb)) if fb != null else 0
	if slot < moves.size() and moves[slot] is Dictionary:
		var md: Dictionary = moves[slot]; var pp := int(md.get("pp", 0)); var mpp := int(md.get("max_pp", 0))
		pp_remaining.texture = EmeraldFontRef.render_text_texture("%d/%d" % [pp, mpp], Color8(214, 74, 57, 255) if pp <= 0 else INK_DARK, SHADOW_LIGHT, "normal", 32, 16, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
		move_type_label.texture = EmeraldFontRef.render_text_texture("TYPE/%s" % str(md.get("type", "normal")).strip_edges().to_upper(), INK_DARK, SHADOW_LIGHT, "small", 64, 12, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	else: pp_remaining.texture = null; move_type_label.texture = null


func _render_bag_menu(snap: Dictionary) -> void:
	submenu_overlay.visible = true
	(_ui["bag_menu"] as Control).visible = true
	var bg := _ui["bag_grid"] as GridContainer
	for ch in bg.get_children(): bg.remove_child(ch); ch.queue_free()
	var cap := int(snap.get("medicine_cap", -1))
	(_ui["bag_cap"] as Label).text = "Medicine: Unlimited" if cap < 0 else ("Balls only (0 Medicine)" if cap == 0 else ("Medicine: %d / %d" % [int(snap.get("medicine_used", 0)), cap]))
	var items: Array = snap.get("bag", []) if snap.get("bag") is Array else []
	if items.is_empty():
		var el := Label.new(); el.text = "No usable battle items in Bag."; el.add_theme_color_override("font_color", INK_DARK); bg.add_child(el)
	else:
		for iv in items:
			if not (iv is Dictionary): continue
			var it: Dictionary = iv; var iid := int(it.get("item_id", 0))
			var iname := TextTokensRef.resolve(str(it.get("name", it.get("name_template", "{item:%d}" % iid))), _cache_dir)
			var cat := str(it.get("category", "medicine"))
			var btn := _mk_btn("[%s] %s  x%d" % ["Ball" if cat == "ball" else "Med", iname, int(it.get("qty", 0))], 11)
			btn.name = "BagItem_%d" % iid; btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; btn.custom_minimum_size = Vector2(0, 28)
			btn.disabled = not bool(it.get("usable", int(it.get("qty", 0)) > 0))
			if btn.disabled and not str(it.get("reason", "")).is_empty(): btn.tooltip_text = str(it.get("reason", ""))
			btn.pressed.connect(_on_bag_item_pressed.bind(iid, iname, bool(it.get("needs_party_target", cat != "ball")), str(it.get("choice_prefix", ("ball %d" if cat == "ball" else "bag %d") % iid))))
			bg.add_child(btn); _focus_buttons.append(btn)
	_focus_buttons.append(_ui["bag_back"] as Button)

func _render_party_menu(snap: Dictionary, force_switch: bool, bag_target: bool) -> void:
	submenu_overlay.visible = true
	(_ui["party_menu"] as Control).visible = true
	var pback := _ui["party_back"] as Button; pback.visible = not force_switch; pback.disabled = force_switch
	(_ui["party_hint"] as Label).text = ("Use %s on which Pokémon?" % str(_pending_bag.get("name", ""))) if bag_target else ("Choose your next Pokémon" if force_switch else "Switch to which Pokémon?")
	var party: Array = snap.get("party", []) if snap.get("party") is Array else []
	for i in range(6):
		var btn := _party_buttons[i]
		if i < party.size() and party[i] is Dictionary:
			var pd: Dictionary = party[i]; var hp := int(pd.get("hp", 0)); var mhp := maxi(1, int(pd.get("max_hp", 1)))
			var tags: PackedStringArray = PackedStringArray()
			if bool(pd.get("is_active", false)): tags.append("Active")
			var st_l := str(pd.get("status_label", "")).strip_edges()
			if bool(pd.get("fainted", hp <= 0)): tags.append("FNT")
			elif not st_l.is_empty() and st_l != "NONE": tags.append(st_l)
			if bool(pd.get("is_exhausted", int(pd.get("stamina", 100)) <= 0)): tags.append("Exhausted")
			elif bool(pd.get("is_weary", int(pd.get("stamina", 100)) < 40)): tags.append("Weary")
			btn.text = "%s Lv.%d\nHP %d/%d%s" % [_resolve_name(pd), int(pd.get("level", 1)), hp, mhp, (" [%s]" % ", ".join(tags)) if not tags.is_empty() else ""]
			btn.disabled = false if bag_target else (not bool(pd.get("can_switch_in", false)))
			_focus_buttons.append(btn)
		else:
			btn.disabled = true; btn.text = "—"
	if not force_switch: _focus_buttons.append(pback)


func _show_ended_dock(snap: Dictionary) -> void:
	_hide_menus(); msg_panel.visible = true
	var r := str(snap.get("end_reason", ""))
	_on_dialogue_text_changed("Battle ended — Pokémon caught." if r == "caught" else ("Battle ended — got away safely." if r == "player_fled" else ("Battle ended — victory!" if int(snap.get("winner", -1)) == 0 else "Battle ended.")), true)
	_focus_buttons.clear(); _focus_index = -1

func _commit_if_ended() -> void:
	if _outcome_committed or _engine == null or not bool(_get_snapshot().get("ended", false)): return
	_outcome_committed = true
	if _engine.has_method("commit_outcome_to_db"):
		_engine.call("commit_outcome_to_db", null if _read_only_preview else _db, _commit_ctx)

func _emit_finished_once(snap: Dictionary) -> void:
	if _finish_emitted: return
	_finish_emitted = true
	battle_finished.emit({"ended": true, "winner": int(snap.get("winner", -1)), "end_reason": str(snap.get("end_reason", "")), "pending_move_learns": snap.get("pending_move_learns", []), "pending_evolutions": snap.get("pending_evolutions", [])})

func _open_menu(m: String) -> void:
	if _engine != null and not _active_dialogue_open:
		_mega_armed = false; _pending_bag.clear(); _engine.call("open_submenu", m); _refresh_from_engine(false)

func _on_run_pressed() -> void:
	if _engine != null and not _active_dialogue_open: _submit_choice("run")

func _on_move_pressed(slot_idx: int) -> void:
	if _engine != null and not _active_dialogue_open:
		var base_choice := "move %d" % (slot_idx + 1)
		var moves: Array = _last_snapshot.get("moves", []) if _last_snapshot.get("moves") is Array else []
		if slot_idx >= 0 and slot_idx < moves.size() and moves[slot_idx] is Dictionary:
			base_choice = str((moves[slot_idx] as Dictionary).get("choice", base_choice))
		var ch := "%s%s" % [base_choice, " mega" if _mega_armed else ""]; _mega_armed = false; _submit_choice(ch)

func _on_bag_item_pressed(iid: int, iname: String, needs_target: bool, prefix: String) -> void:
	if _engine == null or _active_dialogue_open: return
	var base_ch := prefix if prefix.contains(" ") else ("%s %d" % [prefix, iid])
	if not needs_target: _submit_choice(base_ch); return
	_pending_bag = {"id": iid, "name": iname, "prefix": base_ch}; _refresh_from_engine(false)

func _on_party_slot_pressed(slot_idx: int) -> void:
	if _engine == null or _active_dialogue_open: return
	if not _pending_bag.is_empty():
		var ch := "%s %d" % [str(_pending_bag["prefix"]), slot_idx + 1]
		_pending_bag.clear()
		var res := _submit_choice(ch)
		if not bool(res.get("ok", false)): (_ui["party_hint"] as Label).text = str(res.get("error", "Cannot use that item here."))
		return
	_submit_choice("switch %d" % (slot_idx + 1))

func _on_back_pressed() -> void:
	if _engine != null and not _active_dialogue_open:
		_mega_armed = false; _pending_bag.clear(); _engine.call("back_to_menu"); _refresh_from_engine(false)

func _on_party_back_pressed() -> void:
	if _engine == null or _active_dialogue_open: return
	if not _pending_bag.is_empty(): _pending_bag.clear(); _engine.call("open_submenu", "BAG"); _refresh_from_engine(false); return
	_on_back_pressed()

func _submit_choice(choice_str: String) -> Dictionary:
	if _engine == null: return {"ok": false}
	var res_v: Variant = _engine.call("submit_player_choice", choice_str)
	var res: Dictionary = res_v as Dictionary if res_v is Dictionary else {"ok": false}
	if bool(res.get("ok", false)) or not (res.get("messages", []) as Array).is_empty():
		_refresh_from_engine(false)
	return res

func _on_dialogue_panel_gui_input(event: InputEvent) -> void:
	if _active_dialogue_open and event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		dialogue_box.call("advance_or_close"); get_viewport().set_input_as_handled()

func _on_dialogue_advanced(_page_index: int) -> void:
	if _engine != null and _engine.has_method("advance_message"): _engine.call("advance_message")

func _on_dialogue_closed() -> void:
	_active_dialogue_open = false
	if _engine != null and _engine.has_method("acknowledge_messages"): _engine.call("acknowledge_messages")
	_refresh_from_engine(false)

func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null: owner.release_focus()

func _update_focus_visuals() -> void:
	var fb := get_focused_button()
	if main_menu.visible:
		var idx := maxi(0, _main_buttons.find(fb))
		action_cursor.position = Vector2(float(128 + 56 * (idx & 1)), float(8 + 16 * ((idx >> 1) & 1)))
	elif fight_menu.visible:
		var idx := maxi(0, _move_buttons.find(fb))
		move_cursor.position = Vector2(float(8 + 72 * (idx & 1)), float(8 + 16 * ((idx >> 1) & 1)))
		_refresh_selected_move_info()
	elif submenu_overlay.visible:
		for i in range(_focus_buttons.size()):
			var b := _focus_buttons[i]
			if b == null or not is_instance_valid(b): continue
			var sel := (i == _focus_index) and b.visible and not b.disabled
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.86, 0.86, 0.84) if b.disabled else (Color(0.24, 0.34, 0.52) if sel else Color(0.96, 0.96, 0.94))
			sb.border_color = Color(0.95, 0.78, 0.24) if sel else Color(0.45, 0.48, 0.56)
			sb.set_border_width_all(2 if sel else 1); sb.set_corner_radius_all(3)
			b.add_theme_stylebox_override("normal", sb); b.add_theme_stylebox_override("hover", sb); b.add_theme_stylebox_override("pressed", sb)
			b.add_theme_color_override("font_color", Color.WHITE if sel else INK_DARK)

func _on_button_hovered(btn: Button) -> void:
	if _active_dialogue_open or btn == null or not is_instance_valid(btn) or btn.disabled or not btn.visible:
		return
	var idx := _focus_buttons.find(btn)
	if idx >= 0 and idx != _focus_index:
		_focus_index = idx
		_update_focus_visuals()

func _focus_first_enabled() -> void:
	_focus_index = -1
	for i in range(_focus_buttons.size()):
		var b := _focus_buttons[i]
		if b != null and is_instance_valid(b) and b.visible and not b.disabled:
			_focus_index = i
			break
	_update_focus_visuals()

func _move_focus(step: int) -> void:
	if _focus_buttons.is_empty(): return
	var start := _focus_index if _focus_index >= 0 else 0
	for k in range(1, _focus_buttons.size() + 1):
		var idx := posmod(start + step * k, _focus_buttons.size())
		var b := _focus_buttons[idx]
		if b != null and is_instance_valid(b) and b.visible and not b.disabled:
			_focus_index = idx; _update_focus_visuals(); return

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _engine == null or not (event is InputEventKey): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo: return
	if _active_dialogue_open:
		if ke.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_W, KEY_A, KEY_S, KEY_D, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z, KEY_ESCAPE, KEY_X, KEY_M, KEY_1, KEY_2, KEY_3, KEY_4]:
			get_viewport().set_input_as_handled()
		return
	var party_vis := bool((_ui["party_menu"] as Control).visible)
	var cols := 3 if (party_vis or bool((_ui["bag_menu"] as Control).visible)) else 2
	match ke.keycode:
		KEY_RIGHT, KEY_D: _move_focus(1); get_viewport().set_input_as_handled()
		KEY_LEFT, KEY_A: _move_focus(-1); get_viewport().set_input_as_handled()
		KEY_DOWN, KEY_S: _move_focus(cols); get_viewport().set_input_as_handled()
		KEY_UP, KEY_W: _move_focus(-cols); get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			if _focus_index >= 0 and _focus_index < _focus_buttons.size():
				var b := _focus_buttons[_focus_index]
				if b != null and is_instance_valid(b) and b.visible and not b.disabled:
					if b.toggle_mode: b.button_pressed = not b.button_pressed
					else: b.pressed.emit()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE, KEY_X:
			if (_ui["fight_menu"] as Control).visible or (_ui["bag_menu"] as Control).visible: _on_back_pressed(); get_viewport().set_input_as_handled()
			elif party_vis and (_ui["party_back"] as Control).visible: _on_party_back_pressed(); get_viewport().set_input_as_handled()
		KEY_M:
			var mb := _ui["mega_btn"] as Button
			if (_ui["fight_menu"] as Control).visible and mb.visible and not mb.disabled:
				mb.button_pressed = not mb.button_pressed; _update_focus_visuals(); get_viewport().set_input_as_handled()
		KEY_1, KEY_2, KEY_3, KEY_4:
			var qi := int(ke.keycode - KEY_1)
			var btns := _main_buttons if (_ui["main_menu"] as Control).visible else (_move_buttons if (_ui["fight_menu"] as Control).visible else [])
			if qi < btns.size() and not btns[qi].disabled:
				var fidx := _focus_buttons.find(btns[qi])
				if fidx >= 0: _focus_index = fidx; _update_focus_visuals()
				btns[qi].pressed.emit(); get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if _ghost_fog_active and ghost_fog_veil != null:
		_ghost_fog_elapsed += delta
		var t := clampf(_ghost_fog_elapsed / GHOST_FOG_DURATION_SEC, 0.0, 1.0)
		ghost_fog_veil.color = Color(GHOST_FOG_BASE_COLOR.r, GHOST_FOG_BASE_COLOR.g, GHOST_FOG_BASE_COLOR.b, lerpf(GHOST_FOG_BASE_COLOR.a, 0.0, t))
		if t >= 1.0: _ghost_fog_active = false; ghost_fog_veil.visible = false

func setup_screenshot(path: String, frames: int = 10) -> void:
	_screenshot_mode = true; _screenshot_path = path; _screenshot_target_frames = maxi(2, frames); _screenshot_frames = 0
	if not RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
		RenderingServer.frame_post_draw.connect(_on_frame_post_draw)

func _on_frame_post_draw() -> void:
	if not _screenshot_mode: return
	_screenshot_frames += 1
	if _screenshot_frames < _screenshot_target_frames: return
	_screenshot_mode = false
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		printerr("[FAIL] Viewport texture returned empty image"); get_tree().quit(1); return
	var out_dir := _screenshot_path.get_base_dir()
	if not out_dir.is_empty(): DirAccess.make_dir_recursive_absolute(out_dir)
	var err := img.save_png(_screenshot_path)
	if err != OK:
		printerr("[FAIL] Failed to save screenshot to %s: %d" % [_screenshot_path, err]); get_tree().quit(1); return
	print("SCREENSHOT_SAVED %s" % _screenshot_path.get_file())
	get_tree().quit(0)
