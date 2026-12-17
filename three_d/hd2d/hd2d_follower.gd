class_name HD2DFollower
extends Node3D
## HD-2D Popple out in the field with the hero (up to 3 can be out). It walks the hero's own trail, so it goes
## round walls the same way, snaps to the ground under it, and pops back beside the hero after a climb.

const SPEED := 6.5
const POPPLE_PS := 1.0 / 26.0  ## v6 Popples (64 px cells) at the small size tier: about 40% of the hero's height

var hero: HD2DHero
var trail: Array  ## shared Array[Vector3], newest last
var lag := 8      ## trail points behind the hero
var sprite: PixelSprite3D
var move_anim := "hop"
var facing := "s"
var _hop_t := 0.0


func setup(p_hero: HD2DHero, p_trail: Array, sheet: String, p_move_anim: String, p_lag: int, lean: float) -> void:
	hero = p_hero
	trail = p_trail
	lag = p_lag
	move_anim = p_move_anim
	sprite = PixelSprite3D.from_sheet(sheet, POPPLE_PS, lean)
	sprite.set_rim(0.5)
	add_child(sprite)
	sprite.play("idle", "s")


func _physics_process(delta: float) -> void:
	if hero == null or trail.is_empty():
		return
	var idx := maxi(0, trail.size() - 1 - lag)
	var target: Vector3 = trail[idx]
	var to := target - global_position
	to.y = 0.0
	var far := global_position.distance_to(hero.global_position) > 11.0
	var high := absf(global_position.y - hero.global_position.y) > 1.2 and hero.state == &"ground"
	if far or high:
		# catch up: pop in just behind the hero
		global_position = hero.global_position + Vector3(-0.9 * (1 + lag / 6), 0.0, 0.9)
		_hop_t = 0.0
		return
	var moving := to.length() > 0.25
	if moving:
		var step := minf(to.length(), SPEED * delta)
		global_position += to.normalized() * step
		facing = HD2DHero.dir8(Vector2(to.x, to.z))
		sprite.play(move_anim, facing)
	else:
		facing = HD2DHero.dir8(Vector2(hero.global_position.x - global_position.x, hero.global_position.z - global_position.z))
		sprite.play("idle", facing)
	# stay on the ground under us (terraces, boardwalks), easing so steps don't snap
	var gy := _ground_y()
	if gy > -INF:
		global_position.y = lerpf(global_position.y, gy, clampf(delta * 14.0, 0.0, 1.0))


func _ground_y() -> float:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 3.5, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0)
	q.exclude = [hero.get_rid()]
	var r := space.intersect_ray(q)
	if r.is_empty():
		return -INF
	return (r["position"] as Vector3).y
