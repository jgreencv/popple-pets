class_name HD2DCity
extends Node3D
## Login night (storyboard frame 7), in the game world (Jerome, Dec 24: "Let's create a city where he walks in, walks
## home, plays the game, falls asleep, and then it cuts to that cutscene"). Kaiolu Bay at nightfall: a street from the
## bus stop, houses with lit windows, street lamps, your house at the far end. Inside, your room: the bed, the desk with
## the handheld, the window with the moon. Built far from Suiren like the Pale Keep. Free: code-drawn ground and walls,
## and the shared prop kit for the houses and lamps (Suiren's style for now: a Kaiolu Bay set would be new art).

const KIT := "res://data/world/prop_kit.json"
const ORIGIN := Vector3(1200.0, 0.0, -200.0)
const ROOM := Vector3(1260.0, 0.0, -200.0)   ## your room, beside the street
const LONG := 34                 ## the street along x
const WIDE := 9
const TPC := 16

var lean := 0.31
var _factory: PropFactory
var _rng := RandomNumberGenerator.new()
var start := Vector3.ZERO          ## the bus stop, where you walk in
var door := Vector3.ZERO           ## your front door
var room_spawn := Vector3.ZERO
var desk := Vector3.ZERO           ## where you sit with the handheld
var screen_light: OmniLight3D      ## the handheld's glow on the desk
var room_lamp: OmniLight3D


func build(p_lean: float) -> void:
	name = "City_KaioluBay"
	lean = p_lean
	_rng.seed = 31
	var kit: Variant = JSON.parse_string(FileAccess.get_file_as_string(KIT))
	_factory = PropFactory.make((kit as Dictionary).get("props", {}) if kit is Dictionary else {}, {})
	_street()
	_room()
	start = ORIGIN + Vector3(2.0, 0.05, WIDE / 2.0 + 0.8)
	door = ORIGIN + Vector3(LONG - 2.5, 0.05, 2.2)
	room_spawn = ROOM + Vector3(0.0, 0.05, 2.2)
	desk = ROOM + Vector3(1.9, 0.05, -1.2)


# --- the street ---------------------------------------------------------------------------------------------------

func _street() -> void:
	var img := Image.create(LONG * TPC, WIDE * TPC, false, Image.FORMAT_RGBA8)
	for y in WIDE * TPC:
		for x in LONG * TPC:
			var c := Color("4a4d57")  # the road
			var row := y / TPC
			if row <= 1 or row >= WIDE - 2:
				c = Color("7b7468") if (x / 8 + y / 8) % 2 == 0 else Color("736c61")  # the pavement in flags
				if x % 8 == 0 or y % 8 == 0:
					c = c.darkened(0.15)
			elif y == (WIDE * TPC) / 2 and (x / 12) % 2 == 0:
				c = Color("c9c1a2")  # the centre line
			if _rng.randf() < 0.05:
				c = c.darkened(0.08)
			img.set_pixel(x, y, c)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.8
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(LONG, WIDE)
	mi.mesh = pm
	mi.material_override = mat
	mi.position = ORIGIN + Vector3(LONG / 2.0, 0.0, WIDE / 2.0)
	add_child(mi)
	# the town around: dark lawns and yards out to the edge of sight, and a second row of roofs behind the houses
	var yard := StandardMaterial3D.new()
	yard.albedo_color = Color("26331f")
	yard.roughness = 1.0
	var gm := MeshInstance3D.new()
	var gp := PlaneMesh.new()
	gp.size = Vector2(LONG + 80, WIDE + 80)
	gm.mesh = gp
	gm.material_override = yard
	gm.position = ORIGIN + Vector3(LONG / 2.0, -0.02, WIDE / 2.0)
	add_child(gm)
	var rm := MeshInstance3D.new()  # the room's own dark floor around it
	var rp := PlaneMesh.new()
	rp.size = Vector2(40, 40)
	rm.mesh = rp
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("0b0e1a")
	rm.material_override = dark
	rm.position = ROOM + Vector3(0, -0.03, 0)
	add_child(rm)
	var back := ["house_wide", "longhouse", "house_mid", "teahouse", "house_tall"]
	var bx := 0.0
	while bx < LONG + 2.0:
		_prop(back[_rng.randi() % back.size()], ORIGIN + Vector3(bx, 0.0, -4.5))
		bx += _rng.randf_range(4.0, 6.0)
	var body := StaticBody3D.new()
	add_child(body)
	_box(body, ORIGIN + Vector3(0, -0.6, 0), ORIGIN + Vector3(LONG, 0, WIDE))
	_box(body, ORIGIN + Vector3(0, 0, -0.4), ORIGIN + Vector3(LONG, 2.5, 0.6))      # the houses' side
	_box(body, ORIGIN + Vector3(0, 0, WIDE - 0.2), ORIGIN + Vector3(LONG, 2.5, WIDE + 0.4))
	_box(body, ORIGIN + Vector3(-0.4, 0, 0), ORIGIN + Vector3(0.2, 2.5, WIDE))
	_box(body, ORIGIN + Vector3(LONG - 0.2, 0, 0), ORIGIN + Vector3(LONG + 0.4, 2.5, WIDE))
	# houses along the north side, lit windows; your house last, with its door
	var houses := ["house_small", "house_mid", "house_teal", "house_red", "house_wide", "teahouse"]
	var x := 2.5
	while x < LONG - 6.0:
		_prop(houses[_rng.randi() % houses.size()], ORIGIN + Vector3(x, 0.0, -0.2))
		x += _rng.randf_range(4.2, 5.4)
	_prop("house_tall", ORIGIN + Vector3(LONG - 2.5, 0.0, -0.2))
	# across the street: a low wall, trees and the bus stop's lamp
	for i in 7:
		_prop("tree_cherry" if i % 3 == 0 else ("bamboo" if i % 3 == 1 else "tree_willow"), ORIGIN + Vector3(3.0 + i * 4.6, 0.0, WIDE + 0.6))
	for i in 5:
		var at := ORIGIN + Vector3(1.5 + i * 7.5, 0.0, WIDE - 1.0)
		_prop("lantern_post", at)
		var l := OmniLight3D.new()
		l.light_color = Color("ffcf8a")
		l.light_energy = 1.6
		l.omni_range = 6.5
		l.position = at + Vector3(0, 2.4, 0)
		add_child(l)
	for i in 9:  # windows behind the houses glow
		var l := OmniLight3D.new()
		l.light_color = Color("ffb060")
		l.light_energy = 0.9
		l.omni_range = 4.0
		l.position = ORIGIN + Vector3(2.0 + i * 3.8, 1.4, 1.0)
		add_child(l)
	var door_l := OmniLight3D.new()  # your porch light
	door_l.light_color = Color("ffe0a0")
	door_l.light_energy = 1.8
	door_l.omni_range = 4.0
	door_l.position = ORIGIN + Vector3(LONG - 2.5, 2.0, 1.6)
	add_child(door_l)


# --- your room ----------------------------------------------------------------------------------------------------

func _room() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var w := 7.0
	var d := 6.0
	var planks := Image.create(int(w * TPC), int(d * TPC), false, Image.FORMAT_RGBA8)
	for y in planks.get_height():
		for x in planks.get_width():
			var c := Color("8a6446") if (y / 6) % 2 == 0 else Color("7d5a3f")
			if y % 6 == 0 or (x + (y / 6) * 13) % 37 == 0:
				c = Color("5a3d2a")
			planks.set_pixel(x, y, c)
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = ImageTexture.create_from_image(planks)
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, d)
	fl.mesh = pm
	fl.material_override = fm
	fl.position = ROOM
	add_child(fl)
	_box(body, ROOM + Vector3(-w / 2, -0.6, -d / 2), ROOM + Vector3(w / 2, 0, d / 2))
	var wall := StandardMaterial3D.new()
	wall.albedo_color = Color("3d4a6b")
	wall.roughness = 0.9
	_block(ROOM + Vector3(-w / 2, 0, -d / 2 - 0.3), ROOM + Vector3(w / 2, 3.2, -d / 2), wall)       # back wall
	_block(ROOM + Vector3(-w / 2 - 0.3, 0, -d / 2), ROOM + Vector3(-w / 2, 1.2, d / 2), wall)       # low side walls
	_block(ROOM + Vector3(w / 2, 0, -d / 2), ROOM + Vector3(w / 2 + 0.3, 1.2, d / 2), wall)
	_box(body, ROOM + Vector3(-w / 2, 0, -d / 2 - 0.3), ROOM + Vector3(w / 2, 3, -d / 2 + 0.4))
	_box(body, ROOM + Vector3(-w / 2 - 0.3, 0, -d / 2), ROOM + Vector3(-w / 2 + 0.2, 3, d / 2))
	_box(body, ROOM + Vector3(w / 2 - 0.2, 0, -d / 2), ROOM + Vector3(w / 2 + 0.3, 3, d / 2))
	_box(body, ROOM + Vector3(-w / 2, 0, d / 2), ROOM + Vector3(w / 2, 3, d / 2 + 0.3))
	# the window with the moon
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("1d2b5a")
	glass.emission_enabled = true
	glass.emission = Color("2a3d80")
	glass.emission_energy_multiplier = 0.6
	_block(ROOM + Vector3(-2.6, 1.3, -d / 2 + 0.02), ROOM + Vector3(-0.6, 2.7, -d / 2 + 0.06), glass)
	var moon := StandardMaterial3D.new()
	moon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	moon.albedo_color = Color("f4f0d8")
	_block(ROOM + Vector3(-1.3, 2.2, -d / 2 + 0.07), ROOM + Vector3(-1.0, 2.5, -d / 2 + 0.09), moon)
	var ml := OmniLight3D.new()
	ml.light_color = Color(0.6, 0.7, 1.0)
	ml.light_energy = 0.8
	ml.omni_range = 5.0
	ml.position = ROOM + Vector3(-1.6, 2.0, -d / 2 + 1.0)
	add_child(ml)
	# the bed (blue quilt, white pillow) and the desk with the handheld
	var quilt := StandardMaterial3D.new()
	quilt.albedo_color = Color("3f6fb8")
	var pillow := StandardMaterial3D.new()
	pillow.albedo_color = Color("e8e4d8")
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("6b4a33")
	_block(ROOM + Vector3(-3.3, 0, -0.6), ROOM + Vector3(-1.4, 0.55, 2.4), wood)
	_block(ROOM + Vector3(-3.25, 0.55, -0.1), ROOM + Vector3(-1.45, 0.75, 2.35), quilt)
	_block(ROOM + Vector3(-3.15, 0.55, -0.55), ROOM + Vector3(-1.55, 0.85, -0.1), pillow)
	_box(body, ROOM + Vector3(-3.3, 0, -0.6), ROOM + Vector3(-1.4, 0.9, 2.4))
	_block(ROOM + Vector3(1.0, 0, -2.9), ROOM + Vector3(3.2, 0.9, -1.9), wood)       # the desk
	_box(body, ROOM + Vector3(1.0, 0, -2.9), ROOM + Vector3(3.2, 0.9, -1.9))
	var screen := StandardMaterial3D.new()
	screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen.albedo_color = Color("9ff2b0")
	_block(ROOM + Vector3(1.8, 0.9, -2.5), ROOM + Vector3(2.3, 1.0, -2.2), screen)    # the handheld, lit
	screen_light = OmniLight3D.new()
	screen_light.light_color = Color("a8ffc0")
	screen_light.light_energy = 0.0
	screen_light.omni_range = 3.0
	screen_light.position = ROOM + Vector3(2.05, 1.3, -2.1)
	add_child(screen_light)
	room_lamp = OmniLight3D.new()
	room_lamp.light_color = Color("ffcf8a")
	room_lamp.light_energy = 1.6
	room_lamp.omni_range = 7.0
	room_lamp.position = ROOM + Vector3(0, 2.8, 0.5)
	add_child(room_lamp)


func _prop(id: String, at: Vector3) -> void:
	var t: Dictionary = _factory._texture(id, _rng.randi_range(0, 2))
	var tex: Texture2D = t["tex"]
	var region := Rect2(Vector2.ZERO, tex.get_size())
	if tex is AtlasTexture:
		region = Rect2(Vector2.ZERO, (tex as AtlasTexture).region.size)
	var ps := (1.0 / 32.0) * float(t.get("scale", 1.0)) * 0.85
	var c := PixelSprite3D.card(tex, region, ps, lean, _rng.randf() < 0.5)
	c.name = id
	c.position = at
	add_child(c)


func _block(lo: Vector3, hi: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = hi - lo
	mi.mesh = b
	mi.material_override = m
	mi.position = (lo + hi) / 2.0
	add_child(mi)


func _box(body: StaticBody3D, lo: Vector3, hi: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = hi - lo
	cs.shape = bx
	cs.position = (lo + hi) / 2.0
	body.add_child(cs)
