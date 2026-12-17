extends SceneTree
## Headless checks for ResonanceGear (scripts/core/resonance_gear.gd). Run:
##   godot --headless --path . --script res://tests/gear/test_resonance.gd

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		printerr("  FAIL ", msg)


func _init() -> void:
	print("resonance gear tests")
	check(ResonanceGear.slots_for("master").size() == 13, "master has 13 slots")
	check(ResonanceGear.slots_for("popple") == ["weapon", "necklace", "charm"], "Popples have 3 slots")
	var w := ResonanceGear.set_piece("lillyflower", "weapon", "master", "gusther")
	check(w.get("name", "") == "Gusther's Lillyflower Blade", "Gusther's version of the weapon")
	check(int(w["stats"]["pwr"]) == 8, "base pwr 6 + Gusther 2")
	check(ResonanceGear.set_piece("lillyflower", "offhand", "popple").is_empty(), "sub-weapon is master only")
	check(not ResonanceGear.set_piece("lillyflower", "necklace", "popple").is_empty(), "Popples can wear the necklace")
	var bag := {"resonance_shard": 100, "tower_shard": 10}
	for i in 5:
		ResonanceGear.enhance(w, bag, 0.99)
	check(int(w["level"]) == 5, "levels 0-4 always succeed")
	var r := ResonanceGear.enhance(w, bag, 0.95)
	check(not r["ok"] and r["paid"] and float(w["resonance"]) > 0.0, "a failure builds resonance")
	check(ResonanceGear.chance(w) > 0.9, "resonance raises the next chance")
	r = ResonanceGear.enhance(w, {"resonance_shard": 0}, 0.0)
	check(not r["paid"], "no shards, no attempt")
	w["level"] = 18
	check(int(ResonanceGear.item_stats(w)["ap"]) == 1, "Echo III adds 1 AP")
	var off := ResonanceGear.set_piece("lillyflower", "offhand", "master", "magnar")
	var neck := ResonanceGear.set_piece("lillyflower", "necklace", "master", "radium")
	var t := ResonanceGear.totals({"weapon": w, "offhand": off, "necklace": neck})
	check(int(t["ap"]) == 2, "3-piece Lillyflower + Echo III = 2 AP (got %d)" % int(t["ap"]))
	check(ResonanceGear.boss_due("hunto_1", 30) and not ResonanceGear.boss_due("hunto_1", 29), "Gusther comes after 30")
	check(ResonanceGear.boss_lines("hunto_2")[1] == "Magnar has appeared.", "boss cutscene line")
	var d := ResonanceGear.boss_drop("hunto_3", "lillyflower", 0.1)
	check(d["box"]["slot"] == "necklace" and d["box"]["version"] == "radium", "Radium drops the necklace box")
	check(ResonanceGear.open_box(d["box"], "popple")["name"] == "Radium's Lillyflower Pendant", "open the box for a Popple")
	check(ResonanceGear.fits(off, "offhand", "master") and not ResonanceGear.fits(off, "offhand", "popple"), "fits")
	print("resonance gear: %s" % ("all pass" if failures == 0 else "%d failures" % failures))
	quit(1 if failures else 0)
