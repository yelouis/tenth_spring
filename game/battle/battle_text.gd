class_name BattleText
extends RefCounted

# Single repository of battle message templates (Guide §3.1 Part B, §5a, Item 125b).
# Pure RefCounted; plain Emerald-style one-sentence templates written from scratch.
# All species, move, item, and ability names resolve at runtime via TextTokens.

const KNOWN_EVENT_KINDS: Array[String] = [
	"ability", "activate", "bag", "ball", "boost", "cant", "clearallboost", "clearboost",
	"clearnegativeboost", "clearpositiveboost", "copyboost", "crit", "curestatus", "cureteam",
	"damage", "drag", "end", "endability", "enditem", "fail", "faint", "fieldend", "fieldstart",
	"formechange", "heal", "hitcount", "immune", "invertboost", "item", "mega", "miss", "move",
	"mustrecharge", "ohko", "prepare", "protected", "resisted", "run", "setboost", "sethp",
	"sideend", "sidestart", "slotend", "slotstart", "start", "status", "supereffective",
	"swapboost", "switch", "switch_out", "terrain", "transformed", "typeadd", "typechange",
	"unboost", "weather", "wild_fled",
]

const STAT_NAMES: Dictionary = {
	"atk": "Attack", "def": "Defense", "spa": "Sp. Atk", "spd": "Sp. Def",
	"spe": "Speed", "accuracy": "accuracy", "evasion": "evasiveness",
}

const QUIET_DAMAGE_SOURCES: Array[String] = ["", "confusion", "move:164", "move:187"]
const QUIET_START_CONDS: Array[String] = [
	"flinch", "cond_19", "cond_91", "cond_291", "cond_340", "cond_467", "cond_566", "cond_507",
	"cond_68", "cond_243", "cond_228", "cond_205_storage", "cond_210", "cond_107", "cond_111",
	"cond_355", "cond_270", "cond_382",
]
const QUIET_END_CONDS: Array[String] = [
	"flinch", "cond_19", "cond_91", "cond_291", "cond_340", "cond_467", "cond_566", "cond_507",
	"cond_68", "cond_243", "cond_228", "cond_205_storage", "cond_210", "cond_107", "cond_111",
	"cond_355", "cond_270", "cond_382", "cond_182", "cond_203", "cond_194", "cond_264",
	"cond_277", "cond_289", "cond_469", "cond_501", "cond_561", "cond_578", "cond_588",
	"cond_596", "cond_661", "cond_792", "cond_582", "cond_600", "cond_690", "cond_704", "cond_281",
]


static func intro_wild(wild_dex: int) -> String:
	return "A wild {species:%d} appeared!" % wild_dex if wild_dex > 0 else "A wild Pokémon appeared!"


static func intro_trainer(trainer_name: String) -> String:
	var nm: String = trainer_name.strip_edges()
	return "%s wants to battle!" % (nm if not nm.is_empty() else "A challenger")


static func trainer_send_out(trainer_name: String, foe_dex: int) -> String:
	var nm: String = trainer_name.strip_edges()
	var sp: String = ("{species:%d}" % foe_dex) if foe_dex > 0 else "Pokémon"
	return "%s sent out %s!" % [nm if not nm.is_empty() else "The challenger", sp]


static func intro_send_out(label: String) -> String:
	return "Go! %s!" % label


const ALPHA_PATROL_CONFIG_PATH := "res://config/alpha_patrol.json"
static var _alpha_lines_loaded: bool = false
static var _alpha_lines_cache: Dictionary = {}


static func _get_alpha_lines() -> Dictionary:
	if not _alpha_lines_loaded:
		_alpha_lines_loaded = true
		if FileAccess.file_exists(ALPHA_PATROL_CONFIG_PATH):
			var txt := FileAccess.get_file_as_string(ALPHA_PATROL_CONFIG_PATH)
			var parsed: Variant = JSON.parse_string(txt)
			if parsed is Dictionary and (parsed as Dictionary).get("lines", null) is Dictionary:
				_alpha_lines_cache = ((parsed as Dictionary)["lines"] as Dictionary).duplicate()
	return _alpha_lines_cache


static func alpha_line(key: String, species_dex: int = 0, lines_override: Dictionary = {}) -> String:
	var raw: String = str(lines_override.get(key, "")) if not lines_override.is_empty() else ""
	if raw.is_empty():
		raw = str(_get_alpha_lines().get(key, ""))
	if raw.is_empty():
		return ""
	var rep: String = ("{species:%d}" % species_dex) if species_dex > 0 else "Pokémon"
	return raw.replace("{species:N}", rep)


static func cant_escape() -> String:
	return "Can't escape!"


static func cant_run_trainer() -> String:
	return "No! There's no running from a Trainer battle!"


static func battle_blackout() -> String:
	return "You have no more Pokémon that can fight!"


static func exp_gained(label: String, amount: int) -> String:
	return "%s gained %d EXP!" % [label, amount]


static func level_up(label: String, new_level: int) -> String:
	return "%s grew to Lv. %d!" % [label, new_level]


static func move_learned(label: String, move_id: int) -> String:
	return "%s learned {move:%d}!" % [label, move_id]


static func move_learn_pending(label: String, move_id: int) -> String:
	return "%s wants to learn {move:%d}, but already knows 4 moves." % [label, move_id]
static func evolution_pending(label: String, _to_dex: int = 0) -> String:
	return "What? %s is evolving!" % label
static func move_learn_prompt_ask(label: String, move_id: int) -> String:
	return "%s wants to learn {move:%d}. But it already knows 4 moves. Forget a move?" % [label, move_id]
static func move_learn_replaced(label: String, old_move_id: int, new_move_id: int) -> String:
	return "%s forgot {move:%d} and learned {move:%d}!" % [label, old_move_id, new_move_id]
static func move_learn_skip_ask(move_id: int) -> String:
	return "Stop trying to learn {move:%d}?" % move_id
static func move_learn_skipped(label: String, move_id: int) -> String:
	return "%s did not learn {move:%d}." % [label, move_id]
static func evolution_started(label: String) -> String:
	return "What? %s is evolving!" % label
static func evolution_completed(old_label: String, to_dex: int) -> String:
	return "Congratulations! Your %s evolved into {species:%d}!" % [old_label, to_dex]
static func evolution_cancelled(label: String) -> String:
	return "Huh? %s stopped evolving!" % label
static func evolution_shed_appeared(shed_dex: int = 292) -> String:
	return "{species:%d} appeared in your party!" % shed_dex


static func _parse_prefixed_id(src: String, prefix: String) -> int:
	if src.begins_with(prefix):
		var tail: String = src.substr(prefix.length())
		if tail.is_valid_int():
			return int(tail)
	return 0


static func _cond_move_id(cond: String) -> int:
	return _parse_prefixed_id(cond, "cond_")


static func _stat_label(stat_key: String) -> String:
	return str(STAT_NAMES.get(stat_key, stat_key.capitalize()))


static func _side_team_label(side_idx: int, capitalize_first: bool = false) -> String:
	if side_idx == 0:
		return "Your team" if capitalize_first else "your team"
	return "The opposing team" if capitalize_first else "the opposing team"


static func _actor_label(ev: Dictionary, ctx: Dictionary, side_key: String = "side", fallback_side: int = 0) -> String:
	var s: int = clampi(int(ev.get(side_key, fallback_side)), 0, 1)
	var slot: int = int(ev.get("slot", 0))
	if side_key == "side" and s == 0 and slot > 0:
		var slot_map: Variant = ctx.get("party_slot_labels", null)
		if slot_map is Array and slot < (slot_map as Array).size():
			var sl_lbl: String = str((slot_map as Array)[slot])
			if not sl_lbl.is_empty():
				return sl_lbl
	var labels: Variant = ctx.get("labels", null)
	if labels is Array and s < (labels as Array).size():
		var lbl: String = str((labels as Array)[s])
		if not lbl.is_empty():
			return lbl
	return "Pokémon"


static func _switch_label_for(side_idx: int, dex: int, ctx: Dictionary) -> String:
	if side_idx == 0:
		var by_dex: Variant = ctx.get("party_label_by_dex", null)
		if by_dex is Dictionary and (by_dex as Dictionary).has(dex):
			return str((by_dex as Dictionary)[dex])
		return "{species:%d}" % dex if dex > 0 else "Pokémon"
	var is_wild: bool = bool(ctx.get("is_wild", true))
	if dex > 0:
		return ("Wild {species:%d}" if is_wild else "{species:%d}") % dex
	return "Wild Pokémon" if is_wild else "Foe Pokémon"


static func is_quiet_event(ev: Dictionary) -> bool:
	if bool(ev.get("silent", false)):
		return true
	var k: String = str(ev.get("k", ""))
	if k == "damage":
		return str(ev.get("from", "")) in QUIET_DAMAGE_SOURCES
	if k == "start":
		return str(ev.get("cond", "")) in QUIET_START_CONDS
	if k == "end":
		return str(ev.get("cond", "")) in QUIET_END_CONDS
	return false


static func format_events(events: Array, ctx: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var work_ctx: Dictionary = ctx.duplicate(true)
	if not (work_ctx.get("labels", null) is Array):
		work_ctx["labels"] = ["Pokémon", "Wild Pokémon"]
	var i: int = 0
	while i < events.size():
		var ev_v: Variant = events[i]
		i += 1
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v
		var k: String = str(ev.get("k", ""))
		if k == "switch" or k == "drag":
			var sw_side: int = clampi(int(ev.get("side", 0)), 0, 1)
			var sw_dex: int = int(ev.get("dex", 0))
			var lbl_arr: Array = work_ctx["labels"] as Array
			lbl_arr[sw_side] = _switch_label_for(sw_side, sw_dex, work_ctx)
		if k == "sethp" and str(ev.get("from", "")) == "move:220":
			if i < events.size() and events[i] is Dictionary:
				var nxt: Dictionary = events[i] as Dictionary
				if str(nxt.get("k", "")) == "sethp" and str(nxt.get("from", "")) == "move:220":
					i += 1
			out.append("The battlers shared their pain!")
			continue
		var lines: Array[String] = format_event(ev, work_ctx)
		for line in lines:
			if not line.is_empty():
				out.append(line)
	return out


static func _one(line: String) -> Array[String]:
	if line.is_empty():
		return []
	var out: Array[String] = [line]
	return out


static func format_event(ev: Dictionary, ctx: Dictionary) -> Array[String]:
	if is_quiet_event(ev):
		return []
	var k: String = str(ev.get("k", ""))
	var s: int = clampi(int(ev.get("side", 0)), 0, 1)
	var actor: String = _actor_label(ev, ctx, "side", s)
	var other: String = _actor_label(ev, ctx, "target_side", 1 - s)
	var from_s: String = str(ev.get("from", ""))
	match k:
		"move":
			var mid: int = int(ev.get("move_id", 0))
			if mid == 165:
				return _one("%s has no moves left! %s used {move:165}!" % [actor, actor])
			return _one(("%s used {move:%d}!" % [actor, mid]) if mid > 0 else ("%s used a move!" % actor))
		"prepare":
			return _one(_fmt_prepare(actor, int(ev.get("move_id", 0))))
		"miss":
			return _one("%s's attack missed!" % actor)
		"fail":
			return _one("But it failed!")
		"immune":
			var ab_id: int = _parse_prefixed_id(from_s, "ability:")
			if ab_id > 0:
				return _one("It doesn't affect %s because of {ability:%d}!" % [actor, ab_id])
			return _one("It doesn't affect %s..." % actor)
		"supereffective":
			return _one("It's super effective!")
		"resisted":
			return _one("It's not very effective...")
		"crit":
			return _one("A critical hit!")
		"hitcount":
			var hits: int = maxi(1, int(ev.get("hits", 1)))
			return _one("Hit 1 time!" if hits == 1 else ("Hit %d times!" % hits))
		"ohko":
			return _one("It's a one-hit KO!")
		"mustrecharge":
			return _one("%s must recharge!" % actor)
		"protected":
			return _one("%s protected itself!" % actor)
		"damage":
			return _one(_fmt_damage(actor, from_s))
		"heal":
			return _one(_fmt_heal(actor, from_s))
		"sethp":
			if from_s == "move:220":
				return _one("The battlers shared their pain!")
			return _one("%s's HP was changed!" % actor)
		"boost":
			return _one(_fmt_boost(actor, str(ev.get("stat", "atk")), int(ev.get("amount", 1)), true, from_s))
		"unboost":
			return _one(_fmt_boost(actor, str(ev.get("stat", "atk")), int(ev.get("amount", 1)), false, from_s))
		"swollen_aura":
			return _one("Dense fog swells around %s!" % actor)
		"swollen_veil_block":
			return _one("The fog veil around %s blocked the effect!" % actor)
		"swollen_veil_break":
			return _one("The fog veil around %s shattered!" % actor)
		"swollen_extra_action":
			return _one("The fog surges — %s moves again!" % actor)
		"setboost":
			var sl: String = _stat_label(str(ev.get("stat", "atk")))
			if from_s == "move:187":
				return _one("%s cut its own HP and maximized its %s!" % [actor, sl])
			if from_s == "ability:83":
				return _one("%s's {ability:83} maximized its %s!" % [actor, sl])
			return _one("%s's %s was maximized!" % [actor, sl])
		"swapboost":
			return _one("%s swapped stat changes with %s!" % [actor, other])
		"copyboost":
			return _one("%s copied %s's stat changes!" % [actor, other])
		"clearboost":
			return _one("%s's stat changes were removed!" % actor)
		"clearallboost":
			return _one("All stat changes were cleared!")
		"clearnegativeboost":
			var iid: int = _parse_prefixed_id(from_s, "item:")
			if iid > 0:
				return _one("%s restored its lowered stats using {item:%d}!" % [actor, iid])
			return _one("%s's lowered stats were restored!" % actor)
		"clearpositiveboost":
			return _one("%s's raised stats were cleared!" % actor)
		"invertboost":
			return _one("%s's stat changes were inverted!" % actor)
		"status":
			return _one(_fmt_status(actor, int(ev.get("status", 0))))
		"curestatus":
			return _one(_fmt_curestatus(actor, int(ev.get("status", 0)), from_s))
		"cureteam":
			return _one("%s's status conditions were cured!" % _side_team_label(s, true))
		"start":
			return _one(_fmt_start(actor, str(ev.get("cond", "")), from_s, int(ev.get("layers", 1))))
		"end":
			return _one(_fmt_end(actor, str(ev.get("cond", ""))))
		"activate":
			return _one(_fmt_activate(actor, other, str(ev.get("cond", ""))))
		"sidestart":
			return _one(_fmt_sidestart(s, str(ev.get("cond", ""))))
		"sideend":
			return _one(_fmt_sideend(s, str(ev.get("cond", ""))))
		"slotstart":
			return _one(_fmt_slotstart(actor, str(ev.get("cond", ""))))
		"slotend":
			return _one(_fmt_slotend(actor, str(ev.get("cond", ""))))
		"weather":
			return _one(_fmt_weather(int(ev.get("weather_id", 0)), str(ev.get("phase", "start"))))
		"terrain":
			return _one(_fmt_terrain(int(ev.get("terrain_id", 0)), str(ev.get("phase", "start"))))
		"fieldstart":
			return _one(_fmt_fieldstart(str(ev.get("cond", ""))))
		"fieldend":
			return _one(_fmt_fieldend(str(ev.get("cond", ""))))
		"enditem":
			return _one(_fmt_enditem(actor, int(ev.get("item_id", 0)), str(ev.get("cause", "use"))))
		"item":
			var it_id: int = int(ev.get("item_id", 0))
			if from_s == "ability:119" and it_id > 0:
				return _one("%s's {item:%d} was revealed by {ability:119}!" % [actor, it_id])
			return _one(("%s obtained {item:%d}!" % [actor, it_id]) if it_id > 0 else ("%s obtained an item!" % actor))
		"ability":
			return _one(_fmt_ability(actor, int(ev.get("ability_id", 0)), int(ev.get("old_ability_id", 0)), int(ev.get("move_id", 0))))
		"endability":
			var ea_id: int = int(ev.get("ability_id", 0))
			if ea_id == 256:
				return _one("The effects of {ability:256} wore off!")
			return _one(("%s's {ability:%d} was suppressed!" % [actor, ea_id]) if ea_id > 0 else ("%s's Ability was suppressed!" % actor))
		"mega":
			return _one("%s reacted to the Walker's Keystone and Mega Evolved!" % actor)
		"formechange":
			return _one("%s changed form!" % actor)
		"transformed":
			if ev.has("target_side"):
				return _one("%s transformed into %s!" % [actor, other])
			return _one("%s transformed!" % actor)
		"typechange":
			var t_arr: Array = ev.get("types", []) as Array
			var parts: PackedStringArray = PackedStringArray()
			for tv in t_arr:
				var ts: String = str(tv).strip_edges()
				if not ts.is_empty():
					parts.append(ts.capitalize())
			var t_lbl: String = "/".join(parts) if not parts.is_empty() else "Normal"
			return _one("%s became %s type!" % [actor, t_lbl])
		"typeadd":
			var nt: String = str(ev.get("type", "normal")).strip_edges().capitalize()
			return _one("%s gained the %s type!" % [actor, nt])
		"cant":
			return _one(_fmt_cant(actor, str(ev.get("reason", "")), int(ev.get("move_id", 0))))
		"faint":
			return _one("%s fainted!" % actor)
		"switch_out":
			return _one(("%s, come back!" % actor) if s == 0 else ("%s withdrew!" % actor))
		"switch":
			var sw_lbl: String = _switch_label_for(s, int(ev.get("dex", 0)), ctx) if int(ev.get("dex", 0)) > 0 else actor
			if s == 0:
				return _one("Go! %s!" % sw_lbl)
			var tname: String = str(ctx.get("trainer_name", "")).strip_edges()
			return _one(("%s sent out %s!" % [tname, sw_lbl]) if (not bool(ctx.get("is_wild", true)) and not tname.is_empty()) else ("%s stepped forward!" % sw_lbl))
		"drag":
			var dr_lbl: String = _switch_label_for(s, int(ev.get("dex", 0)), ctx) if int(ev.get("dex", 0)) > 0 else actor
			return _one("%s was dragged out!" % dr_lbl)
		"run":
			return _one("Got away safely!" if bool(ev.get("escaped", false)) else cant_escape())
		"wild_fled":
			return _one("%s fled from battle!" % actor)
		"ball":
			return _fmt_ball(ev, ctx)
		"bag":
			var bag_iid: int = int(ev.get("item_id", 0))
			return _one(("You used {item:%d}!" % bag_iid) if bag_iid > 0 else "You used an item!")
		_:
			return []


static func _fmt_prepare(actor: String, mid: int) -> String:
	match mid:
		19: return "%s flew up high!" % actor
		91: return "%s burrowed underground!" % actor
		291: return "%s hid underwater!" % actor
		340: return "%s sprang up high!" % actor
		467, 566: return "%s vanished from sight!" % actor
		76, 669: return "%s gathered sunlight!" % actor
		130: return "%s lowered its head!" % actor
		143: return "%s became cloaked in bright light!" % actor
		13: return "%s whipped up a whirlwind!" % actor
		553, 554: return "%s became cloaked in intense energy!" % actor
		601: return "%s is absorbing power!" % actor
		800: return "%s is overflowing with cosmic power!" % actor
		_: return ("%s is preparing {move:%d}!" % [actor, mid]) if mid > 0 else ("%s is getting ready!" % actor)


static func _fmt_damage(actor: String, from_s: String) -> String:
	match from_s:
		"status:4": return "%s is hurt by its burn!" % actor
		"status:5", "status:6": return "%s is hurt by poison!" % actor
		"weather:3": return "%s is buffeted by the sandstorm!" % actor
		"weather:4": return "%s is buffeted by the hail!" % actor
		"cond_73": return "%s's health is sapped by {move:73}!" % actor
		"recoil", "recoil_165": return "%s is damaged by recoil!" % actor
		"partially_trapped": return "%s is hurt by the binding move!" % actor
		"cond_191": return "%s is hurt by {move:191}!" % actor
		"cond_446": return "Pointed stones dug into %s!" % actor
		"cond_174": return "%s is afflicted by {move:174}!" % actor
		"cond_171": return "%s is locked in a {move:171}!" % actor
		"cond_26", "cond_136": return "%s kept going and crashed!" % actor
		"move:174", "move:775": return "%s cut its own HP!" % actor
		"item:247": return "%s lost some HP from its {item:247}!" % actor
		"species:10143": return "%s took damage as its disguise broke!" % actor
	var iid: int = _parse_prefixed_id(from_s, "item:")
	if iid > 0: return "%s was hurt by {item:%d}!" % [actor, iid]
	var aid: int = _parse_prefixed_id(from_s, "ability:")
	if aid > 0: return "%s was hurt by {ability:%d}!" % [actor, aid]
	var mid: int = _parse_prefixed_id(from_s, "move:")
	if mid > 0: return "%s was hurt by {move:%d}!" % [actor, mid]
	var cid: int = _cond_move_id(from_s)
	if cid > 0: return "%s was hurt by {move:%d}!" % [actor, cid]
	return "%s took damage!" % actor


static func _fmt_heal(actor: String, from_s: String) -> String:
	match from_s:
		"drain": return "%s drained energy from the foe!" % actor
		"hospital_cure": return "%s regained health from hospital care!" % actor
		"cond_273": return "The {move:273} came true for %s!" % actor
		"cond_392": return "%s restored HP with {move:392}!" % actor
		"cond_275": return "%s absorbed nutrients through its roots!" % actor
		"cond_73": return "%s regained health from {move:73}!" % actor
		"terrain:2": return "%s restored HP from {move:580}!" % actor
	if _parse_prefixed_id(from_s, "bag:") > 0:
		return "%s had its HP restored!" % actor
	var iid: int = _parse_prefixed_id(from_s, "item:")
	if iid > 0: return "%s restored a little HP using {item:%d}!" % [actor, iid]
	var aid: int = _parse_prefixed_id(from_s, "ability:")
	if aid > 0: return "%s restored HP with {ability:%d}!" % [actor, aid]
	var cid: int = _cond_move_id(from_s)
	if cid > 0: return "%s was healed by {move:%d}!" % [actor, cid]
	return "%s regained health!" % actor


static func _fmt_boost(actor: String, stat_key: String, amt: int, is_up: bool, from_s: String) -> String:
	if not is_up and from_s == "weariness":
		return "%s is weary! Its Speed fell!" % actor
	var sl: String = _stat_label(stat_key)
	if is_up:
		if amt <= 0: return "%s's %s won't go any higher!" % [actor, sl]
		if amt == 1: return "%s's %s rose!" % [actor, sl]
		if amt == 2: return "%s's %s rose sharply!" % [actor, sl]
		return "%s's %s rose drastically!" % [actor, sl]
	if amt <= 0: return "%s's %s won't go any lower!" % [actor, sl]
	if amt == 1: return "%s's %s fell!" % [actor, sl]
	if amt == 2: return "%s's %s fell harshly!" % [actor, sl]
	return "%s's %s fell severely!" % [actor, sl]


static func _fmt_status(actor: String, st_code: int) -> String:
	match st_code:
		1: return "%s is paralyzed! It may be unable to move!" % actor
		2: return "%s fell asleep!" % actor
		3: return "%s was frozen solid!" % actor
		4: return "%s was burned!" % actor
		5: return "%s was poisoned!" % actor
		6: return "%s was badly poisoned!" % actor
		_: return "%s was afflicted with a status condition!" % actor


static func _fmt_curestatus(actor: String, st_code: int, from_s: String) -> String:
	if from_s == "wake" or (st_code == 2 and not from_s.begins_with("ability:") and not from_s.begins_with("item:") and not from_s.begins_with("bag:")):
		return "%s woke up!" % actor
	if from_s == "thaw" or (st_code == 3 and not from_s.begins_with("ability:") and not from_s.begins_with("item:") and not from_s.begins_with("bag:")):
		return "%s thawed out!" % actor
	var aid: int = _parse_prefixed_id(from_s, "ability:")
	if aid > 0: return "%s's {ability:%d} cured its status!" % [actor, aid]
	var iid: int = _parse_prefixed_id(from_s, "item:")
	if iid > 0: return "%s's {item:%d} cured its status!" % [actor, iid]
	return "%s was cured of its status!" % actor


static func _fmt_start(actor: String, cond: String, from_s: String, layers: int) -> String:
	match cond:
		"confusion":
			return "%s became confused due to fatigue!" % actor if from_s == "fatigue" else "%s became confused!" % actor
		"cond_73": return "%s was seeded!" % actor
		"cond_164": return "%s put in a substitute!" % actor
		"cond_269": return "%s fell for {move:269}!" % actor
		"cond_227": return "%s must repeat its last move!" % actor
		"cond_50": return "%s's move was disabled!" % actor
		"cond_259": return "%s was subjected to {move:259}!" % actor
		"cond_195": return "%s will faint in 3 turns!" % actor
		"cond_281": return "%s grew drowsy!" % actor
		"cond_116", "cond_913": return "%s is getting pumped!" % actor
		"cond_673": return "%s focused sharply!" % actor
		"cond_268": return "%s began charging power!" % actor
		"cond_393": return "%s levitated with electromagnetism!" % actor
		"cond_275": return "%s planted its roots!" % actor
		"cond_392": return "%s surrounded itself with a veil of water!" % actor
		"cond_174": return "%s was afflicted by a curse!" % actor
		"cond_171": return "%s began having a nightmare!" % actor
		"cond_194": return "%s is trying to take its foe down with it!" % actor
		"cond_213": return "%s fell in love!" % actor
		"cond_286": return "%s sealed any shared moves!" % actor
		"cond_377": return "%s was prevented from healing!" % actor
		"cond_373": return "%s can't use items anymore!" % actor
		"cond_380": return "%s's Ability was suppressed!" % actor
		"cond_254": return "%s stockpiled %d!" % [actor, maxi(1, layers)]
		"cond_477": return "%s was lifted into the air!" % actor
		"cond_479": return "%s fell straight down!" % actor
		"cond_675": return "%s can't use sound moves!" % actor
		"cond_748", "trapped": return "%s can no longer escape!" % actor
		"cond_749": return "%s became weaker to Fire!" % actor
		"cond_753": return "%s became locked in place!" % actor
		"cond_199": return "%s took aim at its target!" % actor
		"cond_193", "cond_357": return "%s was identified!" % actor
		"cond_203": return "%s braced itself!" % actor
		"cond_182", "cond_469", "cond_501", "cond_561", "cond_578", "cond_588", "cond_596", "cond_661", "cond_792":
			return "%s braced to protect itself!" % actor
		"cond_264": return "%s is tightening its focus!" % actor
		"cond_253": return "%s caused an uproar!" % actor
		"cond_117": return "%s is storing energy!" % actor
		"cond_288": return "%s wants its foe to bear a grudge!" % actor
		"cond_289": return "%s waits to steal a move!" % actor
		"cond_277": return "%s shrouded itself with {move:277}!" % actor
		"cond_379": return "%s switched its Attack and Defense!" % actor
		"cond_829": return "%s swapped its offensive and defensive stats!" % actor
		"cond_582": return "%s's move was electrified!" % actor
		"cond_600": return "%s is covered in powder!" % actor
		"cond_690": return "%s started heating up its beak!" % actor
		"cond_704": return "%s set a trap!" % actor
		"partially_trapped": return "%s became trapped in the vortex!" % actor
		"ability_18": return "%s's Fire power rose from {ability:18}!" % actor
	var cid: int = _cond_move_id(cond)
	if cid > 0: return "%s was affected by {move:%d}!" % [actor, cid]
	var aid: int = _parse_prefixed_id(cond, "ability:")
	if aid <= 0: aid = _parse_prefixed_id(cond, "ability_")
	if aid > 0: return "%s's {ability:%d} took effect!" % [actor, aid]
	return "%s was affected by a condition!" % actor


static func _fmt_end(actor: String, cond: String) -> String:
	match cond:
		"confusion": return "%s snapped out of its confusion!" % actor
		"cond_164": return "%s's substitute faded!" % actor
		"cond_269": return "%s's {move:269} wore off!" % actor
		"cond_227": return "%s's {move:227} ended!" % actor
		"cond_50": return "%s's move is no longer disabled!" % actor
		"cond_393": return "%s's electromagnetism wore off!" % actor
		"cond_377": return "%s's {move:377} wore off!" % actor
		"cond_373": return "%s can use items again!" % actor
		"cond_477": return "%s was freed from {move:477}!" % actor
		"cond_675": return "%s can use sound moves again!" % actor
		"cond_213": return "%s got over its infatuation!" % actor
		"cond_254": return "%s's {move:254} effect wore off!" % actor
		"cond_253": return "%s calmed down." % actor
		"cond_117": return "%s unleashed its stored energy!" % actor
		"partially_trapped": return "%s was freed from the binding move!" % actor
		"trapped": return "%s is no longer trapped!" % actor
		"ability:149": return "%s's {ability:149} wore off!" % actor
	var cid: int = _cond_move_id(cond)
	if cid > 0: return "%s's {move:%d} effect wore off!" % [actor, cid]
	var aid: int = _parse_prefixed_id(cond, "ability:")
	if aid <= 0: aid = _parse_prefixed_id(cond, "ability_")
	if aid > 0: return "%s's {ability:%d} wore off!" % [actor, aid]
	return "The effect on %s wore off!" % actor


static func _fmt_activate(actor: String, other: String, cond: String) -> String:
	match cond:
		"confusion": return "%s is confused!" % actor
		"cond_164": return "The substitute took damage for %s!" % actor
		"cond_203": return "%s endured the hit!" % actor
		"cond_194": return "%s took its attacker down with it!" % actor
		"cond_285": return "%s swapped Abilities with %s!" % [actor, other]
		"ability:5": return "%s endured the hit with {ability:5}!" % actor
		"ability:209": return "%s's disguise served as a decoy!" % actor
		"ability:248": return "%s's {ability:248} absorbed the hit!" % actor
		"ability:216": return "%s copied the dance with {ability:216}!" % actor
		"item:207": return "%s hung on using its {item:207}!" % actor
		"item:252": return "%s hung on using its {item:252}!" % actor
		"item:897": return "%s protected itself with {item:897}!" % actor
		"break_protect": return "%s's protection was broken!" % actor
	var cid: int = _cond_move_id(cond)
	if cid > 0: return "%s's {move:%d} activated!" % [actor, cid]
	var aid: int = _parse_prefixed_id(cond, "ability:")
	if aid > 0: return "%s's {ability:%d} activated!" % [actor, aid]
	var iid: int = _parse_prefixed_id(cond, "item:")
	if iid > 0: return "%s's {item:%d} activated!" % [actor, iid]
	return "%s's effect activated!" % actor


static func _fmt_sidestart(side_idx: int, cond: String) -> String:
	var tm: String = _side_team_label(side_idx, false)
	var tm_cap: String = _side_team_label(side_idx, true)
	match cond:
		"cond_113": return "{move:113} raised %s's Sp. Def!" % tm
		"cond_115": return "{move:115} raised %s's Defense!" % tm
		"cond_694": return "{move:694} shielded %s against attacks!" % tm
		"cond_219": return "%s became cloaked in a mystical veil!" % tm_cap
		"cond_54": return "%s became shrouded in mist!" % tm_cap
		"cond_366": return "The {move:366} blew behind %s!" % tm
		"cond_381": return "{move:381} shielded %s from critical hits!" % tm
		"cond_191": return "{move:191} were scattered around %s!" % tm
		"cond_390": return "{move:390} were scattered around %s!" % tm
		"cond_446": return "Pointed stones floated around %s!" % tm
		"cond_564": return "A {move:564} spread out beneath %s!" % tm
	var cid: int = _cond_move_id(cond)
	if cid > 0: return "{move:%d} took effect on %s!" % [cid, tm]
	return "A field effect started on %s!" % tm


static func _fmt_sideend(side_idx: int, cond: String) -> String:
	var tm: String = _side_team_label(side_idx, false)
	var tm_cap: String = _side_team_label(side_idx, true)
	var cid: int = _cond_move_id(cond)
	if cond in ["cond_191", "cond_390", "cond_446", "cond_564"] and cid > 0:
		return "The {move:%d} disappeared from around %s!" % [cid, tm]
	if cid > 0:
		return "%s's {move:%d} wore off!" % [tm_cap, cid]
	return "The side effect on %s ended!" % tm


static func _fmt_slotstart(actor: String, cond: String) -> String:
	match cond:
		"cond_273": return "%s made a wish!" % actor
		"cond_361": return "%s made a {move:361}!" % actor
		"cond_461": return "%s became cloaked in a mystical glow!" % actor
		"future_move": return "%s foresaw an attack!" % actor
	var cid: int = _cond_move_id(cond)
	return ("%s prepared {move:%d}!" % [actor, cid]) if cid > 0 else ("A delayed effect was set for %s!" % actor)


static func _fmt_slotend(actor: String, cond: String) -> String:
	match cond:
		"cond_273": return "%s's wish came true!" % actor
		"future_move": return "%s took the foreseen attack!" % actor
	var cid: int = _cond_move_id(cond)
	return ("%s's {move:%d} took effect!" % [actor, cid]) if cid > 0 else ("A delayed effect ended for %s!" % actor)


static func _fmt_weather(wid: int, phase: String) -> String:
	if phase == "upkeep":
		match wid:
			1: return "Rain continues to fall."
			2: return "The sunlight is strong."
			3: return "The sandstorm rages."
			4: return "Hail continues to fall."
			5: return "The strong winds blow on."
			_: return "The weather continues."
	if phase == "end":
		match wid:
			1: return "The rain stopped."
			2: return "The harsh sunlight faded."
			3: return "The sandstorm subsided."
			4: return "The hail stopped."
			5: return "The mysterious strong winds dissipated."
			_: return "The weather cleared."
	match wid:
		1: return "It started to rain!"
		2: return "The sunlight turned harsh!"
		3: return "A sandstorm kicked up!"
		4: return "It started to hail!"
		5: return "Mysterious strong winds protect Flying-type Pokémon!"
		_: return "The weather changed!"


static func _fmt_terrain(tid: int, phase: String) -> String:
	if phase == "end":
		match tid:
			1: return "The electricity disappeared from the battlefield."
			2: return "The grass disappeared from the battlefield."
			3: return "The mist disappeared from the battlefield."
			4: return "The weirdness disappeared from the battlefield."
			_: return "The terrain returned to normal."
	match tid:
		1: return "An electric current ran across the battlefield!"
		2: return "Grass grew to cover the battlefield!"
		3: return "Mist swirled around the battlefield!"
		4: return "The battlefield got weird!"
		_: return "The terrain changed!"


static func _fmt_fieldstart(cond: String) -> String:
	match cond:
		"cond_433": return "The dimensions were twisted!"
		"cond_472": return "A bizarre area swapped Defense and Sp. Def!"
		"cond_478": return "A bizarre area suppressed held items!"
		"cond_356": return "Gravity intensified!"
		"cond_300": return "Electricity's power was weakened!"
		"cond_346": return "Fire's power was weakened!"
		"cond_569": return "A deluge of ions showers the battlefield!"
		"cond_587": return "No one will be able to run away next turn!"
		"cond_497": return "An echoing voice rings across the field!"
	var cid: int = _cond_move_id(cond)
	return ("{move:%d} affected the battlefield!" % cid) if cid > 0 else "The battlefield changed!"


static func _fmt_fieldend(cond: String) -> String:
	match cond:
		"cond_433": return "The twisted dimensions returned to normal!"
		"cond_472": return "{move:472} wore off, and Defense and Sp. Def returned to normal!"
		"cond_478": return "{move:478} wore off, and held items work again!"
		"cond_356": return "Gravity returned to normal!"
	var cid: int = _cond_move_id(cond)
	return ("The effects of {move:%d} faded." % cid) if cid > 0 else "The battlefield returned to normal."


static func _fmt_enditem(actor: String, iid: int, cause: String) -> String:
	var tok: String = ("{item:%d}" % iid) if iid > 0 else "item"
	match cause:
		"eat": return "%s ate its %s!" % [actor, tok]
		"gem": return "The %s strengthened %s's power!" % [tok, actor]
		"removed": return "%s's %s was knocked off!" % [actor, tok]
		"stolen": return "%s's %s was stolen!" % [actor, tok]
		"swapped": return "%s's %s was swapped away!" % [actor, tok]
		"destroyed": return "%s's %s was burned up!" % [actor, tok]
		"thrown": return "%s flung its %s!" % [actor, tok]
		"pop": return "%s's %s popped!" % [actor, tok]
		"take": return "%s lost its %s!" % [actor, tok]
		_: return "%s used up its %s!" % [actor, tok]


static func _fmt_ability(actor: String, aid: int, old_aid: int, mid: int) -> String:
	if aid == 108 and mid > 0:
		return "%s's {ability:108} alerted it to {move:%d}!" % [actor, mid]
	if old_aid > 0 and old_aid != aid and aid > 0:
		return "%s's Ability became {ability:%d}!" % [actor, aid]
	match aid:
		22: return "%s's {ability:22} intimidates the foe!" % actor
		46: return "%s is exerting its {ability:46}!" % actor
		256: return "%s's {ability:256} filled the area!" % actor
		127: return "%s's {ability:127} makes the foe too nervous to eat Berries!" % actor
		13, 76: return "%s's {ability:%d} negated the weather!" % [actor, aid]
		104, 163, 164: return "%s breaks the mold with {ability:%d}!" % [actor, aid]
		107: return "%s shuddered in {ability:107}!" % actor
		213: return "%s is drowsing with {ability:213}!" % actor
	return ("%s's {ability:%d} activated!" % [actor, aid]) if aid > 0 else ("%s's Ability activated!" % actor)


static func _fmt_cant(actor: String, reason: String, mid: int) -> String:
	match reason:
		"status:1": return "%s is paralyzed! It can't move!" % actor
		"status:2": return "%s is fast asleep." % actor
		"status:3": return "%s is frozen solid!" % actor
		"flinch": return "%s flinched and couldn't move!" % actor
		"must_recharge": return "%s must recharge!" % actor
		"confusion": return "It hurt itself in its confusion!"
		"cond_50": return ("%s's {move:%d} is disabled!" % [actor, mid]) if mid > 0 else ("%s's move is disabled!" % actor)
		"cond_269": return ("%s can't use {move:%d} after {move:269}!" % [actor, mid]) if mid > 0 else ("%s can't use status moves!" % actor)
		"cond_286": return ("%s can't use its sealed {move:%d}!" % [actor, mid]) if mid > 0 else ("%s can't use its sealed move!" % actor)
		"cond_213": return "%s is immobilized by love!" % actor
		"cond_259": return "%s can't use the same move twice!" % actor
		"cond_377": return "%s can't use healing moves!" % actor
		"cond_675": return "%s can't use sound moves!" % actor
		"cond_356": return ("%s can't use {move:%d} because of gravity!" % [actor, mid]) if mid > 0 else ("%s can't move because of gravity!" % actor)
		"cond_264": return "%s lost its focus and couldn't move!" % actor
		"cond_704": return "%s's trap didn't trigger!" % actor
		"ability:54": return "%s is loafing around!" % actor
		"ability:6": return ("%s can't use {move:%d} because of {ability:6}!" % [actor, mid]) if mid > 0 else ("%s couldn't move because of {ability:6}!" % actor)
		"nopp": return "There's no PP left for this move!"
		_: return "%s couldn't move!" % actor


const SELECTION_REFUSAL_SOURCES: Array[String] = [
	"cond_50", "cond_259", "cond_269", "cond_286", "cond_356", "cond_377", "cond_675",
]


static func no_moves_left(actor_label: String) -> String:
	return "%s has no moves left!" % actor_label


static func selection_refusal_line(actor_label: String, move: Dictionary) -> String:
	var mid: int = int(move.get("move_id", 0))
	if bool(move.get("disabled", false)):
		var src: String = str(move.get("disabled_source", "")).strip_edges()
		var reason: String = src if (src in SELECTION_REFUSAL_SOURCES) else "cond_50"
		return _fmt_cant(actor_label, reason, mid)
	if int(move.get("pp", 0)) <= 0:
		return _fmt_cant(actor_label, "nopp", mid)
	return ""


# Original per-shake break-free lines indexed by clampi(shakes, 0, 3) (Item 136 / F142(3), new).
const BALL_BREAK_FREE_LINES: Array[String] = [
	"Oh no! It slipped right out!",
	"It broke free almost right away!",
	"Close! It nearly stayed caught!",
	"So close! It broke loose at the end!",
]


static func is_break_free_line(line: String) -> bool:
	return BALL_BREAK_FREE_LINES.has(line.strip_edges())


static func _fmt_ball(ev: Dictionary, ctx: Dictionary) -> Array[String]:
	var bid: int = int(ev.get("item_id", 4))
	var shakes: int = int(ev.get("shakes", 0))
	var wild_dex: int = int(ctx.get("wild_dex", 0))
	var wild_tok: String = ("{species:%d}" % wild_dex) if wild_dex > 0 else "Pokémon"
	var lines: Array[String] = ["You threw {item:%d}!" % bid]
	if bool(ev.get("is_crit", false)):
		lines.append("A critical capture!")
	if bool(ev.get("caught", false)):
		lines.append("Gotcha! %s was caught!" % wild_tok)
		if bool(ctx.get("is_alpha_battle", false)):
			var al_v: Variant = ctx.get("alpha_lines", {})
			var al_ovr: Dictionary = al_v as Dictionary if al_v is Dictionary else {}
			var ac_line: String = alpha_line("alpha_caught", wild_dex, al_ovr)
			if not ac_line.is_empty():
				lines.append(ac_line)
	else:
		lines.append(BALL_BREAK_FREE_LINES[clampi(shakes, 0, 3)])
		if bool(ev.get("ball_fetched", false)):
			var p_lbl: String = _actor_label(ev, ctx, "side", 0)
			lines.append("%s retrieved {item:%d}!" % [p_lbl, bid])
	return lines
