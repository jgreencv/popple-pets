extends CanvasLayer
## Touch overlay (v0.5 mobile): one button style for both layouts, rebuilt live when the phone rotates.
##   Left:  a floating virtual joystick (touch anywhere in the lower-left zone; a full push runs).
##   Right: ATK, with DODGE and the Q / E / F skill buttons in an arc around it (cooldown rings, skill icons),
##          plus MOUNT (M), POPPLES (L) and ACT (Space) above the arc.
##   Top:   small Scroll, Bag and pause chips under the safe-area inset (the HUD card sits top-left).
## Buttons are TouchScreenButtons bound to the same input actions as keyboard and gamepad, so multi-touch works.
## Sizes (UI units, 1 unit = 2 px at the 2x base): ATK 44 across (88 px), arc buttons 34, chips 30 x 26;
## hit shapes are 4 units larger than the art. Shown only when Layout.touch_ui is on; hidden while a menu is open.

const ARC := {"portrait": 56.0, "landscape": 48.0}  ## arc radius from the ATK centre
## Arc angles (degrees, screen space, 180 = left, 270 = up): dodge low-left, then Q, E, F climbing over ATK.
const ANGLES := {"dodge": 158.0, "skill_1": 200.0, "skill_2": 238.0, "skill_3": 276.0}
## v0.6 live-combat (v0.6.1): the DASH button sits outside the arc, left of DODGE / Q, at this size of a skill button.
const DASH_ANGLE := 178.0
const DASH_SCALE := 0.72

var hero: Hero
var _ui: Control
var _btns: Array = []  ## [{action, pos, r, label, kind, node: TouchScreenButton}]
var _stick_home := Vector2.ZERO
var _stick_base := Vector2.ZERO
var _stick_r := 30.0
var _knob := Vector2.ZERO
var _touch_id := -1
var _zone := Rect2()


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	add_child(_ui)
	Layout.changed.connect(func(_m: String) -> void: _build.call_deferred())
	Layout.touch_changed.connect(func(_on: bool) -> void: _update_visible())
	get_tree().root.size_changed.connect(func() -> void: _build.call_deferred())
	_build()
	_update_visible()


func bind(h: Hero) -> void:
	hero = h


func _update_visible() -> void:
	visible = Game.wants_touch() and not (hero != null and hero.input_locked and _menu_open())
	if not visible:
		_release_stick()


func _menu_open() -> bool:
	return get_tree().paused


## Lays every button out for the current layout and safe area.
func _build() -> void:
	for b in _btns:
		if is_instance_valid(b["node"]):
			b["node"].queue_free()
	_btns.clear()
	var s := Layout.safe()
	var port := Layout.is_portrait()
	var arc: float = ARC["portrait" if port else "landscape"]
	var big := Layout.TARGET_BIG / 2.0
	var mid := Layout.TARGET / 2.0
	var r := s.end
	# right cluster
	var atk := Vector2(r.x - big - (14.0 if port else 10.0), r.y - big - (24.0 if port else 22.0))
	_add("attack", atk, big, "ATK", "atk")
	for a in ["dodge", "skill_1", "skill_2", "skill_3"]:
		var ang := deg_to_rad(float(ANGLES[a]))
		var p := atk + Vector2(cos(ang), sin(ang)) * arc
		p.x = minf(p.x, r.x - mid - 2.0)
		_add(a, p.round(), mid, "DODGE" if a == "dodge" else "", "dodge" if a == "dodge" else "skill")
	# v0.6 live-combat (v0.6.1): the class dash, a smaller button just outside the arc between DODGE and Q
	var dr := roundf(mid * DASH_SCALE)
	var dang := deg_to_rad(DASH_ANGLE)
	var dash_p := (atk + Vector2(cos(dang), sin(dang)) * (arc + mid + dr + 3.0)).round()
	_add(String(DashSlot.ACTION), dash_p, dr, "DASH", "dash")
	# mount / Popples / act: a column on the right edge above the arc
	var top_of_arc := atk.y - arc - mid
	var col_x := r.x - mid - 4.0
	var gap := Layout.TARGET + 6.0
	_add("mount", Vector2(col_x, top_of_arc - mid - 8.0), mid - 2.0, "M", "small_round")
	_add("pets", Vector2(col_x, top_of_arc - mid - 8.0 - gap), mid - 2.0, "L", "small_round")
	_add("interact", Vector2(col_x - gap, top_of_arc - mid - 8.0), mid - 2.0, "ACT", "small_round")
	# top chips: pause, bag, Scroll (top-right; the HUD card is top-left)
	var cw := 30.0
	var ch := 26.0 if port else 22.0
	var cy := s.position.y + ch / 2.0 + 4.0
	var x := r.x - cw / 2.0 - 4.0
	for c in [["scroll", "SCROLL"], ["bag", "BAG"], ["pause", "II"]]:
		_add(c[0], Vector2(x, cy), cw / 2.0, c[1], "chip", Vector2(cw, ch))
		x -= cw + 4.0
	# the stick
	_stick_r = 32.0 if port else 26.0
	_stick_home = Vector2(s.position.x + _stick_r + 18.0, r.y - _stick_r - (30.0 if port else 14.0))
	_stick_base = _stick_home
	_knob = _stick_home
	# the stick zone: the lower-left of the screen, clear of the right cluster
	var zone_top := s.position.y + s.size.y * (0.42 if port else 0.3)
	_zone = Rect2(s.position.x, zone_top, minf(s.size.x * 0.55, minf(atk.x - arc - mid, dash_p.x - dr) - s.position.x - 6.0), r.y - zone_top)
	_ui.queue_redraw()
	_publish.call_deferred()


## Web test hook: button centres in window pixels (divide by devicePixelRatio for CSS px) as window.poppleTouch.
func _publish() -> void:
	if not OS.has_feature("web") or not is_inside_tree():
		return
	var t := get_viewport().get_final_transform()
	var parts: PackedStringArray = []
	for b in _btns:
		var p: Vector2 = t * (b["pos"] as Vector2)
		parts.append("\"%s\":[%d,%d]" % [b["action"], p.x, p.y])
	var sp: Vector2 = t * _stick_home
	parts.append("\"stick\":[%d,%d]" % [sp.x, sp.y])
	parts.append("\"mode\":\"%s\"" % Layout.mode)
	JavaScriptBridge.eval("window.poppleTouch={%s};" % ",".join(parts), true)


func _add(action: String, pos: Vector2, rad: float, label: String, kind: String, rect := Vector2.ZERO) -> void:
	var b := TouchScreenButton.new()
	b.action = StringName(action)
	if rect != Vector2.ZERO:
		var rs := RectangleShape2D.new()
		rs.size = rect + Vector2(4, 4)
		b.shape = rs
	else:
		var cs := CircleShape2D.new()
		cs.radius = rad + 2.0
		b.shape = cs
	b.shape_centered = true
	b.position = pos
	b.visibility_mode = TouchScreenButton.VISIBILITY_ALWAYS
	b.pressed.connect(func() -> void: print("[popple] touch %s" % action))  # the web mobile test reads this
	add_child(b)
	_btns.append({"action": action, "pos": pos, "r": rad, "label": label, "kind": kind, "node": b, "rect": rect})


## Button rects in UI units (tests and the web emulation use these to tap).
func button_pos(action: String) -> Vector2:
	for b in _btns:
		if b["action"] == action:
			return b["pos"]
	return Vector2.INF


func stick_home() -> Vector2:
	return _stick_home


func _process(_d: float) -> void:
	var want := Game.wants_touch() and not _menu_open()
	if visible != want:
		_update_visible()
	if visible:
		_ui.queue_redraw()



func _draw_ui() -> void:
	# stick
	var c := _ui
	c.draw_circle(_stick_base, _stick_r, Color(UITheme.INK, 0.35))
	c.draw_arc(_stick_base, _stick_r, 0, TAU, 40, Color(UITheme.LANTERN, 0.55), 1.5)
	c.draw_arc(_stick_base, _stick_r * 0.55, 0, TAU, 32, Color(UITheme.PAPER, 0.12), 1.0)
	c.draw_circle(_knob, _stick_r * 0.42, Color(UITheme.PANEL, 0.85))
	c.draw_arc(_knob, _stick_r * 0.42, 0, TAU, 24, Color(UITheme.GOLD, 0.9), 1.5)
	var f := UITheme.font()
	var fb := UITheme.bold()
	for b in _btns:
		var p: Vector2 = b["pos"]
		var rad: float = b["r"]
		var node: TouchScreenButton = b["node"]
		var down := node.is_pressed()
		var kind: String = b["kind"]
		var label: String = b["label"]
		if kind == "chip":
			var rs: Vector2 = b["rect"]
			var rr := Rect2(p - rs / 2.0, rs)
			c.draw_rect(rr, Color(UITheme.PANEL, 0.92) if down else Color(UITheme.INK, 0.72))
			c.draw_rect(Rect2(rr.position, Vector2(rr.size.x, 1)), Color(UITheme.LANTERN, 0.8))
			c.draw_rect(rr, Color(UITheme.EDGE, 0.9), false, 1.0)
			c.draw_string(f, Vector2(p.x - UITheme.text_width(label) / 2.0, p.y + 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD if down else UITheme.PAPER)
			continue
		var fill := Color(UITheme.INK, 0.62)
		var ring := Color(UITheme.LANTERN, 0.85)
		if kind == "atk":
			fill = Color(UITheme.PANEL, 0.78)
			ring = UITheme.GOLD
		if down:
			fill = Color(UITheme.PANEL_HI, 0.92)
		c.draw_circle(p, rad, fill)
		c.draw_arc(p, rad, 0, TAU, 40, ring, 1.5 if kind == "atk" else 1.0)
		if kind == "skill":
			_draw_skill(b)
		elif kind == "dash":
			_draw_dash(b)
		elif label != "":
			var fnt: Font = fb if kind == "atk" else f
			c.draw_string(fnt, Vector2(p.x - UITheme.text_width(label, fnt) / 2.0, p.y + 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD if (down or kind == "atk") else UITheme.PAPER)


func _draw_skill(b: Dictionary) -> void:
	if hero == null:
		return
	var c := _ui
	var i := int(String(b["action"]).right(1)) - 1
	var p: Vector2 = b["pos"]
	var rad: float = b["r"]
	var sd := Game.skill(i)
	if sd == null:
		c.draw_string(UITheme.font(), Vector2(p.x - 3, p.y + 4), ["Q", "E", "F"][i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
		return
	var el: Color = Elements.COLORS.get(sd.element, sd.icon_color)
	var cd: float = hero.skill_cd[i]
	var ready := cd <= 0.0 and not hero.is_mounted()
	SkillIcon.draw(c, sd.kind, p, rad * 0.5, sd.icon_color if ready else Color(sd.icon_color, 0.35))
	if cd > 0.0:
		var frac := 1.0 - cd / maxf(0.01, Game.skill_cooldown(sd))
		c.draw_arc(p, rad - 1.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 32, UITheme.PAPER, 2.0)
		var s := str(int(ceil(cd)))
		c.draw_string(UITheme.bold(), Vector2(p.x - UITheme.text_width(s, UITheme.bold()) / 2.0, p.y + rad * 0.5 + 6), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
	else:
		c.draw_arc(p, rad - 1.0, 0, TAU, 32, Color(el, 0.95), 1.5)
	# key badge
	var kb := Rect2(p + Vector2(-rad * 0.55 - 9.0, -rad - 1.0), Vector2(9, 9))
	c.draw_rect(kb, UITheme.INK)
	c.draw_rect(kb, Color(UITheme.GOLD, 0.8), false, 1.0)
	var k: String = ["Q", "E", "F"][i]
	c.draw_string(UITheme.font(), kb.position + Vector2(4.5 - UITheme.text_width(k) / 2.0, 8), k, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)


## v0.6 live-combat (v0.6.1): the dash button: its skill icon, a cooldown ring and a small DASH label.
func _draw_dash(b: Dictionary) -> void:
	if hero == null or hero.skill_cd.size() <= DashSlot.SLOT:
		return
	var c := _ui
	var p: Vector2 = b["pos"]
	var rad: float = b["r"]
	var sd := Game.skill(DashSlot.SLOT)
	var cd: float = hero.skill_cd[DashSlot.SLOT]
	var ready := cd <= 0.0 and not hero.is_mounted()
	if sd != null:
		SkillIcon.draw(c, sd.kind, p + Vector2(0, -2), rad * 0.42, sd.icon_color if ready else Color(sd.icon_color, 0.35))
		if cd > 0.0:
			var frac := 1.0 - cd / maxf(0.01, Game.dash_cooldown(sd))
			c.draw_arc(p, rad - 1.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 28, UITheme.PAPER, 2.0)
		else:
			c.draw_arc(p, rad - 1.0, 0, TAU, 28, Color(UITheme.SP, 0.95), 1.5)
	var lbl := "DASH"
	c.draw_string(UITheme.font(), Vector2(p.x - UITheme.text_width(lbl) / 2.0, p.y + rad * 0.5 + 4), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD if ready else UITheme.MUTED)


func _over_button(p: Vector2) -> bool:
	for b in _btns:
		var rs: Vector2 = b["rect"]
		if rs != Vector2.ZERO:
			if Rect2(b["pos"] - rs / 2.0, rs).grow(2).has_point(p):
				return true
		elif p.distance_to(b["pos"]) <= float(b["r"]) + 2.0:
			return true
	return false


func _input(event: InputEvent) -> void:
	if not visible or hero == null:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		var p := _to_ui(t.position)
		if t.pressed and _touch_id == -1 and _zone.has_point(p) and not _over_button(p):
			_touch_id = t.index
			# floating stick: the base jumps under the thumb (kept inside the zone)
			_stick_base = p.clamp(_zone.position + Vector2(_stick_r, _stick_r), _zone.end - Vector2(_stick_r, _stick_r))
			_set_stick(p)
		elif not t.pressed and t.index == _touch_id:
			_release_stick()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_id:
			_set_stick(_to_ui(d.position))


## Screen touch positions arrive in window pixels on some platforms and UI units on others; normalise to UI units.
func _to_ui(p: Vector2) -> Vector2:
	return p


func _release_stick() -> void:
	if _touch_id != -1 and hero:
		print("[popple] stick released, hero at %s" % hero.global_position.round())
	_touch_id = -1
	_stick_base = _stick_home
	_knob = _stick_home
	if hero:
		hero.touch_vector = Vector2.ZERO


func _set_stick(p: Vector2) -> void:
	var off := (p - _stick_base).limit_length(_stick_r)
	_knob = _stick_base + off
	hero.touch_vector = off / _stick_r
