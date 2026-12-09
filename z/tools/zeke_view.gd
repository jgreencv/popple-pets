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
var floor_m: StandardMaterial3D
var zr: ZekeRig
var shake := 0.0
var push := 0.0
var stop_frames := 0
var feet_prev := {}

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
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("8a8378")
	var nt := NoiseTexture2D.new()
	nt.width = 512; nt.height = 512; nt.seamless = true
	var fn := FastNoiseLite.new(); fn.frequency = 0.03
	nt.noise = fn
	var gr := Gradient.new(); gr.set_color(0, Color(0.78, 0.76, 0.72)); gr.set_color(1, Color(1.05, 1.03, 0.98))
	nt.color_ramp = gr
	fm.albedo_texture = nt
	fm.uv1_scale = Vector3(3, 3, 3)
	floor_m = fm
	floor.material_override = fm
	add_child(floor)
	var bp := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--outfit="): bp["outfit"] = a.substr(9)
		elif a.begins_with("--hair="): bp["hair_style"] = a.substr(7)
		elif a.begins_with("--eye="): bp["eye"] = int(a.substr(6))
		elif a.begins_with("--brow="): bp["brow"] = int(a.substr(7))
	zeke = ZekeBuild.new().build(bp)
	add_child(zeke)
	if anim != "":
		zr = ZekeRig.new()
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
	var dd := dist * (1.0 - 0.1 * push)
	cam.position = Vector3(sin(a) * dd, h, cos(a) * dd)
	cam.look_at(focus)
	if shake > 0.001:
		cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.05
		cam.rotate_object_local(Vector3.FORWARD, randf_range(-1, 1) * shake * 0.02)

func _process(d: float) -> void:
	t += d
	shake = move_toward(shake, 0.0, d * 3.5)
	push = move_toward(push, 0.0, d * 1.6)
	if stop_frames > 0:
		stop_frames -= 1
		if stop_frames == 0:
			Engine.time_scale = 1.0
	if anim in ["run", "sprint", "walk"] and floor_m:
		# the ground streams past at run speed so the in-place cycle reads as travel
		var sp: float = {"run": 6.2, "sprint": 8.6, "walk": 1.6}[anim]
		floor_m.uv1_offset.z -= d * sp / 8.0 * 3.0
		_dust()
	_place()
	if t >= quit_at:
		get_tree().quit()


var blades: Array = []
var hits := [1.30, 1.72, 2.2, 2.3]
var impacts := [[1.32, 0.8], [1.74, 0.9], [2.3, 1.4]]
var imp_i := 0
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
	if blades.size() == 2 and imp_i < impacts.size() and t >= impacts[imp_i][0]:
		_impact(impacts[imp_i][1])
		imp_i += 1


func _dust() -> void:
	# kick a puff each time a foot plants
	for side in ["L", "R"]:
		var i := zr.skel.find_bone("toe." + side)
		var p := zr.skel.to_global(zr.skel.get_bone_global_pose(i).origin)
		var was: float = feet_prev.get(side, 1.0)
		if p.y < 0.07 and was >= 0.07:
			_burst(p, Color(0.86, 0.8, 0.7, 0.45), 8, 0.9, Vector3(0, 0.4, -1.0), 0.4, 0.09)
		feet_prev[side] = p.y


func _burst(at: Vector3, col: Color, n: int, vel: float, dir: Vector3, life: float, size: float, spread := 55.0) -> void:
	var cp := CPUParticles3D.new()
	cp.one_shot = true
	cp.explosiveness = 0.95
	cp.amount = n
	cp.lifetime = life
	cp.direction = dir
	cp.spread = spread
	cp.initial_velocity_min = vel * 0.5
	cp.initial_velocity_max = vel
	cp.gravity = Vector3(0, -1.5, 0)
	cp.damping_min = 2.0; cp.damping_max = 4.0
	cp.scale_amount_min = 0.6; cp.scale_amount_max = 1.0
	var sc := Curve.new(); sc.add_point(Vector2(0, 0.4)); sc.add_point(Vector2(0.3, 1.0)); sc.add_point(Vector2(1, 0.0))
	cp.scale_amount_curve = sc
	var qm := QuadMesh.new(); qm.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	qm.material = m
	cp.mesh = qm
	var gr := Gradient.new(); gr.set_color(0, Color(1, 1, 1, 1)); gr.set_color(1, Color(1, 1, 1, 0))
	cp.color_ramp = gr
	add_child(cp)
	cp.global_position = at
	cp.emitting = true
	get_tree().create_timer(life + 0.3, true, false, true).timeout.connect(cp.queue_free)


func _ring(at: Vector3, face: Vector3) -> void:
	# flat shock ring that snaps open at the contact point
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 0.17; tm.outer_radius = 0.19; tm.rings = 24
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 0.97, 0.86, 0.9)
	mi.material_override = m
	add_child(mi)
	mi.global_position = at
	mi.look_at(at + face, Vector3.UP if absf(face.normalized().y) < 0.9 else Vector3.RIGHT)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 3.2, 0.22).from(Vector3.ONE * 0.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.22)
	tw.tween_callback(mi.queue_free)


func _impact(power: float) -> void:
	for b in blades:
		var tip: Vector3 = b.blade_point(0.85)
		_burst(tip, Color(1, 0.9, 0.6), int(10 * power), 4.0 * power, (cam.global_position - tip).normalized(), 0.22, 0.03, 70.0)
	var c: Vector3 = (blades[0].blade_point(0.8) + blades[1].blade_point(0.8)) * 0.5
	_ring(c, cam.global_position - c)
	shake = 0.6 * power
	push = 1.0
	Engine.time_scale = 0.06
	stop_frames = int(2 + 2 * power)
