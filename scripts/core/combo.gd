class_name Combo
extends RefCounted
## v0.4a action-combat groundwork: an input buffer plus a data-driven combo table (data/combat_tuning.json "combo").
## The hero pushes every combat input ("attack", "dodge", "skill") with a timestamp; resolve() returns the combo
## the newest inputs complete, or {}. Charged attacks come from the hold time (charge_power()). Pure, no nodes.

var history: Array = []  ## [{input: String, t: float}], oldest first
const KEEP := 6


static func table() -> Array:
	return CombatTuning.section("combo").get("combos", [])


static func buffer_window() -> float:
	return float(CombatTuning.section("combo").get("buffer_window", 0.35))


static func charge() -> Dictionary:
	return CombatTuning.section("combo").get("charge", {})


func push(input: String, t: float) -> void:
	history.append({"input": input, "t": t})
	while history.size() > KEEP:
		history.pop_front()


func clear() -> void:
	history.clear()


## The longest combo whose sequence matches the newest inputs, each step within its max_gap. {} if none.
func resolve() -> Dictionary:
	var best: Dictionary = {}
	for c in table():
		var seq: Array = c["sequence"]
		if seq.size() > history.size():
			continue
		var ok := true
		var off := history.size() - seq.size()
		for i in seq.size():
			var h: Dictionary = history[off + i]
			if String(h["input"]) != String(seq[i]):
				ok = false
				break
			if i > 0 and float(h["t"]) - float(history[off + i - 1]["t"]) > float(c.get("max_gap", 0.5)):
				ok = false
				break
		if ok and (best.is_empty() or seq.size() > (best["sequence"] as Array).size()):
			best = c
	return best


## Push an input and resolve in one step. Clears the history when a combo fires (no double triggers).
func feed(input: String, t: float) -> Dictionary:
	push(input, t)
	var c := resolve()
	if not c.is_empty():
		clear()
	return c


## A press is kept for buffer_window seconds so it can fire when the current action ends.
static func buffered(pressed_at: float, now: float) -> bool:
	return pressed_at >= 0.0 and now - pressed_at <= buffer_window()


## Power multiplier for an attack held `hold` seconds: 0 = not a charged attack (below the hold threshold).
static func charge_power(hold: float) -> float:
	var c := charge()
	if c.is_empty() or hold < float(c["hold"]):
		return 0.0
	var k := clampf((hold - float(c["hold"])) / maxf(0.01, float(c["full"]) - float(c["hold"])), 0.0, 1.0)
	return lerpf(float(c["power"]), float(c["power_full"]), k)


## Attack tokens for crowding packs: at most `limit` pack members attack at once.
class Tokens:
	extends RefCounted
	var limit := 2
	var holders: Array = []  ## ids

	func _init(p_limit: int = 2) -> void:
		limit = p_limit

	func request(id: int) -> bool:
		if holders.has(id):
			return true
		if holders.size() >= limit:
			return false
		holders.append(id)
		return true

	func release(id: int) -> void:
		holders.erase(id)

	func count() -> int:
		return holders.size()
