extends Node3D
## Body study: fixed comparison controls for before/after reviews.
## Same neutral background, three-point light, camera (FOV 22, 5.6 m), character screen height.
## args: --src=new|old  --look=gray|toon  --view=front|side|back|q|turn  --anim=<clip> --at=<s> (freeze)
##       --body=athletic|lean|broad  --quit-at=N
var src := "new"
var look := "gray"
var view := "front"
var anim := ""
var at := -1.0
var body := "athletic"
var quit_at := 0.1
var t := 0.0
var cam: Camera3D
var pivot: Node3D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		if kv.size() < 2: continue
		match kv[0]:
			"src": src = kv[1]
			"look": look = kv[1]
			"view": view = kv[1]
			"anim": anim = kv[1]
			"at": at = float(kv[1])
			"body": body = kv[1]
			"quit-at": quit_at = float(kv[1])
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9aa0a8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d0dc")
	env.ambient_light_energy = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	for L in [[-35, 30, 0.8, "fff4e6", true], [-10, -60, 0.22, "dfe8ff", false], [-15, 160, 0.35, "ffffff", false]]:
		var d := DirectionalLight3D.new()
		d.rotation = Vector3(deg_to_rad(L[0]), deg_to_rad(L[1]), 0)
		d.light_energy = L[2]
		d.light_color = Color(L[3])
		d.shadow_enabled = L[4]
		add_child(d)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(6, 6)
	fl.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("4a4d55")
	fl.material_override = fm
	add_child(fl)
	# 10 cm ground grid so foot contact and drift are measurable
	var gm := ImmediateMesh.new()
	var lm := StandardMaterial3D.new(); lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; lm.albedo_color = Color(1, 1, 1, 0.25)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.surface_begin(Mesh.PRIMITIVE_LINES, lm)
	for i in range(-10, 11):
		gm.surface_add_vertex(Vector3(i * 0.1, 0.001, -1)); gm.surface_add_vertex(Vector3(i * 0.1, 0.001, 1))
		gm.surface_add_vertex(Vector3(-1, 0.001, i * 0.1)); gm.surface_add_vertex(Vector3(1, 0.001, i * 0.1))
	gm.surface_end()
	var gi := MeshInstance3D.new(); gi.mesh = gm
	add_child(gi)
	pivot = Node3D.new()
	add_child(pivot)
	var actor: Node3D
	if src == "old":
		actor = ZekeBuild.new().build({"outfit": "base"})
		if look == "gray":
			var mi: MeshInstance3D = actor.get_node("Skeleton3D/Body")
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, ZCharacterFactory.gray_mat("skin" if mi.mesh.surface_get_name(i) in ["skin", "skin_sh"] else "x"))
	else:
		actor = ZCharacterFactory.make({"body": body, "look": look})
	pivot.add_child(actor)
	if anim != "":
		var zr := ZekeRig.new()
		var ap := zr.setup(actor)
		ap.play(anim, 0.0)
		if at >= 0.0:
			ap.seek(at, true)
			ap.pause()
	cam = Camera3D.new()
	cam.fov = 22
	add_child(cam)
	_place()


func _place() -> void:
	var a: float = {"front": 0.0, "side": PI * 0.5, "back": PI, "q": PI * 0.25}.get(view, 0.0)
	if view == "turn":
		a = t / quit_at * TAU
	cam.position = Vector3(sin(a) * 5.6, 0.95, cos(a) * 5.6)
	cam.look_at(Vector3(0, 0.92, 0))


func _process(d: float) -> void:
	t += d
	_place()
	if t >= quit_at:
		get_tree().quit()
