class_name DojoBattles
extends RefCounted
## Dojo battle sets (data/combat/dojos/<id>.json): 4 required fights that clear the dojo and 6 optional ones open at
## any time. Every foe is scaled to the player's level, and a dojo fight pays more EXP than the open world.
## Clearing the 4 required fights opens the region's class advancement; skipping the dojo is allowed.

const DIR := "res://data/combat/dojos/"


static func load_dojo(id: String) -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + id + "_dojo.json"))
	return d if d is Dictionary else {}


static func required(dojo: Dictionary) -> Array:
	return (dojo.get("battles", []) as Array).filter(func(b: Dictionary) -> bool: return b.get("required", false))


static func optional(dojo: Dictionary) -> Array:
	return (dojo.get("battles", []) as Array).filter(func(b: Dictionary) -> bool: return not b.get("required", false))


static func battle(dojo: Dictionary, battle_id: String) -> Dictionary:
	for b: Dictionary in dojo.get("battles", []):
		if String(b.get("id", "")) == battle_id:
			return b
	return {}


## A foe's level for a player at `player_level`.
static func scaled_level(player_level: int, offset: int, cap := 50) -> int:
	return clampi(player_level + offset, 1, cap)


## Unit dicts (CombatUnit.from_dict) for one fight, every foe scaled to the player's level.
static func foes(dojo: Dictionary, battle_id: String, player_level: int) -> Array:
	var b := battle(dojo, battle_id)
	var roster: Dictionary = dojo.get("roster", {})
	var out: Array = []
	var seen := {}
	for f: Dictionary in b.get("foes", []):
		var key := String(f["t"])
		var d: Dictionary = (roster.get(key, {}) as Dictionary).duplicate(true)
		var n := int(seen.get(key, 0))
		seen[key] = n + 1
		d["id"] = key if n == 0 else "%s_%d" % [key, n + 1]
		d["side"] = 1
		d["level"] = scaled_level(player_level, int(f.get("level_offset", 0)), int(dojo.get("level_cap", 50)))
		d["cell"] = f.get("cell", [0, 0])
		d["facing"] = [0, 1]
		if f.has("owner"):
			d["owner"] = f["owner"]
		if f.has("hp_mult"):
			var base: Array = d.get("base", [40, 40, 40, 40, 50])
			base = base.duplicate()
			base[0] = int(round(float(base[0]) * float(f["hp_mult"])))
			d["base"] = base
		out.append(d)
	return out


## EXP for beating `foe_units` (CombatUnit) in a dojo, using the shared KO formula and the dojo bonus:
## hall battles x exp_mult (1.5), challenges x challenge_exp_mult (1.25), the open world x1.0.
static func exp_for(dojo: Dictionary, foe_units: Array, in_dojo := true, battle_id := "") -> int:
	var total := 0
	for u: CombatUnit in foe_units:
		total += Stats.xp_for_ko(u.level, u.kind == "master")
	var mult := float(dojo.get("open_world_exp_mult", 1.0))
	if in_dojo:
		var hall := battle_id == "" or bool(battle(dojo, battle_id).get("required", true))
		mult = float(dojo.get("exp_mult", 1.5)) if hall else float(dojo.get("challenge_exp_mult", 1.25))
	return int(round(total * mult))


## True when all required fights are in `cleared` (battle ids): the dojo is cleared and class advancement opens.
static func dojo_cleared(dojo: Dictionary, cleared: Array) -> bool:
	for b: Dictionary in required(dojo):
		if not cleared.has(String(b["id"])):
			return false
	return true
