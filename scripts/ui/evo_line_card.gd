class_name EvoLineCard
extends CanvasLayer
## v0.6 systems lane: a Popple's evolution line, opened from Scroll > Bond with one tap (or J).
## Shows the three forms (the form's own sheet, or its stand-in: PoppleLook), marks where this Popple is, and lists
## what the next form still needs with progress (EvoRules.requirements). One tap or any key closes it.

var popple: Popple
var _root: Control
var _panel: Control
var _sprites: Array = []
var _reqs: Array = []
var _forms: Array = []
var _cur := 0
var _age := 0.0


static func show_for(parent: Node, p: Popple) -> EvoLineCard:
	var c := EvoLineCard.new()
	c.popple = p
	parent.add_child(c)
	print("[popple] evolution line: %s" % p.species.id)
	return c


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # the card owns the screen while open; one tap closes it
	_root.gui_input.connect(_on_gui)
	_root.draw.connect(_draw_card)
	add_child(_root)
	_forms = popple.species.evolution
	_reqs = EvoRules.requirements(popple, Game.evo_ctx())
	for i in _forms.size():
		if (_forms[i] as EvolutionStage).species_id == popple.species.id:
			_cur = i
	for i in _forms.size():
		var sp: PoppleSpecies = Game.db.get_species((_forms[i] as EvolutionStage).species_id)
		var s := AnimatedSprite2D.new()
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var m := ShaderMaterial.new()
		m.shader = preload("res://assets/shaders/flash.gdshader")
		s.material = m
		if sp != null:
			PoppleLook.dress(s, sp, m)
			s.scale *= 2.0
			SheetLoader.play_dir(s, ["idle"], "s")
			if i > _cur:
				s.modulate = Color(0.35, 0.38, 0.5, 1.0)  # not reached yet: a dim shape
		_root.add_child(s)
		_sprites.append(s)
	_layout()
	Layout.changed.connect(func(_m: String) -> void: _layout())


func _rect() -> Rect2:
	var sa := Layout.safe()
	var w := minf(330.0, sa.size.x - 12.0)
	var h := 134.0 + 12.0 * maxi(1, _reqs.size()) + (12.0 if Layout.is_portrait() else 0.0)
	return Rect2(roundf(sa.position.x + (sa.size.x - w) / 2.0), roundf(sa.position.y + (sa.size.y - h) / 2.0), w, h)


func _slot(i: int) -> Vector2:
	var r := _rect()
	var n := maxi(1, _forms.size())
	return Vector2(roundf(r.position.x + r.size.x * (i + 0.5) / n), r.position.y + 80.0)


func _layout() -> void:
	for i in _sprites.size():
		(_sprites[i] as AnimatedSprite2D).position = _slot(i)
	_root.queue_redraw()


func _on_gui(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and _age > 0.15:
		_root.accept_event()
		queue_free()


func _input(e: InputEvent) -> void:
	if (e is InputEventKey or e is InputEventJoypadButton) and e.is_pressed() and not e.is_echo() and _age > 0.15:
		get_viewport().set_input_as_handled()
		queue_free()


func _process(delta: float) -> void:
	_age += delta


func _draw_card() -> void:
	var c := _root
	var vs := Layout.size()
	var f := UITheme.font()
	c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.05, 0.04, 0.1, 0.72))
	var r := _rect()
	c.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.35))
	c.draw_rect(r, Color(UITheme.INK, 0.97))
	c.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), UITheme.GOLD)
	c.draw_rect(r, Color(UITheme.EDGE, 0.9), false, 1.0)
	c.draw_string(UITheme.bold(), r.position + Vector2(8, 14), "%s's line" % popple.display_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	c.draw_string(f, r.position + Vector2(8, 14), "Tap to close" if Game.wants_touch() else "Any key closes", HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 16.0, 9, UITheme.MUTED)
	var cw := r.size.x / maxi(1, _forms.size())
	for i in _forms.size():
		var es: EvolutionStage = _forms[i]
		var at := _slot(i)
		var here := i == _cur
		# the ground pool under each form, gold under the current one
		c.draw_rect(Rect2(at.x - 16, at.y - 1, 32, 3), Color(UITheme.GOLD, 0.8) if here else Color(1, 1, 1, 0.12))
		var col := UITheme.GOLD if here else (UITheme.PAPER if i < _cur else UITheme.MUTED)
		var known := Game.db.has(es.species_id)
		c.draw_string(UITheme.bold() if here else f, Vector2(at.x - cw / 2.0, at.y + 16), es.display_name if known else "?", HORIZONTAL_ALIGNMENT_CENTER, cw, 9, col)
		var note := "Now" if here else ("Before" if i < _cur else ("Lv %d+" % es.min_level if es.min_level > 0 else ""))
		c.draw_string(f, Vector2(at.x - cw / 2.0, at.y + 27), note, HORIZONTAL_ALIGNMENT_CENTER, cw, 9, col if here else UITheme.MUTED)
		if i > 0:
			var ax := roundf(r.position.x + cw * i)
			for k in 3:
				c.draw_rect(Rect2(ax - 4 + k * 3, at.y - 14, 2, 2), Color(UITheme.PAPER, 0.5))
	var y := r.position.y + 124.0
	c.draw_rect(Rect2(r.position.x + 8, y - 11, r.size.x - 16, 1), Color(1, 1, 1, 0.12))
	var nxt := popple.species.next_stage()
	if nxt == null or not Game.db.has(nxt.species_id):
		c.draw_string(f, Vector2(r.position.x + 8, y), ("%s is in its final form." if nxt == null else "%s's later forms are not designed yet.") % popple.display_name(), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 9, UITheme.PAPER)
		return
	c.draw_string(UITheme.bold(), Vector2(r.position.x + 8, y), "To become %s:  %s" % [nxt.display_name, EvoRules.summary(_reqs)], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 9, UITheme.XP)
	for i in _reqs.size():
		var q: Dictionary = _reqs[i]
		var ry := y + 12.0 * (i + 1)
		var done := bool(q["done"])
		var bx := r.position.x + 9.0
		c.draw_rect(Rect2(bx, ry - 7, 7, 7), UITheme.PAPER, false, 1.0)
		if done:
			c.draw_rect(Rect2(bx + 2, ry - 5, 4, 4), UITheme.HP)
		c.draw_string(f, Vector2(bx + 12, ry), String(q["text"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 80.0, 9, UITheme.PAPER if not done else UITheme.MUTED)
		var prog := "done" if done else "%d / %d" % [int(q.get("have", 0)), int(q.get("need", 1))]
		c.draw_string(f, Vector2(r.position.x + 8, ry), prog, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 16.0, 9, UITheme.HP if done else UITheme.GOLD)
