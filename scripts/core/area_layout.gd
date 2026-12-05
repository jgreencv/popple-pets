class_name AreaLayout
extends RefCounted
## v0.6 environment: an area's terrain as a cell grid (pure, no nodes).
## Built from `layout.fill` + `layout.ops` (rect / line / ellipse, later ops overwrite) in data/world/areas/<id>.json.
## Cells are 32 world units, origin top-left. A placement point [x, y] means the centre of cell (x, y); halves land
## on cell edges (so a prop at [12, 19.5] stands on the bottom edge of row 19).
## Terrain codes (PLAN 3.1): g s d b f r land, ~ water, = v bridge (walk over water), c cliff, x void (both solid).

const TILE := 32
const LAND := "gsdbfr"
const WATER := "~"
const BRIDGE := "=v"
const SOLID := "cx"
const CODES := "gsdbfr~=vcx"

var w := 0
var h := 0
var grid := PackedByteArray()  ## one ASCII code per cell, row-major


static func build(area: Dictionary) -> AreaLayout:
	var a := AreaLayout.new()
	var sz: Array = area.get("size", [60, 36])
	var lay: Dictionary = area.get("layout", {}) if area.get("layout") is Dictionary else {}
	a.setup(int(sz[0]), int(sz[1]), String(lay.get("fill", "g")))
	for op in lay.get("ops", []):
		if op is Dictionary:
			a.apply(op)
	return a


## The hand-built Suiren docks (tools/build_world.gd layout()), so the tests can check the Suiren overlay on foot.
## 'd' (the dock front over water) walks as boardwalk.
static func suiren_legacy() -> AreaLayout:
	var a := AreaLayout.new()
	a.setup(60, 36, "g")
	for y in 36:
		for x in 60:
			var c := "g"
			if y >= 2 and y <= 8:
				c = "s"
			elif y >= 9 and y <= 12:
				c = "b"
			elif y >= 13 and y <= 18:
				c = "~"
			elif y >= 19 and y <= 21:
				c = "b"
			elif y >= 22 and y <= 24:
				c = "s"
			if x >= 30 and x <= 32 and y >= 2 and y <= 12:
				c = "~"
			if x >= 30 and x <= 32 and y == 10:
				c = "="
			if (x == 50 or x == 51) and y >= 12 and y <= 18:
				c = "v"
			if x >= 14 and x <= 15 and y >= 25 and y <= 30:
				c = "s"
			if x >= 40 and x <= 45 and y >= 28 and y <= 31:
				c = "~"
			a.grid[y * 60 + x] = c.unicode_at(0)
	return a


func setup(p_w: int, p_h: int, fill: String = "g") -> void:
	w = maxi(1, p_w)
	h = maxi(1, p_h)
	grid = PackedByteArray()
	grid.resize(w * h)
	grid.fill(_code(fill))


static func _code(t: String) -> int:
	return (t if t.length() > 0 and CODES.contains(t.substr(0, 1)) else "g").unicode_at(0)


func apply(op: Dictionary) -> void:
	var t := _code(String(op.get("t", "g")))
	if op.get("rect") is Array:
		var r: Array = op["rect"]
		fill_rect(int(r[0]), int(r[1]), int(r[2]), int(r[3]), t)
	elif op.get("line") is Array:
		var pts: Array = op["line"]
		var width := maxf(1.0, float(op.get("w", 1)))
		for i in range(1, pts.size()):
			stamp_segment(Vector2(float(pts[i - 1][0]), float(pts[i - 1][1])), Vector2(float(pts[i][0]), float(pts[i][1])), width, t)
		if pts.size() == 1:
			stamp_segment(Vector2(float(pts[0][0]), float(pts[0][1])), Vector2(float(pts[0][0]), float(pts[0][1])), width, t)
	elif op.get("ellipse") is Array:
		var e: Array = op["ellipse"]
		fill_ellipse(float(e[0]), float(e[1]), maxf(0.5, float(e[2])), maxf(0.5, float(e[3])), t)


func fill_rect(x: int, y: int, rw: int, rh: int, t: int) -> void:
	for yy in range(maxi(0, y), mini(h, y + rh)):
		for xx in range(maxi(0, x), mini(w, x + rw)):
			grid[yy * w + xx] = t


## Cell centres inside the ellipse (the same rule as tools/world/worldlib.py, so the validator, the previews and the
## game agree on every cell).
func fill_ellipse(cx: float, cy: float, rx: float, ry: float, t: int) -> void:
	for yy in range(maxi(0, int(cy - ry - 1.0)), mini(h, int(cy + ry + 2.0))):
		for xx in range(maxi(0, int(cx - rx - 1.0)), mini(w, int(cx + rx + 2.0))):
			var dx := (xx + 0.5 - cx) / rx
			var dy := (yy + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				grid[yy * w + xx] = t


## A thick segment: every cell whose centre lies within width / 2 of the segment (tools/world/worldlib.py apply_op).
## A diagonal is as wide as a straight run, and a width-1 line on a cell edge paints the two rows beside it.
func stamp_segment(a: Vector2, b: Vector2, width: float, t: int) -> void:
	var r := width / 2.0
	var d := b - a
	var len2 := d.length_squared()
	for yy in range(maxi(0, int(minf(a.y, b.y) - r - 1.0)), mini(h, int(maxf(a.y, b.y) + r + 2.0))):
		for xx in range(maxi(0, int(minf(a.x, b.x) - r - 1.0)), mini(w, int(maxf(a.x, b.x) + r + 2.0))):
			var p := Vector2(xx + 0.5, yy + 0.5)
			var q := a
			if len2 > 0.0:
				q = a + d * clampf((p - a).dot(d) / len2, 0.0, 1.0)
			if p.distance_to(q) <= r + 0.000001:
				grid[yy * w + xx] = t


func inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < w and y < h


## The code at a cell ("" off the map).
func code_at(x: int, y: int) -> String:
	return String.chr(grid[y * w + x]) if inside(x, y) else ""


## land / water / bridge / none, the same words world.terrain_at() uses.
static func kind_of(code: String) -> String:
	if code == "":
		return "none"
	if LAND.contains(code):
		return "land"
	if code == WATER:
		return "water"
	if BRIDGE.contains(code):
		return "bridge"
	return "none"


func kind_at(x: int, y: int) -> String:
	return kind_of(code_at(x, y))


func walkable(x: int, y: int) -> bool:
	var k := kind_at(x, y)
	return k == "land" or k == "bridge"


func swimmable(x: int, y: int) -> bool:
	var k := kind_at(x, y)
	return k == "water" or k == "bridge"


## The cell a placement point [x, y] (cell units, halves allowed) falls in.
static func cell_of(p: Variant) -> Vector2i:
	if p is Array and (p as Array).size() >= 2:
		return Vector2i(int(floor(float(p[0]) + 0.5)), int(floor(float(p[1]) + 0.5)))
	if p is Vector2:
		return Vector2i(int(floor((p as Vector2).x + 0.5)), int(floor((p as Vector2).y + 0.5)))
	return Vector2i(-1, -1)


## A placement point [x, y] in world units (the cell centre for whole numbers).
static func to_px(p: Variant) -> Vector2:
	if p is Array and (p as Array).size() >= 2:
		return Vector2((float(p[0]) + 0.5) * TILE, (float(p[1]) + 0.5) * TILE)
	return Vector2.ZERO


## A rect [x, y, w, h] in cells to world units (cell edges).
static func rect_px(r: Variant) -> Rect2:
	if r is Array and (r as Array).size() >= 4:
		return Rect2(float(r[0]) * TILE, float(r[1]) * TILE, float(r[2]) * TILE, float(r[3]) * TILE)
	return Rect2()


## Walk flood fill (4-neighbour, bridges count). Returns one byte per cell, 1 = reachable from `start`.
func flood(start: Vector2i, swim := false) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(w * h)
	if not (swimmable(start.x, start.y) if swim else walkable(start.x, start.y)):
		return out
	var stack: Array[Vector2i] = [start]
	out[start.y * w + start.x] = 1
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if not inside(n.x, n.y) or out[n.y * w + n.x]:
				continue
			if swim and not swimmable(n.x, n.y):
				continue
			if not swim and not walkable(n.x, n.y):
				continue
			out[n.y * w + n.x] = 1
			stack.append(n)
	return out


func reached(fl: PackedByteArray, c: Vector2i) -> bool:
	return inside(c.x, c.y) and fl[c.y * w + c.x] == 1


## Walkable cells as bytes (for Exploration.setup).
func walk_bytes() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(w * h)
	for i in grid.size():
		var k := kind_of(String.chr(grid[i]))
		out[i] = 1 if k == "land" or k == "bridge" else 0
	return out


func count(code: String) -> int:
	var n := 0
	var b := code.unicode_at(0)
	for v in grid:
		n += 1 if v == b else 0
	return n
