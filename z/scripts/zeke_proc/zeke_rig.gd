class_name ZekeRig
extends RefCounted
## Authored motion for the Godot-built Zeke. Each clip is a function of phase (cycles) or time
## (one-shots) that returns per-bone euler offsets in degrees; it is baked at 60 keys/s into an
## Animation with cubic interpolation. Local bone axes (see ZekeBuild): +X swings a limb forward
## (legs, arms) / bends the spine forward / nods the head down; knees bend with -X on the shin;
## feet: +X lifts the toe. Right-side Y/Z are mirrored automatically.

var skel: Skeleton3D
var player: AnimationPlayer
var rest_q := {}
var rest_p := {}
const RUN_PERIOD := 0.48
const FPS := 60.0


func setup(root: Node3D) -> AnimationPlayer:
	skel = root.get_node("Skeleton3D")
	for i in skel.get_bone_count():
		var r := skel.get_bone_rest(i)
		rest_q[skel.get_bone_name(i)] = r.basis.get_rotation_quaternion()
		rest_p[skel.get_bone_name(i)] = r.origin
	player = AnimationPlayer.new()
	player.name = "AnimationPlayer"
	root.add_child(player)
	player.root_node = NodePath("..")
	var lib := AnimationLibrary.new()
	lib.add_animation("idle", _bake_cycle(_idle, 3.2))
	lib.add_animation("run", _bake_cycle(_run, RUN_PERIOD))
	lib.add_animation("sprint", _bake_cycle(_sprint, 0.5))
	lib.add_animation("walk", _bake_cycle(_walk, 1.0))
	lib.add_animation("jump", _bake_keys([
		[0.0, _run(0.0), ""], [0.09, _leap(35, -78, 30, -32, 65, 0.40), "smooth"],
		[0.17, _leap(12, -19, -15, 62, 36, 0.65), "out"], [0.40, _leap(45, -76, 4, 44, 55, 1.0), "smooth"],
		[0.67, _leap(20, -32, 9, 20, 42, 0.48), "smooth"], [0.75, _leap(48, -75, 24, 24, 52, 0.50), "out"],
		[0.90, _run(0.0), "smooth"]]))
	lib.add_animation("roll", _bake_keys([
		[0.0, _run(0.0), ""], [0.10, _fold(71, -105, 25, 65, 45), "smooth"],
		[0.23, _fold(108, -132, 14, 97, 63), "smooth"], [0.39, _fold(97, -118, 18, 80, 52), "smooth"],
		[0.52, _fold(68, -100, 24, 53, 60), "smooth"], [0.68, _run(0.0), "smooth"]]))
	for direction in [-1, 1]:
		var step := func(phase: float): return _strafe(phase, direction)
		lib.add_animation("step_left" if direction == 1 else "step_right", _bake_cycle(step, 0.52))
	lib.add_animation("reference_step", _bake_once(_reference_step, STUDY_LENGTH))
	lib.add_animation("stance", _bake_cycle(_stance, 2.4))
	for k in COMBAT:
		var keys: Array = COMBAT[k]
		lib.add_animation(k, _bake_keys(keys))
	player.add_animation_library("", lib)
	return player


func play(name: String, blend := 0.2) -> void:
	player.play(name, blend)


# ------------------------------------------------------------------ baking

func _key(pose: Dictionary, bone: String, e: Vector3) -> void:
	pose[bone] = e


func _sym(pose: Dictionary, bone: String, eL: Vector3, eR: Vector3) -> void:
	pose[bone + ".L"] = eL
	pose[bone + ".R"] = Vector3(eR.x, -eR.y, -eR.z)


func _bake_cycle(f: Callable, length: float) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR
	var tracks := {}
	var n := int(round(length * FPS))
	for k in n + 1:
		var ph := float(k) / float(n)
		var pose: Dictionary = f.call(fmod(ph, 1.0))
		_write(a, tracks, pose, ph * length)
	return a


func _bake_once(f: Callable, length: float) -> Animation:
	var a := Animation.new()
	a.length = length
	var tracks := {}
	var n := int(round(length * FPS))
	for k in n + 1:
		var t := float(k) / FPS
		_write(a, tracks, f.call(t), t)
	return a


func _write(a: Animation, tracks: Dictionary, pose: Dictionary, t: float) -> void:
	for bone in pose:
		if bone == "hips_pos":
			continue
		if not rest_q.has(bone):
			continue
		if not tracks.has(bone):
			var ti := a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(ti, NodePath("Skeleton3D:" + bone))
			a.track_set_interpolation_type(ti, Animation.INTERPOLATION_CUBIC)
			tracks[bone] = ti
		var e: Vector3 = pose[bone]
		var q: Quaternion = rest_q[bone] * Quaternion.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
		a.rotation_track_insert_key(tracks[bone], t, q)
	if pose.has("hips_pos"):
		if not tracks.has("hips_pos"):
			var tp := a.add_track(Animation.TYPE_POSITION_3D)
			a.track_set_path(tp, NodePath("Skeleton3D:hips"))
			a.track_set_interpolation_type(tp, Animation.INTERPOLATION_CUBIC)
			tracks["hips_pos"] = tp
		a.position_track_insert_key(tracks["hips_pos"], t, (rest_p["hips"] as Vector3) + (pose["hips_pos"] as Vector3))


static func _c(p: float, off := 0.0) -> float:
	return cos(TAU * (p + off))


static func _s(p: float, off := 0.0) -> float:
	return sin(TAU * (p + off))


static func _pos(x: float) -> float:
	return maxf(x, 0.0)


# ------------------------------------------------------------------ clips

func _idle(p: float) -> Dictionary:
	# relaxed, weight a little on the right leg, slow breath, arms hang slightly out
	var b := _s(p)
	var d := {}
	d["hips_pos"] = Vector3(-0.012, -0.012 + b * 0.003, 0)
	_key(d, "hips", Vector3(0, 4, -2.5))
	_key(d, "spine", Vector3(1.5 + b * 0.8, -2, 1))
	_key(d, "chest", Vector3(1 + b * 1.2, -2, 1.5))
	_key(d, "neck", Vector3(-1, 1, 0))
	_key(d, "head", Vector3(-2 + b * 0.6, 3, -1.5))
	_sym(d, "shoulder", Vector3(0, 0, -b * 0.8), Vector3(0, 0, -b * 0.8))
	_sym(d, "upper_arm", Vector3(3, 6, 7 + b * 0.8), Vector3(2, 6, 8 + b * 0.8))
	_sym(d, "forearm", Vector3(16, 0, 0), Vector3(13, 0, 0))
	_sym(d, "hand", Vector3(4, 10, 0), Vector3(4, 10, 0))
	_sym(d, "thigh", Vector3(2, -6, 3), Vector3(-1, 4, -1))
	_sym(d, "shin", Vector3(-6, 0, 0), Vector3(-2, 0, 0))
	_sym(d, "foot", Vector3(4, 6, -1), Vector3(1, -2, 1))
	return d


func _run(p: float) -> Dictionary:
	# game run: forward lean, strong knee lift, arms pump bent ~80 deg, chest counter-rotates,
	# hips bob with two absorb dips per cycle. p = 0: right foot contact.
	var d := {}
	var bob := 0.03 * _c(p * 2.0, -0.35) - 0.025
	d["hips_pos"] = Vector3(0, bob, 0)
	_key(d, "hips", Vector3(6, 9 * _c(p), 2.5 * _s(p)))
	_key(d, "spine", Vector3(9 + 2 * _c(p * 2.0, -0.1), -5 * _c(p), -1.5 * _s(p)))
	_key(d, "chest", Vector3(6 + 1.5 * _c(p * 2.0, -0.15), -9 * _c(p, -0.04), -2 * _s(p)))
	_key(d, "neck", Vector3(-6, 4 * _c(p, -0.06), 0))
	_key(d, "head", Vector3(-8 - 1.5 * _c(p * 2.0, -0.2), 3 * _c(p, -0.08), 1.5 * _s(p)))
	for side in ["R", "L"]:
		var q := p if side == "R" else fmod(p + 0.5, 1.0)
		var thigh := 31.0 * _c(q, -0.04) + 11.0
		var swing := _pos(_s(q, -0.5))          # >0 during swing (q in .5..1)
		var absorb := _pos(_s(q * 2.0)) * (1.0 if q < 0.5 else 0.0)
		var knee := -(20.0 + 95.0 * pow(swing, 1.3) + 16.0 * absorb + 10.0 * _pos(_c(q, -0.02)))
		var foot := 12.0 * _pos(_c(q, -0.02)) - 32.0 * pow(_pos(_s(q, -0.12)), 2.0) * (1.0 if q < 0.55 else 0.0) + 10.0 * swing
		var e_thigh := Vector3(thigh, 0, 2)
		var e_shin := Vector3(knee, 0, 0)
		var e_foot := Vector3(foot, 0, 0)
		# arm on this side swings opposite to this leg
		var arm := -40.0 * _c(q, -0.03) + 6.0
		var elbow := 88.0 + 14.0 * _pos(-_c(q, -0.03)) - 8.0 * _pos(_c(q, -0.03))
		var e_ua := Vector3(arm, 8, 12 + 5 * _pos(_c(q)))
		var e_fa := Vector3(elbow, 6, 0)
		var e_h := Vector3(10, 0, -6)
		var m := 1.0 if side == "L" else -1.0
		d["thigh." + side] = Vector3(e_thigh.x, e_thigh.y * m, e_thigh.z * m)
		d["shin." + side] = e_shin
		d["foot." + side] = e_foot
		d["upper_arm." + side] = Vector3(e_ua.x, e_ua.y * m, e_ua.z * m)
		d["forearm." + side] = Vector3(e_fa.x, e_fa.y * m, e_fa.z * m)
		d["hand." + side] = Vector3(e_h.x, e_h.y * m, e_h.z * m)
	_sym(d, "shoulder", Vector3(0, 0, -3 * _c(p)), Vector3(0, 0, 3 * _c(p)))
	return d


# A bilateral load/tuck. Start from the running pose so every animated track
# has an explicit value during takeoff, recovery and transitions.
func _fold(thigh: float, knee: float, ankle: float, arm: float, elbow: float) -> Dictionary:
	var d := _run(0.0)
	d["hips_pos"] = Vector3.ZERO
	for bone in ["hips", "chest", "neck", "head"]:
		d[bone] = Vector3.ZERO
	d["spine"] = Vector3(0.20 * thigh, 0, 0)
	d["head"] = Vector3(0.22 * thigh, 0, 0)
	for side in ["L", "R"]:
		var sign_x := 1 if side == "L" else -1
		d["shoulder." + side] = Vector3.ZERO
		d["thigh." + side] = Vector3(thigh, 0, 5 * sign_x)
		d["shin." + side] = Vector3(knee, 0, 0)
		d["foot." + side] = Vector3(ankle, 0, 0)
		d["upper_arm." + side] = Vector3(arm, 0, 9 * sign_x)
		d["forearm." + side] = Vector3(elbow, 0, 0)
		d["hand." + side] = Vector3.ZERO
	return d


# Carry the right lead through takeoff and landing. The trailing leg and
# opposite arm keep the stride readable during a forward jump.
func _leap(thigh: float, knee: float, ankle: float, arm: float, elbow: float, split: float) -> Dictionary:
	var pose := _fold(thigh, knee, ankle, arm, elbow)
	for side in ["R", "L"]:
		var lead := split if side == "R" else -split
		pose["thigh." + side].x += 31.0 * lead
		pose["shin." + side].x -= 13.0 * lead
		pose["upper_arm." + side].x -= 30.0 * lead
	pose["chest"].y = -6.0 * split
	return pose


# Frontal video landmarks at six samples per second. Each row is
# waistband, screen-right ankle, screen-left ankle in a 320 px reference.
# The last sample uses the last source frame inside the study window.
const STEP_LANDMARKS := [
	Vector3(149,165,143), Vector3(155,176,144), Vector3(163,198,143),
	Vector3(171,207,144), Vector3(180,207,161), Vector3(183,207,172),
	Vector3(181,207,158), Vector3(176,207,146), Vector3(170,205,143),
	Vector3(166,184,143), Vector3(161,178,136), Vector3(154,177,128),
	Vector3(149,161,122), Vector3(147,164,118), Vector3(143,183,118),
	Vector3(151,184,118)]
const STUDY_LENGTH := 2.5
const METRES_PER_PIXEL := 0.0098 # approximate scene scale, not calibrated

# Hand centres above the waistband (anatomical L, R), then head centre X
# relative to the waistband. Hand-read in the same 320 px frontal view.
const STEP_UPPER := [
	Vector3(1,20,-1), Vector3(3,19,-2), Vector3(10,22,-1), Vector3(18,16,-2),
	Vector3(19,13,-1), Vector3(16,14,0), Vector3(14,14,1), Vector3(7,17,1),
	Vector3(8,14,0), Vector3(18,12,0), Vector3(9,12,1), Vector3(7,12,1),
	Vector3(15,12,1), Vector3(11,16,-2), Vector3(4,22,-10), Vector3(1,-15,-4)]

# Near-ankle trouser hem rise above its low position, L and R in pixels.
# The hem is visible more consistently than the heel at the frame edge.
const STEP_HEMS := [
	Vector2(0,2), Vector2(6,0), Vector2(3,0), Vector2(0,0),
	Vector2(0,3), Vector2(0,7), Vector2(0,6), Vector2(0,0),
	Vector2(0,0), Vector2(4,0), Vector2(0,5), Vector2(0,2),
	Vector2(2,0), Vector2(6,1), Vector2(1,0), Vector2(0,0)]

static func step_landmarks(seconds: float) -> Vector3:
	var last := STEP_LANDMARKS.size() - 1
	var index := clampf(seconds * 6.0, 0.0, last)
	var i := floori(index)
	return STEP_LANDMARKS[i].cubic_interpolate(
		STEP_LANDMARKS[mini(i+1,last)], STEP_LANDMARKS[maxi(i-1,0)],
		STEP_LANDMARKS[mini(i+2,last)],index-i)


func _reference_step(t: float) -> Dictionary:
	var marks := step_landmarks(t)
	var velocity := (step_landmarks(t+0.025)-step_landmarks(t-0.025))*20.0
	var index := clampf(t * 6.0, 0.0, STEP_UPPER.size() - 1)
	var i := floori(index)
	var next := mini(i + 1, STEP_UPPER.size() - 1)
	var weight := smoothstep(0.0, 1.0, index - i)
	var upper: Vector3 = STEP_UPPER[i].lerp(STEP_UPPER[next], weight)
	var hems: Vector2 = STEP_HEMS[i].lerp(STEP_HEMS[next], weight)
	var pose := _idle(0.0)
	var lean := clampf(velocity.x/55.0,-1,1)
	var transfer := clampf((marks.x-(marks.y+marks.z)*0.5)/12.0,-1,1)
	pose["hips"] = Vector3(3,3*lean,-2*transfer)
	pose["spine"] = Vector3(4,-2*lean,2*transfer)
	pose["chest"] = Vector3(1,-2*lean,1.5*transfer - upper.z*0.75)
	pose["neck"] = Vector3(-4,1.5*lean,-1.5*transfer)
	for side in ["L","R"]:
		var left: bool = side == "L"
		var sign_x := 1 if left else -1
		var foot := marks.y if left else marks.z
		var rising := (hems.x if left else hems.y) / 7.0
		var hand_height := upper.x if left else upper.y
		var spread := (foot-marks.x)*METRES_PER_PIXEL-sign_x*0.095
		var angle := rad_to_deg(asin(clampf(spread/0.82,-0.65,0.65)))
		pose["thigh."+side] = Vector3(9+11*rising,0,angle)
		pose["shin."+side] = Vector3(-14-25*rising,0,0)
		pose["foot."+side] = Vector3(6-5*rising,0,-angle)
		pose["upper_arm."+side] = Vector3(6+0.65*hand_height,0,sign_x*(8+2*transfer))
		pose["forearm."+side] = Vector3(65+1.8*hand_height,0,0)
	return pose


func _strafe(phase: float, direction: int) -> Dictionary:
	var pose := _p_stance()
	# Positive during the left-foot support interval. The pelvis takes the
	# load first; the ribcage, shoulder girdle and hands catch up in order.
	var load_shift := sin(TAU*phase)
	var rib_shift := sin(TAU*(phase-0.09))
	var hand_shift := sin(TAU*(phase-0.16))
	for side in ["L", "R"]:
		var outward := 1 if side == "L" else -1
		var q := fmod(phase + (0.5 if side == "R" else 0.0), 1.0)
		var support := maxf(0.0,sin(TAU*q))
		var swing := maxf(0.0,-sin(TAU*q))
		var reach := cos(TAU*q)
		pose["thigh."+side] = Vector3(13+7*support+17*swing, 3*reach*outward, outward*11+direction*reach*14)
		pose["shin."+side] = Vector3(-22-13*support-34*swing,0,0)
		pose["foot."+side] = Vector3(10+8*support+8*swing,0,-direction*reach*12)
		pose["shoulder."+side] = Vector3(1.5*rib_shift, 2*rib_shift, -2*support*outward)
		pose["upper_arm."+side] += Vector3(7*rib_shift*outward,3*hand_shift,5*load_shift)
		pose["forearm."+side].x += 7*hand_shift*outward
		pose["hand."+side].z += 4*hand_shift
	pose["hips_pos"] = Vector3(0.035*load_shift,-0.058,0)
	pose["hips"] += Vector3(0,4*direction*load_shift,-5*load_shift)
	pose["spine"] += Vector3(3*absf(load_shift),-3*rib_shift,5*rib_shift)
	pose["chest"] += Vector3(0,-3*direction*rib_shift,2*rib_shift)
	pose["neck"].z -= 2*rib_shift
	return pose


func attach_twin_blades(parent: Node3D) -> Array[ZNaniteSword]:
	var blades: Array[ZNaniteSword] = []
	for side in ["L","R"]:
		var hand := skel.get_node("Grip"+side) as BoneAttachment3D
		var sword := ZNaniteSword.new()
		sword.length = 0.85
		sword.particle_scale = 0.62
		sword.grip = hand
		sword.grip_offset = Vector3(0,0.06,0)
		sword.grip_rotation_deg = Vector3(90,0,0)
		sword.ring_l = hand.get_node("Ring")
		sword.ring_r = sword.ring_l
		parent.add_child(sword)
		blades.append(sword)
	return blades


func _sprint(p: float) -> Dictionary:
	var d := _run(p)
	d["hips_pos"] = (d["hips_pos"] as Vector3) * 1.3 + Vector3(0, -0.02, 0)
	for k in ["spine", "chest"]:
		d[k] = (d[k] as Vector3) + Vector3(6, 0, 0)
	d["head"] = (d["head"] as Vector3) + Vector3(-8, 0, 0)
	for side in ["L", "R"]:
		var ua: Vector3 = d["upper_arm." + side]
		d["upper_arm." + side] = Vector3(ua.x * 1.3, ua.y, ua.z)
		var th: Vector3 = d["thigh." + side]
		d["thigh." + side] = Vector3(th.x * 1.2 + 4, th.y, th.z)
		var sh: Vector3 = d["shin." + side]
		d["shin." + side] = Vector3(sh.x * 1.12, sh.y, sh.z)
	return d


func _walk(p: float) -> Dictionary:
	var d := {}
	d["hips_pos"] = Vector3(0, 0.012 * _c(p * 2.0, -0.25) - 0.01, 0)
	_key(d, "hips", Vector3(1, 6 * _c(p), 3 * _s(p)))
	_key(d, "spine", Vector3(2, -3 * _c(p), -1.5 * _s(p)))
	_key(d, "chest", Vector3(1, -5 * _c(p), -1.5 * _s(p)))
	_key(d, "head", Vector3(-2, 3 * _c(p), 1 * _s(p)))
	for side in ["R", "L"]:
		var q := p if side == "R" else fmod(p + 0.5, 1.0)
		var swing := _pos(_s(q, -0.5))
		var th := Vector3(24.0 * _c(q, -0.03) + 2.0, 0, 2)
		var sh := Vector3(-(6.0 + 50.0 * pow(swing, 1.5)), 0, 0)
		var ft := Vector3(10.0 * _pos(_c(q)) - 18.0 * pow(_pos(_s(q, -0.15)), 2.0) * (1.0 if q < 0.55 else 0.0) + 6.0 * swing, 0, 0)
		var ua := Vector3(-22.0 * _c(q, -0.02) + 2.0, 6, 8)
		var fa := Vector3(18.0 + 10.0 * _pos(-_c(q)), 0, 0)
		var m := 1.0 if side == "L" else -1.0
		d["thigh." + side] = Vector3(th.x, th.y * m, th.z * m)
		d["shin." + side] = sh
		d["foot." + side] = ft
		d["upper_arm." + side] = Vector3(ua.x, ua.y * m, ua.z * m)
		d["forearm." + side] = fa
		d["hand." + side] = Vector3(4, 8 * m, 0)
	return d


# ------------------------------------------------------------------ twin blades (keyed)
# Each clip: [[time, pose_name or Dictionary, ease], ...]. ease: "io" in-out, "out" fast start
# (strikes), "in" slow start (anticipation). Poses are full-body dictionaries.

func _ease(u: float, e: String) -> float:
	match e:
		"out":
			return 1.0 - pow(1.0 - u, 3.0)
		"in":
			return u * u * u
		"snap":
			# fast but spread over the frames: accelerates in, peaks mid-strike, brakes hard at contact
			var v := u * u * (3.0 - 2.0 * u)
			return lerpf(v, 1.0 - pow(1.0 - u, 3.0), 0.5)
		_:
			return u * u * (3.0 - 2.0 * u)


func _lerp_pose(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	var out := {}
	for k in a.keys() + b.keys():
		if out.has(k):
			continue
		var va: Vector3 = a.get(k, Vector3.ZERO)
		var vb: Vector3 = b.get(k, Vector3.ZERO)
		out[k] = va.lerp(vb, u)
	return out


func _bake_keys(keys: Array) -> Animation:
	var length: float = keys[keys.size() - 1][0]
	var f := func(t: float) -> Dictionary:
		for i in keys.size() - 1:
			var k0: Array = keys[i]
			var k1: Array = keys[i + 1]
			if t <= float(k1[0]) + 1e-6:
				var u := clampf((t - float(k0[0])) / maxf(float(k1[0]) - float(k0[0]), 1e-4), 0.0, 1.0)
				return _lerp_pose(_pose(k0[1]), _pose(k1[1]), _ease(u, k1[2]))
		return _pose(keys[keys.size() - 1][1])
	return _bake_once(f, length)


func _pose(p) -> Dictionary:
	if p is Dictionary:
		return p
	return call("_p_" + str(p))


func _mir(d: Dictionary) -> Dictionary:
	# mirror a pose left<->right
	var o := {}
	for k in d:
		var v: Vector3 = d[k]
		var nk: String = k
		if k.ends_with(".L"):
			nk = k.trim_suffix(".L") + ".R"
		elif k.ends_with(".R"):
			nk = k.trim_suffix(".R") + ".L"
		if k == "hips_pos":
			o[nk] = Vector3(-v.x, v.y, v.z)
		else:
			o[nk] = Vector3(v.x, -v.y, -v.z)
	return o


func _side(d: Dictionary, bone: String, side: String, e: Vector3) -> void:
	# e given as if for the left side
	d[bone + "." + side] = e if side == "L" else Vector3(e.x, -e.y, -e.z)


func _stance(p: float) -> Dictionary:
	var d := _p_stance()
	var b := _s(p)
	d["hips_pos"] = (d["hips_pos"] as Vector3) + Vector3(0, b * 0.006, 0)
	d["chest"] = (d["chest"] as Vector3) + Vector3(b * 1.2, 0, 0)
	d["upper_arm.L"] = (d["upper_arm.L"] as Vector3) + Vector3(b * 1.5, 0, 0)
	d["upper_arm.R"] = (d["upper_arm.R"] as Vector3) + Vector3(-b * 1.5, 0, 0)
	return d


func _p_stance() -> Dictionary:
	# low twin-blade guard: left foot forward, right back, body bladed ~25 deg to the right,
	# left blade forward-low, right blade cocked back at the hip
	var d := {}
	d["hips_pos"] = Vector3(0, -0.075, 0)
	d["hips"] = Vector3(4, -22, 0)
	d["spine"] = Vector3(8, 6, 0)
	d["chest"] = Vector3(8, 10, -2)
	d["neck"] = Vector3(-4, 3, 0)
	d["head"] = Vector3(-8, 4, 2)
	_side(d, "thigh", "L", Vector3(30, 18, 6))
	_side(d, "shin", "L", Vector3(-38, 0, 0))
	_side(d, "foot", "L", Vector3(10, -10, 0))
	_side(d, "thigh", "R", Vector3(-12, -6, 14))
	_side(d, "shin", "R", Vector3(-34, 0, 0))
	_side(d, "foot", "R", Vector3(14, 30, 0))
	_side(d, "upper_arm", "L", Vector3(40, -10, 22))
	_side(d, "forearm", "L", Vector3(48, -20, 0))
	_side(d, "hand", "L", Vector3(-55, 0, -10))
	_side(d, "upper_arm", "R", Vector3(8, 25, 30))
	_side(d, "forearm", "R", Vector3(70, 30, 0))
	_side(d, "hand", "R", Vector3(-60, 0, 15))
	return d


func _p_idle0() -> Dictionary:
	return _idle(0.0)


func _p_draw_flare() -> Dictionary:
	# arms thrown wide, rings flare, chest open
	var d := _p_stance()
	d["hips_pos"] = Vector3(0, -0.04, 0)
	d["chest"] = Vector3(-6, 0, 0)
	d["head"] = Vector3(-2, 0, 0)
	_side(d, "upper_arm", "L", Vector3(20, 0, 70))
	_side(d, "forearm", "L", Vector3(15, 0, 0))
	_side(d, "hand", "L", Vector3(-30, 0, 0))
	_side(d, "upper_arm", "R", Vector3(20, 0, 70))
	_side(d, "forearm", "R", Vector3(15, 0, 0))
	_side(d, "hand", "R", Vector3(-30, 0, 0))
	return d


func _p_t1_wind() -> Dictionary:
	# right blade wound back high to the right, weight sinks onto the back leg
	var d := _p_stance()
	d["hips_pos"] = Vector3(0.02, -0.1, -0.05)
	d["hips"] = Vector3(4, -40, 0)
	d["spine"] = Vector3(6, -14, 0)
	d["chest"] = Vector3(4, -24, 4)
	d["head"] = Vector3(-8, 30, 0)
	_side(d, "upper_arm", "R", Vector3(-25, 30, 80))
	_side(d, "forearm", "R", Vector3(60, 20, 0))
	_side(d, "hand", "R", Vector3(-30, 0, 20))
	_side(d, "upper_arm", "L", Vector3(55, -20, 15))
	_side(d, "forearm", "L", Vector3(40, -20, 0))
	return d


func _p_t1_hit() -> Dictionary:
	# horizontal cut across the front, lunge onto the front leg
	var d := _p_stance()
	d["hips_pos"] = Vector3(0, -0.12, 0.42)
	d["hips"] = Vector3(8, 18, 0)
	d["spine"] = Vector3(12, 16, 0)
	d["chest"] = Vector3(10, 26, -4)
	d["head"] = Vector3(-10, -18, 0)
	_side(d, "thigh", "L", Vector3(48, 10, 6))
	_side(d, "shin", "L", Vector3(-55, 0, 0))
	_side(d, "thigh", "R", Vector3(-30, -6, 10))
	_side(d, "shin", "R", Vector3(-12, 0, 0))
	_side(d, "foot", "R", Vector3(-25, 20, 0))
	_side(d, "upper_arm", "R", Vector3(85, -35, 30))
	_side(d, "forearm", "R", Vector3(8, -10, 0))
	_side(d, "hand", "R", Vector3(-55, 0, -35))
	_side(d, "upper_arm", "L", Vector3(-20, 0, 40))
	_side(d, "forearm", "L", Vector3(70, 0, 0))
	return d


func _p_t1_follow() -> Dictionary:
	var d := _p_t1_hit()
	d["hips_pos"] = Vector3(0, -0.11, 0.5)
	d["chest"] = Vector3(10, 36, -6)
	_side(d, "upper_arm", "R", Vector3(80, -60, 15))
	_side(d, "forearm", "R", Vector3(30, -10, 0))
	return d


func _p_t2_wind() -> Dictionary:
	# left blade drops low behind the left hip, chest coils left
	var d := _p_t1_follow()
	d["hips_pos"] = Vector3(0, -0.13, 0.5)
	d["chest"] = Vector3(14, 40, 0)
	d["head"] = Vector3(-10, -30, 0)
	_side(d, "upper_arm", "L", Vector3(-35, 20, 35))
	_side(d, "forearm", "L", Vector3(40, 0, 0))
	_side(d, "hand", "L", Vector3(20, 0, 30))
	return d


func _p_t2_hit() -> Dictionary:
	# rising backhand diagonal with the left blade, step through with the right foot
	var d := _p_stance()
	d["hips_pos"] = Vector3(-0.02, -0.06, 0.95)
	d["hips"] = Vector3(4, 25, 0)
	d["spine"] = Vector3(0, -10, 6)
	d["chest"] = Vector3(-8, -30, 8)
	d["head"] = Vector3(-4, 20, 0)
	_side(d, "thigh", "R", Vector3(40, -10, 6))
	_side(d, "shin", "R", Vector3(-45, 0, 0))
	_side(d, "thigh", "L", Vector3(-20, 10, 8))
	_side(d, "shin", "L", Vector3(-25, 0, 0))
	_side(d, "upper_arm", "L", Vector3(140, -30, 45))
	_side(d, "forearm", "L", Vector3(15, -10, 0))
	_side(d, "hand", "L", Vector3(-55, 0, -20))
	_side(d, "upper_arm", "R", Vector3(-10, 30, 50))
	_side(d, "forearm", "R", Vector3(80, 20, 0))
	return d


func _p_t3_wind() -> Dictionary:
	var d := _p_t2_hit()
	d["hips_pos"] = Vector3(0, -0.14, 1.0)
	d["hips"] = Vector3(10, 50, 0)
	d["chest"] = Vector3(14, 40, 0)
	_side(d, "upper_arm", "L", Vector3(30, -40, 70))
	_side(d, "upper_arm", "R", Vector3(30, 40, 70))
	_side(d, "forearm", "L", Vector3(20, 0, 0))
	_side(d, "forearm", "R", Vector3(20, 0, 0))
	return d


func _p_t3_spin() -> Dictionary:
	# mid-spin: arms out like a top, both blades level
	var d := _p_t3_wind()
	d["hips_pos"] = Vector3(0, -0.08, 1.35)
	d["hips"] = Vector3(6, 50 - 200, 0)
	d["chest"] = Vector3(4, -20, 0)
	return d


func _p_t3_hit() -> Dictionary:
	# finish the 360 and bring both blades down in an X across the front
	var d := _p_stance()
	d["hips_pos"] = Vector3(0, -0.17, 1.55)
	d["hips"] = Vector3(14, 50 - 360, 0)
	d["spine"] = Vector3(16, 10, 0)
	d["chest"] = Vector3(18, 0, 0)
	d["head"] = Vector3(-18, 0, 0)
	_side(d, "thigh", "L", Vector3(50, 14, 10))
	_side(d, "shin", "L", Vector3(-70, 0, 0))
	_side(d, "thigh", "R", Vector3(-25, -10, 16))
	_side(d, "shin", "R", Vector3(-30, 0, 0))
	_side(d, "upper_arm", "L", Vector3(60, -40, -5))
	_side(d, "forearm", "L", Vector3(10, 0, 0))
	_side(d, "hand", "L", Vector3(-30, 0, -20))
	_side(d, "upper_arm", "R", Vector3(60, -40, -5))
	_side(d, "forearm", "R", Vector3(10, 0, 0))
	_side(d, "hand", "R", Vector3(-30, 0, -20))
	return d


func _p_t3_end() -> Dictionary:
	var d := _p_stance()
	d["hips_pos"] = Vector3(0, -0.08, 1.55)
	d["hips"] = Vector3(4, -22 - 360, 0)
	return d


const COMBAT := {
	"twin_draw": [[0.0, "idle0", "io"], [0.16, "draw_flare", "snap"], [0.5, "stance", "io"]],
	"twin_1": [[0.0, "stance", "io"], [0.16, "t1_wind", "io"], [0.25, "t1_hit", "snap"], [0.42, "t1_follow", "out"],
		[0.72, "stance", "io"]],
	"twin_2": [[0.0, "t1_follow", "io"], [0.12, "t2_wind", "io"], [0.22, "t2_hit", "snap"], [0.62, "stance", "io"]],
	"twin_3": [[0.0, "t2_hit", "io"], [0.14, "t3_wind", "in"], [0.3, "t3_spin", "out"], [0.42, "t3_hit", "snap"],
		[0.9, "t3_end", "io"]],
	# showcase: draw, guard, full 3-hit chain, settle
	"twin_chain": [[0.0, "idle0", "io"], [0.16, "draw_flare", "snap"], [0.5, "stance", "io"], [1.1, "stance", "io"],
		[1.22, "t1_wind", "in"], [1.32, "t1_hit", "snap"], [1.56, "t1_follow", "out"],
		[1.64, "t2_wind", "in"], [1.74, "t2_hit", "snap"], [1.96, "t2_hit", "out"],
		[2.0, "t3_wind", "in"], [2.16, "t3_spin", "out"], [2.3, "t3_hit", "snap"], [2.6, "t3_hit", "io"], [3.2, "t3_end", "io"],
		[3.8, "t3_end", "io"]],
}
