class_name PP3DHero
extends Node3D
## Procedural low-poly Hunfolk Sword Master (lofted meshes from three_d/models/meshes/mesh_kit.gd). Faces -Z (Godot forward), right hand = +X.
## Built from primitive meshes on a pivot hierarchy:
## root > hips > torso > head / shoulders > elbows > sword, hips > legs > knees, torso > cape.

signal action_finished(action: String)

const HEIGHT := 1.7
const T = preload("res://three_d/models/toon.gd")

const K = preload("res://three_d/models/meshes/mesh_kit.gd")

const C_CAPE := Color("c9655f")
const C_CAPE_IN := Color("efd9bd")
const C_TUNIC := Color("f7ecd6")
const C_TROUSER := Color("9a7aa6")
const C_BOOT := Color("bb8f5e")
const C_BOOT_DARK := Color("94704c")
const C_LACE := Color("f3e6cc")
const C_SASH := Color("5cbcb0")
const C_GOLD := Color("ebcb7a")
const C_HAIR := Color("6a5050")
const C_SKIN := Color("f7d4b5")
const C_EYE := Color("3d3040")
const C_BLADE := Color("e6edf5")
const C_BLADE_DARK := Color("c3cfdd")
const C_GRIP := Color("7a5844")

const HIPS_Y := 0.86

## Tunic loft profile (torso space): y, rx, front(-Z), back(+Z), centre z.
const TORSO := [
	[-0.245, 0.218, 0.175, 0.17, 0.0], [-0.13, 0.192, 0.155, 0.15, 0.0], [-0.02, 0.162, 0.12, 0.12, 0.0],
	[0.08, 0.168, 0.122, 0.118, 0.0], [0.2, 0.188, 0.134, 0.122, 0.0], [0.3, 0.196, 0.124, 0.117, 0.0],
	[0.37, 0.165, 0.1, 0.1, 0.0], [0.41, 0.08, 0.062, 0.066, 0.0], [0.45, 0.05, 0.046, 0.05, 0.0],
]
## Head loft profile (head space): y, rx, front, back, centre z. Crown ~1.69 m.
const HEAD := [
	[-0.05, 0.03, 0.022, 0.02, -0.048], [-0.02, 0.085, 0.07, 0.06, -0.022], [0.03, 0.128, 0.118, 0.1, -0.006],
	[0.09, 0.15, 0.143, 0.138, 0.0], [0.16, 0.158, 0.15, 0.154, 0.004], [0.22, 0.15, 0.138, 0.15, 0.008],
	[0.27, 0.118, 0.108, 0.12, 0.01], [0.3, 0.06, 0.055, 0.062, 0.01],
]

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
	# trouser seat (mostly under the tunic skirt)
	_m(hips, K.column([[-0.15, 0.1, 0.085, 0.09], [-0.08, 0.135, 0.105, 0.11], [0.02, 0.11, 0.095, 0.1],
		[0.08, 0.08, 0.07, 0.075]], 8, 2.0, 0.02, 0.02), C_TROUSER)

	# --- legs ---
	for side in [1.0, -1.0]:
		var key := "r" if side > 0 else "l"
		var leg := T.pivot(hips, "Leg_" + key, Vector3(0.09 * side, -0.03, 0))
		p["leg_" + key] = leg
		_m(leg, K.column([[0.0, 0.07, 0.07, 0.072], [-0.08, 0.08, 0.084, 0.084], [-0.26, 0.08, 0.082, 0.08],
			[-0.42, 0.068, 0.07, 0.068]], 8, 2.0, 0.02, 0.02), C_TROUSER)
		var knee := T.pivot(leg, "Knee_" + key, Vector3(0, -0.40, 0))
		p["knee_" + key] = knee
		# baggy shin that balloons above the boot
		_m(knee, K.column([[0.02, 0.068, 0.07, 0.068], [-0.06, 0.084, 0.088, 0.084], [-0.115, 0.095, 0.1, 0.094],
			[-0.16, 0.088, 0.09, 0.086], [-0.19, 0.066, 0.066, 0.066]], 8, 2.0, 0.0, 0.0), C_TROUSER)
		# boot shaft + turned-down cuff
		_m(knee, K.column([[-0.17, 0.073, 0.075, 0.073], [-0.29, 0.07, 0.074, 0.072],
			[-0.37, 0.076, 0.082, 0.078]], 8, 2.2, 0.0, 0.0), C_BOOT)
		_m(knee, K.column([[-0.135, 0.084, 0.086, 0.084], [-0.16, 0.096, 0.099, 0.096], [-0.205, 0.088, 0.092, 0.088]],
			8, 2.2, 0.0, 0.0), C_BOOT_DARK)
		# foot (heel -> rounded toe), hint UP so ry+ is the instep
		var fp := PackedVector3Array([Vector3(0, -0.375, 0.07), Vector3(0, -0.38, 0.0), Vector3(0, -0.39, -0.085),
			Vector3(0, -0.395, -0.15), Vector3(0, -0.4, -0.18)])
		_m(knee, K.tube(fp, [Vector3(0.066, 0.05, 0.045), Vector3(0.076, 0.058, 0.045), Vector3(0.076, 0.045, 0.035),
			Vector3(0.064, 0.033, 0.03), Vector3(0.034, 0.02, 0.022)], 8, Vector3.UP, 2.4, 0.0, 0.006), C_BOOT)
		var sp := PackedVector3Array([Vector3(0, -0.418, 0.075), Vector3(0, -0.42, -0.04),
			Vector3(0, -0.42, -0.155), Vector3(0, -0.42, -0.188)])
		_m(knee, K.tube(sp, [Vector2(0.07, 0.012), Vector2(0.08, 0.012), Vector2(0.068, 0.012),
			Vector2(0.036, 0.01)], 6, Vector3.UP, 2.6, 0.0, 0.004), C_BOOT_DARK)
		# criss-cross laces up the shin front
		for i in 2:
			var ly := -0.235 - i * 0.06
			for d in [1.0, -1.0]:
				T.add(knee, T.box(Vector3(0.062, 0.01, 0.01)), C_LACE, Vector3(0, ly, -0.078 - 0.004 * i),
					Vector3.ONE, Vector3(0, 0, 0.45 * d), 0.1)

	# --- torso: one lofted tunic body ---
	var torso := T.pivot(hips, "Torso", Vector3(0, 0.04, 0))
	p.torso = torso
	_m(torso, K.column(TORSO, 10, 2.0, 0.0, 0.0), C_TUNIC)
	_band(torso, -0.245, -0.215, 0.006, C_GOLD)  # hem trim
	_band(torso, -0.05, 0.035, 0.008, C_SASH)  # sash
	_band(torso, 0.09, 0.105, 0.004, C_GOLD)  # chest seam
	# sash knot + hanging tails on the left hip
	_m(torso, K.ball(0.03, 8, 5, Vector3(1.1, 0.9, 0.6)), C_SASH, Vector3(-0.1, -0.005, -0.112))
	for k in 2:
		var tx := -0.1 - 0.025 * k
		var tp := PackedVector3Array([Vector3(tx, -0.01, -0.118), Vector3(tx - 0.008, -0.08, -0.13 - 0.004 * k),
			Vector3(tx - 0.01 - 0.01 * k, -0.17 + 0.03 * k, -0.15)])
		_m(torso, K.tube(tp, [Vector2(0.022, 0.006), Vector2(0.024, 0.006), Vector2(0.026, 0.005)], 6,
			Vector3.BACK, 2.0, 0.0, 0.0), C_SASH)
	_m(torso, K.ball(0.022, 6, 4, Vector3(1.0, 1.0, 0.5)), C_GOLD, Vector3(0.0, -0.005, -0.127))  # buckle

	# --- shoulder mantle: curved panel with cream lining + gold hem ---
	_mantle(torso)
	# --- long back cape on its own pivot ---
	var cape := T.pivot(torso, "Cape", Vector3(0, 0.40, 0.06))
	p.cape = cape
	_cape(cape)

	# --- head ---
	var head := T.pivot(torso, "Head", Vector3(0, 0.46, 0))
	p.head = head
	_head(head)
	# Small face/hair parts self-shadow into streaky acne on the low-res shadow map;
	# the head and mantle only receive shadows.
	for c in head.get_children() + torso.get_children():
		if c is MeshInstance3D and (c.get_parent() == head or (c as MeshInstance3D).mesh is ArrayMesh
				and c.position.y > 0.3):
			(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- arms ---
	for side in [1.0, -1.0]:
		var key := "r" if side > 0 else "l"
		var sh := T.pivot(torso, "Shoulder_" + key, Vector3(0.21 * side, 0.37, 0))
		p["sh_" + key] = sh
		_m(sh, K.column([[0.0, 0.04, 0.04, 0.04], [-0.03, 0.062, 0.062, 0.062], [-0.1, 0.06, 0.06, 0.06],
			[-0.22, 0.05, 0.05, 0.05], [-0.29, 0.046, 0.046, 0.046]], 8, 2.0, 0.01, 0.01), C_TUNIC)
		var el := T.pivot(sh, "Elbow_" + key, Vector3(0, -0.26, 0))
		p["el_" + key] = el
		_m(el, K.column([[0.02, 0.048, 0.048, 0.048], [-0.08, 0.05, 0.05, 0.05], [-0.16, 0.043, 0.043, 0.043]],
			8, 2.0, 0.0, 0.0), C_TUNIC)
		_m(el, K.column([[-0.135, 0.051, 0.051, 0.051], [-0.175, 0.049, 0.049, 0.049]], 8, 2.0, 0.0, 0.0),
			C_GOLD)
		_m(el, K.column([[-0.17, 0.03, 0.03, 0.03], [-0.21, 0.028, 0.028, 0.028]], 8, 2.0, 0.0, 0.0), C_SKIN)
		# mitten hand (palm faces the body) + thumb
		_m(el, K.column([[-0.2, 0.026, 0.034, 0.032], [-0.235, 0.03, 0.042, 0.038], [-0.275, 0.029, 0.04, 0.034],
			[-0.3, 0.02, 0.028, 0.024]], 8, 2.2, 0.0, 0.012), C_SKIN)
		var thp := PackedVector3Array([Vector3(-0.012 * side, -0.215, -0.022), Vector3(-0.02 * side, -0.243, -0.048),
			Vector3(-0.016 * side, -0.268, -0.056)])
		_m(el, K.tube(thp, [Vector2(0.014, 0.014), Vector2(0.013, 0.012), Vector2(0.01, 0.009)], 6,
			Vector3.BACK, 2.0, 0.0, 0.008), C_SKIN)
		if side > 0:
			var sword := T.pivot(el, "Sword", Vector3(0, -0.24, 0))
			p.sword = sword
			_sword(sword)
	apply_pose(REST)


func _m(parent: Node3D, mesh: Mesh, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO,
		rim := 0.35) -> MeshInstance3D:
	return T.add(parent, mesh, color, pos, Vector3.ONE, rot, rim)


static func _row_at(table: Array, y: float) -> Array:
	if y <= table[0][0]:
		return table[0]
	for i in table.size() - 1:
		var a: Array = table[i]
		var b: Array = table[i + 1]
		if y <= b[0]:
			var t: float = (y - a[0]) / (b[0] - a[0])
			var r := []
			for k in a.size():
				r.append(lerpf(a[k], b[k], t))
			return r
	return table[table.size() - 1]


## Open ring hugging the tunic between y0..y1, pushed out by grow.
func _band(parent: Node3D, y0: float, y1: float, grow: float, col: Color) -> void:
	var rows := []
	for y in [y0, (y0 + y1) * 0.5, y1]:
		var r := _row_at(TORSO, y)
		var g := grow * (1.6 if y == (y0 + y1) * 0.5 else 1.0)
		rows.append([y, r[1] + g, r[2] + g, r[3] + g, r[4]])
	var path := PackedVector3Array()
	var radii := []
	for r in rows:
		path.append(Vector3(0, r[0], r[4]))
		radii.append(Vector3(r[1], r[3], r[2]))
	_m(parent, K.tube(path, radii, 10, Vector3.BACK, 2.0, 0.0, 0.0, false, false), col)


func _mantle(torso: Node3D) -> void:
	var cols := 14
	var prof := [  # v -> [y, rx, rz_front, rz_back]
		[0.43, 0.085, 0.075, 0.08], [0.418, 0.2, 0.13, 0.14], [0.385, 0.285, 0.17, 0.18],
		[0.335, 0.31, 0.19, 0.2], [0.275, 0.318, 0.2, 0.21]]
	var outer := []
	var inner := []
	var trim := []
	for i in prof.size():
		var r: Array = prof[i]
		var ro := []
		var ri := []
		for j in cols + 1:
			var a := -PI * 0.5 + TAU * float(j) / float(cols)  # seam at the front clasp
			var hem := 0.0
			if i == prof.size() - 1:
				hem = 0.018 * cos(a * 6.0)  # three soft points per side
			var rz: float = r[3] if sin(a) > 0.0 else r[2]
			var pt := Vector3(r[1] * cos(a), r[0] + hem, rz * sin(a))
			ro.append(pt)
			ri.append(Vector3(pt.x * 0.975, pt.y + 0.004, pt.z * 0.975))
		outer.append(ro)
		inner.append(ri)
	# gold hem strip: last row and a row just above it
	var last: Array = outer[outer.size() - 1]
	var prev: Array = outer[outer.size() - 2]
	var top := []
	var bot := []
	for j in cols + 1:
		var pa: Vector3 = last[j]
		var pb: Vector3 = prev[j]
		var q := pa.lerp(pb, 0.2)
		top.append(Vector3(q.x * 1.012, q.y, q.z * 1.012))
		bot.append(Vector3(pa.x * 1.012, pa.y - 0.002, pa.z * 1.012))
	trim = [top, bot]
	_m(torso, K.sheet(outer, 1.0), C_CAPE)
	_m(torso, K.sheet(inner, -1.0), C_CAPE_IN, Vector3.ZERO, Vector3.ZERO, 0.15)
	_m(torso, K.sheet(trim, 1.0), C_GOLD)
	_m(torso, K.ball(0.03, 8, 5, Vector3(1.0, 1.0, 0.6)), C_GOLD, Vector3(0, 0.395, -0.15))  # clasp
	_m(torso, K.ball(0.014, 6, 4), C_SASH, Vector3(0, 0.395, -0.168), Vector3.ZERO, 0.2)


func _cape(cape: Node3D) -> void:
	var rows := 9
	var cols := 9
	var outer := []
	var inner := []
	var hem := []
	for i in rows:
		var v := float(i) / float(rows - 1)
		var ro := []
		var ri := []
		for j in cols:
			var u := -1.0 + 2.0 * float(j) / float(cols - 1)
			var pt := _cape_pt(u, v)
			ro.append(pt)
			ri.append(pt + Vector3(0, 0.0, -0.007))
		outer.append(ro)
		inner.append(ri)
	for v in [0.955, 1.0]:
		var rh := []
		for j in cols:
			var u := -1.0 + 2.0 * float(j) / float(cols - 1)
			rh.append(_cape_pt(u, v) + Vector3(0, 0, 0.003))
		hem.append(rh)
	var ax := Vector3(0, 0, -0.6)
	_m(cape, K.sheet(outer, 1.0, ax), C_CAPE)
	_m(cape, K.sheet(inner, -1.0, ax), C_CAPE_IN, Vector3.ZERO, Vector3.ZERO, 0.15)
	_m(cape, K.sheet(hem, 1.0, ax), C_GOLD)


static func _cape_pt(u: float, v: float) -> Vector3:
	var w := lerpf(0.17, 0.31, pow(v, 0.8))
	var y := -v * 1.0 + v * v * (0.055 * u * u + 0.012 * cos(u * PI * 3.0))
	var c := lerpf(0.0, 0.12, v)
	var d := lerpf(0.1, 0.13, v)
	var fold := 0.024 * v * cos(u * PI * 2.5)
	return Vector3(u * w, y, c + d * (1.0 - u * u) + fold)


## Skull surface point (theta 0 = +X, -PI/2 = front) from the HEAD profile.
static func _skull(theta: float, y: float, grow := 0.0) -> Vector3:
	var r := _row_at(HEAD, y)
	var s := sin(theta)
	var rz: float = (r[3] if s > 0.0 else r[2]) + grow
	return Vector3((r[1] + grow) * cos(theta), y, r[4] + rz * s)


func _head(head: Node3D) -> void:
	_m(head, K.column([[-0.07, 0.05, 0.048, 0.05], [0.04, 0.046, 0.044, 0.046]], 8), C_SKIN)
	_m(head, K.column(HEAD, 12, 2.0, 0.0, 0.012), C_SKIN)
	# ears
	for sx in [1.0, -1.0]:
		_m(head, K.ball(0.03, 6, 3, Vector3(0.55, 1.0, 0.75)), C_SKIN, Vector3(0.148 * sx, 0.115, 0.012))
	# hair cap: sheet over the skull, hairline low at the back, high (jagged) at the front
	var cols := 16
	var rows := 5
	var grid := []
	for i in rows:
		var v := float(i) / float(rows - 1)
		var row := []
		for j in cols + 1:
			var th := PI * 0.5 + TAU * float(j) / float(cols)  # seam at the back
			var fr := maxf(0.0, -sin(th))  # 1 at the front
			var low := lerpf(-0.025, 0.205, pow(fr, 0.7)) - 0.022 * absf(sin(th * 4.5)) * fr
			var y := lerpf(low, 0.315, pow(v, 0.8))
			var pt := _skull(th, y, 0.018 + 0.01 * v)
			if i == rows - 1:
				pt = Vector3(0, 0.336, 0.012)
			row.append(pt)
		grid.append(row)
	_m(head, K.sheet(grid, 1.0, Vector3(0, 0, 0.0)), C_HAIR, Vector3.ZERO, Vector3.ZERO, 0.4)
	# tufts: fringe, side locks, crown spikes
	var tufts := [  # base theta, base y, dir, length, width
		[-1.9, 0.235, Vector3(-0.3, -0.75, -0.55), 0.09, 0.032],
		[-1.45, 0.24, Vector3(0.15, -0.8, -0.55), 0.1, 0.034],
		[-1.0, 0.235, Vector3(0.45, -0.7, -0.5), 0.085, 0.03],
		[-0.35, 0.2, Vector3(0.55, -0.8, -0.1), 0.1, 0.03],
		[-2.75, 0.2, Vector3(-0.55, -0.8, -0.1), 0.1, 0.03],
		[0.6, 0.24, Vector3(0.45, -0.45, 0.8), 0.08, 0.036],
		[2.5, 0.24, Vector3(-0.45, -0.45, 0.8), 0.08, 0.036],
		[1.57, 0.25, Vector3(0.0, -0.55, 0.85), 0.085, 0.04],
		[1.25, 0.06, Vector3(0.2, -0.85, 0.5), 0.07, 0.035],
		[1.9, 0.06, Vector3(-0.2, -0.85, 0.5), 0.07, 0.035],
		[-1.2, 0.3, Vector3(0.2, 0.75, -0.45), 0.075, 0.034],
	]
	for t in tufts:
		var base := _skull(t[0], t[1], 0.01)
		var dir: Vector3 = (t[2] as Vector3).normalized()
		var L: float = t[3]
		var wd: float = t[4]
		var outn := (base - Vector3(0, 0.16, 0.0)).normalized()
		var p1 := base + dir * L * 0.5 + outn * 0.012
		var p2 := base + dir * L + outn * 0.004 + Vector3(0, -0.01, 0) * absf(dir.y)
		var path := PackedVector3Array([base - dir * 0.01, p1, p2])
		var tm := _m(head, K.tube(path, [Vector2(wd, wd * 0.55), Vector2(wd * 0.8, wd * 0.45), Vector2(0.004, 0.003)],
			5, outn, 2.0, 0.005, 0.0), C_HAIR, Vector3.ZERO, Vector3.ZERO, 0.4)
		tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # no streaky shadows on the face
	# face: eyes with a highlight, brows, nose, mouth, blush
	for sx in [1.0, -1.0]:
		var ep := Vector3(0.056 * sx, 0.118, -0.133)
		_m(head, K.ball(0.022, 8, 5, Vector3(0.72, 1.18, 0.4)), C_EYE, ep, Vector3(-0.15, 0.35 * sx, 0), 0.0)
		_m(head, K.ball(0.0075, 5, 3), Color("fffaf0"), ep + Vector3(0.006 * sx, 0.01, -0.008),
			Vector3.ZERO, 0.0)
		var bp := PackedVector3Array([Vector3(0.03 * sx, 0.162, -0.142), Vector3(0.058 * sx, 0.168, -0.138),
			Vector3(0.085 * sx, 0.163, -0.124)])
		_m(head, K.tube(bp, [Vector2(0.006, 0.004), Vector2(0.007, 0.005), Vector2(0.004, 0.003)], 5,
			Vector3.UP, 2.0, 0.0, 0.0), C_HAIR, Vector3.ZERO, Vector3.ZERO, 0.0)
		_m(head, K.ball(0.02, 6, 3, Vector3(1.2, 0.55, 0.35)), Color("f6b8a6"), Vector3(0.088 * sx, 0.082, -0.118),
			Vector3(0, 0.5 * sx, 0), 0.0)
	_m(head, K.ball(0.012, 5, 3, Vector3(0.8, 0.8, 0.9)), C_SKIN, Vector3(0, 0.085, -0.152))
	_m(head, K.ball(0.013, 6, 3, Vector3(1.4, 0.45, 0.4)), Color("c97f78"), Vector3(0, 0.045, -0.128),
		Vector3.ZERO, 0.0)


func _sword(sword: Node3D) -> void:
	_m(sword, K.column([[-0.075, 0.016, 0.016, 0.016], [0.0, 0.019, 0.019, 0.019], [0.072, 0.017, 0.017, 0.017]],
		6), C_GRIP)
	_m(sword, K.ball(0.026, 8, 5, Vector3(1.0, 1.1, 1.0)), C_GOLD, Vector3(0, -0.092, 0))
	var gp := PackedVector3Array([Vector3(-0.115, 0.1, 0), Vector3(-0.06, 0.084, 0), Vector3(0, 0.08, 0),
		Vector3(0.06, 0.084, 0), Vector3(0.115, 0.1, 0)])
	_m(sword, K.tube(gp, [Vector2(0.012, 0.012), Vector2(0.016, 0.013), Vector2(0.026, 0.02), Vector2(0.016, 0.013),
		Vector2(0.012, 0.012)], 6, Vector3.UP, 2.0, 0.008, 0.008), C_GOLD)
	var bp := PackedVector3Array([Vector3(0, 0.09, 0), Vector3(0, 0.2, 0), Vector3(0, 0.46, 0),
		Vector3(0, 0.66, 0), Vector3(0, 0.74, 0), Vector3(0, 0.79, 0)])
	_m(sword, K.tube(bp, [Vector2(0.031, 0.008), Vector2(0.03, 0.008), Vector2(0.028, 0.007), Vector2(0.025, 0.006),
		Vector2(0.015, 0.004), Vector2(0.002, 0.001)], 4, Vector3.BACK, 2.0, 0.0, 0.0, true), C_BLADE,
		Vector3.ZERO, Vector3.ZERO, 0.6)
	# fuller line
	var fp := PackedVector3Array([Vector3(0, 0.12, 0), Vector3(0, 0.6, 0)])
	_m(sword, K.tube(fp, [Vector2(0.006, 0.0085), Vector2(0.003, 0.0075)], 4, Vector3.BACK, 2.0, 0.0, 0.0, true),
		C_BLADE_DARK, Vector3.ZERO, Vector3.ZERO, 0.3)


## Secondary motion: the cape lags behind turns and speed changes (spring),
## applied as a delta so it layers on top of poses and tweens.
var _speed_s := 0.0
var _prev_yaw := 0.0
var _cape_v := Vector2.ZERO
var _cape_x := Vector2.ZERO
var _cape_applied := Vector2.ZERO


func _cape_secondary(delta: float) -> void:
	if delta <= 0.0:
		return
	var yaw := rotation.y
	var dyaw := wrapf(yaw - _prev_yaw, -PI, PI) / delta
	_prev_yaw = yaw
	var target := Vector2(-0.18 * (_speed - _speed_s) * 4.0, clampf(-dyaw * 0.06, -0.5, 0.5))
	var k := 60.0
	var c := 9.0
	_cape_v += (target - _cape_x) * k * delta - _cape_v * c * delta
	_cape_x += _cape_v * delta
	var d := _cape_x - _cape_applied
	p.cape.rotation.x += d.x
	p.cape.rotation.y += d.y
	_cape_applied = _cape_x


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
	_cape_secondary(delta)
	_speed_s = lerpf(_speed_s, _speed, 1.0 - exp(-8.0 * delta))
	var s := _speed_s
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
	var w := 1.0 - exp(-10.0 * delta)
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
		# per-key easing: anticipation eases in-out, the strike snaps (expo out),
		# the last key settles slowly (follow-through) instead of popping back.
		var last := i == keys.size() - 1 and keys.size() > 1
		var tr := Tween.TRANS_CUBIC
		var ea := Tween.EASE_IN_OUT
		if i > 0 and not last:
			tr = Tween.TRANS_EXPO
			ea = Tween.EASE_OUT
		elif last:
			tr = Tween.TRANS_QUART
			dur *= 1.2
		for k in pose:
			var node: Node3D = p.hips if k == "hips_pos" else p[k]
			var prop := "position" if k == "hips_pos" else "rotation"
			var tw: PropertyTweener
			if first and i > 0:
				tw = _tween.chain().tween_property(node, prop, pose[k], dur)
			else:
				tw = _tween.tween_property(node, prop, pose[k], dur)
			tw.set_trans(tr).set_ease(ea)
			first = false
	if not hold:
		_tween.chain().tween_callback(_end_action)


func _end_action() -> void:
	var a := _action
	_action = ""
	p.hips.rotation.y = wrapf(p.hips.rotation.y, -PI, PI)
	action_finished.emit(a)
