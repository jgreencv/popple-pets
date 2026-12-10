extends "res://z/tools/zeke_locomotion.gd"
## Input-driven review of the creator rig on a bounded waterfront promenade.

var body := CharacterBody3D.new()
var armed := false
var action := ""
var action_time := 0.0
var direction := Vector3.BACK
var roll_direction := Vector3.BACK
var orbit := 0.4
var queued := false
var active_pad := -1
var strike_index := 0
var swing_sent := false
var camera_focus := Vector3.UP
var help := Label.new()

func _ready() -> void:
	super()
	set_process(false)
	_register_controls()
	add_child(body)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = 0.29
	shape.shape = capsule
	shape.position.y = 0.90
	body.add_child(shape)
	actor.reparent(body)
	blades = rig.attach_twin_blades(self)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 39
	camera.current = true
	label.position = Vector2(20,16)
	add_child(help)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(20,-60)
	help.add_theme_font_size_override("font_size",16)
	help.add_theme_constant_override("outline_size",4)
	help.text = "WASD / arrows   Move     E   Draw / return     J / click   Strike\nSpace   Jump     Shift   Roll     Right-drag   Orbit     Esc   Quit"
	get_viewport().size_changed.connect(_place_help)
	_place_help()
	_play("idle")
	_camera_update(1)

func _place_help() -> void:
	help.position = Vector2(20,get_viewport().get_visible_rect().size.y-56)

func _build_floor() -> void:
	_box(Vector3(22,0.4,38),Vector3(0,-0.2,0),Color("c3ad8b"))
	_box(Vector3(130,0.3,140),Vector3(76,-1.0,-5),Color("4897a0"))
	_box(Vector3(12,0.28,80),Vector3(17,-0.65,0),Color("e4cd9e"))
	for n in range(-9,10):
		_box(Vector3(22,0.004,0.025),Vector3(0,0,n*2),Color("ad987c"))
	_barrier(Vector3(22,0.4,38),Vector3(0,-0.2,0),false)
	for x in [-11,11]:
		_barrier(Vector3(0.28,0.85,38),Vector3(x,0.42,0),true)
	for z in [-19,19]:
		_barrier(Vector3(22,0.85,0.28),Vector3(0,0.42,z),true)
	for z in [-14,-4,8,16]:
		var palm := ZAssets.spawn("res://z/models/env/palm.glb",5.0,float(z)*0.2)
		palm.position = Vector3(-9,0,z)
		add_child(palm)
		_barrier(Vector3(0.8,2.5,0.8),Vector3(-9,1.25,z),false)
	for z in [-12,2,14]:
		var bench := ZAssets.spawn("res://z/models/env/bench.glb",1.05,PI/2)
		bench.position = Vector3(9.4,0,z)
		add_child(bench)
		var bounds := ZAssets.aabb(bench)
		_barrier(bounds.size,bench.position+bounds.get_center(),false)

func _exit_tree() -> void:
	for prop in ["bench", "palm"]:
		ZAssets.release_template("res://z/models/env/"+prop+".glb")

func _barrier(size: Vector3, pos: Vector3, visible_mesh: bool) -> void:
	var obstacle := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	obstacle.add_child(collider)
	obstacle.position = pos
	add_child(obstacle)
	if visible_mesh:
		_box(size,pos,Color("968473"))

func _register_controls() -> void:
	var bindings := {"left":[KEY_A,KEY_LEFT],"right":[KEY_D,KEY_RIGHT],"up":[KEY_W,KEY_UP],
		"down":[KEY_S,KEY_DOWN],"draw":[KEY_E],"attack":[KEY_J],"jump":[KEY_SPACE],"roll":[KEY_SHIFT]}
	for key in bindings:
		var name_key := "review_"+str(key)
		if InputMap.has_action(name_key):
			continue
		InputMap.add_action(name_key)
		for code in bindings[key]:
			var event := InputEventKey.new()
			event.physical_keycode = code
			InputMap.action_add_event(name_key,event)
		if key == "attack":
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			InputMap.action_add_event(name_key,click)

	var pad_buttons := {"draw":JOY_BUTTON_Y, "attack":JOY_BUTTON_X, "jump":JOY_BUTTON_A, "roll":JOY_BUTTON_B}
	for action_name in pad_buttons:
		var button := InputEventJoypadButton.new()
		button.button_index = pad_buttons[action_name]
		if not InputMap.action_has_event("review_"+action_name,button):
			InputMap.action_add_event("review_"+action_name,button)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion or event is InputEventJoypadButton:
		active_pad = event.device
		help.text = "Left stick   Move     Right stick   Orbit     Y   Draw / return\nX   Strike     A   Jump     B   Roll     Esc   Quit"
	elif event is InputEventKey:
		help.text = "WASD / arrows   Move     E   Draw / return     J / click   Strike\nSpace   Jump     Shift   Roll     Right-drag   Orbit     Esc   Quit"
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		orbit -= event.relative.x*0.008
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_tree().quit()

func _play(clip: String) -> void:
	if clip != current:
		current = clip
		rig.play(clip,0.09)

func _start(next: String) -> void:
	action = next
	action_time = 0
	swing_sent = false
	match action:
		"draw":
			armed = true
			_play("twin_draw")
			for sword in blades: sword.draw()
		"return":
			armed = false
			_play("idle")
			for sword in blades: sword.sheathe()
		"strike":
			strike_index = strike_index % 3 + 1
			_play("twin_"+str(strike_index))
			rig.player.seek(0,true)
		"jump","roll":
			_play(action)

func _physics_process(dt: float) -> void:
	var stick := Input.get_vector("review_left","review_right","review_up","review_down")
	if active_pad in Input.get_connected_joypads():
		var axes := Vector2(Input.get_joy_axis(active_pad,JOY_AXIS_LEFT_X),Input.get_joy_axis(active_pad,JOY_AXIS_LEFT_Y))
		if axes.length() > 0.2 and axes.length() > stick.length():
			stick = axes.limit_length()
		var look := Input.get_joy_axis(active_pad,JOY_AXIS_RIGHT_X)
		if absf(look)>0.18: orbit -= look*2.5*dt
	var wish := Basis(Vector3.UP,orbit)*Vector3(stick.x,0,stick.y)
	var strike := Input.is_action_just_pressed("review_attack")
	if action == "":
		if Input.is_action_just_pressed("review_draw"):
			queued = false
			strike_index = 0
			_start("return" if armed else "draw")
		elif strike:
			queued = not armed
			_start("strike" if armed else "draw")
		elif Input.is_action_just_pressed("review_jump") and body.is_on_floor():
			_start("jump")
		elif Input.is_action_just_pressed("review_roll") and body.is_on_floor():
			roll_direction = wish.normalized() if wish.length() > 0.1 else direction
			direction = roll_direction
			_start("roll")
	elif strike and (action == "draw" or (action == "strike" and action_time > 0.22)):
		queued = true
	var speed := 3.9
	var tilt := 0.0
	var horizontal := wish*speed
	var last_time := action_time
	action_time += dt
	match action:
		"draw","return":
			horizontal *= 0.25
			if action_time >= 0.96: _finish()
		"strike":
			horizontal = direction * (1.8 if action_time > 0.12 and action_time < 0.27 else 0.0)
			if not swing_sent and action_time >= 0.18:
				swing_sent = true
				for sword in blades: sword.swing(0.70)
			if action_time >= rig.player.get_animation(current).length: _finish()
		"jump":
			if last_time < 0.17 and action_time >= 0.17: body.velocity.y = 4.35
			if action_time >= 0.8 and body.is_on_floor(): _finish()
		"roll":
			tilt = TAU*smoothstep(0.04,0.58,action_time)
			horizontal = roll_direction * (4.2 if action_time < 0.55 else 1.0)
			if action_time >= 0.68: _finish()
		_:
			var strafe := armed and absf(stick.x)>absf(stick.y)
			if wish.length() < 0.05:
				_play("stance" if armed else "idle")
			elif strafe:
				direction = Vector3(sin(orbit),0,cos(orbit))
				_play("step_left" if stick.x > 0 else "step_right")
				horizontal *= 0.62
			else:
				direction = wish.normalized()
				_play("run")
	var target_yaw := atan2(direction.x,direction.z)
	body.rotation.y = lerp_angle(body.rotation.y,target_yaw,1.0-exp(-16.0*dt))
	body.velocity.x = move_toward(body.velocity.x,horizontal.x,28.0*dt)
	body.velocity.z = move_toward(body.velocity.z,horizontal.z,28.0*dt)
	body.velocity.y -= 17.4*dt
	body.move_and_slide()
	rig.player.advance(dt)
	actor.rotation.x = tilt
	# Rotate the tuck around the hips while the capsule moves on the ground.
	var hip := rig.skel.get_bone_global_pose(rig.skel.find_bone("hips")).origin
	actor.position.z = hip.z - (actor.basis * hip).z
	actor.position.y = -_lowest_surface()
	_camera_update(dt)
	label.text = "Seabright   /   "+(action.capitalize() if action != "" else ("Twin swords ready" if armed else "Free movement"))

func _finish() -> void:
	action = ""
	if queued and armed:
		queued = false
		_start("strike")

func _camera_update(dt: float) -> void:
	camera_focus = camera_focus.lerp(body.position+Vector3.UP,1.0-exp(-10.0*dt))
	camera.position = camera_focus + Basis(Vector3.UP,orbit)*Vector3(0,1.35,4.45)
	camera.look_at(camera_focus)
