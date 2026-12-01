class_name Mints
extends RefCounted
## game/creatures/mints.gd — 21 Nature Mints (items 1289..1309) (Item 118, §5.3; Decision 83)

const AssetDBRef := preload("res://rom/asset_db.gd")
# Item ID (1289..1309) -> Stats nature ID (0..24), NATURE_STAT_ORDER = ["atk","def","spe","spa","spd"].
const MINT_TO_NATURE: Dictionary = {
	1289: 1, 1290: 3, 1291: 4, 1292: 2, 1293: 5, 1294: 8, 1295: 9,
	1296: 7, 1297: 15, 1298: 16, 1299: 19, 1300: 17, 1301: 20, 1302: 21,
	1303: 23, 1304: 22, 1305: 10, 1306: 11, 1307: 13, 1308: 14, 1309: 12,
}

static func is_mint_item(item_id: int) -> bool:
	return MINT_TO_NATURE.has(item_id)

static func nature_for_mint(item_id: int) -> int:
	return int(MINT_TO_NATURE.get(item_id, -1))

static func apply_mint(pokemon: RefCounted, item_id: int, bag: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var target_nid := nature_for_mint(item_id)
	if target_nid < 0:
		return {"ok": false, "reason": "not_a_mint", "mint_nature": int(pokemon.mint_nature), "original_nature": int(pokemon.original_nature), "consumed": false}
	var req_bag := bool(opts.get("require_in_bag", false)) or not bag.is_empty()
	var key: Variant = item_id if bag.has(item_id) else (str(item_id) if bag.has(str(item_id)) else null)
	if req_bag and (key == null or int(bag[key]) <= 0):
		return {"ok": false, "reason": "not_in_bag", "mint_nature": int(pokemon.mint_nature), "original_nature": int(pokemon.original_nature), "consumed": false}
	if int(pokemon.mint_nature) == target_nid:
		return {"ok": false, "reason": "already_applied", "mint_nature": int(pokemon.mint_nature), "original_nature": int(pokemon.original_nature), "consumed": false}
	pokemon.mint_nature = target_nid # original_nature is preserved unchanged.
	pokemon.recalc_stats(opts.get("species_data", {}), str(opts.get("cache_dir", AssetDBRef.DEFAULT_CACHE_DIR)))
	var consumed := false
	if req_bag and key != null:
		bag[key] = int(bag[key]) - 1
		consumed = true
	return {"ok": true, "reason": "", "mint_nature": int(pokemon.mint_nature), "original_nature": int(pokemon.original_nature), "consumed": consumed}
