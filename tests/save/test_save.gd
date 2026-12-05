extends Node
## v0.4b save tests that need the Game autoload (the core tests run without autoloads). Run:
##   godot --headless --path . res://tests/save/test_save.tscn
## Exits 1 on failure. Touches no save file on disk (to_dict / from_dict only).

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		printerr("  FAIL ", msg)


func _ready() -> void:
	print("save tests (v0.4b class paths)")
	# save migration: a v0.4a save with a v0.3 class keeps the class (now a branch) and gains its path
	var gs: Node = Game
	var keep: Dictionary = Game.to_dict()
	gs.from_dict({"version": 4, "hero": "girl", "race": "sagiri", "class": "archer", "hero_level": 12})
	check(gs.hero_class == "archer" and gs.path_id() == "sword_master" and gs.hero_level == 12, "v0.4a save: Archer stays Archer and sits under Sword Master")
	var d: Dictionary = gs.to_dict()
	check(int(d["version"]) >= 5 and d["path"] == "sword_master" and d["class"] == "archer", "save v5+ writes the path")
	check(d.has("dream_seen"), "save v6 writes the Pale Keep visits seen")
	gs.from_dict({"version": 4, "hero": "boy", "race": "hunfolk", "class": "no_such_class"})
	check(gs.hero_class == "swordsman", "an unknown class falls back to the hero's v0.2 class")
	gs.create_character("boy", "rillkin", "sword_master_spear")
	var d2: Dictionary = gs.to_dict()
	gs.from_dict(d2)
	check(gs.hero_class == "sword_master_spear" and gs.race == "rillkin" and gs.path_id() == "sword_master" and gs.loadouts.current() == RaceClassDB.cls("sword_master_spear").skill_ids, "a v0.4b hero round-trips through a save")
	_harvest_tests(gs)
	_v06_dojo_save_tests(gs)  # v0.6 dojo
	Game.from_dict(keep)
	print("failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)


## v0.5 Harvest Market: the save's "harvest" block (box, expeditions, storehouse) and old saves.
func _harvest_tests(gs: Node) -> void:
	print("save tests (v0.5 harvest)")
	# a v6-and-older save: "harvest" is the Harvest list only (an Array of Popples)
	gs.from_dict({"version": 6, "hero": "boy", "party": [{"uid": 900, "species": "foxkit", "level": 7}],
		"harvest": [{"uid": 901, "species": "kindlit", "level": 6, "bond": 30}]})
	check(gs.party.harvest.size() == 1 and gs.party.harvest[0].uid == 901, "old save: the Harvest list loads into the box")
	check(gs.harvest_state.expeditions.is_empty() and gs.harvest_state.goods.is_empty(), "old save: empty expeditions and storehouse")
	check(not gs.harvest_unlocked(), "a fresh run: Harvest is locked")
	gs.dojos_beaten = PackedStringArray(["tide", "mist_temple", "kiln_court"])
	check(gs.harvest_unlocked(), "3 Hunto seals open Harvest")
	gs.dojos_beaten = PackedStringArray()
	gs.harvest_force_unlock(true)
	check(gs.harvest_unlocked(), "debug flag opens Harvest")
	# dispatch: the crew leaves the party; the last party Popple must stay
	check(gs.harvest_dispatch("hanyao_quarry", [900]) != "", "the only party Popple cannot leave")
	gs.party.add(Popple.create(gs.db.get_species(&"froggle"), 5))
	check(gs.harvest_dispatch("hanyao_quarry", [900, 901]) == "", "Foxkit and Kindlit go to the quarry")
	check(gs.party.get_uid(900) == null and gs.party.get_uid(901) == null and gs.party.members.size() == 1, "the crew left the party and the box")
	gs.harvest_state.goods = {"tea_leaf": [2, 1, 0]}
	gs.play_time += 5.0
	var d: Dictionary = gs.to_dict()
	check(d["harvest"] is Dictionary and (d["harvest"]["expeditions"] as Array).size() == 1 and d["harvest"].has("box"), "save writes the harvest block")
	var rem: float = gs.harvest_state.remaining(0, gs.play_time)
	gs.from_dict(JSON.parse_string(JSON.stringify(d)))
	check(gs.harvest_state.expeditions.size() == 1 and is_equal_approx(gs.harvest_state.remaining(0, gs.play_time), rem), "the expedition and its timer survive save and load")
	check(gs.harvest_state.count("tea_leaf") == 3 and gs.harvest_unlocked(), "the storehouse and the debug unlock survive")
	check(gs.harvest_collect(0).is_empty(), "not back yet")
	gs.play_time += rem + 1.0
	var r: Dictionary = gs.harvest_collect(0)
	check(not r.is_empty() and gs.party.get_uid(900) != null and gs.party.get_uid(901) != null, "collect brings the crew back")
	var p0: int = gs.bag.petals
	var got: int = gs.harvest_sell("tea_leaf", 1, 1)
	check(got == HarvestRules.price("tea_leaf", 1, "hunto") and gs.bag.petals == p0 + got, "selling at the stall adds petals")


## v0.6 dojo: badges and floor flags stay additive (SAVE_VERSION unchanged), the run is never saved.
func _v06_dojo_save_tests(gs: Node) -> void:
	print("save tests (v0.6 dojo)")
	gs.from_dict({"version": 6, "hero": "boy", "dojos": ["tide"]})
	check(gs.dojos_beaten.has("tide") and not gs.harvest_unlocked(), "old save: the tide badge loads, Harvest rules unchanged")
	var run: DojoRun = DojoRun.create("tide", gs.flags, gs.dojos_beaten)
	check(run.rematch and run.is_boss(), "old save with the tide badge: the gate offers the master rematch")
	gs.flags.append("dojo_tide_f1")
	gs.dojo_run = DojoRun.create("tide", gs.flags, PackedStringArray())
	var d: Dictionary = gs.to_dict()
	gs.from_dict(JSON.parse_string(JSON.stringify(d)))
	check(gs.flags.has("dojo_tide_f1"), "floor flags round-trip through a save")
	check(int(d["version"]) == gs.SAVE_VERSION and gs.SAVE_VERSION == 6, "SAVE_VERSION is still 6")
	check(not d.has("dojo_run") and not JSON.stringify(d).contains("dojo_run"), "the dojo run is not in the save")
	gs.dojo_run = null
