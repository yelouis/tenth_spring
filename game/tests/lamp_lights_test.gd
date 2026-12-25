extends Node

## game/tests/lamp_lights_test.gd — a dark tunnel's lamps, their lever, and the quests about them (Decision 168; findings F221 and F222)
## Contract: docs/design_interiors_and_quests.md §5.6
##  (a) Every dark floor of every built city can be lit for good (rule I12), every room drawn whole has its picture (I11), and New York's ten lines pass every rule.
##  (b) Played on line 4: the lever wants a fuse, the train's cab has one, the lamps come on from the lever outwards, and they stay on: after leaving, and after the save is opened again.
##  (c) The quest hears of the lever as it is pulled and says so (F221), in nobody's name (F222); a tunnel lit before anybody asked is thanked for at once.
##  (d) The big Subway wakes stretch by stretch, one breaker a stretch.
##  (e) A dead lamp never burns, a steady one always does, and the same moment always looks the same.
##  (f) The two rules fail on what they are there to catch.

const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorCheck := preload("res://world/interior/interior_check.gd")
const InteriorViewRef := preload("res://world/interior/interior_view.gd")
const LampLights := preload("res://world/interior/lamp_lights.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const QuestEngineRef := preload("res://quests/quest_engine.gd")

const TEST_DB_PATH := "user://test/lamp_lights_test.db"
const TEST_TMP_PATH := "user://test/lamp_lights_test.db.tmp"
const CITY := "city:new-york"
const LINE := "new-york:line-4"

var _iv: InteriorView = null

func _fail(msg: String) -> bool:
	push_error("FAIL [lamp_lights_test]: " + msg)
	_cleanup()
	return false

func _drop() -> void:
	if _iv != null and is_instance_valid(_iv):
		remove_child(_iv)
		_iv.free()
	_iv = null

func _cleanup() -> void:
	_drop()
	DB.close()
	for suf in ["", "-wal", "-shm", ".tmp"]:
		if FileAccess.file_exists(TEST_DB_PATH + suf):
			DirAccess.remove_absolute(TEST_DB_PATH + suf)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)

func _fresh() -> void:
	_cleanup()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()

func _enter(iid: String, floor_id: String) -> void:
	_drop()
	_iv = InteriorViewRef.new()
	add_child(_iv)
	_iv.load_interior(iid, 0, "user://test/lamp_lights_no_cache", true, floor_id)
	_iv.enable_walking(Vector2i(-1, -1), "N", {"place_id": CITY}, null, DB)
	_iv.get_player_walker().live_input_enabled = false

func _switch_row(sid: String) -> Dictionary:
	for sw in (_iv.get_current_floor().get("switches", []) as Array):
		if str((sw as Dictionary).get("id", "")) == sid:
			return sw
	return {}

## Stand below, beside or above the switch, face it, and press.
func _use(sid: String) -> Array[String]:
	for tile in InteriorMap.switch_tiles(_switch_row(sid)):
		for d in [[Vector2i(0, 1), "N"], [Vector2i(0, -1), "S"], [Vector2i(-1, 0), "E"], [Vector2i(1, 0), "W"]]:
			var at: Vector2i = tile + (d[0] as Vector2i)
			if _iv.is_tile_passable_for_walker(at.x, at.y):
				_iv.get_player_walker().place_at(at, str(d[1]), false)
				_iv.trigger_interact_for_walker()
				return _said()
	return []

func _said() -> Array[String]:
	var dlg: Control = _iv.get_dialogue_box()
	var out: Array[String] = []
	if bool(dlg.call("is_open")):
		out = dlg.call("get_all_lines")
		out.push_front(str(dlg.call("current_speaker")))
		dlg.call("close")
	return out

func _has(lines: Array[String], words: String) -> bool:
	return lines.any(func(l: String) -> bool: return l.contains(words))

func _open_both_ends() -> void:
	for a in ["hood:new-york:the-battery", "hood:new-york:dumbo"]:
		DB.upsert_neighbourhood_state(a, CITY, 2, "pick", 1)

func _broken(change: Callable) -> Array:
	var doc := InteriorMap.load_json(InteriorMap.resolve_interior_path(LINE)).duplicate(true)
	change.call(doc["floors"][1])
	return InteriorCheck.compile_and_check(doc).get("failed_rules", []) as Array

func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		return _fail("DB.assert_test_safe failed")

	# (a)
	var dark := 0
	for p in Neighbourhoods.city_ids():
		for path in InteriorMap.list_all_place_interior_paths(str(p)):
			for fl in (InteriorMap.load_json(path).get("floors", []) as Array):
				if bool((fl as Dictionary).get("dark", false)):
					dark += 1
					if not LampLights.has_lights(fl as Dictionary):
						return _fail("(a) %s %s is dark and nothing lights it" % [path, str((fl as Dictionary)["floor_id"])])
	if dark < 9:
		return _fail("(a) expected at least New York's nine dark floors, found %d" % dark)
	for path in InteriorMap.list_place_line_interior_paths(CITY):
		var res := InteriorCheck.compile_and_check(InteriorMap.load_json(path))
		if not bool(res.get("ok", false)):
			return _fail("(a) %s: %s" % [path, InteriorCheck.format_summary(res)])

	# (b)
	_fresh()
	_enter(LINE, "T")
	var lights: LampLights = _iv.get_lamp_lights()
	if lights == null or lights.lamp_count() < 4 or lights.is_on() or lights.lamps_burning() != 0 or not _iv.is_current_floor_dark():
		return _fail("(b) the tunnel should start dark, with its lamps out")
	var said := _use("lamps_4")
	if not _has(said, "fuse is gone") or DB.is_gate_opened(LINE, "lights") or not _iv.is_current_floor_dark():
		return _fail("(b) without the fuse the lever should do nothing: %s" % str(said))
	said = _use("fuse_4")
	if not _has(said, "You take the fuse.") or not DB.is_gate_opened(LINE, "fuse"):
		return _fail("(b) the cab should give the fuse: %s" % str(said))
	said = _use("lamps_4")
	if not _has(said, "pull the lever down") or not DB.is_gate_opened(LINE, "lights") or _iv.is_current_floor_dark() or not _iv.is_current_floor_underground():
		return _fail("(b) the lever should light the tunnel for good, and it is still underground: %s" % str(said))
	var dead := ((_iv.get_current_floor()["lights"] as Dictionary).get("dead", []) as Array).size()
	if lights.lamps_burning() != 0:
		return _fail("(b) the lamps should come on one after another, %d burn at once" % lights.lamps_burning())
	var counts: Array[int] = []
	for i in 40:
		lights._process(0.1)
		counts.append(lights.lamps_burning())
	if counts[0] != 0 or counts[-1] != lights.lamp_count() - dead or dead < 1 or not counts.has(1) or not counts.has(2):
		return _fail("(b) the lamps should wake in turn, all but the dead one: %s of %d" % [str(counts), lights.lamp_count()])
	said = _use("lamps_4")
	if not _has(said, "bulb is green"):
		return _fail("(b) a lever that is down should say so: %s" % str(said))
	DB.close()
	DB.init_db()
	_enter(LINE, "T")
	if _iv.is_current_floor_dark() or not _iv.are_lamps_lit() or _iv.get_lamp_lights().lamps_burning() < lights_min(_iv):
		return _fail("(b) the lamps should still burn after the save is opened again")

	# (c)
	_fresh()
	_open_both_ends()
	var ctx := {"place_id": CITY, "area_id": "hood:new-york:the-battery", "game_day": 1, "minute_of_day": 720, "time_band": "day"}
	var asked: Dictionary = QuestEngineRef.on_talk_npc(DB, "nyc_ln_4", ctx)
	if not bool(asked.get("started", false)) or str(asked.get("speaker", "")) != "Nikolai":
		return _fail("(c) Nikolai should ask for light: %s" % str(asked))
	_enter(LINE, "T")
	said = _use("fuse_4")
	if not _has(said, "You take the fuse.") or not _has(said, "look for a red bulb"):
		return _fail("(c) the quest's own words should follow the fuse's (F221): %s" % str(said))
	if said[0] != "":
		return _fail("(c) a fuse box speaks in nobody's name, this one in '%s' (F222)" % said[0])
	said = _use("lamps_4")
	if not _has(said, "Nikolai at South Ferry should hear") or said[0] != "":
		return _fail("(c) the quest's own words should follow the lever's, in nobody's name: %s" % str(said))
	var told: Dictionary = QuestEngineRef.on_talk_npc(DB, "nyc_ln_4", ctx)
	if not bool(told.get("completed", false)) or str(told.get("speaker", "")) != "Nikolai":
		return _fail("(c) telling Nikolai should end it: %s" % str(told))
	_fresh()
	_open_both_ends()
	for g in ["fuse", "lights"]:
		DB.mark_gate_opened(LINE, g)
	var early: Dictionary = QuestEngineRef.on_talk_npc(DB, "nyc_ln_4", ctx)
	if not bool(early.get("completed", false)) or not str(early.get("lines", [])).contains("It was you?") or str(early.get("lines", [])).contains("Light would help"):
		return _fail("(c) lit before anybody asked: they should thank you and not ask for light: %s" % str(early))

	# (d)
	_fresh()
	_enter("new-york:subway", "B1")
	var rows: Array[int] = [LampLights.lit_to_row(_iv.get_current_floor(), {})]
	var open := {}
	for st in ((_iv.get_current_floor()["lights"] as Dictionary)["stretches"] as Array):
		open[str((st as Dictionary)["gate"])] = true
		rows.append(LampLights.lit_to_row(_iv.get_current_floor(), open))
	if rows.size() != 4 or rows[0] != -1 or rows != _sorted_unique(rows) or rows[-1] != _iv.get_floor_size().y - 1:
		return _fail("(d) each of the three breakers should light one more stretch, down to the last row: %s" % str(rows))

	# (e)
	for t in [0.0, 3.3, 22.0, 23.2, 99.7]:
		if LampLights.strength_at("dead", 1, t) != 0.0 or LampLights.strength_at("flicker", 2, t) != LampLights.strength_at("flicker", 2, t):
			return _fail("(e) a dead lamp burns, or a moment looks different the second time")
	if LampLights.strength_at("steady", 0, 5.0) != 1.0 or LampLights.strength_at("steady", 0, 5.0, true) >= 1.0:
		return _fail("(e) a steady lamp burns full, and trembles only while a boss walks")

	# (f)
	for row in [
		["I12", "no lights at all", func(f: Dictionary): f.erase("lights")],
		["I12", "a lamp nobody can light", func(f: Dictionary): f["lights"]["gate"] = "nowhere"],
		["I12", "no lamp", func(f: Dictionary): f["stamps"] = (f["stamps"] as Array).filter(func(s: Dictionary) -> bool: return s["stamp"] != "int_tunnel_lamp")],
		["I12", "a dead lamp that isn't there", func(f: Dictionary): f["lights"]["dead"] = [99]],
		["I12", "lights in a bright room", func(f: Dictionary): f["dark"] = false],
		["I11", "a picture that is missing", func(f: Dictionary): f["picture"] = "interiors/rooms/none.png"],
		["I11", "another room's picture", func(f: Dictionary): f["picture"] = "interiors/rooms/nyc_station_canal_st.png"],
	]:
		if not _broken(row[2] as Callable).has(row[0]):
			return _fail("(f) %s: rule %s let it pass" % [row[1], row[0]])
	_cleanup()
	return true

static func lights_min(iv: InteriorView) -> int:
	var l: Dictionary = iv.get_current_floor()["lights"]
	return iv.get_lamp_lights().lamp_count() - (l.get("dead", []) as Array).size() - (l.get("flicker", []) as Array).size()

static func _sorted_unique(a: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for v in a:
		if not out.has(v):
			out.append(v)
	out.sort()
	return out
