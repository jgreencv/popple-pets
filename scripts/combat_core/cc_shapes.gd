class_name CCShapes
extends RefCounted
## Who a move or a Divinity reaches. World units throughout (1 unit = 1 grid cell), so the grid lane passes
## cell centres in CCUnit.pos and gets the same answer the action lane gets.
##   single: the nearest foe within size (in front first)
##   cone:   within size, inside angle degrees of dir
##   line:   a box size long, width wide, along dir
##   circle: within size of the centre (the caster, or the aim point when at_target)
##   field:  within size of the centre, nearest first, at most cap (the Divinity reach)
## reach_up: how far above or below a target can be (aerial and ledge play): default 1.6 units.

static func pick(shape: Dictionary, origin: Vector3, dir: Vector3, units: Array, who: CCUnit, cap := 0,
		reach_up := 1.6, aim_point = null) -> Array:
	var type := String(shape.get("type", "single"))
	var size := float(shape.get("size", 1.5))
	var flat_dir := Vector3(dir.x, 0, dir.z)
	flat_dir = flat_dir.normalized() if flat_dir.length() > 0.001 else Vector3(0, 0, 1)
	var centre := origin
	if bool(shape.get("at_target", false)) and aim_point is Vector3:
		centre = aim_point
	var hits: Array = []
	for u: CCUnit in units:
		if u == null or not u.alive() or (who != null and not who.is_enemy_of(u)):
			continue
		var to := u.pos - centre
		var dy := absf(to.y)
		var flat := Vector3(to.x, 0, to.z)
		var d := flat.length()
		var ok := false
		match type:
			"cone":
				ok = d <= size and dy <= reach_up and (d < 0.6 or rad_to_deg(flat_dir.angle_to(flat)) <= float(shape.get("angle", 90)) * 0.5)
			"line":
				var along := flat.dot(flat_dir)
				var side := (flat - flat_dir * along).length()
				ok = along >= -0.4 and along <= size and side <= float(shape.get("width", 1.0)) * 0.5 + 0.35 and dy <= reach_up
			"circle", "field":
				ok = d <= size and dy <= maxf(reach_up, size * 0.5 if type == "field" else reach_up)
			_:
				ok = d <= size and dy <= reach_up
		if ok:
			hits.append(u)
	hits.sort_custom(func(a: CCUnit, b: CCUnit) -> bool:
		return _score(a, centre, flat_dir) < _score(b, centre, flat_dir))
	if type == "single":
		hits = hits.slice(0, 1)
	if cap > 0 and hits.size() > cap:
		hits = hits.slice(0, cap)
	return hits


static func _score(u: CCUnit, c: Vector3, dir: Vector3) -> float:
	var flat := Vector3(u.pos.x - c.x, 0, u.pos.z - c.z)
	var behind := 0.0 if flat.length() < 0.01 or flat.normalized().dot(dir) > -0.2 else 2.5
	return flat.length() + behind


## The soft lock-on: the best foe to aim a move at, in front first, within `range_`.
static func best_target(who: CCUnit, units: Array, dir: Vector3, range_: float) -> CCUnit:
	var hits := pick({"type": "circle", "size": range_}, who.pos, dir, units, who, 0, 3.0)
	return hits[0] if not hits.is_empty() else null


## Front, side or rear, from where the defender faces (Damage reads it as flank).
static func flank(attacker: CCUnit, defender: CCUnit) -> String:
	var to := Vector3(attacker.pos.x - defender.pos.x, 0, attacker.pos.z - defender.pos.z)
	if to.length() < 0.01:
		return "front"
	var dot := to.normalized().dot(Vector3(defender.facing.x, 0, defender.facing.z).normalized())
	return "front" if dot > 0.4 else ("rear" if dot < -0.4 else "side")
