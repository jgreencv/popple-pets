class_name ClassRules
extends RefCounted
## Race x class rules (farm/races-classes/DECISIONS.md 1 + races-classes.md 9.2). Pure functions, unit tested.
##
## * Non-human races take only the classes on their affinity list (hard lock).
## * The story boy and girl are Hunfolk, the one `flexible` race: they take ANY class, at a lower base output.
## * A race on a strong-affinity class gets +10% output (Knack) and +5% growth on the class's main stats (doc 9.2).
## * The boy and girl catch up through gear Resonance and Popple bond: a bonus that grows with the set's Resonance
##   stage and the party's average bond, capped at the aligned-race output. Fully geared (stage 3) with devoted
##   Popples (average bond 75+), a Hunfolk hero matches an aligned race exactly.
## "Output" multiplies the hero's attack and skill power (field and grid).

const STRONG_OUTPUT := 1.10  ## doc proposal: +10% Knack on a strong class
const NORMAL_OUTPUT := 1.00
const STRONG_GROWTH := 1.05  ## doc proposal: +5% growth on the class's main stats
## Hunfolk heroes (flexible): any class. On their own affinity list they work at normal output (no strong bonus:
## that is the price of being flexible); off the list at a lower base.
const FLEX_LISTED_OUTPUT := 1.00
const FLEX_BASE_OUTPUT := 0.90
## Catch-up: up to +0.20, half from Resonance stage (0..3), half from average party bond (full at 75 = "devoted").
const CATCHUP_MAX := 0.20
const CATCHUP_STAGE_WEIGHT := 0.5
const CATCHUP_BOND_FULL := 75.0
const MAX_STAGE := 3


# v0.6.3 race x class lock (Jerome, Dec 7 2026): the paths each race can take. Hunfolk take everything.
# "mechanic" is a new Rillkin-only class still in design: listed here so it opens the day its data lands.
const RACE_PATHS := {
	"sagiri": ["sword_master"],
	"rillkin": ["beast_tamer", "mechanic"],
	"iwabe": ["light_bearer"],
	"yomayu": ["light_bearer"],
}


## True when the race may walk this path at all (races without an entry, such as Hunfolk, take every path).
static func path_open(race: RaceData, path_id: String) -> bool:
	if race == null:
		return false
	var lock: Variant = RACE_PATHS.get(String(race.id))
	return lock == null or (lock as Array).has(path_id)


## The lock covers the starting classes of a path (tier "path"). Branch and advanced classes keep their own race
## lists until the advanced class review.
static func _start_locked(race: RaceData, class_id: String) -> bool:
	var cd := RaceClassDB.cls(class_id)
	return cd != null and cd.tier == "path" and not path_open(race, cd.path)


static func can_take(race: RaceData, class_id: String) -> bool:
	if race == null:
		return false
	if _start_locked(race, class_id):
		return false
	if _open_to_all(class_id):
		return true
	return race.flexible or race.class_affinities.has(class_id)


## v0.4b: the three starting paths (and the new memo branches, which carry no race list yet) are open to every race
## that may walk the path (v0.6.3: see RACE_PATHS).
static func _open_to_all(class_id: String) -> bool:
	var cd := RaceClassDB.cls(class_id)
	return cd != null and (cd.tier == "path" or (cd.races.is_empty() and cd.path != ""))


## v0.4b: a race's affinity for a whole path: "strong" if it is strong on any class under the path, "normal" if it
## can take one, else "flex" (open to every race at the lower FLEX_BASE_OUTPUT).
static func path_affinity(race: RaceData, path_id: String) -> String:
	if race == null:
		return "locked"
	var best := "flex"
	for id in RaceClassDB.classes_in_path(path_id):
		var a := race.affinity(id)
		if a == "strong":
			return "strong"
		if a == "normal":
			best = "normal"
	return best


## "strong" | "normal" | "flex" (Hunfolk off their list) | "locked"
static func affinity(race: RaceData, class_id: String) -> String:
	if race == null or _start_locked(race, class_id):
		return "locked"
	if _open_to_all(class_id):
		return path_affinity(race, RaceClassDB.path_of(class_id))
	var a := race.affinity(class_id)
	if a == "strong" or a == "normal":
		return a
	return "flex" if race.flexible else "locked"


## The class ids a race can start as, in display order: strong first, then normal, then (Hunfolk only) the rest.
static func valid_classes(race: RaceData, all_ids: Array = RaceClassDB.CLASS_ORDER) -> Array[String]:
	var out: Array[String] = []
	for want in ["strong", "normal", "flex"]:
		for id in all_ids:
			if affinity(race, String(id)) == want:
				out.append(String(id))
	return out


static func base_output(race: RaceData, class_id: String) -> float:
	match affinity(race, class_id):
		"strong":
			return FLEX_LISTED_OUTPUT if race.flexible else STRONG_OUTPUT
		"normal":
			return FLEX_LISTED_OUTPUT if race.flexible else NORMAL_OUTPUT
		"flex":
			return FLEX_BASE_OUTPUT
	return 0.0


## 0..CATCHUP_MAX for the flexible race; 0 for every other race. `stage` is the equipped set's attuned stage (0..3).
static func catchup_bonus(race: RaceData, stage: int, avg_bond: float) -> float:
	if race == null or not race.flexible:
		return 0.0
	var s := clampf(float(stage) / MAX_STAGE, 0.0, 1.0)
	var b := clampf(avg_bond / CATCHUP_BOND_FULL, 0.0, 1.0)
	return CATCHUP_MAX * (CATCHUP_STAGE_WEIGHT * s + (1.0 - CATCHUP_STAGE_WEIGHT) * b)


## Final output multiplier. The catch-up never lifts a hero above an aligned race (STRONG_OUTPUT).
static func output(race: RaceData, class_id: String, stage: int = 0, avg_bond: float = 0.0) -> float:
	var base := base_output(race, class_id)
	if base <= 0.0:
		return 0.0
	if race.flexible:
		return minf(STRONG_OUTPUT, base + catchup_bonus(race, stage, avg_bond))
	return base


## Doc stat (hp, sp, atk, def, mag, res, spd) -> Stats field. SPR is the game's magic stat (attack and defence),
## so it takes the average of MAG and RES. SP has no stat line yet (battle SP is fixed), so it is unused.
static func race_growth(race: RaceData, field: String) -> float:
	if race == null:
		return 1.0
	match field:
		"hp":
			return race.growth_of("hp")
		"pwr":
			return race.growth_of("atk")
		"grd":
			return race.growth_of("def")
		"spr":
			return (race.growth_of("mag") + race.growth_of("res")) / 2.0
		"spd":
			return race.growth_of("spd")
	return 1.0


static func growth_mult(race: RaceData, cd: ClassData, field: String) -> float:
	var g := race_growth(race, field)
	if cd != null and affinity(race, String(cd.id)) == "strong" and cd.main_stats.has(field):
		g *= STRONG_GROWTH
	return g


## Hero stats at a level: the class base line, with the level-growth part of each stat scaled by growth_mult
## (combat.md 2.2 curve: HP = base * (1 + L/8 * g) + 5, others = base * (1 + L/10 * g)).
static func hero_stats(race: RaceData, cd: ClassData, level: int) -> Stats:
	var b := cd.base_stats if cd != null and cd.base_stats != null else Stats.make(46, 46, 40, 40, 50)
	var s := Stats.new()
	s.hp = int(floor(b.hp * (1.0 + level / 8.0 * growth_mult(race, cd, "hp")))) + 5
	s.pwr = int(floor(b.pwr * (1.0 + level / 10.0 * growth_mult(race, cd, "pwr"))))
	s.grd = int(floor(b.grd * (1.0 + level / 10.0 * growth_mult(race, cd, "grd"))))
	s.spr = int(floor(b.spr * (1.0 + level / 10.0 * growth_mult(race, cd, "spr"))))
	s.spd = int(floor(b.spd * (1.0 + level / 10.0 * growth_mult(race, cd, "spd"))))
	return s


static func avg_bond(popples: Array) -> float:
	if popples.is_empty():
		return 0.0
	var t := 0.0
	for p in popples:
		t += (p as Popple).bond
	return t / popples.size()


## "STRONG +10%" style label for menus.
static func output_label(race: RaceData, class_id: String) -> String:
	var a := affinity(race, class_id)
	var pct := int(round((base_output(race, class_id) - 1.0) * 100.0))
	var sign := "+" if pct > 0 else ""
	match a:
		"strong":
			return "STRONG" if race.flexible else "STRONG %s%d%%" % [sign, pct]
		"normal":
			return "NORMAL"
		"flex":
			return "ANY CLASS %d%%" % pct
	return "LOCKED"
