class_name HeroClass
extends RefCounted
## Hero and trainer stat lines and moves. Numbers match the Phaser lane's core (popple-pets-app
## src/core/data.ts, "v4 proposal") so both prototypes balance the same. farm/classes/ owns the real
## class list (F-40). [TBD: Jerome] whether class is tied to the hero pick.
## stats = [hp, pow, grd, spr, spd]; range = [min, max] cells; cd = cooldown in own turns.

const CLASSES: Dictionary = {
	"swordsman": {"name": "Swordsman", "stats": [46, 52, 42, 30, 50], "element": Elements.Type.NEUTRAL,
		"attack": {"id": "blade", "name": "Blade", "power": 40, "kind": MoveData.Kind.PHYSICAL, "range": [1, 1], "cd": 0},
		"skill": {"id": "rising_cut", "name": "Rising Cut", "power": 62, "kind": MoveData.Kind.PHYSICAL, "range": [1, 1], "cd": 2}},
	"wizard": {"name": "Wizard", "stats": [42, 30, 36, 56, 52], "element": Elements.Type.LIGHT,
		"attack": {"id": "orb", "name": "Orb", "power": 32, "kind": MoveData.Kind.SPIRIT, "range": [1, 3], "cd": 0},
		"skill": {"id": "spark", "name": "Spark", "power": 35, "kind": MoveData.Kind.SPIRIT, "range": [1, 4], "cd": 2, "element": Elements.Type.LIGHTNING}},
	"monk": {"name": "Monk", "stats": [50, 54, 44, 40, 48], "element": Elements.Type.NEUTRAL,
		"attack": {"id": "palm", "name": "Palm Strike", "power": 45, "kind": MoveData.Kind.PHYSICAL, "range": [1, 1], "cd": 0},
		"skill": {"id": "wind_palm", "name": "Wind Palm", "power": 40, "kind": MoveData.Kind.SPIRIT, "range": [1, 3], "cd": 2, "element": Elements.Type.WIND}},
}


static func for_hero(hero: String) -> String:
	return "swordsman" if hero == "boy" else "wizard"


static func base_stats(class_id: String) -> Stats:
	var s: Array = CLASSES[class_id]["stats"]
	return Stats.make(s[0], s[1], s[2], s[3], s[4])


static func move(class_id: String, slot: String) -> MoveData:
	var d: Dictionary = CLASSES[class_id][slot]
	var m := MoveData.new()
	m.id = StringName(d["id"])
	m.display_name = d["name"]
	m.power = d["power"]
	m.kind = d["kind"]
	m.min_range = d["range"][0]
	m.range_cells = d["range"][1]
	m.cooldown = d["cd"]
	m.element = int(d.get("element", CLASSES[class_id]["element"]))
	return m
