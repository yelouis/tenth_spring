extends Node

## game/tests/map_music_test.gd — Item 173 / 175 / 176 Map Music Tests (Decisions 129, 132; F163, F165)
## Covers all 11 test groups in agent_execution_guide.md §3.4, §3.2 & §3.3:
##   1. 35 Ogg Vorbis files load, length, loop/loop_offset, SHA-256 & byte size
##   2. theme_for_area & theme_for_home lookups (DC 9 areas, routes, one-theme cities, parks, Home)
##   3. Walk fade (128f = 16x8) and warp fade (64f = 16x4) vectors + 60 Hz _process
##   4. Route continuity & same-theme no-restart (A -> route -> A)
##   5. Mid-fade target replacement at frame 40 (A -> B -> C; and A -> B -> A)
##   6. Battle stop / restart + stop_all
##   7. Home silence -> starter_chosen -> camp theme + ROM screen stop_all
##   8. Headless AudioStreamPlayer.playing stays false
##   9. Real map with real InputEventKey events (Distort, walk, route, door in/out, lamp, indoor resume Hook #7, battle)
##  10. Place with no theme fades to silence (Item 175 / F165, 8 hand-worked vectors)
##  11. Manifest version 2 & Decision 132 gap-filled provenance for the 7 remade themes (Item 176 / F163)

const MainScript := preload("res://scenes/main.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const InteriorViewRef := preload("res://world/interior/interior_view.gd")
const RevealEngineRef := preload("res://world/reveal_engine.gd")
const NeighbourhoodProgress := preload("res://world/neighbourhood_progress.gd")
const CaricatureWalkerGrid := preload("res://world/caricature/caricature_walker_grid.gd")
const JourneyService := preload("res://home/journey_service.gd")

const MANIFEST_PATH := "res://assets/original/music/music_manifest.json"
const MUSIC_DIR := "res://assets/original/music/"
const TEST_DB_PATH := "user://test/map_music_test.db"
const TEST_TMP_PATH := "user://test/map_music_test.db.tmp"

const GAP_FILLED: Array[String] = [
	"camp_wilson_waypost",
	"national_mall",
	"dupont_circle",
	"georgetown",
	"boston",
	"providence",
	"portland_maine",
]

const DC_AREA_TRACKS := {
	"camp:washington-dc": "camp_wilson_waypost",
	"hood:washington-dc:national-mall": "national_mall",
	"hood:washington-dc:tidal-basin": "tidal_basin",
	"hood:washington-dc:dupont-circle": "dupont_circle",
	"hood:washington-dc:capitol-hill": "capitol_hill",
	"hood:washington-dc:union-station": "union_station",
	"hood:washington-dc:georgetown": "georgetown",
	"hood:washington-dc:woodley-park": "woodley_park",
	"hood:washington-dc:lincoln-memorial": "lincoln_memorial",
}


func _fail(group: String, msg: String) -> bool:
	push_error("FAIL [map_music_test:%s]: %s" % [group, msg])
	return false


func _mm() -> Node:
	return get_node_or_null("/root/MapMusic")


func _rm_test_db() -> void:
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _reset_db(starter_place: String = "city:washington-dc") -> void:
	DB.close()
	_rm_test_db()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	if not starter_place.is_empty():
		DB.set_db_meta("starter_place", starter_place)
		RevealEngineRef.apply(DB)
		NeighbourhoodProgress.ensure_camp(DB, starter_place)


func _cleanup(nodes: Array = []) -> void:
	var mm := _mm()
	if mm != null and mm.has_method("stop_all"):
		mm.call("stop_all")
	for n in nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	DB.close()
	_rm_test_db()
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _assert_headless_silent(group: String, mm: Node) -> bool:
	if DisplayServer.get_name() == "headless":
		var player: AudioStreamPlayer = mm.call("get_player") as AudioStreamPlayer
		if player == null:
			return _fail(group, "get_player() returned null")
		if player.playing:
			return _fail(group, "AudioStreamPlayer.playing became true in headless mode")
	return true


func _flush_queued(parent: Node) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var to_free: Array[Node] = []
	for ch in parent.get_children():
		if ch.is_queued_for_deletion():
			to_free.append(ch)
	for ch in to_free:
		parent.remove_child(ch)
		ch.free()


func _tap_key(kc: Key) -> void:
	var vp := get_viewport()
	for pressed_flag in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = kc
		ev.physical_keycode = kc
		ev.pressed = pressed_flag
		ev.echo = false
		if vp != null:
			vp.push_input(ev)
		else:
			Input.parse_input_event(ev)
			Input.flush_buffered_events()


func _key_for_dir(dir: Vector2i) -> Key:
	if dir.y < 0:
		return KEY_UP
	if dir.y > 0:
		return KEY_DOWN
	if dir.x < 0:
		return KEY_LEFT
	return KEY_RIGHT


func _hold_key_step(walker: PlayerWalker, mm: Node, dir: Vector2i, max_frames: int = 36) -> void:
	var kc := _key_for_dir(dir)
	var down := InputEventKey.new()
	down.keycode = kc
	down.physical_keycode = kc
	down.pressed = true
	down.echo = false
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	var key_released := false
	var saw_moving := false
	for i in range(max_frames):
		if walker == null or not is_instance_valid(walker) or not walker.is_inside_tree() or not walker.can_process() or not walker.is_visible_in_tree():
			break
		walker._process(1.0 / 60.0)
		if mm != null and is_instance_valid(mm):
			mm._process(1.0 / 60.0)
		if not is_instance_valid(walker) or not walker.is_inside_tree() or not walker.can_process() or not walker.is_visible_in_tree():
			break
		if walker._state == PlayerWalker.State.MOVING:
			saw_moving = true
			if not key_released:
				var up := InputEventKey.new()
				up.keycode = kc
				up.physical_keycode = kc
				up.pressed = false
				up.echo = false
				Input.parse_input_event(up)
				Input.flush_buffered_events()
				key_released = true
		elif saw_moving and walker._state == PlayerWalker.State.IDLE:
			break
		elif i >= 12 and not saw_moving and walker._state == PlayerWalker.State.IDLE:
			break
	if not key_released:
		var up2 := InputEventKey.new()
		up2.keycode = kc
		up2.physical_keycode = kc
		up2.pressed = false
		up2.echo = false
		Input.parse_input_event(up2)
		Input.flush_buffered_events()
		if walker != null and is_instance_valid(walker) and walker.is_inside_tree():
			walker._process(1.0 / 60.0)


func _find_enterable_door(mv: Node, area_id: String) -> Vector2i:
	var grid: CaricatureWalkerGrid = mv.call("get_walker_grid") as CaricatureWalkerGrid
	var comp: Dictionary = mv._caricature_compiled_by_area.get(area_id, {}) as Dictionary
	for d_v in comp.get("doors", []):
		if d_v is Dictionary:
			var dd := d_v as Dictionary
			if str(dd.get("interior", "")).is_empty():
				continue
			var dl := Vector2i(int(dd.get("x", -1)), int(dd.get("y", -1)) + 1)
			var dg := CaricatureWalkerGrid.local_to_global(comp, dl.x, dl.y)
			var dev: Dictionary = grid.evaluate_step(dg.x, dg.y, Vector2i(0, -1))
			if str(dev.get("action", "")) == "door":
				return dl
	return Vector2i(-1, -1)


func _find_seam(grid: CaricatureWalkerGrid, from_aid: String, to_aid: String) -> Dictionary:
	for s_v in grid.get_all_seams():
		if s_v is Dictionary:
			var s := s_v as Dictionary
			if str(s.get("from_area_id", "")) == from_aid and str(s.get("to_area_id", "")) == to_aid:
				return s
	return {}


static func _stub_species(dex: int) -> Dictionary:
	return {
		"dex": dex,
		"types": ["normal"],
		"gender_rate": 4,
		"capture_rate": 255,
		"base_exp": 64,
		"growth_rate_id": 2,
		"abilities": [50],
		"hidden_ability_id": 0,
		"base_stats": {"hp": 50, "atk": 55, "def": 45, "spa": 45, "spd": 45, "spe": 45},
		"ev_yield": {"hp": 0, "atk": 1, "def": 0, "spa": 0, "spd": 0, "spe": 0},
	}


static func _stub_move(mid: int) -> Dictionary:
	return {
		"id": mid,
		"type": "normal",
		"damage_class": "physical",
		"power": 40,
		"accuracy": 100,
		"pp": 35,
		"priority": 0,
		"target": "selected-pokemon",
	}


func _test_1_files() -> bool:
	var mm := _mm()
	if mm == null:
		return _fail("files", "MapMusic autoload missing")
	if not FileAccess.file_exists(MANIFEST_PATH):
		return _fail("files", "missing manifest at %s" % MANIFEST_PATH)
	var raw_txt := FileAccess.get_file_as_string(MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(raw_txt)
	if not (parsed is Dictionary):
		return _fail("files", "manifest JSON did not parse to Dictionary")
	var doc := parsed as Dictionary
	var tracks: Array = doc.get("tracks", []) as Array
	if tracks.size() != 35:
		return _fail("files", "expected 35 tracks, got %d" % tracks.size())
	var cfg := get_node_or_null("/root/Config")
	if cfg == null or not is_equal_approx(float(cfg.get("music_volume")), 1.0):
		return _fail("files", "Config.music_volume expected 1.0, got %s" % str(cfg.get("music_volume") if cfg != null else null))

	for t_v in tracks:
		var t := t_v as Dictionary
		var tid := str(t.get("id", ""))
		var rel_file := str(t.get("file", ""))
		var exp_sha := str(t.get("sha256", ""))
		var exp_bytes := int(t.get("bytes", 0))
		var exp_frames := int(t.get("frames", 0))
		var exp_loop_begin := int(t.get("loop_begin", 0))
		var res_p := MUSIC_DIR + rel_file
		if not FileAccess.file_exists(res_p):
			return _fail("files", "missing audio file %s" % res_p)
		var f_bytes := FileAccess.get_file_as_bytes(res_p)
		if f_bytes.size() != exp_bytes:
			return _fail("files", "byte size mismatch for %s: %d != %d" % [rel_file, f_bytes.size(), exp_bytes])
		var act_sha := FileAccess.get_sha256(res_p)
		if act_sha != exp_sha:
			return _fail("files", "sha256 mismatch for %s: %s != %s" % [rel_file, act_sha, exp_sha])
		var st_v: Variant = mm.call("get_stream", tid)
		if not (st_v is AudioStreamOggVorbis):
			return _fail("files", "get_stream('%s') did not return AudioStreamOggVorbis" % tid)
		var st := st_v as AudioStreamOggVorbis
		var exp_len := float(exp_frames) / 48000.0
		if absf(st.get_length() - exp_len) > 0.002:
			return _fail("files", "length mismatch for %s: %.6f vs %.6f" % [tid, st.get_length(), exp_len])
		if not st.loop:
			return _fail("files", "loop not enabled on %s" % tid)
		if absf(st.loop_offset * 48000.0 - float(exp_loop_begin)) > 0.5:
			return _fail("files", "loop_offset mismatch for %s: %.3f vs %d" % [tid, st.loop_offset * 48000.0, exp_loop_begin])

	if mm.call("get_stream", "nonexistent_track_xyz") != null:
		return _fail("files", "unknown track id must return null stream")
	return _assert_headless_silent("files", mm)


func _test_2_lookups() -> bool:
	var mm := _mm()
	if mm == null:
		return _fail("lookups", "MapMusic autoload missing")
	for aid in DC_AREA_TRACKS.keys():
		var got := str(mm.call("theme_for_area", "city:washington-dc", aid))
		var exp := str(DC_AREA_TRACKS[aid])
		if got != exp:
			return _fail("lookups", "theme_for_area(%s) = '%s', expected '%s'" % [aid, got, exp])
	if str(mm.call("theme_for_area", "city:washington-dc", "route:washington-dc:connecticut-avenue")) != "":
		return _fail("lookups", "route area must return ''")
	if str(mm.call("theme_for_area", "city:boston", "hood:boston:x")) != "boston":
		return _fail("lookups", "synthetic city:boston hood must return 'boston'")
	if str(mm.call("theme_for_area", "city:boston", "route:boston:main-st")) != "":
		return _fail("lookups", "route in one-theme city must return ''")
	if str(mm.call("theme_for_area", "site:yellowstone", "")) != "":
		return _fail("lookups", "park must return ''")
	if str(mm.call("theme_for_home", "city:washington-dc")) != "camp_wilson_waypost":
		return _fail("lookups", "theme_for_home(DC) must return 'camp_wilson_waypost'")
	if str(mm.call("theme_for_home", "city:boston")) != "boston":
		return _fail("lookups", "theme_for_home(Boston) must return 'boston'")
	if str(mm.call("theme_for_home", "")) != "":
		return _fail("lookups", "theme_for_home('') must return ''")
	return true


func _test_3_fades() -> bool:
	var mm := _mm()
	if mm == null:
		return _fail("fades", "MapMusic autoload missing")
	mm.call("stop_all")
	var s0 := int(mm.call("get_start_count"))

	# Start A from silence -> immediate at 1.0
	mm.call("on_area", "city:washington-dc", "camp:washington-dc", "warp")
	if str(mm.call("get_playing_id")) != "camp_wilson_waypost" or str(mm.call("get_target_id")) != "camp_wilson_waypost":
		return _fail("fades", "initial start failed")
	if int(mm.call("get_fade_step")) != 0 or not is_equal_approx(float(mm.call("get_volume_linear")), 1.0):
		return _fail("fades", "initial volume/step wrong")
	if int(mm.call("get_start_count")) != s0 + 1:
		return _fail("fades", "start_count did not increment on first start")

	# Walk fade A -> B (128f = 16 x 8)
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:national-mall", "walk")
	if str(mm.call("get_target_id")) != "national_mall" or str(mm.call("get_playing_id")) != "camp_wilson_waypost":
		return _fail("fades", "walk fade should keep A playing while targeting B")
	mm.call("step_frames", 7)
	if int(mm.call("get_fade_step")) != 0 or not is_equal_approx(float(mm.call("get_volume_linear")), 1.0):
		return _fail("fades", "after 7 frames volume expected 1.0, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 1) # total 8
	if int(mm.call("get_fade_step")) != 1 or not is_equal_approx(float(mm.call("get_volume_linear")), 15.0 / 16.0):
		return _fail("fades", "after 8 frames volume expected 15/16, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 56) # total 64
	if int(mm.call("get_fade_step")) != 8 or not is_equal_approx(float(mm.call("get_volume_linear")), 8.0 / 16.0):
		return _fail("fades", "after 64 frames volume expected 8/16, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 63) # total 127
	if int(mm.call("get_fade_step")) != 15 or not is_equal_approx(float(mm.call("get_volume_linear")), 1.0 / 16.0):
		return _fail("fades", "after 127 frames volume expected 1/16, got %s" % str(mm.call("get_volume_linear")))
	if str(mm.call("get_playing_id")) != "camp_wilson_waypost" or int(mm.call("get_start_count")) != s0 + 1:
		return _fail("fades", "B must not start before frame 128")
	mm.call("step_frames", 1) # total 128
	if str(mm.call("get_playing_id")) != "national_mall" or int(mm.call("get_fade_step")) != 0 or not is_equal_approx(float(mm.call("get_volume_linear")), 1.0):
		return _fail("fades", "after 128 frames B should be playing at 1.0")
	if int(mm.call("get_start_count")) != s0 + 2:
		return _fail("fades", "start_count should have risen by 1 after 128f walk fade")

	# Warp fade B -> A (64f = 16 x 4)
	mm.call("on_area", "city:washington-dc", "camp:washington-dc", "warp")
	mm.call("step_frames", 3)
	if not is_equal_approx(float(mm.call("get_volume_linear")), 1.0):
		return _fail("fades", "warp after 3f should be 1.0")
	mm.call("step_frames", 1) # total 4
	if not is_equal_approx(float(mm.call("get_volume_linear")), 15.0 / 16.0):
		return _fail("fades", "warp after 4f should be 15/16")
	mm.call("step_frames", 28) # total 32
	if not is_equal_approx(float(mm.call("get_volume_linear")), 8.0 / 16.0):
		return _fail("fades", "warp after 32f should be 8/16")
	mm.call("step_frames", 31) # total 63
	if not is_equal_approx(float(mm.call("get_volume_linear")), 1.0 / 16.0) or str(mm.call("get_playing_id")) != "national_mall":
		return _fail("fades", "warp after 63f should still be fading B at 1/16")
	mm.call("step_frames", 1) # total 64
	if str(mm.call("get_playing_id")) != "camp_wilson_waypost" or int(mm.call("get_start_count")) != s0 + 3:
		return _fail("fades", "warp after 64f should start A")

	# 60 Hz _process delta tick verification
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:dupont-circle", "warp")
	mm._process(8.0 / 60.0 + 0.0001)
	if int(mm.call("get_fade_step")) != 2:
		return _fail("fades", "_process 8/60s should advance 8 frames (step 2), got %s" % str(mm.call("get_fade_step")))
	mm._process(56.0 / 60.0 + 0.0001)
	if str(mm.call("get_playing_id")) != "dupont_circle":
		return _fail("fades", "_process remaining 56/60s should complete warp fade")

	return _assert_headless_silent("fades", mm)


func _test_4_same_theme_and_route() -> bool:
	var mm := _mm()
	if mm == null:
		return _fail("route", "MapMusic autoload missing")
	mm.call("stop_all")
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:dupont-circle", "warp")
	var s_before := int(mm.call("get_start_count"))
	mm.call("on_area", "city:washington-dc", "route:washington-dc:connecticut-avenue#1", "walk")
	mm.call("step_frames", 16)
	if str(mm.call("get_playing_id")) != "dupont_circle" or int(mm.call("get_fade_step")) != 0:
		return _fail("route", "entering route must keep dupont_circle untouched")
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:dupont-circle", "walk")
	mm.call("step_frames", 16)
	if str(mm.call("get_playing_id")) != "dupont_circle" or int(mm.call("get_start_count")) != s_before:
		return _fail("route", "A -> route -> A must neither fade nor restart")
	return _assert_headless_silent("route", mm)


func _test_5_change_during_fade() -> bool:
	var mm := _mm()
	if mm == null:
		return _fail("mid_fade", "MapMusic autoload missing")
	mm.call("stop_all")
	mm.call("on_area", "city:washington-dc", "camp:washington-dc", "warp")
	var s0 := int(mm.call("get_start_count"))

	# A fading to B; at f40 comes C -> at f128 C starts, B never starts
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:national-mall", "walk")
	mm.call("step_frames", 40)
	if int(mm.call("get_fade_step")) != 5 or not is_equal_approx(float(mm.call("get_volume_linear")), 11.0 / 16.0):
		return _fail("mid_fade", "at frame 40 expected step 5 vol 11/16")
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:dupont-circle", "walk")
	if str(mm.call("get_target_id")) != "dupont_circle" or str(mm.call("get_playing_id")) != "camp_wilson_waypost":
		return _fail("mid_fade", "C should replace B as target while A keeps fading")
	mm.call("step_frames", 87) # total 127
	if str(mm.call("get_playing_id")) != "camp_wilson_waypost" or int(mm.call("get_start_count")) != s0:
		return _fail("mid_fade", "C should not start at frame 127")
	mm.call("step_frames", 1) # total 128
	if str(mm.call("get_playing_id")) != "dupont_circle" or int(mm.call("get_start_count")) != s0 + 1:
		return _fail("mid_fade", "at frame 128 C should start and B must never have started")

	# Also verify returning to fading-out theme before fade finishes restarts it at frame 128
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:national-mall", "walk")
	mm.call("step_frames", 40)
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:dupont-circle", "walk")
	mm.call("step_frames", 88)
	if str(mm.call("get_playing_id")) != "dupont_circle" or int(mm.call("get_start_count")) != s0 + 2:
		return _fail("mid_fade", "returning to fading theme during fade should restart it at fade end")
	return _assert_headless_silent("mid_fade", mm)


func _test_6_battle() -> bool:
	var mm := _mm()
	if mm == null:
		return _fail("battle", "MapMusic autoload missing")
	mm.call("stop_all")
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:national-mall", "warp")
	var s0 := int(mm.call("get_start_count"))
	mm.call("on_battle_start")
	if str(mm.call("get_playing_id")) != "" or not is_equal_approx(float(mm.call("get_volume_linear")), 0.0):
		return _fail("battle", "on_battle_start must stop map music immediately")
	mm.call("on_battle_end")
	if str(mm.call("get_playing_id")) != "national_mall" or not is_equal_approx(float(mm.call("get_volume_linear")), 1.0) or int(mm.call("get_start_count")) != s0 + 1:
		return _fail("battle", "on_battle_end must restart area theme from 0.0 at 1.0")
	mm.call("stop_all")
	if str(mm.call("get_playing_id")) != "" or str(mm.call("get_target_id")) != "":
		return _fail("battle", "stop_all must clear playing and target")
	# Also verify Config.music_volume scaling & -80 dB silence floor on MusicPlayer
	var cfg := get_node_or_null("/root/Config")
	var player: AudioStreamPlayer = mm.call("get_player") as AudioStreamPlayer
	mm.call("on_area", "city:washington-dc", "camp:washington-dc", "warp")
	cfg.set("music_volume", 0.5)
	mm.call("on_battle_end")
	if absf(player.volume_db - linear_to_db(0.5)) > 0.05:
		cfg.set("music_volume", 1.0)
		return _fail("battle", "music_volume=0.5 expected %.2f dB, got %.2f dB" % [linear_to_db(0.5), player.volume_db])
	cfg.set("music_volume", 0.0)
	mm.call("on_battle_end")
	if absf(player.volume_db - (-80.0)) > 0.05:
		cfg.set("music_volume", 1.0)
		return _fail("battle", "music_volume=0.0 expected -80.0 dB, got %.2f dB" % player.volume_db)
	cfg.set("music_volume", 1.0)
	mm.call("stop_all")
	return _assert_headless_silent("battle", mm)


func _test_7_home_and_rom() -> bool:
	var mm := _mm()
	if mm == null:
		return _fail("home", "MapMusic autoload missing")
	mm.call("stop_all")
	_reset_db("") # No starter city chosen yet
	var m: Node2D = MainScript.new()
	m.set_meta("skip_ready_boot", true)
	add_child(m)

	# The title of a save with no home plays a built city's tune; once the home is chosen, the home city's (Decision 170)
	if m.open_title_screen(AssetDBRef.DEFAULT_CACHE_DIR, true) == null or str(mm.call("get_playing_id")) != str(mm.call("theme_for_home", JourneyService.tune_city(DB))):
		_cleanup([m])
		return _fail("home", "the title should play %s's tune, plays '%s'" % [JourneyService.tune_city(DB), str(mm.call("get_playing_id"))])
	mm.call("stop_all")
	if not JourneyService.choose_home(DB, "city:washington-dc") or m.open_home_hub(AssetDBRef.DEFAULT_CACHE_DIR, true) == null:
		_cleanup([m])
		return _fail("home", "choosing Washington DC or opening Home failed")
	if str(mm.call("get_playing_id")) != "camp_wilson_waypost" or not is_equal_approx(float(mm.call("get_volume_linear")), 1.0):
		_cleanup([m])
		return _fail("home", "Home must start its city's tune, camp_wilson_waypost")

	# Hook #6: ROM screen stops map music
	m.open_rom_screen("user://test/map_music_rom_cache", "user://test/map_music_rom.cfg", true)
	if str(mm.call("get_playing_id")) != "" or str(mm.call("get_target_id")) != "":
		_cleanup([m])
		return _fail("home", "open_rom_screen must call MapMusic.stop_all()")

	# Returning Home from National Mall (with DC starter) fades 64f to camp_wilson_waypost
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:national-mall", "warp")
	m.open_home_hub(AssetDBRef.DEFAULT_CACHE_DIR, true)
	if str(mm.call("get_target_id")) != "camp_wilson_waypost":
		_cleanup([m])
		return _fail("home", "open_home_hub from national_mall should target camp_wilson_waypost")
	mm.call("step_frames", 64)
	if str(mm.call("get_playing_id")) != "camp_wilson_waypost":
		_cleanup([m])
		return _fail("home", "open_home_hub 64f warp fade did not switch to camp_wilson_waypost")

	if not _assert_headless_silent("home", mm):
		_cleanup([m])
		return false
	_cleanup([m])
	return true


func _test_8_headless_silent() -> bool:
	var mm := _mm()
	if mm == null:
		return _fail("headless", "MapMusic autoload missing")
	return _assert_headless_silent("headless", mm)


func _test_9_real_map_keys() -> bool:
	var mm := _mm()
	if mm == null:
		return _fail("real_map", "MapMusic autoload missing")
	mm.call("stop_all")
	_reset_db("city:washington-dc")
	var now := int(Time.get_unix_time_from_system())
	DB.upsert_neighbourhood_state("hood:washington-dc:national-mall", "city:washington-dc", 2, "pick", now)
	DB.upsert_neighbourhood_state("hood:washington-dc:tidal-basin", "city:washington-dc", 2, "pick", now)
	DB.upsert_neighbourhood_state("hood:washington-dc:dupont-circle", "city:washington-dc", 2, "pick", now)
	DB.upsert_neighbourhood_state("route:washington-dc:monument-grounds", "city:washington-dc", 1, "route", now)

	# Seed 1 able party mon so wild battle handoff test works
	var rng := RandomNumberGenerator.new()
	rng.seed = 17301
	var p0 := PokemonRef.generate_wild(19, 12, rng, {"uid": "mm_p0", "species_data": _stub_species(19), "move_lookup": Callable(self, "_stub_move"), "learnset": []})
	p0.moves = [{"move_id": 33, "pp": 35, "pp_max": 35}]
	p0.recalc_stats(_stub_species(19))
	p0.current_hp = int(p0.stats["hp"])
	DB.save_pokemon_instance(p0)
	DB.set_party_slots([p0.uid])
	DB.save_battle_settings({"starter_chosen": 1, "starter_dex": 19})

	var m: Node2D = MainScript.new()
	m.set_meta("skip_ready_boot", true)
	add_child(m)

	# 9a. HomeHub -> KEY_ENTER opens TownMap -> click DC marker -> Distort into DC ("warp")
	var hub: Node = m.open_home_hub(AssetDBRef.DEFAULT_CACHE_DIR, true)
	if hub == null:
		_cleanup([m])
		return _fail("real_map", "open_home_hub failed")
	mm.call("stop_all") # Clear Home theme to prove Distort initial "warp" connects BEFORE enable_walk_mode
	_tap_key(KEY_X)       # Home's menu opens on DISTORT
	_tap_key(KEY_ENTER)
	var tm := m.get_node_or_null("TownMap")
	_flush_queued(m)
	if tm == null:
		_cleanup([m])
		return _fail("real_map", "KEY_ENTER on HomeHub Distort button did not open TownMap")
	var dc_btn: Button = tm.call("get_marker", "city:washington-dc") as Button
	if dc_btn == null or dc_btn.disabled:
		_cleanup([m])
		return _fail("real_map", "TownMap DC marker missing or disabled")
	dc_btn.pressed.emit()
	_flush_queued(m)

	var mv: Node = null
	for ch in m.get_children():
		if ch.name.begins_with("MapViewer"):
			mv = ch
			break
	if mv == null:
		_cleanup([m])
		return _fail("real_map", "MapViewer missing after TownMap DC Distort")
	if not mv.has_signal("walk_area_changed"):
		_cleanup([m])
		return _fail("real_map", "MapViewer missing walk_area_changed signal")
	if str(mv.get("_active_place_id")) != "city:washington-dc":
		_cleanup([m])
		return _fail("real_map", "expected _active_place_id == 'city:washington-dc', got '%s'" % str(mv.get("_active_place_id")))
	if str(mm.call("get_target_id")) != "camp_wilson_waypost" or str(mm.call("get_playing_id")) != "camp_wilson_waypost":
		_cleanup([m])
		return _fail("real_map", "Distort into DC missed initial camp_wilson_waypost warp (target=%s playing=%s)" % [str(mm.call("get_target_id")), str(mm.call("get_playing_id"))])

	# Record live walk_area_changed signals from here on
	var sig_events: Array[Array] = []
	mv.connect("walk_area_changed", func(pid: String, aid: String, how: String): sig_events.append([pid, aid, how]))

	# 9b. Board warp from Camp to National Mall ("warp")
	var board: Control = mv.call("open_board") as Control
	if board == null:
		_cleanup([m])
		return _fail("real_map", "open_board failed")
	board.call("_on_go_pressed", "hood:washington-dc:national-mall")
	if sig_events.is_empty() or sig_events[-1] != ["city:washington-dc", "hood:washington-dc:national-mall", "warp"]:
		_cleanup([m])
		return _fail("real_map", "board warp did not emit expected walk_area_changed: %s" % str(sig_events))
	if str(mm.call("get_target_id")) != "national_mall":
		_cleanup([m])
		return _fail("real_map", "board warp did not target national_mall")
	mm.call("step_frames", 64)
	if str(mm.call("get_playing_id")) != "national_mall":
		_cleanup([m])
		return _fail("real_map", "64f warp to national_mall did not finish")

	# 9c. Real key walk from National Mall -> Monument Grounds route (no change) -> Tidal Basin ("walk", 128f fade)
	var grid: CaricatureWalkerGrid = mv.call("get_walker_grid") as CaricatureWalkerGrid
	var walker: PlayerWalker = mv.call("get_player_walker") as PlayerWalker
	var quiet_rng := RandomNumberGenerator.new()
	for s in range(1, 500):
		quiet_rng.seed = s
		if quiet_rng.randf() >= 0.90:
			quiet_rng.seed = s
			break
	mv.call("set_encounter_rng_for_test", quiet_rng, Callable(self, "_stub_species"), Callable(self, "_stub_move"))

	var seam_nm_mg := _find_seam(grid, "hood:washington-dc:national-mall", "route:washington-dc:monument-grounds#1")
	var seam_mg_tb := _find_seam(grid, "route:washington-dc:monument-grounds#1", "hood:washington-dc:tidal-basin")
	if seam_nm_mg.is_empty() or seam_mg_tb.is_empty():
		_cleanup([m])
		return _fail("real_map", "missing National Mall <-> Monument Grounds <-> Tidal Basin seams")
	var nm_comp: Dictionary = mv._caricature_compiled_by_area["hood:washington-dc:national-mall"]
	var from_nm_g: Vector2i = seam_nm_mg["from_global"]
	var from_nm_l := CaricatureWalkerGrid.global_to_local(nm_comp, from_nm_g.x, from_nm_g.y)
	var dir_nm_mg: Vector2i = seam_nm_mg["dir"]
	mv.call("place_player_in_area", "hood:washington-dc:national-mall", from_nm_l, "S", false)
	sig_events.clear()
	var s_route := int(mm.call("get_start_count"))
	_hold_key_step(walker, mm, dir_nm_mg)
	if str(mv.call("get_current_walk_area_id")) != "route:washington-dc:monument-grounds#1":
		_cleanup([m])
		return _fail("real_map", "real key walk onto Monument Grounds failed: area=%s" % str(mv.call("get_current_walk_area_id")))
	if sig_events.is_empty() or sig_events[-1] != ["city:washington-dc", "route:washington-dc:monument-grounds#1", "walk"]:
		_cleanup([m])
		return _fail("real_map", "walk onto route did not emit expected signal: %s" % str(sig_events))
	if str(mm.call("get_playing_id")) != "national_mall" or str(mm.call("get_target_id")) != "national_mall" or int(mm.call("get_start_count")) != s_route:
		_cleanup([m])
		return _fail("real_map", "walking onto route must not change or restart national_mall")

	# Walk back onto National Mall -> still no change/restart
	var seam_mg_nm := _find_seam(grid, "route:washington-dc:monument-grounds#1", "hood:washington-dc:national-mall")
	_hold_key_step(walker, mm, seam_mg_nm["dir"] as Vector2i)
	if str(mv.call("get_current_walk_area_id")) != "hood:washington-dc:national-mall" or int(mm.call("get_start_count")) != s_route:
		_cleanup([m])
		return _fail("real_map", "walking back from route to National Mall failed (area=%s starts=%d expected=%d)" % [str(mv.call("get_current_walk_area_id")), int(mm.call("get_start_count")), s_route])

	# Step onto route seam leading into Tidal Basin, then walk into Tidal Basin
	var mg_comp: Dictionary = mv._caricature_compiled_by_area["route:washington-dc:monument-grounds#1"]
	var from_mg_g: Vector2i = seam_mg_tb["from_global"]
	var from_mg_l := CaricatureWalkerGrid.global_to_local(mg_comp, from_mg_g.x, from_mg_g.y)
	mv.call("place_player_in_area", "route:washington-dc:monument-grounds#1", from_mg_l, "S", false)
	sig_events.clear()
	_hold_key_step(walker, mm, seam_mg_tb["dir"] as Vector2i)
	if str(mv.call("get_current_walk_area_id")) != "hood:washington-dc:tidal-basin":
		_cleanup([m])
		return _fail("real_map", "real key walk into Tidal Basin failed: area=%s" % str(mv.call("get_current_walk_area_id")))
	if sig_events.is_empty() or sig_events[-1] != ["city:washington-dc", "hood:washington-dc:tidal-basin", "walk"]:
		_cleanup([m])
		return _fail("real_map", "walk into Tidal Basin did not emit expected signal: %s" % str(sig_events))
	if str(mm.call("get_target_id")) != "tidal_basin":
		_cleanup([m])
		return _fail("real_map", "walking into Tidal Basin did not target tidal_basin")
	mm.call("step_frames", 128)
	if str(mm.call("get_playing_id")) != "tidal_basin":
		_cleanup([m])
		return _fail("real_map", "128f walk fade to tidal_basin did not finish")

	# 9d. Real key through a house door and back -> no change, no restart
	var door_front := _find_enterable_door(mv, str(mv.call("get_current_walk_area_id")))
	if door_front.x < 0:
		mv.call("place_player_in_area", "hood:washington-dc:dupont-circle", Vector2i(-1, -1), "S", false)
		mm.call("step_frames", 64)
		door_front = _find_enterable_door(mv, "hood:washington-dc:dupont-circle")
	if door_front.x < 0:
		_cleanup([m])
		return _fail("real_map", "no enterable doors found in DC test neighbourhood")
	var pre_door_track := str(mm.call("get_playing_id"))
	var pre_door_starts := int(mm.call("get_start_count"))
	mv.call("place_player_in_area", str(mv.call("get_current_walk_area_id")), door_front, "N", false)
	_hold_key_step(walker, mm, Vector2i(0, -1))
	var iv := m.get_node_or_null("InteriorView")
	if iv == null:
		_cleanup([m])
		return _fail("real_map", "real key walk north into door did not open InteriorView")
	if str(mm.call("get_playing_id")) != pre_door_track or str(mm.call("get_target_id")) != pre_door_track or int(mm.call("get_start_count")) != pre_door_starts:
		_cleanup([m])
		return _fail("real_map", "entering building must not change or restart map music")

	# Persist indoor session before exiting to test Hook #7 after exit
	iv.call("persist_indoor_session")

	# Exit building with real KEY_DOWN onto exit mat
	var iv_walker: PlayerWalker = iv.call("get_player_walker") as PlayerWalker
	_hold_key_step(iv_walker, mm, Vector2i(0, 1))
	_flush_queued(m)
	if m.get_node_or_null("InteriorView") != null and is_instance_valid(m.get_node_or_null("InteriorView")) and not m.get_node_or_null("InteriorView").is_queued_for_deletion():
		_cleanup([m])
		return _fail("real_map", "real key walk south out of InteriorView did not exit")
	if str(mm.call("get_playing_id")) != pre_door_track or str(mm.call("get_target_id")) != pre_door_track or int(mm.call("get_start_count")) != pre_door_starts:
		_cleanup([m])
		return _fail("real_map", "exiting building must not change or restart map music")

	# 9e. Lamp trip via real KEY_ENTER facing lamp -> "warp"
	var cur_aid := str(mv.call("get_current_walk_area_id"))
	var cur_comp: Dictionary = mv._caricature_compiled_by_area[cur_aid]
	var lamp_l: Vector2i = cur_comp.get("lamp", Vector2i(-1, -1))
	mv.call("place_player_in_area", cur_aid, Vector2i(lamp_l.x, lamp_l.y + 1), "N", false)
	_tap_key(KEY_ENTER)
	if mv._lamp_menu == null or not mv._lamp_menu.visible:
		_cleanup([m])
		return _fail("real_map", "real KEY_ENTER at lamp did not open LampMenu")
	sig_events.clear()
	if not bool(mv._lamp_menu.call("select_destination", "hood:washington-dc:dupont-circle")):
		_cleanup([m])
		return _fail("real_map", "LampMenu failed to select dupont-circle")
	if sig_events.is_empty() or sig_events[-1] != ["city:washington-dc", "hood:washington-dc:dupont-circle", "warp"]:
		_cleanup([m])
		return _fail("real_map", "lamp trip did not emit expected warp signal: %s" % str(sig_events))
	if str(mm.call("get_target_id")) != "dupont_circle":
		_cleanup([m])
		return _fail("real_map", "lamp trip did not target dupont_circle")
	mm.call("step_frames", 64)
	if str(mm.call("get_playing_id")) != "dupont_circle":
		_cleanup([m])
		return _fail("real_map", "64f lamp warp fade did not switch to dupont_circle")

	# 9f. Battle start & resume hooks (#4 headless skip_transition & #5)
	var pre_bat_starts := int(mm.call("get_start_count"))
	var stub_wild := PokemonRef.generate_wild(19, 5, rng, {"uid": "mm_w0", "species_data": _stub_species(19), "move_lookup": Callable(self, "_stub_move"), "learnset": []})
	var bres: Dictionary = m.start_walking_wild_battle(mv, {"wild_instance": stub_wild, "skip_transition": true, "no_rom": true})
	if not bool(bres.get("ok", false)):
		_cleanup([m])
		return _fail("real_map", "start_walking_wild_battle failed: %s" % str(bres))
	if str(mm.call("get_playing_id")) != "":
		_cleanup([m])
		return _fail("real_map", "headless wild battle start did not stop map music")
	var bs: Node = m.get_active_battle_scene()
	if bs != null:
		bs.call("_submit_choice", "run")
	if m.is_battle_handoff_active():
		# Drain dialogue/end fade if battle scene awaits frame ticks
		for _j in range(120):
			if not m.is_battle_handoff_active():
				break
			var abs_node: Node = m.get_active_battle_scene()
			if abs_node == null or not is_instance_valid(abs_node):
				break
			abs_node.call("_process", 0.1)
			var sm: Dictionary = abs_node.call("get_submenus_state") as Dictionary
			if bool(sm.get("dialogue_open", false)) or bool(abs_node.call("is_animating")):
				_tap_key(KEY_ENTER)
	if str(mm.call("get_playing_id")) != "dupont_circle" or int(mm.call("get_start_count")) != pre_bat_starts + 1:
		_cleanup([m])
		return _fail("real_map", "battle end did not restart dupont_circle (playing=%s)" % str(mm.call("get_playing_id")))

	# 9g. Hook #7: Resume inside a building starts its street's theme
	# Re-enter a door and persist indoor session cleanly before closing m
	var dc_door_front := _find_enterable_door(mv, "hood:washington-dc:dupont-circle")
	if dc_door_front.x < 0:
		_cleanup([m])
		return _fail("real_map", "no enterable door found in dupont-circle")
	mv.call("place_player_in_area", "hood:washington-dc:dupont-circle", dc_door_front, "N", false)
	_hold_key_step(walker, mm, Vector2i(0, -1))
	var iv_save := m.get_node_or_null("InteriorView")
	if iv_save == null:
		_cleanup([m])
		return _fail("real_map", "could not re-enter door for indoor resume test")
	iv_save.call("persist_indoor_session")
	remove_child(m)
	m.free()
	DB.close()
	DB.init_db()
	mm.call("stop_all")

	var m2: Node2D = MainScript.new()
	m2.set_meta("skip_ready_boot", true)
	add_child(m2)
	var resumed: Node = m2.resume_from_session(true)
	if not (resumed is InteriorViewRef):
		_cleanup([m2])
		return _fail("real_map", "resume_from_session did not resume inside InteriorView")
	if str(mm.call("get_playing_id")) != "dupont_circle" or str(mm.call("get_target_id")) != "dupont_circle":
		_cleanup([m2])
		return _fail("real_map", "indoor resume Hook #7 did not start street theme 'dupont_circle'")

	if not _assert_headless_silent("real_map", mm):
		_cleanup([m2])
		return false
	_cleanup([m2])
	return true


func _test_10_no_theme() -> bool:
	var mm := _mm()
	if mm == null:
		return _fail("no_theme", "MapMusic autoload missing")
	var ok := true

	# Vector 1: Warp into a park (64f = 16 x 4)
	var v1_ok := true
	mm.call("stop_all")
	mm.call("on_area", "city:washington-dc", "camp:washington-dc", "warp")
	var s1 := int(mm.call("get_start_count"))
	mm.call("on_area", "site:yellowstone", "site:yellowstone", "warp")
	mm.call("step_frames", 3)
	if not is_equal_approx(float(mm.call("get_volume_linear")), 1.0):
		v1_ok = _fail("no_theme:v1", "after 3f expected volume 1.0, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 1) # total 4
	if v1_ok and not is_equal_approx(float(mm.call("get_volume_linear")), 15.0 / 16.0):
		v1_ok = _fail("no_theme:v1", "after 4f expected volume 15/16, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 28) # total 32
	if v1_ok and not is_equal_approx(float(mm.call("get_volume_linear")), 8.0 / 16.0):
		v1_ok = _fail("no_theme:v1", "after 32f expected volume 8/16, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 31) # total 63
	if v1_ok and not is_equal_approx(float(mm.call("get_volume_linear")), 1.0 / 16.0):
		v1_ok = _fail("no_theme:v1", "after 63f expected volume 1/16, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 1) # total 64
	if v1_ok and (str(mm.call("get_playing_id")) != "" or not is_equal_approx(float(mm.call("get_volume_linear")), 0.0) or int(mm.call("get_start_count")) != s1):
		v1_ok = _fail("no_theme:v1", "after 64f expected silence (playing='', vol=0.0, starts=%d), got playing='%s' vol=%s starts=%d" % [s1, str(mm.call("get_playing_id")), str(mm.call("get_volume_linear")), int(mm.call("get_start_count"))])
	ok = v1_ok and ok

	# Vector 6 (run right after Vector 1 when Vector 1 reached silence): Battle in a silent place
	var v6_ok := true
	if not v1_ok:
		mm.call("stop_all")
		mm.call("on_area", "site:yellowstone", "site:yellowstone", "warp")
	var s6 := int(mm.call("get_start_count"))
	mm.call("on_battle_start")
	mm.call("on_battle_end")
	if str(mm.call("get_playing_id")) != "" or str(mm.call("get_target_id")) != "" or int(mm.call("get_start_count")) != s6:
		v6_ok = _fail("no_theme:v6", "battle in silent place must stay silent (playing='%s' target='%s')" % [str(mm.call("get_playing_id")), str(mm.call("get_target_id"))])
	ok = v6_ok and ok

	# Vector 2: On foot from National Mall into a park (128f = 16 x 8)
	var v2_ok := true
	mm.call("stop_all")
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:national-mall", "warp")
	var s2 := int(mm.call("get_start_count"))
	mm.call("on_area", "site:yellowstone", "site:yellowstone", "walk")
	mm.call("step_frames", 7)
	if not is_equal_approx(float(mm.call("get_volume_linear")), 1.0):
		v2_ok = _fail("no_theme:v2", "after 7f expected volume 1.0, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 1) # total 8
	if v2_ok and not is_equal_approx(float(mm.call("get_volume_linear")), 15.0 / 16.0):
		v2_ok = _fail("no_theme:v2", "after 8f expected volume 15/16, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 56) # total 64
	if v2_ok and not is_equal_approx(float(mm.call("get_volume_linear")), 8.0 / 16.0):
		v2_ok = _fail("no_theme:v2", "after 64f expected volume 8/16, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 63) # total 127
	if v2_ok and not is_equal_approx(float(mm.call("get_volume_linear")), 1.0 / 16.0):
		v2_ok = _fail("no_theme:v2", "after 127f expected volume 1/16, got %s" % str(mm.call("get_volume_linear")))
	mm.call("step_frames", 1) # total 128
	if v2_ok and (str(mm.call("get_playing_id")) != "" or not is_equal_approx(float(mm.call("get_volume_linear")), 0.0) or int(mm.call("get_start_count")) != s2):
		v2_ok = _fail("no_theme:v2", "after 128f expected silence (playing='', vol=0.0, starts=%d), got playing='%s' vol=%s starts=%d" % [s2, str(mm.call("get_playing_id")), str(mm.call("get_volume_linear")), int(mm.call("get_start_count"))])
	ok = v2_ok and ok

	# Vector 3: Silence, then a themed area starts immediately at 1.0
	var v3_ok := true
	if not v2_ok:
		mm.call("stop_all")
	var s3 := int(mm.call("get_start_count"))
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:national-mall", "warp")
	if str(mm.call("get_playing_id")) != "national_mall" or not is_equal_approx(float(mm.call("get_volume_linear")), 1.0) or int(mm.call("get_fade_step")) != 0 or int(mm.call("get_start_count")) != s3 + 1:
		v3_ok = _fail("no_theme:v3", "themed area from silence must start national_mall at 1.0 immediately (playing='%s' vol=%s starts=%d/%d)" % [str(mm.call("get_playing_id")), str(mm.call("get_volume_linear")), int(mm.call("get_start_count")), s3 + 1])
	ok = v3_ok and ok

	# Vector 4: A route still keeps the theme
	var v4_ok := true
	mm.call("stop_all")
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:dupont-circle", "warp")
	var s4 := int(mm.call("get_start_count"))
	mm.call("on_area", "city:washington-dc", "route:washington-dc:connecticut-avenue#1", "walk")
	mm.call("step_frames", 16)
	if int(mm.call("get_fade_step")) != 0 or not is_equal_approx(float(mm.call("get_volume_linear")), 1.0) or str(mm.call("get_playing_id")) != "dupont_circle" or int(mm.call("get_start_count")) != s4:
		v4_ok = _fail("no_theme:v4", "route must keep dupont_circle untouched (playing='%s' step=%d vol=%s)" % [str(mm.call("get_playing_id")), int(mm.call("get_fade_step")), str(mm.call("get_volume_linear"))])
	ok = v4_ok and ok

	# Vector 5: An empty area id in a place with no theme fades to silence after 64f
	var v5_ok := true
	mm.call("stop_all")
	mm.call("on_area", "city:washington-dc", "camp:washington-dc", "warp")
	var s5 := int(mm.call("get_start_count"))
	mm.call("on_area", "site:yellowstone", "", "warp")
	mm.call("step_frames", 64)
	if str(mm.call("get_playing_id")) != "" or not is_equal_approx(float(mm.call("get_volume_linear")), 0.0) or int(mm.call("get_start_count")) != s5:
		v5_ok = _fail("no_theme:v5", "empty area_id in park after 64f expected silence, got playing='%s' vol=%s" % [str(mm.call("get_playing_id")), str(mm.call("get_volume_linear"))])
	ok = v5_ok and ok

	# Vector 7: A change during the fade to silence
	var v7_ok := true
	mm.call("stop_all")
	mm.call("on_area", "city:washington-dc", "camp:washington-dc", "warp")
	var s7 := int(mm.call("get_start_count"))
	mm.call("on_area", "site:yellowstone", "site:yellowstone", "warp")
	mm.call("step_frames", 20)
	if int(mm.call("get_fade_step")) != 5 or not is_equal_approx(float(mm.call("get_volume_linear")), 11.0 / 16.0):
		v7_ok = _fail("no_theme:v7", "at frame 20 expected step 5 vol 11/16, got step %d vol %s" % [int(mm.call("get_fade_step")), str(mm.call("get_volume_linear"))])
	mm.call("on_area", "city:washington-dc", "hood:washington-dc:national-mall", "warp")
	mm.call("step_frames", 43) # total 63
	if v7_ok and (str(mm.call("get_playing_id")) != "camp_wilson_waypost" or not is_equal_approx(float(mm.call("get_volume_linear")), 1.0 / 16.0) or int(mm.call("get_start_count")) != s7):
		v7_ok = _fail("no_theme:v7", "at frame 63 expected camp still fading at 1/16, got playing='%s' vol=%s" % [str(mm.call("get_playing_id")), str(mm.call("get_volume_linear"))])
	mm.call("step_frames", 1) # total 64
	if v7_ok and (str(mm.call("get_playing_id")) != "national_mall" or not is_equal_approx(float(mm.call("get_volume_linear")), 1.0) or int(mm.call("get_start_count")) != s7 + 1):
		v7_ok = _fail("no_theme:v7", "at frame 64 expected national_mall at 1.0 (starts=%d), got playing='%s' vol=%s starts=%d" % [s7 + 1, str(mm.call("get_playing_id")), str(mm.call("get_volume_linear")), int(mm.call("get_start_count"))])
	ok = v7_ok and ok

	# Vector 8: All 19 DC areas in game/config/neighbourhoods.json keep exact theme_for_area mappings
	var v8_ok := true
	var nb_path := "res://config/neighbourhoods.json"
	var nb_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(nb_path))
	if not (nb_parsed is Dictionary):
		v8_ok = _fail("no_theme:v8", "could not parse %s" % nb_path)
	else:
		var dc_city: Dictionary = {}
		for c_v in (nb_parsed as Dictionary).get("cities", []):
			if c_v is Dictionary and str((c_v as Dictionary).get("place_id", "")) == "city:washington-dc":
				dc_city = c_v as Dictionary
				break
		if dc_city.is_empty():
			v8_ok = _fail("no_theme:v8", "city:washington-dc missing from neighbourhoods.json")
		else:
			var area_count := 0
			var camp_id := str((dc_city.get("camp", {}) as Dictionary).get("id", ""))
			if not camp_id.is_empty():
				area_count += 1
				var got_camp := str(mm.call("theme_for_area", "city:washington-dc", camp_id))
				if got_camp != str(DC_AREA_TRACKS.get(camp_id, "")):
					v8_ok = _fail("no_theme:v8", "camp theme mismatch for %s: '%s'" % [camp_id, got_camp])
			for h_v in dc_city.get("neighbourhoods", []):
				if h_v is Dictionary:
					var hid := str((h_v as Dictionary).get("id", ""))
					area_count += 1
					var got_h := str(mm.call("theme_for_area", "city:washington-dc", hid))
					if got_h != str(DC_AREA_TRACKS.get(hid, "")):
						v8_ok = _fail("no_theme:v8", "hood theme mismatch for %s: '%s'" % [hid, got_h])
			for r_v in dc_city.get("routes", []):
				if r_v is Dictionary:
					var rid := str((r_v as Dictionary).get("id", ""))
					area_count += 1
					var got_r := str(mm.call("theme_for_area", "city:washington-dc", rid))
					if got_r != "":
						v8_ok = _fail("no_theme:v8", "route %s expected '', got '%s'" % [rid, got_r])
			if area_count != 19:
				v8_ok = _fail("no_theme:v8", "expected 19 DC areas in neighbourhoods.json, got %d" % area_count)
	ok = v8_ok and ok

	mm.call("stop_all")
	return _assert_headless_silent("no_theme", mm) and ok


func _test_11_remade() -> bool:
	if not FileAccess.file_exists(MANIFEST_PATH):
		return _fail("remade", "missing manifest at %s" % MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not (parsed is Dictionary):
		return _fail("remade", "manifest JSON did not parse to Dictionary")
	var doc := parsed as Dictionary
	if int(doc.get("version", -1)) != 2:
		return _fail("remade", "expected manifest version 2, got %s" % str(doc.get("version")))
	var tracks_v: Variant = doc.get("tracks", [])
	if not (tracks_v is Array):
		return _fail("remade", "manifest tracks missing")
	var seen_gap_filled: Array[String] = []
	for t_v in (tracks_v as Array):
		if not (t_v is Dictionary):
			continue
		var t := t_v as Dictionary
		var tid := str(t.get("id", ""))
		var prov := t.get("provenance", {}) as Dictionary
		var has_gf := prov.has("gap_fill")
		if GAP_FILLED.has(tid):
			if not has_gf:
				return _fail("remade", "missing provenance.gap_fill for %s" % tid)
			var gf := str(prov.get("gap_fill", ""))
			if not gf.begins_with("Decision 132:"):
				return _fail("remade", "provenance.gap_fill for %s does not start with 'Decision 132:': %s" % [tid, gf])
			var appr := str(prov.get("approval", ""))
			if appr.find("Decision 132 (2026-12-10)") < 0:
				return _fail("remade", "provenance.approval for %s missing 'Decision 132 (2026-12-10)'" % tid)
			seen_gap_filled.append(tid)
		else:
			if has_gf:
				return _fail("remade", "unexpected provenance.gap_fill on unchanged track %s" % tid)
	if seen_gap_filled.size() != GAP_FILLED.size():
		return _fail("remade", "expected %d GAP_FILLED tracks in manifest, saw %d" % [GAP_FILLED.size(), seen_gap_filled.size()])
	return true


func run_test() -> bool:
	var ok := true
	ok = _test_1_files() and ok
	ok = _test_2_lookups() and ok
	ok = _test_3_fades() and ok
	ok = _test_4_same_theme_and_route() and ok
	ok = _test_5_change_during_fade() and ok
	ok = _test_6_battle() and ok
	ok = _test_7_home_and_rom() and ok
	ok = _test_8_headless_silent() and ok
	ok = _test_9_real_map_keys() and ok
	ok = _test_10_no_theme() and ok
	ok = _test_11_remade() and ok
	if ok:
		var mm := _mm()
		print("MAP_MUSIC_TEST_OK tracks=35 globalize_fallback=%s" % str(mm.call("used_globalize_fallback") if mm != null else false))
	return ok
