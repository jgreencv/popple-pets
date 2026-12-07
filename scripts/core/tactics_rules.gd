class_name TacticsRules
extends RefCounted
## v0.6 dojo combat rules as pure functions (DOJO-COMBAT-v0.6.md section 2): AP / MP costs, movement with height,
## terrain cost and tackle, line of sight, range with the height bonus, pushes and falls, ice slides, terrain and
## glyph effects, statuses, hazard timers and boss phase breaks. Every number comes from data/dojos/_rules.json
## (defaults below when a key is missing). No nodes, no autoloads: the battle scene and the tests call these.
##
## Units are passed as plain dictionaries keyed by cell:
##   enemies: {cell: tackle weight (1, a boss 2)}  cells the mover cannot enter or pass
##   allies:  {cell: true}                          cells the mover may pass through but not stop on

const PATH := "res://data/dojos/_rules.json"
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
enum Aim { OK, OUT, SIGHT, HEIGHT }

static var _rules: Dictionary = {}


static func rules() -> Dictionary:
	if _rules.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		_rules = d if d is Dictionary else {"_missing": true}
	return _rules


## A number from the rules file: num("turn", "ap", 6).
static func num(section: String, key: String, def: float) -> float:
	var s: Variant = rules().get(section, {})
	return float(s.get(key, def)) if s is Dictionary else def


static func section(name: String) -> Dictionary:
	var s: Variant = rules().get(name, {})
	return s if s is Dictionary else {}


# ---------- turn budget ----------

static func base_ap() -> int:
	return int(num("turn", "ap", 6))


## MP from base SPD: 3, +1 per 25 base SPD above 50, max 5 (today's move range).
static func mp_for(base_spd: int) -> int:
	return clampi(int(num("turn", "mp_base", 3)) + Stats.move_bonus(base_spd), int(num("turn", "mp_base", 3)), int(num("turn", "mp_max", 5)))


## AP cost of an action kind: "attack", "popple_skill", "hero_skill" (uses sp_cost), "item", "contract", "end".
static func ap_cost(kind: String, sp_cost: int = 0) -> int:
	if kind == "hero_skill":
		return clampi(sp_cost + 1, int(num("ap_cost", "hero_skill_min", 3)), int(num("ap_cost", "hero_skill_max", 5)))
	return int(num("ap_cost", kind, 3 if kind == "attack" else 0))


static func brace_earned(ap_left: int) -> bool:
	return ap_left >= int(num("turn", "brace_ap_left", 3))


# ---------- movement ----------

## MP to step from `a` into the neighbour `b`, or -1 when the step is not allowed (impassable, a climb of 2+,
## a drop of 3+). Terrain cost (snow, thorns 2) plus +1 per level climbed.
static func step_cost(map: TacticsMap, a: Vector2i, b: Vector2i, jump := 0) -> int:  # jump: extra climb levels (v0.7 artifacts)
	if not map.walkable(b):
		return -1
	var dh := map.height(b) - map.height(a)
	if dh > int(num("move", "climb_max", 1)) + jump or -dh > int(num("move", "drop_max", 2)):
		return -1
	var base := int(section("terrain_cost").get(map.terrain(b), 1))
	return base + maxi(0, dh) * int(num("move", "climb_cost", 1))


## Extra MP to leave `c`: +1 per adjacent enemy (a boss counts 2), cap 3. A Flank-role unit ignores one.
static func tackle_cost(c: Vector2i, enemies: Dictionary, ignore_one: bool = false) -> int:
	var n := 0
	for d in DIRS:
		n += int(enemies.get(c + d, 0))
	if ignore_one:
		n = maxi(0, n - 1)
	return mini(n, int(num("move", "tackle_cap", 3)))


## Slide over slick ice: from `start` (an ice cell just entered) keep going in `dir` while the next cell is ice,
## walkable, free and not higher. Returns the cell where the slide stops.
static func slide(map: TacticsMap, start: Vector2i, dir: Vector2i, blocked: Dictionary = {}) -> Vector2i:
	var cur := start
	var guard := 0
	while map.terrain(cur) == "i" and guard < 20:
		guard += 1
		var n := cur + dir
		if not map.walkable(n) or blocked.has(n) or map.height(n) > map.height(cur) or map.terrain(n) != "i":
			break
		cur = n
	return cur


static func _search(map: TacticsMap, from: Vector2i, mp: int, enemies: Dictionary, allies: Dictionary, opts: Dictionary) -> Dictionary:
	var cost := {from: 0}
	var prev := {from: from}
	var open: Array[Vector2i] = [from]
	var done := {}
	var units := enemies.duplicate()
	units.merge(allies)
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if int(cost[open[i]]) < int(cost[open[bi]]):
				bi = i
		var c: Vector2i = open[bi]
		open.remove_at(bi)
		if done.has(c):
			continue
		done[c] = true
		var leave := 0 if opts.get("no_tackle", false) else tackle_cost(c, enemies, opts.get("ignore_one", false))
		for d in DIRS:
			var n: Vector2i = c + d
			var sc := step_cost(map, c, n, int(opts.get("jump", 0)))
			if sc < 0 or enemies.has(n):
				continue
			var end := n
			if map.terrain(n) == "i" and not opts.get("no_slide", false) and not allies.has(n):
				end = slide(map, n, d, units)
			var total := int(cost[c]) + leave + sc
			if total > mp:
				continue
			if not cost.has(end) or total < int(cost[end]):
				cost[end] = total
				prev[end] = c
				open.append(end)
	return {"cost": cost, "prev": prev}


## Cells the unit can end its move on: {cell: MP cost}. Excludes the start and ally-occupied cells.
## opts: ignore_one (Flank role), no_slide (Frost types), no_tackle.
static func reachable(map: TacticsMap, from: Vector2i, mp: int, enemies: Dictionary = {}, allies: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var s := _search(map, from, mp, enemies, allies, opts)
	var out := {}
	for c in s["cost"]:
		if c != from and not allies.has(c):
			out[c] = s["cost"][c]
	return out


## The steps from `from` to `to` (not including `from`); a slide is one step to where it stops. Empty if unreachable.
static func path(map: TacticsMap, from: Vector2i, to: Vector2i, mp: int, enemies: Dictionary = {}, allies: Dictionary = {}, opts: Dictionary = {}) -> Array[Vector2i]:
	var s := _search(map, from, mp, enemies, allies, opts)
	var out: Array[Vector2i] = []
	var prev: Dictionary = s["prev"]
	if not prev.has(to) or to == from:
		return out
	var cur := to
	while cur != from:
		out.push_front(cur)
		cur = prev[cur]
	return out


## Map check: can a unit walk from a to b at all (no units, no MP limit)?
static func can_reach(map: TacticsMap, a: Vector2i, b: Vector2i) -> bool:
	if a == b:
		return true
	return _search(map, a, 999, {}, {}, {"no_slide": true})["cost"].has(b)


# ---------- sight, range, height ----------

static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func height_diff(map: TacticsMap, a: Vector2i, t: Vector2i) -> int:
	return map.height(a) - map.height(t)


## Line of sight between two cell centres. Blocked by a wall / pillar, or (unless `arc`) by a cell higher than
## both ends. Units never block sight.
static func has_los(map: TacticsMap, a: Vector2i, b: Vector2i, arc: bool = false) -> bool:
	var top := maxi(map.height(a), map.height(b))
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y)) * 8
	if steps == 0:
		return true
	var pa := Vector2(a) + Vector2(0.5, 0.5)
	var pb := Vector2(b) + Vector2(0.5, 0.5)
	for k in steps:
		var p := pa.lerp(pb, (k + 0.5) / steps)
		var c := Vector2i(int(floor(p.x)), int(floor(p.y)))
		if c == a or c == b:
			continue
		if map.blocks_sight(c):
			return false
		if not arc and map.height(c) > top:
			return false
	return true


## Range bonus: ranged moves get +1 when the attacker is at least one level above the target.
static func range_bonus(map: TacticsMap, a: Vector2i, t: Vector2i, max_r: int) -> int:
	return int(num("height", "range_bonus", 1)) if max_r >= 2 and height_diff(map, a, t) >= 1 else 0


## Can a move with range min_r..max_r reach `t` from `a`? Returns an Aim value: OK, OUT (range), SIGHT (in range,
## blocked: drawn hatched) or HEIGHT (melee across 2+ levels).
static func aim(map: TacticsMap, a: Vector2i, t: Vector2i, min_r: int, max_r: int, arc: bool = false) -> int:
	var d := manhattan(a, t)
	if d < maxi(1, min_r) or d > max_r + range_bonus(map, a, t, max_r):
		return Aim.OUT
	if max_r <= 1:
		return Aim.OK if absi(height_diff(map, a, t)) <= 1 else Aim.HEIGHT
	return Aim.OK if has_los(map, a, t, arc) else Aim.SIGHT


## Every cell an aimed move covers, with its Aim value (OUT cells left out): {cell: Aim}.
static func aim_cells(map: TacticsMap, a: Vector2i, min_r: int, max_r: int, arc: bool = false) -> Dictionary:
	var out := {}
	for c in map.all_cells():
		var r := aim(map, a, c, min_r, max_r, arc)
		if r != Aim.OUT and map.in_bounds(c):
			out[c] = r
	return out


static func height_mult(dh: int) -> float:
	return clampf(1.0 + num("height", "dmg_per_level", 0.1) * dh, num("height", "dmg_min", 0.8), num("height", "dmg_max", 1.3))


static func hit_chance(dist: int, dh: int, rear: bool = false, mod: int = 0) -> int:
	var h := int(num("hit", "base", 95)) - int(num("hit", "per_cell", 4)) * maxi(0, dist - 1)
	h += signi(dh) * int(num("height", "hit_per_side", 5))
	if rear:
		h += int(num("hit", "rear", 5))
	return clampi(h + mod, int(num("hit", "min", 50)), int(num("hit", "max", 100)))


## Damage multiplier from the ground: snow / thorns soften ranged hits on their occupant, clay mats soften
## Lightning, a Fire-type attacker standing on embers hits 10% harder.
static func terrain_mult(map: TacticsMap, target_cell: Vector2i, attacker_cell: Vector2i, element: int, ranged: bool, attacker_types: Array = []) -> float:
	var m := 1.0
	var fx := section("terrain_fx")
	match map.terrain(target_cell):
		"s":
			if ranged:
				m *= float(fx.get("snow_ranged", 0.9))
		"t":
			if ranged:
				m *= float(fx.get("thorn_ranged", 0.85))
		"u":
			if element == Elements.Type.LIGHTNING:
				m *= float(fx.get("clay_lightning", 0.75))
	if map.terrain(attacker_cell) == "e" and attacker_types.has(Elements.Type.FIRE):
		m *= float(fx.get("fire_bonus", 1.1))
	return m


## Lightning on a plate chains to the other cells of its plate group (the battle hits the units there at 50%).
static func chain_cells(map: TacticsMap, c: Vector2i) -> Array[Vector2i]:
	var out := map.plate_group(c)
	out.erase(c)
	return out


# ---------- pushes, falls, pillars ----------

## Pushing a unit from `from` one cell in `dir`. Returns {to, pct (of max HP), kind}: kind is "move", "fall"
## (dropped 2+ levels: 6% per level), "wall" (into a wall, unit or higher cell: 5%, stays), "gap" (10%, back),
## "lava" (15%, back). A push onto ice keeps sliding.
static func push(map: TacticsMap, from: Vector2i, dir: Vector2i, blocked: Dictionary = {}) -> Dictionary:
	var f := section("fall")
	var n := from + dir
	if not map.in_bounds(n) or blocked.has(n) or "#PR".contains(map.terrain(n)) or map.height(n) > map.height(from):
		return {"to": from, "pct": float(f.get("wall", 0.05)), "kind": "wall"}
	if map.terrain(n) == "_":
		return {"to": from, "pct": float(f.get("gap", 0.10)), "kind": "gap"}
	if map.terrain(n) == "L":
		return {"to": from, "pct": float(f.get("lava", 0.15)), "kind": "lava"}
	var to := slide(map, n, dir, blocked) if map.terrain(n) == "i" else n
	return {"to": to, "pct": fall_pct(map.height(from) - map.height(to)), "kind": "fall" if fall_pct(map.height(from) - map.height(to)) > 0.0 else "move"}


static func fall_pct(drop: int) -> float:
	return num("fall", "per_level", 0.06) * drop if drop >= int(num("fall", "min_drop", 2)) else 0.0


## A frozen pillar takes a hit: it shatters on one Fire hit or the second other hit (becomes floor). Returns true
## when it shattered (the battle then Chills the 4 neighbours).
static func pillar_hit(map: TacticsMap, c: Vector2i, fire: bool) -> bool:
	if map.terrain(c) != "P":
		return false
	var hits := int(map.pillar_hits.get(c, 0)) + 1
	if fire or hits >= int(num("terrain_fx", "pillar_hits", 2)):
		map.set_terrain(c, ".")
		return true
	map.pillar_hits[c] = hits
	return false


# ---------- terrain, glyphs, statuses ----------

## What happens when a unit enters `c`: {status: {name: turns}, dmg: pct, heal: pct, consume: bool (a trap fired)}.
## `glyph` is the cell effect there ({} for none): {kind, turns, team}.
static func on_enter(map: TacticsMap, c: Vector2i, glyph: Dictionary, types: Array, team: int = 0) -> Dictionary:
	var out := {"status": {}, "dmg": 0.0, "heal": 0.0, "consume": false}
	match map.terrain(c):
		"e":
			if not types.has(Elements.Type.FIRE):
				out["status"]["burn"] = status_turns("burn")
		"t":
			if not types.has(Elements.Type.PLANT):
				out["dmg"] = num("terrain_fx", "thorn_dmg", 0.05)
	_glyph_effect(out, glyph, types, team, true)
	return out


## What happens at the start of a unit's turn on `c` (embers, moss, glyphs, rain).
static func on_turn_start(map: TacticsMap, c: Vector2i, glyph: Dictionary, types: Array, team: int = 0) -> Dictionary:
	var out := {"status": {}, "dmg": 0.0, "heal": 0.0, "consume": false}
	match map.terrain(c):
		"e":
			if not types.has(Elements.Type.FIRE):
				out["status"]["burn"] = status_turns("burn")
		"m":
			out["heal"] = num("terrain_fx", "moss_heal", 0.08)
	_glyph_effect(out, glyph, types, team, false)
	return out


static func _glyph_effect(out: Dictionary, glyph: Dictionary, types: Array, team: int, entering: bool) -> void:
	if glyph.is_empty():
		return
	var kind := String(glyph.get("kind", ""))
	var g: Dictionary = section("glyph").get(kind, {})
	if g.get("trap", false):
		if not entering:
			return
		out["consume"] = true
		out["dmg"] = float(out["dmg"]) + float(g.get("dmg", 0.0))
	if kind == "rain":
		if not entering and int(glyph.get("team", -1)) == team:
			out["heal"] = float(out["heal"]) + float(g.get("heal", 0.06))
		return
	var st := String(g.get("status", ""))
	if st == "burn" and types.has(Elements.Type.FIRE):
		return
	if st == "chill" and types.has(Elements.Type.FROST):
		return
	if st != "":
		out["status"][st] = status_turns(st)


static func glyph_turns(kind: String) -> int:
	return int(section("glyph").get(kind, {}).get("turns", 2))


static func status_turns(name: String) -> int:
	return int(section("status").get(name, {}).get("turns", 1))


## Adds a status: lengths are halved for bosses (minimum 1). Keeps the longer of old and new.
static func apply_status(st: Dictionary, name: String, turns: int = -1, is_boss: bool = false) -> void:
	var t := status_turns(name) if turns < 0 else turns
	if is_boss:
		t = maxi(1, t / 2)
	st[name] = maxi(int(st.get(name, 0)), t)


## The unit's budget at the start of its turn: {ap, mp, dmg (Burn, pct of max HP)}. Chill -1 MP, Frozen 0 MP
## and -2 AP, Shock -2 AP, Root 0 MP. A boss never loses more than 2 AP.
static func turn_budget(st: Dictionary, ap: int, mp: int, is_boss: bool = false) -> Dictionary:
	var loss := 0
	if st.has("frozen"):
		loss += int(-section("status").get("frozen", {}).get("ap", -2))
	if st.has("shock"):
		loss += int(-section("status").get("shock", {}).get("ap", -2))
	if is_boss:
		loss = mini(loss, int(num("turn", "boss_ap_loss_max", 2)))
	var m := mp
	if st.has("chill"):
		m += int(section("status").get("chill", {}).get("mp", -1))
	if st.has("frozen") or st.has("root"):
		m = 0
	var dmg := float(section("status").get("burn", {}).get("dmg", 0.06)) if st.has("burn") else 0.0
	return {"ap": maxi(0, ap - loss), "mp": maxi(0, m), "dmg": dmg}


## End of the unit's own turn: every status loses a turn; finished ones are removed.
static func tick_statuses(st: Dictionary) -> void:
	for k in st.keys():
		st[k] = int(st[k]) - 1
		if int(st[k]) <= 0:
			st.erase(k)


## Glyphs lose a round; returns the cells whose glyph ran out.
static func tick_glyphs(glyphs: Dictionary) -> Array:
	var gone := []
	for c in glyphs.keys():
		glyphs[c]["turns"] = int(glyphs[c]["turns"]) - 1
		if int(glyphs[c]["turns"]) <= 0:
			glyphs.erase(c)
			gone.append(c)
	return gone


## A timed hazard (vent, rod) on `round_no`: "erupt", "warn" (the round before) or "".
static func hazard_state(round_no: int, every: int, first: int) -> String:
	every = maxi(1, every)
	if round_no >= first and (round_no - first) % every == 0:
		return "erupt"
	var nxt := round_no + 1
	if nxt >= first and (nxt - first) % every == 0:
		return "warn"
	return ""


## Move effects table (rules "move_effects", keyed by move id), merged with any runtime overrides.
static func move_effect(move_id: String, overrides: Dictionary = {}) -> Dictionary:
	var d: Dictionary = section("move_effects").get(move_id, {}).duplicate()
	d.merge(overrides.get(move_id, {}), true)
	return d


# ---------- boss phases and summons ----------

## Did this hit cross the next unfired phase line? Phases fire in order and one hit cannot skip a phase: the hit
## stops at the line. Returns {hp (after the guard), phase (index fired, or -1)}.
static func phase_crossed(hp_before: int, hp_after: int, max_hp: int, phases: Array, fired: Array) -> Dictionary:
	for i in phases.size():
		if fired.has(i):
			continue
		var line := float(phases[i].get("hp_below", 0.0)) * max_hp
		if float(hp_after) < line:
			var hp := hp_after
			if float(hp_before) >= line:
				hp = maxi(1, int(floor(line)))
			return {"hp": maxi(hp, 1), "phase": i}
		break
	return {"hp": hp_after, "phase": -1}


## How many of `wanted` summons may appear while `alive` summons stand (at most 3 at once).
static func summon_slots(alive: int, wanted: int) -> int:
	return clampi(int(num("boss", "summon_cap", 3)) - alive, 0, wanted)
