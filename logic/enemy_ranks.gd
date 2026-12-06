extends RefCounted
## Boss / elite enemy types (data/combat/enemy_ranks.json). Pure data lookups, no nodes.

const PATH := "res://data/combat/enemy_ranks.json"

static var _cache = null


static func data() -> Dictionary:
	if _cache == null:
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		_cache = parsed if parsed is Dictionary else {}
	return _cache


static func boss_types() -> Array:
	return Array(data().get("boss_types", []))


static func elite_types() -> Array:
	return Array(data().get("elite_types", []))


static func is_boss_type(enemy_type: String) -> bool:
	return boss_types().has(enemy_type)


## A boss counts as an elite too.
static func is_elite_type(enemy_type: String) -> bool:
	return is_boss_type(enemy_type) or elite_types().has(enemy_type)
