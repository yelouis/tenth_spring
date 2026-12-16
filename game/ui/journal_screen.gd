class_name JournalScreen
extends Control

## game/ui/journal_screen.gd — The Walker's Journal (Item 189 / M251, Decision 143).
## Look A: 960x640 dark panels with five tabs, 1:1 Emerald bitmap letters, PC Box palette.
## Read-only view over JournalService.get_full_snapshot(db, place_id, cache_dir); owns keyboard (F137).

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BattleAudioRef := preload("res://ui/battle_audio.gd")
const JournalServiceRef := preload("res://quests/journal_service.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const InteriorMapRef := preload("res://world/interior/interior_map.gd")
const InteriorClearServiceRef := preload("res://explore/interior_clear_service.gd")

signal closed()
signal tab_changed(tab_index: int, tab_id: String)
signal anim_cue(cue_name: String, payload: Dictionary)

const TABS: Array[Dictionary] = [
	{"id": "quests", "label": "QUESTS"},
	{"id": "ledger", "label": "LEDGER"},
	{"id": "calder_logs", "label": "CALDER LOGS"},
	{"id": "postcards", "label": "POSTCARDS"},
	{"id": "intel", "label": "INTEL"},
]
const TAB_WIDTHS: Array[int] = [183, 182, 183, 182, 182] # 5 tabs, 8px apart across (8,8)..(952,36)
const TAB_Y := 8; const TAB_H := 28; const TAB_GAP := 8

const RECT_LIST_PANEL := Rect2(8, 44, 420, 552)
const RECT_DETAIL_PANEL := Rect2(436, 44, 516, 552)
const RECT_HINT_BAR := Rect2(8, 604, 944, 28)

const ROW_W := 404; const ROW_H := 36; const ROW_GAP := 4
const PILL_W := 56; const PILL_H := 16
const DETAIL_PAD_X := 16; const DETAIL_W := 484 # 516 - 2*16 = 484px exact (§3a)
const OBJECTIVE_MAX_H := 52 # 3 wrapped rows max (real max objective = 2 rows = 31px; catches any 400-char R2)

const HINT_TEXT := "Q / E  tabs        Up / Down  choose        J or X  close"
const EMPTY_TAB_TEXT := "Nothing written here yet."

# PC Box dark-panel palette (design_art_direction.md §3a)
const FILL_BG := Color8(24, 28, 40, 255)
const FILL_BG_STRIPE := Color8(28, 32, 46, 255)
const FILL_PANEL := Color8(18, 22, 34, 255)
const EDGE_PANEL := Color8(110, 120, 150, 255)
const FILL_BUTTON := Color8(44, 50, 68, 255)
const EDGE_BUTTON := Color8(96, 106, 134, 255)
const FILL_HIGHLIGHT := Color8(70, 66, 60, 255)
const EDGE_CURSOR := Color8(255, 115, 49, 255)
const RULE_COLOR := Color8(68, 76, 102, 255)

const PILL_DONE := Color8(56, 120, 80, 255)
const PILL_ACTIVE := Color8(176, 96, 40, 255)
const PILL_NEW := Color8(76, 84, 110, 255)

const INK_WHITE := Color8(255, 255, 255, 255)
const SHADOW_DARK := Color8(40, 40, 56, 255)
const INK_MUTED := Color8(168, 172, 190, 255)
const INK_YELLOW := Color8(248, 224, 56, 255)
const INK_GREEN := Color8(112, 248, 168, 255)

const QUEST_SECTIONS: Array[Dictionary] = [
	{"kind": "main", "label": "MAIN QUESTS"},
	{"kind": "truth", "label": "TRUTH QUEST"},
	{"kind": "key_item", "label": "KEY ITEM"},
	{"kind": "side", "label": "SIDE QUESTS"},
]

var _db: Object = null
var _place_id: String = ""
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _no_rom: bool = false
var _battle_audio: Node = null
var _owned_audio: Node = null

var _tab_idx: int = 0
var _sel_by_tab: Array[int] = [0, 0, 0, 0, 0]
var _scroll_by_tab: Array[int] = [0, 0, 0, 0, 0]
var _snapshot: Dictionary = {}
var _tab_entries: Array = [[], [], [], [], []] # selectable entries per tab
var _quest_list_blocks: Array[Dictionary] = [] # section headers + quest items for QUESTS tab
var _tab_rects: Array[Rect2] = []
var _visible_row_hits: Array[Dictionary] = [] # [{rect, entry_idx}] for mouse click
var _text_audit: Array[Dictionary] = []
var _panel_styles: Dictionary = {}

var _canvas: Control = null
var _bg_tex: TextureRect = null
var _tabs_layer: Control = null
var _list_layer: Control = null
var _detail_layer: Control = null
var _hint_layer: Control = null
var _is_open: bool = false


static func open_overlay(host: Node, db: Object, place_id: String, underlying_view: Node = null, opts: Dictionary = {}) -> Control:
	if host == null:
		return null
	var existing := host.get_node_or_null("JournalOverlayLayer")
	if existing != null and is_instance_valid(existing):
		var sc := existing.get_node_or_null("JournalScreen") as Control
		if sc != null:
			return sc
	var layer := CanvasLayer.new()
	layer.name = "JournalOverlayLayer"
	layer.layer = int(opts.get("layer", 56))
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(layer)

	var self_scr := load("res://ui/journal_screen.gd") as GDScript
	var screen := self_scr.new() as Control
	screen.name = "JournalScreen"
	screen.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(screen)

	var prev_mode := Node.PROCESS_MODE_INHERIT
	var clock_was_running := false
	var wc: Object = null
	if underlying_view != null and is_instance_valid(underlying_view):
		var pw: Variant = underlying_view.get("_player_walker")
		if pw is Object and (pw as Object).has_method("clear_movement_input_state"):
			(pw as Object).call("clear_movement_input_state")
		if pw is Object:
			(pw as Object).set("input_enabled", false)
		var wc_v: Variant = underlying_view.get("_world_clock")
		if wc_v is Object and (wc_v as Object).has_method("set_running"):
			wc = wc_v as Object
			clock_was_running = bool(wc.call("is_running")) if wc.has_method("is_running") else false
			wc.call("set_running", false)
		if underlying_view.has_method("set_overlays_visible"):
			underlying_view.call("set_overlays_visible", false)
		prev_mode = underlying_view.process_mode
		underlying_view.process_mode = Node.PROCESS_MODE_DISABLED

	if opts.has("battle_audio") and opts["battle_audio"] is Node:
		screen.set_battle_audio(opts["battle_audio"] as Node)

	screen.closed.connect(func():
		if is_instance_valid(layer):
			layer.queue_free()
		if underlying_view != null and is_instance_valid(underlying_view):
			if underlying_view.has_method("set_overlays_visible"):
				underlying_view.call("set_overlays_visible", true)
			underlying_view.process_mode = prev_mode
			if wc != null and is_instance_valid(wc) and clock_was_running:
				wc.call("set_running", true)
			var pw2: Variant = underlying_view.get("_player_walker")
			if pw2 is Object and (pw2 as Object).has_method("clear_movement_input_state"):
				(pw2 as Object).call("clear_movement_input_state")
			if underlying_view.has_method("_sync_modal_input_lock"):
				underlying_view.call("_sync_modal_input_lock")
			elif pw2 is Object:
				(pw2 as Object).set("input_enabled", true)
		var on_close: Variant = opts.get("on_closed", Callable())
		if on_close is Callable and (on_close as Callable).is_valid():
			(on_close as Callable).call()
	, CONNECT_ONE_SHOT)

	screen.open_for_db(
		db,
		place_id,
		str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)),
		bool(opts.get("no_rom", false))
	)
	return screen


func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(960.0, 640.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_build_root_once()
	_release_stale_focus()


func set_battle_audio(ba: Node) -> void:
	_battle_audio = ba


func _emit_sfx(cue_name: String) -> void:
	anim_cue.emit(cue_name, {"screen": "journal", "tab": get_active_tab_id()})
	var ba := _battle_audio
	if ba == null:
		if _owned_audio == null:
			_owned_audio = BattleAudioRef.new()
			_owned_audio.name = "JournalAudio"
			add_child(_owned_audio)
		ba = _owned_audio
	if ba != null and is_instance_valid(ba):
		if ba.has_method("set_cache"):
			ba.call("set_cache", _cache_dir, _no_rom)
		if ba.has_method("handle_cue"):
			ba.call("handle_cue", cue_name, {"screen": "journal"})


func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null:
			owner.release_focus()


func _build_root_once() -> void:
	if _canvas != null:
		return
	_canvas = Control.new()
	_canvas.name = "JournalCanvas"
	_canvas.position = Vector2.ZERO
	_canvas.size = Vector2(960.0, 640.0)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.focus_mode = Control.FOCUS_NONE
	add_child(_canvas)

	_bg_tex = TextureRect.new()
	_bg_tex.name = "Backdrop"
	_bg_tex.position = Vector2.ZERO
	_bg_tex.size = Vector2(960.0, 640.0)
	_bg_tex.stretch_mode = TextureRect.STRETCH_TILE
	_bg_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_tex.texture = _build_striped_bg_texture()
	_canvas.add_child(_bg_tex)

	_tabs_layer = _make_layer("TabsLayer")
	_list_layer = _make_layer("ListLayer")
	_detail_layer = _make_layer("DetailLayer")
	_hint_layer = _make_layer("HintLayer")
	_tab_rects.clear()
	var tx := 8
	for w in TAB_WIDTHS:
		_tab_rects.append(Rect2(tx, TAB_Y, w, TAB_H))
		tx += w + TAB_GAP


func _make_layer(nm: String) -> Control:
	var c := Control.new()
	c.name = nm
	c.position = Vector2.ZERO
	c.size = Vector2(960.0, 640.0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.focus_mode = Control.FOCUS_NONE
	_canvas.add_child(c)
	return c


static func _build_striped_bg_texture() -> ImageTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(FILL_BG)
	img.fill_rect(Rect2i(0, 0, 8, 4), FILL_BG_STRIPE)
	return ImageTexture.create_from_image(img)


func _get_panel_style(fill: Color, edge: Color, border_w: int = 1) -> StyleBoxFlat:
	var key := "%s|%s|%d" % [fill.to_html(true), edge.to_html(true), border_w]
	if _panel_styles.has(key):
		return _panel_styles[key] as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(maxi(1, border_w))
	sb.set_corner_radius_all(1)
	sb.anti_aliasing = false
	_panel_styles[key] = sb
	return sb


func _add_panel(parent: Control, rect: Rect2, fill: Color, edge: Color, border_w: int = 1) -> Panel:
	var pnl := Panel.new()
	pnl.position = rect.position
	pnl.size = rect.size
	pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pnl.focus_mode = Control.FOCUS_NONE
	pnl.add_theme_stylebox_override("panel", _get_panel_style(fill, edge, border_w))
	parent.add_child(pnl)
	return pnl


func _add_rule(parent: Control, x: int, y: int, w: int) -> void:
	var cr := ColorRect.new()
	cr.position = Vector2(x, y)
	cr.size = Vector2(w, 1)
	cr.color = RULE_COLOR
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(cr)


func _line_height_for(style: String, explicit_lh: int = 0) -> int:
	if explicit_lh > 0:
		return explicit_lh
	var has_rom := EmeraldFontRef.has_rom_font(_cache_dir, _no_rom)
	return ((12 if style == "small" else 15) + 1) if has_rom else 11


func _add_text(parent: Control, source: String, rect: Rect2, raw_text: String, fg: Color = INK_WHITE, style: String = "normal", line_height: int = 0, align: int = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = true) -> int:
	var text := TextTokensRef.resolve(raw_text, _cache_dir)
	var box_w := maxi(1, int(rect.size.x))
	var box_h := int(rect.size.y)
	var lh := _line_height_for(style, line_height)
	var lines: Array[String] = []
	if wrap:
		lines = EmeraldFontRef.wrap_lines(text, box_w, style, _cache_dir, _no_rom)
	else:
		lines.append(text)
	var max_w := 0
	for ln in lines:
		max_w = maxi(max_w, EmeraldFontRef.measure_text(ln, style, _cache_dir, _no_rom))
	var cell_h := ((12 if style == "small" else 15) if EmeraldFontRef.has_rom_font(_cache_dir, _no_rom) else 10)
	var measured_h := maxi(cell_h, (lines.size() - 1) * lh + cell_h)
	var ov_w := max_w > box_w
	var ov_h := (box_h > 0 and measured_h > box_h)
	if parent == _detail_layer and int(rect.position.y) + measured_h > int(RECT_DETAIL_PANEL.end.y) - 6:
		ov_h = true
	elif parent == _list_layer and int(rect.position.y) + measured_h > int(RECT_LIST_PANEL.end.y) - 4:
		ov_h = true
	_text_audit.append({
		"source": source,
		"text": text,
		"style": style,
		"box_w": box_w,
		"box_h": box_h,
		"measured_w": max_w,
		"measured_h": measured_h,
		"line_count": lines.size(),
		"overflow_w": ov_w,
		"overflow_h": ov_h,
	})
	var tr := TextureRect.new()
	tr.position = rect.position
	tr.stretch_mode = TextureRect.STRETCH_KEEP
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = EmeraldFontRef.render_text_texture(
		text, fg, SHADOW_DARK, style, box_w if wrap else 0, lh, align, _cache_dir, _no_rom
	)
	if not wrap and align == HORIZONTAL_ALIGNMENT_RIGHT:
		tr.position.x = rect.position.x + float(maxi(0, box_w - max_w))
	elif not wrap and align == HORIZONTAL_ALIGNMENT_CENTER:
		tr.position.x = rect.position.x + float(maxi(0, (box_w - max_w) / 2))
	parent.add_child(tr)
	return lines.size() * lh


func open_for_db(db: Object, place_id: String, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> void:
	_build_root_once()
	_db = db
	_place_id = place_id.strip_edges()
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom
	_tab_idx = 0
	_sel_by_tab = [0, 0, 0, 0, 0]
	_scroll_by_tab = [0, 0, 0, 0, 0]
	_is_open = true
	visible = true
	_release_stale_focus()
	reload_from_db()


func close_journal() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	_emit_sfx("menu_cancel")
	closed.emit()


func is_journal_open() -> bool:
	return _is_open


func get_active_tab_index() -> int:
	return _tab_idx


func get_active_tab_id() -> String:
	return str((TABS[_tab_idx] as Dictionary).get("id", "quests"))


func get_selected_index() -> int:
	return _sel_by_tab[_tab_idx]


func get_tab_entry_count(tab_index: int = -1) -> int:
	var ti := _tab_idx if tab_index < 0 else clampi(tab_index, 0, TABS.size() - 1)
	return (_tab_entries[ti] as Array).size()


func get_visible_quests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for q_v in (_tab_entries[0] as Array):
		if q_v is Dictionary:
			out.append(q_v as Dictionary)
	return out


func get_text_audit() -> Array[Dictionary]:
	return _text_audit.duplicate(true)


func get_overflow_entries() -> Array[Dictionary]:
	var bad: Array[Dictionary] = []
	for e in _text_audit:
		if bool(e.get("overflow_w", false)) or bool(e.get("overflow_h", false)):
			bad.append(e)
	return bad


func switch_tab(new_idx: int) -> void:
	var idx := posmod(new_idx, TABS.size())
	if idx != _tab_idx:
		_tab_idx = idx
		_emit_sfx("menu_move")
		tab_changed.emit(_tab_idx, get_active_tab_id())
	_render_all()


func select_entry(new_sel: int) -> void:
	var cnt := get_tab_entry_count(_tab_idx)
	if cnt <= 0:
		_sel_by_tab[_tab_idx] = 0
		return
	var clamped := clampi(new_sel, 0, cnt - 1)
	if clamped != _sel_by_tab[_tab_idx]:
		_sel_by_tab[_tab_idx] = clamped
		_emit_sfx("menu_move")
	_render_all()


func reload_from_db() -> void:
	if _db == null or _place_id.is_empty():
		_snapshot = {}
	else:
		_snapshot = JournalServiceRef.get_full_snapshot(_db, _place_id, _cache_dir)
	_build_tab_data()
	_render_all()


static func _kind_label(kind: String) -> String:
	match kind.strip_edges().to_lower():
		"main": return "Main quest"
		"truth": return "Truth quest"
		"key_item": return "Key item"
		_: return "Side quest"


func _quest_area_display_name(area_id: String, quest_place_id: String) -> String:
	var home_pid := quest_place_id.strip_edges()
	if home_pid.is_empty():
		home_pid = _place_id
	var aid := area_id.strip_edges()
	var ad: Dictionary = NeighbourhoodsRef.area(aid) if not aid.is_empty() else {}
	var local_nm := str(ad.get("name", "")).strip_edges()
	if home_pid == _place_id:
		return local_nm if not local_nm.is_empty() else NeighbourhoodsRef.place_name(_place_id)
	var city_nm := NeighbourhoodsRef.place_name(home_pid)
	if local_nm.is_empty() or local_nm == city_nm:
		return city_nm
	return "%s - %s" % [city_nm, local_nm]


func _area_display_name(area_id: String) -> String:
	return _quest_area_display_name(area_id, _place_id)


func _interior_display_name(interior_id: String) -> String:
	var path := InteriorMapRef.resolve_interior_path(interior_id)
	if not path.is_empty() and FileAccess.file_exists(path):
		var doc := InteriorMapRef.load_json(path)
		var t := str(doc.get("title", "")).strip_edges()
		if not t.is_empty():
			return t
	var slug := interior_id.get_slice(":", 1) if interior_id.contains(":") else interior_id
	var parts := slug.split("-", false)
	var cap: Array[String] = []
	for p in parts:
		cap.append(p.capitalize())
	return " ".join(PackedStringArray(cap))


func _format_pays(qd: Dictionary) -> String:
	var rw_v: Variant = qd.get("rewards", {})
	if not (rw_v is Dictionary):
		return ""
	var items_v: Variant = (rw_v as Dictionary).get("items", [])
	if not (items_v is Array) or (items_v as Array).is_empty():
		return ""
	var parts: Array[String] = []
	for it_v in (items_v as Array):
		if not (it_v is Dictionary):
			continue
		var iid := int((it_v as Dictionary).get("item_id", 0))
		if iid <= 0:
			continue
		var qty := maxi(1, int((it_v as Dictionary).get("qty", 1)))
		var tok := TextTokensRef.resolve("{item:%d}" % iid, _cache_dir)
		parts.append("%s x%d" % [tok, qty] if qty > 1 else tok)
	return ", ".join(PackedStringArray(parts))


func _quest_progress_line(qid: String, qd: Dictionary, status: String, sidx: int, acc_day: int) -> String:
	if status != "active":
		return ""
	var steps: Array = qd.get("steps", []) if qd.get("steps") is Array else []
	var qpid := str(qd.get("place_id", _place_id)).strip_edges()
	if qpid.is_empty():
		qpid = _place_id
	var qs := QuestEngineRef.get_quest_status(_db, qid, {"place_id": qpid, "cache_dir": _cache_dir}) if _db != null else {}
	var prog: Dictionary = qs.get("progress", {}) if qs.get("progress") is Dictionary else {}
	if sidx >= 0 and sidx < steps.size() and steps[sidx] is Dictionary:
		var st := steps[sidx] as Dictionary
		if prog.has("seq_idx"):
			var seq_len := (st.get("sequence", []) as Array).size() if st.get("sequence") is Array else 0
			if seq_len > 0:
				return "Progress: %d of %d in order" % [int(prog["seq_idx"]), seq_len]
		if prog.has("spot_idx"):
			var sp_len := (st.get("spots", []) as Array).size() if st.get("spots") is Array else 0
			if sp_len > 0:
				return "Progress: %d of %d reached" % [int(prog["spot_idx"]), sp_len]
		if prog.get("visited") is Array:
			var v_len := (st.get("spots", []) as Array).size() if st.get("spots") is Array else 0
			if v_len > 0:
				return "Progress: %d of %d checked" % [(prog["visited"] as Array).size(), v_len]
		if prog.get("stamps") is Array:
			var req_c := maxi(1, int(st.get("count", 3)))
			return "Progress: %d of %d tended" % [(prog["stamps"] as Array).size(), req_c]
	return ("Started on Day %d" % acc_day) if acc_day > 0 else "In progress"


func _build_tab_data() -> void:
	_tab_entries = [[], [], [], [], []]
	_quest_list_blocks.clear()

	# Tab 0: QUESTS (ordered by engine order within §3a section buckets; locked quests omitted)
	var q_sum: Dictionary = _snapshot.get("quests", {}) as Dictionary
	var by_id: Dictionary = q_sum.get("by_id", {}) as Dictionary
	var ordered_defs: Array[Dictionary] = QuestEngineRef.list_quest_defs(_place_id).duplicate()
	for xqd in QuestEngineRef.list_quest_defs():
		var xqid := str(xqd.get("id", ""))
		if str(xqd.get("place_id", "")) != _place_id and by_id.has(xqid):
			ordered_defs.append(xqd)
	var by_section: Dictionary = {}
	for sec in QUEST_SECTIONS:
		by_section[str(sec["kind"])] = []
	for qd in ordered_defs:
		var qid := str(qd.get("id", ""))
		if not by_id.has(qid):
			continue
		var ent: Dictionary = (by_id[qid] as Dictionary).duplicate(true)
		var st := str(ent.get("status", "locked"))
		if st == "locked":
			continue
		var kind := str(ent.get("kind", "side")).strip_edges().to_lower()
		if not by_section.has(kind):
			kind = "side"
		var steps: Array = qd.get("steps", []) if qd.get("steps") is Array else []
		var sidx := int(ent.get("step_index", 0))
		var scnt := steps.size()
		var pill_text := "DONE" if st == "completed" else ("NEW" if st == "available" else "%d/%d" % [sidx, scnt])
		var next_obj := ""
		if st == "active" and sidx + 1 < scnt and steps[sidx + 1] is Dictionary:
			next_obj = TextTokensRef.resolve(str((steps[sidx + 1] as Dictionary).get("objective", "")), _cache_dir)
		elif st == "available" and scnt > 0 and steps[0] is Dictionary:
			next_obj = TextTokensRef.resolve(str((steps[0] as Dictionary).get("objective", "")), _cache_dir)
		ent["area_name"] = _quest_area_display_name(str(ent.get("area_id", "")), str(ent.get("place_id", _place_id)))
		ent["kind_label"] = _kind_label(kind)
		ent["pill_text"] = pill_text
		ent["next_objective"] = next_obj
		ent["progress_line"] = _quest_progress_line(qid, qd, st, sidx, int(ent.get("accepted_game_day", 0)))
		ent["pays_text"] = _format_pays(qd)
		(by_section[kind] as Array).append(ent)

	var q_flat: Array = []
	for sec in QUEST_SECTIONS:
		var sk := str(sec["kind"])
		var rows: Array = by_section[sk] as Array
		if rows.is_empty():
			continue
		_quest_list_blocks.append({"type": "section", "label": str(sec["label"])})
		for r in rows:
			var idx := q_flat.size()
			q_flat.append(r)
			_quest_list_blocks.append({"type": "quest", "entry_idx": idx})
	_tab_entries[0] = q_flat

	# Tab 1: LEDGER (city_progress neighbourhoods)
	var cp: Dictionary = _snapshot.get("city_progress", {}) as Dictionary
	var hoods: Array = cp.get("neighbourhoods", []) if cp.get("neighbourhoods") is Array else []
	_tab_entries[1] = hoods.duplicate(true)

	# Tab 2: CALDER LOGS (collected logs only; empty -> "Nothing written here yet.")
	var cl_raw: Dictionary = _snapshot.get("calder_logs", {}) as Dictionary
	var cl_list: Array = []
	for le_v in (cl_raw.get("entries", []) if cl_raw.get("entries") is Array else []):
		if le_v is Dictionary and bool((le_v as Dictionary).get("collected", false)):
			cl_list.append((le_v as Dictionary).duplicate(true))
	_tab_entries[2] = cl_list

	# Tab 3: POSTCARDS (collected postcards enriched with postmark/spot_label/text)
	var pc_defs_by_id: Dictionary = {}
	for pcd in QuestEngineRef.load_postcards(_place_id):
		pc_defs_by_id[str(pcd.get("id", ""))] = pcd
	var pc_raw: Dictionary = _snapshot.get("postcards", {}) as Dictionary
	var pc_list: Array = []
	for pe_v in (pc_raw.get("entries", []) if pc_raw.get("entries") is Array else []):
		if pe_v is Dictionary and bool((pe_v as Dictionary).get("collected", false)):
			var pe: Dictionary = (pe_v as Dictionary).duplicate(true)
			var eid := str(pe.get("entry_id", ""))
			if pc_defs_by_id.has(eid):
				var pdef: Dictionary = pc_defs_by_id[eid] as Dictionary
				pe["postmark"] = str(pdef.get("postmark", ""))
				pe["spot_label"] = str(pdef.get("spot_label", ""))
				pe["text"] = str(pdef.get("text", ""))
			pe["area_name"] = _area_display_name(str(pe.get("area_id", "")))
			pc_list.append(pe)
	_tab_entries[3] = pc_list

	# Tab 4: INTEL (Familiarity, Signature Interiors, Move Tutors)
	var fi: Dictionary = _snapshot.get("familiarity_and_interiors", {}) as Dictionary
	var fam: Dictionary = fi.get("familiarity", {}) if fi.get("familiarity") is Dictionary else {}
	var tutors: Array = _snapshot.get("move_tutors", []) if _snapshot.get("move_tutors") is Array else []
	var unlocked_tutors := 0
	for tv in tutors:
		if tv is Dictionary and bool((tv as Dictionary).get("unlocked", false)):
			unlocked_tutors += 1
	_tab_entries[4] = [
		{
			"id": "familiarity",
			"title": "Familiarity",
			"sub": "%s (%d days)" % [str(fam.get("tier", "unknown")).capitalize(), int(fam.get("distinct_days", 0))],
			"pill": "%dD" % int(fam.get("distinct_days", 0)),
			"data": fam,
		},
		{
			"id": "interiors",
			"title": "Signature Interiors",
			"sub": "%d of %d cleared" % [int(fi.get("cleared_count", 0)), int(fi.get("total_interiors", 0))],
			"pill": "%d/%d" % [int(fi.get("cleared_count", 0)), int(fi.get("total_interiors", 0))],
			"data": fi,
		},
		{
			"id": "move_tutors",
			"title": "Move Tutors",
			"sub": "%d of %d unlocked" % [unlocked_tutors, tutors.size()],
			"pill": "%d/%d" % [unlocked_tutors, tutors.size()],
			"data": tutors,
		},
	]

	for ti in range(TABS.size()):
		var cnt := (_tab_entries[ti] as Array).size()
		_sel_by_tab[ti] = clampi(_sel_by_tab[ti], 0, maxi(0, cnt - 1))


func _clear_children(parent: Control) -> void:
	for ch in parent.get_children():
		parent.remove_child(ch)
		ch.free()


func _render_all() -> void:
	_text_audit.clear()
	_visible_row_hits.clear()
	_clear_children(_tabs_layer)
	_clear_children(_list_layer)
	_clear_children(_detail_layer)
	_clear_children(_hint_layer)

	_render_tabs()
	_render_panels_chrome()
	_render_hint_bar()
	match _tab_idx:
		0: _render_quests_tab()
		1: _render_ledger_tab()
		2: _render_calder_logs_tab()
		3: _render_postcards_tab()
		4: _render_intel_tab()


func _render_tabs() -> void:
	for i in range(TABS.size()):
		var r := _tab_rects[i]
		var active := (i == _tab_idx)
		_add_panel(_tabs_layer, r, FILL_HIGHLIGHT if active else FILL_BUTTON, EDGE_CURSOR if active else EDGE_BUTTON, 2 if active else 1)
		_add_text(
			_tabs_layer,
			"tab:%s" % str((TABS[i] as Dictionary)["id"]),
			Rect2(r.position.x + 6, r.position.y + 7, r.size.x - 12, 16),
			str((TABS[i] as Dictionary)["label"]),
			INK_WHITE if active else INK_MUTED,
			"normal", 0, HORIZONTAL_ALIGNMENT_CENTER, false
		)


func _render_panels_chrome() -> void:
	_add_panel(_list_layer, RECT_LIST_PANEL, FILL_PANEL, EDGE_PANEL, 2)
	_add_panel(_detail_layer, RECT_DETAIL_PANEL, FILL_PANEL, EDGE_PANEL, 2)


func _render_hint_bar() -> void:
	_add_panel(_hint_layer, RECT_HINT_BAR, FILL_PANEL, EDGE_PANEL, 1)
	_add_text(
		_hint_layer,
		"hint_bar",
		Rect2(RECT_HINT_BAR.position.x + 12, RECT_HINT_BAR.position.y + 8, RECT_HINT_BAR.size.x - 24, 14),
		HINT_TEXT,
		INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_CENTER, false
	)


func _draw_list_header(left_text: String, right_text: String) -> int:
	var lx := int(RECT_LIST_PANEL.position.x) + 12
	var ly := int(RECT_LIST_PANEL.position.y) + 10
	var inner_w := int(RECT_LIST_PANEL.size.x) - 24
	if right_text.is_empty():
		_add_text(_list_layer, "list_header:left", Rect2(lx, ly, inner_w, 18), left_text, INK_WHITE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
	else:
		var rw := EmeraldFontRef.measure_text(right_text, "small", _cache_dir, _no_rom) + 4
		var lw := maxi(60, inner_w - rw - 6)
		_add_text(_list_layer, "list_header:left", Rect2(lx, ly, lw, 18), left_text, INK_WHITE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
		_add_text(_list_layer, "list_header:right", Rect2(lx + lw + 6, ly + 2, rw, 14), right_text, INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_RIGHT, false)
	_add_rule(_list_layer, int(RECT_LIST_PANEL.position.x) + 8, ly + 22, int(RECT_LIST_PANEL.size.x) - 16)
	return ly + 30


func _draw_list_row(src_id: String, y: int, title: String, sub: String, pill: String, pill_col: Color, selected: bool, entry_idx: int) -> void:
	var rx := int(RECT_LIST_PANEL.position.x) + 8
	var r := Rect2(rx, y, ROW_W, ROW_H)
	_add_panel(_list_layer, r, FILL_HIGHLIGHT if selected else FILL_BUTTON, EDGE_CURSOR if selected else EDGE_BUTTON, 2 if selected else 1)
	_visible_row_hits.append({"rect": r, "entry_idx": entry_idx})
	var text_w := ROW_W - PILL_W - 24
	_add_text(_list_layer, "%s:row_title" % src_id, Rect2(rx + 8, y + 4, text_w, 16), title, INK_WHITE, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
	if not sub.is_empty():
		_add_text(_list_layer, "%s:row_sub" % src_id, Rect2(rx + 8, y + 21, text_w, 12), sub, INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
	if not pill.is_empty():
		var pr := Rect2(rx + ROW_W - PILL_W - 8, y + 10, PILL_W, PILL_H)
		_add_panel(_list_layer, pr, pill_col, EDGE_PANEL, 1)
		_add_text(_list_layer, "%s:row_pill" % src_id, Rect2(pr.position.x + 2, pr.position.y + 3, PILL_W - 4, 12), pill, INK_WHITE, "small", 0, HORIZONTAL_ALIGNMENT_CENTER, false)


func _render_empty_list(y: int, tab_id: String) -> void:
	var lx := int(RECT_LIST_PANEL.position.x) + 12
	_add_text(_list_layer, "%s:empty" % tab_id, Rect2(lx, y + 12, int(RECT_LIST_PANEL.size.x) - 24, 20), EMPTY_TAB_TEXT, INK_MUTED, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, true)
	var dx := int(RECT_DETAIL_PANEL.position.x) + DETAIL_PAD_X
	var dy := int(RECT_DETAIL_PANEL.position.y) + 16
	_add_text(_detail_layer, "%s:detail_empty" % tab_id, Rect2(dx, dy, DETAIL_W, 20), EMPTY_TAB_TEXT, INK_MUTED, "normal", 0, HORIZONTAL_ALIGNMENT_LEFT, true)


func _render_quests_tab() -> void:
	var cp: Dictionary = _snapshot.get("city_progress", {}) as Dictionary
	var city_name := NeighbourhoodsRef.place_name(_place_id)
	var fin_cnt := int(cp.get("finished_count", 0))
	var tot_cnt := maxi(1, int(cp.get("total_count", 8)))
	var y_top := _draw_list_header(city_name, "%d of %d neighbourhoods" % [fin_cnt, tot_cnt])
	var quests: Array = _tab_entries[0] as Array
	if quests.is_empty():
		_render_empty_list(y_top, "quests")
		return

	# Find block index of selected quest & compute scroll window inside list panel bottom
	var sel_q := _sel_by_tab[0]
	var sel_blk := 0
	for bi in range(_quest_list_blocks.size()):
		var b: Dictionary = _quest_list_blocks[bi]
		if str(b.get("type", "")) == "quest" and int(b.get("entry_idx", -1)) == sel_q:
			sel_blk = bi
			break
	var max_y := int(RECT_LIST_PANEL.end.y) - 14
	var scroll_blk := clampi(_scroll_by_tab[0], 0, maxi(0, _quest_list_blocks.size() - 1))
	if sel_blk < scroll_blk:
		scroll_blk = sel_blk
		if scroll_blk > 0 and str(_quest_list_blocks[scroll_blk - 1].get("type", "")) == "section":
			scroll_blk -= 1
	while true:
		var test_y := y_top
		var fits := false
		for bi in range(scroll_blk, _quest_list_blocks.size()):
			var h := 18 if str(_quest_list_blocks[bi].get("type", "")) == "section" else (ROW_H + ROW_GAP)
			if test_y + h > max_y:
				break
			test_y += h
			if bi == sel_blk:
				fits = true
				break
		if fits or scroll_blk >= sel_blk:
			break
		scroll_blk += 1
	_scroll_by_tab[0] = scroll_blk

	var y := y_top
	for bi in range(scroll_blk, _quest_list_blocks.size()):
		var b: Dictionary = _quest_list_blocks[bi]
		if str(b.get("type", "")) == "section":
			if y + 18 + ROW_H > max_y:
				break
			_add_text(_list_layer, "quests:sec:%s" % str(b["label"]), Rect2(int(RECT_LIST_PANEL.position.x) + 12, y + 3, ROW_W - 8, 14), str(b["label"]), INK_MUTED, "small", 0, HORIZONTAL_ALIGNMENT_LEFT, false)
			y += 18
		else:
			if y + ROW_H > max_y:
				break
			var ei := int(b["entry_idx"])
			var q: Dictionary = quests[ei] as Dictionary
			var st := str(q.get("status", "available"))
			var pcol := PILL_DONE if st == "completed" else (PILL_ACTIVE if st == "active" else PILL_NEW)
			_draw_list_row("quest:%s" % str(q.get("id", "")), y, str(q.get("title", "")), str(q.get("area_name", "")), str(q.get("pill_text", "")), pcol, ei == sel_q, ei)
			y += ROW_H + ROW_GAP

	# Right details panel for selected quest (§3a exact order)
	var sq: Dictionary = quests[sel_q] as Dictionary
	var qid := str(sq.get("id", ""))
	var qtitle := str(sq.get("title", qid))
	var src_prefix := "quest:%s:%s" % [qid, qtitle]
	var dx := int(RECT_DETAIL_PANEL.position.x) + DETAIL_PAD_X
	var dy := int(RECT_DETAIL_PANEL.position.y) + 14
	var d_max_y := int(RECT_DETAIL_PANEL.end.y) - 12

	dy += _add_text(_detail_layer, "%s:title" % src_prefix, Rect2(dx, dy, DETAIL_W, 20), qtitle, INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 2
	var sub_line := "%s - %s - from %s" % [str(sq.get("kind_label", "Quest")), str(sq.get("area_name", "")), str(sq.get("giver_name", ""))]
	dy += _add_text(_detail_layer, "%s:subtitle" % src_prefix, Rect2(dx, dy, DETAIL_W, 26), sub_line, INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, true) + 6
	_add_rule(_detail_layer, dx, dy, DETAIL_W)
	dy += 10

	var st := str(sq.get("status", "available"))
	var sidx := int(sq.get("step_index", 0))
	var scnt := maxi(1, int(sq.get("step_count", 1)))
	if st == "active":
		dy += _add_text(_detail_layer, "%s:now_hdr" % src_prefix, Rect2(dx, dy, DETAIL_W, 14), "NOW (STEP %d OF %d)" % [mini(sidx + 1, scnt), scnt], INK_YELLOW, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 4
		var obj_txt := str(sq.get("objective", ""))
		if not obj_txt.is_empty():
			dy += _add_text(_detail_layer, "%s:now_objective" % src_prefix, Rect2(dx, dy, DETAIL_W, OBJECTIVE_MAX_H), obj_txt, INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 6
		var pln := str(sq.get("progress_line", ""))
		if not pln.is_empty():
			dy += _add_text(_detail_layer, "%s:progress" % src_prefix, Rect2(dx, dy, DETAIL_W, 28), pln, INK_GREEN, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, true) + 10
		var next_obj := str(sq.get("next_objective", ""))
		if not next_obj.is_empty():
			dy += _add_text(_detail_layer, "%s:then_hdr" % src_prefix, Rect2(dx, dy, DETAIL_W, 14), "THEN", INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 3
			dy += _add_text(_detail_layer, "%s:then_objective" % src_prefix, Rect2(dx, dy, DETAIL_W, OBJECTIVE_MAX_H), next_obj, INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 10
	elif st == "available":
		dy += _add_text(_detail_layer, "%s:avail_hdr" % src_prefix, Rect2(dx, dy, DETAIL_W, 14), "AVAILABLE", INK_YELLOW, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 4
		var talk_hint := "Speak with %s in %s." % [str(sq.get("giver_name", "")), str(sq.get("area_name", ""))]
		dy += _add_text(_detail_layer, "%s:avail_hint" % src_prefix, Rect2(dx, dy, DETAIL_W, 34), talk_hint, INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 8
		var first_obj := str(sq.get("next_objective", ""))
		if not first_obj.is_empty():
			dy += _add_text(_detail_layer, "%s:first_hdr" % src_prefix, Rect2(dx, dy, DETAIL_W, 14), "FIRST STEP", INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 3
			dy += _add_text(_detail_layer, "%s:first_objective" % src_prefix, Rect2(dx, dy, DETAIL_W, OBJECTIVE_MAX_H), first_obj, INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 10
	else:
		var cday := int(sq.get("completed_game_day", 0))
		var clbl := ("COMPLETED - DAY %d" % cday) if cday > 0 else "COMPLETED"
		dy += _add_text(_detail_layer, "%s:done_hdr" % src_prefix, Rect2(dx, dy, DETAIL_W, 14), clbl, INK_GREEN, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 10

	var pays := str(sq.get("pays_text", ""))
	if not pays.is_empty():
		dy += _add_text(_detail_layer, "%s:pays_hdr" % src_prefix, Rect2(dx, dy, DETAIL_W, 14), "PAYS", INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 3
		dy += _add_text(_detail_layer, "%s:pays_body" % src_prefix, Rect2(dx, dy, DETAIL_W, 48), pays, INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 10

	var summary := str(sq.get("summary", ""))
	if not summary.is_empty():
		dy += _add_text(_detail_layer, "%s:about_hdr" % src_prefix, Rect2(dx, dy, DETAIL_W, 14), "ABOUT", INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 3
		var rem_h := maxi(16, d_max_y - dy)
		_add_text(_detail_layer, "%s:about_body" % src_prefix, Rect2(dx, dy, DETAIL_W, rem_h), summary, INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)


func _render_ledger_tab() -> void:
	var cp: Dictionary = _snapshot.get("city_progress", {}) as Dictionary
	var city_name := NeighbourhoodsRef.place_name(_place_id)
	var fin_cnt := int(cp.get("finished_count", 0))
	var tot_cnt := int(cp.get("total_count", 0))
	var y := _draw_list_header(city_name, "%d of %d finished" % [fin_cnt, tot_cnt])
	var hoods: Array = _tab_entries[1] as Array
	if hoods.is_empty():
		_render_empty_list(y, "ledger")
		return

	var sel := _sel_by_tab[1]
	for i in range(hoods.size()):
		var h: Dictionary = hoods[i] as Dictionary
		var role := str(h.get("role", "inner"))
		var role_lbl := "Finale neighbourhood" if role == "finale" else ("Gateway" if role == "gateway" else "Inner neighbourhood")
		var slbl := str(h.get("state_label", "locked"))
		var pill := "DONE" if slbl == "finished" else ("OPEN" if (slbl == "entered" or slbl == "open") else "LOCK")
		var pcol := PILL_DONE if slbl == "finished" else (PILL_ACTIVE if pill == "OPEN" else PILL_NEW)
		_draw_list_row("ledger:%s" % str(h.get("area_id", "")), y, str(h.get("name", "")), role_lbl, pill, pcol, i == sel, i)
		y += ROW_H + ROW_GAP

	var sh: Dictionary = hoods[sel] as Dictionary
	var aid := str(sh.get("area_id", ""))
	var dx := int(RECT_DETAIL_PANEL.position.x) + DETAIL_PAD_X
	var dy := int(RECT_DETAIL_PANEL.position.y) + 14
	var d_max_y := int(RECT_DETAIL_PANEL.end.y) - 12

	dy += _add_text(_detail_layer, "ledger:%s:title" % aid, Rect2(dx, dy, DETAIL_W, 20), str(sh.get("name", "")), INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 2
	var srole := str(sh.get("role", "inner")).capitalize()
	var sstate := str(sh.get("state_label", "locked")).capitalize()
	dy += _add_text(_detail_layer, "ledger:%s:sub" % aid, Rect2(dx, dy, DETAIL_W, 14), "%s neighbourhood - Status: %s" % [srole, sstate], INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 6
	_add_rule(_detail_layer, dx, dy, DETAIL_W)
	dy += 10

	dy += _add_text(_detail_layer, "ledger:city_hdr", Rect2(dx, dy, DETAIL_W, 14), "CITY LEDGER", INK_YELLOW, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 4
	var finale_txt := "Complete" if bool(cp.get("city_complete", false)) else ("Open" if bool(cp.get("finale_open", false)) else "Opens at 5 finished")
	var ribbon_txt := "Earned" if bool(cp.get("has_city_ribbon", false)) else "Not yet earned"
	var picks := int(cp.get("first_picks_left", 0)) + int(cp.get("picks_left", 0))
	var stats_lines: Array[String] = [
		"Finished: %d of %d neighbourhoods" % [fin_cnt, tot_cnt],
		"Camp stage: %d of 3" % int(cp.get("camp_stage", 0)),
		"Finale: %s" % finale_txt,
		"City ribbon: %s" % ribbon_txt,
		"Waypost picks available: %d" % picks,
		"Current trip streak: %d" % int(cp.get("trip_streak", 0)),
	]
	for si in range(stats_lines.size()):
		dy += _add_text(_detail_layer, "ledger:stat_%d" % si, Rect2(dx, dy, DETAIL_W, 18), stats_lines[si], INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 2

	var area_cfg := NeighbourhoodsRef.area(aid)
	var mq_v: Variant = area_cfg.get("main_quest", null)
	if mq_v is Dictionary and not (mq_v as Dictionary).is_empty():
		var mq := mq_v as Dictionary
		dy += 10
		_add_rule(_detail_layer, dx, dy, DETAIL_W)
		dy += 10
		dy += _add_text(_detail_layer, "ledger:%s:mq_hdr" % aid, Rect2(dx, dy, DETAIL_W, 14), "MAIN QUEST", INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 3
		dy += _add_text(_detail_layer, "ledger:%s:mq_title" % aid, Rect2(dx, dy, DETAIL_W, 20), str(mq.get("title", "")), INK_GREEN, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 4
		var mq_sum := str(mq.get("summary", ""))
		if not mq_sum.is_empty():
			_add_text(_detail_layer, "ledger:%s:mq_sum" % aid, Rect2(dx, dy, DETAIL_W, maxi(16, d_max_y - dy)), mq_sum, INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)


func _render_calder_logs_tab() -> void:
	var cl_raw: Dictionary = _snapshot.get("calder_logs", {}) as Dictionary
	var found := int(cl_raw.get("found_count", 0))
	var tot := int(cl_raw.get("total_count", 0))
	var y := _draw_list_header("Dr. Calder's Logs", "%d of %d" % [found, tot])
	var logs: Array = _tab_entries[2] as Array
	if logs.is_empty():
		_render_empty_list(y, "calder_logs")
		return

	var sel := _sel_by_tab[2]
	for i in range(logs.size()):
		var le: Dictionary = logs[i] as Dictionary
		_draw_list_row("calder:%s" % str(le.get("entry_id", "")), y, str(le.get("title", "")), str(le.get("region", "")), "DONE", PILL_DONE, i == sel, i)
		y += ROW_H + ROW_GAP

	var sl: Dictionary = logs[sel] as Dictionary
	var lid := str(sl.get("entry_id", ""))
	var dx := int(RECT_DETAIL_PANEL.position.x) + DETAIL_PAD_X
	var dy := int(RECT_DETAIL_PANEL.position.y) + 14
	var d_max_y := int(RECT_DETAIL_PANEL.end.y) - 12

	dy += _add_text(_detail_layer, "calder:%s:title" % lid, Rect2(dx, dy, DETAIL_W, 20), str(sl.get("title", "")), INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 2
	var cday := int(sl.get("collected_game_day", 0))
	var sub := "%s - Dr. Ruth Calder" % str(sl.get("region", "")) + ((" - Day %d" % cday) if cday > 0 else "")
	dy += _add_text(_detail_layer, "calder:%s:sub" % lid, Rect2(dx, dy, DETAIL_W, 14), sub, INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 6
	_add_rule(_detail_layer, dx, dy, DETAIL_W)
	dy += 10

	var rule_txt := str(sl.get("rule", "")).strip_edges()
	if not rule_txt.is_empty():
		dy += _add_text(_detail_layer, "calder:%s:rule_hdr" % lid, Rect2(dx, dy, DETAIL_W, 14), "FIELD NOTE", INK_YELLOW, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 3
		dy += _add_text(_detail_layer, "calder:%s:rule_body" % lid, Rect2(dx, dy, DETAIL_W, 36), rule_txt, INK_GREEN, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 8
		_add_rule(_detail_layer, dx, dy, DETAIL_W)
		dy += 10

	var body := str(sl.get("text", "")).strip_edges()
	if body.is_empty() and sl.get("lines") is Array:
		var joined: Array[String] = []
		for lv in (sl["lines"] as Array):
			joined.append(str(lv))
		body = "\n".join(PackedStringArray(joined))
	_add_text(_detail_layer, "calder:%s:body" % lid, Rect2(dx, dy, DETAIL_W, maxi(16, d_max_y - dy)), body, INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)


func _render_postcards_tab() -> void:
	var pc_raw: Dictionary = _snapshot.get("postcards", {}) as Dictionary
	var comp_label := str(pc_raw.get("completion_label", "0/0 Postcards"))
	var y := _draw_list_header(comp_label, "")
	var pcs: Array = _tab_entries[3] as Array
	if pcs.is_empty():
		_render_empty_list(y, "postcards")
		return

	var sel := _sel_by_tab[3]
	for i in range(pcs.size()):
		var pe: Dictionary = pcs[i] as Dictionary
		var sub := str(pe.get("postmark", ""))
		if sub.is_empty():
			sub = str(pe.get("area_name", ""))
		_draw_list_row("postcard:%s" % str(pe.get("entry_id", "")), y, str(pe.get("title", "")), sub, "DONE", PILL_DONE, i == sel, i)
		y += ROW_H + ROW_GAP

	var sp: Dictionary = pcs[sel] as Dictionary
	var pid := str(sp.get("entry_id", ""))
	var dx := int(RECT_DETAIL_PANEL.position.x) + DETAIL_PAD_X
	var dy := int(RECT_DETAIL_PANEL.position.y) + 14
	var d_max_y := int(RECT_DETAIL_PANEL.end.y) - 12

	dy += _add_text(_detail_layer, "postcard:%s:title" % pid, Rect2(dx, dy, DETAIL_W, 20), str(sp.get("title", "")), INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 2
	var meta_parts: Array[String] = []
	if not str(sp.get("postmark", "")).is_empty():
		meta_parts.append(str(sp["postmark"]))
	if not str(sp.get("spot_label", "")).is_empty():
		meta_parts.append(str(sp["spot_label"]))
	elif not str(sp.get("area_name", "")).is_empty():
		meta_parts.append(str(sp["area_name"]))
	if not meta_parts.is_empty():
		dy += _add_text(_detail_layer, "postcard:%s:meta" % pid, Rect2(dx, dy, DETAIL_W, 26), " - ".join(PackedStringArray(meta_parts)), INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, true) + 6
	_add_rule(_detail_layer, dx, dy, DETAIL_W)
	dy += 10

	var body := str(sp.get("text", "")).strip_edges()
	if body.is_empty() and sp.get("lines") is Array:
		var lines_a: Array[String] = []
		for lv in (sp["lines"] as Array):
			lines_a.append(str(lv))
		body = "\n".join(PackedStringArray(lines_a))
	dy += _add_text(_detail_layer, "postcard:%s:body" % pid, Rect2(dx, dy, DETAIL_W, maxi(16, d_max_y - dy)), body, INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 12

	if bool(pc_raw.get("completed_all", false)):
		var pc_doc := QuestEngineRef.load_lore_dict(_place_id, "postcards.json")
		var ctxt := str(pc_doc.get("completion_text", "")).strip_edges()
		if not ctxt.is_empty() and dy + 32 <= d_max_y:
			_add_rule(_detail_layer, dx, dy, DETAIL_W)
			dy += 10
			dy += _add_text(_detail_layer, "postcard:all_hdr", Rect2(dx, dy, DETAIL_W, 14), "COLLECTION COMPLETE", INK_GREEN, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 3
			_add_text(_detail_layer, "postcard:all_body", Rect2(dx, dy, DETAIL_W, maxi(16, d_max_y - dy)), ctxt, INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)


func _render_intel_tab() -> void:
	var city_name := NeighbourhoodsRef.place_name(_place_id)
	var y := _draw_list_header(city_name, "Intel & Records")
	var items: Array = _tab_entries[4] as Array
	var sel := _sel_by_tab[4]
	for i in range(items.size()):
		var it: Dictionary = items[i] as Dictionary
		_draw_list_row("intel:%s" % str(it["id"]), y, str(it["title"]), str(it["sub"]), str(it["pill"]), PILL_ACTIVE if i == sel else PILL_NEW, i == sel, i)
		y += ROW_H + ROW_GAP

	var cur: Dictionary = items[sel] as Dictionary
	var iid := str(cur["id"])
	var dx := int(RECT_DETAIL_PANEL.position.x) + DETAIL_PAD_X
	var dy := int(RECT_DETAIL_PANEL.position.y) + 14
	var d_max_y := int(RECT_DETAIL_PANEL.end.y) - 12

	dy += _add_text(_detail_layer, "intel:%s:title" % iid, Rect2(dx, dy, DETAIL_W, 20), str(cur["title"]), INK_WHITE, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 4
	_add_rule(_detail_layer, dx, dy, DETAIL_W)
	dy += 10

	if iid == "familiarity":
		var fam: Dictionary = cur["data"] as Dictionary
		var days := int(fam.get("distinct_days", 0))
		var tier := str(fam.get("tier", "unknown")).capitalize()
		var mult := float(fam.get("encounter_multiplier", 1.0))
		var lines: Array[String] = [
			"Tier: %s" % tier,
			"In-game days visited: %d" % days,
			"Wild encounter rate: %d%%" % int(round(mult * 100.0)),
			"Milestones: 1 day (Known), 3 days (Familiar), 10 days (Mastered).",
			"Layout & items intel: %s" % ("Active" if bool(fam.get("reveal_layout_and_items", false)) else "Unlocks at 3 days"),
			"Full map & exit intel: %s" % ("Active" if bool(fam.get("reveal_full_map_and_exit", false)) else "Unlocks at 10 days"),
		]
		for li in range(lines.size()):
			dy += _add_text(_detail_layer, "intel:fam_%d" % li, Rect2(dx, dy, DETAIL_W, 36), lines[li], INK_WHITE if li < 3 else INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 4
	elif iid == "interiors":
		var fi: Dictionary = cur["data"] as Dictionary
		var cleared_arr: Array = fi.get("cleared_interiors", []) if fi.get("cleared_interiors") is Array else []
		var cleared_set := {}
		for cid_v in cleared_arr:
			cleared_set[str(cid_v)] = true
		var meta_ids := InteriorClearServiceRef.list_meta_interior_ids_for_place(_place_id)
		dy += _add_text(_detail_layer, "intel:int_sum", Rect2(dx, dy, DETAIL_W, 18), "Cleared %d of %d signature & haunted interiors:" % [int(fi.get("cleared_count", 0)), meta_ids.size()], INK_YELLOW, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, false) + 6
		if meta_ids.is_empty():
			_add_text(_detail_layer, "intel:int_none", Rect2(dx, dy, DETAIL_W, 20), EMPTY_TAB_TEXT, INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)
		else:
			for mi in range(meta_ids.size()):
				var mid_str := str(meta_ids[mi])
				var is_clr := cleared_set.has(mid_str)
				var disp := _interior_display_name(mid_str)
				var status_txt := "Cleared" if is_clr else "Unexplored"
				dy += _add_text(_detail_layer, "intel:int_%d" % mi, Rect2(dx, dy, DETAIL_W, 20), "%s - %s" % [disp, status_txt], INK_GREEN if is_clr else INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 4
	else:
		var tutors: Array = cur["data"] as Array
		if tutors.is_empty():
			_add_text(_detail_layer, "intel:tutors_none", Rect2(dx, dy, DETAIL_W, 20), "No move tutors recorded in %s yet." % city_name, INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true)
		else:
			for ti in range(tutors.size()):
				var td: Dictionary = tutors[ti] as Dictionary
				var loc_name := _interior_display_name(str(td.get("interior_id", "")))
				var ul := bool(td.get("unlocked", false))
				var move_names: Array[String] = []
				for mv_v in (td.get("moves", []) if td.get("moves") is Array else []):
					var mid := int(mv_v)
					if mid > 0:
						move_names.append(TextTokensRef.resolve("{move:%d}" % mid, _cache_dir))
				var hdr := "%s (%s)" % [loc_name, "Unlocked" if ul else "Locked"]
				dy += _add_text(_detail_layer, "intel:tutor_%d_hdr" % ti, Rect2(dx, dy, DETAIL_W, 20), hdr, INK_GREEN if ul else INK_MUTED, "normal", 16, HORIZONTAL_ALIGNMENT_LEFT, true) + 2
				if not move_names.is_empty():
					var mline := "Teaches: %s" % ", ".join(PackedStringArray(move_names))
					dy += _add_text(_detail_layer, "intel:tutor_%d_moves" % ti, Rect2(dx, dy, DETAIL_W, maxi(16, d_max_y - dy)), mline, INK_WHITE if ul else INK_MUTED, "small", 13, HORIZONTAL_ALIGNMENT_LEFT, true) + 8


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			match ke.keycode:
				KEY_J, KEY_X, KEY_ESCAPE:
					close_journal()
				KEY_Q, KEY_LEFT, KEY_A:
					switch_tab(_tab_idx - 1)
				KEY_E, KEY_RIGHT, KEY_D:
					switch_tab(_tab_idx + 1)
				KEY_UP, KEY_W:
					select_entry(_sel_by_tab[_tab_idx] - 1)
				KEY_DOWN, KEY_S:
					select_entry(_sel_by_tab[_tab_idx] + 1)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var pt := mb.position
			for ti in range(_tab_rects.size()):
				if _tab_rects[ti].has_point(pt):
					switch_tab(ti)
					break
			for hit in _visible_row_hits:
				if (hit["rect"] as Rect2).has_point(pt):
					select_entry(int(hit["entry_idx"]))
					break
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
