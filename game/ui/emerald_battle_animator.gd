class_name EmeraldBattleAnimator
extends RefCounted

## Emerald 60 fps Battle Animation Engine (Item 128 — Decision 101).
## Every frame count cited from pret/pokeemerald (battle_intro.c, pokeball.c, battle_controller_player.c,
## battle_interface.c, battle_main.c, battle_anim_utility_funcs.c, battle_anim_throw.c, menu.c, text.c).

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const EmeraldBattleUiRef := preload("res://rom/emerald_battle_ui.gd")
const TrainerPicturesRef := preload("res://world/trainer_pictures.gd")

const FRAME_DT: float = 1.0 / 60.0
const INTRO_SLIDE_FRAMES: int = 80; const HEALTHBOX_SLIDE_FRAMES: int = 23
const TRAINER_THROW_FRAMES: int = 50; const TRAINER_BALL_LAUNCH_FRAME: int = 31
const SENDOUT_ARC_FRAMES: int = 35; const SENDOUT_BURST_FRAMES: int = 16
const HIT_BLINK_FRAMES: int = 32
const HIT_BLINK_PERIOD: int = 4; const HIT_HB_SHAKE_FRAMES: int = 21
const FAINT_OPP_FRAMES: int = 16; const FAINT_PLAYER_FRAMES: int = 13
const SWITCH_OUT_FRAMES: int = 16; const EXP_PRE_DELAY_FRAMES: int = 13; const LEVEL_UP_FLASH_FRAMES: int = 18
const STAT_STAGE1_FRAMES: int = 60; const STAT_STAGE2_FRAMES: int = 82; const TEXT_FAST_FRAMES_PER_CHAR: int = 1
const CATCH_THROW_FRAMES: int = 34; const CATCH_ABSORB_FRAMES: int = 49; const CATCH_DROP_FRAMES: int = 56
const CATCH_PRE_WOBBLE_FRAMES: int = 31; const CATCH_WOBBLE_ACTIVE_FRAMES: int = 27; const CATCH_WOBBLE_PAUSE_FRAMES: int = 31
const CATCH_CLICK_WAIT_FRAMES: int = 40; const CATCH_CLICK_STARS_FRAMES: int = 60
const CATCH_BREAKOUT_WAIT_FRAMES: int = 31; const CATCH_BREAKOUT_EMERGE_FRAMES: int = 15
const MEGA_EVO_FRAMES: int = 48

const STAT_TINTS: Dictionary = {
	"atk": Color8(248, 72, 40, 255), "def": Color8(248, 216, 56, 255), "spe": Color8(112, 232, 96, 255),
	"spa": Color8(56, 216, 248, 255), "spd": Color8(200, 136, 240, 255), "accuracy": Color8(72, 192, 56, 255), "evasion": Color8(72, 232, 184, 255),
}
const OPP_BASE_SCALE := Vector2(0.75, 0.75); const PLAYER_BASE_SCALE := Vector2.ONE
const OPP_HB_REST_POS := Vector2(0.0, 6.0); const PLAYER_HB_REST_POS := Vector2(196.0, 132.0)
const OPP_FOOT_Y := 72.0; const PLAYER_FOOT_Y := 120.0; const TRAINER_BACK_Y := 82.0
const ENEMY_TRAINER_SIZE := Vector2(64.0, 64.0)
const ENEMY_TRAINER_REST_POS := Vector2(152.0, 24.0)
const ENEMY_TRAINER_SLIDE_START_POS := Vector2(-88.0, 24.0)
const HP_TIMING_BAR_PX := 64; const EXP_TIMING_BAR_PX := 108; const EXP_BAR_MAX_PX := 160
const LEVEL_UP_BOX_POS := Vector2(216.0, 104.25); const LEVEL_UP_BOX_SIZE := Vector2(96.0, 105.0); const LEVEL_UP_BOX_SCALE := Vector2(0.25, 0.25)
const STAT_LABELS_LU := [["hp", "MAX. HP"], ["atk", "ATTACK"], ["def", "DEFENSE"], ["spa", "SP. ATK"], ["spd", "SP. DEF"], ["spe", "SPEED"]]
const INK_WHITE := Color8(255, 255, 255, 255); const SHADOW_DARK := Color8(40, 40, 56, 255)
const PANEL_FILL := Color8(18, 22, 34, 205); const PANEL_EDGE := Color8(110, 120, 150, 230)

var _scene: Control; var _canvas: Control; var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false
var _trainers_root: String = TrainerPicturesRef.ROOT
var _move_effect_hook: Callable = Callable(); var _on_queue_drained: Callable = Callable()
var trainer_sprite: TextureRect; var enemy_trainer_sprite: TextureRect; var anim_fx_layer: Control; var ball_sprite: TextureRect; var burst_layer: Control
var flash_overlay: ColorRect; var stat_mask_enemy: TextureRect; var stat_mask_player: TextureRect
var level_up_box: TextureRect; var level_up_text: TextureRect

var _queue: Array[Dictionary] = []; var _cur: Dictionary = {}; var _step_f: int = 0; var _step_total: int = 0; var _accum: float = 0.0
var _tw_text: String = ""; var _tw_is_last: bool = true; var _tw_auto: bool = false
var _tw_chars: int = 0; var _tw_f: int = 0; var _tw_typing: bool = false; var _tw_active: bool = false
var _lu_page: int = 0; var _lu_lines: Array[String] = []; var _lu_deltas: Dictionary = {}; var _lu_stats: Dictionary = {}
var _burst_mode: String = ""; var _burst_origin: Vector2 = Vector2.ZERO; var _burst_t: float = 0.0
var _faint_orig_tex: Texture2D = null; var _faint_orig_pos: Vector2 = Vector2.ZERO
var _opp_rest_pos: Vector2 = Vector2(140.0, 22.5); var _pl_rest_pos: Vector2 = Vector2(24, 46)
var _cur_hb_y: float = 0.0; var _last_catch_shake_idx: int = -1; var _keep_caught_ball: bool = false

func _init(scene: Control, canvas: Control) -> void:
	_scene = scene; _canvas = canvas; _build_nodes()

func _mk_tex(parent: Node, n: String, r: Rect2, vis: bool = false) -> TextureRect:
	var tr := TextureRect.new(); tr.name = n; tr.position = r.position; tr.size = r.size; tr.visible = vis
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_SCALE
	parent.add_child(tr); return tr

static func _build_cut_left_panel_tex(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	if h > 2: img.fill_rect(Rect2i(0, 1, w, h - 2), PANEL_FILL)
	if w > 1:
		img.fill_rect(Rect2i(1, 0, w - 1, 1), PANEL_EDGE)
		img.fill_rect(Rect2i(1, h - 1, w - 1, 1), PANEL_EDGE)
	if h > 2: img.fill_rect(Rect2i(0, 1, 1, h - 2), PANEL_EDGE)
	return ImageTexture.create_from_image(img)

static func _interp_px_toward_from(fpx: int, tpx: int, f: int, frames: int) -> int:
	if frames <= 0 or f >= frames: return tpx
	var delta := tpx - fpx
	if delta == 0 or f <= 0: return fpx
	return fpx + (1 if delta > 0 else -1) * int((absi(delta) * f) / frames)

func _build_nodes() -> void:
	var ps := _canvas.get_node_or_null("PlayerSprite") as TextureRect; var es := _canvas.get_node_or_null("EnemySprite") as TextureRect
	trainer_sprite = _mk_tex(_canvas, "TrainerBackSprite", Rect2(40, TRAINER_BACK_Y, 64, 64), false)
	if ps != null: _canvas.move_child(trainer_sprite, ps.get_index())
	enemy_trainer_sprite = _mk_tex(_canvas, "EnemyTrainerSprite", Rect2(ENEMY_TRAINER_REST_POS, ENEMY_TRAINER_SIZE), false)
	enemy_trainer_sprite.scale = OPP_BASE_SCALE
	if es != null: _canvas.move_child(enemy_trainer_sprite, es.get_index())
	if es != null: stat_mask_enemy = _mk_tex(es, "StatMask", Rect2(0, 0, 96, 96), false); stat_mask_enemy.stretch_mode = TextureRect.STRETCH_TILE
	if ps != null: stat_mask_player = _mk_tex(ps, "StatMask", Rect2(0, 0, 96, 96), false); stat_mask_player.stretch_mode = TextureRect.STRETCH_TILE
	anim_fx_layer = Control.new(); anim_fx_layer.name = "AnimFxLayer"; anim_fx_layer.size = Vector2(240, 160)
	anim_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE; anim_fx_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas.add_child(anim_fx_layer)
	var bb := _canvas.get_node_or_null("BottomBox")
	if bb != null: _canvas.move_child(anim_fx_layer, bb.get_index())
	ball_sprite = _mk_tex(anim_fx_layer, "BallSprite", Rect2(0, 0, 16, 16), false); ball_sprite.pivot_offset = Vector2(8, 8)
	burst_layer = Control.new(); burst_layer.name = "BurstLayer"; burst_layer.size = Vector2(240, 160)
	burst_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE; burst_layer.draw.connect(_on_burst_draw); anim_fx_layer.add_child(burst_layer)
	flash_overlay = ColorRect.new(); flash_overlay.name = "FlashOverlay"; flash_overlay.size = Vector2(240, 160)
	flash_overlay.visible = false; flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE; flash_overlay.color = Color(1, 1, 1, 0)
	anim_fx_layer.add_child(flash_overlay)
	# Dark LevelUpBox: 96x105 at screen (864, 417) = canvas (216, 104.25) scale 0.25 (Item 151, marked "new").
	level_up_box = _mk_tex(_canvas, "LevelUpBox", Rect2(LEVEL_UP_BOX_POS, LEVEL_UP_BOX_SIZE), false)
	level_up_box.scale = LEVEL_UP_BOX_SCALE; level_up_box.stretch_mode = TextureRect.STRETCH_KEEP
	level_up_box.texture = _build_cut_left_panel_tex(int(LEVEL_UP_BOX_SIZE.x), int(LEVEL_UP_BOX_SIZE.y))
	level_up_text = _mk_tex(level_up_box, "StatsText", Rect2(Vector2.ZERO, LEVEL_UP_BOX_SIZE), true); level_up_text.stretch_mode = TextureRect.STRETCH_KEEP

func set_cache(cache_dir: String, no_rom: bool) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR; _no_rom = no_rom
	if level_up_box != null and level_up_box.visible: _render_level_up_box_page()

func set_trainers_root(root: String) -> void:
	_trainers_root = root if not root.strip_edges().is_empty() else TrainerPicturesRef.ROOT

func set_move_effect_hook(cb: Callable) -> void: _move_effect_hook = cb
func set_queue_drained_cb(cb: Callable) -> void: _on_queue_drained = cb
func is_busy() -> bool: return (not _cur.is_empty()) or (not _queue.is_empty())
func get_current_step_type() -> String: return str(_cur.get("type", ""))
func is_typing() -> bool: return _tw_typing
func get_typed_chars() -> int: return _tw_chars
func get_level_up_box_state() -> Dictionary: return {"visible": level_up_box.visible, "page": _lu_page, "lines": _lu_lines.duplicate()}
func is_waiting_for_confirm() -> bool:
	var t := get_current_step_type()
	return true if t == "level_up_box" else ((not _tw_typing) and (not _tw_auto) if t == "message" else false)

func reset() -> void:
	_queue.clear(); _cur.clear(); _step_f = 0; _step_total = 0; _accum = 0.0; _keep_caught_ball = false
	_tw_typing = false; _tw_active = false; _lu_page = 0; _lu_lines.clear(); _burst_mode = ""
	trainer_sprite.visible = false; ball_sprite.visible = false; ball_sprite.modulate = Color.WHITE
	if enemy_trainer_sprite != null:
		enemy_trainer_sprite.visible = false
		enemy_trainer_sprite.position = ENEMY_TRAINER_REST_POS
		enemy_trainer_sprite.scale = OPP_BASE_SCALE
	flash_overlay.visible = false; level_up_box.visible = false
	for sm in [stat_mask_enemy, stat_mask_player]:
		if sm != null: sm.visible = false
	for nm in ["EnemySprite", "PlayerSprite"]:
		var sp := _canvas.get_node_or_null(nm) as TextureRect
		if sp != null:
			sp.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
			sp.scale = OPP_BASE_SCALE if nm == "EnemySprite" else PLAYER_BASE_SCALE
			sp.self_modulate = Color.WHITE
	var ehb := _canvas.get_node_or_null("EnemyHealthbox") as Control
	if ehb != null: ehb.position = OPP_HB_REST_POS; ehb.visible = true
	var phb := _canvas.get_node_or_null("PlayerHealthbox") as Control
	if phb != null: phb.position = PLAYER_HB_REST_POS; phb.visible = true
	if _scene != null and _scene.has_method("_reset_move_effect"): _scene.call("_reset_move_effect")
	if burst_layer != null: burst_layer.queue_redraw()

func _emit_cue(cname: String, payload: Dictionary = {}) -> void:
	if _scene != null and _scene.has_signal("anim_cue"): _scene.emit_signal("anim_cue", cname, payload)
func _anim_tex(fname: String) -> Texture2D: return AssetDBRef.battle_ui_texture("anim/" + fname, _cache_dir, _no_rom)
func _atlas_frame(sheet: Texture2D, idx: int, fw: int, fh: int) -> Texture2D:
	if sheet == null: return null
	var at := AtlasTexture.new(); at.atlas = sheet; at.region = Rect2(float(idx * fw), 0.0, float(fw), float(fh)); return at

func _get_enemy_trainer_tex(trainer_pic: int, trainer_sprite: String = "") -> Texture2D:
	if not trainer_sprite.is_empty() and TrainerPicturesRef.has(trainer_sprite, _trainers_root):
		return TrainerPicturesRef.battle_texture(trainer_sprite, _trainers_root)
	if trainer_pic >= 0 and trainer_pic < EmeraldBattleUiRef.TRAINER_FRONT_COUNT:
		var tex := _anim_tex("trainer_front_%03d.png" % trainer_pic)
		if tex != null: return tex
	var pidx := maxi(0, trainer_pic)
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	var accent := Color8(72 + (pidx * 37) % 140, 88 + (pidx * 53) % 120, 120 + (pidx * 29) % 110, 255)
	img.fill_rect(Rect2i(20, 18, 24, 34), accent)
	img.fill_rect(Rect2i(22, 6, 20, 14), Color8(244, 214, 182, 255))
	img.fill_rect(Rect2i(22, 52, 8, 12), Color8(56, 60, 74, 255))
	img.fill_rect(Rect2i(34, 52, 8, 12), Color8(56, 60, 74, 255))
	return ImageTexture.create_from_image(img)


func _get_trainer_frame(sprite_idx: int, frame_idx: int) -> Texture2D:
	var sidx := clampi(sprite_idx, 0, 1); var fi := clampi(frame_idx, 0, 3)
	var sheet := _anim_tex("trainer_back_%d.png" % sidx)
	if sheet != null: return _atlas_frame(sheet, fi, 64, 64)
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(18 - fi * 2, 18, 28, 46), Color8(214, 74, 57, 255) if sidx == 0 else Color8(66, 132, 214, 255))
	img.fill_rect(Rect2i(22, 6, 20, 16), Color8(248, 224, 192, 255))
	return ImageTexture.create_from_image(img)

func _get_ball_frame(item_id: int, frame_idx: int) -> Texture2D:
	var bidx := int(EmeraldBattleUiRef.BALL_ITEM_TO_EMERALD_INDEX.get(item_id, 0))
	var sheet := _anim_tex("ball_%d.png" % bidx)
	if sheet != null: return _atlas_frame(sheet, clampi(frame_idx, 0, 2), 16, 16)
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	for y in range(2, 14):
		for x in range(2, 14):
			if (x - 7.5) * (x - 7.5) + (y - 7.5) * (y - 7.5) <= 32.0:
				var c := Color8(214, 48, 48, 255) if y < 8 else Color8(248, 248, 248, 255)
				if y == 8 or (frame_idx > 0 and y >= 7 and y <= 9): c = Color8(32, 32, 32, 255)
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

func _get_stat_mask_tex(is_up: bool) -> Texture2D:
	var t := _anim_tex("stat_up.png" if is_up else "stat_down.png")
	if t != null: return t
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8); img.fill(Color(1, 1, 1, 0.22))
	for cx in [8, 24]:
		for dy in range(12):
			var y := (4 + dy) if is_up else (27 - dy)
			for dx in range(-mini(6, dy), mini(6, dy) + 1):
				if cx + dx >= 0 and cx + dx < 32: img.set_pixel(cx + dx, y, Color(1, 1, 1, 0.9))
	return ImageTexture.create_from_image(img)

func start_typewriter(text: String, is_last: bool = true, auto_advance: bool = false) -> void:
	_tw_text = text; _tw_is_last = is_last; _tw_auto = auto_advance; _tw_chars = 0; _tw_f = 0
	_tw_typing = not text.is_empty(); _tw_active = true; _render_typewriter()

func finish_or_advance_text() -> bool:
	if not _tw_typing: return false
	_tw_chars = _tw_text.length(); _tw_typing = false; _render_typewriter(); return true

func _render_typewriter() -> void:
	if _scene != null and _scene.has_method("_render_msg_window_text"):
		_scene.call("_render_msg_window_text", _tw_text.substr(0, _tw_chars), (not _tw_typing) and (not _tw_is_last) and (not _tw_auto))

func enqueue_step(step: Dictionary) -> void:
	_queue.append(step.duplicate(true))
	if _cur.is_empty(): _begin_next_step()

func handle_confirm_input() -> bool:
	if not is_busy(): return false
	var t := get_current_step_type()
	if t == "level_up_box":
		_emit_cue("menu_select", {"context": "level_up_box", "page": _lu_page})
		if _lu_page == 1: _lu_page = 2; _render_level_up_box_page()
		else: level_up_box.visible = false; _lu_page = 0; _lu_lines.clear(); _finish_current_step()
		return true
	if t == "message":
		if finish_or_advance_text(): return true
		if not _tw_auto:
			if _scene != null and _scene.has_method("_render_msg_window_text"): _scene.call("_render_msg_window_text", _tw_text, false)
			_emit_cue("menu_select", {"context": "message"}); _finish_current_step()
		return true
	return true

func tick(delta: float) -> void:
	if not is_busy(): return
	_accum += minf(delta, 0.1)
	while is_busy() and _accum >= FRAME_DT - 0.0001:
		_accum = maxf(0.0, _accum - FRAME_DT); step_frame()

func step_frame() -> void:
	if _cur.is_empty():
		if _tw_active and _tw_typing: _step_typewriter_only()
		return
	_step_f += 1
	match get_current_step_type():
		"message":
			_step_typewriter_only()
			if (not _tw_typing) and _tw_auto and _tw_f >= 8: _finish_current_step()
		"intro_slide": _step_intro_slide()
		"trainer_sendout": _step_trainer_sendout()
		"intro_sendout": _step_intro_sendout()
		"move_effect":
			if _scene != null and _scene.has_method("_step_move_effect_frame"): _scene.call("_step_move_effect_frame")
			if _step_f >= _step_total: _finish_current_step()
		"hit_blink": _step_hit_blink()
		"hp_change": _step_hp_change()
		"faint": _step_faint()
		"switch_out": _step_switch_out()
		"switch_in": _step_switch_in()
		"stat_change": _step_stat_change()
		"catch": _step_catch()
		"mega": _step_mega()
		"exp_fill": _step_exp_fill()
		"level_up_flash": _step_level_up_flash()
		"level_up_box": pass
		_: _finish_current_step()

func _step_typewriter_only() -> void:
	_tw_f += 1
	if _tw_typing and _tw_f >= TEXT_FAST_FRAMES_PER_CHAR:
		_tw_f = 0; _tw_chars += 1
		if _tw_chars >= _tw_text.length(): _tw_chars = _tw_text.length(); _tw_typing = false
		_render_typewriter()

func _begin_next_step() -> void:
	while not _queue.is_empty():
		_cur = _queue.pop_front() as Dictionary; _step_f = 0; _step_total = 0
		var t := get_current_step_type()
		if t == "status_set":
			if _scene.has_method("_apply_visual_status"): _scene.call("_apply_visual_status", int(_cur.get("side", 1)) == 0, int(_cur.get("status", 0)))
			_cur.clear(); continue
		if t == "apply_card":
			var is_p := int(_cur.get("side", 0)) == 0
			var card: Dictionary = _cur.get("card", {}) if _cur.get("card") is Dictionary else {}
			if _scene.has_method("_apply_visual_card"): _scene.call("_apply_visual_card", is_p, card)
			if not is_p and not card.is_empty() and not (bool(card.get("fainted", false)) or int(card.get("hp", 0)) <= 0):
				var ehb := _canvas.get_node_or_null("EnemyHealthbox") as Control
				if ehb != null: ehb.visible = true
			_cur.clear(); continue
		if t == "cue": _emit_cue(str(_cur.get("cue", "")), _cur.get("payload", {})); _cur.clear(); continue
		if t == "move_effect":
			var ev: Dictionary = _cur.get("ev", {}); var dur: int = 0
			if _move_effect_hook.is_valid(): dur = int(_move_effect_hook.call(ev))
			elif _scene != null and _scene.has_method("play_move_effect"): dur = int(_scene.call("play_move_effect", ev))
			if dur <= 0: _cur.clear(); continue
			_step_total = dur; return
		_init_step(t)
		if _step_total == 0 and not (t in ["message", "level_up_box"]): _cur.clear(); continue
		return
	_cur.clear()
	if _on_queue_drained.is_valid(): _on_queue_drained.call()

func _finish_current_step() -> void:
	if get_current_step_type() == "move_effect" and _scene != null and _scene.has_method("_reset_move_effect"):
		_scene.call("_reset_move_effect")
	_burst_mode = ""; flash_overlay.visible = false
	if not _keep_caught_ball: ball_sprite.visible = false
	if burst_layer != null: burst_layer.queue_redraw()
	_cur.clear(); _begin_next_step()

func _init_step(t: String) -> void:
	var es := _canvas.get_node("EnemySprite") as TextureRect; var ps := _canvas.get_node("PlayerSprite") as TextureRect
	var ehb := _canvas.get_node("EnemyHealthbox") as Control; var phb := _canvas.get_node("PlayerHealthbox") as Control
	match t:
		"message": start_typewriter(str(_cur.get("text", "")), bool(_cur.get("is_last", true)), bool(_cur.get("auto_advance", false)))
		"intro_slide":
			_step_total = INTRO_SLIDE_FRAMES; _opp_rest_pos = es.position; _pl_rest_pos = ps.position
			var is_tr := bool(_cur.get("is_trainer", false))
			es.visible = not is_tr; ps.visible = false; ehb.visible = false; phb.visible = false
			if enemy_trainer_sprite != null:
				enemy_trainer_sprite.visible = is_tr
				if is_tr:
					enemy_trainer_sprite.texture = _get_enemy_trainer_tex(int(_cur.get("trainer_pic", -1)), str(_cur.get("trainer_sprite", "")))
					enemy_trainer_sprite.position = ENEMY_TRAINER_SLIDE_START_POS
					enemy_trainer_sprite.scale = OPP_BASE_SCALE
			trainer_sprite.texture = _get_trainer_frame(int(_cur.get("sprite_index", 0)), 0)
			trainer_sprite.visible = true; trainer_sprite.position = Vector2(280, TRAINER_BACK_Y)
			_emit_cue("intro_slide", {"sprite_index": int(_cur.get("sprite_index", 0)), "is_trainer": is_tr})
		"trainer_sendout":
			_step_total = 24
			_opp_rest_pos = es.position; es.visible = false; ehb.visible = false
			if enemy_trainer_sprite != null: enemy_trainer_sprite.visible = true; enemy_trainer_sprite.position = ENEMY_TRAINER_REST_POS
		"intro_sendout":
			_step_total = TRAINER_BALL_LAUNCH_FRAME + SENDOUT_ARC_FRAMES + SENDOUT_BURST_FRAMES + HEALTHBOX_SLIDE_FRAMES
			_pl_rest_pos = ps.position; ps.visible = false; phb.visible = false
			trainer_sprite.texture = _get_trainer_frame(int(_cur.get("sprite_index", 0)), 0)
			trainer_sprite.position = Vector2(40, TRAINER_BACK_Y); trainer_sprite.visible = true
		"hit_blink":
			_step_total = HIT_BLINK_FRAMES; _cur_hb_y = phb.position.y if int(_cur.get("side", 1)) == 0 else ehb.position.y
			_emit_cue("hit", {"side": int(_cur.get("side", 1)), "effectiveness": str(_cur.get("effectiveness", "normal"))})
		"hp_change":
			var fhp := int(_cur.get("from_hp", 0)); var thp := int(_cur.get("to_hp", 0)); var mhp := maxi(1, int(_cur.get("max_hp", 1)))
			var fpx := int((_scene.call("compute_hp_bar_metrics", fhp, mhp) as Dictionary)["pixels"])
			var tpx := int((_scene.call("compute_hp_bar_metrics", thp, mhp) as Dictionary)["pixels"])
			var fpx_t := int((_scene.call("compute_hp_bar_metrics", fhp, mhp, HP_TIMING_BAR_PX) as Dictionary)["pixels"])
			var tpx_t := int((_scene.call("compute_hp_bar_metrics", thp, mhp, HP_TIMING_BAR_PX) as Dictionary)["pixels"])
			_cur["from_px"] = fpx; _cur["to_px"] = tpx; _step_total = maxi(1, absi(tpx_t - fpx_t)) if fhp != thp else 0
		"faint":
			var is_p := int(_cur.get("side", 1)) == 0; var sp := ps if is_p else es
			_faint_orig_tex = sp.texture; _faint_orig_pos = sp.position
			_step_total = FAINT_PLAYER_FRAMES if is_p else FAINT_OPP_FRAMES; _emit_cue("faint", {"side": int(_cur.get("side", 1)), "dex": int(_cur.get("dex", 0))})
		"switch_out":
			_step_total = SWITCH_OUT_FRAMES; _pl_rest_pos = ps.position; _emit_cue("ball_open", {"side": int(_cur.get("side", 0)), "recall": true})
		"switch_in":
			_step_total = SENDOUT_ARC_FRAMES + SENDOUT_BURST_FRAMES + HEALTHBOX_SLIDE_FRAMES
			if _cur.has("card") and _scene.has_method("_apply_visual_card"): _scene.call("_apply_visual_card", true, _cur["card"])
			_pl_rest_pos = ps.position; ps.visible = false; phb.visible = false; _emit_cue("ball_throw", {"side": 0, "switch_in": true})
		"stat_change":
			_step_total = STAT_STAGE2_FRAMES if absi(int(_cur.get("amount", 1))) >= 2 else STAT_STAGE1_FRAMES
			var is_p := int(_cur.get("side", 0)) == 0; var is_up := bool(_cur.get("is_up", true))
			var sp := ps if is_p else es; var sm := stat_mask_player if is_p else stat_mask_enemy
			sp.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW; sm.texture = _get_stat_mask_tex(is_up)
			sm.visible = true; sm.position = Vector2(0, -32); sm.size = Vector2(96, 160)
			var col: Color = STAT_TINTS.get(str(_cur.get("stat", "atk")), Color8(248, 120, 64, 255) if is_up else Color8(64, 184, 248, 255))
			col.a = 0.0; sm.modulate = col
			_emit_cue("stat_up" if is_up else "stat_down", {"side": int(_cur.get("side", 0)), "stat": str(_cur.get("stat", ""))})
		"catch":
			var shakes := clampi(int(_cur.get("shakes", 0)), 0, 3); var caught := bool(_cur.get("caught", false))
			var tail := (CATCH_CLICK_WAIT_FRAMES + CATCH_CLICK_STARS_FRAMES) if caught else (CATCH_BREAKOUT_WAIT_FRAMES + CATCH_BREAKOUT_EMERGE_FRAMES)
			_step_total = CATCH_THROW_FRAMES + CATCH_ABSORB_FRAMES + CATCH_DROP_FRAMES + CATCH_PRE_WOBBLE_FRAMES + shakes * (CATCH_WOBBLE_ACTIVE_FRAMES + CATCH_WOBBLE_PAUSE_FRAMES) + tail
			_opp_rest_pos = es.position; es.visible = true; _last_catch_shake_idx = -1; _keep_caught_ball = false
			ball_sprite.texture = _get_ball_frame(int(_cur.get("item_id", 4)), 0)
			ball_sprite.visible = true; ball_sprite.rotation = 0.0; ball_sprite.modulate = Color.WHITE
			_emit_cue("ball_throw", {"item_id": int(_cur.get("item_id", 4)), "catch": true})
		"mega":
			_step_total = MEGA_EVO_FRAMES; _emit_cue("mega", {"side": int(_cur.get("side", 0)), "pokemon_id": int(_cur.get("pokemon_id", 0))})
		"exp_fill":
			var ef_from := clampi(int(_cur.get("from_px", 0)), 0, EXP_BAR_MAX_PX)
			var ef_to := clampi(int(_cur.get("to_px", 0)), 0, EXP_BAR_MAX_PX)
			var ef_tf := clampi(int(_cur.get("timing_from_px", int((ef_from * EXP_TIMING_BAR_PX) / EXP_BAR_MAX_PX))), 0, EXP_TIMING_BAR_PX)
			var ef_tt := clampi(int(_cur.get("timing_to_px", int((ef_to * EXP_TIMING_BAR_PX) / EXP_BAR_MAX_PX))), 0, EXP_TIMING_BAR_PX)
			var ef_frames := maxi(1, absi(ef_tt - ef_tf))
			_cur["from_px"] = ef_from; _cur["to_px"] = ef_to; _cur["fill_frames"] = ef_frames
			_step_total = EXP_PRE_DELAY_FRAMES + ef_frames
		"level_up_flash":
			_step_total = LEVEL_UP_FLASH_FRAMES
			if _cur.has("new_level") and _scene.has_method("_apply_visual_level_up"):
				_scene.call("_apply_visual_level_up", int(_cur["new_level"]), int(_cur.get("new_hp", -1)), int(_cur.get("new_max_hp", -1)))
			_emit_cue("level_up", {"level": int(_cur.get("new_level", 1))})
		"level_up_box":
			_lu_deltas = _cur.get("stat_deltas", {}) as Dictionary; _lu_stats = _cur.get("new_stats", {}) as Dictionary
			_lu_page = 1
			level_up_box.visible = true; _render_level_up_box_page()

func _step_intro_slide() -> void:
	var es := _canvas.get_node("EnemySprite") as TextureRect; var ehb := _canvas.get_node("EnemyHealthbox") as Control
	var op := _canvas.get_node_or_null("BackgroundLayer/OpponentPlatform") as Control
	var pp := _canvas.get_node_or_null("BackgroundLayer/PlayerPlatform") as Control
	var is_tr := bool(_cur.get("is_trainer", false))
	var dx := (1.0 - clampf(float(_step_f) / 48.0, 0.0, 1.0)) * 240.0
	if is_tr and enemy_trainer_sprite != null:
		enemy_trainer_sprite.position = Vector2(ENEMY_TRAINER_REST_POS.x - dx, ENEMY_TRAINER_REST_POS.y)
	else:
		es.position = Vector2(_opp_rest_pos.x - dx, _opp_rest_pos.y)
	trainer_sprite.position = Vector2(40.0 + dx, TRAINER_BACK_Y)
	if op != null: op.position = Vector2(112.0 - dx, 48.0)
	if pp != null: pp.position = Vector2(0.0 + dx, 96.0)
	if not is_tr:
		if _step_f == 48: _emit_cue("cry", {"side": 1, "dex": int(_cur.get("enemy_dex", 0))})
		if _step_f >= INTRO_SLIDE_FRAMES - HEALTHBOX_SLIDE_FRAMES:
			ehb.visible = true; ehb.position = Vector2(OPP_HB_REST_POS.x - float((INTRO_SLIDE_FRAMES - _step_f) * 5), OPP_HB_REST_POS.y)
	if _step_f >= _step_total:
		if is_tr and enemy_trainer_sprite != null: enemy_trainer_sprite.position = ENEMY_TRAINER_REST_POS
		es.position = _opp_rest_pos; trainer_sprite.position = Vector2(40, TRAINER_BACK_Y); ehb.position = OPP_HB_REST_POS
		if op != null: op.position = Vector2(112, 48)
		if pp != null: pp.position = Vector2(0, 96)
		_finish_current_step()

func _step_trainer_sendout() -> void:
	var es := _canvas.get_node("EnemySprite") as TextureRect; var ehb := _canvas.get_node("EnemyHealthbox") as Control
	if enemy_trainer_sprite != null and _step_f <= 12:
		enemy_trainer_sprite.position = Vector2(lerpf(ENEMY_TRAINER_REST_POS.x, ENEMY_TRAINER_REST_POS.x + 100.0, float(_step_f) / 12.0), ENEMY_TRAINER_REST_POS.y)
		enemy_trainer_sprite.visible = _step_f < 12
	if _step_f == 12:
		es.visible = true; es.position = _opp_rest_pos; ehb.visible = true; ehb.position = OPP_HB_REST_POS
		_emit_cue("cry", {"side": 1, "dex": int(_cur.get("dex", 0))})
	if _step_f >= _step_total:
		if enemy_trainer_sprite != null: enemy_trainer_sprite.visible = false
		es.visible = true; es.position = _opp_rest_pos; ehb.visible = true; ehb.position = OPP_HB_REST_POS
		_finish_current_step()

func _step_sendout_common(f: int, ball_id: int, sprite_idx: int, has_trainer: bool) -> void:
	var ps := _canvas.get_node("PlayerSprite") as TextureRect; var phb := _canvas.get_node("PlayerHealthbox") as Control
	var launch := TRAINER_BALL_LAUNCH_FRAME if has_trainer else 0
	if has_trainer and f <= TRAINER_THROW_FRAMES:
		var tf := 0 if f < 10 else (1 if f < 20 else (2 if f < TRAINER_BALL_LAUNCH_FRAME else 3))
		trainer_sprite.texture = _get_trainer_frame(sprite_idx, tf)
		trainer_sprite.position = Vector2(lerpf(40.0, -40.0, float(f) / float(TRAINER_THROW_FRAMES)), TRAINER_BACK_Y)
		trainer_sprite.visible = f < TRAINER_THROW_FRAMES
	if f == launch:
		if has_trainer: _emit_cue("ball_throw", {"side": 0})
		ball_sprite.texture = _get_ball_frame(ball_id, 0); ball_sprite.visible = true; ball_sprite.rotation = 0.0
	if f >= launch and f < launch + SENDOUT_ARC_FRAMES:
		var u := float(f - launch) / float(SENDOUT_ARC_FRAMES)
		ball_sprite.position = Vector2(lerpf(24.0, 64.0, u), lerpf(102.0, 94.0, u) - sin(u * PI) * 34.0); ball_sprite.rotation = u * TAU * 1.5
	elif f >= launch + SENDOUT_ARC_FRAMES and f < launch + SENDOUT_ARC_FRAMES + SENDOUT_BURST_FRAMES:
		var bf := f - (launch + SENDOUT_ARC_FRAMES); var bu := float(bf) / float(SENDOUT_BURST_FRAMES)
		if bf == 0:
			ball_sprite.texture = _get_ball_frame(ball_id, 1); ball_sprite.rotation = 0.0
			_emit_cue("ball_open", {"side": 0}); _emit_cue("cry", {"side": 0, "dex": int(_cur.get("dex", 0))})
		ball_sprite.visible = bf < 6; flash_overlay.visible = true; flash_overlay.color = Color(1.0, 1.0, 1.0, (1.0 - bu) * 0.75)
		_burst_mode = "open"; _burst_origin = Vector2(72, 100); _burst_t = bu; burst_layer.queue_redraw()
		ps.visible = true; ps.scale = Vector2.ONE * lerpf(0.25, 1.0, bu)
		ps.position = _pl_rest_pos + Vector2((1.0 - ps.scale.x) * 48.0, (1.0 - ps.scale.y) * 96.0)
	elif f >= launch + SENDOUT_ARC_FRAMES + SENDOUT_BURST_FRAMES:
		ball_sprite.visible = false; flash_overlay.visible = false; _burst_mode = ""; burst_layer.queue_redraw()
		ps.visible = true; ps.scale = Vector2.ONE; ps.position = _pl_rest_pos; phb.visible = true
		phb.position = Vector2(PLAYER_HB_REST_POS.x + float((_step_total - f) * 5), PLAYER_HB_REST_POS.y)

func _step_intro_sendout() -> void:
	_step_sendout_common(_step_f, int(_cur.get("ball_id", 4)), int(_cur.get("sprite_index", 0)), true)
	if _step_f >= _step_total: trainer_sprite.visible = false; (_canvas.get_node("PlayerHealthbox") as Control).position = PLAYER_HB_REST_POS; _finish_current_step()

func _step_switch_out() -> void:
	var ps := _canvas.get_node("PlayerSprite") as TextureRect; var phb := _canvas.get_node("PlayerHealthbox") as Control
	var u := clampf(float(_step_f) / float(SWITCH_OUT_FRAMES), 0.0, 1.0)
	ps.scale = Vector2.ONE * lerpf(1.0, 0.1, u); ps.position = _pl_rest_pos + Vector2((1.0 - ps.scale.x) * 48.0, (1.0 - ps.scale.y) * 96.0)
	ps.self_modulate = Color(1.0, 0.55 + (1.0 - u) * 0.45, 0.55 + (1.0 - u) * 0.45, 1.0 - u * 0.6)
	if _step_f >= _step_total:
		ps.visible = false; ps.scale = Vector2.ONE; ps.position = _pl_rest_pos; ps.self_modulate = Color.WHITE; phb.visible = false; _finish_current_step()

func _step_switch_in() -> void:
	_step_sendout_common(_step_f, int(_cur.get("ball_id", 4)), 0, false)
	if _step_f >= _step_total: (_canvas.get_node("PlayerHealthbox") as Control).position = PLAYER_HB_REST_POS; _finish_current_step()

func _step_hit_blink() -> void:
	var is_p := int(_cur.get("side", 1)) == 0
	var sp := _canvas.get_node("PlayerSprite" if is_p else "EnemySprite") as Control
	var hb := _canvas.get_node("PlayerHealthbox" if is_p else "EnemyHealthbox") as Control
	if _step_f % HIT_BLINK_PERIOD == 0: sp.visible = not sp.visible
	if _step_f < HIT_HB_SHAKE_FRAMES: hb.position.y = _cur_hb_y + (1.0 if (_step_f & 1) == 1 else -1.0)
	elif _step_f == HIT_HB_SHAKE_FRAMES: hb.position.y = _cur_hb_y
	if _step_f >= _step_total: sp.visible = true; hb.position.y = _cur_hb_y; _finish_current_step()

func _step_hp_change() -> void:
	var is_p := int(_cur.get("side", 1)) == 0; var fhp := int(_cur.get("from_hp", 0)); var thp := int(_cur.get("to_hp", 0)); var mhp := maxi(1, int(_cur.get("max_hp", 1)))
	var cur_px := _interp_px_toward_from(int(_cur.get("from_px", 0)), int(_cur.get("to_px", 0)), _step_f, _step_total)
	var cur_hp := int(round(lerpf(float(fhp), float(thp), clampf(float(_step_f) / float(maxi(1, _step_total)), 0.0, 1.0)))) if _step_f < _step_total else thp
	if _scene.has_method("_apply_visual_hp"): _scene.call("_apply_visual_hp", is_p, cur_hp, mhp, cur_px)
	if _step_f >= _step_total: _finish_current_step()

func _step_faint() -> void:
	var is_p := int(_cur.get("side", 1)) == 0; var sp := _canvas.get_node("PlayerSprite" if is_p else "EnemySprite") as TextureRect
	var feet_screen := int(round((PLAYER_FOOT_Y if is_p else OPP_FOOT_Y) * 4.0))
	var scale_screen := 4 if is_p else 3
	var drop := (_step_f * 5) if is_p else (int((_step_f + 1) / 2) * 8)
	sp.position.y = _faint_orig_pos.y + float(drop)
	var top_screen := int(round(sp.position.y * 4.0))
	var vis_h := clampi(int((feet_screen - top_screen) / scale_screen) if feet_screen > top_screen else 0, 0, 96)
	if vis_h <= 0:
		sp.visible = false; sp.size = Vector2(96.0, 0.0)
	else:
		if _faint_orig_tex != null:
			var at := AtlasTexture.new(); at.atlas = _faint_orig_tex; at.region = Rect2(0, 0, _faint_orig_tex.get_width(), mini(_faint_orig_tex.get_height(), vis_h))
			sp.texture = at
		sp.size = Vector2(96.0, float(vis_h))
	if _step_f >= _step_total:
		var hb := _canvas.get_node_or_null("PlayerHealthbox" if is_p else "EnemyHealthbox") as Control
		if hb != null: hb.visible = false
		sp.texture = _faint_orig_tex; sp.size = Vector2(96.0, 96.0); sp.scale = PLAYER_BASE_SCALE if is_p else OPP_BASE_SCALE
		sp.position = _faint_orig_pos; sp.visible = false; _finish_current_step()

func _step_stat_change() -> void:
	var is_p := int(_cur.get("side", 0)) == 0; var is_up := bool(_cur.get("is_up", true))
	var sp := _canvas.get_node("PlayerSprite" if is_p else "EnemySprite") as TextureRect; var sm := stat_mask_player if is_p else stat_mask_enemy
	var ramp := 26 if _step_total == STAT_STAGE2_FRAMES else 20; var hold := 30 if _step_total == STAT_STAGE2_FRAMES else 20
	var peak := 0.81 if _step_total == STAT_STAGE2_FRAMES else 0.63
	var a := (float(_step_f) / float(ramp)) * peak if _step_f <= ramp else (peak if _step_f <= ramp + hold else maxf(0.0, (1.0 - float(_step_f - ramp - hold) / float(ramp)) * peak))
	var col := sm.modulate; col.a = a; sm.modulate = col
	sm.position.y = float(-posmod(_step_f * 3, 32)) if is_up else float(-32 + posmod(_step_f * 3, 32))
	if _step_f >= _step_total: sm.visible = false; sp.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED; _finish_current_step()

func _step_catch() -> void:
	var es := _canvas.get_node("EnemySprite") as TextureRect; var bid := int(_cur.get("item_id", 4))
	var shakes := clampi(int(_cur.get("shakes", 0)), 0, 3); var caught := bool(_cur.get("caught", false))
	var f := _step_f; var t1 := CATCH_THROW_FRAMES; var t2 := t1 + CATCH_ABSORB_FRAMES; var t3 := t2 + CATCH_DROP_FRAMES
	var t4 := t3 + CATCH_PRE_WOBBLE_FRAMES; var shake_span := CATCH_WOBBLE_ACTIVE_FRAMES + CATCH_WOBBLE_PAUSE_FRAMES; var t5 := t4 + shakes * shake_span
	var land := Vector2(168.0, 56.0)
	if f <= t1:
		var u := float(f) / float(t1)
		ball_sprite.position = Vector2(lerpf(32.0, 168.0, u), lerpf(80.0, 26.0, u) - sin(u * PI) * 40.0); ball_sprite.rotation = u * TAU * 2.0
	elif f <= t2:
		var af := f - t1; ball_sprite.position = Vector2(168.0, 26.0); ball_sprite.rotation = 0.0
		if af == 1: ball_sprite.texture = _get_ball_frame(bid, 1); _emit_cue("ball_open", {"item_id": bid})
		if af == 11: _emit_cue("ball_absorb", {"item_id": bid})
		if af <= 10: flash_overlay.visible = true; flash_overlay.color = Color(1, 1, 1, (1.0 - float(af) / 10.0) * 0.65)
		elif af <= 38:
			flash_overlay.visible = false; var au := float(af - 10) / 28.0
			es.scale = OPP_BASE_SCALE * lerpf(1.0, 0.1, au); es.position = _opp_rest_pos.lerp(Vector2(172.0, 30.0), au)
			es.self_modulate = Color(1.0, 0.5 + (1.0 - au) * 0.5, 0.5 + (1.0 - au) * 0.5, 1.0)
		else:
			es.visible = false; es.scale = OPP_BASE_SCALE; es.position = _opp_rest_pos; es.self_modulate = Color.WHITE; ball_sprite.texture = _get_ball_frame(bid, 0)
	elif f <= t3:
		var df := f - t2
		if df == 14: _emit_cue("ball_bounce_1", {"item_id": bid})
		elif df == 28: _emit_cue("ball_bounce_2", {"item_id": bid})
		elif df == 42: _emit_cue("ball_bounce_3", {"item_id": bid})
		elif df == 56: _emit_cue("ball_bounce_4", {"item_id": bid})
		var du := float(df) / float(CATCH_DROP_FRAMES); var amps := [40.0, 26.0, 14.0, 6.0]
		ball_sprite.position = Vector2(land.x, land.y - absf(sin(fmod(du * 4.0, 1.0) * PI)) * float(amps[clampi(int(du * 4.0), 0, 3)]))
	elif f <= t4: ball_sprite.position = land; ball_sprite.rotation = 0.0
	elif f <= t5:
		var sf := f - t4 - 1; var si := sf / shake_span; var loc := sf % shake_span
		if si != _last_catch_shake_idx and si < shakes:
			_last_catch_shake_idx = si; _emit_cue("ball_shake", {"shake": si + 1})
		var ang := -0.35 * sin(float(loc) / 8.0 * PI) if loc < 8 else (0.35 * sin(float(loc - 9) / 13.0 * PI) if loc >= 9 and loc < 22 else (-0.15 * sin(float(loc - 22) / 5.0 * PI) if loc >= 22 and loc < CATCH_WOBBLE_ACTIVE_FRAMES else 0.0))
		ball_sprite.position = Vector2(land.x + ang * 8.0, land.y); ball_sprite.rotation = ang
	else:
		var tf := f - t5; ball_sprite.position = land; ball_sprite.rotation = 0.0
		if caught:
			if tf == CATCH_CLICK_WAIT_FRAMES: ball_sprite.modulate = Color8(168, 168, 176, 255); _emit_cue("ball_click", {"item_id": bid})
			if tf >= CATCH_CLICK_WAIT_FRAMES:
				_burst_mode = "stars"; _burst_origin = land + Vector2(8, 6)
				_burst_t = clampf(float(tf - CATCH_CLICK_WAIT_FRAMES) / float(CATCH_CLICK_STARS_FRAMES), 0.0, 1.0); burst_layer.queue_redraw()
		else:
			if tf == CATCH_BREAKOUT_WAIT_FRAMES: ball_sprite.texture = _get_ball_frame(bid, 1); _emit_cue("ball_breakout", {"item_id": bid, "dex": int(_cur.get("enemy_dex", 0))})
			if tf >= CATCH_BREAKOUT_WAIT_FRAMES:
				var bu := clampf(float(tf - CATCH_BREAKOUT_WAIT_FRAMES) / float(CATCH_BREAKOUT_EMERGE_FRAMES), 0.0, 1.0)
				ball_sprite.visible = tf < CATCH_BREAKOUT_WAIT_FRAMES + 5; flash_overlay.visible = true; flash_overlay.color = Color(1, 1, 1, (1.0 - bu) * 0.7)
				_burst_mode = "open"; _burst_origin = land + Vector2(8, 8); _burst_t = bu; burst_layer.queue_redraw()
				var f_sc := lerpf(0.2, 1.0, bu)
				es.visible = true; es.scale = OPP_BASE_SCALE * f_sc
				es.position = _opp_rest_pos + Vector2((1.0 - f_sc) * 96.0 * OPP_BASE_SCALE.x * 0.5, (1.0 - f_sc) * 96.0 * OPP_BASE_SCALE.y)
	if f >= _step_total:
		if caught: _keep_caught_ball = true; ball_sprite.visible = true; ball_sprite.position = land
		else: es.visible = true; es.scale = OPP_BASE_SCALE; es.position = _opp_rest_pos; ball_sprite.modulate = Color.WHITE
		_finish_current_step()

func _step_mega() -> void:
	var is_p := int(_cur.get("side", 0)) == 0; var sp := _canvas.get_node("PlayerSprite" if is_p else "EnemySprite") as TextureRect
	var opp_c := (_scene.call("get_enemy_visual_center_canvas") as Vector2) if (_scene != null and _scene.has_method("get_enemy_visual_center_canvas")) else Vector2(176.0, 44.0)
	var center := Vector2(72.0, 90.0) if is_p else opp_c
	if _step_f <= 24: _burst_mode = "mega"; _burst_origin = center; _burst_t = float(_step_f) / 24.0; burst_layer.queue_redraw()
	elif _step_f <= 36:
		flash_overlay.visible = true; flash_overlay.color = Color(1.0, 0.98, 0.88, sin(float(_step_f - 24) / 12.0 * PI) * 0.92)
		if _step_f == 30 and _scene.has_method("_apply_visual_mega"): _scene.call("_apply_visual_mega", is_p, int(_cur.get("dex", 0)), int(_cur.get("pokemon_id", 0)))
	else:
		var u := float(_step_f - 36) / 12.0; flash_overlay.visible = true; flash_overlay.color = Color(1.0, 0.96, 0.78, (1.0 - u) * 0.45)
		_burst_mode = "mega"; _burst_origin = center; _burst_t = 1.0 - u * 0.5; burst_layer.queue_redraw()
	if _step_f >= _step_total: sp.self_modulate = Color.WHITE; _finish_current_step()

func _step_exp_fill() -> void:
	if _step_f == EXP_PRE_DELAY_FRAMES: _emit_cue("exp", {})
	if _step_f >= EXP_PRE_DELAY_FRAMES and _scene.has_method("_apply_visual_exp_px"):
		var cur_px := _interp_px_toward_from(int(_cur.get("from_px", 0)), int(_cur.get("to_px", 0)), _step_f - EXP_PRE_DELAY_FRAMES, int(_cur.get("fill_frames", 1)))
		_scene.call("_apply_visual_exp_px", cur_px)
	if _step_f >= _step_total:
		if int(_cur.get("to_px", 0)) >= EXP_BAR_MAX_PX: _emit_cue("exp_max", {})
		_finish_current_step()

func _step_level_up_flash() -> void:
	var u := float(_step_f) / float(LEVEL_UP_FLASH_FRAMES)
	flash_overlay.visible = true; flash_overlay.color = Color(1.0, 0.96, 0.72, sin(u * PI) * 0.65)
	_burst_mode = "stars"; _burst_origin = Vector2(72.0, 82.0); _burst_t = u; burst_layer.queue_redraw()
	if _step_f >= _step_total: _finish_current_step()

func _render_level_up_box_page() -> void:
	_lu_lines.clear(); var img := Image.create(96, 105, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	for i in range(STAT_LABELS_LU.size()):
		var sk: String = str(STAT_LABELS_LU[i][0]); var sl: String = str(STAT_LABELS_LU[i][1])
		var val_s := ("+%d" % int(_lu_deltas.get(sk, 0))) if _lu_page == 1 else ("%d" % int(_lu_stats.get(sk, 0)))
		_lu_lines.append("%s %s" % [sl, val_s])
		var row_y := 7 + i * 16
		var l_img := EmeraldFontRef.render_text_image(sl, INK_WHITE, SHADOW_DARK, "normal", 0, 0, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
		var r_img := EmeraldFontRef.render_text_image(val_s, INK_WHITE, SHADOW_DARK, "normal", 24, 0, HORIZONTAL_ALIGNMENT_RIGHT, _cache_dir, _no_rom)
		img.blend_rect(l_img, Rect2i(0, 0, mini(56, l_img.get_width()), mini(105 - row_y, l_img.get_height())), Vector2i(8, row_y))
		img.blend_rect(r_img, Rect2i(0, 0, mini(24, r_img.get_width()), mini(105 - row_y, r_img.get_height())), Vector2i(64, row_y))
	level_up_text.texture = ImageTexture.create_from_image(img)

func _on_burst_draw() -> void:
	if _burst_mode.is_empty(): return
	if _burst_mode == "open":
		for i in range(12):
			var a := float(i) * (TAU / 12.0); var r := 4.0 + _burst_t * 28.0
			burst_layer.draw_rect(Rect2(_burst_origin + Vector2(cos(a), sin(a)) * r - Vector2(2, 2), Vector2(4, 4)), Color(1.0, 0.96, 0.82, 1.0 - _burst_t))
	elif _burst_mode == "stars":
		var st_tex := _anim_tex("capture_star.png"); var dirs: Array[Vector2] = [Vector2(-18, -22), Vector2(0, -28), Vector2(18, -22)]
		for i in range(3):
			var p: Vector2 = _burst_origin + dirs[i] * _burst_t + Vector2(0, _burst_t * _burst_t * 10.0)
			if st_tex != null: burst_layer.draw_texture_rect_region(st_tex, Rect2(p - Vector2(8, 8), Vector2(16, 16)), Rect2(0, 0, 16, 16), Color(1, 1, 1, 1.0 - _burst_t * 0.5))
			else: burst_layer.draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color8(248, 224, 96, int((1.0 - _burst_t * 0.5) * 255)))
	elif _burst_mode == "mega":
		var cols := [Color8(255, 216, 64, 210), Color8(255, 112, 192, 190), Color8(96, 224, 255, 190)]
		for k in range(3): burst_layer.draw_arc(_burst_origin, 10.0 + _burst_t * (28.0 + float(k) * 8.0), 0.0, TAU, 24, cols[k], 2.0)
		for i in range(8):
			var a := float(i) * (TAU / 8.0) + _burst_t * 3.0; var r := 28.0 * (1.0 - _burst_t * 0.5)
			burst_layer.draw_rect(Rect2(_burst_origin + Vector2(cos(a) * r, sin(a) * r - _burst_t * 20.0), Vector2(3, 3)), cols[i % 3])
