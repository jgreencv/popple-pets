class_name CombatTuning
extends RefCounted
## v0.4a: data/combat_tuning.json - the hero level curve (cap 70), the level milestones (Awakening, Final Form,
## Succession), the combo table, hit-stop / screen-shake feel numbers and the crowding-pack rules. Pure data.

const PATH := "res://data/combat_tuning.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


static func section(name: String) -> Dictionary:
	var s: Variant = data().get(name, {})
	return s if s is Dictionary else {}


# ---------- hero level curve ----------

static func hero_cap() -> int:
	return int(section("hero_level").get("cap", 70))


## XP from `level` to `level + 1`. Smooth (combat.md 2.2) below steep_from, then x steep_mult per level.
static func hero_xp_to_next(level: int) -> int:
	var h := section("hero_level")
	var base := Stats.xp_to_next(level)
	var from := int(h.get("steep_from", 60))
	if level < from:
		return base
	return int(floor(base * pow(float(h.get("steep_mult", 1.35)), level - from + 1)))


## Adds hero XP. Returns {level, xp, gained}. At the cap, XP stops at 0.
static func add_hero_xp(level: int, xp: int, amount: int) -> Dictionary:
	var gained := 0
	xp += amount
	var cap := hero_cap()
	while level < cap and xp >= hero_xp_to_next(level):
		xp -= hero_xp_to_next(level)
		level += 1
		gained += 1
	if level >= cap:
		xp = 0
	return {"level": level, "xp": xp, "gained": gained}


static func milestones() -> Array:
	return section("hero_level").get("milestones", [])


static func milestone(id: String) -> Dictionary:
	for m in milestones():
		if String(m["id"]) == id:
			return m
	return {}


static func milestone_unlocked(id: String, level: int) -> bool:
	var m := milestone(id)
	return not m.is_empty() and level >= int(m["level"])


## Milestones reached by going from level a to level b (for the level-up card).
static func milestones_between(a: int, b: int) -> Array:
	var out: Array = []
	for m in milestones():
		if int(m["level"]) > a and int(m["level"]) <= b:
			out.append(m)
	return out


## Skills a class's tier hook gives at this level: tier "awakening" or "succession" (empty until designed).
static func tier_skills(cd: ClassData, tier: String, level: int) -> Array[StringName]:
	var out: Array[StringName] = []
	if cd == null or not milestone_unlocked(tier, level):
		return out
	var ids: Array[StringName] = cd.awakening_skills if tier == "awakening" else cd.succession_skills
	out.append_array(ids)
	return out


# ---------- v0.4b enemy AI tiers ----------

## The AI tier row for a hero level (the highest tier whose from_level is reached). {} when the json has none.
## level_offset: packs spawn at (hero level + offset) when that is above the pack's own level.
static func ai_tier(hero_level: int) -> Dictionary:
	var best: Dictionary = {}
	for t in (section("ai_tiers").get("tiers", []) as Array):
		if hero_level >= int(t.get("from_level", 1)) and int(t.get("from_level", 1)) >= int(best.get("from_level", -1)):
			best = t
	return best


# ---------- feel ----------

static func hit_stop(kind: String) -> float:
	return float((section("feel").get("hit_stop", {}) as Dictionary).get(kind, 0.0))


static func shake(kind: String) -> float:
	return float((section("feel").get("shake", {}) as Dictionary).get(kind, 0.0))


static func feel(path: String, key: String, fallback: float) -> float:
	return float((section("feel").get(path, {}) as Dictionary).get(key, fallback))
