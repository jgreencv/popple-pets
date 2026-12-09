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
	env.background_color = Color("aeb9c9")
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
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("6f6a62")
	floor.material_override = fm
	add_child(floor)
	zeke = ZekeBuild.new().build()
	add_child(zeke)
	if anim != "":
		var zr := ZekeRig.new()
		zr.setup(zeke)
		zr.play(anim, 0.0)
		if anim.begins_with("twin"):
			_blades(zr)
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
	elif mode == "fight":
		a = PI * 0.3 + t * 0.12
	elif mode == "runcam":
		a = PI * 0.35
	var h := 1.05
	var focus := Vector3(0, 0.95, 0)
	if mode == "fight":
		focus = Vector3(0, 0.9, minf(t / 3.0, 1.0) * 1.2)
	if mode == "face":
		focus = Vector3(0, 1.66, 0); h = 1.68
	cam.position = Vector3(sin(a) * dist, h, cos(a) * dist)
	cam.look_at(focus)

func _process(d: float) -> void:
	t += d
	_place()
	if t >= quit_at:
		get_tree().quit()


var blades: Array = []
var hits := [1.35, 1.72, 2.2, 2.28]
var hit_i := 0

func _blades(zr: ZekeRig) -> void:
	for side in ["L", "R"]:
		var ba := BoneAttachment3D.new()
		ba.bone_name = "hand." + side
		zr.skel.add_child(ba)
		var b := ZNaniteSword.new()
		b.length = 0.85
		b.grip_offset = Vector3(0, 0.06, 0.0)
		b.grip_rotation_deg = Vector3(90, 0, 0)
		b.grip = ba
		b.ring_l = ba
		b.ring_r = ba
		add_child(b)
		blades.append(b)
	get_tree().create_timer(0.12).timeout.connect(func():
		for b in blades: b.draw())

func _physics_process(_d: float) -> void:
	if hit_i < hits.size() and t >= hits[hit_i] - 0.06:
		for b in blades:
			b.swing(1.0)
		hit_i += 1
