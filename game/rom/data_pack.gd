class_name DataPackImporter
extends RefCounted

## Gen 1–8 PokéAPI CSV downloader, SHA-256 verifier, and JSON compiler (Item 45).
## Contract: docs/design_rom_asset_pipeline.md §2a, §3, §6–7 & docs/implementation_plan_rom_importer.md §3.

const MapFetcher := preload("res://world/region_import/map_fetcher.gd")

const DATA_SOURCES_PATH := "res://config/data_sources.json"
const DATA_PACK_MANIFEST_PATH := "res://config/data_pack_manifest.json"
const FAN_SPRITE_MANIFEST_PATH := "res://config/fan_sprite_manifest.json"

const LEARNSET_VG_PRIORITY := [20, 24, 23, 19, 18]
const GENDER_FORM_DEX_BY_PID := {
	10025: 678,
	10186: 876,
	10248: 902,
}
const GENDER_FORM_LEARNSET_PIDS := [10025, 10186]
const EXTRA_BATTLE_FORM_PIDS := [10136] # #774 core form (Data Pack v5, Item 113)
const ITEM_FLAVOR_MAX_VG_ID: int = 20

static var _item_text_ws_rx: RegEx = null

const STAT_KEY_BY_ID := {
	1: "hp",
	2: "atk",
	3: "def",
	4: "spa",
	5: "spd",
	6: "spe",
}

const DAMAGE_CLASS_BY_ID := {
	1: "status",
	2: "physical",
	3: "special",
}

static func load_json_res(res_path: String) -> Dictionary:
	if not FileAccess.file_exists(res_path):
		return {}
	var raw := FileAccess.get_file_as_string(res_path)
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}

static func resolve_raw_base_url(meta: Dictionary, path_key: String) -> String:
	var explicit := str(meta.get("raw_base_url", "")).strip_edges()
	if explicit != "":
		return explicit
	var repo := str(meta.get("repository", "")).strip_edges().trim_suffix("/")
	var commit := str(meta.get("commit", "")).strip_edges()
	var sub_path := str(meta.get(path_key, "")).strip_edges().trim_prefix("/").trim_suffix("/")
	if repo.begins_with("https://github.com/") and commit != "":
		var slug := repo.substr("https://github.com/".length())
		if sub_path != "":
			return "https://raw.githubusercontent.com/%s/%s/%s" % [slug, commit, sub_path]
		return "https://raw.githubusercontent.com/%s/%s" % [slug, commit]
	return ""

static func get_consent_summary() -> Dictionary:
	var sources := load_json_res(DATA_SOURCES_PATH)
	var dp_man := load_json_res(DATA_PACK_MANIFEST_PATH)
	var fs_man := load_json_res(FAN_SPRITE_MANIFEST_PATH)
	var csv_bytes := int(dp_man.get("total_bytes", 0))
	var spr_bytes := int(fs_man.get("total_bytes", 0))
	var total_bytes := csv_bytes + spr_bytes
	var size_mib := snappedf(float(total_bytes) / (1024.0 * 1024.0), 0.1)
	var dp_info: Dictionary = sources.get("pokeapi", sources.get("data_pack", {}))
	var fs_info: Dictionary = sources.get("fan_sprites", {})
	return {
		"csv_bytes": csv_bytes,
		"sprite_bytes": spr_bytes,
		"total_bytes": total_bytes,
		"size_mib": size_mib,
		"title": "Download Creature Data & Fan Sprites (%.1f MiB)" % size_mib,
		"confirm_button": "Download (%.1f MiB)" % size_mib,
		"cancel_button": "Not now (use placeholders)",
		"pokeapi_commit": str(dp_info.get("commit", "")),
		"pokeapi_license": str(dp_info.get("license", dp_info.get("licence", ""))),
		"pokeapi_attribution": str(dp_info.get("attribution", "")),
		"sprites_commit": str(fs_info.get("commit", "")),
		"fan_sprites_license": str(fs_info.get("license", fs_info.get("licence", ""))),
		"fan_sprites_attribution": str(fs_info.get("attribution", "")),
	}

static func compute_bytes_sha256(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	if not data.is_empty():
		ctx.update(data)
	return ctx.finish().hex_encode().to_lower()

static func _fetch_csv_bytes(
	fname: String,
	raw_base_url: String,
	local_pack_dir: String,
	fetcher: Variant
) -> Dictionary:
	if local_pack_dir != "":
		var candidate := local_pack_dir.path_join("csv").path_join(fname)
		if not FileAccess.file_exists(candidate):
			candidate = local_pack_dir.path_join(fname)
		if not FileAccess.file_exists(candidate):
			return {"ok": false, "error": "Missing local CSV file: %s" % fname}
		var b := FileAccess.get_file_as_bytes(candidate)
		return {"ok": true, "body": b}
	var active_fetcher = fetcher if fetcher != null else MapFetcher.new()
	var url := raw_base_url.trim_suffix("/") + "/" + fname
	return active_fetcher.download_https_url(url, 16777216)

static func _read_csv_dicts(path: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var fh := FileAccess.open(path, FileAccess.READ)
	if fh == null:
		return rows
	if fh.eof_reached():
		fh.close()
		return rows
	var raw_hdr := fh.get_csv_line()
	var headers: Array[String] = []
	for h in raw_hdr:
		headers.append(h.strip_edges())
	var ncols := headers.size()
	while not fh.eof_reached():
		var line := fh.get_csv_line()
		if line.is_empty() or (line.size() == 1 and line[0].strip_edges() == ""):
			continue
		var d := {}
		var limit := mini(ncols, line.size())
		for i in range(limit):
			d[headers[i]] = line[i].trim_suffix("\r")
		rows.append(d)
	fh.close()
	return rows


static func _normalize_item_flavor_text(raw: String) -> String:
	if _item_text_ws_rx == null:
		_item_text_ws_rx = RegEx.new()
		_item_text_ws_rx.compile("[ \\t\\n\\f]+")
	var shy := String.chr(0x00AD)
	var s := raw.replace("\r\n", "\n").replace("\r", "\n")
	s = s.replace(shy + "\n", "").replace(shy + "\f", "").replace(shy, "")
	return _item_text_ws_rx.sub(s, " ", true).strip_edges()


static func _read_csv_row_rfc4180(txt: String, start_pos: int) -> Array:
	var n := txt.length()
	var pos := start_pos
	var fields: Array[String] = []
	while pos < n:
		if txt.unicode_at(pos) == 34:
			var buf := ""
			var p := pos + 1
			while true:
				var q := txt.find("\"", p)
				if q < 0:
					buf += txt.substr(p)
					p = n
					break
				buf += txt.substr(p, q - p)
				if q + 1 < n and txt.unicode_at(q + 1) == 34:
					buf += "\""
					p = q + 2
				else:
					p = q + 1
					break
			fields.append(buf)
			pos = p
			if pos < n and txt.unicode_at(pos) == 44:
				pos += 1
				if pos == n:
					fields.append("")
				continue
		else:
			var comma := txt.find(",", pos)
			var nl := txt.find("\n", pos)
			var end_idx := n
			if comma >= 0 and (nl < 0 or comma < nl):
				end_idx = comma
			elif nl >= 0:
				end_idx = nl
			fields.append(txt.substr(pos, end_idx - pos).trim_suffix("\r"))
			pos = end_idx
			if pos < n and txt.unicode_at(pos) == 44:
				pos += 1
				if pos == n:
					fields.append("")
				continue
		if pos < n and txt.unicode_at(pos) == 13:
			pos += 1
		if pos < n and txt.unicode_at(pos) == 10:
			pos += 1
		break
	return [fields, pos]


static func _compile_item_flavor_text(csv_path: String) -> Dictionary:
	if not FileAccess.file_exists(csv_path):
		return {}
	var txt := FileAccess.get_file_as_string(csv_path)
	if txt.is_empty():
		return {}
	var hdr_rr := _read_csv_row_rfc4180(txt, 0)
	var headers: Array[String] = hdr_rr[0]
	var pos: int = int(hdr_rr[1])
	var col_item := -1
	var col_vg := -1
	var col_lang := -1
	var col_ft := -1
	for hi in range(headers.size()):
		match headers[hi].strip_edges():
			"item_id": col_item = hi
			"version_group_id": col_vg = hi
			"language_id": col_lang = hi
			"flavor_text": col_ft = hi
	if col_item < 0 or col_vg < 0 or col_lang < 0 or col_ft < 0:
		return {}
	var min_cols := maxi(maxi(col_item, col_vg), maxi(col_lang, col_ft)) + 1
	var best_vg := {}
	var best_raw := {}
	var n := txt.length()
	while pos < n:
		var rr := _read_csv_row_rfc4180(txt, pos)
		var cols: Array[String] = rr[0]
		pos = int(rr[1])
		if cols.size() < min_cols or str(cols[col_lang]).strip_edges() != "9":
			continue
		var iid := int(cols[col_item])
		var vg := int(cols[col_vg])
		if iid <= 0 or vg < 1 or vg > ITEM_FLAVOR_MAX_VG_ID:
			continue
		if not best_vg.has(iid) or vg > int(best_vg[iid]):
			var raw_ft := str(cols[col_ft])
			if not raw_ft.strip_edges().is_empty():
				best_vg[iid] = vg
				best_raw[iid] = raw_ft
	var out := {}
	for iid_var in best_raw.keys():
		var norm := _normalize_item_flavor_text(str(best_raw[iid_var]))
		if not norm.is_empty():
			out[str(iid_var)] = norm
	return out

## Item 200 (Decision 144/148): Black/White's own item numbers, numbers only.
## {"<item_id>": <game_index>} from item_game_indices.csv rows with generation_id 5;
## the first row per item wins (the pack lists item 203 twice for generation 5).
static func _compile_item_bw_numbers(csv_path: String) -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(csv_path):
		return out
	for r in _read_csv_dicts(csv_path):
		if str(r.get("generation_id", "")).strip_edges() != "5":
			continue
		var iid := int(str(r.get("item_id", "0")).strip_edges())
		var gi := int(str(r.get("game_index", "0")).strip_edges())
		if iid <= 0 or gi <= 0 or out.has(str(iid)):
			continue
		out[str(iid)] = gi
	return out

static func _write_json_file(path: String, payload: Variant) -> bool:
	var dir_path := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var fh := FileAccess.open(path, FileAccess.WRITE)
	if fh == null:
		return false
	fh.store_string(JSON.stringify(payload) + "\n")
	fh.close()
	return true

static func _remove_dir_recursive(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	var da := DirAccess.open(dir_path)
	if da != null:
		da.list_dir_begin()
		var entry := da.get_next()
		while entry != "":
			if entry != "." and entry != "..":
				var full := dir_path.path_join(entry)
				if da.current_is_dir():
					_remove_dir_recursive(full)
				else:
					DirAccess.remove_absolute(full)
			entry = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(dir_path)

static func verify_and_stage_data_pack(
	staging_dir: String,
	local_pack_dir: String = "",
	fetcher: Variant = null
) -> Dictionary:
	var sources := load_json_res(DATA_SOURCES_PATH)
	var manifest := load_json_res(DATA_PACK_MANIFEST_PATH)
	if sources.is_empty() or manifest.is_empty():
		return {"ok": false, "error": "Missing data_sources.json or data_pack_manifest.json"}

	var dp_meta: Dictionary = sources.get("pokeapi", sources.get("data_pack", {}))
	var raw_base_url := resolve_raw_base_url(dp_meta, "csv_path")
	var files_manifest: Dictionary = manifest.get("files", {})
	if files_manifest.is_empty():
		return {"ok": false, "error": "Empty files map in data_pack_manifest.json"}

	var tmp_csv_dir := staging_dir.path_join("_tmp_csv")
	_remove_dir_recursive(tmp_csv_dir)
	DirAccess.make_dir_recursive_absolute(tmp_csv_dir)

	var fnames := files_manifest.keys()
	fnames.sort()
	for fname_var in fnames:
		var fname := str(fname_var)
		var expected: Dictionary = files_manifest[fname]
		var exp_sha := str(expected.get("sha256", "")).to_lower()
		var exp_size := int(expected.get("size", -1))

		var res := _fetch_csv_bytes(fname, raw_base_url, local_pack_dir, fetcher)
		if not bool(res.get("ok", false)):
			_remove_dir_recursive(tmp_csv_dir)
			return {
				"ok": false,
				"error": "Failed to fetch %s: %s" % [fname, str(res.get("error", "download error"))],
				"failed_file": fname,
			}
		var body: PackedByteArray = res.get("body", PackedByteArray())
		if body.size() != exp_size:
			_remove_dir_recursive(tmp_csv_dir)
			return {
				"ok": false,
				"error": "Size mismatch for %s: expected %d, got %d" % [fname, exp_size, body.size()],
				"failed_file": fname,
			}
		var actual_sha := compute_bytes_sha256(body)
		if actual_sha != exp_sha:
			_remove_dir_recursive(tmp_csv_dir)
			return {
				"ok": false,
				"error": "SHA-256 mismatch for %s: expected %s, got %s" % [fname, exp_sha, actual_sha],
				"failed_file": fname,
			}
		var out_csv := FileAccess.open(tmp_csv_dir.path_join(fname), FileAccess.WRITE)
		if out_csv == null:
			_remove_dir_recursive(tmp_csv_dir)
			return {"ok": false, "error": "Cannot write temporary CSV %s" % fname}
		out_csv.store_buffer(body)
		out_csv.close()

	var compile_res := _compile_verified_csvs(tmp_csv_dir, staging_dir, str(manifest.get("source_commit", "")))
	_remove_dir_recursive(tmp_csv_dir)
	return compile_res

static func _compile_verified_csvs(csv_dir: String, staging_dir: String, source_commit: String) -> Dictionary:
	# 1. Types (id 1..18)
	var types_by_id := {}
	for r in _read_csv_dicts(csv_dir.path_join("types.csv")):
		var tid := int(r.get("id", "0"))
		if tid >= 1 and tid <= 18:
			types_by_id[tid] = str(r.get("identifier", ""))

	# 2. Pokemon stats & effort yields (pokemon_id -> {stats, ev_yield})
	var stats_by_pid := {}
	var ev_by_pid := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_stats.csv")):
		var pid := int(r.get("pokemon_id", "0"))
		var sid := int(r.get("stat_id", "0"))
		if not STAT_KEY_BY_ID.has(sid):
			continue
		var skey: String = STAT_KEY_BY_ID[sid]
		if not stats_by_pid.has(pid):
			stats_by_pid[pid] = {"hp": 1, "atk": 1, "def": 1, "spa": 1, "spd": 1, "spe": 1}
			ev_by_pid[pid] = {"hp": 0, "atk": 0, "def": 0, "spa": 0, "spd": 0, "spe": 0}
		stats_by_pid[pid][skey] = int(r.get("base_stat", "1"))
		ev_by_pid[pid][skey] = int(r.get("effort", "0"))

	# 3. Pokemon types (pokemon_id -> Array of [slot, type_identifier])
	var raw_types_by_pid := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_types.csv")):
		var pid := int(r.get("pokemon_id", "0"))
		var tid := int(r.get("type_id", "0"))
		var slot := int(r.get("slot", "1"))
		if types_by_id.has(tid):
			if not raw_types_by_pid.has(pid):
				raw_types_by_pid[pid] = []
			raw_types_by_pid[pid].append([slot, types_by_id[tid]])

	var types_by_pid := {}
	for pid in raw_types_by_pid.keys():
		var pairs: Array = raw_types_by_pid[pid]
		pairs.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
		var tlist: Array[String] = []
		for p in pairs:
			tlist.append(str(p[1]))
		types_by_pid[pid] = tlist

	# 4. Pokemon abilities (pokemon_id -> {slot_map, abilities: Array[int], hidden_ability_id: int})
	var slot_abil_by_pid := {}
	var hidden_abil_by_pid := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_abilities.csv")):
		var pid := int(r.get("pokemon_id", "0"))
		var aid := int(r.get("ability_id", "0"))
		var is_hidden := int(r.get("is_hidden", "0"))
		var slot := int(r.get("slot", "1"))
		if is_hidden == 1:
			hidden_abil_by_pid[pid] = aid
		else:
			if not slot_abil_by_pid.has(pid):
				slot_abil_by_pid[pid] = {}
			(slot_abil_by_pid[pid] as Dictionary)[slot] = aid

	var abil_by_pid := {}
	for pid in slot_abil_by_pid.keys():
		var slot_map: Dictionary = slot_abil_by_pid[pid]
		var slots: Array = slot_map.keys()
		slots.sort()
		var alist: Array[int] = []
		for sl in slots:
			alist.append(int(slot_map[sl]))
		abil_by_pid[pid] = alist

	# 5. Pokemon table (id -> species_id, base_experience, height, weight)
	var pokemon_by_id := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon.csv")):
		var pid := int(r.get("id", "0"))
		pokemon_by_id[pid] = {
			"species_id": int(r.get("species_id", "0")),
			"base_exp": int(r.get("base_experience", "0")),
			"height": int(r.get("height", "0")),
			"weight": int(r.get("weight", "0")),
		}

	# 6. Mega forms (is_mega == 1 and introduced_in_version_group_id in {15, 16})
	#    and Gen 8 singles battle-only forms (is_battle_only == 1, non-Mega, non-Gmax/Primal/Ultra/Totem)
	var mega_forms_by_dex := {}
	var mega_forms_by_pid := {}
	var mega_form_count := 0
	var battle_forms_out := {}
	var gender_forms_out := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_forms.csv")):
		var is_mega := int(r.get("is_mega", "0")) == 1
		var is_battle_only := int(r.get("is_battle_only", "0")) == 1
		var pid := int(r.get("pokemon_id", "0"))
		var form_id := int(r.get("id", "0"))
		var form_ident := str(r.get("form_identifier", ""))
		var pinfo: Dictionary = pokemon_by_id.get(pid, {})
		var dex := int(pinfo.get("species_id", 0))
		if dex < 1 or dex > 905:
			continue
		if GENDER_FORM_DEX_BY_PID.has(pid) and int(GENDER_FORM_DEX_BY_PID[pid]) == dex:
			gender_forms_out[str(dex)] = {
				"pokemon_id": pid,
				"form_id": form_id,
				"species_dex": dex,
				"form": "female",
				"base_stats": stats_by_pid.get(pid, {}),
				"types": types_by_pid.get(pid, []),
				"abilities": abil_by_pid.get(pid, []),
				"hidden_ability_id": int(hidden_abil_by_pid.get(pid, 0)),
				"ev_yield": ev_by_pid.get(pid, {}),
				"weight_hg": int(pinfo.get("weight", 0)),
				"height_dm": int(pinfo.get("height", 0)),
			}
			continue
		if is_mega:
			var vg := int(r.get("introduced_in_version_group_id", "0"))
			if vg != 15 and vg != 16:
				continue
			var m_abils: Array = abil_by_pid.get(pid, [])
			var m_ability_id := int(m_abils[0]) if not m_abils.is_empty() else 0
			var m_entry := {
				"form_id": form_id,
				"pokemon_id": pid,
				"species_dex": dex,
				"form": form_ident if form_ident != "" else "mega",
				"identifier": str(r.get("identifier", "")),
				"base_stats": stats_by_pid.get(pid, {}),
				"types": types_by_pid.get(pid, []),
				"ability_id": m_ability_id,
				"weight_hg": int(pinfo.get("weight", 0)),
				"height_dm": int(pinfo.get("height", 0)),
			}
			if not mega_forms_by_dex.has(dex):
				mega_forms_by_dex[dex] = []
			mega_forms_by_dex[dex].append(m_entry)
			mega_forms_by_pid[str(pid)] = m_entry
			mega_form_count += 1
		elif is_battle_only or (pid in EXTRA_BATTLE_FORM_PIDS):
			# Decision 36 excludes Gigantamax (Dynamax), Primal Reversion, Ultra Burst, and Gen 7 Totems.
			if form_ident in ["gmax", "primal", "ultra"] or form_ident.begins_with("totem"):
				continue
			battle_forms_out[str(pid)] = {
				"pokemon_id": pid,
				"form_id": form_id,
				"species_dex": dex,
				"form_identifier": form_ident,
				"base_stats": stats_by_pid.get(pid, {}),
				"types": types_by_pid.get(pid, []),
				"abilities": abil_by_pid.get(pid, []),
				"hidden_ability_id": int(hidden_abil_by_pid.get(pid, 0)),
				"weight_hg": int(pinfo.get("weight", 0)),
				"height_dm": int(pinfo.get("height", 0)),
			}

	for epid in EXTRA_BATTLE_FORM_PIDS:
		if not battle_forms_out.has(str(epid)) and pokemon_by_id.has(epid):
			var epinfo: Dictionary = pokemon_by_id[epid]
			var edex := int(epinfo.get("species_id", 0))
			if edex >= 1 and edex <= 905:
				battle_forms_out[str(epid)] = {
					"pokemon_id": epid,
					"form_id": 0,
					"species_dex": edex,
					"form_identifier": "core",
					"base_stats": stats_by_pid.get(epid, {}),
					"types": types_by_pid.get(epid, []),
					"abilities": abil_by_pid.get(epid, []),
					"hidden_ability_id": int(hidden_abil_by_pid.get(epid, 0)),
					"weight_hg": int(epinfo.get("weight", 0)),
					"height_dm": int(epinfo.get("height", 0)),
				}

	# 7. Species 1..905
	var species_out := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_species.csv")):
		var dex := int(r.get("id", "0"))
		var gen := int(r.get("generation_id", "0"))
		if dex < 1 or dex > 905 or gen < 1 or gen > 8:
			continue
		var pinfo: Dictionary = pokemon_by_id.get(dex, {})
		var ev_from_str := str(r.get("evolves_from_species_id", ""))
		var ev_from := int(ev_from_str) if ev_from_str != "" else 0
		species_out[str(dex)] = {
			"dex": dex,
			"generation_id": gen,
			"base_stats": stats_by_pid.get(dex, {}),
			"types": types_by_pid.get(dex, []),
			"abilities": abil_by_pid.get(dex, []),
			"hidden_ability_id": int(hidden_abil_by_pid.get(dex, 0)),
			"catch_rate": int(r.get("capture_rate", "45")),
			"base_exp": int(pinfo.get("base_exp", 0)),
			"weight_hg": int(pinfo.get("weight", 0)),
			"height_dm": int(pinfo.get("height", 0)),
			"ev_yield": ev_by_pid.get(dex, {}),
			"growth_rate_id": int(r.get("growth_rate_id", "2")),
			"gender_rate": int(r.get("gender_rate", "4")),
			"base_happiness": int(r.get("base_happiness", "70")),
			"evolves_from_dex": ev_from,
			"evolution_chain_id": int(r.get("evolution_chain_id", "0")),
			"is_baby": int(r.get("is_baby", "0")) == 1,
			"is_legendary": int(r.get("is_legendary", "0")) == 1,
			"is_mythical": int(r.get("is_mythical", "0")) == 1,
			"mega_forms": mega_forms_by_dex.get(dex, []),
		}

	# 8. Moves (Gen 1..8, id < 10000, exclude Gen 7 pp==1 Z-Moves and Gen 8 max-* Moves -> 778 moves)
	var move_flag_ident_by_id := {}
	for r in _read_csv_dicts(csv_dir.path_join("move_flags.csv")):
		var flid := int(r.get("id", "0"))
		var flident := str(r.get("identifier", "")).strip_edges()
		if flid > 0 and flident != "":
			move_flag_ident_by_id[flid] = flident

	var move_flags_by_id := {}
	for r in _read_csv_dicts(csv_dir.path_join("move_flag_map.csv")):
		var mid := int(r.get("move_id", "0"))
		var flid := int(r.get("move_flag_id", "0"))
		if mid <= 0 or not move_flag_ident_by_id.has(flid):
			continue
		if not move_flags_by_id.has(mid):
			move_flags_by_id[mid] = []
		var flname: String = move_flag_ident_by_id[flid]
		if not (move_flags_by_id[mid] as Array).has(flname):
			(move_flags_by_id[mid] as Array).append(flname)
	for mid in move_flags_by_id.keys():
		(move_flags_by_id[mid] as Array).sort()

	var move_meta_by_id := {}
	for r in _read_csv_dicts(csv_dir.path_join("move_meta.csv")):
		var mid := int(r.get("move_id", "0"))
		move_meta_by_id[mid] = {
			"meta_category_id": int(r.get("meta_category_id", "0")),
			"meta_ailment_id": int(r.get("meta_ailment_id", "0")),
			"min_hits": int(r.get("min_hits", "0")) if str(r.get("min_hits", "")) != "" else 0,
			"max_hits": int(r.get("max_hits", "0")) if str(r.get("max_hits", "")) != "" else 0,
			"min_turns": int(r.get("min_turns", "0")) if str(r.get("min_turns", "")) != "" else 0,
			"max_turns": int(r.get("max_turns", "0")) if str(r.get("max_turns", "")) != "" else 0,
			"drain": int(r.get("drain", "0")),
			"healing": int(r.get("healing", "0")),
			"crit_rate": int(r.get("crit_rate", "0")),
			"ailment_chance": int(r.get("ailment_chance", "0")),
			"flinch_chance": int(r.get("flinch_chance", "0")),
			"stat_chance": int(r.get("stat_chance", "0")),
		}

	var move_stat_changes := {}
	for r in _read_csv_dicts(csv_dir.path_join("move_meta_stat_changes.csv")):
		var mid := int(r.get("move_id", "0"))
		var sid := int(r.get("stat_id", "0"))
		var chg := int(r.get("change", "0"))
		if not move_stat_changes.has(mid):
			move_stat_changes[mid] = []
		move_stat_changes[mid].append({"stat_id": sid, "change": chg})

	var moves_out := {}
	var valid_move_ids := {}
	for r in _read_csv_dicts(csv_dir.path_join("moves.csv")):
		var mid := int(r.get("id", "0"))
		var gen_str := str(r.get("generation_id", ""))
		if gen_str == "" or mid <= 0 or mid >= 10000:
			continue
		var gen := int(gen_str)
		if gen < 1 or gen > 8:
			continue
		var pp_str := str(r.get("pp", ""))
		var pp := int(pp_str) if pp_str != "" else 0
		var ident := str(r.get("identifier", ""))
		if gen == 7 and pp == 1:
			continue
		if gen == 8 and ident.begins_with("max-"):
			continue
		var tid := int(r.get("type_id", "1"))
		if not types_by_id.has(tid):
			continue
		var dcid := int(r.get("damage_class_id", "1"))
		var power_str := str(r.get("power", ""))
		var acc_str := str(r.get("accuracy", ""))
		var eff_chance_str := str(r.get("effect_chance", ""))
		valid_move_ids[mid] = true
		moves_out[str(mid)] = {
			"id": mid,
			"generation_id": gen,
			"type": str(types_by_id[tid]),
			"damage_class": str(DAMAGE_CLASS_BY_ID.get(dcid, "status")),
			"power": int(power_str) if power_str != "" else 0,
			"pp": pp,
			"accuracy": int(acc_str) if acc_str != "" else 0,
			"priority": int(r.get("priority", "0")),
			"target_id": int(r.get("target_id", "10")),
			"effect_id": int(r.get("effect_id", "0")),
			"effect_chance": int(eff_chance_str) if eff_chance_str != "" else 0,
			"flags": move_flags_by_id.get(mid, []),
			"meta": move_meta_by_id.get(mid, {}),
			"stat_changes": move_stat_changes.get(mid, []),
		}

	# 8b. Gen 8 (Sword/Shield) rollback from PokéAPI past-value CSVs (Item 92 / F114 / Decision 87)
	var vg_order_by_id := {}
	var crown_tundra_order := -1
	for r in _read_csv_dicts(csv_dir.path_join("version_groups.csv")):
		var vgid := int(r.get("id", "0"))
		var vgord := int(r.get("order", "0"))
		vg_order_by_id[vgid] = vgord
		if str(r.get("identifier", "")).strip_edges() == "the-crown-tundra":
			crown_tundra_order = vgord

	var rollback_moves := 0
	if crown_tundra_order >= 0:
		var post_ct_rows_by_mid := {}
		for r in _read_csv_dicts(csv_dir.path_join("move_changelog.csv")):
			var mid := int(r.get("move_id", "0"))
			if mid < 1 or mid > 826 or not moves_out.has(str(mid)):
				continue
			var vgid := int(r.get("changed_in_version_group_id", "0"))
			var vgord := int(vg_order_by_id.get(vgid, -1))
			if vgord <= crown_tundra_order:
				continue
			if not post_ct_rows_by_mid.has(mid):
				post_ct_rows_by_mid[mid] = []
			(post_ct_rows_by_mid[mid] as Array).append({"ord": vgord, "vg": vgid, "row": r})

		var mc_mids := post_ct_rows_by_mid.keys()
		mc_mids.sort()
		for mid_var in mc_mids:
			var mid := int(mid_var)
			var entries: Array = post_ct_rows_by_mid[mid]
			entries.sort_custom(func(a, b):
				if int(a["ord"]) != int(b["ord"]):
					return int(a["ord"]) < int(b["ord"])
				return int(a["vg"]) < int(b["vg"])
			)
			var mv: Dictionary = moves_out[str(mid)]
			var changed := false
			for field in ["type_id", "power", "pp", "accuracy", "priority", "target_id", "effect_id", "effect_chance"]:
				var chosen_val := ""
				for e in entries:
					var raw_v := str((e["row"] as Dictionary).get(field, "")).strip_edges()
					if raw_v != "":
						chosen_val = raw_v
						break
				if chosen_val == "":
					continue
				if field == "type_id":
					var ntid := int(chosen_val)
					if types_by_id.has(ntid) and str(mv.get("type", "")) != str(types_by_id[ntid]):
						mv["type"] = str(types_by_id[ntid])
						changed = true
				else:
					var nval := int(chosen_val)
					if int(mv.get(field, 0)) != nval:
						mv[field] = nval
						changed = true
			if changed:
				rollback_moves += 1

	# Species & battle-form rollback: smallest generation_id >= 8 per pokemon_id (no exception for #899..#905)
	var rollback_ability_species := 0
	var abil_past_by_pid := {}
	var abil_min_gen := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_abilities_past.csv")):
		var pid := int(r.get("pokemon_id", "0"))
		var g := int(r.get("generation_id", "0"))
		if pid <= 0 or g < 8:
			continue
		if not abil_min_gen.has(pid) or g < int(abil_min_gen[pid]):
			abil_min_gen[pid] = g
			abil_past_by_pid[pid] = [r]
		elif g == int(abil_min_gen[pid]):
			(abil_past_by_pid[pid] as Array).append(r)
	var abil_pids := abil_past_by_pid.keys()
	abil_pids.sort()
	for pid_var in abil_pids:
		var pid := int(pid_var)
		var is_sp := pid >= 1 and pid <= 905 and species_out.has(str(pid))
		var is_bf := (not is_sp) and battle_forms_out.has(str(pid))
		var is_gf := (not is_sp) and (not is_bf) and GENDER_FORM_DEX_BY_PID.has(pid) and gender_forms_out.has(str(GENDER_FORM_DEX_BY_PID[pid]))
		if not is_sp and not is_bf and not is_gf:
			continue
		var target: Dictionary = species_out[str(pid)] if is_sp else (battle_forms_out[str(pid)] if is_bf else gender_forms_out[str(GENDER_FORM_DEX_BY_PID[pid])])
		var slots: Dictionary = (slot_abil_by_pid.get(pid, {}) as Dictionary).duplicate()
		var hid := int(hidden_abil_by_pid.get(pid, 0))
		var old_abils: Array = (target.get("abilities", []) as Array).duplicate()
		var old_hid := int(target.get("hidden_ability_id", 0))
		for r_var in (abil_past_by_pid[pid] as Array):
			var r: Dictionary = r_var
			var is_h := int(r.get("is_hidden", "0")) == 1
			var sl := int(r.get("slot", "0"))
			var aid_str := str(r.get("ability_id", "")).strip_edges()
			if is_h:
				hid = int(aid_str) if aid_str != "" else 0
			else:
				if aid_str == "":
					slots.erase(sl)
				else:
					slots[sl] = int(aid_str)
		var sorted_slots: Array = slots.keys()
		sorted_slots.sort()
		var new_abils: Array[int] = []
		for sl in sorted_slots:
			new_abils.append(int(slots[sl]))
		target["abilities"] = new_abils
		target["hidden_ability_id"] = hid
		if new_abils != old_abils or hid != old_hid:
			if is_sp:
				rollback_ability_species += 1

	var rollback_type_species := 0
	var type_past_by_pid := {}
	var type_min_gen := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_types_past.csv")):
		var pid := int(r.get("pokemon_id", "0"))
		var g := int(r.get("generation_id", "0"))
		if pid <= 0 or g < 8:
			continue
		if not type_min_gen.has(pid) or g < int(type_min_gen[pid]):
			type_min_gen[pid] = g
			type_past_by_pid[pid] = [r]
		elif g == int(type_min_gen[pid]):
			(type_past_by_pid[pid] as Array).append(r)
	var type_pids := type_past_by_pid.keys()
	type_pids.sort()
	for pid_var in type_pids:
		var pid := int(pid_var)
		var is_sp := pid >= 1 and pid <= 905 and species_out.has(str(pid))
		var is_bf := (not is_sp) and battle_forms_out.has(str(pid))
		var is_gf := (not is_sp) and (not is_bf) and GENDER_FORM_DEX_BY_PID.has(pid) and gender_forms_out.has(str(GENDER_FORM_DEX_BY_PID[pid]))
		if not is_sp and not is_bf and not is_gf:
			continue
		var target: Dictionary = species_out[str(pid)] if is_sp else (battle_forms_out[str(pid)] if is_bf else gender_forms_out[str(GENDER_FORM_DEX_BY_PID[pid])])
		var pairs: Array = []
		for r_var in (type_past_by_pid[pid] as Array):
			var r: Dictionary = r_var
			var tid := int(r.get("type_id", "0"))
			var sl := int(r.get("slot", "1"))
			if types_by_id.has(tid):
				pairs.append([sl, str(types_by_id[tid])])
		pairs.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
		var new_types: Array[String] = []
		for p in pairs:
			new_types.append(str(p[1]))
		if not new_types.is_empty() and new_types != target.get("types", []):
			target["types"] = new_types
			if is_sp:
				rollback_type_species += 1

	var rollback_stat_species := 0
	var rollback_stat_forms := 0
	var stat_past_by_pid := {}
	var stat_min_gen := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_stats_past.csv")):
		var pid := int(r.get("pokemon_id", "0"))
		var g := int(r.get("generation_id", "0"))
		if pid <= 0 or g < 8:
			continue
		if not stat_min_gen.has(pid) or g < int(stat_min_gen[pid]):
			stat_min_gen[pid] = g
			stat_past_by_pid[pid] = [r]
		elif g == int(stat_min_gen[pid]):
			(stat_past_by_pid[pid] as Array).append(r)
	var stat_pids := stat_past_by_pid.keys()
	stat_pids.sort()
	for pid_var in stat_pids:
		var pid := int(pid_var)
		var is_sp := pid >= 1 and pid <= 905 and species_out.has(str(pid))
		var is_bf := (not is_sp) and battle_forms_out.has(str(pid))
		var is_gf := (not is_sp) and (not is_bf) and GENDER_FORM_DEX_BY_PID.has(pid) and gender_forms_out.has(str(GENDER_FORM_DEX_BY_PID[pid]))
		if not is_sp and not is_bf and not is_gf:
			continue
		var target: Dictionary = species_out[str(pid)] if is_sp else (battle_forms_out[str(pid)] if is_bf else gender_forms_out[str(GENDER_FORM_DEX_BY_PID[pid])])
		var bs: Dictionary = (target.get("base_stats", {}) as Dictionary).duplicate()
		var ev_map: Dictionary = (target.get("ev_yield", {}) as Dictionary).duplicate() if target.has("ev_yield") else {}
		var changed := false
		for r_var in (stat_past_by_pid[pid] as Array):
			var r: Dictionary = r_var
			var sid := int(r.get("stat_id", "0"))
			if not STAT_KEY_BY_ID.has(sid):
				continue
			var skey: String = STAT_KEY_BY_ID[sid]
			var new_val := int(r.get("base_stat", "0"))
			if int(bs.get(skey, -1)) != new_val:
				bs[skey] = new_val
				changed = true
			var eff_str := str(r.get("effort", "")).strip_edges()
			if target.has("ev_yield") and eff_str != "":
				ev_map[skey] = int(eff_str)
		target["base_stats"] = bs
		if target.has("ev_yield"):
			target["ev_yield"] = ev_map
		if changed:
			if is_sp:
				rollback_stat_species += 1
			else:
				rollback_stat_forms += 1

	print("GEN8_ROLLBACK moves=%d ability_species=%d type_species=%d stat_species=%d stat_forms=%d" % [
		rollback_moves, rollback_ability_species, rollback_type_species, rollback_stat_species, rollback_stat_forms
	])

	# 9. Stream pokemon_moves.csv for level-up (method 1) and machine/TM (method 4)
	#    learnsets across priority [20, 24, 23, 19, 18]
	var allowed_vgs := {20: true, 24: true, 23: true, 19: true, 18: true}
	var per_dex_vg_moves := {}
	var per_dex_vg_tm_moves := {}
	var pm_fh := FileAccess.open(csv_dir.path_join("pokemon_moves.csv"), FileAccess.READ)
	if pm_fh == null:
		return {"ok": false, "error": "Cannot open pokemon_moves.csv"}
	if not pm_fh.eof_reached():
		pm_fh.get_csv_line() # skip header
	while not pm_fh.eof_reached():
		var row := pm_fh.get_csv_line()
		if row.size() < 5:
			continue
		var method_str := row[3]
		if method_str != "1" and method_str != "4":
			continue
		var vg := int(row[1])
		if not allowed_vgs.has(vg):
			continue
		var pid := int(row[0])
		if (pid < 1 or pid > 905) and not (pid in GENDER_FORM_LEARNSET_PIDS):
			continue
		var mid := int(row[2])
		if not valid_move_ids.has(mid):
			continue
		if method_str == "1":
			var lvl := int(row[4])
			var ord := int(row[5]) if (row.size() > 5 and row[5] != "") else 0
			if not per_dex_vg_moves.has(pid):
				per_dex_vg_moves[pid] = {}
			var vg_map: Dictionary = per_dex_vg_moves[pid]
			if not vg_map.has(vg):
				vg_map[vg] = []
			vg_map[vg].append([lvl, ord, mid])
		else:
			if not per_dex_vg_tm_moves.has(pid):
				per_dex_vg_tm_moves[pid] = {}
			var tm_vg_map: Dictionary = per_dex_vg_tm_moves[pid]
			if not tm_vg_map.has(vg):
				tm_vg_map[vg] = {}
			(tm_vg_map[vg] as Dictionary)[mid] = true
	pm_fh.close()

	var learnsets_out := {}
	var tm_learnsets_out := {}
	var tm_species_count := 0
	for dex in range(1, 906):
		var vg_map: Dictionary = per_dex_vg_moves.get(dex, {})
		var chosen_list: Array = []
		for vg in LEARNSET_VG_PRIORITY:
			if vg_map.has(vg):
				chosen_list = vg_map[vg]
				break
		chosen_list.sort_custom(func(a, b):
			if int(a[0]) != int(b[0]):
				return int(a[0]) < int(b[0])
			if int(a[1]) != int(b[1]):
				return int(a[1]) < int(b[1])
			return int(a[2]) < int(b[2])
		)
		var formatted: Array = []
		var seen := {}
		for item in chosen_list:
			var key := "%d_%d" % [int(item[0]), int(item[2])]
			if seen.has(key):
				continue
			seen[key] = true
			formatted.append({"level": int(item[0]), "move_id": int(item[2])})
		learnsets_out[str(dex)] = formatted

		var tm_vg_map: Dictionary = per_dex_vg_tm_moves.get(dex, {})
		var tm_ids: Array[int] = []
		for vg in LEARNSET_VG_PRIORITY:
			if tm_vg_map.has(vg):
				for mid_key in (tm_vg_map[vg] as Dictionary).keys():
					tm_ids.append(int(mid_key))
				break
		tm_ids.sort()
		tm_learnsets_out[str(dex)] = tm_ids
		if not tm_ids.is_empty():
			tm_species_count += 1

	# Female battle-form learnsets (Item 99 / F117): 10025 (#678 F), 10186 (#876 F); 10248 (#902 F) falls back to 902.
	for gf_pid in GENDER_FORM_LEARNSET_PIDS:
		var gf_vg_map: Dictionary = per_dex_vg_moves.get(gf_pid, {})
		var gf_chosen: Array = []
		for vg in LEARNSET_VG_PRIORITY:
			if gf_vg_map.has(vg):
				gf_chosen = gf_vg_map[vg]
				break
		if not gf_chosen.is_empty():
			gf_chosen.sort_custom(func(a, b):
				if int(a[0]) != int(b[0]):
					return int(a[0]) < int(b[0])
				if int(a[1]) != int(b[1]):
					return int(a[1]) < int(b[1])
				return int(a[2]) < int(b[2])
			)
			var gf_fmt: Array = []
			var gf_seen := {}
			for item in gf_chosen:
				var key := "%d_%d" % [int(item[0]), int(item[2])]
				if gf_seen.has(key):
					continue
				gf_seen[key] = true
				gf_fmt.append({"level": int(item[0]), "move_id": int(item[2])})
			learnsets_out[str(gf_pid)] = gf_fmt
		var gf_tm_map: Dictionary = per_dex_vg_tm_moves.get(gf_pid, {})
		var gf_tm_ids: Array[int] = []
		for vg in LEARNSET_VG_PRIORITY:
			if gf_tm_map.has(vg):
				for mid_key in (gf_tm_map[vg] as Dictionary).keys():
					gf_tm_ids.append(int(mid_key))
				break
		if not gf_tm_ids.is_empty():
			gf_tm_ids.sort()
			tm_learnsets_out[str(gf_pid)] = gf_tm_ids

	# 9b. Machines (version_group_id == 20: Sword/Shield TM + TR tables)
	var machines_by_item := {}
	var machines_by_move := {}
	for r in _read_csv_dicts(csv_dir.path_join("machines.csv")):
		if int(r.get("version_group_id", "0")) != 20:
			continue
		var iid := int(r.get("item_id", "0"))
		var mid := int(r.get("move_id", "0"))
		if iid <= 0 or not valid_move_ids.has(mid):
			continue
		machines_by_item[str(iid)] = mid
		var mkey := str(mid)
		if not machines_by_move.has(mkey):
			machines_by_move[mkey] = []
		if not (machines_by_move[mkey] as Array).has(iid):
			(machines_by_move[mkey] as Array).append(iid)
	for mkey in machines_by_move.keys():
		(machines_by_move[mkey] as Array).sort()
	var machines_out := {
		"version_group_id": 20,
		"by_item": machines_by_item,
		"by_move": machines_by_move,
	}

	# 10. Evolutions (keep all condition fields; relative_physical_stats is -1/0/1 or null when absent)
	var trigger_by_id := {}
	for r in _read_csv_dicts(csv_dir.path_join("evolution_triggers.csv")):
		trigger_by_id[int(r.get("id", "0"))] = str(r.get("identifier", "level-up"))

	var evolutions_out := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_evolution.csv")):
		var evolved_dex := int(r.get("evolved_species_id", "0"))
		if evolved_dex < 1 or evolved_dex > 905 or not species_out.has(str(evolved_dex)):
			continue
		var sp_entry: Dictionary = species_out[str(evolved_dex)]
		var from_dex := int(sp_entry.get("evolves_from_dex", 0))
		if from_dex < 1 or from_dex > 905:
			continue
		var trig_id := int(r.get("evolution_trigger_id", "1"))
		var min_lvl_str := str(r.get("minimum_level", ""))
		var trig_item_str := str(r.get("trigger_item_id", ""))
		var held_item_str := str(r.get("held_item_id", ""))
		var min_hap_str := str(r.get("minimum_happiness", ""))
		var known_move_str := str(r.get("known_move_id", ""))
		var known_type_str := str(r.get("known_move_type_id", ""))
		var gender_str := str(r.get("gender_id", ""))
		var tod := str(r.get("time_of_day", ""))
		var loc_str := str(r.get("location_id", ""))
		var beauty_str := str(r.get("minimum_beauty", ""))
		var aff_str := str(r.get("minimum_affection", ""))
		var rel_phys_str := str(r.get("relative_physical_stats", ""))
		var party_sp_str := str(r.get("party_species_id", ""))
		var party_type_str := str(r.get("party_type_id", ""))
		var trade_sp_str := str(r.get("trade_species_id", ""))
		var rain_str := str(r.get("needs_overworld_rain", ""))
		var upside_str := str(r.get("turn_upside_down", ""))
		var rock_str := str(r.get("near_special_rock", ""))
		var reg_str := str(r.get("region_id", ""))
		var req_form_str := str(r.get("required_pokemon_form_id", ""))
		var evo_form_str := str(r.get("evolved_pokemon_form_id", ""))
		var used_move_str := str(r.get("used_move_id", ""))
		var min_move_cnt_str := str(r.get("minimum_move_count", ""))
		var min_dmg_str := str(r.get("minimum_damage_taken", ""))
		var nat_mask_str := str(r.get("nature_bitmask", ""))
		var pct_str := str(r.get("percentage_chance", ""))
		var rel_phys_val: Variant = int(rel_phys_str) if rel_phys_str != "" else null
		var evo_rule := {
			"to_dex": evolved_dex,
			"trigger": str(trigger_by_id.get(trig_id, "level-up")),
			"minimum_level": int(min_lvl_str) if min_lvl_str != "" else 0,
			"trigger_item_id": int(trig_item_str) if trig_item_str != "" else 0,
			"held_item_id": int(held_item_str) if held_item_str != "" else 0,
			"minimum_happiness": int(min_hap_str) if min_hap_str != "" else 0,
			"known_move_id": int(known_move_str) if known_move_str != "" else 0,
			"known_move_type_id": int(known_type_str) if known_type_str != "" else 0,
			"gender_id": int(gender_str) if gender_str != "" else 0,
			"time_of_day": tod,
			"location_id": int(loc_str) if loc_str != "" else 0,
			"minimum_beauty": int(beauty_str) if beauty_str != "" else 0,
			"minimum_affection": int(aff_str) if aff_str != "" else 0,
			"relative_physical_stats": rel_phys_val,
			"party_species_id": int(party_sp_str) if party_sp_str != "" else 0,
			"party_type_id": int(party_type_str) if party_type_str != "" else 0,
			"trade_species_id": int(trade_sp_str) if trade_sp_str != "" else 0,
			"needs_overworld_rain": int(rain_str) == 1 if rain_str != "" else false,
			"turn_upside_down": int(upside_str) == 1 if upside_str != "" else false,
			"near_special_rock": int(rock_str) == 1 if rock_str != "" else false,
			"region_id": int(reg_str) if reg_str != "" else 0,
			"required_pokemon_form_id": int(req_form_str) if req_form_str != "" else 0,
			"evolved_pokemon_form_id": int(evo_form_str) if evo_form_str != "" else 0,
			"used_move_id": int(used_move_str) if used_move_str != "" else 0,
			"minimum_move_count": int(min_move_cnt_str) if min_move_cnt_str != "" else 0,
			"minimum_damage_taken": int(min_dmg_str) if min_dmg_str != "" else 0,
			"nature_bitmask": int(nat_mask_str) if nat_mask_str != "" else 0,
			"percentage_chance": int(pct_str) if pct_str != "" else 0,
		}
		var from_key := str(from_dex)
		if not evolutions_out.has(from_key):
			evolutions_out[from_key] = []
		evolutions_out[from_key].append(evo_rule)

	# 11. Items
	var cat_by_id := {}
	for r in _read_csv_dicts(csv_dir.path_join("item_categories.csv")):
		cat_by_id[int(r.get("id", "0"))] = {
			"pocket_id": int(r.get("pocket_id", "0")),
			"identifier": str(r.get("identifier", "")),
		}
	var items_out := {}
	for r in _read_csv_dicts(csv_dir.path_join("items.csv")):
		var iid := int(r.get("id", "0"))
		if iid <= 0:
			continue
		var cid := int(r.get("category_id", "0"))
		var cinfo: Dictionary = cat_by_id.get(cid, {})
		var fp_str := str(r.get("fling_power", ""))
		items_out[str(iid)] = {
			"id": iid,
			"category_id": cid,
			"pocket_id": int(cinfo.get("pocket_id", 0)),
			"category": str(cinfo.get("identifier", "")),
			"cost": int(r.get("cost", "0")),
			"fling_power": int(fp_str) if fp_str != "" else 0,
		}

	# 12. English Names (local_language_id == 9)
	var en_species := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_species_names.csv")):
		if str(r.get("local_language_id", "")) == "9":
			var sid := int(r.get("pokemon_species_id", "0"))
			if sid >= 1 and sid <= 905:
				en_species[str(sid)] = str(r.get("name", ""))

	var en_forms := {}
	for r in _read_csv_dicts(csv_dir.path_join("pokemon_form_names.csv")):
		if str(r.get("local_language_id", "")) == "9":
			var fid := int(r.get("pokemon_form_id", "0"))
			var pname := str(r.get("pokemon_name", ""))
			var fname := str(r.get("form_name", ""))
			en_forms[str(fid)] = pname if pname != "" else fname

	var en_moves := {}
	for r in _read_csv_dicts(csv_dir.path_join("move_names.csv")):
		if str(r.get("local_language_id", "")) == "9":
			var mid := int(r.get("move_id", "0"))
			if valid_move_ids.has(mid):
				en_moves[str(mid)] = str(r.get("name", ""))

	var en_abilities := {}
	for r in _read_csv_dicts(csv_dir.path_join("ability_names.csv")):
		if str(r.get("local_language_id", "")) == "9":
			var aid := int(r.get("ability_id", "0"))
			if aid > 0 and aid < 10000:
				en_abilities[str(aid)] = str(r.get("name", ""))

	var en_items := {}
	for r in _read_csv_dicts(csv_dir.path_join("item_names.csv")):
		if str(r.get("local_language_id", "")) == "9":
			var iid := int(r.get("item_id", "0"))
			if iid > 0:
				en_items[str(iid)] = str(r.get("name", ""))

	var en_types := {}
	for r in _read_csv_dicts(csv_dir.path_join("type_names.csv")):
		if str(r.get("local_language_id", "")) == "9":
			var tid := int(r.get("type_id", "0"))
			if tid >= 1 and tid <= 18:
				en_types[str(tid)] = str(r.get("name", ""))

	var species_doc := {
		"species": species_out,
		"mega_forms": mega_forms_by_pid,
		"gender_forms": gender_forms_out,
	}
	var data_dir := staging_dir.path_join("data")
	var text_dir := staging_dir.path_join("text").path_join("en")
	if not _write_json_file(data_dir.path_join("species.json"), species_doc):
		return {"ok": false, "error": "Failed to write data/species.json"}
	if not _write_json_file(data_dir.path_join("learnsets.json"), learnsets_out):
		return {"ok": false, "error": "Failed to write data/learnsets.json"}
	if not _write_json_file(data_dir.path_join("tm_learnsets.json"), tm_learnsets_out):
		return {"ok": false, "error": "Failed to write data/tm_learnsets.json"}
	if not _write_json_file(data_dir.path_join("machines.json"), machines_out):
		return {"ok": false, "error": "Failed to write data/machines.json"}
	if not _write_json_file(data_dir.path_join("battle_forms.json"), battle_forms_out):
		return {"ok": false, "error": "Failed to write data/battle_forms.json"}
	if not _write_json_file(data_dir.path_join("moves.json"), moves_out):
		return {"ok": false, "error": "Failed to write data/moves.json"}
	if not _write_json_file(data_dir.path_join("evolutions.json"), evolutions_out):
		return {"ok": false, "error": "Failed to write data/evolutions.json"}
	if not _write_json_file(data_dir.path_join("items.json"), items_out):
		return {"ok": false, "error": "Failed to write data/items.json"}
	var item_bw_numbers := _compile_item_bw_numbers(csv_dir.path_join("item_game_indices.csv"))
	if not _write_json_file(data_dir.path_join("item_bw_numbers.json"), item_bw_numbers):
		return {"ok": false, "error": "Failed to write data/item_bw_numbers.json"}

	if not _write_json_file(text_dir.path_join("species.json"), en_species):
		return {"ok": false, "error": "Failed to write text/en/species.json"}
	if not _write_json_file(text_dir.path_join("forms.json"), en_forms):
		return {"ok": false, "error": "Failed to write text/en/forms.json"}
	if not _write_json_file(text_dir.path_join("moves.json"), en_moves):
		return {"ok": false, "error": "Failed to write text/en/moves.json"}
	if not _write_json_file(text_dir.path_join("abilities.json"), en_abilities):
		return {"ok": false, "error": "Failed to write text/en/abilities.json"}
	if not _write_json_file(text_dir.path_join("items.json"), en_items):
		return {"ok": false, "error": "Failed to write text/en/items.json"}
	var en_item_text := _compile_item_flavor_text(csv_dir.path_join("item_flavor_text.csv"))
	if not _write_json_file(text_dir.path_join("item_text.json"), en_item_text):
		return {"ok": false, "error": "Failed to write text/en/item_text.json"}
	if not _write_json_file(text_dir.path_join("types.json"), en_types):
		return {"ok": false, "error": "Failed to write text/en/types.json"}

	return {
		"ok": true,
		"source_commit": source_commit,
		"species_count": species_out.size(),
		"mega_form_count": mega_form_count,
		"battle_form_count": battle_forms_out.size(),
		"gender_form_count": gender_forms_out.size(),
		"move_count": moves_out.size(),
		"item_text_count": en_item_text.size(),
		"item_bw_number_count": item_bw_numbers.size(),
		"tm_species_count": tm_species_count,
		"machine_count": machines_by_item.size(),
		"gen8_rollback": {
			"moves": rollback_moves,
			"ability_species": rollback_ability_species,
			"type_species": rollback_type_species,
			"stat_species": rollback_stat_species,
			"stat_forms": rollback_stat_forms,
		},
	}


static func audit_evolutions(evolutions_doc: Dictionary) -> Dictionary:
	var no_cond_rows: Array = []
	for from_key in evolutions_doc.keys():
		var rules: Variant = evolutions_doc[from_key]
		if not (rules is Array):
			continue
		for r_var in rules:
			if not (r_var is Dictionary):
				continue
			var r: Dictionary = r_var
			if str(r.get("trigger", "")) != "level-up":
				continue
			var rel_phys: Variant = r.get("relative_physical_stats", null)
			var has_cond := (
				int(r.get("minimum_level", 0)) > 0
				or int(r.get("held_item_id", 0)) > 0
				or int(r.get("minimum_happiness", 0)) > 0
				or int(r.get("known_move_id", 0)) > 0
				or int(r.get("known_move_type_id", 0)) > 0
				or int(r.get("gender_id", 0)) > 0
				or str(r.get("time_of_day", "")) != ""
				or int(r.get("location_id", 0)) > 0
				or int(r.get("minimum_beauty", 0)) > 0
				or int(r.get("minimum_affection", 0)) > 0
				or rel_phys != null
				or int(r.get("party_species_id", 0)) > 0
				or int(r.get("party_type_id", 0)) > 0
				or int(r.get("trade_species_id", 0)) > 0
				or bool(r.get("needs_overworld_rain", false))
				or bool(r.get("turn_upside_down", false))
			)
			if not has_cond:
				no_cond_rows.append({"from_dex": int(from_key), "to_dex": int(r.get("to_dex", 0))})

	# Species #236 has three branch targets (106, 107, 237) distinguished by relative_physical_stats (1, -1, 0).
	var branch_rows: Variant = evolutions_doc.get("236", [])
	var sigs: Array = []
	var rel_vals: Array = []
	if branch_rows is Array:
		for r_var in branch_rows:
			if r_var is Dictionary:
				var d: Dictionary = (r_var as Dictionary).duplicate(true)
				d.erase("to_dex")
				sigs.append(JSON.stringify(d))
				rel_vals.append(r_var.get("relative_physical_stats", null))
	var rows_identical := sigs.size() >= 2
	if rows_identical:
		for i in range(1, sigs.size()):
			if sigs[i] != sigs[0]:
				rows_identical = false
				break
	return {
		"level_up_rows_without_condition": no_cond_rows.size(),
		"no_condition_rows": no_cond_rows,
		"stat_split_rows_count": sigs.size(),
		"stat_split_rows_identical": rows_identical,
		"stat_split_relative_physical_stats": rel_vals,
	}
