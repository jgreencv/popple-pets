class_name ZZeke
extends CharacterBody3D
## Zeke controller: eased walk / sprint, nanite sword draw + 3-hit combo, dodge roll.
## Input comes from move_input / held flags so the demo director can drive it too.

signal hit_landed(pos: Vector3, power: float)

const WALK := 3.4
const SPRINT := 6.8
const ACCEL := 9.0
const DECEL := 11.0
const TURN := 13.0
const COMBO_WINDOW := 0.55
const ROLL_SPEED := 7.5

var model: ZZekeModel
var sword: ZNaniteSword
var move_input := Vector2.ZERO  # x = right, y = forward (camera space)
var sprint_held := false
var cam_yaw := 0.0
## soft lock-on: strikes with no stick input turn toward the nearest of these within 3.5 m
var targets: Array[Node3D] = []
var _hv := Vector3.ZERO
var _facing := 0.0
var _combo := 0
var _combo_timer := 0.0
var _queued := ""
var _lunge := Vector3.ZERO
var _sheathe_timer := 0.0
var _draw_delay := 0.0
var _lock: Node3D


func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
	model = ZZekeModel.new()
	add_child(model)
	model.action_finished.connect(_on_action_finished)
	model.action_hit.connect(_on_action_hit)
	sword = ZNaniteSword.new()
	add_child(sword)
	sword.grip = model.bone_attach("RightHand")
	sword.ring_r = sword.grip
	sword.ring_l = model.bone_attach("LeftHand")


func attack() -> void:
	if model.current_action() == "roll":
		return
	if not sword.drawn:
		# first press: the rings stream nanites into the grip, then the first strike follows
		sword.draw()
		_sheathe_timer = 6.0
		_draw_delay = 0.75
		return
	if _draw_delay > 0.0:
		return
	if model.is_busy():
		if model.current_action().begins_with("slash") and _combo < 3:
			_queued = "slash%d" % (_combo + 1)
		return
	_start_slash(1 if _combo_timer <= 0.0 or _combo >= 3 else _combo + 1)


func dodge() -> void:
	if model.current_action() == "roll":
		return
	if model.is_busy() and not model.can_cancel():
		return
	var dir := _input_dir()
	if dir.length() < 0.1:
		dir = Vector3(sin(_facing), 0, cos(_facing))
	_facing = atan2(dir.x, dir.z)
	_queued = ""
	_combo = 0
	model.play("roll")
	_hv = dir * ROLL_SPEED


func toggle_sword() -> void:
	if sword.drawn:
		sword.sheathe()
	else:
		sword.draw()
		_sheathe_timer = 6.0


func _start_slash(n: int) -> void:
	_combo = n
	_combo_timer = COMBO_WINDOW
	_queued = ""
	var dir := _input_dir()
	if dir.length() > 0.1:
		_facing = atan2(dir.x, dir.z)
	else:
		var best: Node3D = null
		var bd := 3.5
		for t in targets:
			var dd := t.global_position.distance_to(global_position)
			if dd < bd:
				bd = dd
				best = t
		if best != null:
			var to := best.global_position - global_position
			_facing = atan2(to.x, to.z)
	model.play("slash%d" % n)
	var fwd := Vector3(sin(_facing), 0, cos(_facing))
	_lunge = fwd * (1.4 if n < 3 else 2.4)
	_lock = best_target()
	_sheathe_timer = 6.0


func _input_dir() -> Vector3:
	var v := Vector3(move_input.x, 0, -move_input.y)
	if v.length() > 1.0:
		v = v.normalized()
	return v.rotated(Vector3.UP, cam_yaw)


func _on_action_hit(action: String) -> void:
	if action.begins_with("slash"):
		sword.swing(1.4 if action == "slash3" else 1.0)
		var fwd := Vector3(sin(_facing), 0, cos(_facing))
		hit_landed.emit(global_position + fwd * 1.3 + Vector3.UP, 1.6 if action == "slash3" else 1.0)


func _on_action_finished(action: String) -> void:
	if action.begins_with("slash"):
		if _queued != "":
			var n := int(_queued.substr(5))
			_start_slash(n)
		else:
			_combo_timer = COMBO_WINDOW
	if action == "roll":
		_hv *= 0.3


func _physics_process(dt: float) -> void:
	_combo_timer -= dt
	if _draw_delay > 0.0:
		_draw_delay -= dt
		if _draw_delay <= 0.0 and not model.is_busy():
			_start_slash(1)
	if _combo_timer <= 0.0 and not model.is_busy():
		_combo = 0
	if sword.drawn and not model.is_busy():
		_sheathe_timer -= dt
		if _sheathe_timer <= 0.0:
			sword.sheathe()
	var act := model.current_action()
	var dir := _input_dir()
	if act == "roll":
		_hv = _hv.move_toward(Vector3.ZERO, dt * 4.0)
	elif act.begins_with("slash"):
		# short lunge into the strike, then plant
		_hv = _hv.lerp(_lunge, clampf(dt * 14.0, 0.0, 1.0))
		_lunge = _lunge.move_toward(Vector3.ZERO, dt * 9.0)
		# never lunge through the target: plant at striking range
		if _lock != null and _lock.global_position.distance_to(global_position) < 1.15:
			_lunge = Vector3.ZERO
			_hv = _hv.move_toward(Vector3.ZERO, dt * 30.0)
		if model.can_cancel() and dir.length() > 0.2 and _queued == "":
			pass
	else:
		var top := SPRINT if sprint_held else WALK
		var target := dir * top
		var rate := ACCEL if target.length() > _hv.length() else DECEL
		_hv = _hv.move_toward(target, rate * dt * maxf(1.0, top * 0.5))
		if dir.length() > 0.1:
			var want := atan2(dir.x, dir.z)
			_facing = lerp_angle(_facing, want, 1.0 - exp(-TURN * dt))
	velocity.x = _hv.x
	velocity.z = _hv.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * dt
	move_and_slide()
	model.rotation.y = lerp_angle(model.rotation.y, _facing, 1.0 - exp(-20.0 * dt))
	model.set_move(Vector2(_hv.x, _hv.z).length() if act == "" else 0.0)


func ground_speed() -> float:
	return Vector2(_hv.x, _hv.z).length()


func face_point(p: Vector3) -> void:
	var to := p - global_position
	_facing = atan2(to.x, to.z)


func best_target() -> Node3D:
	var best: Node3D = null
	var bd := 3.5
	for t in targets:
		var dd := t.global_position.distance_to(global_position)
		if dd < bd:
			bd = dd
			best = t
	return best
