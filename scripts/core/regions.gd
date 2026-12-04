class_name Regions
extends RefCounted
## v0.5 region model (data/regions.json). Pure data, no nodes. Dojo ids match Game.dojos_beaten,
## so saves from v5 keep their badges (the 4-dojo change only adds ids).

const PATH := "res://data/regions.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


static func all() -> Array:
	return data().get("regions", [])


static func get_region(id: String) -> Dictionary:
	for r in all():
		if r.get("id", "") == id:
			return r
	return {}


static func dojos(region_id: String) -> Array:
	return get_region(region_id).get("dojos", [])


static func dojo_ids(region_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	for d in dojos(region_id):
		out.append(String(d.get("id", "")))
	return out


## Badges earned in a region, from the saved list of beaten dojos.
static func badges(region_id: String, beaten: PackedStringArray) -> int:
	var n := 0
	for id in dojo_ids(region_id):
		if beaten.has(id):
			n += 1
	return n
