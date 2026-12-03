class_name OverworldAbilities
extends RefCounted

## game/encounters/overworld_abilities.gd — Gen VIII Overworld Encounter Abilities (Item 131, Phase 6 P6-1)
## Contract: docs/implementation_plan_battle_engine.md:257-258,
##           docs/implementation_plan_encounters_and_catching.md §4.3.
## All 26 ability IDs trigger from party slot 0 even if fainted (Bulbapedia Gen VIII).
## Numeric PokéAPI ability IDs only — zero Nintendo/Showdown names.

const ALL_OVERWORLD_ABILITY_IDS: Array[int] = [
	1, 8, 9, 14, 18, 21, 22, 28, 31, 35, 42, 46, 51,
	55, 56, 60, 68, 71, 72, 73, 81, 95, 99, 114, 139, 151,
]

## Step-rate x2.0 abilities (Gen VIII / step-grass tuning)
const RATE_BOOST_ABILITIES: Array[int] = [35, 71, 99]
const RATE_BOOST_MULT: float = 2.0

## Step-rate x0.5 abilities (step-grass tuning per Phase 6 plan §4.3)
const RATE_DROP_ABILITIES: Array[int] = [1, 73, 95, 151]
const RATE_DROP_MULT: float = 0.5

## Overworld weather rate x0.5 abilities
const WEATHER_RATE_DROP_ABILITIES: Dictionary = {
	8: "sandstorm",
	81: "hail",
}

## Gen VIII Sword/Shield 51% type-lure abilities
const TYPE_LURE_ABILITIES: Dictionary = {
	9: "electric",
	18: "fire",
	31: "electric",
	42: "steel",
	114: "water",
	139: "grass",
}
const TYPE_LURE_CHANCE: float = 0.51

## Wild instance modifier abilities
const ABILITY_HELD_ITEM_BOOST: int = 14
const ABILITY_NATURE_LOCK: int = 28
const ABILITY_GENDER_LURE: int = 56
const GENDER_LURE_CHANCE: float = 2.0 / 3.0

const HELD_ITEM_COMMON_BASE: float = 0.50
const HELD_ITEM_RARE_BASE: float = 0.05
const HELD_ITEM_COMMON_BOOSTED: float = 0.60
const HELD_ITEM_RARE_BOOSTED: float = 0.20

## Deferred fishing bite-rate hooks (no-op on tall grass & haunted interiors)
const FISHING_BITE_ABILITIES: Array[int] = [21, 60]
const FISHING_BITE_MULT: float = 2.0

## Explicit Gen VIII SwSh no-ops (no encounter suppression or level override)
const GEN8_NOOP_ABILITIES: Array[int] = [22, 46, 51, 55, 68, 72]


static func is_registered(ability_id: int) -> bool:
	return ALL_OVERWORLD_ABILITY_IDS.has(ability_id)


static func extract_lead_context(step_ctx: Dictionary) -> Dictionary:
	var lead_ability_id: int = int(step_ctx.get("lead_ability_id", 0))
	var lead_original_nature: int = int(step_ctx.get("lead_original_nature", -1))
	var lead_gender: int = int(step_ctx.get("lead_gender", 0))
	var lead_party_level: int = int(step_ctx.get("lead_party_level", 1))

	var lp: Variant = step_ctx.get("lead_pokemon", null)
	if lp is Dictionary:
		var d: Dictionary = lp
		if d.has("ability_id"):
			lead_ability_id = int(d["ability_id"])
		if d.has("original_nature"):
			lead_original_nature = int(d["original_nature"])
		if d.has("gender"):
			lead_gender = int(d["gender"])
		if d.has("level"):
			lead_party_level = int(d["level"])
	elif lp is Object:
		var o: Object = lp
		if "ability_id" in o:
			lead_ability_id = int(o.get("ability_id"))
		if "original_nature" in o:
			lead_original_nature = int(o.get("original_nature"))
		if "gender" in o:
			lead_gender = int(o.get("gender"))
		if "level" in o:
			lead_party_level = int(o.get("level"))

	return {
		"lead_ability_id": lead_ability_id,
		"lead_original_nature": lead_original_nature,
		"lead_gender": lead_gender,
		"lead_party_level": maxi(1, lead_party_level),
	}


static func extract_lead_ability_id(step_ctx: Dictionary) -> int:
	return int(extract_lead_context(step_ctx).get("lead_ability_id", 0))


static func encounter_rate_multiplier(lead_ability_id: int, step_ctx: Dictionary = {}) -> float:
	if bool(step_ctx.get("is_fishing", false)):
		return FISHING_BITE_MULT if FISHING_BITE_ABILITIES.has(lead_ability_id) else 1.0
	if RATE_BOOST_ABILITIES.has(lead_ability_id):
		return RATE_BOOST_MULT
	if RATE_DROP_ABILITIES.has(lead_ability_id):
		return RATE_DROP_MULT
	if WEATHER_RATE_DROP_ABILITIES.has(lead_ability_id):
		var weather := str(step_ctx.get("overworld_weather", "")).strip_edges().to_lower()
		if weather == str(WEATHER_RATE_DROP_ABILITIES[lead_ability_id]):
			return RATE_DROP_MULT
	return 1.0


static func type_lure_for_ability(lead_ability_id: int) -> String:
	return str(TYPE_LURE_ABILITIES.get(lead_ability_id, ""))


static func build_wild_gen_opts(
	lead_ability_id: int,
	lead_ctx: Dictionary,
	wild_species_data: Dictionary,
	rng: RandomNumberGenerator,
	base_opts: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = base_opts.duplicate(false)
	# Ability #28: 100% match lead's original_nature (ignores mint_nature; fainted lead works).
	if lead_ability_id == ABILITY_NATURE_LOCK and not out.has("nature"):
		var orig_nat := int(lead_ctx.get("lead_original_nature", -1))
		if orig_nat >= 0 and orig_nat <= 24:
			out["nature"] = orig_nat
	# Ability #56: 2/3 chance to force opposite gender when lead is gendered (1|2) and wild is dual-gender (1..7).
	if lead_ability_id == ABILITY_GENDER_LURE and not out.has("gender"):
		var lead_g := int(lead_ctx.get("lead_gender", 0))
		var gr := int(wild_species_data.get("gender_rate", 4))
		if (lead_g == 1 or lead_g == 2) and gr >= 1 and gr <= 7:
			var r := rng if rng != null else RandomNumberGenerator.new()
			if rng == null:
				r.randomize()
			if r.randf() < GENDER_LURE_CHANCE:
				out["gender"] = 2 if lead_g == 1 else 1
	# Ability #14: raises wild held-item chances from 50%/5% to 60%/20%.
	if lead_ability_id == ABILITY_HELD_ITEM_BOOST:
		out["wild_held_item_boost"] = true
	return out


static func roll_wild_held_item(held_item_table: Dictionary, boosted: bool, rng: RandomNumberGenerator) -> int:
	if held_item_table.is_empty():
		return 0
	var always_id := int(held_item_table.get("always", 0))
	if always_id > 0:
		return always_id
	var common_id := int(held_item_table.get("common", 0))
	var rare_id := int(held_item_table.get("rare", 0))
	if common_id <= 0 and rare_id <= 0:
		return 0
	var common_p := HELD_ITEM_COMMON_BOOSTED if boosted else HELD_ITEM_COMMON_BASE
	var rare_p := HELD_ITEM_RARE_BOOSTED if boosted else HELD_ITEM_RARE_BASE
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var u := r.randf()
	if common_id > 0 and rare_id > 0:
		if u < common_p:
			return common_id
		if u < common_p + rare_p:
			return rare_id
		return 0
	if common_id > 0:
		return common_id if u < common_p else 0
	return rare_id if u < rare_p else 0
