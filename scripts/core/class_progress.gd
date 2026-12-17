class_name ClassProgress
extends RefCounted
## Class breadth and depth (Jerome, Dec 17). Pure rules; data in data/class_progress.json.
##
## Breadth: the class derivatives (branch classes and their skills) a class dojo opens. Dojos are optional: you may
##   go on without them, you just keep fewer derivatives open.
## Depth: the class's own level, grown only by class EXP from play. Dojo battles (turn-based, level-scaled, 4 to
##   clear and 6 optional; the turn-based lane builds them) give the most EXP. Gear EXP (the Make Believe crown's
##   +25%) multiplies every gain.
## Advancement: once per region, when depth reaches that region's advance_depth; it opens the region's towers.
##
## state = {class_id (path id, e.g. sword_master shown as Warrior), exp: int, halls_won: [hall ids], region: String}

const PATH := "res://data/class_progress.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		_data = v if v is Dictionary else {}
	return _data


## EXP for a gain from a source ("field", "wild_fight", "contract", "dojo", "dojo_optional", "tower"), with the
## gear's EXP percent (ResonanceGear.totals(...)["exp"]).
static func exp_gain(base: float, source: String, gear_exp_pct := 0) -> int:
	var mult := float(((data().get("exp", {}) as Dictionary).get("source_mult", {}) as Dictionary).get(source, 1.0))
	return int(round(base * mult * (1.0 + gear_exp_pct / 100.0)))


## EXP needed to go from depth d to d + 1.
static func exp_to_next(d: int) -> int:
	var c: Dictionary = (data().get("exp", {}) as Dictionary).get("depth_curve", {})
	return int(round(float(c.get("base", 40)) * pow(float(c.get("growth", 1.18)), d - 1)))


## Class depth (1..max) from total class EXP.
static func depth(exp: int) -> int:
	var c: Dictionary = (data().get("exp", {}) as Dictionary).get("depth_curve", {})
	var mx := int(c.get("max_depth", 30))
	var d := 1
	var left := exp
	while d < mx and left >= exp_to_next(d):
		left -= exp_to_next(d)
		d += 1
	return d


## Breadth: halls won in this path's class dojo for the region (each hall opens one of the region's 4 classes).
## Without the dojo, 0.
static func breadth(state: Dictionary) -> Array:
	var dojo := path_dojo(String(state.get("region", "hunto")), String(state.get("class_id", "")))
	var out := []
	for h in dojo.get("halls", []):
		if (state.get("halls_won", []) as Array).has(h):
			out.append(h)
	return out


static func path_dojo(region: String, path: String) -> Dictionary:
	var r: Dictionary = (data().get("regions", {}) as Dictionary).get(region, {})
	return (r.get("dojos", {}) as Dictionary).get(path, {})


## Clearing a class dojo: its 4 hall battles won (the optional 6 add EXP, not breadth).
static func dojo_cleared(battles_won: int) -> bool:
	return battles_won >= int((data().get("dojo", {}) as Dictionary).get("battles_required", 4))


## The region's class advancement clears through EXP alone; it opens the region's towers.
static func advanced(region: String, exp: int) -> bool:
	var r: Dictionary = (data().get("regions", {}) as Dictionary).get(region, {})
	return depth(exp) >= int(r.get("advance_depth", 15))


static func region_classes(region: String) -> int:
	return int(data().get("classes_per_region", 4))


## Transponders (Jerome, Dec 17): the nanite device that forms weapons, picked before the class.
static func transponders() -> Dictionary:
	return ((data().get("transponders", {}) as Dictionary).get("list", {}) as Dictionary)


static func affinity(transponder: String) -> String:
	return String((transponders().get(transponder, {}) as Dictionary).get("affinity", ""))


## Class EXP multiplier from the transponder: the matching path grows at the normal rate, others slower.
static func transponder_exp_mult(transponder: String, path: String) -> float:
	var m: Dictionary = (data().get("transponders", {}) as Dictionary).get("affinity_exp_mult", {})
	return float(m.get("match" if affinity(transponder) == path else "off", 1.0))


## Cost multiplier to switch into a class path with this transponder (any path is allowed).
static func switch_cost(transponder: String, path: String) -> float:
	var m: Dictionary = (data().get("transponders", {}) as Dictionary).get("switch_cost", {})
	return float(m.get("match" if affinity(transponder) == path else "off", 1.0))
