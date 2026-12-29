extends Node

# first_screens_test.gd — the title, the opening talk and "Which of these is you?" (Decision 170)
# Contract: docs/design_famous_places.md §3.1
#  1. A new save: PRESS ENTER, then NEW JOURNEY and QUIT, no CONTINUE; X goes back; a click on the middle of a box chooses that box.
#  2. The opening: every page fits the message box, the pictures change with the talk, Esc skips to the two walkers, the picked one is saved,
#     and the city pick follows. Nothing is saved before a walker is picked.
#  3. A save with a journey: CONTINUE and QUIT, never NEW JOURNEY, and CONTINUE enters the game.
#  4. The files screen, the title and the city pick all show 960 x 640 pictures the repository holds, at whole-number size.
#  5. Every window holds its words (Item 253): CONTINUE with the name of every place, the list with every city that is planned, the yes and no,
#     each city's question, and the opening's pages. No line is cut.
#  6. The mouse alone brings a new save from the title to the city pick, and a chosen city to the first night at home.
#  7. The title's tune belongs to the home city, or, before there is one, to a built city that changes from day to day.

const MainScript := preload("res://scenes/main.gd")
const Kit := preload("res://ui/screen_kit.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")
const HomePickRef := preload("res://ui/home_pick_screen.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")
const OpeningScreenRef := preload("res://ui/opening_screen.gd")
const JourneyService := preload("res://home/journey_service.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const TEST_DB_PATH := "user://test/first_screens_test.db"
const TEST_TMP_PATH := "user://test/first_screens_test.db.tmp"

var _vp: SubViewport = null
var _main: Node2D = null

func _fail(msg: String) -> bool:
	push_error("FAIL [first_screens_test]: " + msg)
	_cleanup()
	return false

func _cleanup() -> void:
	if _vp != null and is_instance_valid(_vp):
		remove_child(_vp)
		_vp.free()
	_vp = null
	_main = null
	MapMusic.stop_all()
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp"]:
		if FileAccess.file_exists(TEST_DB_PATH + suf):
			DirAccess.remove_absolute(TEST_DB_PATH + suf)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _fresh(home: String = "") -> void:
	_cleanup()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	if not home.is_empty():
		JourneyService.choose_home(DB, home)
	_vp = SubViewport.new()
	_vp.size = Vector2i(960, 640)
	add_child(_vp)
	_main = MainScript.new()
	_main.set_meta("skip_ready_boot", true)
	_vp.add_child(_main)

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

func _middle(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * 0.5)

## The live screen of that name (one that is on its way out doesn't count).
func _live(prefix: String) -> Node:
	for ch in _main.get_children():
		if str(ch.name).begins_with(prefix) and not ch.is_queued_for_deletion():
			return ch
	return null

## What the game does at the end of a frame: the screens that are on their way out go, and take no more clicks.
func _let_go() -> void:
	for ch in _main.get_children():
		if ch.is_queued_for_deletion():
			ch.free()

## Presses until the opening shows another of its pages (one page can need two presses, or more where a line is long).
func _turn_page(o: Node, page: int, press: Callable) -> void:
	var talk := o.find_child("TalkBox", true, false)
	for i in 8:
		if str(o.call("get_stage")) == "talk" and int(talk.call("get_page")) == page:
			press.call()

## Every window of these screens against its own words; empty when no line is cut. rom_gate_and_import_test asks it again with the player's letters.
func words_error(cache_dir: String, no_rom: bool) -> String:
	for p in OpeningScreenRef.PAGES:
		if not no_rom and Kit.pages_of(str(p["text"]), 2, Kit.TALK_ROOM.size.x, "normal", cache_dir, no_rom).size() != 1:
			return "a page of the opening needs more than the message box: '%s'" % str(p["text"])
	var hard := OpeningScreenRef.new()
	_vp.add_child(hard)
	hard.open(cache_dir, no_rom)
	hard.call("open_look")
	hard.call("open_hard")
	var e0 := difficulty_error(hard.find_child("DifficultyList", true, false) as Control, 112.0, cache_dir, no_rom)
	hard.free()
	if not e0.is_empty():
		return e0
	var places := RevealEngine.load_places()
	if places.size() < 80:
		return "only %d places to try the windows with" % places.size()
	_fresh(str(JourneyService.ready_cities()[0]["id"]))
	var t := _main.call("open_title_screen", cache_dir, no_rom) as Control
	for p in places:
		DB.set_db_meta("last_place", str((p as Dictionary)["id"]))
		t.call("_set_stage", "menu")
		var w := t.find_child("Entry_continue", true, false) as Control
		var where := w.get_node("Where") as TextureRect
		var e := _cut(where, w, cache_dir, no_rom)
		if e.is_empty() and Rect2(where.position, where.size - Vector2(0, 3)).intersects(Rect2((w.get_node("Tally") as Control).position, Vector2(10, 12))):
			e = "'%s' runs into the line under it" % str(where.get_meta("text"))
		if e.is_empty() and (w.position.y < 0.0 or w.position.y + w.size.y > (t.find_child("Entry_quit", true, false) as Control).position.y):
			e = "CONTINUE doesn't fit the screen with '%s'" % str(where.get_meta("text"))
		for n in ["When", "Tally"]:
			if e.is_empty():
				e = _cut(w.get_node(n) as TextureRect, w, cache_dir, no_rom)
		if not e.is_empty():
			return e
	var cities: Array = places.filter(func(p: Dictionary) -> bool: return str(p.get("kind", "")) == "city")
	if cities.size() < 20:
		return "only %d planned cities to try the list with" % cities.size()
	_fresh()
	var pick := HomePickRef.new()
	_vp.add_child(pick)
	pick.open(cache_dir, no_rom, cities)
	pick.call("_start_picking")
	var list := pick.find_child("List", true, false) as Control
	if list.position.x + list.size.x > HomePickRef.CARD_AT.x:
		return "the list of cities runs into the picture of the city (%s wide)" % str(list.size.x)
	for i in cities.size():
		pick.call("_select", i, false)
		for row in pick.get("_rows"):
			var e2 := _cut((row as Control).get_node("Name") as TextureRect, row as Control, cache_dir, no_rom)
			if not e2.is_empty():
				return e2
		if not no_rom and Kit.pages_of(HomePickRef.CONFIRM % str((cities[i] as Dictionary)["name"]), 2, Kit.TALK_ROOM.size.x, "normal", cache_dir, no_rom).size() != 1:
			return "the question about %s needs more than the message box" % str((cities[i] as Dictionary)["name"])
	return ""

## The list of difficulties with each of its rows chosen: no line cut, and its two windows clear of each other and of what is under them.
static func difficulty_error(list: Control, bottom: float, cache_dir: String, no_rom: bool) -> String:
	var board := list.get_node("Choices") as Control
	var note := list.get_node("Note") as Control
	for i in (list.get("CHOICES") as Array).size():
		list.call("_select", i)
		var e := _cut(note.get_node("Words") as TextureRect, note, cache_dir, no_rom)
		var row := (list.get("_rows") as Array)[i] as Control
		if e.is_empty():
			e = _cut(row.get_child(0) as TextureRect, row, cache_dir, no_rom)
		if e.is_empty() and Rect2(note.position, note.size).intersects(Rect2(board.position, board.size)):
			e = "the note runs into the list of difficulties with '%s'" % Kit.window_words(note)
		if e.is_empty() and (note.position.y + note.size.y > bottom or not Rect2(Vector2.ZERO, Kit.CANVAS).encloses(Rect2(board.position, board.size))):
			e = "the list of difficulties leaves its place: %s, %s" % [str(Rect2(note.position, note.size)), str(Rect2(board.position, board.size))]
		if not e.is_empty():
			return e
	return ""

## The same with the player's own letters: rom_gate_and_import_test asks it on a new test, in every run without a ROM and once more when it has read
## one. It stands alone: words_error draws in the test's own viewport, which only _fresh() makes (F238).
func real_letters_error(cache_dir: String, no_rom := false) -> String:
	_fresh()
	var e := words_error(cache_dir, no_rom)
	_cleanup()
	return e

## Words in a window: whole lines only, and all of them inside it.
static func _cut(words: TextureRect, inside: Control, cache_dir: String, no_rom: bool) -> String:
	var text := str(words.get_meta("text", ""))
	var need := Kit.words_size(text, str(words.get_meta("style", "normal")), words.size.x, cache_dir, no_rom)
	if need.x > words.size.x + 1.0 or need.y > words.size.y:
		return "'%s' is cut: needs %s, has %s" % [text, str(need), str(words.size)]
	if words.position.x < 0.0 or words.position.x + words.size.x > inside.size.x + 4.0 or words.position.y + need.y > inside.size.y + 4.0:
		return "'%s' leaves its window: %s in %s" % [text, str(Rect2(words.position, words.size)), str(inside.size)]
	return ""

func _title() -> Control:
	return _main.call("open_title_screen", AssetDBRef.DEFAULT_CACHE_DIR, true) as Control

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return _fail("the test database isn't the test's own")

	# 1. a new save
	_fresh()
	var t := _title()
	if t == null or str(t.call("get_stage")) != "title":
		return _fail("the title didn't open")
	_key(KEY_ENTER)
	if str(t.call("get_stage")) != "menu" or (t.call("get_entry_ids") as Array) != ["new", "quit"]:
		return _fail("a new save should offer NEW JOURNEY and QUIT, offers %s (%s)" % [str(t.call("get_entry_ids")), str(t.call("get_stage"))])
	if _live("OpeningScreen") != null:
		return _fail("the press that opened the menu also chose from it")
	_key(KEY_X)
	if str(t.call("get_stage")) != "title":
		return _fail("X should go back to the title")
	_click(Vector2(480, 600))
	if str(t.call("get_stage")) != "menu":
		return _fail("a click should open the menu as Enter does")
	var quits := [0]
	t.connect("quit_chosen", func(): quits[0] += 1)
	for c in t.get_signal_connection_list("quit_chosen"):      # the test must not end with the game
		if (c["callable"] as Callable).get_object() == _main:
			t.disconnect("quit_chosen", c["callable"])
	_click(_middle(t.find_child("Entry_quit", true, false).get_node("Button")))
	if int(quits[0]) != 1 or _live("OpeningScreen") != null:
		return _fail("a click on the middle of QUIT should quit, and nothing else")
	_click(_middle(t.find_child("Entry_new", true, false).get_node("Button")))

	# 2. the opening
	var o := _live("OpeningScreen")
	if o == null:
		return _fail("NEW JOURNEY didn't start the opening")
	var scenes: Array[String] = []
	for i in OpeningScreenRef.PAGES.size():
		if str(o.call("get_stage")) != "talk":
			return _fail("the talk ended early")
		scenes.append(str(o.call("get_scene_name")))
		_turn_page(o, i, func(): _key(KEY_ENTER))
	if scenes != ["fog", "dark", "home", "home", "dawn", "dawn"]:
		return _fail("the pictures should go with the talk, went %s" % str(scenes))
	if str(o.call("get_stage")) != "look" or _live("HomePickScreen") != null:
		return _fail("the two walkers should follow the talk (%s)" % str(o.call("get_stage")))
	if DB.get_player_sprite_index() != 0 or not JourneyService.home_of(DB).is_empty():
		return _fail("something was saved before a walker was picked")
	_click(_middle(o.find_child("Card_1", true, false).get_node("Button")))
	if str(o.call("get_stage")) != "hard" or DB.get_player_sprite_index() != 0 or _live("HomePickScreen") != null:
		return _fail("how hard the journey is should be asked after the walker, with nothing saved yet (%s)" % str(o.call("get_stage")))
	_key(KEY_ESCAPE)
	if str(o.call("get_stage")) != "look":
		return _fail("Esc should go back to the two walkers")
	_click(_middle(o.find_child("Card_1", true, false).get_node("Button")))
	_click(_middle(o.find_child("Choice_hardcore", true, false)))
	if str(DB.get_battle_settings().get("difficulty", "")) != "hardcore":
		return _fail("a click on HARDCORE should be saved, is '%s'" % str(DB.get_battle_settings().get("difficulty", "")))
	if DB.get_player_sprite_index() != 1 or _live("HomePickScreen") == null:
		return _fail("the second walker should be saved and the city pick should follow (saved %d)" % DB.get_player_sprite_index())
	_fresh()
	var o2 := _main.call("begin_journey", AssetDBRef.DEFAULT_CACHE_DIR, true) as Node
	_key(KEY_ESCAPE)
	if str(o2.call("get_stage")) != "look":
		return _fail("Esc should skip the talk")
	_key(KEY_RIGHT)
	_key(KEY_LEFT)
	_key(KEY_ENTER)
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	if str(DB.get_battle_settings().get("difficulty", "")) != "challenging":
		return _fail("the second difficulty, picked with keys, wasn't taken")
	if DB.get_player_sprite_index() != 0 or _live("HomePickScreen") == null:
		return _fail("the first walker, picked with keys, wasn't taken")

	# 3. a save with a journey
	var ready := JourneyService.ready_cities()
	_fresh(str(ready[0]["id"]))
	t = _title()
	_key(KEY_ENTER)
	if (t.call("get_entry_ids") as Array) != ["continue", "quit"]:
		return _fail("a journey under way should offer CONTINUE and QUIT only, offers %s" % str(t.call("get_entry_ids")))
	for want in ["Where", "When", "Tally"]:
		if str((t.find_child(want, true, false) as Control).get_meta("text", "")).is_empty():
			return _fail("CONTINUE says nothing under '%s'" % want)
	_click(_middle(t.find_child("Entry_continue", true, false).get_node("Button")))
	if _live("HomeHub") == null or _live("OpeningScreen") != null or _live("HomePickScreen") != null:
		return _fail("CONTINUE should go home")

	# 4. the pictures, at whole-number size
	for f in ["title_sky", "title_far", "title_near", "title_hill"]:
		var tex := Kit.own_picture(f + ".png")
		if tex == null or Vector2i(tex.get_size()) != Vector2i(Kit.CANVAS):
			return _fail("%s.png should be 240 x 160" % f)
	for f in ["title_logo", "title_tree", "title_fog_1", "title_fog_2"]:
		if Kit.own_picture(f + ".png") == null:
			return _fail("%s.png is missing" % f)
	_fresh()
	var canvas := (_title().get_node("Canvas") as Control)
	if canvas.scale != Vector2(4, 4) or canvas.size * canvas.scale != Vector2(960, 640):
		return _fail("the title should be drawn on 240 x 160 and shown four times as large")

	# 5. the words in their windows
	var cut := words_error(AssetDBRef.DEFAULT_CACHE_DIR, true)
	if not cut.is_empty():
		return _fail(cut)

	# 6. the mouse alone: the picture of the player's own room is in the opening too, and must not take the clicks
	_fresh()
	t = _title()
	_click(Vector2(480, 300))
	_click(_middle(t.find_child("Entry_new", true, false).get_node("Button")))
	_let_go()
	o = _live("OpeningScreen")
	for i in OpeningScreenRef.PAGES.size():
		if str(o.call("get_stage")) != "talk" or int(o.find_child("TalkBox", true, false).call("get_page")) != i:
			return _fail("a click didn't turn page %d of the opening" % i)
		if str(OpeningScreenRef.PAGES[i]["scene"]) == "home":
			o.call("_set_scene", "home")       # at once: the fade needs time to pass
		_turn_page(o, i, func(): _click(Vector2(480, 300)))
	if str(o.call("get_stage")) != "look":
		return _fail("clicks alone should lead through the opening (stage %s)" % str(o.call("get_stage")))
	_click(_middle(o.find_child("Card_0", true, false).get_node("Button")))
	_click(_middle(o.find_child("Choice_standard", true, false)))
	_let_go()
	var pick := _live("HomePickScreen")
	if pick == null:
		return _fail("a click on a walker should lead to the city pick")
	for i in 12:
		if str(pick.call("get_stage")) == "ask":
			_click(Vector2(480, 300))
	_click(_middle(pick.call("get_row_button", pick.call("get_selected_id")) as Control))
	if str(pick.call("get_stage")) != "confirm":
		return _fail("a click on a city should ask about it (stage %s)" % str(pick.call("get_stage")))
	_click(_middle(pick.find_child("YesButton", true, false) as Control))
	for i in 40:
		if _live("HomeHub") == null:
			pick.call("_process", 0.1)
	_let_go()
	var hub := _live("HomeHub")
	if hub == null:
		return _fail("the journey should be at home once the fog has lifted")
	var night: Control = hub.call("get_dialogue_box")
	if not bool(night.call("is_open")):
		return _fail("the first night should begin with its message")
	_click(Vector2(480, 300))
	if bool(night.call("is_open")):
		return _fail("a click should close the first night's message")
	_fresh()
	o2 = _main.call("begin_journey", AssetDBRef.DEFAULT_CACHE_DIR, true) as Node
	_click(_middle(o2.find_child("Chip", true, false) as Control))
	if str(o2.call("get_stage")) != "look":
		return _fail("a click on ESC  SKIP should skip the talk")

	# 7. the tune
	var tunes := {}
	for d in ready.size():
		tunes[JourneyService.tune_city(DB, d)] = true
	if tunes.size() != ready.size():
		return _fail("before there is a home the title's tune should go round all %d built cities, went round %d" % [ready.size(), tunes.size()])
	JourneyService.choose_home(DB, str(ready[1]["id"]))
	if JourneyService.tune_city(DB, 0) != str(ready[1]["id"]):
		return _fail("with a home, the tune is the home city's")
	_cleanup()
	return true
