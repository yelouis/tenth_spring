class_name BattleAudio
extends Node

## Emerald Battle Music, 22 Battle SFX, and #1-905 Cry Playback Controller (Item 130b / Item 138).
## Reads cached WAV and Ogg Vorbis streams strictly via AssetDB (zero ROM reads).
## Enforces Config.battle_volume (default 0.8) and strict headless silence (§3.6:399).

const AssetDBRef := preload("res://rom/asset_db.gd")

const SFX_POOL_SIZE := 4
const CUE_TO_SFX: Dictionary = {
	"menu_move": "menu_select",
	"menu_select": "menu_select",
	"menu_cancel": "menu_select",
	"hit_not_effective": "hit_not_effective",
	"hit_normal": "hit_normal",
	"hit_super_effective": "hit_super_effective",
	"ball_throw": "ball_throw",
	"ball_open": "ball_open",
	"ball_absorb": "ball_absorb",
	"ball_bounce_1": "ball_bounce_1",
	"ball_bounce_2": "ball_bounce_2",
	"ball_bounce_3": "ball_bounce_3",
	"ball_bounce_4": "ball_bounce_4",
	"ball_shake": "ball_shake",
	"ball_click": "ball_click",
	"ball_breakout": "ball_open",
	"faint": "faint",
	"run": "flee",
	"exp": "exp_tick",
	"exp_tick": "exp_tick",
	"exp_max": "exp_max",
	"level_up": "level_up",
	"caught_fanfare": "caught_fanfare",
	"stat_up": "stat_up",
	"stat_down": "stat_down",
	"use_item": "use_item",
}

var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _no_rom: bool = false
var _volume: float = 0.8
var allow_movie_headless_audio: bool = false

var _bgm_player: AudioStreamPlayer = null
var _cry_player: AudioStreamPlayer = null
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _players_built: bool = false

var _current_bgm: String = ""
var _pending_bgm_after_fanfare: String = ""
var played_cues: Array[Dictionary] = []
var _actual_play_calls: int = 0


func _ready() -> void:
	_ensure_players()


func _ensure_players() -> void:
	if _players_built:
		return
	_players_built = true
	var cfg_v: Variant = null
	var cfg_node := get_node_or_null("/root/Config") if is_inside_tree() else null
	if cfg_node != null:
		cfg_v = cfg_node.get("battle_volume")
	elif FileAccess.file_exists("res://config/tuning.json"):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/tuning.json"))
		if parsed is Dictionary and (parsed as Dictionary).has("battleVolume"):
			cfg_v = (parsed as Dictionary)["battleVolume"]
	if cfg_v != null:
		_volume = clampf(float(cfg_v), 0.0, 1.0)
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGMPlayer"
	_bgm_player.finished.connect(_on_bgm_finished)
	add_child(_bgm_player)
	_cry_player = AudioStreamPlayer.new()
	_cry_player.name = "CryPlayer"
	add_child(_cry_player)
	_sfx_players.clear()
	for i in range(SFX_POOL_SIZE):
		var sp := AudioStreamPlayer.new()
		sp.name = "SFXPlayer%d" % i
		add_child(sp)
		_sfx_players.append(sp)
	_apply_volume()


func _apply_volume() -> void:
	if not _players_built:
		return
	var db := linear_to_db(_volume) if _volume > 0.0001 else -80.0
	_bgm_player.volume_db = db
	_cry_player.volume_db = db
	for sp in _sfx_players:
		sp.volume_db = db


func set_volume(vol: float) -> void:
	_volume = clampf(vol, 0.0, 1.0)
	_ensure_players()
	_apply_volume()


func get_volume() -> float:
	return _volume


func set_cache(cache_dir: String, no_rom: bool = false) -> void:
	_cache_dir = cache_dir if not cache_dir.strip_edges().is_empty() else AssetDBRef.DEFAULT_CACHE_DIR
	_no_rom = no_rom
	_ensure_players()


func is_silent_mode() -> bool:
	if _no_rom or _volume <= 0.0001:
		return true
	if DisplayServer.get_name() == "headless":
		return not (allow_movie_headless_audio and OS.has_feature("movie"))
	return false


func get_actual_play_calls() -> int:
	return _actual_play_calls


func get_played_cues() -> Array[Dictionary]:
	return played_cues.duplicate(true)


func clear_played_cues() -> void:
	played_cues.clear()


func get_current_bgm() -> String:
	return _current_bgm


func _play_on_node(player: AudioStreamPlayer, stream: AudioStream) -> void:
	if player == null or stream == null or is_silent_mode():
		return
	player.stream = stream
	_actual_play_calls += 1
	player.play()


func _record_cue(cue_name: String, kind: String, key: String, extra: Dictionary = {}) -> void:
	var rec := {"cue": cue_name, "kind": kind, "key": key}
	for k in extra.keys():
		rec[k] = extra[k]
	played_cues.append(rec)


func play_bgm(bgm_key: String, force_restart: bool = false) -> void:
	_ensure_players()
	var k := bgm_key.strip_edges()
	if k.is_empty():
		return
	if not force_restart and _current_bgm == k:
		return
	_pending_bgm_after_fanfare = ""
	_current_bgm = k
	_record_cue("bgm", "bgm", k)
	var st := AssetDBRef.battle_audio_stream("bgm/" + k, _cache_dir, _no_rom)
	if st != null:
		_play_on_node(_bgm_player, st)


func play_sfx(sfx_key: String, cue_name: String = "", payload: Dictionary = {}) -> void:
	_ensure_players()
	var k := sfx_key.strip_edges()
	if k.is_empty():
		return
	_record_cue(cue_name if not cue_name.is_empty() else k, "sfx", k, {"payload": payload.duplicate(true)})
	var st := AssetDBRef.battle_audio_stream("sfx/" + k, _cache_dir, _no_rom)
	if st == null:
		return
	var chosen: AudioStreamPlayer = null
	for sp in _sfx_players:
		if not sp.playing:
			chosen = sp
			break
	if chosen == null:
		chosen = _sfx_players[_sfx_cursor % _sfx_players.size()]
		_sfx_cursor += 1
	_play_on_node(chosen, st)


static func _extract_cry_dex(payload: Dictionary) -> int:
	var bdx := int(payload.get("base_species_dex", 0))
	if bdx > 0:
		return bdx
	var dx := int(payload.get("dex", 0))
	if dx > 0:
		return dx
	return int(payload.get("pokemon_id", 0))


func play_cry(dex_id: int, cue_name: String = "cry", payload: Dictionary = {}) -> void:
	_ensure_players()
	var base_dex := AssetDBRef.resolve_cry_base_dex(dex_id, _cache_dir)
	if base_dex < 1 or base_dex > AssetDBRef.MAX_SPECIES_DEX:
		return
	var st := AssetDBRef.pokemon_cry_stream(base_dex, _cache_dir, _no_rom)
	if st == null:
		return
	var fmt := "ogg" if (st is AudioStreamOggVorbis) else "wav"
	_record_cue(cue_name, "cry", "cry:%d" % base_dex, {"dex": base_dex, "format": fmt, "payload": payload.duplicate(true)})
	_play_on_node(_cry_player, st)


func play_victory(is_catch: bool = false) -> void:
	_ensure_players()
	if is_catch:
		var cf_key := str(CUE_TO_SFX.get("caught_fanfare", ""))
		if not cf_key.is_empty():
			_current_bgm = cf_key
			_pending_bgm_after_fanfare = "wild_victory"
			_record_cue("victory_music", "sfx", cf_key, {"caught": true})
			var cf_st := AssetDBRef.battle_audio_stream("sfx/" + cf_key, _cache_dir, _no_rom)
			if cf_st != null and not is_silent_mode():
				_play_on_node(_bgm_player, cf_st)
			elif is_silent_mode():
				play_bgm("wild_victory")
			else:
				play_bgm("wild_victory")
			return
	play_bgm("wild_victory")


func _on_bgm_finished() -> void:
	if not _pending_bgm_after_fanfare.is_empty():
		var next_bgm := _pending_bgm_after_fanfare
		_pending_bgm_after_fanfare = ""
		play_bgm(next_bgm, true)


func stop_bgm() -> void:
	_current_bgm = ""
	_pending_bgm_after_fanfare = ""
	if _bgm_player != null and is_instance_valid(_bgm_player):
		_bgm_player.stop()


func stop_all() -> void:
	stop_bgm()
	if _cry_player != null and is_instance_valid(_cry_player):
		_cry_player.stop()
	for sp in _sfx_players:
		if sp != null and is_instance_valid(sp):
			sp.stop()


static func resolve_cue_audio_key(cue_name: String, payload: Dictionary = {}) -> String:
	match cue_name:
		"transition_start":
			return "wild_battle"
		"victory_music":
			return str(CUE_TO_SFX.get("caught_fanfare", "")) if bool(payload.get("caught", false)) else "wild_victory"
		"cry":
			var dx := AssetDBRef.resolve_cry_base_dex(_extract_cry_dex(payload))
			return ("cry:%d" % dx) if (dx >= 1 and dx <= AssetDBRef.MAX_SPECIES_DEX) else ""
		"hit":
			var eff := str(payload.get("effectiveness", "normal")).strip_edges().to_lower()
			if eff == "super":
				return str(CUE_TO_SFX.get("hit_super_effective", ""))
			if eff == "not_effective":
				return str(CUE_TO_SFX.get("hit_not_effective", ""))
			return str(CUE_TO_SFX.get("hit_normal", ""))
		"run":
			return str(CUE_TO_SFX.get("run", "")) if bool(payload.get("escaped", true)) else ""
		_:
			return str(CUE_TO_SFX.get(cue_name, ""))


func handle_cue(cue_name: String, payload: Dictionary = {}) -> void:
	_ensure_players()
	match cue_name:
		"transition_start":
			play_bgm("wild_battle")
		"victory_music":
			play_victory(bool(payload.get("caught", false)))
		"cry":
			play_cry(_extract_cry_dex(payload), "cry", payload)
		"faint":
			var f_dex := _extract_cry_dex(payload)
			if f_dex > 0:
				play_cry(f_dex, "faint_cry", payload)
			var f_key := str(CUE_TO_SFX.get("faint", ""))
			if not f_key.is_empty():
				play_sfx(f_key, "faint", payload)
		"ball_breakout":
			var bo_key := str(CUE_TO_SFX.get("ball_breakout", ""))
			if not bo_key.is_empty():
				play_sfx(bo_key, "ball_breakout", payload)
			var bo_dex := _extract_cry_dex(payload)
			if bo_dex > 0:
				play_cry(bo_dex, "breakout_cry", payload)
		"run":
			if bool(payload.get("escaped", true)):
				var r_key := str(CUE_TO_SFX.get("run", ""))
				if not r_key.is_empty():
					play_sfx(r_key, "run", payload)
				stop_bgm()
		_:
			var resolved := resolve_cue_audio_key(cue_name, payload)
			if not resolved.is_empty():
				play_sfx(resolved, cue_name, payload)


func attach_transition(transition_node: Node) -> void:
	if transition_node == null or not transition_node.has_signal("anim_cue"):
		return
	var cb := Callable(self, "handle_cue")
	if not transition_node.is_connected("anim_cue", cb):
		transition_node.connect("anim_cue", cb)


func attach_battle_scene(scene_node: Node) -> void:
	if scene_node == null or not scene_node.has_signal("anim_cue"):
		return
	var cb := Callable(self, "handle_cue")
	if not scene_node.is_connected("anim_cue", cb):
		scene_node.connect("anim_cue", cb)
