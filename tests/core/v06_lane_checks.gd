extends RefCounted
## v0.6 lane checks (races, action sets, class paths, new skill kinds). Pure core: no nodes, no Game autoload.
## Called from tests/core/test_core.gd: `V06.run(check, db)`.

const RACE_KINDS := {"hunfolk": "race_rally", "sagiri": "race_watch", "rillkin": "race_slip", "iwabe": "race_brace", "yomayu": "race_rekindle"}
const RETARGETED := {"sm_javelin_toss": "javelin", "sm_spear_long_reach": "thrust", "bt_kunoichi_knife": "knife",
	"ll_twin_lumen_spears": "twin_spears", "ll_spear_volley": "spear_volley", "lb_propulse": "propel", "bm_shogun_draw": "iai_draw"}
## Battle presentations scripts/battle/tactics_battle.gd handles (a battle_fx, or a v0.2 kind it falls back to).
const BATTLE_FX := ["dash_slash", "ember_orb", "spin_slash", "bind", "bolt", "guard", "focus"]


static func _ctx(race: RaceData, class_id: String, level: int = 1) -> Dictionary:
	return {"race": race, "class_id": class_id, "hero_level": level, "seals": 0, "popples": [], "skill_stages": {},
		"mount_bond": 0.0, "crews_sent": 0}


static func _stages(class_id: String, stage: int) -> Dictionary:
	var out := {}
	for id in RaceClassDB.cls(class_id).skill_ids:
		out[String(id)] = stage
	return out


static func run(check: Callable, db: SpeciesDB) -> void:
	print("v0.6 lane: race actions, race x Popple, class path branches, skill shapes")
	var hun := RaceClassDB.race("hunfolk")
	var sag := RaceClassDB.race("sagiri")
	var ril := RaceClassDB.race("rillkin")
	var iwa := RaceClassDB.race("iwabe")
	var yom := RaceClassDB.race("yomayu")
	var froggle := db.get_species(&"froggle")
	var foxkit := db.get_species(&"foxkit")
	var mudlet := db.get_species(&"mudlet")
	var glimby := db.get_species(&"glimby")
	var dipdot := db.get_species(&"dipdot")
	var yukip := db.get_species(&"yukip")
	var kindlit := db.get_species(&"kindlit")
	var mossbit := db.get_species(&"mossbit")

	# --- 3a race action sets
	var sets_ok := true
	var why := ""
	for id in RaceClassDB.RACE_ORDER:
		var sid := RaceActions.active_id(id)
		var sd := SkillDB.get_skill(sid)
		var p := RaceActions.passive(id)
		var ok: bool = sid == StringName("race_" + id) and sd != null and sd.kind == RACE_KINDS[id] and sd.battle_fx in BATTLE_FX \
			and sd.hero_class == "race" and sd.display_name == String(RaceActions.active(id).get("name", "")) \
			and String(p.get("id", "")) != "" and String(p.get("name", "")) != "" and p.get("mods") is Dictionary \
			and RaceActions.skill_ids(id) == [sid]
		if not ok:
			why += id + " "
		sets_ok = sets_ok and ok
	check.call(sets_ok, "every race has one active skill that loads (new kind, battle_fx set) and one passive %s" % why)
	check.call(RaceActions.active_id("nobody") == &"" and RaceActions.skill_ids("nobody").is_empty() and RaceActions.passive("nobody").is_empty(), "an unknown race has no action set")
	check.call(is_equal_approx(RaceActions.popple_attack_mult(ril, froggle), 1.1) and is_equal_approx(RaceActions.popple_attack_mult(ril, foxkit), 1.0), "Rillkin Shipmates: Water Popples x1.10, Fire x1.00")
	check.call(is_equal_approx(RaceActions.popple_attack_mult(hun, foxkit, "foxkit"), 1.1) and is_equal_approx(RaceActions.popple_attack_mult(hun, froggle, "foxkit"), 1.0)
		and is_equal_approx(RaceActions.popple_attack_mult(hun, foxkit, ""), 1.0), "Hunfolk First Friend: the first contracted line x1.10, nothing before a contract")
	check.call(is_equal_approx(RaceActions.popple_attack_mult(hun, db.get_species(&"kumoroak"), "froggle"), 1.1), "First Friend follows the line through evolution (Kumoroak is Froggle's line)")
	check.call(is_equal_approx(RaceActions.popple_attack_mult(sag, foxkit, "", true), 1.2) and is_equal_approx(RaceActions.popple_attack_mult(sag, foxkit, "", false), 1.0), "Sagiri Still Watch: Popples hit the marked foe x1.20")
	check.call(is_equal_approx(RaceActions.popple_attack_mult(iwa, mudlet), 1.05) and is_equal_approx(RaceActions.popple_attack_mult(iwa, mossbit), 1.05) and is_equal_approx(RaceActions.popple_attack_mult(iwa, froggle), 1.0), "Iwabe Steady: Earth and Plant Popples x1.05")
	check.call(is_equal_approx(RaceActions.popple_attack_mult(null, froggle, "froggle", true), 1.0) and is_equal_approx(RaceActions.popple_attack_mult(ril, null), 1.0), "no race or no species: x1.00")
	check.call(is_equal_approx(RaceActions.skill_range_mult(sag, "bolt"), 1.15) and is_equal_approx(RaceActions.skill_range_mult(sag, "javelin"), 1.15)
		and is_equal_approx(RaceActions.skill_range_mult(sag, "thrust"), 1.0) and is_equal_approx(RaceActions.skill_range_mult(hun, "bolt"), 1.0)
		and is_equal_approx(RaceActions.skill_range_mult(null, "bolt"), 1.0), "Sagiri Long Sight: bolt / javelin / volley reach x1.15, nothing else")
	# timers
	var st := RaceActionState.new()
	st.mark_t = 6.0
	st.mark_id = 42
	st.brace_t = 1.5
	check.call(st.marked() and st.braced(), "mark and brace start")
	check.call(is_equal_approx(RaceActions.hero_damage_taken_mult(iwa, st), 0.5) and is_equal_approx(RaceActions.knockback_mult(iwa, st), 0.0)
		and is_equal_approx(RaceActions.popple_damage_taken_mult(iwa, st), 0.8), "Stone Root: damage x0.5, no knockback, Popples x0.8 while braced")
	st.tick(1.6)
	check.call(not st.braced() and st.marked() and st.mark_id == 42, "brace ends after 1.5 s, the mark is still on")
	check.call(is_equal_approx(RaceActions.hero_damage_taken_mult(iwa, st), 1.0) and is_equal_approx(RaceActions.knockback_mult(iwa, st), 0.5), "after the brace: full damage, Steady knockback x0.5")
	check.call(is_equal_approx(RaceActions.knockback_mult(hun, st), 1.0) and is_equal_approx(RaceActions.knockback_mult(null, null), 1.0), "other races are pushed as before")
	st.tick(5.0)
	check.call(not st.marked() and st.mark_id == 0, "the mark ends after 6 s")
	var lamp := RaceActionState.new()
	var paid := 0.0
	var early := false
	for i in 49:  # 4.9 s in 0.1 s steps
		paid += RaceActions.regen_due(yom, lamp, 0.1)
	early = paid > 0.0
	paid += RaceActions.regen_due(yom, lamp, 0.2)
	check.call(not early and is_equal_approx(paid, 0.03), "Lamplight: nothing before 5 s, then 3%% of max HP (%.3f)" % paid)
	for i in 50:
		paid += RaceActions.regen_due(yom, lamp, 0.1)
	check.call(is_equal_approx(paid, 0.06), "Lamplight pays 3% again after the next 5 s")
	check.call(is_equal_approx(RaceActions.regen_due(hun, RaceActionState.new(), 60.0), 0.0) and is_equal_approx(RaceActions.regen_due(null, RaceActionState.new(), 60.0), 0.0), "no Lamplight for other races")
	check.call(is_equal_approx(RaceActions.rekindle_heal(yom, false), 0.12) and is_equal_approx(RaceActions.rekindle_heal(yom, true), 0.144), "Rekindle heals 12%, x1.2 at night")

	# --- 3b race x Popple
	check.call(RacePopple.kinship(ril, froggle) == "kin" and RacePopple.kinship(ril, mudlet) == "friendly" and RacePopple.kinship(ril, kindlit) == "neutral", "Rillkin: Water is kin, riverbed Earth friendly, forest Fire neutral")
	check.call(RacePopple.kinship(sag, dipdot) == "kin" and RacePopple.kinship(sag, froggle) == "friendly" and RacePopple.kinship(sag, foxkit) == "neutral", "Sagiri: bird lines are kin, Water friendly, Fire neutral")
	check.call(RacePopple.kinship(iwa, mudlet) == "kin" and RacePopple.kinship(iwa, yukip) == "friendly" and RacePopple.kinship(iwa, foxkit) == "neutral", "Iwabe: Earth is kin, Frost friendly, Fire neutral")
	check.call(RacePopple.kinship(yom, glimby) == "kin" and RacePopple.kinship(yom, db.get_species(&"fukumi")) == "kin" and RacePopple.kinship(yom, froggle) == "neutral", "Yomayu: Light and Shadow are kin, Water neutral")
	check.call(RacePopple.kinship(hun, glimby) == "friendly" and RacePopple.kinship(hun, foxkit) == "neutral" and RacePopple.kinship(hun, foxkit, "foxkit") == "kin", "Hunfolk: Light friendly, the first contracted line is kin")
	check.call(RacePopple.kinship(null, froggle) == "neutral" and RacePopple.kinship(ril, null) == "neutral", "kinship without a race or species is neutral")
	var g_kin := RacePopple.greeting(ril, froggle)
	var g_fr := RacePopple.greeting(ril, mudlet)
	var g_no := RacePopple.greeting(ril, kindlit)
	check.call(is_equal_approx(g_kin["flee_mult"], 0.6) and is_equal_approx(g_kin["contract_time_mult"], 1.25), "greeting kin: flee x0.6, contract time x1.25")
	check.call(is_equal_approx(g_fr["flee_mult"], 0.8) and is_equal_approx(g_fr["contract_time_mult"], 1.1), "greeting friendly: flee x0.8, contract time x1.10")
	check.call(is_equal_approx(g_no["flee_mult"], 1.0) and is_equal_approx(g_no["contract_time_mult"], 1.0), "greeting neutral: x1 / x1")
	check.call(is_equal_approx(RacePopple.greeting(yom, glimby, true)["contract_time_mult"], 1.25 * 1.2) and is_equal_approx(RacePopple.greeting(yom, froggle, true)["contract_time_mult"], 1.0), "Yomayu at night: kin contract time x1.2 more, neutral unchanged")
	var cb := RacePopple.command_bonus(ril, "pets", Elements.Type.WATER)
	check.call(is_equal_approx(cb["cooldown_mult"], 0.5) and is_equal_approx(RacePopple.command_bonus(ril, "pets", Elements.Type.FIRE)["cooldown_mult"], 1.0)
		and is_equal_approx(RacePopple.command_bonus(ril, "treat", Elements.Type.WATER)["cooldown_mult"], 1.0), "Rillkin + Water lead: pets / pair commands cool down x0.5")
	check.call(is_equal_approx(RacePopple.command_bonus(yom, "heal", -1, true)["amount_mult"], 1.2) and is_equal_approx(RacePopple.command_bonus(yom, "heal", -1, false)["amount_mult"], 1.0), "Yomayu: heal commands x1.2 at night only")
	check.call(is_equal_approx(RacePopple.command_bonus(hun, "stack")["duration_mult"], 1.25) and is_equal_approx(RacePopple.command_bonus(hun, "pets")["duration_mult"], 1.0)
		and is_equal_approx(RacePopple.command_bonus(null, "stack")["duration_mult"], 1.0), "Hunfolk: treat / stack last x1.25")
	check.call(is_equal_approx(RacePopple.mount_bond_mult(iwa, "paddyhorn"), 1.25) and is_equal_approx(RacePopple.mount_bond_mult(iwa, "uribun"), 1.25)
		and is_equal_approx(RacePopple.mount_bond_mult(iwa, "akarima"), 1.0) and is_equal_approx(RacePopple.mount_bond_mult(hun, "paddyhorn"), 1.0), "Iwabe: heavy mount lines gain bond x1.25")
	var sums := true
	for r in RaceClassDB.races():
		var s := RacePopple.summary(r)
		sums = sums and s.size() == 3 and s[0].length() > 8 and s[1].length() > 8 and s[2].begins_with("Kin: ")
	check.call(sums and RacePopple.summary(null).is_empty(), "every race has a 3-line summary")

	# --- 3c class path branches
	var have_all := true
	var from_ok := true
	var miss := ""
	for id in RaceClassDB.CLASS_ORDER:
		var cd := RaceClassDB.cls(id)
		var r := ClassPaths.requirement(id)
		if cd.tier == "path":
			have_all = have_all and r.is_empty()
			continue
		if r.is_empty() or String(r.get("path", "")) != cd.path or (r.get("from", []) as Array).is_empty():
			have_all = false
			miss += id + " "
		for f in r.get("from", []):
			from_ok = from_ok and RaceClassDB.cls(String(f)) != null
	check.call(have_all, "every non-path class has a branch rule under its own path %s" % miss)
	check.call(from_ok and ClassPaths.branches().size() == 17, "all 17 branch rules list existing classes in `from`")
	var known := true
	for id in ClassPaths.branches():
		known = known and RaceClassDB.cls(String(id)) != null
	check.call(known, "no branch rule names an unknown class")
	check.call(not ClassPaths.has_cycle(), "the branch graph has no cycle")
	var reach := true
	for p in RaceClassDB.PATH_ORDER:
		var got := ClassPaths.reachable(p)
		for id in RaceClassDB.classes_in_path(p):
			if not got.has(id) and not _reached_elsewhere(id):
				reach = false
				miss += "%s>%s " % [p, id]
		check.call(ClassPaths.tree(p).size() == RaceClassDB.classes_in_path(p).size() and int(ClassPaths.tree(p)[0]["tier"]) == 0, "tree(%s) lists every class under the path, start class first" % p)
	check.call(reach, "each path reaches every class under it %s" % miss)
	check.call(ClassPaths.rank_level(2) == 10 and ClassPaths.rank_level(3) == 15 and ClassPaths.rank_level(4) == 20 and ClassPaths.bond_level(2) == 50, "rank 2 / 3 / 4 = hero Lv 10 / 15 / 20, bond 2 = 50")
	# a fresh Lv 1 hero
	var fresh := _ctx(hun, "sword_master_sword", 1)
	check.call(ClassPaths.available(fresh).is_empty(), "a fresh Lv 1 hero has no open branch")
	var c1 := ClassPaths.check("swordsman", fresh)
	check.call(not c1["ok"] and Array(c1["keys"]) == ["level"] and c1["missing"][0] == "level: reach hero Lv 10", "Swordsman from Sword Master (Sword): missing only the level (%s)" % ", ".join(c1["missing"]))
	fresh["hero_level"] = 10
	check.call(ClassPaths.check("swordsman", fresh)["ok"] and ClassPaths.available(fresh) == ["swordsman", "brawler", "tinker"], "at Lv 10 the sword opens Swordsman, Brawler and Tinker (%s)" % ", ".join(ClassPaths.available(fresh)))
	check.call(Array(ClassPaths.check("archer", fresh)["keys"]) == ["from"], "Archer needs the bow, not the sword")
	check.call(ClassPaths.available(_ctx(hun, "sword_master_bow", 10)) == ["archer", "brawler", "tinker"], "the bow opens Archer, Brawler and Tinker")
	check.call(ClassPaths.available(_ctx(hun, "light_bearer", 10)) == ["wizard"] and ClassPaths.available(_ctx(hun, "beast_tamer", 10)) == ["tender"], "Light Bearer opens Wizard, Beast Tamer opens Tender")
	# race lock
	var iw := ClassPaths.check("wizard", _ctx(iwa, "light_bearer", 50))
	check.call(not iw["ok"] and Array(iw["keys"]) == ["race"], "race lock: an Iwabe can never open Wizard")
	check.call(ClassPaths.available(_ctx(iwa, "light_bearer", 50)).is_empty() and ClassPaths.next_steps(_ctx(iwa, "light_bearer", 50)).size() == 1, "Iwabe Light Bearer: no base branch; next_steps keeps only the open-to-all Lumen Lancer")
	check.call(ClassPaths.check("brawler", _ctx(iwa, "sword_master_spear", 10))["ok"] and not ClassPaths.check("brawler", _ctx(sag, "sword_master_spear", 10))["ok"], "Brawler opens for Iwabe, not for Sagiri")
	# seals, Popple element and bond, mastery
	var storm := _ctx(sag, "wizard", 20)
	check.call(Array(ClassPaths.check("storm_caller", storm)["keys"]) == ["seals", "popple"], "Storm Caller at Lv 20: missing 2 seals and a Wind Popple")
	storm["seals"] = 2
	storm["popples"] = [{"element": Elements.Type.WATER, "bond": 90.0}]
	check.call(Array(ClassPaths.check("storm_caller", storm)["keys"]) == ["popple"], "a Water Popple is not a Wind Popple")
	storm["popples"] = [{"element": [Elements.Type.WATER, Elements.Type.WIND], "bond": 0.0}]
	check.call(ClassPaths.check("storm_caller", storm)["ok"], "Storm Caller opens with 2 seals and any Wind Popple")
	storm["hero_level"] = 19
	check.call(Array(ClassPaths.check("storm_caller", storm)["keys"]) == ["level"], "Storm Caller needs rank 4 (Lv 20)")
	var warden := _ctx(yom, "tender", 15)
	warden["popples"] = [{"element": Elements.Type.LIGHT, "bond": 49.0}]
	check.call(Array(ClassPaths.check("lantern_warden", warden)["keys"]) == ["popple"], "Lantern Warden: a Light Popple under bond 50 is not enough")
	warden["popples"] = [{"element": Elements.Type.LIGHT, "bond": 50.0}]
	check.call(ClassPaths.check("lantern_warden", warden)["ok"], "Lantern Warden opens with a Light Popple at bond 50")
	var monk := _ctx(iwa, "brawler", 30)
	monk["seals"] = 1
	monk["skill_stages"] = _stages("brawler", 2)
	check.call(Array(ClassPaths.check("spring_monk", monk)["keys"]) == ["mastered"], "Spring Monk: Brawler skills at stage II are not mastered")
	monk["skill_stages"] = _stages("brawler", 3)
	check.call(ClassPaths.check("spring_monk", monk)["ok"] and ClassPaths.mastered("brawler", monk["skill_stages"]) and not ClassPaths.mastered("brawler", {}), "Spring Monk opens with every Brawler skill at stage III")
	var saddle := _ctx(hun, "tender", 15)
	check.call(Array(ClassPaths.check("saddle_knight", saddle)["keys"]) == ["mount"], "Saddle Knight needs a mount at bond 75")
	saddle["mount_bond"] = 75.0
	check.call(ClassPaths.check("saddle_knight", saddle)["ok"], "Saddle Knight opens from Tender with mount bond 75")
	var ferry := _ctx(ril, "tinker", 15)
	check.call(Array(ClassPaths.check("ferrywright", ferry)["keys"]) == ["crews"], "Ferrywright needs 2 Harvest crews sent")
	# Blade Master: sword or spear, not bow
	var bm := _ctx(hun, "sword_master_sword", 30)
	bm["seals"] = 1
	bm["skill_stages"] = _stages("sword_master_sword", 3)
	check.call(ClassPaths.check("blade_master", bm)["ok"], "Blade Master opens from Sword Master (Sword)")
	bm["class_id"] = "sword_master_spear"
	bm["skill_stages"] = _stages("sword_master_spear", 3)
	check.call(ClassPaths.check("blade_master", bm)["ok"], "Blade Master opens from Sword Master (Spear)")
	bm["class_id"] = "sword_master_bow"
	bm["skill_stages"] = _stages("sword_master_bow", 3)
	check.call(Array(ClassPaths.check("blade_master", bm)["keys"]) == ["from"], "Blade Master does not open from the bow")
	var t_ctx := _ctx(hun, "sword_master_sword", 1)
	t_ctx["testing"] = true
	check.call(ClassPaths.check("blade_master", t_ctx)["ok"] and not ClassPaths.check("swordsman", t_ctx)["ok"], "open_for_testing: a testing ctx skips the requires of Blade Master only")
	var steps := ClassPaths.next_steps(_ctx(hun, "sword_master_sword", 10))
	check.call(steps.size() == 1 and steps[0]["id"] == "blade_master" and Array(steps[0]["keys"]) == ["seals", "mastered"], "next_steps lists the locked branches with what is missing")
	check.call(not ClassPaths.check("no_such_class", fresh)["ok"] and not ClassPaths.check("sword_master_sword", fresh)["ok"], "unknown ids and path start classes are not branches")

	# --- extra_ids on the skill board
	var before: Array[StringName] = SkillProgress.extra_ids.duplicate()
	var plain := SkillProgress.board("swordsman")
	SkillProgress.extra_ids = RaceActions.skill_ids("rillkin")
	var b := SkillProgress.board("swordsman")
	var l := SkillProgress.learned("swordsman", 1)
	check.call(b.size() == plain.size() + 1 and b.back() == &"race_rillkin" and l.has(&"race_rillkin") and SkillProgress.learn_level("swordsman", &"race_rillkin") == 0, "the race skill is the last card on the board and known from Lv 1")
	SkillProgress.extra_ids = [&"race_rillkin", &"race_rillkin", plain[0], &""]
	check.call(SkillProgress.board("swordsman").size() == plain.size() + 1 and SkillProgress.learned("swordsman", 99).count(&"race_rillkin") == 1, "extra ids never duplicate a card")
	var lo := Loadouts.make(SkillDB.default_loadout("swordsman"))
	SkillProgress.extra_ids = RaceActions.skill_ids("rillkin")
	lo.equip(0, 2, &"race_rillkin")
	lo.sanitize(SkillProgress.learned("swordsman", 5))
	check.call(lo.get_set(0)[2] == &"race_rillkin" and lo.get_set(0).size() == 3, "the race skill can sit in a loadout slot")
	SkillProgress.extra_ids = before
	check.call(SkillProgress.board("swordsman") == plain, "without extra ids the board is as before")

	# --- 3d skill shapes and the retargeted skills
	var pts := SkillShapes.line_points(Vector2.ZERO, Vector2(2, 0), 50.0, 12.0)
	var inside := true
	for p in pts:
		inside = inside and p.length() <= 50.001 and is_zero_approx(p.y)
	check.call(inside and pts.size() == 5 and pts[pts.size() - 1].is_equal_approx(Vector2(50, 0)), "line samples stay inside the range and end on it (%d points)" % pts.size())
	check.call(SkillShapes.line_points(Vector2.ZERO, Vector2.ZERO, 50.0).is_empty(), "no direction: no line")
	check.call(SkillShapes.in_line(Vector2(40, 5), Vector2.RIGHT, 60.0, 8.0) and not SkillShapes.in_line(Vector2(40, 9), Vector2.RIGHT, 60.0, 8.0)
		and not SkillShapes.in_line(Vector2(61, 0), Vector2.RIGHT, 60.0, 8.0) and not SkillShapes.in_line(Vector2(-5, 0), Vector2.RIGHT, 60.0, 8.0), "line hit: inside the length and the half width, never behind")
	check.call(SkillShapes.pierce_count(5, 3) == 3 and SkillShapes.pierce_count(2, 3) == 2 and SkillShapes.pierce_count(0, 3) == 0 and SkillShapes.pierce_count(4, 0) == 1, "javelin pierces up to 3 foes")
	check.call(is_equal_approx(SkillShapes.pierce_mult(0), 1.0) and is_equal_approx(SkillShapes.pierce_mult(1), 0.8) and is_equal_approx(SkillShapes.pierce_mult(2), 0.6) and is_equal_approx(SkillShapes.pierce_mult(9), 0.0), "javelin: -20% for each foe pierced")
	check.call(SkillShapes.pierce_order([80.0, 20.0, 50.0, 30.0], 3) == [1, 3, 2], "the javelin hits the nearest foes first")
	var fan := SkillShapes.fan_angles(3, 0.6)
	var fan4 := SkillShapes.fan_angles(4, 0.6)
	check.call(fan.size() == 3 and is_equal_approx(fan[0], -0.3) and is_zero_approx(fan[1]) and is_equal_approx(fan[2], 0.3), "a fan of 3 is symmetric around the facing")
	check.call(fan4.size() == 4 and is_equal_approx(fan4[0], -fan4[3]) and is_equal_approx(fan4[1], -fan4[2]) and SkillShapes.fan_angles(1, 0.6)[0] == 0.0 and SkillShapes.fan_angles(0, 0.6).is_empty(), "fans of 4, 1 and 0 spears")
	check.call(SkillShapes.in_cone(Vector2(30, 5), Vector2.RIGHT, 44.0, 0.45) and not SkillShapes.in_cone(Vector2(-30, 0), Vector2.RIGHT, 44.0, 0.45)
		and not SkillShapes.in_cone(Vector2(50, 0), Vector2.RIGHT, 44.0, 0.45) and SkillShapes.in_cone(Vector2(-4, 0), Vector2.RIGHT, 44.0, 0.45), "cone: in front and in reach, or right on the caster")
	check.call(is_equal_approx(SkillShapes.cone_falloff(0.0, 40.0), 1.0) and is_equal_approx(SkillShapes.cone_falloff(20.0, 40.0), 0.75) and is_equal_approx(SkillShapes.cone_falloff(99.0, 40.0), 0.5), "Propulse damage falls to x0.5 at the edge")
	var re_ok := true
	for id in RETARGETED:
		var sd := SkillDB.get_skill(StringName(id))
		if sd == null or sd.kind != RETARGETED[id] or not (sd.battle_fx in BATTLE_FX) or sd.reuses != "" or sd.range_px <= 0.0:
			re_ok = false
			miss += id + " "
	check.call(re_ok, "the 7 retargeted skills have their new kind and still have a battle_fx %s" % miss)
	check.call(int(SkillDB.get_skill(&"sm_javelin_toss").amount) == 3 and int(SkillDB.get_skill(&"ll_spear_volley").amount) == 3 and SkillDB.get_skill(&"bt_kunoichi_knife").duration > 0.0, "javelin pierces 3, the volley throws 3, the knife marks")
	var kinds_ok := true
	for id in RaceClassDB.CLASS_ORDER:
		for sid in RaceClassDB.cls(id).skill_ids:
			var sd2 := SkillDB.get_skill(sid)
			kinds_ok = kinds_ok and sd2 != null and (sd2.battle_fx != "" or not (sd2.kind in RETARGETED.values()))
	check.call(kinds_ok, "no class skill with a new kind is missing its battle presentation")
	# v0.6.3 race sprites: the v0.6.1 race sheets are now the fallback under the final race art: check them with it hidden
	var hidden := _hide_race_art()
	_race_sheet_checks(check)
	_show_race_art(hidden)
	_race_rider_checks(check)
	_weapon_set_checks(check)


## v0.6.1 races: baked race sheets (tools/gen_race_sets.py -> data/visuals/v5_<hero>_<race>.tres) and the fallback
## (no race .tres: the v5 Hunfolk sheet with the race tint + RaceTrait overlay). Passes with any subset of races baked.
static func _race_sheet_checks(check: Callable) -> void:
	print("v0.6.1 races: race sheets and fallback")
	var baked: Array = []
	for hero in ["boy", "girl"]:
		var v5meta: Array = []
		for suf in ["", "-action"]:
			v5meta.append(JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/v5/%s%s.json" % [hero, suf])))
		var parts: Dictionary = ((HeroVisual.looks()["sets"] as Dictionary)["v5_" + hero] as Dictionary)["parts"]
		for race in ["sagiri", "rillkin", "iwabe", "yomayu"]:
			var sid := "v5_%s_%s" % [hero, race]
			var path := HeroVisual.DIR + sid + ".tres"
			var tag := "%s %s" % [hero, race]
			# a save stores the race id only: it must resolve with the race sheet and without it (fallback)
			var fb := _resolve_without(path, hero, race)
			check.call(fb != null and String(fb.id) == "v5_" + hero and fb.tint_strength > 0.0 and not fb.traits_baked
				and RaceTrait.shows_race(fb, hero, race) == RaceTrait.available("v5_" + hero, hero, race),
				"%s: with no race sheet the hero falls back to v5_%s + race tint (+ trait overlay)" % [tag, hero])
			if not ResourceLoader.exists(path):
				continue
			baked.append(sid)
			var s := load(path) as SpriteSet
			check.call(s != null and String(s.id) == sid and s.generation == "v5" and s.race == race and s.hero == hero and s.traits_baked
				and s.sheets.size() == 2 and is_equal_approx(s.pixel_scale, 0.5) and s.height_px > 0, "%s: race set loads (v5, baked, 2 sheets)" % tag)
			if s == null or s.sheets.size() != 2:
				continue
			var same := true
			var pal := {}
			var names: Array = []
			for i in 2:
				var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(s.sheets[i].get_basename() + ".json"))
				var v: Dictionary = v5meta[i]
				for k in ["columns", "rows", "directions", "mirror"]:
					same = same and str(m.get(k)) == str(v.get(k))
				same = same and (m["anims"] as Dictionary).keys() == (v["anims"] as Dictionary).keys()
				for an in v["anims"]:
					var a: Dictionary = m["anims"].get(an, {})
					var b: Dictionary = v["anims"][an]
					same = same and str(a.get("frames")) == str(b.get("frames")) and str(a.get("fps")) == str(b.get("fps")) \
						and str(a.get("loop")) == str(b.get("loop")) and str(a.get("events")) == str(b.get("events"))
					names.append(an)
				for h in m.get("palette", []):
					pal[String(h).to_lower()] = true
			check.call(same, "%s: sheet json has the v5 anim names, frames, fps, loop, events, mirror" % tag)
			var miss: Array = []
			for part in parts:
				for h in parts[part]:
					if not pal.has(String(h).to_lower()):
						miss.append(h)
			check.call(miss.is_empty(), "%s: every clothing hex of v5_%s is in the race sheet palette %s" % [tag, hero, miss])
			var ld := SheetLoader.load_sheets(Array(s.sheets))
			var sf: SpriteFrames = ld["frames"]
			check.call(sf.has_animation(&"idle_s") and sf.has_animation(&"roll_s") and (ld["events"] as Dictionary).has("roll_s")
				and (ld["events"] as Dictionary).size() == _event_count(v5meta), "%s: move + action sheets merge on the feet (idle_s, roll_s, events kept)" % tag)
			var sk := SocketOverlay.read_json(SocketOverlay.sockets_path(sid))
			var sk_ok: bool = String(sk.get("kit_base", "")) == "v5_" + hero
			for an in names:
				sk_ok = sk_ok and (sk.get("anims", {}) as Dictionary).has(an)
			check.call(sk_ok and bool(sk["anims"]["roll_s"].get("tumble", false)), "%s: sockets json covers every anim, kit_base v5_%s, roll tumbles" % [tag, hero])
			var tiers_ok := true
			for tier in 4:
				var r := HeroVisual.resolve(hero, race, "sword_master_spear", "v5", tier)
				tiers_ok = tiers_ok and r != null and String(r.id) == sid and r.tint_strength == 0.0 and not r.tint_skin_only \
					and not r.palette_from.is_empty() and r.traits_baked and r.look_tier == maxi(tier, 1)
			check.call(tiers_ok, "%s: resolve picks the race set at tiers 0-3, class swaps on, no tint" % tag)
			var t3 := HeroVisual.resolve(hero, race, "light_bearer", "v5", 3)
			check.call(t3.palette_from.size() > HeroVisual.resolve(hero, race, "light_bearer", "v5", 1).palette_from.size(), "%s: tier 3 swaps more colours than tier 1 (trim to gold)" % tag)
			check.call(RaceTrait.shows_race(s, hero, race) and ClassKit.available(sid, hero, "sword_master_spear") and ClassKit.available(sid, hero, "light_bearer"),
				"%s: race shown by the sheet (no trait overlay, no tag); class kits available" % tag)
	print("  baked race sets: %s" % (", ".join(baked) if not baked.is_empty() else "none (all races on the tinted fallback)"))


## v0.6.3 race sprites: make HeroVisual.race_art find nothing (its v063 .tres paths cached as missing); returns what
## the cache held, for _show_race_art.
static func _hide_race_art() -> Dictionary:
	var held := {}
	for hero in ["boy", "girl"]:
		for race in ["sagiri", "rillkin", "iwabe", "yomayu"]:
			for w in ["sword", "spear", "bow", "staff", "knife"]:
				var p := HeroVisual.DIR + WeaponSets.set_stem("v5", hero, w, race) + ".tres"
				held[p] = [HeroVisual._cache.has(p), HeroVisual._cache.get(p)]
				HeroVisual._cache[p] = null
	HeroVisual._resolved.clear()
	return held


static func _show_race_art(held: Dictionary) -> void:
	for p in held:
		if bool(held[p][0]):
			HeroVisual._cache[p] = held[p][1]
		else:
			HeroVisual._cache.erase(p)
	HeroVisual._resolved.clear()


static func _event_count(metas: Array) -> int:
	var n := 0
	for m in metas:
		for an in m["anims"]:
			if (m["anims"][an] as Dictionary).has("events"):
				n += 1
	return n


## HeroVisual.resolve as if `path` (a race .tres) did not exist; the caches are put back afterwards.
static func _resolve_without(path: String, hero: String, race: String) -> SpriteSet:
	var had: bool = HeroVisual._cache.has(path)
	var old: Variant = HeroVisual._cache.get(path)
	var t1 := path.replace(".tres", "_t1.tres")
	var had_t1: bool = HeroVisual._cache.has(t1)
	var old_t1: Variant = HeroVisual._cache.get(t1)
	HeroVisual._cache[path] = null
	HeroVisual._cache[t1] = null
	HeroVisual._resolved.clear()
	var out := HeroVisual.resolve(hero, race, "sword_master_sword", "v5", 1)
	if had:
		HeroVisual._cache[path] = old
	else:
		HeroVisual._cache.erase(path)
	if had_t1:
		HeroVisual._cache[t1] = old_t1
	else:
		HeroVisual._cache.erase(t1)
	HeroVisual._resolved.clear()
	return out


## Saddle Knight sits under Beast Tamer but also opens from Swordsman: a class counts as reached if any path gets there.
static func _reached_elsewhere(id: String) -> bool:
	for p in RaceClassDB.PATH_ORDER:
		if ClassPaths.reachable(p).has(id):
			return true
	return false


## v0.6.1 slice 2: race riders on mounts (data/visuals/race_riders.json -> HeroVisual.rider_sheet; Mount.rider_sheet
## falls back to the Hunfolk rider of data/mounts.json). Passes with any subset of rider sheets present.
static func _race_rider_checks(check: Callable) -> void:
	print("v0.6.1 races: riders on mounts")
	var riders: Variant = JSON.parse_string(FileAccess.get_file_as_string(HeroVisual.RIDERS_PATH)) if FileAccess.file_exists(HeroVisual.RIDERS_PATH) else {}
	check.call(riders is Dictionary, "race_riders.json parses (written by tools/gen_race_sets.py)")
	var found: Array = []
	for mount in ["akarima", "whalesy", "kazetsuru"]:
		for hero in ["boy", "girl"]:
			var hun := String((MountRules.info(mount).get("ridden", {}) as Dictionary).get(hero, ""))
			check.call(hun != "" and ResourceLoader.exists(hun), "%s %s: the Hunfolk rider sheet exists (%s)" % [mount, hero, hun])
			check.call(HeroVisual.rider_sheet(mount, hero, "hunfolk", hun) == hun and HeroVisual.rider_sheet(mount, hero, "nobody", hun) == hun
				and HeroVisual.rider_sheet("no_such_mount", hero, "sagiri", hun) == hun, "%s %s: Hunfolk, unknown races and unknown mounts get the Hunfolk rider" % [mount, hero])
			var v6: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(hun.get_basename() + ".json"))
			for race in ["sagiri", "rillkin", "iwabe", "yomayu"]:
				var p := HeroVisual.rider_sheet(mount, hero, race, hun)
				var listed := String(((riders as Dictionary).get(mount, {}) as Dictionary).get(hero, {}).get(race, "")) if riders is Dictionary else ""
				if p == hun:
					check.call(listed == "" or not ResourceLoader.exists(listed), "%s %s %s: no race rider sheet, falls back to the Hunfolk rider" % [mount, hero, race])
					continue
				found.append("%s/%s/%s" % [mount, hero, race])
				var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p.get_basename() + ".json"))
				var same: bool = (m.get("anims", {}) as Dictionary).keys() == (v6["anims"] as Dictionary).keys()
				for an in v6["anims"]:
					same = same and str((m["anims"].get(an, {}) as Dictionary).get("frames")) == str(v6["anims"][an].get("frames")) \
						and str(m["anims"].get(an, {}).get("fps")) == str(v6["anims"][an].get("fps"))
				same = same and str(m.get("mirror")) == str(v6.get("mirror")) and str(m.get("native_resolution")) == str(v6.get("native_resolution"))
				var ra_ok: bool = m.get("rider_anchor") is Dictionary and (m["rider_anchor"] as Dictionary).keys() == (v6["rider_anchor"] as Dictionary).keys()
				check.call(same and ra_ok and int(m["cell"][0]) == int(v6["cell"][0]) and int(m["cell"][1]) >= int(v6["cell"][1]),
					"%s %s %s: race rider json keeps the v6 anims, fps, mirror, rider_anchor, native_resolution (cell padded on top only)" % [mount, hero, race])
				var ld := SheetLoader.load_sheets([p])
				check.call((ld["frames"] as SpriteFrames).has_animation(&"idle_s") or (ld["frames"] as SpriteFrames).has_animation(&"walk_s"), "%s %s %s: race rider sheet loads" % [mount, hero, race])
	print("  race rider sheets: %s" % (", ".join(found) if not found.is_empty() else "none (all races ride as the Hunfolk rider)"))
	# race sets keep resolving for tiers 0-3 next to the riders
	var ok := true
	for hero in ["boy", "girl"]:
		for race in ["sagiri", "rillkin", "iwabe", "yomayu"]:
			for tier in 4:
				var r := HeroVisual.resolve(hero, race, "light_bearer", "v5", tier)
				ok = ok and r != null and (r.race == race or String(r.id) == "v5_" + hero) and (r.look_tier == maxi(tier, 1) or r.art_final)  # v0.6.3: final race art has no tiers
	check.call(ok, "every race still resolves a sprite set at look tiers 0-3")


## v0.6.2 class weapons: class -> weapon -> kit (data/visuals/class_weapons.json, data/action_kits.json) and the
## weapon sets tools/gen_weapon_sets.py built (data/visuals/v5_<hero>_w_<weapon>.tres). Passes with any subset built.
static func _weapon_set_checks(check: Callable) -> void:
	print("v0.6.2 class weapons: weapon sets, kits, fallback")
	check.call(WeaponSets.weapon_for("sword_master_spear") == "spear" and WeaponSets.weapon_for("sword_master_bow") == "bow"
		and WeaponSets.weapon_for("light_bearer") == "staff" and WeaponSets.weapon_for("beast_tamer") == "knife"
		and WeaponSets.weapon_for("sword_master_sword") == "sword" and WeaponSets.weapon_for("no_such_class") == "",
		"class_weapons.json: the start classes map to their weapon, an unknown class to none")
	var need := {"spear": ["thrust1", "thrust2", "sweep"], "bow": ["aim", "fire", "fire2"], "knife": ["stab1", "stab2", "whistle"]}
	for w in need:
		var k := WeaponSets.kit(w)
		var anims: Array = []
		for st in k.get("steps", []):
			anims.append(String(st.get("anim", "")))
		check.call(anims == need[w] and WeaponSets.is_weapon_kit(k), "action kit for %s: %s" % [w, str(anims)])
	check.call(WeaponSets.orb_style("staff") and WeaponSets.kit("sword") == ActionKit.data()["sword_master_sword"],
		"staff keeps the orb attack; sword uses the unchanged sword_master_sword kit")
	check.call(not WeaponSets.is_weapon_kit(ActionKit.data()["sword_master_sword"]) and not WeaponSets.is_weapon_kit(ActionKit.data()["default_slash"]),
		"the v0.6 kits are not weapon kits (a class without a weapon set falls back to them)")
	var lay := SocketOverlay.read_json(ClassKit.ATLAS)
	var held_spear := false
	var kept := true
	for e in ((lay.get("kits", {}) as Dictionary).get("sm_spear", {}) as Dictionary).get("boy", {}).get("s", []):
		if bool(e.get("held", false)):
			held_spear = WeaponSets.is_weapon_layer("sm_spear", "boy", e)
		elif WeaponSets.is_weapon_layer("sm_spear", "boy", e):
			kept = false
	check.call(held_spear and kept, "ClassKit: only the carried spear is a weapon layer (plume, quiver, mantle stay)")
	var built: Array = []
	for hero in ["boy", "girl"]:
		for w in ["sword", "spear", "bow", "staff", "knife"]:
			var sid := WeaponSets.set_stem("v5", hero, w)
			var path := HeroVisual.DIR + sid + ".tres"
			if not ResourceLoader.exists(path):
				continue
			built.append("%s(%s)" % [sid, (load(path) as SpriteSet).weapon_status])
			var s := load(path) as SpriteSet
			var ld := SheetLoader.load_sheets(Array(s.sheets))
			var sf: SpriteFrames = ld["frames"]
			var ok: bool = s.weapon == w and s.hero == hero and sf.has_animation(&"idle_s") and sf.has_animation(&"walk_e") and sf.has_animation(&"roll_s")
			for an in (need.get(w, []) as Array):
				ok = ok and sf.has_animation(StringName(an + "_e"))
			check.call(ok, "%s: loads, weapon %s, move + roll + chain rows merge" % [sid, w])
			var sk := SocketOverlay.read_json(SocketOverlay.sockets_path(sid))
			check.call(String(sk.get("kit_base", "")) == "v5_" + hero and (sk.get("anims", {}) as Dictionary).has("idle_s"), "%s: sockets (kit_base v5_%s)" % [sid, hero])
			var cls: String = {"sword": "sword_master_sword", "spear": "sword_master_spear", "bow": "sword_master_bow", "staff": "light_bearer", "knife": "beast_tamer"}[w]
			var r := HeroVisual.resolve(hero, "hunfolk", cls, "v5", 1)
			check.call(r != null and String(r.id) == sid and r.weapon == w and r.tint_strength == 0.0, "%s: Hunfolk %s resolves to it" % [sid, cls])
			# v0.6.3 race sprites: a non-Hunfolk race wears its own final art (Rillkin: the knife set) for any class
			var race_r := HeroVisual.resolve(hero, "rillkin", cls, "v5", 1)
			check.call(race_r != null and race_r.weapon == "knife" and race_r.art_final and race_r.race == "rillkin", "%s: a non-Hunfolk race wears its v063 race set, not this one" % sid)
	print("  weapon sets: %s" % (", ".join(built) if not built.is_empty() else "none (every class on today's look and attack)"))

