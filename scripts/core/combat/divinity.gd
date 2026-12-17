class_name Divinity
extends RefCounted
## Shared combat core: Divinity, the master-level spells a region tower opens (data/combat/divinity.json).
## Turn-based: the whole field. Action: the nearest foes within the radius, up to cap (clamped 10..30).

const PATH := "res://data/combat/divinity.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {"divinities": {}}
	return _data


static func get_def(id: String) -> Dictionary:
	var d: Dictionary = data().get("divinities", {}).get(id, {})
	if d.is_empty():
		return {}
	var out := d.duplicate(true)
	out["id"] = id
	return out


## The gauge is Light (scripts/core/combat/light_gauge.gd): it fills only from chain moves made with Popples.
static func gauge_max() -> int:
	return int(LightGauge.cap())


## Divinities open to a player who has cleared `towers` (tower ids, e.g. "tower_r1_tide").
static func unlocked(towers: Array) -> Array:
	var out: Array = []
	var all: Dictionary = data().get("divinities", {})
	for id in all:
		if towers.has(String(all[id].get("tower", ""))):
			out.append(String(id))
	return out


## Units the Divinity touches. ctx.positions: {CombatUnit: Vector3} (action mode), ctx.origin: Vector3.
static func targets(def: Dictionary, mode: String, caster: CombatUnit, units: Array, ctx: Dictionary = {}) -> Array:
	var friendly := String(def.get("kind", "damage")) != "damage"
	var pool: Array = units.filter(func(u: CombatUnit) -> bool:
		return u.alive() and ((u.side == caster.side) == friendly))
	if mode == "turn":
		return pool
	var cap := clampi(int(def.get("cap", 30)), 10, 30)
	var radius := float(def.get("radius", 14.0))
	var pos: Dictionary = ctx.get("positions", {})
	var origin: Vector3 = ctx.get("origin", Vector3.ZERO)
	pool = pool.filter(func(u: CombatUnit) -> bool: return pos.has(u) and (pos[u] as Vector3).distance_to(origin) <= radius)
	pool.sort_custom(func(a: CombatUnit, b: CombatUnit) -> bool:
		return (pos[a] as Vector3).distance_to(origin) < (pos[b] as Vector3).distance_to(origin))
	return pool.slice(0, cap)
