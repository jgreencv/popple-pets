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
const LONG := 52                 ## the street along x: the school at the west end, home at the east
const WIDE := 9
const TPC := 16

var lean := 0.31
var _factory: PropFactory
var _rng := RandomNumberGenerator.new()
var start := Vector3.ZERO          ## the school gate, where you walk out
var friends := {}                  ## Suzu and Ren by the school gate, to talk to if you like
var door := Vector3.ZERO           ## your front door
var room_spawn := Vector3.ZERO
var desk := Vector3.ZERO           ## where you sit with the handheld
var screen_light: OmniLight3D      ## the handheld's glow on the desk
var desk_meshes: Array = []        ## the room's desk and handheld: hidden while the school sheet draws its own desk
var room_lamp: OmniLight3D


func build(p_lean: float) -> void:
	name = "City_KaioluBay"
	lean = p_lean
	_rng.seed = 31
	var kit: Variant = JSON.parse_string(FileAccess.get_file_as_string(KIT))
	_factory = PropFactory.make((kit as Dictionary).get("props", {}) if kit is Dictionary else {}, {})
	_street()
	_dress()
	var door_l := OmniLight3D.new()  # your porch light
	door_l.light_color = Color("ffe0a0")
	door_l.light_energy = 1.8
	door_l.omni_range = 4.0
	door_l.position = ORIGIN + Vector3(LONG - 2.5, 2.0, 1.6)
	add_child(door_l)
	_room()
	start = ORIGIN + Vector3(8.25, 0.05, 1.3)  # out of the school gate
	friends = {"suzu": ORIGIN + Vector3(5.6, 0.05, 1.5), "ren": ORIGIN + Vector3(10.9, 0.05, 1.5), "taiga": ORIGIN + Vector3(12.6, 0.05, 1.1)}
	door = ORIGIN + Vector3(LONG - 2.5, 0.05, 2.2)
	room_spawn = ROOM + Vector3(0.0, 0.05, 2.2)
	desk = ROOM + Vector3(1.9, 0.05, -1.2)


# --- the street ---------------------------------------------------------------------------------------------------
## Kaiolu Bay is home, so it must not look like Hunto (Jerome, Dec 24 9:47 AM: "a completely different environment
## compared to Suiren ... it can feature your school, you walking out of school"). Everything here is code-drawn and
## free: painted concrete and stucco instead of Suiren's timber and tile, flat and gabled roofs, glass shop fronts with
## signs, modern lamp posts, power lines, parked cars, a bus shelter and a vending machine. The shared prop kit only
## adds greenery (trees, bushes, planters) and a bench. Dusk, going to night as you walk.

func _tex(w: int, h: int, wall: Color, rows: int, cols: int, lit: float, door := -1, trim := Color.TRANSPARENT) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(wall)
	for y in h:  # a little render so the wall is not flat
		for x in w:
			if _rng.randf() < 0.06:
				img.set_pixel(x, y, wall.darkened(0.06))
	if trim.a > 0.0:
		for x in w:
			for y in 3:
				img.set_pixel(x, y, trim)
				img.set_pixel(x, h - 1 - y, trim.darkened(0.2))
	var cw := w / cols
	var rh := (h - 6) / rows
	for r in rows:
		for c in cols:
			if c == door and r == rows - 1:
				for y in range(r * rh + 6, (r + 1) * rh + 6):
					for x in range(c * cw + cw / 4, c * cw + cw * 3 / 4):
						img.set_pixel(x, mini(h - 1, y), Color("3b2a22"))
				continue
			var on := _rng.randf() < lit
			var glass := Color("ffd890") if on else Color("2c3850")
			for y in range(r * rh + 6 + rh / 5, r * rh + 6 + rh * 4 / 5):
				for x in range(c * cw + cw / 5, c * cw + cw * 4 / 5):
					var g := glass
					if (x - c * cw) == cw / 2 or (y - r * rh) == rh / 2 + 6:
						g = wall.darkened(0.35)  # the window bars
					img.set_pixel(x, y, g)
	return ImageTexture.create_from_image(img)


func _mat(tex: Texture2D = null, col := Color.WHITE, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if tex:
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 0.85
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	return m


## A building: a box with its facade texture on the street side, a flat or gabled roof.
func _building(x0: float, w: float, d: float, h: float, wall: Color, roof: Color, rows: int, cols: int, lit: float, gable := false, door := -1, trim := Color.TRANSPARENT) -> void:
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, d)
	body.mesh = bm
	body.material_override = _mat(_tex(int(w * 16), int(h * 16), wall, rows, cols, lit, door, trim))
	body.position = ORIGIN + Vector3(x0 + w / 2.0, h / 2.0, -d / 2.0 - 0.1)
	add_child(body)
	var rm := MeshInstance3D.new()
	if gable:
		var pm := PrismMesh.new()
		pm.size = Vector3(w + 0.4, 1.3, d + 0.4)
		rm.mesh = pm
		rm.position = body.position + Vector3(0, h / 2.0 + 0.65, 0)
	else:
		var fm := BoxMesh.new()
		fm.size = Vector3(w + 0.2, 0.25, d + 0.2)
		rm.mesh = fm
		rm.position = body.position + Vector3(0, h / 2.0 + 0.12, 0)
	rm.material_override = _mat(null, roof)
	add_child(rm)


func _label(text: String, at: Vector3, size := 48, col := Color("fff4d8")) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.005
	l.double_sided = false
	l.modulate = col
	l.outline_size = 10
	l.outline_modulate = Color(0.08, 0.06, 0.1)
	l.position = at
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	add_child(l)


func _lamp(at: Vector3, energy := 1.7) -> void:
	_block(at + Vector3(-0.06, 0, -0.06), at + Vector3(0.06, 2.9, 0.06), _mat(null, Color("5c6370")))
	_block(at + Vector3(-0.06, 2.8, -0.06), at + Vector3(0.06, 2.9, 0.75), _mat(null, Color("5c6370")))
	_block(at + Vector3(-0.15, 2.7, 0.55), at + Vector3(0.15, 2.8, 0.85), _mat(null, Color("fff0c8"), 3.0))
	var l := OmniLight3D.new()
	l.light_color = Color("ffd9a0")
	l.light_energy = energy
	l.omni_range = 7.0
	l.position = at + Vector3(0, 2.5, 0.7)
	add_child(l)


func _car(at: Vector3, col: Color) -> void:
	_block(at + Vector3(-1.0, 0.18, -0.5), at + Vector3(1.0, 0.75, 0.5), _mat(null, col))
	_block(at + Vector3(-0.55, 0.75, -0.45), at + Vector3(0.6, 1.2, 0.45), _mat(null, Color("8fb4d6")))
	for wx in [-0.65, 0.65]:
		for wz in [-0.5, 0.5]:
			var w := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.2
			cm.bottom_radius = 0.2
			cm.height = 0.14
			w.mesh = cm
			w.rotation.x = PI / 2.0
			w.material_override = _mat(null, Color("1b1b20"))
			w.position = at + Vector3(wx, 0.2, wz)
			add_child(w)
	_block(at + Vector3(0.98, 0.45, -0.38), at + Vector3(1.02, 0.6, -0.18), _mat(null, Color("fff2c0"), 2.0))
	_block(at + Vector3(0.98, 0.45, 0.18), at + Vector3(1.02, 0.6, 0.38), _mat(null, Color("fff2c0"), 2.0))


func _street() -> void:
	var img := Image.create(LONG * TPC, WIDE * TPC, false, Image.FORMAT_RGBA8)
	for y in WIDE * TPC:
		for x in LONG * TPC:
			var c := Color("3a3d45")  # asphalt
			var row := y / TPC
			if row <= 1 or row >= WIDE - 2:
				c = Color("a7a39a") if (x / 16 + y / 16) % 2 == 0 else Color("9d998f")  # pale concrete pavement
				if x % 16 == 0 or y % 16 == 0:
					c = c.darkened(0.12)
			elif y == (WIDE * TPC) / 2 and (x / 12) % 2 == 0:
				c = Color("e8d36a")  # a yellow centre line
			if _rng.randf() < 0.05:
				c = c.darkened(0.08)
			img.set_pixel(x, y, c)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(LONG, WIDE)
	mi.mesh = pm
	mi.material_override = _mat(ImageTexture.create_from_image(img))
	mi.position = ORIGIN + Vector3(LONG / 2.0, 0.0, WIDE / 2.0)
	add_child(mi)
	var gm := MeshInstance3D.new()  # lawns out to the edge of sight
	var gp := PlaneMesh.new()
	gp.size = Vector2(LONG + 80, WIDE + 80)
	gm.mesh = gp
	gm.material_override = _mat(null, Color("2f4a2a"))
	gm.position = ORIGIN + Vector3(LONG / 2.0, -0.02, WIDE / 2.0)
	add_child(gm)
	var rm := MeshInstance3D.new()  # the room's own dark floor around it
	var rp := PlaneMesh.new()
	rp.size = Vector2(40, 40)
	rm.mesh = rp
	rm.material_override = _mat(null, Color("0b0e1a"))
	rm.position = ROOM + Vector3(0, -0.03, 0)
	add_child(rm)
	var body := StaticBody3D.new()
	add_child(body)
	_box(body, ORIGIN + Vector3(0, -0.6, 0), ORIGIN + Vector3(LONG, 0, WIDE))
	_box(body, ORIGIN + Vector3(0, 0, -0.4), ORIGIN + Vector3(LONG, 2.5, 0.6))      # the buildings' side
	_box(body, ORIGIN + Vector3(0, 0, WIDE - 0.2), ORIGIN + Vector3(LONG, 2.5, WIDE + 0.4))
	_box(body, ORIGIN + Vector3(-0.4, 0, 0), ORIGIN + Vector3(0.2, 2.5, WIDE))
	_box(body, ORIGIN + Vector3(LONG - 0.2, 0, 0), ORIGIN + Vector3(LONG + 0.4, 2.5, WIDE))
	# your school, at the west end: two storeys of cream concrete with teal trim, its name and clock over the gate
	_building(0.5, 6.5, 7.0, 4.4, Color("e9e1cc"), Color("6d7c83"), 2, 4, 0.35, false, -1, Color("3f8f8a"))
	_building(9.5, 6.5, 7.0, 4.4, Color("e9e1cc"), Color("6d7c83"), 2, 4, 0.3, false, -1, Color("3f8f8a"))
	_building(6.9, 2.7, 9.0, 4.9, Color("ddd4bd"), Color("6d7c83"), 2, 1, 0.6, false, 0, Color("3f8f8a"))  # the entrance
	_block(ORIGIN + Vector3(5.6, 4.15, 0.36), ORIGIN + Vector3(10.9, 4.85, 0.42), _mat(null, Color("2f6f6a")))  # the name board
	_label("KAIOLU BAY SCHOOL", ORIGIN + Vector3(8.25, 4.5, 0.46), 96)
	var clock := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.42
	cm.height = 0.08
	clock.mesh = cm
	clock.rotation.x = PI / 2.0
	clock.material_override = _mat(null, Color("fbf6e6"), 0.6)
	clock.position = ORIGIN + Vector3(8.25, 3.6, 0.42)
	add_child(clock)
	for gx in [6.7, 9.8]:  # gate pillars
		_block(ORIGIN + Vector3(gx - 0.2, 0, 0.6), ORIGIN + Vector3(gx + 0.2, 1.5, 1.0), _mat(null, Color("cfc6ae")))
	_block(ORIGIN + Vector3(11.9, 0, 0.7), ORIGIN + Vector3(12.0, 4.0, 0.8), _mat(null, Color("c9ccd2")))  # flagpole
	_block(ORIGIN + Vector3(12.0, 3.3, 0.74), ORIGIN + Vector3(12.9, 3.85, 0.76), _mat(null, Color("2d6fb0")))
	# shops: the corner mart, shave ice, the laundromat (bright glass fronts and signs)
	_building(17.0, 4.2, 5.0, 3.2, Color("f4f1ea"), Color("4a5058"), 1, 3, 0.95, false, 1, Color("d9473f"))
	_label("MART 24", ORIGIN + Vector3(19.1, 2.85, 0.35), 44, Color("ffe36a"))
	_building(21.6, 3.6, 5.0, 3.0, Color("9fd6d0"), Color("4a5058"), 1, 2, 0.9, false, 0, Color("f08aa8"))
	_label("SHAVE ICE", ORIGIN + Vector3(23.4, 2.65, 0.35), 40, Color("ffffff"))
	_building(25.6, 3.8, 5.0, 3.0, Color("c8c3da"), Color("4a5058"), 1, 2, 0.8, false, 1, Color("5868a8"))
	_label("LAUNDRY", ORIGIN + Vector3(27.5, 2.65, 0.35), 40, Color("dff0ff"))
	for sx in [18.6, 22.6]:  # awnings
		_block(ORIGIN + Vector3(sx - 1.4, 2.2, 0.0), ORIGIN + Vector3(sx + 1.4, 2.3, 0.9), _mat(null, Color("d9473f") if sx < 20 else Color("f08aa8")))
	# houses: pastel stucco with gabled roofs, porch lights; yours is the last one, with its door
	var pastel := [Color("f2d7a6"), Color("b9d8c2"), Color("f0b9a8"), Color("cfe0ef"), Color("e8e2b0")]
	var roofs := [Color("8a4a3c"), Color("4f6b7a"), Color("6b5a4a"), Color("3f5a48")]
	var hx := 30.2
	var k := 0
	while hx < LONG - 6.5:
		var w := _rng.randf_range(3.6, 4.4)
		_building(hx, w, 5.5, 2.6, pastel[k % pastel.size()], roofs[k % roofs.size()], 1, 2, 0.6, true, 0)
		hx += w + 0.9
		k += 1
	_building(LONG - 4.6, 4.2, 5.5, 2.8, Color("f7e6c4"), Color("2f5d73"), 1, 2, 0.8, true, 1, Color("ffffff"))
	_label("HOME", ORIGIN + Vector3(LONG - 2.5, 3.1, 0.35), 34, Color("ffe8b0"))


## More life on the walk home (Jerome, Dec 24 review: "the town needs a lot more detail").
func _dress() -> void:
	# lamps on both pavements, power poles and the lines between them
	for i in 7:
		_lamp(ORIGIN + Vector3(3.0 + i * 7.5, 0.0, 1.5))
	var poles := []
	for i in 7:
		var at := ORIGIN + Vector3(1.5 + i * 8.2, 0.0, WIDE - 0.6)
		_block(at + Vector3(-0.08, 0, -0.08), at + Vector3(0.08, 4.2, 0.08), _mat(null, Color("6b5848")))
		_block(at + Vector3(-0.6, 3.9, -0.05), at + Vector3(0.6, 4.0, 0.05), _mat(null, Color("6b5848")))
		poles.append(at)
	for i in poles.size() - 1:
		for off in [-0.5, 0.5]:
			var a: Vector3 = poles[i] + Vector3(off, 3.95, 0)
			var b: Vector3 = poles[i + 1] + Vector3(off, 3.95, 0)
			var mid := (a + b) / 2.0 + Vector3(0, -0.25, 0)
			_block(Vector3(a.x, mid.y - 0.015, a.z - 0.015), Vector3(b.x, mid.y + 0.015, a.z + 0.015), _mat(null, Color("1e1e24")))
	# the bus shelter and a glowing vending machine across from the shops
	_block(ORIGIN + Vector3(17.0, 0, WIDE - 1.4), ORIGIN + Vector3(17.08, 2.3, WIDE - 0.4), _mat(null, Color("7a8088")))
	_block(ORIGIN + Vector3(19.9, 0, WIDE - 1.4), ORIGIN + Vector3(19.98, 2.3, WIDE - 0.4), _mat(null, Color("7a8088")))
	_block(ORIGIN + Vector3(17.0, 2.3, WIDE - 1.5), ORIGIN + Vector3(20.0, 2.4, WIDE - 0.3), _mat(null, Color("9aa2ad")))
	var glass := _mat(null, Color(0.7, 0.85, 1.0, 0.35))
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_block(ORIGIN + Vector3(17.0, 0.3, WIDE - 0.45), ORIGIN + Vector3(20.0, 2.2, WIDE - 0.4), glass)
	_label("BUS 12", ORIGIN + Vector3(18.5, 2.6, WIDE - 0.9), 30, Color("ffffff"))
	_prop("bench", ORIGIN + Vector3(18.5, 0.0, WIDE - 0.9))
	_block(ORIGIN + Vector3(21.2, 0, WIDE - 1.2), ORIGIN + Vector3(22.0, 1.9, WIDE - 0.6), _mat(null, Color("e04a4a")))
	_block(ORIGIN + Vector3(21.3, 0.9, WIDE - 1.22), ORIGIN + Vector3(21.9, 1.75, WIDE - 1.2), _mat(null, Color("cfefff"), 2.2))
	var vl := OmniLight3D.new()
	vl.light_color = Color("cfe8ff")
	vl.light_energy = 1.2
	vl.omni_range = 3.0
	vl.position = ORIGIN + Vector3(21.6, 1.3, WIDE - 1.8)
	add_child(vl)
	# parked cars along the kerb
	var cars := [Color("d6d9de"), Color("2f5d8a"), Color("b23a34"), Color("e3c25a")]
	for i in 4:
		_car(ORIGIN + Vector3([13.0, 26.0, 34.5, 42.0][i], 0.0, WIDE - 2.6), cars[i])
	# greenery: trees and bushes behind the low wall, yards and planters in front of the houses and the school
	for i in 9:
		_prop(["tree_round", "tree_cherry", "tree_round_big"][i % 3], ORIGIN + Vector3(2.5 + i * 5.8, 0.0, WIDE + 1.0))
	for x in [1.5, 4.2, 12.4, 15.2]:
		_prop("planter", ORIGIN + Vector3(x, 0.0, 1.0))
	var hx := 30.5
	while hx < LONG - 1.0:
		_prop(["bush_flower", "flowers", "bush", "planter"][_rng.randi() % 4], ORIGIN + Vector3(hx, 0.0, 1.0))
		hx += _rng.randf_range(1.6, 2.4)
	var wall := _mat(null, Color("cbc2ae"))
	_block(ORIGIN + Vector3(0, 0, WIDE + 0.2), ORIGIN + Vector3(LONG, 0.7, WIDE + 0.45), wall)
	# road marks: a zebra crossing outside the school gate, kerbs, drains, puddles that catch the lamps
	var paint := _mat(null, Color("eceae2"))
	for i in 7:
		_block(ORIGIN + Vector3(7.4, 0.005, 2.2 + i * 0.7), ORIGIN + Vector3(9.1, 0.012, 2.5 + i * 0.7), paint)
	for side in [2.0, WIDE - 2.0]:
		_block(ORIGIN + Vector3(0.0, 0.0, side - 0.06), ORIGIN + Vector3(LONG, 0.07, side + 0.06), _mat(null, Color("cdc9bf")))
	for i in 6:
		_block(ORIGIN + Vector3(4.0 + i * 8.0, 0.004, WIDE - 2.25), ORIGIN + Vector3(4.6 + i * 8.0, 0.01, WIDE - 2.05), _mat(null, Color("1d1f26")))
	for i in 8:  # windows glow on the street
		var l := OmniLight3D.new()
		l.light_color = Color("ffc070") if i % 3 else Color("bfe0ff")
		l.light_energy = 0.8
		l.omni_range = 3.8
		l.position = ORIGIN + Vector3(3.0 + i * 6.5, 1.5, 0.9)
		add_child(l)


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
	desk_meshes.append(_block(ROOM + Vector3(1.0, 0, -2.9), ROOM + Vector3(3.2, 0.9, -1.9), wood))       # the desk
	_box(body, ROOM + Vector3(1.0, 0, -2.9), ROOM + Vector3(3.2, 0.9, -1.9))
	var screen := StandardMaterial3D.new()
	screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen.albedo_color = Color("9ff2b0")
	desk_meshes.append(_block(ROOM + Vector3(1.8, 0.9, -2.5), ROOM + Vector3(2.3, 1.0, -2.2), screen))    # the handheld, lit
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


func _block(lo: Vector3, hi: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = hi - lo
	mi.mesh = b
	mi.material_override = m
	mi.position = (lo + hi) / 2.0
	add_child(mi)
	return mi


func _box(body: StaticBody3D, lo: Vector3, hi: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = hi - lo
	cs.shape = bx
	cs.position = (lo + hi) / 2.0
	body.add_child(cs)
