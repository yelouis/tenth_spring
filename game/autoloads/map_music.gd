extends Node

## MapMusic — Overworld & Home Map Music Controller (Item 173 / Decision 129)
## Plays Tenth Spring's own 35 Ogg Vorbis loops with Emerald-style fades (128f walk = 16x8, 64f warp = 16x4).
## Strictly silent in headless mode except movie recordings with allow_movie_headless_audio enabled.

const MANIFEST_PATH := "res://assets/original/music/music_manifest.json"
const MUSIC_DIR := "res://assets/original/music/"
const FADE_STEPS := 16
const WALK_STEP_FRAMES := 8
const WARP_STEP_FRAMES := 4
const FRAME_SEC := 1.0 / 60.0

var allow_movie_headless_audio: bool = false

var _area_tracks: Dictionary = {}
var _city_tracks: Dictionary = {}
var _tracks_by_id: Dictionary = {}
var _streams: Dictionary = {}
var _used_globalize_fallback: bool = false

var _player: AudioStreamPlayer = null
var _target_id: String = ""
var _playing_id: String = ""
var _fading: bool = false
var _step_frames: int = WALK_STEP_FRAMES
var _fade_tick: int = 0
var _fade_step: int = 0
var _volume_linear: float = 0.0
var _accum_sec: float = 0.0
var _start_count: int = 0


func _ready() -> void:
	_ensure_player()
	_load_manifest()
	_apply_volume()


func _ensure_player() -> void:
	if _player != null and is_instance_valid(_player):
		return
	_player = AudioStreamPlayer.new()
	_player.name = "MusicPlayer"
	add_child(_player)


func _load_manifest() -> void:
	_area_tracks.clear()
	_city_tracks.clear()
	_tracks_by_id.clear()
	if not FileAccess.file_exists(MANIFEST_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not (parsed is Dictionary):
		return
	var doc := parsed as Dictionary
	var tracks_v: Variant = doc.get("tracks", [])
	if not (tracks_v is Array):
		return
	for t_v in (tracks_v as Array):
		if not (t_v is Dictionary):
			continue
		var t := t_v as Dictionary
		var tid := str(t.get("id", "")).strip_edges()
		var scope := str(t.get("scope", "")).strip_edges()
		var area_key := str(t.get("area", "")).strip_edges()
		if tid.is_empty():
			continue
		_tracks_by_id[tid] = t
		if scope == "area" and not area_key.is_empty():
			_area_tracks[area_key] = t
		elif scope == "city" and not area_key.is_empty():
			_city_tracks[area_key] = t


func get_player() -> AudioStreamPlayer:
	_ensure_player()
	return _player


func used_globalize_fallback() -> bool:
	return _used_globalize_fallback


func is_silent_mode() -> bool:
	if DisplayServer.get_name() == "headless":
		return not (allow_movie_headless_audio and OS.has_feature("movie"))
	return false


func _get_music_volume() -> float:
	var cfg := get_node_or_null("/root/Config") if is_inside_tree() else null
	if cfg == null and Engine.get_main_loop() is SceneTree:
		var root := (Engine.get_main_loop() as SceneTree).root
		if root != null:
			cfg = root.get_node_or_null("Config")
	if cfg != null and "music_volume" in cfg:
		return clampf(float(cfg.get("music_volume")), 0.0, 1.0)
	return 1.0


func _apply_volume() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var eff := clampf(_get_music_volume() * _volume_linear, 0.0, 1.0)
	_player.volume_db = linear_to_db(eff) if eff > 0.0001 else -80.0


func get_stream(track_id: String) -> AudioStreamOggVorbis:
	var tid := track_id.strip_edges()
	if tid.is_empty() or not _tracks_by_id.has(tid):
		return null
	if _streams.has(tid):
		return _streams[tid] as AudioStreamOggVorbis
	var meta := _tracks_by_id[tid] as Dictionary
	var res_path := MUSIC_DIR + str(meta.get("file", ""))
	var stream := AudioStreamOggVorbis.load_from_file(res_path)
	if stream == null:
		stream = AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(res_path))
		if stream != null:
			_used_globalize_fallback = true
	if stream == null:
		return null
	stream.loop = true
	var sr := maxi(1, int(meta.get("sample_rate", 48000)))
	stream.loop_offset = float(meta.get("loop_begin", 0)) / float(sr)
	_streams[tid] = stream
	return stream


func theme_for_area(place_id: String, area_id: String) -> String:
	var aid := area_id.strip_edges()
	var pid := place_id.strip_edges()
	if not aid.is_empty() and _area_tracks.has(aid):
		return str((_area_tracks[aid] as Dictionary).get("id", ""))
	if aid.begins_with("route:"):
		return ""
	if not pid.is_empty() and _city_tracks.has(pid):
		return str((_city_tracks[pid] as Dictionary).get("id", ""))
	return ""


func theme_for_home(starter_place_id: String) -> String:
	var pid := starter_place_id.strip_edges()
	if pid.is_empty():
		return ""
	if pid.begins_with("city:"):
		var camp_aid := "camp:" + pid.trim_prefix("city:")
		if _area_tracks.has(camp_aid):
			return str((_area_tracks[camp_aid] as Dictionary).get("id", ""))
	if _city_tracks.has(pid):
		return str((_city_tracks[pid] as Dictionary).get("id", ""))
	return ""


func on_area(place_id: String, area_id: String, how: String = "walk") -> void:
	var next_id := theme_for_area(place_id, area_id)
	var step_f := WARP_STEP_FRAMES if how == "warp" else WALK_STEP_FRAMES
	if next_id.is_empty():
		if area_id.strip_edges().begins_with("route:"):
			return
		_request_theme("", step_f)
		return
	_request_theme(next_id, step_f)


func on_home(starter_place_id: String) -> void:
	var next_id := theme_for_home(starter_place_id)
	_request_theme(next_id, WARP_STEP_FRAMES)


func on_battle_start() -> void:
	_ensure_player()
	_fading = false
	_fade_tick = 0
	_fade_step = 0
	_accum_sec = 0.0
	_playing_id = ""
	_volume_linear = 0.0
	_stop_player()
	_apply_volume()


func on_battle_end() -> void:
	_ensure_player()
	_fading = false
	_fade_tick = 0
	_fade_step = 0
	_accum_sec = 0.0
	if _target_id.is_empty():
		_playing_id = ""
		_volume_linear = 0.0
		_stop_player()
		_apply_volume()
		return
	_start_track(_target_id)


func stop_all() -> void:
	_ensure_player()
	_fading = false
	_fade_tick = 0
	_fade_step = 0
	_accum_sec = 0.0
	_target_id = ""
	_playing_id = ""
	_volume_linear = 0.0
	_stop_player()
	_apply_volume()


func get_target_id() -> String:
	return _target_id


func get_playing_id() -> String:
	return _playing_id


func get_fade_step() -> int:
	return _fade_step


func get_volume_linear() -> float:
	return _volume_linear


func get_start_count() -> int:
	return _start_count


func _process(delta: float) -> void:
	if not _fading:
		_accum_sec = 0.0
		return
	_accum_sec += maxf(0.0, delta)
	while _accum_sec >= FRAME_SEC:
		_accum_sec -= FRAME_SEC
		_tick_one_frame()
		if not _fading:
			_accum_sec = 0.0
			break


func step_frames(n: int) -> void:
	for _i in range(maxi(0, n)):
		_tick_one_frame()


func _request_theme(next_id: String, step_frames_val: int) -> void:
	_ensure_player()
	if _fading:
		_target_id = next_id
		return
	if _playing_id.is_empty():
		if next_id.is_empty():
			_target_id = ""
			_volume_linear = 0.0
			_apply_volume()
			return
		_target_id = next_id
		_start_track(next_id)
		return
	if next_id == _playing_id:
		_target_id = next_id
		return
	_target_id = next_id
	_fading = true
	_step_frames = step_frames_val
	_fade_tick = 0
	_fade_step = 0
	_accum_sec = 0.0
	_volume_linear = 1.0
	_apply_volume()


func _tick_one_frame() -> void:
	if not _fading:
		return
	_fade_tick += 1
	var step := int(_fade_tick / _step_frames)
	if step >= FADE_STEPS:
		_finish_fade()
		return
	if step != _fade_step:
		_fade_step = step
		_volume_linear = float(FADE_STEPS - _fade_step) / float(FADE_STEPS)
		_apply_volume()


func _finish_fade() -> void:
	_fading = false
	_fade_tick = 0
	_fade_step = 0
	_accum_sec = 0.0
	if _target_id.is_empty():
		_stop_player()
		_playing_id = ""
		_volume_linear = 0.0
		_apply_volume()
		return
	_start_track(_target_id)


func _stop_player() -> void:
	if _player != null and is_instance_valid(_player):
		_player.stop()


func _start_track(track_id: String) -> void:
	_ensure_player()
	_stop_player()
	var stream := get_stream(track_id)
	if stream == null:
		_playing_id = ""
		_volume_linear = 0.0
		_apply_volume()
		return
	_playing_id = track_id
	_volume_linear = 1.0
	_start_count += 1
	_apply_volume()
	_player.stream = stream
	if not is_silent_mode():
		_player.play(0.0)
