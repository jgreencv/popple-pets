class_name EvoRules
extends RefCounted
## v0.6 systems lane: evolution requirements and their natural triggers (data/evolutions.json). Pure rules, no nodes.
##
## A stage needs a level, a bond tier and its flags (EvolutionStage). Every flag has a trigger kind in the json:
##   skill_uses / calms / harvest: a counter on the Popple (Popple.counters); the flag is set when it reaches n
##   town: set on the Popple when it is out with you in that town
##   dojo / contracts: true for the whole save once the dojo is beaten / n species are contracted
##   item: true while the Harvest storehouse holds n of a good; the goods are used up on evolving
## `sync()` turns the save's state into Popple flags, so Popple.can_evolve() keeps working on flags alone.
## ctx = {dojos: PackedStringArray, contracts: int, goods: {good_id: count}} (Game.evo_ctx()).

const PATH := "res://data/evolutions.json"
const KINDS := ["skill_uses", "calms", "harvest", "town", "dojo", "contracts", "item"]
## Counter each per-Popple kind reads.
const COUNTER := {"skill_uses": "skill", "calms": "calm", "harvest": "harvest"}

static var _data: Dictionary = {}
static var _line_of: Dictionary = {}  ## form id -> line id


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
		_line_of.clear()
		for id in lines():
			for f in (lines()[id] as Dictionary).get("forms", []):
				_line_of[String(f)] = String(id)
	return _data


static func lines() -> Dictionary:
	var l: Variant = data().get("lines", {})
	return l if l is Dictionary else {}


## The line a form belongs to ({} for species outside the first 25, e.g. Fox Kit and the test mounts).
static func line(form_id: String) -> Dictionary:
	data()
	return lines().get(String(_line_of.get(form_id, "")), {})


static func line_id(form_id: String) -> String:
	data()
	return String(_line_of.get(form_id, ""))


## 0, 1, 2 for baby, juvenile, adult; -1 outside the first 25.
static func stage_index(form_id: String) -> int:
	return (line(form_id).get("forms", []) as Array).find(form_id)


static func flag_def(flag: String) -> Dictionary:
	var f: Variant = (data().get("flags", {}) as Dictionary).get(flag, {})
	return f if f is Dictionary else {}


static func counter_key(def: Dictionary) -> String:
	var kind := String(def.get("kind", ""))
	if kind == "town":
		return "town:" + String(def.get("town", ""))
	return String(COUNTER.get(kind, ""))


## Adds to a per-Popple counter ("skill", "calm", "harvest", "town:<id>").
static func bump(p: Popple, counter: String, n: int = 1) -> void:
	if p != null and counter != "":
		p.counters[counter] = int(p.counters.get(counter, 0)) + n


## How far one flag is for this Popple: {have, need, done}.
static func flag_progress(flag: String, p: Popple, ctx: Dictionary) -> Dictionary:
	var def := flag_def(flag)
	var kind := String(def.get("kind", ""))
	var need := int(def.get("n", 1))
	var have := 0
	match kind:
		"skill_uses", "calms", "harvest", "town":
			have = int(p.counters.get(counter_key(def), 0)) if p != null else 0
		"dojo":
			have = 1 if (ctx.get("dojos", PackedStringArray()) as PackedStringArray).has(String(def.get("dojo", ""))) else 0
		"contracts":
			have = int(ctx.get("contracts", 0))
		"item":
			have = int((ctx.get("goods", {}) as Dictionary).get(String(def.get("good", "")), 0))
		_:
			# a flag with no trigger in the data (older saves, hand-set flags): met only if the Popple carries it
			have = 1 if p != null and p.flags.has(flag) else 0
	if kind != "item" and p != null and p.flags.has(flag):
		have = maxi(have, need)  # once earned it stays earned (test option, older saves)
	return {"have": mini(have, need), "need": need, "done": have >= need}


## Sets the flags the save's state has earned on this Popple (and clears item flags that are no longer held).
## Returns the flags that became true.
static func sync(p: Popple, ctx: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if p == null or p.species == null:
		return out
	var nxt := p.species.next_stage()
	if nxt == null:
		return out
	for f in nxt.required_flags:
		var def := flag_def(f)
		if def.is_empty():
			continue
		var done: bool = flag_progress(f, p, ctx)["done"]
		var i := p.flags.find(f)
		if done and i < 0:
			p.flags.append(f)
			out.append(f)
		elif not done and i >= 0 and String(def.get("kind", "")) == "item":
			p.flags.remove_at(i)
	return out


## Goods an evolution uses up: {good_id: n} for the next stage's item flags.
static func item_cost(sp: PoppleSpecies) -> Dictionary:
	var out: Dictionary = {}
	var nxt := sp.next_stage() if sp != null else null
	if nxt == null:
		return out
	for f in nxt.required_flags:
		var def := flag_def(f)
		if String(def.get("kind", "")) == "item":
			out[String(def.get("good", ""))] = int(out.get(String(def.get("good", "")), 0)) + int(def.get("n", 1))
	return out


## One line of text for a flag: "Use Drizzle Bop in the field 3/6".
static func flag_text(flag: String, sp: PoppleSpecies = null) -> String:
	var def := flag_def(flag)
	var kind := String(def.get("kind", ""))
	match kind:
		"skill_uses":
			var nm := sp.combat_skill.display_name if sp != null and sp.combat_skill != null else "its skill"
			return "Use %s in the field" % nm
		"town":
			return "Walk with it in %s" % town_name(String(def.get("town", "")))
		"item":
			return "Hold %d %s (Harvest; used up)" % [int(def.get("n", 1)), HarvestRules.good_name(String(def.get("good", "")))]
		"":
			return flag.replace("_", " ").capitalize()
	return String(def.get("text", flag))


static func town_name(id: String) -> String:
	if id.begins_with("town_"):
		return "town %s" % id.trim_prefix("town_")
	return id.capitalize()


## The checklist for a Popple's NEXT form: [{text, have, need, done}] (level, bond, then each flag). [] = final form.
static func requirements(p: Popple, ctx: Dictionary) -> Array:
	var out: Array = []
	var nxt := p.species.next_stage() if p != null and p.species != null else null
	if nxt == null:
		return out
	if nxt.min_level > 0:
		out.append({"text": "Reach Lv %d" % nxt.min_level, "have": mini(p.level, nxt.min_level), "need": nxt.min_level, "done": p.level >= nxt.min_level})
	if nxt.min_bond_tier > 0:
		out.append({"text": "Bond tier %d" % nxt.min_bond_tier, "have": mini(p.bond_tier(), nxt.min_bond_tier), "need": nxt.min_bond_tier,
			"done": p.bond_tier() >= nxt.min_bond_tier})
	for f in nxt.required_flags:
		var pr := flag_progress(f, p, ctx)
		pr["text"] = flag_text(f, p.species)
		pr["flag"] = f
		out.append(pr)
	return out


## "2 of 3 done" style summary of the checklist.
static func summary(reqs: Array) -> String:
	if reqs.is_empty():
		return "Final form"
	var n := 0
	for r in reqs:
		if r["done"]:
			n += 1
	return "Ready to evolve!" if n == reqs.size() else "%d of %d done" % [n, reqs.size()]


## Why a flag can never be earned, or "" when it can (the validation test and the importer use this).
## dojo_ids / town_ids: the ids that exist (Regions); good_ids: the goods a Harvest site yields.
static func unreachable_reason(flag: String, dojo_ids: Array, town_ids: Array, good_ids: Array) -> String:
	var def := flag_def(flag)
	if def.is_empty():
		return "no trigger in data/evolutions.json"
	var kind := String(def.get("kind", ""))
	if not KINDS.has(kind):
		return "unknown trigger kind '%s'" % kind
	if int(def.get("n", 1)) <= 0:
		return "n must be at least 1"
	match kind:
		"dojo":
			if not dojo_ids.has(String(def.get("dojo", ""))):
				return "dojo '%s' does not exist" % String(def.get("dojo", ""))
		"town":
			if not town_ids.has(String(def.get("town", ""))):
				return "town '%s' does not exist" % String(def.get("town", ""))
		"item":
			if not good_ids.has(String(def.get("good", ""))):
				return "no Harvest site yields '%s'" % String(def.get("good", ""))
	return ""


# ---------- stand-in looks ----------

static func look_rules() -> Dictionary:
	var l: Variant = data().get("look", {})
	return l if l is Dictionary else {}


## {stage (0..2), scale, tint, trait: {kind, color, anchor}, number} for a form; {} outside the first 25.
static func look(form_id: String) -> Dictionary:
	var ln := line(form_id)
	if ln.is_empty():
		return {}
	var st := maxi(0, stage_index(form_id))
	var lr := look_rules()
	var sc: Array = lr.get("stage_scale", [1.0, 1.5, 2.0])
	var tn: Array = lr.get("stage_tint", [0.0, 0.12, 0.2])
	return {"stage": st, "scale": float(sc[mini(st, sc.size() - 1)]), "tint": float(tn[mini(st, tn.size() - 1)]),
		"trait": ln.get("trait", {}), "number": int(ln.get("number", 0)), "forms": ln.get("forms", [])}


## Where a form's own sheet would live: the json's "sheets" entry, else assets/sprites/v6/pNN-<form>.png.
static func sheet_path(form_id: String) -> String:
	var s: Variant = (data().get("sheets", {}) as Dictionary).get(form_id, "")
	if s is String and s != "":
		return s
	var ln := line(form_id)
	return "" if ln.is_empty() else "res://assets/sprites/v6/p%02d-%s.png" % [int(ln.get("number", 0)), form_id]
