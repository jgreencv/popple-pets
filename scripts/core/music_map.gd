class_name MusicMap
extends RefCounted
## v0.6 music lookup (pure data, tested in tests/core): reads data/audio/music.json and answers "which track?"
## for a scene, an area id (with a theme fallback), a battle type or an event. The Music autoload plays the answers.

const PATH := "res://data/audio/music.json"
const VOLUME_STEPS: Array[float] = [1.0, 0.8, 0.6, 0.4, 0.2]

var data: Dictionary = {}


static func load_map(path: String = PATH) -> MusicMap:
	var m := MusicMap.new()
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			m.data = parsed
	return m


func _section(key: String) -> Dictionary:
	var v: Variant = data.get(key, {})
	return v if v is Dictionary else {}


func track_ids() -> Array:
	return _section("tracks").keys()


func jingle_ids() -> Array:
	return _section("jingles").keys()


func has_track(id: String) -> bool:
	return _section("tracks").has(id)


func has_jingle(id: String) -> bool:
	return _section("jingles").has(id)


## res:// path of a track or jingle ("" when unknown).
func file_of(id: String) -> String:
	for sec in ["tracks", "jingles"]:
		var e: Variant = _section(sec).get(id)
		if e is Dictionary and String(e.get("file", "")) != "":
			return String(data.get("dir", "res://assets/audio/music/")) + String(e["file"])
	return ""


func display_name(id: String) -> String:
	for sec in ["tracks", "jingles"]:
		var e: Variant = _section(sec).get(id)
		if e is Dictionary:
			return String(e.get("name", id))
	return id


func jingle_duck_db(id: String) -> float:
	var e: Variant = _section("jingles").get(id)
	return float(e.get("duck_db", -14.0)) if e is Dictionary else -14.0


func theme_track(theme: String) -> String:
	var t := String(_section("themes").get(theme, ""))
	return t if has_track(t) else ""


## The track for an area id. Order: the area's own track, the area's theme, the theme the caller passes
## (the world data can carry its own `theme`), a prefix rule (road_3 > road), then the default. Never "".
func area_track(area_id: String, theme: String = "") -> String:
	var e: Variant = _section("areas").get(area_id)
	if e is Dictionary:
		var t := String(e.get("track", ""))
		if has_track(t):
			return t
		t = theme_track(String(e.get("theme", "")))
		if t != "":
			return t
	if theme != "":
		var t2 := theme_track(theme)
		if t2 != "":
			return t2
	var prefixes := _section("area_prefixes")
	for p: String in prefixes:
		if area_id == p or area_id.begins_with(p + "_"):
			var t3 := theme_track(String(prefixes[p]))
			if t3 != "":
				return t3
	return String(data.get("default_area_track", ""))


func battle_track(type: String) -> String:
	var t := String(_section("battles").get(type, ""))
	if has_track(t):
		return t
	return String(_section("battles").get("field", ""))


## {} when the event is unknown, else {"track": id} or {"jingle": id}.
func event(id: String) -> Dictionary:
	var e: Variant = _section("events").get(id)
	return e if e is Dictionary else {}


## What a scene plays: {} (leave the music alone), {"track": id}, {"area": default id, "field_combat": bool}
## or {"battle": type}. `scene_path` may be a res:// path or a bare name.
func scene(scene_path: String) -> Dictionary:
	var e: Variant = _section("scenes").get(scene_path.get_file().get_basename())
	if e is String:
		return {"track": e}
	return e if e is Dictionary else {}


## Options menu: the next volume step down, wrapping to full (100 > 80 > 60 > 40 > 20 > 100).
static func next_volume(v: float) -> float:
	for s in VOLUME_STEPS:
		if s < v - 0.01:
			return s
	return VOLUME_STEPS[0]


## A perceptual volume curve: the 0..1 option value to a linear gain (50% sounds about half as loud).
static func volume_gain(v: float) -> float:
	return clampf(v, 0.0, 1.0) ** 2.0


## Every problem in the map (missing files, dangling ids), for the core test. `exists` checks a res:// path.
func problems(exists: Callable, area_ids: Array = []) -> Array[String]:
	var out: Array[String] = []
	for id: String in track_ids() + jingle_ids():
		var f := file_of(id)
		if f == "" or not exists.call(f):
			out.append("missing file for %s (%s)" % [id, f])
	for theme: String in _section("themes"):
		if theme_track(theme) == "":
			out.append("theme %s points at an unknown track" % theme)
	for a: String in _section("areas").keys() + area_ids:
		if a.begins_with("_"):
			continue
		if not has_track(area_track(a)):
			out.append("area %s resolves to no track" % a)
	for b: String in _section("battles"):
		if not has_track(String(_section("battles")[b])):
			out.append("battle %s points at an unknown track" % b)
	for ev: String in _section("events"):
		if ev.begins_with("_"):
			continue
		var e := event(ev)
		if not (has_track(String(e.get("track", ""))) or has_jingle(String(e.get("jingle", "")))):
			out.append("event %s plays nothing" % ev)
	for sc: String in _section("scenes"):
		if sc.begins_with("_"):
			continue
		var s := scene(sc)
		var ok := has_track(String(s.get("track", ""))) or s.has("area") and has_track(area_track(String(s["area"]))) \
			or s.has("battle") and has_track(String(_section("battles").get(String(s["battle"]), "")))
		if not ok:
			out.append("scene %s plays nothing" % sc)
	return out
