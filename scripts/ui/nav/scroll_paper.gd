class_name ScrollPaper
extends RefCounted
## v0.6 nav (Worker 2): shared drawing for the Scroll, Bag, Popples and Hero road pages ("lantern lacquer").
## Parchment (the Scroll pages: a two-page spread in landscape, one page in portrait, red seal stamps) and the
## lacquer cards, cells, bars and icons the other pages use. All static; first argument is the CanvasItem.
## Positions are UI units; text positions are the top-left of the line (a body line is 10 units tall).

const LACQUER := Color("1d1830")
const LACQUER_HI := Color("2a2346")
const LACQUER_LO := Color("141022")
const WOOD := Color("4a2620")
const WOOD_HI := Color("7a3a2a")
const PAPER_DEEP := Color("f3e2c0")
const PAPER_EDGE := Color("d8bd8e")
const PAPER_FIBRE := Color("e7d1a6")
const INK := Color("2a1a2a")
const INK_SOFT := Color("6a4a5a")
const SEAL := Color("b8443a")
const GOOD := Color("8fe08a")
const BAD := Color("ff7a6a")
const LINE := 10.0  ## body line height

static var _tex_cache: Dictionary = {}


# ---------- text ----------

static func text(c: CanvasItem, pos: Vector2, s: String, col: Color, ink := false, is_bold := false, big := false) -> void:
	var f: Font
	if ink:
		f = UITheme.bold_ink() if is_bold else UITheme.ink_font()
	else:
		f = UITheme.bold() if is_bold else UITheme.font()
	c.draw_string(f, pos + Vector2(0, 16 if big else 8), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18 if big else 9, col)


## Right-aligned at x = right.
static func text_r(c: CanvasItem, right: float, y: float, s: String, col: Color, ink := false, is_bold := false) -> void:
	text(c, Vector2(right - width(s, is_bold), y), s, col, ink, is_bold)


static func text_c(c: CanvasItem, cx: float, y: float, s: String, col: Color, ink := false, is_bold := false) -> void:
	text(c, Vector2(roundf(cx - width(s, is_bold) / 2.0), y), s, col, ink, is_bold)


static func width(s: String, is_bold := false, big := false) -> float:
	return UITheme.text_width(s, UITheme.bold() if is_bold else UITheme.font(), 18 if big else 9)


## Cuts `s` to fit `w` units, ending in "..".
static func fit(s: String, w: float, is_bold := false) -> String:
	if width(s, is_bold) <= w:
		return s
	var t := s
	while t.length() > 1 and width(t + "..", is_bold) > w:
		t = t.left(t.length() - 1)
	return t.strip_edges() + ".."


## Word-wrapped text; returns the y below the last line drawn.
static func wrap(c: CanvasItem, pos: Vector2, w: float, s: String, col: Color, ink := false, max_lines := 4) -> float:
	var y := pos.y
	var lines := wrap_lines(s, w)
	for n in mini(lines.size(), max_lines):
		var line := lines[n]
		if n == max_lines - 1 and lines.size() > max_lines:
			line = fit(line + " " + lines[n + 1], w)
		text(c, Vector2(pos.x, y), line, col, ink)
		y += LINE
	return y


static func wrap_lines(s: String, w: float) -> PackedStringArray:
	var out: PackedStringArray = []
	var line := ""
	for wd in s.split(" ", false):
		if line != "" and width(line + " " + wd) > w:
			out.append(line)
			line = wd
		else:
			line = wd if line == "" else line + " " + wd
	if line != "":
		out.append(line)
	return out


# ---------- shapes ----------

## A rect with its four corner pixels cut (the menu's "cut corner" look).
static func cut_rect(c: CanvasItem, r: Rect2, col: Color, cut := 1.0) -> void:
	c.draw_rect(Rect2(r.position.x + cut, r.position.y, r.size.x - 2 * cut, r.size.y), col)
	c.draw_rect(Rect2(r.position.x, r.position.y + cut, cut, r.size.y - 2 * cut), col)
	c.draw_rect(Rect2(r.end.x - cut, r.position.y + cut, cut, r.size.y - 2 * cut), col)


## A 1-unit outline with cut corners.
static func cut_border(c: CanvasItem, r: Rect2, col: Color, cut := 1.0) -> void:
	c.draw_rect(Rect2(r.position.x + cut, r.position.y, r.size.x - 2 * cut, 1), col)
	c.draw_rect(Rect2(r.position.x + cut, r.end.y - 1, r.size.x - 2 * cut, 1), col)
	c.draw_rect(Rect2(r.position.x, r.position.y + cut, 1, r.size.y - 2 * cut), col)
	c.draw_rect(Rect2(r.end.x - 1, r.position.y + cut, 1, r.size.y - 2 * cut), col)


## A lacquer card for the dark pages: deep fill, edge line, accent top line.
static func card(c: CanvasItem, r: Rect2, accent: Color = UITheme.LANTERN, fill: Color = LACQUER) -> void:
	cut_rect(c, r, fill, 2.0)
	cut_border(c, r, Color(UITheme.EDGE, 0.75), 2.0)
	c.draw_rect(Rect2(r.position.x + 2, r.position.y, r.size.x - 4, 1), accent)


## A 34-unit style cell: dark square, cut corners, edge, rarity trim inside, focus ring.
static func cell(c: CanvasItem, r: Rect2, trim: Color, focused: bool, empty := false) -> void:
	cut_rect(c, r, LACQUER_LO if not empty else Color(LACQUER_LO, 0.55), 2.0)
	cut_border(c, r, Color(UITheme.EDGE, 0.9 if not empty else 0.35), 2.0)
	if not empty:
		cut_border(c, r.grow(-2), Color(trim, 0.85), 1.0)
	if focused:
		focus_ring(c, r)


## The keyboard / selection ring: a FOCUS outline one unit outside plus corner brackets.
static func focus_ring(c: CanvasItem, r: Rect2, col: Color = UITheme.FOCUS) -> void:
	var g := r.grow(1)
	cut_border(c, g, col, 1.0)
	for k in 4:
		var p := Vector2(g.position.x if k % 2 == 0 else g.end.x - 4, g.position.y if k < 2 else g.end.y - 1)
		c.draw_rect(Rect2(p - Vector2(0, 0 if k < 2 else 0), Vector2(4, 1)), col)
		var q := Vector2(g.position.x - 1 if k % 2 == 0 else g.end.x, g.position.y - 1 if k < 2 else g.end.y - 3)
		c.draw_rect(Rect2(q, Vector2(1, 4)), col)


## Selection on parchment: a soft ink wash, a red edge mark and a thin ink frame.
static func paper_focus(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r, Color(INK, 0.07))
	cut_border(c, r, Color(SEAL, 0.9), 1.0)
	c.draw_rect(Rect2(r.position.x, r.position.y + 2, 2, r.size.y - 4), SEAL)


static func bar(c: CanvasItem, r: Rect2, frac: float, col: Color, bg: Color = Color(0, 0, 0, 0.45)) -> void:
	c.draw_rect(r, bg)
	var w := floorf((r.size.x - 2) * clampf(frac, 0.0, 1.0))
	if w > 0:
		c.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(w, r.size.y - 2)), col)
		c.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(w, 1)), col.lightened(0.35))


static func hp_col(frac: float) -> Color:
	return UITheme.HP if frac > 0.5 else (UITheme.XP if frac > 0.25 else BAD)


static func pips(c: CanvasItem, pos: Vector2, n: int, filled: int, col: Color, off: Color = Color(1, 1, 1, 0.14), size := 3.0) -> void:
	for i in n:
		c.draw_rect(Rect2(pos + Vector2(i * (size + 2), 0), Vector2(size, size)), col if i < filled else off)


## A small element tag: coloured square plus the name. Returns its width.
static func el_tag(c: CanvasItem, pos: Vector2, el: int, ink := false) -> float:
	var col: Color = Elements.COLORS.get(el, Color.WHITE)
	var n := Elements.name_of(el)
	var w := width(n) + 12
	c.draw_rect(Rect2(pos, Vector2(w, 10)), Color(col, 0.22 if ink else 0.28))
	c.draw_rect(Rect2(pos + Vector2(2, 2), Vector2(6, 6)), col)
	text(c, pos + Vector2(10, 0.5), n, col.darkened(0.5) if ink else col.lightened(0.25), ink)
	return w


## A key or tag badge (dark box, gold letter).
static func badge(c: CanvasItem, r: Rect2, s: String, bg: Color = UITheme.INK, fg: Color = UITheme.GOLD) -> void:
	c.draw_rect(r, bg)
	text_c(c, r.get_center().x, r.position.y + (r.size.y - 10.0) / 2.0, s, fg)


# ---------- parchment ----------

## A parchment sheet over `r`. Two pages (landscape spread) put a stitched fold down the middle.
static func spread(c: CanvasItem, r: Rect2, two_pages: bool, fold_x := -1.0) -> void:
	c.draw_rect(r, PAPER_DEEP)
	c.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), UITheme.PAPER)
	# curled edges, stepped (no gradients)
	for k in 3:
		var col := PAPER_EDGE.lerp(PAPER_DEEP, k / 3.0)
		c.draw_rect(Rect2(r.position.x + k, r.position.y, 1, r.size.y), col)
		c.draw_rect(Rect2(r.end.x - 1 - k, r.position.y, 1, r.size.y), col)
	c.draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), PAPER_EDGE)
	# fibres: a fixed scatter, the same every frame
	var n := int(r.size.x * r.size.y / 70.0)
	var seed := 1337
	for i in n:
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var x := float(seed % int(maxf(1.0, r.size.x - 8))) + 4.0
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var y := float(seed % int(maxf(1.0, r.size.y - 4))) + 2.0
		c.draw_rect(Rect2(r.position + Vector2(x, y), Vector2(1 + (seed >> 7) % 3, 1)), PAPER_FIBRE if (seed >> 3) % 5 else Color(UITheme.PAPER, 0.8))
	if two_pages:
		var mx := roundf(r.get_center().x) if fold_x < 0.0 else roundf(r.position.x + fold_x)
		var bands := [Color("eadabb"), Color("e0c99e"), Color("d2b585"), Color("c4a573"), Color("d2b585"), Color("e0c99e"), Color("eadabb")]
		for k in bands.size():
			c.draw_rect(Rect2(mx - 3 + k, r.position.y, 1, r.size.y), bands[k])
		var y := r.position.y + 6
		while y < r.end.y - 6:
			c.draw_rect(Rect2(mx, y, 1, 3), Color(SEAL, 0.55))
			y += 8


## The red ribbon bookmark hanging from the top edge at x.
static func ribbon(c: CanvasItem, x: float, top: float, h := 18.0) -> void:
	c.draw_rect(Rect2(x, top, 6, h), SEAL)
	c.draw_rect(Rect2(x, top, 1, h), SEAL.lightened(0.2))
	c.draw_rect(Rect2(x + 2, top + h - 2, 2, 2), PAPER_DEEP)
	c.draw_rect(Rect2(x + 1, top + h - 1, 4, 1), PAPER_DEEP)


## A ruled heading on parchment: ink title, a thin rule, a small red diamond at the start.
static func heading(c: CanvasItem, pos: Vector2, w: float, s: String) -> void:
	c.draw_rect(Rect2(pos + Vector2(0, 3), Vector2(4, 4)), SEAL)
	text(c, pos + Vector2(7, 0), s, INK, true, true)
	var tx := pos.x + 10 + width(s, true)
	c.draw_rect(Rect2(tx, pos.y + 5, maxf(0.0, pos.x + w - tx), 1), Color(INK, 0.22))


## The red seal stamp (done) or a faint dashed ring (not yet). r = radius in units.
static func seal(c: CanvasItem, ctr: Vector2, on: bool, r := 9.0) -> void:
	var p := ctr.round()
	if on:
		c.draw_circle(p, r, SEAL)
		for k in 10:  # notched stamp edge
			var a := TAU * k / 10.0 + 0.3
			c.draw_rect(Rect2((p + Vector2(cos(a), sin(a)) * (r - 0.5)).floor(), Vector2(1, 1)), PAPER_DEEP)
		c.draw_arc(p, r - 2.5, 0, TAU, 24, Color(UITheme.PAPER, 0.85), 1.0)
		# glyph: a lantern mark (original), drawn in paper
		var g := Color(UITheme.PAPER, 0.95)
		c.draw_rect(Rect2(p + Vector2(-1, -5), Vector2(3, 1)), g)
		c.draw_rect(Rect2(p + Vector2(-3, -3), Vector2(7, 5)), g)
		c.draw_rect(Rect2(p + Vector2(-2, -2), Vector2(5, 3)), SEAL)
		c.draw_rect(Rect2(p + Vector2(0, -2), Vector2(1, 3)), g)
		c.draw_rect(Rect2(p + Vector2(-1, 3), Vector2(3, 1)), g)
	else:
		for k in 16:
			if k % 2 == 0:
				c.draw_arc(p, r - 1, TAU * k / 16.0, TAU * (k + 1) / 16.0, 3, Color(INK, 0.28), 1.0)


# ---------- sprites ----------

## The first idle frame of a species' sheet, cropped to its pixels. {tex: Texture2D, k: units per sheet pixel at
## native size} or {} when the species has no sheet (the evolution line is searched for a stand-in).
static func popple_frame(sp: PoppleSpecies) -> Dictionary:
	if sp == null:
		return {}
	var path := sp.sprite_sheet
	if path == "" or not ResourceLoader.exists(path):
		path = ""
		for st in sp.evolution:
			var other: PoppleSpecies = null
			var p2 := "res://data/species/%s.tres" % String(st.species_id)
			if ResourceLoader.exists(p2):
				other = load(p2) as PoppleSpecies
			if other and other.sprite_sheet != "" and ResourceLoader.exists(other.sprite_sheet):
				path = other.sprite_sheet
	if path == "":
		return {}
	if _tex_cache.has(path):
		return _tex_cache[path]
	var out := {}
	var meta: Dictionary = SheetLoader.load_sheet(path)["meta"]
	var anim := ""
	for cand in ["idle_s", "idle", "idle-left", "walk_s", "walk-down"]:
		if meta["anims"].has(cand):
			anim = cand
			break
	if anim == "":
		anim = String(meta["anims"].keys()[0])
	var f: Dictionary = meta["frames"][int(meta["anims"][anim]["frames"][0])]
	var region := Rect2(f["x"], f["y"], f["w"], f["h"])
	var atlas: Texture2D = load(path)
	var img := atlas.get_image() if atlas else null
	if img:
		if img.is_compressed():
			img.decompress()
		var used := img.get_region(Rect2i(region)).get_used_rect()
		if used.size.x > 0:
			region = Rect2(region.position + Vector2(used.position), Vector2(used.size))
	var at := AtlasTexture.new()
	at.atlas = atlas
	at.region = region
	out = {"tex": at, "k": SheetLoader.sheet_scale(meta)}
	_tex_cache[path] = out
	return out


## Draws a Popple standing on the bottom centre of `box`, as large as fits at a crisp scale (whole native pixels),
## never above `max_k` units per sheet pixel. `silhouette` draws it as an ink shape (unseen species).
static func draw_popple(c: CanvasItem, sp: PoppleSpecies, box: Rect2, max_k := 1.0, silhouette := false, alpha := 1.0) -> void:
	var fr := popple_frame(sp)
	if fr.is_empty():
		_blob(c, box, silhouette, alpha)
		return
	var tex: Texture2D = fr["tex"]
	var ts := tex.get_size()
	var k := max_k
	while k > 0.5 and (ts.x * k > box.size.x or ts.y * k > box.size.y):
		k -= 0.5
	var mod := Color(0.16, 0.1, 0.16, 0.55 * alpha) if silhouette else Color(1, 1, 1, alpha)
	if ts.x * k > box.size.x + 2 or ts.y * k > box.size.y + 2:
		# too big even at native size (mounts, large forms): the head-and-shoulders crop, scaled to fit
		var pt := _portrait_of(sp)
		if pt:
			var ps := SheetLoader.portrait_size(pt)
			var f := minf(1.0, minf(box.size.x / ps.x, box.size.y / ps.y))
			var psz := (ps * f).round()
			c.draw_texture_rect(pt, Rect2((box.get_center() - psz / 2.0).round(), psz), false, mod)
			return
		k = minf(box.size.x / ts.x, box.size.y / ts.y)
	var sz := (ts * k).round()
	var pos := Vector2(roundf(box.get_center().x - sz.x / 2.0), roundf(box.end.y - sz.y))
	c.draw_texture_rect(tex, Rect2(pos, sz), false, mod)


static func _portrait_of(sp: PoppleSpecies) -> Texture2D:
	var key := "portrait:" + String(sp.id)
	if not _tex_cache.has(key):
		var path := sp.sprite_sheet
		_tex_cache[key] = SheetLoader.portrait(path, sp.height_px) if path != "" and ResourceLoader.exists(path) else null
	return _tex_cache[key]


## A Popple with no sheet yet: a soft egg with a question mark, inside the box.
static func _blob(c: CanvasItem, box: Rect2, silhouette: bool, alpha := 1.0) -> void:
	var h := minf(box.size.y - 2, 22.0)
	var w := minf(box.size.x - 4, h * 0.8)
	var ctr := Vector2(box.get_center().x, box.end.y - h / 2.0 - 1).round()
	var col := Color(INK, 0.3 * alpha) if silhouette else Color(UITheme.MUTED, 0.45 * alpha)
	c.draw_circle(ctr + Vector2(0, h * 0.12), w / 2.0, col)
	c.draw_circle(ctr - Vector2(0, h * 0.12), w / 2.4, col)
	text_c(c, ctr.x, ctr.y - 5, "?", Color(UITheme.PAPER, 0.7 * alpha) if not silhouette else Color(PAPER_DEEP, 0.9))


# ---------- item icons (original, drawn in code) ----------

## kind: item | gear_set | piece | good | key. `s` = units per icon pixel (1 in cells, 2 in the detail pane).
static func item_icon(c: CanvasItem, ctr: Vector2, e: Dictionary, s := 1.0) -> void:
	var kind := String(e.get("kind", "item"))
	var trim: Color = e.get("trim", UITheme.PAPER)
	var o := (ctr - Vector2(8, 8) * s).round()
	var px := func(x: float, y: float, w: float, h: float, col: Color) -> void:
		c.draw_rect(Rect2(o + Vector2(x, y) * s, Vector2(w, h) * s), col)
	match kind:
		"item":
			if String(e.get("id", "")) == "tea":
				var cup := Color("e9e1cf")
				px.call(4, 6, 8, 7, cup)
				px.call(5, 7, 6, 2, Color("8bbf6a"))
				px.call(12, 7, 2, 1, cup)
				px.call(13, 8, 1, 3, cup)
				px.call(12, 10, 2, 1, cup)
				px.call(5, 13, 6, 1, Color("b8a890"))
				px.call(3, 14, 10, 1, Color("8a7a6a"))
				px.call(6, 2, 1, 3, Color(UITheme.PAPER, 0.7))
				px.call(9, 1, 1, 4, Color(UITheme.PAPER, 0.5))
				px.call(5, 9, 1, 3, Color(UITheme.PAPER, 0.6))
			else:
				px.call(5, 3, 6, 10, Color("8ac8ff"))
				px.call(6, 1, 4, 2, Color("c6cce2"))
				px.call(6, 6, 4, 6, Color("4a7ab8"))
		"key":
			px.call(3, 6, 5, 5, UITheme.GOLD)
			px.call(4, 7, 3, 3, LACQUER)
			px.call(8, 8, 6, 1, UITheme.GOLD)
			px.call(12, 9, 1, 2, UITheme.GOLD)
			px.call(10, 9, 1, 2, UITheme.GOLD)
		"gear_set":
			c.draw_circle(ctr, 6.5 * s, Color(trim, 0.35))
			c.draw_arc(ctr, 6.5 * s, 0, TAU, 24, trim, maxf(1.0, s))
			px.call(7, 3, 2, 10, trim)
			px.call(3, 7, 10, 2, trim)
			px.call(6, 6, 4, 4, UITheme.PAPER)
		"piece":
			_piece_icon(px, String(e.get("slot", "")), trim)
		"good":
			_good_icon(px, String(e.get("id", "")), trim)


## Harvest goods: a shape family and a colour per good id (data/harvest.json ids; unknown ids get a sack).
const GOOD_LOOK := {
	"copper_ore": ["rock", "c8784a"], "kiln_clay": ["rock", "b0684a"], "jade": ["rock", "5ab88a"],
	"tea_leaf": ["leaf", "6aa84a"], "tea_bud": ["leaf", "d8e0c0"], "reeds": ["log", "b8a860"], "bamboo": ["log", "7ab05a"],
	"cedar_log": ["log", "9a6a48"], "lotus_root": ["round", "e8c8b0"], "pumpkin": ["round", "e8963a"], "berries": ["round", "a04a7a"],
	"river_fish": ["fish", "c89a5a"], "silver_eel": ["fish", "b8c0d0"], "fireflies": ["jar", "f0e070"], "silk_moth": ["round", "f0ece0"],
}


static func _good_icon(px: Callable, id: String, trim: Color) -> void:
	var look: Array = GOOD_LOOK.get(id, ["sack", "c8a878"])
	var col := Color(String(look[1]))
	var dk := col.darkened(0.3)
	var hi := col.lightened(0.35)
	match String(look[0]):
		"rock":
			px.call(3, 8, 10, 5, dk)
			px.call(4, 6, 7, 3, col)
			px.call(6, 5, 4, 1, col)
			px.call(5, 7, 2, 1, hi)
			px.call(9, 9, 2, 2, hi)
			px.call(2, 13, 12, 1, Color(0, 0, 0, 0.35))
		"leaf":
			px.call(7, 3, 2, 10, col)
			px.call(5, 5, 6, 6, col)
			px.call(4, 7, 8, 3, col)
			px.call(8, 4, 1, 9, dk)
			px.call(5, 6, 2, 1, hi)
			px.call(8, 13, 1, 2, Color("6a4a30"))
		"log":
			px.call(3, 6, 10, 5, col)
			px.call(3, 6, 10, 1, hi)
			px.call(3, 10, 10, 1, dk)
			px.call(12, 6, 2, 5, dk.darkened(0.2))
			px.call(12, 8, 1, 1, hi)
		"round":
			px.call(4, 5, 8, 8, col)
			px.call(3, 7, 10, 4, col)
			px.call(5, 6, 2, 2, hi)
			px.call(4, 11, 8, 1, dk)
			px.call(7, 3, 2, 2, Color("5a8a3a"))
		"fish":
			px.call(3, 7, 8, 4, col)
			px.call(4, 6, 6, 1, col)
			px.call(4, 11, 6, 1, dk)
			px.call(11, 6, 2, 6, dk)
			px.call(13, 5, 1, 2, dk)
			px.call(13, 11, 1, 2, dk)
			px.call(5, 8, 1, 1, LACQUER)
			px.call(6, 7, 3, 1, hi)
		"jar":
			px.call(5, 3, 6, 2, Color("8a6a48"))
			px.call(4, 5, 8, 9, Color(Color("c6dce8"), 0.55))
			px.call(6, 7, 1, 1, col)
			px.call(9, 9, 1, 1, col)
			px.call(7, 11, 1, 1, col)
			px.call(4, 5, 1, 9, Color(UITheme.PAPER, 0.6))
		_:
			px.call(4, 6, 8, 8, col)
			px.call(5, 4, 6, 2, col.darkened(0.1))
			px.call(6, 3, 4, 1, dk)
			px.call(4, 8, 8, 1, dk)
	px.call(12, 12, 2, 2, trim)


static func _piece_icon(px: Callable, slot: String, trim: Color) -> void:
	var m := Color("c6cce2")
	match slot:
		"weapon":
			for i in 8:
				px.call(4 + i, 11 - i, 2, 1, m)
			px.call(3, 10, 4, 1, trim)
			px.call(4, 9, 1, 3, trim)
			px.call(2, 13, 2, 2, Color("8a6a48"))
		"offhand":
			px.call(4, 3, 8, 7, m)
			px.call(5, 10, 6, 2, m)
			px.call(7, 12, 2, 1, m)
			px.call(7, 4, 2, 6, trim)
		"head":
			px.call(4, 5, 8, 6, m)
			px.call(3, 10, 10, 2, m)
			px.call(5, 8, 6, 1, LACQUER)
			px.call(7, 3, 2, 2, trim)
		"body":
			px.call(4, 4, 8, 9, m)
			px.call(2, 4, 2, 5, m)
			px.call(12, 4, 2, 5, m)
			px.call(7, 4, 2, 9, trim)
		"legs":
			px.call(4, 3, 8, 3, m)
			px.call(4, 6, 3, 8, m)
			px.call(9, 6, 3, 8, m)
			px.call(4, 3, 8, 1, trim)
		"feet":
			px.call(5, 3, 4, 8, m)
			px.call(5, 11, 8, 3, m)
			px.call(5, 10, 4, 1, trim)
		_:
			px.call(7, 2, 2, 4, trim)
			px.call(5, 6, 6, 6, m)
			px.call(6, 7, 4, 4, trim)


# ---------- focus movement ----------

## Spatial focus: the index of the rect nearest to rects[from] in direction `dir` (a unit axis vector), or `from`
## when nothing lies that way. Empty rects are skipped.
static func nearest(rects: Array, from: int, dir: Vector2) -> int:
	if from < 0 or from >= rects.size():
		return 0 if not rects.is_empty() else -1
	var a: Rect2 = rects[from]
	var best := from
	var best_s := INF
	for i in rects.size():
		var b: Rect2 = rects[i]
		if i == from or b.size == Vector2.ZERO:
			continue
		var d := b.get_center() - a.get_center()
		var along := d.dot(dir)
		if along <= 2.0:
			continue
		var across := absf(d.dot(Vector2(dir.y, dir.x)))
		var s := along + across * 2.0
		if s < best_s:
			best_s = s
			best = i
	return best


## Grows a rect to at least `m` units each way, around its centre (hit rects for touch).
static func hit(r: Rect2, m := 34.0) -> Rect2:
	var dx := maxf(0.0, m - r.size.x) / 2.0
	var dy := maxf(0.0, m - r.size.y) / 2.0
	return r.grow_individual(dx, dy, dx, dy)


# ---------- pure page models (no autoloads: tested in tests/core/test_core.gd) ----------

class Model:
	## The Popple Log list: Fox Kit (the starter that is not in the 25), then the first stage of each of the 25.
	const FALLBACK := ["foxkit", "froggle", "ripplet", "dipdot", "kindlit", "koiloo", "gillbub"]
	const LIST_PATH := "res://data/popples_25.json"
	## Working names until Jerome confirms (V06-INTEGRATION.md, "Dojo towns and elements").
	const DOJOS := [
		{"id": "tide", "name": "Ember Tide Dojo", "town": "Suiren", "town_no": 1, "element": "Fire", "els": [Elements.Type.FIRE]},
		{"id": "mist_temple", "name": "Frost Mist Temple", "town": "Kirimori", "town_no": 3, "element": "Ice", "els": [Elements.Type.FROST]},
		{"id": "kiln_court", "name": "Storm Kiln Court", "town": "Hanyao", "town_no": 7, "element": "Lightning", "els": [Elements.Type.LIGHTNING], "note": "Harvest and the Market open here."},
		{"id": "lantern_river", "name": "Rootstone Lantern Dojo", "town": "Tomoshibi", "town_no": 10, "element": "Leaf and earth", "els": [Elements.Type.PLANT, Elements.Type.EARTH]},
	]

	## Pure row model, in the tested order. Each spec: {kind: evolve | member | test | harvest | mount, popple, to}.
	static func row_specs(members: Array, harvest: Array, stable: Array, db: SpeciesDB, test_evolve: bool) -> Array:
		var out: Array = []
		var any_ready := false
		for p in members:
			var to: PoppleSpecies = (p as Popple).evolve_target(db)
			if to != null:
				out.append({"kind": "evolve", "popple": p, "to": to})
				any_ready = true
		for p in members:
			out.append({"kind": "member", "popple": p})
		if test_evolve and not any_ready:
			out.append({"kind": "test", "popple": null})
		for p in harvest:
			out.append({"kind": "harvest", "popple": p})
		for p in stable:
			out.append({"kind": "mount", "popple": p})
		return out

	## The log order: Fox Kit (when the database has it), then the 25 in their numbered order, first stages only.
	static func species_ids(db: SpeciesDB) -> Array:
		var out: Array = []
		if db.has(&"foxkit"):
			out.append("foxkit")
		var raw := FileAccess.get_file_as_string(LIST_PATH) if FileAccess.file_exists(LIST_PATH) else ""
		var d: Variant = JSON.parse_string(raw) if raw != "" else null
		if d is Dictionary and (d as Dictionary).get("popples") is Array:
			var list: Array = d["popples"]
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("number", 0)) < int(b.get("number", 0)))
			for e in list:
				var nm := String(e.get("name", ""))
				var st: Array = e.get("stages", [])
				if not st.is_empty():
					nm = String((st[0] as Dictionary).get("name", nm))
				var id := nm.to_lower().replace(" ", "_")
				if db.has(StringName(id)) and not out.has(id):
					out.append(id)
		if out.size() <= 1:
			for id in FALLBACK:
				if db.has(StringName(id)) and not out.has(id):
					out.append(id)
		return out


	## Partner = owned (party, Harvest list, stable) without a contract; then Contracted, Seen, Unknown.
	static func status_of(id: String, owned: Array, contracted: PackedStringArray, seen: PackedStringArray) -> String:
		if contracted.has(id):
			return "Contracted"
		if owned.has(id):
			return "Partner"
		if seen.has(id):
			return "Seen"
		return "Unknown"


	## Species ids you own, each with its whole evolution line (a Nimbuffle in the party makes Froggle a Partner).
	static func owned_ids(popples: Array) -> Array:
		var out: Array = []
		for p in popples:
			var sp: PoppleSpecies = (p as Popple).species
			out.append(String(sp.id))
			for st in sp.evolution:
				if not out.has(String(st.species_id)):
					out.append(String(st.species_id))
		return out

	static func dojo_data(id: String) -> Dictionary:
		var path := "res://data/dojos/%s.json" % id
		if not FileAccess.file_exists(path):
			return {}
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		return v if v is Dictionary else {}

	## One row per dojo, in contract order: {id, text, sub, seal: bool, dojo: Dictionary}.
	## Follow-up: the town (id, display name and number), the elements and the master come from data: the town from
	## data/regions.json (WorldDB.DOJO_TOWNS as a fallback) named by the world db (data/world/hunto.json, then the
	## story's working names), the elements and the master from data/dojos/<id>.json. DOJOS is only the fallback.
	static func dojo_rows(beaten: PackedStringArray) -> Array:
		var out: Array = []
		var reg := {}
		for rd in Regions.dojos("hunto"):
			if rd is Dictionary:
				reg[String(rd.get("id", ""))] = rd
		var towns: Array = Regions.get_region("hunto").get("towns", [])
		for d0 in DOJOS:
			var d: Dictionary = (d0 as Dictionary).duplicate()
			var id := String(d["id"])
			var data := dojo_data(id)  # the dojo farm's data/dojos/<id>.json names win over the working names
			var rd: Dictionary = reg.get(id, {})
			if data.has("name"):
				d["name"] = String(data["name"])
			elif rd.has("name"):
				d["name"] = String(rd["name"])
			if data.get("master") is Dictionary and (data["master"] as Dictionary).has("name"):
				d["master"] = String(data["master"]["name"])
			var town_id := String(rd.get("town", data.get("town", WorldDB.DOJO_TOWNS.get(id, ""))))
			if town_id != "":
				d["town_id"] = town_id
				d["town"] = town_label(town_id, String(d["town"]))
				if towns.has(town_id):
					d["town_no"] = towns.find(town_id) + 1
			var els: Array = []
			for e in data.get("elements", []):
				var t := Elements.from_name(String(e))
				if t != Elements.Type.NEUTRAL and not els.has(t):
					els.append(t)
			if not els.is_empty():
				d["els"] = els
			var names: Array = rd.get("elements", [rd["element"]] if rd.has("element") else [])
			if not names.is_empty():
				var parts := PackedStringArray()
				for x in names:
					parts.append(String(x).to_lower())
				d["element"] = " and ".join(parts).capitalize() if parts.size() == 1 else parts[0].capitalize() + " and " + " and ".join(parts.slice(1))
			var won := beaten.has(id)
			out.append({"id": d["id"], "text": d["name"], "sub": "%s, town %d   %s   %s" % [d["town"], d["town_no"], d["element"], "Seal earned" if won else "Not yet beaten"],
				"seal": won, "dojo": d})
		return out

	## A town's display name: the world db (hunto.json "name"), else the story's working name, else `fallback`.
	static func town_label(id: String, fallback := "") -> String:
		var db := WorldDB.shared()
		if db.has_area(id) and db.meta(id).has("name"):
			return String(db.meta(id)["name"])
		var sn := StoryScript.town_name(id)
		if sn != "" and sn != id.capitalize():
			return sn
		return fallback if fallback != "" else id.capitalize()

	## Percent of an area's walkable cells visited: `visited` is the saved byte per cell, `walk` the layout's walkable
	## bytes. -1 when the two do not match (no layout for it in this build).
	static func explored_pct(visited: PackedByteArray, walk: PackedByteArray) -> int:
		if walk.is_empty() or visited.size() != walk.size():
			return -1 if not visited.is_empty() else 0
		var n := 0
		var v := 0
		for i in walk.size():
			if walk[i]:
				n += 1
				if visited[i]:
					v += 1
		return int(round(100.0 * v / n)) if n > 0 else 0

	## The road through the region's towns for the Journey page, in town order: [{id, name, no, seen, here, dojo,
	## dojo_name, seal, next}]. `towns`: town ids; `names`: id -> display name; `seen`: Game.areas_seen;
	## `here_town`: the town the hero is in ("" on a road); `dojos`: dojo rows (dojo_rows); `next_id`: the next dojo.
	static func road_towns(towns: Array, names: Dictionary, seen: PackedStringArray, here_town: String, dojos: Array, next_id: String) -> Array:
		var by_town := {}
		for r in dojos:
			var d: Dictionary = (r as Dictionary).get("dojo", {})
			if d.has("town_id"):
				by_town[String(d["town_id"])] = r
		var out: Array = []
		for i in towns.size():
			var id := String(towns[i])
			var e := {"id": id, "name": String(names.get(id, id.capitalize())), "no": i + 1, "seen": seen.has(id), "here": id == here_town,
				"dojo": "", "dojo_name": "", "seal": false, "next": false}
			if by_town.has(id):
				var r: Dictionary = by_town[id]
				e["dojo"] = String(r["id"])
				e["dojo_name"] = String(r["text"])
				e["seal"] = bool(r["seal"])
				e["next"] = String(r["id"]) == next_id
			out.append(e)
		return out

	## The Journey rows come from the story farm (StoryAct1.journey_rows): the Suiren chain, then the road north.
	static func story_rows(f: PackedStringArray, _n_contracts: int, dojos: PackedStringArray) -> Array:
		return StoryAct1.journey_rows(f, dojos)
