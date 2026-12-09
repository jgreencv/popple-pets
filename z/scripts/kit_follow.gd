class_name ZKitFollow
extends Node3D
## Fox Kit at heel: trots to a spot behind Zeke's off-hand side, hops when moving, sits when he stops,
## backs off and watches during combat. The Tripo mesh is unrigged, so the motion is whole-body.

const HEIGHT := 0.68
const MODEL_YAW := PI * 0.5  # Tripo fox faces -X; this turns it to +Z

var target: ZZeke
var _vel := Vector3.ZERO
var _model: Node3D
var _t := 0.0
var _yaw := 0.0
var _mats: Array[ShaderMaterial] = []
var _phase := 0.0


func _ready() -> void:
	_model = ZAssets.spawn("res://z/models/kit.glb", HEIGHT, MODEL_YAW)
	add_child(_model)
	# cel shader + ink line, and a procedural trot in the vertex shader (legs swing, tail sways)
	_mats = ZAssets.toonify(_model, true, 1.4, 0.4)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (mi as MeshInstance3D).mesh.get_aabb()
		for m in _mats:
			m.set_shader_parameter("aabb_lo", a.position)
			m.set_shader_parameter("aabb_size", a.size)
			m.set_shader_parameter("fwd_sign", -1.0)
		break


func _physics_process(dt: float) -> void:
	if target == null:
		return
	_t += dt
	var fwd := Vector3(sin(target.model.rotation.y), 0, cos(target.model.rotation.y))
	var right := fwd.cross(Vector3.UP)
	var fighting := target.model.is_busy() or target.is_drawn()
	var heel := target.global_position - fwd * (1.0 if not fighting else 2.4) - right * (0.75 if not fighting else 1.4)
	var to := heel - global_position
	to.y = 0
	var d := to.length()
	var want := Vector3.ZERO
	if d > 0.25:
		want = to.normalized() * clampf(d * 3.2, 0.0, target.ground_speed() + 3.0)
	_vel = _vel.lerp(want, 1.0 - exp(-6.0 * dt))
	global_position += _vel * dt
	global_position.y = 0.0
	var spd := _vel.length()
	var face := _vel if spd > 0.3 else (target.global_position - global_position)
	if face.length() > 0.05:
		_yaw = lerp_angle(_yaw, atan2(face.x, face.z), 1.0 - exp(-8.0 * dt))
	rotation.y = _yaw
	# trot hop + body pitch; settle (slight squash) when still
	_phase += dt * (6.0 + spd * 2.6) * clampf(spd / 0.6, 0.0, 1.0)
	for m in _mats:
		m.set_shader_parameter("gait_phase", _phase)
		m.set_shader_parameter("gait_amp", clampf(spd / 5.0, 0.0, 1.0) * 0.16)
		m.set_shader_parameter("tail_amp", 0.05 + clampf(spd / 6.0, 0.0, 0.08))
	var hop := absf(sin(_phase)) * clampf(spd / 4.0, 0.0, 1.0) * 0.035
	_model.position.y = hop
	_model.rotation.x = -clampf(spd / 8.0, 0.0, 0.12) + sin(_t * (9.0 + spd)) * 0.04 * clampf(spd / 3.0, 0, 1)
	var breathe := 1.0 + sin(_t * 2.2) * 0.012 * (1.0 - clampf(spd, 0.0, 1.0))
	_model.scale = Vector3(1.0, breathe, 1.0)
