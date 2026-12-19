class_name PoppleKit
extends RefCounted
## v0.7 (reference batch 2): Popple natures and artifacts. Pure, no autoloads, so tests/core can check it and the
## 3D build shares it. data/natures.json: a nature leans one stat up and one down and gives a personality line.
## data/artifacts.json: Popple equipment, exactly SLOTS per Popple. Popple.stats() runs through apply().

const NATURE_PATH := "res://data/natures.json"
const ARTIFACT_PATH := "res://data/artifacts.json"
const SLOTS := 3
const STAT_KEYS := ["hp", "pwr", "grd", "spr", "spd"]
const STAT_NAMES := {"hp": "HP", "pwr": "POW", "grd": "GRD", "spr": "SPR", "spd": "SPD", "move": "Move", "jump": "Jump"}
const RARITY := [Color("b9b3a6"), Color("7fc97a"), Color("6fb4e8"), Color("e2b85a")]

static var _nat: Dictionary = {}
static var _art: Dictionary = {}


static func _load(path: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return v if v is Dictionary else {}


static func nature_data() -> Dictionary:
	if _nat.is_empty():
		_nat = _load(NATURE_PATH)
	return _nat


static func artifact_data() -> Dictionary:
	if _art.is_empty():
		_art = _load(ARTIFACT_PATH)
	return _art


# ---------- natures ----------

static func natures() -> Array:
	return nature_data().get("natures", [])


static func nature(id: String) -> Dictionary:
	for n in natures():
		if String(n.get("id", "")) == id:
			return n
	return {}


## The nature a Popple gets when it joins you: fixed by its uid and species, so a save without the key agrees with itself.
static func roll(uid: int, species_id: String) -> String:
	var list := natures()
	if list.is_empty():
		return ""
	return String(list[posmod(hash("%s:%d" % [species_id, uid]), list.size())].get("id", ""))


## "+SPD  -GRD", or "No lean".
static func lean_text(id: String) -> String:
	var n := nature(id)
	var up := String(n.get("up", ""))
	var down := String(n.get("down", ""))
	if up == "" and down == "":
		return "No lean"
	var out: PackedStringArray = []
	if up != "":
		out.append("+" + String(STAT_NAMES.get(up, up)))
	if down != "":
		out.append("-" + String(STAT_NAMES.get(down, down)))
	return "  ".join(out)


# ---------- artifacts ----------

static func artifacts() -> Array:
	return artifact_data().get("artifacts", [])


static func categories() -> Array:
	return artifact_data().get("categories", [])


static func artifact(id: String) -> Dictionary:
	for a in artifacts():
		if String(a.get("id", "")) == id:
			return a
	return {}


static func starter() -> Dictionary:
	var out := {}
	var s: Variant = artifact_data().get("starter", {})
	if s is Dictionary:
		for k in s:
			out[String(k)] = int(s[k])
	return out


## Three slot ids ("" = empty), unknown ids dropped.
static func clean_slots(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for x in v:
			var id := String(x)
			out.append(id if id == "" or not artifact(id).is_empty() else "")
	out.resize(SLOTS)
	for i in SLOTS:
		if out[i] == null:
			out[i] = ""
	return out


## {hp, pwr, grd, spr, spd, move, jump} summed over the worn artifacts.
static func bonus(slots: Array) -> Dictionary:
	var out := {"hp": 0, "pwr": 0, "grd": 0, "spr": 0, "spd": 0, "move": 0, "jump": 0}
	for id in slots:
		var st: Variant = artifact(String(id)).get("stats", {})
		if st is Dictionary:
			for k in st:
				if out.has(k):
					out[k] += int(st[k])
	return out


## "+3 POW  -2 GRD"
static func bonus_text(id: String) -> String:
	var st: Variant = artifact(id).get("stats", {})
	var out: PackedStringArray = []
	if st is Dictionary:
		for k in st:
			out.append("%+d %s" % [int(st[k]), String(STAT_NAMES.get(k, k))])
	return "  ".join(out)


## Levelled stats with the nature lean and the artifacts on top. Stats never drop under 1.
static func apply(s: Stats, nature_id: String, slots: Array) -> Stats:
	var n := nature(nature_id)
	var up := String(n.get("up", ""))
	var down := String(n.get("down", ""))
	var up_k := 1.0 + float(nature_data().get("up_pct", 6)) / 100.0
	var down_k := 1.0 - float(nature_data().get("down_pct", 4)) / 100.0
	var b := bonus(slots)
	for k in STAT_KEYS:
		var v := float(s.get(k))
		if k == up:
			v *= up_k
		elif k == down:
			v *= down_k
		s.set(k, maxi(1, int(round(v)) + int(b[k])))
	return s


## How many of `id` the given Popples wear.
static func in_use(id: String, popples: Array) -> int:
	var n := 0
	for p in popples:
		for a in (p as Popple).artifacts:
			if String(a) == id:
				n += 1
	return n


## Tactics move cells and jump (climb) levels of a Popple: the rules' base plus its artifacts.
static func move_of(p: Popple) -> int:
	return TacticsRules.mp_for(p.species.base_stats.spd) + int(bonus(p.artifacts)["move"])


static func jump_of(p: Popple) -> int:
	return int(TacticsRules.num("move", "climb_max", 1)) + int(bonus(p.artifacts)["jump"])


# ---------- party screen ----------

## The one-line readiness quip of a party card.
static func quip(p: Popple) -> String:
	if p.is_fainted():
		return "Out cold. Needs a rest."
	var frac := float(p.hp) / maxf(1.0, p.max_hp())
	if frac < 0.35:
		return "Hurting, but still standing."
	if p.bond < 35.0:
		return "Not in the mood to listen."
	if frac < 0.7:
		return "A bit scuffed. Could use a snack."
	return String(nature(p.nature).get("ready", "Ready when you are."))


## The skills chart: one row per form of the line, [{name, species_id, stage, min_level, min_bond_tier, state
## ("learned" | "now" | "locked"), known (has data), skills: [{slot ("Basic" | "Skill" | "Extra" | "Field"), name, element, text}]}].
static func chart(p: Popple, db: SpeciesDB) -> Array:
	var out: Array = []
	var forms: Array = p.species.evolution
	var cur := p.species.stage_index()
	if forms.is_empty():
		out.append(_chart_row(p.species, null, "now"))
		return out
	for i in forms.size():
		var es: EvolutionStage = forms[i]
		var sp: PoppleSpecies = db.get_species(es.species_id) if db != null and db.has(es.species_id) else null
		if es.species_id == p.species.id:
			sp = p.species
		var row := _chart_row(sp, es, "now" if i == cur else ("learned" if i < cur else "locked"))
		out.append(row)
	return out


static func _chart_row(sp: PoppleSpecies, es: EvolutionStage, state: String) -> Dictionary:
	var skills: Array = []
	if sp != null:
		if sp.basic_move:
			skills.append({"slot": "Basic", "name": sp.basic_move.display_name, "element": sp.basic_move.element, "text": sp.basic_move.description})
		if sp.combat_skill:
			skills.append({"slot": "Skill", "name": sp.combat_skill.display_name, "element": sp.combat_skill.element, "text": sp.combat_skill.description})
		for m in sp.extra_moves:
			skills.append({"slot": "Extra", "name": m.display_name, "element": m.element, "text": m.description})
		if sp.field_skill:
			skills.append({"slot": "Field", "name": sp.field_skill.display_name, "element": -1, "text": sp.field_skill.world_effect})
	return {"name": es.display_name if es != null else sp.display_name, "species_id": String(es.species_id if es != null else sp.id),
		"stage": es.stage if es != null else 1, "min_level": es.min_level if es != null else 0,
		"min_bond_tier": es.min_bond_tier if es != null else 0, "state": state, "known": sp != null, "skills": skills}
