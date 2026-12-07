class_name Companion
extends Node2D
## A party Popple following the hero's path (trail line, ported from game-v3) and attacking on F.
## Fox kit breathes fire, Froggle spits water.
## v0.6 live combat: while enemies are near the hero, followers auto-attack the hero's target every few seconds
## (faster with bond; the L command stays a focused burst with its refuse rule), the nearest free follower adds a
## follow-up on a heavy or launch hit, and followers hop out of an enemy telegraph they stand in.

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
## v0.6 live combat
var auto_attacks := 0  ## auto-assist and follow-up attacks started (tests)
var _assist_t := -1.0  ## < 0: no fight near the hero
var _follow_cd := 0.0
var _hop_t := -1.0
var _hop_from := Vector2.ZERO
var _hop_to := Vector2.ZERO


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
	_begin(tgt, side, delay)
	return true


func _begin(tgt: Node2D, side: int, delay: float) -> void:
	target = tgt
	_side = side
	_delay = delay
	state = State.GO
	_t = 0.0


## v0.6: free for a follow-up (CombatFeel.follow_up picks the nearest free follower).
func can_follow_up() -> bool:
	return state == State.FOLLOW and _follow_cd <= 0.0 and _hop_t < 0.0


func follow_up_on(enemy: Node2D) -> void:
	_follow_cd = CombatFeel.num(CombatFeel.section("assist"), "follow_up_cd", 1.5)
	auto_attacks += 1
	_begin(enemy, -1 if global_position.x < enemy.global_position.x else 1, 0.0)


func _order() -> int:
	return maxi(0, int(round((trail_distance - 30.0) / 24.0)))


## The hero's last target if it is still a live enemy near the fight, else the enemy nearest the hero.
func _assist_target(hero: Node2D, radius: float) -> Node2D:
	var lt := CombatFeel.last_hero_target
	if is_instance_valid(lt) and lt.is_in_group(&"enemies") and lt.global_position.distance_to(hero.global_position) <= radius * 1.5:
		return lt
	var best: Node2D = null
	var bd := radius
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var d := (e as Node2D).global_position.distance_to(hero.global_position)
		if d <= bd:
			bd = d
			best = e
	return best


func _assist_tick(delta: float) -> void:
	var a := CombatFeel.section("assist")
	var hero := get_tree().get_first_node_in_group(&"player") as Node2D
	if hero == null or (hero.has_method(&"is_mounted") and hero.call(&"is_mounted")):
		_assist_t = -1.0
		return
	var tgt := _assist_target(hero, CombatFeel.num(a, "engage_radius", 140.0))
	if tgt == null:
		_assist_t = -1.0
		return
	if _assist_t < 0.0:
		_assist_t = CombatFeel.num(a, "first_delay", 0.5) + _order() * CombatFeel.num(a, "stagger_per_follower", 0.45)
	_assist_t -= delta
	if _assist_t <= 0.0 and state == State.FOLLOW and _hop_t < 0.0:
		_assist_t = CombatFeel.assist_interval(popple.bond if popple != null else 20.0, a)
		auto_attacks += 1
		_begin(tgt, -1 if hero.global_position.x < tgt.global_position.x else 1, 0.0)


## Standing in a live enemy telegraph: hop out of it (followers take no field damage; this is for readability).
func _check_telegraphs() -> bool:
	for n in get_tree().get_nodes_in_group(&"telegraphs"):
		var tg := n as Telegraph
		if tg and tg.is_live() and tg.contains(global_position):
			var esc := tg.escape_from(global_position)
			if esc == Vector2.ZERO:
				continue
			_hop_from = global_position
			_hop_to = global_position + esc
			_hop_t = 0.0
			_last_dir = SheetLoader.dir8(esc)
			return true
	return false


func _hop_step(delta: float) -> void:
	var a := CombatFeel.section("assist")
	var dur := CombatFeel.num(a, "hop_time", 0.24)
	_hop_t += delta
	var u := clampf(_hop_t / dur, 0.0, 1.0)
	global_position = _hop_from.lerp(_hop_to, u)
	_sprite.position.y = -roundf(sin(u * PI) * CombatFeel.num(a, "hop_height", 8.0))
	if u >= 1.0:
		_hop_t = -1.0
		_sprite.position.y = 0.0
		if state == State.GO:
			_delay = maxf(_delay, 0.35)  # let the attack land before walking back in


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
	_follow_cd = maxf(0.0, _follow_cd - delta)
	if _hop_t >= 0.0:
		_hop_step(delta)
		return
	if state != State.ATTACK and _check_telegraphs():
		return
	_assist_tick(delta)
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
	if not is_instance_valid(target) or not target.is_in_group(&"enemies"):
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
