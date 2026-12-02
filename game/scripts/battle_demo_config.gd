class_name BattleDemoConfig
extends RefCounted

# Pure CLI argument parser & protected-profile refusal guard for --battle-demo
# (Plan §6, Item 123, Standing Constraint 22).

const ProfilePathsRef := preload("res://scripts/profile_paths.gd")
const FieldEffectsRef := preload("res://battle/field_effects.gd")

const DEFAULT_ZONE: String = "cemetery"
const DEFAULT_WILD_DEX: int = 92
const DEFAULT_WILD_LEVEL: int = 5
const DEFAULT_SEED: int = 20261201
const SUPPORTED_STAGES: Array[String] = [
	"start", "moves", "message", "bag", "party", "catch", "end", "mega", "ghost_fog",
]

const ERR_BATTLE_DEMO_NEEDS_DEMO: String = "[FAIL] --battle-demo needs --demo"
const ERR_BATTLE_FLAG_NEEDS_DEMO: String = "[FAIL] battle demo flags need --demo"
const ERR_UNKNOWN_BATTLE_ZONE: String = "[FAIL] unknown --battle-zone %s"
const ERR_INVALID_BATTLE_WILD: String = "[FAIL] invalid --battle-wild %s"
const ERR_INVALID_BATTLE_SEED: String = "[FAIL] invalid --battle-seed %s"
const ERR_UNSUPPORTED_BATTLE_STAGE: String = "[FAIL] unsupported --battle-stage %s"


static func is_valid_zone(zone_id: String) -> bool:
	return FieldEffectsRef.ZONE_IDS.has(zone_id.strip_edges().to_lower())


static func is_valid_stage(stage_id: String) -> bool:
	return SUPPORTED_STAGES.has(stage_id.strip_edges().to_lower())


static func _make_result(ok: bool, err: String = "", exit_code: int = 0) -> Dictionary:
	return {
		"ok": ok, "error": err, "exit_code": exit_code,
		"is_battle_demo": false, "has_battle_flags": not ok,
		"zone": DEFAULT_ZONE, "wild_dex": DEFAULT_WILD_DEX, "wild_level": DEFAULT_WILD_LEVEL,
		"seed": DEFAULT_SEED, "stage": "", "in_distortion_field": false, "no_rom": false,
	}


static func _read_value_flag(args: Array, idx: int, flag: String) -> Array:
	var arg: String = str(args[idx])
	if arg.begins_with(flag + "="):
		return [true, arg.trim_prefix(flag + "=").strip_edges(), idx]
	if arg == flag:
		if idx + 1 < args.size():
			return [true, str(args[idx + 1]).strip_edges(), idx + 1]
		return [true, "", idx]
	return [false, "", idx]


static func parse_args(user_args: Variant, is_demo_profile: Variant = null) -> Dictionary:
	var args: Array = []
	if user_args is Array or user_args is PackedStringArray:
		for raw in user_args:
			args.append(str(raw).strip_edges())

	var flags: Dictionary = {
		"demo": false, "distortion": false, "no_rom": false,
		"has_zone": false, "zone": "", "has_wild": false, "wild": "",
		"has_seed": false, "seed": "", "has_stage": false, "stage": "",
	}
	var i: int = 0
	while i < args.size():
		var arg: String = str(args[i])
		if arg == "--battle-demo": flags["demo"] = true
		elif arg == "--battle-distortion": flags["distortion"] = true
		elif arg == "--no-rom": flags["no_rom"] = true
		else:
			for spec in [["--battle-zone", "has_zone", "zone"], ["--battle-wild", "has_wild", "wild"], ["--battle-seed", "has_seed", "seed"], ["--battle-stage", "has_stage", "stage"]]:
				var r: Array = _read_value_flag(args, i, str(spec[0]))
				if bool(r[0]):
					flags[spec[1]] = true
					flags[spec[2]] = str(r[1])
					i = int(r[2])
					break
		i += 1

	var any_flag: bool = bool(flags["demo"]) or bool(flags["has_zone"]) or bool(flags["has_wild"]) \
		or bool(flags["has_seed"]) or bool(flags["has_stage"]) or bool(flags["distortion"])
	var out: Dictionary = _make_result(true)
	out["no_rom"] = bool(flags["no_rom"])
	if not any_flag:
		return out

	var is_demo: bool = false
	if is_demo_profile is bool:
		is_demo = bool(is_demo_profile)
	else:
		var prof: Dictionary = ProfilePathsRef.resolve(args)
		is_demo = bool(prof.get("ok", false)) and bool(prof.get("is_demo", false))
	if not is_demo:
		return _make_result(false, ERR_BATTLE_DEMO_NEEDS_DEMO if bool(flags["demo"]) else ERR_BATTLE_FLAG_NEEDS_DEMO, 2)

	if bool(flags["has_zone"]):
		var nz: String = str(flags["zone"]).to_lower()
		if nz.is_empty() or not is_valid_zone(nz):
			return _make_result(false, ERR_UNKNOWN_BATTLE_ZONE % str(flags["zone"]), 2)
		out["zone"] = nz
	if bool(flags["has_wild"]):
		var wraw: String = str(flags["wild"])
		var parts: PackedStringArray = wraw.split(",")
		if parts.size() != 2 or not parts[0].strip_edges().is_valid_int() or not parts[1].strip_edges().is_valid_int():
			return _make_result(false, ERR_INVALID_BATTLE_WILD % wraw, 2)
		var d_val: int = parts[0].strip_edges().to_int()
		var l_val: int = parts[1].strip_edges().to_int()
		if d_val < 1 or d_val > 905 or l_val < 1 or l_val > 100:
			return _make_result(false, ERR_INVALID_BATTLE_WILD % wraw, 2)
		out["wild_dex"] = d_val
		out["wild_level"] = l_val
	if bool(flags["has_seed"]):
		var sraw: String = str(flags["seed"])
		if sraw.is_empty() or not sraw.is_valid_int():
			return _make_result(false, ERR_INVALID_BATTLE_SEED % sraw, 2)
		out["seed"] = sraw.to_int()
	if bool(flags["has_stage"]):
		var nst: String = str(flags["stage"]).to_lower()
		if nst.is_empty() or not is_valid_stage(nst):
			return _make_result(false, ERR_UNSUPPORTED_BATTLE_STAGE % str(flags["stage"]), 2)
		out["stage"] = nst

	out["is_battle_demo"] = bool(flags["demo"])
	out["has_battle_flags"] = true
	out["in_distortion_field"] = bool(flags["distortion"])
	return out
