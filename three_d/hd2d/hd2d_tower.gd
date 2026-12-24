class_name HD2DTower
extends Node3D
## Thunderkiln, the first world tower (Jerome, Dec 23 8:25 PM: "we also are going to need to have the first world
## tower area built. So that Guster can actually be featured there ... There's going to be 10 floors initially";
## ALIGNMENT PP-S77). Built from the World Bible lane's grids, data/world/tower/thunderkiln.json (a copy of
## popple-pets/world-tower/thunderkiln.json): Thunderkiln Shore and all ten floors, each laid out far from Suiren like
## the Pale Keep. 1 cell = 1 unit. The layout and floors 4, 5, 6, 8 and 9 are that lane's proposals, not yet reviewed,
## so everything here reads from the grid file and changes with it.

const DATA := "res://data/world/tower/thunderkiln.json"
const ORIGIN := Vector3(600.0, 0.0, -200.0)  ## the shore; floor n sits at ORIGIN + (120 n, 0, 0)
const TPC := 16                               ## texels per cell
const WALL_H := 3.0
const TOWER_H := 7.0
const BLOCK_H := 2.0
const WATER_Y := -0.35

## Floor colours from the spec (cold and wet 1-3, kiln heat 4-6, storm 7-10) and the shore's own.
const BANDS := {
	"shore": {"s": "8d8f8a", "w": "5f9aa6", "~": "2f5f75", "T": "3a3f4e", "g": "6f9a4c", "d": "8a6e4e", "b": "9a6b3e", "r": "6b6a6a", "^": "b0a890"},
	"cold": {"s": "5d7f86", "w": "2f4a55", "#": "24343b", "d": "6b4a2a", "^": "8aa0a3", "v": "8aa0a3", "p": "c08a3c", "r": "e08a3c", "k": "4a3a33", "x": "000000", "n": "6b6355", "c": "3e555b", "g": "4f646b", "a": "48666d", "u": "2f4a55"},
	"kiln": {"s": "8a4b33", "w": "6b3a2a", "#": "3a221a", "d": "5b3a22", "^": "c49a6a", "v": "c49a6a", "p": "d9973f", "r": "e0b050", "k": "5a3326", "x": "000000", "n": "7a6a5a", "c": "6b3d2c", "g": "6b5486", "a": "7a4a33", "u": "6b5486"},
	# storm: the film's wet dark stone, grey with a cold blue in it, and gold where the kiln-folk left their mark
	"storm": {"s": "3d414b", "w": "2c3342", "#": "262931", "d": "3a3640", "^": "7d828f", "v": "7d828f", "p": "c9a24e", "r": "e7c25a", "k": "2b2c33", "x": "000000", "n": "55565e", "c": "4a4e57", "g": "4c525e", "a": "30343d", "u": "2c3342"},
}

var data := {}
var levels: Array[Dictionary] = []    ## index 0 = the shore, 1..10 = floors: {"n", "name", "origin", "grid", ...}
var door_open := false                ## floor 1's sealed kiln door
var _door_body: StaticBody3D
var _door_mesh: MeshInstance3D
var _labels: Array[Label3D] = []
var _rng := RandomNumberGenerator.new()
var dressing: HD2DTowerDress           ## rain, props, pillars, trim, lightning (hd2d_tower_dress.gd)


func build() -> void:
	name = "Tower_Thunderkiln"
	_rng.seed = 11
	var f := FileAccess.open(DATA, FileAccess.READ)
	if f == null:
		push_error("HD2D tower: no %s" % DATA)
		return
	data = JSON.parse_string(f.get_as_text())
	var a: Dictionary = data["area"]
	_add_level(0, String(a["name"]), a["tiles"], [], "shore", a)
	for fl: Dictionary in data["floors"]:
		var n := int(fl["n"])
		var band := "cold" if n <= 3 else ("kiln" if n <= 6 else "storm")
		_add_level(n, String(fl["name"]), fl["tiles"], fl.get("height", []), band, fl)
	dressing = HD2DTowerDress.new()
	add_child(dressing)
	dressing.dress(self, deg_to_rad(36.0) * 0.5)


## World position of a grid cell's centre on level `n`.
func cell_pos(n: int, cell: Vector2) -> Vector3:
	var L: Dictionary = levels[n]
	return (L["origin"] as Vector3) + Vector3(cell.x + 0.5, _top(L, int(cell.x), int(cell.y)), cell.y + 0.5)


## Which level a world point is on, or -1.
func level_at(p: Vector3) -> int:
	for L in levels:
		var o: Vector3 = L["origin"]
		var sz: Vector2i = L["size"]
		if p.x >= o.x - 2 and p.x <= o.x + sz.x + 2 and p.z >= o.z - 2 and p.z <= o.z + sz.y + 2:
			return int(L["n"])
	return -1


func code_at(n: int, p: Vector3) -> String:
	var L: Dictionary = levels[n]
	var o: Vector3 = L["origin"]
	return _code(L, int(floor(p.x - o.x)), int(floor(p.z - o.z)))


func open_door() -> void:
	door_open = true
	if _door_body:
		_door_body.queue_free()
		_door_body = null
	if _door_mesh:
		var tw := _door_mesh.create_tween()
		tw.tween_property(_door_mesh, "position:y", -2.6, 1.2).set_trans(Tween.TRANS_QUAD)


func show_labels_near(p: Vector3, reach := 3.0) -> void:
	for l in _labels:
		l.visible = l.global_position.distance_to(p + Vector3(0, 2.4, 0)) < reach + 2.4


## Storm light in the hall, cold light below, the lake's grey morning on the shore.
func apply_sky(n: int, sun: DirectionalLight3D, env: Environment, sky_mat: ProceduralSkyMaterial) -> void:
	if n >= 7:
		sun.rotation_degrees = Vector3(-62.0, 30.0, 0.0)
		# storm light as in the film: grey, a little cold, never deep blue
		sun.light_color = Color(0.82, 0.85, 0.92)
		sun.light_energy = 0.7
		env.ambient_light_color = Color(0.52, 0.54, 0.6)
		env.ambient_light_energy = 0.72
		sky_mat.sky_top_color = Color(0.16, 0.17, 0.2)
		sky_mat.sky_horizon_color = Color(0.42, 0.44, 0.5)
	elif n >= 4:
		sun.rotation_degrees = Vector3(-40.0, 60.0, 0.0)
		sun.light_color = Color(1.0, 0.72, 0.5)
		sun.light_energy = 0.8
		env.ambient_light_color = Color(0.7, 0.48, 0.42)
		env.ambient_light_energy = 0.65
		sky_mat.sky_top_color = Color(0.2, 0.14, 0.24)
		sky_mat.sky_horizon_color = Color(0.7, 0.42, 0.36)
	else:
		sun.rotation_degrees = Vector3(-48.0, 40.0, 0.0)
		sun.light_color = Color(0.86, 0.9, 0.95)
		sun.light_energy = 0.75 if n == 0 else 0.85  # the shore under rain cloud
		env.ambient_light_color = Color(0.6, 0.64, 0.68) if n == 0 else Color(0.55, 0.66, 0.72)
		env.ambient_light_energy = 0.7
		sky_mat.sky_top_color = Color(0.36, 0.4, 0.46) if n == 0 else Color(0.36, 0.46, 0.56)
		sky_mat.sky_horizon_color = Color(0.68, 0.7, 0.72) if n == 0 else Color(0.7, 0.78, 0.82)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = sky_mat.sky_top_color
	env.fog_light_color = sky_mat.sky_horizon_color


# --- building ------------------------------------------------------------------------------------------------------

func _add_level(n: int, nm: String, tiles: Array, height: Array, band: String, src: Dictionary) -> void:
	var size := Vector2i(String(tiles[0]).length(), tiles.size())
	var L := {"n": n, "name": nm, "tiles": tiles, "height": height, "band": band, "size": size,
		"origin": ORIGIN + Vector3(120.0 * n, 0.0, 0.0), "src": src}
	levels.append(L)
	var root := Node3D.new()
	root.name = "Level%d" % n
	root.position = L["origin"]
	add_child(root)
	L["root"] = root
	var img := _atlas(L)
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	if band == "storm" or band == "shore":  # rain-wet stone shines under the lanterns and the lightning
		m.roughness = 0.38 if band == "storm" else 0.6
		m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		m.metallic_specular = 0.7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	root.add_child(body)
	for y in size.y:
		var run0 := -1
		var run_top := 0.0
		for x in size.x + 1:
			var c := _code(L, x, y) if x < size.x else ""
			var top := _top(L, x, y) if x < size.x else -99.0
			var solid := x < size.x and _has_body(c)
			if c == "~":
				top = 1.6  # the lake: a wall you can't see, so you stay on the shore
			elif c == "w":
				top = _lvl(L, x, y)  # shallows: drawn a little low, walked on at the ground's height (no lip to catch on)
			if x < size.x and c != "x" and c != "" and not (n == 1 and c == "d"):
				_cell_mesh(st, L, x, y, c, _top(L, x, y), size)
			# collision in runs of one height along the row
			if run0 >= 0 and (not solid or absf(top - run_top) > 0.01):
				_box(body, Vector3(run0, -1.5, y), Vector3(x, run_top, y + 1))
				run0 = -1
			if solid and run0 < 0:
				run0 = x
				run_top = top
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	root.add_child(mi)
	_water(L, root)
	if n == 1:
		_door(L, root)
	_points(L, root, src)


func _code(L: Dictionary, x: int, y: int) -> String:
	var tiles: Array = L["tiles"]
	if y < 0 or y >= tiles.size():
		return ""
	var row := String(tiles[y])
	if x < 0 or x >= row.length():
		return ""
	return row[x]


func _lvl(L: Dictionary, x: int, y: int) -> float:
	var h: Array = L["height"]
	if y < 0 or y >= h.size():
		return 0.0
	var row := String(h[y])
	return float(row[x].to_int()) if x >= 0 and x < row.length() else 0.0


## The top of a cell: floors at their height, walls and blocks above, deep water below the surface.
func _top(L: Dictionary, x: int, y: int) -> float:
	var c := _code(L, x, y)
	var base := _lvl(L, x, y)
	match c:
		"#":
			return base + WALL_H
		"T":
			return TOWER_H
		"r", "k", "c":
			return base + BLOCK_H
		"~":
			return WATER_Y - 0.6
		"w":
			return base - 0.12
		"x":
			return -6.0
	return base


func _has_body(c: String) -> bool:
	return c != "" and c != "x"


func _cell_mesh(st: SurfaceTool, L: Dictionary, x: int, y: int, c: String, top: float, size: Vector2i) -> void:
	var uv := Rect2(float(x) / size.x, float(y) / size.y, 1.0 / size.x, 1.0 / size.y)
	var white := Color(1, 1, 1)
	var a := Vector3(x, top, y)
	var b := Vector3(x + 1, top, y)
	var cc := Vector3(x + 1, top, y + 1)
	var d := Vector3(x, top, y + 1)
	_quad(st, a, b, cc, d, uv, white)
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nc := _code(L, x + dir.x, y + dir.y)
		var nt := _top(L, x + dir.x, y + dir.y) if nc != "" else -2.0
		if nc == "x":
			nt = -6.0
		if nt >= top - 0.01:
			continue
		var shade := Color(0.62, 0.62, 0.7) if dir.y != 0 else Color(0.5, 0.5, 0.6)
		var p0: Vector3
		var p1: Vector3
		match dir:
			Vector2i(1, 0):
				p0 = Vector3(x + 1, 0, y + 1)
				p1 = Vector3(x + 1, 0, y)
			Vector2i(-1, 0):
				p0 = Vector3(x, 0, y)
				p1 = Vector3(x, 0, y + 1)
			Vector2i(0, 1):
				p0 = Vector3(x, 0, y + 1)
				p1 = Vector3(x + 1, 0, y + 1)
			_:
				p0 = Vector3(x + 1, 0, y)
				p1 = Vector3(x, 0, y)
		_quad(st, Vector3(p0.x, top, p0.z), Vector3(p1.x, top, p1.z), Vector3(p1.x, nt, p1.z), Vector3(p0.x, nt, p0.z), uv, shade)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2, col: Color) -> void:
	var u0 := uv.position
	var u1 := uv.end
	for v in [[a, Vector2(u0.x, u0.y)], [b, Vector2(u1.x, u0.y)], [c, Vector2(u1.x, u1.y)],
			[a, Vector2(u0.x, u0.y)], [c, Vector2(u1.x, u1.y)], [d, Vector2(u0.x, u1.y)]]:
		st.set_color(col)
		st.set_uv(v[1])
		st.add_vertex(v[0])


func _box(body: StaticBody3D, lo: Vector3, hi: Vector3) -> void:
	if hi.y <= lo.y:
		return
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = hi - lo
	cs.shape = bx
	cs.position = (lo + hi) / 2.0
	body.add_child(cs)


## One texture per level, 16 texels a cell: stone flags, planks, ripples, plates, grating, brick. Each kind of cell
## is drawn once in three variants and stamped, so a big level builds quickly.
func _atlas(L: Dictionary) -> Image:
	var size: Vector2i = L["size"]
	var img := Image.create(size.x * TPC, size.y * TPC, false, Image.FORMAT_RGBA8)
	var cache := {}
	for y in size.y:
		for x in size.x:
			var c := _code(L, x, y)
			var v := (x * 7 + y * 13 + (x * y) % 5) % 5
			var key := "%s%d" % [c, v]
			if not cache.has(key):
				cache[key] = _tile(String(L["band"]), c, v)
			img.blit_rect(cache[key], Rect2i(0, 0, TPC, TPC), Vector2i(x * TPC, y * TPC))
	_edges(L, img)
	return img


## Soft edges where ground meets water, so the shore has a wet sandy lip and foam, not a cut line.
func _edges(L: Dictionary, img: Image) -> void:
	var size: Vector2i = L["size"]
	var land := ["g", "s", "d", "b"]
	var water := ["w", "~"]
	var sand := Color("b8a88a") if L["band"] == "shore" else Color(String((BANDS[L["band"]] as Dictionary).get("s", "808080"))).darkened(0.25)
	var foam := Color(0.85, 0.92, 0.95)
	var r := RandomNumberGenerator.new()
	r.seed = 5 + int(L["n"])
	for y in size.y:
		for x in size.x:
			var c := _code(L, x, y)
			var is_land := c in land
			var is_water := c in water
			if not (is_land or is_water):
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nc := _code(L, x + d.x, y + d.y)
				var meets := (is_land and nc in water) or (is_water and nc in land) or (c == "g" and nc in ["s", "d"])
				if not meets:
					continue
				var tint := sand if is_land else foam
				var depth := 5 if is_land else 3
				if c == "g" and nc in ["s", "d"]:
					tint = Color(String((BANDS[L["band"]] as Dictionary).get(nc, "808080")))
					depth = 4
				for k in TPC:
					var reach := depth - int(r.randf() * 2.5)
					for t in reach:
						var px: int
						var py: int
						match d:
							Vector2i(1, 0):
								px = TPC - 1 - t
								py = k
							Vector2i(-1, 0):
								px = t
								py = k
							Vector2i(0, 1):
								px = k
								py = TPC - 1 - t
							_:
								px = k
								py = t
						var at := Vector2i(x * TPC + px, y * TPC + py)
						var a := (1.0 - float(t) / depth) * (0.7 if is_land else 0.55)
						img.set_pixelv(at, img.get_pixelv(at).lerp(tint, a))


func _tile(band: String, c: String, variant: int) -> Image:
	var pal: Dictionary = BANDS[band]
	var base := Color(String(pal.get(c, pal.get("s", "808080"))))
	var t := Image.create(TPC, TPC, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(band + c) + variant
	for j in TPC:
		for i in TPC:
			var k := base
			var n := rng.randf_range(-0.05, 0.05)
			match c:
				"s", "^", "v", "a":
					if i == 0 or j == 0 or (j == 8 and i != (variant * 5) % 16) or (i == (8 + variant * 3) % 16 and j > 8):
						k = base.darkened(0.22)
					elif variant == 4 and absi(i - j) <= 0 and i > 3 and i < 12:
						k = base.darkened(0.35)  # a crack
					elif variant % 2 == 1 and i > 1 and j > 1 and j < 8:
						k = base.lightened(0.04)
					if band == "kiln" and variant == 2 and (i - 8) * (i - 8) + (j - 11) * (j - 11) < 9:
						k = k.darkened(0.3)  # scorch
					if band == "shore" and c == "s" and rng.randf() < 0.05:
						k = Color("6f8a52")  # weeds between the stones
				"b":
					if j % 4 == 0:
						k = base.darkened(0.3)
				"w", "~", "u":
					if (j + variant * 3) % 7 == 0 and (i + variant * 5) % 11 < 6:
						k = base.lightened(0.18)
				"p":
					if i < 2 or j < 2 or i > 13 or j > 13:
						k = base.darkened(0.35)
					elif (i + j) % 6 == 0:
						k = base.lightened(0.2)
				"g":
					if band == "shore":
						var r0 := rng.randf()
						if r0 < 0.12:
							k = base.lightened(0.15)
						elif r0 < 0.2:
							k = base.darkened(0.14)
						elif r0 < 0.215:
							k = Color("d9c46a") if variant % 2 == 0 else Color("c9d8e8")  # little flowers
					elif i % 4 == 0 or j % 4 == 0:
						k = base.darkened(0.35)
				"#", "T", "k", "c":
					var row := j / 5
					if j % 5 == 0 or (i + row * 8 + variant * 3) % 16 == 0:
						k = base.darkened(0.3)
					elif (row + variant) % 3 == 0:
						k = base.lightened(0.07)  # stones of a slightly different cut
					if band == "cold" and j > 10 and rng.randf() < 0.18:
						k = k.lerp(Color("4f6b4a"), 0.5)  # damp moss at the foot
					if band == "storm" and (i == 3 + variant * 2) and j % 5 > 1:
						k = k.lightened(0.12)  # rain streaks down the wall
				"r":
					if i > 5 and i < 10 and j > 5 and j < 10:
						k = base.lightened(0.3)
			if (c == "^" or c == "v") and j % 4 == 0:
				k = base.lightened(0.15)
			t.set_pixel(i, j, Color(clampf(k.r + n, 0, 1), clampf(k.g + n, 0, 1), clampf(k.b + n, 0, 1), 1.0))
	return t


## A sheet of water over the lake and the pools, a little below the shallows.
func _water(L: Dictionary, root: Node3D) -> void:
	var size: Vector2i = L["size"]
	var has := false
	for row in L["tiles"]:
		if String(row).contains("~") or String(row).contains("w"):
			has = true
			break
	if not has:
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size.x + (40 if L["n"] == 0 else 0), size.y + (40 if L["n"] == 0 else 0))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.32, 0.55, 0.66, 0.62) if L["band"] == "shore" else Color(0.22, 0.36, 0.42, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.2
	pm.material = m
	mi.mesh = pm
	mi.position = Vector3(size.x / 2.0, -0.08, size.y / 2.0)
	root.add_child(mi)


## Floor 1's sealed kiln door: a slab across the 'd' cells, gone once the bright plate is struck.
func _door(L: Dictionary, root: Node3D) -> void:
	var cells: Array[Vector2i] = []
	var size: Vector2i = L["size"]
	for y in size.y:
		for x in size.x:
			if _code(L, x, y) == "d":
				cells.append(Vector2i(x, y))
	if cells.is_empty():
		return
	var lo := Vector2(cells[0])
	var hi := Vector2(cells[0]) + Vector2.ONE
	for c in cells:
		lo = lo.min(Vector2(c))
		hi = hi.max(Vector2(c) + Vector2.ONE)
	_door_body = StaticBody3D.new()
	root.add_child(_door_body)
	_box(_door_body, Vector3(lo.x, -1.0, lo.y), Vector3(hi.x, 2.6, hi.y))
	_door_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(hi.x - lo.x, 2.6, hi.y - lo.y)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("6b4a2a")
	m.roughness = 1.0
	bm.material = m
	_door_mesh.mesh = bm
	_door_mesh.position = Vector3((lo.x + hi.x) / 2.0, 1.3, (lo.y + hi.y) / 2.0)
	root.add_child(_door_mesh)
	# the claw marks on the inside: three pale scratches
	for i in 3:
		var s := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.06, 1.2, 0.02)
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color("d8c8a8")
		sb.material = sm
		s.mesh = sb
		s.rotation_degrees = Vector3(0, 0, 18)
		s.position = Vector3(-0.4 + i * 0.4, 0.2, -(hi.y - lo.y) / 2.0 - 0.02)
		_door_mesh.add_child(s)


## Lanterns, signs and stairs from the grid's named points. Labels show only when you're near.
func _points(L: Dictionary, root: Node3D, src: Dictionary) -> void:
	var pts: Array = []
	if L["n"] == 0:
		for p: Dictionary in src.get("places", []):
			pts.append({"kind": "place", "at": p["at"], "label": String(p["name"])})
	else:
		pts = src.get("points", [])
	for p: Dictionary in pts:
		var at := Vector2(float(p["at"][0]), float(p["at"][1]))
		var x := int(at.x)
		var y := int(at.y)
		var pos := Vector3(at.x + 0.5, maxf(0.0, _top(L, x, y)), at.y + 0.5)
		var kind := String(p.get("kind", ""))
		if kind == "lantern":
			var l := OmniLight3D.new()
			l.light_color = Color("ffd27a")
			l.light_energy = 1.6
			l.omni_range = 5.0
			l.position = pos + Vector3(0, 1.4, 0)
			root.add_child(l)
			var post := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.18
			cm.bottom_radius = 0.22
			cm.height = 1.3
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("ffd27a")
			m.emission_enabled = true
			m.emission = Color("ffb84a")
			m.emission_energy_multiplier = 1.2
			cm.material = m
			post.mesh = cm
			post.position = pos + Vector3(0, 0.65, 0)
			root.add_child(post)
		if kind == "gusther" or kind == "ren":
			continue  # the game places these itself
		var lab := Label3D.new()
		lab.text = String(p.get("label", ""))
		lab.font = HD2DUI.bold(true)
		lab.font_size = 18
		lab.pixel_size = (1.0 / 16.0) * 0.5
		lab.outline_size = 0
		lab.modulate = HD2DUI.GOLD_HI
		lab.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		lab.shaded = false
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.no_depth_test = true
		lab.position = pos + Vector3(0, 2.4, 0)
		lab.visible = false
		root.add_child(lab)
		_labels.append(lab)
