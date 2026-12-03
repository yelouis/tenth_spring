class_name GbaM4aRenderer
extends RefCounted

## Pure-GDScript offline renderer for GBA M4A/Sappy music and sound effects (Item 130a).
## Renders Emerald BPEE songs into canonical 16-bit PCM RIFF WAVE files at import time
## and loads cached WAVs into AudioStreamWAV with exact loop metadata.

const AUDIO_MAP_PATH := "res://config/emerald_audio_map.json"
const DEFAULT_SONG_TABLE_OFFSET := 7031280 # 0x6B49F0 in BPEE
const DEFAULT_SAMPLE_RATE := 22050
const DEFAULT_CHANNELS := 2
const DEFAULT_TARGET_PEAK := 0.90
const GBA_FRAME_HZ := 59.7275
const CGB_GAIN_SCALE := 0.42
const ROM_ADDR_BASE := 0x08000000
const EXPECTED_BGM_COUNT := 2
const REQUIRED_BGM_KEYS := ["wild_battle", "wild_victory"]
const REQUIRED_BGM_FILES := ["wild_battle.wav", "wild_victory.wav"]
const EXPECTED_SFX_COUNT := 22
const REQUIRED_SFX_KEYS := [
	"menu_select", "hit_not_effective", "hit_normal", "hit_super_effective",
	"ball_throw", "ball_open", "ball_absorb",
	"ball_bounce_1", "ball_bounce_2", "ball_bounce_3", "ball_bounce_4",
	"ball_shake", "ball_click", "faint", "flee",
	"exp_tick", "exp_max", "level_up", "caught_fanfare",
	"stat_up", "stat_down", "use_item",
]
const REQUIRED_SFX_FILES := [
	"menu_select.wav", "hit_not_effective.wav", "hit_normal.wav", "hit_super_effective.wav",
	"ball_throw.wav", "ball_open.wav", "ball_absorb.wav",
	"ball_bounce_1.wav", "ball_bounce_2.wav", "ball_bounce_3.wav", "ball_bounce_4.wav",
	"ball_shake.wav", "ball_click.wav", "faint.wav", "flee.wav",
	"exp_tick.wav", "exp_max.wav", "level_up.wav", "caught_fanfare.wav",
	"stat_up.wav", "stat_down.wav", "use_item.wav",
]

const CLOCK_TABLE: Array[int] = [
	0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
	16, 17, 18, 19, 20, 21, 22, 23, 24, 28, 30, 32, 36, 40, 42, 44,
	48, 52, 54, 56, 60, 64, 66, 68, 72, 76, 78, 80, 84, 88, 90, 92, 96,
]
const DUTY_RATIOS: Array[float] = [0.125, 0.25, 0.5, 0.75]

const EV_VOICE := 1
const EV_VOL := 2
const EV_PAN := 3
const EV_BEND := 4
const EV_BENDR := 5
const EV_KEYSH := 6
const EV_LFOS := 7
const EV_LFODL := 8
const EV_MOD := 9
const EV_MODT := 10
const EV_TUNE := 11
const EV_XCMD := 12
const EV_NOTE := 13
const EV_EOT := 14

const ENV_ATTACK := 0
const ENV_DECAY := 1
const ENV_SUSTAIN := 2
const ENV_RELEASE := 3
const ENV_ECHO := 4
const ENV_DEAD := 5


class _RomView extends RefCounted:
	var _bytes: PackedByteArray
	var _rom: Variant = null
	var _total_size: int = 0
	var _pg_off: int = -1
	var _pg_buf: PackedByteArray = PackedByteArray()

	func init_bytes(buf: PackedByteArray) -> void:
		_bytes = buf
		_rom = null
		_total_size = buf.size()

	func init_rom(rom: Variant) -> void:
		_rom = rom
		_bytes = PackedByteArray()
		_total_size = int(rom.file_size)

	func ptr_to_off(ptr: int) -> int:
		if ptr >= ROM_ADDR_BASE and ptr < ROM_ADDR_BASE + _total_size:
			return ptr - ROM_ADDR_BASE
		if ptr >= 0 and ptr < _total_size:
			return ptr
		return -1

	func _ensure_page(off: int, need: int) -> bool:
		if off < 0 or off + need > _total_size:
			return false
		if _rom == null:
			return true
		if _pg_off >= 0 and off >= _pg_off and off + need <= _pg_off + _pg_buf.size():
			return true
		_pg_off = off
		var take := mini(4096, _total_size - off)
		_pg_buf = _rom.read_bytes(off, take)
		return _pg_buf.size() >= need

	func u8(off: int) -> int:
		if not _ensure_page(off, 1):
			return -1
		return int(_bytes[off]) if _rom == null else int(_pg_buf[off - _pg_off])

	func u16(off: int) -> int:
		if not _ensure_page(off, 2):
			return -1
		if _rom == null:
			return int(_bytes[off]) | (int(_bytes[off + 1]) << 8)
		var i := off - _pg_off
		return int(_pg_buf[i]) | (int(_pg_buf[i + 1]) << 8)

	func u32(off: int) -> int:
		if not _ensure_page(off, 4):
			return -1
		if _rom == null:
			return int(_bytes[off]) | (int(_bytes[off + 1]) << 8) | (int(_bytes[off + 2]) << 16) | (int(_bytes[off + 3]) << 24)
		var i := off - _pg_off
		return int(_pg_buf[i]) | (int(_pg_buf[i + 1]) << 8) | (int(_pg_buf[i + 2]) << 16) | (int(_pg_buf[i + 3]) << 24)

	func read_slice(off: int, length: int) -> PackedByteArray:
		if off < 0 or length <= 0 or off + length > _total_size:
			return PackedByteArray()
		if _rom == null:
			return _bytes.slice(off, off + length)
		return _rom.read_bytes(off, length)


class _TrackState extends RefCounted:
	var voice: int = 0
	var vol: int = 100
	var pan: int = 64
	var bend: int = 64
	var bendr: int = 2
	var keysh: int = 0
	var lfos: int = 22
	var lfodl: int = 0
	var mod: int = 0
	var modt: int = 0
	var tune: int = 64
	var echo_vol: int = 0
	var echo_len: int = 0


class _Voice extends RefCounted:
	var track_idx: int = 0
	var kind: int = 0 # 0=DS, 1=SQ, 2=WAVE, 3=NOISE
	var is_fixed: bool = false
	var is_drum: bool = false
	var is_tied: bool = false
	var midi_key: int = 60
	var base_key: int = 60
	var velocity: int = 100
	var pan_override: int = -1
	var gate_end_sample: int = -1
	var wave_freq_raw: int = 0
	var pcm: PackedFloat32Array = PackedFloat32Array()
	var loop_start: float = 0.0
	var loop_end: float = 0.0
	var loop_len: float = 0.0
	var duty: float = 0.5
	var wave32: PackedFloat32Array = PackedFloat32Array()
	var lfsr: int = 0x7FFF
	var lfsr_7bit: bool = false
	var noise_out: float = 1.0
	var phase: float = 0.0
	var lfo_phase: float = 0.0
	var lfo_delay_left: float = 0.0
	var atk: int = 255
	var dec: int = 0
	var sus: int = 255
	var rel: int = 0
	var env_state: int = ENV_ATTACK
	var env_val: float = 0.0
	var echo_left: float = 0.0
	var echo_level: float = 0.0


static func load_audio_map_config() -> Dictionary:
	if not FileAccess.file_exists(AUDIO_MAP_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(AUDIO_MAP_PATH))
	return parsed if parsed is Dictionary else {}


static func compute_ds_pitch_ratio(
	wave_freq_raw: int,
	midi_key: int,
	base_key: int,
	keyshift: int,
	bend_semi: float,
	sample_rate: int,
	is_fixed: bool
) -> float:
	var native_hz := float(wave_freq_raw) / 1024.0
	if sample_rate <= 0 or native_hz <= 0.0:
		return 0.0
	if is_fixed:
		return native_hz / float(sample_rate)
	var semi := float(midi_key + keyshift - base_key) + bend_semi
	return (native_hz * pow(2.0, semi / 12.0)) / float(sample_rate)


static func compute_cgb_noise_hz(midi_key: int) -> float:
	var k := clampi(midi_key, 0, 79)
	# GBA NR43 polynomial counter spans ~64 Hz at low notes up to 524288 Hz at note 79.
	var oct_down := float(79 - k) / 4.5
	return clampf(524288.0 / pow(2.0, oct_down), 64.0, 524288.0)


static func _tick_to_sample_f(tick: int, tempo_map: Array, sample_rate: int) -> float:
	if tick <= 0:
		return 0.0
	var sr := float(sample_rate)
	var acc := 0.0
	var prev_tick := 0
	var cur_bpm := 150.0
	for seg_v in tempo_map:
		var seg: Array = seg_v
		var t := int(seg[0])
		var bpm := float(seg[1])
		if t >= tick:
			break
		if t > prev_tick:
			acc += float(t - prev_tick) * (sr / (cur_bpm * 0.4))
			prev_tick = t
		cur_bpm = bpm
	if tick > prev_tick:
		acc += float(tick - prev_tick) * (sr / (cur_bpm * 0.4))
	return acc


static func _parse_track(view: _RomView, start_off: int, track_idx: int) -> Dictionary:
	var pos := start_off
	var tick := 0
	var run_cmd := 0
	var run_key := 60
	var run_vel := 100
	var stack: Array[int] = []
	var addr_to_tick: Dictionary = {}
	var rept_counts: Dictionary = {}
	var events: Array = []
	var tempos: Array = []
	var loop_start_tick := -1
	var loop_end_tick := -1
	var steps := 0

	while steps < 400000:
		steps += 1
		if stack.is_empty() and not addr_to_tick.has(pos):
			addr_to_tick[pos] = tick
		var b := view.u8(pos)
		if b < 0:
			break
		pos += 1
		var cmd := b
		if b < 0x80:
			pos -= 1
			cmd = run_cmd
		elif b >= 0xBD:
			run_cmd = b

		if cmd >= 0x80 and cmd <= 0xB0:
			tick += CLOCK_TABLE[cmd - 0x80]
		elif cmd == 0xB1: # FINE
			break
		elif cmd == 0xB2: # GOTO
			var tgt := view.ptr_to_off(view.u32(pos))
			pos += 4
			if tgt < 0:
				break
			if stack.is_empty() and addr_to_tick.has(tgt):
				loop_start_tick = int(addr_to_tick[tgt])
				loop_end_tick = tick
				break
			pos = tgt
		elif cmd == 0xB3: # PATT
			var tgt := view.ptr_to_off(view.u32(pos))
			pos += 4
			if tgt < 0 or stack.size() >= 8:
				break
			stack.append(pos)
			pos = tgt
		elif cmd == 0xB4: # PEND (no-op fall-through at stack depth 0 for inline patterns)
			if not stack.is_empty():
				pos = stack.pop_back()
		elif cmd == 0xB5: # REPT
			var cnt := view.u8(pos); pos += 1
			var tgt := view.ptr_to_off(view.u32(pos)); pos += 4
			if tgt < 0:
				break
			if cnt == 0:
				if stack.is_empty() and addr_to_tick.has(tgt):
					loop_start_tick = int(addr_to_tick[tgt])
					loop_end_tick = tick
					break
				pos = tgt
			else:
				var rk := pos - 6
				var left := int(rept_counts.get(rk, cnt))
				if left > 1:
					rept_counts[rk] = left - 1
					pos = tgt
				else:
					rept_counts.erase(rk)
		elif cmd == 0xB9: # MEMACC
			pos += 3
		elif cmd == 0xBA: # PRIO
			pos += 1
		elif cmd == 0xBB: # TEMPO
			var tv := view.u8(pos); pos += 1
			if tv > 0:
				tempos.append([tick, float(tv * 2)])
		elif cmd == 0xBC: # KEYSH
			var kv := view.u8(pos); pos += 1
			var sk := kv - 256 if kv >= 128 else kv
			events.append([tick, track_idx, EV_KEYSH, sk, 0, 0])
		elif cmd == 0xBD:
			var v := view.u8(pos); pos += 1
			events.append([tick, track_idx, EV_VOICE, v, 0, 0])
		elif cmd == 0xBE:
			var v := view.u8(pos); pos += 1
			events.append([tick, track_idx, EV_VOL, v, 0, 0])
		elif cmd == 0xBF:
			var v := view.u8(pos); pos += 1
			events.append([tick, track_idx, EV_PAN, v, 0, 0])
		elif cmd == 0xC0:
			var v := view.u8(pos); pos += 1
			events.append([tick, track_idx, EV_BEND, v, 0, 0])
		elif cmd == 0xC1:
			var v := view.u8(pos); pos += 1
			events.append([tick, track_idx, EV_BENDR, v, 0, 0])
		elif cmd == 0xC2:
			var v := view.u8(pos); pos += 1
			events.append([tick, track_idx, EV_LFOS, v, 0, 0])
		elif cmd == 0xC3:
			var v := view.u8(pos); pos += 1
			events.append([tick, track_idx, EV_LFODL, v, 0, 0])
		elif cmd == 0xC4:
			var v := view.u8(pos); pos += 1
			events.append([tick, track_idx, EV_MOD, v, 0, 0])
		elif cmd == 0xC5:
			var v := view.u8(pos); pos += 1
			events.append([tick, track_idx, EV_MODT, v, 0, 0])
		elif cmd == 0xC8:
			var v := view.u8(pos); pos += 1
			events.append([tick, track_idx, EV_TUNE, v, 0, 0])
		elif cmd == 0xCD: # XCMD
			var sub := view.u8(pos); var val := view.u8(pos + 1); pos += 2
			events.append([tick, track_idx, EV_XCMD, sub, val, 0])
		elif cmd == 0xCE: # EOT
			var nb := view.u8(pos)
			if nb >= 0 and nb < 0x80:
				run_key = nb; pos += 1
			events.append([tick, track_idx, EV_EOT, run_key, 0, 0])
		elif cmd == 0xCF: # TIE
			var nb := view.u8(pos)
			if nb >= 0 and nb < 0x80:
				run_key = nb; pos += 1
				var vb := view.u8(pos)
				if vb >= 0 and vb < 0x80:
					run_vel = vb; pos += 1
			events.append([tick, track_idx, EV_NOTE, run_key, run_vel, -1])
		elif cmd >= 0xD0: # N01..N96
			var dur := CLOCK_TABLE[cmd - 0xCF]
			var nb := view.u8(pos)
			if nb >= 0 and nb < 0x80:
				run_key = nb; pos += 1
				var vb := view.u8(pos)
				if vb >= 0 and vb < 0x80:
					run_vel = vb; pos += 1
					var gb := view.u8(pos)
					if gb >= 0 and gb < 0x80:
						dur += gb; pos += 1
			events.append([tick, track_idx, EV_NOTE, run_key, run_vel, dur])
		else:
			break

	return {
		"events": events, "tempos": tempos, "end_tick": tick,
		"loop_start_tick": loop_start_tick, "loop_end_tick": loop_end_tick,
	}


static func _parse_song(view: _RomView, song_table_offset: int, song_id: int) -> Dictionary:
	var ent_off := song_table_offset + song_id * 8
	var hdr_ptr := view.u32(ent_off)
	var hdr_off := view.ptr_to_off(hdr_ptr)
	if hdr_off < 0:
		return {"ok": false, "error": "Invalid SongHeader pointer for song %d." % song_id}
	var tc := view.u8(hdr_off)
	if tc <= 0 or tc > 16:
		return {"ok": false, "error": "Invalid track count %d for song %d." % [tc, song_id]}
	var vg_off := view.ptr_to_off(view.u32(hdr_off + 4))
	if vg_off < 0:
		return {"ok": false, "error": "Invalid voicegroup pointer for song %d." % song_id}

	var parsed_tracks: Array = []
	var raw_tempos: Array = []
	var max_end_tick := 0
	var max_loop_end := -1
	var song_loop_start := -1

	for ti in range(tc):
		var tp := view.ptr_to_off(view.u32(hdr_off + 8 + ti * 4))
		if tp < 0:
			continue
		var tr := _parse_track(view, tp, ti)
		parsed_tracks.append(tr)
		for tm in (tr["tempos"] as Array):
			raw_tempos.append(tm)
		var et := int(tr["end_tick"])
		if et > max_end_tick:
			max_end_tick = et
		var le := int(tr["loop_end_tick"])
		var ls := int(tr["loop_start_tick"])
		if le > 0 and ls >= 0 and le > ls:
			if le > max_loop_end:
				max_loop_end = le
				song_loop_start = ls
			elif le == max_loop_end and (song_loop_start < 0 or ls < song_loop_start):
				song_loop_start = ls

	raw_tempos.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var tempo_map: Array = []
	for tm_v in raw_tempos:
		var tm: Array = tm_v
		if not tempo_map.is_empty() and int((tempo_map[tempo_map.size() - 1] as Array)[0]) == int(tm[0]):
			tempo_map[tempo_map.size() - 1] = tm
		else:
			tempo_map.append(tm)
	if tempo_map.is_empty() or int((tempo_map[0] as Array)[0]) > 0:
		tempo_map.push_front([0, 150.0])

	var loop_enabled := (max_loop_end > 0 and song_loop_start >= 0)
	var total_ticks := max_loop_end if loop_enabled else max_end_tick
	if total_ticks <= 0:
		return {"ok": false, "error": "Song %d has zero tick duration." % song_id}

	# Merge track events; repeat shorter-looping tracks if needed up to total_ticks
	var all_events: Array = []
	for tr_v in parsed_tracks:
		var tr: Dictionary = tr_v
		var evs: Array = tr["events"]
		for ev in evs:
			if int((ev as Array)[0]) < total_ticks or not loop_enabled:
				all_events.append(ev)
		var ls := int(tr["loop_start_tick"])
		var le := int(tr["loop_end_tick"])
		if loop_enabled and ls >= 0 and le > ls and le < total_ticks:
			var loop_len := le - ls
			var loop_slice: Array = []
			for ev in evs:
				var et := int((ev as Array)[0])
				if et >= ls and et < le:
					loop_slice.append(ev)
			var base_t := le
			while base_t < total_ticks and not loop_slice.is_empty():
				for ev in loop_slice:
					var nt := base_t + (int((ev as Array)[0]) - ls)
					if nt < total_ticks:
						var dup := (ev as Array).duplicate()
						dup[0] = nt
						all_events.append(dup)
				base_t += loop_len

	return {
		"ok": true, "track_count": tc, "vg_off": vg_off,
		"tempo_map": tempo_map, "events": all_events,
		"loop_enabled": loop_enabled, "loop_start_tick": song_loop_start if loop_enabled else 0,
		"loop_end_tick": total_ticks, "total_ticks": total_ticks,
	}


static func _load_wave_pcm(view: _RomView, wav_off: int, cache: Dictionary) -> Dictionary:
	if cache.has(wav_off):
		return cache[wav_off]
	var status := view.u16(wav_off + 2)
	var freq := view.u32(wav_off + 4)
	var loop_start := view.u32(wav_off + 8)
	var sz := view.u32(wav_off + 12)
	if sz <= 0 or sz > 1048576:
		return {}
	var raw := view.read_slice(wav_off + 16, sz)
	if raw.size() < sz:
		return {}
	var pcm := PackedFloat32Array()
	pcm.resize(sz)
	for i in range(sz):
		var b := int(raw[i])
		pcm[i] = float(b - 256 if b >= 128 else b) / 128.0
	var looped := (status & 0x4000) != 0 and loop_start < sz
	var entry := {
		"pcm": pcm, "freq": freq, "looped": looped,
		"loop_start": float(loop_start), "loop_end": float(sz),
		"loop_len": float(sz - loop_start) if looped else 0.0,
	}
	cache[wav_off] = entry
	return entry


static func _load_cgb_wave32(view: _RomView, wav_off: int, cache: Dictionary) -> PackedFloat32Array:
	if cache.has(wav_off):
		return cache[wav_off]
	var raw := view.read_slice(wav_off, 16)
	var out := PackedFloat32Array()
	out.resize(32)
	if raw.size() < 16:
		out.fill(0.0)
		return out
	for i in range(16):
		var b := int(raw[i])
		out[i * 2] = (float((b >> 4) & 0x0F) - 7.5) / 7.5
		out[i * 2 + 1] = (float(b & 0x0F) - 7.5) / 7.5
	cache[wav_off] = out
	return out


static func _spawn_voice(
	view: _RomView,
	vg_off: int,
	ts: _TrackState,
	track_idx: int,
	midi_key: int,
	vel: int,
	gate_end_sample: int,
	is_tied: bool,
	wave_cache: Dictionary,
	cgb_wave_cache: Dictionary
) -> _Voice:
	var tone_off := vg_off + ts.voice * 12
	var t := view.u8(tone_off)
	if t < 0:
		return null
	var is_drum := false
	if t == 0x40: # KeySplit
		var sub_vg := view.ptr_to_off(view.u32(tone_off + 4))
		var ktab := view.ptr_to_off(view.u32(tone_off + 8))
		if sub_vg < 0 or ktab < 0:
			return null
		var sv := view.u8(ktab + clampi(midi_key + ts.keysh, 0, 127))
		if sv < 0:
			return null
		tone_off = sub_vg + sv * 12
		t = view.u8(tone_off)
	elif t == 0x80: # DrumKit
		var sub_vg := view.ptr_to_off(view.u32(tone_off + 4))
		if sub_vg < 0:
			return null
		tone_off = sub_vg + clampi(midi_key, 0, 127) * 12
		t = view.u8(tone_off)
		is_drum = true

	var base_key := view.u8(tone_off + 1)
	var length_byte := view.u8(tone_off + 2)
	var pan_sweep := view.u8(tone_off + 3)
	var wav_val := view.u32(tone_off + 4)
	var atk := view.u8(tone_off + 8)
	var dec := view.u8(tone_off + 9)
	var sus := view.u8(tone_off + 10)
	var rel := view.u8(tone_off + 11)
	if base_key < 0 or atk < 0:
		return null

	var v := _Voice.new()
	v.track_idx = track_idx
	v.is_drum = is_drum
	v.is_tied = is_tied
	v.midi_key = midi_key
	v.base_key = base_key
	v.velocity = clampi(vel, 0, 127)
	v.pan_override = (pan_sweep & 0x7F) if (pan_sweep & 0x80) != 0 else -1
	v.gate_end_sample = gate_end_sample
	v.lfo_delay_left = float(ts.lfodl)
	v.atk = atk; v.dec = dec; v.sus = sus; v.rel = rel

	var base_type := t & 0x07
	if t == 0x00 or t == 0x08: # DirectSound pitched / fixed
		var woff := view.ptr_to_off(wav_val)
		if woff < 0:
			return null
		var winfo := _load_wave_pcm(view, woff, wave_cache)
		if winfo.is_empty():
			return null
		v.kind = 0
		v.is_fixed = (t == 0x08)
		v.wave_freq_raw = int(winfo["freq"])
		v.pcm = winfo["pcm"]
		v.loop_start = float(winfo["loop_start"])
		v.loop_end = float(winfo["loop_end"])
		v.loop_len = float(winfo["loop_len"])
		v.env_val = float(atk)
		if v.env_val >= 255.0:
			v.env_val = 255.0
			v.env_state = ENV_DECAY
		else:
			v.env_state = ENV_ATTACK
		return v
	elif base_type == 1 or base_type == 2: # CGB Square 1 / 2
		v.kind = 1
		v.duty = DUTY_RATIOS[wav_val & 3]
	elif base_type == 3: # CGB Programmable Wave
		var woff := view.ptr_to_off(wav_val)
		if woff < 0:
			return null
		v.kind = 2
		v.wave32 = _load_cgb_wave32(view, woff, cgb_wave_cache)
	elif base_type == 4: # CGB Noise
		v.kind = 3
		v.lfsr_7bit = (wav_val != 0)
		v.lfsr = 0x7F if v.lfsr_7bit else 0x7FFF
	else:
		return null

	# CGB envelope init (0..15 scale)
	v.atk = atk & 7; v.dec = dec & 7; v.sus = sus & 15; v.rel = rel & 7
	if v.atk == 0:
		v.env_val = 15.0
		v.env_state = ENV_DECAY
	else:
		v.env_val = 0.0
		v.env_state = ENV_ATTACK
	if length_byte > 0 and v.gate_end_sample >= 0:
		# CGB length counter caps duration cleanly when shorter than gate
		pass
	return v


static func _step_voice_env(v: _Voice, dt_frames: float, ts: _TrackState) -> void:
	if v.env_state == ENV_DEAD:
		return
	if v.kind == 0: # DirectSound 0..255
		if v.env_state == ENV_ATTACK:
			v.env_val += float(v.atk) * dt_frames
			if v.env_val >= 255.0:
				v.env_val = 255.0
				v.env_state = ENV_DECAY
		elif v.env_state == ENV_DECAY:
			if v.dec == 0:
				v.env_val = float(v.sus)
				v.env_state = ENV_SUSTAIN
			else:
				v.env_val *= pow(float(v.dec) / 256.0, dt_frames)
				if v.env_val <= float(v.sus):
					v.env_val = float(v.sus)
					v.env_state = ENV_SUSTAIN
			if v.env_state == ENV_SUSTAIN and v.sus == 0 and v.env_val < 0.5:
				v.env_state = ENV_DEAD
		elif v.env_state == ENV_RELEASE:
			if v.rel == 0:
				v.env_val = 0.0
			else:
				v.env_val *= pow(float(v.rel) / 256.0, dt_frames)
			if ts.echo_vol > 0 and ts.echo_len > 0 and v.env_val <= float(ts.echo_vol):
				v.env_val = float(ts.echo_vol)
				v.echo_level = v.env_val
				v.echo_left = float(ts.echo_len)
				v.env_state = ENV_ECHO
			elif v.env_val < 1.0:
				v.env_val = 0.0
				v.env_state = ENV_DEAD
		elif v.env_state == ENV_ECHO:
			v.echo_left -= dt_frames
			if v.echo_left <= 0.0:
				v.env_val = 0.0
				v.env_state = ENV_DEAD
	else: # CGB 0..15
		var cgb_step := dt_frames * (64.0 / GBA_FRAME_HZ)
		if v.env_state == ENV_ATTACK:
			if v.atk == 0:
				v.env_val = 15.0
				v.env_state = ENV_DECAY
			else:
				v.env_val += cgb_step / float(v.atk)
				if v.env_val >= 15.0:
					v.env_val = 15.0
					v.env_state = ENV_DECAY
		elif v.env_state == ENV_DECAY:
			if v.dec == 0:
				v.env_val = float(v.sus)
				v.env_state = ENV_SUSTAIN
			else:
				v.env_val -= cgb_step / float(v.dec)
				if v.env_val <= float(v.sus):
					v.env_val = float(v.sus)
					v.env_state = ENV_SUSTAIN
			if v.env_state == ENV_SUSTAIN and v.sus == 0 and v.env_val <= 0.05:
				v.env_state = ENV_DEAD
		elif v.env_state == ENV_RELEASE:
			if v.rel == 0:
				v.env_val = 0.0
				v.env_state = ENV_DEAD
			else:
				v.env_val -= cgb_step / float(v.rel)
				if v.env_val <= 0.05:
					v.env_val = 0.0
					v.env_state = ENV_DEAD


static func _mix_voice_segment(
	v: _Voice,
	mix_l: PackedFloat32Array,
	mix_r: PackedFloat32Array,
	seg_start: int,
	seg_end: int,
	gl: float,
	gr: float,
	inc: float
) -> void:
	if inc <= 0.0 or (gl == 0.0 and gr == 0.0):
		return
	var i := seg_start
	var phase := v.phase
	if v.kind == 0: # DirectSound
		var pcm := v.pcm
		var loop_end := v.loop_end
		var loop_len := v.loop_len
		if loop_len > 0.0:
			var loop_start := v.loop_start
			while i < seg_end:
				if phase >= loop_end:
					phase -= loop_len
					if phase >= loop_end:
						phase = loop_start + fmod(phase - loop_start, loop_len)
				var steps := mini(seg_end - i, maxi(1, int((loop_end - phase) / inc)))
				var sub_end := i + steps
				while i < sub_end:
					var sv: float = pcm[int(phase)]
					mix_l[i] += sv * gl
					mix_r[i] += sv * gr
					phase += inc
					i += 1
		else:
			if phase >= loop_end:
				v.env_state = ENV_DEAD
				return
			var steps := mini(seg_end - i, maxi(1, int((loop_end - phase) / inc)))
			var sub_end := i + steps
			var max_idx := pcm.size() - 1
			while i < sub_end:
				var idx := int(phase)
				if idx > max_idx:
					v.env_state = ENV_DEAD
					break
				var sv: float = pcm[idx]
				mix_l[i] += sv * gl
				mix_r[i] += sv * gr
				phase += inc
				i += 1
			if phase >= loop_end:
				v.env_state = ENV_DEAD
	elif v.kind == 1: # CGB Square (plateau-split zero-branch fill)
		var duty := v.duty
		while i < seg_end:
			if phase >= 1.0:
				phase -= floor(phase)
			var high := phase < duty
			var target := duty if high else 1.0
			var steps := mini(seg_end - i, maxi(1, int((target - phase) / inc)))
			var vl := gl if high else -gl
			var vr := gr if high else -gr
			var sub_end := i + steps
			while i < sub_end:
				mix_l[i] += vl
				mix_r[i] += vr
				i += 1
			phase += float(steps) * inc
	elif v.kind == 2: # CGB Programmable Wave (32-sample table)
		var w32 := v.wave32
		while i < seg_end:
			if phase >= 32.0:
				phase -= floor(phase / 32.0) * 32.0
			var steps := mini(seg_end - i, maxi(1, int((32.0 - phase) / inc)))
			var sub_end := i + steps
			while i < sub_end:
				var sv: float = w32[int(phase) & 31]
				mix_l[i] += sv * gl
				mix_r[i] += sv * gr
				phase += inc
				i += 1
	else: # CGB Noise (LFSR)
		var lfsr := v.lfsr
		var is7 := v.lfsr_7bit
		var nout := v.noise_out
		while i < seg_end:
			if phase >= 1.0:
				var ticks := mini(32, int(phase))
				phase -= floor(phase)
				for _t in range(ticks):
					var xbit := (lfsr & 1) ^ ((lfsr >> 1) & 1)
					lfsr = (lfsr >> 1) | (xbit << 14)
					if is7:
						lfsr = (lfsr & ~0x40) | (xbit << 6)
				nout = 1.0 if (lfsr & 1) == 0 else -1.0
			var steps := mini(seg_end - i, maxi(1, int((1.0 - phase) / inc)))
			var vl := nout * gl
			var vr := nout * gr
			var sub_end := i + steps
			while i < sub_end:
				mix_l[i] += vl
				mix_r[i] += vr
				i += 1
			phase += float(steps) * inc
		v.lfsr = lfsr
		v.noise_out = nout
	v.phase = phase


static func _write_pcm16_wav(
	out_wav_path: String,
	mix_l: PackedFloat32Array,
	mix_r: PackedFloat32Array,
	sample_rate: int,
	target_peak: float,
	gain_mult: float
) -> Dictionary:
	var n := mix_l.size()
	var raw_peak := 0.0
	for i in range(n):
		var al := absf(mix_l[i])
		var ar := absf(mix_r[i])
		if al > raw_peak: raw_peak = al
		if ar > raw_peak: raw_peak = ar

	var norm_gain := 1.0
	if raw_peak > 1e-6:
		norm_gain = target_peak / raw_peak
	var scale := norm_gain * gain_mult * 32767.0

	var data_size := n * 4 # stereo 16-bit
	var wav := PackedByteArray()
	wav.resize(44 + data_size)
	# Canonical 44-byte RIFF WAVE header
	var hdr_riff := "RIFF".to_ascii_buffer()
	var hdr_wave := "WAVE".to_ascii_buffer()
	var hdr_fmt := "fmt ".to_ascii_buffer()
	var hdr_data := "data".to_ascii_buffer()
	for k in range(4):
		wav[k] = hdr_riff[k]
		wav[8 + k] = hdr_wave[k]
		wav[12 + k] = hdr_fmt[k]
		wav[36 + k] = hdr_data[k]
	wav.encode_u32(4, 36 + data_size)
	wav.encode_u32(16, 16) # fmt chunk size
	wav.encode_u16(20, 1)  # PCM
	wav.encode_u16(22, 2)  # stereo
	wav.encode_u32(24, sample_rate)
	wav.encode_u32(28, sample_rate * 4) # byte rate
	wav.encode_u16(32, 4)  # block align
	wav.encode_u16(34, 16) # bits per sample
	wav.encode_u32(40, data_size)

	var peak_abs := 0
	var sum_sq := 0.0
	var off := 44
	for i in range(n):
		var sl := clampi(int(round(mix_l[i] * scale)), -32768, 32767)
		var sr := clampi(int(round(mix_r[i] * scale)), -32768, 32767)
		wav.encode_s16(off, sl)
		wav.encode_s16(off + 2, sr)
		off += 4
		var al := absi(sl)
		var ar := absi(sr)
		if al > peak_abs: peak_abs = al
		if ar > peak_abs: peak_abs = ar
		var fl := float(sl) / 32768.0
		var fr := float(sr) / 32768.0
		sum_sq += fl * fl + fr * fr

	var dir_p := out_wav_path.get_base_dir()
	if not dir_p.is_empty() and not DirAccess.dir_exists_absolute(dir_p):
		DirAccess.make_dir_recursive_absolute(dir_p)
	var fh := FileAccess.open(out_wav_path, FileAccess.WRITE)
	if fh == null:
		return {"ok": false, "error": "Cannot write WAV file."}
	fh.store_buffer(wav)
	fh.close()

	var rms := sqrt(sum_sq / float(maxi(1, n * 2)))
	return {
		"ok": true, "peak_abs": peak_abs, "rms": rms,
		"clipped": peak_abs >= 32767, "wav_bytes": wav.size(),
	}


static func _render_song_view(
	view: _RomView,
	song_table_offset: int,
	song_id: int,
	out_wav_path: String,
	opts: Dictionary = {}
) -> Dictionary:
	var sample_rate := int(opts.get("sample_rate", DEFAULT_SAMPLE_RATE))
	var target_peak := clampf(float(opts.get("target_peak", DEFAULT_TARGET_PEAK)), 0.1, 0.92)
	var gain_mult := float(opts.get("gain_mult", 1.0))

	var song := _parse_song(view, song_table_offset, song_id)
	if not bool(song.get("ok", false)):
		return song

	var tempo_map: Array = song["tempo_map"]
	var loop_enabled: bool = bool(song["loop_enabled"])
	var loop_start_tick: int = int(song["loop_start_tick"])
	var loop_end_tick: int = int(song["loop_end_tick"])
	var total_ticks: int = int(song["total_ticks"])

	var loop_begin_sample := int(round(_tick_to_sample_f(loop_start_tick, tempo_map, sample_rate))) if loop_enabled else 0
	var loop_end_sample := int(round(_tick_to_sample_f(loop_end_tick, tempo_map, sample_rate)))
	var expected_duration_sec := _tick_to_sample_f(total_ticks, tempo_map, sample_rate) / float(sample_rate)
	var total_samples := loop_end_sample
	if total_samples <= 0:
		return {"ok": false, "error": "Zero rendered samples for song %d." % song_id}

	# Convert tick events to sample-indexed events and sort by sample (preserving order)
	var raw_events: Array = song["events"]
	var timed: Array = []
	timed.resize(raw_events.size())
	for idx in range(raw_events.size()):
		var ev: Array = raw_events[idx]
		var ev_sample := int(round(_tick_to_sample_f(int(ev[0]), tempo_map, sample_rate)))
		var gate_end := -1
		if int(ev[2]) == EV_NOTE and int(ev[5]) >= 0:
			gate_end = int(round(_tick_to_sample_f(int(ev[0]) + int(ev[5]), tempo_map, sample_rate)))
		timed[idx] = [ev_sample, idx, int(ev[1]), int(ev[2]), int(ev[3]), int(ev[4]), gate_end, int(ev[5]) < 0]
	timed.sort_custom(func(a: Array, b: Array) -> bool:
		return int(a[0]) < int(b[0]) if int(a[0]) != int(b[0]) else int(a[1]) < int(b[1])
	)

	var tc := int(song["track_count"])
	var vg_off := int(song["vg_off"])
	var tracks: Array[_TrackState] = []
	for _ti in range(tc):
		tracks.append(_TrackState.new())

	var mix_l := PackedFloat32Array(); mix_l.resize(total_samples); mix_l.fill(0.0)
	var mix_r := PackedFloat32Array(); mix_r.resize(total_samples); mix_r.fill(0.0)
	var wave_cache: Dictionary = {}
	var cgb_wave_cache: Dictionary = {}
	var voices: Array[_Voice] = []

	var frame_step := maxi(16, int(round(float(sample_rate) / GBA_FRAME_HZ)))
	var inv_frame_step := 1.0 / float(frame_step)
	var sr_f := float(sample_rate)
	var ev_cursor := 0
	var ev_count := timed.size()
	var cur := 0

	while cur < total_samples:
		while ev_cursor < ev_count and int((timed[ev_cursor] as Array)[0]) <= cur:
			var ev: Array = timed[ev_cursor]
			ev_cursor += 1
			var ti: int = int(ev[2])
			var ts: _TrackState = tracks[ti]
			var op: int = int(ev[3])
			var a: int = int(ev[4])
			var b: int = int(ev[5])
			match op:
				EV_VOICE: ts.voice = a
				EV_VOL: ts.vol = clampi(a, 0, 127)
				EV_PAN: ts.pan = clampi(a, 0, 127)
				EV_BEND: ts.bend = clampi(a, 0, 127)
				EV_BENDR: ts.bendr = a
				EV_KEYSH: ts.keysh = a
				EV_LFOS: ts.lfos = a
				EV_LFODL: ts.lfodl = a
				EV_MOD: ts.mod = a
				EV_MODT: ts.modt = a
				EV_TUNE: ts.tune = a
				EV_XCMD:
					if a == 8: ts.echo_vol = b
					elif a == 9: ts.echo_len = b
				EV_EOT:
					for v_it in voices:
						if v_it.track_idx == ti and v_it.is_tied and v_it.env_state < ENV_RELEASE and v_it.midi_key == a:
							v_it.env_state = ENV_RELEASE
							break
				EV_NOTE:
					var nv := _spawn_voice(view, vg_off, ts, ti, a, b, int(ev[6]), bool(ev[7]), wave_cache, cgb_wave_cache)
					if nv != null:
						if voices.size() >= 24:
							voices.pop_front()
						voices.append(nv)

		var next_ev := int((timed[ev_cursor] as Array)[0]) if ev_cursor < ev_count else total_samples
		var seg_end := mini(total_samples, mini(cur + frame_step, next_ev))
		if seg_end <= cur:
			seg_end = mini(total_samples, cur + 1)
		var seg_len := seg_end - cur
		var dt_frames := float(seg_len) * inv_frame_step

		var write_idx := 0
		for vi in range(voices.size()):
			var v: _Voice = voices[vi]
			var ts: _TrackState = tracks[v.track_idx]
			if v.gate_end_sample >= 0 and cur >= v.gate_end_sample and v.env_state < ENV_RELEASE:
				v.env_state = ENV_RELEASE

			var mod_semi := 0.0
			var mod_vol := 1.0
			if ts.mod > 0:
				if v.lfo_delay_left > 0.0:
					v.lfo_delay_left = maxf(0.0, v.lfo_delay_left - dt_frames)
				else:
					v.lfo_phase += (float(ts.lfos) / 256.0) * dt_frames
					var lfo_s := sin(v.lfo_phase * TAU)
					if ts.modt == 0:
						mod_semi = lfo_s * (float(ts.mod) / 32.0)
					elif ts.modt == 1:
						mod_vol = clampf(1.0 + lfo_s * (float(ts.mod) / 128.0), 0.1, 1.5)

			var env_norm := (v.env_val / 255.0) if v.kind == 0 else ((v.env_val / 15.0) * CGB_GAIN_SCALE)
			var gain := (float(ts.vol) / 127.0) * (float(v.velocity) / 127.0) * env_norm * mod_vol
			if gain > 0.0005 and v.env_state != ENV_DEAD:
				var pan_val := v.pan_override if v.pan_override >= 0 else ts.pan
				var pan_s := float(pan_val - 64)
				var gl := gain * ((64.0 - pan_s) / 128.0)
				var gr := gain * ((64.0 + pan_s) / 128.0)
				var bend_semi := ((float(ts.bend) - 64.0) / 64.0) * float(ts.bendr) + ((float(ts.tune) - 64.0) / 64.0) + mod_semi
				var inc := 0.0
				if v.kind == 0:
					if v.is_drum and not v.is_fixed:
						inc = compute_ds_pitch_ratio(v.wave_freq_raw, v.base_key, 60, 0, bend_semi, sample_rate, false)
					else:
						inc = compute_ds_pitch_ratio(v.wave_freq_raw, v.midi_key, v.base_key, ts.keysh, bend_semi, sample_rate, v.is_fixed)
				elif v.kind == 1:
					var hz := 440.0 * pow(2.0, (float(v.midi_key + ts.keysh) - 69.0 + bend_semi) / 12.0)
					inc = hz / sr_f
				elif v.kind == 2:
					var hz := 440.0 * pow(2.0, (float(v.midi_key + ts.keysh) - 69.0 + bend_semi) / 12.0)
					inc = (hz * 32.0) / sr_f
				else:
					inc = compute_cgb_noise_hz(v.midi_key + ts.keysh) / sr_f
				_mix_voice_segment(v, mix_l, mix_r, cur, seg_end, gl, gr, inc)

			_step_voice_env(v, dt_frames, ts)
			if v.env_state != ENV_DEAD:
				voices[write_idx] = v
				write_idx += 1
		voices.resize(write_idx)
		cur = seg_end

	var wres := _write_pcm16_wav(out_wav_path, mix_l, mix_r, sample_rate, target_peak, gain_mult)
	if not bool(wres.get("ok", false)):
		return wres

	return {
		"ok": true,
		"song_id": song_id,
		"sample_rate": sample_rate,
		"channels": DEFAULT_CHANNELS,
		"sample_count": total_samples,
		"duration_sec": float(total_samples) / sr_f,
		"expected_duration_sec": expected_duration_sec,
		"loop_enabled": loop_enabled,
		"loop_begin_sample": loop_begin_sample,
		"loop_end_sample": loop_end_sample,
		"loop_start_tick": loop_start_tick,
		"loop_end_tick": loop_end_tick,
		"peak_abs": int(wres["peak_abs"]),
		"rms": float(wres["rms"]),
		"clipped": bool(wres["clipped"]),
	}


static func render_song_from_bytes(
	rom_bytes: PackedByteArray,
	song_table_offset: int,
	song_id: int,
	out_wav_path: String,
	opts: Dictionary = {}
) -> Dictionary:
	var view := _RomView.new()
	view.init_bytes(rom_bytes)
	return _render_song_view(view, song_table_offset, song_id, out_wav_path, opts)


static func render_song_from_rom(
	rom: Variant,
	song_table_offset: int,
	song_id: int,
	out_wav_path: String,
	opts: Dictionary = {}
) -> Dictionary:
	if rom == null:
		return {"ok": false, "error": "Null GBA ROM handle."}
	var view := _RomView.new()
	view.init_rom(rom)
	return _render_song_view(view, song_table_offset, song_id, out_wav_path, opts)


static func render_bgm_key(rom: Variant, cfg: Dictionary, bgm_key: String, staging_dir: String) -> Dictionary:
	var bgm_map: Dictionary = cfg.get("bgm", {}) if cfg.get("bgm") is Dictionary else {}
	if not bgm_map.has(bgm_key):
		return {"ok": false, "error": "Unknown BGM key '%s'." % bgm_key}
	var song_table_off := int(cfg.get("song_table_offset", DEFAULT_SONG_TABLE_OFFSET))
	var sr := int(cfg.get("sample_rate", DEFAULT_SAMPLE_RATE))
	var tp := float(cfg.get("target_peak", DEFAULT_TARGET_PEAK))
	var rel := "bgm/%s.wav" % bgm_key
	var out_path := staging_dir.path_join("audio").path_join(rel)
	var res := render_song_from_rom(rom, song_table_off, int(bgm_map[bgm_key]), out_path, {"sample_rate": sr, "target_peak": tp})
	if bool(res.get("ok", false)):
		res["rel_path"] = rel
	return res


static func render_sfx_key(rom: Variant, cfg: Dictionary, sfx_key: String, staging_dir: String) -> Dictionary:
	var sfx_map: Dictionary = cfg.get("sfx", {}) if cfg.get("sfx") is Dictionary else {}
	if not sfx_map.has(sfx_key):
		return {"ok": false, "error": "Unknown SFX key '%s'." % sfx_key}
	var song_table_off := int(cfg.get("song_table_offset", DEFAULT_SONG_TABLE_OFFSET))
	var sr := int(cfg.get("sample_rate", DEFAULT_SAMPLE_RATE))
	var tp := float(cfg.get("target_peak", DEFAULT_TARGET_PEAK))
	var rel := "sfx/%s.wav" % sfx_key
	var out_path := staging_dir.path_join("audio").path_join(rel)
	var res := render_song_from_rom(rom, song_table_off, int(sfx_map[sfx_key]), out_path, {"sample_rate": sr, "target_peak": tp})
	if bool(res.get("ok", false)):
		res["rel_path"] = rel
		res["loop_enabled"] = false
	return res


static func write_audio_manifest(
	staging_dir: String,
	sample_rate: int,
	bgm_entries: Dictionary,
	sfx_entries: Dictionary = {},
	cries_meta: Dictionary = {}
) -> bool:
	var audio_dir := staging_dir.path_join("audio")
	if not DirAccess.dir_exists_absolute(audio_dir):
		DirAccess.make_dir_recursive_absolute(audio_dir)
	var doc := {
		"format": "emerald_m4a_v1",
		"sample_rate": sample_rate,
		"channels": DEFAULT_CHANNELS,
		"bgm_count": bgm_entries.size(),
		"sfx_count": sfx_entries.size(),
		"cries_count": int(cries_meta.get("count", 0)),
		"bgm": bgm_entries,
		"sfx": sfx_entries,
		"cries": cries_meta,
	}
	var fh := FileAccess.open(audio_dir.path_join("audio_manifest.json"), FileAccess.WRITE)
	if fh == null:
		return false
	fh.store_string(JSON.stringify(doc, "\t") + "\n")
	fh.close()
	return true


static func extract_bgm_audio(rom: Variant, staging_dir: String) -> Dictionary:
	if rom == null:
		return {"ok": false, "error": "Missing GBA ROM handle for audio extraction."}
	var cfg := load_audio_map_config()
	if cfg.is_empty():
		return {"ok": false, "error": "Missing or malformed emerald_audio_map.json."}
	var sr := int(cfg.get("sample_rate", DEFAULT_SAMPLE_RATE))
	var bgm_entries: Dictionary = {}
	for key in REQUIRED_BGM_KEYS:
		var res := render_bgm_key(rom, cfg, key, staging_dir)
		if not bool(res.get("ok", false)):
			return res
		bgm_entries[key] = res
	if not write_audio_manifest(staging_dir, sr, bgm_entries):
		return {"ok": false, "error": "Failed to write audio/audio_manifest.json."}
	return {
		"ok": true, "bgm_count": bgm_entries.size(), "sample_rate": sr, "bgm": bgm_entries,
	}


static func extract_all_gba_audio(rom: Variant, staging_dir: String) -> Dictionary:
	if rom == null:
		return {"ok": false, "error": "Missing GBA ROM handle for audio extraction."}
	var cfg := load_audio_map_config()
	if cfg.is_empty():
		return {"ok": false, "error": "Missing or malformed emerald_audio_map.json."}
	var sr := int(cfg.get("sample_rate", DEFAULT_SAMPLE_RATE))
	var bgm_entries: Dictionary = {}
	for key in REQUIRED_BGM_KEYS:
		var res := render_bgm_key(rom, cfg, key, staging_dir)
		if not bool(res.get("ok", false)):
			return res
		bgm_entries[key] = res
	var sfx_entries: Dictionary = {}
	for skey in REQUIRED_SFX_KEYS:
		var sres := render_sfx_key(rom, cfg, skey, staging_dir)
		if not bool(sres.get("ok", false)):
			return sres
		sfx_entries[skey] = sres
	if not write_audio_manifest(staging_dir, sr, bgm_entries, sfx_entries):
		return {"ok": false, "error": "Failed to write audio/audio_manifest.json."}
	return {
		"ok": true, "bgm_count": bgm_entries.size(), "sfx_count": sfx_entries.size(),
		"sample_rate": sr, "bgm": bgm_entries, "sfx": sfx_entries,
	}


static func load_wav_stream(wav_path: String, meta: Dictionary = {}) -> AudioStreamWAV:
	if wav_path.strip_edges().is_empty() or not FileAccess.file_exists(wav_path):
		return null
	var raw := FileAccess.get_file_as_bytes(wav_path)
	if raw.size() < 44:
		return null
	if raw.slice(0, 4).get_string_from_ascii() != "RIFF" or raw.slice(8, 12).get_string_from_ascii() != "WAVE":
		return null
	var pos := 12
	var channels := 0
	var sample_rate := 0
	var bits := 0
	var audio_fmt := 0
	var pcm_bytes := PackedByteArray()
	while pos + 8 <= raw.size():
		var cid := raw.slice(pos, pos + 4).get_string_from_ascii()
		var csz := raw.decode_u32(pos + 4)
		pos += 8
		if pos + csz > raw.size():
			break
		if cid == "fmt " and csz >= 16:
			audio_fmt = raw.decode_u16(pos)
			channels = raw.decode_u16(pos + 2)
			sample_rate = raw.decode_u32(pos + 4)
			bits = raw.decode_u16(pos + 14)
		elif cid == "data":
			pcm_bytes = raw.slice(pos, pos + csz)
		pos += csz + (csz & 1)
	if audio_fmt != 1 or bits != 16 or channels < 1 or channels > 2 or sample_rate <= 0 or pcm_bytes.is_empty():
		return null

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = (channels == 2)
	stream.data = pcm_bytes
	var total_frames := pcm_bytes.size() / (channels * 2)
	if bool(meta.get("loop_enabled", false)):
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = clampi(int(meta.get("loop_begin_sample", 0)), 0, total_frames)
		stream.loop_end = clampi(int(meta.get("loop_end_sample", total_frames)), stream.loop_begin, total_frames)
	else:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return stream
