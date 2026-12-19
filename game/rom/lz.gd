class_name NitroLz
extends RefCounted

## Pure-GDScript Nitro LZ10 (0x10) and LZ11 (0x11) decompressor (Item 45).
## Confirmed by tools/rom_spike/bw_sprite_spike.py:194-262.

const RAW_MAGICS := {
	"RGCN": true,
	"RLCN": true,
	"RECN": true,
	"RNAN": true,
	"RCMN": true,
	"RAMN": true,
}

const NITRO_MODULE_PARAMS_MAGIC := 0xDEC00621
const BLZ_OVERLAY_COMPRESSED_FLAG := 0x01000000

static func decompress(data: PackedByteArray) -> Dictionary:
	var n := data.size()
	if n < 4:
		return {"ok": true, "format": "RAW", "data": data}
	var magic := data.slice(0, 4).get_string_from_ascii()
	if RAW_MAGICS.has(magic):
		return {"ok": true, "format": "RAW", "data": data}
	var tag := int(data[0])
	if tag != 0x10 and tag != 0x11:
		return {"ok": true, "format": "RAW", "data": data}
	var dec_len := int(data[1]) | (int(data[2]) << 8) | (int(data[3]) << 16)
	var src := 4
	if tag == 0x11 and dec_len == 0:
		if n < 8:
			return {"ok": false, "error": "Truncated LZ11 extended header"}
		dec_len = int(data.decode_u32(4))
		src = 8
	# Guard: a 16-entry raw part-offset table starts with u32 16 (0x10 0x00 0x00 0x00 -> dec_len == 0).
	if dec_len == 0:
		return {"ok": true, "format": "RAW", "data": data}
	if dec_len < 0 or dec_len > 4 * 1024 * 1024:
		return {"ok": false, "error": "Unreasonable LZ decompressed length: %d" % dec_len}

	var out := PackedByteArray()
	out.resize(dec_len)
	var dst := 0

	if tag == 0x10:
		while dst < dec_len and src < n:
			var flags := int(data[src])
			src += 1
			for bit in range(8):
				if dst >= dec_len or src >= n:
					break
				if (flags & (0x80 >> bit)) == 0:
					out[dst] = data[src]
					dst += 1
					src += 1
				else:
					if src + 1 >= n:
						return {"ok": false, "error": "Truncated LZ10 back-reference"}
					var b0 := int(data[src])
					var b1 := int(data[src + 1])
					src += 2
					var length := (b0 >> 4) + 3
					var disp := (((b0 & 0x0F) << 8) | b1) + 1
					if disp > dst:
						return {"ok": false, "error": "LZ10 displacement %d > output pos %d" % [disp, dst]}
					for _k in range(length):
						if dst >= dec_len:
							break
						out[dst] = out[dst - disp]
						dst += 1
		return {"ok": true, "format": "LZ10", "data": out}

	while dst < dec_len and src < n:
		var flags := int(data[src])
		src += 1
		for bit in range(8):
			if dst >= dec_len or src >= n:
				break
			if (flags & (0x80 >> bit)) == 0:
				out[dst] = data[src]
				dst += 1
				src += 1
			else:
				var b0 := int(data[src])
				src += 1
				var indicator := b0 >> 4
				var length := 0
				var disp := 0
				if indicator == 0:
					if src + 1 >= n:
						return {"ok": false, "error": "Truncated LZ11 mode-0 reference"}
					var b1 := int(data[src])
					var b2 := int(data[src + 1])
					src += 2
					length = (((b0 & 0x0F) << 4) | (b1 >> 4)) + 0x11
					disp = (((b1 & 0x0F) << 8) | b2) + 1
				elif indicator == 1:
					if src + 2 >= n:
						return {"ok": false, "error": "Truncated LZ11 mode-1 reference"}
					var b1 := int(data[src])
					var b2 := int(data[src + 1])
					var b3 := int(data[src + 2])
					src += 3
					length = (((b0 & 0x0F) << 12) | (b1 << 4) | (b2 >> 4)) + 0x111
					disp = (((b2 & 0x0F) << 8) | b3) + 1
				else:
					if src >= n:
						return {"ok": false, "error": "Truncated LZ11 short reference"}
					var b1 := int(data[src])
					src += 1
					length = indicator + 1
					disp = (((b0 & 0x0F) << 8) | b1) + 1
				if disp > dst:
					return {"ok": false, "error": "LZ11 displacement %d > output pos %d" % [disp, dst]}
				for _k in range(length):
					if dst >= dec_len:
						break
					out[dst] = out[dst - disp]
					dst += 1
	return {"ok": true, "format": "LZ11", "data": out}

static func decompress_blz(data: PackedByteArray) -> Dictionary:
	var n := data.size()
	if n < 8:
		return {"ok": false, "error": "Truncated BLZ stream"}
	var inc_len := int(data.decode_u32(n - 4))
	if inc_len == 0:
		return {"ok": true, "format": "RAW", "data": data}
	if inc_len > 16 * 1024 * 1024:
		return {"ok": false, "error": "Unreasonable BLZ expanded length: %d" % inc_len}
	var hdr_len := int(data[n - 5])
	var enc_len := int(data[n - 8]) | (int(data[n - 7]) << 8) | (int(data[n - 6]) << 16)
	if hdr_len < 8 or hdr_len > n or enc_len < hdr_len or enc_len > n:
		return {"ok": false, "error": "Invalid BLZ footer"}
	var raw_prefix := n - enc_len
	var dec_len := n + inc_len
	var out := data.slice(0, raw_prefix)
	out.resize(dec_len)
	var src := n - hdr_len
	var dst := dec_len
	while dst > raw_prefix:
		src -= 1
		if src < raw_prefix:
			return {"ok": false, "error": "BLZ flag underflow"}
		var flags := int(data[src])
		for bit in range(8):
			if dst <= raw_prefix:
				break
			if (flags & (0x80 >> bit)) != 0:
				src -= 2
				if src < raw_prefix:
					return {"ok": false, "error": "BLZ token underflow"}
				var lo := int(data[src])
				var hi := int(data[src + 1])
				var length := ((hi >> 4) & 0x0F) + 3
				var disp := (((hi & 0x0F) << 8) | lo) + 3
				if dst + disp > dec_len:
					return {"ok": false, "error": "BLZ displacement out of range"}
				for _k in range(length):
					dst -= 1
					out[dst] = out[dst + disp]
			else:
				src -= 1
				if src < raw_prefix:
					return {"ok": false, "error": "BLZ literal underflow"}
				dst -= 1
				out[dst] = data[src]
	if src != raw_prefix or dst != raw_prefix:
		return {"ok": false, "error": "BLZ stream cursor mismatch"}
	return {"ok": true, "format": "BLZ", "data": out}

static func decompress_arm9(arm9: PackedByteArray, arm9_ram: int) -> Dictionary:
	if arm9.size() < 0x20 or arm9_ram <= 0:
		return {"ok": true, "format": "RAW", "data": arm9}
	var off := 0x1C
	while off + 4 <= arm9.size():
		if int(arm9.decode_u32(off)) == NITRO_MODULE_PARAMS_MAGIC:
			var auto_start := int(arm9.decode_u32(off - 0x1C))
			var auto_end := int(arm9.decode_u32(off - 0x18))
			var bss_start := int(arm9.decode_u32(off - 0x10))
			var bss_end := int(arm9.decode_u32(off - 0x0C))
			var comp_static_end := int(arm9.decode_u32(off - 8))
			if auto_start >= arm9_ram and auto_start <= auto_end and auto_end < 0x02800000 and bss_start >= arm9_ram and bss_start <= bss_end and bss_end < 0x02800000:
				if comp_static_end == 0:
					return {"ok": true, "format": "RAW", "data": arm9}
				if comp_static_end > arm9_ram:
					var comp_len := comp_static_end - arm9_ram
					if comp_len >= 8 and comp_len <= arm9.size():
						var blz_res := decompress_blz(arm9.slice(0, comp_len))
						if not bool(blz_res.get("ok", false)):
							return blz_res
						var dec: PackedByteArray = blz_res["data"]
						if comp_len < arm9.size():
							dec.append_array(arm9.slice(comp_len))
						return {"ok": true, "format": "BLZ", "data": dec}
		off += 4
	return {"ok": true, "format": "RAW", "data": arm9}
