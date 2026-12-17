class_name LightGauge
extends RefCounted
## The Light gauge (Jerome, Dec 17), shared combat core for the action and turn-based lanes.
## Light builds from Resonance moves (the player's and Popples' chain moves), not plain kills. When it is full,
## Divinity can be cast; spending empties it. Matching-set Resonance (ResonanceGear.resonance_mult) multiplies gains.
## Data: data/light_gauge.json.

const PATH := "res://data/light_gauge.json"

static var _data: Dictionary = {}

var value := 0.0
var mult := 1.0  ## set once per fight from ResonanceGear.resonance_mult(master, popples)


static func data() -> Dictionary:
	if _data.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		_data = v if v is Dictionary else {}
	return _data


static func cap() -> float:
	return float(data().get("max", 100))


## Add Light for a move kind: player_move, popple_move, chain_link, finisher (kill gives none). Returns the gain.
func add(kind: String) -> float:
	var g := float((data().get("gain", {}) as Dictionary).get(kind, 0)) * mult
	var before := value
	value = minf(cap(), value + g)
	return value - before


func full() -> bool:
	return value >= cap()


func ratio() -> float:
	return value / cap()


## Spend a full gauge on Divinity. Returns false (and keeps the Light) if it is not full.
func spend() -> bool:
	if not full():
		return false
	value = 0.0
	return true
