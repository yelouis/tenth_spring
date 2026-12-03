extends Control

## game/scenes/battle_scene.gd — 960x640 Battle Screen Controller (Item 123 / Slice 15)
## Contract: docs/implementation_plan_battle_engine.md §6, §6a; docs/agent_execution_guide.md §3.3

const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")

signal battle_finished(outcome: Dictionary)

const ZONE_BG_COLORS: Dictionary = {
	"cemetery": Color(0.11, 0.12, 0.17, 1.0), "ruins": Color(0.20, 0.18, 0.16, 1.0),
	"hospital": Color(0.14, 0.19, 0.21, 1.0), "institutional": Color(0.17, 0.18, 0.23, 1.0),
	"retail": Color(0.22, 0.19, 0.15, 1.0), "downtown": Color(0.15, 0.17, 0.21, 1.0),
	"parkland": Color(0.13, 0.22, 0.16, 1.0), "wilds": Color(0.19, 0.21, 0.14, 1.0),
	"waterfront": Color(0.11, 0.18, 0.25, 1.0), "industrial": Color(0.19, 0.16, 0.18, 1.0),
	"residential": Color(0.16, 0.20, 0.18, 1.0),
}
const DISTORTION_OVERLAY_COLOR := Color(0.28, 0.14, 0.36, 0.28)
const GHOST_FOG_BASE_COLOR := Color(0.62, 0.58, 0.78, 0.85)
const GHOST_FOG_DURATION_SEC: float = 0.65
const GHOST_FOG_PREVIEW_ALPHA: float = 0.55

const STATUS_BADGE_COLORS: Dictionary = {
	"PAR": Color(0.95, 0.80, 0.22), "SLP": Color(0.64, 0.70, 0.82), "FRZ": Color(0.50, 0.84, 0.96),
	"BRN": Color(0.94, 0.44, 0.26), "PSN": Color(0.76, 0.44, 0.88), "TOX": Color(0.60, 0.24, 0.76),
}
const TYPE_ACCENT_COLORS: Dictionary = {
	"normal": Color(0.68, 0.68, 0.60), "fire": Color(0.92, 0.48, 0.22), "water": Color(0.36, 0.62, 0.94),
	"electric": Color(0.94, 0.82, 0.22), "grass": Color(0.42, 0.78, 0.34), "ice": Color(0.54, 0.84, 0.88),
	"fighting": Color(0.80, 0.30, 0.26), "poison": Color(0.70, 0.36, 0.76), "ground": Color(0.82, 0.68, 0.40),
	"flying": Color(0.62, 0.58, 0.92), "psychic": Color(0.94, 0.42, 0.60), "bug": Color(0.66, 0.74, 0.22),
	"rock": Color(0.72, 0.62, 0.34), "ghost": Color(0.50, 0.40, 0.72), "dragon": Color(0.46, 0.38, 0.90),
	"dark": Color(0.48, 0.40, 0.34), "steel": Color(0.68, 0.72, 0.80), "fairy": Color(0.90, 0.58, 0.74),
}
const FALLBACK_FORM_IDS: Dictionary = {
	421: 421, 716: 716, 10013: 351, 10014: 351, 10015: 351, 10017: 555, 10018: 648, 10025: 678,
	10026: 681, 10117: 658, 10120: 718, 10127: 746, 10136: 774, 10143: 778, 10178: 555, 10182: 845,
	10183: 845, 10185: 875, 10186: 876, 10187: 877, 10188: 888, 10189: 889, 10248: 902,
}

@onready var background_rect: ColorRect = $Background
@onready var distortion_overlay: ColorRect = $DistortionOverlay
@onready var top_pill: Panel = $TopPill
@onready var enemy_card: Panel = $EnemyCard
@onready var enemy_sprite: TextureRect = $EnemySprite
@onready var ghost_fog_veil: ColorRect = $GhostFogVeil
@onready var player_sprite: TextureRect = $PlayerSprite
@onready var player_card: Panel = $PlayerCard
@onready var bottom_dock: Panel = $BottomDock
@onready var dialogue_box: Control = $BattleDialogueBox

var _ui: Dictionary = {}
var _move_buttons: Array[Button] = []
var _party_buttons: Array[Button] = []
var _main_buttons: Array[Button] = []
var _engine: RefCounted = null
var _db: Object = null
var _commit_ctx: Dictionary = {}
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _read_only_preview: bool = false
var _no_rom: bool = false
var _last_snapshot: Dictionary = {}
var _mega_armed: bool = false
var _pending_bag: Dictionary = {}
var _outcome_committed: bool = false
var _finish_emitted: bool = false
var _active_dialogue_open: bool = false
var _ghost_fog_active: bool = false
var _ghost_fog_elapsed: float = 0.0
var _ghost_fog_hold_alpha: float = -1.0
var _focus_buttons: Array[Button] = []
var _focus_index: int = -1
var _screenshot_mode: bool = false
var _screenshot_path: String = ""
var _screenshot_target_frames: int = 10
var _screenshot_frames: int = 0
var _asset_db_supports_no_rom: int = -1
var _ui_built: bool = false

static func get_zone_background_color(zone_id: String) -> Color:
	var key := zone_id.strip_edges().to_lower()
	return (ZONE_BG_COLORS[key] as Color) if ZONE_BG_COLORS.has(key) else (ZONE_BG_COLORS["cemetery"] as Color)

func _ready() -> void:
	size = Vector2(960.0, 640.0)
	_build_ui_once()
	enemy_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	enemy_sprite.self_modulate = Color.WHITE
	player_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	player_sprite.self_modulate = Color.WHITE
	distortion_overlay.color = DISTORTION_OVERLAY_COLOR
	ghost_fog_veil.color = GHOST_FOG_BASE_COLOR
	_configure_dialogue_box()
	_release_stale_focus()
	if _engine != null:
		_refresh_from_engine(true)

func _mk_lbl(txt: String, fsize: int, col: Color, expand_h: bool = false, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.clip_text = expand_h
	if expand_h:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l

func _mk_bar(height: float, fill_col: Color) -> Array:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0.0, height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.14, 0.16, 0.22)
	bg.border_color = Color(0.36, 0.42, 0.52, 0.9)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return [bar, fill]

func _mk_btn(txt: String, fsize: int = 13, expand_both: bool = true) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fsize)
	b.clip_text = true
	if expand_both:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.mouse_entered.connect(_on_button_hovered.bind(b))
	return b


func _make_btn_style(selected: bool, armed: bool = false, is_disabled: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if is_disabled:
		sb.bg_color = Color(0.09, 0.11, 0.16, 0.72)
		sb.border_color = Color(0.24, 0.28, 0.36, 0.65)
		sb.set_border_width_all(1)
	elif selected:
		sb.bg_color = Color(0.32, 0.25, 0.14, 1.0) if armed else Color(0.22, 0.28, 0.40, 1.0)
		sb.border_color = Color(0.98, 0.86, 0.42, 1.0)
		sb.set_border_width_all(2)
	else:
		sb.bg_color = Color(0.24, 0.19, 0.11, 0.96) if armed else Color(0.12, 0.15, 0.22, 0.96)
		sb.border_color = Color(0.86, 0.70, 0.30, 0.92) if armed else Color(0.36, 0.42, 0.54, 0.85)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	return sb


func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null:
			owner.release_focus()

func _mk_margin(parent_ctrl: Control, l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	parent_ctrl.add_child(m)
	return m

func _build_card(panel: Panel, prefix: String, is_player: bool) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3 if is_player else 5)
	_mk_margin(panel, 12, 7 if is_player else 8, 12, 7 if is_player else 8).add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var name_l := _mk_lbl("", 16, Color(0.97, 0.97, 0.99), true)
	var st_l := _mk_lbl("", 11, Color(0.06, 0.08, 0.12), false, HORIZONTAL_ALIGNMENT_CENTER)
	st_l.custom_minimum_size = Vector2(36, 18)
	st_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	st_l.visible = false
	var lv_l := _mk_lbl("Lv. 5", 14, Color(0.96, 0.86, 0.56))
	for n in [name_l, st_l, lv_l]: top.add_child(n)
	v.add_child(top)
	var hp_r := HBoxContainer.new()
	hp_r.add_theme_constant_override("separation", 8)
	hp_r.add_child(_mk_lbl("HP", 12, Color(0.95, 0.82, 0.36)))
	var hp_pair := _mk_bar(12.0 if is_player else 14.0, Color(0.24, 0.80, 0.42))
	hp_r.add_child(hp_pair[0])
	v.add_child(hp_r)
	_ui[prefix + "_name"] = name_l
	_ui[prefix + "_status"] = st_l
	_ui[prefix + "_level"] = lv_l
	_ui[prefix + "_hp_bar"] = hp_pair[0]
	_ui[prefix + "_hp_style"] = hp_pair[1]
	if not is_player:
		var sub_l := _mk_lbl("", 12, Color(0.74, 0.80, 0.90), true)
		v.add_child(sub_l)
		_ui["e_sub"] = sub_l
		return
	var num_r := HBoxContainer.new()
	var wary_l := _mk_lbl("", 11, Color(0.96, 0.68, 0.24))
	var hp_num := _mk_lbl("HP 0 / 0", 12, Color(0.92, 0.95, 0.98), true, HORIZONTAL_ALIGNMENT_RIGHT)
	num_r.add_child(wary_l); num_r.add_child(hp_num)
	v.add_child(num_r)
	var st_r := HBoxContainer.new()
	st_r.add_theme_constant_override("separation", 6)
	var stag := _mk_lbl("Stamina", 11, Color(0.62, 0.84, 0.92)); stag.custom_minimum_size = Vector2(52, 0)
	var sbar := _mk_bar(10.0, Color(0.26, 0.76, 0.86))
	var sval := _mk_lbl("100/100", 11, Color(0.76, 0.86, 0.94), false, HORIZONTAL_ALIGNMENT_RIGHT); sval.custom_minimum_size = Vector2(50, 0)
	for n in [stag, sbar[0], sval]: st_r.add_child(n)
	v.add_child(st_r)
	var ex_r := HBoxContainer.new()
	ex_r.add_theme_constant_override("separation", 6)
	var etag := _mk_lbl("EXP", 11, Color(0.62, 0.78, 0.98)); etag.custom_minimum_size = Vector2(52, 0)
	var xbar := _mk_bar(8.0, Color(0.30, 0.62, 0.96))
	ex_r.add_child(etag); ex_r.add_child(xbar[0])
	v.add_child(ex_r)
	_ui["p_weary"] = wary_l; _ui["p_hp_nums"] = hp_num
	_ui["p_stam_bar"] = sbar[0]; _ui["p_stam_style"] = sbar[1]; _ui["p_stam_val"] = sval
	_ui["p_exp_bar"] = xbar[0]

func _build_ui_once() -> void:
	if _ui_built:
		return
	_ui_built = true
	var pl := _mk_lbl("", 13, Color(0.92, 0.94, 0.98), true, HORIZONTAL_ALIGNMENT_CENTER)
	pl.set_anchors_preset(Control.PRESET_FULL_RECT)
	pl.offset_left = 12.0; pl.offset_right = -12.0
	pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_pill.add_child(pl)
	_ui["pill"] = pl
	_build_card(enemy_card, "e", false)
	_build_card(player_card, "p", true)

	var dm := _mk_margin(bottom_dock, 12, 10, 12, 10)
	var main_m := HBoxContainer.new(); main_m.name = "MainMenu"; main_m.add_theme_constant_override("separation", 12)
	var pv := VBoxContainer.new(); pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pr := _mk_lbl("What will you do?", 16, Color(0.96, 0.97, 0.99))
	pr.size_flags_vertical = Control.SIZE_EXPAND_FILL; pr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(pr); pv.add_child(_mk_lbl("Arrows/WASD: Navigate  •  Enter/Space/Z: Select  •  Esc/X: Back", 11, Color(0.64, 0.72, 0.84)))
	main_m.add_child(pv)
	var ag := GridContainer.new(); ag.columns = 2; ag.custom_minimum_size = Vector2(380, 0)
	ag.add_theme_constant_override("h_separation", 8); ag.add_theme_constant_override("v_separation", 8)
	var b_defs := [["FightButton", "Fight", _open_menu.bind("FIGHT")], ["BagButton", "Bag", _open_menu.bind("BAG")], ["PokemonButton", "Pokémon", _open_menu.bind("PARTY")], ["RunButton", "Run", _on_run_pressed]]
	for bd in b_defs:
		var b := _mk_btn(str(bd[1]), 15); b.name = str(bd[0]); b.pressed.connect(bd[2])
		ag.add_child(b); _main_buttons.append(b)
	main_m.add_child(ag); dm.add_child(main_m)

	var fight_m := HBoxContainer.new(); fight_m.name = "FightMenu"; fight_m.visible = false; fight_m.add_theme_constant_override("separation", 10)
	var mg := GridContainer.new(); mg.columns = 2; mg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mg.add_theme_constant_override("h_separation", 8); mg.add_theme_constant_override("v_separation", 8)
	for i in range(4):
		var mb := _mk_btn("—", 13); mb.name = "MoveButton%d" % i; mb.pressed.connect(_on_move_pressed.bind(i))
		mg.add_child(mb); _move_buttons.append(mb)
	fight_m.add_child(mg)
	var fs := VBoxContainer.new(); fs.custom_minimum_size = Vector2(180, 0); fs.add_theme_constant_override("separation", 8)
	var mega_b := _mk_btn("Mega: OFF [M]", 13); mega_b.name = "MegaButton"; mega_b.toggle_mode = true; mega_b.visible = false
	mega_b.toggled.connect(func(on: bool): _mega_armed = on; _update_mega_btn())
	var fback := _mk_btn("Back [Esc]", 13); fback.pressed.connect(_on_back_pressed)
	fs.add_child(mega_b); fs.add_child(fback); fight_m.add_child(fs); dm.add_child(fight_m)

	var bag_m := HBoxContainer.new(); bag_m.name = "BagMenu"; bag_m.visible = false; bag_m.add_theme_constant_override("separation", 10)
	var bscr := ScrollContainer.new(); bscr.focus_mode = Control.FOCUS_NONE; bscr.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bscr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bg := GridContainer.new(); bg.columns = 3; bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg.add_theme_constant_override("h_separation", 6); bg.add_theme_constant_override("v_separation", 4)
	bscr.add_child(bg); bag_m.add_child(bscr)
	var bs := VBoxContainer.new(); bs.custom_minimum_size = Vector2(180, 0); bs.add_theme_constant_override("separation", 6)
	var bcap := _mk_lbl("Medicine: Unlimited", 12, Color(0.78, 0.85, 0.95)); bcap.size_flags_vertical = Control.SIZE_EXPAND_FILL; bcap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bback := _mk_btn("Back [Esc]", 13, false); bback.custom_minimum_size = Vector2(0, 34); bback.pressed.connect(_on_back_pressed)
	bs.add_child(bcap); bs.add_child(bback); bag_m.add_child(bs); dm.add_child(bag_m)

	var party_m := HBoxContainer.new(); party_m.name = "PartyMenu"; party_m.visible = false; party_m.add_theme_constant_override("separation", 10)
	var pg := GridContainer.new(); pg.columns = 3; pg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pg.add_theme_constant_override("h_separation", 6); pg.add_theme_constant_override("v_separation", 6)
	for i in range(6):
		var pb := _mk_btn("—", 11); pb.name = "PartyButton%d" % i; pb.pressed.connect(_on_party_slot_pressed.bind(i))
		pg.add_child(pb); _party_buttons.append(pb)
	party_m.add_child(pg)
	var ps := VBoxContainer.new(); ps.custom_minimum_size = Vector2(160, 0); ps.add_theme_constant_override("separation", 6)
	var phint := _mk_lbl("Choose a Pokémon", 12, Color(0.84, 0.89, 0.96)); phint.size_flags_vertical = Control.SIZE_EXPAND_FILL; phint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var pback := _mk_btn("Back [Esc]", 13, false); pback.custom_minimum_size = Vector2(0, 34); pback.pressed.connect(_on_party_back_pressed)
	ps.add_child(phint); ps.add_child(pback); party_m.add_child(ps); dm.add_child(party_m)

	_ui["main_menu"] = main_m; _ui["prompt"] = pr; _ui["fight_menu"] = fight_m; _ui["mega_btn"] = mega_b; _ui["fight_back"] = fback
	_ui["bag_menu"] = bag_m; _ui["bag_grid"] = bg; _ui["bag_cap"] = bcap; _ui["bag_back"] = bback
	_ui["party_menu"] = party_m; _ui["party_hint"] = phint; _ui["party_back"] = pback

func _configure_dialogue_box() -> void:
	if dialogue_box == null:
		return
	var bp := dialogue_box.get_node_or_null("BoxPanel") as Control
	if bp != null:
		bp.anchor_left = 0.0; bp.anchor_top = 0.0; bp.anchor_right = 0.0; bp.anchor_bottom = 0.0
		bp.offset_left = 24.0; bp.offset_top = 508.0; bp.offset_right = 936.0; bp.offset_bottom = 624.0
		bp.position = Vector2(24.0, 508.0); bp.size = Vector2(912.0, 116.0)
		bp.mouse_filter = Control.MOUSE_FILTER_STOP
		if not bp.gui_input.is_connected(_on_dialogue_panel_gui_input):
			bp.gui_input.connect(_on_dialogue_panel_gui_input)
	if dialogue_box.has_signal("advanced") and not dialogue_box.advanced.is_connected(_on_dialogue_advanced):
		dialogue_box.advanced.connect(_on_dialogue_advanced)
	if dialogue_box.has_signal("closed") and not dialogue_box.closed.is_connected(_on_dialogue_closed):
		dialogue_box.closed.connect(_on_dialogue_closed)

func get_layout_rects() -> Dictionary:
	var bp := dialogue_box.get_node_or_null("BoxPanel") as Control if dialogue_box != null else null
	return {
		"root": Rect2(Vector2.ZERO, size), "top_pill": top_pill.get_rect(),
		"enemy_card": enemy_card.get_rect(), "enemy_sprite": enemy_sprite.get_rect(),
		"player_sprite": player_sprite.get_rect(), "player_card": player_card.get_rect(),
		"bottom_dock": bottom_dock.get_rect(), "dialogue_box": bp.get_rect() if bp != null else Rect2(),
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
		"bg_color": background_rect.color if background_rect != null else Color.BLACK,
		"distortion_visible": distortion_overlay.visible if distortion_overlay != null else false,
	}

func apply_zone_background(zone_id: String, in_distortion: bool = false) -> void:
	background_rect.color = get_zone_background_color(zone_id)
	distortion_overlay.visible = in_distortion
	distortion_overlay.color = DISTORTION_OVERLAY_COLOR

func start_with_engine(engine_obj: RefCounted, db_obj: Object = null, read_only_preview: bool = false, no_rom: bool = false, commit_ctx: Dictionary = {}) -> void:
	_engine = engine_obj; _db = db_obj; _read_only_preview = read_only_preview; _no_rom = no_rom
	_commit_ctx = commit_ctx.duplicate(true); _mega_armed = false; _pending_bag.clear()
	_outcome_committed = false; _finish_emitted = false; _ghost_fog_hold_alpha = -1.0
	if _engine != null and _engine.get("cache_dir") != null and not str(_engine.get("cache_dir")).is_empty():
		_cache_dir = str(_engine.get("cache_dir"))
	if is_inside_tree():
		_build_ui_once()
		_refresh_from_engine(true)

func start_demo_battle(db_obj: Object = null, demo_cfg: Dictionary = {}, read_only_preview: bool = false, no_rom: bool = false) -> Dictionary:
	if not ResourceLoader.exists("res://battle/battle_engine.gd"):
		push_error("BattleScene: res://battle/battle_engine.gd not found")
		return {"ok": false, "error": "missing battle_engine.gd"}
	var eng: RefCounted = load("res://battle/battle_engine.gd").new()
	var start_res: Variant = eng.call("start_demo_battle", db_obj, demo_cfg, {"read_only_preview": read_only_preview, "no_rom": no_rom})
	start_with_engine(eng, db_obj, read_only_preview, no_rom)
	var stage := str(demo_cfg.get("stage", "")).strip_edges().to_lower()
	if not stage.is_empty():
		apply_demo_stage(stage)
	return start_res if start_res is Dictionary else {"ok": true}

func apply_demo_stage(stage: String) -> void:
	if _engine == null:
		return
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
		"mega":
			var sm := _get_snapshot()
			if bool(sm.get("can_mega_evo", false)) and bool(sm.get("has_keystone", false)): _engine.call("submit_player_choice", "move 1 mega")
			else: _engine.call("open_submenu", "FIGHT")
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
	if _engine == null: return
	_build_ui_once()
	var snap := _get_snapshot()
	_last_snapshot = snap
	if snap.is_empty(): return
	var fd: Dictionary = snap.get("field", {}) if snap.get("field") is Dictionary else {}
	var zid := str(fd.get("zone", snap.get("zone", "cemetery")))
	apply_zone_background(zid, bool(fd.get("in_distortion_field", snap.get("in_distortion_field", false))))
	var ptxt := str(fd.get("pill_text", "")).strip_edges()
	(_ui["pill"] as Label).text = TextTokensRef.resolve(ptxt if not ptxt.is_empty() else ("Field: %s" % zid.capitalize()), _cache_dir)
	_render_card(false, snap.get("enemy", {}) if snap.get("enemy") is Dictionary else {})
	_render_card(true, snap.get("player", {}) if snap.get("player") is Dictionary else {})
	if trigger_ghost_intro and bool(snap.get("is_ghost_encounter", false)) and _ghost_fog_hold_alpha < 0.0:
		_ghost_fog_active = true; _ghost_fog_elapsed = 0.0; ghost_fog_veil.visible = true; ghost_fog_veil.color = GHOST_FOG_BASE_COLOR
	elif _ghost_fog_hold_alpha >= 0.0:
		ghost_fog_veil.visible = true; ghost_fog_veil.color = Color(GHOST_FOG_BASE_COLOR.r, GHOST_FOG_BASE_COLOR.g, GHOST_FOG_BASE_COLOR.b, _ghost_fog_hold_alpha)
	if bool(snap.get("ended", false)):
		_commit_if_ended(); snap = _get_snapshot(); _last_snapshot = snap
	var msgs: Array = snap.get("pending_messages", []) if snap.get("pending_messages") is Array else []
	var st := str(snap.get("state", "MENU"))
	if not msgs.is_empty() and (st == "INTRO" or st == "MESSAGE_QUEUE" or st == "ENDED"):
		_hide_menus(); _active_dialogue_open = true; dialogue_box.call("open_lines", msgs); return
	if bool(dialogue_box.call("is_open")):
		_active_dialogue_open = false; dialogue_box.visible = false
	if st == "ENDED":
		_show_ended_dock(snap); _emit_finished_once(snap); return
	_render_dock(st, snap)

func _render_card(is_player: bool, bd: Dictionary) -> void:
	var p := "p" if is_player else "e"
	(_ui[p + "_name"] as Label).text = _resolve_name(bd)
	(_ui[p + "_level"] as Label).text = "Lv. %d" % int(bd.get("level", 1))
	_apply_status_badge(_ui[p + "_status"] as Label, str(bd.get("status_label", "")))
	var hp := maxi(0, int(bd.get("hp", 0))); var mhp := maxi(1, int(bd.get("max_hp", 1)))
	var hp_bar := _ui[p + "_hp_bar"] as ProgressBar
	hp_bar.max_value = float(mhp); hp_bar.value = float(hp)
	var ratio := clampf(float(hp) / float(mhp), 0.0, 1.0)
	(_ui[p + "_hp_style"] as StyleBoxFlat).bg_color = Color(0.24, 0.80, 0.42) if ratio > 0.50 else (Color(0.92, 0.78, 0.22) if ratio > 0.20 else Color(0.88, 0.28, 0.26))
	var sp_rect := player_sprite if is_player else enemy_sprite
	var is_hidden_sprite := bool(bd.get("fainted", false)) or hp <= 0 or ((not is_player) and str(_last_snapshot.get("end_reason", "")) == "caught")
	sp_rect.visible = not is_hidden_sprite
	sp_rect.texture = _load_battler_sprite(not is_player, bd)
	sp_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; sp_rect.self_modulate = Color.WHITE
	if not is_player:
		var tparts: PackedStringArray = PackedStringArray()
		for tv in (bd.get("types", []) if bd.get("types") is Array else []):
			if not str(tv).strip_edges().is_empty(): tparts.append(str(tv).strip_edges().capitalize())
		var pfx := "Wild" if bool(_last_snapshot.get("is_wild", true)) else "Foe"
		(_ui["e_sub"] as Label).text = ("%s  •  %s" % [pfx, " / ".join(tparts)]) if not tparts.is_empty() else pfx
		return
	(_ui["p_hp_nums"] as Label).text = "HP %d / %d" % [hp, mhp]
	var stam := maxi(0, int(bd.get("stamina", 100))); var smax := maxi(1, int(bd.get("stamina_max", 100)))
	var sbar := _ui["p_stam_bar"] as ProgressBar; sbar.max_value = float(smax); sbar.value = float(stam)
	(_ui["p_stam_val"] as Label).text = "%d/%d" % [stam, smax]
	var weary := bool(bd.get("is_weary", stam < 40))
	(_ui["p_stam_style"] as StyleBoxFlat).bg_color = Color(0.86, 0.26, 0.26) if stam <= 0 else (Color(0.94, 0.66, 0.22) if weary else Color(0.26, 0.76, 0.86))
	(_ui["p_weary"] as Label).text = "EXHAUSTED" if stam <= 0 else ("WEARY (-1 Spe)" if weary else "")
	var xbar := _ui["p_exp_bar"] as ProgressBar; xbar.max_value = 100.0; xbar.value = clampf(float(bd.get("exp_ratio", 0.0)), 0.0, 1.0) * 100.0

func _resolve_name(bd: Dictionary) -> String:
	var nm := str(bd.get("name", "")).strip_edges()
	if not nm.is_empty(): return TextTokensRef.resolve(nm, _cache_dir)
	var tpl := str(bd.get("name_template", "")).strip_edges()
	if not tpl.is_empty(): return TextTokensRef.resolve(tpl, _cache_dir)
	var dex := int(bd.get("dex", 0))
	return TextTokensRef.resolve("{species:%d}" % dex, _cache_dir) if dex > 0 else "Pokémon"

func _apply_status_badge(lbl: Label, status_text: String) -> void:
	var st := status_text.strip_edges().to_upper()
	if st.is_empty() or st == "NONE" or st == "FNT":
		lbl.visible = false; return
	lbl.visible = true; lbl.text = st
	var sb := StyleBoxFlat.new(); sb.bg_color = STATUS_BADGE_COLORS.get(st, Color(0.76, 0.80, 0.88)) as Color
	sb.set_corner_radius_all(4); lbl.add_theme_stylebox_override("normal", sb)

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
	var adb_script: Script = AssetDBRef
	if _asset_db_supports_no_rom < 0:
		_asset_db_supports_no_rom = 0
		for m in adb_script.get_script_method_list():
			if m is Dictionary and str((m as Dictionary).get("name", "")) == "sprite_front":
				if ((m as Dictionary).get("args", []) as Array).size() >= 5: _asset_db_supports_no_rom = 1
				break
	if _asset_db_supports_no_rom == 1:
		return adb_script.call("sprite_front" if is_front else "sprite_back", tdex, is_shiny, tform, _cache_dir, _no_rom) as Texture2D
	if _no_rom and tdex >= 1 and tdex <= 649 and tform.is_empty():
		return AssetDBRef._get_silhouette_texture(tdex)
	return AssetDBRef.sprite_front(tdex, is_shiny, tform, _cache_dir) if is_front else AssetDBRef.sprite_back(tdex, is_shiny, tform, _cache_dir)

func _hide_menus() -> void:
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
	(_ui["main_menu"] as Control).visible = true
	(_ui["prompt"] as Label).text = "What will %s do?" % _resolve_name(snap.get("player", {}) if snap.get("player") is Dictionary else {})
	for i in range(3): _main_buttons[i].disabled = false
	_main_buttons[3].disabled = not (bool(snap.get("is_wild", true)) and bool(snap.get("can_flee", true)))
	_focus_buttons = _main_buttons.duplicate()

func _render_fight_menu(snap: Dictionary) -> void:
	(_ui["fight_menu"] as Control).visible = true
	var moves: Array = snap.get("moves", []) if snap.get("moves") is Array else []
	for i in range(4):
		var btn := _move_buttons[i]
		if i < moves.size() and moves[i] is Dictionary:
			var md: Dictionary = moves[i]
			var mname := TextTokensRef.resolve(str(md.get("name", md.get("name_template", "—"))), _cache_dir)
			var mtype := str(md.get("type", "normal")).strip_edges()
			var pp := int(md.get("pp", 0)); var mpp := int(md.get("max_pp", 0))
			btn.disabled = not bool(md.get("usable", (not bool(md.get("disabled", false))) and pp > 0))
			btn.text = "%s  [%s]  PP %d/%d" % [mname, mtype.to_upper(), pp, mpp]
			btn.add_theme_color_override("font_color", (TYPE_ACCENT_COLORS.get(mtype.to_lower(), Color(0.68, 0.72, 0.80)) as Color).lerp(Color.WHITE, 0.55))
			_focus_buttons.append(btn)
		else:
			btn.disabled = true; btn.text = "—"; btn.remove_theme_color_override("font_color")
	var can_mega := bool(snap.get("can_mega_evo", false)) and bool(snap.get("has_keystone", false))
	var mb := _ui["mega_btn"] as Button
	mb.visible = can_mega; mb.disabled = not can_mega
	if not can_mega: _mega_armed = false
	mb.set_pressed_no_signal(_mega_armed); _update_mega_btn()
	if can_mega: _focus_buttons.append(mb)
	_focus_buttons.append(_ui["fight_back"] as Button)

func _update_mega_btn() -> void:
	var mb := _ui["mega_btn"] as Button
	mb.text = "Mega: ON [M]" if _mega_armed else "Mega: OFF [M]"
	if _mega_armed: mb.add_theme_color_override("font_color", Color(0.98, 0.82, 0.36))
	else: mb.remove_theme_color_override("font_color")
	_update_focus_visuals()

func _render_bag_menu(snap: Dictionary) -> void:
	(_ui["bag_menu"] as Control).visible = true
	var bg := _ui["bag_grid"] as GridContainer
	for ch in bg.get_children(): bg.remove_child(ch); ch.queue_free()
	var cap := int(snap.get("medicine_cap", -1))
	(_ui["bag_cap"] as Label).text = "Medicine: Unlimited" if cap < 0 else ("Balls only (0 Medicine)" if cap == 0 else ("Medicine: %d / %d" % [int(snap.get("medicine_used", 0)), cap]))
	var items: Array = snap.get("bag", []) if snap.get("bag") is Array else []
	if items.is_empty():
		bg.add_child(_mk_lbl("No usable battle items in Bag.", 13, Color(0.75, 0.80, 0.88)))
	else:
		for iv in items:
			if not (iv is Dictionary): continue
			var it: Dictionary = iv; var iid := int(it.get("item_id", 0))
			var iname := TextTokensRef.resolve(str(it.get("name", it.get("name_template", "{item:%d}" % iid))), _cache_dir)
			var cat := str(it.get("category", "medicine"))
			var btn := _mk_btn("[%s] %s  x%d" % ["Ball" if cat == "ball" else "Med", iname, int(it.get("qty", 0))], 11, false)
			btn.name = "BagItem_%d" % iid; btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; btn.custom_minimum_size = Vector2(0, 28)
			btn.disabled = not bool(it.get("usable", int(it.get("qty", 0)) > 0))
			if btn.disabled and not str(it.get("reason", "")).is_empty(): btn.tooltip_text = str(it.get("reason", ""))
			btn.pressed.connect(_on_bag_item_pressed.bind(iid, iname, bool(it.get("needs_party_target", cat != "ball")), str(it.get("choice_prefix", ("ball %d" if cat == "ball" else "bag %d") % iid))))
			bg.add_child(btn); _focus_buttons.append(btn)
	_focus_buttons.append(_ui["bag_back"] as Button)

func _render_party_menu(snap: Dictionary, force_switch: bool, bag_target: bool) -> void:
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
	_hide_menus(); (_ui["main_menu"] as Control).visible = true
	var r := str(snap.get("end_reason", ""))
	(_ui["prompt"] as Label).text = "Battle ended — Pokémon caught." if r == "caught" else ("Battle ended — got away safely." if r == "player_fled" else ("Battle ended — victory!" if int(snap.get("winner", -1)) == 0 else "Battle ended."))
	_focus_buttons.clear(); _focus_index = -1
	for b in _main_buttons: b.disabled = true
	_update_focus_visuals()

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

func _update_focus_visuals() -> void:
	var mega_b: Button = _ui.get("mega_btn") as Button
	var seen: Dictionary = {}
	for i in range(_focus_buttons.size()):
		var b := _focus_buttons[i]
		if b == null or not is_instance_valid(b): continue
		seen[b.get_instance_id()] = true
		var is_sel := (i == _focus_index) and b.visible and not b.disabled
		var is_armed := (b == mega_b and _mega_armed)
		var st_norm := _make_btn_style(is_sel, is_armed, b.disabled)
		var st_dis := _make_btn_style(false, false, true)
		b.add_theme_stylebox_override("normal", st_norm)
		b.add_theme_stylebox_override("hover", st_norm)
		b.add_theme_stylebox_override("pressed", st_norm)
		b.add_theme_stylebox_override("disabled", st_dis)
	for group in [_main_buttons, _move_buttons, _party_buttons]:
		for b in group:
			if b != null and is_instance_valid(b) and not seen.has(b.get_instance_id()):
				var st_dis := _make_btn_style(false, false, true)
				b.add_theme_stylebox_override("normal", st_dis)
				b.add_theme_stylebox_override("disabled", st_dis)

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
