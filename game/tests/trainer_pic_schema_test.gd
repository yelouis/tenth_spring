extends Node

## game/tests/trainer_pic_schema_test.gd — Quest Battle Step trainer_pic Schema Test (Item 169 / M230 / F161)
## Validates every quest JSON file under res://data/quests/: every trainer_battle step must carry
## an integer trainer_pic inside the 51-number allowed generic set (numbers only, no names).

const DataPackImporterRef := preload("res://rom/data_pack.gd")

const TEST_ROOT := "user://test/item169_trainer_pic_schema"
const QUESTS_ROOT := "res://data/quests"

const ALLOWED_TRAINER_PICS: Array[int] = [
	0, 2, 3, 4, 5, 7, 9, 11,
	14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
	27, 28, 29, 30, 31, 32, 33, 34, 35,
	48, 49, 51, 52, 53,
	55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66,
	68, 73, 74, 75, 77,
]


static func _collect_json_files(dir_path: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	var entries: Array[String] = []
	d.list_dir_begin()
	var fn := d.get_next()
	while not fn.is_empty():
		if fn != "." and fn != "..":
			entries.append(fn)
		fn = d.get_next()
	d.list_dir_end()
	entries.sort()
	for e in entries:
		var full := dir_path.path_join(e)
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(full)):
			_collect_json_files(full, out)
		elif e.ends_with(".json"):
			out.append(full)


static func _is_whole_int(v: Variant) -> bool:
	var t := typeof(v)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		var f := float(v)
		return is_finite(f) and f == floor(f)
	return false


static func validate_quest_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "missing quest file: %s" % path, "battle_steps": 0}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {"ok": false, "error": "invalid JSON object in %s" % path, "battle_steps": 0}
	var doc: Dictionary = parsed as Dictionary
	var steps_v: Variant = doc.get("steps", [])
	if not (steps_v is Array):
		return {"ok": true, "battle_steps": 0}
	var steps: Array = steps_v as Array
	var battle_steps := 0
	for si in range(steps.size()):
		if not (steps[si] is Dictionary):
			continue
		var step: Dictionary = steps[si] as Dictionary
		var is_battle := str(step.get("trigger", "")) == "trainer_battle"
		if not is_battle and not step.has("trainer_pic"):
			continue
		if is_battle:
			battle_steps += 1
		if not step.has("trainer_pic"):
			return {"ok": false, "error": "missing trainer_pic in %s steps[%d]" % [path, si], "battle_steps": battle_steps}
		var raw_pic: Variant = step["trainer_pic"]
		if not _is_whole_int(raw_pic):
			return {"ok": false, "error": "non-integer trainer_pic '%s' in %s steps[%d]" % [str(raw_pic), path, si], "battle_steps": battle_steps}
		var pic_id := int(raw_pic)
		if not ALLOWED_TRAINER_PICS.has(pic_id):
			return {"ok": false, "error": "disallowed trainer_pic %d in %s steps[%d]" % [pic_id, path, si], "battle_steps": battle_steps}
	return {"ok": true, "battle_steps": battle_steps}


static func validate_quests_root(root_dir: String) -> Dictionary:
	var files: Array[String] = []
	_collect_json_files(root_dir, files)
	if files.is_empty():
		return {"ok": false, "error": "no quest JSON files found under %s" % root_dir, "files": 0, "battle_steps": 0}
	var total_battle_steps := 0
	for fp in files:
		var r := validate_quest_file(fp)
		if not bool(r.get("ok", false)):
			return {"ok": false, "error": str(r.get("error", "")), "files": files.size(), "battle_steps": total_battle_steps}
		total_battle_steps += int(r.get("battle_steps", 0))
	return {"ok": true, "files": files.size(), "battle_steps": total_battle_steps}


func _write_scratch(name: String, doc: Dictionary) -> String:
	var abs_dir := ProjectSettings.globalize_path(TEST_ROOT)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var fp := abs_dir.path_join(name)
	var fh := FileAccess.open(fp, FileAccess.WRITE)
	if fh != null:
		fh.store_string(JSON.stringify(doc, "\t") + "\n")
		fh.close()
	return fp


func _cleanup() -> void:
	DataPackImporterRef._remove_dir_recursive(ProjectSettings.globalize_path(TEST_ROOT))


func run_test() -> bool:
	# 1. Allowed set integrity (51 distinct numbers in 0..92)
	if ALLOWED_TRAINER_PICS.size() != 51:
		push_error("FAIL [trainer_pic_schema_test]: expected 51 allowed numbers, got %d" % ALLOWED_TRAINER_PICS.size())
		return false
	var seen := {}
	for n in ALLOWED_TRAINER_PICS:
		if n < 0 or n >= 93 or seen.has(n):
			push_error("FAIL [trainer_pic_schema_test]: invalid or duplicate allowed number %d" % n)
			return false
		seen[n] = true

	# 2. Validate every shipped quest JSON under res://data/quests/
	var res := validate_quests_root(QUESTS_ROOT)
	if not bool(res.get("ok", false)):
		push_error("FAIL [trainer_pic_schema_test]: %s" % str(res.get("error", "")))
		return false
	if int(res.get("files", 0)) < 14 or int(res.get("battle_steps", 0)) < 4:
		push_error("FAIL [trainer_pic_schema_test]: unexpected coverage files=%d battle_steps=%d" % [int(res.get("files", 0)), int(res.get("battle_steps", 0))])
		return false

	# 3. Verify the four DC quest battle steps hold their pinned numbers (9, 20, 3, 0)
	var dc_dupont: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/washington-dc/main_dupont_circle.json")) as Dictionary
	var dc_lincoln: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/washington-dc/main_lincoln_memorial.json")) as Dictionary
	var got_four: Array[int] = [
		int(((dc_dupont["steps"] as Array)[0] as Dictionary).get("trainer_pic", -1)),
		int(((dc_lincoln["steps"] as Array)[0] as Dictionary).get("trainer_pic", -1)),
		int(((dc_lincoln["steps"] as Array)[1] as Dictionary).get("trainer_pic", -1)),
		int(((dc_lincoln["steps"] as Array)[2] as Dictionary).get("trainer_pic", -1)),
	]
	if got_four != [9, 20, 3, 0]:
		push_error("FAIL [trainer_pic_schema_test]: DC trainer_pic values expected [9, 20, 3, 0], got %s" % str(got_four))
		return false

	# 4. Scratch falsifiers (outside res://data/quests/, cleaned up afterwards)
	_cleanup()
	var bad36 := _write_scratch("bad_pic_36.json", {
		"id": "scratch_bad_36", "kind": "main",
		"steps": [{"id": "s0", "trigger": "trainer_battle", "sprite": "elder_man", "trainer_pic": 36}],
	})
	var r36 := validate_quest_file(bad36)
	if bool(r36.get("ok", true)) or not str(r36.get("error", "")).contains("disallowed trainer_pic 36"):
		_cleanup()
		push_error("FAIL [trainer_pic_schema_test]: scratch trainer_pic=36 falsifier did not fail as expected: %s" % str(r36))
		return false

	var bad_miss := _write_scratch("bad_missing.json", {
		"id": "scratch_missing", "kind": "main",
		"steps": [{"id": "s0", "trigger": "trainer_battle", "sprite": "ranger"}],
	})
	var rmiss := validate_quest_file(bad_miss)
	if bool(rmiss.get("ok", true)) or not str(rmiss.get("error", "")).contains("missing trainer_pic"):
		_cleanup()
		push_error("FAIL [trainer_pic_schema_test]: scratch missing trainer_pic falsifier did not fail: %s" % str(rmiss))
		return false

	for bad_num in [1, 50, -1, 93]:
		var bp := _write_scratch("bad_num_%d.json" % bad_num, {
			"id": "scratch_bad_%d" % bad_num, "kind": "main",
			"steps": [{"id": "s0", "trigger": "trainer_battle", "sprite": "hiker", "trainer_pic": bad_num}],
		})
		var br := validate_quest_file(bp)
		if bool(br.get("ok", true)):
			_cleanup()
			push_error("FAIL [trainer_pic_schema_test]: disallowed trainer_pic %d unexpectedly passed" % bad_num)
			return false

	var ok_scratch := _write_scratch("ok_pic_9.json", {
		"id": "scratch_ok_9", "kind": "main",
		"steps": [{"id": "s0", "trigger": "trainer_battle", "sprite": "elder_man", "trainer_pic": 9}],
	})
	var rok := validate_quest_file(ok_scratch)
	_cleanup()
	if not bool(rok.get("ok", false)):
		push_error("FAIL [trainer_pic_schema_test]: valid scratch trainer_pic=9 failed: %s" % str(rok))
		return false

	print("TRAINER_PIC_SCHEMA_OK files=%d battle_steps=%d allowed=%d" % [int(res["files"]), int(res["battle_steps"]), ALLOWED_TRAINER_PICS.size()])
	return true
