class_name PostBattleFlow
extends Control

## Post-Battle Queue Controller (Item 143, M204, Phase 6 Slice P6-7, Plan §4.9).
## Drains pending_move_learns FIFO first, then pending_evolutions FIFO.
## Evolution-unlocked overflow moves prepend ahead of remaining evolutions.
## Delegates all DB mutations to MovesService, Evolution, and DB (zero duplicated logic).

const AssetDBRef := preload("res://rom/asset_db.gd")
const MovesServiceRef := preload("res://creatures/moves_service.gd")
const EvolutionRef := preload("res://creatures/evolution.gd")
const WorldClockRef := preload("res://world/world_clock.gd")
const MOVE_LEARN_SCENE_PATH := "res://scenes/move_learn_prompt.tscn"
const EVOLUTION_SCENE_PATH := "res://scenes/evolution_scene.tscn"

signal flow_finished(summary: Dictionary)
signal step_started(kind: String, payload: Dictionary)
signal step_completed(kind: String, result: Dictionary)

var _db: Object = null; var _opts: Dictionary = {}
var _move_queue: Array[Dictionary] = []; var _evo_queue: Array[Dictionary] = []
var _active: bool = false; var _active_kind: String = ""
var _active_node: Control = null; var _backdrop: ColorRect = null; var _summary: Dictionary = {}
static func has_pending(outcome: Dictionary) -> bool:
	if outcome.is_empty(): return false
	var pm: Variant = outcome.get("pending_move_learns", [])
	if pm is Array and not (pm as Array).is_empty(): return true
	var pe: Variant = outcome.get("pending_evolutions", [])
	return pe is Array and not (pe as Array).is_empty()
static func resolve_game_day(db: Object, opts: Dictionary = {}) -> int:
	var explicit: int = int(opts.get("game_day", 0))
	if explicit > 0: return explicit
	if db != null and db.has_method("get_world_clock"):
		var wc_v: Variant = db.call("get_world_clock")
		if wc_v is Dictionary and not (wc_v as Dictionary).is_empty():
			return int(maxi(0, int((wc_v as Dictionary).get("game_epoch_minutes", WorldClockRef.DEFAULT_START_MINUTES))) / WorldClockRef.MINUTES_PER_DAY) + 1
	return 1
static func _empty_summary() -> Dictionary:
	return {
		"moves_learned": [], "moves_skipped": [], "moves_auto_learned": [],
		"evolutions_completed": [], "evolutions_cancelled": [], "shed_created": [], "step_order": [],
	}
static func commit_move_learn(db: Object, uid: String, move_id: int, replace_slot: int, opts: Dictionary = {}) -> Dictionary:
	if db == null or uid.strip_edges().is_empty() or move_id <= 0: return {"ok": false, "reason": "invalid_args"}
	var inst: RefCounted = db.call("load_pokemon_instance", uid) as RefCounted
	if inst == null: return {"ok": false, "reason": "missing_pokemon"}
	if MovesServiceRef.knows_move(inst, move_id): return {"ok": false, "reason": "already_known", "move_id": move_id}
	var m_opts: Dictionary = {"cache_dir": str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))}
	if opts.get("move_lookup") is Callable and (opts["move_lookup"] as Callable).is_valid():
		m_opts["move_lookup"] = opts["move_lookup"]
	var res: Dictionary = MovesServiceRef._put_move(inst, move_id, replace_slot, m_opts)
	if not bool(res.get("ok", false)): return res
	if not bool(db.call("save_pokemon_instance", inst)): return {"ok": false, "reason": "db_save_failed"}
	return {
		"ok": true, "uid": uid, "dex": int(inst.get("dex")), "move_id": move_id,
		"replaced_move_id": int(res.get("replaced_move_id", 0)), "slot": int(res.get("slot", replace_slot)),
	}
static func _unique_uid(db: Object, base_uid: String) -> String:
	if (db.call("get_pokemon_row", base_uid) as Dictionary).is_empty(): return base_uid
	for suffix in range(1, 1000):
		var cand: String = "%s_%d" % [base_uid, suffix]
		if (db.call("get_pokemon_row", cand) as Dictionary).is_empty(): return cand
	return "%s_%d" % [base_uid, Time.get_ticks_usec()]
static func commit_evolution(db: Object, entry: Dictionary, opts: Dictionary = {}) -> Dictionary:
	if db == null or entry.is_empty(): return {"ok": false, "evolved": false, "reason": "invalid_args"}
	var uid: String = str(entry.get("uid", "")).strip_edges()
	if uid.is_empty(): return {"ok": false, "evolved": false, "reason": "empty_uid"}
	var inst: RefCounted = db.call("load_pokemon_instance", uid) as RefCounted
	if inst == null: return {"ok": false, "evolved": false, "reason": "missing_pokemon"}
	var from_dex: int = int(entry.get("from_dex", int(inst.get("dex"))))
	var to_dex: int = int(entry.get("to_dex", 0))
	if int(inst.get("dex")) != from_dex: return {"ok": false, "evolved": false, "reason": "dex_mismatch"}
	if to_dex <= 0 or to_dex == from_dex: return {"ok": false, "evolved": false, "reason": "invalid_target_dex"}

	var cdir: String = str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR))
	var eff_evo: Dictionary = (entry["evo_result"] as Dictionary).duplicate(true) if entry.get("evo_result") is Dictionary else {}
	eff_evo["can_evolve"] = true; eff_evo["to_dex"] = to_dex
	var bag: Dictionary = {}
	var trig_item: int = int(eff_evo.get("consume_trigger_item", 0))
	if trig_item > 0: bag[trig_item] = int(db.call("get_inventory_qty", trig_item))
	# Re-verify live DB state for #290 -> #291 + #292 (party size & standard ball #4 can change in battle).
	if from_dex == 290 and to_dex == 291:
		var party_cnt: int = (db.call("get_party_uids") as Array).size()
		var ball_qty: int = int(db.call("get_inventory_qty", EvolutionRef.ITEM_STANDARD_BALL))
		if party_cnt < 6 and ball_qty > 0:
			eff_evo["shed_dex"] = 292; eff_evo["consume_bag_item"] = EvolutionRef.ITEM_STANDARD_BALL
			bag[EvolutionRef.ITEM_STANDARD_BALL] = ball_qty
		else:
			eff_evo["shed_dex"] = 0; eff_evo["consume_bag_item"] = 0
	elif int(eff_evo.get("consume_bag_item", 0)) > 0:
		var bi: int = int(eff_evo["consume_bag_item"]); bag[bi] = int(db.call("get_inventory_qty", bi))

	var evo_ctx: Dictionary = {"cache_dir": cdir, "bag": bag}
	if opts.get("species_lookup") is Callable and (opts["species_lookup"] as Callable).is_valid():
		var spl := opts["species_lookup"] as Callable; evo_ctx["species_lookup"] = spl
		var sp_v: Variant = spl.call(to_dex)
		if sp_v is Dictionary and not (sp_v as Dictionary).is_empty(): evo_ctx["to_species_data"] = sp_v
	if opts.get("to_species_data") is Dictionary and not (opts["to_species_data"] as Dictionary).is_empty():
		evo_ctx["to_species_data"] = opts["to_species_data"]
	if opts.get("move_lookup") is Callable and (opts["move_lookup"] as Callable).is_valid():
		evo_ctx["move_lookup"] = opts["move_lookup"]
	if opts.get("learnset_lookup") is Callable and (opts["learnset_lookup"] as Callable).is_valid():
		var ls_v: Variant = (opts["learnset_lookup"] as Callable).call(to_dex)
		if ls_v is Array: evo_ctx["to_learnset"] = ls_v
	elif opts.get("to_learnset") is Array and not (opts["to_learnset"] as Array).is_empty():
		evo_ctx["to_learnset"] = opts["to_learnset"]

	var evo_out: Dictionary = EvolutionRef.apply_evolution(inst, eff_evo, evo_ctx)
	if not bool(evo_out.get("evolved", false)): return {"ok": false, "evolved": false, "reason": "apply_failed"}

	var game_day: int = resolve_game_day(db, opts)
	var cx: int = int(inst.get("caught_cell_x")); var cy: int = int(inst.get("caught_cell_y"))
	var own_tx: bool = not bool(db.get("_in_transaction"))
	if own_tx and not bool(db.call("begin_transaction")): return {"ok": false, "evolved": false, "reason": "tx_begin_failed"}
	var ok: bool = bool(db.call("save_pokemon_instance", inst))
	var c_trig: int = int(evo_out.get("consumed_trigger_item", 0))
	if ok and c_trig > 0: ok = bool(db.call("consume_inventory_item", c_trig, 1))
	var c_bag: int = int(evo_out.get("consumed_bag_item", 0))
	if ok and c_bag > 0: ok = bool(db.call("consume_inventory_item", c_bag, 1))
	var shed_v: Variant = evo_out.get("shed_pokemon", null); var shed_uid: String = ""
	if ok and shed_v is Object:
		var shed_obj := shed_v as Object
		shed_obj.set("uid", _unique_uid(db, str(shed_obj.get("uid"))))
		var add_r: Dictionary = db.call("add_to_party_or_box", shed_obj) as Dictionary
		ok = bool(add_r.get("ok", false))
		if ok:
			shed_uid = str(add_r.get("uid", shed_obj.get("uid")))
			ok = bool(db.call("mark_pokedex_caught", 292, cx, cy, "evolution", game_day))
	if ok: ok = bool(db.call("mark_pokedex_caught", to_dex, cx, cy, "evolution", game_day))
	if own_tx:
		if ok: db.call("commit_transaction")
		else: db.call("rollback_transaction")
	if not ok: return {"ok": false, "evolved": false, "reason": "tx_failed"}
	return {
		"ok": true, "evolved": true, "uid": uid, "from_dex": from_dex, "to_dex": to_dex,
		"consumed_held_item": int(evo_out.get("consumed_held_item", 0)),
		"consumed_trigger_item": c_trig, "consumed_bag_item": c_bag,
		"shed_created": not shed_uid.is_empty(), "shed_uid": shed_uid,
		"learned_moves": (evo_out.get("learned_moves", []) as Array).duplicate(),
		"pending_moves": (evo_out.get("pending_moves", []) as Array).duplicate(),
		"game_day": game_day,
	}
static func open_overlay(host: Node, db: Object, outcome: Dictionary, on_done: Callable = Callable(), underlying_view: Node = null, opts: Dictionary = {}) -> PostBattleFlow:
	if host == null or not has_pending(outcome):
		if on_done.is_valid(): on_done.call(_empty_summary())
		return null
	var layer := CanvasLayer.new(); layer.name = "PostBattleFlowLayer"; layer.layer = 55; host.add_child(layer)
	var flow := PostBattleFlow.new(); flow.name = "PostBattleFlow"; layer.add_child(flow)
	var prev_mode := Node.PROCESS_MODE_INHERIT; var clk: Variant = null; var clk_was_running: bool = false
	if underlying_view != null and is_instance_valid(underlying_view):
		prev_mode = underlying_view.process_mode; underlying_view.process_mode = Node.PROCESS_MODE_DISABLED
		if underlying_view.has_method("get_world_clock"):
			clk = underlying_view.call("get_world_clock")
			if clk is Object and (clk as Object).has_method("is_running") and bool((clk as Object).call("is_running")):
				clk_was_running = true; (clk as Object).call("set_running", false)
	flow.flow_finished.connect(func(summary: Dictionary):
		if is_instance_valid(layer):
			if layer.get_parent() != null: layer.get_parent().remove_child(layer)
			layer.queue_free()
		if underlying_view != null and is_instance_valid(underlying_view): underlying_view.process_mode = prev_mode
		if clk_was_running and clk is Object: (clk as Object).call("set_running", true)
		if on_done.is_valid(): on_done.call(summary)
	, CONNECT_ONE_SHOT)
	flow.start_flow(db, outcome, opts)
	return flow if flow.is_active() else null
func _ready() -> void:
	position = Vector2.ZERO; size = Vector2(960.0, 640.0)
	focus_mode = Control.FOCUS_NONE; mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_backdrop()
func _ensure_backdrop() -> void:
	if _backdrop != null and is_instance_valid(_backdrop): return
	_backdrop = ColorRect.new(); _backdrop.name = "TransitionBackdrop"
	_backdrop.size = Vector2(960.0, 640.0); _backdrop.color = Color.BLACK
	_backdrop.focus_mode = Control.FOCUS_NONE; _backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)
func start_flow(db: Object, outcome: Dictionary, opts: Dictionary = {}) -> bool:
	_clear_active_child(); _ensure_backdrop(); _db = db; _opts = opts.duplicate()
	for k in ["zone", "is_haunted_interior", "in_distortion_field"]:
		if not _opts.has(k) and outcome.has(k): _opts[k] = outcome[k]
	_move_queue.clear(); _evo_queue.clear()
	for mv_v in (outcome.get("pending_move_learns", []) as Array):
		if mv_v is Dictionary: _move_queue.append((mv_v as Dictionary).duplicate(true))
	for ev_v in (outcome.get("pending_evolutions", []) as Array):
		if ev_v is Dictionary: _evo_queue.append((ev_v as Dictionary).duplicate(true))
	_summary = _empty_summary(); _active = true; _advance_queue()
	return _active
func _clear_active_child() -> void:
	if _active_node != null and is_instance_valid(_active_node):
		if _active_node.get_parent() == self: remove_child(_active_node)
		_active_node.queue_free()
	_active_node = null; _active_kind = ""
func _advance_queue() -> void:
	_clear_active_child()
	while not _move_queue.is_empty():
		var m_entry: Dictionary = _move_queue.pop_front()
		var uid: String = str(m_entry.get("uid", "")).strip_edges(); var mid: int = int(m_entry.get("move_id", 0))
		if _db == null or uid.is_empty() or mid <= 0: continue
		var inst: RefCounted = _db.call("load_pokemon_instance", uid) as RefCounted
		if inst == null or MovesServiceRef.knows_move(inst, mid): continue
		if (inst.get("moves") as Array).size() < 4:
			var a_res: Dictionary = commit_move_learn(_db, uid, mid, -1, _opts)
			if bool(a_res.get("ok", false)): (_summary["moves_auto_learned"] as Array).append(a_res)
			continue
		_open_move_learn_step(inst, m_entry); return
	while not _evo_queue.is_empty():
		var e_entry: Dictionary = _evo_queue.pop_front()
		var uid: String = str(e_entry.get("uid", "")).strip_edges()
		var from_dex: int = int(e_entry.get("from_dex", 0)); var to_dex: int = int(e_entry.get("to_dex", 0))
		if _db == null or uid.is_empty() or to_dex <= 0: continue
		var inst: RefCounted = _db.call("load_pokemon_instance", uid) as RefCounted
		if inst == null or (from_dex > 0 and int(inst.get("dex")) != from_dex) or int(inst.get("dex")) == to_dex: continue
		if from_dex <= 0: e_entry["from_dex"] = int(inst.get("dex"))
		_open_evolution_step(inst, e_entry); return
	_active = false; flow_finished.emit(_summary.duplicate(true))
func _open_move_learn_step(inst: RefCounted, m_entry: Dictionary) -> void:
	var prompt := (load(MOVE_LEARN_SCENE_PATH) as PackedScene).instantiate() as Control
	var uid: String = str(m_entry.get("uid", "")); var mid: int = int(m_entry.get("move_id", 0))
	var popts: Dictionary = {
		"cache_dir": str(_opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)),
		"no_rom": bool(_opts.get("no_rom", false)), "read_only_preview": bool(_opts.get("read_only_preview", false)),
		"battle_audio": _opts.get("battle_audio", null), "move_lookup": _opts.get("move_lookup", Callable()),
		"commit_cb": func(slot: int) -> Dictionary:
			if bool(_opts.get("read_only_preview", false)): return {"ok": true, "uid": uid, "move_id": mid, "slot": slot}
			return commit_move_learn(_db, uid, mid, slot, _opts),
	}
	_active_node = prompt; _active_kind = "move_learn"; add_child(prompt)
	prompt.call("open_prompt", inst, mid, popts)
	prompt.connect("prompt_finished", _on_move_learn_finished.bind(m_entry), CONNECT_ONE_SHOT)
	(_summary["step_order"] as Array).append("move:%s:%d" % [uid, mid])
	step_started.emit("move_learn", m_entry.duplicate(true))
func _on_move_learn_finished(res: Dictionary, _entry: Dictionary) -> void:
	(_summary["moves_learned" if bool(res.get("learned", false)) else "moves_skipped"] as Array).append(res.duplicate(true))
	step_completed.emit("move_learn", res.duplicate(true)); _advance_queue()
func _open_evolution_step(inst: RefCounted, e_entry: Dictionary) -> void:
	var evo_scene := (load(EVOLUTION_SCENE_PATH) as PackedScene).instantiate() as Control
	var uid: String = str(e_entry.get("uid", "")); var to_dex: int = int(e_entry.get("to_dex", 0))
	var eopts: Dictionary = {
		"cache_dir": str(_opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)),
		"no_rom": bool(_opts.get("no_rom", false)), "read_only_preview": bool(_opts.get("read_only_preview", false)),
		"auto_tick": bool(_opts.get("auto_tick", true)), "battle_audio": _opts.get("battle_audio", null),
		"zone": str(_opts.get("zone", "plain")), "is_haunted_interior": bool(_opts.get("is_haunted_interior", false)),
		"in_distortion_field": bool(_opts.get("in_distortion_field", false)),
		"commit_cb": func() -> Dictionary:
			if bool(_opts.get("read_only_preview", false)):
				return {"ok": true, "evolved": true, "uid": uid, "from_dex": int(e_entry.get("from_dex", 0)), "to_dex": to_dex, "learned_moves": [], "pending_moves": [], "shed_created": false}
			return commit_evolution(_db, e_entry, _opts),
	}
	_active_node = evo_scene; _active_kind = "evolution"; add_child(evo_scene)
	evo_scene.call("open_evolution", inst, e_entry, eopts)
	evo_scene.connect("evolution_finished", _on_evolution_finished.bind(e_entry), CONNECT_ONE_SHOT)
	(_summary["step_order"] as Array).append("evo:%s:%d->%d" % [uid, int(e_entry.get("from_dex", 0)), to_dex])
	step_started.emit("evolution", e_entry.duplicate(true))
func _on_evolution_finished(res: Dictionary, _entry: Dictionary) -> void:
	if bool(res.get("evolved", false)):
		(_summary["evolutions_completed"] as Array).append(res.duplicate(true))
		var cr: Dictionary = res.get("commit_result", {}) if res.get("commit_result") is Dictionary else {}
		if bool(cr.get("shed_created", false)): (_summary["shed_created"] as Array).append(str(cr.get("shed_uid", "")))
		var pms: Array = cr.get("pending_moves", []) as Array
		var uid: String = str(res.get("uid", "")); var td: int = int(res.get("to_dex", 0))
		for i in range(pms.size() - 1, -1, -1):
			if int(pms[i]) > 0: _move_queue.push_front({"uid": uid, "dex": td, "move_id": int(pms[i]), "source": "evolution"})
	elif bool(res.get("cancelled", false)):
		(_summary["evolutions_cancelled"] as Array).append(res.duplicate(true))
	step_completed.emit("evolution", res.duplicate(true)); _advance_queue()
func is_active() -> bool: return _active
func get_active_kind() -> String: return _active_kind
func get_active_scene() -> Control: return _active_node
func get_summary() -> Dictionary: return _summary.duplicate(true)
