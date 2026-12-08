class_name PP3DWildPopple
extends Node3D
## A wild Popple in the field. Calm ones let you stand beside them (bond builds);
## ones above your level notice you inside aggro_radius and attack. Any Popple you
## hit fights back. At 0 HP it faints: Light Contract (C) or Harvest (E, life skill).

signal fainted(p: PP3DWildPopple)

enum S { CALM, CURIOUS, HOSTILE, FAINTED, GONE, PARTNER }

@export var species := "froggle"
@export var display_name := "Froggle"
@export var level := 5
@export var aggro_radius := 0.0  # 0 = never starts a fight
@export var hp_max := 40.0
@export var harvest_item := "Dew Gel"
@export var harvest_skill := "Gathering"
@export var harvest_need := 1

var hp := 40.0
var state := S.CALM
var radius := 0.4
var bond := 0.0  # 0..1, grows while you stand beside it calmly
var model: Node3D  # PP3DKitPopple or PP3DPopple (PP3DKit.USE_KIT)
var player: PP3DPlayer
var world: Node
var home := Vector3.ZERO
var _wander_t := 0.0
var _wander_to := Vector3.ZERO
var _atk_cd := 1.0
var _windup := 0.0
var _tele: MeshInstance3D
var _face := Vector3(0, 0, 1)


func _ready() -> void:
	hp = hp_max
	home = global_position
	_wander_to = home
	model = PP3DKit.make_popple()
	add_child(model)
	model.build(species)
	radius = maxf(0.3, PP3DPopple.HEIGHTS.get(species, 0.3) * 0.9)
	_tele = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.0
	ring.outer_radius = 1.0
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.albedo_color = Color(1.0, 0.55, 0.5, 0.35)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.01
	disc.material = tm
	_tele.mesh = disc
	_tele.position.y = 0.03
	_tele.visible = false
	add_child(_tele)


func is_hostile_to_player() -> bool:
	return state == S.HOSTILE


func take_hit(dmg: int, from: Vector3) -> void:
	if state == S.FAINTED or state == S.GONE or state == S.PARTNER:
		return
	hp -= dmg
	model.play("hurt")
	var away := global_position - from
	away.y = 0
	global_position += away.normalized() * (0.25 if species == "mudlet" else 0.5)
	if world:
		world.float_text(global_position + Vector3(0, PP3DPopple.HEIGHTS.get(species, 0.3) + 0.5, 0), str(dmg))
	if hp <= 0.0:
		_faint()
	else:
		state = S.HOSTILE
		_windup = 0.0
		_tele.visible = false


func _faint() -> void:
	hp = 0.0
	state = S.FAINTED
	_tele.visible = false
	model.play("faint")
	fainted.emit(self)


func revive_and_leave() -> void:
	state = S.GONE
	model.play("revive")
	var t := create_tween()
	t.tween_interval(0.8)
	t.tween_callback(func(): model.set_move(0.7))
	var away := (global_position - player.global_position)
	away.y = 0
	_face = away.normalized()
	model.rotation.y = atan2(-_face.x, -_face.z)
	t.tween_property(self, "global_position", global_position + _face * 9.0, 2.6)
	t.tween_callback(queue_free)


func become_partner() -> void:
	state = S.PARTNER
	hp = hp_max
	model.play("revive")
	var t := create_tween()
	t.tween_interval(0.7)
	t.tween_callback(func(): model.play("happy"))


func assist(target: Node3D) -> void:
	if state != S.PARTNER or target == null:
		return
	var d := target.global_position - global_position
	d.y = 0
	_face = d.normalized()
	model.rotation.y = atan2(-_face.x, -_face.z)
	var t := create_tween()
	t.tween_property(self, "global_position", target.global_position - _face * 0.5, 0.18)
	t.tween_callback(_assist_hit.bind(target))


func _assist_hit(target: Node3D) -> void:
	model.play("attack")
	if is_instance_valid(target) and target.has_method("take_hit"):
		target.take_hit(12, global_position)
		if world:
			world.toast("%s used Reed Splash" % display_name)


func _physics_process(delta: float) -> void:
	if player == null or state == S.FAINTED or state == S.GONE:
		model.set_move(0.0)
		return
	var to_p := player.global_position - global_position
	to_p.y = 0
	var dist := to_p.length()
	match state:
		S.PARTNER:
			var follow := player.global_position - player.facing * 1.2 + Vector3(0.8, 0, 0)
			var d := follow - global_position
			d.y = 0
			if d.length() > 0.5:
				var sp := minf(d.length() * 3.0, 8.0)
				global_position += d.normalized() * sp * delta
				_face = d.normalized()
				model.set_move(clampf(sp / 6.0, 0.3, 1.0))
			else:
				model.set_move(0.0)
				_face = player.facing
		S.CALM, S.CURIOUS:
			if aggro_radius > 0.0 and level > player.level and dist < aggro_radius:
				state = S.HOSTILE
				if world:
					world.toast("%s Lv %d noticed you" % [display_name, level])
				return
			if dist < 2.4:
				state = S.CURIOUS
				_face = to_p.normalized()
				model.set_move(0.0)
				if player.velocity.length() < 0.5:
					var before := bond
					bond = minf(1.0, bond + delta * 0.35)
					if before < 1.0 and bond >= 1.0:
						model.play("happy")
						if world:
							world.on_bonded(self)
			else:
				state = S.CALM
				_wander(delta)
		S.HOSTILE:
			_face = to_p.normalized()
			_atk_cd -= delta
			if _windup > 0.0:
				_windup -= delta
				_tele.global_position = global_position + _face * 0.9 + Vector3(0, 0.03, 0)
				if _windup <= 0.0:
					_tele.visible = false
					model.play("attack")
					global_position += _face * 0.6
					if dist < 1.6:
						player.hurt(9.0 if species == "mudlet" else 5.0, global_position)
					_atk_cd = 1.6
			elif dist > 1.3:
				global_position += _face * (3.4 if species == "mudlet" else 2.6) * delta
				model.set_move(0.8)
			else:
				model.set_move(0.0)
				if _atk_cd <= 0.0:
					_windup = 0.45
					_tele.visible = true
					_tele.scale = Vector3(0.9, 1, 0.9)
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-_face.x, -_face.z), 1.0 - exp(-10.0 * delta))


func _wander(delta: float) -> void:
	_wander_t -= delta
	if _wander_t <= 0.0:
		_wander_t = randf_range(2.0, 4.5)
		_wander_to = home + Vector3(randf_range(-2.0, 2.0), 0, randf_range(-2.0, 2.0))
	var d := _wander_to - global_position
	d.y = 0
	if d.length() > 0.2:
		_face = d.normalized()
		global_position += _face * 0.9 * delta
		model.set_move(0.35)
	else:
		model.set_move(0.0)
