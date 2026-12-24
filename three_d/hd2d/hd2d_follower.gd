class_name HD2DFollower
extends Node3D
## HD-2D Popple out in the field with the hero (up to 3 can be out).
##
## It walks the hero's own footsteps, so it goes round walls and over bridges exactly where the hero went and
## never cuts through a wall or into water. It keeps a set distance behind along that path, speeding up when it
## falls behind. Where the hero climbed, grabbed a ledge or jumped up, the Popple hops: one arc from where the
## hero left the ground to where the hero landed. It only blinks back next to the hero as a last resort
## (far behind or after the hero is moved by a cutscene), with a puff.

const POPPLE_PS := 1.0 / 16.0  ## Popple sheets for the 480x270 grid, like the hero (16 texels per cell)
const STEP := 0.22             ## distance between recorded footsteps
const CATCH_UP := 3.0          ## extra speed per unit of distance behind its place
const MAX_SPEED := 11.0
const BLINK_DIST := 24.0       ## path length behind the hero that counts as lost

var hero: HD2DHero
var species := ""             ## for the party record (summon, recall, save)
var sheet_path := ""
var label := ""               ## the name shown to the player
var world: HD2DWorld          ## for picking a clear spot beside the hero
var slot := 0                  ## which side of the hero to stand on when crowded
var spacing := 1.4             ## path distance behind the hero
var sprite: PixelSprite3D
var move_anim := "hop"
var facing := "s"
var steps: Array = []          ## footsteps still to walk: {p: Vector3, ground: bool}
var hops := 0                  ## counted for tests
var blinks := 0
var stuck_time := 0.0          ## counted for tests: time spent behind with no progress
var busy := false              ## set by interactions or fights: following pauses
var _hop_from := Vector3.ZERO
var _hop_to := Vector3.ZERO
var _hop_t := -1.0
var _hop_len := 0.4
var _last := Vector3.ZERO


func setup(p_hero: HD2DHero, _unused: Array, sheet: String, p_move_anim: String, p_lag: int, lean: float) -> void:
	hero = p_hero
	spacing = 1.2 + float(p_lag) / 6.0 * 0.9
	if sheet_path == "":
		sheet_path = sheet
	sprite = PixelSprite3D.from_sheet(sheet, HD2DSprites.texel(sheet), lean)
	sprite.set_rim(0.5)
	add_child(sprite)
	spacing += sprite.girth()
	move_anim = HD2DFollower.move_anim_of(sprite.sheet, p_move_anim)
	sprite.play("idle", "s")


## The sheet's movement anim (hop, trot, lope, swim, crawl...): the first one that is not idle or attack.
static func move_anim_of(sheet: Dictionary, preferred: String) -> String:
	var anims: Dictionary = sheet.get("anims", {})
	if anims.has("%s_s" % preferred):
		return preferred
	for k: String in anims:
		var base := k.rsplit("_", true, 1)[0]
		if base != "idle" and base != "attack" and base != "hurt" and base != "victory":
			return base
	return "idle"


## Forget the old footsteps (the hero was moved): stand just behind the hero.
func reset_to_hero() -> void:
	steps.clear()
	global_position = hero.global_position + Vector3(-0.8 - spacing * 0.4, 0.0, 0.7)
	_last = hero.global_position
	_hop_t = -1.0


func _physics_process(delta: float) -> void:
	if hero == null:
		return
	_record()
	if busy:
		return
	if _hop_t >= 0.0:
		_do_hop(delta)
		return
	var behind := _path_length()
	if behind > BLINK_DIST:
		_blink()
		return
	var need := behind - spacing
	if need <= 0.05 or steps.is_empty():
		stuck_time = 0.0
		if global_position.distance_to(hero.global_position) < 0.5 and hero.state == &"ground":
			var spot := _side_spot(hero.global_position)
			if spot.distance_to(global_position) > 0.3:
				_start_hop(spot)  # a little hop out from under the hero's feet
				hops -= 1  # not a climb hop
				return
		_idle()
		return
	# the next footstep; if the hero left the ground here, hop to where the hero landed
	var s: Dictionary = steps[0]
	if not bool(s["ground"]) or float((s["p"] as Vector3).y) - global_position.y > 0.45:
		var land := _next_ground()
		if land >= 0:
			var to: Vector3 = steps[land]["p"]
			if _path_from(land) < spacing * 0.6:
				to = _side_spot(to)  # the hero is standing right where it landed: land beside instead
			_start_hop(to)
			steps = steps.slice(land + 1)
			return
		_idle()  # the hero is still up the wall: wait at its foot
		return
	var speed := clampf(_hero_speed() + need * CATCH_UP, 1.5, MAX_SPEED)
	var budget := speed * delta
	var before := global_position
	while budget > 0.0 and not steps.is_empty():
		var p: Vector3 = steps[0]["p"]
		if not bool(steps[0]["ground"]) or p.y - global_position.y > 0.45:
			break
		var to := p - global_position
		var d := to.length()
		if d <= budget:
			global_position = p
			budget -= d
			steps.pop_front()
		else:
			global_position += to / d * budget
			budget = 0.0
	var moved := global_position - before
	if moved.length() > 0.001:
		facing = HD2DHero.dir8(Vector2(moved.x, moved.z))
		sprite.play(move_anim, facing)
		stuck_time = 0.0
	else:
		stuck_time += delta


func _record() -> void:
	var p := hero.global_position
	var ground := hero.state == &"ground"
	if steps.is_empty():
		if p.distance_to(_last) > STEP:
			steps.append({"p": p, "ground": ground})
			_last = p
		return
	var lp: Vector3 = steps.back()["p"]
	if p.distance_to(lp) > STEP or (ground != bool(steps.back()["ground"])):
		steps.append({"p": p, "ground": ground})
		_last = p
		if steps.size() > 600:
			steps.pop_front()


func _path_length() -> float:
	var total := 0.0
	var prev := global_position
	for s in steps:
		var p: Vector3 = s["p"]
		total += prev.distance_to(p)
		prev = p
	return total + prev.distance_to(hero.global_position)


func _hero_speed() -> float:
	return Vector2(hero.velocity.x, hero.velocity.z).length()


## Index of the footstep where the hero was back on the ground after leaving it (or stepping up), or -1.
## Lands a little clear of the lip, but never closer to the hero than this Popple's spacing.
func _next_ground() -> int:
	var in_air := false
	var first := -1
	for i in steps.size():
		var g := bool(steps[i]["ground"])
		if not g:
			in_air = true
		elif in_air or (steps[i]["p"] as Vector3).y - global_position.y > 0.45:
			first = i
			break
	if first < 0:
		return -1
	var best := first
	var level: float = (steps[first]["p"] as Vector3).y
	for j in range(first + 1, mini(first + 6, steps.size())):
		var sj: Dictionary = steps[j]
		if not bool(sj["ground"]) or absf((sj["p"] as Vector3).y - level) > 0.2:
			break
		if _path_from(j) < spacing:
			break
		best = j
	return best


## Path length from footstep `i` to the hero.
func _path_from(i: int) -> float:
	var total := 0.0
	var prev: Vector3 = steps[i]["p"]
	for k in range(i + 1, steps.size()):
		var p: Vector3 = steps[k]["p"]
		total += prev.distance_to(p)
		prev = p
	return total + prev.distance_to(hero.global_position)


func _start_hop(to: Vector3) -> void:
	_hop_from = global_position
	_hop_to = to
	_hop_t = 0.0
	var rise := maxf(0.0, to.y - global_position.y)
	_hop_len = clampf(0.3 + rise * 0.12 + _hop_from.distance_to(to) * 0.04, 0.32, 0.8)
	hops += 1
	facing = HD2DHero.dir8(Vector2(to.x - global_position.x, to.z - global_position.z))
	sprite.play(move_anim, facing, true)


func _do_hop(delta: float) -> void:
	_hop_t += delta / _hop_len
	var t := clampf(_hop_t, 0.0, 1.0)
	var p := _hop_from.lerp(_hop_to, t)
	var top := maxf(_hop_from.y, _hop_to.y) + 0.7
	var y0 := _hop_from.y
	var y1 := _hop_to.y
	# quadratic arc through both ends whose peak clears the higher one
	p.y = (1.0 - t) * (1.0 - t) * y0 + 2.0 * (1.0 - t) * t * (2.0 * top - (y0 + y1) / 2.0) + t * t * y1
	global_position = p
	if t >= 1.0:
		_hop_t = -1.0


func _blink() -> void:
	blinks += 1
	reset_to_hero()
	HD2DFx.puff(get_parent(), global_position + Vector3(0, 0.4, 0), Color(1, 1, 1, 0.8))


func _idle() -> void:
	facing = HD2DHero.dir8(Vector2(hero.global_position.x - global_position.x, hero.global_position.z - global_position.z))
	sprite.play("idle", facing)


## A clear spot on the hero's level beside or behind them (by slot), so two Popples never stand on the hero.
func _side_spot(near: Vector3) -> Vector3:
	if world == null:
		return near
	var side := -1.0 if slot % 2 == 0 else 1.0
	var tries := [Vector3(side * 0.9, 0, 0.5), Vector3(side * 1.0, 0, 0), Vector3(0, 0, 0.9), Vector3(side * 0.7, 0, -0.6),
		Vector3(-side * 0.9, 0, 0.5)]
	var lvl := near.y
	for o: Vector3 in tries:
		var p := near + o * (1.0 + slot * 0.35)
		var c := Vector2i(floori(p.x), floori(p.z))
		var d: Variant = world.cells.get(c)
		if d is Dictionary and absf(float((d as Dictionary)["h"]) - lvl) < 0.1 and String((d as Dictionary)["code"]) != "~":
			p.y = lvl
			return p
	return near
