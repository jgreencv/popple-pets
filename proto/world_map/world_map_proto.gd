extends Control
## Pixel world map prototype (design lane "pixel world map", Dec 7 2026). NOT wired into the game.
##
## A real 3D heightmap of Hunto, lit by a low sunset sun, rendered small (640x360) and pushed through a
## pixel pass (grade + ordered dither), then scaled x3 with nearest filtering. A second small viewport
## draws the map UI (nodes, links, labels, quest list) in crisp pixels on top. One `zoom` value (0..1)
## drives the whole camera, from the street around the hero out to the cloud sea.
##
## Data: proto/world_map/data/* baked by tools/world_map/gen_hunto_map.py from data/world/hunto.json.
## Run:   godot --path . res://proto/world_map/world_map_proto.tscn
## Shots: xvfb-run -a godot --path . --resolution 1920x1080 res://proto/world_map/world_map_proto.tscn -- --shots=/tmp/out
## Keys:  mouse wheel / +/- zoom, arrows pan the focus, 1-5 presets, F fog, L links.

const DATA := "res://proto/world_map/data/"
const SHADERS := "res://proto/world_map/shaders/"
const LOW := Vector2i(640, 360)   ## 3D render size (x3 on 1080p)
const UI := Vector2i(960, 540)    ## map UI size = the game's own pixel grid (x2 on 1080p)
const MESH_RES := 257

var map: Dictionary
var nodes_by_id: Dictionary = {}
var world_size := 200.0
var max_h := 34.0
var sea_level := 1.0
var height_img: Image
var forest_img: Image

var view3d: SubViewport
var ui_vp: SubViewport
var cam: Camera3D
var sun: DirectionalLight3D
var terrain_mat: ShaderMaterial
var sea_mat: ShaderMaterial
var cloud_mat: ShaderMaterial
var trees: MultiMeshInstance3D
var tree_base: Array = []  ## [Vector3 pos, Color] per instance
var player: Sprite3D
var beam: MeshInstance3D
var overlay: Control

## map state (what a save would hold)
var zoom := 0.8                     ## 0 street .. 0.4 region .. 0.8 overworld .. 1 cloud sea
var player_map := Vector2(58.5, 37.0)
var focus_map := Vector2(52, 48)
var explored_ids: Array = []
var waypoint_id := "hanyao_stall"
var tooltip_id := ""
var show_links := true
var show_quests := true
var fog_on := true
var t := 0.0

const ACT4_EXPLORED := ["suiren", "road_1_2", "town_2", "road_2_3", "kirimori", "road_3_4", "town_4", "road_4_5",
	"town_5", "road_5_6", "town_6", "road_6_7", "hanyao"]
const ACT1_EXPLORED := ["suiren"]

const PRESETS := {
	"1_overworld_act4": {"zoom": 0.9, "focus": Vector2(52, 44), "player": Vector2(58.5, 37.0), "explored": ACT4_EXPLORED, "waypoint": "hanyao_stall", "tooltip": "", "links": true},
	"2_region_trade_act4": {"zoom": 0.5, "focus": Vector2(60, 34), "player": Vector2(58.5, 37.0), "explored": ACT4_EXPLORED, "waypoint": "hanyao_stall", "tooltip": "hanyao", "links": true},
	"3_street_act4": {"zoom": 0.14, "focus": Vector2(62, 33), "player": Vector2(57.0, 37.6), "explored": ACT4_EXPLORED, "waypoint": "hanyao_stall", "tooltip": "", "links": false},
	"4_overworld_act1": {"zoom": 0.80, "focus": Vector2(42, 58), "player": Vector2(22.0, 80.5), "explored": ACT1_EXPLORED, "waypoint": "town_2", "tooltip": "", "links": false},
	"5_cloud_sea": {"zoom": 1.0, "focus": Vector2(50, 50), "player": Vector2(58.5, 37.0), "explored": ACT4_EXPLORED, "waypoint": "", "tooltip": "", "links": false},
}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map = JSON.parse_string(FileAccess.get_file_as_string(DATA + "hunto_map.json"))
	world_size = map.world_size
	max_h = map.max_height
	sea_level = map.sea_level
	for n in map.nodes:
		nodes_by_id[n.id] = n
	height_img = _img("height.png")
	forest_img = _img("forest.png")
	_build_views()
	_build_world()
	explored_ids = ACT4_EXPLORED.duplicate()
	_apply_explored()
	var shots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	if shots != "":
		_run_shots(shots)


func _img(file: String) -> Image:
	## Raw PNG load (no import compression: height is packed in two bytes and must stay exact).
	var img := Image.load_from_file(ProjectSettings.globalize_path(DATA + file))
	return img


func _tex(file: String) -> ImageTexture:
	return ImageTexture.create_from_image(_img(file))


# ------------------------------------------------------------------ views
func _build_views() -> void:
	view3d = SubViewport.new()
	view3d.size = LOW
	view3d.own_world_3d = true
	view3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view3d.positional_shadow_atlas_size = 0
	add_child(view3d)
	var tr := TextureRect.new()
	tr.texture = view3d.get_texture()
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var post := ShaderMaterial.new()
	post.shader = load(SHADERS + "pixel_post.gdshader")
	tr.material = post
	add_child(tr)

	ui_vp = SubViewport.new()
	ui_vp.size = UI
	ui_vp.transparent_bg = true
	ui_vp.disable_3d = true
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(ui_vp)
	overlay = load("res://proto/world_map/map_overlay.gd").new()
	overlay.main = self
	overlay.size = Vector2(UI)
	ui_vp.add_child(overlay)
	var tr2 := TextureRect.new()
	tr2.texture = ui_vp.get_texture()
	tr2.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr2.stretch_mode = TextureRect.STRETCH_SCALE
	tr2.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr2)


# ------------------------------------------------------------------ world
func ground_h(m: Vector2) -> float:
	var w := height_img.get_width()
	var x := clampi(int(m.x / 100.0 * w), 0, w - 1)
	var y := clampi(int(m.y / 100.0 * w), 0, w - 1)
	var c := height_img.get_pixel(x, y)
	return (round(c.r * 255.0) * 256.0 + round(c.g * 255.0)) / 65535.0 * max_h


func _build_world() -> void:
	var root := Node3D.new()
	view3d.add_child(root)

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color("3d4a86")
	psm.sky_horizon_color = Color("e8a07e")
	psm.ground_horizon_color = Color("c89090")
	psm.ground_bottom_color = Color("3b3366")
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("6f86c8")
	env.ambient_light_energy = 0.62
	env.fog_enabled = true
	env.fog_light_color = Color("d9a99a")
	env.fog_density = 0.0007
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.79, 0.62)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 700.0
	sun.shadow_bias = 0.06
	root.add_child(sun)
	sun.basis = Basis.looking_at(Vector3(0.86, -0.30, -0.42).normalized(), Vector3.UP)

	cam = Camera3D.new()
	cam.fov = 34.0
	cam.near = 0.1
	cam.far = 3000.0
	root.add_child(cam)

	# terrain
	var terrain := MeshInstance3D.new()
	terrain.mesh = _terrain_mesh()
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load(SHADERS + "terrain.gdshader")
	terrain_mat.set_shader_parameter("albedo_tex", _tex("albedo.png"))
	terrain_mat.set_shader_parameter("normal_tex", _tex("normal.png"))
	terrain_mat.set_shader_parameter("mask_tex", _tex("masks.png"))
	var noise := _tex("noise.png")
	terrain_mat.set_shader_parameter("noise_tex", noise)
	terrain_mat.set_shader_parameter("world_size", world_size)
	terrain.material_override = terrain_mat
	root.add_child(terrain)

	# sea
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1600, 1600)
	sea.mesh = pm
	sea.position = Vector3(world_size * 0.5, sea_level, world_size * 0.5)
	sea_mat = ShaderMaterial.new()
	sea_mat.shader = load(SHADERS + "sea.gdshader")
	var htex := ImageTexture.create_from_image(height_img)
	sea_mat.set_shader_parameter("height_tex", htex)
	sea_mat.set_shader_parameter("noise_tex", noise)
	sea_mat.set_shader_parameter("world_size", world_size)
	sea_mat.set_shader_parameter("max_h", max_h)
	sea_mat.set_shader_parameter("sea_level", sea_level)
	sea.material_override = sea_mat
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sea)

	# forest
	trees = MultiMeshInstance3D.new()
	trees.multimesh = _forest()
	root.add_child(trees)

	# villages: small 3D houses with roofs in each town's own hue, so towns read as places at every zoom
	_build_houses(root)

	# cloud bank, sitting below the peaks so the mountains break through it
	var clouds := MeshInstance3D.new()
	var cpm := PlaneMesh.new()
	cpm.size = Vector2(1600, 1600)
	clouds.mesh = cpm
	clouds.position = Vector3(world_size * 0.5, 13.0, world_size * 0.5)
	cloud_mat = ShaderMaterial.new()
	cloud_mat.shader = load(SHADERS + "clouds.gdshader")
	cloud_mat.set_shader_parameter("noise_tex", noise)
	clouds.material_override = cloud_mat
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(clouds)

	# hero marker (the real v5 sprite, frame 0, as a billboard)
	player = Sprite3D.new()
	player.texture = load("res://assets/sprites/v5/boy.png")
	player.region_enabled = true
	player.region_rect = Rect2(0, 0, 64, 96)
	player.pixel_size = 0.018
	player.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	player.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	player.offset = Vector2(0, 40)
	player.shaded = false
	root.add_child(player)

	# waypoint beam
	beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 120.0
	cyl.radial_segments = 8
	beam.mesh = cyl
	var bm := ShaderMaterial.new()
	bm.shader = load(SHADERS + "beam.gdshader")
	beam.material_override = bm
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)


func _terrain_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var step := world_size / float(MESH_RES - 1)
	for j in MESH_RES:
		for i in MESH_RES:
			var m := Vector2(i, j) / float(MESH_RES - 1) * 100.0
			verts.append(Vector3(i * step, ground_h(m), j * step))
			uvs.append(Vector2(i, j) / float(MESH_RES - 1))
			norms.append(Vector3.UP)
	for j in MESH_RES - 1:
		for i in MESH_RES - 1:
			var a := j * MESH_RES + i
			idx.append_array([a, a + 1, a + MESH_RES, a + 1, a + MESH_RES + 1, a + MESH_RES])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


func _build_houses(root: Node3D) -> void:
	var masks := _img("masks.png")
	var w := masks.get_width()
	var pal: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/palettes.json"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var spots: Array = []  ## [Vector3 pos, float yaw, Color roof, float size]
	for n in map.nodes:
		if n.kind != "town":
			continue
		var c := Vector2(n.pos[0], n.pos[2])
		var count := 70 if n.id == "hanyao" else 34
		var rad := 5.2 if n.id == "hanyao" else 3.6
		var roof := Color(pal.get(n.id, {}).get("slots", {}).get("roof", "#a05a3a"))
		var tries := 0
		var placed := 0
		while placed < count and tries < count * 12:
			tries += 1
			var p := c + Vector2.from_angle(rng.randf() * TAU) * rad * sqrt(rng.randf())
			var mm := masks.get_pixel(clampi(int(p.x / world_size * w), 0, w - 1), clampi(int(p.y / world_size * w), 0, w - 1))
			if mm.r > 0.2 or mm.g > 0.1:
				continue
			var m := p / world_size * 100.0
			var hh := ground_h(m)
			if hh < sea_level + 0.2:
				continue
			var ok := true
			for sp in spots:
				if Vector2(sp[0].x, sp[0].z).distance_to(p) < 0.62:
					ok = false
					break
			if not ok:
				continue
			var r2 := roof.lerp(Color("8a6a5a"), rng.randf() * 0.35)
			spots.append([Vector3(p.x, hh, p.y), snappedf(rng.randf() * PI, PI / 2.0) + rng.randf_range(-0.12, 0.12), r2, rng.randf_range(0.8, 1.25)])
			placed += 1
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(0.5, 0.32, 0.38)
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(0.62, 0.26, 0.5)
	for part in [[wall_mesh, 0.16, false], [roof_mesh, 0.45, true]]:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1.0
		part[0].material = mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = part[0]
		mm.instance_count = spots.size()
		for k in spots.size():
			var sp: Array = spots[k]
			var s: float = sp[3]
			var b := Basis(Vector3.UP, sp[1]).scaled(Vector3(s, s, s))
			mm.set_instance_transform(k, Transform3D(b, sp[0] + Vector3(0, part[1] * s, 0)))
			mm.set_instance_color(k, sp[2] if part[2] else Color("e8dccb"))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		root.add_child(mi)
	print("houses ", spots.size())


func _forest() -> MultiMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var w := forest_img.get_width()
	var step := 0.85
	var n := int(world_size / step)
	tree_base.clear()
	for j in n:
		for i in n:
			var x := (i + rng.randf()) * step
			var z := (j + rng.randf()) * step
			var d := forest_img.get_pixel(clampi(int(x / world_size * w), 0, w - 1), clampi(int(z / world_size * w), 0, w - 1)).r
			if rng.randf() < d * 0.75:
				var m := Vector2(x, z) / world_size * 100.0
				var col := Color("3c7c4e").lerp(Color("5f9a52"), rng.randf())
				if m.distance_to(Vector2(30, 22)) < 12.0 or m.distance_to(Vector2(40, 18)) < 6.0:
					col = Color("23503e").lerp(Color("2f6a4a"), rng.randf())  # cedars
				if m.distance_to(Vector2(60, 70)) < 9.0:
					col = Color("4c7a3a").lerp(Color("6f9a44"), rng.randf())  # banyan
				var s := rng.randf_range(0.75, 1.3)
				tree_base.append([Vector3(x, ground_h(m), z), col, s])
	# a tiered pine: three stacked cones (lit tops, dark skirts) read as a tree even at 3 px
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in [[0.36, 0.55, -0.22], [0.28, 0.45, 0.08], [0.18, 0.36, 0.34]]:
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = tier[0]
		c.height = tier[1]
		c.radial_segments = 6
		c.rings = 0
		c.cap_bottom = false
		st.append_from(c, 0, Transform3D(Basis(), Vector3(0, tier[2], 0)))
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.05
	trunk.bottom_radius = 0.06
	trunk.height = 0.3
	trunk.radial_segments = 4
	st.append_from(trunk, 0, Transform3D(Basis(), Vector3(0, -0.5, 0)))
	var cone := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	cone.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cone
	mm.instance_count = tree_base.size()
	for k in tree_base.size():
		var tb: Array = tree_base[k]
		var s: float = tb[2]
		tb.append(rng.randf() * TAU)
		tb.append(rng.randf_range(0.9, 1.3))
		mm.set_instance_transform(k, _tree_xform(tb, 1.0))
		mm.set_instance_color(k, tb[1])
	return mm


func _tree_xform(tb: Array, grow: float) -> Transform3D:
	## grow 1 = full tree; fogged land flattens its trees so the fog reads smooth, not speckled
	var s: float = tb[2]
	var ys: float = s * tb[4] * lerpf(0.12, 1.0, grow)
	return Transform3D(Basis(Vector3.UP, tb[3]).scaled(Vector3(s, ys, s)), tb[0] + Vector3(0, 0.62 * ys, 0))


# ------------------------------------------------------------------ state
func explored_circles() -> Array:
	var out := []
	for id in explored_ids:
		var n: Dictionary = nodes_by_id.get(id, {})
		if n.is_empty():
			continue
		var r := 24.0 if n.kind == "town" else 19.0
		if id == "hanyao":
			r = 28.0
		out.append(Vector4(n.pos[0], n.pos[2], r, 0))
	return out


func is_explored_at(p: Vector2) -> float:
	var e := 0.0
	for c in explored_circles():
		e = max(e, 1.0 - smoothstep(c.z * 0.55, c.z, p.distance_to(Vector2(c.x, c.y))))
	return e if fog_on else 1.0


func is_node_known(id: String) -> bool:
	var n: Dictionary = nodes_by_id[id]
	return is_explored_at(Vector2(n.pos[0], n.pos[2])) > 0.5


func _apply_explored() -> void:
	var arr := PackedVector4Array()
	var circles := explored_circles() if fog_on else [Vector4(100, 100, 600, 0)]
	for c in circles:
		arr.append(c)
	while arr.size() < 32:
		arr.append(Vector4(-9999, -9999, 1, 0))
	for mat in [terrain_mat, cloud_mat]:
		mat.set_shader_parameter("explored", arr)
		mat.set_shader_parameter("explored_count", circles.size())
	# trees in the fog take the fog colour on the CPU side
	var fogc := Color("a89fb8")
	for k in tree_base.size():
		var tb: Array = tree_base[k]
		var e := is_explored_at(Vector2(tb[0].x, tb[0].z))
		var c: Color = tb[1]
		var g := c.get_luminance()
		trees.multimesh.set_instance_color(k, c.lerp(Color(g, g, g).lerp(fogc, 0.85), (1.0 - e) * 0.95))
		trees.multimesh.set_instance_transform(k, _tree_xform(tb, e))


func apply_preset(name: String) -> void:
	var p: Dictionary = PRESETS[name]
	zoom = p.zoom
	focus_map = p.focus
	player_map = p.player
	explored_ids = p.explored.duplicate()
	waypoint_id = p.waypoint
	tooltip_id = p.tooltip
	show_links = p.links
	_apply_explored()
	_update_camera()


func cam_dist() -> float:
	return 7.0 * pow(60.0, zoom)


func _update_camera() -> void:
	var z := zoom
	var dist := cam_dist()
	var pitch := deg_to_rad(lerp(32.0, 58.0, smoothstep(0.0, 0.85, z)))
	var tm: Vector2 = player_map.lerp(focus_map, smoothstep(0.15, 0.75, z))
	var tgt := Vector3(tm.x / 100.0 * world_size, ground_h(tm) * (1.0 - smoothstep(0.3, 0.8, z)), tm.y / 100.0 * world_size)
	cam.position = tgt + Vector3(0, sin(pitch) * dist, cos(pitch) * dist)
	cam.look_at(tgt, Vector3.UP)

	var pp := Vector3(player_map.x / 100.0 * world_size, ground_h(player_map), player_map.y / 100.0 * world_size)
	player.position = pp
	player.visible = z < 0.32
	terrain_mat.set_shader_parameter("player_pos", pp)
	var rs := clampf(dist * 0.13, 1.6, 34.0)
	terrain_mat.set_shader_parameter("ring_radii", Vector3(rs * 0.45, rs, rs * 1.9))
	terrain_mat.set_shader_parameter("ring_width", dist * 0.0024)
	terrain_mat.set_shader_parameter("ring_alpha", 0.0 if z > 0.9 else 0.8)
	terrain_mat.set_shader_parameter("road_half_w", clampf(dist * 0.0013, 0.05, 0.38))
	terrain_mat.set_shader_parameter("path_alpha", 1.0 - smoothstep(0.2, 0.45, z))
	cloud_mat.set_shader_parameter("cover", lerp(0.46, 0.68, smoothstep(0.85, 1.0, z)))
	cloud_mat.set_shader_parameter("alpha_max", lerp(0.0, 0.92, smoothstep(0.2, 0.6, z)))
	beam.visible = waypoint_id != ""
	if beam.visible:
		var wn: Dictionary = nodes_by_id[waypoint_id]
		beam.position = Vector3(wn.pos[0], wn.pos[1] + 60.0, wn.pos[2])
		var bw := clampf(dist * 0.0035, 0.08, 1.2)
		beam.scale = Vector3(bw, 1, bw)


func _process(delta: float) -> void:
	t += delta
	for mat in [terrain_mat, sea_mat, cloud_mat]:
		mat.set_shader_parameter("time_s", t)
	_update_camera()
	overlay.queue_redraw()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom - 0.04, 0.0, 1.0)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom + 0.04, 0.0, 1.0)
	elif ev is InputEventKey and ev.pressed:
		var k: int = ev.keycode
		if k == KEY_EQUAL or k == KEY_KP_ADD:
			zoom = clampf(zoom - 0.05, 0.0, 1.0)
		elif k == KEY_MINUS or k == KEY_KP_SUBTRACT:
			zoom = clampf(zoom + 0.05, 0.0, 1.0)
		elif k == KEY_LEFT:
			focus_map.x -= 2.0
		elif k == KEY_RIGHT:
			focus_map.x += 2.0
		elif k == KEY_UP:
			focus_map.y -= 2.0
		elif k == KEY_DOWN:
			focus_map.y += 2.0
		elif k == KEY_F:
			fog_on = not fog_on
			_apply_explored()
		elif k == KEY_L:
			show_links = not show_links
		elif k >= KEY_1 and k <= KEY_5:
			apply_preset(PRESETS.keys()[k - KEY_1])


# ------------------------------------------------------------------ shots
func _run_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for name in PRESETS.keys():
		apply_preset(name)
		for i in 6:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(dir.path_join(name + ".png"))
		print("shot ", name)
	# zoom ladder: the same save, street to cloud sea, for the contact sheet
	apply_preset("2_region_trade_act4")
	tooltip_id = ""
	for z in [0.0, 0.25, 0.5, 0.7, 0.85, 1.0]:
		zoom = z
		_update_camera()
		for i in 5:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("ladder_%03d.png" % int(round(z * 100))))
	get_tree().quit()
