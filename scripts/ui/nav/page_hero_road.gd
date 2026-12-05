extends NavPage
## v0.6 nav (NAV-SPEC section 8): Hero > Road, the old Hero tab drawn on lacquer: the hero card (name, race and
## path, level of the cap, XP, output, Resonance, worn set, five stats, the next skill) and the road to the level
## cap with the milestone tiers. Landscape: card left, road right. Portrait: the road under the card (scrolls).

const P := preload("res://scripts/ui/nav/scroll_paper.gd")


func _ready() -> void:
	clip_contents = true


func _card_rect() -> Rect2:
	if portrait:
		return Rect2(0, -scroll, size.x, 150)
	return Rect2(0, 0, 204, size.y)


func _road_origin() -> Vector2:
	return Vector2(4, 158 - scroll) if portrait else Vector2(214, 2)


func _road_w() -> float:
	return size.x - 8 if portrait else size.x - 218


func _ms_h() -> float:
	return 40.0 if portrait else 36.0


func content_height() -> float:
	if not portrait:
		return size.y
	return 158.0 + 42.0 + CombatTuning.milestones().size() * (_ms_h() + 4) + 6


func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	if portrait and (action == &"up" or action == &"down"):
		scroll = clampf(scroll + (-40.0 if action == &"up" else 40.0), 0.0, maxf(0.0, content_height() - size.y))
		queue_redraw()
		return true
	return false


func footer_hint(touch: bool) -> String:
	return "Swipe to see the road" if touch and portrait else ("Q / E  section   A / D  chapter" if not touch else "")


func _draw() -> void:
	var card := _card_rect()
	P.card(self, card, UITheme.LANTERN)
	var x := card.position.x + 8
	var right := card.end.x - 8
	var y := card.position.y + 6
	P.text(self, Vector2(x, y), Game.hero_name(), UITheme.GOLD, false, false, true)
	var cap := CombatTuning.hero_cap()
	var lv := "Lv %d" % Game.hero_level
	P.text(self, Vector2(right - P.width(lv, false, true), y), lv, UITheme.PAPER, false, false, true)
	y += 18
	P.text(self, Vector2(x, y), P.fit("%s %s" % [Game.race_name(), Game.class_name_str()], right - x - 40), UITheme.PAPER)
	P.text_r(self, right, y, "of %d" % cap, UITheme.MUTED)
	y += 12
	var need := Game.hero_xp_to_next()
	var at_cap := Game.hero_level >= cap
	P.bar(self, Rect2(x, y, right - x, 6), 1.0 if at_cap else float(Game.hero_xp) / maxf(1, need), UITheme.XP, Color("2b2440"))
	y += 8
	P.text(self, Vector2(x, y), "Max level" if at_cap else "XP %d / %d" % [Game.hero_xp, need], UITheme.XP)
	if Game.hero_level >= int(CombatTuning.section("hero_level").get("steep_from", 60)) and not at_cap:
		P.text_r(self, right, y, "steep climb", UITheme.FOE)
	y += 13
	# output, resonance, worn set
	var out := Game.hero_output()
	P.text(self, Vector2(x, y), "Output", UITheme.MUTED)
	P.text(self, Vector2(x + 56, y), "%d%%" % int(round(out * 100.0)), UITheme.FOE if out < 1.0 else UITheme.HP, false, true)
	y += 10
	P.text(self, Vector2(x, y), "Resonance", UITheme.MUTED)
	var g := Game.gear
	if g and g.active_element() != GearSet.AUTO:
		var el := g.active_element()
		var st := g.stage(el)
		var col: Color = Elements.COLORS[el]
		P.text(self, Vector2(x + 56, y), "%s  stage %d" % [Elements.name_of(el), st], col, false, true)
		P.pips(self, Vector2(right - 19, y + 3), 3, st, col, Color(col, 0.2), 5.0)
	else:
		P.text(self, Vector2(x + 56, y), "not attuned yet", UITheme.PAPER)
	y += 10
	P.text(self, Vector2(x, y), "Gear", UITheme.MUTED)
	if g:
		draw_rect(Rect2(x + 56, y + 2, 6, 6), g.trim())
	P.text(self, Vector2(x + 66, y), P.fit(g.display_name if g else "-", right - x - 66), UITheme.PAPER)
	y += 14
	# stats
	var s := Game.hero_stats()
	var names := ["HP", "Pow", "Grd", "Spr", "Spd"]
	var vals := [s.hp, s.pwr, s.grd, s.spr, s.spd]
	var bw := floorf((right - x - 8) / 5.0)
	for k in 5:
		var br := Rect2(x + k * (bw + 2), y, bw, 22)
		draw_rect(br, Color(UITheme.PANEL, 0.8))
		draw_rect(Rect2(br.position, Vector2(br.size.x, 1)), Color(UITheme.EDGE, 0.8))
		P.text_c(self, br.get_center().x, br.position.y + 1, names[k], UITheme.MUTED)
		P.text_c(self, br.get_center().x, br.position.y + 11, str(vals[k]), UITheme.PAPER, false, true)
	y += 27
	var nxt := ""
	for e in SkillProgress.learn_list(Game.hero_class):
		if int(e["level"]) > Game.hero_level:
			var sd := SkillDB.get_skill(e["skill"])
			nxt = "Next skill: %s at Lv %d" % [sd.display_name if sd else String(e["skill"]), int(e["level"])]
			break
	P.text(self, Vector2(x, y), P.fit(nxt if nxt != "" else "Every class skill learned", right - x), UITheme.GOLD)
	_draw_road()


func _draw_road() -> void:
	var o := _road_origin()
	var w := _road_w()
	var cap := CombatTuning.hero_cap()
	P.text(self, o, "The road to Lv %d" % cap, UITheme.GOLD, false, true)
	var steep := int(CombatTuning.section("hero_level").get("steep_from", 60))
	var track := Rect2(o.x + 2, o.y + 18, w - 6, 6)
	draw_rect(track, Color(UITheme.PANEL, 0.9))
	var sx := track.position.x + track.size.x * float(steep - 1) / float(cap - 1)
	draw_rect(Rect2(sx, track.position.y, track.end.x - sx, track.size.y), Color(P.SEAL, 0.35))
	var fw := track.size.x * float(Game.hero_level - 1) / float(cap - 1)
	draw_rect(Rect2(track.position, Vector2(fw, track.size.y)), UITheme.XP.darkened(0.1))
	draw_rect(Rect2(track.position, Vector2(fw, 1)), UITheme.XP.lightened(0.3))
	P.cut_border(self, track.grow(1), Color(UITheme.EDGE, 0.9), 1.0)
	# the hero's marker on the road
	var hx := roundf(track.position.x + fw)
	draw_rect(Rect2(hx - 2, track.position.y - 4, 5, 3), UITheme.GOLD)
	draw_rect(Rect2(hx - 1, track.position.y - 1, 3, 1), UITheme.GOLD)
	for lvl in [1, 20, 40, 60, 70]:
		var tx := track.position.x + track.size.x * float(lvl - 1) / float(cap - 1)
		draw_rect(Rect2(tx, track.end.y + 1, 1, 3), UITheme.MUTED)
		P.text(self, Vector2(tx - P.width(str(lvl)) / 2.0, track.end.y + 3), str(lvl), UITheme.MUTED)
	P.text(self, Vector2(sx + 3, track.position.y - 11), "steep", Color("ff9a8a"))
	var ty := track.end.y + 14
	for m in CombatTuning.milestones():
		var open := Game.hero_level >= int(m["level"])
		var r := Rect2(o.x, ty, w, _ms_h())
		P.card(self, r, P.SEAL if open else UITheme.EDGE, P.LACQUER_HI if open else P.LACQUER)
		draw_rect(Rect2(r.position + Vector2(0, 2), Vector2(3, r.size.y - 4)), P.SEAL if open else Color(UITheme.EDGE, 0.6))
		_tier_lock(r.position + Vector2(8, 5), open)
		P.text(self, r.position + Vector2(20, 3), String(m["name"]), UITheme.GOLD if open else UITheme.PAPER, false, true)
		var tag := "Reached: coming soon" if open else "Lv %d  (%d to go)" % [int(m["level"]), int(m["level"]) - Game.hero_level]
		P.text_r(self, r.end.x - 6, r.position.y + 3, tag, Color("ff9a8a") if open else UITheme.MUTED)
		P.wrap(self, r.position + Vector2(8, 15), r.size.x - 14, String(m["text"]), UITheme.MUTED if not open else UITheme.PAPER, false, 2)
		ty += _ms_h() + 4


func _tier_lock(p: Vector2, open: bool) -> void:
	var col := Color("ff9a8a") if open else UITheme.MUTED
	draw_arc(p + Vector2(4, 1), 2.5, PI, TAU if not open else PI * 1.6, 8, col, 1.0)
	draw_rect(Rect2(p + Vector2(1, 1), Vector2(6, 5)), col)
