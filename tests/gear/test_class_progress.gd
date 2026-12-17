extends SceneTree
## Headless checks for ClassProgress. Run: godot --headless --path . --script res://tests/gear/test_class_progress.gd

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		printerr("  FAIL ", msg)


func _init() -> void:
	print("class progress tests")
	check(ClassProgress.region_classes("hunto") == 4 and ClassProgress.path_dojo("hunto", "sword_master")["halls"].size() == 4, "4 classes per region, 4 halls per dojo")
	check(ClassProgress.exp_gain(100, "dojo") > ClassProgress.exp_gain(100, "field"), "dojo battles give more EXP")
	check(ClassProgress.exp_gain(100, "field", 25) == 125, "the crown's +25% EXP")
	check(ClassProgress.depth(0) == 1 and ClassProgress.depth(40) == 2, "depth grows with EXP")
	var no_dojo := {"class_id": "sword_master", "region": "hunto", "exp": 5000, "halls_won": []}
	var dojo := {"class_id": "sword_master", "region": "hunto", "exp": 0, "halls_won": ["hall_tide", "hall_edge"]}
	check(ClassProgress.breadth(no_dojo).is_empty() and ClassProgress.depth(5000) > 10, "skip the dojo: depth, no breadth")
	check(ClassProgress.breadth(dojo).size() == 2 and ClassProgress.depth(0) == 1, "each hall won opens one class; depth still from EXP")
	check(ClassProgress.dojo_cleared(4) and not ClassProgress.dojo_cleared(3), "4 battles clear a dojo")
	check(ClassProgress.advanced("hunto", 5000) and not ClassProgress.advanced("hunto", 100), "advancement through EXP opens the towers, no dojo needed")
	check(ClassProgress.transponders().size() == 3 and ClassProgress.affinity("rings") == "sword_master" and ClassProgress.affinity("watch") == "light_bearer" and ClassProgress.affinity("whistle") == "beast_tamer", "3 transponders with their affinities")
	check(ClassProgress.transponder_exp_mult("rings", "sword_master") > ClassProgress.transponder_exp_mult("rings", "light_bearer"), "affinity makes the matching class easier")
	check(ClassProgress.switch_cost("whistle", "sword_master") > 1.0 and ClassProgress.switch_cost("whistle", "beast_tamer") == 1.0, "any class can be taken, just harder off-affinity")
	print("class progress: %s" % ("all pass" if failures == 0 else "%d failures" % failures))
	quit(1 if failures else 0)
