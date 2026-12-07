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

const CLASSES := {"sword": ["sword_master_sword", "sword-master-sword"], "spear": ["sword_master_spear", "sword-master-spear"],
	"bow": ["sword_master_bow", "sword-master-bow"], "light": ["light_bearer", "light-bearer"], "tamer": ["beast_tamer", "beast-tamer"]}
const ORDER := ["sword", "spear", "bow", "light", "tamer"]
const SPOT := Vector2(1000, 820)
const LEVEL := 20

var frames_dir := ""
var want_classes: Array = []
var want_heroes: Array = []
var want_reels: Array = []
var _rec := false
var _rec_dir := ""
var _rec_n := 0
var _rec_k := 0
var _caps: Array = []
var _caption := ""
var _pins: Array = []  ## [[wild, pos]]
var _cam: Camera2D
var hero: Node2D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	frames_dir = a[0] if a.size() > 0 else "user://anim_frames"
	want_classes = ORDER.duplicate() if a.size() < 2 or a[1] == "all" else Array(a[1].split(","))
	want_heroes = ["boy", "girl"] if a.size() < 3 or a[2] == "all" else Array(a[2].split(","))
	want_reels = ["move", "combo", "dodge", "skills"] if a.size() < 4 or a[3] == "all" else Array(a[3].split(","))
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
	for ck in ORDER:
		if not (ck in want_classes):
			continue
		for h in want_heroes:
			for reel in ["move", "combo", "dodge", "skills"]:
				if reel in want_reels:
					await _reel(g, ck, String(h), reel)
	quit()


func _enter(g: Node, h: String, cls: String) -> void:
	g.create_character(h, "hunfolk", cls)
	g.hero_level = LEVEL
	if cls == "beast_tamer" and g.party.team.size() < 2:  # its whistle needs followers: Fox Kit + Froggle
		g.party.add(Popple.create(g.db.get_species(&"froggle"), 8))
	g.world_pos = SPOT
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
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
	_cam.position = hero.global_position + Vector2(0, -16)
	_cam.zoom = Vector2(1.5, 1.5)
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
	hero.set("velocity", Vector2.ZERO)
	hero.set("facing", face)
	hero.set("hface", -1 if face.x < 0.0 else 1)
	hero.call("_idle")


func _reel(g: Node, ck: String, h: String, reel: String) -> void:
	var cls: String = CLASSES[ck][0]
	var name := "class-%s-%s-%s" % [CLASSES[ck][1], reel, h]
	await _enter(g, h, cls)
	_companions(ck == "tamer")
	var sv: SpriteSet = hero.get("visual")
	var info := {"class": cls, "hero": h, "reel": reel, "set": String(sv.id) if sv else "", "weapon": sv.weapon if sv else "",
		"status": sv.weapon_status if sv else "", "sheets": Array(sv.sheets) if sv else []}
	print("[cap] %s set=%s weapon=%s status=%s" % [name, info["set"], info["weapon"], info["status"]])
	var start := hero.global_position
	match reel:
		"move":
			await _move_reel(name, info)
		"combo":
			await _combo_reel(name, info, ck, start)
		"dodge":
			await _dodge_reel(name, info, start)
		"skills":
			await _skills_reel(name, info, start)
	_clear_targets()
	await wait(0.1)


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
	_cam.zoom = Vector2(1.25, 1.25)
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
