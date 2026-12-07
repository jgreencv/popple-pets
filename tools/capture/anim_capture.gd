extends "res://tests/shots/shots.gd"
## v0.6.2 animation capture: records frames of the REAL game (real Hero, real World, injected input actions like
## tests/shots/lc_hero.gd) for the class reels of the anim bible (bible/anim/MANIFEST.md method):
##   xvfb-run -a godot --path . --resolution 960x540 --fixed-fps 30 --audio-driver Dummy \
##       --script res://tools/capture/anim_capture.gd -- FRAMES_DIR [classes] [heroes] [reels]
##   python3 tools/capture/mkgif.py FRAMES_DIR OUT_DIR [--strip]
## classes: all | comma list of sword,spear,bow,light,tamer   heroes: all | boy,girl   reels: all | move,combo,dodge,skills
## Every 2nd rendered frame is kept (--fixed-fps 30 -> 15 fps of true game time). Each reel goes to
## FRAMES_DIR/class-<class>-<reel>-<hero>/f00000.png ... plus captions.json ([[frame, "J attack"], ...]: the input
## just pressed, drawn bottom-left by mkgif.py; it is not game UI) and info.json (class, hero, weapon set, status).
## Setup: Hunfolk, Lv 20, Suiren docks grass (1000, 820), dusk; a fixed Camera2D (zoom 1.5, skills 1.25) at the
## hero's start so only the hero moves; HUD, touch layer and the goal line hidden; Popple followers hidden except
## for the Beast Tamer; training targets are wild Ripplets pinned in place (HP topped up, lunge held off).
## Combo reels start sheathed (the draw shows) and end with ~4.5 s idle (the sheathe shows).
##
## v0.6.3 race sprites: a 5th argument `races` (comma list of sagiri,rillkin,iwabe,yomayu, or all = those four;
## default hunfolk = the class reels above) films the race's final art instead: only the classes the race may take
## (ClassRules.RACE_PATHS: Sagiri sword / spear / bow, Rillkin tamer, Iwabe and Yomayu light), reels
## move | combo | ability (all = the three), into FRAMES_DIR/race-<race>-<class>-<reel>-<hero>/. The ability reel casts
## the race's active (RaceActions, equipped on F) twice with a target nearby, then the class's Q skill. The camera
## is raised and pulled back for the taller races (HeroVisual.body_scale).
##
## v0.7 environment reels: CAPTURE_PLACE picks where to film (PLACES below; default suiren_docks = the grass spot
## above). Reel `walk` (race mode, one class per race) walks the hero along the place's path with real move / run
## inputs while the game's own camera follows (CAPTURE_CAM=pan: a capture camera pans start -> end instead), then a
## short attack burst; FRAMES_DIR/env-<place>-<race>-walk[-girl]/. In a dojo place the hall's own scripted walk-in
## is filmed. Reel `survey` saves one frame per camera tile over the whole map (for planning paths).
## CAPTURE_PATH="x,y;x,y,run;..." (world px, `run` = hold Shift on that leg) overrides the place's path.
## Env frames carry info.fit = true: mkgif.py scales the full 960x540 frame to 640x360 instead of cropping.

const CLASSES := {"sword": ["sword_master_sword", "sword-master-sword"], "spear": ["sword_master_spear", "sword-master-spear"],
	"bow": ["sword_master_bow", "sword-master-bow"], "light": ["light_bearer", "light-bearer"], "tamer": ["beast_tamer", "beast-tamer"]}
const ORDER := ["sword", "spear", "bow", "light", "tamer"]
const SPOT := Vector2(1000, 820)
const LEVEL := 20

var frames_dir := ""
var want_classes: Array = []
var want_heroes: Array = []
var want_reels: Array = []
var want_races: Array = ["hunfolk"]  ## v0.6.3 race sprites: the race reels to film (hunfolk = the class reels)
const RACE_ORDER := ["sagiri", "rillkin", "iwabe", "yomayu"]
const RACE_CLASSES := {"sagiri": ["sword", "spear", "bow"], "rillkin": ["tamer"], "iwabe": ["light"], "yomayu": ["light"]}
var _rec := false
var _rec_dir := ""
var _rec_n := 0
var _rec_k := 0
var _caps: Array = []
var _caption := ""
var _pins: Array = []  ## [[wild, pos]]
var _cam: Camera2D
var hero: Node2D
var _zmul := 1.0
var place := "suiren_docks"  ## v0.7 env reels: CAPTURE_PLACE
## v0.7 env reels: area = Game.area to load (suiren = the hand-built scene); path = [x, y, run?] waypoints in world
## px, the first is the spawn; dojo = a dojo id (the hall scene is filmed instead of the world).
const PLACES := {
	"suiren_docks": {"area": "suiren", "path": [[1000, 820]]},
	"suiren": {"area": "suiren", "path": [[700, 660], [1000, 660], [1630, 660, 1], [1630, 300, 1], [1300, 300]]},
	"road_1_2": {"area": "road_1_2", "path": [[2860, 1072], [3150, 1072], [3600, 1072, 1], [3800, 1072], [4000, 1072, 1]]},
	"dojo_tide": {"dojo": "tide"},
}
const RACE_FIRST_CLASS := {"hunfolk": "sword", "sagiri": "sword", "rillkin": "tamer", "iwabe": "light", "yomayu": "light"}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	frames_dir = a[0] if a.size() > 0 else "user://anim_frames"
	want_classes = ORDER.duplicate() if a.size() < 2 or a[1] == "all" else Array(a[1].split(","))
	want_heroes = ["boy", "girl"] if a.size() < 3 or a[2] == "all" else Array(a[2].split(","))
	want_races = ["hunfolk"] if a.size() < 5 or a[4] == "" or a[4] == "hunfolk" else (RACE_ORDER.duplicate() if a[4] == "all" else Array(a[4].split(",")))
	var race_mode := want_races != ["hunfolk"]
	var all_reels := ["move", "combo", "ability"] if race_mode else ["move", "combo", "dodge", "skills"]
	want_reels = all_reels if a.size() < 4 or a[3] == "all" else Array(a[3].split(","))
	if OS.get_environment("CAPTURE_PLACE") != "":
		place = OS.get_environment("CAPTURE_PLACE")
		if not PLACES.has(place):
			push_error("anim_capture: unknown CAPTURE_PLACE %s (known: %s)" % [place, ", ".join(PLACES.keys())])
			place = "suiren_docks"
	if a.size() > 4 and a[4] == "all" and ("walk" in want_reels or "survey" in want_reels):
		want_races = ["hunfolk"] + RACE_ORDER  # v0.7 env reels: every playable race, Hunfolk included
	out = frames_dir
	DirAccess.make_dir_recursive_absolute(frames_dir)
	RenderingServer.frame_post_draw.connect(_grab)
	_run.call_deferred()


func _grab() -> void:
	if not _rec:
		return
	_rec_k += 1
	if _rec_k % 2 == 1:
		return
	var img := root.get_texture().get_image()
	img.save_png(_rec_dir.path_join("f%05d.png" % _rec_n))
	_caps.append([_rec_n, _caption])
	_rec_n += 1


func _rec_start(name: String, info: Dictionary) -> void:
	_rec_dir = frames_dir.path_join(name)
	DirAccess.make_dir_recursive_absolute(_rec_dir)
	for f in DirAccess.get_files_at(_rec_dir):
		DirAccess.remove_absolute(_rec_dir.path_join(f))
	_rec_n = 0
	_rec_k = 0
	_caps = []
	_caption = ""
	var f := FileAccess.open(_rec_dir.path_join("info.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	_rec = true


func _rec_stop() -> void:
	_rec = false
	var f := FileAccess.open(_rec_dir.path_join("captions.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_caps))
	f.close()
	print("[cap] %s: %d frames" % [_rec_dir.get_file(), _rec_n])


## Every UI layer of the scene (HUD, touch, goal line, tutorial and prompt cards, toasts) is hidden; the FX overlay
## (hit sparks, damage numbers, orbs, arrows) and the lighting stay.
func _hide_ui() -> void:
	if current_scene == null:
		return
	for n in current_scene.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if cl == FX.overlay or String(cl.name) == "FXOverlay":
			continue
		if cl.visible and cl.find_children("*", "Control", true, false).size() > 0:
			cl.visible = false


func _physics_process(_delta: float) -> bool:
	_hide_ui()
	# pinned training targets: HP topped up, no lunges, pulled back if knocked far
	for p in _pins:
		var w: Node2D = p[0]
		if not is_instance_valid(w):
			continue
		w.set("hp", 9999)
		w.set("max_hp", 9999)
		w.set("_lunge_cd", 5.0)
		w.set("_lunge_t", -1.0)
		if w.global_position.distance_to(p[1]) > 26.0:
			w.global_position = p[1]
	return false


func cap(text: String) -> void:
	_caption = text


func hold(action: StringName, sec: float, text := "") -> void:
	if text != "":
		cap(text)
	Input.action_press(action)
	await wait(sec)
	Input.action_release(action)


func hold2(a1: StringName, a2: StringName, sec: float, text: String) -> void:
	cap(text)
	Input.action_press(a1)
	Input.action_press(a2)
	await wait(sec)
	Input.action_release(a2)
	Input.action_release(a1)


func tapk(action: StringName, text: String, hold_s := 0.05) -> void:
	cap(text)
	await press(action, hold_s)


func _run() -> void:
	var g := game()
	await wait(0.3)
	if "walk" in want_reels or "survey" in want_reels:  # v0.7 env reels: one class per race
		for race in want_races:
			for h in want_heroes:
				if "survey" in want_reels:
					await _survey(g, String(h), String(race))
					break
				await _env_walk(g, String(h), String(race))
			if "survey" in want_reels:
				break
		quit()
		return
	for race in want_races:
		for ck in ORDER:
			if not (ck in want_classes) or (race != "hunfolk" and not (ck in (RACE_CLASSES.get(race, []) as Array))):
				continue
			for h in want_heroes:
				for reel in ["move", "combo", "dodge", "skills", "ability"]:
					if reel in want_reels:
						await _reel(g, ck, String(h), reel, String(race))
	quit()


func _enter(g: Node, h: String, cls: String, race := "hunfolk") -> void:
	g.create_character(h, race, cls)
	g.hero_level = LEVEL
	if cls == "beast_tamer" and g.party.team.size() < 2:  # its whistle needs followers: Fox Kit + Froggle
		g.party.add(Popple.create(g.db.get_species(&"froggle"), 8))
	var pl: Dictionary = PLACES[place]
	g.world_pos = SPOT if place == "suiren_docks" else _path()[0]["at"]
	g.has_world_pos = true
	g.v06_enter_area(String(pl.get("area", "suiren")))  # v0.7 env reels: the place's area (Suiren by default)
	await goto(g.area_scene(g.area))
	await wait(0.4)
	var w: Node = current_scene
	hero = hero_node()
	# HUD (with its toasts), touch layer and the goal line off; they are not what the reel is about
	var hud: Variant = w.get("hud")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	for n in w.get_children():
		if n is CanvasLayer and n.has_method(&"button_pos"):
			(n as CanvasLayer).visible = false
	var story: Variant = w.get("story")
	if story is Object and story != null:
		var ui: Variant = (story as Object).get("_ui")
		if ui is CanvasLayer:
			(ui as CanvasLayer).visible = false
	# every wild out of the way; targets are spawned per reel
	_pins.clear()
	for e in get_nodes_in_group(&"enemies"):
		(e as Node2D).global_position += Vector2(0, 3000)
	# a fixed camera at the hero's start
	_cam = Camera2D.new()
	_cam.name = "CaptureCam"
	var bk := HeroVisual.body_scale(hero.get("visual") as SpriteSet)  # v0.6.3: 1.0 for Hunfolk
	_cam.position = hero.global_position + Vector2(0, -16.0 * bk)
	_cam.zoom = Vector2(1.5, 1.5) if bk <= 1.3 else Vector2(1.25, 1.25)
	# optional look for review reels: CAPTURE_MOOD=day (lighting mood id), CAPTURE_ZOOM=1.6 (closer camera)
	_zmul = maxf(0.25, float(OS.get_environment("CAPTURE_ZOOM"))) if OS.get_environment("CAPTURE_ZOOM") != "" else 1.0
	_cam.zoom *= _zmul
	var mood := OS.get_environment("CAPTURE_MOOD")
	var lt := root.get_node_or_null(^"Lighting")
	if mood != "" and lt != null:
		lt.call("set_mood", StringName(mood), 0.0)
	w.add_child(_cam)
	_cam.make_current()
	_cam.set_process(false)
	hero.set("facing", Vector2.RIGHT)
	hero.set("hface", 1)
	hero.call("_idle")


func _companions(show: bool) -> void:
	var w: Node = current_scene
	if show:
		var tr: Variant = w.get("trail")
		if tr is Object and (tr as Object).has_method(&"reset"):
			tr.call(&"reset", hero.global_position)
		if w.has_method(&"respawn_companions"):
			w.call(&"respawn_companions")
	var comps: Variant = w.get("companions")
	if not (comps is Array):
		return
	for c in comps:
		if is_instance_valid(c):
			(c as Node2D).visible = show
			(c as Node).process_mode = Node.PROCESS_MODE_INHERIT if show else Node.PROCESS_MODE_DISABLED


func _target(at: Vector2) -> Node2D:
	var sc: Node = current_scene
	sc.call("_spawn_wild", &"ripplet", at)
	await process_frame
	await process_frame
	var best: Node2D = null
	for e in get_nodes_in_group(&"enemies"):
		var en := e as Node2D
		if en.global_position.distance_to(at) < 6.0:
			best = en
	if best:
		_pins.append([best, at])
		best.set("_lunge_cd", 5.0)
	return best


func _clear_targets() -> void:
	for p in _pins:
		if is_instance_valid(p[0]):
			(p[0] as Node).queue_free()
	_pins.clear()


func _reset_hero(at: Vector2, face := Vector2.RIGHT) -> void:
	hero.global_position = at
	if want_races != ["hunfolk"]:  # v0.6.3 race reels: followers line up behind the hero, not on top of a small one
		var tr: Variant = current_scene.get("trail")
		if tr is Object and (tr as Object).has_method(&"reset"):
			tr.call(&"reset", at)
	hero.set("velocity", Vector2.ZERO)
	hero.set("facing", face)
	hero.set("hface", -1 if face.x < 0.0 else 1)
	hero.call("_idle")


func _reel(g: Node, ck: String, h: String, reel: String, race := "hunfolk") -> void:
	var cls: String = CLASSES[ck][0]
	var name := "class-%s-%s-%s" % [CLASSES[ck][1], reel, h]
	if race != "hunfolk":
		name = "race-%s-%s-%s-%s" % [race, CLASSES[ck][1], reel, h]
	await _enter(g, h, cls, race)
	if reel == "ability":
		_equip_race_active(g)
	_companions(ck == "tamer" or (reel == "ability" and race in ["yomayu", "rillkin"]))
	var sv: SpriteSet = hero.get("visual")
	var info := {"class": cls, "hero": h, "race": race, "reel": reel, "set": String(sv.id) if sv else "", "weapon": sv.weapon if sv else "",
		"status": sv.weapon_status if sv else "", "sheets": Array(sv.sheets) if sv else []}
	print("[cap] %s set=%s weapon=%s status=%s" % [name, info["set"], info["weapon"], info["status"]])
	var start := hero.global_position
	if race != "hunfolk":
		_fit_race_cam(ck, reel, sv)
	match reel:
		"move":
			await _move_reel(name, info)
		"combo":
			await _combo_reel(name, info, ck, start)
		"dodge":
			await _dodge_reel(name, info, start)
		"skills":
			await _skills_reel(name, info, start)
		"ability":
			await _ability_reel(name, info, start)
	_clear_targets()
	await wait(0.1)


## v0.6.3 race sprites: the race reels' camera. CAPTURE_ZOOM scales it, capped so the whole body (height_px x 1.35)
## fits the 640x360 crop; the body is centred vertically, and the bow / spear reels look a little ahead so the
## target and the shot path stay in frame.
func _fit_race_cam(ck: String, reel: String, sv: SpriteSet) -> void:
	var hpx := float(sv.height_px) if sv else 44.0
	var z := minf(_cam.zoom.x, 180.0 / (hpx * 1.35))
	if reel == "combo" and ck in ["bow", "spear"]:
		z = minf(z, 160.0 / 90.0)  # +-90 world px across (centre 24 ahead): the hero, the target at 72 and the lunge
	_cam.zoom = Vector2(z, z)
	_cam.position = hero.global_position + Vector2(24.0 if (reel == "combo" and ck in ["bow", "spear"]) else 0.0, -hpx * 0.5)


func _move_reel(name: String, info: Dictionary) -> void:
	_rec_start(name, info)
	cap("idle")
	await wait(0.8)
	await hold(&"move_right", 0.9, "D walk")
	await hold(&"move_down", 0.6, "S walk")
	await hold(&"move_left", 0.9, "A walk")
	await hold(&"move_up", 0.6, "W walk")
	cap("idle")
	await wait(0.5)
	await hold2(&"run", &"move_right", 0.55, "Shift+D run")
	await hold2(&"run", &"move_left", 0.55, "Shift+A run")
	cap("run stop")
	await wait(0.9)
	_rec_stop()


func _mash(n: int, gap := 0.06) -> void:
	cap("J x%d (mash)" % n)
	for i in n:
		await press(&"attack", 0.04)
		await wait(gap)


func _combo_reel(name: String, info: Dictionary, ck: String, start: Vector2) -> void:
	var at := start + Vector2({"bow": 90, "light": 64}.get(ck, 34), 0)
	if want_races != ["hunfolk"]:  # v0.6.3 race reels: the bow target closer so it stays in the closer frame
		at = start + Vector2({"bow": 72, "light": 60}.get(ck, 34), 0)
	await _target(at)
	_reset_hero(start)
	await wait(0.3)
	_rec_start(name, info)
	cap("idle (sheathed)")
	await wait(0.6)
	await _mash(6)
	await wait(1.0)
	_reset_hero(start)
	await _mash(6)
	await wait(0.9)
	for i in 3:
		_reset_hero(start)
		await tapk(&"attack", "J (slow tap %d)" % (i + 1))
		await wait(0.45)
	if ck == "bow":
		await wait(0.4)  # let the chain window close so the held press starts the aim
		_reset_hero(start)
		await hold(&"attack", 0.9, "J held (aim), release = fire")
		await wait(0.6)
	cap("idle 4 s (sheathe)")
	await wait(5.4)
	_rec_stop()


func _dodge_reel(name: String, info: Dictionary, start: Vector2) -> void:
	_rec_start(name, info)
	cap("idle")
	await wait(0.5)
	for d in [[&"move_right", "K + D roll"], [&"move_left", "K + A roll"], [&"move_down", "K + S roll"], [&"move_up", "K + W roll"]]:
		cap(d[1])
		Input.action_press(d[0])
		await wait(0.03)
		await press(&"dodge", 0.05)
		await wait(0.05)
		Input.action_release(d[0])
		await wait(0.55)
		_reset_hero(start)
	await wait(0.3)
	cap("J then K (dodge cancels the swing)")
	await press(&"attack", 0.04)
	await wait(0.07)
	await press(&"dodge", 0.05)
	await wait(1.0)
	_rec_stop()


func _skills_reel(name: String, info: Dictionary, start: Vector2) -> void:
	_cam.zoom = Vector2(1.25, 1.25) * _zmul
	for i in 3:
		await _target(start + Vector2(40 + i * 14, -14 + i * 14))
	_reset_hero(start)
	await wait(0.3)
	_rec_start(name, info)
	cap("idle")
	await wait(0.5)
	var names := []
	for k in 3:
		var sd: SkillData = game().skill(k)
		names.append(sd.display_name if sd else "-")
	for k in 3:
		_reset_hero(start)
		await wait(0.1)
		await tapk(StringName("skill_%d" % (k + 1)), "%s %s" % [["Q", "E", "F"][k], names[k]])
		await wait(1.5)
	_rec_stop()


## v0.6.3 race sprites: the race's active skill (RaceActions.active_id) on F, the class's own Q skill kept.
func _equip_race_active(g: Node) -> void:
	var id := RaceActions.active_id(String(g.race))
	if id != &"" and not g.call("equip_skill", 2, id):
		push_warning("anim_capture: could not equip the race active %s" % id)
	var cds: Array = hero.get("skill_cd")
	for i in cds.size():
		cds[i] = 0.0


## The race's action shown twice with a target nearby, then one class skill (Q).
func _ability_reel(name: String, info: Dictionary, start: Vector2) -> void:
	_cam.zoom = _cam.zoom * (1.25 / 1.5)
	var tgt := await _target(start + Vector2(56, 0))
	_reset_hero(start)
	await wait(0.3)
	var race_sd: SkillData = game().skill(2)
	var cls_sd: SkillData = game().skill(0)
	info["race_skill"] = race_sd.display_name if race_sd else "-"
	_rec_start(name, info)
	cap("idle")
	await wait(0.5)
	for i in 2:
		_reset_hero(start)
		(hero.get("skill_cd") as Array)[2] = 0.0
		await wait(0.1)
		await tapk(&"skill_3", "F %s (race action%s)" % [info["race_skill"], " again" if i == 1 else ""])
		await wait(1.6)
	_reset_hero(start)
	await wait(0.1)
	await tapk(&"skill_1", "Q %s (class skill)" % (cls_sd.display_name if cls_sd else "-"))
	await wait(1.6)
	_rec_stop()
	if tgt == null:
		print("[cap] %s: no target spawned" % name)


# --- v0.7 environment reels -------------------------------------------------------------------------------------

## The place's waypoints (CAPTURE_PATH overrides): [{at: Vector2, run: bool}].
func _path() -> Array:
	var raw: Array = []
	var env := OS.get_environment("CAPTURE_PATH")
	if env != "":
		for leg in env.split(";", false):
			var p := leg.split(",")
			raw.append([float(p[0]), float(p[1]), 1 if p.size() > 2 and p[2].strip_edges() == "run" else 0])
	else:
		raw = PLACES[place].get("path", [[1000, 820]])
	var out_p: Array = []
	for r in raw:
		out_p.append({"at": Vector2(float(r[0]), float(r[1])), "run": r.size() > 2 and int(r[2]) != 0})
	return out_p


func _env_info(race: String, h: String, cls: String) -> Dictionary:
	var lt := root.get_node_or_null(^"Lighting")
	return {"place": place, "race": race, "hero": h, "class": cls, "reel": "walk", "fit": true,
		"mood": String(lt.call("mood")) if lt else "", "path": str(_path()) if not PLACES[place].has("dojo") else ""}


## Walk the hero to `to` with the real move actions (diagonals = two actions), Shift held when `run`.
## Gives up on a leg after `limit` s or when blocked for 0.6 s (logged), so a bad waypoint never hangs the run.
func _walk_to(to: Vector2, run: bool, limit := 12.0) -> void:
	var t := 0.0
	var stuck := 0.0
	var last := hero.global_position
	var held: Array = []
	if run:
		Input.action_press(&"run")
	while t < limit:
		var d := to - hero.global_position
		if d.length() < 6.0:
			break
		var want: Array = []
		if absf(d.x) > 4.0:
			want.append(&"move_right" if d.x > 0.0 else &"move_left")
		if absf(d.y) > 4.0:
			want.append(&"move_down" if d.y > 0.0 else &"move_up")
		for k in held:
			if not (k in want):
				Input.action_release(k)
		for k in want:
			if not (k in held):
				Input.action_press(k)
		held = want
		await physics_frame
		var dt := 1.0 / 30.0
		t += dt
		stuck = stuck + dt if hero.global_position.distance_to(last) < 0.3 else 0.0
		last = hero.global_position
		if stuck > 0.6:
			print("[cap] walk blocked at %s on the way to %s" % [hero.global_position, to])
			break
	for k in held:
		Input.action_release(k)
	if run:
		Input.action_release(&"run")


func _env_walk(g: Node, h: String, race: String) -> void:
	var ck: String = RACE_FIRST_CLASS.get(race, "sword")
	var cls: String = CLASSES[ck][0]
	var name := "env-%s-%s-walk%s" % [place, race, "" if h == "boy" else "-" + h]
	if PLACES[place].has("dojo"):
		await _dojo_walk(g, h, race, cls, name)
		return
	await _enter(g, h, cls, race)
	_cam.queue_free()  # the game's own camera follows the hero (CAPTURE_CAM=pan: a capture camera instead)
	_cam = null
	var gcam := current_scene.get("_cam") as Camera2D
	gcam.make_current()
	var cc := current_scene.get_node_or_null(^"CombatCam")
	if cc and OS.get_environment("CAPTURE_ZOOM") != "":
		cc.set("override_zoom", float(OS.get_environment("CAPTURE_ZOOM")))
	_companions(true)
	var path := _path()
	_reset_hero(path[0]["at"])
	if OS.get_environment("CAPTURE_CAM") == "pan":
		_cam = Camera2D.new()
		_cam.zoom = gcam.zoom
		_cam.position = path[0]["at"]
		current_scene.add_child(_cam)
		_cam.make_current()
		var tw := create_tween()
		tw.tween_property(_cam, "position", path[path.size() - 1]["at"], 9.0).set_trans(Tween.TRANS_SINE)
	await wait(0.6)
	var info := _env_info(race, h, cls)
	print("[cap] %s mood=%s" % [name, info["mood"]])
	var who := "%s %s" % [race.capitalize(), {"sword": "Sword Master", "tamer": "Beast Tamer", "light": "Light Bearer"}.get(ck, ck)]
	_rec_start(name, info)
	cap(who)
	await wait(0.6)
	for i in range(1, path.size()):
		cap("%s - %s" % [who, "Shift run" if path[i]["run"] else "walk"])
		await _walk_to(path[i]["at"], path[i]["run"])
	cap("%s - J x4" % who)
	for i in 4:
		await press(&"attack", 0.04)
		await wait(0.12)
	cap(who)
	await wait(1.0)
	_rec_stop()


## The dojo hall (scenes/battle/dojo_entrance.tscn): the hall's own scripted walk-in of the hero, the master's lines
## hidden with the rest of the UI. Ends before the team pick panel.
func _dojo_walk(g: Node, h: String, race: String, cls: String, name: String) -> void:
	await wait(0.2)
	g.create_character(h, race, cls)
	g.hero_level = LEVEL
	g.dojo_run = null
	g.enter_dojo(String(PLACES[place]["dojo"]))
	await process_frame
	_hide_ui()
	var info := _env_info(race, h, cls)
	info["scene"] = "dojo_entrance"
	info["mood"] = "none (the hall is painted in code; no Lighting attach)"
	print("[cap] %s (dojo hall %s)" % [name, PLACES[place]["dojo"]])
	await wait(0.1)
	_rec_start(name, info)
	cap("%s - the hall's own walk-in" % race.capitalize())
	await wait(4.5)
	_rec_stop()
	# then the first floor (the tactics battle board the hall leads to): dialogue skipped, the default team picked
	await key(KEY_SPACE)
	await wait(0.6)
	await key(KEY_ENTER)
	await wait(3.0)
	info = info.duplicate()
	info["scene"] = String(current_scene.name) if current_scene else "?"
	info["mood"] = String(root.get_node(^"Lighting").call("mood")) if root.has_node(^"Lighting") else ""
	print("[cap] %s floor 1 in %s" % [name, info["scene"]])
	_rec_start(name.replace("-walk", "-floor1"), info)
	cap("%s - dojo floor 1 (UI hidden)" % race.capitalize())
	await wait(4.0)
	_rec_stop()
	g.dojo_run = null


## One frame per camera tile over the whole map, at CAPTURE_ZOOM (default 0.25): FRAMES_DIR/survey-<place>/.
func _survey(g: Node, h: String, race: String) -> void:
	await _enter(g, h, CLASSES[RACE_FIRST_CLASS.get(race, "sword")][0], race)
	var size: Vector2 = current_scene.get_meta(&"map_size", Vector2(1920, 1152))
	var z := float(OS.get_environment("CAPTURE_ZOOM")) if OS.get_environment("CAPTURE_ZOOM") != "" else 0.25
	_cam.zoom = Vector2(z, z)
	var view := Vector2(480, 270) / z
	var info := {"place": place, "map_size": str(size), "zoom": z, "fit": true, "tiles": []}
	_rec_start("survey-" + place, info)
	_rec = false
	var y := view.y * 0.5
	while y < size.y + view.y * 0.5 - 1.0:
		var x := view.x * 0.5
		while x < size.x + view.x * 0.5 - 1.0:
			_cam.position = Vector2(x, y)
			await wait(0.25)
			_rec = true
			_rec_k = 1
			_caption = "%d,%d" % [int(x), int(y)]
			await process_frame
			await process_frame
			_rec = false
			x += view.x
		y += view.y
	_rec_stop()
