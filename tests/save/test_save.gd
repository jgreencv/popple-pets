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
	_v06_story_save_tests(gs)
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


## v0.6 story: the hero's own name is saved additively; saves from before v0.6 start after the Froggle tutorial.
func _v06_story_save_tests(gs: Node) -> void:
	print("save tests (v0.6 story)")
	# a v0.5 save (version 6, no hero_name key) mid-chain: Froggle was a starter, the Keeper already talked to
	gs.from_dict({"version": 6, "hero": "boy", "party": [{"uid": 910, "species": "foxkit", "level": 7}, {"uid": 911, "species": "froggle", "level": 6}],
		"flags": ["act1_crossed", "act1_woke", "act1_talked"], "dream_seen": ["crossing", "first_rest"]})
	check(gs.hero_name() == "Zeke", "v0.5 save: the boy is called Zeke")
	check(gs.flags.has(StoryAct1.FROGGLE_FLAG) and gs.flags.has(StoryAct1.SKIPPED_FLAG), "v0.5 save: the Froggle tutorial counts as done")
	check(StoryAct1.current(gs.flags) == "mount" and not StoryAct1.road_open(gs.flags), "v0.5 save: the goal line goes on from the mount step")
	check(gs.party.members.size() == 2, "v0.5 save: the party is unchanged")
	# a v0.5 save that had already opened scene 2: the road stays open
	gs.from_dict({"version": 6, "hero": "girl", "flags": ["act1_talked", "act1_mounted", "act1_scene2_open"], "dojos": ["tide"]})
	check(gs.hero_name() == "Mika" and StoryAct1.road_open(gs.flags) and StoryAct1.current(gs.flags) == "" and StoryAct1.goal_line(gs.flags) == "", "v0.5 save with scene 2 open: road open, no goal line")
	# a v0.6 save mid-tutorial keeps its flags and the typed name
	gs.create_character("girl", "hunfolk", "wizard")
	gs.set_hero_name("  Nova  ")
	gs.flags.append(StoryAct1.WOKE_FLAG)
	var d: Dictionary = JSON.parse_string(JSON.stringify(gs.to_dict()))
	check(String(d.get("hero_name", "?")) == "Nova", "the typed name is saved as hero_name")
	gs.from_dict(d)
	check(gs.hero_name() == "Nova" and StoryAct1.in_tutorial(gs.flags) and StoryAct1.current(gs.flags) == "froggle", "a v0.6 save mid-tutorial loads as it was")
	gs.set_hero_name("Mika")
	check(String(gs.to_dict()["hero_name"]) == "" and gs.hero_name() == "Mika", "typing the default name stores no custom name")
	# the tutorial skip: Froggle contracted, the opening flags set
	gs.create_character("boy", "hunfolk", "swordsman")
	gs.apply_tutorial_skip()
	var fr := false
	for p in gs.party.members:
		fr = fr or String(p.species.id) == "froggle"
	check(fr and not StoryAct1.in_tutorial(gs.flags) and StoryAct1.current(gs.flags) == "talk", "skip the tutorial: Froggle in the party, next goal the Lantern Keeper")
