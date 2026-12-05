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


## A Sprite2D whose origin is the ground contact point (bottom centre). Code-drawn stand-ins are painted with the
## palette slot colour baked in (roof, leaf, cloth, stone) and a cast shadow, so `flip` does not mirror them (that
## would mirror the light): it picks a second painted variant instead (another seed, a sibling roof hue).
func sprite(id: String, flip := false) -> Sprite2D:
	var t := _texture(id, 1 if flip else 0)
	var s := Sprite2D.new()
	s.texture = t["tex"]
	s.centered = false
	s.offset = t["offset"]
	s.scale = Vector2(t["scale"], t["scale"])
	if t.get("art", false):
		s.flip_h = flip
		var slot := String(entry(id).get("tint", ""))
		var slots: Dictionary = palette.get("slots", {}) if palette.get("slots") is Dictionary else {}
		if slot != "" and slots.has(slot):
			s.modulate = Color.WHITE.lerp(TerrainTiles.hex(slots[slot], Color.WHITE), 0.45)
	return s


## Height of the drawn prop in world units (for culling margins and name tags).
func height(id: String) -> float:
	var t := _texture(id)
	return -(t["offset"] as Vector2).y * float(t["scale"])


func _texture(id: String, variant := 0) -> Dictionary:
	var key := id if variant == 0 else "%s#%d" % [id, variant]
	if _cache.has(key):
		return _cache[key]
	var e := entry(id)
	var out := {}
	var src: Variant = e.get("src", null)
	if src is Dictionary:
		if src.has("atlas") and src.get("rect") is Array and ResourceLoader.exists(String(src["atlas"])):
			var r: Array = src["rect"]
			var at := AtlasTexture.new()
			at.atlas = load(String(src["atlas"]))
			at.region = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
			out = {"tex": at, "offset": Vector2(-float(r[2]) / 2.0, -float(r[3])), "scale": 1.0, "art": true}
		elif src.has("file") and ResourceLoader.exists(String(src["file"])):
			var tex: Texture2D = load(String(src["file"]))
			out = {"tex": tex, "offset": Vector2(-tex.get_width() / 2.0, -tex.get_height()), "scale": 1.0, "art": true}
	if out.is_empty():
		var sd: Dictionary = (e.get("standin", {}) as Dictionary).duplicate() if e.get("standin") is Dictionary else {}
		var slot := String(e.get("tint", ""))
		var slots: Dictionary = palette.get("slots", {}) if palette.get("slots") is Dictionary else {}
		if slot != "" and slots.has(slot):
			sd["tint_color"] = slots[slot]
			sd["tint_slot"] = slot
		sd["variant"] = variant
		var img := paint_lit(sd, palette)
		var anchor: Vector2 = img.get_meta(&"anchor", Vector2(img.get_width() / 2.0, img.get_height() - 2.0))
		out = {"tex": ImageTexture.create_from_image(img), "offset": -anchor, "scale": 2.0, "art": false}
	_cache[key] = out
	return out


# ---------- stand-in painter (16 px art scale) ----------

static func _col(cols: Array, i: int, fallback: String) -> Color:
	return TerrainTiles.hex(cols[i] if i < cols.size() else fallback, Color(fallback))


## Paints a stand-in into an image (art pixels; drawn at 2x), w + 2 by h + 3. Public so tools and tests can preview
## the kit. The game uses paint_lit(), which adds the cast shadow.
static func paint(sd: Dictionary, pal: Dictionary = {}) -> Image:
	var sz: Array = sd.get("size", [32, 32])
	var w := clampi(int(round(float(sz[0]) / 2.0)), 4, 200)
	var h := clampi(int(round(float(sz[1]) / 2.0)), 4, 260)
	var cols: Array = (sd.get("colors", []) as Array).duplicate()
	var slots: Dictionary = pal.get("slots", {}) if pal.get("slots") is Dictionary else {}
	var shape := String(sd.get("shape", "box"))
	var variant := int(sd.get("variant", 0))
	# the palette slot colour goes into the tinted part only (roof, leaves, cloth, stone), not over windows and walls
	if sd.has("tint_color") and not cols.is_empty():
		var tc := TerrainTiles.hex(sd["tint_color"], Color.WHITE)
		var idx := 0
		if String(sd.get("tint_slot", "")) == "wall" and cols.size() > 0:
			idx = 0
		var base := TerrainTiles.hex(cols[idx], tc)
		var mixed := base.lerp(tc, 0.6)
		mixed = Color.from_hsv(mixed.h, clampf(mixed.s, 0.0, 0.62), clampf(maxf(mixed.v, base.v * 0.9), 0.0, 0.92))
		cols[idx] = "#" + mixed.to_html(false)
	if variant == 1 and not cols.is_empty() and shape in ["house", "tower", "stall"]:
		# a sibling hue for the second variant: the street does not repeat one roof colour
		var c0 := TerrainTiles.hex(cols[0], Color.GRAY)
		cols[0] = "#" + Color.from_hsv(wrapf(c0.h + 0.06, 0.0, 1.0), clampf(c0.s * 0.85, 0, 1), clampf(c0.v * 0.86, 0, 1)).to_html(false)
	var seed := int(sd.get("seed", w * 7 + h)) + variant * 101
	var img := Image.create_empty(w + 2, h + 3, false, Image.FORMAT_RGBA8)  # 1 px outline margin, shadow row
	var cv := Canvas.new(img, Vector2i(1, 0))
	match shape:
		"house": _house2(cv, w, h, cols, slots, sd, seed)
		"tree": _tree2(cv, w, h, cols, seed, String(sd.get("kind", "")))
		"grove": _grove(cv, w, h, cols, seed, String(sd.get("kind", "broad")))
		"bamboo": _bamboo(cv, w, h, cols, seed)
		"reeds": _reeds(cv, w, h, cols, seed)
		"bush": _bush(cv, w, h, cols, seed)
		"flowers": _flowerbed(cv, w, h, cols, seed)
		"rock": _rock2(cv, w, h, cols, seed)
		"tower": _tower(cv, w, h, cols, slots)
		"arch": _arch(cv, w, h, cols)
		"wall": _wall(cv, w, h, cols)
		"falls": _falls(cv, w, h, cols, seed)
		"kiln": _kiln(cv, w, h, cols)
		"pile": _pile(cv, w, h, cols)
		"barrels": _barrels(cv, w, h, cols)
		"crates": _crates(cv, w, h, cols, seed)
		"planter": _planter(cv, w, h, cols, seed)
		"stone_lantern": _stone_lantern(cv, w, h, cols)
		"laundry": _laundry(cv, w, h, cols, seed)
		"bench": _bench(cv, w, h, cols)
		"well": _well(cv, w, h, cols)
		"fence": _fence(cv, w, h, cols)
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
	if shape != "reeds":  # thin blades would turn into outlined sticks
		_outline(img)
	img.set_meta(&"wh", Vector2i(w, h))
	if shape in ["deck", "flowers"] or bool(sd.get("flat", false)):
		_shadow_under(img, w, h)
		img.set_meta(&"flat", true)
	img.set_meta(&"anchor", Vector2(img.get_width() / 2.0, img.get_height() - 2.0))
	return img


## The stand-in as the game draws it: paint() plus its baked cast shadow (a wider image; meta `anchor` is the
## ground contact point). Flat things (decks, beds of flowers) keep paint()'s soft contact shadow only.
static func paint_lit(sd: Dictionary, pal: Dictionary = {}) -> Image:
	var img := paint(sd, pal)
	if img.has_meta(&"flat"):
		return img
	var wh: Vector2i = img.get_meta(&"wh")
	return _cast(img, wh.x, wh.y, float(sd.get("cast", 1.0)))


## Ground shadow direction per art pixel of height (the evening sun sits up and to the left of the camera).
const CAST := Vector2(0.3, 0.16)
const CAST_COL := Color(0.09, 0.05, 0.16, 0.34)


## Composes the painted body over its cast shadow: every opaque pixel is projected onto the ground along CAST by its
## height over the base line (height eased above 40 px, so towers do not throw shadows across the town), plus a dark
## contact band right at the base. Returns a wider image with meta `anchor` at the ground contact point.
static func _cast(body: Image, w: int, h: int, k: float) -> Image:
	var bw := body.get_width()
	var bh := body.get_height()
	var base := h  # ground row inside the body image
	var reach := func(hgt: float) -> float:
		return (hgt if hgt < 40.0 else 40.0 + (hgt - 40.0) * 0.35) * k
	var max_r: float = reach.call(float(base))
	var R := int(ceil(max_r * CAST.x)) + 2
	var B := int(ceil(max_r * CAST.y)) + 2
	var out := Image.create_empty(bw + R, bh + B, false, Image.FORMAT_RGBA8)
	var mask := PackedByteArray()
	mask.resize((bw + R) * (bh + B))
	for y in base + 1:
		var hgt: float = reach.call(float(base - y))
		var dx := int(round(hgt * CAST.x))
		var dy := int(round(hgt * CAST.y))
		for x in bw:
			if body.get_pixel(x, y).a < 0.5:
				continue
			var sx := x + dx
			var sy := base + dy
			for yy in range(sy - 1, sy + 1):  # two rows thick so it reads as a plane, not a line of dots
				if yy >= 0 and yy < bh + B and sx < bw + R:
					mask[yy * (bw + R) + sx] = 1
	# fill the gaps between projected rows (columns of the silhouette project to slanted runs)
	for x in bw + R:
		var first := -1
		var last := -1
		for y in bh + B:
			if mask[y * (bw + R) + x]:
				if first < 0:
					first = y
				last = y
		if first >= 0:
			for y in range(first, last + 1):
				mask[y * (bw + R) + x] = 1
	for y in bh + B:
		for x in bw + R:
			if mask[y * (bw + R) + x]:
				out.set_pixel(x, y, CAST_COL)
	# contact: a denser band hugging the base
	for x in bw:
		for yy in range(base - 1, base + 2):
			if body.get_pixel(x, mini(yy, bh - 1)).a > 0.5 or (yy >= base and body.get_pixel(x, base - 1).a > 0.5):
				if yy < bh + B:
					out.set_pixel(x + 1, yy, Color(0.07, 0.04, 0.12, 0.5))
	out.blend_rect(body, Rect2i(0, 0, bw, bh), Vector2i.ZERO)
	out.set_meta(&"anchor", Vector2(bw / 2.0, h + 1.0))
	return out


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


## A pagoda / watchtower: a stone plinth, then tiers that step in as they rise, each a posted body with lit lattice
## windows and a balcony rail under a full tiled roof (lit left hip, shaded right, swept eaves), and a ringed spire.
static func _tower(cv: Canvas, w: int, h: int, cols: Array, slots: Dictionary) -> void:
	var roof := _col(cols, 0, String(slots.get("roof", "#c85a4a")))
	var wall := _col(cols, 1, String(slots.get("wall", "#e8d8c0")))
	var wood := _col(cols, 2, "#5a3428")
	var accent := TerrainTiles.hex(slots.get("cloth", "#e8c070"), Color("e8c070")).lightened(0.2)
	var tiers := clampi(int(round(float(h) / maxf(10.0, w * 0.55))), 3, 7)
	var spire := maxi(8, h / 12)
	var tier_h := float(h - spire - 3) / tiers
	cv.rect(int(w * 0.12), h - 3, int(w * 0.76), 3, _shade(wall, 0.35))
	cv.hline(int(w * 0.12), int(w * 0.88), h - 3, _lit(wall, 0.1))
	for i in tiers:
		var t := float(i) / tiers
		var y1 := h - 3 - i * tier_h
		var y0 := y1 - tier_h
		var bw := w * (0.56 - t * 0.26)
		var x0 := w / 2.0 - bw / 2.0
		var roof_bottom := int(y0 + tier_h * 0.5)
		var by0 := roof_bottom
		var bh := int(y1) - by0
		cv.rect(int(x0), by0, int(bw), bh, wall)
		cv.rect(int(x0 + bw * 0.64), by0, int(bw * 0.36) + 1, bh, _cool(_shade(wall, 0.2), 0.5))
		var posts := 4 if bw > 22 else 3
		for k in posts:
			var px := int(x0 + k * (bw - 2) / (posts - 1))
			cv.rect(px, by0, 2, bh, wood)
		for k in posts - 1:
			var wx0 := int(x0 + k * (bw - 2) / (posts - 1)) + 3
			var ww := int((bw - 2) / (posts - 1)) - 4
			if ww >= 2 and bh > 5:
				var lit_w := (i + k) % 3 != 1
				cv.rect(wx0, by0 + 3, ww, bh - 5, WINDOW if lit_w else _shade(wood, 0.35))
				if lit_w:
					for x in range(wx0 + 2, wx0 + ww - 1, 3):
						cv.vline(x, by0 + 3, by0 + bh - 3, _shade(WINDOW, 0.35))
		cv.rect(int(x0) - 2, int(y1) - 2, int(bw) + 4, 1, wood)  # balcony rail
		for x in range(int(x0) - 1, int(x0 + bw) + 2, 2):
			cv.px(x, int(y1) - 1, _shade(wood, 0.2))
		cv.rect(int(x0), by0, int(bw), 2, Color(0.08, 0.05, 0.14, 0.5))
		var rw := w * (0.96 - t * 0.42)
		_roof(cv, int(w / 2.0 - rw / 2.0) + 2, int(w / 2.0 + rw / 2.0) - 2, int(y0) + 2, roof_bottom, roof, accent)
	cv.rect(w / 2 - 1, 0, 2, spire + 3, wood)
	for k in 4:
		cv.hline(w / 2 - 2, w / 2 + 1, 2 + k * 2, _lit(accent, 0.1) if k % 2 == 0 else _shade(accent, 0.3))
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


# ---------- pass 2 painters (LOOK): 3/4 view volume, lit top-left, hue-shifted shade ----------

static func _warm(c: Color, k := 0.5) -> Color:
	return TerrainTiles.warm(c, k)


static func _cool(c: Color, k := 0.5) -> Color:
	return TerrainTiles.cool(c, k)


## A tiled hip roof seen from the front and above: a ridge cap with end curls, a front plane of tile columns and
## courses, a lit left hip and a shaded right hip, eaves that sweep up at the corners and a scalloped row of tile ends.
static func _roof(cv: Canvas, x0: int, x1: int, top: int, bottom: int, tile: Color, accent: Color) -> void:
	var cx := (x0 + x1) / 2.0
	var eh := (x1 - x0) / 2.0 + 2.0
	var rh := eh * 0.62
	var span := float(bottom - top - 2)
	var lit := _warm(_lit(tile, 0.16), 0.5)
	var shade := _cool(_shade(tile, 0.24), 0.6)
	var deep := _cool(_shade(tile, 0.45), 0.7)
	for x in range(int(floor(cx - eh - 2)), int(ceil(cx + eh + 2)) + 1):
		var d := absf(x + 0.5 - cx)
		if d > eh + 1.5:
			continue
		var t := clampf(d / eh, 0.0, 1.0)
		var yb := bottom - int(round(3.0 * pow(t, 5.0)))  # corners sweep up
		var yt := top + 2
		if d > rh:
			yt = top + 2 + int((d - rh) / maxf(1.0, eh - rh) * span * 0.9)
		for y in range(yt, yb + 1):
			var f := float(y - top) / maxf(1.0, float(yb - top))
			var hip := d > lerpf(rh, rh + (eh - rh) * 0.4, f)
			var c := tile
			if hip:
				c = lit if x < cx else shade
			else:
				var col_x := int(floor((x + 0.5 - cx) * (0.75 + 0.25 * f)))
				var k := posmod(col_x, 3)
				if k == 0:
					c = _shade(tile, 0.18)
				elif k == 1:
					c = tile.lerp(lit, 0.45)
				if posmod(y - top, 4) == 0:
					c = c.lerp(deep, 0.35)
				if x > cx + rh * 0.4:
					c = c.lerp(shade, 0.3)
			if y == yb:
				c = deep if posmod(x, 3) == 0 else _lit(tile, 0.25)
			elif y == yb - 1 and posmod(x, 3) != 0:
				c = c.lerp(lit, 0.3)
			cv.px(x, y, c)
	# ridge cap and curls
	var rx0 := int(cx - rh) - 1
	var rx1 := int(cx + rh) + 1
	cv.rect(rx0, top, rx1 - rx0 + 1, 3, deep)
	cv.hline(rx0 + 1, rx1 - 1, top, _lit(tile, 0.3))
	for sx in [rx0 - 1, rx1 + 1]:
		cv.px(sx, top, deep)
		cv.px(sx, top - 1, deep)
		cv.px(sx + (-1 if sx < cx else 1), top - 2, deep)
	cv.rect(int(cx) - 1, top - 2, 2, 2, accent)
	cv.px(int(cx) - 1, top - 2, accent.lightened(0.4))
	# the eave's dark underside line
	cv.hline(x0, x1, bottom + 1, Color(0.08, 0.05, 0.12, 0.85))


## A front wall between posts: under-eave shadow, beam, plaster or plank infill, shoji windows lit warm, wainscot, an
## optional door bay with a noren curtain, a potted plant and a small hanging lantern.
static func _facade(cv: Canvas, x0: int, x1: int, y0: int, y1: int, wall: Color, wood: Color, cloth: Color, door: bool,
		planks: bool, rng: RandomNumberGenerator) -> void:
	var ww := x1 - x0 + 1
	var hh := y1 - y0
	var wl := wall if not planks else _lit(wood, 0.28)
	cv.rect(x0, y0, ww, hh, wl)
	if planks:
		for x in range(x0 + 1, x1, 3):
			cv.vline(x, y0, y1 - 1, _shade(wl, 0.14))
	cv.rect(int(x0 + ww * 0.7), y0, int(ww * 0.3) + 1, hh, Color(_cool(_shade(wl, 0.3)), 0.25))  # the far end in shade
	var bays := clampi(int(round(ww / 15.0)), 2, 9)
	var bay := float(ww - 2) / bays
	var door_bay := bays / 2 if door else -1
	var win_top := y0 + 4
	var wain := y1 - maxi(3, int(hh * 0.28))
	for b in bays:
		var bx0 := x0 + int(b * bay) + 2
		var bx1 := x0 + int((b + 1) * bay) - 1
		if b == door_bay:
			var dx0 := bx0
			var dx1 := bx1
			var dtop := y0 + maxi(4, int(hh * 0.22))
			cv.rect(dx0, dtop, dx1 - dx0 + 1, y1 - dtop, _shade(wood, 0.55))
			cv.rect(dx0 + 1, y1 - 3, dx1 - dx0 - 1, 3, WINDOW.darkened(0.35))  # warm floor light
			cv.rect(dx0 + 1, dtop + 1, dx1 - dx0 - 1, 1, WINDOW.darkened(0.15))
			var nh := maxi(3, int((y1 - dtop) * 0.42))
			cv.rect(dx0 - 1, dtop, dx1 - dx0 + 3, nh, cloth)
			cv.hline(dx0 - 1, dx1 + 1, dtop, _lit(cloth, 0.25))
			cv.vline((dx0 + dx1) / 2, dtop + 1, dtop + nh - 1, _shade(cloth, 0.35))
			cv.px((dx0 + dx1) / 2 - 2, dtop + nh / 2, Color("f4ecdc"))
			cv.px((dx0 + dx1) / 2 + 2, dtop + nh / 2, Color("f4ecdc"))
			# a pot plant beside the door
			if bx0 - 4 > x0 + 1:
				var px := bx0 - 4
				cv.rect(px, y1 - 3, 3, 3, Color("8a5a3a"))
				cv.ellipse(px + 1.5, y1 - 5.0, 2.5, 2.2, Color("4f8a4a"))
				cv.px(px, y1 - 6, Color("8ac06a"))
			continue
		# shoji: warm paper with a lattice inside a plaster margin; some bays stay blank plaster or shuttered
		var roll := rng.randf()
		if roll < 0.18:
			cv.vline((bx0 + bx1) / 2, y0 + 3, wain, _shade(wood, 0.05))  # a blank bay with a centre stud
			continue
		var lit_win := roll < 0.86
		var mx := 1 if bx1 - bx0 > 7 else 0
		var wx0 := bx0 + mx
		var wx1 := bx1 - mx
		var wt := win_top + 1
		var wy1 := wain - 3
		if wy1 - wt >= 3 and wx1 - wx0 >= 3:
			var paper := WINDOW.lerp(Color("fff0d0"), 0.25) if lit_win else _shade(wood, 0.3)
			cv.rect(wx0 - 1, wt - 1, wx1 - wx0 + 3, wy1 - wt + 3, _shade(wood, 0.15))
			cv.rect(wx0, wt, wx1 - wx0 + 1, wy1 - wt + 1, paper)
			if lit_win:
				cv.hline(wx0, wx1, wt, WINDOW.lightened(0.4))
				for x in range(wx0 + 2, wx1, 3):
					cv.vline(x, wt, wy1, _shade(WINDOW, 0.38))
				for y in range(wt + 2, wy1, 3):
					cv.hline(wx0, wx1, y, _shade(WINDOW, 0.38))
			else:
				for x in range(wx0 + 1, wx1, 2):
					cv.vline(x, wt, wy1, _shade(wood, 0.45))
			cv.hline(wx0 - 1, wx1 + 1, wy1 + 2, _lit(wood, 0.1))
	# posts and beams over everything
	for b in bays + 1:
		var px := x0 + int(b * bay)
		cv.rect(px, y0, 2, hh, wood)
		cv.vline(px, y0, y1 - 1, _lit(wood, 0.15))
	cv.rect(x0, y0 + 2, ww, 2, wood)
	cv.hline(x0, x1, y0 + 2, _lit(wood, 0.2))
	cv.rect(x0, wain, ww, 1, wood)
	for x in range(x0 + 1, x1, 4):  # wainscot boards
		cv.vline(x, wain + 1, y1 - 1, _shade(wl, 0.25))
	# under-eave shadow
	cv.rect(x0, y0, ww, 2, Color(0.08, 0.05, 0.14, 0.55))


static func _house2(cv: Canvas, w: int, h: int, cols: Array, slots: Dictionary, sd: Dictionary, seed: int) -> void:
	var roof := _col(cols, 0, String(slots.get("roof", "#c85a4a")))
	var wall := _col(cols, 1, String(slots.get("wall", "#e8d8c0")))
	var wood := _col(cols, 2, "#6a4030")
	var stone := TerrainTiles.hex(slots.get("stone", "#a8a1af"), Color("a8a1af"))
	var accent := TerrainTiles.hex(slots.get("cloth", "#e8c070"), Color("e8c070")).lightened(0.2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var stilts := bool(sd.get("stilts", false))
	var two := h > w * 1.2
	var planks := (seed % 3) == 0
	var foot := 3 if not stilts else maxi(6, int(h * 0.2))
	var body_bottom := h - foot
	var roof_h := int(h * (0.54 if not two else 0.36))
	var wall_top := roof_h - 1
	if two:
		var mid := wall_top + int((body_bottom - wall_top) * 0.46)
		_facade(cv, 3, w - 4, wall_top, mid, wall, wood, roof, false, planks, rng)
		# balcony rail
		cv.rect(2, mid - 3, w - 4, 1, wood)
		for x in range(3, w - 3, 3):
			cv.vline(x, mid - 2, mid - 1, _shade(wood, 0.1))
		_facade(cv, 1, w - 2, mid + 3, body_bottom, wall, wood, roof, true, planks, rng)
		_roof(cv, 1, w - 2, mid - 2, mid + 3, roof, accent)  # the skirt roof between floors
	else:
		_facade(cv, 2, w - 3, wall_top, body_bottom, wall, wood, roof, true, planks, rng)
	if stilts:
		for x in range(2, w - 2, maxi(6, w / 6)):
			cv.rect(x, body_bottom, 2, foot, _shade(wood, 0.3))
			cv.vline(x, body_bottom, h - 1, _lit(wood, 0.05))
		cv.rect(1, body_bottom, w - 2, 2, wood)
		for k in range(2, w - 8, maxi(6, w / 6)):  # cross braces
			for i in maxi(4, w / 6):
				cv.px(k + i, body_bottom + 2 + int(i * float(foot - 3) / maxi(4, w / 6)), _shade(wood, 0.4))
	else:
		cv.rect(0, body_bottom, w, foot, stone)
		cv.hline(0, w - 1, body_bottom, _lit(stone, 0.2))
		for x in range(2 + (seed % 3), w - 1, 5):
			cv.vline(x, body_bottom + 1, h - 1, _shade(stone, 0.2))
		cv.hline(0, w - 1, h - 1, _cool(_shade(stone, 0.3)))
		var dx := w / 2
		cv.rect(dx - 5, h - 2, 10, 2, _lit(stone, 0.12))  # a step at the door
	# a small hanging lantern under the eave
	if w >= 40:
		var lx := 4 if seed % 2 == 0 else w - 6
		cv.vline(lx + 1, roof_h + 1, roof_h + 2, _shade(wood, 0.3))
		cv.rect(lx, roof_h + 3, 3, 4, Color("e8603a"))
		cv.px(lx + 1, roof_h + 4, Color("ffd890"))
		cv.hline(lx, lx + 2, roof_h + 3, _shade(wood, 0.3))
	_roof(cv, 0, w - 1, 2, roof_h, roof, accent)


## Leafy crown: dark under-mass, mid leaves, warm lit clumps top-left, leaf flecks, ragged rim.
static func _crown(cv: Canvas, cx: float, cy: float, rx: float, ry: float, leaf: Color, deep: Color, rng: RandomNumberGenerator) -> void:
	var blobs: Array = []
	var n := clampi(int(rx * ry / 18.0), 7, 26)
	for i in n:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf())
		var bx := cx + cos(a) * rx * 0.62 * r
		var by := cy + sin(a) * ry * 0.55 * r
		blobs.append(Vector3(bx, by, minf(rx, ry) * (0.3 + rng.randf() * 0.16)))
	blobs.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.y < q.y)
	var hi := _warm(_lit(leaf, 0.2), 0.8)
	var dk := _cool(deep, 0.6)
	for bl in blobs:
		cv.ellipse(bl.x + 0.5, bl.y + 1.2, bl.z * 1.05, bl.z * 0.95, dk)
	for bl in blobs:
		cv.ellipse(bl.x - bl.z * 0.1, bl.y - bl.z * 0.12, bl.z * 0.85, bl.z * 0.75, leaf)
	for bl in blobs:
		var lit_k := clampf(1.0 - ((bl.x - cx) / rx + (bl.y - cy) / ry), 0.0, 2.0)
		if lit_k > 0.6:
			cv.ellipse(bl.x - bl.z * 0.3, bl.y - bl.z * 0.35, bl.z * 0.45, bl.z * 0.32, hi if lit_k > 1.1 else _lit(leaf, 0.1))
	# leaf flecks: small two-pixel leaves, dark in the lit mass and lit in the dark
	for i in int(rx * ry * 0.5):
		var fx := int(cx + rng.randf_range(-rx, rx))
		var fy := int(cy + rng.randf_range(-ry, ry))
		var p := Vector2i(fx, fy) + cv.o
		if p.x < 0 or p.y < 0 or p.x >= cv.img.get_width() or p.y >= cv.img.get_height() - 2 or cv.img.get_pixelv(p).a < 0.5:
			continue
		var c := cv.img.get_pixelv(p)
		var mark := _shade(c, 0.22) if c.get_luminance() > leaf.get_luminance() - 0.02 else _lit(c, 0.18)
		cv.px(fx, fy, mark)
		cv.px(fx + 1, fy - 1, mark)


static func _trunk(cv: Canvas, x: float, top: int, bottom: int, tw: float, bark: Color) -> void:
	for y in range(top, bottom + 1):
		var f := float(y - top) / maxf(1.0, bottom - top)
		var half := tw * 0.5 * (0.8 + 0.2 * f) + (pow(f, 6.0) * tw * 0.6)
		var x0 := int(round(x - half))
		var x1 := int(round(x + half)) - 1
		cv.hline(x0, x1, y, bark)
		cv.px(x0, y, _lit(bark, 0.2))
		cv.px(x1, y, _cool(_shade(bark, 0.3)))
		if (y * 7) % 5 == 0 and x1 - x0 > 2:
			cv.px(x0 + 1 + (y % (x1 - x0 - 1)), y, _shade(bark, 0.2))


static func _tree2(cv: Canvas, w: int, h: int, cols: Array, seed: int, kind: String) -> void:
	var leaf := _col(cols, 0, "#3f6a52")
	var deep := _col(cols, 1, "#2a4a3e")
	var bark := _col(cols, 2, "#6a4030")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	if kind == "":
		kind = "conifer" if h >= w * 2 else "broad"
	match kind:
		"conifer", "snow":
			_conifer(cv, w, h, leaf, deep, bark, kind == "snow", rng)
		"dead":
			_trunk(cv, w / 2.0, int(h * 0.5), h - 1, clampf(w * 0.1, 3.0, 8.0), leaf)
			_branches(cv, Vector2(w / 2.0, h * 0.55), -PI / 2.0 - 0.15, h * 0.2, 5, leaf, rng)
			_branches(cv, Vector2(w / 2.0, h * 0.62), -PI / 2.0 + 0.6, h * 0.16, 4, leaf, rng)
		"banyan":
			for i in 5:  # a knot of trunks and aerial roots under a wide crown
				var tx := w * (0.3 + 0.1 * i) + rng.randf_range(-2, 2)
				_trunk(cv, tx, int(h * 0.45), h - 1, clampf(w * 0.06, 3.0, 8.0) * (1.4 if i == 2 else 1.0), bark)
			_crown(cv, w / 2.0, h * 0.32, w * 0.5, h * 0.3, leaf, deep, rng)
			for i in int(w * 0.35):
				var sx := int(rng.randf_range(w * 0.1, w * 0.9))
				var sy := int(h * 0.42 + rng.randf_range(0, h * 0.08))
				var ln := int(rng.randf_range(h * 0.15, h * 0.58))
				for k in ln:
					if sy + k < h:
						cv.px(sx, sy + k, bark if k % 5 else _shade(bark, 0.25))
		"willow":
			_trunk(cv, w / 2.0, int(h * 0.4), h - 1, maxf(3.0, w * 0.13), bark)
			_crown(cv, w / 2.0, h * 0.3, w * 0.48, h * 0.26, leaf, deep, rng)
			for i in int(w * 0.8):  # hanging strands
				var sx := int(rng.randf_range(w * 0.08, w * 0.92))
				var sy := int(h * 0.3 + rng.randf_range(0, h * 0.12))
				var ln := int(rng.randf_range(h * 0.18, h * 0.42))
				var c := leaf if i % 3 else _warm(_lit(leaf, 0.18), 0.7)
				for k in ln:
					cv.px(sx + (1 if k > ln * 0.6 and i % 2 == 0 else 0), sy + k, c if k < ln - 1 else deep)
		_:
			var tw := clampf(w * 0.1, 3.0, 9.0)
			_trunk(cv, w / 2.0, int(h * 0.5), h - 1, tw, bark)
			_branches(cv, Vector2(w / 2.0, h * 0.62), -PI / 2.0, h * 0.14, 2, bark, rng)
			_crown(cv, w / 2.0, h * 0.4, w * 0.5, h * 0.36, leaf, deep, rng)
			# a few lit leaves dropping below the crown and roots in the grass
			cv.hline(int(w / 2.0 - tw), int(w / 2.0 + tw), h - 1, _shade(bark, 0.35))


static func _branches(cv: Canvas, p: Vector2, ang: float, ln: float, depth: int, c: Color, rng: RandomNumberGenerator) -> void:
	if depth <= 0 or ln < 2.0:
		return
	var q := p + Vector2(cos(ang), sin(ang)) * ln
	var steps := int(ln)
	for i in steps + 1:
		var t := float(i) / maxf(1.0, steps)
		var pt := p.lerp(q, t)
		cv.px(int(pt.x), int(pt.y), c if depth > 1 or i % 2 == 0 else _lit(c, 0.15))
		if depth >= 4:
			cv.px(int(pt.x) + 1, int(pt.y), _shade(c, 0.2))
	_branches(cv, q, ang - 0.5 - rng.randf() * 0.3, ln * 0.68, depth - 1, c, rng)
	_branches(cv, q, ang + 0.45 + rng.randf() * 0.3, ln * 0.62, depth - 1, c, rng)


static func _conifer(cv: Canvas, w: int, h: int, leaf: Color, deep: Color, bark: Color, snow: bool, rng: RandomNumberGenerator) -> void:
	var tw := maxf(2.0, w * 0.1)
	_trunk(cv, w / 2.0, int(h * 0.6), h - 1, tw, bark)
	var tiers := clampi(h / maxi(7, w / 3), 4, 11)
	var dk := _cool(deep, 0.6)
	var hi := _warm(_lit(leaf, 0.22), 0.7)
	for i in tiers:
		var t := float(i) / float(tiers)
		var cy := h * 0.84 - t * h * 0.78
		var half := w * (0.5 - t * 0.36)
		var th := h * 0.8 / tiers + 4.0
		var cx := w / 2.0 + rng.randf_range(-0.8, 0.8)
		# a drooping tier: dark underside, mid body, lit left flank, ragged hem of needles
		cv.poly(PackedVector2Array([Vector2(cx - half, cy + th * 0.5), Vector2(cx, cy - th * 0.62), Vector2(cx + half, cy + th * 0.5),
			Vector2(cx + half * 0.5, cy + th * 0.62), Vector2(cx - half * 0.5, cy + th * 0.62)]), dk)
		cv.poly(PackedVector2Array([Vector2(cx - half + 1, cy + th * 0.36), Vector2(cx, cy - th * 0.62), Vector2(cx + half - 2, cy + th * 0.3),
			Vector2(cx, cy + th * 0.42)]), leaf)
		cv.poly(PackedVector2Array([Vector2(cx - half + 2, cy + th * 0.3), Vector2(cx - 0.5, cy - th * 0.5), Vector2(cx - half * 0.15, cy + th * 0.2)]), hi)
		for k in int(half * 2):
			var hx := int(cx - half + k)
			if k % 2 == 0:
				cv.px(hx, int(cy + th * 0.5) + (k % 3) - 1, dk)
		if snow:
			cv.poly(PackedVector2Array([Vector2(cx - half * 0.6, cy - th * 0.05), Vector2(cx, cy - th * 0.62), Vector2(cx + half * 0.55, cy - th * 0.08),
				Vector2(cx, cy + th * 0.05)]), Color("eef4f6"))
			cv.hline(int(cx - half * 0.55), int(cx - 1), int(cy - th * 0.08), Color("ffffff"))
			cv.hline(int(cx), int(cx + half * 0.5), int(cy - th * 0.05), Color("b8c8dc"))


## A clump of trees as one prop: three to six trees back to front, the back ones in deeper tone.
static func _grove(cv: Canvas, w: int, h: int, cols: Array, seed: int, kind: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n := clampi(w / 16, 4, 9)
	var spots: Array = []
	for i in n:
		var tw := int(w * rng.randf_range(0.42, 0.6))
		var th := int(h * rng.randf_range(0.6, 0.9))
		if kind == "conifer":
			tw = int(tw * 0.62)
		elif kind == "bamboo":
			tw = int(tw * 0.7)
		var x := int(clampf((float(i) + rng.randf_range(-0.3, 0.3)) / maxf(1.0, n - 1.0), 0.0, 1.0) * (w - tw))
		var back := rng.randf()
		spots.append([x, tw, th, back])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])
	var k := 0
	for s in spots:
		var tw: int = s[1]
		var th: int = s[2]
		var by: int = h - int(float(s[3]) * h * 0.12)
		var sub := Canvas.new(cv.img, cv.o + Vector2i(int(s[0]), by - th))
		var c2 := cols.duplicate()
		if float(s[3]) > 0.5:  # back row: deeper and cooler
			c2[0] = "#" + _cool(_shade(_col(cols, 0, "#3f6a52"), 0.12), 0.5).to_html(false)
		if kind == "bamboo":
			_bamboo(sub, tw, th, c2, seed + k * 13)
		else:
			_tree2(sub, tw, th, c2, seed + k * 13, kind)
		k += 1


static func _bamboo(cv: Canvas, w: int, h: int, cols: Array, seed: int) -> void:
	var leaf := _col(cols, 0, "#6a9a4a")
	var deep := _col(cols, 1, "#4a7038")
	var pale := _col(cols, 2, "#a8c870")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n := maxi(3, w / 4)
	var stalks: Array = []
	for i in n:
		stalks.append([rng.randf_range(2, w - 3), rng.randf_range(h * 0.55, h * 1.0), rng.randf_range(-0.12, 0.12), rng.randf()])
	stalks.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])
	for s in stalks:
		var x0: float = s[0]
		var ln: float = s[1]
		var lean: float = s[2]
		var back := float(s[3]) > 0.55
		var c := _cool(deep, 0.5) if back else leaf
		var node := 5 + int(rng.randf() * 3)
		for k in int(ln):
			var y := h - 1 - k
			var x := int(round(x0 + lean * k))
			var cc := c
			if k % node == 0:
				cc = _shade(c, 0.3)
			elif k % node == 1:
				cc = _lit(c, 0.25)
			cv.px(x, y, cc)
			cv.px(x + 1, y, _shade(cc, 0.18))
			if k > ln * 0.35 and k % node == 2 and rng.randf() < 0.75:
				var dirx := -1 if rng.randf() < 0.5 else 1
				var lc := _warm(pale, 0.5) if not back and dirx < 0 else (deep if back else leaf.lerp(pale, 0.3))
				for j in 4:
					cv.px(x + dirx * (j + 1), y + j / 2, lc)
					cv.px(x + dirx * (j + 1), y + j / 2 + 1, _shade(lc, 0.2))
		# a leafy top
		var tx := int(round(x0 + lean * ln))
		var ty := h - int(ln)
		for j in 5:
			cv.px(tx - 2 + j, ty - (2 - absi(j - 2)), pale if not back else deep)


static func _reeds(cv: Canvas, w: int, h: int, cols: Array, seed: int) -> void:
	var base := _col(cols, 0, "#a8a060")
	var dark := _col(cols, 1, "#7a7040")
	var pale := _col(cols, 2, "#d8c890")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n := maxi(6, w)
	for i in n:
		var x := rng.randf_range(0, w - 1)
		var ln := int(rng.randf_range(h * 0.35, h * 1.0))
		var lean := rng.randf_range(-0.18, 0.18)
		var c := dark if i % 3 == 0 else (base if i % 3 == 1 else _warm(pale, 0.4))
		for k in ln:
			cv.px(int(round(x + lean * k * (float(k) / ln))), h - 1 - k, c if k > 1 else _cool(dark, 0.6))
		if i % 5 == 0 and ln > h * 0.6:  # a cattail head
			var tx := int(round(x + lean * ln))
			cv.rect(tx, h - ln - 1, 2, 3, Color("7a4a30"))
			cv.px(tx, h - ln - 1, Color("a8704a"))
	cv.hline(0, w - 1, h - 1, _cool(dark, 0.7))


static func _bush(cv: Canvas, w: int, h: int, cols: Array, seed: int) -> void:
	var leaf := _col(cols, 0, "#4a8a5a")
	var deep := _col(cols, 1, "#2f6a48")
	var bloom := _col(cols, 2, "#8ac08a")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var rows := 1 if w < h * 2.6 else 2
	for r in rows:
		var cy := h * (0.55 + 0.2 * r) if rows == 2 else h * 0.58
		_crown(cv, w / 2.0, cy, w * 0.5, h * (0.45 if rows == 1 else 0.3), leaf, deep, rng)
	for i in int(w * h / 40.0):
		var x := rng.randi_range(2, w - 3)
		var y := rng.randi_range(2, h - 3)
		var p := Vector2i(x, y) + cv.o
		if cv.img.get_pixelv(p).a > 0.5 and rng.randf() < 0.6:
			cv.px(x, y, bloom)


static func _flowerbed(cv: Canvas, w: int, h: int, cols: Array, seed: int) -> void:
	var a := _col(cols, 0, "#e8a0c0")
	var b := _col(cols, 1, "#c8789a")
	var c := _col(cols, 2, "#f0e080")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	cv.ellipse(w / 2.0, h * 0.6, w * 0.5, h * 0.4, Color("4f7a46"))
	cv.ellipse(w / 2.0 - 1, h * 0.5, w * 0.42, h * 0.3, Color("6a9a52"))
	for i in int(w * h / 10.0):
		var x := rng.randi_range(1, w - 2)
		var y := rng.randi_range(1, h - 2)
		var p := Vector2i(x, y) + cv.o
		if cv.img.get_pixelv(p).a > 0.5:
			var col: Color = [a, b, c, Color("f8f0f0")][rng.randi() % 4]
			cv.px(x, y, col)
			cv.px(x, y + 1, _shade(col, 0.3))


## A faceted boulder or stone spire: lit top facet, mid left face, cool shaded right face, strata, moss on the top.
static func _rock2(cv: Canvas, w: int, h: int, cols: Array, seed: int) -> void:
	var c := _col(cols, 0, "#7a7488")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var tall := h > w * 1.4
	var pts := PackedVector2Array()
	var n := 9
	for i in n:
		var a := PI + TAU * i / n
		var rr := 0.8 + rng.randf() * 0.2
		var cyr := h * 0.6 if not tall else h * 0.52
		var ryr := (h * (0.6 if not tall else 0.5)) if sin(a) < 0.0 else (h - cyr) * 1.1
		var p := Vector2(w / 2.0 + cos(a) * w / 2.0 * rr, cyr + sin(a) * ryr * rr)
		if tall and p.y < h * 0.52:
			p.x = w / 2.0 + (p.x - w / 2.0) * (0.55 + 0.45 * (p.y / (h * 0.52)))
		p.y = clampf(p.y, 0.0, h - 0.5)
		pts.append(p)
	var maxy := 0.0
	for p in pts:
		maxy = maxf(maxy, p.y)
	for i in pts.size():
		pts[i] = pts[i] + Vector2(0, h - 0.5 - maxy)
	cv.poly(pts, c)
	var apex := Vector2(w * rng.randf_range(0.38, 0.5), h * (0.22 if not tall else 0.05))
	var ridge_x := w * rng.randf_range(0.5, 0.62)
	var lit := _warm(_lit(c, 0.22), 0.6)
	var mid := c
	var sh := _cool(_shade(c, 0.28), 0.7)
	for y in h:
		for x in w:
			var p := Vector2i(x, y) + cv.o
			if cv.img.get_pixelv(p).a < 0.5:
				continue
			var top_edge := apex.y + absf(x - apex.x) * (0.35 if not tall else 0.2)
			var col := mid
			if y < top_edge + h * 0.12 and not tall:
				col = lit
			elif x > ridge_x + (y - apex.y) * 0.12:
				col = sh
			elif tall and x < w * 0.3:
				col = lit
			if tall and posmod(y + int(x * 0.3), 11) == 0:
				col = _shade(col, 0.15)
			cv.px(x, y, col)
	for i in 3:  # cracks
		var x := rng.randi_range(w / 4, (3 * w) / 4)
		var y := rng.randi_range(h / 3, (2 * h) / 3)
		for k in rng.randi_range(3, maxi(4, h / 4)):
			var p := Vector2i(x, y) + cv.o
			if cv.img.get_pixelv(p).a > 0.5:
				cv.px(x, y, _shade(c, 0.45))
			x += rng.randi_range(-1, 1)
			y += 1
	if not tall or rng.randf() < 0.5:  # moss and grass on the top
		var moss := Color("6a9a58")
		for i in int(w * 0.8):
			var x := int(apex.x + rng.randf_range(-w * 0.35, w * 0.3))
			var y := int(apex.y + absf(x - apex.x) * 0.3 + rng.randf_range(-1, 2))
			var p := Vector2i(x, y) + cv.o
			if p.x >= 0 and p.y >= 0 and p.x < cv.img.get_width() and p.y < cv.img.get_height() - 2 and cv.img.get_pixelv(p).a > 0.5:
				cv.px(x, y, moss if i % 3 else _warm(moss.lightened(0.2), 0.6))


static func _falls(cv: Canvas, w: int, h: int, cols: Array, seed: int) -> void:
	var water := _col(cols, 0, "#a8d8f0")
	var deep := _col(cols, 1, "#6a98c8")
	var foam := _col(cols, 2, "#ffffff")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var rock := Color("5a5468")
	cv.rect(0, 0, w, h, rock)
	var x0 := int(w * 0.14)
	var x1 := int(w * 0.86)
	for x in range(x0, x1):
		var streak := rng.randf()
		for y in range(0, h - 6):
			var c := deep if streak < 0.35 else water
			if (y + int(streak * 40)) % 17 < 3:
				c = _lit(c, 0.25)
			if streak > 0.9:
				c = foam
			cv.px(x, y, c)
	for x in range(0, w):  # rock edges, lit left
		for y in h:
			if x < x0 and x > x0 - 3:
				cv.px(x, y, _lit(rock, 0.2))
			elif x >= x1 and x < x1 + 2:
				cv.px(x, y, _shade(rock, 0.3))
	for i in int(w * 1.5):  # foam at the foot
		cv.ellipse(rng.randf_range(x0 - 4, x1 + 4), h - rng.randf_range(2, 8), rng.randf_range(1.5, 4), rng.randf_range(1, 2.5), foam if i % 3 else water)


## One section of a dragon kiln climbing a slope: humped brick chambers stepping up to the right, each with a glowing
## stoking hole, a tiled roof strip and a chimney at the top end. cols: [brick, shadow, fire].
static func _kiln(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var brick := _col(cols, 0, "#a85a3a")
	var dark := _col(cols, 1, "#5a2a20")
	var fire := _col(cols, 2, "#ff9a5a")
	var n := maxi(3, w / 24)
	var cw := float(w) / n
	for i in n:
		var x0 := i * cw
		var rise := int(i * (h * 0.35) / n)
		var cy := h - 4 - rise
		var r := cw * 0.55
		cv.ellipse(x0 + cw / 2.0, cy - r * 0.2, r, r * 0.75, brick)
		cv.rect(int(x0), int(cy - r * 0.2), int(cw) + 1, h - int(cy - r * 0.2), brick)
		cv.ellipse(x0 + cw / 2.0 - r * 0.3, cy - r * 0.55, r * 0.35, r * 0.2, _lit(brick, 0.2))
		for y in range(int(cy - r * 0.6), h, 3):
			cv.over(int(x0), int(x0 + cw), y, _shade(brick, 0.14))
		cv.vline(int(x0 + cw) - 1, int(cy - r * 0.3), h - 1, dark)
		cv.ellipse(x0 + cw / 2.0, h - 6.0, 2.5, 2.0, dark)
		cv.ellipse(x0 + cw / 2.0, h - 5.5, 1.5, 1.2, fire)
	var cx := w - 6
	cv.rect(cx, 0, 5, int(h * 0.5), dark)
	cv.vline(cx, 0, int(h * 0.5), _lit(dark, 0.2))
	cv.rect(cx - 1, 0, 7, 2, _shade(dark, 0.2))
	cv.px(cx + 2, 0, fire)


static func _barrels(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var wood := _col(cols, 0, "#8a5a3a")
	var dark := _col(cols, 1, "#5a3a28")
	var top := _col(cols, 2, "#c8a070")
	var bw := maxi(6, w / 3)
	var bh := maxi(8, int(h * 0.6))
	var spots := [[0, h - bh], [bw - 1, h - bh + 1], [bw * 2 - 2, h - bh], [bw / 2, h - bh * 2 + 3]]
	for s in spots:
		var x: int = s[0]
		var y: int = s[1]
		if x + bw > w + 1 or y < 0:
			continue
		cv.rect(x, y + 2, bw, bh - 2, wood)
		cv.vline(x, y + 2, y + bh - 1, _lit(wood, 0.2))
		cv.vline(x + bw - 1, y + 2, y + bh - 1, _shade(wood, 0.3))
		for hy in [y + 3, y + bh - 3]:
			cv.hline(x, x + bw - 1, hy, dark)
		cv.ellipse(x + bw / 2.0, y + 2, bw / 2.0, 2.0, top)
		cv.hline(x + 1, x + bw - 2, y + 1, _lit(top, 0.25))


static func _crates(cv: Canvas, w: int, h: int, cols: Array, seed: int) -> void:
	var wood := _col(cols, 0, "#b08a5a")
	var dark := _col(cols, 1, "#6a4a30")
	var sack := _col(cols, 2, "#d8c8a0")
	var cs := maxi(8, mini(w / 2, h - 2))
	var boxes := [[0, h - cs], [cs - 1, h - cs], [cs / 2, h - cs * 2 + 1]]
	for b in boxes:
		var x: int = b[0]
		var y: int = b[1]
		if x + cs > w or y < 0:
			continue
		cv.rect(x, y, cs, cs, wood)
		cv.rect(x, y, cs, 2, _lit(wood, 0.25))
		cv.rect(x + cs - 2, y + 2, 2, cs - 2, _shade(wood, 0.25))
		cv.hline(x, x + cs - 1, y + cs / 2, dark)
		for k in cs - 2:
			cv.px(x + 1 + k, y + 1 + k * (cs - 3) / maxi(1, cs - 3), dark)
	if w > cs * 2 + 4:  # a sack slumped beside
		cv.ellipse(w - 4.0, h - 3.5, 3.5, 3.5, sack)
		cv.ellipse(w - 5.0, h - 5.0, 1.5, 1.2, _lit(sack, 0.2))
		cv.hline(w - 6, w - 2, h - 7, _shade(sack, 0.3))


static func _planter(cv: Canvas, w: int, h: int, cols: Array, seed: int) -> void:
	var leaf := _col(cols, 0, "#4f8a4a")
	var pot := _col(cols, 1, "#8a5a3a")
	var bloom := _col(cols, 2, "#e8a0c0")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var ph := maxi(4, int(h * 0.3))
	cv.rect(1, h - ph, w - 2, ph, pot)
	cv.rect(0, h - ph, w, 2, _lit(pot, 0.2))
	cv.vline(w - 2, h - ph + 2, h - 1, _shade(pot, 0.3))
	cv.hline(1, w - 2, h - ph / 2, _shade(pot, 0.15))
	if h > w * 1.3:  # a small trimmed tree
		_trunk(cv, w / 2.0, int(h * 0.4), h - ph, 2.0, Color("6a4a32"))
		_crown(cv, w / 2.0, h * 0.3, w * 0.48, h * 0.25, leaf, _shade(leaf, 0.3), rng)
	else:
		_crown(cv, w / 2.0, h - ph - h * 0.18, w * 0.5, h * 0.3, leaf, _shade(leaf, 0.3), rng)
		for i in maxi(3, w / 3):
			cv.px(rng.randi_range(2, w - 3), rng.randi_range(int(h * 0.2), h - ph - 1), bloom)


## An unlit stone lantern (toro): base, post, firebox with a dim warm window, a wide cap, a finial.
static func _stone_lantern(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var st := _col(cols, 0, "#a8a1af")
	var dark := _col(cols, 1, "#5e586a")
	var glow := _col(cols, 2, "#ffcf8a")
	var cx := w / 2
	cv.rect(cx - w / 2 + 1, h - 3, w - 2, 3, st)
	cv.hline(cx - w / 2 + 1, cx + w / 2 - 2, h - 3, _lit(st, 0.2))
	var pw := maxi(2, w / 4)
	cv.rect(cx - pw / 2, int(h * 0.5), pw, h - 3 - int(h * 0.5), st)
	cv.vline(cx + pw / 2 - 1, int(h * 0.5), h - 4, _shade(st, 0.3))
	var bw := maxi(5, int(w * 0.7))
	cv.rect(cx - bw / 2, int(h * 0.3), bw, int(h * 0.2), st)
	cv.rect(cx - bw / 2 + 1, int(h * 0.33), bw - 2, maxi(2, int(h * 0.12)), dark)
	cv.rect(cx - 1, int(h * 0.34), 2, maxi(1, int(h * 0.1)), glow)
	cv.poly(PackedVector2Array([Vector2(0, h * 0.3), Vector2(w / 2.0, h * 0.12), Vector2(w, h * 0.3)]), _lit(st, 0.1))
	cv.hline(0, w - 1, int(h * 0.3), _shade(st, 0.35))
	cv.rect(cx - 1, int(h * 0.04), 2, int(h * 0.1), st)
	cv.px(cx - 1, int(h * 0.04), _lit(st, 0.3))


static func _laundry(cv: Canvas, w: int, h: int, cols: Array, seed: int) -> void:
	var wood := _col(cols, 0, "#6a4a32")
	var a := _col(cols, 1, "#e8e0d0")
	var b := _col(cols, 2, "#8aa8c8")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for x in [1, w - 3]:
		cv.rect(x, 2, 2, h - 2, wood)
		cv.vline(x, 2, h - 1, _lit(wood, 0.2))
	for x in range(3, w - 3):
		var sag := int(round(sin(PI * (x - 3) / float(w - 6)) * 2.0))
		cv.px(x, 3 + sag, _shade(wood, 0.2))
	var x := 5
	var k := 0
	while x < w - 8:
		var cw := rng.randi_range(4, 7)
		var ch := rng.randi_range(5, mini(10, h - 8))
		var col: Color = [a, b, Color("e8a0a0"), Color("d8c870"), a][k % 5]
		var sag := int(round(sin(PI * (x - 3) / float(w - 6)) * 2.0))
		cv.rect(x, 4 + sag, cw, ch, col)
		cv.hline(x, x + cw - 1, 4 + sag, _lit(col, 0.2))
		cv.vline(x + cw - 1, 5 + sag, 3 + sag + ch, _shade(col, 0.2))
		x += cw + rng.randi_range(1, 3)
		k += 1


static func _bench(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var wood := _col(cols, 0, "#8a6040")
	cv.rect(0, h - 6, w, 3, wood)
	cv.hline(0, w - 1, h - 6, _lit(wood, 0.3))
	cv.hline(0, w - 1, h - 4, _shade(wood, 0.3))
	for x in [2, w - 4]:
		cv.rect(x, h - 3, 2, 3, _shade(wood, 0.35))


static func _well(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var st := _col(cols, 0, "#8a8494")
	var dark := _col(cols, 1, "#5e586a")
	var water := _col(cols, 2, "#5a8ab8")
	var wood := Color("6a4a32")
	var ry := maxf(3.0, h * 0.18)
	var cy := h - ry - 3
	cv.rect(1, int(cy), w - 2, h - int(cy) - 1, st)
	for y in range(int(cy) + 2, h - 1, 3):
		cv.over(1, w - 2, y, _shade(st, 0.18))
	cv.ellipse(w / 2.0, cy, w / 2.0 - 1, ry, _lit(st, 0.15))
	cv.ellipse(w / 2.0, cy, w / 2.0 - 3, ry - 1.5, dark)
	cv.ellipse(w / 2.0, cy + 0.5, w / 2.0 - 4, ry - 2.2, water)
	for x in [2, w - 4]:
		cv.rect(x, 2, 2, int(cy) - 1, wood)
	cv.poly(PackedVector2Array([Vector2(-1, 5), Vector2(w / 2.0, 0), Vector2(w + 1, 5), Vector2(w / 2.0, 3)]), Color("8a5a3a"))
	cv.hline(0, w - 1, 5, _shade(Color("8a5a3a"), 0.4))
	cv.vline(w / 2, 5, int(cy) - 3, Color("3a2a20"))
	cv.rect(w / 2 - 1, int(cy) - 4, 3, 3, Color("8a6a48"))


static func _fence(cv: Canvas, w: int, h: int, cols: Array) -> void:
	var wood := _col(cols, 0, "#8a6040")
	var n := maxi(2, w / 8 + 1)
	for i in n:
		var x := int(i * (w - 2) / float(n - 1))
		cv.rect(x, 1, 2, h - 1, wood)
		cv.px(x, 1, _lit(wood, 0.3))
		cv.vline(x + 1, 2, h - 1, _shade(wood, 0.3))
	for ry in [int(h * 0.3), int(h * 0.65)]:
		cv.hline(0, w - 1, ry, wood)
		cv.hline(0, w - 1, ry - 1, _lit(wood, 0.25))
		cv.hline(0, w - 1, ry + 1, _shade(wood, 0.35))
