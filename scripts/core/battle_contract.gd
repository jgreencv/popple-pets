class_name BattleContract
extends RefCounted
## v0.6 timed Light Contract inside a dojo battle (DOJO-COMBAT-v0.6.md 3): the window state of each wild guest as
## pure functions. A dojo fight is turn-based, so the window is counted in the hero's turns, but every other number
## is the systems lane's (scripts/core/contract_window.gd, data/contract.json), so the field and the battle follow
## one rule set:
##   - it opens when a guest is weakened to ContractWindow.weaken_at() of its HP (and above 0),
##   - the chance is ContractWindow.chance() (calm floor, quick offer on the first turn, retries, first contracts,
##     low Essence), with the same explaining lines,
##   - a window that runs out, or an offer that fails, leaves the guest at ContractWindow.recover_frac(); weaken it
##     again to reopen the window (each retry adds to the chance).
## Only the turn count and the cap on windows per guest are battle numbers (data/dojos/_rules.json "contract").
## This farm never edits contract.gd / contract_window.gd and builds no second timer.
##
## State per guest: {state: "closed" | "open" | "spent", turns, total, tries, windows}

const DEFAULTS := {"turns": 2, "max_windows": 3}


## The window numbers: ContractWindow / Contract for everything shared, _rules.json for the two battle numbers.
static func numbers() -> Dictionary:
	var out := DEFAULTS.duplicate()
	var sec := TacticsRules.section("contract")
	for k in DEFAULTS:
		if sec.has(k):
			out[k] = sec[k]
	out["open_hp"] = ContractWindow.weaken_at()
	out["recover_hp"] = ContractWindow.recover_frac(false)
	out["fail_hp"] = ContractWindow.recover_frac(true)
	out["join_hp"] = float(Contract.CAPTURE.get("join_hp", 0.5))
	return out


static func new_state() -> Dictionary:
	return {"state": "closed", "turns": 0, "total": 0, "tries": 0, "windows": 0}


## Should the window open now for a guest at `hp_frac` (0..1)? It reopens every time the guest is weakened again,
## up to max_windows per fight.
static func should_open(s: Dictionary, hp_frac: float) -> bool:
	if s["state"] != "closed" or hp_frac <= 0.0:
		return false
	var n := numbers()
	return int(s.get("windows", 0)) < int(n["max_windows"]) and hp_frac <= float(n["open_hp"]) + 0.00001


static func open(s: Dictionary) -> void:
	s["state"] = "open"
	s["turns"] = int(numbers()["turns"])
	s["total"] = s["turns"]
	s["windows"] = int(s.get("windows", 0)) + 1


static func is_open(s: Dictionary) -> bool:
	return s.get("state", "") == "open"


## The hero's turn ended: one pip goes. Returns true when the window just ran out (missed; counts as a try).
static func tick_hero_turn(s: Dictionary, tutorial: bool = false) -> bool:
	if s["state"] != "open" or tutorial:
		return false
	s["turns"] = int(s["turns"]) - 1
	if int(s["turns"]) <= 0:
		close_missed(s)
		return true
	return false


## The window ran out (or the hero fell): closed, and the guest remembers the try.
static func close_missed(s: Dictionary) -> void:
	s["state"] = "closed"
	s["turns"] = 0
	s["tries"] = int(s["tries"]) + 1


## The contract was offered: success ends it for good, failure closes the window (the guest bolts).
static func tried(s: Dictionary, ok: bool) -> void:
	s["tries"] = int(s["tries"]) + 1
	s["state"] = "spent" if ok else "closed"
	s["turns"] = 0


## The offer's chance right now, from the shared rule: {chance, lines, quick, guaranteed}. `compat` is
## Contract.check's "compat" (0..100); the turns left stand in for the seconds left, so the first turn of a
## window is the quick offer.
static func chance(s: Dictionary, compat: int, contracts_made: int, essence: float, tutorial: bool = false) -> Dictionary:
	if tutorial:
		return {"chance": 1.0, "lines": PackedStringArray(["Your first contract: take your time"]), "quick": true, "guaranteed": true}
	return ContractWindow.chance(compat, float(s.get("turns", 0)), float(maxi(1, int(s.get("total", 1)))), contracts_made,
		int(s.get("tries", 0)), essence, float(Contract.ESSENCE["contract_cost"]))


## HP after a window closes without a contract: the shared recover fractions (never below where it is).
static func recover_hp(hp: int, max_hp: int, after_failed_offer: bool = false) -> int:
	return maxi(hp, int(round(max_hp * ContractWindow.recover_frac(after_failed_offer))))


## TEMPORARY (remove when the systems lane publishes a Game.complete_contract helper; at test c406297 there is
## none, the field applies the result inside ContractPanel._offer): the same result application, so the battle
## and the field give the same thing, including the contract XP. `game` is the Game autoload.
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
	var first := not list.has(String(species_id))
	if first:
		list.append(String(species_id))
		game.set("contracted", list)
	game.call("award_contract_xp", level, first)
	return where
