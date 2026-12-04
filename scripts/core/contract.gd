class_name Contract
extends RefCounted
## The Light Contract, Knowledge, region Exploration, Essence and per-Popple bond.
## Port of the Phaser v4.1 core (app/src/core/contract.ts); every number is in app/docs/SYSTEMS.md 3-7.
## Design: farm/systems/SYSTEMS-v0.1.md (Jerome: the contract is a chance, not a hard gate).

const KNOWLEDGE := {"see": 10, "fight": 25, "cap": 100, "sight_range": 110.0}
const ESSENCE := {"start": 30.0, "max": 100.0, "per_popple_per_sec": 0.1, "pet_hit": 0.5, "contract_cost": 25.0, "fail_cost": 8.0}
const COMPAT := {"knowledge_weight": 0.7, "exploration_weight": 0.3, "exploration_full_at": 0.4, "advise_below": 60,
	"min_chance": 0.05, "max_chance": 0.95}
const BOND := {"starter": 60.0, "contracted": 20.0, "max": 100.0, "out_per_sec": 0.25, "bench_per_sec": -0.05,
	"hit_gain": 1.0, "low": 35.0, "max_refuse": 0.5, "slow_at_zero": 0.6}
## Field capture timings (app/src/core/field.ts CAPTURE)
const CAPTURE := {"downed_at": 0.15, "downed_time": 6.0, "interact_range": 30.0, "contract_time": 1.8,
	"break_free_hp": 0.35, "join_hp": 0.5, "respawn_time": 18.0}


static func refuse_chance(bond: float) -> float:
	return 0.0 if bond >= BOND["low"] else BOND["max_refuse"] * (1.0 - bond / BOND["low"])


static func work_speed(bond: float) -> float:
	return 1.0 if bond >= BOND["low"] else BOND["slow_at_zero"] + (1.0 - BOND["slow_at_zero"]) * bond / BOND["low"]


static func mood_of(bond: float) -> String:
	if bond >= 75.0:
		return "devoted"
	if bond >= 50.0:
		return "happy"
	if bond >= BOND["low"]:
		return "warming up"
	return "distant"


## {value, knowledge_part, exploration_part}; value = round(0.7 * knowledge + 0.3 * min(100, explore / 40% * 100))
static func compatibility(knowledge: float, explore_frac: float) -> Dictionary:
	var k := clampf(knowledge, 0.0, 100.0)
	var e := clampf(explore_frac / COMPAT["exploration_full_at"] * 100.0, 0.0, 100.0)
	var kp: float = COMPAT["knowledge_weight"] * k
	var ep: float = COMPAT["exploration_weight"] * e
	return {"value": int(round(kp + ep)), "knowledge_part": kp, "exploration_part": ep}


static func compat_label(v: int) -> String:
	if v >= 85:
		return "you two already understand each other"
	if v >= COMPAT["advise_below"]:
		return "you know this Popple well"
	if v >= 35:
		return "it is still wary of you"
	return "it does not know you yet"


## Full readout for a downed wild Popple (SYSTEMS.md 7): chance, label, advice.
## `compat_mult`: race and gear bonuses (PoppleAffinity.compat_mult), applied to the value, capped at 100.
static func check(species_name: String, knowledge: float, explore_frac: float, essence: float, region: String = "Suiren", compat_mult: float = 1.0) -> Dictionary:
	var c := compatibility(knowledge, explore_frac)
	var v: int = mini(100, int(round(int(c["value"]) * compat_mult)))
	var advice: PackedStringArray = []
	if v < COMPAT["advise_below"]:
		var k_miss: float = COMPAT["knowledge_weight"] * 100.0 - c["knowledge_part"]
		var e_miss: float = COMPAT["exploration_weight"] * 100.0 - c["exploration_part"]
		var learn := "Learn more about %s (knowledge %d/100)" % [species_name, int(knowledge)]
		var explore := "Explore more of %s (%d%% explored)" % [region, int(round(explore_frac * 100.0))]
		if k_miss >= e_miss:
			advice.append(learn)
			if e_miss > 0.5:
				advice.append(explore)
		else:
			advice.append(explore)
			if k_miss > 0.5:
				advice.append(learn)
	var chance := clampf(v / 100.0, COMPAT["min_chance"], COMPAT["max_chance"])
	if essence < ESSENCE["contract_cost"]:
		chance *= maxf(0.2, essence / ESSENCE["contract_cost"])
		advice.append("Low Essence (%d/%d) weakens the light: keep your Popples out with you" % [int(essence), int(ESSENCE["contract_cost"])])
	return {"compat": v, "label": "Compatibility %d%%: %s" % [v, compat_label(v)], "chance": chance, "knowledge": knowledge,
		"explore_pct": int(round(explore_frac * 100.0)), "essence": essence, "advice": advice}


## Per-species knowledge. Each wild individual (uid) counts once for "seen" and once for "fought".
class Knowledge:
	extends RefCounted
	var value: Dictionary = {}
	var _seen: Dictionary = {}
	var _fought: Dictionary = {}

	func get_k(species: String) -> int:
		return int(value.get(species, 0))

	func _gain(species: String, n: int) -> int:
		var before := get_k(species)
		value[species] = mini(int(KNOWLEDGE["cap"]), before + n)
		return int(value[species]) - before

	## `mult`: race / class knowledge bonus (PoppleAffinity.knowledge_mult).
	func see(species: String, uid: int, mult: float = 1.0) -> int:
		if _seen.has(uid):
			return 0
		_seen[uid] = true
		return _gain(species, int(round(KNOWLEDGE["see"] * mult)))

	func fight(species: String, uid: int, mult: float = 1.0) -> int:
		if _fought.has(uid):
			return 0
		_fought[uid] = true
		return _gain(species, int(round(KNOWLEDGE["fight"] * mult)))


## Share of a map's walkable tiles the hero has been near. The map is a w x h grid; `walkable` is a byte per tile.
## Phaser marks a 5x5 patch of 16 px tiles; Godot's Suiren tiles are 32 px, so the radius here is 1 (3x3 of 32 px ~ 6x6 of 16 px).
class Exploration:
	extends RefCounted
	var w := 0
	var h := 0
	var tile := 32
	var radius := 1
	var walkable := PackedByteArray()
	var visited := PackedByteArray()
	var walk_count := 0
	var count := 0
	var _last := -1

	func setup(p_w: int, p_h: int, p_walkable: PackedByteArray, p_tile: int = 32) -> void:
		w = p_w
		h = p_h
		tile = p_tile
		walkable = p_walkable
		walk_count = 0
		for b in walkable:
			walk_count += 1 if b else 0
		if visited.size() != w * h:
			visited = PackedByteArray()
			visited.resize(w * h)
			count = 0
		else:
			count = 0
			for i in visited.size():
				if visited[i] and walkable[i]:
					count += 1

	func visit(px: float, py: float) -> int:
		if w == 0:
			return 0
		var tx := int(floor(px / tile))
		var ty := int(floor(py / tile))
		var id := ty * w + tx
		if id == _last:
			return 0
		_last = id
		var n := 0
		for y in range(ty - radius, ty + radius + 1):
			for x in range(tx - radius, tx + radius + 1):
				if x < 0 or y < 0 or x >= w or y >= h:
					continue
				var i := y * w + x
				if visited[i] or not walkable[i]:
					continue
				visited[i] = 1
				count += 1
				n += 1
		return n

	func frac() -> float:
		return float(count) / float(walk_count) if walk_count > 0 else 0.0

	func percent() -> int:
		return int(round(frac() * 100.0))
