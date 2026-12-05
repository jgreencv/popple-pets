class_name TerrainTiles
extends RefCounted
## v0.6 environment: the runtime TileSet for a data-built area.
## Source 0 is the Suiren atlas (animated water with collision, shores, grass, stone path, boardwalks), exactly as
## tools/build_world.gd builds it. Source 1 is generated at load from the town palette: 16 px art upscaled 2x, three
## tones per terrain ([base, shade, light]) with a light dither, so every town reads in its own colour with no art.
## When the art team delivers tiles, palettes.json can name atlas keys instead (`tiles`), no code change.

const TILE := 32
const ATLAS := "res://assets/tiles/hunto-town1-tiles-32.png"
const ATLAS_META := "res://assets/tiles/hunto-town1-tiles-32.json"
const VARIANTS := 4
const COLS := 16

## Default tones when a palette leaves a terrain out ([base, shade, light]).
const DEFAULTS := {
	"g": ["#5e8a5e", "#4a7050", "#78a470"],
	"s": ["#8a8698", "#6c687c", "#a8a4b4"],
	"d": ["#94785c", "#7a6048", "#ae9272"],
	"b": ["#8a5a3a", "#6a4030", "#a87a52"],
	"f": ["#6a8a52", "#55743f", "#88a868"],
	"r": ["#6e6874", "#57525e", "#88829a"],
	"c": ["#5a5466", "#3e3a4a", "#787088"],
}

var tile_set: TileSet
var atlas_keys: Dictionary = {}  ## key -> Vector2i (source 0, 32 px entries)
var gen: Dictionary = {}  ## name -> Vector2i (source 1)
var use_atlas: Dictionary = {}  ## terrain code -> true when the Suiren atlas tile is used (no palette tones)
var _img: Image
var _next := 0
var _tones: Dictionary = {}


static func make(palette: Dictionary) -> TerrainTiles:
	var t := TerrainTiles.new()
	t._build(palette)
	return t


static func hex(v: Variant, fallback: Color = Color.MAGENTA) -> Color:
	if v is Color:
		return v
	var s := String(v)
	return Color.from_string(s, fallback) if s != "" else fallback


func tones(code: String) -> Array:
	return _tones.get(code, [Color.GRAY, Color.DIM_GRAY, Color.LIGHT_GRAY])


func _build(palette: Dictionary) -> void:
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(ATLAS_META))
	if meta is Dictionary:
		for k in meta:
			if k == "_meta" or String(k).begins_with("water_"):
				continue
			var r: Dictionary = meta[k]
			if int(r["w"]) == TILE and int(r["h"]) == TILE:
				atlas_keys[k] = Vector2i(int(r["x"]) / TILE, int(r["y"]) / TILE)
	var terr: Dictionary = palette.get("terrain", {}) if palette.get("terrain") is Dictionary else {}
	for code in DEFAULTS:
		var src: Array = terr.get(code, DEFAULTS[code])
		_tones[code] = [hex(src[0]), hex(src[1] if src.size() > 1 else src[0]), hex(src[2] if src.size() > 2 else src[0])]
	# grass, stone path and boardwalk use the hand-made Suiren tiles unless the palette tones them
	for code in ["g", "s", "b"]:
		if not terr.has(code):
			use_atlas[code] = true
	_img = Image.create_empty(COLS * TILE, 8 * TILE, false, Image.FORMAT_RGBA8)
	for code in ["g", "s", "d", "b", "f", "r"]:
		for v in VARIANTS:
			_add("%s%d" % [code, v], _ground16(code, v))
	for v in 2:
		_add("cliff_top%d" % v, _cliff16("top", v))
		_add("cliff_mid%d" % v, _cliff16("mid", v))
		_add("cliff_face%d" % v, _cliff16("face", v))
		_add("lip%d" % v, _lip16(v))
	_add("void", Image.create_empty(16, 16, false, Image.FORMAT_RGBA8))
	_add("shadow", _shadow16())
	for m in range(1, 16):
		_add("fringe%d" % m, _fringe16(m))
	tile_set = _make_tileset()


func _add(name: String, img16: Image) -> void:
	var img := img16
	if img.get_width() != TILE:
		img = img16.duplicate()
		img.resize(TILE, TILE, Image.INTERPOLATE_NEAREST)
	var c := Vector2i(_next % COLS, _next / COLS)
	_img.blit_rect(img, Rect2i(0, 0, TILE, TILE), c * TILE)
	gen[name] = c
	_next += 1


func _make_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)
	var full := PackedVector2Array([Vector2(-16, -16), Vector2(16, -16), Vector2(16, 16), Vector2(-16, 16)])
	var src := TileSetAtlasSource.new()
	src.texture = load(ATLAS)
	src.texture_region_size = Vector2i(TILE, TILE)
	ts.add_source(src, 0)
	for q in 4:  # animated water quadrants, alt 1 = no collision (under bridges and piers)
		var c := Vector2i(q, 0)
		src.create_tile(c)
		src.set_tile_animation_columns(c, 0)
		src.set_tile_animation_separation(c, Vector2i(3, 0))
		src.set_tile_animation_frames_count(c, 3)
		for f in 3:
			src.set_tile_animation_frame_duration(c, f, 0.25)
		var td := src.get_tile_data(c, 0)
		td.add_collision_polygon(0)
		td.set_collision_polygon_points(0, 0, full)
		src.create_alternative_tile(c, 1)
	for k in atlas_keys:
		var c: Vector2i = atlas_keys[k]
		if not src.has_tile(c):
			src.create_tile(c)
	var gsrc := TileSetAtlasSource.new()
	gsrc.texture = ImageTexture.create_from_image(_img)
	gsrc.texture_region_size = Vector2i(TILE, TILE)
	ts.add_source(gsrc, 1)
	for name in gen:
		var c: Vector2i = gen[name]
		gsrc.create_tile(c)
		if String(name).begins_with("cliff") or String(name).begins_with("lip") or name == "void":
			var td := gsrc.get_tile_data(c, 0)
			td.add_collision_polygon(0)
			td.set_collision_polygon_points(0, 0, full)
	return ts


## A small deterministic hash for variants and dither.
static func cell_hash(x: int, y: int, salt: int = 0) -> int:
	var hsh := (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	return absi(hsh)


# ---------- 16 px painters ----------

func _blank(c: Color) -> Image:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return img


func _ground16(code: String, v: int) -> Image:
	var t := tones(code)
	var base: Color = t[0]
	var shade: Color = t[1]
	var light: Color = t[2]
	var img := _blank(base)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(code) + v * 977
	match code:
		"g":
			for i in 22:
				img.set_pixel(rng.randi_range(0, 15), rng.randi_range(0, 15), shade)
			for i in 5:  # tufts: a light blade over a shade root
				var x := rng.randi_range(1, 14)
				var y := rng.randi_range(2, 15)
				img.set_pixel(x, y, shade)
				img.set_pixel(x, y - 1, light)
				img.set_pixel(x - 1 if rng.randf() < 0.5 else x + 1, y - 1, light.lerp(base, 0.4))
			if v == 3:  # a tiny flower now and then
				img.set_pixel(rng.randi_range(2, 13), rng.randi_range(2, 13), Color("ffe6f0"))
		"d":
			for i in 18:
				img.set_pixel(rng.randi_range(0, 15), rng.randi_range(0, 15), shade)
			for i in 4:
				var x := rng.randi_range(0, 14)
				var y := rng.randi_range(0, 14)
				img.set_pixel(x, y, light)
				img.set_pixel(x + 1, y, light.lerp(base, 0.5))
				img.set_pixel(x, y + 1, shade)
			for x in 16:  # faint wheel ruts
				if (x + v) % 5 != 0:
					img.set_pixel(x, 4, base.lerp(shade, 0.45))
					img.set_pixel(x, 11, base.lerp(shade, 0.45))
		"s":
			# flagstones: two courses, joints offset per variant
			for y in 16:
				for x in 16:
					var row := y / 8
					var off := (v * 3 + row * 5) % 8
					var joint_x := (x + off) % 8 == 0
					var joint_y := y % 8 == 0
					if joint_x or joint_y:
						img.set_pixel(x, y, shade)
					elif (x + off) % 8 == 1 or y % 8 == 1:
						img.set_pixel(x, y, light)
			for i in 6:
				img.set_pixel(rng.randi_range(0, 15), rng.randi_range(0, 15), base.lerp(shade, 0.5))
		"b":
			for y in 16:
				for x in 16:
					if y % 4 == 3:
						img.set_pixel(x, y, shade)
					elif y % 4 == 0:
						img.set_pixel(x, y, light.lerp(base, 0.3))
			for y in [1, 5, 9, 13]:
				var x: int = (y * 3 + v * 5) % 14 + 1
				img.set_pixel(x, y, shade.darkened(0.3))
		"f":
			for y in 16:
				for x in 16:
					var k := (y + v) % 4
					if k == 0:
						img.set_pixel(x, y, shade.darkened(0.15))
					elif k == 1:
						img.set_pixel(x, y, shade)
					elif k == 2 and (x + y * 3 + v) % 3 != 0:
						img.set_pixel(x, y, light)
			for i in 4:
				img.set_pixel(rng.randi_range(0, 15), rng.randi_range(0, 15), light.lightened(0.15))
		"r":
			for i in 14:
				img.set_pixel(rng.randi_range(0, 15), rng.randi_range(0, 15), shade)
			var x0 := rng.randi_range(2, 6)
			var y0 := rng.randi_range(0, 4)
			for i in 12:  # one crack
				img.set_pixel(clampi(x0, 0, 15), clampi(y0, 0, 15), shade.darkened(0.25))
				x0 += rng.randi_range(0, 1)
				y0 += 1
			for i in 6:
				var x := rng.randi_range(0, 15)
				var y := rng.randi_range(0, 15)
				img.set_pixel(x, y, light)
	return img


func _cliff16(kind: String, v: int) -> Image:
	var t := tones("c")
	var base: Color = t[0]
	var shade: Color = t[1]
	var light: Color = t[2]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind) + v * 31
	var img := _blank(base)
	if kind == "face":
		# the vertical face: irregular rock courses with lit tops and dark joints, a bright lip, a dark foot
		img.fill(base.lerp(shade, 0.55))
		var courses := [0, 5, 10, 16]
		for ci in 3:
			var y0: int = courses[ci] + 1
			var y1: int = courses[ci + 1]
			var x := -((v * 5 + ci * 7) % 6)
			while x < 16:
				var bw := 4 + rng.randi_range(0, 4)
				for yy in range(y0, y1):
					for xx in range(maxi(0, x), mini(16, x + bw)):
						var c: Color = base.lerp(shade, 0.35 + 0.1 * ci)
						if yy == y0:
							c = base.lerp(light, 0.35)
						elif xx == x + bw - 1 or yy == y1 - 1:
							c = shade.darkened(0.15)
						img.set_pixel(xx, yy, c)
				x += bw
		for x in 16:
			img.set_pixel(x, 0, light)
			img.set_pixel(x, 15, shade.darkened(0.4))
	else:
		# the top of a raised block: rock with moss tufts from the grass tone
		var moss: Color = tones("g")[0]
		for i in 18:
			img.set_pixel(rng.randi_range(0, 15), rng.randi_range(0, 15), shade.lerp(base, 0.4))
		for i in 8:
			img.set_pixel(rng.randi_range(0, 15), rng.randi_range(0, 15), light)
		for i in 6:
			var x := rng.randi_range(0, 14)
			var y := rng.randi_range(0, 14)
			img.set_pixel(x, y, moss)
			img.set_pixel(x + 1, y, moss.lerp(base, 0.4))
		if kind == "top":
			for x in 16:
				img.set_pixel(x, 0, light.lightened(0.1))
				img.set_pixel(x, 1, light)
	return img


## The edge of the world: land strata falling away into the sky backdrop, fading out with a ragged hem.
func _lip16(v: int) -> Image:
	var d := tones("d")
	var c := tones("c")
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	for x in 16:
		var depth := 9 + ((x * 7 + v * 5) % 5) - (1 if x % 4 == 0 else 0)
		for y in depth:
			var col: Color = (d[0] as Color).lerp(c[1], float(y) / 10.0)
			if y == 0:
				col = d[2]
			elif y == depth - 1:
				col = (c[1] as Color).darkened(0.2)
			elif (x + y * 2 + v) % 5 == 0:
				col = col.darkened(0.15)
			col.a = 1.0 if y < depth - 2 else 0.8
			img.set_pixel(x, y, col)
	return img


func _shadow16() -> Image:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	var bands := [0.34, 0.26, 0.18, 0.1]
	for y in 4:
		for x in 16:
			img.set_pixel(x, y, Color(0.08, 0.04, 0.14, bands[y]))
	return img


## Grass creeping over a path edge: bit 1 = grass to the north, 2 = east, 4 = south, 8 = west.
func _fringe16(mask: int) -> Image:
	var g := tones("g")
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	for i in 16:
		var depth := 1 + (i * 7 + mask) % 3
		for k in depth:
			var col: Color = g[0] if k < depth - 1 else g[2]
			if mask & 1:
				img.set_pixel(i, k, col)
			if mask & 4:
				img.set_pixel(i, 15 - k, col if k < depth - 1 else g[1])
			if mask & 8:
				img.set_pixel(k, i, col)
			if mask & 2:
				img.set_pixel(15 - k, i, col)
	return img
