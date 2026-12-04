class_name GameMenu
extends CanvasLayer
## In-world menus that pause the field: the Popple Scroll (Tab), the bag (I) and the pause menu (Esc).
## Scroll tabs: Popples, Bond, Skills, Dojos, Journey (SYSTEMS-v0.1 + the Phaser v4.1 ScrollMenu).
## Skills: Q / E / F pick a slot, W / S pick a learned skill, J / Space / Enter equips it (Kingdom Hearts-style deck:
## a short list of slots on the left, the learned pool on the right, details below; structure only, original look).
## Keys: A / D change tab, W / S move, J / Space / Enter confirm, K / Esc / Tab close. Mouse and touch: tap.

signal closed

const TABS := ["Popples", "Bond", "Skills", "Dojos", "Journey"]
const PAPER := Color("f3e2c0")
const PAPER_HI := Color("fff3dc")
const INK := Color("2a1a2a")
const INK_SOFT := Color("6a4a5a")
const RED := Color("b8443a")
const SCROLL_SPECIES := ["foxkit", "froggle", "ripplet", "dipdot", "kindlit", "koiloo", "gillbub"]

var mode := ""  ## scroll | bag | pause
var tab := 0
var sel := 0
var slot := 0
var _rows: Array = []  ## [{text, sub, color, act: Callable}]
var _bag_item := ""  ## picking a target for this item
var _root: Control
var _panel: Control
var _content: Control
var _msg := ""
var _msg_t := 0.0


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UITheme.get_theme()
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.07, 0.125, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	_panel = Control.new()
	_panel.position = Vector2(36, 18)
	_panel.size = Vector2(408, 234)
	_panel.draw.connect(_draw_panel)
	_panel.gui_input.connect(_on_panel_input)
	_root.add_child(_panel)
	_content = Control.new()
	_content.size = _panel.size
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.draw.connect(_draw_content)
	_panel.add_child(_content)


func is_open() -> bool:
	return _root.visible


func open(p_mode: String) -> void:
	mode = p_mode
	sel = 0
	_bag_item = ""
	if mode == "scroll":
		sel = 0
	_root.visible = true
	get_tree().paused = true
	_rebuild()
	_panel.modulate.a = 0.0
	_panel.position.y = 26
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.15)
	tw.tween_property(_panel, "position:y", 18.0, 0.15)


func close() -> void:
	_root.visible = false
	get_tree().paused = false
	closed.emit()


func _say(t: String) -> void:
	_msg = t
	_msg_t = 2.0


func _process(delta: float) -> void:
	if _msg_t > 0.0:
		_msg_t -= delta
		_content.queue_redraw()


# ---------- rows per mode / tab ----------

func _rebuild() -> void:
	_rows.clear()
	match mode:
		"pause":
			_rows = [
				{"text": "Resume", "act": close},
				{"text": "Save game", "act": func() -> void: _say("Saved." if Game.save_game() else "Could not save.")},
				{"text": "Load game", "act": func() -> void:
					if Game.has_save():
						close()
						Game.load_game()
					else:
						_say("No save yet.")},
				{"text": "Popple Scroll", "act": func() -> void: open("scroll")},
				{"text": "Bag", "act": func() -> void: open("bag")},
				{"text": "Title screen", "act": func() -> void:
					close()
					Game.goto_scene(Game.TITLE_SCENE, false)},
			]
		"bag":
			if _bag_item == "":
				for it in Game.bag.list():
					var id: String = it["id"]
					_rows.append({"text": "%s  x%d" % [it["def"]["name"], it["count"]], "sub": it["def"]["desc"],
						"act": func() -> void:
							_bag_item = id
							sel = 0
							_rebuild()})
				if _rows.is_empty():
					_rows.append({"text": "The bag is empty.", "color": INK_SOFT})
			else:
				var hero := get_tree().get_first_node_in_group(&"player") as Hero
				if hero:
					_rows.append({"text": "%s  HP %d/%d" % [Game.hero_name(), hero.hp, hero.max_hp], "act": func() -> void:
						var n := Game.bag.use(_bag_item, hero.hp, hero.max_hp)
						hero.hp += n
						_after_item(Game.hero_name(), n)})
				for p in Game.party.members:
					var pp: Popple = p
					_rows.append({"text": "%s  HP %d/%d" % [pp.display_name(), pp.hp, pp.max_hp()], "act": func() -> void:
						var n := Game.bag.use(_bag_item, pp.hp, pp.max_hp())
						pp.hp += n
						_after_item(pp.display_name(), n)})
		"scroll":
			match TABS[tab]:
				"Popples":
					for sp in SCROLL_SPECIES:
						var s := Game.db.get_species(StringName(sp))
						if s == null:
							continue
						var partner: bool = sp in ["foxkit", "froggle"]
						var status := "PARTNER" if partner else ("CONTRACTED" if Game.contracted.has(sp) else ("SEEN" if Game.seen_species.has(sp) else "???"))
						var known: bool = Game.seen_species.has(sp) or partner
						_rows.append({"text": (s.display_name if known else "???"), "sub": "%s   %s   knowledge %d%%" % [status, s.element_names() if known else "?", Game.knowledge.get_k(sp) if not partner else 100],
							"color": INK if known else INK_SOFT})
				"Bond":
					for i in Game.party.members.size():
						var p: Popple = Game.party.members[i]
						var out := Game.party.is_out(p)
						_rows.append({"text": "%s  Lv %d  %s" % [p.display_name(), p.level, "OUT" if out else "RESTING"],
							"sub": "bond %d  %s   HP %d/%d" % [int(p.bond), Contract.mood_of(p.bond), p.hp, p.max_hp()], "bond": p.bond,
							"act": func() -> void:
								Game.party.promote(p)
								_say("%s is out with you." % p.display_name())
								_rebuild()})
					for p in Game.party.harvest:
						_rows.append({"text": "%s  Lv %d  HARVEST" % [p.display_name(), p.level], "color": INK_SOFT})
				"Skills":
					for s in SkillDB.for_class(Game.hero_class):
						var sd: SkillData = s
						_rows.append({"text": sd.display_name, "skill": sd, "act": func() -> void: _equip(sd)})
				"Dojos":
					var beaten := Game.dojos_beaten.has("tide")
					_rows.append({"text": "Tide Dojo, Suiren", "sub": ("Seal earned. Master Kaito" if beaten else "Not yet beaten. Master Kaito"), "seal": beaten})
				"Journey":
					var t := int(Game.region_time)
					_rows = [
						{"text": "Suiren docks", "sub": "%d%% explored   %d:%02d in the region" % [Game.exploration.percent(), t / 60, t % 60]},
						{"text": "Popples calmed  %d" % Game.calmed},
						{"text": "Contracts  %d" % Game.contracted.size()},
						{"text": "Essence  %d / %d" % [int(Game.essence), int(Contract.ESSENCE["max"])]},
						{"text": "Petals  %d" % Game.bag.petals},
						{"text": "Play time  %d:%02d" % [int(Game.play_time) / 60, int(Game.play_time) % 60]},
					]
	sel = clampi(sel, 0, maxi(0, _rows.size() - 1))
	_content.queue_redraw()
	_panel.queue_redraw()


func _after_item(who: String, n: int) -> void:
	_say("%s recovers %d HP." % [who, n] if n > 0 else "It would have no effect.")
	if Game.bag.count(_bag_item) <= 0:
		_bag_item = ""
	_rebuild()


func _equip(sd: SkillData) -> void:
	var cur := Game.equipped.find(sd.id)
	if cur >= 0 and cur != slot:
		Game.equipped[cur] = Game.equipped[slot]
	Game.equipped[slot] = sd.id
	_say("%s set to %s." % [sd.display_name, ["Q", "E", "F"][slot]])
	_rebuild()


# ---------- input ----------

func _unhandled_input(event: InputEvent) -> void:
	if not is_open() or not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if not event.is_pressed() or event.is_echo():
		return
	var handled := true
	if event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		sel = posmod(sel - 1, maxi(1, _rows.size()))
	elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		sel = posmod(sel + 1, maxi(1, _rows.size()))
	elif mode == "scroll" and (event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left")):
		_set_tab(tab - 1)
	elif mode == "scroll" and (event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right")):
		_set_tab(tab + 1)
	elif mode == "scroll" and TABS[tab] == "Skills" and event.is_action_pressed(&"skill_1"):
		slot = 0
	elif mode == "scroll" and TABS[tab] == "Skills" and event.is_action_pressed(&"skill_2"):
		slot = 1
	elif mode == "scroll" and TABS[tab] == "Skills" and event.is_action_pressed(&"skill_3"):
		slot = 2
	elif event.is_action_pressed(&"attack") or event.is_action_pressed(&"confirm"):
		_activate(sel)
	elif event.is_action_pressed(&"dodge") or event.is_action_pressed(&"cancel") or event.is_action_pressed(&"scroll") or event.is_action_pressed(&"bag"):
		if mode == "bag" and _bag_item != "":
			_bag_item = ""
			_rebuild()
		else:
			close()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
		_content.queue_redraw()
		_panel.queue_redraw()


func _set_tab(t: int) -> void:
	tab = posmod(t, TABS.size())
	sel = 0
	_rebuild()


func _activate(i: int) -> void:
	if i < 0 or i >= _rows.size():
		return
	var r: Dictionary = _rows[i]
	if r.has("act"):
		(r["act"] as Callable).call()


func _on_panel_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
	if not pressed:
		return
	var p: Vector2 = event.position
	if Rect2(_panel.size.x - 22, 2, 20, 14).has_point(p):
		close()
		return
	if mode == "scroll":
		for i in TABS.size():
			if _tab_rect(i).has_point(p):
				_set_tab(i)
				return
		if TABS[tab] == "Skills":
			for i in 3:
				if _slot_rect(i).has_point(p):
					slot = i
					_content.queue_redraw()
					return
	for i in _rows.size():
		if _row_rect(i).has_point(p):
			if sel == i:
				_activate(i)
			sel = i
			_content.queue_redraw()
			return


# ---------- layout / drawing ----------

func _tab_rect(i: int) -> Rect2:
	return Rect2(14 + i * 76, 8, 72, 14)


func _list_origin() -> Vector2:
	if mode == "scroll" and TABS[tab] == "Skills":
		return Vector2(150, 34)
	if mode == "scroll":
		return Vector2(20, 34)
	return Vector2(76, 44)  # pause menu and bag rows: same origin for drawing and hit testing


func _row_h() -> int:
	return 22 if mode == "scroll" or mode == "bag" else 16


func _row_rect(i: int) -> Rect2:
	var o := _list_origin()
	var w := 240.0 if (mode == "scroll" and TABS[tab] == "Skills") else (_panel.size.x - 40.0 if mode == "scroll" else 256.0)
	# match the highlight drawn in _draw_content (starts 6 px left, 2 px up)
	return Rect2(o + Vector2(-6, i * _row_h() - 2), Vector2(w, _row_h() - 2))


func _slot_rect(i: int) -> Rect2:
	return Rect2(16, 42 + i * 44, 120, 38)


func _draw_panel() -> void:
	var c := _panel
	var s := c.size
	if mode == "scroll":
		# rolled scroll: paper body, wooden rods top and bottom, ink border
		c.draw_rect(Rect2(0, 4, s.x, s.y - 8), INK)
		c.draw_rect(Rect2(1, 5, s.x - 2, s.y - 10), PAPER)
		c.draw_rect(Rect2(1, 5, s.x - 2, 2), PAPER_HI)
		for y in [0.0, s.y - 7.0]:
			c.draw_rect(Rect2(-6, y, s.x + 12, 7), Color("4a2620"))
			c.draw_rect(Rect2(-6, y + 1, s.x + 12, 2), Color("7a3a2a"))
			c.draw_rect(Rect2(-9, y - 1, 5, 9), Color("2e1c28"))
			c.draw_rect(Rect2(s.x + 4, y - 1, 5, 9), Color("2e1c28"))
	else:
		c.draw_style_box(UITheme.card(UITheme.LANTERN, 0.96), Rect2(Vector2(60, 20), s - Vector2(120, 40)))


func _text(t: String, p: Vector2, col: Color, scale: int = 1, ink := true) -> void:
	_content.draw_string(UITheme.ink_font() if ink else UITheme.font(), p + Vector2(0, 8 * scale), t.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9 * scale, col)


func _draw_content() -> void:
	var c := _content
	var ink := mode == "scroll"
	var fg := INK if ink else UITheme.PAPER
	var soft := INK_SOFT if ink else UITheme.MUTED
	if mode == "scroll":
		for i in TABS.size():
			var r := _tab_rect(i)
			var on := i == tab
			c.draw_rect(r, Color(INK, 0.9) if on else Color(INK, 0.08))
			_text(TABS[i], r.position + Vector2((r.size.x - UITheme.text_width(TABS[i])) / 2.0, 3), PAPER_HI if on else INK)
		_text("X", Vector2(_panel.size.x - 16, 6), RED)
		_text("A / D  TAB    W / S  PICK    J  SELECT    K  CLOSE", Vector2(20, _panel.size.y - 20), INK_SOFT)
	else:
		var title := "Bag" if mode == "bag" else "Paused"
		if mode == "bag" and _bag_item != "":
			title = "Use %s on" % Bag.ITEMS[_bag_item]["name"]
		_text(title, Vector2(76, 28), UITheme.GOLD, 1, false)
		if mode == "bag":
			_text("Petals %d" % Game.bag.petals, Vector2(260, 28), UITheme.XP, 1, false)
	if mode == "scroll" and TABS[tab] == "Skills":
		_draw_skills()
	else:
		var o := _list_origin()
		for i in _rows.size():
			var r: Dictionary = _rows[i]
			var y := o.y + i * _row_h()
			var on := i == sel
			if on:
				c.draw_rect(Rect2(o.x - 6, y - 2, (_panel.size.x - 40.0) if ink else 256.0, _row_h() - 2), Color(INK, 0.12) if ink else Color(UITheme.LANTERN, 0.18))
				_text(">", Vector2(o.x - 4, y), RED if ink else UITheme.GOLD, 1, ink)
			_text(String(r.get("text", "")), Vector2(o.x + 6, y), r.get("color", fg), 1, ink)
			if r.has("sub"):
				_text(String(r["sub"]), Vector2(o.x + 6, y + 10), soft, 1, ink)
			if r.has("bond"):
				var bx := o.x + 250
				c.draw_rect(Rect2(bx, y + 2, 80, 5), Color(INK, 0.8))
				c.draw_rect(Rect2(bx + 1, y + 3, 78.0 * float(r["bond"]) / 100.0, 3), Color("d8607a") if float(r["bond"]) >= Contract.BOND["low"] else Color("8a7a8a"))
			if r.has("seal"):
				var sc := Vector2(o.x + 300, y + 8)
				c.draw_circle(sc, 9, RED if r["seal"] else Color(INK, 0.15))
				c.draw_arc(sc, 9, 0, TAU, 16, INK, 1.0)
				for k in 7:
					c.draw_rect(Rect2(sc + Vector2(-5 + k * 1.5, round(sin(k) * 2.0)), Vector2(1, 1)), PAPER_HI if r["seal"] else Color(INK, 0.3))
		if mode == "scroll" and TABS[tab] == "Bond":
			_text("Essence %d / %d    J  bring to the front" % [int(Game.essence), int(Contract.ESSENCE["max"])], Vector2(20, _panel.size.y - 32), INK_SOFT)
	if _msg_t > 0.0:
		var w := UITheme.text_width(_msg) + 12
		var p := Vector2((_panel.size.x - w) / 2.0, _panel.size.y - 52)
		c.draw_rect(Rect2(p, Vector2(w, 14)), Color(UITheme.INK, 0.9))
		c.draw_string(UITheme.font(), p + Vector2(6, 11), _msg.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)


func _draw_skills() -> void:
	var c := _content
	_text("Equipped", Vector2(16, 30), INK_SOFT)
	var keys := ["Q", "E", "F"]
	for i in 3:
		var r := _slot_rect(i)
		var on := i == slot
		c.draw_rect(r, Color(INK, 0.9) if on else Color(INK, 0.1))
		c.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, 1)), Color(UITheme.LANTERN, 0.8) if on else Color(INK, 0.2))
		var sd := Game.skill(i)
		var kc := r.position + Vector2(12, 19)
		c.draw_circle(kc, 9, Color("2b2a55"))
		if sd:
			SkillIcon.draw(c, sd.kind, kc, 6.0, sd.icon_color)
			_text(sd.display_name, r.position + Vector2(26, 8), PAPER_HI if on else INK)
		_text(keys[i], r.position + Vector2(26, 20), UITheme.GOLD if on else RED)
	_text("Learned", Vector2(150, 24), INK_SOFT)
	for i in _rows.size():
		var sd: SkillData = _rows[i]["skill"]
		var r := _row_rect(i)
		var on := i == sel
		var eq := Game.equipped.find(sd.id)
		c.draw_rect(r, Color(INK, 0.14) if on else Color(INK, 0.04))
		if on:
			_text(">", r.position + Vector2(-8, 6), RED)
		c.draw_circle(r.position + Vector2(10, 10), 8, Color("2b2a55"))
		SkillIcon.draw(c, sd.kind, r.position + Vector2(10, 10), 5.5, sd.icon_color)
		_text(sd.display_name, r.position + Vector2(24, 2), INK)
		_text("CD %ds   SP %d" % [int(sd.cooldown), sd.sp_cost], r.position + Vector2(24, 11), INK_SOFT)
		if eq >= 0:
			_text(keys[eq], r.position + Vector2(r.size.x - 12, 6), RED)
	if sel < _rows.size():
		var sd: SkillData = _rows[sel]["skill"]
		var box := Rect2(150, 36 + _rows.size() * 22 + 4, 240, 40)
		c.draw_rect(box, Color(INK, 0.06))
		var words := sd.description.to_upper().split(" ")
		var line := ""
		var y := box.position.y + 3
		for w in words:
			if UITheme.text_width(line + " " + w) > box.size.x - 10:
				_text(line, Vector2(box.position.x + 5, y), INK)
				y += 10
				line = w
			else:
				line = w if line == "" else line + " " + w
		_text(line, Vector2(box.position.x + 5, y), INK)
	_text("Q / E / F  SLOT    W / S  SKILL    J  EQUIP", Vector2(16, 178), INK_SOFT)
