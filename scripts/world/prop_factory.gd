class_name PropFactory
extends RefCounted
## v0.6 environment: turns prop kit entries (data/world/prop_kit.json) into sprites.
## `src` {atlas, rect} or {file} uses art; with no src (or a missing file) the `standin` is painted in code into a
## small image at the game's 16 px art scale and drawn 2x, with a dark outline, three tones, a lit side and a soft
## contact shadow, so stand-ins sit beside the Suiren atlas art. Shapes: box house tree rock tower arch wall pile post
## boat deck gate. One texture per kit id per palette (cached).

const OUTLINE := Color("1a1220")
const WINDOW := Color("ffd27a")

var kit: Dictionary
var palette: Dictionary
var _cache: Dictionary = {}  ## kit id -> {tex, offset, scale}


static func make(p_kit: Dictionary, p_palette: Dictionary) -> PropFactory:
	var f := PropFactory.new()
	f.kit = p_kit
	f.palette = p_palette
	return f


func entry(id: String) -> Dictionary:
	return kit.get(id, {"standin": {"shape": "box", "size": [28, 28], "colors": ["#8a6a52", "#5a4032", "#b08a62"]}, "foot": [24, 10]})


## Collider size [w, h] (world units), ZERO when the prop is not solid.
func foot(id: String) -> Vector2:
	var e := entry(id)
	if e.has("solid") and not bool(e["solid"]):
		return Vector2.ZERO
	var f: Variant = e.get("foot", [0, 0])
	return Vector2(float(f[0]), float(f[1])) if f is Array and (f as Array).size() >= 2 else Vector2.ZERO


func light_spec(id: String) -> Dictionary:
	var l: Variant = entry(id).get("light", null)
	return l if l is Dictionary else {}


func is_colossal(id: String) -> bool:
	return String(entry(id).get("class", "")) == "colossal"


## A Sprite2D whose origin is the ground contact point (bottom centre).
func sprite(id: String, flip := false) -> Sprite2D:
	var t := _texture(id)
	var s := Sprite2D.new()
	s.texture = t["tex"]
	s.centered = false
	s.offset = t["offset"]
	s.scale = Vector2(t["scale"], t["scale"])
	s.flip_h = flip
	var slot := String(entry(id).get("tint", ""))
	var slots: Dictionary = palette.get("slots", {}) if palette.get("slots") is Dictionary else {}
	if slot != "" and slots.has(slot):
		s.modulate = Color.WHITE.lerp(TerrainTiles.hex(slots[slot], Color.WHITE), 0.45)
	return s


## Height of the drawn prop in world units (for culling margins and name tags).
func height(id: String) -> float:
	var t := _texture(id)
	return (t["tex"] as Texture2D).get_height() * float(t["scale"])


func _texture(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var e := entry(id)
	var out := {}
	var src: Variant = e.get("src", null)
	if src is Dictionary:
		if src.has("atlas") and src.get("rect") is Array and ResourceLoader.exists(String(src["atlas"])):
			var r: Array = src["rect"]
			var at := AtlasTexture.new()
			at.atlas = load(String(src["atlas"]))
			at.region = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
			out = {"tex": at, "offset": Vector2(-float(r[2]) / 2.0, -float(r[3])), "scale": 1.0}
		elif src.has("file") and ResourceLoader.exists(String(src["file"])):
			var tex: Texture2D = load(String(src["file"]))
			out = {"tex": tex, "offset": Vector2(-tex.get_width() / 2.0, -tex.get_height()), "scale": 1.0}
	if out.is_empty():
		var sd: Dictionary = e.get("standin", {}) if e.get("standin") is Dictionary else {}
		var img := paint(sd, palette)
		out = {"tex": ImageTexture.create_from_image(img), "offset": Vector2(-img.get_width() / 2.0, -(img.get_height() - 2.0)), "scale": 2.0}
	_cache[id] = out
	return out


# ---------- stand-in painter (16 px art scale) ----------

static func _col(cols: Array, i: int, fallback: String) -> Color:
	return TerrainTiles.hex(cols[i] if i < cols.size() else fallback, Color(fallback))


## Paints a stand-in into an image (art pixels; drawn at 2x). Public so tools and tests can preview the kit.
static func paint(sd: Dictionary, pal: Dictionary = {}) -> Image:
	var sz: Array = sd.get("size", [32, 32])
	var w := clampi(int(round(float(sz[0]) / 2.0)), 4, 200)
	var h := clampi(int(round(float(sz[1]) / 2.0)), 4, 200)
	var cols: Array = sd.get("colors", [])
	var slots: Dictionary = pal.get("slots", {}) if pal.get("slots") is Dictionary else {}
	var shape := String(sd.get("shape", "box"))
	var img := Image.create_empty(w + 2, h + 3, false, Image.FORMAT_RGBA8)  # 1 px outline margin, shadow row
	var cv := Canvas.new(img, Vector2i(1, 0))
	match shape:
		"house": _house(cv, w, h, cols, slots)
		"tree": _tree(cv, w, h, cols)
		"rock": _rock(cv, w, h, cols, int(sd.get("seed", w * 7 + h)))
		"tower": _tower(cv, w, h, cols, slots)
		"arch": _arch(cv, w, h, cols)
		"wall": _wall(cv, w, h, cols)
		"pile": _pile(cv, w, h, cols)
		"post": _post(cv, w, h, cols)
		"boat": _boat(cv, w, h, cols)
		"deck": _deck(cv, w, h, cols)
		"gate": _gate(cv, w, h, cols, slots)
		_: _box(cv, w, h, cols)
	_outline(img)
	_shadow_under(img, w, h)
	return img


class Canvas:
	var img: Image
	var o: Vector2i

	func _init(p_img: Image, p_o: Vector2i) -> void:
		img = p_img
		o = p_o

	func px(x: int, y: int, c: Color) -> void:
		var p := Vector2i(x, y) + o
		if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height() - 2:
			if c.a >= 0.999:
				img.set_pixelv(p, c)
			else:
				img.set_pixelv(p, img.get_pixelv(p).blend(c))

	func rect(x: int, y: int, w: int, h: int, c: Color) -> void:
		for yy in range(y, y + h):
			for xx in range(x, x + w):
				px(xx, yy, c)

	func ellipse(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
		for yy in range(int(floor(cy - ry)), int(ceil(cy + ry)) + 1):
			for xx in range(int(floor(cx - rx)), int(ceil(cx + rx)) + 1):
				var dx := (xx + 0.5 - cx) / rx
				var dy := (yy + 0.5 - cy) / ry
				if dx * dx + dy * dy <= 1.0:
					px(xx, yy, c)

	func poly(pts: PackedVector2Array, c: Color) -> void:
		var r := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			r = r.expand(p)
		for yy in range(int(floor(r.position.y)), int(ceil(r.end.y)) + 1):
			for xx in range(int(floor(r.position.x)), int(ceil(r.end.x)) + 1):
				if Geometry2D.is_point_in_polygon(Vector2(xx + 0.5, yy + 0.5), pts):
					px(xx, yy, c)

	func hline(x0: int, x1: int, y: int, c: Color) -> void:
		for x in range(x0, x1 + 1):
			px(x, y, c)

	func vline(x: int, y0: int, y1: int, c: Color) -> void:
		for y in range(y0, y1 + 1):
			px(x, y, c)


static func _outline(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height() - 2
	var src := img.duplicate()
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.5:
				continue
			var near := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and src.get_pixelv(q).a > 0.5:
					near = true
					break
			if near:
				img.set_pixel(x, y, OUTLINE)


static func _shadow_under(img: Image, w: int, h: int) -> void:
	var cy := h + 0.5
	var rx := maxf(3.0, w * 0.5)
	for yy in range(h - 2, h + 3):
		for xx in range(0, w + 2):
			var dx := (xx + 0.5 - (w / 2.0 + 1.0)) / rx
			var dy := (yy + 0.5 - cy) / 2.2
			if dx * dx + dy * dy <= 1.0 and img.get_pixel(xx, yy).a < 0.1:
				img.set_pixel(xx, yy, Color(0.08, 0.04, 0.14, 0.38))


static func _shade(c: Color, k: float = 0.22) -> Color:
	return c.darkened(k)


static func _lit(c: Color, k: float = 0.18) -> Color:
	return c.lightened(k)


static func _box(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var c := _col(cols, 0, "#a07a52")
	cv.rect(0, 0, w, h, c)
	cv.rect(0, 0, w, 2, _lit(c))
	cv.rect(w - 2, 0, 2, h, _shade(c))
	cv.rect(0, h / 2, w, 1, _shade(c, 0.3))
	for i in range(0, w, 4):
		cv.vline(i, 2, h - 1, _shade(c, 0.12))


static func _house(cv: Canvas, w: int, h: int, cols: Array, slots: Dictionary) -> void:
	var roof := _col(cols, 0, String(slots.get("roof", "#c85a4a")))
	var wall := _col(cols, 1, String(slots.get("wall", "#e8d8c0")))
	var wood := _col(cols, 2, "#6a4030")
	var roof_h := int(h * 0.45)
	var body_top := roof_h - 2
	# walls and timber frame
	cv.rect(2, body_top, w - 4, h - body_top, wall)
	cv.rect(w - 6, body_top, 4, h - body_top, _shade(wall, 0.15))
	cv.rect(2, h - 3, w - 4, 3, _shade(wood, 0.1))
	for x in [2, w / 2 - 1, w - 4]:
		cv.rect(x, body_top, 2, h - body_top, wood)
	cv.rect(2, body_top + 2, w - 4, 1, wood)
	# door and lit windows
	var dw := maxi(4, w / 6)
	cv.rect(w / 2 - dw / 2, h - int(h * 0.3), dw, int(h * 0.3), _shade(wood, 0.45))
	cv.rect(w / 2 - dw / 2, h - int(h * 0.3), dw, 1, _shade(wood, 0.2))
	for wx in [w / 4 - 2, (3 * w) / 4 - 2]:
		var wy := body_top + (h - body_top) / 3
		cv.rect(wx, wy, 5, 4, WINDOW)
		cv.rect(wx, wy, 5, 1, WINDOW.lightened(0.3))
		cv.vline(wx + 2, wy, wy + 3, wood)
	# the roof: a wide hipped shape with upturned eaves
	var pts := PackedVector2Array([Vector2(-1, roof_h), Vector2(w / 2.0 - w * 0.18, 1), Vector2(w / 2.0 + w * 0.18, 1), Vector2(w + 1, roof_h),
		Vector2(w + 1, roof_h - 2), Vector2(w, roof_h + 1), Vector2(0, roof_h + 1), Vector2(-1, roof_h - 2)])
	cv.poly(pts, roof)
	cv.poly(PackedVector2Array([Vector2(w / 2.0, 1), Vector2(w / 2.0 + w * 0.18, 1), Vector2(w + 1, roof_h), Vector2(w / 2.0, roof_h)]), _shade(roof, 0.18))
	for y in range(4, roof_h, 3):
		cv.hline(int(w * 0.1), int(w * 0.9), y, _shade(roof, 0.28))
	cv.hline(int(w / 2.0 - w * 0.18), int(w / 2.0 + w * 0.18), 1, _lit(roof, 0.25))
	cv.hline(0, w - 1, roof_h, _shade(roof, 0.4))


static func _tree(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var leaf := _col(cols, 0, "#3f6a52")
	var deep := _col(cols, 1, "#2a4a3e")
	var bark := _col(cols, 2, "#6a4030")
	var tw := maxi(2, w / 7)
	if h >= w * 2:
		# conifer / giant cedar: a straight trunk and stacked drooping tiers
		cv.rect(w / 2 - tw / 2, int(h * 0.55), tw, h - int(h * 0.55), bark)
		cv.rect(w / 2 + tw / 2 - 1, int(h * 0.55), 1, h - int(h * 0.55), _shade(bark))
		var tiers := clampi(h / maxi(6, w / 2), 4, 9)
		for i in tiers:
			var t := float(i) / float(tiers)
			var cy := h * 0.82 - t * h * 0.78
			var half := w * (0.5 - t * 0.32)
			var th := h * 0.78 / tiers + 3
			var tri := PackedVector2Array([Vector2(w / 2.0 - half, cy + th * 0.55), Vector2(w / 2.0, cy - th * 0.6), Vector2(w / 2.0 + half, cy + th * 0.55)])
			cv.poly(tri, deep)
			cv.poly(PackedVector2Array([Vector2(w / 2.0 - half + 1, cy + th * 0.4), Vector2(w / 2.0, cy - th * 0.6), Vector2(w / 2.0 + half * 0.3, cy + th * 0.4)]), leaf)
			cv.hline(int(w / 2.0 - half * 0.6), int(w / 2.0 - half * 0.1), int(cy + th * 0.1), _lit(leaf, 0.2))
	else:
		# broadleaf: trunk, three blobs, a dark underside and a lit crown
		cv.rect(w / 2 - tw / 2, int(h * 0.55), tw, h - int(h * 0.55), bark)
		cv.rect(w / 2 + tw / 2 - 1, int(h * 0.55), 1, h - int(h * 0.55), _shade(bark))
		var r := w * 0.3
		cv.ellipse(w * 0.3, h * 0.42, r, r * 0.9, deep)
		cv.ellipse(w * 0.7, h * 0.42, r, r * 0.9, deep)
		cv.ellipse(w * 0.5, h * 0.28, r * 1.2, r, deep)
		cv.ellipse(w * 0.32, h * 0.38, r * 0.85, r * 0.75, leaf)
		cv.ellipse(w * 0.62, h * 0.36, r * 0.85, r * 0.75, leaf)
		cv.ellipse(w * 0.48, h * 0.24, r * 0.95, r * 0.75, leaf)
		cv.ellipse(w * 0.42, h * 0.2, r * 0.45, r * 0.32, _lit(leaf, 0.22))


static func _rock(cv: Canvas, w: int, h: int, cols: Array, seed: int) -> void:
	var c := _col(cols, 0, "#7a7488")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var pts := PackedVector2Array()
	var n := 11
	for i in n:
		var a := PI + TAU * i / n
		var rr := 0.82 + rng.randf() * 0.18
		var p := Vector2(w / 2.0 + cos(a) * w / 2.0 * rr, h * 0.62 + sin(a) * h * 0.62 * rr)
		p.y = minf(p.y, h - 0.5)
		pts.append(p)
	cv.poly(pts, c)
	# shade the lower right, light the upper left, a couple of cracks
	for y in h:
		for x in w:
			if cv.img.get_pixel(x + 1, y).a > 0.5:
				var k := (float(x) / w + float(y) / h)
				if k > 1.25:
					cv.px(x, y, _shade(c, 0.25))
				elif k < 0.55:
					cv.px(x, y, _lit(c, 0.2))
	for i in 2:
		var x := rng.randi_range(w / 4, (3 * w) / 4)
		var y := rng.randi_range(h / 3, h / 2)
		for k in rng.randi_range(3, maxi(4, h / 3)):
			if cv.img.get_pixel(x + 1, y).a > 0.5:
				cv.px(x, y, _shade(c, 0.45))
			x += rng.randi_range(-1, 1)
			y += 1


static func _tower(cv: Canvas, w: int, h: int, cols: Array, slots: Dictionary) -> void:
	var roof := _col(cols, 0, String(slots.get("roof", "#c85a4a")))
	var wall := _col(cols, 1, String(slots.get("wall", "#e8d8c0")))
	var wood := _col(cols, 2, "#5a3428")
	var tiers := clampi(int(round(float(h) / maxf(10.0, w * 0.55))), 3, 7)
	var tier_h := float(h - 6) / tiers
	for i in tiers:
		var t := float(i) / tiers
		var y1 := h - i * tier_h
		var y0 := y1 - tier_h
		var bw := w * (0.62 - t * 0.3)
		var x0 := w / 2.0 - bw / 2.0
		cv.rect(int(x0), int(y0 + tier_h * 0.35), int(bw), int(tier_h * 0.65) + 1, wall)
		cv.rect(int(x0 + bw) - 2, int(y0 + tier_h * 0.35), 2, int(tier_h * 0.65) + 1, _shade(wall, 0.2))
		for k in 3:
			cv.rect(int(x0 + 2 + k * (bw - 6) / 2.0), int(y0 + tier_h * 0.55), 2, maxi(2, int(tier_h * 0.25)), WINDOW if (i + k) % 2 == 0 else _shade(wood, 0.3))
		var rw := w * (0.98 - t * 0.42)
		var rx := w / 2.0 - rw / 2.0
		var ry := y0 + tier_h * 0.38
		cv.poly(PackedVector2Array([Vector2(rx - 1, ry - 2), Vector2(rx + rw * 0.25, y0 + 1), Vector2(rx + rw * 0.75, y0 + 1), Vector2(rx + rw + 1, ry - 2), Vector2(rx + rw, ry + 1), Vector2(rx, ry + 1)]), roof)
		cv.hline(int(rx + rw * 0.25), int(rx + rw * 0.75), int(y0 + 1), _lit(roof, 0.25))
		cv.hline(int(rx), int(rx + rw), int(ry + 1), _shade(roof, 0.4))
	cv.rect(w / 2 - 1, 0, 2, 7, wood)
	cv.ellipse(w / 2.0, 2, 2, 2, _lit(roof, 0.35))


static func _arch(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var stone := _col(cols, 0, "#5a4a52")
	var dark := _col(cols, 1, "#1e1418")
	var wood := _col(cols, 2, "#6a4030")
	# a hill of rock with a timbered mouth
	cv.ellipse(w / 2.0, h * 0.75, w / 2.0, h * 0.78, stone)
	cv.rect(0, int(h * 0.75), w, h - int(h * 0.75), stone)
	cv.ellipse(w * 0.36, h * 0.35, w * 0.22, h * 0.2, _lit(stone, 0.15))
	cv.ellipse(w * 0.7, h * 0.7, w * 0.25, h * 0.3, _shade(stone, 0.18))
	var mw := w * 0.42
	cv.ellipse(w / 2.0, h * 0.62, mw / 2.0, h * 0.3, dark)
	cv.rect(int(w / 2.0 - mw / 2.0), int(h * 0.62), int(mw), h - int(h * 0.62), dark)
	cv.rect(int(w / 2.0 - mw / 2.0) - 2, int(h * 0.42), 2, h - int(h * 0.42), wood)
	cv.rect(int(w / 2.0 + mw / 2.0), int(h * 0.42), 2, h - int(h * 0.42), wood)
	cv.rect(int(w / 2.0 - mw / 2.0) - 3, int(h * 0.4), int(mw) + 6, 2, _lit(wood, 0.15))
	cv.rect(int(w / 2.0) - 1, int(h * 0.62), 2, 2, WINDOW)  # a lamp deep inside


static func _wall(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var c := _col(cols, 0, "#8a8698")
	cv.rect(0, 2, w, h - 2, c)
	cv.rect(0, 0, w, 3, _lit(c, 0.2))
	for y in range(4, h, 4):
		cv.hline(0, w - 1, y, _shade(c, 0.25))
		var off := 0 if (y / 4) % 2 == 0 else 3
		for x in range(off, w, 6):
			cv.vline(x, y - 3, y, _shade(c, 0.25))
	cv.rect(0, h - 2, w, 2, _shade(c, 0.3))


static func _pile(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var c := _col(cols, 0, "#8a6040")
	var end := _col(cols, 1, "#d0a070")
	var r := maxf(2.0, minf(w / 6.0, h / 4.0))
	var rows := maxi(1, int(h / (r * 1.8)))
	for row in rows:
		var n := maxi(1, int((w - row * r) / (r * 2.0)))
		for i in n:
			var cx := r + row * r + i * r * 2.0
			var cy := h - r - row * r * 1.7
			cv.ellipse(cx, cy, r, r, c)
			cv.ellipse(cx - r * 0.2, cy - r * 0.2, r * 0.6, r * 0.6, end)
			cv.px(int(cx - r * 0.2), int(cy - r * 0.2), _shade(end, 0.3))


static func _post(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var wood := _col(cols, 0, "#6a4030")
	var board := _col(cols, 1, "#c8a070")
	var pw := maxi(2, w / 4)
	cv.rect(w / 2 - pw / 2, 2, pw, h - 2, wood)
	cv.rect(w / 2 + pw / 2 - 1, 2, 1, h - 2, _shade(wood))
	var bh := mini(h / 3, maxi(4, w / 2))
	cv.rect(0, 3, w, bh, board)
	cv.rect(0, 3, w, 1, _lit(board, 0.2))
	cv.rect(0, 3 + bh - 1, w, 1, _shade(board, 0.3))
	for i in range(2, w - 2, 3):
		cv.px(i, 3 + bh / 2, _shade(board, 0.45))


static func _boat(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var hull := _col(cols, 0, "#7a4a32")
	var trim := _col(cols, 1, "#c8a070")
	var hh := maxi(4, h / 2)
	cv.poly(PackedVector2Array([Vector2(0, h - hh), Vector2(w, h - hh), Vector2(w - w * 0.15, h), Vector2(w * 0.15, h)]), hull)
	cv.hline(0, w - 1, h - hh, _lit(trim, 0.1))
	cv.hline(int(w * 0.15), int(w * 0.85), h - 1, _shade(hull, 0.3))
	if h > 8:
		cv.rect(int(w * 0.35), h - hh - int(h * 0.35), int(w * 0.3), int(h * 0.35), trim)
		cv.rect(int(w * 0.35), h - hh - int(h * 0.35), int(w * 0.3), 1, _lit(trim, 0.2))


static func _deck(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var wood := _col(cols, 0, "#8a5a3a")
	var dark := _col(cols, 1, "#3a2420")
	var top_h := maxi(4, int(h * 0.55))
	for x in [1, w - 3, w / 2 - 1]:
		cv.rect(x, top_h, 2, h - top_h, dark)
	cv.rect(0, 0, w, top_h, wood)
	for y in range(0, top_h, 2):
		cv.hline(0, w - 1, y, _shade(wood, 0.15) if y % 4 == 0 else wood)
	cv.hline(0, w - 1, 0, _lit(wood, 0.2))
	cv.hline(0, w - 1, top_h - 1, _shade(wood, 0.35))


static func _gate(cv: Canvas, w: int, h: int, cols: Array, slots: Dictionary) -> void:
	var red := _col(cols, 0, String(slots.get("roof", "#c84a3a")))
	var dark := _col(cols, 1, "#2a1a1a")
	var pw := maxi(2, w / 9)
	cv.rect(int(w * 0.18), 4, pw, h - 4, red)
	cv.rect(int(w * 0.82) - pw, 4, pw, h - 4, red)
	cv.rect(int(w * 0.18) + pw - 1, 4, 1, h - 4, _shade(red))
	cv.rect(int(w * 0.82) - 1, 4, 1, h - 4, _shade(red))
	cv.poly(PackedVector2Array([Vector2(0, 2), Vector2(w, 2), Vector2(w - 2, 5), Vector2(2, 5)]), dark)
	cv.rect(1, 0, w - 2, 2, _lit(dark, 0.2))
	cv.rect(int(w * 0.12), 8, int(w * 0.76), 2, red)
	cv.rect(int(w * 0.18), h - 2, pw, 2, dark)
	cv.rect(int(w * 0.82) - pw, h - 2, pw, 2, dark)
