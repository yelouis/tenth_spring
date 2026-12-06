class_name EvolutionScene
extends Control

## Emerald 240x160 (x4 -> 960x640) Post-Battle Evolution Scene (Item 143, M204, P6-7).
## Accelerating white-silhouette cross-pulse, deterministic 60 fps timeline, Esc/X cancel,
## to_dex cry (incl. Item 138 #650-905 OGG cries), strict F137 FOCUS_NONE.

const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const BattleAudioRef := preload("res://ui/battle_audio.gd")
const BattleTextRef := preload("res://battle/battle_text.gd")
const UIRef := preload("res://scenes/move_learn_prompt.gd")

signal evolution_finished(result: Dictionary)
signal anim_cue(cue_name: String, payload: Dictionary)

const PHASE_INTRO := "intro"; const PHASE_EVOLVING := "evolving"; const PHASE_FLASH := "flash"
const PHASE_DONE := "done"; const PHASE_CANCELLED := "cancelled"; const PHASE_FINISHED := "finished"
const FRAME_DT: float = 1.0 / 60.0; const GLOW_FRAMES: int = 24; const SWAP_FRAMES: int = 132
const EVOLVING_FRAMES: int = 156; const FLASH_FRAMES: int = 24; const FLASH_PEAK_FRAME: int = 8
const TOTAL_ANIM_FRAMES: int = 180; const SPARKLE_COUNT: int = 12; const FOOT_Y: int = 92
const SWAP_INTERVALS: Array[int] = [17, 16, 14, 12, 10, 8, 7, 6, 5, 4, 4, 3, 3, 3, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1]
const NON_CANCELLABLE_TRIGGERS: Array[String] = ["use-item", "item", "trade", "trial"]
const INK_WHITE := Color8(255, 255, 255, 255); const SHADOW_MSG := Color8(107, 90, 115, 255)
const SHADOW_DARK := Color8(24, 28, 48, 255); const BG_FALLBACK := Color8(116, 138, 132, 255)

@onready var emerald_canvas: Control = $EmeraldCanvas
var _ui_built: bool = false; var _opened: bool = false; var _finished_emitted: bool = false
var _auto_tick: bool = true; var _read_only_preview: bool = false
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR; var _no_rom: bool = false
var _zone: String = "plain"; var _is_haunted_interior: bool = false; var _in_distortion_field: bool = false
var _uid: String = ""; var _from_dex: int = 0; var _to_dex: int = 0; var _is_shiny: bool = false
var _from_form: String = ""; var _to_form: String = ""; var _cancellable: bool = true
var _old_label_tpl: String = "Pokémon"; var _new_label_tpl: String = "Pokémon"
var _commit_cb: Callable = Callable(); var _commit_result: Dictionary = {}
var _committed: bool = false; var _evolved: bool = false; var _cancelled: bool = false; var _cry_played: bool = false
var _battle_audio: Node = null; var _owned_audio: Node = null; var _played_cues: Array[String] = []
var _phase: String = PHASE_INTRO; var _anim_frame: int = 0; var _flash_frame: int = 0
var _done_frame: int = 0; var _accum: float = 0.0; var _last_swap_idx: int = -1
var _msg_queue: Array[String] = []; var _msg_idx: int = 0; var _msg_pages: Array[String] = []
var _msg_style: String = "normal"; var _msg_line_h: int = 15; var _msg_page_idx: int = 0; var _last_msg_text: String = ""
var _bg_sky: TextureRect; var _distortion_rect: ColorRect; var _evo_arena_tex: TextureRect
var _sparkle_nodes: Array[TextureRect] = []
var _from_sprite: TextureRect; var _from_sil_sprite: TextureRect; var _to_sprite: TextureRect; var _to_sil_sprite: TextureRect
var _flash_overlay: ColorRect; var _cancel_chip: TextureRect; var _bottom_tex: TextureRect; var _msg_tex: TextureRect
var _ss_mode: bool = false; var _ss_path: String = ""; var _ss_target: int = 10; var _ss_frames: int = 0
static func is_evolution_cancellable(entry: Dictionary) -> bool:
	if entry.has("cancellable"): return bool(entry["cancellable"])
	var er: Dictionary = entry.get("evo_result", {}) if entry.get("evo_result") is Dictionary else {}
	if int(er.get("consume_trigger_item", 0)) > 0: return false
	var rule: Dictionary = er.get("rule", {}) if er.get("rule") is Dictionary else {}
	return not (str(entry.get("trigger", rule.get("trigger", "level-up"))).strip_edges().to_lower() in NON_CANCELLABLE_TRIGGERS)
static func compute_evo_frame_state(frame: int) -> Dictionary:
	var f: int = clampi(frame, 0, EVOLVING_FRAMES - 1)
	if f < GLOW_FRAMES:
		var u: float = float(f) / float(GLOW_FRAMES)
		return {"stage": "glow", "showing": "from", "sil_alpha": u, "bg_dark": u * 0.88, "from_scale": 1.0 + 0.04 * u, "to_scale": 0.0, "swap_index": -1, "is_swap_edge": false}
	var sf: int = f - GLOW_FRAMES; var seg_start: int = 0; var seg_idx: int = 0; var seg_len: int = 1
	for i in range(SWAP_INTERVALS.size()):
		if sf < seg_start + SWAP_INTERVALS[i] or i == SWAP_INTERVALS.size() - 1:
			seg_idx = i; seg_len = SWAP_INTERVALS[i]; break
		seg_start += SWAP_INTERVALS[i]
	var showing: String = "from" if (seg_idx % 2 == 0) else "to"
	var sc: float = lerpf(0.84, 1.08, sin(clampf(float(sf - seg_start) / float(maxi(1, seg_len)), 0.0, 1.0) * PI))
	return {"stage": "swap", "showing": showing, "sil_alpha": 1.0, "bg_dark": 0.88, "from_scale": sc if showing == "from" else 0.0, "to_scale": sc if showing == "to" else 0.0, "swap_index": seg_idx, "is_swap_edge": (sf == seg_start)}
static func make_silhouette_texture(src: Texture2D) -> ImageTexture:
	var si: Image = src.get_image() if src != null else null
	if si == null or si.is_empty(): return null
	var dst := Image.create(si.get_width(), si.get_height(), false, Image.FORMAT_RGBA8)
	for y in range(si.get_height()):
		for x in range(si.get_width()):
			var a: float = si.get_pixel(x, y).a
			dst.set_pixel(x, y, Color(1, 1, 1, a) if a > 0.01 else Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(dst)
static func _sprite_origin_for(tex: Texture2D) -> Vector2:
	var vb: Vector2i = UIRef.measure_vertical_bounds(tex)
	var by: float = float(FOOT_Y - (clampi(vb.y, 0, 95) + 1))
	if by + float(clampi(vb.x, 0, 95)) < 4.0: by = 4.0 - float(clampi(vb.x, 0, 95))
	return Vector2(72.0, by)
static func _make_arena_texture() -> ImageTexture:
	var img := Image.create(240, 112, false, Image.FORMAT_RGBA8)
	for y in range(112):
		var dy: float = absf(float(y) - 56.0) / 56.0; var bd: float = 0.025 if (y % 6) == 0 else 0.0
		var rc := Color(lerpf(0.15, 0.05, dy) + bd, lerpf(0.22, 0.08, dy) + bd, lerpf(0.42, 0.18, dy) + bd * 1.5, 1.0)
		for x in range(240): img.set_pixel(x, y, rc)
	return ImageTexture.create_from_image(img)
static func _make_dot_sparkle_tex(col: Color) -> ImageTexture:
	var img := Image.create(6, 6, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 0))
	for p in [Vector2i(2,1), Vector2i(3,1), Vector2i(1,2), Vector2i(2,2), Vector2i(3,2), Vector2i(4,2), Vector2i(1,3), Vector2i(2,3), Vector2i(3,3), Vector2i(4,3), Vector2i(2,4), Vector2i(3,4)]:
		var pv: Vector2i = p; img.set_pixel(pv.x, pv.y, col)
	img.set_pixel(2, 2, Color.WHITE); return ImageTexture.create_from_image(img)
func _ready() -> void:
	position = Vector2.ZERO; size = Vector2(960, 640); focus_mode = Control.FOCUS_NONE
	_build_ui_once(); _apply_chrome(); UIRef.release_stale_focus(self)
	if _opened: _refresh_initial()
func _exit_tree() -> void:
	if _owned_audio != null and is_instance_valid(_owned_audio): _owned_audio.call("stop_all")
func _build_ui_once() -> void:
	if _ui_built or not is_node_ready(): return
	_ui_built = true; emerald_canvas.focus_mode = Control.FOCUS_NONE
	UIRef.mk_rect(emerald_canvas, "BgFallback", Rect2(0, 0, 240, 112), BG_FALLBACK)
	_bg_sky = UIRef.mk_tex(emerald_canvas, "BgSky", Rect2(0, 0, 240, 112))
	_distortion_rect = UIRef.mk_rect(emerald_canvas, "DistortionOverlay", Rect2(0, 0, 240, 112), Color(0.28, 0.14, 0.36, 0.28), false)
	_evo_arena_tex = UIRef.mk_tex(emerald_canvas, "EvoArena", Rect2(0, 0, 240, 112), false, false, false)
	_evo_arena_tex.texture = _make_arena_texture()
	_sparkle_nodes.clear()
	for i in range(SPARKLE_COUNT): _sparkle_nodes.append(UIRef.mk_tex(emerald_canvas, "Sparkle%d" % i, Rect2(116, 52, 8, 8), false, false, false))
	_from_sprite = UIRef.mk_tex(emerald_canvas, "FromSprite", Rect2(72, 12, 96, 96))
	_from_sil_sprite = UIRef.mk_tex(emerald_canvas, "FromSilSprite", Rect2(72, 12, 96, 96), false, false, false)
	_to_sprite = UIRef.mk_tex(emerald_canvas, "ToSprite", Rect2(72, 12, 96, 96), false, false, false)
	_to_sil_sprite = UIRef.mk_tex(emerald_canvas, "ToSilSprite", Rect2(72, 12, 96, 96), false, false, false)
	for sn in [_from_sprite, _from_sil_sprite, _to_sprite, _to_sil_sprite]: (sn as TextureRect).pivot_offset = Vector2(48, 48)
	_flash_overlay = UIRef.mk_rect(emerald_canvas, "FlashOverlay", Rect2(0, 0, 240, 112), Color(1, 1, 1, 0), false)
	_cancel_chip = UIRef.mk_tex(emerald_canvas, "CancelChip", Rect2(180, 98, 56, 12), false, false, false)
	var bb := UIRef.mk_ctrl(emerald_canvas, "BottomBox", Rect2(0, 112, 240, 48), Control.MOUSE_FILTER_STOP)
	bb.gui_input.connect(_on_bottom_box_gui_input)
	_bottom_tex = UIRef.mk_tex(bb, "PanelTex", Rect2(0, 0, 240, 48)); _msg_tex = UIRef.mk_tex(bb, "MsgTex", Rect2(16, 8, 208, 32), true, true)
func _apply_chrome() -> void:
	if not _ui_built: return
	var bg_id: String = AssetDBRef.resolve_battle_background_id(_zone, _is_haunted_interior)
	var sky_t: Texture2D = AssetDBRef.battle_ui_texture("bg/%s_sky.png" % bg_id, _cache_dir, _no_rom)
	_bg_sky.texture = sky_t if sky_t != null else AssetDBRef.battle_ui_texture("bg/%s.png" % bg_id, _cache_dir, _no_rom)
	_distortion_rect.visible = _in_distortion_field
	var t_msg: Texture2D = AssetDBRef.battle_ui_texture("hud/textbox_msg.png", _cache_dir, _no_rom)
	_bottom_tex.texture = t_msg if t_msg != null else UIRef.solid_box_tex(240, 48, Color8(107, 165, 165, 255), Color8(214, 74, 57, 255))
	var sp_star := AssetDBRef.battle_ui_texture("anim/capture_star.png", _cache_dir, _no_rom)
	var fb_a := _make_dot_sparkle_tex(Color8(192, 232, 255, 255)); var fb_b := _make_dot_sparkle_tex(Color8(255, 236, 138, 255))
	for i in range(_sparkle_nodes.size()):
		var sn := _sparkle_nodes[i]; sn.texture = sp_star if sp_star != null else (fb_a if (i % 2 == 0) else fb_b)
		var sz: float = 10.0 if (i % 2 == 1) else 7.0; sn.size = Vector2(sz, sz)
	var cimg: Image = UIRef.solid_box_tex(56, 12, Color8(20, 28, 48, 204), Color8(140, 168, 212, 220)).get_image()
	var ct := EmeraldFontRef.render_text_image("X: CANCEL", Color8(232, 240, 255, 255), SHADOW_DARK, "small", 52, 10, HORIZONTAL_ALIGNMENT_CENTER, _cache_dir, _no_rom)
	cimg.blend_rect(ct, Rect2i(0, 0, mini(52, ct.get_width()), mini(10, ct.get_height())), Vector2i(2, 1))
	_cancel_chip.texture = ImageTexture.create_from_image(cimg)
func _emit_sfx(sfx_key: String, cue_name: String = "") -> void:
	var cn: String = cue_name if not cue_name.is_empty() else sfx_key
	_played_cues.append(cn); anim_cue.emit(cn, {"sfx": sfx_key, "from_dex": _from_dex, "to_dex": _to_dex})
	if _battle_audio != null and is_instance_valid(_battle_audio):
		_battle_audio.call("play_sfx", str(BattleAudioRef.CUE_TO_SFX.get(sfx_key, sfx_key)), cn)
func _play_cry(dex_id: int) -> void:
	_cry_played = true; _played_cues.append("evo_cry:%d" % dex_id); anim_cue.emit("evo_cry", {"dex": dex_id})
	if _battle_audio != null and is_instance_valid(_battle_audio):
		_battle_audio.call("play_cry", dex_id, "evo_cry", {"dex": dex_id})
func open_evolution(pokemon: RefCounted, entry: Dictionary, opts: Dictionary = {}) -> void:
	_cache_dir = str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)); _no_rom = bool(opts.get("no_rom", false))
	_read_only_preview = bool(opts.get("read_only_preview", false)); _auto_tick = bool(opts.get("auto_tick", true))
	_zone = str(opts.get("zone", "plain")); _is_haunted_interior = bool(opts.get("is_haunted_interior", false))
	_in_distortion_field = bool(opts.get("in_distortion_field", false))
	_commit_cb = opts["commit_cb"] if opts.get("commit_cb") is Callable else Callable()
	_uid = str(entry.get("uid", pokemon.get("uid") if pokemon != null else ""))
	_from_dex = int(entry.get("from_dex", pokemon.get("dex") if pokemon != null else 0))
	_to_dex = int(entry.get("to_dex", 0)); _cancellable = is_evolution_cancellable(entry)
	_is_shiny = bool(pokemon.get("is_shiny")) if pokemon != null else bool(entry.get("is_shiny", false))
	_from_form = str(pokemon.call("effective_form")) if (pokemon != null and pokemon.has_method("effective_form")) else ""
	_to_form = "female" if (_to_dex in [678, 876, 902] and (int(pokemon.get("gender")) if pokemon != null else 0) == 2) else ""
	var nick: String = str(pokemon.get("nickname")).strip_edges() if pokemon != null else ""
	_old_label_tpl = UIRef.sanitize_text(nick) if not nick.is_empty() else ("{species:%d}" % _from_dex)
	_new_label_tpl = UIRef.sanitize_text(nick) if not nick.is_empty() else ("{species:%d}" % _to_dex)
	_commit_result.clear(); _played_cues.clear(); _committed = false; _evolved = false; _cancelled = false
	_cry_played = false; _finished_emitted = false; _phase = PHASE_INTRO; _anim_frame = 0; _flash_frame = 0
	_done_frame = 0; _accum = 0.0; _last_swap_idx = -1
	var an: Variant = opts.get("battle_audio", null)
	if an is Node and is_instance_valid(an as Node): _battle_audio = an as Node; _battle_audio.call("set_cache", _cache_dir, _no_rom)
	elif _battle_audio == null or not is_instance_valid(_battle_audio):
		_owned_audio = BattleAudioRef.new(); _owned_audio.name = "EvolutionAudio"; add_child(_owned_audio)
		_owned_audio.call("set_cache", _cache_dir, _no_rom); _battle_audio = _owned_audio
	_opened = true
	if is_node_ready():
		_build_ui_once(); _apply_chrome(); UIRef.release_stale_focus(self); _refresh_initial()
		if bool(opts.get("auto_start_evolving", false)): start_evolving()
func _refresh_initial() -> void:
	if not _ui_built: return
	var ft := AssetDBRef.sprite_front(_from_dex, _is_shiny, _from_form, _cache_dir, _no_rom)
	var tt := AssetDBRef.sprite_front(_to_dex, _is_shiny, _to_form, _cache_dir, _no_rom)
	var fp := _sprite_origin_for(ft); var tp := _sprite_origin_for(tt)
	_from_sprite.texture = ft; _from_sprite.position = fp; _from_sprite.scale = Vector2.ONE; _from_sprite.self_modulate = Color.WHITE; _from_sprite.visible = true
	_from_sil_sprite.texture = make_silhouette_texture(ft); _from_sil_sprite.position = fp; _from_sil_sprite.scale = Vector2.ONE; _from_sil_sprite.visible = false
	_to_sprite.texture = tt; _to_sprite.position = tp; _to_sprite.scale = Vector2.ONE; _to_sprite.self_modulate = Color.WHITE; _to_sprite.visible = false
	_to_sil_sprite.texture = make_silhouette_texture(tt); _to_sil_sprite.position = tp; _to_sil_sprite.scale = Vector2.ONE; _to_sil_sprite.visible = false
	_evo_arena_tex.visible = false; _flash_overlay.visible = false; _cancel_chip.visible = false
	for sp in _sparkle_nodes: sp.visible = false
	_phase = PHASE_INTRO
	_set_message_queue([TextTokensRef.resolve(BattleTextRef.evolution_started(_old_label_tpl), _cache_dir)])
func _update_sparkles(f: int, burst: bool) -> void:
	if burst and f >= 36:
		for sp in _sparkle_nodes: sp.visible = false
		return
	var prog: float = float(f) / float(36 if burst else EVOLVING_FRAMES)
	for i in range(_sparkle_nodes.size()):
		var sp := _sparkle_nodes[i]
		var tint := Color(0.76, 0.92, 1.0, 1.0) if (i % 2 == 0) else Color(1.0, 1.0, 1.0, 1.0)
		if burst:
			var ang: float = float(i) * (TAU / float(SPARKLE_COUNT)) + 0.25; var rad: float = 14.0 + prog * 58.0
			sp.position = Vector2(116.0 + cos(ang) * rad, 52.0 + sin(ang) * rad * 0.72)
			sp.self_modulate = Color(tint.r, tint.g, tint.b, clampf(1.0 - prog, 0.0, 1.0)); sp.visible = true
		else:
			var ang: float = float(i) * (TAU / float(SPARKLE_COUNT)) + float(f) * (0.06 + 0.10 * prog)
			var rx: float = lerpf(64.0, 26.0, prog) + 8.0 * sin(float(f) * 0.12 + float(i))
			var rise: float = fmod(float(f) * 1.15 + float(i) * 9.0, 96.0)
			var a: float = clampf(sin((rise / 96.0) * PI) * (0.45 + 0.55 * prog), 0.0, 1.0)
			sp.position = Vector2(116.0 + cos(ang) * rx, 98.0 - rise); sp.self_modulate = Color(tint.r, tint.g, tint.b, a); sp.visible = a > 0.05
func _set_message_queue(lines: Array[String]) -> void:
	_msg_queue = lines.duplicate()
	if _msg_queue.is_empty(): _msg_queue.append("")
	_msg_idx = 0; _load_msg_pages(_msg_queue[0])
func _load_msg_pages(raw: String) -> void:
	var pg: Dictionary = UIRef.paginate_message(raw, 208, _cache_dir, _no_rom)
	_msg_style = str(pg["style"]); _msg_line_h = int(pg["line_h"]); _msg_pages.clear()
	for p in (pg["pages"] as Array): _msg_pages.append(str(p))
	_msg_page_idx = 0; _render_msg()
func _render_msg() -> void:
	if not _ui_built or _msg_pages.is_empty(): return
	_last_msg_text = _msg_pages[clampi(_msg_page_idx, 0, _msg_pages.size() - 1)]
	var arr: bool = _phase in [PHASE_INTRO, PHASE_DONE, PHASE_CANCELLED]
	_msg_tex.texture = EmeraldFontRef.render_text_texture(_last_msg_text + (" ▼" if arr else ""), INK_WHITE, SHADOW_MSG, _msg_style, 208, _msg_line_h, HORIZONTAL_ALIGNMENT_LEFT, _cache_dir, _no_rom)
func start_evolving() -> void:
	if _phase != PHASE_INTRO: return
	_phase = PHASE_EVOLVING; _anim_frame = 0; _last_swap_idx = -1; _cancel_chip.visible = _cancellable
	_emit_sfx("stat_up", "evo_start"); _render_msg(); _apply_evolving_visuals(0)
func _apply_evolving_visuals(f: int) -> void:
	var st: Dictionary = compute_evo_frame_state(f); var bg_d: float = float(st["bg_dark"])
	_evo_arena_tex.visible = bg_d > 0.01; _evo_arena_tex.self_modulate = Color(1, 1, 1, bg_d)
	if str(st["stage"]) == "glow":
		var sc: float = float(st["from_scale"]); var sa: float = float(st["sil_alpha"])
		_from_sprite.visible = true; _from_sprite.scale = Vector2(sc, sc)
		_from_sil_sprite.visible = sa > 0.01; _from_sil_sprite.scale = Vector2(sc, sc); _from_sil_sprite.self_modulate = Color(1, 1, 1, sa)
		_to_sprite.visible = false; _to_sil_sprite.visible = false
	else:
		var sf: bool = (str(st["showing"]) == "from"); var fsc: float = float(st["from_scale"]); var tsc: float = float(st["to_scale"])
		_from_sprite.visible = false; _to_sprite.visible = false
		_from_sil_sprite.visible = sf; _from_sil_sprite.self_modulate = Color.WHITE; _from_sil_sprite.scale = Vector2(fsc, fsc)
		_to_sil_sprite.visible = not sf; _to_sil_sprite.self_modulate = Color.WHITE; _to_sil_sprite.scale = Vector2(tsc, tsc)
		var sidx: int = int(st["swap_index"])
		if bool(st["is_swap_edge"]) and sidx != _last_swap_idx:
			_last_swap_idx = sidx
			if sidx <= 18 and (sidx % 2 == 1): _emit_sfx("exp_tick", "evo_pulse")
	_update_sparkles(f, false)
func _enter_flash() -> void:
	_phase = PHASE_FLASH; _flash_frame = 0; _cancel_chip.visible = false
	if not _committed:
		_committed = true
		if _commit_cb.is_valid() and not _read_only_preview:
			var v: Variant = _commit_cb.call()
			_commit_result = v as Dictionary if v is Dictionary else {"ok": false, "evolved": false}
			_evolved = bool(_commit_result.get("ok", false)) and bool(_commit_result.get("evolved", true))
		else:
			_evolved = true; _commit_result = {"ok": true, "evolved": true, "from_dex": _from_dex, "to_dex": _to_dex, "learned_moves": [], "pending_moves": [], "shed_created": false}
	_apply_flash_visuals(0)
func _apply_flash_visuals(f: int) -> void:
	_flash_overlay.visible = true
	if f < FLASH_PEAK_FRAME:
		_flash_overlay.color = Color(1, 1, 1, clampf(float(f + 1) / float(FLASH_PEAK_FRAME), 0.0, 1.0))
	else:
		if f == FLASH_PEAK_FRAME:
			_from_sil_sprite.visible = false; _to_sil_sprite.visible = false
			_from_sprite.visible = not _evolved; _to_sprite.visible = _evolved
			_to_sprite.scale = Vector2.ONE; _from_sprite.scale = Vector2.ONE
			_evo_arena_tex.visible = _evolved; _evo_arena_tex.self_modulate = Color(1, 1, 1, 0.55)
			if _evolved and not _cry_played: _play_cry(_to_dex)
		_flash_overlay.color = Color(1, 1, 1, 1.0 - clampf(float(f - FLASH_PEAK_FRAME) / float(maxi(1, FLASH_FRAMES - FLASH_PEAK_FRAME)), 0.0, 1.0))
func _enter_done() -> void:
	_phase = PHASE_DONE; _done_frame = 0; _flash_overlay.visible = false
	_from_sil_sprite.visible = false; _to_sil_sprite.visible = false
	if not _evolved:
		_to_sprite.visible = false; _from_sprite.visible = true; _evo_arena_tex.visible = false
		_emit_sfx("menu_cancel", "evo_cancel")
		_set_message_queue([TextTokensRef.resolve("%s could not evolve." % _old_label_tpl, _cache_dir)]); return
	_from_sprite.visible = false; _to_sprite.visible = true; _to_sprite.scale = Vector2.ONE
	_evo_arena_tex.visible = true; _evo_arena_tex.self_modulate = Color(1, 1, 1, 0.35)
	_emit_sfx("caught_fanfare", "evo_fanfare")
	var lines: Array[String] = [TextTokensRef.resolve(BattleTextRef.evolution_completed(_old_label_tpl, _to_dex), _cache_dir)]
	for mid_v in (_commit_result.get("learned_moves", []) as Array):
		if int(mid_v) > 0: lines.append(TextTokensRef.resolve(BattleTextRef.move_learned(_new_label_tpl, int(mid_v)), _cache_dir))
	if bool(_commit_result.get("shed_created", false)):
		lines.append(TextTokensRef.resolve(BattleTextRef.evolution_shed_appeared(292), _cache_dir))
	_set_message_queue(lines); _update_sparkles(0, true)
func _cancel_evolution() -> void:
	if _phase != PHASE_EVOLVING or not _cancellable: return
	_phase = PHASE_CANCELLED; _cancelled = true; _evolved = false; _cancel_chip.visible = false
	_evo_arena_tex.visible = false; _flash_overlay.visible = false
	for sp in _sparkle_nodes: sp.visible = false
	_from_sil_sprite.visible = false; _to_sil_sprite.visible = false; _to_sprite.visible = false
	_from_sprite.visible = true; _from_sprite.scale = Vector2.ONE; _from_sprite.self_modulate = Color.WHITE
	_emit_sfx("menu_cancel", "evo_cancel")
	_set_message_queue([TextTokensRef.resolve(BattleTextRef.evolution_cancelled(_old_label_tpl), _cache_dir)])
func step_anim_frame() -> void:
	if not _opened or not _ui_built: return
	match _phase:
		PHASE_EVOLVING:
			_anim_frame += 1
			if _anim_frame >= EVOLVING_FRAMES: _enter_flash()
			else: _apply_evolving_visuals(_anim_frame)
		PHASE_FLASH:
			_flash_frame += 1
			if _flash_frame >= FLASH_FRAMES: _enter_done()
			else: _apply_flash_visuals(_flash_frame)
		PHASE_DONE: _done_frame += 1; _update_sparkles(_done_frame, true)
func step_anim_frames(count: int) -> void:
	for _i in range(maxi(0, count)): step_anim_frame()
func _process(delta: float) -> void:
	if not _opened or not _auto_tick or not (_phase in [PHASE_EVOLVING, PHASE_FLASH, PHASE_DONE]): return
	_accum += delta; var steps: int = 0
	while _accum + 0.0001 >= FRAME_DT and steps < 6: _accum -= FRAME_DT; step_anim_frame(); steps += 1
func _handle_confirm() -> void:
	match _phase:
		PHASE_INTRO:
			if _msg_page_idx < _msg_pages.size() - 1: _msg_page_idx += 1; _render_msg(); return
			start_evolving()
		PHASE_DONE, PHASE_CANCELLED:
			if _msg_page_idx < _msg_pages.size() - 1: _msg_page_idx += 1; _emit_sfx("menu_select"); _render_msg(); return
			if _msg_idx < _msg_queue.size() - 1: _msg_idx += 1; _emit_sfx("menu_select"); _load_msg_pages(_msg_queue[_msg_idx]); return
			if _finished_emitted: return
			_emit_sfx("menu_select"); _finished_emitted = true; _phase = PHASE_FINISHED
			evolution_finished.emit({"uid": _uid, "from_dex": _from_dex, "to_dex": _to_dex, "evolved": _evolved, "cancelled": _cancelled, "cancellable": _cancellable, "cry_played": _cry_played, "commit_result": _commit_result.duplicate(true)})
func _on_bottom_box_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if _phase in [PHASE_INTRO, PHASE_DONE, PHASE_CANCELLED]:
			var vp := get_viewport(); if vp != null: vp.set_input_as_handled()
			_handle_confirm()
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _opened or _phase == PHASE_FINISHED or not (event is InputEventKey): return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo or ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed: return
	var vp := get_viewport()
	match ke.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			if vp != null: vp.set_input_as_handled()
			_handle_confirm()
		KEY_ESCAPE, KEY_X:
			if vp != null: vp.set_input_as_handled()
			if _phase == PHASE_EVOLVING and _cancellable: _cancel_evolution()
			elif _phase in [PHASE_DONE, PHASE_CANCELLED]: _handle_confirm()
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_W, KEY_A, KEY_S, KEY_D:
			if vp != null: vp.set_input_as_handled()
func get_state() -> Dictionary:
	return {
		"phase": _phase, "anim_frame": _anim_frame, "flash_frame": _flash_frame, "uid": _uid,
		"from_dex": _from_dex, "to_dex": _to_dex, "cancellable": _cancellable, "evolved": _evolved,
		"cancelled": _cancelled, "cry_played": _cry_played, "message": _last_msg_text, "msg_index": _msg_idx,
		"msg_count": _msg_queue.size(), "played_cues": _played_cues.duplicate(),
		"from_visible": _from_sprite.visible if _from_sprite != null else false,
		"to_visible": _to_sprite.visible if _to_sprite != null else false,
		"from_sil_visible": _from_sil_sprite.visible if _from_sil_sprite != null else false,
		"to_sil_visible": _to_sil_sprite.visible if _to_sil_sprite != null else false,
		"cancel_chip_visible": _cancel_chip.visible if _cancel_chip != null else false,
	}
func apply_preview_stage(stage: String) -> void:
	if not _opened or not _ui_built: return
	_auto_tick = false
	match stage.strip_edges().to_lower():
		"intro": _refresh_initial()
		"glow": start_evolving(); step_anim_frames(18)
		"pulse": start_evolving(); step_anim_frames(46)
		"flash": _read_only_preview = true; start_evolving(); step_anim_frames(EVOLVING_FRAMES + FLASH_PEAK_FRAME - 1)
		"done": _read_only_preview = true; start_evolving(); step_anim_frames(TOTAL_ANIM_FRAMES)
		"cancelled": start_evolving(); step_anim_frames(40); _cancel_evolution()
func setup_screenshot(path: String, frames: int = 10) -> void:
	_ss_mode = true; _ss_path = path; _ss_target = maxi(2, frames); _ss_frames = 0
	if not RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw): RenderingServer.frame_post_draw.connect(_on_frame_post_draw)
func _on_frame_post_draw() -> void:
	if not _ss_mode: return
	_ss_frames += 1
	if _ss_frames >= _ss_target: _ss_mode = false; UIRef.save_viewport_screenshot(self, _ss_path, "EvolutionScene")
