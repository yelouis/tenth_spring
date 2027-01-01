extends Node

## Item 219 (M283, Decision 152): Original subway station battle background contract test.
## Contract: docs/agent_execution_guide.md §3.6 & docs/design_art_direction.md §3c.

const AssetDBRef := preload("res://rom/asset_db.gd")

const EXPECTED_EXISTING_ZONES: Dictionary = {
	"parkland": "grass",
	"wilds": "long_grass",
	"waterfront": "sand",
	"residential": "plain",
	"downtown": "plain",
	"retail": "plain",
	"industrial": "plain",
	"institutional": "plain",
	"cemetery": "stadium_ghost",
	"ruins": "mountain",
	"hospital": "building",
	"building": "building",     # a fight inside a building (trainers and Wardens)
}


func _check_a_subway_zone_and_rom_free_scene() -> String:
	var resolved := AssetDBRef.resolve_battle_background_id("subway", false)
	if resolved != "subway_station":
		return "(a) zone 'subway' resolved to '%s', expected 'subway_station'" % resolved
	var haunted := AssetDBRef.resolve_battle_background_id("subway", true)
	if haunted != "building":
		return "(a) haunted subway resolved to '%s', expected 'building'" % haunted

	var sv := SubViewport.new()
	sv.size = Vector2i(960, 640)
	add_child(sv)
	var scene: Control = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as Control
	sv.add_child(scene)
	scene.call("set_battle_cache_dir", "user://test/empty_bg_cache_219", true)
	scene.call("apply_zone_background", "subway", false, false)

	var st: Dictionary = scene.call("get_submenus_state") as Dictionary
	var bg_sky := scene.get("bg_sky") as TextureRect
	var bg_tail := scene.get("bg_sky_tail") as TextureRect
	var opp_p := scene.get("opp_platform") as TextureRect
	var ply_p := scene.get("player_platform") as TextureRect

	var err := ""
	if str(st.get("background_id", "")) != "subway_station":
		err = "(a) background_id mismatch: %s" % str(st.get("background_id", ""))
	elif bg_sky == null or bg_sky.texture == null or bg_sky.size != Vector2(240, 160):
		err = "(a) bg_sky invalid (tex=%s, size=%s)" % [str(bg_sky.texture if bg_sky != null else null), str(bg_sky.size if bg_sky != null else Vector2.ZERO)]
	elif bg_sky.texture.get_size() != Vector2(240, 160):
		err = "(a) bg_sky texture size %s != 240x160" % str(bg_sky.texture.get_size())
	elif bg_tail == null or bg_tail.visible:
		err = "(a) bg_sky_tail must be hidden for original 240x160 backdrop"
	elif opp_p == null or not opp_p.visible or opp_p.texture == null or opp_p.position != Vector2(112, 48):
		err = "(a) opp_platform invalid (vis=%s, tex=%s, pos=%s)" % [str(opp_p.visible if opp_p != null else false), str(opp_p.texture if opp_p != null else null), str(opp_p.position if opp_p != null else Vector2.ZERO)]
	elif ply_p == null or not ply_p.visible or ply_p.texture == null or ply_p.position != Vector2(0, 96):
		err = "(a) player_platform invalid (vis=%s, tex=%s, pos=%s)" % [str(ply_p.visible if ply_p != null else false), str(ply_p.texture if ply_p != null else null), str(ply_p.position if ply_p != null else Vector2.ZERO)]
	else:
		# Switching back to another zone resets bg_sky rect to 240x112 and restores bg_sky_tail visibility.
		scene.call("apply_zone_background", "parkland", false, false)
		if bg_sky.size != Vector2(240, 112) or not bg_tail.visible or opp_p.visible or ply_p.visible:
			err = "(a) reset from subway_station to ROM-free parkland left stale geometry (sky=%s tail=%s opp=%s ply=%s)" % [str(bg_sky.size), str(bg_tail.visible), str(opp_p.visible), str(ply_p.visible)]

	sv.free()
	return err


func _check_b_existing_zones_unchanged() -> String:
	var doc := AssetDBRef.battle_background_table()
	var zones: Dictionary = doc.get("zones", {}) if doc.get("zones") is Dictionary else {}
	if zones.size() != EXPECTED_EXISTING_ZONES.size() + 1:
		return "(b) expected %d zones, got %d" % [EXPECTED_EXISTING_ZONES.size() + 1, zones.size()]
	for zid in EXPECTED_EXISTING_ZONES.keys():
		var exp_bg := str(EXPECTED_EXISTING_ZONES[zid])
		if str(AssetDBRef.resolve_battle_background_id(zid, false)) != exp_bg:
			return "(b) zone '%s' changed to '%s'" % [zid, str(AssetDBRef.resolve_battle_background_id(zid, false))]
		if str(AssetDBRef.resolve_battle_background_id(zid, true)) != "building":
			return "(b) haunted '%s' did not resolve to building" % zid
	return ""


func _check_c_png_budgets() -> String:
	var doc := AssetDBRef.battle_background_table()
	var orig: Dictionary = doc.get("original", {}) if doc.get("original") is Dictionary else {}
	var st_ent: Dictionary = orig.get("subway_station", {}) if orig.get("subway_station") is Dictionary else {}
	var bd_path := str(st_ent.get("backdrop", ""))
	var pt_path := str(st_ent.get("patch", ""))
	if bd_path != "res://assets/original/battle_bg/subway_station_backdrop.png" or pt_path != "res://assets/original/battle_bg/subway_station_patch.png":
		return "(c) unexpected original.subway_station paths: %s" % str(st_ent)

	var bd := Image.load_from_file(ProjectSettings.globalize_path(bd_path))
	if bd == null or bd.is_empty() or bd.get_width() != 240 or bd.get_height() != 160:
		return "(c) backdrop wrong dimensions"
	var bd_cols: Dictionary = {}
	for y in range(160):
		for x in range(240):
			var c := bd.get_pixel(x, y)
			if c.a8 != 255:
				return "(c) backdrop pixel (%d,%d) has alpha=%d != 255" % [x, y, c.a8]
			bd_cols[(c.r8 << 16) | (c.g8 << 8) | c.b8] = true
	if bd_cols.size() > 15:
		return "(c) backdrop uses %d > 15 colours" % bd_cols.size()

	var pt := Image.load_from_file(ProjectSettings.globalize_path(pt_path))
	if pt == null or pt.is_empty() or pt.get_width() != 128 or pt.get_height() != 32:
		return "(c) patch wrong dimensions"
	var pt_cols: Dictionary = {}
	for y in range(32):
		for x in range(128):
			var c := pt.get_pixel(x, y)
			if c.a8 != 0 and c.a8 != 255:
				return "(c) patch pixel (%d,%d) has non-binary alpha=%d" % [x, y, c.a8]
			if c.a8 == 255:
				pt_cols[(c.r8 << 16) | (c.g8 << 8) | c.b8] = true
	if pt_cols.size() > 8:
		return "(c) patch uses %d > 8 opaque colours" % pt_cols.size()

	return ""


func run_test() -> bool:
	var ea := _check_a_subway_zone_and_rom_free_scene()
	if not ea.is_empty():
		push_error("battle_background_original_test: %s" % ea)
		return false
	var eb := _check_b_existing_zones_unchanged()
	if not eb.is_empty():
		push_error("battle_background_original_test: %s" % eb)
		return false
	var ec := _check_c_png_budgets()
	if not ec.is_empty():
		push_error("battle_background_original_test: %s" % ec)
		return false
	return true
