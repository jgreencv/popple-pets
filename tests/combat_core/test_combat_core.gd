extends SceneTree
## Headless checks for the shared combat core (scripts/combat_core). Run:
##   godot --headless --path . --script res://tests/combat_core/test_combat_core.gd
## Exits 1 on failure.

var failures := 0


func check(cond: bool, msg: String) -> void:
	print(("ok   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1


func _init() -> void:
	# kits
	check(CCKits.ids().size() == 3, "three kits: %s" % [CCKits.ids()])
	for k: String in ["warrior", "light_bearer", "beast_tamer"]:
		for s in 3:
			check(not CCKits.link_move(k, s).is_empty(), "%s link %d exists" % [k, s])
			check(not CCKits.link_move(k, s, true).is_empty(), "%s link %d has an aerial version" % [k, s])
		check(not CCDivinity.for_kit(k).is_empty(), "%s has a Divinity" % k)
		for f: Dictionary in CCKits.fusions(k):
			for tag in f["links"]:
				check(not CCKits.move(k, String(tag)).is_empty(), "%s fusion %s link %s is a move" % [k, f["name"], tag])
	check(CCKits.kit_for_class("sword_master_sword") == "warrior", "sword master maps to warrior")
	check(CCKits.link_move("warrior", 1, true)["id"] == "dive", "Rising Cut in the air is Tide Dive")
	# units
	var hero := CCUnit.master("sword_master_sword", 10)
	check(hero.kit == "warrior" and hero.max_hp > 50, "master from ClassData: hp %d" % hero.max_hp)
	var wild := CCUnit.popple("kindlit", 6)
	check(wild.species == "kindlit" and wild.side == &"foe", "wild from PoppleSpecies")
	check(hero.mp == 3 and hero.ap == 6, "base MP/AP for a master")
	var pts := CCPoints.for_kind(&"master", {"feet": {"tier": "c"}, "charm": {"tier": "c"}})
	check(pts["mp"] == 4 and pts["ap"] == 7, "gear adds MP/AP: %s" % [pts])
	var geared := CCUnit.master("sword_master_sword", 10)
	var p0 := geared.stats.pwr
	geared.apply_gear({"hp": 16, "pwr": 8, "grd": 4, "spr": 0, "spd": 3, "ap": 2, "mp": 1, "exp": 5})
	check(geared.stats.pwr == p0 + 8 and geared.max_hp == hero.max_hp + 16 and geared.ap == 8 and geared.mp == 4, "Resonance gear totals apply")
	# shapes
	hero.pos = Vector3(0, 0, 0)
	hero.facing = Vector3(1, 0, 0)
	var a := CCUnit.popple("kindlit", 5); a.pos = Vector3(1.2, 0, 0)
	var b := CCUnit.popple("kindlit", 5); b.pos = Vector3(-1.2, 0, 0)
	var c := CCUnit.popple("kindlit", 5); c.pos = Vector3(3.5, 0, 0.2)
	var up := CCUnit.popple("kindlit", 5); up.pos = Vector3(1.0, 3.0, 0)
	var units := [hero, a, b, c, up]
	var cone := CCShapes.pick({"type": "cone", "size": 1.8, "angle": 80}, hero.pos, hero.facing, units, hero)
	check(cone == [a], "cone hits only the foe in front at reach")
	var line := CCShapes.pick({"type": "line", "size": 4.5, "width": 1.2}, hero.pos, hero.facing, units, hero)
	check(line.size() == 2 and line[0] == a, "line hits both in the lane, nearest first")
	var circ := CCShapes.pick({"type": "circle", "size": 2.4}, hero.pos, hero.facing, units, hero)
	check(circ.size() == 2, "circle hits all near on the ground, not the one 3 up")
	hero.pos.y = 3.0
	var air := CCShapes.pick({"type": "cone", "size": 1.8, "angle": 80}, hero.pos, hero.facing, units, hero)
	check(air == [up], "in the air the cone reaches the juggled foe")
	hero.pos.y = 0.0
	# flank and height
	a.facing = Vector3(1, 0, 0)
	check(CCShapes.flank(hero, a) == "rear", "hit from behind is a rear flank")
	# resolve
	var slash := CCKits.link_move("warrior", 0)
	var hp0 := a.hp
	var r := CCResolve.hit(slash, hero, a, &"action")
	check(r["amount"] > 0 and a.hp == hp0 - r["amount"], "a slash lands %d" % r["amount"])
	check(hero.divinity > 0.0, "hits charge the Divinity meter")
	var a2 := CCUnit.popple("kindlit", 5); a2.pos = a.pos; a2.facing = Vector3(-1, 0, 0)
	var turn := CCResolve.hit(slash, hero, a2, &"turn")
	var act := CCResolve.hit(slash, hero, CCUnit.popple("kindlit", 5), &"action")
	check(turn["amount"] > act["amount"], "turn mode hits harder than action (x0.35): %d vs %d" % [turn["amount"], act["amount"]])
	var lifted := CCUnit.popple("kindlit", 5); lifted.pos = a.pos; lifted.airborne = true
	var juggle := CCResolve.hit(slash, hero, lifted, &"action")
	check(juggle["amount"] >= act["amount"], "airborne foes take the juggle bonus")
	# chain
	var ch := CCChain.new(CCKits.fusions("warrior"))
	ch.add("rise"); ch.add("air_slash")
	check(ch.open_fusions().size() == 2, "two fusions still open after Rise, Air Slash")
	ch.add("dive")
	check(ch.fusion().get("name", "") == "Skyfall", "Rise, Air Slash, Dive fuses Skyfall")
	check(not ch.add("slash"), "a chain holds 3 links")
	# divinity
	var crowd: Array = [hero]
	for i in 34:
		var w := CCUnit.popple("kindlit", 5)
		w.pos = Vector3(cos(i) * (2 + i * 0.3), 0, sin(i) * (2 + i * 0.3))
		crowd.append(w)
	var div := CCDivinity.for_kit("warrior")
	hero.divinity = 1.0
	check(not CCDivinity.is_ready(hero, {}), "locked before a tower is cleared")
	check(CCDivinity.is_ready(hero, {"towers_cleared": 1}), "ready after the first tower")
	var t := CCDivinity.targets(div, hero, crowd)
	check((t["foes"] as Array).size() <= 30 and (t["foes"] as Array).size() >= 10, "Divinity reaches 10 to 30: %d" % (t["foes"] as Array).size())
	var res := CCDivinity.cast(div, hero, crowd, &"action")
	check((res["foes"] as Array).size() == (t["foes"] as Array).size() and hero.divinity == 0.0, "cast hits them all and spends the meter")
	var lb := CCUnit.master("light_bearer", 10)
	lb.hp = 10
	lb.divinity = 1.0
	var r2 := CCDivinity.cast(CCDivinity.for_kit("light_bearer"), lb, [lb] + crowd.slice(1, 6), &"turn")
	check(lb.hp > 10 and (r2["allies"] as Array).size() == 1, "Dawn Verdict mends allies inside it")
	print("failures: %d" % failures)
	quit(1 if failures > 0 else 0)
