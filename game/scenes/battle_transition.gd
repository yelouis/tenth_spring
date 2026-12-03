extends Control

## game/scenes/battle_transition.gd — Reusable Emerald Wild-Battle Transition (Item 128 / Decision 98)
## Selection rules & 60 fps frame counts cited from pret/pokeemerald:
##   src/battle_setup.c:114-120, 790-810 & src/battle_transition.c:740,1121,1151-1167,1906-1929,2102-2217,2726-2793,3590-4020

signal anim_cue(cue_name: String, payload: Dictionary)
signal transition_finished()

const FRAME_DT: float = 1.0 / 60.0
const FLASH_FRAMES: int = 48 # CreateIntroTask(0,0,3,2,2): 3 flashes * (8f up + 8f down)
const WIPE_FRAMES: Dictionary = {
	"slice": 34,            # B_TRANSITION_SLICE (battle_transition.c:2726-2793)
	"white_bars_fade": 88,  # B_TRANSITION_WHITE_BARS_FADE (battle_transition.c:740, 3590-3746)
	"clockwise_wipe": 50,   # B_TRANSITION_CLOCKWISE_WIPE (battle_transition.c:1906-1929)
	"grid_squares": 72,     # B_TRANSITION_GRID_SQUARES (battle_transition.c:3785-3804)
	"blur": 75,             # B_TRANSITION_BLUR (battle_transition.c:1151-1167)
	"wave": 35,             # B_TRANSITION_WAVE (battle_transition.c:2189-2217)
	"ripple": 89,           # B_TRANSITION_RIPPLE (battle_transition.c:2102-2134)
}

@onready var emerald_canvas: Control = $EmeraldCanvas

var _capture_tex: Texture2D = null
var _pattern: String = "slice"
var _playing: bool = false
var _frame: int = 0
var _total_frames: int = 82
var _accum: float = 0.0
var _canvas_connected: bool = false


static func select_wild_transition(
	zone_id: String,
	enemy_level: int,
	player_level: int,
	is_water: bool = false,
	is_cave: bool = false,
	is_flash: bool = false
) -> String:
	var col: int = 0 if enemy_level < player_level else 1
	var z := zone_id.strip_edges().to_lower()
	if is_water or z in ["water", "pond", "underwater"]:
		return "wave" if col == 0 else "ripple"
	if is_flash:
		return "blur" if col == 0 else "grid_squares"
	if is_cave or z in ["cave", "ruins"]:
		return "clockwise_wipe" if col == 0 else "grid_squares"
	return "slice" if col == 0 else "white_bars_fade"


static func total_frames_for_pattern(pattern: String) -> int:
	return FLASH_FRAMES + int(WIPE_FRAMES.get(pattern, 34))


func _ready() -> void:
	size = Vector2(960.0, 640.0)
	_ensure_canvas_hook()


func _ensure_canvas_hook() -> void:
	if _canvas_connected or emerald_canvas == null: return
	_canvas_connected = true
	emerald_canvas.draw.connect(_on_canvas_draw)


func start_transition(capture_tex: Texture2D, pattern: String = "slice") -> void:
	_ensure_canvas_hook()
	_capture_tex = capture_tex
	_pattern = pattern if WIPE_FRAMES.has(pattern) else "slice"
	_frame = 0
	_accum = 0.0
	_total_frames = total_frames_for_pattern(_pattern)
	_playing = true
	visible = true
	anim_cue.emit("transition_start", {"pattern": _pattern, "total_frames": _total_frames})
	if emerald_canvas != null: emerald_canvas.queue_redraw()


func is_playing() -> bool:
	return _playing


func get_pattern() -> String:
	return _pattern


func get_frame() -> int:
	return _frame


func step_frame() -> void:
	if not _playing: return
	_frame += 1
	if emerald_canvas != null: emerald_canvas.queue_redraw()
	if _frame >= _total_frames:
		_playing = false
		transition_finished.emit()


func _process(delta: float) -> void:
	if not _playing: return
	_accum += minf(delta, 0.1)
	while _playing and _accum >= FRAME_DT - 0.0001:
		_accum = maxf(0.0, _accum - FRAME_DT)
		step_frame()


func _draw_captured(rect: Rect2) -> void:
	if _capture_tex != null:
		emerald_canvas.draw_texture_rect(_capture_tex, rect, false)
	else:
		emerald_canvas.draw_rect(rect, Color8(24, 32, 40, 255))


func _draw_strip(y: float, h: float, dx: float, tint: Color = Color.WHITE) -> void:
	if _capture_tex == null:
		emerald_canvas.draw_rect(Rect2(dx, y, 240.0, h), Color8(48, 64, 80, 255) * tint)
		return
	var tw := float(_capture_tex.get_width()); var th := float(_capture_tex.get_height())
	var src := Rect2(0.0, (y / 160.0) * th, tw, (h / 160.0) * th)
	emerald_canvas.draw_texture_rect_region(_capture_tex, Rect2(dx, y, 240.0, h), src, tint)


func _on_canvas_draw() -> void:
	var full := Rect2(0.0, 0.0, 240.0, 160.0)
	emerald_canvas.draw_rect(full, Color.BLACK)
	if _frame >= _total_frames:
		return
	if _frame < FLASH_FRAMES:
		_draw_captured(full)
		var lf := _frame % 16
		var amt := (float(lf) / 8.0) if lf < 8 else (float(16 - lf) / 8.0)
		emerald_canvas.draw_rect(full, Color(0.92, 0.92, 0.94, amt * 0.78))
		return

	var pf := _frame - FLASH_FRAMES
	var w_len := float(maxi(1, int(WIPE_FRAMES.get(_pattern, 34))))
	var t := clampf(float(pf) / w_len, 0.0, 1.0)
	match _pattern:
		"slice":
			var dx := clampf(pow(t, 2.2) * 240.0, 0.0, 240.0)
			for i in range(80):
				_draw_strip(float(i * 2), 2.0, -dx if (i & 1) == 0 else dx)
		"white_bars_fade":
			_draw_captured(full)
			for i in range(8):
				var prog := clampf(float(pf - i * 5) / 32.0, 0.0, 1.0)
				if prog <= 0.0: continue
				var bw := prog * 240.0
				var bx := 0.0 if (i & 1) == 0 else (240.0 - bw)
				emerald_canvas.draw_rect(Rect2(bx, float(i * 20), bw, 20.0), Color8(248, 248, 248, 255))
			if pf >= 72:
				emerald_canvas.draw_rect(full, Color(0.0, 0.0, 0.0, clampf(float(pf - 72) / 16.0, 0.0, 1.0)))
		"clockwise_wipe":
			_draw_captured(full)
			var ang := t * TAU
			if ang > 0.001:
				var pts := PackedVector2Array([Vector2(120.0, 80.0)])
				var segs := maxi(2, int(ceil(ang / (TAU / 36.0))))
				for s in range(segs + 1):
					var a := -PI * 0.5 + (ang * float(s) / float(segs))
					pts.append(Vector2(120.0 + cos(a) * 200.0, 80.0 + sin(a) * 200.0))
				emerald_canvas.draw_colored_polygon(pts, Color.BLACK)
		"grid_squares":
			_draw_captured(full)
			var step_i := pf / 4
			for gy in range(10):
				for gx in range(15):
					var local_s := step_i - ((gx + gy) % 6)
					var sz := clampf(float(local_s) * 2.0, 0.0, 16.0)
					if sz > 0.0:
						var pad := (16.0 - sz) * 0.5
						emerald_canvas.draw_rect(Rect2(float(gx * 16) + pad, float(gy * 16) + pad, sz, sz), Color.BLACK)
			if pf >= 56:
				emerald_canvas.draw_rect(full, Color(0.0, 0.0, 0.0, clampf(float(pf - 56) / 16.0, 0.0, 1.0)))
		"blur":
			var step_b := pf / 5
			var spread := float(step_b) * 1.5
			var bright := clampf(1.0 - float(step_b) / 15.0, 0.0, 1.0)
			for i in range(40):
				var off := (spread if (i & 1) == 0 else -spread)
				_draw_strip(float(i * 4), 4.0, off, Color(bright, bright, bright, 1.0))
		"wave":
			var shift := t * 260.0
			for i in range(40):
				var y := float(i * 4)
				var wx := sin(y * 0.09 + float(pf) * 0.38) * (t * 24.0) + shift
				_draw_strip(y, 4.0, wx)
		"ripple":
			var amp := clampf(float(pf) / 81.0, 0.0, 1.0) * 32.0
			for i in range(40):
				var y := float(i * 4)
				var wx := sin(y * 0.14 + float(pf) * 0.42) * amp
				_draw_strip(y, 4.0, wx)
			if pf >= 81:
				emerald_canvas.draw_rect(full, Color(0.0, 0.0, 0.0, clampf(float(pf - 81) / 8.0, 0.0, 1.0)))
