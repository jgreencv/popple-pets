class_name BattleBoard
extends Node2D
## v0.6 dojo board: the tactics map drawn as a tilted, layered diorama (DOJO-COMBAT-v0.6.md 2.5).
## Oblique view: each row is shifted right as it goes back (SKEW), so the top, the front face and the left face
## of every raised cell show (cliff faces per level). Each height level lifts the top by LIFT px.
##
## Draw layers (kept apart so the lighting farm can light or replace them one by one):
##   plinth   z = Z0 - 5            the slab under the board and its shadow
##   ground   z = Z0 + row * 10     per row: cell tops, cliff faces, terrain decals, tall props (walls, pillars, rods)
##   marks    z = Z0 + row * 10 + 1 per row: move range, targets, hatching, path, warnings, glyphs, cursor
##   units    z = Z0 + row * 10 + 5 (set by the battle via unit_z): so a raised cell in front hides what is behind it
## Picking: the lifted top face (and the cell's own front face) of the front rows first, then tap snapping.

const Z0 := 100
const SKEW := 5.0
const LIFT := 7.0
const BASE_LEVEL := -1.7  ## the slab under level 0

var map: TacticsMap
var cw := 32.0
var ch := 15.0
var origin := Vector2.ZERO
var tint := Color("ff9a5a")
var t := 0.0

# marks, set by the battle
var move_cells: Array[Vector2i] = []
var target_cells: Array[Vector2i] = []
var target_color := Color(1.0, 0.45, 0.4)
var sight_cells: Array[Vector2i] = []  ## in range, out of sight: hatched
var path: Array[Vector2i] = []
var cursor := Vector2i(-1, -1)
var show_cursor := false
var current_cell := Vector2i(-1, -1)
var warn_cells: Array[Vector2i] = []  ## a timed hazard fires next round
var glyphs: Dictionary = {}  ## cell -> {kind, turns, team}
var occupied: Dictionary = {}  ## cell -> team (for target fill)
var lock_cell := Vector2i(-1, -1)  ## tackled: the unit cannot pay to leave

var _plinth: Node2D
var _ground: Array[Node2D] = []
var _marks: Array[Node2D] = []

const TERRAIN_TOP := {
	".": Color("d9c7a6"), "#": Color("6a5a6e"), "_": Color("1d2a4a"), "e": Color("b9846a"), "V": Color("6e5a58"),
	"L": Color("ff6a2a"), "i": Color("cfeefc"), "P": Color("bfe8ff"), "s": Color("f4f6fb"), "c": Color("c98a4a"),
	"R": Color("6a6070"), "u": Color("c4784e"), "t": Color("7ea860"), "m": Color("8fd18a"), "S": Color("a89a88"),
}


func setup(p_map: TacticsMap, center: Vector2, p_tint: Color) -> void:
	map = p_map
	tint = p_tint
	cw = 40.0 if map.size.x <= 8 else 32.0
	ch = 17.0 if map.size.y <= 4 else 15.0
	var w := map.size.x * cw + map.size.y * SKEW
	var h := map.size.y * ch
	origin = (center - Vector2(w, h) / 2.0).round()
	for n in _ground + _marks:
		n.queue_free()
	_ground.clear()
	_marks.clear()
	if _plinth:
		_plinth.queue_free()
	_plinth = Node2D.new()
	_plinth.z_index = Z0 - 5
	_plinth.draw.connect(_draw_plinth)
	add_child(_plinth)
	for y in map.size.y:
		var g := Node2D.new()
		g.z_index = Z0 + y * 10
		g.draw.connect(_draw_ground_row.bind(g, y))
		add_child(g)
		_ground.append(g)
		var m := Node2D.new()
		m.z_index = Z0 + y * 10 + 1
		m.draw.connect(_draw_marks_row.bind(m, y))
		add_child(m)
		_marks.append(m)


func row_node(y: int) -> Node2D:
	return _ground[y]


## The marks layer of every row (the battle makes them unlit: Lighting.make_unlit).
func mark_nodes() -> Array[Node2D]:
	return _marks


func unit_z(c: Vector2i) -> int:
	return Z0 + clampi(c.y, 0, map.size.y - 1) * 10 + 5


## Total board width incl. the skew (for the portrait zoom).
func board_size() -> Vector2:
	return Vector2(map.size.x * cw + map.size.y * SKEW, map.size.y * ch + 3 * LIFT + 12)


func center() -> Vector2:
	return origin + Vector2(map.size.x * cw + map.size.y * SKEW, map.size.y * ch) / 2.0


## A grid-line point (x, y in cells, may be fractional) at height level h, in board-local coordinates.
func corner(x: float, y: float, h: float) -> Vector2:
	return origin + Vector2(x * cw + (map.size.y - y) * SKEW, y * ch - h * LIFT)


## Where a unit's feet stand on cell c (on its lifted top face).
func cell_pos(c: Vector2i) -> Vector2:
	return corner(c.x + 0.5, c.y + 0.62, map.height(c))


func top_poly(c: Vector2i, h: float = -99.0) -> PackedVector2Array:
	var hh := float(map.height(c)) if h < -90.0 else h
	return PackedVector2Array([corner(c.x, c.y, hh), corner(c.x + 1, c.y, hh), corner(c.x + 1, c.y + 1, hh), corner(c.x, c.y + 1, hh)])


func _visual_h(c: Vector2i) -> float:
	match map.terrain(c):
		"_":
			return map.height(c) - 0.9
		"L":
			return map.height(c) - 0.4
	return map.height(c)


## The cell under a board-local point: tops (and own front faces) of the front rows first. (-1, -1) if none.
func pick(p: Vector2) -> Vector2i:
	for y in range(map.size.y - 1, -1, -1):
		for x in range(map.size.x - 1, -1, -1):
			var c := Vector2i(x, y)
			if Geometry2D.is_point_in_polygon(p, top_poly(c)):
				return c
			var h := float(map.height(c))
			if h > 0.0:
				var face := PackedVector2Array([corner(x, y + 1, h), corner(x + 1, y + 1, h), corner(x + 1, y + 1, 0), corner(x, y + 1, 0)])
				if Geometry2D.is_point_in_polygon(p, face):
					return c
	return Vector2i(-1, -1)


## Tap snapping: the lit cell whose top centre is within `radius` of p, when exactly one is.
func snap(p: Vector2, lit: Array, radius: float) -> Vector2i:
	var found := Vector2i(-1, -1)
	var n := 0
	for c in lit:
		var ctr := corner(c.x + 0.5, c.y + 0.5, map.height(c))
		if ctr.distance_to(p) <= radius + ch * 0.5:
			found = c
			n += 1
	return found if n == 1 else Vector2i(-1, -1)


func redraw_ground() -> void:
	_plinth.queue_redraw()
	for g in _ground:
		g.queue_redraw()


func redraw_marks() -> void:
	for m in _marks:
		m.queue_redraw()


func _process(delta: float) -> void:
	t += delta
	redraw_marks()
	if Engine.get_process_frames() % 4 == 0:
		redraw_ground()  # embers, lava and vents flicker


# ---------- ground layer ----------

func _shade(col: Color, k: float) -> Color:
	return col.darkened(k) if k > 0.0 else col.lightened(-k)


func _top_color(c: Vector2i) -> Color:
	var code := map.terrain(c)
	var col: Color = TERRAIN_TOP.get(code, TERRAIN_TOP["."])
	if code == "." or code == "S":
		col = col.lerp(tint, 0.12)
	# checker and height: higher tops are a little lighter (reads as nearer the light)
	if (c.x + c.y) % 2 == 0:
		col = col.darkened(0.05)
	col = col.lightened(0.05 * map.height(c))
	return col


func _draw_plinth() -> void:
	var g := _plinth
	var sz := map.size
	var bl := corner(0, sz.y, BASE_LEVEL)
	var br := corner(sz.x, sz.y, BASE_LEVEL)
	# soft shadow under the slab
	g.draw_set_transform((bl + br) / 2.0 + Vector2(0, 8), 0.0, Vector2(1.0, 0.18))
	for k in 4:
		g.draw_circle(Vector2.ZERO, (br.x - bl.x) * (0.62 - k * 0.05), Color(0.05, 0.03, 0.1, 0.10))
	g.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ground_row(g: Node2D, y: int) -> void:
	for x in map.size.x:
		_draw_cell(g, Vector2i(x, y))


func _draw_cell(g: Node2D, c: Vector2i) -> void:
	var code := map.terrain(c)
	var h := _visual_h(c)
	var x := c.x
	var y := c.y
	var top_col := _top_color(c)
	var side_col := Color("4a3a4e").lerp(top_col, 0.42).darkened(0.12)
	# left face: down to the left neighbour's level (or the slab at the board edge)
	var hl := BASE_LEVEL if x == 0 else _visual_h(c + Vector2i.LEFT)
	if hl < h:
		var lf := PackedVector2Array([corner(x, y, h), corner(x, y + 1, h), corner(x, y + 1, hl), corner(x, y, hl)])
		g.draw_colored_polygon(lf, _shade(side_col, 0.3))
		_strata(g, Vector2(x, y), Vector2(x, y + 1), hl, h, _shade(side_col, 0.45))
	# front face: down to the front neighbour's level (or the slab)
	var hf := BASE_LEVEL if y == map.size.y - 1 else _visual_h(c + Vector2i.DOWN)
	if hf < h:
		var ff := PackedVector2Array([corner(x, y + 1, h), corner(x + 1, y + 1, h), corner(x + 1, y + 1, hf), corner(x, y + 1, hf)])
		g.draw_colored_polygon(ff, side_col)
		_strata(g, Vector2(x, y + 1), Vector2(x + 1, y + 1), hf, h, _shade(side_col, 0.14))
		g.draw_line(corner(x, y + 1, h), corner(x + 1, y + 1, h), top_col.lightened(0.25), 1.0)
	# top
	var top := top_poly(c, h)
	g.draw_colored_polygon(top, top_col)
	g.draw_polyline(PackedVector2Array([top[0], top[1], top[2], top[3], top[0]]), Color(top_col.darkened(0.28), 0.55), 1.0)
	_decal(g, c, code, h)


## Thin horizontal lines on a cliff face, one per level (reads as stacked stone).
func _strata(g: Node2D, a: Vector2, b: Vector2, h0: float, h1: float, col: Color) -> void:
	var lv := ceilf(h0 + 0.01)
	while lv < h1 - 0.01:
		g.draw_line(corner(a.x, a.y, lv), corner(b.x, b.y, lv), col, 1.0)
		lv += 1.0


func _decal(g: Node2D, c: Vector2i, code: String, h: float) -> void:
	var ctr := corner(c.x + 0.5, c.y + 0.5, h)
	var flick := 0.75 + 0.25 * sin(t * 9.0 + c.x * 1.7 + c.y * 2.3)
	match code:
		"e":
			for k in 4:
				var p := ctr + Vector2(((k * 7 + c.x * 3) % 13) - 6, ((k * 5 + c.y * 3) % 7) - 3)
				g.draw_rect(Rect2(p, Vector2(2, 1)), Color(1.0, 0.55 + 0.3 * flick, 0.2, 0.9))
			g.draw_circle(ctr, cw * 0.28, Color(1.0, 0.45, 0.1, 0.12 * flick))
		"V":
			g.draw_set_transform(ctr, 0.0, Vector2(1.0, ch / cw))
			g.draw_circle(Vector2.ZERO, cw * 0.3, Color("2a1e22"))
			g.draw_arc(Vector2.ZERO, cw * 0.3, 0.0, TAU, 16, Color("8a6a5a"), 1.5)
			for k in 3:
				g.draw_line(Vector2(-cw * 0.2, (k - 1) * 4), Vector2(cw * 0.2, (k - 1) * 4), Color("4a3a3a"), 1.0)
			g.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"L":
			for k in 3:
				var yy := ctr.y - ch * 0.3 + k * ch * 0.3
				g.draw_line(Vector2(ctr.x - cw * 0.35, yy), Vector2(ctr.x + cw * 0.35, yy + sin(t * 3.0 + k) * 1.5), Color(1.0, 0.9, 0.4, 0.8 * flick), 1.0)
		"_":
			for k in 2:
				var yy := ctr.y - 2 + k * 4
				g.draw_line(Vector2(ctr.x - cw * 0.3 + sin(t * 2.0 + k) * 2, yy), Vector2(ctr.x + cw * 0.1 + sin(t * 2.0 + k) * 2, yy), Color(0.5, 0.7, 1.0, 0.35), 1.0)
		"i":
			g.draw_line(ctr + Vector2(-cw * 0.3, ch * 0.2), ctr + Vector2(-cw * 0.05, -ch * 0.25), Color(1, 1, 1, 0.8), 1.0)
			g.draw_line(ctr + Vector2(cw * 0.0, ch * 0.25), ctr + Vector2(cw * 0.2, -ch * 0.1), Color(1, 1, 1, 0.6), 1.0)
		"s":
			for k in 3:
				g.draw_circle(ctr + Vector2((k - 1) * cw * 0.25, ((k * 3) % 3) - 1), 2.5, Color(1, 1, 1, 0.9))
		"c":
			g.draw_rect(Rect2(ctr - Vector2(cw * 0.3, ch * 0.28), Vector2(cw * 0.6, ch * 0.56)), Color("e8b060"), false, 1.0)
			g.draw_line(ctr - Vector2(cw * 0.3, 0), ctr + Vector2(cw * 0.3, 0), Color("8a5a2a"), 1.0)
		"u":
			for k in 3:
				g.draw_line(ctr + Vector2(-cw * 0.3, (k - 1) * 3), ctr + Vector2(cw * 0.3, (k - 1) * 3), Color("9a5a3a"), 1.0)
		"t":
			for k in 4:
				var p := ctr + Vector2((k - 1.5) * cw * 0.2, (k % 2) * 3 - 1)
				g.draw_colored_polygon(PackedVector2Array([p + Vector2(-2, 2), p + Vector2(0, -4), p + Vector2(2, 2)]), Color("3e6a2a"))
		"m":
			for k in 5:
				g.draw_circle(ctr + Vector2(((k * 9) % 15) - 7, ((k * 4) % 7) - 3), 1.2, Color("d8ffb0"))
		"S":
			g.draw_arc(ctr, 4.0, 0.0, TAU, 12, Color("5a6a3a"), 1.0)
			g.draw_line(ctr + Vector2(-4, 0), ctr + Vector2(4, 0), Color("5a6a3a"), 1.0)
		"#":
			_column(g, c, h, 2.0, Color("7a6a7e"), Color("4a3e52"))
		"P":
			_column(g, c, h, 2.2, Color(0.8, 0.94, 1.0, 0.95), Color(0.45, 0.7, 0.9, 0.95))
		"R":
			var base := ctr
			var top := base + Vector2(0, -LIFT * 4.0)
			g.draw_line(base, top, Color("3a3444"), 3.0)
			g.draw_line(base + Vector2(-1, 0), top + Vector2(-1, 0), Color("6a6070"), 1.0)
			g.draw_circle(top, 3.0, Color(1.0, 0.9, 0.3, 0.9))
			g.draw_circle(top, 6.0, Color(1.0, 0.9, 0.3, 0.15 * flick))


## A tall prop standing on the cell (wall block, ice pillar).
func _column(g: Node2D, c: Vector2i, h: float, tall: float, top_col: Color, side_col: Color) -> void:
	var x := c.x
	var y := c.y
	var inset := 0.12
	var a := Vector2(x + inset, y + inset)
	var b := Vector2(x + 1 - inset, y + 1 - inset)
	var ht := h + tall
	var ff := PackedVector2Array([corner(a.x, b.y, ht), corner(b.x, b.y, ht), corner(b.x, b.y, h), corner(a.x, b.y, h)])
	var lf := PackedVector2Array([corner(a.x, a.y, ht), corner(a.x, b.y, ht), corner(a.x, b.y, h), corner(a.x, a.y, h)])
	var tp := PackedVector2Array([corner(a.x, a.y, ht), corner(b.x, a.y, ht), corner(b.x, b.y, ht), corner(a.x, b.y, ht)])
	g.draw_colored_polygon(lf, side_col.darkened(0.2))
	g.draw_colored_polygon(ff, side_col)
	g.draw_colored_polygon(tp, top_col)
	g.draw_line(corner(a.x, b.y, ht), corner(b.x, b.y, ht), top_col.lightened(0.3), 1.0)


# ---------- marks layer ----------

func _draw_marks_row(m: Node2D, y: int) -> void:
	var pulse := 0.8 + 0.2 * sin(t * 5.0)
	for x in map.size.x:
		var c := Vector2i(x, y)
		var top := top_poly(c, _visual_h(c))
		if glyphs.has(c):
			_draw_glyph(m, c, glyphs[c])
		if warn_cells.has(c):
			var a := 0.25 + 0.25 * sin(t * 8.0)
			m.draw_colored_polygon(top, Color(1.0, 0.4, 0.2, a))
		if current_cell == c:
			m.draw_colored_polygon(top, Color(1.0, 0.85, 0.45, 0.22))
			_outline(m, top, Color(1.0, 0.85, 0.45, 0.85))
		if move_cells.has(c):
			m.draw_colored_polygon(_inset(top, 1.0), Color(0.25, 0.55, 1.0, 0.40 * pulse))
			_outline(m, _inset(top, 1.0), Color(0.15, 0.35, 0.9, 0.9))
			if "eVt".contains(map.terrain(c)) or glyphs.has(c):
				_warn_mark(m, corner(c.x + 0.8, c.y + 0.3, _visual_h(c)))
		if sight_cells.has(c):
			_hatch(m, top, Color(1.0, 0.55, 0.45, 0.45))
		if target_cells.has(c):
			var has := occupied.has(c) or map.terrain(c) == "P"
			m.draw_colored_polygon(_inset(top, 1.0), Color(target_color, (0.55 if has else 0.22) * pulse))
			_outline(m, _inset(top, 1.0), Color(target_color.darkened(0.3), 0.95 if has else 0.5))
		if path.has(c):
			var ctr := corner(c.x + 0.5, c.y + 0.5, _visual_h(c))
			m.draw_circle(ctr, 2.5, Color("fff3c8"))
			m.draw_circle(ctr, 1.2, Color("3a5aff"))
		if lock_cell == c:
			var lp := corner(c.x + 0.5, c.y + 0.5, _visual_h(c)) + Vector2(cw * 0.32, -2)
			m.draw_arc(lp + Vector2(0, -3), 2.5, PI, TAU, 8, Color("ffe2a8"), 1.0)
			m.draw_rect(Rect2(lp + Vector2(-3, -2), Vector2(6, 5)), Color("ffe2a8"))
			m.draw_rect(Rect2(lp + Vector2(-0.5, -1), Vector2(1, 2)), Color("1a1220"))
		if show_cursor and cursor == c:
			_outline(m, top, Color("ffe9b0"), 1.0)
			_outline(m, _inset(top, -1.0), Color(0.1, 0.07, 0.13, 0.8), 1.0)


func _outline(m: Node2D, poly: PackedVector2Array, col: Color, w := 1.0) -> void:
	m.draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), col, w)


func _inset(poly: PackedVector2Array, d: float) -> PackedVector2Array:
	var c := (poly[0] + poly[2]) / 2.0
	var out := PackedVector2Array()
	for p in poly:
		out.append(p + (c - p).normalized() * d * 1.4)
	return out


func _hatch(m: Node2D, top: PackedVector2Array, col: Color) -> void:
	var minx := top[3].x
	var maxx := top[1].x
	var y0 := top[0].y
	var y1 := top[2].y
	var x := minx - (y1 - y0)
	while x < maxx:
		var a := Vector2(x, y1)
		var b := Vector2(x + (y1 - y0), y0)
		var seg := Geometry2D.clip_polyline_with_polygon(PackedVector2Array([a, b]), top)
		for s in seg:
			m.draw_polyline(s, col, 1.0)
		x += 5.0
	_outline(m, top, Color(col, 0.6))


func _warn_mark(m: Node2D, p: Vector2) -> void:
	m.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -4), p + Vector2(3.5, 2), p + Vector2(-3.5, 2)]), Color("ffd27a"))
	m.draw_line(p + Vector2(0, -2), p + Vector2(0, 0), Color("1a1220"), 1.0)


const GLYPH_COLORS := {"ember": Color("ff8a3a"), "rime": Color("bfe8ff"), "spark": Color("ffe36a"), "bramble": Color("8fd18a"), "rain": Color("8ad4ff")}


func _draw_glyph(m: Node2D, c: Vector2i, gl: Dictionary) -> void:
	var kind := String(gl.get("kind", ""))
	var col: Color = GLYPH_COLORS.get(kind, Color.WHITE)
	var ctr := corner(c.x + 0.5, c.y + 0.5, _visual_h(c))
	var rot := t * (1.5 if kind != "rain" else 0.0)
	m.draw_set_transform(ctr, 0.0, Vector2(1.0, ch / cw))
	m.draw_arc(Vector2.ZERO, cw * 0.36, rot, rot + TAU, 20, Color(col, 0.85), 1.5)
	m.draw_arc(Vector2.ZERO, cw * 0.24, -rot, -rot + TAU * 0.75, 14, Color(col, 0.6), 1.0)
	for k in 4:
		var a := rot + k * TAU / 4.0
		m.draw_circle(Vector2(cos(a), sin(a)) * cw * 0.36, 1.5, col.lightened(0.3))
	m.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if kind == "rain":
		for k in 3:
			var yy := fmod(t * 20.0 + k * 5.0, 12.0)
			m.draw_line(ctr + Vector2((k - 1) * 6, -14 + yy), ctr + Vector2((k - 1) * 6 - 1, -11 + yy), Color(col, 0.7), 1.0)
