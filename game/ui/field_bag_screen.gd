class_name FieldBagScreen
extends "res://ui/sheet_screen.gd"

## game/ui/field_bag_screen.gd — the Bag: six pockets, and the team when a thing is for one of them (Decisions 143 and 185)
## The page, its windows and its letters are sheet_screen.gd's. Six pockets in FieldBagService.UI_POCKET_ORDER; it owns the keyboard while open (F137).

const ItemIconsRef := preload("res://ui/item_icons.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")
const CatchRef := preload("res://battle/catch.gd")
const RepelServiceRef := preload("res://encounters/repel_service.gd")
const MintsRef := preload("res://creatures/mints.gd")
const StatsRef := preload("res://creatures/stats.gd")

signal pocket_changed(pocket_index: int, ui_pocket: String)

const MODE_BROWSE := "browse"; const MODE_MENU := "menu"
const MODE_TOSS_CONFIRM := "toss_confirm"; const MODE_PARTY := "party"; const MODE_MOVE := "move"; const MODE_MESSAGE := "message"

const GROUND := Color8(120, 184, 128, 255); const STRIPE := Color8(132, 196, 140, 255)
const HINT_INK := Color8(32, 66, 42, 255); const HINT_SHADOW := Color8(152, 210, 158, 255)

const POCKET := Rect2(10, 8, 150, 28); const POUCH := Rect2(21, 44, 128, 128)
const PREV_POCKET := Rect2(10, 8, 28, 28); const NEXT_POCKET := Rect2(132, 8, 28, 28)
const DOTS := Vector2(43, 182); const DOT_PITCH := 16
const LIST := Rect2(170, 8, 300, 214); const WORDS := Rect2(10, 228, 460, 66)
const TITLE := Rect2(10, 8, 460, 28)
const ROW_Y0 := 15; const ROW_PITCH := 20; const VISIBLE_ROWS := 10
const MENU_ROW := 17
const CARD := Vector2(228, 74); const CARD_PITCH := Vector2(232, 82); const CARDS := Vector2(10, 44)
const CARD_LINE := Color8(58, 106, 132, 255); const CARD_EDGE := Color8(222, 240, 248, 255); const CARD_EDGE_SEL := Color8(255, 156, 74, 255)
const CARD_IN := Color8(112, 176, 210, 255); const CARD_IN_SEL := Color8(140, 202, 228, 255)
const CARD_DOWN := Color8(206, 132, 124, 255); const CARD_DOWN_SEL := Color8(224, 156, 146, 255); const CARD_SHADOW := Color8(66, 86, 108, 255)

const HINT_TEXT := "Left / Right  pocket        Up / Down  choose        Enter  use, give or toss        X  close"
const HINT_KEY_ITEMS := "Left / Right  pocket        Up / Down  choose        Enter  use        X  close"
const HINT_MOVE := "Up / Down  choose        Enter  use        X  back"
const HINT_PARTY_USE := "Up / Down  choose        Enter  use        X  back"
const HINT_PARTY_GIVE := "Up / Down  choose        Enter  give        X  back"
const MENU_ACTIONS: Array[String] = ["USE", "GIVE", "TOSS"]

const ORIGINAL_KEY_ITEMS: Array[Dictionary] = [
	{"flag": "field_kit", "name": "Field Kit", "desc": "Shears for brush and a hammer for cracked rock. It clears small things out of the way."},
	{"flag": "lift_gloves", "name": "Lift Gloves", "desc": "Heavy work gloves. Walk into a boulder to push it one step."},
]

const STATUS_WORDS: Dictionary = {
	StatsRef.STATUS_PAR: "PAR", StatsRef.STATUS_PSN: "PSN", StatsRef.STATUS_TOX: "TOX",
	StatsRef.STATUS_BRN: "BRN", StatsRef.STATUS_FRZ: "FRZ", StatsRef.STATUS_SLP: "SLP",
}

var _repel_service: Object = null

var _mode: String = MODE_BROWSE; var _pocket_idx: int = 0
var _sel_by_pocket: Array[int] = [0, 0, 0, 0, 0, 0]; var _scroll_by_pocket: Array[int] = [0, 0, 0, 0, 0, 0]
var _rows_by_pocket: Array = [[], [], [], [], [], []]
var _menu_idx: int = 0; var _toss_idx: int = 1
var _party_action: String = "USE"; var _party_idx: int = 0; var _move_idx: int = 0; var _party_mons: Array = []
var _message_text: String = ""; var _last_message: String = ""

var _left_layer: Control = null; var _right_layer: Control = null; var _overlay_layer: Control = null; var _hint_layer: Control = null
var _party_icon_cache: Dictionary = {}
var _row_hits: Array[Dictionary] = []; var _menu_hits: Array[Dictionary] = []
var _party_hits: Array[Dictionary] = []; var _move_hits: Array[Dictionary] = []; var _yesno_hits: Array[Dictionary] = []; var _dot_hits: Array[Dictionary] = []


static func open_overlay(host: Node, db: Object, underlying_view: Node = null, opts: Dictionary = {}) -> Control:
	if host == null: return null
	var existing := host.get_node_or_null("FieldBagOverlayLayer")
	if existing != null and is_instance_valid(existing):
		var sc := existing.get_node_or_null("FieldBagScreen") as Control
		if sc != null: return sc
	var layer := CanvasLayer.new()
	layer.name = "FieldBagOverlayLayer"; layer.layer = int(opts.get("layer", 57)); layer.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(layer)
	var self_scr := load("res://ui/field_bag_screen.gd") as GDScript
	var screen := self_scr.new() as Control
	screen.name = "FieldBagScreen"; screen.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(screen)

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
	if opts.has("battle_audio") and opts["battle_audio"] is Node: screen.set_battle_audio(opts["battle_audio"] as Node)
	if opts.has("repel_service") and opts["repel_service"] is Object: screen.set_repel_service(opts["repel_service"] as Object)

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

	screen.open_for_db(db, str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)), bool(opts.get("no_rom", false)))
	return screen


func _build_page_once() -> void:
	if _page != null: return
	make_page(GROUND, STRIPE)
	_left_layer = make_layer("LeftLayer"); _right_layer = make_layer("RightLayer")
	_overlay_layer = make_layer("OverlayLayer"); _hint_layer = make_layer("HintLayer")

func set_repel_service(rs: Object) -> void: _repel_service = rs

func _emit_sfx(cue_name: String) -> void:
	sound(cue_name, "field_bag", {"pocket": get_active_pocket_id(), "mode": _mode})

func _row_icon_tex(row: Dictionary) -> Texture2D:
	var kind := str(row.get("kind", ""))
	if kind == "original_key_item":
		return ItemIconsRef.icon_for_key_flag(str(row.get("flag", "")))
	if kind == "item":
		return ItemIconsRef.icon_for(int(row.get("item_id", 0)), _cache_dir, _no_rom)
	return null

## Its own size, or half of it for the few that are drawn larger than a row (the two key items).
func _add_icon(parent: Control, box: Rect2, tex: Texture2D) -> void:
	if tex != null:
		icon_in(parent, box, tex, 1.0 if tex.get_width() <= 24 and tex.get_height() <= 24 else 0.5)

func open_for_db(db: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false) -> void:
	use_cache(db, cache_dir, no_rom); _build_page_once(); _release_stale_focus()
	_pocket_idx = 0; _sel_by_pocket = [0, 0, 0, 0, 0, 0]; _scroll_by_pocket = [0, 0, 0, 0, 0, 0]
	_mode = MODE_BROWSE; _message_text = ""; _last_message = ""; _is_open = true; visible = true
	_reload_bag_and_party(); _render_all(); _emit_sfx("menu_confirm")

func close() -> void:
	if not _is_open: return
	_is_open = false; visible = false; _emit_sfx("menu_cancel"); closed.emit()

func is_bag_open() -> bool: return _is_open
func get_mode() -> String: return _mode
func get_active_pocket_index() -> int: return _pocket_idx
func get_active_pocket_id() -> String: return FieldBagServiceRef.UI_POCKET_ORDER[_pocket_idx]
func get_active_pocket_label() -> String: return str(FieldBagServiceRef.UI_POCKET_LABELS.get(get_active_pocket_id(), "Items"))
func get_menu_index() -> int: return _menu_idx
func get_menu_action() -> String: return MENU_ACTIONS[clampi(_menu_idx, 0, MENU_ACTIONS.size() - 1)]
func get_toss_choice() -> String: return "YES" if _toss_idx == 0 else "NO"
func get_party_index() -> int: return _party_idx
func get_last_message() -> String: return _last_message

func get_pocket_rows(pocket_idx: int = -1) -> Array:
	var idx := _pocket_idx if pocket_idx < 0 else clampi(pocket_idx, 0, FieldBagServiceRef.UI_POCKET_ORDER.size() - 1)
	return (_rows_by_pocket[idx] as Array).duplicate(true)

func get_selected_row() -> Dictionary:
	var rows: Array = _rows_by_pocket[_pocket_idx] as Array
	if rows.is_empty(): return {}
	return (rows[clampi(_sel_by_pocket[_pocket_idx], 0, rows.size() - 1)] as Dictionary).duplicate(true)

func is_menu_action_enabled(action_idx: int) -> bool:
	if action_idx < 0 or action_idx >= MENU_ACTIONS.size(): return false
	return not ((action_idx == 1 or action_idx == 2) and get_active_pocket_id() == FieldBagServiceRef.POCKET_KEY_ITEMS)

func get_hint_text() -> String:
	if _mode == MODE_MOVE: return HINT_MOVE
	if _mode == MODE_PARTY: return HINT_PARTY_GIVE if _party_action == "GIVE" else HINT_PARTY_USE
	if get_active_pocket_id() == FieldBagServiceRef.POCKET_KEY_ITEMS: return HINT_KEY_ITEMS
	return HINT_TEXT

func get_move_index() -> int: return _move_idx

func is_move_enabled(move_idx: int) -> bool:
	if _party_idx < 0 or _party_idx >= _party_mons.size(): return false
	var mon: Object = _party_mons[_party_idx] as Object
	if mon == null: return false
	var moves: Array = mon.get("moves") as Array
	if move_idx < 0 or move_idx >= mini(4, moves.size()) or not (moves[move_idx] is Dictionary): return false
	return _is_move_row_enabled(moves[move_idx] as Dictionary, int(get_selected_row().get("item_id", 0)))

func switch_pocket(idx: int) -> void:
	_pocket_idx = posmod(idx, FieldBagServiceRef.UI_POCKET_ORDER.size())
	_mode = MODE_BROWSE; _render_all(); pocket_changed.emit(_pocket_idx, get_active_pocket_id())

func select_row(row_idx: int) -> void:
	var rows: Array = _rows_by_pocket[_pocket_idx] as Array
	if rows.is_empty(): return
	_sel_by_pocket[_pocket_idx] = clampi(row_idx, 0, rows.size() - 1); _render_all()

func _reload_bag_and_party() -> void:
	var all_p: Dictionary = FieldBagServiceRef.get_all_pockets(_db) if _db != null else {}
	_rows_by_pocket = [[], [], [], [], [], []]
	for pi in range(FieldBagServiceRef.UI_POCKET_ORDER.size()):
		var ui_p: String = FieldBagServiceRef.UI_POCKET_ORDER[pi]; var rows: Array = []
		for ev in (all_p.get(ui_p, []) as Array):
			if not (ev is Dictionary): continue
			var ed := ev as Dictionary; var iid := int(ed.get("item_id", 0)); var qty := int(ed.get("qty", 0))
			if iid <= 0 or qty <= 0: continue
			rows.append({"kind": "item", "item_id": iid, "pocket_id": int(ed.get("pocket_id", 1)), "qty": qty, "name": TextTokensRef.resolve("{item:%d}" % iid, _cache_dir), "desc": _describe_item(iid), "has_icon": true})
		if ui_p == FieldBagServiceRef.POCKET_KEY_ITEMS and _db != null and _db.has_method("has_key_item_flag"):
			for oki in ORIGINAL_KEY_ITEMS:
				if bool(_db.call("has_key_item_flag", str(oki["flag"]))):
					var kflag := str(oki["flag"])
					rows.append({"kind": "original_key_item", "flag": kflag, "item_id": 0, "qty": 0, "name": str(oki["name"]), "desc": str(oki["desc"]), "has_icon": ItemIconsRef.icon_for_key_flag(kflag) != null})
		rows.append({"kind": "close", "item_id": 0, "qty": 0, "name": "Close bag", "desc": "Close the bag.", "has_icon": false})
		_rows_by_pocket[pi] = rows; _sel_by_pocket[pi] = clampi(_sel_by_pocket[pi], 0, maxi(0, rows.size() - 1))
	_party_mons = (_db.call("get_party") as Array) if (_db != null and _db.has_method("get_party")) else []
	for pm in _party_mons:
		if pm is Object and (pm as Object).has_method("recalc_stats"):
			(pm as Object).call("recalc_stats", {}, _cache_dir)
	_party_idx = clampi(_party_idx, 0, maxi(0, _party_mons.size() - 1))

const VITAMIN_STAT_NAMES: Dictionary = {
	45: "HP", 46: "Attack", 47: "Defense", 48: "Speed", 49: "Sp. Atk", 52: "Sp. Def",
}
const X_ITEM_STAT_NAMES: Dictionary = {
	"atk": "Attack", "def": "Defense", "spe": "Speed", "accuracy": "accuracy", "spa": "Sp. Atk", "spd": "Sp. Def",
}

func _describe_item_override(iid: int, pack_p: int) -> String:
	match iid:
		427: return "Trips between Wayposts and along roads take half the time."
		78: return "Takes you straight out of any building."
		7: return "Catches Pokémon more easily by the water."
		13: return "Catches more easily at night and in haunted places."
	if pack_p == 4:
		var mid := int(AssetDBRef.machine_move_for_item(iid, _cache_dir))
		if mid > 0:
			return TextTokensRef.resolve("Teaches {move:%d} to a Pokémon that can learn it." % mid, _cache_dir)
		return "Teaches a move to a Pokémon that can learn it."
	return ""

func _describe_item_kind(iid: int, pack_p: int) -> String:
	if CatchRef.is_ball_item(iid):
		return "A ball for catching wild Pokémon."
	if BagActionsRef.HP_HEAL_AMOUNTS.has(iid):
		var amt := int(BagActionsRef.HP_HEAL_AMOUNTS[iid])
		return "Gives one Pokémon all its HP back." if amt < 0 else ("Gives one Pokémon %d HP back." % amt)
	if BagActionsRef.STATUS_CURE_MAP.has(iid):
		return "Cures one Pokémon of any problem."
	if BagActionsRef.REVIVE_ITEMS.has(iid):
		return "Brings a fainted Pokémon back with all its HP." if BagActionsRef.FULL_REVIVE_ITEMS.has(iid) else "Brings a fainted Pokémon back with half its HP."
	if BagActionsRef.PP_ITEMS.has(iid):
		var pinfo: Array = BagActionsRef.PP_ITEMS[iid]
		var amt_pp := int(pinfo[0])
		if bool(pinfo[1]):
			return "Gives each move all its PP back." if amt_pp < 0 else ("Gives each move %d PP back." % amt_pp)
		return "Gives one move all its PP back." if amt_pp < 0 else ("Gives one move %d PP back." % amt_pp)
	if FieldBagServiceRef.EV_VITAMIN_STAT_INDEX.has(iid):
		return "Trains a Pokémon's %s." % str(VITAMIN_STAT_NAMES[iid])
	if MintsRef.is_mint_item(iid):
		return "Changes which of a Pokémon's stats grow best."
	if RepelServiceRef.is_repel_item(iid):
		return "Wild Pokémon weaker than your lead stay away for %d steps." % int(RepelServiceRef.REPEL_STEPS.get(iid, 100))
	if BagActionsRef.STAT_BOOST_MAP.has(iid):
		return "Raises a Pokémon's %s for the rest of a battle." % str(X_ITEM_STAT_NAMES[str(BagActionsRef.STAT_BOOST_MAP[iid])])
	if BagActionsRef.ESCAPE_DOLL_ITEMS.has(iid):
		return "Lets you get away from any wild Pokémon."
	var cat := str(AssetDBRef.item(iid, _cache_dir).get("category", "")).strip_edges().to_lower()
	if iid == 55 or iid == 56 or pack_p == 7 or cat in ["stat-boosts", "flutes", "miracle-shooter"]:
		return "Helps a Pokémon in battle. Use it during one."
	if cat == "evolution":
		return "Makes certain Pokémon evolve."
	if cat == "loot":
		return "A rare find. Worth keeping."
	return "A Pokémon can hold it in battle." if FieldBagServiceRef.is_holdable_item(iid, _cache_dir) else "Something useful to carry."

func _describe_item(iid: int) -> String:
	var pack_p := FieldBagServiceRef.resolve_canonical_pocket(iid, _cache_dir)
	var override_line := _describe_item_override(iid, pack_p)
	if not override_line.is_empty():
		return override_line
	var base := AssetDBRef.item_description(iid, _cache_dir)
	if base.is_empty():
		base = _describe_item_kind(iid, pack_p)
	if pack_p == 5:
		base += " Plant it in Home's garden: ready in %d days." % (2 if (iid >= 126 and iid <= 133) else 3)
	elif FieldBagServiceRef.STAMINA_SNACK_ITEMS.has(iid):
		base += " It rests the Pokémon, too."
	return base

func _resolve_mon_name(mon: Object) -> String:
	if mon == null: return ""
	var nick := str(mon.get("nickname")).strip_edges()
	return nick if not nick.is_empty() else TextTokensRef.resolve("{species:%d}" % int(mon.get("dex")), _cache_dir)

func _mon_max_hp(mon: Object) -> int:
	return 1 if mon == null else maxi(1, int(mon.call("get_max_hp", {}, _cache_dir)))

## A party member's small picture: every species has one, from its box picture or from its big one (F239).
func _party_icon_texture(mon: Object) -> Texture2D:
	var key := "%s|%d|%d|%d" % [_cache_dir, int(_no_rom), int(mon.get("dex")), int(bool(mon.get("is_shiny")))]
	if not _party_icon_cache.has(key):
		_party_icon_cache[key] = Kit.small_mon(mon, _cache_dir, _no_rom)
	return _party_icon_cache[key] as Texture2D

func _is_party_usable_item(iid: int) -> bool:
	return BagActionsRef.REVIVE_ITEMS.has(iid) or BagActionsRef.HP_HEAL_AMOUNTS.has(iid) or BagActionsRef.STATUS_CURE_MAP.has(iid) or BagActionsRef.PP_ITEMS.has(iid) or FieldBagServiceRef.EV_VITAMIN_STAT_INDEX.has(iid) or iid == 51 or iid == 53

func _is_single_move_pp_item(iid: int) -> bool:
	return (BagActionsRef.PP_ITEMS.has(iid) and not bool((BagActionsRef.PP_ITEMS[iid] as Array)[1])) or iid == 51 or iid == 53

func _is_move_row_enabled(md: Dictionary, iid: int) -> bool:
	if int(md.get("move_id", 0)) <= 0: return false
	if iid == 51 or iid == 53:
		return int(md.get("pp_ups", 0)) < 3 and int(md.get("pp_max", 0)) > 1
	if BagActionsRef.PP_ITEMS.has(iid) and not bool((BagActionsRef.PP_ITEMS[iid] as Array)[1]):
		return int(md.get("pp", 0)) < int(md.get("pp_max", 0))
	return false

func _open_move_picker(mon: Object, iid: int) -> void:
	var moves: Array = mon.get("moves") as Array
	_move_idx = -1
	for i in range(mini(4, moves.size())):
		if moves[i] is Dictionary and _is_move_row_enabled(moves[i] as Dictionary, iid):
			_move_idx = i
			break
	_mode = MODE_MOVE; _emit_sfx("menu_confirm"); _render_all()

func _step_move(delta: int) -> void:
	if _party_idx < 0 or _party_idx >= _party_mons.size(): return
	var mon: Object = _party_mons[_party_idx] as Object
	if mon == null: return
	var moves: Array = mon.get("moves") as Array
	var cnt := mini(4, moves.size())
	if cnt <= 0 or _move_idx < 0: return
	var iid := int(get_selected_row().get("item_id", 0))
	for _i in range(cnt):
		_move_idx = posmod(_move_idx + delta, cnt)
		if moves[_move_idx] is Dictionary and _is_move_row_enabled(moves[_move_idx] as Dictionary, iid):
			_emit_sfx("menu_move"); _render_all(); return

func _show_message(msg: String) -> void:
	_message_text = TextTokensRef.resolve(msg, _cache_dir); _last_message = _message_text
	_mode = MODE_MESSAGE; _reload_bag_and_party(); _render_all()

func _activate_browse_row() -> void:
	var row := get_selected_row()
	if row.is_empty() or str(row.get("kind", "")) == "close": close(); return
	_menu_idx = 0; _mode = MODE_MENU; _emit_sfx("menu_confirm"); _render_all()

func _activate_menu_action() -> void:
	if not is_menu_action_enabled(_menu_idx): _emit_sfx("menu_cancel"); return
	var row := get_selected_row(); var kind := str(row.get("kind", "")); var iid := int(row.get("item_id", 0))
	var act := MENU_ACTIONS[_menu_idx]
	if act == "USE":
		if kind != "item" or iid <= 0: _emit_sfx("menu_cancel"); _show_message("There's no use for that here."); return
		if RepelServiceRef.is_repel_item(iid):
			var rres := FieldBagServiceRef.use_repel(_db, iid, _repel_service, _cache_dir)
			if bool(rres.get("ok", false)): _emit_sfx("menu_confirm"); _show_message("Wild Pokémon weaker than your lead will stay away for %d steps." % int(rres.get("steps_remaining", RepelServiceRef.steps_for_item(iid))))
			elif str(rres.get("reason", "")) == "already_active": _emit_sfx("menu_cancel"); _show_message("A repel is still working. Save this one for later.")
			else: _emit_sfx("menu_cancel"); _show_message("There's no use for that here.")
			return
		if not _is_party_usable_item(iid) or _party_mons.is_empty():
			_emit_sfx("menu_cancel"); _show_message("There's no use for that here."); return
		_party_action = "USE"; _party_idx = clampi(_party_idx, 0, _party_mons.size() - 1)
		_mode = MODE_PARTY; _emit_sfx("menu_confirm"); _render_all()
	elif act == "GIVE":
		if kind != "item" or iid <= 0 or not FieldBagServiceRef.is_holdable_item(iid, _cache_dir) or _party_mons.is_empty():
			_emit_sfx("menu_cancel"); _show_message("There's no use for that here."); return
		_party_action = "GIVE"; _party_idx = clampi(_party_idx, 0, _party_mons.size() - 1)
		_mode = MODE_PARTY; _emit_sfx("menu_confirm"); _render_all()
	elif act == "TOSS":
		if kind != "item" or iid <= 0 or get_active_pocket_id() == FieldBagServiceRef.POCKET_KEY_ITEMS:
			_emit_sfx("menu_cancel"); return
		_toss_idx = 1; _mode = MODE_TOSS_CONFIRM; _emit_sfx("menu_confirm"); _render_all()

func _confirm_toss() -> void:
	if _toss_idx != 0: _mode = MODE_MENU; _emit_sfx("menu_cancel"); _render_all(); return
	var row := get_selected_row(); var iid := int(row.get("item_id", 0)); var pid := int(row.get("pocket_id", -1))
	if iid <= 0 or _db == null or not bool(_db.call("consume_inventory_item", iid, 1, pid)):
		_mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _render_all(); return
	_emit_sfx("menu_confirm"); _show_message("You threw away one {item:%d}." % iid)

func _activate_party_slot() -> void:
	if _party_idx < 0 or _party_idx >= _party_mons.size(): return
	var iid := int(get_selected_row().get("item_id", 0))
	var mname := _resolve_mon_name(_party_mons[_party_idx] as Object)
	if _party_action == "GIVE":
		var gres := FieldBagServiceRef.give_held_item(_db, _party_idx, iid, _cache_dir)
		if bool(gres.get("ok", false)):
			var prev_id := int(gres.get("returned_item_id", 0)); _emit_sfx("menu_confirm")
			_show_message(("%s gave you {item:%d} and is holding {item:%d} now." % [mname, prev_id, iid]) if prev_id > 0 else ("%s is holding {item:%d} now." % [mname, iid]))
		else:
			_emit_sfx("menu_cancel")
			_show_message("There's no use for that here." if str(gres.get("reason", "")) == "not_holdable" else ("It won't do anything for %s." % mname))
		return
	var mon: Object = _party_mons[_party_idx] as Object
	if _is_single_move_pp_item(iid) and mon != null:
		var moves: Array = mon.get("moves") as Array
		var pp_blocked_fainted := BagActionsRef.PP_ITEMS.has(iid) and int(mon.get("current_hp")) <= 0
		if not moves.is_empty() and not pp_blocked_fainted:
			_open_move_picker(mon, iid)
			return
	var ures := FieldBagServiceRef.use_item_on_party(_db, _party_idx, iid, -1, {"cache_dir": _cache_dir})
	_apply_party_item_result(ures, mname)

func _activate_move_slot(slot_idx: int = -2) -> void:
	var target_idx := _move_idx if slot_idx == -2 else slot_idx
	if _party_idx < 0 or _party_idx >= _party_mons.size(): return
	var mon: Object = _party_mons[_party_idx] as Object
	var moves: Array = mon.get("moves") as Array if mon != null else []
	var iid := int(get_selected_row().get("item_id", 0))
	if target_idx < 0 or target_idx >= mini(4, moves.size()) or not (moves[target_idx] is Dictionary) or not _is_move_row_enabled(moves[target_idx] as Dictionary, iid):
		return
	var mname := _resolve_mon_name(mon)
	var ures := FieldBagServiceRef.use_item_on_party(_db, _party_idx, iid, target_idx, {"cache_dir": _cache_dir})
	_apply_party_item_result(ures, mname)

func _apply_party_item_result(ures: Dictionary, mname: String) -> void:
	if not bool(ures.get("ok", false)):
		_emit_sfx("menu_cancel")
		_show_message("There's no use for that here." if str(ures.get("reason", "")) == "unsupported_field_item" else ("It won't do anything for %s." % mname))
		return
	_emit_sfx("menu_confirm")
	match str(ures.get("kind", "")):
		"heal":
			var healed := int(ures.get("healed", 0))
			if healed > 0: _show_message("%s got back %d HP." % [mname, healed])
			elif bool(ures.get("cured_status", false)): _show_message("%s feels well again." % mname)
			elif int(ures.get("stamina_restored", 0)) > 0: _show_message("%s looks rested." % mname)
			else: _show_message("%s got back %d HP." % [mname, healed])
		"revive": _show_message("%s is back on its feet." % mname)
		"status_cure": _show_message("%s feels well again." % mname)
		"pp_restore":
			var mid := int(ures.get("move_id", 0)); var ppr := int(ures.get("pp_restored", 0))
			if not bool(ures.get("all_moves", false)) and mid > 0:
				_show_message("{move:%d} got back %d PP." % [mid, ppr])
			else:
				var pp_amt := int(ures.get("pp_amount", -1))
				_show_message(("Each of %s's moves got back up to %d PP." % [mname, pp_amt]) if pp_amt > 0 else ("All of %s's moves have full PP again." % mname))
		"item_51":
			var mid2 := int(ures.get("move_id", 0))
			_show_message(("{move:%d} can be used more often now." % mid2) if mid2 > 0 else ("%s looks stronger." % mname))
		"vitamin": _show_message("%s looks stronger." % mname)
		_: _show_message("%s looks rested." % mname)

func _step_menu(delta: int) -> void:
	for _i in range(MENU_ACTIONS.size()):
		_menu_idx = posmod(_menu_idx + delta, MENU_ACTIONS.size())
		if is_menu_action_enabled(_menu_idx): break
	_emit_sfx("menu_move"); _render_all()

func _render_all() -> void:
	_text_audit.clear(); _row_hits.clear(); _menu_hits.clear(); _party_hits.clear(); _move_hits.clear(); _yesno_hits.clear(); _dot_hits.clear()
	for lyr in [_left_layer, _right_layer, _overlay_layer, _hint_layer]: clear_layer(lyr)
	if _mode == MODE_PARTY: _render_team()
	elif _mode == MODE_MOVE: _render_moves()
	else:
		_render_pocket(); _render_list()
	if _mode == MODE_MENU: _render_action_menu()
	elif _mode == MODE_TOSS_CONFIRM: _render_toss_confirm()
	hint(_hint_layer, "hint_bar", get_hint_text(), HINT_INK, HINT_SHADOW)

func _render_pocket() -> void:
	window(_left_layer, POCKET, "Pocket")
	text(_left_layer, "pocket:title", Rect2(38, 17, 94, 16), get_active_pocket_label().to_upper(), INK_BLUE, "normal", HORIZONTAL_ALIGNMENT_CENTER, false)
	more_mark(_left_layer, Vector2(20, 18), Vector2i.LEFT); more_mark(_left_layer, Vector2(141, 18), Vector2i.RIGHT)
	icon(_left_layer, POUCH, ItemIconsRef.pocket_pouch_texture(get_active_pocket_id(), _cache_dir, _no_rom))
	for i in range(FieldBagServiceRef.UI_POCKET_ORDER.size()):
		var at := DOTS + Vector2(i * DOT_PITCH, 0)
		card(_left_layer, Rect2(at, Vector2(9, 9)), RED if i == _pocket_idx else Color.WHITE, RED if i == _pocket_idx else Color.WHITE, HINT_INK)
		_dot_hits.append({"rect": Rect2(at - Vector2(3, 5), Vector2(DOT_PITCH, 19)), "pocket_idx": i})
	_render_words()

## The window along the bottom: what the chosen thing is, or what has just happened.
func _render_words() -> void:
	window(_left_layer, WORDS, "Words")
	if _mode == MODE_MESSAGE:
		text(_left_layer, "msg:body", Rect2(22, 238, 436, 50), _message_text)
		more_mark(_left_layer, Vector2(451, 279), Vector2i.DOWN)
		return
	var row := get_selected_row()
	if _mode == MODE_TOSS_CONFIRM:
		text(_left_layer, "toss:prompt", Rect2(22, 238, 436, 50), "Throw away one {item:%d}?" % int(row.get("item_id", 0)))
		return
	var tex := _row_icon_tex(row)
	_add_icon(_left_layer, Rect2(20, 238, 30, 30), tex)
	text(_left_layer, "detail:desc", Rect2(58 if tex != null else 22, 238, 400 if tex != null else 436, 50), str(row.get("desc", "")))

func _render_list() -> void:
	window(_right_layer, LIST, "List")
	var rows: Array = _rows_by_pocket[_pocket_idx] as Array
	var sel := clampi(_sel_by_pocket[_pocket_idx], 0, maxi(0, rows.size() - 1))
	var scr := clampi(_scroll_by_pocket[_pocket_idx], 0, maxi(0, rows.size() - VISIBLE_ROWS))
	if sel < scr: scr = sel
	elif sel >= scr + VISIBLE_ROWS: scr = sel - VISIBLE_ROWS + 1
	_scroll_by_pocket[_pocket_idx] = scr
	for i in range(scr, mini(rows.size(), scr + VISIBLE_ROWS)):
		var rd: Dictionary = rows[i] as Dictionary; var y := ROW_Y0 + (i - scr) * ROW_PITCH
		_row_hits.append({"rect": Rect2(LIST.position.x + 6, y, LIST.size.x - 12, ROW_PITCH), "row_idx": i})
		var kind := str(rd.get("kind", ""))
		_add_icon(_right_layer, Rect2(192, y - 2, 24, 24), _row_icon_tex(rd))
		var counted := (kind == "item")
		text(_right_layer, "row:%d:name" % i, Rect2(220, y + 2, 190 if counted else 238, 16), str(rd.get("name", "")), INK, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
		if counted:
			text(_right_layer, "row:%d:qty" % i, Rect2(410, y + 2, 48, 16), "x %d" % int(rd.get("qty", 0)), INK, "normal", HORIZONTAL_ALIGNMENT_RIGHT, false)
	arrow_at(_right_layer, Vector2(181, ROW_Y0 + (sel - scr) * ROW_PITCH))
	if scr > 0: more_mark(_right_layer, Vector2(316, 7), Vector2i.UP)
	if scr + VISIBLE_ROWS < rows.size(): more_mark(_right_layer, Vector2(316, 214), Vector2i.DOWN)

## A small window of things to pick from, by the right edge; its bottom stays above the words.
func _choices(labels: Array, chosen: int, top: float, source: String, usable: Callable) -> Array[Rect2]:
	var wide := Kit.list_width(labels, "", _cache_dir, _no_rom) + 6.0
	var tall := labels.size() * MENU_ROW + 15.0
	var at := Vector2(LIST.end.x - wide, clampf(top, LIST.position.y, WORDS.position.y - 2.0 - tall))
	window(_overlay_layer, Rect2(at, Vector2(wide, tall)), "Choices")
	var out: Array[Rect2] = []
	for i in labels.size():
		var r := Rect2(at.x + 5, at.y + 7 + i * MENU_ROW, wide - 10, MENU_ROW)
		text(_overlay_layer, "%s:%s" % [source, str(labels[i])], Rect2(at.x + 20, r.position.y + 2, wide - 27, 16), str(labels[i]), INK if bool(usable.call(i)) else INK_OFF, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
		out.append(r)
	arrow_at(_overlay_layer, Vector2(at.x + 9, at.y + 7 + chosen * MENU_ROW))
	return out

func _render_action_menu() -> void:
	var top := ROW_Y0 + (_sel_by_pocket[_pocket_idx] - _scroll_by_pocket[_pocket_idx]) * ROW_PITCH - 6
	var rects := _choices(MENU_ACTIONS, _menu_idx, top, "menu", is_menu_action_enabled)
	for i in rects.size():
		_menu_hits.append({"rect": rects[i], "action_idx": i, "enabled": is_menu_action_enabled(i)})

func _render_toss_confirm() -> void:
	var rects := _choices(["YES", "NO"], _toss_idx, WORDS.position.y, "toss", func(_i: int) -> bool: return true)
	for i in rects.size():
		_yesno_hits.append({"rect": rects[i], "choice_idx": i})

func _render_title(source: String, words: String) -> void:
	window(_right_layer, TITLE, "Title")
	text(_right_layer, source, Rect2(22, 17, 436, 16), words, INK, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)

## The team as six cards, two beside each other.
func _render_team() -> void:
	_render_title("party:hdr", ("Give {item:%d} to whom?" if _party_action == "GIVE" else "Use {item:%d} on whom?") % int(get_selected_row().get("item_id", 0)))
	for i in range(mini(6, _party_mons.size())):
		var r := Rect2(CARDS + Vector2((i / 3) * CARD_PITCH.x, (i % 3) * CARD_PITCH.y), CARD)
		_render_card(r, i, i == _party_idx)
		_party_hits.append({"rect": r, "party_idx": i})

func _render_card(r: Rect2, i: int, chosen: bool) -> void:
	var mon: Object = _party_mons[i] as Object
	if mon == null: return
	var hp := maxi(0, int(mon.get("current_hp"))); var mhp := _mon_max_hp(mon); var down := hp <= 0
	card(_right_layer, r, (CARD_DOWN_SEL if chosen else CARD_DOWN) if down else (CARD_IN_SEL if chosen else CARD_IN), CARD_EDGE_SEL if chosen else CARD_EDGE, CARD_LINE)
	icon(_right_layer, Rect2(r.position + Vector2(8, 4), Vector2(64, 64)), _party_icon_texture(mon))
	var x := r.position.x + 78; var y := r.position.y + 6
	text(_right_layer, "party:%d:name" % i, Rect2(x, y, 114, 16), _resolve_mon_name(mon), Color.WHITE, "normal", HORIZONTAL_ALIGNMENT_LEFT, false, CARD_SHADOW)
	var st := int(mon.get("status"))
	if down or STATUS_WORDS.has(st):
		badge(_right_layer, "party:%d:st" % i, Vector2(r.end.x - 34, y + 2), "FNT" if down else str(STATUS_WORDS[st]))
	text(_right_layer, "party:%d:lv" % i, Rect2(x, y + 17, 50, 16), "Lv %d" % int(mon.get("level")), Color.WHITE, "normal", HORIZONTAL_ALIGNMENT_LEFT, false, CARD_SHADOW)
	text(_right_layer, "party:%d:hp" % i, Rect2(x + 52, y + 17, 90, 16), "%d/%d" % [hp, mhp], Color.WHITE, "normal", HORIZONTAL_ALIGNMENT_RIGHT, false, CARD_SHADOW)
	bar(_right_layer, Vector2(x, y + 36), 142, hp, mhp)
	var held_id := int(mon.get("held_item_id"))
	text(_right_layer, "party:%d:held" % i, Rect2(x, y + 47, 142, 14), ("Holds: {item:%d}" % held_id) if held_id > 0 else "Holds: None", Color.WHITE, "small", HORIZONTAL_ALIGNMENT_LEFT, false, CARD_SHADOW)

func _render_moves() -> void:
	var iid := int(get_selected_row().get("item_id", 0))
	_render_title("move:hdr", "Use {item:%d} on which move?" % iid)
	if _party_idx < 0 or _party_idx >= _party_mons.size(): return
	_render_card(Rect2(CARDS, CARD), _party_idx, false)
	var moves: Array = (_party_mons[_party_idx] as Object).get("moves") as Array
	var box := Rect2(CARDS + Vector2(CARD_PITCH.x, 0), Vector2(CARD.x, 4 * ROW_PITCH + 14))
	window(_right_layer, box, "Moves")
	for i in range(mini(4, moves.size())):
		if not (moves[i] is Dictionary): continue
		var md: Dictionary = moves[i] as Dictionary
		var mid := int(md.get("move_id", 0))
		if mid <= 0: continue
		var y := box.position.y + 7 + i * ROW_PITCH
		var enabled := _is_move_row_enabled(md, iid); var ink := INK if enabled else INK_OFF
		_move_hits.append({"rect": Rect2(box.position.x + 6, y, box.size.x - 12, ROW_PITCH), "move_idx": i, "enabled": enabled})
		text(_right_layer, "move:%d:name" % i, Rect2(box.position.x + 24, y + 2, 118, 16), "{move:%d}" % mid, ink, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
		text(_right_layer, "move:%d:pp" % i, Rect2(box.position.x + 144, y + 2, 72, 16), "PP %d/%d" % [maxi(0, int(md.get("pp", 0))), maxi(0, int(md.get("pp_max", 0)))], ink, "normal", HORIZONTAL_ALIGNMENT_RIGHT, false)
		if enabled and i == _move_idx: arrow_at(_right_layer, Vector2(box.position.x + 11, y))
	_render_words()

func _input(event: InputEvent) -> void:
	if not _is_open or not visible: return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed: _handle_key(ke.keycode, ke.echo)
		_consume()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not leaves_by_mouse(event) and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed: _handle_click(on_page(mb.position))
		_consume()

## Three cards a side, in the team's order down the page: Up and Down go through them, Left and Right cross over.
func _step_card(dx: int, dy: int) -> void:
	var n := mini(6, _party_mons.size())
	if n < 2: return
	var to := posmod(_party_idx + dy, n)
	if dx != 0:
		to = _party_idx - 3 if _party_idx > 2 else mini(_party_idx + 3, n - 1)
		if n < 4: return
	_party_idx = to; _emit_sfx("menu_move"); _render_all()

func _handle_key(kc: Key, is_echo: bool) -> void:
	var confirm := (not is_echo and kc in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z])
	var cancel := (not is_echo and kc in [KEY_X, KEY_ESCAPE])
	if _mode == MODE_MESSAGE:
		if confirm or cancel or (not is_echo and kc == KEY_B):
			_mode = MODE_BROWSE; _message_text = ""; _emit_sfx("menu_confirm"); _render_all()
		return
	if _mode == MODE_TOSS_CONFIRM:
		if kc in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]: _toss_idx = 1 - _toss_idx; _emit_sfx("menu_move"); _render_all()
		elif confirm: _confirm_toss()
		elif cancel: _mode = MODE_MENU; _emit_sfx("menu_cancel"); _render_all()
		return
	if _mode == MODE_MOVE:
		if kc in [KEY_UP, KEY_W]: _step_move(-1)
		elif kc in [KEY_DOWN, KEY_S]: _step_move(1)
		elif confirm: _activate_move_slot()
		elif cancel: _mode = MODE_PARTY; _emit_sfx("menu_cancel"); _render_all()
		return
	if _mode == MODE_PARTY:
		var pcnt := mini(6, _party_mons.size())
		if kc in [KEY_UP, KEY_W]: _step_card(0, -1)
		elif kc in [KEY_DOWN, KEY_S]: _step_card(0, 1)
		elif kc in [KEY_LEFT, KEY_A]: _step_card(-1, 0)
		elif kc in [KEY_RIGHT, KEY_D]: _step_card(1, 0)
		elif confirm and pcnt > 0: _activate_party_slot()
		elif cancel: _mode = MODE_MENU; _emit_sfx("menu_cancel"); _render_all()
		return
	if _mode == MODE_MENU:
		if kc in [KEY_UP, KEY_W]: _step_menu(-1)
		elif kc in [KEY_DOWN, KEY_S]: _step_menu(1)
		elif confirm: _activate_menu_action()
		elif cancel: _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _render_all()
		return
	if cancel or (not is_echo and kc == KEY_B): close(); return
	if kc in [KEY_LEFT, KEY_A, KEY_Q]: switch_pocket(_pocket_idx - 1); _emit_sfx("menu_move"); return
	if kc in [KEY_RIGHT, KEY_D, KEY_E]: switch_pocket(_pocket_idx + 1); _emit_sfx("menu_move"); return
	var rows: Array = _rows_by_pocket[_pocket_idx] as Array
	if kc in [KEY_UP, KEY_W] and not rows.is_empty(): _sel_by_pocket[_pocket_idx] = posmod(_sel_by_pocket[_pocket_idx] - 1, rows.size()); _emit_sfx("menu_move"); _render_all()
	elif kc in [KEY_DOWN, KEY_S] and not rows.is_empty(): _sel_by_pocket[_pocket_idx] = posmod(_sel_by_pocket[_pocket_idx] + 1, rows.size()); _emit_sfx("menu_move"); _render_all()
	elif confirm: _activate_browse_row()

func _handle_click(pos: Vector2) -> void:
	if _mode == MODE_MESSAGE:
		if WORDS.has_point(pos): _mode = MODE_BROWSE; _message_text = ""; _emit_sfx("menu_confirm"); _render_all()
		return
	if _mode == MODE_TOSS_CONFIRM:
		for h in _yesno_hits:
			if (h["rect"] as Rect2).has_point(pos): _toss_idx = int(h["choice_idx"]); _confirm_toss(); return
		return
	if _mode == MODE_MOVE:
		for h in _move_hits:
			if (h["rect"] as Rect2).has_point(pos):
				if not bool(h.get("enabled", false)): return
				var mi := int(h["move_idx"])
				if mi == _move_idx: _activate_move_slot(mi)
				else: _move_idx = mi; _emit_sfx("menu_move"); _render_all()
				return
		return
	if _mode == MODE_PARTY:
		for h in _party_hits:
			if (h["rect"] as Rect2).has_point(pos):
				var pi := int(h["party_idx"])
				if pi == _party_idx: _activate_party_slot()
				else: _party_idx = pi; _emit_sfx("menu_move"); _render_all()
				return
		return
	if _mode == MODE_MENU:
		for h in _menu_hits:
			if (h["rect"] as Rect2).has_point(pos):
				if bool(h.get("enabled", false)): _menu_idx = int(h["action_idx"]); _activate_menu_action()
				return
		return
	if PREV_POCKET.has_point(pos): switch_pocket(_pocket_idx - 1); _emit_sfx("menu_move"); return
	if NEXT_POCKET.has_point(pos): switch_pocket(_pocket_idx + 1); _emit_sfx("menu_move"); return
	for dh in _dot_hits:
		if (dh["rect"] as Rect2).has_point(pos): switch_pocket(int(dh["pocket_idx"])); _emit_sfx("menu_move"); return
	for rh in _row_hits:
		if (rh["rect"] as Rect2).has_point(pos):
			var ri := int(rh["row_idx"])
			if ri == _sel_by_pocket[_pocket_idx]: _activate_browse_row()
			else: _sel_by_pocket[_pocket_idx] = ri; _emit_sfx("menu_move"); _render_all()
			return
