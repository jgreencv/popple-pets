class_name ClassPaths
extends RefCounted
## v0.6 class path branch rules (data/class_paths.json): which branch classes a hero can open from the class it
## is now, and what is still missing. The JSON is the rule source (the ClassData.unlock lines are free text).
## Pure functions (no nodes, no Game autoload): the caller passes a ctx dictionary. Unit tested.
##
## ctx = {race: RaceData, class_id: String, hero_level: int, seals: int, popples: [{element: int, bond: float}],
##        skill_stages: {skill id (String): stage}, mount_bond: float, crews_sent: int, testing: bool (optional)}

const PATH := "res://data/class_paths.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {"branches": {}}
	return _data


static func branches() -> Dictionary:
	return data().get("branches", {})


## Hero level standing in for a class "rank" (rank 2 / 3 / 4), 0 for an unknown rank.
static func rank_level(rank: int) -> int:
	return int((data().get("rank_levels", {}) as Dictionary).get(str(rank), 0))


## Bond value standing in for the doc's "bond 2" / "bond 3".
static func bond_level(n: int) -> int:
	return int((data().get("bond_levels", {}) as Dictionary).get(str(n), 0))


## The rule row of a branch: {path, tier, from, weapon, requires, open_for_testing}, or {} if it has none.
static func requirement(branch_id: String) -> Dictionary:
	var r: Variant = branches().get(branch_id, {})
	return r if r is Dictionary else {}


## Every class under a path, start classes first: [{id, tier (0 = start class), from, requires, open_for_testing}].
static func tree(path_id: String) -> Array:
	var out: Array = []
	for id in RaceClassDB.classes_in_path(path_id):
		var r := requirement(id)
		if r.is_empty():
			out.append({"id": id, "tier": 0, "from": [], "requires": {}, "open_for_testing": false})
		else:
			out.append({"id": id, "tier": int(r.get("tier", 1)), "from": r.get("from", []), "requires": r.get("requires", {}),
				"open_for_testing": bool(r.get("open_for_testing", false))})
	return out


## Branch ids that list `class_id` in their `from`, in CLASS_ORDER.
static func branches_from(class_id: String) -> Array[String]:
	var out: Array[String] = []
	for id in RaceClassDB.CLASS_ORDER:
		if (requirement(String(id)).get("from", []) as Array).has(class_id):
			out.append(String(id))
	return out


## Every class reachable from the path's start classes by following `from` links (the start classes included).
static func reachable(path_id: String) -> Array[String]:
	var seen: Array[String] = []
	var todo: Array[String] = []
	for id in RaceClassDB.classes_in_path(path_id):
		var cd := RaceClassDB.cls(id)
		if cd != null and cd.tier == "path":
			todo.append(id)
	while not todo.is_empty():
		var id: String = todo.pop_back()
		if seen.has(id):
			continue
		seen.append(id)
		for nx in branches_from(id):
			if not seen.has(nx):
				todo.append(nx)
	return seen


## True if following `from` links upward from any branch comes back to itself.
static func has_cycle() -> bool:
	for id in branches():
		var todo: Array = (requirement(String(id)).get("from", []) as Array).duplicate()
		var seen: Array = []
		while not todo.is_empty():
			var c := String(todo.pop_back())
			if c == String(id):
				return true
			if seen.has(c):
				continue
			seen.append(c)
			todo.append_array(requirement(c).get("from", []))
	return false


## "Mastered": every class skill of `class_id` is at the mastery stage.
static func mastered(class_id: String, skill_stages: Dictionary) -> bool:
	var m: Dictionary = data().get("mastered", {})
	var need := int(m.get("stage", 3))
	var cd := RaceClassDB.cls(class_id)
	if cd == null or cd.skill_ids.is_empty():
		return false
	var n := 0
	for id in cd.skill_ids:
		if int(skill_stages.get(String(id), 1)) >= need:
			n += 1
	return n >= mini(int(m.get("skills_at_stage", 3)), cd.skill_ids.size())


static func _has_popple(popples: Array, element: String, bond: float) -> bool:
	var el := -1 if element == "any" or element == "" else Elements.from_name(element)
	for p in popples:
		var pe: Variant = (p as Dictionary).get("element", -1)
		var els: Array = Array(pe) if (pe is Array or pe is PackedInt32Array) else [int(pe)]
		if (el < 0 or els.has(el)) and float((p as Dictionary).get("bond", 0.0)) >= bond:
			return true
	return false


## Can the hero in `ctx` open `branch_id` now? {ok, missing: PackedStringArray (one line per unmet rule, each
## starting with its key: "from", "race", "level", "seals", "popple", "mastered", "mount", "crews"), keys}.
static func check(branch_id: String, ctx: Dictionary) -> Dictionary:
	var missing := PackedStringArray()
	var keys := PackedStringArray()
	var r := requirement(branch_id)
	if r.is_empty() or RaceClassDB.cls(branch_id) == null:
		return {"ok": false, "missing": PackedStringArray(["unknown: no branch rule for %s" % branch_id]), "keys": PackedStringArray(["unknown"])}
	var class_id := String(ctx.get("class_id", ""))
	var from: Array = r.get("from", [])
	if not from.has(class_id):
		var names := PackedStringArray()
		for f in from:
			names.append(RaceClassDB.class_name_of(String(f)))
		keys.append("from")
		missing.append("from: be a %s" % " or ".join(names))
	if not ClassRules.can_take(ctx.get("race") as RaceData, branch_id):
		keys.append("race")
		missing.append("race: this race cannot take %s" % RaceClassDB.class_name_of(branch_id))
	var req: Dictionary = r.get("requires", {})
	if not (bool(r.get("open_for_testing", false)) and bool(ctx.get("testing", false))):
		var lvl := int(req.get("hero_level", 0))
		if int(ctx.get("hero_level", 0)) < lvl:
			keys.append("level")
			missing.append("level: reach hero Lv %d" % lvl)
		var seals := int(req.get("seals", 0))
		if int(ctx.get("seals", 0)) < seals:
			keys.append("seals")
			missing.append("seals: earn %d dojo seal%s" % [seals, "" if seals == 1 else "s"])
		var pop: Dictionary = req.get("popple", {})
		if not pop.is_empty() and not _has_popple(ctx.get("popples", []), String(pop.get("element", "any")), float(pop.get("bond", 0))):
			var el := String(pop.get("element", "any"))
			keys.append("popple")
			missing.append("popple: %s Popple%s" % ["any" if el == "any" else "a " + el.capitalize(),
				" at bond %d" % int(pop.get("bond", 0)) if float(pop.get("bond", 0)) > 0.0 else ""])
		if bool(req.get("mastered", false)) and not mastered(class_id, ctx.get("skill_stages", {})):
			keys.append("mastered")
			missing.append("mastered: bring every %s skill to stage %s" % [RaceClassDB.class_name_of(class_id) if class_id != "" else "class",
				SkillProgress.roman(int((data().get("mastered", {}) as Dictionary).get("stage", 3)))])
		var mb := float(req.get("mount_bond", 0))
		if float(ctx.get("mount_bond", 0.0)) < mb:
			keys.append("mount")
			missing.append("mount: a mount at bond %d" % int(mb))
		var crews := int(req.get("crews_sent", 0))
		if int(ctx.get("crews_sent", 0)) < crews:
			keys.append("crews")
			missing.append("crews: send %d Harvest crews" % crews)
	return {"ok": missing.is_empty(), "missing": missing, "keys": keys}


## Branch ids the hero can open right now, in CLASS_ORDER.
static func available(ctx: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id in branches_from(String(ctx.get("class_id", ""))):
		if check(id, ctx)["ok"]:
			out.append(id)
	return out


## The locked branches that lead on from the hero's class and that its race can take, closest first:
## [{id, name, missing: PackedStringArray, keys}].
static func next_steps(ctx: Dictionary) -> Array:
	var out: Array = []
	for id in branches_from(String(ctx.get("class_id", ""))):
		var c := check(id, ctx)
		if c["ok"] or (c["keys"] as PackedStringArray).has("race"):
			continue
		out.append({"id": id, "name": RaceClassDB.class_name_of(id), "missing": c["missing"], "keys": c["keys"]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["missing"] as PackedStringArray).size() < (b["missing"] as PackedStringArray).size())
	return out
