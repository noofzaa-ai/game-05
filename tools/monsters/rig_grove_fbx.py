"""Rigs the squeezed Boss ELDER GROVE bodies (tools/monsters/squeeze_fbx.py output of the Boss's FBX 2026-12-03, loose parts, no
armature, T-pose) with a landmark armature named like the mummy stand-in's own rig, so tools/monsters/build_mummy_family.gd puts it on
the shared 102-joint studio05 rig (same pipeline as rig_warlock_fbx.py / rig_orc_fbx.py). Two bodies, one config each:
  warden = the Grove Warden boss (20261203214911_9f8b25fa.fbx, 14 parts): a giant ent, trunk body with a face and moss beard, a
           canopy crown with hanging stone lanterns, root arms ending in knot fists, stumpy root legs.
  knight = the Bramble Knight mini-boss (20261203203120_14779ae0.fbx, 25 parts): bark body in bark plate armour, thorn crown with
           leafy branches, moss cape, front/back tabards, open hands.
Skin parts get smooth distance weights over the bones listed in SMOOTH; SKIRT parts (cape, tabards) blend from the hips toward the
thigh on their side below SKIRT_TOP so they follow the stride without tearing; every accessory is 100% on one bone (RIGID).
All parts are joined into ONE mesh, one material, max 4 influences, normalised.
blender --background --factory-startup --python tools/monsters/rig_grove_fbx.py -- <warden|knight> <squeezed.glb> <out.glb> [markers.png]
Landmarks in glTF space (x = the character's LEFT, y up, z forward), feet at y = 0, measured from build/<id>/parts.txt and the
front/side renders (source units, the builder rescales to the donor).
"""
import sys, bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
which, src, out = args[0], args[1], args[2]
markers = args[3] if len(args) > 3 else ""


def limbs(side, sx, shoulder, elbow, wrist, tip, hip, knee, ankle, heel_z, toe_z, toe_tip_z, foot_y=0.02):
    """One side's arm and leg bones (sx = +1 left, -1 right); points are (|x|, y, z) and mirrored by sx."""
    m = lambda p: (p[0] * sx, p[1], p[2])
    s = "." + side
    return {
        "clavicle" + s: (m((0.03, shoulder[1] - 0.01, shoulder[2])), m(shoulder), "chest"),
        "upper_arm" + s: (m(shoulder), m(elbow), "clavicle" + s),
        "forearm" + s: (m(elbow), m(wrist), "upper_arm" + s),
        "hand" + s: (m(wrist), m(tip), "forearm" + s),
        "thigh" + s: (m(hip), m(knee), "hips"),
        "shin" + s: (m(knee), m(ankle), "thigh" + s),
        "foot" + s: (m(ankle), m((ankle[0], foot_y, toe_z)), "shin" + s),
        "toe" + s: (m((ankle[0], foot_y, toe_z)), m((ankle[0], foot_y - 0.005, toe_tip_z)), "foot" + s),
    }


ARM_L = ["clavicle.L", "upper_arm.L", "forearm.L"]
ARM_R = ["clavicle.R", "upper_arm.R", "forearm.R"]
LEG_L = ["thigh.L", "shin.L", "foot.L", "toe.L"]
LEG_R = ["thigh.R", "shin.R", "foot.R", "toe.R"]

if which == "warden":
    # height 0.773 (canopy top), arms straight out at y ~0.41, fists to |x| 0.597, legs 0-0.38 at |x| ~0.155, the face at y 0.42-0.62
    BONES = {
        "root": ((0.0, 0.0, 0.0), (0.0, 0.08, 0.0), None),
        "hips": ((0.0, 0.30, 0.0), (0.0, 0.35, 0.0), "root"),
        "spine": ((0.0, 0.35, 0.0), (0.0, 0.39, 0.0), "hips"),
        "chest": ((0.0, 0.39, 0.0), (0.0, 0.45, 0.0), "spine"),
        "neck": ((0.0, 0.45, 0.0), (0.0, 0.49, 0.01), "chest"),
        "head": ((0.0, 0.49, 0.01), (0.0, 0.70, 0.01), "neck"),
    }
    BONES.update(limbs("L", 1, (0.20, 0.42, 0.0), (0.36, 0.41, 0.0), (0.47, 0.41, 0.0), (0.58, 0.41, 0.0),
                       (0.15, 0.30, 0.0), (0.155, 0.17, 0.0), (0.155, 0.06, -0.01), 0.0, 0.07, 0.13))
    BONES.update(limbs("R", -1, (0.20, 0.42, 0.0), (0.36, 0.41, 0.0), (0.47, 0.41, 0.0), (0.58, 0.41, 0.0),
                       (0.15, 0.30, 0.0), (0.155, 0.17, 0.0), (0.155, 0.06, -0.01), 0.0, 0.07, 0.13))
    SMOOTH = {
        "part_6": ["hips", "spine", "chest", "neck", "head"],  # the trunk (heart in the chest, branches into the crown)
        "part_8": ["chest", "neck", "head"],                   # the face and moss beard
        "part_4": ["chest"] + ARM_L,                            # left root arm
        "part_11": ["chest"] + ARM_R,                           # right root arm
        "part_9": ["chest", "clavicle.L", "upper_arm.L"],       # left shoulder moss ring
        "part_7": ["hips"] + LEG_L,                             # left root leg
        "part_10": ["hips"] + LEG_R,                            # right root leg
    }
    SKIRT = set()
    SKIRT_TOP, SKIRT_DEPTH, SKIRT_MAX, SKIRT_SPLIT = 0.30, 0.2, 0.0, 0.1
    RIGID = {
        "part_0": "head", "part_1": "head", "part_2": "head", "part_3": "head",  # the canopy crown + hanging lanterns
        "part_13": "head",                                                       # one loose lantern
        "part_5": "hand.L", "part_12": "hand.R",                                 # knot fists
    }
    BODY_NAME = "grove_warden_body"
elif which == "knight":
    # height 0.888 (crown top), arms straight out at y ~0.61, hands to |x| 0.555, hips ~0.40, knees ~0.22, ankles ~0.08
    BONES = {
        "root": ((0.0, 0.0, 0.0), (0.0, 0.08, 0.0), None),
        "hips": ((0.0, 0.40, 0.0), (0.0, 0.46, 0.0), "root"),
        "spine": ((0.0, 0.46, 0.0), (0.0, 0.53, 0.0), "hips"),
        "chest": ((0.0, 0.53, 0.0), (0.0, 0.64, 0.0), "spine"),
        "neck": ((0.0, 0.64, 0.0), (0.0, 0.69, 0.02), "chest"),
        "head": ((0.0, 0.69, 0.02), (0.0, 0.86, 0.02), "neck"),
    }
    BONES.update(limbs("L", 1, (0.13, 0.62, 0.0), (0.27, 0.61, 0.03), (0.38, 0.61, 0.06), (0.50, 0.61, 0.09),
                       (0.11, 0.40, 0.0), (0.12, 0.22, 0.0), (0.13, 0.08, 0.0), 0.0, 0.09, 0.16))
    BONES.update(limbs("R", -1, (0.13, 0.62, 0.0), (0.27, 0.61, 0.03), (0.38, 0.61, 0.06), (0.50, 0.61, 0.09),
                       (0.11, 0.40, 0.0), (0.12, 0.22, 0.0), (0.13, 0.08, 0.0), 0.0, 0.09, 0.16))
    SMOOTH = {
        "part_23": ["hips", "spine", "chest", "neck"] + ARM_R + ["thigh.L", "shin.L", "thigh.R", "shin.R"],  # bark body + right arm
        "part_20": ["clavicle.L", "upper_arm.L", "forearm.L"],  # left upper arm
        "part_15": ["upper_arm.L", "forearm.L"],                # left forearm
        "part_2": ["clavicle.L", "upper_arm.L"],                # left pauldron
        "part_8": ["chest", "clavicle.R", "upper_arm.R"],       # right pauldron with moss
        "part_17": ["clavicle.R", "upper_arm.R"],               # right shoulder moss
        "part_4": ["hips", "thigh.L"],                          # left tasset
        "part_6": ["hips", "thigh.R"],                          # right tasset
        "part_18": ["shin.L", "foot.L"],                        # left shin bark
        "part_19": ["foot.L", "toe.L"],                         # left foot
        "part_21": ["foot.R", "toe.R"],                         # right foot
        "part_3": ["hips", "spine", "chest", "neck"],           # moss cape (SKIRT below the hips)
        "part_10": ["hips"],                                    # front tabard (SKIRT)
        "part_11": ["hips"],                                    # back tabard (SKIRT)
    }
    SKIRT = {"part_3", "part_10", "part_11"}
    SKIRT_TOP, SKIRT_DEPTH, SKIRT_MAX, SKIRT_SPLIT = 0.42, 0.26, 0.35, 0.12
    RIGID = {
        "part_16": "head", "part_14": "head", "part_13": "head",  # bark face, thorn crown, leafy crown branch
        "part_22": "chest", "part_24": "chest",                   # chest plate, back moss
        "part_0": "shin.L", "part_1": "shin.R",                   # knee plates
        "part_9": "shin.L", "part_12": "shin.R",                  # ankle moss
        "part_5": "hand.L", "part_7": "hand.R",                   # hands
    }
    BODY_NAME = "bramble_knight_body"
elif which in ("archer", "druid", "sapling", "guard"):
    # The NORMAL grove family (docs/art/elder_grove_prompts.md 2): the Boss supplied one FBX per type (monster_spore_archer.fbx,
    # monster_moss_druid.fbx, 2026-12-04; Sapling 20261204010247_bdb90d13.fbx, Thorn Guard 20261204012826_f2679324.fbx), all the SAME small walking-ent base (same face, height to the brow ~0.95, arms out at
    # y ~0.585, hands to |x| ~0.54, hips ~0.33), each with its type costume modelled on. ONE family landmark set rigs every type, so
    # all grove types share one skeleton layout (the family body); only the part lists differ.
    BONES = {
        "root": ((0.0, 0.0, 0.0), (0.0, 0.08, 0.0), None),
        "hips": ((0.0, 0.33, 0.0), (0.0, 0.40, 0.0), "root"),
        "spine": ((0.0, 0.40, 0.0), (0.0, 0.48, 0.0), "hips"),
        "chest": ((0.0, 0.48, 0.0), (0.0, 0.60, 0.0), "spine"),
        "neck": ((0.0, 0.60, 0.0), (0.0, 0.65, 0.0), "chest"),
        "head": ((0.0, 0.65, 0.0), (0.0, 0.92, 0.0), "neck"),
    }
    BONES.update(limbs("L", 1, (0.13, 0.59, 0.0), (0.25, 0.585, 0.0), (0.38, 0.58, 0.0), (0.53, 0.575, 0.0),
                       (0.085, 0.33, 0.0), (0.10, 0.19, 0.0), (0.115, 0.07, 0.0), 0.0, 0.06, 0.12))
    BONES.update(limbs("R", -1, (0.13, 0.59, 0.0), (0.25, 0.585, 0.0), (0.38, 0.58, 0.0), (0.53, 0.575, 0.0),
                       (0.085, 0.33, 0.0), (0.10, 0.19, 0.0), (0.115, 0.07, 0.0), 0.0, 0.06, 0.12))
    ALL = ["hips", "spine", "chest", "neck", "head"] + ARM_L + ARM_R + LEG_L + LEG_R
    if which == "archer":
        # 20 parts: part_8 the whole bark body (head, trunk, arms, legs); the mushroom cap and its moss/leaves on the head
        SMOOTH = {
            "part_8": ALL,
            "part_13": ["chest", "clavicle.L", "upper_arm.L"],  # left shoulder moss
            "part_17": ["chest", "clavicle.R", "upper_arm.R"],  # right shoulder moss
            "part_10": ["hips", "thigh.L"],                     # left hip moss
            "part_3": ["hips", "thigh.R"],                      # right hip moss
        }
        SKIRT = set()
        SKIRT_TOP, SKIRT_DEPTH, SKIRT_MAX, SKIRT_SPLIT = 0.33, 0.2, 0.0, 0.1
        RIGID = {
            "part_0": "head", "part_5": "head", "part_2": "head", "part_7": "head",  # the mushroom cap, moss on top and behind
            "part_15": "head", "part_4": "head", "part_16": "head", "part_19": "head",  # leaves at the cap rim, the moss band
            "part_9": "chest", "part_18": "chest",               # the leaf strap across the chest
            "part_14": "hips",                                   # the spore pouch at the hip
            "part_12": "shin.L", "part_6": "shin.R",             # ankle moss
            "part_1": "hand.L", "part_11": "hand.R",             # twig hands
        }
        BODY_NAME = "spore_archer_body"
    elif which == "druid":
        # 15 parts: part_7 the leaf robe with both arms, part_13 the robe hem, legs, the head with ears, moss hair and the seed sprout
        SMOOTH = {
            "part_7": ["hips", "spine", "chest", "neck"] + ARM_L + ARM_R,  # leaf robe + arms (SKIRT below the hips)
            "part_13": ["hips"],                                           # robe hem (SKIRT)
            "part_14": ["neck", "head"],                                   # the head
            "part_6": ["thigh.L", "shin.L", "foot.L", "toe.L"],            # left leg
            "part_12": ["thigh.R", "shin.R", "foot.R", "toe.R"],           # right leg
            "part_8": ["upper_arm.R", "forearm.R"],                        # right elbow wrap
        }
        SKIRT = {"part_7", "part_13"}
        SKIRT_TOP, SKIRT_DEPTH, SKIRT_MAX, SKIRT_SPLIT = 0.34, 0.22, 0.45, 0.1
        RIGID = {
            "part_0": "head", "part_1": "head",                  # ears
            "part_11": "head", "part_5": "head", "part_4": "head",  # moss hair, the leaf crown, the seed sprout
            "part_9": "chest",                                   # the seed amulet
            "part_10": "foot.R",                                 # right toe cap
            "part_3": "hand.L", "part_2": "hand.R",              # hands
        }
        BODY_NAME = "moss_druid_body"
    elif which == "sapling":
        # 29 parts: part_5 the whole bare bark body; the twig hands; the rest small leaf/moss tufts and the leaf sprout (AUTO)
        SMOOTH = {"part_5": ALL}
        SKIRT = set()
        SKIRT_TOP, SKIRT_DEPTH, SKIRT_MAX, SKIRT_SPLIT = 0.33, 0.2, 0.0, 0.1
        RIGID = {"part_0": "hand.L", "part_1": "hand.R"}
        BODY_NAME = "sapling_body"
    else:
        # 25 parts: bark plate armour over the family body; head + face and the leaf sprout rigid on the head
        SMOOTH = {
            "part_17": ["hips", "spine", "chest", "thigh.L", "thigh.R"],   # the trunk with its plate cuirass and faulds
            "part_19": ["clavicle.L", "upper_arm.L", "forearm.L"],         # left arm with bark vambrace
            "part_20": ["clavicle.R", "upper_arm.R", "forearm.R"],         # right arm
            "part_15": ["chest", "clavicle.L", "upper_arm.L"],             # left pauldron
            "part_16": ["chest", "clavicle.R", "upper_arm.R"],             # right pauldron
            "part_9": ["hips", "thigh.L"], "part_4": ["hips", "thigh.R"],  # thigh plates
            "part_14": ["thigh.L", "shin.L"],                              # left knee + shin
            "part_5": ["shin.L", "foot.L", "toe.L"],                       # left boot
            "part_11": ["thigh.R", "shin.R", "foot.R", "toe.R"],           # right leg + boot
        }
        SKIRT = set()
        SKIRT_TOP, SKIRT_DEPTH, SKIRT_MAX, SKIRT_SPLIT = 0.33, 0.2, 0.0, 0.1
        RIGID = {"part_18": "head", "part_24": "head", "part_10": "head", "part_0": "head", "part_1": "head", "part_12": "head",
                 "part_6": "hand.L", "part_7": "hand.R",
                 "part_3": "spine", "part_8": "spine"}               # belt-side moss (the nearest bone would be the clavicle)
        BODY_NAME = "thorn_guard_body"
    # every other small accessory (leaf, moss tuft, thorn collar piece) is rigid on the bone nearest its centre (AUTO)
    AUTO = True
else:
    raise SystemExit("which = warden | knight | archer | druid")


def bl(p):
    """glTF (x, y up, z forward) -> Blender (x, -z, y)."""
    return Vector((p[0], -p[2], p[1]))


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
objs = {o.name.split(".")[0]: o for o in bpy.data.objects if o.type == "MESH"}
if globals().get("AUTO"):
    def _nearest(c):
        best = None
        for name, (h, t, parent) in BONES.items():
            if name == "root":
                continue
            a, b = bl(h), bl(t)
            ab = b - a
            k = max(0.0, min(1.0, (c - a).dot(ab) / max(ab.length_squared, 1e-9)))
            d = (a + ab * k - c).length
            if best is None or d < best[0]:
                best = (d, name)
        return best[1]
    for n, o in objs.items():
        if n not in SMOOTH and n not in RIGID:
            c = sum((o.matrix_world @ v.co for v in o.data.vertices), Vector()) / max(1, len(o.data.vertices))
            RIGID[n] = _nearest(c)
    print("AUTO", {n: RIGID[n] for n in sorted(RIGID)})
missing = [n for n in list(SMOOTH) + list(RIGID) if n not in objs]
extra = [n for n in objs if n not in SMOOTH and n not in RIGID]
print("PARTS", len(objs), "missing", missing, "unassigned", extra)
assert not missing and not extra
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.select_all(action="DESELECT")

arm_data = bpy.data.armatures.new("rig")
arm = bpy.data.objects.new("rig", arm_data)
bpy.context.scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for name, (h, t, parent) in BONES.items():
    b = arm_data.edit_bones.new(name)
    b.head = bl(h)
    b.tail = bl(t)
for name, (h, t, parent) in BONES.items():
    if parent:
        arm_data.edit_bones[name].parent = arm_data.edit_bones[parent]
        arm_data.edit_bones[name].use_connect = False
bpy.ops.object.mode_set(mode="OBJECT")
arm_data.bones["root"].use_deform = False
segs = {b.name: (b.head_local, b.tail_local) for b in arm_data.bones if b.use_deform}


def smooth_weights(co, allowed):
    ds = []
    for n in allowed:
        a, c = segs[n]
        ab = c - a
        t = max(0.0, min(1.0, (co - a).dot(ab) / ab.length_squared))
        ds.append(((a + ab * t - co).length, n))
    ds.sort()
    near = ds[0][0]
    pick = [(d, n) for d, n in ds[:3] if d <= near * 1.8 + 0.02]
    ws = [1.0 / (d + 0.01) ** 3 for d, n in pick]
    tot = sum(ws)
    return {n: w / tot for (d, n), w in zip(pick, ws)}


for part, allowed in SMOOTH.items():
    o = objs[part]
    for n in set(allowed + (["thigh.L", "thigh.R"] if part in SKIRT else [])):
        o.vertex_groups.new(name=n)
    for v in o.data.vertices:
        up = v.co.z  # Blender z = glTF y (up)
        if part in SKIRT and up < SKIRT_TOP:
            a = min(1.0, (SKIRT_TOP - up) / SKIRT_DEPTH) * SKIRT_MAX
            left = max(0.0, min(1.0, 0.5 + v.co.x / (2.0 * SKIRT_SPLIT)))
            ws = {"hips": 1.0 - a, "thigh.L": a * left, "thigh.R": a * (1.0 - left)}
        else:
            ws = smooth_weights(v.co, allowed)
        for n, w in ws.items():
            if w > 0.0:
                o.vertex_groups[n].add([v.index], w, "REPLACE")

for part, bone in RIGID.items():
    o = objs[part]
    g = o.vertex_groups.new(name=bone)
    g.add([v.index for v in o.data.vertices], 1.0, "REPLACE")
for o in objs.values():
    m = o.modifiers.new("arm", "ARMATURE")
    m.object = arm
    o.parent = arm

bpy.ops.object.select_all(action="DESELECT")
for o in objs.values():
    o.select_set(True)
body = objs[list(SMOOTH)[0]]
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
body.name = BODY_NAME
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.shade_smooth()  # flat faces split every vertex (over the 450 KB budget), see rig_orc_fbx.py
bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
print("TRIS", sum(len(p.vertices) - 2 for p in body.data.polygons), "VERTS", len(body.data.vertices))
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_tangents=False, export_image_format="JPEG", export_jpeg_quality=90, export_animations=False, export_skins=True)

if markers:
    for b in arm_data.bones:
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.012, location=b.head_local, segments=8, ring_count=6)
        s = bpy.context.active_object
        mat = bpy.data.materials.new("mk")
        mat.diffuse_color = (1, 0, 0, 1)
        s.data.materials.append(mat)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "FLAT"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_xray = True
    scene.display.shading.xray_alpha = 0.6
    scene.render.resolution_x, scene.render.resolution_y = 900, 700
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 1.3
    scene.collection.objects.link(cam)
    scene.camera = cam
    centre = Vector((0, 0, 0.42 if which in ("warden", "knight") else 0.56))
    for view, d in [("front", Vector((0, -1, 0))), ("side", Vector((1, 0, 0)))]:
        cam.location = centre + d * 5
        cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = markers.replace(".png", "_%s.png" % view)
        bpy.ops.render.render(write_still=True)
