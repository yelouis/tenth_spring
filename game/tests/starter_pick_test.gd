extends Node

# starter_pick_test.gd — One-Time Starter City Pick Verification (Item 95 / Decision 86)
# Contract: docs/design_famous_places.md §3.1, docs/agent_execution_guide.md §4

const HomeHubScene := preload("res://scenes/home_hub.tscn")
const TownMapScene := preload("res://scenes/town_map.tscn")

const TEST_DB_PATH: String = "user://test/starter_pick_test.db"
const TEST_TMP_PATH: String = "user://test/starter_pick_test.db.tmp"
const FIXTURE_DB_PATH: String = "user://test/starter_pick_existing_test.db"
const FIXTURE_TMP_PATH: String = "user://test/starter_pick_existing_test.db.tmp"
const PHL_DB_PATH: String = "user://test/starter_pick_phl_test.db"
const PHL_TMP_PATH: String = "user://test/starter_pick_phl_test.db.tmp"
const PIT_DB_PATH: String = "user://test/starter_pick_pit_test.db"
const PIT_TMP_PATH: String = "user://test/starter_pick_pit_test.db.tmp"
const NY_DB_PATH: String = "user://test/starter_pick_ny_test.db"
const NY_TMP_PATH: String = "user://test/starter_pick_ny_test.db.tmp"

const EXPECTED_BODY: String = "Choose the great city nearest your home. The fog lifts there first. Wild Pokémon and trainers keep pace with your team wherever you go."


func _cleanup_file(path: String) -> void:
	for suf in ["", "-wal", "-shm", ".tmp"]:
		var p: String = path + str(suf)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _cleanup() -> void:
	DB.close()
	_cleanup_file(TEST_DB_PATH)
	_cleanup_file(FIXTURE_DB_PATH)
	_cleanup_file(PHL_DB_PATH)
	_cleanup_file(PIT_DB_PATH)
	_cleanup_file(NY_DB_PATH)
	DB.configure_paths(DB.DEFAULT_DB_PATH, DB.DEFAULT_DB_TMP_PATH)


func run_test() -> bool:
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	if not DB.assert_test_safe():
		push_error("FAIL [starter_pick_test]: DB.assert_test_safe failed")
		return false
	_cleanup()

	# 1. Fresh profile: StarterPickPanel shows, Distort unavailable, buttons are ["New York", "Philadelphia", "Pittsburgh", "Washington DC"]
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	var inv_before := DB.query_rows("SELECT COUNT(*) AS c FROM collected_item;")
	var inv_cnt_before: int = int(inv_before[0]["c"]) if not inv_before.is_empty() else 0

	var hub: Control = HomeHubScene.instantiate()
	add_child(hub)
	var pick_panel := hub.get_node_or_null("UI/StarterPickPanel") as PanelContainer
	var hub_panel := hub.get_node_or_null("UI/Panel") as PanelContainer
	var title_lbl := hub.get_node_or_null("UI/StarterPickPanel/Margin/VBox/TitleLabel") as Label
	var body_lbl := hub.get_node_or_null("UI/StarterPickPanel/Margin/VBox/BodyLabel") as Label
	var cities_vbox := hub.get_node_or_null("UI/StarterPickPanel/Margin/VBox/CitiesVBox") as VBoxContainer
	if pick_panel == null or not pick_panel.visible:
		push_error("FAIL [starter_pick_test]: StarterPickPanel not visible on fresh profile")
		hub.free()
		_cleanup()
		return false
	if hub_panel == null or hub_panel.visible or hub.distort_button == null or not hub.distort_button.disabled:
		push_error("FAIL [starter_pick_test]: Distort must be unavailable while starter pick is pending")
		hub.free()
		_cleanup()
		return false
	if title_lbl == null or title_lbl.text != "Where is home?" or body_lbl == null or body_lbl.text != EXPECTED_BODY:
		push_error("FAIL [starter_pick_test]: StarterPickPanel title/body mismatch")
		hub.free()
		_cleanup()
		return false
	if cities_vbox == null:
		push_error("FAIL [starter_pick_test]: CitiesVBox missing")
		hub.free()
		_cleanup()
		return false
	var btn_names: Array[String] = []
	var dc_btn: Button = null
	var ny_btn: Button = null
	var phl_btn: Button = null
	var pit_btn: Button = null
	for ch in cities_vbox.get_children():
		var b := ch as Button
		if b != null:
			btn_names.append(b.text)
			if b.text == "Washington DC":
				dc_btn = b
			elif b.text == "New York":
				ny_btn = b
			elif b.text == "Philadelphia":
				phl_btn = b
			elif b.text == "Pittsburgh":
				pit_btn = b
	if ny_btn == null:
		push_error("FAIL [starter_pick_test]: Expected ready starter city 'New York' in CitiesVBox, got %s" % str(btn_names))
		hub.free()
		_cleanup()
		return false
	if phl_btn == null:
		push_error("FAIL [starter_pick_test]: Expected ready starter city 'Philadelphia' in CitiesVBox, got %s" % str(btn_names))
		hub.free()
		_cleanup()
		return false
	if pit_btn == null:
		push_error("FAIL [starter_pick_test]: Expected ready starter city 'Pittsburgh' in CitiesVBox, got %s" % str(btn_names))
		hub.free()
		_cleanup()
		return false
	if dc_btn == null or btn_names != ["New York", "Philadelphia", "Pittsburgh", "Washington DC"]:
		push_error("FAIL [starter_pick_test]: Expected ready starter cities ['New York', 'Philadelphia', 'Pittsburgh', 'Washington DC'], got %s" % str(btn_names))
		hub.free()
		_cleanup()
		return false

	# 2. Choosing Washington DC sets starter_place, distort_list(starter), camp neighbourhood_state, inventory unchanged
	dc_btn.pressed.emit()
	if DB.get_db_meta("starter_place", "") != "city:washington-dc":
		push_error("FAIL [starter_pick_test]: starter_place meta not set to city:washington-dc")
		hub.free()
		_cleanup()
		return false
	var d_entry := DB.get_distort_entry("city:washington-dc")
	if d_entry.is_empty() or str(d_entry.get("reason", "")) != "starter":
		push_error("FAIL [starter_pick_test]: expected distort_list starter entry, got %s" % str(d_entry))
		hub.free()
		_cleanup()
		return false
	var camp_row := DB.get_neighbourhood_state("camp:washington-dc")
	if camp_row.is_empty():
		push_error("FAIL [starter_pick_test]: camp:washington-dc neighbourhood_state row missing")
		hub.free()
		_cleanup()
		return false
	var inv_after := DB.query_rows("SELECT COUNT(*) AS c FROM collected_item;")
	var inv_cnt_after: int = int(inv_after[0]["c"]) if not inv_after.is_empty() else 0
	if inv_cnt_after != inv_cnt_before:
		push_error("FAIL [starter_pick_test]: inventory changed during starter pick (%d -> %d)" % [inv_cnt_before, inv_cnt_after])
		hub.free()
		_cleanup()
		return false
	if pick_panel.visible or not hub_panel.visible or hub.distort_button.disabled:
		push_error("FAIL [starter_pick_test]: normal hub buttons did not appear after starter pick")
		hub.free()
		_cleanup()
		return false
	remove_child(hub)
	hub.free()

	# 3. After relaunch: no starter panel, and choosing again is refused
	DB.close()
	DB.configure_paths(TEST_DB_PATH, TEST_TMP_PATH)
	DB.init_db()
	var hub2: Control = HomeHubScene.instantiate()
	add_child(hub2)
	var pick2 := hub2.get_node_or_null("UI/StarterPickPanel") as PanelContainer
	var panel2 := hub2.get_node_or_null("UI/Panel") as PanelContainer
	if pick2 == null or pick2.visible or panel2 == null or not panel2.visible or hub2.distort_button.disabled:
		push_error("FAIL [starter_pick_test]: relaunch unexpectedly showed starter pick panel")
		hub2.free()
		_cleanup()
		return false
	if hub2.choose_starter_city("city:washington-dc"):
		push_error("FAIL [starter_pick_test]: choose_starter_city must refuse once starter_place is set")
		hub2.free()
		_cleanup()
		return false
	remove_child(hub2)
	hub2.free()

	# 4. Fixture save that already has a starter never sees the panel
	DB.close()
	DB.configure_paths(FIXTURE_DB_PATH, FIXTURE_TMP_PATH)
	DB.init_db()
	DB.set_db_meta("starter_place", "city:washington-dc")
	var hub3: Control = HomeHubScene.instantiate()
	add_child(hub3)
	var pick3 := hub3.get_node_or_null("UI/StarterPickPanel") as PanelContainer
	var panel3 := hub3.get_node_or_null("UI/Panel") as PanelContainer
	if pick3 == null or pick3.visible or panel3 == null or not panel3.visible:
		push_error("FAIL [starter_pick_test]: existing starter fixture saw starter pick panel")
		hub3.free()
		_cleanup()
		return false
	remove_child(hub3)
	hub3.free()

	# 5. Fresh profile choosing Philadelphia as starter sets starter_place, distort_list, camp:philadelphia;
	#    and TownMap shows Philadelphia enabled (not "Not built yet").
	DB.close()
	DB.configure_paths(PHL_DB_PATH, PHL_TMP_PATH)
	DB.init_db()
	var hub4: Control = HomeHubScene.instantiate()
	add_child(hub4)
	var cities4 := hub4.get_node_or_null("UI/StarterPickPanel/Margin/VBox/CitiesVBox") as VBoxContainer
	var phl_btn4: Button = null
	if cities4 != null:
		for ch in cities4.get_children():
			var b := ch as Button
			if b != null and b.text == "Philadelphia":
				phl_btn4 = b
				break
	if phl_btn4 == null:
		push_error("FAIL [starter_pick_test]: 'Philadelphia' starter button missing on fresh save")
		remove_child(hub4)
		hub4.free()
		_cleanup()
		return false
	phl_btn4.pressed.emit()
	if DB.get_db_meta("starter_place", "") != "city:philadelphia":
		push_error("FAIL [starter_pick_test]: starter_place meta not set to city:philadelphia")
		remove_child(hub4)
		hub4.free()
		_cleanup()
		return false
	var phl_entry := DB.get_distort_entry("city:philadelphia")
	if phl_entry.is_empty() or str(phl_entry.get("reason", "")) != "starter":
		push_error("FAIL [starter_pick_test]: expected city:philadelphia distort_list starter entry, got %s" % str(phl_entry))
		remove_child(hub4)
		hub4.free()
		_cleanup()
		return false
	if DB.get_neighbourhood_state("camp:philadelphia").is_empty():
		push_error("FAIL [starter_pick_test]: camp:philadelphia neighbourhood_state row missing")
		remove_child(hub4)
		hub4.free()
		_cleanup()
		return false
	remove_child(hub4)
	hub4.free()

	var tm: Control = TownMapScene.instantiate() as Control
	add_child(tm)
	tm.call("load_places_from_config", "res://config/famous_places.json")
	var phl_marker := tm.call("get_marker", "city:philadelphia") as Button
	if phl_marker == null or phl_marker.disabled or phl_marker.tooltip_text.contains("Status: Not built yet"):
		push_error("FAIL [starter_pick_test]: city:philadelphia marker should be live and enabled on TownMap")
		remove_child(tm)
		tm.free()
		_cleanup()
		return false
	remove_child(tm)
	tm.free()

	# 6. Fresh profile choosing Pittsburgh as starter sets starter_place, distort_list, camp:pittsburgh;
	#    and TownMap shows Pittsburgh enabled (not "Not built yet").
	DB.close()
	DB.configure_paths(PIT_DB_PATH, PIT_TMP_PATH)
	DB.init_db()
	var hub5: Control = HomeHubScene.instantiate()
	add_child(hub5)
	var cities5 := hub5.get_node_or_null("UI/StarterPickPanel/Margin/VBox/CitiesVBox") as VBoxContainer
	var pit_btn5: Button = null
	if cities5 != null:
		for ch in cities5.get_children():
			var b := ch as Button
			if b != null and b.text == "Pittsburgh":
				pit_btn5 = b
				break
	if pit_btn5 == null:
		push_error("FAIL [starter_pick_test]: 'Pittsburgh' starter button missing on fresh save")
		remove_child(hub5)
		hub5.free()
		_cleanup()
		return false
	pit_btn5.pressed.emit()
	if DB.get_db_meta("starter_place", "") != "city:pittsburgh":
		push_error("FAIL [starter_pick_test]: starter_place meta not set to city:pittsburgh")
		remove_child(hub5)
		hub5.free()
		_cleanup()
		return false
	var pit_entry := DB.get_distort_entry("city:pittsburgh")
	if pit_entry.is_empty() or str(pit_entry.get("reason", "")) != "starter":
		push_error("FAIL [starter_pick_test]: expected city:pittsburgh distort_list starter entry, got %s" % str(pit_entry))
		remove_child(hub5)
		hub5.free()
		_cleanup()
		return false
	if DB.get_neighbourhood_state("camp:pittsburgh").is_empty():
		push_error("FAIL [starter_pick_test]: camp:pittsburgh neighbourhood_state row missing")
		remove_child(hub5)
		hub5.free()
		_cleanup()
		return false
	remove_child(hub5)
	hub5.free()

	var tm2: Control = TownMapScene.instantiate() as Control
	add_child(tm2)
	tm2.call("load_places_from_config", "res://config/famous_places.json")
	var pit_marker := tm2.call("get_marker", "city:pittsburgh") as Button
	if pit_marker == null or pit_marker.disabled or pit_marker.tooltip_text.contains("Status: Not built yet"):
		push_error("FAIL [starter_pick_test]: city:pittsburgh marker should be live and enabled on TownMap")
		remove_child(tm2)
		tm2.free()
		_cleanup()
		return false
	remove_child(tm2)
	tm2.free()

	# 7. Fresh profile choosing New York as starter sets starter_place, distort_list, camp:new-york;
	#    and TownMap shows New York enabled (not "Not built yet").
	DB.close()
	DB.configure_paths(NY_DB_PATH, NY_TMP_PATH)
	DB.init_db()
	var hub6: Control = HomeHubScene.instantiate()
	add_child(hub6)
	var cities6 := hub6.get_node_or_null("UI/StarterPickPanel/Margin/VBox/CitiesVBox") as VBoxContainer
	var ny_btn6: Button = null
	if cities6 != null:
		for ch in cities6.get_children():
			var b := ch as Button
			if b != null and b.text == "New York":
				ny_btn6 = b
				break
	if ny_btn6 == null:
		push_error("FAIL [starter_pick_test]: 'New York' starter button missing on fresh save")
		remove_child(hub6)
		hub6.free()
		_cleanup()
		return false
	ny_btn6.pressed.emit()
	if DB.get_db_meta("starter_place", "") != "city:new-york":
		push_error("FAIL [starter_pick_test]: starter_place meta not set to city:new-york")
		remove_child(hub6)
		hub6.free()
		_cleanup()
		return false
	var ny_entry := DB.get_distort_entry("city:new-york")
	if ny_entry.is_empty() or str(ny_entry.get("reason", "")) != "starter":
		push_error("FAIL [starter_pick_test]: expected city:new-york distort_list starter entry, got %s" % str(ny_entry))
		remove_child(hub6)
		hub6.free()
		_cleanup()
		return false
	if DB.get_neighbourhood_state("camp:new-york").is_empty():
		push_error("FAIL [starter_pick_test]: camp:new-york neighbourhood_state row missing")
		remove_child(hub6)
		hub6.free()
		_cleanup()
		return false
	remove_child(hub6)
	hub6.free()

	var tm3: Control = TownMapScene.instantiate() as Control
	add_child(tm3)
	tm3.call("load_places_from_config", "res://config/famous_places.json")
	var ny_marker := tm3.call("get_marker", "city:new-york") as Button
	if ny_marker == null or ny_marker.disabled or ny_marker.tooltip_text.contains("Status: Not built yet"):
		push_error("FAIL [starter_pick_test]: city:new-york marker should be live and enabled on TownMap")
		remove_child(tm3)
		tm3.free()
		_cleanup()
		return false
	remove_child(tm3)
	tm3.free()

	_cleanup()
	return true
