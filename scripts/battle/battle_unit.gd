class_name BattleUnit
extends Node2D
## One unit on the tactics grid: data (stats, moves, cell) plus its sprite, flash and HP bar.

signal died(unit: BattleUnit)

static var _next_uid := 0

var uid := 0
var display_name := ""
var team := 0  ## 0 = player, 1 = enemy
var is_hero := false
var sheet: Variant = ""  ## a path or an array of paths (merged)
var level := 5
var stats: Stats
var hp := 1
var max_hp := 1
var types: Array = []
var attack_move: MoveData
var skill_move: MoveData
var skill_cd := 0
var cell := Vector2i.ZERO
var facing := 1
var height_px := 52
var moved := false
var acted := false
var popple: Popple
var spd: int:
	get:
		return stats.spd if stats else 0

var sprite: AnimatedSprite2D
var _mat: ShaderMaterial
var _flash := 0.0
var _bar: Node2D
var attack_anim: StringName = &"attack"
var idle_anim: StringName = &"idle"


var base_spd := 50  ## move bonus uses BASE speed (Phaser lane rule: levels don't inflate movement)
var move_base := "walk"


func setup(p_name: String, p_team: int, p_sheet: Variant, p_stats: Stats, p_level: int, p_types: Array,
		p_attack: MoveData, p_skill: MoveData, tint: Color = Color.WHITE) -> void:
	_next_uid += 1
	uid = _next_uid
	display_name = p_name
	team = p_team
	sheet = p_sheet
	stats = p_stats
	level = p_level
	max_hp = stats.hp
	hp = max_hp
	types = p_types
	attack_move = p_attack
	skill_move = p_skill
	facing = 1 if team == 0 else -1
	var shadow := Polygon2D.new()
	shadow.polygon = Hero._ellipse(8 if height_px > 30 else 5, 2)
	shadow.color = Color(0.1, 0.05, 0.16, 0.35)
	add_child(shadow)
	sprite = AnimatedSprite2D.new()
	add_child(sprite)
	SheetLoader.apply_to(sprite, sheet)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/shaders/flash.gdshader")
	if tint != Color.WHITE:  # TODO(art): placeholder recolour for the trainer / rival
		_mat.set_shader_parameter(&"recolor", 0.6)
		_mat.set_shader_parameter(&"recolor_color", tint)
	sprite.material = _mat
	move_base = SheetLoader.move_base(sprite.sprite_frames)
	play_idle()
	_bar = Node2D.new()
	_bar.z_index = 40
	_bar.position = Vector2(0, -height_px - 6)
	_bar.draw.connect(_draw_bar)
	add_child(_bar)


func play_idle() -> void:
	sprite.speed_scale = 1.0
	if not SheetLoader.play_dir(sprite, ["idle"], "e" if facing > 0 else "w"):
		SheetLoader.play_dir(sprite, ["walk"], "e" if facing > 0 else "w")
		sprite.stop()
		sprite.frame = 0


func play_walk(dir: Vector2) -> void:
	SheetLoader.play_dir(sprite, [move_base, "walk", "idle"], SheetLoader.dir8(dir))


## Plays the attack facing the current side; returns its length in seconds.
func play_attack() -> float:
	if not SheetLoader.play_dir(sprite, ["attack", "strike", "gust"], "e" if facing > 0 else "w", true):
		return 0.4
	var sf := sprite.sprite_frames
	return sf.get_frame_count(sprite.animation) / maxf(1.0, sf.get_animation_speed(sprite.animation))


func play_hurt() -> void:
	if SheetLoader.play_dir(sprite, ["hurt"], "e" if facing > 0 else "w", true):
		await sprite.animation_finished
		if hp > 0:
			play_idle()


func _draw_bar() -> void:
	if hp <= 0:
		return
	var w := 18.0
	var col := UITheme.ALLY if team == 0 else UITheme.FOE
	_bar.draw_rect(Rect2(-w / 2 - 1, -1, w + 2, 4), UITheme.INK)
	_bar.draw_rect(Rect2(-w / 2, 0, w * float(hp) / float(max_hp), 2), col)


func hit(amount: int) -> void:
	hp = maxi(0, hp - amount)
	_flash = 1.0
	play_hurt()
	_bar.queue_redraw()
	var tw := create_tween()
	tw.tween_property(sprite, "position:x", 2.0 * -facing, 0.04)
	tw.tween_property(sprite, "position:x", -1.0 * -facing, 0.05)
	tw.tween_property(sprite, "position:x", 0.0, 0.05)
	if hp <= 0:
		tw.tween_callback(func() -> void:
			FX.poof(get_parent(), global_position + Vector2(0, -height_px / 2.0))
			died.emit(self))
		tw.tween_property(self, "modulate:a", 0.0, 0.25)


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 6.0)
	_mat.set_shader_parameter(&"flash", _flash)
