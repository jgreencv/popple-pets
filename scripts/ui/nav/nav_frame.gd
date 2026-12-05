class_name NavFrame
extends RefCounted
## v0.6 navigation: "lantern lacquer" drawing helpers and the pure shell layout (NAV-SPEC sections 2, 3 and 5).
## All static; the first argument is the CanvasItem to draw on. Pixel grid only: no rounded corners, no gradients.
## Units are UI units (1 unit = 2 base pixels). Text: font size 9 (body), 18 (display).

const KNOT := 5.0  ## corner ornament size


# ---------- pure layout (tested in tests/core) ----------

## The shell's drawn rects for a screen of `size` units (landscape: the 480x270 screen; portrait: the safe rect's
## size). `chapters` = chapter chips of the current section (0 = no strip). Rects are relative to the same origin.
## Returns {frame, ribbon, tabs: Array[Rect2], close, chapters, chips: Array[Rect2], body, footer, back, confirm}.
static func layout(size: Vector2, portrait: bool, chapters: int, tab_count: int = 6) -> Dictionary:
	var d := {}
	var tabs: Array[Rect2] = []
	var chips: Array[Rect2] = []
	var n := maxi(1, tab_count)
	if portrait:
		var w := size.x
		var h := size.y
		d["frame"] = Rect2(2, 2, w - 4, h - 4)  # 2 units of lacquer around the ribbon and the footer
		d["ribbon"] = Rect2(4, 4, w - 8, 34)
		d["close"] = Rect2(w - 4 - 34, 4, 34, 34)
		var tw := floorf((w - 8 - 34 - 2) / n)
		for i in n:
			tabs.append(Rect2(4 + i * tw, 4, tw - 1, 34))
		var top := 42.0
		if chapters > 0:
			d["chapters"] = Rect2(4, 42, w - 8, 30)
			var cw := floorf((w - 8) / chapters)
			for i in chapters:
				chips.append(Rect2(4 + i * cw, 42, cw - 2, 30))
			top = 76.0
		else:
			d["chapters"] = Rect2()
		d["footer"] = Rect2(4, h - 50, w - 8, 46)
		d["body"] = Rect2(7, top, w - 14, h - 54 - top)
		d["back"] = Rect2(6, h - 49, 60, 44)
		d["confirm"] = Rect2(w - 6 - 130, h - 49, 130, 44)
	else:
		var o := ((size - Vector2(480, 270)) / 2.0).floor().max(Vector2.ZERO)
		d["frame"] = Rect2(o + Vector2(8, 4), Vector2(464, 264))
		d["ribbon"] = Rect2(o + Vector2(8, 4), Vector2(464, 34))
		d["close"] = Rect2(o + Vector2(438, 6), Vector2(30, 30))
		var tw2 := 64.0 if n <= 6 else floorf(384.0 / n)
		for i in n:
			tabs.append(Rect2(o + Vector2(30 + i * tw2, 6), Vector2(tw2 - 2, 30)))
		var top2 := 40.0
		if chapters > 0:
			d["chapters"] = Rect2(o + Vector2(8, 41), Vector2(464, 28))
			for i in chapters:
				chips.append(Rect2(o + Vector2(14 + i * 80, 41), Vector2(76, 28)))
			top2 = 72.0
		else:
			d["chapters"] = Rect2()
		d["body"] = Rect2(o + Vector2(12, top2), Vector2(456, 228 - top2))
		d["footer"] = Rect2(o + Vector2(8, 230), Vector2(464, 36))
		d["back"] = Rect2(o + Vector2(12, 232), Vector2(60, 32))
		d["confirm"] = Rect2(o + Vector2(358, 232), Vector2(110, 32))
	d["tabs"] = tabs
	d["chips"] = chips
	return d


## The hit rect of a drawn control: grown evenly to at least Layout.TARGET (34) units each way.
static func hit(r: Rect2) -> Rect2:
	if r.size == Vector2.ZERO:
		return r
	var t := 34.0
	var gx := maxf(0.0, (t - r.size.x) / 2.0)
	var gy := maxf(0.0, (t - r.size.y) / 2.0)
	return Rect2(r.position - Vector2(gx, gy), r.size + Vector2(gx, gy) * 2.0)


# ---------- drawing ----------

## The lacquer frame: dark panel, a gold inlay line 2 units in, a lantern top edge and a knot in each corner.
static func frame(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r, Color(UITheme.INK, 0.94))
	c.draw_rect(r.grow(-1), Color(UITheme.LACQUER, 0.6))
	c.draw_rect(r.grow(-2), Color(UITheme.GOLD, 0.55), false, 1.0)
	c.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), UITheme.LANTERN)
	for p in [r.position, Vector2(r.end.x - KNOT, r.position.y), Vector2(r.position.x, r.end.y - KNOT), r.end - Vector2(KNOT, KNOT)]:
		_knot(c, p)


static func _knot(c: CanvasItem, p: Vector2) -> void:
	c.draw_rect(Rect2(p, Vector2(KNOT, KNOT)), UITheme.WOOD)
	c.draw_rect(Rect2(p + Vector2(1, 1), Vector2(3, 3)), UITheme.LANTERN)
	c.draw_rect(Rect2(p + Vector2(2, 2), Vector2(1, 1)), UITheme.INK)


## A parchment page (Scroll section): deep paper body, a light top line, an ink border.
static func paper(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r, UITheme.INK_SOFT)
	c.draw_rect(r.grow(-1), UITheme.PAPER_DEEP)
	c.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, 2)), UITheme.PAPER)


## A hanging wooden ribbon tag. The active tag is paper with ink text and hangs 2 units lower.
static func tag(c: CanvasItem, r: Rect2, s: String, on: bool) -> void:
	var b := r
	if on:
		b = Rect2(r.position + Vector2(0, 2), r.size - Vector2(0, 2))
	# the cord it hangs from
	c.draw_rect(Rect2(Vector2(b.get_center().x - 0.5, r.position.y - 2), Vector2(1, 3)), Color(UITheme.GOLD, 0.6))
	c.draw_rect(b, UITheme.PAPER if on else UITheme.WOOD)
	c.draw_rect(Rect2(b.position, Vector2(b.size.x, 1)), UITheme.PAPER if on else UITheme.WOOD_HI)
	c.draw_rect(Rect2(b.position.x, b.end.y - 1, b.size.x, 1), Color(UITheme.INK, 0.6))
	if on:
		c.draw_rect(Rect2(b.position.x + 2, b.end.y - 3, b.size.x - 4, 1), UITheme.SEAL)
	var f := UITheme.bold_ink() if on else UITheme.bold()
	var w := UITheme.text_width(s, UITheme.bold())
	c.draw_string(f, Vector2(roundf(b.get_center().x - w / 2.0), roundf(b.get_center().y + 3)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX,
		UITheme.INK if on else UITheme.GOLD)


## A flat paper chapter slip; the active one has a red seal dot.
static func chip(c: CanvasItem, r: Rect2, s: String, on: bool) -> void:
	c.draw_rect(r, UITheme.PAPER_DEEP if on else Color(UITheme.PAPER_DEEP, 0.16))
	c.draw_rect(r, Color(UITheme.GOLD, 0.7) if on else Color(UITheme.EDGE, 0.8), false, 1.0)
	var w := UITheme.text_width(s)
	var x := roundf(r.get_center().x - w / 2.0 + (4.0 if on else 0.0))
	if on:
		var sp := Vector2(x - 8, roundf(r.get_center().y))
		c.draw_rect(Rect2(sp - Vector2(3, 3), Vector2(6, 6)), UITheme.SEAL)
		c.draw_rect(Rect2(sp - Vector2(1, 1), Vector2(2, 2)), Color(UITheme.PAPER, 0.8))
	c.draw_string(UITheme.ink_font() if on else UITheme.font(), Vector2(x, roundf(r.get_center().y + 3)), s, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UITheme.FONT_PX, UITheme.INK if on else UITheme.PAPER)


## A footer / hub button. `accent` is the top edge colour; focused draws the FOCUS ring.
static func button(c: CanvasItem, r: Rect2, s: String, focused: bool, accent := UITheme.LANTERN) -> void:
	c.draw_rect(r, UITheme.PANEL if focused else UITheme.LACQUER)
	c.draw_rect(r, UITheme.EDGE, false, 1.0)
	c.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), accent)
	if focused:
		c.draw_rect(r.grow(1), UITheme.FOCUS, false, 1.0)
	var w := UITheme.text_width(s, UITheme.bold())
	c.draw_string(UITheme.bold(), Vector2(roundf(r.get_center().x - w / 2.0), roundf(r.get_center().y + 4)), s, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UITheme.FONT_PX, UITheme.GOLD if focused else UITheme.PAPER)


## A 34x34-style slot or grid cell: lacquer square with cut corners, EDGE border, rarity trim inside, FOCUS ring
## when selected, an optional icon (drawn centred, at most the cell size) and a small corner badge.
static func slot(c: CanvasItem, r: Rect2, icon: Texture2D, trim: Color, focused: bool, badge := "") -> void:
	var k := 3.0
	var poly := PackedVector2Array([r.position + Vector2(k, 0), Vector2(r.end.x - k, r.position.y), Vector2(r.end.x, r.position.y + k),
		r.end - Vector2(0, k), r.end - Vector2(k, 0), Vector2(r.position.x + k, r.end.y), Vector2(r.position.x, r.end.y - k), r.position + Vector2(0, k)])
	c.draw_colored_polygon(poly, UITheme.LACQUER)
	var edge := poly.duplicate()
	edge.append(poly[0])
	c.draw_polyline(edge, UITheme.FOCUS if focused else UITheme.EDGE, 1.0)
	var inner := r.grow(-2)
	if trim.a > 0.0:
		c.draw_rect(Rect2(inner.position + Vector2(k - 1, 0), Vector2(inner.size.x - 2 * (k - 1), 1)), trim)
		c.draw_rect(Rect2(inner.position.x + k - 1, inner.end.y - 1, inner.size.x - 2 * (k - 1), 1), trim)
		c.draw_rect(Rect2(inner.position + Vector2(0, k - 1), Vector2(1, inner.size.y - 2 * (k - 1))), Color(trim, 0.6))
		c.draw_rect(Rect2(inner.end.x - 1, inner.position.y + k - 1, 1, inner.size.y - 2 * (k - 1)), Color(trim, 0.6))
	if icon != null:
		var s := minf(1.0, (r.size.x - 8.0) / maxf(1.0, icon.get_width()))
		var sz := (icon.get_size() * s).floor()
		c.draw_texture_rect(icon, Rect2((r.get_center() - sz / 2.0).floor(), sz), false)
	if focused:
		c.draw_rect(r.grow(2), Color(UITheme.FOCUS, 0.45), false, 1.0)
	if badge != "":
		var bw := UITheme.text_width(badge, UITheme.bold()) + 4.0
		var br := Rect2(r.end - Vector2(bw + 1, 11), Vector2(bw, 10))
		c.draw_rect(br, UITheme.INK)
		c.draw_rect(br, trim if trim.a > 0.0 else UITheme.EDGE, false, 1.0)
		c.draw_string(UITheme.bold(), br.position + Vector2(2, 8), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.FONT_PX, UITheme.GOLD)


## A progress bar: dark well, `col` fill, a light top line on the fill.
static func bar(c: CanvasItem, r: Rect2, frac: float, col: Color) -> void:
	c.draw_rect(r, Color("2b2440"))
	var f := clampf(frac, 0.0, 1.0)
	if f > 0.0:
		c.draw_rect(Rect2(r.position, Vector2(roundf(r.size.x * f), r.size.y)), col)
		c.draw_rect(Rect2(r.position, Vector2(roundf(r.size.x * f), 1)), col.lightened(0.35))
	c.draw_rect(r, Color(UITheme.INK, 0.8), false, 1.0)


## `n` square pips from `pos`, the first `filled` in `col`.
static func pips(c: CanvasItem, pos: Vector2, n: int, filled: int, col: Color) -> void:
	for k in n:
		var r := Rect2(pos + Vector2(k * 7, 0), Vector2(5, 5))
		c.draw_rect(r, col if k < filled else Color(col, 0.18))
		c.draw_rect(r, Color(UITheme.INK, 0.7), false, 1.0)


## A red seal stamp (done) or its faint outline (not yet), centred on `pos`.
static func seal(c: CanvasItem, pos: Vector2, on: bool) -> void:
	var r := Rect2(pos - Vector2(8, 8), Vector2(16, 16))
	if on:
		c.draw_rect(r, UITheme.SEAL)
		c.draw_rect(r.grow(-2), Color(UITheme.PAPER, 0.75), false, 1.0)
		c.draw_rect(Rect2(pos - Vector2(3, 1), Vector2(6, 2)), Color(UITheme.PAPER, 0.85))
		c.draw_rect(Rect2(pos - Vector2(1, 3), Vector2(2, 6)), Color(UITheme.PAPER, 0.85))
	else:
		c.draw_rect(r, Color(UITheme.SEAL, 0.35), false, 1.0)


## One line of text with its top-left at `pos`. big = display size; ink = no outline (on paper).
static func text(c: CanvasItem, pos: Vector2, s: String, col := UITheme.PAPER, big := false, ink := false) -> void:
	var sz := UITheme.FONT_BIG if big else UITheme.FONT_PX
	var f := (UITheme.bold_ink() if ink else UITheme.bold()) if big else (UITheme.ink_font() if ink else UITheme.font())
	c.draw_string(f, pos + Vector2(0, 16 if big else 8), s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


## Word-wrapped text in width `w`, 10 units per line, at most `max_lines`. Returns the y under the last line.
static func wrap(c: CanvasItem, pos: Vector2, w: float, s: String, col: Color, max_lines := 4) -> float:
	var words := s.split(" ")
	var line := ""
	var y := pos.y
	var n := 0
	var ink := col.get_luminance() < 0.35
	for wd in words:
		if line != "" and UITheme.text_width(line + " " + wd) > w:
			text(c, Vector2(pos.x, y), line, col, false, ink)
			y += 10
			n += 1
			line = wd
			if n >= max_lines:
				return y
		else:
			line = wd if line == "" else line + " " + wd
	if line != "":
		text(c, Vector2(pos.x, y), line, col, false, ink)
		y += 10
	return y


## A compare delta at `pos`: green "+n", red "-n", nothing for 0. Returns nothing.
static func delta(c: CanvasItem, pos: Vector2, v: int) -> void:
	if v == 0:
		return
	text(c, pos, ("+%d" % v) if v > 0 else str(v), UITheme.GOOD if v > 0 else UITheme.BAD)
