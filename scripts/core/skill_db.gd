class_name SkillDB
extends RefCounted
## Loads every SkillData in data/skills/. A class's skills are listed in its ClassData (data/classes/).

const DIR := "res://data/skills/"

static var _by_id: Dictionary = {}


static func load_all() -> int:
	if not _by_id.is_empty():
		return _by_id.size()
	for file in DirAccess.get_files_at(DIR):
		var f := String(file).trim_suffix(".remap")
		if f.ends_with(".tres"):
			var r := load(DIR + f)
			if r is SkillData:
				_by_id[(r as SkillData).id] = r
	return _by_id.size()


static func get_skill(id: StringName) -> SkillData:
	load_all()
	return _by_id.get(id) as SkillData


## The class's Q / E / F skills from its ClassData (v0.3: a class has exactly three, wired to the slots by data).
static func default_loadout(cls: String) -> Array[StringName]:
	var out: Array[StringName] = []
	var cd := RaceClassDB.cls(cls)
	if cd:
		for id in cd.skill_ids:
			out.append(id)
	return out


## Skills a class knows, in slot order. v0.2's skills are "legacy" now (their effects are reused by class skills).
static func for_class(cls: String) -> Array[SkillData]:
	load_all()
	var out: Array[SkillData] = []
	for id in default_loadout(cls):
		if _by_id.has(id):
			out.append(_by_id[id])
	return out
