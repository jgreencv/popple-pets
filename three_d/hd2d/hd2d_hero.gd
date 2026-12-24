class_name HD2DHero
extends CharacterBody3D
## HD-2D hero: the pixel hero (hero44 sheet, made for the 480x270 grid, shown 2x) moving through the 3D world.
## Walk, run, jump, ledge grab and mantle, and climbing on surfaces tagged climbable (group "climbable").
## The camera yaw is fixed, so up on the stick is always north (-z).

signal state_changed(state: StringName)

const WALK := 3.2
const RUN := 6.0
const ACCEL := 30.0
const JUMP_V := 8.2
const GRAVITY := 24.0
const CLIMB_SPEED := 2.4
const MANTLE_TIME := 0.32
const HERO_PS := 1.0 / 16.0  ## hero sheets are drawn for the 480x270 grid: 16 texels per cell

## Body measures follow the sheet's drawn height (target_height): 30 px -> about 1.9 cells tall.
var body_h := 2.0      ## collision capsule height
var reach := 2.7       ## how high above the feet the hands can grab a ledge
var hang_drop := 2.35  ## feet below the ledge top while hanging

var tall := 1.875      ## the drawn height, for effects, numbers and bars
var girth := 0.0       ## extra half width of the body over the 30 px hero
var pose_lock := 0.0   ## seconds a getting-hit or victory pose holds (moving or a move ends it)

var sprite: PixelSprite3D
var facing := "s"
var state: StringName = &"ground"  ## ground, air, hang, climb, mantle
var climb_normal := Vector3.ZERO
var input_enabled := true
var attack_lock := 0.0  ## seconds left in a chain move: input waits, the move's lunge carries
var scripted_input := Vector2.ZERO  ## for the demo run and tests
var scripted_run := false
var scripted_jump := false
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _mantle_t := 0.0
var _push_t := 0.0
var _coyote := 0.0
var _jump_buffer := 0.0
var _regrab_lock := 0.0


func _ready() -> void:
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50.0)


var _lean := 0.0


func setup(lean: float, sheet := "res://assets/sprites/hd2d/hero-boy.json") -> void:
	_lean = lean
	sprite = PixelSprite3D.from_sheet(sheet, HD2DSprites.texel(sheet), lean)
	tall = float(sprite.sheet.get("target_height", 44)) * sprite.pixel_size
	body_h = tall * 0.8
	reach = maxf(tall * 0.83 + 0.45, 2.1)  # the world's 2-high ledges stay in reach at the smaller size (PP-S75)
	hang_drop = tall * 0.92
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3 if tall < 2.2 else 0.34
	cap.height = body_h
	cs.shape = cap
	cs.position.y = body_h / 2.0
	add_child(cs)
	girth = sprite.girth()
	sprite.set_rim(0.6)
	add_child(sprite)
	sprite.play("idle", facing)


## Swap to another sheet of the same hero (a class's weapon set, PP-S123): same place, facing, crown and rim.
func wear(sheet: String) -> void:
	if sprite == null or sprite.sheet_path == sheet or not FileAccess.file_exists(sheet):
		return
	var old := sprite
	var head := String(old.get_meta("head_look", ""))
	sprite = PixelSprite3D.from_sheet(sheet, HD2DSprites.texel(sheet), _lean)
	sprite.position = old.position
	sprite.set_rim(0.6)
	add_child(sprite)
	remove_child(old)
	old.queue_free()
	girth = sprite.girth()
	if head != "":
		HD2DLook.apply_head(sprite, head)
	sprite.play("idle", facing, true)


func _move_input() -> Vector2:
	if not input_enabled:
		return scripted_input
	var v := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	return v if v.length() > 0.1 else scripted_input


func _run_held() -> bool:
	return scripted_run or (input_enabled and Input.is_action_pressed(&"hd2d_run"))


func _jump_pressed() -> bool:
	var j := scripted_jump or (input_enabled and Input.is_action_just_pressed(&"hd2d_jump"))
	scripted_jump = false
	return j


func _set_state(s: StringName) -> void:
	if s != state:
		state = s
		state_changed.emit(s)


func _physics_process(delta: float) -> void:
	var mv := _move_input()
	var jump := _jump_pressed()
	if jump:
		_jump_buffer = 0.15
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_regrab_lock = maxf(0.0, _regrab_lock - delta)
	match state:
		&"mantle":
			_do_mantle(delta)
		&"hang":
			_do_hang(mv)
		&"climb":
			_do_climb(mv, delta)
		_:
			_do_move(mv, delta)
	_animate(mv)


func _do_move(mv: Vector2, delta: float) -> void:
	attack_lock = maxf(0.0, attack_lock - delta)
	if attack_lock > 0.0:
		mv = Vector2.ZERO
	var want := Vector3(mv.x, 0, mv.y) * (RUN if _run_held() else WALK)
	var hv := Vector3(velocity.x, 0, velocity.z).move_toward(want, (10.0 if attack_lock > 0.0 else ACCEL) * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		_coyote = 0.12
		_set_state(&"ground")
	else:
		_coyote = maxf(0.0, _coyote - delta)
		velocity.y -= GRAVITY * delta
		_set_state(&"air")
	if _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = JUMP_V
		_jump_buffer = 0.0
		_coyote = 0.0
		_set_state(&"air")
	if mv.length() > 0.1:
		facing = dir8(mv)
	move_and_slide()
	if attack_lock > 0.0:
		return
	# pushing into a wall: climb it if it is climbable, or grab its ledge when the top is within reach
	var push := Vector3(mv.x, 0, mv.y)
	if push.length() > 0.5 and _regrab_lock <= 0.0:
		var hit := _wall_ahead(push.normalized(), body_h * 0.45)
		if not hit.is_empty():
			_push_t += delta
			var top := _ledge_top(hit)
			var feet := global_position.y
			if hit["grab"] and top > -INF and top - feet <= reach and top - feet > 0.55 and (state == &"air" or top - feet > 1.2):
				_start_hang(hit, top)
				return
			if hit["climb"] and (_push_t > 0.12 or state == &"air"):
				_start_climb(hit)
				return
		else:
			_push_t = 0.0
	else:
		_push_t = 0.0


## The first solid in `dir` at waist height: {pos, normal, climb} or {}.
func _wall_ahead(dir: Vector3, y: float, length := 0.75) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, y, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * length)
	q.exclude = [get_rid()]
	var r := space.intersect_ray(q)
	if r.is_empty():
		return {}
	var n: Vector3 = r["normal"]
	if absf(n.y) > 0.5:
		return {}
	var col: Object = r["collider"]
	var nd := col as Node
	return {"pos": r["position"], "normal": Vector3(n.x, 0, n.z).normalized(),
		"climb": nd != null and nd.is_in_group(&"climbable"), "grab": nd != null and nd.is_in_group(&"grabbable")}


## Height of the top of the wall at `hit`, or -INF when it is taller than we can see.
func _ledge_top(hit: Dictionary) -> float:
	var space := get_world_3d().direct_space_state
	var p: Vector3 = hit["pos"] - (hit["normal"] as Vector3) * 0.3
	var from := Vector3(p.x, global_position.y + reach + 0.6, p.z)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (reach + 0.6))
	q.exclude = [get_rid()]
	var r := space.intersect_ray(q)
	if r.is_empty() or (r["normal"] as Vector3).y < 0.7:
		return -INF
	return (r["position"] as Vector3).y


func _start_hang(hit: Dictionary, top: float) -> void:
	climb_normal = hit["normal"]
	velocity = Vector3.ZERO
	var wall: Vector3 = hit["pos"]
	global_position = Vector3(wall.x, top - hang_drop, wall.z) + climb_normal * 0.36
	facing = dir8(Vector2(-climb_normal.x, -climb_normal.z))
	_set_state(&"hang")


func _do_hang(mv: Vector2) -> void:
	velocity = Vector3.ZERO
	var into := -Vector2(climb_normal.x, climb_normal.z)
	if _jump_buffer > 0.0 or mv.dot(into) > 0.6:
		_jump_buffer = 0.0
		_begin_mantle()
	elif mv.dot(into) < -0.6:
		_drop_off()


func _start_climb(hit: Dictionary) -> void:
	climb_normal = hit["normal"]
	velocity = Vector3.ZERO
	var wall: Vector3 = hit["pos"]
	global_position = Vector3(wall.x, global_position.y + 0.05, wall.z) + climb_normal * 0.36
	facing = "n" if climb_normal.z > 0.5 else (dir8(Vector2(-climb_normal.x, -climb_normal.z)))
	_set_state(&"climb")


func _do_climb(mv: Vector2, _delta: float) -> void:
	var into := -Vector2(climb_normal.x, climb_normal.z)
	var side := Vector2(-into.y, into.x)
	var up := mv.dot(into)
	var across := mv.dot(side)
	velocity = Vector3.UP * up * CLIMB_SPEED + Vector3(side.x, 0, side.y) * across * CLIMB_SPEED * 0.8
	if _jump_buffer > 0.0:
		_jump_buffer = 0.0
		# leap off backwards
		velocity = climb_normal * 4.0 + Vector3.UP * JUMP_V * 0.7
		_regrab_lock = 0.35
		_set_state(&"air")
		return
	move_and_slide()
	var dir3 := Vector3(into.x, 0, into.y)
	# still on the wall? hands at the top: mantle over
	var chest := _wall_ahead(dir3, body_h * 0.65, 0.7)
	var hands := _wall_ahead(dir3, body_h * 1.05, 0.7)
	if chest.is_empty() and hands.is_empty():
		_drop_off()
		return
	if hands.is_empty() and up > 0.1:
		_begin_mantle()
		return
	if is_on_floor() and up < -0.1:
		_set_state(&"ground")


func _begin_mantle() -> void:
	var dir3 := -climb_normal
	var hit := _wall_ahead(dir3, body_h * 0.45, 0.9)
	var top := _ledge_top(hit) if not hit.is_empty() else global_position.y + 2.0
	if top == -INF:
		top = global_position.y + 2.0
	_mantle_from = global_position
	_mantle_to = Vector3(global_position.x, top + 0.05, global_position.z) + dir3 * 0.75
	_mantle_t = 0.0
	velocity = Vector3.ZERO
	_set_state(&"mantle")


func _do_mantle(delta: float) -> void:
	_mantle_t += delta / MANTLE_TIME
	var t := clampf(_mantle_t, 0.0, 1.0)
	# up first, then over the lip
	var up := clampf(t * 1.6, 0.0, 1.0)
	var over := clampf((t - 0.45) / 0.55, 0.0, 1.0)
	var p := _mantle_from
	p.y = lerpf(_mantle_from.y, _mantle_to.y, ease(up, 0.6))
	p.x = lerpf(_mantle_from.x, _mantle_to.x, over)
	p.z = lerpf(_mantle_from.z, _mantle_to.z, over)
	global_position = p
	if t >= 1.0:
		velocity = Vector3.ZERO
		_set_state(&"ground")


func _drop_off() -> void:
	velocity = climb_normal * 1.5
	_regrab_lock = 0.4
	_set_state(&"air")


## Holds a pose from the sheet (getting hit, victory) when it has one, without touching how the hero moves.
func pose(base: String, t: float) -> void:
	if sprite and attack_lock <= 0.0 and sprite.has_anim(base):
		pose_lock = t
		sprite.playing = true
		sprite.play(base, facing, true)


func _animate(mv: Vector2) -> void:
	if sprite == null or attack_lock > 0.0:
		pose_lock = 0.0
		return
	if pose_lock > 0.0:
		pose_lock -= get_physics_process_delta_time()
		if mv.length() < 0.2 or sprite.anim.begins_with("hurt"):
			return
		pose_lock = 0.0
	var anims: Dictionary = sprite.sheet.get("anims", {})
	var has_air := anims.has("jump_s")
	match state:
		&"climb":
			sprite.play("climb" if anims.has("climb_n") else "walk", "n")
			sprite.playing = velocity.length() > 0.2
		&"hang":
			if anims.has("hang_n"):
				sprite.play("hang", "n")
			else:
				sprite.play("walk", "n")
				sprite.hold(1)
		&"mantle":
			sprite.play("climb" if anims.has("climb_n") else "walk", "n")
			sprite.playing = true
		&"air":
			if has_air:
				sprite.playing = true
				sprite.play("jump" if velocity.y > 0.0 else "fall", facing)
			else:
				sprite.play("walk", facing)
				sprite.playing = false
				sprite.hold(2 if velocity.y > 0.0 else 5)
		_:
			sprite.playing = true
			var hs := Vector2(velocity.x, velocity.z).length()
			if hs > WALK + 0.6:
				sprite.play("run", facing)
			elif hs > 0.4 or mv.length() > 0.2:
				sprite.play("walk", facing)
			else:
				sprite.play("idle", facing)


static func dir8(v: Vector2) -> String:
	if v.length() < 0.01:
		return "s"
	var a := fposmod(rad_to_deg(atan2(v.y, v.x)), 360.0)  # 0 = east, 90 = south (z down the screen)
	var names := ["e", "se", "s", "sw", "w", "nw", "n", "ne"]
	return names[int(round(a / 45.0)) % 8]
