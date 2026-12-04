class_name Damage
extends RefCounted
## Damage formula. Source: farm/development/combat/combat.md 2.3.
##   dmg = max(1, floor(power * A/(A+D) * (0.6 + 0.05*L) * type * height * terrain * flank * combo * crit * variance * (1 - shield)))
##   physical: A = POW, D = GRD ; spirit: A = SPR, D = (SPR + GRD)/2
## Action (field) combat uses the same formula at x0.35 power with no variance (combat.md 3.2).

const ACTION_POWER_SCALE := 0.35
const CRIT_MULT := 1.5


class Result:
	extends RefCounted
	var amount: int = 1
	var crit: bool = false
	var type_mult: float = 1.0


## attacker / defender: Stats already at level. Pass rng = null for no variance and no crits.
static func compute(move: MoveData, attacker: Stats, attacker_level: int, defender: Stats,
		defender_types: Array, opts: Dictionary = {}, rng: RandomNumberGenerator = null) -> Result:
	var r := Result.new()
	var a: float
	var d: float
	if move.kind == MoveData.Kind.SPIRIT:
		a = attacker.spr
		d = (defender.spr + defender.grd) / 2.0
	else:
		a = attacker.pwr
		d = defender.grd
	d *= float(opts.get("def_mod", 1.0))
	var power := float(move.power) * float(opts.get("power_scale", 1.0))
	r.type_mult = Elements.multiplier(move.element, defender_types)
	var height := clampf(1.0 + 0.1 * float(opts.get("height_diff", 0)), 0.8, 1.3)
	var terrain := float(opts.get("terrain", 1.0))
	var flank := float({"front": 1.0, "side": 1.1, "rear": 1.25}.get(opts.get("flank", "front"), 1.0))
	var combo := 1.5 if opts.get("combo", false) else 1.0
	var crit := 1.0
	var variance := 1.0
	if opts.get("force_crit", false):
		crit = CRIT_MULT
		r.crit = true
	if rng != null:
		var crit_chance := 0.05 + 0.01 * maxi(0, int(opts.get("bond_tier", 1)) - 1)
		if not r.crit and rng.randf() < crit_chance:
			crit = CRIT_MULT
			r.crit = true
		if not opts.get("no_variance", false):
			variance = rng.randf_range(0.9, 1.1)
	var shield := clampf(float(opts.get("shield", 0.0)), 0.0, 1.0)
	var level_mult := 0.6 + 0.05 * attacker_level
	var raw := power * a / maxf(1.0, a + d) * level_mult * r.type_mult * height * terrain * flank * combo * crit * variance * (1.0 - shield)
	r.amount = maxi(1, int(floor(raw)))
	return r


## Field / action-combat variant: x0.35 power, no variance (crits still allowed if rng given).
static func compute_action(move: MoveData, attacker: Stats, attacker_level: int, defender: Stats,
		defender_types: Array, rng: RandomNumberGenerator = null) -> Result:
	return compute(move, attacker, attacker_level, defender, defender_types,
		{"power_scale": ACTION_POWER_SCALE, "no_variance": true}, rng)
