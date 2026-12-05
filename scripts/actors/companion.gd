class_name Companion
extends Node2D
## A party Popple following the hero's path (trail line, ported from game-v3) and attacking on F.
## Fox kit breathes fire, Froggle spits water.

enum State { FOLLOW, GO, ATTACK }

@export var species_id: StringName = &"foxkit"
@export var trail_distance := 40.0

var popple: Popple
var trail: Trail  ## shared path the hero leaves behind
var state := State.FOLLOW
var target: Node2D
var hface := 1
var _sprite: AnimatedSprite2D
var _goal := Vector2.ZERO
var _delay := 0.0
var _t := 0.0
var _fired := false
var _side := 1
var _last_dir := "s"
var _move_base := "walk"
var _attack_len := 0.5


func _ready() -> void:
	add_to_group(&"party")
	var shadow := Polygon2D.new()
	shadow.polygon = Hero._ellipse(6 if species_id == &"foxkit" else 4, 2)
	shadow.color = Color(0.1, 0.05, 0.16, 0.3)
	add_child(shadow)
	_sprite = AnimatedSprite2D.new()
	add_child(_sprite)
	if popple != null:  # v0.6 systems: own sheet, or the stand-in (scale, tint, one trait)
		var look_mat := ShaderMaterial.new()
		look_mat.shader = preload("res://assets/shaders/flash.gdshader")
		_sprite.material = look_mat
		PoppleLook.dress(_sprite, popple.species, look_mat)
	else:
		SheetLoader.apply_to(_sprite, "res://assets/sprites/v6/foxkit.png")
	_move_base = SheetLoader.move_base(_sprite.sprite_frames)
	FX.carry_light(self, 0.4, 0.45, -6)
	SheetLoader.play_dir(_sprite, ["idle"], "s")


func is_fox() -> bool:
	return species_id == &"foxkit"


## Returns false if the Popple refused (low bond, SYSTEMS.md 6) or is busy.
func command_attack(tgt: Node2D, side: int, delay: float) -> bool:
	if state != State.FOLLOW or tgt == null:
		return false
	if popple != null and Game.no_refuse_t <= 0.0 and Game.rng.randf() < Contract.refuse_chance(popple.bond):
		_refuse()
		return false
	target = tgt
	_side = side
	_delay = delay
	state = State.GO
	_t = 0.0
	return true


func _work_speed() -> float:
	return Contract.work_speed(popple.bond) if popple != null else 1.0


func _refuse() -> void:
	var l := Label.new()
	l.text = "..."
	l.add_theme_font_override("font", UITheme.font())
	l.add_theme_font_size_override("font_size", 9)
	l.position = Vector2(-6, -(popple.species.height_px if popple else 16) - 14)
	add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(1.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.3)
	tw.tween_callback(l.queue_free)


## Banner Shout: a gold flash.
func buff_flash() -> void:
	var tw := create_tween()
	tw.tween_property(_sprite, "modulate", Color(1.8, 1.5, 0.9), 0.08)
	tw.tween_property(_sprite, "modulate", Color.WHITE, 0.35)


func _physics_process(delta: float) -> void:
	match state:
		State.FOLLOW:
			_follow(delta)
		State.GO:
			_go(delta)
		State.ATTACK:
			_attack(delta)


func _follow(delta: float) -> void:
	if trail == null:
		return
	var tp := trail.point_at(trail_distance)
	var d := global_position.distance_to(tp)
	var sp := 200.0 if d > 60.0 else (minf(165.0, d * 6.0 + 20.0) if d > 3.0 else 0.0)
	var before := global_position
	if sp > 0.0:
		global_position = global_position.move_toward(tp, sp * delta)
	_animate_move(global_position - before, delta)


func _go(delta: float) -> void:
	if _delay > 0.0:
		_delay -= delta
		return
	if not is_instance_valid(target):
		state = State.FOLLOW
		return
	var dist := 34.0 if is_fox() else 26.0
	_goal = target.global_position + Vector2(_side * dist, 4.0 if is_fox() else -2.0)
	var before := global_position
	global_position = global_position.move_toward(_goal, 140.0 * _work_speed() * delta)
	_animate_move(global_position - before, delta)
	if global_position.distance_to(_goal) < 2.0:
		state = State.ATTACK
		_t = 0.0
		_fired = false
		hface = -1 if target.global_position.x < global_position.x else 1
		SheetLoader.play_dir(_sprite, ["attack", "fire-breath", "cheer-spit"], "e" if hface > 0 else "w", true)
		var sf := _sprite.sprite_frames
		_attack_len = sf.get_frame_count(_sprite.animation) / maxf(1.0, sf.get_animation_speed(_sprite.animation))


func _attack(delta: float) -> void:
	_t += delta
	_sprite.speed_scale = _work_speed()
	if _t >= _attack_len * 0.45 / _work_speed() and not _fired:
		_fired = true
		if is_instance_valid(target):
			var pr := Projectile.new()
			var mv: MoveData = popple.species.combat_skill if popple != null else HeroClass.move("swordsman", "attack")
			var st := popple.stats() if popple != null else Stats.new()
			var lvl := popple.level if popple != null else 5
			pr.setup_arc("fire" if mv.element == Elements.Type.FIRE else "water", global_position + Vector2(hface * (11 if is_fox() else 6), 0),
				12.0 if is_fox() else 8.0, target, mv, st, lvl)
			pr.mult = Game.popple_attack_mult(popple)  # Banner Shout / Rally Cry, Rain Dance (1.0 when none)
			pr.popple = popple
			Game.evo_skill_used(popple)  # v0.6 systems: evolution trigger (skill uses)
			(FX.overlay if is_instance_valid(FX.overlay) else get_parent()).add_child(pr)
	if _t >= _attack_len / _work_speed() + 0.15:
		state = State.FOLLOW
		_sprite.speed_scale = 1.0


func _animate_move(step: Vector2, delta: float) -> void:
	var v := step / maxf(delta, 0.0001)
	if v.length() > 6.0:
		_last_dir = SheetLoader.dir8(v)
		SheetLoader.play_dir(_sprite, [_move_base], _last_dir)
		_sprite.speed_scale = clampf(v.length() / 70.0, 0.8, 1.8)
	else:
		_sprite.speed_scale = 1.0
		SheetLoader.play_dir(_sprite, ["idle"], _last_dir)
