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


const PIX := 3.0  ## backdrop art pixel (screen px): chunky enough to read as painted pixel art at any zoom


func _q(v: float) -> float:
	return floorf(v / PIX) * PIX


## Banded sky with dithered seams between bands, a low sun with stepped halo rings.
func _draw_sky(size: Vector2) -> void:
	if sky.is_empty():
		return
	var bands := 14
	var bh := ceilf(size.y / bands / PIX) * PIX
	var prev := Color.BLACK
	for i in bands:
		var t := float(i) / (bands - 1)
		var f := t * (sky.size() - 1)
		var a := int(floor(f))
		var c: Color = (sky[a] as Color).lerp(sky[mini(a + 1, sky.size() - 1)], f - a)
		var y := i * bh
		draw_rect(Rect2(0, y, size.x, bh + 1), c)
		if i > 0:  # a checker row of the band above, so seams read as dither, not stripes
			var x := 0.0
			var k := 0
			while x < size.x:
				if k % 2 == 0:
					draw_rect(Rect2(x, y, PIX, PIX), prev)
				x += PIX
				k += 1
		prev = c
	# the sun, low over the far range, with stepped halos
	var sun := Vector2(size.x * 0.68 - _cam.x * 0.01, size.y * 0.36)
	var warm: Color = sky[-1]
	for r in [[70.0, 0.1], [48.0, 0.16], [32.0, 0.24]]:
		_disc(sun, r[0], Color(warm.lightened(0.2), r[1]))
	_disc(sun, 16.0, warm.lightened(0.55))
	_disc(sun, 11.0, Color(1.0, 0.97, 0.88))


func _disc(c: Vector2, r: float, col: Color) -> void:
	var y := -r
	while y <= r:
		var hw := _q(sqrt(maxf(0.0, r * r - y * y)))
		draw_rect(Rect2(_q(c.x) - hw, _q(c.y + y), hw * 2.0, PIX), col)
		y += PIX


## Pixel clouds: stacked rounded bands, lit warm on top, shaded cool underneath, drifting at their own speed.
func _draw_clouds(size: Vector2, l: Dictionary) -> void:
	var par := float(l.get("parallax", 0.03))
	var drift := float(l.get("drift", 0.2)) * 12.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(l.get("seed", 11))
	var top_col: Color = (sky[-1] as Color).lerp(Color.WHITE, 0.45) if not sky.is_empty() else Color.WHITE
	var mid_col := haze.lerp(Color.WHITE, 0.3)
	var low_col := haze.lerp(sky[1] if sky.size() > 1 else haze, 0.45)
	var span := size.x + 400.0
	for i in 8:
		var bx := rng.randf() * span
		var by := size.y * (0.06 + rng.randf() * 0.34)
		var w := 90.0 + rng.randf() * 150.0
		var x := fposmod(bx - _cam.x * par + _t * drift * (0.6 + rng.randf() * 0.6), span) - 200.0
		var y := _q(by - _cam.y * par * 0.5)
		var rows := 3 + rng.randi() % 3
		for r in rows:
			# each row narrower toward the top, offset a little, so the cloud has a lumpy crown
			var k := float(r) / rows
			var rw := _q(w * (1.0 - k * 0.55) * (0.85 + rng.randf() * 0.3))
			var rx := _q(x + (w - rw) * (0.5 + rng.randf_range(-0.2, 0.2)))
			var ry := y - r * PIX * 3.0
			var c := low_col if r == 0 else (mid_col if r < rows - 1 else top_col)
			draw_rect(Rect2(rx, ry, rw, PIX * 3.0), Color(c, 0.9))
			draw_rect(Rect2(rx + PIX, ry - PIX, rw - PIX * 2.0, PIX), Color(top_col if r >= rows - 2 else mid_col, 0.9))
		draw_rect(Rect2(_q(x + w * 0.1), y + PIX * 3.0, _q(w * 0.8), PIX), Color(low_col.darkened(0.1), 0.6))


## Mountain ridges on the horizon, `haze` steps from far to near, each with its own parallax. The farthest step is a
## snow-capped range with lit and shaded faces; nearer steps are forested ridges with a tree-top fringe, and a few
## carry a distant pagoda with lit windows. Mist bands hide each ridge's foot. Drawn in PIX columns.
func _draw_ridge(size: Vector2, l: Dictionary) -> void:
	var seed := int(l.get("seed", 1))
	var height := clampf(float(l.get("height", 0.4)), 0.1, 0.9)
	var steps := clampi(int(l.get("haze", 2)) + 1, 1, 4)
	var par := float(l.get("parallax", 0.06))
	var deep: Color = sky[1] if sky.size() > 1 else Color("5a4a8a")
	var warm: Color = sky[-1] if not sky.is_empty() else Color("ffcf8a")
	var lift := clampf(-_cam.y * par * 0.05, -12.0, 12.0)
	var horizon := size.y * 0.5
	var first := layers.find(l) == _first_ridge()
	for s in steps:
		var k := float(s) / maxf(1.0, steps - 1)
		var col := haze.lerp(deep, 0.12 + 0.5 * k)
		var top := horizon - size.y * height * 0.45 * (1.0 - 0.45 * k) + lift
		var p := par * (1.0 + k * 1.5)
		var amp := size.y * height * (0.1 + 0.05 * k)
		var peaks := first and s == 0
		if peaks:
			amp = size.y * height * 0.34
			top += amp * 0.15
		var lit := col.lerp(warm, 0.35).lightened(0.08)
		var shade := col.lerp(deep, 0.3).darkened(0.06)
		var snow := Color(0.96, 0.95, 1.0).lerp(warm, 0.18)
		var x := 0.0
		while x <= size.x + PIX:
			var wx := x + _cam.x * p + s * 137.0
			var n := _ridge_n(wx, seed, peaks)
			var slope := _ridge_n(wx + 4.0, seed, peaks) - _ridge_n(wx - 4.0, seed, peaks)
			var y := _q(top - n * amp)
			var face := lit if slope > 0.004 else (shade if slope < -0.004 else col)
			draw_rect(Rect2(x, y, PIX, size.y - y), col)
			if peaks:
				# lit and shaded faces down from the crest, a snow cap on the high peaks
				draw_rect(Rect2(x, y, PIX, _q(amp * 0.45)), face)
				if n > 0.45:
					draw_rect(Rect2(x, y, PIX, _q((n - 0.45) * amp * 0.8) + PIX), snow if slope >= 0.0 else snow.lerp(shade, 0.4))
			else:
				if slope > 0.004:
					draw_rect(Rect2(x, y, PIX, PIX), Color(lit, 0.7))
				# rounded tree crowns along the nearer ridges (clusters of ~4 columns)
				if s >= 1:
					var cell := int(floor(wx / (PIX * 4.0)))
					var j := int(fposmod(wx / PIX, 4.0))
					var th := float(1 + (absi(cell * 7919) % 3)) * PIX
					var prof: float = 1.0 if j == 1 or j == 2 else 0.5
					draw_rect(Rect2(x, y - _q(th * prof + PIX), PIX, _q(th * prof + PIX)), col.darkened(0.04))
			x += PIX
		# a far pagoda on the middle ridges, with warm windows
		if first and s == steps - 1 and steps > 1:
			var px := fposmod(seed * 311.0 - _cam.x * p, size.x + 300.0) - 150.0
			var wx2 := px + _cam.x * p + s * 137.0
			var n2 := sin(wx2 * 0.011 + seed) * 0.5 + sin(wx2 * 0.027 + seed * 2.3) * 0.32 + sin(wx2 * 0.067 + seed * 5.1) * 0.18
			var base := _q(top - n2 * amp) + PIX * 2.0
			var pc := col.darkened(0.12)
			for t in 4:
				var tw := _q(30.0 - t * 6.0)
				var ty := base - (t + 1) * PIX * 5.0
				draw_rect(Rect2(_q(px) - tw / 2.0 - PIX, ty, tw + PIX * 2.0, PIX), pc)
				draw_rect(Rect2(_q(px) - tw / 2.0 + PIX, ty + PIX, tw - PIX * 2.0, PIX * 4.0), pc)
				draw_rect(Rect2(_q(px) - PIX, ty + PIX * 2.0, PIX, PIX), Color(warm.lightened(0.3), 0.9))
			draw_rect(Rect2(_q(px) - PIX * 0.5, base - PIX * 23.0, PIX, PIX * 3.0), pc)
		# the mist that hides each ridge's foot
		var mist := haze
		for b in 4:
			mist.a = 0.16 + 0.1 * b
			draw_rect(Rect2(0, _q(top + amp * 0.6 + b * 6.0), size.x, size.y), mist)
	var low := haze.lerp(sky[-1] if not sky.is_empty() else haze, 0.35)
	for b in 5:
		low.a = 0.2 + 0.16 * b
		draw_rect(Rect2(0, _q(size.y * (0.62 + b * 0.07)), size.x, size.y), low)


func _ridge_n(wx: float, seed: int, peaks: bool) -> float:
	if peaks:  # a few big folded peaks
		return 1.0 - absf(sin(wx * 0.0042 + seed)) * 0.8 - absf(sin(wx * 0.011 + seed * 2.3)) * 0.3 + sin(wx * 0.031 + seed) * 0.05
	return sin(wx * 0.007 + seed) * 0.55 + sin(wx * 0.019 + seed * 2.3) * 0.3 + sin(wx * 0.043 + seed * 5.1) * 0.15


func _first_ridge() -> int:
	for i in layers.size():
		if layers[i] is Dictionary and String(layers[i].get("kind", "")) == "ridge":
			return i
	return -1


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
