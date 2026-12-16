extends "res://client/character_model.gd"
## Production player (Boss goal 2026-11-10): the studio05 toon character on its own Mixamo rig (102 joints,
## 6x3 hair chain). Source of truth: the Studio drop of 2026-11-11 (docs/tech/studio_v20261111_inventory.md).
## Per class one base body file is loaded once (split/body_<class>.glb: body, face, rig, the class clips, no hair)
## and the chosen hair (split/hair_<x>.glb, or the hair-only hair/hair_g.glb / hair_i.glb) is merged onto its skeleton like
## class-gear.js replaceCharacterHair() (Boss 2026-11-13; files made by tools/characters/split_studio05_hair.py
## from the Studio's whole-character files, bytes unchanged). The class gear
## (outfits/armor_<class>.glb, same 102 joints and rest) is merged onto that skeleton like class-gear.js:
## "outfit" = every gear mesh and the base body hidden, "weapons" = only "| Sword/Shield/Bow/Quiver/Staff/
## Spellbook" pieces (Silver Silk = split/outfit_silver_silk.glb over the body plus the class weapons). The source rig, weights,
## blend shapes and clips are used as they are; the game only adds two weapon socket bones under the hands.
## Looks follow STUDIO_SPEC.md: fixed-key cel bands, procedural anime eyes (iris presets, makeup, blink),
## face/hair ink and the ink hulls.
## Combat poses are mapped onto the source clips (data/classes/<id>.json); clips are sampled at times driven by
## the simulation, the hips stay in place (the game moves the body).

const ItemAssets := preload("res://client/item_assets.gd")
const CardDeck := preload("res://logic/card_deck.gd")
const ToonShader := preload("res://client/characters/studio05_toon.gdshader")
const InkShader := preload("res://client/characters/studio05_ink.gdshader")
const CardInkShader := preload("res://client/characters/card_ink_hull.gdshader")
const MetalGlint := preload("res://client/characters/metal_glint.gd")
const Options := preload("res://client/graphics_options.gd")
const RefineEffect := preload("res://client/refine_equipment.gd")
const FOLDER := "res://art/characters/studio05/"
const V1111 := "res://art/characters/studio05/v1111/"
## Written by tools/characters/split_studio05_hair.py: class -> body file, class -> hair letter -> hair file, silver.
const SPLIT_MANIFEST := "res://art/characters/studio05/split/manifest.json"
const HAIR_STYLES: Array[String] = ["a", "b", "c", "e", "f", "g", "i"]  ## Studio hair buttons (hair D was retired) + Boss hair I
const HEIGHT := 1.35  ## Boss: characters at most 135cm
const HIPS := "mixamorig_Hips"
const DEFAULT_HAIR := Color("6f657f")  ## index.html #hair-color default (hairs A, B)
const LIGHT_HAIR := Color("ffffff")  ## index.html: hairs C-G (and textured I) default to white (their colour is in the file)
const DEFAULT_IRIS := Color("c98634")
const SKIN_LINEAR := Color(0.72, 0.56, 0.48)
const CLASS_FOLDER := "res://data/classes/"
const DEFAULT_CLASS := "sword_shield"
## index.html characterClasses: the class's body file prefix and gear file.
const CLASS_FILES := {
	"sword_shield": {"model": "lowpoly_toon", "gear": "armor_sword_shield"},
	"greatsword": {"model": "greatsword", "gear": "armor_greatsword"},
	"longbow": {"model": "longbow", "gear": "armor_longbow"},
	"magic": {"model": "magic", "gear": "armor_magic"},
}
## class-gear.js 'weapons' mode: the gear pieces kept over the Silver Silk outfit.
const WEAPON_PIECE := "\\| (Sword|Shield|Bow|Quiver|Staff|Spellbook)\\b"
## index.html iris menu: value -> default colour (data-color); 0 Classic uses the eye colour input.
const IRIS_STYLES := {0: "", 1: "a352df", 3: "ff562c", 6: "a577db", 7: "f75c3e", 9: "b960db", 10: "9b69e7"}
## eyes/blink.js timings (seconds).
const BLINK_CLOSE := 0.080
const BLINK_HOLD := 0.035
const BLINK_OPEN := 0.145
const BLINK_FIRST := 1.6
const BLINK_GAP_MIN := 2.8
const BLINK_GAP_SPAN := 2.8
const BLINK_DOUBLE_CHANCE := 0.16
const BLINK_DOUBLE_GAP := 0.18
## Cape morph targets of armor_sword_shield (B 00 | Armor suit). The source drives them from a gear clip
## that class-gear.js only keeps when the body has a clip of the same name (index.html: the sword & shield
## run/idle). Its weight tracks are copied from the gear file by clip name.
const CAPE_SHAPES: Array[String] = ["Cape Trail", "Cape Ripple Sine", "Cape Ripple Cosine"]
static var _classes: Dictionary = {}
static var _cape_tracks: Dictionary = {}  ## gear path -> {clip: {shape: Animation track}} (+ "_animation" refs)
static var _weapon_regex: RegEx
static var _split: Dictionary = {}


## The class file (data/classes/<id>.json): its animation clips, how our moves and states map onto them. A weapon family's
## own clip set (data/motions/<id>.json: dual daggers, spear; animator 2026-12-10) is read the same way: it is a clip set,
## not a class card (its clips live in its own "animations" file on the same rig, not in a class body).
static func class_data(id: String) -> Dictionary:
	if not _classes.has(id):
		var path := CLASS_FOLDER + id + ".json"
		if not FileAccess.file_exists(path):
			path = ItemAssets.MOTION_FOLDER + id + ".json"
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_classes[id] = parsed if parsed is Dictionary else {}
	return _classes[id]


## Travel: the game body surges forward by a move's "advance" (data/combat/weapons.json templates) while the
## model plays in place (hips x/z locked), so a clip that carries the hips must be paired with an advance of the
## same distance or the feet slide: advance = metres * 60 * (1 - Movement.KNOCKBACK_FRICTION) = metres * 7.2,
## metres = the hips' forward travel (z, times the 2.577 body scale) from the clip's windup_end to its "finish"
## in clips.json. Measured: slash 0.08, slash_3 -0.11, slash_5/slash_4 0.11, slash_2 0.77 (run_light, special),
## attack_3 0.90 (run_heavy, charge), attack_2 0.69 (ultimate: its dash comes from the skill pack). Re-measure
## after changing a class file (data/classes) or the clip windows. (The jump attack keeps a 4.0 advance: a rule of the game, see
## tests/test_combat.gd, even though its clip travels only 0.11 m.)
## Where the weapon sits in the fist (GLB units, in the hand bone: +Y runs along the fingers).
const SOCKET_OFFSET := Vector3(0.0, 0.032, 0.006)
## Turn of the game's weapons (blade along +Y in the model team's files) inside the hand socket.
var weapon_grip_degrees := Vector3(0.0, 0.0, -90.0)

var _library: RefCounted
var _variant := ""
var _hair_color := DEFAULT_HAIR
var _custom_hair := false
var _iris := DEFAULT_IRIS
var _iris_style := 0
var _skin := SKIN_LINEAR
var _makeup := 0
var _toon: Array[ShaderMaterial] = []
var _flash := Color(0, 0, 0, 0)
var _weapon_args := ["", ""]
var _shield: Node3D
var _hair_letter := "a"
var _silver := false
## The player's avatar, the Summoner (Boss 2026-12-14, data/cosmetics/summoner.json): the card-hero body and face in a
## recut / recoloured Studio outfit (outfit files merged like class gear), a floating book by one hand, no weapon.
var _summoner := false
var _summoner_outfit := ""  ## summoner.json outfits[].id on show
var _book: Node3D
var _gear_meshes: Array[MeshInstance3D] = []  ## merged class gear (armor_<class>.glb)
var _gear_weapons: Array[MeshInstance3D] = []  ## ... its weapon pieces (shown in both modes)
var _gear_shield: Array[MeshInstance3D] = []  ## ... its shield piece (sword & shield)
var _offhand := {}  ## ItemAssets.looks()["offhand"]: the equipped shield, {} = class default
var _dual_wield := false  ## the held weapon is a pair, one in each hand (looks weapon.dual: the daggers): no shield shows
var _cape_mesh: MeshInstance3D
var _blink := 0.0
var _blink_clock := 0.0
var _blink_start := BLINK_FIRST
var _blink_rng := RandomNumberGenerator.new()
var blink_enabled := true  ## eyes/blink.js: off = eyes held open
var class_id := DEFAULT_CLASS  ## the card's class file: body, outfit (class gear), hair options
## Boss 2026-12-10 classless builds: the class file whose clips the HELD weapon family plays (ItemAssets.looks weapon.motion,
## logic/card_deck.gd motion_class), "" = class_id. Animations, moves, states, idle variants and weapon_scale/visible follow
## it; the outfit, hair and body stay the card's.
var motion_class := ""
var _weapon_motion := ""  ## the motion the race weapon pieces were last fitted for (_wear_race_weapon)
var _motion_pending := ""  ## a weapon family's own clip set waiting for its file (set_motion_class), "" = none
## Ink-wash look (hub direction 2026-11-14; battle 2026-11-15), set before load_model by client/card_portrait.gd and,
## in battle, client/fighter_view.gd (graphics setting drawn_style): flat paper-tinted bands, watercolour palette and
## grain in the toon shader, and a dark-brown ink line on every piece (card_ink_hull.gdshader). Off = the Studio
## parity look (Studio screens, tests).
var card_ink := false
var card_ink_line := 0.0042  ## card: line width as a fraction of the portrait render's height
var ink_line_world := 0.0  ## battle: line width in metres (> 0 replaces card_ink_line), kept within the pixel limits below
var ink_min_pixels := 1.8
var ink_max_pixels := 1000.0
## Battle (2026-12-09): how much of the piece's own darkened colour the ink line takes (0 = the card's brown ink)
## and the weakest strength of a line that would be thinner than ink_min_pixels (1 = never fades). draw_style.dress_hero.
var ink_tint := 0.0
var ink_fade_floor := 1.0
var ink_shade := 0.22  ## battle: how dark the piece colour is inside the tinted ink
var ink_color := Color(0, 0, 0, 0)  ## battle: the ink colour (sRGB; alpha 0 = the card's #1c120c)
## Phones (battle): pieces with fewer triangles than this get no ink line (small plates, gloves, bracers), except the
## head, hair, weapons and shield; their outline is mostly covered by the body's. 0 = every piece.
var ink_hull_min_triangles := 0
var ink_hull_skip: Array = []  ## label parts that get no ink hull (draw_style.dress_hero: the screen pass lines them)
## Simple stand-in shield on the left hand (GLB units, in the left hand bone): radius, thickness.
const SHIELD_RADIUS := 0.11
const SHIELD_THICKNESS := 0.012
const SHIELD_OFFSET := Vector3(0.0, 0.0, 0.0)
var shield_turn_degrees := Vector3(0.0, 0.0, 90.0)
var _offhand_node: Node3D  ## an equipped shield that has its own model file (left hand socket)
var _offhand_path := ""
var _weapon_shown := true
## Idle variant (card portraits): the clip shown in place of the class idle while the pose is a plain idle,
## "" = the class idle. The previous one fades out over the blend (play_idle_clip).
var _idle_clip := ""
var _idle_start := 0.0  ## _clock when _idle_clip started
var _idle_from := ""  ## clip faded out ("" = nothing to fade)
var _idle_from_start := 0.0
var _idle_blend := 0.0  ## seconds of the crossfade
var _retired: Array = []  ## the previous look's meshes and materials, kept one switch longer (_load_variant)
## Equipped armour on the Studio rig (race gear, docs/art/race_gear_handoff.md): slot -> file wanted by dress().
## Worn like class-gear.js 'weapons' mode: the base body shows, the class suit hides, its weapons stay.
var _armor_wanted: Dictionary = {}
var _race_weapon_wanted := ""  ## a race weapon file on the Studio rig ("" = the class gear's weapon)
var _race_weapon_meshes: Array[MeshInstance3D] = []
var _class_weapons: Array[MeshInstance3D] = []  ## the class gear's own weapon / shield pieces (hidden under a race weapon)
var _class_shield: Array[MeshInstance3D] = []
var _race_shield_wanted := ""  ## an equipped race shield on the Studio rig (off-hand item file), "" = none
var _race_shield_meshes: Array[MeshInstance3D] = []
var _weapon_file_shield: Array[MeshInstance3D] = []  ## "| Shield" pieces inside a race weapon file
var _body_full: Mesh  ## Base_Body as loaded (the masked copies below are made from it)
## The body skin a worn race piece covers, by the bone that moves a triangle most (all three corners): those
## triangles are left out, so skin cannot poke through the cloth (the Studio hides the whole Base_Body under an
## outfit; the race shirts carry their own skin forearms). A forearm needs shirt and armband (a short sleeve with
## no glove shows the arm). Neck and head always stay. Engine-side fitting: OPEN until accepted (parity doc).
const BODY_COVER := {
	"shirt": ["Spine", "Spine1", "Spine2", "LeftShoulder", "RightShoulder", "LeftArm", "RightArm"],
	"shirt+armband": ["LeftForeArm", "RightForeArm"],
	"armband": ["LeftHand", "RightHand", "HandIndex", "HandMiddle", "HandPinky", "HandRing", "HandThumb"],
	"pants": ["Hips", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg"],
	"shoes": ["LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase", "LeftToe_End", "RightToe_End"],
}
static var _masked_bodies: Dictionary = {}  ## covered-slot key -> ArrayMesh
## (The race heads were removed with the races, Boss 2026-12-06: every card shows the Studio head. The painted /
## glowing head material paths below stay generic.)
## The rune overlay's cyan emission, kept subtle: how far its colour moves toward the emissive colour (the toon
## shader is unshaded; there is no bloom on the character).
const RUNE_GLOW := 0.35
static var _paint_grounds: Dictionary = {}  ## paint texture path -> its bare-skin colour (linear)


static func _split_files() -> Dictionary:
	if _split.is_empty() and FileAccess.file_exists(SPLIT_MANIFEST):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPLIT_MANIFEST))
		_split = parsed if parsed is Dictionary else {}
	return _split


static func _known_class(class_name_id: String) -> String:
	return class_name_id if CLASS_FILES.has(class_name_id) else DEFAULT_CLASS


## The class's base body (body, face, rig and the class clips; no hair), loaded once per class. The Studio's
## per-hair body files carry the same body, rig and clips (byte-identical, except hair F's export-rate slip:
## see tools/characters/split_studio05_hair.py).
static func body_path(class_name_id: String, _hair: String = "") -> String:
	return str(_split_files().get("bodies", {}).get(_known_class(class_name_id), ""))


## The hair-only file merged onto the body (index.html hair buttons A, B, C, E, F, G + Boss hair I; G, I = hair/hair_<x>.glb).
static func hair_path(class_name_id: String, hair: String) -> String:
	var table: Dictionary = _split_files().get("hair", {}).get(_known_class(class_name_id), {})
	return str(table.get(hair, table.get("a", "")))


static func gear_path(class_name_id: String) -> String:
	return V1111 + "outfits/" + str(CLASS_FILES.get(class_name_id, CLASS_FILES[DEFAULT_CLASS])["gear"]) + ".glb"


## The Silver Silk outfit (Outfit_SilverSilk only; the same mesh as in every Studio *_silver file).
static func silver_path() -> String:
	return str(_split_files().get("silver", ""))


const SUMMONER_FILE := "res://data/cosmetics/summoner.json"
static var _summoner_data: Dictionary = {}


static func summoner_data() -> Dictionary:
	if _summoner_data.is_empty() and FileAccess.file_exists(SUMMONER_FILE):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SUMMONER_FILE))
		_summoner_data = parsed if parsed is Dictionary else {}
	return _summoner_data


## Dresses this model as the Summoner: the body / clip class from the summoner file, an existing Studio hair letter
## (default summoner.json default_hair), the hair colour (a Studio #hair-color value; default summoner.json
## default_hair_color), an iris style (Studio presets or the summoner's own) and an outfit (summoner.json "outfits" id;
## default default_outfit).
## `skin` with alpha 0 keeps the body's own tone. A colour (alpha 1) is the Studio skin, applied in linear space.
func load_summoner(hair: String = "", iris_style: int = -1, hair_color: String = "", outfit: String = "", skin: Color = Color(0, 0, 0, 0)) -> bool:
	var data := summoner_data()
	if data.is_empty():
		return false
	var letter := hair if hair in HAIR_STYLES else str(data.get("default_hair", "a"))
	var tint := hair_color if not hair_color.is_empty() else str(data.get("default_hair_color", ""))
	_custom_hair = not tint.is_empty()
	_hair_color = Color(tint) if _custom_hair else DEFAULT_HAIR
	set_summoner_iris(iris_style if iris_style >= 0 else int(data.get("default_iris", 0)), false)
	if skin.a > 0.0:
		_skin = skin.srgb_to_linear()
	_makeup = 0
	_summoner_outfit = outfit if not summoner_outfit_files(outfit).is_empty() else str(data.get("default_outfit", ""))
	var ok := _load_variant(str(data.get("body_class", "magic")), letter, false, true)
	if ok:
		_apply_colors()  # hair colour, iris and skin also change when the body file itself did not
	return ok


## The skinned outfit files of a summoner.json "outfits" id ([] = unknown id).
static func summoner_outfit_files(outfit_id: String) -> Array:
	for row in summoner_data().get("outfits", []):
		if str(row.get("id", "")) == outfit_id:
			return row.get("files", [])
	return []


## The summoner's iris: a Studio preset (IRIS_STYLES) or one of the summoner's own (summoner.json "eyes").
func set_summoner_iris(style: int, apply: bool = true) -> void:
	_iris_style = 0
	_iris = DEFAULT_IRIS
	if IRIS_STYLES.has(style):
		_iris_style = style
		_iris = Color(str(IRIS_STYLES[style])) if style != 0 else DEFAULT_IRIS
	for row in summoner_data().get("eyes", []):
		if int(row.get("style", -1)) == style:
			_iris_style = style
			_iris = Color(str(row.get("color", "#c98634")))
	if apply:
		_apply_colors()


## The hair letter for a cosmetic hair id: stable per id so remote players see the same.
static func hair_for(hair_id: String) -> String:
	if hair_id.length() == 1 and hair_id in HAIR_STYLES:
		return hair_id
	if hair_id.is_empty() or hair_id == "mens_short":
		return "a"
	return HAIR_STYLES[absi(hash(hair_id)) % HAIR_STYLES.size()]


static func is_weapon_piece(mesh_name: String) -> bool:
	if _weapon_regex == null:
		_weapon_regex = RegEx.create_from_string(WEAPON_PIECE)
	return _weapon_regex.search(mesh_name) != null


## The weapon kind of a gear piece's label ("L 17 | Bow string" -> "Bow", "Weapon_Elf | Staff" -> "Staff"), "" if none.
static func weapon_kind(mesh_name: String) -> String:
	if _weapon_regex == null:
		_weapon_regex = RegEx.create_from_string(WEAPON_PIECE)
	var found := _weapon_regex.search(mesh_name)
	return found.get_string(1) if found != null else ""


## `path` is ignored: every caller asks for "the player" (class, hair and outfit come from dress()).
func load_model(_path: String = "") -> bool:
	return _load_variant(class_id, _hair_letter, _silver)


func _load_variant(cls: String, hair: String, silver: bool, summoner: bool = false) -> bool:
	var key := "%s|%s|%s|%s" % [cls, hair, silver, ("summoner:" + _summoner_outfit) if summoner else ""]
	if key == _variant and _model_root != null:
		return true
	var path := body_path(cls, hair)
	if not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		return false
	if _turn == null:
		_turn = Node3D.new()
		_turn.rotation_degrees.y = 90.0
		add_child(_turn)
		_lie = Node3D.new()
		_turn.add_child(_lie)
	var weapon := _weapon_args.duplicate()
	if _model_root != null:
		_show_weapon("", "")
		# The renderer may still hold an update for the old meshes this frame: keep their materials and meshes
		# referenced until the next switch, else it reads a freed material ("Parameter material is null").
		_retired.clear()
		for node in _model_root.find_children("*", "MeshInstance3D", true, false):
			var instance := node as MeshInstance3D
			_retired.append(instance.mesh)
			_retired.append(instance.material_override)
			for surface in instance.get_surface_override_material_count():
				_retired.append(instance.get_surface_override_material(surface))
		_lie.remove_child(_model_root)
		_model_root.queue_free()
	_meshes.clear()
	_body_meshes.clear()
	_hair_meshes.clear()
	_gear_meshes.clear()
	_gear_weapons.clear()
	_gear_shield.clear()
	_worn.clear()
	_race_weapon_meshes.clear()
	_race_shield_meshes.clear()
	_weapon_file_shield.clear()
	_class_weapons.clear()
	_class_shield.clear()
	_cape_mesh = null
	_bone_index.clear()
	_rest.clear()
	_global_rest.clear()
	_rest_position.clear()
	_toon.clear()
	_offhand_node = null
	_offhand_path = ""
	_weapon_motion = ""  # the race weapon pieces were cleared with the old model
	_variant = key
	class_id = cls
	_hair_letter = hair
	_silver = silver
	_summoner = summoner
	_book = null
	_anim_model = ""
	_model_root = packed.instantiate()
	_lie.add_child(_model_root)
	_skeleton = _find_skeleton(_model_root)
	_find_meshes(_model_root, _meshes)
	if _skeleton == null or _meshes.is_empty():
		push_warning("studio05 model has no skeleton or mesh")
		return false
	for player in _model_root.find_children("*", "AnimationPlayer", true, false):
		player.stop()  # the game samples the clips itself
	for side in ["Right", "Left"]:
		var bone := WEAPON_BONE if side == "Right" else WEAPON_BONE_LEFT
		if _skeleton.find_bone(bone) < 0:
			var index := _skeleton.add_bone(bone)
			_skeleton.set_bone_parent(index, _skeleton.find_bone("mixamorig_" + side + "Hand"))
			var offset := SOCKET_OFFSET * Vector3(-1.0 if side == "Left" else 1.0, 1.0, 1.0)
			_skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY, offset))
			_skeleton.reset_bone_pose(index)
	for index in _skeleton.get_bone_count():
		var bone_name := _skeleton.get_bone_name(index)
		_bone_index[bone_name] = index
		_rest[bone_name] = _skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
		_global_rest[bone_name] = _skeleton.get_bone_global_rest(index).basis.get_rotation_quaternion()
		_rest_position[bone_name] = _skeleton.get_bone_rest(index).origin
	# replaceCharacterHair(): the chosen hair's mesh joins the body's skeleton (before sizing, as in the old
	# whole-character files whose bounds included the hair).
	_meshes.append_array(_merge(hair_path(cls, hair), func(n: String) -> bool: return n.begins_with("Hair_")))
	for mesh in _meshes:
		if str(mesh.name).begins_with("Hair_"):
			_hair_meshes.append(mesh)
	# The body's size is set before the gear goes on (a hood or a staff must not change the character's size).
	var bounds := _union_bounds()
	var factor := HEIGHT / bounds.size.y
	_model_root.scale = Vector3.ONE * factor
	_model_root.position.y = -bounds.position.y * factor
	_body_meshes = _meshes.duplicate()
	_body_full = null
	for mesh in _body_meshes:
		if str(mesh.name) == "Base_Body":
			_body_full = mesh.mesh
	if summoner:
		_dress_summoner()
	else:
		_dress_class_gear(cls, silver)
	_class_weapons = _gear_weapons.duplicate()
	_class_shield = _gear_shield.duplicate()
	_wear_studio_armor()
	_wear_race_weapon()
	_wear_race_shield()
	if not _load_library():
		return false
	_skill_clip = {}
	_prepare_meshes()
	_apply_colors()
	_shield = null
	_build_shield()
	if not str(weapon[0]).is_empty():
		_show_weapon(weapon[0], weapon[1])
	_update_shield()
	_fit_weapon()
	return true


## The clip library of the motion class (motion()): its body file carries the class clips (the same for every hair, the
## hair chains' secondary motion included), so one library per class. Every class body shares the 102-joint rig.
func _load_library() -> bool:
	var motion := motion()
	var spec := class_data(motion)
	# a class's clips are in its body file; a weapon family's own set (data/motions) has only its "animations" file
	_library = AnimationSet.load_file(body_path(motion), str(spec.get("clip_marks", ""))) if CLASS_FILES.has(motion) else null
	if _library == null:
		_library = AnimationSet.load_file(str(spec.get("animations", "")), str(spec.get("clip_marks", "")))
	if _library != null and not str(spec.get("extra_animations", "")).is_empty():
		_library = _with_extra(_library, str(spec["extra_animations"]))
	return _library != null


static var _merged := {}  ## "set name|extra file" -> the class clips plus the extra file's clips


## The class clips plus the clips of `extra` (a skeleton-only .glb on the same rig, marks in the .json next to it): e.g.
## the greatsword card idle (data/classes/greatsword.json "extra_animations", Boss 2026-12-11). The Studio class file is not
## touched. Without the file (its pack not mounted yet) the class clips alone, merged again once it is there.
static func _with_extra(base: RefCounted, extra: String) -> RefCounted:
	var key := str(base.set_name) + "|" + extra
	if _merged.has(key):
		return _merged[key]
	var more = AnimationSet.load_file(extra)
	if more == null:
		return base
	var merged = AnimationSet.new()
	merged.set_name = base.set_name
	merged._clips = base._clips.duplicate()
	merged._clips.merge(more._clips)
	_merged[key] = merged
	return merged


## The idle the card portraits rest on: the set's "portrait_idle" (a livelier card-only idle), else its states.idle.
func portrait_idle() -> String:
	var spec := class_data(motion())
	var main := str(spec.get("states", {}).get("idle", "idle"))
	var card := str(spec.get("portrait_idle", ""))
	return card if not card.is_empty() and _library != null and _library.has_clip(card) else main


## The class file whose clips play: the held weapon's motion class, else the card's class.
func motion() -> String:
	return motion_class if not motion_class.is_empty() and not class_data(motion_class).is_empty() else class_id


## The held weapon family's clip set (data/classes/<id>.json motion_families; "" = the card's own class). Reloads only the
## clip library and the weapon fitting: the body, outfit and hair stay.
func set_motion_class(id: String) -> void:
	var wanted := id if not class_data(id).is_empty() else ""
	_motion_pending = ""
	if not wanted.is_empty() and not CLASS_FILES.has(wanted) and not ResourceLoader.exists(str(class_data(wanted).get("animations", ""))):
		# A weapon family's own clip set whose file is not mounted yet (split web build: a content pack still on its
		# way): play the class set the family's logic belongs to meanwhile (it ships with the class bodies), never a
		# frozen bind pose, and switch once the file is there (apply_pose). Boss 2026-12-11 frozen dagger/spear card.
		_motion_pending = wanted
		var families: Array = class_data(wanted).get("families", [])
		wanted = CardDeck.motion_class(str(families[0])) if not families.is_empty() else ""
	if wanted == motion_class:
		return
	motion_class = wanted
	if _skeleton == null:
		return
	_load_library()
	_skill_clip = {}
	_idle_clip = ""
	_idle_from = ""
	_wear_race_weapon()
	_fit_weapon()


## class-gear.js equipClassGear(): "outfit" = all gear meshes and no base body; "weapons" (Silver Silk) =
## the silk over the base body plus only the weapon pieces.
func _dress_class_gear(cls: String, silver: bool) -> void:
	var gear := gear_path(cls)
	if not ResourceLoader.exists(gear):
		return
	if silver:
		var silk := _merge(silver_path(), func(n: String) -> bool: return n.begins_with("Outfit_SilverSilk"))
		_meshes.append_array(silk)
		_gear_meshes.append_array(silk)
	else:
		for mesh in _meshes:
			if str(mesh.name) == "Base_Body":
				mesh.visible = false  # (kept hidden, not freed: worn Studio armour shows it again)
	var pieces := _merge(gear, func(n: String) -> bool: return not silver or is_weapon_piece(n))
	for mesh in pieces:
		var label := str(mesh.name)
		if is_weapon_piece(label):
			if label.contains("| Shield"):
				_gear_shield.append(mesh)
			else:
				_gear_weapons.append(mesh)
		if mesh.mesh.get_blend_shape_count() > 0 and mesh.find_blend_shape_by_name(CAPE_SHAPES[0]) >= 0:
			_cape_mesh = mesh
			_load_cape_tracks(gear)
	_meshes.append_array(pieces)
	_gear_meshes.append_array(pieces)


## The Summoner's outfit: its skinned Studio-rig files merged like class gear (base body hidden), no weapon pieces.
func _dress_summoner() -> void:
	for mesh in _meshes:
		if str(mesh.name) == "Base_Body":
			mesh.visible = false
	var data := summoner_data()
	for file in summoner_outfit_files(_summoner_outfit):
		var pieces := _merge(str(file), func(n: String) -> bool: return not is_weapon_piece(n))
		_meshes.append_array(pieces)
		_gear_meshes.append_array(pieces)
	var book := str(data.get("book", {}).get("file", ""))
	if ResourceLoader.exists(book) and _skeleton.find_bone(_book_bone()) >= 0:
		_book = (load(book) as PackedScene).instantiate()
		_book.name = "SummonerBook"
		_skeleton.add_child(_book)  # placed each frame from the hand bone's pose (_float_book), not hand-rolled
		_find_meshes(_book, _meshes)


## The floating book: it stays upright in the character's facing frame (it turns with the body but not with the hand's
## roll), at summoner.json book.offset (metres: -x = the character's right, +y up, +z front) from the hand socket, with a
## slow bob (metres). book.scale multiplies the rig's own size.
func _float_book() -> void:
	if _book == null or not is_instance_valid(_book) or _skeleton == null or not _skeleton.is_inside_tree():
		return
	var spec: Dictionary = summoner_data().get("book", {})
	var offset: Array = spec.get("offset", [0, 0, 0])
	var turn: Array = spec.get("turn_degrees", [0, 0, 0])
	var rig := _body_frame()
	var size := _skeleton.global_transform.basis.get_scale().x
	var socket := (_skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone(_book_bone()))).origin
	var bob := float(spec.get("bob", 0.0)) * sin(_clock * TAU / maxf(float(spec.get("bob_seconds", 2.4)), 0.1))
	var local := Vector3(float(offset[0]), float(offset[1]) + bob, float(offset[2]))
	var turned := Basis.from_euler(Vector3(float(turn[0]), float(turn[1]), float(turn[2])) * PI / 180.0)
	var world := Transform3D(rig * turned * (float(spec.get("scale", 1.0)) * size), socket + rig * local)
	_book.transform = _skeleton.global_transform.affine_inverse() * world


## The character's own frame from its rest bones (x = its left, y = up, z = its front), in world space.
func _body_frame() -> Basis:
	var g := _skeleton.global_transform
	var left := (g.basis * (_skeleton.get_bone_global_rest(_skeleton.find_bone("mixamorig_LeftArm")).origin
		- _skeleton.get_bone_global_rest(_skeleton.find_bone("mixamorig_RightArm")).origin)).normalized()
	var up := (g.basis * (_skeleton.get_bone_global_rest(_skeleton.find_bone("mixamorig_Neck")).origin
		- _skeleton.get_bone_global_rest(_skeleton.find_bone("mixamorig_Hips")).origin)).normalized()
	var front := left.cross(up).normalized()
	up = front.cross(left).normalized()
	return Basis(left, up, front)


## The hand socket the book floats by (summoner.json book.hand "right" | "left").
func _book_bone() -> String:
	return WEAPON_BONE_LEFT if str(summoner_data().get("book", {}).get("hand", "right")) == "left" else WEAPON_BONE


func is_summoner() -> bool:
	return _summoner


## Moves the skinned meshes of another file with the same 102-joint rig and rest pose onto our skeleton
## (their skins bind by bone name). `keep` gets the mesh name.
func _merge(path: String, keep: Callable) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null:
		return found
	var piece := packed.instantiate()
	var meshes: Array[MeshInstance3D] = []
	_find_meshes(piece, meshes)
	for mesh in meshes:
		if mesh.skin == null or not keep.call(str(mesh.name)):
			continue
		mesh.owner = null
		mesh.get_parent().remove_child(mesh)
		_skeleton.add_child(mesh)
		mesh.transform = Transform3D.IDENTITY
		mesh.skeleton = mesh.get_path_to(_skeleton)
		found.append(mesh)
	piece.free()
	return found


## The cape's morph-target tracks in the gear file, by clip name (class-gear.js keeps a gear clip only when
## the body has a clip of the same name).
func _load_cape_tracks(gear: String) -> void:
	if _cape_tracks.has(gear):
		return
	var tracks := {}
	var packed := load(gear) as PackedScene
	var scene := packed.instantiate()
	for player in scene.find_children("*", "AnimationPlayer", true, false):
		for clip in player.get_animation_list():
			var animation: Animation = player.get_animation(clip)
			var shapes := {}
			for track in animation.get_track_count():
				if animation.track_get_type(track) == Animation.TYPE_BLEND_SHAPE:
					shapes[str(animation.track_get_path(track).get_concatenated_subnames())] = track
			if not shapes.is_empty():
				tracks[str(clip)] = {"animation": animation, "shapes": shapes}
	scene.free()
	_cape_tracks[gear] = tracks


func _apply_cape(clip: String, time: float) -> void:
	if _cape_mesh == null or _library == null:
		return
	var entry: Dictionary = _cape_tracks.get(gear_path(class_id), {}).get(clip, {})
	for shape in CAPE_SHAPES:
		var index := _cape_mesh.find_blend_shape_by_name(shape)
		if index < 0:
			continue
		var value := 0.0
		if not entry.is_empty() and entry["shapes"].has(shape):
			var animation: Animation = entry["animation"]
			var looping: bool = _library.has_clip(clip) and _library.is_looping(clip)
			var t := fposmod(time, animation.length) if looping else clampf(time, 0.0, animation.length)
			value = animation.blend_shape_track_interpolate(entry["shapes"][shape], t)
		_cape_mesh.set_blend_shape_value(index, value)
		if _cape_mesh.has_meta("card_hull"):
			(_cape_mesh.get_meta("card_hull") as MeshInstance3D).set_blend_shape_value(index, value)


## A plain round shield (steel face, gold rim, boss in the middle) on the left hand's socket: the look of
## the procedural catalog shield (data/items/catalog.json round_shield).
func _build_shield() -> void:
	var attachment := BoneAttachment3D.new()
	attachment.name = "ShieldAttachment"
	attachment.bone_name = WEAPON_BONE_LEFT
	_skeleton.add_child(attachment)
	_shield = Node3D.new()
	_shield.quaternion = Quaternion.from_euler(shield_turn_degrees * PI / 180.0)
	_shield.position = SHIELD_OFFSET
	attachment.add_child(_shield)
	var parts := [
		[SHIELD_RADIUS, SHIELD_THICKNESS, 0.0, Color("5d6f8a")],
		[SHIELD_RADIUS * 1.08, SHIELD_THICKNESS * 0.7, 0.0, Color("c9a23a")],
		[SHIELD_RADIUS * 0.28, SHIELD_THICKNESS * 1.8, SHIELD_THICKNESS * 0.4, Color("c9a23a")],
	]
	for part in parts:
		var mesh := CylinderMesh.new()
		mesh.top_radius = part[0]
		mesh.bottom_radius = part[0]
		mesh.height = part[1]
		mesh.radial_segments = 20
		mesh.rings = 1
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.position = Vector3(0.0, part[2], 0.0)
		var material := ShaderMaterial.new()
		material.shader = ToonShader
		var c: Color = (part[3] as Color).srgb_to_linear()
		material.set_shader_parameter("base_color_linear", Vector3(c.r, c.g, c.b))
		instance.material_override = material
		instance.layers |= 1 << (CharacterLight.LAYER - 1)
		_shield.add_child(instance)
	_shield.visible = false


## Which shield shows (Boss 2026-11-11: the off-hand slot is Sword & Shield only):
## "file" = an equipped shield with its own model; "procedural" = the equipped procedural round_shield
## (or the class file's round_shield fallback); "class" = the Studio's "| Shield" gear piece when the
## slot is empty; "" = none (classes with off_hand "none").
func shield_kind() -> String:
	if _summoner:
		return ""  # the Summoner carries no weapon or shield
	var spec_off := str(class_data(motion()).get("off_hand", "none"))
	if spec_off == "none" or _dual_wield:
		return ""  # dual daggers fill the off hand (Boss 2026-12-10): no shield, not even the class gear's own
	if motion() != class_id and _offhand.is_empty():
		return ""  # a card holding another class's one-handed weapon shows a shield only when one is equipped
	if not _offhand.is_empty():
		var file := str(_offhand.get("path", ""))
		if not file.is_empty() and not is_studio_rig_file(file):
			return "file"
		# Boss 2026-11-12: the class armor's own Studio shield beats the flat procedural round_shield
		# (the starter shield has no model file); the refine aura still follows the off-hand item.
		if bool(_offhand.get("procedural", false)) and _gear_shield.is_empty():
			return "procedural"
	if not _gear_shield.is_empty():
		return "class"
	return "procedural" if spec_off == "round_shield" else ""


func _update_shield() -> void:
	var kind := shield_kind()
	var shown := _weapon_shown
	if _shield != null:
		_shield.visible = kind == "procedural" and shown
	for mesh in _gear_shield:
		mesh.visible = kind == "class" and shown
	var wanted := str(_offhand.get("path", "")) if kind == "file" else ""
	if wanted != _offhand_path and _skeleton != null:
		if _offhand_node != null:
			_offhand_node.get_parent().queue_free()
			_offhand_node = null
		_offhand_path = wanted
		var packed := load(wanted) as PackedScene if not wanted.is_empty() and ResourceLoader.exists(wanted) else null
		if packed != null:
			_offhand_node = _attach(packed, WEAPON_BONE_LEFT)
			_offhand_node.quaternion = Quaternion.from_euler(shield_turn_degrees * PI / 180.0)
			_offhand_node.scale = Vector3.ONE / maxf(model_scale(), 0.0001)
			_prepare_meshes()
	if _offhand_node != null:
		_offhand_node.visible = shown


## The meshes that show the shield now (refine aura, tests).
func shield_meshes() -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	match shield_kind():
		"class":
			found.append_array(_gear_shield)
		"procedural":
			if _shield != null:
				_find_meshes(_shield, found)
		"file":
			if _offhand_node != null:
				_find_meshes(_offhand_node, found)
	return found.filter(func(m): return m.name != "RefineAura")


func _union_bounds() -> AABB:
	var bounds := AABB()
	var first := true
	for mesh in _meshes:
		if not is_instance_valid(mesh) or not mesh.visible or str(mesh.name).ends_with("_StudioInk"):
			continue
		if mesh in _gear_weapons or mesh in _gear_shield:
			continue  # framing follows the body, not the reach of a bow or staff
		var current: AABB = mesh.transform * mesh.mesh.get_aabb()
		bounds = current if first else bounds.merge(current)
		first = false
	return bounds


## Bind-pose position copied into UV/UV2: the face artwork and hair strokes stay on the skin while it moves.
## (Only for the UV-less head and hair A-F; textured pieces keep their UV.)
static func _with_rest_coordinates(source: Mesh) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		uv.resize(positions.size())
		uv2.resize(positions.size())
		for i in positions.size():
			uv[i] = Vector2(positions[i].x, positions[i].y)
			uv2[i] = Vector2(positions[i].z, 0.0)
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		var flags := 0
		var bones = arrays[Mesh.ARRAY_BONES]
		if bones != null and positions.size() > 0 and bones.size() == positions.size() * 8:
			flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, flags)
		mesh.surface_set_material(surface, source.surface_get_material(surface))
	return mesh


## Bind-pose position in CUSTOM0 (RGBA float), for a head that keeps its UV for a texture (Viking war paint).
static func _with_rest_custom(source: Mesh) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var custom := PackedFloat32Array()
		custom.resize(positions.size() * 4)
		for i in positions.size():
			custom[i * 4] = positions[i].x
			custom[i * 4 + 1] = positions[i].y
			custom[i * 4 + 2] = positions[i].z
		arrays[Mesh.ARRAY_CUSTOM0] = custom
		var flags := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		var bones = arrays[Mesh.ARRAY_BONES]
		if bones != null and positions.size() > 0 and bones.size() == positions.size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, flags)
		mesh.surface_set_material(surface, source.surface_get_material(surface))
	return mesh


## The bare-skin colour of a race paint texture (a corner texel, linear): where the texture shows it, the
## card's skin colour is drawn instead (studio05_toon.gdshader albedo_is_paint).
static func _paint_ground(texture: Texture2D) -> Color:
	var key := texture.resource_path if not texture.resource_path.is_empty() else str(texture.get_instance_id())
	if not _paint_grounds.has(key):
		var image := texture.get_image()
		var ground := Color(0.72, 0.56, 0.48)
		if image != null:
			if image.is_compressed():
				image.decompress()
			ground = image.get_pixel(2, 2).srgb_to_linear()
		_paint_grounds[key] = ground
	return _paint_grounds[key]


static var _metal_masks: Dictionary = {}


static func _metal_mask(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if not _metal_masks.has(path) and ResourceLoader.exists(path):
		_metal_masks[path] = load(path) as Texture2D
	return _metal_masks.get(path)


func _prepare_meshes() -> void:
	for mesh in _meshes.duplicate():
		if not is_instance_valid(mesh) or mesh.has_meta("studio05"):
			continue
		mesh.set_meta("studio05", true)
		var label: String = str(mesh.name)
		var part: int = 1 if label.begins_with("Head_Anime") else (2 if label.begins_with("Hair_") else 0)
		var has_uv: bool = (mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV) != 0
		var rest: bool = part != 0 and not has_uv
		# A textured head (the Viking race head: its UV holds the war paint) keeps its UV; its bind-pose
		# positions go in CUSTOM0 so the face (eyes, blink, mouth) is still drawn in head coordinates.
		var rest_custom: bool = part == 1 and has_uv
		if rest:
			mesh.mesh = _with_rest_coordinates(mesh.mesh)
		elif rest_custom:
			mesh.mesh = _with_rest_custom(mesh.mesh)
		var first_texture: Texture2D = null
		var has_color := false
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			var material := ShaderMaterial.new()
			material.shader = ToonShader
			material.resource_name = original.resource_name if original != null else label
			material.set_shader_parameter("part", part)
			material.set_shader_parameter("has_rest", rest or rest_custom)
			material.set_shader_parameter("rest_in_custom", rest_custom)
			# The importer gives albedo_color in sRGB; the Studio multiplies in linear (three.js material.color).
			var color := (original.albedo_color if original != null else Color.WHITE).srgb_to_linear()
			if original != null and original.emission_enabled:  # the Runeborn runes' cyan layer (subtle)
				color = color.lerp(original.emission.srgb_to_linear(), RUNE_GLOW)
			material.set_meta("file_color", color)
			material.set_shader_parameter("base_color_linear", Vector3(color.r, color.g, color.b))
			if original != null and original.albedo_texture != null:
				material.set_shader_parameter("use_albedo_tex", true)
				material.set_shader_parameter("albedo_tex", original.albedo_texture)
				first_texture = original.albedo_texture
				if part == 1:  # a painted race head: the texture is bare skin + paint; the skin follows the card
					var ground := _paint_ground(original.albedo_texture)
					material.set_shader_parameter("albedo_is_paint", true)
					material.set_shader_parameter("paint_ground", Vector3(ground.r, ground.g, ground.b))
					material.set_meta("skin_paint", true)
			var format: int = mesh.mesh.surface_get_format(surface)
			if original != null and original.normal_enabled and original.normal_texture != null and (format & Mesh.ARRAY_FORMAT_TANGENT):
				material.set_shader_parameter("use_normal_tex", true)
				material.set_shader_parameter("normal_tex", original.normal_texture)
			if format & Mesh.ARRAY_FORMAT_COLOR:
				material.set_shader_parameter("use_vertex_color", true)
				has_color = true
			if part == 2:
				material.set_shader_parameter("hair_part", 0.009 if label.begins_with("Hair_A") else -0.003)
				material.set_shader_parameter("painted_bangs", 0.0 if label.substr(5, 1) in ["C", "D", "E", "F", "G", "I"] else 1.0)
			if card_ink:
				material.set_shader_parameter("card_ink", true)
			if MetalGlint.is_metal_material(material.resource_name) and Options.enabled(MetalGlint.OPTION):
				MetalGlint.apply(material, _metal_mask(MetalGlint.mask_path(material.resource_name)))  # level-15 armour and weapons only
			mesh.set_surface_override_material(surface, material)
			_toon.append(material)
		if mesh.has_meta("no_ink_hull"):
			pass  # a face overlay (Runeborn runes) lies on the head: an outline would ring every rune
		elif card_ink:
			var skipped := ink_hull_skip.any(func(word): return label.contains(word)) and not is_weapon_piece(label)
			if skipped: pass
			elif part != 0 or ink_hull_min_triangles <= 0 or is_weapon_piece(label) or _triangles(mesh.mesh) >= ink_hull_min_triangles:
				_add_card_hull(mesh, part, rest or rest_custom, has_color, rest_custom)
		elif part != 0:
			var hull := MeshInstance3D.new()
			hull.name = label + "_StudioInk"
			hull.mesh = mesh.mesh
			hull.skin = mesh.skin
			mesh.add_child(hull)
			hull.skeleton = hull.get_path_to(_skeleton)
			var ink := ShaderMaterial.new()
			ink.shader = InkShader
			ink.set_shader_parameter("grow", 0.0019 if part == 2 else 0.0014)
			ink.set_shader_parameter("is_hair", part == 2)
			ink.set_shader_parameter("has_rest", rest or rest_custom)
			ink.set_shader_parameter("rest_in_custom", rest_custom)
			ink.set_shader_parameter("use_vertex_color", has_color)
			if first_texture != null and part == 2:
				ink.set_shader_parameter("use_albedo_tex", true)
				ink.set_shader_parameter("albedo_tex", first_texture)
			hull.material_override = ink
			hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hull.set_meta("studio05_ink", part)
	CharacterLight.prepare(_model_root)


static func _triangles(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var indices = arrays[Mesh.ARRAY_INDEX]
		count += (indices.size() if indices != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return count


## Card ink line (card_ink): a child drawing `mesh` again, pushed out by a card-relative width, back faces in
## brown ink. Moved by the same bones and blend shapes (the cape hull copies the cape's weights, _apply_cape).
func _add_card_hull(mesh: MeshInstance3D, part: int, rest: bool, has_color: bool, rest_custom: bool = false) -> void:
	var hull := MeshInstance3D.new()
	hull.name = str(mesh.name) + "_StudioInk"  # (the suffix keeps it out of the bounds, _union_bounds)
	hull.mesh = mesh.mesh
	hull.skin = mesh.skin
	mesh.add_child(hull)
	hull.skeleton = hull.get_path_to(_skeleton)
	var ink := ShaderMaterial.new()
	ink.shader = CardInkShader
	ink.set_shader_parameter("line_fraction", card_ink_line * (0.8 if part == 1 else 1.0))
	ink.set_shader_parameter("line_world", ink_line_world * (0.8 if part == 1 else 1.0))
	ink.set_shader_parameter("min_pixels", ink_min_pixels)
	ink.set_shader_parameter("max_pixels", ink_max_pixels)
	ink.set_shader_parameter("is_hair", part == 2)
	ink.set_shader_parameter("eye_cut", part == 1)
	ink.set_shader_parameter("has_rest", rest)
	ink.set_shader_parameter("rest_in_custom", rest_custom)
	ink.set_shader_parameter("use_vertex_color", has_color)
	if ink_tint > 0.0:  # battle: the line takes a darkened copy of the piece's own colour (_apply_colors keeps it current)
		ink.set_shader_parameter("ink_tint", ink_tint)
		ink.set_shader_parameter("fade_floor", ink_fade_floor)
		ink.set_shader_parameter("ink_shade", ink_shade)
		if ink_color.a > 0.0:
			var ink_lin := ink_color.srgb_to_linear()
			ink.set_shader_parameter("ink_linear", Vector3(ink_lin.r, ink_lin.g, ink_lin.b))
		var toon := mesh.get_surface_override_material(0) as ShaderMaterial
		if toon != null:
			ink.set_shader_parameter("base_color_linear", toon.get_shader_parameter("base_color_linear"))
			if toon.get_shader_parameter("use_albedo_tex"):
				ink.set_shader_parameter("use_albedo_tex", true)
				ink.set_shader_parameter("albedo_tex", toon.get_shader_parameter("albedo_tex"))
	hull.material_override = ink
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hull.set_meta("studio05_ink", part)
	mesh.set_meta("card_hull", hull)


## Hair colour (index.html updateColors: material.color.set(#hair-color) on Hair_* meshes, multiplied in the
## shader by the hair's vertex colours / Hair G texture, as three.js does): the chosen colour (a card's
## hair_color via ItemAssets.card_appearance), else #6F657F for hairs A/B and white for
## C-G and I (their colour lives in the file: vertex colours, or Hair G / I texture).
func _hair_linear() -> Color:
	var chosen := _hair_color if _custom_hair else (LIGHT_HAIR if _hair_letter in ["c", "e", "f", "g", "i"] else DEFAULT_HAIR)
	return chosen.srgb_to_linear()


func _apply_colors() -> void:
	var hair := _hair_linear()
	var iris := _iris.srgb_to_linear()
	for material in _toon:
		var label := material.resource_name.to_lower()
		var part := int(material.get_shader_parameter("part"))
		if part == 2:
			material.set_shader_parameter("base_color_linear", Vector3(hair.r, hair.g, hair.b))
		elif label.contains("skin") or material.get_meta("skin_paint", false):
			material.set_shader_parameter("base_color_linear", Vector3(_skin.r, _skin.g, _skin.b))
		if part == 1:
			material.set_shader_parameter("iris_tint", Vector3(iris.r, iris.g, iris.b))
			material.set_shader_parameter("iris_style", _iris_style)
			material.set_shader_parameter("makeup_style", _makeup)
			material.set_shader_parameter("blink", _blink)
		material.set_shader_parameter("flash", Vector4(_flash.r, _flash.g, _flash.b, _flash.a))
	if ink_tint > 0.0:  # (battle ink: each hull follows its piece's colour; the hair loop below sets the hair's)
		for mesh in _meshes:
			if is_instance_valid(mesh) and mesh.has_meta("card_hull") and is_instance_valid(mesh.get_meta("card_hull")):
				var toon := (mesh as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
				var hull_ink := (mesh.get_meta("card_hull") as MeshInstance3D).material_override as ShaderMaterial
				if toon != null and hull_ink != null:
					hull_ink.set_shader_parameter("base_color_linear", toon.get_shader_parameter("base_color_linear"))
	for mesh in _hair_meshes:
		for hull in mesh.get_children():
			if hull is MeshInstance3D and hull.material_override is ShaderMaterial:
				hull.material_override.set_shader_parameter("base_color_linear", Vector3(hair.r, hair.g, hair.b))


## Switches the class (data/classes/<id>.json): its body file, gear, animation library and shield.
func set_class(id: String) -> void:
	if id == class_id and _library != null:
		return
	if class_data(id).is_empty():
		return
	_load_variant(id, _hair_letter, _silver)


func _fit_weapon() -> void:
	var spec := class_data(motion())
	# The class gear carries the class weapon (class-gear.js): the item weapon stays in the socket
	# (swing trails, skills) but is not drawn over it.
	var shown := bool(spec.get("weapon_visible", true)) and _gear_weapons.is_empty() and _weapon_shown
	var scale_by := float(spec.get("weapon_scale", 1.0)) / maxf(model_scale(), 0.0001)
	for node in [_weapon_node, _weapon_left]:
		if node != null:
			node.visible = shown
			node.scale = Vector3.ONE * scale_by
	for mesh in _gear_weapons:
		mesh.visible = _weapon_shown
	_update_shield()


## Hides the weapons in the hands without unequipping them (a spear pack throws it and catches it again).
func set_weapon_visible(shown: bool) -> void:
	_weapon_shown = shown
	_fit_weapon()


## True when the class gear draws the class weapon (the item weapon is then kept hidden in the socket).
func has_class_weapon() -> bool:
	return not _gear_weapons.is_empty()


func set_appearance(appearance: Dictionary) -> void:
	var choices: Dictionary = appearance.get("choices", {})
	var silver := false  # the old account-wide fashion is gone (Boss 2026-11-13); the card's outfit sets it below
	var hair := hair_for(str(choices.get("hair_style", "")))
	if appearance.has("studio_hair"):  # the card's own look (CardDeck.look_of) wins
		hair = hair_for(str(appearance["studio_hair"]))
		silver = bool(appearance.get("studio_silver", silver))
	_custom_hair = appearance.has("hair") and not bool(appearance.get("hair_natural", true))
	_hair_color = appearance["hair"] if _custom_hair else DEFAULT_HAIR
	_iris_style = int(appearance.get("iris_style", 0))
	if not IRIS_STYLES.has(_iris_style):
		_iris_style = 0
	if appearance.has("eye_color") and str(appearance.get("eye_color_id", "")) not in ["", "original", "default"]:
		_iris = appearance["eye_color"]
	elif _iris_style != 0:
		_iris = Color(str(IRIS_STYLES[_iris_style]))  # index.html: a preset brings its own data-color
	else:
		_iris = DEFAULT_IRIS
	if appearance.has("skin") and str(choices.get("skin", "default")) not in ["default", ""]:
		_skin = (appearance["skin"] as Color).srgb_to_linear()
	else:
		_skin = SKIN_LINEAR
	_makeup = makeup_style(str(choices.get("makeup", "")))
	if appearance.has("blink_mode"):
		set_blink_mode(str(appearance["blink_mode"]))
	_load_variant(class_id, hair, silver)
	_apply_colors()


## eye-makeup.js makeupStyle for a makeup id. The Studio menu: 0 Anime Soft, 1 Sharp Wing, 2 natural (no makeup).
## The card's "none" is the Studio's natural / no-makeup set (PO default 2026-11-12, docs/po_defaults.md);
## any other id (the account look's "" / old ids) keeps Anime Soft.
static func makeup_style(id: String) -> int:
	match id:
		"anime_soft":
			return 0
		"sharp_wing":
			return 1
		"natural", "none":
			return 2
	return 0


## The head mesh on show (Head_Anime), null before load.
func shown_head() -> MeshInstance3D:
	for mesh in _body_meshes:
		if is_instance_valid(mesh) and str(mesh.name).begins_with("Head_Anime") and mesh.visible:
			return mesh
	return null


## Files skinned to this 102-joint Studio rig (same joints, order and bind pose: tools/items/split_race_outfits.py
## checks the delivery): the race gear folders. Other armour files are on the old 93-joint rig.
static func is_studio_rig_file(file: String) -> bool:
	return file.begins_with("res://art/armor/race_") or file.begins_with("res://art/weapons/race_")


## The worn Studio armour pieces: slot -> file ({} = the class suit).
func worn_studio_armor() -> Dictionary:
	var result := {}
	for slot_id in _worn:
		result[slot_id] = _worn[slot_id]["path"]
	return result


## Puts _armor_wanted on the skeleton. Any worn piece switches the look to the base body + worn pieces + the
## class weapons (class-gear.js 'weapons' mode, like Silver Silk); none = the class suit as the Studio shows it.
func _wear_studio_armor() -> void:
	if _skeleton == null:
		return
	for slot_id in _worn.keys():
		if _armor_wanted.get(slot_id, "") == _worn[slot_id]["path"]:
			continue
		for mesh in _worn[slot_id]["meshes"]:
			_meshes.erase(mesh)
			_retired.append(mesh.mesh)
			mesh.queue_free()
		_worn.erase(slot_id)
	var added := false
	for slot_id in _armor_wanted:
		if _worn.has(slot_id):
			continue
		var pieces := _merge(str(_armor_wanted[slot_id]), func(_n: String) -> bool: return true)
		if pieces.is_empty():
			continue
		_meshes.append_array(pieces)
		_worn[slot_id] = {"path": str(_armor_wanted[slot_id]), "meshes": pieces}
		added = true
	var dressed := not _worn.is_empty()
	_mask_body()
	for mesh in _gear_meshes:
		if not (mesh in _class_weapons or mesh in _class_shield or mesh in _race_weapon_meshes):
			mesh.visible = not dressed  # the class suit (and its cape / neck fitting) steps aside
	for mesh in _body_meshes:
		if str(mesh.name) == "Base_Body":
			mesh.visible = dressed or _silver
	if added and not _toon.is_empty():
		_prepare_meshes()
		_apply_colors()


## Base_Body without the triangles the worn pieces cover (BODY_COVER); the whole body when nothing is worn.
func _mask_body() -> void:
	var body: MeshInstance3D = null
	for mesh in _body_meshes:
		if is_instance_valid(mesh) and str(mesh.name) == "Base_Body":
			body = mesh
	if body == null or _body_full == null:
		return
	var covered: Array[String] = []
	for slot_id in ["shirt", "armband", "pants", "shoes"]:
		if _worn.has(slot_id):
			covered.append(slot_id)
	if _worn.has("shirt") and _worn.has("armband"):
		covered.append("shirt+armband")
	var key := ",".join(covered)
	var wanted: Mesh = _body_full
	if not covered.is_empty():
		if not _masked_bodies.has(key):
			_masked_bodies[key] = masked_body(_body_full, body.skin, covered)
		wanted = _masked_bodies[key]
	if body.mesh == wanted:
		return
	var materials := []
	for surface in body.get_surface_override_material_count():
		materials.append(body.get_surface_override_material(surface))
	body.mesh = wanted
	if body.has_meta("card_hull"):
		(body.get_meta("card_hull") as MeshInstance3D).mesh = wanted
	for surface in mini(materials.size(), body.get_surface_override_material_count()):
		body.set_surface_override_material(surface, materials[surface])


## A copy of `source` (skinned by `skin`) without the triangles whose three corners are each moved most by a bone
## of the `covered` BODY_COVER groups. Vertex data is copied as it is (only the index list shrinks).
static func masked_body(source: Mesh, skin: Skin, covered: Array) -> ArrayMesh:
	var hidden_bind := {}
	for bind in skin.get_bind_count():
		var bone := str(skin.get_bind_name(bind)).replace("mixamorig_", "").replace("mixamorig:", "")
		for group in covered:
			for name in BODY_COVER.get(group, []):
				if bone == name or (name.begins_with("Hand") and bone.contains(name)):
					hidden_bind[bind] = true
	var mesh := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var per := 8 if bones != null and bones.size() == count * 8 else 4
		var hide := PackedByteArray()
		hide.resize(count)
		for v in count:
			var best := 0
			for k in range(1, per):
				if weights[v * per + k] > weights[v * per + best]:
					best = k
			hide[v] = 1 if hidden_bind.has(int(bones[v * per + best])) else 0
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for t in range(0, indices.size(), 3):
			if hide[indices[t]] == 1 and hide[indices[t + 1]] == 1 and hide[indices[t + 2]] == 1:
				continue
			kept.append(indices[t])
			kept.append(indices[t + 1])
			kept.append(indices[t + 2])
		arrays[Mesh.ARRAY_INDEX] = kept
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
		mesh.surface_set_material(surface, source.surface_get_material(surface))
	return mesh


## Puts the equipped race shield (an off-hand item whose file is on the Studio rig, skinned to LeftForeArm like the
## class gear's "| Shield") on the body. It then counts as the shown gear shield (shield_kind() "class").
func _wear_race_shield() -> void:
	if _skeleton == null:
		return
	var current := str(_race_shield_meshes[0].get_meta("race_shield_file", "")) if not _race_shield_meshes.is_empty() else ""
	if current != _race_shield_wanted:
		for mesh in _race_shield_meshes:
			_meshes.erase(mesh)
			_gear_meshes.erase(mesh)
			_retired.append(mesh.mesh)
			mesh.queue_free()
		_race_shield_meshes.clear()
		if not _race_shield_wanted.is_empty():
			_race_shield_meshes = _merge(_race_shield_wanted, func(_n: String) -> bool: return true)
		for mesh in _race_shield_meshes:
			mesh.set_meta("race_shield_file", _race_shield_wanted)
		_meshes.append_array(_race_shield_meshes)
		_gear_meshes.append_array(_race_shield_meshes)
		if not _race_shield_meshes.is_empty() and not _toon.is_empty():
			_prepare_meshes()
			_apply_colors()
	_pick_gear_shield()


## The gear shield on show: an equipped race shield, else a "| Shield" in the race weapon file, else the class
## gear's own. The others are hidden.
func _pick_gear_shield() -> void:
	var chosen: Array[MeshInstance3D] = _class_shield
	if not _race_shield_meshes.is_empty():
		chosen = _race_shield_meshes
	elif not _weapon_file_shield.is_empty():
		chosen = _weapon_file_shield
	for list in [_class_shield, _weapon_file_shield, _race_shield_meshes]:
		if list != chosen:
			for mesh in list:
				if is_instance_valid(mesh):
					mesh.visible = false
	_gear_shield = chosen.duplicate()
	_update_shield()


## Puts _race_weapon_wanted in the hands: its skinned "| Sword/Shield/Bow/Quiver/Staff/Spellbook" pieces take the
## class gear weapon's place (a "| Shield" piece also replaces the class shield); "" = the class gear's own.
func _wear_race_weapon() -> void:
	if _skeleton == null:
		return
	var current := str(_race_weapon_meshes[0].get_meta("race_weapon_file", "")) if not _race_weapon_meshes.is_empty() else ""
	if current == _race_weapon_wanted and _weapon_motion == motion():
		return
	_weapon_motion = motion()
	for mesh in _race_weapon_meshes:
		_meshes.erase(mesh)
		_gear_meshes.erase(mesh)
		_retired.append(mesh.mesh)
		# Leave the tree NOW: a node that is only queued to free still holds its name, so a race file dressed over another in
		# the same frame got auto-named meshes ("@MeshInstance3D@19"), weapon_kind() read "" and the class weapon stayed visible.
		if mesh.get_parent() != null:
			mesh.get_parent().remove_child(mesh)
		mesh.queue_free()
	_race_weapon_meshes.clear()
	var pieces: Array[MeshInstance3D] = []
	if not _race_weapon_wanted.is_empty():
		pieces = _merge(_race_weapon_wanted, func(_n: String) -> bool: return true)
	var weapons: Array[MeshInstance3D] = []
	var shields: Array[MeshInstance3D] = []
	for mesh in pieces:
		mesh.set_meta("race_weapon_file", _race_weapon_wanted)
		if str(mesh.name).contains("| Shield"):
			shields.append(mesh)
		else:
			weapons.append(mesh)
	_race_weapon_meshes = pieces
	_meshes.append_array(pieces)
	_gear_meshes.append_array(pieces)
	# A file without skinned meshes is a hand-held prop: it goes in the right-hand socket (attach_weapon.R) like the
	# model team's weapons, and the class gear weapon steps aside.
	var socket_prop := pieces.is_empty() and not _race_weapon_wanted.is_empty() and ResourceLoader.exists(_race_weapon_wanted)
	if socket_prop:
		_show_weapon(_race_weapon_wanted, "race")
	# A race file replaces the class pieces of the kinds it brings ("| Bow" also takes the class "| Bow string",
	# "| Sword" the greatsword's blade/guard/grip/pommel); the class's other kit stays: the archer's "| Quiver" /
	# "| Quiver arrows" and the mage's "| Spellbook" (worn on the hips, no race version delivered; PO default 2026-11-13).
	var replaced := {}
	for mesh in weapons:
		replaced[weapon_kind(str(mesh.name))] = true
	var kept: Array[MeshInstance3D] = []
	# Boss 2026-12-10: a card holding another class's weapon family shows none of its own class weapon kit (the
	# greatsword card's sword with a bow in hand, the mage's staff and spellbook with a hammer).
	var foreign := motion() != class_id
	for mesh in _class_weapons:
		var keep := not socket_prop and not foreign and not replaced.has(weapon_kind(str(mesh.name)))
		mesh.visible = keep and _weapon_shown
		if keep:
			kept.append(mesh)
	for mesh in _class_shield:
		mesh.visible = false
	if weapons.is_empty():
		_gear_weapons = kept
	else:
		_gear_weapons = weapons.duplicate()
		_gear_weapons.append_array(kept)
	_weapon_file_shield = shields
	_pick_gear_shield()
	if not pieces.is_empty() and not _toon.is_empty():
		_prepare_meshes()
		_apply_colors()
	_fit_weapon()


func dress(looks: Dictionary) -> void:
	if _skeleton == null:
		return
	if looks.has("class"):
		set_class(str(looks["class"]))
	if looks.has("appearance"):
		set_appearance(looks["appearance"])
	if looks.has("offhand"):
		_offhand = looks["offhand"] if looks["offhand"] is Dictionary else {}
		var shield_file := str(_offhand.get("path", ""))
		_race_shield_wanted = shield_file if is_studio_rig_file(shield_file) else ""
		_wear_race_shield()
	if looks.has("weapon"):
		var weapon: Dictionary = looks["weapon"]
		_dual_wield = bool(weapon.get("dual", false))
		set_motion_class(str(weapon.get("motion", "")))  # before the weapon goes in: its clips, scale and class kit
		var file := str(weapon.get("path", ""))
		if is_studio_rig_file(file):  # a race weapon on the Studio rig replaces the class gear's weapon pieces
			_race_weapon_wanted = file
			set_weapon(str(weapon.get("style", "")))
		else:
			_race_weapon_wanted = ""
			if not file.is_empty():
				_show_weapon(file, str(weapon.get("family", "")))
			else:
				set_weapon(str(weapon.get("style", "")))
		_wear_race_weapon()
	var armor_given := false
	for slot_id in BODY_SLOTS:
		armor_given = armor_given or looks.has(slot_id)
	if armor_given:  # ItemAssets.looks() always lists every body slot; a look without them leaves the armour alone
		var wanted := {}
		for slot_id in BODY_SLOTS:
			var file := str(looks.get(slot_id, ""))
			if is_studio_rig_file(file):  # older armour files (the 93-joint rig) cannot go on this body
				wanted[slot_id] = file
		if wanted != _armor_wanted:
			_armor_wanted = wanted
			_wear_studio_armor()
	_update_shield()
	_apply_equipment_refine(looks.get("refine", {}))


## The base aura on the item weapon, plus the class weapon pieces (weapon level) and the shield on show
## (off-hand level).
func _apply_equipment_refine(levels: Dictionary) -> void:
	super._apply_equipment_refine(levels)
	var kind := shield_kind()
	var offhand_level := int(levels.get("offhand", 0))
	for mesh in _gear_weapons:
		RefineEffect.apply(mesh, int(levels.get("weapon", 0)), _skeleton)
	for mesh in _gear_shield:
		RefineEffect.apply(mesh, offhand_level if kind == "class" else 0, _skeleton)
	for holder in [_shield, _offhand_node]:
		if holder == null:
			continue
		var meshes: Array[MeshInstance3D] = []
		_find_meshes(holder, meshes)
		var shown: bool = (holder == _shield and kind == "procedural") or (holder == _offhand_node and kind == "file")
		for mesh in meshes:
			if mesh.name != "RefineAura":
				RefineEffect.apply(mesh, offhand_level if shown else 0, _skeleton)


## eyes/blink.js: "auto" blinks (the Studio's only behaviour), "open" / "closed" hold the lids.
func set_blink_mode(mode: String) -> void:
	blink_enabled = mode != "open" and mode != "closed"
	_blink = 1.0 if mode == "closed" else 0.0
	_blink_clock = 0.0
	_blink_start = BLINK_FIRST
	_set_blink_uniform()


## blink.js blinkAmount(): fast close, brief contact, slower opening (smoothstep easing).
static func blink_amount(elapsed: float) -> float:
	if elapsed < 0.0:
		return 0.0
	if elapsed < BLINK_CLOSE:
		return smoothstep(0.0, 1.0, elapsed / BLINK_CLOSE)
	if elapsed < BLINK_CLOSE + BLINK_HOLD:
		return 1.0
	return 1.0 - smoothstep(0.0, 1.0, (elapsed - BLINK_CLOSE - BLINK_HOLD) / BLINK_OPEN)


func _update_blink(delta: float) -> void:
	if not blink_enabled:
		return
	if delta > 0.5:  # blink.js: a long gap (hidden tab, throttled portrait) restarts the wait
		_blink_clock = 0.0
		_blink_start = BLINK_FIRST
	_blink_clock += minf(delta, 0.5)
	var elapsed := _blink_clock - _blink_start
	var value := blink_amount(elapsed)
	if elapsed >= BLINK_CLOSE + BLINK_HOLD + BLINK_OPEN:
		_blink_clock = 0.0
		_blink_start = BLINK_DOUBLE_GAP if _blink_rng.randf() < BLINK_DOUBLE_CHANCE else BLINK_GAP_MIN + _blink_rng.randf() * BLINK_GAP_SPAN
		value = 0.0
	if value != _blink:
		_blink = value
		_set_blink_uniform()


func _set_blink_uniform() -> void:
	for material in _toon:
		if int(material.get_shader_parameter("part")) == 1:
			material.set_shader_parameter("blink", _blink)


func blink_value() -> float:
	return _blink


func apply_pose(delta: float) -> void:
	if not _motion_pending.is_empty() and ResourceLoader.exists(str(class_data(_motion_pending).get("animations", ""))):
		set_motion_class(_motion_pending)  # its content pack has landed
	super.apply_pose(delta)
	_update_blink(delta)
	_float_book()


func is_hair_shown() -> bool:
	return not _hair_meshes.is_empty()


func tint(color: Color) -> void:
	_flash = color if color.a > 0.0 else Color(0, 0, 0, 0)
	for material in _toon:
		material.set_shader_parameter("flash", Vector4(_flash.r, _flash.g, _flash.b, _flash.a))


func _show_weapon(path: String, family: String) -> void:
	_weapon_args = [path, family]
	super._show_weapon(path, family)
	var grip := Quaternion.from_euler(weapon_grip_degrees * PI / 180.0)
	_grip_ours = grip
	_grip_own = grip
	for node in [_weapon_node, _weapon_left]:
		if node != null:
			node.quaternion = grip
	_fit_weapon()  # (the weapons are authored in meters for a 1.35m body: counter the model scale; class scale on top)


## Ultimates/skills authored for the old rig play the source's sweeping spin slash (attack_2) instead.
func show_skill_clip(_set: RefCounted, clip: String, time: float) -> void:
	if _library == null or clip.is_empty():
		return
	var wanted := str(class_data(motion()).get("moves", {}).get("ultimate", "attack_2"))
	_skill_clip = {"set": _library, "clip": wanted, "time": minf(time, _library.length(wanted))}


## Plays `clip` (a clip of this class's animation file, e.g. an idle variant from data/classes/<id>.json
## "idle_variants") whenever the pose is a plain idle, cross-fading from what was shown over `blend_seconds`.
## "" or the class idle goes back to the class idle. Display only: other poses (run, attacks, hurt) are unchanged.
## Returns false when the clip is not in the file.
func play_idle_clip(clip: String, blend_seconds: float = 0.5) -> bool:
	if _library == null:
		return false
	var main := str(class_data(motion()).get("states", {}).get("idle", "idle"))
	var wanted := "" if clip == main else clip
	if not wanted.is_empty() and not _library.has_clip(wanted):
		return false
	if wanted == _idle_clip:
		return true
	_idle_from = _idle_clip if not _idle_clip.is_empty() else main
	_idle_from_start = _idle_start if not _idle_clip.is_empty() else 0.0
	_idle_clip = wanted
	_idle_start = _clock
	_idle_blend = maxf(blend_seconds, 0.0)
	return true


## Seconds of a clip of this class's file (0 when it is not there).
func clip_length(clip: String) -> float:
	return _library.length(clip) if _library != null and _library.has_clip(clip) else 0.0


## Class skills v2 (client/skills/class_skill_motion.gd frame()): one frame of this class's own clips, with an optional
## cross-fade from the previous segment's last pose. Wins over the pose until clear_class_skill_frame().
func show_class_skill_frame(pose: Dictionary) -> bool:
	if _library == null or not _library.has_clip(str(pose.get("clip", ""))):
		return false
	var active := {"set": _library, "clip": str(pose["clip"]), "time": float(pose["time"])}
	if pose.has("from") and _library.has_clip(str(pose["from"])):
		active["from"] = str(pose["from"])
		active["from_time"] = float(pose["from_time"])
		active["weight"] = float(pose["weight"])
	_skill_clip = active
	return true


func clear_class_skill_frame() -> void:
	_skill_clip = {}


## Build-system skills (client/skills/build_skill_motion.gd, played by client/fighter_view.gd from "build_cast"): one
## frame of a clip of the clip set on show (motion()), laid OVER whatever the pose is: `weight` 0..1 (the view fades it
## in/out), `upper` = only the spine, neck, head, arms and hands (a triggered cast while the legs keep walking).
## {} pose or a clip this set lacks clears it. Display only.
var _build_overlay := {}

func show_build_motion(pose: Dictionary, weight: float, upper: bool = false) -> bool:
	if _library == null or pose.is_empty() or not _library.has_clip(str(pose.get("clip", ""))):
		_build_overlay = {}
		return false
	_build_overlay = {"pose": pose, "weight": clampf(weight, 0.0, 1.0), "upper": upper}
	return true


func clear_build_motion() -> void:
	_build_overlay = {}


## The build-skill frame on show ({} = none): {pose {clip, time, from?, ...}, weight, upper}. Tests and shots.
func build_motion() -> Dictionary:
	return _build_overlay


static func is_upper_bone(bone_name: String) -> bool:
	for part in ["Spine", "Neck", "Head", "Shoulder", "Arm", "Hand"]:
		if bone_name.contains(part):
			return true
	return false


func _with_build_overlay(sample: Dictionary) -> Dictionary:
	var pose: Dictionary = _build_overlay["pose"]
	var over: Dictionary = _library.sample(str(pose["clip"]), float(pose["time"]))
	if pose.has("from") and _library.has_clip(str(pose["from"])):
		over = _blend_samples(_library.sample(str(pose["from"]), float(pose["from_time"])), over, float(pose["weight"]))
	var weight := float(_build_overlay["weight"])
	var upper := bool(_build_overlay["upper"])
	if weight >= 1.0 and not upper:
		return over
	var mixed := _blend_samples(sample, over, weight)
	if not upper:
		return mixed
	for bone_name in mixed.keys():
		if not is_upper_bone(bone_name):
			if sample.has(bone_name):
				mixed[bone_name] = sample[bone_name]
			else:
				mixed.erase(bone_name)
	return mixed


## The idle clip on show ("" = the class idle).
func idle_clip() -> String:
	return _idle_clip


func _clip_time(clip: String, phase: String, amount: float) -> float:
	var meta: Dictionary = _library._clips[clip]["meta"]
	var begin := float(meta.get("begin", 0.0))
	var windup_end := float(meta.get("windup_end", _library.length(clip) * 0.3))
	var strike_end := float(meta.get("strike_end", _library.length(clip) * 0.5))
	var finish := float(meta.get("finish", _library.length(clip)))
	amount = clampf(amount, 0.0, 1.0)
	match phase:
		"windup":
			return lerpf(begin, windup_end, amount)
		"strike":
			return lerpf(windup_end, strike_end, amount)
	return lerpf(strike_end, finish, amount)


func _active_clip() -> Dictionary:
	if _library == null:
		return {}
	if not _skill_clip.is_empty():
		return _skill_clip
	var spec := class_data(motion())
	var moves: Dictionary = spec.get("moves", {})
	var states: Dictionary = spec.get("states", {})
	var kind := str(_pose["kind"])
	var clip: String = str(states.get("idle", "idle"))
	var time := _clock
	var amount := float(_pose["amount"])
	if bool(_pose["lying"]):
		time = 0.0
	elif not str(_pose["clip"]).is_empty() and not str(_pose["phase"]).is_empty():
		clip = str(moves.get(str(_pose["clip"]), moves.get("kick", clip) if kind in ["kick", "flying_kick"] else moves.get("light_1", clip)))
		return {"set": _library, "clip": clip, "time": _clip_time(clip, str(_pose["phase"]), amount)}
	elif kind in ["run", "walk"] and bool(_pose["grounded"]):
		clip = str(states.get("run", "run"))
		time = _clock * clampf(float(_pose["speed"]), 0.6, 1.4) * 1.1
	elif kind == "guard":
		clip = str(states.get("guard", clip))
	elif kind == "slide":
		clip = str(states.get("slide", clip))
		time = clampf(amount, 0.0, 1.0) * _library.length(clip)
	elif kind in ["hurt", "launched"]:
		clip = str(states.get(kind, clip))
		time = clampf(amount, 0.0, 1.0) * _library.length(clip)
	elif not bool(_pose["grounded"]):
		clip = str(states.get("air", clip))
		time = clampf(amount, 0.0, 1.0) * _library.length(clip)
	else:
		return _idle_active(clip)
	return {"set": _library, "clip": clip, "time": time}


## The plain idle: the class idle (on the model clock, as before) or the chosen variant (from its start,
## play_idle_clip), with the fade from the previous one.
func _idle_active(main: String) -> Dictionary:
	var clip := _idle_clip if not _idle_clip.is_empty() and _library.has_clip(_idle_clip) else main
	var active := {"set": _library, "clip": clip, "time": _clock if clip == main else _clock - _idle_start}
	var since := _clock - _idle_start
	if not _idle_from.is_empty() and _idle_from != clip and _library.has_clip(_idle_from) and since < _idle_blend:
		active["from"] = _idle_from
		active["from_time"] = _clock if _idle_from == main else _clock - _idle_from_start
		active["weight"] = since / maxf(_idle_blend, 0.001)
	return active


func _apply_clip(active: Dictionary) -> void:
	var sample: Dictionary = active["set"].sample(active["clip"], active["time"])
	if active.has("from"):  # idle variant crossfade (play_idle_clip)
		sample = _blend_samples(active["set"].sample(active["from"], active["from_time"]), sample, float(active["weight"]))
	if not _build_overlay.is_empty() and _library != null and _library.has_clip(str(_build_overlay["pose"]["clip"])):  # a build skill cast over the pose (show_build_motion)
		sample = _with_build_overlay(sample)
		if float(_build_overlay["weight"]) >= 0.5 and not bool(_build_overlay["upper"]):
			active = {"clip": str(_build_overlay["pose"]["clip"]), "time": float(_build_overlay["pose"]["time"])}  # (the cape follows the cast clip)
	_apply_cape(str(active["clip"]), float(active["time"]))
	for bone_name in _bone_index:
		var values: Dictionary = sample.get(bone_name, {})
		_move_bone_to(bone_name, values.get("rotation", _rest[bone_name]))
		if values.has("position"):
			var index: int = _bone_index[bone_name]
			var target: Vector3 = values["position"]
			if bone_name == HIPS:  # in place: the game moves the body, keep the bounce
				target.x = _rest_position[HIPS].x
				target.z = _rest_position[HIPS].z
			_skeleton.set_bone_pose_position(index, _skeleton.get_bone_pose_position(index).lerp(target, _follow))


## `a` toward `b` by `weight` (0 = a, 1 = b), bone by bone; a bone missing from one side uses its rest pose.
func _blend_samples(a: Dictionary, b: Dictionary, weight: float) -> Dictionary:
	var w := smoothstep(0.0, 1.0, clampf(weight, 0.0, 1.0))
	var out := {}
	for bone_name in _bone_index:
		if not a.has(bone_name) and not b.has(bone_name):
			continue
		var from: Dictionary = a.get(bone_name, {})
		var to: Dictionary = b.get(bone_name, {})
		var values := {}
		var rest: Quaternion = _rest.get(bone_name, Quaternion.IDENTITY)
		values["rotation"] = (from.get("rotation", rest) as Quaternion).slerp(to.get("rotation", rest), w)
		if from.has("position") or to.has("position"):
			var rest_position: Vector3 = _rest_position.get(bone_name, Vector3.ZERO)
			values["position"] = (from.get("position", rest_position) as Vector3).lerp(to.get("position", rest_position), w)
		out[bone_name] = values
	return out
