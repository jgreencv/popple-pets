class_name CombatCam
extends Node
## v0.6 live combat: the wide top-down field camera. Drives the hero's Camera2D zoom and position (look-ahead in
## the move direction, a pull toward the enemies near the hero) and leaves cam.offset to world.gd (shake, portrait
## lift). Explore and combat zooms come from data/combat_feel.json camera.default, overridden per area
## (camera.areas.<area_id>) and by a world root meta "combat_camera". The zoom never lets the view leave the map.
##
## API (group "combat_cam"): kick(dir, px), punch(zoom_delta, time), set_mount_zoom(z) (multiplies, so gliding
## still pulls back), set_area(area_id), notify_combat(). Without the hero feel lane's set_mount_zoom calls the
## hero's own glide zoom tween is replaced by the same multiplier (read from the hero's mount state).

var cam: Camera2D
var world: Node
var hero: Node2D
var area_id := "suiren"
var params: Dictionary = {}
var map_size := Vector2(1920, 1152)
var engage := 0.0  ## 0 explore .. 1 combat (eased)
var big := 0.0  ## 0 normal fight .. 1 big fight (6+ enemies or a boss: pulls back to big_fight_zoom), eased
var threats_near := 0  ## threats inside big_fight_radius this frame (tests, debug)
var since_combat := 99.0
var override_zoom := 0.0  ## tests / comparison strip: a fixed zoom (still clamped to the map)
var mount_mult := 1.0  ## eased toward _mount_target (a 0.4 s glide pull-back like the hero's old tween)
var _mount_target := 1.0
var _mount_explicit := false
var _look := Vector2.ZERO
var _pull := Vector2.ZERO
var _kick := Vector2.ZERO
var _punch := 0.0
var _punch_t := 0.0
var _punch_dur := 0.0
var _zoom := 0.75


## Called by world.gd right after the Camera2D is made. Returns the camera driver.
static func attach(p_world: Node, p_cam: Camera2D) -> CombatCam:
	var cc := CombatCam.new()
	cc.name = "CombatCam"
	cc.world = p_world
	cc.cam = p_cam
	p_world.add_child(cc)
	return cc


func _ready() -> void:
	add_to_group(&"combat_cam")
	process_priority = 100  # after the hero moves
	hero = cam.get_parent() as Node2D if cam else null
	if world:
		map_size = world.get_meta(&"map_size", map_size)
		area_id = String(world.get_meta(&"area_id", area_id))
	set_area(area_id)
	if cam:
		cam.position_smoothing_enabled = false  # locked to the hero; the look-ahead itself is eased
		_zoom = _target_zoom()
		cam.zoom = Vector2(_zoom, _zoom)
	if Events.has_signal(&"player_hurt"):
		Events.player_hurt.connect(func(_a: int) -> void: notify_combat())
	if hero and hero.has_signal(&"landed_hit"):
		hero.connect(&"landed_hit", func(_t: Variant, _i: Variant) -> void: notify_combat())


func set_area(id: String) -> void:
	area_id = id
	var meta: Variant = world.get_meta(&"combat_camera", {}) if world else {}
	params = CombatFeel.camera_params(area_id, meta if meta is Dictionary else {})


## A hit landed or was taken: stay in combat framing for calm_down more seconds.
func notify_combat() -> void:
	since_combat = 0.0


func kick(dir: Vector2, px: float) -> void:
	_kick = (_kick + dir.normalized() * px).limit_length(CombatFeel.num(params, "kick_max", 10.0))


## A brief zoom change (negative = pull back, positive = push in) that eases back over `time`.
func punch(zoom_delta: float, time: float) -> void:
	_punch = zoom_delta
	_punch_dur = maxf(0.02, time)
	_punch_t = 0.0


func set_mount_zoom(z: float) -> void:
	_mount_explicit = true
	_mount_target = z


func is_engaged() -> bool:
	return CombatFeel.engaged(since_combat, params)


func view_size() -> Vector2:
	return cam.get_viewport().get_visible_rect().size if cam and cam.is_inside_tree() else Vector2(480, 270)


func current_zoom() -> float:
	return _zoom


func _target_zoom() -> float:
	var z := override_zoom if override_zoom > 0.0 else CombatFeel.zoom_for(engage, params, big, _phone())
	z *= mount_mult
	if _punch_dur > 0.0 and _punch_t < _punch_dur:
		z *= 1.0 + _punch * (1.0 - _punch_t / _punch_dur)
	return CombatFeel.clamp_zoom(z, view_size(), map_size, CombatFeel.num(params, "min_zoom", 0.4), CombatFeel.num(params, "max_zoom", 1.25))


## Without the hero lane's camera hook, hero.gd tweens cam.zoom for gliding. Stop that tween (this node owns the
## zoom) and read the same intent from the mount state: gliding = x0.9.
func _absorb_hero_zoom() -> void:
	if hero == null or _mount_explicit:
		return
	var tw: Variant = hero.get("_cam_zoom_tw")
	if tw is Tween and (tw as Tween).is_valid():
		(tw as Tween).kill()
	var m: Variant = hero.get("mount")
	_mount_target = 0.9 if (m is Node and is_instance_valid(m) and bool((m as Node).get("airborne"))) else 1.0


## Calm (downed, waiting for a Light Contract), defeated or hidden enemies do not pull the camera into a fight.
static func _is_threat(e: Node) -> bool:
	if not (e is Node2D) or not (e as Node2D).is_visible_in_tree():
		return false
	return e.get("downed") != true and e.get("defeated") != true


## Touch devices (phones, tablets): the fight zoom keeps phone_min_combat_zoom.
func _phone() -> bool:
	var g := get_node_or_null(^"/root/Game")
	return g != null and g.has_method(&"wants_touch") and bool(g.call(&"wants_touch"))


func _physics_process(_delta: float) -> void:
	_absorb_hero_zoom()


func _process(delta: float) -> void:
	if cam == null or not is_instance_valid(cam) or hero == null or not is_instance_valid(hero):
		return
	_absorb_hero_zoom()
	var enemies: Array = []
	var er := CombatFeel.num(params, "engage_radius", 160.0)
	var near := false
	var br := CombatFeel.num(params, "big_fight_radius", 200.0)
	var boss_near := false
	threats_near = 0
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if not _is_threat(e):
			continue
		var p: Vector2 = (e as Node2D).global_position
		enemies.append(p)
		var d := p.distance_to(hero.global_position)
		if d <= er:
			near = true
		if d <= br:
			threats_near += 1
			boss_near = boss_near or CombatFeel.is_boss(e)
	var mounted: bool = hero.has_method(&"is_mounted") and bool(hero.call(&"is_mounted"))
	since_combat = 0.0 if (near and not mounted) else since_combat + delta
	engage = CombatFeel.engage_step(engage, is_engaged(), params, delta)
	# big fights pull back further (eased like engage; let go only once the fight is over or has thinned out)
	var big_now := near and not mounted and CombatFeel.is_big_fight(threats_near, boss_near, params)
	big = CombatFeel.engage_step(big, big_now or (big > 0.0 and is_engaged() and threats_near >= int(CombatFeel.num(params, "big_fight_count", 6)) - 2), params, delta)
	# look-ahead in the move direction, eased
	var vel: Vector2 = hero.get("velocity") if hero.get("velocity") is Vector2 else Vector2.ZERO
	var facing: Vector2 = hero.get("facing") if hero.get("facing") is Vector2 else Vector2.ZERO
	var la := CombatFeel.look_ahead(vel, facing, params)
	_look = _look.lerp(la, clampf(CombatFeel.num(params, "look_ahead_rate", 3.0) * delta, 0.0, 1.0))
	var pull := CombatFeel.pull_toward(hero.global_position, enemies, params) * engage
	_pull = _pull.lerp(pull, clampf(CombatFeel.num(params, "pull_rate", 2.5) * delta, 0.0, 1.0))
	_kick = _kick.lerp(Vector2.ZERO, clampf(CombatFeel.num(params, "kick_return", 18.0) * delta, 0.0, 1.0))
	mount_mult = move_toward(mount_mult, _mount_target, delta * 0.25)  # 0.1 of zoom in 0.4 s
	if _punch_dur > 0.0:
		_punch_t += delta
		if _punch_t >= _punch_dur:
			_punch_dur = 0.0
	_zoom = _target_zoom()
	cam.zoom = Vector2(_zoom, _zoom)
	# world.gd sets cam.offset (portrait lift, shake) in zoom-1 units; keep the hero at the same screen spot
	var base_off := Vector2(0, -16)
	if world and world.has_method(&"_cam_offset"):
		base_off = world.call(&"_cam_offset")
	var lift := base_off * (1.0 / _zoom - 1.0)
	cam.position = (_look + _pull + _kick + lift).round()
	# Camera2D clamps to its limits before adding cam.offset: shift the limits by the offset so the drawn view
	# (portrait lift and shake included) never leaves the map
	var off := cam.offset.round()
	cam.limit_left = int(-off.x)
	cam.limit_top = int(-off.y)
	cam.limit_right = int(map_size.x - off.x)
	cam.limit_bottom = int(map_size.y - off.y)
