class_name NavFollowupSteps
extends RefCounted
## v0.6 nav follow-up (after the integrator merged the 10 towns, 9 roads and 4 dojos): the extra steps of the `nav`
## (keys, 960x540) and `nav_portrait` (single taps, 540x960) shots scenarios, kept out of shots.gd. Called as
##   await NavFollowupSteps.run(self, g, portrait)
## 1. Scroll > Journey and Scroll > Dojos in Kirimori (town 3), Hanyao (town 7) and Tomoshibi (town 10) with 1, 2
##    and 4 dojos beaten: area name, next seal and its town, the road of towns, real town names, masters, seals.
## 2. A world harvest node goes through the shell: locked (the Harvest page names the site), then open (the
##    HarvestScreen on that site's crew picker above the Harvest page); closing it returns to the field.
## 3. Scroll > Map: the map chapter, Confirm (or a tap on the map) opens WorldMap (view) while the shell steps aside;
##    Esc / Close brings the page back.
## 4. HUD: the hint card never covers the story goal chip; the contract prompt stays on screen in landscape touch.
## Everything is called dynamically, so this file compiles before the autoloads exist.

const WAIT := 0.35


static func run(sh: Object, g: Node, portrait: bool) -> void:
	var tag := "p" if portrait else "l"
	var L: Object = sh.call("layout")
	L.set("force_touch", portrait)
	L.call("set_touch", portrait)
	await sh.call("set_window", Vector2i(540, 960) if portrait else Vector2i(960, 540))
	L.set("_applied", "")
	L.call("_on_size_changed")
	g.call("reset_run")
	g.call("choose_hero", "boy")
	g.set("hero_level", 18)
	var fl: PackedStringArray = StoryAct1.with_tutorial_skipped(PackedStringArray(g.get("flags")))
	for f in StoryAct1.skip_flags():
		if not fl.has(f):
			fl.append(f)
	for f in ["hint_mounts", "hint_launch", StoryAct1.FROGGLE_FLAG]:
		if not fl.has(f):
			fl.append(f)
	var db := WorldDB.shared()
	for id in db.town_ids():
		fl.append(StoryScript.arrival_flag(String(id)))  # no arrival talk over the menu shots
	g.set("flags", fl)
	var ids: PackedStringArray = []
	for v in DreamKeep.visits():
		ids.append(String(v.get("id", "")))
	g.set("dream_seen", ids)
	var seen := PackedStringArray(["suiren", "road_1_2", "town_2", "road_2_3", "kirimori"])
	g.set("areas_seen", seen)
	# 1a. Kirimori, town 3, the Ember Tide seal won: the next seal is in this town
	await _go(sh, g, "kirimori", PackedStringArray(["tide"]))
	await _journey(sh, g, portrait, "kirimori", "Frost Mist Temple", "Kirimori", "nav-fu-journey-kirimori-%s" % tag)
	await _dojos(sh, g, portrait, 1, "nav-fu-dojos-kirimori-%s" % tag)
	# 2. the Kirimori tea terraces: locked, then open, both through the shell
	await _harvest_node(sh, g, portrait, tag)
	# 1b. Hanyao, town 7, two seals; Kirimori's explored share shows in the ledger
	for id in ["road_3_4", "town_4", "road_4_5", "town_5", "road_5_6", "town_6", "road_6_7", "hanyao"]:
		seen.append(id)
	g.set("areas_seen", seen)
	var ex: Dictionary = g.get("explored_areas")
	var lay: AreaLayout = db.layout("town_2")
	var vis := PackedByteArray()
	vis.resize(lay.w * lay.h)
	for i in vis.size() / 3:
		vis[i] = 1
	ex["town_2"] = vis
	await _go(sh, g, "hanyao", PackedStringArray(["tide", "mist_temple"]))
	await _journey(sh, g, portrait, "hanyao", "Storm Kiln Court", "Hanyao", "nav-fu-journey-hanyao-%s" % tag)
	var pg: Object = _menus(sh).call("current_page")
	var has_ashibe := false
	for r in pg.get("rows"):
		if String(r.get("label", "")) == "Ashibe" and String(r.get("value", "")).ends_with("%") and String(r.get("value", "")) != "0%":
			has_ashibe = true
	_check(sh, has_ashibe, "Journey ledger: another area seen (Ashibe) shows its own explored share")
	await _dojos(sh, g, portrait, 2, "nav-fu-dojos-hanyao-%s" % tag)
	# 1c. Tomoshibi, town 10, all four seals
	for id in ["road_7_8", "town_8", "road_8_9", "town_9", "road_9_10", "town_10"]:
		seen.append(id)
	g.set("areas_seen", seen)
	await _go(sh, g, "town_10", PackedStringArray(["tide", "mist_temple", "kiln_court", "lantern_river"]))
	await _journey(sh, g, portrait, "town_10", "All four Hunto seals", "", "nav-fu-journey-tomoshibi-%s" % tag)
	# 3. the map chapter and the WorldMap above the shell
	await _map(sh, g, portrait, tag)
	# 4. HUD
	await _hud(sh, g, portrait, tag)
	# 5. v0.6.1: the dash card is fixed on R
	await _dash(sh, g, portrait, tag)
	L.set("force_touch", false)
	L.call("set_touch", false)
	await sh.call("set_window", Vector2i(960, 540))


static func _menus(sh: Object) -> Object:
	var cs: Node = (sh as SceneTree).current_scene
	return cs.get("menus") if cs and cs.get("menus") != null else null


static func _check(sh: Object, ok: bool, msg: String) -> void:
	sh.call(&"check_c", ok, msg)


static func _ui(page: Object, local: Vector2) -> Vector2:
	return (page as Control).get_global_transform() * local


static func _panel_pt(m: Object, k: String) -> Vector2:
	var r: Rect2 = (m.get("_lay") as Dictionary)[k]
	return (m.get("_panel") as Control).get_global_transform() * r.get_center()


static func _go(sh: Object, g: Node, area: String, beaten: PackedStringArray) -> void:
	g.set("dojos_beaten", beaten)
	g.call("goto_area", area)
	await sh.call("wait", 1.4)
	await sh.call("_env_story_clear")
	sh.call("_hide_wilds")
	await sh.call("wait", 0.2)
	_check(sh, String(g.get("area")) == area, "the hero is in %s (%s)" % [area, g.call("area_name")])


static func _journey(sh: Object, g: Node, portrait: bool, area: String, next_text: String, next_town: String, shot_name: String) -> void:
	var m: Object = _menus(sh)
	m.call("goto", "scroll/journey")
	await sh.call("wait", 0.3)
	var pg: Object = m.call("current_page")
	var rows: Array = pg.get("rows")
	_check(sh, bool(pg.get("_road")), "Journey in %s: the road north block (not the Suiren steps)" % area)
	var r1: Dictionary = rows[1] if rows.size() > 1 else {}
	_check(sh, String(r1.get("text", "")).contains(next_text) and (next_town == "" or String(r1.get("sub", "")).contains(next_town)),
		"Journey in %s: \"%s\" / \"%s\"" % [area, r1.get("text", ""), r1.get("sub", "")])
	var n_story: int = pg.get("_n_story")
	_check(sh, String(rows[n_story].get("label", "")) == String(g.call("area_name")), "Journey ledger opens with the area: %s" % rows[n_story].get("label", ""))
	var here_ok := false
	for e in pg.get("_towns"):
		if bool(e["here"]):
			here_ok = String(e["id"]) == area
	_check(sh, here_ok, "Journey road marks %s as here" % area)
	await sh.call("shot", shot_name)


static func _dojos(sh: Object, g: Node, portrait: bool, n_won: int, shot_name: String) -> void:
	var m: Object = _menus(sh)
	if portrait:
		var chips: Array = (m.get("_lay") as Dictionary)["chips"]
		var chs: Array = m.get("_chapters")
		for i in chs.size():
			if String(chs[i]["route"]) == "scroll/dojos":
				await sh.call("tap", (m.get("_panel") as Control).get_global_transform() * (chips[i] as Rect2).get_center())
				await sh.call("wait", WAIT)
	else:
		await sh.call("key", KEY_A)  # Journey -> Dojos
		await sh.call("wait", 0.3)
	_check(sh, String(m.get("route")) == "scroll/dojos", "%s to Scroll > Dojos (%s)" % ["a tap on the chip" if portrait else "A", m.get("route")])
	var pg: Object = m.call("current_page")
	var rows: Array = pg.get("rows")
	var towns: Array = []
	var masters: Array = []
	var won := 0
	for i in mini(4, rows.size()):
		towns.append(String(rows[i]["dojo"]["town"]))
		masters.append(String(rows[i]["dojo"].get("master", "")))
		won += 1 if bool(rows[i]["seal"]) else 0
	_check(sh, towns == ["Suiren", "Kirimori", "Hanyao", "Tomoshibi"], "Dojos: town names from the world (%s)" % [towns])
	_check(sh, not masters.has(""), "Dojos: every master named (%s)" % [masters])
	_check(sh, won == n_won, "Dojos: %d seal(s) stamped" % won)
	# select the Rootstone Lantern Dojo to show its town and two elements
	if portrait:
		pg.call("keep_visible", pg.call("row_rect", 3))
		await sh.call("wait", 0.1)
		await sh.call("tap", _ui(pg, (pg.call("row_rect", 3) as Rect2).get_center()))
		await sh.call("wait", WAIT)
		pg.set("scroll", 0.0)
		pg.call("queue_redraw")
		await sh.call("wait", 0.1)
	else:
		for k in 3:
			await sh.call("key", KEY_S)
	_check(sh, int(pg.get("sel")) == 3, "Dojos: the Lantern dojo selected")
	await sh.call("shot", shot_name)


static func _harvest_node(sh: Object, g: Node, portrait: bool, tag: String) -> void:
	var m: Object = _menus(sh)
	m.call("close")
	await sh.call("wait", 0.4)
	var db := WorldDB.shared()
	var hn: Dictionary = {}
	for h in db.area("kirimori").get("harvest_nodes", []):
		if String(h.get("site", "")) == "kirimori_terraces":
			hn = h
	var hero: Node2D = sh.call("hero_node")
	hero.global_position = AreaLayout.to_px(hn["at"]) + Vector2(0, 14)
	await sh.call("wait", 0.5)
	await sh.call("_act", portrait)
	await sh.call("wait", 0.5)
	var rows: Array = m.get("_rows")
	_check(sh, bool(m.call("is_open")) and String(m.get("route")) == "harvest" and not rows.is_empty()
		and String(rows[0].get("text", "")).contains("Kirimori tea terraces") and String(rows[0].get("text", "")).contains("locked"),
		"locked harvest node: one %s opens Harvest naming the site (%s)" % ["tap" if portrait else "key", rows[0].get("text", "") if not rows.is_empty() else ""])
	_check(sh, String(rows[0].get("sub", "")).contains("3rd Hunto dojo seal (1 / 3)"), "the locked line counts the seals: %s" % rows[0].get("sub", ""))
	await sh.call("shot", "nav-fu-harvest-node-locked-%s" % tag)
	if portrait:
		await sh.call("tap", _panel_pt(m, "back"))
	else:
		await sh.call("key", KEY_K)
	await sh.call("wait", 0.5)
	_check(sh, not bool(m.call("is_open")), "Back from the locked node returns to the field")
	await sh.call("wait", 0.3)
	g.call("harvest_force_unlock", true)
	await sh.call("_act", portrait)
	await sh.call("wait", 0.6)
	var hs: Object = m.get("_harvest")
	_check(sh, bool(m.call("is_open")) and String(m.get("route")) == "harvest" and bool(hs.call("is_open")) and String(hs.get("view")) == "pick"
		and String(hs.get("site_id")) == "kirimori_terraces", "open harvest node: the crew picker on that site above the Harvest page (view %s, site %s)" % [hs.get("view"), hs.get("site_id")])
	var rt: Object = (sh as SceneTree).current_scene.get("area_rt")
	_check(sh, rt == null or not bool(rt.get("harvest_screen").call("is_open")), "the field's own HarvestScreen stays shut (one screen, the shell's)")
	await sh.call("shot", "nav-fu-harvest-node-open-%s" % tag)
	hs.call("close")
	await sh.call("wait", 0.6)
	_check(sh, not bool(m.call("is_open")) and not bool(((sh as SceneTree).paused)), "closing the site screen returns to the field")
	await sh.call("wait", 0.3)
	_check(sh, not bool(hero.get("input_locked")), "the hero can move again")
	g.call("harvest_force_unlock", false)


static func _map(sh: Object, g: Node, portrait: bool, tag: String) -> void:
	var m: Object = _menus(sh)
	# v0.6.1: the Journey step before this left the menu open (goto opens it), so the tap on the touch Scroll button
	# below landed on the open menu's footer instead (Back closed it on some runs, so the route came back empty).
	# Start from the field: close the menu and wait until the touch controls are back.
	if bool(m.call("is_open")):
		m.call("close")
	for i in 20:
		await sh.call("wait", 0.1)
		var tl0: Object = sh.call("touch_layer") if portrait else null
		if not bool(m.call("is_open")) and not bool((sh as SceneTree).paused) and (tl0 == null or bool(tl0.get("visible"))):
			break
	if portrait:
		var tl: Object = sh.call("touch_layer")
		await sh.call("tap", tl.call("button_pos", "scroll"))
		await sh.call("wait", 0.5)
		var chips: Array = (m.get("_lay") as Dictionary)["chips"]
		var chs: Array = m.get("_chapters")
		for i in chs.size():
			if String(chs[i]["route"]) == "scroll/map":
				await sh.call("tap", (m.get("_panel") as Control).get_global_transform() * (chips[i] as Rect2).get_center())
				await sh.call("wait", WAIT)
	else:
		await sh.call("press", &"scroll")
		await sh.call("wait", 0.5)
		for k in 6:
			if String(m.get("route")) == "scroll/map":
				break
			await sh.call("key", KEY_D)
			await sh.call("wait", 0.2)
	_check(sh, bool(m.call("is_open")) and String(m.get("route")) == "scroll/map", "Scroll > Map is a chapter (%s)" % m.get("route"))
	var pg: Object = m.call("current_page")
	var ids: Array = pg.get("_ids")
	_check(sh, ids.size() == 10 and int(pg.get("sel")) == ids.find("town_10"), "Map: ten towns, the hero's town selected")
	await sh.call("shot", "nav-fu-map-chapter-%s" % tag)
	if portrait:
		await sh.call("tap", _ui(pg, (pg.call("map_rect") as Rect2).get_center()))
	else:
		await sh.call("key", KEY_J)
	await sh.call("wait", 0.5)
	var wm: Object = m.get("_map")
	_check(sh, bool(m.call("map_open")) and wm != null and String(wm.get("mode")) == "view", "%s opens the WorldMap (view, no travel)" % ["a tap on the map" if portrait else "J (Open map)"])
	_check(sh, not (m.get("_panel") as Control).visible and bool(m.call("is_open")), "the shell steps aside while the map is up (no overlap)")
	var stops: Array = wm.get("stops")
	_check(sh, stops.is_empty() and (wm.get("buttons") as Dictionary).keys() == ["close"], "view mode offers no travel, only Close")
	var before := String(m.get("route"))
	if not portrait:
		await sh.call("key", KEY_S)  # keys go to the map, not to the page under it
		await sh.call("key", KEY_E)
		await sh.call("wait", 0.2)
		_check(sh, String(m.get("route")) == before and bool(m.call("map_open")), "keys under the map do not reach the shell (route %s)" % m.get("route"))
	await sh.call("shot", "nav-fu-map-open-%s" % tag)
	if portrait:
		var b: Control = (wm.get("buttons") as Dictionary)["close"]
		await sh.call("tap", b.get_global_rect().get_center())
	else:
		await sh.call("key", KEY_ESCAPE)
	await sh.call("wait", 0.4)
	_check(sh, not bool(m.call("map_open")) and bool(m.call("is_open")) and String(m.get("route")) == "scroll/map" and (m.get("_panel") as Control).visible,
		"%s closes the map and shows the Map page again" % ["Close" if portrait else "Esc"])
	m.call("close")
	await sh.call("wait", 0.4)


static func _hud(sh: Object, g: Node, portrait: bool, tag: String) -> void:
	# the Suiren chain, mid-way: the goal chip shows "2/5 Talk to the Lantern Keeper"
	g.call("reset_run")
	g.call("choose_hero", "boy")
	var fl := PackedStringArray(["act1_tutorial_skipped", "act1_crossed", "act1_woke", StoryAct1.FROGGLE_FLAG, "hint_launch"])  # no hint_mounts: the world shows its tip card
	g.set("flags", fl)
	var ids: PackedStringArray = []
	for v in DreamKeep.visits():
		ids.append(String(v.get("id", "")))
	g.set("dream_seen", ids)
	g.set("world_pos", Vector2(1180, 900))
	g.set("has_world_pos", true)
	await sh.call("goto", g.get("WORLD_SCENE"))
	await sh.call("wait", 0.6)
	await sh.call("_env_story_clear")
	sh.call("_hide_wilds")
	var world: Node = (sh as SceneTree).current_scene
	var line := StoryAct1.goal_line(g.get("flags"), (g.get("contracted") as PackedStringArray).size(), g.get("dojos_beaten"))
	var hc: Object = null
	for n in world.get_children():
		if n is CanvasLayer and n.has_method("_draw_card"):
			hc = n
	_check(sh, hc != null, "the world shows the first mount tip card")
	if hc == null:
		return
	hc.set("life", 60.0)
	await sh.call("wait", 0.3)
	var card: Rect2 = (hc.get("_card") as Control).get_global_rect()
	var LY: Object = (sh as SceneTree).root.get_node("/root/Layout")
	var sa: Rect2 = LY.call("safe")
	var maxw: float = (LY.call("size") as Vector2).x * 0.5 + 14.0
	var goal := Rect2(sa.end.x - 4 - maxw, sa.position.y + 43, maxw, 12) if bool(LY.call("is_portrait")) else Rect2(sa.position + Vector2(4, 58), Vector2(maxw, 12))
	_check(sh, line != "" and not card.intersects(goal), "the hint card (%s) clears the goal chip (%s, \"%s\")" % [card, goal, line])
	await sh.call("shot", "nav-fu-hud-hint-goal-%s" % tag)
	# the same in the other orientation (landscape touch for nav_portrait)
	if portrait:
		await sh.call("set_window", Vector2i(960, 540))
		await sh.call("wait", 0.3)
		card = (hc.get("_card") as Control).get_global_rect()
		sa = LY.call("safe")
		maxw = (LY.call("size") as Vector2).x * 0.5 + 14.0
		goal = Rect2(sa.position + Vector2(4, 58), Vector2(maxw, 12))
		_check(sh, not card.intersects(goal), "landscape touch: the hint card clears the goal chip (%s)" % card)
		await sh.call("shot", "nav-fu-hud-hint-goal-landscape-touch")
	(hc as Node).queue_free()
	await sh.call("wait", 0.2)
	# the contract prompt with its longest chance list (an earlier try, low Essence, past the first contracts)
	var con := PackedStringArray()
	for k in 6:
		con.append("x%d" % k)
	g.set("contracted", con)
	g.set("essence", 6.0)
	var w: Node = sh.call("_downed_wild", &"ripplet")
	w.set("tries", 2)
	await sh.call("wait", 0.5)
	var pr: Object = world.get("contract_prompt")
	var pc: Control = pr.get("_card")
	var s2: Rect2 = LY.call("safe")
	_check(sh, pc.visible and pc.get_global_rect().end.y <= s2.end.y + 0.5 and pc.get_global_rect().position.y >= s2.position.y,
		"the contract prompt stays on screen (%s in %s, %s)" % [pc.get_global_rect(), s2, "landscape touch" if portrait else "landscape"])
	await sh.call("shot", "nav-fu-contract-prompt-%s" % ("landscape-touch" if portrait else tag))
	(w as Node).queue_free()
	await sh.call("wait", 0.2)


## v0.6.1: Scroll > Skills shows the class's dash fixed on R; it cannot be picked up for Q / E / F.
static func _dash(sh: Object, g: Node, _portrait: bool, tag: String) -> void:
	var m: Object = _menus(sh)
	m.call("goto", "scroll/skills")
	await sh.call("wait", 0.4)
	var pg: Object = m.call("current_page")
	var rows: Array = pg.get("rows")
	var di := -1
	for i in rows.size():
		if bool(rows[i].get("dash", false)):
			di = i
	_check(sh, di >= 0 and not bool(rows[di].get("locked", false)), "Skills: the class's dash card is on the board (%d)" % di)
	if di < 0:
		return
	pg.call("_card_confirm", rows[di]["skill"])
	await sh.call("wait", 0.2)
	_check(sh, not bool(pg.call("wants_slot_keys")) and not (g.get("equipped") as Array).has((rows[di]["skill"] as SkillData).id),
		"Skills: the dash card is not picked up and stays out of Q / E / F")
	await sh.call("shot", "nav-fu-skills-dash-%s" % tag)
	m.call("close")
	await sh.call("wait", 0.3)
