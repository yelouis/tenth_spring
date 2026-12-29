class_name RomScreen
extends Control

## Decision 102 (Item 126 / M187): First-run & version-upgrade ROM Setup Screen.
## 960 x 640 layout, F137 strict screen keyboard ownership (FOCUS_NONE on every button),
## private user://rom_sources.cfg storage, and ZERO filesystem path display anywhere.

const RomImporterRef := preload("res://rom/importer.gd")

signal import_completed(result: Dictionary)

const DawnPicture := preload("res://ui/dawn_picture.gd")

const COLOR_INK := Color8(64, 60, 88)
const COLOR_MUTED := Color8(104, 102, 132)
const COLOR_OK := Color8(24, 120, 64)
const COLOR_ERR := Color8(192, 48, 40)
const COLOR_PICK := Color8(240, 136, 48)          # the games' colour for what is picked
const COLOR_FAINT := Color8(168, 168, 188)

const PREVIEW_PRESETS := {
	"empty": {
		"gba_ok": false, "bw_ok": false, "imp": false, "sel": 0, "pct": 0.0,
		"reason": "First-time setup — select your US Emerald and Black or White files to begin.",
		"gba": ["Not selected", "muted"], "bw": ["Not selected", "muted"],
		"stage": "Ready — choose both files above to enable Import.",
	},
	"one_chosen": {
		"gba_ok": true, "bw_ok": false, "imp": false, "sel": 1, "pct": 0.0,
		"reason": "First-time setup — select your US Emerald and Black or White files to begin.",
		"gba": ["US Emerald ROM verified (BPEE)", "ok"], "bw": ["Not selected", "muted"],
		"stage": "1 of 2 files verified — choose your Black or White file to continue.",
	},
	"importing": {
		"gba_ok": true, "bw_ok": true, "imp": true, "sel": 2, "pct": 58.0,
		"reason": "Importing game assets once into your local cache on this computer.",
		"gba": ["US Emerald ROM verified (BPEE)", "ok"], "bw": ["US Black ROM verified (IRBO)", "ok"],
		"stage": "Importing creature sprites (324 / 649)…",
	},
	"wrong_file": {
		"gba_ok": true, "bw_ok": false, "imp": false, "sel": 1, "pct": 0.0,
		"reason": "First-time setup — select your US Emerald and Black or White files to begin.",
		"gba": ["US Emerald ROM verified (BPEE)", "ok"],
		"bw": ["Refused: Unsupported ROM game code 'IREO': expected Pokémon Black (IRBO) or Pokémon White (IRAO) USA.", "err"],
		"stage": "Select a valid US Black or White file to enable Import.",
	},
}

var _cache_dir: String = RomImporterRef.DEFAULT_CACHE_DIR
var _cfg_path: String = RomImporterRef.ROM_SOURCES_CFG_PATH
var _allow_test_user_dir: bool = false
var _gba_path: String = ""
var _bw_path: String = ""
var _gba_valid: bool = false
var _bw_valid: bool = false
var _pending_slot: String = ""
var _selected_idx: int = 0
var _is_importing: bool = false
var _active_job: Dictionary = {}
var _test_import_hook: Callable = Callable()
var _screenshot_mode: bool = false
var _screenshot_path: String = ""
var _screenshot_target_frames: int = 10
var _screenshot_frames: int = 0

var _reason_label: Label = null
var _gba_row: Panel = null
var _bw_row: Panel = null
var _gba_status_label: Label = null
var _bw_status_label: Label = null
var _choose_gba_btn: Button = null
var _choose_bw_btn: Button = null
var _stage_label: Label = null
var _progress_bar: ProgressBar = null
var _import_btn: Button = null
var _file_dialog: FileDialog = null
var _action_buttons: Array[Button] = []
var _nodes_bound: bool = false


func _ready() -> void:
	position = Vector2.ZERO; size = Vector2(960.0, 640.0)
	_open_dawn(); _bind_nodes(); _release_stale_focus(); _refresh_visuals()


## The title's hill under fog, behind the board. This is the one screen that runs before the ROM's own letters and frames are there to borrow.
func _open_dawn() -> void:
	var dawn := DawnPicture.new()
	dawn.scale = Vector2(4.0, 4.0)
	add_child(dawn); move_child(dawn, 1)
	dawn.hide_walker(); dawn.set_mood("fog")


func _bind_nodes() -> void:
	if _nodes_bound: return
	_nodes_bound = true
	_reason_label = get_node_or_null("MainPanel/ReasonBanner/ReasonLabel") as Label
	_gba_row = get_node_or_null("MainPanel/GbaRowPanel") as Panel
	_bw_row = get_node_or_null("MainPanel/BwRowPanel") as Panel
	_gba_status_label = get_node_or_null("MainPanel/GbaRowPanel/GbaStatusLabel") as Label
	_bw_status_label = get_node_or_null("MainPanel/BwRowPanel/BwStatusLabel") as Label
	_choose_gba_btn = get_node_or_null("MainPanel/GbaRowPanel/ChooseGbaButton") as Button
	_choose_bw_btn = get_node_or_null("MainPanel/BwRowPanel/ChooseBwButton") as Button
	_stage_label = get_node_or_null("MainPanel/ProgressPanel/StageLabel") as Label
	_progress_bar = get_node_or_null("MainPanel/ProgressPanel/ImportProgressBar") as ProgressBar
	_import_btn = get_node_or_null("MainPanel/ImportButton") as Button
	_file_dialog = get_node_or_null("RomFileDialog") as FileDialog
	_action_buttons = [_choose_gba_btn, _choose_bw_btn, _import_btn]
	for i in range(_action_buttons.size()):
		var b := _action_buttons[i]
		if b != null:
			b.focus_mode = Control.FOCUS_NONE
			b.mouse_entered.connect(_on_button_hovered.bind(i))
	if _choose_gba_btn != null: _choose_gba_btn.pressed.connect(_on_choose_pressed.bind("gba"))
	if _choose_bw_btn != null: _choose_bw_btn.pressed.connect(_on_choose_pressed.bind("bw"))
	if _import_btn != null: _import_btn.pressed.connect(_on_import_pressed)
	if _file_dialog != null:
		_file_dialog.use_native_dialog = (DisplayServer.get_name() != "headless")
		_file_dialog.file_selected.connect(_on_file_dialog_selected)


func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null: owner.release_focus()


func open_gate(cache_dir: String = RomImporterRef.DEFAULT_CACHE_DIR, cfg_path: String = RomImporterRef.ROM_SOURCES_CFG_PATH, allow_test_user_dir: bool = false, gate_info: Dictionary = {}) -> void:
	_bind_nodes()
	_cache_dir = cache_dir; _cfg_path = cfg_path; _allow_test_user_dir = allow_test_user_dir
	_gba_path = ""; _bw_path = ""; _gba_valid = false; _bw_valid = false
	_is_importing = false; _active_job = {}; _test_import_hook = Callable()
	if _reason_label != null:
		var r := str(gate_info.get("reason", "")).strip_edges()
		_reason_label.text = r if not r.is_empty() else "Both game files are needed before opening your save."
	_set_status_label(_gba_status_label, "Not selected", COLOR_MUTED)
	_set_status_label(_bw_status_label, "Not selected", COLOR_MUTED)
	if _progress_bar != null: _progress_bar.value = 0.0
	if _stage_label != null: _stage_label.text = "Ready — choose both files above to enable Import."
	var saved := RomImporterRef.load_saved_rom_sources(_cfg_path)
	var sg := str(saved.get("gba_path", "")).strip_edges()
	var sb := str(saved.get("bw_path", "")).strip_edges()
	if not sg.is_empty() and FileAccess.file_exists(sg): select_gba_file(sg)
	if not sb.is_empty() and FileAccess.file_exists(sb): select_bw_file(sb)
	var gv: Variant = gate_info.get("gba_valid", null)
	if gv is Dictionary and not bool((gv as Dictionary).get("ok", true)) and not _gba_valid:
		_set_status_label(_gba_status_label, "Refused: %s" % str((gv as Dictionary).get("error", "Invalid file.")), COLOR_ERR)
	var bv: Variant = gate_info.get("bw_valid", null)
	if bv is Dictionary and not bool((bv as Dictionary).get("ok", true)) and not _bw_valid:
		_set_status_label(_bw_status_label, "Refused: %s" % str((bv as Dictionary).get("error", "Invalid file.")), COLOR_ERR)
	_selected_idx = 0 if not _gba_valid else (1 if not _bw_valid else 2)
	visible = true; _release_stale_focus(); _refresh_visuals()


func start_auto_import(gba_path: String, bw_path: String, cache_dir: String = RomImporterRef.DEFAULT_CACHE_DIR, cfg_path: String = RomImporterRef.ROM_SOURCES_CFG_PATH, allow_test_user_dir: bool = false) -> void:
	open_gate(cache_dir, cfg_path, allow_test_user_dir, {"reason": "Importing game assets into your local cache…"})
	select_gba_file(gba_path); select_bw_file(bw_path)
	if _gba_valid and _bw_valid: _begin_import()


func select_gba_file(path: String) -> Dictionary:
	_bind_nodes()
	var res := RomImporterRef.validate_gba_rom_file(path, _allow_test_user_dir)
	if bool(res.get("ok", false)):
		_gba_path = path.strip_edges(); _gba_valid = true
		_set_status_label(_gba_status_label, str(res.get("status_label", "US Emerald ROM verified (BPEE)")), COLOR_OK)
		RomImporterRef.save_rom_sources(_gba_path, _bw_path, _cfg_path)
		_selected_idx = 2 if _bw_valid else 1
	else:
		_gba_path = ""; _gba_valid = false
		_set_status_label(_gba_status_label, "Refused: %s" % RomImporterRef.sanitize_no_path_leak(str(res.get("error", "Invalid GBA ROM.")), [path]), COLOR_ERR)
	_refresh_visuals(); return res


func select_bw_file(path: String) -> Dictionary:
	_bind_nodes()
	var res := RomImporterRef.validate_bw_rom_file(path, _allow_test_user_dir)
	if bool(res.get("ok", false)):
		_bw_path = path.strip_edges(); _bw_valid = true
		_set_status_label(_bw_status_label, str(res.get("status_label", "US Black/White ROM verified")), COLOR_OK)
		RomImporterRef.save_rom_sources(_gba_path, _bw_path, _cfg_path)
		if _gba_valid: _selected_idx = 2
	else:
		_bw_path = ""; _bw_valid = false
		_set_status_label(_bw_status_label, "Refused: %s" % RomImporterRef.sanitize_no_path_leak(str(res.get("error", "Invalid DS ROM.")), [path]), COLOR_ERR)
	_refresh_visuals(); return res


func set_test_ready_for_input(on_import_cb: Callable) -> void:
	_bind_nodes(); _gba_valid = true; _bw_valid = true; _is_importing = false; _test_import_hook = on_import_cb
	_set_status_label(_gba_status_label, "US Emerald ROM verified (BPEE)", COLOR_OK)
	_set_status_label(_bw_status_label, "US Black ROM verified (IRBO)", COLOR_OK)
	_refresh_visuals()


func _color_for_tone(tone: String) -> Color:
	return COLOR_OK if tone == "ok" else (COLOR_ERR if tone == "err" else COLOR_MUTED)


func apply_preview_state(stage: String) -> void:
	_bind_nodes(); _active_job = {}; _gba_path = ""; _bw_path = ""
	var key := stage.strip_edges().to_lower()
	var p: Dictionary = PREVIEW_PRESETS.get(key, PREVIEW_PRESETS["empty"])
	_gba_valid = bool(p["gba_ok"]); _bw_valid = bool(p["bw_ok"]); _is_importing = bool(p["imp"]); _selected_idx = int(p["sel"])
	if _reason_label != null: _reason_label.text = str(p["reason"])
	_set_status_label(_gba_status_label, str(p["gba"][0]), _color_for_tone(str(p["gba"][1])))
	_set_status_label(_bw_status_label, str(p["bw"][0]), _color_for_tone(str(p["bw"][1])))
	if _progress_bar != null: _progress_bar.value = float(p["pct"])
	if _stage_label != null: _stage_label.text = str(p["stage"])
	_refresh_visuals()


func get_selected_index() -> int: return _selected_idx


func _set_status_label(lbl: Label, text: String, col: Color) -> void:
	if lbl != null: lbl.text = text; lbl.add_theme_color_override("font_color", col)


func _flat(bg: Color, edge: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg; sb.border_color = edge; sb.set_border_width_all(4)
	sb.set_corner_radius_all(4); sb.corner_detail = 1; sb.anti_aliasing = false; return sb


func _make_btn_style(selected: bool, disabled_flag: bool, is_primary: bool) -> StyleBoxFlat:
	if disabled_flag: return _flat(Color8(228, 228, 236), Color8(200, 200, 216))
	if selected: return _flat(Color8(255, 236, 196), COLOR_PICK)
	return _flat(Color8(208, 240, 208) if is_primary else Color8(248, 248, 248), Color8(88, 168, 104) if is_primary else Color8(136, 128, 176))


func _make_row_style(highlighted: bool) -> StyleBoxFlat:
	return _flat(Color8(255, 250, 236), COLOR_PICK) if highlighted else _flat(Color8(236, 238, 248), Color8(176, 180, 208))


func _refresh_visuals() -> void:
	var can_import := _gba_valid and _bw_valid and not _is_importing
	if _choose_gba_btn != null: _choose_gba_btn.disabled = _is_importing
	if _choose_bw_btn != null: _choose_bw_btn.disabled = _is_importing
	if _import_btn != null:
		_import_btn.disabled = not can_import
		_import_btn.text = "Importing…" if _is_importing else "Import"
	if _stage_label != null and not _is_importing and _progress_bar != null and _progress_bar.value <= 0.0:
		if can_import: _stage_label.text = "Both files verified — press Import to build your local cache."
		elif _gba_valid or _bw_valid: _stage_label.text = "1 of 2 files verified — choose the remaining file to enable Import."
		else: _stage_label.text = "Ready — choose both files above to enable Import."
	if _selected_idx < 0 or _selected_idx >= _action_buttons.size() or _action_buttons[_selected_idx] == null or _action_buttons[_selected_idx].disabled:
		for i in range(_action_buttons.size()):
			if _action_buttons[i] != null and not _action_buttons[i].disabled: _selected_idx = i; break
	if _gba_row != null: _gba_row.add_theme_stylebox_override("panel", _make_row_style(not _is_importing and _selected_idx == 0))
	if _bw_row != null: _bw_row.add_theme_stylebox_override("panel", _make_row_style(not _is_importing and _selected_idx == 1))
	for i in range(_action_buttons.size()):
		var b := _action_buttons[i]
		if b == null: continue
		var st := _make_btn_style(not _is_importing and i == _selected_idx and not b.disabled, b.disabled, i == 2)
		for k in ["font_color", "font_hover_color", "font_pressed_color"]: b.add_theme_color_override(k, COLOR_INK)
		b.add_theme_color_override("font_disabled_color", COLOR_FAINT)
		b.add_theme_stylebox_override("normal", st); b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("pressed", st); b.add_theme_stylebox_override("disabled", _make_btn_style(false, true, i == 2))


func _move_selection(delta: int) -> void:
	if _is_importing or _action_buttons.is_empty(): return
	var n := _action_buttons.size()
	for step in range(1, n + 1):
		var cand := posmod(_selected_idx + delta * step, n)
		if _action_buttons[cand] != null and not _action_buttons[cand].disabled:
			_selected_idx = cand; _refresh_visuals(); return


func _on_button_hovered(idx: int) -> void:
	if not _is_importing and idx >= 0 and idx < _action_buttons.size() and _action_buttons[idx] != null and not _action_buttons[idx].disabled:
		_selected_idx = idx; _refresh_visuals()


func _on_choose_pressed(slot: String) -> void:
	if _is_importing or _file_dialog == null: return
	_pending_slot = slot
	_file_dialog.title = "Choose Pokémon Emerald (USA) ROM (.gba)" if slot == "gba" else "Choose Pokémon Black or White (USA) ROM (.nds)"
	_file_dialog.filters = PackedStringArray(["*.gba ; Game Boy Advance ROM"] if slot == "gba" else ["*.nds ; Nintendo DS ROM"])
	_file_dialog.popup_centered()


func _on_file_dialog_selected(path: String) -> void:
	if _pending_slot == "gba": select_gba_file(path)
	elif _pending_slot == "bw": select_bw_file(path)
	_pending_slot = ""


func _on_import_pressed() -> void:
	if _is_importing or not (_gba_valid and _bw_valid): return
	if _test_import_hook.is_valid(): _test_import_hook.call(); return
	_begin_import()


func _begin_import() -> void:
	var job := RomImporterRef.begin_unified_import(_gba_path, _bw_path, _cache_dir, _allow_test_user_dir)
	if not bool(job.get("ok", false)):
		_is_importing = false
		if _stage_label != null: _stage_label.text = "Import failed: %s" % str(job.get("error", "Unknown error."))
		_refresh_visuals(); return
	_active_job = job; _is_importing = true
	if _progress_bar != null: _progress_bar.value = 2.0
	if _stage_label != null: _stage_label.text = str(job.get("stage_label", "Importing map tiles and field effects…"))
	_refresh_visuals()


func _process(_delta: float) -> void:
	if not _is_importing or _active_job.is_empty(): return
	RomImporterRef.step_unified_import(_active_job, 16)
	if _progress_bar != null: _progress_bar.value = clampf(float(_active_job.get("progress", 0.0)), 0.0, 100.0)
	if _stage_label != null: _stage_label.text = str(_active_job.get("stage_label", ""))
	if bool(_active_job.get("done", false)):
		var ok := bool(_active_job.get("ok", false))
		var fin := _active_job.duplicate(false); _active_job = {}; _is_importing = false
		if ok and RomImporterRef.is_cache_complete(_cache_dir):
			RomImporterRef.save_rom_sources(_gba_path, _bw_path, _cfg_path)
			_refresh_visuals(); import_completed.emit({"ok": true, "cache_dir": _cache_dir, "manifest": fin.get("manifest", {})})
		else:
			if _stage_label != null: _stage_label.text = "Import failed: %s" % str(fin.get("error", "Cache verification failed after import."))
			_refresh_visuals()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _screenshot_mode or _is_importing or not (event is InputEventKey): return
	if _file_dialog != null and _file_dialog.visible: return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo: return
	match ke.keycode:
		KEY_UP, KEY_W, KEY_LEFT, KEY_A: _move_selection(-1)
		KEY_DOWN, KEY_S, KEY_RIGHT, KEY_D: _move_selection(1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			if _selected_idx >= 0 and _selected_idx < _action_buttons.size() and _action_buttons[_selected_idx] != null and not _action_buttons[_selected_idx].disabled:
				_action_buttons[_selected_idx].pressed.emit()
		KEY_ESCAPE, KEY_X: pass
		_: return
	get_viewport().set_input_as_handled()


func setup_screenshot(path: String, frames: int = 10) -> void:
	_screenshot_mode = true; _screenshot_path = path; _screenshot_target_frames = maxi(1, frames); _screenshot_frames = 0
	if not RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
		RenderingServer.frame_post_draw.connect(_on_frame_post_draw)


func _on_frame_post_draw() -> void:
	if not _screenshot_mode: return
	_screenshot_frames += 1
	if _screenshot_frames < _screenshot_target_frames: return
	_screenshot_mode = false
	var img: Image = get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		var err: int = img.save_png(_screenshot_path)
		if err != OK: printerr("[FAIL] Failed to save ROM screen screenshot: %d" % err); get_tree().quit(1); return
		print("SCREENSHOT_SAVED %s" % _screenshot_path.get_file()); get_tree().quit(0)
	else:
		printerr("[FAIL] Viewport texture returned empty image"); get_tree().quit(1)
