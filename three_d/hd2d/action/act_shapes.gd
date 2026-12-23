class_name ActShapes
extends RefCounted
## Who an action move reaches in the 3D world (world units; 1 unit = 1 grid cell). Action-only: the turn-based
## grid reads the shared skill's own cell shape. Shapes (data/combat/action_moves.json):
##   single: the nearest foe within size, in front first      cone: within size, inside angle degrees of dir
##   line:   a box size long and width wide along dir         circle: within size of the hero, or of the aim (at_target)
## body: the attacker's extra half width; it and each foe's are added, so a move reaches the same distance from skin
## to skin whatever the size of the drawings.
## reach_up: how far above or below a foe can be and still be reached (aerial play).

static func pick(shape: Dictionary, origin: Vector3, dir: Vector3, foes: Array, reach_up := 1.6, aim = null, body := 0.0) -> Array:
	var type := String(shape.get("type", "single"))
	var base := float(shape.get("size", 1.5))
	var fd := Vector3(dir.x, 0, dir.z)
	fd = fd.normalized() if fd.length() > 0.001 else Vector3(0, 0, 1)
	var centre := origin
	if bool(shape.get("at_target", false)) and aim is Vector3:
		centre = aim
	var out: Array = []
	for f: HD2DFoe in foes:
		if f.state == &"gone":
			continue
		var to := f.global_position - centre
		var flat := Vector3(to.x, 0, to.z)
		var d := flat.length()
		var ok := absf(to.y) <= reach_up
		var size := base + (f.girth + body if centre == origin else f.girth)
		match type:
			"cone":
				ok = ok and d <= size and (d < 0.6 or rad_to_deg(fd.angle_to(flat)) <= float(shape.get("angle", 90)) * 0.5)
			"line":
				var along := flat.dot(fd)
				ok = ok and along >= -0.4 and along <= size and (flat - fd * along).length() <= float(shape.get("width", 1.0)) * 0.5 + 0.35
			_:
				ok = ok and d <= size
		if ok:
			out.append(f)
	out.sort_custom(func(a: HD2DFoe, b: HD2DFoe) -> bool: return _score(a, centre, fd) < _score(b, centre, fd))
	if type == "single":
		out = out.slice(0, 1)
	return out


static func _score(f: HD2DFoe, c: Vector3, dir: Vector3) -> float:
	var flat := Vector3(f.global_position.x - c.x, 0, f.global_position.z - c.z)
	return flat.length() + (0.0 if flat.length() < 0.01 or flat.normalized().dot(dir) > -0.2 else 2.5)
