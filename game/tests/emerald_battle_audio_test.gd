extends Node

## Item 130b (M191 Part B — Decision 101): Emerald 22 Battle SFX, BW #1-649 Cries,
## BattleAudio Event Coverage, battleVolume=0.8, Headless Silence, and Both-ROMs Verification.
## Strictly isolated to user://test/item130b_audio_test/ (never touches user://rom_cache/ or real saves).

const AssetDBRef := preload("res://rom/asset_db.gd")
const RomImporterRef := preload("res://rom/importer.gd")
const GbaRomRef := preload("res://rom/gba_rom.gd")
const NdsFsRef := preload("res://rom/nds_fs.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")
const GbaM4aRendererRef := preload("res://rom/gba_m4a_renderer.gd")
const BattleRandomRef := preload("res://battle/battle_random.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const GrowthRef := preload("res://creatures/growth.gd")

const CRIES_SCRIPT_PATH := "res://rom/nds_sdat_cries.gd"
const BATTLE_AUDIO_SCRIPT_PATH := "res://ui/battle_audio.gd"
const BATTLE_SCENE_PATH := "res://scenes/battle_scene.tscn"
const TRANSITION_SCENE_PATH := "res://scenes/battle_transition.tscn"
const ENGINE_PATH := "res://battle/battle_engine.gd"
const TUNING_PATH := "res://config/tuning.json"

const TEST_ROOT := "user://test/item130b_audio_test"
const EMPTY_CACHE_DIR := TEST_ROOT + "/empty_cache"
const SYNTH_CRY_DIR := TEST_ROOT + "/synth_cries"
const SYNTH_AUDIO_DIR := TEST_ROOT + "/synth_audio"
const REAL_ROMS_DIR := TEST_ROOT + "/real_roms"

const ALL_22_SFX := [
	"menu_select", "hit_not_effective", "hit_normal", "hit_super_effective",
	"ball_throw", "ball_open", "ball_absorb",
	"ball_bounce_1", "ball_bounce_2", "ball_bounce_3", "ball_bounce_4",
	"ball_shake", "ball_click", "faint", "flee",
	"exp_tick", "exp_max", "level_up", "caught_fanfare",
	"stat_up", "stat_down", "use_item",
]

var _sp_ovr: Dictionary = {}


func _adb_scr() -> GDScript:
	return AssetDBRef


func _m4a_scr() -> GDScript:
	return GbaM4aRendererRef


func _cleanup() -> void:
	AssetDBRef.clear_memory_cache()
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))


func _put_ascii(buf: PackedByteArray, off: int, s: String) -> void:
	var ab := s.to_ascii_buffer()
	for i in range(ab.size()):
		buf[off + i] = ab[i]


func _write_tiny_wav(abs_path: String, sample_rate: int = 22050, channels: int = 1, frames: int = 64) -> void:
	var dir_p := abs_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_p):
		DirAccess.make_dir_recursive_absolute(dir_p)
	var data_size := frames * channels * 2
	var wav := PackedByteArray()
	wav.resize(44 + data_size)
	_put_ascii(wav, 0, "RIFF"); wav.encode_u32(4, 36 + data_size)
	_put_ascii(wav, 8, "WAVE"); _put_ascii(wav, 12, "fmt ")
	wav.encode_u32(16, 16); wav.encode_u16(20, 1); wav.encode_u16(22, channels)
	wav.encode_u32(24, sample_rate); wav.encode_u32(28, sample_rate * channels * 2)
	wav.encode_u16(32, channels * 2); wav.encode_u16(34, 16)
	_put_ascii(wav, 36, "data"); wav.encode_u32(40, data_size)
	var off := 44
	for i in range(frames):
		var sv := int(round(sin(TAU * float(i) / 16.0) * 12000.0))
		for _c in range(channels):
			wav.encode_s16(off, sv); off += 2
	var fh := FileAccess.open(abs_path, FileAccess.WRITE)
	if fh != null:
		fh.store_buffer(wav); fh.close()


func _inspect_wav(wav_path: String) -> Dictionary:
	if not FileAccess.file_exists(wav_path):
		return {"ok": false, "error": "missing WAV"}
	var raw := FileAccess.get_file_as_bytes(wav_path)
	if raw.size() < 44:
		return {"ok": false, "error": "WAV < 44B"}
	if raw.slice(0, 4).get_string_from_ascii() != "RIFF" or raw.slice(8, 12).get_string_from_ascii() != "WAVE" \
		or raw.slice(12, 16).get_string_from_ascii() != "fmt " or raw.slice(36, 40).get_string_from_ascii() != "data":
		return {"ok": false, "error": "non-canonical RIFF/WAVE header"}
	var fmt := raw.decode_u16(20); var ch := raw.decode_u16(22)
	var sr := raw.decode_u32(24); var bits := raw.decode_u16(34); var dsz := raw.decode_u32(40)
	if fmt != 1 or bits != 16 or ch < 1 or ch > 2 or raw.size() != 44 + dsz:
		return {"ok": false, "error": "invalid PCM16 header"}
	var total_s := dsz / 2
	var peak := 0; var sum_sq := 0.0; var off := 44
	for _i in range(total_s):
		var sv := raw.decode_s16(off); off += 2
		var av := absi(sv)
		if av > peak: peak = av
		var fv := float(sv) / 32768.0
		sum_sq += fv * fv
	return {
		"ok": true, "channels": ch, "sample_rate": sr, "frames": total_s / ch,
		"peak_abs": peak, "rms": sqrt(sum_sq / float(maxi(1, total_s))),
		"duration_sec": float(total_s / ch) / float(maxi(1, sr)), "raw": raw,
	}


func _build_synthetic_swar(wave_type: int, sample_rate: int, payload: PackedByteArray) -> PackedByteArray:
	var words := (payload.size() + 3) / 4
	var padded := PackedByteArray(); padded.resize(words * 4); padded.fill(0)
	for i in range(payload.size()):
		padded[i] = payload[i]
	var swar := PackedByteArray(); swar.resize(76 + padded.size()); swar.fill(0)
	_put_ascii(swar, 0, "SWAR"); swar.encode_u32(8, swar.size())
	_put_ascii(swar, 16, "DATA"); swar.encode_u32(20, swar.size() - 16)
	swar.encode_u32(56, 1)  # nSamples = 1
	swar.encode_u32(60, 64) # wav0_off = 64
	swar[64] = wave_type & 0xFF
	swar[65] = 0 # bLoop = 0
	swar.encode_u16(66, sample_rate)
	swar.encode_u16(68, 1600)
	swar.encode_u16(70, 0) # nLoopOffsetWords
	swar.encode_u32(72, words) # nNonLoopLenWords
	for i in range(padded.size()):
		swar[76 + i] = padded[i]
	return swar


func _build_synthetic_sdat() -> PackedByteArray:
	# Cry #1: waveType=0 (PCM8), 10512 Hz, 64 samples (explicit +64, -64, -128 vectors + sine)
	var p1 := PackedByteArray(); p1.resize(64)
	p1[0] = 64        # +64 -> 16384
	p1[1] = 192       # -64 -> -16384
	p1[2] = 128       # -128 -> -32766 (zero-clip clamp)
	for i in range(3, 64):
		var sv := int(round(sin(TAU * float(i) / 16.0) * 80.0))
		p1[i] = sv & 0xFF
	var swar1 := _build_synthetic_swar(0, 10512, p1)

	# Cry #2: waveType=1 (PCM16 fallback), 22050 Hz, 32 samples
	var p2 := PackedByteArray(); p2.resize(64)
	for i in range(32):
		var sv := int(round(sin(TAU * float(i) / 8.0) * 14000.0))
		p2.encode_s16(i * 2, sv)
	var swar2 := _build_synthetic_swar(1, 22050, p2)

	# Layout: SDAT hdr (0x40) | INFO (0x40..0xC0) | FAT (0xC0..0x100) | SWAR1 (0x100) | SWAR2
	var info_off := 0x40
	var fat_off := 0xC0
	var swar1_off := 0x100
	var swar2_off := swar1_off + swar1.size()
	var total_sz := swar2_off + swar2.size()
	var sdat := PackedByteArray(); sdat.resize(total_sz); sdat.fill(0)

	_put_ascii(sdat, 0, "SDAT")
	sdat.encode_u32(8, total_sz)
	sdat.encode_u32(0x18, info_off)
	sdat.encode_u32(0x20, fat_off)

	# INFO block at info_off: +0x14 wavearc_list_off = 0x28 (relative to INFO)
	_put_ascii(sdat, info_off, "INFO")
	sdat.encode_u32(info_off + 4, fat_off - info_off)
	var wa_list_rel := 0x28
	sdat.encode_u32(info_off + 0x14, wa_list_rel)
	# wavearc list: count=3 (0=unused, 1=cry#1, 2=cry#2)
	sdat.encode_u32(info_off + wa_list_rel, 3)
	sdat.encode_u32(info_off + wa_list_rel + 4, 0)    # idx 0 null
	sdat.encode_u32(info_off + wa_list_rel + 8, 0x40) # idx 1 -> INFO+0x40
	sdat.encode_u32(info_off + wa_list_rel + 12, 0x44)# idx 2 -> INFO+0x44
	sdat.encode_u32(info_off + 0x40, 0) # sdat_file_id = 0
	sdat.encode_u32(info_off + 0x44, 1) # sdat_file_id = 1

	# FAT block at fat_off: 12B hdr + 2 * 16B entries
	_put_ascii(sdat, fat_off, "FAT ")
	sdat.encode_u32(fat_off + 4, 12 + 32)
	sdat.encode_u32(fat_off + 8, 2)
	sdat.encode_u32(fat_off + 12, swar1_off); sdat.encode_u32(fat_off + 16, swar1.size())
	sdat.encode_u32(fat_off + 28, swar2_off); sdat.encode_u32(fat_off + 32, swar2.size())

	for i in range(swar1.size()): sdat[swar1_off + i] = swar1[i]
	for i in range(swar2.size()): sdat[swar2_off + i] = swar2[i]
	return sdat


func _populate_synth_audio_cache(cache_dir: String) -> void:
	var abs_dir := ProjectSettings.globalize_path(cache_dir)
	DataPackImporterRef._remove_dir_recursive(abs_dir)
	var bgm_entries := {}
	for bk in ["wild_battle", "wild_victory"]:
		_write_tiny_wav(abs_dir.path_join("audio/bgm/%s.wav" % bk), 22050, 2, 128)
		bgm_entries[bk] = {"rel_path": "bgm/%s.wav" % bk, "loop_enabled": true, "loop_begin_sample": 16, "loop_end_sample": 128}
	var sfx_entries := {}
	for sk in ALL_22_SFX:
		_write_tiny_wav(abs_dir.path_join("audio/sfx/%s.wav" % sk), 22050, 2, 64)
		sfx_entries[sk] = {"rel_path": "sfx/%s.wav" % sk, "loop_enabled": false}
	for dex in [1, 25, 92, 607]:
		_write_tiny_wav(abs_dir.path_join("audio/cries/%d.wav" % dex), 10512, 1, 64)
	var man := {"format": "emerald_m4a_v1", "sample_rate": 22050, "bgm_count": 2, "sfx_count": 22, "cries_count": 4, "bgm": bgm_entries, "sfx": sfx_entries, "cries": {}}
	var fh := FileAccess.open(abs_dir.path_join("audio/audio_manifest.json"), FileAccess.WRITE)
	fh.store_string(JSON.stringify(man, "\t") + "\n"); fh.close()


func _case_config_volume_and_importer_contract() -> String:
	if not FileAccess.file_exists(TUNING_PATH):
		return "missing %s" % TUNING_PATH
	var tuning: Variant = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	if not (tuning is Dictionary) or not (tuning as Dictionary).has("battleVolume"):
		return "tuning.json missing battleVolume"
	if absf(float((tuning as Dictionary)["battleVolume"]) - 0.8) > 0.0001:
		return "tuning.json battleVolume expected 0.8, got %s" % str((tuning as Dictionary)["battleVolume"])
	var cfg_bv: Variant = Config.get("battle_volume")
	if cfg_bv == null or absf(float(cfg_bv) - 0.8) > 0.0001:
		return "Config.battle_volume expected 0.8, got %s" % str(cfg_bv)
	if int(RomImporterRef.IMPORTER_VERSION) < 12:
		return "RomImporter.IMPORTER_VERSION expected >= 12, got %d" % int(RomImporterRef.IMPORTER_VERSION)
	if not ResourceLoader.exists(CRIES_SCRIPT_PATH):
		return "missing %s" % CRIES_SCRIPT_PATH
	if not ResourceLoader.exists(BATTLE_AUDIO_SCRIPT_PATH):
		return "missing %s" % BATTLE_AUDIO_SCRIPT_PATH
	var has_cry_fn := _adb_scr().get_script_method_list().any(func(m: Dictionary) -> bool: return str(m.get("name", "")) == "pokemon_cry_stream")
	if not has_cry_fn:
		return "AssetDB missing pokemon_cry_stream()"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EMPTY_CACHE_DIR))
	AssetDBRef.clear_memory_cache()
	if _adb_scr().call("pokemon_cry_stream", 25, EMPTY_CACHE_DIR, false) != null:
		return "AssetDB.pokemon_cry_stream must return null on empty cache"
	if _adb_scr().call("pokemon_cry_stream", 650, EMPTY_CACHE_DIR, false) != null or _adb_scr().call("pokemon_cry_stream", 905, EMPTY_CACHE_DIR, false) != null:
		return "AssetDB.pokemon_cry_stream must return null for #650-905"
	return ""


func _case_synthetic_sdat_cries_decode() -> String:
	if not ResourceLoader.exists(CRIES_SCRIPT_PATH):
		return "missing %s" % CRIES_SCRIPT_PATH
	var cries_scr: GDScript = load(CRIES_SCRIPT_PATH) as GDScript
	if cries_scr == null:
		return "failed to load %s" % CRIES_SCRIPT_PATH
	var synth_abs := ProjectSettings.globalize_path(SYNTH_CRY_DIR)
	DataPackImporterRef._remove_dir_recursive(synth_abs)
	DirAccess.make_dir_recursive_absolute(synth_abs)

	var sdat := _build_synthetic_sdat()
	var res: Dictionary = cries_scr.call("extract_cries_from_bytes", sdat, [1, 2], synth_abs) as Dictionary
	if not bool(res.get("ok", false)) or int(res.get("cries_decoded", 0)) != 2:
		return "extract_cries_from_bytes failed: %s" % str(res)

	var wi1 := _inspect_wav(synth_abs.path_join("audio/cries/1.wav"))
	if not bool(wi1.get("ok", false)) or int(wi1["channels"]) != 1 or int(wi1["sample_rate"]) != 10512 or int(wi1["frames"]) != 64:
		return "synthetic cry #1 WAV header mismatch: %s" % str(wi1)
	if int(wi1["peak_abs"]) >= 32767 or float(wi1["rms"]) < 0.05:
		return "synthetic cry #1 quality/clip fail: peak=%d rms=%f" % [int(wi1["peak_abs"]), float(wi1["rms"])]
	var raw1: PackedByteArray = wi1["raw"]
	var s0 := raw1.decode_s16(44); var s1 := raw1.decode_s16(46); var s2 := raw1.decode_s16(48)
	if s0 != 16384 or s1 != -16384 or s2 < -32767 or s2 > -32700:
		return "synthetic cry #1 PCM8->PCM16 sample vectors mismatch: s0=%d s1=%d s2=%d" % [s0, s1, s2]

	var wi2 := _inspect_wav(synth_abs.path_join("audio/cries/2.wav"))
	if not bool(wi2.get("ok", false)) or int(wi2["channels"]) != 1 or int(wi2["sample_rate"]) != 22050 or int(wi2["frames"]) != 32 or int(wi2["peak_abs"]) >= 32767 or float(wi2["rms"]) < 0.05:
		return "synthetic cry #2 PCM16 fallback failed: %s" % str(wi2)

	AssetDBRef.clear_memory_cache()
	var st1: AudioStreamWAV = _adb_scr().call("pokemon_cry_stream", 1, SYNTH_CRY_DIR, false) as AudioStreamWAV
	if st1 == null or st1.format != AudioStreamWAV.FORMAT_16_BITS or st1.mix_rate != 10512 or st1.stereo or st1.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		return "AssetDB.pokemon_cry_stream(1) returned invalid stream"
	if _adb_scr().call("pokemon_cry_stream", 1, SYNTH_CRY_DIR, true) != null:
		return "AssetDB.pokemon_cry_stream must return null when no_rom == true"
	if _adb_scr().call("pokemon_cry_stream", 650, SYNTH_CRY_DIR, false) != null or _adb_scr().call("pokemon_cry_stream", 905, SYNTH_CRY_DIR, false) != null:
		return "#650-905 must remain silently null"
	return ""


func _case_event_coverage_volume_and_headless_silence() -> String:
	if not ResourceLoader.exists(BATTLE_AUDIO_SCRIPT_PATH):
		return "missing %s" % BATTLE_AUDIO_SCRIPT_PATH
	_populate_synth_audio_cache(SYNTH_AUDIO_DIR)
	AssetDBRef.clear_memory_cache()

	var ba_scr: GDScript = load(BATTLE_AUDIO_SCRIPT_PATH) as GDScript
	var ba: Node = ba_scr.new() as Node
	add_child(ba)
	ba.call("set_cache", SYNTH_AUDIO_DIR, false)

	# 1. Master volume 0.8 from Config.battle_volume -> linear_to_db(0.8) on all players
	if absf(float(ba.call("get_volume")) - 0.8) > 0.001:
		ba.free(); return "BattleAudio initial volume expected 0.8, got %s" % str(ba.call("get_volume"))
	var exp_db := linear_to_db(0.8)
	var bgm_p := ba.get_node_or_null("BGMPlayer") as AudioStreamPlayer
	var cry_p := ba.get_node_or_null("CryPlayer") as AudioStreamPlayer
	if bgm_p == null or cry_p == null or absf(bgm_p.volume_db - exp_db) > 0.05 or absf(cry_p.volume_db - exp_db) > 0.05:
		ba.free(); return "BGMPlayer/CryPlayer missing or volume_db != linear_to_db(0.8)"
	var sfx_count := 0
	for ch in ba.get_children():
		if ch is AudioStreamPlayer and ch.name.begins_with("SFXPlayer"):
			sfx_count += 1
			if absf((ch as AudioStreamPlayer).volume_db - exp_db) > 0.05:
				ba.free(); return "%s volume_db mismatch" % ch.name
	if sfx_count < 4:
		ba.free(); return "expected 4 SFXPlayer pool nodes, got %d" % sfx_count

	# 2. Full event-to-sound coverage across ALL battle events + all 22 SFX + 2 BGM + cries #1-649 & #650-905 silent no-op
	var seq := [
		["transition_start", {"pattern": "slice"}],
		["cry", {"side": 1, "dex": 92}],
		["ball_throw", {"side": 0}],
		["ball_open", {"side": 0}],
		["cry", {"side": 0, "dex": 607}],
		["menu_move", {"index": 1}],
		["menu_select", {"menu": "FIGHT"}],
		["menu_cancel", {}],
		["hit", {"side": 1, "effectiveness": "not_effective"}],
		["hit", {"side": 1, "effectiveness": "normal"}],
		["hit", {"side": 1, "effectiveness": "super"}],
		["hit_not_effective", {}],
		["hit_normal", {}],
		["hit_super_effective", {}],
		["use_item", {"item_id": 17}],
		["stat_up", {"side": 0, "stat": "spa"}],
		["stat_down", {"side": 1, "stat": "atk"}],
		["ball_throw", {"item_id": 4, "catch": true}],
		["ball_open", {"item_id": 4}],
		["ball_absorb", {"item_id": 4}],
		["ball_bounce_1", {}], ["ball_bounce_2", {}], ["ball_bounce_3", {}], ["ball_bounce_4", {}],
		["ball_shake", {"shake": 1}],
		["ball_breakout", {"item_id": 4, "dex": 92}],
		["ball_click", {"item_id": 4}],
		["exp", {}],
		["exp_max", {}],
		["level_up", {"level": 25}],
		["faint", {"side": 1, "dex": 92}],
		["run", {"side": 0, "escaped": true}],
		["victory_music", {"caught": true}],
		["victory_music", {"caught": false}],
		["cry", {"side": 1, "dex": 650}],
		["cry", {"side": 1, "dex": 708}],
		["cry", {"side": 1, "dex": 905}],
	]
	for item in seq:
		ba.call("handle_cue", str(item[0]), item[1] as Dictionary)
	ba.call("stop_all")

	var cues: Array = ba.call("get_played_cues") as Array
	var keys_seen := {}
	var cried_dex := []
	for cv in cues:
		var cd: Dictionary = cv as Dictionary
		keys_seen[str(cd.get("key", ""))] = true
		if str(cd.get("kind", "")) == "cry":
			cried_dex.append(int(cd.get("dex", 0)))

	for req_bgm in ["wild_battle", "wild_victory"]:
		if not keys_seen.has(req_bgm):
			ba.free(); return "missing required BGM cue '%s' in played_cues" % req_bgm
	for req_sfx in ALL_22_SFX:
		if not keys_seen.has(req_sfx):
			ba.free(); return "missing required SFX '%s' in played_cues (coverage gap!)" % req_sfx
	if not cried_dex.has(92) or not cried_dex.has(607):
		ba.free(); return "expected cries for #92 and #607, got %s" % str(cried_dex)
	for silent_dex in [650, 708, 905]:
		if cried_dex.has(silent_dex):
			ba.free(); return "#%d should be silent no-op, but fired cry!" % silent_dex

	# 3. Headless silence rule (§3.6:399): zero AudioStreamPlayer.play() calls in headless mode!
	var play_calls := int(ba.call("get_actual_play_calls"))
	var any_playing := bgm_p.playing or cry_p.playing
	for ch in ba.get_children():
		if ch is AudioStreamPlayer and (ch as AudioStreamPlayer).playing:
			any_playing = true
	ba.free()
	if DisplayServer.get_name() == "headless" and (play_calls != 0 or any_playing):
		return "headless silence violated! actual_play_calls=%d any_playing=%s" % [play_calls, str(any_playing)]
	return ""


func _synth_sp(dex: int) -> Dictionary:
	var c: Dictionary = _sp_ovr.get(dex, {})
	return {
		"dex": dex, "types": c.get("types", ["normal"]), "abilities": [35],
		"base_stats": {"hp": int(c.get("hp", 90)), "atk": 70, "def": 70, "spa": int(c.get("spa", 120)), "spd": 70, "spe": int(c.get("spe", 90))},
		"catch_rate": 190, "weight_hg": 500, "base_exp": 120,
		"growth_rate_id": GrowthRef.GROWTH_MEDIUM_SLOW, "gender_rate": 4, "base_happiness": 70, "ev_yield": {"spa": 1},
	}


func _synth_mv(mid: int) -> Dictionary:
	match mid:
		52: return {"id": 52, "effect_type": "Move", "type": "fire", "damage_class": "special", "power": 90, "accuracy": 100, "pp": 25, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		71: return {"id": 71, "effect_type": "Move", "type": "grass", "damage_class": "special", "power": 20, "accuracy": 100, "pp": 25, "priority": 0, "target": "normal", "flags": ["protect"], "meta": {"crit_rate": 0}}
		33: return {"id": 33, "effect_type": "Move", "type": "normal", "damage_class": "physical", "power": 20, "accuracy": 100, "pp": 35, "priority": 0, "target": "normal", "flags": ["contact", "protect"], "meta": {"crit_rate": 0}}
		_: return {"id": mid, "effect_type": "Move", "type": "normal", "damage_class": "status", "power": 0, "accuracy": 0, "pp": 40, "priority": 0, "target": "self", "flags": [], "meta": {"crit_rate": 0}}


func _make_mon(uid: String, dex: int, lv: int, move_ids: Array[int], cur_hp: int = -1) -> RefCounted:
	var m := PokemonRef.new(); m.uid = uid; m.dex = dex; m.level = lv
	m.ivs = [31, 31, 31, 31, 31, 31] as Array[int]; m.evs = [0, 0, 0, 0, 0, 0] as Array[int]
	m.original_nature = 0; m.mint_nature = -1; m.ability_id = 35; m.ability_slot = 0
	m.gender = 1; m.stamina = 100; m.friendship = 70; m.held_item_id = 0; m.status = 0
	m.exp = GrowthRef.exp_for_level(GrowthRef.GROWTH_MEDIUM_SLOW, lv)
	var mvs: Array[Dictionary] = []
	for mid in move_ids: mvs.append({"move_id": mid, "pp": 25, "pp_max": 25})
	m.moves = mvs; m.recalc_stats(_synth_sp(dex))
	m.current_hp = cur_hp if cur_hp > 0 else int(m.stats["hp"])
	return m


func _push_key(kc: Key) -> void:
	for pf in [true, false]:
		var ev := InputEventKey.new(); ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = pf; ev.echo = false
		Input.parse_input_event(ev); Input.flush_buffered_events()


func _case_live_battle_scene_wiring_and_transition_handoff() -> String:
	if not ResourceLoader.exists(BATTLE_AUDIO_SCRIPT_PATH):
		return "missing %s" % BATTLE_AUDIO_SCRIPT_PATH
	_populate_synth_audio_cache(SYNTH_AUDIO_DIR)
	AssetDBRef.clear_memory_cache()

	var ba: Node = (load(BATTLE_AUDIO_SCRIPT_PATH) as GDScript).new() as Node
	add_child(ba)
	ba.call("set_cache", SYNTH_AUDIO_DIR, false)

	var tr := (load(TRANSITION_SCENE_PATH) as PackedScene).instantiate() as Control
	add_child(tr)
	ba.call("attach_transition", tr)
	tr.call("start_transition", null, "slice")
	tr.free()

	_sp_ovr = {607: {"hp": 120, "spa": 120, "spe": 95, "types": ["fire"]}, 1: {"hp": 55, "spa": 40, "spe": 20, "types": ["grass"]}}
	var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0})
	var eng: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol, EMPTY_CACHE_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	eng.call("start_wild_battle", [_make_mon("p607", 607, 25, [71, 33, 52])], _make_mon("w1", 1, 14, [150]), {"field_effects_enabled": 0}, {"seed": 13021, "read_only_preview": true})

	var scene := (load(BATTLE_SCENE_PATH) as PackedScene).instantiate() as Control
	add_child(scene)
	scene.call("set_battle_cache_dir", SYNTH_AUDIO_DIR, false)
	scene.call("set_battle_audio", ba)
	scene.call("set_animations_enabled", true)
	scene.call("start_with_engine", eng, null, true, false)

	var anim: RefCounted = scene.call("get_animator") as RefCounted
	var drain := func():
		for _i in range(600):
			if not bool(scene.call("is_animating")): break
			scene.call("step_anim_frame")
			if bool(anim.call("is_waiting_for_confirm")): _push_key(KEY_ENTER)
	drain.call()
	# Exercise menu_move cue via keyboard before Turn 1
	_push_key(KEY_RIGHT)
	# Turn 1: move 1 (grass vs grass -> not very effective!)
	scene.call("_submit_choice", "move 1"); drain.call()
	# Turn 2: move 2 (normal vs grass -> normal!)
	scene.call("_submit_choice", "move 2"); drain.call()
	# Turn 3: move 3 (fire vs grass -> super effective KO -> faint -> wild_victory!)
	scene.call("_submit_choice", "move 3"); drain.call()

	var cues: Array = ba.call("get_played_cues") as Array
	var keys: Array[String] = []
	var bgm_starts := 0
	for cv in cues:
		var cd: Dictionary = cv as Dictionary
		var k := str(cd.get("key", ""))
		keys.append(k)
		if str(cd.get("kind", "")) == "bgm" and k == "wild_battle":
			bgm_starts += 1
	var play_calls := int(ba.call("get_actual_play_calls"))
	scene.free(); ba.free()

	if bgm_starts != 1:
		return "wild_battle BGM should start once at transition and NOT restart in BattleScene, got %d" % bgm_starts
	for req in ["wild_battle", "cry:1", "cry:607", "hit_not_effective", "hit_normal", "hit_super_effective", "faint", "wild_victory"]:
		if not keys.has(req):
			return "live BattleScene wiring missing '%s' in %s" % [req, str(keys)]
	if DisplayServer.get_name() == "headless" and play_calls != 0:
		return "live BattleScene headless silence violated: play_calls=%d" % play_calls
	return ""


func _case_real_roms_22_sfx_and_649_cries() -> String:
	var gba_env := OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	var bw_env := OS.get_environment("TENTH_SPRING_ROM_BW").strip_edges()
	if gba_env.is_empty() and bw_env.is_empty():
		print("SKIPPED real ROM 22 SFX & 649 cries check — TENTH_SPRING_ROM_GBA/BW not set")
		return ""
	var out_abs := ProjectSettings.globalize_path(REAL_ROMS_DIR)
	DataPackImporterRef._remove_dir_recursive(out_abs)
	DirAccess.make_dir_recursive_absolute(out_abs)

	var sfx_ms := 0; var sfx_ok := 0
	if not gba_env.is_empty() and FileAccess.file_exists(gba_env):
		var opened := GbaRomRef.open_rom(gba_env, false, true)
		if not bool(opened.get("ok", false)): return "GbaRom.open_rom failed"
		var t0 := Time.get_ticks_msec()
		var ext: Dictionary = _m4a_scr().call("extract_all_gba_audio", opened["rom"], out_abs) as Dictionary
		sfx_ms = Time.get_ticks_msec() - t0
		opened["rom"].close()
		if not bool(ext.get("ok", false)) or int(ext.get("sfx_count", 0)) != 22:
			return "extract_all_gba_audio failed: %s" % str(ext)
		var sfx_map: Dictionary = ext.get("sfx", {}) as Dictionary
		for sk in ALL_22_SFX:
			var m: Dictionary = sfx_map.get(sk, {}) as Dictionary
			var wi := _inspect_wav(out_abs.path_join("audio/sfx/%s.wav" % sk))
			if not bool(wi.get("ok", false)) or int(wi["peak_abs"]) >= 32767 or bool(m.get("clipped", true)) or float(wi["rms"]) < 0.01 or float(wi["duration_sec"]) < 0.02:
				return "BPEE SFX '%s' quality/clip failed: meta=%s wav=%s" % [sk, str(m), str(wi)]
			sfx_ok += 1

	var cry_ms := 0; var cry_ok := 0
	if not bw_env.is_empty() and FileAccess.file_exists(bw_env):
		var cries_scr: GDScript = load(CRIES_SCRIPT_PATH) as GDScript
		var hdr := NdsFsRef.read_header(bw_env, false, false)
		if not bool(hdr.get("ok", false)): return "NdsFs.read_header failed"
		var fh := FileAccess.open(str(hdr["path"]), FileAccess.READ)
		if fh == null: return "cannot open BW ROM"
		var fat := NdsFsRef.read_fat(fh, int(hdr["fat_offset"]), int(hdr["fat_size"]))
		var t1 := Time.get_ticks_msec()
		var cres: Dictionary = cries_scr.call("extract_all_cries_from_rom", fh, hdr, fat, out_abs) as Dictionary
		cry_ms = Time.get_ticks_msec() - t1
		fh.close()
		if not bool(cres.get("ok", false)) or int(cres.get("cries_decoded", 0)) != 649 or int(cres.get("clipped_count", 1)) != 0:
			return "extract_all_cries_from_rom failed: %s" % str(cres)
		AssetDBRef.clear_memory_cache()
		for dex in range(1, 650):
			var wp := out_abs.path_join("audio/cries/%d.wav" % dex)
			if not FileAccess.file_exists(wp): return "missing cry #%d" % dex
			cry_ok += 1
		for spot in [1, 25, 94, 487, 609, 649]:
			var wi := _inspect_wav(out_abs.path_join("audio/cries/%d.wav" % spot))
			if not bool(wi.get("ok", false)) or int(wi["channels"]) != 1 or int(wi["peak_abs"]) >= 32767 or float(wi["rms"]) < 0.01:
				return "BW cry #%d invalid: %s" % [spot, str(wi)]
			var st: AudioStreamWAV = _adb_scr().call("pokemon_cry_stream", spot, REAL_ROMS_DIR, false) as AudioStreamWAV
			if st == null or st.format != AudioStreamWAV.FORMAT_16_BITS or st.stereo or st.mix_rate != int(wi["sample_rate"]):
				return "AssetDB.pokemon_cry_stream(%d) mismatch" % spot
		if _adb_scr().call("pokemon_cry_stream", 650, REAL_ROMS_DIR, false) != null:
			return "#650 must stay null"

	print("EMERALD_SFX_AND_BW_CRIES_OK sfx=%d(%dms) cries=%d(%dms) clipped=0" % [sfx_ok, sfx_ms, cry_ok, cry_ms])
	return ""


func run_test() -> bool:
	var ok := true
	for row in [
		["config_volume_and_importer_contract", Callable(self, "_case_config_volume_and_importer_contract")],
		["synthetic_sdat_cries_decode", Callable(self, "_case_synthetic_sdat_cries_decode")],
		["event_coverage_volume_and_headless_silence", Callable(self, "_case_event_coverage_volume_and_headless_silence")],
		["live_battle_scene_wiring_and_transition_handoff", Callable(self, "_case_live_battle_scene_wiring_and_transition_handoff")],
		["real_roms_22_sfx_and_649_cries", Callable(self, "_case_real_roms_22_sfx_and_649_cries")],
	]:
		var err := str((row[1] as Callable).call())
		if err != "":
			push_error("emerald_battle_audio_test [%s]: %s" % [str(row[0]), err])
			ok = false
	_cleanup()
	return ok
