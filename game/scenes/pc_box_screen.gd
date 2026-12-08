class_name PcBoxScreen
extends Control

## 960x640 (1:1 Emerald letter size) PC Box Screen & Remote "Send to PC" (Item 155, M216, Decision 115).
## Dark battle-style cut-corner panels, single-page summary, x2 box icons; all DB mutations delegate to PcBoxService.

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BattleAudioRef := preload("res://ui/battle_audio.gd")
const PcBoxServiceRef := preload("res://home/pc_box_service.gd")
const StatsRef := preload("res://creatures/stats.gd")
const MintsRef := preload("res://creatures/mints.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")

signal closed()
signal party_or_box_changed(action: String, result: Dictionary)
signal anim_cue(cue_name: String, payload: Dictionary)

const BOX_COUNT: int = PcBoxServiceRef.PC_BOX_COUNT; const BOX_SLOTS: int = PcBoxServiceRef.PC_BOX_SLOTS
const BOX_COLS: int = 6; const BOX_ROWS: int = 5; const PARTY_SLOTS: int = PcBoxServiceRef.MAX_PARTY_SIZE
const MAX_FILTER_NAME_LEN: int = 16; const MINI_ICON_CACHE_MAX: int = 192
const MODE_BROWSE := "browse"; const MODE_ACTION := "action"; const MODE_HOLDING := "holding"
const MODE_FILTER := "filter"; const MODE_RELEASE_1 := "release_1"; const MODE_RELEASE_2 := "release_2"

const RECT_PARTY_HEADER := Rect2(8, 8, 304, 24); const RECT_BOX_HEADER := Rect2(320, 8, 440, 24)
const RECT_PREV_BOX_BTN := Rect2(320, 8, 32, 24); const RECT_NEXT_BOX_BTN := Rect2(728, 8, 32, 24)
const RECT_FILTER_BTN := Rect2(768, 8, 184, 24)
const RECT_PARTY_PANEL := Rect2(8, 40, 304, 384); const RECT_BOX_PANEL := Rect2(320, 40, 632, 384)
const RECT_LOCKED_BADGE := Rect2(256, 362, 120, 20) # screen (576, 402, 120, 20)
const RECT_SUMMARY_PANEL := Rect2(8, 432, 944, 200); const RECT_STATUS_BANNER := Rect2(16, 600, 928, 24)
const RECT_FILTER_POPUP := Rect2(344, 120, 400, 160)
const RECT_CONFIRM_MSG := Rect2(8, 432, 944, 200); const RECT_CONFIRM_CHOICE := Rect2(816, 448, 120, 64)
const RECT_SUMMARY_PORTRAIT := Rect2(16, 16, 104, 176); const RECT_SUMMARY_SHINY_PIP := Rect2(4, 4, 8, 8)
const RECT_SUMMARY_ABILITY := Rect2(352, 31, 216, 16); const RECT_SUMMARY_ITEM := Rect2(352, 71, 216, 16)
const RECT_SUMMARY_MEMOIR := Rect2(352, 111, 216, 16)
const RECT_SUMMARY_MOVES: Array[Rect2] = [
	Rect2(576, 30, 352, 20), Rect2(576, 52, 352, 20), Rect2(576, 74, 352, 20), Rect2(576, 96, 352, 20),
]
const KEY_LINE_BROWSE := "Enter  menu       Q / E  other box       F  filter       X  close"
const KEY_LINE_HOLDING := "Enter  place       X  cancel"
const KEY_LINE_FILTER := "Enter  menu       Q / E  other box       Tab  next match       F  filter       X  close"

const FILL_BG := Color8(24, 28, 40, 255); const FILL_BG_STRIPE := Color8(28, 32, 46, 255)
const FILL_PANEL := Color8(18, 22, 34, 255); const EDGE_PANEL := Color8(110, 120, 150, 255)
const FILL_BUTTON := Color8(44, 50, 68, 255); const EDGE_BUTTON := Color8(96, 106, 134, 255)
const FILL_HIGHLIGHT := Color8(70, 66, 60, 255); const EDGE_CURSOR := Color8(255, 115, 49, 255)
const FILL_FAINT := Color8(92, 52, 40, 255); const FILL_FAINT_SEL := Color8(120, 70, 52, 255)
const FILL_EMPTY_SLOT := Color8(30, 34, 48, 255)
const FILL_CELL := Color8(36, 42, 58, 255); const EDGE_CELL := Color8(60, 68, 90, 255)
const FILL_POPUP := Color8(30, 34, 48, 255)
const FILL_FILTER_ACTIVE := Color8(186, 128, 24, 255)
const EDGE_HOLD := Color8(64, 232, 192, 255); const EDGE_MATCH := Color8(255, 224, 64, 255)
const FILL_LOCK_BADGE := Color8(68, 44, 38, 255); const EDGE_LOCK_BADGE := Color8(224, 168, 92, 255)

const INK_WHITE := Color8(255, 255, 255, 255); const SHADOW_DARK := Color8(40, 40, 56, 255)
const INK_MUTED := Color8(168, 172, 190, 255); const INK_HP := Color8(248, 176, 64, 255)
const INK_REMOTE := Color8(255, 228, 132, 255); const INK_DISABLED := Color8(148, 148, 156, 255)
const INK_WARN := Color8(248, 88, 56, 255); const HP_EMPTY := Color8(64, 64, 80, 255)
const UNKNOWN_TYPE_COLOR := Color8(150, 150, 150, 255)
const HP_BAR_COLORS: Dictionary = {
	"green": [Color8(112, 248, 168, 255), Color8(88, 208, 128, 255)],
	"yellow": [Color8(248, 224, 56, 255), Color8(200, 168, 8, 255)],
	"red": [Color8(248, 88, 56, 255), Color8(168, 64, 72, 255)],
}
const PIP_ITEM_FILL := Color8(248, 208, 48, 255); const PIP_ITEM_EDGE := Color8(120, 96, 24, 255)
const PIP_SHINY_FILL := Color8(255, 248, 148, 255); const PIP_SHINY_EDGE := Color8(216, 124, 24, 255)
const PIP_FAINT_FILL := Color8(224, 64, 48, 255); const PIP_FAINT_EDGE := Color8(96, 24, 16, 255)
const DIM_PARTY := Color(0.62, 0.62, 0.68, 0.55); const DIM_BOX := Color(0.55, 0.55, 0.62, 0.42)

const TYPE_ORDER: Array[String] = [
	"normal", "fighting", "flying", "poison", "ground", "rock",
	"bug", "ghost", "steel", "fire", "water", "grass",
	"electric", "psychic", "ice", "dragon", "dark", "fairy",
]
const TYPE_COLORS: Dictionary = {
	"normal": Color8(168, 168, 120, 255), "fire": Color8(240, 128, 48, 255), "water": Color8(104, 144, 240, 255), "electric": Color8(248, 208, 48, 255),
	"grass": Color8(120, 200, 80, 255), "ice": Color8(152, 216, 216, 255), "fighting": Color8(192, 48, 40, 255), "poison": Color8(160, 64, 160, 255),
	"ground": Color8(224, 192, 104, 255), "flying": Color8(168, 144, 240, 255), "psychic": Color8(248, 88, 136, 255), "bug": Color8(168, 184, 32, 255),
	"rock": Color8(184, 160, 56, 255), "ghost": Color8(112, 88, 152, 255), "dragon": Color8(112, 56, 248, 255), "dark": Color8(112, 88, 72, 255),
	"steel": Color8(184, 184, 208, 255), "fairy": Color8(238, 153, 172, 255),
}
const STATUS_LABELS: Dictionary = {1: "PAR", 2: "SLP", 3: "FRZ", 4: "BRN", 5: "PSN", 6: "TOX", 7: "FNT"}
const STATUS_COLORS: Dictionary = {
	"PAR": Color8(184, 184, 24, 255), "SLP": Color8(136, 140, 156, 255), "FRZ": Color8(104, 176, 216, 255),
	"BRN": Color8(232, 96, 48, 255), "PSN": Color8(168, 72, 168, 255), "TOX": Color8(136, 56, 152, 255),
	"FNT": Color8(208, 72, 40, 255),
}
const NEUTRAL_NATURE_LABELS: Dictionary = {0: "Hardy", 6: "Docile", 18: "Bashful", 24: "Quirky"}
const STAT_SHORT: Array[String] = ["Atk", "Def", "Spe", "SpA", "SpD"]

static var _nature_to_mint: Dictionary = {}
static var _mini_icon_cache: Dictionary = {}
static var _mini_icon_order: Array[String] = []

@onready var emerald_canvas: Control = $EmeraldCanvas

var _db: Object = null; var _at_home: bool = true; var _pc_sealed: bool = false
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false
var _battle_audio: Node = null; var _owned_audio: Node = null; var _ui_built: bool = false
var _mode: String = MODE_BROWSE; var _zone: String = "party"
var _party_idx: int = 0; var _box_idx: int = 0; var _box_slot: int = 0
var _party_mons: Array = []; var _all_box_mons: Array = []; var _box_counts: Array[int] = []; var _total_boxed: int = 0
var _held: Dictionary = {}; var _action_items: Array[Dictionary] = []; var _action_idx: int = 0
var _release_target: Dictionary = {}; var _confirm_idx: int = 1; var _confirm_prompt: String = ""
var _filter_name: String = ""; var _filter_type: String = "all"; var _filter_row: int = 0; var _filter_btn_idx: int = 0
var _filter_matches: Array[Dictionary] = []; var _match_uid_set: Dictionary = {}
var _last_message: String = ""; var _banner_visible: bool = false; var _text_audit: Dictionary = {}

var _bg_tex: TextureRect; var _party_header: TextureRect; var _party_header_text: TextureRect
var _box_header_bg: TextureRect; var _prev_box_btn: Button; var _next_box_btn: Button
var _box_title_text: TextureRect; var _filter_btn: Button; var _party_panel: TextureRect
var _party_slot_btns: Array[Button] = []; var _box_panel: TextureRect; var _box_lock_badge: TextureRect
var _box_slot_btns: Array[Button] = []; var _summary_panel: TextureRect
var _summary_portrait: TextureRect; var _summary_shiny_pip: TextureRect
var _summary_name: TextureRect; var _summary_level: TextureRect
var _summary_type1: TextureRect; var _summary_type2: TextureRect; var _summary_status: TextureRect
var _summary_hp_label: TextureRect; var _summary_hp_bar: TextureRect; var _summary_hp_text: TextureRect
var _summary_stamina_label: TextureRect; var _summary_stamina: TextureRect
var _summary_nature_label: TextureRect; var _summary_nature: TextureRect
var _summary_ability_heading: TextureRect; var _summary_ability: TextureRect
var _summary_item_heading: TextureRect; var _summary_item: TextureRect
var _summary_memoir_heading: TextureRect; var _summary_memoir: TextureRect
var _summary_moves_heading: TextureRect; var _summary_move_trs: Array[TextureRect] = []
var _summary_key_line: TextureRect; var _summary_empty: TextureRect
var _status_banner: TextureRect; var _status_banner_text: TextureRect
var _action_popup: TextureRect; var _action_btns: Array[Button] = []
var _filter_popup: TextureRect; var _filter_title: TextureRect
var _filter_name_bg: TextureRect; var _filter_name_text: TextureRect
var _filter_type_bg: TextureRect; var _filter_type_text: TextureRect
var _filter_count_text: TextureRect; var _filter_action_btns: Array[Button] = []
var _confirm_msg_box: TextureRect; var _confirm_msg_text: TextureRect
var _confirm_choice_box: TextureRect; var _confirm_yes_btn: Button; var _confirm_no_btn: Button
var _screenshot_mode: bool = false; var _screenshot_path: String = ""
var _screenshot_target_frames: int = 10; var _screenshot_frames: int = 0

static func open_overlay(host: Node, db: Object, at_home: bool, underlying_view: Node = null, opts: Dictionary = {}) -> PcBoxScreen:
	if host == null: return null
	var existing := host.get_node_or_null("PcBoxOverlayLayer")
	if existing != null and is_instance_valid(existing):
		var sc := existing.get_node_or_null("PcBoxScreen") as PcBoxScreen
		if sc != null: return sc
	var packed := load("res://scenes/pc_box_screen.tscn") as PackedScene
	if packed == null: return null
	var layer := CanvasLayer.new(); layer.name = "PcBoxOverlayLayer"; layer.layer = int(opts.get("layer", 55))
	host.add_child(layer)
	var screen := packed.instantiate() as PcBoxScreen; screen.name = "PcBoxScreen"; layer.add_child(screen)
	var prev_mode := Node.PROCESS_MODE_INHERIT; var clock_was_running := false; var wc: Object = null
	if underlying_view != null and is_instance_valid(underlying_view):
		var pw: Variant = underlying_view.get("_player_walker")
		if pw is Object and (pw as Object).has_method("clear_movement_input_state"): (pw as Object).call("clear_movement_input_state")
		if pw is Object: (pw as Object).set("input_enabled", false)
		var wc_v: Variant = underlying_view.get("_world_clock")
		if wc_v is Object and (wc_v as Object).has_method("set_running"):
			wc = wc_v as Object
			clock_was_running = bool(wc.call("is_running")) if wc.has_method("is_running") else false
			wc.call("set_running", false)
		if underlying_view.has_method("set_overlays_visible"): underlying_view.call("set_overlays_visible", false)
		prev_mode = underlying_view.process_mode; underlying_view.process_mode = Node.PROCESS_MODE_DISABLED
	if opts.has("battle_audio") and opts["battle_audio"] is Node:
		screen.set_battle_audio(opts["battle_audio"] as Node)
	screen.closed.connect(func():
		if is_instance_valid(layer): layer.queue_free()
		if underlying_view != null and is_instance_valid(underlying_view):
			if underlying_view.has_method("set_overlays_visible"): underlying_view.call("set_overlays_visible", true)
			underlying_view.process_mode = prev_mode
			if wc != null and is_instance_valid(wc) and clock_was_running: wc.call("set_running", true)
			var pw2: Variant = underlying_view.get("_player_walker")
			if pw2 is Object and (pw2 as Object).has_method("clear_movement_input_state"): (pw2 as Object).call("clear_movement_input_state")
			if underlying_view.has_method("_sync_modal_input_lock"): underlying_view.call("_sync_modal_input_lock")
			elif pw2 is Object: (pw2 as Object).set("input_enabled", true)
		var on_close: Variant = opts.get("on_closed", Callable())
		if on_close is Callable and (on_close as Callable).is_valid(): (on_close as Callable).call()
	, CONNECT_ONE_SHOT)
	screen.open_for_db(db, at_home, str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)), bool(opts.get("no_rom", false)), bool(opts.get("pc_sealed", false)))
	return screen

static func format_nature_label(original_nature: int, mint_nature: int, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> String:
	if _nature_to_mint.is_empty():
		for item_id_v in MintsRef.MINT_TO_NATURE.keys():
			_nature_to_mint[int(MintsRef.MINT_TO_NATURE[item_id_v])] = int(item_id_v)
	var orig := StatsRef.clamp_int(original_nature, 0, 24)
	var eff := mint_nature if (mint_nature >= 0 and mint_nature <= 24) else orig
	var is_minted := (mint_nature >= 0 and mint_nature <= 24 and mint_nature != orig)
	var label := ""
	if _nature_to_mint.has(eff):
		var raw := TextTokensRef.resolve("{item:%d}" % int(_nature_to_mint[eff]), cache_dir)
		if raw.ends_with(" Mint"): label = raw.trim_suffix(" Mint")
	elif NEUTRAL_NATURE_LABELS.has(eff):
		label = str(NEUTRAL_NATURE_LABELS[eff])
	if label.is_empty():
		var inc_i := eff / 5; var dec_i := eff % 5
		label = "Neutral" if inc_i == dec_i else "+%s/-%s" % [STAT_SHORT[inc_i], STAT_SHORT[dec_i]]
	return (label + " (M)") if is_minted else label

static func compute_hp_bar_metrics(hp: int, max_hp: int, bar_w: int) -> Dictionary:
	var mhp := maxi(1, max_hp); var chp := clampi(hp, 0, mhp)
	var px := maxi(1, int((chp * bar_w) / mhp)) if chp > 0 else 0
	var tier := "green" if (chp * 100 > mhp * 50) else ("yellow" if (chp * 100 > mhp * 20) else ("red" if chp > 0 else "empty"))
	return {"pixels": px, "tier": tier}

static func compute_action_popup_rect(slot_rect: Rect2, row_count: int) -> Rect2:
	var mw := 120.0; var mh := float(12 + 18 * maxi(1, row_count))
	var mx := slot_rect.position.x + slot_rect.size.x + 6.0
	if mx + mw > 952.0: mx = slot_rect.position.x - 6.0 - mw
	var my := slot_rect.position.y + 8.0
	if my + mh > 424.0: my = 424.0 - mh
	return Rect2(mx, my, mw, mh)

static func compute_mon_max_hp(mon: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> int:
	if mon == null: return 1
	var dex := int(mon.get("dex")); var level := int(mon.get("level")); var cur_hp := maxi(0, int(mon.get("current_hp")))
	var ivs: Array = mon.get("ivs") if mon.get("ivs") is Array else [0]
	var evs: Array = mon.get("evs") if mon.get("evs") is Array else [0]
	var iv_hp := int(ivs[0]) if ivs.size() > 0 else 0; var ev_hp := int(evs[0]) if evs.size() > 0 else 0
	var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
	var bs: Variant = AssetDBRef.species(dex, form, cache_dir).get("base_stats", null)
	if bs is Dictionary and not (bs as Dictionary).is_empty():
		return maxi(1, StatsRef.calc_hp(int((bs as Dictionary).get("hp", 50)), iv_hp, ev_hp, level, dex))
	return maxi(1, maxi(cur_hp, StatsRef.calc_hp(50, iv_hp, ev_hp, level, dex)))

static func compute_filter_matches(party_mons: Array, all_box_mons: Array, name_query: String, type_filter: String, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var nq := name_query.strip_edges().to_lower()
	var tf := type_filter.strip_edges().to_lower()
	if tf.is_empty(): tf = "all"
	if nq.is_empty() and tf == "all": return out
	for pi in range(party_mons.size()):
		var pm: Variant = party_mons[pi]
		if pm is Object and _mon_matches_filter(pm as Object, nq, tf, cache_dir):
			out.append({"zone": "party", "box_index": -1, "slot": pi, "uid": str((pm as Object).get("uid")), "dex": int((pm as Object).get("dex"))})
	for bi in range(all_box_mons.size()):
		var box_arr: Variant = all_box_mons[bi]
		if not (box_arr is Array): continue
		for bs in range((box_arr as Array).size()):
			var bm: Variant = (box_arr as Array)[bs]
			if bm is Object and _mon_matches_filter(bm as Object, nq, tf, cache_dir):
				out.append({"zone": "box", "box_index": bi, "slot": bs, "uid": str((bm as Object).get("uid")), "dex": int((bm as Object).get("dex"))})
	return out

static func _mon_matches_filter(mon: Object, nq_lower: String, tf_lower: String, cache_dir: String) -> bool:
	var dex := int(mon.get("dex"))
	if not nq_lower.is_empty():
		var nick := str(mon.get("nickname")).strip_edges().to_lower()
		var sp_name := TextTokensRef.resolve("{species:%d}" % dex, cache_dir).to_lower()
		if not nick.contains(nq_lower) and not sp_name.contains(nq_lower) and not ("#%03d" % dex).contains(nq_lower):
			return false
	if tf_lower != "all":
		var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
		var types_v: Variant = AssetDBRef.species(dex, form, cache_dir).get("types", [])
		var matched := false
		if types_v is Array:
			for tv in (types_v as Array):
				if str(tv).strip_edges().to_lower() == tf_lower: matched = true; break
		if not matched: return false
	return true

static func reason_to_message(reason: String, verb: String = "move") -> String:
	match reason:
		"stranded_not_at_home": return "You cannot withdraw or swap away from home."
		"pc_sealed": return "The PC Box is sealed right now."
		"cannot_leave_zero_able":
			if verb == "deposit": return "You cannot deposit your last healthy Pokémon."
			if verb == "release": return "You cannot release your last healthy Pokémon."
			return "You must keep at least one healthy Pokémon."
		"party_full": return "Your party is full (6/6)."
		"pc_boxes_full": return "All 18 PC Boxes are full (540/540)."
		"box_full": return "This PC Box is full (30/30)."
		"box_slot_empty", "source_slot_empty": return "That slot is empty."
		"box_slot_occupied": return "That PC Box slot is occupied."
		"database_not_open": return "Save storage is unavailable."
		_: return "Action unavailable."

static func clear_icon_cache() -> void:
	_mini_icon_cache.clear(); _mini_icon_order.clear()

func _ready() -> void:
	position = Vector2.ZERO; size = Vector2(960.0, 640.0)
	mouse_filter = Control.MOUSE_FILTER_STOP; focus_mode = Control.FOCUS_NONE
	_build_ui_once(); _release_stale_focus(); _apply_chrome()
	if _db != null: reload_from_db()

func set_battle_audio(ba: Node) -> void:
	_battle_audio = ba

func _emit_sfx(cue_name: String) -> void:
	anim_cue.emit(cue_name, {"screen": "pc_box"})
	var ba := _battle_audio
	if ba == null:
		if _owned_audio == null:
			_owned_audio = BattleAudioRef.new(); _owned_audio.name = "PcBoxAudio"; add_child(_owned_audio)
		ba = _owned_audio
	if ba != null and is_instance_valid(ba):
		if ba.has_method("set_cache"): ba.call("set_cache", _cache_dir, _no_rom)
		if ba.has_method("handle_cue"): ba.call("handle_cue", cue_name, {"screen": "pc_box"})

func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null: owner.release_focus()

func _hud(fname: String) -> Texture2D:
	return AssetDBRef.battle_ui_texture("hud/" + fname, _cache_dir, _no_rom)

static func _scale_col(c: Color, factor: float) -> Color:
	return Color8(clampi(int(round(float(c.r8) * factor)), 0, 255), clampi(int(round(float(c.g8) * factor)), 0, 255), clampi(int(round(float(c.b8) * factor)), 0, 255), c.a8)

static func _build_cut_panel_image(w: int, h: int, fill: Color, edge: Color) -> Image:
	var iw := maxi(1, w); var ih := maxi(1, h)
	var img := Image.create(iw, ih, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	if iw > 2 and ih > 2: img.fill_rect(Rect2i(1, 1, iw - 2, ih - 2), fill)
	if iw > 2:
		img.fill_rect(Rect2i(1, 0, iw - 2, 1), edge); img.fill_rect(Rect2i(1, ih - 1, iw - 2, 1), edge)
	if ih > 2:
		img.fill_rect(Rect2i(0, 1, 1, ih - 2), edge); img.fill_rect(Rect2i(iw - 1, 1, 1, ih - 2), edge)
	return img

static func _build_double_edge_cut_panel_image(w: int, h: int, fill: Color, outer_edge: Color, inner_edge: Color) -> Image:
	var img := _build_cut_panel_image(w, h, fill, outer_edge)
	if w >= 5 and h >= 5:
		img.fill_rect(Rect2i(2, 1, w - 4, 1), inner_edge); img.fill_rect(Rect2i(2, h - 2, w - 4, 1), inner_edge)
		img.fill_rect(Rect2i(1, 2, 1, h - 4), inner_edge); img.fill_rect(Rect2i(w - 2, 2, 1, h - 4), inner_edge)
	return img

func _cut_tex(w: int, h: int, fill: Color, edge: Color) -> ImageTexture:
	return ImageTexture.create_from_image(_build_cut_panel_image(w, h, fill, edge))

func _double_cut_tex(w: int, h: int, fill: Color, outer_edge: Color, inner_edge: Color) -> ImageTexture:
	return ImageTexture.create_from_image(_build_double_edge_cut_panel_image(w, h, fill, outer_edge, inner_edge))

static func _build_striped_bg_texture() -> ImageTexture:
	var img := Image.create(960, 640, false, Image.FORMAT_RGBA8); img.fill(FILL_BG)
	for y in range(0, 640, 4): img.fill_rect(Rect2i(0, y, 960, 1), FILL_BG_STRIPE)
	return ImageTexture.create_from_image(img)

func _mk_tex(parent: Node, n: String, r: Rect2, keep: bool = false, clip: bool = false, vis: bool = true) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = n; tr.position = r.position; tr.size = r.size; tr.visible = vis; tr.clip_contents = clip
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE; tr.focus_mode = Control.FOCUS_NONE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP if keep else TextureRect.STRETCH_SCALE
	parent.add_child(tr); return tr

func _mk_btn(parent: Node, n: String, r: Rect2) -> Button:
	var b := Button.new()
	b.name = n; b.position = r.position; b.size = r.size; b.focus_mode = Control.FOCUS_NONE; b.flat = true
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; parent.add_child(b); return b

func _mk_panel(parent: Node, n: String, r: Rect2, vis: bool = true, stop_mouse: bool = true) -> TextureRect:
	var tr := _mk_tex(parent, n, r, false, false, vis)
	tr.mouse_filter = Control.MOUSE_FILTER_STOP if stop_mouse else Control.MOUSE_FILTER_IGNORE
	return tr

func _sanitize_text(raw: String) -> String:
	return raw.replace("_", " ").replace("|", "/").replace("*", "•")

func _fit_text(raw: String, max_w: int, style: String = "normal") -> String:
	var text := _sanitize_text(raw)
	if max_w <= 0 or text.is_empty(): return text
	if EmeraldFontRef.measure_text(text, style, _cache_dir, _no_rom) <= max_w: return text
	var ell := "…" if EmeraldFontRef.has_rom_font(_cache_dir, _no_rom) else ".."
	if EmeraldFontRef.measure_text(ell, style, _cache_dir, _no_rom) >= max_w: return ""
	var cut := text.length() - 1
	while cut > 0:
		var cand := text.substr(0, cut).strip_edges(false, true) + ell
		if EmeraldFontRef.measure_text(cand, style, _cache_dir, _no_rom) <= max_w: return cand
		cut -= 1
	return ell

func _set_label_tex(tr: TextureRect, audit_key: String, raw_text: String, max_w: int, style: String = "normal", fg: Color = INK_WHITE, shadow: Color = SHADOW_DARK, align: int = HORIZONTAL_ALIGNMENT_LEFT, color_gender: bool = false) -> String:
	var fitted := _fit_text(raw_text, max_w, style)
	_text_audit[audit_key] = {"text": fitted, "style": style, "measured_w": EmeraldFontRef.measure_text(fitted, style, _cache_dir, _no_rom), "max_w": max_w}
	tr.texture = EmeraldFontRef.render_text_texture(fitted, fg, shadow, style, max_w, 0, align, _cache_dir, _no_rom, color_gender)
	return fitted

func _build_ui_once() -> void:
	if _ui_built or emerald_canvas == null: return
	_ui_built = true; emerald_canvas.focus_mode = Control.FOCUS_NONE
	_bg_tex = _mk_tex(emerald_canvas, "BgTex", Rect2(0, 0, 960, 640))
	_party_header = _mk_tex(emerald_canvas, "PartyHeader", RECT_PARTY_HEADER)
	_party_header_text = _mk_tex(_party_header, "LabelTex", Rect2(0, 7, 304, 16), true, true)
	_box_header_bg = _mk_tex(emerald_canvas, "BoxHeader", RECT_BOX_HEADER)
	_prev_box_btn = _mk_btn(emerald_canvas, "PrevBoxBtn", RECT_PREV_BOX_BTN); _mk_tex(_prev_box_btn, "LabelTex", Rect2(8, 7, 16, 16), true)
	_prev_box_btn.pressed.connect(_on_box_arrow_clicked.bind(-1))
	_box_title_text = _mk_tex(emerald_canvas, "BoxTitle", Rect2(320, 15, 440, 16), true, true)
	_next_box_btn = _mk_btn(emerald_canvas, "NextBoxBtn", RECT_NEXT_BOX_BTN); _mk_tex(_next_box_btn, "LabelTex", Rect2(16, 7, 16, 16), true)
	_next_box_btn.pressed.connect(_on_box_arrow_clicked.bind(1))
	_filter_btn = _mk_btn(emerald_canvas, "FilterButton", RECT_FILTER_BTN)
	_mk_tex(_filter_btn, "BgTex", Rect2(Vector2.ZERO, RECT_FILTER_BTN.size)); _mk_tex(_filter_btn, "LabelTex", Rect2(0, 7, 184, 16), true, true)
	_filter_btn.pressed.connect(_on_filter_btn_clicked)

	_party_panel = _mk_tex(emerald_canvas, "PartyPanel", RECT_PARTY_PANEL); _party_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_party_slot_btns.clear()
	for i in range(PARTY_SLOTS):
		var btn := _mk_btn(_party_panel, "PartySlot%d" % i, Rect2(8, 9 + i * 62, 288, 56))
		_mk_tex(btn, "SlotBg", Rect2(0, 0, 288, 56)); _mk_tex(btn, "IconTex", Rect2(8, 12, 32, 32), true)
		_mk_tex(btn, "NameTex", Rect2(48, 9, 200, 16), true, true); _mk_tex(btn, "LevelTex", Rect2(248, 9, 32, 16), true, true)
		_mk_tex(btn, "HpLabelTex", Rect2(48, 29, 16, 13), true); _mk_tex(btn, "HpBar", Rect2(64, 31, 120, 4))
		_mk_tex(btn, "HpText", Rect2(216, 27, 64, 16), true, true); _mk_tex(btn, "StatusTex", Rect2(48, 40, 28, 11), true, false, false)
		_mk_tex(btn, "ItemPip", Rect2(32, 38, 8, 8), true, false, false); _mk_tex(btn, "ShinyPip", Rect2(4, 4, 8, 8), true, false, false)
		btn.pressed.connect(_on_party_slot_clicked.bind(i)); btn.mouse_entered.connect(_on_party_slot_hovered.bind(i))
		_party_slot_btns.append(btn)

	_box_panel = _mk_tex(emerald_canvas, "BoxPanel", RECT_BOX_PANEL); _box_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_box_slot_btns.clear()
	for s in range(BOX_SLOTS):
		var bbtn := _mk_btn(_box_panel, "BoxSlot%d" % s, Rect2(18 + (s % BOX_COLS) * 100, 24 + (s / BOX_COLS) * 68, 96, 64))
		_mk_tex(bbtn, "SlotBg", Rect2(0, 0, 96, 64)); _mk_tex(bbtn, "IconTex", Rect2(16, 0, 64, 64), true)
		_mk_tex(bbtn, "ShinyPip", Rect2(4, 4, 8, 8), true, false, false); _mk_tex(bbtn, "FaintPip", Rect2(4, 52, 8, 8), true, false, false)
		_mk_tex(bbtn, "ItemPip", Rect2(84, 52, 8, 8), true, false, false)
		bbtn.pressed.connect(_on_box_slot_clicked.bind(s)); bbtn.mouse_entered.connect(_on_box_slot_hovered.bind(s))
		_box_slot_btns.append(bbtn)
	_box_lock_badge = _mk_tex(_box_panel, "LockedBadge", RECT_LOCKED_BADGE, false, false, false)
	_mk_tex(_box_lock_badge, "LabelTex", Rect2(0, 4, 120, 16), true, true)

	_summary_panel = _mk_panel(emerald_canvas, "SummaryPanel", RECT_SUMMARY_PANEL, true, true)
	_summary_portrait = _mk_tex(_summary_panel, "SummaryPortrait", RECT_SUMMARY_PORTRAIT, true)
	_summary_shiny_pip = _mk_tex(_summary_panel, "SummaryShinyPip", RECT_SUMMARY_SHINY_PIP, true, false, false)
	_summary_name = _mk_tex(_summary_panel, "SummaryName", Rect2(128, 15, 152, 16), true, true)
	_summary_level = _mk_tex(_summary_panel, "SummaryLevel", Rect2(280, 15, 32, 16), true, true)
	_summary_type1 = _mk_tex(_summary_panel, "SummaryType1", Rect2(128, 34, 64, 16), true, false, false)
	_summary_type2 = _mk_tex(_summary_panel, "SummaryType2", Rect2(196, 34, 64, 16), true, false, false)
	_summary_status = _mk_tex(_summary_panel, "SummaryStatus", Rect2(264, 36, 28, 11), true, false, false)
	_summary_hp_label = _mk_tex(_summary_panel, "SummaryHpLabel", Rect2(128, 60, 16, 13), true)
	_summary_hp_bar = _mk_tex(_summary_panel, "SummaryHpBar", Rect2(144, 62, 104, 4))
	_summary_hp_text = _mk_tex(_summary_panel, "SummaryHpText", Rect2(248, 57, 64, 16), true, true)
	_summary_stamina_label = _mk_tex(_summary_panel, "SummaryStaminaLabel", Rect2(128, 79, 120, 16), true)
	_summary_stamina = _mk_tex(_summary_panel, "SummaryStamina", Rect2(248, 79, 64, 16), true, true)
	_summary_nature_label = _mk_tex(_summary_panel, "SummaryNatureLabel", Rect2(128, 95, 64, 16), true)
	_summary_nature = _mk_tex(_summary_panel, "SummaryNature", Rect2(192, 95, 120, 16), true, true)
	_summary_ability_heading = _mk_tex(_summary_panel, "SummaryAbilityHeading", Rect2(352, 15, 216, 16), true)
	_summary_ability = _mk_tex(_summary_panel, "SummaryAbility", RECT_SUMMARY_ABILITY, true, true)
	_summary_item_heading = _mk_tex(_summary_panel, "SummaryItemHeading", Rect2(352, 55, 216, 16), true)
	_summary_item = _mk_tex(_summary_panel, "SummaryItem", RECT_SUMMARY_ITEM, true, true)
	_summary_memoir_heading = _mk_tex(_summary_panel, "SummaryMemoirHeading", Rect2(352, 95, 216, 16), true)
	_summary_memoir = _mk_tex(_summary_panel, "SummaryMemoir", RECT_SUMMARY_MEMOIR, true, true)
	_summary_moves_heading = _mk_tex(_summary_panel, "SummaryMovesHeading", Rect2(576, 15, 352, 16), true)
	_summary_move_trs.clear()
	for mi in range(RECT_SUMMARY_MOVES.size()):
		_summary_move_trs.append(_mk_tex(_summary_panel, "SummaryMove%d" % mi, RECT_SUMMARY_MOVES[mi], true, false, true))
	_summary_key_line = _mk_tex(_summary_panel, "SummaryKeyLine", Rect2(16, 179, 912, 13), true, true)
	_summary_empty = _mk_tex(_summary_panel, "SummaryEmpty", Rect2(0, 87, 944, 16), true, true, false)

	_status_banner = _mk_panel(emerald_canvas, "StatusBanner", RECT_STATUS_BANNER, false, false)
	_status_banner_text = _mk_tex(_status_banner, "BannerText", Rect2(8, 6, 912, 16), true, true)

	_confirm_msg_box = _mk_panel(emerald_canvas, "ConfirmMsgBox", RECT_CONFIRM_MSG, false, true)
	_confirm_msg_text = _mk_tex(_confirm_msg_box, "ConfirmMsgText", Rect2(16, 15, 776, 176), true, true)
	_confirm_choice_box = _mk_panel(emerald_canvas, "ConfirmChoiceBox", RECT_CONFIRM_CHOICE, false, true)
	_confirm_yes_btn = _mk_btn(_confirm_choice_box, "YesButton", Rect2(8, 8, 104, 22))
	_mk_tex(_confirm_yes_btn, "BgTex", Rect2(0, 0, 104, 22)); _mk_tex(_confirm_yes_btn, "LabelTex", Rect2(0, 5, 104, 16), true)
	_confirm_yes_btn.pressed.connect(func(): _confirm_idx = 0; _activate_release_confirm())
	_confirm_yes_btn.mouse_entered.connect(func(): _confirm_idx = 0; _refresh_confirm_popup())
	_confirm_no_btn = _mk_btn(_confirm_choice_box, "NoButton", Rect2(8, 34, 104, 22))
	_mk_tex(_confirm_no_btn, "BgTex", Rect2(0, 0, 104, 22)); _mk_tex(_confirm_no_btn, "LabelTex", Rect2(0, 5, 104, 16), true)
	_confirm_no_btn.pressed.connect(func(): _confirm_idx = 1; _activate_release_confirm())
	_confirm_no_btn.mouse_entered.connect(func(): _confirm_idx = 1; _refresh_confirm_popup())

	_action_popup = _mk_panel(emerald_canvas, "ActionPopup", Rect2(440, 72, 120, 84), false, true)

	_filter_popup = _mk_panel(emerald_canvas, "FilterPopup", RECT_FILTER_POPUP, false, true)
	_filter_title = _mk_tex(_filter_popup, "FilterTitle", Rect2(0, 11, 400, 16), true, true)
	_filter_name_bg = _mk_tex(_filter_popup, "FilterNameBg", Rect2(16, 34, 368, 20))
	_filter_name_text = _mk_tex(_filter_name_bg, "LabelTex", Rect2(8, 5, 352, 16), true, true)
	_filter_type_bg = _mk_tex(_filter_popup, "FilterTypeBg", Rect2(16, 62, 368, 20))
	_filter_type_text = _mk_tex(_filter_type_bg, "LabelTex", Rect2(8, 5, 352, 16), true, true)
	_filter_count_text = _mk_tex(_filter_popup, "FilterCount", Rect2(8, 95, 384, 16), true, true)
	_filter_action_btns.clear()
	var flabels := ["JUMP", "CLEAR", "DONE"]
	for fi in range(3):
		var fb := _mk_btn(_filter_popup, "FilterAct%d" % fi, Rect2(16 + fi * 128, 120, 112, 24))
		_mk_tex(fb, "BgTex", Rect2(0, 0, 112, 24)); _mk_tex(fb, "LabelTex", Rect2(0, 7, 112, 16), true, true)
		fb.set_meta("label", flabels[fi]); fb.pressed.connect(_on_filter_action_pressed.bind(fi))
		fb.mouse_entered.connect(func(): _filter_row = 2; _filter_btn_idx = fi; _refresh_filter_popup())
		_filter_action_btns.append(fb)

func _apply_chrome() -> void:
	if not _ui_built: return
	_bg_tex.texture = _build_striped_bg_texture()
	_party_panel.texture = _cut_tex(304, 384, FILL_PANEL, EDGE_PANEL)
	_box_panel.texture = _cut_tex(632, 384, FILL_PANEL, EDGE_PANEL)
	_summary_panel.texture = _cut_tex(944, 200, FILL_PANEL, EDGE_PANEL)
	_status_banner.texture = _cut_tex(928, 24, FILL_POPUP, EDGE_PANEL)
	_filter_popup.texture = _cut_tex(400, 160, FILL_POPUP, EDGE_PANEL)
	_confirm_msg_box.texture = _cut_tex(944, 200, FILL_PANEL, EDGE_PANEL)
	_confirm_choice_box.texture = _cut_tex(120, 64, FILL_POPUP, EDGE_PANEL)
	_set_label_tex(_prev_box_btn.get_node("LabelTex") as TextureRect, "prev_box", "<", 16)
	_set_label_tex(_next_box_btn.get_node("LabelTex") as TextureRect, "next_box", ">", 16)
	_set_label_tex(_confirm_yes_btn.get_node("LabelTex") as TextureRect, "confirm_yes", "YES", 104, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_set_label_tex(_confirm_no_btn.get_node("LabelTex") as TextureRect, "confirm_no", "NO", 104, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_set_label_tex(_summary_hp_label, "summary_hp_label", "HP", 16, "small", INK_HP, SHADOW_DARK)
	_set_label_tex(_summary_stamina_label, "summary_stamina_label", "Stamina", 120)
	_set_label_tex(_summary_nature_label, "summary_nature_label", "Nature", 64)
	_set_label_tex(_summary_ability_heading, "summary_ability_heading", "Ability", 216, "normal", INK_MUTED, SHADOW_DARK)
	_set_label_tex(_summary_item_heading, "summary_item_heading", "Held item", 216, "normal", INK_MUTED, SHADOW_DARK)
	_set_label_tex(_summary_memoir_heading, "summary_memoir_heading", "Met", 216, "normal", INK_MUTED, SHADOW_DARK)
	_set_label_tex(_summary_moves_heading, "summary_moves_heading", "Moves", 352, "normal", INK_MUTED, SHADOW_DARK)
	var item_pip := _cut_tex(8, 8, PIP_ITEM_FILL, PIP_ITEM_EDGE)
	var shiny_pip := _cut_tex(8, 8, PIP_SHINY_FILL, PIP_SHINY_EDGE)
	var faint_pip := _cut_tex(8, 8, PIP_FAINT_FILL, PIP_FAINT_EDGE)
	for btn in _party_slot_btns:
		_set_label_tex(btn.get_node("HpLabelTex") as TextureRect, "party_hp_label", "HP", 16, "small", INK_HP, SHADOW_DARK)
		(btn.get_node("ItemPip") as TextureRect).texture = item_pip
		(btn.get_node("ShinyPip") as TextureRect).texture = shiny_pip
	for bbtn in _box_slot_btns:
		(bbtn.get_node("ItemPip") as TextureRect).texture = item_pip
		(bbtn.get_node("FaintPip") as TextureRect).texture = faint_pip
		(bbtn.get_node("ShinyPip") as TextureRect).texture = shiny_pip
	_summary_shiny_pip.texture = shiny_pip
	_box_lock_badge.texture = _cut_tex(120, 20, FILL_LOCK_BADGE, EDGE_LOCK_BADGE)
	_set_label_tex(_box_lock_badge.get_node("LabelTex") as TextureRect, "lock_badge", "HOME ONLY", 120, "normal", INK_REMOTE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)

func open_for_db(db: Object, at_home: bool = true, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false, pc_sealed: bool = false) -> void:
	_db = db; _at_home = at_home; _pc_sealed = pc_sealed; _no_rom = no_rom
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_mode = MODE_BROWSE; _zone = "party"; _party_idx = 0; _box_idx = 0; _box_slot = 0
	_held.clear(); _release_target.clear(); _confirm_idx = 1; _confirm_prompt = ""
	_filter_name = ""; _filter_type = "all"; _last_message = ""; _banner_visible = false
	_build_ui_once(); _apply_chrome(); reload_from_db(); visible = true; _release_stale_focus()

func reload_from_db() -> void:
	_party_mons.clear(); _all_box_mons.clear(); _box_counts.clear(); _total_boxed = 0
	for _bi in range(BOX_COUNT):
		var empty_box: Array = []; empty_box.resize(BOX_SLOTS); _all_box_mons.append(empty_box); _box_counts.append(0)
	if _db != null and _db.has_method("is_open") and bool(_db.call("is_open")):
		var p_raw: Variant = _db.call("get_party")
		if p_raw is Array:
			for pm in (p_raw as Array):
				if pm is Object: _party_mons.append(pm)
		for bi in range(BOX_COUNT):
			var b_raw: Variant = _db.call("get_pc_box", bi)
			if not (b_raw is Array): continue
			var slot_arr: Array = _all_box_mons[bi]; var cnt := 0
			for bm in (b_raw as Array):
				if bm is Object:
					var bs := int((bm as Object).get("box_slot"))
					if bs >= 0 and bs < BOX_SLOTS: slot_arr[bs] = bm; cnt += 1
			_box_counts[bi] = cnt; _total_boxed += cnt
	_party_idx = clampi(_party_idx, 0, PARTY_SLOTS - 1); _box_idx = posmod(_box_idx, BOX_COUNT); _box_slot = clampi(_box_slot, 0, BOX_SLOTS - 1)
	_recompute_filter(); _refresh_all()

func _recompute_filter() -> void:
	_filter_matches = compute_filter_matches(_party_mons, _all_box_mons, _filter_name, _filter_type, _cache_dir)
	_match_uid_set.clear()
	for m in _filter_matches: _match_uid_set[str(m["uid"])] = true

func is_filter_active() -> bool:
	return not _filter_name.strip_edges().is_empty() or _filter_type != "all"

func set_filter(name_query: String, type_filter: String = "all") -> void:
	_filter_name = name_query.substr(0, MAX_FILTER_NAME_LEN)
	var tf := type_filter.strip_edges().to_lower()
	_filter_type = tf if (tf == "all" or TYPE_ORDER.has(tf)) else "all"
	_recompute_filter(); _refresh_all()

func clear_filter() -> void:
	_filter_name = ""; _filter_type = "all"; _recompute_filter(); _refresh_all()

func jump_filter_match(delta: int = 1) -> bool:
	if _filter_matches.is_empty(): _show_message("No Pokémon match this filter."); return false
	var cur_mon := _get_focused_mon(); var cur_uid := str(cur_mon.get("uid")) if cur_mon != null else ""
	var cur_pos := -1
	for i in range(_filter_matches.size()):
		if str(_filter_matches[i]["uid"]) == cur_uid: cur_pos = i; break
	var target: Dictionary = _filter_matches[0 if cur_pos < 0 else posmod(cur_pos + delta, _filter_matches.size())]
	if str(target["zone"]) == "party": _zone = "party"; _party_idx = int(target["slot"])
	else: _zone = "box"; _box_idx = int(target["box_index"]); _box_slot = int(target["slot"])
	_clear_message(); _emit_sfx("menu_move"); _refresh_all(); return true

func _get_party_mon(slot: int) -> Object:
	return _party_mons[slot] as Object if (slot >= 0 and slot < _party_mons.size() and _party_mons[slot] is Object) else null

func _get_box_mon(box_i: int, slot_i: int) -> Object:
	if box_i < 0 or box_i >= _all_box_mons.size(): return null
	var arr: Array = _all_box_mons[box_i]
	return arr[slot_i] as Object if (slot_i >= 0 and slot_i < arr.size() and arr[slot_i] is Object) else null

func _get_focused_mon() -> Object:
	return _get_party_mon(_party_idx) if _zone == "party" else (_get_box_mon(_box_idx, _box_slot) if _zone == "box" else null)

func _resolve_mon_name(mon: Object) -> String:
	if mon == null: return ""
	var nick := str(mon.get("nickname")).strip_edges()
	return nick if not nick.is_empty() else TextTokensRef.resolve("{species:%d}" % int(mon.get("dex")), _cache_dir)

func _load_slot_icon(tr: TextureRect, mon: Object, icon_scale: int) -> void:
	if mon == null:
		tr.texture = null; tr.visible = false; tr.set_meta("icon_source", "none"); return
	var dex := int(mon.get("dex")); var shiny := bool(mon.get("is_shiny"))
	var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
	var key := "%s|%d|%d|%d|%s|s%d" % [_cache_dir, int(_no_rom), dex, int(shiny), form, icon_scale]
	if _mini_icon_cache.has(key):
		var rec: Dictionary = _mini_icon_cache[key]
		tr.texture = rec["tex"] as Texture2D; tr.set_meta("icon_source", str(rec["src"])); tr.visible = tr.texture != null; return
	var raw_tex: Texture2D = null; var src := "none"; var base_img: Image = null
	if dex >= 1 and dex <= 649:
		raw_tex = AssetDBRef.pokemon_box_icon(dex, _cache_dir, _no_rom)
		if raw_tex != null:
			src = "bw_box_icon"
			var bi := raw_tex.get_image()
			if bi != null and not bi.is_empty():
				base_img = bi.duplicate() as Image
				if base_img.get_format() != Image.FORMAT_RGBA8: base_img.convert(Image.FORMAT_RGBA8)
				if base_img.get_height() >= 64 and base_img.get_width() >= 32:
					base_img = base_img.get_region(Rect2i(0, 0, 32, 32))
				elif base_img.get_width() != 32 or base_img.get_height() != 32:
					var pad0 := Image.create(32, 32, false, Image.FORMAT_RGBA8); pad0.fill(Color(0, 0, 0, 0))
					var cw := mini(32, base_img.get_width()); var ch := mini(32, base_img.get_height())
					pad0.blit_rect(base_img, Rect2i(0, 0, cw, ch), Vector2i((32 - cw) / 2, 32 - ch))
					base_img = pad0
	if base_img == null:
		var fr := AssetDBRef.sprite_front(dex, shiny, form, _cache_dir, _no_rom)
		if fr != null:
			src = "silhouette_standin" if (bool(fr.get_meta("is_placeholder", false)) or (_no_rom and dex <= 649)) else ("fan_sprite" if dex >= 650 else "sprite_front")
			var fi := fr.get_image()
			if fi != null and not fi.is_empty():
				var fc := fi.duplicate() as Image
				if fc.get_format() != Image.FORMAT_RGBA8: fc.convert(Image.FORMAT_RGBA8)
				var u := fc.get_used_rect()
				base_img = Image.create(32, 32, false, Image.FORMAT_RGBA8); base_img.fill(Color(0, 0, 0, 0))
				if u.size.x > 0 and u.size.y > 0:
					var c := fc.get_region(u)
					var k := maxi(1, int(ceil(maxf(float(u.size.x), float(u.size.y)) / 32.0)))
					var tw := maxi(1, u.size.x / k); var th := maxi(1, u.size.y / k)
					c.resize(tw, th, Image.INTERPOLATE_NEAREST)
					base_img.blit_rect(c, Rect2i(0, 0, tw, th), Vector2i((32 - tw) / 2, 32 - th))
	var out_tex: Texture2D = null
	if base_img != null:
		if icon_scale > 1:
			base_img.resize(base_img.get_width() * icon_scale, base_img.get_height() * icon_scale, Image.INTERPOLATE_NEAREST)
		out_tex = ImageTexture.create_from_image(base_img)
	if _mini_icon_order.size() >= MINI_ICON_CACHE_MAX:
		_mini_icon_cache.erase(_mini_icon_order[0]); _mini_icon_order.remove_at(0)
	_mini_icon_cache[key] = {"tex": out_tex, "src": src}; _mini_icon_order.append(key)
	tr.texture = out_tex; tr.set_meta("icon_source", src); tr.visible = out_tex != null

func _load_summary_portrait(tr: TextureRect, mon: Object) -> void:
	if mon == null:
		tr.texture = null; tr.visible = false; tr.set_meta("icon_source", "none"); return
	var dex := int(mon.get("dex")); var shiny := bool(mon.get("is_shiny"))
	var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
	var key := "%s|%d|%d|%d|%s|portrait" % [_cache_dir, int(_no_rom), dex, int(shiny), form]
	if _mini_icon_cache.has(key):
		var rec: Dictionary = _mini_icon_cache[key]
		tr.texture = rec["tex"] as Texture2D; tr.set_meta("icon_source", str(rec["src"])); tr.visible = tr.texture != null; return
	var raw_tex := AssetDBRef.sprite_front(dex, shiny, form, _cache_dir, _no_rom)
	var src := "none"; var out_tex: Texture2D = raw_tex
	if raw_tex != null:
		src = "silhouette_standin" if (bool(raw_tex.get_meta("is_placeholder", false)) or (_no_rom and dex <= 649)) else ("fan_sprite" if dex >= 650 else "sprite_front")
		var simg := raw_tex.get_image()
		if simg != null and not simg.is_empty():
			var img := simg.duplicate() as Image
			if img.get_format() != Image.FORMAT_RGBA8: img.convert(Image.FORMAT_RGBA8)
			var used := img.get_used_rect()
			if used.size.x > 104 or used.size.y > 176:
				var k := maxi(1, int(ceil(maxf(float(used.size.x) / 104.0, float(used.size.y) / 176.0))))
				var crop := img.get_region(used)
				crop.resize(maxi(1, used.size.x / k), maxi(1, used.size.y / k), Image.INTERPOLATE_NEAREST)
				out_tex = ImageTexture.create_from_image(crop)
			elif img.get_width() > 104 or img.get_height() > 176:
				if used.size.x > 0 and used.size.y > 0:
					out_tex = ImageTexture.create_from_image(img.get_region(used))
	if _mini_icon_order.size() >= MINI_ICON_CACHE_MAX:
		_mini_icon_cache.erase(_mini_icon_order[0]); _mini_icon_order.remove_at(0)
	_mini_icon_cache[key] = {"tex": out_tex, "src": src}; _mini_icon_order.append(key)
	tr.texture = out_tex; tr.set_meta("icon_source", src); tr.visible = out_tex != null

func _make_hp_bar_tex(hp: int, max_hp: int, w: int, h: int = 4) -> ImageTexture:
	var m := compute_hp_bar_metrics(hp, max_hp, w); var px := int(m["pixels"]); var tier := str(m["tier"])
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(HP_EMPTY)
	if px > 0 and HP_BAR_COLORS.has(tier):
		var cols: Array = HP_BAR_COLORS[tier]; var fp := mini(w, px)
		if h > 1: img.fill_rect(Rect2i(0, 0, fp, h - 1), cols[0] as Color)
		img.fill_rect(Rect2i(0, h - 1, fp, 1), cols[1] as Color)
	return ImageTexture.create_from_image(img)

func _make_pill_tex(pill_w: int, pill_h: int, fill: Color, label: String, style: String = "normal") -> ImageTexture:
	var img := _build_cut_panel_image(pill_w, pill_h, fill, _scale_col(fill, 0.55))
	var cap := (pill_h - (9 if style == "normal" else 7)) / 2
	var sh := _scale_col(fill, 0.45)
	var txt := EmeraldFontRef.render_text_image(label, INK_WHITE, sh, style, pill_w, 0, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	var dy := cap - 1
	img.blend_rect(txt, Rect2i(0, 0, mini(pill_w, txt.get_width()), mini(maxi(0, pill_h - maxi(0, dy)), txt.get_height())), Vector2i(0, dy))
	return ImageTexture.create_from_image(img)

func _apply_status_tex(tr: TextureRect, hp: int, status_val: int, audit_key: String) -> void:
	var st_lbl := "FNT" if hp <= 0 else str(STATUS_LABELS.get(status_val, ""))
	if st_lbl.is_empty():
		tr.visible = false; tr.texture = null; _text_audit.erase(audit_key); return
	if st_lbl != "FNT":
		var st_tex := _hud("status_%s.png" % st_lbl.to_lower())
		if st_tex != null:
			tr.texture = st_tex; tr.size = Vector2(st_tex.get_width(), st_tex.get_height()); tr.visible = true
			tr.set_meta("status_source", "rom_hud"); _text_audit.erase(audit_key); return
	var fill: Color = STATUS_COLORS.get(st_lbl, Color8(136, 136, 136, 255)) as Color
	tr.texture = _make_pill_tex(28, 11, fill, st_lbl, "small")
	tr.size = Vector2(28, 11); tr.visible = true; tr.set_meta("status_source", "drawn_pill")
	_text_audit[audit_key] = {"text": st_lbl, "style": "small", "measured_w": EmeraldFontRef.measure_text(st_lbl, "small", _cache_dir, _no_rom), "max_w": 28}

func _make_move_row_tex(move_id: int, pp: int, pp_max: int, row_idx: int, fallback_type: String = "") -> ImageTexture:
	var img := _build_cut_panel_image(352, 20, FILL_BUTTON, EDGE_BUTTON)
	if move_id <= 0:
		var dash := EmeraldFontRef.render_text_image("-", INK_MUTED, SHADOW_DARK, "normal", 286, 0, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
		img.blend_rect(dash, Rect2i(0, 0, mini(286, dash.get_width()), mini(14, dash.get_height())), Vector2i(10, 5))
		_text_audit["summary_move_%d" % row_idx] = {"text": "-", "style": "normal", "measured_w": EmeraldFontRef.measure_text("-", "normal", _cache_dir, _no_rom), "max_w": 286}
		_text_audit.erase("summary_move_pp_%d" % row_idx)
		return ImageTexture.create_from_image(img)
	var mdata := AssetDBRef.move(move_id, _cache_dir)
	var mtype := str(mdata.get("type", fallback_type)).strip_edges().to_lower()
	img.fill_rect(Rect2i(2, 2, 3, 16), TYPE_COLORS.get(mtype, UNKNOWN_TYPE_COLOR) as Color)
	var mname := _fit_text(TextTokensRef.resolve("{move:%d}" % move_id, _cache_dir), 286, "normal")
	var m_img := EmeraldFontRef.render_text_image(mname, INK_WHITE, SHADOW_DARK, "normal", 286, 0, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	img.blend_rect(m_img, Rect2i(0, 0, mini(286, m_img.get_width()), mini(14, m_img.get_height())), Vector2i(10, 5))
	_text_audit["summary_move_%d" % row_idx] = {"text": mname, "style": "normal", "measured_w": EmeraldFontRef.measure_text(mname, "normal", _cache_dir, _no_rom), "max_w": 286}
	var pp_str := "PP %d/%d" % [pp, pp_max]
	var p_img := EmeraldFontRef.render_text_image(pp_str, INK_WARN if pp == 0 else INK_WHITE, SHADOW_DARK, "small", 48, 0, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
	img.blend_rect(p_img, Rect2i(0, 0, mini(48, p_img.get_width()), mini(12, p_img.get_height())), Vector2i(296, 7))
	_text_audit["summary_move_pp_%d" % row_idx] = {"text": pp_str, "style": "small", "measured_w": EmeraldFontRef.measure_text(pp_str, "small", _cache_dir, _no_rom), "max_w": 48}
	return ImageTexture.create_from_image(img)

func _show_message(msg: String) -> void:
	_last_message = _sanitize_text(msg); _banner_visible = not _last_message.is_empty(); _refresh_banner()

func _clear_message() -> void:
	_banner_visible = false; _refresh_banner()

func _refresh_banner() -> void:
	if not _ui_built: return
	var show_b := _banner_visible and _mode in [MODE_BROWSE, MODE_HOLDING]
	_status_banner.visible = show_b
	_summary_key_line.visible = _summary_panel.visible and not show_b
	if show_b:
		var is_err := _last_message.contains("cannot") or _last_message.contains("sealed") or _last_message.contains("full") or _last_message.contains("must keep") or _last_message.contains("No Pokémon")
		_set_label_tex(_status_banner_text, "status_banner", _last_message, 912, "normal", INK_WARN if is_err else INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_LEFT, true)

func _refresh_all() -> void:
	if not _ui_built: return
	_refresh_headers(); _refresh_party(); _refresh_box_grid(); _refresh_summary()
	_refresh_confirm_popup(); _refresh_banner(); _refresh_action_popup(); _refresh_filter_popup()

func _refresh_headers() -> void:
	_party_header.texture = _cut_tex(304, 24, FILL_PANEL, EDGE_PANEL)
	_set_label_tex(_party_header_text, "party_header", ("PARTY %d/6" if _at_home else "REMOTE %d/6") % _party_mons.size(), 304, "normal", INK_WHITE if _at_home else INK_REMOTE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_box_header_bg.texture = _cut_tex(440, 24, FILL_PANEL, EDGE_CURSOR if (_zone == "header" and _mode in [MODE_BROWSE, MODE_HOLDING]) else EDGE_PANEL)
	var b_title := ("BOX %d SEALED" % (_box_idx + 1)) if _pc_sealed else ("BOX %d/%d (%d)" % [_box_idx + 1, BOX_COUNT, _box_counts[_box_idx]])
	_set_label_tex(_box_title_text, "box_title", b_title, 440, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	var f_active := is_filter_active()
	var f_bdr := EDGE_CURSOR if (_zone == "filter_btn" and _mode == MODE_BROWSE) else (EDGE_MATCH if f_active else EDGE_PANEL)
	(_filter_btn.get_node("BgTex") as TextureRect).texture = _cut_tex(184, 24, FILL_FILTER_ACTIVE if f_active else FILL_BUTTON, f_bdr)
	_set_label_tex(_filter_btn.get_node("LabelTex") as TextureRect, "filter_btn", ("F:%d" % _filter_matches.size()) if f_active else "FILTER", 184, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)

func _refresh_party() -> void:
	var f_active := is_filter_active()
	for i in range(PARTY_SLOTS):
		var btn := _party_slot_btns[i]; var mon := _get_party_mon(i)
		var sel := (_zone == "party" and _party_idx == i and _mode in [MODE_BROWSE, MODE_HOLDING, MODE_ACTION, MODE_RELEASE_1, MODE_RELEASE_2])
		var is_held := (_mode == MODE_HOLDING and str(_held.get("zone", "")) == "party" and int(_held.get("slot", -1)) == i)
		var content_names := ["IconTex", "NameTex", "LevelTex", "HpLabelTex", "HpBar", "HpText", "StatusTex", "ItemPip", "ShinyPip"]
		if mon == null:
			(btn.get_node("SlotBg") as TextureRect).texture = _cut_tex(288, 56, FILL_EMPTY_SLOT, EDGE_CURSOR if sel else EDGE_BUTTON)
			for nm in content_names:
				var cn := btn.get_node(nm) as Control; cn.visible = false; cn.modulate = Color(1, 1, 1, 1)
			btn.modulate = Color(1, 1, 1, 1); continue
		var matched := (not f_active) or _match_uid_set.has(str(mon.get("uid")))
		var hp := maxi(0, int(mon.get("current_hp"))); var mhp := compute_mon_max_hp(mon, _cache_dir); var fnt := hp <= 0
		var fill := (FILL_FAINT_SEL if sel else FILL_FAINT) if fnt else (FILL_HIGHLIGHT if sel else FILL_BUTTON)
		var bdr := EDGE_HOLD if is_held else (EDGE_CURSOR if sel else (EDGE_MATCH if (f_active and matched) else EDGE_BUTTON))
		(btn.get_node("SlotBg") as TextureRect).texture = _cut_tex(288, 56, fill, bdr)
		_load_slot_icon(btn.get_node("IconTex") as TextureRect, mon, 1)
		var g := int(mon.get("gender")); var g_sym := "♂" if g == 1 else ("♀" if g == 2 else "")
		_set_label_tex(btn.get_node("NameTex") as TextureRect, "party_name_%d" % i, _resolve_mon_name(mon) + g_sym, 200, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_LEFT, true)
		_set_label_tex(btn.get_node("LevelTex") as TextureRect, "party_lv_%d" % i, "%s%d" % [EmeraldFontRef.LV_TOKEN, int(mon.get("level"))], 32, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_RIGHT)
		(btn.get_node("HpBar") as TextureRect).texture = _make_hp_bar_tex(hp, mhp, 120, 4)
		_set_label_tex(btn.get_node("HpText") as TextureRect, "party_hp_%d" % i, "%d/%d" % [hp, mhp], 64, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_RIGHT)
		_apply_status_tex(btn.get_node("StatusTex") as TextureRect, hp, int(mon.get("status")), "party_status_%d" % i)
		for nm in ["NameTex", "LevelTex", "HpLabelTex", "HpBar", "HpText"]: (btn.get_node(nm) as Control).visible = true
		(btn.get_node("ItemPip") as Control).visible = int(mon.get("held_item_id")) > 0
		(btn.get_node("ShinyPip") as Control).visible = bool(mon.get("is_shiny"))
		var dim_inner := (not matched) and sel
		btn.modulate = Color(1, 1, 1, 1) if (matched or sel) else DIM_PARTY
		for nm in content_names:
			(btn.get_node(nm) as Control).modulate = DIM_PARTY if dim_inner else Color(1, 1, 1, 1)

func _refresh_box_grid() -> void:
	var unlocked := PcBoxServiceRef.can_withdraw_or_swap(_at_home, -1.0, _pc_sealed)
	_box_lock_badge.visible = not unlocked
	var lock_alpha := 1.0 if unlocked else 0.45
	var f_active := is_filter_active()
	for s in range(BOX_SLOTS):
		var bbtn := _box_slot_btns[s]; var mon := _get_box_mon(_box_idx, s)
		var sel := (_zone == "box" and _box_slot == s and _mode in [MODE_BROWSE, MODE_HOLDING, MODE_ACTION, MODE_RELEASE_1, MODE_RELEASE_2])
		var is_held := (_mode == MODE_HOLDING and str(_held.get("zone", "")) == "box" and int(_held.get("box", -1)) == _box_idx and int(_held.get("slot", -1)) == s)
		var slot_bg := bbtn.get_node("SlotBg") as TextureRect
		var content_names := ["IconTex", "ShinyPip", "FaintPip", "ItemPip"]
		if mon == null:
			slot_bg.texture = _double_cut_tex(96, 64, FILL_CELL, EDGE_CURSOR, EDGE_CURSOR) if sel else _cut_tex(96, 64, FILL_CELL, EDGE_CELL)
			for nm in content_names:
				var cn := bbtn.get_node(nm) as Control; cn.visible = false; cn.modulate = Color(1, 1, 1, 1)
			bbtn.modulate = Color(1, 1, 1, 1); continue
		var matched := (not f_active) or _match_uid_set.has(str(mon.get("uid")))
		if is_held and sel:
			slot_bg.texture = _double_cut_tex(96, 64, FILL_CELL, EDGE_HOLD, EDGE_CURSOR)
		elif is_held:
			slot_bg.texture = _double_cut_tex(96, 64, FILL_CELL, EDGE_HOLD, EDGE_HOLD)
		elif sel:
			slot_bg.texture = _double_cut_tex(96, 64, FILL_CELL, EDGE_CURSOR, EDGE_CURSOR)
		elif f_active and matched:
			slot_bg.texture = _cut_tex(96, 64, FILL_CELL, EDGE_MATCH)
		else:
			slot_bg.texture = _cut_tex(96, 64, FILL_CELL, EDGE_CELL)
		_load_slot_icon(bbtn.get_node("IconTex") as TextureRect, mon, 2)
		(bbtn.get_node("ShinyPip") as Control).visible = bool(mon.get("is_shiny"))
		(bbtn.get_node("FaintPip") as Control).visible = int(mon.get("current_hp")) <= 0
		(bbtn.get_node("ItemPip") as Control).visible = int(mon.get("held_item_id")) > 0
		var dim_inner := (not matched) and sel
		bbtn.modulate = Color(1, 1, 1, 1) if (matched or sel) else DIM_BOX
		var inner_mod := Color(DIM_BOX.r, DIM_BOX.g, DIM_BOX.b, DIM_BOX.a * lock_alpha) if dim_inner else Color(1, 1, 1, lock_alpha)
		for nm in content_names:
			(bbtn.get_node(nm) as Control).modulate = inner_mod

func _format_memoir(mon: Object) -> String:
	var day := int(mon.get("caught_game_day")); var aid := str(mon.get("caught_area_id")).strip_edges()
	var cat := str(mon.get("caught_category")).strip_edges(); var place_tag := ""
	if not aid.is_empty():
		var a_dict := NeighbourhoodsRef.area(aid)
		if a_dict.is_empty(): a_dict = NeighbourhoodsRef.route(aid)
		if not a_dict.is_empty(): place_tag = str(a_dict.get("name", "")).strip_edges()
	if place_tag.is_empty() and not cat.is_empty():
		place_tag = cat.replace("haunted_interior:", "").replace("_", " ").capitalize()
	return ("Day %d, %s" % [day, place_tag]) if (day > 0 and not place_tag.is_empty()) else (("Day %d" % day) if day > 0 else place_tag)

func _refresh_summary() -> void:
	var key_str := KEY_LINE_HOLDING if _mode == MODE_HOLDING else (KEY_LINE_FILTER if is_filter_active() else KEY_LINE_BROWSE)
	_set_label_tex(_summary_key_line, "summary_key_line", key_str, 912, "small", INK_MUTED, SHADOW_DARK)
	var mon := _get_focused_mon()
	var detail_nodes: Array[Control] = [
		_summary_portrait, _summary_name, _summary_level, _summary_hp_label, _summary_hp_bar, _summary_hp_text,
		_summary_stamina_label, _summary_stamina, _summary_nature_label, _summary_nature,
		_summary_ability_heading, _summary_ability, _summary_item_heading, _summary_item,
		_summary_memoir_heading, _summary_memoir, _summary_moves_heading,
	]
	if mon == null:
		for dn in detail_nodes: dn.visible = false
		for mt in _summary_move_trs: mt.visible = false
		_summary_shiny_pip.visible = false; _summary_type1.visible = false; _summary_type2.visible = false; _summary_status.visible = false
		_summary_empty.visible = true
		var hint := ("Pick a slot to place %s. (X: cancel)" % str(_held.get("name", "Pokémon"))) if _mode == MODE_HOLDING else ("REMOTE PC: Deposit party members (X: close)" if not _at_home else ("Empty slot • Stored: %d/540" % _total_boxed))
		_set_label_tex(_summary_empty, "summary_empty", hint, 944, "normal", INK_MUTED, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER, true); return
	_summary_empty.visible = false
	for dn in detail_nodes: dn.visible = true
	for mt in _summary_move_trs: mt.visible = true
	_load_summary_portrait(_summary_portrait, mon); _summary_shiny_pip.visible = bool(mon.get("is_shiny"))
	var dex := int(mon.get("dex")); var g := int(mon.get("gender"))
	var g_sym := "♂" if g == 1 else ("♀" if g == 2 else "")
	_set_label_tex(_summary_name, "summary_name", _resolve_mon_name(mon) + g_sym, 152, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_LEFT, true)
	_set_label_tex(_summary_level, "summary_level", "%s%d" % [EmeraldFontRef.LV_TOKEN, int(mon.get("level"))], 32, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_RIGHT)
	var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
	var types_v: Variant = AssetDBRef.species(dex, form, _cache_dir).get("types", [])
	var tlist: Array[String] = []
	if types_v is Array:
		for tv in (types_v as Array):
			var ts := str(tv).strip_edges().to_lower()
			if not ts.is_empty(): tlist.append(ts)
	if tlist.size() >= 1:
		var t0 := tlist[0]
		_summary_type1.texture = _make_pill_tex(64, 16, TYPE_COLORS.get(t0, UNKNOWN_TYPE_COLOR) as Color, t0.to_upper(), "normal")
		_text_audit["summary_type_0"] = {"text": t0.to_upper(), "style": "normal", "measured_w": EmeraldFontRef.measure_text(t0.to_upper(), "normal", _cache_dir, _no_rom), "max_w": 64}
		_summary_type1.visible = true
	else: _summary_type1.visible = false
	if tlist.size() >= 2:
		var t1 := tlist[1]
		_summary_type2.texture = _make_pill_tex(64, 16, TYPE_COLORS.get(t1, UNKNOWN_TYPE_COLOR) as Color, t1.to_upper(), "normal")
		_text_audit["summary_type_1"] = {"text": t1.to_upper(), "style": "normal", "measured_w": EmeraldFontRef.measure_text(t1.to_upper(), "normal", _cache_dir, _no_rom), "max_w": 64}
		_summary_type2.visible = true
	else: _summary_type2.visible = false
	var hp := maxi(0, int(mon.get("current_hp"))); var mhp := compute_mon_max_hp(mon, _cache_dir)
	_summary_status.position = Vector2(float(128 + 68 * mini(2, tlist.size())), 36.0)
	_apply_status_tex(_summary_status, hp, int(mon.get("status")), "summary_status")
	_summary_hp_bar.texture = _make_hp_bar_tex(hp, mhp, 104, 4)
	_set_label_tex(_summary_hp_text, "summary_hp", "%d/%d" % [hp, mhp], 64, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_RIGHT)
	_set_label_tex(_summary_stamina, "summary_stamina", "%d" % int(mon.get("stamina")), 64, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_RIGHT)
	_set_label_tex(_summary_nature, "summary_nature", format_nature_label(int(mon.get("original_nature")), int(mon.get("mint_nature")), _cache_dir), 120, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_RIGHT)
	var ab_id := int(mon.get("ability_id")); var it_id := int(mon.get("held_item_id"))
	_set_label_tex(_summary_ability, "summary_ability", TextTokensRef.resolve("{ability:%d}" % ab_id, _cache_dir) if ab_id > 0 else "None", 216, "normal", INK_WHITE, SHADOW_DARK)
	_set_label_tex(_summary_item, "summary_item", TextTokensRef.resolve("{item:%d}" % it_id, _cache_dir) if it_id > 0 else "None", 216, "normal", INK_WHITE, SHADOW_DARK)
	_set_label_tex(_summary_memoir, "summary_memoir", _format_memoir(mon), 216, "normal", INK_WHITE, SHADOW_DARK)
	var mv_entries: Array = [[0, 0, 0, ""], [0, 0, 0, ""], [0, 0, 0, ""], [0, 0, 0, ""]]
	var moves_v: Variant = mon.get("moves")
	if moves_v is Array:
		var slot_i := 0
		for mv in (moves_v as Array):
			if slot_i >= 4: break
			if mv is Dictionary and int((mv as Dictionary).get("move_id", 0)) > 0:
				var md: Dictionary = mv as Dictionary
				var mid := int(md["move_id"])
				var mdata := AssetDBRef.move(mid, _cache_dir)
				var pp_max := maxi(1, int(md.get("pp_max", int(mdata.get("pp", 10)))))
				var pp := clampi(int(md.get("pp", pp_max)), 0, pp_max)
				mv_entries[slot_i] = [mid, pp, pp_max, str(md.get("type", ""))]; slot_i += 1
	for mi in range(_summary_move_trs.size()):
		var ent: Array = mv_entries[mi]
		_summary_move_trs[mi].texture = _make_move_row_tex(int(ent[0]), int(ent[1]), int(ent[2]), mi, str(ent[3]))

func _open_action_menu() -> void:
	var mon := _get_focused_mon()
	if mon == null: _refresh_all(); return
	_action_items.clear()
	var unlocked := PcBoxServiceRef.can_withdraw_or_swap(_at_home, -1.0, _pc_sealed)
	if _zone == "party":
		if unlocked:
			_action_items.append({"id": "move", "label": "MOVE/SWAP", "enabled": true})
			_action_items.append({"id": "deposit", "label": "DEPOSIT", "enabled": true})
		else:
			_action_items.append({"id": "deposit", "label": "SEND TO PC", "enabled": true})
		_action_items.append({"id": "reorder", "label": "REORDER", "enabled": true})
		_action_items.append({"id": "release", "label": "RELEASE", "enabled": true})
	elif unlocked:
		_action_items.append({"id": "move", "label": "MOVE/SWAP", "enabled": true})
		_action_items.append({"id": "withdraw", "label": "WITHDRAW", "enabled": true})
		_action_items.append({"id": "release", "label": "RELEASE", "enabled": true})
	else:
		_action_items.append({"id": "withdraw", "label": "WITHDRAW", "enabled": false})
		_action_items.append({"id": "swap_blocked", "label": "SWAP", "enabled": false})
	_action_items.append({"id": "cancel", "label": "CANCEL", "enabled": true})
	_action_idx = 0; _mode = MODE_ACTION; _clear_message(); _emit_sfx("menu_select"); _refresh_all()

func _update_action_popup_highlight() -> void:
	for i in range(_action_btns.size()):
		var bg := _action_btns[i].get_node("BgTex") as TextureRect
		if i == _action_idx:
			bg.texture = _cut_tex(112, 17, FILL_HIGHLIGHT, EDGE_CURSOR); bg.visible = true
		else:
			bg.texture = null; bg.visible = false

func _refresh_action_popup() -> void:
	var show_p := (_mode == MODE_ACTION and not _action_items.is_empty())
	_action_popup.visible = show_p
	if not show_p: return
	for b in _action_btns:
		if is_instance_valid(b):
			if b.get_parent() == _action_popup: _action_popup.remove_child(b)
			b.queue_free()
	_action_btns.clear()
	var slot_rect := _frame_rect(_party_slot_btns[_party_idx]) if _zone == "party" else _frame_rect(_box_slot_btns[_box_slot])
	var ar := compute_action_popup_rect(slot_rect, _action_items.size())
	_action_popup.position = ar.position; _action_popup.size = ar.size
	_action_popup.texture = _cut_tex(int(ar.size.x), int(ar.size.y), FILL_POPUP, EDGE_PANEL)
	for i in range(_action_items.size()):
		var item: Dictionary = _action_items[i]
		var b := _mk_btn(_action_popup, "ActBtn_%s" % str(item["id"]), Rect2(4, 6 + i * 18, 112, 17))
		_mk_tex(b, "BgTex", Rect2(0, 0, 112, 17), false, false, false)
		_set_label_tex(_mk_tex(b, "LabelTex", Rect2(8, 3, 104, 16), true, false), "action_%d" % i, str(item["label"]), 104, "normal", INK_WHITE if bool(item["enabled"]) else INK_DISABLED, SHADOW_DARK)
		b.pressed.connect(func(): _action_idx = i; _execute_selected_action())
		b.mouse_entered.connect(func(): _action_idx = i; _update_action_popup_highlight())
		_action_btns.append(b)
	_action_idx = clampi(_action_idx, 0, _action_items.size() - 1)
	_update_action_popup_highlight()

func _execute_selected_action() -> void:
	if _action_idx < 0 or _action_idx >= _action_items.size(): _mode = MODE_BROWSE; _refresh_all(); return
	var aid := str(_action_items[_action_idx]["id"]); var mon := _get_focused_mon()
	if aid == "cancel" or mon == null: _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _refresh_all(); return
	var nm := _resolve_mon_name(mon)
	match aid:
		"move":
			_held = {"zone": _zone, "box": _box_idx if _zone == "box" else -1, "slot": _party_idx if _zone == "party" else _box_slot, "uid": str(mon.get("uid")), "name": nm, "reorder_only": false}
			_mode = MODE_HOLDING; _emit_sfx("menu_select"); _show_message("Holding %s - pick target slot." % nm); _refresh_all()
		"reorder":
			_held = {"zone": "party", "box": -1, "slot": _party_idx, "uid": str(mon.get("uid")), "name": nm, "reorder_only": true}
			_mode = MODE_HOLDING; _emit_sfx("menu_select"); _show_message("Reorder %s - pick party slot." % nm); _refresh_all()
		"deposit":
			var res := PcBoxServiceRef.deposit_from_party(_db, _party_idx); _mode = MODE_BROWSE
			if bool(res.get("ok", false)):
				_emit_sfx("use_item"); reload_from_db()
				if _party_mons.size() > 0 and _party_idx >= _party_mons.size(): _party_idx = _party_mons.size() - 1; _refresh_all()
				_show_message("Sent %s to Box %d!" % [nm, int(res["box_index"]) + 1]); party_or_box_changed.emit("deposit", res)
			else:
				_emit_sfx("menu_cancel"); _show_message(reason_to_message(str(res.get("reason", "")), "deposit")); _refresh_all()
		"withdraw":
			var res := PcBoxServiceRef.withdraw_to_party(_db, _box_idx, _box_slot, _at_home, _pc_sealed); _mode = MODE_BROWSE
			if bool(res.get("ok", false)):
				_emit_sfx("use_item"); reload_from_db(); _show_message("Withdrew %s to party!" % nm); party_or_box_changed.emit("withdraw", res)
			else:
				_emit_sfx("menu_cancel"); _show_message(reason_to_message(str(res.get("reason", "")), "withdraw")); _refresh_all()
		"swap_blocked":
			var res := PcBoxServiceRef.swap_party_and_box(_db, 0, _box_idx, _box_slot, _at_home, _pc_sealed)
			_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _show_message(reason_to_message(str(res.get("reason", "stranded_not_at_home")), "swap")); _refresh_all()
		"release":
			_begin_release_prompt(mon)

func _begin_release_prompt(mon: Object) -> void:
	var block := ""
	if _zone == "box" and not PcBoxServiceRef.can_withdraw_or_swap(_at_home, -1.0, _pc_sealed):
		block = "pc_sealed" if _pc_sealed else "stranded_not_at_home"
	elif _zone == "party":
		var uid_s := str(mon.get("uid")); var rem := 0; var able := 0
		for pm in _party_mons:
			if pm is Object and str((pm as Object).get("uid")) != uid_s:
				rem += 1
				if int((pm as Object).get("current_hp")) > 0: able += 1
		if rem <= 0 or able <= 0: block = "cannot_leave_zero_able"
	if not block.is_empty():
		_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _show_message(reason_to_message(block, "release")); _refresh_all(); return
	var nm := _resolve_mon_name(mon)
	_release_target = {"uid": str(mon.get("uid")), "name": nm}
	_mode = MODE_RELEASE_1; _confirm_idx = 1; _confirm_prompt = "Release %s?" % nm # default NO (1)
	_clear_message(); _emit_sfx("menu_select"); _refresh_all()

func _refresh_confirm_popup() -> void:
	var show_c := _mode in [MODE_RELEASE_1, MODE_RELEASE_2]
	_confirm_msg_box.visible = show_c; _confirm_choice_box.visible = show_c
	_summary_panel.visible = not show_c
	if not show_c: return
	var clean_p := _sanitize_text(_confirm_prompt)
	var max_lw := 0
	for wl in EmeraldFontRef.wrap_lines(clean_p, 776, "normal", _cache_dir, _no_rom):
		max_lw = maxi(max_lw, EmeraldFontRef.measure_text(wl, "normal", _cache_dir, _no_rom))
	_confirm_msg_text.texture = EmeraldFontRef.render_text_texture(clean_p, INK_WHITE, SHADOW_DARK, "normal", 776, 0, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom, true)
	_text_audit["confirm_prompt"] = {"text": clean_p, "style": "normal", "measured_w": max_lw, "max_w": 776}
	(_confirm_yes_btn.get_node("BgTex") as TextureRect).texture = _cut_tex(104, 22, FILL_HIGHLIGHT if _confirm_idx == 0 else FILL_BUTTON, EDGE_CURSOR if _confirm_idx == 0 else EDGE_BUTTON)
	(_confirm_no_btn.get_node("BgTex") as TextureRect).texture = _cut_tex(104, 22, FILL_HIGHLIGHT if _confirm_idx == 1 else FILL_BUTTON, EDGE_CURSOR if _confirm_idx == 1 else EDGE_BUTTON)

func _activate_release_confirm() -> void:
	if _confirm_idx != 0: _cancel_release(); return
	if _mode == MODE_RELEASE_1:
		_mode = MODE_RELEASE_2; _confirm_idx = 1; _confirm_prompt = "Are you sure? It cannot come back." # reset NO (1)
		_emit_sfx("menu_select"); _refresh_confirm_popup(); return
	if _mode == MODE_RELEASE_2:
		var uid := str(_release_target.get("uid", "")); var nm := str(_release_target.get("name", "Pokémon"))
		var res := PcBoxServiceRef.release_pokemon(_db, uid, _at_home, _pc_sealed)
		_mode = MODE_BROWSE; _release_target.clear(); _confirm_idx = 1; _confirm_prompt = ""
		if bool(res.get("ok", false)):
			_emit_sfx("use_item"); reload_from_db()
			if _zone == "party" and _party_mons.size() > 0 and _party_idx >= _party_mons.size(): _party_idx = _party_mons.size() - 1; _refresh_all()
			_show_message("Goodbye, %s!" % nm); party_or_box_changed.emit("release", res)
		else:
			_emit_sfx("menu_cancel"); _show_message(reason_to_message(str(res.get("reason", "")), "release")); _refresh_all()

func _cancel_release() -> void:
	_mode = MODE_BROWSE; _release_target.clear(); _confirm_idx = 1; _confirm_prompt = ""; _emit_sfx("menu_cancel"); _refresh_all()

func _commit_drop() -> void:
	var fz := str(_held.get("zone", "")); var fb := int(_held.get("box", -1)); var fs := int(_held.get("slot", -1))
	var nm := str(_held.get("name", "Pokémon"))
	if bool(_held.get("reorder_only", false)) and _zone != "party":
		_emit_sfx("menu_cancel"); _show_message("Pick a party slot to reorder."); return
	if (_zone == "party" and fz == "party" and _party_idx == fs) or (_zone == "box" and fz == "box" and _box_idx == fb and _box_slot == fs):
		_held.clear(); _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _show_message("Move cancelled."); _refresh_all(); return
	var res: Dictionary = {"ok": false, "reason": "invalid_slot"}; var verb := "move"; var ok_msg := ""
	if fz == "party" and _zone == "party":
		res = PcBoxServiceRef.reorder_party(_db, fs, clampi(_party_idx, 0, maxi(0, _party_mons.size() - 1))); verb = "reorder"; ok_msg = "Reordered party."
	elif fz == "party" and _zone == "box":
		if _get_box_mon(_box_idx, _box_slot) == null:
			res = PcBoxServiceRef.deposit_from_party(_db, fs, _box_idx, _box_slot); verb = "deposit"; ok_msg = "Sent %s to Box %d!" % [nm, _box_idx + 1]
		else:
			res = PcBoxServiceRef.swap_party_and_box(_db, fs, _box_idx, _box_slot, _at_home, _pc_sealed); verb = "swap"; ok_msg = "Swapped %s!" % nm
	elif fz == "box" and _zone == "party":
		if _get_party_mon(_party_idx) == null:
			res = PcBoxServiceRef.withdraw_to_party(_db, fb, fs, _at_home, _pc_sealed); verb = "withdraw"; ok_msg = "Withdrew %s to party!" % nm
		else:
			res = PcBoxServiceRef.swap_party_and_box(_db, _party_idx, fb, fs, _at_home, _pc_sealed); verb = "swap"; ok_msg = "Swapped %s!" % nm
	elif fz == "box" and _zone == "box":
		res = PcBoxServiceRef.move_within_boxes(_db, fb, fs, _box_idx, _box_slot, _at_home, _pc_sealed); verb = "move"
		ok_msg = ("Swapped in Box %d!" % (_box_idx + 1)) if bool(res.get("swapped", false)) else ("Moved %s to Box %d!" % [nm, _box_idx + 1])
	_held.clear(); _mode = MODE_BROWSE
	if bool(res.get("ok", false)):
		_emit_sfx("use_item"); reload_from_db(); _show_message(ok_msg); party_or_box_changed.emit(verb, res)
	else:
		_emit_sfx("menu_cancel"); _show_message(reason_to_message(str(res.get("reason", "")), verb)); _refresh_all()

func open_filter_popup() -> void:
	if _mode in [MODE_HOLDING, MODE_FILTER, MODE_RELEASE_1, MODE_RELEASE_2]: return
	_mode = MODE_FILTER; _filter_row = 0; _filter_btn_idx = 0; _clear_message(); _emit_sfx("menu_select"); _refresh_all()

func close_filter_popup() -> void:
	if _mode != MODE_FILTER: return
	_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _refresh_all()

func _refresh_filter_popup() -> void:
	_filter_popup.visible = (_mode == MODE_FILTER)
	if not _filter_popup.visible: return
	_set_label_tex(_filter_title, "filter_title", "SEARCH ALL 18 BOXES", 400, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_filter_name_bg.texture = _cut_tex(368, 20, FILL_BUTTON, EDGE_CURSOR if _filter_row == 0 else EDGE_PANEL)
	_set_label_tex(_filter_name_text, "filter_name", "NAME: %s%s" % [_filter_name, "■" if _filter_row == 0 else ""], 352, "normal", INK_WHITE, SHADOW_DARK)
	var is_all := (_filter_type == "all")
	_filter_type_bg.texture = _cut_tex(368, 20, FILL_BUTTON if is_all else (TYPE_COLORS.get(_filter_type, UNKNOWN_TYPE_COLOR) as Color), EDGE_CURSOR if _filter_row == 1 else EDGE_PANEL)
	_set_label_tex(_filter_type_text, "filter_type", "TYPE: < %s >" % ("ALL" if is_all else _filter_type.to_upper()), 352, "normal", INK_WHITE, SHADOW_DARK)
	var c_txt := "Enter name or pick type."
	if is_filter_active():
		var boxes_hit: Array[String] = []; var seen_b := {}
		for m in _filter_matches:
			var bk := "P" if str(m["zone"]) == "party" else ("B%d" % (int(m["box_index"]) + 1))
			if not seen_b.has(bk): seen_b[bk] = true; boxes_hit.append(bk)
		c_txt = ("Matches: %d (%s)" % [_filter_matches.size(), ",".join(boxes_hit)]) if not _filter_matches.is_empty() else "Matches: 0"
	_set_label_tex(_filter_count_text, "filter_count", c_txt, 384, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	for fi in range(_filter_action_btns.size()):
		var fb := _filter_action_btns[fi]; var sel := (_filter_row == 2 and _filter_btn_idx == fi)
		(fb.get_node("BgTex") as TextureRect).texture = _cut_tex(112, 24, FILL_HIGHLIGHT if sel else FILL_BUTTON, EDGE_CURSOR if sel else EDGE_PANEL)
		_set_label_tex(fb.get_node("LabelTex") as TextureRect, "filter_act_%d" % fi, str(fb.get_meta("label")), 112, "normal", INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)

func _cycle_filter_type(delta: int) -> void:
	var all_types: Array[String] = ["all"]; all_types.append_array(TYPE_ORDER)
	var idx := all_types.find(_filter_type)
	_filter_type = all_types[posmod(maxi(0, idx) + delta, all_types.size())]
	_recompute_filter(); _emit_sfx("menu_move"); _refresh_all()

func _on_filter_action_pressed(fi: int) -> void:
	if fi == 0:
		_mode = MODE_BROWSE
		if is_filter_active(): jump_filter_match(1)
		else: _refresh_all()
	elif fi == 1: clear_filter(); _emit_sfx("menu_cancel")
	else: close_filter_popup()

func _close_action_menu() -> void:
	_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _refresh_all()

func _switch_box(delta: int) -> void:
	_box_idx = posmod(_box_idx + delta, BOX_COUNT); _clear_message(); _emit_sfx("menu_move"); _refresh_all()

func _on_box_arrow_clicked(delta: int) -> void:
	if _mode == MODE_ACTION: _close_action_menu(); return
	if _mode == MODE_BROWSE or (_mode == MODE_HOLDING and not bool(_held.get("reorder_only", false))):
		_switch_box(delta)

func _on_filter_btn_clicked() -> void:
	if _mode == MODE_ACTION: _close_action_menu(); return
	if _mode == MODE_BROWSE: open_filter_popup()

func _on_party_slot_hovered(idx: int) -> void:
	if _mode in [MODE_BROWSE, MODE_HOLDING]: _zone = "party"; _party_idx = idx; _refresh_all()

func _on_party_slot_clicked(idx: int) -> void:
	if _mode == MODE_BROWSE: _zone = "party"; _party_idx = idx; _open_action_menu()
	elif _mode == MODE_ACTION: _zone = "party"; _party_idx = idx; _close_action_menu()
	elif _mode == MODE_HOLDING: _zone = "party"; _party_idx = idx; _commit_drop()

func _on_box_slot_hovered(slot: int) -> void:
	if _mode in [MODE_BROWSE, MODE_HOLDING] and not (_mode == MODE_HOLDING and bool(_held.get("reorder_only", false))):
		_zone = "box"; _box_slot = slot; _refresh_all()

func _on_box_slot_clicked(slot: int) -> void:
	if _mode == MODE_BROWSE: _zone = "box"; _box_slot = slot; _open_action_menu()
	elif _mode == MODE_ACTION: _zone = "box"; _box_slot = slot; _close_action_menu()
	elif _mode == MODE_HOLDING and not bool(_held.get("reorder_only", false)): _zone = "box"; _box_slot = slot; _commit_drop()

func _extract_typed_char(ke: InputEventKey) -> String:
	if ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed: return ""
	if ke.unicode >= 32 and ke.unicode <= 126:
		var ch := String.chr(ke.unicode)
		return ch if (ch != "*" and ch != "|" and ch != "_") else ""
	var kc := ke.keycode
	if kc >= KEY_A and kc <= KEY_Z: return String.chr((65 if ke.shift_pressed else 97) + (kc - KEY_A))
	if kc >= KEY_0 and kc <= KEY_9 and not ke.shift_pressed: return String.chr(48 + (kc - KEY_0))
	return " " if kc == KEY_SPACE else ("-" if kc == KEY_MINUS else ("'" if kc == KEY_APOSTROPHE else ""))

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _screenshot_mode or not (event is InputEventKey): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo: return
	match _mode:
		MODE_RELEASE_1, MODE_RELEASE_2: _handle_release_key(ke.keycode)
		MODE_FILTER: _handle_filter_key(ke)
		MODE_ACTION: _handle_action_key(ke.keycode)
		MODE_HOLDING: _handle_browse_key(ke, true)
		_: _handle_browse_key(ke, false)
	if get_viewport() != null: get_viewport().set_input_as_handled()

func _handle_release_key(kc: Key) -> void:
	match kc:
		KEY_UP, KEY_W, KEY_DOWN, KEY_S, KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D:
			_confirm_idx = 1 - _confirm_idx; _emit_sfx("menu_move"); _refresh_confirm_popup()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: _activate_release_confirm()
		KEY_ESCAPE, KEY_X: _cancel_release()

func _handle_action_key(kc: Key) -> void:
	var n := _action_items.size()
	match kc:
		KEY_UP, KEY_W:
			if n > 0: _action_idx = posmod(_action_idx - 1, n); _emit_sfx("menu_move"); _update_action_popup_highlight()
		KEY_DOWN, KEY_S:
			if n > 0: _action_idx = posmod(_action_idx + 1, n); _emit_sfx("menu_move"); _update_action_popup_highlight()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: _execute_selected_action()
		KEY_ESCAPE, KEY_X: _close_action_menu()

func _handle_filter_key(ke: InputEventKey) -> void:
	var kc := ke.keycode
	if kc == KEY_ESCAPE: close_filter_popup(); return
	if kc == KEY_UP or kc == KEY_DOWN:
		_filter_row = posmod(_filter_row + (-1 if kc == KEY_UP else 1), 3); _emit_sfx("menu_move"); _refresh_filter_popup(); return
	if _filter_row == 0:
		if kc == KEY_BACKSPACE:
			if not _filter_name.is_empty(): _filter_name = _filter_name.substr(0, _filter_name.length() - 1); _recompute_filter(); _refresh_all()
		elif kc == KEY_ENTER or kc == KEY_KP_ENTER: _on_filter_action_pressed(0)
		elif kc == KEY_TAB: _filter_row = 1; _emit_sfx("menu_move"); _refresh_filter_popup()
		else:
			var ch := _extract_typed_char(ke)
			if not ch.is_empty() and _filter_name.length() < MAX_FILTER_NAME_LEN: _filter_name += ch; _recompute_filter(); _refresh_all()
		return
	if _filter_row == 1:
		match kc:
			KEY_LEFT, KEY_A: _cycle_filter_type(-1)
			KEY_RIGHT, KEY_D: _cycle_filter_type(1)
			KEY_W: _filter_row = 0; _emit_sfx("menu_move"); _refresh_filter_popup()
			KEY_S, KEY_TAB: _filter_row = 2; _emit_sfx("menu_move"); _refresh_filter_popup()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: _on_filter_action_pressed(0)
			KEY_X: close_filter_popup()
		return
	match kc:
		KEY_LEFT, KEY_A: _filter_btn_idx = posmod(_filter_btn_idx - 1, 3); _emit_sfx("menu_move"); _refresh_filter_popup()
		KEY_RIGHT, KEY_D, KEY_TAB: _filter_btn_idx = posmod(_filter_btn_idx + 1, 3); _emit_sfx("menu_move"); _refresh_filter_popup()
		KEY_W: _filter_row = 1; _emit_sfx("menu_move"); _refresh_filter_popup()
		KEY_S: _filter_row = 0; _emit_sfx("menu_move"); _refresh_filter_popup()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: _on_filter_action_pressed(_filter_btn_idx)
		KEY_X: close_filter_popup()

func _handle_browse_key(ke: InputEventKey, is_holding: bool) -> void:
	var kc := ke.keycode; var ro := is_holding and bool(_held.get("reorder_only", false))
	match kc:
		KEY_Q:
			if not ro: _switch_box(-1)
		KEY_E:
			if not ro: _switch_box(1)
		KEY_F:
			if not is_holding: open_filter_popup()
		KEY_TAB:
			if not is_holding and is_filter_active(): jump_filter_match(-1 if ke.shift_pressed else 1)
		KEY_BRACKETLEFT:
			if not is_holding and is_filter_active(): jump_filter_match(-1)
		KEY_BRACKETRIGHT:
			if not is_holding and is_filter_active(): jump_filter_match(1)
		KEY_UP, KEY_W: _move_cursor(0, -1, ro)
		KEY_DOWN, KEY_S: _move_cursor(0, 1, ro)
		KEY_LEFT, KEY_A: _move_cursor(-1, 0, ro)
		KEY_RIGHT, KEY_D: _move_cursor(1, 0, ro)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			if is_holding: _commit_drop()
			elif _zone == "filter_btn": open_filter_popup()
			elif _zone == "header": _switch_box(1)
			else: _open_action_menu()
		KEY_ESCAPE, KEY_X:
			if is_holding: _held.clear(); _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _show_message("Move cancelled."); _refresh_all()
			else: close_screen()

func _move_cursor(dx: int, dy: int, reorder_only: bool) -> void:
	if reorder_only:
		if dy != 0: _party_idx = posmod(_party_idx + dy, maxi(1, _party_mons.size())); _emit_sfx("menu_move"); _refresh_all()
		return
	if _zone == "header":
		if dx != 0: _switch_box(dx); return
		if dy > 0: _zone = "box"; _box_slot = _box_slot % BOX_COLS
		elif dy < 0: _zone = "box"; _box_slot = (BOX_ROWS - 1) * BOX_COLS + (_box_slot % BOX_COLS)
	elif _zone == "filter_btn":
		if dx < 0: _zone = "header"
		elif dy > 0: _zone = "box"; _box_slot = BOX_COLS - 1
	elif _zone == "party":
		if dy != 0: _party_idx = posmod(_party_idx + dy, PARTY_SLOTS)
		elif dx > 0: _zone = "box"; _box_slot = mini(_party_idx, BOX_ROWS - 1) * BOX_COLS
	else:
		var col := _box_slot % BOX_COLS; var row := _box_slot / BOX_COLS
		if dx < 0:
			if col == 0: _zone = "party"; _party_idx = mini(row, PARTY_SLOTS - 1)
			else: _box_slot = row * BOX_COLS + (col - 1)
		elif dx > 0: _box_slot = row * BOX_COLS + ((col + 1) % BOX_COLS)
		elif dy < 0:
			if row == 0: _zone = "header"
			else: _box_slot = (row - 1) * BOX_COLS + col
		elif dy > 0:
			if row == BOX_ROWS - 1: _zone = "header"
			else: _box_slot = (row + 1) * BOX_COLS + col
	_clear_message(); _emit_sfx("menu_move"); _refresh_all()

func close_screen() -> void:
	_emit_sfx("menu_cancel"); visible = false; closed.emit()

func apply_demo_stage(stage: String) -> void:
	match stage.strip_edges().to_lower():
		"home": _mode = MODE_BROWSE; _zone = "party"; _party_idx = 0; _clear_message(); _refresh_all()
		"filter": open_filter_popup()
		"release_confirm_1":
			var m := _get_focused_mon()
			if m != null: _begin_release_prompt(m)
		"release_confirm_2":
			var m2 := _get_focused_mon()
			if m2 != null:
				_begin_release_prompt(m2)
				if _mode == MODE_RELEASE_1: _confirm_idx = 0; _activate_release_confirm()
		"remote_send": _at_home = false; _apply_chrome(); _mode = MODE_BROWSE; _zone = "party"; _party_idx = 0; _open_action_menu()
		"stranded_error": _at_home = false; _apply_chrome(); _mode = MODE_BROWSE; _zone = "box"; _box_slot = 0; _show_message(reason_to_message("stranded_not_at_home", "withdraw")); _refresh_all()

func get_ui_state() -> Dictionary:
	var mon := _get_focused_mon(); var aids: Array[String] = []
	for d in _action_items: aids.append(str(d["id"]))
	return {
		"visible": visible, "at_home": _at_home, "pc_sealed": _pc_sealed, "mode": _mode, "zone": _zone,
		"party_idx": _party_idx, "party_count": _party_mons.size(), "box_idx": _box_idx, "box_slot": _box_slot,
		"total_boxed": _total_boxed, "focused_uid": str(mon.get("uid")) if mon != null else "",
		"focused_dex": int(mon.get("dex")) if mon != null else 0, "held": _held.duplicate(true),
		"action_idx": _action_idx, "action_ids": aids, "confirm_idx": _confirm_idx, "confirm_prompt": _confirm_prompt,
		"filter_active": is_filter_active(), "filter_name": _filter_name, "filter_type": _filter_type,
		"filter_row": _filter_row, "filter_match_count": _filter_matches.size(),
		"filter_matches": _filter_matches.duplicate(true), "last_message": _last_message, "banner_visible": _banner_visible,
	}

func get_rendered_text_audit() -> Dictionary:
	return _text_audit.duplicate(true)

func _frame_rect(c: Control) -> Rect2:
	if c == null: return Rect2()
	var pos := c.position; var cur := c.get_parent()
	while cur != null and cur != emerald_canvas:
		if cur is Control: pos += (cur as Control).position
		cur = cur.get_parent()
	return Rect2(pos, c.size)

func get_layout_rects() -> Dictionary:
	var p_rects: Array[Rect2] = []; var b_rects: Array[Rect2] = []; var m_rects: Array[Rect2] = []; var f_btns: Array[Rect2] = []
	for b in _party_slot_btns: p_rects.append(_frame_rect(b))
	for bb in _box_slot_btns: b_rects.append(_frame_rect(bb))
	for mt in _summary_move_trs: m_rects.append(_frame_rect(mt))
	for fb in _filter_action_btns: f_btns.append(_frame_rect(fb))
	return {
		"root": Rect2(position, size), "emerald_canvas": Rect2(emerald_canvas.position, emerald_canvas.size),
		"emerald_scale": emerald_canvas.scale, "party_header": _frame_rect(_party_header),
		"box_header": _frame_rect(_box_header_bg), "prev_box_btn": _frame_rect(_prev_box_btn),
		"next_box_btn": _frame_rect(_next_box_btn), "filter_btn": _frame_rect(_filter_btn),
		"party_panel": _frame_rect(_party_panel), "box_panel": _frame_rect(_box_panel),
		"locked_badge": _frame_rect(_box_lock_badge), "summary_panel": _frame_rect(_summary_panel),
		"summary_portrait": _frame_rect(_summary_portrait), "summary_shiny_pip": _frame_rect(_summary_shiny_pip),
		"summary_name": _frame_rect(_summary_name), "summary_level": _frame_rect(_summary_level),
		"summary_type1": _frame_rect(_summary_type1), "summary_type2": _frame_rect(_summary_type2),
		"summary_status": _frame_rect(_summary_status), "summary_hp_label": _frame_rect(_summary_hp_label),
		"summary_hp_bar": _frame_rect(_summary_hp_bar), "summary_hp_text": _frame_rect(_summary_hp_text),
		"summary_stamina_label": _frame_rect(_summary_stamina_label), "summary_stamina": _frame_rect(_summary_stamina),
		"summary_nature_label": _frame_rect(_summary_nature_label), "summary_nature": _frame_rect(_summary_nature),
		"summary_ability": _frame_rect(_summary_ability), "summary_item": _frame_rect(_summary_item),
		"summary_memoir": _frame_rect(_summary_memoir), "summary_moves": m_rects,
		"summary_key_line": _frame_rect(_summary_key_line), "summary_empty": _frame_rect(_summary_empty),
		"status_banner": _frame_rect(_status_banner), "action_popup": _frame_rect(_action_popup),
		"filter_popup": _frame_rect(_filter_popup), "filter_name_bg": _frame_rect(_filter_name_bg),
		"filter_type_bg": _frame_rect(_filter_type_bg), "filter_action_btns": f_btns,
		"confirm_msg_box": _frame_rect(_confirm_msg_box), "confirm_choice_box": _frame_rect(_confirm_choice_box),
		"confirm_yes_btn": _frame_rect(_confirm_yes_btn), "confirm_no_btn": _frame_rect(_confirm_no_btn),
		"party_slots": p_rects, "box_slots": b_rects,
	}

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
	if img != null and not img.is_empty() and img.save_png(_screenshot_path) == OK:
		print("SCREENSHOT_SAVED %s" % _screenshot_path.get_file()); get_tree().quit(0)
	else:
		printerr("[FAIL] Failed to save PC Box screenshot"); get_tree().quit(1)
