class_name JournalScreen
extends "res://ui/sheet_screen.gd"

## game/ui/journal_screen.gd — the Walker's Journal: quests, the city's ledger, Dr. Calder's logs, postcards, intel (Item 189, Decisions 143 and 185)
## The page, its windows and its letters are sheet_screen.gd's. A list on the left, what the chosen line says on the right;
## words that don't fit in the right window go on over the page (Enter, or a click on the window).

const JournalServiceRef := preload("res://quests/journal_service.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")
const InteriorMapRef := preload("res://world/interior/interior_map.gd")
const InteriorClearServiceRef := preload("res://explore/interior_clear_service.gd")

signal tab_changed(tab_index: int, tab_id: String)

const TABS: Array[Dictionary] = [
	{"id": "quests", "label": "QUESTS"},
	{"id": "ledger", "label": "LEDGER"},
	{"id": "calder_logs", "label": "CALDER LOGS"},
	{"id": "postcards", "label": "POSTCARDS"},
	{"id": "intel", "label": "INTEL"},
]
const GROUND := Color8(224, 184, 120, 255); const STRIPE := Color8(232, 196, 136, 255)
const HINT_INK := Color8(94, 62, 30, 255); const HINT_SHADOW := Color8(244, 214, 160, 255)
const TAB := Rect2(8, 6, 88, 28); const TAB_PITCH := 94
const TAB_ON := Color8(255, 156, 74, 255)
const LIST := Rect2(8, 38, 206, 256); const DETAIL := Rect2(218, 38, 254, 256)
const LIST_BOTTOM := 288
const ROW_PITCH := 30; const SECTION_H := 15
const ROW_X := 30; const ROW_W := 176; const MARK_W := 30
const DETAIL_X := 230; const DETAIL_W := 232; const DETAIL_BOTTOM := 287
const LABEL_W := 40; const BLOCK_GAP := 6

const HINT_TEXT := "Q / E  tabs        Up / Down  choose        J or X  close"
const HINT_PAGES := "Q / E  tabs        Up / Down  choose        Enter  next page        J or X  close"
const EMPTY_TAB_TEXT := "Nothing written here yet."

const QUEST_SECTIONS: Array[Dictionary] = [
	{"kind": "main", "label": "MAIN QUESTS"},
	{"kind": "truth", "label": "TRUTH QUEST"},
	{"kind": "key_item", "label": "KEY ITEM"},
	{"kind": "side", "label": "SIDE QUESTS"},
]

var _place_id: String = ""

var _tab_idx: int = 0
var _sel_by_tab: Array[int] = [0, 0, 0, 0, 0]
var _scroll_by_tab: Array[int] = [0, 0, 0, 0, 0]
var _snapshot: Dictionary = {}
var _tab_entries: Array = [[], [], [], [], []] # selectable entries per tab
var _quest_list_blocks: Array[Dictionary] = [] # section headers + quest items for QUESTS tab
var _visible_row_hits: Array[Dictionary] = [] # [{rect, entry_idx}] for mouse click
var _blocks: Array[Dictionary] = []           # what the right window says: [{source, label, words, ink, style}]
var _page_of_detail: int = 0
var _pages_of_detail: int = 1

var _tabs_layer: Control = null
var _list_layer: Control = null
var _detail_layer: Control = null
var _hint_layer: Control = null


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


func _build_page_once() -> void:
	if _page != null:
		return
	make_page(GROUND, STRIPE)
	_tabs_layer = make_layer("TabsLayer")
	_list_layer = make_layer("ListLayer")
	_detail_layer = make_layer("DetailLayer")
	_hint_layer = make_layer("HintLayer")


func _emit_sfx(cue_name: String) -> void:
	sound(cue_name, "journal", {"tab": get_active_tab_id()})


func open_for_db(db: Object, place_id: String, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> void:
	_build_page_once()
	use_cache(db, cache_dir, no_rom)
	_place_id = place_id.strip_edges()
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


func switch_tab(new_idx: int) -> void:
	var idx := posmod(new_idx, TABS.size())
	if idx != _tab_idx:
		_tab_idx = idx
		_page_of_detail = 0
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
		_page_of_detail = 0
		_emit_sfx("menu_move")
	_render_all()


func detail_pages_for_test() -> int:
	return _pages_of_detail


## The next page of the right window's words, and after the last one the first again.
func turn_page() -> void:
	if _pages_of_detail < 2:
		return
	_page_of_detail = (_page_of_detail + 1) % _pages_of_detail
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


func _render_all() -> void:
	_text_audit.clear()
	_visible_row_hits.clear()
	_blocks.clear()
	for layer in [_tabs_layer, _list_layer, _detail_layer, _hint_layer]:
		clear_layer(layer)
	_render_tabs()
	window(_list_layer, LIST, "List")
	window(_detail_layer, DETAIL, "Detail")
	match _tab_idx:
		0: _render_quests_tab()
		1: _render_ledger_tab()
		2: _render_calder_logs_tab()
		3: _render_postcards_tab()
		4: _render_intel_tab()
	hint(_hint_layer, "hint_bar", HINT_PAGES if _pages_of_detail > 1 else HINT_TEXT, HINT_INK, HINT_SHADOW)


static func tab_rect(i: int) -> Rect2:
	return Rect2(TAB.position + Vector2(i * TAB_PITCH, 0), TAB.size)


func _render_tabs() -> void:
	for i in range(TABS.size()):
		var r := tab_rect(i)
		var on := (i == _tab_idx)
		window(_tabs_layer, r, "Tab%d" % i)
		if on:
			fill(_tabs_layer, Rect2(r.position + Vector2(6, 21), Vector2(r.size.x - 12, 2)), TAB_ON)
		text(_tabs_layer, "tab:%s" % str((TABS[i] as Dictionary)["id"]), Rect2(r.position + Vector2(5, 8), Vector2(r.size.x - 10, 16)), str((TABS[i] as Dictionary)["label"]), INK_BLUE if on else INK_QUIET, "normal", HORIZONTAL_ALIGNMENT_CENTER, false)


## The list's own heading. Returns where the first line under it goes.
func _draw_list_header(left_text: String, right_text: String) -> int:
	var room := ROW_X + ROW_W - 20
	var rw := 0 if right_text.is_empty() else width_of(right_text) + 4
	text(_list_layer, "list_header:left", Rect2(20, 47, room - rw, 16), left_text, INK_BLUE, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
	if rw > 0:
		text(_list_layer, "list_header:right", Rect2(20 + room - rw, 47, rw, 16), right_text, INK, "normal", HORIZONTAL_ALIGNMENT_RIGHT, false)
	return 65


func _draw_list_row(src_id: String, y: int, title: String, sub: String, mark: String, mark_ink: Color, selected: bool, entry_idx: int) -> void:
	_visible_row_hits.append({"rect": Rect2(LIST.position.x + 6, y, LIST.size.x - 12, ROW_PITCH), "entry_idx": entry_idx})
	text(_list_layer, "%s:row_title" % src_id, Rect2(ROW_X, y + 1, ROW_W, 16), title, INK, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
	if not sub.is_empty():
		text(_list_layer, "%s:row_sub" % src_id, Rect2(ROW_X, y + 16, ROW_W - MARK_W, 12), sub, INK_QUIET, "small", HORIZONTAL_ALIGNMENT_LEFT, false)
	if not mark.is_empty():
		text(_list_layer, "%s:row_mark" % src_id, Rect2(ROW_X + ROW_W - MARK_W, y + 16, MARK_W, 12), mark, mark_ink, "small", HORIZONTAL_ALIGNMENT_RIGHT, false)
	if selected:
		arrow_at(_list_layer, Vector2(19, y))


## A list with nothing over it but its heading: rows from the one that keeps the chosen line in sight.
func _draw_plain_list(y: int, rows: Array) -> void:
	var sel := _sel_by_tab[_tab_idx]
	var fits := (LIST_BOTTOM - y) / ROW_PITCH
	var first := clampi(_scroll_by_tab[_tab_idx], maxi(0, sel - fits + 1), mini(sel, maxi(0, rows.size() - fits)))
	_scroll_by_tab[_tab_idx] = first
	for i in range(first, mini(rows.size(), first + fits)):
		var row: Array = rows[i]
		_draw_list_row(str(row[0]), y + (i - first) * ROW_PITCH, str(row[1]), str(row[2]), str(row[3]), row[4] as Color, i == sel, i)
	_mark_more(first > 0, first + fits < rows.size())


func _mark_more(above: bool, below: bool) -> void:
	if above:
		more_mark(_list_layer, Vector2(107, 37), Vector2i.UP)
	if below:
		more_mark(_list_layer, Vector2(107, 286), Vector2i.DOWN)


func _render_empty_list(y: int, tab_id: String) -> void:
	text(_list_layer, "%s:empty" % tab_id, Rect2(20, y + 4, 186, 32), EMPTY_TAB_TEXT, INK_QUIET)
	text(_detail_layer, "%s:detail_empty" % tab_id, Rect2(DETAIL_X, 47, DETAIL_W, 32), EMPTY_TAB_TEXT, INK_QUIET)
	_pages_of_detail = 1


func _say(source: String, label: String, words: String, ink: Color = INK, style: String = "normal") -> void:
	if not words.is_empty():
		_blocks.append({"source": source, "label": label, "words": words, "ink": ink, "style": style})


## The right window: its title, the small line under it, and the blocks _say() gathered, cut into pages where they don't fit.
func _lay_detail(source: String, title: String, sub: String) -> void:
	var y := 47 + text(_detail_layer, "%s:title" % source, Rect2(DETAIL_X, 47, DETAIL_W, 32), title, INK_BLUE)
	if not sub.is_empty():
		y += text(_detail_layer, "%s:sub" % source, Rect2(DETAIL_X, y, DETAIL_W, 26), sub, INK_QUIET, "small")
	y += 4
	var labelled := false
	for b in _blocks:
		labelled = labelled or not str(b["label"]).is_empty()
	var x := DETAIL_X + (LABEL_W if labelled else 0)
	var wide := DETAIL_W - (LABEL_W if labelled else 0)
	# one entry a line: what to draw, and which page it falls on
	var pages: Array = [[]]
	var at := y
	var total := y
	for b in _blocks:
		total += lines_of(str(b["words"]), wide, str(b["style"])).size() * (SMALL_LINE if str(b["style"]) == "small" else LINE) + BLOCK_GAP
	var bottom := DETAIL_BOTTOM if total - BLOCK_GAP <= DETAIL_BOTTOM else DETAIL_BOTTOM - 14
	for b in _blocks:
		var step := SMALL_LINE if str(b["style"]) == "small" else LINE
		var label := str(b["label"])
		for para in str(b["words"]).split("\n"):
			var joint := "\n"
			for ln in lines_of(para, wide, str(b["style"])):
				if at + step > bottom:
					pages.append([])
					at = y
				(pages.back() as Array).append({"b": b, "y": at, "line": ln, "label": label, "joint": joint})
				label = ""
				joint = " "
				at += step
		at += BLOCK_GAP
	_pages_of_detail = pages.size()
	_page_of_detail = clampi(_page_of_detail, 0, _pages_of_detail - 1)
	var page: Array = pages[_page_of_detail]
	var i := 0
	while i < page.size():
		var e: Dictionary = page[i]
		var b: Dictionary = e["b"]
		var said := str(e["line"])
		var n := 1
		while i + n < page.size() and is_same(page[i + n]["b"], b):
			said += str(page[i + n]["joint"]) + str(page[i + n]["line"])
			n += 1
		if not str(e["label"]).is_empty():
			text(_detail_layer, "%s:label" % str(b["source"]), Rect2(DETAIL_X, int(e["y"]) + 2, LABEL_W, 12), str(e["label"]), INK_RED, "small", HORIZONTAL_ALIGNMENT_LEFT, false)
		var step := SMALL_LINE if str(b["style"]) == "small" else LINE
		text(_detail_layer, str(b["source"]), Rect2(x, int(e["y"]), wide, n * step), said, b["ink"] as Color, str(b["style"]))
		i += n
	if _pages_of_detail > 1:
		text(_detail_layer, "%s:page" % source, Rect2(DETAIL.end.x - 62, 276, 36, 12), "%d/%d" % [_page_of_detail + 1, _pages_of_detail], INK_QUIET, "small", HORIZONTAL_ALIGNMENT_RIGHT, false)
		more_mark(_detail_layer, Vector2(DETAIL.end.x - 22, 277), Vector2i.DOWN if _page_of_detail + 1 < _pages_of_detail else Vector2i.UP)


func _render_quests_tab() -> void:
	var cp: Dictionary = _snapshot.get("city_progress", {}) as Dictionary
	var y_top := _draw_list_header(NeighbourhoodsRef.place_name(_place_id), "%d of %d" % [int(cp.get("finished_count", 0)), maxi(1, int(cp.get("total_count", 8)))])
	var quests: Array = _tab_entries[0] as Array
	if quests.is_empty():
		_render_empty_list(y_top, "quests")
		return
	var sel_q := _sel_by_tab[0]
	var sel_blk := 0
	for bi in range(_quest_list_blocks.size()):
		if str(_quest_list_blocks[bi].get("type", "")) == "quest" and int(_quest_list_blocks[bi].get("entry_idx", -1)) == sel_q:
			sel_blk = bi
	var first := clampi(_scroll_by_tab[0], 0, sel_blk)
	if first == sel_blk and first > 0 and str(_quest_list_blocks[first - 1].get("type", "")) == "section":
		first -= 1
	while first < sel_blk and y_top + _list_height(first, sel_blk) > LIST_BOTTOM:
		first += 1
	_scroll_by_tab[0] = first
	var y := y_top
	var shown_to := first
	for bi in range(first, _quest_list_blocks.size()):
		var b: Dictionary = _quest_list_blocks[bi]
		var is_section := str(b.get("type", "")) == "section"
		if y + (SECTION_H + ROW_PITCH if is_section else ROW_PITCH) > LIST_BOTTOM:
			break
		if is_section:
			text(_list_layer, "quests:sec:%s" % str(b["label"]), Rect2(20, y + 3, 186, 12), str(b["label"]), INK_RED, "small", HORIZONTAL_ALIGNMENT_LEFT, false)
			y += SECTION_H
		else:
			var ei := int(b["entry_idx"])
			var q: Dictionary = quests[ei] as Dictionary
			_draw_list_row("quest:%s" % str(q.get("id", "")), y, str(q.get("title", "")), str(q.get("area_name", "")), str(q.get("pill_text", "")), _mark_ink(str(q.get("status", "available"))), ei == sel_q, ei)
			y += ROW_PITCH
		shown_to = bi
	_mark_more(first > 0, shown_to < _quest_list_blocks.size() - 1)

	var sq: Dictionary = quests[sel_q] as Dictionary
	var src := "quest:%s" % str(sq.get("id", ""))
	var st := str(sq.get("status", "available"))
	var next_obj := str(sq.get("next_objective", ""))
	if st == "active":
		_say("%s:now_objective" % src, "NOW", str(sq.get("objective", "")))
		var step := "Step %d of %d" % [mini(int(sq.get("step_index", 0)) + 1, maxi(1, int(sq.get("step_count", 1)))), maxi(1, int(sq.get("step_count", 1)))]
		var pln := str(sq.get("progress_line", ""))
		_say("%s:progress" % src, "", step if pln.is_empty() else "%s\n%s" % [step, pln], INK_GREEN, "small")
		_say("%s:then_objective" % src, "THEN", next_obj, INK_QUIET)
	elif st == "available":
		_say("%s:avail_hint" % src, "NOW", "Speak with %s in %s." % [str(sq.get("giver_name", "")), str(sq.get("area_name", ""))])
		_say("%s:first_objective" % src, "THEN", next_obj, INK_QUIET)
	else:
		var cday := int(sq.get("completed_game_day", 0))
		_say("%s:done" % src, "DONE", ("Day %d" % cday) if cday > 0 else "Completed", INK_GREEN)
	_say("%s:pays_body" % src, "PAYS", str(sq.get("pays_text", "")))
	_say("%s:about_body" % src, "ABOUT", str(sq.get("summary", "")))
	_lay_detail(src, str(sq.get("title", "")), "%s - %s - from %s" % [str(sq.get("kind_label", "Quest")), str(sq.get("area_name", "")), str(sq.get("giver_name", ""))])


func _list_height(from: int, to: int) -> int:
	var h := 0
	for bi in range(from, to + 1):
		h += SECTION_H if str(_quest_list_blocks[bi].get("type", "")) == "section" else ROW_PITCH
	return h


static func _mark_ink(status: String) -> Color:
	match status:
		"completed", "finished": return INK_GREEN
		"active", "entered", "open": return INK_BLUE
		"available": return INK_RED
	return INK_QUIET


func _render_ledger_tab() -> void:
	var cp: Dictionary = _snapshot.get("city_progress", {}) as Dictionary
	var fin_cnt := int(cp.get("finished_count", 0))
	var tot_cnt := int(cp.get("total_count", 0))
	var y := _draw_list_header(NeighbourhoodsRef.place_name(_place_id), "%d of %d" % [fin_cnt, tot_cnt])
	var hoods: Array = _tab_entries[1] as Array
	if hoods.is_empty():
		_render_empty_list(y, "ledger")
		return
	var rows: Array = []
	for h_v in hoods:
		var h: Dictionary = h_v
		var role := str(h.get("role", "inner"))
		var slbl := str(h.get("state_label", "locked"))
		rows.append(["ledger:%s" % str(h.get("area_id", "")), str(h.get("name", "")), "Finale neighbourhood" if role == "finale" else ("Gateway" if role == "gateway" else "Inner neighbourhood"), "DONE" if slbl == "finished" else ("OPEN" if slbl in ["entered", "open"] else "LOCK"), _mark_ink(slbl)])
	_draw_plain_list(y, rows)

	var sh: Dictionary = hoods[_sel_by_tab[1]] as Dictionary
	var aid := str(sh.get("area_id", ""))
	var finale_txt := "Complete" if bool(cp.get("city_complete", false)) else ("Open" if bool(cp.get("finale_open", false)) else "Opens at 5 finished")
	var stats: Array[String] = [
		"Finished: %d of %d neighbourhoods" % [fin_cnt, tot_cnt],
		"Camp stage: %d of 3" % int(cp.get("camp_stage", 0)),
		"Finale: %s" % finale_txt,
		"City ribbon: %s" % ("Earned" if bool(cp.get("has_city_ribbon", false)) else "Not yet earned"),
		"Waypost picks available: %d" % (int(cp.get("first_picks_left", 0)) + int(cp.get("picks_left", 0))),
		"Current trip streak: %d" % int(cp.get("trip_streak", 0)),
	]
	_say("ledger:stats", "CITY", "\n".join(PackedStringArray(stats)))
	var mq_v: Variant = NeighbourhoodsRef.area(aid).get("main_quest", null)
	if mq_v is Dictionary:
		_say("ledger:%s:mq_title" % aid, "QUEST", str((mq_v as Dictionary).get("title", "")), INK_GREEN)
		_say("ledger:%s:mq_sum" % aid, "", str((mq_v as Dictionary).get("summary", "")))
	_lay_detail("ledger:%s" % aid, str(sh.get("name", "")), "%s neighbourhood - Status: %s" % [str(sh.get("role", "inner")).capitalize(), str(sh.get("state_label", "locked")).capitalize()])


## What was written: its text, or its lines one under the other.
static func _body_of(entry: Dictionary) -> String:
	var body := str(entry.get("text", "")).strip_edges()
	if body.is_empty() and entry.get("lines") is Array:
		var joined: Array[String] = []
		for lv in (entry["lines"] as Array):
			joined.append(str(lv))
		body = "\n".join(PackedStringArray(joined))
	return body


func _render_calder_logs_tab() -> void:
	var cl_raw: Dictionary = _snapshot.get("calder_logs", {}) as Dictionary
	var y := _draw_list_header("Dr. Calder's Logs", "%d of %d" % [int(cl_raw.get("found_count", 0)), int(cl_raw.get("total_count", 0))])
	var logs: Array = _tab_entries[2] as Array
	if logs.is_empty():
		_render_empty_list(y, "calder_logs")
		return
	var rows: Array = []
	for le_v in logs:
		var le: Dictionary = le_v
		rows.append(["calder:%s" % str(le.get("entry_id", "")), str(le.get("title", "")), str(le.get("region", "")), "", INK])
	_draw_plain_list(y, rows)

	var sl: Dictionary = logs[_sel_by_tab[2]] as Dictionary
	var src := "calder:%s" % str(sl.get("entry_id", ""))
	var cday := int(sl.get("collected_game_day", 0))
	_say("%s:rule_body" % src, "", str(sl.get("rule", "")).strip_edges(), INK_GREEN)
	_say("%s:body" % src, "", _body_of(sl))
	_lay_detail(src, str(sl.get("title", "")), "%s - Dr. Ruth Calder" % str(sl.get("region", "")) + ((" - Day %d" % cday) if cday > 0 else ""))


func _render_postcards_tab() -> void:
	var pc_raw: Dictionary = _snapshot.get("postcards", {}) as Dictionary
	var y := _draw_list_header(str(pc_raw.get("completion_label", "0/0 Postcards")), "")
	var pcs: Array = _tab_entries[3] as Array
	if pcs.is_empty():
		_render_empty_list(y, "postcards")
		return
	var rows: Array = []
	for pe_v in pcs:
		var pe: Dictionary = pe_v
		var mark := str(pe.get("postmark", ""))
		rows.append(["postcard:%s" % str(pe.get("entry_id", "")), str(pe.get("title", "")).trim_prefix("Postcard — "), mark if not mark.is_empty() else str(pe.get("area_name", "")), "", INK])
	_draw_plain_list(y, rows)

	var sp: Dictionary = pcs[_sel_by_tab[3]] as Dictionary
	var src := "postcard:%s" % str(sp.get("entry_id", ""))
	var meta: Array[String] = []
	for part in [str(sp.get("postmark", "")), str(sp.get("spot_label", "")) if not str(sp.get("spot_label", "")).is_empty() else str(sp.get("area_name", ""))]:
		if not part.is_empty():
			meta.append(part)
	_say("%s:body" % src, "", _body_of(sp))
	if bool(pc_raw.get("completed_all", false)):
		_say("postcard:all_body", "", str(QuestEngineRef.load_lore_dict(_place_id, "postcards.json").get("completion_text", "")).strip_edges(), INK_GREEN)
	_lay_detail(src, str(sp.get("title", "")), " - ".join(PackedStringArray(meta)))


func _render_intel_tab() -> void:
	var city_name := NeighbourhoodsRef.place_name(_place_id)
	var y := _draw_list_header(city_name, "")
	var items: Array = _tab_entries[4] as Array
	var rows: Array = []
	for it_v in items:
		var it: Dictionary = it_v
		rows.append(["intel:%s" % str(it["id"]), str(it["title"]), str(it["sub"]), "", INK])
	_draw_plain_list(y, rows)

	var cur: Dictionary = items[_sel_by_tab[4]] as Dictionary
	var iid := str(cur["id"])
	if iid == "familiarity":
		var fam: Dictionary = cur["data"] as Dictionary
		var lines: Array[String] = [
			"Tier: %s" % str(fam.get("tier", "unknown")).capitalize(),
			"In-game days visited: %d" % int(fam.get("distinct_days", 0)),
			"Wild encounter rate: %d%%" % int(round(float(fam.get("encounter_multiplier", 1.0)) * 100.0)),
			"Milestones: 1 day (Known), 3 days (Familiar), 10 days (Mastered).",
			"Layout & items intel: %s" % ("Active" if bool(fam.get("reveal_layout_and_items", false)) else "Unlocks at 3 days"),
			"Full map & exit intel: %s" % ("Active" if bool(fam.get("reveal_full_map_and_exit", false)) else "Unlocks at 10 days"),
		]
		for li in range(lines.size()):
			_say("intel:fam_%d" % li, "", lines[li], INK if li < 3 else INK_QUIET)
	elif iid == "interiors":
		var cleared: Variant = (cur["data"] as Dictionary).get("cleared_interiors", [])
		for mid in InteriorClearServiceRef.list_meta_interior_ids_for_place(_place_id):
			var is_clr: bool = cleared is Array and (cleared as Array).has(str(mid))
			_say("intel:int_%s" % str(mid), "", "%s - %s" % [_interior_display_name(str(mid)), "Cleared" if is_clr else "Unexplored"], INK_GREEN if is_clr else INK_QUIET)
		if _blocks.is_empty():
			_say("intel:int_none", "", EMPTY_TAB_TEXT, INK_QUIET)
	else:
		for td_v in (cur["data"] as Array):
			var td: Dictionary = td_v
			var ul := bool(td.get("unlocked", false))
			var taught: Array[String] = []
			for mv_v in (td.get("moves", []) if td.get("moves") is Array else []):
				if int(mv_v) > 0:
					taught.append("{move:%d}" % int(mv_v))
			_say("intel:tutor_%s" % str(td.get("interior_id", "")), "", "%s (%s)" % [_interior_display_name(str(td.get("interior_id", ""))), "Unlocked" if ul else "Locked"], INK_GREEN if ul else INK_QUIET)
			if not taught.is_empty():
				_say("intel:tutor_moves", "", "Teaches: %s" % ", ".join(PackedStringArray(taught)), INK if ul else INK_QUIET)
		if _blocks.is_empty():
			_say("intel:tutors_none", "", "No move tutors recorded in %s yet." % city_name, INK_QUIET)
	_lay_detail("intel:%s" % iid, str(cur["title"]), str(cur["sub"]))


## The page covers the whole screen and keeps every click to itself, so this has to be _input: _unhandled_input never sees the mouse (F244).
func _input(event: InputEvent) -> void:
	if not _is_open or not visible:
		return
	if leaves_by_mouse(event):
		_consume()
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
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
					turn_page()
		_consume()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var pt := on_page(mb.position)
			if DETAIL.has_point(pt):
				turn_page()
			for ti in range(TABS.size()):
				if tab_rect(ti).has_point(pt):
					switch_tab(ti)
					break
			for hit in _visible_row_hits:
				if (hit["rect"] as Rect2).has_point(pt):
					select_entry(int(hit["entry_idx"]))
					break
		_consume()
