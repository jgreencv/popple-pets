extends NavPage
## v0.6 nav (NAV-SPEC section 8): Scroll > Popple Log, on parchment. The list sits on the left page (one page in
## portrait: below the entry) and the entry on the right: sprite (an ink silhouette until seen), number, status
## (Partner / Contracted / Seen / Unknown), elements, habitat, the species note and the knowledge bar.
## The list is built from data: every first-stage species of data/popples_25.json in its order (Fox Kit first,
## the starter that is not in the 25), keeping only species the database has; FALLBACK when the file is missing.

const P := preload("res://scripts/ui/nav/scroll_paper.gd")
const LOG_ROW_H := 28.0

var ids: Array = []
var _clip: Control
var _hover := -1


func _ready() -> void:
	clip_contents = true
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.draw.connect(_draw_list)
	add_child(_clip)


func build() -> void:
	ids = P.Model.species_ids(Game.db)
	var owned := P.Model.owned_ids(Game.party.members + Game.party.harvest + Game.stable)
	rows = []
	for id in ids:
		var sp := Game.db.get_species(StringName(id))
		var st := P.Model.status_of(id, owned, Game.contracted, Game.seen_species)
		var known := st != "Unknown"
		rows.append({"text": sp.display_name if known else "???", "sub": "%s   %s" % [st, sp.element_names() if known else "?"],
			"id": id, "status": st, "color": P.INK if known else P.INK_SOFT})
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))
	_layout_clip()
	super.build()


func relayout(p_size: Vector2, p_portrait: bool) -> void:
	portrait = p_portrait
	size = p_size
	_layout_clip()
	_keep_visible()
	queue_redraw()


func _list_area() -> Rect2:
	if portrait:
		return Rect2(6, 150, size.x - 12, size.y - 156)
	return Rect2(8, 22, floorf(size.x / 2.0) - 16, size.y - 28)


func _detail_area() -> Rect2:
	if portrait:
		return Rect2(8, 6, size.x - 16, 132)
	var mx := floorf(size.x / 2.0)
	return Rect2(mx + 10, 8, size.x - mx - 20, size.y - 14)


func _layout_clip() -> void:
	if _clip == null:
		return
	var a := _list_area()
	_clip.position = a.position
	_clip.size = a.size


func content_height() -> float:
	return size.y + maxf(0.0, rows.size() * LOG_ROW_H - _list_area().size.y)


func row_rect(i: int) -> Rect2:
	var a := _list_area()
	return Rect2(a.position.x, a.position.y + i * LOG_ROW_H - scroll, a.size.x, LOG_ROW_H - 2)


func _keep_visible() -> void:
	var a := _list_area()
	var top := sel * LOG_ROW_H
	if top - scroll < 0:
		scroll = top
	elif top + LOG_ROW_H - scroll > a.size.y:
		scroll = top + LOG_ROW_H - a.size.y
	scroll = clampf(scroll, 0.0, maxf(0.0, content_height() - size.y))


func handle_action(action: StringName, _event: InputEvent = null) -> bool:
	match action:
		&"up":
			sel = posmod(sel - 1, maxi(1, rows.size()))
		&"down":
			sel = posmod(sel + 1, maxi(1, rows.size()))
		&"confirm":
			pass
		_:
			return false
	_keep_visible()
	queue_redraw()
	return true


func on_tap(pos: Vector2) -> bool:
	if not _list_area().has_point(pos):
		return false
	for i in rows.size():
		if row_rect(i).has_point(pos):
			sel = i
			queue_redraw()
			return true
	return false


func on_hover(pos: Vector2) -> void:
	var h := -1
	if _list_area().has_point(pos):
		for i in rows.size():
			if row_rect(i).has_point(pos):
				h = i
	if h != _hover:
		_hover = h
		queue_redraw()


func footer_hint(touch: bool) -> String:
	return "Tap a Popple to read its page   Swipe the list" if touch else "W / S  turn the page   A / D  chapter"


func _species(i: int) -> PoppleSpecies:
	return Game.db.get_species(StringName(String(rows[i]["id"]))) if i >= 0 and i < rows.size() else null


## The species note without the import's "animal · element. Trait: ... Habitat: ..." scaffolding.
static func clean_note(sp: PoppleSpecies) -> String:
	var d := sp.description.get_slice(" Habitat:", 0).strip_edges()
	var t := d.find("Trait:")
	if t >= 0:
		d = d.substr(t + 6).strip_edges()
	var re := RegEx.create_from_string("\\s*\\([^)]*(sheet|sf-|TBD)[^)]*\\)")
	d = re.sub(d, "", true).strip_edges()
	if d != "" and not d.ends_with("."):
		d += "."
	return d


func _draw() -> void:
	P.spread(self, Rect2(Vector2.ZERO, size), not portrait)
	if not portrait:
		P.ribbon(self, size.x - 26, 0)
		P.heading(self, Vector2(8, 6), floorf(size.x / 2.0) - 16, "Popple Log")
		var seen := 0
		for r in rows:
			if String(r["status"]) != "Unknown":
				seen += 1
		P.text_r(self, floorf(size.x / 2.0) - 8, 6, "%d / %d" % [seen, rows.size()], P.INK_SOFT, true)
	else:
		var seen2 := 0
		for r in rows:
			if String(r["status"]) != "Unknown":
				seen2 += 1
		P.heading(self, Vector2(8, 136), size.x - 52, "Popple Log")
		P.text_r(self, size.x - 8, 136, "%d / %d" % [seen2, rows.size()], P.INK_SOFT, true)
	_draw_detail(_detail_area())
	if _clip:
		_clip.queue_redraw()
	# scroll thumb for the list
	var a := _list_area()
	var total := rows.size() * LOG_ROW_H
	if total > a.size.y:
		var th := maxf(14.0, a.size.y * a.size.y / total)
		var ty := a.position.y + (a.size.y - th) * (scroll / maxf(1.0, total - a.size.y))
		draw_rect(Rect2(a.end.x + 2, ty, 2, th), Color(P.INK, 0.3))


func _draw_list() -> void:
	var c := _clip
	var w := c.size.x - 4
	for i in rows.size():
		var y := i * LOG_ROW_H - scroll
		if y + LOG_ROW_H < 0 or y > c.size.y:
			continue
		var r := Rect2(0, y, w, LOG_ROW_H - 2)
		var row: Dictionary = rows[i]
		var st := String(row["status"])
		var known := st != "Unknown"
		if i == sel:
			P.paper_focus(c, r)
		elif i == _hover:
			c.draw_rect(r, Color(P.INK, 0.05))
		P.text(c, Vector2(6, y + 9), "%02d" % (i if Game.db.has(&"foxkit") else i + 1), Color(P.INK_SOFT, 0.8), true)
		var sp := _species(i)
		P.draw_popple(c, sp, Rect2(22, y + 1, 24, LOG_ROW_H - 4), 0.5, not known)
		P.text(c, Vector2(50, y + 4), String(row["text"]), P.INK if known else P.INK_SOFT, true, true)
		P.text(c, Vector2(50, y + 14), sp.element_names() if known else "not yet seen", P.INK_SOFT, true)
		if st == "Partner" or st == "Contracted":
			P.seal(c, Vector2(w - 10, y + 13), true, 7.0)
		elif st == "Seen":
			P.text_r(c, w - 4, y + 9, "Seen", P.INK_SOFT, true)
		else:
			P.seal(c, Vector2(w - 10, y + 13), false, 7.0)
		c.draw_rect(Rect2(6, y + LOG_ROW_H - 2, w - 12, 1), Color(P.INK, 0.08))


func _draw_detail(a: Rect2) -> void:
	var sp := _species(sel)
	if sp == null:
		return
	var row: Dictionary = rows[sel]
	var st := String(row["status"])
	var known := st != "Unknown"
	var no := sel if Game.db.has(&"foxkit") else sel + 1
	# sprite on an ink plinth
	var box := Rect2(a.position, Vector2(72, 72))
	draw_rect(box, Color(P.INK, 0.06))
	P.cut_border(self, box, Color(P.INK, 0.25), 2.0)
	draw_rect(Rect2(box.position.x + 14, box.end.y - 9, box.size.x - 28, 2), Color(P.INK, 0.12))
	P.draw_popple(self, sp, Rect2(box.position + Vector2(4, 4), box.size - Vector2(8, 9)), 1.5, not known)
	var tx := box.end.x + 8
	var tw := a.end.x - tx
	P.text(self, Vector2(tx, a.position.y), "No. %02d" % no, P.INK_SOFT, true)
	P.text(self, Vector2(tx, a.position.y + 9), sp.display_name if known else "???", P.INK, true, false, true)
	var y := a.position.y + 30
	if known:
		var ex := tx
		for el in sp.elements:
			ex += P.el_tag(self, Vector2(ex, y), el, true) + 3
	else:
		P.text(self, Vector2(tx, y), "Element unknown", P.INK_SOFT, true)
	y += 13
	P.text(self, Vector2(tx, y), st if known else "Not yet seen", P.SEAL if st != "Seen" and known else P.INK_SOFT, true, true)
	if st == "Partner" or st == "Contracted":
		P.seal(self, Vector2(a.end.x - 40, a.position.y + 16), true, 12.0)
	# knowledge
	var k := 100 if st == "Partner" else Game.knowledge.get_k(String(row["id"]))
	y += 13
	P.text(self, Vector2(tx, y), "Knowledge", P.INK_SOFT, true)
	P.bar(self, Rect2(tx + 52, y + 2, maxf(20.0, tw - 52 - 30), 6), k / 100.0, P.SEAL, Color(P.INK, 0.12))
	P.text_r(self, a.end.x, y, "%d%%" % k, P.INK, true)
	# habitat and note
	y = box.end.y + 6
	var w := a.size.x
	if known:
		P.text(self, Vector2(a.position.x, y), "Habitat", P.SEAL, true, true)
		y = P.wrap(self, Vector2(a.position.x + 44, y), w - 44, sp.habitat if sp.habitat != "" else "Unrecorded", P.INK, true, 2) + 3
		var note := clean_note(sp)
		if note != "":
			y = P.wrap(self, Vector2(a.position.x, y), w, note, P.INK_SOFT, true, 3 if not portrait else 3)
	else:
		P.wrap(self, Vector2(a.position.x, y), w, "Meet this Popple in the wild to fill in its page.", P.INK_SOFT, true, 2)
