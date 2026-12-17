class_name ClassProgress
extends RefCounted
## Class breadth and depth (Jerome, Dec 17). Pure rules; data in data/class_progress.json.
##
## Breadth: the class derivatives (branch classes and their skills) a class dojo opens. Dojos are optional: you may
##   go on without them, you just keep fewer derivatives open.
## Depth: the class's own level, grown only by class EXP from play. Dojo battles (turn-based, level-scaled, 4 to
##   clear and 6 optional; the turn-based lane builds them) give the most EXP. Gear EXP (the Make Believe crown's
##   +25%) multiplies every gain.
## Advancement: one per region cleared.
##
## state = {class_id, exp: int, dojos_cleared: [class ids], regions_cleared: int}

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


## Derivatives open to this state: those each cleared class dojo opens. Without a dojo, none.
static func breadth(state: Dictionary) -> Array:
	var opens: Dictionary = (data().get("dojo", {}) as Dictionary).get("opens_derivatives", {})
	var out := []
	for c in state.get("dojos_cleared", []):
		for b in opens.get(String(c), []):
			if not out.has(b):
				out.append(b)
	return out


## Clearing a class dojo: 4 battles won (the optional 6 add EXP, not breadth).
static func dojo_cleared(battles_won: int) -> bool:
	return battles_won >= int((data().get("dojo", {}) as Dictionary).get("battles_required", 4))


static func advancements(state: Dictionary) -> int:
	return int(state.get("regions_cleared", 0)) * int((data().get("advancement", {}) as Dictionary).get("per_region", 1))


static func region_classes(region: String) -> Array:
	return ((data().get("regions", {}) as Dictionary).get(region, {}) as Dictionary).get("classes", [])
