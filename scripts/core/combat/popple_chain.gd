class_name PoppleChain
extends RefCounted
## Shared combat core: Popple chain moves, the only source of Light (Jerome, Dec 17). Data: data/combat/popple_chain.json.
## Light itself is the shared LightGauge (scripts/core/light_gauge.gd); this class decides when a master's move is a
## chain move with a Popple and feeds the gauge. Both combat lanes use it: turn-based measures distance in cells,
## action combat in world units.
##   - A Popple close to its master (proximity) chains with the master's move.
##   - A Popple farther away still chains once its own bond gauge is full; that spends the bond.
##   - A close Popple can chain with every link of the master's turn; it strikes alongside on its first join
##     (first in the result), later joins are Resonance alone. A far Popple chains once, on its full bond.
##     Call new_turn() when a master's turn starts.
##   - Matching sets: LightGauge.mult comes from ResonanceGear.resonance_mult (Lillyflower first), set in setup().
##   - Kills, hits taken and solo moves give no Light.

const PATH := "res://data/combat/popple_chain.json"

static var _data: Dictionary = {}

var light := LightGauge.new()
var bonds := {}        ## Popple (CombatUnit) -> bond gauge 0..bond_max
var joined := {}       ## Popples that already joined this master turn


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		_data = d if d is Dictionary else {}
	return _data


static func proximity(mode: String) -> float:
	return float((data().get("proximity", {}) as Dictionary).get(mode, 2))


static func bond_max() -> int:
	return int((data().get("bond", {}) as Dictionary).get("max", 100))


## A unit's gear as a Resonance loadout (slot -> item Dictionary).
static func loadout(u: CombatUnit) -> Dictionary:
	var out := {}
	for slot in u.gear:
		var it := CombatGear.resolve(u.gear[slot])
		if not it.is_empty():
			out[slot] = it
	return out


## Does this Popple wear the same set as its master (ResonanceGear's matching rule)?
static func matches(master: CombatUnit, p: CombatUnit) -> bool:
	return ResonanceGear.matching_popples(loadout(master), [loadout(p)]) > 0


## Set the matching-set Resonance for a master and the Popples out with them.
func setup(master: CombatUnit, popples: Array) -> void:
	var pl: Array = []
	for p: CombatUnit in popples:
		pl.append(loadout(p))
	light.mult = ResonanceGear.resonance_mult(loadout(master), pl) if master != null else 1.0


func new_turn() -> void:
	joined.clear()


func bond(p: CombatUnit) -> int:
	return int(bonds.get(p, 0))


func bond_full(p: CombatUnit) -> bool:
	return bond(p) >= bond_max()


## A Popple's own actions fill its bond gauge: "hit" when it lands a hit, "hit_taken" when it is hit.
func feed_bond(p: CombatUnit, event: String) -> void:
	var b: Dictionary = data().get("bond", {})
	bonds[p] = mini(bond_max(), bond(p) + int(b.get("per_" + event, 0)))


## The Popple that turns a master's move into a chain move, or null. `distance` is Callable(Popple) -> float in
## the mode's units. The closest Popple in reach comes first, then one with a full bond.
func partner(master: CombatUnit, units: Array, mode: String, distance: Callable) -> CombatUnit:
	var best: CombatUnit = null
	var bd := INF
	for p: CombatUnit in units:
		if not p.alive() or p.kind != "popple" or p.owner_id != master.id:
			continue
		var d: float = distance.call(p)
		if d <= proximity(mode) and d < bd:
			bd = d
			best = p
	if best != null:
		return best
	for p: CombatUnit in units:
		if p.alive() and p.kind == "popple" and p.owner_id == master.id and not joined.has(p) and bond_full(p):
			return p
	return null


## Record a chain move. close: the Popple was in reach (else it came on its full bond, which is spent).
## finisher: the move finished a fusion. Returns {gain, resonance, by_bond, matching}.
func chain_move(master: CombatUnit, p: CombatUnit, close: bool, finisher := false) -> Dictionary:
	var gain := 0.0
	for k in data().get("chain_kinds", ["player_move", "popple_move", "chain_link"]):
		gain += light.add(String(k))
	if finisher:
		gain += light.add(String(data().get("finisher_kind", "finisher")))
	var by_bond := not close and bond_full(p)
	if by_bond:
		bonds[p] = 0
	var first := not joined.has(p)
	joined[p] = true
	return {"gain": gain, "resonance": light.mult, "by_bond": by_bond, "matching": matches(master, p), "first": first}


func ready() -> bool:
	return light.full()


func spend() -> bool:
	return light.spend()
