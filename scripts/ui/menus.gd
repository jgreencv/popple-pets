class_name GameMenu
extends CanvasLayer
## In-world menus that pause the field: the Popple Scroll (Tab), the bag (I) and the pause menu (Esc).
## Scroll tabs: Hero, Popples, Bond, Skills, Gear, Dojos, Journey (SYSTEMS-v0.1 + the Phaser v4.1 ScrollMenu).
## Hero (v0.4a): level, XP, class, race, output, Resonance, stats and the locked level-60+ milestone tiers.
## Skills (v0.4): a board of skill cards (icon, element, cooldown, power, I-II-III evolution track). Drag a card
## onto a Q / E / F slot with the mouse or finger; keyboard / pad: W / S pick a card, Q / E / F equip it, J evolves
## a ready skill, 1 / 2 (pad: left trigger) swap between the two saved loadouts (out of combat only).
## Gear (v0.3): the equipped Resonance Gear set, per-element progress, free attuning, and switching to a carried
## set by feeding the equipped one into it.
## Keys: A / D change tab, W / S move, J / Space / Enter confirm, K / Esc / Tab close. Mouse and touch: tap.

signal closed

const TABS := ["Hero", "Popples", "Bond", "Skills", "Gear", "Dojos", "Journey"]
const GEAR_ELEMENTS := [Elements.Type.WATER, Elements.Type.FIRE, Elements.Type.PLANT, Elements.Type.EARTH, Elements.Type.WIND,
	Elements.Type.LIGHTNING, Elements.Type.FROST, Elements.Type.LIGHT, Elements.Type.SHADOW]
const PAPER := Color("f3e2c0")
const PAPER_HI := Color("fff3dc")
const INK := Color("2a1a2a")
const INK_SOFT := Color("6a4a5a")
const RED := Color("b8443a")
const SCROLL_SPECIES := ["foxkit", "froggle", "ripplet", "dipdot", "kindlit", "koiloo", "gillbub"]

var mode := ""  ## scroll | bag | pause
var tab := 0
var sel := 0
var _top := 0  ## Gear tab: first visible row (the list scrolls)
const GEAR_VISIBLE := 10  ## Gear rows that fit above the footer
var slot := 0
var _rows: Array = []  ## [{text, sub, color, act: Callable}]
var _bag_item := ""  ## picking a target for this item
var _root: Control
var _panel: Control
var _content: Control
var _msg := ""
var _msg_t := 0.0
## Skills board: mouse hover / drag-and-drop state
var _hover := -1  ## card index under the mouse
var _hover_slot := -1
var _press_pos := Vector2.INF
var _drag_id: StringName = &""
var _drag_from := -1  ## slot the drag started on (-1 = a board card)
var _dragging := false
var _mouse := Vector2.ZERO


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
	_top = 0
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
				{"text": "Controls  (H)", "act": func() -> void: Help.toggle()},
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
						var status := "Partner" if partner else ("Contracted" if Game.contracted.has(sp) else ("Seen" if Game.seen_species.has(sp) else "???"))
						var known: bool = Game.seen_species.has(sp) or partner
						_rows.append({"text": (s.display_name if known else "???"), "sub": "%s   %s   knowledge %d%%" % [status, s.element_names() if known else "?", Game.knowledge.get_k(sp) if not partner else 100],
							"color": INK if known else INK_SOFT})
				"Bond":
					for i in Game.party.members.size():
						var p: Popple = Game.party.members[i]
						var out := Game.party.is_out(p)
						_rows.append({"text": "%s  Lv %d  %s" % [p.display_name(), p.level, "Out" if out else "Resting"],
							"sub": "bond %d  %s   HP %d/%d" % [int(p.bond), Contract.mood_of(p.bond), p.hp, p.max_hp()], "bond": p.bond,
							"act": func() -> void:
								Game.party.promote(p)
								_say("%s is out with you." % p.display_name())
								_rebuild()})
					for p in Game.party.harvest:
						_rows.append({"text": "%s  Lv %d  Harvest" % [p.display_name(), p.level], "color": INK_SOFT})
					for p in Game.stable:
						var mid := String(p.species.id)
						var tag := "  (test)" if Game.test_mounts.has(mid) else ""
						_rows.append({"text": "%s  Lv %d  Mount%s" % [p.display_name(), p.level, tag],
							"sub": ("#%d  " % MountRules.num_of(mid) if MountRules.num_of(mid) > 0 else "") + "%s   M summons it" % MountRules.role_text(mid), "color": INK})
				"Hero":
					pass
				"Skills":
					for id in SkillProgress.board(Game.hero_class):
						var sd := SkillDB.get_skill(id)
						if sd == null:
							continue
						var lv := SkillProgress.learn_level(Game.hero_class, id)
						_rows.append({"text": sd.display_name, "skill": sd, "locked": lv > Game.hero_level, "learn": lv,
							"act": func() -> void: _card_confirm(sd)})
				"Gear":
					var g := Game.gear
					_rows.append({"text": "Attune: auto", "gear_auto": true, "act": func() -> void:
						g.attune(GearSet.AUTO)
						Events.gear_changed.emit()
						_say("Attuned to the strongest element.")
						_rebuild()})
					for el in GEAR_ELEMENTS:
						var e: int = el
						_rows.append({"text": Elements.name_of(e), "gear_el": e, "act": func() -> void:
							g.attune(e)
							Events.gear_changed.emit()
							_say("Attuned to %s (free)." % Elements.name_of(e))
							_rebuild()})
					for i in Game.gear_bag.size():
						var bi: int = i
						var b: GearSet = Game.gear_bag[i]
						_rows.append({"text": "Feed into %s %s" % [b.rarity_name(), b.display_name], "gear_set": b, "act": func() -> void:
							var old := Game.gear.display_name
							var got := Game.switch_gear(bi)
							var parts: PackedStringArray = []
							for k in got:
								parts.append("%s +%d" % [Elements.name_of(int(k)), int(round(float(got[k])))])
							_say("Fed %s: %s" % [old, ", ".join(parts) if not parts.is_empty() else "no Resonance yet"])
							_rebuild()})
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


func _equip(sd: SkillData, to_slot: int = -1) -> void:
	if to_slot >= 0:
		slot = to_slot
	var lv := SkillProgress.learn_level(Game.hero_class, sd.id)
	if lv > Game.hero_level:
		_say("%s is learned at Lv %d." % [sd.display_name, lv])
		return
	if not Game.equip_skill(slot, sd.id):
		_say("Skills can only be changed out of combat.")
		return
	_say("%s set to %s." % [sd.display_name, ["Q", "E", "F"][slot]])
	_rebuild()


## J / Enter / a second tap on a card: evolve it when ready, otherwise equip it to the selected slot.
func _card_confirm(sd: SkillData) -> void:
	if Game.skill_progress.can_evolve(sd.id, Game.hero_level):
		if Game.evolve_skill(sd.id):
			_say("%s evolved to %s!" % [sd.display_name, SkillProgress.roman(Game.skill_progress.get_stage(sd.id))])
		_rebuild()
		return
	_equip(sd)


func _swap_loadout(i: int) -> void:
	if i == Game.loadouts.active:
		return
	if Game.select_loadout(i):
		_say("Loadout %d" % (i + 1))
	else:
		_say("Loadouts swap out of combat only.")
	_rebuild()


func _skills_tab() -> bool:
	return mode == "scroll" and TABS[tab] == "Skills"


# ---------- input ----------

func _unhandled_input(event: InputEvent) -> void:
	if not is_open() or not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventJoypadMotion and not (_skills_tab() and event.axis == JOY_AXIS_TRIGGER_LEFT):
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
	elif _skills_tab() and (event.is_action_pressed(&"skill_1") or event.is_action_pressed(&"skill_2") or event.is_action_pressed(&"skill_3")):
		var k := 0 if event.is_action_pressed(&"skill_1") else (1 if event.is_action_pressed(&"skill_2") else 2)
		if sel < _rows.size():
			_equip(_rows[sel]["skill"], k)
		else:
			slot = k
	elif _skills_tab() and event is InputEventKey and (event.physical_keycode == KEY_1 or event.physical_keycode == KEY_2):
		_swap_loadout(0 if event.physical_keycode == KEY_1 else 1)
	elif _skills_tab() and event is InputEventJoypadMotion and event.axis == JOY_AXIS_TRIGGER_LEFT and event.axis_value > 0.6:
		_swap_loadout(1 - Game.loadouts.active)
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
		_keep_sel_visible()
		get_viewport().set_input_as_handled()
		_content.queue_redraw()
		_panel.queue_redraw()


func _set_tab(t: int) -> void:
	tab = posmod(t, TABS.size())
	sel = 0
	_top = 0
	_rebuild()


func _activate(i: int) -> void:
	if i < 0 or i >= _rows.size():
		return
	var r: Dictionary = _rows[i]
	if r.has("act"):
		(r["act"] as Callable).call()


func _is_gear_list() -> bool:
	return mode == "scroll" and TABS[tab] == "Gear"


func _max_top() -> int:
	return maxi(0, _rows.size() - GEAR_VISIBLE) if _is_gear_list() else 0


func _scroll_list(d: int) -> void:
	_top = clampi(_top + d, 0, _max_top())
	_content.queue_redraw()


func _keep_sel_visible() -> void:
	if not _is_gear_list():
		_top = 0
		return
	if sel < _top:
		_top = sel
	elif sel >= _top + GEAR_VISIBLE:
		_top = sel - GEAR_VISIBLE + 1
	_top = clampi(_top, 0, _max_top())


func _arrow_rect(up: bool) -> Rect2:
	var o := _list_origin()
	var y := o.y - 13 if up else o.y + GEAR_VISIBLE * _row_h() - 1
	return Rect2(o.x + 150, y, 40, 12)


func _on_panel_input(event: InputEvent) -> void:
	if _skills_tab() and _skills_pointer(event):
		return
	if event is InputEventMouseButton and event.pressed and _is_gear_list():
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_scroll_list(-1)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scroll_list(1)
			return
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
		if _is_gear_list() and _max_top() > 0:
			if _top > 0 and _arrow_rect(true).has_point(p):
				_scroll_list(-3)
				return
			if _top < _max_top() and _arrow_rect(false).has_point(p):
				_scroll_list(3)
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

## Skills board pointer input: hover, tap to select, tap again to evolve / equip, drag a card (or a slot) onto
## a slot. Mouse and touch share the path. Returns true when the event was used.
func _skills_pointer(event: InputEvent) -> bool:
	var p := Vector2.INF
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		p = event.position
		_mouse = p
		_hover = _card_at(p)
		_hover_slot = _slot_at(p)
		if _drag_id != &"" and not _dragging and p.distance_to(_press_pos) > 4.0:
			_dragging = true
		_content.queue_redraw()
		return true
	var down: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed)
	var up: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed) or (event is InputEventScreenTouch and not event.pressed)
	if not down and not up:
		return false
	p = event.position
	_mouse = p
	if down:
		for i in Loadouts.COUNT:
			if _chip_rect(i).has_point(p):
				_swap_loadout(i)
				return true
		var ci := _card_at(p)
		var si := _slot_at(p)
		if ci >= 0:
			_press_pos = p
			_drag_id = (_rows[ci]["skill"] as SkillData).id if not bool(_rows[ci].get("locked", false)) else &""
			_drag_from = -1
			if sel == ci and _drag_id == &"":
				_activate(ci)
			sel = ci
			_content.queue_redraw()
			return true
		if si >= 0:
			slot = si
			_press_pos = p
			var sd := Game.skill(si)
			_drag_id = sd.id if sd else &""
			_drag_from = si
			_content.queue_redraw()
			return true
		return false  # tabs, close button
	# release
	var was_drag := _dragging
	var id := _drag_id
	var from := _drag_from
	_dragging = false
	_drag_id = &""
	_drag_from = -1
	if id == &"":
		return false
	var target := _slot_at(p)
	if was_drag:
		if target >= 0 and target != from:
			_equip(SkillDB.get_skill(id), target)
	else:
		var ci2 := _card_at(p)
		if ci2 >= 0 and ci2 == sel and _press_pos.distance_to(p) <= 4.0 and event is InputEventMouseButton and event.double_click:
			_activate(ci2)
	_content.queue_redraw()
	return true


func _card_at(p: Vector2) -> int:
	for i in _rows.size():
		if _card_rect(i).has_point(p):
			return i
	return -1


func _slot_at(p: Vector2) -> int:
	for i in 3:
		if _slot_rect(i).has_point(p):
			return i
	return -1


func _card_rect(i: int) -> Rect2:
	return Rect2(142 + (i % 2) * 130, 40 + (i / 2) * 44, 126, 40)


func _chip_rect(i: int) -> Rect2:
	return Rect2(62 + i * 36, 26, 32, 11)


func _tab_rect(i: int) -> Rect2:
	return Rect2(10 + i * 56, 8, 54, 14)


func _list_origin() -> Vector2:
	if mode == "scroll" and TABS[tab] == "Skills":
		return Vector2(150, 34)
	if mode == "scroll" and TABS[tab] == "Gear":
		return Vector2(196, 40)
	if mode == "scroll":
		return Vector2(20, 34)
	return Vector2(76, 44)  # pause menu and bag rows: same origin for drawing and hit testing


func _row_h() -> int:
	if mode == "scroll" and TABS[tab] == "Gear":
		return 14
	return 22 if mode == "scroll" or mode == "bag" else 16


func _row_rect(i: int) -> Rect2:
	var o := _list_origin()
	var w := 240.0 if (mode == "scroll" and TABS[tab] == "Skills") else 196.0 if (mode == "scroll" and TABS[tab] == "Gear") else (_panel.size.x - 40.0 if mode == "scroll" else 256.0)
	# match the highlight drawn in _draw_content (starts 6 px left, 2 px up)
	if _is_gear_list():
		if i < _top or i >= _top + GEAR_VISIBLE:
			return Rect2()  # scrolled out of view: not drawn, not clickable
		i -= _top
	return Rect2(o + Vector2(-6, i * _row_h() - 2), Vector2(w, _row_h() - 2))


func _slot_rect(i: int) -> Rect2:
	return Rect2(10, 40 + i * 44, 124, 40)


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
	_content.draw_string(UITheme.ink_font() if ink else UITheme.font(), p + Vector2(0, 8 * scale), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 9 * scale, col)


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
		if not _skills_tab() and TABS[tab] != "Hero":
			_text("A / D  tab    W / S  pick    J  select    K  close", Vector2(20, _panel.size.y - 20), INK_SOFT)
	else:
		var title := "Bag" if mode == "bag" else "Paused"
		if mode == "bag" and _bag_item != "":
			title = "Use %s on" % Bag.ITEMS[_bag_item]["name"]
		_text(title, Vector2(76, 28), UITheme.GOLD, 1, false)
		if mode == "bag":
			_text("Petals %d" % Game.bag.petals, Vector2(260, 28), UITheme.XP, 1, false)
	if mode == "scroll" and TABS[tab] == "Skills":
		_draw_skills()
	elif mode == "scroll" and TABS[tab] == "Hero":
		_draw_hero()
	elif mode == "scroll" and TABS[tab] == "Gear":
		_draw_gear()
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
		c.draw_string(UITheme.font(), p + Vector2(6, 11), _msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)


func _wrap(t: String, p: Vector2, w: float, col: Color, max_lines: int = 4) -> float:
	var words := t.split(" ")
	var line := ""
	var y := p.y
	var n := 0
	for wd in words:
		if line != "" and UITheme.text_width(line + " " + wd) > w:
			_text(line, Vector2(p.x, y), col)
			y += 10
			n += 1
			line = wd
			if n >= max_lines:
				return y
		else:
			line = wd if line == "" else line + " " + wd
	if line != "":
		_text(line, Vector2(p.x, y), col)
		y += 10
	return y


func _draw_gear() -> void:
	var c := _content
	var g := Game.gear
	if g == null:
		return
	# left: the equipped set
	_text("Equipped set", Vector2(16, 28), INK_SOFT)
	var card := Rect2(14, 38, 170, 168)
	c.draw_rect(card, Color(INK, 0.08))
	c.draw_rect(Rect2(card.position, Vector2(card.size.x, 2)), g.trim())  # rarity = trim colour, never a glow
	c.draw_rect(Rect2(card.position + Vector2(0, card.size.y - 2), Vector2(card.size.x, 2)), g.trim())
	_text(g.display_name, card.position + Vector2(6, 6), INK)
	c.draw_rect(Rect2(card.position + Vector2(6, 18), Vector2(6, 6)), g.trim())
	c.draw_rect(Rect2(card.position + Vector2(6, 18), Vector2(6, 6)), INK, false, 1.0)
	_text(g.rarity_name(), card.position + Vector2(16, 17), INK)
	var out := Game.hero_output()
	_text("%s %s" % [Game.race_name(), Game.class_name_str()], card.position + Vector2(6, 30), INK_SOFT)
	_text("Output %d%%" % int(round(out * 100.0)), card.position + Vector2(6, 42), RED if out < 1.0 else INK)
	var y := card.position.y + 54
	if Game.race_data() and Game.race_data().flexible:
		var cu := ClassRules.catchup_bonus(Game.race_data(), g.active_stage(), ClassRules.avg_bond(Game.party.members))
		_text("Catch-up +%d%% (gear + bond)" % int(round(cu * 100.0)), Vector2(card.position.x + 6, y), INK_SOFT)
		y += 12
	var el := g.active_element()
	if el == GearSet.AUTO:
		y = _wrap("Not attuned yet. Fight beside your Popples to build Resonance.", Vector2(card.position.x + 6, y), 158, INK_SOFT)
	else:
		var st := g.stage(el)
		var en := Elements.name_of(el)
		_text("%s  stage %d%s" % [en, st, "" if g.attuned != GearSet.AUTO else "  (auto)"], Vector2(card.position.x + 6, y), Elements.COLORS[el].darkened(0.45))
		y += 12
		var lines := ["+5%% %s skill power" % en, "+10%% bond, %s Popples" % en, "+10%% contract, %s Popples" % en]
		for i in 3:
			_text(("* " if st > i else "- ") + lines[i], Vector2(card.position.x + 6, y), INK if st > i else Color(INK, 0.35))
			y += 10
		var cd := Game.class_data()
		var look: Array = cd.attunement.get(en.to_lower(), []) if cd else []
		if st > 0 and look.size() >= st:
			y = _wrap("Look: " + String(look[st - 1]), Vector2(card.position.x + 6, y + 2), 158, INK_SOFT, 3)
	# right: elements, attune, carried sets
	_text("Resonance   J: attune (free)", Vector2(196, 27), INK_SOFT)
	var o := _list_origin()
	_keep_sel_visible()
	if _top > 0:
		_text("^ more", _arrow_rect(true).position + Vector2(4, 2), RED)
	if _top < _max_top():
		_text("v more", _arrow_rect(false).position + Vector2(4, 2), RED)
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		var rr := _row_rect(i)
		if rr.size == Vector2.ZERO:
			continue
		var on := i == sel
		if on:
			c.draw_rect(rr, Color(INK, 0.14))
			_text(">", rr.position + Vector2(-8, 3), RED)
		if r.has("gear_el"):
			var e: int = r["gear_el"]
			var amt := g.amount(e)
			var st := g.stage(e)
			var active := g.active_element() == e
			c.draw_rect(Rect2(rr.position + Vector2(3, 3), Vector2(6, 6)), Elements.COLORS[e])
			c.draw_rect(Rect2(rr.position + Vector2(3, 3), Vector2(6, 6)), INK, false, 1.0)
			_text(Elements.name_of(e), rr.position + Vector2(14, 2), INK if amt > 0.0 else INK_SOFT)
			var bx := rr.position.x + 74
			var top: float = GearSet.THRESHOLDS[GearSet.MAX_STAGE]
			c.draw_rect(Rect2(bx, rr.position.y + 4, 80, 4), Color(INK, 0.6))
			c.draw_rect(Rect2(bx + 1, rr.position.y + 5, 78.0 * minf(1.0, amt / top), 2), Elements.COLORS[e].darkened(0.15))
			for k in range(1, GearSet.MAX_STAGE):
				var tx: float = bx + 1 + 78.0 * GearSet.THRESHOLDS[k] / top
				c.draw_rect(Rect2(tx, rr.position.y + 3, 1, 6), PAPER_HI)
			for k in 3:
				c.draw_rect(Rect2(bx + 86 + k * 6, rr.position.y + 4, 4, 4), Elements.COLORS[e].darkened(0.3) if st > k else Color(INK, 0.15))
			if active:
				_text("ON", rr.position + Vector2(rr.size.x - 16, 2), RED)
		elif r.has("gear_set"):
			var b: GearSet = r["gear_set"]
			c.draw_rect(Rect2(rr.position + Vector2(3, 3), Vector2(6, 6)), b.trim())
			_text(String(r["text"]), rr.position + Vector2(14, 2), INK)
		else:
			_text(String(r["text"]), rr.position + Vector2(14, 2), INK)
			if g.attuned == GearSet.AUTO:
				_text("ON", rr.position + Vector2(rr.size.x - 16, 2), RED)
	if Game.gear_bag.is_empty():  # (only reached with few rows, so no scrolling)
		_text("No other sets yet: calm wild Popples", Vector2(o.x, o.y + _rows.size() * _row_h() + 2), INK_SOFT)
		_text("to find gear, then feed this one in.", Vector2(o.x, o.y + _rows.size() * _row_h() + 12), INK_SOFT)


# ---------- Skills board ----------

func _el_col(sd: SkillData) -> Color:
	return (Elements.COLORS.get(sd.element, sd.icon_color) as Color)


func _key_chip(p: Vector2, k: String, on := true) -> void:
	var r := Rect2(p, Vector2(10, 10))
	_content.draw_rect(r, INK if on else Color(INK, 0.25))
	_content.draw_string(UITheme.font(), Vector2(r.position.x + 5 - UITheme.text_width(k) / 2.0, r.position.y + 8), k, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)


## The I - II - III track: boxes filled to the stage; the next box shows use progress; gold when ready.
func _stage_track(p: Vector2, sd: SkillData, w: float = 54.0) -> void:
	var c := _content
	var sp := Game.skill_progress
	var stage := sp.get_stage(sd.id)
	var n := SkillProgress.max_stage()
	var bw := (w - (n - 1) * 3.0) / n
	var ready := sp.can_evolve(sd.id, Game.hero_level)
	for k in n:
		var r := Rect2(p.x + k * (bw + 3.0), p.y, bw, 8)
		var label := SkillProgress.roman(k + 1)
		if k < stage:
			c.draw_rect(r, _el_col(sd).darkened(0.35))
			c.draw_string(UITheme.font(), Vector2(r.get_center().x - UITheme.text_width(label) / 2.0, r.position.y + 7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, PAPER_HI)
		else:
			c.draw_rect(r, Color(INK, 0.08))
			if k == stage:
				c.draw_rect(Rect2(r.position, Vector2(r.size.x * sp.use_progress(sd.id), r.size.y)), Color(UITheme.XP, 0.9) if ready else Color(INK, 0.22))
			c.draw_rect(r, Color(INK, 0.35), false, 1.0)
			_content.draw_string(UITheme.ink_font(), Vector2(r.get_center().x - UITheme.text_width(label) / 2.0, r.position.y + 7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK if k == stage else Color(INK, 0.4))


func _draw_skills() -> void:
	var c := _content
	var keys := ["Q", "E", "F"]
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 170.0)
	# loadout chips
	_text("Loadout", Vector2(12, 27), INK_SOFT)
	for i in Loadouts.COUNT:
		var r := _chip_rect(i)
		var on := i == Game.loadouts.active
		c.draw_rect(r, INK if on else Color(INK, 0.08))
		if r.has_point(_mouse) and not on:
			c.draw_rect(r, Color(INK, 0.6), false, 1.0)
		var t := "Set %d" % (i + 1)
		_text(t, Vector2(r.position.x + (r.size.x - UITheme.text_width(t)) / 2.0, r.position.y + 1), PAPER_HI if on else INK, 1, true)
	# equipped slots (drop targets)
	for i in 3:
		var r := _slot_rect(i)
		var sd := Game.skill(i)
		var target := _dragging and _hover_slot == i
		var on := i == slot
		c.draw_rect(r, Color(INK, 0.88))
		if sd:
			c.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), _el_col(sd))
			var ic := r.position + Vector2(20, 20)
			c.draw_circle(ic, 11, Color("2b2a55"))
			c.draw_arc(ic, 11, 0, TAU, 24, _el_col(sd), 1.0)
			SkillIcon.draw(c, sd.kind, ic, 7.0, sd.icon_color)
			_content.draw_string(UITheme.bold(), r.position + Vector2(36, 12), sd.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, PAPER_HI)
			var cd := Game.skill_cooldown(sd)
			_content.draw_string(UITheme.font(), r.position + Vector2(36, 23), "CD %.1fs   Pow %d" % [cd, int(round(sd.power * Game.skill_progress.power_mult(sd.id)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
			var st := SkillProgress.roman(Game.skill_progress.get_stage(sd.id))
			_content.draw_string(UITheme.font(), r.position + Vector2(36, 34), "Stage " + st, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
		else:
			_content.draw_string(UITheme.font(), r.position + Vector2(36, 23), "Empty: drag a skill here", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
		# key badge on the slot's corner
		var kb := Rect2(r.position + Vector2(r.size.x - 13, 3), Vector2(10, 10))
		c.draw_rect(kb, UITheme.GOLD if on else Color(UITheme.GOLD, 0.25))
		c.draw_string(UITheme.bold_ink(), Vector2(kb.position.x + 5 - UITheme.text_width(keys[i], UITheme.bold()) / 2.0, kb.position.y + 8), keys[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK)
		if target:
			c.draw_rect(r.grow(1), UITheme.FOCUS, false, 2.0)
		elif on:
			c.draw_rect(r, UITheme.LANTERN, false, 1.0)
		elif _hover_slot == i:
			c.draw_rect(r, Color(UITheme.HOVER, 0.6), false, 1.0)
	# the board
	_text("%s skills   %d / %d learned" % [Game.class_name_str(), Game.learned_skills().size(), _rows.size()], Vector2(142, 27), INK_SOFT)
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var sd: SkillData = row["skill"]
		var r := _card_rect(i)
		var locked := bool(row.get("locked", false))
		var eq := Game.equipped.find(sd.id)
		var ready := not locked and Game.skill_progress.can_evolve(sd.id, Game.hero_level)
		var on := i == sel
		c.draw_rect(r, Color(INK, 0.16) if eq >= 0 else Color(INK, 0.06))
		c.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), _el_col(sd) if not locked else Color(INK, 0.2))
		var ic := r.position + Vector2(15, 14)
		c.draw_circle(ic, 9, Color("2b2a55") if not locked else Color(INK, 0.25))
		SkillIcon.draw(c, sd.kind, ic, 6.0, sd.icon_color if not locked else Color(PAPER, 0.5))
		_content.draw_string(UITheme.bold_ink(), r.position + Vector2(28, 10), sd.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK if not locked else INK_SOFT)
		if locked:
			_text("Learn at Lv %d" % int(row["learn"]), r.position + Vector2(28, 13), RED)
			_text(Elements.name_of(sd.element), r.position + Vector2(28, 24), INK_SOFT)
			# padlock
			var lp := r.position + Vector2(10, 28)
			c.draw_arc(lp + Vector2(5, 0), 3, PI, TAU, 8, INK_SOFT, 1.0)
			c.draw_rect(Rect2(lp + Vector2(1, 0), Vector2(8, 6)), INK_SOFT)
		else:
			_text("CD %.1fs  Pow %d" % [Game.skill_cooldown(sd), int(round(sd.power * Game.skill_progress.power_mult(sd.id)))], r.position + Vector2(28, 13), INK_SOFT)
			_stage_track(r.position + Vector2(28, 27), sd, 56.0)
			_text(Elements.name_of(sd.element), r.position + Vector2(90, 26), _el_col(sd).darkened(0.45))
		if eq >= 0:
			_key_chip(r.position + Vector2(r.size.x - 12, 2), keys[eq])
		if ready:
			var t := "Evolve"
			var w := UITheme.text_width(t) + 6
			var er := Rect2(r.position + Vector2(r.size.x - w - (14 if eq >= 0 else 2), 2), Vector2(w, 10))
			c.draw_rect(er, Color(UITheme.XP, 0.55 + 0.45 * pulse))
			_content.draw_string(UITheme.ink_font(), er.position + Vector2(3, 8), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK)
		if on:
			c.draw_rect(r.grow(1), RED, false, 1.0)
			c.draw_rect(Rect2(r.position + Vector2(-1, -1), Vector2(4, 1)), UITheme.FOCUS)
		elif i == _hover and not _dragging:
			c.draw_rect(r, Color(INK, 0.55), false, 1.0)
	# details of the selected card
	if sel < _rows.size():
		var sd: SkillData = _rows[sel]["skill"]
		var box := Rect2(142, 174, 256, 36)
		c.draw_rect(box, Color(INK, 0.07))
		var y := _wrap(sd.description.left(1).to_upper() + sd.description.substr(1), Vector2(box.position.x + 4, box.position.y + 2), box.size.x - 8, INK, 2)
		var sp := Game.skill_progress
		var nr := sp.next_req(sd.id)
		var line := ""
		if bool(_rows[sel].get("locked", false)):
			line = "Learned at hero Lv %d" % int(_rows[sel]["learn"])
		elif nr.is_empty():
			line = "Stage III: fully evolved"
		else:
			line = "Next %s: %d / %d uses, hero Lv %d   Pow x%.2f  CD x%.2f" % [String(nr["label"]), sp.get_uses(sd.id), int(nr["uses"]), int(nr["level"]), float(nr["power"]), float(nr["cooldown"])]
		_text(line, Vector2(box.position.x + 4, maxf(y, box.position.y + 22)), RED if sp.can_evolve(sd.id, Game.hero_level) else INK_SOFT)
	# milestone tiers (locked until 60 / 65)
	var my := 173.0
	_text("Beyond the board", Vector2(12, my), INK_SOFT)
	for m in CombatTuning.milestones():
		my += 10
		var open := Game.hero_level >= int(m["level"])
		_tier_lock(Vector2(13, my + 1), open)
		_text("%s  Lv %d" % [String(m["name"]), int(m["level"])], Vector2(24, my), INK if open else Color(INK, 0.45))
	_text("Drag a card to a slot    Q E F  equip    J  evolve    1 / 2  loadout    A / D  tab", Vector2(12, _panel.size.y - 20), INK_SOFT)
	# the dragged card follows the pointer
	if _dragging and _drag_id != &"":
		var dsd := SkillDB.get_skill(_drag_id)
		if dsd:
			var gr := Rect2(_mouse - Vector2(40, 8), Vector2(84, 16))
			c.draw_rect(gr, Color(UITheme.INK, 0.85))
			c.draw_rect(gr, UITheme.FOCUS, false, 1.0)
			SkillIcon.draw(c, dsd.kind, gr.position + Vector2(8, 8), 5.0, dsd.icon_color)
			c.draw_string(UITheme.font(), gr.position + Vector2(17, 12), dsd.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)


func _tier_lock(p: Vector2, open: bool) -> void:
	var col := RED if open else Color(INK, 0.45)
	_content.draw_arc(p + Vector2(4, 1), 2.5, PI, TAU if not open else PI * 1.6, 8, col, 1.0)
	_content.draw_rect(Rect2(p + Vector2(1, 1), Vector2(6, 5)), col)


# ---------- Hero card ----------

func _draw_hero() -> void:
	var c := _content
	var card := Rect2(12, 28, 186, 182)
	c.draw_rect(card, Color(INK, 0.88))
	c.draw_rect(Rect2(card.position, Vector2(card.size.x, 2)), UITheme.LANTERN)
	var x := card.position.x + 8
	c.draw_string(UITheme.bold(), Vector2(x, card.position.y + 20), Game.hero_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UITheme.GOLD)
	c.draw_string(UITheme.font(), Vector2(x, card.position.y + 32), "%s %s" % [Game.race_name(), Game.class_name_str()], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
	var cap := CombatTuning.hero_cap()
	var lv := "Lv %d" % Game.hero_level
	c.draw_string(UITheme.bold(), Vector2(card.end.x - 8 - UITheme.text_width(lv, UITheme.bold(), 18), card.position.y + 20), lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UITheme.PAPER)
	c.draw_string(UITheme.font(), Vector2(card.end.x - 8 - UITheme.text_width("of %d" % cap), card.position.y + 32), "of %d" % cap, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	# XP bar
	var need := Game.hero_xp_to_next()
	var at_cap := Game.hero_level >= cap
	var bar := Rect2(x, card.position.y + 40, card.size.x - 16, 6)
	c.draw_rect(bar, Color("2b2440"))
	c.draw_rect(Rect2(bar.position, Vector2(bar.size.x * (1.0 if at_cap else float(Game.hero_xp) / maxf(1, need)), bar.size.y)), UITheme.XP)
	c.draw_rect(Rect2(bar.position, Vector2(bar.size.x * (1.0 if at_cap else float(Game.hero_xp) / maxf(1, need)), 1)), UITheme.XP.lightened(0.4))
	var xt := "Max level" if at_cap else "XP %d / %d" % [Game.hero_xp, need]
	c.draw_string(UITheme.font(), Vector2(x, bar.end.y + 10), xt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.XP)
	if Game.hero_level >= int(CombatTuning.section("hero_level").get("steep_from", 60)) and not at_cap:
		c.draw_string(UITheme.font(), Vector2(bar.end.x - UITheme.text_width("steep climb"), bar.end.y + 10), "steep climb", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.FOE)
	# output + resonance
	var y := bar.end.y + 24
	var out := Game.hero_output()
	c.draw_string(UITheme.font(), Vector2(x, y), "Output", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	c.draw_string(UITheme.bold(), Vector2(x + 56, y), "%d%%" % int(round(out * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.FOE if out < 1.0 else UITheme.HP)
	y += 12
	c.draw_string(UITheme.font(), Vector2(x, y), "Resonance", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	var g := Game.gear
	if g and g.active_element() != GearSet.AUTO:
		var el := g.active_element()
		var st := g.stage(el)
		var col: Color = Elements.COLORS[el]
		c.draw_string(UITheme.bold(), Vector2(x + 56, y), "%s  stage %d" % [Elements.name_of(el), st], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)
		for k in 3:
			c.draw_rect(Rect2(x + 150 + k * 7, y - 6, 5, 5), col if st > k else Color(col, 0.2))
	else:
		c.draw_string(UITheme.font(), Vector2(x + 56, y), "not attuned yet", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
	y += 12
	c.draw_string(UITheme.font(), Vector2(x, y), "Gear", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
	c.draw_string(UITheme.font(), Vector2(x + 56, y), g.display_name if g else "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
	# stats
	y += 16
	var s := Game.hero_stats()
	var names := ["HP", "Pow", "Grd", "Spr", "Spd"]
	var vals := [s.hp, s.pwr, s.grd, s.spr, s.spd]
	for k in 5:
		var cx := x + k * 34
		c.draw_rect(Rect2(cx, y - 8, 31, 24), Color(UITheme.PANEL, 0.8))
		c.draw_string(UITheme.font(), Vector2(cx + 16 - UITheme.text_width(names[k]) / 2.0, y + 1), names[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
		var v := str(vals[k])
		c.draw_string(UITheme.bold(), Vector2(cx + 16 - UITheme.text_width(v, UITheme.bold()) / 2.0, y + 12), v, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
	y += 30
	var nxt := ""
	for e in SkillProgress.learn_list(Game.hero_class):
		if int(e["level"]) > Game.hero_level:
			var sd := SkillDB.get_skill(e["skill"])
			nxt = "Next skill: %s at Lv %d" % [sd.display_name if sd else String(e["skill"]), int(e["level"])]
			break
	c.draw_string(UITheme.font(), Vector2(x, y), nxt if nxt != "" else "Every class skill learned", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
	# right: the road to 70 and the milestone tiers
	var rx := 208.0
	_text("The road to Lv %d" % cap, Vector2(rx, 27), INK_SOFT)
	var track := Rect2(rx + 2, 44, 186, 6)
	c.draw_rect(track, Color(INK, 0.12))
	var steep := int(CombatTuning.section("hero_level").get("steep_from", 60))
	var sx := track.position.x + track.size.x * float(steep - 1) / float(cap - 1)
	c.draw_rect(Rect2(sx, track.position.y, track.end.x - sx, track.size.y), Color(RED, 0.18))
	c.draw_rect(Rect2(track.position, Vector2(track.size.x * float(Game.hero_level - 1) / float(cap - 1), track.size.y)), Color(UITheme.XP).darkened(0.15))
	c.draw_rect(track, INK, false, 1.0)
	for lvl in [1, 20, 40, 60, 70]:
		var tx := track.position.x + track.size.x * float(lvl - 1) / float(cap - 1)
		c.draw_rect(Rect2(tx, track.end.y, 1, 3), INK)
		_text(str(lvl), Vector2(tx - UITheme.text_width(str(lvl)) / 2.0, track.end.y + 2), INK_SOFT)
	_text("steep", Vector2(sx + 2, track.position.y - 10), RED)
	var ty := 70.0
	for m in CombatTuning.milestones():
		var open := Game.hero_level >= int(m["level"])
		var r := Rect2(rx, ty, 190, 42)
		c.draw_rect(r, Color(INK, 0.1) if not open else Color(UITheme.XP, 0.35))
		c.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), RED if open else Color(INK, 0.3))
		_tier_lock(r.position + Vector2(8, 4), open)
		_content.draw_string(UITheme.bold_ink(), r.position + Vector2(20, 10), String(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK if open else Color(INK, 0.6))
		var tag := "Reached: coming soon" if open else "Lv %d  (%d to go)" % [int(m["level"]), int(m["level"]) - Game.hero_level]
		_text(tag, Vector2(r.end.x - 4 - UITheme.text_width(tag), r.position.y + 2), RED if open else INK_SOFT)
		_wrap(String(m["text"]), r.position + Vector2(8, 14), r.size.x - 12, INK_SOFT if not open else INK, 2)
		ty += 46
	_text("A / D  tab    K  close", Vector2(20, _panel.size.y - 20), INK_SOFT)
