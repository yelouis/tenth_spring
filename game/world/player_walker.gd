class_name PlayerWalker
extends Node2D

## game/world/player_walker.gd — Emerald-Accurate 1-Tile Discrete Walking Character (Item 69 / Decisions 79–80)
## Contract: Decisions 79–80 (F77, F78, F81, F86); docs/implementation_plan_travel_and_time.md §(c)

const PlayerSprites := preload("res://world/player_sprites.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const AssetDB := preload("res://rom/asset_db.gd")

const TILE_PX: float = 32.0
const RAFT_TEX_PATH := "res://assets/original/tools/raft.png"
const RAFT_RIDE_FRAMES: int = 8
const RAFT_BOB_HALF_FRAMES: int = 16
const RAFT_OFFSET := Vector2(-8.0, -25.0)
const BUMP_DURATION_FRAMES: int = 32 # Emerald WALK_IN_PLACE_SLOW: 32 frames (16 foot + 16 stand)
const DUST_FRAME_COUNT: int = 3
const DUST_FRAME_DURATION_FRAMES: int = 8 # Emerald sAnim_GroundImpactDust: 3 * 8 = 24 frames
# Emerald sAnim_TallGrass (pret/pokeemerald src/data/field_effects/field_effect_objects.h:79-87):
# [1, 2, 3, 4, 0] at 10 frames/step = 50 frames at 60 fps, holding resting upright frame 0 while standing in grass.
const TALL_GRASS_FRAME_SEQUENCE: Array[int] = [1, 2, 3, 4, 0]
const TALL_GRASS_FRAME_DURATION_FRAMES: int = 10
const TALL_GRASS_TOTAL_FRAMES: int = 50

# Emerald sJumpY_High (src/event_object_movement.c:8393-8396) doubled for 32px tiles (1 entry per 2 frames of 32)
const LEDGE_HOP_Y_PX: Array[float] = [
	-8.0, -12.0, -16.0, -20.0, -22.0, -24.0, -24.0, -24.0,
	-22.0, -20.0, -18.0, -16.0, -12.0, -8.0, 0.0, 0.0
]

signal step_started(from_tile: Vector2i, to_tile: Vector2i, info: Dictionary)
signal step_completed(tile: Vector2i, info: Dictionary)
signal step_blocked(tile: Vector2i, info: Dictionary)
signal door_stepped(door_info: Dictionary)
signal turned(new_facing: String)
signal interact_pressed(facing_tile: Vector2i, standing_tile: Vector2i, facing_dir: String)
signal cancel_pressed()
signal visual_position_updated()
signal auto_run_toggled(enabled: bool)

enum State { IDLE, TURNING, MOVING, BUMPING }

var grid_pos: Vector2i = Vector2i.ZERO
var render_origin_tile: Vector2i = Vector2i.ZERO
var facing: String = "S"
var sprite_index: int = 0
var input_enabled: bool = true
var live_input_enabled: bool = true
var auto_run: bool = false

var _state: int = State.IDLE
var _move_kind: String = "walk" # "walk" | "run" | "ledge" | "slide" | "ride"
var _move_from: Vector2i = Vector2i.ZERO
var _move_to: Vector2i = Vector2i.ZERO
var _move_info: Dictionary = {}
var _move_elapsed: float = 0.0
var _move_duration: float = 16.0 / 60.0
var _turn_elapsed: float = 0.0
var _turn_held_released: bool = false
var _bump_elapsed: float = 0.0
var _foot_parity: int = 0 # 0 = step_l, 1 = step_r
var _hop_offset_px: float = 0.0
var _cur_mode: String = "walk"
var _cur_pose: String = "stand"
var _force_no_rom: bool = false
var _rom_cache_dir: String = AssetDB.DEFAULT_CACHE_DIR
var _step_evaluator: Callable = Callable()
var _tile_class_provider: Callable = Callable()
var _visual_world_pos: Vector2 = Vector2.ZERO

var _shadow_sprite: Sprite2D = null
var _raft_sprite: Sprite2D = null
var _oar_sprite: Sprite2D = null
var _dust_sprite: Sprite2D = null
var _sprite: Sprite2D = null
var _grass_overlay: Sprite2D = null
var _on_raft: bool = false
var _raft_step: String = "" # "" | "on" | "ride" | "off"
var _raft_anchor_tile: Vector2i = Vector2i.ZERO
var _raft_bob_elapsed: float = 0.0
var _raft_bob_px: float = 0.0
var _raft_bob_spawn_rem: float = -1.0
var _raft_cell_textures: Array[Texture2D] = []
var _dust_active: bool = false
var _dust_elapsed: float = 0.0
var _dust_frame: int = 0
var _dust_world_pos: Vector2 = Vector2.ZERO
var _grass_active: bool = false
var _grass_animating: bool = false
var _grass_elapsed: float = 0.0
var _grass_frame: int = -1
var _grass_tile: Vector2i = Vector2i.ZERO
var _grass_spawn_rem: float = -1.0
var _step_dt_total: float = 0.0
var _trailing_rustles: Array[Dictionary] = []
var _require_dir_release: bool = false

func _init() -> void:
	# Run PlayerWalker._process before MapViewer._process so camera and sprite always lock to the same frame (F89)
	process_priority = -10
	# Shadow sits on ground under the player (Emerald FLDEFF_SHADOW: gFieldEffectObjectTemplate_ShadowMedium)
	_shadow_sprite = Sprite2D.new()
	_shadow_sprite.name = "JumpShadow"
	_shadow_sprite.centered = false
	_shadow_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shadow_sprite.offset = Vector2(0.0, -16.0)
	_shadow_sprite.visible = false
	add_child(_shadow_sprite)

	# Player sprite drawn above shadow
	_sprite = Sprite2D.new()
	_sprite.name = "PlayerSprite"
	_sprite.centered = false
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0.0, -64.0)
	add_child(_sprite)

	# Ground impact dust drawn in front of player feet on landing tile (Emerald FLDEFF_DUST: 16x8 -> 32x16)
	_dust_sprite = Sprite2D.new()
	_dust_sprite.name = "LandingDust"
	_dust_sprite.centered = false
	_dust_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_dust_sprite.offset = Vector2(0.0, -12.0)
	_dust_sprite.visible = false
	add_child(_dust_sprite)

	# Tall-grass rustle & leg-hiding overlay (Emerald FLDEFF_TALL_GRASS: 16x16 -> 32x32, F87)
	_grass_overlay = Sprite2D.new()
	_grass_overlay.name = "TallGrassOverlay"
	_grass_overlay.centered = false
	_grass_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_grass_overlay.offset = Vector2(0.0, -TILE_PX)
	_grass_overlay.z_index = 1
	_grass_overlay.visible = false
	add_child(_grass_overlay)
	_refresh_sprite_texture()
	_refresh_effect_textures()

func set_force_no_rom(enabled: bool) -> void:
	_force_no_rom = enabled
	_refresh_sprite_texture()
	_refresh_effect_textures()

func set_rom_cache_dir(dir_path: String) -> void:
	var s := dir_path.strip_edges()
	_rom_cache_dir = AssetDB.DEFAULT_CACHE_DIR if s.is_empty() else s
	_refresh_sprite_texture()
	_refresh_effect_textures()

func set_sprite_index(idx: int) -> void:
	sprite_index = clampi(idx, 0, 1)
	_refresh_sprite_texture()

func set_step_evaluator(fn: Callable) -> void:
	_step_evaluator = fn

func set_tile_class_provider(fn: Callable) -> void:
	_tile_class_provider = fn

static func _get_config() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		return (ml as SceneTree).root.get_node_or_null("/root/Config")
	return null

static func walk_step_duration() -> float:
	var cfg := _get_config()
	var frames := int(cfg.get("player_walk_frames_per_tile")) if (cfg != null and "player_walk_frames_per_tile" in cfg) else 16
	return float(maxi(1, frames)) / 60.0

static func run_step_duration() -> float:
	var cfg := _get_config()
	var frames := int(cfg.get("player_run_frames_per_tile")) if (cfg != null and "player_run_frames_per_tile" in cfg) else 8
	return float(maxi(1, frames)) / 60.0

static func ledge_hop_duration() -> float:
	var cfg := _get_config()
	var frames := int(cfg.get("player_ledge_hop_frames")) if (cfg != null and "player_ledge_hop_frames" in cfg) else 32
	return float(maxi(1, frames)) / 60.0

static func turn_delay_duration() -> float:
	var cfg := _get_config()
	var frames := int(cfg.get("player_turn_frames")) if (cfg != null and "player_turn_frames" in cfg) else 8
	return float(maxi(1, frames)) / 60.0

static func bump_duration() -> float:
	return float(BUMP_DURATION_FRAMES) / 60.0

static func dust_total_duration() -> float:
	return float(DUST_FRAME_COUNT * DUST_FRAME_DURATION_FRAMES) / 60.0

static func tall_grass_rustle_duration() -> float:
	return float(TALL_GRASS_TOTAL_FRAMES) / 60.0

static func dir_vec_to_facing(dir: Vector2i) -> String:
	if dir.y < 0:
		return "N"
	if dir.y > 0:
		return "S"
	if dir.x < 0:
		return "W"
	if dir.x > 0:
		return "E"
	return ""

static func facing_to_dir_vec(dir_str: String) -> Vector2i:
	match dir_str.strip_edges().to_upper():
		"N":
			return Vector2i(0, -1)
		"S":
			return Vector2i(0, 1)
		"W":
			return Vector2i(-1, 0)
		"E":
			return Vector2i(1, 0)
		_:
			return Vector2i(0, 1)

func tile_to_foot_render_pos(tile: Vector2i) -> Vector2:
	return Vector2(float(tile.x - render_origin_tile.x) * TILE_PX, float(tile.y - render_origin_tile.y + 1) * TILE_PX)

func set_render_origin_tile(origin_tile: Vector2i) -> void:
	render_origin_tile = origin_tile
	if _state == State.MOVING:
		_update_moving_visual()
	else:
		_visual_world_pos = tile_to_foot_render_pos(grid_pos)
		position = Vector2(round(_visual_world_pos.x), round(_visual_world_pos.y))
		_reposition_all_grass_sprites()
		visual_position_updated.emit()

func place_at(tile: Vector2i, dir_str: String = "S", reset_parity: bool = true) -> void:
	grid_pos = tile
	facing = PlayerSprites.normalize_facing(dir_str)
	_state = State.IDLE
	_move_kind = "walk"
	_move_from = tile
	_move_to = tile
	_move_info = {}
	_move_elapsed = 0.0
	_turn_elapsed = 0.0
	_turn_held_released = false
	_bump_elapsed = 0.0
	_hop_offset_px = 0.0
	_on_raft = false
	_raft_step = ""
	_raft_anchor_tile = tile
	_raft_bob_elapsed = 0.0
	_raft_bob_px = 0.0
	_raft_bob_spawn_rem = -1.0
	if reset_parity:
		_foot_parity = 0
	_dust_active = false
	_dust_elapsed = 0.0
	_dust_frame = 0
	_visual_world_pos = tile_to_foot_render_pos(tile)
	position = Vector2(round(_visual_world_pos.x), round(_visual_world_pos.y))
	_cur_mode = "walk"
	_cur_pose = "stand"
	if _shadow_sprite != null:
		_shadow_sprite.visible = false
	if _dust_sprite != null:
		_dust_sprite.visible = false
	_clear_trailing_rustles()
	_sync_tall_grass_resting_at(tile)
	_apply_sprite_visual()
	visual_position_updated.emit()

func is_moving() -> bool:
	return _state == State.MOVING

func is_turning() -> bool:
	return _state == State.TURNING

func is_bumping() -> bool:
	return _state == State.BUMPING

func cancel_bump() -> void:
	if _state == State.BUMPING:
		_state = State.IDLE
		_bump_elapsed = 0.0
		_cur_mode = "walk"
		_cur_pose = "stand"
		_apply_sprite_visual()

func is_shadow_visible() -> bool:
	return _shadow_sprite != null and _shadow_sprite.visible

func is_dust_visible() -> bool:
	return _dust_active and _dust_sprite != null and _dust_sprite.visible

func is_tall_grass_overlay_visible() -> bool:
	return _grass_active and _grass_overlay != null and _grass_overlay.visible

func is_tall_grass_rustling() -> bool:
	return _grass_active and _grass_animating

func current_tall_grass_frame() -> int:
	return _grass_frame if _grass_active else -1

func get_tall_grass_overlay() -> Sprite2D:
	return _grass_overlay

func get_player_sprite() -> Sprite2D:
	return _sprite

func get_trailing_rustle_count() -> int:
	return _trailing_rustles.size()

func get_trailing_rustle_sprites() -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for e in _trailing_rustles:
		var sp: Sprite2D = e.get("sprite", null) as Sprite2D
		if sp != null and is_instance_valid(sp):
			out.append(sp)
	return out

func get_tall_grass_overlay_render_rect() -> Rect2:
	if _grass_overlay == null:
		return Rect2()
	return Rect2(position + _grass_overlay.position + _grass_overlay.offset, Vector2(TILE_PX, TILE_PX))

func clear_tall_grass_effects() -> void:
	_clear_trailing_rustles()
	_grass_active = false
	_grass_animating = false
	_grass_elapsed = 0.0
	_grass_frame = -1
	_grass_spawn_rem = -1.0
	if _grass_overlay != null:
		_grass_overlay.visible = false
		_grass_overlay.texture = null

func current_anim_mode() -> String:
	return _cur_mode

func current_anim_pose() -> String:
	return _cur_pose

func current_hop_offset_px() -> float:
	return _hop_offset_px

func set_on_raft(enabled: bool) -> void:
	_on_raft = enabled
	_raft_step = ""
	_raft_anchor_tile = grid_pos
	_raft_bob_elapsed = 0.0
	_raft_bob_spawn_rem = -1.0
	_raft_bob_px = 2.0 if enabled else 0.0
	_apply_sprite_visual()

func is_on_raft_for_test() -> bool:
	return _on_raft

func get_raft_bob_px_for_test() -> float:
	return _raft_bob_px

func current_move_kind_for_test() -> String:
	return _move_kind

func facing_tile() -> Vector2i:
	return grid_pos + facing_to_dir_vec(facing)

func get_camera_target() -> Vector2:
	return Vector2(round(_visual_world_pos.x + TILE_PX * 0.5), round(_visual_world_pos.y - TILE_PX * 0.5))

func start_forced_slide(to_tile: Vector2i, slide_tiles: int, info: Dictionary = {}) -> void:
	_move_from = grid_pos
	_move_to = to_tile
	_move_info = info.duplicate(true)
	_move_kind = "slide"
	_move_elapsed = 0.0
	_move_duration = float(maxi(1, slide_tiles)) * (8.0 / 60.0) # Emerald 8 frames/tile = 7.5 tps
	_hop_offset_px = 0.0
	_state = State.MOVING
	_cur_mode = "walk"
	_cur_pose = "stand"
	if _shadow_sprite != null:
		_shadow_sprite.visible = false
	_apply_sprite_visual()

func _read_live_dir() -> Vector2i:
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		return Vector2i(0, -1)
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		return Vector2i(0, 1)
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		return Vector2i(-1, 0)
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		return Vector2i(1, 0)
	return Vector2i.ZERO

func set_auto_run(enabled: bool) -> void:
	auto_run = enabled

func toggle_auto_run() -> bool:
	auto_run = not auto_run
	return auto_run

func load_auto_run_from_db(db: Object = null) -> bool:
	if db != null and db.has_method("get_battle_settings"):
		var s: Dictionary = db.call("get_battle_settings") as Dictionary
		if not s.is_empty():
			auto_run = int(s.get("auto_run", 0)) != 0
	return auto_run

func save_auto_run_to_db(db: Object = null) -> bool:
	if db != null and db.has_method("save_battle_settings"):
		return bool(db.call("save_battle_settings", {"auto_run": 1 if auto_run else 0}))
	return false

func is_running_for_shift(shift_held: bool) -> bool:
	return (not shift_held) if auto_run else shift_held

func _is_live_running() -> bool:
	return is_running_for_shift(Input.is_key_pressed(KEY_SHIFT))

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not live_input_enabled or not visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER or ke.keycode == KEY_SPACE or ke.keycode == KEY_Z:
				# Cannot interact during movement or a 32-frame wall bump (Decision 80 F86a)
				if _state == State.IDLE:
					interact_pressed.emit(facing_tile(), grid_pos, facing)
					if get_viewport() != null:
						get_viewport().set_input_as_handled()
			elif ke.keycode == KEY_ESCAPE or ke.keycode == KEY_X:
				cancel_pressed.emit()
			elif ke.keycode == KEY_R and not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed:
				toggle_auto_run()
				auto_run_toggled.emit(auto_run)
				if get_viewport() != null:
					get_viewport().set_input_as_handled()

func clear_movement_input_state(require_release_if_held: bool = true) -> void:
	_state = State.IDLE; _move_kind = "walk"; _move_from = grid_pos; _move_to = grid_pos; _move_info = {}
	_move_elapsed = 0.0; _turn_elapsed = 0.0; _turn_held_released = false; _bump_elapsed = 0.0; _hop_offset_px = 0.0
	_raft_step = ""; _raft_bob_spawn_rem = -1.0
	if not _on_raft:
		_raft_bob_elapsed = 0.0
		_raft_bob_px = 0.0
	_cur_mode = "walk"; _cur_pose = "stand"
	_visual_world_pos = tile_to_foot_render_pos(grid_pos)
	position = Vector2(round(_visual_world_pos.x), round(_visual_world_pos.y))
	if _shadow_sprite != null: _shadow_sprite.visible = false
	_clear_trailing_rustles(); _sync_tall_grass_resting_at(grid_pos); _apply_sprite_visual()
	_require_dir_release = require_release_if_held and (_read_live_dir() != Vector2i.ZERO)

func is_waiting_for_dir_release() -> bool: return _require_dir_release


func _process(delta: float) -> void:
	if not visible:
		return
	if not input_enabled or not live_input_enabled:
		if _state != State.IDLE or _dust_active or _grass_animating or not _trailing_rustles.is_empty() or _on_raft:
			step_simulation(delta, Vector2i.ZERO, false)
		return
	var live_dir := _read_live_dir()
	if _require_dir_release:
		if live_dir == Vector2i.ZERO:
			_require_dir_release = false
		else:
			live_dir = Vector2i.ZERO
	step_simulation(delta, live_dir, _is_live_running())

func _is_tall_grass_tile(tile: Vector2i, info: Dictionary = {}, key: String = "to_class") -> bool:
	if info.has(key):
		return int(info[key]) == TileSynth2.TILE_TALL_GRASS
	if _tile_class_provider.is_valid():
		return int(_tile_class_provider.call(tile)) == TileSynth2.TILE_TALL_GRASS
	return false

static func _tall_grass_frame_for_elapsed(elapsed: float) -> int:
	var step_idx := clampi(floori(elapsed * 60.0 / float(TALL_GRASS_FRAME_DURATION_FRAMES) + 1e-6), 0, TALL_GRASS_FRAME_SEQUENCE.size() - 1)
	return TALL_GRASS_FRAME_SEQUENCE[step_idx]

func _position_grass_sprite(sp: Sprite2D, tile: Vector2i) -> void:
	if sp == null or not is_instance_valid(sp):
		return
	var foot := tile_to_foot_render_pos(tile)
	sp.position = Vector2(round(foot.x - position.x), round(foot.y - position.y))
	var in_front := (_visual_world_pos.y <= foot.y + 0.5)
	if in_front:
		sp.z_index = 1
		if _sprite != null and sp.get_index() < _sprite.get_index():
			move_child(sp, get_child_count() - 1)
	else:
		sp.z_index = 0
		if _sprite != null and sp.get_index() > _sprite.get_index():
			move_child(sp, _sprite.get_index())

func _reposition_all_grass_sprites() -> void:
	if _grass_active and _grass_overlay != null:
		_position_grass_sprite(_grass_overlay, _grass_tile)
	for entry in _trailing_rustles:
		var sp: Sprite2D = entry.get("sprite", null) as Sprite2D
		if sp != null and is_instance_valid(sp):
			_position_grass_sprite(sp, entry["tile"] as Vector2i)

func _remove_trailing_rustle_at(idx: int) -> void:
	if idx < 0 or idx >= _trailing_rustles.size():
		return
	var sp: Sprite2D = _trailing_rustles[idx].get("sprite", null) as Sprite2D
	_trailing_rustles.remove_at(idx)
	if sp != null and is_instance_valid(sp):
		if sp.get_parent() == self:
			remove_child(sp)
		sp.free()

func _remove_trailing_rustle_for_tile(tile: Vector2i) -> void:
	var i := _trailing_rustles.size() - 1
	while i >= 0:
		if (_trailing_rustles[i]["tile"] as Vector2i) == tile:
			_remove_trailing_rustle_at(i)
		i -= 1

func _clear_trailing_rustles() -> void:
	while not _trailing_rustles.is_empty():
		_remove_trailing_rustle_at(_trailing_rustles.size() - 1)

func _sync_tall_grass_resting_at(tile: Vector2i) -> void:
	if _is_tall_grass_tile(tile):
		_grass_active = true
		_grass_animating = false
		_grass_elapsed = tall_grass_rustle_duration()
		_grass_frame = 0
		_grass_tile = tile
		_grass_spawn_rem = -1.0
		if _grass_overlay != null:
			_grass_overlay.texture = PlayerSprites.resolve_tall_grass_rustle_texture(0, _rom_cache_dir, _force_no_rom)
			_position_grass_sprite(_grass_overlay, tile)
			_grass_overlay.visible = true
	else:
		_grass_active = false
		_grass_animating = false
		_grass_elapsed = 0.0
		_grass_frame = -1
		_grass_spawn_rem = -1.0
		if _grass_overlay != null:
			_grass_overlay.visible = false
			_grass_overlay.texture = null

func _handoff_active_grass_to_trailing(rem_after: float) -> void:
	if _grass_active and _grass_animating:
		var aged := maxf(0.0, (_grass_spawn_rem - rem_after) if _grass_spawn_rem >= 0.0 else (_step_dt_total - rem_after))
		var cur_elapsed := _grass_elapsed + aged
		if cur_elapsed + 1e-9 < tall_grass_rustle_duration():
			var cur_frame := _tall_grass_frame_for_elapsed(cur_elapsed)
			_remove_trailing_rustle_for_tile(_grass_tile)
			var sp := Sprite2D.new()
			sp.name = "TallGrassTrail"
			sp.centered = false
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sp.offset = Vector2(0.0, -TILE_PX)
			sp.texture = PlayerSprites.resolve_tall_grass_rustle_texture(cur_frame, _rom_cache_dir, _force_no_rom)
			add_child(sp)
			_position_grass_sprite(sp, _grass_tile)
			_trailing_rustles.append({
				"tile": _grass_tile,
				"elapsed": cur_elapsed,
				"frame": cur_frame,
				"sprite": sp,
				"spawn_rem": rem_after,
			})
	_grass_active = false
	_grass_animating = false
	_grass_elapsed = 0.0
	_grass_frame = -1
	_grass_spawn_rem = -1.0
	if _grass_overlay != null:
		_grass_overlay.visible = false
		_grass_overlay.texture = null

func _start_tall_grass_rustle(tile: Vector2i, rem_after: float) -> void:
	if _grass_active and _grass_tile != tile:
		_handoff_active_grass_to_trailing(rem_after)
	_remove_trailing_rustle_for_tile(tile)
	_grass_active = true
	_grass_animating = true
	_grass_elapsed = 0.0
	_grass_frame = TALL_GRASS_FRAME_SEQUENCE[0]
	_grass_tile = tile
	_grass_spawn_rem = rem_after
	if _grass_overlay != null:
		_grass_overlay.texture = PlayerSprites.resolve_tall_grass_rustle_texture(_grass_frame, _rom_cache_dir, _force_no_rom)
		_position_grass_sprite(_grass_overlay, tile)
		_grass_overlay.visible = true

func _advance_tall_grass(dt_total: float) -> void:
	if _grass_active:
		if _grass_animating:
			var step_dt := _grass_spawn_rem if _grass_spawn_rem >= 0.0 else dt_total
			_grass_spawn_rem = -1.0
			_grass_elapsed += step_dt
			if _grass_elapsed + 1e-9 >= tall_grass_rustle_duration():
				_grass_animating = false
				_grass_elapsed = tall_grass_rustle_duration()
				_grass_frame = 0
			else:
				_grass_frame = _tall_grass_frame_for_elapsed(_grass_elapsed)
			if _grass_overlay != null:
				_grass_overlay.texture = PlayerSprites.resolve_tall_grass_rustle_texture(_grass_frame, _rom_cache_dir, _force_no_rom)
				_grass_overlay.visible = true
		else:
			_grass_spawn_rem = -1.0
		if _grass_overlay != null:
			_position_grass_sprite(_grass_overlay, _grass_tile)

	var i := _trailing_rustles.size() - 1
	while i >= 0:
		var entry: Dictionary = _trailing_rustles[i]
		var sp_rem: float = float(entry.get("spawn_rem", -1.0))
		var t_dt := sp_rem if sp_rem >= 0.0 else dt_total
		entry["spawn_rem"] = -1.0
		var el: float = float(entry["elapsed"]) + t_dt
		if el + 1e-9 >= tall_grass_rustle_duration():
			_remove_trailing_rustle_at(i)
		else:
			entry["elapsed"] = el
			var nf := _tall_grass_frame_for_elapsed(el)
			entry["frame"] = nf
			var sp: Sprite2D = entry.get("sprite", null) as Sprite2D
			if sp != null and is_instance_valid(sp):
				sp.texture = PlayerSprites.resolve_tall_grass_rustle_texture(nf, _rom_cache_dir, _force_no_rom)
				_position_grass_sprite(sp, entry["tile"] as Vector2i)
		i -= 1

func _advance_dust(dt: float) -> void:
	if not _dust_active:
		return
	_dust_elapsed += dt
	if _dust_elapsed + 1e-9 >= dust_total_duration():
		_dust_active = false
		_dust_elapsed = 0.0
		_dust_frame = 0
		if _dust_sprite != null:
			_dust_sprite.visible = false
		return
	var f_idx := clampi(floori(_dust_elapsed * 60.0 / float(DUST_FRAME_DURATION_FRAMES) + 1e-6), 0, DUST_FRAME_COUNT - 1)
	_dust_frame = f_idx
	if _dust_sprite != null:
		_dust_sprite.texture = PlayerSprites.resolve_dust_texture(f_idx, _force_no_rom, _rom_cache_dir)
		_dust_sprite.position = Vector2(round(_dust_world_pos.x - position.x), round(_dust_world_pos.y - position.y))
		_dust_sprite.visible = true

func _spawn_landing_dust(at_tile: Vector2i) -> void:
	_dust_active = true
	_dust_elapsed = 0.0
	_dust_frame = 0
	_dust_world_pos = tile_to_foot_render_pos(at_tile)
	if _dust_sprite != null:
		_dust_sprite.texture = PlayerSprites.resolve_dust_texture(0, _force_no_rom, _rom_cache_dir)
		_dust_sprite.position = Vector2(round(_dust_world_pos.x - position.x), round(_dust_world_pos.y - position.y))
		_dust_sprite.visible = true

func step_simulation(delta: float, held_dir: Vector2i, running: bool) -> void:
	var dt_total: float = maxf(0.0, delta)
	_step_dt_total = dt_total
	var dust_already_spawned := _dust_active
	var rem: float = dt_total
	var safety := 0
	while safety < 8:
		safety += 1
		if _state == State.BUMPING:
			# Emerald WALK_IN_PLACE_SLOW: runs full 32 frames before player can turn, step, or interact
			var bump_need: float = bump_duration() - _bump_elapsed
			if rem + 1e-9 >= bump_need:
				rem = maxf(0.0, rem - bump_need)
				_bump_elapsed = 0.0
				if not _on_raft:
					_foot_parity = 1 - _foot_parity
				_state = State.IDLE
				_cur_mode = "walk"
				_cur_pose = "stand"
				_apply_sprite_visual()
				if held_dir != Vector2i.ZERO:
					var req_f := dir_vec_to_facing(held_dir)
					if req_f == facing:
						_try_begin_step(held_dir, running, rem)
						if rem > 1e-9 and (_state == State.MOVING or _state == State.BUMPING):
							continue
					else:
						# New direction after bump finishes starts a turn-in-place
						continue
				break
			else:
				_bump_elapsed += rem
				rem = 0.0
				_update_bumping_visual()
				break

		if _state == State.MOVING:
			var needed: float = _move_duration - _move_elapsed
			if rem + 1e-9 >= needed:
				rem = maxf(0.0, rem - needed)
				var expected_tile := _move_to
				_finish_current_move(rem)
				if grid_pos != expected_tile or _state != State.IDLE:
					# Handler triggered a floor transition, teleport, or forced gust slide
					break
				if held_dir != Vector2i.ZERO and _move_kind != "slide":
					var next_dir_str := dir_vec_to_facing(held_dir)
					if next_dir_str != facing:
						facing = next_dir_str
						turned.emit(facing)
					_try_begin_step(held_dir, running, rem)
					if rem > 1e-9 and (_state == State.MOVING or _state == State.BUMPING):
						continue
				break
			else:
				_move_elapsed += rem
				rem = 0.0
				_update_moving_visual()
				break

		if _state == State.TURNING:
			var req_t := dir_vec_to_facing(held_dir)
			if held_dir == Vector2i.ZERO or req_t != facing:
				_turn_held_released = true
			var turn_need: float = turn_delay_duration() - _turn_elapsed
			if rem + 1e-9 >= turn_need:
				rem = maxf(0.0, rem - turn_need)
				_turn_elapsed = 0.0
				if not _on_raft:
					_foot_parity = 1 - _foot_parity
				_state = State.IDLE
				_cur_mode = "walk"
				_cur_pose = "stand"
				_apply_sprite_visual()
				if not _turn_held_released and held_dir != Vector2i.ZERO and dir_vec_to_facing(held_dir) == facing:
					_try_begin_step(held_dir, running, rem)
					if rem > 1e-9 and (_state == State.MOVING or _state == State.BUMPING):
						continue
				break
			else:
				_turn_elapsed += rem
				rem = 0.0
				_update_turning_visual()
				break

		# State.IDLE
		if held_dir == Vector2i.ZERO:
			break

		var req_facing := dir_vec_to_facing(held_dir)
		if req_facing != facing:
			# Emerald WALK_IN_PLACE_FAST: 8 frames (4 frames next foot + 4 frames stand)
			facing = req_facing
			_state = State.TURNING
			_turn_elapsed = 0.0
			_turn_held_released = false
			_update_turning_visual()
			turned.emit(facing)
			if rem <= 1e-9:
				break
			continue
		else:
			_try_begin_step(held_dir, running, rem)
			if rem > 1e-9 and (_state == State.MOVING or _state == State.BUMPING):
				continue
			break

	if dust_already_spawned:
		_advance_dust(dt_total)
	elif _dust_active and _dust_sprite != null:
		# Dust spawned during this frame's landing: keep pinned on landing tile at frame 0
		_dust_sprite.position = Vector2(round(_dust_world_pos.x - position.x), round(_dust_world_pos.y - position.y))
	_advance_tall_grass(dt_total)
	_advance_raft(dt_total)
	_step_dt_total = 0.0

func _try_begin_step(dir: Vector2i, running: bool, rem_after: float = 0.0) -> bool:
	var eval_res: Dictionary = {}
	if _step_evaluator.is_valid():
		eval_res = _step_evaluator.call(grid_pos, dir)
	else:
		eval_res = {"action": "step", "to": grid_pos + dir}

	var action := str(eval_res.get("action", "blocked"))
	if action == "door":
		_cur_mode = "walk"
		_cur_pose = "stand"
		_apply_sprite_visual()
		door_stepped.emit(eval_res)
		return false
	if action == "step":
		var raft_tag := str(eval_res.get("raft", ""))
		_move_from = grid_pos
		_move_to = eval_res.get("to", grid_pos + dir)
		_move_info = eval_res
		_raft_step = raft_tag
		if raft_tag == "ride":
			_move_kind = "ride"
			_move_duration = float(RAFT_RIDE_FRAMES) / 60.0
			_on_raft = true
		else:
			_move_kind = "run" if running else "walk"
			_move_duration = run_step_duration() if running else walk_step_duration()
			if raft_tag == "on":
				_raft_anchor_tile = _move_to
			elif raft_tag == "off":
				_raft_anchor_tile = _move_from
		_move_elapsed = 0.0
		_hop_offset_px = 0.0
		_state = State.MOVING
		if _shadow_sprite != null:
			_shadow_sprite.visible = false
		if _is_tall_grass_tile(_move_to, eval_res, "to_class"):
			_start_tall_grass_rustle(_move_to, rem_after)
		else:
			_handoff_active_grass_to_trailing(rem_after)
		_update_moving_visual()
		step_started.emit(_move_from, _move_to, eval_res)
		return true
	if action == "ledge":
		_move_from = grid_pos
		_move_to = eval_res.get("to", grid_pos + dir * 2)
		_move_info = eval_res
		_move_kind = "ledge"
		_move_elapsed = 0.0
		_move_duration = ledge_hop_duration()
		_state = State.MOVING
		_handoff_active_grass_to_trailing(rem_after)
		if _shadow_sprite != null:
			_shadow_sprite.texture = PlayerSprites.resolve_shadow_texture(_force_no_rom, _rom_cache_dir)
			_shadow_sprite.visible = true
		_update_moving_visual()
		step_started.emit(_move_from, _move_to, eval_res)
		return true

	# Blocked: start Emerald 32-frame WALK_IN_PLACE_SLOW wall bump (Decision 80 F86a)
	_state = State.BUMPING
	_bump_elapsed = 0.0
	_update_bumping_visual()
	step_blocked.emit(eval_res.get("tile", grid_pos + dir), eval_res)
	return false

func _finish_current_move(rem_after: float = 0.0) -> void:
	var finished_info := _move_info
	var finished_kind := _move_kind
	var finished_raft := str(finished_info.get("raft", ""))
	grid_pos = _move_to
	_visual_world_pos = tile_to_foot_render_pos(grid_pos)
	position = Vector2(round(_visual_world_pos.x), round(_visual_world_pos.y))
	_hop_offset_px = 0.0
	_state = State.IDLE
	_move_elapsed = 0.0
	_raft_step = ""
	if finished_raft == "on":
		_on_raft = true
		_raft_bob_elapsed = 0.0
		_raft_bob_spawn_rem = rem_after
		_raft_bob_px = 2.0
	elif finished_raft == "off":
		_on_raft = false
		_raft_bob_elapsed = 0.0
		_raft_bob_spawn_rem = -1.0
		_raft_bob_px = 0.0
	if _shadow_sprite != null:
		_shadow_sprite.visible = false
	if finished_kind == "ledge":
		# Ledge hop plays 2 full half-cycles (8 foot + 8 stand + 8 other foot + 8 stand), so parity returns cleanly.
		var land_cls: int = int(finished_info.get("landing_class", TileSynth2.TILE_GRASS))
		if land_cls == TileSynth2.TILE_TALL_GRASS or _is_tall_grass_tile(grid_pos, finished_info, "landing_class"):
			_start_tall_grass_rustle(grid_pos, rem_after)
		elif land_cls != TileSynth2.TILE_WATER:
			_spawn_landing_dust(grid_pos)
	elif finished_kind != "slide":
		_foot_parity = 1 - _foot_parity
	_reposition_all_grass_sprites()
	_cur_mode = "walk"
	_cur_pose = "stand"
	_apply_sprite_visual()
	visual_position_updated.emit()
	step_completed.emit(grid_pos, finished_info)

func _update_bumping_visual() -> void:
	# First 16 frames (t < 0.5) foot frame, last 16 frames (t >= 0.5) stand frame
	_cur_mode = "walk"
	_cur_pose = "stand" if _on_raft else (("step_l" if _foot_parity == 0 else "step_r") if (_bump_elapsed + 1e-9 < 16.0 / 60.0) else "stand")
	_apply_sprite_visual()

func _update_turning_visual() -> void:
	# Emerald WALK_IN_PLACE_FAST: first 4 frames next foot frame, last 4 frames stand frame
	_cur_mode = "walk"
	_cur_pose = "stand" if _on_raft else (("step_l" if _foot_parity == 0 else "step_r") if (_turn_elapsed + 1e-9 < 4.0 / 60.0) else "stand")
	_apply_sprite_visual()

func _update_moving_visual() -> void:
	var t: float = clampf(_move_elapsed / maxf(0.0001, _move_duration), 0.0, 1.0)
	var p0 := tile_to_foot_render_pos(_move_from)
	var p1 := tile_to_foot_render_pos(_move_to)
	_visual_world_pos = p0.lerp(p1, t)
	position = Vector2(round(_visual_world_pos.x), round(_visual_world_pos.y))
	_reposition_all_grass_sprites()
	visual_position_updated.emit()

	if _move_kind == "ledge":
		var f_idx := clampi(floori(_move_elapsed * 60.0 + 1e-6), 0, 31)
		_hop_offset_px = LEDGE_HOP_Y_PX[clampi(f_idx >> 1, 0, 15)]
		_cur_mode = "walk"
		# Normal walking cycle during 32-frame hop: 8f first foot, 8f stand, 8f other foot, 8f stand
		if f_idx < 8:
			_cur_pose = "step_l" if _foot_parity == 0 else "step_r"
		elif f_idx < 16:
			_cur_pose = "stand"
		elif f_idx < 24:
			_cur_pose = "step_r" if _foot_parity == 0 else "step_l"
		else:
			_cur_pose = "stand"
		if _shadow_sprite != null:
			_shadow_sprite.visible = true
	elif _move_kind == "run":
		_hop_offset_px = 0.0
		_cur_mode = "run"
		# Exact Emerald running split: 5/8 (0.625) running foot frame, 3/8 (0.375) running stand frame
		_cur_pose = ("step_l" if _foot_parity == 0 else "step_r") if t < 0.625 else "stand"
	elif _move_kind == "slide" or _move_kind == "ride":
		_hop_offset_px = 0.0
		_cur_mode = "walk"
		_cur_pose = "stand"
	else:
		_hop_offset_px = 0.0
		_cur_mode = "walk"
		# Exact Emerald walking split: 8/16 (0.5) foot frame, 8/16 (0.5) stand frame
		_cur_pose = ("step_l" if _foot_parity == 0 else "step_r") if t < 0.5 else "stand"

	_apply_sprite_visual()

func _load_raft_textures() -> Array[Texture2D]:
	if _raft_cell_textures.size() == 3:
		return _raft_cell_textures
	var bytes := FileAccess.get_file_as_bytes(RAFT_TEX_PATH)
	if bytes.is_empty():
		return _raft_cell_textures
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK or img.is_empty() or img.get_width() < 96 or img.get_height() < 32:
		return _raft_cell_textures
	img.convert(Image.FORMAT_RGBA8)
	_raft_cell_textures.clear()
	for i in range(3):
		_raft_cell_textures.append(ImageTexture.create_from_image(img.get_region(Rect2i(i * 32, 0, 32, 32))))
	return _raft_cell_textures

func _ensure_raft_sprites() -> void:
	if _raft_sprite == null or not is_instance_valid(_raft_sprite):
		_raft_sprite = Sprite2D.new()
		_raft_sprite.name = "RaftSprite"
		_raft_sprite.centered = false
		_raft_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_raft_sprite.scale = Vector2(2.0, 2.0)
		_raft_sprite.offset = RAFT_OFFSET
		add_child(_raft_sprite)
	if _oar_sprite == null or not is_instance_valid(_oar_sprite):
		_oar_sprite = Sprite2D.new()
		_oar_sprite.name = "OarSprite"
		_oar_sprite.centered = false
		_oar_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_oar_sprite.scale = Vector2(2.0, 2.0)
		_oar_sprite.offset = RAFT_OFFSET
		add_child(_oar_sprite)

func _clear_raft_sprites() -> void:
	if _raft_sprite != null and is_instance_valid(_raft_sprite):
		if _raft_sprite.get_parent() == self:
			remove_child(_raft_sprite)
		_raft_sprite.free()
	_raft_sprite = null
	if _oar_sprite != null and is_instance_valid(_oar_sprite):
		if _oar_sprite.get_parent() == self:
			remove_child(_oar_sprite)
		_oar_sprite.free()
	_oar_sprite = null

func _advance_raft(dt_total: float) -> void:
	if _on_raft:
		var rdt := _raft_bob_spawn_rem if _raft_bob_spawn_rem >= 0.0 else dt_total
		_raft_bob_spawn_rem = -1.0
		_raft_bob_elapsed += rdt
		var bframe := floori(_raft_bob_elapsed * 60.0 + 1e-6) % (RAFT_BOB_HALF_FRAMES * 2)
		_raft_bob_px = 2.0 if bframe < RAFT_BOB_HALF_FRAMES else 0.0
	else:
		_raft_bob_spawn_rem = -1.0
		_raft_bob_px = 0.0
	_apply_sprite_visual()

func _apply_raft_visual() -> void:
	var show_raft := _on_raft or _raft_step == "on" or _raft_step == "off"
	if not show_raft:
		_clear_raft_sprites()
		return
	_ensure_raft_sprites()
	var cells := _load_raft_textures()
	if cells.size() == 3:
		_raft_sprite.texture = cells[0]
		_oar_sprite.texture = cells[1] if _foot_parity == 0 else cells[2]
	if _raft_step == "on" or _raft_step == "off":
		var anchor := tile_to_foot_render_pos(_raft_anchor_tile)
		var rbob := _raft_bob_px if _on_raft else 0.0
		var rel := Vector2(round(anchor.x - position.x), round(anchor.y - position.y + rbob))
		_raft_sprite.position = rel
		_oar_sprite.position = rel
	else:
		var rel := Vector2(0.0, round(_raft_bob_px))
		_raft_sprite.position = rel
		_oar_sprite.position = rel
	if _sprite != null:
		if _raft_sprite.get_index() > _sprite.get_index():
			move_child(_raft_sprite, _sprite.get_index())
		if facing == "N":
			if _oar_sprite.get_index() > _sprite.get_index():
				move_child(_oar_sprite, _sprite.get_index())
		else:
			if _oar_sprite.get_index() < _sprite.get_index():
				move_child(_oar_sprite, _sprite.get_index())
	_raft_sprite.visible = true
	_oar_sprite.visible = true

func _apply_sprite_visual() -> void:
	if _sprite == null:
		return
	var pbob := _raft_bob_px if (_on_raft and _raft_step != "off") else 0.0
	_sprite.offset = Vector2(0.0, -64.0 + round(_hop_offset_px + pbob))
	_refresh_sprite_texture()
	_apply_raft_visual()

func _refresh_sprite_texture() -> void:
	if _sprite == null:
		return
	_sprite.texture = PlayerSprites.resolve_texture(sprite_index, facing, _cur_mode, _cur_pose, _force_no_rom, _rom_cache_dir)

func _refresh_effect_textures() -> void:
	if _shadow_sprite != null:
		_shadow_sprite.texture = PlayerSprites.resolve_shadow_texture(_force_no_rom, _rom_cache_dir)
	if _dust_sprite != null and _dust_active:
		_dust_sprite.texture = PlayerSprites.resolve_dust_texture(_dust_frame, _force_no_rom, _rom_cache_dir)
	if _grass_overlay != null and _grass_active and _grass_frame >= 0:
		_grass_overlay.texture = PlayerSprites.resolve_tall_grass_rustle_texture(_grass_frame, _rom_cache_dir, _force_no_rom)
	for entry in _trailing_rustles:
		var sp: Sprite2D = entry.get("sprite", null) as Sprite2D
		if sp != null and is_instance_valid(sp):
			sp.texture = PlayerSprites.resolve_tall_grass_rustle_texture(int(entry.get("frame", 0)), _rom_cache_dir, _force_no_rom)
