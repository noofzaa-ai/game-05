"""The Boss's Elder Grove WEAPON sheet (20261203221224_4d8b0430.fbx, 2026-12-03: 10 loose parts, 1.66 M triangles, no rig, one 4096
PBR set) reduced to the Bramble Knight's monster pieces, read only on the source.
blender --background --factory-startup --python tools/items/prep_bramble_knight_weapons_fbx.py -- <fbx> <out_dir>
What the sheet holds (left to right, front view): two overlapping vine-loop staves (part_5, part_9), a vine staff with a glowing
orb and a hanging lantern (part_2 + the root foot part_1 + the lantern cluster part_0), the KITE BARK SHIELD (board part_6, vine
frame part_3, leaf spike part_7: the same leaf emblem as the Bramble Knight's chest plate), and a vine crook whose thorny vine
LASH hangs from its head (part_4 + the round pommel part_8): the "thorn-vine whip". The knight carries the shield and the whip;
the other staves are not used by any monster yet (candidates for the Moss Druid of the family).
Writes to <out_dir> (canonical frames, source units, glTF Y up):
  whip_lo.glb    grip centre at the origin (just above the pommel), shaft along +Y, width along X
  shield_lo.glb  board centre at the origin, top along +Y, face toward +Z, across X
  whip.png / shield.png  the base colour re-baked into one compact UV per weapon (512 px); *_256.png the shipped size
  render_*.png   flat textured looks
Next: python -I tools/items/build_bramble_knight_weapons.py, then build_mummy_family.gd -- bramble_knight.
"""
import os
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
fbx, out_dir = args[0], args[1]
os.makedirs(out_dir, exist_ok=True)
GROUPS = {"whip": ["part_4", "part_8"], "shield": ["part_6", "part_3", "part_7"]}
TARGET = {"whip": 260, "shield": 170}  # (the per-part floor + collapse overshoot: 170 -> ~500 tris on the shield) the monster file's 5,000 triangle / 450 KB budget (body 3,235)
TEX = 512

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=fbx)
meshes = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
for o in meshes.values():
    o.select_set(True)
bpy.context.view_layer.objects.active = list(meshes.values())[0]
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
mat = bpy.data.materials[0]
src_img = None
for n in mat.node_tree.nodes:
    if n.type == "TEX_IMAGE" and n.image and not any(k in n.image.name for k in ("normal", "rough", "metal")):
        src_img = n.image
print("source albedo", src_img.name, tuple(src_img.size))


def bounds(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return Vector([min(p[i] for p in pts) for i in range(3)]), Vector([max(p[i] for p in pts) for i in range(3)])


# origins (Blender coordinates, z up, -y = the front): the whip's grip just above the round pommel, on the shaft's centre line;
# the shield's board centre
pmn, pmx = bounds([meshes["part_8"]])
ORIGIN = {"whip": Vector(((pmn.x + pmx.x) * 0.5, (pmn.y + pmx.y) * 0.5, pmx.z + 0.05))}
bmn, bmx = bounds([meshes["part_6"]])
ORIGIN["shield"] = (bmn + bmx) * 0.5
print("ORIGIN", {k: tuple(round(x, 4) for x in v) for k, v in ORIGIN.items()})


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def decimate(o, target):
    m = o.modifiers.new("dec", "DECIMATE")
    m.decimate_type = "COLLAPSE"
    m.ratio = min(1.0, target / max(1, tris(o)))
    m.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="dec")


def only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 1
made = []
for key, names in GROUPS.items():
    objs = [meshes[n] for n in names]
    # each part decimated in proportion to its surface (a floor so the small spike / pommel keep a shape), then joined
    areas = {o.name: sum(p.area for p in o.data.polygons) for o in objs}
    total = sum(areas.values())
    before = sum(tris(o) for o in objs)
    for o in objs:
        decimate(o, max(24, int(TARGET[key] * areas[o.name] / total)))
    only(objs[0])
    for o in objs:
        o.select_set(True)
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = key
    old_uv = o.data.uv_layers[0].name
    new_uv = o.data.uv_layers.new(name="bake")
    o.data.uv_layers.active = new_uv
    only(o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.012, area_weight=0.0, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    m = bpy.data.materials.new(key + "_bake")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    uvn = nt.nodes.new("ShaderNodeUVMap")
    uvn.uv_map = old_uv
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = src_img
    emit = nt.nodes.new("ShaderNodeEmission")
    outn = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(uvn.outputs["UV"], tex.inputs["Vector"])
    nt.links.new(tex.outputs["Color"], emit.inputs["Color"])
    nt.links.new(emit.outputs["Emission"], outn.inputs["Surface"])
    target = bpy.data.images.new(key + "_baked", TEX, TEX, alpha=False)
    tnode = nt.nodes.new("ShaderNodeTexImage")
    tnode.image = target
    nt.nodes.active = tnode
    o.data.materials.clear()
    o.data.materials.append(m)
    bpy.ops.object.bake(type="EMIT", margin=8, use_clear=True)
    target.filepath_raw = os.path.join(out_dir, key + ".png")
    target.file_format = "PNG"
    target.save()
    small = target.copy()
    small.scale(256, 256)
    small.filepath_raw = os.path.join(out_dir, key + "_256.png")
    small.file_format = "PNG"
    small.save()
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    tex2 = nt.nodes.new("ShaderNodeTexImage")
    tex2.image = target
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    outn = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(tex2.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], outn.inputs["Surface"])
    o.data.uv_layers.remove(o.data.uv_layers[old_uv])
    o.location = -ORIGIN[key]
    only(o)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    bpy.ops.object.shade_smooth_by_angle(angle=0.7)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "%s_lo.glb" % key), export_format="GLB", use_selection=True,
                              export_yup=True, export_tangents=False, export_materials="NONE", export_skins=False, export_animations=False)
    mn, mx = bounds([o])
    print("WEAPON %s source %d tris -> lo %d; size %s" % (key, before, tris(o), tuple(round(x, 3) for x in (mx - mn))))
    made.append(o)

for o in bpy.data.objects:
    o.hide_render = o not in made
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "FLAT"
scene.display.shading.color_type = "TEXTURE"
scene.render.resolution_x = scene.render.resolution_y = 900
bpy.data.objects["whip"].location = Vector((-0.2, 0, 0))
bpy.data.objects["shield"].location = Vector((0.2, 0, 0))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = 0.8
scene.collection.objects.link(cam)
scene.camera = cam
centre = Vector((0.0, 0.0, 0.1))
for name, d in [("front", Vector((0, -1, 0))), ("back", Vector((0, 1, 0))), ("side", Vector((1, 0, 0)))]:
    cam.location = centre + d * 4.0
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(out_dir, "render_%s.png" % name)
    bpy.ops.render.render(write_still=True)
