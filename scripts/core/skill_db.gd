class_name SkillDB
extends RefCounted
## Loads every SkillData in data/skills/. Classes learn skills by `hero_class`.

const DIR := "res://data/skills/"
const DEFAULT_LOADOUT := {
	"swordsman": [&"rising_cut", &"tide_guard", &"banner_shout"],
	"wizard": [&"ember_orb", &"mist_step", &"ink_bind"],
}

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


## Skills a class knows, in a stable order (default loadout first).
static func for_class(cls: String) -> Array[SkillData]:
	load_all()
	var out: Array[SkillData] = []
	for id in DEFAULT_LOADOUT.get(cls, []):
		if _by_id.has(id):
			out.append(_by_id[id])
	var rest: Array = _by_id.values().filter(func(s: SkillData) -> bool: return s.hero_class == cls and not out.has(s))
	rest.sort_custom(func(a: SkillData, b: SkillData) -> bool: return String(a.id) < String(b.id))
	for s in rest:
		out.append(s)
	return out
