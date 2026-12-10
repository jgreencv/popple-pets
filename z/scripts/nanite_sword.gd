class_name ZNaniteSword
extends Node3D
## Zeke's nanite light sword. Lives in world space; follows `grip` (a BoneAttachment3D on the right
## hand). The rings are the transmitter: draw() streams nanites out of both ring hands into the grip
## and builds the blade hilt-to-tip; every swing() throws light particles off the blade that loop
## back and re-join it (Black Desert-style); sheathe() dissolves the blade back into the rings.

const COUNT := 180
const TRAIL_LEN := 14

## grip-local offset/rotation that turns the hand bone into "blade along +Y" (tuned on the clip sheet)
@export var grip_offset := Vector3(0.0, 0.09, 0.03)
@export var grip_rotation_deg := Vector3(90.0, 0.0, 0.0)
## blade size: twin blades ~0.95 m, the merged greatsword ~1.65 m and wider
@export var length := 1.05
@export var width_mul := 1.0
@export var particle_scale := 1.0
## optional world point the forming nanites stream from (the clamp-merge point); null = the rings
var merge_from = null
var _sheathe_to = null

var grip: Node3D
var ring_l: Node3D
var ring_r: Node3D

var form := 0.0  # blade built 0..1
var drawn := false
var _state := "hidden"  # hidden / forming / ready / sheathing
var _t := 0.0
var _swing := 0.0

var _matte_review := false
var _blade: MeshInstance3D
var _blade_mat: ShaderMaterial
var _light: OmniLight3D
var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_pts: Array = []  # [base, tip, age]

# particle state
var _p_pos := PackedVector3Array()
var _p_vel := PackedVector3Array()
var _p_home := PackedFloat32Array()  # 0..1 along blade
var _p_side := PackedVector3Array()  # small orbit offset (blade space)
var _p_mode := PackedInt32Array()  # 0 hidden, 1 flying home, 2 riding blade, 3 thrown, 4 to ring
var _p_t := PackedFloat32Array()
var _p_from := PackedVector3Array()
var _p_ctrl := PackedVector3Array()


func _ready() -> void:
	top_level = true
	_blade = MeshInstance3D.new()
	_blade.mesh = _blade_mesh(length, width_mul)
	_blade_mat = ShaderMaterial.new()
	_blade_mat.shader = load("res://z/shaders/nanite_blade.gdshader")
	_blade.material_override = _blade_mat
	_blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_blade)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.78, 0.9, 1.0)
	_light.omni_range = 1.8
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	add_child(_light)
	# particles
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	var q := SphereMesh.new()
	q.radius = 0.02
	q.height = 0.04
	q.radial_segments = 6
	q.rings = 3
	_mm.mesh = q
	_mm.instance_count = COUNT
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.vertex_color_use_as_albedo = true
	pm.albedo_color = Color(2.2, 2.4, 2.6)
	_mmi.material_override = pm
	add_child(_mmi)
	# trail
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.mesh = _trail_mesh
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.vertex_color_use_as_albedo = true
	_trail.material_override = tm
	add_child(_trail)
	_p_pos.resize(COUNT); _p_vel.resize(COUNT); _p_home.resize(COUNT); _p_side.resize(COUNT)
	_p_mode.resize(COUNT); _p_t.resize(COUNT); _p_from.resize(COUNT); _p_ctrl.resize(COUNT)
	for i in COUNT:
		_p_home[i] = pow(randf(), 0.8)
		_p_side[i] = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(0.01, 0.05)
		_p_mode[i] = 0
	_apply_form()


static func _blade_mesh(LENGTH: float, wm: float) -> ArrayMesh:
	# hexagonal blade, flat (wide in X, thin in Z), tapering to a point; UV.y base->tip
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 10
	var prof := [Vector2(1, 0), Vector2(0.5, 0.22), Vector2(-0.5, 0.22), Vector2(-1, 0), Vector2(-0.5, -0.22), Vector2(0.5, -0.22)]
	for r in rings:
		var y0 := float(r) / rings
		var y1 := float(r + 1) / rings
		var w0 := _width(y0) * wm
		var w1 := _width(y1) * wm
		for k in 6:
			var a: Vector2 = prof[k]
			var b: Vector2 = prof[(k + 1) % 6]
			var p00 := Vector3(a.x * w0, y0 * LENGTH, a.y * w0)
			var p01 := Vector3(b.x * w0, y0 * LENGTH, b.y * w0)
			var p10 := Vector3(a.x * w1, y1 * LENGTH, a.y * w1)
			var p11 := Vector3(b.x * w1, y1 * LENGTH, b.y * w1)
			var n := Vector3((a.x + b.x) * 0.5, 0, (a.y + b.y) * 2.0).normalized()
			for v in [[p00, y0, a.x], [p10, y1, a.x], [p11, y1, b.x], [p00, y0, a.x], [p11, y1, b.x], [p01, y0, b.x]]:
				st.set_normal(n)
				st.set_uv(Vector2(v[2] * 0.5 + 0.5, v[1]))
				st.add_vertex(v[0])
	return st.commit()


static func _width(y: float) -> float:
	if y > 0.86:
		return lerpf(0.052, 0.0, (y - 0.86) / 0.14)
	return lerpf(0.04, 0.055, y / 0.86)


func blade_xform() -> Transform3D:
	if grip == null:
		return global_transform
	var off := Transform3D(Basis.from_euler(grip_rotation_deg * (PI / 180.0)), grip_offset)
	# the Meshy armature carries a 0.01 scale: strip it so the blade keeps real size
	var g := grip.global_transform
	g.basis = g.basis.orthonormalized()
	return g * off


func blade_point(t: float) -> Vector3:
	var x := blade_xform()
	return x.origin + x.basis.y.normalized() * (t * length)


func draw() -> void:
	if _state == "forming" or _state == "ready":
		return
	_state = "forming"
	_t = 0.0
	drawn = true
	var rings := [ring_l, ring_r]
	for i in COUNT:
		var src: Node3D = rings[i % 2] if rings[i % 2] != null else grip
		_p_mode[i] = 1
		_p_t[i] = -randf() * 0.35
		var o: Vector3 = merge_from if merge_from != null else src.global_position
		_p_from[i] = o + Vector3(randf_range(-0.03, 0.03), randf_range(-0.03, 0.03), randf_range(-0.03, 0.03))
		_p_pos[i] = _p_from[i]
		_p_ctrl[i] = Vector3(randf_range(-0.5, 0.5), randf_range(0.2, 0.8), randf_range(-0.5, 0.5))


## dissolve the blade; to_point (world) sends the nanites to the clamp point instead of the rings
func sheathe(to_point = null) -> void:
	if _state == "hidden" or _state == "sheathing":
		return
	_sheathe_to = to_point
	_state = "sheathing"
	_t = 0.0
	drawn = false
	for i in COUNT:
		_p_mode[i] = 4
		_p_t[i] = -randf() * 0.25
		_p_from[i] = blade_point(_p_home[i])
		_p_pos[i] = _p_from[i]
		_p_ctrl[i] = Vector3(randf_range(-0.4, 0.4), randf_range(0.1, 0.6), randf_range(-0.4, 0.4))


## Throw a share of the nanites off the blade along the swing; they arc out and come back.
func swing(strength := 1.0) -> void:
	if _state != "ready":
		return
	_swing = 1.0
	var x := blade_xform()
	for i in COUNT:
		if randf() > 0.55 * strength:
			continue
		_p_mode[i] = 3
		_p_t[i] = 0.0
		var out := (x.basis.x * randf_range(-1, 1) + x.basis.z * randf_range(-1, 1)).normalized()
		_p_vel[i] = out * randf_range(1.5, 4.0) * strength + Vector3(0, randf_range(0.3, 1.6), 0)


## Inspect the animated blade path without the formation particles or emission.
func use_matte_preview() -> void:
	_matte_review = true
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("52657b")
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blade.material_override = material
	_light.hide()
	_mmi.hide()
	_trail.hide()


func _apply_form() -> void:
	_blade_mat.set_shader_parameter("form", form)
	_blade.visible = form > 0.001
	_light.light_energy = form * (0.12 + _swing * 0.45)


func _process(dt: float) -> void:
	_t += dt
	_swing = maxf(0.0, _swing - dt * 2.2)
	var x := blade_xform()
	_blade.global_transform = x
	_light.global_position = blade_point(0.55)
	match _state:
		"forming":
			form = clampf((_t - 0.35) / 0.4, 0.0, 1.0)
			if _t > 0.95:
				_state = "ready"
		"sheathing":
			form = clampf(1.0 - _t / 0.3, 0.0, 1.0)
			if _t > 0.9:
				_state = "hidden"
	_blade_mat.set_shader_parameter("swing", _swing)
	_apply_form()
	if _matte_review:
		_blade.scale_object_local(Vector3(1, maxf(0.001,form), 1))
		return
	_update_particles(dt, x)
	_update_trail(dt, x)


func _update_particles(dt: float, x: Transform3D) -> void:
	var up := x.basis.y.normalized()
	var visible_count := 0
	for i in COUNT:
		var m := _p_mode[i]
		var col := Color(0.9, 0.97, 1.0, 0.0)
		var s := 1.0
		match m:
			1:  # ring -> blade along a curve
				_p_t[i] += dt
				var k := clampf(_p_t[i] / 0.55, 0.0, 1.0)
				var target := blade_point(_p_home[i] * maxf(form, 0.3))
				var c := (_p_from[i] + target) * 0.5 + _p_ctrl[i] * 0.6
				var e := k * k * (3.0 - 2.0 * k)
				_p_pos[i] = _p_from[i].lerp(c, e).lerp(c.lerp(target, e), e)
				col.a = 0.0 if _p_t[i] < 0.0 else 0.9
				if k >= 1.0:
					_p_mode[i] = 2
			2:  # riding the blade: shimmer along it
				var t := fposmod(_p_home[i] + _t * 0.05 * (0.5 + _p_side[i].length() * 10.0), 1.0)
				var side := x.basis * _p_side[i] * (1.0 + 0.4 * sin(_t * 9.0 + i))
				_p_pos[i] = blade_point(t * form) + side
				col.a = 0.35 * form
				s = 0.6
			3:  # thrown off the swing, arcs out then homes back
				_p_t[i] += dt
				var home := blade_point(_p_home[i])
				if _p_t[i] < 0.18:
					_p_vel[i] *= pow(0.02, dt)
				else:
					var to := home - _p_pos[i]
					_p_vel[i] = _p_vel[i].lerp(to * 14.0, clampf(dt * 9.0, 0.0, 1.0))
					if to.length() < 0.05 or _p_t[i] > 0.9:
						_p_mode[i] = 2
				_p_pos[i] += _p_vel[i] * dt
				col.a = 0.95
				s = 1.2
			4:  # back into the rings
				_p_t[i] += dt
				var k2 := clampf(_p_t[i] / 0.5, 0.0, 1.0)
				var ring: Node3D = ring_l if i % 2 == 0 else ring_r
				var dst: Vector3 = _sheathe_to if _sheathe_to != null else (ring.global_position if ring != null else x.origin)
				var c2 := (_p_from[i] + dst) * 0.5 + _p_ctrl[i] * 0.5
				var e2 := k2 * k2
				_p_pos[i] = _p_from[i].lerp(c2, e2).lerp(c2.lerp(dst, e2), e2)
				col.a = 0.85 * (1.0 - k2 * k2)
				if k2 >= 1.0:
					_p_mode[i] = 0
		if col.a > 0.0:
			visible_count += 1
		_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s * particle_scale), _p_pos[i]))
		_mm.set_instance_color(i, col)
	_mmi.visible = visible_count > 0


var _prev_x = null


func _update_trail(dt: float, x: Transform3D) -> void:
	# Swept-arc smear. Between two rendered frames a fast strike can travel 60-90 degrees, which
	# reads as a skip. We rebuild the in-between blade positions by slerping the blade transform
	# (rotation about the hand, not a straight chord) and lay the smear across all of them, so the
	# eye sees one continuous arc each frame: the Black Desert trick for fast swords.
	const LIFE := 0.1
	const SUB := 8
	for p in _trail_pts:
		p[2] += dt
	while _trail_pts.size() > 0 and _trail_pts[0][2] > LIFE:
		_trail_pts.pop_front()
	var tip_now := x.origin + x.basis.y.normalized() * (1.04 * length)
	if _prev_x != null and form > 0.95 and dt > 0.0:
		var px: Transform3D = _prev_x
		var tip_prev := px.origin + px.basis.y.normalized() * (1.04 * length)
		var speed := tip_now.distance_to(tip_prev) / dt
		if speed > 2.2 or _swing > 0.3:
			for k in range(1, SUB + 1):
				var u := float(k) / SUB
				var ix := px.interpolate_with(x, u)
				var up := ix.basis.y.normalized()
				_trail_pts.append([ix.origin + up * (0.4 * length), ix.origin + up * (1.04 * length), dt * (1.0 - u)])
		while _trail_pts.size() > SUB * 10:
			_trail_pts.pop_front()
	_prev_x = x
	_trail_mesh.clear_surfaces()
	if _trail_pts.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := _trail_pts.size()
	for i in n - 1:
		var p0: Array = _trail_pts[i]
		var p1: Array = _trail_pts[i + 1]
		# break the ribbon where a swing ended and a new one began
		if (p0[1] as Vector3).distance_to(p1[1]) > 0.35:
			continue
		var c0 := _trail_col(p0, float(i) / (n - 1))
		var c1 := _trail_col(p1, float(i + 1) / (n - 1))
		var q := [p0[0], p0[1], p1[0], p1[1]]
		# base edge fades out, tip edge hot white
		var cb0 := Color(0.5, 0.78, 1.0, c0.a * 0.0)
		var cb1 := Color(0.5, 0.78, 1.0, c1.a * 0.0)
		var m0: Vector3 = (p0[0] as Vector3).lerp(p0[1], 0.55)
		var m1: Vector3 = (p1[0] as Vector3).lerp(p1[1], 0.55)
		var cm0 := Color(0.72, 0.9, 1.0, c0.a * 0.55)
		var cm1 := Color(0.72, 0.9, 1.0, c1.a * 0.55)
		_tri(p0[0], cb0, m0, cm0, p1[0], cb1)
		_tri(p1[0], cb1, m0, cm0, m1, cm1)
		_tri(m0, cm0, p0[1], c0, m1, cm1)
		_tri(m1, cm1, p0[1], c0, p1[1], c1)
	_trail_mesh.surface_end()


func _trail_col(p: Array, along: float) -> Color:
	var age := clampf(float(p[2]) / 0.1, 0.0, 1.0)
	return Color(1.0, 1.0, 1.0, pow(1.0 - age, 1.4) * pow(along, 0.5) * 0.95)


func _tri(a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color) -> void:
	_trail_mesh.surface_set_color(ca); _trail_mesh.surface_add_vertex(a)
	_trail_mesh.surface_set_color(cb); _trail_mesh.surface_add_vertex(b)
	_trail_mesh.surface_set_color(cc); _trail_mesh.surface_add_vertex(c)
