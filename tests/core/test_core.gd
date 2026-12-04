extends SceneTree
## Headless tests for scripts/core (pure formulas). Run:
##   godot --headless --path . --script res://tests/core/test_core.gd
## Exits 1 on failure (used by CI).

var failures := 0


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
	var fr := Popple.create(db.get_species(&"froggle"), 5)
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
	check(races.size() == 5 and classes.size() == 15, "5 races and 15 classes imported (%d, %d)" % [races.size(), classes.size()])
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
			all_skills = all_skills and sd != null and sd.hero_class == String(cd.id) and sd.cooldown > 0.0
	check(all_skills, "every class has 3 skills (Q/E/F), a starter set and a stat line")
	check(RaceClassDB.cls("reedlancer").grid_move == 4 and RaceClassDB.cls("reedlancer").grid_jump == 4, "grid Move/Jump parsed from the doc (Reedlancer 4/4)")
	# race locks
	check(not ClassRules.can_take(ril, "wizard") and not ClassRules.can_take(sag, "swordsman") and ClassRules.can_take(sag, "archer"), "non-human races are locked to their list")
	var any := true
	for cd in classes:
		any = any and ClassRules.can_take(hun, String(cd.id))
	check(any and ClassRules.valid_classes(hun).size() == 15, "the story boy and girl (Hunfolk) can take ANY class")
	check(ClassRules.valid_classes(iwa) == ["brawler", "banner_knight", "spring_monk", "tender", "saddle_knight"], "valid list: strong first, then normal (Iwabe)")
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
	check(sv != null and sv.sheets.size() >= 1 and sv.tint_strength > 0.0, "HeroVisual: a non-Hunfolk hero gets the placeholder tint")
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
	check(String(HeroVisual.resolve("boy", "iwabe", "", "v5").id) == "v5_boy" and HeroVisual.resolve("boy", "iwabe", "", "v5").tint_strength > 0.0, "v5: non-Hunfolk races reuse the Hunfolk sheet with their tint")
