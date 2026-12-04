extends CanvasLayer
## Touch overlay: an analogue stick (left; a full push runs), ATK and DODGE plus the three skill buttons in an arc
## (right, with cooldown rings), and small ACT / PETS / BAG / SCROLL / MENU buttons.
## Buttons are TouchScreenButtons bound to the same input actions as keyboard and gamepad.
## Shown on touchscreens, or on desktop web with ?touch=1.

const STICK_R := 22.0
const ATK := Vector2(438, 226)
const SKILL_POS := [Vector2(400, 230), Vector2(410, 200), Vector2(436, 186)]

var hero: Hero
var _stick_base: Vector2 = Vector2(48, 222)
var _knob: Node2D
var _base: Node2D
var _rings: Node2D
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
	_button("ATK", &"attack", ATK, 16.0)
	_button("DODGE", &"dodge", Vector2(466, 196), 11.0)
	for i in 3:
		_button("", StringName("skill_%d" % (i + 1)), SKILL_POS[i], 11.0)
	_button("ACT", &"interact", Vector2(372, 250), 9.0)
	_button("PETS", &"pets", Vector2(366, 224), 9.0)
	_button("SCROLL", &"scroll", Vector2(458, 14), 9.0)
	_button("BAG", &"bag", Vector2(434, 14), 8.0)
	_button("II", &"pause", Vector2(412, 14), 8.0)
	_rings = Node2D.new()
	_rings.draw.connect(_draw_rings)
	add_child(_rings)


func bind(h: Hero) -> void:
	hero = h


func _process(_d: float) -> void:
	if visible:
		_rings.queue_redraw()


func _draw_rings() -> void:
	if hero == null:
		return
	for i in 3:
		var sd := Game.skill(i)
		if sd == null:
			continue
		var c: Vector2 = SKILL_POS[i]
		var cd := hero.skill_cd[i]
		SkillIcon.draw(_rings, sd.kind, c, 7.0, sd.icon_color if cd <= 0.0 else Color(sd.icon_color, 0.35))
		if cd > 0.0:
			var frac := 1.0 - cd / maxf(0.01, Game.skill_cooldown(sd))
			_rings.draw_arc(c, 12.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 24, UITheme.PAPER, 2.0)
		else:
			_rings.draw_arc(c, 12.0, 0, TAU, 24, Color(sd.icon_color, 0.9), 1.0)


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
	g.colors = PackedColorArray([Color(0.17, 0.16, 0.33, 0.6), Color(1, 0.8, 0.55, 0.7), Color(0, 0, 0, 0)])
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
	shape.radius = r + 2.0
	b.shape = shape
	b.shape_centered = true
	b.visibility_mode = TouchScreenButton.VISIBILITY_ALWAYS
	add_child(b)
	if label != "":
		var l := UITheme.label(label, UITheme.PAPER)
		l.size = Vector2(r * 2 + 20, 9)
		l.position = Vector2(-10, r - 4) if r >= 11.0 else Vector2(-10, r * 2)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(l)


func _input(event: InputEvent) -> void:
	if not visible or hero == null:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		var p := t.position
		if t.pressed and p.x < 200.0 and p.y > 60.0 and _touch_id == -1:
			_touch_id = t.index
			_set_stick(p)
		elif not t.pressed and t.index == _touch_id:
			_touch_id = -1
			_set_stick(_stick_base)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_id:
			_set_stick(d.position)


func _set_stick(p: Vector2) -> void:
	var off := (p - _stick_base).limit_length(STICK_R)
	_knob.position = _stick_base + off
	hero.touch_vector = off / STICK_R
