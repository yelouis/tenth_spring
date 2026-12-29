extends Node

# home_room_test.gd — Home is a room you walk in, with a menu on X (Decision 170)
# Contract: docs/design_famous_places.md §3.1, docs/design_story_and_world.md §2.5
#  1. X opens the menu and X closes it, one press each; the walker takes no key while it is open.
#  2. A real click on the middle of each menu row does that row's thing and no other row's. The same with the keys.
#  3. Every thing in the room can be walked up to and used, and does what its row in the menu does; the bed asks first.
#  4. The door leads to the garden. Walking about at Home leaves the save as it was.
#  5. Every window is as large as its words (Item 253): the sign with the name of every place on the map, near or far off, day 1 or day 1000, and
#     every help line. No line is cut, no window leaves the screen, and no two of them touch. A message and a question stand in the streets' own
#     windows (Decision 182).
#  6. The mouse alone is enough: the "X  MENU" window opens the menu, a click beside it closes it, a click turns the page of a message.

const HomeHubScene := preload("res://scenes/home_hub.tscn")
const Kit := preload("res://ui/screen_kit.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const YesNoPrompt := preload("res://ui/emerald_yes_no_prompt.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")
const JourneyService := preload("res://home/journey_service.gd")
const PlayerWalkerRef := preload("res://world/player_walker.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const TEST_DB_PATH := "user://test/home_room_test.db"
const TEST_TMP_PATH := "user://test/home_room_test.db.tmp"
## The menu from the top down: what a row does, and the signal that says so.
const ROWS: Array = [
	["travel", "distort_requested"], ["rest", "party_rested"], ["pc_box", "pc_box_requested"], ["bag", "field_bag_requested"],
	["journal", "journal_requested"], ["garden", "garden_requested"], ["look", "character_changed"],
	["difficulty", "difficulty_changed"],
]
const MENU_ROWS := 8
const DIRS := {"N": Vector2i(0, -1), "S": Vector2i(0, 1), "E": Vector2i(1, 0), "W": Vector2i(-1, 0)}

## Stands in for main.gd: a real one would open the whole screen behind each row.
class Host extends Node2D:
	func open_town_map() -> void: pass
	func open_pc_box_overlay(_v: Node, _home: bool, _opts: Dictionary) -> void: pass
	func open_journal_overlay(_v: Node, _pid: String, _opts: Dictionary) -> void: pass
	func open_field_bag_overlay(_v: Node, _opts: Dictionary) -> void: pass
	func open_garden_overlay(_v: Node, _opts: Dictionary) -> void: pass

var _vp: SubViewport = null
var _hub: Control = null
var _heard: Array[String] = []

func _fail(msg: String) -> bool:
	push_error("FAIL [home_room_test]: " + msg)
	_cleanup()
	return false

func _cleanup() -> void:
	if _vp != null and is_instance_valid(_vp):
		remove_child(_vp)
		_vp.free()
	_vp = null
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp"]:
		if FileAccess.file_exists(TEST_DB_PATH + suf):
			DirAccess.remove_absolute(TEST_DB_PATH + suf)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _open_home() -> void:
	if _vp != null and is_instance_valid(_vp):
		remove_child(_vp)
		_vp.free()
	_vp = SubViewport.new()
	_vp.size = Vector2i(960, 640)
	add_child(_vp)
	var host := Host.new()
	_vp.add_child(host)
	_hub = HomeHubScene.instantiate() as Control
	host.add_child(_hub)
	_hub.call("set_battle_ui_cache", AssetDBRef.DEFAULT_CACHE_DIR, true)
	_heard.clear()
	for r in ROWS:
		var act := str(r[0])
		if act in ["rest", "look", "difficulty"]:
			_hub.connect(str(r[1]), func(_x): _heard.append(act))
		else:
			_hub.connect(str(r[1]), func(): _heard.append(act))

func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.pressed = down
		_vp.push_input(ev, true)

func _click(at: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	_vp.push_input(mv, true)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		_vp.push_input(ev, true)

func _open() -> bool:
	return bool(_hub.call("is_menu_open"))

func _walker() -> Node2D:
	return _hub.call("get_room").call("get_walker") as Node2D

func _shut_dialogue() -> void:
	var dlg: Control = _hub.call("get_dialogue_box")
	if bool(dlg.call("is_open")):
		dlg.call("close")
	_hub.call("_sync_modal_input_lock")      # the game does this once the frame is over

func _save_as_text() -> String:
	return JSON.stringify([DB.query_rows("SELECT * FROM player_session;"), DB.query_rows("SELECT * FROM meta ORDER BY key;")])

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return _fail("the test database isn't the test's own")
	_cleanup()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	JourneyService.choose_home(DB, str(JourneyService.ready_cities()[0]["id"]))

	# 1. X opens, X closes
	_open_home()
	if _open() or not bool(_walker().get("input_enabled")):
		return _fail("Home should open on the room, with the walker free")
	for n in 2:
		_key(KEY_X)
		if not _open() or bool(_walker().get("input_enabled")):
			return _fail("X should open the menu and hold the walker still")
		_key(KEY_X)
		if _open() or not bool(_walker().get("input_enabled")):
			return _fail("X should close the menu and free the walker")

	# 2. each row, by a click on its middle and by the keys
	for how in ["click", "keys"]:
		for i in ROWS.size():
			_open_home()
			_key(KEY_X)
			var b := _hub.call("get_focused_button") as Button
			if how == "click":
				b = (_hub.get("_focus_buttons") as Array)[i] as Button
				_click(b.get_global_transform_with_canvas() * (b.size * 0.5))
			else:
				for k in i:
					_key(KEY_DOWN)
				_key(KEY_ENTER)
			if str(ROWS[i][0]) == "difficulty":             # it asks first, in the menu's place
				if not _heard.is_empty() or _hub.call("get_difficulty_list") == null:
					return _fail("%s on row %d should open the list of difficulties" % [how, i])
				_key(KEY_ENTER)
			if _heard != ([str(ROWS[i][0])] as Array[String]):
				return _fail("%s on row %d should do '%s', did %s" % [how, i, str(ROWS[i][0]), str(_heard)])

	# 3. the things in the room
	_open_home()
	var room: Node2D = _hub.call("get_room")
	var spots: Dictionary = room.call("get_spots")
	var acts := {}
	for tile in spots:
		acts[str(spots[tile])] = true
	for want in ["travel", "rest", "pc_box", "journal", "look"]:
		if not acts.has(want):
			return _fail("nothing in the room does '%s' (%s)" % [want, str(acts.keys())])
	var view: Node2D = room.call("get_view")
	var reach := _reachable(view, _walker().get("grid_pos") as Vector2i)
	for tile in spots:
		var act := str(spots[tile])
		var stand := Vector2i(-1, -1)
		var face := ""
		for d in DIRS:
			if reach.has((tile as Vector2i) - (DIRS[d] as Vector2i)):
				stand = (tile as Vector2i) - (DIRS[d] as Vector2i)
				face = d
		if face.is_empty():
			continue                    # the back of something wide: its other tiles answer
		acts.erase(act)
		_heard.clear()
		_walker().call("place_at", stand, face)
		_key(KEY_Z)
		if act == "rest":
			var ask := _hub.find_child("RestPrompt", true, false) as Control
			if ask == null or not bool(ask.call("is_open")) or not _heard.is_empty():
				return _fail("the bed should ask before anyone sleeps (heard %s, at %s facing %s)" % [str(_heard), str(stand), face])
			_key(KEY_Z)
		if _heard != ([act] as Array[String]):
			return _fail("the thing at %s should do '%s', did %s" % [str(tile), act, str(_heard)])
		_shut_dialogue()
	acts.erase("garden")
	if not acts.is_empty():
		return _fail("out of reach: %s" % str(acts.keys()))

	# 4. the door, and a walk that leaves no mark
	_open_home()
	var before := _save_as_text()
	var w := _walker()
	w.set("live_input_enabled", false)
	for d in ["E", "E", "S", "S", "W", "N", "E", "E", "E", "S"]:
		w.call("step_simulation", PlayerWalkerRef.walk_step_duration() * 2.5, DIRS[d], false)
		w.call("step_simulation", PlayerWalkerRef.walk_step_duration() * 2.5, Vector2i.ZERO, false)
	if _save_as_text() != before:
		return _fail("walking about at Home changed the save")
	_heard.clear()
	var mats: Array = room_mats()
	if mats.is_empty():
		return _fail("the room has no door")
	w.call("place_at", mats[0], "S")
	w.call("step_simulation", PlayerWalkerRef.walk_step_duration() * 2.5, Vector2i(0, 1), false)
	if _heard != (["garden"] as Array[String]):
		return _fail("the door should lead to the garden, did %s" % str(_heard))

	# 5. the words
	_open_home()
	_key(KEY_X)
	if not str(_hub.call("get_sign_text")).begins_with("HOME, near ") or not str(_hub.call("get_sign_text")).contains("Day 1"):
		return _fail("the sign should name the home city and the day: '%s'" % str(_hub.call("get_sign_text")))
	var cut := words_error(_hub, AssetDBRef.DEFAULT_CACHE_DIR, true)
	if not cut.is_empty():
		return _fail(cut)

	# 6. the mouse alone
	_open_home()
	var hint := _hub.find_child("Hint", true, false) as Control
	_click(hint.get_global_transform_with_canvas() * (hint.size * 0.5))
	if not _open():
		return _fail("a click on 'X  MENU' should open the menu")
	var board := _hub.find_child("Board", true, false) as Control
	_click(board.get_global_transform_with_canvas() * Vector2(board.size.x * 0.5, 3))
	if not _open() or not _heard.is_empty():
		return _fail("a click on the edge of the menu should do nothing (open %s, heard %s)" % [str(_open()), str(_heard)])
	_click(Vector2(480, 400))
	if _open():
		return _fail("a click beside the menu should close it")
	var talk: Control = _hub.call("open_dialogue", ["One page.", "Another page."])
	_click(Vector2(480, 200))
	if not bool(talk.call("is_open")) or str(talk.call("current_text")) != "Another page.":
		return _fail("a click should turn the page of a message, shows '%s'" % str(talk.call("current_text")))
	_click(Vector2(480, 200))
	if bool(talk.call("is_open")) or _open():
		return _fail("a click on the last page should close the message, and nothing else")
	_cleanup()
	return true

## The same with the player's own letters: rom_gate_and_import_test asks it on a new test, in every run without a ROM and once more when it has read
## one (F238).
func real_letters_error(cache_dir: String, no_rom := false) -> String:
	_vp = SubViewport.new()
	_vp.size = Vector2i(960, 640)
	add_child(_vp)
	_hub = HomeHubScene.instantiate() as Control
	_vp.add_child(_hub)
	_hub.call("set_battle_ui_cache", cache_dir, no_rom)
	_hub.call("open_menu")
	var e := words_error(_hub, cache_dir, no_rom)
	remove_child(_vp)
	_vp.free()
	_vp = null
	return e

## Every window of the open menu against its own words, for the name of every place there is. Empty when nothing is cut.
## The letters here are the test's own; with the player's ROM, rom_gate_and_import_test asks the same of the real ones.
static func words_error(hub: Control, cache_dir: String, no_rom: bool) -> String:
	var board := hub.find_child("Board", true, false) as Control
	var signpost := hub.find_child("Sign", true, false) as NinePatchRect
	var help := hub.find_child("HelpBar", true, false) as NinePatchRect
	var was := Kit.window_words(signpost)
	var names: Array[String] = [""]
	for p in RevealEngine.load_places():
		names.append(str((p as Dictionary).get("name", "")))
	if names.size() < 80:
		return "only %d places to try the sign with" % names.size()
	for i in MENU_ROWS:
		Kit.set_window_words(help, str(hub.call("_help_words", i)))
		var e := _window_error(help, cache_dir, no_rom)
		if e.is_empty() and Rect2(help.position, help.size).intersects(Rect2(board.position, board.size)):
			e = "the help line runs into the menu with '%s'" % Kit.window_words(help)
		if not e.is_empty():
			return e
	for n in names:
		for day in ["Day 1  08:00", "Day 1000  23:59"]:
			Kit.set_window_words(signpost, "HOME%s\n%s" % ["" if n.is_empty() else ", near " + n, day])
			var e := _window_error(signpost, cache_dir, no_rom)
			if e.is_empty() and Rect2(signpost.position, signpost.size).intersects(Rect2(board.position, board.size)):
				e = "the sign runs into the menu with '%s'" % n
			if e.is_empty() and Rect2(signpost.position, signpost.size).intersects(Rect2(help.position, help.size)):
				e = "the sign runs into the help line with '%s'" % n
			if not e.is_empty():
				return e
	Kit.set_window_words(signpost, was)
	return _talk_error(hub, cache_dir, no_rom)

## Home talks in the very window the streets have, and asks in the streets' own question (Decision 182), with none of the words cut.
static func _talk_error(hub: Control, cache_dir: String, no_rom: bool) -> String:
	var street := (load("res://scenes/dialogue_box.tscn") as PackedScene).instantiate() as Control
	street.call("set_battle_ui_cache", cache_dir, no_rom)
	var want := _box_place(street)
	street.free()
	var night := "Something has wandered out of the fog and into your garden. It won't leave."
	var talk: Control = hub.call("open_dialogue", [night, "Morning."])
	var at := _box_place(talk)
	var pages: Array = talk.call("get_all_lines")
	talk.call("close")
	if at != want:
		return "Home's message window should stand where the streets' does, at %s, stands at %s" % [str(want), str(at)]
	if pages != [night, "Morning."]:
		return "the first night's words should fit on one page: %s" % str(pages)
	if EmeraldFontRef.wrap_lines(night, 324, "normal", cache_dir, no_rom).size() > 2:
		return "the first night's words need more than two lines"
	hub.call("ask_to_rest")
	var ask := hub.find_child("RestPrompt", true, false) as Control
	var parts: Dictionary = ask.call("get_layout_rects")
	var question := str(ask.call("get_prompt_text"))
	ask.visible = false
	hub.call("_sync_modal_input_lock")
	if parts["message_panel"] != YesNoPrompt.MSG_RECT or parts["choice_panel"] != YesNoPrompt.CHOICE_RECT:
		return "the question about resting should stand where the streets' do: %s and %s" % [str(parts["message_panel"]), str(parts["choice_panel"])]
	if EmeraldFontRef.wrap_lines(question, 328, "normal", cache_dir, no_rom).size() > 2:
		return "the question about resting is cut: '%s'" % question
	return ""

static func _box_place(box: Control) -> Rect2:
	var p := box.get_node("BoxPanel") as Control
	return Rect2(p.offset_left, p.offset_top, p.offset_right - p.offset_left, p.offset_bottom - p.offset_top)

## One window that is sized by its words: on the screen, its words inside its frame, and none of their lines cut.
static func _window_error(w: NinePatchRect, cache_dir: String, no_rom: bool) -> String:
	var words := w.get_node("Words") as TextureRect
	var text := Kit.window_words(w)
	var screen := Rect2(Vector2.ZERO, Kit.CANVAS)
	if not screen.encloses(Rect2(w.position, w.size)):
		return "%s leaves the screen: %s with '%s'" % [w.name, str(Rect2(w.position, w.size)), text]
	if words.position.x < 8 or words.position.y < 4 or words.position.x + words.size.x > w.size.x - 7 or words.position.y + words.size.y > w.size.y - 4:
		return "%s doesn't hold its words: %s in %s with '%s'" % [w.name, str(Rect2(words.position, words.size)), str(w.size), text]
	var lines := EmeraldFontRef.wrap_lines(text, int(words.size.x), "small", cache_dir, no_rom)
	var drawn := words.texture.get_size()
	if drawn.y > words.size.y + 1 or drawn.x > words.size.x or lines.size() * 12 > int(words.size.y):
		return "%s cuts its words: %s drawn in %s with '%s'" % [w.name, str(drawn), str(words.size), text]
	for l in lines:
		if EmeraldFontRef.measure_text(l, "small", cache_dir, no_rom) > int(words.size.x):
			return "%s cuts the line '%s'" % [w.name, l]
	return ""

func room_mats() -> Array:
	return (_hub.call("get_room").get("_mats") as Array)

## Every tile the walker can get to from there.
func _reachable(view: Node2D, from: Vector2i) -> Dictionary:
	var seen := {from: true}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		for d in DIRS.values():
			var q: Vector2i = p + (d as Vector2i)
			if not seen.has(q) and bool(view.call("is_tile_passable_for_walker", q.x, q.y)):
				seen[q] = true
				queue.append(q)
	return seen
