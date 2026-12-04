class_name TamerStacks
extends RefCounted
## v0.4b Beast Tamer "Bond Stack" (Jerome's class memo: the tamer conjures effects on top of Popples and stacks
## buffs, so the Popples get ridiculous). Pure data, unit tested.
## Each cast adds stacks (up to MAX). Every stack adds PER_STACK to Popple attack power. All stacks fade together
## LIFE seconds after the last cast, so a tamer keeps casting to keep the pile up.

const MAX := 5
const PER_STACK := 0.08
const LIFE := 12.0

var stacks := 0
var t := 0.0  ## seconds left before every stack fades


func add(n: int = 1, life: float = LIFE) -> int:
	stacks = clampi(stacks + n, 0, MAX)
	t = life
	return stacks


func tick(delta: float) -> void:
	if stacks <= 0:
		return
	t = maxf(0.0, t - delta)
	if t <= 0.0:
		stacks = 0


func mult() -> float:
	return 1.0 + PER_STACK * stacks
