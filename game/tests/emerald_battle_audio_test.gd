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
const SYNTH_OGG_DIR := TEST_ROOT + "/synth_ogg"
const SYNTH_REIMPORT_DIR := TEST_ROOT + "/synth_reimport"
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


func _imp_scr() -> GDScript:
	return RomImporterRef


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


func _bw_write_bits(state: Dictionary, val: int, count: int) -> void:
	var buf: PackedByteArray = state["buf"]
	var acc := int(state["acc"])
	var nbits := int(state["nbits"])
	for i in range(count):
		if ((val >> i) & 1) != 0:
			acc |= (1 << nbits)
		nbits += 1
		if nbits == 8:
			buf.append(acc & 0xFF)
			acc = 0
			nbits = 0
	state["buf"] = buf
	state["acc"] = acc
	state["nbits"] = nbits


func _bw_write_bytes(state: Dictionary, raw: PackedByteArray) -> void:
	for b in raw:
		_bw_write_bits(state, int(b), 8)


func _test_ogg_crc32(page: PackedByteArray) -> int:
	var crc: int = 0
	for idx in range(page.size()):
		var bv: int = 0 if (idx >= 22 and idx < 26) else int(page[idx])
		crc ^= (bv << 24)
		for _b in range(8):
			if (crc & 0x80000000) != 0:
				crc = ((crc << 1) ^ 0x04C11DB7) & 0xFFFFFFFF
			else:
				crc = (crc << 1) & 0xFFFFFFFF
	return crc


func _make_ogg_page(hdr_type: int, granule: int, serial: int, seq: int, packets: Array) -> PackedByteArray:
	var segs := PackedByteArray()
	var body := PackedByteArray()
	for pkt_v in packets:
		var pkt: PackedByteArray = pkt_v as PackedByteArray
		var rem := pkt.size()
		var off := 0
		while rem >= 255:
			segs.append(255)
			body.append_array(pkt.slice(off, off + 255))
			off += 255
			rem -= 255
		segs.append(rem)
		if rem > 0:
			body.append_array(pkt.slice(off, off + rem))
	var page := PackedByteArray()
	page.resize(27)
	page.fill(0)
	_put_ascii(page, 0, "OggS")
	page[4] = 0
	page[5] = hdr_type & 0xFF
	page.encode_s64(6, granule)
	page.encode_u32(14, serial)
	page.encode_u32(18, seq)
	page.encode_u32(22, 0)
	page[26] = segs.size() & 0xFF
	page.append_array(segs)
	page.append_array(body)
	page.encode_u32(22, _test_ogg_crc32(page))
	return page


func _build_synthetic_ogg_vorbis(sample_rate: int = 22050, audio_packets: int = 36, granule: int = 1103) -> PackedByteArray:
	# Minimal Xiph Vorbis I bitstream (zero real game audio): 1ch, blocksize 64/64 (0x66).
	var ident := PackedByteArray()
	ident.resize(30)
	ident.fill(0)
	ident[0] = 1
	_put_ascii(ident, 1, "vorbis")
	ident.encode_u32(7, 0)
	ident[11] = 1
	ident.encode_u32(12, sample_rate)
	ident[28] = 0x66
	ident[29] = 1

	var vendor := "synthetic".to_ascii_buffer()
	var comment := PackedByteArray()
	comment.resize(16 + vendor.size())
	comment.fill(0)
	comment[0] = 3
	_put_ascii(comment, 1, "vorbis")
	comment.encode_u32(7, vendor.size())
	for i in range(vendor.size()):
		comment[11 + i] = vendor[i]
	comment.encode_u32(11 + vendor.size(), 0)
	comment[15 + vendor.size()] = 1

	var bw := {"buf": PackedByteArray(), "acc": 0, "nbits": 0}
	var setup_tag := PackedByteArray([5])
	setup_tag.append_array("vorbis".to_ascii_buffer())
	_bw_write_bytes(bw, setup_tag)
	_bw_write_bits(bw, 0, 8)          # 1 codebook
	_bw_write_bits(bw, 0x564342, 24)  # sync pattern
	_bw_write_bits(bw, 1, 16)         # dimensions = 1
	_bw_write_bits(bw, 2, 24)         # entries = 2
	_bw_write_bits(bw, 1, 1)          # ordered = 1
	_bw_write_bits(bw, 0, 5)          # length 1
	_bw_write_bits(bw, 2, 2)          # count 2 -> complete Huffman tree [1, 1]
	_bw_write_bits(bw, 0, 4)          # lookup_type = 0
	_bw_write_bits(bw, 0, 6)          # 1 time domain
	_bw_write_bits(bw, 0, 16)
	_bw_write_bits(bw, 0, 6)          # 1 floor
	_bw_write_bits(bw, 1, 16)         # floor_type = 1
	_bw_write_bits(bw, 0, 5)          # partitions = 0
	_bw_write_bits(bw, 0, 2)          # multiplier = 1
	_bw_write_bits(bw, 1, 4)          # rangebits = 1
	_bw_write_bits(bw, 0, 6)          # 1 residue
	_bw_write_bits(bw, 0, 16)         # residue_type = 0
	_bw_write_bits(bw, 0, 24)         # begin = 0
	_bw_write_bits(bw, 32, 24)        # end = 32
	_bw_write_bits(bw, 0, 24)         # partition_size = 1
	_bw_write_bits(bw, 0, 6)          # classifications = 1
	_bw_write_bits(bw, 0, 8)          # classbook = 0
	_bw_write_bits(bw, 0, 3)          # cascade low = 0
	_bw_write_bits(bw, 0, 1)          # cascade flag = 0
	_bw_write_bits(bw, 0, 6)          # 1 mapping
	_bw_write_bits(bw, 0, 16)         # mapping_type = 0
	_bw_write_bits(bw, 0, 1)          # 1 submap
	_bw_write_bits(bw, 0, 1)          # 0 coupling steps
	_bw_write_bits(bw, 0, 2)          # reserved
	_bw_write_bits(bw, 0, 8)          # time_submap
	_bw_write_bits(bw, 0, 8)          # floor_submap
	_bw_write_bits(bw, 0, 8)          # residue_submap
	_bw_write_bits(bw, 0, 6)          # 1 mode
	_bw_write_bits(bw, 0, 1)          # blockflag = 0
	_bw_write_bits(bw, 0, 16)         # windowtype = 0
	_bw_write_bits(bw, 0, 16)         # transformtype = 0
	_bw_write_bits(bw, 0, 8)          # mapping = 0
	_bw_write_bits(bw, 1, 1)          # framing_flag = 1
	var setup: PackedByteArray = bw["buf"]
	if int(bw["nbits"]) > 0:
		setup.append(int(bw["acc"]) & 0xFF)

	var apkts: Array[PackedByteArray] = []
	for _i in range(audio_packets):
		apkts.append(PackedByteArray([0]))

	var out := PackedByteArray()
	out.append_array(_make_ogg_page(0x02, 0, 138, 0, [ident]))
	out.append_array(_make_ogg_page(0x00, 0, 138, 1, [comment, setup]))
	out.append_array(_make_ogg_page(0x04, granule, 138, 2, apkts))
	return out


func _write_raw_bytes(abs_path: String, raw: PackedByteArray) -> void:
	var dir_p := abs_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_p):
		DirAccess.make_dir_recursive_absolute(dir_p)
	var fh := FileAccess.open(abs_path, FileAccess.WRITE)
	if fh != null:
		fh.store_buffer(raw)
		fh.close()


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
	var eng: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol, SYNTH_AUDIO_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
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


func _case_ogg_cry_loading_precedence_and_corrupt_guard() -> String:
	var abs_dir := ProjectSettings.globalize_path(SYNTH_OGG_DIR)
	DataPackImporterRef._remove_dir_recursive(abs_dir)
	var cries_dir := abs_dir.path_join("audio/cries")
	DirAccess.make_dir_recursive_absolute(cries_dir)
	AssetDBRef.clear_memory_cache()

	# Missing #650-905 return null gracefully.
	for md in [650, 856, 905]:
		if _adb_scr().call("pokemon_cry_stream", md, SYNTH_OGG_DIR, false) != null:
			return "missing #%d.ogg must return null" % md

	var synth_ogg := _build_synthetic_ogg_vorbis(22050, 36, 1103)
	for od in [650, 856, 905, 25, 26]:
		_write_raw_bytes(cries_dir.path_join("%d.ogg" % od), synth_ogg)
	# Precedence: #25 also has a .wav (BW cry takes precedence over .ogg).
	_write_tiny_wav(cries_dir.path_join("25.wav"), 10512, 1, 64)

	# Corrupt / wrong-codec variants must return null cleanly with zero errors.
	_write_raw_bytes(cries_dir.path_join("700.ogg"), PackedByteArray())
	_write_raw_bytes(cries_dir.path_join("701.ogg"), "not an ogg vorbis file at all".to_ascii_buffer())
	var fake_mp3 := PackedByteArray()
	fake_mp3.resize(128)
	fake_mp3.fill(0)
	fake_mp3[0] = 0xFF; fake_mp3[1] = 0xFB; fake_mp3[2] = 0x94; fake_mp3[3] = 0xC4
	_put_ascii(fake_mp3, 21, "Xing")
	_write_raw_bytes(cries_dir.path_join("702.ogg"), fake_mp3)
	_write_raw_bytes(cries_dir.path_join("703.ogg"), synth_ogg.slice(0, 40))
	var bad_crc := synth_ogg.duplicate()
	bad_crc[bad_crc.size() - 1] = bad_crc[bad_crc.size() - 1] ^ 0x01
	_write_raw_bytes(cries_dir.path_join("704.ogg"), bad_crc)
	var opus_pkt := PackedByteArray()
	opus_pkt.resize(19); opus_pkt.fill(0)
	_put_ascii(opus_pkt, 0, "OpusHead")
	var fake_opus := PackedByteArray()
	fake_opus.append_array(_make_ogg_page(0x02, 0, 77, 0, [opus_pkt]))
	fake_opus.append_array(_make_ogg_page(0x00, 0, 77, 1, ["OpusTags".to_ascii_buffer(), PackedByteArray([1, 2, 3])]))
	fake_opus.append_array(_make_ogg_page(0x04, 960, 77, 2, [PackedByteArray([0])]))
	_write_raw_bytes(cries_dir.path_join("705.ogg"), fake_opus)

	AssetDBRef.clear_memory_cache()
	var exp_len := 1103.0 / 22050.0
	for od in [650, 856, 905, 26]:
		var st: Variant = _adb_scr().call("pokemon_cry_stream", od, SYNTH_OGG_DIR, false)
		if st == null or not (st is AudioStreamOggVorbis):
			return "expected AudioStreamOggVorbis for #%d, got %s" % [od, str(st)]
		var ost := st as AudioStreamOggVorbis
		if ost.packet_sequence == null or ost.loop or absf(ost.get_length() - exp_len) > 0.005:
			return "invalid Ogg stream props for #%d: loop=%s len=%f" % [od, str(ost.loop), ost.get_length()]
		if ost.instantiate_playback() == null:
			return "AudioStreamOggVorbis.instantiate_playback() failed for #%d" % od

	if _adb_scr().call("pokemon_cry_stream", 856, SYNTH_OGG_DIR, true) != null:
		return "pokemon_cry_stream(856) must return null when no_rom == true"

	var st25: Variant = _adb_scr().call("pokemon_cry_stream", 25, SYNTH_OGG_DIR, false)
	if st25 == null or not (st25 is AudioStreamWAV):
		return "expected .wav precedence over .ogg for #25, got %s" % str(st25)

	for bad_d in [0, -5, 906, 9999, 99999]:
		if _adb_scr().call("pokemon_cry_stream", bad_d, SYNTH_OGG_DIR, false) != null:
			return "out-of-range dex %d must return null" % bad_d

	for cor_d in [700, 701, 702, 703, 704, 705]:
		if bool(_adb_scr().call("_is_valid_ogg_vorbis_bytes", FileAccess.get_file_as_bytes(cries_dir.path_join("%d.ogg" % cor_d)))):
			return "_is_valid_ogg_vorbis_bytes must reject corrupt #%d.ogg before Godot load" % cor_d
		if _adb_scr().call("pokemon_cry_stream", cor_d, SYNTH_OGG_DIR, false) != null:
			return "corrupt #%d.ogg must return null silently" % cor_d

	var ba: Node = (load(BATTLE_AUDIO_SCRIPT_PATH) as GDScript).new() as Node
	add_child(ba)
	ba.call("set_cache", SYNTH_OGG_DIR, false)
	ba.call("handle_cue", "cry", {"side": 0, "dex": 856})
	ba.call("handle_cue", "cry", {"side": 1, "dex": 25})
	ba.call("handle_cue", "cry", {"side": 1, "dex": 708})
	for cor_d in [700, 701, 702, 703, 704, 705]:
		ba.call("handle_cue", "cry", {"side": 1, "dex": cor_d})
	var cues: Array = ba.call("get_played_cues") as Array
	var play_calls := int(ba.call("get_actual_play_calls"))
	ba.free()

	if cues.size() != 2:
		return "expected exactly 2 played cry cues (#856 ogg + #25 wav), got %d: %s" % [cues.size(), str(cues)]
	var c0: Dictionary = cues[0] as Dictionary
	var c1: Dictionary = cues[1] as Dictionary
	if str(c0.get("key", "")) != "cry:856" or str(c0.get("format", "")) != "ogg":
		return "expected first cue cry:856 (ogg), got %s" % str(c0)
	if str(c1.get("key", "")) != "cry:25" or str(c1.get("format", "")) != "wav":
		return "expected second cue cry:25 (wav), got %s" % str(c1)
	if DisplayServer.get_name() == "headless" and play_calls != 0:
		return "headless silence violated on ogg cry: play_calls=%d" % play_calls
	return ""


func _case_battle_form_base_species_cries() -> String:
	var has_res_fn := _adb_scr().get_script_method_list().any(func(m: Dictionary) -> bool: return str(m.get("name", "")) == "resolve_cry_base_dex")
	if not has_res_fn:
		return "AssetDB missing resolve_cry_base_dex()"
	var abs_dir := ProjectSettings.globalize_path(SYNTH_OGG_DIR)
	DataPackImporterRef._remove_dir_recursive(abs_dir)
	var cries_dir := abs_dir.path_join("audio/cries")
	DirAccess.make_dir_recursive_absolute(cries_dir)
	var synth_ogg := _build_synthetic_ogg_vorbis(22050, 36, 1103)
	_write_tiny_wav(cries_dir.path_join("6.wav"), 10512, 1, 64)
	for base_d in [658, 718, 719, 856, 876, 888]:
		_write_raw_bytes(cries_dir.path_join("%d.ogg" % base_d), synth_ogg)
	# Also verify dynamic lookup via cached data/battle_forms.json.
	_write_raw_bytes(abs_dir.path_join("data/battle_forms.json"), "{\"10999\": {\"pokemon_id\": 10999, \"species_dex\": 856}}\n".to_utf8_buffer())
	AssetDBRef.clear_memory_cache()

	# Verify offline resolution across all 48 Megas, 20 battle forms, 3 female forms, and cached JSON.
	var cred: Variant = JSON.parse_string(FileAccess.get_file_as_string(AssetDBRef.FAN_SPRITE_CREDITS_PATH))
	if not (cred is Dictionary):
		return "failed to parse fan_sprite_credits.json"
	var mega_map: Dictionary = (cred as Dictionary).get("mega_form_credits", {}) as Dictionary
	if mega_map.size() != 48:
		return "expected 48 mega forms in credits, got %d" % mega_map.size()
	for pid_s in mega_map.keys():
		var pid := int(pid_s)
		var exp_b := int((mega_map[pid_s] as Dictionary).get("species_dex", 0))
		var got_b := int(_adb_scr().call("resolve_cry_base_dex", pid, SYNTH_OGG_DIR))
		if got_b != exp_b:
			return "mega form %d expected base %d, got %d" % [pid, exp_b, got_b]
	var eng_scr: GDScript = load(ENGINE_PATH) as GDScript
	var form_map: Dictionary = eng_scr.call("get_form_sprite_fallback_map") as Dictionary
	if form_map.size() != 23:
		return "expected 23 non-mega form fallbacks (20 battle + 3 female), got %d" % form_map.size()
	for f_pid in form_map.keys():
		var exp_fb := int(form_map[f_pid])
		var got_fb := int(_adb_scr().call("resolve_cry_base_dex", int(f_pid), SYNTH_OGG_DIR))
		if got_fb != exp_fb:
			return "form %d expected base %d, got %d" % [int(f_pid), exp_fb, got_fb]
	if int(_adb_scr().call("resolve_cry_base_dex", 10999, SYNTH_OGG_DIR)) != 856:
		return "cached data/battle_forms.json form 10999 expected base 856"

	# Spot checks: form stream matches base species cached instance and format.
	var st6: Variant = _adb_scr().call("pokemon_cry_stream", 6, SYNTH_OGG_DIR, false)
	var st_m6x: Variant = _adb_scr().call("pokemon_cry_stream", 10034, SYNTH_OGG_DIR, false)
	var st_m6y: Variant = _adb_scr().call("pokemon_cry_stream", 10035, SYNTH_OGG_DIR, false)
	if not (st6 is AudioStreamWAV) or st_m6x != st6 or st_m6y != st6:
		return "Mega #6 forms (10034/10035) must resolve to cached 6.wav stream"
	for pair in [[10075, 719], [10117, 658], [10120, 718], [10186, 876], [10188, 888], [10999, 856]]:
		var pid := int(pair[0]); var bd := int(pair[1])
		var sb: Variant = _adb_scr().call("pokemon_cry_stream", bd, SYNTH_OGG_DIR, false)
		var sf: Variant = _adb_scr().call("pokemon_cry_stream", pid, SYNTH_OGG_DIR, false)
		if not (sb is AudioStreamOggVorbis) or sf != sb:
			return "form %d must resolve to cached %d.ogg stream" % [pid, bd]

	# BattleAudio cue resolution & playback mapping for forms (cry, faint, breakout).
	var ba_scr: GDScript = load(BATTLE_AUDIO_SCRIPT_PATH) as GDScript
	if str(ba_scr.call("resolve_cue_audio_key", "cry", {"dex": 10117})) != "cry:658":
		return "resolve_cue_audio_key failed for form 10117"
	if str(ba_scr.call("resolve_cue_audio_key", "cry", {"pokemon_id": 10075})) != "cry:719":
		return "resolve_cue_audio_key failed for Mega 10075"
	if str(ba_scr.call("resolve_cue_audio_key", "cry", {"dex": 10034})) != "cry:6":
		return "resolve_cue_audio_key failed for Mega 10034"
	var ba: Node = ba_scr.new() as Node
	add_child(ba)
	ba.call("set_cache", SYNTH_OGG_DIR, false)
	ba.call("handle_cue", "cry", {"side": 1, "dex": 10117})
	ba.call("handle_cue", "faint", {"side": 1, "pokemon_id": 10120})
	ba.call("handle_cue", "ball_breakout", {"side": 1, "base_species_dex": 719, "pokemon_id": 10075})
	ba.call("handle_cue", "cry", {"side": 0, "dex": 10034})
	var cried: Array[String] = []
	for cv in (ba.call("get_played_cues") as Array):
		var cd: Dictionary = cv as Dictionary
		if str(cd.get("kind", "")) == "cry":
			cried.append("%s:%s" % [str(cd.get("key", "")), str(cd.get("format", ""))])
	ba.free()
	var exp_cried: Array[String] = ["cry:658:ogg", "cry:718:ogg", "cry:719:ogg", "cry:6:wav"]
	if cried != exp_cried:
		return "battle form cried cues mismatch: expected %s, got %s" % [str(exp_cried), str(cried)]
	return ""


func _run_gen6_8_battle_cry_check(with_ogg: bool) -> Dictionary:
	_populate_synth_audio_cache(SYNTH_AUDIO_DIR)
	if with_ogg:
		var synth_ogg := _build_synthetic_ogg_vorbis(22050, 36, 1103)
		var cdir := ProjectSettings.globalize_path(SYNTH_AUDIO_DIR).path_join("audio/cries")
		_write_raw_bytes(cdir.path_join("856.ogg"), synth_ogg)
		_write_raw_bytes(cdir.path_join("658.ogg"), synth_ogg)
	AssetDBRef.clear_memory_cache()

	var ba: Node = (load(BATTLE_AUDIO_SCRIPT_PATH) as GDScript).new() as Node
	add_child(ba)
	ba.call("set_cache", SYNTH_AUDIO_DIR, false)
	_sp_ovr = {
		856: {"hp": 120, "spa": 160, "spe": 110, "types": ["psychic"]},
		658: {"hp": 30, "spa": 40, "spe": 20, "types": ["grass"]},
	}
	var pol := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0, "secondary": 0})
	var eng: RefCounted = (load(ENGINE_PATH) as GDScript).new(pol, SYNTH_AUDIO_DIR, Callable(self, "_synth_sp"), Callable(self, "_synth_mv"))
	eng.call("start_wild_battle", [_make_mon("p856", 856, 30, [52])], _make_mon("w658", 658, 10, [150]), {"field_effects_enabled": 0}, {"seed": 13801, "read_only_preview": true})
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
	scene.call("_submit_choice", "move 1")
	drain.call()
	var cries: Array[String] = []
	for cv in (ba.call("get_played_cues") as Array):
		var cd: Dictionary = cv as Dictionary
		if str(cd.get("kind", "")) == "cry":
			cries.append("%s:%s:%s" % [str(cd.get("cue", "")), str(cd.get("key", "")), str(cd.get("format", ""))])
	var play_calls := int(ba.call("get_actual_play_calls"))
	scene.free(); ba.free()
	return {"cries": cries, "play_calls": play_calls}


func _case_live_battle_scene_ogg_cry_present_and_absent() -> String:
	var r_abs := _run_gen6_8_battle_cry_check(false)
	var cries_abs: Array = r_abs["cries"] as Array
	if not cries_abs.is_empty():
		return "#658/#856 battle without .ogg must stay silent, got %s" % str(cries_abs)
	var r_pre := _run_gen6_8_battle_cry_check(true)
	var cries_pre: Array = r_pre["cries"] as Array
	for req in ["cry:cry:658:ogg", "cry:cry:856:ogg", "faint_cry:cry:658:ogg"]:
		if not cries_pre.has(req):
			return "#658/#856 battle with .ogg missing '%s' in %s" % [req, str(cries_pre)]
	if DisplayServer.get_name() == "headless" and int(r_pre["play_calls"]) != 0:
		return "headless silence violated in live #856 Ogg battle"
	return ""


func _case_ogg_reimport_staging_preservation() -> String:
	var synth_ogg := _build_synthetic_ogg_vorbis(22050, 36, 1103)
	# (a) Re-import over an existing cache with rom_import.json preserves all *.ogg cries byte-for-byte.
	var with_man := SYNTH_REIMPORT_DIR + "/with_manifest"
	var with_abs := ProjectSettings.globalize_path(with_man)
	DataPackImporterRef._remove_dir_recursive(with_abs)
	_write_raw_bytes(with_abs.path_join("rom_import.json"), "{\"importer_version\": 12}\n".to_utf8_buffer())
	for dex in [650, 856, 905]:
		_write_raw_bytes(with_abs.path_join("audio/cries/%d.ogg" % dex), synth_ogg)
	var stg_a := str(_imp_scr().call("_prepare_staging_dir", with_man))
	_write_tiny_wav(stg_a.path_join("audio/cries/1.wav"), 10512, 1, 64)
	if not bool(_imp_scr().call("_promote_staging_dir", stg_a, with_man)):
		return "promote failed for with_manifest staging test"
	if not FileAccess.file_exists(with_abs.path_join("audio/cries/1.wav")):
		return "new 1.wav missing after with_manifest promote"
	for dex in [650, 856, 905]:
		var got := FileAccess.get_file_as_bytes(with_abs.path_join("audio/cries/%d.ogg" % dex))
		if got != synth_ogg:
			return "re-import with manifest lost or altered audio/cries/%d.ogg" % dex

	# (b) First-time import BEFORE any manifest exists still preserves pre-placed *.ogg cries.
	var no_man := SYNTH_REIMPORT_DIR + "/no_manifest"
	var no_abs := ProjectSettings.globalize_path(no_man)
	DataPackImporterRef._remove_dir_recursive(no_abs)
	_write_raw_bytes(no_abs.path_join("audio/cries/856.ogg"), synth_ogg)
	var stg_b := str(_imp_scr().call("_prepare_staging_dir", no_man))
	_write_tiny_wav(stg_b.path_join("audio/cries/1.wav"), 10512, 1, 64)
	if not bool(_imp_scr().call("_promote_staging_dir", stg_b, no_man)):
		return "promote failed for no_manifest staging test"
	if FileAccess.get_file_as_bytes(no_abs.path_join("audio/cries/856.ogg")) != synth_ogg:
		return "first-time import without manifest wiped pre-placed audio/cries/856.ogg"
	return ""


func run_test() -> bool:
	var ok := true
	for row in [
		["config_volume_and_importer_contract", Callable(self, "_case_config_volume_and_importer_contract")],
		["synthetic_sdat_cries_decode", Callable(self, "_case_synthetic_sdat_cries_decode")],
		["event_coverage_volume_and_headless_silence", Callable(self, "_case_event_coverage_volume_and_headless_silence")],
		["live_battle_scene_wiring_and_transition_handoff", Callable(self, "_case_live_battle_scene_wiring_and_transition_handoff")],
		["ogg_cry_loading_precedence_and_corrupt_guard", Callable(self, "_case_ogg_cry_loading_precedence_and_corrupt_guard")],
		["battle_form_base_species_cries", Callable(self, "_case_battle_form_base_species_cries")],
		["live_battle_scene_ogg_cry_present_and_absent", Callable(self, "_case_live_battle_scene_ogg_cry_present_and_absent")],
		["ogg_reimport_staging_preservation", Callable(self, "_case_ogg_reimport_staging_preservation")],
		["real_roms_22_sfx_and_649_cries", Callable(self, "_case_real_roms_22_sfx_and_649_cries")],
	]:
		var err := str((row[1] as Callable).call())
		if err != "":
			push_error("emerald_battle_audio_test [%s]: %s" % [str(row[0]), err])
			ok = false
	_cleanup()
	return ok
