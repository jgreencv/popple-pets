class_name PoppleAffinity
extends RefCounted
## Race Popple bonuses (races-classes.md section 3, "Popple affinity") applied to the existing v0.2 systems:
## bond growth, Essence decay (a benched Popple's bond drifting down), knowledge gain, Light Contract
## compatibility and Harvest worker slots. Plus the Resonance Gear passives that touch the same systems.
## Pure functions; numbers live in RaceData (data/races_classes_tuning.json). Unit tested.

const HARVEST_SLOTS := 3  ## Harvest worker slots before race bonuses (the Harvest itself is still a list)


static func primary_element(sp: PoppleSpecies) -> int:
	return sp.elements[0] if sp != null and not sp.elements.is_empty() else Elements.Type.NEUTRAL


static func line_id(sp: PoppleSpecies) -> String:
	if sp == null:
		return ""
	return String(sp.evolution[0].species_id) if not sp.evolution.is_empty() else String(sp.id)


## Bond growth multiplier for one Popple: race elements and lines, Resonance stage 2 of the gear.
static func bond_mult(race: RaceData, sp: PoppleSpecies, gear: GearSet = null) -> float:
	var m := 1.0
	var el := primary_element(sp)
	if race != null:
		m *= float(race.bond_elements.get(el, 1.0))
		m *= float(race.bond_lines.get(line_id(sp), 1.0))
	if gear != null:
		m *= gear.bond_mult(el)
	return m


## One tick of bond for a Popple (Contract.BOND rates): out with you it grows (race and gear bonuses, Yomayu
## rekindling below the "low" line); benched it drifts down (Hunfolk: slower). Returns the new bond.
static func tick_bond(race: RaceData, p: Popple, out: bool, dt: float, gear: GearSet = null, in_party := true) -> float:
	var b := p.bond
	if out:
		var g: float = Contract.BOND["out_per_sec"] * dt * bond_mult(race, p.species, gear)
		if race != null and b < Contract.BOND["low"]:
			g *= race.rekindle_mult
		b += g
	else:
		b += Contract.BOND["bench_per_sec"] * dt * (race.essence_decay_mult if race != null else 1.0)
	b = clampf(b, 0.0, Contract.BOND["max"])
	return maxf(b, bond_floor(race, p, in_party))


## Rillkin: Water Popples never drop below a floor while in the party.
static func bond_floor(race: RaceData, p: Popple, in_party := true) -> float:
	if race == null or not in_party or race.water_bond_floor <= 0.0:
		return 0.0
	return race.water_bond_floor if primary_element(p.species) == Elements.Type.WATER else 0.0


## Bond from a fight (a hit landed with this Popple), with the same multipliers.
static func bond_gain(race: RaceData, p: Popple, amount: float, gear: GearSet = null) -> float:
	var g := amount * bond_mult(race, p.species, gear)
	if race != null and p.bond < Contract.BOND["low"]:
		g *= race.rekindle_mult
	return g


## Knowledge gained by watching (seeing) a wild Popple. Ink Sage: +25% on every knowledge entry.
static func knowledge_mult(race: RaceData, class_id: String = "", watching := true) -> float:
	var m := race.knowledge_see_mult if race != null and watching else 1.0
	if class_id == "ink_sage":
		m *= 1.25
	return m


## Light Contract compatibility multiplier for a wild species.
static func compat_mult(race: RaceData, sp: PoppleSpecies, gear: GearSet = null, night := false, harvest_town := false) -> float:
	var m := 1.0
	var el := primary_element(sp)
	if race != null:
		var hab := sp.habitat.to_lower() if sp != null else ""
		var best := 1.0
		for k in race.compat_habitats:
			if hab.contains(String(k)):
				best = maxf(best, float(race.compat_habitats[k]))
		m *= best
		m *= float(race.compat_elements.get(el, 1.0))
		if night:
			m *= race.compat_night_mult
		if harvest_town:
			m *= race.compat_harvest_town_mult
	if gear != null:
		m *= gear.compat_mult(el)
	return m


static func harvest_slots(race: RaceData) -> int:
	return HARVEST_SLOTS + (race.harvest_slots_bonus if race != null else 0)


## Resonance gain multiplier for an element: x race.resonance_rate on the race's fast elements.
static func resonance_rate(race: RaceData, el: int, first_contract_el: int = -1) -> float:
	if race == null:
		return 1.0
	if race.resonance_fast.has(el) or (race.resonance_first_contract and el == first_contract_el and el >= 0):
		return race.resonance_rate
	return 1.0
