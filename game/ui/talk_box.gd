class_name TalkBox
extends Control

## game/ui/talk_box.gd — the box the games talk in, with its letters coming one by one and a small red arrow when it waits (Decision 170)
## say() takes pages; one that needs more than two lines goes on over the next page. Press once to finish the page, once more for the next;
## `done` comes after the last. page_shown counts the pages as they were given.

signal page_shown(index: int)
signal done()

const Kit := preload("res://ui/screen_kit.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const LETTERS_A_SECOND := 60.0
const ARROW := ["1111111", "0122210", "0012100", "0001000"]
const ARROW_INK := {"1": Color8(255, 115, 49), "2": Color8(255, 173, 115)}

var _cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR
var _no_rom := false
var _box: Control
var _arrow: TextureRect
var _pages: Array[String] = []
var _given: Array[int] = []        # which of the pages that were given each page comes from
var _page := -1
var _shown := 0.0
var _hold := false                 # the last page stays on the screen and waits for nothing (a question)
var _clock := 0.0

func _init() -> void:
	name = "TalkBox"
	size = Kit.CANVAS
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func open(cache_dir: String, no_rom: bool) -> void:
	_cache_dir = cache_dir
	_no_rom = no_rom
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_box = Kit.message_box(self, cache_dir, no_rom)
	var img := Image.create(7, 4, false, Image.FORMAT_RGBA8)
	for y in 4:
		for x in 7:
			var ch := str(ARROW[y])[x]
			if ch != "0":
				img.set_pixel(x, y, ARROW_INK[ch])
	_arrow = Kit.picture(self, ImageTexture.create_from_image(img), Vector2(222, 144), Vector2.ZERO, "More")
	_arrow.visible = false

func say(pages: Array, hold: bool = false) -> void:
	_pages.clear()
	_given.clear()
	for i in pages.size():
		for p in Kit.pages_of(str(pages[i]), 2, Kit.TALK_ROOM.size.x, "normal", _cache_dir, _no_rom):
			_pages.append(p)
			_given.append(i)
	_hold = hold
	_page = -1
	_turn()

func _turn() -> void:
	_page += 1
	_shown = 0.0
	_arrow.visible = false
	_draw_letters()
	page_shown.emit(_given[_page] if _page < _given.size() else _page)

## Which of the given pages is on the screen.
func get_page() -> int:
	return _given[_page] if _page >= 0 and _page < _given.size() else -1

func get_text() -> String:
	return _pages[_page] if _page >= 0 and _page < _pages.size() else ""

func is_typing() -> bool:
	return _page >= 0 and int(_shown) < get_text().length()

func finish_page() -> void:
	_shown = float(get_text().length())
	_draw_letters()

## True when the press was used here.
func press() -> bool:
	if _page < 0 or _pages.is_empty():
		return false
	if is_typing():
		finish_page()
		return true
	if _page + 1 < _pages.size():
		_turn()
		return true
	if _hold:
		return false
	_page = -1
	done.emit()
	return true

func _draw_letters() -> void:
	Kit.say(_box, get_text().substr(0, int(_shown)), _cache_dir, _no_rom)

func _process(delta: float) -> void:
	_clock += delta
	if is_typing():
		var before := int(_shown)
		_shown = minf(_shown + LETTERS_A_SECOND * delta, float(get_text().length()))
		if int(_shown) != before:
			_draw_letters()
	_arrow.visible = _page >= 0 and not is_typing() and not (_hold and _page + 1 >= _pages.size())
	_arrow.position.y = 144.0 + roundf(sin(_clock * 6.0))
