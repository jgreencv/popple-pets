extends NavPage
## v0.6 nav: the hub (Esc / the pause chip). A header (name, Lv, class, petals, play time), one tile per section
## with a live line, and two bars: Resume and Save game. Everything here acts on the first tap.

const SECTION_ICONS := {"hero": "head", "popples": "popples", "bag": "bag", "scroll": "scroll", "harvest": "harvest", "system": "system"}
const ACCENTS := {"hero": UITheme.LANTERN, "popples": Color("e88aa8"), "bag": Color("c89a5a"), "scroll": UITheme.PAPER_DEEP,
	"harvest": UITheme.GOOD, "system": UITheme.MUTED}
var _tiles := 0
var _hover := -1


func build() -> void:
	rows = []
	var secs := NavRegistry.sections()
	_tiles = mini(secs.size(), 6)
	for i in _tiles:
		var e: Dictionary = secs[i]
		var r := String(e["route"])
		rows.append({"text": String(e["title"]), "sub": _live(r, e), "route": r, "verb": "Open",
			"act": func() -> void: shell.goto(r)})
	rows.append({"text": "Resume", "verb": "Resume", "act": func() -> void: shell.close()})
	rows.append({"text": "Save game", "verb": "Save", "act": func() -> void:
		var ok := Game.save_game()
		say("Saved." if ok else "Could not save.")
		if ok and Game.request_dream("save"):
			Game.enter_dream()})
	super.build()


## One live line per tile.
func _live(r: String, e: Dictionary) -> String:
	match r:
		"hero":
			var gs := Game.equipment.gear_score(Game.gear) if Game.equipment else 0
			return "Lv %d  Gear %d" % [Game.hero_level, gs]
		"popples":
			var out := Game.party.team.size()
			var ev := Game.evolve_ready().size()
			return "%d out%s" % [out, (", %d can evolve" % ev) if ev > 0 else ""]
		"bag":
			var l := Game.bag.list()
			var first := ""
			if not l.is_empty():
				var nm := String(l[0]["def"]["name"])
				first = "%s x%d  " % [nm.get_slice(" ", nm.count(" ")), int(l[0]["count"])]
			return "%sPetals %d" % [first, Game.bag.petals]
		"scroll":
			return _goal()
		"harvest":
			if not Game.harvest_unlocked():
				return "Locked: seals %d / 3" % mini(3, Regions.badges(Game.HARVEST_REGION, Game.dojos_beaten))
			var back := Game.harvest_ready_count()
			return ("%d crew%s back" % [back, "" if back == 1 else "s"]) if back > 0 else "%d / %d crews out" % [Game.harvest_state.expeditions.size(), Game.harvest_slots()]
		"system":
			return load(NavRegistry.PAGE_DIR + "page_system.gd")._saved_line() if Game.has_save() else "Save, load, screen"
	return NavRegistry.badge(e)


static func _goal() -> String:
	var f := Game.flags
	if StoryAct1.road_open(f):  # follow-up: on the road north the tile names the next seal and its town
		var jr := StoryAct1.journey_rows(f, Game.dojos_beaten)
		if jr.size() > 1:
			return "%s. %s" % [String(jr[1].get("text", "")), String(jr[1].get("sub", "")).get_slice(".", 0)]
		return "Act 1: the road north"
	var cur := StoryAct1.current(f, Game.contracted.size(), Game.dojos_beaten)
	return String(StoryAct1.step(cur).get("goal", "Explore Suiren"))


func _cols() -> int:
	return 2 if portrait else 3


func _close_rect() -> Rect2:
	return Rect2(size.x - 34, 0, 34, 32)


func row_rect(i: int) -> Rect2:
	if i < 0 or i >= rows.size():
		return Rect2()
	var cols := _cols()
	if i < _tiles:
		var tw := floorf((size.x - 8.0 * (cols - 1)) / cols)
		var top := 40.0 if portrait else 36.0
		var nrows := ceili(_tiles / float(cols))
		var room := size.y - (96.0 if portrait else 36.0) - 22.0 - top  # leave a line for the message above the bars
		var th := minf(92.0 if portrait else 80.0, floorf((room - 8.0 * (nrows - 1)) / maxf(1.0, nrows)))
		return Rect2((i % cols) * (tw + 8.0), top + (i / cols) * (th + 8.0), tw, th)
	var k := i - _tiles
	if portrait:
		return Rect2(0, size.y - (96.0 if k == 0 else 48.0), size.x, 44)
	var w := floorf((size.x - 8.0) / 2.0)
	return Rect2(k * (w + 8.0), size.y - 36.0, w, 34)


func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	var cols := _cols()
	var n := rows.size()
	var resume := _tiles
	var save := _tiles + 1
	match action:
		&"confirm":
			activate(sel)
			return true
		&"left", &"right":
			var d := -1 if action == &"left" else 1
			if sel < _tiles:
				var c := sel % cols + d
				if c >= 0 and c < cols and sel + d < _tiles:
					sel += d
			elif not portrait:
				sel = resume if d < 0 else save
		&"up":
			if sel >= _tiles:
				if portrait and sel == save:
					sel = resume
				else:
					var last_row := (_tiles - 1) / cols
					sel = mini(_tiles - 1, last_row * cols + (0 if sel == resume else cols - 1))
			elif sel >= cols:
				sel -= cols
		&"down":
			if sel < _tiles:
				if sel + cols < _tiles:
					sel += cols
				else:
					sel = resume if (portrait or sel % cols == 0) else save
			elif portrait and sel == resume:
				sel = save
		_:
			return false
	sel = clampi(sel, 0, n - 1)
	queue_redraw()
	return true


func on_tap(pos: Vector2) -> bool:
	if _close_rect().grow(1).has_point(pos):
		shell.close()
		return true
	for i in rows.size():
		if row_rect(i).has_point(pos):
			sel = i
			activate(i)
			return true
	return false


func on_hover(pos: Vector2) -> void:
	var h := -1
	for i in rows.size():
		if row_rect(i).has_point(pos):
			h = i
	if h != _hover:
		_hover = h
		queue_redraw()


func confirm_label() -> String:
	return ""


func footer_hint(touch: bool) -> String:
	return "Tap a tile" if touch else "Arrows  move    J  open    Q / E  sections    K  resume"


func _draw() -> void:
	# header: name, Lv, class, petals, play time
	var hr := Rect2(0, 0, size.x - 38, 32)
	draw_rect(hr, Color(UITheme.LACQUER, 0.85))
	draw_rect(Rect2(hr.position.x, hr.end.y - 1, hr.size.x, 1), Color(UITheme.GOLD, 0.5))
	draw_string(UITheme.bold(), Vector2(8, 22), Game.hero_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_BIG, UITheme.GOLD)
	var nx := 14.0 + UITheme.text_width(Game.hero_name(), UITheme.bold(), UITheme.FONT_BIG)
	var t := int(Game.play_time)
	if portrait:
		NavFrame.text(self, Vector2(nx, 5), "Lv %d  %s" % [Game.hero_level, Game.class_name_str()], UITheme.PAPER)
		NavFrame.text(self, Vector2(nx, 17), "Petals %d   %d:%02d" % [Game.bag.petals, t / 3600, (t / 60) % 60], UITheme.MUTED)
	else:
		NavFrame.text(self, Vector2(nx, 5), "Lv %d  %s %s" % [Game.hero_level, Game.race_name(), Game.class_name_str()], UITheme.PAPER)
		NavFrame.text(self, Vector2(nx, 17), "Paused", UITheme.MUTED)
		var right := "Petals %d     Play %d:%02d" % [Game.bag.petals, t / 3600, (t / 60) % 60]
		NavFrame.text(self, Vector2(hr.end.x - 8 - UITheme.text_width(right), 11), right, UITheme.XP)
	var cr := _close_rect()
	draw_rect(cr, Color(UITheme.SEAL, 0.3))
	draw_rect(cr, UITheme.SEAL, false, 1.0)
	var cc := cr.get_center().floor()
	for k in 9:
		draw_rect(Rect2(cc + Vector2(-4 + k, -4 + k), Vector2(1, 1)), UITheme.PAPER)
		draw_rect(Rect2(cc + Vector2(4 - k, -4 + k), Vector2(1, 1)), UITheme.PAPER)
	# tiles
	for i in _tiles:
		_draw_tile(row_rect(i), rows[i], i == sel, i == _hover)
	# bars
	for k in 2:
		var i := _tiles + k
		var r := row_rect(i)
		NavFrame.button(self, r, String(rows[i]["text"]), i == sel or i == _hover, UITheme.LANTERN if k == 0 else UITheme.GOOD)
	# the message (Saved.) sits between the tiles and the bars
	if shell and shell._msg_t > 0.0:
		var y := row_rect(_tiles).position.y - 18.0
		var w := UITheme.text_width(shell._msg) + 16.0
		var mr := Rect2(roundf((size.x - w) / 2.0), y, w, 15)
		draw_rect(mr, UITheme.INK)
		draw_rect(mr, UITheme.GOLD, false, 1.0)
		NavFrame.text(self, mr.position + Vector2(8, 2), shell._msg, UITheme.GOLD)


func _draw_tile(r: Rect2, row: Dictionary, on: bool, hover: bool) -> void:
	var id := String(row.get("route", ""))
	var acc: Color = ACCENTS.get(id, UITheme.LANTERN)
	draw_rect(r, UITheme.PANEL if on else UITheme.LACQUER)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), acc)
	draw_rect(r, UITheme.EDGE, false, 1.0)
	draw_rect(r.grow(-3), Color(UITheme.GOLD, 0.18), false, 1.0)
	# icon well
	var well := Rect2(r.position + Vector2(10, 12), Vector2(30, 30))
	draw_rect(well, Color(UITheme.INK, 0.8))
	draw_rect(well, Color(acc, 0.6), false, 1.0)
	NavIcons.draw(self, String(SECTION_ICONS.get(id, "seal")), well.position + Vector2(3, 3), 2.0, acc)
	draw_string(UITheme.bold(), r.position + Vector2(48, 34), String(row["text"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 52, UITheme.FONT_BIG,
		UITheme.GOLD if on else UITheme.PAPER)
	var sub := String(row.get("sub", ""))
	NavFrame.wrap(self, r.position + Vector2(10, r.size.y - (34.0 if portrait else 24.0)), r.size.x - 18, sub, UITheme.MUTED, 3 if portrait else 2)
	if on:
		draw_rect(r.grow(1), UITheme.FOCUS, false, 1.0)
		draw_rect(Rect2(r.position + Vector2(-1, -1), Vector2(6, 2)), UITheme.FOCUS)
	elif hover:
		draw_rect(r, Color(UITheme.HOVER, 0.5), false, 1.0)
