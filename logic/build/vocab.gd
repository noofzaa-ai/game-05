extends RefCounted
## Build system vocabulary (docs/adr/0002-build-system.md): every word that data/build/ may use and that code in
## logic/build/ implements. A word not listed here is a load error (logic/build/build_data.gd).
## Content words that need no code (the tag list, kits, cards) live in data/build/ instead.
## Pure rules: no nodes, no client, no GameState.

## Damage types = ELEMENTS (Boss 2026-12-01: physical is NOT an element). `neutral` = no element (a plain hit). Fixed
## processing order: every loop over types uses this order, so results never depend on dictionary order; conversion
## only goes forward along it (neutral -> fire -> frost -> storm -> blight). This is the DEFAULT list: the authoritative
## one is data/build/rules.json damage.types (adding an element = a data change: rules + tags.json + client colours).
## Element only drives pair C (element bonus vs element resist), ailments and tags; toughness is DEF / MDEF by set.
const DAMAGE_TYPES: Array[String] = ["neutral", "fire", "frost", "storm", "blight"]
const NEUTRAL := "neutral"

## Stat SETS (Boss 2026-12-01, damage model v2): which attack/defence pair a hit uses. PIERCE IS ONE STAT (Boss
## 2026-12-08, item slots v2): `pen` works against DEF on a physical hit and against MDEF on a magic hit (no MPEN). One set per hit:
## the hit's explicit `set` (skill parts), else `spell` -> magic, else `attack` -> physical, else rules.damage.default_set.
## A skill with a weapon part (Edge Cast, Fletched Spell) is two hits: weapon part physical, spell part magic.
const SETS := {
	"physical": {"tag": "attack", "atk": "atk", "pen": "pen", "def": "def"},
	"magic": {"tag": "spell", "atk": "matk", "pen": "pen", "def": "mdef"},
}
const SET_ORDER: Array[String] = ["physical", "magic"]
## Skill parts in their fixed resolve order (and RNG draw order) inside one strike.
const PART_ORDER: Array[String] = ["weapon", "main"]

## Attacker stats (gear, tree, runes, buffs; also monsters). Percent stats are in % points.
## element_bonus ("element damage", pair C; Boss 2026-12-09: the ONE element stat, no element pen) is per element (a mod
## names `type`; a tree node may say `type: "chosen"` = the element the player picks for that node, logic/build/tree.gd).
const ATTACK_STATS: Array[String] = ["atk", "matk", "pen", "crit_rate", "crit_damage", "damage_bonus", "flat_damage", "status_chance"]
## Defender stats (monsters AND players). element_resist per element, status_resist for all ailments or one (`ailment`).
const DEFENSE_STATS: Array[String] = ["def", "mdef", "crit_resist", "crit_guard", "damage_reduction", "flat_reduction"]
## Stats a `stat_as` mod may read from / write to ("gain X% of ATK as MATK"). PEN needs none: it is one stat for both sets.
const SHARE_STATS: Array[String] = ["atk", "matk"]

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
## dual_wield (Boss 2026-12-10): the family is a PAIR, one in each hand (the daggers): no off hand for a shield (logic/profile.gd
## frees_offhand). one_hand stays on the daggers: it means "one-handed blade(s)" for twin_flick / feint_step (phase1_skills 1.4).
const KIT_TAGS: Array[String] = ["melee", "two_hand", "shield", "bow", "focus", "one_hand", "light", "reach", "blunt", "dual_wield"]

## Rune categories and their application stage (design v1 4.2 / v3: Shape -> Element -> Power/Tempo -> Affliction ->
## Ward -> Trigger). Power and Tempo share a stage; inside a stage the category order below breaks the tie.
const RUNE_STAGE := {"shape": 0, "element": 1, "power": 2, "tempo": 2, "affliction": 3, "ward": 4, "trigger": 5}
const RUNE_CATEGORIES: Array[String] = ["shape", "element", "power", "tempo", "affliction", "ward", "trigger"]

## Modifier language (logic/build/modifiers.gd). stat -> allowed kinds. A mod targets TAGS, never a skill id.
## convert / gain_as / stat_as take from/to/value and no kind; element_* stats need an element `type` (not neutral);
## status_resist may name one `ailment` (else it covers all). Final bonus% / final reduction% do not exist (Boss).
const STATS := {
	"damage": ["increased", "more"],
	"atk": ["add", "increased", "more"],
	"matk": ["add", "increased", "more"],
	"pen": ["add"],
	"crit_rate": ["add"],
	"crit_damage": ["add"],
	"damage_bonus": ["add"],
	"flat_damage": ["add"],
	"element_bonus": ["add"],
	"status_chance": ["add"],
	"def": ["add", "increased", "more"],
	"mdef": ["add", "increased", "more"],
	"crit_resist": ["add"],
	"crit_guard": ["add"],
	"damage_reduction": ["add"],
	"flat_reduction": ["add"],
	"element_resist": ["add"],
	"status_resist": ["add"],
	"cooldown": ["increased", "more"],
	"area": ["increased", "more"],
	"duration": ["increased", "more"],
	"max_hp": ["add", "increased", "more"],
	## Phase 1 tree words (phase1_connection_grammar.md 6.1; read by later fight code, inert in damage.gd today):
	"ink": ["add"],
	"energy_gain": ["increased"],
	"attack_speed": ["increased", "more"],
	"cast_speed": ["increased", "more"],
	"heal_power": ["increased", "more"],
	"shield_power": ["increased", "more"],
	"move_speed": ["increased", "more"],
	"convert": [],
	"gain_as": [],
	"stat_as": [],
}
const TYPED_STATS: Array[String] = ["element_bonus", "element_resist"]
## A tree node mod may name this instead of an element (element_bonus only): the player picks the element when allocating
## the node (Boss 2026-12-09); the card build saves it (logic/build/card_build.gd `elements`).
const CHOSEN := "chosen"
## The elements a player may pick for a chosen node (Boss 2026-12-09 follow-up: neutral too, "ไร้ธาตุ").
const PICKABLE: Array[String] = ["fire", "frost", "storm", "blight", "neutral"]
const MOD_FIELDS: Array[String] = ["stat", "kind", "value", "tags", "not_tags", "type", "from", "to", "ailment", "while", "kit"]
## Mod conditions (Phase 1 tree): `while` = hero states that must hold, `kit` = held-weapon kit tags (any), `against`
## may also name an enemy state. modifiers.gd only passes a conditional mod when the caller lists the condition in the
## hit tags / target tags, so these lines stay OFF until the fight layer raises the condition (never always-on).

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
	## A weapon-delivery rune (Edge Cast, Fletched Spell): the skill gains a WEAPON part = a physical (`attack`) hit of
	## `power` x ATK from the held weapon (kit tag `kit` required), resolved separately from the skill's own (spell) part.
	"weapon_part": {"categories": ["shape"], "fields": {"power": "num", "kit": "kit"}},
}

const AILMENTS: Array[String] = ["bleed", "burn", "chill", "shock", "poison"]
const TRIGGER_EVENTS: Array[String] = ["crit", "kill", "evade", "hurt", "ailment", "ally_cast"]

## Round tree. `connector` = the Phase 0 test tree's hybrid node; `travel` = a connector-path node (player picks +1/+1
## or +2 of one attribute); `confluence` = a two-axis notable with an axis-points requirement; `socket` = Inkstone
## socket (a leaf: an Inkstone transforms nodes in its radius and never adds an edge).
const NODE_KINDS: Array[String] = ["start", "small", "notable", "keystone", "connector", "travel", "confluence", "socket"]
const AXES: Array[String] = ["might", "arcana", "spirit", "grace"]
const REGION_KINDS: Array[String] = ["axis", "rim", "connector", "bridge", "centre"]
const GRIPS: Array[String] = ["heavy", "close", "far"]
## Attributes (Boss 2026-12-01): only tree nodes give them. axis -> attribute.
const ATTRIBUTES := {"might": "weight", "arcana": "wit", "spirit": "heart", "grace": "flick"}

## The closed hook vocabulary (phase1_connection_grammar.md 1.1-1.4): 13 events, 12 enemy states, 6 hero states,
## 4 resources. Every consumes/produces list names only these.
const HOOK_EVENTS: Array[String] = ["hit", "crit", "kill", "cast", "evade", "block", "hurt", "ailment", "consume", "ally_cast", "mend", "dash_end", "wave_start"]
const HOOK_ENEMY_STATES: Array[String] = ["burn", "chill", "freeze", "shock", "poison", "bleed", "mark", "broken", "stagger", "gathered", "hexed", "taunted"]
const HOOK_HERO_STATES: Array[String] = ["still", "low_hp", "shielded", "guarding", "hasted", "near_ally"]
const HOOK_RESOURCES: Array[String] = ["grit", "flow", "ward", "energy"]
## Hooks the fight itself raises (basic attacks, dodge/guard, enemy hits, wave timer): never orphaned.
const FIGHT_HOOKS: Array[String] = ["hit", "crit", "kill", "cast", "evade", "block", "hurt", "wave_start", "dash_end", "low_hp", "near_ally", "still"]


static func hooks() -> Array:
	return HOOK_EVENTS + HOOK_ENEMY_STATES + HOOK_HERO_STATES + HOOK_RESOURCES
