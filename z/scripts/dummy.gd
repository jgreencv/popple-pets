class_name ZDummy
extends Node3D
## Training dummy (nanite practice post): springs back when struck, flashes white, sheds sparks.

var _tilt := Vector2.ZERO
var _tilt_v := Vector2.ZERO
var _flash := 0.0
var _body: Node3D
var _mats: Array[StandardMaterial3D] = []
var _sparks: CPUParticles3D


func _ready() -> void:
	var wood := _mat(Color(0.55, 0.38, 0.24))
	var cloth := _mat(Color(0.86, 0.8, 0.66))
	var band := _mat(Color(0.18, 0.24, 0.42))
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.32; bm.bottom_radius = 0.38; bm.height = 0.18
	base.mesh = bm; base.position.y = 0.09; base.material_override = wood
	add_child(base)
	_body = Node3D.new()
	add_child(_body)
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.06; pm.bottom_radius = 0.07; pm.height = 1.0
	post.mesh = pm; post.position.y = 0.6; post.material_override = wood
	_body.add_child(post)
	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new()
	tm.radius = 0.26; tm.height = 0.85
	torso.mesh = tm; torso.position.y = 1.2; torso.material_override = cloth
	_body.add_child(torso)
	var belt := MeshInstance3D.new()
	var bt := CylinderMesh.new()
	bt.top_radius = 0.27; bt.bottom_radius = 0.27; bt.height = 0.08
	belt.mesh = bt; belt.position.y = 1.08; belt.material_override = band
	_body.add_child(belt)
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.17; hm.height = 0.34
	head.mesh = hm; head.position.y = 1.78; head.material_override = cloth
	_body.add_child(head)
	var arm := MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = 0.04; am.bottom_radius = 0.04; am.height = 0.9
	arm.mesh = am; arm.position.y = 1.4; arm.rotation.z = PI * 0.5; arm.material_override = wood
	_body.add_child(arm)
	for m in [base, post, torso, belt, head, arm]:
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_sparks = CPUParticles3D.new()
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.amount = 28
	_sparks.lifetime = 0.45
	_sparks.explosiveness = 1.0
	_sparks.direction = Vector3(0, 1, 0)
	_sparks.spread = 75.0
	_sparks.initial_velocity_min = 2.5
	_sparks.initial_velocity_max = 5.5
	_sparks.gravity = Vector3(0, -6, 0)
	_sparks.scale_amount_min = 0.5
	_sparks.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.albedo_color = Color(2.2, 2.4, 2.6)
	q.material = sm
	_sparks.mesh = q
	_sparks.position.y = 1.25
	add_child(_sparks)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	m.emission_enabled = true
	m.emission = Color.WHITE
	m.emission_energy_multiplier = 0.0
	_mats.append(m)
	return m


func hit(from: Vector3, power: float) -> void:
	var d := global_position - from
	d.y = 0
	d = d.normalized()
	var local := Vector2(d.x, d.z)
	_tilt_v += local * 4.5 * power
	_flash = 1.0
	_sparks.restart()
	_sparks.emitting = true


func _process(dt: float) -> void:
	_tilt_v += -_tilt * 60.0 * dt
	_tilt_v *= exp(-5.0 * dt)
	_tilt += _tilt_v * dt
	_body.rotation = Vector3(_tilt.y * 0.6, 0, -_tilt.x * 0.6)
	_flash = maxf(0.0, _flash - dt * 5.0)
	for m in _mats:
		m.emission_energy_multiplier = _flash * 1.2
