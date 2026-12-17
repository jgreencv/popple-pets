class_name HD2DRoom
extends Node3D
## A house interior: the hero's tree-hollow room in Suiren (Phase A of docs/hd2d/PLAN-dec17.md).
## Feel from Jerome's reference (a cozy burrow room seen from above): a round room of packed earth ringed by roots,
## tall roots and a round window at the back, low root stumps at the front so you see in, vines over the window,
## two straw nests for Popples to sleep in, moss, and a warm lantern. Everything is built here in code with pixel
## textures at the world's 16 texels per cell, so it lights and shadows like the rest of the HD-2D world.
## It stands far from the town (ORIGIN); the slice moves the hero in and out through the doors.

const ORIGIN := Vector3(200.0, 0.0, 200.0)
const RX := 6.2          ## room half width (x)
const RZ := 4.4          ## room half depth (z)
const TPU := 16          ## texels per unit, as the sprites
const DOOR_HALF := 0.9   ## half width of the front gap

var spawn := Vector3.ZERO    ## where you stand after walking in (world space)
var exit_z := 0.0            ## walking past this (south, through the gap) leaves
var nests: Array[Vector3] = []
var window_light: OmniLight3D
var window_glass: StandardMaterial3D
var lantern: OmniLight3D
var _rng := RandomNumberGenerator.new()


func build() -> void:
	name = "Room_Home"
	position = ORIGIN
	_rng.seed = 41
	_floor()
	_roots()
	_back_wall()
	_nests()
	_moss()
	_lantern()
	spawn = ORIGIN + Vector3(0.0, 0.05, RZ - 1.2)
	exit_z = ORIGIN.z + RZ + 0.35


## Window colour and light follow the time of day: pale sky at midday, gold late, deep blue at dusk.
func set_tod(tod: float) -> void:
	if window_glass == null:
		return
	var day := Color("9fd4ff")
	var gold := Color("ffc879")
	var night := Color("3550a8")
	var c := day.lerp(gold, clampf(tod * 1.6, 0.0, 1.0)) if tod < 0.62 else gold.lerp(night, clampf((tod - 0.62) / 0.3, 0.0, 1.0))
	window_glass.albedo_color = c
	window_light.light_color = c
	window_light.light_energy = lerpf(1.6, 0.9, clampf(tod, 0.0, 1.0))
	lantern.light_energy = lerpf(0.6, 2.2, clampf((tod - 0.4) / 0.5, 0.0, 1.0))


# --- pixel textures -------------------------------------------------------------------------------------------------

func _tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


func _mat(tex: Texture2D, rough := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = rough
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	return m


## Packed earth with speckles, pebbles and a few straw strands.
func _earth_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base := [Color("b07a49"), Color("a5703f"), Color("bb8653")]
	for y in h:
		for x in w:
			img.set_pixel(x, y, base[(x / 3 + y / 2 + _rng.randi() % 2) % 3])
	for i in w * h / 22:
		var x := _rng.randi() % w
		var y := _rng.randi() % h
		img.set_pixel(x, y, Color("8c5a33") if i % 3 else Color("cf9d63"))
	for i in w * h / 260:  # straw strands
		var x := _rng.randi() % (w - 6)
		var y := _rng.randi() % h
		for k in 4 + _rng.randi() % 3:
			img.set_pixel(x + k, y, Color("d8b866"))
	return img


## Bark: vertical streaks in three browns with dark grooves.
func _bark_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cols := [Color("7a4a2a"), Color("8e5a33"), Color("6a3f24"), Color("a06a3c")]
	for x in w:
		var c: Color = cols[(x * 7 + _rng.randi() % 2) % cols.size()]
		for y in h:
			img.set_pixel(x, y, c if (y + x * 3) % 11 != 0 else Color("4e2c19"))
	for i in w * h / 30:
		img.set_pixel(_rng.randi() % w, _rng.randi() % h, Color("4e2c19"))
	return img


## Straw: olive-gold with darker woven strokes.
func _straw_img(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var c := Color("b8a44a") if (x + y * 2) % 5 else Color("8d7a2f")
			if (x * 3 - y) % 7 == 0:
				c = Color("d9c770")
			img.set_pixel(x, y, c)
	return img


# --- pieces ---------------------------------------------------------------------------------------------------------

func _floor() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(RX * 2.0 + 2.0, RZ * 2.0 + 2.0)
	var img := _earth_img(int(pm.size.x) * TPU, int(pm.size.y) * TPU)
	# round, like the room: nothing outside the ring of roots
	var cx := img.get_width() / 2.0
	var cy := img.get_height() / 2.0
	for y in img.get_height():
		for x in img.get_width():
			var dx := (x - cx) / ((RX + 0.75) * TPU)
			var dy := (y - cy) / ((RZ + 0.75) * TPU)
			if dx * dx + dy * dy > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	# a grassy lip on the left, like light coming in from outside
	for y in img.get_height():
		for x in range(0, 22):
			if (x + y) % 4 != 0 and y > img.get_height() * 0.3 and y < img.get_height() * 0.8:
				img.set_pixel(x, y, Color("7e9a3c") if (x * y) % 3 else Color("94b04a"))
	var fm := _mat(_tex(img))
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	pm.material = fm
	mi.mesh = pm
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(RX * 2.0 + 2.0, 1.0, RZ * 2.0 + 2.0)
	cs.shape = box
	cs.position.y = -0.5
	body.add_child(cs)
	add_child(body)
	# the dark outside, beyond the roots
	var under := MeshInstance3D.new()
	var um := PlaneMesh.new()
	um.size = Vector2(60, 60)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color("0b0d1e")
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	um.material = dm
	under.mesh = um
	under.position.y = -0.02
	add_child(under)


## Roots ring the room: tall at the back, stumps at the front, a gap for the door at the front middle.
func _roots() -> void:
	var bark := _mat(_tex(_bark_img(32, 64)))
	var walls := StaticBody3D.new()
	add_child(walls)
	var n := 34
	for i in n:
		var a := TAU * float(i) / float(n)
		var p := Vector3(cos(a) * RX, 0.0, sin(a) * RZ)
		if p.z > RZ * 0.6 and absf(p.x) < DOOR_HALF + 0.4:
			continue  # the doorway
		var back := -sin(a)  # 1 at the back, -1 at the front
		var h := lerpf(0.55, 3.4, clampf(back * 0.5 + 0.5, 0.0, 1.0)) + _rng.randf_range(-0.25, 0.35)
		if p.z < -RZ * 0.6 and absf(p.x) < 1.7:
			h = lerpf(0.9, 1.6, absf(p.x) / 1.7)  # low under the window, so it shows
		var r := _rng.randf_range(0.45, 0.7)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r * 0.75
		cm.bottom_radius = r * 1.15
		cm.height = h
		cm.radial_segments = 8
		cm.material = bark
		mi.mesh = cm
		mi.position = p + Vector3(0, h / 2.0, 0) + Vector3(cos(a), 0, sin(a)) * 0.3
		mi.rotation.y = _rng.randf() * TAU
		add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = r
		sh.height = 4.0
		cs.shape = sh
		cs.position = mi.position + Vector3(0, 2.0 - h / 2.0, 0)
		walls.add_child(cs)


## The back wall: bark behind the tall roots, a round window with a cross frame, vines and leaves around it.
func _back_wall() -> void:
	var wall := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(RX * 2.0 + 1.0, 4.2)
	q.material = _mat(_tex(_bark_img(int(q.size.x) * TPU / 2, 34)))
	wall.mesh = q
	wall.position = Vector3(0, 2.1, -RZ - 0.55)
	add_child(wall)
	# the round window: a wooden rim, glass that glows with the sky, a cross frame
	var wz := -RZ - 0.5
	var rim := MeshInstance3D.new()
	var rq := QuadMesh.new()
	rq.size = Vector2(2.4, 2.4)
	rq.material = _mat(_tex(_window_rim_img()))
	(rq.material as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	rim.mesh = rq
	rim.position = Vector3(0, 2.5, wz + 0.04)
	add_child(rim)
	var glass := MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2(1.86, 1.86)
	window_glass = StandardMaterial3D.new()
	window_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	window_glass.albedo_texture = _tex(_window_glass_img())
	window_glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	window_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	gq.material = window_glass
	glass.mesh = gq
	glass.position = Vector3(0, 2.5, wz + 0.02)
	add_child(glass)
	window_light = OmniLight3D.new()
	window_light.position = Vector3(0, 2.3, wz + 1.2)
	window_light.omni_range = 6.5
	window_light.shadow_enabled = true
	add_child(window_light)
	# vines: hanging strips of leaves over the back roots and around the window
	var leaf := _mat(_tex(_vine_img()))
	leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	for x in [-5.0, -4.1, -3.3, -2.4, -1.5, 1.5, 2.3, 3.1, 4.0, 4.9]:
		var v := MeshInstance3D.new()
		var vq := QuadMesh.new()
		vq.size = Vector2(0.9, _rng.randf_range(1.4, 2.6))
		vq.material = leaf
		v.mesh = vq
		v.position = Vector3(x, 4.1 - vq.size.y / 2.0, wz + 1.0 + absf(x) * 0.12)
		add_child(v)
	# a crown of leaves over the window
	for i in 7:
		var v := MeshInstance3D.new()
		var vq := QuadMesh.new()
		vq.size = Vector2(0.9, 0.9)
		vq.material = leaf
		v.mesh = vq
		var a := PI * (0.15 + 0.7 * i / 6.0)
		v.position = Vector3(cos(a) * 1.35, 2.5 + sin(a) * 1.3, wz + 0.1)
		v.rotation.z = a - PI / 2.0
		add_child(v)


func _window_rim_img() -> Image:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			var d := Vector2(x, y).distance_to(Vector2(15.5, 15.5))
			if d < 15.5 and d >= 12.3:
				img.set_pixel(x, y, Color("6e4a22") if d > 13.6 else Color("9a7036"))
	return img


func _window_glass_img() -> Image:
	var n := 26
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			var d := Vector2(x, y).distance_to(Vector2(12.5, 12.5))
			if d < 12.6:
				var frame := absi(x - 12) <= 1 or absi(y - 12) <= 1
				var shine := (x - y) > 8 and (x - y) < 12 and not frame
				img.set_pixel(x, y, Color("6e4a22") if frame else (Color(1.3, 1.3, 1.3) if shine else Color(1, 1, 1)))
	return img


func _vine_img() -> Image:
	var w := 14
	var h := 40
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var x := 7 + int(round(sin(y * 0.4) * 1.5))
		img.set_pixel(x, y, Color("3f6a2a"))
		if y % 4 == 0:
			var side := -1 if (y / 4) % 2 else 1
			for k in 4:
				for j in 3:
					var px := x + side * (1 + k)
					if px >= 0 and px < w and y + j < h:
						img.set_pixel(px, y + j - 1, Color("5f9a3a") if j != 1 else Color("7fbf4a"))
	return img


## Two straw nests side by side in the middle, where Popples sleep.
func _nests() -> void:
	var straw := _mat(_tex(_straw_img(32, 16)))
	for x in [-1.6, 1.6]:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.85
		cm.bottom_radius = 1.0
		cm.height = 0.28
		cm.radial_segments = 16
		cm.material = straw
		mi.mesh = cm
		mi.position = Vector3(x, 0.14, 0.1)
		add_child(mi)
		var hollow := MeshInstance3D.new()
		var hc := CylinderMesh.new()
		hc.top_radius = 0.62
		hc.bottom_radius = 0.62
		hc.height = 0.04
		var hm := _mat(_tex(_straw_img(16, 16)))
		hm.albedo_color = Color(0.72, 0.68, 0.5)
		hc.material = hm
		hollow.mesh = hc
		hollow.position = Vector3(x, 0.29, 0.1)
		add_child(hollow)
		nests.append(ORIGIN + Vector3(x, 0.3, 0.1))


func _moss() -> void:
	var img := Image.create(12, 6, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 6:
		for x in 12:
			if Vector2(x - 5.5, (y - 5.0) * 1.6).length() < 6.0:
				img.set_pixel(x, y, Color("7fae4a") if (x + y) % 3 else Color("a6cc5c"))
	var tex := _tex(img)
	for p in [Vector3(0.2, 0, -1.9), Vector3(2.9, 0, 1.6), Vector3(-3.4, 0, 1.2), Vector3(-0.4, 0, 2.6), Vector3(3.6, 0, -1.4)]:
		var c := PixelSprite3D.card(tex, Rect2(0, 0, 12, 6), 1.0 / TPU, deg_to_rad(36.0))
		c.position = p
		add_child(c)


func _lantern() -> void:
	var post := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.28, 0.4, 0.28)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("ffd38a")
	m.emission_enabled = true
	m.emission = Color("ffb85a")
	m.emission_energy_multiplier = 1.6
	bm.material = m
	post.mesh = bm
	post.position = Vector3(-4.4, 1.5, -1.6)
	add_child(post)
	lantern = OmniLight3D.new()
	lantern.light_color = Color("ffb460")
	lantern.omni_range = 6.0
	lantern.shadow_enabled = true
	lantern.position = post.position + Vector3(0.3, 0.1, 0.4)
	add_child(lantern)
