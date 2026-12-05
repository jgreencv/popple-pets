class_name RaceActions
extends RefCounted
## v0.6 race action sets (data/race_actions.json): one active skill and one passive per race.
## The active is a normal SkillData card (data/skills/race_<id>.tres, kind race_*), put on the skill board through
## SkillProgress.extra_ids and cast by scripts/actors/skill_kinds_v06.gd. The passive is a set of multipliers read
## here. Pure functions (no nodes, no Game autoload); timers live in RaceActionState. Unit tested.

const PATH := "res://data/race_actions.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {"races": {}}
	return _data


static func entry(race_id: String) -> Dictionary:
	var e: Variant = (data().get("races", {}) as Dictionary).get(race_id, {})
	return e if e is Dictionary else {}


## The race's active block: {skill, name, text, ...numbers}.
static func active(race_id: String) -> Dictionary:
	var a: Variant = entry(race_id).get("active", {})
	return a if a is Dictionary else {}


## The id of the race's active skill (data/skills/race_<id>.tres), or &"" for an unknown race.
static func active_id(race_id: String) -> StringName:
	return StringName(String(active(race_id).get("skill", "")))


## The race's passive block: {id, name, text, mods}.
static func passive(race_id: String) -> Dictionary:
	var p: Variant = entry(race_id).get("passive", {})
	return p if p is Dictionary else {}


## Skill ids the race adds to the skill board (SkillProgress.extra_ids).
static func skill_ids(race_id: String) -> Array[StringName]:
	var out: Array[StringName] = []
	var id := active_id(race_id)
	if id != &"":
		out.append(id)
	return out


static func mods(race: RaceData) -> Dictionary:
	if race == null:
		return {}
	var m: Variant = passive(String(race.id)).get("mods", {})
	return m if m is Dictionary else {}


## A number from the race's active block (Still Watch mark multiplier, Rekindle heal...).
static func active_num(race: RaceData, key: String, fallback: float) -> float:
	if race == null:
		return fallback
	return float(active(String(race.id)).get(key, fallback))


## Popple attack multiplier from the race: the passive (by element, "first" = the line of the first contracted
## Popple, "any") and, when the Popple is hitting the foe the hero marked, the Still Watch mark.
## `first_line` is the line id (PoppleAffinity.line_id) of the first contracted Popple, "" if none.
static func popple_attack_mult(race: RaceData, sp: PoppleSpecies, first_line: String = "", marked: bool = false) -> float:
	if race == null:
		return 1.0
	var m := 1.0
	var atk: Dictionary = mods(race).get("popple_atk", {})
	if sp != null:
		for k in atk:
			var key := String(k)
			if key == "any":
				m *= float(atk[k])
			elif key == "first":
				if first_line != "" and PoppleAffinity.line_id(sp) == first_line:
					m *= float(atk[k])
			elif sp.elements.has(Elements.from_name(key)):
				m *= float(atk[k])
	if marked:
		m *= active_num(race, "mark_popple_mult", 1.0)
	return m


## Damage the hero takes: x Stone Root's number while braced.
static func hero_damage_taken_mult(race: RaceData, state: RaceActionState) -> float:
	if race == null or state == null or not state.braced():
		return 1.0
	return active_num(race, "damage_taken", 1.0)


## Damage Popples near the hero take while the hero is braced (Stone Root). Nothing hurts a party Popple in the
## field yet, so this is exposed for the day something does.
static func popple_damage_taken_mult(race: RaceData, state: RaceActionState) -> float:
	if race == null or state == null or not state.braced():
		return 1.0
	return active_num(race, "popple_damage_taken", 1.0)


## Knockback on the hero: the passive (Iwabe Steady x0.5), and none at all while braced.
static func knockback_mult(race: RaceData, state: RaceActionState) -> float:
	if race == null:
		return 1.0
	var m := float(mods(race).get("hero_knockback", 1.0))
	if state != null and state.braced():
		m *= active_num(race, "knockback", 1.0)
	return m


## Reach multiplier for a skill kind (Sagiri Long Sight: bolt, javelin, spear_volley x1.15).
static func skill_range_mult(race: RaceData, kind: String) -> float:
	return float((mods(race).get("skill_range", {}) as Dictionary).get(kind, 1.0))


## Lamplight: advances the regen timer and returns the fraction of max HP each Popple out regains NOW
## (0 until a full period has passed; one period's worth each time it has).
static func regen_due(race: RaceData, state: RaceActionState, dt: float) -> float:
	var m := mods(race)
	var per_s := float(m.get("popple_regen_per_s", 0.0))
	var every := float(m.get("popple_regen_every", 5.0))
	if state == null or per_s <= 0.0 or every <= 0.0:
		return 0.0
	state.regen_t += dt
	if state.regen_t < every:
		return 0.0
	state.regen_t -= every
	return per_s * every


## Rekindle: fraction of max HP the Popples heal (more at night).
static func rekindle_heal(race: RaceData, night: bool) -> float:
	return active_num(race, "heal", 0.0) * (active_num(race, "night_mult", 1.0) if night else 1.0)
