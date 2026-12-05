class_name AreaRules
extends RefCounted
## v0.6 environment: pure rules for AreaRuntime (no nodes, no autoloads, so the core tests can call them):
## the zoom handed to CombatCam, an area's Lighting mood, the story road out of Suiren.

const MOODS := ["dawn", "day", "dusk", "night", "dojo_day", "dojo_interior"]


## Our data zoom for CombatCam (a world meta "combat_camera" overrides data/combat_feel.json key by key):
## explore_zoom = hunto.json camera.zoom or the area's camera_zoom. combat_zoom only when the area sets its own
## (combat_zoom, or camera_zoom scaled by CombatCam's own combat / explore ratio); otherwise the combat farm's.
static func camera_meta(db: WorldDB, aid: String) -> Dictionary:
	var a := db.area(aid)
	var out := {"explore_zoom": db.camera_zoom(aid)}
	if a.has("combat_zoom"):
		out["combat_zoom"] = float(a["combat_zoom"])
	elif a.has("camera_zoom"):
		var cf := CombatFeel.camera_params(aid)
		var ratio := CombatFeel.num(cf, "combat_zoom", 0.6) / maxf(0.01, CombatFeel.num(cf, "explore_zoom", 0.75))
		out["combat_zoom"] = snappedf(db.camera_zoom(aid) * ratio, 0.01)
	return out


## The Lighting mood for an area's `time` (dawn / day / dusk / night, or an hour 0-24); dusk by default.
static func mood_of(area: Dictionary) -> String:
	var t: Variant = area.get("time", "dusk")
	if t is float or t is int:
		return ""
	return String(t) if MOODS.has(String(t)) else "dusk"


## The story owns the road out of Suiren: closed until StoryAct1.road_open (the Hollows run-in); env_open_all wins.
static func road_blocked(from_area: String, to_area: String, flags: PackedStringArray) -> bool:
	return from_area == "suiren" and to_area != "suiren" and not flags.has(WorldDB.OPEN_ALL_FLAG) \
		and not StoryAct1.road_open(flags)


## Arenas smaller than the combat view (world px = CombatCam.view_size() / combat zoom), for notes and tests:
## [{area, id, size (cells), view (cells)}].
static func small_arenas(db: WorldDB, view_px: Vector2, combat_zoom: float) -> Array:
	var out: Array = []
	var v := view_px / maxf(0.05, combat_zoom) / 32.0
	for id in db.area_ids():
		for ar in db.arenas(id):
			var sz: Vector2 = (ar["rect"] as Rect2).size / 32.0
			if sz.x < v.x or sz.y < v.y:
				out.append({"area": id, "id": String(ar.get("id", "")), "size": sz, "view": v})
	return out
