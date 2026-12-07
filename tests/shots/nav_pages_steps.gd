class_name NavPagesSteps
extends RefCounted
## v0.6 nav (Worker 2): the page steps of the `nav` and `nav_portrait` shots scenarios, kept out of shots.gd so
## the two workers' edits do not collide. Called from tests/shots/shots.gd as
##   await NavPagesSteps.run(self, g, portrait)
## with the world loaded (it loads it when it is not). Drives the real menu through `menus.goto(route)`, keys
## (landscape) or single taps (portrait: one tap = one step, NAV-SPEC section 4), prints `check` lines through
## the shots node's check_c and saves shots with its shot(). Everything is called dynamically (untyped), so this
## file compiles before the autoloads exist.

const WAIT := 0.35  ## between two taps on one spot (a second tap, never a double tap)


static func run(sh: Object, g: Node, portrait: bool) -> void:
	var tag := "p" if portrait else "l"
	var m: Object = _menus(sh)
	if m == null:
		g.set("world_pos", Vector2(1180, 900))
		g.set("has_world_pos", true)
		await sh.call("goto", g.get("WORLD_SCENE"))
		await sh.call("wait", 0.5)
		m = _menus(sh)
	if m == null or not m.has_method(&"goto"):
		_check(sh, false, "nav pages: the world has a menu with goto()")
		return
	_prepare(g)
	await _popples(sh, g, m, portrait, tag)
	await _party(sh, g, m, portrait, tag)
	await _bag(sh, g, m, portrait, tag)
	await _scroll(sh, g, m, portrait, tag)
	m.call(&"goto", "hero/road")
	await sh.call("wait", 0.3)
	await sh.call("shot", "nav-pages-hero-road-%s" % tag)
	m.call(&"close")
	await sh.call("wait", 0.3)


static func _menus(sh: Object) -> Object:
	var cs: Node = (sh as SceneTree).current_scene
	return cs.get("menus") if cs and cs.get("menus") != null else null


static func _check(sh: Object, ok: bool, msg: String) -> void:
	if sh.has_method(&"check_c"):
		sh.call(&"check_c", ok, msg)
	else:
		print(("  ok   " if ok else "  FAIL ") + msg)


static func _page(m: Object) -> Object:
	return m.call(&"current_page") if m.has_method(&"current_page") else m.get("_content")


## A page-local point to UI units on screen (the page is a Control inside the menu's CanvasLayer).
static func _ui(page: Object, local: Vector2) -> Vector2:
	return (page as Control).get_global_transform() * local


static func _tap_local(sh: Object, page: Object, local: Vector2) -> void:
	await sh.call("tap", _ui(page, local))
	await sh.call("wait", WAIT)


## A hurt Popple to give tea to, three teas, and a ready skill card.
static func _prepare(g: Node) -> void:
	var ms: Array = g.get("party").members
	if ms.size() > 1:
		var p: Popple = ms[1]
		p.hp = maxi(1, p.max_hp() / 3)
	g.get("bag").items["tea"] = 3
	var eq: Array = g.get("equipped")
	if not eq.is_empty():
		g.get("skill_progress").uses[String(eq[0])] = 30


static func _popples(sh: Object, g: Node, m: Object, portrait: bool, tag: String) -> void:
	m.call(&"goto", "popples")
	await sh.call("wait", 0.3)
	var pg := _page(m)
	await sh.call("shot", "nav-pages-popples-%s" % tag)
	var rows: Array = pg.get("rows")
	var first := -1
	for i in rows.size():
		if not String(rows[i].get("text", "")).begins_with("Evolve"):
			first = i
			break
	_check(sh, first >= 0, "Popples: party members are listed")
	var second: Popple = g.get("party").members[1] if g.get("party").members.size() > 1 else null
	if portrait:
		await _tap_local(sh, pg, (pg.call(&"row_rect", first + 1) as Rect2).get_center())  # one tap: its actions
	else:
		await sh.call("key", KEY_D)
		await sh.call("key", KEY_J)
	_check(sh, String(pg.get("mode")) == "actions", "Popples: %s on a member opens Bring out / Evolution line / Use item" % ("one tap" if portrait else "J"))
	var acts: Array = (pg.get("rows") as Array).map(func(r: Dictionary) -> String: return String(r.get("text", "")))
	_check(sh, acts.has("Bring out") and acts.has("Use item"), "Popples: the action list (%s)" % ", ".join(acts))
	await sh.call("shot", "nav-pages-popples-actions-%s" % tag)
	if portrait:
		await _tap_local(sh, pg, (pg.call(&"row_rect", 0) as Rect2).get_center())  # one tap: Bring out
	else:
		await sh.call("key", KEY_J)
	await sh.call("wait", 0.2)
	_check(sh, second != null and g.get("party").members[0] == second, "Popples: Bring out puts it in front")


static func _bag(sh: Object, g: Node, m: Object, portrait: bool, tag: String) -> void:
	m.call(&"goto", "bag")
	await sh.call("wait", 0.3)
	var pg := _page(m)
	await sh.call("shot", "nav-pages-bag-%s" % tag)
	var hurt: Popple = g.get("party").members[2] if g.get("party").members.size() > 2 else g.get("party").members[0]
	hurt.hp = maxi(1, hurt.max_hp() / 3)
	var hp0 := hurt.hp
	var tea0: int = g.get("bag").count("tea")
	if portrait:
		await _tap_local(sh, pg, (pg.call(&"filter_rect", 1) as Rect2).get_center())
		await _tap_local(sh, pg, (pg.call(&"cell_rect", 0) as Rect2).get_center())  # one tap: the target list
	else:
		await sh.call("key", KEY_J)
	_check(sh, String(pg.get("mode")) == "targets", "Bag: Use opens the target list")
	var ti := 1 + (g.get("party").members as Array).find(hurt)  # the hero is row 0, then the party in order
	if portrait:
		pg.call(&"build")
		await sh.call("shot", "nav-pages-bag-target-%s" % tag)
		await _tap_local(sh, pg, (pg.call(&"row_rect", ti) as Rect2).get_center())  # one tap: gives one
	else:
		for k in 8:
			if int(pg.get("sel")) == ti:
				break
			await sh.call("key", KEY_S)
		await sh.call("shot", "nav-pages-bag-target-%s" % tag)
		await sh.call("key", KEY_J)
	await sh.call("wait", 0.2)
	_check(sh, g.get("bag").count("tea") == tea0 - 1 and hurt.hp > hp0, "Bag: one tea healed %s (%d -> %d HP)" % [hurt.display_name(), hp0, hurt.hp])
	await sh.call("shot", "nav-pages-bag-given-%s" % tag)


static func _scroll(sh: Object, g: Node, m: Object, portrait: bool, tag: String) -> void:
	for ch in ["log", "dojos", "journey"]:
		m.call(&"goto", "scroll/" + ch)
		await sh.call("wait", 0.3)
		await sh.call("shot", "nav-pages-scroll-%s-%s" % [ch, tag])
	m.call(&"goto", "scroll/skills")
	await sh.call("wait", 0.3)
	var pg := _page(m)
	await sh.call("shot", "nav-pages-scroll-skills-%s" % tag)
	var rows: Array = pg.get("rows")
	var card := -1
	for i in rows.size():
		var sd: SkillData = rows[i]["skill"]
		if not bool(rows[i].get("locked", false)) and not g.get("skill_progress").can_evolve(sd.id, int(g.get("hero_level"))) and i > 0 and (g.call(&"slot_skills") as Array).has(sd.id):  # v0.6.1: the dash lives on its own key, not Q/E/F
			card = i
			break
	if card < 0:
		_check(sh, false, "Skills: a card that can be picked up")
		return
	var want: StringName = (rows[card]["skill"] as SkillData).id
	if portrait:
		await _tap_local(sh, pg, (pg.call(&"card_rect", card) as Rect2).get_center())
		await sh.call("shot", "nav-pages-skills-picked-%s" % tag)
		await _tap_local(sh, pg, (pg.call(&"slot_rect", 1) as Rect2).get_center())
	else:
		for k in 40:
			if int(pg.get("sel")) == card:
				break
			await sh.call("key", KEY_S)
		await sh.call("key", KEY_J)
		_check(sh, bool(pg.call(&"wants_slot_keys")), "Skills: J picks the card up")
		await sh.call("shot", "nav-pages-skills-picked-%s" % tag)
		await sh.call("key", KEY_E)
	await sh.call("wait", 0.2)
	_check(sh, (g.get("equipped") as Array)[1] == want, "Skills: the picked card is set to E")


## v0.7: the Party screen (popples/party): roster with quips, the sheet (nature, chart), the 3 artifact slots and
## the equip list with its live preview. Landscape drives it with keys, portrait with single taps.
static func _party(sh: Object, g: Node, m: Object, portrait: bool, tag: String) -> void:
	var ms: Array = g.get("party").members
	if ms.is_empty():
		return
	var p: Popple = ms[0]
	for id in ["ember_fang", "feather_anklet", "dew_bell", "spring_coil"]:
		g.call(&"add_artifact", id)
	_check(sh, p.nature != "" and not PoppleKit.nature(p.nature).is_empty(), "Party: a party Popple has a nature (%s)" % p.nature)
	_check(sh, m.call(&"goto", "popples/party", str(p.uid)) and m.get("route") == "popples/party", "Party: the route opens")
	await sh.call("wait", 0.3)
	var pg := _page(m)
	_check(sh, int(pg.get("unit")) == 1, "Party: opens on the Popple it was asked for")
	await sh.call("shot", "party-sheet-%s" % tag)
	var before := p.stats().pwr
	var move0 := PoppleKit.move_of(p)
	if portrait:
		await _tap_local(sh, pg, (pg.call(&"slot_rect", 0) as Rect2).get_center())
	else:
		await sh.call("key", KEY_J)
		await sh.call("key", KEY_J)
	await sh.call("wait", 0.2)
	_check(sh, String(pg.get("mode")) == "pick", "Party: a slot opens the equip list")
	var list: Array = pg.get("_list")
	var at := -1
	for i in list.size():
		if String(list[i]["id"]) == "ember_fang":
			at = i
	_check(sh, at >= 0, "Party: the equip list shows owned artifacts")
	pg.set("pick", at)
	(pg as CanvasItem).queue_redraw()
	await sh.call("wait", 0.2)
	await sh.call("shot", "party-equip-%s" % tag)
	if portrait:
		await _tap_local(sh, pg, (pg.call(&"pick_rect", at) as Rect2).get_center())
	else:
		await sh.call("key", KEY_J)
	await sh.call("wait", 0.2)
	_check(sh, String(p.artifacts[0]) == "ember_fang" and p.stats().pwr == before + 6, "Party: equipping adds the artifact's stats (POW %d > %d)" % [before, p.stats().pwr])
	_check(sh, int(g.call(&"artifact_free", "ember_fang")) == 0, "Party: a worn artifact counts as in use")
	g.call(&"equip_artifact", p, 1, "feather_anklet")
	g.call(&"equip_artifact", p, 2, "lantern_bead")
	_check(sh, PoppleKit.move_of(p) == move0 + 1, "Party: the Feather Anklet adds a Move cell")
	_check(sh, ms.size() < 2 or not bool(g.call(&"equip_artifact", ms[1], 0, "ember_fang")), "Party: the only copy cannot be worn twice")
	var d: Dictionary = p.to_dict()
	var back := Popple.from_dict(d, g.get("db"))
	_check(sh, back.nature == p.nature and back.artifacts == p.artifacts, "Party: nature and artifacts survive the save")
	m.call(&"goto", "popples/party", str(p.uid))
	await sh.call("wait", 0.3)
	await sh.call("shot", "party-worn-%s" % tag)
	pg = _page(m)
	pg.set("unit", 0)
	pg.call(&"build")
	await sh.call("wait", 0.2)
	await sh.call("shot", "party-hero-%s" % tag)
	for i in 3:  # leave the Popple as it was for the steps that follow
		g.call(&"equip_artifact", p, i, "")
