extends Node2D
## Dojo entrance (ported from the Phaser v4.1 DojoEntranceScene): a candlelit hall painted in code, the master and
## the crane chick Tsurupip at the back, the hero walks in, the master's lines, then the pick panel: choose up to
## `team_max` Popples (default: the first ones), then a flash into the battle. Any key skips the dialogue.
## v0.3: "Not yet" (the row under FIGHT, or K / Esc) leaves without battling: back outside the gate, which waits a
## few seconds before it can trigger again.
## v0.6 dojo: the lines, the master's name, the team size and the floor ladder ("Floor 1 of 3") come from
## Game.dojo_run (data/dojos/<id>.json). A held badge offers the master rematch.

var run: DojoRun
var _lines: Array = []  ## [speaker, text]
var LINE_TIMES: Array = []
var END_TIME := 9.9
var PICK_MAX := 4
var _ladder: Control


var _t := 0.0
var _line := -1
var _shown := 0.0  ## typewriter glyphs
var _phase := "talk"  ## talk | pick | go
var _hero: AnimatedSprite2D
var _hall: Node2D
var _fg: Node2D
var _ui: CanvasLayer
var _box: Control
var _pick: Control
var _picked: Array[bool] = []
var _cursor := 0
var _flames: Array = []


func _ready() -> void:
	Game.current_scene = Game.ENTRANCE_SCENE
	run = Game.ensure_dojo_run()
	PICK_MAX = run.team_max()
	_build_lines()
	_hall = Node2D.new()
	_hall.draw.connect(_paint_hall)
	add_child(_hall)
	var cx := 240.0
	_actor(Game.SHEETS["trainer"], Vector2(cx + 34, 150), ["idle"], "w")
	_actor(Game.SHEETS["crane"], Vector2(cx + 70, 152), ["idle"], "w")
	_hero = _actor(Game.hero_sheets(), Vector2(cx - 30, 292), ["walk"], "n")
	var hm := ShaderMaterial.new()
	hm.shader = preload("res://assets/shaders/flash.gdshader")
	_hero.material = hm
	HeroVisual.apply_to(_hero, Game.hero_visual())
	SheetLoader.play_dir(_hero, ["walk"], "n")
	var tw := create_tween()
	tw.tween_property(_hero, "position:y", 186.0, 2.0)
	tw.tween_callback(func() -> void: SheetLoader.play_dir(_hero, ["idle"], "ne"))
	_fg = Node2D.new()
	_fg.z_index = 700
	_fg.draw.connect(_paint_fg)
	add_child(_fg)
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(root)
	_box = Control.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.draw.connect(_draw_box)
	root.add_child(_box)
	var skip := UITheme.label("TAP TO SKIP" if Game.wants_touch() else "ANY KEY TO SKIP", UITheme.MUTED)
	skip.position = Vector2(480 - 6 - UITheme.text_width(skip.text), 4)
	root.add_child(skip)
	_skip = skip
	_ladder = Control.new()
	_ladder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ladder.position = Vector2(6, 4)
	_ladder.size = Vector2(150, 80)
	_ladder.draw.connect(_draw_ladder)
	root.add_child(_ladder)
	_pick = Control.new()
	_pick.visible = false
	_pick.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pick.draw.connect(_draw_pick)
	_pick.gui_input.connect(_on_pick_input)
	root.add_child(_pick)
	# v0.5: no portrait layout here yet; in portrait the 480x270 scene is scaled to the width (letterboxed)
	var cam := Camera2D.new()
	cam.position = Vector2(240, 135)
	add_child(cam)
	cam.make_current()
	_fit(cam)
	Layout.changed.connect(func(_m: String) -> void: _fit(cam))
	for i in Game.party.members.size():
		_picked.append(i < PICK_MAX)


## v0.5 portrait: the hall is zoomed to the screen width; the dialogue box spans the width at the bottom and the
## Popple pick (200 wide) is centred at full size, so the text stays readable.
## The master's lines from the dojo data (intro, or rematch when the badge is held), with the story line first.
func _build_lines() -> void:
	var m := run.master()
	var who := String(m.get("name", "Master")).to_upper()
	var lines: Dictionary = m.get("lines", {})
	var list: Array = lines.get("rematch", []) if run.rematch else lines.get("intro", [])
	if not run.rematch and run.floor_i == 0 and String(run.data.get("story", {}).get("pre", "")) != "":
		_lines.append([who, String(run.data["story"]["pre"])])
	if run.floor_i > 0 and not run.rematch:
		_lines.append([who, "Back again? %s waits." % String(run.stage().get("name", "The next floor"))])
	else:
		for l in list:
			_lines.append([who, String(l)])
	if run.dojo_id == "tide" and not run.rematch:
		_lines.append(["TSURUPIP", "Pii! Piii!"])
	if _lines.is_empty():
		_lines.append([who, "Show me how you fight beside your Popples."])
	_lines = _lines.slice(0, 4)
	var t := 2.3
	for l in _lines:
		LINE_TIMES.append(t)
		t += 1.2 + String(l[1]).length() * 0.035
	END_TIME = t + 0.4


func _draw_ladder() -> void:
	var c := _ladder
	var f := UITheme.font()
	var stages := run.stages()
	var h := 14.0 + stages.size() * 11.0
	c.draw_rect(Rect2(0, 0, 150, h + 4), Color(UITheme.INK, 0.78))
	c.draw_rect(Rect2(0, 0, 2, h + 4), UITheme.LANTERN)
	c.draw_string(f, Vector2(6, 11), run.display_name().to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	for i in stages.size():
		var st: Dictionary = stages[i]
		var y := 23.0 + i * 11.0
		var done := Game.flags.has(run.flag_for(i)) or (run.badge() != "" and Game.dojos_beaten.has(run.badge()))
		var cur := i == run.floor_i
		var mark := "*" if String(st.get("kind", "")) == "boss" else str(i + 1)
		var col := UITheme.GOLD if cur else (UITheme.HP if done else UITheme.MUTED)
		if cur:
			c.draw_rect(Rect2(4, y - 9, 142, 11), Color(UITheme.GOLD, 0.14))
		c.draw_string(f, Vector2(8, y), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)
		var nm := String(st.get("name", "Floor %d" % (i + 1)))
		c.draw_string(f, Vector2(20, y), nm.substr(0, 20), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)
		c.draw_string(f, Vector2(128, y), "OK" if done else (">" if cur else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)
	# the current floor's tip (stages[].tip): one plain hint under the ladder
	var tip := String(run.stage().get("tip", ""))
	if tip != "":
		var tl := _wrap(tip, 140)
		var ty := h + 6.0
		c.draw_rect(Rect2(0, ty, 150, 4.0 + tl.size() * 10.0), Color(UITheme.INK, 0.78))
		c.draw_rect(Rect2(0, ty, 2, 4.0 + tl.size() * 10.0), UITheme.GOLD)
		for i in tl.size():
			c.draw_string(f, Vector2(6, ty + 10.0 + i * 10.0), tl[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)


func _fit(cam: Camera2D) -> void:
	var vs := Layout.size()
	var fit_ui := CanvasLayer.new()  # only used to compute the zoom; the UI itself is not scaled
	Layout.fit_landscape(fit_ui, cam)
	fit_ui.free()
	_skip.position = Vector2(vs.x - 6 - UITheme.text_width(_skip.text), 4)
	_pick.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_pick.size = Vector2(480, 270)
	_pick.position = ((vs - Vector2(480, 270)) / 2.0).round()
	_box.queue_redraw()
	_pick.queue_redraw()


func _actor(sheet: Variant, pos: Vector2, bases: Array, d: String) -> AnimatedSprite2D:
	var shadow := Polygon2D.new()
	shadow.polygon = Hero._ellipse(8, 2)
	shadow.color = Color(0.1, 0.05, 0.16, 0.35)
	var s := AnimatedSprite2D.new()
	SheetLoader.apply_to(s, sheet)
	SheetLoader.play_dir(s, bases, d)
	s.position = pos
	s.z_index = int(pos.y)
	s.add_child(shadow)
	shadow.show_behind_parent = true
	add_child(s)
	return s


func _process(delta: float) -> void:
	_t += delta
	if _hero:
		_hero.z_index = int(_hero.position.y)
	if _phase == "talk":
		for i in LINE_TIMES.size():
			if _line < i and _t >= LINE_TIMES[i]:
				_line = i
				_shown = 0.0
		if _line >= 0:
			_shown += delta / 0.02
		if _t >= END_TIME:
			_to_pick()
		_box.queue_redraw()
	if Engine.get_process_frames() % 6 == 0:
		_hall.queue_redraw()
	if _phase == "pick":
		_pick.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed) or (event is InputEventJoypadButton and event.pressed)
	if not pressed:
		return
	if _phase == "talk":
		if _t > 0.15:
			get_viewport().set_input_as_handled()
			_to_pick()
		return
	if _phase != "pick":
		return
	var n := _picked.size()
	if event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		_cursor = (_cursor - 1 + n + 2) % (n + 2)
	elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		_cursor = (_cursor + 1) % (n + 2)
	elif event is InputEventKey and (event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_KP_ENTER):
		if _cursor == n + 1:
			_leave()
		else:
			_fight()
	elif event.is_action_pressed(&"confirm") or event.is_action_pressed(&"attack"):
		if _cursor == n:
			_fight()
		elif _cursor > n:
			_leave()
		else:
			_toggle(_cursor)
	elif event.is_action_pressed(&"cancel") or event.is_action_pressed(&"dodge"):
		_leave()
	get_viewport().set_input_as_handled()
	_pick.queue_redraw()


func _toggle(i: int) -> void:
	if _picked[i]:
		_picked[i] = false
	elif _count() < PICK_MAX:
		_picked[i] = true


func _count() -> int:
	return _picked.count(true)


var _skip: Label


func _to_pick() -> void:
	if _phase != "talk":
		return
	_phase = "pick"
	if _skip:
		_skip.visible = false
	_box.visible = false
	_hero.position.y = 186.0
	SheetLoader.play_dir(_hero, ["idle"], "ne")
	if Game.party.members.is_empty():
		_fight()
		return
	_pick.visible = true
	_cursor = _picked.size()  # on FIGHT: the default team is one press away


## "Not yet": bow out and go back outside the gate (Game.leave_dojo sets the gate cooldown).
func _leave() -> void:
	if _phase == "go":
		return
	_phase = "go"
	_pick.visible = false
	Game.dojo_run = null
	Game.leave_dojo()


func _fight() -> void:
	if _phase == "go":
		return
	_phase = "go"
	_pick.visible = false
	Game.battle_pick.clear()
	for i in _picked.size():
		if _picked[i]:
			Game.battle_pick.append(Game.party.members[i].uid)
	if Game.battle_pick.is_empty() and not Game.party.members.is_empty():
		Game.battle_pick.append(Game.party.members[0].uid)
	run.pick = Game.battle_pick.duplicate()
	var flash := ColorRect.new()
	flash.color = Color(1.0, 0.93, 0.78, 0.9)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(flash)
	create_tween().tween_property(flash, "color:a", 0.0, 0.18)
	var b := UITheme.label(("REMATCH!" if run.rematch else run.floor_label().to_upper()), UITheme.GOLD, 2)
	b.size = Vector2(480, 20)
	b.position = Vector2(0, 108)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui.add_child(b)
	await get_tree().create_timer(0.42).timeout
	Game.goto_scene(Game.BATTLE_SCENE, false)


# ---------- pick panel ----------

func _row_rect(i: int) -> Rect2:
	return Rect2(140, 54 + i * 22, 200, 20)


func _draw_pick() -> void:
	var c := _pick
	var f := UITheme.font()
	var n := _picked.size()
	var h := 54 + (n + 2) * 22 + 10
	c.draw_rect(Rect2(-600, -600, 1680, 1470), Color(UITheme.INK, 0.45))
	c.draw_style_box(UITheme.card(UITheme.LANTERN, 0.96), Rect2(128, 18, 224, h - 10))
	c.draw_string(f, Vector2(140, 34), "WHO FIGHTS BESIDE YOU?  %s" % run.floor_label().to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	c.draw_string(f, Vector2(140, 46), "PICK UP TO %d   (%d / %d)" % [PICK_MAX, _count(), mini(PICK_MAX, n)], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	for i in n:
		var p: Popple = Game.party.members[i]
		var r := _row_rect(i)
		var on := _picked[i]
		c.draw_rect(r, Color("3a3270") if i == _cursor else Color(UITheme.INK, 0.7))
		if i == _cursor:
			c.draw_rect(r, UITheme.GOLD, false, 1.0)
		# check box
		var cb := Rect2(r.position + Vector2(5, 5), Vector2(10, 10))
		c.draw_rect(cb, Color("1a1220"))
		c.draw_rect(cb, UITheme.EDGE, false, 1.0)
		if on:
			c.draw_rect(cb.grow(-2), UITheme.HP)
		var tex := SheetLoader.portrait(p.species.sprite_sheet if p.species.sprite_sheet != "" else "res://assets/sprites/v6/foxkit.png", p.species.height_px)
		c.draw_texture_rect(tex, Rect2(r.position + Vector2(20, 0), SheetLoader.portrait_size(tex)), false, Color.WHITE if on else Color(1, 1, 1, 0.45))
		c.draw_string(f, r.position + Vector2(46, 13), p.display_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER if on else UITheme.MUTED)
		c.draw_string(f, r.position + Vector2(118, 13), "LV %d" % p.level, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD if on else UITheme.MUTED)
		var hb := Rect2(r.position + Vector2(150, 8), Vector2(44, 4))
		c.draw_rect(hb, UITheme.INK)
		c.draw_rect(Rect2(hb.position, Vector2(hb.size.x * float(p.hp) / maxf(1, p.max_hp()), hb.size.y)), UITheme.HP if on else Color(UITheme.HP, 0.4))
	var fr := _row_rect(n)
	var sel := _cursor >= n
	c.draw_rect(fr, Color("6a3a2a") if sel else Color("4a2a24"))
	c.draw_rect(fr, UITheme.GOLD if sel else UITheme.LANTERN, false, 1.0)
	var label := "FIGHT!   (ENTER)"
	c.draw_string(f, fr.position + Vector2((fr.size.x - UITheme.text_width(label)) / 2.0, 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	var lr := _row_rect(n + 1)
	var lsel := _cursor == n + 1
	c.draw_rect(lr, Color("3a3270") if lsel else Color(UITheme.INK, 0.7))
	c.draw_rect(lr, UITheme.GOLD if lsel else UITheme.EDGE, false, 1.0)
	var ll := "NOT YET   (K)"
	c.draw_string(f, lr.position + Vector2((lr.size.x - UITheme.text_width(ll)) / 2.0, 13), ll, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER if lsel else UITheme.MUTED)
	c.draw_string(f, Vector2(140, lr.end.y + 12), "W/S MOVE   SPACE TOGGLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)


func _on_pick_input(event: InputEvent) -> void:
	# touch arrives as an emulated mouse click too: reading both toggled a row twice (v0.6 dojo)
	var pressed: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if not pressed or _phase != "pick":
		return
	for i in _picked.size() + 2:
		if _row_rect(i).has_point(event.position):
			_cursor = i
			if i == _picked.size() + 1:
				_leave()
			elif i == _picked.size():
				_fight()
			else:
				_toggle(i)
			_pick.queue_redraw()
			_pick.accept_event()
			return


# ---------- dialogue box ----------

func _wrap(s: String, max_w: int) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for w in s.split(" "):
		var t := w if cur == "" else cur + " " + w
		if UITheme.text_width(t) > max_w and cur != "":
			out.append(cur)
			cur = w
		else:
			cur = t
	if cur != "":
		out.append(cur)
	return out


func _draw_box() -> void:
	if _line < 0:
		return
	var c := _box
	var f := UITheme.font()
	var vs := Layout.size()
	var port := Layout.is_portrait()
	var by := vs.y - (100.0 if port else 66.0)  # box top (204 on 480x270)
	var bh := 82.0 if port else 58.0
	c.draw_style_box(UITheme.card(UITheme.LANTERN, 0.94), Rect2(12, by, vs.x - 24, bh))
	var who: String = _lines[_line][0]
	var tag_w := maxf(70.0, UITheme.text_width(who) + 14.0)
	c.draw_rect(Rect2(20, by - 8, tag_w, 12), Color("1a1220", 0.95))
	c.draw_rect(Rect2(20, by - 8, tag_w, 12), Color(UITheme.LANTERN, 0.8), false, 1.0)
	c.draw_string(f, Vector2(26, by + 2), who, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD if who != "TSURUPIP" else Color("bfe8ff"))
	var lines := _wrap(String(_lines[_line][1]), int(vs.x - 48))
	var left := int(_shown)
	for j in lines.size():
		var s := lines[j].substr(0, maxi(0, left))
		left -= lines[j].length()
		c.draw_string(f, Vector2(24, by + 18 + j * 12), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)


# ---------- the hall, painted in code at 1:1 ----------

func _paint_hall() -> void:
	var g := _hall
	var W := 480.0
	var cx := 240.0
	g.draw_rect(Rect2(0, 0, W, 128), Color("2e1c28"))
	for x in range(0, 480, 12):
		g.draw_rect(Rect2(x, 0, 11, 128), Color("342030") if x % 24 else Color("2a1824"))
		g.draw_rect(Rect2(x + 11, 0, 1, 128), Color("1e1220"))
	g.draw_rect(Rect2(0, 0, W, 10), Color("4a2a24"))
	g.draw_rect(Rect2(0, 8, W, 3), Color("6a3a2a"))
	g.draw_rect(Rect2(0, 34, W, 6), Color("4a2a24"))
	g.draw_rect(Rect2(0, 34, W, 1), Color("7a4a30"))
	for sx in [cx - 196, cx - 132, cx + 84, cx + 148]:
		g.draw_rect(Rect2(sx - 1, 44, 50, 80), Color("1e1220"))
		g.draw_rect(Rect2(sx, 45, 48, 78), Color("f0c890"))
		g.draw_rect(Rect2(sx, 45, 48, 26), Color("f8dcaa"))
		for x in range(int(sx), int(sx) + 49, 12):
			g.draw_rect(Rect2(x, 45, 1, 78), Color("8a5a3a"))
		for y in range(45, 124, 13):
			g.draw_rect(Rect2(sx, y, 48, 1), Color("8a5a3a"))
	# alcove with the wave scroll
	g.draw_rect(Rect2(cx - 34, 42, 68, 84), Color("1e1220"))
	g.draw_rect(Rect2(cx - 32, 44, 64, 82), Color("3e2a34"))
	g.draw_rect(Rect2(cx - 12, 50, 24, 56), Color("f3e2c0"))
	g.draw_rect(Rect2(cx - 14, 48, 28, 3), Color("6a3a2a"))
	g.draw_rect(Rect2(cx - 14, 105, 28, 3), Color("6a3a2a"))
	for i in 18:
		g.draw_rect(Rect2(cx - 9 + i, 78 + round(sin(i / 2.2) * 3), 1, 2), Color("3a5a9a"))
	for i in 14:
		g.draw_rect(Rect2(cx - 7 + i, 88 + round(sin(i / 2.0 + 1) * 2), 1, 1), Color("3a5a9a"))
	g.draw_rect(Rect2(cx - 3, 58, 6, 6), Color("b84a3a"))
	g.draw_rect(Rect2(cx - 30, 116, 60, 10), Color("5a3a2a"))
	g.draw_rect(Rect2(cx - 30, 116, 60, 1), Color("7a4a30"))
	# floor planks, taller toward the viewer
	var y := 128
	var hgt := 6
	var row := 0
	while y < 270:
		g.draw_rect(Rect2(0, y, W, hgt), Color("6a4434") if row % 2 else Color("74503c"))
		g.draw_rect(Rect2(0, y, W, 1), Color("4a2e26"))
		var x := (row * 37) % 60
		while x < 480:
			g.draw_rect(Rect2(x, y, 1, hgt), Color("4a2e26"))
			x += 60 + row * 4
		y += hgt
		hgt = mini(20, hgt + 2)
		row += 1
	# tatami runner toward the master
	g.draw_colored_polygon(PackedVector2Array([Vector2(cx - 30, 132), Vector2(cx + 30, 132), Vector2(cx + 70, 270), Vector2(cx - 70, 270)]), Color("3e2c20"))
	g.draw_colored_polygon(PackedVector2Array([Vector2(cx - 27, 133), Vector2(cx + 27, 133), Vector2(cx + 66, 270), Vector2(cx - 66, 270)]), Color("b8a470"))
	for yy in range(136, 270, 3):
		var w := 27.0 + (yy - 133) * (39.0 / 137.0)
		g.draw_rect(Rect2(round(cx - w), yy, round(w * 2), 1), Color("a89460"))
	# warm pools under the candles, lavender toward the top (dusk)
	var flick := 0.8 + 0.2 * roundf(sin(_t * 11.0) * 2.0) / 2.0
	for p in [Vector2(cx - 120, 160), Vector2(cx + 120, 160), Vector2(cx - 150, 236), Vector2(cx + 150, 236)]:
		g.draw_set_transform(p, 0.0, Vector2(2.6, 1.0))
		for k in 3:
			g.draw_circle(Vector2.ZERO, 18.0 - k * 5.0, Color(1.0, 0.75, 0.4, 0.07 * flick))
		g.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for yy in range(0, 270, 6):
		g.draw_rect(Rect2(0, yy, W, 6), Color(0.45, 0.38, 0.7, 0.16 * (1.0 - yy / 270.0)))
	for p in [Vector2(cx - 120, 150), Vector2(cx + 120, 150), Vector2(cx - 150, 226), Vector2(cx + 150, 226)]:
		_candle(g, p, flick)


func _candle(g: CanvasItem, p: Vector2, flick: float) -> void:
	var x := p.x
	var y := p.y
	g.draw_rect(Rect2(x - 4, y - 1, 9, 2), Color("1e1220"))
	g.draw_rect(Rect2(x - 1, y - 18, 3, 18), Color("3a2420"))
	g.draw_rect(Rect2(x - 4, y - 20, 9, 2), Color("6a3a2a"))
	g.draw_rect(Rect2(x - 1, y - 26, 3, 6), Color("f3e2c0"))
	for k in 4:
		g.draw_circle(Vector2(x + 0.5, y - 28), 14.0 - k * 3.0, Color(1.0, 0.8, 0.45, 0.08 * flick))
	g.draw_rect(Rect2(x, y - 30, 1, 4), Color("ffd27a"))
	g.draw_rect(Rect2(x, y - 28, 1, 2), Color("fff3c8"))


func _paint_fg() -> void:
	var g := _fg
	var cx := 240.0
	for px in [cx - 210, cx + 202]:
		g.draw_rect(Rect2(px, 30, 10, 240), Color("4a2620"))
		g.draw_rect(Rect2(px + 1, 30, 2, 240), Color("7a3a2a"))
	g.draw_rect(Rect2(cx - 82, 214, 7, 56), Color("8a2e24"))
	g.draw_rect(Rect2(cx + 22, 214, 7, 56), Color("8a2e24"))
	g.draw_rect(Rect2(cx - 81, 214, 2, 56), Color("b8443a"))
	g.draw_rect(Rect2(cx + 23, 214, 2, 56), Color("b8443a"))
	g.draw_rect(Rect2(cx - 92, 206, 132, 6), Color("2e1c28"))
	g.draw_rect(Rect2(cx - 88, 212, 124, 4), Color("8a2e24"))
	g.draw_rect(Rect2(cx - 88, 212, 124, 1), Color("b8443a"))
	for i in 6:
		g.draw_rect(Rect2(-5, -5, 490, 280), Color("1a1220", 0.12 + i * 0.05), false, 10.0)
	g.draw_rect(Rect2(0, 0, 480, 6), Color("1a1220", 0.35))
	g.draw_rect(Rect2(0, 264, 480, 6), Color("1a1220", 0.35))
