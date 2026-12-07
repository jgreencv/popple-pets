extends "res://tests/shots/shots.gd"
## v06 look and effect screenshots (needs a display; on Linux use xvfb-run):
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots_v06.gd -- OUTDIR look
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tests/shots/shots_v06.gd -- OUTDIR fx
## look: both heroes x 5 races x the 5 start classes + blade_master + lumen_lancer at look tier 1, facing s, e, n;
##       then the same classes as Hunfolk at look tiers 2 and 3. One PNG each: look-<hero>-<race>-<class>-t<n>-<dir>.png
## fx  : every v06 SkillFX kind once, Bond Stack at 1 / 3 / 5, each race active through its real skill.
## races (v0.6.1, run at 960x540 and 540x960): both heroes x 5 races: the creation screen on the race row, then
##       for 2 classes x look tiers 1 and 3: world idle s / e / n, a walk, an attack, a skill and the Bag page;
##       a roll, the dojo entrance and the tactics battle start at tier 1. races-<hero>-<race>-<what>.png;
##       slice 2: the creation weapon step (short list), roll frames f0 / f2 / f5 in s and e, and the race riding
##       akarima / whalesy / kazetsuru (+ kazetsuru flying) in s, e, n. `races_create` = only the creation shots.
##       index entries are [x, y, kind, window px per sheet px]: kind "world" (feet), "ui" (the creation preview's
##       feet), "face" (the Bag target list's hero face) or "page" (whole screen).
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
	elif scenario == "races":
		await _races(g)
	elif scenario == "races_create":
		await _races(g, true)
	else:
		print("shots_v06: unknown scenario ", scenario, " (look | fx | races)")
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


# ---------------------------------------------------------------- v0.6.1 races

const RACE_LOOKS := [["sword_master_spear", 1], ["light_bearer", 1], ["sword_master_spear", 3], ["light_bearer", 3]]
var race_report: Array = []


## index entry for a world shot: feet in window px plus window px per sheet px (the camera zoom varies by area).
func _race_mark(shot_name: String, n: Node2D) -> void:
	var p := to_screen(n, n.global_position)
	var vp := n.get_viewport()
	var z := (vp.get_final_transform() * vp.get_canvas_transform()).get_scale().x
	index[shot_name] = [p.x, p.y, "world", z * 0.5]


func _ui_mark(shot_name: String, n: CanvasItem, p: Vector2) -> void:
	var q := n.get_viewport().get_final_transform() * p
	index[shot_name] = [q.x, q.y, "ui"]


func _races(g: Node, create_only := false) -> void:
	for hero in ["boy", "girl"]:
		for race in RACES:
			if create_only:
				await _enter(g, hero, race, "sword_master_spear", 1)
				await _race_create(hero, race, "races-%s-%s" % [hero, race])
			else:
				await _race_set(g, hero, race)
	for l in race_report:
		print("races: ", l)


func _race_set(g: Node, hero: String, race: String) -> void:
	var pre := "races-%s-%s" % [hero, race]
	await _enter(g, hero, race, "sword_master_spear", 1)
	await _race_create(hero, race, pre)
	var first := true
	for lk in RACE_LOOKS:
		var cls := String(lk[0])
		var tier := int(lk[1])
		g.create_character(hero, race, cls)
		g.hero_level = HeroVisual.look_tier_min_level(tier)
		var h := _hero()
		h.global_position = SPOT
		h.setup(hero)
		var tag := "%s-%s-t%d" % [pre, cls, tier]
		await wait(0.2)
		var look := h.get_node_or_null(^"HeroLook")
		var visual: SpriteSet = h.get("visual")
		race_report.append("%s: visual %s look_tier %d swaps %d trait_node %s kit_node %s tag %s" % [tag, visual.id, visual.look_tier,
			visual.palette_from.size(), h.get_node_or_null(^"Sprite/RaceTrait") != null, h.get_node_or_null(^"Sprite/ClassKit") != null,
			is_instance_valid(h.get("_tag")) and (h.get("_tag") as CanvasItem).visible])
		for d in FACINGS:
			h.facing = FACINGS[d]
			h.call("_idle")
			await wait(0.22)
			_race_mark(tag + "-idle-" + d, h)
			await shot(tag + "-idle-" + d)
		Input.action_press(&"move_right")
		await wait(0.25)
		_race_mark(tag + "-walk", h)
		await shot(tag + "-walk")
		Input.action_release(&"move_right")
		await wait(0.3)
		h.global_position = SPOT
		await press(&"attack")
		await wait(0.1)
		_race_mark(tag + "-attack", h)
		await shot(tag + "-attack")
		await wait(0.6)
		h.global_position = SPOT
		await press(&"skill_1")
		await wait(0.15)
		_race_mark(tag + "-skill", h)
		await shot(tag + "-skill")
		await wait(0.9)
		if first:
			h.global_position = SPOT
			await press(&"dodge")
			await wait(0.1)
			_race_mark(tag + "-roll", h)
			await shot(tag + "-roll")
			await wait(0.6)
		var m: Object = current_scene.get(&"menus")
		if m != null:
			# the Bag's Use target list: row 0 is the hero's face, cropped from the field sheet (SheetLoader.portrait)
			g.bag.items["tea"] = 3
			m.call(&"goto", "bag")
			await wait(0.35)
			await key(KEY_J)
			await wait(0.3)
			var pg: Object = m.call(&"current_page") if m.has_method(&"current_page") else m.get("_content")
			var face := Vector2.ZERO
			if pg != null and pg.has_method(&"row_rect") and String(pg.get("mode")) == "targets":
				var rr: Rect2 = pg.call(&"row_rect", 0)
				var q := (pg as Control).get_viewport().get_final_transform() * ((pg as Control).get_global_transform() * (rr.position + Vector2(14, 28)))
				face = q
			index[tag + "-bag"] = [face.x, face.y, "face" if face != Vector2.ZERO else "page"]
			await shot(tag + "-bag")
			m.call(&"close")
			await wait(0.3)
		first = false
	# v0.6.1 slice 2: roll frames and the three mounts (tier 1, first class)
	g.create_character(hero, race, String(RACE_LOOKS[0][0]))
	g.hero_level = 1
	var hr := _hero()
	hr.global_position = SPOT
	hr.setup(hero)
	await wait(0.2)
	await _race_rolls(hr, pre)
	await _race_mounts(g, hr, hero, race, pre)
	# dojo entrance and the tactics battle start (Game.hero_sheets: no kit overlay there)
	g.create_character(hero, race, "sword_master_spear")
	for id in [&"ripplet", &"dipdot"]:
		g.party.add(Popple.create(g.db.get_species(id), 5))
	await goto(g.ENTRANCE_SCENE)
	await wait(1.2)
	index[pre + "-entrance"] = [0, 0, "page"]
	await shot(pre + "-entrance")
	await goto(g.BATTLE_SCENE)
	var b: Node = current_scene
	for i in 120:
		if b.get("mode") == 1:
			break
		await wait(0.25)
	await wait(0.3)
	index[pre + "-battle"] = [0, 0, "page"]
	await shot(pre + "-battle")

## Creation screen with this race's row selected, then the Sword Master weapon step (a short list: the preview
## sits lower). The 2x preview is the race's own sheet. Writes <pre>-create and <pre>-create-weapon.
func _race_create(hero: String, race: String, pre: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	current_scene.add_child(layer)
	var cp: Control = load("res://scripts/ui/creation.gd").new()  # loaded at run time: it needs the Layout autoload
	layer.add_child(cp)
	cp.begin(hero)
	var races: Array = cp.get("_races")
	for i in races.size():
		if String(races[i].id) == race:
			cp.set("sel", i)
	for step in ["race", "weapon"]:
		var name := pre + ("-create" if step == "race" else "-create-weapon")
		if step == "weapon":
			cp.set("_race", races[int(cp.get("sel"))])
			cp.set("_path", "sword_master")
			cp.set("step", "weapon")
			cp.set("sel", 1)
		cp.call("_refresh")
		await wait(0.3)
		var big := cp.get("_big") as AnimatedSprite2D
		_ui_mark(name, cp, big.global_position)
		index[name].append(cp.get_viewport().get_final_transform().get_scale().x * big.scale.x)
		await shot(name)
		# preview box (UI units) against the rows and the title: left / top edge of the sprite's used rect
		var last: Rect2 = cp.call("_row_rect", int(cp.call("_rows")) - 1)
		race_report.append("%s: preview feet %s, up %.0f, rows end x %.0f, last row end y %.0f, card top %.0f" % [name, big.position,
			float(cp.get("_big_up") if cp.get("_big_up") != null else -1), last.end.x, last.end.y, (cp.call("_detail_rect") as Rect2).position.y])
	var sv: SpriteSet = HeroVisual.resolve(hero, race, "sword_master_spear")
	race_report.append("%s %s: set %s (baked %s, tint %.2f), creation preview sheets match %s" % [hero, race, sv.id, sv.traits_baked,
		sv.tint_strength, (cp.get("_big") as AnimatedSprite2D).get_meta(&"sheets", PackedStringArray()) == HeroVisual.resolve(hero, race, "sword_master_sword").sheets])
	layer.queue_free()
	await wait(0.1)


## v0.6.1 slice 2: roll frames f0 / f2 / f5 facing s and e, held still (the hero's own processing paused so the
## frame stays; the overlays keep running and must hide on the tumbling row).
func _race_rolls(h: Node2D, pre: String) -> void:
	var spr := h.get("_sprite") as AnimatedSprite2D
	var anim_node := h.get_node_or_null(^"Anim")
	h.set_process(false)
	h.set_physics_process(false)
	if anim_node:
		anim_node.set_process(false)
		anim_node.set_physics_process(false)
	for d in ["s", "e"]:
		for f in [0, 2, 5]:
			spr.flip_h = false
			spr.play(StringName("roll_" + d))
			spr.stop()
			spr.animation = StringName("roll_" + d)
			spr.frame = f
			await wait(0.12)
			var name := "%s-roll-%s-f%d" % [pre, d, f]
			_race_mark(name, h)
			await shot(name)
	h.set_process(true)
	h.set_physics_process(true)
	if anim_node:
		anim_node.set_process(true)
		anim_node.set_physics_process(true)
	h.call("_idle")


## v0.6.1 slice 2: the race riding each mount (Mount.rider_sheet -> HeroVisual.rider_sheet), facing s, e and n;
## Kazetsuru also airborne (fly rows). The hero sprite hides as when really mounted.
func _race_mounts(_g: Node, h: Node2D, hero: String, race: String, pre: String) -> void:
	h.visible = false
	for id in ["akarima", "whalesy", "kazetsuru"]:
		var m: Node2D = load("res://scripts/actors/mount.gd").call(&"make", id, hero)  # run time: Mount needs the Game autoload
		m.position = SPOT
		h.get_parent().add_child(m)
		m.call(&"set_ridden", true)
		var fallback := String((MountRules.info(id).get("ridden", {}) as Dictionary).get(hero, ""))
		race_report.append("%s-mount-%s: rider %s (race sheet %s)" % [pre, id, m.get("_sheet"), String(m.get("_sheet")) != fallback])
		for fly in ([false, true] if id == "kazetsuru" else [false]):
			m.call(&"set_airborne", fly)
			for d in FACINGS:
				m.call(&"play_state", false, FACINGS[d])
				await wait(0.25)
				var name := "%s-mount-%s%s-%s" % [pre, id, "-fly" if fly else "", d]
				_race_mark(name, m)
				await shot(name)
		m.queue_free()
		await wait(0.05)
	h.visible = true
