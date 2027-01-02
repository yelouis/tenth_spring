class_name ToolService
extends RefCounted

## game/explore/tool_service.gd — Exploration Tools Earned by Cities Finished (Item 188 / M250, Decision 141)
## Contract: docs/implementation_plan_caricature_rollout.md §5.10; docs/agent_execution_guide.md §3.1b.
## Stores held tools in Migration 10 key_item_flag (zero schema change).

const LevelRuleRef := preload("res://encounters/level_rule.gd")

const TOOL_LIFT_GLOVES := "lift_gloves"
const TOOL_RIVER_OAR := "river_oar"
const TOOL_LINE_KEY := "line_key"
const TOOL_VEIL_LENS := "veil_lens"

const MSG_WATER_TOO_DEEP := "The water is too deep to wade. With an oar you could cross it."
const MSG_RAFT_AND_FOLLOWER := "You can't take the raft while somebody follows you."
const MSG_UNSEEN_WALL := "Your hand meets something cold. There's nothing there."

const TOOL_ORDER: Array[String] = [
	TOOL_LIFT_GLOVES,
	TOOL_RIVER_OAR,
	TOOL_LINE_KEY,
	TOOL_VEIL_LENS,
]

# Only tools that a live place can use are handed out. The River Oar, the Line Key and the Veil Lens work (Items 295-297); each joins this list with the first place that needs it.
const BUILT_TOOLS: Array[String] = [
	TOOL_LIFT_GLOVES,
]

const TOOL_LINES := {
	TOOL_LIFT_GLOVES: [
		"You received the Lift Gloves!",
		"Walk into a boulder to push it one step. Boulders slide back when you leave the area.",
	],
	TOOL_RIVER_OAR: [
		"You received the River Oar!",
		"Small water inside a place can be crossed now.",
	],
	TOOL_LINE_KEY: [
		"You received the Line Key!",
		"Dead elevators and lifts can be restarted now.",
	],
	TOOL_VEIL_LENS: [
		"You received the Veil Lens!",
		"Ghosts and their invisible walls can be seen now.",
	],
}


static func _db_open(db: Variant) -> bool:
	return db != null and db.has_method("is_open") and bool(db.call("is_open"))


static func has_tool(db: Variant, tool_id: String) -> bool:
	var tid := tool_id.strip_edges()
	if tid.is_empty() or not TOOL_LINES.has(tid) or not _db_open(db):
		return false
	if not db.has_method("has_key_item_flag"):
		return false
	return bool(db.call("has_key_item_flag", tid))


static func cities_complete(db: Variant) -> int:
	if not _db_open(db):
		return 0
	return LevelRuleRef.cities_complete(db)


static func owed_tools(db: Variant) -> Array[String]:
	var out: Array[String] = []
	if not _db_open(db):
		return out
	var cap := mini(cities_complete(db), TOOL_ORDER.size())
	for i in range(cap):
		var tid: String = TOOL_ORDER[i]
		if BUILT_TOOLS.has(tid) and not has_tool(db, tid):
			out.append(tid)
	return out


static func tool_grant_lines(tool_id: String) -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = TOOL_LINES.get(tool_id.strip_edges(), [])
	if raw is Array:
		for ln in (raw as Array):
			out.append(str(ln))
	return out


static func grant_owed_tools(db: Variant, game_day: int = 1) -> Array[String]:
	var lines: Array[String] = []
	if not _db_open(db) or not db.has_method("set_key_item_flag"):
		return lines
	var owed := owed_tools(db)
	var day := maxi(0, game_day)
	for tid in owed:
		if bool(db.call("set_key_item_flag", tid, 1, day)):
			lines.append_array(tool_grant_lines(tid))
	return lines
