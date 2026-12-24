class_name TBRules
extends RefCounted
## Turn-based HD-2D battle rules with no nodes: the board, MP moves with a per-unit Jump (FFTA), skill shapes,
## knockback off ledges and the CT turn order. Damage goes through the shared core (scripts/core/combat/).
## Line of sight reuses the dojo rules (scripts/core/tactics_rules.gd) through a TacticsMap copy of the board.

const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
const CT_FULL := 100
const BUMP := 0.05             ## of max HP when knocked into a wall or a unit


class Board:
	extends RefCounted
	var size := Vector2i.ZERO
	var heights := PackedInt32Array()
	var codes := PackedStringArray()   ## . floor  g grass  w shallows (2 MP)  s stone  # rock  ~ deep water
	var props: Array = []              ## [{key, cell}] decoration cards
	var snow := false                  ## a snowy board (the snowball fight)
	var map: TacticsMap

	static func from_dict(d: Dictionary) -> Board:
		var b := Board.new()
		b.snow = bool(d.get("snow", false))
		var hr: Array = d.get("height", [])
		var tr: Array = d.get("terrain", [])
		b.size = Vector2i(String(hr[0]).length(), hr.size())
		b.heights.resize(b.size.x * b.size.y)
		b.codes.resize(b.size.x * b.size.y)
		for y in b.size.y:
			for x in b.size.x:
				var hs := String(hr[y])
				var ts := String(tr[y]) if y < tr.size() else ""
				b.heights[y * b.size.x + x] = int(hs[x]) if x < hs.length() and hs[x].is_valid_int() else 0
				b.codes[y * b.size.x + x] = ts[x] if x < ts.length() else "g"
		b.props = d.get("props", [])
		b.map = TacticsMap.flat(b.size.x, b.size.y)
		for i in b.heights.size():
			b.map.heights[i] = b.heights[i]
			b.map.codes[i] = "#" if b.codes[i] == "#" else ("_" if b.codes[i] == "~" else ".")
		return b

	func in_bounds(c: Vector2i) -> bool:
		return c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y

	func height(c: Vector2i) -> int:
		return heights[c.y * size.x + c.x] if in_bounds(c) else 0

	func code(c: Vector2i) -> String:
		return codes[c.y * size.x + c.x] if in_bounds(c) else "#"

	func walkable(c: Vector2i) -> bool:
		return in_bounds(c) and not "#~".contains(code(c))

	func cost(c: Vector2i) -> int:
		return 2 if code(c) == "w" else 1

	func cells() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		for y in size.y:
			for x in size.x:
				out.append(Vector2i(x, y))
		return out


static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## Cells a unit can end on: {cell: MP spent}. Foes block, allies can be passed but not ended on.
## A step up or down more than `jump` levels is not possible (FFTA Jump).
static func reach(b: Board, from: Vector2i, mp: int, jump: int, foes: Dictionary, allies: Dictionary) -> Dictionary:
	var s := _search(b, from, mp, jump, foes)
	var out := {}
	for c in s["cost"]:
		if c != from and not allies.has(c) and not foes.has(c):
			out[c] = s["cost"][c]
	return out


static func path(b: Board, from: Vector2i, to: Vector2i, mp: int, jump: int, foes: Dictionary) -> Array[Vector2i]:
	var s := _search(b, from, mp, jump, foes)
	var out: Array[Vector2i] = []
	var prev: Dictionary = s["prev"]
	if not prev.has(to) or to == from:
		return out
	var cur := to
	while cur != from:
		out.push_front(cur)
		cur = prev[cur]
	return out


static func _search(b: Board, from: Vector2i, mp: int, jump: int, foes: Dictionary) -> Dictionary:
	var cost := {from: 0}
	var prev := {from: from}
	var open: Array[Vector2i] = [from]
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if int(cost[open[i]]) < int(cost[open[bi]]):
				bi = i
		var c: Vector2i = open[bi]
		open.remove_at(bi)
		for d in DIRS:
			var n := c + d
			if not b.walkable(n) or foes.has(n) or absi(b.height(n) - b.height(c)) > jump:
				continue
			var total := int(cost[c]) + b.cost(n)
			if total > mp:
				continue
			if not cost.has(n) or total < int(cost[n]):
				cost[n] = total
				prev[n] = c
				open.append(n)
	return {"cost": cost, "prev": prev}


## Can `skill` from `a` reach `t`? Melee needs the height step within 1 unless the skill ignores height (Leap).
## Ranged skills get +1 range from above and need sight (dojo rules).
static func can_target(b: Board, skill: Dictionary, a: Vector2i, t: Vector2i) -> bool:
	var r: Array = skill.get("range", [1, 1])
	var lo := int(r[0])
	var hi := int(r[1])
	var d := manhattan(a, t)
	if hi >= 2 and b.height(a) > b.height(t):
		hi += 1
	if d < lo or d > hi or not b.in_bounds(t):
		return false
	if hi <= 1 and not skill.get("ignore_height", false) and absi(b.height(a) - b.height(t)) > 1:
		return false
	if hi >= 2 and not skill.get("leap", false) and not skill.get("call", false):
		return TacticsRules.has_los(b.map, a, t)
	return true


static func target_cells(b: Board, skill: Dictionary, a: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in b.cells():
		if c == a and int((skill.get("range", [1, 1]) as Array)[0]) > 0:
			continue
		if can_target(b, skill, a, c):
			out.append(c)
	return out


## Every cell a skill or fusion covers when aimed from `a` at `t`.
static func shape_cells(b: Board, skill: Dictionary, a: Vector2i, t: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dir := _dir(a, t)
	match String(skill.get("shape", skill.get("kind", "single"))):
		"line":
			var n := int(skill.get("length", (skill.get("range", [1, 3]) as Array)[1]))
			var c := a
			for i in n:
				c += dir
				if not b.in_bounds(c) or b.code(c) == "#":
					break
				out.append(c)
		"arc":
			var side := Vector2i(dir.y, dir.x)
			for c in [t, t + side, t - side]:
				if b.in_bounds(c):
					out.append(c)
		"cross":
			out.append(t)
			for d in DIRS:
				if b.in_bounds(t + d):
					out.append(t + d)
		"ring", "burst":
			var rad := int(skill.get("radius", 1))
			var centre := t if int((skill.get("range", [1, 1]) as Array)[1]) > 0 else a
			for c in b.cells():
				if manhattan(c, centre) <= rad:
					out.append(c)
		_:
			out.append(t)
	return out


static func _dir(a: Vector2i, t: Vector2i) -> Vector2i:
	var d := t - a
	if d == Vector2i.ZERO:
		return Vector2i(0, 1)
	if absi(d.x) >= absi(d.y):
		return Vector2i(signi(d.x), 0)
	return Vector2i(0, signi(d.y))


static func facing_from(a: Vector2i, t: Vector2i) -> Vector2i:
	return _dir(a, t)


## Knock a unit `n` cells along `dir`. Stops at walls, deep water and units (a bump), climbs nothing higher than
## the cell it stands on, and drops off ledges. Returns {to, fell (levels dropped), bumped, path}.
static func knock(b: Board, from: Vector2i, dir: Vector2i, n: int, occupied: Dictionary) -> Dictionary:
	var cur := from
	var pathv: Array[Vector2i] = []
	var bumped := false
	for i in n:
		var nx := cur + dir
		if not b.walkable(nx) or occupied.has(nx) or b.height(nx) > b.height(cur):
			bumped = true
			break
		cur = nx
		pathv.append(cur)
	return {"to": cur, "fell": maxi(0, b.height(from) - b.height(cur)), "bumped": bumped, "path": pathv}


## Fall damage fraction of max HP for dropping `levels`: the dojo rule (data/dojos/_rules.json "fall"), 6% per level
## once the drop is 2 levels or more. Jump decides where a unit may walk, not whether a knockback hurts.
static func fall_frac(levels: int) -> float:
	return TacticsRules.fall_pct(levels)


## FFTA-style CT: every tick each unit gains its speed / 5; the first to 100 acts. Returns the next `count` turns
## as unit indices without changing `ct` (a copy is simulated).
static func preview(ct: Array, speeds: Array, alive: Array, count: int) -> Array:
	var c := ct.duplicate()
	var out: Array = []
	var guard := 0
	while out.size() < count and guard < 4000:
		guard += 1
		var best := -1
		for i in c.size():
			if alive[i] and float(c[i]) >= CT_FULL and (best < 0 or float(c[i]) > float(c[best])):
				best = i
		if best >= 0:
			out.append(best)
			c[best] = float(c[best]) - CT_FULL
			continue
		for i in c.size():
			if alive[i]:
				c[i] = float(c[i]) + float(speeds[i]) / 5.0
	return out


## Advance the real CT until a unit is ready; returns its index.
static func next_turn(ct: Array, speeds: Array, alive: Array) -> int:
	var guard := 0
	while guard < 4000:
		guard += 1
		var best := -1
		for i in ct.size():
			if alive[i] and float(ct[i]) >= CT_FULL and (best < 0 or float(ct[i]) > float(ct[best])):
				best = i
		if best >= 0:
			return best
		for i in ct.size():
			if alive[i]:
				ct[i] = float(ct[i]) + float(speeds[i]) / 5.0
	return -1


## CT spent at the end of a turn (FFTA): moved and acted 100, one of them 80, neither 60.
static func ct_spent(moved: bool, acted: bool) -> int:
	if moved and acted:
		return 100
	if moved or acted:
		return 80
	return 60
