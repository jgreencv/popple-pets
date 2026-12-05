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
	# v0.6 story: a gated visit (requires_dojo / requires_flag) whose need is met goes first, so the open visits
	# (first_rest, first_contract) never push a dojo's visit one dojo late; an unmet gate never blocks later visits.
	for gated in [true, false]:
		for v in visits():
			var id := String(v.get("id", ""))
			if id == "" or seen.has(id):
				continue
			if not (v.get("trigger", []) as Array).has(trigger):
				continue
			var dojo := String(v.get("requires_dojo", ""))
			var flag := String(v.get("requires_flag", ""))
			if (dojo != "" or flag != "") != gated:
				continue
			var after := String(v.get("after", ""))
			if after != "" and not seen.has(after):
				continue
			if dojo != "" and not dojos.has(dojo):
				continue
			if flag != "" and not flags.has(flag):
				continue
			return id
	return ""


## The visit's lore card as [title, body] ([] = none). The data format is a 2-item array; {title, body} is read too.
static func lore(id: String) -> Array:
	var l: Variant = visit(id).get("lore", [])
	if l is Dictionary:
		l = [String((l as Dictionary).get("title", "")), String((l as Dictionary).get("body", ""))]
	if l is Array and (l as Array).size() >= 2 and String(l[0]) != "":
		return [String(l[0]), String(l[1])]
	return []


## The visit's lines with {hero} filled in: [[speaker, text], ...].
## `key` "after_lines": the crossing's lines after "choose yourself".
static func lines(id: String, hero_name: String, key := "lines") -> Array:
	var out: Array = []
	for l in visit(id).get(key, []):
		out.append([String(l[0]), String(l[1]).replace("{hero}", hero_name)])
	return out
