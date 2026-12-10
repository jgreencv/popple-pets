extends Node3D
## Spatial movement review. World +Z is forward. Floor markers are one metre apart.
const Creator = preload("res://z/tools/zeke_create.gd")
const JUMP_START := ZekeRig.RUN_PERIOD * 5
const ROLL_START := JUMP_START + 0.90 + ZekeRig.RUN_PERIOD * 3
const END := ROLL_START + 0.68 + ZekeRig.RUN_PERIOD * 4
var rear_fit_view := false
var capture_study := false
var step_study := false
var armed_review := false
var blades: Array[ZNaniteSword] = []
var lateral_origin := 0.0
var next_hit := 0
var actor: Node3D
var rig := ZekeRig.new()
var camera := Camera3D.new()
var label := Label.new()
var elapsed := 0.0
var distance := 0.0
var camera_track := 0.0
var current := ""
var contacts: Array[Vector3] = []
var indices: Array[int] = []
var surface_points := PackedVector3Array()
var surface_bones := PackedInt32Array()
var surface_weights := PackedFloat32Array()
var inverse_rest: Array[Transform3D] = []
var previous := PackedVector3Array()

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("bdc9d1")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.65
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 28, 0)
	sun.shadow_enabled = true
	add_child(sun)
	_build_floor()
	var preset := "Zeke"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--build="):
			preset = arg.trim_prefix("--build=")
	if not Creator.BODY_PRESETS.has(preset):
		push_error("Unknown body preset: " + preset)
		get_tree().quit(1)
		set_process(false)
		return
	var definition: Dictionary = Creator.BODY_PRESETS[preset].duplicate()
	if "--base" in OS.get_cmdline_user_args():
		definition["outfit"] = "base"
	actor = ZekeBuild.new().build(definition)
	add_child(actor)
	rig.setup(actor)
	rear_fit_view = "--rear-fit" in OS.get_cmdline_user_args()
	capture_study = "--capture-study" in OS.get_cmdline_user_args()
	step_study = "--step-study" in OS.get_cmdline_user_args()
	armed_review = "--armed" in OS.get_cmdline_user_args()
	if armed_review:
		blades = rig.attach_twin_blades(self)
		if "--matte" in OS.get_cmdline_user_args():
			for blade in blades:
				blade.use_matte_preview()
	_prepare_surface_contacts()
	rig.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# Heel, ball, toe, hands and upper back supply candidate support points.
	for side in ["L","R"]:
		var sx := 1.0 if side == "L" else -1.0
		_probe("foot."+side, Vector3(0.11*sx,0.004,-0.06))
		_probe("toe."+side, Vector3(0.11*sx,0.004,0.17))
		_probe("foot."+side, Vector3(0.11*sx,0.004,0.075))
		_probe("hand."+side, Vector3(0.28*sx,0.735,0.012))
		_probe("upper_arm."+side, Vector3(0.18*sx,1.425,-0.055))
	_probe("head",Vector3(0,1.79,-0.045))
	_probe("chest",Vector3(0,1.35,-0.11))
	_probe("hips",Vector3(0,0.90,-0.105))
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.6
	add_child(label)
	label.position = Vector2(24, 20)
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_constant_override("outline_size", 5)

func _build_floor() -> void:
	_box(Vector3(8, 0.12, 65), Vector3(0, -0.061, 21), Color("837c70"))
	for metre in range(-8, 51):
		_box(Vector3(3.5, 0.004, 0.025), Vector3(0, -0.001, metre), Color("696f75"))

func _box(size: Vector3, pos: Vector3, color: Color) -> void:
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	box.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	box.material_override = mat
	box.position = pos
	add_child(box)

func _probe(bone: String, rest: Vector3) -> void:
	var i := rig.skel.find_bone(bone)
	indices.append(i)
	contacts.append(rig.skel.get_bone_global_rest(i).affine_inverse() * rest)

# Keep extremal mesh vertices for each bone in 26 directions. Preserve their
# actual four skin weights so body shape, shoes and hair affect ground clearance.
func _prepare_surface_contacts() -> void:
	var mesh: ArrayMesh = actor.get_node("Skeleton3D/Body").mesh
	var directions: Array[Vector3] = []
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				if x or y or z:
					directions.append(Vector3(x,y,z))
	for b in rig.skel.get_bone_count():
		inverse_rest.append(rig.skel.get_bone_global_rest(b).affine_inverse())
	for surface in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var best := {}
		for v in vertices.size():
			var bone := bones[4*v] # builder stores influences strongest first
			for d in directions.size():
				var key := bone * directions.size() + d
				var other: int = best.get(key,-1)
				if other < 0 or vertices[v].dot(directions[d]) > vertices[other].dot(directions[d]):
					best[key] = v
		var selected := {}
		for v in best.values():
			if selected.has(v):
				continue
			selected[v] = true
			surface_points.append(vertices[v])
			surface_bones.append_array(bones.slice(v*4,v*4+4))
			surface_weights.append_array(weights.slice(v*4,v*4+4))


func _lowest_surface() -> float:
	var skin: Array[Transform3D] = []
	for b in inverse_rest.size():
		skin.append(Transform3D(actor.basis,Vector3.ZERO) * rig.skel.get_bone_global_pose(b) * inverse_rest[b])
	var lowest := INF
	for i in surface_points.size():
		var y := 0.0
		for j in 4:
			var slot := i*4+j
			if surface_weights[slot] == 0:
				break
			y += surface_weights[slot] * (skin[surface_bones[slot]] * surface_points[i]).y
		lowest = minf(lowest,y)
	return lowest


func _process(delta: float) -> void:
	if capture_study:
		if current.is_empty():
			current = "reference_step"
			rig.player.play(current)
		rig.player.seek(elapsed,true)
		var x := (ZekeRig.step_landmarks(elapsed).x-ZekeRig.STEP_LANDMARKS[0].x)*ZekeRig.METRES_PER_PIXEL
		actor.position = Vector3(x,-_lowest_surface(),0)
		camera.size = 2.08
		camera.position = Vector3(0.12,0.98,5)
		camera.look_at(Vector3(0.12,0.95,0))
		if rear_fit_view:
			camera.size = 0.83
			var knee_target := Vector3(x,0.57,0)
			camera.position = knee_target + Vector3(1.15,0.12,-3.5)
			camera.look_at(knee_target)
		label.visible = false
		elapsed += delta
		if elapsed >= ZekeRig.STUDY_LENGTH:
			get_tree().quit()
		return
	if armed_review or step_study:
		_armed_step(delta)
		return
	var clip := "run"
	var t := elapsed
	var pitch := 0.0
	var bank := 0.0
	var lift := 0.0
	if elapsed >= ROLL_START:
		t = elapsed - ROLL_START
		if t < 0.68:
			clip = "roll"
			pitch = TAU * smoothstep(0.04, 0.58, t)
			bank = deg_to_rad(22.0) * sin(PI * smoothstep(0.04, 0.58, t))
		else:
			t -= 0.68
	elif elapsed >= JUMP_START:
		t = elapsed - JUMP_START
		if t < 0.90:
			clip = "jump"
			var flight := clampf((t - 0.17)/0.50, 0, 1)
			lift = 4.0 * 0.58 * flight * (1.0 - flight)
		else:
			t -= 0.90
	if current != clip:
		current = clip
		rig.player.play(clip, 0)
	rig.player.seek(fmod(t,ZekeRig.RUN_PERIOD) if clip == "run" else t, true)
	actor.basis = Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, bank)
	var points := PackedVector3Array()
	var support := 0
	for i in contacts.size():
		var point := actor.basis * (rig.skel.get_bone_global_pose(indices[i]) * contacts[i])
		points.append(point)
		if point.y < points[support].y:
			support = i
	if not previous.is_empty():
		if lift > 0:
			distance += 3.85 * delta
		else:
			distance += previous[support].z - points[support].z
	actor.position = Vector3(0, lift - _lowest_surface(), distance)
	previous = points
	# Track the pelvis in world space. The model origin swings around the
	# rolled body and would pull the camera backwards during the tuck.
	var pelvis := actor.to_global(rig.skel.get_bone_global_pose(rig.skel.find_bone("hips")).origin)
	camera_track = lerpf(camera_track, pelvis.z, 1.0 - exp(-6.0 * delta))
	var target := Vector3(0,1.16,camera_track + 0.45)
	camera.position = target + Vector3(4.7, 0.9, 1.45)
	camera.look_at(target)
	label.text = "%s   |   %.1f m" % [clip.capitalize(), pelvis.z]
	elapsed += delta
	if elapsed >= END:
		get_tree().quit()

# Keep facing the same target throughout the lateral passes. Each planted
# foot sets the root displacement, including the change of direction.
func _armed_step(delta: float) -> void:
	var clip := "idle"
	var t := elapsed
	var title := "Clothing fit"
	if step_study:
		if elapsed >= 2.20:
			clip = "step_left"
			t = fmod(elapsed-2.20,0.52)
			title = "Side step"
		else:
			clip = "stance"
			title = "Ready"
	elif elapsed >= 6.36:
		clip = "twin_1"
		t -= 6.36
		title = "Twin swords"
		if next_hit == 0 and t >= 0.19:
			for blade in blades:
				blade.swing(1.0)
			next_hit += 1
	elif elapsed >= 5.32:
		clip = "step_left"
		t = fmod(elapsed-5.32,0.52)
		title = "Return to center"
	elif elapsed >= 3.24:
		clip = "step_right"
		t = fmod(elapsed-3.24,0.52)
		title = "Right strafe"
	elif elapsed >= 2.20:
		clip = "step_left"
		t = fmod(elapsed-2.20,0.52)
		title = "Left strafe"
	elif elapsed >= 0.95:
		clip = "twin_draw"
		t = minf(elapsed-0.95,0.5)
		title = "Ring activation"
		if elapsed >= 1.1 and not blades[0].drawn:
			for blade in blades:
				blade.draw()
	if current != clip:
		current = clip
		rig.player.play(clip,0.07)
	rig.player.advance(delta)
	rig.player.seek(minf(t,rig.player.current_animation_length),true)
	var feet := PackedVector3Array()
	for side in ["L","R"]:
		var toe := rig.skel.find_bone("toe."+side)
		feet.append(rig.skel.get_bone_global_pose(toe).origin)
	if clip.begins_with("step") and previous.size() == 2:
		var planted := 0 if t < 0.26 else 1
		lateral_origin += previous[planted].x - feet[planted].x
	previous = feet
	actor.position = Vector3(lateral_origin,-_lowest_surface(),0)
	var wide := smoothstep(0.58,1.46,elapsed)
	camera.size = lerpf(0.78,2.37,wide)
	var target := Vector3(lateral_origin*0.48,lerpf(0.98,0.96,wide),0)
	camera.position = target + Vector3(0.8,0.32,4.6)
	camera.look_at(target)
	label.text = title
	elapsed += delta
	if elapsed >= (4.28 if step_study else 7.08):
		get_tree().quit()
