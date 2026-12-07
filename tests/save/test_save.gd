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
	check(gs.hero_class == "sword_master_spear" and gs.race == "rillkin" and gs.path_id() == "sword_master" and gs.loadouts.current() == gs.default_loadout(), "a v0.4b hero round-trips through a save")  # v0.6.1: the dash has its own key
	_harvest_tests(gs)
	_v06_story_save_tests(gs)
	_v06_systems_tests(gs)
	_v06_dojo_save_tests(gs)  # v0.6 dojo
	_v06_env_tests(gs)  # v0.6 environment
	_nav_equipment_tests(gs)  # v0.6 nav
	_complete_contract_tests(gs)  # integrator
	_v061_dash_tests(gs)  # v0.6.1 live-combat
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
	var w900: Popple = gs.harvest_state.expeditions[0]["workers"][0]
	var xp_before: int = Progression.xp_between(1, w900.level) + w900.xp
	var hero_before: int = Progression.xp_between(1, gs.hero_level) + gs.hero_xp
	var r: Dictionary = gs.harvest_collect(0)
	check(not r.is_empty() and gs.party.get_uid(900) != null and gs.party.get_uid(901) != null, "collect brings the crew back")
	# v0.6 systems: workers gain XP on return (paid by time away), the hero a share, and the trip counts
	var back: Popple = gs.party.get_uid(900)
	check(int(r.get("xp", 0)) > 0 and Progression.xp_between(1, back.level) + back.xp > xp_before, "v0.6: workers gain XP on return (+%d to the crew)" % int(r.get("xp", 0)))
	check(Progression.xp_between(1, gs.hero_level) + gs.hero_xp > hero_before, "v0.6: the hero gets a share of the Harvest XP")
	check(int(back.counters.get("harvest", 0)) == 1, "v0.6: the trip counts toward Harvest evolution triggers")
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
	check(gs.flags.has(StoryAct1.FOX_FLAG), "v0.5 save: keeps its Fox Kit and counts Suzu's gift as given")
	# a v0.5 save that had already opened scene 2: the road stays open
	gs.from_dict({"version": 6, "hero": "girl", "flags": ["act1_talked", "act1_mounted", "act1_scene2_open"], "dojos": ["tide"]})
	check(gs.hero_name() == "Mika" and StoryAct1.road_open(gs.flags) and StoryAct1.current(gs.flags) == "" and StoryAct1.goal_line(gs.flags) == "", "v0.5 save with scene 2 open: road open, no goal line")
	# a v0.6 save mid-tutorial keeps its flags and the typed name
	gs.create_character("girl", "hunfolk", "wizard")
	gs.set_hero_name("  Nova  ")
	gs.flags.append(StoryAct1.WOKE_FLAG)
	check(not gs.request_dream("save") and gs.dream_pending == "", "saving during the Froggle tutorial opens no Pale Keep visit")
	var d: Dictionary = JSON.parse_string(JSON.stringify(gs.to_dict()))
	check(String(d.get("hero_name", "?")) == "Nova", "the typed name is saved as hero_name")
	gs.from_dict(d)
	check(gs.hero_name() == "Nova" and StoryAct1.in_tutorial(gs.flags) and StoryAct1.current(gs.flags) == "froggle", "a v0.6 save mid-tutorial loads as it was")
	gs.set_hero_name("Mika")
	check(String(gs.to_dict()["hero_name"]) == "" and gs.hero_name() == "Mika", "typing the default name stores no custom name")
	# v0.6.1: the story path starts with no Popple; Suzu's gift adds the Fox Kit once
	gs.create_character("girl", "hunfolk", "wizard")
	gs.story_start_without_fox()
	check(gs.party.members.is_empty(), "v0.6.1: the story path wakes with no Popple")
	check(gs.give_fox_gift() and not gs.give_fox_gift(), "v0.6.1: Suzu's Fox Kit joins once")
	check(gs.party.members.size() == 1 and String(gs.party.members[0].species.id) == "foxkit" and gs.flags.has(StoryAct1.FOX_FLAG), "v0.6.1: the gift is the Fox Kit and sets act1_fox_gift")
	gs.from_dict(JSON.parse_string(JSON.stringify(gs.to_dict())))
	check(gs.party.members.size() == 1 and gs.flags.has(StoryAct1.FOX_FLAG), "v0.6.1: the gift survives save and load")
	# the tutorial skip: Froggle contracted, the opening flags set
	gs.create_character("boy", "hunfolk", "swordsman")
	gs.apply_tutorial_skip()
	var fr := false
	for p in gs.party.members:
		fr = fr or String(p.species.id) == "froggle"
	check(fr and not StoryAct1.in_tutorial(gs.flags) and StoryAct1.current(gs.flags) == "talk", "skip the tutorial: Froggle in the party, next goal the Lantern Keeper")
	var fox_kept := false
	for p in gs.party.members:
		fox_kept = fox_kept or String(p.species.id) == "foxkit"
	check(fox_kept and gs.flags.has(StoryAct1.FOX_FLAG), "v0.6.1: skip the tutorial keeps the Fox Kit (gift counted as given)")
## v0.6 systems lane: new-run levels, evolution triggers through Game, the level-up card entries, old saves.
func _v06_systems_tests(gs: Node) -> void:
	print("save tests (v0.6 systems)")
	gs.choose_hero("boy")
	check(gs.hero_level == Progression.start_level() and gs.party.members[0].level == Progression.start_level(), "a new run starts at Lv %d" % Progression.start_level())
	gs.from_dict({"version": 6, "hero": "boy"})
	check(gs.hero_level == 5, "an old save without a level keeps the old default (Lv 5)")
	gs.choose_hero("boy")
	gs.pending_levelups.clear()
	var got: int = gs.award_contract_xp(3, true)
	check(got == Progression.xp_for_contract(3, true) and gs.hero_level > 1 and not gs.pending_levelups.is_empty(), "a contract pays XP and queues the level-up card")
	var hero_card: Dictionary = gs.pending_levelups[0]
	check(hero_card.has("gains") and hero_card.has("next_skill") and String(hero_card["next_skill"]).begins_with("Next skill"), "the hero's card names the next skill (%s)" % hero_card.get("next_skill", ""))
	gs.pending_levelups.clear()
	var fr: Popple = null
	for p in gs.party.members:
		if p.species.id == &"froggle":
			fr = p
	fr.level = 5
	fr.xp = 0
	gs.award_popple_xp(fr, Stats.xp_to_next(5))
	check(fr.level == 6 and String(gs.pending_levelups[-1].get("evo", "")).contains("Nimbuffle"), "a Popple's card says what its next form still needs (%s)" % gs.pending_levelups[-1].get("evo", ""))
	check(gs.award_story_xp(1, "test_beat") > 0 and gs.award_story_xp(1, "test_beat") == 0, "a story beat pays once")
	# the rain skill through the game: field skill uses, then the evolution
	fr.bond = 45.0
	for i in int(EvoRules.flag_def("learned_rain_skill")["n"]):
		gs.evo_skill_used(fr)
	gs.evo_sync()
	check(gs.evolve_ready().has(fr), "using the skill in the field readies Froggle (learned_rain_skill now has a trigger)")
	var d: Dictionary = gs.to_dict()
	gs.from_dict(JSON.parse_string(JSON.stringify(d)))
	var fr2: Popple = null
	for p in gs.party.members:
		if p.species.id == &"froggle":
			fr2 = p
	check(fr2 != null and int(fr2.counters.get("skill", 0)) > 0 and fr2.flags.has("learned_rain_skill"), "evolution progress survives save and load")
	check(gs.evolve_popple(fr2)["ok"] and fr2.species.id == &"nimbuffle", "Froggle evolves into Nimbuffle")
	# a place and a Harvest good
	gs.evo_visit("kirimori")
	check(gs.town_index == 3 and int(fr2.counters.get("town:kirimori", 0)) == 1, "arriving in a town is remembered by the Popples out with you")
	var ott := Popple.create(gs.db.get_species(&"eddywhisk"), 18)
	ott.bond = 85.0
	gs.party.add(ott)
	gs.evo_sync()
	check(not gs.evolve_ready().has(ott), "Eddywhisk waits for a Silver eel")
	gs.harvest_state.add_goods({"silver_eel": [2, 0, 0]})
	gs.evo_sync()
	check(gs.evolve_ready().has(ott) and gs.evolve_popple(ott)["ok"] and gs.harvest_state.count("silver_eel") == 1, "the Silver eel readies Swirlwake and one is used up")
	gs.evo_visit("suiren")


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


## v0.6 nav: the additive "equipment" save key (no SAVE_VERSION bump).
func _nav_equipment_tests(gs: Node) -> void:
	print("save tests (v0.6 nav equipment)")
	gs.from_dict({"version": 6, "hero": "boy", "race": "hunfolk", "class": "swordsman", "hero_level": 12})
	check(gs.equipment != null and gs.equipment.items.size() == 7 and gs.equipment.equipped_id("weapon") == "swordsman_weapon", "a save with no equipment key loads with the starter kit")
	var base: Stats = ClassRules.hero_stats(gs.race_data(), gs.class_data(), 12)
	check(gs.hero_stats().pwr == base.pwr and gs.hero_stats().hp == base.hp, "the starter kit does not move hero stats")
	gs.from_dict({"version": 6, "hero": "girl", "race": "hunfolk", "class": "light_bearer", "hero_level": 40})
	check(gs.equipment.items.has("light_bearer_b_weapon") and gs.equipment.equipped_id("weapon") == "light_bearer_b_weapon", "a Lv 40 old save also owns (and wears) the tier B pieces")
	check(gs.hero_stats().pwr > ClassRules.hero_stats(gs.race_data(), gs.class_data(), 40).pwr, "tier B adds to hero_stats()")
	check(gs.equipment.equip("weapon", "light_bearer_weapon"), "wear the starter weapon again")
	var d: Dictionary = JSON.parse_string(JSON.stringify(gs.to_dict()))
	check(d.has("equipment") and int(d["version"]) == 6, "the save writes an equipment block, SAVE_VERSION unchanged")
	gs.from_dict(d)
	check(gs.equipment.equipped_id("weapon") == "light_bearer_weapon" and gs.equipment.equipped_id("body") == "light_bearer_b_body", "equipped pieces round-trip")
	var n0: int = gs.equipment.items.size()
	gs.hero_level = 59
	gs.hero_xp = 0
	gs.award_hero_xp(gs.hero_xp_to_next() + 1)
	check(gs.hero_level == 60 and gs.equipment.items.size() == n0 + 7 and gs.equipment.equipped_id("body") == "light_bearer_c_body", "reaching Lv 60 grants and wears tier C")
	gs.pending_levelups.clear()


## Integrator: Game.complete_contract is the shared result for field and dojo contracts.
func _complete_contract_tests(gs: Node) -> void:
	print("save tests (complete_contract)")
	gs.from_dict({"version": 6, "hero": "boy"})
	var e0: float = gs.essence
	var n0: int = gs.party.members.size() if "members" in gs.party else -1
	var where: String = gs.complete_contract(&"froggle", 3, true)
	check(where == "party" or where == "harvest", "a held contract places the Popple (%s)" % where)
	check(gs.contracted.has("froggle"), "a first contract is recorded")
	check(gs.essence <= e0, "a contract costs Essence")
	check(gs.complete_contract(&"froggle", 3, false) == "", "a broken contract returns no place")
	if n0 >= 0:
		check(gs.party.members.size() == n0 + (1 if where == "party" else 0), "a broken contract adds no Popple")


## v0.6.1 live-combat: the dash key. E goes back to a class skill; an old save's E dash drops out and refills.
func _v061_dash_tests(gs: Node) -> void:
	print("save tests (v0.6.1 dash key)")
	gs.from_dict({"version": 6, "hero": "boy", "race": "hunfolk", "class": "blade_master", "hero_level": 1,
		"loadouts": {"sets": [["bm_shogun_draw", "bm_red_line", "bm_banner_of_blades"]], "active": 0}})
	var cur: Array = gs.loadouts.current()
	check(gs.hero_class == "blade_master" and cur.size() == 3 and not cur.has(&"bm_red_line"), "old save: Red Line leaves E and E refills (%s)" % [cur])
	check(gs.skill(DashSlot.SLOT) != null and gs.skill(DashSlot.SLOT).id == &"bm_red_line", "Red Line is on the dash key")
	check(not gs.default_loadout().has(&"bm_red_line") and gs.default_loadout().size() == 3, "Blade Master's Q / E / F leave the dash out")
	check(not gs.equip_skill(1, &"bm_red_line"), "the dash can't be equipped into Q / E / F")
	var sd: SkillData = gs.skill(DashSlot.SLOT)
	var cd1: float = gs.dash_cooldown(sd)
	gs.hero_level = 2
	check(gs.dash_cooldown(sd) < cd1, "one level up: a quicker dash cooldown (%.2f < %.2f)" % [gs.dash_cooldown(sd), cd1])
	gs.from_dict({"version": 6, "hero": "girl", "race": "hunfolk", "class": "beast_tamer", "hero_level": 1})
	check(gs.skill(DashSlot.SLOT) != null and gs.skill(DashSlot.SLOT).id == &"quick_dash", "a class without a dash skill gets Quick Dash")
