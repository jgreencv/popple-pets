extends NavPage
## v0.7 (reference batch 2, bible/REFERENCE-batch2-v0.7.md section 1): the Party screen. Route "popples/party",
## opened from Popples > a Popple > "Sheet and artifacts" (a hidden chapter, so the Popples page keeps its route).
## Left (portrait: a strip on top): the roster, the hero plus the party Popples, each card with a portrait, the
## level and a readiness quip (PoppleKit.quip). Right: the sheet of the focused unit: stat block with Move and
## Jump, Nature (lean and personality line), element and Bond tier, the three artifact slots, and the skills
## chart (learned and locked skills by form, PoppleKit.chart).
## Modes: "roster" (pick a unit) > "slots" (pick one of the 3 artifact slots) > "pick" (the equip list: category
## tabs, owned / in-use counts, a live stat preview on the stat block, a help box). Single taps: a card selects, a
## slot opens the equip list, a list row equips, a tab filters. The hero's sheet links to Hero > Showcase.

const P := preload("res://scripts/ui/nav/scroll_paper.gd")
const ROSTER_W := 150.0
const CARD_PITCH := 26.5
const PINK := Color("e87a9a")
const GLYPHS := {
	"fang": ["....#....", "...##....", "...###...", "..####...", "..#####..", ".######..", ".#######.", "########.", "........."],
	"shell": ["...###...", "..#####..", ".#######.", ".#.###.#.", "#########", "#.#####.#", "#########", ".#######.", "........."],
	"charm": ["....#....", "...###...", "..#####..", ".###.###.", "###...###", ".###.###.", "..#####..", "...###...", "....#...."],
	"trinket": ["..#####..", ".##...##.", "##.....##", "#.......#", "#.......#", "##.....##", ".##...##.", "..#####..", "........."],
}

var mode := "roster"  ## roster | slots | pick
var unit := 0         ## 0 = the hero, 1.. = Game.party.members[unit - 1]
var slot := 0
var cat := 0          ## 0 = all, 1.. = PoppleKit.categories()[cat - 1]
var pick := 0
var _list: Array = [] ## the equip list: [{id ("" = take off), name, free, owned, used}]
var _hover_unit := -1


func on_enter(arg: String = "") -> void:
	mode = "roster"
	unit = 0
	if arg.is_valid_int():
		for i in Game.party.members.size():
			if Game.party.members[i].uid == int(arg):
				unit = i + 1


func on_leave() -> void:
	mode = "roster"


func build() -> void:
	unit = clampi(unit, 0, Game.party.members.size())
	if unit == 0 and mode != "roster":
		mode = "roster"
	_build_list()
	rows = []  # a custom page: the base list is not used
	queue_redraw()


func popple() -> Popple:
	return Game.party.members[unit - 1] if unit > 0 and unit <= Game.party.members.size() else null


func _build_list() -> void:
	_list = []
	var p := popple()
	if p == null:
		return
	if String(p.artifacts[slot]) != "":
		_list.append({"id": "", "name": "Take off", "free": 1, "owned": 0, "used": 0})
	var cats := PoppleKit.categories()
	var want := String(cats[cat - 1].get("id", "")) if cat > 0 and cat <= cats.size() else ""
	var all := Game.all_popples()
	for a in PoppleKit.artifacts():
		var id := String(a.get("id", ""))
		var owned := int(Game.artifact_bag.get(id, 0))
		if owned <= 0 or (want != "" and String(a.get("cat", "")) != want):
			continue
		var used := PoppleKit.in_use(id, all)
		_list.append({"id": id, "name": String(a.get("name", id)), "free": owned - used, "owned": owned, "used": used})
	pick = clampi(pick, 0, maxi(0, _list.size() - 1))


## The slots of the focused Popple with the hovered list row tried on (the live preview).
func _preview_slots() -> Array:
	var p := popple()
	var s: Array = p.artifacts.duplicate()
	if mode == "pick" and pick < _list.size() and _can_pick(pick):
		s[slot] = String(_list[pick]["id"])
	return s


func _can_pick(i: int) -> bool:
	if i < 0 or i >= _list.size():
		return false
	var e: Dictionary = _list[i]
	return String(e["id"]) == "" or int(e["free"]) > 0 or String(popple().artifacts[slot]) == String(e["id"])


# ---------- geometry (page-local) ----------

func _roster_rect(i: int) -> Rect2:
	if portrait:
		var w := floorf(size.x / 7.0)
		return Rect2(i * w, 0, w - 2, 36)
	return Rect2(0, i * CARD_PITCH, ROSTER_W, CARD_PITCH - 2)


func _sheet() -> Rect2:
	if portrait:
		return Rect2(0, 52, size.x, size.y - 52)
	return Rect2(ROSTER_W + 6, 0, size.x - ROSTER_W - 6, size.y)


func _stats_rect() -> Rect2:
	var s := _sheet()
	return Rect2(s.position.x, s.position.y + 44, 100, 80)


func _side_rect() -> Rect2:  ## the artifact slots, or the equip list
	var s := _sheet()
	return Rect2(s.position.x + 106, s.position.y + 44, s.size.x - 106, 80)


func _bottom_rect() -> Rect2:  ## the skills chart, or the help box
	var s := _sheet()
	return Rect2(s.position.x, s.position.y + 128, s.size.x, minf(s.size.y - 128, 100 if portrait else 60))


func slot_rect(i: int) -> Rect2:
	var r := _side_rect()
	return Rect2(r.position.x, r.position.y + 12 + i * 23, r.size.x, 21)


func _tab_rect(i: int) -> Rect2:
	var r := _side_rect()
	var w := floorf(r.size.x / 5.0)
	return Rect2(r.position.x + i * w, r.position.y, w - 1, 13)


func _list_scroll() -> int:
	return clampi(pick - 2, 0, maxi(0, _list.size() - 5))


func pick_rect(i: int) -> Rect2:
	var r := _side_rect()
	var k := i - _list_scroll()
	if k < 0 or k >= 5:
		return Rect2()
	return Rect2(r.position.x, r.position.y + 15 + k * 13, r.size.x, 12)


func _link_rect() -> Rect2:  ## the hero sheet's "Open the Showcase" row
	var r := _side_rect()
	return Rect2(r.position.x, r.position.y + 12, r.size.x, 21)


# ---------- input ----------

func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	var n := Game.party.members.size() + 1
	match mode:
		"roster":
			match action:
				&"up", &"left":
					unit = posmod(unit - 1, n)
				&"down", &"right":
					unit = posmod(unit + 1, n)
				&"confirm":
					_confirm()
				_:
					return false
		"slots":
			match action:
				&"up":
					slot = posmod(slot - 1, PoppleKit.SLOTS)
				&"down":
					slot = posmod(slot + 1, PoppleKit.SLOTS)
				&"confirm":
					_confirm()
				_:
					return false
		"pick":
			match action:
				&"up":
					pick = posmod(pick - 1, maxi(1, _list.size()))
				&"down":
					pick = posmod(pick + 1, maxi(1, _list.size()))
				&"left":
					cat = posmod(cat - 1, PoppleKit.categories().size() + 1)
					pick = 0
					_build_list()
				&"right":
					cat = posmod(cat + 1, PoppleKit.categories().size() + 1)
					pick = 0
					_build_list()
				&"confirm":
					_confirm()
				_:
					return false
	queue_redraw()
	return true


func _confirm() -> void:
	match mode:
		"roster":
			if unit == 0:
				shell.goto("hero/gear")
			else:
				mode = "slots"
				slot = clampi(slot, 0, PoppleKit.SLOTS - 1)
		"slots":
			mode = "pick"
			pick = 0
			_build_list()
		"pick":
			_equip(pick)
	queue_redraw()


func _equip(i: int) -> void:
	var p := popple()
	if p == null or i < 0 or i >= _list.size():
		return
	var e: Dictionary = _list[i]
	if not _can_pick(i):
		say("Every %s is in use." % String(e["name"]))
		return
	if Game.equip_artifact(p, slot, String(e["id"])):
		say("%s: %s" % [p.display_name(), ("wears the %s." % String(e["name"])) if String(e["id"]) != "" else "slot cleared."])
		mode = "slots"
		_build_list()


func activate(_i: int) -> void:
	_confirm()


func on_tap(pos: Vector2) -> bool:
	for i in Game.party.members.size() + 1:
		if P.hit(_roster_rect(i), 26.0).has_point(pos) and _roster_rect(i).grow(2).has_point(pos):
			unit = i
			mode = "roster"
			_build_list()
			queue_redraw()
			return true
	if unit == 0:
		if _link_rect().has_point(pos):
			shell.goto("hero/gear")
			return true
		return false
	if mode == "pick":
		for i in PoppleKit.categories().size() + 1:
			if _tab_rect(i).grow(2).has_point(pos):
				cat = i
				pick = 0
				_build_list()
				queue_redraw()
				return true
		for i in _list.size():
			if pick_rect(i).has_point(pos):
				pick = i
				_equip(i)
				queue_redraw()
				return true
		return false
	for i in PoppleKit.SLOTS:
		if slot_rect(i).has_point(pos):
			slot = i
			mode = "pick"
			pick = 0
			_build_list()
			queue_redraw()
			return true
	return false


func on_hover(pos: Vector2) -> void:
	var h := -1
	for i in Game.party.members.size() + 1:
		if _roster_rect(i).has_point(pos):
			h = i
	if mode == "pick":
		for i in _list.size():
			if pick_rect(i).has_point(pos) and pick != i:
				pick = i
				queue_redraw()
	if h != _hover_unit:
		_hover_unit = h
		queue_redraw()


func on_back() -> bool:
	match mode:
		"pick":
			mode = "slots"
		"slots":
			mode = "roster"
		_:
			if shell:
				shell.goto("popples", str(popple().uid) if popple() else "")
			return true
	queue_redraw()
	return true


func confirm_label() -> String:
	match mode:
		"roster":
			return "Showcase" if unit == 0 else "Artifacts"
		"slots":
			return "Change"
		_:
			if pick < _list.size():
				return "Take off" if String(_list[pick]["id"]) == "" else ("Equip" if _can_pick(pick) else "")
	return ""


func footer_hint(touch_ui: bool) -> String:
	if touch_ui:
		return "Tap a card, then a slot"
	match mode:
		"roster":
			return "W / S  unit    J  open    K  back"
		"slots":
			return "W / S  slot    J  change    K  back"
	return "W / S  item    A / D  category    J  equip    K  back"


# ---------- drawing ----------

func _draw() -> void:
	for i in Game.party.members.size() + 1:
		_draw_card(_roster_rect(i), i)
	for i in range(Game.party.members.size() + 1, Party.PARTY_MAX + 1):
		var er := _roster_rect(i)
		P.cut_border(self, er, Color(UITheme.EDGE, 0.3), 2.0)
	if portrait:  # the strip has no room for words: the focused unit's quip sits under it
		P.text_c(self, size.x / 2.0, 39, P.fit("\"%s\"" % _quip(unit), size.x - 8), UITheme.MUTED)
	if unit == 0:
		_draw_hero_sheet()
	else:
		_draw_sheet(popple())


func _quip(i: int) -> String:
	if i == 0:
		var f := float(Game.hero_hp if Game.hero_hp >= 0 else Game.hero_max_hp()) / maxf(1.0, Game.hero_max_hp())
		return "Ready to go." if f >= 0.7 else ("I can keep going." if f >= 0.35 else "I need to catch my breath.")
	return PoppleKit.quip(Game.party.members[i - 1])


func _hero_face(box: Rect2) -> void:
	var path := HeroTier.thumb_path(Game.hero, HeroTier.look_tier(Game.hero_level))
	if ResourceLoader.exists(path):
		var t: Texture2D = load(path)
		var side := minf(t.get_width(), t.get_height() * 0.5)
		var k := minf(box.size.x, box.size.y) / side
		var dst := Rect2(box.get_center() - Vector2(side, side) * k / 2.0, Vector2(side, side) * k)
		draw_texture_rect_region(t, dst, Rect2((t.get_width() - side) / 2.0, 4, side, side))
	else:
		draw_rect(box.grow(-4), Color(UITheme.LANTERN, 0.5))


func _draw_card(r: Rect2, i: int) -> void:
	var on := i == unit
	var p: Popple = Game.party.members[i - 1] if i > 0 else null
	var out := i == 0 or (i - 1) < Party.FOLLOW_MAX
	P.card(self, r, UITheme.LANTERN if out else UITheme.EDGE, P.LACQUER_HI if on else P.LACQUER)
	var face := Rect2(r.position + Vector2(2, 2), Vector2(r.size.y - 4, r.size.y - 4)) if not portrait else r.grow(-2)
	draw_rect(face, P.LACQUER_LO)
	if p:
		P.draw_popple(self, p.species, face.grow(-1), 1.0 if portrait else 0.5, false, 0.45 if p.is_fainted() else 1.0)
	else:
		_hero_face(face)
	if portrait:
		P.badge(self, Rect2(r.position.x + 1, r.end.y - 10, 16, 9), str(p.level if p else Game.hero_level), UITheme.INK, UITheme.GOLD)
	else:
		var x := face.end.x + 4
		var lv := "Lv %d" % (p.level if p else Game.hero_level)
		var nm := p.display_name() if p else Game.hero_name()
		P.text(self, Vector2(x, r.position.y + 2), P.fit(nm, r.end.x - x - P.width(lv) - 8), UITheme.PAPER, false, true)
		P.text_r(self, r.end.x - 4, r.position.y + 2, lv, UITheme.GOLD)
		var q := _quip(i)
		var tired := p != null and (p.is_fainted() or float(p.hp) / maxf(1.0, p.max_hp()) < 0.35 or p.bond < 35.0)
		P.text(self, Vector2(x, r.position.y + 12), P.fit(q, r.end.x - x - 4), Color("ffb0a0") if tired else UITheme.MUTED)
	if on:
		P.focus_ring(self, r, UITheme.FOCUS if mode == "roster" else Color(UITheme.FOCUS, 0.45))
	elif i == _hover_unit:
		P.cut_border(self, r, Color(UITheme.HOVER, 0.45), 2.0)


func _stat_line(pos: Vector2, w: float, label: String, value: String, d: int) -> void:
	P.text(self, pos, label, UITheme.MUTED)
	P.text_r(self, pos.x + w - 26, pos.y, value, UITheme.PAPER, false, true)
	NavFrame.delta(self, Vector2(pos.x + w - 22, pos.y), d)


func _draw_header(s: Rect2, name_text: String, lv: int, sub: String) -> float:
	P.card(self, Rect2(s.position, Vector2(s.size.x, 40)), UITheme.LANTERN)
	var face := Rect2(s.position + Vector2(3, 3), Vector2(34, 34))
	draw_rect(face, P.LACQUER_LO)
	var x := face.end.x + 6
	P.text(self, Vector2(x, s.position.y + 3), name_text, UITheme.PAPER, false, true)
	P.text_r(self, s.end.x - 6, s.position.y + 3, "Lv %d" % lv, UITheme.GOLD, false, true)
	P.text(self, Vector2(x, s.position.y + 15), sub, UITheme.MUTED)
	return x


func _draw_sheet(p: Popple) -> void:
	if p == null:
		return
	var s := _sheet()
	var x := _draw_header(s, p.display_name(), p.level, "")
	P.draw_popple(self, p.species, Rect2(s.position + Vector2(4, 4), Vector2(32, 32)), 1.0)
	var ex := x
	if p.nickname != "":
		P.text(self, Vector2(ex, s.position.y + 15), p.species.display_name, UITheme.MUTED)
		ex += P.width(p.species.display_name) + 6
	for e in p.species.elements:
		ex += P.el_tag(self, Vector2(ex, s.position.y + 15), e) + 3
	var bt := "Bond %d" % p.bond_tier()
	P.text_r(self, s.end.x - 6, s.position.y + 15, bt, PINK)
	P.pips(self, Vector2(s.end.x - 6 - P.width(bt) - 34, s.position.y + 18), 6, p.bond_tier(), PINK, Color(PINK, 0.18), 3.0)
	var nat := PoppleKit.nature(p.nature)
	var nn := String(nat.get("name", "No nature"))
	P.text(self, Vector2(x, s.position.y + 27), nn, UITheme.LANTERN, false, true)
	var lx := x + P.width(nn, true) + 5
	P.text(self, Vector2(lx, s.position.y + 27), PoppleKit.lean_text(p.nature), UITheme.GOLD)
	lx += P.width(PoppleKit.lean_text(p.nature)) + 6
	P.text(self, Vector2(lx, s.position.y + 27), P.fit(String(nat.get("line", "")), s.end.x - lx - 6), UITheme.MUTED)
	# stat block, with the hovered artifact tried on
	var sr := _stats_rect()
	P.card(self, sr, UITheme.EDGE)
	var now := p.stats()
	var prev_slots := _preview_slots()
	var nxt := PoppleKit.apply(p.species.base_stats.at_level(p.level), p.nature, prev_slots)
	var y := sr.position.y + 3
	_stat_line(Vector2(sr.position.x + 5, y), sr.size.x - 6, "HP", "%d/%d" % [mini(p.hp, now.hp), now.hp], nxt.hp - now.hp)
	for k in ["pwr", "grd", "spr", "spd"]:
		y += 10.5
		_stat_line(Vector2(sr.position.x + 5, y), sr.size.x - 6, String(PoppleKit.STAT_NAMES[k]), str(int(now.get(k))), int(nxt.get(k)) - int(now.get(k)))
	var b0 := PoppleKit.bonus(p.artifacts)
	var b1 := PoppleKit.bonus(prev_slots)
	y += 11.5
	draw_rect(Rect2(sr.position.x + 4, y - 1, sr.size.x - 8, 1), Color(UITheme.EDGE, 0.5))
	_stat_line(Vector2(sr.position.x + 5, y + 1), sr.size.x - 6, "Move", str(PoppleKit.move_of(p)), int(b1["move"]) - int(b0["move"]))
	_stat_line(Vector2(sr.position.x + 5, y + 11.5), sr.size.x - 6, "Jump", str(PoppleKit.jump_of(p)), int(b1["jump"]) - int(b0["jump"]))
	if mode == "pick":
		_draw_picker()
		_draw_help()
	else:
		_draw_slots(p)
		_draw_chart(p)


func _glyph(pos: Vector2, cat_id: String, col: Color) -> void:
	var g: Array = GLYPHS.get(cat_id, GLYPHS["charm"])
	for yy in g.size():
		var line: String = g[yy]
		for xx in line.length():
			if line[xx] == "#":
				draw_rect(Rect2(pos + Vector2(xx, yy), Vector2(1, 1)), col)


func _rarity(a: Dictionary) -> Color:
	return PoppleKit.RARITY[clampi(int(a.get("rarity", 0)), 0, PoppleKit.RARITY.size() - 1)]


func _draw_slots(p: Popple) -> void:
	var r := _side_rect()
	var worn := 0
	for a in p.artifacts:
		worn += 1 if String(a) != "" else 0
	P.text(self, r.position + Vector2(1, 0), "Artifacts", UITheme.GOLD, false, true)
	P.text_r(self, r.end.x - 2, r.position.y, "%d / %d" % [worn, PoppleKit.SLOTS], UITheme.MUTED)
	for i in PoppleKit.SLOTS:
		var rr := slot_rect(i)
		var id := String(p.artifacts[i])
		var a := PoppleKit.artifact(id)
		var on := mode == "slots" and i == slot
		P.cut_rect(self, rr, P.LACQUER_HI if on else P.LACQUER, 2.0)
		P.cut_border(self, rr, Color(UITheme.EDGE, 0.75), 2.0)
		var ic := Rect2(rr.position + Vector2(3, 3), Vector2(15, 15))
		P.cell(self, ic, _rarity(a) if id != "" else UITheme.EDGE, false, id == "")
		if id == "":
			P.text(self, Vector2(ic.end.x + 5, rr.position.y + 5), "Empty slot %d" % (i + 1), Color(UITheme.MUTED, 0.7))
		else:
			_glyph(ic.position + Vector2(3, 3), String(a.get("cat", "")), _rarity(a))
			P.text(self, Vector2(ic.end.x + 5, rr.position.y + 1), P.fit(String(a.get("name", id)), rr.end.x - ic.end.x - 10), UITheme.PAPER, false, true)
			P.text(self, Vector2(ic.end.x + 5, rr.position.y + 11), PoppleKit.bonus_text(id), UITheme.GOOD)
		if on:
			P.focus_ring(self, rr)


func _draw_picker() -> void:
	var cats := PoppleKit.categories()
	for i in cats.size() + 1:
		var tr := _tab_rect(i)
		var on := i == cat
		draw_rect(tr, P.LACQUER_HI if on else P.LACQUER_LO)
		draw_rect(Rect2(tr.position.x, tr.end.y - 1, tr.size.x, 1), UITheme.FOCUS if on else Color(UITheme.EDGE, 0.6))
		var nm := "All" if i == 0 else String(cats[i - 1].get("name", ""))
		P.text_c(self, tr.get_center().x, tr.position.y + 1.5, P.fit(nm, tr.size.x - 2), UITheme.PAPER if on else UITheme.MUTED)
	if _list.is_empty():
		var r := _side_rect()
		P.text(self, r.position + Vector2(4, 22), "Nothing here yet.", UITheme.MUTED)
		return
	for i in _list.size():
		var rr := pick_rect(i)
		if rr.size == Vector2.ZERO:
			continue
		var e: Dictionary = _list[i]
		var on := i == pick
		var ok := _can_pick(i)
		draw_rect(rr, Color(P.LACQUER_HI if on else P.LACQUER, 0.95))
		var a := PoppleKit.artifact(String(e["id"]))
		if String(e["id"]) != "":
			_glyph(rr.position + Vector2(3, 1.5), String(a.get("cat", "")), Color(_rarity(a), 1.0 if ok else 0.4))
		P.text(self, rr.position + Vector2(16, 1), P.fit(String(e["name"]), rr.size.x - 50), Color(UITheme.PAPER, 1.0 if ok else 0.45), false, on)
		if String(e["id"]) != "":  # in use / owned, the FFT count
			P.text_r(self, rr.end.x - 4, rr.position.y + 1, "%d/%d" % [int(e["used"]), int(e["owned"])], UITheme.GOLD if ok else Color(UITheme.MUTED, 0.6))
		if on:
			draw_rect(Rect2(rr.position, Vector2(2, rr.size.y)), UITheme.FOCUS)
			draw_rect(rr, Color(UITheme.FOCUS, 0.8), false, 1.0)


func _draw_help() -> void:
	var r := _bottom_rect()
	P.card(self, r, UITheme.GOLD)
	if pick >= _list.size():
		P.text(self, r.position + Vector2(6, 5), "Artifacts come from dojos, treasure, the market and Resonance Gear.", UITheme.MUTED)
		return
	var e: Dictionary = _list[pick]
	var id := String(e["id"])
	if id == "":
		P.text(self, r.position + Vector2(6, 5), "Take off", UITheme.GOLD, false, true)
		P.text(self, r.position + Vector2(6, 17), "Clears slot %d. The artifact goes back to your stock." % (slot + 1), UITheme.PAPER)
		return
	var a := PoppleKit.artifact(id)
	P.text(self, r.position + Vector2(6, 5), String(a.get("name", id)), _rarity(a), false, true)
	P.text_r(self, r.end.x - 6, r.position.y + 5, PoppleKit.bonus_text(id), UITheme.GOOD)
	var y := P.wrap(self, r.position + Vector2(6, 17), r.size.x - 12, String(a.get("help", "")), UITheme.PAPER, false, 2)
	var note := "In use %d of %d." % [int(e["used"]), int(e["owned"])]
	if not _can_pick(pick):
		note += "  Take one off another Popple first."
	P.text(self, Vector2(r.position.x + 6, y + 2), note, UITheme.MUTED)


func _draw_chart(p: Popple) -> void:
	var r := _bottom_rect()
	P.text(self, r.position + Vector2(1, 0), "Skills", UITheme.GOLD, false, true)
	var key := "learned      locked"
	P.text_r(self, r.end.x - 2, r.position.y, key, UITheme.MUTED)
	var kx := r.end.x - 2 - P.width(key)
	draw_rect(Rect2(kx - 7, r.position.y + 3, 4, 4), UITheme.GOOD)
	draw_rect(Rect2(kx + P.width("learned      ") - 7, r.position.y + 3, 4, 4), Color(UITheme.MUTED, 0.5))
	var chart := PoppleKit.chart(p, Game.db)
	var h := minf(29.0 if portrait else 16.0, (r.size.y - 12) / maxf(1.0, chart.size()))
	var two := portrait and h >= 24.0  # portrait: the form on one line, its skills on the next
	var label_w := 66.0
	for i in chart.size():
		var row: Dictionary = chart[i]
		var rr := Rect2(r.position.x, r.position.y + 12 + i * h, r.size.x, h - 1)
		var state := String(row["state"])
		var locked := state == "locked"
		draw_rect(rr, Color(P.LACQUER_HI if state == "now" else P.LACQUER, 0.95))
		draw_rect(Rect2(rr.position, Vector2(2, rr.size.y)), UITheme.GOOD if not locked else Color(UITheme.MUTED, 0.4))
		var nm := String(row["name"]) if bool(row["known"]) or not locked else "?"
		var ty := 2.0 if two else (rr.size.y - 10) / 2.0
		var sy := 14.0 if two else (rr.size.y - 10) / 2.0
		P.text(self, rr.position + Vector2(5, ty), P.fit(nm, label_w - 8), UITheme.PAPER if not locked else UITheme.MUTED, false, state == "now")
		var skills: Array = row["skills"]
		var x := rr.position.x + (5.0 if two else label_w)
		if locked:
			var need := "Lv %d" % int(row["min_level"])
			if int(row["min_bond_tier"]) > 1:
				need += "  Bond %d" % int(row["min_bond_tier"])
			P.text_r(self, rr.end.x - 3, rr.position.y + ty, need, UITheme.GOLD)
		var avail := rr.end.x - x - (56.0 if locked and not two else 2.0)
		if skills.is_empty():
			P.text(self, Vector2(x, rr.position.y + sy), "Not designed yet", Color(UITheme.MUTED, 0.6))
			continue
		var cw := floorf(avail / skills.size())
		for k in skills.size():
			var sk: Dictionary = skills[k]
			var cx := x + k * cw
			var col: Color = Elements.COLORS.get(int(sk["element"]), UITheme.HP) if int(sk["element"]) >= 0 else Color("6fbf73")
			draw_rect(Rect2(cx, rr.position.y + sy + 2, 4, 6), Color(col, 0.35 if locked else 1.0))
			P.text(self, Vector2(cx + 7, rr.position.y + sy), P.fit(String(sk["name"]), cw - 10), Color(UITheme.PAPER, 0.45 if locked else 1.0))


func _draw_hero_sheet() -> void:
	var s := _sheet()
	var cd := Game.class_data()
	var x := _draw_header(s, Game.hero_name(), Game.hero_level, "")
	_hero_face(Rect2(s.position + Vector2(3, 3), Vector2(34, 34)))
	var cls := cd.display_name if cd else "Adventurer"
	P.text(self, Vector2(x, s.position.y + 15), cls, UITheme.LANTERN, false, true)
	var rd := Game.race_data()
	if rd:
		P.text(self, Vector2(x + P.width(cls, true) + 6, s.position.y + 15), String(rd.display_name), UITheme.MUTED)
	P.text(self, Vector2(x, s.position.y + 27), P.fit("\"%s\"" % _quip(0), s.end.x - x - 6), UITheme.MUTED)
	var sr := _stats_rect()
	P.card(self, sr, UITheme.EDGE)
	var st := Game.hero_stats()
	var hp := Game.hero_hp if Game.hero_hp >= 0 else st.hp
	var y := sr.position.y + 3
	_stat_line(Vector2(sr.position.x + 5, y), sr.size.x - 6, "HP", "%d/%d" % [mini(hp, st.hp), st.hp], 0)
	for k in ["pwr", "grd", "spr", "spd"]:
		y += 10.5
		_stat_line(Vector2(sr.position.x + 5, y), sr.size.x - 6, String(PoppleKit.STAT_NAMES[k]), str(int(st.get(k))), 0)
	y += 11.5
	draw_rect(Rect2(sr.position.x + 4, y - 1, sr.size.x - 8, 1), Color(UITheme.EDGE, 0.5))
	_stat_line(Vector2(sr.position.x + 5, y + 1), sr.size.x - 6, "Move", str(TacticsRules.mp_for(HeroClass.base_stats(Game.hero_class).spd)), 0)
	_stat_line(Vector2(sr.position.x + 5, y + 11.5), sr.size.x - 6, "Jump", str(int(TacticsRules.num("move", "climb_max", 1))), 0)
	var r := _side_rect()
	P.text(self, r.position + Vector2(1, 0), "Gear", UITheme.GOLD, false, true)
	var lr := _link_rect()
	P.cut_rect(self, lr, P.LACQUER_HI, 2.0)
	P.cut_border(self, lr, Color(UITheme.EDGE, 0.75), 2.0)
	P.text(self, lr.position + Vector2(6, 1), "Open the Showcase", UITheme.PAPER, false, true)
	P.text(self, lr.position + Vector2(6, 11), "Seven gear slots and the Resonance set", UITheme.MUTED)
	if mode == "roster":
		P.focus_ring(self, lr, Color(UITheme.FOCUS, 0.6))
	P.wrap(self, Vector2(r.position.x + 1, lr.end.y + 6), r.size.x - 2, "The hero wears gear. Popples wear artifacts: three each, picked on their own sheet.", UITheme.MUTED, false, 3)
	var b := _bottom_rect()
	P.card(self, b, UITheme.EDGE)
	P.text(self, b.position + Vector2(6, 5), "Party", UITheme.GOLD, false, true)
	var out := mini(Game.party.members.size(), Party.FOLLOW_MAX)
	P.wrap(self, b.position + Vector2(6, 17), b.size.x - 12,
		"%d of %d Popples with you, %d out in front. Pick a Popple to see its nature, skills and artifacts." % [Game.party.members.size(), Party.PARTY_MAX, out], UITheme.PAPER, false, 3)
