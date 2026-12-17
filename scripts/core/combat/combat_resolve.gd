class_name CombatResolve
extends RefCounted
## Shared combat core: one hit of a skill or fusion, through the existing damage formula (scripts/core/damage.gd).
## ctx: mode "turn" | "action", height_diff (attacker level - target level), flank front | side | rear,
## chain_step 0..2 (chain bonus), fusion (bool: combo x1.5), rng (RandomNumberGenerator or null).

static func hit(skill: Dictionary, attacker: CombatUnit, defender: CombatUnit, ctx: Dictionary = {}) -> Damage.Result:
	var move := CombatSkills.to_move(skill)
	var opts := {
		"height_diff": int(ctx.get("height_diff", 0)),
		"flank": String(ctx.get("flank", "front")),
		"combo": bool(ctx.get("fusion", false)),
		"power_scale": CombatSkills.chain_bonus(int(ctx.get("chain_step", 0))) * float(ctx.get("power_scale", 1.0)),
	}
	if String(ctx.get("mode", "turn")) == "action":
		opts["power_scale"] = float(opts["power_scale"]) * Damage.ACTION_POWER_SCALE
		opts["no_variance"] = true
	var rng: RandomNumberGenerator = ctx.get("rng", null)
	return Damage.compute(move, attacker.stats(), attacker.level, defender.stats(), defender.types, opts, rng)


## Which side of the defender the attacker stands on, given the defender's facing (grid vectors).
static func flank(attacker_cell: Vector2i, defender_cell: Vector2i, defender_facing: Vector2i) -> String:
	var to := attacker_cell - defender_cell
	if to == Vector2i.ZERO or defender_facing == Vector2i.ZERO:
		return "front"
	var d := Vector2(to).normalized().dot(Vector2(defender_facing).normalized())
	if d > 0.5:
		return "front"
	if d < -0.5:
		return "rear"
	return "side"
