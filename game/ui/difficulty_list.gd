class_name DifficultyList
extends Control

## game/ui/difficulty_list.gd — how hard the journey is: three rows to choose from, and a window that says what the chosen one means.
## The opening asks it once, and the menu at home asks it again whenever the player likes (Decision 170). It saves nothing itself.

signal chosen(id: String)
signal left()

const Kit := preload("res://ui/screen_kit.gd")
const EDGE := 2.0
const ROW := 14
## id (what the save holds), the row, what it means
const CHOICES: Array = [
	["standard", "STANDARD", "Use as many items in a battle as you like."],
	["challenging", "CHALLENGING", "Three healing items a battle, and alphas fight as cleverly as trainers."],
	["hardcore", "HARDCORE", "No healing items in battle. Your team tires sooner, and wild Pokémon fight cleverly."],
]

var _rows: Array[Button] = []
var _index := 0
var _board: NinePatchRect
var _arrow: TextureRect
var _note: NinePatchRect
var _audio: Node = null

static func index_of(id: String) -> int:
	for i in CHOICES.size():
		if str(CHOICES[i][0]) == id.strip_edges().to_lower():
			return i
	return 0

static func title_of(id: String) -> String:
	return str(CHOICES[index_of(id)][1])

## The list hangs from the right edge; the note's bottom edge sits at `note_bottom`, so it can stand over a message box.
func open(id: String, note_bottom: float, cache_dir: String, no_rom: bool) -> void:
	name = "DifficultyList"
	size = Kit.CANVAS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var labels: Array = CHOICES.map(func(r: Array) -> String: return str(r[1]))
	var wide := Kit.list_width(labels, "", cache_dir, no_rom)
	_board = Kit.window(self, Rect2(Kit.CANVAS.x - EDGE - wide, EDGE, wide, 16 + CHOICES.size() * ROW), cache_dir, no_rom, "Choices")
	_board.mouse_filter = Control.MOUSE_FILTER_STOP
	for i in CHOICES.size():
		var b := Button.new()
		b.name = "Choice_" + str(CHOICES[i][0])
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(4, 8 + i * ROW)
		for k in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		Kit.words(b, labels[i], Rect2(Kit.ARROW_ROOM - 4.0, 0, wide - Kit.ARROW_ROOM, 16), cache_dir, no_rom)
		b.mouse_entered.connect(_select.bind(i))
		b.pressed.connect(_choose.bind(i))
		_board.add_child(b)
		b.size = Vector2(wide - 8.0, ROW)
		_rows.append(b)
	_arrow = Kit.arrow(_board, cache_dir, no_rom)
	var full := Kit.CANVAS.x - EDGE * 2.0
	_note = Kit.word_window(self, "", Vector2(EDGE, note_bottom), Kit.Grow.RIGHT_UP, full, cache_dir, no_rom, "Note", Vector2(full, 0))
	_note.mouse_filter = Control.MOUSE_FILTER_STOP
	_index = index_of(id)
	_show()

func set_battle_audio(audio_node: Node) -> void:
	_audio = audio_node

func selected_id() -> String:
	return str(CHOICES[_index][0])

func _select(i: int) -> void:
	if i != _index:
		_index = posmod(i, CHOICES.size())
		_show()
		_sfx("menu_move")

func _show() -> void:
	_arrow.position = _rows[_index].position + Vector2(4, -1)
	Kit.set_window_words(_note, str(CHOICES[_index][2]))

func _choose(i: int) -> void:
	_select(i)
	_sfx("menu_select")
	chosen.emit(selected_id())

func _sfx(cue: String) -> void:
	if _audio != null and is_instance_valid(_audio) and _audio.has_method("play_sfx"):
		_audio.call("play_sfx", "menu_select", cue, {})

## True when the key was the list's.
func take_key(ke: InputEventKey) -> bool:
	if ke.keycode in [KEY_DOWN, KEY_S]:
		_select(posmod(_index + 1, CHOICES.size()))
	elif ke.keycode in [KEY_UP, KEY_W]:
		_select(posmod(_index - 1, CHOICES.size()))
	elif Kit.is_yes(ke):
		_choose(_index)
	elif Kit.is_no(ke):
		_sfx("menu_cancel")
		left.emit()
	else:
		return false
	return true
