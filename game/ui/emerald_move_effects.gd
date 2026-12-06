class_name EmeraldMoveEffects
extends RefCounted

## Emerald Move Effect Player for All 778 Moves (Item 129 — Decision 101).
## Renders 18 types x 5 kinds on Emerald's 240x160 (x4 NEAREST) canvas using extracted BPEE
## particle PNG sheets in battle_ui/particles/. All timings are tuning/new (documented in §6h).

const AssetDBRef := preload("res://rom/asset_db.gd")
const MOVE_EFFECTS_PATH := "res://config/move_effects.json"
const BATTLE_UI_MAP_PATH := "res://config/emerald_battle_ui_map.json"

const KIND_DURATIONS: Dictionary = {
	"physical_contact": 36,
	"physical_range": 40,
	"special": 44,
	"status_target": 38,
	"status_user": 34,
}
const PLAYER_CENTER := Vector2(72.0, 80.0)
const OPP_CENTER := Vector2(176.0, 44.0)

# Per-type primary sheet, contact overlay, accent sheet, subtle palette tint, and fallback RGB.
const TYPE_SPECS: Array[Dictionary] = [
	{"p": "star_flare",   "ov": "impact_splat", "ac": "pulse_ring",   "tint": Color(1.00, 0.98, 0.90, 1.0), "fb": Color8(248, 238, 200, 255)}, # 0 normal
	{"p": "heavy_impact", "ov": "heavy_impact", "ac": "impact_splat", "tint": Color(1.00, 0.72, 0.56, 1.0), "fb": Color8(232, 92, 60, 255)},   # 1 fighting
	{"p": "wind_wave",    "ov": "cut_arc",      "ac": "pulse_ring",   "tint": Color(0.82, 0.95, 1.00, 1.0), "fb": Color8(168, 218, 255, 255)}, # 2 flying
	{"p": "violet_flame", "ov": "impact_splat", "ac": "pulse_ring",   "tint": Color(0.95, 0.65, 1.00, 1.0), "fb": Color8(192, 82, 224, 255)},  # 3 poison
	{"p": "earth_shard",  "ov": "heavy_impact", "ac": "pulse_ring",   "tint": Color(0.96, 0.80, 0.52, 1.0), "fb": Color8(216, 168, 84, 255)},  # 4 ground
	{"p": "boulder",      "ov": "heavy_impact", "ac": "earth_shard",  "tint": Color(0.92, 0.86, 0.72, 1.0), "fb": Color8(184, 152, 96, 255)},  # 5 rock
	{"p": "jagged_spark", "ov": "cut_arc",      "ac": "shimmer",      "tint": Color(0.72, 1.00, 0.36, 1.0), "fb": Color8(152, 216, 56, 255)},  # 6 bug
	{"p": "dark_orb",     "ov": "impact_splat", "ac": "spirit_flame", "tint": Color(0.86, 0.72, 1.00, 1.0), "fb": Color8(124, 92, 196, 255)},  # 7 ghost
	{"p": "cut_arc",      "ov": "cut_arc",      "ac": "shimmer",      "tint": Color(0.84, 0.92, 1.00, 1.0), "fb": Color8(188, 206, 224, 255)}, # 8 steel
	{"p": "flame_burst",  "ov": "impact_splat", "ac": "pulse_ring",   "tint": Color(1.00, 1.00, 1.00, 1.0), "fb": Color8(255, 124, 42, 255)},  # 9 fire
	{"p": "water_drop",   "ov": "impact_splat", "ac": "pulse_ring",   "tint": Color(1.00, 1.00, 1.00, 1.0), "fb": Color8(72, 168, 255, 255)},  # 10 water
	{"p": "leaf_flutter", "ov": "cut_arc",      "ac": "shimmer",      "tint": Color(1.00, 1.00, 1.00, 1.0), "fb": Color8(92, 208, 86, 255)},   # 11 grass
	{"p": "bolt_strike",  "ov": "impact_splat", "ac": "jagged_spark", "tint": Color(1.00, 1.00, 1.00, 1.0), "fb": Color8(255, 228, 48, 255)},  # 12 electric
	{"p": "psy_ring",     "ov": "impact_splat", "ac": "pulse_ring",   "tint": Color(1.00, 0.52, 0.92, 1.0), "fb": Color8(248, 108, 192, 255)}, # 13 psychic
	{"p": "frost_shard",  "ov": "cut_arc",      "ac": "shimmer",      "tint": Color(1.00, 1.00, 1.00, 1.0), "fb": Color8(136, 224, 255, 255)}, # 14 ice
	{"p": "spirit_flame", "ov": "cut_arc",      "ac": "pulse_ring",   "tint": Color(0.62, 0.74, 1.00, 1.0), "fb": Color8(108, 118, 248, 255)}, # 15 dragon
	{"p": "dark_smoke",   "ov": "cut_arc",      "ac": "dark_orb",     "tint": Color(0.75, 0.60, 0.85, 1.0), "fb": Color8(96, 72, 118, 255)},   # 16 dark
	{"p": "shimmer",      "ov": "star_flare",   "ac": "star_flare",   "tint": Color(1.00, 0.68, 0.92, 1.0), "fb": Color8(255, 152, 212, 255)}, # 17 fairy
]

static var _move_table_cache: Dictionary = {}
static var _particle_meta_cache: Dictionary = {}

var _scene: Control
var _canvas: Control
var _layer: Control
var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _no_rom: bool = false

var _playing: bool = false
var _frame: int = 0
var _total: int = 0
var _type_id: int = 0
var _kind: String = "physical_contact"
var _particle_key: String = "impact_splat"
var _side: int = 0
var _src: Vector2 = PLAYER_CENTER
var _dst: Vector2 = OPP_CENTER
var _particles: Array[Dictionary] = []
var _lunge_sprite: Control = null
var _lunge_rest_pos: Vector2 = Vector2.ZERO


func _init(scene: Control, canvas: Control, fx_parent: Control) -> void:
	_scene = scene; _canvas = canvas
	var parent_node: Node = fx_parent if fx_parent != null else canvas
	_layer = Control.new()
	_layer.name = "MoveEffectLayer"
	_layer.size = Vector2(240, 160)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_layer.draw.connect(_on_layer_draw)
	parent_node.add_child(_layer)


func set_cache(cache_dir: String, no_rom: bool) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom


static func _ensure_tables_loaded() -> void:
	if _move_table_cache.is_empty() and FileAccess.file_exists(MOVE_EFFECTS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MOVE_EFFECTS_PATH))
		if parsed is Dictionary and (parsed as Dictionary).get("moves", null) is Dictionary:
			_move_table_cache = (parsed as Dictionary)["moves"] as Dictionary
	if _particle_meta_cache.is_empty() and FileAccess.file_exists(BATTLE_UI_MAP_PATH):
		var parsed2: Variant = JSON.parse_string(FileAccess.get_file_as_string(BATTLE_UI_MAP_PATH))
		if parsed2 is Dictionary and (parsed2 as Dictionary).get("particles", null) is Array:
			for pv in ((parsed2 as Dictionary)["particles"] as Array):
				if pv is Dictionary:
					var pd: Dictionary = pv
					_particle_meta_cache[str(pd.get("id", ""))] = {
						"fw": maxi(8, int(pd.get("tw", 4)) * 8),
						"fh": maxi(8, int(pd.get("th", 4)) * 8),
						"frames": maxi(1, int(pd.get("frames", 1))),
					}


static func lookup_move_effect(move_id: int) -> Dictionary:
	_ensure_tables_loaded()
	var entry: Variant = _move_table_cache.get(str(move_id), null)
	if entry is Dictionary:
		return (entry as Dictionary).duplicate()
	return {"type_id": 0, "kind": "physical_contact", "particle": "impact_splat"}


func is_playing() -> bool:
	return _playing


func get_active_particle_count() -> int:
	return _particles.size()


func resolve_opp_center() -> Vector2:
	if _scene != null and _scene.has_method("get_enemy_visual_center_canvas"):
		return _scene.call("get_enemy_visual_center_canvas") as Vector2
	return OPP_CENTER


func get_endpoints() -> Dictionary:
	return {"src": _src, "dst": _dst, "src_screen": _src * 4.0, "dst_screen": _dst * 4.0}


func reset() -> void:
	_restore_lunge_sprite()
	_playing = false
	_frame = 0
	_total = 0
	_particles.clear()
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_redraw()


func _restore_lunge_sprite() -> void:
	if _lunge_sprite != null and is_instance_valid(_lunge_sprite):
		_lunge_sprite.position = _lunge_rest_pos
	_lunge_sprite = null


func start_effect(ev: Dictionary) -> int:
	reset()
	_ensure_tables_loaded()
	var mid := int(ev.get("move_id", 0))
	var entry := lookup_move_effect(mid)
	_type_id = clampi(int(ev.get("override_type_id", entry.get("type_id", 0))), 0, 17)
	var raw_kind := str(ev.get("override_kind", entry.get("kind", "physical_contact")))
	_kind = raw_kind if KIND_DURATIONS.has(raw_kind) else "physical_contact"
	var spec: Dictionary = TYPE_SPECS[_type_id]
	var pkey := str(entry.get("particle", spec["p"]))
	if ev.has("override_type_id") or ev.has("override_kind"):
		pkey = str(spec["p"])
		if _type_id == 0 and _kind == "physical_contact": pkey = "impact_splat"
		elif _type_id == 0 and _kind == "status_target": pkey = "pulse_ring"
		elif _type_id == 0 and _kind == "status_user": pkey = "shimmer"
	_particle_key = pkey if _particle_meta_cache.has(pkey) else str(spec["p"])
	_side = clampi(int(ev.get("side", 0)), 0, 1)
	var opp_c := resolve_opp_center()
	_src = PLAYER_CENTER if _side == 0 else opp_c
	_dst = opp_c if _side == 0 else PLAYER_CENTER
	_total = int(KIND_DURATIONS[_kind])
	_frame = 0
	_playing = true
	if _kind == "physical_contact" and _canvas != null:
		var sp := _canvas.get_node_or_null("PlayerSprite" if _side == 0 else "EnemySprite") as Control
		if sp != null:
			_lunge_sprite = sp
			_lunge_rest_pos = sp.position
	if _scene != null and _scene.has_signal("anim_cue"):
		_scene.emit_signal("anim_cue", "move_effect", {"move_id": mid, "type_id": _type_id, "kind": _kind, "side": _side})
	return _total


func step_frame() -> bool:
	if not _playing:
		return false
	_frame += 1
	_particles.clear()
	var spec: Dictionary = TYPE_SPECS[_type_id]
	var tint: Color = spec["tint"] as Color
	var ov_key: String = str(spec["ov"])
	var ac_key: String = str(spec["ac"])
	match _kind:
		"physical_contact": _build_physical_contact(tint, ov_key, ac_key)
		"physical_range": _build_physical_range(tint, ov_key, ac_key)
		"special": _build_special(tint, ac_key)
		"status_target": _build_status_target(tint, ac_key)
		"status_user": _build_status_user(tint, ac_key)
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_redraw()
	if _frame >= _total:
		reset()
		return false
	return true


func _add_p(key: String, pos: Vector2, u: float, tint: Color, sc: float = 1.0, rot: float = 0.0, alpha: float = 1.0, frame_override: int = -1) -> void:
	var meta: Dictionary = _particle_meta_cache.get(key, {"fw": 32, "fh": 32, "frames": 1})
	var nframes := int(meta["frames"])
	var fi := frame_override
	if fi < 0:
		var usable := mini(nframes, 4) if key == "frost_shard" else nframes
		fi = clampi(int(floor(clampf(u, 0.0, 0.999) * float(usable))), 0, nframes - 1)
	else:
		fi = clampi(fi, 0, nframes - 1)
	var col := Color(tint.r, tint.g, tint.b, clampf(alpha, 0.0, 1.0))
	_particles.append({"key": key, "pos": pos, "fi": fi, "col": col, "sc": sc, "rot": rot})


func _build_physical_contact(tint: Color, ov_key: String, ac_key: String) -> void:
	var dir := (_dst - _src).normalized()
	# Attacker lunge frames 1..10, recoil 11..20
	if _lunge_sprite != null and is_instance_valid(_lunge_sprite):
		if _frame <= 10:
			var lu := sin((float(_frame) / 10.0) * PI * 0.5)
			_lunge_sprite.position = _lunge_rest_pos + dir * (24.0 * lu)
		elif _frame <= 20:
			var ru := float(_frame - 10) / 10.0
			_lunge_sprite.position = _lunge_rest_pos + dir * (24.0 * (1.0 - ru))
		else:
			_lunge_sprite.position = _lunge_rest_pos
	# Motion streak behind attacker (frames 1..13)
	if _frame <= 13:
		var tu := float(_frame) / 13.0
		for k in range(2):
			var lag := Vector2(-dir.x, -dir.y) * float(8 + k * 10)
			_add_p(_particle_key, _src + dir * (20.0 * tu) + lag, tu, tint, 0.85, 0.0, (1.0 - tu) * 0.85)
	# Impact overlay at defender (frames 10..21)
	if _frame >= 10 and _frame <= 21:
		var iu := float(_frame - 10) / 11.0
		var ov_tint := tint if ov_key == "cut_arc" or _type_id in [1, 6, 8, 16] else Color.WHITE
		_add_p(ov_key, _dst + Vector2(0.0, -2.0), iu, ov_tint, 1.05, 0.0, 1.0 - iu * 0.25)
	# Radial type particle burst on defender (frames 14..36)
	if _frame >= 14:
		var bu := float(_frame - 14) / 22.0
		for i in range(8):
			var a := float(i) * (TAU / 8.0) + 0.35
			var rad := 6.0 + bu * 30.0
			var ppos := _dst + Vector2(cos(a) * rad, sin(a) * rad * 0.78)
			var pkey := _particle_key if (i % 2 == 0 or _type_id != 16) else ac_key
			var fi_ov := (4 + clampi(int(bu * 4.0), 0, 3)) if pkey == "water_drop" else -1
			_add_p(pkey, ppos, bu, tint, lerpf(1.0, 0.75, bu), a if pkey == "wind_wave" else 0.0, 1.0 - bu * 0.85, fi_ov)


func _build_physical_range(tint: Color, ov_key: String, ac_key: String) -> void:
	# 5 staggered arced projectiles launched frames 1, 5, 9, 13, 17 (flight 16f each)
	for i in range(5):
		var start_f := 1 + i * 4
		var loc := _frame - start_f
		if loc >= 0 and loc <= 16:
			var u := float(loc) / 16.0
			var lane := float(i - 2) * 5.0
			var pos := _src.lerp(_dst, u) + Vector2(0.0, -sin(u * PI) * 18.0 + lane * (1.0 - u * 0.5))
			var fi_ov := clampi(int(u * 4.0), 0, 3) if _particle_key == "water_drop" else -1
			var rot := (atan2(_dst.y - _src.y, _dst.x - _src.x)) if _particle_key == "wind_wave" else (u * TAU * 0.5 if _particle_key in ["boulder", "earth_shard", "star_flare"] else 0.0)
			_add_p(_particle_key, pos, u, tint, 1.0, rot, 1.0, fi_ov)
	# Impact overlay & 6 shattering shards at target (frames 17..40)
	if _frame >= 17 and _frame <= 28:
		var iu := float(_frame - 17) / 11.0
		_add_p(ov_key, _dst, iu, tint if ov_key == "cut_arc" else Color.WHITE, 1.0, 0.0, 1.0 - iu * 0.3)
	if _frame >= 20:
		var bu := float(_frame - 20) / 20.0
		for i in range(6):
			var a := float(i) * (TAU / 6.0) + 0.25
			var rad := 5.0 + bu * 28.0
			var ppos := _dst + Vector2(cos(a) * rad, sin(a) * rad * 0.72 + bu * bu * 8.0)
			var pkey := _particle_key if i < 4 else ac_key
			_add_p(pkey, ppos, bu, tint, lerpf(0.95, 0.65, bu), 0.0, 1.0 - bu * 0.85)


func _build_special(tint: Color, ac_key: String) -> void:
	# Charge pulse at attacker (frames 1..10)
	if _frame <= 10:
		var cu := float(_frame) / 10.0
		_add_p("pulse_ring", _src, cu, tint, lerpf(0.9, 0.35, cu), 0.0, sin(cu * PI) * 0.9)
		_add_p(_particle_key, _src, cu, tint, 0.85, 0.0, sin(cu * PI))
	# Sweeping 10-particle elemental volley/stream (frames 6..32)
	for i in range(10):
		var start_f := 6 + i * 2
		var loc := _frame - start_f
		if loc >= 0 and loc <= 14:
			var u := float(loc) / 14.0
			var pos: Vector2
			var rot := 0.0
			var fi_ov := -1
			if _type_id == 12:
				# Electric: crackling bolt drops vertically onto target + sparks bridge across
				pos = _dst + Vector2(sin(float(i) * 1.9) * 14.0, lerpf(-38.0, 4.0, u)) if (i % 2 == 0) else _src.lerp(_dst, u) + Vector2(0.0, sin(u * TAU * 2.0 + float(i)) * 7.0)
			elif _type_id == 4:
				# Ground: seismic shards erupt upward beneath target
				pos = _dst + Vector2(float((i % 5) - 2) * 10.0, lerpf(24.0, -14.0, sin(u * PI * 0.8)))
			elif _type_id == 13:
				# Psychic: parallel expanding psy_rings sweeping straight attacker -> target
				pos = _src.lerp(_dst, u)
			else:
				var perp := Vector2(-(_dst.y - _src.y), _dst.x - _src.x).normalized()
				var wave := sin(u * TAU * 1.5 + float(i) * 0.85) * 9.0
				pos = _src.lerp(_dst, u) + perp * wave
				if _particle_key == "wind_wave": rot = atan2(_dst.y - _src.y, _dst.x - _src.x)
				elif _particle_key == "water_drop": fi_ov = clampi(int(u * 4.0), 0, 3)
			var pkey := _particle_key if (_type_id != 12 or i % 2 == 0) else "jagged_spark"
			var sc := lerpf(0.7, 1.15, u) if _type_id == 13 else lerpf(0.85, 1.05, sin(u * PI))
			_add_p(pkey, pos, u, tint, sc, rot, 1.0, fi_ov)
	# Climax shockwave ring & 8-particle bloom on target (frames 24..44)
	if _frame >= 24:
		var bu := float(_frame - 24) / 20.0
		_add_p("pulse_ring", _dst, bu, tint, lerpf(0.35, 1.15, bu), 0.0, (1.0 - bu) * 0.95)
		for i in range(8):
			var a := float(i) * (TAU / 8.0) + bu * 0.7
			var rad := 6.0 + bu * 28.0
			var ppos := _dst + Vector2(cos(a) * rad, sin(a) * rad * 0.76)
			var pkey := _particle_key if i < 6 else ac_key
			var fi_ov := (4 + clampi(int(bu * 4.0), 0, 3)) if pkey == "water_drop" else -1
			_add_p(pkey, ppos, bu, tint, lerpf(1.05, 0.7, bu), 0.0, 1.0 - bu * 0.8, fi_ov)


func _build_status_target(tint: Color, ac_key: String) -> void:
	var u := float(_frame) / float(_total)
	# Two pulsing rings tightening on target
	for r_i in range(2):
		var ru := fmod(u * 2.0 + float(r_i) * 0.5, 1.0)
		_add_p("pulse_ring", _dst, ru, tint, lerpf(1.05, 0.35, ru), 0.0, sin(ru * PI) * 0.85)
	# 6 orbiting type particles swirling 1.5 turns around target
	var rx := lerpf(28.0, 14.0, u); var ry := lerpf(16.0, 8.0, u)
	for i in range(6):
		var a := float(i) * (TAU / 6.0) + u * TAU * 1.5
		var ppos := _dst + Vector2(cos(a) * rx, sin(a) * ry)
		var pkey := _particle_key if (i % 2 == 0 or ac_key == "pulse_ring") else ac_key
		_add_p(pkey, ppos, fmod(u * 1.6 + float(i) * 0.15, 1.0), tint, 0.9, 0.0, sin(u * PI) * 0.95 + 0.15)


func _build_status_user(tint: Color, ac_key: String) -> void:
	var u := float(_frame) / float(_total)
	var base := _src + Vector2(0.0, 18.0)
	# Rising luminous ring enveloping user
	_add_p("pulse_ring", base + Vector2(0.0, -u * 34.0), u, tint, lerpf(0.65, 1.05, u), 0.0, sin(u * PI) * 0.9)
	# 8 rising type particles + sparkles spiraling upward
	for i in range(8):
		var phase := fmod(u + float(i) * 0.125, 1.0)
		var a := float(i) * (TAU / 8.0) + phase * TAU * 1.2
		var ppos := base + Vector2(cos(a) * 20.0, -phase * 46.0 + sin(a) * 5.0)
		var pkey := _particle_key if (i % 2 == 0) else ("shimmer" if ac_key == "pulse_ring" else ac_key)
		_add_p(pkey, ppos, phase, tint, lerpf(0.85, 1.0, sin(phase * PI)), 0.0, sin(phase * PI))


func _on_layer_draw() -> void:
	if _particles.is_empty():
		return
	var fb_col: Color = TYPE_SPECS[_type_id]["fb"] as Color
	for p in _particles:
		var pkey: String = str(p["key"])
		var pos: Vector2 = p["pos"] as Vector2
		var col: Color = p["col"] as Color
		var sc: float = float(p["sc"])
		var rot: float = float(p["rot"])
		var fi: int = int(p["fi"])
		var tex := AssetDBRef.battle_ui_texture("particles/%s.png" % pkey, _cache_dir, _no_rom)
		var meta: Dictionary = _particle_meta_cache.get(pkey, {"fw": 32, "fh": 32, "frames": 1})
		var fw := float(meta["fw"]); var fh := float(meta["fh"])
		_layer.draw_set_transform(Vector2(roundf(pos.x), roundf(pos.y)), rot, Vector2(sc, sc))
		if tex != null:
			_layer.draw_texture_rect_region(tex, Rect2(-fw * 0.5, -fh * 0.5, fw, fh), Rect2(float(fi) * fw, 0.0, fw, fh), col)
		else:
			var fc := Color(fb_col.r, fb_col.g, fb_col.b, col.a)
			if pkey == "pulse_ring" or pkey == "psy_ring":
				_layer.draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 16, fc, 2.0)
			else:
				_layer.draw_rect(Rect2(-5.0, -5.0, 10.0, 10.0), fc)
	_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
