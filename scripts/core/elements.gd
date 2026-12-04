class_name Elements
extends RefCounted
## Popple elements. Pure data, no nodes.
## Element set: farm/popples-25/popples-25.json (9 elements: Water, Fire, Plant, Earth, Wind, Lightning,
## Frost, Light, Shadow) plus Neutral for heroes and trainers.
## The matchup chart below is a PROPOSAL [TBD: design]; popples-25 does not define one yet.
## Rule: attacker strong vs defender = x1.5; defender strong vs attacker = x0.67; else x1.0.
## Dual types multiply, clamped to 0.44..2.25 (farm/development/combat/combat.md 2.4).

enum Type { NEUTRAL, WATER, FIRE, PLANT, EARTH, WIND, LIGHTNING, FROST, LIGHT, SHADOW }

const NAMES: Dictionary = {
	Type.NEUTRAL: "Neutral", Type.WATER: "Water", Type.FIRE: "Fire", Type.PLANT: "Plant", Type.EARTH: "Earth",
	Type.WIND: "Wind", Type.LIGHTNING: "Lightning", Type.FROST: "Frost", Type.LIGHT: "Light", Type.SHADOW: "Shadow",
}

## Older names from farm/design/popples/popples.md, so earlier data still imports.
const ALIASES: Dictionary = {
	"tide": Type.WATER, "ember": Type.FIRE, "sprout": Type.PLANT, "stone": Type.EARTH, "gale": Type.WIND,
	"spark": Type.LIGHTNING, "spirit": Type.LIGHT, "hearth": Type.NEUTRAL, "normal": Type.NEUTRAL,
	"electric": Type.LIGHTNING, "ice": Type.FROST, "grass": Type.PLANT, "dark": Type.SHADOW,
}

const COLORS: Dictionary = {
	Type.NEUTRAL: Color("f0d6a8"), Type.WATER: Color("9ad4f4"), Type.FIRE: Color("ffb070"), Type.PLANT: Color("8fd18a"),
	Type.EARTH: Color("c8a878"), Type.WIND: Color("cfe8e0"), Type.LIGHTNING: Color("ffe36a"), Type.FROST: Color("dff4ff"),
	Type.LIGHT: Color("fff3c8"), Type.SHADOW: Color("a898c8"),
}

## STRONG[a] = the elements that a hits for x1.5 (proposal).
const STRONG: Dictionary = {
	Type.WATER: [Type.FIRE, Type.EARTH],
	Type.FIRE: [Type.PLANT, Type.FROST],
	Type.PLANT: [Type.WATER, Type.EARTH],
	Type.EARTH: [Type.FIRE, Type.LIGHTNING],
	Type.WIND: [Type.PLANT],
	Type.LIGHTNING: [Type.WATER, Type.WIND],
	Type.FROST: [Type.PLANT, Type.WIND],
	Type.LIGHT: [Type.SHADOW],
	Type.SHADOW: [Type.LIGHT],
	Type.NEUTRAL: [],
}

const SUPER := 1.5
const RESIST := 0.67


static func single(attacker: int, defender: int) -> float:
	if defender in STRONG.get(attacker, []):
		return SUPER
	if attacker in STRONG.get(defender, []):
		return RESIST
	return 1.0


## Multiplier of an attack element against a defender with one or two elements.
static func multiplier(attacker: int, defender_types: Array) -> float:
	var m := 1.0
	for d in defender_types:
		m *= single(attacker, int(d))
	return clampf(m, 0.44, 2.25)


static func from_name(n: String) -> int:
	var k := n.strip_edges().to_lower()
	for t in NAMES:
		if String(NAMES[t]).to_lower() == k:
			return int(t)
	return int(ALIASES.get(k, Type.NEUTRAL))


static func name_of(t: int) -> String:
	return String(NAMES.get(t, "?"))
