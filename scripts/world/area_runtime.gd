class_name AreaRuntime
extends Node
## v0.6 environment: everything an area does once the hero stands in it, for data-built areas and for the hand-built
## Suiren scene alike (Suiren gets its exits, harvest nodes, decks, docks, signs and vistas as overlays):
##   exits (both ways, requires / flags_any / env_open_all, locked text, the mount carried through),
##   doors (Game.enter_dojo when it exists, else "sealed"), harvest nodes (HarvestScreen on that site, or the unlock
##   text), launch decks and docks (the tap-only travel map), vistas (camera pull with a name card), signs,
##   story points and Events.area_entered, arenas, the area's data zoom handed to CombatCam (vistas pull it back),
##   the area's lighting mood and its lights through the Lighting autoload, prop culling for phones, Suiren's overlay
##   wilds, and the story road check out of Suiren (StoryAct1.road_open, the director's say_road_closed).
## Attached by world.gd (`AreaRuntime.attach(self)`); world.gd's _interact falls through to `interact()`.

const TILE := 32
const NEAR := 30.0  ## interact reach (world units)
const CULL_EVERY := 0.2
const DOJO_NAMES := {"tide": "Ember Tide Dojo", "mist_temple": "Frost Mist Temple", "kiln_court": "Storm Kiln Court",
	"lantern_river": "Rootstone Lantern Dojo"}  ## working names (lane brief); regions.json names win when they change

var world: Node2D
var hero: Hero
var db: WorldDB
var id := "suiren"
var area: Dictionary = {}
var lay: AreaLayout
var base_zoom := 1.0
var fly_zoom := 0.9
var has_data := false
var exits: Array = []  ## {id, rect, target, tag}
var spots: Array = []  ## interactables: {kind, pos, label, data, tag}
var vistas: Array = []  ## {id, rect, zoom, name, line}
var lights: Array = []
var chunks: Array = []
var factory: PropFactory
var map: WorldMap
var harvest_screen: HarvestScreen
var _exits_armed := false
var _cull_t := 0.0
var _t := 0.0
var _locked_cd := 0.0
var _vista: Dictionary = {}
var _vista_still := 0.0
var _vista_on_t := 0.0
var _vista_used: Dictionary = {}
var _ui: CanvasLayer
var _ui_root: Control
var _prompt: Label
var _card: PanelContainer
var _card_title: Label
var _card_line: Label
var _tags: CanvasLayer  ## screen-space name tags (crisp at any zoom), placed over their world anchor each frame
var _marks: CanvasLayer  ## world-space markers above props (not tinted by the dusk CanvasModulate)
var _leaving := false
var _focus: Dictionary = {}
var ccam: CombatCam  ## the live combat farm's field camera driver (owns cam.zoom); null = this node drives the zoom
var _vz := 0.0  ## eased vista zoom handed to CombatCam.override_zoom (0 = CombatCam's own zoom)


## world.gd calls this at the end of its _ready (the hero, camera, HUD and menus exist by then).
static func attach(w: Node2D) -> AreaRuntime:
	var rt := AreaRuntime.new()
	rt.name = "AreaRuntime"
	rt.world = w
	w.add_child(rt)
	return rt


## The area id a world shows (world.area_id; "suiren" for the hand-built scene).
static func area_of(w: Node) -> String:
	var v: Variant = w.get(&"area_id") if w else null
	return String(v) if v != null and String(v) != "" else "suiren"


## Called by world.gd at the top of _ready, before anything spawns: the scene's "town_id" meta (the systems lane's
## Game.evo_visit reads it; "" on a road, so no town is marked) and Game.town_index, which wild levels follow (a road
## uses the lower town it joins).
static func prepare(w: Node) -> void:
	var aid := area_of(w)
	w.set_meta(&"area_id", aid)  # CombatCam reads it (camera.areas.<id> in data/combat_feel.json)
	var db := WorldDB.shared()
	if not db.has_area(aid):
		return
	if not w.has_meta(&"combat_camera"):
		w.set_meta(&"combat_camera", AreaRules.camera_meta(db, aid))
	if not w.has_meta(&"town_id"):
		w.set_meta(&"town_id", db.town_of(aid))
	var i := db.level_town_index(aid)
	if i > 0:
		Game.town_index = i


## The arrival toast: the area's name (Suiren keeps its line).
static func arrival_text(area_id: String) -> String:
	if area_id == "suiren":
		return "Suiren docks at dusk"
	var db := WorldDB.shared()
	return db.display_name(area_id) if db.has_area(area_id) else area_id.capitalize()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	hero = world.get(&"hero")
	db = WorldDB.shared()
	id = area_of(world)
	has_data = db.has_area(id)
	area = db.area(id)
	lay = db.layout(id) if has_data else null
	if not Game.areas_seen.has(id):
		Game.areas_seen.append(id)
	# one agreed line: the Lantern Keeper belongs to Suiren
	var story: Node = world.get(&"story")
	if id != "suiren" and story and story.get(&"keeper"):
		(story.get(&"keeper") as Node).queue_free()
		story.set(&"keeper", null)
	_build_ui()
	_setup_lighting()
	var b: Variant = world.get(&"builder")
	if b is AreaBuilder:
		factory = (b as AreaBuilder).factory
		lights = (b as AreaBuilder).make_lights()  # kit lights and house windows, through Lighting.add_light
		chunks = (b as AreaBuilder).chunks.values() + (b as AreaBuilder).detail_chunks
	elif has_data:
		factory = PropFactory.make(db.kit, db.palette_for_area(id))
	_setup_camera()
	if has_data:
		base_zoom = db.camera_zoom(id)
		fly_zoom = db.fly_zoom(id)
		_build_exits()
		_build_spots()
		_build_vistas()
		_spawn_overlay_wilds()
	harvest_screen = HarvestScreen.new()
	add_child(harvest_screen)
	harvest_screen.closed.connect(_unlock_soon)
	map = WorldMap.new()
	add_child(map)
	map.closed.connect(_unlock_soon)
	map.picked.connect(_on_route_pick)
	_arrive()
	_cull.call_deferred()  # show the chunks around the hero before the first frame (ground detail starts hidden)


func _arrive() -> void:
	var from := Game.travel_from
	Game.travel_from = ""
	var carried := Game.travel_mount
	var air := Game.travel_air
	Game.travel_mount = ""
	Game.travel_air = false
	if carried != "" and hero and Game.owned_mounts().has(carried):
		_mount_now(carried, air)
	# pass 2: a saved spot that a later layout change turned into water or a wall moves to the nearest ground
	if has_data and lay and hero and from == "" and world.get(&"builder") is AreaBuilder:
		var hc := Vector2i((hero.global_position / float(AreaLayout.TILE)).floor())
		var sc := AreaRules.safe_cell(lay, hc)
		if sc != hc and sc.x >= 0:
			hero.global_position = AreaLayout.to_px([sc.x, sc.y])
			print("[popple] saved spot %s is not ground any more, moved to %s" % [hc, sc])
	_exits_armed = not _in_any_exit(hero.global_position) if hero else true
	if has_data and from != "" and not Game.returning_from_battle:
		_show_title()
	Events.area_entered.emit.call_deferred(id, from)
	var music := get_node_or_null("/root/Music")
	if music and music.has_method(&"play_for_area"):
		music.call(&"play_for_area", id, db.music_theme(id) if has_data else "")
	print("[popple] area %s (from %s) zoom %.2f exits %d spots %d lights %d" % [id, from if from != "" else "-", base_zoom, exits.size(), spots.size(), lights.size()])


## The area's mood from its `time` (world.gd already attached Lighting with dusk; this re-applies with the area's
## own mood or hour and the field camera, so the budget follows the view).
func _setup_lighting() -> void:
	var cam: Camera2D = world.get(&"_cam")
	var opts := {"camera": cam} if cam else {}
	if has_data:  # per-town light colour (Lighting farm API): the palette tint gives the hue, the mood keeps its brightness
		var tint := String(db.palette_for_area(id).get("tint", ""))
		if tint != "":
			opts["ambient_tint"] = Color(tint)
			opts["tint_mix"] = float(area.get("tint_mix", 0.5))
	var t: Variant = area.get("time", "dusk") if has_data else "dusk"
	var mood := AreaRules.mood_of(area) if has_data else "dusk"
	Lighting.attach(world, StringName(mood if mood != "" else "dusk"), opts)
	if mood == "" and (t is float or t is int):
		Lighting.set_time_of_day(float(t))


## The field camera is CombatCam's (world.gd attaches it): it gets this area (its data zoom went in through the
## "combat_camera" meta in prepare()); vistas ease its override_zoom out and back.
func _setup_camera() -> void:
	for n in world.get_children():
		if n is CombatCam:
			ccam = n
			break
	if ccam:
		ccam.set_area(id)


## Suiren is the hand-built scene, so its overlay `wilds` (suiren.json) are spawned here, levels from Progression
## (WorldDB.spawn_level), never on a story spot or on top of one of the scene's own wild markers.
func _spawn_overlay_wilds() -> void:
	if not db.is_scene_backed(id) or not world.has_method(&"_spawn_wild"):
		return
	var keep_clear: Array = []
	var story: Node = world.get(&"story")
	for k in StoryDirector.FALLBACK:
		keep_clear.append(story.call(&"marker", k) if story and story.has_method(&"marker") else StoryDirector.FALLBACK[k])
	for nm in (area.get("points", {}) as Dictionary if area.get("points") is Dictionary else {}):
		keep_clear.append(point(String(nm)))
	var own: Array = []
	var ws := world.get_node_or_null("WildSpawns")
	if ws:
		for m in ws.get_children():
			own.append((m as Node2D).position)
	var levels: Variant = world.get(&"wild_levels")
	var n := 0
	for wd in area.get("wilds", []):
		if not wd is Dictionary or not wd.get("at") is Array:
			continue
		var p := AreaLayout.to_px(wd["at"])
		if keep_clear.any(func(q: Vector2) -> bool: return q.distance_to(p) < 4 * TILE) \
				or own.any(func(q: Vector2) -> bool: return q.distance_to(p) < 2 * TILE):
			continue
		if levels is Dictionary:
			(levels as Dictionary)[p] = db.spawn_level(id, wd, randf())
		world.call(&"_spawn_wild", StringName(String(wd.get("species", "ripplet"))), p)
		n += 1
	print("[popple] %s overlay wilds %d of %d" % [id, n, (area.get("wilds", []) as Array).size()])


## Instant mount on arrival (no hop): the same steps as Hero.summon's finish.
func _mount_now(mid: String, air: bool) -> void:
	if hero.is_mounted():
		return
	var m := Mount.make(mid, hero.hero_id)
	m.position = hero.position
	hero.get_parent().add_child(m)
	hero.mount = m
	hero.call(&"_finish_mount", mid)
	if air and mid == "kazetsuru" and hero.mount:
		hero.call(&"_takeoff")


# ---------- building the overlays ----------

func _props_parent() -> Node:
	var p := world.get_node_or_null("Actors/Props")
	return p if p else world.get_node("Actors")


func _place(kit_id: String, at: Vector2, flip := false) -> Node2D:
	if factory == null or kit_id == "":
		return null
	var b: Variant = world.get(&"builder")
	if b is AreaBuilder:
		var placed := (b as AreaBuilder).place(kit_id, at, flip)
		(b as AreaBuilder).make_lights()  # its light (if any) through Lighting, into the same `lights` array
		return placed
	var s := factory.sprite(kit_id, flip)
	s.position = at.round()
	_props_parent().add_child(s)
	var f := factory.foot(kit_id)
	if f != Vector2.ZERO:
		var sb := StaticBody2D.new()
		sb.collision_layer = 1
		sb.position = at.round()
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = f
		cs.shape = rs
		cs.position = Vector2(0, -f.y / 2.0)
		sb.add_child(cs)
		world.add_child(sb)
	var ls := factory.light_spec(kit_id)
	if not ls.is_empty():
		var off := AreaBuilder._offset(ls.get("at", [0, -40]), flip)
		var l := AreaBuilder.make_light(s, at.round() + Vector2(off.x, 0), ls, AreaBuilder.light_kind(kit_id, ls), maxf(4.0, -off.y))
		if l:
			lights.append(l)
	return s


func _tag(text: String, at: Vector2, col: Color = UITheme.GOLD) -> Label:
	var l := UITheme.label(text, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", UITheme.INK)
	l.add_theme_constant_override("outline_size", 3)
	l.size = Vector2(200, 10)
	l.set_meta(&"at", at)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.modulate.a = 0.0
	_tags.add_child(l)
	Lighting.make_unlit(l)
	return l


func _build_exits() -> void:
	for e in area.get("exits", []):
		if not e is Dictionary or not e.get("rect") is Array:
			continue
		var r := AreaLayout.rect_px(e["rect"])
		var tgt := db.travel_target(id, String(e.get("id", "")))
		var face := String(e.get("face", "s"))
		var out_dir: Vector2 = {"n": Vector2.DOWN, "s": Vector2.UP, "e": Vector2.LEFT, "w": Vector2.RIGHT}.get(face, Vector2.UP)
		if String(e.get("kit", "")) != "":
			var gate := _place(String(e["kit"]), Vector2(r.get_center().x, r.end.y if out_dir != Vector2.DOWN else r.position.y + 8))
			if gate:
				gate.z_index = 0
		var marker := Node2D.new()
		marker.position = r.get_center()
		marker.z_index = -1
		var open := tgt.is_empty() or WorldDB.requires_met(tgt.get("requires", {}), Game.flags, Game.dojos_beaten)
		var col := Color("ffe2a8") if open else Color("ff8a7a")
		marker.set_meta(&"col", col)
		marker.draw.connect(func() -> void:
			var mc: Color = marker.get_meta(&"col")
			var ang := out_dir.angle()
			for k in 3:
				var c := out_dir * (k * 9.0 - 9.0)
				var a := c + Vector2(-4, -6).rotated(ang)
				var tip := c + Vector2(4, 0).rotated(ang)
				var b2 := c + Vector2(-4, 6).rotated(ang)
				marker.draw_polyline(PackedVector2Array([a, tip, b2]), Color(mc, 0.35 + 0.2 * k), 2.0))
		_props_parent().get_parent().add_child(marker)
		Lighting.make_unlit(marker)  # a way-out cue stays readable under the dusk tint
		var dest := db.display_name(String(tgt.get("area", ""))) if not tgt.is_empty() else "The way on"
		var tag := _tag(("To %s" % dest) if open else ("%s  (closed)" % dest), r.get_center() - out_dir * 22.0 + Vector2(0, -26), col)
		exits.append({"id": String(e.get("id", "")), "rect": r, "target": tgt, "tag": tag, "marker": marker, "out": out_dir, "open": open, "dest": dest})


func _build_spots() -> void:
	var dojo_names := _dojo_names()
	for d in area.get("doors", []):
		if not d is Dictionary or not d.get("at") is Array:
			continue
		var dj := String(d.get("dojo", ""))
		if dj == "tide" and db.is_scene_backed(id):
			continue  # Suiren's DojoGate already is this door; never a second one
		var p := AreaLayout.to_px(d["at"])
		var nm := String(dojo_names.get(dj, "")) if dj != "" else String(d.get("sign", "Door"))
		if nm == "":
			nm = "Door"
		_door_marker(p, dj != "")
		spots.append({"kind": "door", "pos": p, "label": nm, "data": d, "tag": _tag(nm, p + Vector2(0, -58))})
	for hn in area.get("harvest_nodes", []):
		if not hn is Dictionary or not hn.get("at") is Array:
			continue
		var p := AreaLayout.to_px(hn["at"])
		if String(hn.get("kit", "")) != "":
			_place(String(hn["kit"]), p + Vector2(0, -6))
		var site := HarvestRules.site(String(hn.get("site", "")))
		var nm := String(site.get("name", String(hn.get("site", "")).capitalize()))
		_node_marker(p)
		spots.append({"kind": "harvest", "pos": p, "label": nm, "data": hn, "tag": _tag(nm, p + Vector2(0, -48), Color("cfeec0"))})
	var legacy_launch: Vector2 = world.get(&"launch_pos") if world.get(&"launch_pos") is Vector2 else Vector2.INF
	var first_deck := true
	for l in area.get("launch", []):
		if not l is Dictionary or not l.get("at") is Array:
			continue
		var p := AreaLayout.to_px(l["at"])
		var dup := db.is_scene_backed(id) and legacy_launch.distance_to(p) < 48.0
		if not dup and not (first_deck and not db.is_scene_backed(id)):
			_deck(p)  # the first deck of a built area is drawn by area_world._setup_launch
		first_deck = false
		spots.append({"kind": "launch", "pos": legacy_launch if dup else p, "label": "Crane deck", "data": l, "tag": _tag("Crane deck", (legacy_launch if dup else p) + Vector2(0, -64), Color("9fe0d8"))})
	for dk in area.get("docks", []):
		if not dk is Dictionary or not dk.get("at") is Array:
			continue
		var p := AreaLayout.to_px(dk["at"])
		_dock(p)
		spots.append({"kind": "dock", "pos": p, "label": "River dock", "data": dk, "tag": _tag("River dock", p + Vector2(0, -44), Color("bfe6ff"))})
	for s in area.get("signs", []):
		if not s is Dictionary or not s.get("at") is Array:
			continue
		var p := AreaLayout.to_px(s["at"])
		if db.kit.has("sign_post"):
			_place("sign_post", p)
		else:
			_sign_post(p)
		spots.append({"kind": "sign", "pos": p, "label": String(s.get("text", "")), "data": s, "tag": _tag(String(s.get("text", "")), p + Vector2(0, -40), UITheme.PAPER)})


func _build_vistas() -> void:
	for v in area.get("vistas", []):
		if v is Dictionary and v.get("rect") is Array:
			var r := AreaLayout.rect_px(v["rect"])
			vistas.append({"id": String(v.get("id", "")), "rect": r, "zoom": clampf(float(v.get("zoom", db.vista_zoom())), 0.3, 1.0),
				"name": String(v.get("name", "")), "line": String(v.get("line", ""))})
			var mk := Node2D.new()
			mk.position = r.get_center()
			mk.z_index = -1
			mk.draw.connect(func() -> void:
				for i in 3:
					mk.draw_arc(Vector2.ZERO, 6.0 + i * 5.0, PI * 1.1, PI * 1.9, 10, Color(1, 0.95, 0.8, 0.45 - i * 0.12), 1.5))
			_props_parent().get_parent().add_child(mk)
			Lighting.make_unlit(mk)


func _dojo_names() -> Dictionary:
	var out := DOJO_NAMES.duplicate()
	for r in Regions.all():
		for d in (r as Dictionary).get("dojos", []):
			if d is Dictionary and d.has("name"):  # regions.json names win (working names until Jerome confirms)
				out[String(d["id"])] = String(d["name"])
	return out


func _door_marker(p: Vector2, dojo: bool) -> void:
	var n := Node2D.new()
	n.position = p
	n.z_index = -1
	n.draw.connect(func() -> void:
		n.draw_rect(Rect2(-14, -6, 28, 12), Color("3a2420"))
		n.draw_rect(Rect2(-12, -4, 24, 8), Color("c84a3a") if dojo else Color("8a5a3a"))
		n.draw_rect(Rect2(-12, -4, 24, 1), Color(1, 0.9, 0.7, 0.6)))
	_props_parent().get_parent().add_child(n)
	var l := Lighting.add_light(n, &"torch" if dojo else &"lantern", {"offset": Vector2(0, 2), "z": 14.0, "color": Color("ffd27a"), "radius": 44.0, "priority": 2})
	if l:
		lights.append(l)


func _node_marker(p: Vector2) -> void:
	var n := Node2D.new()
	n.position = p
	n.z_index = 1
	n.set_meta(&"bob", true)
	n.draw.connect(func() -> void:
		var y := -34.0 + roundf(sin(_t * 3.0) * 2.0)
		var pts := PackedVector2Array([Vector2(0, y - 6), Vector2(5, y), Vector2(0, y + 6), Vector2(-5, y)])
		n.draw_colored_polygon(pts, Color("1a1220"))
		var inner := PackedVector2Array([Vector2(0, y - 4), Vector2(3, y), Vector2(0, y + 4), Vector2(-3, y)])
		n.draw_colored_polygon(inner, Color("cfeec0"))
		n.draw_rect(Rect2(-1, y - 3, 1, 2), Color.WHITE))
	_marks.add_child(n)


func _deck(p: Vector2) -> void:
	var deck := Node2D.new()
	deck.position = p + Vector2(0, 12)
	deck.z_index = -1
	deck.draw.connect(func() -> void:
		var r := Rect2(-15, -24, 30, 22)
		deck.draw_rect(Rect2(r.position + Vector2(0, r.size.y), Vector2(30, 6)), Color("3a2420"))
		deck.draw_rect(r, Color("8a5a3a"))
		for i in 5:
			deck.draw_rect(Rect2(-15, -24 + i * 4.5, 30, 1), Color("6a4030"))
		deck.draw_rect(r, Color("2a1a1a"), false, 1.0)
		deck.draw_line(Vector2(11, -22), Vector2(11, -52), Color("3a2a2a"), 1.0)
		deck.draw_colored_polygon(PackedVector2Array([Vector2(11, -52), Vector2(26, -48), Vector2(11, -44)]), Color("9fe0d8"))
		deck.draw_line(Vector2(-13, -2), Vector2(13, -2), Color("9fe0d8", 0.6), 1.0))
	_props_parent().get_parent().add_child(deck)


func _dock(p: Vector2) -> void:
	var n := Node2D.new()
	n.position = p
	n.draw.connect(func() -> void:
		n.draw_rect(Rect2(-2, -26, 5, 26), Color("2a1a1a"))
		n.draw_rect(Rect2(-1, -25, 3, 24), Color("6a4030"))
		n.draw_colored_polygon(PackedVector2Array([Vector2(2, -26), Vector2(14, -22), Vector2(2, -18)]), Color("8ac8ff"))
		n.draw_rect(Rect2(-4, -8, 9, 2), Color("c8a070")))
	_props_parent().add_child(n)


func _sign_post(p: Vector2) -> void:
	var n := Node2D.new()
	n.position = p
	n.draw.connect(func() -> void:
		n.draw_rect(Rect2(-2, -22, 4, 22), Color("2a1a1a"))
		n.draw_rect(Rect2(-1, -21, 2, 21), Color("6a4030"))
		n.draw_rect(Rect2(-12, -26, 24, 11), Color("2a1a1a"))
		n.draw_rect(Rect2(-11, -25, 22, 9), Color("c8a070"))
		n.draw_rect(Rect2(-11, -25, 22, 1), Color("e8c890"))
		for i in 3:
			n.draw_rect(Rect2(-8 + i * 6, -21, 4, 1), Color("6a4030")))
	_props_parent().add_child(n)


# ---------- UI: prompt, vista card, area title ----------

func _build_ui() -> void:
	_marks = CanvasLayer.new()
	_marks.name = "AreaMarks"
	_marks.layer = 3
	_marks.follow_viewport_enabled = true
	add_child(_marks)
	_tags = CanvasLayer.new()
	_tags.name = "AreaTags"
	_tags.layer = 4
	add_child(_tags)
	_ui = CanvasLayer.new()
	_ui.name = "AreaUI"
	_ui.layer = 11
	add_child(_ui)
	_ui_root = Control.new()
	_ui_root.theme = UITheme.get_theme()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_ui_root)
	_prompt = UITheme.label("", Color("fff3c8"))
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_color_override("font_outline_color", UITheme.INK)
	_prompt.add_theme_constant_override("outline_size", 3)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_prompt)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UITheme.card(UITheme.LANTERN, 0.9))
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	_card.add_child(col)
	_card_title = UITheme.label("", UITheme.GOLD, 2, true)
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_card_title)
	_card_line = UITheme.label("", UITheme.PAPER)
	_card_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_card_line)
	_card.visible = false
	_ui_root.add_child(_card)
	for c in [_prompt, _card]:
		Lighting.make_unlit(c)  # on a CanvasLayer already; unlit anyway, in case a later pass moves them in-world
	Layout.changed.connect(func(_m: String) -> void: _layout())
	_layout()


func _layout() -> void:
	var vs := Layout.size()
	var safe := Layout.safe()
	var port := Layout.is_portrait()
	_prompt.size = Vector2(vs.x, 10)
	_prompt.position = Vector2(0, safe.position.y + safe.size.y * (0.5 if port else 0.62))
	var w := minf(300.0, vs.x - 24.0)
	_card.custom_minimum_size = Vector2(w, 0)
	_card_line.custom_minimum_size = Vector2(w - 12, 0)
	_card.size = Vector2(w, 0)
	_card.reset_size()
	# landscape: right of the HUD's level box and goal line (they reach about x 165), never over them
	var cx := roundf((vs.x - w) / 2.0) if port else maxf(roundf((vs.x - w) / 2.0), minf(168.0, vs.x - w - 6.0))
	_card.position = Vector2(cx, roundf(safe.position.y + vs.y * (0.12 if port else 0.1)))


func _show_card(title: String, line: String, hold: float) -> void:
	_card_title.text = title
	_card_line.text = line
	_card_line.visible = line != ""
	_card.visible = true
	_layout()
	_card.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_card, "modulate:a", 1.0, 0.3)
	if hold > 0.0:
		tw.tween_interval(hold)
		tw.tween_property(_card, "modulate:a", 0.0, 0.5)
		tw.tween_callback(func() -> void:
			if _vista.is_empty():
				_card.visible = false)


## True while the HUD shows (or has queued) a level-up card, so the area banner waits instead of overlapping it.
func _levelup_card_up() -> bool:
	var h: Variant = world.get(&"hud")
	if not (h is Node) or not is_instance_valid(h):
		return false
	var c: Variant = (h as Node).get(&"_card")
	var q: Variant = (h as Node).get(&"_cards")
	return (c is Node and is_instance_valid(c)) or (q is Array and not (q as Array).is_empty())


func _show_title() -> void:
	var waited := 0.0
	while _levelup_card_up() and waited < 8.0 and is_inside_tree():
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	if not is_inside_tree():
		return
	var m := db.meta(id)
	var band := db.level_band(id)
	var line := String(m.get("theme", "")).capitalize() if m.has("theme") else ("Road" if String(m.get("kind", "")) == "road" else "")
	_show_card(db.display_name(id).to_upper(), ("%s   Lv %d-%d" % [line, int(band[0]), int(band[1])]).strip_edges(), 2.2)


# ---------- per frame ----------

func _physics_process(delta: float) -> void:
	_t += delta
	if hero == null or not is_instance_valid(hero):
		return
	_locked_cd = maxf(0.0, _locked_cd - delta)
	var free := not hero.input_locked and not get_tree().paused and not _leaving
	if has_data:
		_tick_exits(free)
		_tick_vistas(delta, free)
		_tick_focus(free)
	_cull_t -= delta
	if _cull_t <= 0.0:
		_cull_t = CULL_EVERY
		_cull()
	for n in _marks.get_children():
		(n as Node2D).queue_redraw()
	var ct := world.get_viewport().get_canvas_transform()
	for n in _tags.get_children():
		var l := n as Label
		if l.modulate.a > 0.0:
			l.position = (ct * (l.get_meta(&"at") as Vector2) - Vector2(l.size.x / 2.0, 0)).round()
	if has_data:
		_tick_camera(delta)


func _in_any_exit(p: Vector2) -> bool:
	for e in exits:
		if (e["rect"] as Rect2).has_point(p):
			return true
	return false


func _tick_exits(free: bool) -> void:
	var p := hero.global_position
	var inside: Dictionary = {}
	for e in exits:
		if (e["rect"] as Rect2).has_point(p):
			inside = e
		var tag: Label = e["tag"]
		var near := (e["rect"] as Rect2).grow(5 * TILE).has_point(p)
		if near:  # a story flag or a dojo seal may have opened (or closed) the way since the area was built
			var tg: Dictionary = e["target"]
			var open_now := tg.is_empty() or WorldDB.requires_met(tg.get("requires", {}), Game.flags, Game.dojos_beaten)
			if open_now != bool(e["open"]):
				e["open"] = open_now
				var col := Color("ffe2a8") if open_now else Color("ff8a7a")
				tag.text = ("To %s" % e["dest"]) if open_now else ("%s  (closed)" % e["dest"])
				tag.add_theme_color_override("font_color", col)
				(e["marker"] as Node2D).set_meta(&"col", col)
				(e["marker"] as Node2D).queue_redraw()
		tag.modulate.a = move_toward(tag.modulate.a, 1.0 if near else 0.0, 0.08)
	if inside.is_empty():
		_exits_armed = true
		return
	if not _exits_armed or not free:
		return
	var tgt: Dictionary = inside["target"]
	if tgt.is_empty() or not (db.has_area(String(tgt["area"])) or String(tgt["area"]) == "suiren"):
		if _locked_cd <= 0.0:
			_locked_cd = 2.5
			Events.toast.emit("This way is not open yet.")
		_push_back(inside)
		return
	if story_road_closed(String(tgt["area"])):
		_push_back(inside)
		if _locked_cd <= 0.0:
			_locked_cd = 3.0
			var story: Node = world.get(&"story")
			if story and story.has_method(&"say_road_closed"):
				story.call(&"say_road_closed")
			else:
				Events.toast.emit(String(tgt.get("locked_text", "The way is closed for now.")))
		return
	if not WorldDB.requires_met(tgt.get("requires", {}), Game.flags, Game.dojos_beaten):
		if _locked_cd <= 0.0:
			_locked_cd = 2.5
			Events.toast.emit(String(tgt.get("locked_text", "The way is closed for now.")))
		_push_back(inside)
		return
	if String(tgt.get("mode", "walk")) == "swim" and hero.mount_id != "whalesy":
		if _locked_cd <= 0.0:
			_locked_cd = 2.5
			Events.toast.emit("Only a swimmer can take this way. Call Whalesy (M) in the water.")
		_push_back(inside)
		return
	if String(tgt.get("mode", "walk")) == "fly" and not (hero.mount and hero.mount.airborne):
		if _locked_cd <= 0.0:
			_locked_cd = 2.5
			Events.toast.emit("Only a flyer can take this way.")
		_push_back(inside)
		return
	leave(String(tgt["area"]), String(tgt["entry"]))


## The story owns the road out of Suiren: closed until StoryAct1.road_open (the Hollows run-in); env_open_all wins.
func story_road_closed(to_area: String) -> bool:
	return AreaRules.road_blocked(id, to_area, Game.flags)




func _push_back(e: Dictionary) -> void:
	var r: Rect2 = e["rect"]
	var out: Vector2 = e["out"]
	var p := hero.global_position
	# step back the way you came (against the exit's outward direction) until outside the rect
	for k in 12:
		if not r.has_point(p):
			break
		p -= out * 4.0
	hero.global_position = p - out * 4.0
	hero.velocity = Vector2.ZERO


## Leave through an exit (or a route): carry the mount, then travel.
func leave(to_area: String, entry: String, mount_override := "") -> void:
	if _leaving:
		return
	_leaving = true
	hero.input_locked = true
	hero.velocity = Vector2.ZERO
	Game.travel_mount = "" if mount_override == "-" else (mount_override if mount_override != "" else hero.mount_id)
	Game.travel_air = mount_override == "" and hero.mount != null and hero.mount.airborne
	Game.travel_from = id
	print("[popple] exit %s -> %s:%s mount=%s" % [id, to_area, entry, Game.travel_mount])
	if not Game.travel(to_area, entry):
		_leaving = false
		hero.input_locked = false
		Game.travel_mount = ""
		Game.travel_from = ""
		Events.toast.emit("This way is not open yet.")


func _tick_vistas(delta: float, free: bool) -> void:
	var p := hero.global_position
	if not _vista.is_empty():
		_vista_on_t += delta
		var moved := hero.input_dir.length() > 0.2 and _vista_on_t > 0.5
		if moved or not (_vista["rect"] as Rect2).grow(TILE).has_point(p) or not free:
			_end_vista()
		return
	for v in vistas:
		var r: Rect2 = v["rect"]
		if not r.has_point(p):
			_vista_used.erase(v["id"])
			continue
		if _vista_used.has(v["id"]) or not free:
			continue
		_vista_still = _vista_still + delta if hero.input_dir.length() < 0.1 else 0.0
		if _vista_still >= 0.35:
			_start_vista(v)
		return
	_vista_still = 0.0


func _start_vista(v: Dictionary) -> void:
	_vista = v
	_vista_on_t = 0.0
	_vista_used[v["id"]] = true
	_show_card(String(v["name"]), String(v["line"]) + ("\nMove or tap ACT to return" if Game.wants_touch() else "\nMove or press Space to return"), 0.0)
	print("[popple] vista %s zoom %.2f" % [v["id"], v["zoom"]])


func _end_vista() -> void:
	if _vista.is_empty():
		return
	_vista = {}
	var tw := create_tween()
	tw.tween_property(_card, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func() -> void:
		if _vista.is_empty():
			_card.visible = false)


func is_vista_active() -> bool:
	return not _vista.is_empty()


func _tick_camera(delta: float) -> void:
	var cam: Camera2D = world.get(&"_cam")
	if cam == null:
		return
	if ccam and is_instance_valid(ccam):
		_tick_vista_zoom(delta)
		return
	# no CombatCam (should not happen on test): the area drives the zoom as before
	var tw: Variant = hero.get(&"_cam_zoom_tw")
	if tw is Tween and (tw as Tween).is_valid():
		(tw as Tween).kill()
	var want := base_zoom
	if hero.mount and hero.mount.airborne:
		want = fly_zoom
	if not _vista.is_empty():
		want = float(_vista["zoom"])
	var z := lerpf(cam.zoom.x, want, 1.0 - exp(-delta * 4.0))
	if absf(z - want) < 0.002:
		z = want
	cam.zoom = Vector2(z, z)


## CombatCam owns the zoom (explore / combat / glide). A vista eases its override_zoom out to the vista zoom and,
## when it ends, back to CombatCam's own zoom, then hands the zoom back (override 0).
func _tick_vista_zoom(delta: float) -> void:
	var k := 1.0 - exp(-delta * 4.0)
	if not _vista.is_empty():
		if _vz <= 0.0:
			_vz = ccam.current_zoom()
		_vz = lerpf(_vz, float(_vista["zoom"]), k)
		ccam.override_zoom = _vz
	elif _vz > 0.0:
		var home := CombatFeel.zoom_for(ccam.engage, ccam.params) * ccam.mount_mult
		_vz = lerpf(_vz, home, k)
		if absf(_vz - home) < 0.004:
			_vz = 0.0
		ccam.override_zoom = _vz


## The nearest interactable in reach, its prompt and its tag.
func _tick_focus(free: bool) -> void:
	var p := hero.global_position
	var best: Dictionary = {}
	var bd := NEAR
	for s in spots:
		var d := (s["pos"] as Vector2).distance_to(p)
		var tag: Label = s["tag"]
		tag.modulate.a = move_toward(tag.modulate.a, 1.0 if d < 4 * TILE else 0.0, 0.08)
		if d < bd and not (s["kind"] == "launch" and hero.is_mounted()):
			bd = d
			best = s
	_focus = best if free else {}
	var story: Node = world.get(&"story")
	if story and story.has_method(&"near_keeper") and bool(story.call(&"near_keeper")):
		_focus = {}
	var downed: Variant = world.call(&"downed_near") if world.has_method(&"downed_near") else null
	if downed != null:
		_focus = {}
	var key := "ACT" if Game.wants_touch() else "Space"
	if _focus.is_empty():
		_prompt.text = ("%s  Back" % key) if not _vista.is_empty() else ""
		return
	var verb: String = {"door": "Enter", "harvest": "Harvest", "launch": "Fly", "dock": "Sail", "sign": "Read"}.get(_focus["kind"], "Use")
	_prompt.text = "%s  %s: %s" % [key, verb, _focus["label"]] if _focus["kind"] != "sign" else "%s  Read the sign" % key


## world.gd's ACT fall-through (no downed Popple near). Returns true when something used the press.
func interact() -> bool:
	if not _vista.is_empty():
		_end_vista()
		return true
	if _focus.is_empty() or hero.input_locked:
		return false
	var s := _focus
	match String(s["kind"]):
		"door":
			_use_door(s)
		"harvest":
			_use_harvest(s)
		"launch":
			_open_map("fly")
		"dock":
			_open_map("swim")
		"sign":
			Events.toast.emit(String(s["label"]))
	return true


func _use_door(s: Dictionary) -> void:
	var dj := String((s["data"] as Dictionary).get("dojo", ""))
	if dj == "":
		Events.toast.emit("The door is shut.")
		return
	if Game.has_method(&"enter_dojo"):
		if hero.is_mounted():
			hero.dismount(true)
		Game.world_pos = (s["pos"] as Vector2) + Vector2(0, 40)
		Game.has_world_pos = true
		print("[popple] enter dojo ", dj)
		Game.call(&"enter_dojo", dj)
		return
	Events.toast.emit("%s is sealed for now." % String(s["label"]))
	print("[popple] dojo door sealed ", dj)


func _use_harvest(s: Dictionary) -> void:
	var site_id := String((s["data"] as Dictionary).get("site", ""))
	var menus: Object = world.get(&"menus")  # v0.6 nav: through the menu shell (Harvest page on the site, locked or open)
	if menus != null and menus.has_method(&"open_harvest_site"):
		hero.input_locked = true  # world._on_menu_closed unlocks
		menus.call(&"open_harvest_site", site_id)
		print("[popple] harvest node via the menu ", site_id, " open=", Game.harvest_unlocked())
		return
	if not Game.harvest_unlocked():
		Events.toast.emit("%s. %s" % [String(s["label"]), HarvestRules.unlock_text(Game.HARVEST_REGION, Game.dojos_beaten)])
		print("[popple] harvest node locked ", site_id)
		return
	hero.input_locked = true
	harvest_screen.open("harvest")
	if Game.harvest_state.expedition_at(site_id) < 0:
		harvest_screen.call(&"_start_pick", site_id)
	else:
		harvest_screen.set(&"_focus_key", "site_" + site_id)
		harvest_screen.call(&"_rebuild")
	print("[popple] harvest node opened ", site_id)


func _open_map(mode: String) -> void:
	if mode == "fly" and Game.flags.has(WorldDB.FLY_OPEN_FLAG):
		Events.toast.emit("The crane line is not flying yet.")
		return
	if mode == "fly" and not Game.owned_mounts().has("kazetsuru"):
		Events.toast.emit("You need a crane Popple to fly from here.")
		return
	hero.input_locked = true
	map.open(mode, id)


func _on_route_pick(to_area: String, mode: String) -> void:
	if to_area == id:
		return
	if mode == "fly":
		leave(to_area, "launch", "kazetsuru")
	else:
		leave(to_area, "dock", "-")  # you sail with the river boats and step off at the dock on foot


func _unlock_soon() -> void:
	await get_tree().create_timer(0.15).timeout
	if is_instance_valid(hero) and not _leaving:
		hero.input_locked = false


## Props and lights only work near the camera: chunks within ~1.5 screens show, the nearest lights (up to the budget)
## inside that range glow and flicker. Physics (prop feet) is never culled.
func _cull() -> void:
	var cam: Camera2D = world.get(&"_cam")
	if cam == null:
		return
	var vs := world.get_viewport_rect().size / cam.zoom
	var c := cam.get_screen_center_position()
	var view := Rect2(c - vs * 1.5, vs * 3.0)  # one screen past each edge
	for ch in chunks:
		var n := ch as Node2D
		if n:
			n.visible = view.intersects(n.get_meta(&"rect", Rect2()))
	# lights: the Lighting autoload keeps only the best Lighting.max_lights() near the view lit (priority, then
	# distance; 15 per canvas item is the engine cap) and flickers them, lit or legacy. Here only a coarse cut:
	# lights more than half a screen past the edges are switched off so they never cost a budget pass.
	var lit_view := Rect2(c - vs, vs * 2.0)
	for l in lights:
		var pl := l as PointLight2D
		if pl != null and is_instance_valid(pl):
			pl.enabled = lit_view.has_point(pl.global_position)


## Lights that are on right now (for tests and the lighting farm): never more than Lighting.max_lights().
func active_lights() -> int:
	var n := 0
	for l in lights:
		var pl := l as PointLight2D
		if is_instance_valid(pl) and pl.enabled and pl.is_visible_in_tree() and pl.energy > 0.001:
			n += 1
	return n


# ---------- story and combat hooks ----------

func point(nm: String) -> Vector2:
	var pts: Dictionary = area.get("points", {}) if area.get("points") is Dictionary else {}
	return AreaLayout.to_px(pts[nm]) if pts.get(nm) is Array else Vector2.INF


func arenas() -> Array:
	return db.arenas(id) if has_data else []


## Pack zones from the area's `packs` (Suiren with no packs keeps combat_tuning's crowd zone).
## Returns {x, y, r, species, level} for the zone the hero stands in, or {}.
func pack_zone(p: Vector2) -> Dictionary:
	if not has_data or not area.has("packs"):
		return {}
	for pk in area.get("packs", []):
		if not pk is Dictionary or not pk.get("at") is Array:
			continue
		var c := AreaLayout.to_px(pk["at"])
		var r := float(pk.get("r", 4.0)) * TILE
		if p.distance_to(c) < r:
			return {"x": c.x, "y": c.y, "r": r, "species": pk.get("species", ["ripplet"]), "level": db.spawn_level(id, pk, randf())}
	return {"none": true}
