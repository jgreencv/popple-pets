class_name CombatGear
extends RefCounted
## Shared combat core: gear for both combat lanes. Slots and totals come from the systems lane's Resonance gear
## (scripts/core/resonance_gear.gd: ResonanceGear.slots_for, ResonanceGear.totals with set bonuses, which carry
## AP and MP). data/combat/gear.json holds the turn-based starter items (in the Resonance item shape), the base AP,
## MP and Jump before gear, and Jump on items (not a Resonance stat yet).
## A unit's gear is {slot: item id or Resonance item Dictionary}.

const PATH := "res://data/combat/gear.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {"items": {}, "base": {}}
	return _data


## An item by id (turn-based starter catalog first, then the Resonance catalog), as a Resonance item Dictionary.
## "set:<set id>:<slot>[:master|popple]" is a set piece from ResonanceGear (for example "set:lillyflower:head");
## "forge:<blueprint>" is a forged Popple piece (for example "forge:lillyflower_armband").
static func item(id: String) -> Dictionary:
	if id.begins_with("set:"):
		var parts := id.split(":")
		var piece := ResonanceGear.set_piece(parts[1], parts[2], parts[3] if parts.size() > 3 else "master") if parts.size() >= 3 else {}
		if not piece.is_empty():
			piece["id"] = id
		return piece
	if id.begins_with("forge:"):
		# a Popple piece forged from its blueprint (for example "forge:lillyflower_armband")
		var bp_id := id.substr(6)
		var bp: Dictionary = ((ResonanceGear.data().get("popple_gear", {}) as Dictionary).get("blueprints", {}) as Dictionary).get(bp_id, {})
		var made := ResonanceGear.forge(bp_id, (bp.get("forge", {}) as Dictionary).duplicate())
		if not made.is_empty():
			made["id"] = id
		return made
	var it: Dictionary = data().get("items", {}).get(id, {})
	if it.is_empty():
		it = (ResonanceGear.data().get("items", {}) as Dictionary).get(id, {})
	if it.is_empty():
		return {}
	var out := it.duplicate(true)
	out["id"] = id
	return out


static func resolve(v: Variant) -> Dictionary:
	if v is Dictionary:
		return v
	return item(String(v))


## Slots for a master or a Popple (the Resonance slots; fashion slots are look only and left out).
static func slots(kind: String) -> Array:
	var s := ResonanceGear.slots_for(kind)
	return s if not s.is_empty() else (["weapon", "offhand", "head", "body", "feet", "charm"] if kind == "master" else ["armband", "backpack", "small_crown"])


static func base(kind: String) -> Dictionary:
	return data().get("base", {}).get(kind, {"ap": 6, "mp": 3, "jump": 1})


## Ids from `pool` that fit `slot` for a unit of `kind` and `class_id` (an item with no "for" fits every class).
static func fitting(pool: Array, slot: String, kind: String, class_id: String) -> Array:
	var out: Array = []
	for id in pool:
		var it := item(String(id))
		var f: Array = it.get("for", [])
		if ResonanceGear.fits(it, slot, kind) and (f.is_empty() or f.has(class_id)):
			out.append(String(id))
	return out


## Everything the gear adds: ResonanceGear.totals ({hp, pwr, grd, spr, spd, ap, mp, exp}) plus jump.
static func bonus(gear: Dictionary) -> Dictionary:
	var loadout := {}
	var jump := 0
	for slot in gear:
		var it := resolve(gear[slot])
		if it.is_empty():
			continue
		loadout[slot] = it
		jump += int((it.get("stats", {}) as Dictionary).get("jump", 0))
	var out := ResonanceGear.totals(loadout)
	for k in ["hp", "pwr", "grd", "spr", "spd", "ap", "mp"]:
		out[k] = int(out.get(k, 0))
	out["jump"] = jump
	return out
