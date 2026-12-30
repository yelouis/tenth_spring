extends Node

## trainer_pictures_test.gd — Tenth Spring's own trainer pictures on the street and in battle (Item 232 / M305, Decision 157)
## Contract: docs/design_art_direction.md §3d.

const TrainerPictures := preload("res://world/trainer_pictures.gd")
const PeopleSprites := preload("res://world/people_sprites.gd")
const EmeraldBattleAnimator := preload("res://ui/emerald_battle_animator.gd")
const AssetDB := preload("res://rom/asset_db.gd")
const TrainerBattleService := preload("res://quests/trainer_battle_service.gd")
const Wardens := preload("res://story/wardens.gd")

const TEST_ROOT := "user://test/trainer_pictures_test"
const TEST_ROM_CACHE := "user://test/trainer_pictures_test_rom"


func _fail(msg: String) -> bool:
	push_error("trainer_pictures_test: " + msg)
	_cleanup()
	return false


func _rm_tree(path: String) -> void:
	var g := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(g):
		return
	var da := DirAccess.open(g)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var sub := g.path_join(fn)
			if da.current_is_dir():
				_rm_tree(sub)
			else:
				DirAccess.remove_absolute(sub)
		fn = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(g)


func _cleanup() -> void:
	TrainerPictures.clear_cache()
	PeopleSprites.clear_cache()
	AssetDB.clear_memory_cache()
	AssetDB.clear_tile_atlas_cache()
	_rm_tree(TEST_ROOT)
	_rm_tree(TEST_ROM_CACHE)


func _make_street_sheet(col_s: Color, col_n: Color, col_w: Color, mark_w: Color) -> Image:
	var img := Image.create(48, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Frame 0 (S): x 0..15
	img.fill_rect(Rect2i(2, 11, 12, 20), col_s)
	# Frame 1 (N): x 16..31
	img.fill_rect(Rect2i(18, 11, 12, 20), col_n)
	# Frame 2 (W): x 32..47 with asymmetric left-side mark at local x=2..3 so E mirror moves it to local x=12..13
	img.fill_rect(Rect2i(34, 11, 12, 20), col_w)
	img.fill_rect(Rect2i(34, 14, 2, 4), mark_w)
	return img


func _make_battle_portrait(base_col: Color, stripe_col: Color) -> Image:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(16, 6, 32, 57), base_col)
	img.fill_rect(Rect2i(20, 24, 24, 10), stripe_col)
	return img


func _setup_fixtures() -> Dictionary:
	var abs_root := ProjectSettings.globalize_path(TEST_ROOT)
	DirAccess.make_dir_recursive_absolute(abs_root)
	var doc := {
		"battle_size": 64,
		"trainers": [
			{"id": "t_one", "name": "Trainer One", "city": "test-city", "crew": "seawall", "main": "#204870", "mark": "#f07018", "skin": "#cc9468"},
			{"id": "t_two", "name": "Trainer Two", "city": "test-city", "crew": "marquee", "main": "#8a1c30", "mark": "#e0b830", "skin": "#6e4a30"},
			{"id": "t_missing", "name": "Missing Files", "city": "test-city", "crew": "", "main": "#204870", "mark": "#f07018", "skin": "#cc9468"},
			{"id": "t_badsize", "name": "Wrong Size", "city": "test-city", "crew": "", "main": "#204870", "mark": "#f07018", "skin": "#cc9468"},
		],
	}
	var jf := FileAccess.open(abs_root.path_join("trainers.json"), FileAccess.WRITE)
	jf.store_string(JSON.stringify(doc, "  ") + "\n")
	jf.close()

	var one_s := _make_street_sheet(Color8(33, 74, 115, 255), Color8(49, 90, 132, 255), Color8(66, 107, 148, 255), Color8(239, 115, 24, 255))
	var one_b := _make_battle_portrait(Color8(33, 74, 115, 255), Color8(239, 115, 24, 255))
	one_s.save_png(abs_root.path_join("t_one_street.png"))
	one_b.save_png(abs_root.path_join("t_one_battle.png"))

	var two_s := _make_street_sheet(Color8(140, 24, 49, 255), Color8(156, 41, 66, 255), Color8(173, 57, 82, 255), Color8(222, 181, 49, 255))
	var two_b := _make_battle_portrait(Color8(140, 24, 49, 255), Color8(222, 181, 49, 255))
	two_s.save_png(abs_root.path_join("t_two_street.png"))
	two_b.save_png(abs_root.path_join("t_two_battle.png"))

	var bad_s := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	bad_s.fill(Color8(99, 99, 99, 255))
	bad_s.save_png(abs_root.path_join("t_badsize_street.png"))
	var bad_b := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	bad_b.fill(Color8(99, 99, 99, 255))
	bad_b.save_png(abs_root.path_join("t_badsize_battle.png"))

	# Also create a fake ROM cache with a people atlas and a trainer_front_009.png so we verify priority with ROM present
	var abs_tiles := ProjectSettings.globalize_path(TEST_ROM_CACHE + "/tiles")
	var abs_anim := ProjectSettings.globalize_path(TEST_ROM_CACHE + "/battle_ui/anim")
	DirAccess.make_dir_recursive_absolute(abs_tiles)
	DirAccess.make_dir_recursive_absolute(abs_anim)
	var rom_ppl := Image.create(128, 64, false, Image.FORMAT_RGBA8)
	rom_ppl.fill(Color8(180, 180, 60, 255))
	rom_ppl.save_png(abs_tiles.path_join("emerald_people_v1.png"))
	var pf := FileAccess.open(abs_tiles.path_join("emerald_people_v1.json"), FileAccess.WRITE)
	pf.store_string(JSON.stringify({
		"format": "emerald_people_v1",
		"sprite_w": 32,
		"sprite_h": 64,
		"people": {
			"t_one": {"S": [0, 0, 32, 64], "N": [32, 0, 32, 64], "W": [64, 0, 32, 64], "E": [96, 0, 32, 64]},
			"ranger": {"S": [0, 0, 32, 64], "N": [32, 0, 32, 64], "W": [64, 0, 32, 64], "E": [96, 0, 32, 64]},
		},
	}))
	pf.close()

	var em_pic := _make_battle_portrait(Color8(74, 165, 90, 255), Color8(240, 240, 240, 255))
	em_pic.save_png(abs_anim.path_join("trainer_front_009.png"))

	return {"one_s": one_s, "one_b": one_b, "two_s": two_s, "two_b": two_b, "em_pic": em_pic}


func _make_anim_canvas() -> Control:
	var canvas := Control.new()
	canvas.name = "EmeraldCanvas"
	canvas.size = Vector2(240, 160)
	for nm in ["EnemySprite", "PlayerSprite"]:
		var tr := TextureRect.new()
		tr.name = nm
		tr.size = Vector2(96, 96)
		canvas.add_child(tr)
	for nm in ["EnemyHealthbox", "PlayerHealthbox", "BottomBox"]:
		var c := Control.new()
		c.name = nm
		canvas.add_child(c)
	add_child(canvas)
	return canvas


func _check_street(fx: Dictionary) -> bool:
	# Default shipped root has empty trainers.json in Item 232
	if TrainerPictures.has("t_one"):
		return _fail("default ROOT unexpectedly reported has('t_one') == true")
	if not TrainerPictures.has("t_one", TEST_ROOT) or not TrainerPictures.has("t_two", TEST_ROOT):
		return _fail("TrainerPictures.has failed for t_one / t_two in test folder")
	if TrainerPictures.has("ranger", TEST_ROOT):
		return _fail("TrainerPictures.has unexpectedly returned true for 'ranger'")

	var one_s: Image = fx["one_s"]
	for force_fb in [true, false]:
		var imgs := {}
		for dir in ["S", "N", "W", "E"]:
			var tex := PeopleSprites.resolve_texture("t_one", dir, "", force_fb, TEST_ROM_CACHE, TEST_ROOT)
			if tex == null or tex.get_width() != 32 or tex.get_height() != 64:
				return _fail("PeopleSprites.resolve_texture('t_one', '%s', fb=%s) did not return 32x64" % [dir, str(force_fb)])
			imgs[dir] = tex.get_image()

		# Verify S, N, W match exact 2x nearest-neighbour of frames 0, 1, 2
		var dir_frames := {"S": 0, "N": 1, "W": 2}
		for dir in dir_frames.keys():
			var ox := int(dir_frames[dir]) * 16
			var got: Image = imgs[dir]
			for y in range(32):
				for x in range(16):
					var exp_c := one_s.get_pixel(ox + x, y)
					for dy in range(2):
						for dx in range(2):
							if got.get_pixel(x * 2 + dx, y * 2 + dy) != exp_c:
								return _fail("t_one facing %s (fb=%s) pixel mismatch at (%d,%d)" % [dir, str(force_fb), x * 2 + dx, y * 2 + dy])

		# Verify E is exact horizontal mirror of W and differs from W
		var w_img: Image = imgs["W"]
		var e_img: Image = imgs["E"]
		if e_img.get_data() == w_img.get_data():
			return _fail("t_one E frame unexpectedly equals asymmetric W frame")
		for y in range(64):
			for x in range(32):
				if e_img.get_pixel(31 - x, y) != w_img.get_pixel(x, y):
					return _fail("t_one E frame is not horizontal mirror of W at (%d,%d)" % [x, y])

	# Verify t_two resolves to its own distinct pixels
	var t2_tex := PeopleSprites.resolve_texture("t_two", "S", "", true, TEST_ROM_CACHE, TEST_ROOT)
	var t1_tex := PeopleSprites.resolve_texture("t_one", "S", "", true, TEST_ROM_CACHE, TEST_ROOT)
	if t2_tex == null or t1_tex == null or t2_tex.get_image().get_data() == t1_tex.get_image().get_data():
		return _fail("t_two street texture must be non-null and distinct from t_one")

	return true


func _check_battle_animator(fx: Dictionary) -> bool:
	var one_b: Image = fx["one_b"]
	var two_b: Image = fx["two_b"]
	var em_pic: Image = fx["em_pic"]

	var canvas := _make_anim_canvas()
	var anim := EmeraldBattleAnimator.new(canvas, canvas)
	anim.set_trainers_root(TEST_ROOT)

	# 1. With fake ROM present: t_one shows t_one_battle.png, NOT Emerald's trainer_front_009.png
	anim.set_cache(TEST_ROM_CACHE, false)
	anim.enqueue_step({"type": "intro_slide", "sprite_index": 0, "is_trainer": true, "trainer_sprite": "t_one", "trainer_pic": 9})
	var ets := anim.enemy_trainer_sprite
	if ets == null or not ets.visible or ets.texture == null:
		canvas.free()
		return _fail("animator did not show EnemyTrainerSprite for t_one")
	if ets.texture.get_width() != 64 or ets.texture.get_height() != 64:
		canvas.free()
		return _fail("t_one battle portrait is not 64x64")
	if ets.texture.get_image().get_data() != one_b.get_data():
		canvas.free()
		return _fail("animator did not show t_one's own battle portrait")

	# 2. t_two shows t_two_battle.png
	anim.reset()
	anim.enqueue_step({"type": "intro_slide", "sprite_index": 0, "is_trainer": true, "trainer_sprite": "t_two", "trainer_pic": 9})
	if ets.texture == null or ets.texture.get_image().get_data() != two_b.get_data():
		canvas.free()
		return _fail("animator did not show t_two's own battle portrait")

	# 3. "ranger" (not in trainers.json) shows Emerald's trainer_front_009.png when ROM cache has it
	anim.reset()
	anim.enqueue_step({"type": "intro_slide", "sprite_index": 0, "is_trainer": true, "trainer_sprite": "ranger", "trainer_pic": 9})
	if ets.texture == null or ets.texture.get_image().get_data() != em_pic.get_data():
		canvas.free()
		return _fail("animator did not fall back to Emerald portrait for 'ranger' with ROM cache")

	# 4. "ranger" with no ROM shows the 64x64 stand-in (non-null, distinct from t_one and em_pic)
	anim.reset()
	anim.set_cache(TEST_ROM_CACHE, true)
	anim.enqueue_step({"type": "intro_slide", "sprite_index": 0, "is_trainer": true, "trainer_sprite": "ranger", "trainer_pic": 9})
	if ets.texture == null or ets.texture.get_width() != 64 or ets.texture.get_height() != 64:
		canvas.free()
		return _fail("animator did not show 64x64 stand-in for 'ranger' without ROM")
	var standin_bytes := ets.texture.get_image().get_data()
	if standin_bytes == one_b.get_data() or standin_bytes == em_pic.get_data():
		canvas.free()
		return _fail("no-ROM stand-in for 'ranger' unexpectedly matched t_one or ROM portrait")

	# 5. t_one with no ROM still shows t_one's own battle portrait
	anim.reset()
	anim.enqueue_step({"type": "intro_slide", "sprite_index": 0, "is_trainer": true, "trainer_sprite": "t_one", "trainer_pic": 9})
	if ets.texture == null or ets.texture.get_image().get_data() != one_b.get_data():
		canvas.free()
		return _fail("animator did not show t_one's battle portrait in no-ROM mode")

	# 6. t_missing (row exists, no file): reported once and draws nothing (null)
	TrainerPictures.clear_cache()
	anim.reset()
	anim.set_cache(TEST_ROM_CACHE, false)
	anim.enqueue_step({"type": "intro_slide", "sprite_index": 0, "is_trainer": true, "trainer_sprite": "t_missing", "trainer_pic": 9})
	if ets.texture != null:
		canvas.free()
		return _fail("t_missing battle portrait must be null, not fallback")
	var errs_after_1 := TrainerPictures.reported_errors()
	if errs_after_1.size() != 1:
		canvas.free()
		return _fail("expected 1 reported error for missing t_missing battle PNG, got %d" % errs_after_1.size())
	anim.reset()
	anim.enqueue_step({"type": "intro_slide", "sprite_index": 0, "is_trainer": true, "trainer_sprite": "t_missing", "trainer_pic": 9})
	if TrainerPictures.reported_errors().size() != 1:
		canvas.free()
		return _fail("missing t_missing battle PNG must only be reported once")

	canvas.free()
	return true


func _check_missing_and_bad_size() -> bool:
	TrainerPictures.clear_cache()

	# Missing street file: returns null and reports once
	var miss_s1 := PeopleSprites.resolve_texture("t_missing", "S", "", true, TEST_ROM_CACHE, TEST_ROOT)
	var miss_s2 := PeopleSprites.resolve_texture("t_missing", "N", "", true, TEST_ROM_CACHE, TEST_ROOT)
	if miss_s1 != null or miss_s2 != null:
		return _fail("t_missing street texture must return null")
	if TrainerPictures.reported_errors().size() != 1:
		return _fail("expected exactly 1 reported error for missing t_missing street PNG, got %d" % TrainerPictures.reported_errors().size())

	# Wrong-size street and battle PNGs: both return null and each reports once
	var bad_s := PeopleSprites.resolve_texture("t_badsize", "S", "", true, TEST_ROM_CACHE, TEST_ROOT)
	var bad_b := TrainerPictures.battle_texture("t_badsize", TEST_ROOT)
	if bad_s != null or bad_b != null:
		return _fail("t_badsize street and battle textures must return null")
	if TrainerPictures.reported_errors().size() != 3:
		return _fail("expected 3 total reported errors (t_missing street + t_badsize street + t_badsize battle), got %d" % TrainerPictures.reported_errors().size())

	# clear_cache resets caches and reported errors
	TrainerPictures.clear_cache()
	if not TrainerPictures.reported_errors().is_empty():
		return _fail("TrainerPictures.clear_cache() did not clear reported_errors")

	return true


func _data_files(dir_path: String, out: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(dir_path):
		_data_files(dir_path.path_join(sub), out)
	for fn in DirAccess.get_files_at(dir_path):
		if fn.ends_with(".json"):
			out.append(dir_path.path_join(fn))


func _collect_people(v: Variant, out: Array[Dictionary]) -> void:
	if v is Dictionary:
		var d := v as Dictionary
		if d.has("sprite"):
			out.append(d)
		for k in d:
			_collect_people(d[k], out)
	elif v is Array:
		for x in (v as Array):
			_collect_people(x, out)


## Every trainer who has a picture wears it wherever they stand, and their battle shows it (Item 241).
func _check_every_trainer_wears_theirs() -> bool:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(TrainerPictures.ROOT.path_join("trainers.json")))
	var rows: Array = (doc as Dictionary).get("trainers", []) if doc is Dictionary else []
	var id_of: Dictionary = {}
	for row_v in rows:
		id_of[str((row_v as Dictionary)["name"])] = str((row_v as Dictionary)["id"])
	if id_of.size() < 29:
		return _fail("trainers.json names %d trainers, not the twenty of the four built cities and the nine Wardens" % id_of.size())
	var files: Array[String] = []
	_data_files("res://data", files)
	var fights: Dictionary = {}
	for path in files:
		var people: Array[Dictionary] = []
		_collect_people(JSON.parse_string(FileAccess.get_file_as_string(path)), people)
		for p in people:
			var who := str(p.get("npc_name", p.get("name", "")))
			if not id_of.has(who):
				if TrainerPictures.has(str(p["sprite"])):
					return _fail("%s wears %s's picture in %s" % [who, p["sprite"], path])
				continue
			if str(p["sprite"]) != str(id_of[who]):
				return _fail("%s wears '%s' in %s, not their own picture" % [who, p["sprite"], path])
			var guard: Dictionary = p["guard"] if p.get("guard") is Dictionary else {}
			if not (p.get("team") is Array) and not (guard.get("team") is Array):
				continue
			var spec := {"npc_name": who, "sprite": p["sprite"], "role": p.get("role", "trainer"), "trainer_pic": p.get("trainer_pic", guard.get("trainer_pic", -1)), "battle_id": p.get("battle_id", guard.get("battle_id", "")), "team": []}
			var shown := str(TrainerBattleService.build_battle_payload(null, spec, {"place_id": "city:new-york"}).get("trainer_sprite", ""))
			var pic := TrainerPictures.battle_texture(shown)
			if shown != str(id_of[who]) or pic == null or pic.get_size() != Vector2(64, 64):
				return _fail("%s's battle in %s shows '%s'" % [who, path, shown])
			fights[who] = int(fights.get(who, 0)) + 1
	# A Warden stands on no map yet: they step out for their trial, so their battle comes from the Wardens' own list (Decision 184).
	for w_v in Wardens.list_wardens():
		var w: Dictionary = w_v
		var name_w := str(w["name"])
		if str(w["trainer_sprite"]) != str(id_of.get(name_w, "")):
			return _fail("Warden %s wears '%s', not their own picture" % [name_w, w["trainer_sprite"]])
		var pay: Dictionary = Wardens.build_warden_battle_payload(null, str(w["id"]), {"player_party": [], "is_night": true})
		if not bool(pay.get("ok", false)) or str(pay.get("trainer_sprite", "")) != str(id_of[name_w]) or str((pay["engine_opts"] as Dictionary)["trainer_sprite"]) != str(id_of[name_w]):
			return _fail("Warden %s's battle shows '%s'" % [name_w, pay.get("trainer_sprite", pay.get("reason", ""))])
		var stands := TrainerPictures.battle_texture(str(id_of[name_w]))
		if stands == null or stands.get_size() != Vector2(64, 64):
			return _fail("Warden %s has no battle picture" % name_w)
		fights[name_w] = 1
	for who in id_of:
		if not fights.has(who):
			return _fail("nobody can battle %s: their picture is in the game and they aren't" % who)
		for facing in ["S", "N", "W", "E"]:
			var walk := TrainerPictures.street_texture(str(id_of[who]), facing)
			if walk == null or walk.get_size() != Vector2(32, 64):
				return _fail("%s has no street picture facing %s" % [who, facing])
	if not TrainerPictures.reported_errors().is_empty():
		return _fail("pictures missing: %s" % str(TrainerPictures.reported_errors()))
	print("TRAINERS_IN_PLACE people=%d battles=%d" % [fights.size(), fights.values().reduce(func(a: int, b: int) -> int: return a + b, 0)])
	return true


func run_test() -> bool:
	_cleanup()
	if not _check_every_trainer_wears_theirs():
		return false
	TrainerPictures.clear_cache()
	var fx := _setup_fixtures()
	if not _check_street(fx):
		return false
	if not _check_battle_animator(fx):
		return false
	if not _check_missing_and_bad_size():
		return false
	_cleanup()
	print("PASS: trainer_pictures_test")
	return true
