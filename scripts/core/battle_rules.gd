class_name BattleRules
extends RefCounted
## Grid tactics rules that don't need nodes: turn order, movement range, reachability.

const BASE_MOVE := 3


## Sorts unit dictionaries/objects that expose `spd` (int) and `uid` (int), fastest first. Ties by uid.
static func turn_order(units: Array) -> Array:
	var out := units.duplicate()
	out.sort_custom(func(a, b) -> bool:
		if a.spd == b.spd:
			return a.uid < b.uid
		return a.spd > b.spd)
	return out


## Kaito's Popples for a party of n: 1 for 1-2, then about 0.6 per Popple (2 / 2 / 3 / 4 for 3-6).
static func rival_count(n: int) -> int:
	return clampi(int(round(n * 0.6)), 1, 4)


static func move_range(spd_value: int) -> int:
	return BASE_MOVE + Stats.move_bonus(spd_value)


static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## Breadth-first reachable cells within `steps`, not passing through `blocked` cells.
static func reachable(from: Vector2i, steps: int, size: Vector2i, blocked: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {from: 0}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		var dist: int = seen[c]
		if c != from:
			out.append(c)
		if dist >= steps:
			continue
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
				continue
			if seen.has(n) or blocked.has(n):
				continue
			seen[n] = dist + 1
			queue.append(n)
	return out


static func cells_in_range(from: Vector2i, r: int, size: Vector2i, min_r: int = 1) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			var c := Vector2i(x, y)
			var d := manhattan(from, c)
			if d >= maxi(1, min_r) and d <= r:
				out.append(c)
	return out
