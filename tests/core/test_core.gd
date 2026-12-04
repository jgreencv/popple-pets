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
	quit(1 if failures > 0 else 0)
