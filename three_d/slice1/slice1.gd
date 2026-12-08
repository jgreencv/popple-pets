extends Node3D
## Popple Pets 3D, Slice 1 greybox: Suiren (town 1) > causeway gate > Reedmarsh Causeway (road, Lv 5).
## Hero (Hunfolk Sword Master), wild Froggle (calm, stand beside it to build bond) and a
## Mudlet (Lv 7, notices you because it outlevels you). Faint > Light Contract (C) or Harvest (E).
## Run with `-- --demo` for the scripted capture run used for clips.

const T = preload("res://three_d/models/toon.gd")

const C_GRASS := Color("a3cf86")
const C_GRASS_DK := Color("97c47c")
const C_PLAZA := Color("cdc3cc")
const C_ROAD := Color("d9c29a")
const C_WATER := Color("8ccbe0")
const C_WALL := Color("ece2e4")
const C_ROOF := Color("a68fd8")
const C_TRIM := Color("8a6a92")
const C_WOOD := Color("a7805f")
const C_RED := Color("d0656a")
const C_STONE := Color("d3cdd8")
const C_LEAF := Color("93c47b")
const C_REED := Color("b9c98a")

const CAM_OFFSET := Vector3(0, 14.0, 9.4)
const LIFE_SKILLS := {"Gathering": 1}

var player: PP3DPlayer
var atlas: PP3DAtlas
var sun: DirectionalLight3D
var hud: PP3DHud
var cam: Camera3D
var popples: Array[PP3DWildPopple] = []
var road_pts: PackedVector3Array = PackedVector3Array()
var area := "suiren"
var quest_step := 0
var demo := false
var _cam_pull := 1.0
var _cam_lead := Vector3.ZERO
var _combat_t := 0.0
var _gate_pos := Vector3(0, 0, 21.5)


func _ready() -> void:
	demo = "--demo" in OS.get_cmdline_user_args()
	_env()
	_ground()
	_road()
	_town()
	_wilds()
	_spawn_player()
	_spawn_popples()
	hud = PP3DHud.new()
	add_child(hud)
	hud.player = player
	hud.cam = cam
	player.chain_changed.connect(hud.show_combo)
	player.charge_changed.connect(hud.show_charge)
	atlas = PP3DAtlas.new()
	atlas.position = Vector3(-100, -600, -100)
	add_child(atlas)
	atlas.selection_changed.connect(hud.atlas_card)
	await get_tree().process_frame
	hud.area_title("Suiren", "Hunto  ·  Town of Canals")
	if demo:
		_run_demo()


# ================================================================ world build
func _env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("9fc3ea")
	sm.sky_horizon_color = Color("f1dde6")
	sm.ground_horizon_color = Color("e9dbe4")
	sm.ground_bottom_color = Color("b9c9a8")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	# soft painterly finish: gentle bloom on highlights, slightly lifted and desaturated
	env.glow_enabled = true
	env.glow_intensity = 0.2
	env.glow_strength = 0.9
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.98
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 0.97
	# fog off: GL Compatibility fog washed the whole frame out; depth comes from the far hills instead
	env.fog_enabled = false
	env.fog_light_color = Color("efe2ea")
	env.fog_density = 0.006
	env.fog_sky_affect = 0.2
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color("ffe6c4")
	sun.light_energy = 0.95
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_blur = 1.6
	sun.shadow_opacity = 0.82
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 38.0
	cam.far = 260.0
	add_child(cam)


func _add(parent: Node3D, mesh: Mesh, color: Color, pos := Vector3.ZERO, scl := Vector3.ONE,
		rot := Vector3.ZERO, rim := 0.25) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = T.wmat(color, rim)
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _static_box(pos: Vector3, size: Vector3, rot_y := 0.0) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	sb.position = pos
	sb.rotation.y = rot_y
	add_child(sb)


func _ground() -> void:
	var g := PlaneMesh.new()
	g.size = Vector2(260, 260)
	_add(self, g, C_GRASS, Vector3(0, 0, -20))
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	sb.add_child(cs)
	add_child(sb)
	var pl := PlaneMesh.new()
	pl.size = Vector2(48, 40)
	_add(self, pl, C_PLAZA, Vector3(0, 0.005, 43))
	# soft darker meadow patches for depth (like painted grass shadows)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		var d := CylinderMesh.new()
		var r := rng.randf_range(2.5, 7.0)
		d.top_radius = r
		d.bottom_radius = r
		d.height = 0.01
		d.radial_segments = 20
		_add(self, d, C_GRASS_DK, Vector3(rng.randf_range(-28, 28), 0.004, rng.randf_range(-100, 14)),
			Vector3(1, 1, rng.randf_range(0.5, 1.2)))


func _road() -> void:
	var c := Curve3D.new()
	for p in [Vector3(0, 0, 62), Vector3(0, 0, 24), Vector3(1.5, 0, 8), Vector3(-2.5, 0, -8),
			Vector3(3.5, 0, -28), Vector3(-1.5, 0, -48), Vector3(2.5, 0, -70), Vector3(0, 0, -105)]:
		c.add_point(p)
	for i in range(1, c.point_count - 1):
		var a := c.get_point_position(i - 1)
		var b := c.get_point_position(i + 1)
		var tan := (b - a) * 0.22
		c.set_point_in(i, -tan)
		c.set_point_out(i, tan)
	c.bake_interval = 0.8
	road_pts = c.get_baked_points()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in road_pts.size() - 1:
		var a := road_pts[i]
		var b := road_pts[i + 1]
		var dir := (b - a).normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		var wa := 1.35 + 0.15 * sin(i * 0.7)
		var wb := 1.35 + 0.15 * sin((i + 1) * 0.7)
		var y := 0.012
		var p0 := a + side * wa + Vector3(0, y, 0)
		var p1 := a - side * wa + Vector3(0, y, 0)
		var p2 := b + side * wb + Vector3(0, y, 0)
		var p3 := b - side * wb + Vector3(0, y, 0)
		st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(p2)
		st.add_vertex(p1); st.add_vertex(p3); st.add_vertex(p2)
	_add(self, st.commit(), C_ROAD)


func _house(pos: Vector3, rot_y: float, w := 4.0, d := 3.2, h := 2.6) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot_y
	add_child(n)
	_add(n, T.box(Vector3(w + 0.3, 0.3, d + 0.3)), C_STONE, Vector3(0, 0.15, 0))
	_add(n, T.box(Vector3(w, h, d)), C_WALL, Vector3(0, h / 2 + 0.3, 0))
	var roof := T.prism(Vector3(w + 0.9, 1.4, d + 0.9))
	_add(n, roof, C_ROOF, Vector3(0, h + 0.3 + 0.7, 0), Vector3.ONE, Vector3(0, PI / 2, 0))
	_add(n, T.box(Vector3(w + 0.05, 0.14, d + 0.05)), C_TRIM, Vector3(0, h + 0.3, 0))
	_add(n, T.box(Vector3(0.9, 1.5, 0.08)), C_WOOD, Vector3(0, 1.05, d / 2 + 0.02))
	for sx in [-1.2, 1.2]:
		_add(n, T.box(Vector3(0.7, 0.6, 0.06)), Color("f6d9a0"), Vector3(sx, 1.6, d / 2 + 0.02))
	_static_box(pos + Vector3(0, 1.5, 0), Vector3(w + 0.3, 3.0, d + 0.3), rot_y)


func _lantern(pos: Vector3) -> void:
	_add(self, T.cyl(0.05, 0.06, 1.6), C_WOOD, pos + Vector3(0, 0.8, 0))
	var orb := MeshInstance3D.new()
	orb.mesh = T.sphere(0.18)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("ffd59a")
	orb.material_override = m
	orb.position = pos + Vector3(0, 1.7, 0)
	add_child(orb)


func _tree(pos: Vector3, s := 1.0) -> void:
	_add(self, T.cyl(0.14 * s, 0.22 * s, 2.0 * s), C_WOOD, pos + Vector3(0, s, 0))
	_add(self, T.sphere(1.2 * s), C_LEAF, pos + Vector3(0, 2.5 * s, 0))
	_add(self, T.sphere(0.85 * s), C_LEAF.lightened(0.08), pos + Vector3(0.6 * s, 3.1 * s, 0.3 * s))
	_add(self, T.sphere(0.8 * s), C_LEAF.darkened(0.06), pos + Vector3(-0.7 * s, 2.2 * s, -0.2 * s))
	_static_box(pos + Vector3(0, 1, 0), Vector3(0.5, 2, 0.5) * s)


func _rock(pos: Vector3, s := 1.0) -> void:
	_add(self, T.sphere(0.8 * s), C_STONE, pos + Vector3(0, 0.3 * s, 0), Vector3(1.3, 0.75, 1.0))
	_add(self, T.sphere(0.5 * s), C_STONE.lightened(0.06), pos + Vector3(0.5 * s, 0.25 * s, 0.4 * s))
	_add(self, T.sphere(0.45 * s), Color("b5cf92"), pos + Vector3(-0.1 * s, 0.75 * s, -0.1 * s), Vector3(1.4, 0.35, 1.2))
	_static_box(pos + Vector3(0, 0.5, 0), Vector3(1.9, 1.0, 1.5) * s)


func _town() -> void:
	# canal + Lily-Arch Bridge
	var canal := PlaneMesh.new()
	canal.size = Vector2(70, 3.2)
	_add(self, canal, C_WATER, Vector3(0, 0.02, 34), Vector3.ONE, Vector3.ZERO, 0.6)
	for side in [-1, 1]:
		_add(self, T.box(Vector3(70, 0.35, 0.35)), C_STONE, Vector3(0, 0.12, 34 + side * 1.7))
		_static_box(Vector3(-19.3, 0.5, 34 + side * 0.0), Vector3(35, 1, 3.4))
		_static_box(Vector3(19.3, 0.5, 34), Vector3(35, 1, 3.4))
	if PP3DKit.USE_KIT:
		_town_kit()
		return
	_add(self, T.box(Vector3(3.2, 0.12, 4.0)), C_WOOD, Vector3(0, 0.06, 34))
	for sx in [-1.55, 1.55]:
		var arch := _add(self, T.torus(1.9, 2.1), C_RED, Vector3(sx, 0.0, 34), Vector3(1, 1, 1.0), Vector3(0, PI / 2, PI / 2))
		arch.scale = Vector3(1, 0.6, 1)
		for z in [32.2, 35.8]:
			_add(self, T.cyl(0.08, 0.08, 1.1), C_RED, Vector3(sx, 0.55, z))
	# houses (Canal Row north of the canal, Dock Street south)
	for z in [40.0, 46.5, 53.0, 59.5]:
		_house(Vector3(-7.2, 0, z), PI / 2)
		_house(Vector3(7.2, 0, z), -PI / 2)
	for z in [42.0, 52.0]:
		_house(Vector3(-15, 0, z), PI / 2, 5.0, 3.6, 3.0)
		_house(Vector3(15, 0, z), -PI / 2, 5.0, 3.6, 3.0)
	_house(Vector3(-8, 0, 27.5), PI / 2, 3.5, 3.0, 2.2)
	_house(Vector3(8.5, 0, 27.5), -PI / 2, 3.5, 3.0, 2.2)
	for z in [38.0, 44.0, 50.0, 56.0, 30.0, 25.0]:
		_lantern(Vector3(-2.6, 0, z))
		_lantern(Vector3(2.6, 0, z))
	for p in [Vector3(-11, 0, 37.5), Vector3(11.5, 0, 37.5), Vector3(-4.5, 0, 62), Vector3(4.5, 0, 62)]:
		_tree(p, 0.9)
	# causeway gate (original design: two cedar posts, plum beam, hanging board)
	for sx in [-2.3, 2.3]:
		_add(self, T.cyl(0.18, 0.22, 3.6), C_RED, _gate_pos + Vector3(sx, 1.8, 0))
		_static_box(_gate_pos + Vector3(sx, 1.8, 0), Vector3(0.45, 3.6, 0.45))
	_add(self, T.box(Vector3(6.0, 0.3, 0.4)), C_TRIM, _gate_pos + Vector3(0, 3.55, 0))
	_add(self, T.box(Vector3(5.2, 0.18, 0.3)), C_RED, _gate_pos + Vector3(0, 3.1, 0))
	_add(self, T.box(Vector3(1.8, 0.6, 0.08)), C_WALL, _gate_pos + Vector3(0, 2.55, 0.05))
	var sign := Label3D.new()
	sign.text = "Reedmarsh Causeway"
	sign.font_size = 28
	sign.pixel_size = 0.004
	sign.modulate = C_TRIM
	sign.outline_size = 0
	sign.position = _gate_pos + Vector3(0, 2.55, 0.1)
	add_child(sign)
	# town edge fences
	for sx in [-1, 1]:
		_add(self, T.box(Vector3(18, 0.6, 0.15)), C_WOOD, Vector3(sx * 11.4, 0.4, 22.5))
		_static_box(Vector3(sx * 11.4, 0.6, 22.5), Vector3(18, 1.2, 0.3))


# ---------------------------------------------------------------- Suiren kit (PP3DKit.USE_KIT)
## Places a kit piece at pos facing direction `face` (models face -Z), returns it.
func _kit(name: String, pos: Vector3, face := Vector3(0, 0, -1), h := -1.0) -> Node3D:
	var k := PP3DKit.spawn(name, h)
	k.position = pos
	k.rotation.y = atan2(-face.x, -face.z)
	add_child(k)
	return k


## Kit building + a box collider over its footprint (inset: roofs and porches overhang).
func _kit_building(name: String, pos: Vector3, face: Vector3, h := -1.0) -> Node3D:
	var k := PP3DKit.spawn(name, h)
	var a := PP3DKit.aabb(k)  # local footprint, before placing
	k.position = pos
	k.rotation.y = atan2(-face.x, -face.z)
	add_child(k)
	var c := a.get_center()
	var off := Basis(Vector3.UP, k.rotation.y) * Vector3(c.x, 0, c.z)
	_static_box(pos + off + Vector3(0, 1.5, 0), Vector3(a.size.x * 0.82, 3.0, a.size.z * 0.82), k.rotation.y)
	return k


func _town_kit() -> void:
	# Lily-Arch Bridge: kit arch bridge over the canal, with a walkable deck ramp
	var bh := 2.6
	_kit("bridge", Vector3(0, 0, 34), Vector3(0, 0, -1), bh)
	var s := bh / 3.2  # deck profile measured on the 3.2 m bridge: (z, deck y) from the centre out
	var prof := [[0.0, 2.37], [0.8, 2.25], [1.6, 2.0], [2.4, 1.6], [3.0, 1.12], [3.5, 0.75], [4.9, 0.0]]
	var pts := PackedVector3Array()
	for q in prof:
		for sz in [-1.0, 1.0]:
			for sx in [-0.95, 0.95]:
				pts.append(Vector3(sx, (q[1] - 0.1) * s, sz * q[0] * s))
	for sx in [-0.95, 0.95]:
		pts.append(Vector3(sx, -0.2, 0))
	var deck := StaticBody3D.new()
	var dcs := CollisionShape3D.new()
	var cps := ConvexPolygonShape3D.new()
	cps.points = pts
	dcs.shape = cps
	deck.add_child(dcs)
	deck.position = Vector3(0, 0, 34)
	add_child(deck)
	for sx in [-1.12, 1.12]:  # rails: no stepping off the arch onto the canal blockers
		_static_box(Vector3(sx, 1.5, 34), Vector3(0.18, 3.0, 5.6))
	# houses (Canal Row north of the canal, Dock Street south): kit house / shop mix, doors to the road
	var west := ["shop", "house", "house", "shop"]
	var east := ["house", "shop", "house", "house"]
	var rows := [40.0, 46.5, 53.0, 59.5]
	for i in rows.size():
		_kit_building(west[i], Vector3(-7.4, 0, rows[i]), Vector3(1, 0, 0))
		_kit_building(east[i], Vector3(7.4, 0, rows[i]), Vector3(-1, 0, 0))
	_kit_building("house", Vector3(-15, 0, 42), Vector3(1, 0, 0), 5.0)
	_kit_building("shop", Vector3(15, 0, 42.5), Vector3(-1, 0, 0))
	_kit_building("shop", Vector3(-15, 0, 52), Vector3(1, 0, 0))
	_kit_building("house", Vector3(15, 0, 52), Vector3(-1, 0, 0), 5.0)
	_kit_building("house", Vector3(-8.2, 0, 27.3), Vector3(1, 0, 0), 4.0)
	_kit_building("house", Vector3(8.6, 0, 27.3), Vector3(-1, 0, 0), 4.0)
	# stilt houses along the water, fronts over the canal
	_kit_building("stilt", Vector3(-12.8, 0, 37.5), Vector3(0, 0, -1))
	_kit_building("stilt", Vector3(13.4, 0, 37.5), Vector3(0, 0, -1))
	_kit_building("stilt", Vector3(-16.5, 0, 30.4), Vector3(0, 0, 1))
	_kit_building("stilt", Vector3(17.0, 0, 30.4), Vector3(0, 0, 1))
	# dock sections along the canal edge (they sit over the water, behind the canal blockers)
	for x in [-4.9, -8.3, 4.9, 8.3]:
		_kit("dock", Vector3(x, 0, 32.95), Vector3(1, 0, 0))
	for x in [-5.6, 6.2]:
		_kit("dock", Vector3(x, 0, 35.05), Vector3(1, 0, 0))
	# two moored boats with a slow bob
	for b in [[Vector3(-12.6, -0.16, 33.95), Vector3(1, 0, 0.06)], [Vector3(12.8, -0.16, 34.0), Vector3(-1, 0, 0.05)]]:
		var boat := _kit("boat", b[0], b[1])
		var tw := boat.create_tween().set_loops()
		tw.tween_property(boat, "position:y", b[0].y + 0.05, 1.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(boat, "position:y", b[0].y - 0.02, 1.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# lanterns along the street, lamps hanging over the road
	for z in [38.0, 44.0, 50.0, 56.0, 30.0, 25.0]:
		_kit("lantern", Vector3(-2.7, 0, z), Vector3(1, 0, 0))
		_kit("lantern", Vector3(2.7, 0, z), Vector3(-1, 0, 0))
		_static_box(Vector3(-2.7, 1.0, z), Vector3(0.3, 2.0, 0.3))
		_static_box(Vector3(2.7, 1.0, z), Vector3(0.3, 2.0, 0.3))
	# willows by the canal and at the north end of the street
	for wp in [[Vector3(-12.0, 0, 26.2), 5.5], [Vector3(12.6, 0, 26.0), 5.2], [Vector3(-4.8, 0, 62.2), 5.0],
			[Vector3(4.8, 0, 62.2), 5.4]]:
		_willow(wp[0], wp[1])
	# causeway gate: the kit gatehouse, front toward town; collision on both wings, open arch
	var gh := 5.2
	_kit("gate", _gate_pos, Vector3(0, 0, 1), gh)
	_static_box(_gate_pos + Vector3(-3.72, 1.5, 0.6), Vector3(3.76, 3.0, 2.4))
	_static_box(_gate_pos + Vector3(3.64, 1.5, 0.6), Vector3(4.72, 3.0, 2.4))
	var sign := Label3D.new()
	sign.text = "Reedmarsh Causeway"
	sign.font_size = 28
	sign.pixel_size = 0.004
	sign.modulate = Color("fff1dc")
	sign.outline_modulate = C_TRIM
	sign.outline_size = 6
	sign.position = _gate_pos + Vector3(-0.3, 3.0, 2.05)
	add_child(sign)
	# town edge fences, outside the gate wings
	for sx in [-1, 1]:
		_add(self, T.box(Vector3(15, 0.6, 0.15)), C_WOOD, Vector3(sx * 13.2, 0.4, 22.5))
		_static_box(Vector3(sx * 13.2, 0.6, 22.5), Vector3(15, 1.2, 0.3))


func _willow(pos: Vector3, h: float) -> void:
	var k := _kit("willow", pos, Vector3(0, 0, -1), h)
	k.rotation.y = fmod(pos.x * 1.7 + pos.z * 0.9, TAU)
	_static_box(pos + Vector3(0, 1, 0), Vector3(0.7, 2, 0.7) * (h / 6.5))


func _wilds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# ponds
	for pd in [[Vector3(7.5, 0, -20), 3.2], [Vector3(-9, 0, -46), 4.2], [Vector3(9, 0, -66), 3.0]]:
		var m := CylinderMesh.new()
		m.top_radius = pd[1]
		m.bottom_radius = pd[1]
		m.height = 0.02
		m.radial_segments = 28
		_add(self, m, C_WATER, pd[0] + Vector3(0, 0.015, 0), Vector3(1.25, 1, 0.85), Vector3.ZERO, 0.6)
	# reeds (multimesh) ringing the ponds + tall meadow tufts everywhere
	var reed_mm := MultiMesh.new()
	reed_mm.transform_format = MultiMesh.TRANSFORM_3D
	reed_mm.mesh = T.cyl(0.01, 0.035, 1.0, 5)
	reed_mm.instance_count = 420
	for i in reed_mm.instance_count:
		var pd: Array = [[Vector3(7.5, 0, -20), 3.2], [Vector3(-9, 0, -46), 4.2], [Vector3(9, 0, -66), 3.0]][i % 3]
		var a := rng.randf() * TAU
		var r: float = pd[1] * rng.randf_range(0.95, 1.35)
		var h := rng.randf_range(0.6, 1.3)
		var tf := Transform3D(Basis().scaled(Vector3(1, h, 1)).rotated(Vector3(1, 0, 0), rng.randf_range(-0.15, 0.15)),
			pd[0] + Vector3(cos(a) * r * 1.25, h * 0.5, sin(a) * r * 0.85))
		reed_mm.set_instance_transform(i, tf)
	var rmi := MultiMeshInstance3D.new()
	rmi.multimesh = reed_mm
	rmi.material_override = T.wmat(C_REED)
	add_child(rmi)
	var tuft_mm := MultiMesh.new()
	tuft_mm.transform_format = MultiMesh.TRANSFORM_3D
	tuft_mm.mesh = T.prism(Vector3(0.22, 0.32, 0.04))
	tuft_mm.instance_count = 2200
	for i in tuft_mm.instance_count:
		var p := Vector3(rng.randf_range(-30, 30), 0.14, rng.randf_range(-104, 20))
		var tf := Transform3D(Basis().rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.4)), p)
		tuft_mm.set_instance_transform(i, tf)
	var tmi := MultiMeshInstance3D.new()
	tmi.multimesh = tuft_mm
	tmi.material_override = T.wmat(C_GRASS.lightened(0.12), 0.2)
	add_child(tmi)
	# rocks + trees framing the road
	for p in [Vector3(-7, 0, 4), Vector3(9, 0, -6), Vector3(-6, 0, -26), Vector3(12, 0, -36), Vector3(-12, 0, -60),
			Vector3(6, 0, -82), Vector3(-5, 0, -90)]:
		_rock(p, rng.randf_range(0.9, 1.8))
	for i in 34:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := rng.randf_range(-104, 16)
		var tp := Vector3(side * rng.randf_range(13, 30), 0, z)
		var ts := rng.randf_range(0.9, 1.5)
		if PP3DKit.USE_KIT and i % 4 == 1:
			_willow(tp, 4.2 * ts)  # some meadow trees become willows
		else:
			_tree(tp, ts)
	# far layered hills for depth
	for i in 9:
		var s := rng.randf_range(14, 26)
		_add(self, T.sphere(s), Color("b6cfa4").lerp(Color("c9cbe0"), rng.randf()), Vector3(rng.randf_range(-70, 70), -s * 0.55, -130 - rng.randf_range(0, 30)))
	# hard bounds
	for b in [[Vector3(-31, 1, -40), Vector3(1, 2, 150)], [Vector3(31, 1, -40), Vector3(1, 2, 150)],
			[Vector3(0, 1, -107), Vector3(64, 2, 1)], [Vector3(0, 1, 64), Vector3(64, 2, 1)]]:
		_static_box(b[0], b[1])


func _spawn_player() -> void:
	player = PP3DPlayer.new()
	player.world = self
	player.position = Vector3(0, 0.05, 56)
	add_child(player)
	cam.global_position = player.global_position + CAM_OFFSET
	cam.look_at(player.global_position + Vector3(0, 0.6, 0))


func _spawn_popples() -> void:
	var defs := [
		{"species": "froggle", "display_name": "Froggle", "level": 5, "aggro_radius": 0.0, "hp_max": 40.0,
			"harvest_item": "Dew Gel", "harvest_skill": "Gathering", "harvest_need": 1, "pos": Vector3(4.2, 0, -16.5)},
		{"species": "froggle", "display_name": "Froggle", "level": 5, "aggro_radius": 0.0, "hp_max": 40.0,
			"harvest_item": "Dew Gel", "harvest_skill": "Gathering", "harvest_need": 1, "pos": Vector3(11, 0, -62)},
		{"species": "mudlet", "display_name": "Mudlet", "level": 7, "aggro_radius": 7.0, "hp_max": 90.0,
			"harvest_item": "Shed Buffalo Hair", "harvest_skill": "Gathering", "harvest_need": 1, "pos": Vector3(-3.5, 0, -40)},
		{"species": "foxkit", "display_name": "Fox Kit", "level": 6, "aggro_radius": 0.0, "hp_max": 55.0,
			"harvest_item": "Ember Fluff", "harvest_skill": "Tending", "harvest_need": 3, "pos": Vector3(-12, 0, -78)},
	]
	for d in defs:
		var w := PP3DWildPopple.new()
		for k in d:
			if k != "pos":
				w.set(k, d[k])
		w.position = d.pos
		w.player = player
		w.world = self
		add_child(w)
		popples.append(w)


# ================================================================ world API (used by player / popples)
func targets() -> Array:
	var out := []
	for p in popples:
		if is_instance_valid(p) and p.state in [PP3DWildPopple.S.CALM, PP3DWildPopple.S.CURIOUS, PP3DWildPopple.S.HOSTILE]:
			out.append(p)
	return out


func nearest_target(from: Vector3, max_d: float) -> Node3D:
	var best: Node3D = null
	var bd := max_d
	for t in targets():
		var d: float = from.distance_to(t.global_position)
		if d < bd:
			bd = d
			best = t
	return best


func partner() -> PP3DWildPopple:
	for p in popples:
		if is_instance_valid(p) and p.state == PP3DWildPopple.S.PARTNER:
			return p
	return null


func toast(t: String) -> void:
	hud.toast(t)


func float_text(pos: Vector3, t: String) -> void:
	var l := Label3D.new()
	l.text = t
	l.font_size = 40
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color("fff4dc")
	l.outline_modulate = Color("c25a5f")
	l.outline_size = 10
	l.no_depth_test = true
	l.position = pos
	add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", pos.y + 0.9, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


func on_player_hurt(_dmg: float) -> void:
	_combat_t = 3.0


func on_bonded(p: PP3DWildPopple) -> void:
	toast("%s is at ease with you  ·  Bond ready" % p.display_name)
	if quest_step == 1:
		quest_step = 2
		hud.set_quest("First Steps", "Spar with Froggle until it faints, then choose: Light Contract or Harvest")


func _light_ring(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = T.torus(0.9, 1.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.88, 0.55, 0.9)
	mi.material_override = m
	mi.position = at + Vector3(0, 0.1, 0)
	mi.scale = Vector3(0.2, 1, 0.2)
	add_child(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.6, 1, 1.6), 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "position:y", at.y + 1.2, 1.0)
	tw.tween_property(m, "albedo_color:a", 0.0, 1.0).set_delay(0.4)
	tw.chain().tween_callback(mi.queue_free)


# ================================================================ interaction
func _near_fainted() -> PP3DWildPopple:
	for p in popples:
		if is_instance_valid(p) and p.state == PP3DWildPopple.S.FAINTED and p.global_position.distance_to(player.global_position) < 2.6:
			return p
	return null


func try_contract() -> void:
	var p := _near_fainted()
	if p == null:
		return
	if p.bond < 1.0:
		toast("%s doesn't know you yet  ·  stand beside wild Popples to build bond" % p.display_name)
		return
	player.model.play("contract")
	_light_ring(p.global_position)
	p.become_partner()
	toast("Light Contract formed  ·  %s joined your party" % p.display_name)
	if quest_step <= 2:
		quest_step = 3
		hud.set_quest("First Steps", "Mudlet Lv 7 roams the causeway  ·  Popples above your level will notice you")


func try_harvest() -> void:
	var p := _near_fainted()
	if p == null:
		return
	if LIFE_SKILLS.get(p.harvest_skill, 0) < p.harvest_need:
		toast("Harvest needs %s Lv %d" % [p.harvest_skill, p.harvest_need])
		return
	player.model.play("carve")
	var n := 2 if p.species == "froggle" else 3
	toast("Obtained %s ×%d  ·  in pouch" % [p.harvest_item, n])
	toast("%s  +12 XP" % p.harvest_skill)
	p.revive_and_leave()
	if quest_step == 3:
		quest_step = 4
		hud.set_quest("First Steps", "Follow the causeway north to Ashibe")


# ================================================================ loop
func _input(e: InputEvent) -> void:
	if demo:
		return
	if e is InputEventKey and not e.echo:
		var k: int = e.physical_keycode
		if e.pressed:
			_verb_down(k)
		elif k == KEY_J:
			player.attack_up()


func _verb_down(k: int) -> void:
	match k:
		KEY_J: player.attack_down()
		KEY_Q: player.finisher()
		KEY_K: player.dodge()
		KEY_R: player.dash()
		KEY_SPACE: player.jump()
		KEY_C: try_contract()
		KEY_E: try_harvest()
		KEY_L: _assist()
		KEY_M: _toggle_atlas()
		KEY_A, KEY_LEFT: if atlas.visible: atlas.cycle(-1)
		KEY_D, KEY_RIGHT: if atlas.visible: atlas.cycle(1)


func _toggle_atlas() -> void:
	if atlas.visible:
		atlas.close()
		cam.current = true
		sun.visible = true
		hud.atlas_card({})
	else:
		player.move_in = Vector2.ZERO
		sun.visible = false
		atlas.open(_progress())


func _assist() -> void:
	var pt := partner()
	if pt == null:
		toast("No partner Popple yet")
		return
	pt.assist(nearest_target(player.global_position, 8.0))


func _progress() -> float:
	return clampf((24.0 - player.global_position.z) / 140.0, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if not demo and atlas.visible:
		player.move_in = Vector2.ZERO
	elif not demo:
		var v := Vector2(
			float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
		player.move_in = v
		player.sprint_held = Input.is_physical_key_pressed(KEY_SHIFT)
	# area changes
	var z := player.global_position.z
	if area == "suiren" and z < _gate_pos.z - 1.5:
		area = "road_1_2"
		hud.area_title("Reedmarsh Causeway", "Hunto  ·  Road  ·  Lv 5")
		if quest_step == 0:
			quest_step = 1
			hud.set_quest("First Steps", "Stand beside a wild Froggle until it is at ease")
	elif area == "road_1_2" and z > _gate_pos.z + 1.5:
		area = "suiren"
		hud.area_title("Suiren", "Hunto  ·  Town of Canals")
	# combat state + camera
	var hostile := false
	for p in popples:
		if is_instance_valid(p) and p.state == PP3DWildPopple.S.HOSTILE and p.global_position.distance_to(player.global_position) < 12.0:
			hostile = true
	_combat_t = maxf(0.0, _combat_t - delta)
	if hostile:
		_combat_t = 2.5
	hud.set_mode("combat" if _combat_t > 0.0 else "explore")
	var pull := 1.12 if _combat_t > 0.0 else 1.0
	_cam_pull = lerpf(_cam_pull, pull, 1.0 - exp(-2.0 * delta))
	# soft follow with a little look-ahead in the move direction (glides, never snaps)
	var lead := Vector3(player.velocity.x, 0, player.velocity.z) * 0.22
	_cam_lead = _cam_lead.lerp(lead, 1.0 - exp(-2.5 * delta))
	var want := player.global_position * Vector3(1, 0, 1) + _cam_lead + CAM_OFFSET * _cam_pull + Vector3(0, player.global_position.y * 0.5, 0)
	cam.global_position = cam.global_position.lerp(want, 1.0 - exp(-4.0 * delta))
	cam.look_at(cam.global_position - CAM_OFFSET + Vector3(0, 0.6, 0))


func _process(_delta: float) -> void:
	var plates := []
	var prompts := []
	for p in popples:
		if not is_instance_valid(p) or p.state == PP3DWildPopple.S.GONE:
			continue
		var d := p.global_position.distance_to(player.global_position)
		if d > 14.0:
			continue
		var top := p.global_position + Vector3(0, PP3DPopple.HEIGHTS.get(p.species, 0.3) + 0.45, 0)
		var is_partner := p.state == PP3DWildPopple.S.PARTNER
		plates.append([top, p.display_name, p.level, p.hp / p.hp_max, p.state == PP3DWildPopple.S.HOSTILE,
			p.state == PP3DWildPopple.S.HOSTILE or (p.hp < p.hp_max and not is_partner)])
		if p.state == PP3DWildPopple.S.CURIOUS and p.bond < 1.0:
			prompts.append([top, "Stay", "Stand still  ·  bond %d%%" % int(p.bond * 100), true])
		elif p.state == PP3DWildPopple.S.FAINTED and d < 2.6:
			var can_c := p.bond >= 1.0
			prompts.append([top, "C", "Light Contract" if can_c else "Light Contract  ·  bond too low", can_c])
			var can_h: bool = LIFE_SKILLS.get(p.harvest_skill, 0) >= p.harvest_need
			prompts.append([top, "E", ("Harvest %s" % p.harvest_item) if can_h else ("Harvest  ·  needs %s Lv %d" % [p.harvest_skill, p.harvest_need]), can_h])
	if player.global_position.distance_to(_gate_pos) < 4.0:
		prompts.append([_gate_pos + Vector3(0, 1.5, 0), "↑", "Depart for Reedmarsh Causeway  ·  Afternoon", true])
	hud.draw_world([] if atlas.visible else plates, [] if atlas.visible else prompts)


# ================================================================ demo autopilot (clip capture)
func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, true).timeout


func _walk_to(target: Vector3, sprint := false, stop := 0.4, timeout := 12.0) -> void:
	var t := 0.0
	player.sprint_held = sprint
	while t < timeout:
		var d := target - player.global_position
		d.y = 0
		if d.length() < stop:
			break
		var n := d.normalized()
		player.move_in = Vector2(n.x, n.z)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	player.move_in = Vector2.ZERO
	player.sprint_held = false


func _follow_road(to_z: float, sprint := false) -> void:
	for p in road_pts:
		if p.z < player.global_position.z - 0.5 and p.z >= to_z:
			if fmod(p.z, 4.0) < 0.8:
				await _walk_to(p, sprint, 0.9, 3.0)
	await _walk_to(_road_at(to_z), sprint, 0.6, 4.0)


func _road_at(z: float) -> Vector3:
	var best := road_pts[0]
	for p in road_pts:
		if absf(p.z - z) < absf(best.z - z):
			best = p
	return best


func _tap_j(hold := 0.06) -> void:
	player.attack_down()
	await _wait(hold)
	player.attack_up()


func _run_demo() -> void:
	await _wait(1.6)
	await _follow_road(38.0)
	await _follow_road(23.0)
	await _wait(0.8)
	await _follow_road(12.0)
	await _wait(1.2)
	_toggle_atlas()
	await _wait(2.4)
	atlas.cycle(1)
	await _wait(2.0)
	atlas.cycle(1)
	await _wait(1.8)
	_toggle_atlas()
	await _wait(0.4)
	await _follow_road(2.0, true)
	player.jump()
	await _follow_road(-6.0, true)
	player.move_in = Vector2(0.3, -1)
	player.dash()
	await _wait(0.3)
	var frog: PP3DWildPopple = popples[0]
	var bt := 0.0
	while frog.bond < 1.0 and bt < 9.0:
		if frog.global_position.distance_to(player.global_position) > 1.9:
			await _walk_to(frog.global_position + Vector3(-1.2, 0, 0.5), false, 0.3, 3.0)
		await _wait(0.25)
		bt += 0.25
	await _wait(0.6)
	# spar
	await _walk_to(frog.global_position, false, 1.3)
	await _tap_j()
	await _wait(0.28)
	await _tap_j()
	await _wait(0.28)
	await _tap_j()
	await _wait(0.3)
	player.finisher()
	await _wait(1.2)
	if frog.state != PP3DWildPopple.S.FAINTED:
		await _walk_to(frog.global_position, false, 1.2)
		await _tap_j()
		await _wait(0.4)
		await _tap_j()
		await _wait(0.8)
	await _walk_to(frog.global_position, false, 1.5)
	await _wait(1.4)
	try_contract()
	await _wait(2.6)
	# Mudlet: aggro by level
	await _follow_road(-30.0)
	var mud: PP3DWildPopple = popples[2]
	await _walk_to(mud.global_position, false, 5.5, 4.0)
	await _wait(1.0)
	player.move_in = Vector2(1, 0.2)
	player.dodge()
	await _wait(0.4)
	player.move_in = Vector2.ZERO
	player.attack_down()
	await _wait(1.1)
	var d := mud.global_position - player.global_position
	player.facing = Vector3(d.x, 0, d.z).normalized()
	player.attack_up()
	await _wait(0.6)
	for i in 3:
		await _walk_to(mud.global_position, false, 1.4, 1.5)
		await _tap_j()
		await _wait(0.3)
	_assist()
	await _wait(0.7)
	var tries := 0
	while mud.state != PP3DWildPopple.S.FAINTED and tries < 8:
		await _walk_to(mud.global_position, false, 1.4, 1.5)
		await _tap_j()
		await _wait(0.35)
		tries += 1
	await _wait(1.0)
	await _walk_to(mud.global_position, false, 1.8)
	await _wait(1.4)
	try_contract()
	await _wait(1.6)
	try_harvest()
	await _wait(3.0)
	await _follow_road(-58.0, true)
	await _wait(2.0)
	get_tree().quit()
