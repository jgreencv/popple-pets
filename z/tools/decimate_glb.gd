extends SceneTree
## Decimates a heavy Tripo GLB with Godot's built-in meshoptimizer LODs and writes a new GLB.
## Usage: godot --headless --path . --script res://z/tools/decimate_glb.gd -- in.glb out.glb [target_tris]

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var target := int(a[2]) if a.size() > 2 else 30000
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(a[0], st) != OK:
		push_error("load failed"); quit(1); return
	var scene := doc.generate_scene(st)
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		var out := ArrayMesh.new()
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var im := ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mesh.surface_get_material(s))
			im.generate_lods(25.0, 60.0, [])
			var tris: int = arr[Mesh.ARRAY_INDEX].size() / 3
			var best: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for l in im.get_surface_lod_count(0):
				var idx := im.get_surface_lod_indices(0, l)
				best = idx
				if idx.size() / 3 <= target:
					break
			print("surface ", s, ": ", tris, " -> ", best.size() / 3, " tris (lods ", im.get_surface_lod_count(0), ")")
			arr = _compact(arr, best)
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(s))
		(mi as MeshInstance3D).mesh = out
	var doc2 := GLTFDocument.new()
	var st2 := GLTFState.new()
	doc2.append_from_scene(scene, st2)
	print("write ", doc2.write_to_filesystem(st2, a[1]))
	quit()


## Keeps only the vertices the decimated index list uses.
static func _compact(arr: Array, idx: PackedInt32Array) -> Array:
	var remap := {}
	var order := PackedInt32Array()
	var ni := PackedInt32Array()
	ni.resize(idx.size())
	for i in idx.size():
		var v: int = idx[i]
		if not remap.has(v):
			remap[v] = order.size()
			order.append(v)
		ni[i] = remap[v]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for k in Mesh.ARRAY_MAX:
		var src = arr[k]
		if src == null or k == Mesh.ARRAY_INDEX or k == Mesh.ARRAY_TANGENT or k == Mesh.ARRAY_BONES or k == Mesh.ARRAY_WEIGHTS:
			continue
		var dst = src.duplicate()
		dst.resize(order.size())
		for j in order.size():
			dst[j] = src[order[j]]
		out[k] = dst
	out[Mesh.ARRAY_INDEX] = ni
	return out
