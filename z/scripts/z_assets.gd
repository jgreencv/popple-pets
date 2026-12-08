class_name ZAssets
## Runtime GLB loader for Z World props (files imported as "keep", read as bytes like PP3DKit).
## spawn(path, height, yaw) -> Node3D fitted to height, grounded at y=0, centred, turned by yaw.

static var _cache := {}


static func spawn(path: String, height: float, yaw := 0.0, sink := 0.0) -> Node3D:
	if not _cache.has(path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		doc.append_from_buffer(FileAccess.get_file_as_bytes(path), "", st)
		var t := doc.generate_scene(st)
		for mi in t.find_children("*", "MeshInstance3D", true, false):
			var m: MeshInstance3D = mi
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			for i in m.mesh.get_surface_count():
				var mat := m.mesh.surface_get_material(i)
				if mat is BaseMaterial3D:
					var b: BaseMaterial3D = mat.duplicate()
					b.roughness = 0.9
					b.metallic = 0.0
					b.metallic_specular = 0.2
					m.set_surface_override_material(i, b)
		_cache[path] = t
	var inner: Node3D = (_cache[path] as Node3D).duplicate()
	var a := aabb(inner)
	var s := height / maxf(a.size.y, 0.001)
	inner.scale = Vector3.ONE * s
	inner.position = Vector3(-(a.position.x + a.size.x * 0.5) * s, -a.position.y * s - sink, -(a.position.z + a.size.z * 0.5) * s)
	var yawn := Node3D.new()
	yawn.rotation.y = yaw
	yawn.add_child(inner)
	var root := Node3D.new()
	root.add_child(yawn)
	return root


static func aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var x := Transform3D.IDENTITY
		var p: Node = m
		while p != n and p is Node3D:
			x = (p as Node3D).transform * x
			p = p.get_parent()
		var b := x * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out
