extends Node

## game/tests/map_labels_test.gd — the labels over the map and in rooms are as large as their words (Item 254)
## The Distortion Field's hours stood in a window 36 pixels high whose frame alone took 32: the letters ran over it at the top.
## Nothing failed, because no test asked whether the words fit. The width was measured, the height was typed in by hand.
##  (a) A window is as large as its words and no larger, for one word, a long line and a line that has to wrap, and it wraps evenly.
##  (b) Over the map: the bar, the field's hours and the news under them stay on the screen, whole and apart, for the name of every
##      neighbourhood, street and camp there is, and of every city and park still to come, at the longest hour and the highest levels.
##  (c) The same for a name three times as long as any today: the bar wraps, and the news moves down.
##  (d) A room's name and its longest message stay on the screen, for every room of every city.
## The letters here are the test's own; with the player's ROM, rom_gate_and_import_test asks the same of the real ones.

const MapViewScene := preload("res://world/map_view.tscn")
const InteriorMap := preload("res://world/interior/interior_map.gd")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const Neighbourhoods := preload("res://world/neighbourhoods.gd")
const RevealEngine := preload("res://world/reveal_engine.gd")
const DistortionFields := preload("res://world/distortion_fields.gd")
const Kit := preload("res://ui/screen_kit.gd")
const FontRef := preload("res://ui/emerald_font.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const SCREEN := Rect2(0, 0, 960, 640)

func _fail(msg: String) -> bool:
	push_error("FAIL [map_labels_test]: " + msg)
	return false

## Where the window stands on the 960 x 640 screen.
static func _rect(p: MapPlate) -> Rect2:
	var a := Vector2(p.anchor_left * SCREEN.size.x + p.offset_left, p.anchor_top * SCREEN.size.y + p.offset_top)
	return Rect2(a, Vector2(p.anchor_right * SCREEN.size.x + p.offset_right, p.anchor_bottom * SCREEN.size.y + p.offset_bottom) - a)

## The words of one window against its room. Empty when they fit exactly.
static func _fit_error(p: MapPlate, cache_dir: String, no_rom: bool) -> String:
	var pic := p.get_node("Words") as TextureRect
	var up := float(MapPlate.UP)
	var before := float(MapPlate.MARK_ROOM) if p.mark.a > 0.0 else 0.0
	var room := pic.custom_minimum_size / up - Vector2(before, 0)
	var lines := FontRef.wrap_lines(p.text, int(room.x) if p.most > 0.0 else 0, "small", cache_dir, no_rom)
	var widest := 0
	for l in lines:
		widest = maxi(widest, FontRef.measure_text(l, "small", cache_dir, no_rom))
	if pic.texture == null or Vector2(pic.texture.get_size()) != pic.custom_minimum_size:
		return "'%s': the letters' picture is %s and its room %s" % [p.text, str(pic.texture.get_size()) if pic.texture != null else "missing", str(pic.custom_minimum_size)]
	if room != Vector2(widest + 1, lines.size() * MapPlate.LINE):
		return "'%s': the words need %d x %d and have %s" % [p.text, widest + 1, lines.size() * MapPlate.LINE, str(room)]
	var frame := p.get_theme_stylebox("panel")
	if p.get_combined_minimum_size() != pic.custom_minimum_size + Kit.PAD * 2.0 * up or frame.get_margin(SIDE_TOP) != Kit.PAD.y * up or frame.get_margin(SIDE_LEFT) != Kit.PAD.x * up:
		return "'%s': the window is %s round words of %s" % [p.text, str(p.get_combined_minimum_size()), str(pic.custom_minimum_size)]
	if p.size != p.get_combined_minimum_size():
		return "'%s': the window is drawn %s large, not %s" % [p.text, str(p.size), str(p.get_combined_minimum_size())]
	if _rect(p).size != p.size:
		return "'%s': the window has room for %s and is %s" % [p.text, str(_rect(p).size), str(p.size)]
	return ""

static func _names() -> Array[String]:
	var out: Array[String] = []
	for pid in Neighbourhoods.city_ids():
		for a in Neighbourhoods.areas_of(pid) + Neighbourhoods.routes_of(pid):
			var n := str((a as Dictionary).get("name", ""))
			if not n.is_empty() and not out.has(n):
				out.append(n)
	for p in RevealEngine.load_places():
		out.append(str((p as Dictionary).get("name", "")))
	return out

## The three windows at the top of the map, with this place's name in the bar.
static func _top_error(mv: Node, title: String, cache_dir: String, no_rom: bool) -> String:
	var bar := mv.get_node("AttributionUI/WalkHudPanel") as MapPlate
	var chip := mv.get_node("AttributionUI/DistortionFieldChipPanel") as MapPlate
	var news := mv.get_node("AttributionUI/WalkBannerPanel") as MapPlate
	bar.text = "23:59 · Night · %s · Wild Lv. 88–100" % title
	bar.visible = true
	mv.call("show_banner", "You are in %s. You have what you carry. The way home is this Waypost." % title)
	mv.call("_lay_out_plates")
	for p in [bar, chip, news]:
		var e := _fit_error(p, cache_dir, no_rom)
		if not e.is_empty():
			return e
		if not SCREEN.encloses(_rect(p)):
			return "'%s' runs off the screen: %s" % [p.text, str(_rect(p))]
	for pair in [[bar, chip], [bar, news], [chip, news]]:
		if _rect(pair[0]).intersects(_rect(pair[1])):
			return "'%s' %s covers '%s' %s" % [pair[0].text, str(_rect(pair[0])), pair[1].text, str(_rect(pair[1]))]
	return ""

## (b) and (c). Empty when nothing is cut, covered or off the screen.
func _map_error(cache_dir: String, no_rom: bool) -> String:
	var mv := MapViewScene.instantiate()
	mv.call("set_force_no_rom", no_rom)
	add_child(mv)
	for n in ["WalkHudPanel", "DistortionFieldChipPanel", "WalkBannerPanel", "WalkToastPanel"]:
		(mv.get_node("AttributionUI/" + n) as MapPlate).set_source(cache_dir, no_rom)
	mv.call("set_active_distortion_field", {"active": true, "area_id": "test:labels", "min_cell": Vector2i(-10, -7), "max_cell": Vector2i(-9, -6), "chip_text": DistortionFields.format_chip_text(24)})
	var names := _names()
	var e := "" if names.size() >= 150 else "only %d names to try" % names.size()
	for n in names:
		if e.is_empty():
			e = _top_error(mv, n, cache_dir, no_rom)
	var bar := mv.get_node("AttributionUI/WalkHudPanel") as MapPlate
	if e.is_empty() and bar.get_combined_minimum_size().y != MapPlate.LINE * 2 + Kit.PAD.y * 4.0:
		e = "a name of today makes the bar %s high" % str(bar.get_combined_minimum_size())
	if e.is_empty():
		e = _top_error(mv, "Old Harbour, Lighthouse Row and the Long Pier behind the Great Railway Station of the North", cache_dir, no_rom)
	if e.is_empty() and bar.get_combined_minimum_size().y <= MapPlate.LINE * 2 + Kit.PAD.y * 4.0:
		e = "a very long name did not wrap"
	var toast := mv.get_node("AttributionUI/WalkToastPanel") as MapPlate
	mv.call("show_toast", "Thick fog blocks the way — open the next neighbourhood at the Waypost board first.")
	if e.is_empty():
		e = _fit_error(toast, cache_dir, no_rom)
	if e.is_empty() and not SCREEN.encloses(_rect(toast)):
		e = "'%s' runs off the screen: %s" % [toast.text, str(_rect(toast))]
	remove_child(mv)
	mv.free()
	return e

## (d). Every floor's name over the room, without building the rooms.
func _room_error(cache_dir: String, no_rom: bool) -> String:
	var holder := CanvasLayer.new()
	add_child(holder)
	var plate := MapPlate.add_to(holder, "InteriorBanner", MapPlate.Hang.LEFT, Vector2(10, 6), cache_dir, no_rom)
	plate.most = 940.0
	var e := ""
	var seen := 0
	for pid in Neighbourhoods.city_ids():
		for path in InteriorMap.list_all_place_interior_paths(pid):
			var doc: Dictionary = InteriorMap.load_json(path)
			for fl in doc.get("floors", []):
				plate.text = InteriorViewScript.format_floor_banner_title(str(doc.get("title", "")), str((fl as Dictionary).get("label", "")))
				seen += 1
				if e.is_empty():
					e = _fit_error(plate, cache_dir, no_rom)
				if e.is_empty() and not SCREEN.encloses(_rect(plate)):
					e = "'%s' runs off the screen: %s" % [plate.text, str(_rect(plate))]
	if e.is_empty() and seen < 300:
		e = "only %d floors to try" % seen
	remove_child(holder)
	holder.free()
	return e

## rom_gate_and_import_test asks this on a new test, in every run without a ROM and once more when it has read one (F238).
func real_letters_error(cache_dir: String, no_rom := false) -> String:
	var e := _map_error(cache_dir, no_rom)
	return e if not e.is_empty() else _room_error(cache_dir, no_rom)

func run_test() -> bool:
	# (a)
	var plate := MapPlate.add_to(self, "Try", MapPlate.Hang.LEFT, Vector2(10, 6), AssetDBRef.DEFAULT_CACHE_DIR, true)
	for t in ["Attic", "A longer line than the one before it", "Attic"]:
		plate.text = t
		var e := _fit_error(plate, AssetDBRef.DEFAULT_CACHE_DIR, true)
		if not e.is_empty():
			return _fail("(a) " + e)
	var one := plate.size
	plate.most = 200.0
	plate.text = "Words that need more than one line in a window this narrow"
	if plate.size.x > 200.0 or plate.size.y <= one.y or not _fit_error(plate, AssetDBRef.DEFAULT_CACHE_DIR, true).is_empty():
		return _fail("(a) a long line in a narrow window: %s %s" % [str(plate.size), _fit_error(plate, AssetDBRef.DEFAULT_CACHE_DIR, true)])
	var widths: Array[int] = []
	for l in FontRef.wrap_lines(plate.text, int((plate.get_node("Words") as TextureRect).custom_minimum_size.x) / MapPlate.UP, "small", AssetDBRef.DEFAULT_CACHE_DIR, true):
		widths.append(FontRef.measure_text(l, "small", AssetDBRef.DEFAULT_CACHE_DIR, true))
	if widths.size() < 2 or widths.min() * 2 < widths.max():
		return _fail("(a) a wrapped line is left with next to nothing: %s" % str(widths))
	plate.text = ""
	if plate.visible:
		return _fail("(a) a window with no words shows")
	remove_child(plate)
	plate.free()

	var m := _map_error(AssetDBRef.DEFAULT_CACHE_DIR, true)
	if not m.is_empty():
		return _fail("(b)/(c) " + m)
	var r := _room_error(AssetDBRef.DEFAULT_CACHE_DIR, true)
	if not r.is_empty():
		return _fail("(d) " + r)
	return true
