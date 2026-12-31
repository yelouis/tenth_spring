class_name PcBoxScreen
extends "res://ui/sheet_screen.gd"

## game/scenes/pc_box_screen.gd — the PC Box, at home and as "Send to PC" from outside (Item 155, Decisions 115, 116 and 185)
## The team on the left, the box as a green field on the right, everything about the chosen Pokémon under them on one page.
## The page, its windows and its letters are sheet_screen.gd's; every change to the save goes through PcBoxService.

const PcBoxServiceRef := preload("res://home/pc_box_service.gd")
const StatsRef := preload("res://creatures/stats.gd")
const MintsRef := preload("res://creatures/mints.gd")
const NeighbourhoodsRef := preload("res://world/neighbourhoods.gd")

signal party_or_box_changed(action: String, result: Dictionary)

const BOX_COUNT: int = PcBoxServiceRef.PC_BOX_COUNT; const BOX_SLOTS: int = PcBoxServiceRef.PC_BOX_SLOTS
const BOX_COLS: int = 6; const BOX_ROWS: int = 5; const PARTY_SLOTS: int = PcBoxServiceRef.MAX_PARTY_SIZE
const MAX_FILTER_NAME_LEN: int = 16; const PICTURES_KEPT: int = 192
const MODE_BROWSE := "browse"; const MODE_ACTION := "action"; const MODE_HOLDING := "holding"
const MODE_FILTER := "filter"; const MODE_RELEASE_1 := "release_1"; const MODE_RELEASE_2 := "release_2"

const TEAM_TITLE := Rect2(8, 4, 140, 28); const BOX_TITLE := Rect2(152, 4, 230, 28); const FILTER_BTN := Rect2(386, 4, 86, 28)
const PREV_BOX := Rect2(154, 4, 28, 28); const NEXT_BOX := Rect2(352, 4, 28, 28)
const TEAM := Rect2(8, 34, 140, 174); const TEAM_Y := 40; const TEAM_PITCH := 27
const BOX := Rect2(152, 34, 320, 174); const FIELD := Rect2(162, 41, 300, 160); const CELL := Vector2(50, 32)
const FACTS := Rect2(8, 210, 464, 82); const PORTRAIT := Rect2(14, 216, 70, 70)
const FACT_X := 88; const FACT_W := 116; const KEEP_X := 212; const KEEP_W := 124; const MOVES_X := 344; const MOVES_W := 121; const PP_W := 43
const FACT_LABEL := 40; const KEEP_LABEL := 35
const STAR: Array[String] = ["....#....", "...#o#...", "####o####", "#ooooooo#", ".#ooooo#.", "..#ooo#..", ".#oo#oo#.", ".#o#.#o#.", ".##...##."]
const SAYS := Rect2(8, 292, 464, 28)
const SEARCH := Rect2(104, 62, 272, 118); const SEARCH_LABELS: Array[String] = ["JUMP", "CLEAR", "DONE"]
const MENU_ROW := 16
const KEY_LINE_BROWSE := "Enter  menu       Q / E  other box       F  filter       X  close"
const KEY_LINE_HOLDING := "Enter  place       X  cancel"
const KEY_LINE_FILTER := "Enter  menu       Q / E  other box       Tab  next match       F  filter       X  close"

const GROUND := Color8(120, 160, 208, 255); const STRIPE := Color8(134, 172, 216, 255)
const HINT_INK := Color8(32, 52, 92, 255); const HINT_SHADOW := Color8(164, 198, 234, 255)
const FIELD_EDGE := Color8(132, 192, 116, 255); const GRASS_A := Color8(168, 224, 148, 255); const GRASS_B := Color8(156, 214, 136, 255)
const PICK := Color8(255, 148, 60, 255); const PICK_IN := Color8(226, 246, 206, 255); const PICK_LINE := Color8(122, 74, 32, 255)
const FOUND := Color8(255, 236, 120, 255)
const PLATE := Color8(206, 116, 40, 255); const PLATE_SHADOW := Color8(120, 60, 24, 255)
const ITEM_MARK := Color8(248, 208, 48, 255); const FAINT_MARK := Color8(224, 64, 48, 255); const MARK_LINE := Color8(74, 66, 82, 255)
const UNKNOWN_TYPE_COLOR := Color8(150, 150, 150, 255)
const AWAY := 0.35                   # how strong a picture is that doesn't match, is locked, or has been picked up

const TYPE_ORDER: Array[String] = [
	"normal", "fighting", "flying", "poison", "ground", "rock",
	"bug", "ghost", "steel", "fire", "water", "grass",
	"electric", "psychic", "ice", "dragon", "dark", "fairy",
]
const TYPE_COLORS: Dictionary = {
	"normal": Color8(168, 168, 120, 255), "fire": Color8(240, 128, 48, 255), "water": Color8(104, 144, 240, 255), "electric": Color8(248, 208, 48, 255),
	"grass": Color8(120, 200, 80, 255), "ice": Color8(152, 216, 216, 255), "fighting": Color8(192, 48, 40, 255), "poison": Color8(160, 64, 160, 255),
	"ground": Color8(224, 192, 104, 255), "flying": Color8(168, 144, 240, 255), "psychic": Color8(248, 88, 136, 255), "bug": Color8(168, 184, 32, 255),
	"rock": Color8(184, 160, 56, 255), "ghost": Color8(112, 88, 152, 255), "dragon": Color8(112, 56, 248, 255), "dark": Color8(112, 88, 72, 255),
	"steel": Color8(184, 184, 208, 255), "fairy": Color8(238, 153, 172, 255),
}
const STATUS_LABELS: Dictionary = {1: "PAR", 2: "SLP", 3: "FRZ", 4: "BRN", 5: "PSN", 6: "TOX", 7: "FNT"}
const NEUTRAL_NATURE_LABELS: Dictionary = {0: "Hardy", 6: "Docile", 18: "Bashful", 24: "Quirky"}
const STAT_SHORT: Array[String] = ["Atk", "Def", "Spe", "SpA", "SpD"]

static var _nature_to_mint: Dictionary = {}
var _at_home: bool = true; var _pc_sealed: bool = false
var _mode: String = MODE_BROWSE; var _zone: String = "party"
var _party_idx: int = 0; var _box_idx: int = 0; var _box_slot: int = 0
var _party_mons: Array = []; var _all_box_mons: Array = []; var _box_counts: Array[int] = []; var _total_boxed: int = 0
var _held: Dictionary = {}; var _action_items: Array[Dictionary] = []; var _action_idx: int = 0
var _release_target: Dictionary = {}; var _confirm_idx: int = 1; var _confirm_prompt: String = ""
var _filter_name: String = ""; var _filter_type: String = "all"; var _filter_row: int = 0; var _filter_btn_idx: int = 0
var _filter_matches: Array[Dictionary] = []; var _match_uid_set: Dictionary = {}
var _last_message: String = ""; var _banner_visible: bool = false

var _pictures: Dictionary = {}       # small and large pictures of the Pokémon already shown
var _rows: Array[Rect2] = []          # the lines of the menu or of YES and NO, when one is open

var _head_layer: Control = null; var _team_layer: Control = null; var _box_layer: Control = null
var _facts_layer: Control = null; var _over_layer: Control = null
var _field_picture: Texture2D = null; var _star_picture: Texture2D = null

static func open_overlay(host: Node, db: Object, at_home: bool, underlying_view: Node = null, opts: Dictionary = {}) -> PcBoxScreen:
	if host == null: return null
	var existing := host.get_node_or_null("PcBoxOverlayLayer")
	if existing != null and is_instance_valid(existing):
		var sc := existing.get_node_or_null("PcBoxScreen") as PcBoxScreen
		if sc != null: return sc
	var packed := load("res://scenes/pc_box_screen.tscn") as PackedScene
	if packed == null: return null
	var layer := CanvasLayer.new(); layer.name = "PcBoxOverlayLayer"; layer.layer = int(opts.get("layer", 55))
	host.add_child(layer)
	var screen := packed.instantiate() as PcBoxScreen; screen.name = "PcBoxScreen"; layer.add_child(screen)
	var prev_mode := Node.PROCESS_MODE_INHERIT; var clock_was_running := false; var wc: Object = null
	if underlying_view != null and is_instance_valid(underlying_view):
		var pw: Variant = underlying_view.get("_player_walker")
		if pw is Object and (pw as Object).has_method("clear_movement_input_state"): (pw as Object).call("clear_movement_input_state")
		if pw is Object: (pw as Object).set("input_enabled", false)
		var wc_v: Variant = underlying_view.get("_world_clock")
		if wc_v is Object and (wc_v as Object).has_method("set_running"):
			wc = wc_v as Object
			clock_was_running = bool(wc.call("is_running")) if wc.has_method("is_running") else false
			wc.call("set_running", false)
		if underlying_view.has_method("set_overlays_visible"): underlying_view.call("set_overlays_visible", false)
		prev_mode = underlying_view.process_mode; underlying_view.process_mode = Node.PROCESS_MODE_DISABLED
	if opts.has("battle_audio") and opts["battle_audio"] is Node:
		screen.set_battle_audio(opts["battle_audio"] as Node)
	screen.closed.connect(func():
		if is_instance_valid(layer): layer.queue_free()
		if underlying_view != null and is_instance_valid(underlying_view):
			if underlying_view.has_method("set_overlays_visible"): underlying_view.call("set_overlays_visible", true)
			underlying_view.process_mode = prev_mode
			if wc != null and is_instance_valid(wc) and clock_was_running: wc.call("set_running", true)
			var pw2: Variant = underlying_view.get("_player_walker")
			if pw2 is Object and (pw2 as Object).has_method("clear_movement_input_state"): (pw2 as Object).call("clear_movement_input_state")
			if underlying_view.has_method("_sync_modal_input_lock"): underlying_view.call("_sync_modal_input_lock")
			elif pw2 is Object: (pw2 as Object).set("input_enabled", true)
		var on_close: Variant = opts.get("on_closed", Callable())
		if on_close is Callable and (on_close as Callable).is_valid(): (on_close as Callable).call()
	, CONNECT_ONE_SHOT)
	screen.open_for_db(db, at_home, str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)), bool(opts.get("no_rom", false)), bool(opts.get("pc_sealed", false)))
	return screen

static func format_nature_label(original_nature: int, mint_nature: int, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> String:
	if _nature_to_mint.is_empty():
		for item_id_v in MintsRef.MINT_TO_NATURE.keys():
			_nature_to_mint[int(MintsRef.MINT_TO_NATURE[item_id_v])] = int(item_id_v)
	var orig := StatsRef.clamp_int(original_nature, 0, 24)
	var eff := mint_nature if (mint_nature >= 0 and mint_nature <= 24) else orig
	var is_minted := (mint_nature >= 0 and mint_nature <= 24 and mint_nature != orig)
	var label := ""
	if _nature_to_mint.has(eff):
		var raw := TextTokensRef.resolve("{item:%d}" % int(_nature_to_mint[eff]), cache_dir)
		if raw.ends_with(" Mint"): label = raw.trim_suffix(" Mint")
	elif NEUTRAL_NATURE_LABELS.has(eff):
		label = str(NEUTRAL_NATURE_LABELS[eff])
	if label.is_empty():
		var inc_i := eff / 5; var dec_i := eff % 5
		label = "Neutral" if inc_i == dec_i else "+%s/-%s" % [STAT_SHORT[inc_i], STAT_SHORT[dec_i]]
	return (label + " (M)") if is_minted else label

static func compute_mon_max_hp(mon: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> int:
	if mon == null: return 1
	var dex := int(mon.get("dex")); var level := int(mon.get("level")); var cur_hp := maxi(0, int(mon.get("current_hp")))
	var ivs: Array = mon.get("ivs") if mon.get("ivs") is Array else [0]
	var evs: Array = mon.get("evs") if mon.get("evs") is Array else [0]
	var iv_hp := int(ivs[0]) if ivs.size() > 0 else 0; var ev_hp := int(evs[0]) if evs.size() > 0 else 0
	var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
	var bs: Variant = AssetDBRef.species(dex, form, cache_dir).get("base_stats", null)
	if bs is Dictionary and not (bs as Dictionary).is_empty():
		return maxi(1, StatsRef.calc_hp(int((bs as Dictionary).get("hp", 50)), iv_hp, ev_hp, level, dex))
	return maxi(1, maxi(cur_hp, StatsRef.calc_hp(50, iv_hp, ev_hp, level, dex)))

static func compute_filter_matches(party_mons: Array, all_box_mons: Array, name_query: String, type_filter: String, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var nq := name_query.strip_edges().to_lower()
	var tf := type_filter.strip_edges().to_lower()
	if tf.is_empty(): tf = "all"
	if nq.is_empty() and tf == "all": return out
	for pi in range(party_mons.size()):
		var pm: Variant = party_mons[pi]
		if pm is Object and _mon_matches_filter(pm as Object, nq, tf, cache_dir):
			out.append({"zone": "party", "box_index": -1, "slot": pi, "uid": str((pm as Object).get("uid")), "dex": int((pm as Object).get("dex"))})
	for bi in range(all_box_mons.size()):
		var box_arr: Variant = all_box_mons[bi]
		if not (box_arr is Array): continue
		for bs in range((box_arr as Array).size()):
			var bm: Variant = (box_arr as Array)[bs]
			if bm is Object and _mon_matches_filter(bm as Object, nq, tf, cache_dir):
				out.append({"zone": "box", "box_index": bi, "slot": bs, "uid": str((bm as Object).get("uid")), "dex": int((bm as Object).get("dex"))})
	return out

static func _mon_matches_filter(mon: Object, nq_lower: String, tf_lower: String, cache_dir: String) -> bool:
	var dex := int(mon.get("dex"))
	if not nq_lower.is_empty():
		var nick := str(mon.get("nickname")).strip_edges().to_lower()
		var sp_name := TextTokensRef.resolve("{species:%d}" % dex, cache_dir).to_lower()
		if not nick.contains(nq_lower) and not sp_name.contains(nq_lower) and not ("#%03d" % dex).contains(nq_lower):
			return false
	if tf_lower != "all":
		var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
		var types_v: Variant = AssetDBRef.species(dex, form, cache_dir).get("types", [])
		var matched := false
		if types_v is Array:
			for tv in (types_v as Array):
				if str(tv).strip_edges().to_lower() == tf_lower: matched = true; break
		if not matched: return false
	return true

static func reason_to_message(reason: String, verb: String = "move") -> String:
	match reason:
		"stranded_not_at_home": return "You cannot withdraw or swap away from home."
		"pc_sealed": return "The PC Box is sealed right now."
		"cannot_leave_zero_able":
			if verb == "deposit": return "You cannot deposit your last healthy Pokémon."
			if verb == "release": return "You cannot release your last healthy Pokémon."
			return "You must keep at least one healthy Pokémon."
		"party_full": return "Your party is full (6/6)."
		"pc_boxes_full": return "All 18 PC Boxes are full (540/540)."
		"box_full": return "This PC Box is full (30/30)."
		"box_slot_empty", "source_slot_empty": return "That slot is empty."
		"box_slot_occupied": return "That PC Box slot is occupied."
		"database_not_open": return "Save storage is unavailable."
		_: return "Action unavailable."

func _build_page_once() -> void:
	if _page != null: return
	make_page(GROUND, STRIPE)
	_head_layer = make_layer("HeadLayer"); _team_layer = make_layer("TeamLayer"); _box_layer = make_layer("BoxLayer")
	_facts_layer = make_layer("FactsLayer"); _over_layer = make_layer("OverLayer")
	var img := Image.create(int(FIELD.size.x), int(FIELD.size.y), false, Image.FORMAT_RGBA8); img.fill(FIELD_EDGE)
	for s in range(BOX_SLOTS):
		var c := Vector2i(s % BOX_COLS, s / BOX_COLS)
		img.fill_rect(Rect2i(c * Vector2i(CELL) + Vector2i(1, 1), Vector2i(CELL) - Vector2i(2, 2)), GRASS_A if (c.x + c.y) % 2 == 0 else GRASS_B)
	_field_picture = ImageTexture.create_from_image(img)

func _emit_sfx(cue_name: String) -> void:
	sound(cue_name, "pc_box")

func _sanitize_text(raw: String) -> String:
	return raw.replace("_", " ").replace("|", "/").replace("*", "•")

## Words that must stand on one line: in the normal letters if they fit, else in the small ones, else cut short.
func _put(layer: Control, source: String, r: Rect2, raw: String, ink: Color = INK, align: int = HORIZONTAL_ALIGNMENT_LEFT, style: String = "normal") -> void:
	var words := _sanitize_text(TextTokensRef.resolve(raw, _cache_dir)); var most := int(r.size.x)
	var st := "small" if (style == "small" or width_of(words) > most) else "normal"
	if width_of(words, st) > most:
		var end := "…" if EmeraldFontRef.has_rom_font(_cache_dir, _no_rom) else ".."
		while not words.is_empty() and width_of(words + end, st) > most: words = words.left(-1).strip_edges(false, true)
		words += end
	text(layer, source, Rect2(r.position + Vector2(0, 2 if (st == "small" and style != "small") else 0), Vector2(most, 13 if st == "small" else 16)), words, ink, st, align, false)

func open_for_db(db: Object, at_home: bool = true, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false, pc_sealed: bool = false) -> void:
	_build_page_once(); use_cache(db, cache_dir, no_rom); _pictures.clear()
	_at_home = at_home; _pc_sealed = pc_sealed
	_mode = MODE_BROWSE; _zone = "party"; _party_idx = 0; _box_idx = 0; _box_slot = 0
	_held.clear(); _release_target.clear(); _confirm_idx = 1; _confirm_prompt = ""
	_filter_name = ""; _filter_type = "all"; _last_message = ""; _banner_visible = false
	_is_open = true; visible = true; reload_from_db(); _release_stale_focus()

func reload_from_db() -> void:
	_party_mons.clear(); _all_box_mons.clear(); _box_counts.clear(); _total_boxed = 0
	for _bi in range(BOX_COUNT):
		var empty_box: Array = []; empty_box.resize(BOX_SLOTS); _all_box_mons.append(empty_box); _box_counts.append(0)
	if _db != null and _db.has_method("is_open") and bool(_db.call("is_open")):
		var p_raw: Variant = _db.call("get_party")
		if p_raw is Array:
			for pm in (p_raw as Array):
				if pm is Object: _party_mons.append(pm)
		for bi in range(BOX_COUNT):
			var b_raw: Variant = _db.call("get_pc_box", bi)
			if not (b_raw is Array): continue
			var slot_arr: Array = _all_box_mons[bi]; var cnt := 0
			for bm in (b_raw as Array):
				if bm is Object:
					var bs := int((bm as Object).get("box_slot"))
					if bs >= 0 and bs < BOX_SLOTS: slot_arr[bs] = bm; cnt += 1
			_box_counts[bi] = cnt; _total_boxed += cnt
	_party_idx = clampi(_party_idx, 0, PARTY_SLOTS - 1); _box_idx = posmod(_box_idx, BOX_COUNT); _box_slot = clampi(_box_slot, 0, BOX_SLOTS - 1)
	_recompute_filter(); _refresh_all()

func _recompute_filter() -> void:
	_filter_matches = compute_filter_matches(_party_mons, _all_box_mons, _filter_name, _filter_type, _cache_dir)
	_match_uid_set.clear()
	for m in _filter_matches: _match_uid_set[str(m["uid"])] = true

func is_filter_active() -> bool:
	return not _filter_name.strip_edges().is_empty() or _filter_type != "all"

func set_filter(name_query: String, type_filter: String = "all") -> void:
	_filter_name = name_query.substr(0, MAX_FILTER_NAME_LEN)
	var tf := type_filter.strip_edges().to_lower()
	_filter_type = tf if (tf == "all" or TYPE_ORDER.has(tf)) else "all"
	_recompute_filter(); _refresh_all()

func clear_filter() -> void:
	_filter_name = ""; _filter_type = "all"; _recompute_filter(); _refresh_all()

func jump_filter_match(delta: int = 1) -> bool:
	if _filter_matches.is_empty(): _show_message("No Pokémon match this filter."); return false
	var cur_mon := _get_focused_mon(); var cur_uid := str(cur_mon.get("uid")) if cur_mon != null else ""
	var cur_pos := -1
	for i in range(_filter_matches.size()):
		if str(_filter_matches[i]["uid"]) == cur_uid: cur_pos = i; break
	var target: Dictionary = _filter_matches[0 if cur_pos < 0 else posmod(cur_pos + delta, _filter_matches.size())]
	if str(target["zone"]) == "party": _zone = "party"; _party_idx = int(target["slot"])
	else: _zone = "box"; _box_idx = int(target["box_index"]); _box_slot = int(target["slot"])
	_clear_message(); _emit_sfx("menu_move"); _refresh_all(); return true

func _get_party_mon(slot: int) -> Object:
	return _party_mons[slot] as Object if (slot >= 0 and slot < _party_mons.size() and _party_mons[slot] is Object) else null

func _get_box_mon(box_i: int, slot_i: int) -> Object:
	if box_i < 0 or box_i >= _all_box_mons.size(): return null
	var arr: Array = _all_box_mons[box_i]
	return arr[slot_i] as Object if (slot_i >= 0 and slot_i < arr.size() and arr[slot_i] is Object) else null

func _get_focused_mon() -> Object:
	return _get_party_mon(_party_idx) if _zone == "party" else (_get_box_mon(_box_idx, _box_slot) if _zone == "box" else null)

func _resolve_mon_name(mon: Object) -> String:
	if mon == null: return ""
	var nick := str(mon.get("nickname")).strip_edges()
	return nick if not nick.is_empty() else TextTokensRef.resolve("{species:%d}" % int(mon.get("dex")), _cache_dir)

## A Pokémon's picture: 32 x 32 for a row or a cell, or its large one at the size it was drawn in when that fits in the portrait's corner.
func _picture_of(mon: Object, large: bool) -> Texture2D:
	var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
	var key := "%d|%s|%d|%d" % [int(mon.get("dex")), form, int(bool(mon.get("is_shiny"))), int(large)]
	if not _pictures.has(key):
		if _pictures.size() >= PICTURES_KEPT: _pictures.clear()
		_pictures[key] = Kit.small_mon(mon, _cache_dir, _no_rom)
		var front: Texture2D = AssetDBRef.sprite_front(int(mon.get("dex")), bool(mon.get("is_shiny")), form, _cache_dir, _no_rom) if large else null
		if front != null:
			var img := front.get_image(); var used := img.get_used_rect()
			if used.has_area(): _pictures[key] = ImageTexture.create_from_image(img.get_region(used))
	return _pictures[key] as Texture2D

func _gender_mark(mon: Object) -> String:
	return str({1: "♂", 2: "♀"}.get(int(mon.get("gender")), ""))

func _status_words(mon: Object) -> String:
	return "FNT" if int(mon.get("current_hp")) <= 0 else str(STATUS_LABELS.get(int(mon.get("status")), ""))

func _mark(layer: Control, at: Vector2, colour: Color) -> void:
	card(layer, Rect2(at, Vector2(7, 7)), colour, colour, MARK_LINE)

func _star(layer: Control, at: Vector2) -> void:
	if _star_picture == null:
		var img := Image.create(9, 9, false, Image.FORMAT_RGBA8)
		for y in 9:
			for x in 9: img.set_pixel(x, y, {"#": MARK_LINE, "o": ITEM_MARK}.get(STAR[y][x], Color(0, 0, 0, 0)))
		_star_picture = ImageTexture.create_from_image(img)
	Kit.picture(layer, _star_picture, at)

func _show_message(msg: String) -> void:
	_last_message = _sanitize_text(msg); _banner_visible = not _last_message.is_empty(); _refresh_all()

func _clear_message() -> void:
	_banner_visible = false

func _refresh_all() -> void:
	if _page == null: return
	_text_audit.clear(); _hits.clear(); _rows.clear(); _way_out = Rect2()
	for layer in [_head_layer, _team_layer, _box_layer, _facts_layer, _over_layer]: clear_layer(layer)
	_render_head(); _render_team(); _render_box()
	if _mode in [MODE_RELEASE_1, MODE_RELEASE_2]: _render_confirm()
	else: _render_facts()
	_render_foot()
	if _mode == MODE_ACTION and not _action_items.is_empty(): _render_menu()
	elif _mode == MODE_FILTER: _render_search()

func _render_head() -> void:
	var free := _mode in [MODE_BROWSE, MODE_HOLDING]
	window(_head_layer, TEAM_TITLE, "TeamTitle")
	text(_head_layer, "party_header", Rect2(14, 13, 128, 16), ("PARTY %d/6" if _at_home else "REMOTE %d/6") % _party_mons.size(), INK_BLUE if _at_home else INK_RED, "normal", HORIZONTAL_ALIGNMENT_CENTER, false)
	window(_head_layer, BOX_TITLE, "BoxTitle")
	text(_head_layer, "box_title", Rect2(182, 13, 170, 16), ("BOX %d SEALED" % (_box_idx + 1)) if _pc_sealed else ("BOX %d/%d (%d)" % [_box_idx + 1, BOX_COUNT, _box_counts[_box_idx]]), INK_BLUE, "normal", HORIZONTAL_ALIGNMENT_CENTER, false)
	more_mark(_head_layer, PREV_BOX.position + Vector2(9, 10), Vector2i.LEFT); more_mark(_head_layer, NEXT_BOX.position + Vector2(9, 10), Vector2i.RIGHT)
	window(_head_layer, FILTER_BTN, "FilterButton")
	var on := is_filter_active()
	if on: fill(_head_layer, Rect2(FILTER_BTN.position + Vector2(6, 6), FILTER_BTN.size - Vector2(12, 12)), FOUND)
	text(_head_layer, "filter_btn", Rect2(392, 13, 74, 16), ("F:%d" % _filter_matches.size()) if on else "FILTER", INK, "normal", HORIZONTAL_ALIGNMENT_CENTER, false)
	if _zone == "header" and free: fill(_head_layer, Rect2(184, 25, 166, 2), PICK)
	if _zone == "filter_btn" and _mode == MODE_BROWSE: fill(_head_layer, Rect2(392, 25, 74, 2), PICK)
	touch(PREV_BOX, _on_box_arrow_clicked.bind(-1)); touch(NEXT_BOX, _on_box_arrow_clicked.bind(1)); touch(FILTER_BTN, _on_filter_btn_clicked)

static func team_row(i: int) -> Rect2:
	return Rect2(TEAM.position.x + 6, TEAM_Y + i * TEAM_PITCH, TEAM.size.x - 12, TEAM_PITCH)

static func box_cell(s: int) -> Rect2:
	return Rect2(FIELD.position + Vector2(s % BOX_COLS, s / BOX_COLS) * CELL, CELL)

func _is_held(zone: String, slot: int) -> bool:
	return _mode == MODE_HOLDING and str(_held.get("zone", "")) == zone and int(_held.get("slot", -1)) == slot and (zone == "party" or int(_held.get("box", -1)) == _box_idx)

## The one that was picked up, held over the place the arrow is at.
func _render_in_hand(layer: Control, at: Vector2) -> void:
	var mon := _get_party_mon(int(_held["slot"])) if str(_held["zone"]) == "party" else _get_box_mon(int(_held["box"]), int(_held["slot"]))
	if mon != null: icon(layer, Rect2(at, Vector2(32, 32)), _picture_of(mon, false))

func _render_team() -> void:
	window(_team_layer, TEAM, "Team")
	for i in range(PARTY_SLOTS):
		var r := team_row(i); var mon := _get_party_mon(i); var sel := (_zone == "party" and _party_idx == i and _mode != MODE_FILTER)
		touch(r, _on_party_slot_clicked.bind(i), _on_party_slot_hovered.bind(i))
		var at := Vector2(23, r.position.y - 4)
		if mon != null:
			var found := (not is_filter_active()) or _match_uid_set.has(str(mon.get("uid")))
			var pic := icon(_team_layer, Rect2(at, Vector2(32, 32)), _picture_of(mon, false))
			pic.modulate.a = 1.0 if (found and not _is_held("party", i)) else AWAY
			_put(_team_layer, "party_name_%d" % i, Rect2(58, r.position.y, 83, 16), _resolve_mon_name(mon) + _gender_mark(mon), INK if found else INK_OFF)
			var ill := _status_words(mon); var y := r.position.y + 14
			if ill.is_empty(): _put(_team_layer, "party_lv_%d" % i, Rect2(58, y, 28, 13), "Lv%d" % int(mon.get("level")), INK if found else INK_OFF, HORIZONTAL_ALIGNMENT_LEFT, "small")
			else: badge(_team_layer, "party_status_%d" % i, Vector2(58, y), ill)
			bar(_team_layer, Vector2(88, y + 3), 52, maxi(0, int(mon.get("current_hp"))), compute_mon_max_hp(mon, _cache_dir))
			if int(mon.get("held_item_id")) > 0: _mark(_team_layer, at + Vector2(25, 23), ITEM_MARK)
			if bool(mon.get("is_shiny")): _star(_team_layer, at + Vector2(-1, 4))
		if sel:
			if _mode == MODE_HOLDING: _render_in_hand(_team_layer, at + Vector2(3, -5))
			arrow_at(_team_layer, Vector2(14, r.position.y + 5))

func _render_box() -> void:
	window(_box_layer, BOX, "Box")
	icon(_box_layer, FIELD, _field_picture)
	var locked := not PcBoxServiceRef.can_withdraw_or_swap(_at_home, -1.0, _pc_sealed); var filtered := is_filter_active()
	for s in range(BOX_SLOTS):
		var c := box_cell(s); var mon := _get_box_mon(_box_idx, s); var sel := (_zone == "box" and _box_slot == s and _mode != MODE_FILTER)
		touch(c, _on_box_slot_clicked.bind(s), _on_box_slot_hovered.bind(s))
		var found := mon != null and filtered and _match_uid_set.has(str(mon.get("uid")))
		if sel: card(_box_layer, c, FOUND if found else PICK_IN, PICK, PICK_LINE)
		elif found: fill(_box_layer, Rect2(c.position + Vector2(1, 1), c.size - Vector2(2, 2)), FOUND)
		var at := c.position + Vector2(9, 0)
		if mon != null:
			var pic := icon(_box_layer, Rect2(at, Vector2(32, 32)), _picture_of(mon, false)); pic.name = "Mon%d" % s
			pic.modulate.a = AWAY if (locked or (filtered and not found) or _is_held("box", s)) else 1.0
			if bool(mon.get("is_shiny")): _star(_box_layer, c.position + Vector2(2, 2))
			if int(mon.get("current_hp")) <= 0: _mark(_box_layer, c.position + Vector2(3, 22), FAINT_MARK)
			if int(mon.get("held_item_id")) > 0: _mark(_box_layer, c.position + Vector2(40, 22), ITEM_MARK)
		if sel and _mode == MODE_HOLDING: _render_in_hand(_box_layer, at + Vector2(0, -6))
	if locked:
		var wide := width_of("HOME ONLY") + 16
		var plate := Rect2(FIELD.get_center().x - wide / 2, FIELD.end.y - 20, wide, 18)
		card(_box_layer, plate, PLATE, PLATE, PLATE_SHADOW)
		text(_box_layer, "lock_badge", Rect2(plate.position + Vector2(4, 3), Vector2(wide - 8, 16)), "HOME ONLY", Color.WHITE, "normal", HORIZONTAL_ALIGNMENT_CENTER, false, PLATE_SHADOW)

## The line under everything: the keys, or what has just happened.
func _render_foot() -> void:
	if _banner_visible and _mode in [MODE_BROWSE, MODE_HOLDING]:
		var bad := false
		for w in ["cannot", "sealed", "full", "must keep", "No Pokémon"]: bad = bad or _last_message.contains(w)
		window(_facts_layer, SAYS, "Says")
		_put(_facts_layer, "status_banner", Rect2(20, SAYS.position.y + 9, 440, 16), _last_message, INK_RED if bad else INK)
		return
	if _mode in [MODE_RELEASE_1, MODE_RELEASE_2]: return
	hint(_facts_layer, "summary_key_line", KEY_LINE_HOLDING if _mode == MODE_HOLDING else (KEY_LINE_FILTER if is_filter_active() else KEY_LINE_BROWSE), HINT_INK, HINT_SHADOW)

func _format_memoir(mon: Object) -> String:
	var day := int(mon.get("caught_game_day")); var aid := str(mon.get("caught_area_id")).strip_edges()
	var cat := str(mon.get("caught_category")).strip_edges(); var place_tag := ""
	if not aid.is_empty():
		var a_dict := NeighbourhoodsRef.area(aid)
		if a_dict.is_empty(): a_dict = NeighbourhoodsRef.route(aid)
		if not a_dict.is_empty(): place_tag = str(a_dict.get("name", "")).strip_edges()
	if place_tag.is_empty() and not cat.is_empty():
		place_tag = cat.replace("haunted_interior:", "").replace("_", " ").capitalize()
	return ("Day %d, %s" % [day, place_tag]) if (day > 0 and not place_tag.is_empty()) else (("Day %d" % day) if day > 0 else place_tag)

func _type_plate(source: String, at: Vector2, type_id: String) -> void:
	var c := TYPE_COLORS.get(type_id, UNKNOWN_TYPE_COLOR) as Color
	card(_facts_layer, Rect2(at, Vector2(50, 13)), c, c, c.darkened(0.45))
	text(_facts_layer, source, Rect2(at + Vector2(1, 1), Vector2(48, 12)), type_id.to_upper(), Color.WHITE, "small", HORIZONTAL_ALIGNMENT_CENTER, false, c.darkened(0.5))

func _fact(source: String, x: int, y: int, wide: int, room: int, label: String, words: String) -> void:
	text(_facts_layer, "%s_label" % source, Rect2(x, y + 2, room, 12), label, INK_RED, "small", HORIZONTAL_ALIGNMENT_LEFT, false)
	_put(_facts_layer, source, Rect2(x + room, y, wide - room, 16), words)

func _render_facts() -> void:
	window(_facts_layer, FACTS, "Facts")
	var mon := _get_focused_mon()
	if mon == null:
		var words := "Empty slot • Stored: %d/540" % _total_boxed
		if _mode == MODE_HOLDING: words = "Pick a slot to place %s. (X: cancel)" % str(_held.get("name", "Pokémon"))
		elif not _at_home: words = "REMOTE PC: Deposit party members (X: close)"
		_put(_facts_layer, "summary_empty", Rect2(20, 244, 440, 16), words, INK_QUIET, HORIZONTAL_ALIGNMENT_CENTER); return
	var pic := _picture_of(mon, true)
	if pic != null: icon_in(_facts_layer, PORTRAIT, pic, 1.0 if maxf(pic.get_width(), pic.get_height()) <= PORTRAIT.size.x else 0.5)
	if bool(mon.get("is_shiny")): _star(_facts_layer, PORTRAIT.position + Vector2(1, 1))
	_put(_facts_layer, "summary_name", Rect2(FACT_X, 217, FACT_W - 34, 16), _resolve_mon_name(mon) + _gender_mark(mon), INK_BLUE)
	text(_facts_layer, "summary_level", Rect2(FACT_X + FACT_W - 34, 217, 34, 16), "Lv%d" % int(mon.get("level")), INK, "normal", HORIZONTAL_ALIGNMENT_RIGHT, false)
	var form := str(mon.call("effective_form")) if mon.has_method("effective_form") else ""
	var types: Variant = AssetDBRef.species(int(mon.get("dex")), form, _cache_dir).get("types", [])
	if types is Array:
		for i in range(mini(2, (types as Array).size())): _type_plate("summary_type_%d" % i, Vector2(FACT_X + i * 53, 232), str((types as Array)[i]).strip_edges().to_lower())
	var hp := maxi(0, int(mon.get("current_hp"))); var mhp := compute_mon_max_hp(mon, _cache_dir); var ill := _status_words(mon)
	if ill.is_empty(): text(_facts_layer, "summary_hp_label", Rect2(FACT_X, 248, 16, 12), "HP", INK_RED, "small", HORIZONTAL_ALIGNMENT_LEFT, false)
	else: badge(_facts_layer, "summary_status", Vector2(FACT_X, 247), ill)
	bar(_facts_layer, Vector2(FACT_X + 28, 250), 42, hp, mhp)
	_put(_facts_layer, "summary_hp", Rect2(FACT_X + 72, 246, 44, 16), "%d/%d" % [hp, mhp], INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_fact("summary_nature", FACT_X, 260, FACT_W, FACT_LABEL, "NATURE", format_nature_label(int(mon.get("original_nature")), int(mon.get("mint_nature")), _cache_dir))
	_fact("summary_stamina", FACT_X, 274, FACT_W, FACT_LABEL, "STAMINA", "%d" % int(mon.get("stamina")))
	var ab_id := int(mon.get("ability_id")); var it_id := int(mon.get("held_item_id"))
	_fact("summary_ability", KEEP_X, 217, KEEP_W, KEEP_LABEL, "ABILITY", ("{ability:%d}" % ab_id) if ab_id > 0 else "None")
	_fact("summary_item", KEEP_X, 233, KEEP_W, KEEP_LABEL, "HOLDS", ("{item:%d}" % it_id) if it_id > 0 else "None")
	var met := _format_memoir(mon).split(", ", true, 1)
	_fact("summary_met", KEEP_X, 249, KEEP_W, KEEP_LABEL, "MET", met[0])
	if met.size() > 1:
		# a long name of a place takes the whole line, and a very long one two lines of small letters
		var past := KEEP_LABEL if width_of(met[1]) <= KEEP_W - KEEP_LABEL else 0
		if width_of(met[1], "small") <= KEEP_W: _put(_facts_layer, "summary_met_where", Rect2(KEEP_X + past, 265, KEEP_W - past, 16), met[1])
		else: text(_facts_layer, "summary_met_where", Rect2(KEEP_X, 263, KEEP_W, 26), met[1], INK, "small")
	var moves: Array = []
	if mon.get("moves") is Array:
		for mv in (mon.get("moves") as Array):
			if mv is Dictionary and int((mv as Dictionary).get("move_id", 0)) > 0 and moves.size() < 4: moves.append(mv)
	for i in range(4):
		var y := 217 + i * 18
		if i >= moves.size():
			text(_facts_layer, "summary_move_%d" % i, Rect2(MOVES_X, y, 20, 16), "-", INK_OFF, "normal", HORIZONTAL_ALIGNMENT_LEFT, false); continue
		var md: Dictionary = moves[i]; var data := AssetDBRef.move(int(md["move_id"]), _cache_dir)
		var most := maxi(1, int(md.get("pp_max", int(data.get("pp", 10))))); var pp := clampi(int(md.get("pp", most)), 0, most)
		fill(_facts_layer, Rect2(MOVES_X - 6, y + 1, 3, 12), TYPE_COLORS.get(str(data.get("type", md.get("type", ""))).strip_edges().to_lower(), UNKNOWN_TYPE_COLOR))
		_put(_facts_layer, "summary_move_%d" % i, Rect2(MOVES_X, y, MOVES_W - PP_W, 16), "{move:%d}" % int(md["move_id"]))
		text(_facts_layer, "summary_move_pp_%d" % i, Rect2(MOVES_X + MOVES_W - PP_W, y + 2, PP_W, 12), "PP %d/%d" % [pp, most], INK_RED if pp == 0 else INK_QUIET, "small", HORIZONTAL_ALIGNMENT_RIGHT, false)

func _open_action_menu() -> void:
	var mon := _get_focused_mon()
	if mon == null: _refresh_all(); return
	_action_items.clear()
	var unlocked := PcBoxServiceRef.can_withdraw_or_swap(_at_home, -1.0, _pc_sealed)
	if _zone == "party":
		if unlocked:
			_action_items.append({"id": "move", "label": "MOVE/SWAP", "enabled": true})
			_action_items.append({"id": "deposit", "label": "DEPOSIT", "enabled": true})
		else:
			_action_items.append({"id": "deposit", "label": "SEND TO PC", "enabled": true})
		_action_items.append({"id": "reorder", "label": "REORDER", "enabled": true})
		_action_items.append({"id": "release", "label": "RELEASE", "enabled": true})
	elif unlocked:
		_action_items.append({"id": "move", "label": "MOVE/SWAP", "enabled": true})
		_action_items.append({"id": "withdraw", "label": "WITHDRAW", "enabled": true})
		_action_items.append({"id": "release", "label": "RELEASE", "enabled": true})
	else:
		_action_items.append({"id": "withdraw", "label": "WITHDRAW", "enabled": false})
		_action_items.append({"id": "swap_blocked", "label": "SWAP", "enabled": false})
	_action_items.append({"id": "cancel", "label": "CANCEL", "enabled": true})
	_action_idx = 0; _mode = MODE_ACTION; _clear_message(); _emit_sfx("menu_select"); _refresh_all()

## The menu beside the place that was chosen: as wide as its longest line, on whichever side has the room.
func _render_menu() -> void:
	_action_idx = clampi(_action_idx, 0, _action_items.size() - 1)
	var labels: Array = _action_items.map(func(it: Dictionary) -> String: return str(it["label"]))
	var from := team_row(_party_idx) if _zone == "party" else box_cell(_box_slot)
	var size_of := Vector2(Kit.list_width(labels, "", _cache_dir, _no_rom) + 6, labels.size() * MENU_ROW + 13)
	var at := Vector2(from.end.x + 2, from.position.y)
	if at.x + size_of.x > PAGE.x - 6: at.x = from.position.x - 2 - size_of.x
	at.y = minf(at.y, BOX.end.y - size_of.y)
	window(_over_layer, Rect2(at, size_of), "Menu")
	touch(Rect2(at, size_of))
	for i in range(labels.size()):
		var r := Rect2(at.x + 6, at.y + 6 + i * MENU_ROW, size_of.x - 12, MENU_ROW)
		text(_over_layer, "action_%d" % i, Rect2(r.position.x + 14, r.position.y + 2, r.size.x - 14, 16), labels[i], INK if bool(_action_items[i]["enabled"]) else INK_OFF, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
		if i == _action_idx: arrow_at(_over_layer, Vector2(r.position.x + 3, r.position.y))
		_rows.append(r)
		touch(r, func(): _action_idx = i; _execute_selected_action(), func(): _action_idx = i)

func _execute_selected_action() -> void:
	if _action_idx < 0 or _action_idx >= _action_items.size(): _mode = MODE_BROWSE; _refresh_all(); return
	var aid := str(_action_items[_action_idx]["id"]); var mon := _get_focused_mon()
	if aid == "cancel" or mon == null: _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _refresh_all(); return
	var nm := _resolve_mon_name(mon)
	match aid:
		"move":
			_held = {"zone": _zone, "box": _box_idx if _zone == "box" else -1, "slot": _party_idx if _zone == "party" else _box_slot, "uid": str(mon.get("uid")), "name": nm, "reorder_only": false}
			_mode = MODE_HOLDING; _emit_sfx("menu_select"); _show_message("Holding %s - pick target slot." % nm); _refresh_all()
		"reorder":
			_held = {"zone": "party", "box": -1, "slot": _party_idx, "uid": str(mon.get("uid")), "name": nm, "reorder_only": true}
			_mode = MODE_HOLDING; _emit_sfx("menu_select"); _show_message("Reorder %s - pick party slot." % nm); _refresh_all()
		"deposit":
			var res := PcBoxServiceRef.deposit_from_party(_db, _party_idx); _mode = MODE_BROWSE
			if bool(res.get("ok", false)):
				_emit_sfx("use_item"); reload_from_db()
				if _party_mons.size() > 0 and _party_idx >= _party_mons.size(): _party_idx = _party_mons.size() - 1; _refresh_all()
				_show_message("Sent %s to Box %d!" % [nm, int(res["box_index"]) + 1]); party_or_box_changed.emit("deposit", res)
			else:
				_emit_sfx("menu_cancel"); _show_message(reason_to_message(str(res.get("reason", "")), "deposit")); _refresh_all()
		"withdraw":
			var res := PcBoxServiceRef.withdraw_to_party(_db, _box_idx, _box_slot, _at_home, _pc_sealed); _mode = MODE_BROWSE
			if bool(res.get("ok", false)):
				_emit_sfx("use_item"); reload_from_db(); _show_message("Withdrew %s to party!" % nm); party_or_box_changed.emit("withdraw", res)
			else:
				_emit_sfx("menu_cancel"); _show_message(reason_to_message(str(res.get("reason", "")), "withdraw")); _refresh_all()
		"swap_blocked":
			var res := PcBoxServiceRef.swap_party_and_box(_db, 0, _box_idx, _box_slot, _at_home, _pc_sealed)
			_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _show_message(reason_to_message(str(res.get("reason", "stranded_not_at_home")), "swap")); _refresh_all()
		"release":
			_begin_release_prompt(mon)

func _begin_release_prompt(mon: Object) -> void:
	var block := ""
	if _zone == "box" and not PcBoxServiceRef.can_withdraw_or_swap(_at_home, -1.0, _pc_sealed):
		block = "pc_sealed" if _pc_sealed else "stranded_not_at_home"
	elif _zone == "party":
		var uid_s := str(mon.get("uid")); var rem := 0; var able := 0
		for pm in _party_mons:
			if pm is Object and str((pm as Object).get("uid")) != uid_s:
				rem += 1
				if int((pm as Object).get("current_hp")) > 0: able += 1
		if rem <= 0 or able <= 0: block = "cannot_leave_zero_able"
	if not block.is_empty():
		_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _show_message(reason_to_message(block, "release")); _refresh_all(); return
	var nm := _resolve_mon_name(mon)
	_release_target = {"uid": str(mon.get("uid")), "name": nm}
	_mode = MODE_RELEASE_1; _confirm_idx = 1; _confirm_prompt = "Release %s?" % nm # default NO (1)
	_clear_message(); _emit_sfx("menu_select"); _refresh_all()

func _render_confirm() -> void:
	window(_facts_layer, FACTS, "Facts")
	text(_facts_layer, "confirm_prompt", Rect2(20, 218, 440, 66), _sanitize_text(_confirm_prompt))
	var size_of := Vector2(Kit.list_width(["YES", "NO"], "", _cache_dir, _no_rom) + 6, 2 * MENU_ROW + 13)
	var at := Vector2(FACTS.end.x, FACTS.position.y - 2) - size_of
	window(_over_layer, Rect2(at, size_of), "YesNo")
	for i in range(2):
		var r := Rect2(at.x + 6, at.y + 6 + i * MENU_ROW, size_of.x - 12, MENU_ROW)
		text(_over_layer, "confirm_%d" % i, Rect2(r.position.x + 14, r.position.y + 2, r.size.x - 14, 16), ["YES", "NO"][i], INK, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
		if i == _confirm_idx: arrow_at(_over_layer, Vector2(r.position.x + 3, r.position.y))
		_rows.append(r)
		touch(r, func(): _confirm_idx = i; _activate_release_confirm(), func(): _confirm_idx = i)

func _activate_release_confirm() -> void:
	if _confirm_idx != 0: _cancel_release(); return
	if _mode == MODE_RELEASE_1:
		_mode = MODE_RELEASE_2; _confirm_idx = 1; _confirm_prompt = "Are you sure? It cannot come back." # reset NO (1)
		_emit_sfx("menu_select"); _refresh_all(); return
	if _mode == MODE_RELEASE_2:
		var uid := str(_release_target.get("uid", "")); var nm := str(_release_target.get("name", "Pokémon"))
		var res := PcBoxServiceRef.release_pokemon(_db, uid, _at_home, _pc_sealed)
		_mode = MODE_BROWSE; _release_target.clear(); _confirm_idx = 1; _confirm_prompt = ""
		if bool(res.get("ok", false)):
			_emit_sfx("use_item"); reload_from_db()
			if _zone == "party" and _party_mons.size() > 0 and _party_idx >= _party_mons.size(): _party_idx = _party_mons.size() - 1; _refresh_all()
			_show_message("Goodbye, %s!" % nm); party_or_box_changed.emit("release", res)
		else:
			_emit_sfx("menu_cancel"); _show_message(reason_to_message(str(res.get("reason", "")), "release")); _refresh_all()

func _cancel_release() -> void:
	_mode = MODE_BROWSE; _release_target.clear(); _confirm_idx = 1; _confirm_prompt = ""; _emit_sfx("menu_cancel"); _refresh_all()

func _commit_drop() -> void:
	var fz := str(_held.get("zone", "")); var fb := int(_held.get("box", -1)); var fs := int(_held.get("slot", -1))
	var nm := str(_held.get("name", "Pokémon"))
	if bool(_held.get("reorder_only", false)) and _zone != "party":
		_emit_sfx("menu_cancel"); _show_message("Pick a party slot to reorder."); return
	if (_zone == "party" and fz == "party" and _party_idx == fs) or (_zone == "box" and fz == "box" and _box_idx == fb and _box_slot == fs):
		_held.clear(); _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _show_message("Move cancelled."); _refresh_all(); return
	var res: Dictionary = {"ok": false, "reason": "invalid_slot"}; var verb := "move"; var ok_msg := ""
	if fz == "party" and _zone == "party":
		res = PcBoxServiceRef.reorder_party(_db, fs, clampi(_party_idx, 0, maxi(0, _party_mons.size() - 1))); verb = "reorder"; ok_msg = "Reordered party."
	elif fz == "party" and _zone == "box":
		if _get_box_mon(_box_idx, _box_slot) == null:
			res = PcBoxServiceRef.deposit_from_party(_db, fs, _box_idx, _box_slot); verb = "deposit"; ok_msg = "Sent %s to Box %d!" % [nm, _box_idx + 1]
		else:
			res = PcBoxServiceRef.swap_party_and_box(_db, fs, _box_idx, _box_slot, _at_home, _pc_sealed); verb = "swap"; ok_msg = "Swapped %s!" % nm
	elif fz == "box" and _zone == "party":
		if _get_party_mon(_party_idx) == null:
			res = PcBoxServiceRef.withdraw_to_party(_db, fb, fs, _at_home, _pc_sealed); verb = "withdraw"; ok_msg = "Withdrew %s to party!" % nm
		else:
			res = PcBoxServiceRef.swap_party_and_box(_db, _party_idx, fb, fs, _at_home, _pc_sealed); verb = "swap"; ok_msg = "Swapped %s!" % nm
	elif fz == "box" and _zone == "box":
		res = PcBoxServiceRef.move_within_boxes(_db, fb, fs, _box_idx, _box_slot, _at_home, _pc_sealed); verb = "move"
		ok_msg = ("Swapped in Box %d!" % (_box_idx + 1)) if bool(res.get("swapped", false)) else ("Moved %s to Box %d!" % [nm, _box_idx + 1])
	_held.clear(); _mode = MODE_BROWSE
	if bool(res.get("ok", false)):
		_emit_sfx("use_item"); reload_from_db(); _show_message(ok_msg); party_or_box_changed.emit(verb, res)
	else:
		_emit_sfx("menu_cancel"); _show_message(reason_to_message(str(res.get("reason", "")), verb)); _refresh_all()

func open_filter_popup() -> void:
	if _mode in [MODE_HOLDING, MODE_FILTER, MODE_RELEASE_1, MODE_RELEASE_2]: return
	_mode = MODE_FILTER; _filter_row = 0; _filter_btn_idx = 0; _clear_message(); _emit_sfx("menu_select"); _refresh_all()

func close_filter_popup() -> void:
	if _mode != MODE_FILTER: return
	_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _refresh_all()

static func search_row(i: int) -> Rect2:
	return Rect2(SEARCH.position.x + 8, SEARCH.position.y + 26 + i * 18, SEARCH.size.x - 16, 16)

static func search_choice(i: int) -> Rect2:
	return Rect2(SEARCH.position.x + 18 + i * 82, SEARCH.end.y - 24, 74, 17)

func _render_search() -> void:
	window(_over_layer, SEARCH, "Search")
	touch(SEARCH)
	var x := SEARCH.position.x; var y := SEARCH.position.y; var r0 := search_row(0); var r1 := search_row(1)
	text(_over_layer, "filter_title", Rect2(x + 8, y + 8, SEARCH.size.x - 16, 16), "SEARCH ALL 18 BOXES", INK_BLUE, "normal", HORIZONTAL_ALIGNMENT_CENTER, false)
	text(_over_layer, "filter_name", Rect2(r0.position + Vector2(17, 1), Vector2(r0.size.x - 17, 16)), _sanitize_text("NAME: %s%s" % [_filter_name, "■" if _filter_row == 0 else ""]), INK, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
	var words := "TYPE: < %s >" % _filter_type.to_upper()
	text(_over_layer, "filter_type", Rect2(r1.position + Vector2(17, 1), Vector2(r1.size.x - 17, 16)), words, INK, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
	if _filter_type != "all": fill(_over_layer, Rect2(r1.position + Vector2(24 + width_of(words), 2), Vector2(20, 11)), TYPE_COLORS.get(_filter_type, UNKNOWN_TYPE_COLOR))
	var found := "Enter name or pick type."
	if is_filter_active():
		var where: Array[String] = []
		for m in _filter_matches:
			var b := "P" if str(m["zone"]) == "party" else ("B%d" % (int(m["box_index"]) + 1))
			if not where.has(b): where.append(b)
		found = "Matches: 0" if where.is_empty() else "Matches: %d (%s)" % [_filter_matches.size(), ", ".join(PackedStringArray(where))]
	text(_over_layer, "filter_count", Rect2(x + 25, y + 64, SEARCH.size.x - 36, 26), found, INK_QUIET, "small")
	touch(r0, func(): _filter_row = 0; _refresh_all())
	touch(Rect2(r1.position, Vector2(r1.size.x / 2, 16)), func(): _filter_row = 1; _cycle_filter_type(-1))
	touch(Rect2(r1.position + Vector2(r1.size.x / 2, 0), Vector2(r1.size.x / 2, 16)), func(): _filter_row = 1; _cycle_filter_type(1))
	for i in range(3):
		var r := search_choice(i)
		text(_over_layer, "filter_act_%d" % i, Rect2(r.position + Vector2(13, 1), Vector2(r.size.x - 13, 16)), SEARCH_LABELS[i], INK, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
		touch(r, _on_filter_action_pressed.bind(i), func(): _filter_row = 2; _filter_btn_idx = i)
	var at := search_choice(_filter_btn_idx).position + Vector2(3, -1) if _filter_row == 2 else search_row(_filter_row).position + Vector2(6, -1)
	arrow_at(_over_layer, at)

func _cycle_filter_type(delta: int) -> void:
	var all_types: Array[String] = ["all"]; all_types.append_array(TYPE_ORDER)
	var idx := all_types.find(_filter_type)
	_filter_type = all_types[posmod(maxi(0, idx) + delta, all_types.size())]
	_recompute_filter(); _emit_sfx("menu_move"); _refresh_all()

func _on_filter_action_pressed(fi: int) -> void:
	if fi == 0:
		_mode = MODE_BROWSE
		if is_filter_active(): jump_filter_match(1)
		else: _refresh_all()
	elif fi == 1: clear_filter(); _emit_sfx("menu_cancel")
	else: close_filter_popup()

func _close_action_menu() -> void:
	_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _refresh_all()

func _switch_box(delta: int) -> void:
	_box_idx = posmod(_box_idx + delta, BOX_COUNT); _clear_message(); _emit_sfx("menu_move"); _refresh_all()

func _on_box_arrow_clicked(delta: int) -> void:
	if _mode == MODE_ACTION: _close_action_menu(); return
	if _mode == MODE_BROWSE or (_mode == MODE_HOLDING and not bool(_held.get("reorder_only", false))):
		_switch_box(delta)

func _on_filter_btn_clicked() -> void:
	if _mode == MODE_ACTION: _close_action_menu(); return
	if _mode == MODE_BROWSE: open_filter_popup()

func _on_party_slot_hovered(idx: int) -> void:
	if _mode in [MODE_BROWSE, MODE_HOLDING]: _zone = "party"; _party_idx = idx

func _on_party_slot_clicked(idx: int) -> void:
	if _mode == MODE_BROWSE: _zone = "party"; _party_idx = idx; _open_action_menu()
	elif _mode == MODE_ACTION: _zone = "party"; _party_idx = idx; _close_action_menu()
	elif _mode == MODE_HOLDING: _zone = "party"; _party_idx = idx; _commit_drop()

func _on_box_slot_hovered(slot: int) -> void:
	if _mode in [MODE_BROWSE, MODE_HOLDING] and not (_mode == MODE_HOLDING and bool(_held.get("reorder_only", false))):
		_zone = "box"; _box_slot = slot

func _on_box_slot_clicked(slot: int) -> void:
	if _mode == MODE_BROWSE: _zone = "box"; _box_slot = slot; _open_action_menu()
	elif _mode == MODE_ACTION: _zone = "box"; _box_slot = slot; _close_action_menu()
	elif _mode == MODE_HOLDING and not bool(_held.get("reorder_only", false)): _zone = "box"; _box_slot = slot; _commit_drop()

func _extract_typed_char(ke: InputEventKey) -> String:
	if ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed: return ""
	if ke.unicode >= 32 and ke.unicode <= 126:
		var ch := String.chr(ke.unicode)
		return ch if (ch != "*" and ch != "|" and ch != "_") else ""
	var kc := ke.keycode
	if kc >= KEY_A and kc <= KEY_Z: return String.chr((65 if ke.shift_pressed else 97) + (kc - KEY_A))
	if kc >= KEY_0 and kc <= KEY_9 and not ke.shift_pressed: return String.chr(48 + (kc - KEY_0))
	return " " if kc == KEY_SPACE else ("-" if kc == KEY_MINUS else ("'" if kc == KEY_APOSTROPHE else ""))

func _input(event: InputEvent) -> void:
	if not _is_open or not visible: return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo: _handle_key(ke)
	elif not from_mouse(event): return
	_consume()

func _where() -> Array: return [_zone, _party_idx, _box_slot, _action_idx, _confirm_idx, _filter_row, _filter_btn_idx]

func _handle_key(ke: InputEventKey) -> void:
	match _mode:
		MODE_RELEASE_1, MODE_RELEASE_2: _handle_release_key(ke.keycode)
		MODE_FILTER: _handle_filter_key(ke)
		MODE_ACTION: _handle_action_key(ke.keycode)
		MODE_HOLDING: _handle_browse_key(ke, true)
		_: _handle_browse_key(ke, false)

func _handle_release_key(kc: Key) -> void:
	match kc:
		KEY_UP, KEY_W, KEY_DOWN, KEY_S, KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D:
			_confirm_idx = 1 - _confirm_idx; _emit_sfx("menu_move"); _refresh_all()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: _activate_release_confirm()
		KEY_ESCAPE, KEY_X: _cancel_release()

func _handle_action_key(kc: Key) -> void:
	var n := _action_items.size()
	match kc:
		KEY_UP, KEY_W:
			if n > 0: _action_idx = posmod(_action_idx - 1, n); _emit_sfx("menu_move"); _refresh_all()
		KEY_DOWN, KEY_S:
			if n > 0: _action_idx = posmod(_action_idx + 1, n); _emit_sfx("menu_move"); _refresh_all()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: _execute_selected_action()
		KEY_ESCAPE, KEY_X: _close_action_menu()

func _handle_filter_key(ke: InputEventKey) -> void:
	var kc := ke.keycode
	if kc == KEY_ESCAPE: close_filter_popup(); return
	if kc == KEY_UP or kc == KEY_DOWN:
		_filter_row = posmod(_filter_row + (-1 if kc == KEY_UP else 1), 3); _emit_sfx("menu_move"); _refresh_all(); return
	if _filter_row == 0:
		if kc == KEY_BACKSPACE:
			if not _filter_name.is_empty(): _filter_name = _filter_name.substr(0, _filter_name.length() - 1); _recompute_filter(); _refresh_all()
		elif kc == KEY_ENTER or kc == KEY_KP_ENTER: _on_filter_action_pressed(0)
		elif kc == KEY_TAB: _filter_row = 1; _emit_sfx("menu_move"); _refresh_all()
		else:
			var ch := _extract_typed_char(ke)
			if not ch.is_empty() and _filter_name.length() < MAX_FILTER_NAME_LEN: _filter_name += ch; _recompute_filter(); _refresh_all()
		return
	if _filter_row == 1:
		match kc:
			KEY_LEFT, KEY_A: _cycle_filter_type(-1)
			KEY_RIGHT, KEY_D: _cycle_filter_type(1)
			KEY_W: _filter_row = 0; _emit_sfx("menu_move"); _refresh_all()
			KEY_S, KEY_TAB: _filter_row = 2; _emit_sfx("menu_move"); _refresh_all()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: _on_filter_action_pressed(0)
			KEY_X: close_filter_popup()
		return
	match kc:
		KEY_LEFT, KEY_A: _filter_btn_idx = posmod(_filter_btn_idx - 1, 3); _emit_sfx("menu_move"); _refresh_all()
		KEY_RIGHT, KEY_D, KEY_TAB: _filter_btn_idx = posmod(_filter_btn_idx + 1, 3); _emit_sfx("menu_move"); _refresh_all()
		KEY_W: _filter_row = 1; _emit_sfx("menu_move"); _refresh_all()
		KEY_S: _filter_row = 0; _emit_sfx("menu_move"); _refresh_all()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z: _on_filter_action_pressed(_filter_btn_idx)
		KEY_X: close_filter_popup()

func _handle_browse_key(ke: InputEventKey, is_holding: bool) -> void:
	var kc := ke.keycode; var ro := is_holding and bool(_held.get("reorder_only", false))
	match kc:
		KEY_Q:
			if not ro: _switch_box(-1)
		KEY_E:
			if not ro: _switch_box(1)
		KEY_F:
			if not is_holding: open_filter_popup()
		KEY_TAB:
			if not is_holding and is_filter_active(): jump_filter_match(-1 if ke.shift_pressed else 1)
		KEY_BRACKETLEFT:
			if not is_holding and is_filter_active(): jump_filter_match(-1)
		KEY_BRACKETRIGHT:
			if not is_holding and is_filter_active(): jump_filter_match(1)
		KEY_UP, KEY_W: _move_cursor(0, -1, ro)
		KEY_DOWN, KEY_S: _move_cursor(0, 1, ro)
		KEY_LEFT, KEY_A: _move_cursor(-1, 0, ro)
		KEY_RIGHT, KEY_D: _move_cursor(1, 0, ro)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z:
			if is_holding: _commit_drop()
			elif _zone == "filter_btn": open_filter_popup()
			elif _zone == "header": _switch_box(1)
			else: _open_action_menu()
		KEY_ESCAPE, KEY_X:
			if is_holding: _held.clear(); _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _show_message("Move cancelled."); _refresh_all()
			else: close_screen()

func _move_cursor(dx: int, dy: int, reorder_only: bool) -> void:
	if reorder_only:
		if dy != 0: _party_idx = posmod(_party_idx + dy, maxi(1, _party_mons.size())); _emit_sfx("menu_move"); _refresh_all()
		return
	if _zone == "header":
		if dx != 0: _switch_box(dx); return
		if dy > 0: _zone = "box"; _box_slot = _box_slot % BOX_COLS
		elif dy < 0: _zone = "box"; _box_slot = (BOX_ROWS - 1) * BOX_COLS + (_box_slot % BOX_COLS)
	elif _zone == "filter_btn":
		if dx < 0: _zone = "header"
		elif dy > 0: _zone = "box"; _box_slot = BOX_COLS - 1
	elif _zone == "party":
		if dy != 0: _party_idx = posmod(_party_idx + dy, PARTY_SLOTS)
		elif dx > 0: _zone = "box"; _box_slot = mini(_party_idx, BOX_ROWS - 1) * BOX_COLS
	else:
		var col := _box_slot % BOX_COLS; var row := _box_slot / BOX_COLS
		if dx < 0:
			if col == 0: _zone = "party"; _party_idx = mini(row, PARTY_SLOTS - 1)
			else: _box_slot = row * BOX_COLS + (col - 1)
		elif dx > 0: _box_slot = row * BOX_COLS + ((col + 1) % BOX_COLS)
		elif dy < 0:
			if row == 0: _zone = "header"
			else: _box_slot = (row - 1) * BOX_COLS + col
		elif dy > 0:
			if row == BOX_ROWS - 1: _zone = "header"
			else: _box_slot = (row + 1) * BOX_COLS + col
	_clear_message(); _emit_sfx("menu_move"); _refresh_all()

func close_screen() -> void:
	_emit_sfx("menu_cancel"); _is_open = false; visible = false; closed.emit()

func get_ui_state() -> Dictionary:
	var mon := _get_focused_mon(); var aids: Array[String] = []
	for d in _action_items: aids.append(str(d["id"]))
	return {
		"visible": visible, "at_home": _at_home, "pc_sealed": _pc_sealed, "mode": _mode, "zone": _zone,
		"party_idx": _party_idx, "party_count": _party_mons.size(), "box_idx": _box_idx, "box_slot": _box_slot,
		"total_boxed": _total_boxed, "focused_uid": str(mon.get("uid")) if mon != null else "",
		"focused_dex": int(mon.get("dex")) if mon != null else 0, "held": _held.duplicate(true),
		"action_idx": _action_idx, "action_ids": aids, "confirm_idx": _confirm_idx, "confirm_prompt": _confirm_prompt,
		"filter_active": is_filter_active(), "filter_name": _filter_name, "filter_type": _filter_type,
		"filter_row": _filter_row, "filter_match_count": _filter_matches.size(),
		"filter_matches": _filter_matches.duplicate(true), "last_message": _last_message, "banner_visible": _banner_visible,
	}

## Where the things that can be chosen stand on the screen.
func get_layout_rects() -> Dictionary:
	var out := {"prev_box_btn": PREV_BOX, "next_box_btn": NEXT_BOX, "filter_btn": FILTER_BTN, "party_slots": [], "box_slots": [], "filter_rows": [], "filter_action_btns": [], "rows": _rows.duplicate()}
	for i in range(PARTY_SLOTS): (out["party_slots"] as Array).append(team_row(i))
	for s in range(BOX_SLOTS): (out["box_slots"] as Array).append(box_cell(s))
	for i in range(2): (out["filter_rows"] as Array).append(search_row(i))
	for i in range(3): (out["filter_action_btns"] as Array).append(search_choice(i))
	for k in out:
		out[k] = _on_screen(out[k]) if out[k] is Rect2 else (out[k] as Array).map(_on_screen)
	return out

static func _on_screen(r: Rect2) -> Rect2:
	return Rect2(r.position * ZOOM, r.size * ZOOM)
