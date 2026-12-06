class_name StarterPickModal
extends Control

## First-Partner Pick Modal — Emerald 240x160 (x4 -> 960x640) Scene with Yes/No Confirm (Item 127b / Decision 101).
## Displays the three first partners (#328, #607, #856; Decision 108) as Gen 5 sprites over Emerald's grass battle background,
## story text in Emerald's battle text box, and an Emerald B_WIN_YESNO confirm box BEFORE any DB write.

const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")

signal starter_picked(dex: int, pokemon: RefCounted)

const STARTER_DEXES: Array[int] = [328, 607, 856]
const STARTER_LEVEL: int = 5
const INK_DARK := Color8(66, 66, 66, 255); const INK_WHITE := Color8(255, 255, 255, 255)
const SHADOW_LIGHT := Color8(214, 206, 214, 255); const SHADOW_MSG := Color8(107, 90, 115, 255)
const BORDER_SELECT := Color8(255, 115, 49, 255); const BORDER_IDLE := Color8(74, 74, 98, 255)
const PLATE_SELECT := Color8(255, 255, 222, 255); const PLATE_IDLE := Color8(242, 240, 224, 255)

const STARTER_SPECS: Array[Dictionary] = [
	{"dex": 328, "types_short": "Ground", "flavour": "It digs for now. One day it will fly.", "evo_template": "Lv.5  Evolves: Lv.35, Lv.45", "accent": Color8(173, 123, 57, 255)},
	{"dex": 607, "types_short": "Ghost/Fire", "flavour": "It flickers for now. One day it will blaze.", "evo_template": "Lv.5  Evolves: Lv.41, {item:108}", "accent": Color8(231, 115, 82, 255)},
	{"dex": 856, "types_short": "Psychic", "flavour": "Shy for now. One day it will work magic.", "evo_template": "Lv.5  Evolves: Lv.32, Lv.42", "accent": Color8(222, 82, 140, 255)},
]

@onready var emerald_canvas: Control = $EmeraldCanvas
@onready var stage_bg: TextureRect = $EmeraldCanvas/StageBg
@onready var title_banner: NinePatchRect = $EmeraldCanvas/TitleBanner
@onready var partner_cursor: TextureRect = $EmeraldCanvas/PartnerCursor
@onready var bottom_box: Control = $EmeraldCanvas/BottomBox
@onready var confirm_box: NinePatchRect = $EmeraldCanvas/ConfirmBox

var _db: Object = null; var _read_only_preview: bool = false; var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false
var _selected_idx: int = 0; var _confirm_open: bool = false; var _confirm_idx: int = 0; var _confirm_prompt_text: String = ""
var _nodes_built: bool = false; var _slot_buttons: Dictionary = {}; var _sprite_nodes: Dictionary = {}
var _title_text: TextureRect; var _msg_panel_tex: TextureRect; var _story_window: TextureRect
var _confirm_cursor: TextureRect; var _yes_btn: Button; var _no_btn: Button
var _screenshot_mode: bool = false; var _screenshot_path: String = ""; var _screenshot_target_frames: int = 10; var _screenshot_frames: int = 0

static func should_show_starter_pick(db: Object) -> bool:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")): return false
	if int((db.call("get_battle_settings") as Dictionary).get("starter_chosen", 0)) != 0: return false
	return (db.call("get_party") as Array).is_empty()

static func create_starter_instance(dex: int, rng: RandomNumberGenerator = null, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> RefCounted:
	if not STARTER_DEXES.has(dex): return null
	return PokemonRef.generate_wild(dex, STARTER_LEVEL, rng, {"ability_slot": 0, "stamina": 100, "ball_item_id": 4, "caught_category": "home_garden", "caught_game_day": 1, "cache_dir": cache_dir})

static func commit_starter_choice(db: Object, dex: int, rng: RandomNumberGenerator = null, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	if not STARTER_DEXES.has(dex): return {"ok": false, "error": "invalid_starter_dex"}
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")): return {"ok": false, "error": "database_not_open"}
	if not should_show_starter_pick(db): return {"ok": false, "error": "already_chosen"}
	var inst: RefCounted = create_starter_instance(dex, rng, cache_dir)
	if inst == null: return {"ok": false, "error": "failed_to_create_starter"}
	var own_tx: bool = not bool(db.get("_in_transaction"))
	if own_tx and not bool(db.call("begin_transaction")): return {"ok": false, "error": str(db.get("last_error"))}
	var ok: bool = bool(db.call("save_pokemon_instance", inst)) and bool(db.call("set_party_slot", 0, str(inst.get("uid")))) \
		and bool(db.call("mark_pokedex_caught", dex, 0, 0, "home_garden", 1)) and bool(db.call("save_battle_settings", {"starter_chosen": 1, "starter_dex": dex}))
	if own_tx:
		if ok: db.call("commit_transaction")
		else: db.call("rollback_transaction")
	return {"ok": true, "dex": dex, "uid": str(inst.get("uid")), "pokemon": inst} if ok else {"ok": false, "error": str(db.get("last_error"))}

static func _measure_bottom_row(tex: Texture2D) -> int:
	if tex == null: return 75
	var img := tex.get_image()
	if img == null or img.is_empty(): return 75
	for y in range(img.get_height() - 1, -1, -1):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.01: return y
	return 75

func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null: owner.release_focus()

func _mk_tex(parent: Node, n: String, r: Rect2, keep: bool = false, clip: bool = false) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = n; tr.position = r.position; tr.size = r.size; tr.clip_contents = clip
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if keep: tr.stretch_mode = TextureRect.STRETCH_KEEP
	else: tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE
	parent.add_child(tr); return tr

func _solid_box_tex(w: int, h: int, fill: Color, border: Color) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(fill)
	for x in range(w): img.set_pixel(x, 0, border); img.set_pixel(x, h - 1, border)
	for y in range(h): img.set_pixel(0, y, border); img.set_pixel(w - 1, y, border)
	return ImageTexture.create_from_image(img)

func _ready() -> void:
	position = Vector2.ZERO; size = Vector2(960.0, 640.0)
	_build_nodes_once(); _populate_view(); _release_stale_focus(); select_index(0)

func _build_nodes_once() -> void:
	if _nodes_built or not is_node_ready(): return
	_nodes_built = true
	_title_text = _mk_tex(title_banner, "TitleText", Rect2(8, 5, 192, 12), true)
	_msg_panel_tex = _mk_tex(bottom_box, "PanelTex", Rect2(0, 0, 240, 48))
	_story_window = _mk_tex(bottom_box, "StoryWindow", Rect2(16, 8, 208, 32), true, true)
	_slot_buttons.clear(); _sprite_nodes.clear()
	for idx in range(STARTER_SPECS.size()):
		var dex := int(STARTER_SPECS[idx]["dex"]); var slot := emerald_canvas.get_node_or_null("Slot_%d" % dex) as Button
		if slot == null: continue
		slot.focus_mode = Control.FOCUS_NONE; _slot_buttons[dex] = slot
		_sprite_nodes[dex] = _mk_tex(slot, "SpriteRect", Rect2(-14, -14, 96, 96))
		_mk_tex(slot, "PlateBg", Rect2(0, 61, 68, 21)); _mk_tex(slot, "NameTex", Rect2(2, 63, 64, 10), true, true); _mk_tex(slot, "TypeTex", Rect2(2, 72, 64, 9), true, true)
		slot.pressed.connect(_on_slot_pressed.bind(idx)); slot.mouse_entered.connect(_on_slot_hovered.bind(idx))
	_confirm_cursor = _mk_tex(confirm_box, "ConfirmCursor", Rect2(6, 8, 8, 16))
	for spec in [["YesButton", Vector2(14, 8), _on_confirm_yes_pressed, 0], ["NoButton", Vector2(14, 22), _on_confirm_no_pressed, 1]]:
		var b := Button.new(); b.name = str(spec[0]); b.position = spec[1] as Vector2; b.size = Vector2(36, 14)
		b.focus_mode = Control.FOCUS_NONE; b.flat = true; _mk_tex(b, "LabelTex", Rect2(0, 1, 36, 12), true)
		b.pressed.connect(spec[2] as Callable); b.mouse_entered.connect(_set_confirm_index.bind(int(spec[3]))); confirm_box.add_child(b)
		if int(spec[3]) == 0: _yes_btn = b
		else: _no_btn = b

func _populate_view() -> void:
	if not _nodes_built: return
	stage_bg.texture = AssetDBRef.battle_ui_texture("bg/grass.png", _cache_dir, _no_rom)
	var wf := AssetDBRef.battle_ui_texture("hud/window_frame.png", _cache_dir, _no_rom); var fb_wf := _solid_box_tex(24, 24, Color8(248, 248, 248, 255), INK_DARK)
	title_banner.texture = wf if wf != null else fb_wf; confirm_box.texture = wf if wf != null else fb_wf
	_title_text.texture = EmeraldFontRef.render_text_texture("THE TENTH SPRING — CHOOSE A PARTNER", INK_DARK, SHADOW_LIGHT, "small", 192, 10, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	var tb_tex := AssetDBRef.battle_ui_texture("hud/textbox_msg.png", _cache_dir, _no_rom)
	_msg_panel_tex.texture = tb_tex if tb_tex != null else _solid_box_tex(240, 48, Color8(107, 165, 165, 255), Color8(214, 74, 57, 255))
	var cur_tex := AssetDBRef.battle_ui_texture("hud/cursor_arrow.png", _cache_dir, _no_rom)
	partner_cursor.texture = cur_tex if cur_tex != null else EmeraldFontRef.render_text_texture("▶", INK_DARK, SHADOW_LIGHT, "normal", 8, 16, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	_confirm_cursor.texture = partner_cursor.texture
	(_yes_btn.get_node("LabelTex") as TextureRect).texture = EmeraldFontRef.render_text_texture("YES", INK_DARK, SHADOW_LIGHT, "small", 36, 12, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	(_no_btn.get_node("LabelTex") as TextureRect).texture = EmeraldFontRef.render_text_texture("NO", INK_DARK, SHADOW_LIGHT, "small", 36, 12, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	for idx in range(STARTER_SPECS.size()):
		var spec: Dictionary = STARTER_SPECS[idx]; var dex := int(spec["dex"]); var slot: Button = _slot_buttons.get(dex, null) as Button
		if slot == null: continue
		var sp: TextureRect = _sprite_nodes[dex] as TextureRect; var tex := AssetDBRef.sprite_front(dex, false, "", _cache_dir, _no_rom)
		sp.texture = tex; sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; sp.position = Vector2(-14.0, float(60 - (_measure_bottom_row(tex) + 1)))
		var sp_name := TextTokensRef.resolve("{species:%d}" % dex, _cache_dir)
		slot.set_meta("resolved_name", sp_name); slot.set_meta("resolved_evo", TextTokensRef.resolve(str(spec["evo_template"]), _cache_dir))
		(slot.get_node("NameTex") as TextureRect).texture = EmeraldFontRef.render_text_texture(sp_name, INK_DARK, SHADOW_LIGHT, "small", 64, 10, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
		(slot.get_node("TypeTex") as TextureRect).texture = EmeraldFontRef.render_text_texture(str(spec["types_short"]), spec["accent"] as Color, SHADOW_LIGHT, "small", 64, 9, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	_refresh_visuals()

func _refresh_visuals() -> void:
	if not _nodes_built: return
	for idx in range(STARTER_SPECS.size()):
		var slot: Button = _slot_buttons.get(int(STARTER_SPECS[idx]["dex"]), null) as Button
		if slot == null: continue
		var sel := (idx == _selected_idx)
		(slot.get_node("PlateBg") as TextureRect).texture = _solid_box_tex(68, 21, PLATE_SELECT if sel else PLATE_IDLE, BORDER_SELECT if sel else BORDER_IDLE)
		if sel: partner_cursor.position = Vector2(slot.position.x - 8.0, slot.position.y + 64.0)
	var spec: Dictionary = STARTER_SPECS[clampi(_selected_idx, 0, STARTER_SPECS.size() - 1)]
	var sp_name := TextTokensRef.resolve("{species:%d}" % int(spec["dex"]), _cache_dir)
	partner_cursor.visible = not _confirm_open; confirm_box.visible = _confirm_open
	if _confirm_open:
		_confirm_prompt_text = "Do you choose %s?" % sp_name
		_confirm_cursor.position = Vector2(6.0, 8.0 if _confirm_idx == 0 else 22.0)
		_story_window.texture = EmeraldFontRef.render_text_texture("%s\nThis first-partner choice is permanent." % _confirm_prompt_text, INK_WHITE, SHADOW_MSG, "small", 208, 15, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
	else:
		_confirm_prompt_text = ""
		_story_window.texture = EmeraldFontRef.render_text_texture("%s\n%s" % [str(spec["flavour"]), TextTokensRef.resolve(str(spec["evo_template"]), _cache_dir)], INK_WHITE, SHADOW_MSG, "small", 208, 15, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)

func select_index(idx: int) -> void: _selected_idx = posmod(idx, STARTER_SPECS.size()); _refresh_visuals()
func get_selected_index() -> int: return _selected_idx
func get_selected_dex() -> int: return int(STARTER_SPECS[clampi(_selected_idx, 0, STARTER_SPECS.size() - 1)]["dex"])
func is_confirm_open() -> bool: return _confirm_open
func get_confirm_index() -> int: return _confirm_idx
func get_confirm_prompt_text() -> String: return _confirm_prompt_text
func open_confirm_for_selected() -> void: _confirm_open = true; _confirm_idx = 0; _refresh_visuals()
func cancel_confirm() -> void: _confirm_open = false; _confirm_idx = 0; _refresh_visuals()
func _set_confirm_index(idx: int) -> void:
	if _confirm_open: _confirm_idx = posmod(idx, 2); _refresh_visuals()

func open_for_db(db: Object = null, read_only_preview: bool = false, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> void:
	_db = db; _read_only_preview = read_only_preview; _cache_dir = cache_dir; _no_rom = no_rom
	_confirm_open = false; _confirm_idx = 0; _build_nodes_once(); _populate_view(); visible = true; _release_stale_focus(); select_index(0)

func choose_starter(dex: int, rng: RandomNumberGenerator = null) -> Dictionary:
	if not STARTER_DEXES.has(dex): return {"ok": false, "error": "invalid_starter_dex"}
	_confirm_open = false; _confirm_idx = 0
	if _read_only_preview or _db == null:
		var preview_inst: RefCounted = create_starter_instance(dex, rng, _cache_dir)
		_refresh_visuals(); starter_picked.emit(dex, preview_inst)
		if not _read_only_preview: visible = false
		return {"ok": true, "dex": dex, "pokemon": preview_inst, "read_only": true}
	var res: Dictionary = commit_starter_choice(_db, dex, rng, _cache_dir)
	if bool(res.get("ok", false)): visible = false; starter_picked.emit(dex, res.get("pokemon", null))
	return res

func get_layout_rects() -> Dictionary:
	var slots: Dictionary = {}; var sprites: Dictionary = {}
	for dex in STARTER_DEXES:
		var sl: Button = _slot_buttons.get(dex, emerald_canvas.get_node_or_null("Slot_%d" % dex)) as Button
		if sl != null:
			slots[dex] = sl.get_rect()
			var sr: TextureRect = _sprite_nodes.get(dex, sl.get_node_or_null("SpriteRect")) as TextureRect
			if sr != null: sprites[dex] = sr.get_rect()
	return {"root": Rect2(position, size), "emerald_canvas": Rect2(emerald_canvas.position, emerald_canvas.size), "emerald_scale": emerald_canvas.scale, "stage_bg": stage_bg.get_rect(), "bottom_box": bottom_box.get_rect(), "confirm_box": confirm_box.get_rect(), "slots": slots, "sprites": sprites}

func _on_slot_hovered(idx: int) -> void:
	if not _confirm_open: select_index(idx)
func _on_slot_pressed(idx: int) -> void:
	if not _confirm_open: select_index(idx); open_confirm_for_selected()
func _on_confirm_yes_pressed() -> void:
	if _confirm_open: choose_starter(get_selected_dex())
func _on_confirm_no_pressed() -> void:
	if _confirm_open: cancel_confirm()

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _screenshot_mode or not (event is InputEventKey): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo: return
	if _confirm_open:
		match ke.keycode:
			KEY_UP, KEY_W, KEY_DOWN, KEY_S, KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D: _set_confirm_index(1 - _confirm_idx)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
				if _confirm_idx == 0: choose_starter(get_selected_dex())
				else: cancel_confirm()
			KEY_ESCAPE, KEY_X: cancel_confirm()
			_: return
		get_viewport().set_input_as_handled(); return
	match ke.keycode:
		KEY_LEFT, KEY_A: select_index(_selected_idx - 1)
		KEY_RIGHT, KEY_D: select_index(_selected_idx + 1)
		KEY_1: select_index(0)
		KEY_2: select_index(1)
		KEY_3: select_index(2)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: open_confirm_for_selected()
		KEY_ESCAPE, KEY_X: pass
		_: return
	get_viewport().set_input_as_handled()

func setup_screenshot(path: String, frames: int = 10) -> void:
	_screenshot_mode = true; _screenshot_path = path; _screenshot_target_frames = maxi(1, frames); _screenshot_frames = 0
	if not RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw): RenderingServer.frame_post_draw.connect(_on_frame_post_draw)

func _on_frame_post_draw() -> void:
	if not _screenshot_mode: return
	_screenshot_frames += 1
	if _screenshot_frames < _screenshot_target_frames: return
	_screenshot_mode = false
	var img: Image = get_viewport().get_texture().get_image()
	if img != null and not img.is_empty() and img.save_png(_screenshot_path) == OK:
		print("SCREENSHOT_SAVED %s" % _screenshot_path.get_file()); get_tree().quit(0)
	else: printerr("[FAIL] Failed to save starter screenshot"); get_tree().quit(1)
