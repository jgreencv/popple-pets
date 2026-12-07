class_name GroundDetail
extends Node2D
## v0.6 environment (compiler pass): the painted detail over an area's flat ground tiles, one node per 16 x 16 cell
## chunk (AreaRuntime culls them with the prop chunks). Drawn once in _draw from the cell grid and the town palette,
## all in whole art pixels (2 world units), so it stays crisp:
##   - broad light and shade patches from two octaves of value noise (the ground reads as painted, not one flat tone),
##   - ragged edges where two kinds of ground meet (grass grows over paths, dirt spills onto stone),
##   - small things per kind: grass tufts and flowers in the town's accent colour, pebbles and ruts on dirt, worn
##     slabs, cracks and moss on stone, sprouts on fields.
## Purely visual: no collision, no data keys. Seeded by cell, so an area always looks the same.

const TILE := 32
const PX := 2.0  ## one art pixel
const RANK := {"b": 0, "s": 1, "r": 2, "d": 3, "f": 4, "g": 5}  ## higher grows over lower at a shared edge

var lay: AreaLayout
var tiles: TerrainTiles
var cell0 := Vector2i.ZERO
var cells := 16
var accent := Color("ffd27a")
var accent2 := Color("f4f0e8")
var salt := 0


static func make(p_lay: AreaLayout, p_tiles: TerrainTiles, p_cell0: Vector2i, p_cells: int, pal: Dictionary, p_salt: int) -> GroundDetail:
	var g := GroundDetail.new()
	g.lay = p_lay
	g.tiles = p_tiles
	g.cell0 = p_cell0
	g.cells = p_cells
	g.salt = p_salt
	var slots: Dictionary = pal.get("slots", {}) if pal.get("slots") is Dictionary else {}
	g.accent = TerrainTiles.hex(slots.get("cloth", pal.get("light", "#ffd27a")), Color("ffd27a")).lightened(0.25)
	g.accent2 = TerrainTiles.hex(pal.get("light", "#fff0c8"), Color("fff0c8")).lightened(0.4)
	g.set_meta(&"rect", Rect2(Vector2(p_cell0) * TILE, Vector2.ONE * p_cells * TILE))
	return g


static func _h(x: int, y: int, s: int) -> int:
	var v := (x * 374761393 + y * 668265263 + s * 2147483647) & 0x7fffffff
	v = ((v ^ (v >> 13)) * 1274126177) & 0x7fffffff
	return v ^ (v >> 16)


static func _r(x: int, y: int, s: int) -> float:
	return float(_h(x, y, s) % 10000) / 10000.0


## Smooth value noise in 0..1.
static func noise(x: float, y: float, s: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var fx := x - xi
	var fy := y - yi
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := lerpf(_r(xi, yi, s), _r(xi + 1, yi, s), fx)
	var b := lerpf(_r(xi, yi + 1, s), _r(xi + 1, yi + 1, s), fx)
	return lerpf(a, b, fy)


## The broad patch value at a point in cells (two octaves), about 0..1 around 0.5.
func patch(x: float, y: float) -> float:
	return noise(x / 9.0, y / 7.0, salt) * 0.65 + noise(x / 3.1, y / 2.7, salt + 7) * 0.35


func _px(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(x, y, w, h), c)


func _draw() -> void:
	if lay == null or tiles == null:
		return
	for cy in range(cell0.y, mini(lay.h, cell0.y + cells)):
		for cx in range(cell0.x, mini(lay.w, cell0.x + cells)):
			var code := lay.code_at(cx, cy)
			if not RANK.has(code):
				continue
			_patches(cx, cy, code)
			_edges(cx, cy, code)
			_things(cx, cy, code)


## Light and shade in 16-unit blocks, banded (two steps each way) so it reads as brushwork, not a gradient. The lit
## band leans warm (gold) and the shaded band leans cool (blue-violet), so a field carries three hues, not one.
func _patches(cx: int, cy: int, code: String) -> void:
	if code == "b":
		return
	var t := tiles.tones(code)
	var shade: Color = TerrainTiles.cool(t[1], 0.8)
	var light: Color = TerrainTiles.warm(t[2], 0.9)
	var k := 1.0 if code == "g" or code == "f" else 0.75
	for qy in 2:
		for qx in 2:
			var n := patch(cx + qx * 0.5 + 0.25, cy + qy * 0.5 + 0.25)
			var x := (cx + qx * 0.5) * TILE
			var y := (cy + qy * 0.5) * TILE
			var a := 0.0
			var col := light
			if n > 0.68:
				a = 0.34
			elif n > 0.58:
				a = 0.18
			elif n < 0.32:
				a = 0.42
				col = shade
			elif n < 0.42:
				a = 0.22
				col = shade
			if a > 0.0:
				_px(x, y, 16, 16, Color(col, a * k))
			# a broken rim: stray art pixels of the neighbouring band, so the blocks do not read as squares
			var hh := _h(cx * 2 + qx, cy * 2 + qy, salt + 3)
			if n > 0.5 and n <= 0.58:
				_px(x + (hh % 6) * PX, y + ((hh >> 4) % 6) * PX, 3 * PX, PX, Color(light, 0.22 * k))
				_px(x + ((hh >> 8) % 6) * PX, y + ((hh >> 12) % 7) * PX, 2 * PX, PX, Color(light, 0.22 * k))
			elif n >= 0.42 and n < 0.5:
				_px(x + (hh % 6) * PX, y + ((hh >> 4) % 6) * PX, 3 * PX, PX, Color(shade, 0.28 * k))
				_px(x + ((hh >> 8) % 6) * PX, y + ((hh >> 12) % 7) * PX, 2 * PX, PX, Color(shade, 0.28 * k))


## Where a higher-ranked ground touches this cell, it grows a ragged lip into it.
func _edges(cx: int, cy: int, code: String) -> void:
	var my := int(RANK[code])
	var x0 := float(cx * TILE)
	var y0 := float(cy * TILE)
	var sides := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for si in 4:
		var d: Vector2i = sides[si]
		var other := lay.code_at(cx + d.x, cy + d.y)
		if not RANK.has(other) or int(RANK[other]) <= my:
			continue
		var t := tiles.tones(other)
		var base: Color = t[0]
		var dark: Color = t[1]
		for i in 8:  # 8 slots of 2 art pixels along the edge
			var hh := _h(cx * 8 + i, cy * 8 + si, salt + 11)
			var depth := float(hh % 4) * PX  # 0..3 art pixels deep
			if depth <= 0.0:
				continue
			var along := i * 4.0
			var c := base if (hh >> 5) % 3 != 0 else dark
			if si == 0:  # the higher ground's lip throws a soft shadow onto this cell
				_px(x0 + along, y0 + depth, 4, PX, Color(0.1, 0.06, 0.16, 0.22))
			match si:
				0: _px(x0 + along, y0, 4, depth, c)
				2: _px(x0 + along, y0 + TILE - depth, 4, depth, c)
				1: _px(x0 + TILE - depth, y0 + along, depth, 4, c)
				3: _px(x0, y0 + along, depth, 4, c)


## How many cells (up to 4) this stone cell lies from the nearest non-stone cell: plazas get paving patterns inside.
func _depth_in(cx: int, cy: int, code: String) -> int:
	for r in range(1, 5):
		for d in range(-r, r + 1):
			if lay.code_at(cx + d, cy - r) != code or lay.code_at(cx + d, cy + r) != code \
					or lay.code_at(cx - r, cy + d) != code or lay.code_at(cx + r, cy + d) != code:
				return r - 1
	return 4


## Big plazas: borders of long kerb stones every few cells (paving "rugs"), a lighter worn walk line, and round
## inlaid medallions in the town accent where the plaza is deepest. Breaks a 30-cell stone field into a laid square.
func _plaza(cx: int, cy: int) -> void:
	var dep := _depth_in(cx, cy, "s")
	if dep < 2:
		return
	var t := tiles.tones("s")
	var base: Color = t[0]
	var shade: Color = t[1]
	var light: Color = t[2]
	var x0 := float(cx * TILE)
	var y0 := float(cy * TILE)
	var kerb := TerrainTiles.warm(light, 0.6)
	var bx := posmod(cx + salt, 7) == 0
	var by := posmod(cy + salt / 3, 5) == 0
	# paving panels between the kerb bands alternate warm and cool, so a big square reads as laid in sections
	var pnx := floori(float(cx + salt) / 7.0)
	var pny := floori(float(cy + salt / 3) / 5.0)
	if posmod(pnx + pny, 2) == 0:
		_px(x0, y0, TILE, TILE, Color(TerrainTiles.warm(light, 1.0), 0.3))
	else:
		_px(x0, y0, TILE, TILE, Color(TerrainTiles.cool(shade, 1.0), 0.26))
	if bx:  # a north-south band of long kerb stones
		_px(x0 + 10, y0, 12, TILE, Color(kerb, 0.9))
		_px(x0 + 10, y0, PX, TILE, Color(shade.darkened(0.3), 0.85))
		_px(x0 + 20, y0, PX, TILE, Color(shade.darkened(0.3), 0.85))
		_px(x0 + 12, y0, PX, TILE, Color(light.lightened(0.2), 0.6))
		_px(x0 + 12, y0 + 14, 8, PX, Color(shade.darkened(0.2), 0.6))
	if by:
		_px(x0, y0 + 10, TILE, 12, Color(kerb, 0.9))
		_px(x0, y0 + 10, TILE, PX, Color(shade.darkened(0.3), 0.85))
		_px(x0, y0 + 20, TILE, PX, Color(shade.darkened(0.3), 0.85))
		_px(x0, y0 + 12, TILE, PX, Color(light.lightened(0.2), 0.6))
		_px(x0 + 14, y0 + 12, PX, 8, Color(shade.darkened(0.2), 0.6))
	if bx and by:  # a small square stone at the crossing
		_px(x0 + 10, y0 + 10, 12, 12, Color(accent.darkened(0.2), 0.5))
		_px(x0 + 12, y0 + 12, 8, 8, Color(light, 0.6))
	# a medallion: concentric rings, a cross of accent inlay; drawn from the centre cell over its neighbours
	if dep >= 3 and posmod(cx + salt, 14) == 7 and posmod(cy + salt / 3, 10) == 5:
		var c := Vector2(x0 + 16, y0 + 16)
		for ring in [[58.0, Color(shade.darkened(0.25), 0.55)], [54.0, Color(kerb, 0.6)], [44.0, Color(base.lerp(shade, 0.3), 0.55)],
				[40.0, Color(accent, 0.45)], [30.0, Color(light, 0.5)], [14.0, Color(accent.darkened(0.15), 0.6)], [8.0, Color(light, 0.8)]]:
			_disc(c, ring[0], ring[1])
		for i in 8:
			var ang := TAU * i / 8.0
			var p := c + Vector2(cos(ang), sin(ang) * 0.6) * 35.0
			_px(roundf(p.x / PX) * PX - 2, roundf(p.y / PX) * PX - 2, 4, 4, Color(shade.darkened(0.3), 0.6))


## A pixel disc squashed to the 3/4 view (ellipse 1 : 0.6), in whole art pixels.
func _disc(c: Vector2, r: float, col: Color) -> void:
	var ry := r * 0.6
	var y := -ry
	while y <= ry:
		var hw := r * sqrt(maxf(0.0, 1.0 - (y / ry) * (y / ry)))
		hw = roundf(hw / PX) * PX
		_px(roundf((c.x - hw) / PX) * PX, roundf((c.y + y) / PX) * PX, hw * 2.0, PX, col)
		y += PX


func _tuft(x: float, y: float, light: Color, shade: Color, big: bool) -> void:
	var tip := TerrainTiles.warm(light, 0.6)
	_px(x - PX, y + 3 * PX, 5 * PX, PX, Color(shade.darkened(0.2), 0.7))
	_px(x, y, PX, 3 * PX, light)
	_px(x + 2 * PX, y - PX, PX, 4 * PX, tip)
	_px(x + 4 * PX, y + PX, PX, 2 * PX, light)
	if big:
		_px(x - 2 * PX, y + PX, PX, 2 * PX, light.darkened(0.08))
		_px(x + PX, y - 2 * PX, PX, 2 * PX, tip.lightened(0.1))
		_px(x + 5 * PX, y, PX, 3 * PX, tip)
		_px(x + 3 * PX, y + PX, PX, 2 * PX, shade)


func _things(cx: int, cy: int, code: String) -> void:
	var t := tiles.tones(code)
	var shade: Color = t[1]
	var light: Color = t[2]
	var x0 := float(cx * TILE)
	var y0 := float(cy * TILE)
	var hh := _h(cx, cy, salt + 23)
	var roll := hh % 100
	var ox := float((hh >> 7) % 12) * PX
	var oy := float((hh >> 11) % 11) * PX + 4.0
	var n := patch(cx + 0.5, cy + 0.5)
	var meadow := noise(cx / 5.0, cy / 4.0, salt + 41)  ## clustered flower meadows, not an even sprinkle
	match code:
		"g":
			# up to three small things per cell: tufts everywhere, flower drifts in meadow patches, stones
			for k in 3:
				var h2 := _h(cx * 3 + k, cy, salt + 61)
				var r2 := h2 % 100
				var px := x0 + float((h2 >> 5) % 13) * PX
				var py := y0 + float((h2 >> 10) % 12) * PX + 2.0
				if r2 < 30:
					_tuft(px, py, light, shade, r2 < 10)
				elif r2 < 30 + int(meadow * 40.0) and meadow > 0.55:
					var c := accent if (h2 >> 3) % 3 != 0 else accent2
					if (h2 >> 15) % 4 == 0:
						c = Color("f4e8a0")
					_px(px, py + PX, PX, 2 * PX, shade)
					_px(px - PX, py, 3 * PX, PX, c)
					_px(px, py - PX, PX, PX, c.lightened(0.25))
				elif r2 < 78 and r2 >= 74:
					_px(px, py, 3 * PX, 2 * PX, Color("8a8698").lerp(shade, 0.35))
					_px(px, py, 2 * PX, PX, Color("c8c4d0").lerp(light, 0.3))
					_px(px - PX, py + 2 * PX, 5 * PX, PX, Color(shade.darkened(0.3), 0.6))
			if roll < 14 and n < 0.45:  # a dark clover clump in the shaded patches
				var cs := TerrainTiles.cool(shade, 0.6)
				_px(x0 + ox, y0 + oy, 4 * PX, 2 * PX, Color(cs, 0.85))
				_px(x0 + ox + PX, y0 + oy - PX, 2 * PX, PX, Color(cs, 0.85))
				_px(x0 + ox + PX, y0 + oy - PX, PX, PX, Color(light, 0.6))
		"f":
			if roll < 50:
				_px(x0 + ox, y0 + oy, PX, 2 * PX, TerrainTiles.warm(light, 0.6).lightened(0.1))
				_px(x0 + ox + 5 * PX, y0 + oy + PX, PX, 2 * PX, light.lightened(0.15))
			if roll < 12:  # a scarecrow-coloured stake or a basket left in the rows
				_px(x0 + ox, y0 + oy - 3 * PX, PX, 5 * PX, Color("6a4a32"))
				_px(x0 + ox - PX, y0 + oy - 4 * PX, 3 * PX, PX, Color("c8a060"))
		"d":
			if roll < 26:  # a rut
				_px(x0 + ox - 4.0, y0 + oy, 6 * PX, PX, Color(shade, 0.8))
				_px(x0 + ox, y0 + oy + PX, 4 * PX, PX, Color(light, 0.5))
			elif roll < 44:  # pebbles
				_px(x0 + ox, y0 + oy, 2 * PX, PX, light.lightened(0.15))
				_px(x0 + ox, y0 + oy + PX, 2 * PX, PX, shade.darkened(0.15))
				_px(x0 + ox + 5 * PX, y0 + oy + 3 * PX, PX, PX, light.lightened(0.15))
				_px(x0 + ox - 3 * PX, y0 + oy + 4 * PX, PX, PX, light)
			elif roll < 52:  # a weed
				var gt := tiles.tones("g")
				_px(x0 + ox, y0 + oy, PX, 2 * PX, gt[2])
				_px(x0 + ox + 2 * PX, y0 + oy - PX, PX, 3 * PX, gt[0])
			elif roll < 58 and n < 0.42:  # a puddle holding the sky
				var sky := TerrainTiles.cool(light, 1.0).lightened(0.15)
				_px(x0 + ox, y0 + oy, 6 * PX, 2 * PX, Color(shade.darkened(0.2), 0.7))
				_px(x0 + ox + PX, y0 + oy, 4 * PX, PX, Color(sky, 0.8))
				_px(x0 + ox - PX, y0 + oy + PX, PX, PX, Color(shade.darkened(0.2), 0.7))
			elif roll < 62:  # a footprint pair
				_px(x0 + ox, y0 + oy, PX, 2 * PX, Color(shade, 0.6))
				_px(x0 + ox + 2 * PX, y0 + oy + 3 * PX, PX, 2 * PX, Color(shade, 0.6))
		"s":
			_plaza(cx, cy)
			if roll < 12:  # a worn, paler slab
				_px(x0 + 2.0, y0 + oy, 14, 6, Color(light.lightened(0.15), 0.32))
			elif roll < 24:  # a crack
				_px(x0 + ox, y0 + oy, PX, 3 * PX, Color(shade.darkened(0.3), 0.85))
				_px(x0 + ox + PX, y0 + oy + 3 * PX, PX, 2 * PX, Color(shade.darkened(0.3), 0.85))
				_px(x0 + ox - PX, y0 + oy - PX, PX, PX, Color(shade.darkened(0.3), 0.85))
			elif roll < 36:  # moss between the stones
				var gt := tiles.tones("g")
				_px(x0 + ox, y0 + oy, 3 * PX, PX, Color(gt[0], 0.85))
				_px(x0 + ox + PX, y0 + oy + PX, 3 * PX, PX, Color(gt[1], 0.85))
				_px(x0 + ox + PX, y0 + oy - PX, PX, PX, Color(gt[2], 0.85))
			elif roll < 44:  # fallen petals in the accent
				_px(x0 + ox, y0 + oy, 2 * PX, PX, Color(accent, 0.9))
				_px(x0 + ox + PX, y0 + oy + PX, PX, PX, Color(accent.darkened(0.25), 0.9))
				_px(x0 + ox + 5 * PX, y0 + oy - 2 * PX, PX, PX, Color(accent2, 0.9))
			elif roll < 48:  # a drain grate
				_px(x0 + ox, y0 + oy, 4 * PX, 3 * PX, Color(shade.darkened(0.4), 0.85))
				for i in 3:
					_px(x0 + ox + PX * 0.5 + i * PX * 1.2, y0 + oy, PX * 0.5, 3 * PX, Color(light, 0.5))
		"r":
			if roll < 16:  # loose stones
				_px(x0 + ox, y0 + oy, 3 * PX, 2 * PX, light)
				_px(x0 + ox, y0 + oy + 2 * PX, 3 * PX, PX, shade.darkened(0.25))
				_px(x0 + ox + 6 * PX, y0 + oy + 3 * PX, PX, PX, light)
			elif roll < 26:  # a crack
				_px(x0 + ox, y0 + oy, PX, 3 * PX, Color(shade.darkened(0.3), 0.8))
				_px(x0 + ox + PX, y0 + oy + 2 * PX, 2 * PX, PX, Color(shade.darkened(0.3), 0.8))
				_px(x0 + ox + 3 * PX, y0 + oy + 3 * PX, PX, 2 * PX, Color(shade.darkened(0.3), 0.8))
			elif roll < 34:  # a flat pale slab face
				_px(x0 + 4.0, y0 + oy, 10 * PX, 3 * PX, Color(light, 0.3))
				_px(x0 + 4.0, y0 + oy + 3 * PX, 10 * PX, PX, Color(shade, 0.42))
			elif roll < 40:  # a lichen patch
				var gt := tiles.tones("g")
				_px(x0 + ox, y0 + oy, 3 * PX, 2 * PX, Color(TerrainTiles.warm(gt[2], 0.8), 0.6))
