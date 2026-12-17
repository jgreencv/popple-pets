class_name CCPoints
extends RefCounted
## Turn-based MP / AP from kind and equipment (data/combat_core/points.json). Action combat ignores them.

const DATA := "res://data/combat_core/points.json"
static var _d: Dictionary = {}


static func data() -> Dictionary:
	if _d.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_d = v if v is Dictionary else {}
	return _d


## gear: slot -> {"tier": "a"|"b"|"c", "stats": {...}} (the shape of data/equipment.json pieces).
static func for_kind(kind: StringName, gear: Dictionary) -> Dictionary:
	var d := data()
	var base: Dictionary = (d.get("base", {}) as Dictionary).get(String(kind), {"mp": 3, "ap": 6})
	var mp := int(base.get("mp", 3))
	var ap := int(base.get("ap", 6))
	var bonus: Dictionary = d.get("slot_bonus", {})
	for slot: String in gear:
		var piece: Dictionary = gear[slot]
		var st: Dictionary = piece.get("stats", {})
		mp += int(st.get("mp", 0))
		ap += int(st.get("ap", 0))
		var tb: Dictionary = (bonus.get(slot, {}) as Dictionary).get(String(piece.get("tier", "a")), {})
		mp += int(tb.get("mp", 0))
		ap += int(tb.get("ap", 0))
	var cap: Dictionary = d.get("cap", {"mp": 6, "ap": 10})
	return {"mp": mini(mp, int(cap.get("mp", 6))), "ap": mini(ap, int(cap.get("ap", 10)))}
