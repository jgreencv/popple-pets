class_name CCKits
extends RefCounted
## Class kits shared by both combat modes (data/combat_core/class_kits.json): each kit's three link moves,
## their aerial versions, its fusions and its Divinity.

const DATA := "res://data/combat_core/class_kits.json"
static var _d: Dictionary = {}


static func data() -> Dictionary:
	if _d.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_d = v if v is Dictionary else {}
	return _d


static func ids() -> Array:
	return (data().get("kits", {}) as Dictionary).keys()


static func kit(id: String) -> Dictionary:
	return (data().get("kits", {}) as Dictionary).get(id, {})


static func kit_for_class(class_id: String) -> String:
	return String((data().get("class_to_kit", {}) as Dictionary).get(class_id, "warrior"))


## The move for link slot 0, 1 or 2, its aerial version when airborne. Carries "id".
static func link_move(kit_id: String, slot: int, airborne := false) -> Dictionary:
	var k := kit(kit_id)
	var links: Array = k.get("links", [])
	if slot < 0 or slot >= links.size():
		return {}
	var id := String(links[slot])
	var m: Dictionary = (k.get("moves", {}) as Dictionary).get(id, {})
	if airborne and m.has("air"):
		id = String(m["air"])
		m = (k.get("moves", {}) as Dictionary).get(id, m)
	var out := m.duplicate()
	out["id"] = id
	return out


static func move(kit_id: String, id: String) -> Dictionary:
	var m: Dictionary = (kit(kit_id).get("moves", {}) as Dictionary).get(id, {})
	var out := m.duplicate()
	if not out.is_empty():
		out["id"] = id
	return out


static func fusions(kit_id: String) -> Array:
	return kit(kit_id).get("fusions", [])


## A move dictionary as MoveData, so Damage.compute reads it.
static func to_move_data(m: Dictionary, kit_element := "") -> MoveData:
	var md := MoveData.new()
	md.id = StringName(String(m.get("id", m.get("tag", "move"))))
	md.display_name = String(m.get("name", ""))
	md.kind = MoveData.Kind.SPIRIT if String(m.get("kind", "physical")) == "spirit" else MoveData.Kind.PHYSICAL
	md.power = int(m.get("power", 30))
	md.element = Elements.from_name(String(m.get("element", kit_element)))
	md.range_cells = maxi(1, int(round(float(m.get("range", 1.0)))))
	return md
