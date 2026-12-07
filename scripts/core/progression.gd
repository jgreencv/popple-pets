class_name Progression
extends RefCounted
## Hero and Popple levels: where levels sit on the map, what every XP source pays, and the stat gains shown on
## the level-up card. Curve and KO XP come from combat.md 2.2 (Stats.xp_to_next, Stats.xp_for_ko).
##
## v0.6 systems lane (data/progression.json): Act 1 of a region is 10 towns, hero and Popples Lv 1 to about 22.
## FOR THE WORLD LANE: wild levels by area ->
##     Progression.area_level(town_index)            # 1-based town index in the region; Hunto: 1, 3, 5, 8 ... 21
##     Progression.area_level_of("kirimori")         # the same, by town id (data/regions.json order)
##     Progression.wild_level(town_index, rng.randf())  # area level with the data's spread, never below 1
## FOR THE DOJO LANE:  Progression.dojo_level(town_index, boss), xp_for_dojo_floor(level), xp_for_dojo_clear(level)
## FOR THE STORY LANE: Game.award_story_xp(town_index) (pays Progression.xp_for_story to the hero and the team)

const PATH := "res://data/progression.json"
const DOJO_WIN_BONUS := 60  ## hero XP for winning a dojo trial, on top of KO XP (v0.2 trial; floors use xp_for_dojo_*)
const HERO_SHARE := 1.0  ## hero gets full KO XP for wild Popples calmed by anyone in the party

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


static func _sec(name: String) -> Dictionary:
	var s: Variant = data().get(name, {})
	return s if s is Dictionary else {}


static func start_level() -> int:
	return maxi(1, int(data().get("start_level", 1)))


# ---------- levels on the map ----------

## Level of wild Popples around a town. `town_index` is 1-based (Suiren = 1, the tenth town = 10).
## Past the last town it keeps climbing by the last step; `region_id` shifts it by that region's first level.
static func area_level(p_town_index: int, region_id: String = "hunto") -> int:
	var towns: Array = _sec("area_levels").get("towns", [1, 3, 5, 8, 10, 12, 15, 17, 19, 21])
	var i := maxi(1, p_town_index)
	var lv := 1
	if i <= towns.size():
		lv = int(towns[i - 1])
	else:
		var step := int(towns[-1]) - int(towns[-2]) if towns.size() > 1 else 2
		lv = int(towns[-1]) + step * (i - towns.size())
	var levels: Array = Regions.get_region(region_id).get("levels", [1, 22])
	return lv + maxi(0, int(levels[0]) - 1)


## 1-based index of a town in its region (0 = unknown town).
static func town_index(town_id: String, region_id: String = "hunto") -> int:
	return (Regions.get_region(region_id).get("towns", []) as Array).find(town_id) + 1


static func area_level_of(town_id: String, region_id: String = "hunto") -> int:
	return area_level(maxi(1, town_index(town_id, region_id)), region_id)


## A wild Popple's level: the area level plus the data's spread. `roll` is 0..1 (pass rng.randf()).
static func wild_level(p_town_index: int, roll: float = 0.5, region_id: String = "hunto") -> int:
	var sp: Array = _sec("area_levels").get("wild_spread", [-1, 1])
	var lo := int(sp[0])
	var hi := int(sp[1])
	return maxi(1, area_level(p_town_index, region_id) + lo + int(floor(clampf(roll, 0.0, 0.999) * (hi - lo + 1))))


## Dojo trainers sit a little above their town; the floor boss a little more.
static func dojo_level(p_town_index: int, boss: bool = false, region_id: String = "hunto") -> int:
	var a := _sec("area_levels")
	return area_level(p_town_index, region_id) + int(a.get("boss_bonus", 2) if boss else a.get("dojo_bonus", 1))


# ---------- XP sources ----------

static func _xp(key: String, fallback: float) -> float:
	return float(_sec("xp").get(key, fallback))


## Calming a wild Popple in the field.
static func xp_for_fight(level: int) -> int:
	return maxi(1, int(round(Stats.xp_for_ko(level, false) * _xp("fight", 1.0))))


## A Light Contract that holds. `first_species`: the first time this species is contracted.
static func xp_for_contract(level: int, first_species: bool = false) -> int:
	var m := _xp("contract", 1.5) + (_xp("contract_first_species", 1.0) if first_species else 0.0)
	return maxi(1, int(round(Stats.xp_for_ko(level, false) * m)))


## Clearing one dojo floor (`level` = Progression.dojo_level of that dojo's town).
static func xp_for_dojo_floor(level: int) -> int:
	return int(round(Stats.xp_for_ko(level, false) * _xp("dojo_floor", 2.5)))


## Winning the whole dojo (the seal), on top of its floors.
static func xp_for_dojo_clear(level: int) -> int:
	return int(round(Stats.xp_for_ko(level, false) * _xp("dojo_clear", 6.0)))


## A story beat (a scene finished) in a town.
static func xp_for_story(p_town_index: int, region_id: String = "hunto") -> int:
	return int(round(Stats.xp_for_ko(area_level(p_town_index, region_id), false) * _xp("story_beat", 3.0)))


## A worker Popple coming back from a Harvest trip of `duration_sec`: paid by time away, at its own level.
static func xp_for_harvest(duration_sec: float, worker_level: int) -> int:
	var m := maxf(_xp("harvest_min", 0.5), duration_sec / 60.0 * _xp("harvest_per_minute", 0.6))
	return maxi(1, int(round(Stats.xp_for_ko(worker_level, false) * m)))


## The hero's share of a crew's Harvest XP.
static func harvest_hero_share() -> float:
	return _xp("harvest_hero_share", 0.25)


## Adds XP to a level/xp pair. Returns {level, xp, gained}.
static func add_xp(level: int, xp: int, amount: int) -> Dictionary:
	var gained := 0
	xp += amount
	while level < Stats.LEVEL_CAP and xp >= Stats.xp_to_next(level):
		xp -= Stats.xp_to_next(level)
		level += 1
		gained += 1
	return {"level": level, "xp": xp, "gained": gained}


## Total XP from level a to level b on the shared curve.
static func xp_between(a: int, b: int) -> int:
	var n := 0
	for l in range(a, b):
		n += Stats.xp_to_next(l)
	return n


## Stat gains between two levels of a base stat line, for the level-up card.
static func gains(base: Stats, from_level: int, to_level: int) -> Dictionary:
	var a := base.at_level(from_level)
	var b := base.at_level(to_level)
	return {"HP": b.hp - a.hp, "POW": b.pwr - a.pwr, "GRD": b.grd - a.grd, "SPR": b.spr - a.spr, "SPD": b.spd - a.spd}


# ---------- pacing (the test's simulated playthrough) ----------

## Plays Act 1 with the data's pacing: per town, the fights, contracts, story beats, dojo floors (dojo towns) and
## Harvest trips (once unlocked). Returns one row per town: {town, area, level (hero level leaving the town), xp}.
## `dojo_towns`: 1-based town indexes with a dojo; `harvest_from`: the town index where Harvest unlocks.
static func simulate_act1(dojo_towns: Array = [1, 3, 7, 10], harvest_from: int = 7, region_id: String = "hunto") -> Array:
	var p := _sec("pacing")
	var towns: Array = Regions.get_region(region_id).get("towns", [])
	var n := towns.size() if not towns.is_empty() else 10
	var level := start_level()
	var xp := 0
	var out: Array = []
	for t in range(1, n + 1):
		var area := area_level(t, region_id)
		var got := 0
		got += _at(p.get("fights_per_town", []), t, 8) * xp_for_fight(area)
		var contracts := _at(p.get("contracts_per_town", []), t, 2)
		var fresh := mini(contracts, _at(p.get("new_species_per_town", []), t, 1))
		got += fresh * xp_for_contract(area, true) + (contracts - fresh) * xp_for_contract(area, false)
		got += _at(p.get("story_beats_per_town", []), t, 2) * xp_for_story(t, region_id)
		if dojo_towns.has(t):
			var dl := dojo_level(t, false, region_id)
			got += int(p.get("dojo_floors", 3)) * xp_for_dojo_floor(dl) + xp_for_dojo_clear(dl)
		if t >= harvest_from:
			var trip := xp_for_harvest(float(p.get("harvest_trip_minutes", 3)) * 60.0, level)
			got += int(round(int(p.get("harvest_trips_per_town", 3)) * trip * harvest_hero_share()))
		var r := add_xp(level, xp, got)
		level = r["level"]
		xp = r["xp"]
		out.append({"town": t, "area": area, "level": level, "xp": got})
	return out


static func _at(a: Variant, town: int, fallback: int) -> int:
	if a is Array and not (a as Array).is_empty():
		return int(a[mini(town, (a as Array).size()) - 1])
	return fallback
