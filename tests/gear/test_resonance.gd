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
	check(ResonanceGear.slots_for("master").size() == 14 and ResonanceGear.slots_for("master")[0] == "transponder", "master has 14 slots, transponder first")
	check(ResonanceGear.slots_for("popple") == ["armband", "backpack", "small_crown"], "Popples: armband, backpack, small crown")
	var w := ResonanceGear.set_piece("lillyflower", "weapon", "master", "gusther")
	check(w.get("name", "") == "Gusther's Lillyflower Blade", "Gusther's version of the weapon")
	check(int(w["stats"]["pwr"]) == 8, "base pwr 6 + Gusther 2")
	check(ResonanceGear.set_piece("lillyflower", "offhand", "popple").is_empty(), "sub-weapon is master only")
	check(ResonanceGear.set_piece("lillyflower", "necklace", "popple").is_empty(), "the necklace is master gear")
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
	check(ResonanceGear.boss_due("thunderkiln", 30) and not ResonanceGear.boss_due("thunderkiln", 29), "Gusther comes after 30")
	check(ResonanceGear.boss_lines("cloudstair")[1] == "Magnar has appeared.", "boss cutscene line")
	var d := ResonanceGear.boss_drop("drowned_spire", "lillyflower", 0.1)
	check(d["box"]["slot"] == "necklace" and d["box"]["version"] == "radium", "Radium drops the necklace box")
	check(ResonanceGear.open_box(d["box"], "master")["name"] == "Radium's Lillyflower Pendant", "open the box")
	var mats := {"root_amber": 3, "glow_moss": 2}
	var band := ResonanceGear.forge("lillyflower_armband", mats)
	check(band.get("slot", "") == "armband" and int(mats["root_amber"]) == 0, "forge an armband from materials")
	check(ResonanceGear.forge("lillyflower_backpack", mats).is_empty(), "short of materials, no forge")
	var mb := {"root_amber": 10, "glow_moss": 10}
	r = ResonanceGear.enhance(band, mb, 0.0)
	check(r["ok"] and int(mb["root_amber"]) == 9 and int(band["level"]) == 1, "upgrade with dungeon materials, not shards")
	check(ResonanceGear.fits(band, "armband", "popple") and not ResonanceGear.fits(band, "armband", "master"), "armbands are Popple gear")
	check(ResonanceGear.blueprint_drop("tower_boss", 0.1, 0.0) != "" and ResonanceGear.blueprint_drop("field", 0.1, 0.0) == "", "blueprints drop mostly in towers")
	check(ResonanceGear.fits(off, "offhand", "master") and not ResonanceGear.fits(off, "offhand", "popple"), "fits")
	var crown := ResonanceGear.unique_item("make_believe_crown")
	check(crown["slot"] == "head" and int(crown["stats"]["exp"]) == 25 and crown["look"] == "make_believe_crown", "Make Believe crown: head, +25% EXP")
	check(ResonanceGear.chance(crown) == 0.0, "the gift crown does not level")
	var start := ResonanceGear.starting_inventory()
	check(start.size() == 1 and start[0]["given_at"] == "pale_keep" and start[0]["equip"], "start with the crown, from the Pale Keep")
	check(int(ResonanceGear.totals({"head": crown})["exp"]) == 25, "+25% EXP in totals")
	var lc := ResonanceGear.set_piece("lillyflower", "head", "master", "orian")
	check(lc["name"] == "Orian's Lantern Crown" and lc["look"] == "lantern_crown", "tower 4 drops the Lantern Crown")
	var fash := {"id": "f1", "slot": "fashion_head", "look": "flower_hat", "stats": {}}
	check(ResonanceGear.shown_look({"head": crown, "fashion_head": fash}, "head") == "flower_hat", "fashion wins the look")
	check(int(ResonanceGear.totals({"head": crown, "fashion_head": fash})["exp"]) == 25, "fashion adds no stats")
	print("resonance gear: %s" % ("all pass" if failures == 0 else "%d failures" % failures))
	quit(1 if failures else 0)
