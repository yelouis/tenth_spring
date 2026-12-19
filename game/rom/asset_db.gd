class_name AssetDB
extends RefCounted

## Runtime Asset Seam over user://rom_cache/ and repo-safe configs (Item 8, Item 45).
## Contract: docs/design_rom_asset_pipeline.md §6, §10 & docs/implementation_plan_rom_importer.md §5.
## No module outside game/rom/ reads user://rom_cache/ directly.

const GbaM4aRendererRef := preload("res://rom/gba_m4a_renderer.gd")

const DEFAULT_CACHE_DIR := "user://rom_cache"
const MIN_DATA_IMPORTER_VERSION := 5
const MAX_SPECIES_DEX := 905
const BATTLE_FORM_BASE_DEX := {
	421: 421, 716: 716, 10013: 351, 10014: 351, 10015: 351,
	10017: 555, 10018: 648, 10026: 681, 10117: 658, 10120: 718,
	10127: 746, 10136: 774, 10143: 778, 10178: 555, 10182: 845,
	10183: 845, 10185: 875, 10187: 877, 10188: 888, 10189: 889,
}
const FEMALE_FORM_BASE_DEX := {10025: 678, 10186: 876, 10248: 902}
const DEFAULT_BATTLE_OVERRIDES_PATH := "res://config/battle_data_overrides.json"
const BATTLE_MOVE_META_PATH := "res://config/battle_move_meta_gen8.json"
const BATTLE_ABILITY_META_PATH := "res://config/battle_ability_meta_gen8.json"
const BATTLE_ITEM_META_PATH := "res://config/battle_item_meta_gen8.json"
const REQUIRED_DATA_FILES_V2 := [
	"data/species.json",
	"data/learnsets.json",
	"data/tm_learnsets.json",
	"data/machines.json",
	"data/battle_forms.json",
	"data/moves.json",
	"data/evolutions.json",
	"data/items.json",
	"data/item_bw_numbers.json",
	"text/en/item_text.json",
]
const TYPE_CHART_PATH := "res://config/type_chart.json"
const FAN_SPRITE_CREDITS_PATH := "res://config/fan_sprite_credits.json"
const BATTLE_BACKGROUNDS_PATH := "res://config/battle_backgrounds.json"
const TEXTURE_LRU_CAPACITY := 64

const KIND_TO_FILE := {
	"species": "species.json",
	"form": "forms.json",
	"forms": "forms.json",
	"move": "moves.json",
	"moves": "moves.json",
	"ability": "abilities.json",
	"abilities": "abilities.json",
	"item": "items.json",
	"items": "items.json",
	"type": "types.json",
	"types": "types.json",
}

# Hardcoded Mega form -> pokemon_id lookup from fan_sprite_credits.json so sprite_front(dex, shiny, "mega")
# works even before data/species.json is loaded.
static var _credits_cache: Dictionary = {}
static var _type_chart_cache: Dictionary = {}
static var _move_meta_cache: Dictionary = {}
static var _ability_meta_cache: Dictionary = {}
static var _item_meta_cache: Dictionary = {}
static var _nfe_set_by_dir: Dictionary = {}
static var _json_cache_by_dir: Dictionary = {}
static var _texture_lru_map: Dictionary = {}
static var _texture_lru_order: Array[String] = []
static var _silhouette_cache: Dictionary = {}
static var _tile_atlas_cache: Dictionary = {}
static var _battle_bg_table_cache: Dictionary = {}
static var _battle_ui_tex_cache: Dictionary = {}
static var _battle_ui_font_cache: Dictionary = {}
static var _battle_audio_cache: Dictionary = {}
static var _ogg_crc_table: PackedInt64Array = PackedInt64Array()

static func clear_tile_atlas_cache() -> void:
	_tile_atlas_cache.clear()

static func tile_atlas(cache_dir: String = DEFAULT_CACHE_DIR) -> Variant:
	var norm := cache_dir.strip_edges().trim_suffix("/")
	if norm.is_empty():
		norm = DEFAULT_CACHE_DIR
	if _tile_atlas_cache.has(norm):
		return _tile_atlas_cache[norm]

	var abs_dir := ProjectSettings.globalize_path(norm)
	var png_path := abs_dir.path_join("tiles/emerald_v1.png")
	var json_path := abs_dir.path_join("tiles/emerald_v1.json")
	var indoor_png_path := abs_dir.path_join("tiles/emerald_indoor_v1.png")
	var indoor_json_path := abs_dir.path_join("tiles/emerald_indoor_v1.json")
	var out_fx_png_path := abs_dir.path_join("tiles/emerald_outdoor_fx_v1.png")
	var out_fx_json_path := abs_dir.path_join("tiles/emerald_outdoor_fx_v1.json")
	var ppl_png_path := abs_dir.path_join("tiles/emerald_people_v1.png")
	var ppl_json_path := abs_dir.path_join("tiles/emerald_people_v1.json")
	var pl_png_path := abs_dir.path_join("tiles/emerald_player_v1.png")
	var pl_json_path := abs_dir.path_join("tiles/emerald_player_v1.json")
	var fe_png_path := abs_dir.path_join("tiles/emerald_field_effects_v1.png")
	var fe_json_path := abs_dir.path_join("tiles/emerald_field_effects_v1.json")

	if not FileAccess.file_exists(png_path) or not FileAccess.file_exists(json_path):
		return null

	var png_bytes := FileAccess.get_file_as_bytes(png_path)
	if png_bytes.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(png_bytes) != OK or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not (parsed is Dictionary):
		return null
	var result := {"texture": tex, "json": parsed}
	var extras := [
		["indoor", indoor_png_path, indoor_json_path],
		["outdoor_fx", out_fx_png_path, out_fx_json_path],
		["people", ppl_png_path, ppl_json_path],
		["player", pl_png_path, pl_json_path],
		["field_effects", fe_png_path, fe_json_path],
	]
	for pair_v in extras:
		var prefix := str(pair_v[0])
		var epng := str(pair_v[1])
		var ejson := str(pair_v[2])
		if FileAccess.file_exists(epng) and FileAccess.file_exists(ejson):
			var ebytes := FileAccess.get_file_as_bytes(epng)
			var eimg := Image.new()
			if not ebytes.is_empty() and eimg.load_png_from_buffer(ebytes) == OK and not eimg.is_empty():
				eimg.convert(Image.FORMAT_RGBA8)
				var eparsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ejson))
				if eparsed is Dictionary:
					result[prefix + "_texture"] = ImageTexture.create_from_image(eimg)
					result[prefix + "_json"] = eparsed
	_tile_atlas_cache[norm] = result
	return result

static func indoor_tile_atlas(cache_dir: String = DEFAULT_CACHE_DIR) -> Variant:
	var base: Variant = tile_atlas(cache_dir)
	if not (base is Dictionary):
		return null
	var d: Dictionary = base
	if not d.has("indoor_texture") or not d.has("indoor_json"):
		return null
	return {"texture": d["indoor_texture"], "json": d["indoor_json"]}

static func outdoor_fixture_atlas(cache_dir: String = DEFAULT_CACHE_DIR) -> Variant:
	var base: Variant = tile_atlas(cache_dir)
	if not (base is Dictionary):
		return null
	var d: Dictionary = base
	if not d.has("outdoor_fx_texture") or not d.has("outdoor_fx_json"):
		return null
	return {"texture": d["outdoor_fx_texture"], "json": d["outdoor_fx_json"]}

static func people_sprite_atlas(cache_dir: String = DEFAULT_CACHE_DIR) -> Variant:
	var base: Variant = tile_atlas(cache_dir)
	if not (base is Dictionary):
		return null
	var d: Dictionary = base
	if not d.has("people_texture") or not d.has("people_json"):
		return null
	return {"texture": d["people_texture"], "json": d["people_json"]}

static func player_sprite_atlas(cache_dir: String = DEFAULT_CACHE_DIR) -> Variant:
	var base: Variant = tile_atlas(cache_dir)
	if not (base is Dictionary):
		return null
	var d: Dictionary = base
	if not d.has("player_texture") or not d.has("player_json"):
		return null
	return {"texture": d["player_texture"], "json": d["player_json"]}

static func field_effects_atlas(cache_dir: String = DEFAULT_CACHE_DIR) -> Variant:
	var base: Variant = tile_atlas(cache_dir)
	if not (base is Dictionary):
		return null
	var d: Dictionary = base
	if not d.has("field_effects_texture") or not d.has("field_effects_json"):
		return null
	return {"texture": d["field_effects_texture"], "json": d["field_effects_json"]}

static func clear_memory_cache() -> void:
	_json_cache_by_dir.clear()
	_move_meta_cache = {}
	_ability_meta_cache = {}
	_item_meta_cache = {}
	_nfe_set_by_dir.clear()
	_texture_lru_map.clear()
	_texture_lru_order.clear()
	_tile_atlas_cache.clear()
	_battle_bg_table_cache.clear()
	_battle_ui_tex_cache.clear()
	_battle_ui_font_cache.clear()
	_battle_audio_cache.clear()
	var ii_script := load("res://ui/item_icons.gd") if ResourceLoader.exists("res://ui/item_icons.gd") else null
	if ii_script != null:
		ii_script.call("clear_cache")

static func _norm_dir(cache_dir: String) -> String:
	var s := cache_dir.strip_edges().trim_suffix("/")
	return DEFAULT_CACHE_DIR if s == "" else s

static func battle_data_overrides(overrides_path: String = DEFAULT_BATTLE_OVERRIDES_PATH) -> Dictionary:
	var p := overrides_path.strip_edges()
	if p == "" or not FileAccess.file_exists(p):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return parsed if parsed is Dictionary else {}


static func _apply_move_overrides(moves_doc: Dictionary, overrides_path: String) -> void:
	var p := overrides_path.strip_edges()
	if p == "" or not FileAccess.file_exists(p):
		return
	var doc := battle_data_overrides(p)
	var moves_ov: Variant = doc.get("moves", {})
	if not (moves_ov is Dictionary):
		return
	for mid_key in (moves_ov as Dictionary).keys():
		var mid_str := str(mid_key)
		if not moves_doc.has(mid_str) or not (moves_doc[mid_str] is Dictionary):
			push_error("AssetDB battle_data_overrides: unknown move id %s" % mid_str)
			continue
		var entry: Variant = (moves_ov as Dictionary)[mid_key]
		if not (entry is Dictionary):
			continue
		var mv: Dictionary = moves_doc[mid_str]
		for field_var in (entry as Dictionary).keys():
			var field := str(field_var)
			if field == "was" or field == "why":
				continue
			if not mv.has(field):
				push_error("AssetDB battle_data_overrides: unknown field '%s' on move %s" % [field, mid_str])
				continue
			mv[field] = (entry as Dictionary)[field_var]


static func _load_cached_json(
	cache_dir: String,
	rel_path: String,
	overrides_path: String = DEFAULT_BATTLE_OVERRIDES_PATH
) -> Dictionary:
	var cdir := _norm_dir(cache_dir)
	var eff_ov := overrides_path.strip_edges() if rel_path == "data/moves.json" else ""
	var key := cdir + "/" + rel_path + ("|" + eff_ov if rel_path == "data/moves.json" else "")
	if _json_cache_by_dir.has(key):
		return _json_cache_by_dir[key]
	var full_path := cdir.path_join(rel_path)
	if not FileAccess.file_exists(full_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full_path))
	if parsed is Dictionary:
		if rel_path == "data/moves.json":
			_apply_move_overrides(parsed, eff_ov)
		_json_cache_by_dir[key] = parsed
		return parsed
	return {}

static func _load_manifest(cache_dir: String) -> Dictionary:
	var cdir := _norm_dir(cache_dir)
	var mpath := cdir.path_join("manifest.json")
	if not FileAccess.file_exists(mpath):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(mpath))
	return parsed if parsed is Dictionary else {}

static func is_rom_ready(cache_dir: String = DEFAULT_CACHE_DIR) -> bool:
	var man := _load_manifest(cache_dir)
	var rom_block: Variant = man.get("rom", null)
	if not (rom_block is Dictionary):
		return false
	return int(rom_block.get("frontSpritesDecoded", 0)) == 649 and int(rom_block.get("backSpritesDecoded", 0)) == 649

static func is_data_outdated(cache_dir: String = DEFAULT_CACHE_DIR) -> bool:
	var man := _load_manifest(cache_dir)
	var dp_block: Variant = man.get("dataPack", null)
	if not (dp_block is Dictionary):
		return false
	if int(man.get("importerVersion", 0)) < MIN_DATA_IMPORTER_VERSION:
		return true
	var cdir := _norm_dir(cache_dir)
	for rel in REQUIRED_DATA_FILES_V2:
		if not FileAccess.file_exists(cdir.path_join(rel)):
			return true
	return false

static func is_data_ready(cache_dir: String = DEFAULT_CACHE_DIR) -> bool:
	var man := _load_manifest(cache_dir)
	var dp_block: Variant = man.get("dataPack", null)
	if not (dp_block is Dictionary):
		return false
	if is_data_outdated(cache_dir):
		return false
	return int(dp_block.get("speciesCount", 0)) == 905 and int(dp_block.get("moveCount", 0)) == 778

static func data_status(cache_dir: String = DEFAULT_CACHE_DIR) -> Dictionary:
	var man := _load_manifest(cache_dir)
	var dp_block: Variant = man.get("dataPack", null)
	var ver := int(man.get("importerVersion", 0))
	if not (dp_block is Dictionary):
		return {
			"ready": false,
			"outdated": false,
			"importer_version": ver,
			"required_version": MIN_DATA_IMPORTER_VERSION,
			"status": "unimported",
			"message": "Data pack not imported.",
		}
	var outdated := is_data_outdated(cache_dir)
	var ready := is_data_ready(cache_dir)
	var out: Dictionary = (dp_block as Dictionary).duplicate(true)
	out["ready"] = ready
	out["outdated"] = outdated
	out["importer_version"] = ver
	out["required_version"] = MIN_DATA_IMPORTER_VERSION
	if outdated:
		out["status"] = "outdated"
		if ver < MIN_DATA_IMPORTER_VERSION:
			out["message"] = "Data cache is outdated (v%d < v%d) — re-run the data import." % [ver, MIN_DATA_IMPORTER_VERSION]
		else:
			out["message"] = "Data cache is outdated (missing required files) — re-run the data import."
	elif ready:
		out["status"] = "ready"
		out["message"] = ""
	else:
		out["status"] = "incomplete"
		out["message"] = "Data cache is incomplete — re-run the data import."
	return out

static func rom_status(cache_dir: String = DEFAULT_CACHE_DIR) -> Dictionary:
	var man := _load_manifest(cache_dir)
	var rom_block: Variant = man.get("rom", null)
	if rom_block is Dictionary:
		var out: Dictionary = (rom_block as Dictionary).duplicate(true)
		out["ready"] = is_rom_ready(cache_dir)
		return out
	return {"ready": false, "status": "unimported", "notice": ""}

static func _ensure_credits_loaded() -> Dictionary:
	if not _credits_cache.is_empty():
		return _credits_cache
	if not FileAccess.file_exists(FAN_SPRITE_CREDITS_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FAN_SPRITE_CREDITS_PATH))
	if parsed is Dictionary:
		_credits_cache = parsed
	return _credits_cache

static func _resolve_mega_pokemon_id(dex: int, form: String) -> int:
	if dex >= 10033 and dex <= 10090:
		return dex
	var norm_form := form.strip_edges().to_lower()
	if norm_form == "":
		return 0
	var cred := _ensure_credits_loaded()
	var mega_map: Dictionary = cred.get("mega_form_credits", {})
	for pid_str in mega_map.keys():
		var entry: Dictionary = mega_map[pid_str]
		if int(entry.get("species_dex", 0)) == dex:
			var slot := str(entry.get("mega_slot", "default")).to_lower()
			if norm_form in ["mega", "default"] and slot in ["mega", "default", "x", "mega-x"]:
				return int(pid_str)
			if norm_form in ["mega-x", "x"] and slot in ["mega-x", "x"]:
				return int(pid_str)
			if norm_form in ["mega-y", "y"] and slot in ["mega-y", "y"]:
				return int(pid_str)
	return 0

static func species(dex: int, form: String = "", cache_dir: String = DEFAULT_CACHE_DIR) -> Dictionary:
	var doc := _load_cached_json(cache_dir, "data/species.json")
	if doc.is_empty():
		return {}
	var species_map: Dictionary = doc.get("species", {})
	var mega_map: Dictionary = doc.get("mega_forms", {})
	if dex >= 10033 and mega_map.has(str(dex)):
		var m_entry: Dictionary = mega_map[str(dex)]
		var base_dex := int(m_entry.get("species_dex", 0))
		var base_sp: Dictionary = (species_map.get(str(base_dex), {}) as Dictionary).duplicate(true)
		if base_sp.is_empty():
			return m_entry.duplicate(true)
		base_sp["pokemon_id"] = dex
		base_sp["form"] = str(m_entry.get("form", "mega"))
		base_sp["base_stats"] = (m_entry.get("base_stats", {}) as Dictionary).duplicate(true)
		base_sp["types"] = (m_entry.get("types", []) as Array).duplicate(true)
		base_sp["ability_id"] = int(m_entry.get("ability_id", 0))
		return base_sp

	if not species_map.has(str(dex)):
		return {}
	var out: Dictionary = (species_map[str(dex)] as Dictionary).duplicate(true)
	var norm_form := form.strip_edges().to_lower()
	if norm_form == "female":
		var gender_map: Dictionary = doc.get("gender_forms", {})
		var gf_var: Variant = gender_map.get(str(dex), null)
		if gf_var is Dictionary and not (gf_var as Dictionary).is_empty():
			var gf: Dictionary = gf_var
			out["pokemon_id"] = int(gf.get("pokemon_id", dex))
			out["form"] = "female"
			if gf.has("base_stats") and gf["base_stats"] is Dictionary and not (gf["base_stats"] as Dictionary).is_empty():
				out["base_stats"] = (gf["base_stats"] as Dictionary).duplicate(true)
			if gf.has("types") and gf["types"] is Array and not (gf["types"] as Array).is_empty():
				out["types"] = (gf["types"] as Array).duplicate(true)
			if gf.has("abilities") and gf["abilities"] is Array:
				out["abilities"] = (gf["abilities"] as Array).duplicate(true)
			if gf.has("hidden_ability_id"):
				out["hidden_ability_id"] = int(gf.get("hidden_ability_id", 0))
			if gf.has("ev_yield") and gf["ev_yield"] is Dictionary and not (gf["ev_yield"] as Dictionary).is_empty():
				out["ev_yield"] = (gf["ev_yield"] as Dictionary).duplicate(true)
			if int(gf.get("weight_hg", 0)) > 0:
				out["weight_hg"] = int(gf.get("weight_hg", 0))
			if int(gf.get("height_dm", 0)) > 0:
				out["height_dm"] = int(gf.get("height_dm", 0))
	elif norm_form != "":
		var m_list: Array = out.get("mega_forms", [])
		for m_var in m_list:
			if m_var is Dictionary:
				var mf: Dictionary = m_var
				if str(mf.get("form", "")).to_lower() == norm_form:
					out["pokemon_id"] = int(mf.get("pokemon_id", dex))
					out["form"] = norm_form
					out["base_stats"] = (mf.get("base_stats", {}) as Dictionary).duplicate(true)
					out["types"] = (mf.get("types", []) as Array).duplicate(true)
					out["ability_id"] = int(mf.get("ability_id", 0))
					break
	return out

static func _resolve_form_learnset_key(dex: int, form: String, cache_dir: String) -> String:
	var norm_form := form.strip_edges().to_lower()
	if norm_form == "female":
		var sp_doc := _load_cached_json(cache_dir, "data/species.json")
		var gf_var: Variant = (sp_doc.get("gender_forms", {}) as Dictionary).get(str(dex), null)
		if gf_var is Dictionary:
			var gf_pid := int((gf_var as Dictionary).get("pokemon_id", 0))
			if gf_pid > 0:
				return str(gf_pid)
	return str(dex)

static func learnset(dex: int, form: String = "", cache_dir: String = DEFAULT_CACHE_DIR) -> Array:
	var doc := _load_cached_json(cache_dir, "data/learnsets.json")
	var form_key := _resolve_form_learnset_key(dex, form, cache_dir)
	var arr: Variant = doc.get(form_key, [])
	if (not (arr is Array) or (arr as Array).is_empty()) and form_key != str(dex):
		arr = doc.get(str(dex), [])
	return (arr as Array).duplicate(true) if arr is Array else []

static func tm_learnset(dex: int, form: String = "", cache_dir: String = DEFAULT_CACHE_DIR) -> Array[int]:
	var doc := _load_cached_json(cache_dir, "data/tm_learnsets.json")
	var form_key := _resolve_form_learnset_key(dex, form, cache_dir)
	var arr: Variant = doc.get(form_key, [])
	if (not (arr is Array) or (arr as Array).is_empty()) and form_key != str(dex):
		arr = doc.get(str(dex), [])
	var out: Array[int] = []
	if arr is Array:
		for v in arr:
			out.append(int(v))
	return out

static func machines(cache_dir: String = DEFAULT_CACHE_DIR) -> Dictionary:
	var doc := _load_cached_json(cache_dir, "data/machines.json")
	if doc.is_empty():
		return {"version_group_id": 20, "by_item": {}, "by_move": {}}
	var by_item_out := {}
	var raw_by_item: Variant = doc.get("by_item", {})
	if raw_by_item is Dictionary:
		for k in (raw_by_item as Dictionary).keys():
			by_item_out[str(k)] = int((raw_by_item as Dictionary)[k])
	var by_move_out := {}
	var raw_by_move: Variant = doc.get("by_move", {})
	if raw_by_move is Dictionary:
		for k in (raw_by_move as Dictionary).keys():
			var ids: Array[int] = []
			var raw_list: Variant = (raw_by_move as Dictionary)[k]
			if raw_list is Array:
				for item_v in raw_list:
					ids.append(int(item_v))
			by_move_out[str(k)] = ids
	return {
		"version_group_id": int(doc.get("version_group_id", 20)),
		"by_item": by_item_out,
		"by_move": by_move_out,
	}

static func machine_move_for_item(item_id: int, cache_dir: String = DEFAULT_CACHE_DIR) -> int:
	var doc := _load_cached_json(cache_dir, "data/machines.json")
	var by_item: Variant = doc.get("by_item", {})
	if by_item is Dictionary and (by_item as Dictionary).has(str(item_id)):
		return int((by_item as Dictionary)[str(item_id)])
	return 0

static func battle_form(pokemon_id: int, cache_dir: String = DEFAULT_CACHE_DIR) -> Dictionary:
	var doc := _load_cached_json(cache_dir, "data/battle_forms.json")
	var entry: Variant = doc.get(str(pokemon_id), {})
	return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}

static func battle_forms(cache_dir: String = DEFAULT_CACHE_DIR) -> Dictionary:
	var doc := _load_cached_json(cache_dir, "data/battle_forms.json")
	return doc.duplicate(true)

static func evolutions(dex: int, cache_dir: String = DEFAULT_CACHE_DIR) -> Array:
	var doc := _load_cached_json(cache_dir, "data/evolutions.json")
	var arr: Variant = doc.get(str(dex), [])
	return (arr as Array).duplicate(true) if arr is Array else []

static func move(
	id: int,
	cache_dir: String = DEFAULT_CACHE_DIR,
	overrides_path: String = DEFAULT_BATTLE_OVERRIDES_PATH
) -> Dictionary:
	var doc := _load_cached_json(cache_dir, "data/moves.json", overrides_path)
	var entry: Variant = doc.get(str(id), {})
	return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}

static func _load_move_meta_doc(meta_path: String = BATTLE_MOVE_META_PATH) -> Dictionary:
	var p := meta_path.strip_edges()
	if p == "":
		p = BATTLE_MOVE_META_PATH
	if p == BATTLE_MOVE_META_PATH and not _move_meta_cache.is_empty():
		return _move_meta_cache
	if not FileAccess.file_exists(p):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not (parsed is Dictionary):
		return {}
	if p == BATTLE_MOVE_META_PATH:
		_move_meta_cache = parsed
	return parsed

static func move_meta_doc(meta_path: String = BATTLE_MOVE_META_PATH) -> Dictionary:
	return _load_move_meta_doc(meta_path).duplicate(true)

static func move_meta(move_id: int, meta_path: String = BATTLE_MOVE_META_PATH) -> Dictionary:
	var doc := _load_move_meta_doc(meta_path)
	var moves_map: Variant = doc.get("moves", {})
	if not (moves_map is Dictionary):
		return {}
	var entry: Variant = (moves_map as Dictionary).get(str(move_id), {})
	return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}

static func _load_ability_meta_doc(meta_path: String = BATTLE_ABILITY_META_PATH) -> Dictionary:
	var p := meta_path.strip_edges()
	if p == "":
		p = BATTLE_ABILITY_META_PATH
	if p == BATTLE_ABILITY_META_PATH and not _ability_meta_cache.is_empty():
		return _ability_meta_cache
	if not FileAccess.file_exists(p):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not (parsed is Dictionary):
		return {}
	if p == BATTLE_ABILITY_META_PATH:
		_ability_meta_cache = parsed
	return parsed

static func ability_meta_doc(meta_path: String = BATTLE_ABILITY_META_PATH) -> Dictionary:
	return _load_ability_meta_doc(meta_path).duplicate(true)

static func ability_meta(ability_id: int, meta_path: String = BATTLE_ABILITY_META_PATH) -> Dictionary:
	var doc := _load_ability_meta_doc(meta_path)
	var ab_map: Variant = doc.get("abilities", {})
	if not (ab_map is Dictionary):
		return {}
	var entry: Variant = (ab_map as Dictionary).get(str(ability_id), {})
	return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}

static func ability_has_flag(ability_id: int, flag: String, meta_path: String = BATTLE_ABILITY_META_PATH) -> bool:
	if ability_id <= 0 or flag == "":
		return false
	var doc := _load_ability_meta_doc(meta_path)
	var ab_map: Variant = doc.get("abilities", {})
	if not (ab_map is Dictionary):
		return false
	var entry: Variant = (ab_map as Dictionary).get(str(ability_id), null)
	if not (entry is Dictionary):
		return false
	var flags_v: Variant = (entry as Dictionary).get("flags", null)
	return flags_v is Array and (flags_v as Array).has(flag)

static func item(id: int, cache_dir: String = DEFAULT_CACHE_DIR) -> Dictionary:
	var doc := _load_cached_json(cache_dir, "data/items.json")
	var entry: Variant = doc.get(str(id), {})
	return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}

static func item_description(id: int, cache_dir: String = DEFAULT_CACHE_DIR) -> String:
	if id <= 0:
		return ""
	var doc := _load_cached_json(cache_dir, "text/en/item_text.json")
	return str(doc.get(str(id), "")).strip_edges()

static func _load_item_meta_doc(meta_path: String = BATTLE_ITEM_META_PATH) -> Dictionary:
	var p := meta_path.strip_edges()
	if p == "":
		p = BATTLE_ITEM_META_PATH
	if p == BATTLE_ITEM_META_PATH and not _item_meta_cache.is_empty():
		return _item_meta_cache
	if not FileAccess.file_exists(p):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not (parsed is Dictionary):
		return {}
	if p == BATTLE_ITEM_META_PATH:
		_item_meta_cache = parsed
	return parsed

static func item_meta_doc(meta_path: String = BATTLE_ITEM_META_PATH) -> Dictionary:
	return _load_item_meta_doc(meta_path).duplicate(true)

static func item_meta(item_id: int, meta_path: String = BATTLE_ITEM_META_PATH) -> Dictionary:
	var doc := _load_item_meta_doc(meta_path)
	var items_map: Variant = doc.get("items", {})
	if not (items_map is Dictionary):
		return {}
	var entry: Variant = (items_map as Dictionary).get(str(item_id), {})
	return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}

static func item_has_flag(item_id: int, flag: String, meta_path: String = BATTLE_ITEM_META_PATH) -> bool:
	if item_id <= 0 or flag == "":
		return false
	var doc := _load_item_meta_doc(meta_path)
	var items_map: Variant = doc.get("items", {})
	if not (items_map is Dictionary):
		return false
	var entry: Variant = (items_map as Dictionary).get(str(item_id), null)
	if not (entry is Dictionary):
		return false
	var flags_v: Variant = (entry as Dictionary).get("flags", null)
	return flags_v is Array and (flags_v as Array).has(flag)

static func is_nfe(species_dex: int, cache_dir: String = DEFAULT_CACHE_DIR) -> bool:
	if species_dex < 1 or species_dex > 905:
		return false
	var cdir := _norm_dir(cache_dir)
	if not _nfe_set_by_dir.has(cdir):
		var doc := _load_cached_json(cdir, "data/species.json")
		var sp_map: Variant = doc.get("species", {})
		if not (sp_map is Dictionary) or (sp_map as Dictionary).is_empty():
			return false
		var nfe_set := {}
		for k in (sp_map as Dictionary).keys():
			var dex_k := int(k)
			if dex_k < 1 or dex_k > 905:
				continue
			var sp_v: Variant = (sp_map as Dictionary)[k]
			if sp_v is Dictionary:
				var ev_from := int((sp_v as Dictionary).get("evolves_from_dex", 0))
				if ev_from > 0:
					nfe_set[ev_from] = true
		_nfe_set_by_dir[cdir] = nfe_set
	return bool((_nfe_set_by_dir[cdir] as Dictionary).get(species_dex, false))

static func _load_or_cache_texture(png_path: String) -> Texture2D:
	if _texture_lru_map.has(png_path):
		_texture_lru_order.erase(png_path)
		_texture_lru_order.append(png_path)
		return _texture_lru_map[png_path]
	if not FileAccess.file_exists(png_path):
		return null
	var bytes := FileAccess.get_file_as_bytes(png_path)
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return null
	var tex := ImageTexture.create_from_image(img)
	tex.set_meta("is_placeholder", false)
	tex.set_meta("sprite_pending", false)
	_texture_lru_map[png_path] = tex
	_texture_lru_order.append(png_path)
	while _texture_lru_order.size() > TEXTURE_LRU_CAPACITY:
		var evict_key: String = _texture_lru_order.pop_front()
		_texture_lru_map.erase(evict_key)
	return tex

static func _get_silhouette_texture(target_id: int) -> Texture2D:
	var bucket := posmod(target_id, 8)
	if _silhouette_cache.has(bucket):
		return _silhouette_cache[bucket]
	var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var fill_col := Color8(38 + bucket * 2, 44 + bucket * 2, 58 + bucket * 2, 235)
	var rim_col := Color8(84, 96, 122, 255)
	for y in range(18, 82):
		var dy := float(y - 50) / 30.0
		var half_w := int(sqrt(maxf(0.0, 1.0 - dy * dy)) * 24.0)
		for x in range(48 - half_w, 48 + half_w + 1):
			if x == 48 - half_w or x == 48 + half_w:
				img.set_pixel(x, y, rim_col)
			else:
				img.set_pixel(x, y, fill_col)
	var tex := ImageTexture.create_from_image(img)
	tex.set_meta("is_placeholder", true)
	tex.set_meta("sprite_pending", true)
	_silhouette_cache[bucket] = tex
	return tex

static func _resolve_sprite_target_id(dex: int, form: String) -> int:
	var mega_pid := _resolve_mega_pokemon_id(dex, form)
	if mega_pid > 0:
		return mega_pid
	return dex

static func _load_pokemon_sprite(
	dex: int,
	shiny: bool,
	form: String,
	cache_dir: String,
	is_back: bool,
	no_rom: bool
) -> Texture2D:
	var target_id := _resolve_sprite_target_id(dex, form)
	if no_rom and target_id >= 1 and target_id <= 649:
		return _get_silhouette_texture(target_id)
	var sub := ("back_shiny" if shiny else "back") if is_back else ("front_shiny" if shiny else "front")
	var cdir := _norm_dir(cache_dir)
	var p := cdir.path_join("sprites/%s/%d.png" % [sub, target_id])
	var tex := _load_or_cache_texture(p)
	if tex != null:
		return tex
	return _get_silhouette_texture(target_id)

static func sprite_front(
	dex: int,
	shiny: bool = false,
	form: String = "",
	cache_dir: String = DEFAULT_CACHE_DIR,
	no_rom: bool = false
) -> Texture2D:
	return _load_pokemon_sprite(dex, shiny, form, cache_dir, false, no_rom)

static func sprite_back(
	dex: int,
	shiny: bool = false,
	form: String = "",
	cache_dir: String = DEFAULT_CACHE_DIR,
	no_rom: bool = false
) -> Texture2D:
	return _load_pokemon_sprite(dex, shiny, form, cache_dir, true, no_rom)

static func item_bw_number(item_id: int, cache_dir: String = DEFAULT_CACHE_DIR) -> int:
	if item_id <= 0:
		return -1
	var doc := _load_cached_json(cache_dir, "data/item_bw_numbers.json")
	var key := str(item_id)
	return int(doc[key]) if doc.has(key) else -1

static func bw_item_icon(game_index: int, cache_dir: String = DEFAULT_CACHE_DIR) -> Texture2D:
	if game_index < 0:
		return null
	var cdir := _norm_dir(cache_dir)
	return _load_or_cache_texture(cdir.path_join("icons/items/bw/%d.png" % game_index))

static func item_icon(id: int, cache_dir: String = DEFAULT_CACHE_DIR, no_rom: bool = false) -> Texture2D:
	var ii_script := load("res://ui/item_icons.gd")
	if ii_script != null:
		return ii_script.call("icon_for", id, cache_dir, no_rom) as Texture2D
	return null

static func pokemon_box_icon(
	dex: int,
	cache_dir: String = DEFAULT_CACHE_DIR,
	no_rom: bool = false
) -> Texture2D:
	if no_rom or dex < 1 or dex > 649:
		return null
	var cdir := _norm_dir(cache_dir)
	var p := cdir.path_join("icons/pokemon_box/%d.png" % dex)
	return _load_or_cache_texture(p)

static func battle_background_table() -> Dictionary:
	if _battle_bg_table_cache.is_empty() and FileAccess.file_exists(BATTLE_BACKGROUNDS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BATTLE_BACKGROUNDS_PATH))
		if parsed is Dictionary: _battle_bg_table_cache = parsed
	return _battle_bg_table_cache

static func resolve_battle_background_id(zone_id: String, is_haunted_interior: bool = false) -> String:
	var doc := battle_background_table()
	if is_haunted_interior: return str(doc.get("haunted_interior_background", "building"))
	var zones: Dictionary = doc.get("zones", {}) if doc.get("zones") is Dictionary else {}
	return str(zones.get(zone_id.strip_edges().to_lower(), doc.get("default_background", "plain")))

static func battle_ui_texture(rel_path: String, cache_dir: String = DEFAULT_CACHE_DIR, no_rom: bool = false) -> Texture2D:
	if no_rom or rel_path.strip_edges().is_empty(): return null
	var cdir := _norm_dir(cache_dir); var key := cdir + "|" + rel_path
	if _battle_ui_tex_cache.has(key): return _battle_ui_tex_cache[key] as Texture2D
	var abs_p := ProjectSettings.globalize_path(cdir).path_join("battle_ui").path_join(rel_path)
	if not FileAccess.file_exists(abs_p): return null
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(abs_p)) != OK or img.is_empty(): return null
	img.convert(Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img); _battle_ui_tex_cache[key] = tex
	return tex

static func battle_ui_font_data(cache_dir: String = DEFAULT_CACHE_DIR, no_rom: bool = false) -> Dictionary:
	if no_rom: return {}
	var cdir := _norm_dir(cache_dir)
	if _battle_ui_font_cache.has(cdir): return _battle_ui_font_cache[cdir] as Dictionary
	var abs_f := ProjectSettings.globalize_path(cdir).path_join("battle_ui/font")
	var mpath := abs_f.path_join("font_metrics.json"); var npath := abs_f.path_join("font_normal.png")
	if not FileAccess.file_exists(mpath) or not FileAccess.file_exists(npath): return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(mpath))
	var img_n := Image.new()
	if not (parsed is Dictionary) or img_n.load_png_from_buffer(FileAccess.get_file_as_bytes(npath)) != OK or img_n.is_empty(): return {}
	img_n.convert(Image.FORMAT_RGBA8)
	var img_s := Image.new(); var spath := abs_f.path_join("font_small.png")
	if FileAccess.file_exists(spath) and img_s.load_png_from_buffer(FileAccess.get_file_as_bytes(spath)) == OK and not img_s.is_empty():
		img_s.convert(Image.FORMAT_RGBA8)
	else: img_s = img_n
	var out := {"metrics": parsed, "sheet_normal": img_n, "sheet_small": img_s}
	_battle_ui_font_cache[cdir] = out
	return out

static func battle_audio_stream(key: String, cache_dir: String = DEFAULT_CACHE_DIR, no_rom: bool = false) -> AudioStreamWAV:
	var k := key.strip_edges()
	if no_rom or k.is_empty():
		return null
	var cdir := _norm_dir(cache_dir)
	var ckey := cdir + "|" + k
	if _battle_audio_cache.has(ckey):
		return _battle_audio_cache[ckey] as AudioStreamWAV
	var man := _load_cached_json(cdir, "audio/audio_manifest.json")
	var meta: Dictionary = {}
	var rel := ""
	var norm_k := k.trim_suffix(".wav")
	for sect in ["bgm", "sfx", "cries"]:
		var grp: Variant = man.get(sect, null)
		if not (grp is Dictionary):
			continue
		var d: Dictionary = grp
		var sub_k := norm_k.trim_prefix(sect + "/")
		if d.has(norm_k) and d[norm_k] is Dictionary:
			meta = d[norm_k] as Dictionary
			rel = str(meta.get("rel_path", "%s/%s.wav" % [sect, norm_k]))
			break
		if d.has(sub_k) and d[sub_k] is Dictionary:
			meta = d[sub_k] as Dictionary
			rel = str(meta.get("rel_path", "%s/%s.wav" % [sect, sub_k]))
			break
	if rel.is_empty():
		if norm_k.contains("/"):
			rel = norm_k + ".wav"
		else:
			var base_a := ProjectSettings.globalize_path(cdir).path_join("audio")
			rel = "sfx/%s.wav" % norm_k if FileAccess.file_exists(base_a.path_join("sfx/%s.wav" % norm_k)) else "bgm/%s.wav" % norm_k
	var abs_p := ProjectSettings.globalize_path(cdir).path_join("audio").path_join(rel)
	var stream := GbaM4aRendererRef.load_wav_stream(abs_p, meta)
	if stream != null:
		_battle_audio_cache[ckey] = stream
	return stream

static func resolve_cry_base_dex(dex_or_pid: int, cache_dir: String = DEFAULT_CACHE_DIR) -> int:
	if dex_or_pid >= 1 and dex_or_pid <= MAX_SPECIES_DEX:
		return dex_or_pid
	if dex_or_pid < 10000:
		return 0
	var cdir := _norm_dir(cache_dir)
	var key := str(dex_or_pid)
	var bf_doc := _load_cached_json(cdir, "data/battle_forms.json")
	var bf_entry: Variant = bf_doc.get(key, null)
	if bf_entry is Dictionary:
		var bf_base := int((bf_entry as Dictionary).get("species_dex", 0))
		if bf_base >= 1 and bf_base <= MAX_SPECIES_DEX:
			return bf_base
	var sp_doc := _load_cached_json(cdir, "data/species.json")
	var mega_map: Variant = sp_doc.get("mega_forms", null)
	if mega_map is Dictionary and (mega_map as Dictionary).has(key):
		var me: Variant = (mega_map as Dictionary)[key]
		if me is Dictionary:
			var m_base := int((me as Dictionary).get("species_dex", 0))
			if m_base >= 1 and m_base <= MAX_SPECIES_DEX:
				return m_base
	var gender_map: Variant = sp_doc.get("gender_forms", null)
	if gender_map is Dictionary:
		for gk in (gender_map as Dictionary).keys():
			var ge: Variant = (gender_map as Dictionary)[gk]
			if ge is Dictionary and int((ge as Dictionary).get("pokemon_id", 0)) == dex_or_pid:
				var g_base := int((ge as Dictionary).get("species_dex", int(gk)))
				if g_base >= 1 and g_base <= MAX_SPECIES_DEX:
					return g_base
	var cred := _ensure_credits_loaded()
	var cred_mega: Variant = cred.get("mega_form_credits", null)
	if cred_mega is Dictionary and (cred_mega as Dictionary).has(key):
		var cm: Variant = (cred_mega as Dictionary)[key]
		if cm is Dictionary:
			var cm_base := int((cm as Dictionary).get("species_dex", 0))
			if cm_base >= 1 and cm_base <= MAX_SPECIES_DEX:
				return cm_base
	if FEMALE_FORM_BASE_DEX.has(dex_or_pid):
		return int(FEMALE_FORM_BASE_DEX[dex_or_pid])
	if BATTLE_FORM_BASE_DEX.has(dex_or_pid):
		return int(BATTLE_FORM_BASE_DEX[dex_or_pid])
	return 0

static func _ogg_crc32_page(raw: PackedByteArray, page_start: int, page_end: int) -> int:
	if _ogg_crc_table.size() != 256:
		_ogg_crc_table.resize(256)
		for i in range(256):
			var r: int = i << 24
			for _b in range(8):
				if (r & 0x80000000) != 0:
					r = ((r << 1) ^ 0x04C11DB7) & 0xFFFFFFFF
				else:
					r = (r << 1) & 0xFFFFFFFF
			_ogg_crc_table[i] = r
	var crc: int = 0
	var crc_off0 := page_start + 22
	var crc_off1 := page_start + 26
	for idx in range(page_start, page_end):
		var bv: int = 0 if (idx >= crc_off0 and idx < crc_off1) else int(raw[idx])
		var tidx: int = ((crc >> 24) ^ bv) & 0xFF
		crc = ((crc << 8) ^ (_ogg_crc_table[tidx] & 0xFFFFFFFF)) & 0xFFFFFFFF
	return crc

static func _has_vorbis_tag(pkt: PackedByteArray, pkt_type: int) -> bool:
	return pkt.size() >= 7 and pkt[0] == pkt_type and pkt[1] == 0x76 and pkt[2] == 0x6F \
		and pkt[3] == 0x72 and pkt[4] == 0x62 and pkt[5] == 0x69 and pkt[6] == 0x73

static func _is_valid_ogg_vorbis_bytes(raw: PackedByteArray) -> bool:
	var n := raw.size()
	if n < 58:
		return false
	var pos := 0
	var pages := 0
	var saw_bos := false
	var saw_eos := false
	var last_granule := 0
	var packets: Array[PackedByteArray] = []
	var cur_pkt := PackedByteArray()
	while pos < n:
		if pos + 27 > n:
			return false
		if raw[pos] != 0x4F or raw[pos + 1] != 0x67 or raw[pos + 2] != 0x67 or raw[pos + 3] != 0x53:
			return false
		if raw[pos + 4] != 0:
			return false
		var hdr_type := int(raw[pos + 5])
		var granule := raw.decode_s64(pos + 6)
		var stored_crc := raw.decode_u32(pos + 22) & 0xFFFFFFFF
		var n_segs := int(raw[pos + 26])
		var seg_end := pos + 27 + n_segs
		if seg_end > n:
			return false
		var body_len := 0
		for si in range(n_segs):
			body_len += int(raw[pos + 27 + si])
		var page_end := seg_end + body_len
		if page_end > n:
			return false
		if _ogg_crc32_page(raw, pos, page_end) != stored_crc:
			return false
		if pages == 0:
			if (hdr_type & 0x02) == 0:
				return false
			saw_bos = true
		if (hdr_type & 0x04) != 0:
			saw_eos = true
		if granule >= 0:
			last_granule = granule
		if packets.size() < 3:
			var bpos := seg_end
			for si in range(n_segs):
				var sl := int(raw[pos + 27 + si])
				if sl > 0:
					cur_pkt.append_array(raw.slice(bpos, bpos + sl))
					bpos += sl
				if sl < 255:
					packets.append(cur_pkt)
					cur_pkt = PackedByteArray()
					if packets.size() >= 3:
						break
		pages += 1
		pos = page_end
	if not saw_bos or not saw_eos or packets.size() < 3 or last_granule <= 0:
		return false
	var ident := packets[0]
	if ident.size() != 30 or not _has_vorbis_tag(ident, 1):
		return false
	var v_ver := ident.decode_u32(7)
	var channels := int(ident[11])
	var sample_rate := ident.decode_u32(12)
	if v_ver != 0 or channels < 1 or channels > 8 or sample_rate <= 0 or (int(ident[29]) & 1) == 0:
		return false
	return _has_vorbis_tag(packets[1], 3) and _has_vorbis_tag(packets[2], 5)

static func _load_ogg_cry_stream(abs_path: String) -> AudioStreamOggVorbis:
	if not FileAccess.file_exists(abs_path):
		return null
	var raw := FileAccess.get_file_as_bytes(abs_path)
	if not _is_valid_ogg_vorbis_bytes(raw):
		return null
	var stream := AudioStreamOggVorbis.load_from_file(abs_path)
	if stream == null or stream.packet_sequence == null or stream.get_length() <= 0.0:
		return null
	stream.loop = false
	return stream

static func pokemon_cry_stream(dex_id: int, cache_dir: String = DEFAULT_CACHE_DIR, no_rom: bool = false) -> AudioStream:
	if no_rom:
		return null
	var cdir := _norm_dir(cache_dir)
	var base_dex := resolve_cry_base_dex(dex_id, cdir)
	if base_dex < 1 or base_dex > MAX_SPECIES_DEX:
		return null
	var ckey := cdir + "|cry|" + str(base_dex)
	if _battle_audio_cache.has(ckey):
		return _battle_audio_cache[ckey] as AudioStream
	var cries_abs := ProjectSettings.globalize_path(cdir).path_join("audio/cries")
	var stream: AudioStream = null
	var wav_p := cries_abs.path_join("%d.wav" % base_dex)
	if FileAccess.file_exists(wav_p):
		stream = GbaM4aRendererRef.load_wav_stream(wav_p, {"loop_enabled": false})
	if stream == null:
		var ogg_p := cries_abs.path_join("%d.ogg" % base_dex)
		if FileAccess.file_exists(ogg_p):
			stream = _load_ogg_cry_stream(ogg_p)
	if stream != null:
		_battle_audio_cache[ckey] = stream
	return stream

static func name(kind: String, id: int, cache_dir: String = DEFAULT_CACHE_DIR) -> String:
	return display_name(kind, id, cache_dir)

static func display_name(kind: String, id: int, cache_dir: String = DEFAULT_CACHE_DIR) -> String:
	var k := kind.strip_edges().to_lower()
	var fname: String = str(KIND_TO_FILE.get(k, ""))
	if fname != "":
		var doc := _load_cached_json(cache_dir, "text/en/" + fname)
		var val := str(doc.get(str(id), ""))
		if val != "":
			return val
	if k == "species":
		return "#%03d" % id
	return "%s #%d" % [k.capitalize(), id]

static func credits(dex: int, form: String = "") -> Array[String]:
	var cred := _ensure_credits_loaded()
	var out: Array[String] = []
	var mega_pid := _resolve_mega_pokemon_id(dex, form)
	if mega_pid > 0:
		var mega_map: Dictionary = cred.get("mega_form_credits", {})
		var m_entry: Dictionary = mega_map.get(str(mega_pid), {})
		var artists: Array = m_entry.get("artists", [])
		for a in artists:
			out.append(str(a))
		return out
	if dex >= 650 and dex <= 905:
		var sp_map: Dictionary = cred.get("species_credits", {})
		var artists: Array = sp_map.get(str(dex), [])
		for a in artists:
			out.append(str(a))
	return out

static func type_chart() -> Dictionary:
	if not _type_chart_cache.is_empty():
		return _type_chart_cache
	if not FileAccess.file_exists(TYPE_CHART_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TYPE_CHART_PATH))
	if parsed is Dictionary:
		_type_chart_cache = parsed
	return _type_chart_cache

static func type_effectiveness(attack_type: String, defend_types: Array) -> float:
	var chart_doc := type_chart()
	var matrix: Dictionary = chart_doc.get("effectiveness", chart_doc.get("chart", {}))
	var atk_row: Dictionary = matrix.get(attack_type.strip_edges().to_lower(), {})
	var mult := 1.0
	for dt in defend_types:
		var def_key := str(dt).strip_edges().to_lower()
		if atk_row.has(def_key):
			mult *= float(atk_row[def_key])
	return mult
