class_name HD2DLight
extends RefCounted
## HD-2D light animations for summons and Light Contracts. Every piece is real light in the 3D world: an OmniLight3D
## rides with each glow, so the ground, the hero and the Popples around it light up and cast shadows.
## Same language as the 2D Light Contract (scripts/ui/contract_ceremony.gd): a glyph circle, the Essence star, a ring
## of light at the hero's hand; plus a pillar of light for summons. Pieces free themselves.

const PS := 1.0 / 16.0
const ESSENCE := Color(0.49, 0.82, 1.0)
const GOLD := Color(1.0, 0.9, 0.62)

## The Essence star, 9 x 9 (from the 2D ceremony): A edge, B body, W core.
const STAR := [
	"....A....",
	"....A....",
	"...ABA...",
	"..ABWBA..",
	"AABWWWBAA",
	"..ABWBA..",
	"...ABA...",
	"....A....",
	"....A....",
]
const STAR_COLORS := {"A": Color("2a6ad8"), "B": Color("7cd0ff"), "W": Color("f4fbff")}

static var _star_tex: Texture2D
static var _glyph_tex: Texture2D
static var _ring_tex: Texture2D


static func star_texture() -> Texture2D:
	if _star_tex == null:
		var img := Image.create(9, 9, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for y in 9:
			for x in 9:
				var ch := String(STAR[y])[x]
				if STAR_COLORS.has(ch):
					img.set_pixel(x, y, STAR_COLORS[ch])
		_star_tex = ImageTexture.create_from_image(img)
	return _star_tex


## A 64 x 64 glyph circle: two rings, twelve marks between them, a four-point star in the middle. Hard pixels.
static func glyph_texture() -> Texture2D:
	if _glyph_tex == null:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var c := Vector2(31.5, 31.5)
		for y in n:
			for x in n:
				var d := Vector2(x, y).distance_to(c)
				if (d >= 29.5 and d < 31.0) or (d >= 21.5 and d < 22.6):
					img.set_pixel(x, y, Color(1, 1, 1, 1))
				elif d >= 24.0 and d < 27.5:
					var a := fposmod(atan2(y - c.y, x - c.x), TAU)
					var k := fposmod(a / TAU * 12.0, 1.0)
					var mark := k < 0.10 or (k > 0.42 and k < 0.58 and d < 26.0)
					if mark:
						img.set_pixel(x, y, Color(1, 1, 1, 0.9))
		for i in range(-6, 7):
			var a := 1.0 - absf(i) / 7.0
			img.set_pixel(32 + i, 32, Color(1, 1, 1, a))
			img.set_pixel(32, 32 + i, Color(1, 1, 1, a))
		_glyph_tex = ImageTexture.create_from_image(img)
	return _glyph_tex


## A thin pixel ring for the burst of light at the hand.
static func ring_texture() -> Texture2D:
	if _ring_tex == null:
		var n := 32
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for y in n:
			for x in n:
				var d := Vector2(x, y).distance_to(Vector2(15.5, 15.5))
				if d >= 13.5 and d < 15.2:
					img.set_pixel(x, y, Color(1, 1, 1, 1))
		_ring_tex = ImageTexture.create_from_image(img)
	return _ring_tex


static func _glow_mat(tex: Texture2D, color: Color, billboard := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.albedo_texture = tex
	m.albedo_color = color
	m.no_depth_test = false
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return m


static func _light(parent: Node3D, color: Color, energy: float, range_: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_
	l.omni_attenuation = 1.4
	l.shadow_enabled = true
	parent.add_child(l)
	return l


## A glyph circle of light on the ground under `at`, spinning, with rising motes and a real light that swells.
## Lasts `life` seconds, then fades and frees itself. Returns the holder (move it with what it marks).
static func glyph_circle(parent: Node, at: Vector3, radius := 1.3, color := ESSENCE, life := 1.8) -> Node3D:
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = at + Vector3(0, 0.04, 0)
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()  # flat on the ground (a QuadMesh always faces +Z)
	q.size = Vector2(radius * 2.0, radius * 2.0)
	var m := _glow_mat(glyph_texture(), Color(color.r * 1.6, color.g * 1.6, color.b * 1.6, 1.0))
	q.material = m
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	var l := _light(holder, color, 0.0, radius * 3.4)
	l.position = Vector3(0, 0.7, 0)
	var motes := _motes(holder, color, radius, life)
	motes.position = Vector3.ZERO
	holder.scale = Vector3(0.05, 1, 0.05)
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "rotation:y", TAU * 0.75, life)
	tw.tween_property(l, "light_energy", 2.6, life * 0.8)
	tw.chain().tween_property(m, "albedo_color:a", 0.0, 0.35)
	tw.parallel().tween_property(l, "light_energy", 0.0, 0.35)
	tw.chain().tween_callback(holder.queue_free)
	return holder


## Small squares of light drifting up inside a radius for `life` seconds.
static func _motes(parent: Node3D, color: Color, radius: float, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(PS * 2.0, PS * 2.0)
	var m := _glow_mat(null, color, true)
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	p.amount = 26
	p.lifetime = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius * 0.85
	p.emission_ring_inner_radius = radius * 0.3
	p.emission_ring_height = 0.0
	p.direction = Vector3.UP
	p.spread = 6.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.2
	var g := Gradient.new()
	g.set_color(0, Color(color.r, color.g, color.b, 1.0))
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = g
	parent.add_child(p)
	p.emitting = true
	var t := p.get_tree().create_timer(maxf(0.1, life - 0.3))
	t.timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.emitting = false)
	return p


## The Essence star as a billboard with its own small light.
static func star(parent: Node, at: Vector3, scale := 1.0) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = star_texture()
	s.pixel_size = PS * scale
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.shaded = false
	s.no_depth_test = true
	s.render_priority = 8
	s.modulate = Color(1.4, 1.4, 1.4)
	parent.add_child(s)
	s.global_position = at
	var l := _light(s, ESSENCE, 1.4, 3.0)
	l.shadow_enabled = false
	return s


## Where the hero's open hand is (a little in front, at chest height).
static func hand_of(hero: HD2DHero) -> Vector3:
	var d := dir_vec(hero.facing)
	return hero.global_position + Vector3(d.x * 0.35, 1.05, d.y * 0.35 + 0.05)


## A facing name (s, se, e ... ) as a flat unit vector (x, z), z down the screen.
static func dir_vec(f: String) -> Vector2:
	var names := ["e", "se", "s", "sw", "w", "nw", "n", "ne"]
	var i := names.find(f)
	if i < 0:
		return Vector2(0, 1)
	var a := deg_to_rad(i * 45.0)
	return Vector2(cos(a), sin(a))


## Light Contract, after the roll: the Essence rises out of the Popple. ok: it spirals into the hero's hand and a ring
## of light opens there. not ok: it wobbles and fizzles into falling motes. Calls `done` at the end (about 1.6 s).
static func essence(parent: Node, from: Vector3, hero: HD2DHero, ok: bool, done: Callable) -> void:
	var s := star(parent, from + Vector3(0, 0.6, 0), 1.0)
	var tw := s.create_tween()
	tw.tween_property(s, "global_position", from + Vector3(0, 1.6, 0), 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	if ok:
		var start := from + Vector3(0, 1.6, 0)
		tw.tween_method(func(k: float) -> void:
			var hand := hand_of(hero)
			var base := start.lerp(hand, k * k)
			var r := (1.0 - k) * 0.8
			var a := k * TAU * 1.5
			s.global_position = base + Vector3(cos(a) * r, sin(a * 0.5) * r * 0.3, sin(a) * r)
			s.rotation.z = a, 0.0, 1.0, 0.85)
		tw.tween_callback(func() -> void:
			var hand := hand_of(hero)
			burst(parent, hand, GOLD)
			HD2DFx.puff(parent, hand, Color(0.8, 0.95, 1.0, 0.95), 18, 0.08))
		tw.tween_property(s, "scale", Vector3.ONE * 0.01, 0.15)
	else:
		var top := from + Vector3(0, 1.6, 0)
		tw.tween_method(func(k: float) -> void:
			s.global_position = top + Vector3(sin(k * 40.0) * 0.12 * k, -k * 0.2, 0)
			s.modulate = Color(1.4, 1.4, 1.4).lerp(Color(0.6, 0.65, 0.8, 0.8), k), 0.0, 1.0, 0.55)
		tw.tween_callback(func() -> void:
			_fizzle(parent, s.global_position))
		tw.tween_property(s, "modulate:a", 0.0, 0.2)
	tw.tween_callback(s.queue_free)
	tw.tween_callback(done)


static func _fizzle(parent: Node, at: Vector3) -> void:
	var p := HD2DFx.puff(parent, at, Color(0.7, 0.78, 0.95, 0.9), 16, 0.07)
	p.direction = Vector3.DOWN
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.0
	p.gravity = Vector3(0, -3, 0)
	p.lifetime = 0.8


## A ring of light opening outward, facing the camera, with a bright flash of real light.
static func burst(parent: Node, at: Vector3, color := GOLD, size := 1.6) -> void:
	var s := Sprite3D.new()
	s.texture = ring_texture()
	s.pixel_size = PS * 0.5
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.shaded = false
	s.no_depth_test = true
	s.render_priority = 9
	s.modulate = color * 1.6
	parent.add_child(s)
	s.global_position = at
	var l := _light(s, color, 4.0, 5.0)
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "pixel_size", PS * size * 2.0, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(s, "modulate:a", 0.0, 0.45)
	tw.tween_property(l, "light_energy", 0.0, 0.5)
	tw.chain().tween_callback(s.queue_free)


## A pillar of light from above onto `at` (a summon): a column that narrows away, a small glyph circle under it,
## and a strong light on the ground. About 1 s.
static func pillar(parent: Node, at: Vector3, color := ESSENCE, height := 7.0) -> void:
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = at
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.18
	c.bottom_radius = 0.5
	c.height = height
	c.radial_segments = 12
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	var m := _glow_mat(null, Color(color.r, color.g, color.b, 0.55))
	c.material = m
	mi.mesh = c
	mi.position.y = height / 2.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	var l := _light(holder, color, 0.0, 4.5)
	l.position.y = 1.0
	glyph_circle(parent, at, 0.8, color, 0.9)
	mi.scale = Vector3(0.05, 1, 0.05)
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.18).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "light_energy", 3.4, 0.18)
	tw.chain().tween_interval(0.35)
	tw.chain().tween_property(mi, "scale", Vector3(0.02, 1, 0.02), 0.4).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.4)
	tw.parallel().tween_property(l, "light_energy", 0.0, 0.45)
	tw.chain().tween_callback(holder.queue_free)


## A sprite fades in from light: starts flat and white-hot, grows to full height as the glow drops.
static func materialize(sprite: PixelSprite3D, delay := 0.2) -> void:
	sprite.scale = Vector3(1.0, 0.01, 1.0)
	sprite.mat.set_shader_parameter(&"self_light", 3.0)
	var tw := sprite.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(sprite, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite.mat, "shader_parameter/self_light", 0.0, 0.35)


## A sprite goes back to light: glows white, shrinks to a point, and a line of motes flies to `to`.
static func dematerialize(parent: Node, sprite: PixelSprite3D, to_fn: Callable, done: Callable) -> void:
	sprite.mat.set_shader_parameter(&"self_light", 0.0)
	var tw := sprite.create_tween()
	tw.tween_property(sprite.mat, "shader_parameter/self_light", 3.0, 0.15)
	tw.tween_property(sprite, "scale", Vector3(0.01, 1.4, 1.0), 0.18).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		var from := sprite.global_position + Vector3(0, 0.5, 0)
		var s := star(parent, from, 0.6)
		var t2 := s.create_tween()
		t2.tween_method(func(k: float) -> void:
			var to: Vector3 = to_fn.call()
			s.global_position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 0.8, 0), 0.0, 1.0, 0.4)
		t2.tween_callback(func() -> void:
			HD2DFx.puff(parent, s.global_position, Color(0.8, 0.95, 1.0, 0.9), 8, 0.06))
		t2.tween_callback(s.queue_free)
		t2.tween_callback(done))
