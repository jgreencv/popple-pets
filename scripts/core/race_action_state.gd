class_name RaceActionState
extends RefCounted
## v0.6 race action timers for the field (RaceActions). Pure data, unit tested. One per run (Game.race_state).
## Not saved: every timer is a few seconds long.

var mark_t := 0.0  ## Still Watch: seconds the marked foe stays marked
var mark_id := 0  ## instance id of the marked foe (0 = none); only the field reads it
var brace_t := 0.0  ## Stone Root: seconds of brace left
var free_command := false  ## Slipstream: the next Popple command skill has no cooldown
var regen_t := 0.0  ## Lamplight: seconds since the last regen tick


func tick(dt: float) -> void:
	mark_t = maxf(0.0, mark_t - dt)
	if mark_t <= 0.0:
		mark_id = 0
	brace_t = maxf(0.0, brace_t - dt)


func marked() -> bool:
	return mark_t > 0.0


func braced() -> bool:
	return brace_t > 0.0


func clear() -> void:
	mark_t = 0.0
	mark_id = 0
	brace_t = 0.0
	free_command = false
	regen_t = 0.0
