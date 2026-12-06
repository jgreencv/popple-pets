class_name TacticsMap
extends RefCounted
## v0.6 dojo battle map (DOJO-COMBAT-v0.6.md 2.5, 2.6, 5): a grid of cells, each with a height level (0-3) and a
## terrain code. Parsed from the two row arrays of a stage's "map" ({"height": [...], "terrain": [...]}).
## Cells are Vector2i(x, y): x is the column from the left (0, the player side), y is the row from the back (0).
## Pure data: no nodes, no autoloads.

const CODES := ".#_eVLiPscRutmS"
const IMPASSABLE := "#_LPR"
const BLOCKS_SIGHT := "#P"
const MAX_LEVEL := 3
const MAX_SIZE := Vector2i(10, 6)
const MIN_SIZE := Vector2i(6, 4)
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]

var size := Vector2i.ZERO
var heights := PackedInt32Array()
var codes := PackedStringArray()
var pillar_hits: Dictionary = {}  ## cell -> hits taken (frozen pillars shatter)
var errors := PackedStringArray()  ## parse problems (validate() repeats them)


static func flat(w: int, h: int) -> TacticsMap:
	var m := TacticsMap.new()
	m.size = Vector2i(w, h)
	m.heights.resize(w * h)
	m.heights.fill(0)
	m.codes.resize(w * h)
	m.codes.fill(".")
	return m


## From {"height": ["0011", ...], "terrain": ["..e.", ...]}. A bad shape is recorded in `errors` and padded with
## flat floor so the battle still has a board.
static func parse(d: Dictionary) -> TacticsMap:
	var hr: Array = d.get("height", [])
	var tr: Array = d.get("terrain", [])
	var rows := maxi(hr.size(), tr.size())
	var cols := 0
	for r in hr + tr:
		cols = maxi(cols, String(r).length())
	var m := flat(maxi(1, cols), maxi(1, rows))
	if hr.size() != tr.size():
		m.errors.append("height has %d rows, terrain has %d" % [hr.size(), tr.size()])
	for y in rows:
		var hs: String = String(hr[y]) if y < hr.size() else ""
		var ts: String = String(tr[y]) if y < tr.size() else ""
		if hs.length() != cols or ts.length() != cols:
			m.errors.append("row %d is not %d wide (height %d, terrain %d)" % [y, cols, hs.length(), ts.length()])
		for x in cols:
			var c := Vector2i(x, y)
			if x < hs.length():
				var ch := hs[x]
				if not ch.is_valid_int() or int(ch) < 0 or int(ch) > MAX_LEVEL:
					m.errors.append("height %s at %s is not 0-3" % [ch, c])
				else:
					m.heights[m._i(c)] = int(ch)
			if x < ts.length():
				var code := ts[x]
				if not CODES.contains(code):
					m.errors.append("unknown terrain '%s' at %s" % [code, c])
				else:
					m.codes[m._i(c)] = code
	return m


func _i(c: Vector2i) -> int:
	return c.y * size.x + c.x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y


func height(c: Vector2i) -> int:
	return heights[_i(c)] if in_bounds(c) else 0


func terrain(c: Vector2i) -> String:
	return codes[_i(c)] if in_bounds(c) else "#"


func walkable(c: Vector2i) -> bool:
	return in_bounds(c) and not IMPASSABLE.contains(terrain(c))


func blocks_sight(c: Vector2i) -> bool:
	return BLOCKS_SIGHT.contains(terrain(c))


func set_terrain(c: Vector2i, code: String) -> void:
	if in_bounds(c) and CODES.contains(code):
		codes[_i(c)] = code
		pillar_hits.erase(c)


## Raises (or lowers) a cell, clamped to 0..3. Returns the new level.
func raise(c: Vector2i, by: int = 1) -> int:
	if not in_bounds(c):
		return 0
	heights[_i(c)] = clampi(heights[_i(c)] + by, 0, MAX_LEVEL)
	return heights[_i(c)]


func cells_with(code: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			if codes[y * size.x + x] == code:
				out.append(Vector2i(x, y))
	return out


func all_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			out.append(Vector2i(x, y))
	return out


## The connected group of conductive plates ("c") that holds `c` (4-neighbour flood fill). Empty when `c` is no plate.
func plate_group(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if terrain(c) != "c":
		return out
	var seen := {c: true}
	var q: Array[Vector2i] = [c]
	while not q.is_empty():
		var cur: Vector2i = q.pop_front()
		out.append(cur)
		for d in DIRS:
			var n: Vector2i = cur + d
			if not seen.has(n) and terrain(n) == "c":
				seen[n] = true
				q.append(n)
	return out


## Plates touching a storm rod (any plate group next to the rod).
func rod_plates(rod: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in DIRS:
		for p in plate_group(rod + d):
			if not out.has(p):
				out.append(p)
	return out


func duplicate_map() -> TacticsMap:
	var m := TacticsMap.new()
	m.size = size
	m.heights = heights.duplicate()
	m.codes = codes.duplicate()
	return m


static func _cell(v: Variant) -> Vector2i:
	if v is Array and (v as Array).size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return Vector2i(-1, -1)


## The checks of DOJO-COMBAT-v0.6.md 5.3 for one stage. `db` is a SpeciesDB (or null to skip species checks),
## `band` = [min, max] enemy levels (empty to skip). Returns the problems found (empty = valid).
static func validate(stage: Dictionary, db: Object = null, band: Array = []) -> PackedStringArray:
	var out := PackedStringArray()
	var sid := String(stage.get("id", "?"))
	if not stage.get("map") is Dictionary:
		out.append("%s: no map" % sid)
		return out
	var m := parse(stage["map"])
	for e in m.errors:
		out.append("%s: %s" % [sid, e])
	if m.size.x > MAX_SIZE.x or m.size.y > MAX_SIZE.y or m.size.x < MIN_SIZE.x or m.size.y < MIN_SIZE.y:
		out.append("%s: map is %dx%d (allowed 6x4 to 10x6)" % [sid, m.size.x, m.size.y])
	var taken := {}
	var spawns: Array = stage.get("spawns", {}).get("player", [])
	if spawns.size() < 5:
		out.append("%s: needs at least 5 player spawns (has %d)" % [sid, spawns.size()])
	for s in spawns:
		var c := _cell(s)
		if not m.walkable(c):
			out.append("%s: player spawn %s is not walkable" % [sid, c])
		elif m.height(c) > 1:
			out.append("%s: player spawn %s is above level 1" % [sid, c])
		elif "eV".contains(m.terrain(c)):
			out.append("%s: player spawn %s is on a hazard" % [sid, c])
		if taken.has(c):
			out.append("%s: two starts on %s" % [sid, c])
		taken[c] = true
	var hero := _cell(spawns[0]) if not spawns.is_empty() else Vector2i(-1, -1)
	var bosses := 0
	for u in stage.get("units", []):
		var c := _cell(u.get("cell"))
		var kind := String(u.get("kind", "popple"))
		if kind == "boss":
			bosses += 1
		if kind != "trainer":
			var sp := String(u.get("species", ""))
			if db != null and not db.call("has", StringName(sp)):
				out.append("%s: unknown species '%s'" % [sid, sp])
		if not band.is_empty() and kind != "wild" and kind != "boss" and not u.get("master", false):
			var lv := int(u.get("level", 0))
			if lv < int(band[0]) or lv > int(band[1]):
				out.append("%s: %s level %d outside %d-%d" % [sid, u.get("name", u.get("species", "?")), lv, band[0], band[1]])
		if not m.walkable(c):
			out.append("%s: unit cell %s is not walkable" % [sid, c])
			continue
		if taken.has(c):
			out.append("%s: two starts on %s" % [sid, c])
		taken[c] = true
		if m.walkable(hero) and not TacticsRules.can_reach(m, hero, c):
			out.append("%s: %s at %s cannot be reached from the hero spawn" % [sid, u.get("name", u.get("species", "?")), c])
	if String(stage.get("kind", "")) == "boss" and bosses != 1:
		out.append("%s: a boss stage needs exactly one boss unit (has %d)" % [sid, bosses])
	var last := 2.0
	for ph in stage.get("phases", []):
		var hb := float(ph.get("hp_below", 0.0))
		if hb >= last or hb <= 0.0:
			out.append("%s: phase hp_below values must go down (%s)" % [sid, hb])
		last = hb
		for ev in ph.get("events", []):
			var cells: Array = (ev.get("cells", []) as Array).duplicate()
			for su in ev.get("units", []):
				cells.append(su.get("cell"))
				if db != null and not db.call("has", StringName(String(su.get("species", "")))):
					out.append("%s: unknown summon species '%s'" % [sid, su.get("species", "")])
			for cv in cells:
				if not m.in_bounds(_cell(cv)):
					out.append("%s: event cell %s is outside the map" % [sid, cv])
	return out


## Whole-file checks: shape, stages, every stage valid, the last stage of a dojo is the boss.
static func validate_dojo(d: Dictionary, db: Object = null) -> PackedStringArray:
	var out := PackedStringArray()
	var stages: Array = d.get("stages", [])
	if stages.is_empty():
		out.append("%s: no stages" % d.get("id", "?"))
		return out
	if String(d.get("kind", "dojo")) == "dojo" and String(stages[-1].get("kind", "")) != "boss":
		out.append("%s: the last stage must be the boss stage" % d.get("id", "?"))
	for s in stages:
		out.append_array(validate(s, db))
	return out
