class_name HD2DFx
extends RefCounted
## HD-2D small effects in the 3D world: puffs, floating numbers and words, emote bubbles. All of them free themselves.
## Floating numbers and words use the premium UI type (HD2DUI): the outlined DotGothic16 fonts drawn at their full
## 2x detail, so they match the battle HUD. Numbers ("51", "+18", "12!") use the bold cut, words the regular one.

const PS := 1.0 / 16.0
const DETAIL := 18  ## the fonts' native glyph size; drawn at half the pixel size, so the world size is unchanged

static var _number_re: RegEx
static var grow := 1.0  ## the battle board's scale while a turn-based fight is open, so effects keep their size on it


## The fine outlined UI font (the bold cut for numbers).
static func font(is_bold := false) -> Font:
	return HD2DUI.bold(true) if is_bold else HD2DUI.font(true)


## True for a bare number like "51", "+18", "-7" or "12!" (drawn in the bold cut).
static func is_number(s: String) -> bool:
	if _number_re == null:
		_number_re = RegEx.create_from_string("^[+\\-]?\\d+!?$")
	return _number_re.search(s.strip_edges()) != null


## A pixel word or number floating in the world. `rise` units up over `life` seconds, then gone.
static func text(parent: Node, at: Vector3, s: String, color: Color, scale := 1.0, rise := 0.9, life := 0.8) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font = font(is_number(s))
	l.font_size = DETAIL
	l.pixel_size = PS * 0.5 * scale * grow  # 18 px glyphs at half size = the old 9 px footprint, with full detail
	l.modulate = color
	l.outline_modulate = HD2DUI.INK  # the HUD's ink, a touch wider than the font's own ring so it reads over the world
	l.outline_size = 2
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.no_depth_test = true
	l.render_priority = 10
	l.shaded = false
	parent.add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", at + Vector3(0, rise * grow, 0), life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(l, "modulate:a", 0.0, life * 0.4).set_delay(life * 0.6)
	tw.chain().tween_callback(l.queue_free)
	return l


## A speech bubble over someone's head ("!", "?", "<3", "z", "~"): a small navy bubble with a gold rim and the glyph
## in `color` (HD2DUI.bubble), drawn at twice the sprite pixel density. It pops in (scale overshoot), floats up a
## touch, holds for `life` seconds and fades. Anything without a glyph falls back to floating pixel text.
static func emote(who: Node3D, s: String, color := Color(1, 1, 1), height := 1.4, life := 1.2) -> Node3D:
	if not HD2DUI.has_glyph(s):
		return text(who, who.global_position + Vector3(0, height, 0), s, color, 1.2, 0.15, life)
	var holder := Node3D.new()
	holder.name = "Emote"
	var sp := Sprite3D.new()
	sp.texture = HD2DUI.bubble(s, color)
	sp.pixel_size = PS * 0.5 * grow
	sp.offset = Vector2(0, sp.texture.get_height() / 2.0)  # grow from the tail, which points at the head
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.no_depth_test = true
	sp.render_priority = 10
	sp.shaded = false
	sp.double_sided = true
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	holder.add_child(sp)
	who.add_child(holder)
	var at := Vector3(0, height - 0.1, 0)  # local, so the bubble stays with whoever it belongs to
	holder.position = at
	holder.scale = Vector3.ONE * 0.2
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE * 1.15, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(holder, "position", at + Vector3(0, 0.12, 0), 0.18).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector3.ONE, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(maxf(life - 0.45, 0.1))
	tw.tween_property(sp, "modulate:a", 0.0, 0.25)
	tw.parallel().tween_property(holder, "position", at + Vector3(0, 0.3, 0), 0.25)
	tw.tween_callback(holder.queue_free)
	return holder


## A small burst of pixel squares (a Popple poofing away, a blink, a landed hit).
static func puff(parent: Node, at: Vector3, color := Color(1, 1, 1, 0.9), amount := 14, size := 0.12) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size) * grow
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
	p.initial_velocity_min = 1.5 * grow
	p.initial_velocity_max = 3.2 * grow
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
		qm.size = Vector2(0.22, 0.22) * grow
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
