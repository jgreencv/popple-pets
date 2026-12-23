class_name HD2DKeep
extends Node3D
## The Pale Keep as a place you walk around (Jerome, Dec 23 8:58 AM, ALIGNMENT PP-S62): "Lyra explains everything
## to him first, and he picks his initial class, and then he gets the crown, and then he's transported into Surin
## [Suiren] ... we want to have also a playable area in that scene too ... the player will come back to that scene
## through the story." The look follows the Crossing clip he loves: a pale stone terrace with a balustrade, high
## above a sea of clouds at sunrise. Built in code with pixel textures at 16 texels per unit, like HD2DRoom.
## It stands far from the town (ORIGIN); the slice moves the hero in and out.
## Layout is a first pass from what exists; the story lane's layout and script replace it when they land.

const ORIGIN := Vector3(200.0, 0.0, -200.0)
const R := 7.0             ## terrace radius
const TPU := 16
const GATE_HALF := 1.1     ## half width of the gap in the balustrade at the back, where the light gate stands
const STONES := [          ## the three starting paths (class sheet, PP-S59), left to right
	{"path": "sword_master", "name": "Warrior", "line": "Sword and shield", "at": Vector3(-3.2, 0, 0.6), "col": Color("ffb56b")},
	{"path": "light_bearer", "name": "Light Bearer", "line": "Light magic", "at": Vector3(0.0, 0, 1.4), "col": Color("fff1a8")},
	{"path": "beast_tamer", "name": "Beast Tamer", "line": "Bonds with Popples", "at": Vector3(3.2, 0, 0.6), "col": Color("8fe3a6")},
]

var spawn := Vector3.ZERO        ## where you stand on arrival (world space)
var lyra_at := Vector3.ZERO
var gate_at := Vector3.ZERO
var stone_points: Array[Vector3] = []
var rail_walk: Array[Vector3] = []   ## the walk along the railing with Lyra, after you choose (Dec 23 9:15 AM)
var stone_labels: Array[Label3D] = []
var gate_light: OmniLight3D
var gate_mat: StandardMaterial3D
var gate_open := false
var _cloud_mat: StandardMaterial3D
var _icons: Array[Sprite3D] = []
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func build(lean: float) -> void:
	name = "Keep_Pale"
	position = ORIGIN
	_rng.seed = 7
	_terrace()
	_balustrade()
	_columns()
	_cloud_sea()
	_sun()
	_stones(lean)
	_gate()
	spawn = ORIGIN + Vector3(0.0, 0.05, R - 1.6)
	lyra_at = ORIGIN + Vector3(0.0, 0.0, -3.0)
	gate_at = ORIGIN + Vector3(0.0, 0.0, -R + 0.2)
	rail_walk.clear()
	for a in [0.25, -0.2, -0.6, -0.95, -1.25]:  # from the right side round the back, toward the gate
		rail_walk.append(ORIGIN + Vector3(cos(a), 0.0, sin(a)) * (R - 1.15))


func _process(delta: float) -> void:
	_t += delta
	if _cloud_mat:
		_cloud_mat.uv1_offset = Vector3(_t * 0.004, _t * 0.0015, 0.0)
	for i in _icons.size():
		_icons[i].position.y = 1.7 + sin(_t * 1.6 + float(i) * 2.1) * 0.08
	if gate_light:
		var k := 1.0 if gate_open else 0.25
		gate_light.light_energy = (1.4 + sin(_t * 2.4) * 0.25) * k
		gate_mat.albedo_color.a = lerpf(gate_mat.albedo_color.a, 0.85 if gate_open else 0.18, clampf(delta * 3.0, 0.0, 1.0))


## Sunrise over the cloud sea, whatever the hour in Suiren.
func apply_sky(sun: DirectionalLight3D, env: Environment, sky_mat: ProceduralSkyMaterial) -> void:
	sun.rotation_degrees = Vector3(-14.0, 180.0 - 12.0, 0.0)  # low, from beyond the gate at the back
	sun.light_color = Color(1.0, 0.8, 0.6)
	sun.light_energy = 1.05
	env.ambient_light_color = Color(0.78, 0.7, 0.86)
	env.ambient_light_energy = 0.72
	sky_mat.sky_top_color = Color(0.32, 0.36, 0.72)
	sky_mat.sky_horizon_color = Color(1.0, 0.76, 0.6)
	sky_mat.ground_horizon_color = Color(0.98, 0.8, 0.72)
	sky_mat.ground_bottom_color = Color(0.86, 0.78, 0.86)
	env.fog_light_color = Color(1.0, 0.84, 0.76)


## The path stone you stand on, or -1.
func stone_under(p: Vector3, reach := 0.95) -> int:
	for i in stone_points.size():
		if Vector2(p.x - stone_points[i].x, p.z - stone_points[i].z).length() < reach:
			return i
	return -1


func near_gate(p: Vector3) -> bool:
	return absf(p.x - gate_at.x) < GATE_HALF and p.z < gate_at.z + 0.9


func show_stones(on: bool) -> void:
	for i in _icons.size():
		_icons[i].visible = on
		stone_labels[i].visible = false


## Only the stone you stand at shows its name, so the labels never pile up.
func show_label(i: int) -> void:
	for k in stone_labels.size():
		stone_labels[k].visible = k == i and _icons[k].visible


func mark_seen(i: int) -> void:
	_icons[i].modulate = Color(1.25, 1.2, 1.05, 1)


func mark_chosen(path: String) -> void:
	for i in STONES.size():
		_icons[i].modulate = Color(1, 1, 1, 1) if String(STONES[i]["path"]) == path else Color(0.55, 0.55, 0.6, 0.7)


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


## Pale stone flags in a square grid, worn at the corners, with a gold ring and a star inlaid in the middle.
func _stone_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base := [Color("e6ddcf"), Color("ddd3c3"), Color("efe7da")]
	var seam := Color("b9ab98")
	var cx := w / 2.0
	var cy := h / 2.0
	for y in h:
		for x in w:
			var tile := (x / 24 + (y / 24) * 3) % 3
			var c: Color = base[tile]
			if (x * 5 + y * 3 + _rng.randi() % 7) % 17 == 0:
				c = c.darkened(0.06)
			if x % 24 == 0 or y % 24 == 0:
				c = seam
			var d := Vector2((x - cx) / (R * TPU), (y - cy) / (R * TPU)).length()
			if d > 1.0:
				c = Color(0, 0, 0, 0)
			elif d > 0.955:
				c = Color("c9bba5") if (x + y) % 3 else Color("b3a38b")  # the worn lip of the terrace
			elif absf(d - 0.47) < 0.012 or absf(d - 0.5) < 0.006:
				c = Color("d8b25a")  # the gold ring the stones stand on
			img.set_pixel(x, y, c)
	# a four-point star of gold at the centre
	for k in 22:
		for t in range(-maxi(0, 3 - k / 7), maxi(0, 3 - k / 7) + 1):
			for s in [Vector2i(k, t), Vector2i(-k, t), Vector2i(t, k), Vector2i(t, -k)]:
				img.set_pixel(int(cx) + s.x, int(cy) + s.y, Color("e2c06a"))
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
			var lit := n.get_noise_2d(x - 3, y - 4) * 0.5 + 0.5  # the side toward the sun reads brighter
			var k := clampi(int(v * 3.2 + (lit - v) * 6.0), 0, pal.size() - 1)
			img.set_pixel(x, y, pal[k])
	return img


## The far backdrop: a sunrise sky over the cloud horizon, painted in pixel bands like a stage drop. The game's
## camera looks down, so this stands upright far behind the Keep and fills the top of the screen.
func _sky_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bands := [Color("4a4f9a"), Color("6a5fae"), Color("9a6fb4"), Color("c97fae"), Color("ee9c9c"), Color("ffbf8c"), Color("ffd99a")]
	var horizon := int(h * 0.62)
	var sun := Vector2(w * 0.56, horizon)
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.05
	for y in h:
		for x in w:
			var c: Color
			if y < horizon:
				var t := float(y) / float(horizon)
				var b := clampi(int(t * bands.size() + ((x * 7 + y * 3) % 5) * 0.06), 0, bands.size() - 1)
				c = bands[b]
				var d := Vector2(x, y).distance_to(sun)
				if d < 9.0:
					c = Color("fff6dc")
				elif d < 16.0 and (x + y) % 2 == 0:
					c = c.lerp(Color("fff0c8"), 0.6)
				# thin cloud streaks across the sky
				if absf(y - horizon * 0.55 - sin(x * 0.05) * 3.0) < 1.0 and n.get_noise_2d(x, 0) > -0.1:
					c = c.lerp(Color("ffd8c8"), 0.5)
			else:
				# cloud tops on the horizon, then the sea of clouds toward the Keep
				var top := horizon + int((n.get_noise_2d(x, 3) * 0.5 + 0.5) * 6.0)
				if y < top:
					c = bands[bands.size() - 1]
				else:
					var t2 := float(y - horizon) / float(h - horizon)
					c = Color("fff0e6").lerp(Color("e8cfdc"), t2)
					if (n.get_noise_2d(x, y * 2) > 0.25):
						c = c.lerp(Color("d9c2d6"), 0.6)
			img.set_pixel(x, y, c)
	return img


# --- pieces ---------------------------------------------------------------------------------------------------------

func _terrace() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(R * 2.0, R * 2.0)
	var fm := _mat(_tex(_stone_img(int(pm.size.x) * TPU, int(pm.size.y) * TPU)))
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	pm.material = fm
	mi.mesh = pm
	add_child(mi)
	# the terrace's stone side, so it reads as standing high in the air
	var side := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = R
	cm.bottom_radius = R * 0.86
	cm.height = 1.6
	cm.radial_segments = 40
	cm.material = _mat(_tex(_rail_img(16, 26)))
	side.mesh = cm
	side.position.y = -0.81
	add_child(side)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = R
	sh.height = 1.0
	cs.shape = sh
	cs.position.y = -0.5
	body.add_child(cs)
	add_child(body)


## Short posts all round with a rail on top; a gap at the back for the light gate. Lower at the front, so you see in.
func _balustrade() -> void:
	var stone := _mat(_tex(_rail_img(16, 16)))
	var walls := StaticBody3D.new()
	add_child(walls)
	var n := 44
	var prev := Vector3.INF
	for i in n + 1:
		var a := TAU * float(i) / float(n)
		var p := Vector3(cos(a), 0.0, sin(a)) * (R - 0.25)
		var in_gap := p.z < 0.0 and absf(p.x) < GATE_HALF + 0.2
		var front := clampf(p.z / R, 0.0, 1.0)
		var h := lerpf(1.05, 0.55, front)
		if not in_gap and i < n:
			var post := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.26, h, 0.26)
			bm.material = stone
			post.mesh = bm
			post.position = p + Vector3(0, h / 2.0, 0)
			post.rotation.y = -a
			add_child(post)
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.7, 3.0, 0.7)
			cs.shape = box
			cs.position = p + Vector3(0, 1.5, 0)
			walls.add_child(cs)
		if prev != Vector3.INF and not in_gap and not (prev.z < 0.0 and absf(prev.x) < GATE_HALF + 0.2):
			var mid := (prev + p) / 2.0
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(prev.distance_to(p) + 0.05, 0.14, 0.34)
			rm.material = stone
			rail.mesh = rm
			rail.position = mid + Vector3(0, h + 0.06, 0)
			rail.rotation.y = -atan2(p.z - prev.z, p.x - prev.x)
			add_child(rail)
		prev = p


## Two tall columns frame the gate; two broken ones stand at the sides for the skyline.
func _columns() -> void:
	var stone := _mat(_tex(_rail_img(16, 48)))
	for c in [[Vector3(-GATE_HALF - 0.55, 0, -R + 0.55), 4.6], [Vector3(GATE_HALF + 0.55, 0, -R + 0.55), 4.6],
			[Vector3(-R + 1.3, 0, -2.6), 2.3]]:
		var at: Vector3 = c[0]
		var h: float = c[1]
		var col := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.34
		cm.bottom_radius = 0.4
		cm.height = h
		cm.radial_segments = 10
		cm.material = stone
		col.mesh = cm
		col.position = at + Vector3(0, h / 2.0, 0)
		add_child(col)
		var cap := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 0.24, 1.0)
		bm.material = stone
		cap.mesh = bm
		cap.position = at + Vector3(0, h + 0.12, 0)
		add_child(cap)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.5
		sh.height = 3.0
		cs.shape = sh
		cs.position = at + Vector3(0, 1.5, 0)
		body.add_child(cs)
		add_child(body)
	# the arch over the gate
	var arch := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(GATE_HALF * 2.0 + 2.1, 0.4, 0.8)
	am.material = stone
	arch.mesh = am
	arch.position = Vector3(0, 4.9, -R + 0.55)
	add_child(arch)


## The cloud sea far below, drifting slowly, and a few puffs rising near the terrace.
func _cloud_sea() -> void:
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(260, 260)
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
	for i in 9:
		var s := Sprite3D.new()
		s.texture = puff_tex
		s.pixel_size = 1.0 / 8.0
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		s.shaded = false
		s.transparent = true
		var a := _rng.randf_range(0.2, PI - 0.2) + PI  # behind the terrace
		s.position = Vector3(cos(a), 0, sin(a)) * _rng.randf_range(R + 5.0, R + 16.0) + Vector3(0, _rng.randf_range(-4.0, -1.5), 0)
		s.modulate = Color(1, 1, 1, 0.9)
		add_child(s)


func _puff_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var d := Vector2((x - w / 2.0) / (w / 2.0), (y - h * 0.62) / (h * 0.62)).length()
			var bump := sin(x * 0.45) * 0.12
			if d < 0.92 + bump and y < h - 2:
				img.set_pixel(x, y, Color("fff3ea") if y < h * 0.45 else Color("f0d4dc"))
	return img


## The sunrise backdrop beyond the gate (the sun sits in it, low over the clouds).
func _sun() -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(170.0, 42.0)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(_sky_img(320, 88))
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	qm.material = m
	q.mesh = qm
	q.position = Vector3(0.0, -11.0, -30.0)
	add_child(q)


## Three path stones on the gold ring, each with its sign floating over it and a soft light of its colour.
func _stones(lean: float) -> void:
	var stone := _mat(_tex(_rail_img(16, 16)))
	for st: Dictionary in STONES:
		var at: Vector3 = st["at"]
		var ped := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.62
		cm.bottom_radius = 0.72
		cm.height = 0.22
		cm.radial_segments = 12
		cm.material = stone
		ped.mesh = cm
		ped.position = at + Vector3(0, 0.11, 0)
		add_child(ped)
		var ic := Sprite3D.new()
		ic.texture = _tex(_icon_img(String(st["path"]), st["col"]))
		ic.pixel_size = 1.0 / 16.0
		ic.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		ic.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ic.shaded = false
		ic.transparent = true
		ic.position = at + Vector3(0, 1.7, 0)
		add_child(ic)
		_icons.append(ic)
		var l := OmniLight3D.new()
		l.light_color = st["col"]
		l.light_energy = 0.9
		l.omni_range = 2.4
		l.position = at + Vector3(0, 1.2, 0)
		add_child(l)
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
		lab.position = at + Vector3(0, 2.45, 0)
		add_child(lab)
		stone_labels.append(lab)
		stone_points.append(ORIGIN + at)
	show_stones(false)


## 16 px signs drawn by hand in code: a sword on a shield, a star of light, a paw.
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


## The light gate at the back: a doorway of pale gold light, dim until the crown is yours.
func _gate() -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(GATE_HALF * 2.0, 4.2)
	gate_mat = StandardMaterial3D.new()
	gate_mat.albedo_color = Color(1.0, 0.93, 0.7, 0.18)
	gate_mat.emission_enabled = true
	gate_mat.emission = Color(1.0, 0.86, 0.55)
	gate_mat.emission_energy_multiplier = 1.4
	gate_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gate_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gate_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = gate_mat
	q.mesh = qm
	q.position = Vector3(0, 2.15, -R + 0.5)
	add_child(q)
	gate_light = OmniLight3D.new()
	gate_light.light_color = Color(1.0, 0.86, 0.6)
	gate_light.omni_range = 6.0
	gate_light.position = Vector3(0, 1.6, -R + 1.2)
	add_child(gate_light)
