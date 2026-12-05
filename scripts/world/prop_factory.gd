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
		"stall": _stall(cv, w, h, cols)
		"citygate": _citygate(cv, w, h, cols)
		"wheel": _wheel(cv, w, h, cols)
		"aqueduct": _aqueduct(cv, w, h, cols)
		"cart": _cart(cv, w, h, cols)
		"stack": _stack(cv, w, h, cols)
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

	## Paints only over pixels already drawn (texture lines that stay inside a shape).
	func over(x0: int, x1: int, y: int, c: Color) -> void:
		for x in range(x0, x1 + 1):
			var p := Vector2i(x, y) + o
			if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height() - 2 and img.get_pixelv(p).a > 0.5:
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
	var bh := h - body_top
	# stone footing, plaster walls, timber frame, the right side in shade
	cv.rect(2, body_top, w - 4, bh, wall)
	cv.rect(int(w * 0.62), body_top, w - 2 - int(w * 0.62), bh, _shade(wall, 0.14))
	cv.rect(1, h - 3, w - 2, 3, _shade(wall, 0.45))
	cv.hline(1, w - 2, h - 3, _shade(wall, 0.25))
	var bays := 2 if w < 70 else 4
	for k in bays + 1:
		var x := 2 + int(k * (w - 6) / float(bays))
		cv.rect(x, body_top, 2, bh - 3, wood)
	cv.rect(2, body_top + 2, w - 4, 1, wood)
	# lit lattice windows in every bay but the door's
	var door_w := maxi(5, w / 6)
	var door_h := maxi(7, int(bh * 0.55))
	var dx := w / 2 - door_w / 2
	var ww := maxi(5, int((w - 6) / float(bays)) - 8)
	var wh := maxi(4, int(bh * 0.32))
	for k in bays:
		var bx0 := 2 + int(k * (w - 6) / float(bays)) + 2
		var bx1 := 2 + int((k + 1) * (w - 6) / float(bays))
		var cx := (bx0 + bx1) / 2
		if absi(cx - w / 2) < door_w:
			continue
		var wy := body_top + 4 + int(bh * 0.12)
		cv.rect(cx - ww / 2, wy, ww, wh, WINDOW)
		cv.rect(cx - ww / 2, wy, ww, 1, WINDOW.lightened(0.35))
		cv.vline(cx, wy, wy + wh - 1, _shade(wood, 0.1))
		cv.hline(cx - ww / 2, cx - ww / 2 + ww - 1, wy + wh / 2, _shade(WINDOW, 0.3))
		cv.rect(cx - ww / 2 - 1, wy + wh, ww + 2, 1, _shade(wood, 0.2))
	# the door: dark with a warm crack of light, a short noren curtain
	cv.rect(dx, h - 3 - door_h, door_w, door_h, _shade(wood, 0.5))
	cv.vline(dx + door_w / 2, h - 3 - door_h + 2, h - 4, WINDOW.darkened(0.25))
	cv.rect(dx - 1, h - 3 - door_h, door_w + 2, maxi(2, door_h / 4), roof.lightened(0.1))
	# the roof: hipped, eaves turned up at the corners, ridge cap, the right half shaded, a dark eave line
	var pts := PackedVector2Array([Vector2(-1, roof_h - 2), Vector2(1, roof_h - 1), Vector2(w / 2.0 - w * 0.2, 2), Vector2(w / 2.0 + w * 0.2, 2),
		Vector2(w - 1, roof_h - 1), Vector2(w + 1, roof_h - 2), Vector2(w, roof_h + 1), Vector2(0, roof_h + 1)])
	cv.poly(pts, roof)
	cv.poly(PackedVector2Array([Vector2(w / 2.0, 2), Vector2(w / 2.0 + w * 0.2, 2), Vector2(w - 1, roof_h - 1), Vector2(w + 1, roof_h - 2), Vector2(w, roof_h + 1), Vector2(w / 2.0, roof_h + 1)]), _shade(roof, 0.16))
	for y in range(5, roof_h, 3):
		cv.over(0, w - 1, y, _shade(roof, 0.26))
	cv.rect(int(w / 2.0 - w * 0.2), 1, int(w * 0.4) + 1, 2, _shade(roof, 0.45))
	cv.hline(int(w / 2.0 - w * 0.2), int(w / 2.0 + w * 0.2), 1, _lit(roof, 0.3))
	cv.hline(0, w - 1, roof_h + 1, _shade(roof, 0.5))
	cv.hline(2, w - 3, roof_h + 2, Color(0.1, 0.05, 0.15, 0.4))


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
		# broadleaf: a trunk with a root flare, a clustered crown (dark under-mass, mid leaves, lit clumps top-left)
		tw = maxi(2, w / 5) if h > 60 else maxi(2, w / 7)
		var crown_bottom := h * 0.68
		cv.rect(w / 2 - tw / 2, int(h * 0.45), tw, h - int(h * 0.45), bark)
		cv.rect(w / 2 + tw / 2 - maxi(1, tw / 3), int(h * 0.45), maxi(1, tw / 3), h - int(h * 0.45), _shade(bark))
		cv.rect(w / 2 - tw / 2 - 1, h - 2, tw + 2, 2, _shade(bark, 0.1))
		var rng := RandomNumberGenerator.new()
		rng.seed = w * 31 + h
		var cy := crown_bottom * 0.5
		var rx := w * 0.5
		var ry := crown_bottom * 0.5
		var blobs: Array = []
		for i in 9:
			var a := TAU * i / 9.0 + rng.randf() * 0.4
			blobs.append(Vector3(w / 2.0 + cos(a) * rx * 0.55, cy + sin(a) * ry * 0.5, minf(rx, ry) * (0.42 + rng.randf() * 0.12)))
		blobs.append(Vector3(w / 2.0, cy, minf(rx, ry) * 0.6))
		for bl in blobs:
			cv.ellipse(bl.x, bl.y + 1, bl.z, bl.z * 0.9, deep)
		for bl in blobs:
			cv.ellipse(bl.x - bl.z * 0.12, bl.y - bl.z * 0.15, bl.z * 0.8, bl.z * 0.7, leaf)
		for bl in blobs:
			if bl.x < w * 0.6 and bl.y < cy + ry * 0.1:
				cv.ellipse(bl.x - bl.z * 0.3, bl.y - bl.z * 0.35, bl.z * 0.35, bl.z * 0.28, _lit(leaf, 0.18))
		# leaf texture: dark flecks in the lit mass, a few bright ones
		for i in int(w * crown_bottom / 18.0):
			var fx := rng.randi_range(1, w - 2)
			var fy := rng.randi_range(1, int(crown_bottom) - 1)
			if cv.img.get_pixel(fx + 1, fy).a > 0.5:
				cv.px(fx, fy, _shade(leaf, 0.3) if rng.randf() < 0.7 else _lit(leaf, 0.3))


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
	var spire := maxi(8, h / 12)
	var tier_h := float(h - spire) / tiers
	# a stone plinth
	cv.rect(int(w * 0.14), h - 3, int(w * 0.72), 3, _shade(wall, 0.35))
	cv.hline(int(w * 0.14), int(w * 0.86), h - 3, _lit(wall, 0.05))
	for i in tiers:
		var t := float(i) / tiers
		var y1 := h - 3 - i * tier_h
		var y0 := y1 - tier_h
		var bw := w * (0.58 - t * 0.28)
		var x0 := w / 2.0 - bw / 2.0
		var by0 := int(y0 + tier_h * 0.42)
		var bh := int(y1) - by0
		# body: plaster between dark posts, lit lattice windows, the right side in shade
		cv.rect(int(x0), by0, int(bw), bh, wall)
		cv.rect(int(x0 + bw * 0.62), by0, int(bw * 0.38) + 1, bh, _shade(wall, 0.18))
		var posts := 4 if bw > 24 else 3
		for k in posts:
			var px := int(x0 + k * (bw - 2) / (posts - 1))
			cv.rect(px, by0, 2, bh, wood)
		for k in posts - 1:
			var wx0 := int(x0 + k * (bw - 2) / (posts - 1)) + 3
			var ww := int((bw - 2) / (posts - 1)) - 4
			if ww >= 2 and bh > 5:
				cv.rect(wx0, by0 + 2, ww, bh - 4, WINDOW if (i + k) % 3 != 1 else _shade(wood, 0.35))
				cv.hline(wx0, wx0 + ww - 1, by0 + 2 + (bh - 4) / 2, _shade(WINDOW, 0.35))
		cv.hline(int(x0) - 1, int(x0 + bw), int(y1) - 1, _shade(wood, 0.2))  # balcony rail
		# roof with upturned eaves; the right half shaded, a lit ridge, a dark underside
		var rw := w * (0.98 - t * 0.4)
		var rx := w / 2.0 - rw / 2.0
		var ry := y0 + tier_h * 0.44
		var pts := PackedVector2Array([Vector2(rx - 1, ry - 4), Vector2(rx + rw * 0.1, ry - 1), Vector2(rx + rw * 0.3, y0 + 1),
			Vector2(rx + rw * 0.7, y0 + 1), Vector2(rx + rw * 0.9, ry - 1), Vector2(rx + rw + 1, ry - 4), Vector2(rx + rw - 1, ry + 1), Vector2(rx + 1, ry + 1)])
		cv.poly(pts, roof)
		cv.poly(PackedVector2Array([Vector2(w / 2.0, y0 + 1), Vector2(rx + rw * 0.7, y0 + 1), Vector2(rx + rw * 0.9, ry - 1), Vector2(rx + rw + 1, ry - 4), Vector2(rx + rw - 1, ry + 1), Vector2(w / 2.0, ry + 1)]), _shade(roof, 0.2))
		for yy in range(int(y0) + 3, int(ry), 2):
			cv.over(int(rx), int(rx + rw), yy, _shade(roof, 0.3))
		cv.hline(int(rx + rw * 0.3), int(rx + rw * 0.7), int(y0) + 1, _lit(roof, 0.28))
		cv.hline(int(rx + 1), int(rx + rw - 1), int(ry) + 1, _shade(roof, 0.5))
		cv.hline(int(x0), int(x0 + bw), int(ry) + 2, Color(0.1, 0.05, 0.15, 0.45))
	# the spire with rings
	cv.rect(w / 2 - 1, 0, 2, spire + 2, wood)
	for k in 3:
		cv.hline(w / 2 - 2, w / 2 + 1, 2 + k * 2, _lit(roof, 0.3))
	cv.ellipse(w / 2.0, 1, 1.5, 1.5, WINDOW)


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


## A market stall: a striped awning with a scalloped hem on two posts, a counter with goods, a dark back.
static func _stall(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var cloth := _col(cols, 0, "#d86a4a")
	var pale := _col(cols, 1, "#e8d8c0")
	var wood := _col(cols, 2, "#5a3a30")
	var ah := maxi(6, int(h * 0.36))  # awning
	var ch := maxi(6, int(h * 0.3))  # counter
	cv.rect(2, ah - 1, w - 4, h - ah - ch + 1, _shade(wood, 0.45))  # the shade inside
	for x in [2, w - 4]:
		cv.rect(x, ah - 2, 2, h - ah + 2, wood)
		cv.vline(x + 1, ah - 2, h - 1, _shade(wood, 0.3))
	# shelves and hanging goods in the dark
	cv.hline(5, w - 6, ah + 3, _lit(wood, 0.1))
	for i in range(6, w - 7, 5):
		cv.rect(i, ah + 4, 2, 3, pale if (i / 5) % 2 == 0 else _lit(cloth, 0.2))
	# counter
	cv.rect(1, h - ch, w - 2, ch, _lit(wood, 0.25))
	cv.rect(1, h - ch, w - 2, 2, _lit(wood, 0.5))
	cv.rect(1, h - 2, w - 2, 2, _shade(wood, 0.2))
	for i in range(4, w - 4, 6):
		cv.vline(i, h - ch + 2, h - 3, _shade(wood, 0.05))
	# goods on the counter
	var gx := 4
	var k := 0
	while gx < w - 7:
		var gc: Color = [pale, _lit(cloth, 0.3), Color("9ac86a"), Color("f0c85a")][k % 4]
		cv.rect(gx, h - ch - 3, 4, 3, gc)
		cv.hline(gx, gx + 3, h - ch - 3, _lit(gc, 0.3))
		cv.px(gx + 3, h - ch - 1, _shade(gc, 0.3))
		gx += 6
		k += 1
	# awning: slanted stripes, a lit top edge, a scalloped hem
	for x in w:
		var stripe := (x / 4) % 2 == 0
		var c := cloth if stripe else pale
		cv.vline(x, 1, ah - 2, c)
		cv.px(x, 0, _lit(c, 0.25))
		cv.px(x, ah - 2, _shade(c, 0.18))
		if (x % 4) != 3:
			cv.px(x, ah - 1, _shade(c, 0.1))
			if (x % 4) == 1:
				cv.px(x, ah, _shade(c, 0.1))
	cv.rect(0, ah / 2, w, 1, Color(0, 0, 0, 0.12))


## A cart: a loaded box on two spoked wheels with a handle.
static func _cart(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var body := _col(cols, 0, "#6a5a50")
	var dark := _col(cols, 1, "#3a2a24")
	var load := _col(cols, 2, "#c87a4a")
	var r := maxi(3, int(h * 0.26))
	var by := h - r - maxi(5, int(h * 0.42))  # body top
	var bh := h - r - by
	# the load heaped above the rim
	cv.ellipse(w * 0.5, by + 1.0, w * 0.36, maxf(2.0, h * 0.2), load)
	cv.ellipse(w * 0.4, by - 0.5, w * 0.18, maxf(1.5, h * 0.1), _lit(load, 0.25))
	for i in range(int(w * 0.2), int(w * 0.8), 3):
		cv.over(i, i, by - 1 + (i % 2), _shade(load, 0.25))
	cv.rect(2, by, w - 5, bh, body)
	cv.rect(2, by, w - 5, 1, _lit(body, 0.3))
	cv.rect(2, by + bh - 1, w - 5, 1, _shade(body, 0.3))
	for i in range(4, w - 4, 4):
		cv.vline(i, by + 1, by + bh - 2, _shade(body, 0.15))
	cv.rect(2, by + bh / 2, w - 5, 1, dark)
	cv.hline(w - 4, w - 1, by + 2, dark)  # handle
	for cx in [int(w * 0.26), int(w * 0.72)]:
		cv.ellipse(cx, h - r, r, r, dark)
		cv.ellipse(cx, h - r, r - 1.2, r - 1.2, _lit(dark, 0.35))
		cv.ellipse(cx, h - r, 1.0, 1.0, dark)
		cv.hline(cx - r + 1, cx + r - 2, h - r, dark)
		cv.vline(cx, h - 2 * r + 1, h - 2, dark)


## Cut blocks stacked in courses, each with a lit top and a shaded side; the top course is short.
static func _stack(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var c := _col(cols, 0, "#d8ccd0")
	var sh := _col(cols, 1, "#a89aa8")
	var hi := _col(cols, 2, "#f0e8e8")
	var bh := maxi(5, h / 3)
	var rows := maxi(1, h / bh)
	for row in rows:
		var y := h - (row + 1) * bh
		var inset := row * maxi(2, w / 9)
		var x := inset + (2 if row % 2 == 1 else 0)
		var x_end := w - inset
		var k := row
		while x < x_end - 3:
			var bw := mini(x_end - x, 8 + ((k * 5) % 5))
			if x_end - (x + bw) < 4:
				bw = x_end - x
			cv.rect(x, y, bw, bh, c)
			cv.rect(x, y, bw, 2, hi)
			cv.rect(x + bw - 2, y + 2, 2, bh - 2, sh)
			cv.rect(x, y + bh - 1, bw, 1, _shade(sh, 0.2))
			cv.vline(x, y, y + bh - 1, _shade(sh, 0.1))
			if (k % 3) == 0 and bw > 6:
				cv.px(x + 3, y + bh / 2, sh)
				cv.px(x + 4, y + bh / 2 + 1, sh)
			x += bw
			k += 1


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


## One tiled roof with an overhang and upturned tips: ridge highlight, tile rows, a shadow line under the eave.
static func _eave(cv: Canvas, x0: int, x1: int, y: int, th: int, tile: Color) -> void:
	for i in th:
		var grow := int(round(float(i) * 2.0 / maxf(1.0, th - 1.0) * 2.0))  # the roof widens downwards
		cv.hline(x0 - grow, x1 + grow, y + i, tile if i % 2 == 0 else _shade(tile, 0.14))
	cv.hline(x0, x1, y, _lit(tile, 0.28))
	var lo := y + th - 1
	cv.hline(x0 - 4, x1 + 4, lo, _shade(tile, 0.3))
	for sx in [x0 - 5, x1 + 5]:  # upturned tips
		cv.px(sx, lo - 1, tile)
		cv.px(sx + (-1 if sx < x0 else 1), lo - 2, tile)
	cv.hline(x0, x1, lo + 1, Color(0, 0, 0, 0.35))


## A gate you walk under: a torii for small sizes, a paifang (four pillars, stepped tiled roofs, a gold plaque, painted
## beams) for wide ones. cols: [pillar and beam paint, roof tile, gold].
static func _gate(cv: Canvas, w: int, h: int, cols: Array, slots: Dictionary) -> void:
	var red := _col(cols, 0, String(slots.get("roof", "#c84a3a")))
	var dark := _col(cols, 1, "#2a1a1a")
	var gold := _col(cols, 2, "#e8c070")
	var four := w >= 60
	var pw := maxi(2, w / (16 if four else 9))
	var xs: Array = [int(w * 0.1), int(w * 0.9) - pw]
	if four:
		xs = [int(w * 0.07), int(w * 0.31), int(w * 0.69) - pw, int(w * 0.93) - pw]
	var th := clampi(h / 12, 3, 9)  # roof thickness
	var top_mid := 1
	var top_side := (th + maxi(4, h / 9)) if four else 1
	# pillars: lit left edge, shaded right edge, stone feet
	for i in xs.size():
		var x: int = xs[i]
		var y0 := (top_mid if (not four or i == 1 or i == 2) else top_side) + th
		cv.rect(x, y0, pw, h - y0, red)
		cv.vline(x, y0, h - 1, _lit(red, 0.2))
		cv.rect(x + pw - maxi(1, pw / 3), y0, maxi(1, pw / 3), h - y0, _shade(red, 0.25))
		cv.rect(x - 1, h - maxi(3, h / 14), pw + 2, maxi(3, h / 14), _shade(Color("9a94a4"), 0.1))
		cv.hline(x - 1, x + pw, h - maxi(3, h / 14), Color("c8c2d0"))
	# beams between the pillars, a painted band and the plaque
	var bh := maxi(2, h / 16)
	var by := top_side + th + maxi(2, h / 20)
	cv.rect(xs[0], by, xs[-1] + pw - xs[0], bh, red)
	cv.hline(xs[0], xs[-1] + pw - 1, by, _lit(red, 0.25))
	cv.hline(xs[0], xs[-1] + pw - 1, by + bh - 1, _shade(red, 0.3))
	for x in range(xs[0] + 2, xs[-1] + pw - 2, 4):
		cv.px(x, by + bh / 2, gold)
	if four:
		var by2 := by + bh + maxi(3, h / 10)
		cv.rect(xs[1], by2, xs[2] + pw - xs[1], bh, red)
		cv.hline(xs[1], xs[2] + pw - 1, by2, gold)
		var pl_w := maxi(8, (xs[2] - xs[1]) / 3)
		var pl_h := maxi(5, by2 - by - bh - 1)
		var plx := w / 2 - pl_w / 2
		cv.rect(plx, by + bh, pl_w, pl_h + 1, _shade(dark, 0.1))
		cv.rect(plx + 1, by + bh + 1, pl_w - 2, pl_h - 1, Color("26304e"))
		for x in range(plx + 3, plx + pl_w - 3, 3):
			cv.px(x, by + bh + pl_h / 2, gold)
			cv.px(x, by + bh + pl_h / 2 + 1, gold)
		# side roofs, then the taller middle roof
		_eave(cv, xs[0] - 1, xs[1] + pw, top_side, th, dark)
		_eave(cv, xs[2] - 1, xs[3] + pw, top_side, th, dark)
		cv.rect(xs[1], top_mid + th, xs[2] + pw - xs[1], top_side - top_mid, _shade(red, 0.12))
		for x in range(xs[1] + 3, xs[2] + pw - 2, 5):
			cv.vline(x, top_mid + th + 1, top_side + th - 2, gold if (x / 5) % 2 == 0 else _shade(red, 0.3))
	_eave(cv, xs[1 if four else 0] - 3, xs[2 if four else 1] + pw + 2, top_mid, th, dark)
	cv.hline(xs[1 if four else 0] + 2, xs[2 if four else 1] + pw - 3, 0, gold)


## A city gate: a stone wall with an arched way through, and a red pillared gatehouse under a tiled roof on top.
## cols: [gatehouse paint, wall stone, roof and shadow].
static func _citygate(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var red := _col(cols, 0, "#c8503a")
	var stone := _col(cols, 1, "#d8b070")
	var dark := _col(cols, 2, "#3a2420")
	var wall_y := int(h * 0.46)
	# the wall: courses of stone, crenels on top, a lit top edge
	cv.rect(0, wall_y, w, h - wall_y, stone)
	for y in range(wall_y + 4, h, 5):
		cv.hline(0, w - 1, y, _shade(stone, 0.2))
		for x in range((3 if (y / 5) % 2 == 0 else 8), w, 10):
			cv.vline(x, y - 4, y - 1, _shade(stone, 0.14))
	for x in range(0, w, 8):
		cv.rect(x, wall_y - 3, 5, 3, stone)
		cv.hline(x, x + 4, wall_y - 3, _lit(stone, 0.25))
	cv.hline(0, w - 1, wall_y, _lit(stone, 0.2))
	cv.rect(w - 4, wall_y, 4, h - wall_y, _shade(stone, 0.16))
	# the way through
	var ow := int(w * 0.3)
	var ox := w / 2 - ow / 2
	var oy := wall_y + int((h - wall_y) * 0.42)
	cv.ellipse(w / 2.0, oy, ow / 2.0 + 2.0, (oy - wall_y) * 0.8 + 2.0, _shade(stone, 0.3))
	cv.rect(ox - 2, oy, ow + 4, h - oy, _shade(stone, 0.3))
	cv.ellipse(w / 2.0, oy, ow / 2.0, (oy - wall_y) * 0.8, dark)
	cv.rect(ox, oy, ow, h - oy, dark)
	cv.rect(ox, oy, 3, h - oy, _lit(dark, 0.12))
	cv.rect(w / 2 - 1, oy - 2, 2, 3, WINDOW)
	# the gatehouse: pillars, lit paper windows, two roofs
	var gx0 := int(w * 0.16)
	var gx1 := int(w * 0.84)
	var th := clampi(h / 11, 4, 10)
	var g_top := th + int(h * 0.1)
	cv.rect(gx0, g_top, gx1 - gx0, wall_y - 3 - g_top, _shade(red, 0.1))
	for x in range(gx0 + 4, gx1 - 6, 9):
		cv.rect(x, g_top + 3, 6, wall_y - 8 - g_top, WINDOW if (x / 9) % 2 == 0 else _shade(WINDOW, 0.45))
	for x in range(gx0, gx1, 9):
		cv.rect(x, g_top, 2, wall_y - 3 - g_top, red)
		cv.vline(x, g_top, wall_y - 4, _lit(red, 0.25))
	cv.hline(gx0, gx1 - 1, wall_y - 4, _shade(red, 0.3))
	_eave(cv, gx0 - 3, gx1 + 2, g_top - th + 2, th, dark)
	var tx0 := int(w * 0.32)
	var tx1 := int(w * 0.68)
	cv.rect(tx0 + 2, th, tx1 - tx0 - 4, g_top - th - th + 3, _shade(red, 0.18))
	_eave(cv, tx0, tx1, 1, th, dark)


## A waterwheel on its frame: rim, inner ring, eight spokes, paddles, a chute above and white water below.
## cols: [wood, dark wood, water].
static func _wheel(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var wood := _col(cols, 0, "#7a5a3a")
	var dark := _col(cols, 1, "#4a3428")
	var water := _col(cols, 2, "#a8d8e8")
	var r := minf(w * 0.46, h * 0.44)
	var c := Vector2(w * 0.5, h - r - 3.0)
	# the chute and the falling water
	var chute_y := int(c.y - r) - 4
	cv.rect(0, chute_y, int(c.x) + 2, 3, wood)
	cv.hline(0, int(c.x) + 1, chute_y, water)
	cv.rect(0, chute_y + 3, 2, h - chute_y - 3, dark)
	for y in range(chute_y + 1, int(c.y), 1):
		if y % 3 != 0:
			cv.px(int(c.x) + 2, y, water)
			cv.px(int(c.x) + 3 + (y % 2), y + 1, Color(water, 0.7))
	# the wheel
	var rim := maxf(2.0, r * 0.1)
	for y in range(int(c.y - r) - 1, int(c.y + r) + 2):
		for x in range(int(c.x - r) - 1, int(c.x + r) + 2):
			var v := Vector2(x + 0.5, y + 0.5) - c
			var d := v.length()
			if d > r:
				continue
			var ang := fposmod(v.angle(), PI / 4.0)
			var off := minf(ang, PI / 4.0 - ang)
			if d >= r - rim:
				cv.px(x, y, wood if d < r - 1.0 else _shade(wood, 0.25))
			elif absf(d - r * 0.55) < 0.9:
				cv.px(x, y, _shade(wood, 0.1))
			elif d * sin(off) < 0.75:
				cv.px(x, y, _lit(wood, 0.12) if v.y < 0 else _shade(wood, 0.12))
			elif d < r * 0.14:
				cv.px(x, y, dark)
	for k in 8:  # paddles
		var dir := Vector2.RIGHT.rotated(k * PI / 4.0 + PI / 8.0)
		var pp := c + dir * (r - rim * 0.5)
		cv.rect(int(pp.x) - 1, int(pp.y) - 1, 3, 3, dark)
		cv.px(int(pp.x), int(pp.y) - 1, _lit(wood, 0.3))
	# the frame in front, and the splash
	cv.poly(PackedVector2Array([c + Vector2(-1.5, 0), c + Vector2(1.5, 0), Vector2(c.x + r * 0.5 + 1.5, h), Vector2(c.x + r * 0.5 - 1.5, h)]), dark)
	cv.poly(PackedVector2Array([c + Vector2(-1.5, 0), c + Vector2(1.5, 0), Vector2(c.x - r * 0.5 + 1.5, h), Vector2(c.x - r * 0.5 - 1.5, h)]), dark)
	cv.ellipse(c.x, c.y, 2.0, 2.0, _lit(wood, 0.35))
	for x in range(int(c.x - r * 0.8), int(c.x + r * 0.8), 2):
		cv.px(x, h - 1 - (x % 3), water)
		cv.px(x + 1, h - 1, Color(1, 1, 1, 0.8))


## A run of tall stone arches carrying a water channel. cols: [stone, shade, water].
static func _aqueduct(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var stone := _col(cols, 0, "#a89a8a")
	var sh := _col(cols, 1, "#6a5a50")
	var water := _col(cols, 2, "#88b8d8")
	var deck := maxi(6, int(h * 0.14))
	var n := maxi(2, int(round(w / 40.0)))
	var bay := float(w) / n
	var pier := maxf(4.0, bay * 0.24)
	var spring := deck + (bay - pier) * 0.5 + 3.0
	for y in h:
		for x in w:
			if y < deck:
				cv.px(x, y, stone)
				continue
			var fx := fmod(float(x) + 0.5, bay)
			var inner := fx > pier * 0.5 and fx < bay - pier * 0.5
			if inner:
				if y >= spring:
					continue
				var ex := (fx - bay * 0.5) / ((bay - pier) * 0.5)
				var ey := (float(y) + 0.5 - spring) / (spring - deck - 2.0)
				if ex * ex + ey * ey <= 1.0:
					continue
			var side := fx > bay - pier * 0.5 - 1.5 and fx <= bay - pier * 0.5 + 0.5
			cv.px(x, y, _shade(stone, 0.2) if side else stone)
	for y in range(deck + 4, h, 5):
		cv.over(0, w - 1, y, _shade(stone, 0.16))
	cv.over(0, w - 1, deck - 1, sh)
	cv.hline(0, w - 1, 0, _lit(stone, 0.25))
	cv.rect(0, 1, w, 2, water)
	for x in range(1, w, 5):
		cv.px(x, 1, Color(1, 1, 1, 0.7))
	for x in range(0, w, 8):
		cv.px(x, 3, sh)
	for y in range(deck, h, 9):  # moss and stains on the piers
		for k in n + 1:
			cv.over(int(k * bay) - 1, int(k * bay) + 1, y + (k % 3), Color(0.3, 0.45, 0.32, 0.6))
