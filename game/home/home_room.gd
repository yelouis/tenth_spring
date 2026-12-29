class_name HomeRoom
extends Node2D

## game/home/home_room.gd — the player's own room (Decision 170): the games' furniture from the player's ROM, the ring of fog, and the walker in it
## InteriorView draws it like any other room (data/home/room.json); the walking is this script's own, so nothing here
## touches the journey: no clock, no wild Pokémon, no "last place", no saved tile.
## A "signs" row with "home" names what the thing does: journal, pc_box, look, travel, rest. The door mat leads to the garden.

signal spot_used(action: String)
signal menu_asked()

const InteriorViewRef := preload("res://world/interior/interior_view.gd")
const InteriorMapRef := preload("res://world/interior/interior_map.gd")
const PlayerWalkerRef := preload("res://world/player_walker.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const ROOM_PATH := "res://data/home/room.json"
const START := Vector2i(2, 5)      # beside the bed: a talk window never covers it
const RING_FRAMES: Array[String] = ["int_home_ring.png", "int_home_ring_1.png", "int_home_ring_2.png", "int_home_ring_3.png"]
const RING_SECONDS := 0.18

var _view: Node2D = null
var _walker: Node2D = null
var _spots: Dictionary = {}        # tile -> action
var _mats: Array[Vector2i] = []
var _ring: Sprite2D = null
var _ring_tex: Array[Texture2D] = []
var _clock := 0.0

func open(cache_dir: String = AssetDBRef.DEFAULT_CACHE_DIR, no_rom: bool = false, sprite_index: int = 0) -> bool:
	name = "Room"
	_view = InteriorViewRef.new()
	add_child(_view)
	if not bool(_view.call("load_from_dict", InteriorMapRef.load_json(ROOM_PATH), 0, cache_dir, no_rom)):
		return false
	_view.call("set_overlays_visible", false)
	_view.set_process(false)
	_view.set_process_unhandled_input(false)
	var fd: Dictionary = _view.call("get_current_floor")
	for s in (fd.get("signs", []) as Array):
		var sd: Dictionary = s
		if sd.has("home"):
			_spots[Vector2i(int(sd["at"][0]), int(sd["at"][1]))] = str(sd["home"])
	for m in (fd.get("door_mats", []) as Array):
		_mats.append(m as Vector2i)
	for st in (_view.call("get_stamp_sprites", "int_home_ring") as Array):
		_ring = (st as Dictionary)["sprite"] as Sprite2D
	for f in RING_FRAMES:
		_ring_tex.append(_view.call("load_stamp_texture", "interiors/" + f) as Texture2D)
	_walker = PlayerWalkerRef.new()
	_walker.name = "PlayerWalker"
	_walker.call("set_force_no_rom", no_rom)
	_walker.call("set_rom_cache_dir", cache_dir)
	_walker.call("set_step_evaluator", Callable(self, "_evaluate_step"))
	_walker.connect("interact_pressed", _on_interact)
	_walker.connect("cancel_pressed", _on_cancel)
	_walker.connect("door_stepped", func(_info: Dictionary): spot_used.emit("garden"))
	_view.call("host_walker", _walker)
	_walker.call("set_sprite_index", sprite_index)
	_walker.call("place_at", START, "S")
	_view.call("set_walk_zoom", 2.0)
	return true

func get_walker() -> Node2D:
	return _walker

func get_view() -> Node2D:
	return _view

func get_spots() -> Dictionary:
	return _spots.duplicate()

func set_walking(on: bool) -> void:
	if _walker == null:
		return
	_walker.set("input_enabled", on)
	if not on:
		_walker.call("clear_movement_input_state")

func set_sprite_index(idx: int) -> void:
	if _walker != null:
		_walker.call("set_sprite_index", idx)

func _evaluate_step(from_tile: Vector2i, dir: Vector2i) -> Dictionary:
	if dir == Vector2i(0, 1) and _mats.has(from_tile):
		return {"action": "door", "home": "garden"}
	var to := from_tile + dir
	if bool(_view.call("is_tile_passable_for_walker", to.x, to.y)):
		return {"action": "step", "to": to}
	return {"action": "blocked", "reason": "wall", "tile": to}

func _on_interact(facing_tile: Vector2i, _standing: Vector2i, _facing: String) -> void:
	if _spots.has(facing_tile):
		spot_used.emit(str(_spots[facing_tile]))

## The same key closes the menu, so it must not reach the hub as well.
func _on_cancel() -> void:
	get_viewport().set_input_as_handled()
	menu_asked.emit()

func _process(delta: float) -> void:
	if _ring == null or _ring_tex.is_empty():
		return
	_clock += delta
	var tex := _ring_tex[int(_clock / RING_SECONDS) % _ring_tex.size()]
	if tex != null and _ring.texture != tex:
		_ring.texture = tex
