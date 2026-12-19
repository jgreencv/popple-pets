extends Node
## Reusable cutscene camera. A "shot" is a framing (camera position, look-at point, fov);
## cut() jumps to one, move() eases from the current framing to another, shot() does both
## (cut to a start framing, then drift to an end framing). Every move is eased: no linear pans.
##   dir.shot(from, to, look_from, look_to, fov_from, fov_to, dur)
##   await dir.move(to, look_to, fov, dur, Tween.TRANS_SINE, Tween.EASE_IN_OUT).finished

var cam: Camera3D
var pos := Vector3.ZERO
var look := Vector3.FORWARD
var fov := 40.0
var _tw: Tween


func _init(camera: Camera3D) -> void:
	cam = camera


func cut(p: Vector3, l: Vector3, f := -1.0) -> void:
	if _tw:
		_tw.kill()
	pos = p
	look = l
	if f > 0.0:
		fov = f
	_apply()


## Ease from wherever the camera is now to a new framing.
func move(p: Vector3, l: Vector3, f: float, dur: float, trans := Tween.TRANS_SINE,
		ease := Tween.EASE_IN_OUT) -> Tween:
	if _tw:
		_tw.kill()
	var p0 := pos
	var l0 := look
	var f0 := fov
	_tw = create_tween()
	_tw.tween_method(func(t: float) -> void:
		pos = p0.lerp(p, t)
		look = l0.lerp(l, t)
		fov = lerpf(f0, f, t)
		_apply(), 0.0, 1.0, dur).set_trans(trans).set_ease(ease)
	return _tw


## Cut to a framing, then drift to a second one over the shot's length.
func shot(p_from: Vector3, p_to: Vector3, l_from: Vector3, l_to: Vector3, f_from: float, f_to: float,
		dur: float, trans := Tween.TRANS_SINE, ease := Tween.EASE_IN_OUT) -> Tween:
	cut(p_from, l_from, f_from)
	return move(p_to, l_to, f_to, dur, trans, ease)


func _apply() -> void:
	if cam == null or not cam.is_inside_tree():
		return
	cam.fov = fov
	if pos.distance_to(look) > 0.001:
		cam.look_at_from_position(pos, look, Vector3.UP)
