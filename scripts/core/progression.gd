class_name Progression
extends RefCounted
## Hero and Popple levels: XP sources and the stat gains shown on the level-up card.
## Curve and KO XP come from combat.md 2.2 (Stats.xp_to_next, Stats.xp_for_ko).

const DOJO_WIN_BONUS := 60  ## hero XP for winning a dojo trial, on top of KO XP
const HERO_SHARE := 1.0  ## hero gets full KO XP for wild Popples calmed by anyone in the party


## Adds XP to a level/xp pair. Returns {level, xp, gained}.
static func add_xp(level: int, xp: int, amount: int) -> Dictionary:
	var gained := 0
	xp += amount
	while level < Stats.LEVEL_CAP and xp >= Stats.xp_to_next(level):
		xp -= Stats.xp_to_next(level)
		level += 1
		gained += 1
	return {"level": level, "xp": xp, "gained": gained}


## Stat gains between two levels of a base stat line, for the level-up card.
static func gains(base: Stats, from_level: int, to_level: int) -> Dictionary:
	var a := base.at_level(from_level)
	var b := base.at_level(to_level)
	return {"HP": b.hp - a.hp, "POW": b.pwr - a.pwr, "GRD": b.grd - a.grd, "SPR": b.spr - a.spr, "SPD": b.spd - a.spd}
