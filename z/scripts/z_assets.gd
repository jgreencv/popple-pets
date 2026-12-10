class_name ZAssets
## Runtime GLB loader for Z World props (files imported as "keep", read as bytes like PP3DKit).
## spawn(path, height, yaw) -> Node3D fitted to height, grounded at y=0, centred, turned by yaw.

static var _cache := {}
static var _toon: Shader
static var _outline: Shader


## swap every material under n for the Z World cel shader (keeps the albedo texture/colour);
## outline adds the inverted-hull ink line (characters + interactables only, per the art bible)
static func toonify(n: Node, outline := false, outline_width := 1.6, rim := 0.35) -> Array[ShaderMaterial]:
	if _toon == null:
		_toon = load("res://z/shaders/toon.gdshader")
		_outline = load("res://z/shaders/outline.gdshader")
	var out: Array[ShaderMaterial] = []
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		for i in m.mesh.get_surface_count():
			var src := m.get_active_material(i)
			var sm := ShaderMaterial.new()
			sm.shader = _toon
			sm.set_shader_parameter("rim_amount", rim)
			if src is BaseMaterial3D:
				var b: BaseMaterial3D = src
				if b.albedo_texture != null:
					sm.set_shader_parameter("albedo_tex", b.albedo_texture)
				sm.set_shader_parameter("tint", b.albedo_color)
			if outline:
				var ol := ShaderMaterial.new()
				ol.shader = _outline
				ol.set_shader_parameter("width", outline_width)
				sm.next_pass = ol
			m.set_surface_override_material(i, sm)
			out.append(sm)
	return out


static func spawn(path: String, height: float, yaw := 0.0, sink := 0.0, toon := false) -> Node3D:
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
		if toon:
			toonify(t, false, 0.0, 0.18)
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


## Spawned copies keep their own references to the shared mesh resources.
static func release_template(path: String) -> void:
	if _cache.has(path):
		_cache[path].free()
		_cache.erase(path)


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
