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


## The team that may take the field in a region, by the shared roster caps (Roster): masters by region reached
## (1 in Hunto, 2 in region 2, 3 after), up to 3 Popples, 6 on the field. Masters come first in team order;
## Popples whose master stays out stay out too.
static func party(team: Array, region: String) -> Array:
	var max_m := Roster.masters_in_fight({"masters": [{}, {}, {}], "regions_reached": [region]}, "turn_based")
	var max_p := Roster.popples_in_fight("turn_based")
	var kept_m: Array = []
	for u: Dictionary in team:
		if String(u.get("kind", "")) == "master" and kept_m.size() < max_m:
			kept_m.append(String(u.get("id", "")))
	var out: Array = []
	var pops := 0
	for u: Dictionary in team:
		if String(u.get("kind", "")) == "master":
			if kept_m.has(String(u.get("id", ""))):
				out.append(u)
		elif pops < max_p and (String(u.get("owner", "")) == "" or kept_m.has(String(u.get("owner", "")))):
			out.append(u)
			pops += 1
	return out


## The battle cfg for one dojo fight: that fight's board (its own or the dojo's), the player's team on the board's
## ally_cells at `level`, and the foes on its foe_cells, scaled to the player.
static func setup(dojo: Dictionary, battle_id: String, level: int, team: Array) -> Dictionary:
	var b := battle(dojo, battle_id)
	var path := String(b.get("board", dojo.get("board", "")))
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var cfg: Dictionary = (v as Dictionary).duplicate(true) if v is Dictionary else {}
	var ally_cells: Array = cfg.get("ally_cells", [])
	var foe_cells: Array = cfg.get("foe_cells", [])
	var units: Array = []
	team = party(team, String(dojo.get("region", "hunto")))
	for i in team.size():
		var u: Dictionary = (team[i] as Dictionary).duplicate(true)
		u["level"] = level
		if i < ally_cells.size():
			u["cell"] = ally_cells[i]
		u["facing"] = [0, -1]
		units.append(u)
	var fs := foes(dojo, battle_id, level)
	for i in fs.size():
		if i < foe_cells.size():
			fs[i]["cell"] = foe_cells[i]
		units.append(fs[i])
	cfg["units"] = units
	cfg["name"] = String(dojo.get("name", "Dojo"))
	cfg["subtitle"] = String(b.get("name", battle_id))
	return cfg
