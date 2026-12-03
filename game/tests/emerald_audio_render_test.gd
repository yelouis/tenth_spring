extends Node

## Item 130a (M191 Part A — Decision 101): Pure-GDScript Emerald M4A/Sappy Offline WAV Renderer,
## Import Integration, and Wild-Battle Music (474) & Wild-Victory Fanfare (353).
## Strictly isolated to user://test/item130a_audio_test/ (never touches user://rom_cache/ or real saves).

const AssetDBRef := preload("res://rom/asset_db.gd")
const RomImporterRef := preload("res://rom/importer.gd")
const GbaRomRef := preload("res://rom/gba_rom.gd")
const DataPackImporterRef := preload("res://rom/data_pack.gd")

const AUDIO_MAP_PATH := "res://config/emerald_audio_map.json"
const RENDERER_SCRIPT_PATH := "res://rom/gba_m4a_renderer.gd"
const TEST_ROOT := "user://test/item130a_audio_test"
const EMPTY_CACHE_DIR := TEST_ROOT + "/empty_cache"
const SYNTH_CACHE_DIR := TEST_ROOT + "/synth_cache"
const REAL_BPEE_DIR := TEST_ROOT + "/real_bpee"

const EXPECTED_SFX_IDS := {
	"menu_select": 5, "hit_not_effective": 12, "hit_normal": 13, "hit_super_effective": 14,
	"ball_throw": 61, "ball_open": 15, "ball_absorb": 60,
	"ball_bounce_1": 56, "ball_bounce_2": 57, "ball_bounce_3": 58, "ball_bounce_4": 59,
	"ball_shake": 23, "ball_click": 254, "faint": 16, "flee": 17,
	"exp_tick": 33, "exp_max": 91, "level_up": 367, "caught_fanfare": 531,
	"stat_up": 239, "stat_down": 245, "use_item": 1,
}


func _adb_scr() -> GDScript:
	return AssetDBRef


func _cleanup() -> void:
	AssetDBRef.clear_memory_cache()
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))


func _put_u16(buf: PackedByteArray, off: int, val: int) -> void:
	buf[off] = val & 0xFF
	buf[off + 1] = (val >> 8) & 0xFF


func _put_u32(buf: PackedByteArray, off: int, val: int) -> void:
	buf[off] = val & 0xFF
	buf[off + 1] = (val >> 8) & 0xFF
	buf[off + 2] = (val >> 16) & 0xFF
	buf[off + 3] = (val >> 24) & 0xFF


func _put_bytes(buf: PackedByteArray, off: int, src: PackedByteArray) -> int:
	for i in range(src.size()):
		buf[off + i] = src[i]
	return off + src.size()


func _put_tone(buf: PackedByteArray, off: int, t: int, key: int, length: int, ps: int, wav: int, a: int, d: int, s: int, r: int) -> void:
	buf[off] = t & 0xFF; buf[off + 1] = key & 0xFF; buf[off + 2] = length & 0xFF; buf[off + 3] = ps & 0xFF
	_put_u32(buf, off + 4, wav)
	buf[off + 8] = a & 0xFF; buf[off + 9] = d & 0xFF; buf[off + 10] = s & 0xFF; buf[off + 11] = r & 0xFF


func _build_synthetic_m4a_rom() -> PackedByteArray:
	var rom := PackedByteArray()
	rom.resize(0x1000)
	rom.fill(0)
	const BASE := 0x08000000

	# gSongTable at 0x0040: song 0 = looping multi-track w/ tempo change; song 1 = one-shot all-voice test
	_put_u32(rom, 0x0040, BASE + 0x0100); _put_u16(rom, 0x0044, 0); _put_u16(rom, 0x0046, 0)
	_put_u32(rom, 0x0048, BASE + 0x0140); _put_u16(rom, 0x004C, 1); _put_u16(rom, 0x004E, 1)

	# WaveData at 0x0400: 64-sample looped signed 8-bit sine wave at 13379.0 Hz (freq = 13700096)
	_put_u16(rom, 0x0400, 0); _put_u16(rom, 0x0402, 0x4000)
	_put_u32(rom, 0x0404, 13700096); _put_u32(rom, 0x0408, 0); _put_u32(rom, 0x040C, 64)
	for k in range(64):
		var sv := int(round(sin(TAU * float(k) / 64.0) * 100.0))
		rom[0x0410 + k] = (sv & 0xFF)

	# CGB Channel 3 programmable wave (16 bytes = 32 4-bit triangle samples) at 0x0460
	for k in range(16):
		var hi := k if k < 8 else (15 - k)
		var lo := mini(15, hi * 2)
		rom[0x0460 + k] = ((lo & 0x0F) << 4) | (lo & 0x0F)

	# KeySplit sub-voicegroup at 0x0500 (2 entries) & 128B key table at 0x0540
	_put_tone(rom, 0x0500, 0x00, 60, 0, 0, BASE + 0x0400, 255, 0, 255, 160)
	_put_tone(rom, 0x050C, 0x02, 60, 0, 0, 2, 0, 1, 12, 2)
	for k in range(128):
		rom[0x0540 + k] = 0 if k < 64 else 1

	# DrumKit sub-voicegroup at 0x0600 (entry at key 36 = fixed-freq DS with pan override 192)
	_put_tone(rom, 0x0600 + 36 * 12, 0x08, 60, 0, 192, BASE + 0x0400, 255, 220, 0, 180)

	# Main VoiceGroup at 0x0200
	_put_tone(rom, 0x0200 + 0 * 12, 0x00, 60, 0, 0, BASE + 0x0400, 255, 0, 255, 180) # DirectSound pitched
	_put_tone(rom, 0x0200 + 1 * 12, 0x02, 60, 0, 0, 2, 0, 1, 10, 2)                 # CGB Square 2 (50%)
	_put_tone(rom, 0x0200 + 2 * 12, 0x04, 60, 0, 0, 0, 0, 2, 6, 1)                  # CGB Noise 15-bit
	_put_tone(rom, 0x0200 + 3 * 12, 0x08, 60, 0, 0, BASE + 0x0400, 255, 0, 240, 180) # DirectSound FIX
	_put_tone(rom, 0x0200 + 4 * 12, 0x03, 60, 0, 0, BASE + 0x0460, 0, 1, 12, 2)     # CGB Prog Wave
	_put_tone(rom, 0x0200 + 5 * 12, 0x40, 0, 0, 0, BASE + 0x0500, 0, 0, 0, 0)       # KeySplit
	_put_u32(rom, 0x0200 + 5 * 12 + 8, BASE + 0x0540)
	_put_tone(rom, 0x0200 + 6 * 12, 0x80, 0, 0, 0, BASE + 0x0600, 0, 0, 0, 0)       # DrumKit

	# Song 0 header at 0x0100: 3 tracks (DirectSound, CGB Square, CGB Noise)
	# Intro: ticks 0..24 @ TEMPO 60 (120 BPM => 48.0 tps => 11025 samples)
	# Loop:  ticks 24..72 (48 ticks) @ TEMPO 75 (150 BPM => 60.0 tps => 17640 samples)
	# Total: 28665 samples (1.300 s), loop_begin = 11025, loop_end = 28665
	rom[0x0100] = 3; rom[0x0101] = 0; rom[0x0102] = 0; rom[0x0103] = 0
	_put_u32(rom, 0x0104, BASE + 0x0200)
	_put_u32(rom, 0x0108, BASE + 0x0B00)
	_put_u32(rom, 0x010C, BASE + 0x0B80)
	_put_u32(rom, 0x0110, BASE + 0x0C00)

	# Track 0 @ 0x0B00 (includes inline PEND no-op + PATT call + tempo change + GOTO loop)
	var p := 0x0B00
	p = _put_bytes(rom, p, PackedByteArray([0xBB, 60, 0xBD, 0, 0xBE, 100, 0xBF, 48, 0xE7, 60, 100, 0x98]))
	var t0_loop := p # tick 24
	p = _put_bytes(rom, p, PackedByteArray([0xBB, 75]))
	var t0_pat := p
	p = _put_bytes(rom, p, PackedByteArray([0xE7, 64, 100, 0x98, 0xB4])) # inline pattern (24 ticks) + PEND no-op
	p = _put_bytes(rom, p, PackedByteArray([0xB3]))
	_put_u32(rom, p, BASE + t0_pat); p += 4 # PATT call (+24 ticks -> tick 72)
	rom[p] = 0xB2; p += 1; _put_u32(rom, p, BASE + t0_loop)

	# Track 1 @ 0x0B80 (CGB Square 2, pan right, pitch bend + GOTO loop at tick 24->72)
	p = 0x0B80
	p = _put_bytes(rom, p, PackedByteArray([0xBD, 1, 0xBE, 90, 0xBF, 84, 0xC1, 2, 0xC0, 64, 0xE7, 67, 96, 0x98]))
	var t1_loop := p
	p = _put_bytes(rom, p, PackedByteArray([0xE7, 72, 96, 0x98, 0xC0, 72, 0xE7, 71, 96, 0x98, 0xB2]))
	_put_u32(rom, p, BASE + t1_loop)

	# Track 2 @ 0x0C00 (CGB Noise, pan center, GOTO loop at tick 24->72)
	p = 0x0C00
	p = _put_bytes(rom, p, PackedByteArray([0xBD, 2, 0xBE, 75, 0xBF, 64, 0xDB, 52, 90, 0x98]))
	var t2_loop := p
	p = _put_bytes(rom, p, PackedByteArray([0xDB, 56, 90, 0x98, 0xDB, 60, 90, 0x98, 0xB2]))
	_put_u32(rom, p, BASE + t2_loop)

	# Song 1 header at 0x0140: 1 track one-shot exercising FIX (v3), CGB Wave (v4), KeySplit (v5), DrumKit (v6), TIE/EOT
	rom[0x0140] = 1; rom[0x0141] = 0; rom[0x0142] = 0; rom[0x0143] = 0
	_put_u32(rom, 0x0144, BASE + 0x0200)
	_put_u32(rom, 0x0148, BASE + 0x0C80)
	p = 0x0C80
	_put_bytes(rom, p, PackedByteArray([
		0xBB, 75, 0xBE, 100, 0xBF, 64,
		0xBD, 3, 0xDB, 72, 100, 0x8C, # FIX (12 ticks)
		0xBD, 4, 0xDB, 60, 100, 0x8C, # CGB Wave (12 ticks)
		0xBD, 5, 0xCF, 66, 100, 0x8C, 0xCE, 66, # KeySplit + TIE/EOT (12 ticks)
		0xBD, 6, 0xDB, 36, 100, 0x8C, # DrumKit (12 ticks)
		0xB1, # FINE at tick 48
	]))
	return rom


func _inspect_wav_file(wav_path: String) -> Dictionary:
	if not FileAccess.file_exists(wav_path):
		return {"ok": false, "error": "missing WAV file"}
	var raw := FileAccess.get_file_as_bytes(wav_path)
	if raw.size() < 44:
		return {"ok": false, "error": "WAV shorter than 44B"}
	if raw.slice(0, 4).get_string_from_ascii() != "RIFF" or raw.slice(8, 12).get_string_from_ascii() != "WAVE":
		return {"ok": false, "error": "invalid RIFF/WAVE header"}
	if raw.slice(12, 16).get_string_from_ascii() != "fmt " or raw.slice(36, 40).get_string_from_ascii() != "data":
		return {"ok": false, "error": "expected canonical 44B fmt+data WAV layout"}
	var audio_fmt := raw.decode_u16(20)
	var channels := raw.decode_u16(22)
	var sample_rate := raw.decode_u32(24)
	var bits := raw.decode_u16(34)
	var data_size := raw.decode_u32(40)
	if audio_fmt != 1 or bits != 16 or channels < 1 or channels > 2 or raw.size() != 44 + data_size:
		return {"ok": false, "error": "invalid PCM16 header fields (fmt=%d ch=%d bits=%d sz=%d/%d)" % [audio_fmt, channels, bits, raw.size(), 44 + data_size]}
	var total_samples := data_size / 2
	var frames := total_samples / channels
	var peak_abs := 0
	var sum_sq := 0.0
	var sum_sq_l := 0.0
	var sum_sq_r := 0.0
	var off := 44
	for f in range(frames):
		var sl := raw.decode_s16(off); off += 2
		var al := absi(sl)
		if al > peak_abs: peak_abs = al
		var fl := float(sl) / 32768.0
		sum_sq += fl * fl; sum_sq_l += fl * fl
		if channels == 2:
			var sr := raw.decode_s16(off); off += 2
			var ar := absi(sr)
			if ar > peak_abs: peak_abs = ar
			var fr := float(sr) / 32768.0
			sum_sq += fr * fr; sum_sq_r += fr * fr
	var rms := sqrt(sum_sq / float(maxi(1, total_samples)))
	var rms_l := sqrt(sum_sq_l / float(maxi(1, frames)))
	var rms_r := sqrt(sum_sq_r / float(maxi(1, frames))) if channels == 2 else rms_l
	return {
		"ok": true, "channels": channels, "sample_rate": sample_rate, "bits": bits,
		"data_size": data_size, "frames": frames, "peak_abs": peak_abs,
		"rms": rms, "rms_l": rms_l, "rms_r": rms_r,
	}


func _case_config_and_importer_contract() -> String:
	if not FileAccess.file_exists(AUDIO_MAP_PATH):
		return "missing %s" % AUDIO_MAP_PATH
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(AUDIO_MAP_PATH))
	if not (parsed is Dictionary):
		return "malformed %s" % AUDIO_MAP_PATH
	var cfg: Dictionary = parsed
	if int(cfg.get("song_table_offset", 0)) != 7031280:
		return "song_table_offset expected 7031280 (0x6B49F0), got %s" % str(cfg.get("song_table_offset", 0))
	var sr := int(cfg.get("sample_rate", 0))
	if sr < 16000 or sr > 44100:
		return "sample_rate out of range: %d" % sr
	var bgm: Dictionary = cfg.get("bgm", {}) if cfg.get("bgm") is Dictionary else {}
	if int(bgm.get("wild_battle", 0)) != 474 or int(bgm.get("wild_victory", 0)) != 353:
		return "bgm IDs mismatch: %s" % str(bgm)
	var sfx: Dictionary = cfg.get("sfx", {}) if cfg.get("sfx") is Dictionary else {}
	for k in EXPECTED_SFX_IDS.keys():
		if int(sfx.get(k, -1)) != int(EXPECTED_SFX_IDS[k]):
			return "sfx '%s' expected %d, got %s" % [k, int(EXPECTED_SFX_IDS[k]), str(sfx.get(k, -1))]
	if not ResourceLoader.exists(RENDERER_SCRIPT_PATH):
		return "missing %s" % RENDERER_SCRIPT_PATH
	if int(RomImporterRef.IMPORTER_VERSION) < 11:
		return "RomImporter.IMPORTER_VERSION expected >= 11, got %d" % int(RomImporterRef.IMPORTER_VERSION)
	var adb_scr: GDScript = AssetDBRef
	var has_audio_fn := adb_scr.get_script_method_list().any(func(m: Dictionary) -> bool: return str(m.get("name", "")) == "battle_audio_stream")
	if not has_audio_fn:
		return "AssetDB missing battle_audio_stream()"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EMPTY_CACHE_DIR))
	AssetDBRef.clear_memory_cache()
	if _adb_scr().call("battle_audio_stream", "wild_battle", EMPTY_CACHE_DIR, false) != null:
		return "AssetDB.battle_audio_stream must return null on empty cache"
	return ""


func _case_synthetic_m4a_render_and_wav() -> String:
	if not ResourceLoader.exists(RENDERER_SCRIPT_PATH):
		return "missing %s" % RENDERER_SCRIPT_PATH
	var rend: GDScript = load(RENDERER_SCRIPT_PATH) as GDScript
	if rend == null:
		return "failed to load %s" % RENDERER_SCRIPT_PATH

	# DirectSound pitch ratio hand vectors
	var r_oct := float(rend.call("compute_ds_pitch_ratio", 13700096, 72, 60, 0, 0.0, 22050, false))
	var r_base := float(rend.call("compute_ds_pitch_ratio", 13700096, 60, 60, 0, 0.0, 22050, false))
	var r_fix := float(rend.call("compute_ds_pitch_ratio", 13700096, 72, 60, 0, 0.0, 22050, true))
	if absf(r_oct - (26758.0 / 22050.0)) > 0.0001 or absf(r_base - (13379.0 / 22050.0)) > 0.0001 or absf(r_fix - (13379.0 / 22050.0)) > 0.0001:
		return "DirectSound pitch ratio mismatch: oct=%f base=%f fix=%f" % [r_oct, r_base, r_fix]

	var rom_bytes := _build_synthetic_m4a_rom()
	var synth_abs := ProjectSettings.globalize_path(SYNTH_CACHE_DIR)
	DirAccess.make_dir_recursive_absolute(synth_abs.path_join("audio/bgm"))
	var wav_loop := synth_abs.path_join("audio/bgm/wild_battle.wav")
	var res: Dictionary = rend.call("render_song_from_bytes", rom_bytes, 0x0040, 0, wav_loop, {"sample_rate": 22050})
	if not bool(res.get("ok", false)):
		return "synthetic song 0 render failed: %s" % str(res.get("error", ""))

	# Exact hand-worked tempo/tick vectors: intro 24t@120BPM=11025, loop 48t@150BPM=17640, total=28665
	if not bool(res.get("loop_enabled", false)):
		return "synthetic song 0 expected loop_enabled == true"
	if int(res.get("loop_start_tick", -1)) != 24 or int(res.get("loop_end_tick", -1)) != 72:
		return "synthetic loop ticks mismatch: %s -> %s" % [str(res.get("loop_start_tick", -1)), str(res.get("loop_end_tick", -1))]
	if absi(int(res.get("loop_begin_sample", -1)) - 11025) > 1:
		return "synthetic loop_begin_sample expected 11025 (±1), got %d" % int(res.get("loop_begin_sample", -1))
	if absi(int(res.get("loop_end_sample", -1)) - 28665) > 1 or absi(int(res.get("sample_count", -1)) - 28665) > 1:
		return "synthetic sample_count/loop_end expected 28665 (±1), got sc=%d le=%d" % [int(res.get("sample_count", -1)), int(res.get("loop_end_sample", -1))]
	if absf(float(res.get("duration_sec", 0.0)) - 1.3) > 0.002 or absf(float(res.get("expected_duration_sec", 0.0)) - 1.3) > 0.002:
		return "synthetic duration mismatch: dur=%f exp=%f" % [float(res.get("duration_sec", 0.0)), float(res.get("expected_duration_sec", 0.0))]

	var wi := _inspect_wav_file(wav_loop)
	if not bool(wi.get("ok", false)):
		return "synthetic WAV header/parse error: %s" % str(wi.get("error", ""))
	if int(wi["sample_rate"]) != 22050 or int(wi["channels"]) != 2 or int(wi["frames"]) != int(res["sample_count"]):
		return "synthetic WAV dims mismatch: %s" % str(wi)
	if bool(res.get("clipped", true)) or int(res.get("peak_abs", 32767)) >= 32767 or int(wi["peak_abs"]) >= 32767:
		return "synthetic WAV clipped! meta_peak=%d wav_peak=%d" % [int(res.get("peak_abs", -1)), int(wi["peak_abs"])]
	if float(wi["rms"]) < 0.02 or float(wi["rms_l"]) < 0.01 or float(wi["rms_r"]) < 0.01:
		return "synthetic WAV too quiet: rms=%f L=%f R=%f" % [float(wi["rms"]), float(wi["rms_l"]), float(wi["rms_r"])]

	var stream: AudioStreamWAV = rend.call("load_wav_stream", wav_loop, res) as AudioStreamWAV
	if stream == null:
		return "load_wav_stream returned null on synthetic WAV"
	if stream.format != AudioStreamWAV.FORMAT_16_BITS or stream.mix_rate != 22050 or not stream.stereo:
		return "AudioStreamWAV format/rate/stereo mismatch"
	if stream.loop_mode != AudioStreamWAV.LOOP_FORWARD or stream.loop_begin != int(res["loop_begin_sample"]) or stream.loop_end != int(res["loop_end_sample"]):
		return "AudioStreamWAV loop metadata mismatch: mode=%d begin=%d end=%d" % [stream.loop_mode, stream.loop_begin, stream.loop_end]
	if absf(stream.get_length() - 1.3) > 0.005:
		return "AudioStreamWAV length expected ~1.3s, got %f" % stream.get_length()

	# Verify AssetDB.battle_audio_stream reads cached manifest + WAV (zero ROM reads)
	var man := {"sample_rate": 22050, "bgm": {"wild_battle": res.duplicate()}}
	man["bgm"]["wild_battle"]["rel_path"] = "bgm/wild_battle.wav"
	var mfh := FileAccess.open(synth_abs.path_join("audio/audio_manifest.json"), FileAccess.WRITE)
	mfh.store_string(JSON.stringify(man, "\t") + "\n"); mfh.close()
	AssetDBRef.clear_memory_cache()
	var adb_stream: AudioStreamWAV = _adb_scr().call("battle_audio_stream", "wild_battle", SYNTH_CACHE_DIR, false) as AudioStreamWAV
	if adb_stream == null or adb_stream.loop_mode != AudioStreamWAV.LOOP_FORWARD or adb_stream.loop_begin != int(res["loop_begin_sample"]):
		return "AssetDB.battle_audio_stream failed on synthetic cache"
	if _adb_scr().call("battle_audio_stream", "wild_battle", SYNTH_CACHE_DIR, true) != null:
		return "AssetDB.battle_audio_stream must return null when no_rom == true"

	# Song 1: one-shot exercising FIX, CGB Wave, KeySplit, DrumKit, TIE/EOT
	var wav_one := synth_abs.path_join("audio/oneshot.wav")
	var r1: Dictionary = rend.call("render_song_from_bytes", rom_bytes, 0x0040, 1, wav_one, {"sample_rate": 22050})
	if not bool(r1.get("ok", false)) or bool(r1.get("loop_enabled", true)):
		return "synthetic one-shot song 1 failed or marked looped: %s" % str(r1)
	var wi1 := _inspect_wav_file(wav_one)
	if not bool(wi1.get("ok", false)) or int(wi1["peak_abs"]) >= 32767 or float(wi1["rms"]) < 0.02:
		return "synthetic one-shot WAV failed quality/clipping: %s" % str(wi1)
	var st1: AudioStreamWAV = rend.call("load_wav_stream", wav_one, r1) as AudioStreamWAV
	if st1 == null or st1.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		return "synthetic one-shot AudioStreamWAV expected LOOP_DISABLED"
	return ""


func _case_real_bpee_bgm_render() -> String:
	var gba_env := OS.get_environment("TENTH_SPRING_ROM_GBA").strip_edges()
	if gba_env.is_empty() or not FileAccess.file_exists(gba_env):
		print("SKIPPED real BPEE audio render — TENTH_SPRING_ROM_GBA not set")
		return ""
	if not ResourceLoader.exists(RENDERER_SCRIPT_PATH):
		return "missing %s" % RENDERER_SCRIPT_PATH
	var rend: GDScript = load(RENDERER_SCRIPT_PATH) as GDScript
	var opened := GbaRomRef.open_rom(gba_env, false, true)
	if not bool(opened.get("ok", false)):
		return "GbaRom.open_rom failed"
	var rom: Variant = opened["rom"]
	var out_abs := ProjectSettings.globalize_path(REAL_BPEE_DIR)
	DataPackImporterRef._remove_dir_recursive(out_abs)
	DirAccess.make_dir_recursive_absolute(out_abs)

	var t0 := Time.get_ticks_msec()
	var ext: Dictionary = rend.call("extract_bgm_audio", rom, out_abs)
	var elapsed_ms := Time.get_ticks_msec() - t0
	rom.close()
	if not bool(ext.get("ok", false)) or int(ext.get("bgm_count", 0)) != 2:
		return "extract_bgm_audio failed: %s" % str(ext)

	var man_p := out_abs.path_join("audio/audio_manifest.json")
	if not FileAccess.file_exists(man_p):
		return "missing audio/audio_manifest.json"
	var man_txt := FileAccess.get_file_as_string(man_p)
	if man_txt.contains("/Users/") or man_txt.contains(gba_env):
		return "privacy violation in audio_manifest.json"

	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AUDIO_MAP_PATH))
	var sr := int(cfg.get("sample_rate", 22050))
	var expected_songs := {
		"wild_battle": {"id": 474, "ls": 1056, "le": 4128, "tps": 78.4},
		"wild_victory": {"id": 353, "ls": 105, "le": 873, "tps": 56.0},
	}
	var bgm_entries: Dictionary = ext.get("bgm", {})
	AssetDBRef.clear_memory_cache()
	for key in expected_songs.keys():
		var exp: Dictionary = expected_songs[key]
		var m: Dictionary = bgm_entries.get(key, {})
		var exp_lb := int(round(float(exp["ls"]) * float(sr) / float(exp["tps"])))
		var exp_le := int(round(float(exp["le"]) * float(sr) / float(exp["tps"])))
		if int(m.get("song_id", 0)) != int(exp["id"]) or not bool(m.get("loop_enabled", false)):
			return "BPEE %s metadata mismatch: %s" % [key, str(m)]
		if int(m.get("loop_start_tick", -1)) != int(exp["ls"]) or int(m.get("loop_end_tick", -1)) != int(exp["le"]):
			return "BPEE %s loop ticks mismatch: got %d->%d" % [key, int(m.get("loop_start_tick", -1)), int(m.get("loop_end_tick", -1))]
		if absi(int(m.get("loop_begin_sample", -1)) - exp_lb) > 1 or absi(int(m.get("loop_end_sample", -1)) - exp_le) > 1 or absi(int(m.get("sample_count", -1)) - exp_le) > 1:
			return "BPEE %s loop sample math mismatch: got lb=%d le=%d sc=%d (exp %d, %d)" % [key, int(m.get("loop_begin_sample", -1)), int(m.get("loop_end_sample", -1)), int(m.get("sample_count", -1)), exp_lb, exp_le]
		var wp := out_abs.path_join("audio/bgm/%s.wav" % key)
		var wi := _inspect_wav_file(wp)
		if not bool(wi.get("ok", false)) or int(wi["frames"]) != int(m["sample_count"]):
			return "BPEE %s WAV verify failed: %s" % [key, str(wi)]
		if bool(m.get("clipped", true)) or int(m.get("peak_abs", 32767)) >= 32767 or int(wi["peak_abs"]) >= 32767:
			return "BPEE %s clipped! peak=%d" % [key, int(wi["peak_abs"])]
		if float(wi["rms"]) < 0.02 or float(wi["rms_l"]) < 0.015 or float(wi["rms_r"]) < 0.015:
			return "BPEE %s too quiet! rms=%f L=%f R=%f" % [key, float(wi["rms"]), float(wi["rms_l"]), float(wi["rms_r"])]
		var st: AudioStreamWAV = _adb_scr().call("battle_audio_stream", key, REAL_BPEE_DIR, false) as AudioStreamWAV
		if st == null or st.format != AudioStreamWAV.FORMAT_16_BITS or st.mix_rate != sr or not st.stereo or st.loop_mode != AudioStreamWAV.LOOP_FORWARD or st.loop_begin != int(m["loop_begin_sample"]) or st.loop_end != int(m["loop_end_sample"]):
			return "BPEE %s AudioStreamWAV load/loop mismatch" % key

	print("EMERALD_AUDIO_BPEE_OK elapsed_ms=%d sr=%d wild_battle=%d/%d(rms=%.3f,peak=%d) wild_victory=%d/%d(rms=%.3f,peak=%d)" % [
		elapsed_ms, sr,
		int(bgm_entries["wild_battle"]["loop_begin_sample"]), int(bgm_entries["wild_battle"]["loop_end_sample"]),
		float(bgm_entries["wild_battle"]["rms"]), int(bgm_entries["wild_battle"]["peak_abs"]),
		int(bgm_entries["wild_victory"]["loop_begin_sample"]), int(bgm_entries["wild_victory"]["loop_end_sample"]),
		float(bgm_entries["wild_victory"]["rms"]), int(bgm_entries["wild_victory"]["peak_abs"]),
	])
	return ""


func run_test() -> bool:
	var ok := true
	for row in [
		["config_and_importer_contract", Callable(self, "_case_config_and_importer_contract")],
		["synthetic_m4a_render_and_wav", Callable(self, "_case_synthetic_m4a_render_and_wav")],
		["real_bpee_bgm_render", Callable(self, "_case_real_bpee_bgm_render")],
	]:
		var err := str((row[1] as Callable).call())
		if err != "":
			push_error("emerald_audio_render_test [%s]: %s" % [str(row[0]), err])
			ok = false
	_cleanup()
	return ok
