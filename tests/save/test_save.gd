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
	_v06_env_tests(gs)  # v0.6 environment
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


# --- v0.6 environment ---
## Areas in the save: an old v6 save (no area) loads in Suiren at its pos; a save in a built area returns there;
## Suiren's exploration survives a round trip through another area; an area this build lacks wakes at the docks.
func _v06_env_tests(gs: Node) -> void:
	print("save tests (v0.6 environment)")
	var used_fixture := not WorldDB.has_data(WorldDB.DEFAULT_ROOT)
	if used_fixture:
		WorldDB.reset(WorldDB.FIXTURE_ROOT)
	var db := WorldDB.shared()
	var town := ""
	for id in db.area_ids():
		if not db.is_scene_backed(id):
			town = id
			break
	var suiren_cells := PackedByteArray([0, 1, 1, 0, 1, 0, 0, 1])
	gs.from_dict({"version": 6, "hero": "boy", "pos": [700, 664], "has_pos": true, "explored": Marshalls.raw_to_base64(suiren_cells)})
	check(gs.area == "suiren" and gs.world_pos == Vector2(700, 664) and gs.has_world_pos, "v6 save with no area: Suiren at its old pos")
	check(gs.area_scene(gs.area) == gs.WORLD_SCENE and gs.exploration.visited == suiren_cells, "v6 save: the Suiren scene and its exploration")
	check(town != "", "a built area to save in (%s)" % town)
	gs.v06_enter_area(town)
	var town_cells := PackedByteArray([1, 1, 0, 0, 0, 1])
	gs.exploration.visited = town_cells
	gs.world_pos = Vector2(1234, 567)
	var d: Dictionary = JSON.parse_string(JSON.stringify(gs.to_dict()))
	check(d["area"] == town and Marshalls.base64_to_raw(String(d["explored"])) == suiren_cells, "save in %s writes the area; explored stays Suiren's" % town)
	check((d["areas_seen"] as Array).has("suiren") and (d["areas_seen"] as Array).has(town) and d["explored_areas"].has(town), "save writes areas_seen and explored_areas")
	gs.from_dict({"version": 6, "hero": "girl"})
	check(gs.area == "suiren" and gs.exploration.visited.is_empty(), "loading another save resets the area")
	gs.from_dict(d)
	check(gs.area == town and gs.world_pos == Vector2(1234, 567) and gs.exploration.visited == town_cells, "reload returns to %s at its pos with its exploration" % town)
	check(gs.call("_v06_scene_for", gs.WORLD_SCENE) == gs.AREA_SCENE, "the world scene routes to area.tscn for %s" % town)
	gs.v06_enter_area("suiren")
	check(gs.exploration.visited == suiren_cells and gs.explored_areas.get(town) == town_cells, "Suiren's exploration survives a round trip through %s" % town)
	var d2: Dictionary = gs.to_dict()
	d2["area"] = "no_such_area"
	gs.from_dict(d2)
	check(gs.area == "suiren" and not gs.has_world_pos, "an unknown area loads at the Suiren docks")
	check(not gs.travel("no_such_area", ""), "travel refuses an unknown area")
	if used_fixture:
		WorldDB.reset(WorldDB.DEFAULT_ROOT)
