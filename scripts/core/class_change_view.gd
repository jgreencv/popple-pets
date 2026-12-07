class_name ClassChangeView
extends RefCounted
## v0.6 nav: the row model of Hero > Class (scripts/ui/nav/page_hero_class.gd). Pure (no autoloads): the page
## passes the hero's class id, the open branch ids (Game.open_branches()), the locked next steps
## (ClassPaths.next_steps(Game.class_ctx())) and the race. Class data comes from RaceClassDB.
##
## rows() -> [{id, name, path, role, desc, strong: bool, kind: "current" | "open" | "locked", missing: String}]
## Order: the current class, then each open branch (CLASS_ORDER), then locked next steps (closest first).


static func rows(current_id: String, open_ids: Array, next_steps: Array, race: RaceData) -> Array:
	var out: Array = []
	if current_id != "":
		out.append(_row(current_id, "current", race))
	for id in open_ids:
		if String(id) != current_id:
			out.append(_row(String(id), "open", race))
	for st in next_steps:
		var id := String((st as Dictionary).get("id", ""))
		if id == "" or id == current_id or open_ids.has(id):
			continue
		var r := _row(id, "locked", race)
		var miss: PackedStringArray = (st as Dictionary).get("missing", PackedStringArray())
		r["missing"] = missing_text(miss)
		out.append(r)
	return out


static func _row(id: String, kind: String, race: RaceData) -> Dictionary:
	var c := RaceClassDB.cls(id)
	var path := RaceClassDB.path_of(id)
	return {"id": id, "kind": kind, "name": RaceClassDB.class_name_of(id), "path": RaceClassDB.path_name(path) if path != "" else "",
		"role": role_of(c), "desc": first_sentence(c.field_text if c else ""),
		"strong": race != null and ClassRules.affinity(race, id) == "strong", "missing": ""}


## The tactics role: the grid text up to its colon ("Vanguard: pushes ..." -> "Vanguard"), or "".
static func role_of(c: ClassData) -> String:
	if c == null:
		return ""
	var g := c.grid_text.strip_edges()
	var k := g.find(":")
	return g.left(k).strip_edges() if k > 0 and k <= 24 else ""


static func first_sentence(s: String) -> String:
	var t := s.strip_edges()
	var k := t.find(". ")
	return t.left(k + 1) if k > 0 else t


## The rule lines without their "level: " keys, joined: "Reach hero Lv 20, earn 1 dojo seal".
static func missing_text(miss: PackedStringArray) -> String:
	var parts: PackedStringArray = []
	for m in miss:
		var k := m.find(": ")
		var t := m.substr(k + 2) if k >= 0 else m
		parts.append(t.left(1).to_upper() + t.substr(1) if parts.is_empty() else t)
	return ", ".join(parts)


## "Now a Swordsman", "Now an Archer".
static func now_text(class_label: String) -> String:
	var a := "an" if class_label.left(1).to_lower() in ["a", "e", "i", "o", "u"] else "a"
	return "Now %s %s" % [a, class_label]
