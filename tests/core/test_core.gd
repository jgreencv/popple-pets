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
	print("failures: ", failures)
	_v02_tests(db)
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
	check(ids.has("rising_cut") and ids.has("tide_guard") and ids.has("banner_shout"), "swordsman skills: Rising Cut, Tide Guard, Banner Shout")
	ids.clear()
	for sd in SkillDB.for_class("wizard"):
		ids.append(String(sd.id))
	check(ids.has("ember_orb") and ids.has("mist_step") and ids.has("ink_bind"), "wizard skills: Ember Orb, Mist Step, Ink Bind")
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
