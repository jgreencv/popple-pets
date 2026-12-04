class_name SkillFX
extends Node2D
## Lit-pixel skill effects drawn in code: crescents, rings, bursts, ink chains, mist, banners.
## Bright cores on a few hard-edged bands (no blur), additive glow where it reads as light.
## Spawn with SkillFX.spawn(parent, kind, pos, {opts}); it frees itself.

var kind := "ring"
var t := 0.0
var life := 0.4
var color := Color("ffd27a")
var dir := Vector2.RIGHT
var r0 := 6.0
var r1 := 30.0
var to := Vector2.ZERO  ## second point (ink chain), local
var follow: Node2D  ## optional: stick to a node (guard ring)
var _seed := 0


static func spawn(parent: Node, p_kind: String, pos: Vector2, opts: Dictionary = {}) -> SkillFX:
	var f := SkillFX.new()
	f.kind = p_kind
	f.position = pos
	f.life = float(opts.get("life", 0.4))
	f.color = opts.get("color", f.color)
	f.dir = (opts.get("dir", Vector2.RIGHT) as Vector2).normalized()
	f.r0 = float(opts.get("r0", 6.0))
	f.r1 = float(opts.get("r1", 30.0))
	f.to = opts.get("to", Vector2.ZERO)
	f.follow = opts.get("follow", null)
	f.z_index = int(opts.get("z", 25))
	f._seed = randi()
	if bool(opts.get("add", true)):
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		f.material = m
	var host: Node = FX.overlay if is_instance_valid(FX.overlay) else parent
	host.add_child(f)
	return f


func _process(delta: float) -> void:
	t += delta
	if is_instance_valid(follow):
		global_position = follow.global_position
	if t >= life:
		queue_free()
		return
	queue_redraw()


func _band(c: Color, a: float) -> Color:
	return Color(c, clampf(a, 0.0, 1.0))


func _draw() -> void:
	var u := t / life
	var fade := 1.0 - u
	match kind:
		"crescent":
			# a sword arc sweeping across the facing direction
			var ang := dir.angle()
			var sweep := lerpf(-1.4, 1.1, minf(1.0, u * 2.2))
			var r := lerpf(r0, r1, minf(1.0, u * 1.6))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.78))
			for k in 3:
				var w: float = [5.0, 3.0, 1.0][k]
				var c: Color = [_band(color, 0.35 * fade), _band(color.lightened(0.3), 0.8 * fade), _band(Color.WHITE, fade)][k]
				draw_arc(Vector2.ZERO, r - k, ang - 1.4, ang + sweep, 14, c, w)
		"ring":
			var rr := lerpf(r0, r1, ease(u, 0.4))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, rr, 0, TAU, 32, _band(color, 0.35 * fade), 5.0)
			draw_arc(Vector2.ZERO, rr, 0, TAU, 32, _band(color.lightened(0.4), 0.9 * fade), 2.0)
			draw_arc(Vector2.ZERO, rr - 3, 0, TAU, 32, _band(Color.WHITE, 0.5 * fade), 1.0)
		"guard":
			# a standing ring of water around the hero, droplets orbiting
			draw_set_transform(Vector2(0, -2), 0.0, Vector2(1.0, 0.5))
			var pulse := 1.0 + 0.08 * sin(t * 30.0)
			draw_arc(Vector2.ZERO, r1 * pulse, 0, TAU, 32, _band(color, 0.4), 4.0)
			draw_arc(Vector2.ZERO, r1 * pulse, 0, TAU, 32, _band(color.lightened(0.5), 0.9), 1.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			for i in 6:
				var a := t * 6.0 + i * TAU / 6.0
				var p := Vector2(cos(a) * r1, sin(a) * r1 * 0.5 - 2.0 - absf(sin(a * 2.0)) * 10.0)
				draw_rect(Rect2(p.round(), Vector2(2, 2)), _band(Color("e6f6ff"), 0.9))
			draw_rect(Rect2(-9, -40, 18, 34), _band(color, 0.12 + 0.06 * sin(t * 20.0)))
		"burst":
			var rr := lerpf(r0, r1, ease(u, 0.3))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.6))
			draw_circle(Vector2.ZERO, rr, _band(color, 0.25 * fade))
			draw_circle(Vector2.ZERO, rr * 0.6, _band(color.lightened(0.3), 0.5 * fade))
			draw_circle(Vector2.ZERO, rr * 0.3 * fade, _band(Color.WHITE, fade))
			var rng := RandomNumberGenerator.new()
			rng.seed = _seed
			for i in 10:
				var a := rng.randf() * TAU
				var p := Vector2(cos(a), sin(a)) * rr * (0.8 + rng.randf() * 0.5)
				draw_rect(Rect2(p.round(), Vector2(2, 2)), _band(Color("fff0b0"), fade))
		"ink_chain":
			# zigzag ink chain to the target, then a binding glyph circle there
			var n := 10
			var prev := Vector2.ZERO
			for i in range(1, n + 1):
				var p := Vector2.ZERO.lerp(to, float(i) / n) + Vector2(0, (4.0 if i % 2 else -4.0) * (1.0 - float(i) / n) * fade)
				draw_line(prev, p, Color("2a1838", 0.9 * fade), 3.0)
				draw_line(prev, p, _band(color, fade), 1.0)
				prev = p
			draw_set_transform(to, t * 2.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, 12.0, 0, TAU, 24, Color("2a1838", 0.8 * fade), 3.0)
			draw_arc(Vector2.ZERO, 12.0, 0, TAU, 24, _band(color, fade), 1.0)
			for i in 6:
				var a := i * TAU / 6.0
				draw_rect(Rect2(Vector2(cos(a), sin(a)) * 12.0 - Vector2(1, 1), Vector2(3, 3)), _band(color.lightened(0.4), fade))
		"root":
			# binding glyphs under a rooted Popple (follows it)
			draw_set_transform(Vector2.ZERO, t * 1.5, Vector2(1.0, 0.5))
			var a0 := minf(1.0, u * 6.0) * minf(1.0, fade * 5.0)
			draw_arc(Vector2.ZERO, r1, 0, TAU, 24, Color("2a1838", 0.7 * a0), 3.0)
			draw_arc(Vector2.ZERO, r1, 0, TAU, 24, _band(color, a0), 1.0)
			for i in 4:
				var a := i * TAU / 4.0
				draw_line(Vector2(cos(a), sin(a)) * (r1 - 4), Vector2(cos(a), sin(a)) * (r1 + 4), _band(color.lightened(0.3), a0), 1.0)
		"mist":
			var rng := RandomNumberGenerator.new()
			rng.seed = _seed
			for i in 7:
				var p := Vector2(rng.randf_range(-10, 10), rng.randf_range(-30, -2)) + Vector2(0, -u * 8.0)
				var rr := (3.0 + rng.randf() * 4.0) * (0.6 + u)
				draw_circle(p, rr, _band(color, 0.45 * fade))
				draw_circle(p, rr * 0.5, _band(Color.WHITE, 0.35 * fade))
		"banner":
			# a gold war banner rising over the hero + a flash
			var rise := minf(1.0, u * 4.0)
			var a2 := minf(1.0, fade * 3.0)
			var base := Vector2(0, -50 - 6 * rise)
			draw_line(Vector2(0, -30), base + Vector2(0, -4), _band(Color("c89a5a"), a2), 1.0)
			var flag := PackedVector2Array([base, base + Vector2(14, 2 + sin(t * 18.0)), base + Vector2(12, 7), base + Vector2(14, 12 + sin(t * 18.0 + 1.0)), base + Vector2(0, 12)])
			draw_colored_polygon(flag, _band(color, a2))
			draw_rect(Rect2(base + Vector2(4, 4), Vector2(4, 4)), _band(Color.WHITE, a2))
		"spark":
			# a lightning bolt from 0 to `to`
			var rng := RandomNumberGenerator.new()
			rng.seed = _seed + int(t * 30.0)
			var prev := Vector2.ZERO
			for i in range(1, 7):
				var p := Vector2.ZERO.lerp(to, i / 6.0) + (Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4)) if i < 6 else Vector2.ZERO)
				draw_line(prev, p, _band(color, 0.5 * fade), 3.0)
				draw_line(prev, p, _band(Color.WHITE, fade), 1.0)
				prev = p
