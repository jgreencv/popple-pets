class_name HollowGrunt
extends CharacterBody2D
## v0.6 live combat: a Hollow foot soldier (Hollow Accord), the first human field enemy. Group "enemies" (not
## "wilds": no Light Contract). Same receive_attack signature as WildPopple, plus push / root / slow / mark.
## Attacks are always telegraphed on the ground: Cleave (fan, 0.45 s wind-up) up close, Bind Shot (line, 0.7 s
## wind-up, a slow bolt along the line) at range. Poise: staggers on every 2nd hit or on any heavy hit.
## Defeat: poof, XP, Events.enemy_defeated. Look: stand-in = a hero sheet recoloured dark; the sheet path is data
## (data/combat_feel.json grunt.sheets), so the design team can swap it.

enum S { PATROL, CHASE, WINDUP, ACTIVE, RECOVER }

signal defeated_by_party(g: HollowGrunt)

var level := 5
var hp := 30
var max_hp := 30
var stats: Stats
var state := S.PATROL
var attack := ""  ## "cleave" / "bind"
var home := Vector2.ZERO
var defeated := false
var hits_taken := 0
var stagger_count := 0  ## tests
var mark_t := 0.0
var mark_mult := 1.0
var _t := 0.0
var _cd := 0.8
var _bind_cd := 1.2
var _aim := Vector2.RIGHT
var _origin := Vector2.ZERO
var _dims: Dictionary = {}
var _tg: Telegraph
var _hit_done := false
var _shot: Node2D
var _shot_d := 0.0
var _root_t := 0.0
var _slow_t := 0.0
var _knock := Vector2.ZERO
var _think := 0.0
var _wander_to := Vector2.ZERO
var _dir := "s"
var _flash := 0.0
var _bar_show := 0.0
var _sprite: AnimatedSprite2D
var _mat: ShaderMaterial
var _hp_bar: Node2D
var _react := CombatFeel.React.new()
var _rest_scale := Vector2.ONE
var _cfg: Dictionary = {}
var _height := 44.0


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"hollows")
	collision_layer = 8
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	_cfg = CombatFeel.section("grunt")
	home = global_position
	_wander_to = home
	level = int(_cfg.get("level", level))
	var st: Array = _cfg.get("stats", [70, 46, 36, 30, 40])
	stats = Stats.make(int(st[0]), int(st[1]), int(st[2]), int(st[3]), int(st[4]))
	max_hp = maxi(10, int(stats.hp * CombatFeel.num(_cfg, "field_hp_mult", 0.6)))
	hp = max_hp
	var shape := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(10, 6)
	shape.shape = r
	shape.position = Vector2(0, -3)
	add_child(shape)
	var shadow := Polygon2D.new()
	shadow.polygon = Hero._ellipse(8, 3)
	shadow.color = Color(0.1, 0.05, 0.16, 0.4)
	add_child(shadow)
	_sprite = AnimatedSprite2D.new()
	add_child(_sprite)
	var sheets: Array = _cfg.get("sheets", ["res://assets/sprites/v5/boy.png", "res://assets/sprites/v5/boy-action.png"])
	var sd := SheetLoader.apply_to(_sprite, sheets)
	var k := CombatFeel.num(_cfg, "scale", 0.5)  # v5 hero sheets draw at 0.5 (native pixels), like the hero
	_sprite.scale = Vector2(k, k)
	_rest_scale = _sprite.scale
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/shaders/flash.gdshader")
	_mat.set_shader_parameter(&"recolor", CombatFeel.num(_cfg, "recolor", 0.9))
	_mat.set_shader_parameter(&"recolor_color", Color(String(_cfg.get("tint", "6a5490"))))
	_sprite.material = _mat
	_height = float((sd.get("meta", {}) as Dictionary).get("target_height", 88)) * k
	SheetLoader.play_dir(_sprite, ["idle"], "s")
	var rr := CombatFeel.section("reactions")
	_react.launch_h = CombatFeel.num(rr, "launch_height", 16.0)
	_react.launch_dur = CombatFeel.num(rr, "launch_time", 0.5)
	_react.tilt_amt = CombatFeel.num(rr, "tilt", 0.28)
	# a cold violet glint where the eyes are: reads as "Hollow" on the dark stand-in
	var eye := Polygon2D.new()
	eye.polygon = PackedVector2Array([Vector2(-3, 0), Vector2(-1, -1), Vector2(1, -1), Vector2(3, 0), Vector2(1, 1), Vector2(-1, 1)])
	eye.color = Color("c9a8ff")
	eye.position = Vector2(0, -_height * 0.82)
	eye.name = "Glint"
	_sprite.add_child(eye)
	eye.visible = false
	_hp_bar = Node2D.new()
	_hp_bar.position = Vector2(0, -_height - 6)
	_hp_bar.z_index = 30
	_hp_bar.draw.connect(_draw_bar)
	add_child(_hp_bar)


func _draw_bar() -> void:
	if _bar_show <= 0.0 or defeated:
		return
	var w := 20.0
	_hp_bar.draw_rect(Rect2(-w / 2 - 1, -1, w + 2, 4), Color("1a1220"))
	_hp_bar.draw_rect(Rect2(-w / 2, 0, w, 2), Color("423d48"))
	_hp_bar.draw_rect(Rect2(-w / 2, 0, w * float(hp) / float(max_hp), 2), Color("e07a8a"))
	# poise pips: one per hit until the next stagger
	var ph := int(_cfg.get("poise_hits", 2))
	for i in ph:
		var on := i < hits_taken % ph
		_hp_bar.draw_rect(Rect2(-w / 2 + i * 4, 3, 3, 1), Color("ffe36a") if on else Color("5a4a60"))


func _cleave() -> Dictionary:
	return CombatFeel.sub("telegraph", "grunt_cleave")


func _bind() -> Dictionary:
	return CombatFeel.sub("telegraph", "grunt_bind_shot")


func _player() -> Hero:
	return get_tree().get_first_node_in_group(&"player") as Hero


func _physics_process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 7.0)
	_mat.set_shader_parameter(&"flash", _flash)
	_bar_show = maxf(0.0, _bar_show - delta)
	_hp_bar.scale = Vector2.ONE * FX.inv_zoom(self)
	_hp_bar.queue_redraw()
	_update_shot(delta)
	if defeated:
		return
	_cd = maxf(0.0, _cd - delta)
	_bind_cd = maxf(0.0, _bind_cd - delta)
	_root_t = maxf(0.0, _root_t - delta)
	_slow_t = maxf(0.0, _slow_t - delta)
	mark_t = maxf(0.0, mark_t - delta)
	var frozen := _react.freeze > 0
	var busy := _react.update(delta, _sprite, _rest_scale)
	if frozen:
		return
	if _knock.length() > 2.0:
		velocity = _knock
		_knock = _knock.move_toward(Vector2.ZERO, CombatFeel.num(CombatFeel.section("reactions"), "knock_decel", 500.0) * delta)
		move_and_slide()
		if state < S.WINDUP or busy:
			return
	if busy:
		velocity = Vector2.ZERO
		return
	if _root_t > 0.0 and state < S.WINDUP:
		velocity = Vector2.ZERO
		return
	var player := _player()
	match state:
		S.PATROL, S.CHASE:
			_move_ai(player, delta)
		S.WINDUP, S.ACTIVE, S.RECOVER:
			_attack_step(player, delta)


func _move_ai(player: Hero, delta: float) -> void:
	var v := Vector2.ZERO
	var to_p := player.global_position - global_position if player else Vector2(9999, 0)
	var dist := to_p.length()
	var sight := CombatFeel.num(_cfg, "sight", 150.0)
	if player and dist < sight and global_position.distance_to(home) < CombatFeel.num(_cfg, "leash", 320.0):
		state = S.CHASE
		var c := _cleave()
		var b := _bind()
		if dist < CombatFeel.num(c, "range", 30.0) and _cd <= 0.0:
			_begin("cleave", to_p)
			return
		if dist >= CombatFeel.num(b, "min_range", 56.0) and dist <= CombatFeel.num(b, "max_range", 140.0) and _bind_cd <= 0.0 and _cd <= 0.0:
			_begin("bind", to_p)
			return
		# close in, but keep a little side offset so two grunts do not stack
		var side := to_p.orthogonal().normalized() * (8.0 if get_instance_id() % 2 == 0 else -8.0)
		v = (to_p + side).normalized() * CombatFeel.num(_cfg, "chase", 58.0) if dist > 20.0 else Vector2.ZERO
	else:
		state = S.PATROL
		_think -= delta
		if _think <= 0.0:
			_think = randf_range(1.4, 2.8)
			_wander_to = home + Vector2(randf_range(-1, 1), randf_range(-0.6, 0.6)) * 50.0
		var d := _wander_to - global_position
		v = d.normalized() * CombatFeel.num(_cfg, "walk", 42.0) if d.length() > 3.0 else Vector2.ZERO
	if _slow_t > 0.0:
		v *= 0.45
	velocity = Vector2(v.x, v.y * 0.85)
	move_and_slide()
	if velocity.length() > 4.0:
		_dir = SheetLoader.dir8(velocity)
		SheetLoader.play_dir(_sprite, ["run" if velocity.length() > 50.0 else "walk"], _dir)
	else:
		SheetLoader.play_dir(_sprite, ["idle"], _dir)


## Starts a wind-up: the ground shape appears now and nothing can hit before the wind-up ends.
func _begin(kind: String, to_p: Vector2) -> void:
	attack = kind
	state = S.WINDUP
	_t = 0.0
	_hit_done = false
	_aim = to_p.normalized() if to_p != Vector2.ZERO else Vector2.RIGHT
	_dir = SheetLoader.dir8(_aim)
	_origin = global_position
	velocity = Vector2.ZERO
	var glint := _sprite.get_node_or_null("Glint") as Node2D
	if glint:
		glint.visible = true
	if kind == "cleave":
		var c := _cleave()
		_dims = {"radius": CombatFeel.num(c, "radius", 38.0), "angle": CombatFeel.num(c, "angle", 110.0)}
		_tg = Telegraph.spawn(get_parent(), "fan", _origin, _aim, _dims, CombatFeel.num(c, "windup", 0.45))
		# anticipation: the first slash frame, held, leaning back
		SheetLoader.play_dir(_sprite, ["slash1", "attack"], _dir, true)
		_sprite.pause()
		_sprite.frame = 0
	else:
		var b := _bind()
		_dims = {"length": CombatFeel.num(b, "length", 150.0), "width": CombatFeel.num(b, "width", 12.0)}
		_tg = Telegraph.spawn(get_parent(), "line", _origin, _aim, _dims, CombatFeel.num(b, "windup", 0.7), Color("b06aff"))
		_tg.hold = CombatFeel.num(b, "length", 150.0) / maxf(1.0, CombatFeel.num(b, "speed", 110.0))
		SheetLoader.play_dir(_sprite, ["slash2", "attack"], _dir, true)
		_sprite.pause()
		_sprite.frame = 0


func _windup_time() -> float:
	return CombatFeel.num(_cleave() if attack == "cleave" else _bind(), "windup", 0.45)


func _attack_step(player: Hero, delta: float) -> void:
	var cfg := _cleave() if attack == "cleave" else _bind()
	var windup := _windup_time()
	var active := CombatFeel.num(cfg, "active", 0.12) if attack == "cleave" else 0.1
	_t += delta
	var ph := CombatFeel.phase(_t, windup, active, CombatFeel.num(cfg, "recovery", 0.6))
	velocity = Vector2.ZERO
	match ph:
		"windup":
			state = S.WINDUP
			var k := CombatFeel.fill(_t, windup)
			# lean back and coil: squash, a tremble in the last third
			_sprite.scale = _rest_scale * Vector2(1.0 + 0.08 * k, 1.0 - 0.08 * k)
			_sprite.position.x = -_aim.x * 2.0 * k + (randf_range(-0.5, 0.5) if k > 0.66 else 0.0)
		"active":
			if state != S.ACTIVE:
				state = S.ACTIVE
				_sprite.scale = _rest_scale * Vector2(0.94, 1.06)
				_sprite.position.x = _aim.x * 3.0
				_sprite.play()
				if _tg:
					_tg.commit()
				if attack == "cleave":
					_strike(player)
				else:
					_fire_shot()
		"recovery":
			state = S.RECOVER
			_sprite.position.x = lerpf(_sprite.position.x, 0.0, minf(1.0, delta * 10.0))
			_sprite.scale = _sprite.scale.lerp(_rest_scale, minf(1.0, delta * 10.0))
			if not _sprite.is_playing():
				SheetLoader.play_dir(_sprite, ["idle"], _dir)
		_:
			_end_attack()


func _end_attack() -> void:
	state = S.CHASE
	_sprite.scale = _rest_scale
	_sprite.position.x = 0.0
	var glint := _sprite.get_node_or_null("Glint") as Node2D
	if glint:
		glint.visible = false
	if attack == "cleave":
		_cd = CombatFeel.num(_cleave(), "cooldown", 1.6)
	else:
		_cd = 0.8
		_bind_cd = CombatFeel.num(_bind(), "cooldown", 3.2)
	if _tg and is_instance_valid(_tg) and attack == "cleave":
		_tg.finish()
	_tg = null


func _damage_vs(player: Hero, power_key: Dictionary) -> int:
	var mv := MoveData.new()
	mv.power = int(CombatFeel.num(power_key, "power", 40))
	mv.element = Elements.Type.NEUTRAL
	return Damage.compute_action(mv, stats, level, player.stats, [Elements.Type.NEUTRAL]).amount


## Cleave lands: only a target whose feet are inside the fan is hit.
func _strike(player: Hero) -> void:
	VFX.slash(get_parent(), "slash1", _origin, _aim, _dir)
	if player == null or _hit_done:
		return
	if CombatFeel.in_shape("fan", _origin, _aim, _dims, player.global_position) and (not player.is_invulnerable() or player.is_guarding()):
		_hit_done = true
		player.hurt(_damage_vs(player, _cleave()), _origin)


## Bind Shot: a slow violet bolt flies along the telegraphed line.
func _fire_shot() -> void:
	_shot_d = 0.0
	_shot = Node2D.new()
	_shot.z_index = 5
	_shot.draw.connect(func() -> void:
		_shot.draw_circle(Vector2(0, -10), 5.0, Color(0.7, 0.45, 1.0, 0.3))
		_shot.draw_circle(Vector2(0, -10), 3.0, Color("c9a8ff"))
		_shot.draw_circle(Vector2(0, -10), 1.5, Color("f4ecff"))
		_shot.draw_circle(Vector2.ZERO, 2.5, Color(0.1, 0.05, 0.16, 0.3)))
	get_parent().add_child(_shot)
	_shot.global_position = _origin
	var lt := get_node_or_null(^"/root/Lighting")  # v0.6: the Bind Shot glows (shadow spell light)
	if lt and lt.has_method(&"spell_light"):
		lt.call(&"spell_light", _shot, &"shadow", {"offset": Vector2(0, -10)})


func _update_shot(delta: float) -> void:
	if _shot == null or not is_instance_valid(_shot):
		return
	var b := _bind()
	_shot_d += CombatFeel.num(b, "speed", 110.0) * delta
	_shot.global_position = _origin + _aim * _shot_d
	var player := _player()
	if player and not _hit_done and _shot.global_position.distance_to(player.global_position) < CombatFeel.num(b, "contact", 7.0) \
			and CombatFeel.in_shape("line", _origin, _aim, _dims, player.global_position) \
			and (not player.is_invulnerable() or player.is_guarding()):
		_hit_done = true
		player.hurt(_damage_vs(player, b), _shot.global_position - _aim * 8.0)
		_end_shot()
		return
	if _shot_d >= CombatFeel.num(b, "length", 150.0):
		_end_shot()


func _end_shot() -> void:
	if is_instance_valid(_shot):
		FX.poof(get_parent(), _shot.global_position + Vector2(0, -10))
		var lt := get_node_or_null(^"/root/Lighting")
		if lt and lt.has_method(&"hit_flash"):
			lt.call(&"hit_flash", _shot.global_position + Vector2(0, -10), &"shadow", 0.8)
		_shot.queue_free()
	_shot = null


func is_attacking() -> bool:
	return state >= S.WINDUP


## Interrupted by a stagger: the attack is lost and its telegraph fades (a shot already flying keeps going).
func _interrupt() -> void:
	if state == S.WINDUP or state == S.ACTIVE:
		if _tg and is_instance_valid(_tg) and not _tg.committed:
			_tg.cancel()
		_tg = null
		_sprite.play()
		state = S.CHASE
		_cd = maxf(_cd, 0.5)
		_sprite.position.x = 0.0
		var glint := _sprite.get_node_or_null("Glint") as Node2D
		if glint:
			glint.visible = false
	elif state == S.RECOVER:
		state = S.CHASE


func receive_attack(move: MoveData, attacker: Stats, attacker_level: int, from: Vector2, kind: String, mult: float = 1.0, src_popple: Popple = null) -> void:
	if defeated:
		return
	if src_popple != null:
		if mark_t > 0.0:
			mult *= mark_mult
		Game.on_popple_hit(src_popple)
	else:
		Game.on_hero_hit()
	var res := Damage.compute_action(move, attacker, attacker_level, stats, [Elements.Type.NEUTRAL], Game.rng)
	var amount := maxi(1, int(round(res.amount * mult)))
	hp = maxi(0, hp - amount)
	_flash = 1.0
	_bar_show = 3.0
	hits_taken += 1
	var ctx := CombatFeel.hero_ctx(get_tree(), src_popple)
	var info := CombatFeel.reaction(ctx, kind, mult)
	var breaks := CombatFeel.poise_breaks(hits_taken, bool(info["heavy"]), int(_cfg.get("poise_hits", 2)))
	var top := global_position + Vector2(0, -_height + 4)
	FX.hit_sparks(get_parent(), top, kind)
	FX.damage_number(get_parent(), top + Vector2(0, -6), amount, Color("ffe36a") if res.crit else Color("fff0b0"), res.crit)
	if breaks:
		stagger_count += 1
		var kdir: Vector2 = ctx.get("dir") if ctx.get("dir") is Vector2 else Vector2.ZERO
		if kdir == Vector2.ZERO:
			kdir = (global_position - from).normalized()
		_knock = kdir.normalized() * CombatFeel.knock_speed(float(info["knock"]), CombatFeel.num(CombatFeel.section("reactions"), "knock_decel", 500.0))
		_react.hit(info, signf(from.x - global_position.x), true)
		_interrupt()
		SheetLoader.play_dir(_sprite, ["hurt"], SheetLoader.dir8(from - global_position), true)
	else:
		# poise holds: a flinch only (freeze frames, a 2 px nudge), the attack goes on
		_react.freeze = int(info["freeze"])
		_knock = (global_position - from).normalized() * CombatFeel.knock_speed(2.0, 500.0)
	CombatFeel.after_hit(self, info, src_popple)
	if hp <= 0:
		_defeat()


func _defeat() -> void:
	defeated = true
	remove_from_group(&"enemies")
	collision_layer = 0
	if _tg and is_instance_valid(_tg):
		_tg.cancel()
	_tg = null
	_react.clear()
	_sprite.rotation = 0.0
	SheetLoader.play_dir(_sprite, ["hurt"], _dir, true)
	Events.enemy_defeated.emit(&"hollow_grunt", global_position)
	var xp := Stats.xp_for_ko(level, bool(_cfg.get("xp_trainer", true)))
	Game.award_hero_xp(int(xp * Progression.HERO_SHARE))
	for p in Game.party.team:
		Game.award_popple_xp(p, xp)
	Events.levelups_ready.emit()
	defeated_by_party.emit(self)
	var tw := create_tween()
	tw.tween_interval(0.25)
	tw.tween_property(_sprite, "modulate", Color(0.6, 0.4, 1.0, 0.0), 0.35)
	tw.tween_callback(func() -> void:
		FX.poof(get_parent(), global_position + Vector2(0, -14))
		queue_free())


func slow(t: float) -> void:
	_slow_t = maxf(_slow_t, t)


func mark(t: float, m: float) -> void:
	mark_t = t
	mark_mult = m
	SkillFX.spawn(get_parent(), "root", global_position, {"life": t, "r1": 10.0, "color": Color("ffe36a"), "follow": self, "add": true, "z": 1})


func push(v: Vector2) -> void:
	if defeated:
		return
	_knock = v * 0.6  # heavier than a Popple


func root(t: float) -> void:
	if defeated:
		return
	_root_t = t
	SkillFX.spawn(get_parent(), "root", global_position, {"life": t, "r1": 10.0, "color": Color("b89cff"), "follow": self, "add": false, "z": 1})


func _exit_tree() -> void:
	if _tg and is_instance_valid(_tg):
		_tg.cancel()
	if is_instance_valid(_shot):
		_shot.queue_free()
