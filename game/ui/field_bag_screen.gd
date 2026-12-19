class_name FieldBagScreen
extends Control

## game/ui/field_bag_screen.gd — The Field Bag (Item 190 / M252, Decision 143).
## Look A: 960x640 Emerald arrangement in PC Box dark panels, 1:1 Emerald bitmap font.
## Six pockets in FieldBagService.UI_POCKET_ORDER; owns keyboard (F137); cached styles + sync free.

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BattleAudioRef := preload("res://ui/battle_audio.gd")
const ItemIconsRef := preload("res://ui/item_icons.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")
const CatchRef := preload("res://battle/catch.gd")
const RepelServiceRef := preload("res://encounters/repel_service.gd")
const MintsRef := preload("res://creatures/mints.gd")
const StatsRef := preload("res://creatures/stats.gd")

signal closed()
signal pocket_changed(pocket_index: int, ui_pocket: String)
signal anim_cue(cue_name: String, payload: Dictionary)

const MODE_BROWSE := "browse"; const MODE_MENU := "menu"
const MODE_TOSS_CONFIRM := "toss_confirm"; const MODE_PARTY := "party"; const MODE_MOVE := "move"; const MODE_MESSAGE := "message"

const RECT_POCKET_HDR := Rect2(8, 8, 308, 28); const RECT_POUCH := Rect2(98, 52, 128, 128)
const DOTS_Y := 192; const DOT_SIZE := 10; const DOT_PITCH := 20; const DOTS_X0 := 107
const RECT_DETAIL := Rect2(8, 216, 308, 380); const RECT_LIST := Rect2(324, 8, 628, 588)
const RECT_HINT := Rect2(8, 604, 944, 28)
const RECT_MSG_BOX := Rect2(332, 488, 612, 100); const RECT_YESNO_BOX := Rect2(836, 408, 108, 72)

const ROW_X := 336; const ROW_Y0 := 20; const ROW_W := 604; const ROW_H := 32; const ROW_PITCH := 36
const VISIBLE_ROWS := 15
const PARTY_ROW_H := 74; const PARTY_ROW_PITCH := 78; const PARTY_Y0 := 52
const DETAIL_PAD_X := 12; const DETAIL_WRAP_W := 284

const HINT_TEXT := "Left / Right  pocket        Up / Down  choose        Enter  use, give or toss        X  close"
const HINT_KEY_ITEMS := "Left / Right  pocket        Up / Down  choose        Enter  use        X  close"
const HINT_PARTY_USE := "Up / Down  choose        Enter  use        X  back"
const HINT_PARTY_GIVE := "Up / Down  choose        Enter  give        X  back"
const MENU_ACTIONS: Array[String] = ["USE", "GIVE", "TOSS"]

const ORIGINAL_KEY_ITEMS: Array[Dictionary] = [
	{"flag": "field_kit", "name": "Field Kit", "desc": "Shears for brush and a hammer for cracked rock. It clears small things out of the way."},
	{"flag": "lift_gloves", "name": "Lift Gloves", "desc": "Heavy work gloves. Walk into a boulder to push it one step."},
]

# PC Box dark-panel palette (design_art_direction.md §3a)
const FILL_BG := Color8(24, 28, 40, 255); const FILL_BG_STRIPE := Color8(28, 32, 46, 255)
const FILL_PANEL := Color8(18, 22, 34, 255); const EDGE_PANEL := Color8(110, 120, 150, 255)
const FILL_BUTTON := Color8(44, 50, 68, 255); const EDGE_BUTTON := Color8(96, 106, 134, 255)
const FILL_HIGHLIGHT := Color8(70, 66, 60, 255)
const FILL_FAINT := Color8(56, 30, 34, 255); const FILL_FAINT_SEL := Color8(82, 42, 46, 255)
const EDGE_CURSOR := Color8(255, 115, 49, 255); const RULE_COLOR := Color8(68, 76, 102, 255)
const DOT_INACTIVE := Color8(76, 84, 110, 255)

const INK_WHITE := Color8(255, 255, 255, 255); const SHADOW_DARK := Color8(40, 40, 56, 255)
const INK_MUTED := Color8(168, 172, 190, 255); const INK_DISABLED := Color8(102, 108, 128, 255)
const INK_ORANGE := Color8(255, 160, 88, 255)

const HP_GREEN := Color8(88, 208, 120, 255); const HP_YELLOW := Color8(240, 200, 64, 255)
const HP_RED := Color8(224, 72, 64, 255); const HP_BG := Color8(28, 32, 46, 255)

const STATUS_BADGES: Dictionary = {
	StatsRef.STATUS_PAR: {"label": "PAR", "col": Color8(208, 168, 40, 255)},
	StatsRef.STATUS_PSN: {"label": "PSN", "col": Color8(152, 72, 168, 255)},
	StatsRef.STATUS_TOX: {"label": "TOX", "col": Color8(120, 48, 144, 255)},
	StatsRef.STATUS_BRN: {"label": "BRN", "col": Color8(208, 84, 52, 255)},
	StatsRef.STATUS_FRZ: {"label": "FRZ", "col": Color8(72, 168, 216, 255)},
	StatsRef.STATUS_SLP: {"label": "SLP", "col": Color8(112, 120, 144, 255)},
}

var _db: Object = null; var _repel_service: Object = null
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false
var _battle_audio: Node = null; var _owned_audio: Node = null

var _mode: String = MODE_BROWSE; var _pocket_idx: int = 0
var _sel_by_pocket: Array[int] = [0, 0, 0, 0, 0, 0]; var _scroll_by_pocket: Array[int] = [0, 0, 0, 0, 0, 0]
var _rows_by_pocket: Array = [[], [], [], [], [], []]
var _menu_idx: int = 0; var _toss_idx: int = 1
var _party_action: String = "USE"; var _party_idx: int = 0; var _move_idx: int = 0; var _party_mons: Array = []
var _message_text: String = ""; var _last_message: String = ""; var _is_open: bool = false

var _canvas: Control = null; var _bg_tex: TextureRect = null
var _left_layer: Control = null; var _right_layer: Control = null
var _overlay_layer: Control = null; var _hint_layer: Control = null

var _panel_styles: Dictionary = {}; var _party_icon_cache: Dictionary = {}
var _text_audit: Array[Dictionary] = []
var _row_hits: Array[Dictionary] = []; var _menu_hits: Array[Dictionary] = []
var _party_hits: Array[Dictionary] = []; var _move_hits: Array[Dictionary] = []; var _yesno_hits: Array[Dictionary] = []; var _dot_hits: Array[Dictionary] = []
var _left_chev_rect: Rect2 = Rect2(12, 10, 24, 24); var _right_chev_rect: Rect2 = Rect2(288, 10, 24, 24)


static func open_overlay(host: Node, db: Object, underlying_view: Node = null, opts: Dictionary = {}) -> Control:
	if host == null: return null
	var existing := host.get_node_or_null("FieldBagOverlayLayer")
	if existing != null and is_instance_valid(existing):
		var sc := existing.get_node_or_null("FieldBagScreen") as Control
		if sc != null: return sc
	var layer := CanvasLayer.new()
	layer.name = "FieldBagOverlayLayer"; layer.layer = int(opts.get("layer", 57)); layer.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(layer)
	var self_scr := load("res://ui/field_bag_screen.gd") as GDScript
	var screen := self_scr.new() as Control
	screen.name = "FieldBagScreen"; screen.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(screen)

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
	if opts.has("battle_audio") and opts["battle_audio"] is Node: screen.set_battle_audio(opts["battle_audio"] as Node)
	if opts.has("repel_service") and opts["repel_service"] is Object: screen.set_repel_service(opts["repel_service"] as Object)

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

	screen.open_for_db(db, str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)), bool(opts.get("no_rom", false)))
	return screen


func _ready() -> void:
	position = Vector2.ZERO; size = Vector2(960.0, 640.0)
	mouse_filter = Control.MOUSE_FILTER_STOP; focus_mode = Control.FOCUS_NONE
	_build_root_once(); _release_stale_focus()

func set_battle_audio(ba: Node) -> void: _battle_audio = ba
func set_repel_service(rs: Object) -> void: _repel_service = rs

func _emit_sfx(cue_name: String) -> void:
	anim_cue.emit(cue_name, {"screen": "field_bag", "pocket": get_active_pocket_id(), "mode": _mode})
	var ba := _battle_audio
	if ba == null:
		if _owned_audio == null:
			_owned_audio = BattleAudioRef.new(); _owned_audio.name = "FieldBagAudio"; add_child(_owned_audio)
		ba = _owned_audio
	if ba != null and is_instance_valid(ba) and ba.has_method("handle_cue"):
		ba.call("handle_cue", cue_name, {"screen": "field_bag"})

func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null: owner.release_focus()

func _build_root_once() -> void:
	if _canvas != null: return
	_canvas = Control.new()
	_canvas.name = "FieldBagCanvas"; _canvas.size = Vector2(960.0, 640.0)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE; _canvas.focus_mode = Control.FOCUS_NONE
	add_child(_canvas)
	_bg_tex = TextureRect.new()
	_bg_tex.name = "Backdrop"; _bg_tex.size = Vector2(960.0, 640.0)
	_bg_tex.stretch_mode = TextureRect.STRETCH_TILE; _bg_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE; _bg_tex.texture = _build_striped_bg_texture()
	_canvas.add_child(_bg_tex)
	_left_layer = _make_layer("LeftLayer"); _right_layer = _make_layer("RightLayer")
	_overlay_layer = _make_layer("OverlayLayer"); _hint_layer = _make_layer("HintLayer")

func _make_layer(nm: String) -> Control:
	var c := Control.new()
	c.name = nm; c.size = Vector2(960.0, 640.0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.focus_mode = Control.FOCUS_NONE
	_canvas.add_child(c); return c

static func _build_striped_bg_texture() -> ImageTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(FILL_BG); img.fill_rect(Rect2i(0, 0, 8, 4), FILL_BG_STRIPE)
	return ImageTexture.create_from_image(img)

func _get_panel_style(fill: Color, edge: Color, border_w: int = 1) -> StyleBoxFlat:
	var key := "%s|%s|%d" % [fill.to_html(true), edge.to_html(true), border_w]
	if _panel_styles.has(key): return _panel_styles[key] as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill; sb.border_color = edge
	sb.set_border_width_all(maxi(1, border_w)); sb.set_corner_radius_all(1); sb.anti_aliasing = false
	_panel_styles[key] = sb; return sb

func _add_panel(parent: Control, rect: Rect2, fill: Color, edge: Color, border_w: int = 1) -> Panel:
	var pnl := Panel.new()
	pnl.position = rect.position; pnl.size = rect.size
	pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE; pnl.focus_mode = Control.FOCUS_NONE
	pnl.add_theme_stylebox_override("panel", _get_panel_style(fill, edge, border_w))
	parent.add_child(pnl); return pnl

func _add_rect(parent: Control, rect: Rect2, col: Color) -> ColorRect:
	var cr := ColorRect.new()
	cr.position = rect.position; cr.size = rect.size; cr.color = col
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(cr); return cr

func _add_tex(parent: Control, rect: Rect2, tex: Texture2D) -> TextureRect:
	var tr := TextureRect.new()
	tr.position = rect.position; tr.size = rect.size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = tex; parent.add_child(tr); return tr

static func _fit_icon_size(tex: Texture2D, box_px: int, max_scale: int) -> Vector2i:
	var ts := tex.get_size()
	var tw := maxf(1.0, ts.x)
	var th := maxf(1.0, ts.y)
	var sc := minf(float(max_scale), minf(float(box_px) / tw, float(box_px) / th))
	return Vector2i(maxi(1, roundi(tw * sc)), maxi(1, roundi(th * sc)))

func _row_icon_tex(row: Dictionary) -> Texture2D:
	var kind := str(row.get("kind", ""))
	if kind == "original_key_item":
		return ItemIconsRef.icon_for_key_flag(str(row.get("flag", "")))
	if kind == "item":
		return ItemIconsRef.icon_for(int(row.get("item_id", 0)), _cache_dir, _no_rom)
	return null

func _add_text(parent: Control, source: String, rect: Rect2, raw_text: String, fg: Color = INK_WHITE, style: String = "normal", line_height: int = 0, align: int = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = true) -> int:
	var text := TextTokensRef.resolve(raw_text, _cache_dir)
	var box_w := maxi(1, int(rect.size.x)); var box_h := int(rect.size.y)
	var has_rom := EmeraldFontRef.has_rom_font(_cache_dir, _no_rom)
	var lh := line_height if line_height > 0 else (((12 if style == "small" else 15) + 1) if has_rom else 11)
	var lines: Array[String] = []
	if wrap: lines = EmeraldFontRef.wrap_lines(text, box_w, style, _cache_dir, _no_rom)
	else: lines.append(text)
	var max_w := 0
	for ln in lines: max_w = maxi(max_w, EmeraldFontRef.measure_text(ln, style, _cache_dir, _no_rom))
	var cell_h := ((12 if style == "small" else 15) if has_rom else 10)
	var measured_h := maxi(cell_h, (lines.size() - 1) * lh + cell_h)
	_text_audit.append({
		"source": source, "text": text, "box_w": box_w, "box_h": box_h,
		"measured_w": max_w, "measured_h": measured_h,
		"overflow_w": max_w > box_w, "overflow_h": box_h > 0 and measured_h > box_h,
	})
	var tr := TextureRect.new()
	tr.position = rect.position; tr.stretch_mode = TextureRect.STRETCH_KEEP
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = EmeraldFontRef.render_text_texture("\n".join(lines), fg, SHADOW_DARK, style, box_w, lh, align, _cache_dir, _no_rom)
	parent.add_child(tr); return measured_h

func _clear_children(parent: Control) -> void:
	for ch in parent.get_children():
		parent.remove_child(ch); ch.free()

func open_for_db(db: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> void:
	_db = db; _cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom; _build_root_once(); _release_stale_focus()
	_pocket_idx = 0; _sel_by_pocket = [0, 0, 0, 0, 0, 0]; _scroll_by_pocket = [0, 0, 0, 0, 0, 0]
	_mode = MODE_BROWSE; _message_text = ""; _last_message = ""; _is_open = true; visible = true
	_reload_bag_and_party(); _render_all(); _emit_sfx("menu_confirm")

func close() -> void:
	if not _is_open: return
	_is_open = false; visible = false; _emit_sfx("menu_cancel"); closed.emit()

func is_bag_open() -> bool: return _is_open
func get_mode() -> String: return _mode
func get_active_pocket_index() -> int: return _pocket_idx
func get_active_pocket_id() -> String: return FieldBagServiceRef.UI_POCKET_ORDER[_pocket_idx]
func get_active_pocket_label() -> String: return str(FieldBagServiceRef.UI_POCKET_LABELS.get(get_active_pocket_id(), "Items"))
func get_menu_index() -> int: return _menu_idx
func get_menu_action() -> String: return MENU_ACTIONS[clampi(_menu_idx, 0, MENU_ACTIONS.size() - 1)]
func get_toss_choice() -> String: return "YES" if _toss_idx == 0 else "NO"
func get_party_index() -> int: return _party_idx
func get_last_message() -> String: return _last_message
func get_text_audit() -> Array[Dictionary]: return _text_audit.duplicate(true)

func get_pocket_rows(pocket_idx: int = -1) -> Array:
	var idx := _pocket_idx if pocket_idx < 0 else clampi(pocket_idx, 0, FieldBagServiceRef.UI_POCKET_ORDER.size() - 1)
	return (_rows_by_pocket[idx] as Array).duplicate(true)

func get_selected_row() -> Dictionary:
	var rows: Array = _rows_by_pocket[_pocket_idx] as Array
	if rows.is_empty(): return {}
	return (rows[clampi(_sel_by_pocket[_pocket_idx], 0, rows.size() - 1)] as Dictionary).duplicate(true)

func get_overflow_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in _text_audit:
		if bool(e.get("overflow_w", false)) or bool(e.get("overflow_h", false)): out.append(e)
	return out

func is_menu_action_enabled(action_idx: int) -> bool:
	if action_idx < 0 or action_idx >= MENU_ACTIONS.size(): return false
	return not ((action_idx == 1 or action_idx == 2) and get_active_pocket_id() == FieldBagServiceRef.POCKET_KEY_ITEMS)

func get_hint_text() -> String:
	if _mode == MODE_MOVE: return HINT_PARTY_USE
	if _mode == MODE_PARTY: return HINT_PARTY_GIVE if _party_action == "GIVE" else HINT_PARTY_USE
	if get_active_pocket_id() == FieldBagServiceRef.POCKET_KEY_ITEMS: return HINT_KEY_ITEMS
	return HINT_TEXT

func get_move_index() -> int: return _move_idx

func is_move_enabled(move_idx: int) -> bool:
	if _party_idx < 0 or _party_idx >= _party_mons.size(): return false
	var mon: Object = _party_mons[_party_idx] as Object
	if mon == null: return false
	var moves: Array = mon.get("moves") as Array
	if move_idx < 0 or move_idx >= mini(4, moves.size()) or not (moves[move_idx] is Dictionary): return false
	return _is_move_row_enabled(moves[move_idx] as Dictionary, int(get_selected_row().get("item_id", 0)))

func switch_pocket(idx: int) -> void:
	_pocket_idx = posmod(idx, FieldBagServiceRef.UI_POCKET_ORDER.size())
	_mode = MODE_BROWSE; _render_all(); pocket_changed.emit(_pocket_idx, get_active_pocket_id())

func select_row(row_idx: int) -> void:
	var rows: Array = _rows_by_pocket[_pocket_idx] as Array
	if rows.is_empty(): return
	_sel_by_pocket[_pocket_idx] = clampi(row_idx, 0, rows.size() - 1); _render_all()

func _reload_bag_and_party() -> void:
	var all_p: Dictionary = FieldBagServiceRef.get_all_pockets(_db) if _db != null else {}
	_rows_by_pocket = [[], [], [], [], [], []]
	for pi in range(FieldBagServiceRef.UI_POCKET_ORDER.size()):
		var ui_p: String = FieldBagServiceRef.UI_POCKET_ORDER[pi]; var rows: Array = []
		for ev in (all_p.get(ui_p, []) as Array):
			if not (ev is Dictionary): continue
			var ed := ev as Dictionary; var iid := int(ed.get("item_id", 0)); var qty := int(ed.get("qty", 0))
			if iid <= 0 or qty <= 0: continue
			rows.append({"kind": "item", "item_id": iid, "pocket_id": int(ed.get("pocket_id", 1)), "qty": qty, "name": TextTokensRef.resolve("{item:%d}" % iid, _cache_dir), "desc": _describe_item(iid), "has_icon": true})
		if ui_p == FieldBagServiceRef.POCKET_KEY_ITEMS and _db != null and _db.has_method("has_key_item_flag"):
			for oki in ORIGINAL_KEY_ITEMS:
				if bool(_db.call("has_key_item_flag", str(oki["flag"]))):
					var kflag := str(oki["flag"])
					rows.append({"kind": "original_key_item", "flag": kflag, "item_id": 0, "qty": 0, "name": str(oki["name"]), "desc": str(oki["desc"]), "has_icon": ItemIconsRef.icon_for_key_flag(kflag) != null})
		rows.append({"kind": "close", "item_id": 0, "qty": 0, "name": "Close bag", "desc": "Close the bag.", "has_icon": false})
		_rows_by_pocket[pi] = rows; _sel_by_pocket[pi] = clampi(_sel_by_pocket[pi], 0, maxi(0, rows.size() - 1))
	_party_mons = (_db.call("get_party") as Array) if (_db != null and _db.has_method("get_party")) else []
	for pm in _party_mons:
		if pm is Object and (pm as Object).has_method("recalc_stats"):
			(pm as Object).call("recalc_stats", {}, _cache_dir)
	_party_idx = clampi(_party_idx, 0, maxi(0, _party_mons.size() - 1))

const VITAMIN_STAT_NAMES: Dictionary = {
	45: "HP", 46: "Attack", 47: "Defense", 48: "Speed", 49: "Sp. Atk", 52: "Sp. Def",
}
const X_ITEM_STAT_NAMES: Dictionary = {
	"atk": "Attack", "def": "Defense", "spe": "Speed", "accuracy": "accuracy", "spa": "Sp. Atk", "spd": "Sp. Def",
}

func _describe_item_override(iid: int, pack_p: int) -> String:
	match iid:
		427: return "Trips between Wayposts and along roads take half the time."
		78: return "Takes you straight out of any building."
		7: return "Catches Pokémon more easily by the water."
		13: return "Catches more easily at night and in haunted places."
	if pack_p == 4:
		var mid := int(AssetDBRef.machine_move_for_item(iid, _cache_dir))
		if mid > 0:
			return TextTokensRef.resolve("Teaches {move:%d} to a Pokémon that can learn it." % mid, _cache_dir)
		return "Teaches a move to a Pokémon that can learn it."
	return ""

func _describe_item_kind(iid: int, pack_p: int) -> String:
	if CatchRef.is_ball_item(iid):
		return "A ball for catching wild Pokémon."
	if BagActionsRef.HP_HEAL_AMOUNTS.has(iid):
		var amt := int(BagActionsRef.HP_HEAL_AMOUNTS[iid])
		return "Gives one Pokémon all its HP back." if amt < 0 else ("Gives one Pokémon %d HP back." % amt)
	if BagActionsRef.STATUS_CURE_MAP.has(iid):
		return "Cures one Pokémon of any problem."
	if BagActionsRef.REVIVE_ITEMS.has(iid):
		return "Brings a fainted Pokémon back with all its HP." if BagActionsRef.FULL_REVIVE_ITEMS.has(iid) else "Brings a fainted Pokémon back with half its HP."
	if BagActionsRef.PP_ITEMS.has(iid):
		var pinfo: Array = BagActionsRef.PP_ITEMS[iid]
		var amt_pp := int(pinfo[0])
		if bool(pinfo[1]):
			return "Gives each move all its PP back." if amt_pp < 0 else ("Gives each move %d PP back." % amt_pp)
		return "Gives one move all its PP back." if amt_pp < 0 else ("Gives one move %d PP back." % amt_pp)
	if FieldBagServiceRef.EV_VITAMIN_STAT_INDEX.has(iid):
		return "Trains a Pokémon's %s." % str(VITAMIN_STAT_NAMES[iid])
	if MintsRef.is_mint_item(iid):
		return "Changes which of a Pokémon's stats grow best."
	if RepelServiceRef.is_repel_item(iid):
		return "Wild Pokémon weaker than your lead stay away for %d steps." % int(RepelServiceRef.REPEL_STEPS.get(iid, 100))
	if BagActionsRef.STAT_BOOST_MAP.has(iid):
		return "Raises a Pokémon's %s for the rest of a battle." % str(X_ITEM_STAT_NAMES[str(BagActionsRef.STAT_BOOST_MAP[iid])])
	if BagActionsRef.ESCAPE_DOLL_ITEMS.has(iid):
		return "Lets you get away from any wild Pokémon."
	var cat := str(AssetDBRef.item(iid, _cache_dir).get("category", "")).strip_edges().to_lower()
	if iid == 55 or iid == 56 or pack_p == 7 or cat in ["stat-boosts", "flutes", "miracle-shooter"]:
		return "Helps a Pokémon in battle. Use it during one."
	if cat == "evolution":
		return "Makes certain Pokémon evolve."
	if cat == "loot":
		return "A rare find. Worth keeping."
	return "A Pokémon can hold it in battle." if FieldBagServiceRef.is_holdable_item(iid, _cache_dir) else "Something useful to carry."

func _describe_item(iid: int) -> String:
	var pack_p := FieldBagServiceRef.resolve_canonical_pocket(iid, _cache_dir)
	var override_line := _describe_item_override(iid, pack_p)
	if not override_line.is_empty():
		return override_line
	var base := AssetDBRef.item_description(iid, _cache_dir)
	if base.is_empty():
		base = _describe_item_kind(iid, pack_p)
	if pack_p == 5:
		base += " Plant it in Home's garden: ready in %d days." % (2 if (iid >= 126 and iid <= 133) else 3)
	elif FieldBagServiceRef.STAMINA_SNACK_ITEMS.has(iid):
		base += " It rests the Pokémon, too."
	return base

func _resolve_mon_name(mon: Object) -> String:
	if mon == null: return ""
	var nick := str(mon.get("nickname")).strip_edges()
	return nick if not nick.is_empty() else TextTokensRef.resolve("{species:%d}" % int(mon.get("dex")), _cache_dir)

func _mon_max_hp(mon: Object) -> int:
	return 1 if mon == null else maxi(1, int(mon.call("get_max_hp", {}, _cache_dir)))

func _party_icon_texture(dex: int) -> Texture2D:
	var key := "%s|%d|%d" % [_cache_dir, int(_no_rom), dex]
	if _party_icon_cache.has(key): return _party_icon_cache[key] as Texture2D
	if not _no_rom and dex >= 1 and dex <= 649:
		var raw := AssetDBRef.pokemon_box_icon(dex, _cache_dir, false)
		if raw != null:
			var img := raw.get_image()
			if img != null and not img.is_empty() and img.get_height() >= 64 and img.get_width() >= 32:
				var frame0 := ImageTexture.create_from_image(img.get_region(Rect2i(0, 0, 32, 32)))
				_party_icon_cache[key] = frame0; return frame0
			_party_icon_cache[key] = raw; return raw
	var fb := Image.create(32, 32, false, Image.FORMAT_RGBA8); fb.fill(Color(0, 0, 0, 0))
	var col := Color.from_hsv(fmod(float(dex) * 0.137, 1.0), 0.45, 0.78); var bdr := Color8(24, 28, 40, 255)
	for y in range(6, 26):
		for x in range(6, 26):
			var d2 := (float(x) - 15.5) * (float(x) - 15.5) + (float(y) - 15.5) * (float(y) - 15.5)
			if d2 <= 90.0: fb.set_pixel(x, y, bdr if d2 >= 68.0 else col)
	var tex := ImageTexture.create_from_image(fb); _party_icon_cache[key] = tex; return tex

func _is_party_usable_item(iid: int) -> bool:
	return BagActionsRef.REVIVE_ITEMS.has(iid) or BagActionsRef.HP_HEAL_AMOUNTS.has(iid) or BagActionsRef.STATUS_CURE_MAP.has(iid) or BagActionsRef.PP_ITEMS.has(iid) or FieldBagServiceRef.EV_VITAMIN_STAT_INDEX.has(iid) or iid == 51 or iid == 53

func _is_single_move_pp_item(iid: int) -> bool:
	return (BagActionsRef.PP_ITEMS.has(iid) and not bool((BagActionsRef.PP_ITEMS[iid] as Array)[1])) or iid == 51 or iid == 53

func _is_move_row_enabled(md: Dictionary, iid: int) -> bool:
	if int(md.get("move_id", 0)) <= 0: return false
	if iid == 51 or iid == 53:
		return int(md.get("pp_ups", 0)) < 3 and int(md.get("pp_max", 0)) > 1
	if BagActionsRef.PP_ITEMS.has(iid) and not bool((BagActionsRef.PP_ITEMS[iid] as Array)[1]):
		return int(md.get("pp", 0)) < int(md.get("pp_max", 0))
	return false

func _open_move_picker(mon: Object, iid: int) -> void:
	var moves: Array = mon.get("moves") as Array
	_move_idx = -1
	for i in range(mini(4, moves.size())):
		if moves[i] is Dictionary and _is_move_row_enabled(moves[i] as Dictionary, iid):
			_move_idx = i
			break
	_mode = MODE_MOVE; _emit_sfx("menu_confirm"); _render_all()

func _step_move(delta: int) -> void:
	if _party_idx < 0 or _party_idx >= _party_mons.size(): return
	var mon: Object = _party_mons[_party_idx] as Object
	if mon == null: return
	var moves: Array = mon.get("moves") as Array
	var cnt := mini(4, moves.size())
	if cnt <= 0 or _move_idx < 0: return
	var iid := int(get_selected_row().get("item_id", 0))
	for _i in range(cnt):
		_move_idx = posmod(_move_idx + delta, cnt)
		if moves[_move_idx] is Dictionary and _is_move_row_enabled(moves[_move_idx] as Dictionary, iid):
			_emit_sfx("menu_move"); _render_all(); return

func _show_message(msg: String) -> void:
	_message_text = TextTokensRef.resolve(msg, _cache_dir); _last_message = _message_text
	_mode = MODE_MESSAGE; _reload_bag_and_party(); _render_all()

func _activate_browse_row() -> void:
	var row := get_selected_row()
	if row.is_empty() or str(row.get("kind", "")) == "close": close(); return
	_menu_idx = 0; _mode = MODE_MENU; _emit_sfx("menu_confirm"); _render_all()

func _activate_menu_action() -> void:
	if not is_menu_action_enabled(_menu_idx): _emit_sfx("menu_cancel"); return
	var row := get_selected_row(); var kind := str(row.get("kind", "")); var iid := int(row.get("item_id", 0))
	var act := MENU_ACTIONS[_menu_idx]
	if act == "USE":
		if kind != "item" or iid <= 0: _emit_sfx("menu_cancel"); _show_message("There's no use for that here."); return
		if RepelServiceRef.is_repel_item(iid):
			var rres := FieldBagServiceRef.use_repel(_db, iid, _repel_service, _cache_dir)
			if bool(rres.get("ok", false)): _emit_sfx("menu_confirm"); _show_message("Wild Pokémon weaker than your lead will stay away for %d steps." % int(rres.get("steps_remaining", RepelServiceRef.steps_for_item(iid))))
			elif str(rres.get("reason", "")) == "already_active": _emit_sfx("menu_cancel"); _show_message("A repel is still working. Save this one for later.")
			else: _emit_sfx("menu_cancel"); _show_message("There's no use for that here.")
			return
		if not _is_party_usable_item(iid) or _party_mons.is_empty():
			_emit_sfx("menu_cancel"); _show_message("There's no use for that here."); return
		_party_action = "USE"; _party_idx = clampi(_party_idx, 0, _party_mons.size() - 1)
		_mode = MODE_PARTY; _emit_sfx("menu_confirm"); _render_all()
	elif act == "GIVE":
		if kind != "item" or iid <= 0 or not FieldBagServiceRef.is_holdable_item(iid, _cache_dir) or _party_mons.is_empty():
			_emit_sfx("menu_cancel"); _show_message("There's no use for that here."); return
		_party_action = "GIVE"; _party_idx = clampi(_party_idx, 0, _party_mons.size() - 1)
		_mode = MODE_PARTY; _emit_sfx("menu_confirm"); _render_all()
	elif act == "TOSS":
		if kind != "item" or iid <= 0 or get_active_pocket_id() == FieldBagServiceRef.POCKET_KEY_ITEMS:
			_emit_sfx("menu_cancel"); return
		_toss_idx = 1; _mode = MODE_TOSS_CONFIRM; _emit_sfx("menu_confirm"); _render_all()

func _confirm_toss() -> void:
	if _toss_idx != 0: _mode = MODE_MENU; _emit_sfx("menu_cancel"); _render_all(); return
	var row := get_selected_row(); var iid := int(row.get("item_id", 0)); var pid := int(row.get("pocket_id", -1))
	if iid <= 0 or _db == null or not bool(_db.call("consume_inventory_item", iid, 1, pid)):
		_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _render_all(); return
	_emit_sfx("menu_confirm"); _show_message("You threw away one {item:%d}." % iid)

func _activate_party_slot() -> void:
	if _party_idx < 0 or _party_idx >= _party_mons.size(): return
	var iid := int(get_selected_row().get("item_id", 0))
	var mname := _resolve_mon_name(_party_mons[_party_idx] as Object)
	if _party_action == "GIVE":
		var gres := FieldBagServiceRef.give_held_item(_db, _party_idx, iid, _cache_dir)
		if bool(gres.get("ok", false)):
			var prev_id := int(gres.get("returned_item_id", 0)); _emit_sfx("menu_confirm")
			_show_message(("%s gave you {item:%d} and is holding {item:%d} now." % [mname, prev_id, iid]) if prev_id > 0 else ("%s is holding {item:%d} now." % [mname, iid]))
		else:
			_emit_sfx("menu_cancel")
			_show_message("There's no use for that here." if str(gres.get("reason", "")) == "not_holdable" else ("It won't do anything for %s." % mname))
		return
	var mon: Object = _party_mons[_party_idx] as Object
	if _is_single_move_pp_item(iid) and mon != null:
		var moves: Array = mon.get("moves") as Array
		var pp_blocked_fainted := BagActionsRef.PP_ITEMS.has(iid) and int(mon.get("current_hp")) <= 0
		if not moves.is_empty() and not pp_blocked_fainted:
			_open_move_picker(mon, iid)
			return
	var ures := FieldBagServiceRef.use_item_on_party(_db, _party_idx, iid, -1, {"cache_dir": _cache_dir})
	_apply_party_item_result(ures, mname)

func _activate_move_slot(slot_idx: int = -2) -> void:
	var target_idx := _move_idx if slot_idx == -2 else slot_idx
	if _party_idx < 0 or _party_idx >= _party_mons.size(): return
	var mon: Object = _party_mons[_party_idx] as Object
	var moves: Array = mon.get("moves") as Array if mon != null else []
	var iid := int(get_selected_row().get("item_id", 0))
	if target_idx < 0 or target_idx >= mini(4, moves.size()) or not (moves[target_idx] is Dictionary) or not _is_move_row_enabled(moves[target_idx] as Dictionary, iid):
		return
	var mname := _resolve_mon_name(mon)
	var ures := FieldBagServiceRef.use_item_on_party(_db, _party_idx, iid, target_idx, {"cache_dir": _cache_dir})
	_apply_party_item_result(ures, mname)

func _apply_party_item_result(ures: Dictionary, mname: String) -> void:
	if not bool(ures.get("ok", false)):
		_emit_sfx("menu_cancel")
		_show_message("There's no use for that here." if str(ures.get("reason", "")) == "unsupported_field_item" else ("It won't do anything for %s." % mname))
		return
	_emit_sfx("menu_confirm")
	match str(ures.get("kind", "")):
		"heal":
			var healed := int(ures.get("healed", 0))
			if healed > 0: _show_message("%s got back %d HP." % [mname, healed])
			elif bool(ures.get("cured_status", false)): _show_message("%s feels well again." % mname)
			elif int(ures.get("stamina_restored", 0)) > 0: _show_message("%s looks rested." % mname)
			else: _show_message("%s got back %d HP." % [mname, healed])
		"revive": _show_message("%s is back on its feet." % mname)
		"status_cure": _show_message("%s feels well again." % mname)
		"pp_restore":
			var mid := int(ures.get("move_id", 0)); var ppr := int(ures.get("pp_restored", 0))
			if not bool(ures.get("all_moves", false)) and mid > 0:
				_show_message("{move:%d} got back %d PP." % [mid, ppr])
			else:
				var pp_amt := int(ures.get("pp_amount", -1))
				_show_message(("Each of %s's moves got back up to %d PP." % [mname, pp_amt]) if pp_amt > 0 else ("All of %s's moves have full PP again." % mname))
		"item_51":
			var mid2 := int(ures.get("move_id", 0))
			_show_message(("{move:%d} can be used more often now." % mid2) if mid2 > 0 else ("%s looks stronger." % mname))
		"vitamin": _show_message("%s looks stronger." % mname)
		_: _show_message("%s looks rested." % mname)

func _step_menu(delta: int) -> void:
	for _i in range(MENU_ACTIONS.size()):
		_menu_idx = posmod(_menu_idx + delta, MENU_ACTIONS.size())
		if is_menu_action_enabled(_menu_idx): break
	_emit_sfx("menu_move"); _render_all()

func _render_all() -> void:
	_text_audit.clear(); _row_hits.clear(); _menu_hits.clear(); _party_hits.clear(); _move_hits.clear(); _yesno_hits.clear(); _dot_hits.clear()
	for lyr in [_left_layer, _right_layer, _overlay_layer, _hint_layer]: _clear_children(lyr)
	_render_left_column()
	if _mode == MODE_PARTY: _render_party_panel()
	elif _mode == MODE_MOVE: _render_move_panel()
	else: _render_item_list_panel()
	if _mode == MODE_MENU: _render_action_menu()
	elif _mode == MODE_TOSS_CONFIRM: _render_toss_confirm()
	elif _mode == MODE_MESSAGE: _render_message_box()
	_render_hint_bar()

func _render_left_column() -> void:
	_add_panel(_left_layer, RECT_POCKET_HDR, FILL_PANEL, EDGE_PANEL, 2)
	_add_text(_left_layer, "pocket:chev_l", Rect2(14, 14, 18, 16), "<", EDGE_CURSOR, "normal", 0, HORIZONTAL_ALIGNMENT_CENTER, false)
	_add_text(_left_layer, "pocket:title", Rect2(36, 14, 252, 16), get_active_pocket_label(), INK_WHITE, "normal", 0, HORIZONTAL_ALIGNMENT_CENTER, false)
	_add_text(_left_layer, "pocket:chev_r", Rect2(292, 14, 18, 16), ">", EDGE_CURSOR, "normal", 0, HORIZONTAL_ALIGNMENT_CENTER, false)
	_add_tex(_left_layer, RECT_POUCH, ItemIconsRef.pocket_pouch_texture(get_active_pocket_id(), _cache_dir, _no_rom))
	for i in range(FieldBagServiceRef.UI_POCKET_ORDER.size()):
		var dr := Rect2(DOTS_X0 + i * DOT_PITCH, DOTS_Y, DOT_SIZE, DOT_SIZE); var active := (i == _pocket_idx)
		_add_panel(_left_layer, dr, EDGE_CURSOR if active else DOT_INACTIVE, EDGE_CURSOR if active else EDGE_BUTTON, 1)
		_dot_hits.append({"rect": Rect2(dr.position.x - 4, dr.position.y - 4, dr.size.x + 8, dr.size.y + 8), "pocket_idx": i})

	_add_panel(_left_layer, RECT_DETAIL, FILL_PANEL, EDGE_PANEL, 2)
	var row := get_selected_row()
	if row.is_empty(): return
	var dx := int(RECT_DETAIL.position.x) + DETAIL_PAD_X; var dy := int(RECT_DETAIL.position.y) + 14
	var kind := str(row.get("kind", ""))
	if kind == "item" or kind == "original_key_item":
		var is_orig_key := (kind == "original_key_item")
		var tex := _row_icon_tex(row)
		if tex != null:
			var sz := _fit_icon_size(tex, 48, 2)
			_add_tex(_left_layer, Rect2(dx + (48 - sz.x) / 2, dy + (48 - sz.y) / 2, sz.x, sz.y), tex)
		_add_text(_left_layer, "detail:name", Rect2(dx + 56, dy + 6, DETAIL_WRAP_W - 56, 34), str(row.get("name", "")), INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)
		var sub_source := "detail:tag" if is_orig_key else "detail:qty"
		var sub_label := "Key item" if is_orig_key else ("In bag: %d" % int(row.get("qty", 0)))
		_add_text(_left_layer, sub_source, Rect2(dx + 56, dy + 32, DETAIL_WRAP_W - 56, 14), sub_label, INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false)
		dy += 58
	else:
		dy += _add_text(_left_layer, "detail:name", Rect2(dx, dy, DETAIL_WRAP_W, 20), str(row.get("name", "")), INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 10
	_add_rect(_left_layer, Rect2(dx, dy, DETAIL_WRAP_W, 1), RULE_COLOR); dy += 12
	_add_text(_left_layer, "detail:desc", Rect2(dx, dy, DETAIL_WRAP_W, maxi(24, int(RECT_DETAIL.end.y) - 12 - dy)), str(row.get("desc", "")), INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)

func _render_item_list_panel() -> void:
	_add_panel(_right_layer, RECT_LIST, FILL_PANEL, EDGE_PANEL, 2)
	var rows: Array = _rows_by_pocket[_pocket_idx] as Array
	var sel := clampi(_sel_by_pocket[_pocket_idx], 0, maxi(0, rows.size() - 1))
	var scr := clampi(_scroll_by_pocket[_pocket_idx], 0, maxi(0, rows.size() - VISIBLE_ROWS))
	if sel < scr: scr = sel
	elif sel >= scr + VISIBLE_ROWS: scr = sel - VISIBLE_ROWS + 1
	_scroll_by_pocket[_pocket_idx] = scr
	for i in range(scr, mini(rows.size(), scr + VISIBLE_ROWS)):
		var rd: Dictionary = rows[i] as Dictionary; var y := ROW_Y0 + (i - scr) * ROW_PITCH
		var r := Rect2(ROW_X, y, ROW_W, ROW_H); var is_sel := (i == sel)
		_add_panel(_right_layer, r, FILL_HIGHLIGHT if is_sel else FILL_BUTTON, EDGE_CURSOR if is_sel else EDGE_BUTTON, 2 if is_sel else 1)
		_row_hits.append({"rect": r, "row_idx": i})
		var kind := str(rd.get("kind", ""))
		if kind == "item" or kind == "original_key_item":
			var is_orig_key := (kind == "original_key_item")
			var tex := _row_icon_tex(rd)
			if tex != null:
				var sz := _fit_icon_size(tex, 24, 1)
				_add_tex(_right_layer, Rect2(ROW_X + 8 + (24 - sz.x) / 2, y + (ROW_H - sz.y) / 2, sz.x, sz.y), tex)
			_add_text(_right_layer, "row:%d:name" % i, Rect2(ROW_X + 40, y + 8, (ROW_W - 54) if is_orig_key else (ROW_W - 120), 16), str(rd.get("name", "")), INK_WHITE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
			if not is_orig_key:
				_add_text(_right_layer, "row:%d:qty" % i, Rect2(ROW_X + ROW_W - 76, y + 9, 64, 14), "x %d" % int(rd.get("qty", 0)), INK_WHITE if is_sel else INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_RIGHT, false)
		else:
			_add_text(_right_layer, "row:%d:name" % i, Rect2(ROW_X + 14, y + 8, ROW_W - 28, 16), str(rd.get("name", "")), INK_WHITE if kind != "close" else INK_MUTED, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)

func _render_action_menu() -> void:
	var row_y := ROW_Y0 + (_sel_by_pocket[_pocket_idx] - _scroll_by_pocket[_pocket_idx]) * ROW_PITCH
	var mw := 124; var mh := 104; var mx := ROW_X + ROW_W - mw - 4
	var my := clampi(row_y, 20, int(RECT_LIST.end.y) - mh - 12)
	_add_panel(_overlay_layer, Rect2(mx, my, mw, mh), FILL_PANEL, EDGE_CURSOR, 2)
	for ai in range(MENU_ACTIONS.size()):
		var ar := Rect2(mx + 6, my + 6 + ai * 31, mw - 12, 28)
		var enabled := is_menu_action_enabled(ai); var is_sel := (ai == _menu_idx and enabled)
		_add_panel(_overlay_layer, ar, FILL_HIGHLIGHT if is_sel else FILL_BUTTON, EDGE_CURSOR if is_sel else EDGE_BUTTON, 2 if is_sel else 1)
		_add_text(_overlay_layer, "menu:%s" % MENU_ACTIONS[ai], Rect2(ar.position.x + 8, ar.position.y + 6, ar.size.x - 16, 16), MENU_ACTIONS[ai], INK_WHITE if enabled else INK_DISABLED, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
		_menu_hits.append({"rect": ar, "action_idx": ai, "enabled": enabled})

func _render_toss_confirm() -> void:
	var prompt := "Throw away one {item:%d}?" % int(get_selected_row().get("item_id", 0))
	_add_panel(_overlay_layer, RECT_MSG_BOX, FILL_PANEL, EDGE_PANEL, 2)
	_add_text(_overlay_layer, "toss:prompt", Rect2(RECT_MSG_BOX.position.x + 14, RECT_MSG_BOX.position.y + 18, RECT_MSG_BOX.size.x - 28, 64), prompt, INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)
	_add_panel(_overlay_layer, RECT_YESNO_BOX, FILL_PANEL, EDGE_CURSOR, 2)
	for ci in range(2):
		var lbl := "YES" if ci == 0 else "NO"
		var cr := Rect2(RECT_YESNO_BOX.position.x + 6, RECT_YESNO_BOX.position.y + 6 + ci * 31, RECT_YESNO_BOX.size.x - 12, 28)
		var is_sel := (ci == _toss_idx)
		_add_panel(_overlay_layer, cr, FILL_HIGHLIGHT if is_sel else FILL_BUTTON, EDGE_CURSOR if is_sel else EDGE_BUTTON, 2 if is_sel else 1)
		_add_text(_overlay_layer, "toss:%s" % lbl, Rect2(cr.position.x + 8, cr.position.y + 6, cr.size.x - 16, 16), lbl, INK_WHITE, "normal", 0, HORIZONTAL_ALIGNMENT_CENTER, false)
		_yesno_hits.append({"rect": cr, "choice_idx": ci})

func _render_party_panel() -> void:
	_add_panel(_right_layer, RECT_LIST, FILL_PANEL, EDGE_PANEL, 2)
	var iid := int(get_selected_row().get("item_id", 0))
	var hdr := ("Give {item:%d} to whom?" if _party_action == "GIVE" else "Use {item:%d} on whom?") % iid
	_add_text(_right_layer, "party:hdr", Rect2(ROW_X, 18, ROW_W, 18), hdr, INK_ORANGE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
	_add_rect(_right_layer, Rect2(ROW_X, 42, ROW_W, 1), RULE_COLOR)
	if _party_mons.is_empty():
		_add_text(_right_layer, "party:empty", Rect2(ROW_X, PARTY_Y0 + 12, ROW_W, 20), "No party members.", INK_MUTED, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
		return
	for i in range(mini(6, _party_mons.size())):
		var mon: Object = _party_mons[i] as Object
		if mon == null: continue
		var y := PARTY_Y0 + i * PARTY_ROW_PITCH; var r := Rect2(ROW_X, y, ROW_W, PARTY_ROW_H)
		var hp := maxi(0, int(mon.get("current_hp"))); var mhp := _mon_max_hp(mon); var fnt := hp <= 0; var is_sel := (i == _party_idx)
		_add_panel(_right_layer, r, (FILL_FAINT_SEL if is_sel else FILL_FAINT) if fnt else (FILL_HIGHLIGHT if is_sel else FILL_BUTTON), EDGE_CURSOR if is_sel else EDGE_BUTTON, 2 if is_sel else 1)
		_party_hits.append({"rect": r, "party_idx": i})
		_add_tex(_right_layer, Rect2(ROW_X + 12, y + 10, 48, 48), _party_icon_texture(int(mon.get("dex"))))
		_add_text(_right_layer, "party:%d:name" % i, Rect2(ROW_X + 70, y + 10, 210, 18), _resolve_mon_name(mon), INK_WHITE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
		_add_text(_right_layer, "party:%d:lv" % i, Rect2(ROW_X + 70, y + 32, 90, 14), "Lv. %d" % int(mon.get("level")), INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
		var st := int(mon.get("status"))
		if fnt or STATUS_BADGES.has(st):
			var st_lbl := "FNT" if fnt else str((STATUS_BADGES[st] as Dictionary)["label"])
			var st_col: Color = HP_RED if fnt else ((STATUS_BADGES[st] as Dictionary)["col"] as Color)
			_add_panel(_right_layer, Rect2(ROW_X + 164, y + 30, 42, 16), st_col, EDGE_PANEL, 1)
			_add_text(_right_layer, "party:%d:st" % i, Rect2(ROW_X + 166, y + 33, 38, 12), st_lbl, INK_WHITE, "small", 0, HORIZONTAL_ALIGNMENT_CENTER, false)
		var bar_x := ROW_X + 300; var bar_y := y + 14; var bar_w := 180; var bar_h := 10
		_add_rect(_right_layer, Rect2(bar_x - 1, bar_y - 1, bar_w + 2, bar_h + 2), EDGE_PANEL)
		_add_rect(_right_layer, Rect2(bar_x, bar_y, bar_w, bar_h), HP_BG)
		var ratio := clampf(float(hp) / float(mhp), 0.0, 1.0); var fill_w := maxi(2 if hp > 0 else 0, int(round(ratio * float(bar_w))))
		if fill_w > 0: _add_rect(_right_layer, Rect2(bar_x, bar_y, fill_w, bar_h), HP_GREEN if ratio > 0.5 else (HP_YELLOW if ratio > 0.2 else HP_RED))
		_add_text(_right_layer, "party:%d:hp" % i, Rect2(bar_x + bar_w + 10, y + 12, 100, 14), "%d/%d" % [hp, mhp], INK_WHITE, "small", 0, HORIZONTAL_ALIGNMENT_RIGHT, false)
		var held_id := int(mon.get("held_item_id"))
		_add_text(_right_layer, "party:%d:held" % i, Rect2(bar_x, y + 36, 290, 14), ("Holds: {item:%d}" % held_id) if held_id > 0 else "Holds: None", INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_LEFT, false)

func _render_move_panel() -> void:
	_add_panel(_right_layer, RECT_LIST, FILL_PANEL, EDGE_PANEL, 2)
	var iid := int(get_selected_row().get("item_id", 0))
	_add_text(_right_layer, "move:hdr", Rect2(ROW_X, 18, ROW_W, 18), "Use {item:%d} on which move?" % iid, INK_ORANGE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
	_add_rect(_right_layer, Rect2(ROW_X, 42, ROW_W, 1), RULE_COLOR)
	var mon: Object = _party_mons[_party_idx] as Object if (_party_idx >= 0 and _party_idx < _party_mons.size()) else null
	var moves: Array = mon.get("moves") as Array if mon != null else []
	for i in range(mini(4, moves.size())):
		if not (moves[i] is Dictionary): continue
		var md: Dictionary = moves[i] as Dictionary
		var mid := int(md.get("move_id", 0))
		if mid <= 0: continue
		var y := PARTY_Y0 + i * ROW_PITCH; var r := Rect2(ROW_X, y, ROW_W, ROW_H)
		var enabled := _is_move_row_enabled(md, iid); var is_sel := (enabled and i == _move_idx)
		_add_panel(_right_layer, r, FILL_HIGHLIGHT if is_sel else FILL_BUTTON, EDGE_CURSOR if is_sel else EDGE_BUTTON, 2 if is_sel else 1)
		_move_hits.append({"rect": r, "move_idx": i, "enabled": enabled})
		var fg := INK_WHITE if enabled else INK_MUTED
		_add_text(_right_layer, "move:%d:name" % i, Rect2(ROW_X + 12, y + 8, ROW_W - 148, 16), "{move:%d}" % mid, fg, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
		_add_text(_right_layer, "move:%d:pp" % i, Rect2(ROW_X + ROW_W - 132, y + 8, 120, 16), "PP %d/%d" % [maxi(0, int(md.get("pp", 0))), maxi(0, int(md.get("pp_max", 0)))], fg, "normal", 0, HORIZONTAL_ALIGNMENT_RIGHT, false)

func _render_message_box() -> void:
	_add_panel(_overlay_layer, RECT_MSG_BOX, FILL_PANEL, EDGE_CURSOR, 2)
	_add_text(_overlay_layer, "msg:body", Rect2(RECT_MSG_BOX.position.x + 14, RECT_MSG_BOX.position.y + 14, RECT_MSG_BOX.size.x - 28, 62), _message_text, INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)
	_add_text(_overlay_layer, "msg:cont", Rect2(RECT_MSG_BOX.end.x - 108, RECT_MSG_BOX.end.y - 20, 96, 14), "Enter / X", INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_RIGHT, false)

func _render_hint_bar() -> void:
	_add_panel(_hint_layer, RECT_HINT, FILL_PANEL, EDGE_PANEL, 1)
	_add_text(_hint_layer, "hint_bar", Rect2(RECT_HINT.position.x + 10, RECT_HINT.position.y + 8, RECT_HINT.size.x - 20, 14), get_hint_text(), INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_CENTER, false)

func _consume() -> void:
	if is_inside_tree() and get_viewport() != null: get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	if not _is_open or not visible: return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed: _handle_key(ke.keycode, ke.echo)
		_consume()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed: _handle_click(mb.position)
		_consume()

func _handle_key(kc: Key, is_echo: bool) -> void:
	var confirm := (not is_echo and kc in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z])
	var cancel := (not is_echo and kc in [KEY_X, KEY_ESCAPE])
	if _mode == MODE_MESSAGE:
		if confirm or cancel or (not is_echo and kc == KEY_B):
			_mode = MODE_BROWSE; _message_text = ""; _emit_sfx("menu_confirm"); _render_all()
		return
	if _mode == MODE_TOSS_CONFIRM:
		if kc in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]: _toss_idx = 1 - _toss_idx; _emit_sfx("menu_move"); _render_all()
		elif confirm: _confirm_toss()
		elif cancel: _mode = MODE_MENU; _emit_sfx("menu_cancel"); _render_all()
		return
	if _mode == MODE_MOVE:
		if kc in [KEY_UP, KEY_W]: _step_move(-1)
		elif kc in [KEY_DOWN, KEY_S]: _step_move(1)
		elif confirm: _activate_move_slot()
		elif cancel: _mode = MODE_PARTY; _emit_sfx("menu_cancel"); _render_all()
		return
	if _mode == MODE_PARTY:
		var pcnt := mini(6, _party_mons.size())
		if kc in [KEY_UP, KEY_W] and pcnt > 0: _party_idx = posmod(_party_idx - 1, pcnt); _emit_sfx("menu_move"); _render_all()
		elif kc in [KEY_DOWN, KEY_S] and pcnt > 0: _party_idx = posmod(_party_idx + 1, pcnt); _emit_sfx("menu_move"); _render_all()
		elif confirm and pcnt > 0: _activate_party_slot()
		elif cancel: _mode = MODE_MENU; _emit_sfx("menu_cancel"); _render_all()
		return
	if _mode == MODE_MENU:
		if kc in [KEY_UP, KEY_W]: _step_menu(-1)
		elif kc in [KEY_DOWN, KEY_S]: _step_menu(1)
		elif confirm: _activate_menu_action()
		elif cancel: _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _render_all()
		return
	if cancel or (not is_echo and kc == KEY_B): close(); return
	if kc in [KEY_LEFT, KEY_A, KEY_Q]: switch_pocket(_pocket_idx - 1); _emit_sfx("menu_move"); return
	if kc in [KEY_RIGHT, KEY_D, KEY_E]: switch_pocket(_pocket_idx + 1); _emit_sfx("menu_move"); return
	var rows: Array = _rows_by_pocket[_pocket_idx] as Array
	if kc in [KEY_UP, KEY_W] and not rows.is_empty(): _sel_by_pocket[_pocket_idx] = posmod(_sel_by_pocket[_pocket_idx] - 1, rows.size()); _emit_sfx("menu_move"); _render_all()
	elif kc in [KEY_DOWN, KEY_S] and not rows.is_empty(): _sel_by_pocket[_pocket_idx] = posmod(_sel_by_pocket[_pocket_idx] + 1, rows.size()); _emit_sfx("menu_move"); _render_all()
	elif confirm: _activate_browse_row()

func _handle_click(pos: Vector2) -> void:
	if _mode == MODE_MESSAGE:
		if RECT_MSG_BOX.has_point(pos): _mode = MODE_BROWSE; _message_text = ""; _emit_sfx("menu_confirm"); _render_all()
		return
	if _mode == MODE_TOSS_CONFIRM:
		for h in _yesno_hits:
			if (h["rect"] as Rect2).has_point(pos): _toss_idx = int(h["choice_idx"]); _confirm_toss(); return
		return
	if _mode == MODE_MOVE:
		for h in _move_hits:
			if (h["rect"] as Rect2).has_point(pos):
				if not bool(h.get("enabled", false)): return
				var mi := int(h["move_idx"])
				if mi == _move_idx: _activate_move_slot(mi)
				else: _move_idx = mi; _emit_sfx("menu_move"); _render_all()
				return
		return
	if _mode == MODE_PARTY:
		for h in _party_hits:
			if (h["rect"] as Rect2).has_point(pos):
				var pi := int(h["party_idx"])
				if pi == _party_idx: _activate_party_slot()
				else: _party_idx = pi; _emit_sfx("menu_move"); _render_all()
				return
		return
	if _mode == MODE_MENU:
		for h in _menu_hits:
			if (h["rect"] as Rect2).has_point(pos):
				if bool(h.get("enabled", false)): _menu_idx = int(h["action_idx"]); _activate_menu_action()
				return
		return
	if _left_chev_rect.has_point(pos): switch_pocket(_pocket_idx - 1); _emit_sfx("menu_move"); return
	if _right_chev_rect.has_point(pos): switch_pocket(_pocket_idx + 1); _emit_sfx("menu_move"); return
	for dh in _dot_hits:
		if (dh["rect"] as Rect2).has_point(pos): switch_pocket(int(dh["pocket_idx"])); _emit_sfx("menu_move"); return
	for rh in _row_hits:
		if (rh["rect"] as Rect2).has_point(pos):
			var ri := int(rh["row_idx"])
			if ri == _sel_by_pocket[_pocket_idx]: _activate_browse_row()
			else: _sel_by_pocket[_pocket_idx] = ri; _emit_sfx("menu_move"); _render_all()
			return
