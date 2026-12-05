extends SceneTree
## v0.6 nav (Worker 2): stand-alone harness for the page files, before the shell (menus.gd) is merged.
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tests/nav_pages_harness.gd -- OUTDIR [portrait]
## Boots Game like tests/shots/shots.gd, puts each page in a lacquer frame at the NAV-SPEC section 3 body rect,
## drives it through the NavPage interface (on_tap, handle_action, on_back) and saves screenshots.
## The frame drawn here is a stand-in for the shell, only so the pages can be judged in place.

var out := "/tmp/w2shots"
var portrait := false
var _frame: Control
var _page  ## the NavPage (untyped: the harness compiles before the autoloads exist)
var _chapters: Array = []
var _chapter := 0
var _section := ""
var fails := 0

const SECTIONS := ["Hero", "Popples", "Bag", "Scroll", "Harvest", "System"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	portrait = args.size() > 1 and args[1] == "portrait"
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(("p-" if portrait else "l-") + name + ".png"))
	print("shot ", name)


func check(ok: bool, msg: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + msg)
	if not ok:
		fails += 1


func _run() -> void:
	var g: Node = root.get_node("/root/Game")
	var L: Node = root.get_node("/root/Layout")
	await wait(0.3)
	if portrait:
		DisplayServer.window_set_size(Vector2i(540, 960))
		root.size = Vector2i(540, 960)
		await wait(0.4)
	print("layout ", L.mode, " ui ", L.call("size"))
	_setup_state(g)
	var ui := Control.new()
	ui.theme = UITheme.get_theme()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	var field := ColorRect.new()
	field.color = Color("3a5a48")
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(field)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.07, 0.125, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(dim)
	_frame = Control.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.draw.connect(_draw_frame)
	ui.add_child(_frame)
	await _bag(g)
	await _popples(g)
	await _scroll(g)
	await _road(g)
	print("harness fails: ", fails)
	quit(1 if fails > 0 else 0)


func _setup_state(g: Node) -> void:
	g.choose_hero("boy")
	g.hero_level = 37
	g.hero_xp = 1200
	var db: SpeciesDB = g.db
	for id in [&"ripplet", &"kindlit", &"koiloo", &"yukip"]:
		if db.has(id):
			var p := Popple.create(db.get_species(id), 9 + randi() % 6)
			p.bond = 25.0 + (randi() % 60)
			g.party.add(p)
	var ms: Array = g.party.members
	(ms[1] as Popple).hp = int((ms[1] as Popple).max_hp() * 0.4)
	(ms[3] as Popple).hp = 0
	if ms.size() > 4:
		(ms[4] as Popple).hp = int((ms[4] as Popple).max_hp() * 0.7)
	var extra := Popple.create(db.get_species(&"dipdot"), 7)
	g.party.harvest.append(extra)
	g.bag.items["tea"] = 3
	g.bag.petals = 340
	for r in [1, 3]:
		var gs := GearSet.starter(g.class_data(), r)
		gs.display_name = ["Reed Guard Set", "Ember Ward Set"][[1, 3].find(r)]
		g.gear_bag.append(gs)
	g.harvest_state.goods = {"copper_ore": [4, 1, 0], "tea_leaf": [6, 0, 1], "river_fish": [2, 0, 0], "jade": [0, 0, 1]}
	g.seen_species = PackedStringArray(["foxkit", "froggle", "ripplet", "kindlit", "koiloo", "yukip", "dipdot", "gillbub", "nukko"])
	g.contracted = PackedStringArray(["ripplet", "kindlit", "koiloo", "yukip"])
	g.dojos_beaten = PackedStringArray(["tide"])
	g.calmed = 7
	g.play_time = 3725.0
	g.skill_progress.uses[String(g.equipped[0])] = 30


## Opens a page in the stand-in frame. chapters: the section's chapter titles ([] = none).
func _open(script: String, route: String, section: String, chapters: Array, chapter: int, arg := "") -> void:
	if _page:
		_page.on_leave()
		_page.queue_free()
		await process_frame
	_section = section
	_chapters = chapters
	_chapter = chapter
	_page = load(script).new()
	_page.route = route
	_page.portrait = portrait
	var body := _body_rect()
	_page.position = body.position
	_frame.add_child(_page)
	_page.on_enter(arg)
	_page.build()
	_page.relayout(body.size, portrait)
	_frame.queue_redraw()
	await wait(0.15)


func _ui() -> Vector2:
	return root.get_node("/root/Layout").call("size")


func _safe() -> Rect2:
	return root.get_node("/root/Layout").call("safe")


func _body_rect() -> Rect2:
	if portrait:
		var sa := _safe()
		var h := sa.size.y
		var r := Rect2(4, 72, 262, h - 72 - 52) if not _chapters.is_empty() else Rect2(4, 40, 262, h - 40 - 52)
		r.position += sa.position
		return r
	return Rect2(8, 66, 464, 162) if not _chapters.is_empty() else Rect2(8, 38, 464, 190)


func act(a: StringName) -> void:
	var used: bool = _page.handle_action(a)
	if not used and a == &"cancel":
		_page.on_back()
	_frame.queue_redraw()
	await wait(0.05)


func tap_local(p: Vector2) -> void:
	_page.on_tap(p)
	_frame.queue_redraw()
	await wait(0.05)


func _draw_frame() -> void:
	var c := _frame
	var fr: Rect2
	var sa := _safe()
	if portrait:
		fr = Rect2(sa.position + Vector2(4, 4), Vector2(262, sa.size.y - 8))
	else:
		fr = Rect2(8, 6, 464, 258)
	var P := ScrollPaper
	c.draw_rect(fr.grow(2), Color(UITheme.INK, 0.94))
	c.draw_rect(Rect2(fr.position - Vector2(2, 2), Vector2(fr.size.x + 4, 2)), UITheme.LANTERN)
	P.cut_border(c, fr.grow(-2), Color(UITheme.GOLD, 0.55), 1.0)
	for k in 4:
		var kp := Vector2(fr.position.x + 1 if k % 2 == 0 else fr.end.x - 6, fr.position.y + 1 if k < 2 else fr.end.y - 6)
		c.draw_rect(Rect2(kp, Vector2(5, 5)), UITheme.GOLD)
		c.draw_rect(Rect2(kp + Vector2(1, 1), Vector2(3, 3)), P.WOOD)
		c.draw_rect(Rect2(kp + Vector2(2, 2), Vector2(1, 1)), UITheme.GOLD)
	# ribbon of tags
	var tw := 39.0 if portrait else 64.0
	var th := 34.0 if portrait else 28.0
	var x0 := fr.position.x + (0.0 if portrait else 22.0)
	for i in SECTIONS.size():
		var on: bool = SECTIONS[i] == _section
		var r := Rect2(x0 + i * (tw + (0.0 if portrait else 6.0)) + 1, fr.position.y + (2 if on else 0), tw - 2, th - 4)
		P.cut_rect(c, r, P.PAPER_DEEP if on else P.WOOD, 2.0)
		if not on:
			c.draw_rect(Rect2(r.position.x + 2, r.position.y, r.size.x - 4, 1), P.WOOD_HI)
		var t: String = SECTIONS[i] if not portrait else String(SECTIONS[i]).left(4)
		P.text_c(c, r.get_center().x, r.position.y + (r.size.y - 10) / 2.0, t, P.INK if on else UITheme.PAPER, on, on)
	if not _chapters.is_empty():
		var cy := fr.position.y + (36.0 if portrait else 32.0)
		var cw := (262.0 / _chapters.size()) if portrait else 76.0
		for i in _chapters.size():
			var r := Rect2(fr.position.x + i * cw + 1, cy, cw - 2, 26.0 if portrait else 22.0)
			var on := i == _chapter
			P.cut_rect(c, r, P.PAPER_DEEP if on else Color(P.PAPER_DEEP, 0.18), 1.0)
			P.text_c(c, r.get_center().x + (3 if on else 0), r.position.y + (r.size.y - 10) / 2.0, _chapters[i], P.INK if on else UITheme.PAPER, on)
			if on:
				c.draw_circle(Vector2(r.position.x + 7, r.get_center().y).round(), 2, P.SEAL)
	# footer
	var foot := Rect2(fr.position.x, fr.end.y - (46.0 if portrait else 32.0), fr.size.x, 46.0 if portrait else 32.0)
	c.draw_rect(Rect2(foot.position.x + 4, foot.position.y, foot.size.x - 8, 1), Color(UITheme.GOLD, 0.3))
	var bh := 40.0 if portrait else 26.0
	var back := Rect2(foot.position.x + 4, foot.position.y + 3, 60, bh)
	P.cut_rect(c, back, P.WOOD, 2.0)
	P.text_c(c, back.get_center().x, back.position.y + (bh - 10) / 2.0, "Back", UITheme.PAPER)
	if _page:
		var lab: String = _page.confirm_label()
		if lab != "":
			var cwid := 130.0 if portrait else 110.0
			var cr := Rect2(foot.end.x - cwid - 4, foot.position.y + 3, cwid, bh)
			P.cut_rect(c, cr, UITheme.LANTERN, 2.0)
			P.text_c(c, cr.get_center().x, cr.position.y + (bh - 10) / 2.0, lab, P.INK, true, true)
		var hint: String = _page.footer_hint(portrait)
		var msg: String = _page.get_meta(&"last_say", "") if _page.has_meta(&"last_say") else ""
		var hx := back.end.x + 6
		var hw := foot.size.x - 60 - (140 if portrait else 120) - 12
		if msg != "":
			P.text(c, Vector2(hx, foot.position.y + (bh - 6) / 2.0), P.fit(msg, hw), UITheme.GOLD)
		else:
			P.text(c, Vector2(hx, foot.position.y + (bh - 6) / 2.0), P.fit(hint, hw), UITheme.MUTED)


# ---------- steps ----------

func _bag(g: Node) -> void:
	await _open("res://scripts/ui/nav/page_bag.gd", "bag", "Bag", [], 0)
	await shot("bag-all")
	var pg = _page
	await tap_local((pg.call("filter_rect", 2) as Rect2).get_center())
	await shot("bag-gear")
	await tap_local((pg.call("filter_rect", 3) as Rect2).get_center())
	await act(&"right")
	await shot("bag-goods")
	await tap_local((pg.call("filter_rect", 4) as Rect2).get_center())
	await shot("bag-key-empty")
	await tap_local((pg.call("filter_rect", 1) as Rect2).get_center())
	await tap_local((pg.call("cell_rect", 0) as Rect2).get_center())
	await shot("bag-items-tea")
	check(pg.confirm_label() == "Use", "tea: Confirm says Use")
	await act(&"confirm")
	check(String(pg.get("mode")) == "targets", "Use opens the target list")
	var hurt: Popple = g.party.members[1]
	var hp0 := hurt.hp
	var tea0: int = g.bag.count("tea")
	# select the hurt Popple's row (index 2: hero, member 0, member 1) with single taps, then give
	await tap_local(pg.row_rect(2).get_center())
	await shot("bag-target")
	check(pg.confirm_label() == "Give", "target: Confirm says Give")
	await tap_local(pg.row_rect(2).get_center())
	check(hurt.hp > hp0 and g.bag.count("tea") == tea0 - 1, "second tap gives one tea (HP %d -> %d)" % [hp0, hurt.hp])
	check(String(pg.get("mode")) == "targets", "stays in the list while tea is left")
	check(bool(pg.rows[4].get("disabled", false)), "the knocked-out Popple is disabled")
	await shot("bag-given")
	await act(&"cancel")
	check(String(pg.get("mode")) == "grid", "Back returns to the grid")
	await act(&"up")
	check(bool(pg.get("_on_filters")), "Up from the top row focuses the filter tabs")
	await act(&"right")
	await shot("bag-filter-focus")


func _popples(g: Node) -> void:
	await _open("res://scripts/ui/nav/page_popples.gd", "popples", "Popples", [], 0)
	await shot("popples")
	var pg = _page
	var rows: Array = pg.rows
	check(String(rows[0].get("text", "")).begins_with("Test") == false and String(rows[0].get("text", "")) != "", "first row is a party member when nothing is ready")
	await tap_local(pg.row_rect(1).get_center())
	await shot("popples-detail")
	await tap_local(pg.row_rect(1).get_center())
	check(String(pg.get("mode")) == "actions", "second tap on a member opens its actions")
	await shot("popples-actions")
	await act(&"cancel")
	# ready an evolution through the test row
	var ti := -1
	for i in pg.rows.size():
		if String(pg.rows[i].get("text", "")).begins_with("Test"):
			ti = i
	check(ti >= 0, "test row present")
	await tap_local(pg.row_rect(ti).get_center())
	pg.build()
	check(String(pg.rows[0].get("text", "")).begins_with("Evolve"), "ready evolution is row 0: %s" % pg.rows[0].get("text", ""))
	await shot("popples-evolve-banner")
	await tap_local(pg.row_rect(4).get_center())
	await shot("popples-detail-yukip")


func _scroll(g: Node) -> void:
	var ch := ["Popple Log", "Skills", "Dojos", "Journey"]
	await _open("res://scripts/ui/nav/page_scroll_log.gd", "scroll/log", "Scroll", ch, 0)
	await shot("scroll-log")
	for i in 3:
		await act(&"down")
	await shot("scroll-log-ripplet")
	for i in 12:
		await act(&"down")
	await shot("scroll-log-unknown")
	await _open("res://scripts/ui/nav/page_scroll_skills.gd", "scroll/skills", "Scroll", ch, 1)
	await shot("scroll-skills")
	var pg = _page
	await tap_local((pg.call("card_rect", 3) as Rect2).get_center())
	check(pg.wants_slot_keys(), "a tapped card is picked up")
	await shot("scroll-skills-picked")
	await tap_local((pg.call("slot_rect", 1) as Rect2).get_center())
	check(g.equipped[1] == (pg.rows[3]["skill"] as SkillData).id, "tap card then slot equips it to E")
	await act(&"up")
	await act(&"up")
	await act(&"up")
	var st0: int = g.skill_progress.get_stage(g.equipped[0])
	await act(&"confirm")
	check(g.skill_progress.get_stage(g.equipped[0]) == st0 + 1, "J on a ready card evolves it")
	await act(&"down")
	await act(&"confirm")
	check(pg.wants_slot_keys(), "J on a card that cannot evolve picks it up")
	await act(&"right")
	await shot("scroll-skills-keys-picked")
	await act(&"slot_3")
	check(not pg.wants_slot_keys(), "F sets it and puts it down")
	await act(&"aux_2")
	check(g.loadouts.active == 1, "key 2 swaps to loadout 2")
	await shot("scroll-skills-loadout2")
	await act(&"aux_1")
	await _open("res://scripts/ui/nav/page_scroll_dojos.gd", "scroll/dojos", "Scroll", ch, 2)
	await shot("scroll-dojos")
	await _open("res://scripts/ui/nav/page_scroll_journey.gd", "scroll/journey", "Scroll", ch, 3)
	await shot("scroll-journey")


func _road(_g: Node) -> void:
	await _open("res://scripts/ui/nav/page_hero_road.gd", "hero/road", "Hero", ["Showcase", "Resonance", "Road"], 2)
	await shot("hero-road")
	if portrait:
		_page.scroll = maxf(0.0, _page.content_height() - _page.size.y)
		_page.queue_redraw()
		await shot("hero-road-scrolled")
