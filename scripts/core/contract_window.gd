class_name ContractWindow
extends RefCounted
## v0.6 systems lane: the timed Light Contract window (data/contract.json). Pure rules, no nodes.
##
## The loop: weaken a wild Popple (HP at or under weaken_at) -> it calms and a window opens for 8-12 s (longer with
## knowledge of the species, race / gear affinity and your team's bond) -> one prompt offers the contract -> inside
## the window the chance is good and shown -> if the window runs out, or the offer fails, the Popple shakes it off
## and runs or fights on; weaken it again to reopen the window (each retry adds to the chance).
## The first few contracts of a save are near-certain. Nothing here is hidden: `chance()` returns the lines the
## prompt card prints.

const PATH := "res://data/contract.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


static func num(section: String, key: String, fallback: float) -> float:
	var s: Variant = data().get(section, {})
	return float((s as Dictionary).get(key, fallback)) if s is Dictionary else fallback


## HP fraction at which a wild Popple calms and the window opens.
static func weaken_at() -> float:
	return num("window", "weaken_at", 0.3)


static func offer_range() -> float:
	return num("window", "offer_range", 96.0)


## Seconds the window stays open. knowledge 0..100; compat_mult = PoppleAffinity.compat_mult (1.0 = no race or
## gear bonus); team_bond = average bond 0..100 of the Popples out with you.
static func duration(knowledge: float, compat_mult: float = 1.0, team_bond: float = 0.0) -> float:
	var t := num("window", "base_sec", 9.0)
	t += num("window", "knowledge_sec", 1.5) * clampf(knowledge / 100.0, 0.0, 1.0)
	t += num("window", "affinity_sec", 1.0) * clampf((compat_mult - 1.0) / maxf(0.01, num("window", "affinity_full_at", 0.2)), 0.0, 1.0)
	t += num("window", "bond_sec", 1.0) * clampf(team_bond / 100.0, 0.0, 1.0)
	return clampf(t, num("window", "min_sec", 8.0), num("window", "max_sec", 12.0))


## "open" while there is plenty of time, "closing" for the last warn_sec (the ring turns red), "closed" at 0.
static func phase(left: float) -> String:
	if left <= 0.0:
		return "closed"
	return "closing" if left <= num("window", "warn_sec", 3.0) else "open"


## An offer made with `left` of `total` seconds remaining counts as quick in the first quick_frac of the window.
static func is_quick(left: float, total: float) -> bool:
	return total > 0.0 and (total - left) <= total * num("chance", "quick_frac", 0.4)


## The chance of an offer inside the window, with the lines that explain it.
## compat: 0..100 (Contract.check "compat"); contracts_made: contracts held so far in this save;
## tries: earlier offers or run-out windows on this Popple; essence / essence_cost: Contract.ESSENCE.
## Returns {chance, lines: PackedStringArray, quick, guaranteed}.
static func chance(compat: int, left: float, total: float, contracts_made: int, tries: int, essence: float, essence_cost: float) -> Dictionary:
	var lines := PackedStringArray()
	var c := clampf(compat / 100.0, 0.0, 1.0)
	var fl := num("chance", "floor", 0.6)
	if c >= fl:
		lines.append("Compatibility %d%%" % compat)
	else:
		lines.append("Calm window: at least %d%% (compatibility %d%%)" % [int(round(fl * 100.0)), compat])
		c = fl
	var quick := is_quick(left, total)
	if quick:
		c += num("chance", "quick", 0.15)
		lines.append("Quick offer +%d%%" % int(round(num("chance", "quick", 0.15) * 100.0)))
	if tries > 0:
		var r := minf(num("chance", "retry_max", 0.3), num("chance", "retry", 0.1) * tries)
		c += r
		lines.append("It remembers you +%d%%" % int(round(r * 100.0)))
	c = minf(c, num("chance", "max", 0.97))
	var first: Array = (data().get("chance", {}) as Dictionary).get("first_contracts", [])
	var guaranteed := contracts_made >= 0 and contracts_made < first.size()
	if guaranteed:
		var g := float(first[contracts_made])
		if g > c:
			c = g
			lines.append("The light helps your first contracts: %d%%" % int(round(g * 100.0)))
	elif essence < essence_cost and essence_cost > 0.0:
		var m := maxf(num("chance", "essence_floor", 0.6), essence / essence_cost)
		c *= m
		lines.append("Low Essence (%d/%d) x%d%%: keep Popples out to refill" % [int(essence), int(essence_cost), int(round(m * 100.0))])
	return {"chance": clampf(c, 0.0, 1.0), "lines": lines, "quick": quick, "guaranteed": guaranteed}


## After the window closes without a contract: does the Popple run (true) or fight on (false)?
## `roll` is 0..1 (rng.randf()).
static func runs_after_close(hero_level: int, wild_level: int, roll: float) -> bool:
	if hero_level - wild_level >= int(num("close", "run_level_gap", 3)):
		return true
	return roll < num("close", "run_chance", 0.35)


## HP fraction the Popple comes back with: after a run-out window, or after a failed offer.
static func recover_frac(after_failed_offer: bool) -> float:
	return num("close", "fail_hp", 0.45) if after_failed_offer else num("close", "recover_hp", 0.55)
