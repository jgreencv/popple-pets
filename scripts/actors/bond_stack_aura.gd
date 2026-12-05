class_name BondStackAura
extends Node2D
## Beast Tamer Bond Stack shown on a Popple (v06): a soft ground ring with one pip per stack, orbiting.
## HeroLook adds one to every companion in group `party` and pushes the stack count in; with 0 stacks it
## draws nothing. No edit to companion.gd.

const COLOR := Color("8fe86a")

var stacks := 0
var max_stacks := 5
var _t := 0.0
var _shown := 0
var _pop := 0.0


func _ready() -> void:
	z_index = 1
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m


func set_stacks(n: int) -> void:
	if n > stacks:
		_pop = 1.0
	stacks = n


func _process(delta: float) -> void:
	_t += delta
	_pop = maxf(0.0, _pop - delta * 3.0)
	if stacks > 0 or _shown > 0:
		queue_redraw()
	_shown = stacks


func _draw() -> void:
	if stacks <= 0:
		return
	var k := float(stacks) / float(maxi(max_stacks, 1))
	var r := 9.0 + 3.0 * k + 4.0 * _pop
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_arc(Vector2.ZERO, r, 0, TAU, 24, Color(COLOR, 0.25 + 0.3 * k), 3.0)
	draw_arc(Vector2.ZERO, r, 0, TAU, 24, Color(COLOR.lightened(0.5), 0.5 + 0.4 * k), 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in stacks:
		var a := _t * 2.4 + i * TAU / float(stacks)
		var p := Vector2(cos(a) * r, sin(a) * r * 0.5 - 1.0).round()
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), Color(COLOR, 0.55))
		draw_rect(Rect2(p, Vector2(1, 1)), Color(1, 1, 0.9, 1.0))
	if stacks >= max_stacks:
		for i in 3:
			var ph := fmod(_t * 0.8 + i * 0.33, 1.0)
			draw_rect(Rect2(Vector2(sin(i * 2.1 + _t) * 6.0, -4.0 - ph * 16.0).round(), Vector2(1, 1)), Color(COLOR.lightened(0.5), 1.0 - ph))
