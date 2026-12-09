class_name ZZeke
extends CharacterBody3D
## Zeke controller (Lane A rig). Game run (Kurtzpel/BDO: run is the default gait, Shift sprints).
## Swordsman kit in two modes:
##   TWIN BLADES - each gold ring streams nanites into its own hand and forms a blade; 4-hit chain.
##   GREATSWORD  - hands clamp together: both blades pour into the clamp point and re-form as one
##                 long greatsword; 3 heavy hits. Clamp again (Q) to split back into twins.
## Input comes from move_input / held flags so the demo director can drive it too.

signal hit_landed(pos: Vector3, power: float)

const WALK := 1.6
const RUN := 5.0
const SPRINT := 7.4
const ACCEL := 10.0
const DECEL := 12.0
const TURN := 13.0
const COMBO_WINDOW := 0.6
const ROLL_SPEED := 7.5
const CHAINS := {"twin": ["t1", "t2", "t3", "t4"], "great": ["g1", "g2", "g3"]}

var model: ZZekeModel
var blade_r: ZNaniteSword
var blade_l: ZNaniteSword
var great: ZNaniteSword
var sword: ZNaniteSword  # compatibility: "the" blade (Kit reads sword.drawn)
var mode := "twin"
var move_input := Vector2.ZERO  # x = right, y = forward (camera space)
var sprint_held := false
var cam_yaw := 0.0
var targets: Array[Node3D] = []
var _hv := Vector3.ZERO
var _facing := 0.0
var _combo := 0
var _combo_timer := 0.0
var _queued := false
var _lunge := Vector3.ZERO
var _sheathe_timer := 0.0
var _draw_delay := 0.0
var _lock: Node3D
var _hand_r: Node3D
var _hand_l: Node3D
var _merge_pending := ""
var _merge_t := 0.0
var _pulse: OmniLight3D
var _pulse_e := 0.0
var _flash := 0.0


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
	_hand_r = model.bone_attach("RightHand")
	_hand_l = model.bone_attach("LeftHand")
	blade_r = _make_blade(_hand_r, 0.95, 1.0, Vector3(90, 0, 0))
	blade_l = _make_blade(_hand_l, 0.95, 1.0, Vector3(90, 0, 0))
	great = _make_blade(_hand_r, 1.7, 1.75, Vector3(90, 0, 0))
	sword = blade_r
	_pulse = OmniLight3D.new()
	_pulse.light_color = Color(0.85, 0.93, 1.0)
	_pulse.omni_range = 5.0
	_pulse.light_energy = 0.0
	add_child(_pulse)


func _make_blade(hand: Node3D, length: float, width: float, rot: Vector3) -> ZNaniteSword:
	var b := ZNaniteSword.new()
	b.length = length
	b.width_mul = width
	b.grip_rotation_deg = rot
	b.grip = hand
	b.ring_l = hand
	b.ring_r = hand
	add_child(b)
	return b


func blades() -> Array[ZNaniteSword]:
	if mode == "twin":
		return [blade_r, blade_l]
	return [great]


func is_drawn() -> bool:
	for b in blades():
		if b.drawn:
			return true
	return false


## blade out and a target close: the camera rolls in
func in_combat() -> bool:
	return (is_drawn() or model.is_busy()) and best_target(7.0) != null


func _draw_blades() -> void:
	for b in blades():
		b.merge_from = null
		b.draw()
	_sheathe_timer = 7.0
	model.combat = true


func _sheathe_blades() -> void:
	for b in [blade_r, blade_l, great]:
		b.sheathe()
	model.combat = false


func attack() -> void:
	if model.current_action() == "roll" or model.current_action() == "clamp":
		return
	if not is_drawn():
		# first press: the rings stream nanites into the hands, then the first strike follows
		_draw_blades()
		_draw_delay = 0.75
		return
	if _draw_delay > 0.0:
		return
	var chain: Array = CHAINS[mode]
	if model.is_busy():
		if _combo < chain.size():
			_queued = true
		return
	_start_strike(1 if _combo_timer <= 0.0 or _combo >= chain.size() else _combo + 1)


## Q: clamp the hands together -> twin blades pour into one greatsword (or split it back)
func switch_mode() -> void:
	if model.current_action() == "roll" or model.current_action() == "clamp":
		return
	var to := "great" if mode == "twin" else "twin"
	if not is_drawn():
		mode = to
		_draw_blades()
		return
	_queued = false
	_combo = 0
	model.play("clamp")
	_hv = Vector3.ZERO
	_merge_pending = to
	_merge_t = 0.0
	_sheathe_timer = 7.0


func _clamp_point() -> Vector3:
	return (_hand_r.global_position + _hand_l.global_position) * 0.5


func dodge() -> void:
	if model.current_action() == "roll":
		return
	if model.is_busy() and not model.can_cancel():
		return
	var dir := _input_dir()
	if dir.length() < 0.1:
		dir = Vector3(sin(_facing), 0, cos(_facing))
	_facing = atan2(dir.x, dir.z)
	_queued = false
	_combo = 0
	model.play("roll")
	_hv = dir * ROLL_SPEED


func toggle_sword() -> void:
	if is_drawn():
		_sheathe_blades()
	else:
		_draw_blades()


func _start_strike(n: int) -> void:
	_combo = n
	_combo_timer = COMBO_WINDOW
	_queued = false
	var dir := _input_dir()
	if dir.length() > 0.1:
		_facing = atan2(dir.x, dir.z)
	else:
		var best := best_target()
		if best != null:
			var to := best.global_position - global_position
			_facing = atan2(to.x, to.z)
	var act: String = CHAINS[mode][n - 1]
	model.play(act)
	var fwd := Vector3(sin(_facing), 0, cos(_facing))
	var last := n == (CHAINS[mode] as Array).size()
	_lunge = fwd * (1.3 if not last else 2.2) * (0.8 if mode == "great" else 1.0)
	_lock = best_target()
	_sheathe_timer = 7.0


func _input_dir() -> Vector3:
	var v := Vector3(move_input.x, 0, -move_input.y)
	if v.length() > 1.0:
		v = v.normalized()
	return v.rotated(Vector3.UP, cam_yaw)


func _on_action_hit(action: String) -> void:
	if action == "clamp":
		return
	var heavy := action == "t4" or action.begins_with("g")
	for b in blades():
		b.swing(1.5 if heavy else 1.0)
	var fwd := Vector3(sin(_facing), 0, cos(_facing))
	var power := 1.0
	if mode == "great":
		power = 1.8 if action != "g3" else 2.4
	elif action == "t4":
		power = 1.5
	hit_landed.emit(global_position + fwd * (1.4 if mode == "twin" else 1.9) + Vector3.UP, power)
	_flash = 0.6


func _on_action_finished(action: String) -> void:
	if action == "roll":
		_hv *= 0.3
		return
	if action == "clamp":
		return
	if _queued:
		_start_strike(_combo + 1)
	else:
		_combo_timer = COMBO_WINDOW


func _physics_process(dt: float) -> void:
	_combo_timer -= dt
	if _draw_delay > 0.0:
		_draw_delay -= dt
		if _draw_delay <= 0.0 and not model.is_busy():
			_start_strike(1)
	if _combo_timer <= 0.0 and not model.is_busy():
		_combo = 0
	# the clamp: blades pour into the meeting hands, then the new form builds out of that point
	if _merge_pending != "":
		_merge_t += dt
		if _merge_t > 0.28 and _merge_t - dt <= 0.28:
			var p := _clamp_point()
			for b in blades():
				b.sheathe(p)
			_pulse_e = 1.0
		if _merge_t > 0.62:
			mode = _merge_pending
			_merge_pending = ""
			var p2 := _clamp_point()
			for b in blades():
				b.merge_from = p2
				b.draw()
			_pulse_e = 2.2
			_flash = 1.0
	_pulse_e = maxf(0.0, _pulse_e - dt * 3.0)
	_pulse.light_energy = _pulse_e * 2.5
	_pulse.global_position = _clamp_point()
	if is_drawn() and not model.is_busy():
		_sheathe_timer -= dt
		if _sheathe_timer <= 0.0:
			_sheathe_blades()
	_flash = maxf(0.0, _flash - dt * 5.0)
	model.flash(_flash)
	var act := model.current_action()
	var dir := _input_dir()
	if act == "roll":
		_hv = _hv.move_toward(Vector3.ZERO, dt * 4.0)
	elif act == "clamp":
		_hv = _hv.move_toward(Vector3.ZERO, dt * 20.0)
	elif act != "":
		_hv = _hv.lerp(_lunge, clampf(dt * 14.0, 0.0, 1.0))
		_lunge = _lunge.move_toward(Vector3.ZERO, dt * 9.0)
		if _lock != null and _lock.global_position.distance_to(global_position) < (1.2 if mode == "twin" else 1.7):
			_lunge = Vector3.ZERO
			_hv = _hv.move_toward(Vector3.ZERO, dt * 30.0)
	else:
		var mag := dir.length()
		var top := SPRINT if sprint_held else (RUN if mag > 0.55 else WALK)
		var target := dir.normalized() * top if mag > 0.05 else Vector3.ZERO
		var rate := ACCEL if target.length() > _hv.length() else DECEL
		_hv = _hv.move_toward(target, rate * dt * maxf(1.0, top * 0.5))
		if mag > 0.1:
			var want := atan2(dir.x, dir.z)
			_facing = lerp_angle(_facing, want, 1.0 - exp(-TURN * dt))
	velocity.x = _hv.x
	velocity.z = _hv.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * dt
	move_and_slide()
	model.rotation.y = lerp_angle(model.rotation.y, _facing, 1.0 - exp(-20.0 * dt))
	model.set_move(Vector2(_hv.x, _hv.z).length() if act == "" else 0.0)
	model.combat = is_drawn()


func ground_speed() -> float:
	return Vector2(_hv.x, _hv.z).length()


func face_point(p: Vector3) -> void:
	var to := p - global_position
	_facing = atan2(to.x, to.z)


func best_target(r := 3.5) -> Node3D:
	var best: Node3D = null
	var bd := r
	for t in targets:
		var dd := t.global_position.distance_to(global_position)
		if dd < bd:
			bd = dd
			best = t
	return best
