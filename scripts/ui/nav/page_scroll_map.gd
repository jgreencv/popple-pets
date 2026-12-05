extends NavPage
## v0.6 nav follow-up: Scroll > Map, the travel map's home in the menu (a built-in chapter in NavRegistry).
## Landscape: the Hunto map on the left page (walk links, every town at its hunto.json `map` spot, the hero's area
## ringed in red, dojo towns with their seal), the ten towns on the right page (number, name or "?" until reached,
## explored share, the dojo and its seal). Portrait: the map on top, the list under it. Selecting a town marks it on
## the map; Confirm ("Open map") or a tap on the map opens the environment farm's WorldMap in its view mode (no
## travel: you still fly from a crane deck and sail from a river dock) above the shell, which steps aside while it
## is up (GameMenu.open_map). Rows other farms add with register_rows("scroll/map", ...) follow the towns.

const P := preload("res://scripts/ui/nav/scroll_paper.gd")
const MAP_ROW_H := 26.0

var _ids: Array = []  ## area id per town row
var _dojo_of: Dictionary = {}  ## town id -> dojo row (ScrollPaper.Model.dojo_rows)
var _sel_set := false
var _scroll_to_sel := true


func _ready() -> void:
	clip_contents = true


func build() -> void:
	rows = []
	_ids = []
	_dojo_of = {}
	var db := WorldDB.shared()
	for r in P.Model.dojo_rows(Game.dojos_beaten):
		_dojo_of[String(r["dojo"].get("town_id", ""))] = r
	var here_town := db.town_of(Game.area)
	var towns: Array = db.town_ids()
	for i in towns.size():
		var id := String(towns[i])
		var seen := Game.areas_seen.has(id)
		var bits := PackedStringArray()
		if id == Game.area:
			bits.append("you are here")
		elif id == here_town:
			bits.append("you are near")
		if seen:
			var pct := Game.exploration.percent() if id == Game.area else _pct(id)
			if pct >= 0:
				bits.append("%d%% explored" % pct)
		else:
			bits.append("not reached yet")
		if _dojo_of.has(id):
			var dr: Dictionary = _dojo_of[id]
			bits.append("%s%s" % [String(dr["text"]), " (sealed)" if bool(dr["seal"]) else ""])
		rows.append({"text": "%d  %s" % [i + 1, P.Model.town_label(id) if seen else "?"], "sub": "   ".join(bits), "verb": "Open map",
			"color": P.INK if seen else P.INK_SOFT, "act": func() -> void: _open()})
		_ids.append(id)
	if not _sel_set:  # first build: the hero's town is selected
		_sel_set = true
		sel = maxi(0, _ids.find(here_town))
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))
	super.build()
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))
	if _scroll_to_sel and size.y > 0 and not portrait:  # portrait: the map on top already marks the hero's town
		_scroll_to_sel = false
		var r := row_rect(sel)
		if r.end.y > size.y:
			scroll = clampf(scroll + r.end.y - size.y + 4, 0.0, maxf(0.0, content_height() - size.y))


func _pct(id: String) -> int:
	var vis: PackedByteArray = Game.explored_areas.get(id, PackedByteArray())
	if vis.is_empty():
		return 0
	return P.Model.explored_pct(vis, WorldDB.shared().layout(id).walk_bytes())


func _open() -> void:
	if shell and shell.has_method(&"open_map"):
		shell.call(&"open_map")


func map_rect() -> Rect2:
	if portrait:
		var w := size.x - 16
		return Rect2(8, 20, w, floorf(w * 0.62))
	var lw := floorf(size.x / 2.0) - 16
	return Rect2(8, 20, lw, size.y - 44)


func _list_top() -> float:
	return map_rect().end.y + 22 if portrait else 20.0


func row_rect(i: int) -> Rect2:
	var x := 8.0 if portrait else floorf(size.x / 2.0) + 8.0
	var w := size.x - 16 if portrait else floorf(size.x / 2.0) - 22
	return Rect2(x, _list_top() + i * MAP_ROW_H - scroll, w, MAP_ROW_H - 2)


func content_height() -> float:
	return maxf(size.y, _list_top() + rows.size() * MAP_ROW_H + 6)


func on_tap(pos: Vector2) -> bool:
	if map_rect().has_point(pos + (Vector2(0, scroll) if portrait else Vector2.ZERO)):
		_open()
		return true
	return super.on_tap(pos)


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
	var top := 0.0 if portrait else _list_top()
	if r.end.y > size.y:
		scroll += r.end.y - size.y + 4
	elif r.position.y < top:
		scroll = maxf(0.0, scroll - (top - r.position.y) - 4)
	scroll = clampf(scroll, 0.0, maxf(0.0, content_height() - size.y))
	queue_redraw()
	return true


func confirm_label() -> String:
	return "Open map"


func footer_hint(touch: bool) -> String:
	return "Tap the map to open it" if touch else "W / S  town   J  open the map   A / D  chapter"


func _pos(id: String, box: Rect2) -> Vector2:
	var m: Variant = WorldDB.shared().meta(id).get("map", null)
	if m is Array and (m as Array).size() >= 2:
		return box.position + Vector2(float(m[0]) / 100.0 * box.size.x, float(m[1]) / 100.0 * box.size.y).round()
	return box.get_center()


func _draw() -> void:
	P.spread(self, Rect2(Vector2.ZERO, size), not portrait)
	if not portrait:
		P.ribbon(self, size.x - 26, 0)
	var db := WorldDB.shared()
	var ss := scroll if portrait else 0.0
	var mr := map_rect()
	mr.position.y -= ss
	P.heading(self, Vector2(8, 6 - ss), mr.size.x, "Hunto")
	P.text_r(self, mr.end.x, 6 - ss, "%d / %d towns" % [_reached(), _ids.size()], P.INK_SOFT, true)
	# the sheet: a pale wash, the walk links, then the areas
	draw_rect(mr, Color(P.INK, 0.05))
	P.cut_border(self, mr, Color(P.INK, 0.35), 1.0)
	var inner := mr.grow(-10)
	for l in db.region.get("links", []):
		if l is Dictionary:
			var a: String = WorldDB.split_end(String(l.get("a", "")))[0]
			var b: String = WorldDB.split_end(String(l.get("b", "")))[0]
			var lit := Game.areas_seen.has(a) and Game.areas_seen.has(b)
			draw_line(_pos(a, inner), _pos(b, inner), Color(P.INK, 0.45 if lit else 0.15), 1.0)
	var picked := String(_ids[sel]) if sel < _ids.size() else ""
	var placed: Array = []  ## label rects drawn so far
	for id in db.area_ids():
		var p := _pos(id, inner)
		var seen := Game.areas_seen.has(id)
		var is_town := String(db.meta(id).get("kind", "town")) == "town"
		if not is_town:
			draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), Color(P.INK, 0.6 if seen else 0.2))
			if id == Game.area:
				draw_arc(p, 5.0, 0, TAU, 16, P.SEAL, 1.5)
			continue
		if _dojo_of.has(id):
			P.seal(self, p, bool(_dojo_of[id]["seal"]), 5.0)
		else:
			draw_circle(p, 3.0, P.INK if seen else Color(P.INK, 0.25))
		if id == Game.area:
			draw_arc(p, 7.5, 0, TAU, 20, P.SEAL, 1.5)
		if id == picked:
			draw_rect(Rect2(p - Vector2(9, 9), Vector2(18, 18)), P.SEAL, false, 1.0)
		var nm := P.Model.town_label(id) if seen else "?"
		var nw := P.width(nm, id == picked)
		# right of the dot, else left, under, above: the first spot inside the sheet that misses the labels so far
		var lp := Vector2(p.x + 9, p.y - 5)
		for cand in [Vector2(p.x + 9, p.y - 5), Vector2(p.x - 9 - nw, p.y - 5), Vector2(p.x - nw / 2.0, p.y + 7), Vector2(p.x - nw / 2.0, p.y - 17)]:
			var lr := Rect2(cand, Vector2(nw, 10))
			if not mr.grow(-2).encloses(lr):
				continue
			var hit := false
			for o in placed:
				if (o as Rect2).intersects(lr.grow(1)):
					hit = true
			if not hit:
				lp = cand
				break
		placed.append(Rect2(lp, Vector2(nw, 10)))
		P.text(self, lp, nm, P.INK if seen else P.INK_SOFT, true, id == picked)
	if Game.area != "" and not (String(db.meta(Game.area).get("kind", "town")) == "town"):
		P.text(self, Vector2(mr.position.x + 4, mr.end.y - 12), "On " + Game.area_name(), P.SEAL, true)
	# the town list
	var lw := size.x - 16 if portrait else floorf(size.x / 2.0) - 22
	var lx := 8.0 if portrait else floorf(size.x / 2.0) + 8.0
	P.heading(self, Vector2(lx, _list_top() - 14 - (scroll if portrait else 0.0)), lw, "Towns of the road north")
	var clip_top := -100.0 if portrait else _list_top() - 2
	for i in rows.size():
		var rr := row_rect(i)
		if rr.position.y < clip_top or rr.position.y > size.y:
			continue
		var r: Dictionary = rows[i]
		if i == sel:
			P.paper_focus(self, rr)
		P.text(self, rr.position + Vector2(6, 2), P.fit(String(r.get("text", "")), rr.size.x - 30, true), r.get("color", P.INK), true, true)
		P.text(self, rr.position + Vector2(6, 13), P.fit(String(r.get("sub", "")), rr.size.x - 12), P.INK_SOFT, true)
		if i < _ids.size() and _dojo_of.has(_ids[i]):
			P.seal(self, Vector2(rr.end.x - 12, rr.position.y + 8), bool(_dojo_of[_ids[i]]["seal"]), 6.0)
	if not portrait:
		P.text(self, Vector2(8, size.y - 18), P.fit("Fly from a crane deck, sail from a river dock.", floorf(size.x / 2.0) - 16), P.INK_SOFT, true)


func _reached() -> int:
	var n := 0
	for id in _ids:
		n += 1 if Game.areas_seen.has(id) else 0
	return n
