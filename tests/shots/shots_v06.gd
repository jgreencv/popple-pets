extends "res://tests/shots/shots.gd"
## v06 look and effect screenshots (needs a display; on Linux use xvfb-run):
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots_v06.gd -- OUTDIR look
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots_v06.gd -- OUTDIR fx
## look: both heroes x 5 races x the 5 start classes + blade_master + lumen_lancer at look tier 1, facing s, e, n;
##       then the same classes as Hunfolk at look tiers 2 and 3. One PNG each: look-<hero>-<race>-<class>-t<n>-<dir>.png
## fx  : every v06 SkillFX kind once, Bond Stack at 1 / 3 / 5, each race active through its real skill.
## Both write OUTDIR/<scenario>-index.json = {shot name: [hero x, hero y]} in window pixels, which
## assets_src/v06/contact_v06.py uses to crop the contact sheets.

const CLASSES := ["sword_master_sword", "sword_master_spear", "sword_master_bow", "light_bearer", "beast_tamer", "blade_master", "lumen_lancer"]
const RACES := ["hunfolk", "sagiri", "rillkin", "iwabe", "yomayu"]
const FACINGS := {"s": Vector2.DOWN, "e": Vector2.RIGHT, "n": Vector2.UP}
const SPOT := Vector2(1180, 650)

var index: Dictionary = {}


func _run() -> void:
	var g := game()
	if scenario == "look":
		await _look(g)
	elif scenario == "fx":
		await _fx(g)
	else:
		print("shots_v06: unknown scenario ", scenario, " (look | fx)")
	var f := FileAccess.open(out.path_join(scenario + "-index.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(index))
		f.close()
	quit()


## Nothing may walk up and hit the hero mid-shot.
func _calm() -> void:
	for w in get_nodes_in_group(&"wilds"):
		w.queue_free()


func _hero() -> Node2D:
	return get_first_node_in_group(&"player") as Node2D


func _mark(shot_name: String, n: Node2D) -> void:
	var p := to_screen(n, n.global_position)
	index[shot_name] = [p.x, p.y]


func _enter(g: Node, hero: String, race: String, cls: String, level: int) -> Node2D:
	g.create_character(hero, race, cls)
	g.hero_level = level
	g.world_pos = SPOT
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	await wait(0.3)
	_calm()
	return _hero()


func _look(g: Node) -> void:
	var combos: Array = []
	for hero in ["boy", "girl"]:
		for cls in CLASSES:
			for race in RACES:
				combos.append([hero, race, cls, 1])
			for tier in [2, 3]:
				combos.append([hero, "hunfolk", cls, tier])
	var h := await _enter(g, "boy", "hunfolk", CLASSES[0], 1)
	_calm()
	for c in combos:
		var level := HeroVisual.look_tier_min_level(int(c[3]))
		# same world, new character: the hero re-dresses through its own setup() -> HeroLook.attach()
		g.create_character(c[0], c[1], c[2])
		g.hero_level = level
		h = _hero()
		if h == null:
			h = await _enter(g, c[0], c[1], c[2], level)
		h.global_position = SPOT
		h.setup(String(c[0]))
		for d in FACINGS:
			h.facing = FACINGS[d]
			h.call("_idle")
			await wait(0.22)
			var shot_name := "look-%s-%s-%s-t%d-%s" % [c[0], c[1], c[2], c[3], d]
			_mark(shot_name, h)
			await shot(shot_name)
	print("look tiers: ", HeroVisual.LOOK_TIER_LEVELS, " names ", [HeroVisual.look_tier_name(1), HeroVisual.look_tier_name(2), HeroVisual.look_tier_name(3)])


func _fx(g: Node) -> void:
	var h := await _enter(g, "boy", "hunfolk", "beast_tamer", 60)
	for id in [&"ripplet", &"dipdot"]:
		g.party.add(Popple.create(g.db.get_species(id), 5))
	h = await _enter_keep(g)
	h.facing = Vector2.RIGHT
	h.call("_idle")
	await wait(0.4)
	var host := h.get_parent()
	var at := h.global_position
	var mid := at + Vector2(0, -18)
	var kinds := {
		"javelin": {"to": Vector2(70, 0)}, "spear_thrust": {"dir": Vector2.RIGHT, "r1": 52.0},
		"knife": {"to": Vector2(52, 0)}, "light_spear": {"to": Vector2(64, 0)},
		"light_spear-twin": {"to": Vector2(60, 0), "count": 2}, "light_spear-volley": {"to": Vector2(64, 0), "count": 5},
		"propel": {"dir": Vector2.RIGHT, "r0": 8.0, "r1": 56.0}, "shogun_draw": {"to": Vector2(72, 0)},
		"bond_stack": {"count": 3, "r1": 14.0, "ground": true}, "bow_release": {"dir": Vector2.RIGHT, "r1": 70.0},
		"hearth_ring": {"r0": 8.0, "r1": 44.0, "ground": true}, "heron_mark": {"ground": true, "offset": Vector2(40, 0)},
		"slipstream": {"dir": Vector2.RIGHT, "r0": 10.0, "r1": 50.0}, "stone_brace": {"r1": 16.0, "ground": true},
		"rekindle": {"r0": 4.0, "r1": 24.0, "ground": true, "offset": Vector2(36, 0)},
		"no_such_kind": {},
	}
	for k in kinds:
		var o: Dictionary = (kinds[k] as Dictionary).duplicate()
		var pos: Vector2 = (at if o.get("ground", false) else mid) + (o.get("offset", Vector2.ZERO) as Vector2)
		o["life"] = 1.2
		var kind := String(k).split("-")[0]
		for phase in [0.25, 0.6]:
			var fx := SkillFX.spawn(host, kind, pos, o)
			await wait(1.2 * phase)
			var shot_name := "fx-%s-%d" % [k, int(phase * 100)]
			_mark(shot_name, h)
			await shot(shot_name)
			if is_instance_valid(fx):
				fx.queue_free()
			await wait(0.1)
	# the unknown kind must be gone on its own after its life
	var ghost := SkillFX.spawn(host, "no_such_kind", mid, {"life": 0.2})
	await wait(0.5)
	print("unknown SkillFX kind freed itself: ", not is_instance_valid(ghost))
	# Bond Stack on the cord and on the Popples
	for n in [1, 3, 5]:
		g.tamer.stacks = 0
		g.tamer.add(n)
		await wait(0.5)
		_mark("fx-bondstack-%d" % n, h)
		await shot("fx-bondstack-%d" % n)
	print("party nodes: ", get_nodes_in_group(&"party").size(), " auras: ", get_nodes_in_group(&"bond_stack_aura").size())
	g.tamer.stacks = 0
	# each race's active through the real skill (Worker 1's kinds calling these SkillFX kinds)
	for race in RACES:
		var hero := "girl" if race in ["sagiri", "yomayu"] else "boy"
		g.create_character(hero, race, "sword_master_sword")
		for id in [&"ripplet", &"dipdot"]:
			g.party.add(Popple.create(g.db.get_species(id), 5))
		h = await _enter_keep(g)
		await press(&"move_right", 0.12)
		var sid := StringName("race_" + race)
		var ok: bool = g.equip_skill(0, sid)
		await wait(0.2)
		await press(&"skill_1")
		await wait(0.3)
		_mark("fx-race-%s" % race, h)
		await shot("fx-race-%s" % race)
		print("race active ", race, " equipped=", ok)
		await wait(0.8)
	# the weapon swing stopgap: spear, bow, light spear, knife on the basic attack
	for cls in ["sword_master_spear", "sword_master_bow", "lumen_lancer", "beast_tamer"]:
		h = await _enter(g, "boy", "hunfolk", cls, 36)
		await press(&"move_right", 0.12)
		await press(&"attack")
		await wait(0.12)
		_mark("fx-swing-%s" % cls, h)
		await shot("fx-swing-%s" % cls)
		await wait(0.5)


## (Re)enter the world with the current character and party.
func _enter_keep(g: Node) -> Node2D:
	g.world_pos = SPOT
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	await wait(0.5)
	_calm()
	return _hero()
