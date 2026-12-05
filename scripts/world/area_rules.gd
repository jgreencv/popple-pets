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


## Data-built areas with no arena that holds the combat view at the area's own combat zoom (the area's combat_zoom /
## camera_zoom via camera_meta, else `combat_zoom`), and no smaller than `min_cells` (towns 50 x 28, roads 56 x 30):
## [{area, need (cells), best (cells)}]. Scene-backed areas (hand-built Suiren, 60 x 36) are skipped. Must be empty.
## Note on `view_px`: it is CombatCam.view_size() in world units at zoom 1. project.godot stretches canvas items x2, so
## a 16:9 window really gives 480 x 270 (25 x 14 cells at combat zoom 0.6); the fields are sized for 960 x 540
## (50 x 28 cells: zoom 0.3 today, or the day the stretch or the combat zoom changes).
static func areas_without_fight_field(db: WorldDB, view_px: Vector2, combat_zoom: float) -> Array:
	var out: Array = []
	for id in db.area_ids():
		if String(db.area(id).get("scene", "")) != "":
			continue
		var z := float(camera_meta(db, id).get("combat_zoom", combat_zoom))
		var need := (view_px / maxf(0.05, z) / 32.0).max(fight_field_min(id))
		var best := Vector2.ZERO
		var ok := false
		for ar in db.arenas(id):
			var sz: Vector2 = (ar["rect"] as Rect2).size / 32.0
			if sz.x * sz.y > best.x * best.y:
				best = sz
			ok = ok or (sz.x >= need.x and sz.y >= need.y)
		if not ok:
			out.append({"area": id, "need": need, "best": best})
	return out


## The smallest fight-width arena an area must have, in cells (tools/world/widen_arenas.py makes them).
static func fight_field_min(id: String) -> Vector2:
	return Vector2(56, 30) if id.begins_with("road_") else Vector2(50, 28)


## The cell itself when it is walkable, else the nearest walkable cell within `max_r` rings (a save made before a
## layout change can stand in what is now water or a wall); (-1, -1) when there is none.
static func safe_cell(lay: AreaLayout, c: Vector2i, max_r := 16) -> Vector2i:
	if lay == null or lay.walkable(c.x, c.y):
		return c
	var best := Vector2i(-1, -1)
	var best_d := INF
	for r in range(1, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r or not lay.walkable(c.x + dx, c.y + dy):
					continue
				var d := Vector2(dx, dy).length_squared()
				if d < best_d:
					best_d = d
					best = c + Vector2i(dx, dy)
		if best.x >= 0:
			return best
	return best
