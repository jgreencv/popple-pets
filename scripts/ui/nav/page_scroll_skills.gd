extends NavPage
## v0.6 nav (NAV-SPEC section 8): Scroll > Skills, the v0.4 skill board ported as it was: loadout chips, the three
## Q / E / F slots, the class's skill cards (icon, element, cooldown, power, the I-II-III track, the Evolve chip),
## the selected card's details and the locked milestone tiers. One change: J / Confirm on a card evolves it when
## ready, otherwise picks it up; then Q / E / F, or A / D and J, or a tap on a slot sets it; Back puts it down.
## While a card is picked up wants_slot_keys() is true (the shell sends Q / E / F here instead of cycling).
## Touch: tap a card (it is picked up), then tap a slot (two operands, so two taps); a tap on the Evolve chip
## evolves at once. A tap on the picked card again puts it down.
## Drag a card (or a slot) onto a slot with the mouse or a held finger. 1 / 2 and pad LT swap loadouts.
## card_rect(i) and slot_rect(i) stay public (page-local, scrolled) for the shots tests.

const P := preload("res://scripts/ui/nav/scroll_paper.gd")
const KEYS := ["Q", "E", "F"]
const FOLD := 154.0  ## landscape: the left page (loadout and slots) ends here

var slot := 0  ## the slot cursor (where J / a slot key sets a picked card)
var _picked := -1  ## board card picked up, waiting for a slot
var _drag_id: StringName = &""
var _drag_from := -1  ## slot the drag started on (-1 = a board card)
var _dragging := false
var _mouse := Vector2(-100, -100)
var _hover := -1
var _hover_slot := -1
var _clip: Control
var _over: Control


func _ready() -> void:
	clip_contents = true
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.draw.connect(_draw_board)
	add_child(_clip)
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_ghost)
	add_child(_over)


func _process(_d: float) -> void:
	if visible and _any_ready():
		queue_redraw()


func on_leave() -> void:
	_picked = -1
	_end_drag()


func build() -> void:
	rows = []
	for id in SkillProgress.board(Game.hero_class):
		var sd := SkillDB.get_skill(id)
		if sd == null:
			continue
		var lv := SkillProgress.learn_level(Game.hero_class, id)
		rows.append({"text": sd.display_name, "skill": sd, "locked": lv > Game.hero_level, "learn": lv,
			"dash": id == DashSlot.dash_id(Game.hero_class),  # v0.6.1 nav: the dash is fixed on R, never in Q / E / F
			"act": func() -> void: _card_confirm(sd)})
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))
	if _picked >= rows.size():
		_picked = -1
	_layout_children()
	super.build()


func relayout(p_size: Vector2, p_portrait: bool) -> void:
	portrait = p_portrait
	size = p_size
	_end_drag()
	_layout_children()
	scroll = clampf(scroll, 0.0, maxf(0.0, content_height() - size.y))
	queue_redraw()


func _layout_children() -> void:
	if _clip == null:
		return
	var b := _board_area()
	_clip.position = b.position
	_clip.size = b.size
	_over.position = Vector2.ZERO
	_over.size = size


# ---------- geometry (page-local) ----------

func _board_area() -> Rect2:
	if portrait:
		return Rect2(0, 86, size.x, maxf(40.0, size.y - 86 - 46))
	return Rect2(FOLD + 4, 16, size.x - FOLD - 8, 108)


func _details_rect() -> Rect2:
	if portrait:
		return Rect2(4, size.y - 44, size.x - 8, 42)
	return Rect2(FOLD + 6, 126, size.x - FOLD - 12, 34)


func card_rect(i: int) -> Rect2:
	var b := _board_area()
	if portrait:
		return Rect2(6, b.position.y + 13 + i * 44 - scroll, size.x - 12, 40)
	var w := minf(146.0, floorf((b.size.x - 12.0) / 2.0))  # two columns that end inside the board
	return Rect2(b.position.x + 4 + (i % 2) * (w + 4), b.position.y + 2 + (i / 2) * 44 - scroll, w, 40)


func slot_rect(i: int) -> Rect2:
	if portrait:
		var w := floorf((size.x - 8 - 8) / 3.0)
		return Rect2(4 + i * (w + 4), 32, w, 48)
	return Rect2(6, 30 + i * 44, FOLD - 12, 40)


func chip_rect(i: int) -> Rect2:
	if portrait:
		return Rect2(62 + i * 52, 2, 48, 26)
	return Rect2(54 + i * 46, 4, 42, 18)


## The Evolve chip on a card (empty when the card cannot evolve now).
func evolve_rect(i: int) -> Rect2:
	if i < 0 or i >= rows.size() or bool(rows[i].get("locked", false)):
		return Rect2()
	var sd: SkillData = rows[i]["skill"]
	if not Game.skill_progress.can_evolve(sd.id, Game.hero_level):
		return Rect2()
	var r := card_rect(i)
	var w := UITheme.text_width("Evolve") + 6
	var eq := Game.equipped.find(sd.id)
	return Rect2(r.position + Vector2(r.size.x - w - (14 if eq >= 0 else 2), 2), Vector2(w, 10)).grow(3)


func row_rect(i: int) -> Rect2:
	return card_rect(i)


func _board_content_h() -> float:
	var n := rows.size()
	var cards := (n * 44.0 + 13.0) if portrait else (ceilf(n / 2.0) * 44.0 + 2.0)
	return cards + 10.0 + CombatTuning.milestones().size() * 10.0 + 14.0


func content_height() -> float:
	return size.y + maxf(0.0, _board_content_h() - _board_area().size.y)


func wants_slot_keys() -> bool:
	return _picked >= 0


func _card_at(p: Vector2) -> int:
	if not _board_area().has_point(p):
		return -1
	for i in rows.size():
		if card_rect(i).has_point(p):
			return i
	return -1


func _slot_at(p: Vector2) -> int:
	for i in 3:
		if slot_rect(i).has_point(p):
			return i
	return -1


func _any_ready() -> bool:
	for r in rows:
		if not bool(r.get("locked", false)) and Game.skill_progress.can_evolve((r["skill"] as SkillData).id, Game.hero_level):
			return true
	return false


func _keep_visible() -> void:
	if sel < 0 or sel >= rows.size():
		return
	var b := _board_area()
	var r := card_rect(sel)
	if r.position.y < b.position.y:
		scroll -= b.position.y - r.position.y + 2
	elif r.end.y > b.end.y:
		scroll += r.end.y - b.end.y + 2
	scroll = clampf(scroll, 0.0, maxf(0.0, content_height() - size.y))


# ---------- actions ----------

func _equip(sd: SkillData, to_slot: int = -1) -> void:
	if to_slot >= 0:
		slot = to_slot
	var lv := SkillProgress.learn_level(Game.hero_class, sd.id)
	if lv > Game.hero_level:
		say("%s is learned at Lv %d." % [sd.display_name, lv])
		return
	if not Game.equip_skill(slot, sd.id):
		say("Skills can only be changed out of combat.")
		return
	say("%s set to %s." % [sd.display_name, KEYS[slot]])


## J / Confirm on a card: evolve it when ready, otherwise pick it up for a slot (touch: the Evolve chip evolves).
func _card_confirm(sd: SkillData) -> void:
	if Game.skill_progress.can_evolve(sd.id, Game.hero_level):
		if Game.evolve_skill(sd.id):
			say("%s evolved to %s!" % [sd.display_name, SkillProgress.roman(Game.skill_progress.get_stage(sd.id))])
		_picked = -1
		return
	var i := _index_of(sd.id)
	if i >= 0 and bool(rows[i].get("locked", false)):
		say("%s is learned at Lv %d." % [sd.display_name, int(rows[i]["learn"])])
		return
	if i >= 0 and _is_dash(i):
		sel = i
		_picked = -1
		say(_dash_note(sd))
		queue_redraw()
		return
	_picked = i
	sel = i


func _index_of(id: StringName) -> int:
	for i in rows.size():
		if (rows[i]["skill"] as SkillData).id == id:
			return i
	return -1


func _set_picked(to_slot: int) -> void:
	if _picked >= 0 and _picked < rows.size():
		_equip(rows[_picked]["skill"], to_slot)
	_picked = -1
	build()


func _swap_loadout(i: int) -> void:
	if i == Game.loadouts.active:
		return
	if Game.select_loadout(i):
		say("Loadout %d" % (i + 1))
	else:
		say("Loadouts swap out of combat only.")
	build()


func _end_drag() -> void:
	_dragging = false
	_drag_id = &""
	_drag_from = -1


# ---------- NavPage ----------

func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	match action:
		&"up", &"down":
			_picked = -1
			sel = posmod(sel + (-1 if action == &"up" else 1), maxi(1, rows.size()))
			_keep_visible()
		&"left", &"right":
			if _picked < 0:
				return false  # the shell changes chapter
			slot = posmod(slot + (-1 if action == &"left" else 1), 3)
		&"confirm":
			if _picked >= 0:
				_set_picked(slot)
			else:
				activate(sel)
		&"slot_1", &"slot_2", &"slot_3":
			var k := 0 if action == &"slot_1" else (1 if action == &"slot_2" else 2)
			if _picked >= 0:
				_set_picked(k)
			elif sel < rows.size():
				_equip(rows[sel]["skill"], k)
				build()
			else:
				slot = k
		&"aux_1":
			_swap_loadout(0)
		&"aux_2":
			_swap_loadout(1)
		&"aux_toggle":
			_swap_loadout(1 - Game.loadouts.active)
		_:
			return false
	queue_redraw()
	return true


func on_tap(pos: Vector2) -> bool:
	for i in Loadouts.COUNT:
		if P.hit(chip_rect(i)).has_point(pos) and pos.y < slot_rect(0).position.y:
			_swap_loadout(i)
			return true
	var ci := _card_at(pos)
	if ci >= 0 and evolve_rect(ci).has_point(pos):
		sel = ci
		_card_confirm(rows[ci]["skill"])  # ready to evolve, so this evolves
		build()
		return true
	if ci >= 0:
		if sel == ci and _picked == ci:
			_picked = -1  # a tap on the picked card puts it down
		else:
			sel = ci
			_picked = -1 if (bool(rows[ci].get("locked", false)) or _is_dash(ci)) else ci
			if _is_dash(ci):
				say(_dash_note(rows[ci]["skill"]))
		queue_redraw()
		return true
	var si := _slot_at(pos)
	if si >= 0:
		if _picked >= 0:
			_set_picked(si)  # tap a card, then tap a slot
		else:
			slot = si
		queue_redraw()
		return true
	return false


func on_hover(pos: Vector2) -> void:
	_mouse = pos
	_hover = _card_at(pos)
	_hover_slot = _slot_at(pos)
	queue_redraw()


func can_drag_at(pos: Vector2) -> bool:
	var ci := _card_at(pos)
	if ci >= 0:
		return not bool(rows[ci].get("locked", false)) and not _is_dash(ci)
	var si := _slot_at(pos)
	return si >= 0 and Game.skill(si) != null


func on_drag(phase: NavPage.Drag, pos: Vector2) -> void:
	_mouse = pos
	match phase:
		NavPage.Drag.BEGIN:
			var ci := _card_at(pos)
			if ci >= 0 and not bool(rows[ci].get("locked", false)) and not _is_dash(ci):
				_drag_id = (rows[ci]["skill"] as SkillData).id
				_drag_from = -1
				sel = ci
			else:
				var si := _slot_at(pos)
				var sd := Game.skill(si) if si >= 0 else null
				_drag_id = sd.id if sd else &""
				_drag_from = si
			_dragging = _drag_id != &""
		NavPage.Drag.MOVE:
			_hover_slot = _slot_at(pos)
		NavPage.Drag.END:
			var target := _slot_at(pos)
			if _dragging and _drag_id != &"" and target >= 0 and target != _drag_from:
				_equip(SkillDB.get_skill(_drag_id), target)
				_picked = -1
			_end_drag()
			build()
		NavPage.Drag.CANCEL:
			_end_drag()
	queue_redraw()


func on_back() -> bool:
	if _picked >= 0:
		_picked = -1
		queue_redraw()
		return true
	return false


func confirm_label() -> String:
	if _picked >= 0:
		return "Set %s" % KEYS[slot]
	if sel >= rows.size() or bool(rows[sel].get("locked", false)):
		return ""
	if Game.skill_progress.can_evolve((rows[sel]["skill"] as SkillData).id, Game.hero_level):
		return "Evolve"
	return "" if _is_dash(sel) else "Pick up"  # v0.6.1 nav: the dash stays on R


func footer_hint(touch: bool) -> String:
	if touch:
		return "Tap a slot to set it" if _picked >= 0 else "Tap a card, then a slot   Tap Evolve to evolve"
	if _picked >= 0:
		return "Q E F  set   A / D  slot   J  set   K  put down"
	return "J  pick up / evolve   Drag to a slot   1 / 2  loadout"


# ---------- drawing ----------

func _el_col(sd: SkillData) -> Color:
	return (Elements.COLORS.get(sd.element, sd.icon_color) as Color)


func _draw() -> void:
	P.spread(self, Rect2(Vector2.ZERO, size), not portrait, FOLD)
	_draw_slots()
	_draw_details()
	if _clip:
		_clip.queue_redraw()
	if _over:
		_over.queue_redraw()
	if portrait:
		draw_rect(Rect2(6, 84, size.x - 12, 1), Color(P.INK, 0.18))
		draw_rect(Rect2(6, _details_rect().position.y - 3, size.x - 12, 1), Color(P.INK, 0.18))
	var b := _board_area()
	var over := _board_content_h() - b.size.y
	if over > 0:
		var th := maxf(14.0, b.size.y * b.size.y / (b.size.y + over))
		var ty := b.position.y + (b.size.y - th) * (scroll / over)
		draw_rect(Rect2(b.end.x - 3, ty, 2, th), Color(P.INK, 0.3))


func _draw_slots() -> void:
	P.text(self, Vector2(6, chip_rect(0).position.y + (chip_rect(0).size.y - 10) / 2.0), "Loadout", P.INK_SOFT, true)
	for i in Loadouts.COUNT:
		var r := chip_rect(i)
		var on := i == Game.loadouts.active
		P.cut_rect(self, r, P.INK if on else Color(P.INK, 0.08), 2.0)
		if r.has_point(_mouse) and not on:
			P.cut_border(self, r, Color(P.INK, 0.6), 2.0)
		var t := "Set %d" % (i + 1)
		P.text_c(self, r.get_center().x, r.position.y + (r.size.y - 10) / 2.0, t, UITheme.PAPER if on else P.INK, not on, on)
	for i in 3:
		var r := slot_rect(i)
		var sd := Game.skill(i)
		var target := _dragging and _hover_slot == i
		var on := i == slot
		P.cut_rect(self, r, Color(P.INK, 0.9), 2.0)
		var half := r.size.y / 2.0
		if sd and portrait:
			draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), _el_col(sd))
			var pic := r.position + Vector2(15, 16)
			draw_circle(pic, 10, Color("2b2a55"))
			draw_arc(pic, 10, 0, TAU, 24, _el_col(sd), 1.0)
			SkillIcon.draw(self, sd.kind, pic, 6.0, sd.icon_color)
			var pst := SkillProgress.roman(Game.skill_progress.get_stage(sd.id))
			P.text(self, r.position + Vector2(29, 5), "Stage " + pst, UITheme.GOLD)
			P.text(self, r.position + Vector2(29, 15), "Pow %d" % int(round(sd.power * Game.skill_progress.power_mult(sd.id))), UITheme.MUTED)
			P.text(self, r.position + Vector2(4, 34), P.fit(sd.display_name, r.size.x - 8, true), UITheme.PAPER, false, true)
		elif sd:
			draw_rect(Rect2(r.position, Vector2(3, r.size.y)), _el_col(sd))
			var ic := r.position + Vector2(half + 2, half)
			var ir := half - 5.0
			draw_circle(ic, ir, Color("2b2a55"))
			draw_arc(ic, ir, 0, TAU, 24, _el_col(sd), 1.0)
			SkillIcon.draw(self, sd.kind, ic, ir - 4.0, sd.icon_color)
			var cd := Game.skill_cooldown(sd)
			var st := SkillProgress.roman(Game.skill_progress.get_stage(sd.id))
			var pw := int(round(sd.power * Game.skill_progress.power_mult(sd.id)))
			var tx := r.position.x + r.size.y + 6
			P.text(self, Vector2(tx, r.position.y + 4), P.fit(sd.display_name, r.end.x - tx - 16, true), UITheme.PAPER, false, true)
			P.text(self, Vector2(tx, r.position.y + 15), "CD %.1fs  Pow %d" % [cd, pw], UITheme.MUTED)
			P.text(self, Vector2(tx, r.position.y + 26), "Stage " + st, UITheme.GOLD)
		elif portrait:
			P.text_c(self, r.get_center().x, r.position.y + half - 5, "Empty", UITheme.MUTED)
		else:
			P.text(self, Vector2(r.position.x + r.size.y + 6, r.position.y + half - 5), "Empty: drag a skill here" if _picked < 0 else "Set the picked card here", UITheme.MUTED)
		var kb := Rect2(r.end.x - 13, r.position.y + 3, 10, 10)
		draw_rect(kb, UITheme.GOLD if on else Color(UITheme.GOLD, 0.25))
		draw_string(UITheme.bold_ink(), Vector2(kb.position.x + 5 - UITheme.text_width(KEYS[i], UITheme.bold()) / 2.0, kb.position.y + 8), KEYS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, P.INK)
		if target or (_picked >= 0 and not _dragging):
			P.cut_border(self, r.grow(1), UITheme.FOCUS if (target or on) else Color(UITheme.FOCUS, 0.5), 2.0)
			if on and _picked >= 0:
				P.focus_ring(self, r.grow(1))
		elif on:
			P.cut_border(self, r, UITheme.LANTERN, 2.0)
		elif _hover_slot == i:
			P.cut_border(self, r, Color(UITheme.HOVER, 0.6), 2.0)


func _stage_track(c: CanvasItem, p: Vector2, sd: SkillData, w: float = 54.0) -> void:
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
			c.draw_string(UITheme.font(), Vector2(r.get_center().x - UITheme.text_width(label) / 2.0, r.position.y + 7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)
		else:
			c.draw_rect(r, Color(P.INK, 0.08))
			if k == stage:
				c.draw_rect(Rect2(r.position, Vector2(r.size.x * sp.use_progress(sd.id), r.size.y)), Color(UITheme.XP, 0.9) if ready else Color(P.INK, 0.22))
			c.draw_rect(r, Color(P.INK, 0.35), false, 1.0)
			c.draw_string(UITheme.ink_font(), Vector2(r.get_center().x - UITheme.text_width(label) / 2.0, r.position.y + 7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, P.INK if k == stage else Color(P.INK, 0.4))


func _draw_board() -> void:
	var c := _clip
	var o := -_clip.position  # page coordinates to clip coordinates
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 170.0)
	var hy := card_rect(0).position.y - 12.0 if portrait else -13.0
	if portrait:
		P.text(c, Vector2(6, hy) + o, "%s skills   %d / %d learned" % [Game.class_name_str(), Game.learned_skills().size(), rows.size()], P.INK_SOFT, true)
	for i in rows.size():
		var row: Dictionary = rows[i]
		var sd: SkillData = row["skill"]
		var r := card_rect(i)
		r.position += o
		if r.end.y < 0 or r.position.y > c.size.y:
			continue
		var locked := bool(row.get("locked", false))
		var eq := Game.equipped.find(sd.id)
		var ready := not locked and Game.skill_progress.can_evolve(sd.id, Game.hero_level)
		var on := i == sel
		P.cut_rect(c, r, Color(P.INK, 0.16) if eq >= 0 else Color(P.INK, 0.06), 2.0)
		c.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), _el_col(sd) if not locked else Color(P.INK, 0.2))
		var ic := r.position + Vector2(15, 14)
		c.draw_circle(ic, 9, Color("2b2a55") if not locked else Color(P.INK, 0.25))
		SkillIcon.draw(c, sd.kind, ic, 6.0, sd.icon_color if not locked else Color(UITheme.PAPER, 0.5))
		P.text(c, r.position + Vector2(28, 2), P.fit(sd.display_name, r.size.x - 28 - (44 if ready else 16), true), P.INK if not locked else P.INK_SOFT, true, true)
		if locked:
			P.text(c, r.position + Vector2(28, 13), "Learn at Lv %d" % int(row["learn"]), P.SEAL, true)
			P.text(c, r.position + Vector2(28, 24), Elements.name_of(sd.element), P.INK_SOFT, true)
			var lp := r.position + Vector2(10, 28)
			c.draw_arc(lp + Vector2(5, 0), 3, PI, TAU, 8, P.INK_SOFT, 1.0)
			c.draw_rect(Rect2(lp + Vector2(1, 0), Vector2(8, 6)), P.INK_SOFT)
		else:
			var dash := bool(row.get("dash", false))
			var cd: float = Game.dash_cooldown(sd) if dash else Game.skill_cooldown(sd)
			P.text(c, r.position + Vector2(28, 13), "CD %.1fs  Pow %d" % [cd, int(round(sd.power * Game.skill_progress.power_mult(sd.id)))], P.INK_SOFT, true)
			_stage_track(c, r.position + Vector2(28, 27), sd, 56.0)
			if dash:
				P.text(c, r.position + Vector2(90, 25), "Dash, on R", P.SEAL, true, true)
			elif i != _picked:
				P.text(c, r.position + Vector2(90, 25), Elements.name_of(sd.element), _el_col(sd).darkened(0.45), true)
			else:
				var t := "Pick a slot" if not Game.wants_touch() else "Tap a slot"
				P.text_r(c, r.end.x - 5, r.position.y + 25, t, P.SEAL, true, true)
		if bool(row.get("dash", false)) and not locked:
			eq = 3  # v0.6.1 nav: the R badge sits where a Q / E / F badge would (keeps the Evolve chip clear)
			P.badge(c, Rect2(r.position + Vector2(r.size.x - 12, 2), Vector2(10, 10)), "R", P.INK, UITheme.LANTERN)
		elif eq >= 0:
			P.badge(c, Rect2(r.position + Vector2(r.size.x - 12, 2), Vector2(10, 10)), KEYS[eq], P.INK, UITheme.GOLD)
		if ready:
			var t := "Evolve"
			var w := UITheme.text_width(t) + 6
			var er := Rect2(r.position + Vector2(r.size.x - w - (14 if eq >= 0 else 2), 2), Vector2(w, 10))
			c.draw_rect(er, Color(UITheme.XP, 0.55 + 0.45 * pulse))
			c.draw_string(UITheme.ink_font(), er.position + Vector2(3, 8), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, P.INK)
		if i == _picked:
			P.cut_border(c, r.grow(1), UITheme.FOCUS, 1.0)
			P.cut_border(c, r.grow(2), Color(P.SEAL, 0.9), 1.0)
		elif on:
			P.paper_focus(c, r)
		elif i == _hover and not _dragging:
			P.cut_border(c, r, Color(P.INK, 0.55), 2.0)
	# milestone tiers (locked until 60 / 65)
	var last := card_rect(maxi(0, rows.size() - 1))
	var my := last.end.y + o.y + 6.0
	P.text(c, Vector2(card_rect(0).position.x + o.x, my), "Beyond the board", P.INK_SOFT, true, true)
	for m in CombatTuning.milestones():
		my += 10
		var open := Game.hero_level >= int(m["level"])
		_tier_lock(c, Vector2(card_rect(0).position.x + o.x + 1, my + 1), open)
		P.text(c, Vector2(card_rect(0).position.x + o.x + 12, my), "%s  Lv %d" % [String(m["name"]), int(m["level"])], P.INK if open else Color(P.INK, 0.45), true)


func _tier_lock(c: CanvasItem, p: Vector2, open: bool) -> void:
	var col := P.SEAL if open else Color(P.INK, 0.45)
	c.draw_arc(p + Vector2(4, 1), 2.5, PI, TAU if not open else PI * 1.6, 8, col, 1.0)
	c.draw_rect(Rect2(p + Vector2(1, 1), Vector2(6, 5)), col)


func _draw_details() -> void:
	if not portrait:
		P.text(self, Vector2(FOLD + 8, 3), "%s skills   %d / %d learned" % [Game.class_name_str(), Game.learned_skills().size(), rows.size()], P.INK_SOFT, true)
	if sel >= rows.size():
		return
	var sd: SkillData = rows[sel]["skill"]
	var box := _details_rect()
	P.cut_rect(self, box, Color(P.INK, 0.07), 2.0)
	var y := P.wrap(self, box.position + Vector2(5, 2), box.size.x - 10, sd.description.left(1).to_upper() + sd.description.substr(1), P.INK, true, 2)
	var sp := Game.skill_progress
	var nr := sp.next_req(sd.id)
	var line := ""
	if bool(rows[sel].get("locked", false)):
		line = "Learned at hero Lv %d" % int(rows[sel]["learn"])
	elif bool(rows[sel].get("dash", false)) and nr.is_empty():
		line = _dash_note(sd)
	elif nr.is_empty():
		line = "Stage III: fully evolved"
	else:
		line = "Next %s: %d / %d uses, hero Lv %d   Pow x%.2f  CD x%.2f" % [String(nr["label"]), sp.get_uses(sd.id), int(nr["uses"]), int(nr["level"]), float(nr["power"]), float(nr["cooldown"])]
	P.text(self, Vector2(box.position.x + 5, maxf(y, box.position.y + 22)), P.fit(line, box.size.x - 10), P.SEAL if sp.can_evolve(sd.id, Game.hero_level) else P.INK_SOFT, true)


func _draw_ghost() -> void:
	if not (_dragging and _drag_id != &""):
		return
	var dsd := SkillDB.get_skill(_drag_id)
	if dsd == null:
		return
	var c := _over
	var gr := Rect2(_mouse - Vector2(40, 8), Vector2(84, 16))
	c.draw_rect(gr, Color(UITheme.INK, 0.85))
	c.draw_rect(gr, UITheme.FOCUS, false, 1.0)
	SkillIcon.draw(c, dsd.kind, gr.position + Vector2(8, 8), 5.0, dsd.icon_color)
	c.draw_string(UITheme.font(), gr.position + Vector2(17, 12), dsd.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.PAPER)


## v0.6.1 nav: the class's dash (DashSlot) lives on its own key; its card shows it fixed on R and cannot be picked.
func _is_dash(i: int) -> bool:
	return i >= 0 and i < rows.size() and bool(rows[i].get("dash", false))


func _dash_note(sd: SkillData) -> String:
	return "%s is your dash, always on %s.  CD %.1fs at Lv %d" % [sd.display_name, "DASH" if Game.wants_touch() else "R", Game.dash_cooldown(sd), Game.hero_level]
