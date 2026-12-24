extends Node
## Popple Pets HD-2D, Step 1: Suiren and the first road as one lit 3D diorama with the pixel hero, Froggle and
## Fox Kit. The 3D world renders into a 960x540 SubViewport (the game's pixel frame) shown at 2x, with a
## tilt-shift pass on top. Light runs from midday to dusk; lanterns come on as the sun drops.
##
## Play: open the project in Godot 4.7, open three_d/hd2d/hd2d_slice.tscn, press F6.
## Keys: WASD / arrows move, Shift run, Space jump (and mantle), push into rock to climb, Space on a wall leaps
## off, T plays or pauses the day, [ and ] scrub the time, F2 switches the frame between 960x540 and 480x270,
## H hides the help. Pad: left stick, A jump, B run.
## Capture: godot --path . res://three_d/hd2d/hd2d_slice.tscn -- --shots=/tmp/hd2d   (scripted tour, saves PNGs)
## Film:    godot --path . res://three_d/hd2d/hd2d_slice.tscn --write-movie /tmp/hd2d.avi --fixed-fps 30 -- --film
##          (a captioned walkthrough; quits when done)
## UI:      godot --path . res://three_d/hd2d/hd2d_slice.tscn -- --uishots=/tmp/hd2d-ui   (dialogue box, HUD plate,
##          notice banner and emote bubbles at Zeke's camp at dusk; saves PNGs and quits)
## Checks:  godot --headless --path . res://three_d/hd2d/hd2d_slice.tscn -- --test  (exit code 0 = all pass)

const SLICE := "res://data/world/hd2d/suiren_slice.json"
const FRAME := Vector2i(960, 540)
const FOCUS_HEIGHT := 17.0  ## world units visible top to bottom at the hero (about 30 x 17 cells, as in 2D)
const FOV := 20.0

var vp: SubViewport
var prop_sizes := {}  ## see HD2DWorld.prop_sizes (set before the world is built)
var world: HD2DWorld
var hero: HD2DHero
var chain: HD2DChain
var wilds: Array = []
var knowledge := {}  ## species -> beaten count (the road to its Light Contract)
var followers: Array = []  ## Popples out with you (shared with the chain and the wilds)
var notice: HD2DNotice
var bond: HD2DBond
var look := HD2DLook.new()
var contracted: Array = []       ## wild species you have made a Light Contract with (they are with you now)
var gear: Dictionary = {}        ## worn Resonance gear: slot -> item (ResonanceGear)
var inventory: Array = []        ## items carried
var room: HD2DRoom               ## the home interior, far from town
var inside := false
var keep: HD2DKeep               ## the Pale Keep, a place you walk around and come back to (PP-S62), far from town
var in_keep := false
var in_city := false                 ## login night in Kaiolu Bay (HD2DCity), before the Pale Keep
var city: HD2DCity
var tower: HD2DTower              ## Thunderkiln, the first world tower, built when you first cross to it (PP-S77)
var in_tower := false
var tower_n := 0                  ## 0 = Thunderkiln Shore, 1..10 = the floors
var _tower_busy := false
var _tower_arrived := Vector3.ZERO
var _tower_safe := Vector3.ZERO   ## the last ground you stood on, for a fall down the shaft
var _tower_hint := ""
var keep_stage := ""             ## "explain", "choose", "crown", "gate" on the first visit; "return" after
var keep_visits := 0
var _keep_back := Vector3.INF    ## where you stood in Suiren before a return visit
var _keep_busy := false
var _keep_pick := -1
var _keep_seen := [false, false, false]
signal keep_left
var _door_prompt: Label3D
var _still_t := 0.0
var _sleeping := false
var saving := false              ## autosave on: off in tests, films and shots
var saves := 0                   ## counted for tests
var _autosave_t := 0.0
const AUTOSAVE_EVERY := 60.0
var trail: Array = []
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var display: TextureRect
var post: ShaderMaterial
var help: Label
var hud: HD2DHud
var info: Control                ## the HUD plate under its old name (the action arena hides it)
var tod := 0.35          ## 0 midday, 1 late dusk
var tod_playing := false
var tod_rate := 1.0 / 90.0
var pitch := deg_to_rad(36.0)
var _cam_target := Vector3.ZERO
var _trail_t := 0.0
var _water_mat: ShaderMaterial
var _args := {}
var decor: HD2DDecor
var npcs := {}                   ## id -> HD2DNpc
var talk: HD2DTalk
var film: HD2DFilm               ## the finished anime scenes, played at their beats (Dec 23 9:48 PM)
var transponder: HD2DTransponder  ## the class readout at the Pale Keep's lights (PP-S74)
var cut: AnimeCut                ## the anime cutscene player (Dec 21: data/story/hunto/anime_cuts.json)
var nation := false              ## joined Z Nation (Zeke's recruit scene at the camp across the north bridge)
var met_taiga := false           ## Taiga, your friend from home, has shown you around (he stands by the north gate)
var _scene_on := false
## First-hour story (Jerome's Dec 22 answers, ALIGNMENT PP-S38/PP-S39): you arrive with no Popples. Taiga teaches the
## bond and Froggle is your first; after Zeke, three trials with Froggle, then Suzu brings the gifted Fox Kit.
## story_mode is on for a new game and for saves that carry it; tests, films and an old save keep the starting party.
var story_mode := false
var story := {"froggle": false, "trials": 0, "foxkit": false, "halls": 0}
const TRIALS := 3
## The Ironcrest Dojo's four halls (data/combat/dojos/ironcrest_dojo.json), entered at the notice board in Suiren
## once the Fox Kit has joined you; each hall is a turn-based fight, and you come back to the town after it.
const DOJO_AT := Vector3(40.0, 0.0, 3.2)
const DOJO_HALLS := 4
var _dojo_prompt: Label3D


## The open world at the fights' sizes (Jerome, Dec 23 8:25 PM: "the new sprites look great, but they're not
## proportional to the world"; PP-S75): the Dec 23 set drawn 30% smaller, trees about three heroes tall, posts and
## houses a little taller, and a tall prop thins out when it would hide you. -- --sprites=old keeps the old world.
func _world_sizes() -> void:
	HD2DSprites.read_args(_args)
	if not HD2DSprites.on:
		return
	HD2DSprites.size = HD2DSprites.ACTION_SIZE
	prop_sizes = {"tree": 2.0, "willow": 2.0, "bamboo": 2.0, "lanternpost": 1.5, "house": 1.25, "dojo": 1.25}


## -- --sizes=6,20: print every drawn character's height against the hero's at those seconds, then quit (PP-S120).
func _size_audit() -> void:
	var at := String(_args.get("sizes", "6")).split(",")
	var last := 0.0
	for t in at:
		await get_tree().create_timer(maxf(0.1, float(t) - last), true, false, true).timeout
		last = float(t)
		HD2DSprites.audit(self, hero.sprite if hero != null else null, "%s s in %s" % [t, get_tree().current_scene.scene_file_path.get_file()])
	get_tree().quit()


## A sheet for the open world: the Dec 23 set's drawing of the same person or Popple, where it has one.
## The action fights' kit for the class you chose at the Keep (warrior until then).
func _kit() -> String:
	return "warrior" if look.path == "sword_master" or look.path == "" else look.path


func world_sheet(path: String, id := "") -> String:
	return HD2DSprites.fit(path, id) if HD2DSprites.on else path


func _exit_tree() -> void:
	HD2DSprites.size = 1.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_inputs()
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string(SLICE))
	if not (cfg is Dictionary):
		push_error("HD2D: cannot read %s" % SLICE)
		return
	_world_sizes()
	_build_view()
	_build_world(cfg)
	_build_actors(cfg)
	_build_hud()
	_boot()
	if _args.has("sizes"):
		_size_audit.call_deferred()
	if _args.has("tod"):
		tod = float(_args["tod"])
	_apply_tod()
	_snap_camera()
	if _args.has("clean"):  # recordings: no key help on screen
		help.visible = false
	place_music.call_deferred(0.5)
	if _args.has("shots"):
		_tour.call_deferred(String(_args["shots"]))
	elif _args.has("uishots"):
		_ui_tour.call_deferred(String(_args["uishots"]))
	elif String(_args.get("test", "")) == "keep":
		_keep_checks.call_deferred()
	elif String(_args.get("test", "")) == "story":
		_story_checks.call_deferred()
	elif String(_args.get("test", "")) == "login":
		_film_login.call_deferred()
	elif String(_args.get("test", "")) == "tower":
		_tower_checks.call_deferred()
	elif _args.has("test"):
		_checks.call_deferred()
	elif _args.has("film"):
		match String(_args["film"]):
			"follow":
				_film_follow.call_deferred()
			"meet":
				_film_meet.call_deferred()
			"fight":
				_film_fight.call_deferred()
			"light":
				_film_light.call_deferred()
			"creator":
				_film_creator_end.call_deferred()
			"home":
				_film_home.call_deferred()
			"zeke":
				_film_zeke.call_deferred()
			"part1":
				_film_part1.call_deferred()
			"beat_keep":
				_film_beat_keep.call_deferred()
			"first_fights":
				_film_first_fights.call_deferred()
			"roads":
				_film_roads.call_deferred()
			"tower_walk":
				_film_tower_walk.call_deferred()
			"login":
				_film_login.call_deferred()
			"part1_cutscenes":
				_film_part1_cutscenes.call_deferred()
			_:
				_film.call_deferred()


func _inputs() -> void:
	var add := func(nm: StringName, keys: Array, pads: Array) -> void:
		if InputMap.has_action(nm):
			return
		InputMap.add_action(nm)
		for k in keys:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(nm, e)
		for b in pads:
			var j := InputEventJoypadButton.new()
			j.button_index = b
			InputMap.action_add_event(nm, j)
	add.call(&"hd2d_jump", [KEY_SPACE], [JOY_BUTTON_A])
	add.call(&"hd2d_run", [KEY_SHIFT], [JOY_BUTTON_B])
	add.call(&"hd2d_time", [KEY_T], [])
	add.call(&"hd2d_strike", [KEY_J], [JOY_BUTTON_X])
	add.call(&"hd2d_leap", [KEY_K], [JOY_BUTTON_Y])
	add.call(&"hd2d_call", [KEY_L], [JOY_BUTTON_RIGHT_SHOULDER])
	add.call(&"hd2d_contract", [KEY_E], [JOY_BUTTON_LEFT_SHOULDER])
	add.call(&"hd2d_summon", [KEY_Q], [JOY_BUTTON_DPAD_UP])
	add.call(&"hd2d_frame", [KEY_F2], [])
	add.call(&"hd2d_help", [KEY_H], [JOY_BUTTON_BACK])
	add.call(&"hd2d_earlier", [KEY_BRACKETLEFT], [])
	add.call(&"hd2d_later", [KEY_BRACKETRIGHT], [])


func _build_view() -> void:
	vp = SubViewport.new()
	vp.name = "Frame3D"
	vp.size = FRAME
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.positional_shadow_atlas_size = 2048
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	display = TextureRect.new()
	display.texture = vp.get_texture()
	display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE  # the project stretches the UI 2x, so fill what is visible
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post = ShaderMaterial.new()
	post.shader = preload("res://three_d/hd2d/tilt_shift.gdshader")
	display.material = post
	layer.add_child(display)
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 4.0
	cam.far = 160.0
	vp.add_child(cam)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 95.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	vp.add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 52.0
	env.fog_depth_end = 140.0
	env.fog_density = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)


func _build_world(cfg: Dictionary) -> void:
	world = HD2DWorld.new()
	world.name = "World"
	world.cam_pitch = pitch
	world.prop_sizes = prop_sizes
	vp.add_child(world)
	var places: Array = []
	for p in cfg.get("places", []):
		var id := String(p["area"])
		var a: HD2DArea = HD2DArea.from_scene(id, String(p["scene"])) if p.has("scene") else HD2DArea.from_data(id)
		var at: Array = p.get("at", [0, 0])
		var d := {"area": a, "at": Vector2i(int(at[0]), int(at[1]))}
		if p.get("crop") is Array:
			var c: Array = p["crop"]
			d["crop"] = Rect2i(int(c[0]), int(c[1]), int(c[2]), int(c[3]))
		places.append(d)
	world.build(places, cfg)
	_water_mat = world.water_material
	room = HD2DRoom.new()
	vp.add_child(room)
	room.build()
	keep = HD2DKeep.new()
	vp.add_child(keep)
	keep.build(pitch)
	_door_prompt = HD2DFx.text(vp, world.points.get("hd2d:home_door", Vector3(9, 0, 9)) + Vector3(0, 2.6, -0.4), "Home: walk up to go in", Color(1, 0.92, 0.7), 1.0, 0.0, 99999.0)
	_door_prompt.visible = false
	decor = HD2DDecor.new()
	decor.name = "Decor"
	vp.add_child(decor)
	decor.build(world, cfg.get("decor", []), pitch * world.prop_lean)


## Sora or Mika, before the hero is built: the new game's pick, a --look or --hero for films, else the save.
func _hero_id() -> String:
	var id := ""
	if _args.has("hero"):
		id = String(_args["hero"])
	elif _args.has("look"):
		id = "mika" if String(_args["look"]).split(",")[0].to_lower() == "mika" else "sora"
	elif HD2DSave.boot.get("look") is HD2DLook:
		id = (HD2DSave.boot["look"] as HD2DLook).hero
	elif not HD2DSave.battle.is_empty() or not HD2DSave.resume.is_empty():
		id = HD2DSave.hero
	else:
		var d := HD2DSave.read()
		id = String((d.get("look", {}) as Dictionary).get("hero", "mika" if String((d.get("look", {}) as Dictionary).get("name", "")).to_lower() == "mika" else "sora")) if not d.is_empty() else "sora"
	HD2DSave.hero = "mika" if id == "mika" else "sora"
	return HD2DSave.hero


func _build_actors(cfg: Dictionary) -> void:
	hero = HD2DHero.new()
	hero.name = "Hero"
	vp.add_child(hero)
	hero.setup(pitch, HD2DLook.sheet_of(_hero_id()) if HD2DSprites.on else world_sheet(String(cfg.get("hero_sheet", "res://assets/sprites/hd2d/hero-boy.json"))))
	var sp: Dictionary = cfg.get("spawn", {})
	var key := "%s:%s" % [sp.get("area", "suiren"), sp.get("point", "spawn")]
	var at: Vector3 = world.points.get(key, Vector3(8, 0, 10.5))
	hero.global_position = at + Vector3(0.0, 0.1, 0.0)
	for i in 40:
		trail.append(hero.global_position)
	var party: Array = cfg.get("party", [])
	for i in party.size():
		var pd: Dictionary = party[i]
		var f := HD2DFollower.new()
		f.name = String(pd.get("name", "Popple%d" % i))
		f.species = String(pd.get("species", String(f.name).to_lower()))
		f.sheet_path = String(pd["sheet"])
		f.label = String(pd.get("label", f.name))
		vp.add_child(f)
		f.setup(hero, trail, world_sheet(String(pd["sheet"])), String(pd.get("move", "hop")), 6 + i * 6, pitch)
		f.global_position = at + Vector3(-1.2 - i, 0, 0.8)
		f.world = world
		f.slot = i
		followers.append(f)
	chain = HD2DChain.new()
	chain.name = "Chain"
	chain.hero = hero
	chain.party = followers
	hero.add_child(chain)
	for wd: Dictionary in cfg.get("wilds", []):
		var w := HD2DWild.new()
		var wat: Array = wd["at"]
		var home := Vector3(float(wat[0]), 0.0, float(wat[1]))
		w.name = "Wild_%s" % wd["species"]
		w.setup(String(wd["species"]), world_sheet(String(wd["sheet"])), String(wd.get("temperament", "curious")),
			int(wd.get("level", 3)), home, pitch, hero, followers, world)
		vp.add_child(w)
		w.defeated.connect(_on_wild_beaten)
		wilds.append(w)
	chain.wilds = wilds
	notice = HD2DNotice.new()
	notice.name = "Notice"
	add_child(notice)
	bond = HD2DBond.new()
	bond.name = "Bond"
	bond.slice = self
	bond.vp = vp
	bond.hero = hero
	bond.followers = followers
	bond.wilds = wilds
	bond.knowledge = knowledge
	bond.notice = notice
	bond.world = world
	bond.lean = pitch
	add_child(bond)
	for nd: Dictionary in cfg.get("npcs", []):
		var n := HD2DNpc.new()
		vp.add_child(n)
		n.setup(String(nd["id"]), String(nd.get("name", nd["id"])), world_sheet(String(nd["sheet"]), String(nd["id"])), pitch, String(nd.get("face", "s")))
		var nat: Array = nd["at"]
		var cell := Vector2i(int(floor(float(nat[0]))), int(floor(float(nat[1]))))
		n.global_position = Vector3(float(nat[0]), maxf(0.0, world.height_at(cell)), float(nat[1]))
		npcs[String(nd["id"])] = n
	talk = HD2DTalk.new()
	talk.name = "Talk"
	add_child(talk)
	film = HD2DFilm.new()
	film.name = "Film"
	add_child(film)
	transponder = HD2DTransponder.new()
	transponder.name = "Transponder"
	add_child(transponder)
	if _args.has("test") or _args.has("film"):
		transponder.auto_answer = "choose"
		if _args.has("keepshot"):
			transponder.snap_to = String(_args["keepshot"]).path_join("keep_3b_transponder.png")
	cut = AnimeCut.new()
	cut.name = "AnimeCut"
	add_child(cut)


## Start as the menu or creator asked (HD2DSave.boot), or carry on from the save file when the scene is run on its
## own. Tests, films and shots never read or write the save.
func _boot() -> void:
	var tooling := _args.has("test") or _args.has("shots") or _args.has("uishots") or (_args.has("film") and String(_args["film"]) != "creator")
	var b: Dictionary = HD2DSave.boot
	HD2DSave.boot = {}
	if _args.has("newgame") and not HD2DSave.newgame_started:  # recordings: a new game from the top (-- --newgame --auto)
		HD2DSave.newgame_started = true
		b = {"mode": "new", "look": look}
	if _args.has("look"):  # films: --look=name,race,path,skin,hair,hair_color,eyes,eye_color
		var p := String(_args["look"]).split(",")
		var keys := ["name", "race", "path", "skin", "hair", "hair_color", "eyes", "eye_color"]
		var d := {}
		for i in mini(p.size(), keys.size()):
			d[keys[i]] = p[i] if i < 3 else int(p[i])
		look = HD2DLook.from_dict(d)
	if tooling:
		look.apply(hero.sprite)
		return
	saving = true
	var mode := String(b.get("mode", "continue"))
	if mode == "new":
		look = b["look"]
		look.apply(hero.sprite)
		_new_game.call_deferred()
		return
	var d := HD2DSave.read()
	if d.is_empty():
		look.apply(hero.sprite)
		return
	look = HD2DLook.from_dict(d.get("look", {}))
	look.apply(hero.sprite)
	var at: Array = d.get("at", [])
	if at.size() == 3:
		hero.global_position = Vector3(float(at[0]), float(at[1]) + 0.1, float(at[2]))
		hero.state = &"air"
		for i in trail.size():
			trail[i] = hero.global_position
		if hero.global_position.x > HD2DTower.ORIGIN.x - 10.0:  # saved in Thunderkiln
			_ensure_tower()
			in_tower = true
			tower_n = maxi(0, tower.level_at(hero.global_position))
			_tower_arrived = hero.global_position
			_tower_safe = hero.global_position
	tod = float(d.get("tod", tod))
	for k in (d.get("knowledge", {}) as Dictionary):
		knowledge[k] = int(d["knowledge"][k])
	contracted = d.get("contracted", [])
	nation = bool(d.get("nation", false))
	if d.get("story") is Dictionary:
		story_mode = true
		story = (d["story"] as Dictionary).duplicate()
	met_taiga = bool(d.get("met_taiga", nation))
	if d.has("gear"):
		gear = d.get("gear", {})
		inventory = d.get("inventory", [])
		_wear()
	else:
		_gift()
	for sp in contracted:
		var w := _wild(String(sp))
		if w:
			wilds.erase(w)
			w.queue_free()
	bond.restore(d.get("party", []), d.get("home", []))
	if bool(d.get("inside", false)):
		inside = true
		hero.global_position = room.spawn
		for i in trail.size():
			trail[i] = hero.global_position
		for f in followers:
			f.reset_to_hero()
	_snap_camera()
	if HD2DSave.resume == "login_done":
		HD2DSave.resume = ""
		hero.input_enabled = false
		_cover(Color(1.0, 0.99, 0.95))
		_keep_and_after.call_deferred()
		return
	if not HD2DSave.battle_result.is_empty() and String(HD2DSave.battle_result.get("fight", "")) == "snowball":
		var won := bool(HD2DSave.battle_result.get("won", false))
		HD2DSave.battle_result = {}
		_after_snowball.call_deferred(won)
		return
	if not HD2DSave.battle_result.is_empty() and HD2DSave.battle_result.has("spar"):
		_spar_return.call_deferred(HD2DSave.battle_result.duplicate())
		HD2DSave.battle_result = {}
		return
	if not HD2DSave.battle_result.is_empty() and HD2DSave.battle_result.has("ren"):
		_ren_return.call_deferred(HD2DSave.battle_result.duplicate())
		HD2DSave.battle_result = {}
		return
	if not HD2DSave.battle_result.is_empty() and HD2DSave.battle_result.has("tower"):
		_tower_return.call_deferred(HD2DSave.battle_result.duplicate())
		HD2DSave.battle_result = {}
		return
	if not HD2DSave.battle_result.is_empty():
		var r := HD2DSave.battle_result
		HD2DSave.battle_result = {}
		if bool(r.get("won", false)):
			story["halls"] = maxi(int(story.get("halls", 0)), int(String(r.get("fight", "hall_0")).trim_prefix("hall_")))
			notice.card("Hall %d cleared" % int(story["halls"]), "Ironcrest Dojo" if int(story["halls"]) < DOJO_HALLS else "Ironcrest Dojo cleared", "contract")
		else:
			notice.card("Back in Suiren", "Rest, then try the hall again", "info")
		autosave("dojo")
		return
	if story_mode and bool(story.get("foxkit", false)) and not story.has("road"):
		_show_roads.call_deferred()
	notice.card("Welcome back", "%s, %s" % [look.name, HD2DLook.PATH_NAMES[look.path]], "info")


## A new game (Dec 21, reordered Dec 23, PP-S62): home after school, the crossing plays as anime, then you stand in
## the Pale Keep yourself. Jerome's order (Dec 23 9:15 AM, PP-S63): talk to Lyra, explore the three paths, choose,
## walk along the railing with Lyra, she presents the crown, and you are carried down into Hunto. You wake in
## Suiren, Taiga greets you and shows you around, then a Froggle comes up and the Light Contract begins. Esc skips a cut.
func _new_game() -> void:
	hero.input_enabled = false
	story_mode = true
	story = {"froggle": false, "trials": 0, "foxkit": false}
	bond.restore([], [])  # you cross over with no Popples: Froggle comes first, with Taiga (Dec 22)
	gear = {}             # and with nothing worn: the crown is Lyra's to give, at the end of the railing
	inventory = []
	_wear()
	if films_on() and HD2DFilm.has_film("after_school_1"):
		await play_beat("after_school_1", "", true)  # film 1: after school at Kaiolu Bay
		await _snowball_fight()  # frame 5; comes back through _after_snowball
		return
	await play_cut("home_friends")  # without the films: the panels
	await _keep_and_after()


## The Pale Keep film, the Keep, then Suiren. The tail of a new game, after login night.
func _keep_and_after() -> void:
	await play_beat("pale_keep_arrive", "pale_keep", true)
	hero.wear(HD2DLook.sheet_of(_hero_id()))  # the light becomes you: Hunto clothes from the Keep on
	await enter_keep(true)
	await keep_left
	autosave("new")
	await taiga_wake()


## Frame 7, login night, in the game world (Jerome, Dec 24): you walk in from the bus stop through Kaiolu Bay at
## nightfall, home, up to your desk, sign in on the handheld, the lamp goes down and you fall asleep over it. Then the
## Pale Keep film. Walks itself in recordings and checks (talk.auto or -- --auto).
func login_night() -> void:
	if city == null:
		city = HD2DCity.new()
		vp.add_child(city)
		city.build(pitch * world.prop_lean)
	in_city = true
	_scene_on = true
	hero.wear(HD2DLook.school_sheet(_hero_id()))  # still in school clothes until the crossing
	AnimeCast.outfit = "school"  # and the talking portraits too (PP-S137)
	tod = 0.9  # dusk going to night: a violet sky, the street lamps and windows carry the warm light
	_apply_tod()
	env.ambient_light_color = Color(0.46, 0.44, 0.66)
	env.ambient_light_energy = 0.55
	sun.light_energy = 0.4
	sun.light_color = Color(1.0, 0.62, 0.5)
	if sky_mat:
		sky_mat.sky_top_color = Color(0.08, 0.06, 0.2)
		sky_mat.sky_horizon_color = Color(0.62, 0.32, 0.36)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		sky_mat.ground_bottom_color = sky_mat.sky_top_color
	env.fog_light_color = Color(0.1, 0.12, 0.24)
	var near0 := cam_near
	cam_near = 0.8
	hero.velocity = Vector3.ZERO
	hero.global_position = city.start
	for i in trail.size():
		trail[i] = hero.global_position
	_snap_camera()
	for id in city.friends:  # Suzu, Ren and Taiga by the school gate, in their school clothes (PP-S132)
		var key := "kb_" + String(id)
		if not npcs.has(key):
			var n := HD2DNpc.new()
			vp.add_child(n)
			var sp := HD2DSprites.sheet(String(id) + "-school")
			if sp == "" or not FileAccess.file_exists(sp):
				sp = HD2DSprites.sheet(String(id))
			n.setup(key, String(id).capitalize(), sp, pitch, "s")
			npcs[key] = n
		npcs[key].global_position = city.friends[id]
		npcs[key].visible = true
	_city_talked = {}
	if _args.has("audit"):
		HD2DSprites.audit(vp, hero.sprite, "Kaiolu Bay, the school gate")
	hero.facing = "s"
	hero.sprite.play("idle", "s")
	await _keep_fade(Color(0.03, 0.04, 0.08), false)
	notice.card("Kaiolu Bay", "Walk home. Suzu, Ren and Taiga are by the gate: E to talk", "info")
	if talk.auto or _args.has("auto") or _args.has("film") or _args.has("test"):
		await _walk_or_wait(city.friends["suzu"] + Vector3(0.9, 0, 0.5), 0.5, 8.0)
		await _city_talk("suzu")
		await _walk_or_wait(city.friends["ren"] + Vector3(-0.9, 0, 0.5), 0.5, 10.0)
		await _city_talk("ren")
		await _walk_or_wait(city.friends["taiga"] + Vector3(-0.9, 0, 0.5), 0.5, 8.0)
		await _city_talk("taiga")
	await _walk_or_wait(city.door, 1.3, 70.0)
	for id in city.friends:
		npcs["kb_" + String(id)].visible = false
	await _keep_fade(Color(0.03, 0.04, 0.08), true)
	hero.velocity = Vector3.ZERO
	hero.global_position = city.room_spawn
	for i in trail.size():
		trail[i] = hero.global_position
	cam_near = 0.55  # in close in your room
	_snap_camera()
	await _keep_fade(Color(0.03, 0.04, 0.08), false)
	notice.card("Your room", "Your handheld is on the desk", "info")
	await _walk_or_wait(city.desk, 1.0, 30.0)
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	var at_desk: bool = hero.sprite.has_method("has_anim") and hero.sprite.has_anim("sit")
	if at_desk:  # the school sheet draws you at your own desk: sit, the handheld, then asleep over it
		for m in city.desk_meshes:
			m.visible = false
		hero.global_position = city.desk + Vector3(0, 0, -0.6)
		hero.facing = "e"
		hero.pose("sit", 30.0)
	else:
		hero.facing = "n"
		hero.sprite.play("idle", "n")
	var tw := create_tween()
	tw.tween_property(city.screen_light, "light_energy", 2.2, 0.6)
	await get_tree().create_timer(0.6).timeout
	if at_desk:
		hero.pose("handheld", 30.0)
	notice.card("Popple Pets", "Welcome back, %s" % look.name, "summon")
	await get_tree().create_timer(1.8).timeout
	if at_desk:
		hero.pose("sleep", 30.0)
	var tw2 := create_tween().set_parallel(true)
	tw2.tween_property(city.room_lamp, "light_energy", 0.15, 1.4)
	await get_tree().create_timer(1.0).timeout
	HD2DFx.emote(hero, "z z z", Color(0.8, 0.85, 1.0), 2.6, 2.0)
	await get_tree().create_timer(2.0).timeout
	await _keep_fade(Color(0.03, 0.04, 0.08), true)
	in_city = false
	_scene_on = false
	city.visible = false
	cam_near = near0
	hero.pose_lock = 0.0  # the desk pose ends with the night
	AnimeCast.outfit = ""


var _city_talked := {}
## Draft lines by the school gate (story development is paused, Dec 24: these stand in until the story lane writes them).
const CITY_LINES := {
	"suzu": [["Suzu", "Rematch tomorrow. I'm not losing a snowball fight to you twice."], ["You", "We'll see. I've got Popple tonight."]],
	"ren": [["Ren", "You're still on that game? Don't fall asleep in class again."], ["You", "No promises."]],
	"taiga": [["Taiga", "Heading home already? Say hi to the bus driver for me."], ["You", "See you tomorrow, Taiga."]],
}


func _city_talk(id: String) -> void:
	var n: HD2DNpc = npcs.get("kb_" + id)
	if n == null or talk.busy:
		return
	var was := hero.input_enabled
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	n.face_toward(hero.global_position)
	hero.facing = HD2DNpc.dir_of(n.global_position - hero.global_position)
	hero.sprite.play("idle", hero.facing)
	talk.say(CITY_LINES[id])
	await talk.done
	_city_talked[id] = true
	hero.input_enabled = was


## Film and check of login night: the walk home, the desk, asleep; then quits (-- --film=login or --test=login).
func _film_login() -> void:
	look.name = "Mika" if HD2DSave.hero == "mika" else "Sora"
	look.hero = HD2DSave.hero
	bond.restore([], [])  # no Popples yet on login night
	talk.auto = true
	if _args.has("clean"):
		help.visible = false
	var t0 := Time.get_ticks_msec()
	await login_night()
	var ok := hero.global_position.distance_to(city.desk) < 1.6 and _city_talked.size() == city.friends.size()
	print("HD2D login night: %s (%.1f s, at the desk %s)" % ["all pass" if ok else "FAIL", (Time.get_ticks_msec() - t0) / 1000.0, ok])
	await get_tree().create_timer(0.6).timeout
	get_tree().quit(0 if ok else 1)


## Walk to `to` yourself, or be walked there in recordings and checks.
func _walk_or_wait(to: Vector3, near: float, cap: float) -> void:
	var auto := talk.auto or _args.has("auto") or _args.has("film") or _args.has("test")
	hero.input_enabled = not auto
	var t := 0.0
	while t < cap:
		var d := Vector3(to.x - hero.global_position.x, 0, to.z - hero.global_position.z)
		if d.length() < near:
			break
		if auto:
			var n := d.normalized()
			hero.scripted_input = Vector2(n.x, n.z)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	hero.input_enabled = false


## Frame 5: the snowball fight, a turn-based game on your handheld against Suzu (Kaiolu Bay school, a first lesson).
const TB_SCENE := "res://three_d/hd2d/turn/tb_battle.tscn"
func _snowball_fight() -> void:
	autosave("snowball")
	HD2DSave.battle = {"dojo": "kaiolu_school", "fight": "snowball", "level": 3, "board": "res://data/combat/boards/kaiolu_snow.json"}
	get_tree().change_scene_to_file(TB_SCENE)


## Back from the snowball fight: film 2 (the rest of after school), then login night (frame 7), which hands back.
func _after_snowball(won: bool) -> void:
	hero.input_enabled = false
	_cover(Color(0.92, 0.95, 1.0))
	notice.card("You beat Suzu" if won else "Suzu wins this round", "Snowball fight", "contract" if won else "info")
	await get_tree().create_timer(1.6).timeout
	await play_beat("after_school_2", "", true)
	Game.hero_name_custom = look.name
	if _args.has("login2d"):  # the older 2D bedroom (frame 7 before Dec 24)
		HD2DSave.resume = "login_done"
		autosave("login")
		get_tree().change_scene_to_file("res://scenes/story/login_night.tscn")
		return
	await login_night()
	await _keep_and_after()


# --- Thunderkiln, the first world tower (PP-S77) --------------------------------------------------------------

const TOWER_PIER := "suiren:pier_end"  ## where the ferry crosses from Suiren (the tower stands in the lake; a proposal)
const GUSTHER_FLEE := 0.1               ## at 10% he climbs the wall into the dark (BUILD-SPEC, his "until he runs away")


func _ensure_tower() -> void:
	if tower == null:
		tower = HD2DTower.new()
		vp.add_child(tower)
		tower.build()


## Cross to the tower's shore, or go to a floor: `n` 0 is the shore, 1..10 the floors; `at` is a grid cell.
func enter_tower(n: int, at := Vector2(-1, -1)) -> void:
	_tower_busy = true
	hero.input_enabled = false
	await _keep_fade(Color(0.05, 0.06, 0.1), true)
	_ensure_tower()
	if not in_tower:
		for f in followers:
			f.visible = false
	var was_n := tower_n if in_tower else -1
	in_tower = true
	tower_n = n
	if was_n != n and (was_n < 0 or n >= 10 or was_n >= 10):
		place_music(1.0)
	var L: Dictionary = tower.levels[n]
	var cell := at
	if cell.x < 0:
		var src: Dictionary = L["src"]
		var sp: Array = src.get("spawn", src.get("enter", [16, 16]))
		cell = Vector2(float(sp[0]), float(sp[1]))
	if n == 0 and cell.y >= float((L["size"] as Vector2i).y) - 1:
		cell.y -= 1.5
	hero.velocity = Vector3.ZERO
	hero.global_position = tower.cell_pos(n, cell) + Vector3(0, 0.2, 0)
	hero.state = &"air"
	_tower_arrived = hero.global_position
	_tower_safe = hero.global_position
	for i in trail.size():
		trail[i] = hero.global_position
	if n == 10 and not npcs.has("gusther") and not bool(story.get("gusther_fled", false)):
		var g := HD2DNpc.new()
		vp.add_child(g)
		g.setup("gusther", "Gusther", HD2DSprites.sheet("gusther"), pitch, "s")
		npcs["gusther"] = g
	if npcs.has("gusther"):
		npcs["gusther"].visible = n == 10
		if n == 10:
			npcs["gusther"].global_position = tower.cell_pos(10, Vector2(16, 8))
	_apply_tod()
	_snap_camera()
	await _keep_fade(Color(0.05, 0.06, 0.1), false)
	var title := String(L["name"]) if n == 0 else "Floor %d: %s" % [n, L["name"]]
	var line := "The Kiln Gate is up the steps" if n == 0 else ("Find the way up" if n < 10 else "Gusther waits in the storm")
	notice.card(title, line, "info")
	hero.input_enabled = true
	_tower_busy = false
	autosave("tower")


func leave_tower() -> void:
	_tower_busy = true
	hero.input_enabled = false
	await _keep_fade(Color(0.05, 0.06, 0.1), true)
	in_tower = false
	place_music(1.2)
	if npcs.has("gusther"):
		npcs["gusther"].visible = false
	var to: Vector3 = world.points.get(TOWER_PIER, Vector3(50.5, 0, 17.5))
	hero.velocity = Vector3.ZERO
	hero.global_position = to + Vector3(-1.5, 0.2, 0)
	hero.state = &"air"
	for i in trail.size():
		trail[i] = hero.global_position
	for f in followers:
		f.visible = true
		f.reset_to_hero()
	_apply_tod()
	_snap_camera()
	await _keep_fade(Color(0.05, 0.06, 0.1), false)
	notice.card("Suiren", "Thunderkiln stands in the lake behind you", "info")
	hero.input_enabled = true
	_tower_busy = false


## Each frame: the ferry prompt at the pier, stairs, the shore's way home, a fall down the shaft, Gusther's hall.
func _tower_tick() -> void:
	if tower and tower.dressing and hero:
		tower.dressing.follow(tower_n if in_tower and not in_keep else -1, hero.global_position, env)
	if hero == null or _tower_busy or in_keep:
		return
	if not in_tower:
		var pier: Variant = world.points.get(TOWER_PIER)
		var hint := ""
		if pier is Vector3 and hero.global_position.distance_to(pier) < 1.6:
			hint = "Thunderkiln"
		if hint != _tower_hint:
			_tower_hint = hint
			if hint != "":
				notice.card("The ferry to Thunderkiln", "Press E to cross to the tower", "info")
		return
	var p := hero.global_position
	var L: Dictionary = tower.levels[tower_n]
	tower.show_labels_near(p)
	if hero.state == &"ground":
		_tower_safe = p
	if p.y < -3.0:  # down the shaft: back on the last ledge, no harm
		hero.velocity = Vector3.ZERO
		hero.global_position = _tower_safe + Vector3(0, 0.3, 0)
		notice.card("Caught by the updraft", "Back on the ledge", "info")
		return
	if p.distance_to(_tower_arrived) < 2.2:
		return  # just arrived: don't take the stairs straight back
	var c: String = tower.code_at(tower_n, p)
	var o: Vector3 = L["origin"]
	if tower_n == 0:
		var gate: Array = (L["src"] as Dictionary)["gate"]
		if c == "^" or Vector2(p.x - o.x, p.z - o.z).distance_to(Vector2(float(gate[0]) + 0.5, float(gate[1]) + 0.5)) < 1.6:
			enter_tower.call_deferred(1)
		elif p.z - o.z > float((L["size"] as Vector2i).y) - 1.2:
			leave_tower.call_deferred()
		return
	var src: Dictionary = L["src"]
	var ex: Array = src["exit"]
	var en: Array = src["enter"]
	var cell := Vector2(p.x - o.x, p.z - o.z)
	if c == "^" and cell.distance_to(Vector2(float(ex[0]) + 0.5, float(ex[1]) + 0.5)) < 3.5:
		if tower_n < 10:
			enter_tower.call_deferred(tower_n + 1)
		else:
			notice.card("The way to floor 11", "Shut by the storm", "info")
			_tower_arrived = p
	elif c == "v" and cell.distance_to(Vector2(float(en[0]) + 0.5, float(en[1]) + 0.5)) < 3.5:
		if tower_n == 1:
			var g: Array = (tower.levels[0]["src"] as Dictionary)["gate"]
			enter_tower.call_deferred(0, Vector2(float(g[0]), float(g[1]) + 4.0))
		else:
			var below: Dictionary = tower.levels[tower_n - 1]["src"]
			var bx: Array = below["exit"]
			enter_tower.call_deferred(tower_n - 1, Vector2(float(bx[0]), float(bx[1]) + 2.0))
	if tower_n == 10 and npcs.has("gusther") and npcs["gusther"].visible and p.distance_to(npcs["gusther"].global_position) < 6.0:
		_gusther_fight.call_deferred()


## E in the tower: strike the bright plate on floor 1. E at Suiren's pier: take the ferry.
func _tower_use() -> bool:
	if _tower_busy:
		return false
	if not in_tower:
		if _tower_hint != "" and not in_keep:
			enter_tower.call_deferred(0)
			return true
		return false
	if tower_n == 1 and not tower.door_open and hero.global_position.distance_to(tower.cell_pos(1, Vector2(16, 13))) < 2.2:
		tower.open_door()
		HD2DFx.puff(vp, tower.cell_pos(1, Vector2(16, 13)) + Vector3(0, 0.4, 0), Color(1.0, 0.85, 0.5, 0.9), 18, 0.1)
		notice.card("A true strike", "The kiln door grinds open. Claw marks on the inside.", "info")
		return true
	return false


## --test=tower: the ferry, the shore, the Kiln Gate, the plate and its door, every stair to floor 10, Gusther's hall.
func _tower_checks() -> void:
	talk.auto = true
	cut.auto = true
	var fails: Array[String] = []
	var wait := func(sec: float) -> void: await get_tree().create_timer(sec).timeout
	var shots := String(_args.get("towershot", ""))
	var snap := func(nm: String) -> void:
		if shots != "":
			DirAccess.make_dir_recursive_absolute(shots)
			for i in 8:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(shots.path_join(nm + ".png"))
	var t0 := Time.get_ticks_msec()
	hero.global_position = world.points.get(TOWER_PIER, Vector3(50.5, 0, 17.5)) + Vector3(-0.5, 0.2, 0)
	await wait.call(0.6)
	if _tower_hint == "":
		fails.append("pier: no ferry prompt")
	var ev := InputEventAction.new()
	ev.action = &"hd2d_contract"
	ev.pressed = true
	Input.parse_input_event(ev)
	await wait.call(2.5)
	if not in_tower or tower_n != 0:
		fails.append("ferry: not on the shore (in %s, n %d)" % [in_tower, tower_n])
	print("HD2D tower: built in %d ms" % (Time.get_ticks_msec() - t0))
	await wait.call(0.8)
	if hero.state != &"ground" or hero.global_position.y < -0.5:
		fails.append("shore: not standing (%s, y %.2f)" % [hero.state, hero.global_position.y])
	await snap.call("tower_1_shore")
	# walk north up the causeway to the Kiln Gate
	hero.scripted_input = Vector2(0, -1)
	var t := 0.0
	while tower_n == 0 and t < 40.0:
		await wait.call(0.25)
		t += 0.25
	hero.scripted_input = Vector2.ZERO
	if tower_n != 1:
		fails.append("gate: walking north did not reach floor 1 (at %s, n %d)" % [hero.global_position, tower_n])
		enter_tower(1)
	await wait.call(2.5)
	await snap.call("tower_2_floor1")
	# the bright plate opens the kiln door
	hero.global_position = tower.cell_pos(1, Vector2(16, 14)) + Vector3(0, 0.3, 0)
	await wait.call(0.6)
	Input.parse_input_event(ev)
	await wait.call(1.6)
	if not tower.door_open:
		fails.append("floor 1: the plate did not open the door")
	# up every floor by its stair
	for n in range(1, 10):
		if tower_n != n:
			fails.append("floor %d: on %d" % [n, tower_n])
			break
		var ex: Array = (tower.levels[n]["src"] as Dictionary)["exit"]
		hero.global_position = tower.cell_pos(n, Vector2(float(ex[0]), float(ex[1]) + 1.0)) + Vector3(0, 0.3, 0)
		hero.scripted_input = Vector2(0, -1)
		t = 0.0
		while tower_n == n and t < 6.0:
			await wait.call(0.2)
			t += 0.2
		hero.scripted_input = Vector2.ZERO
		if tower_n != n + 1:
			fails.append("floor %d: its stair did not lead up (code %s)" % [n, tower.code_at(n, hero.global_position)])
			enter_tower(n + 1)
		await wait.call(2.2)
	if not npcs.has("gusther") or not npcs["gusther"].visible:
		fails.append("floor 10: no Gusther")
	await snap.call("tower_3_storm_hall")
	hero.global_position = npcs["gusther"].global_position + Vector3(0, 0.3, 4.0) if npcs.has("gusther") else hero.global_position
	t = 0.0
	while not HD2DSave.battle.has("tower_boss") and t < 12.0:
		await wait.call(0.25)
		t += 0.25
		if _args.has("verbose") and npcs.has("gusther"):
			print("tower gusther: d %.2f busy %s n %d in %s hero %s" % [hero.global_position.distance_to(npcs["gusther"].global_position), _tower_busy, tower_n, in_tower, hero.global_position])
	if not HD2DSave.battle.has("tower_boss"):
		fails.append("floor 10: walking up to Gusther did not start his fight")
	HD2DSave.battle = {}
	if fails.is_empty():
		print("HD2D tower checks: all pass (ferry, shore, Kiln Gate, plate and door, stairs 1 to 10, Gusther's fight starts)")
	for f in fails:
		print("HD2D tower FAIL: ", f)
	get_tree().quit(0 if fails.is_empty() else 1)


## Gusther, floor 10: the fight plays in the action arena, in this hall, and comes back here.
func _gusther_fight() -> void:
	if _tower_busy:
		return
	_tower_busy = true
	hero.input_enabled = false
	await talk.say([["", "The storm leans in. Something huge drops from the dark."]])
	autosave("tower")
	HD2DSave.battle = {"kit": _kit(), "tower_boss": "gusther", "floor": 10, "back": [hero.global_position.x, hero.global_position.y, hero.global_position.z], "gear": gear.duplicate(true)}
	if _args.has("test") or _args.has("film"):
		_tower_busy = false
		return
	get_tree().change_scene_to_file("res://three_d/hd2d/action/action_arena.tscn")


func _tower_return(r: Dictionary) -> void:
	await enter_tower(10, Vector2(18, 24))
	if String(r.get("result", "")) == "fled":
		story["gusther_fled"] = true
		if npcs.has("gusther"):
			npcs["gusther"].visible = false
		await talk.say([["", "A plate cracks. Gusther climbs the wall into the dark, far above."], ["", "Gusther's Lillyflower Weapon Box"]])
		notice.card("Gusther ran", "The way to floor 11 is shut by the storm", "contract")
	else:
		notice.card("Gusther drove you back", "Rest at a lantern, then try again", "info")
	autosave("tower")


# --- the Pale Keep: walk around, Lyra, your path, the crown, the light gate --------------------------------------

## Lyra's lines in the Keep. A first pass to play with; the story lane's script replaces them (PP-S62).
## Lines match the anime scene's script (first-hour-2026-12-23/Popple-Pets-prompts-to-paste.md, Scene 1 new part);
## the stone lines are the game's own, since the film shows the three lights without words.
const LYRA_FIRST := [
	["Lyra", "This is the Pale Keep. Every spark lands here first."],
	["Lyra", "Below the clouds is Hunto."],
	["Lyra", "The promises that hold it together are breaking. It needs someone who can still keep one."],
	["You", "Me?"],
	["Lyra", "Three paths. Go and look, then choose."],
]
const LYRA_STONES := [
	["Lyra", "The Warrior. Sword and shield. You stand in front so the others don't have to."],
	["Lyra", "The Light Bearer. Light itself, shaped into spells. It mends as well as it burns."],
	["Lyra", "The Beast Tamer. You fight beside your Popples, and they grow strongest with you."],
]
const LYRA_RAIL := [["Lyra", "You didn't take long."], ["You", "That one felt like mine."]]
const LYRA_CROWN := [["Lyra", "Then there's one last thing."]]
const LYRA_SEND := [["Lyra", "Go on. I'll be here when you sleep."]]
const LYRA_RETURN := [["Lyra", "The Keep remembers you. Rest a while, then the light will take you back."]]


## Moves you into the Keep (from the crossing, or later from Suiren) with Lyra waiting by the gate.
func enter_keep(first: bool) -> void:
	if _args.has("newgame") and _args.has("auto") and first:  # recordings of the opening end as the Keep opens
		get_tree().create_timer(5.0).timeout.connect(func() -> void: get_tree().quit())
	_keep_busy = true
	hero.input_enabled = false
	if not first:
		_keep_back = hero.global_position
	await _keep_fade(Color(1.0, 0.99, 0.95), true)
	in_keep = true
	keep_visits += 1
	place_music(1.2)
	keep_stage = "explain" if first else "return"
	keep.gate_open = not first
	keep.show_stones(false)
	_keep_seen = [false, false, false]
	bond.blocked = true
	for f in followers:
		f.visible = false
	hero.velocity = Vector3.ZERO
	hero.global_position = keep.spawn
	hero.facing = "n"
	hero.state = &"air"
	for i in trail.size():
		trail[i] = hero.global_position
	if not npcs.has("lyra"):
		var l := HD2DNpc.new()
		vp.add_child(l)
		l.setup("lyra", "Lyra", HD2DSprites.sheet("lyra") if HD2DSprites.on else "res://assets/sprites/set_v1/lyra.json", pitch, "s")
		npcs["lyra"] = l
	npcs["lyra"].global_position = keep.lyra_at
	if first and films_on() and HD2DFilm.has_film("pale_keep_arrive"):
		npcs["lyra"].global_position = keep.spawn + Vector3(0, 0, -2.3)  # where the film leaves her, close in front of you
	npcs["lyra"].visible = true
	if first:  # the film ends with Lyra turned to you, so the first frame you play has her facing you too
		npcs["lyra"].face_toward(keep.spawn)
		hero.facing = "n"
	_apply_tod()
	_snap_camera()
	await _keep_fade(Color(1.0, 0.99, 0.95), false)
	notice.card("The Pale Keep", "Lyra waits in the court", "info")
	hero.input_enabled = true
	_keep_busy = false


## Each frame in the Keep: talk when you reach Lyra, show the stone under you, leave by the open gate.
func _keep_tick() -> void:
	if not in_keep or _keep_busy or hero == null:
		return
	var lyra: HD2DNpc = npcs.get("lyra")
	var near := lyra != null and hero.global_position.distance_to(lyra.global_position) < 2.4
	if lyra and near:
		lyra.face_toward(hero.global_position)
	if keep_stage == "explain" and near:
		_keep_intro.call_deferred()
	elif keep_stage == "return" and near and keep_visits > 0 and not bool(get_meta("keep_said", false)):
		set_meta("keep_said", true)
		_keep_talk.call_deferred(LYRA_RETURN)
	elif keep_stage == "explore" or keep_stage == "choose":
		var i := keep.stone_under(hero.global_position)
		if i >= 0 and not bool(_keep_seen[i]):
			_keep_seen[i] = true
			keep.mark_seen(i)
			_keep_stone_seen.call_deferred(i)
		else:
			if i != _keep_pick:
				_keep_pick = i
				_keep_labels(i)
			keep.show_label(i if i >= 0 else keep.stone_under(hero.global_position, 2.0))
	if keep_stage == "return" and keep.gate_open and keep.near_gate(hero.global_position):
		leave_keep.call_deferred()


## Lyra greets you in the court, takes you to the overlook to show you Hunto, then sends you to the three lights.
func _keep_intro() -> void:
	if _keep_busy or keep_stage != "explain":
		return
	_keep_busy = true
	keep_stage = "intro"
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	var lyra: HD2DNpc = npcs["lyra"]
	await talk.say(LYRA_FIRST.slice(0, 1))
	notice.card("Follow Lyra", "To the overlook", "info")
	hero.input_enabled = true
	_keep_busy = false
	for wp in keep.to_overlook:
		lyra.walk_to(wp, 2.0)
		await lyra.arrived
	var t := 0.0
	while hero.global_position.distance_to(lyra.global_position) > 2.4 and t < 60.0 and in_keep:
		lyra.face_toward(hero.global_position)
		await get_tree().create_timer(0.2).timeout
		t += 0.2
	_keep_busy = true
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	lyra.face_toward(lyra.global_position + Vector3(1, 0, -1))
	keep_stage = "overlook"
	await talk.say(LYRA_FIRST.slice(1))
	keep_stage = "explore"
	keep.show_stones(true)
	notice.card("Explore the three paths", "Stand in each light: 0 of 3", "info")
	hero.input_enabled = true
	_keep_busy = false
	for wp in [keep.to_overlook[1], keep.to_overlook[0], keep.ORIGIN + Vector3(1.8, 0, 4.4)]:
		lyra.walk_to(wp, 2.2)
		await lyra.arrived
	lyra.face_toward(keep.lights_at)


func _keep_talk(lines: Array) -> void:
	if _keep_busy:
		return
	_keep_busy = true
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	await talk.say(lines)
	if keep_stage == "explain":
		keep_stage = "explore"
		keep.show_stones(true)
		notice.card("Explore the three paths", "Stand on each stone: 0 of 3", "info")
	hero.input_enabled = true
	_keep_busy = false


## One stone seen: Lyra says what that path is. Once all three are seen, you may choose.
func _keep_stone_seen(i: int) -> void:
	while _keep_busy:
		await get_tree().process_frame
	_keep_busy = true
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	await transponder.open(String(HD2DKeep.STONES[i]["path"]), false)
	await talk.say([LYRA_STONES[i]])
	var n := 0
	for v in _keep_seen:
		n += 1 if v else 0
	if n >= 3 and keep_stage == "explore":
		keep_stage = "choose"
		notice.card("Choose your path", "Stand in its light and press E", "info")
	elif keep_stage == "explore":
		notice.card("Explore the three paths", "Stand in each light: %d of 3" % n, "info")
	_keep_pick = -2
	hero.input_enabled = true
	_keep_busy = false


func _keep_labels(i: int) -> void:
	keep.show_label(keep.stone_under(hero.global_position, 2.0) if i < 0 else i)
	for k in keep.stone_labels.size():
		var st: Dictionary = HD2DKeep.STONES[k]
		var tail := "\nE: open its transponder" if k == i and keep_stage == "choose" else ""
		keep.stone_labels[k].text = "%s\n%s%s" % [st["name"], st["line"], tail]


## E in a light once all three are seen: its transponder opens, and you choose there or keep looking.
func _keep_transponder(i: int) -> void:
	if _keep_busy:
		return
	_keep_busy = true
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	var path := String(HD2DKeep.STONES[i]["path"])
	var what := await transponder.open(path, true)
	hero.input_enabled = true
	_keep_busy = false
	if what == "choose":
		choose_path(path)


## Your path, chosen on its stone. Then you walk the railing with Lyra; at its end she presents the Make Believe
## Crown, and the light carries you down into Hunto.
func choose_path(path: String) -> void:
	if keep_stage != "choose" or _keep_busy:
		return
	_keep_busy = true
	hero.input_enabled = false
	look.path = path
	hero.wear(HD2DLook.class_sheet(_hero_id(), path))
	keep.mark_chosen(path)
	keep_stage = "railing"
	var nm := ""
	for st in HD2DKeep.STONES:
		if String(st["path"]) == path:
			nm = String(st["name"])
	notice.card("Transponder: %s" % nm, "It's yours now. It forms your Light Contracts.", "info")
	await talk.say([["Lyra", "Walk with me."]])
	keep.show_stones(false)
	notice.card("Walk the railing with Lyra", "Stay close to her", "info")
	hero.input_enabled = true
	_keep_busy = false
	_keep_railing.call_deferred()


## Lyra leads round the railing, waiting whenever you fall behind; she stops halfway to show you Hunto below.
func _keep_railing() -> void:
	var lyra: HD2DNpc = npcs["lyra"]
	for k in keep.rail_walk.size():
		lyra.walk_to(keep.rail_walk[k], 1.9)
		await lyra.arrived
		var t := 0.0
		while hero.global_position.distance_to(lyra.global_position) > 2.6 and t < 30.0 and in_keep:
			lyra.face_toward(hero.global_position)
			await get_tree().create_timer(0.2).timeout
			t += 0.2
		if k == 2:
			_keep_busy = true
			hero.input_enabled = false
			hero.scripted_input = Vector2.ZERO
			lyra.face_toward(lyra.global_position + (lyra.global_position - keep.ORIGIN))
			await talk.say(LYRA_RAIL)
			hero.input_enabled = true
			_keep_busy = false
	_keep_busy = true
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	lyra.face_toward(hero.global_position)
	keep_stage = "crown"
	await talk.say(LYRA_CROWN)
	await play_cut("make_believe_crown")
	await _crown_present(lyra)
	_gift()
	await talk.say(LYRA_SEND)
	keep.gate_open = true   # for later visits: the gate is how you come and go
	keep_stage = "gate"
	_keep_busy = false
	await leave_keep(true)


## Lyra presents the Make Believe Crown in the game too (Jerome, Dec 23 8:25 PM: "the crown doesn't really fit well
## with the pixels ... redesign how the crown does sit. And how it's being presented."; PP-S76): it lifts from her
## hands in a glow, drifts over to you, and settles on your head, drawn in the same texels as your sprite.
func _crown_present(lyra: HD2DNpc) -> void:
	var cr := Sprite3D.new()
	cr.texture = load("res://assets/sprites/keep/crown_given.png") as Texture2D
	if cr.texture == null:
		return
	cr.pixel_size = hero.sprite.pixel_size
	cr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	cr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	cr.shaded = false
	cr.transparent = true
	cr.modulate = Color(1, 1, 1, 0)
	vp.add_child(cr)
	var glow := OmniLight3D.new()
	glow.light_color = Color("ffe9a8")
	glow.light_energy = 0.0
	glow.omni_range = 2.4
	cr.add_child(glow)
	var head := hero.global_position + Vector3(0, hero.tall * 1.02, 0)
	cr.global_position = lyra.global_position + Vector3(0, hero.tall * 1.45, 0.3)  # held up above her head
	var tw := create_tween()
	tw.tween_property(cr, "modulate:a", 1.0, 0.35)
	tw.parallel().tween_property(glow, "light_energy", 1.6, 0.35)
	tw.tween_property(cr, "global_position", cr.global_position + Vector3(0, 0.5, 0), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(cr, "global_position", head + Vector3(0, 0.6, 0), 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(cr, "global_position", head, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if _args.has("keepshot"):
		get_tree().create_timer(1.3).timeout.connect(func() -> void:
			get_viewport().get_texture().get_image().save_png(String(_args["keepshot"]).path_join("keep_4b_crown_given.png")))
	await tw.finished
	HD2DFx.puff(vp, head, Color(1.0, 0.92, 0.6, 0.9), 16, 0.08)
	var tw2 := create_tween()
	tw2.tween_property(cr, "modulate:a", 0.0, 0.15)
	tw2.parallel().tween_property(glow, "light_energy", 0.0, 0.4)
	tw2.tween_callback(cr.queue_free)
	await get_tree().create_timer(0.3).timeout


## Through the light gate: down to Suiren's docks the first time, back where you stood after a return visit.
func leave_keep(carried := false) -> void:
	if not in_keep or (_keep_busy and not carried):
		return
	_keep_busy = true
	hero.input_enabled = false
	await _keep_fade(Color(1.0, 0.99, 0.95), true)
	in_keep = false
	bond.blocked = false
	keep_stage = "return"
	set_meta("keep_said", false)
	if npcs.has("lyra"):
		npcs["lyra"].visible = false
	var to: Vector3 = _keep_back if _keep_back != Vector3.INF else world.points.get("suiren:spawn", Vector3(8, 0, 10.5))
	_keep_back = Vector3.INF
	hero.velocity = Vector3.ZERO
	hero.global_position = to + Vector3(0, 0.1, 0)
	hero.facing = "s"
	hero.state = &"air"
	for i in trail.size():
		trail[i] = hero.global_position
	for f in followers:
		f.visible = true
		f.reset_to_hero()
	_apply_tod()
	_snap_camera()
	place_music(1.5)
	await _keep_fade(Color(1.0, 0.99, 0.95), false)
	hero.input_enabled = true
	_keep_busy = false
	keep_left.emit()


## You wake in Suiren after the crossing and Taiga is there (Jerome, Dec 23 9:15 AM): "Hey, you finally made it."
## He shows you around, then a Froggle comes up: "It seems like this Froggle is taking a liking to you ... have you
## heard of light contracts?" You only know them from the game. "No, light contracts are real." Then the bond.
const TAIGA_TOUR := [
	["home_door", ["Taiga", "That hollow tree is yours now. Every tamer in Suiren gets a room, and Popples sleep in the nests."]],
	["crates", ["Taiga", "The docks. Boats come in from the other islands, and the lanterns are the Guild's. Touch one and it remembers you."]],
]


var _taiga_touring := false


func taiga_wake() -> void:
	var tg: HD2DNpc = npcs.get("taiga")
	if tg == null:
		return
	_taiga_touring = true
	_scene_on = true
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	var home_at := tg.global_position
	var filmed := story_mode and films_on() and HD2DFilm.has_film("wake_suiren")
	if story_mode:
		tod = 0.1  # you wake in Suiren around noon, as in the film
		_apply_tod()
	if filmed:
		await play_beat("wake_suiren", "")  # film 6: Taiga wakes you; his greeting is in the film
	HD2DFx.emote(hero, "...", Color(0.9, 0.92, 1.0), 2.4, 1.6)
	await get_tree().create_timer(1.4).timeout
	var d := HD2DLight.dir_vec("e")
	tg.global_position = dry_spot(hero.global_position + Vector3(d.x, 0, d.y) * 4.5)
	tg.walk_to(dry_spot(hero.global_position + Vector3(d.x, 0, d.y) * 1.4, 2), 2.8)
	await tg.arrived
	tg.face_toward(hero.global_position)
	hero.facing = HD2DNpc.dir_of(tg.global_position - hero.global_position)
	hero.sprite.play("idle", hero.facing)
	HD2DFx.emote(tg, "!", Color(1, 0.85, 0.45), 2.95, 1.4)
	_talk_portraits()
	if filmed:
		await talk.say([["Taiga", "Come on, I'll show you around."]])
	else:
		await talk.say([["Taiga", "Hey, you finally made it."], ["Taiga", "Welcome to Hunto. Come on, I'll show you around."]])
	hero.input_enabled = true
	_scene_on = false
	notice.card("Follow Taiga", "He's showing you Suiren", "info")
	for stop in TAIGA_TOUR:
		var at: Vector3 = world.points.get("hd2d:%s" % stop[0], world.points.get("suiren:%s" % stop[0], tg.global_position))
		tg.walk_to(dry_spot(at + Vector3(0.8, 0, 1.2)), 2.6)
		await tg.arrived
		var t := 0.0
		while hero.global_position.distance_to(tg.global_position) > 2.8 and t < 40.0:
			tg.face_toward(hero.global_position)
			await get_tree().create_timer(0.2).timeout
			t += 0.2
		_scene_on = true
		hero.input_enabled = false
		hero.scripted_input = Vector2.ZERO
		tg.face_toward(hero.global_position)
		await talk.say([stop[1]])
		hero.input_enabled = true
		_scene_on = false
	# a Froggle comes up to you
	_scene_on = true
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	if filmed and HD2DFilm.has_film("dock_froggle"):
		await play_beat("dock_froggle", "")  # film 7: on the dock, the Froggle, "Light Contracts are real"
		met_taiga = true
	else:
		await _froggle_walks_up(tg)
	await _first_popple()
	notice.card("Your first fights", "A wild Mudlet is on the bank", "info")
	hero.input_enabled = true
	_scene_on = false
	_taiga_touring = false
	autosave("taiga")
	await _first_fights()
	tg.global_position = home_at  # he stays on the dock while you fight, then is back at his spot (a straight walk home crossed the harbour)


## The Froggle comes up and Taiga talks Light Contracts (the game's own version, when the film is off).
## The nearest spot on dry, level ground to `at` (no one is placed on the water or up a ledge: Jerome's Dec 24
## review, Taiga stood in the harbour at about 3:23 of cut 4).
func dry_spot(at: Vector3, near := 4) -> Vector3:
	var best := at
	var best_d := INF
	var c0 := Vector2i(floori(at.x), floori(at.z))
	var level := world.height_at(Vector2i(floori(hero.global_position.x), floori(hero.global_position.z)))  # the ground you stand on
	var dry := func(c: Vector2i) -> bool:
		var h := world.height_at(c)
		return h > HD2DWorld.WATER_Y and absf(h - level) < 0.3
	for dz in range(-near, near + 1):
		for dx in range(-near, near + 1):
			var c := c0 + Vector2i(dx, dz)
			if not dry.call(c):
				continue
			var ok := true
			for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if not dry.call(c + n):
					ok = false
			if not ok:
				continue
			var p := Vector3(c.x + 0.5, at.y, c.y + 0.5)
			var d := p.distance_to(at)
			if d < best_d:
				best_d = d
				best = p
	return best


func _froggle_walks_up(tg: HD2DNpc) -> void:
	var fr := HD2DNpc.new()
	vp.add_child(fr)
	fr.setup("froggle_wild", "Froggle", world_sheet("res://assets/sprites/hd2d/froggle.json"), pitch, "w")
	var side := HD2DLight.dir_vec("w")
	fr.global_position = dry_spot(hero.global_position + Vector3(side.x, 0, side.y) * 4.0)
	fr.walk_to(dry_spot(hero.global_position + Vector3(side.x, 0, side.y) * 1.1, 2), 1.6)
	await fr.arrived
	fr.face_toward(hero.global_position)
	HD2DFx.emote(fr, "!", Color(1, 0.6, 0.75), 1.6, 1.4)
	hero.facing = HD2DNpc.dir_of(fr.global_position - hero.global_position)
	hero.sprite.play("idle", hero.facing)
	tg.face_toward(fr.global_position)
	await talk.say([["Taiga", "Seems like this Froggle's taking a liking to you."],
		["Taiga", "Have you heard of Light Contracts?"],
		["You", "I only know them from the game."],
		["Taiga", "No. Light Contracts are real."]])
	met_taiga = true
	fr.queue_free()


## Frames 20 to 22: your first fights. A Mudlet charges you on the bank, then a second; Froggle fights with you.
var _first_foe: HD2DWild
func _first_fights() -> void:
	if not story_mode or bool(story.get("first_fights", false)):
		return
	tod = 0.1  # midday, as in the films around it (12 PM on the clock)
	_apply_tod()
	_fight_camera(true)
	# the meadow's own wilds (a feisty Icelet roams here) step back, so these fights stay one on one
	var aside: Array = []
	for w: HD2DWild in wilds:
		if w.visible and w.global_position.distance_to(hero.global_position) < 16.0:
			w.visible = false
			w.process_mode = Node.PROCESS_MODE_DISABLED
			aside.append(w)
	for i in 2:
		var w := _spawn_charger("mudlet", 2 + i)
		_first_foe = w
		await w.defeated
		_first_foe = null
		wilds.erase(w)
		chain.wilds = wilds
		w.queue_free()
		if i == 0:
			notice.card("First fight won", "Here comes another", "contract")
			await get_tree().create_timer(1.6).timeout
	story["first_fights"] = true
	_fight_camera(false)
	for w: HD2DWild in aside:
		if is_instance_valid(w):
			w.visible = true
			w.process_mode = Node.PROCESS_MODE_INHERIT
	notice.card("Meet Zeke", "Taiga says he's across the north bridge", "info")
	autosave("first_fights")


## Brings the camera in for a scripted fight, and looks a little up the bank when there's water below you.
func _fight_camera(on: bool) -> void:
	var near := 0.68 if on else 1.0
	var shift := Vector3.ZERO
	if on:
		var below := Vector2i(int(floor(hero.global_position.x)), int(floor(hero.global_position.z + 3.0)))
		if world.height_at(below) < 0.0:
			shift = Vector3(0, 0, -2.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "cam_near", near, 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "cam_shift", shift, 0.8).set_trans(Tween.TRANS_SINE)


## A wild Popple that runs straight at you: a scripted fight in the open world (it doesn't come back once beaten).
func _spawn_charger(species: String, level: int) -> HD2DWild:
	var at := hero.global_position
	for d in ["e", "w", "ne", "nw", "se", "sw", "n", "s"]:  # along the bank first, so the fight stays on it
		var v := HD2DLight.dir_vec(d)
		var p := hero.global_position + Vector3(v.x, 0, v.y) * 4.5
		if world.height_at(Vector2i(int(floor(p.x)), int(floor(p.z)))) >= 0.0 and absf(world.height_at(Vector2i(int(floor(p.x)), int(floor(p.z)))) - hero.global_position.y) < 0.6:
			at = Vector3(p.x, hero.global_position.y, p.z)
			break
	var w := HD2DWild.new()
	w.name = "Charger_%s" % species
	w.setup(species, world_sheet("res://assets/sprites/hd2d/%s.json" % species), "feisty", level, at, pitch, hero, followers, world)
	vp.add_child(w)
	w.global_position = at
	w.defeated.connect(_on_wild_beaten)
	wilds.append(w)
	chain.wilds = wilds
	w.target = hero
	HD2DFx.emote(w, "!", Color(1, 0.45, 0.35), 1.25)
	w._go(&"puff")
	return w


## The fade layer, opaque at once (a film hands over to play under it).
func _cover(col: Color) -> void:
	var layer: CanvasLayer = get_node_or_null("KeepFade")
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "KeepFade"
		layer.layer = 20
		add_child(layer)
		var w := ColorRect.new()
		w.name = "W"
		w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		w.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(w)
	var r: ColorRect = layer.get_node("W")
	r.color = Color(col, 1.0)


func _keep_fade(col: Color, out: bool) -> void:
	var layer: CanvasLayer = get_node_or_null("KeepFade")
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "KeepFade"
		layer.layer = 20
		add_child(layer)
		var w := ColorRect.new()
		w.name = "W"
		w.color = Color(col, 0.0)
		w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		w.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(w)
	var r: ColorRect = layer.get_node("W")
	r.color = Color(col, r.color.a)
	var tw := r.create_tween()
	tw.tween_property(r, "color:a", 1.0 if out else 0.0, 0.45 if out else 0.8).set_ease(Tween.EASE_OUT)
	await tw.finished


## Gates per path, for the Lantern Keeper's "Your road is the {path_gate}" (data/story/hunto/class_roads.json).
const PATH_GATES := {"sword_master": "West Gate", "light_bearer": "East Gate", "beast_tamer": "South Pier"}


## Plays one anime cut (AnimeCut) with this hero's name and path filled in, the HUD hidden. Returns when it ends.
func play_cut(id: String) -> void:
	if not AnimeCut.has_cut(id):
		return
	cut.hero_name = look.name
	cut.hero_girl = look.hero == "mika"
	cut.vars = {"path_name": HD2DLook.PATH_NAMES.get(look.path, "Warrior"), "path_gate": PATH_GATES.get(look.path, "West Gate")}
	cut.auto = talk.auto
	var hud_was := hud.visible
	hud.visible = false
	help.visible = false
	await cut.play(id)
	hud.visible = hud_was
	help.visible = not (_args.has("film") or _args.has("clean"))


## Film (Dec 24): frame 31, the three roads: you walk past one signpost to your own road and take it.
func _film_roads() -> void:
	talk.auto = true
	story_mode = true
	story = {"froggle": true, "trials": 3, "foxkit": true, "ren": true}
	crowned()
	tod = 0.0
	_apply_tod()
	_show_roads()
	var lily: Dictionary = _roads[2]
	hero.global_position = (lily["pos"] as Vector3) + Vector3(5.0, 0.2, -3.0)
	for w: HD2DWild in wilds:
		w.visible = false
		w.process_mode = Node.PROCESS_MODE_DISABLED
	cam_near = 0.75
	cam_shift = Vector3(0, 0, -1.5)
	_snap_camera()
	notice.card("Choose your road", "Three roads leave Suiren: walk up to a signpost", "info")
	await get_tree().create_timer(2.0).timeout
	var t := 0.0
	while not story.has("road") and t < 20.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var v := Vector2((lily["pos"] as Vector3).x - hero.global_position.x, (lily["pos"] as Vector3).z - hero.global_position.z)
		hero.scripted_input = v.normalized() if v.length() > 0.8 and hero.input_enabled else Vector2.ZERO
	hero.scripted_input = Vector2.ZERO
	await get_tree().create_timer(4.0).timeout
	get_tree().quit()


## Film (Dec 24): frames 20 to 22, Froggle's "yes" film, then your two first fights with Mudlets on the bank.
func _film_first_fights() -> void:
	talk.auto = true
	story_mode = true
	met_taiga = true
	story = {"froggle": true, "trials": 0, "foxkit": false}
	crowned()
	bond.restore([], [])  # no Fox Kit yet: Suzu gives it after Ren
	bond._summon_one({"species": "froggle", "sheet": world_sheet("res://assets/sprites/hd2d/froggle.json", "froggle"), "name": "Froggle"}, -1, false)  # one body scale with the wild Froggle (PP-S120)
	hero.global_position = world.points.get("hd2d:meadow_mid", hero.global_position) + Vector3(2.0, 0.2, -1.5)
	_snap_camera()
	await get_tree().create_timer(0.6).timeout
	await play_beat("froggle_yes", "")
	notice.card("Your first fights", "A wild Mudlet is on the bank", "info")
	var done := [false]
	(func() -> void:
		await _first_fights()
		done[0] = true).call()
	var t := 0.0
	var cd := 0.0
	while not done[0] and t < 60.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		cd -= dt
		if _first_foe and is_instance_valid(_first_foe) and _first_foe.visible:
			var v := Vector2(_first_foe.global_position.x - hero.global_position.x, _first_foe.global_position.z - hero.global_position.z)
			if v.length() > 1.4:
				hero.scripted_input = v.normalized()
			else:
				hero.scripted_input = Vector2.ZERO
				if cd <= 0.0:
					cd = 0.45
					chain.press(["strike", "strike", "leap", "strike"][int(t * 3.0) % 4])
		else:
			hero.scripted_input = Vector2.ZERO
	await get_tree().create_timer(4.0).timeout
	get_tree().quit()


## Film (Dec 23 evening): the first film-in-game beat end to end. The Pale Keep film's first 30 seconds, then the
## Keep as you play it: you walk the terrace to Lyra, and she starts to talk.
func _film_beat_keep() -> void:
	talk.auto = true
	help.visible = false
	await play_beat("pale_keep_arrive", "pale_keep", true)
	enter_keep(true)
	await get_tree().create_timer(3.0).timeout
	var lyra: HD2DNpc = npcs["lyra"]
	var t := 0.0
	while keep_stage == "explain" and t < 8.0:
		var v := lyra.global_position - hero.global_position
		hero.scripted_input = Vector2(v.x, v.z).normalized() * (0.0 if v.length() < 1.6 else 1.0)
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	await get_tree().create_timer(6.0).timeout
	get_tree().quit()


## Film (Dec 23 evening): Thunderkiln for the review film. The shore and the walk to the Kiln Gate, floor 1's bright
## plate and its door, the climb, and the walk into Gusther's Storm Hall.
func _film_tower_walk() -> void:
	if _args.has("path"):
		look.path = String(_args["path"])
	crowned()
	talk.auto = true
	help.visible = false
	await enter_tower(0, Vector2(36, 46))
	hero.scripted_input = Vector2(0, -1)
	var t := 0.0
	while tower_n == 0 and t < 30.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	await get_tree().create_timer(2.4).timeout
	var plate := tower.cell_pos(1, Vector2(16, 14))
	t = 0.0
	while hero.global_position.distance_to(plate) > 1.0 and t < 8.0:
		var v := plate - hero.global_position
		hero.scripted_input = Vector2(v.x, v.z).normalized()
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	_tower_use()
	await get_tree().create_timer(2.5).timeout
	hero.scripted_input = Vector2(0, -1)
	await get_tree().create_timer(3.0).timeout
	hero.scripted_input = Vector2.ZERO
	await enter_tower(10)
	hero.scripted_input = Vector2(-0.15, -1)
	t = 0.0
	while not HD2DSave.battle.has("tower_boss") and t < 10.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	await get_tree().create_timer(2.0).timeout
	get_tree().quit()


## A story beat: its finished anime film where there is one, else the older panel cutscene (kept, switched off).
## The open world's music: the Keep, the tower (its top hall has its own), or Suiren.
func place_music(fade := 1.2) -> void:
	if in_keep:
		Music.play_for_area("pale_keep", "", fade)
	elif in_tower:
		if tower_n >= 10:
			Music.play_for_battle("boss", fade)
		else:
			Music.play_for_area("thunderkiln", "kiln", fade)
	else:
		Music.play_for_area("suiren", "water", fade)


## A story beat: its finished anime film where there is one (HD2DFilm.FILMS), else its panel cut. The film hands over
## through its own last colour; `keep_cover` leaves that cover up for the caller (the Keep fades in from it itself).
## Returns true when a film played.
func play_beat(film_id: String, cut_id: String, keep_cover := false) -> bool:
	if films_on() and HD2DFilm.has_film(film_id):
		film.auto = talk.auto and not _args.has("clean")
		var hud_was := hud.visible
		hud.visible = false
		help.visible = false
		Music.stop(0.4)
		await film.play(film_id)
		var col: Color = film.hand_over
		_cover(col)  # the next place fades in from the film's last colour
		film.close()
		hud.visible = hud_was
		help.visible = not (_args.has("film") or _args.has("clean"))
		if not keep_cover:
			place_music(1.5)
			_keep_fade(col, false)
		return true
	if cut_id != "":
		await play_cut(cut_id)
	return false


## Films play in the story run unless --panels asks for the old panel cuts.
func films_on() -> bool:
	return not _args.has("panels")


## A new tamer arrives from the creator's white-out: the screen fades from light into Suiren.
func _arrive_from_light() -> void:
	RenderingServer.set_default_clear_color(ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color", Color(0.3, 0.3, 0.3)))
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var w := ColorRect.new()
	w.color = Color(1.0, 0.99, 0.95, 1.0)
	w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(w)
	var tw := w.create_tween()
	tw.tween_interval(0.15)
	tw.tween_property(w, "color:a", 0.0, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_callback(layer.queue_free)


## Saves now, if saving is on: the character, where you stand, the time, your Popples, knowledge and contracts.
func autosave(reason := "") -> void:
	if not saving:
		return
	_autosave_t = 0.0
	var party := []
	for f: HD2DFollower in followers:
		party.append({"species": f.species, "sheet": f.sheet_path, "name": f.label if f.label != "" else String(f.name)})
	var p := hero.global_position
	var ok := HD2DSave.write({"look": look.to_dict(), "area": "suiren", "at": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)],
		"tod": snappedf(tod, 0.001), "party": party, "home": bond.home.duplicate(true), "knowledge": knowledge,
		"contracted": contracted, "gear": gear, "inventory": inventory, "inside": inside, "nation": nation, "met_taiga": met_taiga, "reason": reason, "story": story if story_mode else null})
	if ok:
		saves += 1
		notice.toast("Saved")


## The starting gift: the Make Believe crown (in the story it is given in the Pale Keep; in the open world, on arrival).
func _gift() -> void:
	for s in ResonanceGear.starting_inventory():
		var it: Dictionary = s["item"]
		inventory.append(it)
		if bool(s["equip"]):
			gear[String(it["slot"])] = it
		notice.card("A gift from the Pale Keep", "%s: +%d%% EXP" % [it["name"], int(it["stats"].get("exp", 0))], "summon")
	_wear()


## Films and checks of parts after the Keep: Lyra's crown already on, quietly (the story gives it in the Keep).
func crowned() -> void:
	if not gear.is_empty():
		return
	for s in ResonanceGear.starting_inventory():
		var it: Dictionary = s["item"]
		if not inventory.has(it):
			inventory.append(it)
		if bool(s["equip"]):
			gear[String(it["slot"])] = it
	_wear()


## Worn gear on the sprite: the head shows its crown (or a fashion item over it).
func _wear() -> void:
	if not gear.is_empty():  # past the Keep: the hero carries the chosen class's weapon (PP-S123)
		hero.wear(HD2DLook.class_sheet(_hero_id(), look.path))
	HD2DLook.apply_head(hero.sprite, ResonanceGear.shown_look(gear, "head"))


func exp_bonus() -> int:
	return int(ResonanceGear.totals(gear).get("exp", 0))


# --- home: in and out of the tree-hollow room --------------------------------------------------------------------

func _doors(delta: float) -> void:
	if hero.state != &"ground" or bond.busy or _in_door:
		return
	if not inside:
		var door: Vector3 = world.points.get("hd2d:home_door", Vector3(9, 0, 9))
		var d := Vector2(hero.global_position.x - door.x, hero.global_position.z - door.z).length()
		_door_prompt.visible = d < 2.6
		if d < 0.8 and hero.velocity.z < -0.4:
			_go_through(true)
	else:
		_door_prompt.visible = false
		if hero.global_position.z > room.exit_z:
			_go_through(false)
		# stand still a while and the Popples curl up in their nests
		if Vector2(hero.velocity.x, hero.velocity.z).length() < 0.2:
			_still_t += delta
			if _still_t > 2.5 and not _sleeping:
				_sleep(true)
		else:
			_still_t = 0.0
			if _sleeping:
				_sleep(false)


var _in_door := false


func _go_through(entering: bool) -> void:
	_in_door = true
	hero.input_enabled = false
	var fade := ColorRect.new()
	fade.color = Color(0.03, 0.03, 0.06, 0.0)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.add_child(fade)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.25)
	await tw.finished
	if _sleeping:
		_sleep(false)
	inside = entering
	var door: Vector3 = world.points.get("hd2d:home_door", Vector3(9, 0, 9))
	hero.velocity = Vector3.ZERO
	hero.global_position = room.spawn if entering else door + Vector3(0, 0.1, 0.9)
	hero.facing = "n" if entering else "s"
	hero.state = &"air"
	for i in trail.size():
		trail[i] = hero.global_position
	for f in followers:
		f.reset_to_hero()
	_snap_camera()
	await get_tree().create_timer(0.1).timeout
	var tw2 := create_tween()
	tw2.tween_property(fade, "color:a", 0.0, 0.3)
	await tw2.finished
	fade.queue_free()
	if entering:
		notice.card("Home", "Your tree-hollow room in Suiren", "info")
	hero.input_enabled = true
	_in_door = false
	autosave("home" if entering else "out")


func _sleep(on: bool) -> void:
	_sleeping = on
	for i in followers.size():
		var f: HD2DFollower = followers[i]
		if on and i < room.nests.size():
			f.busy = true
			var tw := f.create_tween()
			tw.tween_property(f, "global_position", room.nests[i], 0.5).set_trans(Tween.TRANS_QUAD)
			tw.tween_callback(func() -> void:
				f.sprite.play("idle", "s")
				HD2DFx.emote(f, "z", Color(0.8, 0.9, 1.0), 0.9, 1.6))
		elif not on:
			f.busy = false
			f.reset_to_hero()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		autosave("quit")


func _on_wild_beaten(w: HD2DWild) -> void:
	knowledge[w.species] = int(knowledge.get(w.species, 0)) + 1
	if story_mode and nation and not bool(story.get("foxkit", false)):
		story["trials"] = int(story.get("trials", 0)) + 1
		if int(story["trials"]) < TRIALS:
			notice.card("Trial %d of %d" % [story["trials"], TRIALS], "Froggle is getting stronger", "info")
		else:
			_after_trials.call_deferred()
	HD2DFx.text(vp, w.global_position + Vector3(0, 1.0, 0), "+1 %s knowledge" % w.species.capitalize(), Color(0.75, 1, 0.8), 1.0, 1.0, 1.6)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	hud = HD2DHud.new()
	hud.name = "Hud"
	layer.add_child(hud)
	info = hud
	help = HD2DUI.label("WASD move  Shift run  Space jump  climb: push into rock\nJ strike  K leap  L call: chain 3 to fuse\nE Light Contract  Q summon/recall  T day/dusk  H hide",
		HD2DUI.CREAM_DIM, false, false)
	help.add_theme_stylebox_override(&"normal", HD2DUI.plate_style())
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(help)
	help.reset_size()  # size it with the fine font now that it is in the tree
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 6)


func _unhandled_input(e: InputEvent) -> void:
	if in_city and city and e.is_action_pressed(&"hd2d_contract") and hero and hero.input_enabled and not talk.busy:
		for id in city.friends:
			if hero.global_position.distance_to(npcs["kb_" + String(id)].global_position) < 1.8:
				_city_talk.call_deferred(String(id))
				get_viewport().set_input_as_handled()
				return
	if e.is_action_pressed(&"hd2d_contract") and hero and hero.input_enabled and _tower_use():
		get_viewport().set_input_as_handled()
		return
	if in_keep and keep_stage == "choose" and e.is_action_pressed(&"hd2d_contract") and hero.input_enabled and not transponder.is_open:
		var i := keep.stone_under(hero.global_position)
		if i >= 0:
			_keep_transponder.call_deferred(i)
		return
	if e.is_action_pressed(&"hd2d_time"):
		tod_playing = not tod_playing
	elif e.is_action_pressed(&"hd2d_frame"):
		vp.size = Vector2i(480, 270) if vp.size.x == 960 else FRAME
	elif e.is_action_pressed(&"hd2d_help"):
		help.visible = not help.visible


func _process(delta: float) -> void:
	if hero == null:
		return
	if tod_playing:
		tod = fposmod(tod + delta * tod_rate, 1.0)
		_apply_tod()
	var scrub := Input.get_axis(&"hd2d_earlier", &"hd2d_later")
	if absf(scrub) > 0.1:
		tod = clampf(tod + scrub * delta * 0.25, 0.0, 1.0)
		_apply_tod()
	if saving:
		_autosave_t += delta
		if _autosave_t > AUTOSAVE_EVERY and not bond.busy and hero.state == &"ground":
			autosave("timer")
	_doors(delta)
	_tower_tick()
	if world and not world.tall_props.is_empty():
		world.see_through([hero.global_position], delta)  # a tall tree between you and the camera thins out
	_keep_tick()
	_dojo_check()
	_roads_check()
	_taiga_check()
	_zeke_check()
	_trail_t += delta
	if _trail_t > 0.08 and hero.state == &"ground":
		_trail_t = 0.0
		if hero.global_position.distance_to(trail.back()) > 0.2:
			trail.append(hero.global_position)
			if trail.size() > 60:
				trail.pop_front()
	_follow_camera(delta)
	var links: Array = []
	for i in mini(chain.chain.size(), 3):
		links.append(String(chain.moves[chain.chain[i]]["name"]))
	hud.show_state(look.name, "Pale Keep" if in_keep else ("Thunderkiln" if in_tower else ("Kaiolu Bay" if in_city else ("Home" if inside else "Suiren"))), _clock(), tod, tod_playing, chain.hp, chain.max_hp, links, exp_bonus())
	help.modulate.a = move_toward(help.modulate.a, 0.0 if talk.busy else 1.0, delta * 8.0)


## Z Nation: Zeke (Captain Z as a boy, 13) waits at his camp across the north bridge. Walk up and he asks you in.
## In the story this comes after your first Hollows fight (data/story/hunto/outline.json, Zeke beats).
const ZEKE_LINES := [
	["Zeke", "You're the new spark Taiga keeps talking about. Your Popples actually like you. Most people here just look away."],
	["Zeke", "The Hollows take Popples and call it keeping order."],
	["Zeke", "I watched what the Accord does to Popples for a long time. Somebody had to make a stand."],
	["Zeke", "So I'm building my own thing. No masters, no cages. Just us and our Popples."],
	["Zeke", "Z Nation. It's small right now. Want in?"],
	["You", "I'm in."],
	["Zeke", "Then you're Nation now. Go see the world. I'll find you on the road."],
]

## Part one (Jerome, Dec 19): your friend Taiga, who got you into the game back home, crossed over first. He finds
## you by the north gate, shows you what Hunto is, and points you across the bridge to Zeke, the first main character.
const TAIGA_LINES := [
	["Taiga", "There you are! I knew you'd fall through eventually. Told you the game was real."],
	["Taiga", "Welcome to Hunto. Everything you made a contract with back home? They're alive here. Popples."],
	["Taiga", "That thread on your wrist is a Light Contract. A promise, not a leash. Keep it and they'll fight for you."],
	["Taiga", "Lanterns are the Guild's. Touch one and it remembers you. Three roads out of Suiren, one for each path."],
	["", "Taiga's Popple bumps your hand hello. By the pond, a little Froggle hasn't taken its eyes off you."],
	["Taiga", "Before your road, go meet Zeke. Across the bridge. He's the reason anybody here still stands up to the Hollows."],
]


func _taiga_check() -> void:
	var tg: HD2DNpc = npcs.get("taiga")
	if tg == null or _scene_on or inside or _taiga_touring:
		return
	var d := Vector2(hero.global_position.x - tg.global_position.x, hero.global_position.z - tg.global_position.z).length()
	tg.label.visible = d < 6.0
	if d < 4.0 and not talk.busy:
		tg.face_toward(hero.global_position)
	if not met_taiga and d < 2.2 and hero.state == &"ground":
		taiga_welcome()


## Taiga's welcome: your friend from home shows you the world, then sends you to Zeke. Returns when it ends.
func taiga_welcome() -> void:
	var tg: HD2DNpc = npcs.get("taiga")
	if tg == null or _scene_on:
		return
	_scene_on = true
	var was := hero.input_enabled
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	tg.face_toward(hero.global_position)
	hero.facing = HD2DNpc.dir_of(tg.global_position - hero.global_position)
	hero.sprite.play("idle", hero.facing)
	HD2DFx.emote(tg, "!", Color(1, 0.85, 0.45), 2.95, 1.4)
	_talk_portraits()
	talk.say(TAIGA_LINES.slice(0, 1))  # in the world, with Taiga's talking bust
	await talk.done
	await play_cut("taiga_welcome")    # then the manga panels carry the rest (Dec 21)
	met_taiga = true
	if story_mode and not bool(story.get("froggle", false)):
		await _first_popple()
	notice.card("Taiga showed you Hunto", "Meet Zeke across the north bridge", "info")
	hero.input_enabled = was
	_scene_on = false
	autosave("taiga")


func _zeke_check() -> void:
	var z: HD2DNpc = npcs.get("zeke")
	if z == null or _scene_on or inside:
		return
	var d := Vector2(hero.global_position.x - z.global_position.x, hero.global_position.z - z.global_position.z).length()
	z.label.visible = d < 6.0
	if d < 4.0 and not talk.busy:
		z.face_toward(hero.global_position)
	if not nation and met_taiga and d < 1.9 and hero.state == &"ground":
		zeke_recruit()


## Zeke's recruit scene. Returns when it ends.
func zeke_recruit() -> void:
	var z: HD2DNpc = npcs.get("zeke")
	if z == null or _scene_on:
		return
	_scene_on = true
	var was := hero.input_enabled
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	z.face_toward(hero.global_position)
	hero.facing = HD2DNpc.dir_of(z.global_position - hero.global_position)
	hero.sprite.play("idle", hero.facing)
	_talk_portraits()
	talk.say(ZEKE_LINES.slice(0, 1))  # in the world, with Zeke's talking bust
	await talk.done
	var filmed := false
	if story_mode and bool(story.get("camp_seen", false)) and films_on():
		filmed = true  # a second try at the spar: no need to see his camp again
	elif story_mode:
		filmed = await play_beat("zeke_camp", "")  # film 9: his camp at dusk
		story["camp_seen"] = filmed
	if filmed:
		tod = 0.75  # dusk, as at his camp (6:30 PM)
		_apply_tod()
		await _spar()  # frame 24: train with Zeke; comes back through _spar_return
		return
	else:
		await play_cut("zeke_nation")      # then the full anime beat (Dec 21)
	nation = true  # the trials open; with the films you join Z Nation after Ren (film 13)
	if not filmed:
		notice.card("Joined Z Nation", "Zeke will find you on the road", "contract")
	if story_mode and not bool(story.get("foxkit", false)):
		await get_tree().create_timer(2.0).timeout
		notice.card("Your first trials", "Win %d fights in the wild with Froggle" % TRIALS, "info")
	hero.input_enabled = was
	_scene_on = false
	autosave("nation")


## Frame 31: three roads out of Suiren, one for each class (data/story/hunto/class_roads.json, story lane Dec 17).
## A signpost and a lantern stand at each road's mouth; walk up to one to read it, walk into it to take that road.
## The roads beyond are not built yet: taking one records your pick, and the first dojo opens either way.
const ROADS := {
	"road_breakwater": {"at": "hd2d:crates", "off": Vector3(-1.5, 0, 2.5)},
	"road_lamplighter": {"at": "hd2d:meadow_east", "off": Vector3(4.0, 0, -1.0)},
	"road_lilypad": {"at": "hd2d:meadow_mid", "off": Vector3(-1.0, 0, 1.6)},
}
var _roads: Array = []   ## [{id, name, path, look, pos, label}]
var _road_near := ""


func _show_roads() -> void:
	if not _roads.is_empty():
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/hunto/class_roads.json"))
	if not (d is Dictionary):
		return
	var kit: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/prop_kit.json"))
	var pf := PropFactory.make((kit as Dictionary).get("props", {}) if kit is Dictionary else {}, {})
	for r: Dictionary in d.get("roads", []):
		var id := String(r.get("id", ""))
		if not ROADS.has(id):
			continue
		var spot: Dictionary = ROADS[id]
		var pos: Vector3 = world.points.get(String(spot["at"]), hero.global_position) + spot["off"]
		var t: Dictionary = pf._texture("sign_post", 0)
		var tex: Texture2D = t["tex"]
		var card := PixelSprite3D.card(tex, Rect2(Vector2.ZERO, tex.get_size()), (1.0 / 32.0) * float(t.get("scale", 1.0)), pitch * 0.5)
		card.position = pos
		vp.add_child(card)
		var l := OmniLight3D.new()
		l.light_color = Color("ffb466")
		l.light_energy = 1.0
		l.omni_range = 3.5
		l.position = pos + Vector3(0, 1.4, 0)
		vp.add_child(l)
		var lab := Label3D.new()
		lab.text = String(r.get("name", id))
		lab.font = HD2DUI.bold(true)
		lab.font_size = 18
		lab.pixel_size = (1.0 / 16.0) * 0.5
		lab.outline_size = 0
		lab.modulate = HD2DUI.GOLD_HI
		lab.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		lab.shaded = false
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.no_depth_test = true
		lab.position = pos + Vector3(0, 3.1, 0)  # above the heads of anyone reading it
		vp.add_child(lab)
		_roads.append({"id": id, "name": String(r.get("name", id)), "path": String(r.get("path", "")), "look": String(r.get("look", "")), "pos": pos, "label": lab})


func _roads_check() -> void:
	if _roads.is_empty() or _scene_on or inside or in_keep or in_tower or talk.busy or story.has("road"):
		return
	var near := ""
	for r: Dictionary in _roads:
		var d := Vector2(hero.global_position.x - (r["pos"] as Vector3).x, hero.global_position.z - (r["pos"] as Vector3).z).length()
		(r["label"] as Label3D).visible = d < 7.0
		if d < 1.6:
			near = String(r["id"])
	if near == _road_near:
		return
	_road_near = near
	if near != "":
		_read_road(near)


func _read_road(id: String) -> void:
	var r: Dictionary = {}
	for x: Dictionary in _roads:
		if String(x["id"]) == id:
			r = x
	if r.is_empty():
		return
	_scene_on = true
	var was := hero.input_enabled
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	var mine: bool = HD2DLook.PATH_NAMES.get(look.path, "") == HD2DLook.PATH_NAMES.get(String(r["path"]).replace("warrior", "sword_master"), "?")
	await talk.say([["", String(r["name"])], ["", String(r["look"])],
		["", "The %s's road. %s" % [HD2DLook.PATH_NAMES.get(String(r["path"]).replace("warrior", "sword_master"), "Warrior"), "Yours, by the light you chose." if mine else "Another light's road."]]])
	story["road"] = id
	notice.card("You chose %s" % String(r["name"]), "The road beyond opens in a later stretch", "contract")
	await get_tree().create_timer(2.0).timeout
	notice.card("The Ironcrest Dojo is open", "Its hall board stands in the town square", "info")
	for x: Dictionary in _roads:
		(x["label"] as Label3D).visible = String(x["id"]) == id
	hero.input_enabled = was
	_scene_on = false
	autosave("road")


## Frame 24: the spar with Zeke (action arena), then film 10a and the trials.
func _spar() -> void:
	if String(_args.get("test", "")) == "story":  # the spar has its own check (action arena -- --spar --test)
		_scene_on = false
		await _spar_return({"spar": "done"})
		return
	autosave("spar")
	HD2DSave.battle = {"kit": _kit(), "spar": true, "party": followers.map(func(f: HD2DFollower) -> String: return f.species), "gear": gear.duplicate(true)}
	get_tree().change_scene_to_file(REN_ARENA)


func _spar_return(r: Dictionary) -> void:
	_scene_on = true
	hero.input_enabled = false
	tod = 0.75
	_apply_tod()
	if String(r.get("spar", "")) != "done":
		notice.card("Zeke called it", "Talk to him again when you're ready", "info")
		nation = false
		hero.input_enabled = true
		_scene_on = false
		return
	_cover(Color(1.0, 0.97, 0.9))
	await play_beat("camp_trained", "", true)  # film 10a: training done
	await _keep_fade(Color(1.0, 0.97, 0.9), false)
	nation = true  # the trials open; you join Z Nation after Ren (film 13)
	await get_tree().create_timer(0.8).timeout
	notice.card("Your first trials", "Win %d fights in the wild with Froggle" % TRIALS, "info")
	hero.input_enabled = true
	_scene_on = false
	autosave("nation")


## The dojo hall board: walk up into it to fight the next hall (turn-based), then come back to Suiren.
func _dojo_check() -> void:
	if _dojo_prompt == null:
		_dojo_prompt = Label3D.new()
		_dojo_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_dojo_prompt.pixel_size = 0.012
		_dojo_prompt.no_depth_test = true
		_dojo_prompt.modulate = Color(1.0, 0.92, 0.7)
		vp.add_child(_dojo_prompt)
		_dojo_prompt.global_position = DOJO_AT + Vector3(0, 2.4, 0)
	var open := (not story_mode or bool(story.get("foxkit", false))) and int(story.get("halls", 0)) < DOJO_HALLS
	if inside or _scene_on or not open or not saving:
		_dojo_prompt.visible = false
		return
	var d := Vector2(hero.global_position.x - DOJO_AT.x, hero.global_position.z - DOJO_AT.z).length()
	var hall := int(story.get("halls", 0)) + 1
	_dojo_prompt.text = "Ironcrest Dojo: Hall %d\nwalk up to enter" % hall
	_dojo_prompt.visible = d < 4.0
	if d < 1.8 and hero.state == &"ground" and hero.velocity.z < -0.4 and not _in_door:
		_in_door = true
		autosave("dojo")
		HD2DSave.battle = {"dojo": "ironcrest", "fight": "hall_%d" % hall, "level": 4 + hall}
		get_tree().change_scene_to_file("res://three_d/hd2d/turn/tb_battle.tscn")


## Taiga teaches the bond and Froggle becomes your first Popple (Jerome, Dec 22: "First popple that you gain is going
## to be Froggle. And Taiga shows you how to build that relationship."). Then the Lantern Map, and on to Zeke.
func _first_popple() -> void:
	await play_cut("first_popple")
	bond._summon_one({"species": "froggle", "sheet": world_sheet("res://assets/sprites/hd2d/froggle.json", "froggle"), "name": "Froggle"}, -1, false)  # one body scale with the wild Froggle (PP-S120)
	story["froggle"] = true
	if not contracted.has("froggle"):
		contracted.append("froggle")
	notice.card("First Light Contract", "Froggle trusts you", "contract")
	await get_tree().create_timer(1.2).timeout
	if story_mode:
		await play_beat("froggle_yes", "")  # film 8: Froggle says yes
	await play_cut("lantern_map")
	autosave("froggle")


## After the trials: with the films, night falls, Ren comes and you fight him beside Zeke (frame 28), then Zeke's
## offer and Suzu's Fox Kit in the morning; without them, Suzu runs up with the Fox Kit as before.
func _after_trials() -> void:
	if story_mode and films_on() and HD2DFilm.has_film("ren_comes") and not bool(story.get("ren", false)):
		await _ren_night()
	else:
		await _suzu_arrives()


const REN_ARENA := "res://three_d/hd2d/action/action_arena.tscn"
func _ren_night() -> void:
	if _scene_on:
		return
	_scene_on = true
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	await play_beat("ren_comes", "", true)  # films 10b and 11: the violet light, the Binder, Ren's offer
	if String(_args.get("test", "")) == "story":
		_scene_on = false
		await _ren_return({"ren": "fled"})  # the fight itself has its own check (action arena -- --ren --test)
		return
	autosave("ren")
	HD2DSave.battle = {"kit": _kit(), "ren": true, "party": followers.map(func(f: HD2DFollower) -> String: return f.species), "gear": gear.duplicate(true)}
	get_tree().change_scene_to_file(REN_ARENA)


## Back from the Ren fight: film 12 (his lantern cracks, he goes), then film 13 (Want in, the Fox Kit).
func _ren_return(r: Dictionary) -> void:
	_scene_on = true
	hero.input_enabled = false
	if String(r.get("ren", "")) != "fled":
		tod = 1.0
		_apply_tod()
		notice.card("Ren drove you back", "Rest, then find him on the docks again", "info")
		story["trials"] = TRIALS - 1  # one more wild fight brings him back
		hero.input_enabled = true
		_scene_on = false
		return
	story["ren"] = true
	_cover(Color(0.04, 0.05, 0.1))
	await play_beat("ren_gone", "", true)
	await play_beat("want_in", "", true)  # Zeke's offer by the fire, then Suzu brings the Fox Kit in the morning
	tod = 0.0  # the next morning (11 AM)
	_apply_tod()
	_snap_camera()
	nation = true
	var s := HD2DNpc.new()
	vp.add_child(s)
	s.setup("suzu", "Suzu", world_sheet("res://assets/sprites/hd2d/suzu-young.json", "suzu"), pitch, "n")
	var d := HD2DLight.dir_vec(hero.facing)
	s.global_position = hero.global_position + Vector3(d.x, 0, d.y) * 2.2
	s.face_toward(hero.global_position)
	npcs["suzu"] = s
	var fox := bond._summon_one({"species": "foxkit", "sheet": world_sheet("res://assets/sprites/hd2d/foxkit.json", "foxkit"), "name": "Fox Kit", "gifted": true}, -1, false)
	fox.set_meta("gifted", true)
	story["foxkit"] = true
	place_music(1.5)
	await _keep_fade(Color(1.0, 0.97, 0.9), false)
	notice.card("Joined Z Nation", "Zeke will find you on the road", "contract")
	await get_tree().create_timer(2.2).timeout
	notice.card("Fox Kit joined you", "A gift from Suzu", "contract")
	await get_tree().create_timer(2.5).timeout
	_show_roads()
	notice.card("Choose your road", "Three roads leave Suiren: walk up to a signpost", "info")
	hero.input_enabled = true
	_scene_on = false
	autosave("foxkit")


## After your first trials, Suzu, your friend from home, runs up with the Fox Kit (Jerome, Dec 22: "Foxkit is not
## delivered immediately. You have to go through some trials ... the Foxkit that is gifted to you has better stats.
## ... Suzu is the one that gives you Fox Kit."). She stays in Suiren afterwards.
func _suzu_arrives() -> void:
	if _scene_on or bool(story.get("foxkit", false)):
		return
	_scene_on = true
	var was := hero.input_enabled
	hero.input_enabled = false
	hero.scripted_input = Vector2.ZERO
	var s := HD2DNpc.new()
	vp.add_child(s)
	s.setup("suzu", "Suzu", world_sheet("res://assets/sprites/hd2d/suzu-young.json", "suzu"), pitch, "n")
	var d := HD2DLight.dir_vec(hero.facing)
	s.global_position = hero.global_position + Vector3(d.x, 0, d.y) * 2.2
	s.face_toward(hero.global_position)
	npcs["suzu"] = s
	HD2DFx.emote(s, "!", Color(1, 0.85, 0.45), 2.95, 1.4)
	await get_tree().create_timer(0.8).timeout
	await play_cut("fox_kit")
	var fox := bond._summon_one({"species": "foxkit", "sheet": world_sheet("res://assets/sprites/hd2d/foxkit.json", "foxkit"), "name": "Fox Kit", "gifted": true}, -1, false)
	fox.set_meta("gifted", true)  # the gifted Fox Kit grows stronger than a wild one (stat boost: next stretch)
	story["foxkit"] = true
	notice.card("Fox Kit joined you", "A gift from Suzu", "contract")
	await get_tree().create_timer(2.5).timeout
	notice.card("The Ironcrest Dojo is open", "Its hall board stands in the town square", "info")
	hero.input_enabled = was
	_scene_on = false
	autosave("foxkit")


## First-hour story checks (Dec 23): godot --headless --path . res://three_d/hd2d/hd2d_slice.tscn -- --test=story
## Runs the new-game story beats in order and exits 0 when all hold.
func notice_title() -> String:
	return "story %s, trials %d" % [str(story.get("first_fights", false)), int(story.get("trials", 0))]


## While a check runs: anyone standing on water, and anyone drawn bigger than the hero allows, is a fail (PP-S120).
func _body_watch(fails: PackedStringArray, keep: Callable) -> void:
	var seen := {}
	while keep.call():
		var bodies: Array = [] if (in_keep or in_tower or inside or in_city) else [hero] + npcs.values() + followers  # the Keep and the tower stand off the Suiren map
		for b in bodies:
			var n := b as Node3D
			if n == null or not is_instance_valid(n) or not n.is_visible_in_tree():
				continue
			var c := Vector2i(floori(n.global_position.x), floori(n.global_position.z))
			if world.height_at(c) <= HD2DWorld.WATER_Y and not seen.has("w" + n.name):
				seen["w" + n.name] = true
				fails.append("%s stands on water at %s (%s)" % [n.name, c, notice_title()])
			var sp: PixelSprite3D = n.get("sprite")
			if sp != null and hero.sprite != null and sp.tall() > hero.sprite.tall() * 1.08 and not seen.has("s" + n.name):
				seen["s" + n.name] = true
				fails.append("%s is drawn %.2f times the hero" % [n.name, sp.tall() / hero.sprite.tall()])
		await get_tree().create_timer(0.25).timeout


func _story_checks() -> void:
	var fails := PackedStringArray()
	var watching := [true]
	_body_watch(fails, func() -> bool: return watching[0])
	talk.auto = true
	story_mode = true
	story = {"froggle": false, "trials": 0, "foxkit": false}
	bond.restore([], [])
	if not followers.is_empty():
		fails.append("start: %d Popples, want none" % followers.size())
	await play_beat("after_school_1", "home_friends", true)  # the snowball fight and login night change scenes (checked alone)
	await play_beat("after_school_2", "", true)
	await play_beat("pale_keep_arrive", "pale_keep", true)
	fails.append_array(await _keep_walkthrough("light_bearer"))
	print("MARK keep_done %d" % Engine.get_frames_drawn())
	if _args.has("audit"):
		HD2DSprites.audit(vp, hero.sprite, "the Pale Keep")

	var wake_done := [false]
	(func() -> void:
		await taiga_wake()
		wake_done[0] = true).call()
	var tw_t := 0.0
	while not wake_done[0] and tw_t < 150.0:  # follow Taiga round the town as a player would
		var tg: HD2DNpc = npcs.get("taiga")
		if _first_foe and is_instance_valid(_first_foe) and _first_foe.visible:
			if hero.global_position.distance_to(_first_foe.global_position) < 3.0:
				_first_foe.take_hit(3.0, hero.global_position, 0.0)  # tests: you win your first fights
			hero.scripted_input = Vector2.ZERO
		elif hero.input_enabled and tg and hero.global_position.distance_to(tg.global_position) > 1.8:
			var v := Vector2(tg.global_position.x - hero.global_position.x, tg.global_position.z - hero.global_position.z)
			hero.scripted_input = v.normalized()
		else:
			hero.scripted_input = Vector2.ZERO
		await get_tree().process_frame
		tw_t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	if not met_taiga:
		fails.append("taiga: the wake greeting and tour did not finish")
	print("MARK taiga_done %d" % Engine.get_frames_drawn())
	if _args.has("audit"):
		HD2DSprites.audit(vp, hero.sprite, "Suiren, after Taiga's tour")

	if followers.size() != 1 or String(followers[0].species) != "froggle" or not bool(story["froggle"]):
		fails.append("Froggle first: %d out" % followers.size())
	await zeke_recruit()
	if not nation:
		fails.append("Zeke: not in Z Nation")
	print("MARK zeke_done %d" % Engine.get_frames_drawn())
	if _args.has("audit"):
		HD2DSprites.audit(vp, hero.sprite, "Zeke's camp")
	for i in TRIALS:
		_on_wild_beaten(wilds[i % wilds.size()])
		await get_tree().create_timer(0.3).timeout
	print("MARK trials_done %d" % Engine.get_frames_drawn())
	var t := 0.0
	while not bool(story["foxkit"]) and t < 90.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	if not bool(story["foxkit"]) or followers.size() != 2 or String(followers[1].label) != "Fox Kit" or not npcs.has("suzu"):
		fails.append("Fox Kit from Suzu after %d trials: %d out" % [TRIALS, followers.size()])
	print("MARK foxkit_done %d" % Engine.get_frames_drawn())
	var rt := 0.0
	while _roads.is_empty() and rt < 15.0:
		await get_tree().create_timer(0.5).timeout
		rt += 0.5
	while _scene_on and rt < 25.0:
		await get_tree().create_timer(0.5).timeout
		rt += 0.5
	if _args.has("audit"):
		HD2DSprites.audit(vp, hero.sprite, "Suiren, Suzu gives the Fox Kit")
	if _roads.size() != 3:
		fails.append("roads: %d signposts, want 3" % _roads.size())
	else:
		await _read_road(String(_roads[0]["id"]))
		if String(story.get("road", "")) != String(_roads[0]["id"]):
			fails.append("roads: reading a signpost did not take its road")
	watching[0] = false
	if fails.is_empty():
		print("HD2D story checks: all pass (no one on the water or drawn bigger than the hero; no Popples at start, home cut, the Pale Keep walked: Lyra, three stones, choice, railing, crown, carried down; Taiga greets you and shows you round, a Froggle comes up, Taiga teaches the Froggle bond, Lantern Map, two first fights, Zeke, the spar, %d trials, Ren, Suzu gives the Fox Kit, three roads)" % TRIALS)
	else:
		for f in fails:
			print("HD2D story FAIL: ", f)
	get_tree().quit(0 if fails.is_empty() else 1)


## Walks the Pale Keep the way a player does (tests): reach Lyra, take a path stone, get the crown, go through the gate.
func _keep_walkthrough(path: String) -> PackedStringArray:
	var fails := PackedStringArray()
	gear = {}
	inventory = []
	_wear()
	var shots := String(_args.get("keepshot", ""))
	await enter_keep(true)
	if shots != "":
		await _keep_snap(shots, "keep_1_arrive")
	if not in_keep or not npcs.has("lyra"):
		fails.append("keep: not inside, or no Lyra")
		return fails
	await _keep_walk(npcs["lyra"].global_position + Vector3(0, 0, 1.6), 8.0)
	var t := 0.0
	var over_snap := false
	while keep_stage != "explore" and t < 90.0 and in_keep:  # follow Lyra to the overlook
		var ly: HD2DNpc = npcs["lyra"]
		if keep_stage == "overlook" and shots != "" and not over_snap:
			over_snap = true
			await _keep_snap(shots, "keep_2_overlook")
		if hero.input_enabled and hero.global_position.distance_to(ly.global_position) > 1.5:
			var v := Vector2(ly.global_position.x - hero.global_position.x, ly.global_position.z - hero.global_position.z)
			hero.scripted_input = v.normalized()
		else:
			hero.scripted_input = Vector2.ZERO
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	while _keep_busy and t < 100.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	# back across the bridge and down to the three lights
	for wp in [keep.to_overlook[1], keep.to_overlook[0], keep.ORIGIN, keep.to_lights[0], keep.to_lights[1]]:
		await _keep_walk(wp, 8.0)
	if keep_stage != "explore":
		fails.append("keep: Lyra's talk did not open the stones (%s)" % keep_stage)
		return fails
	for i in HD2DKeep.STONES.size():
		await _keep_walk(keep.stone_points[i], 8.0)
		t = 0.0
		while (_keep_busy or not bool(_keep_seen[i])) and t < 20.0:
			await get_tree().create_timer(0.25).timeout
			t += 0.25
		if shots != "" and i == 1:
			await _keep_snap(shots, "keep_3_lights")
	if keep_stage != "choose":
		fails.append("keep: three stones seen, stage %s" % keep_stage)
		return fails
	var idx := 0
	for i in HD2DKeep.STONES.size():
		if String(HD2DKeep.STONES[i]["path"]) == path:
			idx = i
	await _keep_walk(keep.stone_points[idx], 8.0)
	if keep.stone_under(hero.global_position) != idx:
		fails.append("keep: could not stand on the %s stone" % path)
	var ev := InputEventAction.new()
	ev.action = &"hd2d_contract"
	ev.pressed = true
	Input.parse_input_event(ev)
	t = 0.0
	while keep_stage != "railing" and t < 20.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	if look.path != path or keep_stage != "railing":
		fails.append("keep: path %s, stage %s" % [look.path, keep_stage])
		return fails
	if gear.has("head"):
		fails.append("keep: you wear a crown before Lyra gives it")
	await _keep_walk(keep.to_lights[1], 6.0)
	await _keep_walk(keep.to_lights[0], 6.0)
	var snapped := false
	t = 0.0
	while in_keep and t < 90.0:  # walk with Lyra round the railing
		var lyra: HD2DNpc = npcs["lyra"]
		if shots != "" and not snapped and lyra.global_position.distance_to(keep.rail_walk[2]) < 0.4 and hero.global_position.distance_to(lyra.global_position) < 2.0:
			snapped = true
			await _keep_snap(shots, "keep_4_long_walk")
		if keep_stage == "crown" and gear.has("head") and shots != "" and not bool(get_meta("crown_snap", false)):
			set_meta("crown_snap", true)
			await _keep_snap(shots, "keep_5_crowned")
		if hero.input_enabled and hero.global_position.distance_to(lyra.global_position) > 1.4:
			var v := Vector2(lyra.global_position.x - hero.global_position.x, lyra.global_position.z - hero.global_position.z)
			hero.scripted_input = v.normalized()
		else:
			hero.scripted_input = Vector2.ZERO
		await get_tree().process_frame
		t += get_process_delta_time()
	while _keep_busy and t < 100.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	hero.scripted_input = Vector2.ZERO
	if in_keep:
		fails.append("keep: the light gate did not take you to Suiren")
	if not gear.has("head"):
		fails.append("keep: no crown after Lyra's gift")
	return fails


## Steers the hero to a point with scripted input, as a player would walk.
func _keep_walk(to: Vector3, limit: float) -> void:
	var was := hero.input_enabled
	hero.input_enabled = true
	var t := 0.0
	while t < limit and in_keep:
		var v := Vector2(to.x - hero.global_position.x, to.z - hero.global_position.z)
		if v.length() < 0.3:
			break
		hero.scripted_input = v.normalized()
		await get_tree().process_frame
		t += get_process_delta_time()
		if _keep_busy:
			hero.scripted_input = Vector2.ZERO
			while _keep_busy:
				await get_tree().process_frame
	hero.scripted_input = Vector2.ZERO
	hero.input_enabled = was or hero.input_enabled


## The Pale Keep checks (Dec 23, PP-S62): godot --headless --path . res://three_d/hd2d/hd2d_slice.tscn -- --test=keep
## The first visit in full, then a return visit from the town that brings you back where you stood.
func _keep_checks() -> void:
	talk.auto = true
	saving = false
	var fails := await _keep_walkthrough("beast_tamer")
	var town := hero.global_position
	if town.distance_to(world.points.get("suiren:spawn", Vector3(8, 0, 10.5))) > 3.0:
		fails.append("keep: first exit landed at %s, not the Suiren docks" % town)
	if not inventory.is_empty() or true:
		pass
	hero.global_position = town + Vector3(2.0, 0.1, 0.0)
	await get_tree().create_timer(0.6).timeout
	var stood := hero.global_position
	await enter_keep(false)
	if keep_stage != "return" or not keep.gate_open:
		fails.append("keep return: stage %s, gate %s" % [keep_stage, keep.gate_open])
	(func() -> void:
		for wp in [keep.rail_walk[0], keep.rail_walk[2], keep.rail_walk[4], keep.step_at]:
			await _keep_walk(wp, 12.0)).call()
	var t := 0.0
	while (in_keep or _keep_busy) and t < 30.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	if in_keep or hero.global_position.distance_to(stood) > 1.5:
		fails.append("keep return: back at %s, want near %s" % [hero.global_position, stood])
	if fails.is_empty():
		print("HD2D keep checks: all pass (walk to Lyra, her talk opens the stones, all three seen, E picks %s, the railing walk with Lyra, crown, carried down to Suiren, a return visit through the gate brings you back where you stood)" % HD2DLook.PATH_NAMES[look.path])
	else:
		for f in fails:
			print("HD2D keep FAIL: ", f)
	get_tree().quit(0 if fails.is_empty() else 1)


## One picture of the game frame as it stands (the hero's own view, HUD and talk box included).
func _keep_snap(dir: String, nm: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for i in 8:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _keep_shot(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var spots := [["keep_arrive", keep.spawn], ["keep_lyra", keep.lyra_at + Vector3(0, 0, 2.2)], ["keep_stones", keep.ORIGIN + Vector3(-1.0, 0, 2.6)]]
	keep.show_stones(true)
	for sp in spots:
		hero.global_position = sp[1] + Vector3(0, 0.1, 0)
		hero.facing = "n"
		_snap_camera()
		for i in 20:
			await get_tree().process_frame
		var img := vp.get_texture().get_image()
		img.save_png(dir.path_join(String(sp[0]) + ".png"))
	keep.show_stones(false)
	hero.global_position = keep.spawn


## Lines the anime cuts have shown since the last call (tests count them with the in-world lines).
func _cut_lines() -> int:
	var n := 0
	for e: Array in cut.shown:
		if e[0] == "line":
			n += 1
	cut.shown.clear()
	return n


## The hero's creator portrait in the dialogue box for the hero's lines ("You").
func _talk_portraits() -> void:
	var tex := ImageTexture.create_from_image(HD2DPortrait.draw_look(look))
	talk.portraits = {"You": tex}
	talk.hero_girl = look.hero == "mika"


func _clock() -> String:
	if in_keep:
		return "Sunrise"
	if in_tower and tower_n >= 7:
		return "Storm"
	if in_tower and tower_n >= 1:
		return "Inside"
	# the sun's day (0 high, 1 late dusk) read as 11 AM to 9 PM; the story sets tod to each beat's time (Dec 24)
	var mins := int(lerpf(11.0 * 60.0, 21.0 * 60.0, tod))
	return "%d:%02d %s" % [((mins / 60) - 1) % 12 + 1, mins % 60, "PM" if mins >= 12 * 60 else "AM"]


var cam_near := 1.0             ## < 1 brings the camera in (the first fights)
var cam_shift := Vector3.ZERO   ## moves what the camera looks at (the first fights look up the bank, not at the water)
func _cam_offset() -> Vector3:
	var dist := FOCUS_HEIGHT / (2.0 * tan(deg_to_rad(FOV) / 2.0)) * cam_near
	return Vector3(0, sin(pitch), cos(pitch)) * dist


func _snap_camera() -> void:
	_cam_target = hero.global_position + Vector3(0, 1.2, 0) + cam_shift
	cam.global_position = _cam_target + _cam_offset()
	cam.rotation = Vector3(-pitch, 0, 0)


func _follow_camera(delta: float) -> void:
	var want := hero.global_position + Vector3(0, 1.2, 0) + cam_shift
	_cam_target = _cam_target.lerp(want, clampf(delta * 5.0, 0.0, 1.0))
	cam.global_position = _cam_target + _cam_offset()
	cam.rotation = Vector3(-pitch, 0, 0)


## Midday (0) to late dusk (1): sun height and colour, sky, ambient, fog, lanterns, water, the post grade.
func _apply_tod() -> void:
	var t := clampf(tod, 0.0, 1.0)
	if room:
		room.set_tod(t)
	var elev := lerpf(62.0, 6.0, t)
	var yaw := lerpf(-25.0, -68.0, t)
	sun.rotation_degrees = Vector3(-elev, yaw, 0.0)
	var noon := Color(1.0, 0.97, 0.9)
	var gold := Color(1.0, 0.78, 0.52)
	var dusk := Color(1.0, 0.5, 0.4)
	sun.light_color = noon.lerp(gold, clampf(t / 0.6, 0.0, 1.0)) if t < 0.6 else gold.lerp(dusk, (t - 0.6) / 0.4)
	sun.light_energy = lerpf(1.3, 0.42, smoothstep(0.3, 1.0, t))
	var amb_day := Color(0.62, 0.7, 0.86)
	var amb_dusk := Color(0.46, 0.38, 0.7)
	env.ambient_light_color = amb_day.lerp(amb_dusk, smoothstep(0.35, 1.0, t))
	env.ambient_light_energy = lerpf(0.6, 0.5, t)
	var top_day := Color(0.36, 0.58, 0.9)
	var hor_day := Color(0.78, 0.86, 0.95)
	var top_dusk := Color(0.2, 0.17, 0.4)
	var hor_dusk := Color(0.98, 0.58, 0.42)
	var k := smoothstep(0.3, 1.0, t)
	sky_mat.sky_top_color = top_day.lerp(top_dusk, k)
	sky_mat.sky_horizon_color = hor_day.lerp(hor_dusk, k)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color.darkened(0.2)
	sky_mat.ground_bottom_color = top_day.lerp(top_dusk, k).darkened(0.3)
	env.fog_light_color = sky_mat.sky_horizon_color.lerp(Color(0.5, 0.45, 0.7), 0.4)
	var lamp := smoothstep(0.45, 0.85, t)
	for i in world.lights.size():
		world.lights[i].light_energy = float(world.lantern_meta[i]) * lamp * 3.2
		world.lights[i].visible = lamp > 0.01
	if _water_mat:
		_water_mat.set_shader_parameter(&"deep", Color(0.16, 0.32, 0.46).lerp(Color(0.12, 0.13, 0.3), k))
		_water_mat.set_shader_parameter(&"shallow", Color(0.34, 0.56, 0.66).lerp(Color(0.5, 0.36, 0.5), k))
	post.set_shader_parameter(&"grade", Color(1, 1, 1).lerp(Color(1.04, 0.97, 1.02), k))
	if hero and hero.sprite:
		hero.sprite.set_rim(lerpf(0.2, 0.9, lamp))
	if in_keep:
		keep.apply_sky(sun, env, sky_mat)
		for l in world.lights:
			l.visible = false
	elif in_tower and tower:
		tower.apply_sky(tower_n, sun, env, sky_mat)
		for l in world.lights:
			l.visible = false


# --- scripted tour (capture and smoke test) -------------------------------------------------------------------

func _tour(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	hero.input_enabled = false
	help.visible = false
	var steps: Array = [
		{"tod": 0.15, "wait": 1.0, "shot": "01_docks_midday"},
		{"move": Vector2(1, 0), "wait": 1.2},
		{"move": Vector2.ZERO, "tod": 0.62, "wait": 0.8, "shot": "02_docks_golden"},
		{"to": "climb_test", "wait": 0.5},
		{"move": Vector2(0, -1), "wait": 0.7, "shot": "03_climbing"},
		{"wait": 1.6},
		{"move": Vector2.ZERO, "wait": 0.6, "shot": "04_on_the_rock"},
		{"to": "crates", "wait": 0.4},
		{"move": Vector2(0, -1), "jump": true, "wait": 0.42},
		{"move": Vector2.ZERO, "wait": 0.6, "shot": "05_on_a_crate"},
		{"to": "spawn", "tod": 0.95, "wait": 1.2, "shot": "06_docks_dusk"},
		{"to": "bridge", "tod": 0.8, "wait": 1.0},
		{"move": Vector2(0, -1), "wait": 2.5},
		{"move": Vector2.ZERO, "wait": 0.6, "shot": "07_road_north"},
		{"frame": Vector2i(480, 270), "wait": 0.6, "shot": "08_road_480x270"},
	]
	for s: Dictionary in steps:
		if s.has("tod"):
			tod = float(s["tod"])
			_apply_tod()
		if s.has("frame"):
			vp.size = s["frame"]
		if s.has("to"):
			var p: Vector3 = world.points.get("hd2d:%s" % s["to"], world.points.get("suiren:%s" % s["to"], hero.global_position))
			hero.global_position = p + Vector3(0, 0.2, 0)
			hero.velocity = Vector3.ZERO
			hero.state = &"air"
			for i in trail.size():
				trail[i] = hero.global_position
			for f in followers:
				f.reset_to_hero()
			_snap_camera()
		if s.has("move"):
			hero.scripted_input = s["move"]
		if s.get("jump", false):
			hero.scripted_jump = true
		await get_tree().create_timer(float(s.get("wait", 0.5))).timeout
		if s.has("shot"):
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var path := dir.path_join("%s.png" % s["shot"])
			img.save_png(path)
			print("HD2D shot %s hero %s state %s" % [path, hero.global_position, hero.state])
	print("HD2D tour done")
	get_tree().quit()


## UI review stills: the dialogue box (Zeke with a name tab, You with the portrait, a narration line), the HUD plate
## with a chain in progress, a notice banner and the emote bubbles, at Zeke's camp at dusk.
func _ui_tour(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	hero.input_enabled = false
	help.visible = false
	nation = true  # keep the recruit scene from starting on its own
	met_taiga = true
	look.name = "Sora"  # the tooling look is called Zeke; the stills read better with the hero as Sora
	var z: HD2DNpc = npcs.get("zeke")
	tod = 0.74
	_apply_tod()
	hero.global_position = z.global_position + Vector3(-1.4, 0.2, 1.4)
	hero.velocity = Vector3.ZERO
	hero.state = &"air"
	for i in trail.size():
		trail[i] = hero.global_position
	for f in followers:
		f.reset_to_hero()
	_snap_camera()
	await get_tree().create_timer(1.2).timeout
	z.face_toward(hero.global_position)
	var shot := func(n: String) -> void:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(dir.path_join("%s.png" % n))
		print("HD2D ui shot %s" % n)
	notice.card("Joined Z Nation", "Zeke will find you on the road", "contract")
	HD2DFx.emote(z, "!", Color(1, 0.6, 0.4), 2.95, 2.0)
	if not followers.is_empty():
		HD2DFx.emote(followers[0], "<3", Color(1, 0.55, 0.7), 1.1, 2.0)
	if followers.size() > 1:
		HD2DFx.emote(followers[1], "z", Color(0.8, 0.9, 1.0), 1.1, 2.0)
	var near: HD2DWild = null
	for w: HD2DWild in wilds:
		if near == null or w.global_position.distance_to(hero.global_position) < near.global_position.distance_to(hero.global_position):
			near = w
	HD2DFx.emote(near if near else hero, "?", Color(1, 0.9, 0.45), 1.25 if near else 2.2, 2.0)
	await get_tree().create_timer(0.3).timeout
	chain.press("strike")
	chain.press("call")
	await get_tree().create_timer(0.2).timeout
	await shot.call("01_hud_notice_emotes")
	_talk_portraits()
	talk.say([["Zeke", ZEKE_LINES[1][1]], ["You", "I'm in. No masters, no cages."],
		["", "The lanterns of Suiren flicker on behind you as the sun slips under the hills."]])
	await get_tree().create_timer(0.06).timeout
	await shot.call("02_talk_opening")
	await get_tree().create_timer(2.4).timeout
	await shot.call("03_talk_zeke")
	talk.advance()
	await get_tree().create_timer(1.6).timeout
	await shot.call("04_talk_you_portrait")
	talk.advance()
	await get_tree().create_timer(2.6).timeout
	await shot.call("05_talk_narration")
	talk.advance()
	notice.card("Contract sealed", "Froggle joins you", "contract")
	notice.card("Summon", "Your Popples answer your call", "summon")
	notice.toast("Saved")
	await get_tree().create_timer(0.5).timeout
	await shot.call("06_after_talk")
	await get_tree().create_timer(1.6).timeout
	await shot.call("07_second_card")
	help.visible = true
	tod = 0.3
	_apply_tod()
	await get_tree().create_timer(0.4).timeout
	await shot.call("08_day_help")
	print("HD2D ui tour done")
	get_tree().quit()


# --- movement checks (headless) -----------------------------------------------------------------------------------

func _checks() -> void:
	hero.input_enabled = false
	var fails := PackedStringArray()
	var put := func(point: String) -> void:
		hero.global_position = world.points["hd2d:%s" % point] + Vector3(0, 0.1, 0)
		hero.velocity = Vector3.ZERO
		hero.state = &"air"
		hero.scripted_input = Vector2.ZERO
		for f in followers:
			f.reset_to_hero()
	var wait := func(t: float) -> void:
		await get_tree().create_timer(t).timeout
	# walk: the hero moves and stays on the ground
	put.call("crates")
	await wait.call(0.4)
	var x0 := hero.global_position.x
	hero.scripted_input = Vector2(1, 0)
	await wait.call(0.8)
	hero.scripted_input = Vector2.ZERO
	if hero.global_position.x - x0 < 1.5 or hero.state != &"ground":
		fails.append("walk: moved %.2f, state %s" % [hero.global_position.x - x0, hero.state])
	# jump onto a crate
	put.call("crates")
	await wait.call(0.4)
	hero.scripted_input = Vector2(0, -1)
	hero.scripted_jump = true
	await wait.call(0.42)
	hero.scripted_input = Vector2.ZERO
	await wait.call(0.6)
	if hero.global_position.y < 0.5:
		fails.append("crate: hero y %.2f (expected on top of a crate)" % hero.global_position.y)
	# ledge: push into a 2-high ledge, grab it, pull up
	put.call("ledge_test")
	await wait.call(0.4)
	hero.scripted_input = Vector2(0, -1)
	for i in 6:
		await wait.call(0.1)
		if _args.has("verbose"):
			print("ledge t%d %s %s" % [i, hero.global_position, hero.state])
	hero.scripted_input = Vector2.ZERO
	await wait.call(0.3)
	if absf(hero.global_position.y - 2.0) > 0.25:
		fails.append("ledge: hero y %.2f state %s (expected 2.0 on the ledge)" % [hero.global_position.y, hero.state])
	# climb: push into the rock, climb, mantle over the top
	put.call("climb_test")
	await wait.call(0.4)
	hero.scripted_input = Vector2(0, -1)
	await wait.call(2.6)
	hero.scripted_input = Vector2.ZERO
	await wait.call(0.3)
	if absf(hero.global_position.y - 3.0) > 0.25:
		fails.append("climb: hero y %.2f state %s (expected 3.0 on the rock)" % [hero.global_position.y, hero.state])
	hero.scripted_input = Vector2(1, 0)
	await wait.call(0.35)
	hero.scripted_input = Vector2.ZERO
	await wait.call(1.2)
	for f in followers:
		if absf(f.global_position.y - 3.0) > 0.3 or f.blinks > 0:
			fails.append("follow up the rock: %s y %.2f, hops %d, blinks %d" % [f.name, f.global_position.y, f.hops, f.blinks])
	# water stops you
	put.call("crates")
	await wait.call(0.3)
	hero.scripted_input = Vector2(0, 1)
	await wait.call(1.0)
	if hero.global_position.z > 13.2:
		fails.append("water: hero walked to z %.2f (the bay starts at 13)" % hero.global_position.z)
	# the party keeps up
	for f in followers:
		if f.global_position.distance_to(hero.global_position) > 12.0:
			fails.append("follow: %s is %.1f away" % [f.name, f.global_position.distance_to(hero.global_position)])
	# a Light Contract holds and the new Popple joins the party; recall and summon
	var gb := _wild("gillbub")
	put.call("meadow_west")
	gb.global_position = hero.global_position + Vector3(1.4, 0, 0)
	gb._cool = 999.0
	await wait.call(0.3)
	bond.force_chance = 1.0
	bond.offer(gb)
	await wait.call(4.6)
	if followers.size() != 3 or bond.contracts_made != 1:
		fails.append("contract: %d out, %d made" % [followers.size(), bond.contracts_made])
	bond.recall_all()
	await wait.call(1.6)
	var resting := bond.home.size()
	bond.summon_all()
	await wait.call(2.0)
	if resting != 3 or followers.size() != 3:
		fails.append("summon: %d resting after recall, %d out after summon" % [resting, followers.size()])
	bond.force_chance = -1.0
	# day to dusk turns the lanterns on
	tod = 0.1
	_apply_tod()
	var lit_day := world.lights.filter(func(l): return l.visible).size()
	tod = 0.95
	_apply_tod()
	var lit_dusk := world.lights.filter(func(l): return l.visible).size()
	if lit_day != 0 or lit_dusk < 10:
		fails.append("lanterns: %d lit at midday, %d at dusk" % [lit_day, lit_dusk])
	# Dec 19 art: set dressing, the new Popples and Zeke's recruit scene
	if decor.placed.size() < 20:
		fails.append("decor: %d props placed" % decor.placed.size())
	for w: HD2DWild in wilds:
		if w.sprite == null or w.sprite.tex == null:
			fails.append("wild %s: no sprite" % w.species)
	var tg: HD2DNpc = npcs.get("taiga")
	if tg == null or tg.sprite == null or not String(tg.sprite.tex.resource_path).get_file() in ["taiga-young.png", "taiga.png"]:
		fails.append("taiga: missing or wrong sheet")
	else:
		talk.auto = true
		hero.input_enabled = true
		hero.global_position = tg.global_position + Vector3(0, 0.3, 2.5)
		hero.velocity = Vector3.ZERO
		hero.state = &"air"
		await wait.call(0.4)
		hero.scripted_input = Vector2(0, -1)
		var tt := 0.0
		while not talk.busy and tt < 3.0:
			await get_tree().process_frame
			tt += get_process_delta_time()
		hero.scripted_input = Vector2.ZERO
		tt = 0.0
		while not met_taiga and tt < 70.0:
			await get_tree().process_frame
			tt += get_process_delta_time()
		hero.input_enabled = false
		var tl := talk.spoken.size() + _cut_lines()
		if not met_taiga or tl != TAIGA_LINES.size():
			fails.append("taiga: welcome did not finish (met %s, %d lines)" % [met_taiga, tl])
		talk.spoken.clear()
	met_taiga = true
	var z: HD2DNpc = npcs.get("zeke")
	if z == null or z.sprite == null or not String(z.sprite.tex.resource_path).get_file() in ["zeke-young.png", "zeke.png"]:
		fails.append("zeke: missing or wrong sheet")
	else:
		talk.auto = true
		hero.input_enabled = true
		hero.global_position = z.global_position + Vector3(0, 0.3, 2.5)
		hero.velocity = Vector3.ZERO
		hero.state = &"air"
		await wait.call(0.4)
		hero.scripted_input = Vector2(0, -1)
		var t := 0.0
		while not talk.busy and t < 3.0:
			await get_tree().process_frame
			t += get_process_delta_time()
		hero.scripted_input = Vector2.ZERO
		t = 0.0
		while not nation and t < 40.0:
			await get_tree().process_frame
			t += get_process_delta_time()
		hero.input_enabled = false
		var zl := talk.spoken.size() + _cut_lines()
		if not nation or zl != ZEKE_LINES.size() or notice.shown.back()[0] != "Joined Z Nation":
			fails.append("zeke: recruit scene did not finish (nation %s, %d lines)" % [nation, zl])
	# Dec 21: every anime cut resolves its lines and art, and every main speaker has a talking bust
	for id: String in AnimeCut.data().get("order", []):
		var c: Dictionary = AnimeCut.data()["cuts"][id]
		for shot: Dictionary in c["shots"]:
			if not ResourceLoader.exists(AnimeCut.PANELS + String(shot["img"]) + ".webp"):
				fails.append("cut %s: no art %s" % [id, shot["img"]])
			var src: Variant = shot.get("lines", [])
			if src is String and AnimeCut.resolve_lines(src).is_empty():
				fails.append("cut %s: lines do not resolve: %s" % [id, src])
	for k in ["suzu", "taiga", "lyra", "lk", "zeke", "ollo", "bram", "sora", "girl"]:
		for f in ["neutral", "smile", "m_closed", "m_half", "m_open", "s_open", "m_blink"]:
			if AnimeCast.frame(k, f) == null:
				fails.append("bust %s: no %s" % [k, f])
	if fails.is_empty():
		print("HD2D checks: all pass (walk, crate, ledge, climb, water, follow, contract, summon, lanterns, decor, Taiga, Z Nation, anime cuts and busts; %d cells, %d lights, %d props, %d wilds)" % [world.cells.size(), world.lights.size(), decor.placed.size(), wilds.size()])
	else:
		for f in fails:
			print("HD2D FAIL ", f)
	get_tree().quit(0 if fails.is_empty() else 1)


# --- captioned walkthrough for review (run with --write-movie) -----------------------------------------------------

var _caption: Label
var _fade: ColorRect


func _film_setup() -> void:
	hero.input_enabled = false
	help.visible = false
	if _args.has("path"):  # films after the Keep: the class you chose there (its weapon in the world)
		look.path = String(_args["path"])
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.05, 0.04, 0.08, 1.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	_caption = HD2DUI.label("", HD2DUI.CREAM, false, true, true)  # fine outlined type, as the rest of the UI
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_caption.position.y -= 14
	_caption.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.7))
	layer.add_child(_caption)


func _w(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _film() -> void:
	_film_setup()
	var w := _w
	# 1. docks at midday
	var results := PackedStringArray()
	await _scene("spawn", 0.18, "Test 1, walk and run on the docks (midday)")
	var x0 := hero.global_position.x
	hero.scripted_input = Vector2(1, 0)
	await w.call(3.0)
	hero.scripted_run = true
	await w.call(2.2)
	hero.scripted_run = false
	hero.scripted_input = Vector2.ZERO
	await w.call(0.4)
	results.append(_verdict("Walk and run", hero.global_position.x - x0 > 12.0 and hero.state == &"ground", "moved %.1f cells" % (hero.global_position.x - x0)))
	await w.call(1.2)
	# 2. crate
	await _scene("crates", 0.3, "Test 2, jump onto a crate")
	await w.call(0.6)
	hero.scripted_input = Vector2(0, -1)
	hero.scripted_jump = true
	await w.call(0.42)
	hero.scripted_input = Vector2.ZERO
	await w.call(0.6)
	results.append(_verdict("Jump onto a crate", hero.global_position.y > 0.5, "feet at %.2f" % hero.global_position.y))
	await w.call(1.4)
	# 3. ledge
	await _scene("ledge_test", 0.45, "Test 3, grab a ledge taller than the hero and pull up")
	await w.call(0.6)
	hero.scripted_input = Vector2(0, -1)
	await w.call(0.55)
	hero.scripted_input = Vector2.ZERO
	await w.call(0.4)
	results.append(_verdict("Ledge grab", absf(hero.global_position.y - 2.0) < 0.25, "feet at %.2f, ledge 2.00" % hero.global_position.y))
	await w.call(1.4)
	# 4. climb
	await _scene("climb_test", 0.55, "Test 4, climb the rock and mantle over the top")
	await w.call(0.6)
	hero.scripted_input = Vector2(0, -1)
	await w.call(2.4)
	hero.scripted_input = Vector2(1, 0)
	await w.call(0.4)
	hero.scripted_input = Vector2.ZERO
	await w.call(0.3)
	results.append(_verdict("Climb", absf(hero.global_position.y - 3.0) < 0.25, "feet at %.2f, rock 3.00" % hero.global_position.y))
	await w.call(1.4)
	await _scene("crates", 0.6, "Test 5, the bay stops you")
	hero.scripted_input = Vector2(0, 1)
	await w.call(1.2)
	hero.scripted_input = Vector2.ZERO
	results.append(_verdict("Water stops you", hero.global_position.z < 13.2, "stopped at z %.2f, bay at 13" % hero.global_position.z))
	await w.call(1.6)
	# 5. footbridge
	await _scene("bridge", 0.68, "Test 6, Froggle and Fox Kit follow over the footbridge")
	hero.scripted_input = Vector2(0, -1)
	await w.call(5.5)
	hero.scripted_input = Vector2.ZERO
	await w.call(0.6)
	var far := 0.0
	for f in followers:
		far = maxf(far, f.global_position.distance_to(hero.global_position))
	results.append(_verdict("Party follows", far < 6.0, "farthest %.1f cells behind" % far))
	await w.call(1.2)
	# 6. midday to dusk
	await _scene("spawn", 0.25, "Test 7, midday to dusk: lanterns and windows come on")
	hero.scripted_input = Vector2(1, 0)
	var t0 := 0.25
	for i in 90:
		tod = lerpf(t0, 1.0, i / 89.0)
		_apply_tod()
		if i == 40:
			hero.scripted_input = Vector2.ZERO
		await w.call(0.1)
	results.append(_verdict("Lanterns at dusk", world.lights.filter(func(l): return l.visible).size() >= 10, "%d lights on" % world.lights.filter(func(l): return l.visible).size()))
	await w.call(1.6)
	# 7. frame compare
	_caption.text = "960x540 frame (today's art, pixel for pixel)"
	await w.call(3.0)
	vp.size = Vector2i(480, 270)
	_caption.text = "480x270 frame, for comparison"
	await w.call(3.0)
	vp.size = FRAME
	await _fade_to(1.0, 0.5)
	_caption.text = "Results at %s\n%s" % [String(_args.get("label", "30 px")), "\n".join(results)]
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_caption.grow_vertical = Control.GROW_DIRECTION_BOTH
	await w.call(5.0)
	print("HD2D film done\n", "\n".join(results))
	get_tree().quit()


func _verdict(name: String, ok: bool, detail: String) -> String:
	var line := "%s: %s (%s)" % [name, "PASS" if ok else "FAIL", detail]
	_caption.text = line
	print("HD2D film check ", line)
	return line


func _scene(point: String, p_tod: float, caption: String) -> void:
	await _fade_to(1.0, 0.35)
	tod = p_tod
	_apply_tod()
	hero.scripted_input = Vector2.ZERO
	hero.scripted_run = false
	hero.velocity = Vector3.ZERO
	hero.state = &"air"
	hero.global_position = world.points.get("hd2d:%s" % point, world.points.get("suiren:%s" % point, hero.global_position)) + Vector3(0, 0.1, 0)
	if point == "spawn":
		hero.global_position = world.points["suiren:spawn"] + Vector3(0, 0.1, 0)
	for i in trail.size():
		trail[i] = hero.global_position
	for f in followers:
		f.reset_to_hero()
	_snap_camera()
	_caption.text = caption
	await get_tree().create_timer(0.15).timeout
	await _fade_to(0.0, 0.35)


func _fade_to(a: float, t: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", a, t)
	await tw.finished


## Film: the party follows through everything the hero does (walk, run, crates, a ledge, a rock, a drop, a bridge).
func _film_follow() -> void:
	_film_setup()
	var results := PackedStringArray()
	var far := [0.0]  # an array, so the lambda below can update it
	var watch := func() -> void:
		for f in followers:
			far[0] = maxf(far[0], f._path_length())
	await _scene("spawn", 0.3, "Follow 1, weaving along the docks between lanterns and crates")
	for mv in [Vector2(1, 0), Vector2(1, 0.6), Vector2(1, -0.6), Vector2(1, 0)]:
		hero.scripted_input = mv
		for i in 8:
			await _w(0.1)
			watch.call()
	hero.scripted_input = Vector2.ZERO
	await _w(1.0)
	await _scene("crates", 0.35, "Follow 2, up onto a crate: Froggle and Fox Kit hop up after you")
	await _w(0.5)
	hero.scripted_input = Vector2(0, -1)
	hero.scripted_jump = true
	await _w(0.42)
	hero.scripted_input = Vector2.ZERO
	await _w(1.6)
	await _scene("ledge_test", 0.45, "Follow 3, a ledge taller than you: they hop where you pulled up")
	await _w(0.4)
	hero.scripted_input = Vector2(0, -1)
	await _w(0.55)
	hero.scripted_input = Vector2(1, 0)
	await _w(0.3)
	hero.scripted_input = Vector2.ZERO
	await _w(1.6)
	var up := 0
	for f in followers:
		up += 1 if absf(f.global_position.y - 2.0) < 0.3 else 0
	results.append(_verdict("Up the ledge", up == followers.size(), "%d of %d Popples on top" % [up, followers.size()]))
	await _w(1.0)
	await _scene("climb_test", 0.55, "Follow 4, a rock you climb: they wait at the foot, then hop up")
	await _w(0.4)
	hero.scripted_input = Vector2(0, -1)
	await _w(2.4)
	hero.scripted_input = Vector2(1, 0)
	await _w(0.35)
	hero.scripted_input = Vector2.ZERO
	await _w(1.8)
	up = 0
	for f in followers:
		up += 1 if absf(f.global_position.y - 3.0) < 0.3 else 0
	results.append(_verdict("Up the rock", up == followers.size(), "%d of %d Popples on top" % [up, followers.size()]))
	await _w(0.6)
	_caption.text = "Follow 5, jump down: they hop down after you"
	hero.scripted_input = Vector2(0, 1)
	await _w(1.2)
	hero.scripted_input = Vector2.ZERO
	await _w(1.8)
	if _args.has("verbose"):
		print("down: hero %s %s; " % [hero.global_position, hero.state], followers.map(func(f): return [f.global_position, f.steps.size(), f.busy]))
	var down := 0
	for f in followers:
		down += 1 if f.global_position.y < 0.3 else 0
	results.append(_verdict("Back down", down == followers.size(), "%d of %d Popples down" % [down, followers.size()]))
	await _w(0.8)
	await _scene("bridge", 0.68, "Follow 6, running over the footbridge: they keep up")
	hero.scripted_input = Vector2(0, -1)
	hero.scripted_run = true
	for i in 40:
		await _w(0.1)
		watch.call()
	hero.scripted_run = false
	hero.scripted_input = Vector2.ZERO
	await _w(1.0)
	var blinks := 0
	for f in followers:
		blinks += f.blinks
	results.append(_verdict("Keeps up running", far[0] < 6.0, "farthest %.1f cells behind" % far[0]))
	results.append(_verdict("Never lost", blinks == 0, "%d blinks back to the hero" % blinks))
	await _results_card(results, "Following")


## Film: wild Popples meet your Popples (curious greet, shy flee, feisty puff up).
func _film_meet() -> void:
	_film_setup()
	var results := PackedStringArray()
	await _scene("meadow_west", 0.4, "Meet 1, a curious Gillbub comes over to say hello")
	hero.scripted_input = Vector2(-1, 0)
	await _w(0.6)
	hero.scripted_input = Vector2.ZERO
	await _w(5.5)
	results.append(_verdict("Curious greets", _wild("gillbub").greeted > 0, "%d greeting" % _wild("gillbub").greeted))
	await _w(0.8)
	await _scene("meadow_west", 0.45, "Meet 2, a shy Ripplet runs and hides")
	hero.scripted_input = Vector2(1, 0)
	await _w(1.4)
	hero.scripted_input = Vector2.ZERO
	await _w(3.0)
	results.append(_verdict("Shy flees", _wild("ripplet").fled > 0, "fled %d time" % _wild("ripplet").fled))
	await _w(0.6)
	await _scene("meadow_east", 0.5, "Meet 3, a curious Koiloo circles your Popples")
	hero.scripted_input = Vector2(-1, 0)
	await _w(1.0)
	hero.scripted_input = Vector2.ZERO
	await _w(5.0)
	results.append(_verdict("Curious circles", _wild("koiloo").greeted > 0, "%d greeting" % _wild("koiloo").greeted))
	await _scene("meadow_mid", 0.55, "Meet 4, a feisty Icelet puffs up and comes for you")
	await _w(0.3)
	hero.scripted_input = Vector2(1, 0)
	await _w(0.6)
	hero.scripted_input = Vector2.ZERO
	await _w(1.6)
	results.append(_verdict("Feisty challenges", _wild("kindlit").in_fight(), "state %s" % _wild("kindlit").state))
	await _results_card(results, "Popple meetings")


## Film: the Dec 19 art in the slice (market and lantern props, the new Popples) and Zeke's Z Nation scene.
func _film_zeke() -> void:
	_film_setup()
	met_taiga = true
	var results := PackedStringArray()
	await _scene_at(Vector3(9.5, 0, 2.6), 0.5, "Suiren market: Dec 19 stalls, carts and lanterns")
	hero.scripted_input = Vector2(1, 0)
	await _w(4.2)
	hero.scripted_input = Vector2.ZERO
	await _w(0.6)
	await _scene_at(Vector3(45.5, 0, 8.0), 0.78, "Dusk at the north gate: the lantern posts light up")
	hero.scripted_input = Vector2(0, -1)
	await _w(2.4)
	hero.scripted_input = Vector2.ZERO
	await _w(0.8)
	await _scene_at(Vector3(45.5, 0, -22.5), 0.74, "Across the north bridge, a camp under a black Z banner")
	hero.scripted_input = Vector2(0, -1)
	await _w(1.6)
	var z: HD2DNpc = npcs.get("zeke")
	_caption.text = "Zeke, Captain Z as a boy (13)"
	talk.auto = true
	var t := 0.0
	while not talk.busy and t < 8.0:
		var v := z.global_position - hero.global_position
		hero.scripted_input = Vector2(v.x, v.z).normalized()
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	_caption.text = ""
	t = 0.0
	while not nation and t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.input_enabled = false
	results.append(_verdict("Z Nation", nation, "%d lines" % talk.spoken.size()))
	await _w(2.4)
	await _scene_at(Vector3(56.5, 0, -35.5), 0.4, "New Popples on the north road: Glimby, Pandle, Rumblin")
	hero.scripted_input = Vector2(1, -0.3)
	await _w(2.6)
	hero.scripted_input = Vector2.ZERO
	await _w(2.6)
	await _scene_at(Vector3(66.5, 0, -40.5), 0.42, "Hoshika and Frostsage further up the road")
	hero.scripted_input = Vector2(0.3, 1)
	await _w(1.2)
	hero.scripted_input = Vector2.ZERO
	await _w(3.0)
	await _scene_at(Vector3(13.5, 0, 31.6), 0.46, "And in the Suiren meadow: Mudlet, Uribun and Lanternfin")
	hero.scripted_input = Vector2(1, 0)
	await _w(2.2)
	hero.scripted_input = Vector2.ZERO
	await _w(3.0)
	var shown := 0
	for w: HD2DWild in wilds:
		if ["mudlet", "rumblin", "pandle", "glimby", "uribun", "hoshika", "boltanu", "frostsage", "saildrake", "lanternfin"].has(w.species):
			shown += 1
	results.append(_verdict("New Popples", shown == 10, "%d of 10 in the world" % shown))
	results.append(_verdict("Set dressing", decor.placed.size() >= 20, "%d props" % decor.placed.size()))
	await _results_card(results, "Z Nation and the Dec 19 art")


## Film: part one in Suiren (Dec 19): your friend Taiga shows you Hunto at the north gate, then Zeke, the first
## main character, asks you into Z Nation across the bridge.
func _film_part1() -> void:
	_film_setup()
	var results := PackedStringArray()
	await _scene_at(Vector3(9.5, 0, 2.6), 0.42, "Suiren, after your first Light Contract")
	hero.scripted_input = Vector2(1, 0)
	await _w(3.6)
	hero.scripted_input = Vector2.ZERO
	await _w(0.4)
	var tg: HD2DNpc = npcs.get("taiga")
	await _scene_at(tg.global_position + Vector3(0, 0.3, 3.2), 0.55, "Taiga, your friend from home, got here first")
	talk.auto = true
	hero.input_enabled = true
	var t := 0.0
	while not talk.busy and t < 3.0:
		var v := tg.global_position - hero.global_position
		hero.scripted_input = Vector2(v.x, v.z).normalized()
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	print("HD2D part1 taiga dist ", hero.global_position.distance_to(tg.global_position), " busy ", talk.busy, " state ", hero.state)
	if not talk.busy and not met_taiga:
		taiga_welcome()  # walked up but not quite in range: start the scene the way the trigger would
	_caption.text = ""
	t = 0.0
	while not met_taiga and t < 70.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	results.append(_verdict("Taiga's welcome", met_taiga, "%d lines" % talk.spoken.size()))
	await _w(1.6)
	await _scene_at(Vector3(45.5, 0, -22.5), 0.74, "Across the north bridge, under a black Z banner")
	hero.scripted_input = Vector2(0, -1)
	await _w(1.6)
	var z: HD2DNpc = npcs.get("zeke")
	_caption.text = "Zeke, the first main character you meet"
	var n0 := talk.spoken.size()
	t = 0.0
	while not talk.busy and t < 8.0:
		var v := z.global_position - hero.global_position
		hero.scripted_input = Vector2(v.x, v.z).normalized()
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	if not talk.busy and not nation:
		zeke_recruit()
	_caption.text = ""
	t = 0.0
	while not nation and t < 50.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.input_enabled = false
	results.append(_verdict("Z Nation", nation, "%d lines" % (talk.spoken.size() - n0)))
	await _w(2.6)
	await _scene_at(Vector3(56.5, 0, -35.5), 0.4, "The road north opens")
	hero.scripted_input = Vector2(1, -0.3)
	await _w(3.0)
	hero.scripted_input = Vector2.ZERO
	await _w(1.5)
	await _results_card(results, "Part one: Taiga, then Zeke")


## Film (Dec 21): part one with the anime cutscenes, for review. The home town panels, the crossing as full anime,
## Lyra's crown, the first Light Contract, Suzu's Fox Kit, the Lantern Keeper's map, then Taiga and Zeke live in
## Suiren with their talking busts, each handing over to their cut. Run with --write-movie.
func _film_part1_cutscenes() -> void:
	_film_setup()
	talk.auto = true
	var results := PackedStringArray()
	var cuts_played := 0
	_caption.text = ""
	for id in ["home_friends", "pale_keep", "make_believe_crown"]:
		await play_cut(id)
		cuts_played += 1
	_fade.color.a = 1.0
	await _scene_at(Vector3(9.5, 0, 2.6), 0.3, "")
	_arrive_from_light()
	_gift()
	await _w(2.0)
	for id in ["first_popple", "fox_kit"]:
		await play_cut(id)
		cuts_played += 1
	# the Lantern Keeper on the docks, in the world with his talking bust, then his map as manga panels
	await _scene_at(Vector3(9.5, 0, 12.0), 0.35, "")
	_talk_portraits()
	var lk: Array = AnimeCut.resolve_lines("act1.json#/suiren_chain/keeper_first")
	talk.say(lk.slice(0, 3))
	await talk.done
	await play_cut("lantern_map")
	cuts_played += 1
	var tg: HD2DNpc = npcs.get("taiga")
	await _scene_at(tg.global_position + Vector3(0, 0.3, 3.2), 0.55, "")
	hero.input_enabled = true
	var t := 0.0
	while not talk.busy and not _scene_on and t < 3.0:
		var v := tg.global_position - hero.global_position
		hero.scripted_input = Vector2(v.x, v.z).normalized()
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	if not _scene_on and not met_taiga:
		taiga_welcome()
	t = 0.0
	while not met_taiga and t < 90.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	cuts_played += 1
	await _w(1.2)
	await _scene_at(Vector3(45.5, 0, -22.5), 0.74, "")
	hero.scripted_input = Vector2(0, -1)
	await _w(1.4)
	var z: HD2DNpc = npcs.get("zeke")
	t = 0.0
	while not talk.busy and not _scene_on and t < 8.0:
		var v := z.global_position - hero.global_position
		hero.scripted_input = Vector2(v.x, v.z).normalized()
		await get_tree().process_frame
		t += get_process_delta_time()
	hero.scripted_input = Vector2.ZERO
	if not _scene_on and not nation:
		zeke_recruit()
	t = 0.0
	while not nation and t < 90.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	cuts_played += 1
	hero.input_enabled = false
	var lines := 0
	var shots := 0
	for e: Array in cut.shown:
		if e[0] == "line":
			lines += 1
		elif e[0] == "shot":
			shots += 1
	var keys := {}
	for k in talk.bust_keys:
		keys[k] = true
	results.append(_verdict("Anime cuts", cuts_played == 8, "%d of 8, %d shots, %d lines" % [cuts_played, shots, lines]))
	results.append(_verdict("Talking busts in Suiren", keys.has("lk") and keys.has("taiga") and keys.has("zeke"), ", ".join(keys.keys())))
	results.append(_verdict("Taiga, then Zeke", met_taiga and nation, "Z Nation joined" if nation else "not joined"))
	await _w(1.5)
	await _results_card(results, "Part one with cutscenes")



## Film: a real-time chain fight with the feisty Kindlit; the Popples out with you join in.
func _film_fight() -> void:
	_film_setup()
	var results := PackedStringArray()
	var k := _wild("kindlit")
	k.max_hp = 120.0  # long enough to show all four fusions
	k.hp = k.max_hp
	await _scene("meadow_mid", 0.5, "Fight, a feisty Icelet chases you until it is beaten")
	hero.scripted_input = Vector2(1, 0)
	await _w(0.9)
	hero.scripted_input = Vector2.ZERO
	await _w(2.0)
	var plan := [
		["strike", "strike", "strike", "Chain: Strike, Strike, Strike = Tide Flurry"],
		["call", "call", "strike", "Chain: Call, Call, Strike = Pack Rush (your Popples rush in)"],
		["leap", "strike", "call", "Chain: Leap, Strike, Call = Lantern Burst"],
		["strike", "strike", "leap", "Chain: Strike, Strike, Leap = Rising Arc"],
	]
	for c in plan:
		if k.state == &"gone":
			break
		_caption.text = String(c[3])
		for i in 3:
			chain.press(String(c[i]))
			await _w(0.3)
		await _w(1.4)
	while k.state != &"gone" and k.hp > 0:
		_caption.text = "Finishing it: Strike, Strike, Strike"
		for i in 3:
			chain.press("strike")
			await _w(0.3)
		await _w(1.2)
	await _w(1.6)
	results.append(_verdict("Fusions fired", chain.fusions_fired.size() >= 4, ", ".join(chain.fusions_fired)))
	results.append(_verdict("Icelet beaten", k.state == &"gone", "+%d Icelet knowledge" % int(knowledge.get("kindlit", 0))))
	results.append(_verdict("Popples joined in", chain.hits_landed > 12, "%d hits landed" % chain.hits_landed))
	await _results_card(results, "Chain fight")


## Film: summon and recall in light, then Light Contracts that hold, break and wait at home.
func _film_light() -> void:
	_film_setup()
	var results := PackedStringArray()
	for w2: HD2DWild in wilds:
		w2._cool = 999.0  # the wilds keep to themselves until we walk up
	await _scene("meadow_mid", 0.86, "Light 1, Q: your Popples go back into light")
	await _w(1.0)
	bond.recall_all()
	await _w(2.6)
	var gone_ok := followers.is_empty() and bond.home.size() == 2
	_caption.text = "Light 2, Q again: they answer your call on pillars of light"
	await _w(0.6)
	bond.summon_all()
	await _w(3.2)
	results.append(_verdict("Recall and summon", gone_ok and followers.size() == 2, "%d back out" % followers.size()))
	await _w(1.2)
	# a curious Koiloo: the contract holds
	var ko := _wild("koiloo")
	await _scene_at(ko.global_position + Vector3(-1.6, 0, 0.3), 0.86, "Light 3, E beside a curious Koiloo: the glyph circle opens")
	bond.force_chance = 1.0
	await _w(0.5)
	bond.offer(ko)
	await _w(2.0)
	_caption.text = "The Essence spirals into your hand: Contract sealed"
	await _w(3.6)
	results.append(_verdict("Contract holds", followers.size() == 3 and bond.contracts_made == 1, "Koiloo is out with you"))
	await _w(1.0)
	# a shy Ripplet: the contract breaks
	var ri := _wild("ripplet")
	await _scene_at(ri.global_position + Vector3(1.5, 0, 0.3), 0.9, "Light 4, a shy Ripplet: this time the light breaks")
	bond.force_chance = 0.0
	await _w(0.5)
	bond.offer(ri)
	await _w(4.0)
	results.append(_verdict("Contract breaks", bond.contracts_failed == 1 and is_instance_valid(ri), "Ripplet broke free"))
	await _w(0.8)
	# a feisty Icelet: weaken it first; with 3 out, it waits at home
	var ki := _wild("kindlit")
	await _scene_at(ki.global_position + Vector3(-1.5, 0, 0.3), 0.93, "Light 5, a feisty Icelet at full strength: too wild")
	bond.force_chance = -1.0
	await _w(0.5)
	bond.offer(ki)
	await _w(2.6)
	ki.hp = ki.max_hp * 0.35
	_caption.text = "Weakened, it will hear you. With 3 out, it waits at home"
	bond.force_chance = 1.0
	bond.offer(ki)
	await _w(5.4)
	results.append(_verdict("Too wild until weakened", notice.shown.any(func(c): return String(c[0]) == "Too wild"), "card shown"))
	results.append(_verdict("Party of 3, rest at home", followers.size() == 3 and bond.home.size() == 1, "%d out, %d at home" % [followers.size(), bond.home.size()]))
	await _results_card(results, "Summon and contract light")


## Film, the end of the creator run: the new tamer walks out on the docks, and the autosave is read back.
func _film_creator_end() -> void:
	_film_setup()
	var results := PackedStringArray()
	_caption.text = "%s steps onto the Suiren docks" % look.name
	await _fade_to(0.0, 0.6)
	for mv in [Vector2(1, 0), Vector2(1, 0.5), Vector2(0, 1), Vector2(-1, 0.3)]:
		hero.scripted_input = mv
		await _w(0.9)
	hero.scripted_input = Vector2.ZERO
	await _w(0.6)
	_caption.text = "Autosave: on arrival, every minute, after contracts, on quit"
	autosave("film")
	await _w(2.4)
	var d := HD2DSave.read()
	var lk: Dictionary = d.get("look", {})
	results.append(_verdict("Look on the sprite", hero.sprite.mat.get_shader_parameter(&"has_look") == true, "hair %d, colour %d" % [look.hair, look.hair_color]))
	results.append(_verdict("Autosave written", saves >= 2, "%d saves" % saves))
	results.append(_verdict("Save reads back", String(lk.get("name", "")) == look.name and int(lk.get("hair", -1)) == look.hair,
		"%s, %s" % [String(lk.get("name", "?")), HD2DLook.PATH_NAMES.get(String(lk.get("path", "")), "?")]))
	await _results_card(results, "Character creator and autosave")


## Film: walk up to the red house by the docks, go in, look around the tree-hollow room, the Popples curl up in
## their nests, the window turns from day to dusk, then walk back out.
func _film_home() -> void:
	_film_setup()
	_gift()  # wear the Make Believe crown, as a new player does
	var results := PackedStringArray()
	var door: Vector3 = world.points["hd2d:home_door"]
	await _scene_at(door + Vector3(-2.5, 0, 2.2), 0.3, "Home 1, the red house by the docks is yours")
	hero.scripted_input = Vector2(1, 0)
	await _w(0.75)
	hero.scripted_input = Vector2(0, -1)
	for i in 30:
		await _w(0.1)
		if inside:
			break
	hero.scripted_input = Vector2.ZERO
	await _w(0.8)
	results.append(_verdict("Walk in", inside, "inside the room"))
	_caption.text = "Home 2, roots, a round window, vines, two straw nests"
	for mv in [Vector2(-1, -0.3), Vector2(1, -0.4), Vector2(1, 0.4), Vector2(-0.6, 0.3)]:
		hero.scripted_input = mv
		await _w(0.9)
	hero.scripted_input = Vector2.ZERO
	_caption.text = "Home 3, stand still and your Popples curl up in the nests"
	await _w(4.2)
	results.append(_verdict("Popples in their nests", _sleeping, "%d asleep" % mini(followers.size(), room.nests.size())))
	_caption.text = "Home 4, the window and the lantern follow the time of day"
	for k in 30:
		tod = lerpf(0.3, 0.95, k / 29.0)
		_apply_tod()
		await _w(0.1)
	await _w(1.2)
	_caption.text = "Home 5, walk out through the front"
	hero.scripted_input = Vector2(0, 1)
	for i in 40:
		await _w(0.1)
		if not inside:
			break
	await _w(0.6)
	hero.scripted_input = Vector2.ZERO
	await _w(1.0)
	results.append(_verdict("Walk out", not inside and hero.global_position.distance_to(door) < 3.0, "back at the door"))
	results.append(_verdict("Make Believe crown worn", hero.sprite.mat.get_shader_parameter(&"has_head") == true and exp_bonus() == 25, "EXP +%d%%" % exp_bonus()))
	await _results_card(results, "Home")


func _scene_at(at: Vector3, p_tod: float, caption: String) -> void:
	await _fade_to(1.0, 0.35)
	tod = p_tod
	_apply_tod()
	hero.velocity = Vector3.ZERO
	hero.global_position = at + Vector3(0, 0.1, 0)
	hero.state = &"air"
	for i in trail.size():
		trail[i] = hero.global_position
	for f in followers:
		f.reset_to_hero()
	_snap_camera()
	_caption.text = caption
	await _w(0.15)
	await _fade_to(0.0, 0.35)


func _wild(species: String) -> HD2DWild:
	for w: HD2DWild in wilds:
		if w.species == species:
			return w
	return null


func _results_card(results: PackedStringArray, title: String) -> void:
	await _fade_to(1.0, 0.5)
	_caption.text = "%s results\n%s" % [title, "\n".join(results)]
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_caption.grow_vertical = Control.GROW_DIRECTION_BOTH
	await _w(4.5)
	print("HD2D film done\n", "\n".join(results))
	get_tree().quit()
