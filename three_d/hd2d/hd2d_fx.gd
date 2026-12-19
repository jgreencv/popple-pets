class_name HD2DFx
extends RefCounted
## HD-2D small effects in the 3D world: puffs, floating numbers and words, emote bubbles. All of them use the
## game's own pixel font at the 480x270 grid size and free themselves.

const FONT_PATH := "res://assets/fonts/ui.fnt"
const PS := 1.0 / 16.0

static var _font: Font


static func font() -> Font:
	if _font == null:
		_font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else ThemeDB.fallback_font
	return _font


## A pixel word or number floating in the world. `rise` units up over `life` seconds, then gone.
static func text(parent: Node, at: Vector3, s: String, color: Color, scale := 1.0, rise := 0.9, life := 0.8) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font = font()
	l.font_size = 9
	l.pixel_size = PS * scale
	l.modulate = color
	l.outline_modulate = Color(0.08, 0.05, 0.1, 1)
	l.outline_size = 3
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.no_depth_test = true
	l.render_priority = 10
	l.shaded = false
	parent.add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", at + Vector3(0, rise, 0), life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(l, "modulate:a", 0.0, life * 0.4).set_delay(life * 0.6)
	tw.chain().tween_callback(l.queue_free)
	return l


## A bubble over someone's head ("!", "?", "<3", "~"), held for `life` seconds.
static func emote(who: Node3D, s: String, color := Color(1, 1, 1), height := 1.4, life := 1.2) -> Label3D:
	var l := text(who, who.global_position + Vector3(0, height, 0), s, color, 1.2, 0.15, life)
	return l


## A small burst of pixel squares (a Popple poofing away, a blink, a landed hit).
static func puff(parent: Node, at: Vector3, color := Color(1, 1, 1, 0.9), amount := 14, size := 0.12) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	p.mesh = q
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 0.5
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.2
	p.gravity = Vector3(0, -5, 0)
	p.color = color
	var g := Gradient.new()
	g.set_color(0, color)
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = g
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## A slash arc of light in front of someone: a short-lived flat crescent of quads, for strikes.
static func arc(parent: Node, at: Vector3, dir: Vector3, color: Color, radius := 1.0) -> void:
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = at
	var yaw := atan2(dir.x, dir.z)
	for i in 7:
		var a := yaw + deg_to_rad(-60.0 + i * 20.0)
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.22, 0.22)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_color = color
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.material = m
		q.mesh = qm
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(q)
		q.position = Vector3(sin(a), 0.0, cos(a)) * radius
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE * 1.25, 0.18)
	tw.tween_callback(holder.queue_free)
