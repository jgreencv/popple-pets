class_name CCResolve
extends RefCounted
## One hit, the same maths in both modes: Damage.compute with height, flank, airborne juggle and the fusion
## bonus. mode &"action" scales power by Damage.ACTION_POWER_SCALE (combat.md 3.2); mode &"turn" does not.
## The result says what each lane should show: amount, crit, type multiplier, launch, knock, KO.
## ctx: fusion (x1.5), force_crit (a perfect-dodge reward), scale (extra power scale), element (a kit's).

const JUGGLE := 1.15   ## a target in the air takes a little more


static func hit(m: Dictionary, attacker: CCUnit, defender: CCUnit, mode: StringName, ctx := {},
		rng: RandomNumberGenerator = null) -> Dictionary:
	var md := CCKits.to_move_data(m, String(ctx.get("element", "")))
	if not m.has("element") and attacker.element != Elements.Type.NEUTRAL:
		md.element = attacker.element
	var opts := {
		"height_diff": int(round(attacker.pos.y - defender.pos.y)),
		"flank": CCShapes.flank(attacker, defender),
		"combo": bool(ctx.get("fusion", false)),
		"terrain": JUGGLE if defender.airborne else 1.0,
		"no_variance": mode == &"action",
		"force_crit": bool(ctx.get("force_crit", false)),
		"shield": 0.0,
	}
	if mode == &"action":
		opts["power_scale"] = Damage.ACTION_POWER_SCALE * float(ctx.get("scale", 1.0))
	elif ctx.has("scale"):
		opts["power_scale"] = float(ctx["scale"])
	var r := Damage.compute(md, attacker.stats, attacker.level, defender.stats, defender.types, opts, rng)
	var taken := defender.take(r.amount)
	if bool(m.get("mark", 0)):
		defender.marks += int(m.get("mark", 1))
	var gain: Dictionary = CCDivinity.charge_rules(mode)
	if String(m.get("tag", "")) != "divinity":
		attacker.charge(float(gain.get("hit", 0.015)) if mode == &"action" else 0.0)
	defender.charge(float(gain.get("hurt", 0.0)))
	return {
		"amount": taken, "crit": r.crit, "type_mult": r.type_mult,
		"launch": float(m.get("launch", 0.0)), "knock": float(m.get("knock", 0.3)),
		"ko": not defender.alive(), "flank": opts["flank"],
	}
