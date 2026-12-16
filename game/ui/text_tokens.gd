class_name TextTokens
extends RefCounted

## game/ui/text_tokens.gd — Runtime Text Token Resolver (Item 89 / F113)
## Contract: docs/agent_execution_guide.md §4 (Item 89), §13 (no Nintendo names in repo)
##
## Replaces numeric tokens in player-facing text at runtime using AssetDB:
##   {species:<dex>} -> AssetDB.display_name("species", dex), or "Pokémon" when cache absent
##   {item:<id>}     -> AssetDB.display_name("item", id)
##   {items:<id>}    -> pluralized AssetDB.display_name("item", id)
##   {move:<id>}     -> AssetDB.display_name("move", id)
##   {ability:<id>}  -> AssetDB.display_name("ability", id)

const AssetDB := preload("res://rom/asset_db.gd")

static var _token_regex: RegEx = null

static func _get_regex() -> RegEx:
	if _token_regex == null:
		_token_regex = RegEx.new()
		_token_regex.compile("\\{(species|items?|move|ability):(\\d+)\\}")
	return _token_regex

static func _pluralize_item_name(raw_name: String) -> String:
	var s := raw_name.strip_edges()
	if s.is_empty():
		return raw_name
	var lower := s.to_lower()
	if lower.ends_with("y") and s.length() >= 2:
		var prev := lower.substr(s.length() - 2, 1)
		if prev >= "a" and prev <= "z" and not (prev in ["a", "e", "i", "o", "u"]):
			return s.substr(0, s.length() - 1) + "ies"
	if lower.ends_with("s") or lower.ends_with("x") or lower.ends_with("ch") or lower.ends_with("sh"):
		return s + "es"
	return s + "s"

static func resolve(text: String, cache_dir: String = AssetDB.DEFAULT_CACHE_DIR) -> String:
	if text.is_empty() or not text.contains("{"):
		return text
	var rx := _get_regex()
	var matches := rx.search_all(text)
	if matches.is_empty():
		return text
	var out := ""
	var cursor := 0
	for m in matches:
		var start_idx := m.get_start()
		var end_idx := m.get_end()
		out += text.substr(cursor, start_idx - cursor)
		var kind := m.get_string(1)
		var obj_id := m.get_string(2).to_int()
		var lookup_kind := "item" if kind == "items" else kind
		var resolved := AssetDB.display_name(lookup_kind, obj_id, cache_dir)
		if kind == "species" and resolved.begins_with("#"):
			resolved = "Pokémon"
		elif kind == "items":
			resolved = _pluralize_item_name(resolved)
		out += resolved
		cursor = end_idx
	out += text.substr(cursor)
	return out

static func resolve_lines(lines: Array, cache_dir: String = AssetDB.DEFAULT_CACHE_DIR) -> Array[String]:
	var out: Array[String] = []
	for lv in lines:
		out.append(resolve(str(lv), cache_dir))
	return out
