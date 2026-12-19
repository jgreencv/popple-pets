class_name Party
extends RefCounted
## The player's Popples (port of app/src/core/party.ts): up to PARTY_MAX in the party, the first FOLLOW_MAX are
## "out" and follow you in the field. Extra Popples go to the Harvest list (the Harvest itself isn't built yet).

const PARTY_MAX := 6
const FOLLOW_MAX := 3
const TEAM_SIZE := FOLLOW_MAX  ## kept for older callers

var members: Array[Popple] = []
var harvest: Array[Popple] = []
## The Popples out with you (following in the field): the first FOLLOW_MAX members.
var team: Array[Popple]:
	get:
		return members.slice(0, FOLLOW_MAX)
var roster: Array[Popple]:
	get:
		return members.slice(FOLLOW_MAX) + harvest


## Adds a Popple: into the party if there's room, else into the Harvest list. Returns "party" or "harvest".
func add(p: Popple) -> String:
	if p.nature == "":  # v0.7: a Popple shows its nature once it joins you
		p.nature = PoppleKit.roll(p.uid, String(p.species.id))
		p.hp = mini(p.hp, p.max_hp())
	if members.size() < PARTY_MAX:
		members.append(p)
		return "party"
	harvest.append(p)
	return "harvest"


func is_full() -> bool:
	return members.size() >= PARTY_MAX


func lead() -> Popple:
	return members[0] if not members.is_empty() else null


func is_out(p: Popple) -> bool:
	return members.find(p) >= 0 and members.find(p) < FOLLOW_MAX


func get_uid(uid: int) -> Popple:
	for p in members + harvest:
		if p.uid == uid:
			return p
	return null


func alive() -> Array[Popple]:
	var out: Array[Popple] = []
	for p in members:
		if not p.is_fainted():
			out.append(p)
	return out


func heal_all() -> void:
	for p in members + harvest:
		p.heal_full()


func swap(a: int, b: int) -> void:
	if a >= 0 and b >= 0 and a < members.size() and b < members.size():
		var t := members[a]
		members[a] = members[b]
		members[b] = t


## Move a member to the front of the line, so it is out and following (Scroll > Bond).
func promote(p: Popple) -> void:
	var i := members.find(p)
	if i > 0:
		members.remove_at(i)
		members.push_front(p)
