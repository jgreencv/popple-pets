class_name RaceClassDB
extends RefCounted
## Loads data/races/*.tres and data/classes/*.tres (written by tools/import_races_classes.gd).

const RACE_DIR := "res://data/races/"
const CLASS_DIR := "res://data/classes/"
## Display order (the doc's order).
const RACE_ORDER := ["hunfolk", "sagiri", "rillkin", "iwabe", "yomayu"]
const CLASS_ORDER := ["swordsman", "wizard", "archer", "tender", "brawler", "tinker", "banner_knight", "wave_duelist",
	"saddle_knight", "ink_sage", "storm_caller", "reedlancer", "lantern_warden", "spring_monk", "ferrywright"]

static var _races: Dictionary = {}
static var _classes: Dictionary = {}


static func load_all() -> void:
	if not _races.is_empty():
		return
	for f in DirAccess.get_files_at(RACE_DIR):
		var p := String(f).trim_suffix(".remap")
		if p.ends_with(".tres"):
			var r := load(RACE_DIR + p)
			if r is RaceData:
				_races[String((r as RaceData).id)] = r
	for f in DirAccess.get_files_at(CLASS_DIR):
		var p := String(f).trim_suffix(".remap")
		if p.ends_with(".tres"):
			var c := load(CLASS_DIR + p)
			if c is ClassData:
				_classes[String((c as ClassData).id)] = c


static func race(id: String) -> RaceData:
	load_all()
	return _races.get(id) as RaceData


static func cls(id: String) -> ClassData:
	load_all()
	return _classes.get(id) as ClassData


static func races() -> Array[RaceData]:
	load_all()
	var out: Array[RaceData] = []
	for id in RACE_ORDER:
		if _races.has(id):
			out.append(_races[id])
	return out


static func classes() -> Array[ClassData]:
	load_all()
	var out: Array[ClassData] = []
	for id in CLASS_ORDER:
		if _classes.has(id):
			out.append(_classes[id])
	return out


static func class_name_of(id: String) -> String:
	var c := cls(id)
	return c.display_name if c else id.capitalize()
