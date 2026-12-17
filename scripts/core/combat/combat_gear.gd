class_name CombatGear
extends RefCounted
## Shared combat core: equipment that sets AP, MP, Jump and adds stats (data/combat/gear.json).

const PATH := "res://data/combat/gear.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {"items": {}, "base": {}, "slots": {}}
	return _data


static func item(id: String) -> Dictionary:
	return data().get("items", {}).get(id, {})


static func slots(kind: String) -> Array:
	return data().get("slots", {}).get(kind, [])


static func base(kind: String) -> Dictionary:
	return data().get("base", {}).get(kind, {"ap": 6, "mp": 3, "jump": 1})


## Items that fit `slot` for a unit of `class_id` (an item with no "for" fits everyone).
static func options(slot: String, class_id: String) -> Array:
	var out: Array = []
	var items: Dictionary = data().get("items", {})
	for id in items:
		var it: Dictionary = items[id]
		if String(it.get("slot", "")) != slot:
			continue
		var f: Array = it.get("for", [])
		if f.is_empty() or f.has(class_id):
			out.append(String(id))
	return out


## Sum of every equipped item's stats: {hp, pwr, grd, spr, spd, ap, mp, jump}.
static func bonus(gear: Dictionary) -> Dictionary:
	var out := {"hp": 0, "pwr": 0, "grd": 0, "spr": 0, "spd": 0, "ap": 0, "mp": 0, "jump": 0}
	for slot in gear:
		var it := item(String(gear[slot]))
		for k in it.get("stats", {}):
			out[k] = int(out.get(k, 0)) + int(it["stats"][k])
	return out
