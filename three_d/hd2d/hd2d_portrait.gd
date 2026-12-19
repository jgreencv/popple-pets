class_name HD2DPortrait
extends TextureRect
## The character creator's portrait: a 48 x 48 pixel bust drawn in code from an HD2DLook (skin, hairstyle and hair
## colour, eyes and eye colour, race trait, class colours on the shoulders), shown at 2x with hard pixels.
## Hairstyles follow the same eight names as the sprite overlays; eyes only read at this size.

const N := 48

var _img: Image


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stretch_mode = TextureRect.STRETCH_SCALE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE


func show_look(l: HD2DLook) -> void:
	texture = ImageTexture.create_from_image(draw_look(l))


static func draw_look(l: HD2DLook) -> Image:
	var skin: Color = HD2DLook.SKINS[l.skin]
	var hc: Color = HD2DLook.HAIR_COLORS[l.hair_color]
	var ec: Color = HD2DLook.EYE_COLORS[l.eye_color]
	var pc: Color = HD2DLook.PATH_COLORS.get(l.path, Color("b5473a"))
	var back := _blank()
	var body := _blank()
	var front := _blank()
	# --- behind the head: long hair, ponytail, race plumes and cloaks
	match l.hair:
		4:  # long
			_rect(back, 11, 18, 26, 24, hc)
		6:  # bob
			_rect(back, 12, 18, 24, 16, hc)
		3:  # ponytail
			_disc(back, 37, 26, 4, 5, hc)
			_rect(back, 35, 28, 4, 12, hc)
	if l.race == "sagiri":
		for i in 9:
			back.set_pixel(30 + i, 9 - i / 3, Color("1c1a22"))
			back.set_pixel(30 + i, 10 - i / 3, Color("1c1a22"))
	if l.race == "yomayu":
		_disc(back, 24, 46, 22, 9, Color("c9b6e8"))
	# --- body: shoulders, neck, head, ears
	_disc(body, 24, 47, 17, 10, pc)
	_rect(body, 19, 37, 10, 3, pc.darkened(0.25))
	_rect(body, 20, 31, 8, 7, skin.darkened(0.12))
	var ear := 3 if l.race != "rillkin" else 5
	_disc(body, 13, 24, 2, ear, skin)
	_disc(body, 35, 24, 2, ear, skin)
	if l.race == "rillkin":
		_disc(body, 11, 21, 2, 3, skin.lerp(Color("6fc2c9"), 0.35))
		_disc(body, 37, 21, 2, 3, skin.lerp(Color("6fc2c9"), 0.35))
	_disc(body, 24, 23, 10, 11, skin)
	for y in range(26, 34):  # jaw shade
		for x in range(15, 34):
			if body.get_pixel(x, y).a > 0 and (x > 30 or y > 31):
				body.set_pixel(x, y, skin.darkened(0.12))
	if l.race == "iwabe":
		for p in [[12, 40], [15, 38], [33, 38], [36, 40], [20, 41], [28, 41]]:
			_disc(body, p[0], p[1], 3, 2, Color("5f8a3e"))
	_eyes(body, l.eyes, ec, hc, skin)
	_mouth(body, l.eyes, skin)
	body.set_pixel(24, 27, skin.darkened(0.22))
	# --- in front: the hair over the head, buns, antennae
	_hair_front(front, l.hair, hc)
	if l.race == "yomayu":
		for i in 7:
			front.set_pixel(19 - i / 2, 9 - i, Color("2a2238"))
			front.set_pixel(29 + i / 2, 9 - i, Color("2a2238"))
		_disc(front, 16, 2, 1, 1, Color("ffd36b"))
		_disc(front, 32, 2, 1, 1, Color("ffd36b"))
	_shade_hair(back, hc)
	_shade_hair(front, hc)
	var out := _blank()
	for layer in [back, body, front]:
		out.blend_rect(layer, Rect2i(0, 0, N, N), Vector2i.ZERO)
	_outline(out, Color("1a1220"))
	return out


static func _blank() -> Image:
	var i := Image.create(N, N, false, Image.FORMAT_RGBA8)
	i.fill(Color(0, 0, 0, 0))
	return i


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(maxi(0, y), mini(N, y + h)):
		for xx in range(maxi(0, x), mini(N, x + w)):
			img.set_pixel(xx, yy, c)


static func _disc(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in range(int(cy - ry - 1), int(cy + ry + 2)):
		for x in range(int(cx - rx - 1), int(cx + rx + 2)):
			if x < 0 or y < 0 or x >= N or y >= N:
				continue
			var dx := (x - cx) / maxf(0.5, rx)
			var dy := (y - cy) / maxf(0.5, ry)
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, c)


static func _hair_front(img: Image, style: int, hc: Color) -> void:
	# the cap over the top of the head, then each style's fringe and shapes
	_disc(img, 24, 17, 11, 8, hc)
	for y in range(17, 22):  # clear the face below the hairline
		for x in range(16, 33):
			img.set_pixel(x, y, Color(0, 0, 0, 0))
	match style:
		0:  # tousled: uneven tufts
			for p in [[16, 18, 3], [20, 19, 3], [25, 18, 3], [29, 19, 3], [32, 18, 2]]:
				_rect(img, p[0], p[1], 3, p[2], hc)
			_disc(img, 31, 9, 3, 2, hc)
		1:  # spiky
			for s in [[14, 12], [19, 7], [24, 5], [29, 7], [34, 12]]:
				for k in 6:
					_rect(img, s[0] - k / 2, s[1] + k, 1 + k, 1, hc)
			for x in range(16, 33, 3):
				_rect(img, x, 18, 2, 3, hc)
		2:  # short crop
			_rect(img, 16, 17, 17, 2, hc)
		3:  # ponytail: neat, pulled back
			_rect(img, 16, 17, 17, 2, hc)
			_rect(img, 33, 19, 2, 5, hc)
		4:  # long: centre part, falls past the cheeks
			_rect(img, 14, 17, 3, 18, hc)
			_rect(img, 32, 17, 3, 18, hc)
			_rect(img, 17, 17, 6, 3, hc)
			_rect(img, 26, 17, 6, 3, hc)
		5:  # twin buns
			_disc(img, 14, 10, 4, 4, hc)
			_disc(img, 34, 10, 4, 4, hc)
			_rect(img, 16, 17, 17, 3, hc)
		6:  # bob: straight fringe, sides to the jaw
			_rect(img, 15, 17, 19, 4, hc)
			_rect(img, 13, 20, 4, 13, hc)
			_rect(img, 32, 20, 4, 13, hc)
		7:  # swept fringe over one eye
			for y in range(17, 25):
				_rect(img, 14, y, 6 + (24 - y), 1, hc)


static func _shade_hair(img: Image, hc: Color) -> void:
	var lite := hc.lightened(0.28)
	var dark := hc.darkened(0.32)
	var src := img.duplicate() as Image
	for y in N:
		for x in N:
			if src.get_pixel(x, y).a == 0:
				continue
			var up := y > 0 and src.get_pixel(x, y - 1).a > 0
			var down := y < N - 1 and src.get_pixel(x, y + 1).a > 0
			if not up and x < 30:
				img.set_pixel(x, y, lite)
			elif not down:
				img.set_pixel(x, y, dark)


static func _eyes(img: Image, style: int, ec: Color, hc: Color, skin: Color) -> void:
	var white := Color("f6f2ea")
	var lash := Color("221822")
	for ex in [19, 29]:
		match style:
			0:  # round
				_rect(img, ex - 1, 23, 3, 3, ec)
				img.set_pixel(ex - 1, 23, white)
				_rect(img, ex - 1, 22, 3, 1, lash)
			1:  # bright: taller, two highlights
				_rect(img, ex - 1, 22, 3, 4, ec)
				img.set_pixel(ex - 1, 22, white)
				img.set_pixel(ex + 1, 24, white)
				_rect(img, ex - 2, 21, 5, 1, lash)
			2:  # sharp: narrow and angled
				_rect(img, ex - 1, 24, 3, 2, ec)
				_rect(img, ex - 2, 23, 5, 1, lash)
				img.set_pixel(ex + (2 if ex > 24 else -2), 22, lash)
			3:  # sleepy: half lid
				_rect(img, ex - 1, 24, 3, 1, ec)
				_rect(img, ex - 2, 23, 5, 1, lash)
				_rect(img, ex - 1, 22, 3, 1, skin.darkened(0.15))
			4:  # kind: round, soft brow low
				_rect(img, ex - 1, 23, 3, 3, ec)
				img.set_pixel(ex, 23, white)
				_rect(img, ex - 1, 22, 3, 1, lash)
			5:  # smiling: closed arcs
				img.set_pixel(ex - 1, 24, lash)
				img.set_pixel(ex, 23, lash)
				img.set_pixel(ex + 1, 24, lash)
		# brows in the hair colour
		var by := 20 if style != 4 else 21
		_rect(img, ex - 2, by, 4, 1, hc.darkened(0.2))


static func _mouth(img: Image, eye_style: int, skin: Color) -> void:
	var m := skin.darkened(0.42)
	if eye_style == 5 or eye_style == 4:
		img.set_pixel(22, 29, m)
		_rect(img, 23, 30, 3, 1, m)
		img.set_pixel(26, 29, m)
	else:
		_rect(img, 22, 30, 4, 1, m)


static func _outline(img: Image, c: Color) -> void:
	var src := img.duplicate() as Image
	for y in N:
		for x in N:
			if src.get_pixel(x, y).a > 0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < N and q.y < N and src.get_pixel(q.x, q.y).a > 0:
					img.set_pixel(x, y, c)
					break
