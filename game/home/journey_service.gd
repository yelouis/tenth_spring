class_name JourneyService
extends RefCounted

## game/home/journey_service.gd — how a journey begins: the city nearest home is chosen once, and the fog lifts there first
## (Decision 86; design_famous_places.md §3.1; the screens that ask are Decision 170's)

const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")

## Every built city, by name: a journey can start from any of them.
static func ready_cities() -> Array[Dictionary]:
	var ready: Array[Dictionary] = []
	for p_v in RevealEngine.load_places():
		if not (p_v is Dictionary) or str((p_v as Dictionary).get("kind", "")) != "city":
			continue
		var pid := str((p_v as Dictionary).get("id", "")).strip_edges()
		if not pid.is_empty() and Neighbourhoods.is_ready(pid):
			ready.append({"id": pid, "name": str((p_v as Dictionary).get("name", pid)).strip_edges()})
	ready.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["name"]) < str(b["name"]))
	return ready

static func home_of(db: Object) -> String:
	if db == null or not bool(db.call("is_open")):
		return ""
	return str(db.call("get_db_meta", "starter_place", "")).strip_edges()

static func needs_home(db: Object) -> bool:
	return db != null and bool(db.call("is_open")) and home_of(db).is_empty()

## Once per journey. False if it has been chosen before, or the city isn't built.
static func choose_home(db: Object, place_id: String) -> bool:
	if not needs_home(db) or not Neighbourhoods.is_ready(place_id):
		return false
	if not bool(db.call("set_db_meta", "starter_place", place_id)):
		return false
	RevealEngine.apply(db)
	return true

## Whose tune the title plays: the home city's own; before there is one, a built city's, another one each day.
static func tune_city(db: Object, day: int = -1) -> String:
	var home := home_of(db)
	if not home.is_empty():
		return home
	var ready := ready_cities()
	if ready.is_empty():
		return ""
	var d := day if day >= 0 else int(Time.get_unix_time_from_system() / 86400.0)
	return str(ready[posmod(d, ready.size())]["id"])
