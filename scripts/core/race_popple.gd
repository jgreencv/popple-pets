class_name RacePopple
extends RefCounted
## v0.6 race x Popple interaction for the field, in one place: who warms to whom (kinship), how a wild Popple
## greets the hero, which Popple command a race does better, heavy-mount bond. Derived from the RaceData numbers
## that already exist; the few new numbers are in data/race_actions.json ("kinship", "command_bonus",
## "mount_bond"). Pure functions, unit tested. Wild behaviour and the contract timer do not call these yet.

const KIN := "kin"
const FRIENDLY := "friendly"
const NEUTRAL := "neutral"


## "kin": the Popple's element is one of the race's bond elements, or its line one of the race's bond lines (for
## the race that bonds with whoever it meets first: the line of the first contracted Popple, `first_line`).
## "friendly": its element is a Resonance or Light Contract element of the race, or it lives in one of the race's
## Light Contract habitats. Else "neutral".
static func kinship(race: RaceData, sp: PoppleSpecies, first_line: String = "") -> String:
	if race == null or sp == null:
		return NEUTRAL
	var line := PoppleAffinity.line_id(sp)
	for el in sp.elements:
		if race.bond_elements.has(el):
			return KIN
	if race.bond_lines.has(line):
		return KIN
	if race.resonance_first_contract and first_line != "" and line == first_line:
		return KIN
	for el in sp.elements:
		if race.resonance_fast.has(el) or race.compat_elements.has(el):
			return FRIENDLY
	var hab := sp.habitat.to_lower()
	for k in race.compat_habitats:
		if hab.contains(String(k)):
			return FRIENDLY
	return NEUTRAL


static func _kin_row(k: String) -> Dictionary:
	var t: Dictionary = RaceActions.data().get("kinship", {})
	var r: Variant = t.get(k, {})
	return r if r is Dictionary else {}


## How a wild Popple takes to the hero: {kinship, flee_mult, contract_time_mult}. `night` adds the race's Light
## Contract night bonus to the contract time (Yomayu).
static func greeting(race: RaceData, sp: PoppleSpecies, night: bool = false, first_line: String = "") -> Dictionary:
	var k := kinship(race, sp, first_line)
	var row := _kin_row(k)
	var ct := float(row.get("contract_time_mult", 1.0))
	if night and race != null and k != NEUTRAL:
		ct *= race.compat_night_mult
	return {"kinship": k, "flee_mult": float(row.get("flee_mult", 1.0)), "contract_time_mult": ct}


## Race bonus on a Popple command: {cooldown_mult, duration_mult, amount_mult}. `effect` is the SkillData effect
## ("pets", "pair", "treat", "stack", "regroup") or "heal" for heal skills; `lead_element` the lead Popple's
## element (Elements.Type, -1 if none).
static func command_bonus(race: RaceData, effect: String, lead_element: int = -1, night: bool = false) -> Dictionary:
	var out := {"cooldown_mult": 1.0, "duration_mult": 1.0, "amount_mult": 1.0}
	if race == null:
		return out
	var row: Variant = (RaceActions.data().get("command_bonus", {}) as Dictionary).get(String(race.id), {})
	if not row is Dictionary or not (row.get("effects", []) as Array).has(effect):
		return out
	if row.has("lead_element") and Elements.from_name(String(row["lead_element"])) != lead_element:
		return out
	if bool(row.get("night_only", false)) and not night:
		return out
	for k in out.keys():
		out[k] = float(row.get(k, 1.0))
	return out


## Mount bond growth multiplier (Iwabe: heavy lines x1.25). `mount_line` is any species id of the mount's line.
static func mount_bond_mult(race: RaceData, mount_line: String) -> float:
	if race == null:
		return 1.0
	var row: Variant = (RaceActions.data().get("mount_bond", {}) as Dictionary).get(String(race.id), {})
	if row is Dictionary and (row.get("lines", []) as Array).has(mount_line):
		return float(row.get("mult", 1.0))
	return 1.0


## Three short lines for any screen that wants them: the active, the passive, who the race is kin to.
static func summary(race: RaceData) -> PackedStringArray:
	var out := PackedStringArray()
	if race == null:
		return out
	var a := RaceActions.active(String(race.id))
	var p := RaceActions.passive(String(race.id))
	out.append("%s: %s" % [a.get("name", "?"), a.get("text", "")])
	out.append("%s: %s" % [p.get("name", "?"), p.get("text", "")])
	var kin := PackedStringArray()
	for el in race.bond_elements:
		kin.append(Elements.name_of(int(el)))
	if not race.bond_lines.is_empty():
		kin.append("%d Popple lines" % race.bond_lines.size())
	if race.resonance_first_contract:
		kin.append("your first Popple's line")
	out.append("Kin: %s" % (", ".join(kin) if not kin.is_empty() else "none"))
	return out
