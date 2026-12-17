extends Node3D
## Model preview: hero + three Popples on a soft field.
## Optional user args: -- --pose=<action|walk|run>  --close (hero + Froggle close-up)  --cam=<back|frog>

var hero: PP3DHero
var pops: Array[PP3DPopple] = []
var _t := 0.0
var _pose := ""
var _step := 0
var _close := false
var _cam_override := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pose="):
			_pose = a.substr(7)
		elif a == "--close":
			_close = true
		elif a.begins_with("--cam="):
			_cam_override = a.substr(6)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("8fbde6")
	sm.sky_horizon_color = Color("e6dcf2")
	sm.ground_horizon_color = Color("e6dcf2")
	sm.ground_bottom_color = Color("b9c7a8")
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_sky_contribution = 0.0
	e.ambient_light_color = Color("d8d4ee")
	e.ambient_light_energy = float(OS.get_environment("AMB") if OS.get_environment("AMB") != "" else "0.2")
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0dc")
	sun.light_energy = float(OS.get_environment("SUN") if OS.get_environment("SUN") != "" else "0.95")
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 10.0
	sun.rotation = Vector3(deg_to_rad(-52), deg_to_rad(35), 0)
	add_child(sun)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	ground.material_override = PP3DToon.mat(Color("a8d48e"), 0.0)
	add_child(ground)

	hero = PP3DHero.new()
	hero.position = Vector3(-0.75, 0, 0)
	hero.rotation.y = PI + 0.45
	add_child(hero)
	var specs := [["froggle", Vector3(-0.05, 0, 0.55)], ["foxkit", Vector3(0.45, 0, 0.25)],
		["mudlet", Vector3(1.25, 0, -0.2)]]
	for s in specs:
		var pp := PP3DPopple.new()
		add_child(pp)
		pp.build(s[0])
		pp.position = s[1]
		pp.rotation.y = PI + 0.5
		pops.append(pp)

	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.look_at_from_position(Vector3(1.4, 1.9, 3.6), Vector3(0.2, 0.55, 0.0))
	if _close:
		# Close-up on the hero + Froggle (static idle, no demo cycle).
		cam.fov = 34.0
		cam.look_at_from_position(Vector3(0.3, 1.15, 3.3), Vector3(-0.4, 0.72, 0.25))
	if _cam_override == "back":
		cam.look_at_from_position(Vector3(-2.2, 1.3, -2.2), Vector3(-0.5, 0.75, 0.2))
	elif _cam_override == "head":
		cam.fov = 22.0
		cam.look_at_from_position(Vector3(-0.3, 1.6, 0.9), Vector3(-0.72, 1.45, 0.0))
	elif _cam_override == "frog":
		cam.fov = 30.0
		cam.look_at_from_position(Vector3(0.35, 0.4, 1.25), Vector3(-0.05, 0.08, 0.55))
	cam.current = true

	if _pose == "walk":
		hero.set_move(0.4)
		for pp in pops: pp.set_move(0.4)
	elif _pose == "run":
		hero.set_move(1.0)
		for pp in pops: pp.set_move(1.0)
	elif _pose != "":
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			hero.play(_pose)
			for pp in pops: pp.play(_pose if _pose in ["attack", "hurt", "faint", "idle_look", "happy"] else "happy"))


func _process(delta: float) -> void:
	if _pose != "" or _close or _cam_override != "":
		return
	_t += delta
	# Demo cycle: idle -> attack combo -> walk -> sprint -> contract -> heavy
	var sched := [[1.0, "attack"], [1.4, "attack2"], [1.8, "attack3"], [2.6, "walk"], [4.0, "run"],
		[5.5, "stop"], [5.7, "contract"], [7.5, "heavy"], [8.5, "charge"], [9.5, "release"], [11.0, "loop"]]
	if _step < sched.size() and _t >= sched[_step][0]:
		var a: String = sched[_step][1]
		_step += 1
		match a:
			"walk":
				hero.set_move(0.35)
				for pp in pops: pp.set_move(0.35)
			"run":
				hero.set_move(1.0)
				for pp in pops: pp.set_move(1.0)
			"stop":
				hero.set_move(0.0)
				for pp in pops: pp.set_move(0.0)
				pops[1].play("idle_look")
			"loop":
				_t = 0.0
				_step = 0
			_:
				hero.play(a)
				if a == "attack":
					pops[2].play("attack")
					pops[0].play("happy")
