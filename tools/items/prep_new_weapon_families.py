"""New weapon families (build system, 2026-12-09): one hy3d weapon GLB (art_source/weapons_3d/<name>/<name>.glb: ~50-80k
triangles in 3-5 loose parts, one 4096 PBR set, no rig) decimated to the web budget, read only on the source.
blender --background --factory-startup --python tools/items/prep_new_weapon_families.py -- <src.glb> <out.glb> <target_tris> [smooth_angle]
The parts are joined, decimated (collapse, triangulated) to <target_tris> keeping the source UV (the shipped textures are
the source maps resized, tools/items/build_new_weapon_families.py), smooth-shaded by angle and exported as one mesh, no
material, glTF Y up in the source's own frame (hy3d: the long axis is +Y, butt at y = 0).
Called by tools/items/build_new_weapon_families.py; not meant to be run by hand.
"""
import sys

import bpy

args = sys.argv[sys.argv.index("--") + 1:]
src, out, target = args[0], args[1], int(args[2])
smooth = float(args[3]) if len(args) > 3 else 0.6  # radians: shade-smooth-by-angle limit (the spear keeps its blade ridge crease)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.join()
o = bpy.context.view_layer.objects.active
o.name = "weapon"


def tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


before = tris(o)
# merge the hy3d duplicate seam vertices first (same position AND same UV are kept apart by the UV seams)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0001)
bpy.ops.object.mode_set(mode="OBJECT")
m = o.modifiers.new("dec", "DECIMATE")
m.decimate_type = "COLLAPSE"
m.ratio = min(1.0, target / max(1, tris(o)))
m.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier="dec")
# collapse can overshoot a little: a second pass to land under the target
if tris(o) > target:
    m = o.modifiers.new("dec2", "DECIMATE")
    m.decimate_type = "COLLAPSE"
    m.ratio = target / tris(o) * 0.995
    m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="dec2")
bpy.ops.object.shade_smooth_by_angle(angle=smooth)
o.data.materials.clear()
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_yup=True, export_tangents=False,
                          export_materials="NONE", export_skins=False, export_animations=False)
print("PREP %s: %d -> %d triangles" % (src, before, tris(o)))
