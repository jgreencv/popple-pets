class_name ResonanceAccent
extends Node2D
## Placeholder Resonance Gear look on the hero (until the attunement art exists): pixels in the attuned
## element's colour, growing per stage. Stage 1: a sash trim at the waist. Stage 2: plus shoulder trim and a soft
## glow under the feet. Stage 3: plus three motes that orbit the hero (the idle VFX). Rarity is never a glow.

var height := 44
var _t := 0.0


func _ready() -> void:
	z_index = 1
	Events.resonance_stage_up.connect(func(_e: int, _s: int) -> void: _pop())
	Events.gear_changed.connect(queue_redraw)


func _pop() -> void:
	scale = Vector2(1.6, 1.6)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var g := Game.gear
	if g == null:
		return
	var el := g.active_element()
	var st := g.active_stage()
	if el < 0 or st <= 0:
		return
	var col: Color = Elements.COLORS.get(el, Color.WHITE)
	var hi := col.lightened(0.4)
	var h := float(height)
	var waist: float = -roundf(h * 0.42)
	# stage 1: a 7 px sash trim with a bright centre pixel
	draw_rect(Rect2(-4, waist, 7, 1), col)
	draw_rect(Rect2(-1, waist, 1, 1), hi)
	draw_rect(Rect2(2, waist + 1, 1, 2), col)
	if st >= 2:
		var sh: float = -roundf(h * 0.66)
		draw_rect(Rect2(-6, sh, 3, 1), col)
		draw_rect(Rect2(4, sh, 3, 1), col)
		draw_rect(Rect2(-6, sh, 1, 1), hi)
		var a := 0.18 + 0.06 * sin(_t * 3.0)
		for i in 3:
			draw_rect(Rect2(-9 + i * 2, -1 - i, 18 - i * 4, 2), Color(col, a))
	if st >= 3:
		for i in 3:
			var ang := _t * 1.8 + i * TAU / 3.0
			var p := Vector2(cos(ang) * 11.0, -h * 0.5 + sin(ang) * 4.0 - sin(_t * 2.0 + i) * 2.0).round()
			draw_rect(Rect2(p, Vector2(2, 2)), Color(hi, 0.95))
			draw_rect(Rect2(p + Vector2(0.5, 2), Vector2(1, 1)), Color(col, 0.5))
