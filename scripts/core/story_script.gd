class_name StoryScript
extends RefCounted
## v0.6 story lane: the Act 1 script as data (data/story/act1.json; format in docs/changes/v06-story.md).
## Pure data and lookups, no nodes. Other lanes read town arrival beats and dojo master lines from here:
##   StoryScript.town_arrival("kirimori", Game.hero_name, "Kirimori")  -> [[speaker, text], ...]
##   StoryScript.dojo_lines("mist_temple", "pre", Game.hero_name)      -> [[speaker, text], ...]
##   StoryScript.ren_lines("hanyao_roof", Game.hero_name, "Froggle")
## Each beat has a once-only flag helper (arrival_flag, dojo_flag, ren_flag) for Game.flags.

const PATH := "res://data/story/act1.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


static func section(key: String) -> Dictionary:
	var v: Variant = data().get(key, {})
	return v if v is Dictionary else {}


static func opening(key: String) -> Dictionary:
	var v: Variant = section("opening").get(key, {})
	return v if v is Dictionary else {}


## Fill {hero}, {town} and {popple} in one string.
static func fill(text: String, hero_name: String, town_name := "", popple_name := "") -> String:
	var t := text.replace("{hero}", hero_name)
	if town_name != "":
		t = t.replace("{town}", town_name)
	if popple_name != "":
		t = t.replace("{popple}", popple_name)
	return t


## [[speaker, text], ...] with placeholders filled. Accepts plain strings too (speaker "").
static func fill_lines(raw: Variant, hero_name: String, town_name := "", popple_name := "") -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	for l in raw:
		if l is Array and (l as Array).size() >= 2:
			out.append([String(l[0]), fill(String(l[1]), hero_name, town_name, popple_name)])
		else:
			out.append(["", fill(String(l), hero_name, town_name, popple_name)])
	return out


static func _find(list_key: String, id: String) -> Dictionary:
	for e in data().get(list_key, []):
		if e is Dictionary and String(e.get("id", "")) == id:
			return e
	return {}


static func towns() -> Array:
	return data().get("towns", [])


static func town(id: String) -> Dictionary:
	return _find("towns", id)


## The town's display name: the caller's (from the world lane's data) or the working name here.
static func town_name(id: String) -> String:
	return String(town(id).get("working_name", id.capitalize()))


static func town_arrival(id: String, hero_name: String, display_name := "") -> Array:
	return fill_lines(town(id).get("arrival", []), hero_name, display_name if display_name != "" else town_name(id))


static func arrival_flag(id: String) -> String:
	return String(section("flags").get("arrival_prefix", "act1_arrive_")) + id


static func dojos() -> Array:
	return data().get("dojos", [])


static func dojo(id: String) -> Dictionary:
	return _find("dojos", id)


## `which`: "pre" (before the fight) or "post" (after a win).
static func dojo_lines(id: String, which: String, hero_name: String) -> Array:
	return fill_lines(dojo(id).get(which, []), hero_name)


static func dojo_flag(id: String, which: String) -> String:
	var key := "dojo_post_prefix" if which == "post" else "dojo_pre_prefix"
	return String(section("flags").get(key, "act1_dojo_%s_" % which)) + id


static func ren_appearances() -> Array:
	return data().get("ren", [])


static func ren_lines(id: String, hero_name: String, popple_name := "your Popple") -> Array:
	return fill_lines(_find("ren", id).get("lines", []), hero_name, "", popple_name)


static func ren_flag(id: String) -> String:
	return String(section("flags").get("ren_prefix", "act1_ren_")) + id


static func keep_visit(id: String) -> Dictionary:
	return _find("keep_visits", id)


static func beats() -> Array:
	return data().get("beats", [])


## Default hero name for a hero id ("boy" -> Zeke, "girl" -> Mika).
static func default_name(hero_id: String) -> String:
	var d: Variant = section("names").get("hero_default", {})
	return String((d as Dictionary).get(hero_id, "Zeke")) if d is Dictionary else "Zeke"


static func name_presets(hero_id: String) -> Array:
	var d: Variant = section("names").get("name_presets", {})
	var v: Variant = (d as Dictionary).get(hero_id, []) if d is Dictionary else []
	return v if v is Array else []


## A player-typed name made safe for the HUD and dialogue: trimmed, single spaces, at most 10 characters,
## letters / digits / space / - / ' only. Empty falls back to the hero's default.
const NAME_MAX := 10
static func clean_name(raw: String, hero_id: String) -> String:
	var out := ""
	var last_space := true
	for ch in raw.strip_edges():
		var ok := (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "-" or ch == "'"
		if ch == " ":
			if not last_space:
				out += " "
			last_space = true
		elif ok:
			out += ch
			last_space = false
		if out.length() >= NAME_MAX:
			break
	out = out.strip_edges()
	return out if out != "" else default_name(hero_id)
