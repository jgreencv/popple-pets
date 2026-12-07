extends SceneTree

## Popple species importer: JSON -> data/species/<id>.tres (PoppleSpecies with embedded Stats/MoveData/FieldSkill/EvolutionStage).
##
## Sources, in order (later ones win on the same id):
##   1. res://data/popples_25.json            (copy of farm/popples-25/popples-25.json, when present)
##   2. res://data/species/seed_species.json  (always; hand-tuned entries override popples-25)
##   3. any path passed after "--": godot --headless --path . --script res://tools/import_popples.gd -- /abs/popples-25.json
##
## Accepts either {"popples": [...]} or a bare list. Field names are tolerant: id|name, types|elements|type,
## stats{hp,pow,grd,spr,spd}, combat_skill{} or skills[[name, desc], ...], field_skill{} or world (string),
## evolution[{species_id,...}] or line ("A -> B -> C" or a list). Missing numbers fall back to role defaults.

## v6 idle S heights / 2 (sprites/v6/README.md), in world units.
const V6_HEIGHT := {"froggle": 11, "ripplet": 12, "dipdot": 11, "koiloo": 12, "gillbub": 10, "kindlit": 18}

const OUT_DIR := "res://data/species/"
const ROLE_NAMES := ["Front", "Flank", "Support", "Caster", "Siege"]
const ROLE_STATS := {
	"Front": [64, 56, 54, 30, 40], "Flank": [48, 52, 38, 46, 64], "Support": [52, 32, 44, 58, 50],
	"Caster": [46, 30, 38, 64, 54], "Siege": [72, 58, 58, 52, 34],
}


func _init() -> void:
	var sources: Array[String] = ["res://data/popples_25.json", "res://data/species/seed_species.json"]
	var args := OS.get_cmdline_user_args()
	for a in args:
		sources.append(a)
	var count := 0
	var built: Dictionary = {}  ## id -> PoppleSpecies, in source order (later sources win)
	for src in sources:
		if not FileAccess.file_exists(src):
			if src != "res://data/popples_25.json":
				push_warning("importer: missing " + src)
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(src))
		var list: Array = []
		if data is Array:
			list = data
		elif data is Dictionary:
			list = data.get("popples", data.get("species", []))
		for entry in list:
			if entry is Dictionary and entry.has("stages") and entry.has("number"):
				# popples-25 format: one species per evolution stage
				for sp25 in build_popples25(entry):
					built[sp25.id] = sp25
				continue
			if entry is Dictionary:
				var sp := build_species(entry)
				if sp.id != &"":
					built[sp.id] = sp
		print("importer: read ", src)
	apply_evolutions(built)
	for id in built:
		var path := OUT_DIR + String(id) + ".tres"
		var err := ResourceSaver.save(built[id], path)
		if err == OK:
			count += 1
		else:
			push_error("importer: could not save %s (%d)" % [path, err])
	print("importer: wrote ", count, " species")
	quit()


static func slug(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif out != "" and not out.ends_with("_"):
			out += "_"
	return out.trim_suffix("_")


static func to_types(v: Variant) -> PackedInt32Array:
	var out := PackedInt32Array()
	if v is String:
		v = String(v).split("/")
	if v is Array or v is PackedStringArray:
		for t in v:
			out.append(Elements.from_name(String(t)))
	if out.is_empty():
		out.append(Elements.Type.NEUTRAL)
	return out


static func make_move(d: Dictionary, fallback_element: int) -> MoveData:
	var m := MoveData.new()
	m.display_name = String(d.get("name", "Tackle"))
	m.id = StringName(String(d.get("id", slug(m.display_name))))
	m.element = Elements.from_name(String(d["element"])) if d.has("element") else fallback_element
	var kind := String(d.get("kind", "physical")).to_lower()
	m.kind = MoveData.Kind.SPIRIT if kind == "spirit" else (MoveData.Kind.SUPPORT if kind == "support" else MoveData.Kind.PHYSICAL)
	m.power = int(d.get("power", 40))
	var rg: Variant = d.get("range", 1)
	if rg is Array:
		m.min_range = int(rg[0])
		m.range_cells = int(rg[1])
	else:
		m.range_cells = int(rg)
	m.cooldown = int(d.get("cooldown", 0))
	m.field_range_px = float(d.get("field_range_px", 40 + 24 * m.range_cells))
	m.tags = PackedStringArray(d.get("tags", []))
	m.description = String(d.get("description", ""))
	return m


static func build_species(e: Dictionary) -> PoppleSpecies:
	var sp := PoppleSpecies.new()
	sp.display_name = String(e.get("name", e.get("id", "")))
	sp.id = StringName(String(e.get("id", slug(sp.display_name))) if e.get("id") is String else slug(sp.display_name))
	sp.canon = bool(e.get("canon", false))
	sp.elements = to_types(e.get("types", e.get("elements", e.get("type", []))))
	var role := String(e.get("role", "Flank"))
	sp.role = maxi(0, ROLE_NAMES.find(role))
	var st: Dictionary = e.get("stats", {})
	var rd: Array = ROLE_STATS.get(role, ROLE_STATS["Flank"])
	sp.base_stats = Stats.make(int(st.get("hp", rd[0])), int(st.get("pow", rd[1])), int(st.get("grd", rd[2])), int(st.get("spr", rd[3])), int(st.get("spd", rd[4])))
	var main_el: int = sp.elements[0]
	if e.get("basic_move") is Dictionary:
		sp.basic_move = make_move(e["basic_move"], main_el)
	else:
		sp.basic_move = make_move({"name": "Tackle", "element": "Neutral", "power": 30}, main_el)
	if e.has("combat_skill") and e["combat_skill"] is Dictionary:
		sp.combat_skill = make_move(e["combat_skill"], main_el)
	elif e.get("skills") is Array and not (e["skills"] as Array).is_empty():
		var s0: Variant = e["skills"][0]
		var d: Dictionary = {"name": s0[0], "description": s0[1]} if s0 is Array else ({"name": String(s0)} if s0 is String else s0)
		sp.combat_skill = make_move(d, main_el)
	else:
		sp.combat_skill = make_move({"name": "Tackle", "power": 35}, main_el)
	for x in e.get("extra_moves", []):
		if x is Dictionary:
			sp.extra_moves.append(make_move(x, main_el))
	if e.get("skills") is Array:
		for i in range(1, (e["skills"] as Array).size()):
			var s: Variant = e["skills"][i]
			if s is Array:
				sp.extra_moves.append(make_move({"name": s[0], "description": s[1]}, main_el))
	var fs := FieldSkill.new()
	if e.get("field_skill") is Dictionary:
		var f: Dictionary = e["field_skill"]
		fs.display_name = String(f.get("name", ""))
		fs.id = StringName(String(f.get("id", slug(fs.display_name))))
		fs.life_skill = StringName(String(f.get("life_skill", "")))
		fs.world_effect = String(f.get("world_effect", ""))
	elif e.get("world") is String:
		var w := String(e["world"])
		fs.display_name = w.get_slice(":", 0).strip_edges()
		fs.id = StringName(slug(fs.display_name))
		fs.world_effect = w.get_slice(":", 1).strip_edges() if w.contains(":") else w
	sp.field_skill = fs
	if e.get("evolution") is Array:
		for ev in e["evolution"]:
			var es := EvolutionStage.new()
			es.species_id = StringName(String(ev.get("species_id", slug(String(ev.get("name", ""))))))
			es.display_name = String(ev.get("name", es.species_id))
			es.stage = int(ev.get("stage", sp.evolution.size() + 1))
			es.min_level = int(ev.get("min_level", 0))
			es.min_bond_tier = int(ev.get("min_bond_tier", 0))
			es.required_flags = PackedStringArray(ev.get("flags", []))
			es.note = String(ev.get("note", ""))
			sp.evolution.append(es)
	elif e.has("line"):
		var parts: Array = e["line"] if e["line"] is Array else String(e["line"]).split("->")
		var n := 0
		for p in parts:
			var nm := String(p).strip_edges()
			if nm == "" or nm.to_lower() == "essence":
				continue  # Essence is the pre-stage (popples.md essence rule), not a species
			n += 1
			var es := EvolutionStage.new()
			es.species_id = StringName(slug(nm))
			es.display_name = nm
			es.stage = n
			es.min_bond_tier = 0 if n == 1 else 2 + n
			sp.evolution.append(es)
	if sp.evolution.is_empty():
		var es := EvolutionStage.new()
		es.species_id = sp.id
		es.display_name = sp.display_name
		sp.evolution.append(es)
	sp.sprite_sheet = String(e.get("sprite_sheet", ""))
	sp.height_px = int(e.get("height_px", 16))
	sp.habitat = String(e.get("habitat", ""))
	sp.description = String(e.get("description", e.get("hook", "")))
	return sp


const STAGE_MULT := [1.0, 1.25, 1.5]
const ELEMENT_ROLE := {"Water": "Flank", "Fire": "Flank", "Plant": "Support", "Earth": "Front", "Wind": "Flank",
	"Lightning": "Caster", "Frost": "Caster", "Light": "Support", "Shadow": "Caster"}


## popples-25 entry -> one PoppleSpecies per stage (baby, juvenile, adult). Stats are role defaults
## scaled by stage (proposal); skills come from the "Name: description" strings.
static func build_popples25(e: Dictionary) -> Array:
	var out: Array = []
	var el_name := String(e.get("element", "Neutral"))
	var el := Elements.from_name(el_name)
	var role := String(ELEMENT_ROLE.get(el_name, "Flank"))
	var rd: Array = ROLE_STATS[role]
	var stages: Array = e["stages"]
	var line: Array[EvolutionStage] = []
	for st in stages:
		var es := EvolutionStage.new()
		es.stage = int(st.get("stage", line.size() + 1))
		es.display_name = String(st.get("name", ""))
		es.species_id = StringName(slug(es.display_name))
		es.min_level = [0, 16, 32][clampi(es.stage - 1, 0, 2)]
		es.min_bond_tier = [0, 3, 5][clampi(es.stage - 1, 0, 2)]
		es.note = String(st.get("change", ""))
		line.append(es)
	var cs := String(e.get("combat_skill", "Tackle"))
	var fs_txt := String(e.get("field_skill", ""))
	for i in stages.size():
		var st: Dictionary = stages[i]
		var k: float = STAGE_MULT[clampi(i, 0, 2)]
		var sp := PoppleSpecies.new()
		sp.display_name = String(st.get("name", ""))
		sp.id = StringName(slug(sp.display_name))
		sp.canon = int(e.get("number", 0)) == 1
		sp.elements = PackedInt32Array([el])
		sp.role = maxi(0, ROLE_NAMES.find(role))
		sp.base_stats = Stats.make(int(rd[0] * k), int(rd[1] * k), int(rd[2] * k), int(rd[3] * k), int(rd[4] * (1.0 + (k - 1.0) * 0.4)))
		sp.basic_move = make_move({"name": "Tackle", "element": "Neutral", "power": 30}, el)
		var kind := "physical" if el == Elements.Type.EARTH else "spirit"
		sp.combat_skill = make_move({"name": cs.get_slice(":", 0).strip_edges(), "description": cs.get_slice(":", 1).strip_edges() if cs.contains(":") else cs,
			"element": el_name, "kind": kind, "power": [40, 55, 70][clampi(i, 0, 2)], "range": [1, 2], "cooldown": 2}, el)
		var fs := FieldSkill.new()
		fs.display_name = fs_txt.get_slice(":", 0).strip_edges()
		fs.id = StringName(slug(fs.display_name))
		fs.world_effect = fs_txt.get_slice(":", 1).strip_edges() if fs_txt.contains(":") else fs_txt
		fs.life_skill = StringName(slug(String(e.get("worker_job", "")).get_slice("(", 0)))
		sp.field_skill = fs
		sp.evolution = line
		# v0.4: v6 sheets (960x540 native, drawn at node scale 0.5); height_px = idle S height in world units
		var sheet := "res://assets/sprites/v6/p%02d-%s.png" % [int(e.get("number", 0)), String(sp.id)]
		sp.sprite_sheet = sheet if i == 0 and FileAccess.file_exists(sheet) else ""
		sp.height_px = [15, 22, 30][clampi(i, 0, 2)]
		if sp.sprite_sheet != "":
			sp.height_px = int(V6_HEIGHT.get(String(sp.id), sp.height_px))
		sp.habitat = String(e.get("habitat", ""))
		sp.description = "%s · %s. Trait: %s. %s Habitat: %s" % [String(e.get("base_animal", "")), el_name, String(e.get("trait", "")),
			String(st.get("change", "")), String(e.get("habitat", ""))]
		out.append(sp)
	return out


## v0.6 systems lane: data/evolutions.json is the one source for every first-25 line. For each line it writes the
## same three EvolutionStage entries on all three forms (level, bond tier, flags), gives stage 2 and stage 3 their
## new signature skill (the earlier skills stay in extra_moves), and sizes the stand-in for forms without a sheet.
static func apply_evolutions(built: Dictionary) -> void:
	var lines := EvoRules.lines()
	for line_id in lines:
		var ln: Dictionary = lines[line_id]
		var forms: Array = ln.get("forms", [])
		var stages: Array = ln.get("stages", [])
		var first: PoppleSpecies = built.get(StringName(String(forms[0])))
		if first == null:
			push_warning("importer: evolutions.json line %s has no species" % line_id)
			continue
		var notes: Dictionary = {}
		for es0 in first.evolution:
			notes[String(es0.species_id)] = es0.note
		var line: Array[EvolutionStage] = []
		for i in forms.size():
			var sp: PoppleSpecies = built.get(StringName(String(forms[i])))
			var sd: Dictionary = stages[i] if i < stages.size() else {}
			var es := EvolutionStage.new()
			es.stage = i + 1
			es.species_id = StringName(String(forms[i]))
			es.display_name = sp.display_name if sp else String(forms[i]).capitalize()
			es.min_level = int(sd.get("min_level", 0))
			es.min_bond_tier = int(sd.get("min_bond_tier", 0))
			es.required_flags = PackedStringArray(sd.get("flags", []))
			es.note = String(sd.get("note", notes.get(String(forms[i]), "")))
			line.append(es)
		var base_h := int(V6_HEIGHT.get(String(forms[0]), 18))
		var earlier: Array[MoveData] = []
		for i in forms.size():
			var sp: PoppleSpecies = built.get(StringName(String(forms[i])))
			if sp == null:
				continue
			sp.evolution = line
			var sd: Dictionary = stages[i] if i < stages.size() else {}
			if i == 0:
				earlier = [sp.combat_skill]
			elif sd.get("skill") is Dictionary:
				var k: Dictionary = (sd["skill"] as Dictionary).duplicate()
				var base: MoveData = earlier[0]
				if not k.has("element"):
					k["element"] = Elements.name_of(base.element)
				if not k.has("kind"):
					k["kind"] = "spirit" if base.kind == MoveData.Kind.SPIRIT else "physical"
				if not k.has("power"):
					k["power"] = [0, 58, 76][mini(i, 2)]
				if not k.has("range"):
					k["range"] = [1, maxi(base.range_cells, 2) + (1 if i == 2 else 0)]
				if not k.has("cooldown"):
					k["cooldown"] = 2 if i == 1 else 3
				if not k.has("tags"):
					k["tags"] = Array(base.tags)
				sp.combat_skill = make_move(k, base.element)
				sp.extra_moves.clear()
				for m in earlier:
					sp.extra_moves.append(m.duplicate())
				earlier.append(sp.combat_skill)
			var own := EvoRules.sheet_path(String(forms[i]))
			if own != "" and FileAccess.file_exists(own):
				sp.sprite_sheet = own
				sp.height_px = int(V6_HEIGHT.get(String(forms[i]), sp.height_px))
			elif i > 0 or sp.sprite_sheet == "":
				sp.sprite_sheet = ""
				sp.height_px = int(round(base_h * float(EvoRules.look(String(forms[i])).get("scale", 1.0))))
