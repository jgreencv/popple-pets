class_name HD2DRooftops
extends Node3D
## Suiren's rooftops at night, where Ren fights you beside Zeke (Jerome, Dec 24 7:46 AM: "Yes, please ... So it's
## aligned" with the Ren film, anime-clips/Popple-Pets-Ren-anime). As in the film: a long run of dark tiled roof ridges
## high over the town, lit windows and lanterns far below, and at the end the shrine gate where Ren stands in a purple
## glow. Built far from Suiren like the Pale Keep and the tower. Free: code-drawn roof tiles and the shared prop kit.

const KIT := "res://data/world/prop_kit.json"
const ORIGIN := Vector3(900.0, 0.0, -200.0)
const LONG := 28                 ## the walkway along x, in cells
const WIDE := 7                  ## across z
const TPC := 16                  ## texels per cell
const TILE := Color("34426a")
const TILE_HI := Color("5a6c9c")
const TILE_DK := Color("1e2742")
const RIDGE := Color("6a78a2")
const REN := Color("a25cff")

var lean := 0.31
var _factory: PropFactory
var _rng := RandomNumberGenerator.new()
var spawn := Vector3.ZERO          ## where you land, at the west end
var gate := Vector3.ZERO           ## Ren's shrine gate, at the east end


func build(p_lean: float) -> void:
	name = "Rooftops"
	lean = p_lean
	_rng.seed = 23
	var kit: Variant = JSON.parse_string(FileAccess.get_file_as_string(KIT))
	_factory = PropFactory.make((kit as Dictionary).get("props", {}) if kit is Dictionary else {}, {})
	position = ORIGIN
	_walkway()
	_town_below()
	_gate()
	_lanterns()
	spawn = ORIGIN + Vector3(4.0, 0.05, WIDE / 2.0)
	gate = ORIGIN + Vector3(LONG - 2.5, 0.0, WIDE / 2.0)


## The ridge you fight on: one flat run of roof tiles with raised ridge caps along both sides (they keep you up here).
func _walkway() -> void:
	var img := Image.create(LONG * TPC, WIDE * TPC, false, Image.FORMAT_RGBA8)
	for y in WIDE * TPC:
		for x in LONG * TPC:
			# rows of half-round tiles running along the roof: dark in the joins, a lit crown on each tile
			var row := y % 8
			var off := 4 if (y / 8) % 2 == 1 else 0
			var col := (x + off) % 8
			var c := TILE
			if row == 0:
				c = TILE_DK
			elif row <= 2 and col >= 2 and col <= 5:
				c = TILE_HI
			elif col == 0:
				c = TILE_DK
			if _rng.randf() < 0.04:
				c = c.darkened(0.12)
			img.set_pixel(x, y, c)
	# the ridge line down the middle, as on the film's roofs
	for x in LONG * TPC:
		for yy in [WIDE * TPC / 2 - 1, WIDE * TPC / 2]:
			img.set_pixel(x, yy, RIDGE)
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.55
	mat.metallic_specular = 0.6
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(LONG, WIDE)
	mi.mesh = pm
	mi.material_override = mat
	mi.position = Vector3(LONG / 2.0, 0.0, WIDE / 2.0)
	add_child(mi)
	var body := StaticBody3D.new()
	add_child(body)
	_box(body, Vector3(0, -0.6, 0), Vector3(LONG, 0.0, WIDE))
	# ridge caps: low walls along the long sides and the west end
	var cap := StandardMaterial3D.new()
	cap.albedo_color = RIDGE
	cap.roughness = 0.6
	for z in [0.0, WIDE - 0.4]:
		_block(Vector3(0, 0, z), Vector3(LONG, 0.45, z + 0.4), cap)
		_box(body, Vector3(0, 0, z), Vector3(LONG, 2.5, z + 0.4))
	_block(Vector3(0, 0, 0), Vector3(0.4, 0.45, WIDE), cap)
	_box(body, Vector3(0, 0, 0), Vector3(0.4, 2.5, WIDE))
	_box(body, Vector3(LONG - 0.4, 0, 0), Vector3(LONG, 2.5, WIDE))
	# the sloped roof falling away on each side, so the ridge reads as a ridge
	for side in [-1.0, 1.0]:
		var s := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(LONG, 3.2)
		s.mesh = q
		s.material_override = mat
		var z0 := 0.0 if side < 0.0 else float(WIDE)
		s.position = Vector3(LONG / 2.0, -0.9, z0 + side * 1.4)
		s.rotation = Vector3(side * deg_to_rad(-34.0), 0, 0)
		add_child(s)


## Suiren far below: roofs, lit windows and lanterns in the dark, as the film shows over Ren's shoulder.
func _town_below() -> void:
	var houses := ["house_teal", "house_red", "house_mid", "house_wide", "house_small", "teahouse", "house_tall"]
	for i in 26:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector3(_rng.randf_range(-4.0, LONG + 4.0), -6.5, (0.0 if side < 0.0 else float(WIDE)) + side * _rng.randf_range(4.0, 10.0))
		_prop(houses[_rng.randi() % houses.size()], at)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("ffc070")
	glow.emission_enabled = true
	glow.emission = Color("ffb050")
	glow.emission_energy_multiplier = 2.0
	for i in 140:
		var w := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.18, 0.12, 0.05)
		w.mesh = b
		w.material_override = glow
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		w.position = Vector3(_rng.randf_range(-10.0, LONG + 10.0), _rng.randf_range(-9.0, -4.5), (0.0 if side < 0.0 else float(WIDE)) + side * _rng.randf_range(5.0, 22.0))
		add_child(w)
	for i in 6:
		var l := OmniLight3D.new()
		l.light_color = Color("ffa860")
		l.light_energy = 1.4
		l.omni_range = 7.0
		l.position = Vector3(i * 5.0 + 2.0, -4.0, -5.0 if i % 2 == 0 else WIDE + 5.0)
		add_child(l)


## The shrine gate at the top of the stairs where Ren waits, in his purple light.
func _gate() -> void:
	var red := StandardMaterial3D.new()
	red.albedo_color = Color("5a2440")
	red.roughness = 0.5
	var x := LONG - 1.6
	for z in [1.2, WIDE - 1.2]:
		_block(Vector3(x - 0.25, 0, z - 0.25), Vector3(x + 0.25, 3.6, z + 0.25), red)
	_block(Vector3(x - 0.45, 3.4, 0.4), Vector3(x + 0.45, 3.75, WIDE - 0.4), red)
	_block(Vector3(x - 0.3, 2.8, 0.9), Vector3(x + 0.3, 3.0, WIDE - 0.9), red)
	var l := OmniLight3D.new()
	l.light_color = REN
	l.light_energy = 2.4
	l.omni_range = 9.0
	l.position = Vector3(x - 1.0, 2.0, WIDE / 2.0)
	add_child(l)


func _lanterns() -> void:
	for i in 4:
		var at := Vector3(5.0 + i * 6.0, 0.0, 0.25 if i % 2 == 0 else WIDE - 0.25)
		_prop("red_lantern", at + Vector3(0, 0.45, 0))
		var l := OmniLight3D.new()
		l.light_color = Color("ff9a5a")
		l.light_energy = 1.2
		l.omni_range = 4.5
		l.position = at + Vector3(0, 1.4, 0)
		add_child(l)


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
