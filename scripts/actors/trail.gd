class_name Trail
extends RefCounted
## The hero's recent path. Companions stand a fixed distance back along it (party follow from game-v3).

var points: Array[Vector2] = []
const MAX_POINTS := 600


func reset(at: Vector2, facing_back: Vector2 = Vector2.LEFT) -> void:
	points.clear()
	for i in range(120, -1, -1):
		points.append(at + facing_back * float(i))


func push(p: Vector2) -> void:
	if points.is_empty() or points[-1].distance_to(p) >= 1.0:
		points.append(p)
		if points.size() > MAX_POINTS:
			points.pop_front()


func point_at(dist: float) -> Vector2:
	var acc := 0.0
	for i in range(points.size() - 1, 0, -1):
		var a := points[i]
		var b := points[i - 1]
		var d := a.distance_to(b)
		if acc + d >= dist:
			return a.lerp(b, (dist - acc) / maxf(d, 0.0001))
		acc += d
	return points[0] if not points.is_empty() else Vector2.ZERO
