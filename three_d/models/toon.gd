class_name PP3DToon
extends RefCounted
## Shared soft-toon materials + tiny primitive helpers for the greybox 3D models.

const SHADER: Shader = preload("res://three_d/shaders/soft_toon.gdshader")

const WORLD_SHADER: Shader = preload("res://three_d/shaders/soft_toon_world.gdshader")

static var _cache: Dictionary = {}
static var _wcache: Dictionary = {}


## Same look for static world props, without the per-instance hit_flash slot
## (GL Compatibility caps instance uniforms at 4096 items).
static func wmat(color: Color, rim := 0.35) -> ShaderMaterial:
	var key := "%s|%.3f" % [color.to_html(false), rim]
	if _wcache.has(key):
		return _wcache[key]
	var m := ShaderMaterial.new()
	m.shader = WORLD_SHADER
	m.set_shader_parameter("albedo", Vector3(color.r, color.g, color.b))
	m.set_shader_parameter("rim_strength", rim)
	_wcache[key] = m
	return m


## Cached ShaderMaterial for a colour (+ rim strength).
static func mat(color: Color, rim := 0.35) -> ShaderMaterial:
	var key := "%s|%.3f" % [color.to_html(false), rim]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo", Vector3(color.r, color.g, color.b))
	m.set_shader_parameter("rim_strength", rim)
	_cache[key] = m
	return m


static func sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m


static func capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(h, r * 2.0)
	m.radial_segments = 14
	m.rings = 4
	return m


static func cyl(top: float, bottom: float, h: float, segs := 14) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = segs
	m.rings = 1
	return m


static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func prism(size: Vector3) -> PrismMesh:
	var m := PrismMesh.new()
	m.size = size
	return m


static func torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 16
	m.ring_segments = 8
	return m


## Adds a coloured mesh part under parent and returns it.
static func add(parent: Node3D, mesh: Mesh, color: Color, pos := Vector3.ZERO,
		scl := Vector3.ONE, rot := Vector3.ZERO, rim := 0.35) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(color, rim)
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


## Adds an empty pivot node.
static func pivot(parent: Node3D, n: String, pos := Vector3.ZERO) -> Node3D:
	var p := Node3D.new()
	p.name = n
	p.position = pos
	parent.add_child(p)
	return p


## Sets the per-instance hit_flash on every mesh under root.
static func set_flash(root: Node, v: float) -> void:
	for c in root.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).set_instance_shader_parameter("hit_flash", v)
