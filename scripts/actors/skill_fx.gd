class_name SkillFX
extends Node2D
## Lit-pixel skill effects drawn in code: crescents, rings, bursts, ink chains, mist, banners.
## Bright cores on a few hard-edged bands (no blur), additive glow where it reads as light.
## Spawn with SkillFX.spawn(parent, kind, pos, {opts}); it frees itself.
## opts: dir, to (local to pos), life, color, r0, r1, follow (Node2D), count (v06, default 1), z, add.
## v06 kinds (class and race effects): javelin spear_thrust knife light_spear propel shogun_draw bond_stack
## bow_release hearth_ring heron_mark slipstream stone_brace rekindle. An unknown kind draws nothing and still
## frees itself after `life`.

## Colour used by a v06 kind when the caller gives none.
const V06_COLORS := {"javelin": "e8d8b0", "spear_thrust": "dfe8ff", "knife": "e6f0ff", "light_spear": "ffe9a0",
	"propel": "fff0b8", "shogun_draw": "ffffff", "bond_stack": "8fe86a", "bow_release": "f4e0b6",
	"hearth_ring": "ffb060", "heron_mark": "a8c4ff", "slipstream": "7fe0d0", "stone_brace": "c8c0a0",
	"rekindle": "ffc878"}

var kind := "ring"
var t := 0.0
var life := 0.4
var color := Color("ffd27a")
var dir := Vector2.RIGHT
var r0 := 6.0
var r1 := 30.0
var to := Vector2.ZERO  ## second point (ink chain), local
var follow: Node2D  ## optional: stick to a node (guard ring)
var count := 1  ## v06: how many (light spears, Bond Stack pips)
var _seed := 0


static func spawn(parent: Node, p_kind: String, pos: Vector2, opts: Dictionary = {}) -> SkillFX:
	var f := SkillFX.new()
	f.kind = p_kind
	f.position = pos
	f.life = float(opts.get("life", 0.4))
	f.color = opts.get("color", Color(String(V06_COLORS[p_kind])) if V06_COLORS.has(p_kind) else f.color)
	f.count = maxi(1, int(opts.get("count", 1)))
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
		_:
			_draw_v06(u, fade)


func _px(p: Vector2, c: Color, s: float = 2.0) -> void:
	draw_rect(Rect2(p.round(), Vector2(s, s)), c)


## A banded streak from a to b: wide soft band, lighter band, white core (the house style, no blur).
func _streak(a: Vector2, b: Vector2, c: Color, alpha: float, w: float = 5.0) -> void:
	draw_line(a, b, _band(c, 0.35 * alpha), w)
	draw_line(a, b, _band(c.lightened(0.35), 0.8 * alpha), maxf(1.0, w - 2.0))
	draw_line(a, b, _band(Color.WHITE, alpha), 1.0)


func _target() -> Vector2:
	return to if to != Vector2.ZERO else dir * r1


## v06 class and race effects. Unknown kinds fall through and draw nothing.
func _draw_v06(u: float, fade: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var perp := Vector2(-dir.y, dir.x)
	match kind:
		"javelin":
			# a thrown shaft with a bright tip flying to `to`, a thin wake behind it
			var tgt := _target()
			var d := tgt.normalized()
			var p := tgt * minf(1.0, u * 1.35)
			var a := minf(1.0, fade * 4.0)
			draw_line(p - d * 26.0, p - d * 12.0, _band(color, 0.25 * a), 3.0)
			draw_line(p - d * 14.0, p, _band(Color("c89a5a"), a), 2.0)
			draw_line(p - d * 14.0, p, _band(color, 0.8 * a), 1.0)
			draw_colored_polygon(PackedVector2Array([p + d * 6.0, p + Vector2(-d.y, d.x) * 2.5, p - Vector2(-d.y, d.x) * 2.5]), _band(Color.WHITE, a))
			if u * 1.35 >= 1.0:
				for i in 5:
					var ang := rng.randf() * TAU
					_px(tgt + Vector2(cos(ang), sin(ang) * 0.6) * (4.0 + 22.0 * (u * 1.35 - 1.0) * 3.0), _band(color, a))
		"spear_thrust":
			# a long narrow lunge: the streak snaps out to r1, a diamond tip, then thins away
			var ln := lerpf(r0, r1, minf(1.0, u * 3.5))
			var tip := dir * ln
			_streak(dir * (ln * 0.25 * u), tip, color, fade, 5.0)
			draw_colored_polygon(PackedVector2Array([tip + dir * 8.0, tip + perp * 3.5, tip - dir * 3.0, tip - perp * 3.5]), _band(Color.WHITE, fade))
			for i in 4:
				var q := dir * (ln * (0.3 + 0.2 * i)) + perp * (3.0 if i % 2 == 0 else -3.0) * (1.0 + u * 2.0)
				_px(q, _band(color.lightened(0.4), fade), 1.0)
		"knife":
			# a small blade spinning to `to`
			var tgt := _target()
			var p := tgt * minf(1.0, u * 1.5)
			var a := minf(1.0, fade * 4.0)
			var sp := Vector2.RIGHT.rotated(t * 42.0)
			draw_line(p - tgt.normalized() * 10.0, p, _band(color, 0.3 * a), 2.0)
			draw_line(p - sp * 5.0, p + sp * 5.0, _band(color, a), 2.0)
			draw_line(p - sp * 5.0, p + sp * 5.0, _band(Color.WHITE, a), 1.0)
			draw_line(p - sp.orthogonal() * 2.0, p + sp.orthogonal() * 2.0, _band(Color("ff8a6a"), a), 1.0)
			if u * 1.5 >= 1.0:
				draw_arc(tgt, 3.0 + 10.0 * (u * 1.5 - 1.0) * 2.0, 0, TAU, 12, _band(color, a), 1.0)
		"light_spear":
			# half-solid gold-white spears with trailing motes: 1 = a throw, 2 = the twin, 3+ = a fan (volley)
			var tgt := _target()
			var base_ang := tgt.angle()
			var ln := tgt.length()
			for i in count:
				var off := float(i) - float(count - 1) * 0.5
				var ang := base_ang + (off * 0.22 if count > 2 else 0.0)
				var d := Vector2.RIGHT.rotated(ang)
				var side := Vector2(-d.y, d.x) * (off * 9.0 if count == 2 else 0.0)
				var head := side + d * ln * minf(1.0, u * 1.6)
				var tail := head - d * minf(30.0, ln * 0.7)
				var a := minf(1.0, fade * 3.0)
				draw_line(tail, head, _band(color, 0.3 * a), 5.0)
				# dashed shaft = half-solid
				var seg := (head - tail) / 5.0
				for k in 5:
					if k % 2 == 0 or k == 4:
						draw_line(tail + seg * k, tail + seg * (k + 1), _band(color.lightened(0.5), a), 2.0)
				draw_colored_polygon(PackedVector2Array([head + d * 9.0, head + Vector2(-d.y, d.x) * 3.0, head - Vector2(-d.y, d.x) * 3.0]), _band(Color.WHITE, a))
				for k in 4:
					var m := tail - d * (4.0 + 7.0 * k) + Vector2(-d.y, d.x) * rng.randf_range(-3.0, 3.0)
					_px(m, _band(color.lightened(0.3), a * (1.0 - 0.22 * k)), 1.0 if k > 1 else 2.0)
		"propel":
			# a cone of particles pushed forward, two short edge lines to show the cone
			var reach := lerpf(r0, r1, ease(u, 0.35))
			for sgn in [-1.0, 1.0]:
				var e := dir.rotated(0.5 * sgn)
				draw_line(e * (reach * 0.35), e * reach, _band(color, 0.35 * fade), 2.0)
			draw_arc(Vector2.ZERO, reach, dir.angle() - 0.5, dir.angle() + 0.5, 10, _band(color.lightened(0.4), 0.8 * fade), 2.0)
			draw_arc(Vector2.ZERO, reach * 0.7, dir.angle() - 0.4, dir.angle() + 0.4, 8, _band(color, 0.4 * fade), 1.0)
			for i in 16:
				var ang := dir.angle() + rng.randf_range(-0.48, 0.48)
				var q := Vector2.RIGHT.rotated(ang) * reach * rng.randf_range(0.25, 1.0)
				_px(q, _band(Color.WHITE if i % 3 == 0 else color.lightened(0.3), fade), 2.0 if i % 2 == 0 else 1.0)
		"shogun_draw":
			# one thin white line, then it splits into a red and a blue edge while petals fall
			var tgt := _target()
			var d := tgt.normalized()
			var n := Vector2(-d.y, d.x)
			var cut := 0.3
			if u < cut:
				var k := u / cut
				draw_line(tgt * maxf(0.0, k * 1.6 - 0.6), tgt * minf(1.0, k * 1.6), _band(Color.WHITE, 1.0), 1.0)
			else:
				var k := (u - cut) / (1.0 - cut)
				var gap := 1.0 + 7.0 * ease(k, 0.4)
				draw_line(n * gap, tgt + n * gap, _band(Color("ff4a3a"), 1.0 - k), 2.0)
				draw_line(-n * gap, tgt - n * gap, _band(Color("4a8cff"), 1.0 - k), 2.0)
				draw_line(Vector2.ZERO, tgt, _band(Color.WHITE, (1.0 - k) * (1.0 - k)), 3.0 * (1.0 - k) + 1.0)
				for i in 9:
					var q := tgt * rng.randf() + Vector2(rng.randf_range(-5, 5) + sin(k * 6.0 + i) * 3.0, k * rng.randf_range(10.0, 26.0))
					_px(q, _band(Color("ffc0d0") if i % 2 == 0 else Color.WHITE, 1.0 - k), 2.0)
		"bond_stack":
			# a ring on a Popple with one pip per stack (count)
			var a := minf(1.0, u * 8.0) * minf(1.0, fade * 4.0)
			var rr := r1 * (1.0 + 0.3 * maxf(0.0, 1.0 - u * 6.0))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, rr, 0, TAU, 28, _band(color, 0.4 * a), 4.0)
			draw_arc(Vector2.ZERO, rr, 0, TAU, 28, _band(color.lightened(0.5), 0.9 * a), 1.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			for i in count:
				var ang := t * 3.0 + i * TAU / float(count)
				var q := Vector2(cos(ang) * rr, sin(ang) * rr * 0.5 - 2.0)
				draw_rect(Rect2((q - Vector2(2, 2)).round(), Vector2(4, 4)), _band(color, 0.6 * a))
				_px(q - Vector2(1, 1), _band(Color.WHITE, a))
				_px(Vector2(q.x, q.y - 6.0 - 10.0 * u), _band(color.lightened(0.4), a * fade), 1.0)
		"bow_release":
			# the string snaps, an arrow streak leaves along dir
			var a := minf(1.0, fade * 3.0)
			var flex := 6.0 * maxf(0.0, 1.0 - u * 5.0)
			draw_arc(-dir * (6.0 - flex), 11.0, dir.angle() - 1.1, dir.angle() + 1.1, 10, _band(Color("c89a5a"), a), 2.0)
			var top := -dir * 1.0 + perp * 10.0
			var bot := -dir * 1.0 - perp * 10.0
			draw_line(top, -dir * flex, _band(color, a), 1.0)
			draw_line(bot, -dir * flex, _band(color, a), 1.0)
			var head := dir * lerpf(4.0, maxf(r1, 60.0), minf(1.0, u * 2.2))
			_streak(head - dir * 16.0, head, color, a, 3.0)
			draw_colored_polygon(PackedVector2Array([head + dir * 5.0, head + perp * 2.0, head - perp * 2.0]), _band(Color.WHITE, a))
		"hearth_ring":
			# Hunfolk Hearth Call: a warm double ring and embers rising from it
			var rr := lerpf(r0, r1, ease(u, 0.35))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, rr, 0, TAU, 36, _band(color, 0.4 * fade), 6.0)
			draw_arc(Vector2.ZERO, rr, 0, TAU, 36, _band(color.lightened(0.45), fade), 2.0)
			draw_arc(Vector2.ZERO, rr * 0.6, 0, TAU, 28, _band(Color("ffe6b0"), 0.6 * fade), 1.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			for i in 12:
				var ang := i * TAU / 12.0 + rng.randf() * 0.3
				var q := Vector2(cos(ang) * rr, sin(ang) * rr * 0.5 - u * rng.randf_range(8.0, 26.0))
				_px(q, _band(Color("fff0c0") if i % 2 == 0 else color, fade), 2.0)
			# a small flame at the centre
			draw_colored_polygon(PackedVector2Array([Vector2(-4, -2), Vector2(0, -12 - 3 * sin(t * 20.0)), Vector2(4, -2)]), _band(color, 0.7 * fade))
			draw_colored_polygon(PackedVector2Array([Vector2(-2, -2), Vector2(0, -7), Vector2(2, -2)]), _band(Color.WHITE, fade))
		"heron_mark":
			# Sagiri Still Watch: a marker that hangs over the target (use follow) with a slow closing bracket
			var a := minf(1.0, u * 10.0) * minf(1.0, fade * 6.0)
			var hang := Vector2(0, -30.0 + sin(t * 4.0) * 1.5)
			var open := 9.0 + 8.0 * maxf(0.0, 1.0 - u * 8.0)
			for sgn in [-1.0, 1.0]:
				draw_line(hang + Vector2(sgn * open, -5), hang + Vector2(sgn * (open - 4.0), -5), _band(color, a), 1.0)
				draw_line(hang + Vector2(sgn * open, -5), hang + Vector2(sgn * open, 5), _band(color.lightened(0.4), a), 1.0)
				draw_line(hang + Vector2(sgn * open, 5), hang + Vector2(sgn * (open - 4.0), 5), _band(color, a), 1.0)
			# the eye: a slim diamond with a dark-less bright core
			draw_colored_polygon(PackedVector2Array([hang + Vector2(-6, 0), hang + Vector2(0, -3), hang + Vector2(6, 0), hang + Vector2(0, 3)]), _band(color, 0.6 * a))
			_px(hang - Vector2(1, 1), _band(Color.WHITE, a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, 11.0, t * 2.0, t * 2.0 + 4.2, 16, _band(color, 0.7 * a), 1.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"slipstream":
			# Rillkin Slipstream: three wavy water lines trailing behind the dash, droplets off the sides
			var ln := lerpf(r0, r1, minf(1.0, u * 3.0))
			for row in 3:
				var o := perp * (float(row) - 1.0) * 5.0
				var prev := o
				for k in range(1, 9):
					var q := o - dir * (ln * k / 8.0) + perp * sin(k * 1.3 + t * 18.0 + row) * 2.0
					draw_line(prev, q, _band(color, (0.5 if row != 1 else 0.9) * fade * (1.0 - k / 9.0)), 3.0 if row == 1 else 2.0)
					if row == 1:
						draw_line(prev, q, _band(Color.WHITE, fade * (1.0 - k / 9.0)), 1.0)
					prev = q
			for i in 8:
				var q := -dir * ln * rng.randf() + perp * rng.randf_range(-10.0, 10.0) + Vector2(0, -u * 8.0)
				_px(q, _band(Color("e6fff8"), fade), 1.0 if i % 2 == 0 else 2.0)
		"stone_brace":
			# Iwabe Stone Root: six stone plates standing round the hero (use follow), a flash as they lock
			var a := minf(1.0, u * 10.0) * minf(1.0, fade * 6.0)
			var lock := maxf(0.0, 1.0 - u * 8.0)
			var rr := r1 + 10.0 * lock
			for i in 6:
				var ang := i * TAU / 6.0 + 0.3
				var c := Vector2(cos(ang) * rr, sin(ang) * rr * 0.5)
				var front := sin(ang) > 0.0
				var h := 12.0 if front else 9.0
				draw_rect(Rect2((c + Vector2(-4, -h)).round(), Vector2(8, h)), _band(color.darkened(0.35), (0.75 if front else 0.45) * a))
				draw_rect(Rect2((c + Vector2(-4, -h)).round(), Vector2(8, 2)), _band(color.lightened(0.3), a))
				draw_rect(Rect2((c + Vector2(-4, -h)).round(), Vector2(2, h)), _band(color, 0.8 * a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, rr, 0, TAU, 28, _band(color, 0.3 * a + 0.5 * lock), 2.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"rekindle":
			# Yomayu Rekindle: warm motes rising off a Popple, a small lamp flame at its feet
			var a := minf(1.0, fade * 3.0)
			for i in 10:
				var ph := fmod(u * 1.6 + rng.randf(), 1.0)
				var q := Vector2(rng.randf_range(-9.0, 9.0) + sin(t * 5.0 + i) * 2.0, -2.0 - ph * 30.0)
				_px(q, _band(Color("fff4d0") if i % 3 == 0 else color, a * (1.0 - ph)), 2.0 if i % 2 == 0 else 1.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, lerpf(r0, r1 * 0.5, ease(u, 0.4)), 0, TAU, 20, _band(color, 0.6 * a), 2.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_colored_polygon(PackedVector2Array([Vector2(-3, -1), Vector2(0, -9 - 2 * sin(t * 22.0)), Vector2(3, -1)]), _band(Color("d0b8ff"), 0.8 * a))
			draw_colored_polygon(PackedVector2Array([Vector2(-1, -1), Vector2(0, -5), Vector2(1, -1)]), _band(Color.WHITE, a))
