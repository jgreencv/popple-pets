class_name GearSet
extends RefCounted
## Resonance Gear (farm/systems/SYSTEMS-v0.1 + races-classes.md 7b). A class set that attunes to the elements of
## the Popples you fight and work beside. Progress is saved per element; attuning is free and can change any time.
##
## Numbers (proposal, see docs/V03-NUMBERS.md):
##   stage thresholds 40 / 150 / 400 Resonance per element
##   stage 1: +5% power on skills of that element (and Neutral skills: the set channels it)
##   stage 2: +10% bond growth with Popples of that element
##   stage 3: +10% Light Contract compatibility with that element
##   rarity: Common .. Mythical, a trim colour plus a small Resonance gain bonus
##   feeding (switching sets): per element the new set gains 1 stage-progress tier (= the stage 1 threshold) per
##     2 stages of the fed set, prorated, capped at stage 1 complete. Stages 2-3 still need time in use.

const THRESHOLDS := [0.0, 40.0, 150.0, 400.0]  ## Resonance needed for stage 0..3
const MAX_STAGE := 3
const RARITIES := ["Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical"]
const RARITY_TRIM := [Color("c6cce2"), Color("84d28a"), Color("6a8fd8"), Color("b8a2e8"), Color("e8b84a"), Color("ff9fb8")]
const RARITY_GAIN := [1.0, 1.05, 1.10, 1.15, 1.20, 1.30]
const STAGE1_SKILL_POWER := 0.05
const STAGE2_BOND_GROWTH := 0.10
const STAGE3_COMPAT := 0.10
const FEED_TIERS_PER_STAGE := 0.5  ## 1 tier per 2 fed stages
const AUTO := -1

var set_id: StringName = &""  ## the class whose starter set this is
var display_name: String = ""
var rarity: int = 0
## Elements.Type -> Resonance (float)
var progress: Dictionary = {}
## Elements.Type, or AUTO (follow the element with the most Resonance)
var attuned: int = AUTO
var uid: int = 0

static var _next_uid := 1


static func starter(cd: ClassData, p_rarity: int = 0) -> GearSet:
	var g := GearSet.new()
	g.uid = _next_uid
	_next_uid += 1
	g.set_id = cd.id if cd else &""
	g.display_name = cd.starter_set_name if cd and cd.starter_set_name != "" else "Traveller's Set"
	g.rarity = clampi(p_rarity, 0, RARITIES.size() - 1)
	return g


static func stage_for(amount: float) -> int:
	var s := 0
	for i in range(1, THRESHOLDS.size()):
		if amount >= THRESHOLDS[i]:
			s = i
	return s


## Continuous stage (e.g. 1.5 = halfway from stage 1 to stage 2), used by feeding.
static func stage_units(amount: float) -> float:
	var s := stage_for(amount)
	if s >= MAX_STAGE:
		return float(MAX_STAGE)
	var lo: float = THRESHOLDS[s]
	var hi: float = THRESHOLDS[s + 1]
	return s + (amount - lo) / (hi - lo)


func amount(el: int) -> float:
	return float(progress.get(el, 0.0))


func stage(el: int) -> int:
	return stage_for(amount(el))


## The element whose look and passives are active: the explicit attunement, else the one with the most Resonance.
func active_element() -> int:
	if attuned != AUTO:
		return attuned
	var best := AUTO
	var bv := 0.0
	for el in progress:
		if float(progress[el]) > bv:
			bv = float(progress[el])
			best = int(el)
	return best


func active_stage() -> int:
	var el := active_element()
	return 0 if el == AUTO else stage(el)


## Adds Resonance to one element. `rate` = race fast-element and other multipliers. Returns the new stage if it
## went up, else 0.
func add(el: int, base: float, rate: float = 1.0) -> int:
	if el == Elements.Type.NEUTRAL or el < 0 or base <= 0.0:
		return 0
	var before := stage(el)
	progress[el] = amount(el) + base * rate * RARITY_GAIN[rarity]
	var after := stage(el)
	return after if after > before else 0


## Free, any time. AUTO or an element.
func attune(el: int) -> void:
	attuned = el


## How much Resonance `old` would give this set for one element when fed into it.
static func feed_amount(old_amount: float, current: float) -> float:
	var cap: float = THRESHOLDS[1]
	if current >= cap:
		return 0.0
	var give: float = FEED_TIERS_PER_STAGE * stage_units(old_amount) * cap
	return maxf(0.0, minf(cap, current + give) - current)


## Feed `old` into this set (switching sets). Returns {element: gained}. The old set is consumed by the caller.
func feed_from(old: GearSet) -> Dictionary:
	var gained: Dictionary = {}
	for el in old.progress:
		var g := feed_amount(old.amount(int(el)), amount(int(el)))
		if g > 0.0:
			progress[int(el)] = amount(int(el)) + g
			gained[int(el)] = g
	if attuned == AUTO and old.attuned != AUTO:
		attuned = old.attuned
	return gained


## Stage 1 passive: skill power multiplier for a skill of `skill_element`.
func skill_power_mult(skill_element: int) -> float:
	var el := active_element()
	if el == AUTO or stage(el) < 1:
		return 1.0
	return 1.0 + STAGE1_SKILL_POWER if skill_element == el or skill_element == Elements.Type.NEUTRAL else 1.0


## Stage 2 passive: bond growth multiplier for a Popple of `popple_element`.
func bond_mult(popple_element: int) -> float:
	var el := active_element()
	return 1.0 + STAGE2_BOND_GROWTH if el != AUTO and el == popple_element and stage(el) >= 2 else 1.0


## Stage 3 passive: Light Contract compatibility multiplier for a Popple of `popple_element`.
func compat_mult(popple_element: int) -> float:
	var el := active_element()
	return 1.0 + STAGE3_COMPAT if el != AUTO and el == popple_element and stage(el) >= 3 else 1.0


func rarity_name() -> String:
	return RARITIES[rarity]


func trim() -> Color:
	return RARITY_TRIM[rarity]


func to_dict() -> Dictionary:
	var pr: Dictionary = {}
	for el in progress:
		pr[Elements.name_of(int(el)).to_lower()] = snappedf(float(progress[el]), 0.01)
	return {"set": String(set_id), "name": display_name, "rarity": rarity, "progress": pr,
		"attuned": "auto" if attuned == AUTO else Elements.name_of(attuned).to_lower()}


static func from_dict(d: Dictionary) -> GearSet:
	var g := GearSet.new()
	g.uid = _next_uid
	_next_uid += 1
	g.set_id = StringName(String(d.get("set", "")))
	g.display_name = String(d.get("name", "Traveller's Set"))
	g.rarity = clampi(int(d.get("rarity", 0)), 0, RARITIES.size() - 1)
	var pr: Dictionary = d.get("progress", {})
	for k in pr:
		var el := Elements.from_name(String(k))
		if el != Elements.Type.NEUTRAL:
			g.progress[el] = float(pr[k])
	var at := String(d.get("attuned", "auto"))
	g.attuned = AUTO if at == "auto" else Elements.from_name(at)
	return g
