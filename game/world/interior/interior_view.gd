class_name InteriorView
extends Node2D

## game/world/interior/interior_view.gd — Playable DC Interior Room Renderer & Screenshot Capture (Item 57)
## Layer order (plan §11.3 D):
##   void backdrop -> indoor 0..16 base tiles (32 px/tile, Emerald hybrid or CC0/procedural fallback)
##   -> flat floor props (int_warp_pad, int_wind_grate) + flyer floor shadow
##   -> y-sorted upright stamps (110..134 scaled 2x nearest) & NPC sprites
##   -> ceiling-hung props (int_suspended_flyer) -> haunted tint -> HUD label.

const InteriorTiles := preload("res://world/interior/interior_tiles.gd")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const AssetDB := preload("res://rom/asset_db.gd")
const PeopleSprites := preload("res://world/people_sprites.gd")
const PlayerWalker := preload("res://world/player_walker.gd")
const DarkRoomShader := preload("res://world/shaders/dark_room.gdshader")
const WorldClock := preload("res://world/world_clock.gd")
const TextTokens := preload("res://ui/text_tokens.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const CellClassifier := preload("res://world/cell_classifier.gd")
const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")
const RepelService := preload("res://encounters/repel_service.gd")
const LevelRule := preload("res://encounters/level_rule.gd")
const PcBoxService := preload("res://home/pc_box_service.gd")
const EmeraldYesNoPrompt := preload("res://ui/emerald_yes_no_prompt.gd")
const EmeraldFont := preload("res://ui/emerald_font.gd")
const FieldBagService := preload("res://inventory/field_bag_service.gd")
const ExpeditionRecovery := preload("res://explore/expedition_recovery.gd")
const FamiliarityService := preload("res://explore/familiarity_service.gd")
const TravelItemsService := preload("res://explore/travel_items_service.gd")
const FieldObstacleService := preload("res://explore/field_obstacle_service.gd")
const ToolService := preload("res://explore/tool_service.gd")
const InteriorClearService := preload("res://explore/interior_clear_service.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")
const FollowerControllerRef := preload("res://quests/follower_controller.gd")
const TrainerBattleServiceRef := preload("res://quests/trainer_battle_service.gd")
const AlphaPatrolRef := preload("res://world/alpha_patrol.gd")
const AlphaDensRef := preload("res://world/alpha_dens.gd")
const BattleTextRef := preload("res://battle/battle_text.gd")
const LampLights := preload("res://world/interior/lamp_lights.gd")
const WardensRef := preload("res://story/wardens.gd")

const TILE_PX: int = 32
const STAMP_SCALE: float = 2.0
const VEIL_TEX_PATH := "res://assets/original/tools/veil.png"
const VEIL_GHOST_MODULATE := Color(0.80, 0.90, 1.0, 0.72)
const VEIL_BREATHE_FRAMES: float = 96.0
const VEIL_ALPHA_MIN: float = 0.70
const VEIL_ALPHA_MAX: float = 1.00
const DARK_GLOW_INNER_PX: float = 52.0
const DARK_GLOW_OUTER_PX: float = 140.0
const WALK_ZOOM_STEPS: Array = [0.5, 1.0, 2.0]
const BAG_TAG_FILL := Color8(18, 22, 34, 255)
const BAG_TAG_EDGE := Color8(255, 115, 49, 255)
const BAG_TAG_INK := Color8(255, 255, 255, 255)
const BAG_TAG_SHADOW := Color8(40, 40, 56, 255)

signal exit_requested(return_info: Dictionary)
signal floor_changed(new_floor_index: int, spawn_tile: Vector2i)
signal session_changed(interior_id: String, floor_index: int, tile: Vector2i, facing: String)
signal switch_toggled(switch_id: String, opened_gates: Array)
signal wild_encounter_triggered(encounter_payload: Dictionary)
signal trainer_battle_requested(battle_payload: Dictionary)
signal remote_pc_requested(); signal journal_requested(); signal field_bag_requested()
signal interior_capstone_activated(interior_id: String, stamp_id: int, newly_cleared: bool)

static var _shared_stamp_tex_cache: Dictionary = {}

var screenshot_timeout_sec: float = 120.0

var _compiled: Dictionary = {}
var _battle_background: String = ""
var _floor_index: int = 0
var _atlas_source_kind: String = "fallback"
var _cache_dir: String = AssetDB.DEFAULT_CACHE_DIR
var _force_fallback: bool = false
var _stamp_tex_cache: Dictionary = {}
var _npc_tex_cache: Dictionary = {}
var _atlas_slice_cache: Dictionary = {}

var _walk_mode: bool = false
var _player_walker: PlayerWalker = null
var _world_clock: WorldClock = null
var _db_override = null
var _return_info: Dictionary = {}
var _zoom_step: float = 2.0
var _open_gates: Dictionary = {} # gate_id -> true (persisted per interior in DB opened_gate)
var _gate_sprites: Dictionary = {} # gate_id -> Array[Sprite2D]
var _collected_item_keys: Dictionary = {} # item_key -> true
var _item_sprites_by_pos: Dictionary = {} # Vector2i -> Sprite2D
var _item_defs_by_pos: Dictionary = {} # Vector2i -> Dictionary
var _npc_entries_by_pos: Dictionary = {} # Vector2i -> Dictionary {"sprite": Sprite2D, "npc": Dictionary}
var _block_mask: PackedByteArray = PackedByteArray()
var _walk_floor: Dictionary = {}
var _toast_panel: MapPlate = null
var _toast_timer: float = 0.0
var _last_toast_text: String = ""
var _dialogue_box: Control = null
var _repel: RepelService = RepelService.new()
var _repel_prompt: Control = null
var _pending_repel_reuse_item_id: int = 0
var _encounter_rng: RandomNumberGenerator = null
var _encounter_species_lookup: Callable = Callable()
var _encounter_move_lookup: Callable = Callable()
var _last_step_encounter_result: Dictionary = {}
var _ui_audio: Node = null
var _bag_cache_marker_sprite: Sprite2D = null
var _bag_cache_countdown_tag: Sprite2D = null
var _bag_cache_countdown_text: String = ""
var _bag_cache_marker_tile: Vector2i = Vector2i(-1, -1)
var _last_bag_cache_check_day: int = -1
var _camp_bed_prompt: Control = null
var _leave_prompt: Control = null
var _camp_bed_speaker_name: String = ""
var _last_camp_bed_result: Dictionary = {}
var _rubble_sprites_by_pos: Dictionary = {} # Vector2i -> Sprite2D (stamp 115)
var _boulder_sprites_by_pos: Dictionary = {} # Vector2i cur_pos -> Sprite2D (stamp 114, Item 188)
var _boulder_orig_positions: Array[Vector2i] = []
var _active_boulder_push: Dictionary = {} # {sprite, from_px, to_px, elapsed, duration}
var _field_kit_prompt: Control = null
var _pending_field_kit_rubble: Dictionary = {}
var _follower: RefCounted = FollowerControllerRef.new()
var _follower_sprite: Sprite2D = null
var _trainer_battle_prompt: Control = null
var _pending_trainer_prompt: Dictionary = {}
var _pending_warden_prompt: Dictionary = {}
var _last_walk_tile: Vector2i = Vector2i(-1, -1)
var _last_quest_result: Dictionary = {}
var _boss_here: Dictionary = {}
var _alpha_stair_notice_shown: bool = false
var _alpha_rolled_this_visit: bool = false
var _alpha_patrol_armed: bool = false
var _alpha_roll_rng: RandomNumberGenerator = null
var _stamp_sprites: Array[Dictionary] = [] # {"id": String, "at": Vector2i, "sprite": Sprite2D}, as drawn
var _lamp_lights: LampLights = null
var _veil_sprites: Array[Sprite2D] = []
var _veil_cell_textures: Array[Texture2D] = []
var _veil_breathe_elapsed: float = 0.0
var _built_with_veil_lens: bool = false

var _backdrop: ColorRect = null
var _tile_layer: TileMapLayer = null
var _overlay_tile_layer: TileMapLayer = null
var _wall_tops_image: Image = null # the tops of this floor's walls, 16 px a tile, or null (WallTops)
var _floor_dais_layer: Node2D = null
var _floor_flat_layer: Node2D = null
var _ysort_layer: Node2D = null
var _ceiling_layer: Node2D = null
var _camera: Camera2D = null
var _hud_canvas: CanvasLayer = null
var _darkness_canvas: CanvasLayer = null
var _darkness_rect: ColorRect = null
var _overlays_visible: bool = true
var _tint_rect: ColorRect = null
var _banner: MapPlate = null

var _screenshot_active: bool = false
var _screenshot_path: String = ""
var _screenshot_frames_left: int = 0
var _screenshot_elapsed_sec: float = 0.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_process(false)

func get_atlas_source_kind() -> String:
	return _atlas_source_kind

func get_floor_index() -> int:
	return _floor_index

func get_interior_id() -> String: return str(_compiled.get("id", ""))

func get_current_floor_id() -> String:
	var floors: Array = _compiled.get("floors", [])
	return "" if (_floor_index < 0 or _floor_index >= floors.size()) else str((floors[_floor_index] as Dictionary).get("floor_id", str(_floor_index)))

## Whether the dark is drawn here. Lamps that have been lit hold it off for good, a boss's day included.
func is_current_floor_dark() -> bool:
	return is_current_floor_underground() and not are_lamps_lit()

## A dark place as the games mean it, lamps or no lamps: what item 13 asks (F211).
func is_current_floor_underground() -> bool:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size():
		return false
	if bool((floors[_floor_index] as Dictionary).get("dark", false)):
		return true
	return str(_boss_here.get("kind", "")) == "patrol"

func are_lamps_lit() -> bool:
	var floors: Array = _compiled.get("floors", [])
	return _floor_index >= 0 and _floor_index < floors.size() and LampLights.is_lit(floors[_floor_index] as Dictionary, _open_gates)

func get_lamp_lights() -> LampLights:
	return _lamp_lights

## Every piece with this id on the floor, as drawn, top to bottom and then left to right.
func get_stamp_sprites(stamp_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in _stamp_sprites:
		if str(row["id"]) == stamp_id and is_instance_valid(row["sprite"]):
			out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: Vector2i = a["at"]
		var pb: Vector2i = b["at"]
		return pa.x < pb.x if pa.y == pb.y else pa.y < pb.y)
	return out

## The floor as it was read from its file.
func get_current_floor() -> Dictionary:
	var floors: Array = _compiled.get("floors", [])
	return floors[_floor_index] as Dictionary if _floor_index >= 0 and _floor_index < floors.size() else {}

func load_stamp_texture(rel_path: String) -> Texture2D:
	return _load_stamp_texture(rel_path)

## For a room somebody else walks in (the home): what is solid is made solid, and the walker stands among the furniture.
func host_walker(walker: Node2D) -> void:
	_rebuild_block_mask()
	_ysort_layer.add_child(walker)

func get_darkness_canvas() -> CanvasLayer:
	return _darkness_canvas

func get_darkness_rect() -> ColorRect:
	return _darkness_rect

func get_hud_canvas() -> CanvasLayer:
	return _hud_canvas

func get_place_id() -> String:
	var pid := str(_return_info.get("place_id", "")).strip_edges()
	if not pid.is_empty(): return pid
	var parent_aid := str(_compiled.get("area_id", "")).strip_edges()
	if parent_aid.is_empty():
		parent_aid = str(_return_info.get("return_area_id", "")).strip_edges()
	pid = Neighbourhoods.place_id_from_area(parent_aid)
	if not pid.is_empty(): return pid
	pid = Neighbourhoods.place_id_from_interior(str(_compiled.get("id", "")))
	if not pid.is_empty(): return pid
	if parent_aid == "home": return ""                             # the player's own room lies in no city
	printerr("[PLACE MISSING] InteriorView.get_place_id: cannot resolve place_id for interior='%s' area='%s'" % [str(_compiled.get("id", "")), parent_aid])
	return ""

func get_bag_cache_marker_sprite() -> Sprite2D:
	return _bag_cache_marker_sprite if (_bag_cache_marker_sprite != null and is_instance_valid(_bag_cache_marker_sprite)) else null

func get_bag_cache_countdown_tag() -> Sprite2D:
	return _bag_cache_countdown_tag if (_bag_cache_countdown_tag != null and is_instance_valid(_bag_cache_countdown_tag)) else null

func get_bag_cache_countdown_text() -> String:
	return _bag_cache_countdown_text if (get_bag_cache_countdown_tag() != null) else ""

func get_bag_cache_marker_tile() -> Vector2i: return _bag_cache_marker_tile
func get_last_camp_bed_result() -> Dictionary: return _last_camp_bed_result.duplicate(true)

func use_exit_rope() -> Dictionary:
	return TravelItemsService.use_exit_rope(_get_db(), {"in_interior": true, "interior_view": self, "return_info": _return_info.duplicate(true)})

func get_player_walker() -> PlayerWalker:
	return _player_walker

func get_last_toast_text() -> String:
	return _last_toast_text

func get_world_clock() -> WorldClock:
	return _world_clock

func set_walk_zoom(zoom_val: float) -> void:
	_zoom_step = zoom_val
	if _camera != null:
		_camera.zoom = Vector2(_zoom_step, _zoom_step)
		if _player_walker != null:
			_camera.position = _player_walker.get_camera_target()
	_update_darkness_overlay()

func _get_db():
	if _db_override != null:
		return _db_override
	var tree := get_tree()
	if tree != null and tree.root != null and tree.root.has_node("DB"):
		return tree.root.get_node("DB")
	return null

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _walk_mode and not _screenshot_active:
			if _world_clock != null:
				_world_clock.save_to_db()
			persist_indoor_session()

static func indoor_item_key(interior_id: String, floor_id: String, item_dict: Dictionary) -> String:
	var iid := str(item_dict.get("id", ""))
	if not iid.is_empty():
		return "indoor:%s:%s" % [interior_id, iid]
	var at_v: Variant = InteriorMap._parse_vec2i(item_dict.get("at", null))
	if at_v is Vector2i:
		var p: Vector2i = at_v
		return "indoor:%s:%s:%d:%d" % [interior_id, floor_id, p.x, p.y]
	return ""

func get_floor_size() -> Vector2i:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index >= 0 and _floor_index < floors.size():
		var fd: Dictionary = floors[_floor_index]
		return Vector2i(int(fd.get("w", 0)), int(fd.get("h", 0)))
	return Vector2i.ZERO

func extract_rendered_stamp_image_32(sid: int) -> Image:
	for layer in [_ysort_layer, _floor_flat_layer, _ceiling_layer]:
		if layer == null:
			continue
		for ch in layer.get_children():
			if ch is Sprite2D and ch.has_meta("stamp_id") and int(ch.get_meta("stamp_id")) == sid:
				var sp := ch as Sprite2D
				var tex := sp.texture
				if tex == null:
					return null
				var img: Image
				if tex is AtlasTexture:
					var atex := tex as AtlasTexture
					if atex.atlas == null:
						return null
					var full_img := atex.atlas.get_image()
					if full_img == null:
						return null
					full_img.convert(Image.FORMAT_RGBA8)
					img = full_img.get_region(Rect2i(
						int(round(atex.region.position.x)),
						int(round(atex.region.position.y)),
						int(round(atex.region.size.x)),
						int(round(atex.region.size.y))
					))
				else:
					img = tex.get_image()
					if img == null:
						return null
					img = img.duplicate() as Image
					img.convert(Image.FORMAT_RGBA8)
				var sx := int(round(sp.scale.x))
				var sy := int(round(sp.scale.y))
				if sx > 1 or sy > 1:
					img.resize(img.get_width() * maxi(1, sx), img.get_height() * maxi(1, sy), Image.INTERPOLATE_NEAREST)
				return img
	return null

func _get_tile_atlas_image() -> Image:
	if _tile_layer == null or _tile_layer.tile_set == null:
		return null
	var src := _tile_layer.tile_set.get_source(0) as TileSetAtlasSource
	if src == null or src.texture == null:
		return null
	var img := src.texture.get_image()
	if img != null and img.get_format() != Image.FORMAT_RGBA8:
		img = img.duplicate() as Image
		img.convert(Image.FORMAT_RGBA8)
	return img

static func _blend_tile_cell_px(dst: Color, layer: TileMapLayer, atlas_img: Image, cell: Vector2i, local: Vector2i) -> Color:
	if layer == null or atlas_img == null or layer.get_cell_source_id(cell) == -1:
		return dst
	var ac := layer.get_cell_atlas_coords(cell)
	var ax := ac.x * TILE_PX + local.x
	var ay := ac.y * TILE_PX + local.y
	if ax < 0 or ay < 0 or ax >= atlas_img.get_width() or ay >= atlas_img.get_height():
		return dst
	var src := atlas_img.get_pixel(ax, ay)
	if src.a <= 0.0:
		return dst
	return Color(
		src.r * src.a + dst.r * (1.0 - src.a),
		src.g * src.a + dst.g * (1.0 - src.a),
		src.b * src.a + dst.b * (1.0 - src.a),
		1.0
	)

static func _composite_tint_rect(dst: Color, cr: ColorRect) -> Color:
	var c := cr.color
	if cr.material is CanvasItemMaterial and (cr.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_MUL:
		var mul := Color(dst.r * c.r, dst.g * c.g, dst.b * c.b, 1.0)
		return dst.lerp(mul, c.a)
	return Color(
		c.r * c.a + dst.r * (1.0 - c.a),
		c.g * c.a + dst.g * (1.0 - c.a),
		c.b * c.a + dst.b * (1.0 - c.a),
		1.0
	)

static func _to_color8_opaque(c: Color) -> Color:
	return Color8(
		int(round(clampf(c.r, 0.0, 1.0) * 255.0)),
		int(round(clampf(c.g, 0.0, 1.0) * 255.0)),
		int(round(clampf(c.b, 0.0, 1.0) * 255.0)),
		255
	)

func _sample_base_world_px(world_px: Vector2, atlas_img: Image) -> Color:
	var dst := _backdrop.color if (_backdrop != null and Rect2(_backdrop.position, _backdrop.size).has_point(world_px)) else Color(0, 0, 0, 1)
	if world_px.x >= 0.0 and world_px.y >= 0.0:
		var cell := Vector2i(int(floor(world_px.x / float(TILE_PX))), int(floor(world_px.y / float(TILE_PX))))
		var local := Vector2i(int(floor(world_px.x)) - cell.x * TILE_PX, int(floor(world_px.y)) - cell.y * TILE_PX)
		dst = _blend_tile_cell_px(dst, _tile_layer, atlas_img, cell, local)
		if _wall_tops_image != null:
			var tp := Vector2i(world_px / STAMP_SCALE)
			if Rect2i(Vector2i.ZERO, _wall_tops_image.get_size()).has_point(tp) and _wall_tops_image.get_pixelv(tp).a > 0.0:
				dst = _wall_tops_image.get_pixelv(tp)
		dst = _blend_tile_cell_px(dst, _overlay_tile_layer, atlas_img, cell, local)
	return dst

func get_untinted_base_pixel_at_world(world_px: Vector2) -> Color:
	return _to_color8_opaque(_sample_base_world_px(world_px, _get_tile_atlas_image()))

func _sample_world_px_with_atlas(world_px: Vector2, atlas_img: Image) -> Color:
	var dst := _sample_base_world_px(world_px, atlas_img)
	for ch in get_children():
		if ch is ColorRect and ch != _backdrop and ch.visible and ch.z_index > 0:
			var cr := ch as ColorRect
			if Rect2(cr.position, cr.size).has_point(world_px):
				dst = _composite_tint_rect(dst, cr)
	if _hud_canvas != null:
		for hch in _hud_canvas.get_children():
			if hch is ColorRect and hch.visible:
				var hcr := hch as ColorRect
				var full_anchors := is_zero_approx(hcr.anchor_left) and is_zero_approx(hcr.anchor_top) and is_equal_approx(hcr.anchor_right, 1.0) and is_equal_approx(hcr.anchor_bottom, 1.0)
				if full_anchors:
					dst = _composite_tint_rect(dst, hcr)
	return _to_color8_opaque(dst)

func sample_rendered_pixel_at_world(world_px: Vector2) -> Color:
	return _sample_world_px_with_atlas(world_px, _get_tile_atlas_image())

static func evaluate_darkness_alpha_at_px(
	pos_px: Vector2,
	glow_center_px: Vector2,
	has_player: bool = true,
	inner_px: float = DARK_GLOW_INNER_PX,
	outer_px: float = DARK_GLOW_OUTER_PX
) -> float:
	if not has_player:
		return 1.0
	return clampf((pos_px.distance_to(glow_center_px) - inner_px) / maxf(0.001, outer_px - inner_px), 0.0, 1.0)

static func _composite_darkness_alpha(dst: Color, alpha: float) -> Color:
	return dst.lerp(Color(0.0, 0.0, 0.0, 1.0), clampf(alpha, 0.0, 1.0))

func _effective_viewport_size() -> Vector2:
	if is_inside_tree() and get_viewport() != null:
		var vsz := get_viewport().get_visible_rect().size
		if vsz.x > 1.0 and vsz.y > 1.0:
			return vsz
	var rsz := get_viewport_rect().size
	if rsz.x > 1.0 and rsz.y > 1.0:
		return rsz
	return Vector2(960.0, 640.0)

func get_player_sprite_screen_center() -> Vector2:
	var vp_sz := _effective_viewport_size()
	if _player_walker == null or not is_instance_valid(_player_walker):
		return vp_sz * 0.5
	var sp := _player_walker.get_player_sprite()
	var sp_sz := Vector2(32.0, 64.0)
	var sp_off := Vector2(0.0, -64.0)
	var sp_pos := Vector2.ZERO
	if sp != null and is_instance_valid(sp):
		if sp.texture != null:
			sp_sz = sp.texture.get_size() * sp.scale
		sp_off = sp.offset
		sp_pos = sp.position
	var world_center := _player_walker.position + sp_pos + sp_off + sp_sz * 0.5
	var cam_pos := _camera.position if _camera != null else (vp_sz * 0.5)
	var cam_zoom := _camera.zoom if _camera != null else Vector2.ONE
	return (world_center - cam_pos) * cam_zoom + vp_sz * 0.5

func _screen_px_to_world_px(screen_px: Vector2) -> Vector2:
	var vp_sz := _effective_viewport_size()
	var cam_pos := _camera.position if _camera != null else (vp_sz * 0.5)
	var cam_zoom := _camera.zoom if _camera != null else Vector2.ONE
	return cam_pos + Vector2(
		(screen_px.x - vp_sz.x * 0.5) / maxf(0.0001, cam_zoom.x),
		(screen_px.y - vp_sz.y * 0.5) / maxf(0.0001, cam_zoom.y)
	)

func _update_darkness_overlay() -> void:
	if _darkness_canvas == null or not is_instance_valid(_darkness_canvas):
		return
	var show_dark := _overlays_visible and is_current_floor_dark()
	_darkness_canvas.visible = show_dark
	if _darkness_rect == null or not is_instance_valid(_darkness_rect):
		return
	var vp_sz := _effective_viewport_size()
	if _darkness_rect.material is ShaderMaterial:
		var sm := _darkness_rect.material as ShaderMaterial
		var has_p := _player_walker != null and is_instance_valid(_player_walker)
		var center_px := get_player_sprite_screen_center() if has_p else (vp_sz * 0.5)
		sm.set_shader_parameter("viewport_size_px", vp_sz)
		sm.set_shader_parameter("glow_center_px", center_px)
		sm.set_shader_parameter("has_player", 1.0 if has_p else 0.0)
		sm.set_shader_parameter("inner_radius_px", DARK_GLOW_INNER_PX)
		sm.set_shader_parameter("outer_radius_px", DARK_GLOW_OUTER_PX)

func _on_player_visual_updated() -> void:
	if _walk_mode and not _screenshot_active and _camera != null and _player_walker != null and is_instance_valid(_player_walker):
		_camera.position = _player_walker.get_camera_target()
	_update_darkness_overlay()

func sample_dark_floor_frame_pixel(screen_px: Vector2) -> Color:
	var dst := _sample_world_px_with_atlas(_screen_px_to_world_px(screen_px), _get_tile_atlas_image())
	if _darkness_canvas != null and is_instance_valid(_darkness_canvas) and _darkness_canvas.visible:
		var vp_sz := _effective_viewport_size()
		var has_p := _player_walker != null and is_instance_valid(_player_walker)
		var center_px := get_player_sprite_screen_center() if has_p else (vp_sz * 0.5)
		dst = _composite_darkness_alpha(dst, evaluate_darkness_alpha_at_px(screen_px, center_px, has_p))
	return _to_color8_opaque(dst)

func render_view_cell_32(cell: Vector2i) -> Image:
	var atlas_img := _get_tile_atlas_image()
	var out := Image.create(TILE_PX, TILE_PX, false, Image.FORMAT_RGBA8)
	var ox := float(cell.x * TILE_PX)
	var oy := float(cell.y * TILE_PX)
	for py in range(TILE_PX):
		for px in range(TILE_PX):
			out.set_pixel(px, py, _sample_world_px_with_atlas(Vector2(ox + float(px) + 0.5, oy + float(py) + 0.5), atlas_img))
	return out

func load_interior(interior_key: String, floor_index: int = 0, cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, force_fallback: bool = false, floor_id: String = "") -> bool:
	var path := InteriorMap.resolve_interior_path(interior_key)
	if path.is_empty():
		push_error("InteriorView: unknown interior '%s'" % interior_key)
		return false
	var doc := InteriorMap.load_json(path)
	if doc.is_empty():
		push_error("InteriorView: failed to parse interior JSON at %s" % path)
		return false
	return load_from_dict(doc, floor_index, cache_dir, force_fallback, floor_id)

func load_from_dict(doc: Dictionary, floor_index: int = 0, cache_dir: String = AssetDB.DEFAULT_CACHE_DIR, force_fallback: bool = false, floor_id: String = "") -> bool:
	var comp := InteriorMap.compile(doc)
	var floors: Array = comp.get("floors", [])
	var resolved_floor := floor_index
	var fid_clean := floor_id.strip_edges()
	var fby: Dictionary = comp.get("floor_by_id", {})
	if not fid_clean.is_empty() and fby.has(fid_clean):
		resolved_floor = int(fby[fid_clean])
	if not bool(comp.get("ok", false)) or resolved_floor < 0 or resolved_floor >= floors.size():
		push_error("InteriorView: invalid floor index %d (floor_id='%s') for interior '%s'" % [resolved_floor, floor_id, str(doc.get("id", ""))])
		return false
	_compiled = comp
	_battle_background = str(doc.get("battle_background", "")).strip_edges()
	_floor_index = resolved_floor
	_cache_dir = cache_dir
	_force_fallback = force_fallback
	_boss_here = {}
	_alpha_stair_notice_shown = false
	_alpha_rolled_this_visit = false
	_alpha_patrol_armed = false
	_open_gates.clear()
	_load_opened_gates()
	_rebuild_scene(cache_dir, force_fallback)
	return true

func _clear_scene() -> void:
	for ch in get_children():
		if ch == _camera and is_instance_valid(_camera):
			continue
		remove_child(ch)
		ch.free()
	_backdrop = null
	_tile_layer = null
	_overlay_tile_layer = null
	_wall_tops_image = null
	_floor_dais_layer = null
	_floor_flat_layer = null
	_ysort_layer = null
	_ceiling_layer = null
	_hud_canvas = null
	_darkness_canvas = null
	_darkness_rect = null
	_tint_rect = null
	_banner = null
	_toast_panel = null
	_dialogue_box = null
	_player_walker = null
	_bag_cache_marker_sprite = null
	_bag_cache_countdown_tag = null
	_bag_cache_countdown_text = ""
	_bag_cache_marker_tile = Vector2i(-1, -1)
	_camp_bed_prompt = null
	_leave_prompt = null
	_repel_prompt = null
	_field_kit_prompt = null
	_pending_field_kit_rubble.clear()
	_rubble_sprites_by_pos.clear()
	_boulder_sprites_by_pos.clear()
	_boulder_orig_positions.clear()
	_active_boulder_push.clear()
	_follower_sprite = null
	_trainer_battle_prompt = null
	_pending_trainer_prompt.clear()
	_camp_bed_speaker_name = ""
	_gate_sprites.clear()
	_item_sprites_by_pos.clear()
	_item_defs_by_pos.clear()
	_npc_entries_by_pos.clear()
	_walk_floor = {}
	_atlas_slice_cache.clear()
	_stamp_sprites.clear()
	_lamp_lights = null
	_veil_sprites.clear()
	_veil_cell_textures.clear()
	_veil_breathe_elapsed = 0.0
	_built_with_veil_lens = false

func _load_stamp_texture(rel_path: String) -> Texture2D:
	if _shared_stamp_tex_cache.has(rel_path):
		return _shared_stamp_tex_cache[rel_path]
	if _stamp_tex_cache.has(rel_path):
		return _stamp_tex_cache[rel_path]
	var abs_p := ProjectSettings.globalize_path("res://assets/original/" + rel_path)
	var bytes := FileAccess.get_file_as_bytes(abs_p)
	if bytes.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img)
	_shared_stamp_tex_cache[rel_path] = tex
	_stamp_tex_cache[rel_path] = tex
	return tex

func _get_npc_texture(role: String, sprite_key: String = "", facing: String = "S", force_fallback: bool = false, cache_dir: String = AssetDB.DEFAULT_CACHE_DIR) -> Texture2D:
	return PeopleSprites.resolve_texture(sprite_key, facing, role, force_fallback, cache_dir)

func _build_tileset(strip_tex: Texture2D, cols: int = InteriorTiles.CLASS_COUNT, rows: int = 1) -> TileSet:
	return InteriorTiles.resolve_tileset(strip_tex, cols, rows)

func _get_atlas_cell_tex(strip_tex: Texture2D, col: int, row: int) -> AtlasTexture:
	var key := "%d:%d" % [col, row]
	if _atlas_slice_cache.has(key):
		return _atlas_slice_cache[key] as AtlasTexture
	var atex := AtlasTexture.new()
	atex.atlas = strip_tex
	atex.region = Rect2(float(col * TILE_PX), float(row * TILE_PX), float(TILE_PX), float(TILE_PX))
	_atlas_slice_cache[key] = atex
	return atex

func _rebuild_scene(cache_dir: String, force_fallback: bool) -> void:
	_clear_scene()
	var floors: Array = _compiled.get("floors", [])
	var fd: Dictionary = floors[_floor_index]
	var w := int(fd["w"])
	var h := int(fd["h"])
	var world_w := float(w * TILE_PX)
	var world_h := float(h * TILE_PX)

	# 1. Pure black void backdrop around room (#000000)
	_backdrop = ColorRect.new()
	_backdrop.name = "VoidBackdrop"
	_backdrop.color = Color8(0, 0, 0, 255)
	_backdrop.position = Vector2(-2048.0, -2048.0)
	_backdrop.size = Vector2(world_w + 4096.0, world_h + 4096.0)
	_backdrop.z_index = -10
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE      # it reaches over the whole screen, and a click belongs to whatever is in front of the room
	add_child(_backdrop)

	# 2. Indoor base TileMapLayer + Layer-1 kit overlay (rugs)
	var bundle := InteriorTiles.resolve_atlas_bundle(cache_dir, force_fallback)
	var strip_tex: Texture2D = bundle["texture"]
	_atlas_source_kind = str(bundle["source"])
	var atlas_cols := int(bundle.get("cols", InteriorTiles.CLASS_COUNT))
	var atlas_rows := int(bundle.get("rows", 1))
	var ts := _build_tileset(strip_tex, atlas_cols, atlas_rows)

	var kit_id := str(fd.get("kit", ""))
	var kits_dict: Dictionary = bundle.get("kits", {})
	var kit_def: Dictionary = kits_dict.get(kit_id, {}) if (not kit_id.is_empty() and kits_dict.has(kit_id)) else {}
	var kit_cells := InteriorTiles.resolve_kit_cells(fd, kit_def)

	_tile_layer = TileMapLayer.new()
	_tile_layer.name = "IndoorTileLayer"
	_tile_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tile_layer.tile_set = ts
	_tile_layer.z_index = 0
	for b_cell in (kit_cells["base"] as Array):
		var bc := b_cell as Dictionary
		_tile_layer.set_cell(bc["pos"] as Vector2i, 0, bc["atlas"] as Vector2i)
	add_child(_tile_layer)

	# the tops of walls that run up and down the screen, drawn whole with their edges
	if WallTops.has_tops(kit_cells["parts"] as PackedByteArray):
		_wall_tops_image = WallTops.draw_tops(w, h, kit_cells["parts"] as PackedByteArray, kit_def, _get_tile_atlas_image(), InteriorTiles.wall_top_spec(kit_id))
	if _wall_tops_image != null:
		var tops := Sprite2D.new()
		tops.name = "WallTops"
		tops.texture = ImageTexture.create_from_image(_wall_tops_image)
		tops.centered = false
		tops.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tops.scale = Vector2(STAMP_SCALE, STAMP_SCALE)
		tops.z_index = 0
		add_child(tops)

	_overlay_tile_layer = TileMapLayer.new()
	_overlay_tile_layer.name = "IndoorOverlayTileLayer"
	_overlay_tile_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_overlay_tile_layer.tile_set = ts
	_overlay_tile_layer.z_index = 1
	for o_cell in (kit_cells["overlay"] as Array):
		var oc := o_cell as Dictionary
		_overlay_tile_layer.set_cell(oc["pos"] as Vector2i, 0, oc["atlas"] as Vector2i)
	add_child(_overlay_tile_layer)

	# 2a. A room drawn whole: one picture as big as the room, over its tiles and under everything that stands in it
	var picture := str(fd.get("picture", ""))
	if not picture.is_empty():
		var pic_tex := _load_stamp_texture(picture)
		if pic_tex != null:
			var pic := Sprite2D.new()
			pic.name = "RoomPicture"
			pic.texture = pic_tex
			pic.centered = false
			pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			pic.scale = Vector2(STAMP_SCALE, STAMP_SCALE)
			pic.z_index = 1
			add_child(pic)

	# 3. Dais underlay, Flat floor/wall layer, Y-sorted upright layer, and Ceiling layer
	_floor_dais_layer = Node2D.new()
	_floor_dais_layer.name = "FloorDaisLayer"
	_floor_dais_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_floor_dais_layer.z_index = 1
	add_child(_floor_dais_layer)

	_floor_flat_layer = Node2D.new()
	_floor_flat_layer.name = "FloorFlatLayer"
	_floor_flat_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_floor_flat_layer.z_index = 2
	add_child(_floor_flat_layer)

	_ysort_layer = Node2D.new()
	_ysort_layer.name = "YSortPropsLayer"
	_ysort_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ysort_layer.y_sort_enabled = true
	_ysort_layer.z_index = 3
	add_child(_ysort_layer)

	_ceiling_layer = Node2D.new()
	_ceiling_layer.name = "CeilingHangLayer"
	_ceiling_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ceiling_layer.z_index = 5
	add_child(_ceiling_layer)

	# 3a. Emerald runtime small furniture & wall fixtures
	var fx_atlas_map: Dictionary = bundle.get("fixtures", {})
	for fx_v in (fd.get("fixtures", []) as Array):
		var fx: Dictionary = fx_v
		var fx_id := str(fx.get("fixture", ""))
		if not fx_atlas_map.has(fx_id):
			continue
		var fx_meta := fx_atlas_map[fx_id] as Dictionary
		var fx_cells: Array = fx_meta.get("cells", [])
		var at: Vector2i = fx["at"]
		var fh := int(fx.get("h", fx_cells.size()))
		var fbase := int(fx.get("base_rows", 1))
		var funderlay := bool(fx_meta.get("underlay", false))
		if funderlay or fbase <= 0:
			var flat_target: Node2D = _floor_dais_layer if funderlay else _floor_flat_layer
			for cy in range(fx_cells.size()):
				var row_arr: Array = fx_cells[cy]
				for cx in range(row_arr.size()):
					var coords: Array = row_arr[cx]
					var fsp := Sprite2D.new()
					fsp.texture = _get_atlas_cell_tex(strip_tex, int(coords[0]), int(coords[1]))
					fsp.centered = false
					fsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					fsp.position = Vector2(float((at.x + cx) * TILE_PX), float((at.y + cy) * TILE_PX))
					flat_target.add_child(fsp)
		else:
			var holder := Node2D.new()
			holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			holder.position = Vector2(float(at.x * TILE_PX), float((at.y + fh) * TILE_PX))
			for cy in range(fx_cells.size()):
				var row_arr: Array = fx_cells[cy]
				for cx in range(row_arr.size()):
					var coords: Array = row_arr[cx]
					var fsp := Sprite2D.new()
					fsp.texture = _get_atlas_cell_tex(strip_tex, int(coords[0]), int(coords[1]))
					fsp.centered = false
					fsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					fsp.position = Vector2(float(cx * TILE_PX), float((cy - fh) * TILE_PX))
					holder.add_child(fsp)
			_ysort_layer.add_child(holder)

	var interior_id := str(_compiled.get("id", ""))
	var floor_id := str(fd.get("floor_id", str(_floor_index)))
	for it_v in (fd.get("items", []) as Array):
		if it_v is Dictionary:
			var it_d: Dictionary = it_v
			var it_at: Variant = InteriorMap._parse_vec2i(it_d.get("at", null))
			if it_at is Vector2i:
				_item_defs_by_pos[it_at as Vector2i] = it_d

	var stamp_overrides: Dictionary = bundle.get("stamp_overrides", {})
	for st_v in (fd["stamps"] as Array):
		var st: Dictionary = st_v
		var sid := int(st["stamp_id"])
		var sid_str := str(sid)
		var at: Vector2i = st["at"]
		var sw := int(st["w"])
		var sh := int(st["h"])
		var sbase := int(st["base_rows"])
		var gate_id := str(st.get("gate_id", ""))

		var sp := Sprite2D.new()
		sp.set_meta("stamp_id", sid)
		sp.centered = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var use_rom_obj := false
		if stamp_overrides.has(sid_str):
			var ov_coords: Array = stamp_overrides[sid_str] as Array
			if ov_coords.size() >= 2:
				sp.texture = _get_atlas_cell_tex(strip_tex, int(ov_coords[0]), int(ov_coords[1]))
				sp.scale = Vector2(1.0, 1.0)
				sp.set_meta("stamp_source", "rom_object")
				use_rom_obj = true
		if not use_rom_obj:
			var rel_p := str(st["path"])
			var tex := _load_stamp_texture(rel_p)
			if tex == null:
				sp.free()
				continue
			sp.texture = tex
			sp.scale = Vector2(STAMP_SCALE, STAMP_SCALE)
			sp.set_meta("stamp_source", "fallback_stamp")

		_stamp_sprites.append({"id": str(st.get("id", "")), "at": at, "sprite": sp})
		if not gate_id.is_empty():
			if not _gate_sprites.has(gate_id):
				_gate_sprites[gate_id] = []
			(_gate_sprites[gate_id] as Array).append(sp)
			if _open_gates.has(gate_id):
				sp.visible = false
		if str(st.get("id", "")) == "int_item_ball" or sid == 110:
			_item_sprites_by_pos[at] = sp
			if _item_defs_by_pos.has(at):
				var ikey := indoor_item_key(interior_id, floor_id, _item_defs_by_pos[at] as Dictionary)
				if not ikey.is_empty() and _collected_item_keys.has(ikey):
					sp.visible = false
		if sid == FieldObstacleService.INDOOR_RUBBLE_STAMP_ID:
			_rubble_sprites_by_pos[at] = sp
			if _open_gates.has(FieldObstacleService.indoor_clear_key(floor_id, at)):
				sp.visible = false
		elif sid == FieldObstacleService.INDOOR_BOULDER_STAMP_ID:
			_boulder_sprites_by_pos[at] = sp
			_boulder_orig_positions.append(at)

		if sid == 120:
			# Ceiling-hung suspended flyer: draw subtle shadow on floor below + sprite overhead
			var shadow := ColorRect.new()
			shadow.color = Color(0.05, 0.06, 0.10, 0.22)
			shadow.position = Vector2(float(at.x * TILE_PX + 24), float((at.y + sh) * TILE_PX - 12))
			shadow.size = Vector2(float(sw * TILE_PX - 48), 16.0)
			_floor_flat_layer.add_child(shadow)
			sp.position = Vector2(float(at.x * TILE_PX), float(at.y * TILE_PX))
			_ceiling_layer.add_child(sp)
		elif sbase <= 0:
			# Flat floor/wall prop (int_warp_pad, int_wind_grate, int_speech_tablet, etc.)
			sp.position = Vector2(float(at.x * TILE_PX), float(at.y * TILE_PX))
			_floor_flat_layer.add_child(sp)
		else:
			# Upright Y-sorted prop sorted by bottom edge
			sp.position = Vector2(float(at.x * TILE_PX), float((at.y + sh) * TILE_PX))
			sp.offset = Vector2(0.0, float(-sh * TILE_PX if use_rom_obj else -sh * 16))
			_ysort_layer.add_child(sp)

	# 4. NPC sprites in Y-sort layer (shared Emerald 16x32 -> 32x64 sprites + fallback)
	var has_veil_lens := ToolService.has_tool(_get_db(), ToolService.TOOL_VEIL_LENS)
	_built_with_veil_lens = has_veil_lens
	for npc_v in (fd["npcs"] as Array):
		var npc: Dictionary = npc_v
		var npc_tool := str(npc.get("tool", "")).strip_edges()
		if not npc_tool.is_empty() and not ToolService.has_tool(_get_db(), npc_tool):
			continue
		var np_at: Variant = InteriorMap._parse_vec2i(npc.get("at", null))
		if np_at is Vector2i:
			var np_pos: Vector2i = np_at
			var ntex := _get_npc_texture(
				str(npc.get("role", "talk")),
				str(npc.get("sprite", "")),
				str(npc.get("facing", "S")),
				force_fallback,
				cache_dir
			)
			var nsp := Sprite2D.new()
			nsp.texture = ntex
			nsp.centered = false
			nsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			nsp.scale = Vector2(1.0, 1.0)
			nsp.position = Vector2(float(np_pos.x * TILE_PX), float((np_pos.y + 1) * TILE_PX))
			nsp.offset = Vector2(0.0, -64.0)
			if npc_tool == ToolService.TOOL_VEIL_LENS:
				nsp.modulate = VEIL_GHOST_MODULATE
			_ysort_layer.add_child(nsp)
			_npc_entries_by_pos[np_pos] = {"sprite": nsp, "npc": npc}
	_spawn_dynamic_npcs(fd, cache_dir, force_fallback)
	if has_veil_lens:
		_build_veil_sprites(fd)

	# 5. Camera centered on floor (kept persistent across floors to prevent F98 camera loss)
	if _camera == null or not is_instance_valid(_camera):
		_camera = Camera2D.new()
		_camera.name = "InteriorCamera"
		_camera.enabled = true
		add_child(_camera)
	_camera.position = Vector2(world_w * 0.5, world_h * 0.5)
	_camera.make_current()

	# 6. Haunted lighting tint, dark-room lantern glow (layer 5), & compact HUD header (layer 10)
	if str(_compiled.get("atmosphere", "normal")) == "haunted":
		_tint_rect = ColorRect.new()
		_tint_rect.name = "HauntedTint"
		_tint_rect.color = Color(0.84, 0.80, 0.95, 1.0)
		var mul_mat := CanvasItemMaterial.new()
		mul_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
		_tint_rect.material = mul_mat
		_tint_rect.position = Vector2.ZERO
		_tint_rect.size = Vector2(world_w, world_h)
		_tint_rect.z_index = 6
		_tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_tint_rect)

	_darkness_canvas = CanvasLayer.new()
	_darkness_canvas.name = "DarknessLayer"
	_darkness_canvas.layer = 5
	_darkness_canvas.visible = _overlays_visible and is_current_floor_dark()
	add_child(_darkness_canvas)

	_darkness_rect = ColorRect.new()
	_darkness_rect.name = "DarknessRect"
	_darkness_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_darkness_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_darkness_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	var d_mat := ShaderMaterial.new()
	d_mat.shader = DarkRoomShader
	_darkness_rect.material = d_mat
	_darkness_canvas.add_child(_darkness_rect)

	if LampLights.has_lights(fd):
		_lamp_lights = LampLights.new()
		_lamp_lights.name = "LampLights"
		add_child(_lamp_lights)
		_lamp_lights.setup(self, fd, LampLights.lit_to_row(fd, _open_gates), not _boss_here.is_empty())
		_lamp_lights.visible = _overlays_visible

	_hud_canvas = CanvasLayer.new()
	_hud_canvas.layer = 10
	_hud_canvas.visible = _overlays_visible
	add_child(_hud_canvas)

	_banner = MapPlate.add_to(_hud_canvas, "InteriorBanner", MapPlate.Hang.LEFT, Vector2(10.0, 6.0), _cache_dir, _force_fallback)
	_banner.most = 940.0
	_banner.text = format_floor_banner_title(str(_compiled.get("title", "")), str(fd.get("label", "")))
	_banner.visible = not _banner.text.is_empty()
	_toast_panel = MapPlate.add_to(_hud_canvas, "InteriorToastPanel", MapPlate.Hang.MIDDLE, Vector2(0.0, -22.0), _cache_dir, _force_fallback)
	_toast_panel.most = 860.0
	_update_darkness_overlay()

static func format_floor_banner_title(title: String, floor_label: String) -> String:
	var t := title.strip_edges()
	var fl := floor_label.strip_edges()
	if t.is_empty():
		return fl
	if fl.is_empty() or fl == t:
		return t
	var cleaned := fl
	for sep in ["  —  ", " — ", " - "]:
		var suffix: String = sep + t
		if cleaned.ends_with(suffix):
			cleaned = cleaned.substr(0, cleaned.length() - suffix.length()).strip_edges()
			break
		var prefix: String = t + sep
		if cleaned.begins_with(prefix):
			cleaned = cleaned.substr(prefix.length()).strip_edges()
			break
	if cleaned.is_empty() or cleaned == t:
		return t
	return "%s — %s" % [t, cleaned]

func show_toast(msg: String, duration: float = 3.5) -> void:
	_last_toast_text = msg
	_toast_timer = maxf(0.5, duration)
	if _toast_panel != null:
		_toast_panel.text = msg
		_toast_panel.visible = not msg.is_empty()

func _load_collected_indoor_items() -> void:
	_collected_item_keys.clear()
	var db = _get_db()
	var interior_id := str(_compiled.get("id", ""))
	if db != null and db.is_open() and db.has_method("get_collected_items_in_area") and not interior_id.is_empty():
		for row_v in db.get_collected_items_in_area(interior_id):
			if row_v is Dictionary:
				_collected_item_keys[str((row_v as Dictionary).get("item_key", ""))] = true

func _load_opened_gates() -> void:
	var db = _get_db()
	var interior_id := str(_compiled.get("id", ""))
	if db != null and db.is_open() and db.has_method("get_opened_gates_in_interior") and not interior_id.is_empty():
		for row_v in db.get_opened_gates_in_interior(interior_id):
			if row_v is Dictionary:
				var gid := str((row_v as Dictionary).get("gate_id", ""))
				if not gid.is_empty():
					_open_gates[gid] = true
	for gid in _open_gates.keys():
		if _gate_sprites.has(gid):
			for gsp in (_gate_sprites[gid] as Array):
				if is_instance_valid(gsp):
					(gsp as Sprite2D).visible = false
	var floors_lg: Array = _compiled.get("floors", [])
	if _floor_index >= 0 and _floor_index < floors_lg.size():
		var fl_lg := str((floors_lg[_floor_index] as Dictionary).get("floor_id", str(_floor_index)))
		for rpos_v in _rubble_sprites_by_pos.keys():
			var rpos: Vector2i = rpos_v
			if _open_gates.has(FieldObstacleService.indoor_clear_key(fl_lg, rpos)) and is_instance_valid(_rubble_sprites_by_pos[rpos]):
				(_rubble_sprites_by_pos[rpos] as Sprite2D).visible = false

func _ensure_camera_current() -> void:
	if _camera != null and is_instance_valid(_camera) and is_inside_tree():
		_camera.make_current()

func _tools_held() -> Array[String]:
	var out: Array[String] = []
	var db = _get_db()
	for tid in ToolService.TOOL_ORDER:
		if ToolService.has_tool(db, tid):
			out.append(tid)
	return out

func _current_walk_floor(fd: Dictionary) -> Dictionary:
	return _walk_floor if not _walk_floor.is_empty() else InteriorCheck.with_tools(fd, _tools_held())

func _rebuild_block_mask() -> void:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size():
		_block_mask = PackedByteArray()
		_walk_floor = {}
		return
	var fd: Dictionary = floors[_floor_index]
	_walk_floor = InteriorCheck.with_tools(fd, _tools_held())
	var w := int(fd["w"])
	var h := int(fd["h"])
	_block_mask = InteriorCheck._build_block_mask(fd, _open_gates, false, true)
	# Collected indoor items clear their int_item_ball stamp tile in _block_mask
	var interior_id := str(_compiled.get("id", ""))
	var floor_id := str(fd.get("floor_id", str(_floor_index)))
	for pos_v in _item_defs_by_pos.keys():
		var pos: Vector2i = pos_v
		var ikey := indoor_item_key(interior_id, floor_id, _item_defs_by_pos[pos] as Dictionary)
		if pos.x >= 0 and pos.x < w and pos.y >= 0 and pos.y < h:
			if not ikey.is_empty() and _collected_item_keys.has(ikey):
				_block_mask[pos.y * w + pos.x] = 0
				if _item_sprites_by_pos.has(pos) and is_instance_valid(_item_sprites_by_pos[pos]):
					(_item_sprites_by_pos[pos] as Sprite2D).visible = false
			else:
				_block_mask[pos.y * w + pos.x] = 1
	for rpos_v in _rubble_sprites_by_pos.keys():
		var rpos: Vector2i = rpos_v
		if rpos.x >= 0 and rpos.x < w and rpos.y >= 0 and rpos.y < h:
			if _open_gates.has(FieldObstacleService.indoor_clear_key(floor_id, rpos)):
				_block_mask[rpos.y * w + rpos.x] = 0
				if is_instance_valid(_rubble_sprites_by_pos[rpos]):
					(_rubble_sprites_by_pos[rpos] as Sprite2D).visible = false
			else:
				_block_mask[rpos.y * w + rpos.x] = 1
	for npc_pos_v in _npc_entries_by_pos.keys():
		var npos: Vector2i = npc_pos_v
		var nent: Dictionary = _npc_entries_by_pos[npc_pos_v] as Dictionary
		var nd: Dictionary = nent.get("npc", {}) as Dictionary
		if bool(_follower.get("active")) and str(nd.get("id", "")) == str(_follower.get("npc_id")):
			continue
		if npos.x >= 0 and npos.x < w and npos.y >= 0 and npos.y < h:
			_block_mask[npos.y * w + npos.x] = 1
	for bop in _boulder_orig_positions:
		if bop.x >= 0 and bop.x < w and bop.y >= 0 and bop.y < h:
			_block_mask[bop.y * w + bop.x] = 0
	for bpos_v in _boulder_sprites_by_pos.keys():
		var bpos: Vector2i = bpos_v
		if bpos.x >= 0 and bpos.x < w and bpos.y >= 0 and bpos.y < h:
			_block_mask[bpos.y * w + bpos.x] = 1

func is_tile_passable_for_walker(x: int, y: int) -> bool:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size():
		return false
	var fd: Dictionary = floors[_floor_index] as Dictionary
	if bool(_follower.get("active")) and InteriorCheck.tool_at(fd, x, y) == ToolService.TOOL_RIVER_OAR:
		return false
	return InteriorCheck._is_tile_passable(_current_walk_floor(fd), _block_mask, x, y)

func _current_game_day() -> int:
	if _world_clock != null and _world_clock.has_method("day_number"):
		return maxi(1, int(_world_clock.day_number()))
	return 1

func mark_indoor_item_collected(pos: Vector2i) -> void:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size() or not _item_defs_by_pos.has(pos):
		return
	var fd: Dictionary = floors[_floor_index]
	var interior_id := str(_compiled.get("id", ""))
	var floor_id := str(fd.get("floor_id", str(_floor_index)))
	var it_d: Dictionary = _item_defs_by_pos[pos]
	var ikey := indoor_item_key(interior_id, floor_id, it_d)
	if ikey.is_empty():
		return
	_collected_item_keys[ikey] = true
	var db = _get_db()
	if db != null and db.is_open() and db.has_method("mark_item_collected"):
		var raw_nm := str(it_d.get("name", "Item"))
		var flag_k := FieldBagService.FLAG_MOVE_SCROLL_533 if (str(it_d.get("id", "")) == "dc_lincoln_b1_sacred" or raw_nm.contains("{move:533}")) else ""
		var iid: int = 0 if not flag_k.is_empty() else FieldBagService.parse_item_token_id(raw_nm)
		FieldBagService.collect_pickup_atomic(db, ikey, interior_id, "indoor", TextTokens.resolve(raw_nm, _cache_dir), iid, flag_k, _cache_dir, _current_game_day())
	if _item_sprites_by_pos.has(pos) and is_instance_valid(_item_sprites_by_pos[pos]):
		(_item_sprites_by_pos[pos] as Sprite2D).visible = false
	_rebuild_block_mask()

func _build_live_masks_with_collected(walked_floors: Array = []) -> Array:
	var floors: Array = walked_floors if not walked_floors.is_empty() else (_compiled.get("floors", []) as Array)
	var interior_id := str(_compiled.get("id", ""))
	var masks: Array = []
	for f_idx in range(floors.size()):
		var fdict: Dictionary = floors[f_idx]
		var fw := int(fdict["w"])
		var fh := int(fdict["h"])
		var lmask := InteriorCheck._build_live_block_mask(fdict, _open_gates)
		var fid := str(fdict.get("floor_id", str(f_idx)))
		for it_v in (fdict.get("items", []) as Array):
			if it_v is Dictionary:
				var it_d: Dictionary = it_v
				var ikey := indoor_item_key(interior_id, fid, it_d)
				if not ikey.is_empty() and _collected_item_keys.has(ikey):
					var it_at: Variant = InteriorMap._parse_vec2i(it_d.get("at", null))
					if it_at is Vector2i:
						var p: Vector2i = it_at
						if p.x >= 0 and p.x < fw and p.y >= 0 and p.y < fh:
							lmask[p.y * fw + p.x] = 0
		for st_v2 in (fdict.get("stamps", []) as Array):
			if st_v2 is Dictionary and int((st_v2 as Dictionary).get("stamp_id", -1)) == FieldObstacleService.INDOOR_RUBBLE_STAMP_ID:
				var r_at: Variant = (st_v2 as Dictionary).get("at", null)
				if r_at is Vector2i:
					var rp: Vector2i = r_at
					if _open_gates.has(FieldObstacleService.indoor_clear_key(fid, rp)) and rp.x >= 0 and rp.x < fw and rp.y >= 0 and rp.y < fh:
						lmask[rp.y * fw + rp.x] = 0
		masks.append(lmask)
	return masks

func _build_link_map() -> Array[Dictionary]:
	var floors: Array = _compiled.get("floors", [])
	var floor_by_id: Dictionary = _compiled.get("floor_by_id", {})
	var link_map: Array[Dictionary] = []
	for f_idx in range(floors.size()):
		var fdict: Dictionary = floors[f_idx]
		var ldict: Dictionary = {}
		for tr_list_key in ["stairs", "warps"]:
			for tr_v in (fdict.get(tr_list_key, []) as Array):
				if not (tr_v is Dictionary):
					continue
				var tr: Dictionary = tr_v
				var at_v: Variant = InteriorMap._parse_vec2i(tr.get("at", null))
				var to_v: Variant = InteriorMap._parse_vec2i(tr.get("to", null))
				var to_fid := str(tr.get("to_floor", ""))
				if at_v is Vector2i and to_v is Vector2i and floor_by_id.has(to_fid):
					var tf_idx := int(floor_by_id[to_fid])
					if not ldict.has(at_v):
						ldict[at_v] = []
					(ldict[at_v] as Array).append({"floor": tf_idx, "pos": to_v as Vector2i})
		link_map.append(ldict)
	return link_map

static func _find_exit_warp_at(fd: Dictionary, tile: Vector2i) -> Dictionary:
	for wv in (fd.get("warps", []) as Array):
		if wv is Dictionary and bool((wv as Dictionary).get("exit_interior", false)):
			var wat: Variant = InteriorMap._parse_vec2i((wv as Dictionary).get("at", null))
			if wat is Vector2i and (wat as Vector2i) == tile:
				return wv as Dictionary
	return {}

static func _first_exit_warp_pos(fd: Dictionary) -> Vector2i:
	for wv in (fd.get("warps", []) as Array):
		if wv is Dictionary and bool((wv as Dictionary).get("exit_interior", false)):
			var wat: Variant = InteriorMap._parse_vec2i((wv as Dictionary).get("at", null))
			if wat is Vector2i:
				return wat as Vector2i
	return Vector2i(-1, -1)

func enable_walking(spawn_tile: Vector2i = Vector2i(-1, -1), facing_str: String = "N", return_info: Dictionary = {}, clock_override = null, db_override = null) -> bool:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size():
		return false
	_db_override = db_override
	_return_info = return_info.duplicate(true)
	_walk_mode = true
	_zoom_step = 2.0 # Emerald 15x10 screen at 960x640 (Decision 79 / F81)
	if ToolService.has_tool(_get_db(), ToolService.TOOL_VEIL_LENS) != _built_with_veil_lens:
		_rebuild_scene(_cache_dir, _force_fallback)

	var db = _get_db()
	if clock_override != null:
		_world_clock = clock_override
		_world_clock.set_running(true)
	else:
		_world_clock = WorldClock.new()
		_world_clock.load_from_db(db)
		_world_clock.set_running(true)

	_load_collected_indoor_items()
	_open_gates.clear()
	if not _screenshot_active:
		var bg_db = _get_db()
		if bg_db != null and bg_db.is_open():
			FieldBagService.backgrant_collected_pickups_if_needed(bg_db, _cache_dir, _current_game_day())
	_load_opened_gates()
	refresh_dynamic_npcs()
	_rebuild_block_mask()

	var fd: Dictionary = floors[_floor_index]
	var target_pos := spawn_tile
	var resolved_facing := facing_str
	if target_pos.x < 0 or target_pos.y < 0:
		var dms: Array = fd.get("door_mats", [])
		var ew_pos := _first_exit_warp_pos(fd)
		if _floor_index != 0 and ew_pos.x >= 0:
			target_pos = ew_pos
		elif not dms.is_empty():
			target_pos = dms[0] as Vector2i
		elif ew_pos.x >= 0:
			target_pos = ew_pos
		else:
			target_pos = Vector2i(int(fd["w"]) / 2, int(fd["h"]) - 2)
	else:
		var w := int(fd["w"])
		var h := int(fd["h"])
		var tools := _tools_held()
		var walked_floors: Array = []
		for f_v in floors:
			walked_floors.append(InteriorCheck.with_tools(f_v as Dictionary, tools))
		var live_masks := _build_live_masks_with_collected(walked_floors)
		var valid_spawn := InteriorCheck._in_bounds(target_pos.x, target_pos.y, w, h)
		if valid_spawn:
			valid_spawn = InteriorCheck._is_tile_passable(walked_floors[_floor_index] as Dictionary, live_masks[_floor_index] as PackedByteArray, target_pos.x, target_pos.y)
		if valid_spawn:
			var link_map := _build_link_map()
			valid_spawn = InteriorCheck._can_return_to_exit(walked_floors, live_masks, link_map, _floor_index, target_pos)
		if not valid_spawn:
			var orig_floor := _floor_index
			var orig_tile := target_pos
			if _floor_index != 0:
				_floor_index = 0
				_rebuild_scene(_cache_dir, _force_fallback)
				_load_opened_gates()
				_rebuild_block_mask()
			var f0: Dictionary = floors[0]
			var dms0: Array = f0.get("door_mats", [])
			if not dms0.is_empty():
				target_pos = dms0[0] as Vector2i
			else:
				target_pos = Vector2i(int(f0["w"]) / 2, int(f0["h"]) - 2)
			resolved_facing = "N"
			print("RESUME_FIXED interior=%s floor=%d tile=(%d, %d) -> door_mat=(%d, %d)" % [
				str(_compiled.get("id", "")), orig_floor, orig_tile.x, orig_tile.y, target_pos.x, target_pos.y
			])

	_spawn_or_place_walker(target_pos, resolved_facing)
	var cur_fd: Dictionary = floors[_floor_index] as Dictionary
	var resume_on_raft := (
		InteriorCheck.tool_at(cur_fd, target_pos.x, target_pos.y) == ToolService.TOOL_RIVER_OAR
		and ToolService.has_tool(_get_db(), ToolService.TOOL_RIVER_OAR)
	)
	_player_walker.set_on_raft(resume_on_raft)
	reload_repel_from_db()
	sync_bag_cache_state()
	refresh_alpha_patrol_state()
	_roll_alpha_patrol_on_floor_entry()
	if _camera != null:
		_camera.zoom = Vector2(_zoom_step, _zoom_step)
		_camera.position = _player_walker.get_camera_target()
		_camera.make_current()
		call_deferred("_ensure_camera_current")
	_update_darkness_overlay()
	set_process(true)
	persist_indoor_session()
	_maybe_show_boss_stair_notice()
	return true

func _spawn_or_place_walker(tile: Vector2i, facing_str: String) -> void:
	if _player_walker == null or not is_instance_valid(_player_walker):
		_player_walker = PlayerWalker.new()
		_player_walker.name = "PlayerWalker"
		_player_walker.set_force_no_rom(_force_fallback)
		_player_walker.set_step_evaluator(Callable(self, "_evaluate_interior_step"))
		_player_walker.step_completed.connect(_on_interior_step_completed)
		_player_walker.step_blocked.connect(_on_interior_step_blocked)
		_player_walker.door_stepped.connect(_on_interior_door_stepped)
		_player_walker.interact_pressed.connect(_on_interior_interact_pressed)
		_player_walker.auto_run_toggled.connect(_on_interior_auto_run_toggled)
		_player_walker.visual_position_updated.connect(_on_player_visual_updated)
		if _ysort_layer != null:
			_ysort_layer.add_child(_player_walker)
		else:
			add_child(_player_walker)
	else:
		if not _player_walker.step_blocked.is_connected(_on_interior_step_blocked):
			_player_walker.step_blocked.connect(_on_interior_step_blocked)
		if not _player_walker.auto_run_toggled.is_connected(_on_interior_auto_run_toggled):
			_player_walker.auto_run_toggled.connect(_on_interior_auto_run_toggled)
		if not _player_walker.visual_position_updated.is_connected(_on_player_visual_updated):
			_player_walker.visual_position_updated.connect(_on_player_visual_updated)
	var db = _get_db()
	var sidx := 0
	if db != null and db.is_open() and db.has_method("get_player_sprite_index"):
		sidx = int(db.get_player_sprite_index())
	if db != null and db.is_open():
		_player_walker.load_auto_run_from_db(db)
	_player_walker.set_sprite_index(sidx)
	_player_walker.set_force_no_rom(_force_fallback)
	_player_walker.place_at(tile, facing_str)
	_last_walk_tile = tile
	_update_darkness_overlay()

func _on_interior_auto_run_toggled(enabled: bool) -> void:
	var db = _get_db()
	if _player_walker != null and db != null and db.is_open():
		_player_walker.save_auto_run_to_db(db)
	show_toast("Auto-run: ON" if enabled else "Auto-run: OFF")

func switch_floor(new_floor_index: int, spawn_tile: Vector2i, facing_str: String = "S") -> bool:
	var floors: Array = _compiled.get("floors", [])
	if new_floor_index < 0 or new_floor_index >= floors.size():
		return false
	var floor_end_line := ""; var floor_end_spk := ""
	if bool(_follower.get("active")):
		var fend: Dictionary = _follower.call("on_door_or_transition") as Dictionary
		_end_indoor_follower(fend)
		floor_end_line = str(fend.get("line", "")); floor_end_spk = str(fend.get("npc_name", ""))
	_floor_index = new_floor_index
	var saved_zoom := _zoom_step
	var preserved_walker: PlayerWalker = null
	if _walk_mode and _player_walker != null and is_instance_valid(_player_walker):
		preserved_walker = _player_walker
		if preserved_walker.get_parent() != null:
			preserved_walker.get_parent().remove_child(preserved_walker)
		_player_walker = null
	_load_opened_gates()
	_rebuild_scene(_cache_dir, _force_fallback)
	_zoom_step = saved_zoom
	if _walk_mode:
		if preserved_walker != null:
			_player_walker = preserved_walker
			if _ysort_layer != null:
				_ysort_layer.add_child(_player_walker)
			else:
				add_child(_player_walker)
		_rebuild_block_mask()
		_spawn_or_place_walker(spawn_tile, facing_str)
		sync_bag_cache_state()
		refresh_alpha_patrol_state()
		_roll_alpha_patrol_on_floor_entry()
		if _camera != null:
			_camera.zoom = Vector2(_zoom_step, _zoom_step)
			_camera.position = _player_walker.get_camera_target()
			_camera.make_current()
			call_deferred("_ensure_camera_current")
		_update_darkness_overlay()
		set_process(true)
		persist_indoor_session()
		if not floor_end_line.is_empty():
			open_dialogue([floor_end_line], floor_end_spk)
		else:
			_maybe_show_boss_stair_notice()
	floor_changed.emit(_floor_index, spawn_tile)
	return true

func persist_indoor_session() -> void:
	if not _walk_mode or _screenshot_active or _player_walker == null:
		return
	var db = _get_db()
	var interior_id := str(_compiled.get("id", ""))
	if db == null or not db.is_open() or not db.has_method("save_player_session") or interior_id.is_empty():
		return
	var ret_area := str(_return_info.get("return_area_id", str(_compiled.get("area_id", ""))))
	var ret_x := int(_return_info.get("return_x", 0))
	var ret_y := int(_return_info.get("return_y", 0))
	var place_id := get_place_id()
	db.save_player_session({
		"place_id": place_id,
		"area_id": ret_area,
		"tile_x": ret_x,
		"tile_y": ret_y,
		"facing": _player_walker.facing,
		"interior_id": interior_id,
		"interior_floor": _floor_index,
		"interior_x": _player_walker.grid_pos.x,
		"interior_y": _player_walker.grid_pos.y,
		"return_area_id": ret_area,
		"return_x": ret_x,
		"return_y": ret_y,
		"route_origin_area_id": "",
		"active_route_id": "",
		"route_time_accum_milli": 0,
		"route_time_charged_min": 0,
	})
	session_changed.emit(interior_id, _floor_index, _player_walker.grid_pos, _player_walker.facing)

func _evaluate_interior_step(from_tile: Vector2i, dir: Vector2i) -> Dictionary:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size():
		return {"action": "blocked", "reason": "wall", "tile": from_tile + dir}
	var fd: Dictionary = floors[_floor_index]
	var w := int(fd["w"])
	var h := int(fd["h"])
	var tiles: PackedByteArray = fd["tiles"]

	# Stepping South off a door_mat (floor 0) or an exit_interior warp (any floor) exits cleanly
	if dir == Vector2i(0, 1) and from_tile.x >= 0 and from_tile.x < w and from_tile.y >= 0 and from_tile.y < h:
		var exit_warp := _find_exit_warp_at(fd, from_tile)
		var is_f0_mat := (_floor_index == 0 and int(tiles[from_tile.y * w + from_tile.x]) == InteriorTiles.TILE_INT_DOOR_MAT)
		if is_f0_mat or not exit_warp.is_empty():
			return {"action": "door", "exit_interior": true, "exit_warp": exit_warp}

	var to := from_tile + dir
	if _boulder_sprites_by_pos.has(to):
		return {"action": "blocked", "reason": "boulder", "tile": to, "dir": dir}
	var from_oar := (InteriorCheck.tool_at(fd, from_tile.x, from_tile.y) == ToolService.TOOL_RIVER_OAR)
	var to_oar := (InteriorCheck.tool_at(fd, to.x, to.y) == ToolService.TOOL_RIVER_OAR)
	if to_oar and bool(_follower.get("active")):
		return {"action": "blocked", "reason": "wall", "tile": to}
	if InteriorCheck._is_tile_passable(_current_walk_floor(fd), _block_mask, to.x, to.y):
		var step_res := {"action": "step", "to": to}
		if to_oar and not from_oar:
			step_res["raft"] = "on"
		elif to_oar and from_oar:
			step_res["raft"] = "ride"
		elif from_oar and not to_oar:
			step_res["raft"] = "off"
		return step_res
	return {"action": "blocked", "reason": "wall", "tile": to}

func is_boulder_pushing() -> bool:
	return not _active_boulder_push.is_empty()

func can_push_indoor_boulder_to(target: Vector2i) -> bool:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size():
		return false
	var fd: Dictionary = floors[_floor_index]
	var w := int(fd["w"])
	var h := int(fd["h"])
	if not InteriorCheck._in_bounds(target.x, target.y, w, h):
		return false
	if not InteriorCheck._is_tile_passable(fd, _block_mask, target.x, target.y):
		return false
	var tiles: PackedByteArray = fd["tiles"]
	var cls := int(tiles[target.y * w + target.x])
	if cls == InteriorTiles.TILE_INT_DOOR_MAT or InteriorTiles.is_gust_arrow(cls):
		return false
	for tr_key in ["stairs", "warps"]:
		for tr_v in (fd.get(tr_key, []) as Array):
			if tr_v is Dictionary:
				var at_v: Variant = InteriorMap._parse_vec2i((tr_v as Dictionary).get("at", null))
				if at_v is Vector2i and (at_v as Vector2i) == target:
					return false
	if _player_walker != null and _player_walker.grid_pos == target:
		return false
	if bool(_follower.get("active")) and (_follower.get("grid_pos") as Vector2i) == target:
		return false
	if _bag_cache_marker_tile == target:
		return false
	return true

func _on_interior_step_blocked(blocked_tile: Vector2i, info: Dictionary) -> void:
	if str(info.get("reason", "")) != "boulder":
		return
	if not _walk_mode or _player_walker == null or not _active_boulder_push.is_empty():
		return
	if not ToolService.has_tool(_get_db(), ToolService.TOOL_LIFT_GLOVES):
		return
	if not _boulder_sprites_by_pos.has(blocked_tile) or not is_instance_valid(_boulder_sprites_by_pos[blocked_tile]):
		return
	var dir: Vector2i = info.get("dir", blocked_tile - _player_walker.grid_pos)
	if dir == Vector2i.ZERO:
		return
	var target := blocked_tile + dir
	if not can_push_indoor_boulder_to(target):
		return
	var sp: Sprite2D = _boulder_sprites_by_pos[blocked_tile] as Sprite2D
	_boulder_sprites_by_pos.erase(blocked_tile)
	_boulder_sprites_by_pos[target] = sp
	_rebuild_block_mask()
	var from_px := Vector2(float(blocked_tile.x * TILE_PX), float((blocked_tile.y + 1) * TILE_PX))
	var to_px := Vector2(float(target.x * TILE_PX), float((target.y + 1) * TILE_PX))
	sp.position = from_px
	_active_boulder_push = {
		"sprite": sp,
		"from_px": from_px,
		"to_px": to_px,
		"elapsed": 0.0,
		"duration": PlayerWalker.walk_step_duration(),
	}
	_player_walker.cancel_bump()
	_sync_modal_input_lock()

func _advance_boulder_push(delta: float) -> void:
	if _active_boulder_push.is_empty():
		return
	var sp = _active_boulder_push.get("sprite", null)
	if sp == null or not is_instance_valid(sp):
		_active_boulder_push.clear()
		_sync_modal_input_lock()
		return
	var elapsed := float(_active_boulder_push.get("elapsed", 0.0)) + maxf(0.0, delta)
	var dur := maxf(0.0001, float(_active_boulder_push.get("duration", PlayerWalker.walk_step_duration())))
	var from_px: Vector2 = _active_boulder_push.get("from_px", Vector2.ZERO) as Vector2
	var to_px: Vector2 = _active_boulder_push.get("to_px", Vector2.ZERO) as Vector2
	if elapsed + 1e-6 >= dur:
		(sp as Sprite2D).position = Vector2(round(to_px.x), round(to_px.y))
		_active_boulder_push.clear()
		_sync_modal_input_lock()
	else:
		_active_boulder_push["elapsed"] = elapsed
		var p := from_px.lerp(to_px, clampf(elapsed / dur, 0.0, 1.0))
		(sp as Sprite2D).position = Vector2(round(p.x), round(p.y))

func reset_pushed_boulders() -> void:
	_active_boulder_push.clear()
	if _boulder_orig_positions.is_empty():
		_sync_modal_input_lock()
		return
	var sprites: Array[Sprite2D] = []
	for sp_v in _boulder_sprites_by_pos.values():
		if sp_v != null and is_instance_valid(sp_v):
			sprites.append(sp_v as Sprite2D)
	_boulder_sprites_by_pos.clear()
	var cnt := mini(sprites.size(), _boulder_orig_positions.size())
	for i in range(cnt):
		var op := _boulder_orig_positions[i]
		var sp := sprites[i]
		sp.position = Vector2(float(op.x * TILE_PX), float((op.y + 1) * TILE_PX))
		_boulder_sprites_by_pos[op] = sp
	_rebuild_block_mask()
	_sync_modal_input_lock()

func _build_door_exit_return_info(exit_warp: Dictionary = {}) -> Dictionary:
	var ret := _return_info.duplicate(true)
	var et_v: Variant = exit_warp.get("exit_to", null)
	if et_v is Dictionary:
		ret["exit_to"] = (et_v as Dictionary).duplicate(true)
	return ret

func _on_interior_door_stepped(door_info: Dictionary) -> void:
	if bool(door_info.get("exit_interior", false)):
		if _leave_prompt != null and is_instance_valid(_leave_prompt) and _leave_prompt.visible:
			return
		if bool(_follower.get("active")):
			var fend: Dictionary = _follower.call("on_door_or_transition") as Dictionary
			_end_indoor_follower(fend)
			if not str(fend.get("line", "")).is_empty(): open_dialogue([str(fend["line"])], str(fend.get("npc_name", "")))
			return
		if InteriorClearService.is_clearable_interior(get_interior_id()):
			_open_leave_prompt()
			return
		reset_pushed_boulders()
		if _world_clock != null and _world_clock.has_method("save_to_db"):
			_world_clock.save_to_db()
		var exit_warp: Dictionary = door_info.get("exit_warp", {}) if door_info.get("exit_warp") is Dictionary else {}
		exit_requested.emit(_build_door_exit_return_info(exit_warp))

func _on_interior_step_completed(tile: Vector2i, info: Dictionary) -> void:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size():
		return
	var fd: Dictionary = floors[_floor_index]
	var floor_by_id: Dictionary = _compiled.get("floor_by_id", {})
	var w := int(fd["w"])
	var h := int(fd["h"])
	var tiles: PackedByteArray = fd["tiles"]

	# 1. Stairs & warps
	for tr_key in ["stairs", "warps"]:
		for tr_v in (fd.get(tr_key, []) as Array):
			if not (tr_v is Dictionary):
				continue
			var tr: Dictionary = tr_v
			var at_v: Variant = InteriorMap._parse_vec2i(tr.get("at", null))
			if at_v is Vector2i and (at_v as Vector2i) == tile:
				if tr_key == "warps" and bool(tr.get("exit_interior", false)):
					var on_mat_warp := (tile.x >= 0 and tile.x < w and tile.y >= 0 and tile.y < h and int(tiles[tile.y * w + tile.x]) == InteriorTiles.TILE_INT_DOOR_MAT)
					if not on_mat_warp:
						_on_interior_door_stepped({"exit_interior": true, "exit_warp": tr})
						return
					continue
				var to_fid := str(tr.get("to_floor", ""))
				var to_v: Variant = InteriorMap._parse_vec2i(tr.get("to", null))
				if floor_by_id.has(to_fid) and to_v is Vector2i:
					var next_facing := _player_walker.facing if _player_walker != null else "S"
					switch_floor(int(floor_by_id[to_fid]), to_v as Vector2i, next_facing)
					return

	# 2. Gust arrows (Emerald 8 frames/tile = 7.5 tps)
	if not bool(info.get("slide_end", false)) and tile.x >= 0 and tile.x < w and tile.y >= 0 and tile.y < h:
		var cls := int(tiles[tile.y * w + tile.x])
		if InteriorTiles.is_gust_arrow(cls):
			var dest := InteriorCheck._slide_destination(_current_walk_floor(fd), _block_mask, tile)
			var slide_tiles := absi(dest.x - tile.x) + absi(dest.y - tile.y)
			if dest != tile and slide_tiles > 0 and _player_walker != null:
				_player_walker.start_forced_slide(dest, slide_tiles, {"slide_end": true})
				return

	var step_from := _last_walk_tile if _last_walk_tile.x >= 0 else tile
	_last_walk_tile = tile
	if not _screenshot_active:
		_tick_indoor_follower_step(step_from, tile)
	persist_indoor_session()
	if not _screenshot_active:
		FamiliarityService.record_visit_day(_get_db(), get_place_id(), _world_clock.day_number() if _world_clock != null else 1)
	var on_door_mat := (tile.x >= 0 and tile.x < w and tile.y >= 0 and tile.y < h and int(tiles[tile.y * w + tile.x]) == InteriorTiles.TILE_INT_DOOR_MAT) or not _find_exit_warp_at(fd, tile).is_empty()
	var on_oar_water := (InteriorCheck.tool_at(fd, tile.x, tile.y) == ToolService.TOOL_RIVER_OAR)
	if not _screenshot_active and not on_door_mat and not on_oar_water:
		if _try_trigger_alpha_patrol_meeting(fd, tile):
			return
		_evaluate_indoor_step_encounter(tile)

func set_overlays_visible(show: bool) -> void:
	_overlays_visible = show
	if _hud_canvas != null and is_instance_valid(_hud_canvas): _hud_canvas.visible = show
	_update_darkness_overlay()

func set_ui_audio(audio_node: Node) -> void:
	_ui_audio = audio_node
	if _repel_prompt != null and is_instance_valid(_repel_prompt) and _repel_prompt.has_method("set_battle_audio"):
		_repel_prompt.call("set_battle_audio", audio_node)
	if _camp_bed_prompt != null and is_instance_valid(_camp_bed_prompt) and _camp_bed_prompt.has_method("set_battle_audio"):
		_camp_bed_prompt.call("set_battle_audio", audio_node)
	if _leave_prompt != null and is_instance_valid(_leave_prompt) and _leave_prompt.has_method("set_battle_audio"):
		_leave_prompt.call("set_battle_audio", audio_node)
	if _field_kit_prompt != null and is_instance_valid(_field_kit_prompt) and _field_kit_prompt.has_method("set_battle_audio"):
		_field_kit_prompt.call("set_battle_audio", audio_node)

func set_alpha_roll_rng_for_test(rng_override: RandomNumberGenerator) -> void:
	_alpha_roll_rng = rng_override

func _resolve_patrol_encounter_zone() -> String:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index >= 0 and _floor_index < floors.size():
		var cur_z := str((floors[_floor_index] as Dictionary).get("encounter_zone", "")).strip_edges()
		if not cur_z.is_empty():
			return cur_z
	for f_v in floors:
		var fd: Dictionary = f_v as Dictionary
		if not (fd.get("patrol_at", []) as Array).is_empty():
			var pz := str(fd.get("encounter_zone", "")).strip_edges()
			if not pz.is_empty():
				return pz
	return ""

func _maybe_show_boss_stair_notice() -> void:
	if _screenshot_active or _boss_here.is_empty() or _alpha_stair_notice_shown:
		return
	var kind := str(_boss_here.get("kind", ""))
	var floors: Array = _compiled.get("floors", [])
	var fd: Dictionary = floors[_floor_index] if (_floor_index >= 0 and _floor_index < floors.size()) else {}
	var has_patrol_here := not (fd.get("patrol_at", []) as Array).is_empty()
	if kind == "patrol" or (kind == "den" and has_patrol_here):
		var notice := BattleTextRef.alpha_line("alpha_stair_notice", int(_boss_here.get("dex", 0)), _boss_here.get("lines", {}) as Dictionary)
		if not notice.is_empty():
			_alpha_stair_notice_shown = true
			open_dialogue([notice])

func refresh_alpha_patrol_state() -> Dictionary:
	var db = _get_db()
	var iid := get_interior_id()
	var patrol := AlphaPatrolRef.today(db, _world_clock)
	_boss_here = {}
	if AlphaPatrolRef.is_line_patrolled(patrol, iid):
		_boss_here = {
			"kind": "patrol",
			"den_id": "",
			"dex": int(patrol.get("dex", 0)),
			"lines": AlphaPatrolRef.lines(),
			"zone": _resolve_patrol_encounter_zone(),
			"battle_background": _battle_background,
			"chance": AlphaPatrolRef.meet_chance(),
			"patrol": patrol,
		}
	else:
		var den := AlphaDensRef.for_interior(iid)
		if not den.is_empty():
			var den_today := AlphaDensRef.today(db, _world_clock, den)
			if not den_today.is_empty() and bool(den_today.get("active", false)):
				var dl_v: Variant = den.get("lines", {})
				var dl: Dictionary = (dl_v as Dictionary).duplicate() if dl_v is Dictionary else {}
				_boss_here = {
					"kind": "den",
					"den_id": str(den.get("id", "")).strip_edges(),
					"dex": int(den_today.get("dex", 0)),
					"lines": dl,
					"zone": str(den.get("zone", "")).strip_edges(),
					"battle_background": str(den.get("battle_background", _battle_background)).strip_edges(),
					"chance": 1.0,
					"patrol": den_today,
				}
	if _boss_here.is_empty():
		_alpha_patrol_armed = false
	_update_darkness_overlay()
	return patrol

func _roll_alpha_patrol_on_floor_entry() -> void:
	var floors: Array = _compiled.get("floors", [])
	var fd: Dictionary = floors[_floor_index] if (_floor_index >= 0 and _floor_index < floors.size()) else {}
	var patrol_tiles: Array = fd.get("patrol_at", []) as Array
	if patrol_tiles.is_empty():
		_alpha_rolled_this_visit = false
		_alpha_patrol_armed = false
		return
	if _screenshot_active or _boss_here.is_empty() or _alpha_rolled_this_visit:
		return
	_alpha_rolled_this_visit = true
	var chance := float(_boss_here.get("chance", 0.0))
	if chance >= 1.0:
		_alpha_patrol_armed = true
		return
	var rng := _alpha_roll_rng
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	if rng.randf() < chance:
		_alpha_patrol_armed = true

func _try_trigger_alpha_patrol_meeting(fd: Dictionary, tile: Vector2i) -> bool:
	if _boss_here.is_empty() or not _alpha_patrol_armed:
		return false
	if InteriorCheck.tool_at(fd, tile.x, tile.y) == ToolService.TOOL_RIVER_OAR:
		return false
	var patrol_tiles: Array = fd.get("patrol_at", []) as Array
	if not patrol_tiles.has(tile):
		return false
	var db = _get_db()
	if db == null or not db.is_open():
		return false
	refresh_alpha_patrol_state()
	if _boss_here.is_empty():
		_alpha_patrol_armed = false
		return false
	var party: Array = db.get_party()
	if party.is_empty() or PcBoxService.count_able_in_party(party) <= 0:
		return false
	_alpha_patrol_armed = false
	var boss_snap: Dictionary = _boss_here.duplicate(true)
	var boss_patrol: Dictionary = boss_snap.get("patrol", {}) as Dictionary
	var alpha_inst := AlphaPatrolRef.build_alpha_instance(db, boss_patrol, _cache_dir, _encounter_species_lookup, _encounter_move_lookup)
	if alpha_inst == null:
		return false
	var alpha_dex := int(boss_snap.get("dex", 0))
	var b_kind := str(boss_snap.get("kind", ""))
	var b_den_id := str(boss_snap.get("den_id", ""))
	var b_zone := str(boss_snap.get("zone", "")).strip_edges()
	var b_bg := str(boss_snap.get("battle_background", "")).strip_edges()
	var b_lines: Dictionary = (boss_snap.get("lines", {}) as Dictionary).duplicate()
	var interior_id := get_interior_id()
	var parent_aid := str(_compiled.get("area_id", "")).strip_edges()
	if parent_aid.is_empty():
		parent_aid = str(_return_info.get("return_area_id", "")).strip_edges()
	var place_id := get_place_id()
	var time_band := _world_clock.time_band() if _world_clock != null else "day"
	var door_g := _resolve_parent_door_global_tile(parent_aid)
	var caught_cat := b_zone if not b_zone.is_empty() else (("den:" + b_den_id) if not b_den_id.is_empty() else "interior")
	var e_opts := {
		"alpha": true,
		"encounter_zone": b_zone,
		"zone": b_zone,
		"place_field_id": b_zone,
		"battle_background": b_bg,
		"alpha_lines": b_lines,
		"catch_context": {"catch_rate": AlphaPatrolRef.catch_rate(), "is_dark_place": is_current_floor_underground()},
		"in_distortion_field": false,
		"is_night": time_band == "night",
		"is_haunted_interior": false,
		"is_water_encounter": false,
		"is_fishing": false,
		"cache_dir": _cache_dir,
	}
	var payload := {
		"source": "interior", "place_id": place_id, "wild_instance": alpha_inst,
		"is_alpha_patrol": (b_kind == "patrol"), "alpha_den_id": b_den_id, "alpha_dex": alpha_dex,
		"alpha_lines": b_lines, "battle_background": b_bg,
		"engine_opts": e_opts,
		"commit_ctx": {"battle_background": b_bg, "caught_area_id": interior_id, "caught_cell_x": door_g.x, "caught_cell_y": door_g.y, "caught_category": caught_cat, "caught_game_day": _world_clock.day_number() if _world_clock != null else 1},
		"transition_opts": {"zone": b_zone, "enemy_level": int(alpha_inst.get("level")), "player_level": EmeraldYesNoPrompt.first_able_level(party), "is_water": false, "is_cave": true, "is_flash": false, "cache_dir": _cache_dir, "no_rom": _force_fallback},
		"deferred_repel_expiry": {}, "street_key": "", "species_lookup": _encounter_species_lookup, "move_lookup": _encounter_move_lookup, "no_rom": _force_fallback,
		"return_snapshot": {"source": "interior", "area_id": parent_aid, "local_tile": tile, "global_tile": tile, "interior_id": interior_id, "floor_index": _floor_index, "floor_id": get_current_floor_id(), "facing": _player_walker.facing if _player_walker != null else "S", "clock_minutes": _world_clock.game_epoch_minutes if _world_clock != null else 0},
	}
	var meet_line := BattleTextRef.alpha_line("alpha_meet", alpha_dex, b_lines)
	var dlg := open_dialogue([meet_line])
	if dlg != null and dlg.has_signal("closed"):
		dlg.closed.connect(func(): wild_encounter_triggered.emit(payload), CONNECT_ONE_SHOT)
	else:
		wild_encounter_triggered.emit(payload)
	return true

func set_encounter_rng_for_test(rng: RandomNumberGenerator, species_lookup: Callable = Callable(), move_lookup: Callable = Callable()) -> void:
	_encounter_rng = rng; _encounter_species_lookup = species_lookup; _encounter_move_lookup = move_lookup

func get_last_step_encounter_result() -> Dictionary: return _last_step_encounter_result.duplicate(false)
func get_repel_service() -> RepelService: return _repel

func reload_repel_from_db() -> void: EmeraldYesNoPrompt.sync_repel_from_db(_get_db(), _repel)
func persist_repel_state() -> void: EmeraldYesNoPrompt.save_repel_to_db(_get_db(), _repel)

func _sync_modal_input_lock() -> void:
	if _player_walker == null: return
	var modal_open := (_dialogue_box != null and is_instance_valid(_dialogue_box) and _dialogue_box.visible) \
		or (_repel_prompt != null and is_instance_valid(_repel_prompt) and _repel_prompt.visible) \
		or (_camp_bed_prompt != null and is_instance_valid(_camp_bed_prompt) and _camp_bed_prompt.visible) \
		or (_leave_prompt != null and is_instance_valid(_leave_prompt) and _leave_prompt.visible) \
		or (_field_kit_prompt != null and is_instance_valid(_field_kit_prompt) and _field_kit_prompt.visible) \
		or (_trainer_battle_prompt != null and is_instance_valid(_trainer_battle_prompt) and _trainer_battle_prompt.visible) \
		or not _active_boulder_push.is_empty()
	_player_walker.input_enabled = _walk_mode and not modal_open

func get_field_kit_prompt() -> Control:
	if _field_kit_prompt == null or not is_instance_valid(_field_kit_prompt):
		_field_kit_prompt = EmeraldYesNoPrompt.new(); _field_kit_prompt.name = "FieldKitYesNoPrompt"
		(_hud_canvas if _hud_canvas != null else self).add_child(_field_kit_prompt)
		_field_kit_prompt.set_battle_ui_cache(_cache_dir, _force_fallback)
		if _ui_audio != null and is_instance_valid(_ui_audio): _field_kit_prompt.set_battle_audio(_ui_audio)
		_field_kit_prompt.decided.connect(_on_field_kit_prompt_decided); _field_kit_prompt.closed.connect(_sync_modal_input_lock)
	return _field_kit_prompt

func _on_field_kit_prompt_decided(accepted: bool) -> void:
	var pending := _pending_field_kit_rubble; _pending_field_kit_rubble = {}
	if accepted and not pending.is_empty():
		var iid := str(pending.get("interior_id", "")); var fid := str(pending.get("floor_id", ""))
		var rpos: Vector2i = pending.get("pos", Vector2i(-1, -1))
		var res := FieldObstacleService.clear_indoor_rubble(_get_db(), iid, fid, rpos, int(pending.get("stamp_id", FieldObstacleService.INDOOR_RUBBLE_STAMP_ID)))
		if bool(res.get("ok", false)):
			var gid := str(res.get("gate_id", ""))
			if not gid.is_empty(): _open_gates[gid] = true
			if _rubble_sprites_by_pos.has(rpos) and is_instance_valid(_rubble_sprites_by_pos[rpos]):
				(_rubble_sprites_by_pos[rpos] as Sprite2D).visible = false
			_rebuild_block_mask()
	_sync_modal_input_lock()

static func format_leave_prompt_line(data: Dictionary) -> String:
	var mins := maxi(0, int(data.get("minutes_to_camp", 0)))
	var camp_part := ("%d min away by bicycle" % mins) if bool(data.get("has_bicycle", false)) else ("%d min away" % mins)
	var dl := maxi(0, int(data.get("daylight_minutes_left", 0)))
	var hp_pct := clampi(int(round(float(data.get("party_avg_hp_pct", 0)))), 0, 100)
	if dl >= 60:
		return "Leave? Camp is %s, with %d h %d min of daylight left. Party HP: %d%%." % [camp_part, int(dl / 60), dl % 60, hp_pct]
	if dl > 0:
		return "Leave? Camp is %s, with %d min of daylight left. Party HP: %d%%." % [camp_part, dl, hp_pct]
	return "Leave? Camp is %s, and it's dark out. Party HP: %d%%." % [camp_part, hp_pct]

func get_leave_prompt_data() -> Dictionary:
	return InteriorClearService.compute_leave_prompt_data(_get_db(), str(_compiled.get("id", "")), _world_clock, str(_compiled.get("area_id", _return_info.get("return_area_id", ""))), get_place_id(), _cache_dir, _encounter_species_lookup)

func get_leave_prompt() -> Control:
	if _leave_prompt == null or not is_instance_valid(_leave_prompt):
		_leave_prompt = EmeraldYesNoPrompt.new(); _leave_prompt.name = "LeaveYesNoPrompt"
		(_hud_canvas if _hud_canvas != null else self).add_child(_leave_prompt)
		_leave_prompt.set_battle_ui_cache(_cache_dir, _force_fallback)
		if _ui_audio != null and is_instance_valid(_ui_audio): _leave_prompt.set_battle_audio(_ui_audio)
		_leave_prompt.decided.connect(_on_leave_prompt_decided); _leave_prompt.closed.connect(_sync_modal_input_lock)
	return _leave_prompt

func _open_leave_prompt() -> void:
	var pr := get_leave_prompt()
	pr.call("set_battle_ui_cache", _cache_dir, _force_fallback)
	pr.call("open_prompt", format_leave_prompt_line(get_leave_prompt_data()), true)
	_sync_modal_input_lock()

func _on_leave_prompt_decided(accepted: bool) -> void:
	if accepted:
		reset_pushed_boulders()
		exit_requested.emit(_return_info.duplicate(true))
		return
	_sync_modal_input_lock()

func get_repel_prompt() -> Control:
	if _repel_prompt == null or not is_instance_valid(_repel_prompt):
		_repel_prompt = EmeraldYesNoPrompt.new(); _repel_prompt.name = "RepelYesNoPrompt"
		(_hud_canvas if _hud_canvas != null else self).add_child(_repel_prompt)
		_repel_prompt.set_battle_ui_cache(_cache_dir, _force_fallback)
		if _ui_audio != null and is_instance_valid(_ui_audio): _repel_prompt.set_battle_audio(_ui_audio)
		_repel_prompt.decided.connect(_on_repel_prompt_decided); _repel_prompt.closed.connect(_sync_modal_input_lock)
	return _repel_prompt

func show_repel_expiry_prompt(expiry_info: Dictionary) -> Control:
	if not bool(expiry_info.get("expired", false)): return null
	var reuse_id := int(expiry_info.get("reuse_item_id", 0))
	if bool(expiry_info.get("prompt_reuse", false)) and reuse_id > 0 and int(EmeraldYesNoPrompt.load_bag_counts(_get_db()).get(reuse_id, 0)) > 0:
		_pending_repel_reuse_item_id = reuse_id; var pr := get_repel_prompt()
		pr.call("set_battle_ui_cache", _cache_dir, _force_fallback)
		pr.call("open_prompt", "Repel's effect wore off! Use another {item:%d}?" % reuse_id, true)
		_sync_modal_input_lock(); return pr
	_pending_repel_reuse_item_id = 0; return open_dialogue(["Repel's effect wore off."])

func _on_repel_prompt_decided(accepted: bool) -> void:
	var reuse_id := _pending_repel_reuse_item_id; _pending_repel_reuse_item_id = 0
	if accepted:
		var msg := EmeraldYesNoPrompt.apply_repel_reuse(_get_db(), _repel, reuse_id, _ui_audio, _cache_dir)
		if not msg.is_empty(): show_toast(msg)
	_sync_modal_input_lock()

func _resolve_parent_door_global_tile(parent_aid: String) -> Vector2i:
	if _return_info.has("return_global_x") and _return_info.has("return_global_y"):
		return Vector2i(int(_return_info["return_global_x"]), int(_return_info["return_global_y"]))
	var rx := int(_return_info.get("return_x", 0)); var ry := int(_return_info.get("return_y", 0))
	var adict := Neighbourhoods.area(parent_aid)
	if not adict.is_empty():
		var orig := Neighbourhoods.block_origin(adict); var cells_v: Variant = adict.get("cells", [1, 1])
		var rows := maxi(1, int((cells_v as Array)[1])) if (cells_v is Array and (cells_v as Array).size() >= 2) else 1
		return Vector2i(orig.x * 32 + rx, (-(orig.y + rows - 1) - 1) * 32 + ry)
	return Vector2i(rx, ry)

func _evaluate_indoor_step_encounter(tile: Vector2i) -> void:
	var db = _get_db()
	if db == null or not db.is_open(): _last_step_encounter_result = {}; return
	var floors: Array = _compiled.get("floors", [])
	var fd: Dictionary = floors[_floor_index] if (_floor_index >= 0 and _floor_index < floors.size()) else {}
	if InteriorCheck.tool_at(fd, tile.x, tile.y) == ToolService.TOOL_RIVER_OAR:
		_last_step_encounter_result = {"triggered": false, "repelled": false}
		return
	var is_haunted := str(_compiled.get("atmosphere", "normal")).strip_edges().to_lower() == "haunted"
	var enc_zone := str(fd.get("encounter_zone", "")).strip_edges().to_lower()
	var has_encounters := is_haunted or not enc_zone.is_empty()
	var bag := EmeraldYesNoPrompt.load_bag_counts(db); var party: Array = db.get_party()
	if not has_encounters or party.is_empty() or PcBoxService.count_able_in_party(party) <= 0:
		if _repel.is_active():
			var tick := _repel.on_step(bag); persist_repel_state()
			_last_step_encounter_result = {"triggered": false, "repelled": false, "in_haunted_interior": is_haunted, "repel_steps_remaining": int(tick["steps_remaining"]), "repel_expired": bool(tick["expired"]), "prompt_reuse": bool(tick["prompt_reuse"]), "reuse_item_id": int(tick["reuse_item_id"]), "defer_repel_expiry": false}
			if bool(tick["expired"]): show_repel_expiry_prompt(tick)
		else:
			_last_step_encounter_result = {"triggered": false, "repelled": false, "in_haunted_interior": is_haunted}
		return
	var interior_id := str(_compiled.get("id", ""))
	var parent_aid := str(_compiled.get("area_id", "")).strip_edges()
	if parent_aid.is_empty():
		parent_aid = str(_return_info.get("return_area_id", "")).strip_edges()
	var effective_zone := ""
	var tile_cls := TileSynth2.TILE_GRASS
	if is_haunted:
		var parent_dict := Neighbourhoods.area(parent_aid)
		effective_zone = str(parent_dict.get("haunt_site", "")).strip_edges().to_lower()
		if effective_zone.is_empty(): effective_zone = "ruins"
	else:
		effective_zone = enc_zone
		tile_cls = TileSynth2.TILE_TALL_GRASS
	var place_id := get_place_id()
	if place_id.is_empty():
		_last_step_encounter_result = {"triggered": false, "repelled": false, "in_haunted_interior": is_haunted}
		return
	var starter_pid := str(db.get_db_meta("starter_place", place_id)).strip_edges()
	if starter_pid.is_empty(): starter_pid = place_id
	var time_band := _world_clock.time_band() if _world_clock != null else "day"
	var step_ctx: Dictionary = {
		"tile_class": tile_cls, "in_haunted_interior": is_haunted, "in_home_porch": false, "intrusion_active": false,
		"area_id": parent_aid, "starter_place_id": starter_pid, "zone": effective_zone, "trainer_level": LevelRule.trainer_level_for_db(db),
		"biome": CellClassifier.place_baseline_biome(place_id),
		"region": str(CellClassifier.resolve_region_and_place(0, 0, place_id).get("region", Neighbourhoods.place_region(place_id))),
		"time_band": time_band, "haunt_stage": 0, "familiarity_tier": FamiliarityService.get_tier(db, place_id),
		"in_distortion_field": false, "anchors_held": 0,
		"lead_pokemon": party[0], "cache_dir": _cache_dir,
	}
	if not is_haunted:
		step_ctx["encounter_zone"] = enc_zone
	if _encounter_species_lookup.is_valid(): step_ctx["species_lookup"] = _encounter_species_lookup
	if _encounter_move_lookup.is_valid(): step_ctx["move_lookup"] = _encounter_move_lookup
	var res := _repel.step_with_encounter_roller(step_ctx, bag, _encounter_rng)
	_last_step_encounter_result = res; persist_repel_state()
	var expiry := {"expired": true, "prompt_reuse": bool(res.get("prompt_reuse", false)), "reuse_item_id": int(res.get("reuse_item_id", 0))} if bool(res.get("repel_expired", false)) else {}
	if not bool(res.get("triggered", false)):
		if not expiry.is_empty(): show_repel_expiry_prompt(expiry)
		return
	var wild_inst: Object = res.get("wild_instance", null) as Object
	if wild_inst == null: return
	var door_g := _resolve_parent_door_global_tile(parent_aid)
	var caught_cat := ("haunted_interior:" + effective_zone) if is_haunted else effective_zone
	var e_opts := {"encounter_zone": effective_zone, "zone": effective_zone, "place_field_id": effective_zone, "catch_context": {"is_dark_place": is_current_floor_underground()}, "in_distortion_field": false, "is_night": time_band == "night", "is_haunted_interior": is_haunted, "is_water_encounter": false, "is_fishing": false, "cache_dir": _cache_dir}
	var payload := {
		"source": "interior", "place_id": place_id, "wild_instance": wild_inst,
		"engine_opts": e_opts,
		"commit_ctx": {"caught_area_id": interior_id, "caught_cell_x": door_g.x, "caught_cell_y": door_g.y, "caught_category": caught_cat, "caught_game_day": _world_clock.day_number() if _world_clock != null else 1},
		"transition_opts": {"zone": effective_zone, "enemy_level": int(wild_inst.get("level")), "player_level": EmeraldYesNoPrompt.first_able_level(party), "is_water": false, "is_cave": (effective_zone == "ruins" or is_current_floor_dark() or not _battle_background.is_empty()), "is_flash": false, "cache_dir": _cache_dir, "no_rom": _force_fallback},
		"deferred_repel_expiry": expiry if bool(res.get("defer_repel_expiry", false)) else {},
		"street_key": "", "roll_result": res, "species_lookup": _encounter_species_lookup, "move_lookup": _encounter_move_lookup, "no_rom": _force_fallback,
		"return_snapshot": {"source": "interior", "area_id": parent_aid, "local_tile": tile, "global_tile": tile, "interior_id": interior_id, "floor_index": _floor_index, "floor_id": get_current_floor_id(), "facing": _player_walker.facing if _player_walker != null else "S", "clock_minutes": _world_clock.game_epoch_minutes if _world_clock != null else 0},
	}
	if not _battle_background.is_empty():
		e_opts["battle_background"] = _battle_background
		payload["battle_background"] = _battle_background
	wild_encounter_triggered.emit(payload)

func get_dialogue_box() -> Control:
	if _dialogue_box == null or not is_instance_valid(_dialogue_box):
		var dlg_scene := load("res://scenes/dialogue_box.tscn") as PackedScene
		if dlg_scene == null:
			return null
		_dialogue_box = dlg_scene.instantiate() as Control
		_dialogue_box.name = "DialogueBox"
		if _hud_canvas != null:
			_hud_canvas.add_child(_dialogue_box)
		else:
			add_child(_dialogue_box)
		if _dialogue_box.has_signal("closed"):
			_dialogue_box.connect("closed", Callable(self, "_on_interior_dialogue_closed"))
		if _dialogue_box.has_method("set_battle_ui_cache"):
			_dialogue_box.call("set_battle_ui_cache", _cache_dir, _force_fallback)
	return _dialogue_box

func open_dialogue(lines: Array, speaker: String = "") -> Control:
	var dlg := get_dialogue_box()
	if dlg == null:
		return null
	if dlg.has_method("open_lines"):
		dlg.open_lines(TextTokens.resolve_lines(lines, _cache_dir), TextTokens.resolve(speaker, _cache_dir))
	if _player_walker != null:
		_player_walker.input_enabled = false
	return dlg

func _on_interior_dialogue_closed() -> void:
	_sync_modal_input_lock()

static func _opposite_facing(dir_str: String) -> String:
	match dir_str.strip_edges().to_upper():
		"N":
			return "S"
		"S":
			return "N"
		"E":
			return "W"
		"W":
			return "E"
		_:
			return "S"

static func _indoor_role_line(role: String, npc_name: String) -> String:
	match role.strip_edges().to_lower():
		"warden":
			return "The watch holds here. Keep your bearings when the quiet settles in."
		"scholar":
			return "Every ledger we salvaged tells the same story — people left in the middle of an ordinary afternoon."
		"healer":
			return "Rest when you reach the Waypost camp. Long walks in the Distortion wear a team down."
		"merchant", "shop", "quartermaster":
			return "We trade what the city left behind and keep the lamps trimmed for nightfall."
		_:
			return "Glad to see another traveler indoors. The streets outside stay quiet after dusk."

static func _indoor_stamp_line(stamp_id: int) -> String:
	match stamp_id:
		115: # int_smash_rubble
			return "A cracked rock blocks the path. A strong blow could break it."
		114: # int_push_boulder
			return "A heavy boulder blocks the way. It won't move by hand."
		132: # int_keystone_pedestal
			return "An old keystone rests on the pedestal. It hums faintly."
		122: # int_radio_console
			return "The relay console flickers, still waiting for a signal."
		127: # int_calder_cipher_desk
			return "Coded notes cover the desk. Someone left mid-sentence."
		130: # int_sanctum_dais
			return "Hoofprints are worn deep into the stone dais."
		_:
			return ""

func trigger_interact_for_walker() -> bool:
	if _player_walker == null:
		return false
	return _dispatch_interior_interact(_player_walker.facing_tile(), _player_walker.grid_pos, _player_walker.facing)

func _on_interior_interact_pressed(facing_tile: Vector2i, standing_tile: Vector2i, facing_dir: String) -> void:
	_dispatch_interior_interact(facing_tile, standing_tile, facing_dir)

func _dispatch_interior_interact(facing_tile: Vector2i, standing_tile: Vector2i, facing_dir: String) -> bool:
	var handled := _dispatch_interior_interact_inner(facing_tile, standing_tile, facing_dir)
	if handled and not _screenshot_active:
		FamiliarityService.record_visit_day(_get_db(), get_place_id(), _world_clock.day_number() if _world_clock != null else 1)
	return handled

func _dispatch_interior_interact_inner(facing_tile: Vector2i, standing_tile: Vector2i, facing_dir: String) -> bool:
	if _dialogue_box != null and is_instance_valid(_dialogue_box) and _dialogue_box.visible:
		return false
	if _camp_bed_prompt != null and is_instance_valid(_camp_bed_prompt) and _camp_bed_prompt.visible:
		return false
	if _leave_prompt != null and is_instance_valid(_leave_prompt) and _leave_prompt.visible:
		return false
	if _field_kit_prompt != null and is_instance_valid(_field_kit_prompt) and _field_kit_prompt.visible:
		return false
	if _try_recover_bag_cache_at(facing_tile):
		return true
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size():
		return false
	var fd: Dictionary = floors[_floor_index]

	# 1. Switches. One may need a tool ("tool") checked before "needs", and may say its own words in place of the usual latch line.
	for sw_v in (fd.get("switches", []) as Array):
		if not (sw_v is Dictionary):
			continue
		var sw: Dictionary = sw_v
		if InteriorMap.switch_tiles(sw).has(facing_tile):
			var sw_tool := str(sw.get("tool", "")).strip_edges()
			if not sw_tool.is_empty() and not ToolService.has_tool(_get_db(), sw_tool):
				open_dialogue(sw.get("tool_lines", []) as Array)
				return true
			var needs := str(sw.get("needs", ""))
			if not needs.is_empty() and not _open_gates.has(needs):
				open_dialogue(sw.get("needs_lines", []) as Array)
				return true
			var opens: Array = sw.get("opens", []) if sw.get("opens") is Array else []
			var after_lines: Array = sw.get("after_lines", []) if sw.get("after_lines") is Array else []
			if not after_lines.is_empty() and opens.all(func(g: Variant) -> bool: return _open_gates.has(str(g))):
				open_dialogue(after_lines)
				return true
			var opened_list: Array[String] = []
			var db_sw = _get_db()
			var iid_sw := str(_compiled.get("id", ""))
			var lit_before := LampLights.lit_to_row(fd, _open_gates)
			# The quest hears of the lever before its gates are saved as open: afterwards it would count the step as already done and say nothing (F221).
			var qsw := QuestEngineRef.on_switch_toggled(db_sw, iid_sw, str(sw.get("id", "")), _quest_ctx())
			for gid_v in opens:
				var gid := str(gid_v)
				if gid.is_empty():
					continue
				_open_gates[gid] = true
				opened_list.append(gid)
				if db_sw != null and db_sw.is_open() and db_sw.has_method("mark_gate_opened") and not iid_sw.is_empty():
					db_sw.mark_gate_opened(iid_sw, gid)
				if _gate_sprites.has(gid):
					for gsp in (_gate_sprites[gid] as Array):
						if is_instance_valid(gsp):
							(gsp as Sprite2D).visible = false
			_rebuild_block_mask()
			var lit_now := LampLights.lit_to_row(fd, _open_gates)
			if lit_now > lit_before:
				_update_darkness_overlay()
				if _lamp_lights != null:
					_lamp_lights.light_up(facing_tile, lit_now)
			var own_lines: Array = sw.get("lines", []) if sw.get("lines") is Array else []
			if own_lines.is_empty():
				show_toast("A distant latch clicks open.")
			switch_toggled.emit(str(sw.get("id", "")), opened_list)
			if bool(qsw.get("handled", false)):
				_apply_quest_result(qsw, "", own_lines)
			elif not own_lines.is_empty():
				open_dialogue(own_lines)
			return true

	# 1b. A regional Warden, standing on their own tile once their cities are done (Items 251b and 288; data-driven from wardens.json)
	var warden_here := WardensRef.warden_on_floor(_get_db(), get_interior_id(), get_current_floor_id())
	if not warden_here.is_empty() and _npc_id_at(facing_tile) == str(warden_here.get("id", "")):
		_turn_person_to_player(facing_tile, facing_dir)
		var w_dlg: Dictionary = warden_here.get("dialogue", {}) as Dictionary if warden_here.get("dialogue") is Dictionary else {}
		var is_rm := bool(warden_here.get("is_rematch", false))
		var raw_intro: Variant = w_dlg.get("rematch_intro_lines", []) if is_rm else w_dlg.get("intro_lines", [])
		var intro_lines: Array = raw_intro as Array if raw_intro is Array else []
		var w_name := str(warden_here.get("name", "Warden"))
		if not intro_lines.is_empty():
			var dlg := open_dialogue(intro_lines, w_name)
			if dlg != null and dlg.has_signal("closed"):
				dlg.closed.connect(_open_warden_battle_prompt.bind(warden_here), CONNECT_ONE_SHOT)
			else:
				_open_warden_battle_prompt(warden_here)
		else:
			_open_warden_battle_prompt(warden_here)
		return true

	# 2. Indoor Signs (100 signs across DC interiors)
	for sg_v in (fd.get("signs", []) as Array):
		if not (sg_v is Dictionary):
			continue
		var sg: Dictionary = sg_v
		var sg_at: Variant = InteriorMap._parse_vec2i(sg.get("at", null))
		if sg_at is Vector2i and (sg_at as Vector2i) == facing_tile:
			open_dialogue([str(sg.get("text", ""))])
			return true

	# 3. Indoor NPCs (25 NPCs across DC interiors; turns toward player)
	if _npc_entries_by_pos.has(facing_tile):
		var entry: Dictionary = _npc_entries_by_pos[facing_tile]
		var npc: Dictionary = entry.get("npc", {})
		_turn_person_to_player(facing_tile, facing_dir)
		var nlines: Array = []
		var npc_fk := FieldObstacleService.handle_npc_talk(_get_db(), str(_compiled.get("id", "")), npc, _current_game_day(), get_place_id())
		if bool(npc_fk.get("override", false)):
			nlines = npc_fk.get("lines", []) as Array
		elif npc.get("text") is Array and not (npc.get("text") as Array).is_empty():
			nlines = npc.get("text") as Array
		elif npc.get("lines") is Array and not (npc.get("lines") as Array).is_empty():
			nlines = npc.get("lines") as Array
		var nname := str(npc.get("name", "Resident"))
		if not bool(npc_fk.get("override", false)):
			var qnpc := QuestEngineRef.on_talk_npc(_get_db(), str(npc.get("id", "")), _quest_ctx())
			if bool(qnpc.get("handled", false)):
				if str(_boss_here.get("kind", "")) == "patrol" and qnpc.get("lines") is Array:
					(qnpc["lines"] as Array).append(BattleTextRef.alpha_line("alpha_station_warning", int(_boss_here.get("dex", 0)), _boss_here.get("lines", {}) as Dictionary))
				_apply_quest_result(qnpc, nname)
				return true
		if nlines.is_empty():
			nlines = [_indoor_role_line(str(npc.get("role", "talk")), nname)]
		if not _boss_here.is_empty() and not bool(npc_fk.get("override", false)):
			var b_kind := str(_boss_here.get("kind", ""))
			var b_lines: Dictionary = _boss_here.get("lines", {}) as Dictionary
			var b_dex := int(_boss_here.get("dex", 0))
			if b_kind == "patrol":
				var warn_line := BattleTextRef.alpha_line("alpha_station_warning", b_dex, b_lines)
				var wlines := nlines.duplicate()
				if wlines.size() >= 2:
					wlines[1] = warn_line
				else:
					wlines.append(warn_line)
				nlines = wlines
			elif b_kind == "den" and bool(npc.get("boss_warning", false)):
				var warn_line := BattleTextRef.alpha_line("alpha_warning", b_dex, b_lines)
				if not warn_line.is_empty():
					nlines = [warn_line]
		var dlg := open_dialogue(nlines, nname)
		if bool(npc.get("camp_bed", false)):
			_camp_bed_speaker_name = nname
			if dlg != null and dlg.has_signal("closed"):
				dlg.closed.connect(_open_camp_bed_prompt, CONNECT_ONE_SHOT)
			else:
				_open_camp_bed_prompt()
		return true

	# 4. Indoor Items (50 items across DC interiors; persisted in collected_item & removed immediately)
	if _item_defs_by_pos.has(facing_tile):
		var it_d: Dictionary = _item_defs_by_pos[facing_tile]
		var interior_id := str(_compiled.get("id", ""))
		var floor_id := str(fd.get("floor_id", str(_floor_index)))
		var ikey := indoor_item_key(interior_id, floor_id, it_d)
		if not ikey.is_empty() and not _collected_item_keys.has(ikey):
			mark_indoor_item_collected(facing_tile)
			open_dialogue(["Found %s!" % TextTokens.resolve(str(it_d.get("name", "Item")), _cache_dir)])
			return true

	# 5. Indoor rubble, boulders & goal pieces / capstones (Decision 82 / Item 81 / F102 / Item 164 / Item 188)
	if _boulder_sprites_by_pos.has(facing_tile):
		var b_dir := facing_tile - standing_tile
		open_dialogue([FieldObstacleService.boulder_talk_line(_get_db(), can_push_indoor_boulder_to(facing_tile + b_dir))])
		return true
	var iid_st := str(_compiled.get("id", ""))
	var fid_st := str(fd.get("floor_id", str(_floor_index)))
	var game_day_st := _current_game_day()
	for st_v in (fd.get("stamps", []) as Array):
		if not (st_v is Dictionary):
			continue
		var st: Dictionary = st_v
		var st_at: Variant = st.get("at", null)
		if not (st_at is Vector2i):
			continue
		var sp := st_at as Vector2i
		var sw := maxi(1, int(st.get("w", 1)))
		var sh := maxi(1, int(st.get("h", 1)))
		if facing_tile.x < sp.x or facing_tile.x >= sp.x + sw or facing_tile.y < sp.y or facing_tile.y >= sp.y + sh:
			continue
		var sid := int(st.get("stamp_id", -1))
		if sid == FieldObstacleService.INDOOR_BOULDER_STAMP_ID:
			continue
		if sid == FieldObstacleService.INDOOR_RUBBLE_STAMP_ID:
			var r_eval := FieldObstacleService.evaluate_indoor_stamp_interact(_get_db(), iid_st, fid_st, sp, sid, _open_gates)
			var r_act := str(r_eval.get("action", "none"))
			if r_act == "none":
				continue
			if r_act == "prompt":
				_pending_field_kit_rubble = {"interior_id": iid_st, "floor_id": fid_st, "pos": sp, "stamp_id": sid}
				var fk_pr := get_field_kit_prompt()
				fk_pr.call("set_battle_ui_cache", _cache_dir, _force_fallback)
				fk_pr.call("open_prompt", str(r_eval.get("prompt", FieldObstacleService.PROMPT_USE_FIELD_KIT)), true)
				_sync_modal_input_lock()
				return true
			elif r_act == "dialogue":
				open_dialogue(r_eval.get("lines", []) as Array)
				return true
		var is_capstone := bool(st.get("capstone", false))
		# What stands at the end of a building is that building's own, so its row says the line; the shared ones fit any place (F218).
		var st_line := str(InteriorClearService.get_interior_meta(iid_st).get("inspect_line", "")) if is_capstone else ""
		if st_line.is_empty():
			st_line = _indoor_stamp_line(sid)
		if not st_line.is_empty() or is_capstone:
			var cap_lines: Array[String] = []
			if not st_line.is_empty():
				cap_lines.append(st_line)
			var cap_res := InteriorClearService.on_capstone_inspected(_get_db(), iid_st, fid_st, sid, game_day_st, _open_gates, _compiled)
			var newly_clr := false
			if bool(cap_res.get("recognized", false)) and bool(cap_res.get("gates_open", false)):
				newly_clr = bool(cap_res.get("newly_cleared", false))
				var confirm_ln := str(cap_res.get("confirm_line", "")).strip_edges()
				if newly_clr and not confirm_ln.is_empty():
					cap_lines.append(confirm_ln)
				interior_capstone_activated.emit(iid_st, sid, newly_clr)
			var qcap := QuestEngineRef.on_interior_capstone(_get_db(), iid_st, sid, newly_clr, _quest_ctx())
			if bool(qcap.get("handled", false)):
				_apply_quest_result(qcap, "", cap_lines)
			elif not cap_lines.is_empty():
				open_dialogue(cap_lines)
			return true
	var qspot := QuestEngineRef.on_interact_spot(_get_db(), get_interior_id(), get_current_floor_id(), facing_tile, _quest_ctx())
	if bool(qspot.get("handled", false)):
		_apply_quest_result(qspot)
		return true
	if InteriorCheck.tool_at(fd, facing_tile.x, facing_tile.y) == ToolService.TOOL_RIVER_OAR:
		if not ToolService.has_tool(_get_db(), ToolService.TOOL_RIVER_OAR):
			open_dialogue([ToolService.MSG_WATER_TOO_DEEP])
			return true
		if bool(_follower.get("active")):
			open_dialogue([ToolService.MSG_RAFT_AND_FOLLOWER])
			return true
		return false
	if _is_unseen_wall_at(fd, facing_tile):
		if not ToolService.has_tool(_get_db(), ToolService.TOOL_VEIL_LENS):
			open_dialogue([ToolService.MSG_UNSEEN_WALL])
			return true
		return false
	if _try_recover_bag_cache_at(standing_tile):
		return true
	return false

static func _is_unseen_wall_at(fd: Dictionary, tile: Vector2i) -> bool:
	for uw_v in (fd.get("unseen_walls", []) as Array):
		if uw_v is Rect2i and (uw_v as Rect2i).has_point(tile):
			return true
	return false

func _load_veil_textures() -> Array[Texture2D]:
	if _veil_cell_textures.size() == 2:
		return _veil_cell_textures
	var bytes := FileAccess.get_file_as_bytes(VEIL_TEX_PATH)
	if bytes.is_empty():
		return _veil_cell_textures
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK or img.is_empty() or img.get_width() < 32 or img.get_height() < 16:
		return _veil_cell_textures
	img.convert(Image.FORMAT_RGBA8)
	_veil_cell_textures.clear()
	_veil_cell_textures.append(ImageTexture.create_from_image(img.get_region(Rect2i(0, 0, 16, 16))))
	_veil_cell_textures.append(ImageTexture.create_from_image(img.get_region(Rect2i(16, 0, 16, 16))))
	return _veil_cell_textures

func _veil_breathe_alpha() -> float:
	var phase := fmod(_veil_breathe_elapsed * 60.0, VEIL_BREATHE_FRAMES)
	var wave := 0.5 - 0.5 * cos(TAU * phase / VEIL_BREATHE_FRAMES)
	return lerpf(VEIL_ALPHA_MIN, VEIL_ALPHA_MAX, wave)

func _update_veil_breathe() -> void:
	if _veil_sprites.is_empty():
		return
	var a := _veil_breathe_alpha()
	for sp in _veil_sprites:
		if is_instance_valid(sp):
			sp.modulate = Color(1.0, 1.0, 1.0, a)

func _build_veil_sprites(fd: Dictionary) -> void:
	var cells := _load_veil_textures()
	if cells.size() < 2:
		return
	var a := _veil_breathe_alpha()
	for uw_v in (fd.get("unseen_walls", []) as Array):
		if not (uw_v is Rect2i):
			continue
		var r: Rect2i = uw_v
		for ty in range(r.position.y, r.position.y + r.size.y):
			for tx in range(r.position.x, r.position.x + r.size.x):
				var sp := Sprite2D.new()
				sp.name = "VeilWall_%d_%d" % [tx, ty]
				sp.texture = cells[0]
				sp.centered = false
				sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				sp.scale = Vector2(STAMP_SCALE, STAMP_SCALE)
				sp.position = Vector2(float(tx * TILE_PX), float((ty + 1) * TILE_PX))
				sp.offset = Vector2(0.0, -16.0)
				sp.modulate = Color(1.0, 1.0, 1.0, a)
				sp.set_meta("veil_kind", "wall")
				_ysort_layer.add_child(sp)
				_veil_sprites.append(sp)
	for tt_v in (fd.get("tool_tiles", []) as Array):
		if not (tt_v is Dictionary):
			continue
		var tt: Dictionary = tt_v
		if str(tt.get("tool", "")).strip_edges() != ToolService.TOOL_VEIL_LENS:
			continue
		var r_v: Variant = tt.get("rect", null)
		if not (r_v is Rect2i):
			continue
		var r: Rect2i = r_v
		for ty in range(r.position.y, r.position.y + r.size.y):
			for tx in range(r.position.x, r.position.x + r.size.x):
				var sp := Sprite2D.new()
				sp.name = "VeilDoor_%d_%d" % [tx, ty]
				sp.texture = cells[1]
				sp.centered = false
				sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				sp.scale = Vector2(STAMP_SCALE, STAMP_SCALE)
				sp.position = Vector2(float(tx * TILE_PX), float(ty * TILE_PX))
				sp.modulate = Color(1.0, 1.0, 1.0, a)
				sp.set_meta("veil_kind", "door")
				_floor_flat_layer.add_child(sp)
				_veil_sprites.append(sp)

func get_veil_sprite_counts_for_test() -> Dictionary:
	var walls := 0
	var doors := 0
	for sp in _veil_sprites:
		if not is_instance_valid(sp):
			continue
		var k := str(sp.get_meta("veil_kind", ""))
		if k == "wall" and sp.get_parent() == _ysort_layer:
			walls += 1
		elif k == "door" and sp.get_parent() == _floor_flat_layer:
			doors += 1
	return {"wall": walls, "door": doors}

func get_veil_alpha_for_test() -> float:
	if _veil_sprites.is_empty() or not is_instance_valid(_veil_sprites[0]):
		return 0.0
	return _veil_sprites[0].modulate.a

func _unhandled_input(event: InputEvent) -> void:
	if not _walk_mode or _screenshot_active or _camera == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var cur_idx := WALK_ZOOM_STEPS.size() - 1
			for i in range(WALK_ZOOM_STEPS.size()):
				if is_equal_approx(_zoom_step, float(WALK_ZOOM_STEPS[i])):
					cur_idx = i
					break
			var delta_i := 1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			var next_idx := clampi(cur_idx + delta_i, 0, WALK_ZOOM_STEPS.size() - 1)
			_zoom_step = float(WALK_ZOOM_STEPS[next_idx])
			_camera.zoom = Vector2(_zoom_step, _zoom_step)
			_update_darkness_overlay()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_P or ke.keycode == KEY_J or ke.keycode == KEY_B) and not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed:
			var modal_open := (_dialogue_box != null and is_instance_valid(_dialogue_box) and _dialogue_box.visible) \
				or (_repel_prompt != null and is_instance_valid(_repel_prompt) and _repel_prompt.visible) \
				or (_camp_bed_prompt != null and is_instance_valid(_camp_bed_prompt) and _camp_bed_prompt.visible) \
				or (_leave_prompt != null and is_instance_valid(_leave_prompt) and _leave_prompt.visible) \
				or (_field_kit_prompt != null and is_instance_valid(_field_kit_prompt) and _field_kit_prompt.visible)
			var walker_ok := (_player_walker == null or _player_walker.input_enabled)
			if not modal_open and walker_ok:
				if ke.keycode == KEY_P:
					request_remote_pc_box()
				elif ke.keycode == KEY_J:
					request_journal()
				else:
					request_field_bag()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()

func request_remote_pc_box() -> void:
	remote_pc_requested.emit()
	var main_node := get_parent()
	if main_node != null and main_node.has_method("open_pc_box_overlay"):
		main_node.call("open_pc_box_overlay", self, false, {"cache_dir": _cache_dir, "no_rom": _force_fallback})

func request_journal() -> Node:
	journal_requested.emit()
	var main_node := get_parent()
	var pid := get_place_id()
	if main_node != null and main_node.has_method("open_journal_overlay"):
		return main_node.call("open_journal_overlay", self, pid, {"cache_dir": _cache_dir, "no_rom": _force_fallback}) as Node
	if ResourceLoader.exists("res://ui/journal_screen.gd"):
		var j_scr := load("res://ui/journal_screen.gd") as GDScript
		if j_scr != null:
			return j_scr.call("open_overlay", self, _get_db(), pid, self, {"cache_dir": _cache_dir, "no_rom": _force_fallback}) as Node
	return null

func request_field_bag() -> Node:
	field_bag_requested.emit()
	var main_node := get_parent()
	if main_node != null and main_node.has_method("open_field_bag_overlay"):
		return main_node.call("open_field_bag_overlay", self, {"cache_dir": _cache_dir, "no_rom": _force_fallback}) as Node
	if ResourceLoader.exists("res://ui/field_bag_screen.gd"):
		var b_scr := load("res://ui/field_bag_screen.gd") as GDScript
		if b_scr != null:
			return b_scr.call("open_overlay", self, _get_db(), self, {"cache_dir": _cache_dir, "no_rom": _force_fallback}) as Node
	return null

func setup_screenshot(path: String, zoom_val: float = 1.0, frames: int = 10, interior_view_mode: String = "whole") -> void:
	_screenshot_path = path
	_screenshot_frames_left = maxi(2, frames)
	_screenshot_elapsed_sec = 0.0
	_screenshot_active = true
	var floors: Array = _compiled.get("floors", [])
	var mode := interior_view_mode.strip_edges().to_lower()
	if _banner != null:
		_banner.visible = (mode == "whole" or mode.is_empty())
	if _camera != null and _floor_index >= 0 and _floor_index < floors.size():
		var fd: Dictionary = floors[_floor_index]
		var w := int(fd.get("w", 0))
		var h := int(fd.get("h", 0))
		if mode == "door" and w > 0 and h > 0:
			var door_mats: Array = fd.get("door_mats", [])
			var exit_cx := (float(w) - 1.0) * 0.5
			if not door_mats.is_empty():
				var max_y := -1
				for dm_v in door_mats:
					max_y = maxi(max_y, (dm_v as Vector2i).y)
				var sum_x := 0.0
				var cnt := 0
				for dm_v in door_mats:
					var dm := dm_v as Vector2i
					if dm.y == max_y:
						sum_x += float(dm.x)
						cnt += 1
				if cnt > 0:
					exit_cx = sum_x / float(cnt)
			var x0 := int(floor(exit_cx - 7.0))
			var y0 := h - 9
			_camera.position = Vector2((float(x0) + 7.5) * float(TILE_PX), (float(y0) + 5.0) * float(TILE_PX))
			_camera.zoom = Vector2(zoom_val, zoom_val)
		else:
			_camera.position = Vector2(float(w * TILE_PX) * 0.5, float(h * TILE_PX) * 0.5)
			_camera.zoom = Vector2(zoom_val, zoom_val)
	elif _camera != null:
		_camera.zoom = Vector2(zoom_val, zoom_val)
	_update_darkness_overlay()
	set_process(true)

func _process(delta: float) -> void:
	if _walk_mode and not _screenshot_active:
		_advance_boulder_push(delta)
		if not _veil_sprites.is_empty():
			_veil_breathe_elapsed += maxf(0.0, delta)
			_update_veil_breathe()
		if _camera != null and _player_walker != null:
			_camera.position = _player_walker.get_camera_target()
		_update_darkness_overlay()
		if _world_clock != null:
			_world_clock.tick(delta)
			if _world_clock.day_number() != _last_bag_cache_check_day:
				sync_bag_cache_state()
			if bool(_follower.get("active")):
				var tf_end: Dictionary = _follower.call("check_time_limit", _world_clock.time_band()) as Dictionary
				if bool(tf_end.get("ended", false)):
					_end_indoor_follower(tf_end)
					if not str(tf_end.get("line", "")).is_empty():
						open_dialogue([str(tf_end["line"])], str(tf_end.get("npc_name", "")))
		if _toast_timer > 0.0:
			_toast_timer -= delta
			if _toast_timer <= 0.0 and _toast_panel != null:
				_toast_panel.visible = false
		return
	if not _screenshot_active:
		return
	_screenshot_elapsed_sec += delta
	if _screenshot_elapsed_sec >= screenshot_timeout_sec:
		printerr("[FAIL] interior screenshot timed out after %.1f s" % _screenshot_elapsed_sec)
		get_tree().quit(3)
		return
	if _screenshot_frames_left > 0:
		_screenshot_frames_left -= 1
		return
	_screenshot_active = false
	set_process(false)
	var vp_tex := get_viewport().get_texture()
	if vp_tex == null:
		printerr("[FAIL] viewport texture is null")
		get_tree().quit(1)
		return
	var img := vp_tex.get_image()
	if img == null or img.is_empty():
		printerr("[FAIL] captured interior image is empty")
		get_tree().quit(1)
		return
	var out_dir := _screenshot_path.get_base_dir()
	if not out_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(out_dir)
	var err := img.save_png(_screenshot_path)
	if err != OK:
		printerr("[FAIL] failed to save interior screenshot to %s (err=%d)" % [_screenshot_path, err])
		get_tree().quit(1)
		return
	var fsize := get_floor_size()
	print("INTERIOR_ID=%s FLOOR_INDEX=%d FLOOR_TILES=%dx%d ATLAS=%s" % [
		str(_compiled.get("id", "")),
		_floor_index,
		fsize.x,
		fsize.y,
		_atlas_source_kind,
	])
	print("SCREENSHOT_SAVED " + _screenshot_path)
	get_tree().quit(0)


static func bag_cache_days_left(cache: Dictionary, current_game_day: int) -> int:
	var decay_days := ExpeditionRecovery.get_bag_cache_decay_days()
	var dropped_day := int(cache.get("dropped_game_day", current_game_day))
	return maxi(1, decay_days - maxi(0, current_game_day - dropped_day))

static func format_bag_cache_countdown(days_left: int) -> String:
	var d := maxi(1, days_left)
	return "1 DAY" if d == 1 else ("%d DAYS" % d)

static func _build_bag_cache_countdown_tag_texture(label: String, cache_dir: String, no_rom: bool) -> ImageTexture:
	var t_img := EmeraldFont.render_text_image(label, BAG_TAG_INK, BAG_TAG_SHADOW, "small", 0, 0, HORIZONTAL_ALIGNMENT_LEFT, cache_dir, no_rom)
	var u := t_img.get_used_rect()
	if u.size.x <= 0 or u.size.y <= 0:
		u = Rect2i(0, 0, maxi(1, t_img.get_width()), maxi(1, t_img.get_height()))
	var bw := u.size.x + 10
	var bh := u.size.y + 8
	var box := Image.create(bw, bh, false, Image.FORMAT_RGBA8)
	box.fill(BAG_TAG_EDGE)
	box.fill_rect(Rect2i(1, 1, bw - 2, bh - 2), BAG_TAG_FILL)
	box.blend_rect(t_img, u, Vector2i(5, 4))
	return ImageTexture.create_from_image(box)

func _attach_bag_cache_countdown_tag(marker: Sprite2D, cache: Dictionary, cur_day: int) -> void:
	if marker == null or not is_instance_valid(marker):
		_bag_cache_countdown_tag = null; _bag_cache_countdown_text = ""; return
	var label := format_bag_cache_countdown(bag_cache_days_left(cache, cur_day))
	_bag_cache_countdown_text = label
	var tag := Sprite2D.new(); tag.name = "BagCacheCountdownTag"; tag.centered = false
	tag.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; tag.z_as_relative = false; tag.z_index = 20
	var tex := _build_bag_cache_countdown_tag_texture(label, _cache_dir, _force_fallback)
	tag.texture = tex
	var bw := float(tex.get_width()); var bh := float(tex.get_height())
	var inv_s := 1.0 / maxf(0.001, marker.scale.x)
	tag.scale = Vector2(0.5 * inv_s, 0.5 * inv_s)
	tag.position = Vector2(round(32.0 - bw * 0.5) * 0.5 * inv_s, (-64.0 - bh) * 0.5 * inv_s)
	marker.add_child(tag); _bag_cache_countdown_tag = tag

func _clear_bag_cache_marker() -> void:
	if _bag_cache_marker_sprite != null and is_instance_valid(_bag_cache_marker_sprite):
		if _bag_cache_marker_sprite.get_parent() != null: _bag_cache_marker_sprite.get_parent().remove_child(_bag_cache_marker_sprite)
		_bag_cache_marker_sprite.queue_free()
	_bag_cache_marker_sprite = null; _bag_cache_countdown_tag = null; _bag_cache_countdown_text = ""; _bag_cache_marker_tile = Vector2i(-1, -1)

func sync_bag_cache_state() -> Dictionary:
	var db = _get_db()
	var cur_day := _world_clock.day_number() if _world_clock != null else 1
	_last_bag_cache_check_day = cur_day
	if db == null or not db.is_open(): _clear_bag_cache_marker(); return {"had_cache": false, "expired": false}
	var exp_res: Dictionary = {"had_cache": false, "expired": false, "cache": db.get_bag_cache()} if _screenshot_active else ExpeditionRecovery.check_bag_cache_expiry(db, cur_day, -1, true)
	if bool(exp_res.get("expired", false)): _clear_bag_cache_marker(); return exp_res
	var cache: Dictionary = exp_res.get("cache", {}) as Dictionary if exp_res.get("cache") is Dictionary else {}
	if cache.is_empty(): _clear_bag_cache_marker(); return exp_res
	var parsed := ExpeditionRecovery.parse_interior_floor(str(cache.get("interior_id", "")))
	var c_iid := str(parsed.get("interior_id", "")); var c_fid := str(parsed.get("floor_id", ""))
	if c_iid.is_empty() or c_iid != get_interior_id() or (not c_fid.is_empty() and c_fid != get_current_floor_id()) or (c_fid.is_empty() and _floor_index != 0):
		_clear_bag_cache_marker(); return exp_res
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size(): _clear_bag_cache_marker(); return exp_res
	var fd: Dictionary = floors[_floor_index]
	var tx := int(cache.get("tile_x", -1)); var ty := int(cache.get("tile_y", -1))
	if tx < 0 or tx >= int(fd.get("w", 0)) or ty < 0 or ty >= int(fd.get("h", 0)): _clear_bag_cache_marker(); return exp_res
	_clear_bag_cache_marker()
	var sp := Sprite2D.new(); sp.name = "IndoorBagCacheMarker"; sp.centered = false; sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var bundle := InteriorTiles.resolve_atlas_bundle(_cache_dir, _force_fallback)
	var strip_tex: Texture2D = bundle.get("texture", null) as Texture2D
	var ovs: Dictionary = bundle.get("stamp_overrides", {}) as Dictionary
	var use_rom_obj := false
	if not _force_fallback and strip_tex != null and ovs.has("110") and (ovs["110"] as Array).size() >= 2:
		var oc: Array = ovs["110"] as Array
		sp.texture = _get_atlas_cell_tex(strip_tex, int(oc[0]), int(oc[1])); sp.scale = Vector2.ONE; use_rom_obj = true
	if not use_rom_obj:
		var ftex := _load_stamp_texture(str(TileSynth2.get_stamp_def(110).get("path", "")))
		if ftex == null: sp.free(); return exp_res
		sp.texture = ftex; sp.scale = Vector2(STAMP_SCALE, STAMP_SCALE)
	sp.position = Vector2(float(tx * TILE_PX), float((ty + 1) * TILE_PX))
	sp.offset = Vector2(0.0, float(-TILE_PX if use_rom_obj else -16))
	(_ysort_layer if _ysort_layer != null else self).add_child(sp)
	_bag_cache_marker_sprite = sp; _bag_cache_marker_tile = Vector2i(tx, ty)
	_attach_bag_cache_countdown_tag(sp, cache, cur_day)
	return exp_res

func _try_recover_bag_cache_at(tile: Vector2i) -> bool:
	if _bag_cache_marker_tile.x < 0 or tile != _bag_cache_marker_tile: return false
	var db = _get_db()
	if db == null or not db.is_open(): return false
	var res := ExpeditionRecovery.recover_bag_cache(db, _world_clock.day_number() if _world_clock != null else 1)
	_clear_bag_cache_marker()
	var msg := str(res.get("message", ""))
	if not msg.is_empty(): open_dialogue([msg])
	return bool(res.get("ok", false)) or bool(res.get("expired", false))

func get_camp_bed_prompt() -> Control:
	if _camp_bed_prompt == null or not is_instance_valid(_camp_bed_prompt):
		_camp_bed_prompt = EmeraldYesNoPrompt.new(); _camp_bed_prompt.name = "CampBedYesNoPrompt"
		(_hud_canvas if _hud_canvas != null else self).add_child(_camp_bed_prompt)
		_camp_bed_prompt.set_battle_ui_cache(_cache_dir, _force_fallback)
		if _ui_audio != null and is_instance_valid(_ui_audio): _camp_bed_prompt.set_battle_audio(_ui_audio)
		_camp_bed_prompt.decided.connect(_on_camp_bed_prompt_decided); _camp_bed_prompt.closed.connect(_sync_modal_input_lock)
	return _camp_bed_prompt

func _open_camp_bed_prompt() -> void:
	var pr := get_camp_bed_prompt()
	pr.call("set_battle_ui_cache", _cache_dir, _force_fallback)
	pr.call("open_prompt", ExpeditionRecovery.CAMP_BED_PROMPT, true)
	_sync_modal_input_lock()

func _resolve_camp_bed_speaker() -> String:
	if not _camp_bed_speaker_name.strip_edges().is_empty():
		return _camp_bed_speaker_name.strip_edges()
	for ent_v in _npc_entries_by_pos.values():
		if ent_v is Dictionary:
			var npc_d: Dictionary = (ent_v as Dictionary).get("npc", {}) as Dictionary
			if bool(npc_d.get("camp_bed", false)):
				var nm := str(npc_d.get("name", "")).strip_edges()
				if not nm.is_empty(): return nm
	for fl_v in (_compiled.get("floors", []) as Array):
		if fl_v is Dictionary:
			for npc_v in ((fl_v as Dictionary).get("npcs", []) as Array):
				if npc_v is Dictionary and bool((npc_v as Dictionary).get("camp_bed", false)):
					var nm2 := str((npc_v as Dictionary).get("name", "")).strip_edges()
					if not nm2.is_empty(): return nm2
	var pid := get_place_id()
	if not pid.is_empty():
		for ipath in InteriorMap.list_place_house_interior_paths(pid):
			var doc := InteriorMap.load_json(ipath)
			for fl_v in (doc.get("floors", []) as Array):
				if fl_v is Dictionary:
					for npc_v in ((fl_v as Dictionary).get("npcs", []) as Array):
						if npc_v is Dictionary and bool((npc_v as Dictionary).get("camp_bed", false)):
							var nm3 := str((npc_v as Dictionary).get("name", "")).strip_edges()
							if not nm3.is_empty(): return nm3
	return ""

func _on_camp_bed_prompt_decided(accepted: bool) -> void:
	var bed_speaker := _resolve_camp_bed_speaker()
	if not accepted:
		_last_camp_bed_result = {"ok": false, "reason": "declined", "message": ExpeditionRecovery.CAMP_BED_DECLINED_LINE}
		open_dialogue([ExpeditionRecovery.CAMP_BED_DECLINED_LINE], bed_speaker); _sync_modal_input_lock(); return
	var res := ExpeditionRecovery.rest_at_camp_bed(_get_db(), get_place_id(), _world_clock.day_number() if _world_clock != null else 1)
	_last_camp_bed_result = res
	if bool(res.get("ok", false)) and _ui_audio != null and is_instance_valid(_ui_audio) and _ui_audio.has_method("play_sfx"):
		_ui_audio.call("play_sfx", "use_item", "camp_bed_rest", {"restored_total": int(res.get("restored_total", 0))})
	var msg := str(res.get("message", ""))
	if not msg.is_empty(): open_dialogue([msg], bed_speaker)
	_sync_modal_input_lock()

func get_follower_controller() -> RefCounted: return _follower

func _spawn_dynamic_npcs(fd: Dictionary, cache_dir: String, force_fallback: bool) -> void:
	if get_place_id().is_empty(): return
	if _ysort_layer == null: return
	var floor_id := str(fd.get("floor_id", str(_floor_index)))
	var arrivals: Array = QuestEngineRef.get_dynamic_npcs_for_interior(_get_db(), get_interior_id(), floor_id, {"place_id": get_place_id()})
	var warden := WardensRef.warden_on_floor(_get_db(), get_interior_id(), floor_id)
	if not warden.is_empty():
		arrivals.append({"id": warden["id"], "name": warden["name"], "role": "warden", "sprite": warden["trainer_sprite"], "at": warden["trigger_tile"], "facing": "S", "dynamic": true})
	for npc in arrivals:
		var np_at: Variant = InteriorMap._parse_vec2i(npc.get("at", null))
		if not (np_at is Vector2i) or _npc_entries_by_pos.has(np_at as Vector2i): continue
		var np_pos := np_at as Vector2i
		var nsp := Sprite2D.new()
		nsp.texture = _get_npc_texture(str(npc.get("role", "talk")), str(npc.get("sprite", "")), str(npc.get("facing", "S")), force_fallback, cache_dir)
		nsp.centered = false; nsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		nsp.position = Vector2(float(np_pos.x * TILE_PX), float((np_pos.y + 1) * TILE_PX)); nsp.offset = Vector2(0.0, -64.0)
		_ysort_layer.add_child(nsp); _npc_entries_by_pos[np_pos] = {"sprite": nsp, "npc": npc}

func _npc_id_at(tile: Vector2i) -> String:
	return str(((_npc_entries_by_pos.get(tile, {}) as Dictionary).get("npc", {}) as Dictionary).get("id", ""))

func _turn_person_to_player(tile: Vector2i, player_facing: String) -> void:
	var entry: Dictionary = _npc_entries_by_pos[tile]
	var npc: Dictionary = entry.get("npc", {})
	npc["facing"] = _opposite_facing(player_facing)
	var nsp = entry.get("sprite", null)
	if nsp != null and is_instance_valid(nsp):
		(nsp as Sprite2D).texture = _get_npc_texture(str(npc.get("role", "talk")), str(npc.get("sprite", "")), str(npc["facing"]), _force_fallback, _cache_dir)

func refresh_dynamic_npcs() -> void:
	var floors: Array = _compiled.get("floors", [])
	if _floor_index < 0 or _floor_index >= floors.size(): return
	for pos_k in _npc_entries_by_pos.keys().duplicate():
		var ent: Dictionary = _npc_entries_by_pos[pos_k] as Dictionary
		if bool((ent.get("npc", {}) as Dictionary).get("dynamic", false)):
			var sp = ent.get("sprite", null)
			if sp != null and is_instance_valid(sp): (sp as Sprite2D).queue_free()
			_npc_entries_by_pos.erase(pos_k)
	_spawn_dynamic_npcs(floors[_floor_index] as Dictionary, _cache_dir, _force_fallback)

func get_trainer_battle_prompt() -> Control:
	_trainer_battle_prompt = TrainerBattleServiceRef.ensure_prompt(_trainer_battle_prompt, _hud_canvas if _hud_canvas != null else self, _cache_dir, _force_fallback, _ui_audio, _on_trainer_battle_prompt_decided, _sync_modal_input_lock)
	return _trainer_battle_prompt

func _quest_ctx(extra: Dictionary = {}) -> Dictionary:
	var ctx := {
		"place_id": get_place_id(), "area_id": str(_compiled.get("area_id", _return_info.get("return_area_id", ""))),
		"game_day": _current_game_day(), "minute_of_day": _world_clock.minute_of_day() if _world_clock != null else WorldClock.DEFAULT_START_MINUTES,
		"time_band": _world_clock.time_band() if _world_clock != null else "day", "cache_dir": _cache_dir,
		"has_follower": bool(_follower.get("active")), "follower_quest_id": str(_follower.get("quest_id")),
	}
	for k in extra.keys(): ctx[k] = extra[k]
	return ctx

func _set_indoor_npc_hidden(npc_id: String, hidden: bool) -> void:
	for ent_v in _npc_entries_by_pos.values():
		if ent_v is Dictionary and str(((ent_v as Dictionary).get("npc", {}) as Dictionary).get("id", "")) == npc_id:
			var sp = (ent_v as Dictionary).get("sprite", null)
			if sp != null and is_instance_valid(sp): (sp as Sprite2D).visible = not hidden

func _start_indoor_follower(spec: Dictionary) -> void:
	if bool(_follower.get("active")): _end_indoor_follower(_follower.call("end_escort", "replaced", "") as Dictionary)
	var hp_v: Variant = spec.get("home_at", [0, 0])
	var home_l := Vector2i(int((hp_v as Array)[0]), int((hp_v as Array)[1])) if (hp_v is Array and (hp_v as Array).size() >= 2) else Vector2i.ZERO
	_follower.call("start_escort", spec, home_l, "S")
	_set_indoor_npc_hidden(str(_follower.get("npc_id")), true); _rebuild_block_mask(); _sync_indoor_follower_sprite()

func _sync_indoor_follower_sprite() -> void:
	if not bool(_follower.get("active")) or _ysort_layer == null:
		if _follower_sprite != null and is_instance_valid(_follower_sprite): _follower_sprite.queue_free()
		_follower_sprite = null; return
	var fpos: Vector2i = _follower.get("grid_pos") as Vector2i
	var tex := _get_npc_texture(str(_follower.get("role")), str(_follower.get("sprite_key")), str(_follower.get("facing")), _force_fallback, _cache_dir)
	_follower_sprite = FollowerControllerRef.sync_sprite(_follower_sprite, _ysort_layer, tex, Vector2(float(fpos.x * TILE_PX), float((fpos.y + 1) * TILE_PX)))

func _end_indoor_follower(end_info: Dictionary = {}) -> void:
	var nid := str(end_info.get("npc_id", _follower.get("npc_id")))
	if bool(_follower.get("active")): _follower.call("clear")
	if not nid.is_empty(): _set_indoor_npc_hidden(nid, false)
	if _follower_sprite != null and is_instance_valid(_follower_sprite): _follower_sprite.queue_free()
	_follower_sprite = null; _rebuild_block_mask()
	if bool(end_info.get("reset_step", false)) and not str(end_info.get("quest_id", "")).is_empty():
		QuestEngineRef.reset_active_step_progress(_get_db(), str(end_info["quest_id"]))

func _tick_indoor_follower_step(from_tile: Vector2i, to_tile: Vector2i) -> void:
	if not bool(_follower.get("active")): return
	var step_res: Dictionary = _follower.call("on_player_step", from_tile, to_tile, get_interior_id(), get_current_floor_id(), _world_clock.time_band() if _world_clock != null else "day") as Dictionary
	if bool(step_res.get("ended", false)):
		_end_indoor_follower(step_res)
		if not str(step_res.get("line", "")).is_empty(): open_dialogue([str(step_res["line"])], str(step_res.get("npc_name", "")))
		return
	_sync_indoor_follower_sprite()
	var qstep := QuestEngineRef.on_step_tile(_get_db(), get_interior_id(), get_current_floor_id(), to_tile, _quest_ctx())
	if bool(qstep.get("handled", false)): _apply_quest_result(qstep)

func _open_trainer_battle_prompt(pb: Dictionary) -> void:
	var ptext := QuestEngineRef.prompt_battle_text(pb)
	if ptext.is_empty():
		return
	_pending_warden_prompt.clear()
	_pending_trainer_prompt = pb.duplicate(true)
	var pr := get_trainer_battle_prompt()
	pr.call("set_battle_ui_cache", _cache_dir, _force_fallback)
	pr.call("open_prompt", ptext, true); _sync_modal_input_lock()

func _open_warden_battle_prompt(warden: Dictionary) -> void:
	var w_dlg: Dictionary = warden.get("dialogue", {}) as Dictionary if warden.get("dialogue") is Dictionary else {}
	var is_rm := bool(warden.get("is_rematch", false))
	var ptext := str(w_dlg.get("rematch_prompt_text", "") if is_rm else w_dlg.get("prompt_text", "")).strip_edges()
	if ptext.is_empty():
		ptext = "Challenge %s?" % str(warden.get("name", "the Warden"))
	_pending_trainer_prompt.clear()
	_pending_warden_prompt = warden.duplicate(true)
	var pr := get_trainer_battle_prompt()
	pr.call("set_battle_ui_cache", _cache_dir, _force_fallback)
	pr.call("open_prompt", ptext, true); _sync_modal_input_lock()

func _on_trainer_battle_prompt_decided(accepted: bool) -> void:
	if not _pending_warden_prompt.is_empty():
		var w := _pending_warden_prompt.duplicate(true); _pending_warden_prompt.clear()
		var w_dlg: Dictionary = w.get("dialogue", {}) as Dictionary if w.get("dialogue") is Dictionary else {}
		var w_name := str(w.get("name", "Warden"))
		if not accepted:
			var w_decl: Variant = w_dlg.get("decline_lines", [])
			if w_decl is Array and not (w_decl as Array).is_empty():
				open_dialogue(w_decl as Array, w_name)
			_sync_modal_input_lock(); return
		var w_pid := get_place_id()
		var w_aid := str(_compiled.get("area_id", "")).strip_edges()
		if w_aid.is_empty():
			w_aid = str(_return_info.get("return_area_id", "")).strip_edges()
		if w_aid.is_empty() and not w_pid.is_empty():
			w_aid = Neighbourhoods.finale_area_id(w_pid)
		var w_payload: Dictionary = WardensRef.build_warden_battle_payload(_get_db(), str(w.get("id", "")), {
			"source": "interior", "place_id": w_pid, "area_id": w_aid, "zone": "building",
			"is_rematch": bool(w.get("is_rematch", false)),
			"is_night": _world_clock != null and _world_clock.time_band() == "night",
			"game_day": _current_game_day(), "cache_dir": _cache_dir, "no_rom": _force_fallback,
			"species_lookup": _encounter_species_lookup, "move_lookup": _encounter_move_lookup,
			"return_snapshot": {"area_id": w_aid, "interior_id": get_interior_id(), "floor_id": get_current_floor_id(), "local_tile": _player_walker.grid_pos if _player_walker != null else Vector2i.ZERO},
		})
		if not bool(w_payload.get("ok", false)):
			var err_line := str(w_payload.get("line", "")).strip_edges()
			if not err_line.is_empty():
				open_dialogue([err_line], w_name)
			_sync_modal_input_lock(); return
		if not _battle_background.is_empty():
			w_payload["battle_background"] = _battle_background
		trainer_battle_requested.emit(w_payload)
		return
	var pb := _pending_trainer_prompt.duplicate(true); _pending_trainer_prompt.clear()
	if not accepted:
		var dlines := QuestEngineRef.prompt_battle_decline_lines(pb)
		if not dlines.is_empty():
			open_dialogue(dlines, str((pb.get("spec", {}) as Dictionary).get("npc_name", "")))
		_sync_modal_input_lock(); return
	var pid := get_place_id()
	var aid := str(_compiled.get("area_id", "")).strip_edges()
	if aid.is_empty():
		aid = str(_return_info.get("return_area_id", "")).strip_edges()
	if aid.is_empty() and not pid.is_empty():
		aid = Neighbourhoods.finale_area_id(pid)
	var t_payload: Dictionary = TrainerBattleServiceRef.build_battle_payload(_get_db(), pb.get("spec", {}) as Dictionary, {
		"source": "interior", "place_id": pid, "area_id": aid, "zone": "building",
		"is_night": _world_clock != null and _world_clock.time_band() == "night", "game_day": _current_game_day(), "cache_dir": _cache_dir,
		"no_rom": _force_fallback, "species_lookup": _encounter_species_lookup, "move_lookup": _encounter_move_lookup,
		"return_snapshot": {"area_id": aid, "interior_id": get_interior_id(), "floor_id": get_current_floor_id(), "local_tile": _player_walker.grid_pos if _player_walker != null else Vector2i.ZERO},
	})
	if not _battle_background.is_empty():
		t_payload["battle_background"] = _battle_background
	trainer_battle_requested.emit(t_payload)

func on_quest_trainer_battle_won(battle_id: String, _quest_id: String = "") -> Dictionary:
	var qres := QuestEngineRef.on_trainer_battle_won(_get_db(), battle_id, _quest_ctx())
	if bool(qres.get("handled", false)): _apply_quest_result(qres)
	return qres

func _apply_quest_result(qres: Dictionary, default_speaker: String = "", prepend_lines: Array = []) -> void:
	_last_quest_result = qres.duplicate(true)
	FollowerControllerRef.apply_view_result(self, qres, default_speaker, prepend_lines, _cache_dir, _start_indoor_follower, _end_indoor_follower, _open_trainer_battle_prompt)
