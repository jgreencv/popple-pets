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
	Game.from_dict(keep)
	print("failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
