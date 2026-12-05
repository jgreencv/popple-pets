class_name BattleUnit
extends Node2D
## One unit on the tactics grid: data (stats, moves, SP, statuses, cell) plus its sprite, flash and HP bar.

signal died(unit: BattleUnit)

const SP_MAX := 10
const SP_START := 6
const SP_REGEN := 2

static var _next_uid := 0

var uid := 0
var display_name := ""
var team := 0  ## 0 = player, 1 = enemy
var is_hero := false
var is_trainer := false
var sheet: Variant = ""  ## a path or an array of paths (merged)
var level := 5
var stats: Stats
var hp := 1
var max_hp := 1
var sp := SP_START
var types: Array = []
var attack_move: MoveData
var skill_move: MoveData
var skills: Array[SkillData] = []  ## hero only: the 3 equipped skills
var cds: Dictionary = {}  ## action id -> own turns left
var guard := false  ## Tide Guard: half damage + counter until its next turn
var focus := false  ## Still Water: next hit is a guaranteed critical
var buff_turns := 0  ## Banner Shout: x1.3 power
var rooted := 0  ## Ink Bind: can't move on its next turn
var cell := Vector2i.ZERO
var facing := 1
var height_px := 52
var moved := false
var acted := false
var popple: Popple
# v0.6 dojo: AP / MP turn budget, statuses, unit kind (DOJO-COMBAT-v0.6.md 2)
var kind := "popple"  ## hero / trainer / popple / boss / wild / summon
var ap := 6
var mp := 3
var ap_max := 6  ## per turn, before statuses
var mp_max := 3
var extra_ap := 0  ## boss phase buffs
var statuses: Dictionary = {}  ## burn / chill / frozen / shock / root / lowhit / spiky -> turns
var brace := false  ## 25% less damage until its next turn
var leash := false  ## bosses keep to their dais until phase 2
var power_mult := 1.0
var species_id: StringName = &""
var owner_name := ""
var summoner: BattleUnit
var appeared := true
var window: Dictionary = {}  ## the Light Contract window (wild guests only)
var fx_parent: Node  ## where the defeat poof goes (the battle's FX layer, above the board)
var spd: int:
	get:
		return stats.spd if stats else 0

var sprite: AnimatedSprite2D
var _mat: ShaderMaterial
var _flash := 0.0
var _bar: Node2D
var base_spd := 50  ## move bonus uses BASE speed (levels don't inflate movement)
var move_base := "walk"


## Placeholder race recolour for the hero (HeroVisual).
func set_tint(sv: SpriteSet) -> void:
	HeroVisual.apply_tint(_mat, sv)
	if sv:
		sprite.scale = Vector2(sv.pixel_scale, sv.pixel_scale)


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
	if tint != Color.WHITE:  # TODO(art): placeholder recolour for species without a sheet
		_mat.set_shader_parameter(&"recolor", 0.6)
		_mat.set_shader_parameter(&"recolor_color", tint)
	sprite.material = _mat
	move_base = SheetLoader.move_base(sprite.sprite_frames)
	play_idle()
	_bar = Node2D.new()
	_bar.z_index = 40
	_bar.position = Vector2(0, -height_px - 5)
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


## Plays the attack toward `dir` (8-way for heroes, sides for the rest); returns its length in seconds.
func play_attack(dir: Vector2 = Vector2.ZERO) -> float:
	var d := SheetLoader.dir8(dir) if dir != Vector2.ZERO else ("e" if facing > 0 else "w")
	if not SheetLoader.play_dir(sprite, ["attack", "slash1", "throw", "strike", "gust"], d, true):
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
	_draw_window()
	var w := 18.0
	var col := UITheme.ALLY if team == 0 else UITheme.FOE
	_bar.draw_rect(Rect2(-w / 2 - 1, -1, w + 2, 4), UITheme.INK)
	_bar.draw_rect(Rect2(-w / 2, 0, w * float(hp) / float(max_hp), 2), col)
	if guard:
		_bar.draw_rect(Rect2(-w / 2 - 5, -2, 3, 5), Color("8ad4ff"))
	if buff_turns > 0:
		_bar.draw_rect(Rect2(w / 2 + 2, -2, 3, 5), Color("ffb466"))
	if rooted > 0:
		_bar.draw_rect(Rect2(w / 2 + 2, -2, 3, 5), Color("b89cff"))
	# v0.6 statuses: one small coloured pip each under the bar
	var x := -w / 2.0
	for k in statuses:
		_bar.draw_rect(Rect2(x, 4, 3, 3), STATUS_COLORS.get(k, Color.WHITE))
		x += 4.0
	if brace:
		_bar.draw_rect(Rect2(x, 4, 3, 3), Color("8ad4ff"))


const STATUS_COLORS := {"burn": Color("ff8a3a"), "chill": Color("bfe8ff"), "frozen": Color("7fd8ff"), "shock": Color("ffe36a"),
	"root": Color("b89cff"), "lowhit": Color("8fd18a"), "spiky": Color("ffe36a")}


## v0.6: an open contract window: two countdown pips above the bar (the ring of light is drawn by the battle).
func _draw_window() -> void:
	if window.is_empty() or window.get("state", "") != "open":
		return
	var n := int(window.get("turns", 0))
	for i in 2:
		var on := i < n
		_bar.draw_rect(Rect2(-7 + i * 8, -9, 6, 4), Color("1a1220"))
		_bar.draw_rect(Rect2(-6 + i * 8, -8, 4, 2), Color("ffe2a8") if on else Color("5a4a3a"))


func refresh_bar() -> void:
	_bar.queue_redraw()


func heal(amount: int) -> void:
	hp = mini(max_hp, hp + amount)
	_bar.queue_redraw()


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
			FX.poof(fx_parent if is_instance_valid(fx_parent) else get_parent(), global_position + Vector2(0, -height_px / 2.0))
			died.emit(self))
		tw.tween_property(self, "modulate:a", 0.0, 0.25)


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 6.0)
	_mat.set_shader_parameter(&"flash", _flash)
