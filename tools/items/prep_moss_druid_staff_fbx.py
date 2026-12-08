"""The Moss Druid's SEED STAFF from the Boss's Elder Grove WEAPON sheet (20261203221224_4d8b0430.fbx, 2026-12-03), read only on the
source. Same steps as tools/items/prep_bramble_knight_weapons_fbx.py (which took the whip and the shield from the same sheet).
blender --background --factory-startup --python tools/items/prep_moss_druid_staff_fbx.py -- <fbx> <out_dir>
The staff = the vine staff with a glowing green-gold seed in its top loop and a small hanging lantern (part_2 shaft + loop + seed,
part_1 the root foot, part_0 the lantern). The Boss's monster_moss_druid.fbx (2026-12-04) has no staff, so the family's druid takes
this one (the prompt: "staff topped with a glowing seed").
Writes to <out_dir> (absolute: a relative path made Blender write under C:\\build before):
  staff_lo.glb   grip at the origin (30% up from the foot, on the shaft), shaft along +Y (head up), width along X
  staff.png / staff_256.png  the base colour re-baked into one compact UV (512 / 256 px)
  render_staff_*.png  flat textured looks
Next: python -I tools/items/build_moss_druid_staff.py, then build_mummy_family.gd -- moss_druid.
"""
import os
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
fbx, out_dir = args[0], args[1]
os.makedirs(out_dir, exist_ok=True)
PARTS = ["part_2", "part_1", "part_0"]
TARGET = 300
GRIP = 0.30  # the fist this far up from the foot (the player's staff grip is 0.225 from its butt; a druid holds a tall staff higher)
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


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


objs = [meshes[n] for n in PARTS]
# the grip: on the shaft (part_2's vertices near that height), GRIP of the way up the whole staff
zs = [(o.matrix_world @ v.co).z for o in objs for v in o.data.vertices]
zmin, zmax = min(zs), max(zs)
zg = zmin + GRIP * (zmax - zmin)
near = [meshes["part_2"].matrix_world @ v.co for v in meshes["part_2"].data.vertices if abs((meshes["part_2"].matrix_world @ v.co).z - zg) < 0.02]
origin = Vector((sum(p.x for p in near) / len(near), sum(p.y for p in near) / len(near), zg))
print("ORIGIN", tuple(round(x, 4) for x in origin), "height", round(zmax - zmin, 4))

areas = {o.name: sum(p.area for p in o.data.polygons) for o in objs}
total = sum(areas.values())
before = sum(tris(o) for o in objs)
for o in objs:
    m = o.modifiers.new("dec", "DECIMATE")
    m.decimate_type = "COLLAPSE"
    m.ratio = min(1.0, max(24, int(TARGET * areas[o.name] / total)) / max(1, tris(o)))
    m.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="dec")
only(objs[0])
for o in objs:
    o.select_set(True)
bpy.ops.object.join()
o = bpy.context.view_layer.objects.active
o.name = "staff"
old_uv = o.data.uv_layers[0].name
new_uv = o.data.uv_layers.new(name="bake")
o.data.uv_layers.active = new_uv
only(o)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.012, area_weight=0.0, scale_to_bounds=True)
bpy.ops.object.mode_set(mode="OBJECT")
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 1
m = bpy.data.materials.new("staff_bake")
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
target = bpy.data.images.new("staff_baked", TEX, TEX, alpha=False)
tnode = nt.nodes.new("ShaderNodeTexImage")
tnode.image = target
nt.nodes.active = tnode
o.data.materials.clear()
o.data.materials.append(m)
bpy.ops.object.bake(type="EMIT", margin=8, use_clear=True)
target.filepath_raw = os.path.join(out_dir, "staff.png")
target.file_format = "PNG"
target.save()
small = target.copy()
small.scale(256, 256)
small.filepath_raw = os.path.join(out_dir, "staff_256.png")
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
o.location = -origin
only(o)
bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
bpy.ops.object.shade_smooth_by_angle(angle=0.7)
bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "staff_lo.glb"), export_format="GLB", use_selection=True,
                          export_yup=True, export_tangents=False, export_materials="NONE", export_skins=False, export_animations=False)
print("WEAPON staff source %d tris -> lo %d" % (before, tris(o)))

for ob in bpy.data.objects:
    ob.hide_render = ob != o
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "FLAT"
scene.display.shading.color_type = "TEXTURE"
scene.render.resolution_x = scene.render.resolution_y = 700
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = 0.65
scene.collection.objects.link(cam)
scene.camera = cam
centre = Vector((0.0, 0.0, 0.1))
for name, d in [("front", Vector((0, -1, 0))), ("side", Vector((1, 0, 0)))]:
    cam.location = centre + d * 4.0
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(out_dir, "render_staff_%s.png" % name)
    bpy.ops.render.render(write_still=True)
