class_name CombatSkills
extends RefCounted
## Shared combat core: skills (chain links), fusions and class kits, read from data/combat/skills.json.
## Both the turn-based mode (three_d/hd2d/turn/) and the action mode read this table, so a skill or a fusion is
## tuned once. A chain of 3 links in a fusion's order fires the fusion (Re:Chain of Memories sleights, no cards).

const PATH := "res://data/combat/skills.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {"skills": {}, "fusions": []}
	return _data


static func reload() -> void:
	_data = {}


static func get_skill(id: String) -> Dictionary:
	var s: Dictionary = data().get("skills", {}).get(id, {})
	if s.is_empty():
		return {}
	var out := s.duplicate(true)
	out["id"] = id
	return out


static func has(id: String) -> bool:
	return data().get("skills", {}).has(id)


static func class_kit(class_id: String) -> Array:
	return (data().get("class_skills", {}).get(class_id, ["strike"]) as Array).duplicate()


## The fusion whose links equal `seq` (exact order), or {}.
static func fuse(seq: Array) -> Dictionary:
	if seq.size() != 3:
		return {}
	for f: Dictionary in data().get("fusions", []):
		if f.get("links", []) == seq:
			return f
	return {}


## Fusions that still fit a chain started with `seq` (for the HUD hint "Strike > Strike > ?").
static func open_fusions(seq: Array, kit: Array = []) -> Array:
	var out: Array = []
	for f: Dictionary in data().get("fusions", []):
		var links: Array = f.get("links", [])
		if seq.size() >= 3 or links.slice(0, seq.size()) != seq:
			continue
		var ok := true
		if not kit.is_empty():
			for l in links:
				if not kit.has(l):
					ok = false
		if ok:
			out.append(f)
	return out


static func chain_bonus(step: int) -> float:
	var b: Array = data().get("chain_bonus", [1.0, 1.1, 1.2])
	return float(b[clampi(step, 0, b.size() - 1)])


static func momentum_mp() -> int:
	return int(data().get("momentum_mp", 1))


## A MoveData built from a skill or a fusion dict, for scripts/core/damage.gd.
static func to_move(s: Dictionary) -> MoveData:
	var m := MoveData.new()
	m.id = StringName(String(s.get("id", "")))
	m.display_name = String(s.get("name", ""))
	m.element = Elements.from_name(String(s.get("element", "neutral")))
	m.kind = MoveData.Kind.SPIRIT if String(s.get("kind", "physical")) == "spirit" else MoveData.Kind.PHYSICAL
	m.power = int(s.get("power", 40))
	var r: Array = s.get("range", [1, 1])
	m.min_range = int(r[0])
	m.range_cells = int(r[1])
	return m
