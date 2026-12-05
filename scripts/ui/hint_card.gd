class_name HintCard
extends CanvasLayer
## v0.5 lane C: a small one-time tip card (the first mount hint, the launch deck). It never blocks play: it sits
## under the top HUD row, fades out after `life` seconds, and a tap on the card closes it early.

var title := ""
var lines := PackedStringArray()
var life := 9.0
var _t := 0.0
var _card: Control


## Shows a card on `parent` (the world). Returns it.
static func show_on(parent: Node, p_title: String, p_lines: PackedStringArray, p_life: float = 9.0) -> HintCard:
	var h := HintCard.new()
	h.title = p_title
	h.lines = p_lines
	h.life = p_life
	parent.add_child(h)
	print("[popple] hint: %s" % p_title)
	return h


func _ready() -> void:
	layer = 11  # above the HUD (10), under story talk and beats (12) so it never covers them
	_card = Control.new()
	# IGNORE, not STOP: a STOP card swallowed later taps elsewhere on touch (the story talk box could not advance).
	# The card still closes early on a tap inside it, read in _input without consuming the event.
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	add_child(_card)
	_layout()
	Layout.changed.connect(func(_m: String) -> void: _layout())


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and _card.get_global_rect().has_point((e as InputEventMouseButton).position):
		_t = maxf(_t, life - 0.25)


func _layout() -> void:
	var vs := Layout.size()
	var sa := Layout.safe()
	var w := minf(260.0, sa.size.x - 12.0)
	var h := 16.0 + 11.0 * lines.size()
	# v0.6 nav: landscape sat at 42 over the story goal chip (left, y 58-70, up to half the width): sit under it.
	# Portrait keeps 78 (the goal chip is top-right at 43-55).
	var y := sa.position.y + (78.0 if Layout.is_portrait() else 74.0)
	_card.position = Vector2(roundf((vs.x - w) / 2.0), roundf(y))
	_card.size = Vector2(roundf(w), h)


func _process(delta: float) -> void:
	# v0.6 nav: wait (hidden, timer held) while a level-up card is up, so the two never stack
	var hud := get_tree().get_first_node_in_group(&"hud")
	if hud and hud.has_method(&"levelup_up") and hud.call(&"levelup_up"):
		_card.visible = false
		return
	_card.visible = true
	_t += delta
	if _t >= life:
		queue_free()
		return
	var a := minf(1.0, _t / 0.2) * minf(1.0, (life - _t) / 0.4)
	_card.modulate.a = snappedf(a, 0.1)
	_card.queue_redraw()


func _draw_card() -> void:
	var r := Rect2(Vector2.ZERO, _card.size)
	var f := UITheme.font()
	_card.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.3))
	_card.draw_rect(r, Color(UITheme.INK, 0.92))
	_card.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color("9fe0d8"))
	_card.draw_rect(r, Color(UITheme.EDGE, 0.9), false, 1.0)
	_card.draw_string(UITheme.bold(), Vector2(6, 12), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	for i in lines.size():
		_card.draw_string(f, Vector2(6, 23 + i * 11), lines[i], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 10.0, 9, UITheme.PAPER)
