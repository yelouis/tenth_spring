extends Node

## game/tests/field_bag_screen_test.gd — Item 190 (M252) Field Bag Screen Tests
## Contract: docs/agent_execution_guide.md §3.8b; design_art_direction.md §3a; design_resources_and_base.md §2.

const MapViewScene := preload("res://world/map_view.tscn")
const HomeHubScene := preload("res://scenes/home_hub.tscn")
const InteriorViewScript := preload("res://world/interior/interior_view.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")
const TextTokensRef := preload("res://ui/text_tokens.gd")
const StatsRef := preload("res://creatures/stats.gd")
const PokemonRef := preload("res://creatures/pokemon.gd")
const FieldBagServiceRef := preload("res://inventory/field_bag_service.gd")
const BagActionsRef := preload("res://battle/bag_actions.gd")
const ItemIconsRef := preload("res://ui/item_icons.gd")

const TEST_DB_PATH := "user://test/field_bag_screen_test.db"
const TEST_TMP_PATH := "user://test/field_bag_screen_test.db.tmp"
const BAG_SCRIPT_PATH := "res://ui/field_bag_screen.gd"


func _cleanup_db() -> void:
	ItemIconsRef.set_map_path_for_tests("")
	DB.close()
	for p in [TEST_DB_PATH, TEST_DB_PATH + "-wal", TEST_DB_PATH + "-shm", TEST_TMP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func _reset_db() -> void:
	_cleanup_db()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")


func _make_mon(uid: String, dex: int, lv: int, hp_override: int = -1, st: int = StatsRef.STATUS_NONE, held: int = 0) -> PokemonRef:
	var mon := PokemonRef.new()
	mon.uid = uid; mon.dex = dex; mon.level = lv
	mon.ivs = [15, 15, 15, 15, 15, 15]; mon.evs = [0, 0, 0, 0, 0, 0]
	mon.original_nature = 0; mon.gender = 1; mon.stamina = 100; mon.status = st; mon.held_item_id = held
	mon.moves = [{"move_id": 33, "pp": 5, "pp_max": 35, "pp_ups": 0}]
	mon.recalc_stats({}, AssetDBRef.DEFAULT_CACHE_DIR)
	var mhp := maxi(1, int(mon.get_max_hp({}, AssetDBRef.DEFAULT_CACHE_DIR)))
	mon.current_hp = mhp if hp_override < 0 else clampi(hp_override, 0, mhp)
	return mon


func _send_key_to(target: Node, kc: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc
	ev.physical_keycode = kc
	ev.pressed = true
	ev.echo = false
	if target.has_method("_input") and target.get_script() != null and str((target.get_script() as Script).resource_path).ends_with("field_bag_screen.gd"):
		target.call("_input", ev)
	elif target.has_method("_unhandled_input"):
		target.call("_unhandled_input", ev)


func _send_click_to(target: Node, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	if target.has_method("_input"):
		target.call("_input", ev)


func _find_bag(host: Node) -> Control:
	var layer := host.get_node_or_null("FieldBagOverlayLayer")
	if layer != null:
		return layer.get_node_or_null("FieldBagScreen") as Control
	return null


func _audit_contains_text(bs: Control, needle: String) -> bool:
	for entry in (bs.call("get_text_audit") as Array):
		if entry is Dictionary and str((entry as Dictionary).get("text", "")).contains(needle):
			return true
	return false


func _has_rendered_icon_tex(layer: Node, tex: Texture2D, max_w: float, max_h: float) -> bool:
	if layer == null or tex == null:
		return false
	for ch in layer.get_children():
		if ch is TextureRect:
			var tr := ch as TextureRect
			if tr.stretch_mode == TextureRect.STRETCH_SCALE and tr.texture == tex and tr.size.x > 0.0 and tr.size.y > 0.0 and tr.size.x <= max_w and tr.size.y <= max_h:
				return true
	return false


func _check_a_open_pockets_close_indoor_and_home() -> String:
	_reset_db()
	FieldBagServiceRef.grant_item(DB, 78, 2)
	FieldBagServiceRef.grant_item(DB, 17, 3)
	FieldBagServiceRef.grant_item(DB, 4, 5)
	FieldBagServiceRef.grant_item(DB, 318, 1)
	FieldBagServiceRef.grant_item(DB, 132, 4)
	FieldBagServiceRef.grant_item(DB, 427, 1)

	var mv: Node = MapViewScene.instantiate()
	mv.set_force_no_rom(true)
	add_child(mv)
	if not mv.load_place("city:washington-dc", true):
		remove_child(mv); mv.free()
		return "(a): MapView failed to load DC"
	if not mv.enable_walk_mode("camp:washington-dc", Vector2i(31, 26), "S"):
		remove_child(mv); mv.free()
		return "(a): MapView failed to enter walk mode"
	mv.get_player_walker().live_input_enabled = false

	# (a) B opens Field Bag on first pocket (items); Left/Right cycle all 6 pockets wrapping
	_send_key_to(mv, KEY_B)
	var bs := _find_bag(mv)
	if bs == null or not bool(bs.call("is_bag_open")):
		remove_child(mv); mv.free()
		return "(a): pressing B in walk mode did not open Field Bag"
	if int(bs.call("get_active_pocket_index")) != 0 or str(bs.call("get_active_pocket_id")) != "items":
		remove_child(mv); mv.free()
		return "(a): Field Bag did not open on first pocket ('items'), got '%s'" % str(bs.call("get_active_pocket_id"))
	if bool(mv.get_player_walker().input_enabled):
		remove_child(mv); mv.free()
		return "(a): walker input was not paused while Field Bag was open"

	var expected_pockets: Array[String] = ["items", "medicine", "balls", "tms", "berries", "key_items"]
	for step_i in range(1, 7):
		_send_key_to(bs, KEY_RIGHT)
		var exp_p := expected_pockets[step_i % 6]
		if str(bs.call("get_active_pocket_id")) != exp_p:
			remove_child(mv); mv.free()
			return "(a): Right step %d expected '%s', got '%s'" % [step_i, exp_p, str(bs.call("get_active_pocket_id"))]
	_send_key_to(bs, KEY_LEFT)
	if str(bs.call("get_active_pocket_id")) != "key_items":
		remove_child(mv); mv.free()
		return "(a): Left wrap from items to key_items failed, got '%s'" % str(bs.call("get_active_pocket_id"))

	# X closes bag and restores walker movement
	_send_key_to(bs, KEY_X)
	if bool(bs.call("is_bag_open")) or not bool(mv.get_player_walker().input_enabled):
		remove_child(mv); mv.free()
		return "(a): X did not close Field Bag or restore walker input"
	var start_tile: Vector2i = mv.get_player_walker().grid_pos
	var moved := false
	for dir_vec in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		mv.get_player_walker().step_simulation(0.6, dir_vec, false)
		if mv.get_player_walker().grid_pos != start_tile:
			moved = true
			break
	remove_child(mv)
	mv.free()
	if not moved:
		return "(a): walker could not move after closing Field Bag"

	# Indoor B check
	var iv := InteriorViewScript.new()
	add_child(iv)
	iv.load_interior("dc:camp-infirmary", 0, "", true)
	iv.enable_walking(Vector2i(5, 6), "N", {"place_id": "city:washington-dc", "return_area_id": "camp:washington-dc"}, null, DB)
	iv.get_player_walker().live_input_enabled = false
	_send_key_to(iv, KEY_B)
	var bs_in := _find_bag(iv)
	if bs_in == null or not bool(bs_in.call("is_bag_open")):
		remove_child(iv); iv.free()
		return "(a): pressing B indoors did not open Field Bag"
	_send_key_to(bs_in, KEY_ESCAPE)
	if bool(bs_in.call("is_bag_open")) or not bool(iv.get_player_walker().input_enabled):
		remove_child(iv); iv.free()
		return "(a): Esc did not close indoor Field Bag"
	remove_child(iv)
	iv.free()

	# Home Hub Bag button check
	var hub: Control = HomeHubScene.instantiate()
	add_child(hub)
	if hub.bag_button == null or hub.bag_button.disabled or hub.bag_button.focus_mode != Control.FOCUS_NONE:
		remove_child(hub); hub.free()
		return "(a): Home Hub Bag button missing, disabled, or focusable (F137)"
	hub.bag_button.pressed.emit()
	var bs_home := _find_bag(hub)
	if bs_home == null or not bool(bs_home.call("is_bag_open")):
		remove_child(hub); hub.free()
		return "(a): Home Hub Bag button did not open Field Bag"
	_send_key_to(bs_home, KEY_X)
	remove_child(hub)
	hub.free()
	return ""


func _check_b_c_d_use_give_toss_and_key_items() -> String:
	_reset_db()
	var mon0 := _make_mon("fb_scr_0", 25, 20, 10, StatsRef.STATUS_NONE, 0)
	var mon1 := _make_mon("fb_scr_1", 1, 20, 20, StatsRef.STATUS_PAR, 132)
	DB.save_pokemon_instance(mon0)
	DB.save_pokemon_instance(mon1)
	DB.set_party_slot(0, mon0.uid)
	DB.set_party_slot(1, mon1.uid)
	var mhp0 := maxi(1, int(mon0.get_max_hp({}, AssetDBRef.DEFAULT_CACHE_DIR)))
	var expected_heal := mini(mhp0 - 10, int(BagActionsRef.HP_HEAL_AMOUNTS[17]))

	FieldBagServiceRef.grant_item(DB, 17, 3) # Medicine heal item
	FieldBagServiceRef.grant_item(DB, 38, 1) # Single-move PP item
	FieldBagServiceRef.grant_item(DB, 79, 1) # Repel item
	FieldBagServiceRef.grant_item(DB, 219, 1) # Holdable item
	FieldBagServiceRef.grant_item(DB, 427, 1) # Bag key item
	DB.set_key_item_flag("field_kit", 1, 1)
	DB.set_key_item_flag("lift_gloves", 1, 2)

	var b_scr := load(BAG_SCRIPT_PATH) as GDScript
	if b_scr == null:
		return "failed to load res://ui/field_bag_screen.gd"
	var bs: Control = b_scr.new() as Control
	add_child(bs)
	bs.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, true)

	# (b) USE item 17 on hurt lead -> heals by service amount, says "{name} got back {n} HP.", qty 3 -> 2
	bs.call("switch_pocket", 1) # medicine
	var rows_m: Array = bs.call("get_pocket_rows", 1) as Array
	var idx17 := -1
	for i in range(rows_m.size()):
		if int((rows_m[i] as Dictionary).get("item_id", 0)) == 17:
			idx17 = i
			break
	if idx17 < 0:
		remove_child(bs); bs.free()
		return "(b): item 17 missing from pocket 1 (medicine)"
	bs.call("select_row", idx17)
	_send_key_to(bs, KEY_ENTER) # open menu (USE selected)
	if str(bs.call("get_mode")) != "menu" or str(bs.call("get_menu_action")) != "USE":
		remove_child(bs); bs.free()
		return "(b): Enter did not open action menu on USE"
	_send_key_to(bs, KEY_ENTER) # open party list
	if str(bs.call("get_mode")) != "party":
		remove_child(bs); bs.free()
		return "(b): USE on item 17 did not open party list"
	if mhp0 <= 10 or not _audit_contains_text(bs, "10/%d" % mhp0):
		remove_child(bs); bs.free()
		return "(b): party list missing real max HP '10/%d' (recalc_stats regression)" % mhp0
	# Verify X backs out from party -> menu, then re-enter party
	_send_key_to(bs, KEY_X)
	if str(bs.call("get_mode")) != "menu":
		remove_child(bs); bs.free()
		return "(b): X from party list did not step back to action menu"
	_send_key_to(bs, KEY_ENTER) # back into party list
	_send_key_to(bs, KEY_ENTER) # apply to lead slot 0
	var lead_after := DB.load_pokemon_instance("fb_scr_0")
	var expected_name := TextTokensRef.resolve("{species:25}", AssetDBRef.DEFAULT_CACHE_DIR)
	var expected_line := "%s got back %d HP." % [expected_name, expected_heal]
	var got_msg := str(bs.call("get_last_message"))
	if lead_after.current_hp != 10 + expected_heal:
		remove_child(bs); bs.free()
		return "(b): expected lead HP %d, got %d" % [10 + expected_heal, lead_after.current_hp]
	if got_msg != expected_line:
		remove_child(bs); bs.free()
		return "(b): expected heal message '%s', got '%s'" % [expected_line, got_msg]
	if DB.get_inventory_qty(17, 2) != 2:
		remove_child(bs); bs.free()
		return "(b): expected item 17 qty=2 after USE, got %d" % DB.get_inventory_qty(17, 2)
	_send_key_to(bs, KEY_ENTER) # dismiss message

	# Also test PP restore (item 38) -> "{move:33} got back 10 PP."
	rows_m = bs.call("get_pocket_rows", 1) as Array
	var idx38 := -1
	for i in range(rows_m.size()):
		if int((rows_m[i] as Dictionary).get("item_id", 0)) == 38:
			idx38 = i
			break
	if idx38 >= 0:
		bs.call("select_row", idx38)
		_send_key_to(bs, KEY_ENTER)
		_send_key_to(bs, KEY_ENTER)
		_send_key_to(bs, KEY_ENTER)
		if str(bs.call("get_mode")) == "move":
			_send_key_to(bs, KEY_ENTER)
		var exp_pp := "%s got back 10 PP." % TextTokensRef.resolve("{move:33}", AssetDBRef.DEFAULT_CACHE_DIR)
		if str(bs.call("get_last_message")) != exp_pp:
			var got_pp := str(bs.call("get_last_message"))
			remove_child(bs); bs.free()
			return "(b): expected PP message '%s', got '%s'" % [exp_pp, got_pp]
		_send_key_to(bs, KEY_ENTER)

	# Also test GIVE item 219 to slot 1 (already holds 132 -> swap message)
	bs.call("switch_pocket", 0) # items
	var rows_i: Array = bs.call("get_pocket_rows", 0) as Array
	var idx219 := -1
	for i in range(rows_i.size()):
		if int((rows_i[i] as Dictionary).get("item_id", 0)) == 219:
			idx219 = i
			break
	if idx219 < 0:
		remove_child(bs); bs.free()
		return "(b): item 219 missing from items pocket"
	bs.call("select_row", idx219)
	_send_key_to(bs, KEY_ENTER) # menu
	_send_key_to(bs, KEY_DOWN) # GIVE
	_send_key_to(bs, KEY_ENTER) # party list
	_send_key_to(bs, KEY_DOWN) # slot 1
	_send_key_to(bs, KEY_ENTER) # give & swap
	var mon1_after := DB.load_pokemon_instance("fb_scr_1")
	var exp_swap := "%s gave you %s and is holding %s now." % [
		TextTokensRef.resolve("{species:1}", AssetDBRef.DEFAULT_CACHE_DIR),
		TextTokensRef.resolve("{item:132}", AssetDBRef.DEFAULT_CACHE_DIR),
		TextTokensRef.resolve("{item:219}", AssetDBRef.DEFAULT_CACHE_DIR),
	]
	if mon1_after.held_item_id != 219 or str(bs.call("get_last_message")) != exp_swap:
		remove_child(bs); bs.free()
		return "(b): GIVE swap mismatch: held=%d msg='%s' exp='%s'" % [mon1_after.held_item_id, str(bs.call("get_last_message")), exp_swap]
	_send_key_to(bs, KEY_ENTER)

	# Also test use_repel (item 79)
	rows_i = bs.call("get_pocket_rows", 0) as Array
	var idx79 := -1
	for i in range(rows_i.size()):
		if int((rows_i[i] as Dictionary).get("item_id", 0)) == 79:
			idx79 = i
			break
	if idx79 >= 0:
		bs.call("select_row", idx79)
		_send_key_to(bs, KEY_ENTER)
		_send_key_to(bs, KEY_ENTER)
		var exp_repel := "Wild Pokémon weaker than your lead will stay away for 100 steps."
		var got_repel := str(bs.call("get_last_message"))
		if DB.get_inventory_qty(79, 1) != 0 or got_repel != exp_repel:
			remove_child(bs); bs.free()
			return "(b): repel USE failed: qty=%d msg='%s' exp='%s'" % [DB.get_inventory_qty(79, 1), got_repel, exp_repel]
		_send_key_to(bs, KEY_ENTER)

	# (c) TOSS on item 17 asks "Throw away one ...?"; NO keeps qty=2, YES drops to 1
	bs.call("switch_pocket", 1)
	bs.call("select_row", 0) # item 17 is now index 0 in medicine
	_send_key_to(bs, KEY_ENTER) # menu
	_send_key_to(bs, KEY_DOWN) # GIVE
	_send_key_to(bs, KEY_DOWN) # TOSS
	if str(bs.call("get_menu_action")) != "TOSS":
		remove_child(bs); bs.free()
		return "(c): could not reach TOSS on medicine item 17"
	_send_key_to(bs, KEY_ENTER) # toss confirm (NO default)
	var exp_ask := "Throw away one %s?" % TextTokensRef.resolve("{item:17}", AssetDBRef.DEFAULT_CACHE_DIR)
	if str(bs.call("get_mode")) != "toss_confirm" or not _audit_contains_text(bs, exp_ask):
		remove_child(bs); bs.free()
		return "(c): TOSS did not display '%s'" % exp_ask
	_send_key_to(bs, KEY_ENTER) # NO
	if DB.get_inventory_qty(17, 2) != 2 or str(bs.call("get_mode")) != "menu":
		remove_child(bs); bs.free()
		return "(c): TOSS NO changed count or failed to return to menu"
	_send_key_to(bs, KEY_ENTER) # toss confirm again
	_send_key_to(bs, KEY_UP) # switch to YES
	if str(bs.call("get_toss_choice")) != "YES":
		remove_child(bs); bs.free()
		return "(c): Up did not select YES in TOSS confirm"
	_send_key_to(bs, KEY_ENTER) # YES removes 1
	var exp_tossed := "You threw away one %s." % TextTokensRef.resolve("{item:17}", AssetDBRef.DEFAULT_CACHE_DIR)
	if DB.get_inventory_qty(17, 2) != 1 or str(bs.call("get_last_message")) != exp_tossed:
		remove_child(bs); bs.free()
		return "(c): TOSS YES failed: qty=%d msg='%s'" % [DB.get_inventory_qty(17, 2), str(bs.call("get_last_message"))]
	_send_key_to(bs, KEY_ENTER)

	# (c) & (d) Key Items pocket: TOSS unreachable; Field Kit & Lift Gloves shown with exact §2 lines and 32x32 original icons (Item 201)
	bs.call("switch_pocket", 5) # key_items
	var rows_k: Array = bs.call("get_pocket_rows", 5) as Array
	var fk_idx := -1
	var lg_idx := -1
	for i in range(rows_k.size()):
		var rd: Dictionary = rows_k[i] as Dictionary
		if str(rd.get("flag", "")) == "field_kit":
			fk_idx = i
		elif str(rd.get("flag", "")) == "lift_gloves":
			lg_idx = i
	if fk_idx < 0 or lg_idx < 0:
		remove_child(bs); bs.free()
		return "(d): Field Kit or Lift Gloves missing from Key Items pocket: %s" % str(rows_k)
	if not bool((rows_k[fk_idx] as Dictionary).get("has_icon", false)) or not bool((rows_k[lg_idx] as Dictionary).get("has_icon", false)):
		remove_child(bs); bs.free()
		return "(d): original key items should report has_icon=true (Item 201)"
	var fk_tex: Texture2D = ItemIconsRef.icon_for_key_flag("field_kit")
	var lg_tex: Texture2D = ItemIconsRef.icon_for_key_flag("lift_gloves")
	if fk_tex == null or fk_tex.get_size().x <= 0.0 or lg_tex == null or lg_tex.get_size().x <= 0.0:
		remove_child(bs); bs.free()
		return "(d): icon_for_key_flag missing texture for field_kit/lift_gloves"
	bs.call("select_row", fk_idx)
	var fk_line := "Shears for brush and a hammer for cracked rock. It clears small things out of the way."
	if not _audit_contains_text(bs, "Field Kit") or not _audit_contains_text(bs, fk_line):
		remove_child(bs); bs.free()
		return "(d): Field Kit title or verbatim §2 line missing"
	if not _has_rendered_icon_tex(bs.get("_left_layer") as Node, fk_tex, 48.0, 48.0) or not _has_rendered_icon_tex(bs.get("_right_layer") as Node, fk_tex, 24.0, 24.0):
		remove_child(bs); bs.free()
		return "(d): Field Kit icon TextureRect missing from detail or list panel"
	bs.call("select_row", lg_idx)
	var lg_line := "Heavy work gloves. Walk into a boulder to push it one step."
	if not _audit_contains_text(bs, "Lift Gloves") or not _audit_contains_text(bs, lg_line):
		remove_child(bs); bs.free()
		return "(d): Lift Gloves title or verbatim §2 line missing"
	if not _has_rendered_icon_tex(bs.get("_left_layer") as Node, lg_tex, 48.0, 48.0) or not _has_rendered_icon_tex(bs.get("_right_layer") as Node, lg_tex, 24.0, 24.0):
		remove_child(bs); bs.free()
		return "(d): Lift Gloves icon TextureRect missing from detail or list panel"
	# Verify TOSS cannot be reached in Key Items (both on bag key item 427 and on Field Kit)
	for test_ki in [0, fk_idx]:
		bs.call("select_row", test_ki)
		_send_key_to(bs, KEY_ENTER) # menu
		if bool(bs.call("is_menu_action_enabled", 2)):
			remove_child(bs); bs.free()
			return "(c): TOSS reported enabled in Key Items pocket"
		for _step in range(5):
			_send_key_to(bs, KEY_DOWN)
			if str(bs.call("get_menu_action")) == "TOSS":
				remove_child(bs); bs.free()
				return "(c): Down reached TOSS in Key Items pocket"
		_send_key_to(bs, KEY_X) # back to browse

	# Verify no text overflows across rendered audit
	var ovs: Array = bs.call("get_overflow_entries") as Array
	remove_child(bs)
	bs.free()
	if not ovs.is_empty():
		return "text overflow in FieldBagScreen: %s" % str(ovs[0])
	return ""


func _collect_ids_from_variant(v: Variant, rx: RegEx, out_set: Dictionary) -> void:
	if v is Dictionary:
		var d := v as Dictionary
		if d.has("item_id") and (d["item_id"] is int or d["item_id"] is float):
			out_set[int(d["item_id"])] = true
		for val in d.values():
			_collect_ids_from_variant(val, rx, out_set)
	elif v is Array:
		for el in (v as Array):
			_collect_ids_from_variant(el, rx, out_set)
	elif v is String:
		for m in rx.search_all(v as String):
			out_set[m.get_string(1).to_int()] = true


func _scan_json_dir_for_item_ids(dir_path: String, rx: RegEx, out_set: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fn := dir.get_next()
	while not fn.is_empty():
		if not fn.begins_with("."):
			var full := dir_path.path_join(fn)
			if dir.current_is_dir():
				_scan_json_dir_for_item_ids(full, rx, out_set)
			elif fn.ends_with(".json"):
				var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full))
				if parsed != null:
					_collect_ids_from_variant(parsed, rx, out_set)
		fn = dir.get_next()
	dir.list_dir_end()


func _compute_holdable_item_ids() -> Dictionary:
	var out: Dictionary = {427: true}
	var rx := RegEx.new()
	rx.compile("\\{item:(\\d+)\\}")
	var tbl: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/item_tables.json"))
	if tbl != null:
		_collect_ids_from_variant(tbl, rx, out)
	_scan_json_dir_for_item_ids("res://data", rx, out)
	return out


func _check_e_item_icon_map_and_icons() -> String:
	var map_path := ItemIconsRef.map_path()
	if not FileAccess.file_exists(map_path):
		return "(e): missing %s" % map_path
	var raw_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(map_path))
	if not (raw_parsed is Dictionary):
		return "(e): %s is not a JSON object" % map_path
	var raw_dict := raw_parsed as Dictionary
	if raw_dict.is_empty():
		return "(e): %s is empty" % map_path
	var holdable := _compute_holdable_item_ids()
	for k in raw_dict.keys():
		var ks := str(k).strip_edges()
		if not ks.is_valid_int():
			return "(e): non-integer item key '%s' in item_icon_map.json" % ks
		var iid := ks.to_int()
		if not holdable.has(iid):
			return "(e): item %d in item_icon_map.json is not among the %d holdable items" % [iid, holdable.size()]
		var val_v: Variant = raw_dict[k]
		if not (val_v is int or val_v is float):
			return "(e): item %d has non-numeric icon value '%s'" % [iid, str(val_v)]
		var icon_n := int(val_v)
		if icon_n < 0 or icon_n > 475:
			return "(e): item %d icon number %d out of range 0..475" % [iid, icon_n]
	# Check known battle-bag (holdable subset) and reviewer berries
	var known := {2: 1, 3: 2, 4: 3, 6: 5, 7: 6, 8: 7, 9: 8, 17: 11, 18: 12, 20: 14, 27: 18, 126: 81, 127: 82, 128: 83, 129: 84, 132: 87, 134: 89, 135: 90}
	for kid in known.keys():
		if ItemIconsRef.icon_index_for(int(kid)) != int(known[kid]):
			return "(e): known item %d expected icon %d, got %d" % [int(kid), int(known[kid]), ItemIconsRef.icon_index_for(int(kid))]
	# Verify ItemIcons.icon_for returns valid trimmed textures (both fallback and ROM if available)
	for iid_chk in [2, 17, 132, 427]:
		var fb_tex := ItemIconsRef.icon_for(iid_chk, AssetDBRef.DEFAULT_CACHE_DIR, true)
		if fb_tex == null or fb_tex.get_size().x <= 0.0:
			return "(e): fallback icon_for(%d) returned null/empty texture" % iid_chk
		var rom_tex := ItemIconsRef.icon_for(iid_chk, AssetDBRef.DEFAULT_CACHE_DIR, false)
		if rom_tex == null or rom_tex.get_size().x <= 0.0:
			return "(e): icon_for(%d) returned null/empty texture" % iid_chk
	# Verify Item 201 original Key Item PNGs and lookup
	for flag_pair in [["field_kit", "res://assets/original/icons/key_field_kit.png"], ["lift_gloves", "res://assets/original/icons/key_lift_gloves.png"]]:
		var kf := str(flag_pair[0])
		var kpath := str(flag_pair[1])
		var raw_im := Image.load_from_file(ProjectSettings.globalize_path(kpath))
		if raw_im == null or raw_im.is_empty() or raw_im.get_size() != Vector2i(32, 32):
			return "(e): original key icon %s missing or not 32x32" % kpath
		var ktex := ItemIconsRef.icon_for_key_flag(kf)
		var exp_rect := raw_im.get_used_rect()
		if ktex == null or Vector2i(ktex.get_size()) != exp_rect.size:
			return "(e): icon_for_key_flag('%s') size mismatch (got %s, expected %s)" % [kf, str(ktex.get_size() if ktex != null else Vector2.ZERO), str(exp_rect.size)]
	if ItemIconsRef.icon_for_key_flag("nonexistent_key_flag") != null:
		return "(e): icon_for_key_flag should return null for unknown flags"
	return ""


func _find_pocket_item_row(bs: Control, pocket_idx: int, item_id: int) -> int:
	var rows: Array = bs.call("get_pocket_rows", pocket_idx) as Array
	for i in range(rows.size()):
		if int((rows[i] as Dictionary).get("item_id", 0)) == item_id:
			return i
	return -1


func _bag_use_item(bs: Control, pocket_idx: int, item_id: int, party_slot: int = -1, action_steps: int = 0) -> String:
	bs.call("switch_pocket", pocket_idx)
	var row_idx := _find_pocket_item_row(bs, pocket_idx, item_id)
	if row_idx < 0:
		return "MISSING_ITEM_%d" % item_id
	bs.call("select_row", row_idx)
	_send_key_to(bs, KEY_ENTER)
	for _a in range(action_steps):
		_send_key_to(bs, KEY_DOWN)
	_send_key_to(bs, KEY_ENTER)
	if party_slot >= 0 and str(bs.call("get_mode")) == "party":
		var cur := int(bs.call("get_party_index"))
		while cur < party_slot:
			_send_key_to(bs, KEY_DOWN)
			cur = int(bs.call("get_party_index"))
		while cur > party_slot:
			_send_key_to(bs, KEY_UP)
			cur = int(bs.call("get_party_index"))
		_send_key_to(bs, KEY_ENTER)
	if str(bs.call("get_mode")) == "move":
		_send_key_to(bs, KEY_ENTER)
	var msg := str(bs.call("get_last_message"))
	if str(bs.call("get_mode")) == "message":
		_send_key_to(bs, KEY_ENTER)
	return msg


func _check_f_pinned_bag_lines() -> String:
	_reset_db()
	var mon0 := _make_mon("fb_lines_0", 25, 20, 10, StatsRef.STATUS_NONE, 0)
	mon0.moves = [
		{"move_id": 33, "pp": 20, "pp_max": 35, "pp_ups": 0},
		{"move_id": 45, "pp": 5, "pp_max": 30, "pp_ups": 0},
	]
	var mon1 := _make_mon("fb_lines_1", 1, 20, 0, StatsRef.STATUS_NONE, 0)
	var mon2 := _make_mon("fb_lines_2", 4, 20, -1, StatsRef.STATUS_PAR, 0)
	var mon3 := _make_mon("fb_lines_3", 7, 20, -1, StatsRef.STATUS_NONE, 132)
	mon3.stamina = 20
	mon3.moves = [{"move_id": 33, "pp": 35, "pp_max": 35, "pp_ups": 0}]
	for i_m in range(4):
		var m_arr := [mon0, mon1, mon2, mon3]
		DB.save_pokemon_instance(m_arr[i_m])
		DB.set_party_slot(i_m, m_arr[i_m].uid)

	var mhp0 := maxi(1, int(mon0.get_max_hp({}, AssetDBRef.DEFAULT_CACHE_DIR)))
	var exp_heal := mini(mhp0 - 10, int(BagActionsRef.HP_HEAL_AMOUNTS[17]))

	for grant_pair in [[17, 2], [28, 1], [22, 1], [38, 1], [40, 1], [41, 1], [51, 1], [45, 1], [30, 1], [76, 1], [79, 1], [219, 2], [4, 1]]:
		FieldBagServiceRef.grant_item(DB, int(grant_pair[0]), int(grant_pair[1]))

	var b_scr := load(BAG_SCRIPT_PATH) as GDScript
	if b_scr == null:
		return "(f): failed to load res://ui/field_bag_screen.gd"
	var bs: Control = b_scr.new() as Control
	add_child(bs)
	bs.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, true)

	var n0 := TextTokensRef.resolve("{species:25}", AssetDBRef.DEFAULT_CACHE_DIR)
	var n1 := TextTokensRef.resolve("{species:1}", AssetDBRef.DEFAULT_CACHE_DIR)
	var n2 := TextTokensRef.resolve("{species:4}", AssetDBRef.DEFAULT_CACHE_DIR)
	var n3 := TextTokensRef.resolve("{species:7}", AssetDBRef.DEFAULT_CACHE_DIR)
	var mv33 := TextTokensRef.resolve("{move:33}", AssetDBRef.DEFAULT_CACHE_DIR)

	var cases := [
		[1, 17, 0, 0, "%s got back %d HP." % [n0, exp_heal], "heal"],
		[1, 28, 1, 0, "%s is back on its feet." % n1, "revive"],
		[1, 22, 2, 0, "%s feels well again." % n2, "status_cure"],
		[1, 38, 0, 0, "%s got back 10 PP." % mv33, "pp_one"],
		[1, 40, 0, 0, "Each of %s's moves got back up to 10 PP." % n0, "item_40"],
		[1, 41, 0, 0, "All of %s's moves have full PP again." % n0, "item_41"],
		[1, 51, 0, 0, "%s can be used more often now." % mv33, "pp_raise"],
		[0, 76, -1, 0, "Wild Pokémon weaker than your lead will stay away for 200 steps.", "repel_200"],
		[0, 79, -1, 0, "A repel is still working. Save this one for later.", "repel_active"],
		[1, 45, 0, 0, "%s looks stronger." % n0, "vitamin"],
		[1, 30, 3, 0, "%s looks rested." % n3, "stamina"],
		[1, 17, 3, 0, "It won't do anything for %s." % n3, "no_effect"],
		[2, 4, -1, 0, "There's no use for that here.", "no_use"],
		[0, 219, 0, 1, "%s is holding %s now." % [n0, TextTokensRef.resolve("{item:219}", AssetDBRef.DEFAULT_CACHE_DIR)], "give_empty"],
		[0, 219, 3, 1, "%s gave you %s and is holding %s now." % [n3, TextTokensRef.resolve("{item:132}", AssetDBRef.DEFAULT_CACHE_DIR), TextTokensRef.resolve("{item:219}", AssetDBRef.DEFAULT_CACHE_DIR)], "give_swap"],
	]
	for c in cases:
		var got := _bag_use_item(bs, int(c[0]), int(c[1]), int(c[2]), int(c[3]))
		if got != str(c[4]):
			remove_child(bs); bs.free()
			return "(f:%s): expected '%s', got '%s'" % [str(c[5]), str(c[4]), got]

	var ovs: Array = bs.call("get_overflow_entries") as Array
	remove_child(bs)
	bs.free()
	if not ovs.is_empty():
		return "(f): text overflow in FieldBagScreen: %s" % str(ovs[0])
	return ""


func _open_item_party(bs: Control, pocket_idx: int, item_id: int, party_slot: int = -1) -> bool:
	bs.call("switch_pocket", pocket_idx)
	var rows: Array = bs.call("get_pocket_rows", pocket_idx) as Array
	for i in range(rows.size()):
		if int((rows[i] as Dictionary).get("item_id", 0)) == item_id:
			bs.call("select_row", i)
			_send_key_to(bs, KEY_ENTER)
			_send_key_to(bs, KEY_ENTER)
			if str(bs.call("get_mode")) != "party":
				return false
			if party_slot >= 0:
				var cur := int(bs.call("get_party_index"))
				while cur < party_slot:
					_send_key_to(bs, KEY_DOWN)
					cur = int(bs.call("get_party_index"))
				while cur > party_slot:
					_send_key_to(bs, KEY_UP)
					cur = int(bs.call("get_party_index"))
			return true
	return false


func _fail_bs(bs: Control, msg: String) -> String:
	if bs != null and is_instance_valid(bs):
		if bs.get_parent() == self:
			remove_child(bs)
		bs.free()
	return msg


func _check_g_which_move_picker() -> String:
	_reset_db()
	var mon0 := _make_mon("fb_mv_0", 25, 20, -1)
	mon0.moves = [
		{"move_id": 33, "pp": 34, "pp_max": 35, "pp_ups": 0},
		{"move_id": 45, "pp": 5, "pp_max": 40, "pp_ups": 0},
		{"move_id": 84, "pp": 30, "pp_max": 30, "pp_ups": 3},
		{"move_id": 98, "pp": 1, "pp_max": 1, "pp_ups": 0},
	]
	DB.save_pokemon_instance(mon0)
	DB.set_party_slot(0, mon0.uid)

	var mon1 := _make_mon("fb_mv_1", 1, 20, -1)
	mon1.moves = [
		{"move_id": 33, "pp": 35, "pp_max": 35, "pp_ups": 3},
		{"move_id": 98, "pp": 1, "pp_max": 1, "pp_ups": 0},
	]
	DB.save_pokemon_instance(mon1)
	DB.set_party_slot(1, mon1.uid)

	FieldBagServiceRef.grant_item(DB, 38, 2)
	FieldBagServiceRef.grant_item(DB, 39, 1)
	FieldBagServiceRef.grant_item(DB, 40, 1)
	FieldBagServiceRef.grant_item(DB, 51, 2)
	FieldBagServiceRef.grant_item(DB, 53, 1)

	var b_scr := load(BAG_SCRIPT_PATH) as GDScript
	if b_scr == null:
		return "(g): failed to load res://ui/field_bag_screen.gd"
	var bs: Control = b_scr.new() as Control
	add_child(bs)
	bs.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, true)

	# (g:a) Item 38 enters move picker, renders §3a header & PP rows cleanly, restores chosen slot 1
	if not _open_item_party(bs, 1, 38, 0):
		return _fail_bs(bs, "(g:a): failed to reach party for item 38")
	_send_key_to(bs, KEY_ENTER)
	var mode_a := str(bs.call("get_mode"))
	if mode_a != "move":
		return _fail_bs(bs, "(g:a): expected mode 'move' for item 38, got '%s'" % mode_a)
	var exp_hdr := "Use %s on which move?" % TextTokensRef.resolve("{item:38}", AssetDBRef.DEFAULT_CACHE_DIR)
	for needle in [exp_hdr, "PP 34/35", "PP 5/40"]:
		if not _audit_contains_text(bs, needle):
			return _fail_bs(bs, "(g:a): move picker audit missing '%s'" % needle)
	var mv_ovs: Array = bs.call("get_overflow_entries") as Array
	if not mv_ovs.is_empty():
		return _fail_bs(bs, "(g:a): text overflow in move picker: %s" % str(mv_ovs[0]))
	if not bool(bs.call("is_move_enabled", 0)) or not bool(bs.call("is_move_enabled", 1)) or bool(bs.call("is_move_enabled", 2)) or bool(bs.call("is_move_enabled", 3)):
		return _fail_bs(bs, "(g:a): unexpected move enable flags for item 38")
	var mv_i := int(bs.call("get_move_index"))
	if mv_i != 0:
		return _fail_bs(bs, "(g:a): expected initial move index 0, got %d" % mv_i)
	_send_key_to(bs, KEY_DOWN)
	if int(bs.call("get_move_index")) != 1:
		return _fail_bs(bs, "(g:a): KEY_DOWN did not move to slot 1")
	_send_key_to(bs, KEY_DOWN)
	if int(bs.call("get_move_index")) != 0:
		return _fail_bs(bs, "(g:b): KEY_DOWN did not skip full-PP slots 2..3 back to 0")
	_send_key_to(bs, KEY_UP)
	if int(bs.call("get_move_index")) != 1:
		return _fail_bs(bs, "(g:b): KEY_UP did not skip full-PP slots 3..2 back to 1")
	_send_key_to(bs, KEY_ENTER)
	var exp_45 := "%s got back 10 PP." % TextTokensRef.resolve("{move:45}", AssetDBRef.DEFAULT_CACHE_DIR)
	var got_mode_45 := str(bs.call("get_mode"))
	var got_msg_45 := str(bs.call("get_last_message"))
	if got_mode_45 != "message" or got_msg_45 != exp_45:
		return _fail_bs(bs, "(g:a): expected '%s', got mode='%s' msg='%s'" % [exp_45, got_mode_45, got_msg_45])
	var m0_after := DB.load_pokemon_instance("fb_mv_0")
	if int((m0_after.moves[0] as Dictionary).get("pp", 0)) != 34 or int((m0_after.moves[1] as Dictionary).get("pp", 0)) != 15:
		return _fail_bs(bs, "(g:a): expected moves[0]=34 moves[1]=15 after item 38 on slot 1, got %s" % str(m0_after.moves))
	if DB.get_inventory_qty(38, 2) != 1:
		return _fail_bs(bs, "(g:a): expected item 38 qty=1, got %d" % DB.get_inventory_qty(38, 2))
	_send_key_to(bs, KEY_ENTER)

	# (g:b) All moves full on mon1: disabled rows kept, Enter does nothing, X returns to party keeping item
	if not _open_item_party(bs, 1, 38, 1):
		return _fail_bs(bs, "(g:b): failed to reopen party for item 38")
	_send_key_to(bs, KEY_ENTER)
	var mode_b := str(bs.call("get_mode"))
	var idx_b := int(bs.call("get_move_index"))
	if mode_b != "move" or idx_b != -1:
		return _fail_bs(bs, "(g:b): expected move mode index -1 when all moves full, got mode='%s' idx=%d" % [mode_b, idx_b])
	_send_key_to(bs, KEY_DOWN)
	_send_key_to(bs, KEY_ENTER)
	if str(bs.call("get_mode")) != "move" or DB.get_inventory_qty(38, 2) != 1:
		return _fail_bs(bs, "(g:b): Enter on disabled move should do nothing and keep item 38")
	_send_key_to(bs, KEY_X)
	if str(bs.call("get_mode")) != "party" or DB.get_inventory_qty(38, 2) != 1:
		return _fail_bs(bs, "(g:d): X from move picker should return to party and keep item 38")
	_send_key_to(bs, KEY_X)
	_send_key_to(bs, KEY_X)

	# (g:d) Esc from item 39 move picker returns to party keeping item, then confirming applies item 39
	if not _open_item_party(bs, 1, 39, 0):
		return _fail_bs(bs, "(g:d): failed to open party for item 39")
	_send_key_to(bs, KEY_ENTER)
	if str(bs.call("get_mode")) != "move":
		return _fail_bs(bs, "(g:d): item 39 should open move picker")
	_send_key_to(bs, KEY_ESCAPE)
	if str(bs.call("get_mode")) != "party" or DB.get_inventory_qty(39, 2) != 1:
		return _fail_bs(bs, "(g:d): Esc from move picker should return to party keeping item 39")
	_send_key_to(bs, KEY_ENTER)
	_send_key_to(bs, KEY_ENTER)
	var exp_33 := "%s got back 1 PP." % TextTokensRef.resolve("{move:33}", AssetDBRef.DEFAULT_CACHE_DIR)
	var got_msg_39 := str(bs.call("get_last_message"))
	if got_msg_39 != exp_33 or DB.get_inventory_qty(39, 2) != 0:
		return _fail_bs(bs, "(g:d): item 39 confirm failed (msg='%s', qty=%d)" % [got_msg_39, DB.get_inventory_qty(39, 2)])
	_send_key_to(bs, KEY_ENTER)

	# Initial cursor skips disabled slot 0 (35/35) -> lands on slot 1 (15/40); click on disabled slot 0 does nothing
	if not _open_item_party(bs, 1, 38, 0):
		return _fail_bs(bs, "(g:skip_first): failed to open party for item 38")
	_send_key_to(bs, KEY_ENTER)
	if str(bs.call("get_mode")) != "move" or int(bs.call("get_move_index")) != 1:
		return _fail_bs(bs, "(g:skip_first): expected initial move index 1 when slot 0 full, got %d" % int(bs.call("get_move_index")))
	_send_click_to(bs, Vector2(348.0, 60.0))
	if str(bs.call("get_mode")) != "move" or int(bs.call("get_move_index")) != 1 or DB.get_inventory_qty(38, 2) != 1:
		return _fail_bs(bs, "(g:click_disabled): click on disabled move row changed state unexpectedly")
	_send_key_to(bs, KEY_X)
	_send_key_to(bs, KEY_X)
	_send_key_to(bs, KEY_X)

	# (g:c) Items 51/53 disable pp_ups>=3 and pp_max<=1, skip them, and raise selected move
	if not _open_item_party(bs, 1, 51, 1):
		return _fail_bs(bs, "(g:c): failed to open party for item 51")
	_send_key_to(bs, KEY_ENTER)
	if str(bs.call("get_mode")) != "move" or int(bs.call("get_move_index")) != -1:
		return _fail_bs(bs, "(g:c): expected all moves disabled for item 51 on mon1")
	_send_key_to(bs, KEY_ENTER)
	if str(bs.call("get_mode")) != "move" or DB.get_inventory_qty(51, 2) != 2:
		return _fail_bs(bs, "(g:c): Enter on disabled move for item 51 should keep item")
	_send_key_to(bs, KEY_X)
	_send_key_to(bs, KEY_X)
	_send_key_to(bs, KEY_X)

	if not _open_item_party(bs, 1, 53, 0):
		return _fail_bs(bs, "(g:c): failed to open party for item 53")
	_send_key_to(bs, KEY_ENTER)
	if str(bs.call("get_mode")) != "move":
		return _fail_bs(bs, "(g:c): item 53 should open move picker")
	if not bool(bs.call("is_move_enabled", 0)) or not bool(bs.call("is_move_enabled", 1)) or bool(bs.call("is_move_enabled", 2)) or bool(bs.call("is_move_enabled", 3)):
		return _fail_bs(bs, "(g:c): unexpected move enable flags for item 53")
	_send_key_to(bs, KEY_DOWN)
	_send_key_to(bs, KEY_DOWN)
	if int(bs.call("get_move_index")) != 0:
		return _fail_bs(bs, "(g:c): KEY_DOWN did not skip capped/pp_max=1 moves back to 0")
	_send_key_to(bs, KEY_UP)
	if int(bs.call("get_move_index")) != 1:
		return _fail_bs(bs, "(g:c): KEY_UP did not wrap past capped/pp_max=1 moves to 1")
	_send_key_to(bs, KEY_ENTER)
	var exp_53 := "%s can be used more often now." % TextTokensRef.resolve("{move:45}", AssetDBRef.DEFAULT_CACHE_DIR)
	var got_msg_53 := str(bs.call("get_last_message"))
	if got_msg_53 != exp_53 or DB.get_inventory_qty(53, 2) != 0:
		return _fail_bs(bs, "(g:c): item 53 confirm failed (msg='%s', qty=%d)" % [got_msg_53, DB.get_inventory_qty(53, 2)])
	var m0_raised := DB.load_pokemon_instance("fb_mv_0")
	if int((m0_raised.moves[1] as Dictionary).get("pp_ups", 0)) != 3:
		return _fail_bs(bs, "(g:c): expected moves[1] pp_ups=3 after item 53, got %s" % str(m0_raised.moves[1]))
	_send_key_to(bs, KEY_ENTER)

	# Contrast: Item 40 (all_moves == true) goes straight to message without entering move picker
	if not _open_item_party(bs, 1, 40, 0):
		return _fail_bs(bs, "(g:all_moves): failed to open party for item 40")
	_send_key_to(bs, KEY_ENTER)
	var mode_40 := str(bs.call("get_mode"))
	if mode_40 != "message":
		return _fail_bs(bs, "(g:all_moves): item 40 should skip move picker and show message, got '%s'" % mode_40)
	_send_key_to(bs, KEY_ENTER)

	remove_child(bs)
	bs.free()
	return ""


func _rendered_hint(bs: Control) -> String:
	for entry in (bs.call("get_text_audit") as Array):
		if entry is Dictionary and str((entry as Dictionary).get("source", "")) == "hint_bar":
			return str((entry as Dictionary).get("text", ""))
	return ""


func _check_h_give_disabled_on_key_items_and_mode_hints() -> String:
	_reset_db()
	var mon0 := _make_mon("fb_slip_0", 25, 20, 10)
	mon0.moves = [{"move_id": 33, "pp": 20, "pp_max": 35, "pp_ups": 0}]
	DB.save_pokemon_instance(mon0)
	DB.set_party_slot(0, mon0.uid)

	FieldBagServiceRef.grant_item(DB, 38, 1)
	FieldBagServiceRef.grant_item(DB, 219, 1)
	FieldBagServiceRef.grant_item(DB, 427, 1)
	DB.set_key_item_flag("field_kit", 1, 1)

	var b_scr := load(BAG_SCRIPT_PATH) as GDScript
	if b_scr == null:
		return "(h): failed to load res://ui/field_bag_screen.gd"
	var bs: Control = b_scr.new() as Control
	add_child(bs)
	bs.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, true)

	var h_pocket := "Left / Right  pocket        Up / Down  choose        Enter  use, give or toss        X  close"
	var h_key_items := "Left / Right  pocket        Up / Down  choose        Enter  use        X  close"
	var h_use := "Up / Down  choose        Enter  use        X  back"
	var h_give := "Up / Down  choose        Enter  give        X  back"

	# (h:a, falsifying) Key Items disable both GIVE and TOSS, unreachable by Up/Down or click
	bs.call("switch_pocket", 5)
	if _rendered_hint(bs) != h_key_items:
		return _fail_bs(bs, "(h:b): Key Items browse hint mismatch: '%s'" % _rendered_hint(bs))
	var rows_k: Array = bs.call("get_pocket_rows", 5) as Array
	var ki_427 := -1
	var ki_fk := -1
	for i in range(rows_k.size()):
		var rd: Dictionary = rows_k[i] as Dictionary
		if int(rd.get("item_id", 0)) == 427:
			ki_427 = i
		elif str(rd.get("flag", "")) == "field_kit":
			ki_fk = i
	if ki_427 < 0 or ki_fk < 0:
		return _fail_bs(bs, "(h:a): missing Key Items test rows")
	for row_idx in [ki_427, ki_fk]:
		bs.call("select_row", row_idx)
		_send_key_to(bs, KEY_ENTER)
		if str(bs.call("get_mode")) != "menu" or _rendered_hint(bs) != h_key_items:
			return _fail_bs(bs, "(h:b): Key Items menu mode or hint mismatch")
		if bool(bs.call("is_menu_action_enabled", 1)) or bool(bs.call("is_menu_action_enabled", 2)):
			return _fail_bs(bs, "(h:a): GIVE or TOSS enabled on Key Items row %d" % row_idx)
		if str(bs.call("get_menu_action")) != "USE":
			return _fail_bs(bs, "(h:a): expected initial menu action USE, got '%s'" % str(bs.call("get_menu_action")))
		for _step in range(4):
			_send_key_to(bs, KEY_DOWN)
			if str(bs.call("get_menu_action")) != "USE":
				return _fail_bs(bs, "(h:a): Down reached '%s' on Key Items" % str(bs.call("get_menu_action")))
		for _step in range(4):
			_send_key_to(bs, KEY_UP)
			if str(bs.call("get_menu_action")) != "USE":
				return _fail_bs(bs, "(h:a): Up reached '%s' on Key Items" % str(bs.call("get_menu_action")))
		if row_idx == 0:
			_send_click_to(bs, Vector2(874.0, 71.0))
			if str(bs.call("get_mode")) != "menu" or str(bs.call("get_menu_action")) != "USE":
				return _fail_bs(bs, "(h:a): click on disabled GIVE acted on Key Items")
		_send_key_to(bs, KEY_X)

	# (h:b) Each mode renders exact §3a hint bar without overflow
	bs.call("switch_pocket", 1)
	if _rendered_hint(bs) != h_pocket:
		return _fail_bs(bs, "(h:b): medicine browse hint mismatch: '%s'" % _rendered_hint(bs))
	var idx38 := _find_pocket_item_row(bs, 1, 38)
	if idx38 < 0:
		return _fail_bs(bs, "(h:b): missing item 38 in medicine")

	bs.call("select_row", idx38)
	_send_key_to(bs, KEY_ENTER) # menu
	if _rendered_hint(bs) != h_pocket:
		return _fail_bs(bs, "(h:b): menu hint mismatch: '%s'" % _rendered_hint(bs))
	_send_key_to(bs, KEY_ENTER) # party (USE)
	if str(bs.call("get_mode")) != "party" or _rendered_hint(bs) != h_use:
		return _fail_bs(bs, "(h:b): party USE hint mismatch: '%s'" % _rendered_hint(bs))
	_send_key_to(bs, KEY_ENTER) # move
	if str(bs.call("get_mode")) != "move" or _rendered_hint(bs) != h_use:
		return _fail_bs(bs, "(h:b): move picker hint mismatch: '%s'" % _rendered_hint(bs))
	_send_key_to(bs, KEY_ENTER) # message
	if str(bs.call("get_mode")) != "message" or _rendered_hint(bs) != h_pocket:
		return _fail_bs(bs, "(h:b): message hint mismatch: '%s'" % _rendered_hint(bs))
	_send_key_to(bs, KEY_ENTER) # browse
	if str(bs.call("get_mode")) != "browse" or _rendered_hint(bs) != h_pocket:
		return _fail_bs(bs, "(h:b): post-message browse hint mismatch: '%s'" % _rendered_hint(bs))

	bs.call("switch_pocket", 0)
	var idx219 := _find_pocket_item_row(bs, 0, 219)
	if idx219 < 0:
		return _fail_bs(bs, "(h:b): missing holdable item 219 in pocket 0")
	bs.call("select_row", idx219)
	_send_key_to(bs, KEY_ENTER) # menu
	_send_key_to(bs, KEY_DOWN) # GIVE
	_send_key_to(bs, KEY_ENTER) # party (GIVE)
	if str(bs.call("get_mode")) != "party" or _rendered_hint(bs) != h_give:
		return _fail_bs(bs, "(h:b): party GIVE hint mismatch: '%s'" % _rendered_hint(bs))
	_send_key_to(bs, KEY_X) # menu
	_send_key_to(bs, KEY_DOWN) # TOSS
	_send_key_to(bs, KEY_ENTER) # toss_confirm
	if str(bs.call("get_mode")) != "toss_confirm" or _rendered_hint(bs) != h_pocket:
		return _fail_bs(bs, "(h:b): toss_confirm hint mismatch: '%s'" % _rendered_hint(bs))
	_send_key_to(bs, KEY_X) # menu
	if _rendered_hint(bs) != h_pocket:
		return _fail_bs(bs, "(h:b): menu after toss hint mismatch: '%s'" % _rendered_hint(bs))
	_send_key_to(bs, KEY_X) # browse
	if _rendered_hint(bs) != h_pocket:
		return _fail_bs(bs, "(h:b): final browse hint mismatch: '%s'" % _rendered_hint(bs))

	var ovs: Array = bs.call("get_overflow_entries") as Array
	if not ovs.is_empty():
		return _fail_bs(bs, "(h): text overflow in FieldBagScreen: %s" % str(ovs[0]))
	remove_child(bs)
	bs.free()
	return ""


## (e, falsifying; Item 216) Key Items pocket shows "Enter  use", while the other five pockets keep h_pocket.
func _check_i_key_items_hint() -> String:
	_reset_db()
	FieldBagServiceRef.grant_item(DB, 78, 1)
	FieldBagServiceRef.grant_item(DB, 17, 1)
	FieldBagServiceRef.grant_item(DB, 4, 1)
	FieldBagServiceRef.grant_item(DB, 318, 1)
	FieldBagServiceRef.grant_item(DB, 132, 1)
	FieldBagServiceRef.grant_item(DB, 427, 1)
	var b_scr := load(BAG_SCRIPT_PATH) as GDScript
	var bs: Control = b_scr.new() as Control
	add_child(bs)
	bs.call("open_for_db", DB, AssetDBRef.DEFAULT_CACHE_DIR, true)

	var h_pocket := "Left / Right  pocket        Up / Down  choose        Enter  use, give or toss        X  close"
	var h_key_items := "Left / Right  pocket        Up / Down  choose        Enter  use        X  close"
	for pi in range(6):
		bs.call("switch_pocket", pi)
		var pid := str(bs.call("get_active_pocket_id"))
		var exp_h := h_key_items if pid == FieldBagServiceRef.POCKET_KEY_ITEMS else h_pocket
		var got_h := _rendered_hint(bs)
		if got_h != exp_h:
			return _fail_bs(bs, "(e): pocket '%s' browse hint '%s' != '%s'" % [pid, got_h, exp_h])
		bs.call("select_row", 0)
		_send_key_to(bs, KEY_ENTER)
		got_h = _rendered_hint(bs)
		if got_h != exp_h:
			return _fail_bs(bs, "(e): pocket '%s' menu hint '%s' != '%s'" % [pid, got_h, exp_h])
		_send_key_to(bs, KEY_X)
	var ovs: Array = bs.call("get_overflow_entries") as Array
	if not ovs.is_empty():
		return _fail_bs(bs, "(e): text overflow in FieldBagScreen: %s" % str(ovs[0]))
	remove_child(bs)
	bs.free()
	return ""


func run_test() -> bool:
	for fn in [
		Callable(self, "_check_a_open_pockets_close_indoor_and_home"),
		Callable(self, "_check_b_c_d_use_give_toss_and_key_items"),
		Callable(self, "_check_e_item_icon_map_and_icons"),
		Callable(self, "_check_f_pinned_bag_lines"),
		Callable(self, "_check_g_which_move_picker"),
		Callable(self, "_check_h_give_disabled_on_key_items_and_mode_hints"),
		Callable(self, "_check_i_key_items_hint"),
	]:
		var err: String = str(fn.call())
		if not err.is_empty():
			push_error("FAIL [field_bag_screen_test]: " + err)
			_cleanup_db()
			return false
	_cleanup_db()
	var hold_n := _compute_holdable_item_ids().size()
	var map_n := ItemIconsRef.load_icon_map().size()
	print("[FIELD BAG SCREEN TEST OK] a_open_pockets=PASS b_use_give_repel=PASS c_toss_rules=PASS d_key_items=PASS e_icon_map=%d/%d f_pinned_lines=PASS g_which_move=PASS h_bag_slips=PASS i_key_items_hint=PASS" % [map_n, hold_n])
	return true
