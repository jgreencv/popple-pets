class_name Loadouts
extends RefCounted
## v0.4: two saved sets of the three fight skills (Q / E / F). The active set is what the field and the dojo use.
## Sets swap only out of combat (the Scroll pauses the field; the battle scene has no Scroll).

const COUNT := 2
const SLOTS := 3

var sets: Array = []  ## COUNT arrays of SLOTS skill ids (StringName)
var active := 0


static func make(base: Array) -> Loadouts:
	var l := Loadouts.new()
	for i in COUNT:
		var s: Array[StringName] = []
		for id in base:
			s.append(StringName(id))
		l.sets.append(s)
	return l


func current() -> Array[StringName]:
	return sets[active]


func get_set(i: int) -> Array[StringName]:
	return sets[clampi(i, 0, sets.size() - 1)]


## Puts `id` in `slot` of set `i`. If the set already has it in another slot, the two slots swap.
func equip(i: int, slot: int, id: StringName) -> void:
	var s: Array[StringName] = get_set(i)
	if slot < 0 or slot >= SLOTS:
		return
	while s.size() < SLOTS:
		s.append(&"")
	var cur := s.find(id)
	if cur >= 0 and cur != slot:
		s[cur] = s[slot]
	s[slot] = id


## Switches to the other set. Refused (false) in combat.
func swap(in_combat: bool) -> bool:
	if in_combat:
		return false
	active = (active + 1) % sets.size()
	return true


func select(i: int, in_combat: bool) -> bool:
	if in_combat or i < 0 or i >= sets.size():
		return false
	active = i
	return true


## Drops ids the hero doesn't know and refills from `learned` (keeps three distinct skills per set).
func sanitize(learned: Array) -> void:
	for si in sets.size():
		var s: Array[StringName] = []
		for id in sets[si]:
			if learned.has(StringName(id)) and not s.has(StringName(id)):
				s.append(StringName(id))
		for id in learned:
			if s.size() >= SLOTS:
				break
			if not s.has(StringName(id)):
				s.append(StringName(id))
		sets[si] = s


func to_dict() -> Dictionary:
	var out: Array = []
	for s in sets:
		out.append(Array(s).map(func(x: Variant) -> String: return String(x)))
	return {"sets": out, "active": active}


static func from_dict(d: Dictionary, learned: Array) -> Loadouts:
	var l := Loadouts.make(learned.slice(0, SLOTS))
	var raw: Array = d.get("sets", [])
	for i in mini(raw.size(), COUNT):
		var s: Array[StringName] = []
		for id in raw[i]:
			s.append(StringName(id))
		l.sets[i] = s
	l.active = clampi(int(d.get("active", 0)), 0, COUNT - 1)
	l.sanitize(learned)
	return l
