class_name FX
extends RefCounted
## Small runtime effects: damage numbers, dust puffs, hit sparks, defeat poof, afterimages.
## All drawn with plain nodes (no new image assets).

const INK := Color("1a1220")

## When set (the world does this), numbers and sparks go on this unlit layer so the dusk
## CanvasModulate doesn't darken them. It is a CanvasLayer with follow_viewport_enabled.
static var overlay: Node


static func _host(parent: Node) -> Node:
	return overlay if is_instance_valid(overlay) else parent


static func damage_number(parent: Node, pos: Vector2, amount: int, color: Color, crit: bool = false) -> void:
	var l := Label.new()
	l.text = ("%d!" % amount) if crit else str(amount)
	l.add_theme_font_size_override("font_size", 10 if crit else 8)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 3)
	l.z_index = 50
	l.position = pos + Vector2(-8, -8)
	l.size = Vector2(16, 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# v0.6 live-combat: the wide camera zooms out; keep numbers the same size on screen
	var k := inv_zoom(parent)
	l.pivot_offset = l.size / 2.0
	l.scale = Vector2(k, k)
	_host(parent).add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 14.0 * k, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(l, "modulate:a", 0.0, 0.25).set_delay(0.45)
	tw.chain().tween_callback(l.queue_free)


## v0.6 live-combat: 1 / the current camera zoom (world labels and HP bars scale by it to keep their screen size).
static func inv_zoom(n: Node) -> float:
	if n == null or not n.is_inside_tree():
		return 1.0
	var c := n.get_viewport().get_camera_2d()
	return 1.0 / c.zoom.x if c and c.zoom.x > 0.01 else 1.0


static func _burst(parent: Node, pos: Vector2, colors: Array, amount: int, speed: float, life: float, gravity: float, size: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 1.0
	p.spread = 180.0
	p.direction = Vector2.UP
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector2(0, gravity)
	p.scale_amount_min = size
	p.scale_amount_max = size * 2.0
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	p.color_initial_ramp = g
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = fade
	p.z_index = 20
	_host(parent).add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


static func hit_sparks(parent: Node, pos: Vector2, kind: String) -> void:
	var cols: Array = {
		"slash": [Color("fff3c8"), Color("ffd27a")], "orb": [Color("ffe9a0"), Color("ffc040")],
		"fire": [Color("ffd060"), Color("ff7a2a"), Color("ff4a1a")], "water": [Color("e6f6ff"), Color("9ad4f4"), Color("5aa8e0")],
	}.get(kind, [Color.WHITE])
	VFX.hitspark(parent, pos)  # v5 sprite spark, plus a few element-coloured particles
	_burst(parent, pos, cols, 8, 80.0, 0.4, 160.0 if kind == "water" else 60.0, 1.0)


static func dust_puff(parent: Node, pos: Vector2) -> void:
	VFX.dust(parent, pos)  # v5 vfx-common dust


static func poof(parent: Node, pos: Vector2) -> void:
	_burst(parent, pos, [Color("fbfaff"), Color("cfc4e6"), Color("ffe9a0")], 22, 60.0, 0.6, -20.0, 2.0)


## A fading copy of an AnimatedSprite2D's current frame (dodge afterimage).
static func afterimage(parent: Node, sprite: AnimatedSprite2D, world_pos: Vector2) -> void:
	var tex := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.offset = sprite.offset
	s.flip_h = sprite.flip_h
	s.scale = sprite.scale  # v5 heroes draw at 0.5 (native pixels)
	s.position = world_pos
	s.modulate = Color(0.75, 0.85, 1.0, 0.55)
	s.z_index = -1
	parent.add_child(s)
	var tw := s.create_tween()
	tw.tween_property(s, "modulate:a", 0.0, 0.25)
	tw.tween_callback(s.queue_free)

## A faint warm light so small characters stay readable at dusk (style bible 6, readability floor).
static func carry_light(parent: Node2D, scale: float, energy: float, y: float) -> PointLight2D:
	var l := PointLight2D.new()
	l.texture = load("res://assets/tiles/lantern_glow.tres")
	l.texture_scale = scale
	l.energy = energy
	l.color = Color("ffd9a8")
	l.position = Vector2(0, y)
	parent.add_child(l)
	return l
