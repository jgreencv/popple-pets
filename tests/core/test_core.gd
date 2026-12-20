extends SceneTree
## Headless tests for scripts/core (pure formulas). Run:
##   godot --headless --path . --script res://tests/core/test_core.gd
## Exits 1 on failure (used by CI).

var failures := 0


const V03_CLASSES := ["swordsman", "wizard", "archer", "tender", "brawler", "tinker", "banner_knight", "wave_duelist",
	"saddle_knight", "ink_sage", "storm_caller", "reedlancer", "lantern_warden", "spring_monk", "ferrywright"]


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		printerr("  FAIL ", msg)


func _init() -> void:
	print("core tests")
	# level curve (combat.md 2.2)
	check(Stats.xp_to_next(1) == 32, "xp L1->2 = 32")
	check(Stats.xp_to_next(10) == 399, "xp L10->11 = 399")
	check(Stats.xp_to_next(30) == 1991, "xp L30->31 = 1991")
	check(Stats.xp_to_next(49) == 4136, "xp L49->50 = 4136")
	check(Stats.hp_at(50, 8) == 105, "Froggle HP at L8 = 105")
	check(Stats.xp_for_ko(4, true) == 48, "KO xp vs trainer L4 = 48")
	check(Stats.move_bonus(62) == 0 and Stats.move_bonus(75) == 1 and Stats.move_bonus(200) == 2, "SPD move bonus")
	# elements
	check(is_equal_approx(Elements.multiplier(Elements.Type.WATER, [Elements.Type.FIRE]), 1.5), "Water > Fire")
	check(is_equal_approx(Elements.multiplier(Elements.Type.FIRE, [Elements.Type.WATER]), 0.67), "Fire < Water")
	check(is_equal_approx(Elements.multiplier(Elements.Type.WATER, [Elements.Type.FIRE, Elements.Type.EARTH]), 2.25), "dual clamp 2.25")
	check(is_equal_approx(Elements.multiplier(Elements.Type.NEUTRAL, [Elements.Type.WATER]), 1.0), "Neutral is neutral")
	# damage: equal stats, L0 -> power * 0.5 * 0.6
	var mv := MoveData.new()
	mv.power = 100
	mv.element = Elements.Type.NEUTRAL
	var s := Stats.make(50, 40, 40, 40, 50)
	var r := Damage.compute(mv, s, 0, s, [Elements.Type.NEUTRAL])
	check(r.amount == 30, "damage 100 * 0.5 * 0.6 = 30 (got %d)" % r.amount)
	var rear := Damage.compute(mv, s, 0, s, [Elements.Type.NEUTRAL], {"flank": "rear"})
	var focused := Damage.compute(mv, s, 0, s, [Elements.Type.NEUTRAL], {"force_crit": true})
	check(focused.crit and focused.amount > r.amount, "Still Water: force_crit guarantees a critical")
	check(rear.amount == 37, "rear flank x1.25 = 37 (got %d)" % rear.amount)
	var act := Damage.compute_action(mv, s, 0, s, [Elements.Type.NEUTRAL])
	check(act.amount == 10, "action x0.35 = 10 (got %d)" % act.amount)
	# species data + evolution
	var db := SpeciesDB.new()
	var n := db.load_all()
	check(n >= 2 and db.has(&"froggle") and db.has(&"foxkit"), "species db loads froggle + foxkit (%d)" % n)
	var fr := Popple.create(db.get_species(&"froggle"), 6)  # v0.6: Nimbuffle also needs Lv 6 (data/evolutions.json)
	check(not fr.can_evolve(), "froggle cannot evolve at start")
	fr.bond = 60
	fr.flags.append("learned_rain_skill")
	check(fr.can_evolve() and fr.evolve(db) and fr.species.id == &"nimbuffle", "froggle -> nimbuffle at bond 3 + rain skill")
	check(fr.add_xp(1000) > 0, "xp levels up")
	# turn order
	var a := {"spd": 50, "uid": 1}
	var b := {"spd": 70, "uid": 2}
	var order := BattleRules.turn_order([a, b])
	check(order[0] == b, "faster unit acts first")
	check(BattleRules.reachable(Vector2i(0, 0), 2, Vector2i(8, 4), {}).size() == 5, "reachable within 2")
	check(BattleRules.cells_in_range(Vector2i(3, 2), 3, Vector2i(8, 5), 2).size() == 18, "ring range 2..3")
	check(Elements.from_name("Tide") == Elements.Type.WATER and Elements.from_name("Frost") == Elements.Type.FROST, "element names + aliases")
	var p25 := db.get_species(&"ripplet")
	check(p25 != null and p25.evolution.size() == 3, "popples-25 imported (Ripplet has 3 stages)")
	_v02_tests(db)
	_v03_tests(db)
	_v04_tests(db)
	_v04b_tests(db)
	_v06_lane_tests(db)
	_v05_tests()
	_v05_regions_tests()
	_v05_dream_tests()
	_v05_harvest_tests(db)

	_v05_lane_c_tests(db)
	_v06_story_tests()  # v06-story
	_v06_story_data_tests()  # v06-story
	_v06_systems_tests(db)

	_v06_music_tests()
	_v06_dojo_tests(db)  # v0.6 dojo
	_v06_env_tests(db)  # v0.6 environment
	_v06_env_pass2_tests()  # v0.6 environment

	# v0.6 live-combat: plug-in test files (each `extends RefCounted` with `func run(t)`; t = this script, use t.check)
	for lc in ["res://tests/core/test_live_combat_hero.gd", "res://tests/core/test_live_combat_world.gd", "res://tests/core/test_live_combat_dash.gd"]:
		if ResourceLoader.exists(lc):
			(load(lc) as GDScript).new().run(self)
	# end v0.6 live-combat
	_v06_lighting_tests()  # v0.6 lighting
	_v06_nav_tests()  # v0.6 nav (Worker 1): look tiers, equipment, registry, shell layout
	_v06_nav_pages_tests(db)
	_v06_nav_integration_tests()  # v0.6 nav integration: the Class page model, the Bag with real Equipment
	print("failures: ", failures)
	quit(1 if failures > 0 else 0)


## v0.2: systems ported from the Phaser v4.1 reference (app/tests/core.test.ts) + skills, levels, saves.
func _v02_tests(db: SpeciesDB) -> void:
	print("v0.2 ports")
	# bag (items.ts)
	var bag := Bag.new()
	check(bag.count("tea") == 3 and bag.petals == 0, "bag starts with 3 Healing Tea and 0 petals")
	var n := bag.use("tea", 10, 60)
	check(n == 30 and bag.count("tea") == 2, "tea heals half of max HP (%d)" % n)
	check(bag.use("tea", 60, 60) == 0 and bag.count("tea") == 2, "tea is not wasted on full HP")
	check(bag.use("tea", 0, 60) == 0, "tea does not revive a knocked-out unit")
	check(bag.use("tea", 55, 60) == 5, "tea heal is capped at max HP")
	bag.use("tea", 1, 60)
	check(bag.count("tea") == 0 and bag.list().is_empty() and bag.use("tea", 1, 60) == 0, "empty bag: no tea left")
	check(Bag.ITEMS["tea"]["name"] == "Healing Tea", "item name")
	var b2 := Bag.from_dict(Bag.new().to_dict())
	check(b2.count("tea") == 3, "bag round-trips through a dict")
	# party (party.ts)
	var party := Party.new()
	for id in [&"foxkit", &"froggle", &"ripplet", &"dipdot", &"gillbub", &"koiloo"]:
		party.add(Popple.create(db.get_species(id), 4))
	check(party.members.size() == Party.PARTY_MAX and party.is_full(), "party holds 6")
	check(party.team.size() == Party.FOLLOW_MAX, "3 follow in the field")
	check(party.add(Popple.create(db.get_species(&"kindlit"), 4)) == "harvest" and party.harvest.size() == 1, "the 7th goes to the Harvest list")
	var fourth: Popple = party.members[3]
	party.promote(fourth)
	check(party.is_out(fourth), "promote brings a Popple into the follow team")
	check(party.get_uid(fourth.uid) == fourth, "find a Popple by uid")
	# contract (contract.ts)
	var k := Contract.Knowledge.new()
	k.see("ripplet", 1)
	k.see("ripplet", 1)
	check(k.get_k("ripplet") == Contract.KNOWLEDGE["see"], "seeing the same Popple twice teaches once")
	for i in 10:
		k.fight("ripplet", 100 + i)
	check(k.get_k("ripplet") == 100 and k.get_k("dipdot") == 0, "knowledge caps at 100 and is per species")
	var ex := Contract.Exploration.new()
	var walk := PackedByteArray()
	walk.resize(40 * 20)
	walk.fill(1)
	ex.setup(40, 20, walk, 32)
	ex.visit(64, 64)
	var f1 := ex.frac()
	check(f1 > 0.0 and f1 < 0.05, "exploration starts small (%.1f%%)" % (f1 * 100.0))
	ex.visit(64, 64)
	check(is_equal_approx(ex.frac(), f1), "standing still explores nothing new")
	for x in range(64, 1200, 16):
		ex.visit(x, 64)
	check(ex.frac() > f1 * 5.0, "walking explores more (%d%%)" % ex.percent())
	check(Contract.compatibility(100, Contract.COMPAT["exploration_full_at"])["value"] == 100 and Contract.compatibility(0, 0)["value"] == 0, "compatibility runs 0..100")
	check(Contract.compatibility(70, 0.1)["value"] == int(round(0.7 * 70 + 0.3 * 25)), "compatibility = 0.7 knowledge + 0.3 exploration score")
	check(Contract.refuse_chance(80) == 0.0 and Contract.refuse_chance(0) == Contract.BOND["max_refuse"] and Contract.work_speed(80) == 1.0 \
		and Contract.work_speed(0) == Contract.BOND["slow_at_zero"], "low bond refuses and works slower; high bond never")
	var low := Contract.check("Bristlet", 0, 0, 50)
	check(low["chance"] == Contract.COMPAT["min_chance"] and String(low["advice"][0]).begins_with("Learn more about Bristlet"), "unknown species: min chance + advice")
	check(String(low["label"]).begins_with("Compatibility 0%"), "readout: " + low["label"])
	var known := Contract.check("Bristlet", 35, 0, 50)
	check(Array(known["advice"]).any(func(a: String) -> bool: return a.begins_with("Explore more of Suiren")), "well known but unexplored: explore advice")
	var weak := Contract.check("Bristlet", 100, 0.4, 5)
	check(weak["chance"] < known["chance"] + 0.5 and weak["chance"] < 0.95, "low Essence weakens the contract")
	# progression
	var pr := Progression.add_xp(5, 0, Stats.xp_to_next(5) + 3)
	check(pr["level"] == 6 and pr["xp"] == 3, "hero XP levels up and carries over")
	var g := Progression.gains(Stats.make(50, 40, 40, 40, 50), 5, 6)
	check(int(g["HP"]) > 0, "level up raises HP (+%d)" % int(g["HP"]))
	# skills as data
	check(SkillDB.load_all() >= 6, "skills load from data/skills")
	var ids := []
	for sd in SkillDB.for_class("swordsman"):
		ids.append(String(sd.id))
	check(ids == ["swordsman_lotus_cut", "swordsman_koi_leap", "swordsman_rally_cry"], "swordsman Q/E/F from class data: Lotus Cut, Koi Leap, Rally Cry")
	ids.clear()
	for sd in SkillDB.for_class("wizard"):
		ids.append(String(sd.id))
	check(ids == ["wizard_ember_charm", "wizard_rain_bell", "wizard_paper_fan_gust"], "wizard Q/E/F from class data: Ember Charm, Rain Bell, Paper Fan Gust")
	var ember := SkillDB.get_skill(&"ember_orb")
	check(ember.cooldown > 0.0 and ember.battle_move() != null and ember.battle_move().range_cells >= 2, "a skill has a field cooldown and a battle move")
	# popple save round-trip
	var fx := Popple.create(db.get_species(&"foxkit"), 7)
	fx.bond = 42.5
	fx.hp = 9
	var back := Popple.from_dict(fx.to_dict(), db)
	check(back.species.id == &"foxkit" and back.level == 7 and is_equal_approx(back.bond, 42.5) and back.hp == 9, "Popple round-trips through a dict")
	# dojo roster scales with the party
	check(BattleRules.rival_count(1) == 1 and BattleRules.rival_count(2) == 1 and BattleRules.rival_count(4) == 2 and BattleRules.rival_count(6) == 4, "Kaito's roster scales with the party")


## v0.3: races, classes, Resonance Gear, race Popple bonuses (farm/races-classes, DECISIONS.md).
func _v03_tests(db: SpeciesDB) -> void:
	print("v0.3 races and classes")
	var races := RaceClassDB.races()
	var classes := RaceClassDB.classes()
	check(races.size() == 5 and classes.size() == 22, "5 races and 22 classes (15 v0.3 branches + 7 v0.4b) (%d, %d)" % [races.size(), classes.size()])
	var hun := RaceClassDB.race("hunfolk")
	var sag := RaceClassDB.race("sagiri")
	var ril := RaceClassDB.race("rillkin")
	var iwa := RaceClassDB.race("iwabe")
	var yom := RaceClassDB.race("yomayu")
	check(is_equal_approx(sag.growth_of("spd"), 1.15) and is_equal_approx(iwa.growth_of("def"), 1.2), "stat leans imported (Sagiri SPD 1.15, Iwabe DEF 1.2)")
	check(ril.affinity("tinker") == "strong" and ril.affinity("swordsman") == "normal" and ril.affinity("wizard") == "", "affinities imported (Rillkin: Tinker strong, Swordsman normal, no Wizard)")
	check(yom.popple_headline.begins_with("Lightbearers") and not yom.popple_bond.is_empty(), "Popple affinity text imported")
	var all_skills := true
	for cd in classes:
		all_skills = all_skills and cd.skill_ids.size() == 3 and cd.starter_set_name != "" and cd.base_stats != null
		for id in cd.skill_ids:
			var sd := SkillDB.get_skill(id)
			all_skills = all_skills and sd != null and (sd.hero_class == String(cd.id) or sd.hero_class == cd.path) and sd.cooldown > 0.0
	check(all_skills, "every class has 3 skills (Q/E/F), a starter set and a stat line")
	check(RaceClassDB.cls("reedlancer").grid_move == 4 and RaceClassDB.cls("reedlancer").grid_jump == 4, "grid Move/Jump parsed from the doc (Reedlancer 4/4)")
	# race locks
	check(not ClassRules.can_take(ril, "wizard") and not ClassRules.can_take(sag, "swordsman") and ClassRules.can_take(sag, "archer"), "non-human races are locked to their list")
	var any := true
	for cd in classes:
		any = any and ClassRules.can_take(hun, String(cd.id))
	check(any and ClassRules.valid_classes(hun).size() == 22, "the story boy and girl (Hunfolk) can take ANY class")
	check(ClassRules.valid_classes(iwa, V03_CLASSES) == ["brawler", "banner_knight", "spring_monk", "tender", "saddle_knight"], "valid list: strong first, then normal (Iwabe, v0.3 classes)")
	# output
	check(is_equal_approx(ClassRules.output(ril, "tinker"), 1.10), "strong affinity: +10% output (Rillkin Tinker 1.10)")
	check(is_equal_approx(ClassRules.output(ril, "swordsman"), 1.0), "normal affinity: no bonus (Rillkin Swordsman 1.00)")
	check(ClassRules.output(ril, "wizard") == 0.0, "locked class: no output")
	check(is_equal_approx(ClassRules.output(hun, "archer"), 0.90), "Hunfolk off their list: lower base (0.90)")
	check(ClassRules.output(hun, "swordsman") < ClassRules.output(ril, "tinker"), "an aligned race out-performs a fresh Hunfolk hero")
	check(is_equal_approx(ClassRules.catchup_bonus(ril, 3, 100.0), 0.0), "catch-up is for the boy and girl only")
	var half := ClassRules.output(hun, "archer", 1, 30.0)
	check(half > 0.90 and half < 1.10, "catch-up grows with Resonance stage and bond (%.3f)" % half)
	check(ClassRules.output(hun, "archer", 2, 50.0) > half, "more stage and bond, more output")
	check(is_equal_approx(ClassRules.output(hun, "archer", 3, 75.0), ClassRules.output(sag, "archer")), "well-geared (stage 3), well-bonded (75) human matches an aligned race")
	check(is_equal_approx(ClassRules.output(hun, "swordsman", 3, 100.0), ClassRules.STRONG_OUTPUT), "catch-up never goes above the aligned output")
	# growth
	var tk := RaceClassDB.cls("tinker")
	check(is_equal_approx(ClassRules.growth_mult(ril, tk, "grd"), 0.95 * ClassRules.STRONG_GROWTH), "strong: +5% growth on main stats (Rillkin Tinker GRD 0.95 x 1.05)")
	check(is_equal_approx(ClassRules.growth_mult(ril, tk, "spd"), 1.15), "non-main stats get the race lean only")
	var s_ril := ClassRules.hero_stats(ril, tk, 20)
	var s_hun := ClassRules.hero_stats(hun, tk, 20)
	check(s_ril.spd > s_hun.spd and s_ril.hp < s_hun.hp, "race lean shows in hero stats (Rillkin faster, frailer)")
	# Resonance Gear
	var g := GearSet.starter(RaceClassDB.cls("swordsman"))
	check(g.display_name == "Reedmouth Guard" and g.rarity_name() == "Common" and g.active_stage() == 0, "starter set: Reedmouth Guard, Common, stage 0")
	check(g.add(Elements.Type.NEUTRAL, 50.0) == 0 and g.progress.is_empty(), "Neutral never resonates")
	var up := 0
	for i in 39:
		up = maxi(up, g.add(Elements.Type.WATER, 1.0))
	check(up == 0 and g.stage(Elements.Type.WATER) == 0, "39 Resonance: still stage 0")
	check(g.add(Elements.Type.WATER, 1.0) == 1 and g.active_element() == Elements.Type.WATER, "40: stage 1 (water is auto-attuned)")
	g.add(Elements.Type.WATER, 110.0)
	check(g.stage(Elements.Type.WATER) == 2, "150: stage 2")
	check(g.add(Elements.Type.WATER, 250.0) == 3, "400: stage 3")
	g.add(Elements.Type.FIRE, 50.0)
	g.attune(Elements.Type.FIRE)
	check(g.active_stage() == 1 and is_equal_approx(g.amount(Elements.Type.WATER), 400.0), "re-attune is free; water progress is kept")
	g.attune(Elements.Type.WATER)
	check(g.active_stage() == 3, "attune back: resumes where it was")
	check(is_equal_approx(g.skill_power_mult(Elements.Type.WATER), 1.05) and is_equal_approx(g.skill_power_mult(Elements.Type.FIRE), 1.0), "stage 1 passive: +5% skill power of that element")
	check(is_equal_approx(g.bond_mult(Elements.Type.WATER), 1.10) and is_equal_approx(g.compat_mult(Elements.Type.WATER), 1.10), "stage 2 / 3 passives: +10% bond, +10% compatibility")
	var rare := GearSet.starter(RaceClassDB.cls("swordsman"), 2)
	rare.add(Elements.Type.FIRE, 10.0)
	check(is_equal_approx(rare.amount(Elements.Type.FIRE), 11.0), "rarity adds a small gain bonus (Rare x1.10)")
	var back := GearSet.from_dict(g.to_dict())
	check(is_equal_approx(back.amount(Elements.Type.WATER), 400.0) and back.attuned == Elements.Type.WATER and back.display_name == g.display_name, "gear round-trips through a dict")
	# feeding old gear into new
	var nw := GearSet.starter(RaceClassDB.cls("swordsman"), 1)
	var gained := nw.feed_from(g)
	check(is_equal_approx(nw.amount(Elements.Type.WATER), GearSet.THRESHOLDS[1]), "feeding a stage 3 set: capped at stage 1 complete")
	check(nw.stage(Elements.Type.WATER) == 1 and nw.stage(Elements.Type.WATER) < g.stage(Elements.Type.WATER), "the new set still needs use time to grow")
	check(is_equal_approx(float(gained[Elements.Type.FIRE]), 0.5 * GearSet.stage_units(50.0) * GearSet.THRESHOLDS[1]), "feeding transfers a fraction (1 tier per 2 stages, prorated)")
	check(is_equal_approx(GearSet.feed_amount(0.0, 0.0), 0.0) and is_equal_approx(GearSet.feed_amount(150.0, 0.0), 40.0) and is_equal_approx(GearSet.feed_amount(40.0, 0.0), 20.0), "feed: stage 1 -> half a tier, stage 2 -> one tier")
	# Popple affinity hooks
	var frog := Popple.create(db.get_species(&"froggle"), 5)
	var dip := Popple.create(db.get_species(&"dipdot"), 5)
	var kin := Popple.create(db.get_species(&"kindlit"), 5)
	check(is_equal_approx(PoppleAffinity.bond_mult(ril, frog.species), 1.25) and is_equal_approx(PoppleAffinity.bond_mult(ril, kin.species), 1.0), "Rillkin: Water Popples bond 25% faster")
	check(is_equal_approx(PoppleAffinity.bond_mult(sag, dip.species), 1.2), "Sagiri: bird lines (Dipdot) bond 20% faster")
	check(is_equal_approx(PoppleAffinity.bond_mult(iwa, db.get_species(&"pandle")), 1.2), "Iwabe: Plant Popples bond 20% faster")
	kin.bond = 50.0
	var drift_h := 50.0 - PoppleAffinity.tick_bond(hun, kin, false, 10.0)
	var drift_s := 50.0 - PoppleAffinity.tick_bond(sag, kin, false, 10.0)
	check(drift_h > 0.0 and is_equal_approx(drift_h * 2.0, drift_s), "Hunfolk: a benched Popple's Essence drops 50% slower")
	kin.bond = 10.0
	var g_y := PoppleAffinity.tick_bond(yom, kin, true, 10.0) - 10.0
	var g_s := PoppleAffinity.tick_bond(sag, kin, true, 10.0) - 10.0
	check(is_equal_approx(g_y, g_s * 2.0), "Yomayu: a low-bond Popple rekindles 2x")
	frog.bond = 20.5
	check(PoppleAffinity.tick_bond(ril, frog, false, 100.0) >= 20.0 and PoppleAffinity.tick_bond(sag, frog, false, 100.0) < 20.0, "Rillkin: Water Popples never drop below 20 in the party")
	var gw := GearSet.starter(RaceClassDB.cls("swordsman"))
	gw.add(Elements.Type.WATER, 150.0)
	check(is_equal_approx(PoppleAffinity.bond_mult(ril, frog.species, gw), 1.25 * 1.10), "gear stage 2 stacks with the race bond bonus")
	check(is_equal_approx(PoppleAffinity.knowledge_mult(sag), 1.5) and is_equal_approx(PoppleAffinity.knowledge_mult(hun), 1.0) and is_equal_approx(PoppleAffinity.knowledge_mult(hun, "ink_sage"), 1.25), "knowledge: Sagiri watching 1.5x, Ink Sage +25%")
	var kn := Contract.Knowledge.new()
	check(kn.see("ripplet", 1, 1.5) == 15, "knowledge gain uses the multiplier (see 10 x 1.5)")
	var ripplet := db.get_species(&"ripplet")
	var tufflet := db.get_species(&"tufflet")
	check(is_equal_approx(PoppleAffinity.compat_mult(ril, ripplet), 1.1) and is_equal_approx(PoppleAffinity.compat_mult(sag, tufflet), 1.15) \
		and is_equal_approx(PoppleAffinity.compat_mult(hun, ripplet), 1.0), "compatibility: Rillkin river/canal +10%, Sagiri marsh +15%")
	check(is_equal_approx(PoppleAffinity.compat_mult(yom, db.get_species(&"koiloo"), null, true), 1.2 * 1.2), "Yomayu: Light Popples +20% and night +20%")
	check(is_equal_approx(PoppleAffinity.compat_mult(hun, ripplet, null, false, true), 1.25), "Hunfolk: 1.25x in a town with your Harvest")
	var c1: Dictionary = Contract.check("Ripplet", 50, 0.2, 50)
	var c2: Dictionary = Contract.check("Ripplet", 50, 0.2, 50, "Suiren", 1.1)
	check(int(c2["compat"]) == int(round(int(c1["compat"]) * 1.1)) and Contract.check("x", 100, 0.4, 50, "Suiren", 1.5)["compat"] == 100, "contract applies the bonus, capped at 100")
	check(PoppleAffinity.harvest_slots(hun) == PoppleAffinity.HARVEST_SLOTS + 1 and PoppleAffinity.harvest_slots(sag) == PoppleAffinity.HARVEST_SLOTS, "Hunfolk: +1 Harvest worker slot")
	check(is_equal_approx(PoppleAffinity.resonance_rate(sag, Elements.Type.WIND), 1.25) and is_equal_approx(PoppleAffinity.resonance_rate(sag, Elements.Type.FIRE), 1.0) \
		and is_equal_approx(PoppleAffinity.resonance_rate(hun, Elements.Type.FIRE, Elements.Type.FIRE), 1.25), "race fast elements resonate x1.25 (Hunfolk: first contract's element)")
	# hero visual seam
	var sv := HeroVisual.resolve("boy", "rillkin", "tinker")
	# v0.6.1 races: a baked race sheet (race == asked, no tint) or the v0.6 fallback (shared sheet + tint)
	check(sv != null and sv.sheets.size() >= 1 and ((sv.race == "rillkin" and sv.traits_baked and sv.tint_strength == 0.0) or (String(sv.id) == "v5_boy" and sv.tint_strength > 0.0)), "HeroVisual: a non-Hunfolk hero gets its race sheet, or the placeholder tint")
	check(HeroVisual.resolve("girl", "hunfolk", "wizard").tint_strength == 0.0, "HeroVisual: Hunfolk uses the drawn sheet as is")
	# v5 art at the 960x540 base
	var v5 := HeroVisual.resolve("boy", "hunfolk", "swordsman", "v5")
	check(v5 != null and v5.sheets.size() == 2 and is_equal_approx(v5.pixel_scale, 0.5) and v5.height_px == 44, "v5 boy: movement + action sheets, native pixels (scale 0.5), 44 world units tall")
	var ld := SheetLoader.load_sheets(Array(v5.sheets))
	var sf: SpriteFrames = ld["frames"]
	check(sf.has_animation(&"idle_s") and sf.has_animation(&"slash2_ne") and sf.has_animation(&"rising_n") and sf.has_animation(&"roll_e"), "v5 boy sheets merge idle/walk/run with roll/hurt/slash1/slash2/rising")
	check(int(ld["events"]["slash1_e"]["hit_frame"]) == 2 and int(ld["events"]["rising_s"]["hit_frame"]) == 3 and Array(ld["events"]["roll_s"]["iframes"]).map(func(x: Variant) -> int: return int(x)) == [1, 2, 3, 4], "v5 gameplay hints: slash hit frame 2, rising 3, roll i-frames 1-4")
	var gl := SheetLoader.load_sheets(Array(HeroVisual.resolve("girl", "hunfolk", "wizard", "v5").sheets))
	check(int(gl["events"]["throw_e"]["release_frame"]) == 2 and (gl["frames"] as SpriteFrames).has_animation(&"cast_s"), "v5 girl: throw releases on frame 2, cast present")
	var iw := HeroVisual.resolve("boy", "iwabe", "", "v5")
	check((iw.race == "iwabe" and iw.tint_strength == 0.0) or (String(iw.id) == "v5_boy" and iw.tint_strength > 0.0), "v5: non-Hunfolk races use their own sheet (v0.6.1 / v0.6.3), or reuse the Hunfolk sheet with their tint")
	_v063_race_sprite_tests()


## v0.6.3 race sprites: every race resolves to its final art set for its locked classes (and old branch classes map
## to the race's set); Hunfolk resolves exactly as before.
func _v063_race_sprite_tests() -> void:
	var want := {"sagiri": {"sword_master_sword": "sword", "sword_master_spear": "spear", "sword_master_bow": "bow", "archer": "bow",
		"wizard": "sword", "": "sword"}, "rillkin": {"beast_tamer": "knife", "tinker": "knife", "tender": "knife", "": "knife"},
		"iwabe": {"light_bearer": "staff", "brawler": "staff", "archer": "staff"}, "yomayu": {"light_bearer": "staff", "tender": "staff"}}
	var bad: Array = []
	for hero in ["boy", "girl"]:
		for race in want:
			for cls in want[race]:
				for tier in [0, 3]:
					var sv := HeroVisual.resolve(hero, race, cls, "v5", tier)
					var id := "v5_%s_%s_w_%s" % [hero, race, want[race][cls]]
					if sv == null or String(sv.id) != id or not sv.art_final or not sv.palette_from.is_empty() or sv.tint_strength != 0.0 or not sv.traits_baked:
						bad.append("%s/%s/%s/t%d -> %s" % [hero, race, cls, tier, String(sv.id) if sv else "null"])
	check(bad.is_empty(), "v0.6.3: each race resolves to its v063 set for its locked and old classes, as is (no swap, tint or tier) %s" % [bad])
	var sg := HeroVisual.resolve("boy", "sagiri", "sword_master_sword")
	var ld := SheetLoader.load_sheets(Array(sg.sheets))
	var sf: SpriteFrames = ld["frames"]
	check(sg.sheets.size() == 2 and is_equal_approx(sg.pixel_scale, 0.5) and sg.height_px > 44 and sf.has_animation(&"ready_e") and sf.has_animation(&"rising_n")
		and sf.has_animation(&"roll_s") and not sf.has_animation(&"cast_s") and is_equal_approx((ld["anchor"] as Vector2).y, 158.0), "v0.6.3: Sagiri sword = its own two sheets at native pixels, feet on one anchor, no v5 rows mixed in")
	check(Array(sg.anim("orb")).has("rising") and Array(sg.anim("cast")).back() == "idle" and HeroVisual.body_scale(sg) > 1.5
		and is_equal_approx(HeroVisual.body_scale(HeroVisual.resolve("boy", "hunfolk", "sword_master_sword")), 1.0), "v0.6.3: anim names end on ready / idle; body scale > 1 for Sagiri, 1 for Hunfolk")
	var hun := HeroVisual.resolve("girl", "hunfolk", "sword_master_bow", "v5", 2)
	check(HeroVisual.race_art("girl", "hunfolk", "sword_master_bow") == null and String(hun.id) == "v5_girl_w_bow" and not hun.art_final
		and String(HeroVisual.resolve("boy", "hunfolk", "").id) == "v5_boy" and String(HeroVisual.resolve("boy", "hunfolk", "tinker").id) == "v5_boy", "v0.6.3: Hunfolk resolve unchanged (weapon sets, plain v5)")
	check(WeaponSets.race_weapon("hunfolk", "sword_master_bow") == "" and WeaponSets.race_weapon("sagiri", "tinker") == "sword"
		and WeaponSets.race_weapon("sagiri", "sword_master_spear") == "spear", "v0.6.3: race_weapon maps a class to the race's set")


func _v04_tests(db: SpeciesDB) -> void:
	print("v0.4 tests")
	# skill evolution: I -> II -> III by uses + hero level, confirmed by the player
	var sp := SkillProgress.new()
	var id := &"swordsman_lotus_cut"
	var r2 := SkillProgress.requirement(2)
	var r3 := SkillProgress.requirement(3)
	check(SkillProgress.max_stage() == 3 and SkillProgress.roman(1) == "I" and SkillProgress.roman(3) == "III", "three stages I / II / III")
	check(sp.get_stage(id) == 1 and not sp.can_evolve(id, 99), "a new skill is stage I and not ready")
	for i in int(r2["uses"]) - 1:
		sp.add_use(id, 5)
	check(not sp.can_evolve(id, 99), "one use short of stage II: not ready")
	var became := sp.add_use(id, int(r2["level"]))
	check(became and sp.can_evolve(id, int(r2["level"])), "the %dth use at Lv %d makes stage II ready" % [int(r2["uses"]), int(r2["level"])])
	check(not sp.can_evolve(id, int(r2["level"]) - 1), "stage II also needs hero Lv %d" % int(r2["level"]))
	check(sp.evolve(id, int(r2["level"])) and sp.get_stage(id) == 2, "evolve -> stage II")
	check(is_equal_approx(sp.power_mult(id), float(r2["power"])) and is_equal_approx(sp.cooldown_mult(id), float(r2["cooldown"])), "stage II: x%.2f power, x%.2f cooldown" % [float(r2["power"]), float(r2["cooldown"])])
	check(not sp.evolve(id, 99), "stage III needs more uses")
	sp.add_use(id, 50, int(r3["uses"]))
	check(not sp.can_evolve(id, int(r3["level"]) - 1) and sp.evolve(id, int(r3["level"])) and sp.get_stage(id) == 3, "stage III at %d uses + Lv %d" % [int(r3["uses"]), int(r3["level"])])
	check(sp.next_req(id).is_empty() and not sp.can_evolve(id, 99) and is_equal_approx(sp.use_progress(id), 1.0), "stage III is the top")
	var sp2 := SkillProgress.from_dict(sp.to_dict())
	check(sp2.get_stage(id) == 3 and sp2.get_uses(id) == sp.get_uses(id), "skill progress saves and loads")
	# learning: class skills from the start, two more by level
	var base := SkillDB.default_loadout("swordsman")
	check(SkillProgress.learned("swordsman", 5) == base, "Lv 5 Swordsman knows its three class skills")
	check(SkillProgress.board("swordsman").size() == 6 and SkillProgress.learned("swordsman", 9).size() == 5 and SkillProgress.learned("swordsman", 60).size() == 6, "the board has 5 skills by Lv 9, plus Covenant Bloom at Lv 60 (v0.4b)")
	check(_ids(SkillProgress.newly_learned("swordsman", 5, 6)) == ["rising_cut"], "Lv 6 teaches Rising Cut")
	var all_ok := true
	check(RaceClassDB.classes().all(func(c: ClassData) -> bool: return SkillProgress.board(String(c.id)).size() == 6 and SkillProgress.learned(String(c.id), 9).size() == 5), "every class has 5 skills by Lv 9 and 6 on its board (v0.4b)")
	for cls in (SkillProgress.data()["learn"] as Dictionary).keys():
		for s in SkillProgress.board(cls):
			all_ok = all_ok and SkillDB.get_skill(s) != null
	check(all_ok, "every board skill of every class exists in data/skills")
	# loadouts: two saved sets, swap out of combat only
	var lo := Loadouts.make(base)
	check(lo.sets.size() == 2 and lo.current() == base, "two loadouts, both start as the class skills")
	lo.equip(1, 0, &"rising_cut")
	check(lo.get_set(1)[0] == &"rising_cut" and lo.current() == base, "editing set 2 leaves set 1 alone")
	lo.equip(1, 2, &"rising_cut")
	check(lo.get_set(1)[2] == &"rising_cut" and lo.get_set(1)[0] == base[2], "equipping a skill already in the set swaps the two slots")
	check(not lo.swap(true) and lo.active == 0, "no loadout swap in combat")
	check(lo.swap(false) and lo.active == 1 and lo.current()[2] == &"rising_cut", "swap out of combat")
	var lo2 := Loadouts.from_dict(lo.to_dict(), SkillProgress.learned("swordsman", 6))
	check(lo2.active == 1 and lo2.current() == lo.current(), "loadouts save and load")
	var lo3 := Loadouts.from_dict(lo.to_dict(), SkillProgress.learned("swordsman", 5))
	check(not lo3.get_set(1).has(&"rising_cut") and lo3.get_set(1).size() == 3, "an unknown skill is dropped and the set refilled")
	# hero level cap 70: smooth to 60, steep after
	check(CombatTuning.hero_cap() == 70, "hero level cap 70")
	check(CombatTuning.hero_xp_to_next(10) == Stats.xp_to_next(10) and CombatTuning.hero_xp_to_next(59) == Stats.xp_to_next(59), "below 60 the curve is the smooth combat.md curve")
	var smooth := true
	for l in range(10, 60):
		smooth = smooth and CombatTuning.hero_xp_to_next(l) > CombatTuning.hero_xp_to_next(l - 1) and float(CombatTuning.hero_xp_to_next(l)) / CombatTuning.hero_xp_to_next(l - 1) < 1.3
	check(smooth, "levels 10-59: each step grows by less than 30% (smooth)")
	var steep := CombatTuning.hero_xp_to_next(60) > 1.3 * CombatTuning.hero_xp_to_next(59) and CombatTuning.hero_xp_to_next(69) > 10 * Stats.xp_to_next(69)
	check(steep, "60-70 is very steep (Lv 69->70 needs %d XP, %.0fx the smooth curve)" % [CombatTuning.hero_xp_to_next(69), float(CombatTuning.hero_xp_to_next(69)) / Stats.xp_to_next(69)])
	var big := CombatTuning.add_hero_xp(68, 0, 100000000)
	check(big["level"] == 70 and big["xp"] == 0, "XP stops at the cap")
	check(CombatTuning.add_hero_xp(5, 0, 400)["level"] == 7, "the hero curve below 60 matches v0.3 (Lv 5 + 400 XP = Lv 7)")
	# milestone gates
	check(not CombatTuning.milestone_unlocked("awakening", 59) and CombatTuning.milestone_unlocked("awakening", 60) and CombatTuning.milestone_unlocked("final_form", 60), "Awakening and Final Form unlock at 60")
	check(not CombatTuning.milestone_unlocked("succession", 64) and CombatTuning.milestone_unlocked("succession", 65), "Succession unlocks at 65")
	check(CombatTuning.milestones_between(59, 61).size() == 2 and CombatTuning.milestones_between(60, 70).size() == 1, "level-ups report the milestones they cross")
	var cd := RaceClassDB.cls("swordsman").duplicate() as ClassData
	check(cd.awakening_skills.is_empty() and cd.succession_skills.is_empty(), "class tier hooks start empty")
	cd.awakening_skills.assign([&"rising_cut"])
	cd.succession_skills.assign([&"crescent_arc"])
	check(CombatTuning.tier_skills(cd, "awakening", 59).is_empty() and _ids(CombatTuning.tier_skills(cd, "awakening", 60)) == ["rising_cut"], "awakening skills gate at 60")
	check(CombatTuning.tier_skills(cd, "succession", 64).is_empty() and _ids(CombatTuning.tier_skills(cd, "succession", 65)) == ["crescent_arc"], "succession skills gate at 65")
	# combos
	var cb := Combo.new()
	check(cb.feed("dodge", 0.0).is_empty() and String(cb.feed("attack", 0.2).get("id", "")) == "dash_strike", "dodge then attack = Dash Strike")
	cb.clear()
	cb.feed("dodge", 0.0)
	check(cb.feed("attack", 1.0).is_empty(), "too slow after the dodge: a plain attack")
	cb.clear()
	cb.feed("attack", 0.0)
	cb.feed("attack", 0.4)
	cb.feed("attack", 0.8)
	var fin := cb.feed("skill", 1.2)
	check(String(fin.get("id", "")) == "finisher" and float(fin["power"]) > 1.0, "attack x3 then a skill = Finisher (x%.1f)" % float(fin.get("power", 0)))
	cb.clear()
	cb.feed("attack", 0.0)
	cb.feed("attack", 0.4)
	check(cb.feed("skill", 0.8).is_empty(), "only two swings: no finisher")
	cb.clear()
	cb.feed("dodge", 0.0)
	var ev := cb.feed("skill", 0.2)
	check(String(ev.get("id", "")) == "evasive_cast" and float(ev["buff"]) > 1.0 and float(ev["buff_time"]) > 0.0, "skill right after a dodge = Evasive Cast damage buff")
	check(is_zero_approx(Combo.charge_power(0.2)) and Combo.charge_power(0.5) >= 1.5 and Combo.charge_power(5.0) > Combo.charge_power(0.5), "hold attack: charged strike grows to full charge")
	check(Combo.buffered(1.0, 1.2) and not Combo.buffered(1.0, 1.5), "inputs are buffered for %.2f s" % Combo.buffer_window())
	var tk := Combo.Tokens.new(2)
	check(tk.request(1) and tk.request(2) and not tk.request(3), "crowd tokens: only 2 attackers at once")
	tk.release(1)
	check(tk.request(3) and tk.count() == 2, "a released token goes to the next attacker")
	check(CombatTuning.hit_stop("heavy") > CombatTuning.hit_stop("light") and CombatTuning.shake("crit") > 0.0, "hit-stop and shake are tuned in json")
	# mounts
	check(is_equal_approx(MountRules.speed_mult("akarima"), 1.8) and is_equal_approx(MountRules.speed("akarima"), 135.0), "Akarima rides at 1.8x walk (135)")
	check(is_equal_approx(MountRules.speed_mult("whalesy"), 1.5) and MountRules.terrain_ok("whalesy", "water") and not MountRules.terrain_ok("whalesy", "land"), "Whalesy swims at 1.5x walk, water only")
	check(MountRules.terrain_ok("akarima", "land") and not MountRules.terrain_ok("akarima", "water"), "Akarima: land only")
	check(is_equal_approx(MountRules.speed_mult("kazetsuru"), 1.2) and is_equal_approx(MountRules.speed_mult("kazetsuru", true), 1.6) and MountRules.terrain_ok("kazetsuru", "water", true) and not MountRules.terrain_ok("kazetsuru", "water"), "Kazetsuru walks 1.2x, glides 1.6x over water")
	var own := ["akarima", "whalesy", "kazetsuru"]
	check(MountRules.pick({"owned": own}) == "akarima" and MountRules.pick({"owned": own, "water": true}) == "whalesy" and MountRules.pick({"owned": own, "launch": true, "water": true}) == "kazetsuru", "M picks by spot: launch -> Kazetsuru, water -> Whalesy, else Akarima")
	check(MountRules.pick({"owned": ["akarima"], "water": true}) == "akarima" and MountRules.pick({"owned": []}) == "", "M only summons mounts you own")
	var wh := MountRules.wheel({"owned": own, "water": false})
	check(wh.size() == 3 and not wh[1]["ok"] and wh[0]["ok"], "the mount wheel lists owned mounts and greys out Whalesy away from water")
	check(not MountRules.can_attack(true) and MountRules.can_attack(false), "no attacks while mounted")
	var st := MountRules.Stamina.for_mount("kazetsuru")
	check(is_equal_approx(st.value, 100.0) and st.takeoff() and is_equal_approx(st.value, 80.0), "stamina 100, takeoff costs 20")
	st.tick(1.0, true)
	check(is_equal_approx(st.value, 66.0), "gliding costs 14 / s")
	var dry := false
	for i in 10:
		dry = st.tick(1.0, true) or dry
	check(dry and is_zero_approx(st.value), "the bar runs dry while gliding (the crane must land)")
	st.tick(1.0, false)
	check(is_equal_approx(st.value, 35.0), "refills 35 / s on the ground")
	check(is_equal_approx(st.full_glide_time(), 80.0 / 14.0), "a full bar is %.1f s of glide" % st.full_glide_time())
	check(db.has(&"akarima") and db.has(&"whalesy") and db.get_species(&"whalesy").elements[0] == Elements.Type.WATER, "Akarima and Whalesy species exist")
	# v6 Popple sheets: native 960x540 pixels, drawn at node scale 0.5
	var fk := SheetLoader.load_sheet(db.get_species(&"foxkit").sprite_sheet)
	check(db.get_species(&"foxkit").sprite_sheet.contains("/v6/") and fk["cell"] == Vector2(64, 64) and fk["anchor"] == Vector2(32, 60), "Fox Kit uses the v6 64x64 sheet, anchor 32,60")
	check(is_equal_approx(SheetLoader.sheet_scale(fk["meta"]), 0.5) and (fk["frames"] as SpriteFrames).has_animation(&"attack_n"), "v6 sheets draw at native pixels (0.5) with idle/move/attack x s/e/n")
	var ride := SheetLoader.load_sheet("res://assets/sprites/v6/akarima-ride-boy.png")
	check((ride["meta"] as Dictionary).has("rider_anchor") and ride["anchor"] == Vector2(88, 123), "ridden sheets share the mount anchor and carry rider_anchor")


func _v04b_tests(db: SpeciesDB) -> void:
	print("v0.4b class paths, Covenant Bloom, AI tiers, Tower Dojo")
	var hun := RaceClassDB.race("hunfolk")
	var ril := RaceClassDB.race("rillkin")
	var iwa := RaceClassDB.race("iwabe")
	var sag := RaceClassDB.race("sagiri")
	# three starting paths, open to every race
	check(RaceClassDB.PATH_ORDER == ["sword_master", "light_bearer", "beast_tamer"], "three starting paths: Sword Master, Light Bearer, Beast Tamer")
	# v0.6.3 race x class lock (Jerome, Dec 7): Hunfolk all three; Sagiri Sword Master; Rillkin Beast Tamer
	# (+ Mechanic, in design); Iwabe and Yomayu Light Bearer.
	var want := {"hunfolk": ["sword_master", "light_bearer", "beast_tamer"], "sagiri": ["sword_master"], "rillkin": ["beast_tamer"], "iwabe": ["light_bearer"], "yomayu": ["light_bearer"]}
	var open := true
	for r in RaceClassDB.races():
		for p in RaceClassDB.PATH_ORDER:
			open = open and ClassRules.can_take(r, RaceClassDB.PATH_START[p]) == (want[String(r.id)] as Array).has(p)
		for w in RaceClassDB.WEAPONS["sword_master"]:
			open = open and ClassRules.can_take(r, w[1]) == (want[String(r.id)] as Array).has("sword_master")
	check(open and ClassRules.path_open(ril, "mechanic") and not ClassRules.path_open(sag, "mechanic"), "race x class lock: Hunfolk all, Sagiri Sword Master, Rillkin Beast Tamer (+ Mechanic), Iwabe and Yomayu Light Bearer")
	check(RaceClassDB.WEAPONS["sword_master"].map(func(w: Array) -> String: return w[0]) == ["sword", "spear", "bow"], "Sword Master picks a main weapon: sword, spear or bow")
	check(RaceClassDB.cls("sword_master_spear").skill_ids.has(&"sm_javelin_toss") and RaceClassDB.cls("sword_master_sword").skill_ids.has(&"sm_javelin_toss"), "sword and spear carry the javelin attachment")
	check(RaceClassDB.class_name_of("sword_master_bow") == "Sword Master (Bow)" and RaceClassDB.class_name_of("light_bearer") == "Light Bearer", "class names: Sword Master (Bow), Light Bearer")
	# every v0.3 class is a branch under a path
	var branched := true
	for id in V03_CLASSES:
		var cd := RaceClassDB.cls(id)
		branched = branched and cd.path in RaceClassDB.PATH_ORDER and (cd.tier == "branch" or cd.tier == "advanced")
	check(branched, "all 15 v0.3 classes sit under a path as branches")
	check(RaceClassDB.path_of("swordsman") == "sword_master" and RaceClassDB.path_of("wizard") == "light_bearer" and RaceClassDB.path_of("tender") == "beast_tamer", "Swordsman > Sword Master, Wizard > Light Bearer, Tender > Beast Tamer")
	check(RaceClassDB.cls("blade_master").path == "sword_master" and RaceClassDB.cls("blade_master").from_classes.has("sword_master_sword") and RaceClassDB.cls("blade_master").from_classes.has("sword_master_spear"), "Blade Master: the Sword Master's sword / javelin route")
	check(RaceClassDB.cls("lumen_lancer").path == "light_bearer" and RaceClassDB.cls("lumen_lancer").skill_ids.has(&"ll_twin_lumen_spears"), "Lumen Lancer: Light Bearer's twin light spears branch")
	# path affinity from the race's strong classes
	check(ClassRules.path_affinity(ril, "sword_master") == "strong" and ClassRules.path_affinity(iwa, "beast_tamer") == "normal" and ClassRules.path_affinity(ril, "light_bearer") == "flex", "path affinity: Rillkin strong on Sword Master, Iwabe normal on Beast Tamer, Rillkin flex on Light Bearer")
	check(is_equal_approx(ClassRules.output(sag, "sword_master_sword"), 1.10) and ClassRules.output(ril, "light_bearer") == 0.0, "path output: strong 1.10, a locked path 0")
	check(is_equal_approx(ClassRules.output(hun, "beast_tamer"), 1.0) and is_equal_approx(ClassRules.output(sag, "sword_master_bow"), 1.10), "Hunfolk on their path 1.00; Sagiri (strong Archer) on Sword Master 1.10")
	check(ClassRules.valid_classes(iwa).has("light_bearer") and not ClassRules.can_take(iwa, "wizard"), "a locked race can take any path but still not a locked branch")
	# Beast Tamer stacks
	var ts := TamerStacks.new()
	check(is_equal_approx(ts.mult(), 1.0), "no stacks, no bonus")
	for i in 7:
		ts.add()
	check(ts.stacks == TamerStacks.MAX and is_equal_approx(ts.mult(), 1.4), "Bond Stack caps at 5 (+40%)")
	ts.tick(11.0)
	check(ts.stacks == 5, "stacks hold while fresh")
	ts.add()
	ts.tick(11.9)
	check(ts.stacks == 5, "a new cast refreshes every stack")
	ts.tick(0.2)
	check(ts.stacks == 0, "all stacks fade together 12 s after the last cast")
	check(SkillDB.get_skill(&"bt_bond_stack").effect == "stack" and SkillDB.get_skill(&"bt_bond_stack").kind == "command", "Bond Stack is a Popple command")
	# Covenant Bloom at 60
	var cb := SkillDB.get_skill(&"covenant_bloom")
	check(cb != null and cb.kind == "covenant_bloom" and cb.range_px >= 300.0, "Covenant Bloom exists and reaches the whole screen")
	check(SkillProgress.learn_level("light_bearer", &"covenant_bloom") == 60 and not SkillProgress.learned("light_bearer", 59).has(&"covenant_bloom") and SkillProgress.learned("light_bearer", 60).has(&"covenant_bloom"), "Covenant Bloom is learned at Lv 60")
	check(CombatTuning.milestone_unlocked("final_form", 60) and not CombatTuning.milestone_unlocked("final_form", 59), "the Final Form milestone opens at 60")
	# AI tiers
	check(int(CombatTuning.ai_tier(5).get("tier", 0)) == 1 and int(CombatTuning.ai_tier(59).get("tier", 0)) == 1 and int(CombatTuning.ai_tier(60).get("tier", 0)) == 2, "enemy AI tier 2 from hero Lv 60")
	check(int(CombatTuning.ai_tier(60)["tokens"]) > int(CombatTuning.ai_tier(1)["tokens"]) and float(CombatTuning.ai_tier(60)["token_cooldown_mult"]) < 1.0, "tier 2: more attackers at once, attacking more often")
	# Tower Dojo
	check(TowerDojo.floors() == 100 and TowerDojo.is_boss_floor(10) and TowerDojo.is_boss_floor(100) and not TowerDojo.is_boss_floor(15), "100 floors, a boss every 10")
	check(TowerDojo.rank_for_floor(100) == 1 and TowerDojo.rank_for_floor(10) == 10 and TowerDojo.rank_for_floor(1) == 100 and TowerDojo.rank_for_floor(99) == 11, "floor 100 = rank 1, floor 10 = rank 10, floor 1 = rank 100, floor 99 = rank 11")
	var seen := {}
	for f in range(1, 101):
		seen[TowerDojo.rank_for_floor(f)] = true
	check(seen.size() == 100, "every one of the top 100 guards exactly one floor")
	check(not TowerDojo.can_challenge(99, 5) and TowerDojo.can_challenge(100, 5), "challenges open after floor 100")
	check(TowerDojo.battle_mode("action", "turn") == "turn" and TowerDojo.battle_mode("turn", "action") == "action", "the recipient picks action or turn-based")
	var ladder: Array = []
	for i in 100:
		ladder.append({"id": "p%d" % (i + 1)})
	var td := TowerDojo.new(ladder)
	check(td.win_challenge({"id": "me"}, 3, 99) == 0, "no challenge before floor 100")
	check(td.win_challenge({"id": "me"}, 3, 100) == 3 and td.at(4)["id"] == "p3" and td.ladder.size() == 100 and td.rank_of("p100") == 0, "winning slot 3 replaces it; the old holder drops one, the last falls off")
	check(td.win_challenge({"id": "me"}, 1, 100) == 1 and td.rank_of("me") == 1 and td.at(3)["id"] == "p2" and td.ladder.size() == 100, "climbing again closes your old slot")
	check(td.win_challenge({"id": "me"}, 50, 100) == 1, "challenging a lower slot never moves you down")
	# save migration + round trip need the Game autoload: tests/save/test_save.tscn


## v0.6 lane (races, action sets, class paths): the checks live in tests/core/v06_lane_checks.gd.
func _v06_lane_tests(db: SpeciesDB) -> void:
	preload("res://tests/core/v06_lane_checks.gd").run(check, db)


func _ids(a: Array) -> Array:
	return a.map(func(x: Variant) -> String: return String(x))


## v0.5 mobile: layout-mode selection, UI sizes per mode, safe-area insets, the orientation option; review fix:
## a save while mounted keeps the last walkable ground.
func _v05_dream_tests() -> void:
	print("v0.5 Pale Keep")
	var none := PackedStringArray()
	check(DreamKeep.next_visit("save", none, none) == "first_rest", "first save opens the first visit")
	check(DreamKeep.next_visit("dojo", none, none) == "", "a dojo clear before any rest has no Tide visit without the badge")
	check(DreamKeep.next_visit("save", PackedStringArray(["first_rest"]), none) == "first_contract", "next rest shows Dora's first contract")
	check(DreamKeep.next_visit("dojo", PackedStringArray(["first_rest", "first_contract"]), PackedStringArray(["tide"])) == "tide_cleared", "Tide clear opens the Dark Contract visit")
	check(DreamKeep.next_visit("save", PackedStringArray(["first_rest", "first_contract", "tide_cleared"]), PackedStringArray(["tide"])) == "", "nothing new: no dream")
	var ls := DreamKeep.lines("first_rest", "Ren")
	check(ls.size() >= 3 and String(ls[2][1]).contains("Ren"), "{hero} is filled in")
	for v in DreamKeep.visits():
		for t in v.get("trigger", []):
			check(DreamKeep.TRIGGERS.has(t), "visit %s trigger %s is known" % [v.get("id"), t])


# v0.6 story
func _v06_story_tests() -> void:
	print("v0.6 story (Act 1 opening, the Froggle tutorial, the Suiren chain, the Hollows)")
	# v06-story: which story flags pay XP once (Game.award_story_xp)
	check(StoryAct1.pays_xp(StoryAct1.FROGGLE_FLAG) and StoryAct1.pays_xp(StoryAct1.HOLLOWS_FLAG), "story XP: Froggle contract and the Hollows pay")
	check(StoryAct1.pays_xp(StoryScript.arrival_flag("kirimori")) and StoryAct1.pays_xp(StoryScript.dojo_flag("tide", "post")) and StoryAct1.pays_xp(StoryScript.ren_flag("lantern_hall")), "story XP: arrivals, dojo wins and Ren beats pay")
	check(not StoryAct1.pays_xp(StoryAct1.WOKE_FLAG) and not StoryAct1.pays_xp(StoryScript.dojo_flag("tide", "pre")), "story XP: tutorial sub-steps and dojo pre-lines do not")
	var none := PackedStringArray()
	# the light cutscene: short
	var secs := StoryAct1.light_seconds(0.032, 2.4)
	check(secs > 3.0 and secs < 30.0, "the light cutscene plays in under 30 s (%d s)" % int(secs))
	# the chain: froggle > talk > mount > explore > hollows
	var ids: Array = StoryAct1.STEPS.map(func(st: Dictionary) -> String: return String(st["id"]))
	check(ids == ["froggle", "talk", "mount", "explore", "hollows"], "chain order froggle, talk, mount, explore, hollows")
	var f := PackedStringArray()
	check(StoryAct1.current(f) == "froggle" and StoryAct1.in_tutorial(f), "a new run starts in the Froggle tutorial")
	check(StoryAct1.goal_line(f).begins_with("GOAL 1/5"), "goal line 1/5")
	check(not StoryAct1.road_open(f) and not StoryAct1.hollows_ready(f), "the road is closed, no Hollows yet")
	f.append(StoryAct1.FROGGLE_FLAG)
	check(StoryAct1.current(f) == "talk" and not StoryAct1.in_tutorial(f), "after the contract: talk to the Lantern Keeper")
	f.append(StoryAct1.TALKED_FLAG)
	f.append(StoryAct1.MOUNTED_FLAG)
	check(StoryAct1.current(f) == "explore" and StoryAct1.goal_line(f).ends_with("0/3"), "explore shows 0/3")
	f.append(StoryAct1.spot_flag("bridge"))
	f.append(StoryAct1.spot_flag("dojo"))
	check(StoryAct1.spots_seen(f) == 2 and StoryAct1.goal_line(f).ends_with("2/3"), "two lantern marks: 2/3")
	check(not StoryAct1.hollows_ready(f), "no Hollows before the third mark")
	f.append(StoryAct1.spot_flag("house"))
	check(StoryAct1.current(f) == "hollows" and StoryAct1.hollows_ready(f), "three marks: the Hollows appear")
	f.append(StoryAct1.HOLLOWS_FLAG)
	check(StoryAct1.road_open(f) and StoryAct1.goal_line(f) == "" and not StoryAct1.hollows_ready(f), "after the Hollows: road open, no goal line")
	check(StoryAct1.road_open(PackedStringArray([StoryAct1.SCENE2_FLAG])), "v0.5 scene 2 also opens the road")
	# tutorial steps
	check(StoryAct1.tutorial_step(false, false, false, false) == "approach", "tutorial: approach")
	check(StoryAct1.tutorial_step(false, true, false, false) == "weaken", "tutorial: near > weaken")
	check(StoryAct1.tutorial_step(false, true, true, false) == "offer", "tutorial: downed > offer")
	check(StoryAct1.tutorial_step(false, true, true, true) == "confirm", "tutorial: panel open > confirm")
	check(StoryAct1.tutorial_step(true, false, false, false) == "done", "tutorial: contracted > done")
	check(StoryAct1.tutorial_prompt("weaken", true).contains("ATK") and StoryAct1.tutorial_prompt("weaken", false).contains("J"), "tutorial prompts worded for touch and keys")
	# skip
	var sk := StoryAct1.skip_flags()
	check(sk.has(StoryAct1.FROGGLE_FLAG) and sk.has(StoryAct1.CROSSED_FLAG) and StoryAct1.current(sk) == "talk", "skip the tutorial: Froggle done, next the Lantern Keeper")
	# migration (pure)
	var old := StoryAct1.migrate_flags(PackedStringArray(["act1_talked"]), true, true)
	check(old.has(StoryAct1.FROGGLE_FLAG) and StoryAct1.current(old) == "mount", "old save: tutorial done, chain goes on")
	var old2 := StoryAct1.migrate_flags(PackedStringArray(["act1_scene2_open"]), true, true)
	check(old2.has(StoryAct1.HOLLOWS_FLAG) and StoryAct1.current(old2) == "", "old save with scene 2: the whole chain is done")
	check(StoryAct1.migrate_flags(none, false, false).is_empty(), "a v0.6 save is left alone")
	# names
	check(StoryScript.clean_name("  zeke  the   great!!", "boy") == "zeke the g", "names: trimmed, single spaces, 10 chars, no symbols")
	check(StoryScript.clean_name("", "girl") == "Mika" and StoryScript.clean_name("@@@", "boy") == "Sora", "empty name: Sora / Mika")
	check(StoryScript.default_name("boy") == "Sora" and StoryScript.default_name("girl") == "Mika", "default names Sora and Mika")
	# keeper and wake lines name the hero
	var first: Array = StoryAct1.keeper_lines(none, 0, none, "Nova")
	check(first.size() >= 3 and JSON.stringify(first).contains("Nova"), "the Keeper's welcome names the hero")
	var hint: Array = StoryAct1.keeper_lines(PackedStringArray([StoryAct1.TALKED_FLAG, StoryAct1.FROGGLE_FLAG]), 0, none, "Nova")
	check(hint.size() == 1, "after the welcome the Keeper gives one hint line")
	check(StoryAct1.wake_lines("Nova").size() >= 2, "wake lines exist")
	check(StoryAct1.unlock_body() != "", "the road-open card has a body")
	# towns, dojos, journey
	check(TownBeats.pending_arrival("suiren", none, "Nova").is_empty(), "Suiren has no arrival beat (the wake-up is it)")
	check(TownBeats.pending_arrival("kirimori", none, "Nova").size() >= 2, "Kirimori plays its arrival once")
	check(TownBeats.pending_arrival("kirimori", PackedStringArray([StoryScript.arrival_flag("kirimori")]), "Nova").is_empty(), "and never again")
	var post4 := TownBeats.pending_dojo("lantern_river", "post", none, "Nova")
	check(post4.size() > StoryScript.dojo_lines("lantern_river", "post", "Nova").size(), "dojo 4 post lines end with Ren on the barge")
	check(TownBeats.pending_dojo("tide", "pre", PackedStringArray([StoryScript.dojo_flag("tide", "pre")]), "Nova").is_empty(), "a dojo beat plays once")
	check(String(StoryAct1.journey_rows(none, none)[0]["sub"]).begins_with("Goal:"), "Journey shows the current goal")
	var jr := StoryAct1.journey_rows(PackedStringArray([StoryAct1.HOLLOWS_FLAG]), PackedStringArray(["tide"]))
	check(String(jr[1]["text"]).contains(String(StoryScript.dojo("mist_temple").get("name", "?"))), "after the road opens, Journey names the next seal")
	# the Keep: hollows_met only after the flag
	check(DreamKeep.next_visit("save", PackedStringArray(["crossing", "first_rest", "first_contract"]), none, none) != "hollows_met", "no Hollows visit before the run-in")
	# compiler review: SKIP TUTORIAL opens the road; the quick-start / old-save set does not
	var full := StoryAct1.skip_tutorial_flags()
	check(full.has(StoryAct1.HOLLOWS_FLAG) and StoryAct1.road_open(full) and StoryAct1.current(full) == "" and not StoryAct1.in_tutorial(full), "SKIP TUTORIAL: chain done, act1_hollows_met set, road open")
	check(not full.has(StoryAct1.SCENE2_FLAG), "SKIP TUTORIAL: the road-open card still shows once")
	check(not StoryAct1.road_open(sk), "the tutorial-only skip (quick starts, old saves) keeps the road closed")
	var merged := StoryAct1.with_tutorial_skipped(PackedStringArray(["x", StoryAct1.FROGGLE_FLAG]))
	check(merged.has("x") and merged.count(StoryAct1.FROGGLE_FLAG) == 1 and merged.has(StoryAct1.HOLLOWS_FLAG), "with_tutorial_skipped keeps flags, adds no duplicates")
	# Ren in the Lantern Hall: after the barge, in town_10, once; then Ren's lantern
	var barge := PackedStringArray([StoryScript.ren_flag("lantern_barge")])
	check(TownBeats.pending_ren("town_10", none, "Nova").is_empty(), "no Lantern Hall beat before the barge")
	var hall := TownBeats.pending_ren("town_10", barge, "Nova")
	check(String(hall.get("id", "")) == "lantern_hall" and (hall.get("lines", []) as Array).size() >= 3, "the Lantern Hall beat plays after act1_ren_lantern_barge")
	check(JSON.stringify(hall.get("lines", [])).contains("his lantern") and JSON.stringify(hall.get("lines", [])).contains("Nova"), "it hands over Ren's lantern and names the hero")
	check(TownBeats.pending_ren("hanyao", barge, "Nova").is_empty(), "only in town_10")
	barge.append(StoryScript.ren_flag("lantern_hall"))
	check(TownBeats.pending_ren("town_10", barge, "Nova").is_empty(), "the Lantern Hall beat plays once")
	var four := PackedStringArray(["tide", "mist_temple", "kiln_court", "lantern_river"])
	check(not String(StoryAct1.journey_rows(full, four)[1]["sub"]).contains("Ren's lantern"), "Journey: no lantern before the Lantern Hall")
	check(String(StoryAct1.journey_rows(barge + full, four)[1]["sub"]).contains("Ren's lantern"), "Journey: Ren's lantern after the Lantern Hall")
	# the Keep: gated visits play when their need is met and never block later ones
	var seen0 := PackedStringArray(["crossing"])
	check(DreamKeep.next_visit("dojo", PackedStringArray(["crossing", "first_rest"]), PackedStringArray(["tide"]), none) == "tide_cleared", "dojo 1 clear: tide_cleared goes before the open first_contract visit")
	check(DreamKeep.next_visit("save", seen0, none, PackedStringArray([StoryAct1.HOLLOWS_FLAG])) == "hollows_met", "after the run-in: hollows_met at the next rest, before first_rest")
	check(DreamKeep.next_visit("save", seen0, none, none) == "first_rest", "an unmet hollows_met does not block first_rest")
	check(DreamKeep.next_visit("dojo", seen0, PackedStringArray(["tide", "mist_temple"]), none) == "tide_cleared", "two dojo visits pending: the older one first")
	check(DreamKeep.next_visit("save", PackedStringArray(["crossing", "tide_cleared"]), PackedStringArray(["tide", "mist_temple"]), none) == "mist_cleared", "a missed dojo visit catches up at the next rest")
	check(DreamKeep.next_visit("dojo", PackedStringArray(["crossing", "hollows_met", "tide_cleared", "mist_cleared"]), PackedStringArray(["tide", "mist_temple", "kiln_court"]), none) == "dora_line", "dojo 3 clear: dora_line")
	var late := PackedStringArray(["crossing", "first_rest", "first_contract", "hollows_met", "tide_cleared", "mist_cleared", "dora_line"])
	check(DreamKeep.next_visit("dojo", late, four, full) == "", "dojo 4 clear: act_close waits for the Lantern Hall")
	check(DreamKeep.next_visit("save", late, four, barge + full) == "act_close", "after the Lantern Hall: act_close at the next rest")
	late.append("act_close")
	check(DreamKeep.next_visit("save", late, four, barge + full) == "", "then the Keep has nothing new")
	_v06_story_goal_tests()


## v06-story: the per-town goal line (StoryAct1.area_goal_line / town_goal). The Suiren chain shows only in Suiren.
func _v06_story_goal_tests() -> void:
	var none := PackedStringArray()
	var fresh := PackedStringArray([StoryAct1.FROGGLE_FLAG])
	check(StoryAct1.area_goal_line("suiren", fresh).contains("Lantern Keeper"), "goal: the Suiren chain shows in Suiren")
	for tid in ["town_2", "kirimori", "hanyao", "town_10", "road_1_2"]:
		check(not StoryAct1.area_goal_line(tid, fresh).contains("Lantern Keeper"), "goal: no Suiren chain in " + tid)
	check(StoryAct1.town_order() == ["suiren", "town_2", "kirimori", "town_4", "town_5", "town_6", "hanyao", "town_8", "town_9", "town_10"], "goal: town order from regions.json")
	var f := StoryAct1.skip_tutorial_flags()
	check(StoryAct1.area_goal_line("suiren", f) == "GOAL  Find the dojo in Suiren", "goal: Suiren after the Hollows: its dojo")
	var tide_pre := f.duplicate()
	tide_pre.append(StoryScript.dojo_flag("tide", "pre"))
	check(StoryAct1.area_goal_line("suiren", tide_pre) == "GOAL  Beat the Ember Tide Dojo", "goal: after the master's pre lines: beat it")
	var b1 := PackedStringArray(["tide"])
	check(StoryAct1.area_goal_line("suiren", f, 0, b1) == "GOAL  Head on to Ashibe", "goal: Suiren dojo beaten: head on to town 2")
	check(StoryAct1.area_goal_line("town_2", f, 0, b1) == "GOAL  Head on to Kirimori", "goal: a town without a dojo: head on")
	check(StoryAct1.area_goal_line("road_2_3", f, 0, b1) == "GOAL  Head on to Kirimori", "goal: a road points to its far town")
	check(StoryAct1.area_goal_line("kirimori", f, 0, b1) == "GOAL  Find the dojo in Kirimori", "goal: Kirimori: find the temple")
	check(StoryAct1.area_goal_line("kirimori", f, 0, PackedStringArray(["tide", "mist_temple"])) == "GOAL  Head on to Sugimine", "goal: temple beaten: head on")
	check(StoryAct1.area_goal_line("hanyao", f, 0, b1).ends_with("Find the dojo in Hanyao"), "goal: Hanyao: the Kiln Court")
	var four := PackedStringArray(["tide", "mist_temple", "kiln_court", "lantern_river"])
	check(StoryAct1.area_goal_line("town_10", f, 0, PackedStringArray(["tide", "mist_temple", "kiln_court"])) == "GOAL  Find the dojo in Tomoshibi", "goal: town 10: the fourth dojo")
	var barge := f.duplicate()
	barge.append(StoryScript.ren_flag("lantern_barge"))
	check(StoryAct1.area_goal_line("town_10", barge, 0, four) == "GOAL  Visit the Lantern Hall", "goal: after the barge: the Lantern Hall")
	check(StoryAct1.area_goal_line("hanyao", barge, 0, four) == "GOAL  Head on to Ishikiri", "goal: the Lantern Hall goal is town 10's only")
	barge.append(StoryScript.ren_flag("lantern_hall"))
	check(StoryAct1.area_goal_line("town_10", barge, 0, four) == "GOAL  Rest: the Pale Keep is calling", "goal: after the ticket: rest for act_close")
	check(StoryAct1.area_goal_line("town_10", barge, 0, four, PackedStringArray(["act_close"])) == "", "goal: after act_close the last town has no goal")
	check(StoryAct1.next_town("town_10") == "" and StoryAct1.next_town("hanyao") == "town_8" and StoryAct1.next_town("road_9_10") == "town_10", "goal: next_town")
	# the optional act1.json override (a string, {town} filled) wins over the derived line, not over a Ren beat
	var tw: Dictionary = StoryScript.town("town_4")
	var had := tw.has("goal")
	var keep: Variant = tw.get("goal")
	tw["goal"] = "Ask about the river in {town}"
	check(StoryAct1.area_goal_line("town_4", f, 0, b1) == "GOAL  Ask about the river in Sugimine", "goal: the act1.json town goal overrides")
	if had:
		tw["goal"] = keep
	else:
		tw.erase("goal")
	check(StoryAct1.area_goal_line("suiren", none) == "GOAL 1/5  Contract the Froggle", "goal: a new run in Suiren: the chain 1/5")


## v0.6 story: the act1.json data contract (ANALYSIS.md section 4). DESIGN edits the text; these keep it in shape.
func _v06_story_data_tests() -> void:
	print("v0.6 story data contract")
	var d := StoryScript.data()
	check(int(d.get("version", 0)) == 1, "act1.json version 1")
	var long_lines := []
	var walk := func(self_ref: Callable, v: Variant) -> void:
		if v is Dictionary:
			for k in v:
				if String(k) != "_doc" and String(k) != "beats":
					self_ref.call(self_ref, v[k])
		elif v is Array:
			if v.size() == 2 and v[0] is String and v[1] is String and String(v[0]).length() < 30:
				if String(v[1]).length() > 150:
					long_lines.append(String(v[1]).left(40))
			else:
				for e in v:
					self_ref.call(self_ref, e)
	for key in ["opening", "tutorial", "suiren_chain", "hollows", "towns", "dojos", "ren"]:
		walk.call(walk, d.get(key))
	check(long_lines.is_empty(), "every spoken line is at most 150 characters %s" % str(long_lines))
	var light: Array = StoryAct1.light_lines()
	check(light.size() >= 3 and light.size() <= 5, "light cutscene has 3 to 5 lines")
	var order: Array = StoryScript.section("opening").get("order", [])
	check(order == ["light", "creator", "home", "login", "night", "keep", "wake"], "opening order is fixed (the HD-2D creator replaces choose)")
	var town_ids := ["suiren", "town_2", "kirimori", "town_4", "town_5", "town_6", "hanyao", "town_8", "town_9", "town_10"]
	for id in town_ids:
		var n := StoryScript.town_arrival(id, "Zeke").size()
		check(n >= 2 and n <= 4, "town %s has 2-4 arrival lines (%d)" % [id, n])
	for id in ["tide", "mist_temple", "kiln_court", "lantern_river"]:
		var pre := StoryScript.dojo_lines(id, "pre", "Zeke").size()
		var post := StoryScript.dojo_lines(id, "post", "Zeke").size()
		check(pre >= 2 and pre <= 4 and post >= 2 and post <= 4, "dojo %s has 2-4 pre and post lines" % id)
	var friends: Array = StoryScript.opening("home").get("friends", [])
	var fr_ok := friends.size() == 2
	for fr in friends:
		fr_ok = fr_ok and fr is Dictionary and fr.has("id") and fr.has("name") and (fr.get("lines", []) as Array).size() > 0 and fr.get("handheld") is Dictionary \
			and (fr["handheld"] as Dictionary).has("kind") and (fr["handheld"] as Dictionary).has("species") and (fr["handheld"] as Dictionary).has("caption")
	check(fr_ok, "home town: exactly 2 friends with id, name, lines, handheld{kind, species, caption}")
	var steps: Array = StoryAct1.tutorial().get("steps", [])
	var step_ids: Array = steps.map(func(st: Variant) -> String: return String((st as Dictionary).get("id", "")))
	check(step_ids == ["approach", "weaken", "offer", "confirm", "done"], "tutorial step ids fixed")
	var both := true
	for st in steps:
		both = both and String(st.get("keys", "")) != "" and String(st.get("touch", "")) != ""
	check(both, "every tutorial step has keys and touch wording")
	var chain_ids: Array = (StoryScript.section("suiren_chain").get("steps", []) as Array).map(func(st: Variant) -> String: return String((st as Dictionary).get("id", "")))
	check(chain_ids == ["froggle", "talk", "mount", "explore", "hollows"], "suiren_chain ids match StoryAct1.STEPS")
	var spot_ids: Array = StoryAct1.spots().map(func(st: Variant) -> String: return String((st as Dictionary).get("id", "")))
	check(spot_ids == StoryAct1.SPOT_IDS, "spots bridge, house, dojo")
	var h := StoryAct1.hollows()
	var hk := true
	for k in ["before", "fight_goal", "after", "road_open_title", "road_open_body", "count", "victim_species"]:
		hk = hk and h.has(k)
	check(hk, "hollows block keeps its keys")
	var flags: Dictionary = StoryScript.section("flags")
	check(String(flags.get("hollows_met", "")) == StoryAct1.HOLLOWS_FLAG and String(flags.get("froggle", "")) == StoryAct1.FROGGLE_FLAG, "flag names match StoryAct1")
	var texts := []
	var collect := func(self_ref: Callable, v: Variant) -> void:
		if v is String:
			texts.append(v)
		elif v is Array:
			for e in v:
				self_ref.call(self_ref, e)
		elif v is Dictionary:
			for k in v:
				if String(k) != "_doc":
					self_ref.call(self_ref, v[k])
	for key in ["opening", "tutorial", "suiren_chain", "hollows", "towns", "dojos", "ren"]:
		collect.call(collect, d.get(key))
	var braces := RegEx.create_from_string("\\{(?!hero\\}|town\\}|popple\\})")
	var bad_braces := texts.filter(func(t: String) -> bool: return braces.search(t) != null)
	check(bad_braces.is_empty(), "only {hero}, {town}, {popple} placeholders %s" % str(bad_braces))
	check(not texts.any(func(t: String) -> bool: return t.to_lower() == "tbd" or t.contains("[TBD")), "no tbd text shown to the player")
	# dream_keep.json
	var cross := DreamKeep.visit(StoryAct1.CROSSING_VISIT)
	check(not cross.is_empty() and Array(cross.get("trigger", [])) == ["intro"], "the crossing visit exists, trigger intro")
	var cl := (cross.get("lines", []) as Array).size()
	check(cl >= 3, "the crossing has lines")
	if JSON.stringify(cross.get("lines", [])).contains("choose yourself") or not JSON.stringify(cross.get("lines", [])).contains("{hero}"):
		print("  warn crossing still has v0.5 creation wording / no {hero} (DESIGN lane rewrites it)")
	for id in ["hollows_met", "mist_cleared", "dora_line", "act_close"]:
		check(not DreamKeep.visit(id).is_empty(), "dream_keep.json has the visit %s" % id)
	# compiler review: lore is a [title, body] array everywhere the code reads it; Keep lines are [speaker, text]
	var lore_ok := true
	var lines_ok := true
	for v in DreamKeep.visits():
		if v.has("lore"):
			lore_ok = lore_ok and v["lore"] is Array and (v["lore"] as Array).size() == 2 and DreamKeep.lore(String(v["id"])).size() == 2
		var n := (v.get("lines", []) as Array).size()
		lines_ok = lines_ok and n >= 3 and n <= 6
		for l in v.get("lines", []):
			lines_ok = lines_ok and l is Array and (l as Array).size() == 2 and String(l[1]).length() <= 150
	for v in d.get("keep_visits", []):
		if (v as Dictionary).has("lore"):
			lore_ok = lore_ok and v["lore"] is Array and (v["lore"] as Array).size() == 2
	check(lore_ok, "lore cards are [title, body] arrays in dream_keep.json and act1.json")
	check(lines_ok, "every Keep visit has 3-6 [speaker, text] lines of at most 150 characters")
	check(String(DreamKeep.visit("act_close").get("requires_flag", "")) == StoryScript.ren_flag("lantern_hall"), "act_close waits for the Lantern Hall beat")
	check(String(StoryScript._find("ren", "lantern_hall").get("requires_flag", "")) == StoryScript.ren_flag("lantern_barge"), "lantern_hall follows lantern_barge")
	# v0.6 integration: the offer is one step now (timed window), so "confirm" only describes the animation
	var tk := StoryAct1.tutorial_prompt("confirm", false)
	var tc := StoryAct1.tutorial_prompt("confirm", true)
	check(tk != "" and tc != "" and tc.contains("tap") and not tc.contains("[Space]") and not tc.contains("Enter"), "tutorial confirm describes the contract animation, with touch wording")
	check(StoryAct1.tutorial_prompt("offer", false) != "" and not StoryAct1.tutorial_prompt("offer", true).contains("[Space]"), "tutorial offer has key and touch wording")


func _v05_regions_tests() -> void:
	print("v0.5 regions")
	var rules: Dictionary = Regions.data().get("rules", {})
	check(int(rules.get("dojos_per_region", 0)) == 4 and int(rules.get("towns_per_region", 0)) == 10, "4 dojos across 10 towns per region")
	check(Regions.all().size() == 3, "three regions planned")
	var h := Regions.get_region("hunto")
	check(h.get("towns", []).size() == 10 and Regions.dojos("hunto").size() == 4, "Hunto has 10 towns and 4 dojos")
	check(Regions.dojo_ids("hunto").has("tide"), "the built Tide Dojo keeps its save id")
	check(Regions.badges("hunto", PackedStringArray(["tide"])) == 1, "a v5 save with the Tide badge counts 1 of 4")
	check(int(h.get("species_target", 0)) == 152, "Hunto species target 152")
	var d2: Array = Regions.get_region("hoshirai").get("deviation_pct", [])
	check(d2.size() == 2 and d2[0] == 7 and d2[1] == 12, "Region 2 deviation 7-12%")


func _v05_tests() -> void:
	print("v0.5 mobile layout")
	var L: GDScript = load("res://scripts/autoload/layout.gd")
	check(L.pick_mode(Vector2(1920, 1080)) == "landscape", "desktop 1920x1080 is landscape")
	check(L.pick_mode(Vector2(1170, 2532)) == "portrait", "iPhone 13 portrait (1170x2532) is portrait")
	check(L.pick_mode(Vector2(2532, 1170), "portrait") == "landscape", "turned sideways flips to landscape")
	check(L.pick_mode(Vector2(1000, 1020), "portrait") == "portrait" and L.pick_mode(Vector2(1000, 1020), "landscape") == "landscape", "near square keeps the current mode")
	check(L.pick_mode(Vector2.ZERO, "portrait") == "portrait", "a zero window keeps the mode")
	check(L.base_for("portrait") == Vector2i(540, 960) and L.base_for("landscape") == Vector2i(960, 540), "bases 540x960 / 960x540")
	check(L.ui_size_for(Vector2(1920, 1080), "landscape", true) == Vector2(480, 270), "desktop landscape stays 480x270 UI units")
	check(L.ui_size_for(Vector2(540, 960), "portrait", true) == Vector2(270, 480), "540x960 window: 270x480 UI units")
	var ip: Vector2 = L.ui_size_for(Vector2(1170, 2532), "portrait", false)
	check(ip.x == 270 and ip.y >= 580, "tall phone portrait: 270 wide, taller than 480 (got %s)" % ip)
	var tab: Vector2 = L.ui_size_for(Vector2(1536, 2048), "portrait", false)
	check(tab.x > 270 and tab.y == 480, "4:3 tablet portrait widens instead (got %s)" % tab)
	check(L.ui_size_for(Vector2(2532, 1170), "landscape", false) == Vector2(480, 270), "phone landscape keeps 480x270 (letterboxed)")
	var ins: Rect2 = L.insets_for(Vector2(1170, 2532), Rect2(0, 141, 1170, 2532 - 141 - 102), Vector2(270, 584))
	check(ins.position.y == 33 and ins.size.y == 24 and ins.position.x == 0, "notch + home bar insets in UI units (got %s)" % ins)
	check(L.insets_for(Vector2(100, 100), Rect2(), Vector2(50, 50)) == Rect2(), "no safe area: no insets")
	check(L.next_orientation("auto") == "portrait" and L.next_orientation("portrait") == "landscape" and L.next_orientation("landscape") == "auto", "orientation option cycles")
	check(L.TARGET_BIG * 2.0 >= 88.0, "ATK target is at least 88 px at the 2x base")
	# review fix: saving while mounted
	var water := Vector2(900, 300)
	var shore := Vector2(880, 340)
	check(MountRules.save_position(true, water, shore) == shore, "mounted save keeps the last walkable ground")
	check(MountRules.save_position(false, water, shore) == water, "on foot the save keeps where the hero stands")
	check(MountRules.save_position(true, water, Vector2.INF) == water, "no known ground: the current spot")
	check(MountRules.is_ground("land") and MountRules.is_ground("bridge") and not MountRules.is_ground("water"), "land and bridges are ground, water is not")


func _v05_harvest_tests(db: SpeciesDB) -> void:
	print("v0.5 Harvest Market")
	var sp := func(id: String) -> PoppleSpecies: return db.get_species(StringName(id))
	# data
	check(HarvestRules.max_workers() == 3, "up to 3 Popples per site")
	var hs := HarvestRules.sites("hunto")
	var ids: Array = hs.map(func(s: Dictionary) -> String: return String(s["id"]))
	check(ids.has("hanyao_quarry") and ids.has("kirimori_terraces") and ids.has("suiren_reeds") and ids.has("suiren_weirs") and ids.has("kirimori_patch") and ids.has("hanyao_cedars"), "Hunto sites: quarry, tea terraces, reed beds, fish weirs, berry patch, legal forest")
	var bad := 0
	for s in HarvestRules.data().get("sites", []):
		if HarvestRules.job(String(s["job"])).is_empty() or not (Regions.get_region("hunto").get("towns", []) as Array).has(String(s["town"])):
			bad += 1
		for y in s.get("yields", []):
			if HarvestRules.good(String(y["good"])).is_empty():
				bad += 1
	check(bad == 0, "every site has a known job, a Hunto town and known goods")
	# unlock: data-driven via regions.json (3 badges) plus the debug flag
	check(int(HarvestRules.region_rule("hunto").get("unlock_dojos", 0)) == 3, "regions.json: Hunto harvest opens at 3 dojo seals")
	check(not HarvestRules.is_unlocked("hunto", PackedStringArray(["tide"])), "1 seal: Harvest still locked")
	check(not HarvestRules.is_unlocked("hunto", PackedStringArray(["tide", "mist_temple"])), "2 seals: still locked")
	check(HarvestRules.is_unlocked("hunto", PackedStringArray(["tide", "mist_temple", "kiln_court"])), "3rd seal opens Harvest and the Market")
	check(HarvestRules.is_unlocked("hunto", PackedStringArray(), PackedStringArray([HarvestRules.DEBUG_FLAG])), "the debug flag force-unlocks")
	check(not HarvestRules.is_unlocked("hoshirai", PackedStringArray(["a", "b", "c"])), "a region without a harvest block stays locked")
	check(HarvestRules.unlock_text("hunto", PackedStringArray(["tide"])).contains("1 / 3"), "unlock text shows progress")
	# affinity
	check(HarvestRules.affinity(sp.call("foxkit"), "mining") >= 1.0, "fire mines well (Foxkit)")
	check(HarvestRules.affinity(sp.call("rumblin"), "mining") > HarvestRules.affinity(sp.call("foxkit"), "mining"), "an earth miner (life skill) beats a plain fire Popple")
	check(HarvestRules.affinity(sp.call("froggle"), "fishing") > HarvestRules.affinity(sp.call("foxkit"), "fishing"), "water fishes")
	check(HarvestRules.affinity(sp.call("foxkit"), "fishing") == 0.0, "fire does not fish")
	check(HarvestRules.affinity(sp.call("mossbit"), "picking") >= 1.0, "plant picks fruit")
	check(HarvestRules.affinity(sp.call("driftmo"), "insects") >= 1.0 and HarvestRules.affinity(sp.call("grubbo"), "insects") >= 1.0, "wind and bug catch insects")
	check(not HarvestRules.can_work(sp.call("kazetsuru")) and not HarvestRules.can_work(sp.call("akarima")) and not HarvestRules.can_work(sp.call("stiltwing")), "fliers and horses stay mounts")
	check(HarvestRules.affinity(sp.call("kazetsuru"), "insects") == 0.0, "a flier gets no job affinity")
	check(HarvestRules.affinity(sp.call("rumblin"), "mining") <= 1.25, "affinity caps at 1.25")
	# timers
	var quarry := HarvestRules.site("hanyao_quarry")
	var fire := Popple.create(sp.call("foxkit"), 5)
	fire.bond = 60
	var wet := Popple.create(sp.call("froggle"), 5)
	wet.bond = 60
	var t_fire := HarvestRules.duration(quarry, [HarvestRules.snapshot(fire)])
	var t_wet := HarvestRules.duration(quarry, [HarvestRules.snapshot(wet)])
	check(t_fire < t_wet, "a good match works faster (%.0f s vs %.0f s)" % [t_fire, t_wet])
	var low := Popple.create(sp.call("foxkit"), 5)
	low.bond = 5
	check(HarvestRules.duration(quarry, [HarvestRules.snapshot(low)]) > t_fire, "a low bond works slower")
	var far := HarvestRules.site("hanyao_cedars")
	check(HarvestRules.duration(far, [HarvestRules.snapshot(fire)]) > HarvestRules.duration(HarvestRules.site("kirimori_patch"), [HarvestRules.snapshot(fire)]), "a farther site takes longer")
	# yields and rarity
	var w_fire := HarvestRules.snapshot(fire, 0)
	var w_wet := HarvestRules.snapshot(wet, 0)
	check(HarvestRules.worker_yield(quarry, w_fire) > HarvestRules.worker_yield(quarry, w_wet), "a good match carries more")
	check(HarvestRules.worker_yield(quarry, w_wet) >= 1, "everyone brings at least one item")
	var ch_lo: Dictionary = HarvestRules.rarity_chances(quarry, HarvestRules.snapshot(low, 0))
	var ch_hi: Dictionary = HarvestRules.rarity_chances(quarry, {"species": sp.call("foxkit"), "bond": 100.0, "knowledge": 100})
	check(float(ch_hi["rare"]) > float(ch_lo["rare"]) and float(ch_hi["fine"]) > float(ch_lo["fine"]), "bond and knowledge raise rarity")
	var h1 := HarvestRules.roll_returns(quarry, [w_fire, w_wet], 1234)
	var h2 := HarvestRules.roll_returns(quarry, [w_fire, w_wet], 1234)
	check(h1 == h2 and not h1.is_empty(), "the same seed gives the same haul")
	var items := 0
	for g in h1:
		check(["copper_ore", "kiln_clay", "jade"].has(g), "quarry goods only (%s)" % g)
		items += int(h1[g][0]) + int(h1[g][1]) + int(h1[g][2])
	check(items == HarvestRules.worker_yield(quarry, w_fire) + HarvestRules.worker_yield(quarry, w_wet), "haul size = sum of worker yields")
	# market
	check(HarvestRules.scarcity_bonus("copper_ore", "hunto") == 0.0, "local common goods: no bonus")
	check(HarvestRules.scarcity_bonus("jade", "hunto") > 0.0, "jade is scarce in Hunto: bonus")
	check(HarvestRules.scarcity_bonus("copper_ore", "hoshirai") == HarvestRules.num("foreign_bonus"), "goods sell higher in a region that does not produce them")
	check(HarvestRules.price("copper_ore", HarvestRules.RARITY_RARE, "hunto") > HarvestRules.price("copper_ore", HarvestRules.RARITY_FINE, "hunto") and HarvestRules.price("copper_ore", HarvestRules.RARITY_FINE, "hunto") > HarvestRules.price("copper_ore", HarvestRules.RARITY_COMMON, "hunto"), "rarity raises the price")
	check(HarvestRules.price("copper_ore", 0, "hunto") == 4, "copper ore sells for its base 4 in Hunto")
	# state: dispatch, timers, collect, sell, save round trip
	var st := HarvestRules.State.new()
	check(HarvestRules.dispatch_error(st, "hanyao_quarry", [], 3, 1) != "", "an empty crew is refused")
	check(HarvestRules.dispatch_error(st, "hanyao_quarry", [fire, wet, low, Popple.create(sp.call("rumblin"), 5)], 3, 1) != "", "4 Popples are refused")
	check(HarvestRules.dispatch_error(st, "hanyao_quarry", [fire], 3, 0) != "", "the last party Popple stays with you")
	check(HarvestRules.dispatch_error(st, "hanyao_quarry", [Popple.create(sp.call("kazetsuru"), 20)], 3, 1) != "", "a mount is refused")
	check(HarvestRules.dispatch_error(st, "hanyao_quarry", [fire, wet], 3, 1) == "", "a crew of 2 may go")
	st.dispatch("hanyao_quarry", [fire, wet], 100.0, 99, {"foxkit": 40})
	check(st.busy("hanyao_quarry") and HarvestRules.dispatch_error(st, "hanyao_quarry", [low], 3, 1) != "", "one crew per site")
	check(not st.is_done(0, 101.0) and st.remaining(0, 101.0) > 0.0, "not back yet")
	check(st.collect(0, 101.0).is_empty(), "cannot collect early")
	var dur := float(st.expeditions[0]["duration"])
	var expect := st.haul(0)
	var saved := st.to_dict()
	var st2 := HarvestRules.State.from_dict(JSON.parse_string(JSON.stringify(saved)), db)
	check(st2.expeditions.size() == 1 and is_equal_approx(st2.remaining(0, 101.0), st.remaining(0, 101.0)), "an expedition survives save and load (timer kept)")
	check(st2.haul(0) == expect, "a reload never re-rolls the haul")
	var bond0 := fire.bond
	var got := st.collect(0, 100.0 + dur + 0.1)
	check(not got.is_empty() and (got["workers"] as Array).size() == 2 and st.expeditions.is_empty(), "collect brings the crew home")
	check(fire.bond > bond0, "working together adds bond")
	check(st.total_items() == items_of(expect), "the haul goes to the storehouse")
	st.goods = {"jade": [0, 0, 2], "copper_ore": [3, 0, 0]}
	var pet := st.sell("jade", HarvestRules.RARITY_RARE, 1, "hunto")
	check(pet == HarvestRules.price("jade", HarvestRules.RARITY_RARE, "hunto") and st.count("jade") == 1, "selling pays the regional price")
	check(st.sell("jade", HarvestRules.RARITY_COMMON, 1, "hunto") == 0, "cannot sell what you do not have")
	check(st.sell("copper_ore", 0, 5, "hunto") == 12 and st.count("copper_ore") == 0 and not st.goods.has("copper_ore"), "sell several (capped at the stock)")
	check(st.sold == 4 and st.earned == pet + 12, "market totals")
	var st3 := HarvestRules.State.from_dict({}, db)
	check(st3.expeditions.is_empty() and st3.goods.is_empty(), "an empty block loads as an empty harvest")
	var st4 := HarvestRules.State.from_dict({"goods": {"no_such": [1, 1, 1]}, "expeditions": [{"site": "nowhere", "workers": []}]}, db)
	check(st4.goods.is_empty() and st4.expeditions.is_empty(), "unknown goods and sites are dropped on load")


func items_of(g: Dictionary) -> int:
	var n := 0
	for k in g:
		n += int(g[k][0]) + int(g[k][1]) + int(g[k][2])
	return n

## v0.5 lane C: contract and evolution animation timings, Popple evolution in play, mounts testable on a new run.
func _v05_lane_c_tests(db: SpeciesDB) -> void:
	print("v0.5 lane C: contract / evolution animations, mounts")
	# contract animation: 1.5-2.5 s, phases in order, the star starts on the Popple and ends in the hand
	var ok_t := Ceremony.contract_total(true)
	var bad_t := Ceremony.contract_total(false)
	check(ok_t >= 1.5 and ok_t <= 2.5, "contract success lasts 1.5-2.5 s (%.2f)" % ok_t)
	check(bad_t >= 1.0 and bad_t <= 2.0, "contract fizzle is short (%.2f)" % bad_t)
	var m := Ceremony.contract_marks()
	check(m["rise"] < m["arrive"] and m["arrive"] < m["card"] and m["card"] < m["shown"] and m["shown"] < m["leave"] and is_equal_approx(float(m["end"]), ok_t), "contract phases run in order and end at the total")
	check(Ceremony.contract_phase(0.0) == "rise" and Ceremony.contract_phase(float(m["arrive"]) - 0.01) == "spiral" and Ceremony.contract_phase(float(m["arrive"]) + 0.01) == "ring" and Ceremony.contract_phase(ok_t + 0.1) == "done", "contract phase names")
	var a := Vector2(100, 50)
	var b := Vector2(20, 80)
	check(Ceremony.spiral_point(a, b, 0.0) == a and Ceremony.spiral_point(a, b, 1.0) == b, "the Essence starts on the Popple and ends in the hand")
	var d_prev := INF
	var shrinking := true
	for i in 11:
		var p := Ceremony.spiral_point(a, b, i / 10.0)
		var dd := p.distance_to(b)
		shrinking = shrinking and dd <= d_prev + 1.0
		d_prev = dd
		if p != p.round():
			shrinking = false
	check(shrinking, "the spiral closes in on the hand on whole-unit positions (pixel-crisp)")
	check(Ceremony.card_slide(0.0) == 0.0 and Ceremony.card_slide(float(m["shown"]) + 0.1) == 1.0 and Ceremony.card_slide(ok_t) == 0.0, "the name card slides in, holds and slides out")
	check(not Ceremony.can_skip(0.05) and Ceremony.can_skip(0.2), "the starting tap does not skip; the next one does")
	# evolution: the swaps speed up and end on the new form
	var sch := Ceremony.flash_schedule()
	var faster := sch.size() >= 7
	for i in range(2, sch.size()):
		faster = faster and (sch[i] - sch[i - 1]) <= (sch[i - 1] - (sch[i - 2] if i >= 2 else 0.0)) + 0.0001
	check(faster, "evolution swaps get faster (%d swaps)" % sch.size())
	check(absf(sch[sch.size() - 1] - float(Ceremony.EVO["swap"])) < 0.001, "the last swap lands at the end of the swap phase")
	check(not Ceremony.shows_new(0.0, sch) and Ceremony.shows_new(sch[0] + 0.001, sch) and Ceremony.shows_new(float(Ceremony.EVO["swap"]) + 0.01, sch), "old form first, new form after the first swap and at the end")
	var em := Ceremony.evo_marks()
	check(Ceremony.evo_skip_to(0.5) == em["reveal"] and Ceremony.evo_skip_to(float(em["reveal"]) + 0.1) == em["end"], "a skip jumps to the reveal, the next one ends it")
	check(Ceremony.evolve_line("Froggle", "Nimbuffle") == "Froggle became Nimbuffle!", "the reveal line reads 'Froggle became Nimbuffle!'")
	# Popple evolution in play: the target needs data; the test option meets the next stage
	var fr := Popple.create(db.get_species(&"froggle"), 5)
	check(fr.evolve_target(db) == null, "a new Froggle is not ready")
	check(fr.meet_next_stage(db) and fr.evolve_target(db) != null and fr.evolve_target(db).id == &"nimbuffle", "the test option makes Froggle ready for Nimbuffle")
	var uid := fr.uid
	check(fr.evolve(db) and fr.species.id == &"nimbuffle" and fr.uid == uid, "Froggle evolves in place (same uid)")
	var fox := Popple.create(db.get_species(&"foxkit"), 40)
	fox.bond = 100
	check(fox.can_evolve() and fox.evolve_target(db) == null and not fox.meet_next_stage(db), "Fox Kit's stage 2 has no data yet: never offered")
	# mounts: a new test run owns all three; M picks the right one; older saves are topped up
	var all := MountRules.test_mount_ids()
	check(all.has("akarima") and all.has("whalesy") and all.has("kazetsuru"), "a new test run has Akarima, Whalesy and Kazetsuru")
	for id in all:
		check(db.has(StringName(id)), "mount %s has species data" % id)
	check(MountRules.pick({"owned": all, "launch": true}) == "kazetsuru" and MountRules.pick({"owned": all, "water": true}) == "whalesy" and MountRules.pick({"owned": all}) == "akarima", "M: launch deck -> Kazetsuru, water -> Whalesy, land -> Akarima")
	check(MountRules.wheel({"owned": all}).size() == 3, "the wheel lists all three")
	check(MountRules.missing_test_mounts(["akarima", "whalesy"]) == ["kazetsuru"] and MountRules.missing_test_mounts(all).is_empty(), "an older save missing a test mount gets it")
	var hk := MountRules.hint_lines(all, false)
	var ht := MountRules.hint_lines(all, true)
	check(hk.size() == 4 and ht.size() == 4 and "M" in hk[0] and "tap" in ht[1].to_lower(), "the first mount hint has keyboard and touch wording")
	for line in hk + ht:
		check(line.length() <= 52, "hint line fits the card: '%s'" % line)
	check("tap" in MountRules.wheel_hint(true).to_lower() and not ("double" in MountRules.wheel_hint(true).to_lower()), "touch wheel: single taps")


## v0.6 systems lane: the timed contract window, evolutions for the first 25 lines, levels across Act 1.
func _v06_systems_tests(db: SpeciesDB) -> void:
	print("v0.6 systems: timed contract window, evolutions for the 25, levels")
	# --- the contract window (ContractWindow, data/contract.json)
	var base := ContractWindow.duration(0, 1.0, 0)
	var best := ContractWindow.duration(100, 1.25, 100)
	check(base >= 8.0 and base <= 12.0 and best <= 12.0 and best > base, "the window lasts 8-12 s and is longer with knowledge, affinity and bond (%.1f -> %.1f)" % [base, best])
	check(ContractWindow.duration(100, 1.0, 0) > base and ContractWindow.duration(0, 1.2, 0) > base and ContractWindow.duration(0, 1.0, 80) > base, "knowledge, affinity and team bond each add time")
	check(ContractWindow.weaken_at() > Contract.CAPTURE["downed_at"], "the window opens earlier than the old 15%% HP (%.0f%%)" % (ContractWindow.weaken_at() * 100.0))
	check(ContractWindow.phase(base) == "open" and ContractWindow.phase(2.0) == "closing" and ContractWindow.phase(0.0) == "closed", "the ring turns red for the last seconds, then the window closes")
	var cost: float = Contract.ESSENCE["contract_cost"]
	var c0 := ContractWindow.chance(10, 9.0, 9.0, 0, 0, 50.0, cost)
	var c1 := ContractWindow.chance(10, 9.0, 9.0, 1, 0, 50.0, cost)
	var c2 := ContractWindow.chance(10, 9.0, 9.0, 2, 0, 50.0, cost)
	check(is_equal_approx(float(c0["chance"]), 1.0) and float(c1["chance"]) >= 0.95 and float(c2["chance"]) >= 0.9, "the first three contracts are near-certain (100 / 95 / 90%)")
	check(is_equal_approx(float(ContractWindow.chance(10, 9.0, 9.0, 0, 0, 0.0, cost)["chance"]), 1.0), "low Essence never spoils a first contract")
	var late := ContractWindow.chance(10, 1.0, 9.0, 9, 0, 50.0, cost)
	var quick := ContractWindow.chance(10, 9.0, 9.0, 9, 0, 50.0, cost)
	var retry := ContractWindow.chance(10, 1.0, 9.0, 9, 2, 50.0, cost)
	check(float(late["chance"]) >= 0.6, "inside the window the chance is never under 60%% (%.0f%% at compatibility 10)" % (float(late["chance"]) * 100.0))
	check(float(quick["chance"]) > float(late["chance"]) and bool(quick["quick"]) and not bool(late["quick"]), "a quick offer is better than a late one")
	check(float(retry["chance"]) > float(late["chance"]), "each retry on the same Popple raises the chance")
	check(float(ContractWindow.chance(100, 9.0, 9.0, 9, 3, 50.0, cost)["chance"]) <= 0.97, "the chance is capped at 97% after the first contracts")
	var poor := ContractWindow.chance(80, 1.0, 9.0, 9, 0, 5.0, cost)
	check(float(poor["chance"]) < 0.8 and float(poor["chance"]) >= 0.8 * 0.6 - 0.001, "low Essence scales the chance, never under 60% of it")
	for r in [c0, late, quick, retry, poor]:
		check(not (r["lines"] as PackedStringArray).is_empty(), "every chance comes with the lines that explain it")
	check(ContractWindow.runs_after_close(10, 5, 0.99) and not ContractWindow.runs_after_close(5, 5, 0.99) and ContractWindow.runs_after_close(5, 5, 0.0), "when the window closes a much weaker Popple runs; an even one mostly fights on")
	check(ContractWindow.recover_frac(false) > ContractWindow.weaken_at() and ContractWindow.recover_frac(true) > ContractWindow.weaken_at(), "after the window it recovers above the weaken line, so it must be weakened again")
	# --- evolutions: every one of the first 25 lines is complete and reachable
	var lines := EvoRules.lines()
	check(lines.size() == 25, "data/evolutions.json has the 25 lines (%d)" % lines.size())
	var dojo_ids: Array = Array(Regions.dojo_ids("hunto"))
	var town_ids: Array = Regions.get_region("hunto").get("towns", [])
	var good_ids: Array = []
	for st in HarvestRules.sites("hunto"):
		for y in st.get("yields", []):
			good_ids.append(String(y["good"]))
	var act1_top := int(Regions.get_region("hunto").get("levels", [1, 22])[1])
	var forms := 0
	var bad := PackedStringArray()
	var kinds_used: Dictionary = {}
	var skills_seen: Dictionary = {}
	for id in lines:
		var ln: Dictionary = lines[id]
		var ids: Array = ln.get("forms", [])
		if ids.size() != 3:
			bad.append("%s: %d forms" % [id, ids.size()])
			continue
		var prev: PoppleSpecies = null
		for i in 3:
			var sp := db.get_species(StringName(String(ids[i])))
			if sp == null:
				bad.append("%s: species %s does not load" % [id, ids[i]])
				continue
			forms += 1
			if sp.evolution.size() != 3 or sp.stage_index() != i:
				bad.append("%s: evolution list / stage index" % sp.id)
			if sp.base_stats == null or sp.combat_skill == null or sp.basic_move == null:
				bad.append("%s: stats or moves missing" % sp.id)
			if i < 2:
				var nxt := sp.next_stage()
				if nxt == null or not db.has(nxt.species_id):
					bad.append("%s: evolution target missing" % sp.id)
					continue
				if nxt.min_level <= 0 or nxt.min_level > act1_top or nxt.min_bond_tier < 1 or nxt.min_bond_tier > 6:
					bad.append("%s: level %d / bond tier %d out of Act 1 range" % [nxt.species_id, nxt.min_level, nxt.min_bond_tier])
				if nxt.required_flags.is_empty():
					bad.append("%s: no trigger" % nxt.species_id)
				for f in nxt.required_flags:
					var why := EvoRules.unreachable_reason(f, dojo_ids, town_ids, good_ids)
					if why != "":
						bad.append("%s: flag %s unreachable (%s)" % [nxt.species_id, f, why])
					kinds_used[String(EvoRules.flag_def(f).get("kind", ""))] = true
			if prev != null:
				if sp.combat_skill.id == prev.combat_skill.id:
					bad.append("%s: no new skill" % sp.id)
				if sp.base_stats.hp <= prev.base_stats.hp or sp.combat_skill.power <= prev.combat_skill.power:
					bad.append("%s: stats or skill power do not grow" % sp.id)
				if not sp.extra_moves.any(func(m: MoveData) -> bool: return m.id == prev.combat_skill.id):
					bad.append("%s: does not keep the earlier skill" % sp.id)
				if skills_seen.has(sp.combat_skill.id):
					bad.append("%s: skill name used twice (%s)" % [sp.id, sp.combat_skill.id])
				skills_seen[sp.combat_skill.id] = true
			prev = sp
	for b in bad:
		check(false, b)
	check(forms == 75 and bad.is_empty(), "all 75 forms load, every target exists, every requirement is reachable in Act 1")
	check(skills_seen.size() == 50, "every stage 2 and stage 3 form has its own new skill (%d)" % skills_seen.size())
	check(kinds_used.size() >= 6, "requirements use field actions, dojos, places and Harvest goods (%d kinds)" % kinds_used.size())
	for f in (EvoRules.data().get("flags", {}) as Dictionary):
		check(EvoRules.unreachable_reason(String(f), dojo_ids, town_ids, good_ids) == "", "flag %s has a natural trigger" % f)
	check(EvoRules.unreachable_reason("no_such_flag", dojo_ids, town_ids, good_ids) != "", "a flag without a trigger is reported")
	# the rain skill flag (it had no trigger before): earned by using the skill in the field
	var fr := Popple.create(db.get_species(&"froggle"), 6)
	fr.bond = 45.0
	var ctx := {"dojos": PackedStringArray(), "contracts": 0, "goods": {}}
	var need := int(EvoRules.flag_def("learned_rain_skill").get("n", 0))
	for i in need - 1:
		EvoRules.bump(fr, "skill")
	EvoRules.sync(fr, ctx)
	check(need > 0 and not fr.can_evolve() and int(EvoRules.requirements(fr, ctx)[2]["have"]) == need - 1, "Froggle's rain skill: %d of %d uses is not enough" % [need - 1, need])
	EvoRules.bump(fr, "skill")
	check(EvoRules.sync(fr, ctx).has("learned_rain_skill") and fr.can_evolve() and fr.evolve_target(db).id == &"nimbuffle", "the %dth use in the field sets learned_rain_skill: Froggle can evolve" % need)
	check(EvoRules.summary(EvoRules.requirements(fr, ctx)) == "Ready to evolve!", "the checklist reads ready")
	check(fr.evolve(db) and not fr.counters.has("skill") and fr.species.combat_skill.id == &"cloudburst", "Nimbuffle learns Cloudburst and starts its own field count")
	fr.level = 18
	fr.bond = 85.0
	check(not fr.can_evolve() and EvoRules.sync(fr, {"dojos": PackedStringArray(["tide"]), "contracts": 0, "goods": {}}).has("beat_water_dojo") and fr.can_evolve(), "the first dojo's seal readies Kumoroak")
	# a place trigger and a Harvest good trigger
	var koi := Popple.create(db.get_species(&"koiloo"), 9)
	koi.bond = 45.0
	EvoRules.sync(koi, ctx)
	check(not koi.can_evolve(), "Koiloo needs a walk in town 2")
	koi.counters["town:town_2"] = 1
	EvoRules.sync(koi, ctx)
	check(koi.can_evolve(), "walking with it in town 2 readies Lanternfin")
	var ott := Popple.create(db.get_species(&"eddywhisk"), 18)
	ott.bond = 85.0
	EvoRules.sync(ott, ctx)
	check(not ott.can_evolve() and EvoRules.item_cost(ott.species).get("silver_eel", 0) == 1, "Eddywhisk needs a Silver eel")
	EvoRules.sync(ott, {"dojos": PackedStringArray(), "contracts": 0, "goods": {"silver_eel": 1}})
	check(ott.can_evolve(), "holding the good readies Swirlwake")
	EvoRules.sync(ott, ctx)
	check(not ott.can_evolve(), "selling the good un-readies it (item flags are not sticky)")
	var rt := Popple.from_dict(koi.to_dict(), db)
	check(rt.counters.get("town:town_2", 0) == 1 and Popple.from_dict({"species": "froggle"}, db).counters.is_empty(), "counters save and load; an old save has none")
	check(EvoRules.look("kumoroak")["stage"] == 2 and float(EvoRules.look("kumoroak")["scale"]) > float(EvoRules.look("froggle")["scale"]) and EvoRules.look("foxkit").is_empty(), "stand-in looks grow per stage; species outside the 25 have none")
	check(EvoRules.sheet_path("nimbuffle") == "res://assets/sprites/v6/p01-nimbuffle.png", "a real sheet is picked up by its path")
	# --- levels across Act 1 (Progression, data/progression.json)
	check(Progression.start_level() == 1, "a new run starts at Lv 1")
	check(Progression.area_level(1) == 1 and Progression.area_level(10) >= 20 and Progression.area_level(10) <= 22, "wild levels run from 1 in Suiren to about 21 in the tenth town")
	var rising := true
	for t in range(2, 12):
		rising = rising and Progression.area_level(t) > Progression.area_level(t - 1)
	check(rising and Progression.area_level(0) == 1, "area levels rise with every town (and past the tenth)")
	check(Progression.area_level_of("kirimori") == Progression.area_level(3) and Progression.town_index("hanyao") == 7 and Progression.area_level_of("nowhere") == 1, "area level by town id")
	check(Progression.wild_level(1, 0.0) == 1 and Progression.wild_level(5, 0.0) == Progression.area_level(5) - 1 and Progression.wild_level(5, 0.99) == Progression.area_level(5) + 1, "wild levels spread one around the area level, never under 1")
	check(Progression.dojo_level(3) > Progression.area_level(3) and Progression.dojo_level(3, true) > Progression.dojo_level(3), "dojo floors sit above their town, the boss a little more")
	check(Progression.xp_for_fight(4) == Stats.xp_for_ko(4, false) and Progression.xp_for_contract(4, true) > Progression.xp_for_contract(4, false) and Progression.xp_for_contract(4, false) >= Progression.xp_for_fight(4), "contracts pay at least a fight, more for a new species")
	check(Progression.xp_for_dojo_clear(6) > Progression.xp_for_dojo_floor(6) and Progression.xp_for_dojo_floor(6) > Progression.xp_for_fight(6) and Progression.xp_for_story(3) > Progression.xp_for_fight(Progression.area_level(3)), "dojo floors, the seal and story beats pay more than a fight")
	check(Progression.xp_for_harvest(180.0, 10) > Progression.xp_for_harvest(60.0, 10) and Progression.xp_for_harvest(5.0, 10) >= 1 and Progression.xp_for_harvest(180.0, 20) > Progression.xp_for_harvest(180.0, 10), "Harvest XP grows with time away and the worker's level")
	var curve_ok := true
	for l in range(1, 30):
		curve_ok = curve_ok and Stats.xp_to_next(l + 1) > Stats.xp_to_next(l)
	check(curve_ok and Progression.xp_between(1, 22) > 8000 and Progression.xp_between(1, 22) < 14000, "the XP curve rises every level; Lv 1 to 22 is %d XP" % Progression.xp_between(1, 22))
	var run := Progression.simulate_act1()
	var band: Array = Progression.data().get("pacing", {}).get("level_band_at_end", [20, 24])
	var gap := int(Progression.data().get("pacing", {}).get("max_gap_to_area", 3))
	check(run.size() == 10, "the simulated playthrough covers 10 towns")
	var end_level := int(run[-1]["level"])
	check(end_level >= int(band[0]) and end_level <= int(band[1]), "a simulated playthrough ends Act 1 at Lv %d (band %d-%d)" % [end_level, int(band[0]), int(band[1])])
	var paced := true
	var levels_txt := PackedStringArray()
	for i in run.size():
		levels_txt.append(str(int(run[i]["level"])))
		if i + 1 < run.size():
			var nxt_area := int(run[i + 1]["area"])
			paced = paced and int(run[i]["level"]) >= nxt_area - 1 and int(run[i]["level"]) <= nxt_area + gap
		if i > 0:
			paced = paced and int(run[i]["level"]) > int(run[i - 1]["level"])
	check(paced, "the hero arrives in each town within a few levels of its wild Popples and levels in every town (%s)" % ", ".join(levels_txt))
	var need_lv := 0
	for id in lines:
		for sd in (lines[id] as Dictionary).get("stages", []):
			need_lv = maxi(need_lv, int((sd as Dictionary).get("min_level", 0)))
	check(need_lv <= end_level, "the highest evolution level (%d) is reached in that playthrough" % need_lv)

## v0.6 music lane: data/audio/music.json resolves every scene, area, battle and event to a file that exists.
func _v06_music_tests() -> void:
	print("v0.6 music map")
	var m := MusicMap.load_map()
	check(m.track_ids().size() >= 15 and m.jingle_ids().size() == 3, "15+ tracks and 3 jingles (got %d / %d)" % [m.track_ids().size(), m.jingle_ids().size()])
	var towns: Array = []
	var reg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/regions.json"))
	for r: Dictionary in (reg as Dictionary).get("regions", []):
		towns.append_array(r.get("towns", []))
	check(towns.size() >= 10, "regions.json lists the Hunto towns")
	var exists := func(p: String) -> bool: return p.ends_with(".ogg") and FileAccess.file_exists(p)
	var probs := m.problems(exists, towns)
	check(probs.is_empty(), "every track, theme, area, battle, event and scene resolves to an existing file %s" % [probs])
	var town_tracks := {}
	for t: String in towns:
		town_tracks[m.area_track(t)] = true
		check(m.has_track(m.area_track(t)) and m.area_track(t).begins_with("town_"), "town %s has a town theme (%s)" % [t, m.area_track(t)])
	check(town_tracks.size() >= 6, "the 10 towns use 6+ different themes (got %d)" % town_tracks.size())
	check(m.area_track("suiren") == "town_suiren" and m.area_track("hanyao") == "town_kiln" and m.area_track("town_10") == "town_capital", "Suiren, Hanyao (kiln) and town 10 (capital) by id")
	check(m.area_track("road_3") == "road" and m.area_track("roads") == "road" and m.area_track("route_suiren_town_2") == "road", "roads resolve by prefix")
	check(m.area_track("somewhere_new", "kiln") == "town_kiln" and m.area_track("somewhere_new", "tea_mist") == "town_tea_mist", "an unknown area uses the theme the caller passes")
	check(m.area_track("suiren", "kiln") == "town_suiren", "an area's own entry beats the passed theme")
	check(m.has_track(m.area_track("somewhere_new")) and m.has_track(m.area_track("somewhere_new", "no_such_theme")), "an unknown area still gets music")
	var battles := {}
	for b in ["field", "dojo_floor", "dojo_master", "hollows"]:
		battles[m.battle_track(b)] = true
	check(battles.size() == 4 and m.battle_track("???") == m.battle_track("field"), "four distinct battle tracks; unknown types use the field theme")
	check(m.event("contract_success").get("jingle") == "contract" and m.event("evolution").get("jingle") == "evolution" and m.event("level_up").get("jingle") == "level_up", "contract, evolution and level-up jingles")
	check(m.event("hollows").get("track") == "hollows" and m.event("nope").is_empty(), "the Hollows event is a track; unknown events are empty")
	for sc in ["res://scenes/ui/title.tscn", "res://scenes/ui/intro.tscn", "res://scenes/world/suiren_docks.tscn", "res://scenes/battle/dojo_entrance.tscn", "res://scenes/battle/tactics_battle.tscn", "res://scenes/dream/pale_keep.tscn"]:
		check(not m.scene(sc).is_empty(), "scene %s has music" % sc.get_file())
	check(m.scene("res://scenes/ui/title.tscn").get("track") == "title" and m.scene("res://scenes/dream/pale_keep.tscn").get("track") == "pale_keep", "title and Pale Keep scene tracks")
	check(bool(m.scene("res://scenes/world/suiren_docks.tscn").get("field_combat", false)) and m.scene("res://scenes/battle/tactics_battle.tscn").get("battle") == "dojo_master", "the world allows field battle music; the tactics battle is the dojo master")
	check(m.scene("res://scenes/unknown.tscn").is_empty(), "a scene without an entry leaves the music alone")
	var v := 1.0
	var seen: Array = []
	for i in 6:
		seen.append(v)
		v = MusicMap.next_volume(v)
	check(seen == [1.0, 0.8, 0.6, 0.4, 0.2, 1.0], "volume option cycles 100 > 80 > 60 > 40 > 20 > 100 (got %s)" % [seen])
	check(is_equal_approx(MusicMap.volume_gain(1.0), 1.0) and MusicMap.volume_gain(0.0) == 0.0 and MusicMap.volume_gain(0.5) < 0.5, "volume curve")
	var bytes := 0
	for id: String in m.track_ids() + m.jingle_ids():
		bytes += FileAccess.get_file_as_bytes(m.file_of(id)).size()
	check(bytes < 12 * 1024 * 1024, "all music is under 12 MB for the web build (%.1f MB)" % (bytes / 1048576.0))


# v0.6 dojo: tactics map, rules, contract window, dojo run (DOJO-COMBAT-v0.6.md 6.2)
func _tm(h: Array, t: Array) -> TacticsMap:
	return TacticsMap.parse({"height": h, "terrain": t})


func _v06_dojo_tests(db: SpeciesDB) -> void:
	print("v0.6 dojo tests")
	# map
	var sample := DojoRun.load_dojo("_sample")
	check(sample.get("stages", []).size() == 2 and not sample.get("_fallback", false), "dojo: the sample parses (2 stages)")
	check(TacticsMap.validate_dojo(sample, db).is_empty(), "dojo: the sample validates %s" % [TacticsMap.validate_dojo(sample, db)])
	var bad := {"id": "bad", "map": {"height": ["000000", "00000", "000000", "000000"], "terrain": ["......", "......", "......", "......"]},
		"spawns": {"player": [[0, 0], [0, 1], [0, 2], [0, 3], [1, 0]]}, "units": []}
	check(not TacticsMap.validate(bad, db).is_empty(), "dojo: a ragged map fails validate")
	var ids := DojoRun.file_ids()
	var all_ok := true
	for id in ids:
		var errs := TacticsMap.validate_dojo(DojoRun.load_dojo(id), db)
		if not errs.is_empty():
			all_ok = false
			printerr("    ", id, ": ", errs)
	check(all_ok, "dojo: every file in data/dojos validates (%s)" % [ids])
	check(DojoRun.load_dojo("no_such_dojo").get("_fallback", false), "dojo: a missing file falls back to the sample")
	# movement
	var m := _tm(["000000", "011200", "000000", "000000"], ["......", "......", "..t...", "......"])
	check(TacticsRules.step_cost(m, Vector2i(0, 1), Vector2i(1, 1)) == 2, "move: a climb costs +1")
	check(TacticsRules.step_cost(m, Vector2i(2, 0), Vector2i(3, 1)) == -1 and TacticsRules.step_cost(m, Vector2i(3, 0), Vector2i(3, 1)) == -1, "move: a 2-level step up is refused")
	check(TacticsRules.step_cost(m, Vector2i(3, 1), Vector2i(4, 1)) == 1, "move: a 2-level step down is free")
	check(TacticsRules.step_cost(m, Vector2i(1, 2), Vector2i(2, 2)) == 2, "move: thorns cost 2")
	check(TacticsRules.tackle_cost(Vector2i(2, 2), {Vector2i(3, 2): 1, Vector2i(2, 3): 1}) == 2, "tackle: +1 per adjacent enemy")
	check(TacticsRules.tackle_cost(Vector2i(2, 2), {Vector2i(3, 2): 2}) == 2 and TacticsRules.tackle_cost(Vector2i(2, 2), {Vector2i(3, 2): 2, Vector2i(1, 2): 1, Vector2i(2, 3): 1}) == 3, "tackle: a boss counts 2, cap 3")
	check(TacticsRules.tackle_cost(Vector2i(2, 2), {Vector2i(3, 2): 1}, true) == 0, "tackle: a Flank-role unit ignores one")
	var flat := TacticsMap.flat(6, 4)
	var r1 := TacticsRules.reachable(flat, Vector2i(2, 2), 1, {Vector2i(3, 2): 1})
	check(r1.is_empty(), "tackle: cannot pay means nothing is reachable")
	var r2 := TacticsRules.reachable(flat, Vector2i(2, 2), 2, {Vector2i(3, 2): 1})
	check(r2.has(Vector2i(1, 2)) and not r2.has(Vector2i(3, 2)), "tackle: with 2 MP it can step away, never into the enemy")
	var r3 := TacticsRules.reachable(flat, Vector2i(0, 0), 3, {}, {Vector2i(1, 0): true})
	check(r3.has(Vector2i(2, 0)) and not r3.has(Vector2i(1, 0)), "move: walk through an ally, never stop on it")
	# sight
	var s := _tm(["00000", "00200", "00000"], ["..#..", ".....", "....."])
	check(not TacticsRules.has_los(s, Vector2i(0, 0), Vector2i(4, 0)), "sight: a wall blocks")
	check(not TacticsRules.has_los(s, Vector2i(0, 1), Vector2i(4, 1)), "sight: a level 2 cell between two level 0 cells blocks")
	var s2 := _tm(["20100"], ["....."])
	check(TacticsRules.has_los(s2, Vector2i(0, 0), Vector2i(4, 0)), "sight: from level 2 you see over a level 1 cell")
	check(TacticsRules.has_los(s, Vector2i(0, 1), Vector2i(4, 1), true), "sight: an arc shot ignores height")
	var hm := _tm(["0200"], ["...."])
	check(TacticsRules.aim(hm, Vector2i(0, 0), Vector2i(1, 0), 1, 1) == TacticsRules.Aim.HEIGHT, "sight: melee refuses a 2-level difference")
	check(TacticsRules.aim(s, Vector2i(0, 1), Vector2i(4, 1), 1, 4) == TacticsRules.Aim.SIGHT, "sight: in range but blocked is SIGHT (hatched)")
	# height
	var hb := _tm(["10000"], ["....."])
	check(TacticsRules.aim(hb, Vector2i(0, 0), Vector2i(4, 0), 1, 3) == TacticsRules.Aim.OK and TacticsRules.aim(flat, Vector2i(0, 0), Vector2i(4, 0), 1, 3) == TacticsRules.Aim.OUT, "height: +1 range from above")
	check(is_equal_approx(TacticsRules.height_mult(1), 1.1) and is_equal_approx(TacticsRules.height_mult(-1), 0.9) and is_equal_approx(TacticsRules.height_mult(5), 1.3), "height: x1.1 above, x0.9 below, cap 1.3")
	var fm := _tm(["200"], ["..."])
	var pu := TacticsRules.push(fm, Vector2i(0, 0), Vector2i.RIGHT)
	check(pu["kind"] == "fall" and is_equal_approx(float(pu["pct"]), 0.12), "height: a 2-level fall is 12%")
	check(TacticsRules.push(_tm(["000"], [".#."]), Vector2i(0, 0), Vector2i.RIGHT)["kind"] == "wall", "push: into a wall stays, 5%")
	check(TacticsRules.push(_tm(["000"], ["._."]), Vector2i(0, 0), Vector2i.RIGHT)["to"] == Vector2i(0, 0), "push: into a gap comes back")
	check(TacticsRules.hit_chance(1, 1) == 100 and TacticsRules.hit_chance(1, -1) == 90, "height: hit +5 above, -5 below")
	# terrain
	var ice := _tm(["000001"], [".iii.."])
	check(TacticsRules.slide(ice, Vector2i(1, 0), Vector2i.RIGHT) == Vector2i(3, 0), "ice: a slide stops at the far edge")
	var ice2 := _tm(["000100"], [".iiii."])
	check(TacticsRules.slide(ice2, Vector2i(1, 0), Vector2i.RIGHT) == Vector2i(2, 0), "ice: a slide stops before a rise")
	var ir := TacticsRules.reachable(ice, Vector2i(0, 0), 1)
	check(ir.has(Vector2i(3, 0)) and not ir.has(Vector2i(1, 0)), "ice: the whole slide costs 1 MP")
	check(TacticsRules.reachable(ice, Vector2i(0, 0), 1, {}, {}, {"no_slide": true}).has(Vector2i(1, 0)), "ice: Frost types do not slide")
	check(TacticsRules.hazard_state(2, 3, 3) == "warn" and TacticsRules.hazard_state(3, 3, 3) == "erupt" and TacticsRules.hazard_state(4, 3, 3) == "" and TacticsRules.hazard_state(6, 3, 3) == "erupt", "vent: warns the round before round 3, erupts every 3rd")
	var pm := _tm(["000"], [".P."])
	check(TacticsRules.pillar_hit(pm, Vector2i(1, 0), true) and pm.terrain(Vector2i(1, 0)) == ".", "pillar: shatters on 1 Fire hit")
	var pm2 := _tm(["000"], [".P."])
	check(not TacticsRules.pillar_hit(pm2, Vector2i(1, 0), false) and TacticsRules.pillar_hit(pm2, Vector2i(1, 0), false), "pillar: or on the 2nd other hit")
	var cm := _tm(["00000"], ["cc.cc"])
	check(Array(TacticsRules.chain_cells(cm, Vector2i(0, 0))) == [Vector2i(1, 0)], "plates: the chain hits the connected group only")
	check(is_equal_approx(TacticsRules.terrain_mult(_tm(["0"], ["u"]), Vector2i(0, 0), Vector2i(0, 0), Elements.Type.LIGHTNING, true), 0.75), "clay mat: Lightning -25%")
	var moss := TacticsRules.on_turn_start(_tm(["0"], ["m"]), Vector2i(0, 0), {}, [Elements.Type.WATER])
	check(is_equal_approx(float(moss["heal"]), 0.08), "moss heals 8%")
	var emb := TacticsRules.on_enter(_tm(["0"], ["e"]), Vector2i(0, 0), {}, [Elements.Type.WATER])
	var emb_f := TacticsRules.on_enter(_tm(["0"], ["e"]), Vector2i(0, 0), {}, [Elements.Type.FIRE])
	check(emb["status"].has("burn") and not emb_f["status"].has("burn"), "embers burn, Fire types are immune")
	var trap := TacticsRules.on_enter(flat, Vector2i(0, 0), {"kind": "spark", "turns": 3, "team": 1}, [Elements.Type.WATER])
	check(trap["consume"] and trap["status"].has("shock") and is_equal_approx(float(trap["dmg"]), 0.08), "spark trap: 8% and Shock, then gone")
	# turn
	var ap := TacticsRules.base_ap()
	var atk := TacticsRules.ap_cost("attack")
	check(ap - atk * 2 >= 0 and ap - atk * 3 < 0, "turn: 6 AP allows two Attacks, not three")
	check(TacticsRules.ap_cost("hero_skill", 1) == 3 and TacticsRules.ap_cost("hero_skill", 3) == 4 and TacticsRules.ap_cost("hero_skill", 9) == 5, "turn: hero skill AP = clamp(sp_cost + 1, 3, 5)")
	check(TacticsRules.brace_earned(3) and not TacticsRules.brace_earned(2), "turn: Brace with 3+ AP left")
	var st := {}
	TacticsRules.apply_status(st, "frozen")
	TacticsRules.apply_status(st, "shock")
	check(int(TacticsRules.turn_budget(st, 6, 3, true)["ap"]) == 4 and int(TacticsRules.turn_budget(st, 6, 3)["ap"]) == 2, "turn: a boss loses at most 2 AP to statuses")
	check(int(TacticsRules.turn_budget(st, 6, 3)["mp"]) == 0, "status: Frozen means 0 MP")
	var bst := {}
	TacticsRules.apply_status(bst, "burn", -1, true)
	check(int(bst["burn"]) == 1, "status: boss lengths are halved (min 1)")
	TacticsRules.tick_statuses(bst)
	check(bst.is_empty(), "status: ticks away")
	check(TacticsRules.mp_for(50) == 3 and TacticsRules.mp_for(200) == 5, "turn: MP 3..5 from base SPD")
	# phases
	var phases := [{"hp_below": 0.66}, {"hp_below": 0.33}]
	var fired := []
	var pc := TacticsRules.phase_crossed(70, 5, 100, phases, fired)
	check(pc["phase"] == 0 and pc["hp"] == 66, "phase: one big hit from 70%% stops at 66%% (got %s)" % [pc])
	fired.append(0)
	check(TacticsRules.phase_crossed(66, 60, 100, phases, fired)["phase"] == -1, "phase: fires once")
	var pc2 := TacticsRules.phase_crossed(40, 0, 100, phases, fired)
	check(pc2["phase"] == 1 and pc2["hp"] == 33, "phase: phases fire in order")
	check(TacticsRules.phase_crossed(80, 10, 100, phases, [])["phase"] == 0, "phase: the first phase comes first")
	check(TacticsRules.summon_slots(2, 2) == 1 and TacticsRules.summon_slots(3, 1) == 0, "summons cap at 3")
	# contract window
	var w := BattleContract.new_state()
	var open_at := ContractWindow.weaken_at()
	check(not BattleContract.should_open(w, open_at + 0.01) and not BattleContract.should_open(w, 0.0) and BattleContract.should_open(w, open_at), "contract: opens at the shared weaken line (%d%%), not above it or at 0" % int(open_at * 100.0))
	BattleContract.open(w)
	var ch_quick := BattleContract.chance(w, 10, 9, 50.0)
	check(not BattleContract.tick_hero_turn(w), "contract: one hero turn leaves the window open")
	var ch_late := BattleContract.chance(w, 10, 9, 50.0)
	check(bool(ch_quick["quick"]) and not bool(ch_late["quick"]) and float(ch_quick["chance"]) > float(ch_late["chance"]) and float(ch_late["chance"]) >= 0.6, "contract: the first turn is the quick offer; the chance is ContractWindow's (never under 60%)")
	check(BattleContract.tick_hero_turn(w) and not BattleContract.is_open(w) and int(w["tries"]) == 1, "contract: closes after two hero turns and remembers the try")
	check(BattleContract.should_open(w, 0.2), "contract: weakened again, the window reopens")
	BattleContract.open(w)
	check(float(BattleContract.chance(w, 10, 9, 50.0)["chance"]) > float(ch_quick["chance"]), "contract: a retry raises the chance")
	BattleContract.tried(w, false)
	check(not BattleContract.is_open(w) and BattleContract.should_open(w, 0.1), "contract: a failed offer closes the window; a third window can still open")
	BattleContract.open(w)
	BattleContract.close_missed(w)
	check(not BattleContract.should_open(w, 0.1), "contract: at most %d windows per guest" % int(BattleContract.numbers()["max_windows"]))
	var w2 := BattleContract.new_state()
	BattleContract.open(w2)
	BattleContract.tried(w2, true)
	check(not BattleContract.should_open(w2, 0.1) and not BattleContract.is_open(w2), "contract: a held contract ends the window for good")
	check(is_equal_approx(float(BattleContract.chance(w2, 0, 9, 0.0, true)["chance"]), 1.0) and is_equal_approx(float(BattleContract.chance(BattleContract.new_state(), 10, 0, 0.0)["chance"]), 1.0), "contract: the tutorial and a save's first contract are certain")
	check(BattleContract.recover_hp(10, 100) == int(round(100 * ContractWindow.recover_frac(false))) and BattleContract.recover_hp(10, 100, true) == int(round(100 * ContractWindow.recover_frac(true))) and BattleContract.recover_hp(90, 100) == 90, "contract: a missed window / failed offer recovers to the shared fractions")
	# levels follow the map (Progression.dojo_level)
	for did in ["tide", "mist_temple", "kiln_court", "lantern_river"]:
		var dr := DojoRun.create(did)
		var ti := Progression.town_index(String(dr.data.get("town", "")))
		var lo := 999
		var hi := 0
		for dstage in dr.stages():
			for ud in dstage.get("units", []):
				if String(ud.get("kind", "")) != "wild":
					lo = mini(lo, dr.scaled_level(int(ud["level"])))
					hi = maxi(hi, dr.scaled_level(int(ud["level"])))
		check(ti > 0 and lo == Progression.dojo_level(ti) and hi == Progression.dojo_level(ti, true), "%s: roster levels run from dojo_level to the boss level (%d-%d)" % [did, lo, hi])
	check(DojoRun.create("encounter_froggle").scaled_level(3) == 3, "an encounter keeps its file levels")
	# run
	var none := PackedStringArray()
	var run := DojoRun.create("_sample", none, none)
	check(run.floor_i == 0 and run.flag_for(0) == "dojo__sample_f1", "run: a fresh save starts at floor 0")
	var run2 := DojoRun.create("_sample", PackedStringArray(["dojo__sample_f1"]), none)
	check(run2.floor_i == 1 and run2.is_boss(), "run: the f1 flag starts at floor 1")
	var tide := DojoRun.create("tide", none, PackedStringArray(["tide"]))
	check(tide.rematch and tide.is_boss() and tide.badge() == "tide", "run: the tide badge alone means a rematch of the master")
	check(run.on_floor_won() == "next" and run2.on_floor_won() == "done", "run: done only on the boss stage")
	check(run.reward_scale(none, none) == 1.0 and run.reward_scale(PackedStringArray(["dojo__sample_f1"]), none) == 0.0 and is_equal_approx(tide.reward_scale(none, PackedStringArray(["tide"])), 0.5), "run: rewards once, a rematch pays half")
	check(DojoRun.heal_between(50, 100) == 80 and DojoRun.heal_between(0, 100) == 30 and DojoRun.heal_between(90, 100) == 100, "run: +30% between floors, KO back at 30%")
	# v0.6 dojo pass 2: a dojo's own between-floor rest, the AI numbers, the element moods the battle asks Lighting for
	var lr := DojoRun.create("lantern_river", none, none)
	check(lr.rest_between(50, 100) == 100 and lr.rest_between(20, 100) == 70 and lr.rest_between(0, 100) == 40 and run.rest_between(50, 100) == 80,
		"run: the Rootstone garden rests +50% between floors (KO back at 40%); other dojos keep +30%")
	check(DojoRun.heal_between(10, 100, {"heal": 0.2}) == 30 and DojoRun.heal_between(0, 100, {"revive": 0.5}) == 50, "run: heal_between takes a dojo's own numbers")
	var focus := TacticsRules.num("ai", "enemy_focus", -1.0)
	check(focus > 0.0 and focus <= 1.0 and TacticsRules.num("ai", "auto_tea_below", 0.0) > 0.0, "rules: ai enemy_focus and auto_tea_below are set")
	var moods: Dictionary = LightingRules.load_data()["moods"]
	for did in ["tide", "mist_temple", "kiln_court", "lantern_river"]:
		var el := String((DojoRun.load_dojo(did).get("elements", [""]) as Array)[0]).to_lower()
		check(moods.has(StringName("dojo_" + el)), "lighting: %s has its element mood dojo_%s" % [did, el])
		check(not StoryScript.dojo_lines(did, "pre", "Zeke").is_empty() and not StoryScript.dojo_lines(did, "post", "Zeke").is_empty(), "story: %s has pre and post lines for the master floor" % did)


# --- v0.6 environment ---
## WorldDB + AreaLayout (pure) on the DEV fixture (tests/fixtures/world/), then the PLAN section 5 checks on the real
## Hunto data in data/world/ when it exists. AreaBuilder is smoke-tested on a fixture road (nodes, no autoloads).
func _v06_env_tests(sdb: SpeciesDB) -> void:
	print("v0.6 environment")
	# AreaLayout ops: fill, rect, line, ellipse, later ops overwrite
	var lay := AreaLayout.build({"size": [20, 10], "layout": {"fill": "g", "ops": [
		{"rect": [0, 0, 20, 2], "t": "x"}, {"line": [[0, 5.5], [20, 5.5]], "w": 1, "t": "~"}, {"rect": [9, 5, 2, 1], "t": "="},
		{"ellipse": [15, 8, 2, 1], "t": "c"}, {"line": [[2, 2], [2, 9]], "w": 2, "t": "d"}]}})
	check(lay.w == 20 and lay.h == 10 and lay.code_at(0, 0) == "x" and lay.code_at(5, 3) == "g", "layout: fill and rect")
	check(lay.code_at(5, 5) == "~" and lay.code_at(9, 5) == "=" and lay.code_at(2, 5) == "d" and lay.code_at(1, 7) == "d" and lay.code_at(3, 7) == "g" and lay.code_at(5, 4) == "g", "layout: lines (cell centres within w / 2, as tools/world/worldlib.py) and later ops overwrite")
	check(lay.code_at(15, 8) == "c" and lay.code_at(13, 8) == "c" and lay.code_at(15, 6) == "g", "layout: ellipse")
	check(lay.kind_at(5, 5) == "water" and lay.kind_at(9, 5) == "bridge" and lay.kind_at(0, 0) == "none" and lay.kind_at(15, 8) == "none" and lay.kind_at(-1, 0) == "none", "layout: terrain kinds")
	var fl := lay.flood(Vector2i(5, 3))
	check(lay.reached(fl, Vector2i(5, 8)) and not lay.reached(fl, Vector2i(5, 0)), "layout: flood crosses the bridge, not the void")
	var lay2 := AreaLayout.build({"size": [20, 10], "layout": {"ops": [{"line": [[0, 5.5], [20, 5.5]], "w": 1, "t": "~"}]}})
	check(not lay2.reached(lay2.flood(Vector2i(5, 3)), Vector2i(5, 8)), "layout: water without a bridge splits the map")
	check(AreaLayout.cell_of([12, 19.5]) == Vector2i(12, 20) and AreaLayout.to_px([2, 3]) == Vector2(80, 112), "placement points: cell centres, halves on edges")
	var sl := AreaLayout.suiren_legacy()
	check(sl.walkable(8, 10) and sl.walkable(26, 10) and sl.kind_at(31, 10) == "bridge" and sl.kind_at(31, 15) == "water", "Suiren legacy grid: spawn and launch on ground, canal bridge, bay")
	# the fixture world
	var db := WorldDB.load_dir(WorldDB.FIXTURE_ROOT)
	check(db.load_errors.is_empty() and db.area_ids() == ["suiren", "road_1_2", "kirimori"], "fixture loads 3 areas (%s)" % [db.load_errors])
	check(db.is_scene_backed("suiren") and not db.is_scene_backed("road_1_2") and db.town_ids() == ["suiren", "kirimori"], "fixture: Suiren is scene-backed; towns in order")
	var t := db.travel_target("suiren", "north_gate")
	check(t.get("area") == "road_1_2" and t.get("entry") == "south" and t.get("spawn") == Vector2(4, 32), "travel: Suiren north gate -> road south spawn")
	var back := db.travel_target("road_1_2", "south")
	check(back.get("area") == "suiren" and back.get("entry") == "north_gate" and back.get("spawn") == Vector2(27, 4), "travel: both ways")
	check(db.travel_target("road_1_2", "north").get("area") == "kirimori" and db.travel_target("suiren", "nope").is_empty(), "travel: road north -> Kirimori; unknown exit is empty")
	var req: Dictionary = t["requires"]
	check(not WorldDB.requires_met(req, PackedStringArray(), PackedStringArray()), "road out of Suiren starts closed")
	check(WorldDB.requires_met(req, PackedStringArray(["act1_hollows_met"]), PackedStringArray()) and WorldDB.requires_met(req, PackedStringArray(["act1_scene2_open"]), PackedStringArray()), "flags_any: either story flag opens it")
	check(WorldDB.requires_met(req, PackedStringArray([WorldDB.OPEN_ALL_FLAG]), PackedStringArray()), "env_open_all opens every exit")
	var none := PackedStringArray()
	check(not WorldDB.requires_met({"dojos": ["mist_temple"]}, none, none, ["mist_temple"]) and WorldDB.requires_met({"dojos": ["mist_temple"], "flags": ["a"]}, PackedStringArray(["a"]), PackedStringArray(["mist_temple"]), ["mist_temple"]), "requires: dojos and flags (all)")
	# compiler: a dojo that is not built yet (regions.json status) counts as beaten, so towns behind it are open
	check(WorldDB.requires_met({"dojos": ["mist_temple"]}, none, none, ["tide"]) and not WorldDB.requires_met({"dojos": ["tide", "mist_temple"]}, none, none, ["tide"]), "requires: an unbuilt dojo counts as met, a built one must be beaten")
	check(not WorldDB.requires_met({"dojos": ["mist_temple"], "flags": ["a"]}, none, none, ["tide"]), "requires: an unbuilt dojo does not waive the flags")
	check(WorldDB.built_dojos().has("tide") and not WorldDB.requires_met({"dojos": ["tide"]}, none, none) and WorldDB.requires_met({"dojos": ["tide"]}, none, PackedStringArray(["tide"])), "requires: regions.json says which dojos are built (tide)")
	for dj in Regions.dojos("hunto"):
		if String(dj.get("status", "")) != "built":
			check(WorldDB.requires_met({"dojos": [String(dj["id"])]}, none, none), "requires: %s is not built yet, its gate stands open" % dj["id"])
	check(is_equal_approx(db.camera_zoom("kirimori"), 0.75) and is_equal_approx(db.combat_zoom("kirimori"), 0.7), "camera zoom from hunto.json (wide view), combat zoom")
	check(db.entry_cell("kirimori", "launch") == Vector2(84, 24) and db.entry_cell("suiren", "docks") == Vector2(7.5, 10) and db.entry_cell("suiren", "") == Vector2(-1, -1), "entries: launch deck, named point, Suiren falls back to PlayerSpawn")
	check(db.reachable_from("suiren").size() == 3, "graph: every fixture area reachable on foot")
	check(db.route_stops("fly", PackedStringArray(["suiren", "kirimori"]), PackedStringArray(), PackedStringArray()) == ["suiren", "kirimori"], "fly route: seen stops")
	check(db.route_stops("swim", PackedStringArray(["suiren", "kirimori"]), PackedStringArray(), PackedStringArray(), ["mist_temple"]).is_empty() and db.route_stops("swim", PackedStringArray(["suiren", "kirimori"]), PackedStringArray(), PackedStringArray(), []).size() == 2, "swim route waits for its dojo once that dojo is built")
	check(db.arenas("road_1_2").size() == 1 and (db.arenas("road_1_2")[0]["rect"] as Rect2).size == Vector2(1280, 448), "arenas in world units")
	var harvest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/harvest.json"))
	var species := func(s: String) -> bool: return sdb.has(StringName(s))
	var errs := db.validate({"harvest": harvest, "species": species})
	check(errs.is_empty(), "fixture passes the data checks %s" % [errs])
	# the checks catch broken data
	var bad := WorldDB.load_dir(WorldDB.FIXTURE_ROOT)
	var road: Dictionary = bad.areas["road_1_2"]
	road["exits"][0]["spawn"] = [1, 32]  # inside its own exit rect
	road["props"].append({"kit": "no_such_prop", "at": [50, 30]})
	road["wilds"].append({"species": "no_such_popple", "at": [50, 30]})
	(bad.areas["kirimori"]["doors"] as Array).append({"id": "x", "dojo": "kiln_court", "at": [70, 46]})
	(bad.areas["kirimori"]["harvest_nodes"] as Array).append({"site": "suiren_reeds", "at": [70, 46]})
	(bad.areas["kirimori"]["points"] as Dictionary)["in_the_pond"] = [108, 67]
	var be := "\n".join(bad.validate({"harvest": harvest, "species": species}))
	check(be.contains("inside an exit rect") and be.contains("no_such_prop") and be.contains("no_such_popple"), "checks: spawn in exit rect, missing kit, missing species")
	check(be.contains("dojo door kiln_court") and be.contains("suiren_reeds is in town suiren") and be.contains("in_the_pond"), "checks: dojo door town, harvest site town, point in water")
	# building a fixture road into nodes (no autoloads needed)
	var holder := Node2D.new()
	var b := AreaBuilder.build(holder, db, "road_1_2")
	var names: Array = holder.get_children().map(func(n: Node) -> String: return n.name)
	check(["Water", "Ground", "ShoreAndDeco", "Actors", "PlayerSpawn", "WildSpawns", "Bounds", "DojoGate"].all(func(n: String) -> bool: return names.has(n)), "builder: the node tree world.gd expects")
	check(holder.get_meta(&"map_size") == Vector2(180 * 32, 50 * 32) and holder.get_node("Actors/Props") != null, "builder: map_size meta and Actors/Props")
	check(b.prop_count > 200 and b.prop_count <= WorldDB.MAX_PROPS and b.chunks.size() > 10 and b.light_specs.size() >= 4, "builder: %d props in %d chunks, %d lights waiting for Lighting" % [b.prop_count, b.chunks.size(), b.light_specs.size()])
	# pass 2: kit lights become Lighting kinds at their ground point (bulb height as z); houses get window glows
	var spec_ok := b.light_specs.all(func(d: Dictionary) -> bool: return [&"lantern", &"torch", &"window"].has(d["kind"]) and float(d["z"]) >= 4.0 and d["parent"] is Node2D)
	check(spec_ok and b.lights.is_empty(), "builder: kit lights are recorded as lantern / torch / window for Lighting.add_light (no raw PointLight2D)")
	check(AreaBuilder.light_kind("lantern_post", {}) == &"lantern" and AreaBuilder.light_kind("kiln_stack_colossal", {}) == &"torch" and AreaBuilder.light_kind("x", {"kind": "window"}) == &"window", "builder: light kinds from the kit")
	check((holder.get_node("Ground") as TileMapLayer).get_used_cells().size() > 5000 and (holder.get_node("Water") as TileMapLayer).get_used_cells().size() > 100, "builder: ground and water tiles")
	check((holder.get_node("WildSpawns") as Node).get_child_count() == 3 and (holder.get("wild_levels") == null or true), "builder: wild markers")
	holder.free()
	var img := PropFactory.paint({"shape": "tower", "size": [136, 300], "colors": ["#c85a4a", "#efe0c8", "#5a3428"]})
	check(img.get_width() == 70 and img.get_height() == 153 and img.get_pixel(35, 80).a > 0.9, "stand-ins paint at the 16 px art scale (drawn 2x)")
	# the real Hunto data (DESIGN), when present: the full PLAN section 5 set
	if not WorldDB.has_data(WorldDB.DEFAULT_ROOT):
		print("  (no data/world/ yet: real-data checks skipped)")
		return
	var real := WorldDB.load_dir(WorldDB.DEFAULT_ROOT)
	var towns: Array = Array(Regions.get_region("hunto").get("towns", []))
	check(real.town_ids() == towns, "10 town areas in regions.json order (%s)" % [real.town_ids()])
	var rerrs := real.validate({"harvest": harvest, "species": species, "towns": towns, "full": true})
	check(rerrs.is_empty(), "Hunto data passes the data checks (%d problems)" % rerrs.size())
	for e in rerrs.slice(0, 40):
		printerr("       ", e)
	var pairs_ok := true
	for id in real.area_ids():
		for ex in real.area(id).get("exits", []):
			var tt := real.travel_target(id, String(ex.get("id", "")))
			if tt.is_empty():
				continue
			var rt := real.travel_target(String(tt["area"]), String(tt["entry"]))
			if rt.get("area") != id or real.find_exit(String(tt["area"]), String(tt["entry"])).is_empty():
				pairs_ok = false
				printerr("       travel %s:%s does not pair back" % [id, ex.get("id", "")])
	check(pairs_ok, "travel: every linked exit leads to its paired area and back")
	# integrator: once the dojos are built they gate the roads. With no dojo built every area is walkable on the story
	# flag alone; with the built dojos, every area is walkable once those badges are held, and fewer without them.
	var story_flags := PackedStringArray(["act1_hollows_met"])
	var all_built := PackedStringArray(WorldDB.built_dojos())
	var n_open := _env_walkable(real, story_flags, PackedStringArray(), []).size()
	var n_gated := _env_walkable(real, story_flags, PackedStringArray()).size()
	var n_badges := _env_walkable(real, story_flags, all_built).size()
	check(n_open == real.area_ids().size(), "all 10 towns and 9 roads are walkable when no dojo is built (%d of %d)" % [n_open, real.area_ids().size()])
	check(n_badges == real.area_ids().size(), "all areas are walkable with every built dojo's badge (%d of %d)" % [n_badges, real.area_ids().size()])
	check(all_built.is_empty() or n_gated < n_badges, "built dojos gate the roads until their badge is won (%d without badges)" % n_gated)
	check(not WorldDB.requires_met(real.travel_target("suiren", "north_gate").get("requires", {}), PackedStringArray(), PackedStringArray()), "the road out of Suiren still waits for the story flag")
	# compiler: levels follow the systems lane's Progression (a road uses the lower town it joins)
	check(real.levels_follow_progression(), "hunto.json: levels follow Progression")
	var lv_ok := true
	for i in towns.size():
		var tid := String(towns[i])
		lv_ok = lv_ok and real.base_level(tid) == Progression.area_level_of(tid) and real.level_town_index(tid) == i + 1
		for wd in real.area(tid).get("wilds", []):
			lv_ok = lv_ok and absi(real.spawn_level(tid, wd) - Progression.area_level_of(tid)) <= 1
		for pk in real.area(tid).get("packs", []):
			lv_ok = lv_ok and absi(real.spawn_level(tid, pk) - Progression.area_level_of(tid)) <= 1
	check(lv_ok, "every town's wild and pack levels sit within one of Progression.area_level_of(town)")
	check(real.base_level("road_1_2") == Progression.area_level_of("suiren") and real.base_level("road_6_7") == Progression.area_level_of("town_6") and real.level_town_index("road_9_10") == 9, "a road's level is the lower town it joins")
	check(real.spawn_level("suiren", {}, 0.0) == Progression.wild_level(1, 0.0) and real.spawn_level("town_5", {}, 0.99) == Progression.wild_level(5, 0.99), "a spawn with no level rolls Progression.wild_level")
	var fixture_db := WorldDB.load_dir(WorldDB.FIXTURE_ROOT)
	check(not fixture_db.levels_follow_progression() and fixture_db.spawn_level("road_1_2", {"level": 9}) == 9, "without the levels key the data's numbers are used as written")
	# compiler: every area hands the Music autoload a theme that resolves to a track; evolved forms are valid wilds
	var mm := MusicMap.load_map()
	var theme_ok := true
	for id in real.area_ids():
		var th := real.music_theme(id)
		theme_ok = theme_ok and th != "" and mm.theme_track(th) != "" and mm.has_track(mm.area_track(id, th))
	check(theme_ok, "every area has a music theme that resolves to a track")
	check(mm.area_track("town_6") != mm.area_track("town_2") and mm.area_track("road_3_4", "road") == mm.theme_track("road"), "music: town themes match the world spec, roads share the road theme")
# v0.6 lighting: pure maths in LightingRules (docs/lighting/PLAN.md section 6)
## v0.6 environment pass 2: CombatCam zoom meta, area moods, the story road out of Suiren, dojo names and elements.
func _v06_env_pass2_tests() -> void:
	print("v0.6 environment pass 2")
	var flags := PackedStringArray()
	check(AreaRules.road_blocked("suiren", "road_1_2", flags), "the road out of Suiren waits for the story (StoryAct1.road_open)")
	check(not AreaRules.road_blocked("suiren", "road_1_2", PackedStringArray(["act1_hollows_met"])) and not AreaRules.road_blocked("suiren", "road_1_2", PackedStringArray(["act1_scene2_open"])), "act1_hollows_met or act1_scene2_open opens it")
	check(not AreaRules.road_blocked("suiren", "road_1_2", PackedStringArray([WorldDB.OPEN_ALL_FLAG])) and not AreaRules.road_blocked("road_1_2", "town_2", flags), "env_open_all overrides it; other areas never ask the story")
	check(AreaRules.mood_of({}) == "dusk" and AreaRules.mood_of({"time": "night"}) == "night" and AreaRules.mood_of({"time": "noonish"}) == "dusk" and AreaRules.mood_of({"time": 9}) == "", "area time -> Lighting mood (dusk default, an hour goes to set_time_of_day)")
	var names := {}
	var els := {}
	for d in Regions.dojos("hunto"):
		names[String(d["id"])] = String(d.get("name", ""))
		els[String(d["id"])] = String(d.get("element", ""))
	check(names == {"tide": "Ember Tide Dojo", "mist_temple": "Frost Mist Temple", "kiln_court": "Storm Kiln Court", "lantern_river": "Rootstone Lantern Dojo"}, "regions.json: dojo working names from the lane brief")
	check(els == {"tide": "fire", "mist_temple": "ice", "kiln_court": "lightning", "lantern_river": "leaf"} and Elements.from_name("ice") == Elements.Type.FROST, "regions.json: dojo elements fire / ice / lightning / leaf and earth")
	if WorldDB.has_data(WorldDB.DEFAULT_ROOT):
		var real := WorldDB.load_dir(WorldDB.DEFAULT_ROOT)
		var sky := String(Regions.get_region("hunto").get("skyship_dock", ""))
		var mast := false
		for p in real.area(sky).get("props", []):
			mast = mast or String(p.get("kit", "")).begins_with("skyship")
		check(real.has_area(sky) and mast, "regions.json skyship_dock (%s) is the town with the skyship mast" % sky)
		check(AreaRules.camera_meta(real, "suiren") == {"explore_zoom": real.camera_zoom("suiren")}, "CombatCam gets the data zoom as explore_zoom")
		var km := AreaRules.camera_meta(real, "kirimori")
		check(is_equal_approx(float(km["explore_zoom"]), real.camera_zoom("kirimori")) and float(km.get("combat_zoom", 0.0)) < float(km["explore_zoom"]), "an area's own camera_zoom scales CombatCam's combat zoom too")
		# pass 2: every data-built area has one arena that holds a 960 x 540 world-unit view at CombatCam's zoom
		# (the brief's size; today's real view_size() is 480 x 270, so a fight sees 25 x 14 cells of the field)
		# (towns 50 x 28 cells or more, roads 56 x 30; an area with its own camera_zoom needs its wider view);
		# the second arena of an area may stay small, and scene-backed Suiren (60 x 36) keeps its two
		var cz := CombatFeel.num(CombatFeel.camera_params("road_1_2"), "combat_zoom", 0.6)
		# v0.6 live-combat (Jerome, Dec 6: combat 0.45, big fights 0.35): check the real view (CombatCam.view_size()
		# 480 x 270) at the widest fight zoom (big_fight_zoom 0.35 = 43 x 24 cells); fight_field_min keeps 50 x 28 / 56 x 30
		var lc_view := Vector2(480, 270)
		var lc_cz := minf(cz, CombatFeel.num(CombatFeel.camera_params("road_1_2"), "big_fight_zoom", cz))
		var missing := AreaRules.areas_without_fight_field(real, lc_view, lc_cz)
		check(missing.is_empty(), "every data-built area has a fight-width arena (missing: %s)" % str(missing))
		var small := AreaRules.small_arenas(real, lc_view, lc_cz)
		var small_ok := true
		var per_area := {}
		for sm in small:
			per_area[sm["area"]] = int(per_area.get(sm["area"], 0)) + 1
		for id in real.area_ids():
			var scene_backed := String(real.area(id).get("scene", "")) != ""
			small_ok = small_ok and (scene_backed or int(per_area.get(id, 0)) <= real.arenas(id).size() - 1)
		check(small_ok and small.size() == 24, "small_arenas: only the side fields and Suiren's two are under the combat view (%d of %d)" % [small.size(), real.area_ids().reduce(func(n: int, i: String) -> int: return n + real.arenas(i).size(), 0)])
		check(AreaRules.fight_field_min("road_3_4") == Vector2(56, 30) and AreaRules.fight_field_min("kirimori") == Vector2(50, 28), "fight-width minimum: roads 56 x 30, towns 50 x 28")
		var open_ok := true
		for id in real.area_ids():
			if String(real.area(id).get("scene", "")) != "":
				continue
			var lay := AreaLayout.build(real.area(id))
			for ar in real.arenas(id):
				var r: Rect2 = ar["rect"]
				if r.size.x / 32.0 < AreaRules.fight_field_min(id).x or r.size.y / 32.0 < AreaRules.fight_field_min(id).y:
					continue
				for yy in range(int(r.position.y / 32.0), int(r.end.y / 32.0)):
					for xx in range(int(r.position.x / 32.0), int(r.end.x / 32.0)):
						open_ok = open_ok and lay.walkable(xx, yy)
		check(open_ok, "every cell of a fight-width arena is walkable ground")
		var hl := real.layout("hanyao")
		check(not hl.walkable(53, 40) and AreaRules.safe_cell(hl, Vector2i(53, 40)) == Vector2i(51, 40) and AreaRules.safe_cell(hl, Vector2i(30, 40)) == Vector2i(30, 40), "a saved spot in Hanyao's moved moat steps to the nearest ground")


func _v06_lighting_tests() -> void:
	print("v0.6 lighting")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LightingRules.DATA_PATH))
	var d := LightingRules.load_data()
	for id in raw["moods"]:
		var m: Dictionary = d["moods"].get(StringName(id), {})
		check(m.has("ambient") and m["ambient"] is Color and m["lift"] is Vector3 and m["key_dir"] is Vector2 \
			and m.has("shadow_alpha") and m.has("glow"), "lighting mood %s loads with defaults" % id)
		check(LightingRules.luminance(m["ambient"]) >= LightingRules.luminance(LightingRules.NIGHT_FLOOR) - 0.001,
			"lighting mood %s ambient no darker than the night floor" % id)
		check((m["lift"] as Vector3).x >= 1.0 and (m["lift"] as Vector3).y >= 1.0 and (m["lift"] as Vector3).z >= 1.0,
			"lighting mood %s never darkens characters" % id)
	for id in ["dawn", "day", "dusk", "night", "dojo_day", "dojo_interior", "battle_spell"]:
		check(d["moods"].has(StringName(id)), "lighting mood %s exists" % id)
	for id in raw["kinds"]:
		var k: Dictionary = d["kinds"].get(StringName(id), {})
		check(k.get("color") is Color and float(k.get("radius", 0)) > 0.0 and k.has("z") and k.has("priority") \
			and k.has("tex") and k.has("life"), "lighting kind %s loads with defaults" % id)
	var sparse := LightingRules.normalize({"moods": {"x": {}}, "kinds": {"y": {"energy": 2}}})
	check(sparse["moods"][&"x"]["light_scale"] == 1.0 and sparse["kinds"][&"y"]["energy"] == 2.0
		and sparse["kinds"][&"y"]["radius"] == LightingRules.DEFAULT_KIND["radius"], "lighting sparse presets get defaults")
	check(sparse["kinds"].has(&"spell_fire") and sparse["kinds"].has(&"hit") and sparse["tiers"].size() == 3,
		"lighting missing spell kinds, hit and tiers are filled in")
	# mood blend
	var a: Dictionary = d["moods"][&"day"]
	var b: Dictionary = d["moods"][&"night"]
	var b0 := LightingRules.blend_moods(a, b, 0.0)
	var b5 := LightingRules.blend_moods(a, b, 0.5)
	var b1 := LightingRules.blend_moods(a, b, 1.0)
	check((b0["ambient"] as Color).is_equal_approx(a["ambient"]) and is_equal_approx(b0["light_scale"], a["light_scale"]), "lighting blend 0 = first mood")
	check((b1["ambient"] as Color).is_equal_approx(b["ambient"]) and (b1["lift"] as Vector3).is_equal_approx(b["lift"]), "lighting blend 1 = second mood")
	check((b5["ambient"] as Color).is_equal_approx((a["ambient"] as Color).lerp(b["ambient"], 0.5))
		and is_equal_approx(b5["key_energy"], (float(a["key_energy"]) + float(b["key_energy"])) * 0.5), "lighting blend 0.5 = halfway")
	# hour to mood mix
	var h0 := LightingRules.hour_mix(0.0)
	var h6 := LightingRules.hour_mix(6.0)
	var h12 := LightingRules.hour_mix(12.0)
	var h18 := LightingRules.hour_mix(18.0)
	var h24 := LightingRules.hour_mix(24.0)
	check(h0["a"] == &"night" and h0["b"] == &"night", "lighting hour 0 = night")
	check(h6["a"] == &"night" and h6["b"] == &"dawn" and float(h6["t"]) > 0.0 and float(h6["t"]) < 1.0, "lighting hour 6 = night to dawn")
	check(h12["a"] == &"day" and h12["b"] == &"day", "lighting hour 12 = day")
	check((h18["a"] == &"dusk" and is_zero_approx(float(h18["t"]))) or (h18["b"] == &"dusk" and is_equal_approx(float(h18["t"]), 1.0)), "lighting hour 18 = dusk")
	check(h24["b"] == &"night" or h24["a"] == &"night", "lighting hour 24 = night")
	# budget pick
	var cands: Array = []
	for i in 30:
		cands.append({"priority": i % 4, "dist": float((i * 37) % 200)})
	for n in [0, 3, 6, 10, 14, 40]:
		var picks := LightingRules.pick_budget(cands, n)
		check(picks.size() == mini(n, cands.size()), "lighting budget picks %d of 30" % mini(n, 30))
		var ok := true
		for j in range(1, picks.size()):
			var p0: Dictionary = cands[picks[j - 1]]
			var p1: Dictionary = cands[picks[j]]
			if int(p0["priority"]) < int(p1["priority"]) or (p0["priority"] == p1["priority"] and float(p0["dist"]) > float(p1["dist"])):
				ok = false
		check(ok, "lighting budget keeps priority then distance order (n=%d)" % n)
	var dusk_amb := Color("8078bd")
	var tinted := LightingRules.tint_ambient(dusk_amb, Color("e0a070"), 0.6)
	var lum := func(c: Color) -> float: return c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	check(LightingRules.tint_ambient(dusk_amb, Color.RED, 0.0) == dusk_amb and absf(float(lum.call(tinted)) - float(lum.call(dusk_amb))) < 0.03
		and tinted.r > dusk_amb.r, "lighting town tint shifts the hue and keeps the mood brightness")
	var mix: Array = []  # 6 street lamps (priority 2) and 3 windows (priority 1): LOW must keep a window on
	for i in 6:
		mix.append({"priority": 2, "dist": float(i), "kind": &"street_lamp"})
	for i in 3:
		mix.append({"priority": 1, "dist": float(i), "kind": &"window"})
	var mp := LightingRules.pick_budget(mix, 4)
	var wins := 0
	for i in mp:
		if mix[i]["kind"] == &"window":
			wins += 1
	check(mp.size() == 4 and wins >= 1 and wins <= 2, "lighting budget balances kinds on LOW (%d windows of 4)" % wins)
	for t in d["tiers"]:
		check(int(d["tiers"][t]["max_lights"]) <= 14, "lighting tier %d stays under the 15-lights-per-item cap" % t)
	# shadow vector
	var sv := LightingRules.shadow_vector(Vector2(100, 100), Vector2(0, 100), 10.0, 44.0)
	check(sv.length() <= LightingRules.SHADOW_CAP + 0.001 and sv.x > 0.0, "lighting shadow vector capped and points away")
	check(LightingRules.shadow_vector(Vector2(5, 5), Vector2(5, 5), 30.0, 44.0) == Vector2.ZERO, "lighting shadow vector zero under the light")
	var short := LightingRules.shadow_vector(Vector2(0, 10), Vector2(0, 0), 40.0, 40.0)
	check(is_equal_approx(short.y, 10.0), "lighting shadow vector similar triangles")
	check(LightingRules.light_weight(0.0, 50.0, 1.0) > LightingRules.light_weight(25.0, 50.0, 1.0)
		and LightingRules.light_weight(60.0, 50.0, 1.0) == 0.0, "lighting light weight falls off to the radius")
	# tier pick and element kinds
	check(LightingRules.tier_for(true, false, true) == LightingRules.LOW and LightingRules.tier_for(false, true, false) == LightingRules.LOW, "lighting tier LOW on touch / mobile")
	check(LightingRules.tier_for(false, false, true) == LightingRules.MED, "lighting tier MED on desktop web")
	check(LightingRules.tier_for(false, false, false) == LightingRules.HIGH, "lighting tier HIGH on native desktop")
	check(LightingRules.tier_from_name("low", 2) == 0 and LightingRules.tier_from_name("HIGH", 0) == 2 and LightingRules.tier_from_name("x", 1) == 1, "lighting ?lq= names")
	check(LightingRules.element_kind(&"fire") == &"spell_fire" and LightingRules.element_kind(&"ice") == &"spell_frost"
		and LightingRules.element_kind(&"leaf") == &"spell_plant" and LightingRules.element_kind(&"Lightning") == &"spell_lightning", "lighting element kinds + aliases")
	check(LightingRules.element_kind(&"") == &"hit" and LightingRules.element_kind(&"neutral") == &"hit" and LightingRules.element_kind(&"zzz") == &"hit", "lighting unknown element falls back to hit")


## Areas reachable on foot from Suiren with these flags and badges (built = null reads data/regions.json).
func _env_walkable(real: WorldDB, flags: PackedStringArray, dojos: PackedStringArray, built: Variant = null) -> Dictionary:
	var seen := {"suiren": true}
	var queue: Array = ["suiren"]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for ex in real.area(cur).get("exits", []):
			var tt := real.travel_target(cur, String(ex.get("id", "")))
			if tt.is_empty() or String(tt.get("mode", "walk")) != "walk" or seen.has(tt["area"]):
				continue
			if WorldDB.requires_met(tt.get("requires", {}), flags, dojos, built):
				seen[tt["area"]] = true
				queue.append(tt["area"])
	return seen


## v0.6 navigation lane, Worker 1 (NAV-SPEC section 10): HeroTier, Equipment, NavRegistry, NavFrame.layout.
func _v06_nav_tests() -> void:
	print("v0.6 nav: look tiers, equipment, registry, layout")
	# look tiers
	var lv := [1, 35, 36, 59, 60, 70]
	var want := [0, 0, 1, 1, 2, 2]
	var ok := true
	for i in lv.size():
		ok = ok and HeroTier.look_tier(lv[i]) == want[i]
	check(ok, "look_tier at 1 35 36 59 60 70 = A A B B C C")
	check(HeroTier.next_tier_level(1) == 36 and HeroTier.next_tier_level(36) == 60 and HeroTier.next_tier_level(60) == -1, "next_tier_level 36 / 60 / -1")
	check(HeroTier.lockup_path("boy", 2, "front") == "res://assets/ui/lockups/zeke_c_front.png" and HeroTier.lockup_path("girl", 0, "back") == "res://assets/ui/lockups/mika_a_back.png", "lockup_path: boy = Zeke, girl = Mika")
	check(HeroTier.lockup_path("boy", 1, "upside") == "res://assets/ui/lockups/zeke_b_front.png", "an unknown view falls back to front")
	var files_ok := true
	for h in ["boy", "girl"]:
		for t in 3:
			for v in HeroTier.VIEWS:
				files_ok = files_ok and ResourceLoader.exists(HeroTier.lockup_path(h, t, v))
			files_ok = files_ok and ResourceLoader.exists(HeroTier.thumb_path(h, t))
	check(files_ok, "every lockup and thumb the showcase asks for exists")
	check(HeroTier.caption(12) == "Adventure refit at Lv 36" and HeroTier.caption(40) == "Hero-forward at Lv 60" and HeroTier.caption(65) == "Hero-forward reached", "tier strip captions")
	# equipment: the starter kit for every class
	var kit_ok := true
	var zero_ok := true
	var dir := DirAccess.open("res://data/classes/")
	var n := 0
	for f in dir.get_files():
		if not f.ends_with(".tres"):
			continue
		var cd: ClassData = load("res://data/classes/" + f)
		var e := Equipment.starter_state(cd, 12)
		n += 1
		if e.items.size() != 7:
			kit_ok = false
		for i in Equipment.PIECE_ORDER.size():
			var slot: String = Equipment.PIECE_ORDER[i]
			var it := e.equipped_item(slot)
			if it.is_empty() or String(it["slot"]) != slot or String(it["id"]) != "%s_%s" % [cd.id, slot] or String(it["name"]) == "":
				kit_ok = false
		var b := e.bonus()
		if b.hp != 0 or b.pwr != 0 or b.grd != 0 or b.spr != 0 or b.spd != 0:
			zero_ok = false
	check(n >= 20 and kit_ok, "starter_state: seven pieces in the right slots for all %d classes" % n)
	check(zero_ok, "tier A adds no stats")
	check(Equipment.clean_name("Pauldron Gambeson (teal lacquer pauldron + quilted vest)") == "Pauldron Gambeson" and Equipment.clean_name("(none: twin blades)") == "Twin blades", "piece names lose doc notes")
	var sw: ClassData = load("res://data/classes/swordsman.tres")
	var eq := Equipment.starter_state(sw, 12)
	var g36 := eq.grant_for_level(sw, 36)
	check(g36.size() == 7 and eq.equipped_id("weapon") == "sword_master_b_weapon", "Lv 36 grants the seven tier B pieces and wears them")
	check(eq.grant_for_level(sw, 40).is_empty(), "grant_for_level grants once")
	var g60 := eq.grant_for_level(sw, 60)
	check(g60.size() == 7 and eq.equipped_id("body") == "sword_master_c_body" and eq.grant_for_level(sw, 61).is_empty(), "Lv 60 grants tier C once")
	check(eq.bonus().pwr > 0 and eq.bonus().pwr <= 12, "tier C bonus is small (Pow +%d)" % eq.bonus().pwr)
	check(not eq.equip("head", "sword_master_c_weapon") and not eq.equip("head", "no_such_piece"), "equip refuses a wrong slot and an unknown piece")
	var cmp := eq.compare("weapon", "swordsman_weapon")
	check(int(cmp["pwr"]) < 0 and int(cmp["hp"]) == 0, "compare: the starter weapon is a Pow drop")
	check(int(eq.compare("weapon", "sword_master_c_weapon")["pwr"]) == 0, "compare with the worn piece is zero")
	check(eq.equip("weapon", "swordsman_weapon") and eq.equip("feet", "sword_master_b_feet"), "equip a lower piece")
	check(eq.best_fit() == 2 and eq.equipped_id("weapon") == "sword_master_c_weapon" and eq.best_fit() == 0, "best_fit puts the best back (2 changes, then 0)")
	var gs := GearSet.starter(sw)
	check(eq.gear_score(gs) == 7 * (60 + 4 * 3), "gear score: ilvl + 4 x rarity per piece (got %d)" % eq.gear_score(gs))
	gs.add(Elements.Type.WATER, 150.0)
	gs.add(Elements.Type.FIRE, 40.0)
	check(eq.gear_score(gs) == 7 * 72 + 12 * 2 + 2 * (2 + 1), "gear score adds 12 x active stage and 2 x all stages (got %d)" % eq.gear_score(gs))
	var start := Equipment.starter_state(sw, 12)
	check(start.gear_score(null) == 7, "a Lv 12 starter kit scores 7")
	eq.equip("weapon", "sword_master_b_weapon")
	var rt := Equipment.from_dict(JSON.parse_string(JSON.stringify(eq.to_dict())), sw, 60)
	check(rt.items.size() == eq.items.size() and rt.equipped_id("weapon") == "sword_master_b_weapon" and rt.bonus().pwr == eq.bonus().pwr, "to_dict / from_dict round trip (choices kept)")
	var fresh := Equipment.from_dict({}, sw, 5)
	check(fresh.items.size() == 7 and fresh.equipped_id("charm") == "swordsman_charm", "from_dict({}) is the starter kit")
	check(Equipment.from_dict({}, sw, 40).equipped_id("legs") == "sword_master_b_legs", "from_dict({}) at Lv 40 owns tier B")
	var lb: ClassData = load("res://data/classes/light_bearer.tres")
	check(Equipment.starter_state(lb, 60).equipped_id("weapon") == "light_bearer_c_weapon", "paths get their own tier C set")
	# registry
	NavRegistry.reset()
	var secs := NavRegistry.sections()
	var ids: Array = secs.map(func(e: Dictionary) -> String: return String(e["route"]))
	check(ids == ["hero", "popples", "bag", "scroll", "harvest", "system"], "built-in sections in order (%s)" % [ids])
	var chs: Array = NavRegistry.chapters("scroll").map(func(e: Dictionary) -> String: return String(e["route"]))
	check(chs == ["scroll/log", "scroll/skills", "scroll/dojos", "scroll/journey", "scroll/map"], "Scroll chapters in order (v0.6 nav follow-up: + Map)")
	check(NavRegistry.first_route("hero") == "hero/gear" and NavRegistry.first_route("bag") == "bag", "a section opens at its first chapter")
	NavRegistry.register_section("lore", "Lore", func() -> Array: return [{"text": "x"}], {"order": 35})
	ids = NavRegistry.sections().map(func(e: Dictionary) -> String: return String(e["route"]))
	check(ids.find("lore") == 3, "register_section with order 35 sits between Bag and Scroll")
	NavRegistry.register_section("late", "Late", func() -> Array: return [])
	ids = NavRegistry.sections().map(func(e: Dictionary) -> String: return String(e["route"]))
	check(ids.back() == "late", "default order 100 comes after the built-ins")
	NavRegistry.register_chapter("scroll", "maps", "Maps", func() -> Array: return [], {"order": 25})
	check(NavRegistry.chapters("scroll").map(func(e: Dictionary) -> String: return String(e["route"])).find("scroll/maps") == 2, "register_chapter slots into the Scroll in order")
	var rev := NavRegistry.revision
	NavRegistry.register_rows("scroll/journey", func() -> Array: return [{"text": "Hollows met", "sub": "Suiren, the east road"}])
	NavRegistry.register_rows("scroll/journey", func() -> Array: return [{"text": "First"}], 10)
	var extra := NavRegistry.extra_rows("scroll/journey")
	check(extra.size() == 2 and extra[0]["text"] == "First" and extra[1]["text"] == "Hollows met" and NavRegistry.revision > rev, "register_rows appends in order and bumps the revision")
	NavRegistry.unregister("lore")
	check(NavRegistry.entry("lore").is_empty(), "unregister removes a section")
	NavRegistry.unregister("harvest")
	check(NavRegistry.entry("harvest").is_empty() and not NavRegistry.sections().any(func(e: Dictionary) -> bool: return e["route"] == "harvest"), "unregister hides a built-in")
	var tmp := _NavOwner.new()
	NavRegistry.register_section("ghost", "Ghost", tmp.rows)
	NavRegistry.register_rows("system", tmp.rows)
	check(not NavRegistry.entry("ghost").is_empty(), "a live owner's section is listed")
	tmp.free()
	check(NavRegistry.entry("ghost").is_empty() and NavRegistry.extra_rows("system").is_empty(), "a dead Callable is dropped")
	NavRegistry.reset()
	var legacy_ok := NavRegistry.legacy_route(0) == "hero/road" and NavRegistry.legacy_route(1) == "scroll/log" and NavRegistry.legacy_route(2) == "popples" \
		and NavRegistry.legacy_route(3) == "scroll/skills" and NavRegistry.legacy_route(4) == "hero/resonance" and NavRegistry.legacy_route(5) == "scroll/dojos" \
		and NavRegistry.legacy_route(6) == "scroll/journey" and NavRegistry.legacy_route(7) == "harvest"
	check(legacy_ok, "the legacy tab map (0 Hero .. 7 Harvest)")
	# shell layout: every hit rect at least the minimum, inside the frame, never overlapping
	for cfg in [[Vector2(480, 270), false], [Vector2(270, 480), true], [Vector2(270, 585), true]]:
		for nch in [0, 3, 4]:
			var d := NavFrame.layout(cfg[0], cfg[1], nch)
			var fr: Rect2 = d["frame"]
			var hits: Array = []
			for t in d["tabs"]:
				hits.append(NavFrame.hit(t))
			for c in d["chips"]:
				hits.append(NavFrame.hit(c))
			for k in ["close", "back", "confirm"]:
				hits.append(NavFrame.hit(d[k]))
			var min_ok := true
			var in_ok := true
			var lap_ok := true
			for i in hits.size():
				var h: Rect2 = hits[i]
				if h.size.x < 34.0 or h.size.y < 34.0:
					min_ok = false
				if not fr.encloses(h):
					in_ok = false
				for j in range(i + 1, hits.size()):
					if h.intersects(hits[j]):
						lap_ok = false
			var body: Rect2 = d["body"]
			for h2 in hits:
				if body.intersects(h2):
					lap_ok = false  # the page owns its body; no shell hit rect reaches into it
			check(min_ok and in_ok and lap_ok and fr.encloses(body), "layout %s %s, %d chapters: hits >= 34, inside the frame, no overlaps, clear of the body" % [cfg[0], "portrait" if cfg[1] else "landscape", nch])
	var dp := NavFrame.layout(Vector2(270, 480), true, 0)
	check((dp["confirm"] as Rect2).size.y >= 44.0, "portrait Confirm is 44 tall")


class _NavOwner extends Object:
	func rows() -> Array:
		return [{"text": "ghost"}]
## v0.6 nav (Worker 2): Bag filters and targets (BagView), item categories, the Popples row order, Popple Log
## status and order, and the dojo rows (ScrollPaper.Model, the pure models behind the menu pages).
class _FakeEquipment:
	extends RefCounted
	func owned_for(slot: String) -> Array:
		return ["sw_weapon", "sw_weapon_b"] if slot == "weapon" else []
	func equipped_id(slot: String) -> String:
		return "sw_weapon" if slot == "weapon" else ""
	func item(id: String) -> Dictionary:
		return {"id": id, "name": "Spare Blade" if id == "sw_weapon_b" else "Blade", "slot": "weapon", "tier": 1, "ilvl": 36, "rarity": 2}


func _v06_nav_pages_tests(db: SpeciesDB) -> void:
	print("v0.6 nav pages: bag view, popples rows, log, dojos")
	check(Bag.cat_of("tea") == "item" and Bag.cat_of("no_such_item") == "item", "items default to the 'item' category")
	var bag := Bag.new()
	var sets: Array = [GearSet.starter(RaceClassDB.cls("swordsman"), 2)]
	var goods := {"copper_ore": [2, 1, 0], "jade": [0, 0, 0]}
	var eq := _FakeEquipment.new()
	var all := BagView.entries(bag, sets, eq, goods, "all")
	var kinds: Array = all.map(func(e: Dictionary) -> String: return String(e["kind"]))
	check(kinds == ["item", "gear_set", "piece", "good", "good"], "All: tea, the carried set, the unworn piece, two goods rarities (%s)" % [kinds])
	check(BagView.entries(bag, sets, eq, goods, "items").size() == 1, "Items filter: the tea")
	var gear := BagView.entries(bag, sets, eq, goods, "gear")
	check(gear.size() == 2 and String(gear[1]["id"]) == "sw_weapon_b" and String(gear[1]["slot"]) == "weapon", "Gear filter: sets and unworn pieces only (the worn blade is left out)")
	var gd := BagView.entries(bag, sets, eq, goods, "goods")
	check(gd.size() == 2 and int(gd[0]["count"]) == 2 and int(gd[1]["good_rarity"]) == 1, "Goods filter: one entry per rarity held, empty goods skipped")
	check(BagView.entries(bag, sets, eq, goods, "key").is_empty(), "Key filter is empty for now")
	check(BagView.entries(bag, sets, null, goods, "gear").size() == 1, "no Equipment yet: gear sets only")
	var empty := Bag.new({})
	for f in BagView.FILTERS:
		check(BagView.entries(empty, [], null, {}, f).is_empty(), "empty bag: '%s' shows nothing" % f)
	check(BagView.count_line(3) == "3 / 40" and BagView.count_line(45) == "45 / 45", "counter under the grid")
	# targets: the hero first; full HP and knocked-out targets are disabled
	var full := Popple.create(db.get_species(&"froggle"), 5)
	var ko := Popple.create(db.get_species(&"foxkit"), 5)
	ko.hp = 0
	var hurt := Popple.create(db.get_species(&"ripplet"), 8)
	hurt.hp = 3
	var t := BagView.targets(bag, "tea", "Zeke", 50, 100, [full, ko, hurt])
	check(t.size() == 4 and bool(t[0]["hero"]) and bool(t[0]["ok"]) and int(t[0]["gain"]) == 50, "hero first, hurt: ok, +50")
	check(not bool(t[1]["ok"]) and not bool(t[2]["ok"]), "full-HP and knocked-out targets are disabled")
	check(bool(t[3]["ok"]) and int(t[3]["gain"]) == mini(hurt.max_hp() - 3, maxi(20, int(round(hurt.max_hp() * 0.5)))), "hurt Popple: ok with the tea's heal")
	var none_left := BagView.targets(Bag.new({}), "tea", "Zeke", 50, 100, [hurt])
	check(not bool(none_left[0]["ok"]) and not bool(none_left[1]["ok"]), "no tea left: every target disabled")
	# Popples rows: ready evolutions first, members, the test row (only when nothing is ready), Harvest, mounts
	var M := ScrollPaper.Model
	var fr := Popple.create(db.get_species(&"froggle"), 5)
	var fx := Popple.create(db.get_species(&"foxkit"), 5)
	var hv := Popple.create(db.get_species(&"dipdot"), 5)
	var mt := Popple.create(db.get_species(&"akarima"), 10)
	var ks := func(a: Array) -> Array: return a.map(func(e: Dictionary) -> String: return String(e["kind"]))
	check(ks.call(M.row_specs([fx, fr], [hv], [mt], db, true)) == ["member", "member", "test", "harvest", "mount"], "rows with nothing ready: members, test row, Harvest, mounts")
	check(ks.call(M.row_specs([fx, fr], [], [], db, false)) == ["member", "member"], "no test row when the test option is off")
	fr.meet_next_stage(db)
	var rs := M.row_specs([fx, fr], [hv], [mt], db, true)
	check(ks.call(rs) == ["evolve", "member", "member", "harvest", "mount"] and rs[0]["popple"] == fr and (rs[0]["to"] as PoppleSpecies).id == &"nimbuffle", "a ready evolution is row 0 and the test row goes away")
	# Popple Log: order from data, status
	var ids := M.species_ids(db)
	check(ids.size() >= 7 and ids[0] == "foxkit" and ids.find("froggle") >= 0 and ids.find("froggle") < ids.find("ripplet"), "log order: Fox Kit, then the 25 in number order (%d)" % ids.size())
	check(not ids.has("nimbuffle"), "log lists first stages only")
	var owned := M.owned_ids([Popple.create(db.get_species(&"nimbuffle"), 20)])
	check(owned.has("froggle"), "an evolved Popple makes its whole line owned")
	var seen := PackedStringArray(["froggle", "ripplet", "koiloo"])
	var con := PackedStringArray(["ripplet"])
	check(M.status_of("froggle", owned, con, seen) == "Partner", "log status: Partner")
	check(M.status_of("ripplet", owned, con, seen) == "Contracted", "log status: Contracted")
	check(M.status_of("koiloo", owned, con, seen) == "Seen", "log status: Seen")
	check(M.status_of("glimby", owned, con, seen) == "Unknown", "log status: Unknown")
	# dojos: the four contract ids, in order, sealed when beaten
	var dr := M.dojo_rows(PackedStringArray(["kiln_court"]))
	check(dr.map(func(r: Dictionary) -> String: return String(r["id"])) == ["tide", "mist_temple", "kiln_court", "lantern_river"], "dojo rows: tide, mist_temple, kiln_court, lantern_river")
	check(not bool(dr[0]["seal"]) and bool(dr[2]["seal"]) and String(dr[2]["text"]) == "Storm Kiln Court", "only the beaten dojo has its seal")
	_v06_nav_followup_tests(dr)


## v0.6 nav follow-up: dojo towns, elements and masters from data; the Journey road; per-area exploration.
func _v06_nav_followup_tests(dr: Array) -> void:
	var M = load("res://scripts/ui/nav/scroll_paper.gd").Model
	var towns: Array = dr.map(func(r: Dictionary) -> String: return String(r["dojo"]["town"]))
	check(towns == ["Suiren", "Kirimori", "Hanyao", "Tomoshibi"], "dojo towns named from the world db, no \"Town 10\" (%s)" % [towns])
	check(dr.map(func(r: Dictionary) -> int: return int(r["dojo"]["town_no"])) == [1, 3, 7, 10], "dojo town numbers from regions.json")
	check(String(dr[3]["dojo"]["master"]) == "Warden Iwane" and String(dr[0]["dojo"]["master"]) == "Old Nami", "masters from data/dojos/<id>.json")
	check(dr[1]["dojo"]["els"] == [Elements.Type.FROST] and dr[3]["dojo"]["els"] == [Elements.Type.PLANT, Elements.Type.EARTH], "elements from data/dojos")
	check(String(dr[1]["dojo"]["element"]) == "Ice" and String(dr[3]["dojo"]["element"]) == "Leaf and earth", "element labels from regions.json (%s)" % dr[3]["dojo"]["element"])
	var db := WorldDB.shared()
	var names := {}
	for id in db.town_ids():
		names[id] = M.town_label(String(id))
	var road: Array = M.road_towns(db.town_ids(), names, PackedStringArray(["suiren", "town_2", "kirimori"]), "kirimori", dr, "mist_temple")
	check(road.size() == 10 and String(road[2]["name"]) == "Kirimori" and bool(road[2]["here"]) and bool(road[2]["next"]), "road: Kirimori is here and holds the next seal")
	check(String(road[9]["name"]) == "Tomoshibi" and String(road[9]["dojo"]) == "lantern_river" and not bool(road[9]["seen"]), "road: Tomoshibi has the Lantern dojo, not reached")
	check(bool(road[6]["seal"]) and String(road[6]["dojo"]) == "kiln_court", "road: a beaten dojo's town carries its seal")
	var walk := PackedByteArray([1, 1, 0, 1])
	check(M.explored_pct(PackedByteArray([1, 0, 1, 0]), walk) == 33 and M.explored_pct(PackedByteArray(), walk) == 0, "explored share counts walkable cells only")
	check(M.explored_pct(PackedByteArray([1, 1]), walk) == -1, "a size mismatch is unknown (-1), not a wrong number")
	check(M.town_label("town_10") == "Tomoshibi" and M.town_label("town_2") == "Ashibe", "town labels for numbered towns")


## v0.6 nav integration: Hero > Class rows (ClassChangeView over ClassPaths) and BagView with a real Equipment.
func _v06_nav_integration_tests() -> void:
	print("v0.6 nav integration: class page rows, bag with real equipment")
	var hun := RaceClassDB.race("hunfolk")
	var ctx := {"race": hun, "class_id": "sword_master_sword", "hero_level": 12, "seals": 0, "popples": [], "skill_stages": {},
		"mount_bond": 0.0, "crews_sent": 0}
	var open := ClassPaths.available(ctx)
	check(open.has("swordsman"), "a Lv 12 Sword Master (Sword) can open Swordsman (%s)" % [open])
	var rs := ClassChangeView.rows("sword_master_sword", open, ClassPaths.next_steps(ctx), hun)
	var kinds: Array = rs.map(func(r: Dictionary) -> String: return String(r["kind"]))
	check(kinds[0] == "current" and String(rs[0]["id"]) == "sword_master_sword", "the current class is the first row")
	var oi := kinds.find("open")
	check(oi == 1 and String(rs[oi]["id"]) == String(open[0]), "open branches follow, in ClassPaths order")
	check(kinds.rfind("open") < kinds.find("locked") or kinds.find("locked") < 0, "locked next steps come last")
	var sw: Dictionary = rs[oi]
	check(String(sw["name"]) == "Swordsman" and String(sw["path"]) != "" and String(sw["role"]) == "Vanguard" and String(sw["desc"]) == "Close-range melee.",
		"an open row has name, path, role and the first line of its field text (%s / %s / %s)" % [sw["path"], sw["role"], sw["desc"]])
	check(bool(sw["strong"]) == (ClassRules.affinity(hun, "swordsman") == "strong"), "the Strong mark follows ClassRules.affinity")
	var dup := ClassChangeView.rows("swordsman", ["swordsman"], [{"id": "swordsman", "missing": PackedStringArray()}], hun)
	check(dup.size() == 1 and String(dup[0]["kind"]) == "current", "the current class is never listed twice")
	var lk := ClassChangeView.rows("swordsman", [], [{"id": "blade_master", "missing": PackedStringArray(["level: reach hero Lv 20", "seals: earn 1 dojo seal"])}], hun)
	check(lk.size() == 2 and String(lk[1]["kind"]) == "locked" and String(lk[1]["missing"]) == "Reach hero Lv 20, earn 1 dojo seal", "a locked step says what it needs")
	check(ClassChangeView.now_text("Archer") == "Now an Archer" and ClassChangeView.now_text("Swordsman") == "Now a Swordsman", "Now a / an <Class>")
	# BagView reads Equipment.owned_for, which gives item dictionaries
	var eq := Equipment.starter_state(RaceClassDB.cls("swordsman"), 40)
	eq.equip("weapon", eq.equipped_id("weapon"))
	var pieces := BagView.entries(Bag.new({}), [], eq, {}, "gear")
	var worn_listed := false
	for e in pieces:
		if String(e["id"]) == eq.equipped_id(String(e["slot"])):
			worn_listed = true
	check(not pieces.is_empty() and not worn_listed and String(pieces[0]["id"]) != "", "Gear filter with a real Equipment: unworn pieces by id (%d)" % pieces.size())
