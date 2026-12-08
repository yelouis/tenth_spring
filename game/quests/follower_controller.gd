class_name FollowerController
extends RefCounted

## game/quests/follower_controller.gd — Shared Escort / Follower Trail Controller (Item 165a / §3.10)
## 1 person walks 1 tile behind player; gap > max_gap (3), door/floor transition, or leaving time band ends escort.

const TextTokensRef := preload("res://ui/text_tokens.gd")

var active: bool = false
var quest_id: String = ""; var npc_id: String = ""; var npc_name: String = ""
var sprite_key: String = ""; var role: String = "talk"; var location_id: String = ""; var floor_id: String = ""
var grid_pos: Vector2i = Vector2i.ZERO; var facing: String = "S"; var home_pos: Vector2i = Vector2i.ZERO
var max_gap: int = 3; var allowed_time_bands: Array[String] = []; var reset_step_on_end: bool = true
var end_line_gap: String = "Wait up — I lost sight of you! Meet me back where we started."
var end_line_door: String = "I can't step inside right now. Come find me back at my post."
var end_line_time: String = "We're out of time for this walk. Let's try again later."

static func dir_facing(from_pos: Vector2i, to_pos: Vector2i, fallback: String = "S") -> String:
	var d := to_pos - from_pos
	if absi(d.x) >= absi(d.y):
		if d.x > 0: return "E"
		if d.x < 0: return "W"
	return "S" if d.y > 0 else ("N" if d.y < 0 else fallback)

static func manhattan(a: Vector2i, b: Vector2i) -> int: return absi(a.x - b.x) + absi(a.y - b.y)

func start_escort(spec: Dictionary, start_pos: Vector2i, start_facing: String = "S") -> Dictionary:
	quest_id = str(spec.get("quest_id", "")); npc_id = str(spec.get("npc_id", "")); npc_name = str(spec.get("name", "Companion"))
	sprite_key = str(spec.get("sprite", "")); role = str(spec.get("role", "talk"))
	location_id = str(spec.get("location_id", "")); floor_id = str(spec.get("floor_id", ""))
	var hp_v: Variant = spec.get("home_at", null)
	home_pos = Vector2i(int((hp_v as Array)[0]), int((hp_v as Array)[1])) if (hp_v is Array and (hp_v as Array).size() >= 2) else (hp_v as Vector2i if hp_v is Vector2i else start_pos)
	grid_pos = start_pos; facing = start_facing if not start_facing.is_empty() else "S"; max_gap = maxi(1, int(spec.get("max_gap", 3)))
	allowed_time_bands.clear()
	for t in (spec.get("allowed_time_bands", []) if spec.get("allowed_time_bands") is Array else []):
		if not str(t).strip_edges().is_empty(): allowed_time_bands.append(str(t).strip_edges().to_lower())
	if not str(spec.get("end_line_gap", "")).is_empty(): end_line_gap = str(spec["end_line_gap"])
	if not str(spec.get("end_line_door", "")).is_empty(): end_line_door = str(spec["end_line_door"])
	if not str(spec.get("end_line_time", "")).is_empty(): end_line_time = str(spec["end_line_time"])
	reset_step_on_end = bool(spec.get("reset_step_on_end", true)); active = true
	return snapshot()

func clear() -> void:
	active = false; quest_id = ""; npc_id = ""; npc_name = ""; sprite_key = ""; role = "talk"
	location_id = ""; floor_id = ""; grid_pos = Vector2i.ZERO; facing = "S"; home_pos = Vector2i.ZERO; allowed_time_bands.clear()

func is_time_allowed(tb: String) -> bool: return allowed_time_bands.is_empty() or allowed_time_bands.has(tb.strip_edges().to_lower())
func check_time_limit(tb: String) -> Dictionary: return end_escort("time", end_line_time) if (active and not is_time_allowed(tb)) else {"ended": false}
func on_door_or_transition() -> Dictionary: return end_escort("door", end_line_door) if active else {"ended": false}
func check_gap(player_tile: Vector2i) -> Dictionary:
	if not active: return {"ended": false, "gap": 0}
	var gap := manhattan(player_tile, grid_pos)
	return end_escort("gap", end_line_gap) if gap > max_gap else {"ended": false, "gap": gap}

func on_player_step(from_tile: Vector2i, to_tile: Vector2i, cur_loc: String, cur_floor: String, tb: String) -> Dictionary:
	if not active: return {"ended": false, "moved": false}
	if cur_loc != location_id or cur_floor != floor_id: return end_escort("door", end_line_door)
	if not is_time_allowed(tb): return end_escort("time", end_line_time)
	if manhattan(to_tile, grid_pos) > max_gap: return end_escort("gap", end_line_gap)
	if from_tile != to_tile:
		if manhattan(from_tile, grid_pos) > max_gap: return end_escort("gap", end_line_gap)
		grid_pos = from_tile; facing = dir_facing(grid_pos, to_tile, facing)
	var post_gap := manhattan(to_tile, grid_pos)
	return end_escort("gap", end_line_gap) if post_gap > max_gap else {"ended": false, "moved": true, "grid_pos": grid_pos, "facing": facing, "gap": post_gap}

func end_escort(reason: String, line: String = "") -> Dictionary:
	var out := {"ended": true, "reason": reason, "quest_id": quest_id, "npc_id": npc_id, "npc_name": npc_name, "home_pos": home_pos, "location_id": location_id, "floor_id": floor_id, "reset_step": reset_step_on_end, "line": line}
	clear(); return out

func snapshot() -> Dictionary:
	return {"active": active, "quest_id": quest_id, "npc_id": npc_id, "npc_name": npc_name, "sprite_key": sprite_key, "role": role, "location_id": location_id, "floor_id": floor_id, "grid_pos": grid_pos, "facing": facing, "home_pos": home_pos, "max_gap": max_gap}

static func sync_sprite(existing: Sprite2D, parent: Node, tex: Texture2D, world_pos: Vector2) -> Sprite2D:
	var sp := existing
	if sp == null or not is_instance_valid(sp):
		sp = Sprite2D.new(); sp.name = "QuestFollowerSprite"; sp.centered = false; sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; parent.add_child(sp)
	sp.texture = tex; sp.position = world_pos; sp.offset = Vector2(0.0, -64.0); sp.visible = true
	return sp

static func apply_view_result(view: Node, qres: Dictionary, default_speaker: String, prepend_lines: Array, cache_dir: String, on_start_f: Callable, on_end_f: Callable, on_prompt_b: Callable) -> Control:
	if bool(qres.get("end_follower", false)) or bool(qres.get("stop_follower", false)): on_end_f.call({})
	if qres.get("start_follower") is Dictionary and not (qres["start_follower"] as Dictionary).is_empty(): on_start_f.call(qres["start_follower"] as Dictionary)
	var all_lines: Array[String] = []
	for pl in prepend_lines: all_lines.append(str(pl))
	for ql in (qres.get("lines", []) if qres.get("lines") is Array else []): all_lines.append(TextTokensRef.resolve(str(ql), cache_dir))
	var spk := str(qres.get("speaker", "")).strip_edges()
	var dlg: Control = view.call("open_dialogue", all_lines, spk if not spk.is_empty() else default_speaker) as Control if not all_lines.is_empty() else null
	if qres.get("prompt_battle") is Dictionary:
		var pb: Dictionary = qres["prompt_battle"] as Dictionary
		if dlg != null and dlg.has_signal("closed"): dlg.closed.connect(on_prompt_b.bind(pb), CONNECT_ONE_SHOT)
		else: on_prompt_b.call(pb)
	return dlg
