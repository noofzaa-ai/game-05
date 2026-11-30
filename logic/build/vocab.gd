extends RefCounted
## Build system vocabulary (docs/adr/0002-build-system.md): every word that data/build/ may use and that code in
## logic/build/ implements. A word not listed here is a load error (logic/build/build_data.gd).
## Content words that need no code (the tag list, kits, cards) live in data/build/ instead.
## Pure rules: no nodes, no client, no GameState.

## Damage types in their fixed processing order (every loop over types uses this order, so results never depend on
## dictionary order). Physical is mitigated by defense, the four elements by resist.
const DAMAGE_TYPES: Array[String] = ["physical", "fire", "frost", "storm", "blight"]
const ELEMENTS: Array[String] = ["fire", "frost", "storm", "blight"]

## Pseudo-tags derived by code, never authored on a skill: `damaging` (the skill has a damage payload) and
## `triggered` (the cast came from a Trigger rune). Runes and mods may still name them.
const DERIVED_TAGS: Array[String] = ["damaging", "triggered"]

## Delivery = how a skill reaches its targets. Each lists its required and optional numeric params.
const DELIVERIES := {
	"melee_arc": {"required": ["range", "arc_deg"], "optional": ["max_targets"]},
	"projectile": {"required": ["range", "speed"], "optional": ["count", "pierce", "chain", "spread_deg"]},
	"area": {"required": ["radius"], "optional": ["range", "delay", "max_targets"]},
	"ground_zone": {"required": ["radius", "range", "duration", "pulse"], "optional": ["max_targets"]},
	"self_buff": {"required": ["duration"], "optional": []},
	"ally_buff": {"required": ["range", "duration"], "optional": ["targets"]},
}
## Deliveries that never hit enemies (no damage payload allowed).
const BUFF_DELIVERIES: Array[String] = ["self_buff", "ally_buff"]

## Weapon requirement of a skill. `none` = any hero, `weapon` = any held weapon; the rest must be a kit tag.
const REQUIRES: Array[String] = ["none", "weapon", "melee", "two_hand", "shield", "bow", "focus"]
const KIT_TAGS: Array[String] = ["melee", "two_hand", "shield", "bow", "focus"]

## Rune categories and their application stage (design v1 4.2 / v3: Shape -> Element -> Power/Tempo -> Affliction ->
## Ward -> Trigger). Power and Tempo share a stage; inside a stage the category order below breaks the tie.
const RUNE_STAGE := {"shape": 0, "element": 1, "power": 2, "tempo": 2, "affliction": 3, "ward": 4, "trigger": 5}
const RUNE_CATEGORIES: Array[String] = ["shape", "element", "power", "tempo", "affliction", "ward", "trigger"]

## Modifier language (logic/build/modifiers.gd). stat -> allowed kinds. A mod targets TAGS, never a skill id.
## convert / gain_as take from/to/value and no kind; resist / penetration need a damage `type`.
const STATS := {
	"damage": ["increased", "more"],
	"crit_chance": ["add"],
	"crit_damage": ["add"],
	"cooldown": ["increased", "more"],
	"area": ["increased", "more"],
	"duration": ["increased", "more"],
	"max_hp": ["add", "increased", "more"],
	"defense": ["add", "increased", "more"],
	"resist": ["add"],
	"penetration": ["add"],
	"damage_taken": ["increased", "more"],
	"ailment_chance": ["add"],
	"convert": [],
	"gain_as": [],
}
const TYPED_STATS: Array[String] = ["resist", "penetration"]
const MOD_FIELDS: Array[String] = ["stat", "kind", "value", "tags", "not_tags", "type", "from", "to"]

## Rune structural operations. op -> categories allowed to use it and its fields (name -> value kind).
## Field kinds: int, num, tags, delivery, params, ailment, event.
const OPS := {
	"add_projectiles": {"categories": ["shape"], "fields": {"value": "int"}},
	"add_pierce": {"categories": ["shape"], "fields": {"value": "int"}},
	"add_chain": {"categories": ["shape"], "fields": {"value": "int"}},
	"add_tags": {"categories": ["shape", "element", "affliction", "ward"], "fields": {"tags": "tags"}},
	"set_delivery": {"categories": ["shape"], "fields": {"delivery": "delivery", "params": "params"}},
	"repeat": {"categories": ["tempo"], "fields": {"count": "int", "value": "num"}},
	"cooldown_mul": {"categories": ["power", "tempo", "ward"], "fields": {"value": "num"}},
	"cannot_crit": {"categories": ["power"], "fields": {}},
	"ailment": {"categories": ["affliction"], "fields": {"type": "ailment", "chance": "num", "value": "num"}},
	"leech": {"categories": ["ward"], "fields": {"value": "num"}},
	"shield_on_cast": {"categories": ["ward"], "fields": {"value": "num"}},
	"knockback": {"categories": ["ward"], "fields": {"value": "num"}},
	"trigger": {"categories": ["trigger"], "fields": {"event": "event"}},
}

const AILMENTS: Array[String] = ["bleed", "burn", "chill", "shock", "poison"]
const TRIGGER_EVENTS: Array[String] = ["crit", "kill", "evade", "hurt", "ailment", "ally_cast"]

## Round tree.
const NODE_KINDS: Array[String] = ["start", "small", "notable", "keystone", "connector"]
const AXES: Array[String] = ["might", "arcana", "spirit", "grace"]
