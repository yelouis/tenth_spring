class_name GardenScreen
extends "res://ui/sheet_screen.gd"

## game/ui/garden_screen.gd — the Berry Garden: eight plots of soil on the grass, what the chosen one says, and the four things to do (Item 191, Decisions 121, 143 and 185)
## The page, its windows and its letters are sheet_screen.gd's. The plants are drawn here.

const ItemIconsRef := preload("res://ui/item_icons.gd")
const GardenServiceRef := preload("res://home/garden_service.gd")

const MODE_BROWSE := "browse"; const MODE_PICKER := "picker"; const MODE_MESSAGE := "message"

const GROUND := Color8(120, 192, 112, 255); const STRIPE := Color8(132, 204, 124, 255)
const HINT_INK := Color8(32, 70, 32, 255); const HINT_SHADOW := Color8(158, 220, 148, 255)
const TITLE := Rect2(8, 4, 464, 28)
const PLOT := Rect2(8, 35, 113, 83); const PLOT_PITCH := Vector2(117, 86)
const SAYS := Rect2(8, 207, 324, 91); const TO_DO := Rect2(336, 207, 136, 91)
const PICKER := Rect2(96, 34, 288, 36); const PICKER_VISIBLE_ROWS := 9; const PICKER_ROW := 20
const BTN_LABELS: Array[String] = ["WATER", "PLANT", "PICK", "CLOSE"]
const HINT_TEXT := "Arrows  choose a plot        Enter  act        X  close"
const HINT_PICKER := "Up / Down  choose        Enter  plant        X  cancel"

const SOIL := Color8(184, 128, 80, 255); const SOIL_LIT := Color8(216, 168, 112, 255); const SOIL_DARK := Color8(144, 96, 56, 255); const SOIL_LINE := Color8(96, 64, 40, 255)
const PICK_EDGE := Color8(255, 136, 40, 255)
const TAG := Color8(248, 248, 240, 255); const TAG_READY := Color8(200, 244, 176, 255)
const LEAF := [Color8(24, 72, 40, 255), Color8(48, 120, 56, 255), Color8(80, 168, 72, 255), Color8(136, 216, 104, 255)]      # its edge, in the shade, in the light, where the sun falls
## Each plant is a few round clumps of leaves on a stem: across, down, how wide. The ones named last lie in front.
const SPROUT: Array = [[11, 9, 5], [21, 9, 5]]
const GROWING: Array = [[16, 9, 7], [8, 16, 7], [24, 16, 7], [16, 18, 7]]
const GROWN: Array = [[27, 12, 10], [45, 12, 10], [13, 20, 10], [59, 20, 10], [36, 17, 12], [24, 27, 9], [48, 27, 9]]

var _game_day_override: int = -1; var _game_day: int = 1
var _mode: String = MODE_BROWSE; var _plot_idx: int = 0
var _plots: Array[Dictionary] = []; var _bag_berries: Array[Dictionary] = []
var _picker_idx: int = 0; var _picker_scroll: int = 0
var _message_text: String = ""; var _last_message: String = ""
var _main_layer: Control = null; var _over_layer: Control = null
var _art: Dictionary = {}            # the plants and the drop, once drawn


static func open_overlay(host: Node, db: Object, underlying_view: Node = null, opts: Dictionary = {}) -> Control:
	if host == null: return null
	var existing := host.get_node_or_null("GardenOverlayLayer")
	if existing != null and is_instance_valid(existing):
		var sc := existing.get_node_or_null("GardenScreen") as Control
		if sc != null: return sc
	var layer := CanvasLayer.new()
	layer.name = "GardenOverlayLayer"; layer.layer = int(opts.get("layer", 58)); layer.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(layer)
	var self_scr := load("res://ui/garden_screen.gd") as GDScript
	var screen := self_scr.new() as Control
	screen.name = "GardenScreen"; screen.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(screen)

	var prev_mode := Node.PROCESS_MODE_INHERIT
	if underlying_view != null and is_instance_valid(underlying_view):
		prev_mode = underlying_view.process_mode; underlying_view.process_mode = Node.PROCESS_MODE_DISABLED
	if opts.has("battle_audio") and opts["battle_audio"] is Node: screen.set_battle_audio(opts["battle_audio"] as Node)

	screen.closed.connect(func():
		if is_instance_valid(layer): layer.queue_free()
		if underlying_view != null and is_instance_valid(underlying_view):
			underlying_view.process_mode = prev_mode
		var on_close: Variant = opts.get("on_closed", Callable())
		if on_close is Callable and (on_close as Callable).is_valid(): (on_close as Callable).call()
	, CONNECT_ONE_SHOT)

	screen.open_for_db(db, str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)), bool(opts.get("no_rom", false)), int(opts.get("game_day", -1)))
	return screen


func _emit_sfx(cue_name: String) -> void:
	sound(cue_name, "garden", {"plot": _plot_idx, "mode": _mode})

func _build_page_once() -> void:
	if _page != null: return
	make_page(GROUND, STRIPE)
	_main_layer = make_layer("MainLayer"); _over_layer = make_layer("OverLayer")

func _keep(key: String, img: Image) -> Texture2D:
	_art[key] = ImageTexture.create_from_image(img)
	return _art[key] as Texture2D

## A bed of loose soil: rows of ridges, lit along the top and dark in the furrow, with a few clods; its corners are round.
func _soil(chosen: bool) -> Texture2D:
	var key := "soil%s" % chosen
	if _art.has(key): return _art[key] as Texture2D
	var w := int(PLOT.size.x); var h := int(PLOT.size.y); var img := Image.create(w, h, false, Image.FORMAT_RGBA8); var edge := PICK_EDGE if chosen else SOIL_LIT
	for y in h:
		for x in w:
			var corner := mini(x, w - 1 - x) + mini(y, h - 1 - y); var rim := mini(mini(x, w - 1 - x), mini(y, h - 1 - y))
			if corner < 4: continue
			var ridge := posmod(y + int(round(sin(x * 0.42) * 1.2)), 11); var clod := posmod(x * 37 + y * 101 + x * y * 7, 53)
			var ink: Color = SOIL_LIT if ridge == 0 else (SOIL_DARK if ridge >= 9 else SOIL)
			if clod == 0 and ridge < 8: ink = SOIL_DARK
			elif clod == 1 and ridge < 8: ink = SOIL_LIT
			if rim == 0 or corner == 4: ink = SOIL_LINE
			elif rim <= 2 or corner <= 7: ink = edge
			elif rim == 3 or corner == 8: ink = SOIL_LINE
			img.set_pixel(x, y, ink)
	return _keep(key, img)

func _plant(key: String, clumps: Array, wide: int, tall: int) -> Texture2D:
	if _art.has(key): return _art[key] as Texture2D
	var img := Image.create(wide, tall + 5, false, Image.FORMAT_RGBA8); var mid := wide / 2
	for x in range(mid - 11, mid + 11):                                  # the heap of soil it stands in
		var lift := int(round(4.0 * sqrt(maxf(0.0, 1.0 - pow((x - mid + 0.5) / 11.0, 2.0)))))
		for y in range(tall - lift, tall + lift): img.set_pixel(x, y, SOIL_LIT if y == tall - lift else (SOIL_LINE if y == tall + lift - 1 else SOIL_DARK))
	for y in range(8, tall): for x in range(mid - 2, mid + 2): img.set_pixel(x, y, LEAF[0] if x in [mid - 2, mid + 1] else LEAF[1])
	for c in clumps:
		for y in range(maxi(0, c[1] - c[2]), mini(tall, c[1] + c[2] + 1)):
			for x in range(maxi(0, c[0] - c[2]), mini(wide, c[0] + c[2] + 1)):
				var far := Vector2(x - c[0], y - c[1]).length() + (0.7 if c[2] > 6 and posmod(x + y, 5) == 0 else 0.0)
				if far > c[2]: continue
				var lit := float(c[0] - x + c[1] - y) / float(c[2])
				img.set_pixel(x, y, LEAF[0] if far > c[2] - 1.2 else (LEAF[3] if lit > 0.55 else (LEAF[2] if lit > -0.35 else LEAF[1])))
	return _keep(key, img)

func _drop() -> Texture2D:
	if _art.has("drop"): return _art["drop"] as Texture2D
	var rows: Array[String] = ["...k...", "..kwk..", "..kbk..", ".kwbbk.", ".kbbbk.", "kwbbbbk", "kwbbbbk", "kbbbbbk", ".kbbbk.", "..kkk.."]
	var img := Image.create(7, 10, false, Image.FORMAT_RGBA8); var inks := {"k": Color8(24, 72, 136, 255), "b": Color8(80, 176, 248, 255), "w": Color8(192, 236, 255, 255)}
	for y in 10: for x in 7: img.set_pixel(x, y, inks.get(rows[y][x], Color(0, 0, 0, 0)))
	return _keep("drop", img)

func open_for_db(db: Object, cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false, game_day: int = -1) -> void:
	use_cache(db, cache_dir, no_rom); _game_day_override = game_day
	_build_page_once(); _release_stale_focus()
	_plot_idx = 0; _picker_idx = 0; _picker_scroll = 0; _mode = MODE_BROWSE
	_message_text = ""; _last_message = ""; _is_open = true; visible = true
	_reload_state(); _refresh_all(); _emit_sfx("menu_confirm")

func close() -> void:
	if not _is_open: return
	_is_open = false; visible = false; _emit_sfx("menu_cancel"); closed.emit()

func is_garden_open() -> bool: return _is_open
func get_mode() -> String: return _mode
func get_selected_plot_index() -> int: return _plot_idx
func get_game_day() -> int: return _game_day
func get_last_message() -> String: return _last_message
func get_picker_index() -> int: return _picker_idx
func get_bag_berries() -> Array[Dictionary]: return _bag_berries.duplicate(true)

func get_selected_plot() -> Dictionary:
	return (_plots[_plot_idx] as Dictionary).duplicate(true) if (_plot_idx >= 0 and _plot_idx < _plots.size()) else {}

func select_plot(idx: int) -> void:
	_plot_idx = clampi(idx, 0, GardenServiceRef.PLOT_COUNT - 1); _refresh_all()

func is_action_enabled(action: String) -> bool:
	var ps := get_selected_plot()
	match action:
		"WATER": return bool(ps.get("can_water", false))
		"PLANT": return str(ps.get("state", "empty")) == "empty" and not _bag_berries.is_empty()
		"PICK": return bool(ps.get("can_pick", false))
		"CLOSE": return true
	return false

func _reload_state() -> void:
	_game_day = _game_day_override if _game_day_override > 0 else GardenServiceRef.current_game_day(_db)
	_plots = GardenServiceRef.get_all_plot_states(_db, _game_day)
	_bag_berries = GardenServiceRef.get_bag_berries(_db)
	_picker_idx = clampi(_picker_idx, 0, maxi(0, _bag_berries.size() - 1))

func _show_message(msg: String) -> void:
	_message_text = TextTokensRef.resolve(msg, _cache_dir); _last_message = _message_text
	_mode = MODE_MESSAGE; _reload_state(); _refresh_all()

func _run_action(action: String) -> void:
	if action == "CLOSE": close(); return
	if not is_action_enabled(action): _emit_sfx("menu_cancel"); return
	if action == "PLANT":
		_picker_idx = 0; _picker_scroll = 0; _mode = MODE_PICKER; _emit_sfx("menu_confirm"); _refresh_all()
	elif action == "WATER":
		var wres := GardenServiceRef.water(_db, _plot_idx, _game_day)
		if bool(wres.get("ok", false)): _emit_sfx("menu_confirm"); _show_message(str(wres["message"]))
		else: _emit_sfx("menu_cancel")
	elif action == "PICK":
		var pres := GardenServiceRef.pick(_db, _plot_idx, _game_day, _cache_dir)
		if bool(pres.get("ok", false)): _emit_sfx("menu_confirm"); _show_message(str(pres["message"]))
		else: _emit_sfx("menu_cancel")

func _activate_plot_default_action() -> void:
	var act := _default_action(get_selected_plot())
	if act != "": _run_action(act)
	else: _emit_sfx("menu_cancel")

func _confirm_picker_plant() -> void:
	if _picker_idx < 0 or _picker_idx >= _bag_berries.size(): _emit_sfx("menu_cancel"); return
	var bid := int((_bag_berries[_picker_idx] as Dictionary).get("item_id", 0))
	var res := GardenServiceRef.plant(_db, _plot_idx, bid, _game_day, _cache_dir)
	if bool(res.get("ok", false)): _emit_sfx("menu_confirm"); _show_message(str(res["message"]))
	else: _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _refresh_all()

static func format_plot_title(ps: Dictionary) -> String:
	var st := str(ps.get("state", "empty")); var bid := int(ps.get("berry_item_id", 0))
	if st == "empty" or bid <= 0: return "Empty plot"
	if st == "ready": return "{item:%d}  -  ready to pick" % bid
	var dl := int(ps.get("days_left", 1))
	return ("{item:%d}  -  ready tomorrow" % bid) if dl == 1 else ("{item:%d}  -  ready in %d days" % [bid, dl])

static func format_plot_body(ps: Dictionary) -> String:
	var st := str(ps.get("state", "empty"))
	if st == "empty":
		return "Plant a berry from your bag. It's ready in 2 days, or 3 for a rare one, and gives 2, plus 1 for each day you water it."
	var w := int(ps.get("water_count", 0)); var g := int(ps.get("growth_days_required", 2))
	if st == "ready":
		return "Ready: it gives %d. Berries never wither, so there's no rush to pick them." % (2 + w)
	if bool(ps.get("watered_today", false)):
		return "Watered %d of %d days: it will give %d. Berries never wither, so there's no rush to pick them." % [w, g, 2 + w]
	if w == 0:
		return "Not watered yet: it will give 2. Water it today and it gives 3. Berries never wither, so there's no rush to pick them."
	return "Watered %d of %d days so far: it will give %d. Water it today and it gives %d. Berries never wither, so there's no rush to pick them." % [w, g, 2 + w, 3 + w]

static func format_plot_badge(ps: Dictionary) -> String:
	var st := str(ps.get("state", "empty"))
	if st == "empty": return "EMPTY"
	if st == "ready": return "READY - %d" % int(ps.get("yield_qty", 2))
	var dl := int(ps.get("days_left", 1))
	return "1 DAY LEFT" if dl == 1 else ("%d DAYS LEFT" % dl)

func _default_action(ps: Dictionary) -> String:
	match str(ps.get("state", "empty")):
		"empty": return "PLANT"
		"ready": return "PICK"
	return "WATER" if bool(ps.get("can_water", false)) else ""

func plot_rect(i: int) -> Rect2:
	return Rect2(PLOT.position + PLOT_PITCH * Vector2(i % 4, i / 4), PLOT.size)

func _where() -> Array: return [_plot_idx, _picker_idx]

func _refresh_all() -> void:
	_text_audit.clear(); _hits.clear()
	clear_layer(_main_layer); clear_layer(_over_layer)
	window(_main_layer, TITLE)
	text(_main_layer, "garden:title", Rect2(20, 10, 200, 16), "BERRY GARDEN", INK_BLUE, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
	var planted := _plots.filter(func(p: Dictionary) -> bool: return str(p.get("state", "empty")) != "empty").size()
	text(_main_layer, "garden:status", Rect2(220, 12, 240, 13), "Day %d - %d of 8 plots planted" % [_game_day, planted], INK_QUIET, "small", HORIZONTAL_ALIGNMENT_RIGHT, false)
	for i in range(GardenServiceRef.PLOT_COUNT): _render_plot(i, _plots[i] if i < _plots.size() else {})
	if _mode == MODE_MESSAGE: _render_message(); return
	var cur := get_selected_plot()
	window(_main_layer, SAYS); window(_main_layer, TO_DO)
	text(_main_layer, "detail:title", Rect2(20, 213, 302, 16), format_plot_title(cur), INK_BLUE, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
	text(_main_layer, "detail:body", Rect2(20, 229, 302, 63), format_plot_body(cur))
	for i in BTN_LABELS.size():
		var act := BTN_LABELS[i]; var on := is_action_enabled(act)
		var at := TO_DO.position + Vector2(22 + 60 * (i % 2), 22 + 32 * (i / 2))
		text(_main_layer, "btn:%s" % act, Rect2(at, Vector2(44, 16)), act, INK if on else INK_OFF, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
		if on and act == _default_action(cur): arrow_at(_main_layer, at + Vector2(-10, 0))
		if on: touch(Rect2(at - Vector2(12, 7), Vector2(58, 30)), _run_action.bind(act))
	if _mode == MODE_PICKER: _render_picker()
	else: hint(_main_layer, "garden:hint", HINT_TEXT, HINT_INK, HINT_SHADOW)

func _render_plot(i: int, ps: Dictionary) -> void:
	var pr := plot_rect(i); var at := pr.position
	icon(_main_layer, pr, _soil(i == _plot_idx))
	touch(pr, func(): if _plot_idx != i: _plot_idx = i; _emit_sfx("menu_move"); _refresh_all())
	var st := str(ps.get("state", "empty")); var bid := int(ps.get("berry_item_id", 0)); var mid := at.x + floorf(pr.size.x / 2.0)
	var berry := ItemIconsRef.icon_for(bid, _cache_dir, _no_rom) if st in ["growing", "ready"] and bid > 0 else null
	if st == "planted": icon(_main_layer, Rect2(mid - 16, at.y + 34, 32, 27), _plant("sprout", SPROUT, 32, 22))
	elif st == "growing": icon(_main_layer, Rect2(mid - 16, at.y + 23, 32, 38), _plant("growing", GROWING, 32, 33))
	elif st == "ready":
		icon(_main_layer, Rect2(mid - 36, at.y + 14, 72, 47), _plant("grown", GROWN, 72, 42))
		for spot in [Vector2(-22, 26), Vector2(0, 21), Vector2(22, 27)]: icon_in(_main_layer, Rect2(Vector2(mid - 12, at.y) + spot, Vector2(24, 24)), berry)
	if st == "growing" and berry != null: icon_in(_main_layer, Rect2(at + Vector2(80, 5), Vector2(28, 26)), berry).modulate.a = 0.6
	if bool(ps.get("watered_today", false)):
		icon(_main_layer, Rect2(at + Vector2(7, 6), Vector2(7, 10)), _drop())
		text(_main_layer, "plot:%d:watered" % i, Rect2(at + Vector2(18, 6), Vector2(80, 13)), "WATERED", Color.WHITE, "small", HORIZONTAL_ALIGNMENT_LEFT, false, SOIL_LINE)
	var tag := Rect2(at + Vector2(5, 62), Vector2(pr.size.x - 10, 16))
	fill(_main_layer, tag, SOIL_LINE); fill(_main_layer, tag.grow(-1), TAG_READY if st == "ready" else TAG)
	text(_main_layer, "plot:%d:badge" % i, Rect2(tag.position + Vector2(2, 2), tag.size - Vector2(4, 2)), format_plot_badge(ps), INK_GREEN if st == "ready" else (INK_OFF if st == "empty" else INK), "small", HORIZONTAL_ALIGNMENT_CENTER, false)

func _render_picker() -> void:
	_hits.clear()
	var box := PICKER.grow_individual(0, 0, 0, PICKER_ROW * mini(_bag_berries.size(), PICKER_VISIBLE_ROWS))
	window(_over_layer, box)
	var x := int(PICKER.position.x); var y := int(PICKER.position.y); var count := _bag_berries.size()
	text(_over_layer, "picker:hdr", Rect2(x + 12, y + 8, 264, 16), "Plant which berry?", INK_BLUE, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
	_picker_scroll = clampi(_picker_scroll, maxi(0, _picker_idx - PICKER_VISIBLE_ROWS + 1), mini(_picker_idx, maxi(0, count - PICKER_VISIBLE_ROWS)))
	for i in range(_picker_scroll, mini(count, _picker_scroll + PICKER_VISIBLE_ROWS)):
		var bid := int(_bag_berries[i]["item_id"]); var ry := y + 28 + (i - _picker_scroll) * PICKER_ROW
		icon_in(_over_layer, Rect2(x + 24, ry - 2, 24, 20), ItemIconsRef.icon_for(bid, _cache_dir, _no_rom))
		text(_over_layer, "picker:%d:name" % i, Rect2(x + 52, ry, 120, 16), "{item:%d}" % bid, INK, "normal", HORIZONTAL_ALIGNMENT_LEFT, false)
		text(_over_layer, "picker:%d:days" % i, Rect2(x + 176, ry + 2, 48, 13), "%d days" % GardenServiceRef.growth_days(bid), INK_QUIET, "small", HORIZONTAL_ALIGNMENT_RIGHT, false)
		text(_over_layer, "picker:%d:qty" % i, Rect2(x + 230, ry, 46, 16), "x %d" % int(_bag_berries[i]["qty"]), INK, "normal", HORIZONTAL_ALIGNMENT_RIGHT, false)
		if i == _picker_idx: arrow_at(_over_layer, Vector2(x + 12, ry))
		touch(Rect2(x + 8, ry - 2, 272, PICKER_ROW), func(): _picker_idx = i; _confirm_picker_plant(), func(): _picker_idx = i)
	if _picker_scroll > 0: more_mark(_over_layer, Vector2(PICKER.get_center().x - 4, y - 1), Vector2i.UP)
	if _picker_scroll + PICKER_VISIBLE_ROWS < count: more_mark(_over_layer, Vector2(PICKER.get_center().x - 4, box.end.y - 8), Vector2i.DOWN)
	hint(_over_layer, "picker:hint", HINT_PICKER, HINT_INK, HINT_SHADOW)

func _render_message() -> void:
	_hits.clear()
	var tall := maxi(2, lines_of(_message_text, 440).size()) * LINE + 16
	var box := Rect2(SAYS.position.x, SAYS.end.y - tall, 464, tall)
	window(_over_layer, box)
	text(_over_layer, "msg:body", Rect2(20, box.position.y + 7, 440, tall - 14), _message_text)
	hint(_over_layer, "msg:cont", "Enter / X", HINT_INK, HINT_SHADOW)
	touch(box, _after_message)

func _after_message() -> void:
	_mode = MODE_BROWSE; _message_text = ""; _emit_sfx("menu_confirm"); _refresh_all()

func _input(event: InputEvent) -> void:
	if not _is_open or not visible: return
	if event is InputEventKey:
		if event.pressed: _handle_key((event as InputEventKey).keycode, event.is_echo())
	elif not from_mouse(event): return
	_consume()

func _handle_key(kc: Key, is_echo: bool) -> void:
	var confirm := (not is_echo and kc in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z])
	var cancel := (not is_echo and kc in [KEY_X, KEY_ESCAPE])
	if _mode == MODE_MESSAGE:
		if confirm or cancel: _after_message()
		return
	if _mode == MODE_PICKER:
		var step := -1 if kc in [KEY_UP, KEY_W] else (1 if kc in [KEY_DOWN, KEY_S] else 0)
		if step != 0 and not _bag_berries.is_empty(): _picker_idx = posmod(_picker_idx + step, _bag_berries.size()); _emit_sfx("menu_move"); _refresh_all()
		elif confirm: _confirm_picker_plant()
		elif cancel: _mode = MODE_BROWSE; _emit_sfx("menu_cancel"); _refresh_all()
		return
	if cancel: close(); return
	if confirm: _activate_plot_default_action(); return
	var col := _plot_idx % 4; var row := _plot_idx / 4
	if kc in [KEY_LEFT, KEY_A]: col = posmod(col - 1, 4)
	elif kc in [KEY_RIGHT, KEY_D]: col = posmod(col + 1, 4)
	elif kc in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]: row = 1 - row
	else: return
	_plot_idx = row * 4 + col; _emit_sfx("menu_move"); _refresh_all()
