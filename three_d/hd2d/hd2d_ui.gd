class_name HD2DUI
extends RefCounted
## The HD-2D slice's shared UI look: one palette, the fonts and the framed panel, so the dialogue box, the HUD plate
## and the notice banners match. Deep navy ink panels with a soft two-tone gradient, a warm gold inner hairline and
## cream text, after the dusk-lantern art. Everything is drawn in code on the 960x540 pixel grid (half a unit of the
## 480x270 UI grid), so edges and text stay hard at any integer window scale.
##
## Fonts: the DotGothic16 bitmap fonts (assets/fonts) at size 9 draw at native 960x540 pixels (the fine "body" size,
## half the chunky pixel-doubled 18). They are loaded as private copies so the project-wide default font that other
## HD-2D labels use is left as it was.
##
## Icons (time of day, place pin, notice medallions, emote bubbles) are small pixel maps drawn here and cached.

const DOT := 0.5  ## one 960x540 pixel in UI units

# Palette ------------------------------------------------------------------------------------------------------------
const INK := Color("070815")          ## outer edge and shadows
const PANEL_TOP := Color("232a55")    ## navy gradient, top
const PANEL_BOT := Color("10132b")    ## navy gradient, bottom
const WELL := Color("0a0c1e")         ## inset wells (portrait, bars, pips)
const GOLD := Color("e8c56b")         ## accents and hairlines
const GOLD_HI := Color("ffe6a3")      ## bright gold (names, ornaments)
const GOLD_DIM := Color("b08f4c")
const CREAM := Color("fff4dc")        ## body text
const CREAM_DIM := Color("cfc3ad")    ## secondary text
const MUTED := Color("8f96c4")        ## labels
const SKY := Color("7cd0ff")
const ROSE := Color("ff8fb0")
const CORAL := Color("ff8a6e")
const HP_HI := Color("a6f07c")
const HP_LO := Color("3f9e5c")
const SPEAKERS := {"You": Color("9fdcff"), "Zeke": Color("ff9a82")}
const FONT_SIZE := 9

static var _fonts := {}
static var _icons := {}


## The fine body font. `outlined` = the variant with a built-in ink outline, for text straight over the world.
static func font(outlined := false) -> FontFile:
	return _font_named("ui" if outlined else "ui_ink")


static func bold(outlined := false) -> FontFile:
	return _font_named("ui_bold" if outlined else "ui_bold_ink")


static func _font_named(n: String) -> FontFile:
	if not _fonts.has(n):
		var f: FontFile = ResourceLoader.load("res://assets/fonts/%s.fnt" % n, "", ResourceLoader.CACHE_MODE_IGNORE)
		f.fixed_size = 18  # 2x detail glyphs: size 9 = half scale = native 960x540 pixels
		f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
		f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		_fonts[n] = f
	return _fonts[n]


## A Label in the fine font with an optional soft drop shadow. `size` 18 = the same glyphs pixel-doubled (titles).
static func label(text: String, color := CREAM, is_bold := false, shadow := true, outlined := false, size := FONT_SIZE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override(&"font", bold(outlined) if is_bold else font(outlined))
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_constant_override(&"line_spacing", 0)
	if shadow:
		l.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.55))
		l.add_theme_constant_override(&"shadow_offset_x", 0)
		l.add_theme_constant_override(&"shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func speaker_color(who: String) -> Color:
	return SPEAKERS.get(who, GOLD_HI)


# Drawing ------------------------------------------------------------------------------------------------------------

## A box with pixel-stepped corners (two dots cut at each corner), filled with a vertical gradient.
static func fill_round(ci: CanvasItem, r: Rect2, top: Color, bot: Color, cut := 1.0) -> void:
	var bands := [
		Rect2(r.position.x + cut, r.position.y, r.size.x - cut * 2.0, r.size.y),
		Rect2(r.position.x + DOT, r.position.y + DOT, r.size.x - DOT * 2.0, r.size.y - DOT * 2.0),
		Rect2(r.position.x, r.position.y + cut, r.size.x, r.size.y - cut * 2.0),
	]
	for b: Rect2 in bands:
		if b.size.x <= 0.0 or b.size.y <= 0.0:
			continue
		var t0 := (b.position.y - r.position.y) / maxf(r.size.y, 0.001)
		var t1 := (b.end.y - r.position.y) / maxf(r.size.y, 0.001)
		var c0 := top.lerp(bot, t0)
		var c1 := top.lerp(bot, t1)
		ci.draw_polygon(PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)]),
			PackedColorArray([c0, c0, c1, c1]))


## A one-dot outline that skips the corner dots (reads as a soft rounded hairline).
static func hairline(ci: CanvasItem, r: Rect2, c: Color) -> void:
	var p := r.position
	var e := r.end
	ci.draw_rect(Rect2(p.x + DOT, p.y, r.size.x - DOT * 2.0, DOT), c)
	ci.draw_rect(Rect2(p.x + DOT, e.y - DOT, r.size.x - DOT * 2.0, DOT), c)
	ci.draw_rect(Rect2(p.x, p.y + DOT, DOT, r.size.y - DOT * 2.0), c)
	ci.draw_rect(Rect2(e.x - DOT, p.y + DOT, DOT, r.size.y - DOT * 2.0), c)


## The shared framed panel: soft drop shadow, ink edge, navy gradient body, a faint top sheen, an inner gold hairline
## and small gold corner studs. `accent` tints the hairline (notice kinds); `alpha` fades the whole frame.
static func frame(ci: CanvasItem, r: Rect2, accent := GOLD, alpha := 1.0, studs := true, top := PANEL_TOP, bot := PANEL_BOT) -> void:
	var a := alpha
	fill_round(ci, Rect2(r.position + Vector2(1.5, 2.5), r.size), Color(0, 0, 0, 0.18 * a), Color(0, 0, 0, 0.18 * a), 1.5)
	fill_round(ci, Rect2(r.position + Vector2(0.5, 1.0), r.size), Color(0, 0, 0, 0.3 * a), Color(0, 0, 0, 0.3 * a), 1.0)
	fill_round(ci, r, Color(INK, 0.96 * a), Color(INK, 0.96 * a), 1.0)
	var body := r.grow(-DOT)
	fill_round(ci, body, Color(top, 0.95 * a), Color(bot, 0.95 * a), 1.0)
	ci.draw_rect(Rect2(body.position.x + 1.0, body.position.y + DOT, body.size.x - 2.0, DOT), Color(1, 1, 1, 0.07 * a))
	var hl := r.grow(-2.0)
	if hl.size.x > 4.0 and hl.size.y > 4.0:
		hairline(ci, hl, Color(accent, 0.55 * a))
		if studs:
			for c: Vector2 in [hl.position, Vector2(hl.end.x - DOT, hl.position.y), Vector2(hl.position.x, hl.end.y - DOT), hl.end - Vector2(DOT, DOT)]:
				ci.draw_rect(Rect2(c, Vector2(DOT, DOT)), Color(GOLD_HI, 0.95 * a))


## An inset well (portrait frame, bar track, pip): darker than the panel with a faint lower lip.
static func well(ci: CanvasItem, r: Rect2, edge := Color(GOLD, 0.35), alpha := 1.0) -> void:
	fill_round(ci, r, Color(INK, 0.9 * alpha), Color(INK, 0.9 * alpha), DOT)
	fill_round(ci, r.grow(-DOT), Color(WELL, 0.95 * alpha), Color(PANEL_BOT, 0.95 * alpha), DOT)
	hairline(ci, r, Color(edge, edge.a * alpha))


## A plain translucent ink plate for Labels (the key help): no frame, just enough to read over the world.
static func plate_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PANEL_BOT, 0.78)
	sb.border_color = Color(GOLD, 0.0)
	sb.anti_aliasing = false
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	return sb


## HP fill colours by how much is left: green, then amber under half, red under a quarter. [hi, lo]
static func hp_colors(ratio: float) -> Array:
	if ratio < 0.25:
		return [Color("ff8a6e"), Color("a83a3a")]
	if ratio < 0.5:
		return [Color("ffd27a"), Color("b07a2a")]
	return [HP_HI, HP_LO]


## A slim gauge: an inset track, a two-tone fill rounded to the fine grid and a bright top edge. `ratio` 0 to 1.
static func bar(ci: CanvasItem, r: Rect2, ratio: float, hi: Color, lo: Color, edge := Color(GOLD, 0.3)) -> void:
	well(ci, r.grow(1.0), edge)
	var fw := roundf(r.size.x * clampf(ratio, 0.0, 1.0) * 2.0) / 2.0
	if fw > 0.0:
		fill_round(ci, Rect2(r.position, Vector2(fw, r.size.y)), hi, lo, DOT)
		ci.draw_rect(Rect2(r.position.x + DOT, r.position.y, maxf(fw - 1.0, 0.0), DOT), Color(1, 1, 1, 0.35))


## One pip (Chain slots, AP and MP points): an empty well, or a lit gem in `c` with a highlight.
static func pip(ci: CanvasItem, r: Rect2, c: Color, lit: bool, edge := Color(GOLD, 0.45)) -> void:
	if not lit:
		well(ci, r, edge)
		return
	var cut := 1.0 if minf(r.size.x, r.size.y) >= 6.0 else DOT
	fill_round(ci, r, Color(INK, 0.95), Color(INK, 0.95), cut)
	fill_round(ci, r.grow(-DOT), c.lightened(0.25), c.darkened(0.2), cut)
	ci.draw_rect(Rect2(r.position.x + 1.5 * cut, r.position.y + cut, maxf(r.size.x - 3.0 * cut, DOT), DOT), Color(1, 1, 1, 0.45))


## A label sized to its text now (the fine font only measures once in the tree otherwise).
static func text_width(text: String, is_bold := false, size := FONT_SIZE) -> float:
	return (bold() if is_bold else font()).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


# Controls -----------------------------------------------------------------------------------------------------------

## The shared framed panel as a container: lay children out inside it as with any PanelContainer.
class Plate extends PanelContainer:
	var accent := HD2DUI.GOLD:
		set(v):
			accent = v
			queue_redraw()
	var alpha := 1.0:
		set(v):
			alpha = v
			queue_redraw()
	var studs := true
	var top := HD2DUI.PANEL_TOP
	var bot := HD2DUI.PANEL_BOT

	func _init(p_accent := HD2DUI.GOLD, pad := 4.0, p_studs := true) -> void:
		accent = p_accent
		studs = p_studs
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = pad + 1.0
		sb.content_margin_right = pad + 1.0
		sb.content_margin_top = pad
		sb.content_margin_bottom = pad
		add_theme_stylebox_override(&"panel", sb)

	func _draw() -> void:
		HD2DUI.frame(self, Rect2(Vector2.ZERO, size), accent, alpha, studs, top, bot)


## An inset well as a container (portrait frames): children sit inside a dark recess with a hairline in `edge`.
class Well extends PanelContainer:
	var edge := Color(HD2DUI.GOLD, 0.35):
		set(v):
			edge = v
			queue_redraw()
	var lit := false:  ## a framed gold well (the unit whose turn it is, the selected row, a filled chain link)
		set(v):
			lit = v
			queue_redraw()

	func _init(p_edge := Color(HD2DUI.GOLD, 0.35), pad := 1.0) -> void:
		edge = p_edge
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxEmpty.new()
		sb.set_content_margin_all(pad)
		add_theme_stylebox_override(&"panel", sb)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if lit:
			HD2DUI.fill_round(self, r, Color(HD2DUI.INK, 0.95), Color(HD2DUI.INK, 0.95), 1.0)
			HD2DUI.fill_round(self, r.grow(-HD2DUI.DOT), HD2DUI.GOLD.darkened(0.45), HD2DUI.WELL, 1.0)
			HD2DUI.hairline(self, r.grow(-1.0), HD2DUI.GOLD_HI)
		else:
			HD2DUI.well(self, r, edge)


## A gauge as a Control: set `ratio` (and `hi` / `lo`) and it redraws.
class Gauge extends Control:
	var ratio := 1.0:
		set(v):
			ratio = v
			queue_redraw()
	var hi := HD2DUI.HP_HI
	var lo := HD2DUI.HP_LO

	func _init(w := 60.0, h := 4.0) -> void:
		custom_minimum_size = Vector2(w, h + 2.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_colors(p_hi: Color, p_lo: Color) -> void:
		hi = p_hi
		lo = p_lo
		queue_redraw()

	func _draw() -> void:
		HD2DUI.bar(self, Rect2(Vector2(1, 1), size - Vector2(2, 2)), ratio, hi, lo)


## The three Chain links as a row of wells joined by small arrows; fill them with set_chain_row. Shared by the
## battle HUDs so a chain reads the same in the dojo and in the action fights.
static func chain_row(chip_w := 34.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		if i > 0:
			var arrow := label(">", GOLD_DIM, true)
			arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(arrow)
		var w := Well.new(Color(GOLD, 0.4), 1.5)
		w.name = "Link%d" % i
		var l := label("", MUTED)
		l.custom_minimum_size = Vector2(chip_w, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w.add_child(l)
		row.add_child(w)
	return row


## Show up to three chained move names in a chain_row: filled links light gold with the name in bold cream.
static func set_chain_row(row: HBoxContainer, links: Array) -> void:
	for i in 3:
		var w: Well = row.get_node("Link%d" % i)
		var on := i < links.size() and String(links[i]) != ""
		if w.lit != on:
			w.lit = on
		var l: Label = w.get_child(0)
		var t := String(links[i]) if on else ""
		if l.text != t:
			l.text = t
			l.add_theme_color_override(&"font_color", CREAM if on else MUTED)
			l.add_theme_font_override(&"font", bold() if on else font())


## A command in a menu (skills, End, Divinity): a framed plate that lights gold when selected, glows on hover and
## dims when it cannot be used. Content goes in child labels, so the Button itself draws no text or style.
class Command extends Button:
	var accent := HD2DUI.GOLD
	var selected := false:
		set(v):
			selected = v
			queue_redraw()

	func _init(p_accent := HD2DUI.GOLD) -> void:
		accent = p_accent
		focus_mode = Control.FOCUS_NONE
		var e := StyleBoxEmpty.new()
		for st: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus", &"hover_pressed"]:
			add_theme_stylebox_override(st, e)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if disabled:
			HD2DUI.frame(self, r, Color(HD2DUI.MUTED, 0.6), 0.75, false, HD2DUI.PANEL_BOT, HD2DUI.INK)
		elif selected or button_pressed:
			HD2DUI.frame(self, r, HD2DUI.GOLD_HI, 1.0, true, HD2DUI.GOLD.darkened(0.35), HD2DUI.PANEL_BOT)
		else:
			HD2DUI.frame(self, r, accent.lightened(0.25) if is_hovered() else accent, 1.0, false)
		if selected:  # a small gold cursor at the left edge, Final Fantasy menu style
			var cy := roundf(size.y / 2.0)
			for i in 3:
				draw_rect(Rect2(-2.0 + i * HD2DUI.DOT, cy - 1.5 + i * HD2DUI.DOT, HD2DUI.DOT, 3.0 - i * 1.0), HD2DUI.GOLD_HI)


# Icons --------------------------------------------------------------------------------------------------------------

## Pixel maps, one char per 960x540 pixel. Draw them at half size (DOT per pixel) to sit on the fine grid.
const MAPS := {
	"sun": [
		"....#....",
		".#..#..#.",
		"..#####..",
		"..#ooo#..",
		"####o####",
		"..#ooo#..",
		"..#####..",
		".#..#..#.",
		"....#....",
	],
	"dusk": [
		".........",
		"....#....",
		".#.....#.",
		"...###...",
		"..#ooo#..",
		"#.#ooo#.#",
		"#########",
		".........",
		"..-----..",
	],
	"moon": [
		"...###...",
		"..##.....",
		".##......",
		".##......",
		".##......",
		".##......",
		"..##.....",
		"...####..",
		".........",
	],
	"pin": [
		"..###..",
		".#ooo#.",
		"#oo#oo#",
		"#ooooo#",
		".#ooo#.",
		"..#o#..",
		"...#...",
	],
	"play": [
		"#....",
		"##...",
		"###..",
		"####.",
		"###..",
		"##...",
		"#....",
	],
	"seal": [  # Light Contract: two linked rings
		"..###......",
		".#...#.###.",
		"#.....#...#",
		"#....#.#..#",
		"#...#...#.#",
		".#..#...#.#",
		"..#.#..#..#",
		"...#.##...#",
		"....#....#.",
		".....####..",
	],
	"star": [
		".....#.....",
		".....#.....",
		"....###....",
		"....#o#....",
		"####ooo####",
		".##ooooo##.",
		"..##ooo##..",
		"..#o###o#..",
		".##.....##.",
		".#.......#.",
	],
	"cross": [
		"##.....##",
		"###...###",
		".###.###.",
		"..#####..",
		"...###...",
		"..#####..",
		".###.###.",
		"###...###",
		"##.....##",
	],
	"leaf": [
		"......####",
		"....##oo#.",
		"...#ooo#..",
		"..#oo#o#..",
		".#oo#oo#..",
		".#o#oo#...",
		".##ooo#...",
		".#####....",
		"#.........",
	],
	"check": [
		"........##",
		".......###",
		"......###.",
		"##...###..",
		"###.###...",
		".#####....",
		"..###.....",
	],
}


## An icon texture: '#' = colour, 'o' = colour lifted toward cream, '-' = colour at half alpha.
static func icon(name: String, color := GOLD) -> Texture2D:
	var key := "%s:%s" % [name, color.to_html()]
	if not _icons.has(key):
		var rows: Array = MAPS[name]
		var w := 0
		for r: String in rows:
			w = maxi(w, r.length())
		var img := Image.create(w, rows.size(), false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for y in rows.size():
			var row: String = rows[y]
			for x in row.length():
				match row[x]:
					"#":
						img.set_pixel(x, y, color)
					"o":
						img.set_pixel(x, y, color.lerp(CREAM, 0.55))
					"-":
						img.set_pixel(x, y, Color(color, 0.5))
		_icons[key] = ImageTexture.create_from_image(img)
	return _icons[key]


## A TextureRect for an icon. `px` = UI units per map pixel: DOT for the fine 960x540 grid, 1.0 for the chunkier
## 480x270 grid the world's sprites sit on.
static func icon_rect(name: String, color := GOLD, px := DOT) -> TextureRect:
	var t := TextureRect.new()
	t.texture = icon(name, color)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.custom_minimum_size = t.texture.get_size() * px
	t.size = t.custom_minimum_size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


# Emote bubbles ------------------------------------------------------------------------------------------------------

## Emote glyphs (drawn inside a small navy speech bubble with a gold rim). Art is at twice the sprite pixel density.
const GLYPHS := {
	"!": [
		".###.",
		"#####",
		"#####",
		"#####",
		".###.",
		".###.",
		".###.",
		"..#..",
		".....",
		".###.",
		"#####",
		".###.",
	],
	"?": [
		"..####..",
		".######.",
		"###..###",
		"##....##",
		".....###",
		"....###.",
		"...###..",
		"...##...",
		"...##...",
		"........",
		"...##...",
		"...##...",
	],
	"<3": [
		".###...###.",
		"#####.#####",
		"###########",
		"###########",
		"###########",
		".#########.",
		"..#######..",
		"...#####...",
		"....###....",
		".....#.....",
	],
	"z": [
		"...#######",
		"......###.",
		".....###..",
		"...#######",
		"..........",
		"#####.....",
		"...#......",
		".##.......",
		"#####.....",
	],
	"~": [
		"....#####",
		"....#####",
		"....#...#",
		"....#...#",
		"....#...#",
		"..###.###",
		".####.###",
		".###..##.",
	],
}


static func has_glyph(s: String) -> bool:
	return GLYPHS.has(s)


## A speech-bubble emote texture: ink halo, gold rim, navy body lit from the top, a tail to the lower left, and the
## glyph in `color` with a bright top row and a deeper bottom row.
static func bubble(s: String, color: Color) -> Texture2D:
	var key := "bubble:%s:%s" % [s, color.to_html()]
	if _icons.has(key):
		return _icons[key]
	var g: Array = GLYPHS[s]
	var gw := 0
	for r: String in g:
		gw = maxi(gw, r.length())
	var gh := g.size()
	var bw := maxi(gw + 8, 15)  # body incl. rim, before the halo
	var bh := gh + 8
	var tail := 4
	var w := bw + 2
	var h := bh + tail + 2
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var mask := {}  # body + tail cells
	var rad := 4.0
	for y in bh:
		for x in bw:
			var cx := clampf(float(x), rad, bw - 1 - rad)
			var cy := clampf(float(y), rad, bh - 1 - rad)
			if Vector2(x, y).distance_to(Vector2(cx, cy)) <= rad + 0.35:
				mask[Vector2i(x + 1, y + 1)] = true
	var tx := 4
	for i in tail:  # a tail stepping down and left from the body's lower edge
		for j in maxi(4 - i, 1):
			mask[Vector2i(tx + 1 + j - i / 2, bh + 1 + i - 1)] = true
	var nb := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var rim := {}
	for c: Vector2i in mask:
		for d: Vector2i in nb:
			if not mask.has(c + d):
				rim[c] = true
	for y in h:
		for x in w:
			var c := Vector2i(x, y)
			if mask.has(c):
				if rim.has(c):
					img.set_pixel(x, y, GOLD if y < h / 2 + 1 else GOLD_DIM)
				else:
					var t := clampf(float(y - 1) / float(bh), 0.0, 1.0)
					var body := PANEL_TOP.lightened(0.1).lerp(PANEL_BOT, t)
					if mask.has(c + Vector2i(0, -1)) and rim.has(c + Vector2i(0, -1)) and y < h / 2:
						body = body.lerp(Color.WHITE, 0.12)  # a lit lip under the top rim
					img.set_pixel(x, y, body)
			else:
				for d: Vector2i in nb:  # one-pixel ink halo so the bubble reads on any ground
					if mask.has(c + d):
						img.set_pixel(x, y, Color(INK, 0.9))
						break
	var ox := 1 + (bw - gw) / 2
	var oy := 1 + (bh - gh) / 2
	for y in gh:
		var row: String = g[y]
		for x in row.length():
			if row[x] == "#":
				var col := color
				if y == 0 or (y > 0 and String(g[y - 1]).length() > x and String(g[y - 1])[x] != "#"):
					col = color.lerp(Color.WHITE, 0.45)
				elif y == gh - 1 or (y + 1 < gh and (String(g[y + 1]).length() <= x or String(g[y + 1])[x] != "#")):
					col = color.darkened(0.25)
				img.set_pixel(ox + x, oy + y, col)
	_icons[key] = ImageTexture.create_from_image(img)
	return _icons[key]
