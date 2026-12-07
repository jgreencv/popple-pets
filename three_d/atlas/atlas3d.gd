class_name PP3DAtlas
extends Node3D
## 3D Atlas of Hunto: terrain from the shared world map bake (three_d/data/hunto_atlas.json, made by
## three_d/tools/bake_hunto_3d.py from the pixel world map prototype, which reads data/world/hunto.json).
## Towns, dojos and gold roads sit on the heightmap; a marker shows where you are. Its own camera eases to the
## selected town (map interaction: A/D cycles towns, M closes).

signal selection_changed(info: Dictionary)

const DATA := "res://three_d/data/hunto_atlas.json"
const C_SEA := Color("8cc3dc")
const C_LOW := Color("a8cf8c")
const C_MID := Color("c9c08e")
const C_HIGH := Color("b3a9b8")
const C_SNOW := Color("f2eef6")
const C_ROAD := Color("e8c26e")
const C_ROOF := Color("a68fd8")
const C_RED := Color("d0656a")

var cam: Camera3D
var data: Dictionary = {}
var towns: Array = []
var sel := 0
var _h: PackedFloat32Array
var _n := 128
var _ws := 200.0
var _marker: Node3D
var _cam_focus := Vector3.ZERO
var _cam_dist := 70.0
var _t := 0.0


func _ready() -> void:
	var f := FileAccess.open(DATA, FileAccess.READ)
	if f == null:
		push_warning("atlas data missing: " + DATA)
		return
	data = JSON.parse_string(f.get_as_text())
	_n = int(data.n)
	_ws = float(data.world_size)
	_h = PackedFloat32Array(data.h)
	_terrain()
	_water()
	_roads()
	_nodes()
	_marker = _make_marker()
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 600.0
	add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffe6c4")
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 0.8
	var fillk := DirectionalLight3D.new()
	fillk.light_color = Color("c9c4ee")
	fillk.light_energy = 0.35
	fillk.rotation_degrees = Vector3(-60, 150, 0)
	add_child(fillk)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	add_child(sun)
	visible = false


func height_at(x: float, z: float) -> float:
	var gx := clampf(x / _ws * (_n - 1), 0, _n - 1.001)
	var gz := clampf(z / _ws * (_n - 1), 0, _n - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var a := _h[iz * _n + ix]
	var b := _h[iz * _n + ix + 1]
	var c := _h[(iz + 1) * _n + ix]
	var d := _h[(iz + 1) * _n + ix + 1]
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)


func _col(h: float) -> Color:
	var sea := float(data.sea_level)
	if h < sea + 0.3:
		return C_SEA.darkened(0.08)
	if h < 8.0:
		return C_LOW.lerp(C_MID, h / 8.0 * 0.5)
	if h < 22.0:
		return C_MID.lerp(C_HIGH, (h - 8.0) / 14.0)
	return C_HIGH.lerp(C_SNOW, clampf((h - 22.0) / 14.0, 0, 1))


func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := _ws / (_n - 1)
	for z in _n - 1:
		for x in _n - 1:
			var quad := [Vector2i(x, z), Vector2i(x + 1, z), Vector2i(x, z + 1), Vector2i(x + 1, z + 1)]
			var v := []
			for q in quad:
				var h := _h[q.y * _n + q.x]
				v.append(Vector3(q.x * step, h, q.y * step))
			for tri in [[0, 1, 2], [1, 3, 2]]:
				for i in tri:
					st.set_color(_col(v[i].y))
					st.add_vertex(v[i])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.disable_ambient_light = true  # scene sky ambient blows StandardMaterial out under the linear tonemap
	m.emission_enabled = false
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mi.material_override = m
	add_child(mi)


func _water() -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(_ws * 1.6, _ws * 1.6)
	var mi := MeshInstance3D.new()
	mi.mesh = p
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(C_SEA, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.6
	m.disable_ambient_light = true
	mi.material_override = m
	mi.position = Vector3(_ws / 2, float(data.sea_level) + 0.15, _ws / 2)
	add_child(mi)


func _roads() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = C_ROAD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for rid in data.roads:
		var pts: Array = data.roads[rid]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in pts.size() - 1:
			var a := Vector3(pts[i][0], 0, pts[i][1])
			var b := Vector3(pts[i + 1][0], 0, pts[i + 1][1])
			var dir := (b - a).normalized()
			var side := Vector3(-dir.z, 0, dir.x) * 0.45
			a.y = height_at(a.x, a.z) + 0.25
			b.y = height_at(b.x, b.z) + 0.25
			for v in [a + side, a - side, b + side, a - side, b - side, b + side]:
				st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		add_child(mi)


func _box(parent: Node3D, size: Vector3, col: Color, pos: Vector3, prism := false) -> void:
	var mi := MeshInstance3D.new()
	if prism:
		var pm := PrismMesh.new()
		pm.size = size
		mi.mesh = pm
	else:
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
	mi.material_override = PP3DToon.wmat(col)
	mi.position = pos
	parent.add_child(mi)


func _nodes() -> void:
	for nd in data.nodes:
		var k := String(nd.kind)
		if k != "town" and k != "dojo":
			continue
		var p := Vector3(nd.pos[0], 0, nd.pos[2])
		p.y = height_at(p.x, p.z)
		var n := Node3D.new()
		n.position = p
		add_child(n)
		if k == "town":
			for o in [Vector3(-1.2, 0, 0.4), Vector3(1.0, 0, -0.6), Vector3(0.2, 0, 1.3)]:
				_box(n, Vector3(1.4, 1.0, 1.1), Color("f4ecef"), o + Vector3(0, 0.5, 0))
				_box(n, Vector3(1.8, 0.8, 1.5), C_ROOF, o + Vector3(0, 1.4, 0), true)
			var l := Label3D.new()
			l.text = String(nd.name)
			l.font_size = 64
			if PP3DHud.SERIF:
				l.font = PP3DHud.SERIF
			l.pixel_size = 0.03
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.modulate = Color("4a3a52")
			l.outline_modulate = Color("fbf6ee")
			l.outline_size = 18
			l.no_depth_test = true
			l.position = Vector3(0, 4.5, 0)
			n.add_child(l)
			towns.append({"id": nd.id, "name": nd.name, "pos": p, "level": nd.get("level", []), "node": n})
		else:
			_box(n, Vector3(0.5, 3.0, 0.5), C_RED, Vector3(-0.8, 1.5, 0))
			_box(n, Vector3(0.5, 3.0, 0.5), C_RED, Vector3(0.8, 1.5, 0))
			_box(n, Vector3(2.6, 0.4, 0.6), Color("8a6a92"), Vector3(0, 3.1, 0))


func _make_marker() -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.9
	c.bottom_radius = 0.0
	c.height = 2.2
	mi.mesh = c
	var m := StandardMaterial3D.new()
	m.albedo_color = C_RED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.position.y = 2.2
	n.add_child(mi)
	add_child(n)
	return n


## progress 0 = Suiren, 1 = Ashibe along road_1_2.
func open(progress: float) -> void:
	visible = true
	var pts: Array = data.roads.get("road_1_2", [])
	var p := Vector3(44, 0, 164)
	if pts.size() > 1:
		var i := clampi(int(progress * (pts.size() - 1)), 0, pts.size() - 1)
		p = Vector3(pts[i][0], 0, pts[i][1])
	p.y = height_at(p.x, p.z)
	_marker.position = p
	sel = 0
	_cam_focus = p
	_cam_dist = 150.0
	_place_cam(1.0)
	cam.current = true
	_select(0)
	_cam_dist = 125.0


func close() -> void:
	visible = false
	cam.current = false


func cycle(dir: int) -> void:
	_select(wrapi(sel + dir, 0, towns.size()))


func _select(i: int) -> void:
	sel = i
	var t: Dictionary = towns[i]
	_cam_focus = t.pos
	for j in towns.size():
		towns[j].node.scale = Vector3.ONE * (1.5 if j == i else 1.0)
	var lv: Array = t.level
	selection_changed.emit({"name": t.name, "level": lv, "index": i, "count": towns.size()})


func _place_cam(w: float) -> void:
	var want := _cam_focus + Vector3(0, _cam_dist * 0.7, _cam_dist * 0.72)
	cam.global_position = cam.global_position.lerp(to_global(want), w) if w < 1.0 else to_global(want)
	cam.look_at(to_global(_cam_focus))


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_marker.get_child(0).position.y = 2.2 + sin(_t * 4.0) * 0.4
	_place_cam(1.0 - exp(-3.0 * delta))
