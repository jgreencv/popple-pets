class_name DashSlot
extends RefCounted
## v0.6.1 patch (Jerome's note 4): every class has a dash on its own key (R, the smaller DASH button on touch).
## The dash is the class's first movement skill from its starting kit (the old E skill for most classes), else the
## shared Quick Dash. It leaves the Q / E / F loadout, which refills with another class skill, and its cooldown
## gets shorter as the hero levels. Pure rules; numbers in data/combat_feel.json "dash"; tests in
## tests/core/test_live_combat_dash.gd.

const SLOT := 3  ## hero.skill_cd index and Game.skill(SLOT)
const ACTION := &"dash_skill"


static func cfg() -> Dictionary:
	return CombatFeel.section("dash")


static func is_move(sd: SkillData) -> bool:
	if sd == null:
		return false
	var kinds: Array = cfg().get("move_kinds", ["dash_slash", "blink", "propel", "dive_shot"])
	return kinds.has(sd.kind)


## The dash skill id of a class: the E skill if it moves the hero, else the first moving skill of the starting kit,
## else the shared fallback.
static func dash_id(cls: String) -> StringName:
	var kit := SkillDB.default_loadout(cls)
	var order: Array[int] = [1, 0, 2]
	for i in order:
		if i < kit.size() and is_move(SkillDB.get_skill(kit[i])):
			return kit[i]
	for i in range(3, kit.size()):
		if is_move(SkillDB.get_skill(kit[i])):
			return kit[i]
	return StringName(cfg().get("fallback_skill", "quick_dash"))


static func dash_skill(cls: String) -> SkillData:
	return SkillDB.get_skill(dash_id(cls))


## The skills that may sit in Q / E / F: everything learned except the dash.
static func slot_skills(cls: String, learned: Array) -> Array[StringName]:
	var d := dash_id(cls)
	var out: Array[StringName] = []
	for id in learned:
		if StringName(id) != d:
			out.append(StringName(id))
	return out


## Level scaling: 1.0 at level 1, a little lower every level, never below min_mult.
static func level_mult(level: int) -> float:
	var c := cfg()
	var per := CombatFeel.num(c, "per_level", 0.015)
	var lo := CombatFeel.num(c, "min_mult", 0.45)
	return maxf(lo, 1.0 - per * float(maxi(level, 1) - 1))


static func cooldown(base: float, level: int) -> float:
	return base * level_mult(level)
