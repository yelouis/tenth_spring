class_name PcBoxScreen
extends Control

## Emerald 240x160 (x4 -> 960x640) PC Box Screen & Remote "Send to PC" (Item 142, M203, P6-6).
## Decision 99 Option A, Decisions 101-102, F137. All DB mutations delegate to PcBoxService.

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

const RECT_PARTY_HEADER := Rect2(2, 1, 76, 15); const RECT_BOX_HEADER := Rect2(80, 1, 110, 15)
const RECT_PREV_BOX_BTN := Rect2(80, 1, 12, 15); const RECT_BOX_TITLE := Rect2(92, 1, 86, 15)
const RECT_NEXT_BOX_BTN := Rect2(178, 1, 12, 15); const RECT_FILTER_BTN := Rect2(192, 1, 46, 15)
const RECT_PARTY_PANEL := Rect2(2, 17, 76, 88); const RECT_BOX_PANEL := Rect2(80, 17, 158, 88)
const RECT_SUMMARY_PANEL := Rect2(2, 106, 236, 52); const RECT_STATUS_BANNER := Rect2(4, 136, 232, 20)
const RECT_FILTER_POPUP := Rect2(34, 24, 172, 74)
const RECT_CONFIRM_MSG := Rect2(2, 106, 174, 52); const RECT_CONFIRM_CHOICE := Rect2(178, 106, 60, 52)
const PARTY_SLOT_NAME_X: int = 13; const PARTY_SLOT_LEVEL_RIGHT_X: int = 69; const PARTY_SLOT_NAME_LEVEL_GAP: int = 2
const RECT_SUMMARY_PORTRAIT := Rect2(8, 4, 32, 32); const RECT_SUMMARY_SHINY_PIP := Rect2(9, 5, 4, 4)
const RECT_SUMMARY_PAGE_HINT := Rect2(6, 37, 37, 10) # 37 px (+1 vs 36) because ROM FONT_SMALL ':' (0xF0) is 7 px -> "M:MOVES" = 37 px exact; leaves 2 px gap before x=45
const RECT_SUMMARY_ABILITY := Rect2(45, 25, 92, 10); const RECT_SUMMARY_ITEM := Rect2(139, 25, 90, 10)
const RECT_SUMMARY_MEMOIR := Rect2(45, 35, 184, 10)
const RECT_SUMMARY_MOVES: Array[Rect2] = [
	Rect2(45, 25, 92, 10), Rect2(139, 25, 90, 10), Rect2(45, 35, 92, 10), Rect2(139, 35, 90, 10),
]

const INK_DARK := Color8(66, 66, 66, 255); const INK_MUTED := Color8(138, 138, 146, 255)
const INK_WHITE := Color8(255, 255, 255, 255); const INK_WARN := Color8(180, 48, 24, 255)
const INK_REMOTE := Color8(255, 228, 132, 255); const SHADOW_LIGHT := Color8(214, 206, 214, 255)
const SHADOW_DARK := Color8(48, 56, 72, 255); const SHADOW_PARTY := Color8(57, 74, 99, 255)
const SHADOW_FAINT := Color8(99, 57, 41, 255); const BORDER_CURSOR := Color8(255, 115, 49, 255)
const BORDER_HOLD := Color8(64, 232, 192, 255); const BORDER_MATCH := Color8(255, 224, 64, 255)
const BORDER_IDLE := Color8(74, 74, 98, 255); const BORDER_PANEL := Color8(56, 68, 82, 255)
const FILL_BG_HOME := Color8(64, 112, 92, 255); const FILL_BG_REMOTE := Color8(68, 76, 98, 255)
const FILL_HEADER_HOME := Color8(46, 84, 108, 255); const FILL_HEADER_REMOTE := Color8(96, 72, 48, 255)
const FILL_FILTER_IDLE := Color8(58, 92, 116, 255); const FILL_FILTER_ACTIVE := Color8(186, 128, 24, 255)
const FILL_PARTY_BG := Color8(88, 124, 104, 255); const FILL_SLOT_NORMAL := Color8(57, 148, 222, 255)
const FILL_SLOT_SELECTED := Color8(123, 213, 238, 255); const FILL_SLOT_FAINT := Color8(197, 106, 16, 255)
const FILL_SLOT_FAINT_SEL := Color8(255, 189, 148, 255); const FILL_SLOT_EMPTY := Color8(124, 138, 122, 255)
const FILL_SLOT_HELD := Color8(68, 168, 152, 255); const FILL_BOX_LOCKED := Color8(118, 122, 132, 255)

const BOX_WALLPAPERS: Array[Color] = [
	Color8(152, 204, 140, 255), Color8(144, 188, 216, 255), Color8(214, 196, 148, 255),
	Color8(172, 162, 206, 255), Color8(196, 174, 154, 255), Color8(156, 202, 192, 255),
]
const TYPE_ORDER: Array[String] = [
	"normal", "fighting", "flying", "poison", "ground", "rock",
	"bug", "ghost", "steel", "fire", "water", "grass",
	"electric", "psychic", "ice", "dragon", "dark", "fairy",
]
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
const STATUS_LABELS: Dictionary = {1: "PAR", 2: "SLP", 3: "FRZ", 4: "BRN", 5: "PSN", 6: "TOX", 7: "FNT"}
const STATUS_COLORS: Dictionary = {
	"PAR": Color8(198, 162, 24, 255), "SLP": Color8(128, 134, 152, 255), "FRZ": Color8(86, 172, 206, 255),
	"BRN": Color8(206, 78, 44, 255), "PSN": Color8(152, 68, 168, 255), "TOX": Color8(116, 42, 138, 255),
	"FNT": Color8(186, 48, 32, 255),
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
var _last_message: String = ""; var _banner_visible: bool = false; var _text_audit: Dictionary = {}; var _summary_page: int = 0

var _bg_tex: TextureRect; var _party_header: TextureRect; var _party_header_text: TextureRect
var _box_header_bg: TextureRect; var _prev_box_btn: Button; var _next_box_btn: Button
var _box_title_text: TextureRect; var _filter_btn: Button; var _party_panel: TextureRect
var _party_slot_btns: Array[Button] = []; var _box_panel: TextureRect; var _box_lock_badge: TextureRect
var _box_slot_btns: Array[Button] = []; var _summary_panel: NinePatchRect
var _summary_portrait: TextureRect; var _summary_shiny_pip: TextureRect; var _summary_name: TextureRect
var _summary_type1: TextureRect; var _summary_type2: TextureRect; var _summary_hp_bar: TextureRect
var _summary_hp_text: TextureRect; var _summary_status: TextureRect; var _summary_stamina: TextureRect
var _summary_nature: TextureRect; var _summary_ability: TextureRect; var _summary_item: TextureRect
var _summary_move_trs: Array[TextureRect] = []; var _summary_memoir: TextureRect; var _summary_page_hint: TextureRect; var _summary_empty: TextureRect
var _status_banner: NinePatchRect; var _status_banner_text: TextureRect
var _action_popup: NinePatchRect; var _action_cursor: TextureRect; var _action_btns: Array[Button] = []
var _filter_popup: NinePatchRect; var _filter_title: TextureRect; var _filter_cursor: TextureRect
var _filter_name_bg: TextureRect; var _filter_name_text: TextureRect
var _filter_type_bg: TextureRect; var _filter_type_text: TextureRect
var _filter_count_text: TextureRect; var _filter_action_btns: Array[Button] = []
var _confirm_msg_box: NinePatchRect; var _confirm_msg_text: TextureRect
var _confirm_choice_box: NinePatchRect; var _confirm_cursor: TextureRect
var _confirm_yes_btn: Button; var _confirm_no_btn: Button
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

static func compute_party_slot_text_rects(level: int, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> Dictionary:
	var lv_text := "%s%d" % [EmeraldFontRef.LV_TOKEN, level]
	var lv_w := maxi(1, EmeraldFontRef.measure_text(lv_text, "small", cache_dir, no_rom))
	var lv_x := maxi(PARTY_SLOT_NAME_X, PARTY_SLOT_LEVEL_RIGHT_X - lv_w)
	var name_w := maxi(0, lv_x - PARTY_SLOT_NAME_LEVEL_GAP - PARTY_SLOT_NAME_X)
	return {
		"level_text": lv_text, "level_w": lv_w, "level_rect": Rect2(lv_x, 0, lv_w, 10),
		"name_w": name_w, "name_rect": Rect2(PARTY_SLOT_NAME_X, 0, name_w, 10),
	}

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

func _solid_tex(w: int, h: int, fill: Color, border: Color = Color(0, 0, 0, 0), border_px: int = 1) -> ImageTexture:
	var iw := maxi(1, w); var ih := maxi(1, h)
	var img := Image.create(iw, ih, false, Image.FORMAT_RGBA8); img.fill(fill)
	if border.a > 0.0 and border_px > 0:
		for b in range(mini(border_px, mini(iw, ih) / 2)):
			for x in range(iw): img.set_pixel(x, b, border); img.set_pixel(x, ih - 1 - b, border)
			for y in range(ih): img.set_pixel(b, y, border); img.set_pixel(iw - 1 - b, y, border)
	return ImageTexture.create_from_image(img)

func _mk_tex(parent: Node, n: String, r: Rect2, keep: bool = false, clip: bool = false, vis: bool = true) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = n; tr.position = r.position; tr.size = r.size; tr.visible = vis; tr.clip_contents = clip
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE; tr.focus_mode = Control.FOCUS_NONE
	if keep: tr.stretch_mode = TextureRect.STRETCH_KEEP
	else: tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE
	parent.add_child(tr); return tr

func _mk_btn(parent: Node, n: String, r: Rect2) -> Button:
	var b := Button.new()
	b.name = n; b.position = r.position; b.size = r.size; b.focus_mode = Control.FOCUS_NONE; b.flat = true
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; parent.add_child(b); return b

func _mk_frame(parent: Node, n: String, r: Rect2, vis: bool = true) -> NinePatchRect:
	var np := NinePatchRect.new()
	np.name = n; np.position = r.position; np.size = r.size; np.visible = vis
	np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; np.mouse_filter = Control.MOUSE_FILTER_STOP; np.focus_mode = Control.FOCUS_NONE
	np.patch_margin_left = 8; np.patch_margin_top = 8; np.patch_margin_right = 8; np.patch_margin_bottom = 8
	parent.add_child(np); return np

func _sanitize_text(raw: String) -> String:
	return raw.replace("_", " ").replace("|", "/").replace("*", "•")

func _fit_text(raw: String, max_w: int, style: String = "small") -> String:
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

func _set_label_tex(tr: TextureRect, audit_key: String, raw_text: String, max_w: int, fg: Color = INK_DARK, shadow: Color = SHADOW_LIGHT, align: int = HORIZONTAL_ALIGNMENT_LEFT, color_gender: bool = false) -> String:
	var fitted := _fit_text(raw_text, max_w, "small")
	_text_audit[audit_key] = {"text": fitted, "measured_w": EmeraldFontRef.measure_text(fitted, "small", _cache_dir, _no_rom), "max_w": max_w}
	tr.texture = EmeraldFontRef.render_text_texture(fitted, fg, shadow, "small", max_w, 10, align, _cache_dir, _no_rom, color_gender)
	return fitted

func _build_ui_once() -> void:
	if _ui_built or emerald_canvas == null: return
	_ui_built = true; emerald_canvas.focus_mode = Control.FOCUS_NONE
	_bg_tex = _mk_tex(emerald_canvas, "BgTex", Rect2(0, 0, 240, 160))
	_party_header = _mk_tex(emerald_canvas, "PartyHeader", RECT_PARTY_HEADER)
	_party_header_text = _mk_tex(_party_header, "LabelTex", Rect2(3, 3, 70, 10), true, true)
	_box_header_bg = _mk_tex(emerald_canvas, "BoxHeader", RECT_BOX_HEADER)
	_prev_box_btn = _mk_btn(emerald_canvas, "PrevBoxBtn", RECT_PREV_BOX_BTN); _mk_tex(_prev_box_btn, "LabelTex", Rect2(0, 3, 12, 10), true)
	_prev_box_btn.pressed.connect(func(): _switch_box(-1))
	_box_title_text = _mk_tex(emerald_canvas, "BoxTitle", Rect2(RECT_BOX_TITLE.position.x, RECT_BOX_TITLE.position.y + 3, RECT_BOX_TITLE.size.x, 10), true, true)
	_next_box_btn = _mk_btn(emerald_canvas, "NextBoxBtn", RECT_NEXT_BOX_BTN); _mk_tex(_next_box_btn, "LabelTex", Rect2(0, 3, 12, 10), true)
	_next_box_btn.pressed.connect(func(): _switch_box(1))
	_filter_btn = _mk_btn(emerald_canvas, "FilterButton", RECT_FILTER_BTN)
	_mk_tex(_filter_btn, "BgTex", Rect2(Vector2.ZERO, RECT_FILTER_BTN.size)); _mk_tex(_filter_btn, "LabelTex", Rect2(2, 3, 42, 10), true, true)
	_filter_btn.pressed.connect(open_filter_popup)

	_party_panel = _mk_tex(emerald_canvas, "PartyPanel", RECT_PARTY_PANEL); _party_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_party_slot_btns.clear()
	for i in range(PARTY_SLOTS):
		var btn := _mk_btn(_party_panel, "PartySlot%d" % i, Rect2(3, 2 + i * 14, 70, 13))
		_mk_tex(btn, "SlotBg", Rect2(0, 0, 70, 13)); _mk_tex(btn, "IconTex", Rect2(1, 0, 12, 12), true)
		_mk_tex(btn, "NameTex", Rect2(13, 0, 36, 10), true, true); _mk_tex(btn, "LevelTex", Rect2(51, 0, 18, 10), true, true)
		_mk_tex(btn, "HpBar", Rect2(13, 10, 39, 2)); _mk_tex(btn, "ItemPip", Rect2(55, 10, 3, 2), false, false, false)
		_mk_tex(btn, "FaintPip", Rect2(60, 10, 7, 2), false, false, false); _mk_tex(btn, "ShinyPip", Rect2(1, 1, 2, 2), false, false, false)
		btn.pressed.connect(_on_party_slot_clicked.bind(i)); btn.mouse_entered.connect(_on_party_slot_hovered.bind(i))
		_party_slot_btns.append(btn)

	_box_panel = _mk_tex(emerald_canvas, "BoxPanel", RECT_BOX_PANEL); _box_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_box_slot_btns.clear()
	for s in range(BOX_SLOTS):
		var bbtn := _mk_btn(_box_panel, "BoxSlot%d" % s, Rect2(2 + (s % BOX_COLS) * 26, 2 + (s / BOX_COLS) * 17, 24, 16))
		_mk_tex(bbtn, "SlotBg", Rect2(0, 0, 24, 16)); _mk_tex(bbtn, "IconTex", Rect2(4, 1, 16, 14), true)
		_mk_tex(bbtn, "ShinyPip", Rect2(1, 1, 3, 3), false, false, false); _mk_tex(bbtn, "FaintPip", Rect2(1, 12, 3, 3), false, false, false)
		_mk_tex(bbtn, "ItemPip", Rect2(20, 12, 3, 3), false, false, false)
		bbtn.pressed.connect(_on_box_slot_clicked.bind(s)); bbtn.mouse_entered.connect(_on_box_slot_hovered.bind(s))
		_box_slot_btns.append(bbtn)
	_box_lock_badge = _mk_tex(_box_panel, "LockedBadge", Rect2(104, 76, 52, 10), false, false, false)
	_mk_tex(_box_lock_badge, "LabelTex", Rect2(1, 0, 50, 10), true, true)

	_summary_panel = _mk_frame(emerald_canvas, "SummaryPanel", RECT_SUMMARY_PANEL, true)
	_summary_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_summary_panel.gui_input.connect(_on_summary_panel_gui_input)
	_summary_portrait = _mk_tex(_summary_panel, "SummaryPortrait", RECT_SUMMARY_PORTRAIT, true)
	_summary_shiny_pip = _mk_tex(_summary_panel, "SummaryShinyPip", RECT_SUMMARY_SHINY_PIP, false, false, false)
	_summary_page_hint = _mk_tex(_summary_panel, "SummaryPageHint", RECT_SUMMARY_PAGE_HINT, true, true)
	_summary_name = _mk_tex(_summary_panel, "SummaryName", Rect2(45, 5, 108, 10), true, true)
	_summary_type1 = _mk_tex(_summary_panel, "SummaryType1", Rect2(155, 6, 36, 9), false, false, false)
	_summary_type2 = _mk_tex(_summary_panel, "SummaryType2", Rect2(193, 6, 36, 9), false, false, false)
	_summary_hp_bar = _mk_tex(_summary_panel, "SummaryHpBar", Rect2(45, 19, 30, 3))
	_summary_hp_text = _mk_tex(_summary_panel, "SummaryHpText", Rect2(77, 15, 48, 10), true, true)
	_summary_status = _mk_tex(_summary_panel, "SummaryStatus", Rect2(126, 17, 22, 7), false, false, false)
	_summary_stamina = _mk_tex(_summary_panel, "SummaryStamina", Rect2(150, 15, 32, 10), true, true)
	_summary_nature = _mk_tex(_summary_panel, "SummaryNature", Rect2(183, 15, 46, 10), true, true)
	_summary_ability = _mk_tex(_summary_panel, "SummaryAbility", RECT_SUMMARY_ABILITY, true, true)
	_summary_item = _mk_tex(_summary_panel, "SummaryItem", RECT_SUMMARY_ITEM, true, true)
	_summary_memoir = _mk_tex(_summary_panel, "SummaryMemoir", RECT_SUMMARY_MEMOIR, true, true)
	_summary_move_trs.clear()
	for mi in range(RECT_SUMMARY_MOVES.size()):
		_summary_move_trs.append(_mk_tex(_summary_panel, "SummaryMove%d" % mi, RECT_SUMMARY_MOVES[mi], true, true, false))
	_summary_empty = _mk_tex(_summary_panel, "SummaryEmpty", Rect2(10, 18, 216, 14), true, true, false)

	_status_banner = _mk_frame(emerald_canvas, "StatusBanner", RECT_STATUS_BANNER, false); _status_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_banner_text = _mk_tex(_status_banner, "BannerText", Rect2(8, 5, 216, 10), true, true)
	_action_popup = _mk_frame(emerald_canvas, "ActionPopup", Rect2(146, 26, 88, 66), false)
	_action_cursor = _mk_tex(_action_popup, "ActionCursor", Rect2(6, 7, 8, 12))

	_filter_popup = _mk_frame(emerald_canvas, "FilterPopup", RECT_FILTER_POPUP, false)
	_filter_title = _mk_tex(_filter_popup, "FilterTitle", Rect2(8, 6, 156, 10), true, true)
	_filter_cursor = _mk_tex(_filter_popup, "FilterCursor", Rect2(6, 19, 8, 12))
	_filter_name_bg = _mk_tex(_filter_popup, "FilterNameBg", Rect2(14, 18, 150, 13))
	_filter_name_text = _mk_tex(_filter_name_bg, "LabelTex", Rect2(3, 2, 144, 10), true, true)
	_filter_type_bg = _mk_tex(_filter_popup, "FilterTypeBg", Rect2(14, 33, 150, 13))
	_filter_type_text = _mk_tex(_filter_type_bg, "LabelTex", Rect2(3, 2, 144, 10), true, true)
	_filter_count_text = _mk_tex(_filter_popup, "FilterCount", Rect2(10, 47, 152, 10), true, true)
	_filter_action_btns.clear()
	var flabels := ["JUMP", "CLEAR", "DONE"]
	for fi in range(3):
		var fb := _mk_btn(_filter_popup, "FilterAct%d" % fi, Rect2(12 + fi * 50, 58, 46, 11))
		_mk_tex(fb, "BgTex", Rect2(0, 0, 46, 11)); _mk_tex(fb, "LabelTex", Rect2(1, 1, 44, 9), true, true)
		fb.set_meta("label", flabels[fi]); fb.pressed.connect(_on_filter_action_pressed.bind(fi))
		fb.mouse_entered.connect(func(): _filter_row = 2; _filter_btn_idx = fi; _refresh_filter_popup())
		_filter_action_btns.append(fb)

	_confirm_msg_box = _mk_frame(emerald_canvas, "ConfirmMsgBox", RECT_CONFIRM_MSG, false)
	_confirm_msg_text = _mk_tex(_confirm_msg_box, "ConfirmMsgText", Rect2(10, 12, 154, 28), true, true)
	_confirm_choice_box = _mk_frame(emerald_canvas, "ConfirmChoiceBox", RECT_CONFIRM_CHOICE, false)
	_confirm_cursor = _mk_tex(_confirm_choice_box, "ConfirmCursor", Rect2(7, 11, 8, 12))
	_confirm_yes_btn = _mk_btn(_confirm_choice_box, "YesButton", Rect2(16, 10, 36, 13)); _mk_tex(_confirm_yes_btn, "LabelTex", Rect2(0, 2, 36, 10), true)
	_confirm_yes_btn.pressed.connect(func(): _confirm_idx = 0; _activate_release_confirm())
	_confirm_yes_btn.mouse_entered.connect(func(): _confirm_idx = 0; _refresh_confirm_popup())
	_confirm_no_btn = _mk_btn(_confirm_choice_box, "NoButton", Rect2(16, 26, 36, 13)); _mk_tex(_confirm_no_btn, "LabelTex", Rect2(0, 2, 36, 10), true)
	_confirm_no_btn.pressed.connect(func(): _confirm_idx = 1; _activate_release_confirm())
	_confirm_no_btn.mouse_entered.connect(func(): _confirm_idx = 1; _refresh_confirm_popup())

func _apply_chrome() -> void:
	if not _ui_built: return
	var pbg := _hud("party_bg.png")
	_bg_tex.texture = pbg if (pbg != null and _at_home) else _solid_tex(240, 160, FILL_BG_HOME if _at_home else FILL_BG_REMOTE)
	var wf := _hud("window_frame.png")
	var frame_tex := wf if wf != null else _solid_tex(24, 24, Color8(248, 248, 244, 255), INK_DARK, 2)
	for np in [_summary_panel, _status_banner, _action_popup, _filter_popup, _confirm_msg_box, _confirm_choice_box]:
		np.texture = frame_tex
	var cur := _hud("cursor_arrow.png")
	var cur_tex := cur if cur != null else EmeraldFontRef.render_text_texture("▶", INK_DARK, SHADOW_LIGHT, "small", 8, 12, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	_action_cursor.texture = cur_tex; _filter_cursor.texture = cur_tex; _confirm_cursor.texture = cur_tex
	(_prev_box_btn.get_node("LabelTex") as TextureRect).texture = EmeraldFontRef.render_text_texture("<", INK_WHITE, SHADOW_DARK, "small", 12, 10, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	(_next_box_btn.get_node("LabelTex") as TextureRect).texture = EmeraldFontRef.render_text_texture(">", INK_WHITE, SHADOW_DARK, "small", 12, 10, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	_set_label_tex(_confirm_yes_btn.get_node("LabelTex") as TextureRect, "confirm_yes", "YES", 36, INK_DARK, SHADOW_LIGHT)
	_set_label_tex(_confirm_no_btn.get_node("LabelTex") as TextureRect, "confirm_no", "NO", 36, INK_DARK, SHADOW_LIGHT)
	var gold_pip := _solid_tex(3, 3, Color8(255, 224, 64, 255), Color8(120, 76, 16, 255))
	var shiny_pip := _solid_tex(3, 3, Color8(255, 248, 148, 255), Color8(216, 124, 24, 255))
	var faint_pip := _solid_tex(3, 3, Color8(224, 64, 48, 255), Color8(96, 24, 16, 255))
	var party_faint := _solid_tex(7, 3, Color8(224, 64, 48, 255), Color8(96, 24, 16, 255))
	for btn in _party_slot_btns:
		(btn.get_node("ItemPip") as TextureRect).texture = gold_pip
		(btn.get_node("FaintPip") as TextureRect).texture = party_faint
		(btn.get_node("ShinyPip") as TextureRect).texture = shiny_pip
	for bbtn in _box_slot_btns:
		(bbtn.get_node("ItemPip") as TextureRect).texture = gold_pip
		(bbtn.get_node("FaintPip") as TextureRect).texture = faint_pip
		(bbtn.get_node("ShinyPip") as TextureRect).texture = shiny_pip
	_summary_shiny_pip.texture = shiny_pip
	_box_lock_badge.texture = _solid_tex(52, 10, Color8(68, 44, 38, 224), Color8(224, 168, 92, 255))
	_set_label_tex(_box_lock_badge.get_node("LabelTex") as TextureRect, "lock_badge", "HOME ONLY", 50, INK_REMOTE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)

func open_for_db(db: Object, at_home: bool = true, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false, pc_sealed: bool = false) -> void:
	_db = db; _at_home = at_home; _pc_sealed = pc_sealed; _no_rom = no_rom
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_mode = MODE_BROWSE; _zone = "party"; _party_idx = 0; _box_idx = 0; _box_slot = 0
	_held.clear(); _release_target.clear(); _confirm_idx = 1; _confirm_prompt = ""
	_filter_name = ""; _filter_type = "all"; _last_message = ""; _banner_visible = false; _summary_page = 0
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

func _load_mini_icon(tr: TextureRect, mon: Object, box_w: int, box_h: int, prefer_front: bool = false) -> void:
	if mon == null:
		tr.texture = null; tr.visible = false; tr.set_meta("icon_source", "none"); return
	var dex := int(mon.get("dex")); var shiny := bool(mon.get("is_shiny"))
	var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
	var key := "%s|%d|%d|%d|%s|%dx%d|%d" % [_cache_dir, int(_no_rom), dex, int(shiny), form, box_w, box_h, int(prefer_front)]
	if _mini_icon_cache.has(key):
		var rec: Dictionary = _mini_icon_cache[key]
		tr.texture = rec["tex"] as Texture2D; tr.set_meta("icon_source", str(rec["src"])); tr.visible = tr.texture != null; return
	var raw_tex: Texture2D = null; var src := "none"
	if not prefer_front and dex >= 1 and dex <= 649:
		raw_tex = AssetDBRef.pokemon_box_icon(dex, _cache_dir, _no_rom)
		if raw_tex != null: src = "bw_box_icon"
	if raw_tex == null:
		raw_tex = AssetDBRef.sprite_front(dex, shiny, form, _cache_dir, _no_rom)
		if raw_tex != null:
			src = "silhouette_standin" if (bool(raw_tex.get_meta("is_placeholder", false)) or (_no_rom and dex <= 649)) else ("fan_sprite" if dex >= 650 else "sprite_front")
	var out_tex: Texture2D = raw_tex
	if raw_tex != null:
		var simg := raw_tex.get_image()
		if simg != null and not simg.is_empty():
			var used := simg.get_used_rect()
			if used.size.x > 0 and used.size.y > 0:
				var crop := simg.get_region(used)
				var sf := minf(float(box_w) / float(used.size.x), float(box_h) / float(used.size.y))
				var tw := maxi(1, mini(box_w, int(round(float(used.size.x) * sf))))
				var th := maxi(1, mini(box_h, int(round(float(used.size.y) * sf))))
				crop.resize(tw, th, Image.INTERPOLATE_NEAREST)
				var pad := Image.create(box_w, box_h, false, Image.FORMAT_RGBA8); pad.fill(Color(0, 0, 0, 0))
				pad.blit_rect(crop, Rect2i(0, 0, tw, th), Vector2i((box_w - tw) / 2, (box_h - th) / 2))
				out_tex = ImageTexture.create_from_image(pad)
	if _mini_icon_order.size() >= MINI_ICON_CACHE_MAX:
		_mini_icon_cache.erase(_mini_icon_order[0]); _mini_icon_order.remove_at(0)
	_mini_icon_cache[key] = {"tex": out_tex, "src": src}; _mini_icon_order.append(key)
	tr.texture = out_tex; tr.set_meta("icon_source", src); tr.visible = out_tex != null

func _make_hp_bar_tex(hp: int, max_hp: int, w: int, h: int) -> ImageTexture:
	var m := compute_hp_bar_metrics(hp, max_hp, w); var px := int(m["pixels"]); var tier := str(m["tier"])
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(Color8(48, 56, 62, 255))
	if px > 0:
		var c_top := Color8(90, 213, 131, 255) if tier == "green" else (Color8(205, 172, 8, 255) if tier == "yellow" else Color8(197, 57, 0, 255))
		var c_bot := Color8(115, 255, 172, 255) if tier == "green" else (Color8(255, 230, 57, 255) if tier == "yellow" else Color8(255, 115, 49, 255))
		for x in range(mini(w, px)):
			img.set_pixel(x, 0, c_top)
			for y in range(1, h): img.set_pixel(x, y, c_bot)
	return ImageTexture.create_from_image(img)

func _make_type_pill_tex(type_id: String, use_abbr: bool, pill_w: int) -> ImageTexture:
	var tid := type_id.strip_edges().to_lower()
	var col: Color = TYPE_COLORS.get(tid, Color8(120, 120, 120, 255)) as Color
	var dark := Color(col.r * 0.55, col.g * 0.55, col.b * 0.55, 1.0)
	var img := Image.create(pill_w, 9, false, Image.FORMAT_RGBA8); img.fill(col)
	for x in range(pill_w): img.set_pixel(x, 0, dark); img.set_pixel(x, 8, dark)
	for y in range(9): img.set_pixel(0, y, dark); img.set_pixel(pill_w - 1, y, dark)
	var label := str(TYPE_ABBR.get(tid, tid.left(4).to_upper())) if use_abbr else tid.to_upper()
	var txt := EmeraldFontRef.render_text_image(_fit_text(label, pill_w - 2, "small"), INK_WHITE, dark, "small", pill_w - 2, 8, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	img.blend_rect(txt, Rect2i(0, 0, mini(pill_w - 2, txt.get_width()), mini(8, txt.get_height())), Vector2i(1, 0))
	return ImageTexture.create_from_image(img)

func _show_message(msg: String) -> void:
	_last_message = _sanitize_text(msg); _banner_visible = not _last_message.is_empty(); _refresh_banner()

func _clear_message() -> void:
	_banner_visible = false; _refresh_banner()

func get_summary_page() -> int:
	return _summary_page + 1

func set_summary_page(page_num: int) -> void:
	_summary_page = 1 if page_num >= 2 else 0
	if _ui_built:
		_refresh_summary(); _refresh_banner()

func toggle_summary_page() -> void:
	_summary_page = 1 - _summary_page
	_banner_visible = false
	_emit_sfx("menu_move")
	if _ui_built:
		_refresh_summary(); _refresh_banner()

func _on_summary_panel_gui_input(event: InputEvent) -> void:
	if not visible or _screenshot_mode or not (_mode in [MODE_BROWSE, MODE_HOLDING]): return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			toggle_summary_page()
			if get_viewport() != null: get_viewport().set_input_as_handled()

func _sync_summary_page_visibility() -> void:
	if not _ui_built: return
	var has_mon := _get_focused_mon() != null
	var show_b := _banner_visible and _mode in [MODE_BROWSE, MODE_HOLDING]
	var show_rows := has_mon and not show_b
	var on_p1 := (_summary_page == 0)
	_summary_ability.visible = show_rows and on_p1
	_summary_item.visible = show_rows and on_p1
	_summary_memoir.visible = show_rows and on_p1
	for mv_tr in _summary_move_trs:
		mv_tr.visible = show_rows and not on_p1
	_summary_page_hint.visible = show_rows

func _refresh_banner() -> void:
	if not _ui_built: return
	var show_b := _banner_visible and _mode in [MODE_BROWSE, MODE_HOLDING]
	_status_banner.visible = show_b
	_sync_summary_page_visibility()
	if show_b:
		var is_err := _last_message.contains("cannot") or _last_message.contains("sealed") or _last_message.contains("full") or _last_message.contains("must keep") or _last_message.contains("No Pokémon")
		_set_label_tex(_status_banner_text, "status_banner", _last_message, 216, INK_WARN if is_err else INK_DARK, SHADOW_LIGHT)

func _refresh_all() -> void:
	if not _ui_built: return
	_refresh_headers(); _refresh_party(); _refresh_box_grid(); _refresh_summary()
	_refresh_banner(); _refresh_action_popup(); _refresh_filter_popup(); _refresh_confirm_popup()

func _refresh_headers() -> void:
	var h_fill := FILL_HEADER_HOME if _at_home else FILL_HEADER_REMOTE
	_party_header.texture = _solid_tex(76, 15, h_fill, BORDER_PANEL)
	_set_label_tex(_party_header_text, "party_header", ("PARTY %d/6" if _at_home else "REMOTE %d/6") % _party_mons.size(), 70, INK_WHITE if _at_home else INK_REMOTE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_box_header_bg.texture = _solid_tex(110, 15, h_fill, BORDER_CURSOR if (_zone == "header" and _mode in [MODE_BROWSE, MODE_HOLDING]) else BORDER_PANEL)
	var b_title := ("BOX %d SEALED" % (_box_idx + 1)) if _pc_sealed else ("BOX %d/%d (%d)" % [_box_idx + 1, BOX_COUNT, _box_counts[_box_idx]])
	_set_label_tex(_box_title_text, "box_title", b_title, 86, INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	var f_active := is_filter_active()
	var f_bdr := BORDER_CURSOR if (_zone == "filter_btn" and _mode == MODE_BROWSE) else (BORDER_MATCH if f_active else BORDER_PANEL)
	(_filter_btn.get_node("BgTex") as TextureRect).texture = _solid_tex(46, 15, FILL_FILTER_ACTIVE if f_active else FILL_FILTER_IDLE, f_bdr)
	_set_label_tex(_filter_btn.get_node("LabelTex") as TextureRect, "filter_btn", ("F:%d" % _filter_matches.size()) if f_active else "FILTER", 42, INK_WHITE, SHADOW_DARK, HORIZONTAL_ALIGNMENT_CENTER)

func _refresh_party() -> void:
	_party_panel.texture = _solid_tex(76, 88, FILL_PARTY_BG if _at_home else Color8(88, 94, 112, 255), BORDER_PANEL)
	var f_active := is_filter_active()
	for i in range(PARTY_SLOTS):
		var btn := _party_slot_btns[i]; var mon := _get_party_mon(i)
		var sel := (_zone == "party" and _party_idx == i and _mode in [MODE_BROWSE, MODE_HOLDING, MODE_ACTION])
		var is_held := (_mode == MODE_HOLDING and str(_held.get("zone", "")) == "party" and int(_held.get("slot", -1)) == i)
		var icon_tr := btn.get_node("IconTex") as TextureRect; var name_tr := btn.get_node("NameTex") as TextureRect
		var lv_tr := btn.get_node("LevelTex") as TextureRect; var hp_tr := btn.get_node("HpBar") as TextureRect
		if mon == null:
			(btn.get_node("SlotBg") as TextureRect).texture = _solid_tex(70, 13, FILL_SLOT_EMPTY, BORDER_CURSOR if sel else BORDER_IDLE)
			for nm in ["IconTex", "NameTex", "LevelTex", "HpBar", "ItemPip", "FaintPip", "ShinyPip"]: (btn.get_node(nm) as Control).visible = false
			btn.modulate = Color(1, 1, 1, 1); continue
		var matched := (not f_active) or _match_uid_set.has(str(mon.get("uid")))
		var hp := maxi(0, int(mon.get("current_hp"))); var mhp := compute_mon_max_hp(mon, _cache_dir); var fnt := hp <= 0
		var fill := FILL_SLOT_HELD if is_held else ((FILL_SLOT_FAINT_SEL if sel else FILL_SLOT_FAINT) if fnt else (FILL_SLOT_SELECTED if sel else FILL_SLOT_NORMAL))
		var bdr := BORDER_HOLD if is_held else (BORDER_CURSOR if sel else (BORDER_MATCH if (f_active and matched) else BORDER_IDLE))
		(btn.get_node("SlotBg") as TextureRect).texture = _solid_tex(70, 13, fill, bdr)
		_load_mini_icon(icon_tr, mon, 12, 12, false)
		var sh := SHADOW_FAINT if fnt else SHADOW_PARTY
		var slot_lay := compute_party_slot_text_rects(int(mon.get("level")), _cache_dir, _no_rom)
		var name_rect: Rect2 = slot_lay["name_rect"]; var lv_rect: Rect2 = slot_lay["level_rect"]
		# Assign new textures before resizing so STRETCH_KEEP/EXPAND_KEEP_SIZE never clamps size to a wider prior texture.
		_set_label_tex(name_tr, "party_name_%d" % i, _resolve_mon_name(mon), int(slot_lay["name_w"]), INK_WHITE, sh)
		_set_label_tex(lv_tr, "party_lv_%d" % i, str(slot_lay["level_text"]), int(slot_lay["level_w"]), INK_WHITE, sh, HORIZONTAL_ALIGNMENT_RIGHT)
		name_tr.position = name_rect.position; name_tr.size = name_rect.size
		lv_tr.position = lv_rect.position; lv_tr.size = lv_rect.size
		hp_tr.texture = _make_hp_bar_tex(hp, mhp, 39, 2)
		name_tr.visible = true; lv_tr.visible = true; hp_tr.visible = true
		(btn.get_node("ItemPip") as Control).visible = int(mon.get("held_item_id")) > 0
		(btn.get_node("FaintPip") as Control).visible = fnt
		(btn.get_node("ShinyPip") as Control).visible = bool(mon.get("is_shiny"))
		btn.modulate = Color(1, 1, 1, 1) if matched else Color(0.62, 0.62, 0.68, 0.55)

func _refresh_box_grid() -> void:
	var unlocked := PcBoxServiceRef.can_withdraw_or_swap(_at_home, -1.0, _pc_sealed)
	var wp: Color = BOX_WALLPAPERS[_box_idx % BOX_WALLPAPERS.size()] if unlocked else FILL_BOX_LOCKED
	_box_panel.texture = _solid_tex(158, 88, wp, BORDER_PANEL); _box_lock_badge.visible = not unlocked
	var cell_idle := Color(wp.r * 0.86, wp.g * 0.86, wp.b * 0.86, 1.0)
	var cell_occ := Color(minf(1.0, wp.r * 1.06), minf(1.0, wp.g * 1.06), minf(1.0, wp.b * 1.06), 1.0)
	var f_active := is_filter_active()
	for s in range(BOX_SLOTS):
		var bbtn := _box_slot_btns[s]; var mon := _get_box_mon(_box_idx, s)
		var sel := (_zone == "box" and _box_slot == s and _mode in [MODE_BROWSE, MODE_HOLDING, MODE_ACTION])
		var is_held := (_mode == MODE_HOLDING and str(_held.get("zone", "")) == "box" and int(_held.get("box", -1)) == _box_idx and int(_held.get("slot", -1)) == s)
		if mon == null:
			(bbtn.get_node("SlotBg") as TextureRect).texture = _solid_tex(24, 16, cell_idle, BORDER_CURSOR if sel else Color(0, 0, 0, 0.16))
			for nm in ["IconTex", "ShinyPip", "FaintPip", "ItemPip"]: (bbtn.get_node(nm) as Control).visible = false
			bbtn.modulate = Color(1, 1, 1, 1); continue
		var matched := (not f_active) or _match_uid_set.has(str(mon.get("uid")))
		var bdr := BORDER_HOLD if is_held else (BORDER_CURSOR if sel else (BORDER_MATCH if (f_active and matched) else Color(0.28, 0.32, 0.36, 0.45)))
		(bbtn.get_node("SlotBg") as TextureRect).texture = _solid_tex(24, 16, FILL_SLOT_HELD if is_held else cell_occ, bdr)
		_load_mini_icon(bbtn.get_node("IconTex") as TextureRect, mon, 16, 14, false)
		(bbtn.get_node("ShinyPip") as Control).visible = bool(mon.get("is_shiny"))
		(bbtn.get_node("FaintPip") as Control).visible = int(mon.get("current_hp")) <= 0
		(bbtn.get_node("ItemPip") as Control).visible = int(mon.get("held_item_id")) > 0
		bbtn.modulate = Color(1, 1, 1, 1) if matched else Color(0.55, 0.55, 0.62, 0.42)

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
	var mon := _get_focused_mon()
	var detail_nodes: Array[Control] = [_summary_portrait, _summary_name, _summary_hp_bar, _summary_hp_text, _summary_stamina, _summary_nature]
	if mon == null:
		for dn in detail_nodes: dn.visible = false
		_sync_summary_page_visibility()
		_summary_shiny_pip.visible = false; _summary_type1.visible = false; _summary_type2.visible = false; _summary_status.visible = false
		_summary_empty.visible = true
		var hint := ("Pick a slot to place %s. (X: cancel)" % str(_held.get("name", "Pokémon"))) if _mode == MODE_HOLDING else ("REMOTE PC: Deposit party members (X: close)" if not _at_home else ("Empty slot • Stored: %d/540 • Q/E:Box • F:Filter" % _total_boxed))
		_set_label_tex(_summary_empty, "summary_empty", hint, 216, INK_MUTED, SHADOW_LIGHT, HORIZONTAL_ALIGNMENT_CENTER); return
	_summary_empty.visible = false
	for dn in detail_nodes: dn.visible = true
	_load_mini_icon(_summary_portrait, mon, int(RECT_SUMMARY_PORTRAIT.size.x), int(RECT_SUMMARY_PORTRAIT.size.y), true); _summary_shiny_pip.visible = bool(mon.get("is_shiny"))
	var dex := int(mon.get("dex")); var g := int(mon.get("gender"))
	var g_sym := "♂" if g == 1 else ("♀" if g == 2 else "")
	_set_label_tex(_summary_name, "summary_name", "%s%s %s%d" % [_resolve_mon_name(mon), g_sym, EmeraldFontRef.LV_TOKEN, int(mon.get("level"))], 108, INK_DARK, SHADOW_LIGHT, HORIZONTAL_ALIGNMENT_LEFT, true)
	var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
	var types_v: Variant = AssetDBRef.species(dex, form, _cache_dir).get("types", [])
	var tlist: Array[String] = []
	if types_v is Array:
		for tv in (types_v as Array):
			var ts := str(tv).strip_edges().to_lower()
			if not ts.is_empty(): tlist.append(ts)
	if tlist.size() >= 2:
		var use_abbr := (EmeraldFontRef.measure_text(tlist[0].to_upper(), "small", _cache_dir, _no_rom) + 4 > 36) or (EmeraldFontRef.measure_text(tlist[1].to_upper(), "small", _cache_dir, _no_rom) + 4 > 36)
		_summary_type1.position = Vector2(155, 6); _summary_type1.size = Vector2(36, 9); _summary_type1.texture = _make_type_pill_tex(tlist[0], use_abbr, 36); _summary_type1.visible = true
		_summary_type2.position = Vector2(193, 6); _summary_type2.size = Vector2(36, 9); _summary_type2.texture = _make_type_pill_tex(tlist[1], use_abbr, 36); _summary_type2.visible = true
	elif tlist.size() == 1:
		var ua1 := EmeraldFontRef.measure_text(tlist[0].to_upper(), "small", _cache_dir, _no_rom) + 4 > 44
		_summary_type1.position = Vector2(185, 6); _summary_type1.size = Vector2(44, 9); _summary_type1.texture = _make_type_pill_tex(tlist[0], ua1, 44); _summary_type1.visible = true
		_summary_type2.visible = false
	else:
		_summary_type1.visible = false; _summary_type2.visible = false
	var hp := maxi(0, int(mon.get("current_hp"))); var mhp := compute_mon_max_hp(mon, _cache_dir)
	_summary_hp_bar.texture = _make_hp_bar_tex(hp, mhp, 30, 3)
	_set_label_tex(_summary_hp_text, "summary_hp", "HP %d/%d" % [hp, mhp], 48, INK_WARN if hp <= 0 else INK_DARK, SHADOW_LIGHT)
	var st_lbl := str(STATUS_LABELS.get(7 if hp <= 0 else int(mon.get("status")), ""))
	if st_lbl.is_empty():
		_summary_status.visible = false
	else:
		var st_tex := _hud("status_%s.png" % st_lbl.to_lower()) if st_lbl != "FNT" else null
		if st_tex == null:
			var simg := Image.create(22, 7, false, Image.FORMAT_RGBA8); simg.fill(STATUS_COLORS.get(st_lbl, Color8(136, 136, 136, 255)) as Color)
			var stxt := EmeraldFontRef.render_text_image(st_lbl, INK_WHITE, Color(0, 0, 0, 0), "small", 22, 7, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
			simg.blend_rect(stxt, Rect2i(0, 0, mini(22, stxt.get_width()), mini(7, stxt.get_height())), Vector2i(0, 0))
			st_tex = ImageTexture.create_from_image(simg)
		_summary_status.texture = st_tex; _summary_status.visible = true
	_set_label_tex(_summary_stamina, "summary_stamina", "ST:%d" % int(mon.get("stamina")), 32, INK_DARK, SHADOW_LIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
	_set_label_tex(_summary_nature, "summary_nature", format_nature_label(int(mon.get("original_nature")), int(mon.get("mint_nature")), _cache_dir), 46, INK_DARK, SHADOW_LIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
	var ab_id := int(mon.get("ability_id")); var it_id := int(mon.get("held_item_id"))
	_set_label_tex(_summary_ability, "summary_ability", "Ab:%s" % (TextTokensRef.resolve("{ability:%d}" % ab_id, _cache_dir) if ab_id > 0 else "None"), int(RECT_SUMMARY_ABILITY.size.x), INK_DARK, SHADOW_LIGHT)
	_set_label_tex(_summary_item, "summary_item", "It:%s" % (TextTokensRef.resolve("{item:%d}" % it_id, _cache_dir) if it_id > 0 else "None"), int(RECT_SUMMARY_ITEM.size.x), INK_DARK, SHADOW_LIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
	_set_label_tex(_summary_memoir, "summary_memoir", _format_memoir(mon), int(RECT_SUMMARY_MEMOIR.size.x), INK_MUTED, SHADOW_LIGHT, HORIZONTAL_ALIGNMENT_LEFT)
	var mv_ids: Array[int] = [0, 0, 0, 0]; var moves_v: Variant = mon.get("moves")
	if moves_v is Array:
		var slot_i := 0
		for mv in (moves_v as Array):
			if slot_i >= 4: break
			if mv is Dictionary and int((mv as Dictionary).get("move_id", 0)) > 0:
				mv_ids[slot_i] = int((mv as Dictionary)["move_id"]); slot_i += 1
	for mi in range(_summary_move_trs.size()):
		var mlbl := TextTokensRef.resolve("{move:%d}" % mv_ids[mi], _cache_dir) if mv_ids[mi] > 0 else "-"
		# Same ink as original single-line SummaryMoves (INK_DARK/SHADOW_LIGHT on cream window_frame.png).
		_set_label_tex(_summary_move_trs[mi], "summary_move_%d" % mi, mlbl, int(RECT_SUMMARY_MOVES[mi].size.x), INK_DARK, SHADOW_LIGHT)
	_set_label_tex(_summary_page_hint, "summary_page_hint", "M:MOVES" if _summary_page == 0 else "M:INFO", int(RECT_SUMMARY_PAGE_HINT.size.x), INK_MUTED, SHADOW_LIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_sync_summary_page_visibility()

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

func _refresh_action_popup() -> void:
	var show_p := (_mode == MODE_ACTION and not _action_items.is_empty())
	_action_popup.visible = show_p
	if not show_p: return
	for b in _action_btns:
		if is_instance_valid(b):
			if b.get_parent() == _action_popup: _action_popup.remove_child(b)
			b.queue_free()
	_action_btns.clear()
	_action_popup.position = Vector2(78.0 if _zone == "party" else 146.0, 26.0)
	_action_popup.size = Vector2(88.0, float(12 + _action_items.size() * 11))
	for i in range(_action_items.size()):
		var item: Dictionary = _action_items[i]
		var b := _mk_btn(_action_popup, "ActBtn_%s" % str(item["id"]), Rect2(15, 6 + i * 11, 66, 11))
		_set_label_tex(_mk_tex(b, "LabelTex", Rect2(0, 1, 66, 10), true, true), "action_%d" % i, str(item["label"]), 66, INK_DARK if bool(item["enabled"]) else INK_MUTED, SHADOW_LIGHT)
		b.pressed.connect(func(): _action_idx = i; _execute_selected_action())
		b.mouse_entered.connect(func(): _action_idx = i; _action_cursor.position = Vector2(6.0, float(6 + i * 11)))
		_action_btns.append(b)
	_action_idx = clampi(_action_idx, 0, _action_items.size() - 1)
	_action_cursor.position = Vector2(6.0, float(6 + _action_idx * 11))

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
	for wl in EmeraldFontRef.wrap_lines(clean_p, 154, "small", _cache_dir, _no_rom):
		max_lw = maxi(max_lw, EmeraldFontRef.measure_text(wl, "small", _cache_dir, _no_rom))
	_confirm_msg_text.texture = EmeraldFontRef.render_text_texture(clean_p, INK_DARK, SHADOW_LIGHT, "small", 154, 12, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	_text_audit["confirm_prompt"] = {"text": clean_p, "measured_w": max_lw, "max_w": 154}
	_confirm_cursor.position = Vector2(7.0, 11.0 if _confirm_idx == 0 else 27.0)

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
	if _mode in [MODE_RELEASE_1, MODE_RELEASE_2]: return
	_mode = MODE_FILTER; _filter_row = 0; _filter_btn_idx = 0; _clear_message(); _emit_sfx("menu_select"); _refresh_all()

func close_filter_popup() -> void:
	if _mode != MODE_FILTER: return
	_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _refresh_all()

func _refresh_filter_popup() -> void:
	_filter_popup.visible = (_mode == MODE_FILTER)
	if not _filter_popup.visible: return
	_set_label_tex(_filter_title, "filter_title", "SEARCH ALL 18 BOXES", 156, INK_DARK, SHADOW_LIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_filter_name_bg.texture = _solid_tex(150, 13, Color8(255, 255, 232, 255) if _filter_row == 0 else Color8(236, 236, 228, 255), BORDER_CURSOR if _filter_row == 0 else BORDER_IDLE)
	_set_label_tex(_filter_name_text, "filter_name", "NAME: %s%s" % [_filter_name, "■" if _filter_row == 0 else ""], 144, INK_DARK, SHADOW_LIGHT)
	var is_all := (_filter_type == "all")
	_filter_type_bg.texture = _solid_tex(150, 13, Color8(236, 236, 228, 255) if is_all else (TYPE_COLORS.get(_filter_type, Color8(226, 232, 240, 255)) as Color), BORDER_CURSOR if _filter_row == 1 else BORDER_IDLE)
	_set_label_tex(_filter_type_text, "filter_type", "TYPE: < %s >" % ("ALL" if is_all else _filter_type.to_upper()), 144, INK_DARK if is_all else INK_WHITE, SHADOW_LIGHT if is_all else SHADOW_DARK)
	var c_txt := "Enter name or pick type."
	if is_filter_active():
		var boxes_hit: Array[String] = []; var seen_b := {}
		for m in _filter_matches:
			var bk := "P" if str(m["zone"]) == "party" else ("B%d" % (int(m["box_index"]) + 1))
			if not seen_b.has(bk): seen_b[bk] = true; boxes_hit.append(bk)
		c_txt = ("Matches: %d (%s)" % [_filter_matches.size(), ",".join(boxes_hit)]) if not _filter_matches.is_empty() else "Matches: 0"
	_set_label_tex(_filter_count_text, "filter_count", c_txt, 152, INK_DARK, SHADOW_LIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	for fi in range(_filter_action_btns.size()):
		var fb := _filter_action_btns[fi]; var sel := (_filter_row == 2 and _filter_btn_idx == fi)
		(fb.get_node("BgTex") as TextureRect).texture = _solid_tex(46, 11, Color8(255, 240, 196, 255) if sel else Color8(226, 226, 220, 255), BORDER_CURSOR if sel else BORDER_IDLE)
		_set_label_tex(fb.get_node("LabelTex") as TextureRect, "filter_act_%d" % fi, str(fb.get_meta("label")), 44, INK_DARK, SHADOW_LIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_filter_cursor.visible = (_filter_row < 2); _filter_cursor.position = Vector2(6.0, 19.0 if _filter_row == 0 else 34.0)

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

func _switch_box(delta: int) -> void:
	_box_idx = posmod(_box_idx + delta, BOX_COUNT); _clear_message(); _emit_sfx("menu_move"); _refresh_all()

func _on_party_slot_hovered(idx: int) -> void:
	if _mode in [MODE_BROWSE, MODE_HOLDING]: _zone = "party"; _party_idx = idx; _refresh_all()

func _on_party_slot_clicked(idx: int) -> void:
	_zone = "party"; _party_idx = idx
	if _mode == MODE_BROWSE: _open_action_menu()
	elif _mode == MODE_HOLDING: _commit_drop()

func _on_box_slot_hovered(slot: int) -> void:
	if _mode in [MODE_BROWSE, MODE_HOLDING] and not (_mode == MODE_HOLDING and bool(_held.get("reorder_only", false))):
		_zone = "box"; _box_slot = slot; _refresh_all()

func _on_box_slot_clicked(slot: int) -> void:
	_zone = "box"; _box_slot = slot
	if _mode == MODE_BROWSE: _open_action_menu()
	elif _mode == MODE_HOLDING: _commit_drop()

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
			if n > 0: _action_idx = posmod(_action_idx - 1, n); _emit_sfx("menu_move"); _refresh_action_popup()
		KEY_DOWN, KEY_S:
			if n > 0: _action_idx = posmod(_action_idx + 1, n); _emit_sfx("menu_move"); _refresh_action_popup()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: _execute_selected_action()
		KEY_ESCAPE, KEY_X: _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _refresh_all()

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
		KEY_M:
			if not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed: toggle_summary_page()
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
		"summary_page": _summary_page + 1,
	}

func get_rendered_text_audit() -> Dictionary:
	return _text_audit.duplicate(true)

func get_layout_rects() -> Dictionary:
	var p_rects: Array[Rect2] = []; var b_rects: Array[Rect2] = []; var m_rects: Array[Rect2] = []
	for b in _party_slot_btns: p_rects.append(b.get_rect())
	for bb in _box_slot_btns: b_rects.append(bb.get_rect())
	for mt in _summary_move_trs: m_rects.append(mt.get_rect())
	return {
		"root": Rect2(position, size), "emerald_canvas": Rect2(emerald_canvas.position, emerald_canvas.size),
		"emerald_scale": emerald_canvas.scale, "party_header": _party_header.get_rect(),
		"box_header": _box_header_bg.get_rect(), "filter_btn": _filter_btn.get_rect(),
		"party_panel": _party_panel.get_rect(), "box_panel": _box_panel.get_rect(),
		"summary_panel": _summary_panel.get_rect(), "summary_portrait": _summary_portrait.get_rect(),
		"summary_page_hint": _summary_page_hint.get_rect(), "summary_ability": _summary_ability.get_rect(),
		"summary_item": _summary_item.get_rect(), "summary_memoir": _summary_memoir.get_rect(),
		"summary_moves": m_rects, "status_banner": _status_banner.get_rect(),
		"filter_popup": _filter_popup.get_rect(), "confirm_msg_box": _confirm_msg_box.get_rect(),
		"confirm_choice_box": _confirm_choice_box.get_rect(), "party_slots": p_rects, "box_slots": b_rects,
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
