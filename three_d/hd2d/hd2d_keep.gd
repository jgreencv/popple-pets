class_name HD2DKeep
extends Node3D
## The Pale Keep as a place you walk around (Jerome, Dec 23 8:58 AM, ALIGNMENT PP-S62; order PP-S66, built PP-S70):
## "we want to have also a playable area in that scene too ... the player will come back to that scene through the
## story." Laid out from the story lane's map (PP-S64, first-hour-2026-12-23/pale-keep/Popple-Pets-Pale-Keep-map.png):
##   1 landing court (the star), 2 sunrise terrace, 3 overlook, 4 three lights, 5 long walk, 6 falling step,
##   7 the keep and its great door (closed for now).
## North is up the screen, east is right; the sunrise is always on the east side. Pale stone over a sea of clouds,
## built in code with pixel textures at 16 texels per unit, like HD2DRoom. It stands far from the town (ORIGIN).

const ORIGIN := Vector3(200.0, 0.0, -200.0)
const TPU := 16
## The floor's extent, in local units: x west to east, z north to south.
const X0 := -21.0
const X1 := 26.0
const Z0 := -16.0
const Z1 := 15.5
## Places (local).
const COURT_R := 6.2
const OVERLOOK := Vector2(8.2, -12.2)
const OVERLOOK_R := 2.4
const LIGHTS := Vector2(0.0, 11.0)
const LIGHTS_R := 3.4
const STEP := Vector2(22.8, 0.0)
const STEP_R := 2.2
const KEEP_X := -11.4          ## the keep's east wall, where the great door is
const STONES := [              ## the three lights (class sheet, PP-S59; colours from the anime script)
	{"path": "sword_master", "name": "Warrior", "line": "Sword and shield", "at": Vector3(-1.6, 0, 10.2), "col": Color("e8705e")},
	{"path": "light_bearer", "name": "Light Bearer", "line": "Light magic", "at": Vector3(0.0, 0, 12.2), "col": Color("ffd56a")},
	{"path": "beast_tamer", "name": "Beast Tamer", "line": "Bonds with Popples", "at": Vector3(1.6, 0, 10.2), "col": Color("7fe0a0")},
]

var spawn := Vector3.ZERO          ## where you land: the star in the court (world space)
var lyra_at := Vector3.ZERO        ## where Lyra waits when you arrive
var overlook_at := Vector3.ZERO    ## where she shows you Hunto
var lights_at := Vector3.ZERO      ## the centre of the three lights
var step_at := Vector3.ZERO        ## the falling step at the end of the long walk
var door_at := Vector3.ZERO        ## the great door (closed)
var stone_points: Array[Vector3] = []
var stone_labels: Array[Label3D] = []
var rail_walk: Array[Vector3] = [] ## Lyra's walk from the court down the long walk to the falling step
var to_overlook: Array[Vector3] = []
var to_lights: Array[Vector3] = []
var gate_open := false             ## the falling step's ring glows when it can carry you down
var _ring_mat: StandardMaterial3D
var _ring_light: OmniLight3D
var _pillar_mats: Array[StandardMaterial3D] = []
var _cloud_mat: StandardMaterial3D
var _icons: Array[Sprite3D] = []
var _tps: Array[Sprite3D] = []     ## the transponders floating in each light (PP-S74)
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func build(lean: float) -> void:
	name = "Keep_Pale"
	position = ORIGIN
	_rng.seed = 7
	_floor()
	_fence()
	_keep_hall()
	_lamps()
	_cloud_sea()
	_sky()
	_lights(lean)
	_step_ring()
	spawn = ORIGIN + Vector3(0.0, 0.05, 0.6)
	lyra_at = ORIGIN + Vector3(2.6, 0.0, -2.6)
	overlook_at = ORIGIN + Vector3(OVERLOOK.x, 0.0, OVERLOOK.y)
	lights_at = ORIGIN + Vector3(LIGHTS.x, 0.0, LIGHTS.y)
	step_at = ORIGIN + Vector3(STEP.x, 0.0, STEP.y)
	door_at = ORIGIN + Vector3(KEEP_X + 0.4, 0.0, 0.0)
	to_overlook = [ORIGIN + Vector3(3.6, 0, -3.6), ORIGIN + Vector3(5.8, 0, -7.8), overlook_at + Vector3(-0.6, 0, 0.9)]
	to_lights = [ORIGIN + Vector3(0, 0, 4.4), ORIGIN + Vector3(0, 0, 7.6)]
	rail_walk.clear()
	for p in [Vector3(5.0, 0, -0.6), Vector3(9.6, 0, -0.6), Vector3(13.5, 0, -0.6), Vector3(17.5, 0, -0.6), Vector3(21.2, 0, -0.6)]:
		rail_walk.append(ORIGIN + p)


func _process(delta: float) -> void:
	_t += delta
	if _cloud_mat:
		_cloud_mat.uv1_offset = Vector3(_t * 0.004, _t * 0.0015, 0.0)
	for i in _icons.size():
		_icons[i].position.y = 2.9 + sin(_t * 1.6 + float(i) * 2.1) * 0.08
	for i in _tps.size():
		_tps[i].position.y = 1.5 + sin(_t * 2.3 + float(i)) * 0.06
		_tps[i].visible = _icons[i].visible
	for i in _pillar_mats.size():
		_pillar_mats[i].albedo_color.a = 0.32 + sin(_t * 2.0 + float(i)) * 0.06
	if _ring_mat:
		var k := 1.0 if gate_open else 0.25
		_ring_light.light_energy = (1.5 + sin(_t * 2.4) * 0.3) * k
		_ring_mat.albedo_color.a = lerpf(_ring_mat.albedo_color.a, 0.9 if gate_open else 0.35, clampf(delta * 3.0, 0.0, 1.0))


## Sunrise over the cloud sea, whatever the hour in Suiren: the sun is low in the east.
func apply_sky(sun: DirectionalLight3D, env: Environment, sky_mat: ProceduralSkyMaterial) -> void:
	sun.rotation_degrees = Vector3(-16.0, 96.0, 0.0)  # light travels west, from the sunrise
	sun.light_color = Color(1.0, 0.8, 0.6)
	sun.light_energy = 1.05
	env.ambient_light_color = Color(0.78, 0.7, 0.86)
	env.ambient_light_energy = 0.72
	sky_mat.sky_top_color = Color(0.32, 0.36, 0.72)
	sky_mat.sky_horizon_color = Color(1.0, 0.76, 0.6)
	sky_mat.ground_horizon_color = Color(0.98, 0.8, 0.72)
	sky_mat.ground_bottom_color = Color(0.86, 0.78, 0.86)
	env.fog_light_color = Color(1.0, 0.84, 0.76)


## The light you stand in, or -1.
func stone_under(p: Vector3, reach := 0.95) -> int:
	for i in stone_points.size():
		if Vector2(p.x - stone_points[i].x, p.z - stone_points[i].z).length() < reach:
			return i
	return -1


## On the falling step's ring (the way down to Hunto).
func near_gate(p: Vector3) -> bool:
	return Vector2(p.x - step_at.x, p.z - step_at.z).length() < 1.1


func show_stones(on: bool) -> void:
	for i in _icons.size():
		_icons[i].visible = on
		stone_labels[i].visible = false


## Only the light you stand at shows its name, so the labels never pile up.
func show_label(i: int) -> void:
	for k in stone_labels.size():
		stone_labels[k].visible = k == i and _icons[k].visible


func mark_seen(i: int) -> void:
	_icons[i].modulate = Color(1.25, 1.2, 1.05, 1)


func mark_chosen(path: String) -> void:
	for i in STONES.size():
		var on := String(STONES[i]["path"]) == path
		_icons[i].modulate = Color(1, 1, 1, 1) if on else Color(0.55, 0.55, 0.6, 0.7)
		_pillar_mats[i].albedo_color = Color(_pillar_mats[i].albedo_color, 0.32 if on else 0.08)


# --- the walkable shape --------------------------------------------------------------------------------------------

## Which place a local point is on: 0 none, 1 court, 2 sunrise terrace, 3 overlook (and its bridge), 4 three lights
## (and its bridge), 5 long walk, 6 falling step, 7 the steps up to the keep.
func place_at(x: float, z: float) -> int:
	if x * x + z * z < COURT_R * COURT_R:
		return 1
	if Vector2(x - STEP.x, z - STEP.y).length() < STEP_R:
		return 6
	if x > 9.0 and x < STEP.x and absf(z) < 1.8:
		return 5
	var r := sqrt(x * x + z * z)
	if r < 10.2 and x > 2.0 and absf(atan2(z, x)) < 0.98:
		return 2
	if Vector2(x - OVERLOOK.x, z - OVERLOOK.y).length() < OVERLOOK_R:
		return 3
	if _seg_dist(Vector2(x, z), Vector2(3.6, -3.9), Vector2(7.4, -10.6)) < 0.95:
		return 3
	if Vector2(x - LIGHTS.x, z - LIGHTS.y).length() < LIGHTS_R:
		return 4
	if absf(x) < 1.0 and z > 5.0 and z < 8.5:
		return 4
	if x > KEEP_X and x < -5.4 and absf(z) < 2.1:
		return 7
	return 0


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


# --- pixel textures -------------------------------------------------------------------------------------------------

func _tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


func _mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	return m


## The whole floor in one texture: pale stone flags, a gold star in the court, diamonds down the long walk,
## planks on the steps, a worn lip at every edge. Outside the places it is clear.
func _floor_img() -> Image:
	var w := int((X1 - X0) * TPU)
	var h := int((Z1 - Z0) * TPU)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base := [Color("e9e0d2"), Color("e0d6c6"), Color("f1eadd")]
	var seam := Color("bcae9a")
	var lip := Color("c4b6a0")
	var gold := Color("dcb65e")
	var gold_hi := Color("f0d27c")
	for py in h:
		var z := Z0 + (py + 0.5) / TPU
		for px in w:
			var x := X0 + (px + 0.5) / TPU
			var pl := place_at(x, z)
			if pl == 0:
				continue
			var c: Color = base[(px / 24 + (py / 24) * 3) % 3]
			if (px * 5 + py * 3 + _rng.randi() % 7) % 19 == 0:
				c = c.darkened(0.05)
			if px % 24 == 0 or py % 24 == 0:
				c = seam
			match pl:
				1:
					var r := sqrt(x * x + z * z)
					if absf(r - 3.9) < 0.07 or absf(r - 4.15) < 0.04:
						c = gold
					# the four-point star
					var ax := absf(x)
					var az := absf(z)
					if (ax < 3.4 and az < 0.55 * (1.0 - ax / 3.4)) or (az < 3.4 and ax < 0.55 * (1.0 - az / 3.4)):
						c = gold_hi if (ax + az) < 0.9 else gold
				5:
					# diamonds down the middle, a border line each side
					var dx := fposmod(x - 9.0, 3.0) - 1.5
					if absf(absf(dx) + absf(z) - 1.0) < 0.06:
						c = gold
					if absf(absf(z) - 1.45) < 0.05:
						c = seam
				6:
					var rr := Vector2(x - STEP.x, z - STEP.y).length()
					if absf(rr - 1.25) < 0.09:
						c = gold
				7:
					# steps: planks across, a shadow under each riser
					var s := fposmod(x - KEEP_X, 0.75)
					c = Color("e4dacb") if s > 0.12 else Color("b7a993")
				4:
					if Vector2(x - LIGHTS.x, z - LIGHTS.y).length() < 2.9 and (px + py) % 9 == 0:
						c = c.lerp(gold_hi, 0.35)
			# the worn lip at the edge of every place
			var edge := false
			for d in [Vector2(0.28, 0), Vector2(-0.28, 0), Vector2(0, 0.28), Vector2(0, -0.28)]:
				if place_at(x + d.x, z + d.y) == 0:
					edge = true
					break
			if edge:
				c = lip if (px + py) % 3 else lip.darkened(0.1)
			img.set_pixel(px, py, c)
	return img


## Balustrade stone: warm white with soft vertical shading.
func _rail_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var c := Color("f2ebdf").lerp(Color("cfc2ae"), float(x) / float(w))
			if y == 0 or y == h - 1:
				c = Color("b8a993")
			img.set_pixel(x, y, c)
	return img


## Clouds: soft peach and lilac puffs in a few hard pixel steps, lit warm on top.
func _cloud_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var pal := [Color("d9c2d6"), Color("e8cfdc"), Color("f6dfe0"), Color("fff0e6")]
	var n := FastNoiseLite.new()
	n.seed = 11
	n.frequency = 0.012
	n.fractal_octaves = 2
	for y in h:
		for x in w:
			var v := n.get_noise_2d(x, y) * 0.5 + 0.5
			var lit := n.get_noise_2d(x - 3, y - 4) * 0.5 + 0.5
			img.set_pixel(x, y, pal[clampi(int(v * 3.2 + (lit - v) * 6.0), 0, pal.size() - 1)])
	return img


## The far backdrop: a sunrise sky over the cloud horizon in pixel bands, the sun low on the right (east). The
## camera looks down, so this stands upright far behind the Keep and fills the top of the screen.
func _sky_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bands := [Color("4a4f9a"), Color("6a5fae"), Color("9a6fb4"), Color("c97fae"), Color("ee9c9c"), Color("ffbf8c"), Color("ffd99a")]
	var horizon := int(h * 0.62)
	var sun := Vector2(w * 0.8, horizon - 2)
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.05
	for y in h:
		for x in w:
			var c: Color
			if y < horizon:
				var t := float(y) / float(horizon)
				# warmer toward the sun, on the east side
				t = clampf(t + (float(x) / float(w) - 0.5) * 0.25, 0.0, 0.999)
				c = bands[clampi(int(t * bands.size()), 0, bands.size() - 1)]
				var d := Vector2(x, y).distance_to(sun)
				if d < 8.0:
					c = Color("fff6dc")
				elif d < 15.0 and (x + y) % 2 == 0:
					c = c.lerp(Color("fff0c8"), 0.6)
				if absf(y - horizon * 0.55 - sin(x * 0.05) * 3.0) < 1.0 and n.get_noise_2d(x, 0) > -0.1:
					c = c.lerp(Color("ffd8c8"), 0.5)
			else:
				var top := horizon + int((n.get_noise_2d(x, 3) * 0.5 + 0.5) * 6.0)
				if y < top:
					c = bands[bands.size() - 1]
				else:
					var t2 := float(y - horizon) / float(h - horizon)
					c = Color("fff0e6").lerp(Color("e8cfdc"), t2)
					if n.get_noise_2d(x, y * 2) > 0.25:
						c = c.lerp(Color("d9c2d6"), 0.6)
			img.set_pixel(x, y, c)
	return img


func _puff_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var d := Vector2((x - w / 2.0) / (w / 2.0), (y - h * 0.62) / (h * 0.62)).length()
			if d < 0.92 + sin(x * 0.45) * 0.12 and y < h - 2:
				img.set_pixel(x, y, Color("fff3ea") if y < h * 0.45 else Color("f0d4dc"))
	return img


# --- pieces ---------------------------------------------------------------------------------------------------------

## The floor: one plane with the whole map on it, a darker copy below for the stone's thickness, and collision
## built from the same shape in half-unit rows.
func _floor() -> void:
	var img := _floor_img()
	var size := Vector2(X1 - X0, Z1 - Z0)
	var centre := Vector3((X0 + X1) / 2.0, 0.0, (Z0 + Z1) / 2.0)
	var top := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	var fm := _mat(_tex(img))
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	pm.material = fm
	top.mesh = pm
	top.position = centre
	add_child(top)
	# the stone's side: the same shape a little lower and darker, so each place reads as standing in the air
	var side_img := img.duplicate() as Image
	for y in side_img.get_height():
		for x in side_img.get_width():
			var c := side_img.get_pixel(x, y)
			if c.a > 0.5:
				side_img.set_pixel(x, y, Color("b5a7a6") if (y / 3) % 2 else Color("a89aa0"))
	var side := MeshInstance3D.new()
	var sm := PlaneMesh.new()
	sm.size = size
	var sidem := _mat(_tex(side_img))
	sidem.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	sm.material = sidem
	side.mesh = sm
	side.position = centre + Vector3(0, -0.9, 0.45)
	add_child(side)
	var body := StaticBody3D.new()
	add_child(body)
	var step := 0.5
	var z := Z0
	while z < Z1:
		var x := X0
		var run0 := INF
		while x <= X1:
			var on := x < X1 and place_at(x + step / 2.0, z + step / 2.0) != 0
			if on and run0 == INF:
				run0 = x
			elif not on and run0 != INF:
				var cs := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(x - run0, 1.0, step)
				cs.shape = box
				cs.position = Vector3((run0 + x) / 2.0, -0.5, z + step / 2.0)
				body.add_child(cs)
				run0 = INF
			x += step
		z += step


## A balustrade round the edge of every place: posts found by walking the shape's border, rails between
## neighbours, a wall of collision behind them. None at the keep's steps, where the great door is.
func _fence() -> void:
	var stone := _mat(_tex(_rail_img(16, 16)))
	var walls := StaticBody3D.new()
	add_child(walls)
	var cand: Array[Vector2] = []
	var g := 0.25
	var z := Z0
	while z < Z1:
		var x := X0
		while x < X1:
			if place_at(x, z) != 0:
				var border := false
				for d in [Vector2(g, 0), Vector2(-g, 0), Vector2(0, g), Vector2(0, -g)]:
					if place_at(x + d.x, z + d.y) == 0:
						border = true
				if border and not (absf(z) < 2.3 and x < KEEP_X + 0.4):
					cand.append(Vector2(x, z))
			x += g
		z += g
	var posts: Array[Vector2] = []
	for p in cand:
		var ok := true
		for q in posts:
			if p.distance_to(q) < 0.85:
				ok = false
				break
		if ok:
			posts.append(p)
	for p in posts:
		var front := clampf((p.y + 6.0) / 20.0, 0.0, 1.0)  # lower toward the camera, so you see in
		var h := lerpf(1.0, 0.6, front)
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, h, 0.24)
		bm.material = stone
		post.mesh = bm
		post.position = Vector3(p.x, h / 2.0, p.y)
		add_child(post)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.62, 3.0, 0.62)
		cs.shape = box
		cs.position = Vector3(p.x, 1.5, p.y)
		walls.add_child(cs)
		for q in posts:
			if q == p or q.x < p.x or (q.x == p.x and q.y < p.y):
				continue
			var dd := p.distance_to(q)
			if dd < 1.3:
				var mid := (p + q) / 2.0
				var rail := MeshInstance3D.new()
				var rm := BoxMesh.new()
				rm.size = Vector3(dd + 0.05, 0.12, 0.3)
				rm.material = stone
				rail.mesh = rm
				rail.position = Vector3(mid.x, h + 0.06, mid.y)
				rail.rotation.y = -atan2(q.y - p.y, q.x - p.x)
				add_child(rail)
				var rc := CollisionShape3D.new()
				var rb := BoxShape3D.new()
				rb.size = Vector3(dd, 3.0, 0.4)
				rc.shape = rb
				rc.position = Vector3(mid.x, 1.5, mid.y)
				rc.rotation.y = rail.rotation.y
				walls.add_child(rc)


## The keep itself on the west side: a tall pale hall with four round towers and the great door, closed.
func _keep_hall() -> void:
	var stone := _mat(_tex(_rail_img(16, 48)))
	var body := StaticBody3D.new()
	add_child(body)
	var hall := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(8.0, 5.2, 13.0)
	hm.material = stone
	hall.mesh = hm
	hall.position = Vector3(KEEP_X - 4.0, 2.6, 0.0)
	add_child(hall)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = hm.size
	cs.shape = box
	cs.position = hall.position
	body.add_child(cs)
	for c in [Vector2(KEEP_X - 0.4, -6.4), Vector2(KEEP_X - 0.4, 6.4), Vector2(KEEP_X - 7.6, -6.4), Vector2(KEEP_X - 7.6, 6.4)]:
		var t := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.5
		cm.bottom_radius = 1.6
		cm.height = 6.8
		cm.radial_segments = 14
		cm.material = stone
		t.mesh = cm
		t.position = Vector3(c.x, 3.4, c.y)
		add_child(t)
		var cap := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = 0.0
		cc.bottom_radius = 1.75
		cc.height = 1.6
		cc.radial_segments = 14
		var roof := StandardMaterial3D.new()
		roof.albedo_color = Color("8f86b8")
		cc.material = roof
		cap.mesh = cc
		cap.position = Vector3(c.x, 7.6, c.y)
		add_child(cap)
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(0.2, 3.2, 2.2)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("a88444")
	wood.roughness = 0.8
	dm.material = wood
	door.mesh = dm
	door.position = Vector3(KEEP_X + 0.05, 1.6, 0.0)
	add_child(door)
	var arch := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.3, 0.35, 2.9)
	var goldm := StandardMaterial3D.new()
	goldm.albedo_color = Color("dcb65e")
	am.material = goldm
	arch.mesh = am
	arch.position = Vector3(KEEP_X + 0.1, 3.35, 0.0)
	add_child(arch)


## Small lamps of pale light along the long walk.
func _lamps() -> void:
	for x in [10.5, 14.5, 18.5]:
		for zs in [-1.75, 1.75]:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.88, 0.66)
			l.light_energy = 0.5
			l.omni_range = 2.2
			l.position = Vector3(x, 1.2, zs)
			add_child(l)


## The cloud sea far below, drifting slowly, and a few puffs rising near the Keep.
func _cloud_sea() -> void:
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	_cloud_mat = StandardMaterial3D.new()
	_cloud_mat.albedo_texture = _tex(_cloud_img(256, 256))
	_cloud_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cloud_mat.uv1_scale = Vector3(3, 3, 1)
	_cloud_mat.disable_fog = true
	pm.material = _cloud_mat
	sea.mesh = pm
	sea.position.y = -30.0
	add_child(sea)
	var puff_tex := _tex(_puff_img(48, 24))
	for i in 12:
		var s := Sprite3D.new()
		s.texture = puff_tex
		s.pixel_size = 1.0 / 8.0
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		s.shaded = false
		s.transparent = true
		s.position = Vector3(_rng.randf_range(X0 - 4.0, X1 + 4.0), _rng.randf_range(-5.0, -2.0), _rng.randf_range(Z0 - 8.0, Z0 + 2.0))
		s.modulate = Color(1, 1, 1, 0.9)
		add_child(s)


## The sunrise backdrop, upright at the north edge of the view.
func _sky() -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(240.0, 44.0)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(_sky_img(480, 88))
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	qm.material = m
	q.mesh = qm
	q.position = Vector3(2.0, -11.0, Z0 - 22.0)
	add_child(q)


## The three lights: a pillar of soft light for each path, its sign floating in it, its name when you stand there.
func _lights(_lean: float) -> void:
	for st: Dictionary in STONES:
		var at: Vector3 = st["at"]
		var col: Color = st["col"]
		var pil := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.62
		cm.bottom_radius = 0.7
		cm.height = 4.2
		cm.radial_segments = 14
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(col, 0.32)
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 0.9
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		cm.material = m
		_pillar_mats.append(m)
		pil.mesh = cm
		pil.position = at + Vector3(0, 2.1, 0)
		add_child(pil)
		var l := OmniLight3D.new()
		l.light_color = col
		l.light_energy = 1.0
		l.omni_range = 2.6
		l.position = at + Vector3(0, 1.2, 0)
		add_child(l)
		var ic := Sprite3D.new()
		ic.texture = _tex(_icon_img(String(st["path"]), col))
		ic.pixel_size = 1.0 / 16.0
		ic.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		ic.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ic.shaded = false
		ic.transparent = true
		ic.position = at + Vector3(0, 2.9, 0)
		add_child(ic)
		_icons.append(ic)
		var tp := Sprite3D.new()
		var tpt := load("res://assets/sprites/keep/transponder_%s.png" % st["path"]) as Texture2D  # picture 33 (Dec 23)
		tp.texture = tpt if tpt else _tex(_transponder_img(col))
		tp.pixel_size = 1.0 / 22.0
		tp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		tp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tp.shaded = false
		tp.transparent = true
		tp.position = at + Vector3(0, 1.5, 0)
		add_child(tp)
		_tps.append(tp)
		var lab := Label3D.new()
		lab.text = "%s\n%s" % [st["name"], st["line"]]
		lab.font = HD2DUI.bold(true)
		lab.font_size = 18
		lab.pixel_size = (1.0 / 16.0) * 0.5
		lab.outline_size = 0
		lab.modulate = HD2DUI.GOLD_HI
		lab.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		lab.shaded = false
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.no_depth_test = true
		lab.position = at + Vector3(0, 3.7, 0)
		add_child(lab)
		stone_labels.append(lab)
		stone_points.append(ORIGIN + at)
	show_stones(false)


## 16 px signs drawn by hand in code: a sword on a shield, a star of light, a paw.
## A transponder: a small gold frame round a glowing gem in the class's colour, 15 x 15 texels.
func _transponder_img(col: Color) -> Image:
	var img := Image.create(15, 15, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var gold := Color("e8b850")
	var dark := Color("6b4a1e")
	for y in 15:
		for x in 15:
			var d := absf(x - 7) + absf(y - 7)  # a diamond
			if d <= 7 and d >= 6:
				img.set_pixel(x, y, dark if d == 7 else gold)
			elif d <= 3:
				img.set_pixel(x, y, Color(1, 1, 1) if d <= 0 else col.lightened(0.35) if d <= 1 else col)
			elif d == 5 and (x == 7 or y == 7):
				img.set_pixel(x, y, gold)
	return img


func _icon_img(path: String, col: Color) -> Image:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var ink := Color("241c2b")
	var rows: Array
	match path:
		"sword_master":
			rows = ["................", "..XXXXXXXXXXXX..", "..XooooooooooX..", "..XoooooSoooooX.", "..XoooooSooooX..",
				"..XoooooSooooX..", "..XooSSSSSSooX..", "..XoooooSooooX..", "...XooooSoooX...", "...XooooSoooX...",
				"....XoooSooX....", ".....XooooX.....", "......XooX......", ".......XX.......", "................", "................"]
		"light_bearer":
			rows = ["................", ".......XX.......", ".......XoX......", "......XooX......", "..XX..XooX..XX..",
				"..XooXooooXooX..", "...XooooSoooX...", ".XXXooSSSSooXXX.", ".XooooSSSSooooX.", "..XXXooSSooXXX..",
				"....XooooooX....", "...XooXooXooX...", "..XoX.XooX.XoX..", "..XX..XooX..XX..", ".......XX.......", "................"]
		_:
			rows = ["................", "...XX......XX...", "..XooX....XooX..", "..XooX.XX.XooX..", "...XX.XooX.XX...",
				"......XooX......", "..XX...XX...XX..", ".XooX......XooX.", ".XooX.XXXX.XooX.", "..XX.XooooX.XX..",
				"....XooooooX....", "...XooooooooX...", "...XooooooooX...", "....XooooooX....", ".....XXXXXX.....", "................"]
	for y in 16:
		var r: String = rows[y]
		for x in 16:
			match r[x]:
				"X":
					img.set_pixel(x, y, ink)
				"o":
					img.set_pixel(x, y, col)
				"S":
					img.set_pixel(x, y, Color("fffbea"))
	return img


## The falling step: a ring of gold light on the round end of the long walk. Dim until the crown is yours; on
## later visits it is how you go back down.
func _step_ring() -> void:
	var q := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.05
	tm.outer_radius = 1.4
	tm.rings = 24
	tm.ring_segments = 6
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = Color(1.0, 0.9, 0.6, 0.35)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(1.0, 0.85, 0.5)
	_ring_mat.emission_energy_multiplier = 1.6
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.material = _ring_mat
	q.mesh = tm
	q.scale = Vector3(1, 0.15, 1)
	q.position = Vector3(STEP.x, 0.05, STEP.y)
	add_child(q)
	_ring_light = OmniLight3D.new()
	_ring_light.light_color = Color(1.0, 0.86, 0.6)
	_ring_light.omni_range = 4.0
	_ring_light.position = Vector3(STEP.x, 1.2, STEP.y)
	add_child(_ring_light)
