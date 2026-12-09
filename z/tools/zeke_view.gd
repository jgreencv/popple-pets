extends Node3D
## Turntable / pose viewer for the Godot-built Zeke.
## args: --mode=turn|front|anim  --anim=run  --dist=3.2  --quit-at=6
var mode := "turn"
var anim := ""
var dist := 3.4
var quit_at := 6.0
var t := 0.0
var cam: Camera3D
var zeke: Node3D

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="): mode = a.substr(7)
		elif a.begins_with("--anim="): anim = a.substr(7)
		elif a.begins_with("--dist="): dist = float(a.substr(7))
		elif a.begins_with("--quit-at="): quit_at = float(a.substr(10))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("c9cfd8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b8c4dc")
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	sun.light_energy = 0.85
	sun.light_color = Color("fff1dc")
	sun.shadow_enabled = true
	add_child(sun)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(8, 8)
	floor.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("8f8a80")
	floor.material_override = fm
	add_child(floor)
	zeke = ZekeBuild.new().build()
	add_child(zeke)
	if anim != "":
		var zr := ZekeRig.new()
		zr.setup(zeke)
		zr.play(anim, 0.0)
	cam = Camera3D.new()
	cam.fov = 30
	add_child(cam)
	_place()

func _place() -> void:
	var a := 0.0
	if mode == "turn":
		a = t / quit_at * TAU
	elif mode == "side":
		a = PI * 0.5
	elif mode == "q":
		a = PI * 0.22
	var h := 1.05
	var focus := Vector3(0, 0.95, 0)
	if mode == "face":
		focus = Vector3(0, 1.66, 0); h = 1.68
	cam.position = Vector3(sin(a) * dist, h, cos(a) * dist)
	cam.look_at(focus)

func _process(d: float) -> void:
	t += d
	_place()
	if t >= quit_at:
		get_tree().quit()
