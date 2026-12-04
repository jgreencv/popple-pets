class_name Stats
extends Resource
## A stat block plus the level curve. Source: farm/development/combat/combat.md 2.1-2.2.

@export var hp: int = 40
@export var pwr: int = 40  ## POW in combat.md (named pwr because pow() is a GDScript builtin)
@export var grd: int = 40
@export var spr: int = 40
@export var spd: int = 50

const LEVEL_CAP := 50


static func make(p_hp: int, p_pow: int, p_grd: int, p_spr: int, p_spd: int) -> Stats:
	var s := Stats.new()
	s.hp = p_hp
	s.pwr = p_pow
	s.grd = p_grd
	s.spr = p_spr
	s.spd = p_spd
	return s


## HP at level L: floor(base_hp * (1 + L/8)) + 5
static func hp_at(base_hp: int, level: int) -> int:
	return int(floor(base_hp * (1.0 + level / 8.0))) + 5


## Other stats: floor(base * (1 + L/10))
static func stat_at(base: int, level: int) -> int:
	return int(floor(base * (1.0 + level / 10.0)))


## XP to the next level: floor(12 * L^1.5 + 20)
static func xp_to_next(level: int) -> int:
	return int(floor(12.0 * pow(level, 1.5) + 20.0))


## XP from a KO: floor(8 * enemy_level), x1.5 against a trainer's Popple.
static func xp_for_ko(enemy_level: int, trainer: bool) -> int:
	return int(floor(8.0 * enemy_level * (1.5 if trainer else 1.0)))


## Returns a new Stats scaled to a level.
func at_level(level: int) -> Stats:
	return Stats.make(hp_at(hp, level), stat_at(pwr, level), stat_at(grd, level), stat_at(spr, level), stat_at(spd, level))


## Extra move cells from speed: +1 per 25 SPD above 50, max +2.
static func move_bonus(spd_value: int) -> int:
	return clampi(int(floor(maxf(0.0, spd_value - 50) / 25.0)), 0, 2)
