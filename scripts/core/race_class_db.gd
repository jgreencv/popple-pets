class_name RaceClassDB
extends RefCounted
## Loads data/races/*.tres and data/classes/*.tres (written by tools/import_races_classes.gd).

const RACE_DIR := "res://data/races/"
const CLASS_DIR := "res://data/classes/"
## Display order (the doc's order).
const RACE_ORDER := ["hunfolk", "sagiri", "rillkin", "iwabe", "yomayu"]
## v0.4b: the three starting paths (Jerome's class memo) and the class each path starts as. Sword Master's start
## class depends on the main weapon picked at creation (WEAPONS).
const PATH_ORDER := ["sword_master", "light_bearer", "beast_tamer"]
const PATH_NAMES := {"sword_master": "Sword Master", "light_bearer": "Light Bearer", "beast_tamer": "Beast Tamer"}
const PATH_START := {"sword_master": "sword_master_sword", "light_bearer": "light_bearer", "beast_tamer": "beast_tamer"}
const WEAPONS := {"sword_master": [["sword", "sword_master_sword"], ["spear", "sword_master_spear"], ["bow", "sword_master_bow"]]}
const CLASS_ORDER := ["sword_master_sword", "sword_master_spear", "sword_master_bow", "light_bearer", "beast_tamer",
	"blade_master", "lumen_lancer", "swordsman", "wizard", "archer", "tender", "brawler", "tinker", "banner_knight", "wave_duelist",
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
	if c and c.tier == "path" and WEAPONS.has(c.path):
		return "%s (%s)" % [c.display_name, c.house]  # v0.4b: "Sword Master (Spear)"
	return c.display_name if c else id.capitalize()


## v0.4b: the path a class sits under ("" if unknown). v0.3 classes carry it as data (tools/gen_paths_v04b.py).
static func path_of(class_id: String) -> String:
	var c := cls(class_id)
	return c.path if c else ""


static func path_name(path_id: String) -> String:
	return String(PATH_NAMES.get(path_id, path_id.capitalize()))


## Every class under a path, in CLASS_ORDER (the path's own start classes first).
static func classes_in_path(path_id: String) -> Array[String]:
	var out: Array[String] = []
	for id in CLASS_ORDER:
		if path_of(id) == path_id:
			out.append(String(id))
	return out
