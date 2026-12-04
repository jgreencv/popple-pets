extends SceneTree
## Races and classes importer (v0.3): JSON -> data/races/*.tres, data/classes/*.tres, data/skills/<class>_<skill>.tres.
##   godot --headless --path . --script res://tools/import_races_classes.gd [-- /abs/races-classes.json]
## Sources:
##   res://data/races_classes.json         copy of farm/races-classes/races-classes.json (design source: names, text,
##                                          affinities, starter sets, attunement paths, Q/E/F skill names)
##   res://data/races_classes_tuning.json  game numbers the doc does not give (class stat lines, skill mechanics,
##                                          race bonus numbers, placeholder tints). Hand-tuned; edit this, re-run.

const SRC := "res://data/races_classes.json"
const TUNING := "res://data/races_classes_tuning.json"
const SLOTS := ["Q", "E", "F"]


func _init() -> void:
	var src := SRC
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		src = args[0]
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(src))
	var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TUNING))
	var n_skills := 0
	for c in d["classes"]:
		var cd := build_class(c, t["classes"].get(c["id"], {}))
		var tc: Dictionary = t["classes"].get(c["id"], {})
		var sk_t: Array = tc.get("skills", [])
		for i in 3:
			var slot: String = SLOTS[i]
			var txt := String(c["skills"].get(slot, "Skill: placeholder."))
			var sd := build_skill(String(c["id"]), slot, txt, sk_t[i] if i < sk_t.size() else {})
			cd.skill_ids.append(sd.id)
			_save(sd, "res://data/skills/%s.tres" % String(sd.id))
			n_skills += 1
		_save(cd, "res://data/classes/%s.tres" % String(cd.id))
	for r in d["races"]:
		var rd := build_race(r, t["races"].get(r["id"], {}))
		_save(rd, "res://data/races/%s.tres" % String(rd.id))
	print("import_races_classes: %d races, %d classes, %d skills" % [d["races"].size(), d["classes"].size(), n_skills])
	quit()


func _save(r: Resource, path: String) -> void:
	var err := ResourceSaver.save(r, path)
	if err != OK:
		push_error("could not save %s (%d)" % [path, err])


static func slug(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif out != "" and not out.ends_with("_") and ch != "'":
			out += "_"
	return out.trim_suffix("_")


static func _int_after(text: String, word: String, fallback: int) -> int:
	var re := RegEx.create_from_string(word + " (\\d+)")
	var m := re.search(text)
	return int(m.get_string(1)) if m else fallback


static func _el_dict(src: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in src:
		out[Elements.from_name(String(k))] = float(src[k])
	return out


static func build_race(r: Dictionary, t: Dictionary) -> RaceData:
	var rd := RaceData.new()
	rd.id = StringName(String(r["id"]))
	rd.display_name = String(r["name"])
	rd.identity = String(r.get("identity", ""))
	rd.one_line = String(t.get("one_line", rd.identity.get_slice(".", 0)))
	rd.homeland = String(r.get("homeland", ""))
	rd.silhouette = String(r.get("silhouette", ""))
	rd.height = float(r.get("height", 1.0))
	var sl: Dictionary = r.get("stat_lean", {})
	rd.growth = (sl.get("growth", {}) as Dictionary).duplicate()
	rd.stat_summary = String(sl.get("summary", ""))
	rd.move_bonus = int(sl.get("move", 0))
	rd.jump_bonus = int(sl.get("jump", 0))
	for a in r.get("classAffinities", []):
		rd.class_affinities[String(a["class"])] = String(a["level"])
	rd.start_classes = PackedStringArray(r.get("startClasses", []))
	rd.flexible = bool(t.get("flexible", false))
	var pa: Dictionary = r.get("popple_affinity", {})
	rd.popple_headline = String(pa.get("headline", ""))
	rd.popple_bond = String(pa.get("bond", ""))
	rd.popple_work = String(pa.get("work", ""))
	rd.popple_combat = String(pa.get("combat", ""))
	rd.popple_contract = String(pa.get("contract", ""))
	rd.popple_short = String(t.get("popple_short", rd.popple_bond))
	rd.bond_elements = _el_dict(t.get("bond_elements", {}))
	rd.bond_lines = (t.get("bond_lines", {}) as Dictionary).duplicate()
	rd.essence_decay_mult = float(t.get("essence_decay_mult", 1.0))
	rd.rekindle_mult = float(t.get("rekindle_mult", 1.0))
	rd.water_bond_floor = float(t.get("water_bond_floor", 0.0))
	rd.knowledge_see_mult = float(t.get("knowledge_see_mult", 1.0))
	rd.compat_habitats = (t.get("compat_habitats", {}) as Dictionary).duplicate()
	rd.compat_elements = _el_dict(t.get("compat_elements", {}))
	rd.compat_night_mult = float(t.get("compat_night_mult", 1.0))
	rd.compat_harvest_town_mult = float(t.get("compat_harvest_town_mult", 1.0))
	rd.harvest_slots_bonus = int(t.get("harvest_slots_bonus", 0))
	var res: Dictionary = r.get("resonance", {})
	for f in res.get("fast", []):
		var s := String(f)
		if s.contains("first contracted"):
			rd.resonance_first_contract = true
		else:
			rd.resonance_fast.append(Elements.from_name(s))
	rd.resonance_rate = float(res.get("rate", 1.25))
	rd.resonance_why = String(res.get("why", ""))
	rd.tint = Color(String(t.get("tint", "ffffff")))
	rd.tint_strength = float(t.get("tint_strength", 0.0))
	var body: Dictionary = r.get("body", {})
	rd.body_male = String(body.get("male", ""))
	rd.body_female = String(body.get("female", ""))
	return rd


static func build_class(c: Dictionary, t: Dictionary) -> ClassData:
	var cd := ClassData.new()
	cd.id = StringName(String(c["id"]))
	cd.display_name = String(c["name"])
	cd.house = String(c.get("house", ""))
	cd.tier = String(c.get("tier", "base"))
	cd.unlock = String(c.get("unlock", ""))
	cd.field_text = String(c.get("field", ""))
	cd.grid_text = String(c.get("grid", ""))
	cd.equipment = String(c.get("equipment", ""))
	var pp: Dictionary = c.get("popples", {})
	cd.popples_harvest = String(pp.get("harvest", ""))
	cd.popples_fight = String(pp.get("fight", ""))
	cd.from_classes = PackedStringArray(c.get("from", []))
	cd.races = (c.get("races", {}) as Dictionary).duplicate()
	var st: Array = t.get("stats", [46, 46, 40, 40, 50])
	cd.base_stats = Stats.make(int(st[0]), int(st[1]), int(st[2]), int(st[3]), int(st[4]))
	cd.main_stats = PackedStringArray(t.get("main_stats", []))
	cd.attack_style = String(t.get("attack_style", "slash"))
	cd.element = Elements.from_name(String(t.get("element", "Neutral")))
	var m := MoveData.new()
	var orb := cd.attack_style == "orb"
	m.id = &"orb" if orb else &"blade"
	m.display_name = "Orb" if orb else "Strike"
	m.power = int(t.get("attack_power", 32 if orb else 40))
	m.kind = MoveData.Kind.SPIRIT if orb else MoveData.Kind.PHYSICAL
	m.min_range = 1
	m.range_cells = 3 if orb else 1
	m.element = cd.element
	cd.attack_move = m
	cd.grid_move = _int_after(cd.grid_text, "Move", 4)
	cd.grid_jump = _int_after(cd.grid_text, "Jump", 2)
	var sk: Array = t.get("skills", [])
	cd.color = Color(String(sk[0].get("color", "ffd27a"))) if not sk.is_empty() else Color("ffd27a")
	var ss: Dictionary = c.get("starterSet", {})
	cd.starter_set_name = String(ss.get("name", ""))
	cd.starter_pieces = PackedStringArray(ss.get("pieces", []))
	cd.starter_race_variants = (ss.get("race", {}) as Dictionary).duplicate()
	for el in c.get("attunement", {}):
		var a: Dictionary = c["attunement"][el]
		cd.attunement[String(el)] = [String(a.get("stage1", "")), String(a.get("stage2", "")), String(a.get("stage3", ""))]
	cd.looks = (c.get("looks", {}) as Dictionary).duplicate()
	return cd


static func build_skill(class_id: String, slot: String, text: String, t: Dictionary) -> SkillData:
	var sd := SkillData.new()
	var nm := text.get_slice(":", 0).strip_edges()
	sd.display_name = nm
	sd.id = StringName("%s_%s" % [class_id, slug(nm)])
	sd.hero_class = class_id
	sd.slot = slot
	sd.description = text.get_slice(":", 1).strip_edges() if text.contains(":") else text
	sd.kind = String(t.get("kind", "dash_slash"))
	sd.effect = String(t.get("effect", ""))
	sd.reuses = String(t.get("reuses", ""))
	sd.element = Elements.from_name(String(t.get("element", "Neutral")))
	sd.icon_color = Color(String(t.get("color", "ffd27a")))
	var spirit := ["ember_orb", "bolt", "zone", "bind", "target_strike"].has(sd.kind) and sd.element != Elements.Type.NEUTRAL and sd.element != Elements.Type.EARTH
	sd.move_kind = MoveData.Kind.SPIRIT if spirit else MoveData.Kind.PHYSICAL
	sd.cooldown = float(t.get("cooldown", 4.0))
	sd.power = int(t.get("power", 50))
	sd.range_px = float(t.get("range_px", 56.0))
	sd.duration = float(t.get("duration", 0.0))
	sd.amount = float(t.get("amount", 0.0))
	sd.battle_power = int(t.get("battle_power", sd.power))
	sd.range_min = int(t.get("range_min", 1))
	sd.range_max = int(t.get("range_max", 1))
	sd.sp_cost = int(t.get("sp_cost", 3))
	sd.battle_cd = int(t.get("battle_cd", 2))
	sd.battle_target = String(t.get("battle_target", "enemy"))
	sd.battle_fx = String(t.get("battle_fx", ""))
	sd.battle_effect = String(t.get("battle_effect", "buff"))
	return sd
