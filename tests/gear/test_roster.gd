extends SceneTree
## Headless checks for Roster. Run: godot --headless --path . --script res://tests/gear/test_roster.gd

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		printerr("  FAIL ", msg)


func _init() -> void:
	print("roster tests")
	var r := Roster.new_roster({"id": "you", "name": "Jerome"})
	check(r["masters"][0]["race"] == "hunfolk", "you start as Hunfolk")
	check(Roster.masters_in_fight(r, "turn_based") == 1 and Roster.field_size(r, "turn_based") == 4, "Hunto: 1 master + 3 Popples")
	check(Roster.recruit(r, "hunto", {"id": "hun_2", "race": "hunfolk"}), "recruit one Hunto master")
	check(not Roster.recruit(r, "hunto", {"id": "hun_3", "race": "hunfolk"}), "only one recruit per region")
	check(Roster.masters_in_fight(r, "turn_based") == 1, "still 1 master per fight in Hunto")
	check(not Roster.recruit(r, "hoshirai", {"id": "x", "race": "sagiri"}), "no recruit before reaching the region")
	r["regions_reached"].append("hoshirai")
	check(Roster.recruit(r, "hoshirai", {"id": "hosh_1", "race": "sagiri"}), "recruit in region 2")
	check(Roster.masters_in_fight(r, "turn_based") == 2, "region 2: 2 masters per fight")
	r["regions_reached"].append("golden_reach")
	Roster.recruit(r, "golden_reach", {"id": "gold_1", "race": "iwabe"})
	r["masters"].append({"id": "extra", "region": "golden_reach"})
	check(Roster.masters_in_fight(r, "turn_based") == 3 and Roster.field_size(r, "turn_based") == 6, "capped at 3 masters, 6 on the field")
	check(Roster.masters_in_fight(r, "action") == 1 and Roster.popples_in_fight("action") == 3, "action combat: 1 master, 3 Popples")
	check(Roster.set_main(r, "hosh_1") and r["main"] == "hosh_1", "swap the main character to a recruit")
	check(not Roster.set_main(r, "nobody"), "only to a recruited master")
	print("roster: %s" % ("all pass" if failures == 0 else "%d failures" % failures))
	quit(1 if failures else 0)
