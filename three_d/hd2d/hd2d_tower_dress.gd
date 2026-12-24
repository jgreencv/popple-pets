class_name HD2DTowerDress
extends Node3D
## Thunderkiln's dressing, after the first-tower film (anime-clips/Popple-Pets-The-First-Tower-anime): rain on a wind,
## reeds, stones, boats and lanterns on the shore; in the storm floors, pillars (some broken), gold trim, a wet floor,
## mist, and lightning through the open roof. Free: code-drawn shapes and the shared prop kit only. Kept apart from
## HD2DTower so the layout (a World Bible lane proposal) can change without touching this.

const KIT := "res://data/world/prop_kit.json"
const GOLD := Color("d8b25a")
const GOLD_HI := Color("f3d98a")
const STONE := Color("4a4e57")
const STONE_DK := Color("2c2f36")

var tower: HD2DTower
var lean := 0.31                 ## prop cards lean back by this (the world's cam_pitch * prop_lean)
var _factory: PropFactory
var _rng := RandomNumberGenerator.new()
var _rain: CPUParticles3D
var _rain_level := -1
var _flash: OmniLight3D
var _shaft: MeshInstance3D
var _flash_t := 3.0
var _flash_k := 0.0
var _mists: Array[MeshInstance3D] = []
var _env: Environment
var _amb0 := 0.7


func dress(p_tower: HD2DTower, p_lean: float) -> void:
	tower = p_tower
	lean = p_lean
	name = "Dressing"
	_rng.seed = 7
	var kit: Variant = JSON.parse_string(FileAccess.get_file_as_string(KIT))
	_factory = PropFactory.make((kit as Dictionary).get("props", {}) if kit is Dictionary else {}, {})
	for L: Dictionary in tower.levels:
		var n := int(L["n"])
		if n == 0:
			_dress_shore(L)
		elif n >= 7:
			_dress_storm(L, n == 10)
		else:
			_dress_floor(L)
	_make_rain()
	_make_flash()


## Rain, lightning and mist follow the player's level. `n` -1 when out of the tower.
func follow(n: int, pos: Vector3, env: Environment) -> void:
	_env = env
	var raining := n == 0 or n >= 7
	_rain.visible = raining
	_rain.emitting = raining
	if raining:
		_rain.global_position = Vector3(pos.x + 3.0, pos.y + 11.0, pos.z - 1.0)
	if n != _rain_level:
		_rain_level = n
		_flash_t = 1.5
		if env:
			_amb0 = env.ambient_light_energy
	for m in _mists:
		m.visible = int(m.get_meta("n")) == n


func _process(delta: float) -> void:
	if _rain_level != 0 and _rain_level < 7:
		_flash.visible = false
		_shaft.visible = false
		return
	_flash_t -= delta
	if _flash_t <= 0.0:
		_flash_t = _rng.randf_range(3.5, 7.5)
		_flash_k = 1.0
		var L: Dictionary = tower.levels[_rain_level]
		var size: Vector2i = L["size"]
		_flash.global_position = (L["origin"] as Vector3) + Vector3(size.x / 2.0, 14.0, size.y / 2.0)
		_shaft.global_position = (L["origin"] as Vector3) + Vector3(size.x / 2.0, 6.0, size.y / 2.0)
		_shaft.visible = _rain_level >= 7
	if _flash_k > 0.0:
		# two quick strokes, then gone
		var k := _flash_k
		var s := (1.0 if k > 0.75 or (k > 0.45 and k < 0.6) else 0.25) * k
		_flash.visible = true
		_flash.light_energy = 9.0 * s
		(_shaft.material_override as StandardMaterial3D).albedo_color.a = 0.32 * s
		if _env:
			_env.ambient_light_energy = _amb0 + 0.9 * s
		_flash_k = maxf(0.0, _flash_k - delta * 2.2)
		if _flash_k == 0.0:
			_flash.visible = false
			(_shaft.material_override as StandardMaterial3D).albedo_color.a = 0.05
			if _env:
				_env.ambient_light_energy = _amb0
	for m in _mists:
		if m.visible:
			m.position.x += delta * float(m.get_meta("v"))
			var x0 := float(m.get_meta("x0"))
			if m.position.x > x0 + 6.0:
				m.position.x = x0 - 6.0


# --- the shore ----------------------------------------------------------------------------------------------------

func _dress_shore(L: Dictionary) -> void:
	var root: Node3D = L["root"]
	var size: Vector2i = L["size"]
	for y in size.y:
		for x in size.x:
			var c := _code(L, x, y)
			var wet := _near(L, x, y, ["w", "~"])
			var r := _rng.randf()
			match c:
				"g":
					if wet and r < 0.42:
						_prop(root, "reeds_tall" if r < 0.2 else "reeds", Vector3(x + _rng.randf(), 0.0, y + _rng.randf()))
					elif r < 0.07:
						_prop(root, "grass_tall", Vector3(x + _rng.randf(), 0.0, y + _rng.randf()))
					elif r < 0.085:
						_prop(root, "boulder_moss", Vector3(x + 0.5, 0.0, y + 0.5))
				"w":
					if _near(L, x, y, ["g", "d", "s"]) and r < 0.16:
						_prop(root, "reeds", Vector3(x + _rng.randf(), -0.1, y + _rng.randf()))
				"s", "d":
					if r < 0.025:
						_prop(root, "rock_small", Vector3(x + 0.5, 0.0, y + 0.5))
					elif r < 0.032 and c == "d":
						_prop(root, "stone_stack", Vector3(x + 0.5, 0.0, y + 0.5))
				"b":
					# boardwalk: posts down its edges, a lantern every few steps
					var edge := _code(L, x - 1, y) != "b" or _code(L, x + 1, y) != "b"
					if edge and y % 3 == 0:
						_prop(root, "dock_post", Vector3(x + 0.5, 0.0, y + 0.5))
					if edge and y % 6 == 0 and _code(L, x - 1, y) != "b":
						_lamp(root, Vector3(x + 0.3, 0.0, y + 0.5))
	# boats moored where the boardwalk meets the water, and two drifting off the gate
	var moored := 0
	for y in size.y:
		for x in size.x:
			if moored < 4 and _code(L, x, y) == "b" and _code(L, x, y + 1) in ["w", "~"] and _rng.randf() < 0.35:
				_prop(root, "boat", Vector3(x + 0.5, -0.15, y + 1.7))
				moored += 1
	for at in [Vector2(14, 12), Vector2(58, 18), Vector2(8, 38)]:
		if _code(L, int(at.x), int(at.y)) == "~":
			_prop(root, "boat", Vector3(at.x, -0.2, at.y), _rng.randf() < 0.5)
	# broken kiln pillars at the tower's foot, gold-banded like the floors above
	var gate: Array = (L["src"] as Dictionary).get("gate", [35, 22])
	for o in [Vector2(-6, 1), Vector2(6, 1), Vector2(-9, -3), Vector2(9, -3)]:
		var p := Vector2(float(gate[0]) + o.x, float(gate[1]) + o.y)
		if _code(L, int(p.x), int(p.y)) == "s":
			_pillar(root, Vector3(p.x + 0.5, 0.0, p.y + 0.5), 0.42, 2.2 + _rng.randf() * 1.6, _rng.randf() < 0.5)
	_mist(L, 0, 4, Color(0.8, 0.85, 0.9, 0.16))


# --- the floors ---------------------------------------------------------------------------------------------------

func _dress_floor(L: Dictionary) -> void:
	var root: Node3D = L["root"]
	_trim(L, root, GOLD.darkened(0.25))
	_cluster_pillars(L, root, false)


func _dress_storm(L: Dictionary, hall: bool) -> void:
	var root: Node3D = L["root"]
	_trim(L, root, GOLD)
	_cluster_pillars(L, root, hall)
	if hall:
		# the ring of columns round the hall, as in the film: tall, gold-capped, two of them broken
		var size: Vector2i = L["size"]
		var c := Vector2(size.x / 2.0, size.y / 2.0)
		var broken := [3, 8]
		for i in 12:
			var a := TAU * i / 12.0 + 0.13
			var p := c + Vector2(cos(a), sin(a)) * Vector2(12.6, 12.6)
			if _code(L, int(p.x), int(p.y)) != "s":
				p = c + Vector2(cos(a), sin(a)) * 11.6
			if _code(L, int(p.x), int(p.y)) != "s":
				continue
			_pillar(root, Vector3(p.x, 0.0, p.y), 0.55, 5.5, i in broken)
	_puddles(L, root)
	_mist(L, int(L["n"]), 5 if hall else 3, Color(0.62, 0.66, 0.74, 0.2))


## Gold trim along the top of every wall that faces the floor.
func _trim(L: Dictionary, root: Node3D, col: Color) -> void:
	var size: Vector2i = L["size"]
	var mat := _mat(col, 0.4)
	mat.emission_enabled = true
	mat.emission = col.darkened(0.4)
	mat.emission_energy_multiplier = 0.25
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 0.14, 0.18)
	bm.material = mat
	mm.mesh = bm
	var xs: Array[Transform3D] = []
	for y in size.y:
		for x in size.x:
			if _code(L, x, y) != "#":
				continue
			var top := float(tower._top(L, x, y))
			for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var nc := _code(L, x + d.x, y + d.y)
				if nc == "#" or nc == "" or nc == "x":
					continue
				var basis := Basis() if d.y != 0 else Basis(Vector3.UP, PI / 2.0)
				var at := Vector3(x + 0.5 + d.x * 0.5, top - 0.12, y + 0.5 + d.y * 0.5)
				xs.append(Transform3D(basis, at))
				xs.append(Transform3D(basis, at + Vector3(0, -0.55, 0)).scaled_local(Vector3(1.0, 0.5, 1.0)))
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## The 'c' wind breaks are drawn as pillars (one per 2x2 group); in the hall, every other one has fallen.
func _cluster_pillars(L: Dictionary, root: Node3D, hall: bool) -> void:
	var size: Vector2i = L["size"]
	var seen := {}
	var k := 0
	for y in size.y:
		for x in size.x:
			if _code(L, x, y) != "c" or seen.has(Vector2i(x, y)):
				continue
			var w := 2 if _code(L, x + 1, y) == "c" else 1
			var h := 2 if _code(L, x, y + 1) == "c" else 1
			for j in h:
				for i in w:
					seen[Vector2i(x + i, y + j)] = true
			var p := Vector3(x + w / 2.0, float(tower._lvl(L, x, y)), y + h / 2.0)
			_pillar(root, p, 0.38 * maxf(w, h), 4.8 if hall else 3.4, hall and k % 2 == 1)
			k += 1


func _pillar(root: Node3D, at: Vector3, r: float, h: float, broken: bool) -> void:
	var stone := _mat(STONE.lerp(Color("5a5e68"), _rng.randf()), 0.85)
	var hh := h * (0.45 if broken else 1.0)
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.92
	cm.bottom_radius = r
	cm.height = hh
	cm.radial_segments = 10
	cm.material = stone
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = at + Vector3(0, hh / 2.0, 0)
	root.add_child(mi)
	# base, and a gold band near the foot
	_disc(root, at + Vector3(0, 0.12, 0), r * 1.3, 0.24, _mat(STONE_DK, 0.9))
	_disc(root, at + Vector3(0, 0.42, 0), r * 1.04, 0.1, _mat(GOLD, 0.35))
	if broken:
		# a jagged top, the fallen drum beside it and some rubble
		var tilt := MeshInstance3D.new()
		var t := CylinderMesh.new()
		t.top_radius = r * 0.5
		t.bottom_radius = r * 0.92
		t.height = r * 0.9
		t.radial_segments = 7
		t.material = stone
		tilt.mesh = t
		tilt.position = at + Vector3(0.08, hh + r * 0.3, 0.05)
		tilt.rotation = Vector3(0.35, 0.6, 0.2)
		root.add_child(tilt)
		var drum := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = r * 0.9
		dm.bottom_radius = r * 0.9
		dm.height = h * 0.4
		dm.radial_segments = 10
		dm.material = stone
		drum.mesh = dm
		var side := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
		drum.position = at + side * (r + h * 0.22) + Vector3(0, r * 0.9, 0)
		drum.rotation = Vector3(0, atan2(side.x, side.z), PI / 2.0)
		root.add_child(drum)
		for i in 4:
			var b := MeshInstance3D.new()
			var bm := BoxMesh.new()
			var s := _rng.randf_range(0.12, 0.28)
			bm.size = Vector3(s, s * 0.7, s * 1.2)
			bm.material = stone
			b.mesh = bm
			b.position = at + Vector3(_rng.randf_range(-1.2, 1.2), s * 0.35, _rng.randf_range(-1.2, 1.2))
			b.rotation.y = _rng.randf() * TAU
			root.add_child(b)
	else:
		_disc(root, at + Vector3(0, h + 0.06, 0), r * 1.08, 0.12, _mat(STONE_DK.lerp(GOLD, 0.35), 0.5))
		_disc(root, at + Vector3(0, h - 0.18, 0), r * 1.02, 0.08, _mat(GOLD, 0.3))


func _disc(root: Node3D, at: Vector3, r: float, h: float, m: Material) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 10
	cm.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## Rain pools on the stone: flat, glossy, a little lighter than the floor.
func _puddles(L: Dictionary, root: Node3D) -> void:
	var size: Vector2i = L["size"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.62, 0.75, 0.32)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	m.metallic_specular = 1.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	for i in 26:
		var x := _rng.randi_range(2, size.x - 3)
		var y := _rng.randi_range(2, size.y - 3)
		if _code(L, x, y) != "s":
			continue
		var pm := PlaneMesh.new()
		pm.size = Vector2(_rng.randf_range(0.8, 2.4), _rng.randf_range(0.6, 1.6))
		pm.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.position = Vector3(x + 0.5, float(tower._lvl(L, x, y)) + 0.015, y + 0.5)
		mi.rotation.y = _rng.randf() * TAU
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


func _mist(L: Dictionary, n: int, count: int, col: Color) -> void:
	var root: Node3D = L["root"]
	var size: Vector2i = L["size"]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	for i in count:
		var pm := PlaneMesh.new()
		pm.size = Vector2(_rng.randf_range(8, 14), _rng.randf_range(3, 6))
		pm.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		var x0 := _rng.randf_range(4.0, size.x - 4.0)
		mi.position = Vector3(x0, 0.35 + i * 0.12, _rng.randf_range(4.0, size.y - 4.0))
		mi.set_meta("x0", x0)
		mi.set_meta("v", _rng.randf_range(0.25, 0.6))
		mi.set_meta("n", n)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		root.add_child(mi)
		_mists.append(mi)


func _lamp(root: Node3D, at: Vector3) -> void:
	_prop(root, "stone_lantern", at)
	var l := OmniLight3D.new()
	l.light_color = Color("ffb466")
	l.light_energy = 1.1
	l.omni_range = 4.0
	l.position = at + Vector3(0, 1.3, 0)
	root.add_child(l)


# --- weather ------------------------------------------------------------------------------------------------------

func _make_rain() -> void:
	_rain = CPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = 900
	_rain.lifetime = 0.75
	_rain.preprocess = 0.75
	_rain.local_coords = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(18.0, 0.5, 14.0)
	_rain.direction = Vector3(-0.28, -1.0, 0.08)   # a wind off the lake
	_rain.spread = 2.0
	_rain.gravity = Vector3(0, -6, 0)
	_rain.initial_velocity_min = 15.0
	_rain.initial_velocity_max = 19.0
	_rain.particle_flag_align_y = true
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.55)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.82, 0.88, 1.0, 0.42)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	q.material = m
	_rain.mesh = q
	_rain.emitting = false
	_rain.visible = false
	add_child(_rain)


func _make_flash() -> void:
	_flash = OmniLight3D.new()
	_flash.light_color = Color(0.78, 0.84, 1.0)
	_flash.omni_range = 34.0
	_flash.omni_attenuation = 0.6
	_flash.visible = false
	add_child(_flash)
	# the column of storm light from the open roof onto the hall's ring
	_shaft = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 3.2
	cm.bottom_radius = 4.6
	cm.height = 12.0
	cm.cap_top = false
	cm.cap_bottom = false
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.8, 0.86, 1.0, 0.05)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_shaft.mesh = cm
	_shaft.material_override = m
	_shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shaft.visible = false
	add_child(_shaft)


# --- helpers ------------------------------------------------------------------------------------------------------

func _prop(root: Node3D, id: String, at: Vector3, flip := false) -> void:
	var t: Dictionary = _factory._texture(id, _rng.randi_range(0, 2))
	var tex: Texture2D = t["tex"]
	var region := Rect2(Vector2.ZERO, tex.get_size())
	if tex is AtlasTexture:
		region = Rect2(Vector2.ZERO, (tex as AtlasTexture).region.size)
	var ps := (1.0 / 32.0) * float(t.get("scale", 1.0)) * 0.85
	var c := PixelSprite3D.card(tex, region, ps, lean, flip or _rng.randf() < 0.5)
	c.name = id
	c.position = at
	root.add_child(c)


func _mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	return m


func _code(L: Dictionary, x: int, y: int) -> String:
	return tower._code(L, x, y)


func _near(L: Dictionary, x: int, y: int, codes: Array) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if _code(L, x + d.x, y + d.y) in codes:
			return true
	return false
