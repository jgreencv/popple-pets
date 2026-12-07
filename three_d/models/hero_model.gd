class_name PP3DHero
extends Node3D
## Procedural greybox Hunfolk Swordsman. Faces -Z (Godot forward), right hand = +X.
## Built from primitive meshes on a pivot hierarchy:
## root > hips > torso > head / shoulders > elbows > sword, hips > legs > knees, torso > cape.

signal action_finished(action: String)

const HEIGHT := 1.7
const T = preload("res://three_d/models/toon.gd")

const C_CAPE := Color("c25a5f")
const C_CAPE_IN := Color("d98a7e")
const C_TUNIC := Color("f3e6cc")
const C_TROUSER := Color("8a6a92")
const C_BOOT := Color("b0834f")
const C_BOOT_DARK := Color("8c6440")
const C_SASH := Color("4fb3a9")
const C_GOLD := Color("e6c06a")
const C_HAIR := Color("4a3a3c")
const C_SKIN := Color("f2c9a4")
const C_EYE := Color("3a2e3a")
const C_BLADE := Color("dfe8f2")
const C_GRIP := Color("6b4a3a")

const HIPS_Y := 0.86

## Rest pose: pivot name -> rotation (hips_pos is a position).
const REST := {
	"hips_pos": Vector3(0, HIPS_Y, 0), "hips": Vector3.ZERO, "torso": Vector3.ZERO,
	"head": Vector3.ZERO, "sh_r": Vector3(0, 0, 0.1), "sh_l": Vector3(0, 0, -0.1),
	"el_r": Vector3(0.25, 0, 0), "el_l": Vector3(0.2, 0, 0), "leg_r": Vector3.ZERO,
	"leg_l": Vector3.ZERO, "knee_r": Vector3.ZERO, "knee_l": Vector3.ZERO,
	"cape": Vector3.ZERO, "sword": Vector3(-2.0, 0, 0),
}

var p: Dictionary = {}  # pivot name -> Node3D
var _speed := 0.0
var _phase := 0.0
var _time := 0.0
var _action := ""
var _tween: Tween
var _flash_tween: Tween
var _built := false


func _ready() -> void:
	build()


func build() -> void:
	if _built:
		return
	_built = true
	var hips := T.pivot(self, "Hips", REST.hips_pos)
	p.hips = hips
	# pelvis / baggy trouser seat
	T.add(hips, T.sphere(0.16), C_TROUSER, Vector3(0, -0.02, 0), Vector3(1.0, 0.75, 0.82))

	# --- legs ---
	for side in [1.0, -1.0]:
		var key := "r" if side > 0 else "l"
		var leg := T.pivot(hips, "Leg_" + key, Vector3(0.09 * side, -0.03, 0))
		p["leg_" + key] = leg
		T.add(leg, T.capsule(0.088, 0.44), C_TROUSER, Vector3(0, -0.2, 0))
		var knee := T.pivot(leg, "Knee_" + key, Vector3(0, -0.40, 0))
		p["knee_" + key] = knee
		T.add(knee, T.capsule(0.075, 0.26), C_TROUSER, Vector3(0, -0.08, 0))
		# chunky laced boot
		T.add(knee, T.cyl(0.083, 0.078, 0.22), C_BOOT, Vector3(0, -0.29, 0))
		T.add(knee, T.torus(0.07, 0.098), C_BOOT_DARK, Vector3(0, -0.18, 0), Vector3(1, 1.4, 1))
		T.add(knee, T.box(Vector3(0.15, 0.09, 0.25)), C_BOOT, Vector3(0, -0.385, -0.045))
		T.add(knee, T.sphere(0.075), C_BOOT, Vector3(0, -0.39, -0.15), Vector3(1.0, 0.62, 0.8))
		T.add(knee, T.box(Vector3(0.16, 0.025, 0.27)), C_BOOT_DARK, Vector3(0, -0.425, -0.05))
		for i in 3:
			T.add(knee, T.box(Vector3(0.07, 0.012, 0.012)), C_TUNIC,
				Vector3(0, -0.22 - i * 0.045, -0.083))

	# --- torso ---
	var torso := T.pivot(hips, "Torso", Vector3(0, 0.04, 0))
	p.torso = torso
	T.add(torso, T.cyl(0.15, 0.17, 0.42), C_TUNIC, Vector3(0, 0.21, 0), Vector3(1, 1, 0.74))
	T.add(torso, T.cyl(0.175, 0.23, 0.22), C_TUNIC, Vector3(0, -0.07, 0), Vector3(1, 1, 0.8))
	T.add(torso, T.torus(0.215, 0.24), C_GOLD, Vector3(0, -0.175, 0), Vector3(1, 0.6, 0.8))
	T.add(torso, T.cyl(0.178, 0.178, 0.07), C_SASH, Vector3(0, 0.05, 0), Vector3(1, 1, 0.78))
	T.add(torso, T.box(Vector3(0.06, 0.2, 0.03)), C_SASH, Vector3(-0.12, -0.04, -0.1),
		Vector3.ONE, Vector3(0, 0, 0.15))
	T.add(torso, T.box(Vector3(0.05, 0.05, 0.02)), C_GOLD, Vector3(0, 0.05, -0.14))

	# --- cape (behind, triangle silhouette) ---
	var cape := T.pivot(torso, "Cape", Vector3(0, 0.40, 0.06))
	p.cape = cape
	T.add(cape, T.cyl(0.15, 0.44, 1.0, 18), C_CAPE, Vector3(0, -0.5, 0.08), Vector3(1, 1, 0.42))
	T.add(cape, T.cyl(0.145, 0.43, 0.04, 18), C_GOLD, Vector3(0, -0.995, 0.08), Vector3(1.01, 1, 0.43))
	T.add(cape, T.cyl(0.15, 0.36, 0.55, 18), C_CAPE_IN, Vector3(0, -0.27, 0.1), Vector3(1.02, 1, 0.45))
	# shoulder mantle
	T.add(torso, T.cyl(0.12, 0.27, 0.2, 18), C_CAPE, Vector3(0, 0.38, 0), Vector3(1, 1, 0.82))
	T.add(torso, T.torus(0.255, 0.285), C_GOLD, Vector3(0, 0.285, 0), Vector3(1, 0.5, 0.82))
	T.add(torso, T.sphere(0.035), C_GOLD, Vector3(0, 0.43, -0.12))

	# --- head ---
	var head := T.pivot(torso, "Head", Vector3(0, 0.46, 0))
	p.head = head
	T.add(head, T.cyl(0.05, 0.055, 0.1), C_SKIN, Vector3(0, 0.03, 0))
	T.add(head, T.sphere(0.145), C_SKIN, Vector3(0, 0.17, -0.005), Vector3(0.94, 1.06, 1.0))
	T.add(head, T.sphere(0.052), C_SKIN, Vector3(0, 0.09, -0.07), Vector3(1.4, 0.8, 1.2))  # jaw
	T.add(head, T.sphere(0.157), C_HAIR, Vector3(0, 0.205, 0.022), Vector3(1.0, 0.88, 1.0))
	T.add(head, T.box(Vector3(0.24, 0.06, 0.07)), C_HAIR, Vector3(0, 0.27, -0.115),
		Vector3.ONE, Vector3(-0.5, 0, 0))
	T.add(head, T.prism(Vector3(0.09, 0.08, 0.05)), C_HAIR, Vector3(0.07, 0.235, -0.13),
		Vector3.ONE, Vector3(PI - 0.3, 0, 0.3))
	T.add(head, T.prism(Vector3(0.08, 0.07, 0.05)), C_HAIR, Vector3(-0.06, 0.24, -0.13),
		Vector3.ONE, Vector3(PI - 0.3, 0, -0.25))
	for sx in [1.0, -1.0]:
		T.add(head, T.capsule(0.017, 0.045), C_EYE, Vector3(0.05 * sx, 0.165, -0.132), Vector3.ONE,
			Vector3(-0.2, 0, 0), 0.0)
		T.add(head, T.sphere(0.03), C_SKIN, Vector3(0.142 * sx, 0.16, 0.0), Vector3(0.5, 1, 0.8))
		T.add(head, T.sphere(0.022), Color("f5b0a0"), Vector3(0.085 * sx, 0.12, -0.115),
			Vector3(1, 0.5, 0.4), Vector3.ZERO, 0.0)

	# --- arms ---
	for side in [1.0, -1.0]:
		var key := "r" if side > 0 else "l"
		var sh := T.pivot(torso, "Shoulder_" + key, Vector3(0.21 * side, 0.37, 0))
		p["sh_" + key] = sh
		T.add(sh, T.sphere(0.075), C_TUNIC, Vector3(0.0, -0.03, 0))
		T.add(sh, T.capsule(0.056, 0.28), C_TUNIC, Vector3(0, -0.13, 0))
		var el := T.pivot(sh, "Elbow_" + key, Vector3(0, -0.26, 0))
		p["el_" + key] = el
		T.add(el, T.capsule(0.05, 0.22), C_TUNIC, Vector3(0, -0.09, 0))
		T.add(el, T.cyl(0.055, 0.055, 0.04), C_GOLD, Vector3(0, -0.18, 0))
		T.add(el, T.sphere(0.052), C_SKIN, Vector3(0, -0.24, -0.005), Vector3(0.85, 1.05, 1))
		if side > 0:
			var sword := T.pivot(el, "Sword", Vector3(0, -0.24, 0))
			p.sword = sword
			T.add(sword, T.cyl(0.02, 0.02, 0.14), C_GRIP, Vector3(0, 0.0, 0))
			T.add(sword, T.sphere(0.03), C_GOLD, Vector3(0, -0.08, 0))
			T.add(sword, T.box(Vector3(0.18, 0.03, 0.045)), C_GOLD, Vector3(0, 0.08, 0))
			T.add(sword, T.box(Vector3(0.055, 0.58, 0.014)), C_BLADE, Vector3(0, 0.38, 0), Vector3.ONE,
				Vector3.ZERO, 0.6)
			T.add(sword, T.prism(Vector3(0.055, 0.09, 0.014)), C_BLADE, Vector3(0, 0.715, 0),
				Vector3.ONE, Vector3.ZERO, 0.6)
	apply_pose(REST)


func apply_pose(pose: Dictionary) -> void:
	for k in pose:
		if k == "hips_pos":
			p.hips.position = pose[k]
		elif p.has(k):
			p[k].rotation = pose[k]


## 0 = idle breathing, 0..1 = walk -> sprint.
func set_move(speed01: float) -> void:
	_speed = clampf(speed01, 0.0, 1.0)


func is_busy() -> bool:
	return _action != ""


func _process(delta: float) -> void:
	if not _built:
		return
	_time += delta
	var s := _speed
	_phase += delta * lerpf(5.5, 12.0, s) * (1.0 if s > 0.01 else 0.0)
	if _action != "":
		return
	var tgt := REST.duplicate()
	var breath := sin(_time * 2.2)
	if s < 0.01:
		tgt.torso = Vector3(0.015 * breath, 0, 0)
		tgt.head = Vector3(-0.02 * breath, 0, 0)
		tgt.sh_r = REST.sh_r + Vector3(0, 0, 0.025 * breath)
		tgt.sh_l = REST.sh_l - Vector3(0, 0, 0.025 * breath)
		tgt.cape = Vector3(0.02 * sin(_time * 1.3), 0, 0)
		tgt.hips_pos = REST.hips_pos + Vector3(0, 0.004 * breath, 0)
	else:
		var sw := sin(_phase)
		var amp := lerpf(0.4, 0.95, s)
		tgt.leg_r = Vector3(sw * amp, 0, 0)
		tgt.leg_l = Vector3(-sw * amp, 0, 0)
		tgt.knee_r = Vector3(-maxf(0.0, -cos(_phase)) * amp * 1.2, 0, 0)
		tgt.knee_l = Vector3(-maxf(0.0, cos(_phase)) * amp * 1.2, 0, 0)
		tgt.sh_r = Vector3(-sw * amp * 0.6, 0, 0.12)
		tgt.sh_l = Vector3(sw * amp * 0.7, 0, -0.12)
		tgt.el_r = Vector3(0.3 + 0.5 * s, 0, 0)
		tgt.el_l = Vector3(0.3 + 0.7 * s, 0, 0)
		tgt.torso = Vector3(-0.08 - 0.18 * s, sw * 0.08, 0)
		tgt.hips = Vector3(0, -sw * 0.06, 0)
		tgt.hips_pos = Vector3(0, HIPS_Y - 0.03 * s + absf(cos(_phase)) * lerpf(0.02, 0.06, s), 0)
		tgt.cape = Vector3(-0.12 - 0.6 * s * s + sin(_phase * 2.0 - 1.0) * 0.06, sw * 0.05, 0)
		tgt.sword = Vector3(-2.0 + 0.5 * s, 0, 0)
	var w := 1.0 - exp(-14.0 * delta)
	for k in tgt:
		if k == "hips_pos":
			p.hips.position = p.hips.position.lerp(tgt[k], w)
		else:
			p[k].rotation = p[k].rotation.lerp(tgt[k], w)


## Actions: attack, attack2, attack3, heavy, charge, release, dodge, jump, hurt, carve, contract.
func play(action: String) -> void:
	match action:
		"attack":
			_seq(action, [
				[0.08, {"sh_r": Vector3(1.3, -1.1, 0), "el_r": Vector3(0.4, 0, 0), "sword": Vector3(PI, 0, 0),
					"torso": Vector3(0, -0.5, 0), "sh_l": Vector3(0.5, 0, -0.2)}],
				[0.12, {"sh_r": Vector3(1.45, 1.3, 0), "el_r": Vector3(0.1, 0, 0), "sword": Vector3(PI, 0, 0),
					"torso": Vector3(-0.1, 0.55, 0), "sh_l": Vector3(-0.3, 0, -0.3), "cape": Vector3(-0.2, -0.2, 0)}],
				[0.16, {"sh_r": Vector3(1.2, 1.4, 0), "sword": Vector3(PI, 0, 0), "torso": Vector3(-0.1, 0.5, 0)}],
			])
		"attack2":
			_seq(action, [
				[0.08, {"sh_r": Vector3(1.4, 1.3, 0), "el_r": Vector3(0.6, 0, 0), "sword": Vector3(PI, 0, 0),
					"torso": Vector3(0, 0.5, 0)}],
				[0.12, {"sh_r": Vector3(1.35, -1.4, 0.2), "el_r": Vector3(0.1, 0, 0), "sword": Vector3(PI, 0, 0),
					"torso": Vector3(-0.1, -0.6, 0), "cape": Vector3(-0.2, 0.2, 0)}],
				[0.16, {"sh_r": Vector3(1.1, -1.3, 0.2), "sword": Vector3(PI, 0, 0), "torso": Vector3(0, -0.5, 0)}],
			])
		"attack3":
			_seq(action, [
				[0.1, {"sh_r": Vector3(0.6, 0, 0.3), "el_r": Vector3(1.5, 0, 0), "sword": Vector3(PI * 0.5, 0, 0),
					"torso": Vector3(0, -0.6, 0), "hips_pos": Vector3(0, HIPS_Y - 0.06, 0.05),
					"leg_r": Vector3(0.4, 0, 0), "leg_l": Vector3(-0.4, 0, 0)}],
				[0.09, {"sh_r": Vector3(1.55, 0, 0), "el_r": Vector3(0, 0, 0), "sword": Vector3(PI, 0, 0),
					"torso": Vector3(-0.2, 0.4, 0), "hips_pos": Vector3(0, HIPS_Y - 0.1, -0.18),
					"leg_r": Vector3(0.7, 0, 0), "leg_l": Vector3(-0.5, 0, 0), "knee_r": Vector3(-0.5, 0, 0),
					"sh_l": Vector3(-0.6, 0, -0.3), "cape": Vector3(-0.4, 0, 0)}],
				[0.2, {"sh_r": Vector3(1.4, 0, 0), "sword": Vector3(PI, 0, 0), "torso": Vector3(-0.15, 0.3, 0),
					"hips_pos": Vector3(0, HIPS_Y - 0.08, -0.15), "leg_r": Vector3(0.6, 0, 0),
					"leg_l": Vector3(-0.45, 0, 0), "knee_r": Vector3(-0.4, 0, 0)}],
			])
		"heavy":
			_seq(action, [
				[0.22, {"sh_r": Vector3(2.9, 0, 0.1), "sh_l": Vector3(2.7, 0, -0.1), "el_r": Vector3(0.3, 0, 0),
					"el_l": Vector3(0.5, 0, 0), "sword": Vector3(PI, 0, 0), "torso": Vector3(0.2, 0, 0),
					"head": Vector3(0.1, 0, 0)}],
				[0.12, {"sh_r": Vector3(0.9, 0, 0), "sh_l": Vector3(0.9, 0, 0), "el_r": Vector3(0.1, 0, 0),
					"sword": Vector3(PI, 0, 0), "torso": Vector3(-0.45, 0, 0),
					"hips_pos": Vector3(0, HIPS_Y - 0.12, -0.05), "leg_r": Vector3(0.5, 0, 0),
					"knee_r": Vector3(-0.6, 0, 0), "leg_l": Vector3(-0.3, 0, 0), "knee_l": Vector3(-0.3, 0, 0),
					"cape": Vector3(-0.5, 0, 0)}],
				[0.3, {"sh_r": Vector3(0.8, 0, 0), "sh_l": Vector3(0.7, 0, 0), "sword": Vector3(PI, 0, 0),
					"torso": Vector3(-0.4, 0, 0), "hips_pos": Vector3(0, HIPS_Y - 0.1, -0.05),
					"leg_r": Vector3(0.5, 0, 0), "knee_r": Vector3(-0.6, 0, 0), "leg_l": Vector3(-0.3, 0, 0)}],
			])
		"charge":
			_seq(action, [
				[0.25, {"sh_r": Vector3(-0.7, -0.4, 0.5), "el_r": Vector3(0.6, 0, 0), "sword": Vector3(2.4, 0, 0),
					"sh_l": Vector3(1.0, 0.4, -0.2), "el_l": Vector3(0.4, 0, 0), "torso": Vector3(-0.1, -0.7, 0),
					"head": Vector3(0, 0.5, 0), "hips_pos": Vector3(0, HIPS_Y - 0.1, 0),
					"leg_r": Vector3(-0.35, 0, 0), "knee_r": Vector3(-0.3, 0, 0), "leg_l": Vector3(0.45, 0, 0),
					"knee_l": Vector3(-0.5, 0, 0), "cape": Vector3(-0.15, 0, 0)}],
			], true)
		"release":
			_seq(action, [
				[0.06, {"sh_r": Vector3(0, 0, 1.5), "el_r": Vector3(0.05, 0, 0), "sword": Vector3(PI, 0, 0),
					"sh_l": Vector3(0, 0, -1.1), "hips_pos": Vector3(0, HIPS_Y - 0.1, 0),
					"leg_r": Vector3(0.2, 0, 0.15), "leg_l": Vector3(-0.2, 0, -0.15)}],
				[0.42, {"hips": Vector3(0, -TAU, 0), "sh_r": Vector3(0, 0, 1.5), "el_r": Vector3(0.05, 0, 0),
					"sword": Vector3(PI, 0, 0), "sh_l": Vector3(0, 0, -1.1), "cape": Vector3(-1.1, 0, 0),
					"hips_pos": Vector3(0, HIPS_Y - 0.1, 0), "leg_r": Vector3(0.2, 0, 0.15),
					"leg_l": Vector3(-0.2, 0, -0.15)}],
				[0.18, {"sh_r": Vector3(0.6, 0, 1.0), "sword": Vector3(PI, 0, 0), "cape": Vector3(-0.3, 0, 0),
					"hips_pos": Vector3(0, HIPS_Y - 0.05, 0)}],
			])
		"dodge":
			_seq(action, [
				[0.1, {"hips": Vector3(-0.9, 0, 0), "hips_pos": Vector3(0, 0.5, -0.1), "leg_r": Vector3(1.6, 0, 0),
					"leg_l": Vector3(1.3, 0, 0), "knee_r": Vector3(-2.0, 0, 0), "knee_l": Vector3(-1.9, 0, 0),
					"torso": Vector3(-0.4, 0, 0), "head": Vector3(-0.3, 0, 0), "sh_r": Vector3(1.0, 0, 0.2),
					"sh_l": Vector3(1.0, 0, -0.2), "el_r": Vector3(1.4, 0, 0), "el_l": Vector3(1.5, 0, 0),
					"cape": Vector3(-0.9, 0, 0)}],
				[0.16, {"hips": Vector3(-0.7, 0, 0), "hips_pos": Vector3(0, 0.52, -0.15), "leg_r": Vector3(1.5, 0, 0),
					"leg_l": Vector3(1.2, 0, 0), "knee_r": Vector3(-1.9, 0, 0), "knee_l": Vector3(-1.8, 0, 0),
					"torso": Vector3(-0.4, 0, 0), "sh_r": Vector3(1.0, 0, 0.2), "sh_l": Vector3(1.0, 0, -0.2),
					"el_r": Vector3(1.4, 0, 0), "el_l": Vector3(1.5, 0, 0), "cape": Vector3(-0.7, 0, 0)}],
				[0.18, {}],
			])
		"jump":
			_seq(action, [
				[0.12, {"hips_pos": Vector3(0, HIPS_Y + 0.12, 0), "leg_r": Vector3(1.1, 0, 0),
					"leg_l": Vector3(0.7, 0, 0), "knee_r": Vector3(-1.9, 0, 0), "knee_l": Vector3(-1.6, 0, 0),
					"sh_r": Vector3(0.5, 0, 0.6), "sh_l": Vector3(0.6, 0, -0.6), "el_r": Vector3(0.8, 0, 0),
					"el_l": Vector3(0.8, 0, 0), "torso": Vector3(-0.15, 0, 0), "cape": Vector3(-0.6, 0, 0)}],
				[0.25, {"hips_pos": Vector3(0, HIPS_Y + 0.12, 0), "leg_r": Vector3(1.0, 0, 0),
					"leg_l": Vector3(0.6, 0, 0), "knee_r": Vector3(-1.8, 0, 0), "knee_l": Vector3(-1.5, 0, 0),
					"sh_r": Vector3(0.4, 0, 0.7), "sh_l": Vector3(0.5, 0, -0.7), "el_r": Vector3(0.7, 0, 0),
					"cape": Vector3(-0.4, 0, 0)}],
				[0.2, {}],
			])
		"hurt":
			flash()
			_seq(action, [
				[0.06, {"torso": Vector3(0.35, 0.15, 0), "head": Vector3(0.3, 0, 0.1), "sh_r": Vector3(-0.3, 0, 0.5),
					"sh_l": Vector3(-0.3, 0, -0.5), "hips_pos": Vector3(0, HIPS_Y - 0.03, 0.06),
					"cape": Vector3(0.3, 0, 0)}],
				[0.25, {"torso": Vector3(0.15, 0.05, 0), "head": Vector3(0.1, 0, 0)}],
			])
		"carve":
			var kneel := {"hips_pos": Vector3(0, 0.47, 0), "leg_r": Vector3(1.5, 0, 0), "knee_r": Vector3(-1.5, 0, 0),
				"leg_l": Vector3(-0.1, 0, 0), "knee_l": Vector3(-1.5, 0, 0), "torso": Vector3(-0.35, 0, 0),
				"head": Vector3(-0.35, 0, 0), "cape": Vector3(0.3, 0, 0), "sword": Vector3(2.1, 0, 0)}
			var a := kneel.duplicate()
			a.merge({"sh_r": Vector3(0.9, 0.2, 0), "el_r": Vector3(0.9, 0, 0), "sh_l": Vector3(0.7, -0.2, 0),
				"el_l": Vector3(1.1, 0, 0)})
			var b := kneel.duplicate()
			b.merge({"sh_r": Vector3(1.1, 0.1, 0), "el_r": Vector3(0.4, 0, 0), "sh_l": Vector3(0.75, -0.2, 0),
				"el_l": Vector3(1.0, 0, 0)})
			var keys: Array = [[0.3, a]]
			for i in 4:
				keys.append([0.18, b])
				keys.append([0.18, a])
			keys.append([0.3, {}])
			_seq(action, keys)
		"contract":
			_seq(action, [
				[0.25, {"sh_l": Vector3(1.55, -0.15, -0.05), "el_l": Vector3(0.0, 0, 0), "sh_r": Vector3(-0.2, 0, 0.3),
					"torso": Vector3(0.05, -0.25, 0), "head": Vector3(0.05, 0.2, 0),
					"leg_l": Vector3(0.3, 0, 0), "leg_r": Vector3(-0.2, 0, 0), "cape": Vector3(-0.15, 0, 0)}],
				[0.9, {"sh_l": Vector3(1.6, -0.15, -0.05), "el_l": Vector3(0.0, 0, 0), "sh_r": Vector3(-0.2, 0, 0.3),
					"torso": Vector3(0.05, -0.25, 0), "head": Vector3(0.05, 0.2, 0),
					"leg_l": Vector3(0.3, 0, 0), "leg_r": Vector3(-0.2, 0, 0), "cape": Vector3(-0.25, 0, 0)}],
				[0.3, {}],
			])
		_:
			push_warning("PP3DHero: unknown action '%s'" % action)


func flash() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: T.set_flash(self, v), 1.0, 0.0, 0.28)


## keys: Array of [duration, pose-overrides]; unspecified pivots ease to REST.
func _seq(action: String, keys: Array, hold := false) -> void:
	if _tween:
		_tween.kill()
	_action = action
	p.hips.rotation.y = wrapf(p.hips.rotation.y, -PI, PI)
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.set_parallel(true)
	for i in keys.size():
		var pose: Dictionary = REST.duplicate()
		pose.merge(keys[i][1], true)
		var dur: float = keys[i][0]
		var first := true
		for k in pose:
			var node: Node3D = p.hips if k == "hips_pos" else p[k]
			var prop := "position" if k == "hips_pos" else "rotation"
			if first and i > 0:
				_tween.chain().tween_property(node, prop, pose[k], dur)
			else:
				_tween.tween_property(node, prop, pose[k], dur)
			first = false
	if not hold:
		_tween.chain().tween_callback(_end_action)


func _end_action() -> void:
	var a := _action
	_action = ""
	p.hips.rotation.y = wrapf(p.hips.rotation.y, -PI, PI)
	action_finished.emit(a)
