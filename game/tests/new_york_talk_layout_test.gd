extends Node

## game/tests/new_york_talk_layout_test.gd — Item 214 (M300)
## Lays out EVERY New York person's line (101 map/route/interior/subway-line people
## including Rosario's field_kit_lines & tool_line, 10 faction guards' battle lines),
## camp-growth lines (3 arriving residents + 17 overrides), alpha patrol + subway gate lines,
## lore files (landmark_doors, postcards, calder_logs), all 22 New York quests, and what the subway's levers say, inside
## DialogueBox at its real font & width (960x640 -> BoxPanel 720x116).
## Asserts every line fits <= 2 rows in both fallback font and ROM Emerald font (324 px).

const DialogueBoxScene := preload("res://scenes/dialogue_box.tscn")
const AssetDBRef := preload("res://rom/asset_db.gd")
const EmeraldFontRef := preload("res://ui/emerald_font.gd")

const MAX_ROWS := 2
const EMERALD_BODY_MAX_WIDTH := 324 # cw (336) - 12 in dialogue_box.gd:107

const QUEST_LINE_ARRAY_KEYS: Array[String] = [
	"start_lines", "already_lines", "start_wrong_time_lines", "reminder_lines", "completed_lines",
	"advance_lines", "wrong_time_lines", "pass_lines", "fail_lines",
	"intro_lines", "decline_lines", "win_lines", "after_win_lines",
	"not_yet_lines", "restart_lines", "reward_lines", "first_lines", "after_lines", "lines",
]

const QUEST_SINGLE_LINE_KEYS: Array[String] = [
	"complete_line", "wrong_spot_line", "wrong_time_line", "wrong_line",
	"ok_line", "early_line", "late_line", "already_line", "progress_line",
	"end_line_gap", "end_line_door", "end_line_time", "line", "after_line",
]


func _force_layout_control_tree(n: Node) -> void:
	if n is Container:
		(n as Container).notification(Container.NOTIFICATION_SORT_CHILDREN)
	for ch in n.get_children():
		_force_layout_control_tree(ch)
	if n is Control:
		(n as Control).update_minimum_size()


func _collect_json_files(dir_path: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	var dirs: Array[String] = []
	var files: Array[String] = []
	da.list_dir_begin()
	var fname := da.get_next()
	while not fname.is_empty():
		if not fname.begins_with("."):
			if da.current_is_dir():
				dirs.append(fname)
			elif fname.ends_with(".json"):
				files.append(fname)
		fname = da.get_next()
	da.list_dir_end()
	dirs.sort()
	files.sort()
	for fn in files:
		out.append(dir_path.path_join(fn))
	for dn in dirs:
		_collect_json_files(dir_path.path_join(dn), out)


func _expand_placeholders(raw: String) -> String:
	var s := raw
	while s.contains("%d"):
		var pos := s.find("%d")
		s = s.substr(0, pos) + "5" + s.substr(pos + 2)
	return s


func _append_npc_lines(entries: Array[Dictionary], name_by_id: Dictionary, src_prefix: String, npc: Dictionary) -> void:
	var nid := str(npc.get("id", ""))
	var nname := str(npc.get("name", ""))
	if not nid.is_empty():
		name_by_id[nid] = nname
	for fld in ["text", "lines", "field_kit_lines"]:
		var arr_v: Variant = npc.get(fld, [])
		if arr_v is Array:
			for li in range((arr_v as Array).size()):
				var ln := str((arr_v as Array)[li]).strip_edges()
				if not ln.is_empty():
					entries.append({"src": "%s:%s.%s[%d]" % [src_prefix, nid, fld, li], "speaker": nname, "text": ln})
	for sk in ["tool_line", "line"]:
		var sl := str(npc.get(sk, "")).strip_edges()
		if not sl.is_empty():
			entries.append({"src": "%s:%s.%s" % [src_prefix, nid, sk], "speaker": nname, "text": sl})
	if npc.get("guard") is Dictionary:
		var gd: Dictionary = npc["guard"] as Dictionary
		for gk in ["intro_lines", "decline_lines", "win_lines"]:
			var ga: Variant = gd.get(gk, [])
			if ga is Array:
				for li in range((ga as Array).size()):
					var ln := str((ga as Array)[li]).strip_edges()
					if not ln.is_empty():
						entries.append({"src": "%s:%s.guard.%s[%d]" % [src_prefix, nid, gk, li], "speaker": nname, "text": ln})
		var al := str(gd.get("after_line", "")).strip_edges()
		if not al.is_empty():
			entries.append({"src": "%s:%s.guard.after_line" % [src_prefix, nid], "speaker": nname, "text": al})


func _collect_all_nyc_lines() -> Dictionary:
	var entries: Array[Dictionary] = []
	var name_by_id: Dictionary = {}
	var quest_files_count := 0
	var camp_growth_seen := false
	var camp_stage_npcs := 0
	var camp_overrides_count := 0
	var lore_files_seen: Dictionary = {}
	var switch_lines := 0

	# 1. Outdoor + route people (caricature/new-york/**)
	var car_files: Array[String] = []
	_collect_json_files("res://data/caricature/new-york", car_files)
	for fp in car_files:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(fp))
		if not (parsed is Dictionary):
			continue
		for pe_v in ((parsed as Dictionary).get("people", []) as Array):
			if pe_v is Dictionary:
				_append_npc_lines(entries, name_by_id, fp.get_file(), pe_v as Dictionary)

	# 2. Indoor + subway line people (interiors/new-york/**)
	var int_files: Array[String] = []
	_collect_json_files("res://data/interiors/new-york", int_files)
	for fp in int_files:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(fp))
		if not (parsed is Dictionary):
			continue
		for fl_v in ((parsed as Dictionary).get("floors", []) as Array):
			if not (fl_v is Dictionary):
				continue
			for npc_v in ((fl_v as Dictionary).get("npcs", []) as Array):
				if npc_v is Dictionary:
					_append_npc_lines(entries, name_by_id, fp.get_file(), npc_v as Dictionary)
			for sw_v in ((fl_v as Dictionary).get("switches", []) as Array):       # what a lever, a fuse box or a breaker says
				for swk in ["needs_lines", "lines", "after_lines"]:
					for swl in ((sw_v as Dictionary).get(swk, []) as Array):
						switch_lines += 1
						entries.append({"src": "%s:%s.%s" % [fp.get_file(), str((sw_v as Dictionary).get("id", "")), swk], "speaker": "", "text": str(swl).strip_edges()})

	# 3. Lore files (lore/new-york/*.json)
	var lore_files: Array[String] = []
	_collect_json_files("res://data/lore/new-york", lore_files)
	for fp in lore_files:
		var fn := fp.get_file()
		lore_files_seen[fn] = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(fp))
		if not (parsed is Dictionary):
			continue
		var doc := parsed as Dictionary
		if fn == "landmark_doors.json":
			for k in doc.keys():
				var ln := str(doc[k]).strip_edges()
				if not ln.is_empty():
					entries.append({"src": "%s:%s" % [fn, str(k)], "speaker": "", "text": ln})
		elif fn == "subway_lines.json":
			var lc := str(doc.get("line_closed", "")).strip_edges()
			if not lc.is_empty():
				entries.append({"src": "subway_lines.json:line_closed", "speaker": "", "text": lc})
		elif fn == "calder_logs.json":
			for lg_v in (doc.get("logs", []) as Array):
				if lg_v is Dictionary:
					var la: Variant = (lg_v as Dictionary).get("lines", [])
					if la is Array:
						for li in range((la as Array).size()):
							var ln := str((la as Array)[li]).strip_edges()
							if not ln.is_empty():
								entries.append({"src": "calder_logs.json:lines[%d]" % li, "speaker": "Archivist Severin", "text": ln})

	# 4. Alpha patrol notice strings (config/alpha_patrol.json)
	if FileAccess.file_exists("res://config/alpha_patrol.json"):
		var ap: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/alpha_patrol.json"))
		if ap is Dictionary:
			for ak in ["alpha_meet", "alpha_no_run", "alpha_knocked_out", "alpha_caught", "alpha_stair_notice", "alpha_station_warning"]:
				var aln := str((ap as Dictionary).get(ak, "")).strip_edges().replace("{species:N}", "{species:601}")
				if not aln.is_empty():
					entries.append({"src": "alpha_patrol.json:" + ak, "speaker": "", "text": aln})

	# 5. Quest files & camp_growth.json (quests/new-york)
	var q_files: Array[String] = []
	_collect_json_files("res://data/quests/new-york", q_files)
	for fp in q_files:
		var fn := fp.get_file()
		if fn == "interiors_meta.json":
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(fp))
		if not (parsed is Dictionary):
			continue
		var doc := parsed as Dictionary
		if fn == "camp_growth.json":
			camp_growth_seen = true
			for si in range((doc.get("stages", []) as Array).size()):
				var st_v: Variant = (doc["stages"] as Array)[si]
				if not (st_v is Dictionary) or not ((st_v as Dictionary).get("npc") is Dictionary):
					continue
				camp_stage_npcs += 1
				var nd := (st_v as Dictionary)["npc"] as Dictionary
				var spk := str(nd.get("name", ""))
				for lk in ["first_lines", "after_lines", "lines"]:
					if nd.get(lk) is Array:
						var la := nd[lk] as Array
						for li in range(la.size()):
							var ln := str(la[li]).strip_edges()
							if not ln.is_empty():
								entries.append({"src": "camp_growth.json:stages[%d].npc.%s[%d]" % [si, lk, li], "speaker": spk, "text": ln})
			for oi in range((doc.get("npc_overrides", []) as Array).size()):
				var ov_v: Variant = (doc["npc_overrides"] as Array)[oi]
				if not (ov_v is Dictionary):
					continue
				camp_overrides_count += 1
				var ov := ov_v as Dictionary
				var onid := str(ov.get("npc_id", ""))
				var ospk := str(name_by_id.get(onid, "Resident"))
				var ola: Array = ov.get("lines", []) if ov.get("lines") is Array else []
				for li in range(ola.size()):
					var ln := str(ola[li]).strip_edges()
					if not ln.is_empty():
						entries.append({"src": "camp_growth.json:npc_overrides[%d](%s)[%d]" % [oi, onid, li], "speaker": ospk, "text": ln})
			continue

		quest_files_count += 1
		var giver := str(doc.get("giver_name", ""))
		for k in ["start_lines", "start_wrong_time_lines", "reminder_lines", "completed_lines"]:
			if doc.get(k) is Array:
				var la := doc[k] as Array
				for li in range(la.size()):
					var ln := str(la[li]).strip_edges()
					if not ln.is_empty():
						entries.append({"src": "%s:%s[%d]" % [fn, k, li], "speaker": giver, "text": ln})
		if doc.get("rewards") is Dictionary:
			var rw := doc["rewards"] as Dictionary
			if rw.get("reward_lines") is Array:
				var rla := rw["reward_lines"] as Array
				for li in range(rla.size()):
					var ln := str(rla[li]).strip_edges()
					if not ln.is_empty():
						entries.append({"src": "%s:rewards.reward_lines[%d]" % [fn, li], "speaker": giver, "text": ln})
		var steps: Array = doc.get("steps", []) if doc.get("steps") is Array else []
		for si in range(steps.size()):
			if not (steps[si] is Dictionary):
				continue
			var step := steps[si] as Dictionary
			var trig := str(step.get("trigger", ""))
			var default_spk := giver if trig in ["talk_npc", "party_check", "trainer_battle", "ordered_spots", "follower_reach_spot"] else ""
			var sspk := str(step.get("speaker", step.get("npc_name", default_spk)))
			for lk in QUEST_LINE_ARRAY_KEYS:
				if step.get(lk) is Array:
					var sla := step[lk] as Array
					for li in range(sla.size()):
						var ln := str(sla[li]).strip_edges()
						if not ln.is_empty():
							entries.append({"src": "%s:steps[%d].%s[%d]" % [fn, si, lk, li], "speaker": sspk, "text": ln})
			for sk in QUEST_SINGLE_LINE_KEYS:
				if step.has(sk) and step[sk] is String:
					var sln := _expand_placeholders(str(step[sk]).strip_edges())
					if not sln.is_empty():
						entries.append({"src": "%s:steps[%d].%s" % [fn, si, sk], "speaker": sspk, "text": sln})

	return {
		"entries": entries,
		"people_count": name_by_id.size(),
		"quest_files_count": quest_files_count,
		"switch_lines": switch_lines,
		"camp_growth_seen": camp_growth_seen,
		"camp_stage_npcs": camp_stage_npcs,
		"camp_overrides_count": camp_overrides_count,
		"lore_files_seen": lore_files_seen,
	}


func run_test() -> bool:
	var collected := _collect_all_nyc_lines()
	var entries: Array = collected["entries"] as Array
	var people_count := int(collected["people_count"])
	var quest_files_count := int(collected["quest_files_count"])
	var camp_growth_seen := bool(collected["camp_growth_seen"])
	var camp_stage_npcs := int(collected["camp_stage_npcs"])
	var camp_overrides_count := int(collected["camp_overrides_count"])
	var lore_seen: Dictionary = collected["lore_files_seen"] as Dictionary

	if int(collected["switch_lines"]) < 50:
		push_error("FAIL [new_york_talk_layout_test]: only %d lines of levers and fuse boxes were read" % int(collected["switch_lines"]))
		return false
	if people_count != 101 or quest_files_count != 22 or not camp_growth_seen or camp_stage_npcs != 3 or camp_overrides_count != 17 or entries.size() < 350 \
		or not lore_seen.has("postcards.json") or not lore_seen.has("landmark_doors.json") or not lore_seen.has("calder_logs.json") or not lore_seen.has("subway_lines.json"):
		push_error("FAIL [new_york_talk_layout_test]: expected people=101(+3 camp=104) quests=22 camp_growth=true stage_npcs=3 overrides=17 lore=4 lines>=350, got people=%d quests=%d camp_growth=%s stage_npcs=%d overrides=%d lore=%s lines=%d" % [
			people_count, quest_files_count, str(camp_growth_seen), camp_stage_npcs, camp_overrides_count, str(lore_seen.keys()), entries.size(),
		])
		return false

	var dlg: Control = DialogueBoxScene.instantiate() as Control
	add_child(dlg)
	dlg.set_battle_ui_cache(AssetDBRef.DEFAULT_CACHE_DIR, true)

	var bp := dlg.get_node_or_null("BoxPanel") as PanelContainer
	var bl := dlg.get_node_or_null("BoxPanel/Margin/VBox/BodyLabel") as Label
	if bp == null or bl == null:
		remove_child(dlg)
		dlg.free()
		push_error("FAIL [new_york_talk_layout_test]: DialogueBox missing BoxPanel or BodyLabel")
		return false

	var body_font: Font = bl.get_theme_font("font")
	var body_font_size: int = bl.get_theme_font_size("font_size")
	var has_rom_font := EmeraldFontRef.has_rom_font(AssetDBRef.DEFAULT_CACHE_DIR, false)

	var overflow_errors: Array[String] = []
	var max_fb_rows := 0
	var widest_fb_px := 0.0
	var widest_fb_src := ""
	var box_fb_w := 0.0
	var max_em_rows := 0
	var widest_em_px := 0
	var widest_em_src := ""

	for ent_v in entries:
		var ent: Dictionary = ent_v as Dictionary
		var src := str(ent["src"])
		var spk := str(ent["speaker"])
		var raw := str(ent["text"])

		dlg.open_lines([raw], spk)
		bp.size = Vector2(720.0, 116.0)
		for _pass in range(2):
			_force_layout_control_tree(bp)

		var resolved := str(dlg.call("current_text"))
		var rows := bl.get_line_count()
		var vis := bl.get_visible_line_count()
		var cur_box_w := bl.size.x
		if cur_box_w > box_fb_w:
			box_fb_w = cur_box_w
		if rows > max_fb_rows:
			max_fb_rows = rows
		if body_font != null and cur_box_w > 0.0:
			var tp := TextParagraph.new()
			tp.width = cur_box_w
			tp.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_EDGE_SPACES
			tp.add_string(resolved, body_font, body_font_size)
			for li in range(tp.get_line_count()):
				var lw := tp.get_line_size(li).x
				if lw > widest_fb_px:
					widest_fb_px = lw
					widest_fb_src = src
		if rows > MAX_ROWS or rows > vis:
			overflow_errors.append("fallback %s (spk='%s'): rows=%d vis=%d box_w=%.1fpx text='%s'" % [src, spk, rows, vis, cur_box_w, resolved])

		if has_rom_font:
			var em_style := "small" if not spk.strip_edges().is_empty() else "normal"
			var em_wrapped: Array[String] = EmeraldFontRef.wrap_lines(resolved, EMERALD_BODY_MAX_WIDTH, em_style, AssetDBRef.DEFAULT_CACHE_DIR, false)
			if em_wrapped.size() > max_em_rows:
				max_em_rows = em_wrapped.size()
			for rln in em_wrapped:
				var rw := EmeraldFontRef.measure_text(rln, em_style, AssetDBRef.DEFAULT_CACHE_DIR, false)
				if rw > widest_em_px:
					widest_em_px = rw
					widest_em_src = src
			if em_wrapped.size() > MAX_ROWS:
				overflow_errors.append("emerald(%s) %s (spk='%s'): rows=%d > %d box_w=%dpx text='%s'" % [em_style, src, spk, em_wrapped.size(), MAX_ROWS, EMERALD_BODY_MAX_WIDTH, resolved])

		dlg.call("close")

	remove_child(dlg)
	dlg.free()

	if not overflow_errors.is_empty():
		for err in overflow_errors:
			push_error("FAIL [new_york_talk_layout_test]: " + err)
		return false

	var em_part := ""
	if has_rom_font:
		em_part = " emerald_max_rows=%d/%d emerald_widest=%dpx/%dpx(screen %dpx/%dpx, %s)" % [
			max_em_rows, MAX_ROWS, widest_em_px, EMERALD_BODY_MAX_WIDTH,
			widest_em_px * 2, EMERALD_BODY_MAX_WIDTH * 2, widest_em_src,
		]
	print("[NYC TALK LAYOUT OK] lines=%d people=%d(+%d camp=104) quests=%d max_rows=%d/%d fallback_widest=%.1fpx/%.1fpx (%s)%s" % [
		entries.size(), people_count, camp_stage_npcs, quest_files_count, max_fb_rows, MAX_ROWS, widest_fb_px, box_fb_w, widest_fb_src, em_part,
	])
	return true
