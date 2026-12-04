class_name Hero
extends CharacterBody2D
## The player. 8-direction movement on the 3/4 plane, run (Shift), dodge roll (C / K), attack (Space).
## Boy slashes, girl casts an orb. Sprites: v4 production sheets at 58 px (no runtime scaling).
## Feel numbers follow the Phaser lane's core (src/core/field.ts FEEL) so both prototypes match.

signal attacked(kind: String)

const WALK_SPEED := 75.0
const RUN_SPEED := 158.0  ## v0.2: +32% (Jerome: "I wish the running was a little bit faster"); walk unchanged
const ACCEL := 2200.0  ## px/s^2: full run speed in ~0.07 s
const RUN_ANIM_SCALE := 1.25  ## run cycle plays faster to match the higher speed
const DEPTH_SCALE := 0.85  ## vertical speed on the foreshortened ground plane
const DODGE_DIST := 44.0
const DODGE_MOVE_TIME := 0.28
const DODGE_IFRAMES := Vector2(0.03, 0.26)  ## i-frame window inside the roll (seconds)
const DODGE_COOLDOWN := 0.5
const RUN_FALLBACK_SPEED_SCALE := 1.7  ## used only if a sheet has no run rows

@export var hero_id: String = "boy"

var facing := Vector2.DOWN
var hface := 1
var input_dir := Vector2.ZERO
var running := false
var max_hp := 60
var hp := 60
var stats: Stats
var attack_move: MoveData
var skill_move: MoveData
var touch_vector := Vector2.ZERO  ## set by the touch overlay

var _sprite: AnimatedSprite2D
var _mat: ShaderMaterial
var _state := "move"  ## move | dodge | attack | hurt
var _state_t := 0.0
var _dodge_dir := Vector2.ZERO
var _dodge_cd := 0.0
var _iframes := 0.0
var _flash := 0.0
var _hit_done: Dictionary = {}
var _orb_spawned := false
var _ghost_t := 0.0
var _knock := Vector2.ZERO
var _regen_t := 0.0
var _was_running := false
var _run_dust_t := 0.0


func _ready() -> void:
	add_to_group(&"player")
	collision_layer = 2
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(10, 6)
	shape.shape = box
	shape.position = Vector2(0, -3)
	add_child(shape)
	var shadow := Polygon2D.new()
	shadow.polygon = _ellipse(9, 3)
	shadow.color = Color(0.1, 0.05, 0.16, 0.35)
	add_child(shadow)
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "Sprite"
	add_child(_sprite)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/shaders/flash.gdshader")
	_sprite.material = _mat
	setup(hero_id)


func setup(id: String) -> void:
	hero_id = id
	SheetLoader.apply_to(_sprite, Game.SHEETS[id])
	var cls := HeroClass.for_hero(id)
	stats = HeroClass.base_stats(cls).at_level(Game.hero_level)
	attack_move = HeroClass.move(cls, "attack")
	skill_move = HeroClass.move(cls, "skill")
	max_hp = stats.hp
	hp = max_hp
	_idle()


static func _ellipse(rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func is_invulnerable() -> bool:
	return _iframes > 0.0 or (_state == "dodge" and _state_t >= DODGE_IFRAMES.x and _state_t <= DODGE_IFRAMES.y)


func read_input() -> Vector2:
	var v := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if touch_vector.length() > 0.15:
		v = touch_vector.limit_length(1.0)
	return v


func _physics_process(delta: float) -> void:
	_dodge_cd = maxf(0.0, _dodge_cd - delta)
	_iframes = maxf(0.0, _iframes - delta)
	_flash = maxf(0.0, _flash - delta * 7.0)
	_mat.set_shader_parameter(&"flash", _flash)
	_sprite.modulate.a = 0.55 if (_iframes > 0.0 and int(_iframes * 20.0) % 2 == 0) else 1.0
	input_dir = read_input()
	running = Input.is_action_pressed(&"run")
	_state_t += delta
	match _state:
		"move":
			if Input.is_action_just_pressed(&"dodge") and _dodge_cd <= 0.0:
				_start_dodge()
			elif Input.is_action_just_pressed(&"attack"):
				_start_attack()
			else:
				_move()
		"dodge":
			_update_dodge(delta)
		"attack":
			_update_attack()
		"hurt":
			velocity = _knock
			_knock = _knock.move_toward(Vector2.ZERO, 600.0 * delta)
			move_and_slide()
			if _state_t > 0.18:
				_state = "move"


func _dir() -> String:
	return SheetLoader.dir8(facing)


func _idle() -> void:
	_sprite.speed_scale = 1.0
	if not SheetLoader.play_dir(_sprite, ["idle"], _dir()):
		SheetLoader.play_dir(_sprite, ["walk"], _dir())
		_sprite.stop()
		_sprite.frame = 0


func _move() -> void:
	var v := input_dir
	if v.length() > 0.05:
		facing = v.normalized()
		if absf(v.x) > 0.1:
			hface = -1 if v.x < 0 else 1
		var target := Vector2(v.x, v.y * DEPTH_SCALE) * (RUN_SPEED if running else WALK_SPEED)
		# snappy: near-instant start, a short kick-off when a run begins
		velocity = velocity.move_toward(target, ACCEL * get_physics_process_delta_time())
		if running and not _was_running:
			_run_dust_t = 0.0
			FX.dust_puff(get_parent(), global_position)
		_run_dust_t -= get_physics_process_delta_time()
		if running and _run_dust_t <= 0.0:
			_run_dust_t = 0.22
			FX.dust_puff(get_parent(), global_position + Vector2(-facing.x * 4.0, 0))
		_sprite.speed_scale = RUN_ANIM_SCALE if running else 1.0
		if running and not SheetLoader.play_dir(_sprite, ["run"], _dir()):
			SheetLoader.play_dir(_sprite, ["walk"], _dir())
			_sprite.speed_scale = RUN_FALLBACK_SPEED_SCALE
		elif not running:
			SheetLoader.play_dir(_sprite, ["walk"], _dir())
	else:
		velocity = velocity.move_toward(Vector2.ZERO, ACCEL * 1.5 * get_physics_process_delta_time())
		if velocity.length() < 20.0:
			velocity = Vector2.ZERO
			_idle()
	_was_running = running and v.length() > 0.05
	move_and_slide()


func _start_dodge() -> void:
	_state = "dodge"
	_state_t = 0.0
	_dodge_dir = (input_dir if input_dir.length() > 0.1 else facing).normalized()
	facing = _dodge_dir
	_dodge_cd = DODGE_COOLDOWN
	_ghost_t = 0.0
	FX.dust_puff(get_parent(), global_position)
	_sprite.speed_scale = 1.0
	if not SheetLoader.play_dir(_sprite, ["roll", "dodge"], _dir(), true):
		_sprite.speed_scale = 2.4


func _update_dodge(delta: float) -> void:
	if _state_t < DODGE_MOVE_TIME:
		var k := 1.6 - 1.2 * (_state_t / DODGE_MOVE_TIME)  # fast start, eases out; integrates to ~DODGE_DIST
		velocity = Vector2(_dodge_dir.x, _dodge_dir.y * DEPTH_SCALE) * (DODGE_DIST / DODGE_MOVE_TIME) * k
	else:
		velocity = Vector2.ZERO
	move_and_slide()
	_ghost_t -= delta
	if _ghost_t <= 0.0 and _state_t < DODGE_MOVE_TIME:
		_ghost_t = 0.05
		FX.afterimage(get_parent(), _sprite, global_position)
	var done := not _sprite.is_playing() or _state_t >= 0.45
	if done:
		_state = "move"
		_sprite.speed_scale = 1.0
		FX.dust_puff(get_parent(), global_position)


func _start_attack() -> void:
	_state = "attack"
	_state_t = 0.0
	_hit_done.clear()
	_orb_spawned = false
	velocity = Vector2.ZERO
	if absf(facing.x) > 0.1:
		hface = -1 if facing.x < 0 else 1
	_sprite.speed_scale = 1.0
	SheetLoader.play_dir(_sprite, ["attack"], "e" if hface > 0 else "w", true)
	attacked.emit("slash" if hero_id == "boy" else "orb")


func _update_attack() -> void:
	var sf := _sprite.sprite_frames
	var fps := sf.get_animation_speed(&"attack")
	var count := sf.get_frame_count(&"attack")
	var fi := int(_state_t * fps)
	if hero_id == "boy" and fi >= 3 and fi <= 4:
		for e in get_tree().get_nodes_in_group(&"enemies"):
			var en := e as Node2D
			if _hit_done.has(en) or not en.has_method("receive_attack"):
				continue
			var dx := (en.global_position.x - global_position.x) * hface
			if dx > -4.0 and dx < 56.0 and absf(en.global_position.y - global_position.y) < 20.0:
				_hit_done[en] = true
				en.receive_attack(attack_move, stats, Game.hero_level, global_position, "slash")
	if hero_id == "girl" and fi >= count - 1 and not _orb_spawned:
		_orb_spawned = true
		var orb := Projectile.new()
		orb.setup_orb(global_position + Vector2(hface * 34, 0), hface, attack_move, stats, Game.hero_level)
		(FX.overlay if is_instance_valid(FX.overlay) else get_parent()).add_child(orb)
	if fi >= count:
		_state = "move"
		_idle()


func hurt(amount: int, from: Vector2) -> void:
	if is_invulnerable():
		return
	hp = maxi(1, hp - amount)  # cozy rule: wild fights never knock the hero out
	_iframes = 0.8
	_flash = 1.0
	_knock = (global_position - from).normalized() * 160.0
	_state = "hurt"
	_state_t = 0.0
	FX.damage_number(get_parent(), global_position + Vector2(0, -58), amount, Color("ff9a8a"))
	Events.player_hurt.emit(amount)


func _process(delta: float) -> void:
	_regen_t += delta
	if _regen_t >= 0.5:
		_regen_t = 0.0
		if hp < max_hp and _iframes <= 0.0:
			hp += 1
