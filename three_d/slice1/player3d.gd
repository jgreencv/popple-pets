class_name PP3DPlayer
extends CharacterBody3D
## Slice 1 hero controller: move, sprint, jump, dash, dodge, J combo, hold-J charge,
## L Popple assist, E interact, C Light Contract. Real keys and the demo autopilot
## both call the same verbs (attack_down/attack_up/dash/dodge/jump/...).

signal hit_landed(target: Node, dmg: int, kind: String)
signal chain_changed(step: int, label: String)
signal charge_changed(on: bool, ready: bool)

const WALK := 4.4
const SPRINT := 7.2
const GRAVITY := 20.0
const JUMP_V := 6.2
const COMBO_WINDOW := 0.75
const CHARGE_AFTER := 0.28
const CHARGE_FULL := 0.9

var model: Node3D  # PP3DKitHero or PP3DHero (PP3DKit.USE_KIT)
var world: Node  # slice1.gd
var level := 5
var hp := 120.0
var hp_max := 120.0
var sp := 100.0
var sp_max := 100.0
var facing := Vector3(0, 0, -1)
var move_in := Vector2.ZERO  # x right, y down-screen (+z)
var sprint_held := false
var invuln := 0.0
var _burst := 0.0
var _hv := Vector3.ZERO
var _burst_v := Vector3.ZERO
var _lock := 0.0
var _chain := 0
var _chain_t := 0.0
var _j_down := false
var _j_t := 0.0
var _charging := false
var _air_dodge := true


func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.6
	col.shape = cap
	col.position.y = 0.8
	add_child(col)
	model = PP3DKit.make_hero()
	add_child(model)


func _physics_process(delta: float) -> void:
	invuln = maxf(0.0, invuln - delta)
	_lock = maxf(0.0, _lock - delta)
	if _chain > 0:
		_chain_t -= delta
		if _chain_t <= 0.0:
			_chain = 0
			chain_changed.emit(0, "")
	if _j_down:
		_j_t += delta
		if not _charging and _j_t >= CHARGE_AFTER:
			_charging = true
			model.play("charge")
			charge_changed.emit(true, false)
		elif _charging and _j_t >= CHARGE_FULL and _j_t - delta < CHARGE_FULL:
			charge_changed.emit(true, true)

	var dir := Vector3(move_in.x, 0, move_in.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var spd := WALK
	var sprinting := sprint_held and dir.length() > 0.1 and sp > 1.0 and not _charging
	if sprinting:
		spd = SPRINT
		sp = maxf(0.0, sp - 14.0 * delta)
	else:
		sp = minf(sp_max, sp + 22.0 * delta)
	if _charging:
		spd *= 0.35
	if _lock > 0.0:
		spd *= 0.15
	var hv := dir * spd
	# eased accel/decel: no instant starts and stops (After the Wind feel)
	var rate := 13.0 if dir.length() > 0.1 else 10.0
	_hv = _hv.lerp(hv, 1.0 - exp(-rate * delta))
	hv = _hv
	if _burst > 0.0:
		_burst -= delta
		hv = _burst_v
		_hv = _burst_v * 0.5
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		_air_dodge = true
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if dir.length() > 0.1 and _lock <= 0.0:
		facing = facing.slerp(dir.normalized(), 1.0 - exp(-11.0 * delta)).normalized()
	model.rotation.y = atan2(-facing.x, -facing.z)
	var hs := Vector2(_hv.x, _hv.z).length()
	var s01 := 0.45 * hs / WALK if hs <= WALK else 0.45 + 0.55 * (hs - WALK) / (SPRINT - WALK)
	model.set_move(0.0 if hs < 0.35 or _burst > 0.0 else clampf(s01, 0.0, 1.0))


# ---------------------------------------------------------------- verbs
func attack_down() -> void:
	_j_down = true
	_j_t = 0.0


func attack_up() -> void:
	if not _j_down:
		return
	_j_down = false
	if _charging:
		_charging = false
		var full := _j_t >= CHARGE_FULL
		charge_changed.emit(false, false)
		model.play("release")
		_lock = 0.45
		_strike(2.8 if full else 2.0, -1.0, 34 if full else 20, "charged")
		_chain = 0
		chain_changed.emit(0, "")
		return
	_basic()


func _basic() -> void:
	if _lock > 0.12:
		return
	_chain = (_chain % 3) + 1
	_chain_t = COMBO_WINDOW
	var names := ["", "attack", "attack2", "attack3"]
	model.play(names[_chain])
	_lock = 0.22 if _chain < 3 else 0.34
	_face_nearest()
	_burst = 0.08
	_burst_v = facing * (3.0 if _chain < 3 else 6.0)
	_strike(1.9, 0.25, [0, 8, 9, 14][_chain], "basic")
	chain_changed.emit(_chain, ["", "Basic Attack I", "Basic Attack II", "Basic Attack III"][_chain])


func finisher() -> void:
	if _chain != 3:
		return
	model.play("heavy")
	_lock = 0.5
	_strike(2.2, 0.1, 26, "finisher")
	_chain = 0
	chain_changed.emit(0, "")


func dash() -> void:
	if sp < 18.0 or _burst > 0.0:
		return
	sp -= 18.0
	var d := Vector3(move_in.x, 0, move_in.y)
	_burst_v = (d.normalized() if d.length() > 0.1 else facing) * 17.0
	_burst = 0.17
	invuln = 0.12


func dodge() -> void:
	if sp < 12.0 or _burst > 0.0:
		return
	if not is_on_floor():
		if not _air_dodge:
			return
		_air_dodge = false
	sp -= 12.0
	var d := Vector3(move_in.x, 0, move_in.y)
	_burst_v = (d.normalized() if d.length() > 0.1 else -facing) * 10.0
	_burst = 0.28
	invuln = 0.3
	model.play("dodge")


func jump() -> void:
	if is_on_floor():
		velocity.y = JUMP_V
		model.play("jump")
		_lock = 0.0  # jump cancels attack recovery


func hurt(dmg: float, from: Vector3) -> void:
	if invuln > 0.0:
		return
	hp = maxf(1.0, hp - dmg)
	invuln = 0.5
	model.play("hurt")
	var away := (global_position - from)
	away.y = 0
	_burst_v = away.normalized() * 6.0
	_burst = 0.12
	if world:
		world.on_player_hurt(dmg)


func _face_nearest() -> void:
	if world == null:
		return
	var t: Node3D = world.nearest_target(global_position, 3.0)
	if t:
		var d := t.global_position - global_position
		d.y = 0
		if d.length() > 0.05:
			facing = d.normalized()


func _strike(reach: float, min_dot: float, dmg: int, kind: String) -> void:
	if world == null:
		return
	for t in world.targets():
		var d: Vector3 = t.global_position - global_position
		d.y = 0
		if d.length() > reach + t.radius:
			continue
		if min_dot > -1.0 and d.length() > 0.3 and facing.dot(d.normalized()) < min_dot:
			continue
		t.take_hit(dmg, global_position)
		hit_landed.emit(t, dmg, kind)
