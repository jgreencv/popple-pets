class_name SkillShapes
extends RefCounted
## v0.6 skill shape math for the new field skill kinds (scripts/actors/skill_kinds_v06.gd): line hits, fans,
## cones, pierce falloff. Pure functions on vectors and numbers, unit tested. Vectors are in "ground space"
## (the caller undoes the 3/4 foreshortening before asking).


## Sample points from `from` along `dir`, one every `step`, never past `length` (the end point is included).
static func line_points(from: Vector2, dir: Vector2, length: float, step: float = 12.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var d := dir.normalized()
	if d == Vector2.ZERO or length <= 0.0 or step <= 0.0:
		return out
	var s := step
	while s < length:
		out.append(from + d * s)
		s += step
	out.append(from + d * length)
	return out


## Distance of offset `v` along `dir` (negative = behind).
static func along(v: Vector2, dir: Vector2) -> float:
	return v.dot(dir.normalized())


## Is offset `v` inside a line of `length` and half width `half_w` that starts at the origin and runs along `dir`?
static func in_line(v: Vector2, dir: Vector2, length: float, half_w: float) -> bool:
	var d := dir.normalized()
	var a := v.dot(d)
	return a >= 0.0 and a <= length and absf(v.dot(d.orthogonal())) <= half_w


## Is offset `v` inside a cone of `reach` along `dir`? `min_dot` is the cosine of the half angle. Anything within
## `inner` px counts (a foe standing on the caster).
static func in_cone(v: Vector2, dir: Vector2, reach: float, min_dot: float, inner: float = 8.0) -> bool:
	var l := v.length()
	if l > reach:
		return false
	return l < inner or v.normalized().dot(dir.normalized()) >= min_dot


## `count` angles spread evenly over `spread` radians, symmetric around 0 (one spear = straight ahead).
static func fan_angles(count: int, spread: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if count <= 0:
		return out
	if count == 1:
		out.append(0.0)
		return out
	for i in count:
		out.append(lerpf(-spread * 0.5, spread * 0.5, float(i) / float(count - 1)))
	return out


## How many foes a piercing throw hits: the ones in its line, capped at `max_pierce` (at least 1).
static func pierce_count(in_line_n: int, max_pierce: int) -> int:
	return clampi(in_line_n, 0, maxi(1, max_pierce))


## Damage multiplier for the `index`-th foe a piercing throw passes through (0 = the first): -falloff each.
static func pierce_mult(index: int, falloff: float = 0.2) -> float:
	return maxf(0.0, 1.0 - falloff * maxi(0, index))


## Indices into `dists` (distance of each foe along the line) of the foes a piercing throw hits, nearest first.
static func pierce_order(dists: Array, max_pierce: int) -> Array[int]:
	var idx: Array[int] = []
	for i in dists.size():
		idx.append(i)
	idx.sort_custom(func(a: int, b: int) -> bool: return float(dists[a]) < float(dists[b]))
	return idx.slice(0, pierce_count(idx.size(), max_pierce))


## Cone push damage: full at the caster, `min_mult` at the edge of `reach`.
static func cone_falloff(dist: float, reach: float, min_mult: float = 0.5) -> float:
	if reach <= 0.0:
		return 1.0
	return lerpf(1.0, min_mult, clampf(dist / reach, 0.0, 1.0))
