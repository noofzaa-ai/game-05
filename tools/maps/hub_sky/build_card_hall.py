"""Blender background: --python build_card_hall.py -- INPUT.glb OUTPUT.glb"""
import math
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

source, output = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)
body, = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH']
body.data.transform(body.matrix_world)
body.matrix_world = Matrix.Identity(4)

# The Tripo dome is fused to the cornice. Cut at the dome spring line;
# the new eave covers this edge, while the front gable stays below the cut.
mesh = bmesh.new()
mesh.from_mesh(body.data)
bmesh.ops.bisect_plane(mesh, geom=list(mesh.verts)+list(mesh.edges)+list(mesh.faces),
    dist=1e-6, plane_co=(0, 0, 0.097), plane_no=(0, 0, 1), clear_outer=True)
mesh.to_mesh(body.data)
mesh.free()

# Tripo front is -X in Blender. Export facing +Z in Godot, on the ground.
base = min(v.co.z for v in body.data.vertices)
body.data.transform(Matrix.Scale(10.15, 4) @ Matrix.Rotation(math.pi/2, 4, 'Z')
    @ Matrix.Translation(Vector((-0.060, 0, -base))))
body.name = 'CardHallMasonry'
bpy.context.view_layer.objects.active = body
modifier = body.modifiers.new('Game mesh', 'DECIMATE')
modifier.ratio = 0.09
bpy.ops.object.modifier_apply(modifier=modifier.name)

# The hub ink shader uses the painted color atlas. Avoid exporting unused maps.
for mat in body.data.materials:
    nodes = mat.node_tree.nodes
    for node in list(nodes):
        if node.type == 'TEX_IMAGE' and not node.image.name.startswith('Color_'):
            nodes.remove(node)
        elif node.type in ('NORMAL_MAP', 'SEPARATE_COLOR'):
            nodes.remove(node)
    for node in nodes:
        if node.type == 'TEX_IMAGE':
            node.image.name = 'CardHallWalls'
            node.image.scale(1024, 1024)
            node.image.pack()
body.data.calc_loop_triangles()
print('Body triangles:', len(body.data.loop_triangles), 'Height:', max(v.co.z for v in body.data.vertices))
bpy.ops.export_scene.gltf(filepath=output, export_format='GLB', export_image_format='JPEG', export_jpeg_quality=88)
