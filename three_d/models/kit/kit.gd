class_name PP3DKit
## Suiren kit: Tripo-generated GLBs loaded at runtime (no editor import needed).
## PP3DKit.spawn("house") -> Node3D sized to its real height, grounded at y=0, facing -Z.

## Single switch: true = Suiren-kit models (PP3DKitHero / PP3DKitPopple / kit props) in slice1,
## story_test, party_screen and tactics_test; false = the procedural PP3DHero / PP3DPopple greybox.
const USE_KIT := true
const DIR := "res://three_d/models/kit/"
## name: [height in metres, yaw offset (radians) that turns the model to face -Z]
## Yaws checked against renders from all four sides (raw GLB facing in brackets):
## hero [+X, animated], froggle [+X], house/shop/stilt [door side +X], boat [bow +Z],
## lantern [arm toward +X/-Z, turned so it hangs toward -Z], gate [walls ~23 deg off X, squared up].
## mudlet, foxkit already face -Z; bridge and dock run along Z (walk across along Z).
const SPEC := {
	"hero": [1.55, PI * 0.5],
	"froggle": [0.22, PI * 0.5],
	"mudlet": [0.75, 0.0],
	"foxkit": [0.35, 0.0],
	"house": [4.6, PI * 0.5],
	"shop": [6.0, PI * 0.5],
	"stilt": [5.4, PI * 0.5],
	"bridge": [3.2, 0.0],
	"lantern": [2.3, PI * 0.25],
	"dock": [1.0, 0.0],
	"willow": [6.5, 0.0],
	"boat": [1.1, PI],
	"gate": [7.5, -0.52],
}

static var _states := {}
static var _docs := {}
static var _templates := {}  # name -> softened raw scene, duplicated per spawn (meshes + materials shared)
static var _soft := {}  # source material -> softened copy


## Hero model for the current switch (PP3DKitHero or PP3DHero; same API).
static func make_hero() -> Node3D:
	return PP3DKitHero.new() if USE_KIT else PP3DHero.new()


## Popple model for the current switch (PP3DKitPopple or PP3DPopple; same API). Call build(kind).
static func make_popple() -> Node3D:
	return PP3DKitPopple.new() if USE_KIT else PP3DPopple.new()


## Hero height for the current switch (kit hero 1.55 m, procedural 1.7 m).
static func hero_height() -> float:
	return PP3DKitHero.HEIGHT if USE_KIT else PP3DHero.HEIGHT


## Emission / hit-flash pulse on either model family.
static func flash_model(m: Node, v: float) -> void:
	if m.has_method("set_flash"):
		m.call("set_flash", v)
	else:
		PP3DToon.set_flash(m, v)


static func _state(name: String) -> GLTFState:
	if _states.has(name):
		return _states[name]
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var path := DIR + name + ".glb"
	# bytes via FileAccess so it also works from an exported pack (the .glb files are imported as "keep")
	var bytes := FileAccess.get_file_as_bytes(path)
	var err := doc.append_from_buffer(bytes, "", st) if bytes.size() > 0 else ERR_FILE_NOT_FOUND
	if err != OK:
		push_error("PP3DKit: cannot load %s" % path)
		st = null
	_states[name] = st
	_docs[name] = doc
	return st


## Raw scene from the GLB (unscaled). Use spawn() for a fitted instance.
static func raw(name: String) -> Node3D:
	var st := _state(name)
	if st == null:
		return Node3D.new()
	return (_docs[name] as GLTFDocument).generate_scene(st)


static func spawn(name: String, height := -1.0) -> Node3D:
	var root := Node3D.new()
	root.name = name
	if not _templates.has(name):
		var t := raw(name)
		soften(t)
		_templates[name] = t
	var inner: Node3D = (_templates[name] as Node3D).duplicate()
	var spec: Array = SPEC.get(name, [1.0, 0.0])
	var h: float = spec[0] if height < 0.0 else height
	# rigged models (Meshy rig) already come at real size with feet at y=0;
	# skinned mesh AABBs are in bind space, so don't fit them.
	if inner.find_children("*", "Skeleton3D", true, false).is_empty():
		var a := aabb(inner)
		var s := h / maxf(a.size.y, 0.001)
		inner.scale = Vector3.ONE * s
		# ground it and centre it on x/z
		inner.position = Vector3(-(a.position.x + a.size.x * 0.5) * s, -a.position.y * s, -(a.position.z + a.size.z * 0.5) * s)
	var pivot := Node3D.new()
	pivot.name = "Yaw"
	pivot.rotation.y = spec[1]
	pivot.add_child(inner)
	root.add_child(pivot)
	return root


## Per-instance copies of the surface materials (for flash / tint); returns them.
static func own_materials(n: Node) -> Array[BaseMaterial3D]:
	var out: Array[BaseMaterial3D] = []
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		for i in (mi as MeshInstance3D).mesh.get_surface_count():
			var m := (mi as MeshInstance3D).get_active_material(i)
			if m is BaseMaterial3D:
				var b: BaseMaterial3D = m.duplicate()
				b.emission_enabled = true
				b.emission = Color.WHITE
				b.emission_energy_multiplier = 0.0
				(mi as MeshInstance3D).set_surface_override_material(i, b)
				out.append(b)
	return out


## Brief white pulse on materials from own_materials(); v 0..1.
static func set_flash(mats: Array[BaseMaterial3D], v: float) -> void:
	for b in mats:
		b.emission_energy_multiplier = v * 0.6


## Matte the textures so scans sit with the soft toon world.
static func soften(n: Node) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m is BaseMaterial3D:
				if not _soft.has(m):
					var b: BaseMaterial3D = m.duplicate()
					b.roughness = 1.0
					b.metallic = 0.0
					b.metallic_specular = 0.15
					b.rim_enabled = true
					b.rim = 0.2
					b.rim_tint = 0.65
					b.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					_soft[m] = b
				mi.set_surface_override_material(i, _soft[m])
	for c in n.get_children():
		soften(c)


static func aabb(n: Node) -> AABB:
	var acc := [null]
	_aabb(n, Transform3D.IDENTITY, acc)
	return acc[0] if acc[0] != null else AABB()


static func _aabb(n: Node, xf: Transform3D, acc: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var a: AABB = t * (n as MeshInstance3D).get_aabb()
		acc[0] = a if acc[0] == null else (acc[0] as AABB).merge(a)
	for c in n.get_children():
		_aabb(c, t, acc)
