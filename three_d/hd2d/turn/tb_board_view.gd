class_name TBBoardView
extends Node3D
## Turn-based HD-2D: the battle board in 3D. Terraced cells with the town tile art on top, stone faces on the
## steps, water you can see into, prop cards and the overlay marks (move, aim, area, path, cursor).
## 1 cell = 1 unit; 1 height level = LEVEL units.

const LEVEL := 0.5
const ATLAS := "res://assets/tiles/hunto-town1-tiles-32.png"
const ATLAS_META := "res://assets/tiles/hunto-town1-tiles-32.json"
const PROP_PS := 1.0 / 20.0

## Scenery beside the 30% smaller units: a tree stays over three people tall, a stone lantern one and a half, a crate
## under the chest. The board draws the rest at its own scale.
const PROP_FIT := {"stone_lantern": 0.7, "red_lantern": 0.75, "crate": 0.55, "reeds": 0.8}

const MARK := {
	"move": Color(0.42, 0.68, 1.0, 0.42), "path": Color(0.55, 0.85, 1.0, 0.75), "aim": Color(1.0, 0.55, 0.42, 0.35),
	"area": Color(1.0, 0.82, 0.38, 0.6), "ally": Color(0.55, 1.0, 0.6, 0.4), "cursor": Color(1.0, 0.95, 0.7, 0.85),
	"turn": Color(1.0, 0.86, 0.45, 0.55), "divine": Color(0.6, 0.9, 1.0, 0.55),
}

const APRON := 2               ## cells of ground around the board, for the trees and lanterns that stand beside it
const APRON_Y := -0.35         ## a step under the lowest cells, so the board's edge still reads

var board: TBRules.Board
var k := 1.0                   ## the board's scale: the Dec 23 sprites are 44 px where the board was drawn for 30
var props: Array = []          ## PixelSprite3D cards (turned to the camera each frame)
var _meta: Dictionary = {}
var _atlas: Texture2D
var _marks: Dictionary = {}    ## kind -> {cell: MeshInstance3D}
var _mark_mats: Dictionary = {}
var _water: Array = []
var _t := 0.0


func build(b: TBRules.Board) -> void:
	board = b
	scale = Vector3.ONE * k
	_atlas = load(ATLAS)
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(ATLAS_META))
	_meta = m if m is Dictionary else {}
	_build_ground()
	_build_apron()
	_build_props()
	_build_skirt()


func top(c: Vector2i) -> float:
	var h := board.height(c) * LEVEL
	match board.code(c):
		"w": return h - 0.1
		"~": return h - 0.35
		"#": return h + 1.25  # a rock or pillar stands proud of the ground
	return h


func cell_pos(c: Vector2i) -> Vector3:
	return _local(c) * k


func _local(c: Vector2i) -> Vector3:
	return Vector3(c.x + 0.5, top(c), c.y + 0.5)


func centre() -> Vector3:
	return Vector3(board.size.x / 2.0, 0.6, board.size.y / 2.0) * k


func _uv(key: String) -> Rect2:
	var r: Variant = _meta.get(key)
	if not (r is Dictionary):
		return Rect2(0, 0, 0.01, 0.01)
	var ts := _atlas.get_size()
	var inset := 0.25
	return Rect2((float(r["x"]) + inset) / ts.x, (float(r["y"]) + inset) / ts.y, (float(r["w"]) - inset * 2) / ts.x, (float(r["h"]) - inset * 2) / ts.y)


func _top_key(c: Vector2i) -> String:
	var v := (c.x * 7 + c.y * 13) % 3
	match board.code(c):
		"s": return "stone_path"
		"b": return "boardwalk_h"
		"w", "~": return "water_0_a"
	return "grass_%d" % v


func _build_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := SurfaceTool.new()
	side.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wet := SurfaceTool.new()
	wet.begin(Mesh.PRIMITIVE_TRIANGLES)
	var snow := SurfaceTool.new()
	snow.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in board.cells():
		var h := top(c)
		var code := board.code(c)
		var x0 := float(c.x)
		var z0 := float(c.y)
		var tone := 1.0 - 0.04 * ((c.x + c.y) % 2)
		if code == "w" or code == "~":
			# a bed under the water, then the water surface
			var bed := h - (0.25 if code == "w" else 0.6)
			_quad(st, Vector3(x0, bed, z0), Vector3(x0 + 1, bed, z0), Vector3(x0 + 1, bed, z0 + 1), Vector3(x0, bed, z0 + 1), _uv("stone_path"), Vector3.UP, Color(0.45, 0.55, 0.6), Color(0.45, 0.55, 0.6))
			_quad(wet, Vector3(x0, h, z0), Vector3(x0 + 1, h, z0), Vector3(x0 + 1, h, z0 + 1), Vector3(x0, h, z0 + 1), _uv("water_%d_a" % ((c.x + c.y) % 3)), Vector3.UP, Color.WHITE, Color.WHITE)
			_sides(side, c, bed, Color(0.7, 0.75, 0.8))
		else:
			var col := Color(tone, tone, tone)
			if code == "#":
				col = Color(0.72, 0.7, 0.76)
			_quad(st, Vector3(x0, h, z0), Vector3(x0 + 1, h, z0), Vector3(x0 + 1, h, z0 + 1), Vector3(x0, h, z0 + 1), _uv(_top_key(c) if code != "#" else "stone_path"), Vector3.UP, col, col)
			if bool(board.snow):  # the snowball fight: a layer of snow over every top (Dec 24)
				var sh := h + 0.012
				var sc := Color(1, 1, 1) * (0.97 + 0.03 * ((c.x * 3 + c.y) % 2))
				_quad(snow, Vector3(x0, sh, z0), Vector3(x0 + 1, sh, z0), Vector3(x0 + 1, sh, z0 + 1), Vector3(x0, sh, z0 + 1), Rect2(0, 0, 1, 1), Vector3.UP, sc, sc)
			_sides(side, c, h, Color(1, 1, 1))
	var top_m := StandardMaterial3D.new()
	top_m.albedo_texture = _atlas
	top_m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	top_m.vertex_color_use_as_albedo = true
	top_m.roughness = 1.0
	top_m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_add_mesh("Tops", st, top_m)
	var side_m := top_m.duplicate() as StandardMaterial3D
	side_m.albedo_texture = _stone_texture()
	_add_mesh("Steps", side, side_m)
	if bool(board.snow):
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.94, 0.96, 1.0, 0.86)
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.vertex_color_use_as_albedo = true
		sm.roughness = 0.85
		var smi := _add_mesh("Snow", snow, sm)
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wm := StandardMaterial3D.new()
	wm.albedo_texture = _atlas
	wm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.albedo_color = Color(1, 1, 1, 0.78)
	wm.roughness = 0.15
	wm.metallic_specular = 0.8
	wm.emission_enabled = true
	wm.emission = Color(0.05, 0.12, 0.18)
	var wmi := _add_mesh("Water", wet, wm)
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water.append(wm)


func _sides(st: SurfaceTool, c: Vector2i, h: float, tint: Color) -> void:
	var x0 := float(c.x)
	var z0 := float(c.y)
	for d: Vector2i in TBRules.DIRS:
		var n := c + d
		var nh := -0.9 if not board.in_bounds(n) else (top(n) - (0.6 if board.code(n) == "~" else (0.25 if board.code(n) == "w" else 0.0)))
		if board.in_bounds(n) and (board.code(n) == "w" or board.code(n) == "~"):
			nh = minf(nh, top(n) - 0.6)
		if nh >= h - 0.01:
			continue
		var p0: Vector3
		var p1: Vector3
		match d:
			Vector2i(0, -1): p0 = Vector3(x0 + 1, 0, z0); p1 = Vector3(x0, 0, z0)
			Vector2i(1, 0): p0 = Vector3(x0 + 1, 0, z0 + 1); p1 = Vector3(x0 + 1, 0, z0)
			Vector2i(0, 1): p0 = Vector3(x0, 0, z0 + 1); p1 = Vector3(x0 + 1, 0, z0 + 1)
			_: p0 = Vector3(x0, 0, z0); p1 = Vector3(x0, 0, z0 + 1)
		var y := h
		while y > nh + 0.001:
			var y1 := maxf(nh, y - LEVEL)
			var v := (y - y1) / LEVEL
			var uv := Rect2(0, 0, 1, 0.5 * v)
			var tc := tint * (0.95 if y >= h - 0.01 else 0.85)
			var bc := tint * (0.62 if y1 <= nh + 0.01 else 0.8)
			tc.a = 1.0
			bc.a = 1.0
			_quad(st, p0 + Vector3(0, y, 0), p1 + Vector3(0, y, 0), p1 + Vector3(0, y1, 0), p0 + Vector3(0, y1, 0), uv, Vector3(d.x, 0, d.y), tc, bc)
			y = y1


## The ground beside the board: scenery only, darker than the cells, so nobody takes it for a place to step.
func _build_apron() -> void:
	var paved := 0
	var grown := 0
	for c in board.cells():
		if board.code(c) == "g":
			grown += 1
		elif board.code(c) == "s":
			paved += 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := SurfaceTool.new()
	side.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := Vector2i(-APRON, -APRON)
	var hi := board.size + Vector2i(APRON, APRON)
	for z in range(lo.y, hi.y):
		for x in range(lo.x, hi.x):
			var c := Vector2i(x, z)
			if board.in_bounds(c):
				continue
			var tone := 0.62 - 0.03 * (posmod(x + z, 2))
			var col := Color(tone, tone, tone)
			if bool(board.snow):
				col = Color(0.82, 0.85, 0.9)
			var key := "stone_path" if paved > grown or bool(board.snow) else "grass_%d" % posmod(x * 7 + z * 13, 3)
			_quad(st, Vector3(x, APRON_Y, z), Vector3(x + 1, APRON_Y, z), Vector3(x + 1, APRON_Y, z + 1), Vector3(x, APRON_Y, z + 1), _uv(key), Vector3.UP, col, col)
			for d: Vector2i in TBRules.DIRS:
				var n := c + d
				if n.x >= lo.x and n.y >= lo.y and n.x < hi.x and n.y < hi.y:
					continue
				var mid := Vector3(x + 0.5 + d.x * 0.5, 0, z + 0.5 + d.y * 0.5)
				var along := Vector3(-d.y, 0, d.x) * 0.5
				var top_y := Vector3(0, APRON_Y, 0)
				var low_y := Vector3(0, -0.9, 0)
				_quad(side, mid + along + top_y, mid - along + top_y, mid - along + low_y, mid + along + low_y, Rect2(0, 0, 1, 0.55), Vector3(d.x, 0, d.y), Color(0.6, 0.6, 0.6), Color(0.42, 0.42, 0.42))
	var m := StandardMaterial3D.new()
	m.albedo_texture = _atlas
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_add_mesh("Apron", st, m)
	var sm := m.duplicate() as StandardMaterial3D
	sm.albedo_texture = _stone_texture()
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh("ApronSteps", side, sm)


## A dark slab under the board so the edges read as a diorama.
func _build_skirt() -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(board.size.x + APRON * 2 + 0.6, 0.5, board.size.y + APRON * 2 + 0.6)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.22, 0.2, 0.26)
	m.roughness = 1.0
	mi.material_override = m
	mi.position = Vector3(board.size.x / 2.0, -1.15, board.size.y / 2.0)
	add_child(mi)


func _add_mesh(nm: String, st: SurfaceTool, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	return mi


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2, n: Vector3, ctop: Color, cbot: Color) -> void:
	var ua := uv.position
	var ub := uv.position + Vector2(uv.size.x, 0)
	var uc := uv.position + uv.size
	var ud := uv.position + Vector2(0, uv.size.y)
	for v in [[a, ua, ctop], [b, ub, ctop], [c, uc, cbot], [a, ua, ctop], [c, uc, cbot], [d, ud, cbot]]:
		st.set_normal(n)
		st.set_color(v[2])
		st.set_uv(v[1])
		st.add_vertex(v[0])


## Pixel stone courses for the step faces (32 x 32, two rows of blocks), drawn once in code.
func _stone_texture() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var base := Color("a8977f")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in 32:
		for x in 32:
			var row := y / 8
			var off := 8 if row % 2 == 1 else 0
			var edge := y % 8 == 0 or (x + off) % 16 == 0
			var c := base.darkened(0.28) if edge else base.darkened(rng.randf_range(0.0, 0.12))
			if y % 8 == 1 and not edge:
				c = c.lightened(0.12)
			img.set_pixel(x, y, c)
	var t := ImageTexture.create_from_image(img)
	return t


func _build_props() -> void:
	for p: Dictionary in board.props:
		var key := String(p["key"])
		var r: Variant = _meta.get(key)
		if not (r is Dictionary):
			continue
		var reg := Rect2(float(r["x"]), float(r["y"]), float(r["w"]), float(r["h"]))
		var fit := float(PROP_FIT.get(key, 1.0)) if HD2DSprites.size < 1.0 else 1.0
		var tex: Texture2D = _atlas
		var wide := reg.size.x
		if HD2DSprites.size < 1.0:  # twice the pixels, so scenery edges are as fine as the units'
			tex = HD2DWorld.fine(_atlas, reg)
			reg = Rect2(Vector2.ZERO, tex.get_size())
		var card := PixelSprite3D.card(tex, reg, PROP_PS * fit * wide / reg.size.x, 0.0)
		var holder := Node3D.new()
		add_child(holder)
		holder.add_child(card)
		var cell := Vector2i(int(p["cell"][0]), int(p["cell"][1]))
		var y := top(cell) if board.in_bounds(cell) else APRON_Y
		holder.position = Vector3(cell.x + 0.5, y, cell.y + 0.5)
		props.append(holder)


## Faces every card and unit holder toward the camera's yaw, with the camera's pitch as the lean.
func face(yaw: float, lean: float) -> void:
	var toward := Vector3(sin(yaw), 0, cos(yaw))  # from the board toward the camera
	var mid := centre() / k
	for h: Node3D in props:
		h.rotation.y = yaw
		(h.get_child(0) as Node3D).rotation.x = -lean
		# a card standing between the camera and the board would hide the fight: leave it out of that view
		var off := Vector3(h.position.x - mid.x, 0, h.position.z - mid.z)
		h.visible = off.dot(toward) < 2.5


func _process(delta: float) -> void:
	_t += delta
	var pulse := 0.75 + 0.25 * sin(_t * 6.0)
	if _mark_mats.has("cursor"):
		(_mark_mats["cursor"] as StandardMaterial3D).albedo_color.a = MARK["cursor"].a * pulse
	for wm: StandardMaterial3D in _water:
		wm.uv1_offset = Vector3(sin(_t * 0.6) * 0.002, _t * 0.0015, 0)


# --- marks -------------------------------------------------------------------------------------------------------

func clear_marks(kind: String = "") -> void:
	for k in _marks.keys():
		if kind != "" and k != kind:
			continue
		for c in _marks[k]:
			(_marks[k][c] as Node).queue_free()
		_marks.erase(k)


func mark(kind: String, cells: Array) -> void:
	clear_marks(kind)
	if not _mark_mats.has(kind):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = MARK.get(kind, Color(1, 1, 1, 0.4))
		m.no_depth_test = false
		m.render_priority = {"move": 1, "aim": 1, "ally": 1, "area": 2, "path": 3, "turn": 2, "cursor": 4, "divine": 2}.get(kind, 1)
		_mark_mats[kind] = m
	var d := {}
	var lift: float = {"move": 0.02, "aim": 0.025, "ally": 0.025, "area": 0.03, "path": 0.035, "turn": 0.03, "cursor": 0.04, "divine": 0.03}.get(kind, 0.02)
	for c: Vector2i in cells:
		if not board.in_bounds(c):
			continue
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		var inset := 0.9 if kind != "cursor" else 0.98
		pm.size = Vector2(inset, inset)
		mi.mesh = pm
		mi.material_override = _mark_mats[kind]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.position = _local(c) + Vector3(0, lift, 0)
		d[c] = mi
	_marks[kind] = d


## The board cell under a screen point (ray against each cell's top; the nearest hit wins).
func pick(cam: Camera3D, screen: Vector2) -> Vector2i:
	var o := cam.project_ray_origin(screen) / k
	var dir := cam.project_ray_normal(screen)
	var best := Vector2i(-1, -1)
	var bd := INF
	for c in board.cells():
		var y := top(c)
		if absf(dir.y) < 0.0001:
			continue
		var t := (y - o.y) / dir.y
		if t <= 0.0:
			continue
		var p := o + dir * t
		if p.x >= c.x and p.x < c.x + 1 and p.z >= c.y and p.z < c.y + 1 and t < bd:
			bd = t
			best = c
	return best
