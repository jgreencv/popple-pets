class_name DreamKeep
extends RefCounted
## v0.5 step 2: the Pale Keep, the dream world (data/dream_keep.json). Pure data and decisions, no nodes.
## Each visit fires once, in file order, when its trigger happens and its needs are met:
## "after" (an earlier visit seen) and "requires_dojo" (a dojo id in Game.dojos_beaten).

const PATH := "res://data/dream_keep.json"
const TRIGGERS := ["save", "sleep", "dojo", "boss", "intro"]  ## intro: the v0.5 crossing (StoryAct1), never from a save

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


static func visits() -> Array:
	return data().get("visits", [])


static func visit(id: String) -> Dictionary:
	for v in visits():
		if v.get("id", "") == id:
			return v
	return {}


## The next unseen visit for this trigger, or "" when the Keep has nothing new.
## v0.6: "requires_flag" (a Game.flags string, e.g. act1_hollows_met); callers without flags never get those visits.
static func next_visit(trigger: String, seen: PackedStringArray, dojos: PackedStringArray, flags: PackedStringArray = PackedStringArray()) -> String:
	for v in visits():
		var id := String(v.get("id", ""))
		if id == "" or seen.has(id):
			continue
		if not (v.get("trigger", []) as Array).has(trigger):
			continue
		var after := String(v.get("after", ""))
		if after != "" and not seen.has(after):
			continue
		var dojo := String(v.get("requires_dojo", ""))
		if dojo != "" and not dojos.has(dojo):
			continue
		var flag := String(v.get("requires_flag", ""))
		if flag != "" and not flags.has(flag):
			continue
		return id
	return ""


## The visit's lines with {hero} filled in: [[speaker, text], ...].
## `key` "after_lines": the crossing's lines after "choose yourself".
static func lines(id: String, hero_name: String, key := "lines") -> Array:
	var out: Array = []
	for l in visit(id).get(key, []):
		out.append([String(l[0]), String(l[1]).replace("{hero}", hero_name)])
	return out
