class_name WildPopple
extends CharacterBody2D
## A roaming wild Popple: wander -> notice -> chase -> lunge. HP, hit flash, knockback, defeat poof.
## TODO(art): placeholder look = a tinted fox kit / Froggle sheet. Swap `sheet_override` for the
## Phaser lane's enemy sheets (assets/sprites/enemies/*.png) when they land; nothing else changes.

@export var species_id: StringName = &"ripplet"
@export var level := 3
@export var tint := Color(0.72, 0.84, 1.0)
@export_file("*.png") var sheet_override: String = ""
@export var wander_radius := 60.0

var popple: Popple
var hp := 10
var max_hp := 10
var home := Vector2.ZERO
var defeated := false

var _sprite: AnimatedSprite2D
var _mat: ShaderMaterial
var _flash := 0.0
var _knock := Vector2.ZERO
var _think := 0.0
var _wander_to := Vector2.ZERO
var _lunge_cd := 1.0
var _lunge_t := -1.0
var _lunge_dir := Vector2.ZERO
var _hp_bar: Node2D
var _bar_show := 0.0
var _move_base := "walk"
var _dir := "s"
var _hurt_t := 0.0


func _ready() -> void:
	add_to_group(&"enemies")
	collision_layer = 8
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	home = global_position
	_wander_to = home
	var shape := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(12, 6)
	shape.shape = r
	shape.position = Vector2(0, -3)
	add_child(shape)
	var shadow := Polygon2D.new()
	shadow.polygon = Hero._ellipse(5, 2)
	shadow.color = Color(0.1, 0.05, 0.16, 0.3)
	add_child(shadow)
	_sprite = AnimatedSprite2D.new()
	add_child(_sprite)
	if Game.db.has(species_id):
		popple = Popple.create(Game.db.get_species(species_id), level)
	var sheet := sheet_override
	if sheet == "" and popple != null:
		sheet = popple.species.sprite_sheet
	var placeholder := sheet == ""
	if placeholder:
		sheet = "res://assets/sprites/v4/foxkit.png"  # TODO(art): species without a sheet -> recoloured fox kit
	SheetLoader.apply_to(_sprite, sheet)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/shaders/flash.gdshader")
	if placeholder:
		_mat.set_shader_parameter(&"recolor", 0.85)
		_mat.set_shader_parameter(&"recolor_color", tint)
	_sprite.material = _mat
	_move_base = SheetLoader.move_base(_sprite.sprite_frames)
	SheetLoader.play_dir(_sprite, ["idle"], "s")
	FX.carry_light(self, 0.45, 0.6, -6)
	if popple != null:
		# Phaser-lane rule (FIELD_WILD_HP_SCALE): field HP x0.4 so a wild Popple drops in 3-5 hits
		max_hp = maxi(8, int(popple.max_hp() * 0.4))
	hp = max_hp
	_hp_bar = Node2D.new()
	_hp_bar.position = Vector2(0, -(popple.species.height_px if popple != null else 16) - 6)
	_hp_bar.z_index = 30
	_hp_bar.draw.connect(_draw_bar)
	add_child(_hp_bar)


func _draw_bar() -> void:
	if _bar_show <= 0.0 or defeated:
		return
	var w := 16.0
	_hp_bar.draw_rect(Rect2(-w / 2 - 1, -1, w + 2, 4), Color("1a1220"))
	_hp_bar.draw_rect(Rect2(-w / 2, 0, w, 2), Color("423d48"))
	_hp_bar.draw_rect(Rect2(-w / 2, 0, w * float(hp) / float(max_hp), 2), Color("8fe08a"))


func _physics_process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 7.0)
	_mat.set_shader_parameter(&"flash", _flash)
	_bar_show = maxf(0.0, _bar_show - delta)
	_hp_bar.queue_redraw()
	if defeated:
		return
	_hurt_t = maxf(0.0, _hurt_t - delta)
	_lunge_cd = maxf(0.0, _lunge_cd - delta)
	var player := get_tree().get_first_node_in_group(&"player") as Hero
	var v := Vector2.ZERO
	if _knock.length() > 2.0:
		velocity = _knock
		_knock = _knock.move_toward(Vector2.ZERO, 500.0 * delta)
		move_and_slide()
		return
	if _lunge_t >= 0.0:
		_lunge_t += delta
		velocity = _lunge_dir * (170.0 if _lunge_t < 0.18 else 0.0)
		move_and_slide()
		if player and _lunge_t < 0.2 and global_position.distance_to(player.global_position) < 14.0 and not player.is_invulnerable():
			var dmg := 4
			if popple != null:
				dmg = Damage.compute_action(popple.species.combat_skill, popple.stats(), level, player.stats, [Elements.Type.NEUTRAL]).amount
			player.hurt(dmg, global_position)
		if _lunge_t > 0.5:
			_lunge_t = -1.0
		return
	var to_player := (player.global_position - global_position) if player else Vector2(9999, 0)
	var dist := to_player.length()
	if dist < 100.0 and global_position.distance_to(home) < 220.0:
		# chase
		if dist < 26.0 and _lunge_cd <= 0.0:
			_lunge_t = 0.0
			_lunge_cd = 1.6
			_lunge_dir = to_player.normalized()
			SheetLoader.play_dir(_sprite, ["attack"], SheetLoader.dir8(to_player), true)
			return
		v = to_player.normalized() * 46.0
	else:
		_think -= delta
		if _think <= 0.0:
			_think = randf_range(1.2, 2.6)
			_wander_to = home + Vector2(randf_range(-1, 1), randf_range(-0.6, 0.6)) * wander_radius
		var d := _wander_to - global_position
		v = d.normalized() * 24.0 if d.length() > 3.0 else Vector2.ZERO
	velocity = Vector2(v.x, v.y * 0.85)
	move_and_slide()
	_animate(velocity)


func _animate(v: Vector2) -> void:
	if _hurt_t > 0.0:
		return
	if v.length() > 4.0:
		_dir = SheetLoader.dir8(v)
		SheetLoader.play_dir(_sprite, [_move_base], _dir)
	else:
		SheetLoader.play_dir(_sprite, ["idle"], _dir)


## Called by hero attacks, orbs and party projectiles.
func receive_attack(move: MoveData, attacker: Stats, attacker_level: int, from: Vector2, kind: String) -> void:
	if defeated:
		return
	var defender := popple.stats() if popple != null else Stats.new()
	var types: Array = Array(popple.species.elements) if popple != null else []
	var res := Damage.compute_action(move, attacker, attacker_level, defender, types, Game.rng)
	var amount := maxi(1, res.amount)
	hp = maxi(0, hp - amount)
	_flash = 1.0
	_bar_show = 2.5
	_knock = (global_position - from).normalized() * (140.0 if kind == "slash" else 90.0)
	_lunge_t = -1.0
	_hurt_t = 0.3
	SheetLoader.play_dir(_sprite, ["hurt"], SheetLoader.dir8(from - global_position), true)
	var top := global_position + Vector2(0, -(popple.species.height_px if popple != null else 16) - 2)
	FX.hit_sparks(get_parent(), top, kind)
	var col := Color("fff0b0")
	if kind == "fire":
		col = Color("ffb070")
	elif kind == "water":
		col = Color("bfe6ff")
	if res.type_mult > 1.01:
		col = Color("ffe36a")
	FX.damage_number(get_parent(), top + Vector2(0, -6), amount, col, res.crit)
	if hp <= 0:
		_defeat()


func _defeat() -> void:
	defeated = true
	remove_from_group(&"enemies")
	collision_layer = 0
	var tw := create_tween()
	tw.tween_interval(0.12)
	tw.tween_property(_sprite, "scale", Vector2(1.3, 0.6), 0.08)
	tw.tween_property(_sprite, "scale", Vector2(0.6, 1.4), 0.08)
	tw.tween_callback(func() -> void: FX.poof(get_parent(), global_position + Vector2(0, -10)))
	tw.tween_property(_sprite, "modulate:a", 0.0, 0.2)
	tw.tween_callback(func() -> void:
		Events.enemy_defeated.emit(species_id, global_position)
		var nm := popple.display_name() if popple != null else "Popple"
		Events.toast.emit("The wild %s calmed down!" % nm)
		for p in Game.party.team:
			p.add_xp(Stats.xp_for_ko(level, false))
		queue_free())
