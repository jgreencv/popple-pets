class_name BattleContract
extends RefCounted
## v0.6 timed Light Contract inside a dojo battle (DOJO-COMBAT-v0.6.md 3): the window state of each wild guest as
## pure functions. The window opens when a guest is at or below 35% HP (and above 0), lasts 2 of the hero's turns,
## and a second chance opens once at 15% or below. The chance is Contract.check's chance plus up to +15% the
## lower the guest's HP is, capped at 95%.
##
## Numbers: `numbers()` is the one adapter to the systems lane. If scripts/core/contract.gd publishes a WINDOW
## dictionary (open_hp, turns, ...), it wins; otherwise data/dojos/_rules.json "contract" is used. This farm never
## edits contract.gd and builds no second timer.
##
## State per guest: {state: "closed" | "open" | "spent", turns: int, first_used: bool, second_used: bool, tries: int}

const DEFAULTS := {"open_hp": 0.35, "turns": 2, "second_hp": 0.15, "bonus_max": 0.15, "max_chance": 0.95, "recover_hp": 0.40, "join_hp": 0.5}


## The window numbers: Contract.WINDOW (when the systems lane publishes it) over _rules.json over the defaults.
static func numbers() -> Dictionary:
	var out := DEFAULTS.duplicate()
	out.merge(TacticsRules.section("contract"), true)
	out["open_hp"] = float(Contract.CAPTURE.get("break_free_hp", out["open_hp"]))
	out["second_hp"] = float(Contract.CAPTURE.get("downed_at", out["second_hp"]))
	out["max_chance"] = float(Contract.COMPAT.get("max_chance", out["max_chance"]))
	var consts: Dictionary = (Contract as Script).get_script_constant_map()
	if consts.get("WINDOW") is Dictionary:
		var w: Dictionary = consts["WINDOW"]
		for k in ["open_hp", "turns", "second_hp", "recover_hp"]:
			if w.has(k):
				out[k] = w[k]
	return out


static func new_state() -> Dictionary:
	return {"state": "closed", "turns": 0, "first_used": false, "second_used": false, "tries": 0}


## Should the window open now for a guest at `hp_frac` (0..1)?
static func should_open(s: Dictionary, hp_frac: float) -> bool:
	if s["state"] != "closed" or hp_frac <= 0.0:
		return false
	var n := numbers()
	if not s["first_used"]:
		return hp_frac <= float(n["open_hp"]) + 0.00001
	return not s["second_used"] and hp_frac <= float(n["second_hp"]) + 0.00001


static func open(s: Dictionary) -> void:
	if s["first_used"]:
		s["second_used"] = true
	s["first_used"] = true
	s["state"] = "open"
	s["turns"] = int(numbers()["turns"])
	s["tries"] = 0


static func is_open(s: Dictionary) -> bool:
	return s["state"] == "open"


## The hero's turn ended: one pip goes. Returns true when the window just ran out (missed).
static func tick_hero_turn(s: Dictionary, tutorial: bool = false) -> bool:
	if s["state"] != "open" or tutorial:
		return false
	s["turns"] = int(s["turns"]) - 1
	if int(s["turns"]) <= 0:
		s["state"] = "closed"
		return true
	return false


## The contract was tried (once per window): success ends it for good, failure closes the window (the guest bolts).
static func tried(s: Dictionary, ok: bool) -> void:
	s["tries"] = int(s["tries"]) + 1
	s["state"] = "spent" if ok else "closed"
	s["turns"] = 0


## The battle chance: base + up to +0.15 the lower the HP is below 35%, capped at max_chance (95%).
static func chance(base: float, hp_frac: float, tutorial: bool = false) -> float:
	if tutorial:
		return 1.0
	var n := numbers()
	var open_hp := float(n["open_hp"])
	var bonus := float(n["bonus_max"]) * clampf(1.0 - hp_frac / open_hp, 0.0, 1.0)
	return clampf(base + bonus, 0.0, float(n["max_chance"]))


## A missed window: the guest recovers to 40% (never below where it is).
static func recover_hp(hp: int, max_hp: int) -> int:
	return maxi(hp, int(round(max_hp * float(numbers()["recover_hp"]))))


## TEMPORARY (remove when the systems lane publishes Game.complete_contract): the result application from
## contract_panel.gd, so the battle and the field give the same thing. `game` is the Game autoload.
## Returns "party" / "harvest" on success, "" on failure.
static func apply_result(game: Object, species_id: StringName, level: int, ok: bool) -> String:
	if not ok:
		game.call("add_essence", -float(Contract.ESSENCE["fail_cost"]))
		return ""
	game.call("add_essence", -float(Contract.ESSENCE["contract_cost"]))
	var p := Popple.create(game.get("db").get_species(species_id), level)
	p.hp = maxi(1, int(round(p.max_hp() * float(numbers()["join_hp"]))))
	p.bond = Contract.BOND["contracted"]
	var where: String = game.get("party").add(p)
	var list: PackedStringArray = game.get("contracted")
	if not list.has(String(species_id)):
		list.append(String(species_id))
		game.set("contracted", list)
	return where
