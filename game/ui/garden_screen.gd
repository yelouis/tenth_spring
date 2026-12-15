class_name GardenScreen
extends Control

## game/ui/garden_screen.gd — The Berry Garden (Item 191 / M253, Decisions 121 & 143).
## Look A: soil squares over Home dimmed to 40%, 1:1 Emerald bitmap font, PC Box dark panels.
## Owns keyboard while open (F137); cached StyleBoxFlat panels + synchronous child cleanup.

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BattleAudioRef := preload("res://ui/battle_audio.gd")
const ItemIconsRef := preload("res://ui/item_icons.gd")
const GardenServiceRef := preload("res://home/garden_service.gd")

signal closed()
signal anim_cue(cue_name: String, payload: Dictionary)

const MODE_BROWSE := "browse"; const MODE_PICKER := "picker"; const MODE_MESSAGE := "message"

const RECT_MAIN := Rect2(100, 28, 760, 584)
const PLOT_X0 := 120; const PLOT_Y0 := 66; const PLOT_SIZE := 168; const PLOT_PITCH := 184
const RECT_DETAIL := Rect2(120, 434, 720, 160)
const RECT_PICKER := Rect2(240, 110, 480, 420)
const RECT_MSG := Rect2(180, 452, 600, 112)
const PICKER_VISIBLE_ROWS := 9

const BTN_LABELS: Array[String] = ["WATER", "PLANT", "PICK", "CLOSE"]
const BTN_X0 := 226; const BTN_Y := 554; const BTN_W := 112; const BTN_H := 30; const BTN_PITCH := 132
const HINT_TEXT := "Arrows  choose a plot        Enter  act        X  close"

const FILL_DIM := Color(0.0, 0.0, 0.0, 0.60)
const FILL_PANEL := Color8(18, 22, 34, 255); const EDGE_PANEL := Color8(110, 120, 150, 255)
const FILL_BUTTON := Color8(44, 50, 68, 255); const EDGE_BUTTON := Color8(96, 106, 134, 255)
const FILL_HIGHLIGHT := Color8(70, 66, 60, 255); const EDGE_CURSOR := Color8(255, 115, 49, 255)
const FILL_SOIL := Color8(96, 70, 50, 255); const FILL_FURROW := Color8(74, 52, 36, 255)
const FILL_LABEL_BG := Color8(24, 28, 40, 230); const FILL_READY_BG := Color8(40, 104, 68, 255)
const RULE_COLOR := Color8(68, 76, 102, 255)

const INK_WHITE := Color8(255, 255, 255, 255); const SHADOW_DARK := Color8(40, 40, 56, 255)
const INK_MUTED := Color8(168, 172, 190, 255); const INK_DISABLED := Color8(102, 108, 128, 255)
const INK_WATER := Color8(112, 200, 255, 255); const INK_READY := Color8(152, 255, 184, 255)
const INK_ORANGE := Color8(255, 160, 88, 255)

var _db: Object = null; var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false
var _game_day_override: int = -1; var _game_day: int = 1
var _battle_audio: Node = null; var _owned_audio: Node = null

var _mode: String = MODE_BROWSE; var _plot_idx: int = 0
var _plots: Array[Dictionary] = []; var _bag_berries: Array[Dictionary] = []
var _picker_idx: int = 0; var _picker_scroll: int = 0
var _message_text: String = ""; var _last_message: String = ""; var _is_open: bool = false

var _canvas: Control = null; var _main_layer: Control = null; var _overlay_layer: Control = null
var _panel_styles: Dictionary = {}; var _sprout_tex: ImageTexture = null; var _drop_tex: ImageTexture = null
var _text_audit: Array[Dictionary] = []
var _plot_hits: Array[Dictionary] = []; var _btn_hits: Array[Dictionary] = []; var _picker_hits: Array[Dictionary] = []


static func open_overlay(host: Node, db: Object, underlying_view: Node = null, opts: Dictionary = {}) -> Control:
	if host == null: return null
	var existing := host.get_node_or_null("GardenOverlayLayer")
	if existing != null and is_instance_valid(existing):
		var sc := existing.get_node_or_null("GardenScreen") as Control
		if sc != null: return sc
	var layer := CanvasLayer.new()
	layer.name = "GardenOverlayLayer"; layer.layer = int(opts.get("layer", 58)); layer.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(layer)
	var self_scr := load("res://ui/garden_screen.gd") as GDScript
	var screen := self_scr.new() as Control
	screen.name = "GardenScreen"; screen.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(screen)

	var prev_mode := Node.PROCESS_MODE_INHERIT
	if underlying_view != null and is_instance_valid(underlying_view):
		prev_mode = underlying_view.process_mode; underlying_view.process_mode = Node.PROCESS_MODE_DISABLED
	if opts.has("battle_audio") and opts["battle_audio"] is Node: screen.set_battle_audio(opts["battle_audio"] as Node)

	screen.closed.connect(func():
		if is_instance_valid(layer): layer.queue_free()
		if underlying_view != null and is_instance_valid(underlying_view):
			underlying_view.process_mode = prev_mode
		var on_close: Variant = opts.get("on_closed", Callable())
		if on_close is Callable and (on_close as Callable).is_valid(): (on_close as Callable).call()
	, CONNECT_ONE_SHOT)

	screen.open_for_db(db, str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)), bool(opts.get("no_rom", false)), int(opts.get("game_day", -1)))
	return screen


func _ready() -> void:
	position = Vector2.ZERO; size = Vector2(960.0, 640.0)
	mouse_filter = Control.MOUSE_FILTER_STOP; focus_mode = Control.FOCUS_NONE
	_build_root_once(); _release_stale_focus()

func set_battle_audio(ba: Node) -> void: _battle_audio = ba

func _emit_sfx(cue_name: String) -> void:
	anim_cue.emit(cue_name, {"screen": "garden", "plot": _plot_idx, "mode": _mode})
	var ba := _battle_audio
	if ba == null:
		if _owned_audio == null:
			_owned_audio = BattleAudioRef.new(); _owned_audio.name = "GardenAudio"; add_child(_owned_audio)
		ba = _owned_audio
	if ba != null and is_instance_valid(ba) and ba.has_method("handle_cue"):
		ba.call("handle_cue", cue_name, {"screen": "garden"})

func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null: owner.release_focus()

func _build_root_once() -> void:
	if _canvas != null: return
	_canvas = Control.new()
	_canvas.name = "GardenCanvas"; _canvas.size = Vector2(960.0, 640.0)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE; _canvas.focus_mode = Control.FOCUS_NONE
	add_child(_canvas)
	var dim := ColorRect.new()
	dim.name = "DimBackdrop"; dim.size = Vector2(960.0, 640.0); dim.color = FILL_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE; _canvas.add_child(dim)
	_main_layer = _make_layer("MainLayer"); _overlay_layer = _make_layer("OverlayLayer")

func _make_layer(nm: String) -> Control:
	var c := Control.new()
	c.name = nm; c.size = Vector2(960.0, 640.0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.focus_mode = Control.FOCUS_NONE
	_canvas.add_child(c); return c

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

func _add_tex(parent: Control, rect: Rect2, tex: Texture2D, alpha: float = 1.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.position = rect.position; tr.size = rect.size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.modulate = Color(1.0, 1.0, 1.0, alpha); tr.texture = tex
	parent.add_child(tr); return tr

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

func _get_sprout_tex() -> ImageTexture:
	if _sprout_tex != null: return _sprout_tex
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	var dark := Color8(32, 76, 36, 255); var leaf := Color8(92, 196, 84, 255); var hi := Color8(164, 236, 128, 255)
	var stem := Color8(64, 148, 60, 255); var mound := Color8(64, 44, 30, 255)
	for x in range(4, 12): img.set_pixel(x, 14, mound); img.set_pixel(x, 13, mound)
	for x in range(5, 11): img.set_pixel(x, 12, mound)
	for y in range(7, 13): img.set_pixel(7, y, dark); img.set_pixel(8, y, stem)
	for pt in [[3,6,dark],[4,5,dark],[5,5,dark],[6,6,dark],[4,6,hi],[5,6,leaf],[4,7,leaf],[5,7,leaf],[6,7,dark],[3,7,dark],
		[9,6,dark],[10,5,dark],[11,5,dark],[12,6,dark],[10,6,leaf],[11,6,hi],[9,7,dark],[10,7,leaf],[11,7,leaf],[12,7,dark]]:
		img.set_pixel(int(pt[0]), int(pt[1]), pt[2] as Color)
	_sprout_tex = ImageTexture.create_from_image(img); return _sprout_tex

func _get_drop_tex() -> ImageTexture:
	if _drop_tex != null: return _drop_tex
	var img := Image.create(10, 12, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	var out_c := Color8(24, 72, 136, 255); var fill_c := Color8(80, 184, 248, 255); var hi_c := Color8(184, 236, 255, 255)
	var shape: Array[String] = [
		"....oo....", "...oFFo...", "...oFFo...", "..oFHFo...", "..oHFFo...", ".oHFFFFo..",
		".oFFFFFo..", ".oFFFFFo..", ".oFFFFFo..", "..oFFFo...", "...ooo....", "..........",
	]
	for y in range(12):
		for x in range(10):
			var ch := shape[y].substr(x, 1)
			if ch == "o": img.set_pixel(x, y, out_c)
			elif ch == "F": img.set_pixel(x, y, fill_c)
			elif ch == "H": img.set_pixel(x, y, hi_c)
	_drop_tex = ImageTexture.create_from_image(img); return _drop_tex

func open_for_db(db: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false, game_day: int = -1) -> void:
	_db = db; _cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom; _game_day_override = game_day
	_build_root_once(); _release_stale_focus()
	_plot_idx = 0; _picker_idx = 0; _picker_scroll = 0; _mode = MODE_BROWSE
	_message_text = ""; _last_message = ""; _is_open = true; visible = true
	_reload_state(); _render_all(); _emit_sfx("menu_confirm")

func close() -> void:
	if not _is_open: return
	_is_open = false; visible = false; _emit_sfx("menu_cancel"); closed.emit()

func is_garden_open() -> bool: return _is_open
func get_mode() -> String: return _mode
func get_selected_plot_index() -> int: return _plot_idx
func get_game_day() -> int: return _game_day
func get_last_message() -> String: return _last_message
func get_picker_index() -> int: return _picker_idx
func get_bag_berries() -> Array[Dictionary]: return _bag_berries.duplicate(true)
func get_text_audit() -> Array[Dictionary]: return _text_audit.duplicate(true)

func get_selected_plot() -> Dictionary:
	return (_plots[_plot_idx] as Dictionary).duplicate(true) if (_plot_idx >= 0 and _plot_idx < _plots.size()) else {}

func get_overflow_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in _text_audit:
		if bool(e.get("overflow_w", false)) or bool(e.get("overflow_h", false)): out.append(e)
	return out

func select_plot(idx: int) -> void:
	_plot_idx = clampi(idx, 0, GardenServiceRef.PLOT_COUNT - 1); _render_all()

func is_action_enabled(action: String) -> bool:
	var ps := get_selected_plot()
	match action:
		"WATER": return bool(ps.get("can_water", false))
		"PLANT": return str(ps.get("state", "empty")) == "empty" and not _bag_berries.is_empty()
		"PICK": return bool(ps.get("can_pick", false))
		"CLOSE": return true
	return false

func _reload_state() -> void:
	_game_day = _game_day_override if _game_day_override > 0 else GardenServiceRef.current_game_day(_db)
	_plots = GardenServiceRef.get_all_plot_states(_db, _game_day)
	_bag_berries = GardenServiceRef.get_bag_berries(_db)
	_picker_idx = clampi(_picker_idx, 0, maxi(0, _bag_berries.size() - 1))

func _show_message(msg: String) -> void:
	_message_text = TextTokensRef.resolve(msg, _cache_dir); _last_message = _message_text
	_mode = MODE_MESSAGE; _reload_state(); _render_all()

func _run_action(action: String) -> void:
	if action == "CLOSE": close(); return
	if not is_action_enabled(action): _emit_sfx("menu_cancel"); return
	if action == "PLANT":
		_picker_idx = 0; _picker_scroll = 0; _mode = MODE_PICKER; _emit_sfx("menu_confirm"); _render_all()
	elif action == "WATER":
		var wres := GardenServiceRef.water(_db, _plot_idx, _game_day)
		if bool(wres.get("ok", false)): _emit_sfx("menu_confirm"); _show_message(str(wres["message"]))
		else: _emit_sfx("menu_cancel")
	elif action == "PICK":
		var pres := GardenServiceRef.pick(_db, _plot_idx, _game_day, _cache_dir)
		if bool(pres.get("ok", false)): _emit_sfx("menu_confirm"); _show_message(str(pres["message"]))
		else: _emit_sfx("menu_cancel")

func _activate_plot_default_action() -> void:
	var ps := get_selected_plot(); var st := str(ps.get("state", "empty"))
	if st == "empty": _run_action("PLANT")
	elif st == "ready": _run_action("PICK")
	elif bool(ps.get("can_water", false)): _run_action("WATER")
	else: _emit_sfx("menu_cancel")

func _confirm_picker_plant() -> void:
	if _picker_idx < 0 or _picker_idx >= _bag_berries.size(): _emit_sfx("menu_cancel"); return
	var bid := int((_bag_berries[_picker_idx] as Dictionary).get("item_id", 0))
	var res := GardenServiceRef.plant(_db, _plot_idx, bid, _game_day, _cache_dir)
	if bool(res.get("ok", false)): _emit_sfx("menu_confirm"); _show_message(str(res["message"]))
	else: _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _render_all()

static func format_plot_title(ps: Dictionary) -> String:
	var st := str(ps.get("state", "empty")); var bid := int(ps.get("berry_item_id", 0))
	if st == "empty" or bid <= 0: return "Empty plot"
	if st == "ready": return "{item:%d}  -  ready to pick" % bid
	var dl := int(ps.get("days_left", 1))
	return ("{item:%d}  -  ready tomorrow" % bid) if dl == 1 else ("{item:%d}  -  ready in %d days" % [bid, dl])

static func format_plot_body(ps: Dictionary) -> String:
	var st := str(ps.get("state", "empty"))
	if st == "empty":
		return "Plant a berry from your bag. It's ready in 2 days, or 3 for a rare one, and gives 2, plus 1 for each day you water it."
	var w := int(ps.get("water_count", 0)); var g := int(ps.get("growth_days_required", 2))
	if st == "ready":
		return "Ready: it gives %d. Berries never wither, so there's no rush to pick them." % (2 + w)
	if bool(ps.get("watered_today", false)):
		return "Watered %d of %d days: it will give %d. Berries never wither, so there's no rush to pick them." % [w, g, 2 + w]
	if w == 0:
		return "Not watered yet: it will give 2. Water it today and it gives 3. Berries never wither, so there's no rush to pick them."
	return "Watered %d of %d days so far: it will give %d. Water it today and it gives %d. Berries never wither, so there's no rush to pick them." % [w, g, 2 + w, 3 + w]

static func format_plot_badge(ps: Dictionary) -> String:
	var st := str(ps.get("state", "empty"))
	if st == "empty": return "EMPTY"
	if st == "ready": return "READY - %d" % int(ps.get("yield_qty", 2))
	var dl := int(ps.get("days_left", 1))
	return "1 DAY LEFT" if dl == 1 else ("%d DAYS LEFT" % dl)

func _render_all() -> void:
	_text_audit.clear(); _plot_hits.clear(); _btn_hits.clear(); _picker_hits.clear()
	_clear_children(_main_layer); _clear_children(_overlay_layer)
	_render_main_panel()
	if _mode == MODE_PICKER: _render_picker()
	elif _mode == MODE_MESSAGE: _render_message()

func _render_main_panel() -> void:
	_add_panel(_main_layer, RECT_MAIN, FILL_PANEL, EDGE_PANEL, 2)
	var planted_n := 0
	for p in _plots:
		if str(p.get("state", "empty")) != "empty": planted_n += 1
	_add_text(_main_layer, "garden:title", Rect2(120, 40, 260, 18), "BERRY GARDEN", INK_WHITE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
	_add_text(_main_layer, "garden:status", Rect2(400, 42, 440, 14), "Day %d - %d of 8 plots planted" % [_game_day, planted_n], INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_RIGHT, false)

	for i in range(GardenServiceRef.PLOT_COUNT):
		var col := i % 4; var row := i / 4
		var px := PLOT_X0 + col * PLOT_PITCH; var py := PLOT_Y0 + row * PLOT_PITCH
		var pr := Rect2(px, py, PLOT_SIZE, PLOT_SIZE); var is_sel := (i == _plot_idx)
		_add_panel(_main_layer, pr, FILL_SOIL, EDGE_CURSOR if is_sel else EDGE_BUTTON, 2 if is_sel else 1)
		_plot_hits.append({"rect": pr, "plot_idx": i})
		for fy in [34, 58, 82, 106, 128]:
			_add_rect(_main_layer, Rect2(px + 6, py + fy, PLOT_SIZE - 12, 2), FILL_FURROW)
		var ps: Dictionary = _plots[i] if i < _plots.size() else {}
		var st := str(ps.get("state", "empty")); var bid := int(ps.get("berry_item_id", 0))
		if st == "planted":
			_add_tex(_main_layer, Rect2(px + 60, py + 44, 48, 48), _get_sprout_tex(), 1.0)
		elif (st == "growing" or st == "ready") and bid > 0:
			var btex := ItemIconsRef.icon_for(bid, _cache_dir, _no_rom)
			if btex != null:
				var ts := btex.get_size(); var sw := mini(96, int(ts.x) * 3); var sh := mini(96, int(ts.y) * 3)
				_add_tex(_main_layer, Rect2(px + (PLOT_SIZE - sw) / 2, py + 24 + (108 - sh) / 2, sw, sh), btex, 1.0 if st == "ready" else 0.45)
		if bool(ps.get("watered_today", false)):
			_add_tex(_main_layer, Rect2(px + 8, py + 8, 10, 12), _get_drop_tex(), 1.0)
			_add_text(_main_layer, "plot:%d:watered" % i, Rect2(px + 22, py + 9, 96, 12), "WATERED", INK_WATER, "small", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
		var badge_r := Rect2(px + 6, py + 140, 156, 22)
		var is_ready := (st == "ready")
		_add_panel(_main_layer, badge_r, FILL_READY_BG if is_ready else FILL_LABEL_BG, EDGE_PANEL, 1)
		_add_text(_main_layer, "plot:%d:badge" % i, Rect2(badge_r.position.x + 4, badge_r.position.y + 5, badge_r.size.x - 8, 14), format_plot_badge(ps), INK_READY if is_ready else (INK_MUTED if st == "empty" else INK_WHITE), "small", 0, HORIZONTAL_ALIGNMENT_CENTER, false)

	# Details panel (120, 434, 720, 160)
	_add_panel(_main_layer, RECT_DETAIL, FILL_PANEL, EDGE_BUTTON, 1)
	var cur := get_selected_plot()
	_add_text(_main_layer, "detail:title", Rect2(134, 444, 692, 18), format_plot_title(cur), INK_WHITE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
	_add_text(_main_layer, "detail:body", Rect2(134, 468, 692, 76), format_plot_body(cur), INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)

	var default_act := "PLANT" if str(cur.get("state", "empty")) == "empty" else ("PICK" if str(cur.get("state", "empty")) == "ready" else ("WATER" if bool(cur.get("can_water", false)) else ""))
	for bi in range(BTN_LABELS.size()):
		var act := BTN_LABELS[bi]; var enabled := is_action_enabled(act); var is_def := (act == default_act and enabled)
		var br := Rect2(BTN_X0 + bi * BTN_PITCH, BTN_Y, BTN_W, BTN_H)
		_add_panel(_main_layer, br, FILL_HIGHLIGHT if is_def else FILL_BUTTON, EDGE_CURSOR if is_def else EDGE_BUTTON, 2 if is_def else 1)
		_add_text(_main_layer, "btn:%s" % act, Rect2(br.position.x + 6, br.position.y + 7, br.size.x - 12, 16), act, INK_WHITE if enabled else INK_DISABLED, "normal", 0, HORIZONTAL_ALIGNMENT_CENTER, false)
		_btn_hits.append({"rect": br, "action": act, "enabled": enabled})

	_add_text(_main_layer, "garden:hint", Rect2(120, 597, 720, 14), HINT_TEXT, INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_CENTER, false)

func _render_picker() -> void:
	_add_panel(_overlay_layer, RECT_PICKER, FILL_PANEL, EDGE_CURSOR, 2)
	var px := int(RECT_PICKER.position.x) + 12; var py := int(RECT_PICKER.position.y) + 12
	var pw := int(RECT_PICKER.size.x) - 24
	_add_text(_overlay_layer, "picker:hdr", Rect2(px, py, pw, 18), "Plant which berry?", INK_ORANGE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
	_add_rect(_overlay_layer, Rect2(px, py + 24, pw, 1), RULE_COLOR)
	var cnt := _bag_berries.size()
	if _picker_idx < _picker_scroll: _picker_scroll = _picker_idx
	elif _picker_idx >= _picker_scroll + PICKER_VISIBLE_ROWS: _picker_scroll = _picker_idx - PICKER_VISIBLE_ROWS + 1
	_picker_scroll = clampi(_picker_scroll, 0, maxi(0, cnt - PICKER_VISIBLE_ROWS))
	for i in range(_picker_scroll, mini(cnt, _picker_scroll + PICKER_VISIBLE_ROWS)):
		var b: Dictionary = _bag_berries[i]; var bid := int(b["item_id"]); var qty := int(b["qty"])
		var ry := py + 32 + (i - _picker_scroll) * 36; var rr := Rect2(px, ry, pw, 32); var is_sel := (i == _picker_idx)
		_add_panel(_overlay_layer, rr, FILL_HIGHLIGHT if is_sel else FILL_BUTTON, EDGE_CURSOR if is_sel else EDGE_BUTTON, 2 if is_sel else 1)
		_picker_hits.append({"rect": rr, "idx": i})
		var tex := ItemIconsRef.icon_for(bid, _cache_dir, _no_rom)
		if tex != null:
			var ts := tex.get_size(); var iw := mini(24, int(ts.x)); var ih := mini(24, int(ts.y))
			_add_tex(_overlay_layer, Rect2(px + 8 + (24 - iw) / 2, ry + (32 - ih) / 2, iw, ih), tex, 1.0)
		_add_text(_overlay_layer, "picker:%d:name" % i, Rect2(px + 40, ry + 8, pw - 164, 16), "{item:%d}" % bid, INK_WHITE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
		_add_text(_overlay_layer, "picker:%d:days" % i, Rect2(px + pw - 120, ry + 9, 52, 14), "%d days" % GardenServiceRef.growth_days(bid), INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_RIGHT, false)
		_add_text(_overlay_layer, "picker:%d:qty" % i, Rect2(px + pw - 64, ry + 9, 54, 14), "x %d" % qty, INK_WHITE if is_sel else INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_RIGHT, false)
	_add_text(_overlay_layer, "picker:hint", Rect2(px, int(RECT_PICKER.end.y) - 22, pw, 14), "Up / Down  choose        Enter  plant        X  cancel", INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_CENTER, false)

func _render_message() -> void:
	_add_panel(_overlay_layer, RECT_MSG, FILL_PANEL, EDGE_CURSOR, 2)
	_add_text(_overlay_layer, "msg:body", Rect2(RECT_MSG.position.x + 16, RECT_MSG.position.y + 18, RECT_MSG.size.x - 32, 64), _message_text, INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)
	_add_text(_overlay_layer, "msg:cont", Rect2(RECT_MSG.end.x - 112, RECT_MSG.end.y - 22, 96, 14), "Enter / X", INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_RIGHT, false)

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
		if confirm or cancel: _mode = MODE_BROWSE; _message_text = ""; _emit_sfx("menu_confirm"); _render_all()
		return
	if _mode == MODE_PICKER:
		var cnt := _bag_berries.size()
		if kc in [KEY_UP, KEY_W] and cnt > 0: _picker_idx = posmod(_picker_idx - 1, cnt); _emit_sfx("menu_move"); _render_all()
		elif kc in [KEY_DOWN, KEY_S] and cnt > 0: _picker_idx = posmod(_picker_idx + 1, cnt); _emit_sfx("menu_move"); _render_all()
		elif confirm and cnt > 0: _confirm_picker_plant()
		elif cancel: _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _render_all()
		return
	if cancel: close(); return
	var col := _plot_idx % 4; var row := _plot_idx / 4
	if kc in [KEY_LEFT, KEY_A]: _plot_idx = row * 4 + posmod(col - 1, 4); _emit_sfx("menu_move"); _render_all()
	elif kc in [KEY_RIGHT, KEY_D]: _plot_idx = row * 4 + posmod(col + 1, 4); _emit_sfx("menu_move"); _render_all()
	elif kc in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]: _plot_idx = (1 - row) * 4 + col; _emit_sfx("menu_move"); _render_all()
	elif confirm: _activate_plot_default_action()

func _handle_click(pos: Vector2) -> void:
	if _mode == MODE_MESSAGE:
		if RECT_MSG.has_point(pos): _mode = MODE_BROWSE; _message_text = ""; _emit_sfx("menu_confirm"); _render_all()
		return
	if _mode == MODE_PICKER:
		for h in _picker_hits:
			if (h["rect"] as Rect2).has_point(pos):
				var idx := int(h["idx"])
				if idx == _picker_idx: _confirm_picker_plant()
				else: _picker_idx = idx; _emit_sfx("menu_move"); _render_all()
				return
		return
	for bh in _btn_hits:
		if (bh["rect"] as Rect2).has_point(pos):
			if bool(bh.get("enabled", false)): _run_action(str(bh["action"]))
			return
	for ph in _plot_hits:
		if (ph["rect"] as Rect2).has_point(pos):
			var idx := int(ph["plot_idx"])
			if idx != _plot_idx: _plot_idx = idx; _emit_sfx("menu_move"); _render_all()
			return
