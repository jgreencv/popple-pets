class_name Hero
extends CharacterBody2D
## The player. 8-direction movement on the 3/4 plane, run (Shift), dodge roll (K), attack (J) in all 8 directions,
## three skills (Q / E / F) from data (SkillData, equipped in the Popple Scroll).
## Boy slashes, girl casts an orb. Sprites: v4 sheets at 44 px with 8-direction attack rows (no runtime scaling).

signal attacked(kind: String)

const WALK_SPEED := 75.0
const RUN_SPEED := 158.0  ## v0.2: +32% (Jerome: "I wish the running was a little bit faster"); walk unchanged
const ACCEL := 2200.0  ## px/s^2: full run speed in ~0.07 s
const RUN_ANIM_SCALE := 1.25  ## run cycle plays faster to match the higher speed
const DEPTH_SCALE := 0.85  ## vertical speed on the foreshortened ground plane
const DODGE_DIST := 34.0  ## scaled with the 44 px hero (Phaser v4.1 FEEL)
const DODGE_MOVE_TIME := 0.26
const DODGE_IFRAMES := Vector2(0.03, 0.24)
const DODGE_COOLDOWN := 0.5
const RUN_FALLBACK_SPEED_SCALE := 1.7
## Slash hitbox: an ellipse centred SLASH_REACH px out along the facing direction, measured at the enemy's feet.
const SLASH_REACH := 18.0
const SLASH_RX := 24.0
const SLASH_RY := 17.0
const ORB_HEIGHT := 20.0

@export var hero_id: String = "boy"

var facing := Vector2.DOWN
var hface := 1
var input_dir := Vector2.ZERO
var running := false
var max_hp := 60
var hp := 60
var stats: Stats
var attack_move: MoveData
var touch_vector := Vector2.ZERO  ## set by the touch overlay
var input_locked := false  ## menus / contract readout
var skill_cd: Array[float] = [0.0, 0.0, 0.0]

var _sprite: AnimatedSprite2D
var _mat: ShaderMaterial
var _state := "move"  ## move | dodge | attack | hurt | dash | guard | cast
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
var _skill: SkillData
var _dash_dir := Vector2.ZERO
var _guard_fx: SkillFX
var _cast_done := false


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
	shadow.polygon = _ellipse(8, 3)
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
	max_hp = stats.hp
	hp = max_hp if Game.hero_hp < 0 else clampi(Game.hero_hp, 1, max_hp)
	_idle()


## Level changed (level-up): refresh stats and fill HP.
func refresh_stats() -> void:
	stats = HeroClass.base_stats(HeroClass.for_hero(hero_id)).at_level(Game.hero_level)
	max_hp = stats.hp
	hp = max_hp


func refresh_stats_if_needed() -> void:
	var cls := HeroClass.for_hero(hero_id)
	if HeroClass.base_stats(cls).at_level(Game.hero_level).hp != max_hp:
		refresh_stats()


static func _ellipse(rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func is_guarding() -> bool:
	return _state == "guard"


func is_invulnerable() -> bool:
	if _state == "guard" or _iframes > 0.0:
		return true
	return _state == "dodge" and _state_t >= DODGE_IFRAMES.x and _state_t <= DODGE_IFRAMES.y


func read_input() -> Vector2:
	if input_locked:
		return Vector2.ZERO
	var v := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if touch_vector.length() > 0.15:
		v = touch_vector.limit_length(1.0)
	return v


func _physics_process(delta: float) -> void:
	_dodge_cd = maxf(0.0, _dodge_cd - delta)
	_iframes = maxf(0.0, _iframes - delta)
	for i in 3:
		skill_cd[i] = maxf(0.0, skill_cd[i] - delta)
	_flash = maxf(0.0, _flash - delta * 7.0)
	_mat.set_shader_parameter(&"flash", _flash)
	_sprite.modulate.a = 0.55 if (_iframes > 0.0 and int(_iframes * 20.0) % 2 == 0) else 1.0
	input_dir = read_input()
	# touch: a full push on the stick runs
	running = (Input.is_action_pressed(&"run") or touch_vector.length() > 0.92) and not input_locked
	_state_t += delta
	match _state:
		"move":
			if input_locked:
				_move()
			elif Input.is_action_just_pressed(&"dodge") and _dodge_cd <= 0.0:
				_start_dodge()
			elif Input.is_action_just_pressed(&"attack"):
				_start_attack()
			elif Input.is_action_just_pressed(&"skill_1"):
				cast_skill(0)
			elif Input.is_action_just_pressed(&"skill_2"):
				cast_skill(1)
			elif Input.is_action_just_pressed(&"skill_3"):
				cast_skill(2)
			else:
				_move()
		"dodge":
			_update_dodge(delta)
		"attack":
			_update_attack()
			# dodge-cancel the recovery to keep it snappy
			if Input.is_action_just_pressed(&"dodge") and _dodge_cd <= 0.0 and _state_t > 0.18:
				_start_dodge()
		"hurt":
			velocity = _knock
			_knock = _knock.move_toward(Vector2.ZERO, 600.0 * delta)
			move_and_slide()
			if _state_t > 0.18:
				_state = "move"
		"dash":
			_update_dash(delta)
		"guard":
			velocity = Vector2.ZERO
			if _state_t >= _skill.duration:
				_end_guard()
		"cast":
			velocity = Vector2.ZERO
			_update_cast()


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
	var dt := get_physics_process_delta_time()
	if v.length() > 0.05:
		facing = v.normalized()
		if absf(v.x) > 0.1:
			hface = -1 if v.x < 0 else 1
		var target := Vector2(v.x, v.y * DEPTH_SCALE) * (RUN_SPEED if running else WALK_SPEED)
		velocity = velocity.move_toward(target, ACCEL * dt)
		if running and not _was_running:
			_run_dust_t = 0.0
		_run_dust_t -= dt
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
		velocity = velocity.move_toward(Vector2.ZERO, ACCEL * 1.5 * dt)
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
		var k := 1.6 - 1.2 * (_state_t / DODGE_MOVE_TIME)
		velocity = Vector2(_dodge_dir.x, _dodge_dir.y * DEPTH_SCALE) * (DODGE_DIST / DODGE_MOVE_TIME) * k
	else:
		velocity = Vector2.ZERO
	move_and_slide()
	_ghost_t -= delta
	if _ghost_t <= 0.0 and _state_t < DODGE_MOVE_TIME:
		_ghost_t = 0.05
		FX.afterimage(get_parent(), _sprite, global_position)
	if not _sprite.is_playing() or _state_t >= 0.42:
		_state = "move"
		_sprite.speed_scale = 1.0
		FX.dust_puff(get_parent(), global_position)


# ---------- basic attack (8 directions) ----------

## The 8-way unit vector the hero is facing (snapped, so diagonals hit diagonally).
func facing8() -> Vector2:
	var names := ["e", "se", "s", "sw", "w", "nw", "n", "ne"]
	return Vector2.RIGHT.rotated(names.find(_dir()) * PI / 4.0)


func _start_attack() -> void:
	_state = "attack"
	_state_t = 0.0
	_hit_done.clear()
	_orb_spawned = false
	velocity = Vector2.ZERO
	if input_dir.length() > 0.2:
		facing = input_dir.normalized()
	if absf(facing.x) > 0.1:
		hface = -1 if facing.x < 0 else 1
	_sprite.speed_scale = 1.0
	SheetLoader.play_dir(_sprite, ["attack"], _dir(), true)
	if hero_id == "boy":
		var d := facing8()
		SkillFX.spawn(get_parent(), "crescent", global_position + Vector2(d.x * 10.0, d.y * 8.0 - 18.0),
			{"dir": d, "life": 0.22, "r0": 12.0, "r1": 20.0, "color": Color("ffe2a8")})
	attacked.emit("slash" if hero_id == "boy" else "orb")


func _update_attack() -> void:
	var sf := _sprite.sprite_frames
	var fps := sf.get_animation_speed(_sprite.animation)
	var count := sf.get_frame_count(_sprite.animation)
	var fi := int(_state_t * fps)
	if hero_id == "boy" and fi >= 2 and fi <= 3:
		var d := facing8()
		hit_area(global_position + Vector2(d.x, d.y * DEPTH_SCALE) * SLASH_REACH, SLASH_RX, SLASH_RY, attack_move, "slash")
	if hero_id == "girl" and fi >= 3 and not _orb_spawned:
		_orb_spawned = true
		var d := facing8()
		var orb := Projectile.new()
		orb.setup_orb(global_position + Vector2(d.x * 12.0, d.y * 6.0), d, ORB_HEIGHT, attack_move, stats, Game.hero_level)
		(FX.overlay if is_instance_valid(FX.overlay) else get_parent()).add_child(orb)
	if fi >= count:
		_state = "move"
		_idle()


## Hits every enemy whose feet are inside the ellipse (cx, rx, ry), once per swing. Returns how many were hit.
func hit_area(center: Vector2, rx: float, ry: float, mv: MoveData, kind: String, mult: float = 1.0) -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Node2D
		if _hit_done.has(en) or not en.has_method("receive_attack"):
			continue
		var d := en.global_position - center
		if (d.x * d.x) / (rx * rx) + (d.y * d.y) / (ry * ry) <= 1.0:
			_hit_done[en] = true
			en.receive_attack(mv, stats, Game.hero_level, global_position, kind, mult)
			n += 1
	return n


# ---------- skills (Q / E / F) ----------

func cast_skill(slot: int) -> void:
	var sd := Game.skill(slot)
	if sd == null or _state != "move" or input_locked:
		return
	if skill_cd[slot] > 0.0:
		return
	if input_dir.length() > 0.2:
		facing = input_dir.normalized()
		if absf(facing.x) > 0.1:
			hface = -1 if facing.x < 0 else 1
	var ok := true
	match sd.kind:
		"dash_slash":
			_start_dash(sd)
		"guard":
			_start_guard(sd)
		"shout":
			_shout(sd)
		"ember_orb", "bolt":
			_start_cast(sd)
		"blink":
			ok = _blink(sd)
		"bind":
			ok = _bind(sd)
		"spin_slash":
			_spin(sd)
	if ok:
		skill_cd[slot] = sd.cooldown
		Events.skill_used.emit(slot, sd.cooldown)


func _skill_move(sd: SkillData) -> MoveData:
	return sd.to_move()


func _start_dash(sd: SkillData) -> void:
	_skill = sd
	_state = "dash"
	_state_t = 0.0
	_hit_done.clear()
	_dash_dir = facing8()
	_ghost_t = 0.0
	SheetLoader.play_dir(_sprite, ["attack"], _dir(), true)
	_sprite.speed_scale = 1.6
	FX.dust_puff(get_parent(), global_position)


func _update_dash(delta: float) -> void:
	var sd := _skill
	if _state_t < sd.duration:
		velocity = Vector2(_dash_dir.x, _dash_dir.y * DEPTH_SCALE) * (sd.range_px / sd.duration)
	else:
		velocity = Vector2.ZERO
	move_and_slide()
	hit_area(global_position + Vector2(_dash_dir.x, _dash_dir.y * DEPTH_SCALE) * 10.0, 22.0, 16.0, _skill_move(sd), "slash")
	_ghost_t -= delta
	if _ghost_t <= 0.0 and _state_t < sd.duration:
		_ghost_t = 0.03
		FX.afterimage(get_parent(), _sprite, global_position)
	if _state_t >= sd.duration and _state_t - delta < sd.duration:
		SkillFX.spawn(get_parent(), "crescent", global_position + Vector2(_dash_dir.x * 12.0, _dash_dir.y * 8.0 - 20.0),
			{"dir": _dash_dir.rotated(-0.5), "life": 0.3, "r0": 14.0, "r1": 26.0, "color": sd.icon_color})
		FX.dust_puff(get_parent(), global_position)
	if _state_t >= sd.duration + 0.16:
		_state = "move"
		_sprite.speed_scale = 1.0
		_idle()


func _start_guard(sd: SkillData) -> void:
	_skill = sd
	_state = "guard"
	_state_t = 0.0
	_idle()
	_mat.set_shader_parameter(&"flash", 0.3)
	_guard_fx = SkillFX.spawn(get_parent(), "guard", global_position, {"life": sd.duration, "r1": 15.0, "color": sd.icon_color, "follow": self})


func _end_guard() -> void:
	_state = "move"
	_idle()


## Called by attackers while the guard is up: block it and counter with a tide slash around the hero.
func guard_counter(from: Vector2) -> void:
	var sd := _skill
	_state = "move"
	if is_instance_valid(_guard_fx):
		_guard_fx.queue_free()
	_iframes = 0.35
	facing = (from - global_position).normalized()
	SheetLoader.play_dir(_sprite, ["attack"], _dir(), true)
	_hit_done.clear()
	hit_area(global_position, sd.range_px, sd.range_px * 0.7, _skill_move(sd), "water", 1.0)
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.4, "r0": 6.0, "r1": sd.range_px, "color": sd.icon_color})
	SkillFX.spawn(get_parent(), "crescent", global_position + Vector2(facing.x * 10.0, facing.y * 8.0 - 18.0),
		{"dir": facing, "life": 0.25, "r0": 14.0, "r1": 24.0, "color": Color("bfe6ff")})
	FX.hit_sparks(get_parent(), global_position + Vector2(0, -22), "water")
	Events.toast.emit("Tide Guard: counter!")
	_state = "attack"
	_state_t = 0.25


func _shout(sd: SkillData) -> void:
	Game.pet_buff = sd.amount
	Game.pet_buff_t = sd.duration
	SkillFX.spawn(get_parent(), "banner", global_position, {"life": 1.0, "color": sd.icon_color, "follow": self})
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.5, "r0": 8.0, "r1": 70.0, "color": sd.icon_color})
	for c in get_tree().get_nodes_in_group(&"party"):
		if c.has_method("buff_flash"):
			c.buff_flash()
	Events.toast.emit("Banner Shout! Popples hit harder for %d s" % int(sd.duration))


func _start_cast(sd: SkillData) -> void:
	_skill = sd
	_state = "cast"
	_state_t = 0.0
	_cast_done = false
	SheetLoader.play_dir(_sprite, ["attack"], _dir(), true)
	_sprite.speed_scale = 1.4


func _update_cast() -> void:
	var sd := _skill
	if not _cast_done and _state_t >= 0.16:
		_cast_done = true
		var d := facing8()
		var p := Projectile.new()
		if sd.kind == "ember_orb":
			var target := nearest_enemy(sd.range_px + 20.0, d)
			var land: Vector2 = target.global_position if target else global_position + Vector2(d.x, d.y * DEPTH_SCALE) * sd.range_px
			p.setup_ember(global_position + Vector2(d.x * 10.0, d.y * 6.0), ORB_HEIGHT, land, sd.amount, sd.to_move(), stats, Game.hero_level)
		else:
			p.setup_bolt(global_position + Vector2(d.x * 10.0, d.y * 6.0), d, ORB_HEIGHT, sd.to_move(), stats, Game.hero_level)
		(FX.overlay if is_instance_valid(FX.overlay) else get_parent()).add_child(p)
	if _state_t >= 0.36:
		_state = "move"
		_sprite.speed_scale = 1.0
		_idle()


func _blink(sd: SkillData) -> bool:
	var d := (input_dir if input_dir.length() > 0.2 else facing).normalized()
	var step := Vector2(d.x, d.y * DEPTH_SCALE)
	var start := global_position
	var travelled := 0.0
	# walk the line in small steps so the blink never passes through walls
	while travelled < sd.amount:
		var s := minf(4.0, sd.amount - travelled)
		if test_move(global_transform, step * s):
			break
		global_position += step * s
		travelled += s
	if travelled < 4.0:
		return false
	for i in 4:
		SkillFX.spawn(get_parent(), "mist", start.lerp(global_position, i / 3.0), {"life": 0.5 + i * 0.08, "color": sd.icon_color})
	FX.afterimage(get_parent(), _sprite, start)
	_iframes = sd.duration
	_flash = 0.6
	return true


func _bind(sd: SkillData) -> bool:
	var target := nearest_enemy(sd.range_px, facing8())
	if target == null:
		Events.toast.emit("No wild Popple in reach")
		return false
	SkillFX.spawn(get_parent(), "ink_chain", global_position + Vector2(0, -22), {"life": 0.45, "color": sd.icon_color,
		"to": target.global_position + Vector2(0, -6) - (global_position + Vector2(0, -22)), "add": false})
	if target.has_method("root"):
		target.root(sd.duration)
	target.receive_attack(sd.to_move(), stats, Game.hero_level, global_position, "ink")
	return true


func _spin(sd: SkillData) -> void:
	_state = "attack"
	_state_t = 0.0
	_hit_done.clear()
	SheetLoader.play_dir(_sprite, ["attack"], _dir(), true)
	hit_area(global_position, sd.range_px, sd.range_px * 0.7, sd.to_move(), "slash")
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.35, "r0": 10.0, "r1": sd.range_px + 4.0, "color": sd.icon_color})
	for i in 4:
		var d := Vector2.RIGHT.rotated(i * PI / 2.0)
		SkillFX.spawn(get_parent(), "crescent", global_position + Vector2(0, -16), {"dir": d, "life": 0.25, "r0": 16.0, "r1": 26.0, "color": sd.icon_color})


## The nearest enemy within `reach`, preferring ones roughly in front (within ~70 degrees of `dir`).
func nearest_enemy(reach: float, dir: Vector2 = Vector2.ZERO) -> Node2D:
	var best: Node2D = null
	var bd := 1e9
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Node2D
		var v := en.global_position - global_position
		var d := v.length()
		if d > reach:
			continue
		var score := d
		if dir != Vector2.ZERO and v.normalized().dot(dir) < 0.35:
			score += 200.0
		if score < bd:
			bd = score
			best = en
	return best


# ---------- damage ----------

func hurt(amount: int, from: Vector2) -> void:
	if _state == "guard":
		guard_counter(from)
		return
	if is_invulnerable():
		return
	hp = maxi(1, hp - amount)  # cozy rule: wild fights never knock the hero out
	_iframes = 0.8
	_flash = 1.0
	_knock = (global_position - from).normalized() * 160.0
	_state = "hurt"
	_state_t = 0.0
	FX.damage_number(get_parent(), global_position + Vector2(0, -46), amount, Color("ff9a8a"))
	Events.player_hurt.emit(amount)


func _process(delta: float) -> void:
	_regen_t += delta
	if _regen_t >= 0.5:
		_regen_t = 0.0
		if hp < max_hp and _iframes <= 0.0:
			hp += 1
