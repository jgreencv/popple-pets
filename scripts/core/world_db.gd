class_name WorldDB
extends RefCounted
## v0.6 environment: the Hunto world data (pure, no nodes). Loads a world folder:
##   hunto.json (region graph: areas, links, routes, camera), areas/<id>.json, prop_kit.json, palettes.json
## and answers graph, travel and requirement questions. `validate()` runs the PLAN section 5 data checks.
## Runtime reads `WorldDB.shared()` (res://data/world/ by default; tests and shots may point `root` elsewhere).

const DEFAULT_ROOT := "res://data/world/"
const FIXTURE_ROOT := "res://tests/fixtures/world/"
const MAX_W := 240
const MAX_H := 120
const MAX_PROPS := 900
const MAX_LIT := 48  ## data cap only: the Lighting autoload budgets what is lit on screen (halo fallback for cut lights)
const OPEN_ALL_FLAG := "env_open_all"  ## test override: every exit requirement passes
const FLY_OPEN_FLAG := "env_fly_closed"  ## flying between towns is open in this build unless this flag is set
const DOJO_TOWNS := {"tide": "suiren", "mist_temple": "kirimori", "kiln_court": "hanyao", "lantern_river": "town_10"}

static var root := DEFAULT_ROOT
static var _shared: WorldDB

var dir := ""
var region: Dictionary = {}
var areas: Dictionary = {}  ## id -> area file
var kit: Dictionary = {}  ## kit id -> entry
var palettes: Dictionary = {}
var load_errors: PackedStringArray = []
var _meta: Dictionary = {}  ## id -> hunto.json areas[] entry
var _layouts: Dictionary = {}


## The world the game runs on (cached). Empty (no areas) when the folder has no hunto.json.
static func shared() -> WorldDB:
	if _shared == null:
		_shared = load_dir(root)
	return _shared


static func reset(p_root: String = "") -> void:
	if p_root != "":
		root = p_root
	_shared = null


static func has_data(p_dir: String) -> bool:
	return FileAccess.file_exists(p_dir.path_join("hunto.json"))


static func load_dir(p_dir: String) -> WorldDB:
	var db := WorldDB.new()
	db.dir = p_dir
	if not has_data(p_dir):
		return db
	db.region = _json(p_dir.path_join("hunto.json"), db.load_errors)
	var pk: Dictionary = _json(p_dir.path_join("prop_kit.json"), db.load_errors)
	db.kit = pk.get("props", {}) if pk.get("props") is Dictionary else {}
	db.palettes = _json(p_dir.path_join("palettes.json"), db.load_errors)
	for a in db.region.get("areas", []):
		if not a is Dictionary or String(a.get("id", "")) == "":
			continue
		var id := String(a["id"])
		db._meta[id] = a
		var path := p_dir.path_join("areas").path_join(id + ".json")
		if FileAccess.file_exists(path):
			var ad := _json(path, db.load_errors)
			if not ad.is_empty():
				db.areas[id] = ad
		else:
			db.load_errors.append("area file missing: %s" % path)
	return db


static func _json(path: String, errs: PackedStringArray) -> Dictionary:
	if not FileAccess.file_exists(path):
		errs.append("missing: %s" % path)
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if v is Dictionary:
		return v
	errs.append("does not parse: %s" % path)
	return {}


# ---------- lookups ----------

func is_empty() -> bool:
	return areas.is_empty()


func has_area(id: String) -> bool:
	return areas.has(id)


func area(id: String) -> Dictionary:
	return areas.get(id, {})


func meta(id: String) -> Dictionary:
	return _meta.get(id, {})


## Area ids in hunto.json order.
func area_ids() -> Array:
	var out: Array = []
	for a in region.get("areas", []):
		if a is Dictionary and areas.has(String(a.get("id", ""))):
			out.append(String(a["id"]))
	return out


## Town area ids sorted by `order`.
func town_ids() -> Array:
	var towns: Array = []
	for a in region.get("areas", []):
		if a is Dictionary and String(a.get("kind", "")) == "town":
			towns.append(a)
	towns.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x.get("order", 99)) < int(y.get("order", 99)))
	return towns.map(func(x: Dictionary) -> String: return String(x["id"]))


func display_name(id: String) -> String:
	var m := meta(id)
	if m.has("name"):
		return String(m["name"])
	return id.capitalize() if id != "" else "Suiren"


## The town an area belongs to (its `town` key; a town is its own; a road has none).
func town_of(id: String) -> String:
	var m := meta(id)
	if m.has("town"):
		return String(m["town"])
	return id if String(m.get("kind", "town")) == "town" else ""


func is_scene_backed(id: String) -> bool:
	return String(area(id).get("scene", "")) != ""


func scene_of(id: String) -> String:
	return String(area(id).get("scene", ""))


func size_cells(id: String) -> Vector2i:
	var s: Array = area(id).get("size", [60, 36])
	return Vector2i(int(s[0]), int(s[1]))


## The level band the data writes for an area (hunto.json `level`, else the area file's, else 3-5).
func data_band(id: String) -> Array:
	var l: Variant = meta(id).get("level", area(id).get("level", [3, 5]))
	return l if l is Array and (l as Array).size() >= 2 else [3, 5]


## True when levels follow Progression (hunto.json "levels": "progression"); otherwise the data's numbers are used.
func levels_follow_progression() -> bool:
	return String(region.get("levels", "data")) == "progression"


## The 1-based town index (data/regions.json order) an area's levels follow: a town its own, a road the lower of
## the two towns it joins. 0 when unknown.
func level_town_index(id: String) -> int:
	var m := meta(id)
	var t := town_of(id)
	if t != "":
		return Progression.town_index(t)
	var best := 0
	for j in m.get("joins", []):
		var i := Progression.town_index(String(j))
		if i > 0 and (best == 0 or i < best):
			best = i
	return best


## The level wild Popples sit around in an area: Progression.area_level of its town (the systems lane's curve).
func base_level(id: String) -> int:
	var i := level_town_index(id)
	if not levels_follow_progression() or i <= 0:
		var b := data_band(id)
		return int(round((float(b[0]) + float(b[1])) / 2.0))
	return Progression.area_level(i)


## The band shown on the arrival card and used for defaults: Progression's spread around the base level, or the
## data's own band.
func level_band(id: String) -> Array:
	if not levels_follow_progression() or level_town_index(id) <= 0:
		return data_band(id)
	var i := level_town_index(id)
	return [Progression.wild_level(i, 0.0), Progression.wild_level(i, 0.999)]


## The level of one wild or pack entry. With "levels": "progression" an explicit `level` only says weaker / even /
## stronger inside the data's band (so a designer's strong pack stays strong) and no level rolls Progression's spread;
## otherwise the explicit number is used as written (default: the low end of the band).
func spawn_level(id: String, entry: Dictionary, roll: float = 0.5) -> int:
	var i := level_town_index(id)
	if not levels_follow_progression() or i <= 0:
		return int(entry.get("level", data_band(id)[0]))
	if not entry.has("level"):
		return Progression.wild_level(i, roll)
	var b := data_band(id)
	var mid := (float(b[0]) + float(b[1])) / 2.0
	var off := clampi(int(round(float(entry["level"]) - mid)), -1, 1)
	return maxi(1, Progression.area_level(i) + off)


## The music theme key for an area (data/audio/music.json "themes"): `music_theme`, else "road" for roads, else "".
func music_theme(id: String) -> String:
	var m := meta(id)
	if m.has("music_theme"):
		return String(m["music_theme"])
	return "road" if String(m.get("kind", "")) == "road" else ""


func kit_entry(id: String) -> Dictionary:
	return kit.get(id, {})


func palette(id: String) -> Dictionary:
	var p: Variant = palettes.get(id, null)
	if p is Dictionary:
		return p
	return palettes.get("default", {}) if palettes.get("default") is Dictionary else {}


func palette_for_area(id: String) -> Dictionary:
	return palette(String(area(id).get("palette", id)))


## AreaLayout for an area (cached). Scene-backed Suiren uses the legacy layout; other scenes get an all-grass grid.
func layout(id: String) -> AreaLayout:
	if _layouts.has(id):
		return _layouts[id]
	var l: AreaLayout
	if is_scene_backed(id):
		if id == "suiren":
			l = AreaLayout.suiren_legacy()
		else:
			l = AreaLayout.new()
			var s := size_cells(id)
			l.setup(s.x, s.y, "g")
	else:
		l = AreaLayout.build(area(id))
	_layouts[id] = l
	return l


## Camera zoom for the field: per-area `camera_zoom`, else hunto.json camera.zoom, else 1.0.
func camera_zoom(id: String) -> float:
	var a := area(id)
	if a.has("camera_zoom"):
		return clampf(float(a["camera_zoom"]), 0.3, 2.0)
	var c: Variant = region.get("camera", {})
	return clampf(float((c as Dictionary).get("zoom", 1.0)), 0.3, 2.0) if c is Dictionary else 1.0


## Camera zoom while flying (hunto.json camera.fly_zoom, else 0.9 x the field zoom) and the default vista pull.
func fly_zoom(id: String) -> float:
	var c: Variant = region.get("camera", {})
	if c is Dictionary and (c as Dictionary).has("fly_zoom"):
		return clampf(float(c["fly_zoom"]), 0.3, 2.0)
	return camera_zoom(id) * 0.9


func vista_zoom() -> float:
	var c: Variant = region.get("camera", {})
	return clampf(float((c as Dictionary).get("vista_zoom", 0.5)), 0.3, 1.0) if c is Dictionary else 0.5


func combat_zoom(id: String) -> float:
	var a := area(id)
	if a.has("combat_zoom"):
		return float(a["combat_zoom"])
	var c: Variant = region.get("camera", {})
	return float((c as Dictionary).get("combat_zoom", camera_zoom(id))) if c is Dictionary else camera_zoom(id)


func find_exit(area_id: String, exit_id: String) -> Dictionary:
	for e in area(area_id).get("exits", []):
		if e is Dictionary and String(e.get("id", "")) == exit_id:
			return e
	return {}


static func split_end(s: String) -> Array:
	var i := s.find(":")
	return [s.substr(0, i), s.substr(i + 1)] if i > 0 else [s, ""]


## The link that touches area:exit (or {}), with the far end as "to_area"/"to_exit".
func link_of(area_id: String, exit_id: String) -> Dictionary:
	var key := "%s:%s" % [area_id, exit_id]
	for l in region.get("links", []):
		if not l is Dictionary:
			continue
		var other := ""
		if String(l.get("a", "")) == key:
			other = String(l.get("b", ""))
		elif String(l.get("b", "")) == key:
			other = String(l.get("a", ""))
		if other != "":
			var e := split_end(other)
			var out: Dictionary = (l as Dictionary).duplicate()
			out["to_area"] = e[0]
			out["to_exit"] = e[1]
			return out
	return {}


## Where an exit leads: {area, entry, spawn (cells), mode, requires, locked_text}. {} when unlinked.
func travel_target(area_id: String, exit_id: String) -> Dictionary:
	var l := link_of(area_id, exit_id)
	if l.is_empty():
		return {}
	var req: Dictionary = (l.get("requires", {}) as Dictionary).duplicate(true) if l.get("requires") is Dictionary else {}
	var ex := find_exit(area_id, exit_id)
	if ex.get("requires") is Dictionary:
		for k in ex["requires"]:
			req[k] = ex["requires"][k]
	return {"area": l["to_area"], "entry": l["to_exit"], "spawn": entry_cell(l["to_area"], l["to_exit"]),
		"mode": String(l.get("mode", "walk")), "requires": req,
		"locked_text": String(ex.get("locked_text", l.get("locked_text", "The way is closed for now.")))}


## The cell you arrive at for an entry id: an exit's spawn, "launch" / "dock" (first one), a named point, "spawn".
## Vector2(-1, -1) when unknown (the world then uses its own spawn marker).
func entry_cell(area_id: String, entry_id: String) -> Vector2:
	var a := area(area_id)
	if a.is_empty():
		return Vector2(-1, -1)
	var ex := find_exit(area_id, entry_id)
	if ex.get("spawn") is Array:
		return Vector2(float(ex["spawn"][0]), float(ex["spawn"][1]))
	var pts: Dictionary = a.get("points", {}) if a.get("points") is Dictionary else {}
	if entry_id == "launch" or entry_id == "dock":
		var lst: Array = a.get("launch" if entry_id == "launch" else "docks", [])
		if not lst.is_empty() and lst[0] is Dictionary and lst[0].get("at") is Array:
			return Vector2(float(lst[0]["at"][0]), float(lst[0]["at"][1]))
	if pts.get(entry_id) is Array:
		return Vector2(float(pts[entry_id][0]), float(pts[entry_id][1]))
	if pts.get("spawn") is Array and not is_scene_backed(area_id):
		return Vector2(float(pts["spawn"][0]), float(pts["spawn"][1]))
	return Vector2(-1, -1)


## Requirements: flags (all), flags_any (any one), dojos (all beaten). The env_open_all flag passes everything.
## A dojo that is not built yet (data/regions.json status other than "built") counts as beaten, so a town behind
## it is not a dead end before the dojo farm ships it. `built` overrides the built list (tests); null reads regions.json.
static func requires_met(req: Variant, flags: PackedStringArray, dojos: PackedStringArray, built: Variant = null) -> bool:
	if not req is Dictionary or flags.has(OPEN_ALL_FLAG):
		return true
	var r: Dictionary = req
	for f in r.get("flags", []):
		if not flags.has(String(f)):
			return false
	var any: Array = r.get("flags_any", [])
	if not any.is_empty():
		var ok := false
		for f in any:
			ok = ok or flags.has(String(f))
		if not ok:
			return false
	var need: Array = r.get("dojos", [])
	if not need.is_empty():
		var built_ids: Array = built if built is Array else built_dojos()
		for d in need:
			if not dojos.has(String(d)) and built_ids.has(String(d)):
				return false
	return true


## Dojo ids whose status in data/regions.json is "built" (any region).
static func built_dojos() -> Array:
	var out: Array = []
	for rg in Regions.all():
		if not rg is Dictionary:
			continue
		for d in (rg as Dictionary).get("dojos", []):
			if d is Dictionary and String(d.get("status", "")) == "built":
				out.append(String(d.get("id", "")))
	return out


## Areas reachable from `start` by links of the given modes (requirements ignored).
func reachable_from(start: String, modes: Array = ["walk"]) -> Array:
	var seen := {start: true}
	var q: Array = [start]
	while not q.is_empty():
		var cur: String = q.pop_front()
		for l in region.get("links", []):
			if not l is Dictionary or not modes.has(String(l.get("mode", "walk"))):
				continue
			var a: String = split_end(String(l.get("a", "")))[0]
			var b: String = split_end(String(l.get("b", "")))[0]
			for pair in [[a, b], [b, a]]:
				if pair[0] == cur and not seen.has(pair[1]):
					seen[pair[1]] = true
					q.append(pair[1])
	return seen.keys()


func routes() -> Array:
	return region.get("routes", [])


## Stops of routes of a mode that `seen` areas can use (each stop needs to be seen).
func route_stops(mode: String, seen: PackedStringArray, flags: PackedStringArray, dojos: PackedStringArray, built: Variant = null) -> Array:
	var out: Array = []
	for r in routes():
		if not r is Dictionary or String(r.get("mode", "")) != mode:
			continue
		if not requires_met(r.get("requires", {}), flags, dojos, built):
			continue
		for s in r.get("stops", []):
			if seen.has(String(s)) and not out.has(String(s)) and has_area(String(s)):
				out.append(String(s))
	return out


## Arenas (combat-ready open fields) as [{id, rect (world units)}].
func arenas(id: String) -> Array:
	var out: Array = []
	for a in area(id).get("arenas", []):
		if a is Dictionary and a.get("rect") is Array:
			out.append({"id": String(a.get("id", "")), "rect": AreaLayout.rect_px(a["rect"])})
	return out


# ---------- validation (PLAN section 5) ----------

## Returns a list of problems ("" free). opts: harvest (harvest.json Dictionary), species (Callable id -> bool),
## towns (regions.json town ids, for the full-data checks), full (bool: the real Hunto set, not a fixture).
func validate(opts: Dictionary = {}) -> PackedStringArray:
	var errs: PackedStringArray = load_errors.duplicate()
	var full := bool(opts.get("full", false))
	var species: Callable = opts.get("species", Callable())
	var harvest: Dictionary = opts.get("harvest", {})
	var sites: Dictionary = {}
	for s in harvest.get("sites", []):
		if s is Dictionary:
			sites[String(s.get("id", ""))] = s
	if full:
		var towns: Array = opts.get("towns", [])
		var mine := town_ids()
		if mine != towns:
			errs.append("towns in hunto.json %s do not match regions.json %s" % [mine, towns])
		var reach := reachable_from("suiren")
		for t in towns:
			if not reach.has(t):
				errs.append("town %s is not reachable on foot from suiren" % t)
	for l in region.get("links", []):
		if not l is Dictionary:
			continue
		for end in [String(l.get("a", "")), String(l.get("b", ""))]:
			var e := split_end(end)
			if not has_area(e[0]) or find_exit(e[0], e[1]).is_empty():
				errs.append("link end %s has no exit" % end)
	var node_count := {}
	for id in area_ids():
		errs.append_array(_validate_area(id, species, sites, node_count))
	if full:
		for sid in sites:
			if int(node_count.get(sid, 0)) != 1:
				errs.append("harvest site %s has %d nodes (want 1)" % [sid, int(node_count.get(sid, 0))])
	return errs


func _validate_area(id: String, species: Callable, sites: Dictionary, node_count: Dictionary) -> PackedStringArray:
	var errs: PackedStringArray = []
	var a := area(id)
	var sz := size_cells(id)
	if sz.x > MAX_W or sz.y > MAX_H or sz.x < 8 or sz.y < 8:
		errs.append("%s: size %s out of limits" % [id, sz])
	var lay := layout(id)
	var scene := is_scene_backed(id)
	# kit ids, prop count, lit props
	var n_props := 0
	var lit := 0
	for p in a.get("props", []):
		if p is Dictionary:
			n_props += 1
			var k := String(p.get("kit", ""))
			if not kit.has(k):
				errs.append("%s: prop kit %s missing" % [id, k])
			elif kit[k].get("light") is Dictionary:
				lit += 1
	for s in a.get("scatter", []):
		if s is Dictionary:
			n_props += int(s.get("count", 0))
			var ks: Variant = s.get("kit", [])
			for k in (ks if ks is Array else [ks]):
				if not kit.has(String(k)):
					errs.append("%s: scatter kit %s missing" % [id, k])
	for group in ["exits", "harvest_nodes"]:
		for e in a.get(group, []):
			if e is Dictionary and String(e.get("kit", "")) != "" and not kit.has(String(e["kit"])):
				errs.append("%s: %s kit %s missing" % [id, group, e["kit"]])
	if n_props > MAX_PROPS:
		errs.append("%s: %d props (max %d)" % [id, n_props, MAX_PROPS])
	if lit > MAX_LIT:
		errs.append("%s: %d lit props (max %d)" % [id, lit, MAX_LIT])
	# species
	if species.is_valid():
		for wd in a.get("wilds", []):
			if wd is Dictionary and not species.call(String(wd.get("species", ""))):
				errs.append("%s: wild species %s missing" % [id, wd.get("species", "")])
		for pk in a.get("packs", []):
			if pk is Dictionary:
				for sp in pk.get("species", []):
					if not species.call(String(sp)):
						errs.append("%s: pack species %s missing" % [id, sp])
	# exits: spawn outside every exit rect and on the right ground; entries share one walk component
	var exits: Array = a.get("exits", [])
	var rects: Array = []
	for e in exits:
		if e is Dictionary and e.get("rect") is Array:
			var r: Array = e["rect"]
			rects.append(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
	var walk_entries: Array[Vector2i] = []
	for e in exits:
		if not e is Dictionary:
			continue
		var eid := String(e.get("id", ""))
		if not e.get("spawn") is Array:
			errs.append("%s: exit %s has no spawn" % [id, eid])
			continue
		var c := AreaLayout.cell_of(e["spawn"])
		for r in rects:
			if (r as Rect2i).has_point(c):
				errs.append("%s: exit %s spawn %s lies inside an exit rect" % [id, eid, c])
		var mode := String(link_of(id, eid).get("mode", "walk"))
		if mode == "swim":
			if not lay.swimmable(c.x, c.y):
				errs.append("%s: swim exit %s spawn %s is not water" % [id, eid, c])
		elif mode == "walk":
			if not lay.walkable(c.x, c.y):
				errs.append("%s: exit %s spawn %s is not walkable (%s)" % [id, eid, c, lay.code_at(c.x, c.y)])
			else:
				walk_entries.append(c)
	if walk_entries.is_empty():
		var sp: Variant = (a.get("points", {}) as Dictionary).get("spawn") if a.get("points") is Dictionary else null
		if sp is Array:
			walk_entries.append(AreaLayout.cell_of(sp))
		elif scene and id == "suiren":
			walk_entries.append(Vector2i(8, 10))  # PlayerSpawn
	if walk_entries.is_empty():
		return errs
	var fl := lay.flood(walk_entries[0])
	for c in walk_entries:
		if not lay.reached(fl, c):
			errs.append("%s: entry %s cannot be reached on foot from %s" % [id, c, walk_entries[0]])
	var spots: Array = []  # [label, at]
	for d in a.get("doors", []):
		if d is Dictionary:
			spots.append(["door " + String(d.get("id", "")), d.get("at")])
			var dj := String(d.get("dojo", ""))
			if dj != "" and String(DOJO_TOWNS.get(dj, "")) != id:
				errs.append("%s: dojo door %s belongs in %s" % [id, dj, DOJO_TOWNS.get(dj, "no town")])
	for hn in a.get("harvest_nodes", []):
		if hn is Dictionary:
			spots.append(["harvest node " + String(hn.get("site", "")), hn.get("at")])
			var sid := String(hn.get("site", ""))
			node_count[sid] = int(node_count.get(sid, 0)) + 1
			if not sites.is_empty():
				if not sites.has(sid):
					errs.append("%s: harvest site %s not in harvest.json" % [id, sid])
				elif String(sites[sid].get("town", "")) != town_of(id):
					errs.append("%s: harvest site %s is in town %s" % [id, sid, sites[sid].get("town", "")])
	for l in a.get("launch", []):
		if l is Dictionary:
			spots.append(["launch deck", l.get("at")])
	if a.get("points") is Dictionary:
		for k in a["points"]:
			spots.append(["point " + String(k), a["points"][k]])
	for s in spots:
		var c := AreaLayout.cell_of(s[1])
		if not lay.walkable(c.x, c.y):
			errs.append("%s: %s at %s is not walkable (%s)" % [id, s[0], c, lay.code_at(c.x, c.y)])
		elif not lay.reached(fl, c):
			errs.append("%s: %s at %s cannot be reached on foot" % [id, s[0], c])
	for d in a.get("docks", []):
		if d is Dictionary:
			var c := AreaLayout.cell_of(d.get("at"))
			var wet := false
			for yy in range(c.y - 2, c.y + 3):
				for xx in range(c.x - 2, c.x + 3):
					wet = wet or lay.kind_at(xx, yy) == "water"
			if not wet:
				errs.append("%s: dock at %s has no water within 2 cells" % [id, c])
	return errs
