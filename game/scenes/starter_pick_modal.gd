class_name StarterPickModal
extends Control

# First-Partner Pick Modal — Ghosts from the Fog (Plan §5.4, Item 123, Decision 84).
# Appears once when DB party is empty and battle_settings.starter_chosen == 0.
# 960 x 640 layout: three 248 x 320 side-by-side cards with 96 x 96 nearest sprites.
# All species/item names resolve at runtime via TextTokens.resolve (zero names in repo).

const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")

signal starter_picked(dex: int, pokemon: RefCounted)

const STARTER_DEXES: Array[int] = [607, 708, 592]
const STARTER_LEVEL: int = 5
const CARD_SIZE: Vector2 = Vector2(248.0, 320.0)
const SPRITE_SIZE: Vector2 = Vector2(96.0, 96.0)
const STARTER_SPECS: Array[Dictionary] = [
	{"dex": 607, "types_label": "Ghost / Fire  •  Lv. 5", "flavour": "A quiet flame that drifted out of the fog into your garden.", "evo_template": "Evolves: Lv. 41, then {item:108}", "accent": Color(0.84, 0.44, 0.30, 1.0)},
	{"dex": 708, "types_label": "Ghost / Grass  •  Lv. 5", "flavour": "A small stump spirit that wandered out of the receding fog.", "evo_template": "Evolves: {item:2160}", "accent": Color(0.38, 0.76, 0.46, 1.0)},
	{"dex": 592, "types_label": "Water / Ghost  •  Lv. 5", "flavour": "A pale drifter that followed the morning mist to your porch.", "evo_template": "Evolves: Lv. 40", "accent": Color(0.36, 0.66, 0.88, 1.0)},
]

var _db: Object = null
var _read_only_preview: bool = false
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _no_rom: bool = false
var _selected_idx: int = 0
var _nodes_bound: bool = false
var _card_nodes: Dictionary = {}
var _sprite_nodes: Dictionary = {}
var _button_nodes: Dictionary = {}
var _screenshot_mode: bool = false
var _screenshot_path: String = ""
var _screenshot_target_frames: int = 10
var _screenshot_frames: int = 0


static func should_show_starter_pick(db: Object) -> bool:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return false
	var settings: Dictionary = db.call("get_battle_settings") as Dictionary
	if int(settings.get("starter_chosen", 0)) != 0:
		return false
	return (db.call("get_party") as Array).is_empty()


static func create_starter_instance(dex: int, rng: RandomNumberGenerator = null, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> RefCounted:
	if not STARTER_DEXES.has(dex):
		return null
	return PokemonRef.generate_wild(dex, STARTER_LEVEL, rng, {
		"ability_slot": 0, "stamina": 100, "ball_item_id": 4,
		"caught_category": "home_garden", "caught_game_day": 1, "cache_dir": cache_dir,
	})


static func commit_starter_choice(db: Object, dex: int, rng: RandomNumberGenerator = null, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Dictionary:
	if not STARTER_DEXES.has(dex): return {"ok": false, "error": "invalid_starter_dex"}
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")): return {"ok": false, "error": "database_not_open"}
	if not should_show_starter_pick(db): return {"ok": false, "error": "already_chosen"}
	var inst: RefCounted = create_starter_instance(dex, rng, cache_dir)
	if inst == null: return {"ok": false, "error": "failed_to_create_starter"}
	var own_tx: bool = not bool(db.get("_in_transaction"))
	if own_tx and not bool(db.call("begin_transaction")): return {"ok": false, "error": str(db.get("last_error"))}
	var ok: bool = bool(db.call("save_pokemon_instance", inst)) \
		and bool(db.call("set_party_slot", 0, str(inst.get("uid")))) \
		and bool(db.call("mark_pokedex_caught", dex, 0, 0, "home_garden", 1)) \
		and bool(db.call("save_battle_settings", {"starter_chosen": 1, "starter_dex": dex}))
	if own_tx:
		if ok: db.call("commit_transaction")
		else: db.call("rollback_transaction")
	if not ok: return {"ok": false, "error": str(db.get("last_error"))}
	return {"ok": true, "dex": dex, "uid": str(inst.get("uid")), "pokemon": inst}


func _release_stale_focus() -> void:
	if is_inside_tree() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null:
			owner.release_focus()


func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(960.0, 640.0)
	_bind_card_nodes()
	_populate_cards()
	_release_stale_focus()
	select_index(0)


func _bind_card_nodes() -> void:
	if _nodes_bound: return
	_nodes_bound = true
	_card_nodes.clear(); _sprite_nodes.clear(); _button_nodes.clear()
	for idx in range(STARTER_SPECS.size()):
		var dex: int = int(STARTER_SPECS[idx]["dex"])
		var card := get_node_or_null("Card_%d" % dex) as Panel
		if card == null: continue
		_card_nodes[dex] = card
		var sr := card.get_node_or_null("SpriteRect") as TextureRect
		if sr != null:
			sr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_sprite_nodes[dex] = sr
		var btn := card.get_node_or_null("ChooseButton") as Button
		if btn != null:
			btn.focus_mode = Control.FOCUS_NONE
			_button_nodes[dex] = btn
			btn.pressed.connect(_on_card_button_pressed.bind(dex))
			btn.mouse_entered.connect(_on_card_hovered.bind(idx))


func _make_card_style(accent: Color, selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.14, 0.21, 0.98) if selected else Color(0.08, 0.10, 0.15, 0.96)
	sb.border_color = accent if selected else Color(0.36, 0.42, 0.54, 0.9)
	sb.set_border_width_all(3 if selected else 2)
	sb.set_corner_radius_all(8)
	return sb


func _make_button_style(accent: Color, selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = accent.darkened(0.45) if selected else Color(0.12, 0.15, 0.22, 0.96)
	sb.border_color = accent if selected else Color(0.36, 0.42, 0.54, 0.85)
	sb.set_border_width_all(2 if selected else 1)
	sb.set_corner_radius_all(5)
	return sb


func _populate_cards() -> void:
	for idx in range(STARTER_SPECS.size()):
		var spec: Dictionary = STARTER_SPECS[idx]
		var dex: int = int(spec["dex"])
		var card: Panel = _card_nodes.get(dex, null) as Panel
		if card == null: continue
		var sr: TextureRect = _sprite_nodes.get(dex, null) as TextureRect
		if sr != null:
			sr.texture = AssetDBRef.sprite_front(dex, false, "", _cache_dir, _no_rom)
			sr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var name_lbl := card.get_node_or_null("NameLabel") as Label
		if name_lbl != null: name_lbl.text = TextTokensRef.resolve("{species:%d}" % dex, _cache_dir)
		var type_lbl := card.get_node_or_null("TypeLevelLabel") as Label
		if type_lbl != null: type_lbl.text = str(spec["types_label"])
		var flav_lbl := card.get_node_or_null("FlavourLabel") as Label
		if flav_lbl != null: flav_lbl.text = str(spec["flavour"])
		var evo_lbl := card.get_node_or_null("EvoLabel") as Label
		if evo_lbl != null: evo_lbl.text = TextTokensRef.resolve(str(spec["evo_template"]), _cache_dir)
		var btn: Button = _button_nodes.get(dex, null) as Button
		if btn != null: btn.text = TextTokensRef.resolve("Choose {species:%d}" % dex, _cache_dir)
	_refresh_selection_visuals()


func _refresh_selection_visuals() -> void:
	for idx in range(STARTER_SPECS.size()):
		var spec: Dictionary = STARTER_SPECS[idx]
		var dex: int = int(spec["dex"])
		var accent: Color = spec["accent"] as Color
		var is_sel: bool = (idx == _selected_idx)
		var card: Panel = _card_nodes.get(dex, null) as Panel
		if card != null:
			card.add_theme_stylebox_override("panel", _make_card_style(accent, is_sel))
		var btn: Button = _button_nodes.get(dex, null) as Button
		if btn != null:
			var bs := _make_button_style(accent, is_sel)
			btn.add_theme_stylebox_override("normal", bs)
			btn.add_theme_stylebox_override("hover", bs)
			btn.add_theme_stylebox_override("pressed", bs)


func select_index(idx: int) -> void:
	_selected_idx = posmod(idx, STARTER_SPECS.size())
	_refresh_selection_visuals()


func get_selected_index() -> int:
	return _selected_idx


func get_selected_dex() -> int:
	return int(STARTER_SPECS[clampi(_selected_idx, 0, STARTER_SPECS.size() - 1)]["dex"])


func open_for_db(db: Object = null, read_only_preview: bool = false, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> void:
	_db = db; _read_only_preview = read_only_preview; _cache_dir = cache_dir; _no_rom = no_rom
	_bind_card_nodes()
	_populate_cards()
	visible = true
	_release_stale_focus()
	select_index(0)


func choose_starter(dex: int, rng: RandomNumberGenerator = null) -> Dictionary:
	if not STARTER_DEXES.has(dex): return {"ok": false, "error": "invalid_starter_dex"}
	if _read_only_preview or _db == null:
		var preview_inst: RefCounted = create_starter_instance(dex, rng, _cache_dir)
		starter_picked.emit(dex, preview_inst)
		if not _read_only_preview: visible = false
		return {"ok": true, "dex": dex, "pokemon": preview_inst, "read_only": true}
	var res: Dictionary = commit_starter_choice(_db, dex, rng, _cache_dir)
	if bool(res.get("ok", false)):
		visible = false
		starter_picked.emit(dex, res.get("pokemon", null))
	return res


func get_layout_rects() -> Dictionary:
	var cards: Dictionary = {}; var sprites: Dictionary = {}
	for dex in STARTER_DEXES:
		var c: Panel = _card_nodes.get(dex, get_node_or_null("Card_%d" % dex)) as Panel
		if c != null:
			cards[dex] = c.get_rect()
			var sr: TextureRect = _sprite_nodes.get(dex, c.get_node_or_null("SpriteRect")) as TextureRect
			if sr != null: sprites[dex] = sr.get_rect()
	return {"root": Rect2(position, size), "cards": cards, "sprites": sprites}


func _on_card_hovered(idx: int) -> void: select_index(idx)
func _on_card_button_pressed(dex: int) -> void: choose_starter(dex)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _screenshot_mode or not (event is InputEventKey): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo: return
	match ke.keycode:
		KEY_LEFT, KEY_A: select_index(_selected_idx - 1)
		KEY_RIGHT, KEY_D: select_index(_selected_idx + 1)
		KEY_1: select_index(0)
		KEY_2: select_index(1)
		KEY_3: select_index(2)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: choose_starter(get_selected_dex())
		KEY_ESCAPE, KEY_X: pass
		_: return
	get_viewport().set_input_as_handled()


func setup_screenshot(path: String, frames: int = 10) -> void:
	_screenshot_mode = true; _screenshot_path = path
	_screenshot_target_frames = maxi(1, frames); _screenshot_frames = 0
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
		if err != OK:
			printerr("[FAIL] Failed to save starter screenshot to %s: %d" % [_screenshot_path, err])
			get_tree().quit(1); return
		print("SCREENSHOT_SAVED %s" % _screenshot_path.get_file())
		get_tree().quit(0)
	else:
		printerr("[FAIL] Viewport texture returned empty image")
		get_tree().quit(1)
