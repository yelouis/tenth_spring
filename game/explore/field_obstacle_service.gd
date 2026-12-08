class_name FieldObstacleService
extends RefCounted

## game/explore/field_obstacle_service.gd — Camp Workshop Field Kit & DC Obstacle Clearing (Item 164 / M225 / Decision 123)
## Contract: docs/agent_execution_guide.md §3.9, docs/implementation_plan_exploration_and_quests.md §4.2,
##           docs/design_interiors_and_quests.md §3, docs/design_neighbourhoods_and_caricature.md §5.3a.
## Uses Migration 10 key_item_flag ("field_kit") and existing opened_gate ("clear:<x>,<y>" / "clear:<floor>:<x>,<y>").
## Zero new screens, zero new art, zero schema changes, zero franchise names.

const TileSynth2 := preload("res://world/tile_synth/tile_synth2.gd")

const FIELD_KIT_FLAG := "field_kit"
const PROMPT_USE_FIELD_KIT := "Use the field kit?"

const OWEN_BELL_INTERIOR_ID := "dc:camp-workshop"
const OWEN_BELL_NPC_ID := "npc_camp_owen_bell"
const CURATOR_LIN_INTERIOR_ID := "dc:air-and-space"
const CURATOR_LIN_NPC_ID := "npc_telemetry_curator"

const INDOOR_BOULDER_STAMP_ID: int = 114
const INDOOR_RUBBLE_STAMP_ID: int = 115

const MSG_BRUSH_NO_KIT := "Tangled brush blocks the path. Something sharp could clear it."
const MSG_ROCK_NO_KIT := "A cracked rock blocks the path. A strong blow could break it."
const MSG_BOULDER := "A heavy boulder blocks the way. It won't move by hand."

## Owen Bell first-talk lines granting the field kit ("new", F101 & §9 clean, fits 960x640 box).
const OWEN_BELL_GRANT_LINES: Array[String] = [
	"Take a spare field kit before you head past the lamps — shears for brush and a hammer for cracked stone.",
	"You received the Field Kit!",
	"It won't budge a heavy boulder, mind you, so leave those be for now.",
]

## Curator Lin lines while player does not yet hold the field kit ("new", F101 & §9 clean).
const CURATOR_LIN_NO_KIT_LINES: Array[String] = [
	"The emergency relay console sits in the east wing, behind the security gate.",
	"Cracked rubble blocks the west doorway to its lever. Ask Owen Bell at the camp workshop for a field kit.",
]


static func has_field_kit(db) -> bool:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return false
	if not db.has_method("has_key_item_flag"):
		return false
	return bool(db.call("has_key_item_flag", FIELD_KIT_FLAG))


static func grant_field_kit(db, game_day: int = 1) -> Dictionary:
	if db == null or not db.has_method("is_open") or not bool(db.call("is_open")):
		return {"ok": false, "granted": false, "already_held": false, "lines": []}
	if has_field_kit(db):
		return {"ok": true, "granted": false, "already_held": true, "lines": []}
	if not db.has_method("set_key_item_flag"):
		return {"ok": false, "granted": false, "already_held": false, "lines": []}
	var ok: bool = bool(db.call("set_key_item_flag", FIELD_KIT_FLAG, 1, maxi(0, game_day)))
	if not ok:
		return {"ok": false, "granted": false, "already_held": false, "lines": []}
	var out_lines: Array[String] = []
	for ln in OWEN_BELL_GRANT_LINES:
		out_lines.append(ln)
	return {"ok": true, "granted": true, "already_held": false, "lines": out_lines}


## Checks if talking to an indoor NPC triggers a field-kit grant or workshop hint override.
static func handle_npc_talk(db, interior_id: String, npc_id: String, game_day: int = 1) -> Dictionary:
	var iid := interior_id.strip_edges()
	var nid := npc_id.strip_edges()
	if iid == OWEN_BELL_INTERIOR_ID and nid == OWEN_BELL_NPC_ID:
		if not has_field_kit(db):
			var gr := grant_field_kit(db, game_day)
			if bool(gr.get("granted", false)):
				return {"override": true, "granted_field_kit": true, "lines": gr.get("lines", [])}
	elif iid == CURATOR_LIN_INTERIOR_ID and nid == CURATOR_LIN_NPC_ID:
		if not has_field_kit(db):
			var lin_lines: Array[String] = []
			for ln in CURATOR_LIN_NO_KIT_LINES:
				lin_lines.append(ln)
			return {"override": true, "granted_field_kit": false, "lines": lin_lines}
	return {"override": false, "granted_field_kit": false, "lines": []}


static func outdoor_clear_key(local_pos: Vector2i) -> String:
	return "clear:%d,%d" % [local_pos.x, local_pos.y]


static func indoor_clear_key(floor_id: String, pos: Vector2i) -> String:
	return "clear:%s:%d,%d" % [floor_id.strip_edges(), pos.x, pos.y]


## Parses "clear:<x>,<y>" into Vector2i(x, y); returns null for indoor keys ("clear:<floor>:<x>,<y>") or other gates.
static func parse_outdoor_clear_key(gate_id: String) -> Variant:
	var s := gate_id.strip_edges()
	if not s.begins_with("clear:"):
		return null
	var rest := s.trim_prefix("clear:")
	if rest.contains(":"):
		return null
	var parts := rest.split(",")
	if parts.size() != 2:
		return null
	if not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return null
	return Vector2i(parts[0].to_int(), parts[1].to_int())


static func is_outdoor_clearable_class(tile_class: int) -> bool:
	return tile_class == TileSynth2.TILE_CUT_TREE or tile_class == TileSynth2.TILE_SMASH_ROCK


static func is_indoor_clearable_stamp(stamp_id: int) -> bool:
	return stamp_id == INDOOR_RUBBLE_STAMP_ID


static func is_outdoor_obstacle_cleared(db, area_id: String, local_pos: Vector2i) -> bool:
	var aid := area_id.strip_edges()
	if db == null or aid.is_empty() or not db.has_method("is_open") or not bool(db.call("is_open")):
		return false
	if not db.has_method("is_gate_opened"):
		return false
	return bool(db.call("is_gate_opened", aid, outdoor_clear_key(local_pos)))


static func is_indoor_rubble_cleared(db, interior_id: String, floor_id: String, pos: Vector2i) -> bool:
	var iid := interior_id.strip_edges()
	var fid := floor_id.strip_edges()
	if db == null or iid.is_empty() or fid.is_empty() or not db.has_method("is_open") or not bool(db.call("is_open")):
		return false
	if not db.has_method("is_gate_opened"):
		return false
	return bool(db.call("is_gate_opened", iid, indoor_clear_key(fid, pos)))


static func get_cleared_outdoor_tiles_in_area(db, area_id: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var aid := area_id.strip_edges()
	if db == null or aid.is_empty() or not db.has_method("is_open") or not bool(db.call("is_open")):
		return out
	if not db.has_method("get_opened_gates_in_interior"):
		return out
	for row_v in (db.call("get_opened_gates_in_interior", aid) as Array):
		if row_v is Dictionary:
			var parsed: Variant = parse_outdoor_clear_key(str((row_v as Dictionary).get("gate_id", "")))
			if parsed is Vector2i:
				out.append(parsed as Vector2i)
	return out


static func clear_outdoor_obstacle(db, area_id: String, local_pos: Vector2i, tile_class: int = TileSynth2.TILE_CUT_TREE) -> Dictionary:
	var aid := area_id.strip_edges()
	if not is_outdoor_clearable_class(tile_class):
		return {"ok": false, "reason": "not_clearable", "owner_id": aid, "gate_id": ""}
	if db == null or aid.is_empty() or not db.has_method("is_open") or not bool(db.call("is_open")):
		return {"ok": false, "reason": "database_not_open", "owner_id": aid, "gate_id": ""}
	if not has_field_kit(db):
		return {"ok": false, "reason": "no_field_kit", "owner_id": aid, "gate_id": ""}
	var gid := outdoor_clear_key(local_pos)
	var ok: bool = bool(db.call("mark_gate_opened", aid, gid))
	return {"ok": ok, "reason": "" if ok else "db_write_failed", "owner_id": aid, "gate_id": gid}


static func clear_indoor_rubble(db, interior_id: String, floor_id: String, pos: Vector2i, stamp_id: int = INDOOR_RUBBLE_STAMP_ID) -> Dictionary:
	var iid := interior_id.strip_edges()
	var fid := floor_id.strip_edges()
	if not is_indoor_clearable_stamp(stamp_id):
		return {"ok": false, "reason": "not_clearable", "owner_id": iid, "gate_id": ""}
	if db == null or iid.is_empty() or fid.is_empty() or not db.has_method("is_open") or not bool(db.call("is_open")):
		return {"ok": false, "reason": "database_not_open", "owner_id": iid, "gate_id": ""}
	if not has_field_kit(db):
		return {"ok": false, "reason": "no_field_kit", "owner_id": iid, "gate_id": ""}
	var gid := indoor_clear_key(fid, pos)
	var ok: bool = bool(db.call("mark_gate_opened", iid, gid))
	return {"ok": ok, "reason": "" if ok else "db_write_failed", "owner_id": iid, "gate_id": gid}


## Resolves visual replacement terrain for a cleared outdoor brush/rock tile:
## Vector2i(ground_class, own_paving_mask) from its four cardinal neighbours.
static func resolve_cleared_outdoor_terrain(n_cls: int, e_cls: int, s_cls: int, w_cls: int) -> Vector2i:
	var gcls := TileSynth2.resolve_ground_class_from_neighbors(n_cls, e_cls, s_cls, w_cls)
	var own_mask := TileSynth2.compute_paving_mask_from_neighbors(gcls, n_cls, e_cls, s_cls, w_cls)
	return Vector2i(gcls, own_mask)


static func evaluate_outdoor_interact(db, area_id: String, local_pos: Vector2i, tile_class: int) -> Dictionary:
	if tile_class == TileSynth2.TILE_BOULDER:
		return {"action": "dialogue", "lines": [MSG_BOULDER]}
	if not is_outdoor_clearable_class(tile_class):
		return {"action": "none", "lines": []}
	if is_outdoor_obstacle_cleared(db, area_id, local_pos):
		return {"action": "none", "lines": []}
	if has_field_kit(db):
		return {
			"action": "prompt",
			"prompt": PROMPT_USE_FIELD_KIT,
			"area_id": area_id,
			"local_pos": local_pos,
			"tile_class": tile_class,
		}
	var line := MSG_BRUSH_NO_KIT if tile_class == TileSynth2.TILE_CUT_TREE else MSG_ROCK_NO_KIT
	return {"action": "dialogue", "lines": [line]}


static func evaluate_indoor_stamp_interact(db, interior_id: String, floor_id: String, pos: Vector2i, stamp_id: int, open_gates: Dictionary = {}) -> Dictionary:
	if stamp_id == INDOOR_BOULDER_STAMP_ID:
		return {"action": "dialogue", "lines": [MSG_BOULDER]}
	if not is_indoor_clearable_stamp(stamp_id):
		return {"action": "none", "lines": []}
	var ck := indoor_clear_key(floor_id, pos)
	if open_gates.has(ck) or is_indoor_rubble_cleared(db, interior_id, floor_id, pos):
		return {"action": "none", "lines": []}
	if has_field_kit(db):
		return {
			"action": "prompt",
			"prompt": PROMPT_USE_FIELD_KIT,
			"interior_id": interior_id,
			"floor_id": floor_id,
			"pos": pos,
			"stamp_id": stamp_id,
		}
	return {"action": "dialogue", "lines": [MSG_ROCK_NO_KIT]}
