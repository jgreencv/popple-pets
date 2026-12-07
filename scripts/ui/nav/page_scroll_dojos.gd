extends NavPage
## v0.6 nav (NAV-SPEC section 8): Scroll > Dojos, on parchment. One row per dojo id in the integration contract
## (tide, mist_temple, kiln_court, lantern_river) with its working name, town and element, and a red seal once
## Game.dojos_beaten has it. Landscape: the seal tally and the selected dojo on the left page, the list on the
## right. Rows other farms add with register_rows("scroll/dojos", ...) are drawn after the four.

const P := preload("res://scripts/ui/nav/scroll_paper.gd")
const DOJO_ROW_H := 34.0

var _n_dojos := 0


func _ready() -> void:
	clip_contents = true


func build() -> void:
	rows = P.Model.dojo_rows(Game.dojos_beaten)
	_n_dojos = rows.size()
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))
	super.build()  # the shell may append registered rows here
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))


func _list_x() -> float:
	return 8.0 if portrait else floorf(size.x / 2.0) + 8.0


func _list_top() -> float:
	return 118.0 if portrait else 20.0


func row_rect(i: int) -> Rect2:
	var w := size.x - 16 if portrait else floorf(size.x / 2.0) - 16
	return Rect2(_list_x(), _list_top() + i * DOJO_ROW_H - scroll, w, DOJO_ROW_H - 3)


func content_height() -> float:
	return maxf(size.y, _list_top() + rows.size() * DOJO_ROW_H + 6)


func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	match action:
		&"up":
			sel = posmod(sel - 1, maxi(1, rows.size()))
		&"down":
			sel = posmod(sel + 1, maxi(1, rows.size()))
		&"confirm":
			activate(sel)
		_:
			return false
	var r := row_rect(sel)
	if r.end.y > size.y:
		scroll += r.end.y - size.y + 4
	elif r.position.y < _list_top() - 0.0 and scroll > 0:
		scroll = maxf(0.0, scroll - (_list_top() - r.position.y))
	scroll = clampf(scroll, 0.0, maxf(0.0, content_height() - size.y))
	queue_redraw()
	return true


func footer_hint(touch: bool) -> String:
	return "Tap a dojo to read it" if touch else "W / S  choose   A / D  chapter"


func _draw() -> void:
	P.spread(self, Rect2(Vector2.ZERO, size), not portrait)
	if not portrait:
		P.ribbon(self, size.x - 26, 0)
	var won := 0
	for i in _n_dojos:
		if bool(rows[i].get("seal", false)):
			won += 1
	var lw := size.x - 16 if portrait else floorf(size.x / 2.0) - 16
	P.heading(self, Vector2(8, 6), lw, "Dojo seals")
	P.text_r(self, 8 + lw, 6, "%d / %d" % [won, _n_dojos], P.INK_SOFT, true)
	# the seal tally: four stamps in a row
	var sw := lw / maxf(1.0, _n_dojos)
	for i in _n_dojos:
		var c := Vector2(8 + sw * (i + 0.5), 36)
		P.seal(self, c, bool(rows[i]["seal"]), 11.0)
		P.text_c(self, c.x, 50, String(rows[i]["dojo"]["town"]), P.INK if bool(rows[i]["seal"]) else P.INK_SOFT, true)
	# the selected dojo
	var y := 66.0
	if sel < rows.size():
		var r: Dictionary = rows[sel]
		draw_rect(Rect2(8, y - 4, lw, 1), Color(P.INK, 0.15))
		P.text(self, Vector2(8, y), String(r.get("text", "")), P.INK, true, true)
		y += 12
		if r.has("dojo"):
			var d: Dictionary = r["dojo"]
			var ex := 8.0
			for el in d["els"]:
				ex += P.el_tag(self, Vector2(ex, y), el, true) + 3
			var here := String(d.get("town_id", "")) != "" and WorldDB.shared().town_of(Game.area) == String(d.get("town_id", ""))
			P.text(self, Vector2(ex + 4, y), "%s, town %d%s" % [d["town"], d["town_no"], "   you are here" if here else ""], P.INK_SOFT, true)
			y += 14
			if d.has("master"):
				P.text(self, Vector2(8, y), "Master " + String(d["master"]), P.INK, true)
				y += 12
			var status := "Seal earned. The dojo's mark is stamped here." if bool(r["seal"]) else "Not yet beaten. Win here to stamp its seal."
			y = P.wrap(self, Vector2(8, y), lw, status, P.SEAL if bool(r["seal"]) else P.INK_SOFT, true, 2)
			if d.has("note"):
				P.wrap(self, Vector2(8, y + 1), lw, String(d["note"]), P.INK_SOFT, true, 2)
		elif r.has("sub"):
			P.wrap(self, Vector2(8, y), lw, String(r["sub"]), P.INK_SOFT, true, 3)
	if portrait:
		draw_rect(Rect2(8, _list_top() - 6, lw, 1), Color(P.INK, 0.2))
	else:
		P.heading(self, Vector2(_list_x(), 6), lw, "Dojos of Hunto")
	for i in rows.size():
		var rr := row_rect(i)
		if rr.end.y < _list_top() - 4 or rr.position.y > size.y:
			continue
		var r: Dictionary = rows[i]
		if i == sel:
			P.paper_focus(self, rr)
		P.text(self, rr.position + Vector2(6, 4), P.fit(String(r.get("text", "")), rr.size.x - 34, true), r.get("color", P.INK), true, true)
		if r.has("dojo"):
			var d: Dictionary = r["dojo"]
			P.text(self, rr.position + Vector2(6, 16), P.fit("%s, town %d   %s" % [d["town"], d["town_no"], d["element"]], rr.size.x - 34), P.INK_SOFT, true)
			P.seal(self, Vector2(rr.end.x - 14, rr.get_center().y), bool(r["seal"]), 10.0)
		elif r.has("sub"):
			P.text(self, rr.position + Vector2(6, 16), P.fit(String(r["sub"]), rr.size.x - 12), P.INK_SOFT, true)
		draw_rect(Rect2(rr.position.x + 4, rr.end.y + 1, rr.size.x - 8, 1), Color(P.INK, 0.08))
