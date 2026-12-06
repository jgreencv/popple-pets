class_name DojoRun
extends RefCounted
## v0.6 dojo data and the current run (DOJO-COMBAT-v0.6.md 4.1, 5). Loads data/dojos/<id>.json (falls back to
## _sample.json with a warning when the file is missing, so a door always opens), and tracks the run through the
## floors: which floor, the HP carried between floors, the rematch rule and the rewards-once rule.
## Save keys (additive): floor flags "dojo_<id>_f<n>" in Game.flags (n from 1), the badge in Game.dojos_beaten.
## The run itself lives in memory only (Game.dojo_run).

const DIR := "res://data/dojos/"
const SAMPLE := "_sample"

var dojo_id := ""
var data: Dictionary = {}
var floor_i := 0  ## index into stages
var rematch := false
var fallback := false  ## the file was missing: running _sample.json under this id
var carried: Dictionary = {}  ## popple uid -> HP carried to the next floor (-1 = the hero)
var pick: Array[int] = []
var floors_won: Array[int] = []  ## floors cleared during this run
var _band: Array = []  ## [file lo, file hi, map lo, map hi] for scaled_level


static func path_for(id: String) -> String:
	return DIR + id + ".json"


## A dojo file as a Dictionary, or _sample.json (with "_fallback": true) when the file is missing or broken.
static func load_dojo(id: String) -> Dictionary:
	var p := path_for(id)
	if FileAccess.file_exists(p):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary and not (d as Dictionary).get("stages", []).is_empty():
			return d
		push_warning("dojo file %s did not parse; using the sample" % p)
	elif id != SAMPLE:
		push_warning("dojo file %s is missing; using the sample" % p)
	var s: Variant = JSON.parse_string(FileAccess.get_file_as_string(path_for(SAMPLE)))
	var out: Dictionary = s if s is Dictionary else {}
	out["_fallback"] = true
	return out


## Every dojo file id in data/dojos (sample and rules files start with "_").
static func file_ids(include_private := false) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		var fn := f.trim_suffix(".remap").trim_suffix(".import")
		if fn.ends_with(".json") and (include_private or not fn.begins_with("_")):
			var id := fn.get_basename()
			if id != "_rules" and not out.has(id):
				out.append(id)
	out.sort()
	return out


static func create(id: String, flags: PackedStringArray = PackedStringArray(), badges: PackedStringArray = PackedStringArray()) -> DojoRun:
	var r := DojoRun.new()
	r.dojo_id = id
	r.data = load_dojo(id)
	r.fallback = r.data.get("_fallback", false)
	r.rematch = r.badge() != "" and badges.has(r.badge())
	r.floor_i = r.first_floor(flags, badges)
	return r


func stages() -> Array:
	return data.get("stages", [])


func stage_count() -> int:
	return stages().size()


func stage() -> Dictionary:
	var s := stages()
	return s[clampi(floor_i, 0, s.size() - 1)] if not s.is_empty() else {}


func is_boss() -> bool:
	return String(stage().get("kind", "")) == "boss"


func is_encounter() -> bool:
	return String(data.get("kind", "dojo")) == "encounter"


func badge() -> String:
	if fallback:
		return dojo_id if dojo_id != SAMPLE else ""  # the sample stands in for a missing file: keep the real badge id
	return String(data.get("reward", {}).get("badge", dojo_id))


func display_name() -> String:
	return String(data.get("name", dojo_id))


func master() -> Dictionary:
	return data.get("master", {})


func team_max() -> int:
	return int(data.get("team_max", TacticsRules.num("turn", "team_max", 4)))


## v0.6 systems: roster levels follow the map (Progression.dojo_level). The file's own level band (lowest to
## highest non-wild unit over all floors) is mapped onto [dojo_level(town), dojo_level(town, boss)], so the
## designer's shape (who is a level above whom) is kept while the numbers follow data/progression.json.
## An encounter, or a dojo in an unknown town, keeps the file's levels.
func scaled_level(file_level: int) -> int:
	if _band.is_empty():
		_band = [0, 0, 0, 0]
		var ti := Progression.town_index(String(data.get("town", "")))
		if not is_encounter() and ti > 0:
			var lo := 999
			var hi := 0
			for s in stages():
				for u in s.get("units", []):
					if String(u.get("kind", "popple")) != "wild":
						lo = mini(lo, int(u.get("level", 5)))
						hi = maxi(hi, int(u.get("level", 5)))
			if hi >= lo:
				_band = [lo, hi, Progression.dojo_level(ti), Progression.dojo_level(ti, true)]
	if _band[2] == 0:
		return maxi(1, file_level)
	if _band[1] == _band[0]:
		return maxi(1, int(_band[2]) + file_level - int(_band[0]))
	var k := clampf(float(file_level - int(_band[0])) / float(int(_band[1]) - int(_band[0])), 0.0, 1.0)
	return maxi(1, int(round(lerpf(float(_band[2]), float(_band[3]), k))))


## The floor flag for floor index i: "dojo_<id>_f<i+1>".
func flag_for(i: int) -> String:
	return "dojo_%s_f%d" % [dojo_id, i + 1]


## Where a visit starts: the badge means a rematch of the master; otherwise the first floor not yet cleared.
func first_floor(flags: PackedStringArray, badges: PackedStringArray) -> int:
	var n := stage_count()
	if n == 0:
		return 0
	if badge() != "" and badges.has(badge()):
		return n - 1
	var i := 0
	while i < n - 1 and flags.has(flag_for(i)):
		i += 1
	return i


## After a floor is won: "next" (another floor waits) or "done" (that was the boss / the last stage).
func on_floor_won() -> String:
	if not floors_won.has(floor_i):
		floors_won.append(floor_i)
	if is_boss() or floor_i >= stage_count() - 1:
		return "done"
	return "next"


func advance() -> void:
	floor_i = mini(floor_i + 1, stage_count() - 1)


## Rewards are paid on the first clear only: a floor whose flag is set (or any floor of a held badge) pays nothing,
## a master rematch pays half.
func reward_scale(flags: PackedStringArray, badges: PackedStringArray) -> float:
	if rematch or (badge() != "" and badges.has(badge())):
		return 0.5 if is_boss() else 0.0
	if not is_boss() and flags.has(flag_for(floor_i)):
		return 0.0
	return 1.0


func stage_reward() -> Dictionary:
	var r: Variant = stage().get("reward", {})
	if (r as Dictionary).is_empty() and is_boss():
		r = data.get("reward", {})
	return r


## HP for the next floor: +30% of max HP; knocked out comes back at 30%. `over` = a dojo's own "floor" block
## ({"heal", "revive"}, optional): see rest_between.
static func heal_between(hp: int, max_hp: int, over: Dictionary = {}) -> int:
	var heal := float(over.get("heal", TacticsRules.num("floor", "heal", 0.30)))
	var revive := float(over.get("revive", TacticsRules.num("floor", "revive", 0.30)))
	if hp <= 0:
		return maxi(1, int(round(max_hp * revive)))
	return mini(max_hp, hp + int(round(max_hp * heal)))


## heal_between with this dojo's own numbers (data "floor": {"heal": 0.5, "revive": 0.4}; the Rootstone garden's
## moss mends more between its four floors).
func rest_between(hp: int, max_hp: int) -> int:
	var over: Variant = data.get("floor", {})
	return heal_between(hp, max_hp, over if over is Dictionary else {})


func floor_label() -> String:
	return "Floor %d of %d" % [floor_i + 1, stage_count()]
