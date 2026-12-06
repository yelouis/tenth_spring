class_name DexNavBar
extends Control

## game/ui/dexnav_bar.gd — Emerald x2 Corner DexNav Search Bar & Tracker (Item 141, Phase 6 Slice P6-5)
## Contract: docs/implementation_plan_encounters_and_catching.md §4.4, §7 P6-5, §7h;
##           Decisions 97A, 101, 102, 109; F137 strict keyboard ownership (FOCUS_NONE).

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BattleAudioRef := preload("res://ui/battle_audio.gd")
const DexNavServiceRef := preload("res://encounters/dexnav_service.gd")

signal search_requested(dex: int)
signal cancel_requested()
signal picker_opened()
signal picker_closed()

const GRID_COLS: int = 5
const GRID_ROWS: int = 2
const SLOTS_PER_PAGE: int = GRID_COLS * GRID_ROWS
const SCALE_FACTOR: int = 2
const PICKER_POS := Vector2(10.0, 422.0)
const PICKER_SIZE := Vector2(184.0, 104.0) # screen Rect2(10, 422, 368, 208) -> bottom 630
const TRACKER_POS := Vector2(10.0, 562.0)
const TRACKER_SIZE := Vector2(148.0, 34.0) # screen Rect2(10, 562, 296, 68) -> bottom 630
const SLOT_X0: int = 8; const SLOT_Y0: int = 22
const SLOT_W: int = 32; const SLOT_H: int = 22
const SLOT_STEP_X: int = 34; const SLOT_STEP_Y: int = 24 # col4 right=176<=176, row1 bot=68<70
const ICON_SLOT_W: int = 22; const ICON_SLOT_H: int = 18
const ICON_TRACKER_W: int = 20; const ICON_TRACKER_H: int = 20

const INK_DARK := Color8(66, 66, 66, 255); const INK_HEADER := Color8(56, 86, 138, 255)
const INK_CHAIN := Color8(176, 104, 18, 255); const INK_HINT := Color8(46, 116, 62, 255)
const INK_ERROR := Color8(176, 56, 48, 255); const INK_MUTED := Color8(116, 116, 126, 255)
const SHADOW_LIGHT := Color8(214, 206, 214, 255)
const PLATE_IDLE := Color8(242, 240, 226, 255); const BORDER_IDLE := Color8(192, 188, 174, 255)
const PLATE_SELECT := Color8(255, 252, 214, 255); const BORDER_SELECT := Color8(255, 115, 49, 255)
const PLATE_ACTIVE := Color8(232, 250, 220, 255); const BORDER_ACTIVE := Color8(56, 160, 72, 255)
const PLATE_EMPTY := Color8(234, 232, 220, 255); const BORDER_EMPTY := Color8(210, 206, 194, 255)
const SILHOUETTE_COLOR := Color8(46, 52, 68, 255); const HAUNTED_PIP_COLOR := Color8(132, 74, 188, 255)
const STAR_GOLD := Color8(238, 178, 34, 255); const STAR_BORDER := Color8(138, 92, 16, 255)
const STAR_EMPTY := Color8(204, 198, 182, 255); const DIVIDER_COLOR := Color8(186, 182, 168, 255)

static var _icon_cache: Dictionary = {}; static var _plate_cache: Dictionary = {}; static var _stars_cache: Dictionary = {}
static var _test_frame_tex: ImageTexture = null; static var _test_ball_tex: ImageTexture = null

var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false; var _nodes_built: bool = false
var _picker_open: bool = false; var _tracker_active: bool = false; var _tracker_suppressed: bool = false
var _has_tall_grass: bool = true; var _time_band: String = "day"; var _area_id: String = ""
var _entries: Array[Dictionary] = []; var _selected_idx: int = 0; var _page_idx: int = 0; var _chain: int = 0
var _active_dex: int = 0; var _active_sl: int = 0; var _active_seen: bool = false; var _active_caught: bool = false
var _active_hint_label: String = ""; var _status_message: String = ""; var _status_is_error: bool = false
var _rendered_texts: Dictionary = {}; var _slot_nodes: Array[Dictionary] = []

var _audio: Node; var _picker_root: Control; var _tracker_root: Control
var _picker_frame: NinePatchRect; var _tracker_frame: NinePatchRect
var _hdr_left_tex: TextureRect; var _hdr_chain_tex: TextureRect; var _hdr_page_tex: TextureRect
var _info_name_tex: TextureRect; var _info_sl_tex: TextureRect; var _info_stars_tex: TextureRect
var _footer_tex: TextureRect; var _empty_tex: TextureRect
var _trk_icon: TextureRect; var _trk_ball: TextureRect; var _trk_line1: TextureRect
var _trk_sl: TextureRect; var _trk_line2: TextureRect; var _trk_stars: TextureRect

func _ready() -> void:
	focus_mode = Control.FOCUS_NONE; mouse_filter = Control.MOUSE_FILTER_IGNORE; texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_nodes(); _refresh_chrome(); _refresh_visibility()

func _mk_frame(parent: Node, n: String, sz: Vector2, mf: int) -> NinePatchRect:
	var np := NinePatchRect.new(); np.name = n; np.position = Vector2.ZERO; np.size = sz
	np.patch_margin_left = 8; np.patch_margin_top = 8; np.patch_margin_right = 8; np.patch_margin_bottom = 8
	np.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; np.mouse_filter = mf; np.focus_mode = Control.FOCUS_NONE
	parent.add_child(np); return np

func _mk_tex(parent: Node, n: String, r: Rect2, centered: bool = false) -> TextureRect:
	var tr := TextureRect.new(); tr.name = n; tr.position = r.position; tr.size = r.size; tr.clip_contents = true
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE; tr.focus_mode = Control.FOCUS_NONE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED if centered else TextureRect.STRETCH_KEEP
	parent.add_child(tr); return tr

func _mk_rule(parent: Node, n: String, r: Rect2, col: Color = DIVIDER_COLOR) -> ColorRect:
	var cr := ColorRect.new(); cr.name = n; cr.position = r.position; cr.size = r.size; cr.color = col
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE; cr.focus_mode = Control.FOCUS_NONE
	parent.add_child(cr); return cr

func _ensure_root(n: String, pos: Vector2, sz: Vector2, mf: int) -> Control:
	var c := get_node_or_null(n) as Control
	if c == null: c = Control.new(); c.name = n; add_child(c)
	c.position = pos; c.size = sz; c.scale = Vector2(float(SCALE_FACTOR), float(SCALE_FACTOR))
	c.focus_mode = Control.FOCUS_NONE; c.mouse_filter = mf; c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; c.visible = false
	return c

func _ensure_nodes() -> void:
	if _nodes_built: return
	_nodes_built = true
	_audio = BattleAudioRef.new(); _audio.name = "DexNavAudio"; add_child(_audio)
	_audio.call("set_cache", _cache_dir, _no_rom)

	_picker_root = _ensure_root("PickerRoot", PICKER_POS, PICKER_SIZE, Control.MOUSE_FILTER_PASS)
	_picker_frame = _mk_frame(_picker_root, "PickerFrame", PICKER_SIZE, Control.MOUSE_FILTER_STOP)
	_hdr_left_tex = _mk_tex(_picker_root, "HeaderLeft", Rect2(9, 7, 86, 11))
	_hdr_chain_tex = _mk_tex(_picker_root, "HeaderChain", Rect2(97, 7, 42, 11))
	_hdr_page_tex = _mk_tex(_picker_root, "HeaderPage", Rect2(141, 7, 34, 11))
	_mk_rule(_picker_root, "DividerTop", Rect2(8, 19, 168, 1))

	_slot_nodes.clear()
	var empty_sb := StyleBoxEmpty.new()
	for i in range(SLOTS_PER_PAGE):
		var col := i % GRID_COLS; var row := floori(float(i) / float(GRID_COLS))
		var holder := Control.new(); holder.name = "DexSlot%d" % i
		holder.position = Vector2(float(SLOT_X0 + col * SLOT_STEP_X), float(SLOT_Y0 + row * SLOT_STEP_Y))
		holder.size = Vector2(float(SLOT_W), float(SLOT_H)); holder.focus_mode = Control.FOCUS_NONE
		holder.mouse_filter = Control.MOUSE_FILTER_PASS; holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_picker_root.add_child(holder)
		var plate := _mk_tex(holder, "Plate", Rect2(0, 0, SLOT_W, SLOT_H))
		var icon := _mk_tex(holder, "Icon", Rect2(5, 2, ICON_SLOT_W, ICON_SLOT_H), true)
		var ball := _mk_tex(holder, "CaughtBall", Rect2(23, 1, 8, 8), true); ball.visible = false
		var hpip := _mk_rule(holder, "HauntedPip", Rect2(2, 2, 3, 3), HAUNTED_PIP_COLOR); hpip.visible = false
		var btn := Button.new(); btn.name = "HitBtn"; btn.position = Vector2.ZERO; btn.size = holder.size
		btn.flat = true; btn.focus_mode = Control.FOCUS_NONE; btn.mouse_filter = Control.MOUSE_FILTER_PASS
		for sk in ["normal", "hover", "pressed", "focus"]: btn.add_theme_stylebox_override(sk, empty_sb)
		var si := i
		btn.mouse_entered.connect(func() -> void: _on_slot_hovered(si))
		btn.pressed.connect(func() -> void: _on_slot_clicked(si))
		holder.add_child(btn)
		_slot_nodes.append({"holder": holder, "plate": plate, "icon": icon, "ball": ball, "haunt_pip": hpip, "btn": btn})

	_empty_tex = _mk_tex(_picker_root, "EmptyLabel", Rect2(12, 39, 160, 14)); _empty_tex.visible = false
	_mk_rule(_picker_root, "DividerBottom", Rect2(8, 70, 168, 1))
	_info_name_tex = _mk_tex(_picker_root, "InfoName", Rect2(9, 72, 92, 11))
	_info_stars_tex = _mk_tex(_picker_root, "InfoStars", Rect2(104, 75, 17, 5), true)
	_info_sl_tex = _mk_tex(_picker_root, "InfoSearchLevel", Rect2(124, 72, 51, 11))
	_footer_tex = _mk_tex(_picker_root, "FooterStatus", Rect2(9, 84, 166, 11))

	_tracker_root = _ensure_root("TrackerRoot", TRACKER_POS, TRACKER_SIZE, Control.MOUSE_FILTER_IGNORE)
	_tracker_frame = _mk_frame(_tracker_root, "TrackerFrame", TRACKER_SIZE, Control.MOUSE_FILTER_IGNORE)
	_mk_tex(_tracker_root, "TrackerPlate", Rect2(7, 6, 22, 22)).texture = _get_plate_tex(22, 22, PLATE_ACTIVE, BORDER_ACTIVE)
	_trk_icon = _mk_tex(_tracker_root, "TrackerIcon", Rect2(8, 7, ICON_TRACKER_W, ICON_TRACKER_H), true)
	_trk_ball = _mk_tex(_tracker_root, "TrackerBall", Rect2(20, 7, 8, 8), true); _trk_ball.visible = false
	_trk_line1 = _mk_tex(_tracker_root, "TrackerName", Rect2(32, 6, 68, 11))
	_trk_sl = _mk_tex(_tracker_root, "TrackerSL", Rect2(101, 6, 39, 11))
	_trk_line2 = _mk_tex(_tracker_root, "TrackerHint", Rect2(32, 17, 88, 11))
	_trk_stars = _mk_tex(_tracker_root, "TrackerStars", Rect2(122, 20, 17, 5), true)

static func _get_plate_tex(w: int, h: int, fill: Color, border: Color) -> ImageTexture:
	var key := "%dx%d|%s|%s" % [w, h, fill.to_html(true), border.to_html(true)]
	if _plate_cache.has(key): return _plate_cache[key] as ImageTexture
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(fill)
	for x in range(w): img.set_pixel(x, 0, border); img.set_pixel(x, h - 1, border)
	for y in range(h): img.set_pixel(0, y, border); img.set_pixel(w - 1, y, border)
	var tex := ImageTexture.create_from_image(img); _plate_cache[key] = tex; return tex

static func _get_stars_tex(count: int) -> ImageTexture:
	var n := clampi(count, 0, 3)
	if _stars_cache.has(n): return _stars_cache[n] as ImageTexture
	var img := Image.create(17, 5, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	for si in range(3):
		var ox := si * 6; var fg := STAR_GOLD if si < n else STAR_EMPTY; var rim := STAR_BORDER if si < n else BORDER_EMPTY
		for dy in range(5):
			for dx in range(5):
				var md: int = abs(dx - 2) + abs(dy - 2)
				if md <= 1: img.set_pixel(ox + dx, dy, fg)
				elif md == 2: img.set_pixel(ox + dx, dy, rim)
	var tex := ImageTexture.create_from_image(img); _stars_cache[n] = tex; return tex

static func _get_test_frame_tex() -> ImageTexture:
	if _test_frame_tex != null: return _test_frame_tex
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8); img.fill(Color8(248, 248, 240, 255))
	for i in range(24):
		img.set_pixel(i, 0, Color8(58, 72, 92, 255)); img.set_pixel(i, 23, Color8(58, 72, 92, 255))
		img.set_pixel(0, i, Color8(58, 72, 92, 255)); img.set_pixel(23, i, Color8(58, 72, 92, 255))
		if i >= 1 and i <= 22:
			img.set_pixel(i, 1, Color8(120, 148, 176, 255)); img.set_pixel(i, 22, Color8(120, 148, 176, 255))
			img.set_pixel(1, i, Color8(120, 148, 176, 255)); img.set_pixel(22, i, Color8(120, 148, 176, 255))
	_test_frame_tex = ImageTexture.create_from_image(img); return _test_frame_tex

static func _get_test_ball_tex() -> ImageTexture:
	if _test_ball_tex != null: return _test_ball_tex
	var img := Image.create(6, 6, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	for y in range(6):
		for x in range(6):
			if (x == 0 or x == 5) and (y == 0 or y == 5): continue
			var c := Color8(48, 48, 56, 255) if (x == 0 or x == 5 or y == 0 or y == 5 or y == 3) else (Color8(216, 68, 56, 255) if y < 3 else Color8(248, 248, 248, 255))
			img.set_pixel(x, y, c)
	img.set_pixel(2, 3, Color8(248, 248, 248, 255)); img.set_pixel(3, 3, Color8(248, 248, 248, 255))
	_test_ball_tex = ImageTexture.create_from_image(img); return _test_ball_tex

static func sanitize_text(raw: String) -> String:
	return raw.replace("—", "-").replace("–", "-").replace("’", "'").replace("‘", "'").replace("“", "\"").replace("”", "\"").replace("…", "...").replace("_", " ").replace("|", "-").replace("*", "")

func _fit_text(raw: String, max_w: int, style: String = "small") -> String:
	var s := sanitize_text(raw).strip_edges()
	if max_w <= 0 or EmeraldFontRef.measure_text(s, style, _cache_dir, _no_rom) <= max_w: return s
	if EmeraldFontRef.measure_text("...", style, _cache_dir, _no_rom) >= max_w: return ""
	var out := s
	while out.length() > 0 and EmeraldFontRef.measure_text(out + "...", style, _cache_dir, _no_rom) > max_w:
		out = out.substr(0, out.length() - 1)
	return out.strip_edges(false, true) + "..."

func _set_label_tex(target: TextureRect, key: String, raw: String, max_w: int, fg: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if target == null: return
	var fitted := _fit_text(raw, max_w, "small"); _rendered_texts[key] = fitted
	target.texture = null if fitted.is_empty() else EmeraldFontRef.render_text_texture(fitted, fg, SHADOW_LIGHT, "small", max_w, 11, align, _cache_dir, _no_rom)

func _get_species_icon(dex: int, max_w: int, max_h: int, silhouette: bool) -> Texture2D:
	if dex < 1 or dex > 905: return null
	var ckey := "%s|%d|%d|%dx%d|%d" % [_cache_dir, 1 if _no_rom else 0, dex, max_w, max_h, 1 if silhouette else 0]
	if _icon_cache.has(ckey): return _icon_cache[ckey] as Texture2D
	var raw_tex: Texture2D = AssetDBRef.pokemon_box_icon(dex, _cache_dir, _no_rom) if dex <= 649 else null
	if raw_tex == null: raw_tex = AssetDBRef.sprite_front(dex, false, "", _cache_dir, _no_rom)
	var src: Image = raw_tex.get_image() if raw_tex != null else null
	if src == null or src.is_empty(): return null
	if src.get_format() != Image.FORMAT_RGBA8: src = src.duplicate() as Image; src.convert(Image.FORMAT_RGBA8)
	var sw := src.get_width(); var sh := src.get_height()
	var x0 := sw; var y0 := sh; var x1 := -1; var y1 := -1
	for y in range(sh):
		for x in range(sw):
			if src.get_pixel(x, y).a >= 0.1:
				x0 = mini(x0, x); x1 = maxi(x1, x); y0 = mini(y0, y); y1 = maxi(y1, y)
	var cropped := src if x1 < x0 else src.get_region(Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1))
	var cw := cropped.get_width(); var ch := cropped.get_height()
	var sr := minf(1.0, minf(float(max_w) / float(maxi(1, cw)), float(max_h) / float(maxi(1, ch))))
	var dw := clampi(roundi(float(cw) * sr), 1, max_w); var dh := clampi(roundi(float(ch) * sr), 1, max_h)
	var resized := cropped.duplicate() as Image
	if dw != cw or dh != ch: resized.resize(dw, dh, Image.INTERPOLATE_NEAREST)
	if silhouette:
		for y in range(dh):
			for x in range(dw):
				var p := resized.get_pixel(x, y)
				if p.a >= 0.25: resized.set_pixel(x, y, Color(SILHOUETTE_COLOR.r, SILHOUETTE_COLOR.g, SILHOUETTE_COLOR.b, p.a))
	var tex := ImageTexture.create_from_image(resized); _icon_cache[ckey] = tex; return tex

static func clear_icon_cache() -> void: _icon_cache.clear()

func set_battle_ui_cache(cache_dir: String, no_rom: bool = false) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom; _ensure_nodes()
	if _audio != null: _audio.call("set_cache", _cache_dir, _no_rom)
	_refresh_chrome(); _refresh_all()

func _refresh_chrome() -> void:
	if not _nodes_built: return
	var wf := AssetDBRef.battle_ui_texture("hud/window_frame.png", _cache_dir, _no_rom)
	var ft: Texture2D = wf if wf != null else _get_test_frame_tex()
	_picker_frame.texture = ft; _tracker_frame.texture = ft
	var cb := AssetDBRef.battle_ui_texture("hud/caught_ball.png", _cache_dir, _no_rom)
	var bt: Texture2D = cb if cb != null else _get_test_ball_tex()
	for sn in _slot_nodes: (sn["ball"] as TextureRect).texture = bt
	_trk_ball.texture = bt

func set_area_data(area_id: String, species_entries: Array[Dictionary], time_band: String = "day", has_tall_grass: bool = true, chain: int = 0) -> void:
	_ensure_nodes()
	var prev_dex := get_selected_dex(); var same := (area_id == _area_id and not area_id.is_empty())
	_area_id = area_id; _time_band = time_band.strip_edges().to_lower()
	_has_tall_grass = has_tall_grass; _chain = maxi(0, chain); _entries.clear()
	for e in species_entries: _entries.append(e.duplicate(false))
	if _entries.is_empty():
		_selected_idx = 0; _page_idx = 0
	else:
		var kept := -1
		if same and prev_dex > 0:
			for i in range(_entries.size()):
				if int(_entries[i].get("dex", 0)) == prev_dex: kept = i; break
		_selected_idx = kept if kept >= 0 else clampi(_selected_idx if same else 0, 0, _entries.size() - 1)
		_page_idx = floori(float(_selected_idx) / float(SLOTS_PER_PAGE))
	_refresh_all()

func sync_search_state(snapshot: Dictionary, seen_caught_entry: Dictionary = {}) -> void:
	_ensure_nodes()
	_tracker_active = bool(snapshot.get("active", false))
	_chain = maxi(0, int(snapshot.get("chain", _chain)))
	if _tracker_active:
		_active_dex = int(snapshot.get("target_dex", 0)); _active_sl = maxi(0, int(snapshot.get("search_level", 0)))
		var hv: Variant = snapshot.get("hint", {})
		_active_hint_label = str((hv as Dictionary).get("label", "")) if hv is Dictionary else ""
		var found := seen_caught_entry
		if found.is_empty():
			for e in _entries:
				if int(e.get("dex", 0)) == _active_dex: found = e; break
		_active_caught = bool(found.get("caught", false))
		_active_seen = _active_caught or bool(found.get("seen", false))
	else:
		_active_dex = 0; _active_hint_label = ""
	_refresh_all(); _refresh_visibility()

func set_status_message(msg: String, is_error: bool = false) -> void:
	_ensure_nodes(); _status_message = sanitize_text(msg).strip_edges(); _status_is_error = is_error; _refresh_footer()

func clear_status_message() -> void:
	_status_message = ""; _status_is_error = false; _refresh_footer()

func set_tracker_suppressed(suppressed: bool) -> void:
	_tracker_suppressed = suppressed; _refresh_visibility()

func open_picker() -> void:
	_ensure_nodes()
	if _picker_open: _refresh_all(); return
	_picker_open = true
	if is_inside_tree() and get_viewport() != null and get_viewport().gui_get_focus_owner() != null:
		get_viewport().gui_get_focus_owner().release_focus()
	if not _has_tall_grass and _status_message.is_empty():
		_status_message = DexNavServiceRef.MSG_NO_TALL_GRASS; _status_is_error = true
	_refresh_all(); _refresh_visibility(); _play_sfx("menu_select"); picker_opened.emit()

func close_picker(silent: bool = false) -> void:
	if not _picker_open: return
	_picker_open = false; _status_message = ""; _status_is_error = false; _refresh_visibility()
	if not silent: _play_sfx("menu_cancel")
	picker_closed.emit()

func toggle_picker() -> bool:
	if _picker_open: close_picker(); return false
	open_picker(); return true

func _play_sfx(cue_name: String) -> void:
	if _audio != null and _audio.has_method("handle_cue"): _audio.call("handle_cue", cue_name)

func _refresh_visibility() -> void:
	if not _nodes_built: return
	_picker_root.visible = _picker_open
	_tracker_root.visible = (not _picker_open) and _tracker_active and (not _tracker_suppressed)
	visible = _picker_root.visible or _tracker_root.visible

func _species_label(dex: int, seen: bool, caught: bool) -> String:
	return "???" if (not seen and not caught) else TextTokensRef.resolve("{species:%d}" % dex, _cache_dir)

func _refresh_all() -> void:
	if not _nodes_built: return
	_refresh_picker(); _refresh_tracker()

func _refresh_picker() -> void:
	var band_txt := _time_band.to_upper() if not _time_band.is_empty() else "DAY"
	_set_label_tex(_hdr_left_tex, "header_left", "DEXNAV - %s" % band_txt, 86, INK_HEADER)
	_set_label_tex(_hdr_chain_tex, "header_chain", ("CH:%d" % _chain) if _chain > 0 else "", 42, INK_CHAIN, HORIZONTAL_ALIGNMENT_RIGHT)
	_set_label_tex(_hdr_page_tex, "header_page", "%d/%d" % [_page_idx + 1, get_page_count()] if not _entries.is_empty() else "0/0", 34, INK_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var base_idx := _page_idx * SLOTS_PER_PAGE; var has_e := not _entries.is_empty()
	_empty_tex.visible = not has_e
	if not has_e:
		_set_label_tex(_empty_tex, "empty", DexNavServiceRef.MSG_NO_TALL_GRASS if not _has_tall_grass else "No wild species in this area.", 160, INK_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	for i in range(SLOTS_PER_PAGE):
		var sn: Dictionary = _slot_nodes[i]; var eidx := base_idx + i
		(sn["holder"] as Control).visible = has_e
		if not has_e: continue
		var plate := sn["plate"] as TextureRect; var icon := sn["icon"] as TextureRect
		var ball := sn["ball"] as TextureRect; var hpip := sn["haunt_pip"] as ColorRect
		if eidx >= _entries.size():
			plate.texture = _get_plate_tex(SLOT_W, SLOT_H, PLATE_EMPTY, BORDER_EMPTY)
			icon.texture = null; ball.visible = false; hpip.visible = false; continue
		var e: Dictionary = _entries[eidx]; var dx := int(e.get("dex", 0))
		var is_sel := (eidx == _selected_idx); var is_act := (_tracker_active and dx == _active_dex)
		plate.texture = _get_plate_tex(SLOT_W, SLOT_H, PLATE_SELECT if is_sel else (PLATE_ACTIVE if is_act else PLATE_IDLE), BORDER_SELECT if is_sel else (BORDER_ACTIVE if is_act else BORDER_IDLE))
		icon.texture = _get_species_icon(dx, ICON_SLOT_W, ICON_SLOT_H, bool(e.get("is_silhouette", true)))
		ball.visible = bool(e.get("caught", false))
		var pt := str(e.get("pool", "regular")); hpip.visible = (pt == "haunted" or pt == "both")
	if has_e and _selected_idx >= 0 and _selected_idx < _entries.size():
		var sel: Dictionary = _entries[_selected_idx]; var sl := int(sel.get("search_level", 0))
		_set_label_tex(_info_name_tex, "info_name", _species_label(int(sel.get("dex", 0)), bool(sel.get("seen", false)), bool(sel.get("caught", false))), 92, INK_DARK)
		_info_stars_tex.texture = _get_stars_tex(DexNavServiceRef.compute_potential_stars(sl, _chain)); _info_stars_tex.visible = true
		_set_label_tex(_info_sl_tex, "info_sl", "SL:%d" % sl, 51, INK_HEADER, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_set_label_tex(_info_name_tex, "info_name", "---", 92, INK_MUTED); _info_stars_tex.visible = false
		_set_label_tex(_info_sl_tex, "info_sl", "SL:0", 51, INK_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_refresh_footer()

func _refresh_footer() -> void:
	if not _nodes_built: return
	if not _status_message.is_empty() and (not _entries.is_empty() or _status_message != _rendered_texts.get("empty", "")):
		_set_label_tex(_footer_tex, "footer", _status_message, 166, INK_ERROR if _status_is_error else INK_HINT)
	elif _entries.is_empty():
		_set_label_tex(_footer_tex, "footer", "N/X:CLOSE", 166, INK_MUTED)
	elif _tracker_active:
		_set_label_tex(_footer_tex, "footer", "SEARCH: %s  X:STOP" % (_active_hint_label if not _active_hint_label.is_empty() else "NEAR"), 166, INK_HINT)
	else:
		_set_label_tex(_footer_tex, "footer", "Z:SEARCH Q/E:PAGE X:CLOSE" if get_page_count() > 1 else "Z:SEARCH  X:CLOSE", 166, INK_MUTED)

func _refresh_tracker() -> void:
	if not _tracker_active or _active_dex <= 0: return
	_trk_icon.texture = _get_species_icon(_active_dex, ICON_TRACKER_W, ICON_TRACKER_H, not _active_seen and not _active_caught)
	_trk_ball.visible = _active_caught
	_set_label_tex(_trk_line1, "trk_name", _species_label(_active_dex, _active_seen, _active_caught), 68, INK_DARK)
	_set_label_tex(_trk_sl, "trk_sl", ("CH:%d" % _chain) if _chain > 0 else ("SL:%d" % _active_sl), 39, INK_CHAIN if _chain > 0 else INK_HEADER, HORIZONTAL_ALIGNMENT_RIGHT)
	_set_label_tex(_trk_line2, "trk_hint", "%s  X:STOP" % (_active_hint_label if not _active_hint_label.is_empty() else "NEAR"), 88, INK_HINT)
	_trk_stars.texture = _get_stars_tex(DexNavServiceRef.compute_potential_stars(_active_sl, _chain))

func _move_selection(delta: int) -> void:
	if _entries.is_empty(): return
	_selected_idx = posmod(_selected_idx + delta, _entries.size())
	_page_idx = floori(float(_selected_idx) / float(SLOTS_PER_PAGE))
	_status_message = ""; _status_is_error = false; _play_sfx("menu_move"); _refresh_picker()

func _step_page(delta: int) -> void:
	var pages := get_page_count()
	if pages <= 1 or _entries.is_empty(): return
	_page_idx = posmod(_page_idx + delta, pages)
	_selected_idx = mini(_entries.size() - 1, _page_idx * SLOTS_PER_PAGE + (_selected_idx % SLOTS_PER_PAGE))
	_status_message = ""; _status_is_error = false; _play_sfx("menu_move"); _refresh_picker()

func _confirm_selection() -> void:
	if _entries.is_empty():
		set_status_message(DexNavServiceRef.MSG_NO_TALL_GRASS, true); _play_sfx("menu_cancel"); return
	var dx := get_selected_dex()
	if dx > 0: _play_sfx("menu_select"); search_requested.emit(dx)

func _on_slot_hovered(slot_i: int) -> void:
	var eidx := _page_idx * SLOTS_PER_PAGE + slot_i
	if _picker_open and eidx >= 0 and eidx < _entries.size() and eidx != _selected_idx:
		_selected_idx = eidx; _status_message = ""; _status_is_error = false; _refresh_picker()

func _on_slot_clicked(slot_i: int) -> void:
	var eidx := _page_idx * SLOTS_PER_PAGE + slot_i
	if _picker_open and eidx >= 0 and eidx < _entries.size():
		_selected_idx = eidx; _refresh_picker(); _confirm_selection()

func _consume_input() -> void:
	if is_inside_tree() and get_viewport() != null: get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not visible: return
	var p := get_parent()
	if p is CanvasLayer and not (p as CanvasLayer).visible: return
	if not (event is InputEventKey): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed: return
	if _picker_open:
		match ke.keycode:
			KEY_LEFT, KEY_A: _move_selection(-1); _consume_input()
			KEY_RIGHT, KEY_D: _move_selection(1); _consume_input()
			KEY_UP, KEY_W: _move_selection(-GRID_COLS); _consume_input()
			KEY_DOWN, KEY_S: _move_selection(GRID_COLS); _consume_input()
			KEY_Q, KEY_PAGEUP:
				if not ke.echo: _step_page(-1)
				_consume_input()
			KEY_E, KEY_PAGEDOWN:
				if not ke.echo: _step_page(1)
				_consume_input()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
				if not ke.echo: _confirm_selection()
				_consume_input()
			KEY_N:
				if not ke.echo: close_picker()
				_consume_input()
			KEY_ESCAPE, KEY_X:
				if not ke.echo:
					if _tracker_active: cancel_requested.emit()
					close_picker()
				_consume_input()
	elif _tracker_active and not _tracker_suppressed and not ke.echo and (ke.keycode == KEY_ESCAPE or ke.keycode == KEY_X):
		_play_sfx("menu_cancel"); cancel_requested.emit(); _consume_input()

func is_picker_open() -> bool: return _picker_open
func is_tracker_visible() -> bool: return _tracker_root != null and _tracker_root.visible
func get_selected_index() -> int: return _selected_idx if not _entries.is_empty() else -1
func get_selected_dex() -> int: return int(_entries[_selected_idx].get("dex", 0)) if (_selected_idx >= 0 and _selected_idx < _entries.size()) else 0
func get_page_index() -> int: return _page_idx
func get_page_count() -> int: return maxi(1, ceili(float(_entries.size()) / float(SLOTS_PER_PAGE)))
func get_species_count() -> int: return _entries.size()
func get_status_message() -> String: return _status_message
func get_picker_screen_rect() -> Rect2: return Rect2(PICKER_POS, PICKER_SIZE * float(SCALE_FACTOR))
func get_tracker_screen_rect() -> Rect2: return Rect2(TRACKER_POS, TRACKER_SIZE * float(SCALE_FACTOR))
func get_rendered_texts() -> Dictionary: return _rendered_texts.duplicate(true)
func get_audio() -> Node: return _audio

func get_slot_screen_rect(slot_i: int) -> Rect2:
	if slot_i < 0 or slot_i >= SLOTS_PER_PAGE: return Rect2()
	var lp := Vector2(float(SLOT_X0 + (slot_i % GRID_COLS) * SLOT_STEP_X), float(SLOT_Y0 + floori(float(slot_i) / float(GRID_COLS)) * SLOT_STEP_Y))
	return Rect2(PICKER_POS + lp * float(SCALE_FACTOR), Vector2(float(SLOT_W), float(SLOT_H)) * float(SCALE_FACTOR))
