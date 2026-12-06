extends NavPage
## v0.6 nav: Hero > Resonance (the old Gear tab as a list page). Attune (auto + nine elements, free) and "Feed into"
## a carried set; the detail pane shows the equipped Resonance Gear set and the stage bonuses.
## Gear changes are refused in battle, as loadouts are.

const ELEMENTS := [Elements.Type.WATER, Elements.Type.FIRE, Elements.Type.PLANT, Elements.Type.EARTH, Elements.Type.WIND,
	Elements.Type.LIGHTNING, Elements.Type.FROST, Elements.Type.LIGHT, Elements.Type.SHADOW]


func build() -> void:
	var g := Game.gear
	rows = []
	if g == null:
		super.build()
		return
	rows.append({"text": "Attune: auto", "sub": "Follow the strongest element", "gear_auto": true, "verb": "Attune", "act": func() -> void:
		if _refuse():
			return
		g.attune(GearSet.AUTO)
		Events.gear_changed.emit()
		say("Attuned to the strongest element.")})
	for el in ELEMENTS:
		var e: int = el
		rows.append({"text": Elements.name_of(e), "gear_el": e, "verb": "Attune", "act": func() -> void:
			if _refuse():
				return
			g.attune(e)
			Events.gear_changed.emit()
			say("Attuned to %s (free)." % Elements.name_of(e))})
	for i in Game.gear_bag.size():
		var bi: int = i
		var b: GearSet = Game.gear_bag[i]
		rows.append({"text": "Feed into %s %s" % [b.rarity_name(), b.display_name], "sub": "Switch sets; this one feeds it", "gear_set": b,
			"verb": "Feed", "act": func() -> void:
				if _refuse():
					return
				var old := Game.gear.display_name
				var got := Game.switch_gear(bi)
				var parts: PackedStringArray = []
				for k in got:
					parts.append("%s +%d" % [Elements.name_of(int(k)), int(round(float(got[k])))])
				say("Fed %s: %s" % [old, ", ".join(parts) if not parts.is_empty() else "no Resonance yet"])})
	super.build()


func _refuse() -> bool:
	if Game.in_battle():
		say("Gear can only be changed out of combat.")
		return true
	return false


func on_enter(arg: String = "") -> void:
	if arg != "":
		for i in rows.size():
			if String(rows[i].get("text", "")) == arg:
				sel = i


func footer_hint(touch: bool) -> String:
	if touch:
		return "Tap an element to attune (free)"
	return "W / S  move    J  attune (free)    A / D  chapter    Q / E  section"


func draw_row(rr: Rect2, r: Dictionary, on: bool, sub_text: Variant = null) -> void:
	if not r.has("gear_el"):
		super.draw_row(rr, r, on, sub_text)
		if r.has("gear_set"):
			var b: GearSet = r["gear_set"]
			draw_rect(Rect2(rr.end.x - 14, rr.position.y + 10, 8, 8), b.trim())
		elif r.has("gear_auto") and Game.gear.attuned == GearSet.AUTO:
			_on_tag(rr)
		return
	var g := Game.gear
	var e: int = r["gear_el"]
	var amt := g.amount(e)
	var st := g.stage(e)
	var col: Color = Elements.COLORS[e]
	draw_rect(rr, Color(UITheme.LACQUER, 0.9) if not on else Color(UITheme.PANEL, 0.95))
	draw_rect(Rect2(rr.position, Vector2(rr.size.x, 1)), Color(UITheme.EDGE, 0.5))
	if on:
		draw_rect(Rect2(rr.position, Vector2(3, rr.size.y)), UITheme.FOCUS)
		draw_rect(rr, Color(UITheme.FOCUS, 0.8), false, 1.0)
	draw_rect(Rect2(rr.position + Vector2(10, 9), Vector2(10, 10)), col)
	draw_rect(Rect2(rr.position + Vector2(10, 9), Vector2(10, 10)), UITheme.INK, false, 1.0)
	NavFrame.text(self, rr.position + Vector2(26, 4), Elements.name_of(e), UITheme.PAPER if amt > 0.0 else UITheme.MUTED)
	NavFrame.text(self, rr.position + Vector2(26, 15), "%d Resonance" % int(amt), UITheme.MUTED)
	var bx := rr.position.x + 100
	var bw := maxf(40.0, rr.size.x - 100 - 70)
	var top: float = GearSet.THRESHOLDS[GearSet.MAX_STAGE]
	NavFrame.bar(self, Rect2(bx, rr.position.y + 11, bw, 6), amt / top, col.darkened(0.1))
	for k in range(1, GearSet.MAX_STAGE):
		var tx: float = bx + bw * GearSet.THRESHOLDS[k] / top
		draw_rect(Rect2(tx, rr.position.y + 10, 1, 8), UITheme.PAPER)
	NavFrame.pips(self, Vector2(bx + bw + 6, rr.position.y + 12), 3, st, col)
	if g.active_element() == e:
		_on_tag(rr)


func _on_tag(rr: Rect2) -> void:
	var br := Rect2(rr.end.x - 26, rr.position.y + 7, 20, 13)
	draw_rect(br, UITheme.SEAL)
	NavFrame.text(self, br.position + Vector2(4, 2), "ON", UITheme.PAPER)


func draw_detail(r: Rect2) -> void:
	var g := Game.gear
	draw_rect(r, Color(UITheme.LACQUER, 0.7))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), g.trim() if g else UITheme.GOLD)
	if g == null:
		return
	var x := r.position.x + 8
	var w := r.size.x - 16
	var y := r.position.y + 6
	NavFrame.text(self, Vector2(x, y), "Equipped set", UITheme.MUTED)
	y += 11
	draw_string(UITheme.bold(), Vector2(x, y + 8), g.display_name, HORIZONTAL_ALIGNMENT_LEFT, w, UITheme.FONT_PX, UITheme.GOLD)
	y += 12
	draw_rect(Rect2(x, y + 2, 6, 6), g.trim())
	NavFrame.text(self, Vector2(x + 10, y), g.rarity_name(), g.trim())
	var out := Game.hero_output()
	NavFrame.text(self, Vector2(x + 70, y), "Output %d%%" % int(round(out * 100.0)), UITheme.FOE if out < 1.0 else UITheme.PAPER)
	y += 14
	var el := g.active_element()
	if el == GearSet.AUTO:
		NavFrame.wrap(self, Vector2(x, y), w, "Not attuned yet. Fight beside your Popples to build Resonance.", UITheme.MUTED, 4)
		return
	var st := g.stage(el)
	var en := Elements.name_of(el)
	var col: Color = Elements.COLORS[el]
	NavFrame.text(self, Vector2(x, y), "%s  stage %d%s" % [en, st, "" if g.attuned != GearSet.AUTO else "  (auto)"], col)
	y += 12
	var lines := ["+5%% %s skill power" % en, "+10%% bond, %s Popples" % en, "+10%% contract, %s Popples" % en]
	for i in 3:
		NavFrame.text(self, Vector2(x, y), ("* " if st > i else "- ") + lines[i], UITheme.PAPER if st > i else Color(UITheme.MUTED, 0.6))
		y += 10
	var cd := Game.class_data()
	var look: Array = cd.attunement.get(en.to_lower(), []) if cd else []
	if st > 0 and look.size() >= st:
		NavFrame.wrap(self, Vector2(x, y + 2), w, "Look: " + String(look[st - 1]), UITheme.MUTED, 3)
