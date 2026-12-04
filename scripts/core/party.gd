class_name Party
extends RefCounted
## The player's team (up to TEAM_SIZE following Popples) plus the wider roster.

const TEAM_SIZE := 3

var team: Array[Popple] = []
var roster: Array[Popple] = []


func add(p: Popple) -> void:
	if team.size() < TEAM_SIZE:
		team.append(p)
	else:
		roster.append(p)


func lead() -> Popple:
	return team[0] if not team.is_empty() else null


func alive() -> Array[Popple]:
	var out: Array[Popple] = []
	for p in team:
		if not p.is_fainted():
			out.append(p)
	return out


func heal_all() -> void:
	for p in team:
		p.heal_full()
	for p in roster:
		p.heal_full()


func swap(a: int, b: int) -> void:
	if a >= 0 and b >= 0 and a < team.size() and b < team.size():
		var t := team[a]
		team[a] = team[b]
		team[b] = t
