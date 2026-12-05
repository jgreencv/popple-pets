class_name Backdrop
extends Node2D
## v0.6 environment: the parallax sky behind an area, seen wherever the map has void (x) cells or runs out.
## Lives on a CanvasLayer under the world (so the world's dusk CanvasModulate does not tint it) and draws in screen
## space, shifted by the camera times each layer's parallax. Layers come from the area's `backdrop` list:
##   sky (banded palette sky), clouds (drifting puffs), ridge (seeded mountain line stepped into the haze), image (file).
## Banded colours, not smooth gradients (style bible 8.5).

var layers: Array = []
var sky: Array = []  ## 2-5 colours, top to bottom
var haze := Color("c8a0b8")
var _t := 0.0
var _cam := Vector2.ZERO
var _tex: Dictionary = {}


static func make(area_backdrop: Array, palette: Dictionary) -> Backdrop:
	var b := Backdrop.new()
	b.name = "Backdrop"
	b.layers = area_backdrop if not area_backdrop.is_empty() else [{"kind": "sky"}, {"kind": "clouds", "parallax": 0.03, "drift": 0.2},
		{"kind": "ridge", "seed": 3, "height": 0.42, "haze": 2, "parallax": 0.06}]
	var s: Array = palette.get("sky", ["#2a2450", "#5a4a8a", "#c8789a", "#ffcf8a"])
	b.sky = s.map(func(c: Variant) -> Color: return TerrainTiles.hex(c, Color("5a4a8a")))
	b.haze = TerrainTiles.hex(palette.get("haze", "#c8a0b8"), Color("c8a0b8"))
	return b


func _process(delta: float) -> void:
	_t += delta
	var vp := get_viewport()
	if vp:
		var ct := vp.get_canvas_transform()
		_cam = -ct.origin / maxf(0.01, ct.get_scale().x)
	queue_redraw()


func _draw() -> void:
	var size := get_viewport_rect().size
	for l in layers:
		if not l is Dictionary:
			continue
		match String(l.get("kind", "")):
			"sky": _draw_sky(size)
			"clouds": _draw_clouds(size, l)
			"ridge": _draw_ridge(size, l)
			"image": _draw_image(size, l)


func _draw_sky(size: Vector2) -> void:
	if sky.is_empty():
		return
	var bands := 12
	for i in bands:
		var t := float(i) / (bands - 1)
		var f := t * (sky.size() - 1)
		var a := int(floor(f))
		var c: Color = (sky[a] as Color).lerp(sky[mini(a + 1, sky.size() - 1)], f - a)
		draw_rect(Rect2(0, size.y * i / bands, size.x, ceilf(size.y / bands) + 1), c)


func _draw_clouds(size: Vector2, l: Dictionary) -> void:
	var par := float(l.get("parallax", 0.03))
	var drift := float(l.get("drift", 0.2)) * 12.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(l.get("seed", 11))
	var col := haze.lerp(Color.WHITE, 0.35)
	col.a = 0.55
	var span := size.x + 260.0
	for i in 9:
		var bx := rng.randf() * span
		var by := size.y * (0.08 + rng.randf() * 0.4)
		var w := 40.0 + rng.randf() * 70.0
		var x := fposmod(bx - _cam.x * par + _t * drift * (0.6 + rng.randf() * 0.6), span) - 130.0
		var y := by - _cam.y * par * 0.5
		for k in 4:
			var cx := x + (k - 1.5) * w * 0.28
			var r := w * (0.22 + 0.08 * (1 - absf(k - 1.5) / 1.5))
			_puff(Vector2(cx, y - r * 0.3), r, col)
		draw_rect(Rect2(x - w * 0.55, y - 2, w * 1.1, 4).abs(), Color(col, col.a * 0.8))


func _puff(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := TAU * i / 10.0
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * 0.6))
	draw_colored_polygon(pts, col)


## Mountain ridges on the horizon: `haze` steps from far (pale, high) to near (deeper, lower), each with its own
## parallax. They sit in the upper half of the screen (a top-down map can show void anywhere, so the backdrop is
## anchored to the screen, not the map); below them a banded mist fades into the haze colour.
func _draw_ridge(size: Vector2, l: Dictionary) -> void:
	var seed := int(l.get("seed", 1))
	var height := clampf(float(l.get("height", 0.4)), 0.1, 0.9)
	var steps := clampi(int(l.get("haze", 2)) + 1, 1, 4)
	var par := float(l.get("parallax", 0.06))
	var deep: Color = sky[1] if sky.size() > 1 else Color("5a4a8a")
	var lift := clampf(-_cam.y * par * 0.05, -12.0, 12.0)
	var horizon := size.y * 0.5
	for s in steps:
		var k := float(s) / maxf(1.0, steps - 1)
		var col := haze.lerp(deep, 0.15 + 0.45 * k)
		var top := horizon - size.y * height * 0.45 * (1.0 - 0.45 * k) + lift
		var p := par * (1.0 + k * 1.5)
		var amp := size.y * height * (0.1 + 0.05 * k)
		var pts := PackedVector2Array()
		pts.append(Vector2(0, size.y))
		var step := 6.0
		var x := 0.0
		while x <= size.x + step:
			var wx := x + _cam.x * p + s * 137.0
			var n := sin(wx * 0.011 + seed) * 0.5 + sin(wx * 0.027 + seed * 2.3) * 0.32 + sin(wx * 0.067 + seed * 5.1) * 0.18
			pts.append(Vector2(x, roundf(top + n * amp)))
			x += step
		pts.append(Vector2(size.x + step, size.y))
		draw_colored_polygon(pts, col)
		for i in range(1, pts.size() - 2):  # a lit rim on each ridge line
			draw_line(pts[i], pts[i + 1], col.lightened(0.12), 1.0)
		# the mist that hides each ridge's foot
		var mist := haze
		for b in 4:
			mist.a = 0.16 + 0.1 * b
			draw_rect(Rect2(0, top + amp * 0.6 + b * 6.0, size.x, size.y), mist)
	var low := haze.lerp(sky[-1] if not sky.is_empty() else haze, 0.35)
	for b in 5:
		low.a = 0.2 + 0.16 * b
		draw_rect(Rect2(0, size.y * (0.62 + b * 0.07), size.x, size.y), low)


func _draw_image(size: Vector2, l: Dictionary) -> void:
	var f := String(l.get("file", ""))
	if f == "" or not ResourceLoader.exists(f):
		return
	if not _tex.has(f):
		_tex[f] = load(f)
	var tex: Texture2D = _tex[f]
	var par := float(l.get("parallax", 0.1))
	var sc := size.y / tex.get_height()
	var w := tex.get_width() * sc
	var x0 := -fposmod(_cam.x * par, w)
	var x := x0
	while x < size.x:
		draw_texture_rect(tex, Rect2(x, 0, w, size.y), false)
		x += w
