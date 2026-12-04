extends CanvasLayer
## Touch overlay: an analogue stick (left) and ATK / PETS / DODGE / RUN buttons (right).
## Buttons are TouchScreenButtons bound to the same input actions as keyboard and gamepad.
## Shown on touchscreens, or on desktop web with ?touch=1.

const STICK_R := 22.0

var hero: Hero
var _stick_base: Vector2 = Vector2(48, 222)
var _knob: Node2D
var _base: Node2D
var _touch_id := -1


func _ready() -> void:
	layer = 20
	visible = Game.wants_touch()
	_base = _circle_node(STICK_R, Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.35))
	_base.position = _stick_base
	add_child(_base)
	_knob = _circle_node(9.0, Color(1, 0.9, 0.75, 0.5), Color(1, 1, 1, 0.7))
	_knob.position = _stick_base
	add_child(_knob)
	_button("ATK", &"attack", Vector2(440, 226), 15.0)
	_button("PETS", &"pets", Vector2(406, 244), 12.0)
	_button("DODGE", &"dodge", Vector2(446, 190), 12.0)
	_button("RUN", &"run", Vector2(410, 208), 11.0)


func bind(h: Hero) -> void:
	hero = h


func _circle_node(r: float, fill: Color, line: Color) -> Node2D:
	var n := Node2D.new()
	n.draw.connect(func() -> void:
		n.draw_circle(Vector2.ZERO, r, fill)
		n.draw_arc(Vector2.ZERO, r, 0, TAU, 32, line, 1.0))
	return n


func _button(label: String, action: StringName, pos: Vector2, r: float) -> void:
	var b := TouchScreenButton.new()
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.86, 1.0])
	g.colors = PackedColorArray([Color(0.17, 0.16, 0.33, 0.55), Color(1, 0.8, 0.55, 0.7), Color(0, 0, 0, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = int(r * 2)
	tex.height = int(r * 2)
	b.texture_normal = tex
	b.action = action
	b.position = pos - Vector2(r, r)
	var shape := CircleShape2D.new()
	shape.radius = r
	b.shape = shape
	b.shape_centered = true
	b.visibility_mode = TouchScreenButton.VISIBILITY_ALWAYS
	add_child(b)
	var l := Label.new()
	l.text = label
	l.theme = UITheme.get_theme()
	l.add_theme_font_size_override("font_size", 6)
	l.size = Vector2(r * 2, 8)
	l.position = Vector2(0, r - 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)


func _input(event: InputEvent) -> void:
	if not visible or hero == null:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		var p := _to_canvas(t.position)
		if t.pressed and p.x < 200.0 and _touch_id == -1:
			_touch_id = t.index
			_set_stick(p)
		elif not t.pressed and t.index == _touch_id:
			_touch_id = -1
			_set_stick(_stick_base)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_id:
			_set_stick(_to_canvas(d.position))


func _to_canvas(screen: Vector2) -> Vector2:
	# Input events reach _input already in base-viewport (480x270) coordinates under canvas_items stretch.
	return screen


func _set_stick(p: Vector2) -> void:
	var off := (p - _stick_base).limit_length(STICK_R)
	_knob.position = _stick_base + off
	hero.touch_vector = off / STICK_R
