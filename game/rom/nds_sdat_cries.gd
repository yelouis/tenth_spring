class_name NdsSdatCries
extends RefCounted

## Pure-GDScript Nitro SDAT / SWAR cry decoder for Black/White #1-649 (Item 130b — Decision 101).
## Reads /wb_sound_data.sdat (INFO record #3 wavearc list -> FAT -> SWAR) and writes canonical
## 44-byte RIFF WAVE 16-bit mono signed PCM files into user://rom_cache/audio/cries/{1..649}.wav.

const NdsFsRef := preload("res://rom/nds_fs.gd")

const EXPECTED_CRY_COUNT := 649
const SDAT_PATH := "/wb_sound_data.sdat"
const SDAT_FALLBACK_ID := 241

static var _pcm8_abs_lut: PackedInt32Array = PackedInt32Array()
static var _pcm8_sq_lut: PackedFloat32Array = PackedFloat32Array()


static func _ensure_pcm8_luts() -> void:
	if _pcm8_abs_lut.size() == 256:
		return
	_pcm8_abs_lut.resize(256)
	_pcm8_sq_lut.resize(256)
	for b in range(256):
		var s8 := b - 256 if b >= 128 else b
		var s16 := -32766 if s8 == -128 else (s8 << 8)
		_pcm8_abs_lut[b] = absi(s16)
		var f := float(s16) / 32768.0
		_pcm8_sq_lut[b] = f * f


static func _parse_info_and_fat(info_bytes: PackedByteArray, fat_bytes: PackedByteArray, sdat_start: int, sdat_size: int) -> Dictionary:
	if info_bytes.size() < 0x20 or info_bytes.slice(0, 4).get_string_from_ascii() != "INFO":
		return {"ok": false, "error": "Invalid SDAT INFO block."}
	if fat_bytes.size() < 12 or fat_bytes.slice(0, 4).get_string_from_ascii() != "FAT ":
		return {"ok": false, "error": "Invalid SDAT FAT block."}
	var wa_list_off := int(info_bytes.decode_u32(0x14))
	if wa_list_off < 8 or wa_list_off + 4 > info_bytes.size():
		return {"ok": false, "error": "Invalid SDAT INFO wavearc list offset."}
	var wa_count := int(info_bytes.decode_u32(wa_list_off))
	var fat_count := int(fat_bytes.decode_u32(8))
	var max_dex := mini(EXPECTED_CRY_COUNT, wa_count - 1)
	var spans := {}
	for dex in range(1, max_dex + 1):
		var ptr_pos := wa_list_off + 4 + dex * 4
		if ptr_pos + 4 > info_bytes.size():
			break
		var ent_off := int(info_bytes.decode_u32(ptr_pos))
		if ent_off == 0 or ent_off + 4 > info_bytes.size():
			continue
		var fid := int(info_bytes.decode_u32(ent_off)) & 0x00FFFFFF
		var fpos := 12 + fid * 16
		if fid >= fat_count or fpos + 8 > fat_bytes.size():
			continue
		var rel_off := int(fat_bytes.decode_u32(fpos))
		var fsz := int(fat_bytes.decode_u32(fpos + 4))
		if fsz >= 76 and rel_off + fsz <= sdat_size:
			spans[dex] = Vector2i(sdat_start + rel_off, fsz)
	return {"ok": true, "sdat_start": sdat_start, "sdat_size": sdat_size, "spans": spans}


static func parse_sdat_index_from_bytes(sdat_bytes: PackedByteArray) -> Dictionary:
	if sdat_bytes.size() < 0x30 or sdat_bytes.slice(0, 4).get_string_from_ascii() != "SDAT":
		return {"ok": false, "error": "Invalid SDAT header."}
	var info_off := int(sdat_bytes.decode_u32(0x18))
	var fat_off := int(sdat_bytes.decode_u32(0x20))
	if info_off < 0x20 or info_off + 8 > sdat_bytes.size() or fat_off < 0x20 or fat_off + 12 > sdat_bytes.size():
		return {"ok": false, "error": "Truncated SDAT INFO/FAT offsets."}
	var info_sz := int(sdat_bytes.decode_u32(info_off + 4))
	var fat_sz := int(sdat_bytes.decode_u32(fat_off + 4))
	if info_off + info_sz > sdat_bytes.size() or fat_off + fat_sz > sdat_bytes.size():
		return {"ok": false, "error": "Truncated SDAT INFO/FAT block sizes."}
	return _parse_info_and_fat(
		sdat_bytes.slice(info_off, info_off + info_sz),
		sdat_bytes.slice(fat_off, fat_off + fat_sz),
		0,
		sdat_bytes.size()
	)


static func parse_sdat_index_from_file(fh: FileAccess, sdat_start: int, sdat_size: int) -> Dictionary:
	if fh == null or sdat_size < 0x30:
		return {"ok": false, "error": "Invalid SDAT file span."}
	fh.seek(sdat_start)
	var hdr := fh.get_buffer(0x30)
	if hdr.size() < 0x30 or hdr.slice(0, 4).get_string_from_ascii() != "SDAT":
		return {"ok": false, "error": "Invalid SDAT magic."}
	var info_off := int(hdr.decode_u32(0x18))
	var fat_off := int(hdr.decode_u32(0x20))
	if info_off < 0x20 or info_off + 8 > sdat_size or fat_off < 0x20 or fat_off + 12 > sdat_size:
		return {"ok": false, "error": "Invalid SDAT INFO/FAT offsets."}
	fh.seek(sdat_start + info_off)
	var ih := fh.get_buffer(8)
	var info_sz := int(ih.decode_u32(4)) if ih.size() == 8 else 0
	if info_sz < 0x20 or info_off + info_sz > sdat_size:
		return {"ok": false, "error": "Invalid SDAT INFO size."}
	fh.seek(sdat_start + info_off)
	var info_bytes := fh.get_buffer(info_sz)
	fh.seek(sdat_start + fat_off)
	var fh_b := fh.get_buffer(8)
	var fat_sz := int(fh_b.decode_u32(4)) if fh_b.size() == 8 else 0
	if fat_sz < 12 or fat_off + fat_sz > sdat_size:
		return {"ok": false, "error": "Invalid SDAT FAT size."}
	fh.seek(sdat_start + fat_off)
	var fat_bytes := fh.get_buffer(fat_sz)
	return _parse_info_and_fat(info_bytes, fat_bytes, sdat_start, sdat_size)


static func decode_swar_to_wav(swar_bytes: PackedByteArray, out_wav_path: String) -> Dictionary:
	if swar_bytes.size() < 76:
		return {"ok": false, "error": "Truncated SWAR archive."}
	if swar_bytes.slice(0, 4).get_string_from_ascii() != "SWAR" or swar_bytes.slice(16, 20).get_string_from_ascii() != "DATA":
		return {"ok": false, "error": "Invalid SWAR/DATA header."}
	var n_samples := int(swar_bytes.decode_u32(56))
	if n_samples < 1:
		return {"ok": false, "error": "SWAR has zero samples."}
	var wav0_off := int(swar_bytes.decode_u32(60))
	if wav0_off < 64 or wav0_off + 12 > swar_bytes.size():
		return {"ok": false, "error": "Invalid SWAR sample offset."}

	var wave_type := int(swar_bytes[wav0_off])
	var sample_rate := int(swar_bytes.decode_u16(wav0_off + 2))
	var loop_words := int(swar_bytes.decode_u16(wav0_off + 6))
	var non_loop_words := int(swar_bytes.decode_u32(wav0_off + 8))
	if sample_rate <= 0:
		return {"ok": false, "error": "Invalid SWAV sample rate."}

	var pcm_off := wav0_off + 12
	var avail_bytes := swar_bytes.size() - pcm_off
	var declared_bytes := (loop_words + non_loop_words) * 4
	var raw_len := mini(avail_bytes, declared_bytes) if declared_bytes > 0 else avail_bytes
	if raw_len <= 0:
		return {"ok": false, "error": "Empty SWAV PCM payload."}

	var sample_count := 0
	var data_size := 0
	var wav := PackedByteArray()
	var peak_abs := 0
	var sum_sq := 0.0

	if wave_type == 0:
		_ensure_pcm8_luts()
		sample_count = raw_len
		data_size = sample_count * 2
		wav.resize(44 + data_size)
		wav.fill(0)
		var abs_lut := _pcm8_abs_lut
		var sq_lut := _pcm8_sq_lut
		var wpos := 44
		for i in range(sample_count):
			var b := int(swar_bytes[pcm_off + i])
			wav[wpos + 1] = b
			if b == 128:
				wav[wpos] = 2 # clamp -32768 -> -32766 (0x8002 LE) for strict zero-clip (< 32767)
			wpos += 2
			var av := int(abs_lut[b])
			if av > peak_abs:
				peak_abs = av
			sum_sq += float(sq_lut[b])
	elif wave_type == 1:
		sample_count = raw_len / 2
		data_size = sample_count * 2
		wav.resize(44 + data_size)
		var wpos := 44
		for i in range(sample_count):
			var sv := clampi(int(swar_bytes.decode_s16(pcm_off + i * 2)), -32766, 32766)
			wav.encode_s16(wpos, sv)
			wpos += 2
			var av := absi(sv)
			if av > peak_abs:
				peak_abs = av
			var fv := float(sv) / 32768.0
			sum_sq += fv * fv
	else:
		return {"ok": false, "error": "Unsupported SWAV waveType %d." % wave_type}

	# Canonical 44-byte RIFF WAVE header (PCM16 mono)
	var h_riff := "RIFF".to_ascii_buffer(); var h_wave := "WAVE".to_ascii_buffer()
	var h_fmt := "fmt ".to_ascii_buffer(); var h_data := "data".to_ascii_buffer()
	for k in range(4):
		wav[k] = h_riff[k]; wav[8 + k] = h_wave[k]; wav[12 + k] = h_fmt[k]; wav[36 + k] = h_data[k]
	wav.encode_u32(4, 36 + data_size)
	wav.encode_u32(16, 16)
	wav.encode_u16(20, 1)
	wav.encode_u16(22, 1)
	wav.encode_u32(24, sample_rate)
	wav.encode_u32(28, sample_rate * 2)
	wav.encode_u16(32, 2)
	wav.encode_u16(34, 16)
	wav.encode_u32(40, data_size)

	var dir_p := out_wav_path.get_base_dir()
	if not dir_p.is_empty() and not DirAccess.dir_exists_absolute(dir_p):
		DirAccess.make_dir_recursive_absolute(dir_p)
	var fh := FileAccess.open(out_wav_path, FileAccess.WRITE)
	if fh == null:
		return {"ok": false, "error": "Cannot write cry WAV file."}
	fh.store_buffer(wav)
	fh.close()

	return {
		"ok": true, "wave_type": wave_type, "sample_rate": sample_rate,
		"sample_count": sample_count, "duration_sec": float(sample_count) / float(sample_rate),
		"peak_abs": peak_abs, "rms": sqrt(sum_sq / float(maxi(1, sample_count))),
		"clipped": peak_abs >= 32767, "wav_bytes": wav.size(),
	}


static func extract_cry_from_file(fh: FileAccess, index: Dictionary, dex: int, cries_dir: String) -> Dictionary:
	var spans: Dictionary = index.get("spans", {}) as Dictionary
	if not spans.has(dex):
		return {"ok": false, "error": "Cry #%d not found in SDAT index." % dex}
	var span: Vector2i = spans[dex]
	fh.seek(span.x)
	var swar := fh.get_buffer(span.y)
	return decode_swar_to_wav(swar, cries_dir.path_join("%d.wav" % dex))


static func extract_cries_from_bytes(sdat_bytes: PackedByteArray, dex_ids: Array, staging_dir: String) -> Dictionary:
	var idx := parse_sdat_index_from_bytes(sdat_bytes)
	if not bool(idx.get("ok", false)):
		return idx
	var spans: Dictionary = idx.get("spans", {}) as Dictionary
	var cries_dir := staging_dir.path_join("audio/cries")
	DirAccess.make_dir_recursive_absolute(cries_dir)
	var decoded := 0
	var clipped := 0
	var meta := {}
	for dv in dex_ids:
		var dex := int(dv)
		if not spans.has(dex):
			return {"ok": false, "error": "Missing dex #%d in SDAT buffer." % dex}
		var sp: Vector2i = spans[dex]
		var res := decode_swar_to_wav(sdat_bytes.slice(sp.x, sp.x + sp.y), cries_dir.path_join("%d.wav" % dex))
		if not bool(res.get("ok", false)):
			return res
		decoded += 1
		if bool(res.get("clipped", false)):
			clipped += 1
		meta[str(dex)] = res
	return {"ok": true, "cries_decoded": decoded, "clipped_count": clipped, "cries": meta}


static func extract_all_cries_from_rom(fh: FileAccess, hdr: Dictionary, fat: Array[Vector2i], staging_dir: String) -> Dictionary:
	var sdat_fid := NdsFsRef.resolve_sdat_id(fh, hdr, fat)
	if sdat_fid < 0 or sdat_fid >= fat.size():
		return {"ok": false, "error": "Could not locate /wb_sound_data.sdat in DS ROM."}
	var s_span := fat[sdat_fid]
	var idx := parse_sdat_index_from_file(fh, s_span.x, s_span.y - s_span.x)
	if not bool(idx.get("ok", false)):
		return idx
	var spans: Dictionary = idx.get("spans", {}) as Dictionary
	if spans.size() < EXPECTED_CRY_COUNT:
		return {"ok": false, "error": "SDAT cry index incomplete (%d/%d)." % [spans.size(), EXPECTED_CRY_COUNT]}
	var cries_dir := staging_dir.path_join("audio/cries")
	DirAccess.make_dir_recursive_absolute(cries_dir)
	var decoded := 0
	var clipped := 0
	for dex in range(1, EXPECTED_CRY_COUNT + 1):
		var res := extract_cry_from_file(fh, idx, dex, cries_dir)
		if not bool(res.get("ok", false)):
			return {"ok": false, "error": "Cry #%d decode failed: %s" % [dex, str(res.get("error", ""))]}
		decoded += 1
		if bool(res.get("clipped", false)):
			clipped += 1
	return {"ok": true, "cries_decoded": decoded, "clipped_count": clipped}
