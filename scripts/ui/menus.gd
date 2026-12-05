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
## Harvest (v0.5 step 10): crews out and back, the stall's stock; its rows open HarvestScreen (dispatch, collect, sell).
## Keys: A / D change tab, W / S move, J / Space / Enter confirm, K / Esc / Tab close. Mouse and touch: tap.

signal closed

const TABS := ["Hero", "Popples", "Bond", "Skills", "Gear", "Dojos", "Journey", "Harvest"]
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
const BOND_VISIBLE := 7  ## v0.6 systems: Bond rows that fit above the footer in landscape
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
## v0.5 portrait: the body scrolls (swipe or wheel); a card is "picked" by a tap and a tap on a slot equips it.
var _scroll := 0.0
var _scroll_max := 0.0
var _picked := -1  ## board card waiting for a slot tap (tap card, then tap slot)
var _pt_down := Vector2.INF  ## where the current press started (panel coords)
var _pt_scroll0 := 0.0
var _pt_moved := false  ## the press became a swipe (scroll), so its release is not a tap
var _pt_t := 0.0  ## seconds the press has been held
var _panel_y := 18.0
var _sel_at_press := -1  ## the selected card before this press (a press selects; a tap on the selected card uses it)
const P_TABS_H := 50.0  ## portrait: two rows of tabs, the body starts below
const P_SKILL_HEAD := 170.0  ## portrait Skills: loadout chips + the three slots stay put above the scrolling board
const P_SKILL_FOOT := 64.0  ## portrait Skills: the selected card's details stay put at the bottom
const P_FOOT := 24.0
var _harvest: HarvestScreen  ## v0.5 Harvest Market screen, opened from the Harvest tab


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
	_panel.draw.connect(_draw_panel)
	_panel.gui_input.connect(_on_panel_input)
	_root.add_child(_panel)
	_content = Control.new()
	_content.size = _panel.size
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.draw.connect(_draw_content)
	_panel.add_child(_content)
	_apply_geometry()
	Layout.changed.connect(func(_m: String) -> void: _relayout())
	get_tree().root.size_changed.connect(_relayout)
	_harvest = HarvestScreen.new()
	add_child(_harvest)
	_harvest.closed.connect(func() -> void:
		if is_open():
			_rebuild())


func _portrait() -> bool:
	return Layout.is_portrait()


## Landscape: the v0.4 408x234 scroll in the middle of 480x270. Portrait: a full-height single column inside the
## safe area (about 250 wide), with two rows of tabs at the top and a scrolling body.
func _apply_geometry() -> void:
	if _portrait():
		var sa := Layout.safe()
		_panel.position = sa.position + Vector2(10, 10)
		_panel.size = sa.size - Vector2(20, 20)
	else:
		var vs := Layout.size()
		_panel.size = Vector2(408, 234)
		_panel.position = ((vs - _panel.size) / 2.0).round()
	_panel_y = _panel.position.y
	_content.size = _panel.size


## The phone rotated (or the window changed) while the menu may be open: re-flow live.
func _relayout() -> void:
	_apply_geometry()
	_scroll = 0.0
	_top = 0
	_dragging = false
	_drag_id = &""
	_pt_down = Vector2.INF
	_content.queue_redraw()
	_panel.queue_redraw()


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
	_scroll = 0.0
	_picked = -1
	_apply_geometry()
	_rebuild()
	_panel.modulate.a = 0.0
	_panel.position.y = _panel_y + 8
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.15)
	tw.tween_property(_panel, "position:y", _panel_y, 0.15)


func close() -> void:
	_root.visible = false
	get_tree().paused = false
	closed.emit()


func _say(t: String) -> void:
	_msg = t
	_msg_t = 2.0


func _process(delta: float) -> void:
	if _pt_down != Vector2.INF:
		_pt_t += delta
		# portrait Skills: holding a card still for 0.3 s picks it up for drag-and-drop (a swipe scrolls instead)
		if _portrait() and _skills_tab() and _drag_id != &"" and not _dragging and not _pt_moved and _pt_t >= 0.3:
			_dragging = true
			_content.queue_redraw()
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
				{"text": "Save game", "act": func() -> void:
					var ok := Game.save_game()
					_say("Saved." if ok else "Could not save.")
					if ok and Game.request_dream("save"):
						Game.enter_dream()},
				{"text": "Load game", "act": func() -> void:
					if Game.has_save():
						close()
						Game.load_game()
					else:
						_say("No save yet.")},
				{"text": "Popple Scroll", "act": func() -> void: open("scroll")},
				{"text": "Bag", "act": func() -> void: open("bag")},
				{"text": "Controls  (H)", "act": func() -> void: Help.toggle()},
				{"text": "Screen: %s" % String(Layout.orientation).capitalize(), "sub_inline": "Auto follows rotation", "act": func() -> void:
					Layout.set_orientation(Layout.next_orientation(Layout.orientation))
					_say("Screen: %s%s" % [String(Layout.orientation).capitalize(), "" if Layout.orientation == "auto" else " (locks on phones)"])
					_rebuild()},
				# --- v0.6 music lane: volume and mute (saved in user://options.cfg, not the save file) ---
				{"text": "Music: %s" % ("Off" if Music.muted else Music.volume_label()), "sub_inline": "Tap to change the volume", "act": func() -> void:
					if Music.muted:
						Music.set_muted(false)
					else:
						Music.cycle_volume()
					_say("Music volume %s" % Music.volume_label())
					_rebuild()},
				{"text": "Mute music: %s" % ("On" if Music.muted else "Off"), "act": func() -> void:
					Music.toggle_muted()
					_say("Music muted." if Music.muted else "Music on.")
					_rebuild()},
				# --- end v0.6 music lane ---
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
					for p in Game.party.members:
						_evo_rows(p)  # v0.5 lane C: ready evolutions first, so they are never below the fold
					for i in Game.party.members.size():
						var p: Popple = Game.party.members[i]
						var out := Game.party.is_out(p)
						_rows.append({"text": "%s  Lv %d  %s" % [p.display_name(), p.level, "Out" if out else "Resting"],
							"sub": "bond %d  %s   HP %d/%d" % [int(p.bond), Contract.mood_of(p.bond), p.hp, p.max_hp()], "bond": p.bond,
							"act": func() -> void:
								Game.party.promote(p)
								_say("%s is out with you." % p.display_name())
								_rebuild()})
						_evo_line_row(p)  # v0.6 systems: the evolution line and what it still needs
					if Game.TEST_EVOLVE and Game.evolve_ready().is_empty():
						_rows.append({"text": "Test: ready an evolution", "sub": "Gives a Popple what its next form needs", "color": INK_SOFT, "one_tap": true,
							"act": func() -> void:
								var tp := Game.test_ready_evolution()
								_say("%s can evolve now." % tp.display_name() if tp else "No Popple here has a next form yet.")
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
				"Harvest":
					_harvest_rows()
				"Journey":
					var t := int(Game.region_time)
					_rows = _story_rows() + [
						{"text": Game.area_name(), "sub": "%d%% explored   %d:%02d in the region" % [Game.exploration.percent(), t / 60, t % 60]},
						{"text": "Popples calmed  %d" % Game.calmed},
						{"text": "Contracts  %d" % Game.contracted.size()},
						{"text": "Essence  %d / %d" % [int(Game.essence), int(Contract.ESSENCE["max"])]},
						{"text": "Petals  %d" % Game.bag.petals},
						{"text": "Play time  %d:%02d" % [int(Game.play_time) / 60, int(Game.play_time) % 60]},
					]
	sel = clampi(sel, 0, maxi(0, _rows.size() - 1))
	_content.queue_redraw()
	_panel.queue_redraw()


## v0.5 Harvest tab: locked note, or the two doors (sites, market stall) and one row per crew.
func _harvest_rows() -> void:
	if not Game.harvest_unlocked():
		_rows = [{"text": "Harvest  (locked)", "sub": HarvestRules.unlock_text(Game.HARVEST_REGION, Game.dojos_beaten), "color": INK_SOFT},
			{"text": "Popples gather goods in towns", "sub": "Mines, tea, fish, berries, wood. You sell them at your stall.", "color": INK_SOFT}]
		return
	var st := Game.harvest_state
	var ready := Game.harvest_ready_count()
	_rows.append({"text": "Harvest sites", "sub": "Crews %d / %d out   %s" % [st.expeditions.size(), Game.harvest_slots(), ("%d back!" % ready) if ready > 0 else "send Popples to work"],
		"act": func() -> void: _harvest.open("harvest")})
	_rows.append({"text": "Harvest Market stall", "sub": "%d goods, worth %d petals   Petals %d" % [st.total_items(), st.value(Game.HARVEST_REGION), Game.bag.petals],
		"act": func() -> void: _harvest.open("market")})
	for i in st.expeditions.size():
		var e: Dictionary = st.expeditions[i]
		var ii: int = i
		var done := st.is_done(i, Game.play_time)
		var t := int(ceil(st.remaining(i, Game.play_time)))
		_rows.append({"text": String(HarvestRules.site(String(e["site"])).get("name", "")),
			"sub": ("Back! Use to collect" if done else "Back in %d:%02d   %d Popples" % [t / 60, t % 60, (e["workers"] as Array).size()]),
			"color": Color("4f7a3a") if done else INK, "act": func() -> void:
				var r := Game.harvest_collect(ii)
				_say("The crew is home. Goods at your stall." if not r.is_empty() else "Not back yet.")
				_rebuild()})

## v0.5 story play: the Journey tab opens with the Act 1 scene 1 chain (StoryAct1): the goal and the steps done.
func _story_rows() -> Array:
	var f := Game.flags
	var n := Game.contracted.size()
	var d := Game.dojos_beaten
	if f.has(StoryAct1.SCENE2_FLAG):
		return [{"text": "Act 1, scene 2 unlocked", "sub": "Waking in Suiren: done. Scene 2 comes in the next build."}]
	var cur := StoryAct1.current(f, n, d)
	var done: PackedStringArray = []
	for st in StoryAct1.STEPS:
		if StoryAct1.step_done(String(st["id"]), f, n, d):
			done.append(String(st["short"]).get_slice(" (", 0))
	return [{"text": "Act 1, scene 1: Waking in Suiren", "sub": "Goal: " + String(StoryAct1.step(cur).get("goal", ""))},
		{"text": "Steps done  %d / %d" % [done.size(), StoryAct1.STEPS.size()], "sub": ", ".join(done) if not done.is_empty() else "None yet"}]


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
	if _harvest != null and _harvest.is_open():
		return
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
	_scroll = 0.0
	_picked = -1
	_rebuild()


## v0.5 lane C: an "Evolve" row under a Popple that is ready (one tap, or J / Enter). The menu closes and the
## evolution animation plays (EvolutionScene); the followers re-spawn in the new form afterwards.
func _evo_rows(p: Popple) -> void:
	var to := p.evolve_target(Game.db)
	if to == null:
		return
	_rows.append({"text": "Evolve %s into %s" % [p.display_name(), to.display_name], "sub": "Ready! %s to evolve" % ("Tap" if Game.wants_touch() else "J"),
		"color": RED, "one_tap": true, "act": func() -> void: _evolve(p)})


## v0.6 systems: a row under each Popple with its line; one tap (or J) opens the line card (EvoLineCard).
func _evo_line_row(p: Popple) -> void:
	var forms: Array = p.species.evolution
	if forms.size() < 2:
		return
	var names: PackedStringArray = []
	for es in forms:
		names.append((es as EvolutionStage).display_name if Game.db.has((es as EvolutionStage).species_id) else "?")
	var reqs := EvoRules.requirements(p, Game.evo_ctx())
	var nxt := p.species.next_stage()
	var sub := "Final form" if nxt == null else ("Later forms are not designed yet" if not Game.db.has(nxt.species_id) \
		else "Next %s: %s.  %s for the list" % [nxt.display_name, EvoRules.summary(reqs).to_lower(), "Tap" if Game.wants_touch() else "J"])
	_rows.append({"text": "  " + " > ".join(names), "sub": "  " + sub, "color": INK_SOFT, "one_tap": true,
		"act": func() -> void: EvoLineCard.show_for(self, p)})


func _evolve(p: Popple) -> void:
	close()
	var r := Game.evolve_popple(p)
	await EvolutionScene.run(get_tree(), r, p.nickname)
	var w := get_tree().current_scene
	if w and w.has_method(&"respawn_companions"):
		w.call(&"respawn_companions")


func _activate(i: int) -> void:
	if i < 0 or i >= _rows.size():
		return
	var r: Dictionary = _rows[i]
	if r.has("act"):
		(r["act"] as Callable).call()


func _is_gear_list() -> bool:
	return mode == "scroll" and TABS[tab] == "Gear"


## v0.6 systems: the Bond list pages in landscape too (it grew a line row per Popple), the same way Gear does.
func _is_paged() -> bool:
	return _is_gear_list() or (mode == "scroll" and TABS[tab] == "Bond")


func _vis_rows() -> int:
	return GEAR_VISIBLE if _is_gear_list() else BOND_VISIBLE


func _max_top() -> int:
	return maxi(0, _rows.size() - _vis_rows()) if _is_paged() and not _portrait() else 0


func _scroll_list(d: int) -> void:
	_top = clampi(_top + d, 0, _max_top())
	if _is_paged() and not _is_gear_list():
		sel = clampi(sel, _top, _top + _vis_rows() - 1)  # v0.6 systems: the pick follows the page
	_content.queue_redraw()


func _keep_sel_visible() -> void:
	if not _is_paged():
		_top = 0
		return
	if sel < _top:
		_top = sel
	elif sel >= _top + _vis_rows():
		_top = sel - _vis_rows() + 1
	_top = clampi(_top, 0, _max_top())


func _arrow_rect(up: bool) -> Rect2:
	var o := _list_origin()
	var y := o.y - 13 if up else o.y + _vis_rows() * _row_h() - 1
	if not _is_gear_list():
		return Rect2(o.x + _row_w() - 52.0, o.y - 12 if up else y - 2, 40, 12)
	return Rect2(o.x + 150, y, 40, 12)


func _on_panel_input(event: InputEvent) -> void:
	if _harvest != null and _harvest.is_open():
		return
	# Touch arrives as emulated mouse events (emulate_mouse_from_touch), so only mouse events are read here:
	# reading the touch events too counted one tap twice (a single tap used a row).
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		var d := -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
		if _portrait() and mode == "scroll":
			_scroll_by(d * 18.0)
		elif _is_paged():
			_scroll_list(d)
		return
	if _skills_tab() and _skills_pointer(event):
		return
	if _portrait() and mode == "scroll":
		# portrait: tabs act on press; the body acts on release unless the press became a swipe (scroll)
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			var p: Vector2 = event.position
			if event.pressed:
				if p.y < P_TABS_H:
					_tap(p)
					return
				_press_start(p)
			else:
				var was := _pt_moved or _pt_down == Vector2.INF
				_pt_down = Vector2.INF
				if not was:
					_tap(p)
		elif event is InputEventMouseMotion and _pt_down != Vector2.INF:
			_swipe(event.position)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_tap(event.position)


func _press_start(p: Vector2) -> void:
	_pt_down = p
	_pt_scroll0 = _scroll
	_pt_moved = false
	_pt_t = 0.0


## Portrait swipe: past 6 units of vertical travel the press scrolls the body instead of tapping.
func _swipe(p: Vector2) -> void:
	if _pt_down == Vector2.INF:
		return
	var dy := p.y - _pt_down.y
	if not _pt_moved and absf(dy) > 6.0:
		_pt_moved = true
	if _pt_moved:
		_scroll = clampf(_pt_scroll0 - dy, 0.0, _scroll_max)
		_content.queue_redraw()


func _scroll_by(d: float) -> void:
	_scroll = clampf(_scroll + d, 0.0, _scroll_max)
	_content.queue_redraw()


func _close_rect() -> Rect2:
	if _portrait() and mode == "scroll":
		return _tab_rect(TABS.size())  # the free eighth cell of the two tab rows
	if _portrait():
		return Rect2(_panel.size.x - 58, 22 if mode == "pause" else 34, 52, 20)
	return Rect2(_panel.size.x - 22, 2, 20, 14)


## A click or tap at panel point `p`: close, tabs, gear arrows, Skills slots, rows (a second tap uses a row).
func _tap(p: Vector2) -> void:
	if _close_rect().has_point(p):
		close()
		return
	if mode == "scroll":
		for i in TABS.size():
			if _tab_rect(i).has_point(p):
				_set_tab(i)
				return
		if _is_paged() and _max_top() > 0:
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
	if not _in_view(p):
		return
	for i in _rows.size():
		if _row_rect(i).has_point(p):
			if sel == i or mode != "scroll" or bool(_rows[i].get("one_tap", false)):  # v0.5: menus and one-tap rows act on the first tap; Scroll lists select first to show details
				_activate(i)
			sel = i
			_content.queue_redraw()
			return


## Portrait: is a panel point inside the scrolling body (not under the tabs, the fixed header or the footer)?
func _in_view(p: Vector2) -> bool:
	if not _portrait() or mode != "scroll":
		return true
	return p.y >= _view_top() and p.y <= _view_bottom()


func _view_top() -> float:
	return P_SKILL_HEAD if _skills_tab() else P_TABS_H


func _view_bottom() -> float:
	return _panel.size.y - (P_SKILL_FOOT if _skills_tab() else P_FOOT)


## Portrait body offset: body coordinates (the landscape layout's y) to panel coordinates, scrolled.
func _shift() -> float:
	if _portrait() and mode == "scroll":
		return P_TABS_H - 26.0 - _scroll
	return 0.0


# ---------- layout / drawing ----------

## Skills board pointer input (mouse, and touch through mouse emulation): hover, tap a card to select it, tap it
## again to evolve (when ready) or equip it to the selected slot, tap the Evolve chip to evolve, tap a card and
## then a slot to equip it there, or drag a card (or a slot) onto a slot. In portrait a swipe scrolls the board
## and a card is picked up for dragging by holding it still for 0.3 s. Returns true when the event was used.
func _skills_pointer(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		var mp: Vector2 = event.position
		_mouse = mp
		_hover = _card_at(mp)
		_hover_slot = _slot_at(mp)
		if _pt_down != Vector2.INF and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			if _dragging:
				pass  # the ghost follows _mouse
			elif _portrait():
				_swipe(mp)
				if _pt_moved:
					_drag_id = &""
					_drag_from = -1
			elif _drag_id != &"" and mp.distance_to(_press_pos) > 4.0:
				_dragging = true
		_content.queue_redraw()
		return true
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	var p: Vector2 = event.position
	_mouse = p
	if event.pressed:
		_press_start(p)
		_press_pos = p
		for i in Loadouts.COUNT:
			if _chip_rect(i).has_point(p):
				_pt_down = Vector2.INF
				_swap_loadout(i)
				return true
		var ci := _card_at(p)
		if ci >= 0 and _evolve_rect(ci).has_point(p):
			_pt_down = Vector2.INF
			sel = ci
			_card_confirm(_rows[ci]["skill"])  # ready to evolve, so this evolves
			return true
		var si := _slot_at(p)
		if ci >= 0:
			_drag_id = (_rows[ci]["skill"] as SkillData).id if not bool(_rows[ci].get("locked", false)) else &""
			_drag_from = -1
			_sel_at_press = sel
			sel = ci
			_content.queue_redraw()
			return true
		if si >= 0:
			var sd := Game.skill(si)
			_drag_id = sd.id if sd else &""
			_drag_from = si
			return true
		if p.y >= P_TABS_H and _portrait():
			return true  # an empty spot of the board: may start a swipe
		_pt_down = Vector2.INF
		return false  # tabs, close button
	# release
	var was_drag := _dragging
	var id := _drag_id
	var from := _drag_from
	var moved := _pt_moved
	var had_press := _pt_down != Vector2.INF
	_dragging = false
	_drag_id = &""
	_drag_from = -1
	_pt_down = Vector2.INF
	if not had_press:
		return false
	if was_drag:
		var target := _slot_at(p)
		if id != &"" and target >= 0 and target != from:
			_equip(SkillDB.get_skill(id), target)
			_picked = -1
		_content.queue_redraw()
		return true
	if moved:
		return true
	var ci2 := _card_at(p)
	if ci2 >= 0:
		if _sel_at_press == ci2:
			_activate(ci2)  # second tap: evolve when ready, otherwise equip to the selected slot
			_picked = -1
		else:
			sel = ci2
			_picked = -1 if bool(_rows[ci2].get("locked", false)) else ci2
		_content.queue_redraw()
		return true
	var si2 := _slot_at(p)
	if si2 >= 0:
		if _picked >= 0 and _picked < _rows.size():
			_equip(_rows[_picked]["skill"], si2)  # tap a card, then tap a slot
			_picked = -1
		else:
			slot = si2
		_content.queue_redraw()
		return true
	return false


func _card_at(p: Vector2) -> int:
	if _portrait() and (p.y < P_SKILL_HEAD or p.y > _panel.size.y - P_SKILL_FOOT):
		return -1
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
	if _portrait():
		return Rect2(10, P_SKILL_HEAD + 14 + i * 44 - _scroll, _panel.size.x - 20, 40)
	return Rect2(142 + (i % 2) * 130, 40 + (i / 2) * 44, 126, 40)


## The Evolve chip on a card (empty when the card cannot evolve now).
func _evolve_rect(i: int) -> Rect2:
	if i < 0 or i >= _rows.size() or bool(_rows[i].get("locked", false)):
		return Rect2()
	var sd: SkillData = _rows[i]["skill"]
	if not Game.skill_progress.can_evolve(sd.id, Game.hero_level):
		return Rect2()
	var r := _card_rect(i)
	var w := UITheme.text_width("Evolve") + 6
	var eq := Game.equipped.find(sd.id)
	return Rect2(r.position + Vector2(r.size.x - w - (14 if eq >= 0 else 2), 2), Vector2(w, 10)).grow(3)


func _chip_rect(i: int) -> Rect2:
	if _portrait():
		return Rect2(60 + i * 44, P_TABS_H + 2, 40, 16)
	return Rect2(62 + i * 36, 26, 32, 11)


func _tab_rect(i: int) -> Rect2:
	if _portrait() and mode == "scroll":
		# two rows of tabs plus the Close cell (v0.5: 8 tabs + Close = 5 columns)
		var cols := ceili((TABS.size() + 1) / 2.0)
		var w := floorf((_panel.size.x - 20.0 - 2.0 * (cols - 1)) / cols)
		return Rect2(10 + (i % cols) * (w + 2), 8 + (i / cols) * 20, w, 18)
	var step := floorf((_panel.size.x - 36.0) / TABS.size())
	return Rect2(8 + i * step, 8, step - 2, 14)


func _list_origin() -> Vector2:
	if _portrait():
		if mode == "scroll" and TABS[tab] == "Gear":
			return Vector2(20, 232)
		if mode == "scroll":
			return Vector2(20, 34)
		return Vector2(26, 50)
	if mode == "scroll" and TABS[tab] == "Skills":
		return Vector2(150, 34)
	if mode == "scroll" and TABS[tab] == "Gear":
		return Vector2(196, 40)
	if mode == "scroll":
		return Vector2(20, 34)
	return Vector2(76, 44)  # pause menu and bag rows: same origin for drawing and hit testing


func _row_h() -> int:
	var h := 22 if mode == "scroll" or mode == "bag" else 16
	if mode == "scroll" and TABS[tab] == "Gear":
		h = 14
	if _portrait():
		h = 18 if (mode == "scroll" and TABS[tab] == "Gear") else maxi(h, 24)
	return h


func _row_w() -> float:
	if _portrait():
		return _panel.size.x - 40.0
	return 240.0 if (mode == "scroll" and TABS[tab] == "Skills") else 196.0 if (mode == "scroll" and TABS[tab] == "Gear") else (_panel.size.x - 40.0 if mode == "scroll" else 256.0)


## A row's rect in panel coordinates (hit testing). `body` = in body coordinates (drawing, before the shift).
func _row_rect(i: int, body := false) -> Rect2:
	var o := _list_origin()
	# match the highlight drawn in _draw_content (starts 6 px left, 2 px up)
	if _is_paged() and not _portrait():
		if i < _top or i >= _top + _vis_rows():
			return Rect2()  # scrolled out of view: not drawn, not clickable
		i -= _top
	var r := Rect2(o + Vector2(-6, i * _row_h() - 2), Vector2(_row_w(), _row_h() - 2))
	if not body:
		r.position.y += _shift()
	return r


func _slot_rect(i: int) -> Rect2:
	if _portrait():
		return Rect2(10, P_TABS_H + 22 + i * 32, _panel.size.x - 20, 30)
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
	elif _portrait():
		var h := minf(s.y - 30.0, 60.0 + _rows.size() * _row_h())
		c.draw_style_box(UITheme.card(UITheme.LANTERN, 0.96), Rect2(Vector2(8, 20), Vector2(s.x - 16, h)))
	else:
		c.draw_style_box(UITheme.card(UITheme.LANTERN, 0.96), Rect2(Vector2(60, 20), s - Vector2(120, 40)))


func _text(t: String, p: Vector2, col: Color, scale: int = 1, ink := true) -> void:
	_content.draw_string(UITheme.ink_font() if ink else UITheme.font(), p + Vector2(0, 8 * scale), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 9 * scale, col)


## Footer hint line: keys on desktop, touch words on a touchscreen.
func _footer(keys: String, touch: String) -> void:
	var t := touch if Game.wants_touch() else keys
	if t == "":
		return
	if _portrait():
		_wrap(t, Vector2(14, _panel.size.y - 20), _panel.size.x - 28, INK_SOFT, 1)
	else:
		_text(t, Vector2(20 if not _skills_tab() else 12, _panel.size.y - 20), INK_SOFT)


func _draw_tabs() -> void:
	var c := _content
	for i in TABS.size():
		var r := _tab_rect(i)
		var on := i == tab
		c.draw_rect(r, Color(INK, 0.9) if on else Color(INK, 0.08))
		_text(TABS[i], r.position + Vector2((r.size.x - UITheme.text_width(TABS[i])) / 2.0, (r.size.y - 9.0) / 2.0 - 1.0), PAPER_HI if on else INK)
	var cr := _close_rect()
	if _portrait():
		c.draw_rect(cr, Color(RED, 0.15))
		_text("Close", cr.position + Vector2((cr.size.x - UITheme.text_width("Close")) / 2.0, 4), RED)
	else:
		_text("X", Vector2(_panel.size.x - 16, 6), RED)


## Portrait: paper over whatever scrolled under the tabs / fixed header and the footer (a cheap clip).
func _cover() -> void:
	var c := _content
	var s := _panel.size
	var top := _view_top()
	var bot := _view_bottom()
	c.draw_rect(Rect2(1, 5, s.x - 2, top - 5), PAPER)
	c.draw_rect(Rect2(1, 5, s.x - 2, 2), PAPER_HI)
	c.draw_rect(Rect2(-9, bot, s.x + 18, s.y - bot + 2), Color(0, 0, 0, 0))
	c.draw_rect(Rect2(0, bot, s.x, s.y - 4 - bot), INK)
	c.draw_rect(Rect2(1, bot, s.x - 2, s.y - 5 - bot), PAPER)
	# the bottom rod again, over anything that scrolled under it
	var ry := s.y - 7.0
	c.draw_rect(Rect2(-6, ry, s.x + 12, 7), Color("4a2620"))
	c.draw_rect(Rect2(-6, ry + 1, s.x + 12, 2), Color("7a3a2a"))
	c.draw_rect(Rect2(-9, ry - 1, 5, 9), Color("2e1c28"))
	c.draw_rect(Rect2(s.x + 4, ry - 1, 5, 9), Color("2e1c28"))
	c.draw_rect(Rect2(8, top - 1, s.x - 16, 1), Color(INK, 0.15))
	c.draw_rect(Rect2(8, bot, s.x - 16, 1), Color(INK, 0.15))
	# a scroll thumb on the right edge when there is more
	if _scroll_max > 0.0:
		var vh := bot - top
		var th := maxf(16.0, vh * vh / (vh + _scroll_max))
		var ty := top + (vh - th) * (_scroll / _scroll_max)
		c.draw_rect(Rect2(s.x - 6, ty, 3, th), Color(INK, 0.35))


func _draw_content() -> void:
	var c := _content
	var ink := mode == "scroll"
	var fg := INK if ink else UITheme.PAPER
	var soft := INK_SOFT if ink else UITheme.MUTED
	var port := _portrait()
	if mode == "scroll" and not port:
		_draw_tabs()
		if not _skills_tab() and TABS[tab] != "Hero":
			_footer("A / D  tab    W / S  pick    J  select    K  close", "Tap a tab    Tap a row twice to use    X closes")
	elif mode != "scroll":
		var title := "Bag" if mode == "bag" else "Paused"
		if mode == "bag" and _bag_item != "":
			title = "Use %s on" % Bag.ITEMS[_bag_item]["name"]
		var tx := 22.0 if port else 76.0
		_text(title, Vector2(tx, 28), UITheme.GOLD, 1, false)
		if mode == "bag":
			_text("Petals %d" % Game.bag.petals, Vector2(_panel.size.x - 70.0 if port else 260.0, 28), UITheme.XP, 1, false)
		if port:
			var cr := _close_rect()
			_text("Close", cr.position + Vector2(8, 5), RED, 1, false)
	var body_bottom := 0.0
	c.draw_set_transform(Vector2(0, _shift()))
	if mode == "scroll" and TABS[tab] == "Skills":
		c.draw_set_transform(Vector2.ZERO)
		body_bottom = _draw_skills("scroll" if port else "all")
	elif mode == "scroll" and TABS[tab] == "Hero":
		body_bottom = _draw_hero()
	elif mode == "scroll" and TABS[tab] == "Gear":
		body_bottom = _draw_gear()
	else:
		var o := _list_origin()
		var paged := _is_paged() and not port  # v0.6 systems: the Bond list pages in landscape
		if paged:
			_keep_sel_visible()
			if _top > 0:
				_text("^ more", _arrow_rect(true).position + Vector2(4, 2), RED)
			if _top < _max_top():
				_text("v more", _arrow_rect(false).position + Vector2(4, 2), RED)
		for i in _rows.size():
			var r: Dictionary = _rows[i]
			if paged and (i < _top or i >= _top + _vis_rows()):
				continue
			var y := o.y + (i - (_top if paged else 0)) * _row_h()
			var on := i == sel
			if on:
				c.draw_rect(Rect2(o.x - 6, y - 2, _row_w(), _row_h() - 2), Color(INK, 0.12) if ink else Color(UITheme.LANTERN, 0.18))
				_text(">", Vector2(o.x - 4, y), RED if ink else UITheme.GOLD, 1, ink)
			_text(String(r.get("text", "")), Vector2(o.x + 6, y), r.get("color", fg), 1, ink)
			if r.has("sub"):
				_text(String(r["sub"]), Vector2(o.x + 6, y + 10), soft, 1, ink)
			if r.has("bond"):
				var bx := o.x + (_row_w() - 92.0 if port else 250.0)
				c.draw_rect(Rect2(bx, y + 2, 80, 5), Color(INK, 0.8))
				c.draw_rect(Rect2(bx + 1, y + 3, 78.0 * float(r["bond"]) / 100.0, 3), Color("d8607a") if float(r["bond"]) >= Contract.BOND["low"] else Color("8a7a8a"))
			if r.has("seal"):
				var sc := Vector2(o.x + (_row_w() - 24.0 if port else 300.0), y + 8)
				c.draw_circle(sc, 9, RED if r["seal"] else Color(INK, 0.15))
				c.draw_arc(sc, 9, 0, TAU, 16, INK, 1.0)
				for k in 7:
					c.draw_rect(Rect2(sc + Vector2(-5 + k * 1.5, round(sin(k) * 2.0)), Vector2(1, 1)), PAPER_HI if r["seal"] else Color(INK, 0.3))
		body_bottom = o.y + _rows.size() * _row_h() + 8
		if mode == "scroll" and TABS[tab] == "Bond":
			var et := "Essence %d / %d    %s  bring to the front" % [int(Game.essence), int(Contract.ESSENCE["max"]), "tap twice" if Game.wants_touch() else "J"]
			if port:
				body_bottom = _wrap(et, Vector2(20, body_bottom + 4), _panel.size.x - 40, INK_SOFT, 2) + 4
			else:
				_text(et, Vector2(20, _panel.size.y - 32), INK_SOFT)
	c.draw_set_transform(Vector2.ZERO)
	if port and mode == "scroll":
		# body_bottom is in body coordinates (landscape y) except on the Skills board (panel coordinates, scrolled)
		var bottom_px := body_bottom + _scroll if _skills_tab() else body_bottom + P_TABS_H - 26.0
		_scroll_max = maxf(0.0, bottom_px - _view_bottom() + 6.0)
		if _scroll > _scroll_max:
			_scroll = _scroll_max
		_cover()
		_draw_tabs()
		if _skills_tab():
			_draw_skills("fixed")
		else:
			_footer("A / D  tab    W / S  pick    J  select    K  close", "Tap a tab   Tap a row twice   Swipe to scroll")
	if _msg_t > 0.0:
		var w := UITheme.text_width(_msg) + 12
		var p := Vector2((_panel.size.x - w) / 2.0, _panel.size.y - (90 if port else 52))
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


func _draw_gear() -> float:
	var c := _content
	var g := Game.gear
	if g == null:
		return 0.0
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
	var o := _list_origin()
	_text("Resonance   %s: attune (free)" % ("tap twice" if Game.wants_touch() else "J"), Vector2(o.x, o.y - 13), INK_SOFT)
	_keep_sel_visible()
	if _top > 0:
		_text("^ more", _arrow_rect(true).position + Vector2(4, 2), RED)
	if _top < _max_top():
		_text("v more", _arrow_rect(false).position + Vector2(4, 2), RED)
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		var rr := _row_rect(i, true)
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
	return o.y + _rows.size() * _row_h() + 26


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


## part: "all" (landscape), or in portrait "scroll" (board header, cards, milestones; scrolled) and "fixed"
## (loadout chips, slots, the selected card's details, footer, drag ghost; drawn over the cover).
## Returns the bottom of what it drew (panel coordinates) for the scroll range.
func _draw_skills(part := "all") -> float:
	var c := _content
	var keys := ["Q", "E", "F"]
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 170.0)
	var port := _portrait()
	var bottom := 0.0
	if part != "scroll":
		_draw_skill_slots(keys)
	if part != "fixed":
		bottom = _draw_skill_board(keys, pulse)
	if part != "scroll":
		_draw_skill_details(port)
		if port:
			_footer("Drag a card to a slot   Q E F  equip   J  evolve   1 / 2  loadout", "Tap a card, then a slot.  Hold a card to drag.")
		else:
			_footer("Drag a card to a slot    Q E F  equip    J  evolve    1 / 2  loadout    A / D  tab", "Drag a card to a slot, or tap a card then a slot    Tap twice: evolve / equip")
		# the dragged card follows the pointer
		if _dragging and _drag_id != &"":
			var dsd := SkillDB.get_skill(_drag_id)
			if dsd:
				var gr := Rect2(_mouse - Vector2(40, 8), Vector2(84, 16))
				c.draw_rect(gr, Color(UITheme.INK, 0.85))
				c.draw_rect(gr, UITheme.FOCUS, false, 1.0)
				SkillIcon.draw(c, dsd.kind, gr.position + Vector2(8, 8), 5.0, dsd.icon_color)
				c.draw_string(UITheme.font(), gr.position + Vector2(17, 12), dsd.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
	return bottom


func _draw_skill_slots(keys: Array) -> void:
	var c := _content
	var port := _portrait()
	# loadout chips
	_text("Loadout", Vector2(12, _chip_rect(0).position.y + (3 if port else 1)), INK_SOFT)
	for i in Loadouts.COUNT:
		var r := _chip_rect(i)
		var on := i == Game.loadouts.active
		c.draw_rect(r, INK if on else Color(INK, 0.08))
		if r.has_point(_mouse) and not on:
			c.draw_rect(r, Color(INK, 0.6), false, 1.0)
		var t := "Set %d" % (i + 1)
		_text(t, Vector2(r.position.x + (r.size.x - UITheme.text_width(t)) / 2.0, r.position.y + (r.size.y - 11.0) / 2.0 + 1), PAPER_HI if on else INK, 1, true)
	# equipped slots (drop targets)
	for i in 3:
		var r := _slot_rect(i)
		var sd := Game.skill(i)
		var target := _dragging and _hover_slot == i
		var on := i == slot
		c.draw_rect(r, Color(INK, 0.88))
		var half := r.size.y / 2.0
		if sd:
			c.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), _el_col(sd))
			var ic := r.position + (Vector2(half, half) if port else Vector2(20, 20))
			var ir := (half - 4.0) if port else 11.0
			c.draw_circle(ic, ir, Color("2b2a55"))
			c.draw_arc(ic, ir, 0, TAU, 24, _el_col(sd), 1.0)
			SkillIcon.draw(c, sd.kind, ic, ir - 4.0, sd.icon_color)
			var cd := Game.skill_cooldown(sd)
			var st := SkillProgress.roman(Game.skill_progress.get_stage(sd.id))
			var pw := int(round(sd.power * Game.skill_progress.power_mult(sd.id)))
			if port:
				_content.draw_string(UITheme.bold(), r.position + Vector2(r.size.y + 2, 12), sd.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, PAPER_HI)
				_content.draw_string(UITheme.font(), r.position + Vector2(r.size.y + 2, 24), "CD %.1fs   Pow %d   Stage %s" % [cd, pw, st], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
			else:
				_content.draw_string(UITheme.bold(), r.position + Vector2(36, 12), sd.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, PAPER_HI)
				_content.draw_string(UITheme.font(), r.position + Vector2(36, 23), "CD %.1fs   Pow %d" % [cd, pw], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
				_content.draw_string(UITheme.font(), r.position + Vector2(36, 34), "Stage " + st, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)
		else:
			_content.draw_string(UITheme.font(), r.position + Vector2(r.size.y + 2 if port else 36.0, half + 3), "Empty: drag a skill here" if not (port and _picked >= 0) else "Tap to set the picked card here", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.MUTED)
		# key badge on the slot's corner
		var kb := Rect2(r.position + Vector2(r.size.x - 13, 3), Vector2(10, 10))
		c.draw_rect(kb, UITheme.GOLD if on else Color(UITheme.GOLD, 0.25))
		c.draw_string(UITheme.bold_ink(), Vector2(kb.position.x + 5 - UITheme.text_width(keys[i], UITheme.bold()) / 2.0, kb.position.y + 8), keys[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK)
		if target or (_picked >= 0 and not _dragging):
			c.draw_rect(r.grow(1), UITheme.FOCUS if target else Color(UITheme.FOCUS, 0.55), false, 2.0 if target else 1.0)
		elif on:
			c.draw_rect(r, UITheme.LANTERN, false, 1.0)
		elif _hover_slot == i:
			c.draw_rect(r, Color(UITheme.HOVER, 0.6), false, 1.0)



func _draw_skill_board(keys: Array, pulse: float) -> float:
	var c := _content
	var port := _portrait()
	# the board
	var hy := (_card_rect(0).position.y - 13.0) if port else 27.0
	_text("%s skills   %d / %d learned" % [Game.class_name_str(), Game.learned_skills().size(), _rows.size()], Vector2(12.0 if port else 142.0, hy), INK_SOFT)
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
			if port and i == _picked:
				_text("Tap a slot above", r.position + Vector2(r.size.x - 6 - UITheme.text_width("Tap a slot above"), 26), RED)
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
	var bottom := _card_rect(maxi(0, _rows.size() - 1)).end.y
	# milestone tiers (locked until 60 / 65)
	var my := (bottom + 8.0) if port else 173.0
	_text("Beyond the board", Vector2(12, my), INK_SOFT)
	for m in CombatTuning.milestones():
		my += 10
		var open := Game.hero_level >= int(m["level"])
		_tier_lock(Vector2(13, my + 1), open)
		_text("%s  Lv %d" % [String(m["name"]), int(m["level"])], Vector2(24, my), INK if open else Color(INK, 0.45))
	return my + 12.0


func _draw_skill_details(port: bool) -> void:
	var c := _content
	# details of the selected card
	if sel < _rows.size():
		var sd: SkillData = _rows[sel]["skill"]
		var box := Rect2(10, _panel.size.y - P_SKILL_FOOT + 4, _panel.size.x - 20, 36) if port else Rect2(142, 174, 256, 36)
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
		if port:
			_wrap(line, Vector2(box.position.x + 4, maxf(y, box.position.y + 22)), box.size.x - 8, RED if sp.can_evolve(sd.id, Game.hero_level) else INK_SOFT, 1)
		else:
			_text(line, Vector2(box.position.x + 4, maxf(y, box.position.y + 22)), RED if sp.can_evolve(sd.id, Game.hero_level) else INK_SOFT)


func _tier_lock(p: Vector2, open: bool) -> void:
	var col := RED if open else Color(INK, 0.45)
	_content.draw_arc(p + Vector2(4, 1), 2.5, PI, TAU if not open else PI * 1.6, 8, col, 1.0)
	_content.draw_rect(Rect2(p + Vector2(1, 1), Vector2(6, 5)), col)


# ---------- Hero card ----------

func _draw_hero() -> float:
	var c := _content
	var port := _portrait()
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
	var rx := 12.0 if port else 208.0
	var ry := 192.0 if port else 0.0  # portrait: the road sits under the card instead of beside it
	_text("The road to Lv %d" % cap, Vector2(rx, 27 + ry), INK_SOFT)
	var track := Rect2(rx + 2, 44 + ry, 186, 6)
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
	var ty := 70.0 + ry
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
	if not port:
		_footer("A / D  tab    K  close", "Tap a tab    X closes")
	return ty
