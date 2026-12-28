extends Control

## game/scenes/battle_scene.gd — PokeMMO-like 960x640 Battle Screen (Items 147 & 151 / Decisions 110 & 113)
## Field, platforms and player sprite on 240x160 EmeraldCanvas at x4; foe sprite at x3 (scale 0.75);
## edge bars, bottom strip and level-up box at x1 (scale 0.25 inside EmeraldCanvas -> 1:1 frame pixels).

const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const EmeraldPartyBagViewsRef := preload("res://ui/emerald_party_bag_views.gd")
const EmeraldBattleAnimatorRef := preload("res://ui/emerald_battle_animator.gd")
const EmeraldMoveEffectsRef := preload("res://ui/emerald_move_effects.gd")
const BattleAudioRef := preload("res://ui/battle_audio.gd")
const BattleTextRef := preload("res://battle/battle_text.gd")
const GrowthRef := preload("res://creatures/growth.gd")

signal battle_finished(outcome: Dictionary)
signal anim_cue(cue_name: String, payload: Dictionary)

const DISTORTION_OVERLAY_COLOR := Color(0.28, 0.14, 0.36, 0.28)
const GHOST_FOG_BASE_COLOR := Color(0.62, 0.58, 0.78, 0.85)
const GHOST_FOG_FRAMES: int = 48
const GHOST_FOG_DURATION_SEC: float = float(GHOST_FOG_FRAMES) / 60.0
const GHOST_FOG_PREVIEW_ALPHA: float = 0.55
const END_FADE_FRAMES: int = 16
const END_FADE_DURATION_SEC: float = float(END_FADE_FRAMES) / 60.0

const OPP_FOOT_CENTER := Vector2i(176, 72); const PLAYER_FOOT_CENTER := Vector2i(72, 112)
const OPP_SPRITE_SCALE := Vector2(0.75, 0.75); const HUD_SCALE := Vector2(0.25, 0.25)
const OPP_HB_POS := Vector2(0.0, 6.0); const PLAYER_HB_POS := Vector2(196.0, 132.0); const BOTTOM_BOX_POS := Vector2(0.0, 146.0)
const HP_BAR_PIXELS := 116; const EXP_BAR_PIXELS := 160
const INK_WHITE := Color8(255, 255, 255, 255); const SHADOW_DARK := Color8(40, 40, 56, 255)
const PANEL_FILL := Color8(18, 22, 34, 205); const PANEL_EDGE := Color8(110, 120, 150, 230)
const ALPHA_BOX_EDGE := Color8(232, 64, 48, 255)
const ALPHA_GLYPH_AT := Vector2i(72, 7)
const ALPHA_GLYPH_ROWS: Array[String] = ["..##..#.", ".#..##..", "#...#...", "#...#...", "#..#.#..", ".#.#..#.", "..#....#"]
const ALPHA_OUTLINE_SHADER_CODE := """shader_type canvas_item;
varying vec4 v_tint;
void vertex() {
	v_tint = COLOR;
}
void fragment() {
	vec4 tex_c = texture(TEXTURE, UV);
	if (tex_c.a <= 0.1) {
		bool ring = false;
		bool glow = false;
		for (int dx = -3; dx <= 3; dx++) {
			for (int dy = -3; dy <= 3; dy++) {
				int dist = abs(dx) + abs(dy);
				if (dist == 0 || dist > 3) continue;
				vec2 p = UV + vec2(float(dx), float(dy)) * TEXTURE_PIXEL_SIZE;
				if (p.x >= 0.0 && p.x <= 1.0 && p.y >= 0.0 && p.y <= 1.0 && texture(TEXTURE, p).a > 0.1) {
					glow = true;
					if (abs(dx) <= 1 && abs(dy) <= 1) {
						ring = true;
					}
				}
			}
		}
		if (ring) {
			COLOR = vec4(0.95, 0.20, 0.16, 1.0) * v_tint;
		} else if (glow) {
			COLOR = vec4(0.62, 0.05, 0.05, 0.70) * v_tint;
		} else {
			COLOR = vec4(0.0);
		}
	}
}"""
const BTN_FILL := Color8(44, 50, 68, 235); const BTN_EDGE := Color8(96, 106, 134, 255)
const BTN_SEL_FILL := Color8(70, 66, 60, 245); const BTN_SEL_EDGE := Color8(255, 115, 49, 255)
const INK_DARK := Color8(66, 66, 66, 255); const INK_DISABLED := Color8(148, 148, 156, 255); const SHADOW_LIGHT := Color8(214, 206, 214, 255)
const HP_LABEL_INK := Color8(248, 176, 64, 255); const HP_EMPTY := Color8(64, 64, 80, 255); const PP_EMPTY_INK := Color8(248, 88, 56, 255)
const TYPE_TAG_EDGE := Color8(30, 30, 40, 255); const UNKNOWN_TYPE_COLOR := Color8(150, 150, 150, 255)
const MEGA_ARMED_BG := Color8(255, 231, 57, 255); const MEGA_ARMED_BORDER := Color8(173, 115, 24, 255); const MEGA_ARMED_SHADOW := Color8(206, 173, 8, 255); const MEGA_IDLE_FG := Color8(200, 196, 212, 255)
const HP_BAR_COLORS: Dictionary = {
	"green": [Color8(112, 248, 168, 255), Color8(88, 208, 128, 255)],
	"yellow": [Color8(248, 224, 56, 255), Color8(200, 168, 8, 255)],
	"red": [Color8(248, 88, 56, 255), Color8(168, 64, 72, 255)],
}
const EXP_BAR_COLORS: Array[Color] = [Color8(64, 200, 248, 255), Color8(40, 128, 216, 255)]
# Classic 18-type palette for move buttons & tags (Decision 110; marked "new" in §6m).
const TYPE_COLORS: Dictionary = {
	"normal": Color8(168, 168, 120, 255), "fire": Color8(240, 128, 48, 255), "water": Color8(104, 144, 240, 255), "electric": Color8(248, 208, 48, 255),
	"grass": Color8(120, 200, 80, 255), "ice": Color8(152, 216, 216, 255), "fighting": Color8(192, 48, 40, 255), "poison": Color8(160, 64, 160, 255),
	"ground": Color8(224, 192, 104, 255), "flying": Color8(168, 144, 240, 255), "psychic": Color8(248, 88, 136, 255), "bug": Color8(168, 184, 32, 255),
	"rock": Color8(184, 160, 56, 255), "ghost": Color8(112, 88, 152, 255), "dragon": Color8(112, 56, 248, 255), "dark": Color8(112, 88, 72, 255),
	"steel": Color8(184, 184, 208, 255), "fairy": Color8(238, 153, 172, 255),
}

const BG_FALLBACK_COLORS: Dictionary = {
	"grass": Color(0.76, 0.93, 0.77), "long_grass": Color(0.64, 0.87, 0.63), "sand": Color(0.93, 0.88, 0.68),
	"underwater": Color(0.28, 0.48, 0.72), "water": Color(0.56, 0.82, 0.94), "pond": Color(0.58, 0.86, 0.82),
	"mountain": Color(0.84, 0.78, 0.68), "cave": Color(0.42, 0.38, 0.36), "building": Color(0.82, 0.84, 0.88),
	"plain": Color(0.86, 0.88, 0.86), "stadium_ghost": Color(0.76, 0.70, 0.86),
	"subway_station": Color(0.16, 0.22, 0.26),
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
@onready var player_sprite: TextureRect = $EmeraldCanvas/PlayerSprite
@onready var enemy_hb: Control = $EmeraldCanvas/EnemyHealthbox
@onready var player_hb: Control = $EmeraldCanvas/PlayerHealthbox
@onready var bottom_box: Control = $EmeraldCanvas/BottomBox
@onready var dialogue_box: Control = $BattleDialogueBox

static var _sprite_bounds_cache: Dictionary = {}

var _ui: Dictionary = {}
var _submenus: RefCounted = null
var _animator: RefCounted = null
var _move_effects: RefCounted = null
var _audio: Node = null
var _owns_audio: bool = false
var _victory_audio_triggered: bool = false
var animations_enabled: bool = (DisplayServer.get_name() != "headless")
var _recorded_messages: Array[String] = []
var _recorded_events: Array = []
var _vis_hp: Array[int] = [0, 0]
var _vis_max_hp: Array[int] = [1, 1]
var _vis_exp_px: int = 0
var _main_buttons: Array[Button] = []
var _move_buttons: Array[Button] = []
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
var _enemy_fog_swollen: bool = false
const SWOLLEN_SPRITE_TINT := Color(0.84, 0.86, 0.92, 1.0)
var _end_fade_active: bool = false
var _end_fade_elapsed: float = 0.0
var _enqueuing_timeline: bool = false
var _pending_end_snap: Dictionary = {}
var _last_rendered_msg_text: String = ""
var _screenshot_mode: bool = false
var _screenshot_path: String = ""
var _screenshot_target_frames: int = 10
var _screenshot_frames: int = 0
var _ui_built: bool = false
var _pending_demo_stage: String = ""
var _preview_overrides: Dictionary = {}

var _back_hovered: bool = false
var _prev_gui_snap: bool = true
var _alpha_outline_mat: ShaderMaterial = null
var _normal_enemy_box_tex: Texture2D = null
var _alpha_enemy_box_tex: Texture2D = null
var _is_alpha_enemy_ui: bool = false
var _gui_snap_overridden: bool = false
var _local_msg_mode: String = ""
var _local_msg_slot: int = -1
var _local_msg_choice: String = ""

var bg_fallback: ColorRect; var bg_sky: TextureRect; var bg_sky_tail: TextureRect; var opp_platform: TextureRect; var player_platform: TextureRect
var msg_panel: Control; var msg_window: TextureRect; var main_menu: Control; var action_prompt: TextureRect
var fight_menu: Control; var move_type_label: TextureRect; var mega_line: Button; var back_button: Button
var end_fade_overlay: ColorRect

static func compute_ghost_fog_color(factor: float) -> Color:
	var f := clampf(factor, 0.0, 1.0)
	return Color(lerpf(GHOST_FOG_BASE_COLOR.r, 1.0, f), lerpf(GHOST_FOG_BASE_COLOR.g, 1.0, f), lerpf(GHOST_FOG_BASE_COLOR.b, 1.0, f), f)

static func compute_ghost_fog_modulate(t: float) -> Color:
	var u := clampf(t, 0.0, 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	return compute_ghost_fog_color(e)

static func compute_battler_sprite_origin(is_player: bool, bottom_row: int, _top_row: int = -1) -> Vector2:
	var br := clampi(bottom_row, 0, 95) + 1
	if is_player:
		return Vector2(float(PLAYER_FOOT_CENTER.x - 48), float(PLAYER_FOOT_CENTER.y - br))
	return Vector2(float(OPP_FOOT_CENTER.x) - 48.0 * OPP_SPRITE_SCALE.x, float(OPP_FOOT_CENTER.y) - float(br) * OPP_SPRITE_SCALE.y)

static func compute_hp_bar_metrics(hp: int, max_hp: int, bar_pixels: int = HP_BAR_PIXELS) -> Dictionary:
	var total := maxi(1, bar_pixels); var mhp := maxi(1, max_hp); var chp := clampi(hp, 0, mhp)
	var px := maxi(1, int((chp * total) / mhp)) if chp > 0 else 0
	var tier := "green" if px > (total * 50 / 100) else ("yellow" if px > (total * 20 / 100) else ("red" if px > 0 else "empty"))
	return {"pixels": px, "tier": tier}

func get_enemy_visual_center_canvas() -> Vector2:
	if enemy_sprite != null and enemy_sprite.texture != null:
		var b := _measure_texture_vertical_bounds(enemy_sprite.texture)
		if b.x >= 0:
			var vis_h := b.y - b.x + 1
			return Vector2(float(OPP_FOOT_CENTER.x), float(OPP_FOOT_CENTER.y) - 0.5 * OPP_SPRITE_SCALE.y * float(vis_h))
	return Vector2(176.0, 44.0)

static func _measure_texture_vertical_bounds(tex: Texture2D) -> Vector2i:
	if tex == null: return Vector2i(-1, 75)
	var rid := tex.get_rid().get_id()
	if rid != 0 and _sprite_bounds_cache.has(rid): return _sprite_bounds_cache[rid] as Vector2i
	var img := tex.get_image()
	if img == null or img.is_empty(): return Vector2i(-1, 75)
	var h := img.get_height(); var w := img.get_width()
	var top := -1
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.01: top = y; break
		if top >= 0: break
	var res := Vector2i(-1, 75)
	if top >= 0:
		var bot := top
		for y in range(h - 1, top - 1, -1):
			var found := false
			for x in range(w):
				if img.get_pixel(x, y).a > 0.01: bot = y; found = true; break
			if found: break
		res = Vector2i(top, bot)
	if rid != 0: _sprite_bounds_cache[rid] = res
	return res

static func _measure_texture_top_row(tex: Texture2D) -> int:
	return _measure_texture_vertical_bounds(tex).x

static func _measure_texture_bottom_row(tex: Texture2D) -> int:
	return _measure_texture_vertical_bounds(tex).y

func _ready() -> void:
	var vp := get_viewport()
	if vp != null:
		_prev_gui_snap = vp.gui_snap_controls_to_pixels
		vp.gui_snap_controls_to_pixels = false
		_gui_snap_overridden = true
	size = Vector2(960.0, 640.0); _build_ui_once(); _apply_static_emerald_chrome(); _configure_dialogue_box(); _release_stale_focus()
	if _engine != null:
		_start_initial_presentation()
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


func _build_ui_once() -> void:
	if _ui_built or not is_node_ready() or bottom_box == null: return
	_ui_built = true
	bg_layer.size = Vector2(240, 160); distortion_overlay.size = Vector2(240, 160)
	enemy_sprite.size = Vector2(96, 96); enemy_sprite.scale = OPP_SPRITE_SCALE
	player_sprite.size = Vector2(96, 96); player_sprite.scale = Vector2.ONE
	enemy_hb.position = OPP_HB_POS; enemy_hb.size = Vector2(176, 30); enemy_hb.scale = HUD_SCALE
	player_hb.position = PLAYER_HB_POS; player_hb.size = Vector2(176, 50); player_hb.scale = HUD_SCALE
	bottom_box.position = BOTTOM_BOX_POS; bottom_box.size = Vector2(960, 56); bottom_box.scale = HUD_SCALE

	bg_fallback = ColorRect.new(); bg_fallback.name = "BgFallback"; bg_fallback.size = Vector2(240, 160); bg_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_layer.add_child(bg_fallback)
	bg_sky = _mk_tex(bg_layer, "BgSky", Rect2(0, 0, 240, 112))
	bg_sky_tail = _mk_tex(bg_layer, "BgSkyTail", Rect2(0, 112, 240, 48))
	opp_platform = _mk_tex(bg_layer, "OpponentPlatform", Rect2(112, 48, 128, 32))
	player_platform = _mk_tex(bg_layer, "PlayerPlatform", Rect2(0, 96, 128, 32))

	# Slim edge healthbars at x1 frame pixels (176x30 at (0, 24) & 176x50 at (784, 528))
	for sp in [["BoxTex", Rect2(0,0,176,30), false, false, true], ["NameBox", Rect2(8,4,126,16), true, true, true], ["LevelBox", Rect2(136,4,32,16), true, false, true], ["StatusIcon", Rect2(8,18,24,8), false, false, false], ["CaughtBallIcon", Rect2(8,18,8,8), false, false, false], ["HpLabelTex", Rect2(34,17,16,13), true, true, true], ["HpBar", Rect2(52,19,116,4), false, false, true]]:
		_mk_tex(enemy_hb, str(sp[0]), sp[1] as Rect2, bool(sp[2]), bool(sp[3]), bool(sp[4]))
	for sp in [["BoxTex", Rect2(0,0,176,50), false, false, true], ["NameBox", Rect2(8,4,126,16), true, true, true], ["LevelBox", Rect2(136,4,32,16), true, false, true], ["StatusIcon", Rect2(8,18,24,8), false, false, false], ["HpLabelTex", Rect2(34,17,16,13), true, true, true], ["HpBar", Rect2(52,19,116,4), false, false, true], ["HpNumbers", Rect2(104,27,64,16), true, false, true], ["ExpBar", Rect2(8,41,160,2), false, false, true], ["WearinessBar", Rect2(8,44,160,2), false, false, true]]:
		_mk_tex(player_hb, str(sp[0]), sp[1] as Rect2, bool(sp[2]), bool(sp[3]), bool(sp[4]))

	# Bottom strip at x1 frame pixels (960x56 at y=584): MessagePanel, MainMenu, FightMenu
	msg_panel = Control.new(); msg_panel.name = "MessagePanel"; msg_panel.size = Vector2(960, 56); msg_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	msg_panel.gui_input.connect(_on_dialogue_panel_gui_input); bottom_box.add_child(msg_panel)
	_mk_tex(msg_panel, "PanelTex", Rect2(0, 0, 960, 56)); msg_window = _mk_tex(msg_panel, "MsgWindow", Rect2(16, 14, 700, 32), true, true)
	main_menu = Control.new(); main_menu.name = "MainMenu"; main_menu.size = Vector2(960, 56); main_menu.visible = false; bottom_box.add_child(main_menu)
	_mk_tex(main_menu, "PanelTex", Rect2(0, 0, 960, 56)); action_prompt = _mk_tex(main_menu, "ActionPrompt", Rect2(16, 14, 600, 32), true, true)
	var am := Control.new(); am.name = "ActionMenu"; am.position = Vector2(744, 4); am.size = Vector2(204, 48); main_menu.add_child(am)
	for sp in [["FightButton", Rect2(0,0,100,22), _open_menu.bind("FIGHT")], ["BagButton", Rect2(104,0,100,22), _open_menu.bind("BAG")], ["PokemonButton", Rect2(0,26,100,22), _open_menu.bind("PARTY")], ["RunButton", Rect2(104,26,100,22), _on_run_pressed]]:
		_main_buttons.append(_mk_flat_btn(am, str(sp[0]), sp[1] as Rect2, sp[2] as Callable))
	fight_menu = Control.new(); fight_menu.name = "FightMenu"; fight_menu.size = Vector2(960, 56); fight_menu.visible = false; bottom_box.add_child(fight_menu)
	_mk_tex(fight_menu, "PanelTex", Rect2(0, 0, 960, 56))
	for i in range(4):
		_move_buttons.append(_mk_flat_btn(fight_menu, "MoveButton%d" % i, Rect2(float(12 + 180 * (i & 1)), float(4 + 26 * ((i >> 1) & 1)), 176, 22), _on_move_pressed.bind(i)))
	move_type_label = _mk_tex(fight_menu, "MoveTypeLabel", Rect2(744, 4, 100, 22))
	mega_line = _mk_flat_btn(fight_menu, "MegaLine", Rect2(848, 4, 100, 22), func(on: bool): _mega_armed = on; _render_mega_line(), true); mega_line.visible = false
	back_button = _mk_flat_btn(fight_menu, "BackButton", Rect2(848, 30, 100, 22), _on_back_pressed)
	back_button.mouse_entered.connect(func(): _back_hovered = true; _render_back_button())
	back_button.mouse_exited.connect(func(): _back_hovered = false; _render_back_button())
	_ui["main_menu"] = main_menu; _ui["fight_menu"] = fight_menu; _ui["mega_btn"] = mega_line; _ui["back_btn"] = back_button
	_submenus = EmeraldPartyBagViewsRef.new(self, emerald_canvas, {
		"party_slot": Callable(self, "_on_party_slot_pressed"),
		"party_cancel": Callable(self, "_on_party_back_pressed"),
		"bag_item": Callable(self, "_on_bag_item_pressed"),
		"bag_cancel": Callable(self, "_on_back_pressed"),
	})
	_animator = EmeraldBattleAnimatorRef.new(self, emerald_canvas)
	_animator.call("set_queue_drained_cb", Callable(self, "_on_anim_queue_drained"))
	_move_effects = EmeraldMoveEffectsRef.new(self, emerald_canvas, _animator.get("anim_fx_layer") as Control)
	end_fade_overlay = ColorRect.new()
	end_fade_overlay.name = "EndFadeOverlay"
	end_fade_overlay.position = Vector2.ZERO
	end_fade_overlay.size = Vector2(240, 160)
	end_fade_overlay.visible = false
	end_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_fade_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	emerald_canvas.add_child(end_fade_overlay)


func _hud_tex(fname: String) -> Texture2D: return AssetDBRef.battle_ui_texture("hud/" + fname, _cache_dir, _no_rom)

func _make_solid_tex(w: int, h: int, fill: Color, border: Color = Color(0, 0, 0, 0)) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(fill)
	if border.a > 0.0:
		for x in range(w): img.set_pixel(x, 0, border); img.set_pixel(x, h - 1, border)
		for y in range(h): img.set_pixel(0, y, border); img.set_pixel(w - 1, y, border)
	return ImageTexture.create_from_image(img)

static func _build_cut_panel_image(w: int, h: int, fill: Color, edge: Color, edge_left: bool = true, edge_right: bool = true) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	if h > 2: img.fill_rect(Rect2i(0, 1, w, h - 2), fill)
	var xs := 1 if edge_left else 0; var xe := (w - 1) if edge_right else w; var span := maxi(0, xe - xs)
	if span > 0:
		img.fill_rect(Rect2i(xs, 0, span, 1), edge)
		img.fill_rect(Rect2i(xs, h - 1, span, 1), edge)
	if edge_left and h > 2: img.fill_rect(Rect2i(0, 1, 1, h - 2), edge)
	if edge_right and h > 2: img.fill_rect(Rect2i(w - 1, 1, 1, h - 2), edge)
	return img

static func _build_strip_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(PANEL_FILL)
	img.fill_rect(Rect2i(0, 0, w, 1), PANEL_EDGE)
	return ImageTexture.create_from_image(img)

static func _build_two_tone_bar_texture(total_px: int, rows: int, filled_px: int, top_col: Color, bot_col: Color) -> ImageTexture:
	var img := Image.create(total_px, rows, false, Image.FORMAT_RGBA8); img.fill(HP_EMPTY)
	var fp := clampi(filled_px, 0, total_px)
	if fp > 0:
		if rows > 1: img.fill_rect(Rect2i(0, 0, fp, rows - 1), top_col)
		img.fill_rect(Rect2i(0, rows - 1, fp, 1), bot_col)
	return ImageTexture.create_from_image(img)

static func _ensure_rgba8(tex: Texture2D) -> Image:
	if tex == null: return null
	var src := tex.get_image()
	if src == null or src.is_empty(): return null
	if src.get_format() != Image.FORMAT_RGBA8:
		src = src.duplicate() as Image; src.convert(Image.FORMAT_RGBA8)
	return src

static func _build_sky_tail_texture(sky_tex: Texture2D) -> ImageTexture:
	var src := _ensure_rgba8(sky_tex)
	if src == null or src.get_height() < 16: return null
	var w := src.get_width(); var sy := src.get_height() - 16
	var dst := Image.create(w, 48, false, Image.FORMAT_RGBA8)
	for rep in range(3): dst.blit_rect(src, Rect2i(0, sy, w, 16), Vector2i(0, rep * 16))
	return ImageTexture.create_from_image(dst)

static func _build_player_platform_texture(player_top_tex: Texture2D, opp_tex: Texture2D) -> ImageTexture:
	var p_img := _ensure_rgba8(player_top_tex); var o_img := _ensure_rgba8(opp_tex)
	if p_img == null or o_img == null: return null
	var dst := Image.create(128, 32, false, Image.FORMAT_RGBA8); dst.fill(Color(0, 0, 0, 0))
	dst.blit_rect(p_img, Rect2i(0, 0, mini(128, p_img.get_width()), mini(16, p_img.get_height())), Vector2i(0, 0))
	if o_img.get_height() >= 32:
		dst.blit_rect(o_img, Rect2i(0, 16, mini(128, o_img.get_width()), 16), Vector2i(0, 16))
	return ImageTexture.create_from_image(dst)

static func _blend_clamped(dst: Image, src: Image, at: Vector2i, max_w: int = -1) -> void:
	if dst == null or src == null: return
	var cw := mini(src.get_width(), maxi(0, dst.get_width() - at.x))
	if max_w >= 0: cw = mini(cw, max_w)
	var ch := mini(src.get_height(), maxi(0, dst.get_height() - at.y))
	if cw > 0 and ch > 0: dst.blend_rect(src, Rect2i(0, 0, cw, ch), at)

func _build_label_button_texture(w: int, h: int, label: String, selected: bool, disabled: bool = false, style: String = "normal") -> ImageTexture:
	var img := _build_cut_panel_image(w, h, BTN_SEL_FILL if selected else BTN_FILL, BTN_SEL_EDGE if selected else BTN_EDGE, true, true)
	var txt := EmeraldFontRef.render_text_image(label, INK_DISABLED if disabled else INK_WHITE, SHADOW_DARK, style, w, 0, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	_blend_clamped(img, txt, Vector2i(0, 5))
	return ImageTexture.create_from_image(img)

func _build_move_button_texture(md: Dictionary, selected: bool, disabled: bool) -> ImageTexture:
	const BW := 176; const BH := 22
	if md.is_empty():
		var e_img := _build_cut_panel_image(BW, BH, BTN_FILL, BTN_EDGE, true, true)
		var dash := EmeraldFontRef.render_text_image("-", INK_DISABLED, SHADOW_DARK, "normal", 0, 0, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
		_blend_clamped(e_img, dash, Vector2i(10, 5), 112)
		return ImageTexture.create_from_image(e_img)
	var ty := str(md.get("type", "normal")).strip_edges().to_lower()
	var tc: Color = TYPE_COLORS.get(ty, UNKNOWN_TYPE_COLOR) as Color
	var fill := BTN_FILL.lerp(tc, 0.30); fill.a = BTN_FILL.a
	var img := _build_cut_panel_image(BW, BH, fill, BTN_SEL_EDGE if selected else BTN_EDGE, true, true)
	img.fill_rect(Rect2i(2, 2, 3, BH - 4), tc)
	var mname := TextTokensRef.resolve(str(md.get("name", md.get("name_template", "-"))), _cache_dir)
	var txt := EmeraldFontRef.render_text_image(mname, INK_DISABLED if disabled else INK_WHITE, SHADOW_DARK, "normal", 0, 0, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	_blend_clamped(img, txt, Vector2i(10, 5), 112)
	var pp := int(md.get("pp", 0)); var mpp := int(md.get("max_pp", 0))
	var pp_img := EmeraldFontRef.render_text_image("PP %d/%d" % [pp, mpp], PP_EMPTY_INK if pp <= 0 else INK_WHITE, SHADOW_DARK, "small", 48, 0, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
	_blend_clamped(img, pp_img, Vector2i(122, 7))
	return ImageTexture.create_from_image(img)

func _build_type_tag_texture(type_str: String) -> ImageTexture:
	var ty := type_str.strip_edges().to_lower()
	var tc: Color = TYPE_COLORS.get(ty, UNKNOWN_TYPE_COLOR) as Color
	var img := _build_cut_panel_image(100, 22, tc, TYPE_TAG_EDGE, true, true)
	var txt := EmeraldFontRef.render_text_image(ty.to_upper(), INK_WHITE, SHADOW_DARK, "normal", 100, 0, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	_blend_clamped(img, txt, Vector2i(0, 5))
	return ImageTexture.create_from_image(img)

func _get_alpha_outline_material() -> ShaderMaterial:
	if _alpha_outline_mat == null:
		var sh := Shader.new()
		sh.code = ALPHA_OUTLINE_SHADER_CODE
		_alpha_outline_mat = ShaderMaterial.new()
		_alpha_outline_mat.shader = sh
	return _alpha_outline_mat


func _get_enemy_box_texture(is_alpha: bool) -> Texture2D:
	if is_alpha:
		if _alpha_enemy_box_tex == null:
			var img := _build_cut_panel_image(176, 30, PANEL_FILL, ALPHA_BOX_EDGE, false, true)
			for ry in range(ALPHA_GLYPH_ROWS.size()):
				var row: String = ALPHA_GLYPH_ROWS[ry]
				for rx in range(row.length()):
					if row.substr(rx, 1) == "#":
						img.set_pixel(ALPHA_GLYPH_AT.x + rx, ALPHA_GLYPH_AT.y + ry, ALPHA_BOX_EDGE)
			_alpha_enemy_box_tex = ImageTexture.create_from_image(img)
		return _alpha_enemy_box_tex
	if _normal_enemy_box_tex == null:
		_normal_enemy_box_tex = ImageTexture.create_from_image(_build_cut_panel_image(176, 30, PANEL_FILL, PANEL_EDGE, false, true))
	return _normal_enemy_box_tex


func _apply_alpha_enemy_visuals(is_alpha: bool) -> void:
	_is_alpha_enemy_ui = is_alpha
	if not _ui_built:
		return
	var box_tex := enemy_hb.get_node_or_null("BoxTex") as TextureRect
	if box_tex != null:
		box_tex.texture = _get_enemy_box_texture(is_alpha)
	if enemy_sprite != null:
		enemy_sprite.material = _get_alpha_outline_material() if is_alpha else null


func _apply_static_emerald_chrome() -> void:
	if not _ui_built: return
	var strip_tex := _build_strip_texture(960, 56)
	(msg_panel.get_node("PanelTex") as TextureRect).texture = strip_tex
	(main_menu.get_node("PanelTex") as TextureRect).texture = strip_tex
	(fight_menu.get_node("PanelTex") as TextureRect).texture = strip_tex
	(enemy_hb.get_node("BoxTex") as TextureRect).texture = _get_enemy_box_texture(_is_alpha_enemy_ui)
	(player_hb.get_node("BoxTex") as TextureRect).texture = ImageTexture.create_from_image(_build_cut_panel_image(176, 50, PANEL_FILL, PANEL_EDGE, true, false))
	var hpl_t := EmeraldFontRef.render_text_texture("HP", HP_LABEL_INK, SHADOW_DARK, "small", 0, 0, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	(enemy_hb.get_node("HpLabelTex") as TextureRect).texture = hpl_t; (player_hb.get_node("HpLabelTex") as TextureRect).texture = hpl_t
	var t_ball := _hud_tex("caught_ball.png")
	(enemy_hb.get_node("CaughtBallIcon") as TextureRect).texture = t_ball if t_ball != null else _make_solid_tex(8, 8, Color8(214, 74, 57, 255), INK_DARK)
	_render_action_labels(); _render_back_button()
	if _submenus != null: _submenus.call("set_cache", _cache_dir, _no_rom)
	if _animator != null: _animator.call("set_cache", _cache_dir, _no_rom)
	if _move_effects != null: _move_effects.call("set_cache", _cache_dir, _no_rom)

func _render_action_labels() -> void:
	const WORDS := ["FIGHT", "BAG", "POKéMON", "RUN"]
	var sel_idx := maxi(0, _main_buttons.find(get_focused_button()))
	for i in range(mini(4, _main_buttons.size())):
		var b := _main_buttons[i]; var tr := b.get_node_or_null("LabelTex") as TextureRect
		if tr != null: tr.texture = _build_label_button_texture(100, 22, WORDS[i], i == sel_idx, b.disabled)

func _render_back_button() -> void:
	if back_button == null: return
	var tr := back_button.get_node_or_null("LabelTex") as TextureRect
	if tr == null: return
	var img := _build_cut_panel_image(100, 22, BTN_FILL, BTN_SEL_EDGE if _back_hovered else BTN_EDGE, true, true)
	var txt := EmeraldFontRef.render_text_image("BACK", INK_WHITE, SHADOW_DARK, "normal", 100, 0, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	_blend_clamped(img, txt, Vector2i(0, 5))
	tr.texture = ImageTexture.create_from_image(img)


func _configure_dialogue_box() -> void:
	if dialogue_box == null:
		return
	if dialogue_box.has_method("set_battle_ui_cache"): dialogue_box.call("set_battle_ui_cache", _cache_dir, _no_rom)
	if dialogue_box.has_method("set_battle_mode"): dialogue_box.call("set_battle_mode", true)
	var bp := dialogue_box.get_node_or_null("BoxPanel") as Control
	if bp != null:
		bp.anchor_left = 0.0; bp.anchor_top = 0.0; bp.anchor_right = 0.0; bp.anchor_bottom = 0.0
		bp.offset_left = 0.0; bp.offset_top = 584.0; bp.offset_right = 960.0; bp.offset_bottom = 640.0
		bp.position = Vector2(0.0, 584.0); bp.size = Vector2(960.0, 56.0)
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
	_render_msg_window_text(txt, not is_last)


func _render_vcentered_text_texture(txt: String, box_w: int, box_h: int) -> ImageTexture:
	var ti := EmeraldFontRef.render_text_image(txt, INK_WHITE, SHADOW_DARK, "normal", box_w, 0, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	var out := Image.create(box_w, box_h, false, Image.FORMAT_RGBA8); out.fill(Color(0, 0, 0, 0))
	_blend_clamped(out, ti, Vector2i(0, maxi(0, int((box_h - ti.get_height()) / 2))))
	return ImageTexture.create_from_image(out)


func _render_msg_window_text(txt: String, show_arrow: bool = false) -> void:
	_last_rendered_msg_text = txt
	if msg_window != null:
		msg_window.texture = _render_vcentered_text_texture(txt + (" ▼" if show_arrow else ""), 700, 32)

func get_last_rendered_message() -> String:
	return _last_rendered_msg_text


func set_animations_enabled(enabled: bool) -> void: animations_enabled = enabled
func get_animator() -> RefCounted: return _animator
func get_move_effects() -> RefCounted: return _move_effects
func get_battle_audio() -> Node: return _audio

func set_battle_audio(audio_node: Node) -> void:
	if _audio != null and _owns_audio and is_instance_valid(_audio) and _audio != audio_node:
		_audio.call("stop_all"); _audio.queue_free()
	_audio = audio_node; _owns_audio = false
	if _audio != null and is_instance_valid(_audio):
		_audio.call("set_cache", _cache_dir, _no_rom)
		_audio.call("attach_battle_scene", self)

func _ensure_battle_audio() -> void:
	if _audio == null or not is_instance_valid(_audio):
		_audio = BattleAudioRef.new(); _audio.name = "BattleAudio"; _owns_audio = true
		add_child(_audio)
	_audio.call("set_cache", _cache_dir, _no_rom)
	_audio.call("attach_battle_scene", self)

func _exit_tree() -> void:
	if _gui_snap_overridden:
		var vp := get_viewport()
		if vp != null: vp.gui_snap_controls_to_pixels = _prev_gui_snap
		_gui_snap_overridden = false
	if _audio != null and is_instance_valid(_audio):
		_audio.call("stop_all")
func is_animating() -> bool: return _end_fade_active or (_animator != null and bool(_animator.call("is_busy")))
func play_move_effect(ev: Dictionary) -> int:
	if not animations_enabled or _move_effects == null: return 0
	return int(_move_effects.call("start_effect", ev))
func _step_move_effect_frame() -> void:
	if _move_effects != null: _move_effects.call("step_frame")
func _reset_move_effect() -> void:
	if _move_effects != null: _move_effects.call("reset")
func get_recorded_messages() -> Array[String]: return _recorded_messages.duplicate()
func get_recorded_events() -> Array: return _recorded_events.duplicate(true)


func step_anim_frame() -> void:
	if _end_fade_active:
		_step_end_fade(EmeraldBattleAnimatorRef.FRAME_DT)
		return
	if _animator != null: _animator.call("step_frame")
	_step_ghost_fog(EmeraldBattleAnimatorRef.FRAME_DT)


func _apply_visual_hp(is_player: bool, hp: int, max_hp: int, bar_px: int) -> void:
	var hb := player_hb if is_player else enemy_hb
	var tier := "green" if bar_px > (HP_BAR_PIXELS * 50 / 100) else ("yellow" if bar_px > (HP_BAR_PIXELS * 20 / 100) else ("red" if bar_px > 0 else "empty"))
	var cols: Array = HP_BAR_COLORS.get(tier, HP_BAR_COLORS["red"]) as Array
	(hb.get_node("HpBar") as TextureRect).texture = _build_two_tone_bar_texture(HP_BAR_PIXELS, 4, bar_px, cols[0] as Color, cols[1] as Color)
	if is_player:
		(hb.get_node("HpNumbers") as TextureRect).texture = EmeraldFontRef.render_text_texture("%d/%d" % [maxi(0, hp), maxi(1, max_hp)], INK_WHITE, SHADOW_DARK, "normal", 64, 0, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)


func _apply_visual_status(is_player: bool, st_code: int) -> void:
	const ST_MAP := {0: "", 1: "PAR", 2: "SLP", 3: "FRZ", 4: "BRN", 5: "PSN", 6: "TOX"}
	var hb := player_hb if is_player else enemy_hb
	var has_st := _render_status_icon(hb.get_node("StatusIcon") as TextureRect, str(ST_MAP.get(st_code, "")))
	if not is_player:
		var eb: Dictionary = _last_snapshot.get("enemy", {}) if _last_snapshot.get("enemy") is Dictionary else {}
		(hb.get_node("CaughtBallIcon") as TextureRect).visible = bool(_last_snapshot.get("is_wild", true)) and bool(eb.get("species_caught", false)) and not has_st


func _apply_visual_card(is_player: bool, card: Dictionary) -> void:
	if not card.is_empty(): _render_healthbox(is_player, card)


func _apply_visual_mega(is_player: bool, dex: int, pokemon_id: int) -> void:
	var sp_rect := player_sprite if is_player else enemy_sprite
	var bd := {"dex": dex, "pokemon_id": pokemon_id, "effective_form": "mega"}
	var tex := _load_battler_sprite(not is_player, bd)
	var bounds := _measure_texture_vertical_bounds(tex)
	sp_rect.texture = tex; sp_rect.size = Vector2(96.0, 96.0)
	sp_rect.scale = Vector2.ONE if is_player else OPP_SPRITE_SCALE
	sp_rect.position = compute_battler_sprite_origin(is_player, bounds.y)


func _apply_visual_exp_px(px: int) -> void:
	_vis_exp_px = clampi(px, 0, EXP_BAR_PIXELS)
	(player_hb.get_node("ExpBar") as TextureRect).texture = _build_two_tone_bar_texture(EXP_BAR_PIXELS, 2, _vis_exp_px, EXP_BAR_COLORS[0], EXP_BAR_COLORS[1])


func _apply_visual_level_up(new_lv: int, new_hp: int, new_max_hp: int) -> void:
	(player_hb.get_node("LevelBox") as TextureRect).texture = EmeraldFontRef.render_text_texture("%s%d" % [EmeraldFontRef.LV_TOKEN, new_lv], INK_WHITE, SHADOW_DARK, "normal", 32, 0, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
	if new_hp >= 0 and new_max_hp > 0:
		var hpm := compute_hp_bar_metrics(new_hp, new_max_hp)
		_apply_visual_hp(true, new_hp, new_max_hp, int(hpm["pixels"]))
	_apply_visual_exp_px(0)


func get_layout_rects() -> Dictionary:
	return {
		"root": Rect2(Vector2.ZERO, size), "emerald_canvas": Rect2(emerald_canvas.position, emerald_canvas.size),
		"emerald_scale": emerald_canvas.scale, "background_layer": bg_layer.get_global_rect(),
		"distortion_overlay": distortion_overlay.get_global_rect(), "enemy_healthbox": enemy_hb.get_global_rect(),
		"player_healthbox": player_hb.get_global_rect(), "enemy_sprite": enemy_sprite.get_global_rect(),
		"player_sprite": player_sprite.get_global_rect(), "bottom_box": bottom_box.get_global_rect(),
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
	var sm: Dictionary = _submenus.call("get_state") as Dictionary if _submenus != null else {}
	return {
		"main_visible": bool((_ui.get("main_menu") as Control).visible) if _ui.has("main_menu") else false,
		"fight_visible": bool((_ui.get("fight_menu") as Control).visible) if _ui.has("fight_menu") else false,
		"bag_visible": bool(sm.get("bag_visible", false)),
		"party_visible": bool(sm.get("party_visible", false)),
		"bag_pocket": str(sm.get("bag_pocket", "balls")),
		"medicine_cap_visible": bool(sm.get("medicine_cap_visible", false)),
		"medicine_cap_text": str(sm.get("medicine_cap_text", "")),
		"bag_selected_item_id": int(sm.get("bag_selected_item_id", -1)),
		"party_focus_index": int(sm.get("party_focus_index", 0)),
		"dialogue_open": bool(dialogue_box.call("is_open")) if dialogue_box != null else false,
		"focus_index": _focus_index,
		"focus_button_name": str(fb.name) if fb != null else "",
		"mega_visible": mb.visible if mb != null else false,
		"mega_enabled": (not mb.disabled) if mb != null else false,
		"mega_armed": _mega_armed,
		"ghost_fog_active": _ghost_fog_active or _ghost_fog_hold_alpha >= 0.0,
		"enemy_sprite_modulate": enemy_sprite.self_modulate if enemy_sprite != null else Color.WHITE,
		"end_fade_active": _end_fade_active,
		"end_fade_alpha": end_fade_overlay.color.a if (end_fade_overlay != null and end_fade_overlay.visible) else 0.0,
		"background_id": _current_bg_id,
		"distortion_visible": distortion_overlay.visible if distortion_overlay != null else false,
	}

func apply_zone_background(zone_id: String, in_distortion: bool = false, is_haunted_interior: bool = false) -> void:
	apply_background_id(AssetDBRef.resolve_battle_background_id(zone_id, is_haunted_interior), in_distortion)

func apply_background_id(bg_id: String, in_distortion: bool = false) -> void:
	_current_bg_id = bg_id
	if _ui_built:
		bg_fallback.color = BG_FALLBACK_COLORS.get(bg_id, BG_FALLBACK_COLORS["plain"]) as Color
		var bg_doc := AssetDBRef.battle_background_table()
		var orig_map: Dictionary = bg_doc.get("original", {}) if bg_doc.get("original") is Dictionary else {}
		var orig_entry: Variant = orig_map.get(bg_id, null)
		if orig_entry is Dictionary:
			var oe: Dictionary = orig_entry
			var bd_path := str(oe.get("backdrop", ""))
			var pt_path := str(oe.get("patch", ""))
			var bd_t: Texture2D = load(bd_path) as Texture2D if not bd_path.is_empty() else null
			var pt_t: Texture2D = load(pt_path) as Texture2D if not pt_path.is_empty() else null
			bg_sky.size = Vector2(240, 160)
			bg_sky.texture = bd_t
			bg_sky_tail.visible = false
			bg_sky_tail.texture = null
			opp_platform.texture = pt_t
			player_platform.texture = _build_player_platform_texture(pt_t, pt_t)
			opp_platform.visible = (pt_t != null)
			player_platform.visible = (pt_t != null)
		else:
			bg_sky.size = Vector2(240, 112)
			bg_sky_tail.visible = true
			var sky_t := AssetDBRef.battle_ui_texture("bg/%s_sky.png" % bg_id, _cache_dir, _no_rom)
			var po_t := AssetDBRef.battle_ui_texture("bg/%s_platform_opp.png" % bg_id, _cache_dir, _no_rom)
			var pp_t := AssetDBRef.battle_ui_texture("bg/%s_platform_player.png" % bg_id, _cache_dir, _no_rom)
			if sky_t != null and po_t != null and pp_t != null:
				bg_sky.texture = sky_t; bg_sky_tail.texture = _build_sky_tail_texture(sky_t)
				opp_platform.texture = po_t; player_platform.texture = _build_player_platform_texture(pp_t, po_t)
				opp_platform.visible = true; player_platform.visible = true
			else:
				var fb_bg := AssetDBRef.battle_ui_texture("bg/%s.png" % bg_id, _cache_dir, _no_rom)
				bg_sky.texture = fb_bg; bg_sky_tail.texture = _build_sky_tail_texture(fb_bg)
				opp_platform.visible = false; player_platform.visible = false
	distortion_overlay.visible = in_distortion
	distortion_overlay.color = DISTORTION_OVERLAY_COLOR

func set_battle_cache_dir(cache_dir: String, no_rom: bool = false) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR; _no_rom = no_rom
	if _audio != null and is_instance_valid(_audio): _audio.call("set_cache", _cache_dir, _no_rom)
	if is_node_ready(): _apply_static_emerald_chrome(); _configure_dialogue_box()

func set_bag_pocket(pkey: String) -> void:
	if _submenus != null: _submenus.call("set_bag_pocket", pkey)

func start_with_engine(engine_obj: RefCounted, db_obj: Object = null, read_only_preview: bool = false, no_rom: bool = false, commit_ctx: Dictionary = {}) -> void:
	_engine = engine_obj; _db = db_obj; _read_only_preview = read_only_preview; _no_rom = no_rom
	_commit_ctx = commit_ctx.duplicate(true); _mega_armed = false; _pending_bag.clear()
	_outcome_committed = false; _finish_emitted = false; _victory_audio_triggered = false
	_ghost_fog_active = false; _ghost_fog_elapsed = 0.0; _ghost_fog_hold_alpha = -1.0
	_end_fade_active = false; _end_fade_elapsed = 0.0; _pending_end_snap.clear(); _last_rendered_msg_text = ""
	_local_msg_mode = ""; _local_msg_slot = -1; _local_msg_choice = ""
	if end_fade_overlay != null: end_fade_overlay.visible = false; end_fade_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	_pending_demo_stage = ""; _recorded_messages.clear(); _recorded_events.clear()
	if _animator != null: _animator.call("reset")
	if _engine != null and _engine.get("_cache_dir") != null and not str(_engine.get("_cache_dir")).is_empty():
		_cache_dir = str(_engine.get("_cache_dir"))
	if is_node_ready():
		_build_ui_once()
		_apply_static_emerald_chrome(); _configure_dialogue_box()
		_start_initial_presentation()


func _start_initial_presentation() -> void:
	var snap := _get_snapshot()
	_last_snapshot = snap
	if snap.is_empty(): return
	_ensure_battle_audio()
	if _audio != null and is_instance_valid(_audio):
		_audio.call("play_bgm", "wild_battle")
	for ev in (snap.get("last_events", []) as Array): _recorded_events.append(ev)
	if animations_enabled and _animator != null and str(snap.get("state", "")) == "INTRO":
		_apply_snapshot_background_and_cards(snap, snap.get("pre_turn_cards", {}) as Dictionary, true)
		_hide_menus(); msg_panel.visible = true
		_enqueuing_timeline = true
		_enqueue_timeline(snap.get("last_timeline", []) as Array, snap)
		_enqueuing_timeline = false
		if not is_animating(): _on_anim_queue_drained()
		return
	for m in (snap.get("pending_messages", []) as Array): _recorded_messages.append(str(m))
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
	if _animator != null: _animator.call("reset")
	var prev_anim := animations_enabled; animations_enabled = false
	var st := stage.strip_edges().to_lower()
	_ghost_fog_hold_alpha = -1.0
	_end_fade_active = false; _end_fade_elapsed = 0.0; _pending_end_snap.clear()
	_local_msg_mode = ""; _local_msg_slot = -1; _local_msg_choice = ""
	if end_fade_overlay != null:
		end_fade_overlay.visible = false; end_fade_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	if st == "ghost_fog":
		_ghost_fog_active = false; _ghost_fog_hold_alpha = GHOST_FOG_PREVIEW_ALPHA
		_refresh_from_engine(false)
		enemy_sprite.self_modulate = compute_ghost_fog_color(GHOST_FOG_PREVIEW_ALPHA)
		animations_enabled = prev_anim; return
	_ghost_fog_active = false
	_ghost_fog_elapsed = 0.0
	_ghost_fog_hold_alpha = -1.0
	if enemy_sprite != null:
		enemy_sprite.self_modulate = Color.WHITE
	_drain_messages_silently()
	match st:
		"start": _engine.call("back_to_menu")
		"moves": _engine.call("open_submenu", "FIGHT")
		"message": _engine.call("submit_player_choice", "move 1")
		"bag": _engine.call("open_submenu", "BAG")
		"party": _engine.call("open_submenu", "PARTY")
		"catch": _prepare_catch_demo_stage(); animations_enabled = prev_anim; return
		"end": _prepare_end_demo_stage(); animations_enabled = prev_anim; return
		"mega": _engine.call("open_submenu", "FIGHT"); _mega_armed = true
	_refresh_from_engine(false)
	animations_enabled = prev_anim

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
			if ls.contains("Gotcha!") or BattleTextRef.is_break_free_line(ls):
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

func _apply_snapshot_background_and_cards(snap: Dictionary, cards: Dictionary, trigger_ghost_intro: bool, final_state: bool = true) -> void:
	var fd: Dictionary = snap.get("field", {}) if snap.get("field") is Dictionary else {}
	var in_dist := bool(fd.get("in_distortion_field", snap.get("in_distortion_field", false)))
	var override_bg := str(_commit_ctx.get("battle_background", fd.get("battle_background", snap.get("battle_background", "")))).strip_edges()
	if not override_bg.is_empty():
		apply_background_id(override_bg, in_dist)
	else:
		var zid := str(fd.get("zone", snap.get("zone", "cemetery")))
		apply_zone_background(zid, in_dist, bool(fd.get("is_haunted_interior", snap.get("is_haunted_interior", false))))
	_apply_alpha_enemy_visuals(bool(snap.get("is_alpha_battle", false)))
	var ec: Dictionary = cards.get("enemy", snap.get("enemy", {})) if cards.get("enemy") is Dictionary else (snap.get("enemy", {}) as Dictionary)
	var pc: Dictionary = cards.get("player", snap.get("player", {})) if cards.get("player") is Dictionary else (snap.get("player", {}) as Dictionary)
	_vis_hp = [int(pc.get("hp", 0)), int(ec.get("hp", 0))]
	_vis_max_hp = [maxi(1, int(pc.get("max_hp", 1))), maxi(1, int(ec.get("max_hp", 1)))]
	_vis_exp_px = clampi(int(floor(clampf(float(pc.get("exp_ratio", 0.0)), 0.0, 1.0) * float(EXP_BAR_PIXELS))), 0, EXP_BAR_PIXELS)
	_render_healthbox(false, ec, final_state)
	_render_healthbox(true, pc, final_state)
	_enemy_fog_swollen = bool(ec.get("fog_swollen", false))
	if trigger_ghost_intro and animations_enabled and bool(snap.get("is_ghost_encounter", false)) and _ghost_fog_hold_alpha < 0.0:
		_ghost_fog_active = true; _ghost_fog_elapsed = 0.0; enemy_sprite.self_modulate = compute_ghost_fog_modulate(0.0)
	elif _ghost_fog_hold_alpha >= 0.0:
		_ghost_fog_active = false; enemy_sprite.self_modulate = compute_ghost_fog_color(_ghost_fog_hold_alpha)
	elif _enemy_fog_swollen:
		_ghost_fog_active = false; _ghost_fog_elapsed = 0.0; enemy_sprite.self_modulate = SWOLLEN_SPRITE_TINT
	else:
		_ghost_fog_active = false; _ghost_fog_elapsed = 0.0; enemy_sprite.self_modulate = Color.WHITE


func _exp_px_for(gr_id: int, lv: int, exp_v: int, bar_pixels: int = EXP_BAR_PIXELS) -> int:
	var total := maxi(1, bar_pixels)
	if lv >= 100: return total
	var fl := GrowthRef.exp_for_level(gr_id, lv); var nx := GrowthRef.exp_for_level(gr_id, mini(100, lv + 1))
	return clampi(int(floor(clampf(float(exp_v - fl) / float(maxi(1, nx - fl)), 0.0, 1.0) * float(total))), 0, total)


func _enqueue_timeline(timeline: Array, snap: Dictionary) -> void:
	if _animator == null: return
	var pre_cards: Dictionary = snap.get("pre_turn_cards", {}) if snap.get("pre_turn_cards") is Dictionary else {}
	var pre_party: Dictionary = pre_cards.get("party_by_dex", {}) if pre_cards.get("party_by_dex") is Dictionary else {}
	var pre_p: Dictionary = pre_cards.get("player", snap.get("player", {})) if pre_cards.get("player") is Dictionary else (snap.get("player", {}) as Dictionary)
	var pre_e: Dictionary = pre_cards.get("enemy", snap.get("enemy", {})) if pre_cards.get("enemy") is Dictionary else (snap.get("enemy", {}) as Dictionary)
	var cur_dex: Array[int] = [int(pre_p.get("dex", 0)), int(pre_e.get("dex", 0))]
	var hit_eff: Array[String] = ["normal", "normal"]
	var sidx := int(snap.get("player_sprite_index", 0))
	var ended_now := bool(snap.get("ended", false))
	var end_reason := str(snap.get("end_reason", ""))
	var winner := int(snap.get("winner", -1))
	for item_v in timeline:
		if not (item_v is Dictionary): continue
		var item: Dictionary = item_v; var ev: Dictionary = item.get("ev", {}) as Dictionary
		var msgs: Array = item.get("messages", []) as Array; var k := str(ev.get("k", ""))
		for mv in msgs: _recorded_messages.append(str(mv))
		match k:
			"intro_wild":
				cur_dex[1] = int(ev.get("dex", cur_dex[1]))
				_animator.call("enqueue_step", {"type": "intro_slide", "sprite_index": sidx, "enemy_dex": cur_dex[1]})
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
			"intro_trainer":
				_animator.call("enqueue_step", {"type": "intro_slide", "sprite_index": sidx, "is_trainer": true, "trainer_sprite": str(ev.get("trainer_sprite", "")), "trainer_pic": int(ev.get("trainer_pic", -1)), "trainer_role": str(ev.get("trainer_role", "talk"))})
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
			"trainer_send_out":
				cur_dex[1] = int(ev.get("dex", cur_dex[1]))
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false, "auto_advance": true})
				_animator.call("enqueue_step", {"type": "trainer_sendout", "dex": cur_dex[1]})
			"intro_send_out":
				cur_dex[0] = int(ev.get("dex", cur_dex[0]))
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false, "auto_advance": true})
				_animator.call("enqueue_step", {"type": "intro_sendout", "sprite_index": sidx, "dex": cur_dex[0], "ball_id": 4})
			"move":
				hit_eff = ["normal", "normal"]
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false, "auto_advance": true})
				_animator.call("enqueue_step", {"type": "move_effect", "ev": ev})
			"supereffective":
				var se_s := clampi(int(ev.get("side", 1)), 0, 1)
				hit_eff[se_s] = "super"
				for mv in msgs: _animator.call("enqueue_step", {"type": "message", "text": str(mv), "is_last": false})
			"resisted":
				var re_s := clampi(int(ev.get("side", 1)), 0, 1)
				hit_eff[re_s] = "not_effective"
				for mv in msgs: _animator.call("enqueue_step", {"type": "message", "text": str(mv), "is_last": false})
			"damage":
				var s := clampi(int(ev.get("side", 1)), 0, 1)
				var thp := int(ev.get("hp", _vis_hp[s])); var mhp := maxi(1, int(ev.get("max_hp", _vis_max_hp[s])))
				var eff := hit_eff[s]; hit_eff[s] = "normal"
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
				_animator.call("enqueue_step", {"type": "hit_blink", "side": s, "effectiveness": eff})
				_animator.call("enqueue_step", {"type": "hp_change", "side": s, "from_hp": _vis_hp[s], "to_hp": thp, "max_hp": mhp})
				_vis_hp[s] = thp; _vis_max_hp[s] = mhp
			"heal", "sethp":
				if item.has("paired"):
					if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
					for pev_v in (item["paired"] as Array):
						var pev: Dictionary = pev_v; var ps_i := clampi(int(pev.get("side", 0)), 0, 1)
						var php := int(pev.get("hp", _vis_hp[ps_i])); var pmh := maxi(1, int(pev.get("max_hp", _vis_max_hp[ps_i])))
						_animator.call("enqueue_step", {"type": "hp_change", "side": ps_i, "from_hp": _vis_hp[ps_i], "to_hp": php, "max_hp": pmh})
						_vis_hp[ps_i] = php; _vis_max_hp[ps_i] = pmh
				else:
					var s := clampi(int(ev.get("side", 0)), 0, 1)
					var thp := int(ev.get("hp", _vis_hp[s])); var mhp := maxi(1, int(ev.get("max_hp", _vis_max_hp[s])))
					_animator.call("enqueue_step", {"type": "hp_change", "side": s, "from_hp": _vis_hp[s], "to_hp": thp, "max_hp": mhp})
					_vis_hp[s] = thp; _vis_max_hp[s] = mhp
					if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
			"faint":
				var fs := clampi(int(ev.get("side", 1)), 0, 1)
				_animator.call("enqueue_step", {"type": "faint", "side": fs, "dex": cur_dex[fs]})
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
				if ended_now and fs == 1 and end_reason == "ko" and winner == 0 and not _victory_audio_triggered:
					_victory_audio_triggered = true
					_animator.call("enqueue_step", {"type": "cue", "cue": "victory_music", "payload": {"caught": false}})
			"bag":
				_animator.call("enqueue_step", {"type": "cue", "cue": "use_item", "payload": ev})
				for mv in msgs: _animator.call("enqueue_step", {"type": "message", "text": str(mv), "is_last": false})
			"status":
				_animator.call("enqueue_step", {"type": "status_set", "side": clampi(int(ev.get("side", 1)), 0, 1), "status": int(ev.get("status", 0))})
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
			"curestatus":
				_animator.call("enqueue_step", {"type": "status_set", "side": clampi(int(ev.get("side", 0)), 0, 1), "status": 0})
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
			"boost", "unboost", "setboost":
				var amt := int(ev.get("amount", 2 if k == "setboost" else 1))
				if amt > 0 or k == "setboost":
					_animator.call("enqueue_step", {"type": "stat_change", "side": clampi(int(ev.get("side", 0)), 0, 1), "stat": str(ev.get("stat", "atk")), "amount": maxi(1, amt), "is_up": (k != "unboost")})
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
			"mega":
				_animator.call("enqueue_step", {"type": "mega", "side": clampi(int(ev.get("side", 0)), 0, 1), "dex": int((snap.get("player", {}) as Dictionary).get("dex", 0)), "pokemon_id": int(ev.get("pokemon_id", 0))})
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
			"switch_out":
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false, "auto_advance": true})
				_animator.call("enqueue_step", {"type": "switch_out", "side": clampi(int(ev.get("side", 0)), 0, 1)})
			"switch", "drag":
				var s := clampi(int(ev.get("side", 0)), 0, 1); var dx := int(ev.get("dex", 0))
				if dx > 0: cur_dex[s] = dx
				var card: Dictionary = (pre_party.get(dx, snap.get("player", {})) if s == 0 else snap.get("enemy", {})) as Dictionary
				if not card.is_empty(): _vis_hp[s] = int(card.get("hp", _vis_hp[s])); _vis_max_hp[s] = maxi(1, int(card.get("max_hp", _vis_max_hp[s])))
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false, "auto_advance": true})
				if s == 0: _animator.call("enqueue_step", {"type": "switch_in", "side": 0, "dex": dx, "card": card})
				else:
					_animator.call("enqueue_step", {"type": "apply_card", "side": 1, "card": card})
					if dx > 0: _animator.call("enqueue_step", {"type": "cue", "cue": "cry", "payload": {"side": 1, "dex": dx}})
			"ball":
				var post_msgs: Array = []; var pre_msgs: Array = []
				for mv in msgs:
					var ms := str(mv)
					if ms.begins_with("You threw") or ms.contains("critical capture"): pre_msgs.append(ms)
					else: post_msgs.append(ms)
				for pm in pre_msgs: _animator.call("enqueue_step", {"type": "message", "text": str(pm), "is_last": false, "auto_advance": true})
				var was_caught := bool(ev.get("caught", false))
				_animator.call("enqueue_step", {"type": "catch", "item_id": int(ev.get("item_id", 4)), "shakes": int(ev.get("shakes", 0)), "caught": was_caught, "enemy_dex": cur_dex[1]})
				if was_caught and not _victory_audio_triggered:
					_victory_audio_triggered = true
					_animator.call("enqueue_step", {"type": "cue", "cue": "victory_music", "payload": {"caught": true}})
				for qm in post_msgs: _animator.call("enqueue_step", {"type": "message", "text": str(qm), "is_last": false})
			"run":
				_animator.call("enqueue_step", {"type": "cue", "cue": "run", "payload": ev})
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
			"exp_gain":
				var er: Dictionary = ev.get("exp_result", {}) as Dictionary
				if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false, "auto_advance": bool(ev.get("is_active", false))})
				if bool(ev.get("is_active", false)):
					var gr := int(er.get("growth_rate_id", GrowthRef.GROWTH_MEDIUM_SLOW))
					var olv := int(er.get("old_level", 1)); var nlv := int(er.get("new_level", olv))
					var fpx := _exp_px_for(gr, olv, int(er.get("old_exp", 0)))
					var tpx := EXP_BAR_PIXELS if nlv > olv else _exp_px_for(gr, nlv, int(er.get("new_exp", 0)))
					var fpx_t := _exp_px_for(gr, olv, int(er.get("old_exp", 0)), EmeraldBattleAnimatorRef.EXP_TIMING_BAR_PX)
					var tpx_t := EmeraldBattleAnimatorRef.EXP_TIMING_BAR_PX if nlv > olv else _exp_px_for(gr, nlv, int(er.get("new_exp", 0)), EmeraldBattleAnimatorRef.EXP_TIMING_BAR_PX)
					_animator.call("enqueue_step", {"type": "exp_fill", "from_px": fpx, "to_px": tpx, "timing_from_px": fpx_t, "timing_to_px": tpx_t})
			"level_up":
				var er: Dictionary = ev.get("exp_result", {}) as Dictionary
				if bool(ev.get("is_active", false)):
					var nstats: Dictionary = er.get("new_stats", {}) as Dictionary
					var ndeltas: Dictionary = er.get("stat_deltas", {}) as Dictionary
					var nlv := int(er.get("new_level", 1)); var gr := int(er.get("growth_rate_id", GrowthRef.GROWTH_MEDIUM_SLOW))
					_animator.call("enqueue_step", {"type": "level_up_flash", "new_level": nlv, "new_hp": _vis_hp[0] + maxi(0, int(ndeltas.get("hp", 0))), "new_max_hp": int(nstats.get("hp", _vis_max_hp[0]))})
					if not msgs.is_empty(): _animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
					_animator.call("enqueue_step", {"type": "level_up_box", "stat_deltas": ndeltas, "new_stats": nstats})
					var rem_px := _exp_px_for(gr, nlv, int(er.get("new_exp", 0)))
					var rem_t := _exp_px_for(gr, nlv, int(er.get("new_exp", 0)), EmeraldBattleAnimatorRef.EXP_TIMING_BAR_PX)
					if rem_px > 0: _animator.call("enqueue_step", {"type": "exp_fill", "from_px": 0, "to_px": rem_px, "timing_from_px": 0, "timing_to_px": rem_t})
				elif not msgs.is_empty():
					_animator.call("enqueue_step", {"type": "message", "text": str(msgs[0]), "is_last": false})
			"pending_move_learn", "pending_evolution":
				pass # Handled interactively by PostBattleFlow right after battle_finished.
			_:
				for mv in msgs: _animator.call("enqueue_step", {"type": "message", "text": str(mv), "is_last": false})


func _on_anim_queue_drained() -> void:
	if _enqueuing_timeline: return
	if _local_msg_mode == "move_refusal":
		var ret_slot := _local_msg_slot
		_local_msg_mode = ""; _local_msg_slot = -1; _local_msg_choice = ""
		_restore_fight_menu_after_refusal(ret_slot)
		return
	if _local_msg_mode == "struggle_submit":
		var ch := _local_msg_choice
		_local_msg_mode = ""; _local_msg_slot = -1; _local_msg_choice = ""
		_submit_choice(ch if not ch.is_empty() else "move 1")
		return
	if _engine != null and _engine.has_method("acknowledge_messages"): _engine.call("acknowledge_messages")
	_refresh_from_engine(false)


static func _get_real_moves(moves: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mv in moves:
		if mv is Dictionary and not bool((mv as Dictionary).get("is_struggle", false)):
			out.append(mv as Dictionary)
	return out


static func _get_struggle_entry(moves: Array) -> Dictionary:
	if moves.is_empty(): return {}
	var last_v: Variant = moves[moves.size() - 1]
	if last_v is Dictionary and bool((last_v as Dictionary).get("is_struggle", false)):
		return last_v as Dictionary
	return {}


static func _is_btn_unusable(btn: Button) -> bool:
	return btn == null or not is_instance_valid(btn) or btn.disabled or bool(btn.get_meta("unusable", false))


func _show_local_strip_message(line: String, mode: String, return_slot: int = -1, submit_choice: String = "") -> void:
	_local_msg_mode = mode; _local_msg_slot = return_slot; _local_msg_choice = submit_choice
	_hide_menus(); msg_panel.visible = true
	if _animator != null:
		_enqueuing_timeline = true
		_animator.call("enqueue_step", {"type": "message", "text": line, "is_last": true})
		if not animations_enabled:
			_animator.call("finish_or_advance_text")
		_enqueuing_timeline = false
		if not is_animating(): _on_anim_queue_drained()
	else:
		_render_msg_window_text(line, false)


func _restore_fight_menu_after_refusal(ret_slot: int) -> void:
	msg_panel.visible = false; fight_menu.visible = true; _back_hovered = false
	if not _focus_buttons.is_empty():
		_focus_index = clampi(ret_slot, 0, _focus_buttons.size() - 1)
	mega_line.set_pressed_no_signal(_mega_armed)
	_render_back_button(); _render_mega_line(); _update_focus_visuals()


func _refresh_from_engine(trigger_ghost_intro: bool = false) -> void:
	if _engine == null or not is_node_ready(): return
	_build_ui_once()
	var snap := _get_snapshot()
	_last_snapshot = snap
	if snap.is_empty(): return
	_apply_snapshot_background_and_cards(snap, {}, trigger_ghost_intro)
	if bool(snap.get("ended", false)):
		_commit_if_ended(); snap = _get_snapshot(); _last_snapshot = snap
	var msgs: Array = snap.get("pending_messages", []) if snap.get("pending_messages") is Array else []
	var st := str(snap.get("state", "MENU"))
	if not msgs.is_empty() and (st == "INTRO" or st == "MESSAGE_QUEUE" or st == "ENDED"):
		_hide_menus(); msg_panel.visible = true; _active_dialogue_open = true; dialogue_box.call("open_lines", msgs); return
	if bool(dialogue_box.call("is_open")):
		_active_dialogue_open = false; dialogue_box.visible = false
	if st == "ENDED":
		_show_ended_dock(snap); return
	_render_dock(st, snap)


func _build_weariness_bar_texture(stamina: int, stamina_max: int) -> ImageTexture:
	var fill_top := Color8(255, 90, 57, 255) if stamina <= 15 else (Color8(255, 231, 57, 255) if stamina < 40 else Color8(115, 255, 173, 255))
	var fill_bot := Color8(173, 66, 74, 255) if stamina <= 15 else (Color8(206, 173, 8, 255) if stamina < 40 else Color8(90, 214, 132, 255))
	var filled := clampi(int(floor(float(maxi(0, stamina)) * float(EXP_BAR_PIXELS) / float(maxi(1, stamina_max)))), 0, EXP_BAR_PIXELS)
	if stamina > 0 and filled == 0: filled = 1
	return _build_two_tone_bar_texture(EXP_BAR_PIXELS, 2, filled, fill_top, fill_bot)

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

func _render_healthbox(is_player: bool, bd: Dictionary, final_state: bool = true) -> void:
	var hb := player_hb if is_player else enemy_hb; var g := int(bd.get("gender", 0))
	var nm_full := _resolve_healthbox_name(bd) + ("♂" if g == 1 else ("♀" if g == 2 else ""))
	if not is_player and bool(bd.get("fog_swollen", false)):
		nm_full = "Swollen " + nm_full
	(hb.get_node("NameBox") as TextureRect).texture = EmeraldFontRef.render_text_texture(nm_full, INK_WHITE, SHADOW_DARK, "normal", 0, 0, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom, true)
	(hb.get_node("LevelBox") as TextureRect).texture = EmeraldFontRef.render_text_texture("%s%d" % [EmeraldFontRef.LV_TOKEN, int(bd.get("level", 1))], INK_WHITE, SHADOW_DARK, "normal", 32, 0, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
	var hp := maxi(0, int(bd.get("hp", 0))); var mhp := maxi(1, int(bd.get("max_hp", 1)))
	var hpm := compute_hp_bar_metrics(hp, mhp); var tier := str(hpm["tier"])
	var cols: Array = HP_BAR_COLORS.get(tier, HP_BAR_COLORS["red"]) as Array
	(hb.get_node("HpBar") as TextureRect).texture = _build_two_tone_bar_texture(HP_BAR_PIXELS, 4, int(hpm["pixels"]), cols[0] as Color, cols[1] as Color)
	var has_status := _render_status_icon(hb.get_node("StatusIcon") as TextureRect, str(bd.get("status_label", "")))
	if not is_player:
		(hb.get_node("CaughtBallIcon") as TextureRect).visible = bool(_last_snapshot.get("is_wild", true)) and bool(bd.get("species_caught", false)) and not has_status
	else:
		(hb.get_node("HpNumbers") as TextureRect).texture = EmeraldFontRef.render_text_texture("%d/%d" % [hp, mhp], INK_WHITE, SHADOW_DARK, "normal", 64, 0, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
		var exp_px := clampi(int(floor(clampf(float(bd.get("exp_ratio", 0.0)), 0.0, 1.0) * float(EXP_BAR_PIXELS))), 0, EXP_BAR_PIXELS)
		(hb.get_node("ExpBar") as TextureRect).texture = _build_two_tone_bar_texture(EXP_BAR_PIXELS, 2, exp_px, EXP_BAR_COLORS[0], EXP_BAR_COLORS[1])
		(hb.get_node("WearinessBar") as TextureRect).texture = _build_weariness_bar_texture(int(bd.get("stamina", 100)), int(bd.get("stamina_max", 100)))
	var is_fainted := bool(bd.get("fainted", false)) or hp <= 0
	if is_fainted:
		hb.visible = false
	var sp_rect := player_sprite if is_player else enemy_sprite
	sp_rect.visible = not (is_fainted or (final_state and (not is_player) and str(_last_snapshot.get("end_reason", "")) == "caught"))
	var tex := _load_battler_sprite(not is_player, bd)
	sp_rect.texture = tex; sp_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not is_player:
		sp_rect.material = _get_alpha_outline_material() if _is_alpha_enemy_ui else null
	sp_rect.self_modulate = Color.WHITE; sp_rect.size = Vector2(96.0, 96.0)
	sp_rect.scale = Vector2.ONE if is_player else OPP_SPRITE_SCALE
	var bounds := _measure_texture_vertical_bounds(tex)
	sp_rect.position = compute_battler_sprite_origin(is_player, bounds.y)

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
	msg_panel.visible = false
	for k in ["main_menu", "fight_menu"]:
		(_ui[k] as Control).visible = false
	if _submenus != null: _submenus.call("hide_all")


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
	action_prompt.texture = _render_vcentered_text_texture("What will %s do?" % pname, 600, 32)
	for i in range(3): _main_buttons[i].disabled = false
	_main_buttons[3].disabled = not (bool(snap.get("is_wild", true)) and (bool(snap.get("can_flee", true)) or bool(snap.get("is_alpha_battle", false))))
	_focus_buttons = _main_buttons.duplicate(); _render_action_labels()


func _render_fight_menu(snap: Dictionary) -> void:
	fight_menu.visible = true; _back_hovered = false
	var moves: Array = snap.get("moves", []) if snap.get("moves") is Array else []
	var real_moves: Array[Dictionary] = _get_real_moves(moves)
	for i in range(4):
		var btn := _move_buttons[i]
		if i < real_moves.size():
			var md: Dictionary = real_moves[i]
			var usable := bool(md.get("usable", (not bool(md.get("disabled", false))) and int(md.get("pp", 0)) > 0))
			btn.disabled = false
			btn.set_meta("unusable", not usable)
			_focus_buttons.append(btn)
		else:
			btn.disabled = true
			btn.set_meta("unusable", false)
	var can_mega := bool(snap.get("can_mega_evo", false)) and bool(snap.get("has_keystone", false))
	mega_line.visible = can_mega; mega_line.disabled = not can_mega
	if not can_mega: _mega_armed = false
	mega_line.set_pressed_no_signal(_mega_armed)
	_render_move_buttons(moves); _render_back_button(); _render_mega_line()


func _render_move_buttons(moves_override: Variant = null) -> void:
	var raw_moves: Array = moves_override as Array if moves_override is Array else (_last_snapshot.get("moves", []) if _last_snapshot.get("moves") is Array else [])
	var real_moves: Array[Dictionary] = _get_real_moves(raw_moves)
	var fb := get_focused_button(); var sel_idx := maxi(0, _move_buttons.find(fb)) if fb != null else 0
	for i in range(4):
		var btn := _move_buttons[i]; var tr := btn.get_node_or_null("LabelTex") as TextureRect
		if tr == null: continue
		if i < real_moves.size():
			tr.texture = _build_move_button_texture(real_moves[i], i == sel_idx, _is_btn_unusable(btn))
		else:
			tr.texture = _build_move_button_texture({}, false, true)


func _render_mega_line() -> void:
	var tr := mega_line.get_node_or_null("LabelTex") as TextureRect
	if tr == null: return
	var img := _build_cut_panel_image(100, 22, MEGA_ARMED_BG if _mega_armed else BTN_FILL, MEGA_ARMED_BORDER if _mega_armed else BTN_EDGE, true, true)
	var txt := EmeraldFontRef.render_text_image("MEGA", INK_DARK if _mega_armed else MEGA_IDLE_FG, MEGA_ARMED_SHADOW if _mega_armed else SHADOW_DARK, "normal", 100, 0, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	_blend_clamped(img, txt, Vector2i(0, 5))
	tr.texture = ImageTexture.create_from_image(img)


func _refresh_selected_move_info() -> void:
	if not fight_menu.visible: return
	var raw_moves: Array = _last_snapshot.get("moves", []) if _last_snapshot.get("moves") is Array else []
	var real_moves: Array[Dictionary] = _get_real_moves(raw_moves)
	var fb := get_focused_button(); var slot := maxi(0, _move_buttons.find(fb)) if fb != null else 0
	if slot < real_moves.size():
		move_type_label.texture = _build_type_tag_texture(str(real_moves[slot].get("type", "normal")))
	else: move_type_label.texture = null


func _render_bag_menu(snap: Dictionary) -> void:
	if _submenus != null: _submenus.call("render_bag", snap, false)

func _render_party_menu(snap: Dictionary, force_switch: bool, bag_target: bool) -> void:
	if _submenus != null: _submenus.call("render_party", snap, force_switch, bag_target, str(_pending_bag.get("name", "")))


func _show_ended_dock(snap: Dictionary) -> void:
	if _finish_emitted or _end_fade_active: return
	_hide_menus(); msg_panel.visible = true
	var r := str(snap.get("end_reason", ""))
	if _audio != null and is_instance_valid(_audio):
		if r == "caught" and not _victory_audio_triggered:
			_victory_audio_triggered = true; anim_cue.emit("victory_music", {"caught": true})
		elif r == "ko" and int(snap.get("winner", -1)) == 0 and not _victory_audio_triggered:
			_victory_audio_triggered = true; anim_cue.emit("victory_music", {"caught": false})
		elif r == "player_fled" or int(snap.get("winner", -1)) == 1:
			_audio.call("stop_bgm")
	_focus_buttons.clear(); _focus_index = -1
	if animations_enabled and end_fade_overlay != null:
		_end_fade_active = true; _end_fade_elapsed = 0.0; _pending_end_snap = snap.duplicate(false)
		end_fade_overlay.visible = true; end_fade_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	else:
		if end_fade_overlay != null:
			end_fade_overlay.visible = true; end_fade_overlay.color = Color(0.0, 0.0, 0.0, 1.0)
		_emit_finished_once(snap)

func _commit_if_ended() -> void:
	if _outcome_committed or _engine == null or not bool(_get_snapshot().get("ended", false)): return
	_outcome_committed = true
	if _engine.has_method("commit_outcome_to_db"):
		_engine.call("commit_outcome_to_db", null if _read_only_preview else _db, _commit_ctx)

func _emit_finished_once(snap: Dictionary) -> void:
	if _finish_emitted: return
	_finish_emitted = true
	var fd: Dictionary = snap.get("field", {}) if snap.get("field") is Dictionary else {}
	battle_finished.emit({
		"ended": true, "winner": int(snap.get("winner", -1)), "end_reason": str(snap.get("end_reason", "")),
		"pending_move_learns": snap.get("pending_move_learns", []), "pending_evolutions": snap.get("pending_evolutions", []),
		"zone": str(fd.get("zone", snap.get("zone", "plain"))),
		"is_haunted_interior": bool(fd.get("is_haunted_interior", snap.get("is_haunted_interior", false))),
		"in_distortion_field": bool(fd.get("in_distortion_field", snap.get("in_distortion_field", false))),
	})

func _open_menu(m: String) -> void:
	if _engine == null or _active_dialogue_open or is_animating(): return
	anim_cue.emit("menu_select", {"menu": m})
	_mega_armed = false; _pending_bag.clear()
	if m == "FIGHT":
		var snap := _get_snapshot()
		if not snap.is_empty(): _last_snapshot = snap
		var moves: Array = _last_snapshot.get("moves", []) if _last_snapshot.get("moves") is Array else []
		var struggle := _get_struggle_entry(moves)
		var can_mega := bool(_last_snapshot.get("can_mega_evo", false)) and bool(_last_snapshot.get("has_keystone", false))
		if not struggle.is_empty() and not can_mega:
			var pname := _resolve_healthbox_name(_last_snapshot.get("player", {}) if _last_snapshot.get("player") is Dictionary else {})
			var line := TextTokensRef.resolve(BattleTextRef.no_moves_left(pname), _cache_dir)
			_show_local_strip_message(line, "struggle_submit", -1, str(struggle.get("choice", "move 1")))
			return
	_engine.call("open_submenu", m); _refresh_from_engine(false)

func _on_run_pressed() -> void:
	if _engine != null and not _active_dialogue_open and not is_animating():
		anim_cue.emit("menu_select", {"action": "run"}); _submit_choice("run")

func _on_move_pressed(slot_idx: int) -> void:
	if _engine == null or _active_dialogue_open or is_animating(): return
	var raw_moves: Array = _last_snapshot.get("moves", []) if _last_snapshot.get("moves") is Array else []
	var real_moves: Array[Dictionary] = _get_real_moves(raw_moves)
	if slot_idx < 0 or slot_idx >= real_moves.size(): return
	anim_cue.emit("menu_select", {"move_slot": slot_idx})
	var struggle := _get_struggle_entry(raw_moves)
	if not struggle.is_empty():
		var fb_choice := str(struggle.get("choice", "move 1"))
		var ch_s := "%s%s" % [fb_choice, " mega" if _mega_armed else ""]
		_mega_armed = false; _submit_choice(ch_s); return
	var md: Dictionary = real_moves[slot_idx]
	var usable := bool(md.get("usable", (not bool(md.get("disabled", false))) and int(md.get("pp", 0)) > 0))
	if not usable:
		var pname := _resolve_healthbox_name(_last_snapshot.get("player", {}) if _last_snapshot.get("player") is Dictionary else {})
		var raw_line := BattleTextRef.selection_refusal_line(pname, md)
		if raw_line.is_empty():
			raw_line = BattleTextRef._fmt_cant(pname, "cond_50", int(md.get("move_id", 0)))
		var line := TextTokensRef.resolve(raw_line, _cache_dir)
		_show_local_strip_message(line, "move_refusal", slot_idx)
		return
	var base_choice := str(md.get("choice", "move %d" % (slot_idx + 1)))
	var ch := "%s%s" % [base_choice, " mega" if _mega_armed else ""]; _mega_armed = false; _submit_choice(ch)

func _on_bag_item_pressed(iid: int, iname: String, needs_target: bool, prefix: String) -> void:
	if _engine == null or _active_dialogue_open: return
	anim_cue.emit("menu_select", {"bag_item_id": iid})
	var base_ch := prefix if prefix.contains(" ") else ("%s %d" % [prefix, iid])
	if not needs_target: _submit_choice(base_ch); return
	_pending_bag = {"id": iid, "name": iname, "prefix": base_ch}; _refresh_from_engine(false)

func _on_party_slot_pressed(slot_idx: int) -> void:
	if _engine == null or _active_dialogue_open: return
	anim_cue.emit("menu_select", {"party_slot": slot_idx})
	if not _pending_bag.is_empty():
		var ch := "%s %d" % [str(_pending_bag["prefix"]), slot_idx + 1]
		_pending_bag.clear()
		var res := _submit_choice(ch)
		if not bool(res.get("ok", false)) and _submenus != null:
			_submenus.call("set_party_prompt", str(res.get("error", "Cannot use that item here.")))
		return
	_submit_choice("switch %d" % (slot_idx + 1))

func _on_back_pressed() -> void:
	if _engine != null and not _active_dialogue_open:
		anim_cue.emit("menu_cancel", {})
		_mega_armed = false; _pending_bag.clear(); _engine.call("back_to_menu"); _refresh_from_engine(false)

func _on_party_back_pressed() -> void:
	if _engine == null or _active_dialogue_open: return
	if not _pending_bag.is_empty(): anim_cue.emit("menu_cancel", {}); _pending_bag.clear(); _engine.call("open_submenu", "BAG"); _refresh_from_engine(false); return
	_on_back_pressed()

func _submit_choice(choice_str: String) -> Dictionary:
	if _engine == null: return {"ok": false}
	var res_v: Variant = _engine.call("submit_player_choice", choice_str)
	var res: Dictionary = res_v as Dictionary if res_v is Dictionary else {"ok": false}
	if bool(res.get("ok", false)) or not (res.get("messages", []) as Array).is_empty():
		for ev in (res.get("events", []) as Array): _recorded_events.append(ev)
		if bool(res.get("ended", false)): _commit_if_ended()
		var snap := _get_snapshot(); _last_snapshot = snap
		if animations_enabled and _animator != null:
			_apply_snapshot_background_and_cards(snap, snap.get("pre_turn_cards", {}) as Dictionary, false, false)
			_hide_menus(); msg_panel.visible = true
			_enqueuing_timeline = true
			_enqueue_timeline(snap.get("last_timeline", []) as Array, snap)
			if bool(snap.get("ended", false)):
				var out_tl: Array = (snap.get("last_outcome", {}) as Dictionary).get("outcome_timeline", []) as Array
				if not out_tl.is_empty(): _enqueue_timeline(out_tl, snap)
			_enqueuing_timeline = false
			if not is_animating(): _on_anim_queue_drained()
		else:
			for m in (snap.get("pending_messages", []) as Array): _recorded_messages.append(str(m))
			_refresh_from_engine(false)
	return res

func _on_dialogue_panel_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if is_animating():
			if _animator != null and bool(_animator.call("is_busy")): _animator.call("handle_confirm_input")
			get_viewport().set_input_as_handled(); return
		if _active_dialogue_open:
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
	if main_menu.visible:
		_render_action_labels()
	elif fight_menu.visible:
		_render_move_buttons()
		_refresh_selected_move_info()

func _on_button_hovered(btn: Button) -> void:
	if _active_dialogue_open or is_animating() or btn == null or not is_instance_valid(btn) or _is_btn_unusable(btn) or not btn.visible:
		return
	var idx := _focus_buttons.find(btn)
	if idx >= 0 and idx != _focus_index:
		_focus_index = idx
		_update_focus_visuals()

func _focus_first_enabled() -> void:
	_focus_index = -1
	for i in range(_focus_buttons.size()):
		var b := _focus_buttons[i]
		if b != null and is_instance_valid(b) and b.visible and not _is_btn_unusable(b):
			_focus_index = i
			break
	if _focus_index < 0 and fight_menu.visible and not _focus_buttons.is_empty():
		_focus_index = 0
	_update_focus_visuals()

func _move_focus(dx: int, dy: int) -> void:
	if _focus_buttons.is_empty() or _focus_index < 0 or _focus_index >= _focus_buttons.size(): return
	var col := _focus_index & 1
	var row := _focus_index >> 1
	var next := -1
	if dx > 0 and dy == 0 and col == 0: next = _focus_index ^ 1
	elif dx < 0 and dy == 0 and col == 1: next = _focus_index ^ 1
	elif dy > 0 and dx == 0 and row == 0: next = _focus_index ^ 2
	elif dy < 0 and dx == 0 and row == 1: next = _focus_index ^ 2
	else: return
	if next < 0 or next >= _focus_buttons.size(): return
	var b := _focus_buttons[next]
	if b == null or not is_instance_valid(b) or not b.visible: return
	if not fight_menu.visible and b.disabled: return
	_focus_index = next; _update_focus_visuals(); anim_cue.emit("menu_move", {"index": next})

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _engine == null or not (event is InputEventKey): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo: return
	if is_animating():
		if ke.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z]:
			if _animator != null and bool(_animator.call("is_busy")): _animator.call("handle_confirm_input")
			get_viewport().set_input_as_handled()
		elif ke.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_W, KEY_A, KEY_S, KEY_D, KEY_ESCAPE, KEY_X, KEY_M, KEY_1, KEY_2, KEY_3, KEY_4]:
			get_viewport().set_input_as_handled()
		return
	if _active_dialogue_open:
		if ke.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_W, KEY_A, KEY_S, KEY_D, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z, KEY_ESCAPE, KEY_X, KEY_M, KEY_1, KEY_2, KEY_3, KEY_4]:
			get_viewport().set_input_as_handled()
		return
	if _submenus != null:
		if bool(_submenus.call("handle_party_key", ke.keycode)) or bool(_submenus.call("handle_bag_key", ke.keycode)):
			get_viewport().set_input_as_handled(); return
	match ke.keycode:
		KEY_RIGHT, KEY_D: _move_focus(1, 0); get_viewport().set_input_as_handled()
		KEY_LEFT, KEY_A: _move_focus(-1, 0); get_viewport().set_input_as_handled()
		KEY_DOWN, KEY_S: _move_focus(0, 1); get_viewport().set_input_as_handled()
		KEY_UP, KEY_W: _move_focus(0, -1); get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			if _focus_index >= 0 and _focus_index < _focus_buttons.size():
				var b := _focus_buttons[_focus_index]
				if b != null and is_instance_valid(b) and b.visible and not b.disabled:
					if b.toggle_mode: b.button_pressed = not b.button_pressed
					else: b.pressed.emit()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE, KEY_X:
			if (_ui["fight_menu"] as Control).visible: _on_back_pressed(); get_viewport().set_input_as_handled()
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

func _step_ghost_fog(delta: float) -> void:
	if _ghost_fog_active and enemy_sprite != null:
		_ghost_fog_elapsed += delta
		var t := 1.0 if _ghost_fog_elapsed >= GHOST_FOG_DURATION_SEC - 0.0001 else clampf(_ghost_fog_elapsed / GHOST_FOG_DURATION_SEC, 0.0, 1.0)
		enemy_sprite.self_modulate = compute_ghost_fog_modulate(t)
		if t >= 1.0:
			_ghost_fog_active = false; enemy_sprite.self_modulate = SWOLLEN_SPRITE_TINT if _enemy_fog_swollen else Color.WHITE

func _step_end_fade(delta: float) -> void:
	if not _end_fade_active: return
	_end_fade_elapsed += delta
	var t := 1.0 if _end_fade_elapsed >= END_FADE_DURATION_SEC - 0.0001 else clampf(_end_fade_elapsed / END_FADE_DURATION_SEC, 0.0, 1.0)
	if end_fade_overlay != null:
		end_fade_overlay.visible = true; end_fade_overlay.color = Color(0.0, 0.0, 0.0, t)
	if t >= 1.0:
		_end_fade_active = false
		var done_snap := _pending_end_snap; _pending_end_snap = {}
		_emit_finished_once(done_snap)

func _process(delta: float) -> void:
	_step_ghost_fog(delta)
	if _end_fade_active:
		_step_end_fade(delta)
		return
	if _animator != null and bool(_animator.call("is_busy")): _animator.call("tick", delta)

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
