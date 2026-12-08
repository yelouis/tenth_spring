extends Node

# Parity Test Runner for Slices 1–11b, Interactions, and Fixes (Items 94, 99, 101–117, 134):
# - Validates slice1.json through slice11b.json, interactions.json, fixes.json, fixes130.json & fixes134.json headers, schemas, roll names, and move/ability/item coverage (always, incl. CI)
# - Runs synthetic parity, unforced-draw, sequence-mode, 261/261 item-sweep, 254/254 ability-sweep, and 778/778 move-sweep checks (always, incl. CI)
# - Executes all pokemon-showdown@0.11.11 parity scenarios against AssetDB
#   cache when present (local Mac), printing `parity slice1..slice11b`, `parity interactions`, `parity fixes`, `parity fixes130`, `parity fixes134`, and all 3 final sweeps.

const BattleRandomRef := preload("res://battle/battle_random.gd")
const BattleStateRef := preload("res://battle/state/battle_state.gd")
const AssetDBRef := preload("res://rom/asset_db.gd")

const SLICE1_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice1.json"
const SLICE2_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice2.json"
const SLICE3A_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice3a.json"
const SLICE3B_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice3b.json"
const SLICE3C_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice3c.json"
const SLICE4_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice4.json"
const SLICE5A_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice5a.json"
const SLICE5B1_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice5b1.json"
const SLICE5B2_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice5b2.json"
const FIXES_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/fixes.json"
const SLICE6A_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice6a.json"
const SLICE6B_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice6b.json"
const SLICE7_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice7.json"
const SLICE8_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice8.json"
const SLICE9_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice9.json"
const FIXES130_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/fixes130.json"
const SLICE10A_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice10a.json"
const SLICE10B_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice10b.json"
const SLICE11A_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice11a.json"
const SLICE11B_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/slice11b.json"
const INTERACTIONS_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/interactions.json"
const FIXES134_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/fixes134.json"
const ITEM43_AND_BERRIES_FIXTURE_PATH: String = "res://tests/fixtures/battle_parity_gen8/item43_and_berries.json"
const MOVE_META_PATH: String = "res://config/battle_move_meta_gen8.json"
const ABILITY_META_PATH: String = "res://config/battle_ability_meta_gen8.json"
const ITEM_META_PATH: String = "res://config/battle_item_meta_gen8.json"

const SLICE3A_SINGLES_TARGETS: Array[String] = [
	"normal", "any", "adjacentFoe", "allAdjacentFoes",
	"allAdjacent", "randomNormal", "self", "adjacentAllyOrSelf",
]
const SLICE3B_MOVE_IDS: Array[int] = [18, 46, 509, 525, 369, 521, 812, 20, 35, 83, 128, 250, 328, 463, 611, 779, 819]
const SLICE3C_MOVE_IDS: Array[int] = [54, 113, 115, 182, 191, 197, 203, 219, 273, 366, 381, 390, 446, 564, 588, 596, 661, 736, 737, 792]
const SLICE4_MOVE_IDS: Array[int] = [
	13, 19, 26, 37, 63, 67, 68, 76, 80, 91, 117, 130, 136, 138, 143, 149, 161, 162, 167, 173, 175, 179,
	200, 205, 206, 210, 216, 217, 218, 222, 228, 237, 243, 251, 252, 253, 263, 264, 265, 279, 280, 283,
	284, 291, 301, 307, 308, 323, 338, 340, 358, 360, 362, 368, 371, 372, 376, 378, 386, 387, 389, 416,
	419, 439, 447, 459, 462, 467, 474, 484, 485, 486, 500, 506, 507, 512, 514, 515, 535, 553, 554, 558,
	559, 560, 565, 566, 573, 594, 601, 610, 660, 669, 681, 690, 704, 706, 707, 711, 717, 720, 732, 741,
	754, 755, 794, 795, 796, 800, 807, 808, 813, 820,
]
const SLICE5A_MOVE_IDS: Array[int] = [
	59, 74, 87, 114, 150, 201, 229, 234, 235, 236, 240, 241, 248, 258, 290, 300, 311, 346, 353, 356,
	432, 433, 472, 478, 497, 542, 569, 580, 581, 587, 604, 659, 666, 678, 694, 721, 756, 788, 797, 798,
	802, 803, 804, 805,
]
const SLICE5B1_MOVE_IDS: Array[int] = [
	50, 73, 99, 107, 111, 116, 164, 169, 170, 171, 174, 193, 194, 195, 199, 212, 213, 227, 259, 268,
	269, 275, 281, 286, 288, 316, 335, 357, 373, 377, 392, 393, 445, 477, 479, 481, 582, 600, 614, 615,
	662, 673, 675, 677, 738, 746, 749, 753, 783, 801,
]
const SLICE5B2_MOVE_IDS: Array[int] = [
	156, 180, 187, 220, 254, 255, 256, 287, 355, 361, 375, 461, 475, 499, 505,
	563, 576, 579, 599, 664, 668, 685, 686, 722, 739, 740, 748, 775, 826,
]
const SLICE6A_MOVE_IDS: Array[int] = [
	100, 102, 119, 144, 160, 166, 176, 214, 215, 226, 244, 267, 274, 277, 289, 293, 312, 367, 379,
	382, 383, 384, 385, 391, 470, 471, 487, 495, 511, 513, 567, 571, 575, 682, 683, 689, 750, 816,
]
const SLICE6B_MOVE_IDS: Array[int] = [
	266, 270, 336, 464, 469, 476, 496, 501, 502, 518, 519, 520, 561, 578, 597, 602, 603, 606, 607,
	621, 671, 674, 676, 791, 811, 827, 828, 829, 830, 831, 832, 833, 834, 835, 836, 837, 838, 839,
	840, 841, 842, 843, 844, 845, 846, 847, 848, 849, 850,
]
const SLICE7_MOVE_IDS: Array[int] = [272, 285, 380, 388, 493, 494, 687]
const SLICE9_MOVE_IDS: Array[int] = [547]
const SLICE10A_MOVE_IDS: Array[int] = [449, 546, 718]
const SLICE10B_MOVE_IDS: Array[int] = [168, 271, 278, 282, 343, 374, 415, 510, 516, 809, 810]
const SLICE11A_MOVE_IDS: Array[int] = [363, 365, 450, 562, 747, 752]
const SLICE11B_MOVE_IDS: Array[int] = [118]
const DEFERRED_MOVE_IDS_5A: Array[int] = []
const SLICE7_ABILITY_92_IDS: Array[int] = [
	1, 4, 5, 6, 10, 11, 14, 18, 25, 26, 31, 32, 37, 43, 47, 51, 55, 63, 65, 66, 67, 68, 69, 74, 75,
	77, 78, 79, 85, 87, 89, 91, 92, 96, 97, 98, 99, 101, 105, 109, 110, 111, 113, 114, 116, 120,
	125, 129, 134, 135, 136, 137, 138, 142, 147, 148, 151, 156, 157, 162, 168, 169, 171, 173, 174,
	178, 181, 182, 184, 185, 186, 187, 188, 196, 198, 199, 200, 203, 204, 214, 218, 219, 231, 232,
	236, 244, 246, 252, 255, 260, 262, 263,
]
const SLICE7_ABILITY_NOOP_14_IDS: Array[int] = [35, 50, 57, 58, 118, 131, 132, 140, 217, 222, 237, 239, 242, 249]
const ITEM112_ABILITY_IDS: Array[int] = [
	3, 7, 9, 12, 15, 16, 17, 19, 20, 21, 22, 24, 27, 28, 29, 30, 36, 38, 39, 40, 41, 46, 48, 49, 52,
	54, 56, 61, 62, 64, 72, 73, 80, 83, 86, 88, 90, 95, 106, 107, 108, 112, 123, 126, 128, 130, 133,
	141, 143, 144, 145, 150, 152, 153, 154, 155, 160, 165, 166, 172, 175, 183, 192, 193, 194, 195,
	201, 212, 213, 215, 216, 220, 224, 230, 234, 235, 238, 240, 243, 245, 251, 253, 254, 264, 265,
]
const ITEM113_ABILITY_IDS: Array[int] = [
	2, 8, 13, 23, 33, 34, 42, 44, 45, 59, 70, 71, 76, 81, 93, 94, 100, 102, 104, 115, 117, 122, 146,
	149, 158, 159, 161, 163, 164, 176, 177, 179, 191, 197, 202, 205, 208, 209, 210, 211, 226, 227,
	228, 229, 241, 248, 256, 258,
]
const ITEM114_ABILITY_IDS: Array[int] = [103, 119, 121, 127, 225]
const ITEM115_ABILITY_IDS: Array[int] = [53, 60, 84, 124, 170, 180]
const ITEM116_ABILITY_IDS: Array[int] = [82, 139, 167, 247]
const SLICE11A_ABILITY_IDS: Array[int] = [82, 139, 167, 201, 247]
const DEFERRED_ABILITY_IDS_5A: Array[int] = []
const SLICE10A_ITEM_IDS: Array[int] = [
	112, 113, 190, 192, 194, 197, 198, 199, 202, 203, 204, 207, 209, 210, 211, 213, 214, 215, 216, 217,
	218, 219, 220, 221, 222, 223, 224, 225, 226, 227, 228, 230, 231, 232, 233, 234, 235, 236, 242, 243,
	244, 245, 246, 247, 249, 250, 251, 252, 253, 254, 255, 256, 257, 258, 259, 260, 261, 262, 263, 264,
	265, 266, 267, 268, 269, 270, 271, 272, 273, 274, 275, 276, 277, 278, 279, 280, 281, 282, 283, 284,
	285, 286, 287, 288, 289, 290, 291, 292, 293, 294, 295, 303, 304, 442, 563, 564, 565, 566, 581, 582,
	583, 586, 587, 683, 684, 690, 896, 897, 902, 903, 904, 905, 906, 907, 908, 909, 910, 911, 912, 913,
	914, 915, 916, 917, 918, 1178, 1181,
]
const SLICE10B_ITEM_IDS: Array[int] = [
	191, 196, 248, 584, 585, 588, 589, 590, 682, 688, 689,
	883, 898, 899, 900, 901, 1161, 1162, 1176, 1177, 1179, 1180,
]
const SLICE11A_ITEM_IDS: Array[int] = [
	126, 127, 128, 129, 130, 131, 132, 133, 134, 135, 136, 137, 138, 139, 140, 161, 162, 163, 164, 165,
	166, 167, 168, 169, 170, 171, 172, 173, 174, 175, 176, 177, 178, 179, 180, 181, 182, 183, 184, 185,
	186, 187, 188, 189, 591, 592, 593, 594, 595, 596, 597, 598, 599, 600, 601, 602, 603, 604, 605, 668,
	669, 723, 724, 725, 731,
]
const SLICE11B_ITEM_IDS: Array[int] = [
	695, 696, 697, 698, 699, 700, 701, 702, 703, 704, 705, 706, 707, 708, 709, 710, 711, 712, 713, 714,
	715, 716, 717, 718, 719, 720, 721, 722, 760, 761, 793, 794, 795, 796, 797, 798, 799, 800, 801, 802,
	803, 804, 805, 808, 809, 810, 811,
]
const ITEM160_ITEM_IDS: Array[int] = [
	43, 141, 142, 143, 144, 145, 146, 147, 148, 149, 150,
	151, 152, 153, 154, 155, 156, 157, 158, 159, 160,
]
const DEFERRED_ITEM_IDS_11B: Array[int] = []
const OVERLAY_ONLY_ITEM_IDS: Array[int] = [193, 195, 200, 201, 205, 206, 208, 296, 297, 616]


func run_test() -> bool:
	if not _test_synthetic_parity_flow():
		return false
	if not _test_unforced_draw_reported():
		return false
	if not _test_sequence_unforced_and_leftover():
		return false
	if not run_fixture_path(SLICE1_FIXTURE_PATH, 50, "slice1"):
		return false
	if not run_fixture_path(SLICE2_FIXTURE_PATH, 45, "slice2"):
		return false
	if not run_fixture_path(SLICE3A_FIXTURE_PATH, 60, "slice3a"):
		return false
	if not run_fixture_path(SLICE3B_FIXTURE_PATH, 100, "slice3b"):
		return false
	if not run_fixture_path(SLICE3C_FIXTURE_PATH, 110, "slice3c"):
		return false
	if not run_fixture_path(SLICE4_FIXTURE_PATH, 150, "slice4"):
		return false
	if not run_fixture_path(SLICE5A_FIXTURE_PATH, 120, "slice5a"):
		return false
	if not run_fixture_path(SLICE5B1_FIXTURE_PATH, 140, "slice5b1"):
		return false
	if not run_fixture_path(SLICE5B2_FIXTURE_PATH, 90, "slice5b2"):
		return false
	if not run_fixture_path(FIXES_FIXTURE_PATH, 14, "fixes"):
		return false
	if not run_fixture_path(SLICE6A_FIXTURE_PATH, 120, "slice6a"):
		return false
	if not run_fixture_path(SLICE6B_FIXTURE_PATH, 130, "slice6b"):
		return false
	if not run_fixture_path(SLICE7_FIXTURE_PATH, 160, "slice7"):
		return false
	if not run_fixture_path(SLICE8_FIXTURE_PATH, 150, "slice8"):
		return false
	if not run_fixture_path(SLICE9_FIXTURE_PATH, 130, "slice9"):
		return false
	if not run_fixture_path(FIXES130_FIXTURE_PATH, 14, "fixes130"):
		return false
	if not run_fixture_path(SLICE10A_FIXTURE_PATH, 170, "slice10a"):
		return false
	if not run_fixture_path(SLICE10B_FIXTURE_PATH, 140, "slice10b"):
		return false
	if not run_fixture_path(SLICE11A_FIXTURE_PATH, 160, "slice11a"):
		return false
	if not run_fixture_path(SLICE11B_FIXTURE_PATH, 100, "slice11b"):
		return false
	if not run_fixture_path(INTERACTIONS_FIXTURE_PATH, 220, "interactions"):
		return false
	if not run_fixture_path(FIXES134_FIXTURE_PATH, 24, "fixes134"):
		return false
	if not run_fixture_path(ITEM43_AND_BERRIES_FIXTURE_PATH, 50, "item43_and_berries"):
		return false
	if not _test_item_coverage_sweep():
		return false
	if not _test_ability_coverage_sweep():
		return false
	return _test_move_coverage_sweep()


static func _slice3a_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	if not FileAccess.file_exists(MOVE_META_PATH): return out
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(MOVE_META_PATH))
	var moves_map: Variant = (doc as Dictionary).get("moves", {}) if doc is Dictionary else {}
	if not (moves_map is Dictionary): return out
	for id_str in (moves_map as Dictionary).keys():
		if int(id_str) > 826: continue
		var m: Variant = (moves_map as Dictionary)[id_str]
		if not (m is Dictionary): continue
		var md: Dictionary = m
		if not bool(md.get("data_only", false)) or not SLICE3A_SINGLES_TARGETS.has(str(md.get("target", ""))): continue
		if str(md.get("side_condition", "")) != "" or str(md.get("slot_condition", "")) != "" or str(md.get("pseudo_weather", "")) != "": continue
		if int(md.get("weather", 0)) != 0 or int(md.get("terrain", 0)) != 0: continue
		var ss: Variant = md.get("self_switch", false)
		if (ss is bool and bool(ss)) or (ss is String and str(ss) != "") or bool(md.get("force_switch", false)): continue
		var vol: String = str(md.get("volatile", ""))
		if vol != "" and vol != "confusion": continue
		var self_d: Variant = md.get("self", null)
		if self_d is Dictionary and (str((self_d as Dictionary).get("volatile", "")) != "" or str((self_d as Dictionary).get("side_condition", "")) != ""): continue
		var flags: Array = md.get("flags", []) if (md.get("flags", null) is Array) else []
		if flags.has("charge") or flags.has("recharge") or flags.has("future_move"): continue
		var bad_sec: bool = false
		if md.get("secondaries", null) is Array:
			for sv in (md["secondaries"] as Array):
				if not (sv is Dictionary): continue
				var sd: Dictionary = sv
				var svol: String = str(sd.get("volatile", ""))
				if (svol != "" and svol != "flinch" and svol != "confusion") or str(sd.get("side_condition", "")) != "" \
					or (sd.get("self", null) is Dictionary and str((sd["self"] as Dictionary).get("volatile", "")) != ""):
					bad_sec = true; break
		if not bad_sec: out[int(id_str)] = true
	return out


static func _slice3b_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE3B_MOVE_IDS:
		out[mid] = true
	return out


static func _slice3c_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE3C_MOVE_IDS:
		out[mid] = true
	return out


static func _slice4_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE4_MOVE_IDS:
		out[mid] = true
	return out


static func _slice5a_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE5A_MOVE_IDS:
		out[mid] = true
	return out


static func _slice5b1_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE5B1_MOVE_IDS:
		out[mid] = true
	return out


static func _slice5b2_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE5B2_MOVE_IDS:
		out[mid] = true
	return out


static func _slice6a_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE6A_MOVE_IDS:
		out[mid] = true
	return out


static func _slice6b_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE6B_MOVE_IDS:
		out[mid] = true
	return out


static func _slice7_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE7_MOVE_IDS: out[mid] = true
	return out

static func _slice7_target_ability_ids() -> Dictionary:
	var out: Dictionary = {}
	for aid in SLICE7_ABILITY_92_IDS: out[aid] = true
	for aid in SLICE7_ABILITY_NOOP_14_IDS: out[aid] = true
	return out

static func _slice8_target_ability_ids() -> Dictionary:
	var out: Dictionary = {}
	for aid in ITEM112_ABILITY_IDS: out[aid] = true
	return out

static func _slice9_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE9_MOVE_IDS: out[mid] = true
	return out

static func _slice9_target_ability_ids() -> Dictionary:
	var out: Dictionary = {}
	for aid in ITEM113_ABILITY_IDS: out[aid] = true
	return out

static func _slice10a_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE10A_MOVE_IDS: out[mid] = true
	return out

static func _slice10a_target_ability_ids() -> Dictionary:
	var out: Dictionary = {}
	for aid in ITEM114_ABILITY_IDS: out[aid] = true
	return out

static func _slice10a_target_item_ids() -> Dictionary:
	var out: Dictionary = {}
	for iid in SLICE10A_ITEM_IDS: out[iid] = true
	return out

static func _slice10b_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE10B_MOVE_IDS: out[mid] = true
	return out

static func _slice10b_target_ability_ids() -> Dictionary:
	var out: Dictionary = {}
	for aid in ITEM115_ABILITY_IDS: out[aid] = true
	return out

static func _slice10b_target_item_ids() -> Dictionary:
	var out: Dictionary = {}
	for iid in SLICE10B_ITEM_IDS: out[iid] = true
	return out

static func _slice11a_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE11A_MOVE_IDS: out[mid] = true
	return out

static func _slice11a_target_ability_ids() -> Dictionary:
	var out: Dictionary = {}
	for aid in SLICE11A_ABILITY_IDS: out[aid] = true
	return out

static func _slice11a_target_item_ids() -> Dictionary:
	var out: Dictionary = {}
	for iid in SLICE11A_ITEM_IDS: out[iid] = true
	return out

static func _slice11b_target_move_ids() -> Dictionary:
	var out: Dictionary = {}
	for mid in SLICE11B_MOVE_IDS: out[mid] = true
	return out

static func _slice11b_target_item_ids() -> Dictionary:
	var out: Dictionary = {}
	for iid in SLICE11B_ITEM_IDS: out[iid] = true
	return out

static func _item160_target_item_ids() -> Dictionary:
	var out: Dictionary = {}
	for iid in ITEM160_ITEM_IDS: out[iid] = true
	return out

static func _collect_fixture_items(scenarios: Array, target_items: Dictionary, schema_ver: int = 4) -> Dictionary:
	var seen: Dictionary = {}
	var steps_key: String = "expected_decisions" if schema_ver >= 4 else "expected_turns"
	for sc_var in scenarios:
		if not (sc_var is Dictionary): continue
		for t_var in ((sc_var as Dictionary).get(steps_key, []) as Array):
			if not (t_var is Dictionary): continue
			for s_var in ((t_var as Dictionary).get("sides", []) as Array):
				if s_var is Dictionary:
					var iid: int = int(((s_var as Dictionary).get("active", {}) as Dictionary).get("item_id", 0))
					if target_items.has(iid): seen[iid] = true
	return seen

static func _collect_fixture_abilities(scenarios: Array, target_abilities: Dictionary, schema_ver: int = 4) -> Dictionary:
	var seen: Dictionary = {}
	var steps_key: String = "expected_decisions" if schema_ver >= 4 else "expected_turns"
	for sc_var in scenarios:
		if not (sc_var is Dictionary): continue
		for t_var in ((sc_var as Dictionary).get(steps_key, []) as Array):
			if not (t_var is Dictionary): continue
			for s_var in ((t_var as Dictionary).get("sides", []) as Array):
				if s_var is Dictionary:
					var aid: int = int(((s_var as Dictionary).get("active", {}) as Dictionary).get("ability_id", 0))
					if target_abilities.has(aid): seen[aid] = true
	return seen


static func _collect_fixture_moves(scenarios: Array, target_moves: Dictionary, schema_ver: int = 3) -> Dictionary:
	var seen: Dictionary = {}
	var steps_key: String = "expected_decisions" if schema_ver >= 4 else "expected_turns"
	for sc_var in scenarios:
		if not (sc_var is Dictionary):
			continue
		for t_var in ((sc_var as Dictionary).get(steps_key, []) as Array):
			if not (t_var is Dictionary):
				continue
			for a_var in ((t_var as Dictionary).get("action_order", []) as Array):
				if a_var is Dictionary and str((a_var as Dictionary).get("kind", "")) == "move":
					var mid: int = int((a_var as Dictionary).get("move_id", 0))
					if target_moves.has(mid):
						seen[mid] = true
	return seen


static func run_fixture_path(fixture_path: String, min_scenarios: int = 45, slice_label: String = "") -> bool:
	if not FileAccess.file_exists(fixture_path):
		push_error("battle_parity_test: missing fixture %s" % fixture_path)
		return false
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(fixture_path))
	if not (doc is Dictionary):
		push_error("battle_parity_test: invalid JSON in %s" % fixture_path)
		return false
	if str(doc.get("oracle_package", "")) != "pokemon-showdown" or str(doc.get("oracle_version", "")) != "0.11.11":
		push_error("battle_parity_test: invalid oracle header in %s" % fixture_path)
		return false
	if str(doc.get("generator_sha256", "")).length() != 64:
		push_error("battle_parity_test: invalid generator_sha256 in %s" % fixture_path)
		return false
	var scenarios: Array = doc.get("scenarios", [])
	if scenarios.size() < min_scenarios:
		push_error("battle_parity_test: expected >= %d scenarios in %s, got %d" % [min_scenarios, fixture_path, scenarios.size()])
		return false
	var schema_ver: int = int(doc.get("schema_version", 2))
	var label: String = slice_label if slice_label != "" else ("slice%s" % str(doc.get("slice", "1")))
	var seq_mode: bool = (schema_ver >= 4)

	var check_coverage: bool = (label == "slice3a" or label == "slice3b" or label == "slice3c" or label == "slice4" or label == "slice5a" or label == "slice5b1" or label == "slice5b2" or label == "slice6a" or label == "slice6b" or label == "slice7" or label == "slice8" or label == "slice9" or label == "slice10a" or label == "slice10b" or label == "slice11a" or label == "slice11b" or label == "item43_and_berries")
	var target_moves: Dictionary = {}
	var target_abilities: Dictionary = {}
	var target_items: Dictionary = {}
	if label == "slice3a":
		target_moves = _slice3a_target_move_ids()
	elif label == "slice3b":
		target_moves = _slice3b_target_move_ids()
	elif label == "slice3c":
		target_moves = _slice3c_target_move_ids()
	elif label == "slice4":
		target_moves = _slice4_target_move_ids()
	elif label == "slice5a":
		target_moves = _slice5a_target_move_ids()
	elif label == "slice5b1":
		target_moves = _slice5b1_target_move_ids()
	elif label == "slice5b2":
		target_moves = _slice5b2_target_move_ids()
	elif label == "slice6a":
		target_moves = _slice6a_target_move_ids()
	elif label == "slice6b":
		target_moves = _slice6b_target_move_ids()
	elif label == "slice7":
		target_moves = _slice7_target_move_ids()
		target_abilities = _slice7_target_ability_ids()
	elif label == "slice8":
		target_abilities = _slice8_target_ability_ids()
	elif label == "slice9":
		target_moves = _slice9_target_move_ids()
		target_abilities = _slice9_target_ability_ids()
	elif label == "slice10a":
		target_moves = _slice10a_target_move_ids()
		target_abilities = _slice10a_target_ability_ids()
		target_items = _slice10a_target_item_ids()
	elif label == "slice10b":
		target_moves = _slice10b_target_move_ids()
		target_abilities = _slice10b_target_ability_ids()
		target_items = _slice10b_target_item_ids()
	elif label == "slice11a":
		target_moves = _slice11a_target_move_ids()
		target_abilities = _slice11a_target_ability_ids()
		target_items = _slice11a_target_item_ids()
	elif label == "slice11b":
		target_moves = _slice11b_target_move_ids()
		target_items = _slice11b_target_item_ids()
	elif label == "item43_and_berries":
		target_items = _item160_target_item_ids()
	if (label == "fixes130" or label == "fixes134" or label == "slice10a" or label == "slice10b" or label == "slice11a" or label == "slice11b" or label == "interactions" or label == "item43_and_berries") and not (doc.get("oracle_patches", null) is Array and not (doc["oracle_patches"] as Array).is_empty()):
		push_error("battle_parity_test: %s missing oracle_patches header" % label)
		return false
	if check_coverage:
		if target_moves.is_empty() and target_abilities.is_empty() and target_items.is_empty():
			push_error("battle_parity_test: missing or empty target set for %s coverage check" % label)
			return false
		if not target_moves.is_empty():
			var fixture_seen := _collect_fixture_moves(scenarios, target_moves, schema_ver)
			if fixture_seen.size() != target_moves.size():
				push_error("battle_parity_test: %s fixture covers %d/%d target moves" % [label, fixture_seen.size(), target_moves.size()])
				return false
		if not target_abilities.is_empty():
			var ab_seen := _collect_fixture_abilities(scenarios, target_abilities, schema_ver)
			if ab_seen.size() != target_abilities.size():
				push_error("battle_parity_test: %s fixture covers %d/%d target abilities" % [label, ab_seen.size(), target_abilities.size()])
				return false
		if not target_items.is_empty():
			var it_seen := _collect_fixture_items(scenarios, target_items, schema_ver)
			if it_seen.size() != target_items.size():
				push_error("battle_parity_test: %s fixture covers %d/%d target items" % [label, it_seen.size(), target_items.size()])
				return false

	if seq_mode:
		for sc_v in scenarios:
			if not (sc_v is Dictionary):
				push_error("battle_parity_test: invalid scenario entry in %s" % label)
				return false
			var scd: Dictionary = sc_v
			if not (scd.get("decisions", null) is Array) or not (scd.get("draws", null) is Array) or not (scd.get("expected_decisions", null) is Array):
				push_error("battle_parity_test: %s scenario #%d missing schema 4 fields" % [label, int(scd.get("id", 0))])
				return false
			for dr_v in (scd["draws"] as Array):
				if not (dr_v is Dictionary):
					push_error("battle_parity_test: %s scenario #%d invalid draw entry" % [label, int(scd.get("id", 0))])
					return false
				var dname: String = str((dr_v as Dictionary).get("d", ""))
				if not BattleRandomRef.is_known_draw(dname):
					push_error("battle_parity_test: %s scenario #%d unknown roll '%s'" % [label, int(scd.get("id", 0)), dname])
					return false

	if not AssetDBRef.is_data_ready():
		if check_coverage and not target_items.is_empty() and target_abilities.is_empty() and target_moves.is_empty():
			print("SKIPPED data-pack parity %s scenarios (%d validated, items %d/%d) — no local data cache present" % [label, scenarios.size(), target_items.size(), target_items.size()])
		elif check_coverage and not target_items.is_empty() and target_abilities.is_empty():
			print("SKIPPED data-pack parity %s scenarios (%d validated, moves %d/%d, items %d/%d) — no local data cache present" % [label, scenarios.size(), target_moves.size(), target_moves.size(), target_items.size(), target_items.size()])
		elif check_coverage and not target_items.is_empty():
			print("SKIPPED data-pack parity %s scenarios (%d validated, abilities %d/%d, moves %d/%d, items %d/%d) — no local data cache present" % [label, scenarios.size(), target_abilities.size(), target_abilities.size(), target_moves.size(), target_moves.size(), target_items.size(), target_items.size()])
		elif check_coverage and not target_abilities.is_empty() and not target_moves.is_empty():
			print("SKIPPED data-pack parity %s scenarios (%d validated, abilities %d/%d, moves %d/%d) — no local data cache present" % [label, scenarios.size(), target_abilities.size(), target_abilities.size(), target_moves.size(), target_moves.size()])
		elif check_coverage and not target_abilities.is_empty():
			print("SKIPPED data-pack parity %s scenarios (%d validated, abilities %d/%d) — no local data cache present" % [label, scenarios.size(), target_abilities.size(), target_abilities.size()])
		elif check_coverage:
			print("SKIPPED data-pack parity %s scenarios (%d validated, moves %d/%d) — no local data cache present" % [label, scenarios.size(), target_moves.size(), target_moves.size()])
		else:
			print("SKIPPED data-pack parity %s scenarios (%d validated) — no local data cache present" % [label, scenarios.size()])
		return true

	var passed: int = 0
	var total_turns: int = 0
	var total_rolls: int = 0
	var total_ties: int = 0
	var covered_in_run: Dictionary = {}
	var covered_abilities_in_run: Dictionary = {}
	var covered_items_in_run: Dictionary = {}
	var t0_us: int = Time.get_ticks_usec()
	var rng_scr: GDScript = BattleRandomRef

	for sc_var in scenarios:
		var sc: Dictionary = sc_var
		var sc_id: int = int(sc.get("id", 0))
		var sc_tag: String = str(sc.get("tag", ""))
		var rng: RefCounted = null
		if seq_mode:
			if not rng_scr.get_script_method_list().any(func(m): return str(m.get("name", "")) == "create_sequence"):
				push_error("battle_parity_test: missing BattleRandom.create_sequence for %s" % label)
				return false
			var draws_arr: Array = sc.get("draws", [])
			total_rolls += draws_arr.size()
			for dr in draws_arr:
				if dr is Dictionary and str((dr as Dictionary).get("d", "")) == "speed_tie":
					total_ties += 1
			rng = rng_scr.call("create_sequence", draws_arr, int(sc.get("tie_pref", 0)))
		else:
			rng = BattleRandomRef.create_policy(sc.get("policy", {}))
		var battle := BattleStateRef.new(rng)
		var sides_cfg: Array = sc.get("sides", [[], []])
		battle.setup_sides(sides_cfg[0], sides_cfg[1])

		var steps: Array = sc.get("decisions", []) if seq_mode else sc.get("turns", [])
		var expected_steps: Array = sc.get("expected_decisions", []) if seq_mode else sc.get("expected_turns", [])
		if steps.size() < expected_steps.size():
			push_error("battle_parity_test: %s scenario #%d (%s) steps < expected" % [label, sc_id, sc_tag])
			return false

		for t_idx in range(expected_steps.size()):
			var ch: Array = steps[t_idx]
			var exp_snap: Dictionary = expected_steps[t_idx]
			if seq_mode and exp_snap.has("refused_before"):
				for bad_v in (exp_snap["refused_before"] as Array):
					var bad_ch: Array = bad_v
					var bad_res: Dictionary = battle.call("make_choices", str(bad_ch[0]), str(bad_ch[1]))
					if bool(bad_res.get("ok", true)):
						push_error("battle_parity_test: %s scenario #%d (%s) step %d failed to refuse choice %s" % [label, sc_id, sc_tag, t_idx + 1, str(bad_ch)])
						return false
			var got_snap: Dictionary = battle.call("make_choices", str(ch[0]), str(ch[1])) if (seq_mode and battle.has_method("make_choices")) else battle.run_turn(str(ch[0]), str(ch[1]))
			if seq_mode and not bool(got_snap.get("ok", true)):
				push_error("battle_parity_test: %s scenario #%d (%s) decision %d refused: %s" % [label, sc_id, sc_tag, t_idx + 1, str(got_snap)])
				return false
			total_turns += 1
			if seq_mode and not rng.unforced_draws.is_empty():
				push_error("battle_parity_test: %s scenario #%d (%s) step %d unforced draws: %s" % [label, sc_id, sc_tag, t_idx + 1, str(rng.unforced_draws)])
				return false
			var diff := _diff_turn_snapshot(got_snap, exp_snap, schema_ver)
			if diff != "":
				push_error("battle_parity_test: %s scenario #%d (%s) step %d mismatch: %s" % [label, sc_id, sc_tag, t_idx + 1, diff])
				return false
			if check_coverage:
				for a_var in (got_snap.get("action_order", []) as Array):
					if a_var is Dictionary and str((a_var as Dictionary).get("kind", "")) == "move":
						var mid: int = int((a_var as Dictionary).get("move_id", 0))
						if target_moves.has(mid):
							covered_in_run[mid] = true
				if not target_abilities.is_empty() or not target_items.is_empty():
					for s_var in (got_snap.get("sides", []) as Array):
						if s_var is Dictionary:
							var act_d: Dictionary = (s_var as Dictionary).get("active", {})
							var aid: int = int(act_d.get("ability_id", 0))
							if target_abilities.has(aid): covered_abilities_in_run[aid] = true
							var iid: int = int(act_d.get("item_id", 0))
							if target_items.has(iid): covered_items_in_run[iid] = true
		if not rng.unforced_draws.is_empty():
			push_error("battle_parity_test: %s scenario #%d (%s) unforced draws: %s" % [label, sc_id, sc_tag, str(rng.unforced_draws)])
			return false
		if seq_mode:
			var leftover: Array = rng.call("leftover_draws") if rng.has_method("leftover_draws") else []
			if not leftover.is_empty():
				push_error("battle_parity_test: %s scenario #%d (%s) leftover draws (%d): %s" % [label, sc_id, sc_tag, leftover.size(), str(leftover.slice(0, 6))])
				return false
		passed += 1

	var elapsed_ms: float = float(Time.get_ticks_usec() - t0_us) / 1000.0
	var ms_per_turn: float = elapsed_ms / float(maxi(1, total_turns))
	if seq_mode and check_coverage and not target_items.is_empty() and target_abilities.is_empty() and target_moves.is_empty():
		print("parity %s %d/%d (items %d/%d, rolls %d, ties %d)" % [label, passed, scenarios.size(), covered_items_in_run.size(), target_items.size(), total_rolls, total_ties])
		if covered_items_in_run.size() != target_items.size():
			push_error("battle_parity_test: %s runtime coverage items=%d/%d incomplete" % [label, covered_items_in_run.size(), target_items.size()])
			return false
	elif seq_mode and check_coverage and not target_items.is_empty() and target_abilities.is_empty():
		print("parity %s %d/%d (moves %d/%d, items %d/%d, rolls %d, ties %d)" % [label, passed, scenarios.size(), covered_in_run.size(), target_moves.size(), covered_items_in_run.size(), target_items.size(), total_rolls, total_ties])
		if covered_in_run.size() != target_moves.size() or covered_items_in_run.size() != target_items.size():
			push_error("battle_parity_test: %s runtime coverage moves=%d/%d items=%d/%d incomplete" % [label, covered_in_run.size(), target_moves.size(), covered_items_in_run.size(), target_items.size()])
			return false
	elif seq_mode and check_coverage and not target_items.is_empty():
		print("parity %s %d/%d (abilities %d/%d, moves %d/%d, items %d/%d, rolls %d, ties %d)" % [label, passed, scenarios.size(), covered_abilities_in_run.size(), target_abilities.size(), covered_in_run.size(), target_moves.size(), covered_items_in_run.size(), target_items.size(), total_rolls, total_ties])
		if covered_in_run.size() != target_moves.size() or covered_abilities_in_run.size() != target_abilities.size() or covered_items_in_run.size() != target_items.size():
			push_error("battle_parity_test: %s runtime coverage abilities=%d/%d moves=%d/%d items=%d/%d incomplete" % [label, covered_abilities_in_run.size(), target_abilities.size(), covered_in_run.size(), target_moves.size(), covered_items_in_run.size(), target_items.size()])
			return false
	elif seq_mode and check_coverage and not target_abilities.is_empty() and not target_moves.is_empty():
		print("parity %s %d/%d (abilities %d/%d, moves %d/%d, rolls %d, ties %d)" % [label, passed, scenarios.size(), covered_abilities_in_run.size(), target_abilities.size(), covered_in_run.size(), target_moves.size(), total_rolls, total_ties])
		if covered_in_run.size() != target_moves.size() or covered_abilities_in_run.size() != target_abilities.size():
			push_error("battle_parity_test: %s runtime coverage abilities=%d/%d moves=%d/%d incomplete" % [label, covered_abilities_in_run.size(), target_abilities.size(), covered_in_run.size(), target_moves.size()])
			return false
	elif seq_mode and check_coverage and not target_abilities.is_empty():
		print("parity %s %d/%d (abilities %d/%d, rolls %d, ties %d)" % [label, passed, scenarios.size(), covered_abilities_in_run.size(), target_abilities.size(), total_rolls, total_ties])
		if covered_abilities_in_run.size() != target_abilities.size():
			push_error("battle_parity_test: %s runtime coverage abilities=%d/%d incomplete" % [label, covered_abilities_in_run.size(), target_abilities.size()])
			return false
	elif seq_mode and check_coverage:
		print("parity %s %d/%d (moves %d/%d, rolls %d, ties %d)" % [label, passed, scenarios.size(), covered_in_run.size(), target_moves.size(), total_rolls, total_ties])
		if covered_in_run.size() != target_moves.size():
			push_error("battle_parity_test: %s runtime coverage %d/%d incomplete" % [label, covered_in_run.size(), target_moves.size()])
			return false
	elif seq_mode and (label == "fixes" or label == "fixes130" or label == "fixes134" or label == "interactions"):
		print("parity %s %d/%d (rolls %d, ties %d)" % [label, passed, scenarios.size(), total_rolls, total_ties])
	elif seq_mode:
		print("parity %s %d/%d (rolls %d, ties %d, decisions=%d, %.3f ms/decision)" % [label, passed, scenarios.size(), total_rolls, total_ties, total_turns, ms_per_turn])
	elif check_coverage:
		print("parity %s %d/%d (moves %d/%d, turns=%d, %.3f ms/turn)" % [label, passed, scenarios.size(), covered_in_run.size(), target_moves.size(), total_turns, ms_per_turn])
		if covered_in_run.size() != target_moves.size():
			push_error("battle_parity_test: slice3a runtime coverage %d/%d incomplete" % [covered_in_run.size(), target_moves.size()])
			return false
	else:
		print("parity %s %d/%d (turns=%d, %.3f ms/turn)" % [label, passed, scenarios.size(), total_turns, ms_per_turn])
	return passed == scenarios.size()


static func _diff_turn_snapshot(got: Dictionary, exp: Dictionary, schema_version: int = 2) -> String:
	if bool(got.get("ended", false)) != bool(exp.get("ended", false)):
		return "ended got=%s exp=%s" % [str(got.get("ended")), str(exp.get("ended"))]
	if int(got.get("winner", -1)) != int(exp.get("winner", -1)):
		return "winner got=%d exp=%d" % [int(got.get("winner", -1)), int(exp.get("winner", -1))]
	if schema_version >= 4:
		if int(got.get("turn", -1)) != int(exp.get("turn", -1)):
			return "turn got=%d exp=%d" % [int(got.get("turn", -1)), int(exp.get("turn", -1))]
		var gr: Dictionary = got.get("request", {})
		var er: Dictionary = exp.get("request", {})
		if str(gr.get("state", "")) != str(er.get("state", "")) or gr.get("force_switch", []) != er.get("force_switch", []):
			return "request got=%s exp=%s" % [str(gr), str(er)]
		if er.has("can_mega_evo") and gr.get("can_mega_evo", []) != er.get("can_mega_evo", []):
			return "request.can_mega_evo got=%s exp=%s" % [str(gr.get("can_mega_evo", [])), str(er.get("can_mega_evo", []))]

	var raw_g_acts: Array = got.get("action_order", [])
	var g_acts: Array = []
	if schema_version < 3:
		# Schema 2 (slice1.json / slice2.json) predates explicit faint records; leave legacy fixtures untouched.
		for a_var in raw_g_acts:
			if a_var is Dictionary and str((a_var as Dictionary).get("kind", "")) == "faint":
				continue
			g_acts.append(a_var)
	else:
		g_acts = raw_g_acts
	var e_acts: Array = exp.get("action_order", [])
	if g_acts.size() != e_acts.size():
		return "action_order len got=%d exp=%d (got=%s exp=%s)" % [g_acts.size(), e_acts.size(), str(g_acts), str(e_acts)]
	for i in range(g_acts.size()):
		var ga: Dictionary = g_acts[i]
		var ea: Dictionary = e_acts[i]
		var g_kind: String = str(ga.get("kind", ""))
		var e_kind: String = str(ea.get("kind", ""))
		if int(ga.get("side", -1)) != int(ea.get("side", -1)) or g_kind != e_kind:
			return "action[%d] got=%s exp=%s" % [i, str(ga), str(ea)]
		if e_kind == "move":
			if int(ga.get("move_id", -1)) != int(ea.get("move_id", -1)) \
				or bool(ga.get("hit", false)) != bool(ea.get("hit", false)) \
				or bool(ga.get("crit", false)) != bool(ea.get("crit", false)) \
				or bool(ga.get("immune", false)) != bool(ea.get("immune", false)):
				return "action[%d] got=%s exp=%s" % [i, str(ga), str(ea)]
			if schema_version >= 3:
				if bool(ga.get("failed", false)) != bool(ea.get("failed", false)) \
					or int(ga.get("hits", 0)) != int(ea.get("hits", 0)):
					return "action[%d] got=%s exp=%s" % [i, str(ga), str(ea)]
			if schema_version >= 4:
				if bool(ga.get("protected", false)) != bool(ea.get("protected", false)) \
					or int(ga.get("immune_ability", 0)) != int(ea.get("immune_ability", 0)) \
					or bool(ga.get("prepared", false)) != bool(ea.get("prepared", false)):
					return "action[%d] got=%s exp=%s" % [i, str(ga), str(ea)]
		elif e_kind == "cant":
			if int(ga.get("status", 0)) != int(ea.get("status", 0)) \
				or str(ga.get("volatile", "")) != str(ea.get("volatile", "")):
				return "action[%d] got=%s exp=%s" % [i, str(ga), str(ea)]
		elif e_kind == "cure":
			if int(ga.get("status", -1)) != int(ea.get("status", -1)):
				return "action[%d] got=%s exp=%s" % [i, str(ga), str(ea)]
		elif e_kind == "end":
			if str(ga.get("volatile", "")) != str(ea.get("volatile", "")):
				return "action[%d] got=%s exp=%s" % [i, str(ga), str(ea)]
		elif e_kind == "switch" or e_kind == "drag":
			if int(ga.get("dex", -1)) != int(ea.get("dex", -1)):
				return "action[%d] got=%s exp=%s" % [i, str(ga), str(ea)]
		elif e_kind == "mega":
			if int(ga.get("pokemon_id", -1)) != int(ea.get("pokemon_id", -1)):
				return "action[%d] got=%s exp=%s" % [i, str(ga), str(ea)]

	var g_sides: Array = got.get("sides", [])
	var e_sides: Array = exp.get("sides", [])
	for s in range(2):
		var gs: Dictionary = g_sides[s]
		var es: Dictionary = e_sides[s]
		if int(gs.get("fainted_count", 0)) != int(es.get("fainted_count", 0)):
			return "side%d fainted_count got=%d exp=%d" % [s, int(gs.get("fainted_count", 0)), int(es.get("fainted_count", 0))]
		if int(gs.get("side_conditions", 0)) != int(es.get("side_conditions", 0)):
			return "side%d side_conditions got=%d exp=%d" % [s, int(gs.get("side_conditions", 0)), int(es.get("side_conditions", 0))]
		if es.has("side_condition_list"):
			var gsc: Array = gs.get("side_condition_list", [])
			var esc: Array = es.get("side_condition_list", [])
			if gsc.size() != esc.size():
				return "side%d side_condition_list got=%s exp=%s" % [s, str(gsc), str(esc)]
			for ci in range(gsc.size()):
				var gc: Dictionary = gsc[ci]
				var ec: Dictionary = esc[ci]
				if str(gc.get("name", "")) != str(ec.get("name", "")) \
					or int(gc.get("duration", -1)) != int(ec.get("duration", -1)) \
					or int(gc.get("layers", -1)) != int(ec.get("layers", -1)):
					return "side%d.side_condition_list[%d] got=%s exp=%s" % [s, ci, str(gc), str(ec)]
		if es.has("slot_conditions"):
			var gsl: Array = gs.get("slot_conditions", [])
			var esl: Array = es.get("slot_conditions", [])
			if gsl.size() != esl.size():
				return "side%d slot_conditions got=%s exp=%s" % [s, str(gsl), str(esl)]
			for si in range(gsl.size()):
				var gsd: Dictionary = gsl[si]
				var esd: Dictionary = esl[si]
				if str(gsd.get("name", "")) != str(esd.get("name", "")) \
					or int(gsd.get("duration", -1)) != int(esd.get("duration", -1)) \
					or int(gsd.get("hp", -1)) != int(esd.get("hp", -1)) \
					or int(gsd.get("starting_turn", -1)) != int(esd.get("starting_turn", -1)) \
					or int(gsd.get("ending_turn", -1)) != int(esd.get("ending_turn", -1)) \
					or int(gsd.get("move_id", -1)) != int(esd.get("move_id", -1)):
					return "side%d.slot_conditions[%d] got=%s exp=%s" % [s, si, str(gsd), str(esd)]
		if schema_version >= 4:
			if int(gs.get("pokemon_left", -1)) != int(es.get("pokemon_left", -1)):
				return "side%d pokemon_left got=%d exp=%d" % [s, int(gs.get("pokemon_left", -1)), int(es.get("pokemon_left", -1))]
			if int(gs.get("active_slot", -1)) != int(es.get("active_slot", -1)):
				return "side%d active_slot got=%d exp=%d" % [s, int(gs.get("active_slot", -1)), int(es.get("active_slot", -1))]
			var gt: Array = gs.get("team", [])
			var et: Array = es.get("team", [])
			if gt.size() != et.size():
				return "side%d.team len got=%d exp=%d" % [s, gt.size(), et.size()]
			for ti in range(gt.size()):
				var gm: Dictionary = gt[ti]
				var em: Dictionary = et[ti]
				if int(gm.get("dex", -1)) != int(em.get("dex", -1)) or int(gm.get("hp", -1)) != int(em.get("hp", -1)) \
					or int(gm.get("max_hp", -1)) != int(em.get("max_hp", -1)) or int(gm.get("status", -1)) != int(em.get("status", -1)) \
					or bool(gm.get("fainted", false)) != bool(em.get("fainted", false)):
					return "side%d.team[%d] got=%s exp=%s" % [s, ti, str(gm), str(em)]
		var gb: Dictionary = gs.get("active", {})
		var eb: Dictionary = es.get("active", {})
		for k in ["dex", "hp", "max_hp", "status", "sleep_turns_left", "toxic_stage", "item_id", "ability_id"]:
			if int(gb.get(k, -1)) != int(eb.get(k, -1)):
				return "side%d.%s got=%d exp=%d" % [s, k, int(gb.get(k, -1)), int(eb.get(k, -1))]
		if eb.has("pokemon_id") and int(gb.get("pokemon_id", -1)) != int(eb.get("pokemon_id", -1)):
			return "side%d.pokemon_id got=%d exp=%d" % [s, int(gb.get("pokemon_id", -1)), int(eb.get("pokemon_id", -1))]
		if bool(gb.get("fainted", false)) != bool(eb.get("fainted", false)):
			return "side%d.fainted got=%s exp=%s" % [s, str(gb.get("fainted")), str(eb.get("fainted"))]
		var g_vols: Array = gb.get("volatiles", [])
		var e_vols: Array = eb.get("volatiles", [])
		if g_vols.size() != e_vols.size():
			return "side%d.volatiles got=%s exp=%s" % [s, str(g_vols), str(e_vols)]
		for vi in range(g_vols.size()):
			var gv: Dictionary = g_vols[vi]
			var ev: Dictionary = e_vols[vi]
			if str(gv.get("name", "")) != str(ev.get("name", "")) \
				or int(gv.get("time", -1)) != int(ev.get("time", -1)) \
				or int(gv.get("duration", -1)) != int(ev.get("duration", -1)) \
				or ((ev.has("counter") or gv.has("counter")) and int(gv.get("counter", -1)) != int(ev.get("counter", -1))) \
				or ((ev.has("hp") or gv.has("hp")) and int(gv.get("hp", -1)) != int(ev.get("hp", -1))) \
				or ((ev.has("layers") or gv.has("layers")) and int(gv.get("layers", -1)) != int(ev.get("layers", -1))):
				return "side%d.volatiles[%d] got=%s exp=%s" % [s, vi, str(gv), str(ev)]
		var g_pp: Array = gb.get("moves_pp", [])
		var e_pp: Array = eb.get("moves_pp", [])
		if g_pp.size() != e_pp.size():
			return "side%d.moves_pp got=%s exp=%s" % [s, str(g_pp), str(e_pp)]
		for pi in range(g_pp.size()):
			if int(g_pp[pi]) != int(e_pp[pi]):
				return "side%d.moves_pp[%d] got=%d exp=%d" % [s, pi, int(g_pp[pi]), int(e_pp[pi])]
		if eb.has("moves"):
			var g_mv: Array = gb.get("moves", [])
			var e_mv: Array = eb.get("moves", [])
			if g_mv.size() != e_mv.size():
				return "side%d.moves got=%s exp=%s" % [s, str(g_mv), str(e_mv)]
			for mi in range(g_mv.size()):
				if int(g_mv[mi]) != int(e_mv[mi]):
					return "side%d.moves[%d] got=%d exp=%d" % [s, mi, int(g_mv[mi]), int(e_mv[mi])]
		if eb.has("stats"):
			var g_st: Dictionary = gb.get("stats", {})
			var e_st: Dictionary = eb.get("stats", {})
			for sk in ["atk", "def", "spa", "spd", "spe"]:
				if int(g_st.get(sk, -1)) != int(e_st.get(sk, -1)):
					return "side%d.stats.%s got=%d exp=%d" % [s, sk, int(g_st.get(sk, -1)), int(e_st.get(sk, -1))]
		var g_boosts: Dictionary = gb.get("boosts", {})
		var e_boosts: Dictionary = eb.get("boosts", {})
		for bk in ["atk", "def", "spa", "spd", "spe", "accuracy", "evasion"]:
			if int(g_boosts.get(bk, 0)) != int(e_boosts.get(bk, 0)):
				return "side%d.boosts.%s got=%d exp=%d" % [s, bk, int(g_boosts.get(bk, 0)), int(e_boosts.get(bk, 0))]
		var g_types: Array = gb.get("types", [])
		var e_types: Array = eb.get("types", [])
		if g_types.size() != e_types.size():
			return "side%d.types got=%s exp=%s" % [s, str(g_types), str(e_types)]
		for ti in range(g_types.size()):
			if str(g_types[ti]) != str(e_types[ti]):
				return "side%d.types[%d] got=%s exp=%s" % [s, ti, str(g_types[ti]), str(e_types[ti])]

	var gf: Dictionary = got.get("field", {})
	var ef: Dictionary = exp.get("field", {})
	for fk in ["weather_id", "weather_turns", "terrain_id", "terrain_turns", "pseudo_weather_count"]:
		if int(gf.get(fk, 0)) != int(ef.get(fk, 0)):
			return "field.%s got=%d exp=%d" % [fk, int(gf.get(fk, 0)), int(ef.get(fk, 0))]
	if ef.has("pseudo_weather_list"):
		var gpw: Array = gf.get("pseudo_weather_list", [])
		var epw: Array = ef.get("pseudo_weather_list", [])
		if gpw.size() != epw.size():
			return "field.pseudo_weather_list got=%s exp=%s" % [str(gpw), str(epw)]
		for pwi in range(gpw.size()):
			var gp: Dictionary = gpw[pwi]
			var ep: Dictionary = epw[pwi]
			if str(gp.get("name", "")) != str(ep.get("name", "")) \
				or int(gp.get("duration", -1)) != int(ep.get("duration", -1)):
				return "field.pseudo_weather_list[%d] got=%s exp=%s" % [pwi, str(gp), str(ep)]
	return ""


func _test_synthetic_parity_flow() -> bool:
	# Self-contained synthetic end-to-end turn flow (runs on CI without PokéAPI data cache)
	var sp_fn := func(dex: int) -> Dictionary:
		if dex == 9901:
			return {"dex": 9901, "base_stats": {"hp": 80, "atk": 120, "def": 80, "spa": 60, "spd": 80, "spe": 100}, "types": ["fighting"], "weight_hg": 500}
		return {"dex": 9902, "base_stats": {"hp": 80, "atk": 90, "def": 80, "spa": 90, "spd": 80, "spe": 100}, "types": ["normal"], "weight_hg": 500}
	var mv_fn := func(mid: int) -> Dictionary:
		if mid == 9501:
			return {"id": 9501, "type": "fighting", "damage_class": "physical", "power": 80, "accuracy": 100, "pp": 15, "priority": 0, "meta": {"crit_rate": 0}}
		return {"id": 9502, "type": "normal", "damage_class": "physical", "power": 40, "accuracy": 100, "pp": 30, "priority": 1, "meta": {"crit_rate": 0}}

	# Side 1 uses +1 priority move first despite tied speed, then Side 0 counters with 2x STAB Fighting
	var rng := BattleRandomRef.create_policy({"accuracy_mode": "always", "crit_mode": "never", "damage_roll": 100, "speed_tie": 0})
	var b := BattleStateRef.new(rng, AssetDBRef.DEFAULT_CACHE_DIR, sp_fn, mv_fn)
	b.setup_sides(
		[{"dex": 9901, "level": 50, "moves": [9501]}],
		[{"dex": 9902, "level": 50, "moves": [9502]}]
	)
	var snap := b.run_turn("move 1", "move 1")
	var acts: Array = snap["action_order"]
	if acts.size() != 2 or int(acts[0]["side"]) != 1 or int(acts[1]["side"]) != 0:
		push_error("battle_parity_test: synthetic priority order failed: %s" % str(acts))
		return false
	if int(snap["sides"][1]["active"]["hp"]) >= int(snap["sides"][1]["active"]["max_hp"]):
		push_error("battle_parity_test: synthetic damage not applied")
		return false
	if not rng.unforced_draws.is_empty():
		push_error("battle_parity_test: synthetic scenario recorded unforced draws: %s" % str(rng.unforced_draws))
		return false
	return true


func _test_unforced_draw_reported() -> bool:
	# Item 96 gap 13: policy omitting crit_mode makes parity check report unforced draw "crit".
	var sp_fn := func(dex: int) -> Dictionary:
		return {"dex": dex, "base_stats": {"hp": 80, "atk": 100, "def": 80, "spa": 80, "spd": 80, "spe": 100}, "types": ["normal"], "weight_hg": 500}
	var mv_fn := func(mid: int) -> Dictionary:
		return {"id": mid, "type": "normal", "damage_class": "physical", "power": 50, "accuracy": 100, "pp": 20, "priority": 0, "meta": {"crit_rate": 0}}
	var rng := BattleRandomRef.create_policy({"accuracy_mode": "always", "damage_roll": 100, "speed_tie": 0})
	var b := BattleStateRef.new(rng, AssetDBRef.DEFAULT_CACHE_DIR, sp_fn, mv_fn)
	b.setup_sides([{"dex": 9901, "level": 50, "moves": [9501]}], [{"dex": 9902, "level": 50, "moves": [9501]}])
	b.run_turn("move 1", "move 1")
	var unforced_err: String = "" if rng.unforced_draws.is_empty() else ("unforced draws: %s" % str(rng.unforced_draws))
	if unforced_err == "" or not rng.unforced_draws.has(BattleRandomRef.DRAW_CRIT):
		push_error("battle_parity_test: expected unforced crit draw to be reported, got %s" % str(rng.unforced_draws))
		return false
	return true


func _test_sequence_unforced_and_leftover() -> bool:
	var rng_scr: GDScript = BattleRandomRef
	if not rng_scr.get_script_method_list().any(func(m): return str(m.get("name", "")) == "create_sequence"):
		push_error("battle_parity_test: missing BattleRandom.create_sequence")
		return false
	var r1: RefCounted = rng_scr.call("create_sequence", [{"d": "damage_roll", "v": 95}], 0)
	if int(r1.damage_roll()) != 95 or not (r1.call("leftover_draws") as Array).is_empty() or not r1.unforced_draws.is_empty():
		push_error("battle_parity_test: sequence exact draw failed")
		return false
	# Missing draw -> unforced
	r1.damage_roll()
	if r1.unforced_draws.is_empty():
		push_error("battle_parity_test: sequence mode failed to report unforced draw")
		return false
	# Extra unused draw -> leftover
	var r2: RefCounted = rng_scr.call("create_sequence", [{"d": "damage_roll", "v": 90}, {"d": "speed_tie", "v": 0}], 0)
	r2.damage_roll()
	var left: Array = r2.call("leftover_draws")
	if left.size() != 1 or str((left[0] as Dictionary).get("d", "")) != "speed_tie":
		push_error("battle_parity_test: sequence mode leftover_draws mismatch: %s" % str(left))
		return false
	# Unknown roll name -> rejected (F128)
	if BattleRandomRef.is_known_draw("bogus_roll"):
		push_error("battle_parity_test: is_known_draw accepted bogus_roll")
		return false
	var r3: RefCounted = rng_scr.call("create_sequence", [{"d": "bogus_roll", "v": 1}], 0)
	if r3.unforced_draws.is_empty():
		push_error("battle_parity_test: sequence mode failed to reject unknown roll name")
		return false
	return true


func _test_item_coverage_sweep() -> bool:
	# §3.4 final sweep: every one of the 292 items in battle_item_meta_gen8.json is in 10a+10b+11a+11b+160 (282) or Slice 12 overlay-only (10).
	if not FileAccess.file_exists(ITEM_META_PATH):
		push_error("battle_parity_test: item sweep missing %s" % ITEM_META_PATH); return false
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(ITEM_META_PATH))
	var items_map: Variant = (doc as Dictionary).get("items", {}) if doc is Dictionary else {}
	if not (items_map is Dictionary):
		push_error("battle_parity_test: item sweep invalid item-meta JSON"); return false
	var meta_ids: Dictionary = {}
	for k in (items_map as Dictionary).keys(): meta_ids[int(k)] = true
	var impl: Dictionary = {}
	var later: Dictionary = {}
	var overlay: Dictionary = {}
	for grp in [SLICE10A_ITEM_IDS, SLICE10B_ITEM_IDS, SLICE11A_ITEM_IDS, SLICE11B_ITEM_IDS, ITEM160_ITEM_IDS]:
		for iid_v in grp:
			var iid: int = int(iid_v)
			if impl.has(iid): push_error("battle_parity_test: item sweep duplicate #%d" % iid); return false
			impl[iid] = true
	for iid in DEFERRED_ITEM_IDS_11B:
		if impl.has(iid) or later.has(iid): push_error("battle_parity_test: item sweep overlap #%d" % iid); return false
		later[iid] = true
	for iid in OVERLAY_ONLY_ITEM_IDS:
		if impl.has(iid) or later.has(iid) or overlay.has(iid): push_error("battle_parity_test: item sweep overlay overlap #%d" % iid); return false
		overlay[iid] = true
	if impl.size() != 282 or later.size() != 0 or overlay.size() != 10 or meta_ids.size() != 292:
		push_error("battle_parity_test: item sweep counts impl=%d later=%d overlay=%d meta=%d (exp 282/0/10/292)" % [impl.size(), later.size(), overlay.size(), meta_ids.size()]); return false
	for iid in meta_ids.keys():
		if not impl.has(iid) and not later.has(iid) and not overlay.has(iid): push_error("battle_parity_test: item sweep uncovered meta #%d" % int(iid)); return false
	for grp in [impl, later, overlay]:
		for iid in (grp as Dictionary).keys():
			if not meta_ids.has(iid): push_error("battle_parity_test: item sweep #%d missing from meta" % int(iid)); return false
	print("items %d/%d (%d overlay-only: Slice 12)" % [impl.size(), impl.size() + later.size(), overlay.size()])
	return true


func _test_ability_coverage_sweep() -> bool:
	# §3.3 sweep: every one of the 254 abilities is implemented across Items 111–116 (254/254).
	if not FileAccess.file_exists(ABILITY_META_PATH):
		push_error("battle_parity_test: ability sweep missing %s" % ABILITY_META_PATH); return false
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(ABILITY_META_PATH))
	var abs_map: Variant = (doc as Dictionary).get("abilities", {}) if doc is Dictionary else {}
	if not (abs_map is Dictionary):
		push_error("battle_parity_test: ability sweep invalid ability-meta JSON"); return false
	var meta_ids: Dictionary = {}
	for k in (abs_map as Dictionary).keys(): meta_ids[int(k)] = true
	var impl: Dictionary = {}
	var later: Dictionary = {}
	for grp in [SLICE7_ABILITY_92_IDS, SLICE7_ABILITY_NOOP_14_IDS, ITEM112_ABILITY_IDS, ITEM113_ABILITY_IDS, ITEM114_ABILITY_IDS, ITEM115_ABILITY_IDS, ITEM116_ABILITY_IDS]:
		for aid_v in grp:
			var aid: int = int(aid_v)
			if impl.has(aid): push_error("battle_parity_test: ability sweep duplicate #%d" % aid); return false
			impl[aid] = true
	for grp in [DEFERRED_ABILITY_IDS_5A]:
		for aid_v in grp:
			var aid: int = int(aid_v)
			if impl.has(aid) or later.has(aid): push_error("battle_parity_test: ability sweep overlap #%d" % aid); return false
			later[aid] = true
	if impl.size() != 254 or later.size() != 0:
		push_error("battle_parity_test: ability sweep counts impl=%d later=%d (exp 254/0)" % [impl.size(), later.size()]); return false
	for aid in meta_ids.keys():
		if not impl.has(aid) and not later.has(aid): push_error("battle_parity_test: ability sweep uncovered meta #%d" % int(aid)); return false
	for aid in impl.keys():
		if not meta_ids.has(aid): push_error("battle_parity_test: ability sweep impl #%d missing from meta" % int(aid)); return false
	for aid in later.keys():
		if not meta_ids.has(aid): push_error("battle_parity_test: ability sweep later #%d missing from meta" % int(aid)); return false
	if AssetDBRef.is_data_ready():
		var pack_ids: Dictionary = {}
		var add_sp := func(d: Dictionary) -> void:
			for a in (d.get("abilities", []) as Array):
				if int(a) > 0: pack_ids[int(a)] = true
			if int(d.get("hidden_ability_id", 0)) > 0: pack_ids[int(d["hidden_ability_id"])] = true
		for dex in range(1, 906):
			var sp: Dictionary = AssetDBRef.species(dex)
			add_sp.call(sp)
			for mf in (sp.get("mega_forms", []) as Array):
				if mf is Dictionary and int((mf as Dictionary).get("ability_id", 0)) > 0: pack_ids[int((mf as Dictionary)["ability_id"])] = true
		for fdex in [678, 876, 902]: add_sp.call(AssetDBRef.species(fdex, "female"))
		for bf in AssetDBRef.battle_forms().values():
			if bf is Dictionary: add_sp.call(bf as Dictionary)
		if pack_ids.size() != impl.size() + later.size():
			push_error("battle_parity_test: ability sweep pack count %d != %d" % [pack_ids.size(), impl.size() + later.size()]); return false
		for aid in pack_ids.keys():
			if not impl.has(aid) and not later.has(aid): push_error("battle_parity_test: ability sweep uncovered pack #%d" % int(aid)); return false
	print("abilities %d/%d" % [impl.size(), impl.size() + later.size()])
	return true


func _test_move_coverage_sweep() -> bool:
	# §3.4 final sweep: every move 1..850 in meta (and pack when cache ready) is implemented (778/778).
	if not FileAccess.file_exists(MOVE_META_PATH):
		push_error("battle_parity_test: sweep missing %s" % MOVE_META_PATH)
		return false
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(MOVE_META_PATH))
	var moves_map: Variant = (doc as Dictionary).get("moves", {}) if doc is Dictionary else {}
	if not (moves_map is Dictionary):
		push_error("battle_parity_test: sweep invalid move-meta JSON")
		return false
	var meta_ids: Dictionary = {}
	for k in (moves_map as Dictionary).keys():
		meta_ids[int(k)] = true
	var impl: Dictionary = {}
	var s3a: Dictionary = _slice3a_target_move_ids()
	if s3a.size() != 389:
		push_error("battle_parity_test: sweep expected 389 slice3a moves, got %d" % s3a.size())
		return false
	for mid in s3a.keys():
		impl[int(mid)] = true
	var groups: Array = [
		[165], SLICE3B_MOVE_IDS, SLICE3C_MOVE_IDS, SLICE4_MOVE_IDS, SLICE5A_MOVE_IDS,
		SLICE5B1_MOVE_IDS, SLICE5B2_MOVE_IDS, SLICE6A_MOVE_IDS, SLICE6B_MOVE_IDS, SLICE7_MOVE_IDS, SLICE9_MOVE_IDS, SLICE10A_MOVE_IDS, SLICE10B_MOVE_IDS, SLICE11A_MOVE_IDS, SLICE11B_MOVE_IDS,
	]
	for grp in groups:
		for mid_v in grp:
			var mid: int = int(mid_v)
			if impl.has(mid):
				push_error("battle_parity_test: sweep duplicate implemented move #%d" % mid)
				return false
			impl[mid] = true
	var deferred: Dictionary = {}
	for mid in DEFERRED_MOVE_IDS_5A:
		if impl.has(mid) or deferred.has(mid):
			push_error("battle_parity_test: sweep overlap/duplicate deferred move #%d" % mid)
			return false
		deferred[mid] = true
	if impl.size() != 778 or deferred.size() != 0:
		push_error("battle_parity_test: sweep counts got impl=%d deferred=%d (exp 778/0)" % [impl.size(), deferred.size()])
		return false
	for mid in meta_ids.keys():
		if not impl.has(mid) and not deferred.has(mid):
			push_error("battle_parity_test: sweep uncovered meta move #%d" % int(mid))
			return false
	for mid in impl.keys():
		if not meta_ids.has(mid):
			push_error("battle_parity_test: sweep implemented move #%d missing from meta" % int(mid))
			return false
	for mid in deferred.keys():
		if not meta_ids.has(mid):
			push_error("battle_parity_test: sweep deferred move #%d missing from meta" % int(mid))
			return false
	if AssetDBRef.is_data_ready():
		var pack_count: int = 0
		for mid in range(1, 851):
			if not AssetDBRef.move(mid).is_empty():
				pack_count += 1
				if not impl.has(mid) and not deferred.has(mid):
					push_error("battle_parity_test: sweep uncovered pack move #%d" % mid)
					return false
		if pack_count != impl.size() + deferred.size():
			push_error("battle_parity_test: sweep pack count %d != %d" % [pack_count, impl.size() + deferred.size()])
			return false
	print("moves %d/%d" % [impl.size(), impl.size() + deferred.size()])
	return true
