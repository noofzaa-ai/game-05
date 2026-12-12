extends RefCounted
## Automatic level of detail for static stage kit meshes (tech-artist 2026-12-12, goblin quarry Lag Reports: the camp
## kit drew ~150k primitives in the fill, light, sun-shadow and ink-brush passes at every camera distance). Godot's
## own mesh simplifier (ImporterMesh.generate_lods, the importer's "generate LODs" option) adds index-only LOD levels
## to the SAME vertices; the renderer (GL Compatibility included) picks a level per instance from its size on
## screen, at the project's default mesh_lod threshold (1 px of error). Up close the full mesh is drawn.
## Built once per source mesh at load (1-2 ms each) and cached on the mesh; multimeshes and ink hulls share it.
## Only for opaque single-surface static meshes over MIN_TRIANGLES: never for skinned or blend-shape meshes (the
## heroes keep their Studio meshes untouched; monsters are not LODed).

const MIN_TRIANGLES := 500
const NORMAL_MERGE_DEG := 25.0
const NORMAL_SPLIT_DEG := 60.0
const META := "zorx_lod_mesh"
const SOURCE_META := "zorx_lod_source"
const LODS_META := "zorx_lods"  ## {screen size: PackedInt32Array}: the levels, for meshes built from the same vertices


## `mesh` with LOD levels (or `mesh` itself when it does not qualify). Cached: the same input gives the same output.
static func with_lods(mesh: Mesh) -> Mesh:
	if mesh == null:
		return mesh
	if mesh.has_meta(LODS_META):
		return mesh  # (already a LOD mesh)
	if mesh.has_meta(META):
		return mesh.get_meta(META)
	var out: Mesh = mesh
	if _qualifies(mesh):
		var im := ImporterMesh.new()
		var arrays: Array = mesh.surface_get_arrays(0)
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh.surface_get_material(0), str(mesh.resource_name))
		im.generate_lods(NORMAL_MERGE_DEG, NORMAL_SPLIT_DEG, [])
		if im.get_surface_lod_count(0) > 0:
			out = im.get_mesh()
			out.resource_name = mesh.resource_name
			var lods := {}  # (client/ink_style.gd outline_mesh gives the ink brush hull the same levels: same vertices)
			for l in im.get_surface_lod_count(0):
				lods[im.get_surface_lod_size(0, l)] = im.get_surface_lod_indices(0, l)
			out.set_meta(LODS_META, lods)
			out.set_meta(SOURCE_META, weakref(mesh))  # (weak: the source already points here; tools/perf/quarry_fight_bench.gd --lod_ab swaps back for an A/B)
	mesh.set_meta(META, out)
	return out


static func _qualifies(mesh: Mesh) -> bool:
	if not mesh is ArrayMesh or mesh.get_surface_count() != 1 or mesh.get_blend_shape_count() > 0:
		return false
	if mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return false
	var format: int = mesh.surface_get_format(0)
	if format & Mesh.ARRAY_FORMAT_BONES or not format & Mesh.ARRAY_FORMAT_INDEX:
		return false
	return mesh.surface_get_array_index_len(0) / 3 >= MIN_TRIANGLES
