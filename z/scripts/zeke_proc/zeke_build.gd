class_name ZekeBuild
extends RefCounted
## Zeke built directly in Godot: our own skeleton, lofted low-poly body (KH1-era budget),
## distance-based skin weights restricted per part, rigid parts on single bones.
## Faces +Z. Character's left = +X. Units in metres, height ~1.80.

const SKIN := Color("74503c")
const SKIN_SH := Color("6a432e")
const NAVY := Color("293247")
const NAVY_D := Color("1c2440")
const NAVY_TROU := Color("242934")
const BELT := Color("5e3b24")
const SHOE := Color("6b3f22")
const SOLE := Color("3a2a20")
const GOLD := Color("e2b54a")
const HAIR := Color("1e1714")
const FADE := Color("4a3428")
const EYE_W := Color("f4efe6")
const IRIS := Color("3b2416")
const INK := Color("1a1210")
const LIP := Color("8a5038")

# name, parent, head position (rest, global)
const BONES := [
	["hips", "", Vector3(0, 0.95, 0)],
	["spine", "hips", Vector3(0, 1.06, -0.005)],
	["chest", "spine", Vector3(0, 1.24, -0.01)],
	["neck", "chest", Vector3(0, 1.45, -0.01)],
	["head", "neck", Vector3(0, 1.545, 0.0)],
	["shoulder.L", "chest", Vector3(0.05, 1.41, -0.01)],
	["upper_arm.L", "shoulder.L", Vector3(0.185, 1.395, -0.015)],
	["forearm.L", "upper_arm.L", Vector3(0.235, 1.13, -0.03)],
	["hand.L", "forearm.L", Vector3(0.27, 0.885, 0.0)],
	["shoulder.R", "chest", Vector3(-0.05, 1.41, -0.01)],
	["upper_arm.R", "shoulder.R", Vector3(-0.185, 1.395, -0.015)],
	["forearm.R", "upper_arm.R", Vector3(-0.235, 1.13, -0.03)],
	["hand.R", "forearm.R", Vector3(-0.27, 0.885, 0.0)],
	["thigh.L", "hips", Vector3(0.095, 0.92, 0.0)],
	["shin.L", "thigh.L", Vector3(0.105, 0.51, 0.015)],
	["foot.L", "shin.L", Vector3(0.11, 0.11, -0.01)],
	["toe.L", "foot.L", Vector3(0.112, 0.035, 0.115)],
	["thigh.R", "hips", Vector3(-0.095, 0.92, 0.0)],
	["shin.R", "thigh.R", Vector3(-0.105, 0.51, 0.015)],
	["foot.R", "shin.R", Vector3(-0.11, 0.11, -0.01)],
	["toe.R", "foot.R", Vector3(-0.112, 0.035, 0.115)],
	["hem.F", "spine", Vector3(0, 0.975, 0.1)],
	["hem.B", "spine", Vector3(0, 0.975, -0.095)],
	["strap1", "hips", Vector3(0.175, 0.895, 0.05)],
	["strap2", "strap1", Vector3(0.18, 0.84, 0.05)],
]
# tail points for bones whose child isn't unique / end bones
const TAILS := {
	"hips": Vector3(0, 1.06, -0.005), "chest": Vector3(0, 1.45, -0.01), "head": Vector3(0, 1.82, 0.0),
	"shoulder.L": Vector3(0.185, 1.395, -0.015), "shoulder.R": Vector3(-0.185, 1.395, -0.015),
	"hand.L": Vector3(0.285, 0.77, 0.01), "hand.R": Vector3(-0.285, 0.77, 0.01),
	"toe.L": Vector3(0.112, 0.035, 0.2), "toe.R": Vector3(-0.112, 0.035, 0.2),
	"hem.F": Vector3(0, 0.875, 0.118), "hem.B": Vector3(0, 0.875, -0.108), "strap2": Vector3(0.182, 0.785, 0.048),
}

## character-creation parameters (1.0 = Zeke default)
## Body sliders are multipliers; the rest are creation options (presets and colours), the same split
## a creation screen exposes: Basic / Body / Face / Hair / Outfit.
const CANONICAL_HEAD := 0.89

var P := {"height": 1.0, "shoulder": 1.04, "chest": 1.0, "waist": 0.95, "muscle": 1.0, "limb": 0.97, "head": CANONICAL_HEAD, "hands": 1.16,
	"outfit": "navy", "hair_style": "crop", "hair_color": HAIR, "skin_color": SKIN, "iris_color": IRIS, "eye": 0, "brow": 0}

var heads := {}
var tails := {}
var global_rest := {}
var bone_index := {}
var ring_positions := {}
var parts: Array = []  # {mat, verts, idx, cols, bones (Array[String]), rigid (String)}


func build(params := {}) -> Node3D:
	for k in params:
		P[k] = params[k]
	_setup_bones()
	var root := Node3D.new()
	root.name = "ZekeProc"
	var skel := Skeleton3D.new()
	skel.name = "Skeleton3D"
	root.add_child(skel)
	for b in BONES:
		var i := skel.add_bone(b[0])
		bone_index[b[0]] = i
		if b[1] != "":
			skel.set_bone_parent(i, bone_index[b[1]])
	for b in BONES:
		var g: Transform3D = global_rest[b[0]]
		var loc := g
		if b[1] != "":
			loc = (global_rest[b[1]] as Transform3D).affine_inverse() * g
		var i: int = bone_index[b[0]]
		skel.set_bone_rest(i, loc)
		skel.set_bone_pose(i, loc)
	_make_body()
	for side in ring_positions:
		var hand: String = "hand." + side
		var attachment := BoneAttachment3D.new()
		attachment.name = "Grip" + side
		attachment.bone_name = hand
		skel.add_child(attachment)
		var ring := Marker3D.new()
		ring.name = "Ring"
		attachment.add_child(ring)
		var wrist: Vector3 = heads[hand]
		var center := wrist + (Vector3(ring_positions[side]) - wrist) * float(P.hands)
		ring.position = (global_rest[hand] as Transform3D).affine_inverse() * center
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = _assemble()
	var skin := Skin.new()
	for b in BONES:
		skin.add_named_bind(b[0], (global_rest[b[0]] as Transform3D).affine_inverse())
	mi.skin = skin
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	_apply_materials(mi)
	_add_springs(skel)
	root.scale = Vector3.ONE * float(P.height)
	return root


func _add_springs(skel: Skeleton3D) -> void:
	# secondary motion: shirt hem front/back and the pouch strap lag, swing and settle
	var sp := SpringBoneSimulator3D.new()
	sp.name = "Cloth"
	skel.add_child(sp)
	var cfg := [["hem.F", "hem.F", 2.2, 0.55, 0.4], ["hem.B", "hem.B", 2.2, 0.55, 0.4], ["strap1", "strap2", 0.9, 0.35, 1.0]]
	sp.setting_count = cfg.size()
	for i in cfg.size():
		var c: Array = cfg[i]
		sp.set_root_bone_name(i, c[0])
		sp.set_end_bone_name(i, c[1])
		sp.set_extend_end_bone(i, true)
		sp.set_end_bone_length(i, 0.06)
		sp.set_stiffness(i, c[2])
		sp.set_drag(i, c[3])
		sp.set_gravity(i, c[4])


func _setup_bones() -> void:
	var sh := float(P.shoulder)
	for b in BONES:
		var h: Vector3 = b[2]
		if b[0].begins_with("upper_arm") or b[0].begins_with("forearm") or b[0].begins_with("hand"):
			h.x *= sh
		heads[b[0]] = h
	for b in BONES:
		if TAILS.has(b[0]):
			var tl: Vector3 = TAILS[b[0]]
			if b[0].begins_with("hand") or b[0].begins_with("shoulder"):
				tl.x *= sh
			tails[b[0]] = tl
	for b in BONES:
		if b[1] != "" and not tails.has(b[1]):
			tails[b[1]] = heads[b[0]]
	for b in BONES:
		var h: Vector3 = heads[b[0]]
		var t: Vector3 = tails[b[0]]
		var y := (t - h).normalized()
		var ref := Vector3(0, 0, 1)
		if absf(y.dot(ref)) > 0.7:
			ref = Vector3(0, 1, 0)
		var x := y.cross(ref).normalized()
		var z := x.cross(y).normalized()
		global_rest[b[0]] = Transform3D(Basis(x, y, z), h)


# ---------------------------------------------------------------- geometry helpers

## rings: Array of [center, u(axis for rx), v(axis for ry), rx, ry_pos, ry_neg]
func _loft(mat: String, rings: Array, n: int, bones: Array, rigid := "", cap0 := true, cap1 := true,
		a0 := 0.0, a1 := TAU, sexp := 2.0, col := Color.WHITE, cols: Array = []) -> void:
	var verts := PackedVector3Array()
	var cvals := PackedColorArray()
	var closed := is_equal_approx(a1 - a0, TAU)
	var nn := n if closed else n + 1
	for ri in rings.size():
		var r: Array = rings[ri]
		var c: Vector3 = r[0]
		var u: Vector3 = r[1]
		var v: Vector3 = r[2]
		var rcol: Color = cols[ri] if cols.size() > ri else col
		for j in nn:
			var a := a0 + (a1 - a0) * float(j) / float(n)
			var ca := cos(a)
			var sa := sin(a)
			var cx := signf(ca) * pow(absf(ca), 2.0 / sexp)
			var cy := signf(sa) * pow(absf(sa), 2.0 / sexp)
			var ry: float = r[4] if cy > 0.0 else r[5]
			verts.append(c + u * float(r[3]) * cx + v * ry * cy)
			cvals.append(rcol)
	var idx := PackedInt32Array()
	var refs: Array[Vector3] = []
	for ri in rings.size() - 1:
		var refp: Vector3 = ((rings[ri][0] as Vector3) + (rings[ri + 1][0] as Vector3)) * 0.5
		for j in n:
			var a := ri * nn + j
			var b := ri * nn + (j + 1) % nn
			var c2 := (ri + 1) * nn + (j + 1) % nn
			var d := (ri + 1) * nn + j
			_tri(idx, verts, a, b, c2, refp)
			_tri(idx, verts, a, c2, d, refp)
	if closed:
		var m := rings.size()
		if cap0:
			var ci := verts.size()
			var c0: Vector3 = rings[0][0]
			var t0: Vector3 = ((rings[1][0] as Vector3) - c0).normalized()
			verts.append(c0 - t0 * 0.002)
			cvals.append(cvals[0])
			for j in n:
				_tri(idx, verts, ci, j, (j + 1) % nn, c0 + t0 * 0.05)
		if cap1:
			var ci2 := verts.size()
			var c1: Vector3 = rings[m - 1][0]
			var t1: Vector3 = (c1 - (rings[m - 2][0] as Vector3)).normalized()
			verts.append(c1 + t1 * 0.002)
			cvals.append(cvals[cvals.size() - 1])
			var base := (m - 1) * nn
			for j in n:
				_tri(idx, verts, ci2, base + j, base + (j + 1) % nn, c1 - t1 * 0.05)
	parts.append({"mat": mat, "verts": verts, "idx": idx, "cols": cvals, "bones": bones, "rigid": rigid})


func _tri(idx: PackedInt32Array, verts: PackedVector3Array, a: int, b: int, c: int, inside: Vector3) -> void:
	var n := (verts[b] - verts[a]).cross(verts[c] - verts[a])
	var cen := (verts[a] + verts[b] + verts[c]) / 3.0
	# Godot front faces are clockwise seen from outside
	if n.dot(cen - inside) > 0.0:
		idx.append_array([a, c, b])
	else:
		idx.append_array([a, b, c])


## tube along a polyline with per-point radii [rx, ry] (ry along `hint` projected off the tangent)
func _tube(mat: String, pts: Array, radii: Array, n: int, bones: Array, rigid := "", hint := Vector3(0, 0, 1),
		sexp := 2.0, cap0 := true, cap1 := true, col := Color.WHITE, cols: Array = []) -> void:
	var rings: Array = []
	var prev := hint
	for i in pts.size():
		var t: Vector3
		if i == 0:
			t = (pts[1] as Vector3) - (pts[0] as Vector3)
		elif i == pts.size() - 1:
			t = (pts[i] as Vector3) - (pts[i - 1] as Vector3)
		else:
			t = (pts[i + 1] as Vector3) - (pts[i - 1] as Vector3)
		t = t.normalized()
		var v := hint - t * hint.dot(t)
		if v.length() < 0.05:
			v = prev - t * prev.dot(t)
		v = v.normalized()
		prev = v
		var u := v.cross(t).normalized()
		var r: Array = radii[i]
		var ryn: float = r[2] if r.size() > 2 else r[1]
		rings.append([pts[i], u, v, r[0], r[1], ryn])
	_loft(mat, rings, n, bones, rigid, cap0, cap1, 0.0, TAU, sexp, col, cols)


func _ball(mat: String, c: Vector3, r: Vector3, n: int, rigid: String, rings_n := 6, col := Color.WHITE) -> void:
	var rings: Array = []
	for i in rings_n + 1:
		var t := float(i) / float(rings_n)
		var ph := -PI * 0.5 + PI * t
		var y := sin(ph)
		var s := maxf(cos(ph), 0.001)
		rings.append([c + Vector3(0, r.y * y, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), r.x * s, r.z * s, r.z * s])
	_loft(mat, rings, n, [], rigid, true, true, 0.0, TAU, 2.0, col)


func _torus(mat: String, c: Vector3, axis: Vector3, R: float, r: float, n: int, m: int, rigid: String, bones := []) -> void:
	var a := axis.normalized()
	var u := a.cross(Vector3(0, 1, 0) if absf(a.y) < 0.9 else Vector3(1, 0, 0)).normalized()
	var v := a.cross(u).normalized()
	var pts: Array = []
	var radii: Array = []
	for i in m + 1:
		var t := TAU * float(i) / float(m)
		pts.append(c + (u * cos(t) + v * sin(t)) * R)
		radii.append([r, r])
	_tube(mat, pts, radii, n, bones, rigid, a, 2.0, false, false)


## head surface (front) z at x,y for decal projection
func _head_z(x: float, y: float) -> float:
	var p := _head_profile(y)
	var rx: float = p[0]
	var rz: float = p[1]
	var k := clampf(x / rx, -0.999, 0.999)
	return float(p[3]) + rz * sqrt(1.0 - k * k)


const HEAD_PROF := [  # y, rx, rz_front, rz_back, z_center
	[1.522, 0.016, 0.016, 0.014, 0.042],
	[1.538, 0.042, 0.048, 0.04, 0.036],
	[1.558, 0.066, 0.074, 0.066, 0.024],
	[1.585, 0.084, 0.092, 0.086, 0.012],
	[1.605, 0.092, 0.099, 0.094, 0.008],
	[1.63, 0.097, 0.103, 0.105, 0.005],
	[1.675, 0.102, 0.106, 0.112, 0.0],
	[1.72, 0.1, 0.103, 0.112, -0.004],
	[1.76, 0.088, 0.09, 0.1, -0.008],
	[1.79, 0.062, 0.064, 0.072, -0.01],
	[1.808, 0.028, 0.03, 0.032, -0.01],
]


func _head_profile(y: float) -> Array:
	for i in HEAD_PROF.size() - 1:
		var a: Array = HEAD_PROF[i]
		var b: Array = HEAD_PROF[i + 1]
		if y <= b[0]:
			var t := clampf((y - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
			return [lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t), lerpf(a[4], b[4], t)]
	var l: Array = HEAD_PROF[HEAD_PROF.size() - 1]
	return [l[1], l[2], l[3], l[4]]


func _decal(mat: String, cx: float, cy: float, w: float, h: float, n := 12, lift := 0.0025, squash_top := 1.0) -> void:
	# ellipse patch projected onto the head front
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var cz := _head_z(cx, cy) + lift
	verts.append(Vector3(cx, cy, cz))
	cols.append(Color.WHITE)
	for j in n:
		var a := TAU * float(j) / float(n)
		var x := cx + cos(a) * w * 0.5
		var s := sin(a)
		var y := cy + s * h * 0.5 * (squash_top if s > 0.0 else 1.0)
		verts.append(Vector3(x, y, _head_z(x, y) + lift))
		cols.append(Color.WHITE)
	var idx := PackedInt32Array()
	for j in n:
		_tri(idx, verts, 0, 1 + j, 1 + (j + 1) % n, Vector3(cx, cy, cz - 0.05))
	parts.append({"mat": mat, "verts": verts, "idx": idx, "cols": cols, "bones": [], "rigid": "head"})


func _strip(mat: String, pts: Array, widths: Array, lift := 0.003) -> void:
	# thin ribbon on the face (brows, lash lines, mouth), pts are (x, y)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	for i in pts.size():
		var p: Vector2 = pts[i]
		var d: Vector2
		if i == 0:
			d = (pts[1] as Vector2) - p
		elif i == pts.size() - 1:
			d = p - (pts[i - 1] as Vector2)
		else:
			d = (pts[i + 1] as Vector2) - (pts[i - 1] as Vector2)
		var nrm := Vector2(-d.y, d.x).normalized() * float(widths[i]) * 0.5
		for s in [1.0, -1.0]:
			var q: Vector2 = p + nrm * s
			verts.append(Vector3(q.x, q.y, _head_z(q.x, q.y) + lift))
			cols.append(Color.WHITE)
	var idx := PackedInt32Array()
	for i in pts.size() - 1:
		var a := i * 2
		var inside := Vector3((pts[i] as Vector2).x, (pts[i] as Vector2).y, 0.0)
		_tri(idx, verts, a, a + 1, a + 3, inside)
		_tri(idx, verts, a, a + 3, a + 2, inside)
	parts.append({"mat": mat, "verts": verts, "idx": idx, "cols": cols, "bones": [], "rigid": "head"})


# ---------------------------------------------------------------- the character

func _make_body() -> void:
	if str(P.outfit) == "base":
		_make_base()
		return
	_make_outfit_navy()


const TORSO := [  # y, rx, rz_front, rz_back, zc : shoulders wide, waist narrow, chest forward
		[0.93, 0.15, 0.098, 0.098, 0.0], [0.99, 0.138, 0.092, 0.094, 0.0], [1.06, 0.13, 0.09, 0.09, -0.002],
		[1.13, 0.138, 0.096, 0.094, -0.004], [1.21, 0.156, 0.108, 0.102, -0.006], [1.29, 0.172, 0.117, 0.106, -0.008],
		[1.35, 0.178, 0.113, 0.104, -0.01], [1.385, 0.172, 0.1, 0.098, -0.012], [1.41, 0.161, 0.086, 0.086, -0.012],
		[1.426, 0.144, 0.078, 0.079, -0.012], [1.436, 0.119, 0.069, 0.071, -0.012],
		[1.445, 0.090, 0.063, 0.065, -0.011], [1.455, 0.065, 0.057, 0.059, -0.01], [1.47, 0.05, 0.05, 0.05, -0.008],
	]

# Scale one anatomical cross-section for both skin and knit. The polo gains
# ease at the waist and extends over the belt, tapering back into the collar.
func _torso_profile(clothed: bool) -> Array:
	var rows: Array = []
	for source in TORSO:
		var y := float(source[0])
		var chest := smoothstep(1.12, 1.30, y)
		var width := lerpf(P.waist, P.chest * lerpf(1.0, P.shoulder, smoothstep(1.30, 1.39, y)), chest)
		var depth := lerpf(P.waist, P.chest * lerpf(1.0, P.muscle, 0.4), chest)
		var ease := 0.0
		if clothed:
			ease = lerpf(0.015, 0.005, smoothstep(1.05, 1.38, y))
			if rows.is_empty():
				y = 0.952
		rows.append([y, source[1] * width + ease, source[2] * depth + ease, source[3] * depth + ease, source[4]])
	return rows


func _torso_rings(profile: Array) -> Array:
	var rings: Array = []
	for r in profile:
		rings.append([Vector3(0, r[0], r[4]), Vector3.RIGHT, Vector3.BACK, r[1], r[2], r[3]])
	return rings


func _make_base() -> void:
	# The base body: what every created character starts from. Clothes replace the skin they cover.
	var X := Vector3(1, 0, 0)
	var Z := Vector3(0, 0, 1)
	var tp := _torso_profile(false)
	var rings := _torso_rings(tp)
	_loft("skin", rings, 30, ["hips", "spine", "chest", "neck", "shoulder.L", "shoulder.R"], "", true, false, 0.0, TAU, 2.15)
	# anatomy drawn as thin shade lines, the way cel anime bodies are defined
	var mu := clampf(float(P.muscle), 0.6, 1.5)
	for s in [1.0, -1.0]:
		_strip_body("skin_sh", [_tpt(0.12 * s, 1.402, tp), _tpt(0.5 * s, 1.408, tp), _tpt(0.95 * s, 1.398, tp)], 0.005, ["chest"])
		_strip_body("skin_sh", [_tpt(0.1 * s, 1.262, tp), _tpt(0.5 * s, 1.25, tp), _tpt(0.95 * s, 1.272, tp)], 0.005 * mu, ["chest"])
		_strip_body("skin_sh", [_tpt(0.5 * s, 1.17, tp), _tpt(0.55 * s, 1.1, tp), _tpt(0.45 * s, 1.02, tp)], 0.004 * mu, ["spine"])
		_strip_body("skin_sh", [_tpt(0.9 * s, 1.0, tp), _tpt(0.6 * s, 0.965, tp), _tpt(0.3 * s, 0.94, tp)], 0.004, ["hips", "spine"])
		_strip_body("skin_sh", [_tpt(PI - 0.35 * s, 1.33, tp), _tpt(PI - 0.6 * s, 1.27, tp), _tpt(PI - 0.5 * s, 1.21, tp)], 0.004, ["chest"])
	_strip_body("skin_sh", [_tpt(0.0, 1.36, tp), _tpt(0.0, 1.3, tp), _tpt(0.0, 1.24, tp)], 0.003, ["chest"])
	_strip_body("skin_sh", [_tpt(0.0, 1.19, tp), _tpt(0.0, 1.11, tp), _tpt(0.0, 1.035, tp)], 0.003 * mu, ["spine"])
	_strip_body("skin_sh", [_tpt(0.0, 1.012, tp), _tpt(0.0, 0.998, tp)], 0.007, ["spine"])
	_strip_body("skin_sh", [_tpt(PI, 1.37, tp), _tpt(PI, 1.2, tp), _tpt(PI, 1.0, tp)], 0.004, ["chest", "spine"])
	# neck
	_tube("skin", [Vector3(0, 1.42, -0.008), Vector3(0, 1.5, 0.0), Vector3(0, 1.545, 0.01)],
		[[0.05, 0.047], [0.047, 0.045], [0.045, 0.045]], 12, ["chest", "neck", "head"], "", Z, 2.0, false, false)
	# arms
	for side in ["L", "R"]:
		var s := 1.0 if side == "L" else -1.0
		var sh: Vector3 = heads["upper_arm." + side]
		var el: Vector3 = heads["forearm." + side]
		var wr: Vector3 = heads["hand." + side]
		var am := float(P.limb) * float(P.muscle)
		var lb := float(P.limb)
		_tube("skin", [sh + Vector3(-0.085 * s, -0.012, 0.0), sh + Vector3(-0.049 * s, 0.002, 0.0), sh + Vector3(-0.021 * s, -0.005, 0), sh + Vector3(0.008 * s, -0.042, 0), sh.lerp(el, 0.45), el, el.lerp(wr, 0.25),
				el.lerp(wr, 0.7), wr + (wr - el).normalized() * 0.01],
			_scale_r([[0.02, 0.03], [0.038, 0.047], [0.050, 0.055], [0.057, 0.059], [0.052, 0.05], [0.041, 0.039], [0.045, 0.041], [0.036, 0.032], [0.031, 0.026]],
				[am, am, am, am, am, lb, am, lb, lb]), 16,
			["chest", "shoulder." + side, "upper_arm." + side, "forearm." + side, "hand." + side], "", Z, 2.0, true, false)
		_strip_body("skin_sh", [sh.lerp(el, 0.3) + Vector3(0.03 * s, 0, 0.045), sh.lerp(el, 0.5) + Vector3(0.012 * s, 0, 0.052)], 0.004, ["upper_arm." + side])
		_hand(side, s)
	_hip_yoke("navy")
	_tube("navy_d", [Vector3(0, 0.94, 0), Vector3(0, 0.97, 0)], [[0.156 * lerpf(1.0, float(P.waist), 0.6), 0.104, 0.103], [0.151 * lerpf(1.0, float(P.waist), 0.6), 0.1, 0.101]], 24,
		["hips", "spine"], "", Z, 2.3, false, false)
	_box("gold", Vector3(0, 0.955, 0.104), Vector3(0.026, 0.016, 0.006), "hips")
	for side in ["L", "R"]:
		var s := 1.0 if side == "L" else -1.0
		var hp: Vector3 = heads["thigh." + side]
		var kn: Vector3 = heads["shin." + side]
		var an: Vector3 = heads["foot." + side]
		var lm := float(P.limb) * float(P.muscle)
		var lb := float(P.limb)
		var pts := [hp.lerp(kn, 0.225), hp.lerp(kn, 0.33), hp.lerp(kn, 0.75), kn, kn.lerp(an, 0.3), kn.lerp(an, 0.75), an - Vector3(0, 0.044, 0)]
		_tube("skin", pts, _scale_r([[0.080, 0.086], [0.082, 0.088], [0.066, 0.07], [0.054, 0.057], [0.057, 0.064], [0.04, 0.043], [0.036, 0.04]],
			[lm, lm, lm, lb, lm, lb, lb]), 18, ["hips", "thigh." + side, "shin." + side, "foot." + side], "", Z, 2.0, false, false)
		var thigh_vertices: PackedVector3Array = parts.back().verts
		for j in 18:
			var vertex := thigh_vertices[j]
			vertex.y = 0.828 + 0.016 * clampf((vertex.x*s - 0.092) / (0.089*lm), -1.0, 1.0)
			thigh_vertices[j] = vertex
		parts.back().verts = thigh_vertices
		# kneecap marks
		_strip_body("skin_sh", [kn + Vector3(0.028 * s, 0.03, 0.05), kn + Vector3(0.0, 0.04, 0.058), kn + Vector3(-0.028 * s, 0.03, 0.05)], 0.004, ["thigh." + side, "shin." + side])
		_foot(side)
	_head()


# A continuous waist forks into two leg openings. The medial edges share the
# same saddle curve at x=0, with independent thigh weights below the fork.
func _hip_yoke(mat: String) -> void:
	var n := 32
	var width := lerpf(1.0, float(P.waist), 0.6)
	var thigh := float(P.limb) * float(P.muscle)
	for side in ["L", "R"]:
		var sign_x := 1.0 if side == "L" else -1.0
		var verts := PackedVector3Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for row in 4:
			for j in n:
				var a := TAU * j / n
				var outward := sin(a)
				var depth := cos(a)
				var outer := maxf(0.0, outward)
				var opening := Vector3(0.092 + 0.089 * thigh * outward, 0.82 + 0.016 * outward, 0.098 * thigh * depth)
				var fork := Vector3(0.161 * width * outer, 0.869 + 0.049 * absf(depth) + 0.044 * outer, 0.106 * depth)
				var waist := Vector3(0.149 * width * outer, 0.964, 0.098 * depth)
				var point := opening
				match row:
					1: point = opening.lerp(fork, 0.48)
					2: point = fork
					3: point = waist
				point.x *= sign_x
				verts.append(point)
				colors.append(Color.WHITE)
		for row in 3:
			for j in n:
				# Above the fork each half covers only its half of the waist.
				if row == 2 and j >= n / 2:
					continue
				var a := row*n+j
				var b := row*n+(j+1)%n
				var inside := Vector3(sign_x * 0.085, verts[a].y, 0)
				_tri(indices,verts,a,b,b+n,inside)
				_tri(indices,verts,a,b+n,a+n,inside)
		parts.append({"mat":mat, "verts":verts, "idx":indices, "cols":colors,
			"bones":["hips","thigh.L","thigh.R"], "rigid":"", "waist_pin":true})


func _foot(side: String) -> void:
	var fb := "foot." + side
	var tb := "toe." + side
	var x: float = (heads[fb] as Vector3).x
	var rings: Array = []
	for r in [[Vector3(x, 0.04, -0.06), 0.03, 0.036], [Vector3(x, 0.055, -0.02), 0.040, 0.060], [Vector3(x, 0.04, 0.04), 0.044, 0.04], [Vector3(x, 0.03, 0.09), 0.048, 0.028]]:
		rings.append([r[0], Vector3(1, 0, 0), Vector3(0, 1, 0), r[1], r[2], (r[0] as Vector3).y - 0.004])
	_loft("skin", rings, 12, [], fb, true, false, 0.0, TAU, 2.4)
	rings = []
	for r in [[Vector3(x, 0.03, 0.09), 0.048, 0.028], [Vector3(x, 0.024, 0.14), 0.046, 0.02], [Vector3(x, 0.02, 0.175), 0.036, 0.014]]:
		rings.append([r[0], Vector3(1, 0, 0), Vector3(0, 1, 0), r[1], r[2], (r[0] as Vector3).y - 0.004])
	_loft("skin", rings, 12, [], tb, false, true, 0.0, TAU, 2.4)


func _make_outfit_navy() -> void:
	var X := Vector3(1, 0, 0)
	var Z := Vector3(0, 0, 1)
	var torso_b := ["hips", "spine", "chest", "neck", "shoulder.L", "shoulder.R"]
	# --- polo torso: hem just over the belt to the collar
	var tp := _torso_profile(true)
	var rings := _torso_rings(tp)
	_loft("navy", rings, 28, torso_b, "", true, false, 0.0, TAU, 2.15)
	parts.back()["waist_pin"] = true
	# placket + collar
	_strip_body("navy_d", [_tpt(0, 1.43, tp), _tpt(0, 1.38, tp), _tpt(0, 1.33, tp)], 0.028, ["chest"])
	for s in [1.0, -1.0]:
		var pts := [Vector3(0.0, 1.45, 0.06), Vector3(0.045 * s, 1.465, 0.035), Vector3(0.07 * s, 1.465, -0.01),
			Vector3(0.055 * s, 1.47, -0.055), Vector3(0.0, 1.475, -0.07)]
		_tube("navy_d", pts, [[0.012, 0.022], [0.012, 0.024], [0.012, 0.022], [0.012, 0.02], [0.012, 0.02]], 5,
			["chest", "neck"], "", Vector3(0, 1, 0), 2.0, true, true)
	# folds and seams: side seams, waist pull folds where the shirt bags over the belt, back darts
	for s in [1.0, -1.0]:
		_strip_body("navy_d", [_tpt(PI * 0.5 * s, 0.92, tp), _tpt(PI * 0.5 * s, 1.1, tp), _tpt(PI * 0.5 * s, 1.3, tp)], 0.005, ["hips", "spine", "chest"])
		_strip_body("navy_d", [_tpt(1.15 * s, 0.97, tp), _tpt(0.95 * s, 1.03, tp), _tpt(0.7 * s, 1.07, tp)], 0.007, ["hips", "spine"])
		_strip_body("navy_d", [_tpt(1.3 * s, 1.01, tp), _tpt(1.1 * s, 1.08, tp), _tpt(0.85 * s, 1.13, tp)], 0.005, ["spine"])
		_strip_body("navy_d", [_tpt(PI - 0.5 * s, 0.94, tp), _tpt(PI - 0.45 * s, 1.08, tp), _tpt(PI - 0.4 * s, 1.2, tp)], 0.005, ["hips", "spine", "chest"])
		_strip_body("navy_d", [_tpt(0.55 * s, 1.24, tp), _tpt(0.7 * s, 1.3, tp), _tpt(0.95 * s, 1.34, tp)], 0.004, ["chest"])
	# buttons
	for k in 2:
		_ball("gold", _tpt(0, 1.415 - k * 0.04, tp) + Z * 0.002, Vector3(0.006, 0.006, 0.003), 6, "chest", 3)
	# --- neck
	_tube("skin", [Vector3(0, 1.42, -0.008), Vector3(0, 1.5, 0.0), Vector3(0, 1.545, 0.01)],
		[[0.05, 0.047], [0.047, 0.045], [0.045, 0.045]], 10, ["chest", "neck", "head"], "", Z, 2.0, false, false)
	# gold chain
	_torus("gold", Vector3(0, 1.455, 0.005), Vector3(0, 1, 0.35), 0.06, 0.004, 4, 20, "", ["chest", "neck"])
	# --- arms
	for side in ["L", "R"]:
		var s := 1.0 if side == "L" else -1.0
		var sh: Vector3 = heads["upper_arm." + side]
		var el: Vector3 = heads["forearm." + side]
		var wr: Vector3 = heads["hand." + side]
		var arm_b := ["chest", "shoulder." + side, "upper_arm." + side, "forearm." + side]
		var p0 := sh + Vector3(-0.079 * s, -0.002, 0.0)
		var p1 := sh.lerp(el, 0.45)
		var p2 := el
		var p3 := el.lerp(wr, 0.28)
		var p4 := el.lerp(wr, 0.42)
		var am := float(P.limb) * float(P.muscle)
		_tube("navy", [p0, sh + Vector3(-0.042 * s, 0.0, 0), sh + Vector3(-0.017 * s, -0.008, 0), sh + Vector3(0.01 * s, -0.045, 0), p1, p2, p3, p4],
			_scale_r([[0.024, 0.036], [0.046, 0.055], [0.056, 0.061], [0.065, 0.066], [0.06, 0.058], [0.053, 0.051], [0.057, 0.055], [0.052, 0.05]], [am, am, am, am, am, float(P.limb), float(P.limb), float(P.limb)]), 16,
			arm_b, "", Z, 2.0, true, false)
		# inner-elbow folds: the sleeve bunches where the arm bends
		var fw := Vector3(0, 0, 1)
		for k in 2:
			var c := el.lerp(sh, 0.07 + 0.08 * k)
			_strip_body("navy_d", [c + fw * 0.054 + Vector3(0.028 * s, 0.006, 0), c + fw * 0.06 + Vector3(0, -0.004, 0), c + fw * 0.054 + Vector3(-0.026 * s, 0.006, 0)],
				0.004, ["upper_arm." + side, "forearm." + side])
		# pushed-up sleeve rolls
		_torus("navy_d", el.lerp(wr, 0.4), wr - el, 0.05, 0.012, 5, 12, "", ["forearm." + side])
		_torus("navy_d", el.lerp(wr, 0.33), wr - el, 0.054, 0.011, 5, 12, "", ["forearm." + side])
		# forearm skin
		_tube("skin", [el.lerp(wr, 0.3), el.lerp(wr, 0.7), wr + (wr - el).normalized() * 0.01],
			_scale_r([[0.044, 0.04], [0.038, 0.033], [0.032, 0.026]], [am, float(P.limb), float(P.limb)]), 12, ["forearm." + side, "hand." + side], "", Z, 2.0, false, false)
		_hand(side, s)
	# --- pelvis / trousers
	_hip_yoke("trou")
	for side in ["L", "R"]:
		var s := 1.0 if side == "L" else -1.0
		var hp: Vector3 = heads["thigh." + side]
		var kn: Vector3 = heads["shin." + side]
		var an: Vector3 = heads["foot." + side]
		var leg_b := ["hips", "thigh." + side, "shin." + side]
		var pts := [hp + Vector3(-0.012 * s, 0.03, 0), hp.lerp(kn, 0.35), hp.lerp(kn, 0.75),
			kn + Vector3(0, 0.042, 0.001), kn + Vector3(0.002*s, 0.022, 0.004),
			kn, kn.lerp(an, 0.12), kn.lerp(an, 0.4),
			kn.lerp(an, 0.8), an + Vector3(0, 0.035, 0)]
		var lm := float(P.limb) * float(P.muscle)
		_tube("trou", pts, _scale_r([[0.09, 0.092], [0.086, 0.09], [0.073, 0.075], [0.069, 0.071], [0.071, 0.075], [0.066, 0.068], [0.064, 0.071], [0.065, 0.067], [0.06, 0.062], [0.064, 0.066]],
			[lm, lm, lm, float(P.limb), float(P.limb), float(P.limb), float(P.limb), lm, float(P.limb), float(P.limb)]), 18, leg_b, "", Z, 2.0, false, false)
		parts.back()["fold_side"] = side
		# turned-up cuff
		_tube("navy_d", [an + Vector3(0, 0.025, 0.004), an + Vector3(0, 0.075, 0.004)], [[0.07, 0.072], [0.069, 0.071]], 14,
			["shin." + side], "", Z, 2.0, false, false)
		# crease line down the front
		_strip_body("navy_d", [hp.lerp(kn, 0.2) + Vector3(0, 0, 0.088), kn + Vector3(0, 0, 0.069), an + Vector3(0, 0.08, 0.071)], 0.006,
			["thigh." + side, "shin." + side])
		# front pocket openings
		_strip_body("navy_d", [Vector3(0.105 * s, 0.9, 0.1), Vector3(0.135 * s, 0.85, 0.09), Vector3(0.155 * s, 0.8, 0.07)], 0.006, ["hips", "thigh." + side])
		_shoe(side, s)
	# --- belt, buckle, pouch
	# Both edges clear the tucked polo and trouser waistband on this build.
	var belt_x := maxf(tp[0][1], 0.161 * lerpf(1.0, P.waist, 0.6)) + 0.006
	var front := maxf(tp[0][2], 0.106) + 0.005
	var back := maxf(tp[0][3], 0.106) + 0.005
	_tube("belt", [Vector3(0, 0.927, 0), Vector3(0, 0.969, 0)],
		[[belt_x, front, back], [belt_x, front, back]], 32, [], "hips", Z, 2.4)
	# Trouser loops rise from the waistband, wrap over the leather and
	# return to the waistband. Place them on the same superellipse as the belt.
	for angle in [-2.35, -0.84, 0.84, 2.35, PI]:
		var x := signf(sin(angle))*pow(absf(sin(angle)),2.0/2.4)
		var z := signf(cos(angle))*pow(absf(cos(angle)),2.0/2.4)
		var surface := Vector3(belt_x*x, 0.948, (front if z>0 else back)*z)
		var normal := Vector3(x,0,z).normalized()
		var path := [surface-normal*0.005+Vector3.DOWN*0.026,
			surface+normal*0.004+Vector3.DOWN*0.018,
			surface+normal*0.004+Vector3.UP*0.018,
			surface-normal*0.005+Vector3.UP*0.024]
		_tube("trou",path,[[0.006,0.002],[0.007,0.003],[0.007,0.003],[0.006,0.002]],
			8,[], "hips",normal,3.0)
	_box("gold", Vector3(0, 0.948, front+0.005), Vector3(0.05, 0.036, 0.012), "hips")
	_box("belt", Vector3(0, 0.948, front+0.012), Vector3(0.03, 0.019, 0.004), "hips")
	_box("belt", Vector3(0.14, 0.9, 0.07), Vector3(0.055, 0.07, 0.035), "hips", 0.55)
	_box("belt", Vector3(0.14, 0.932, 0.09), Vector3(0.058, 0.025, 0.012), "hips", 0.55)
	_ball("gold", Vector3(0.14, 0.925, 0.097), Vector3(0.006, 0.006, 0.003), 6, "hips", 3)
	_tube("belt", [Vector3(0.175, 0.89, 0.05), Vector3(0.18, 0.84, 0.05), Vector3(0.182, 0.79, 0.048)],
		[[0.012, 0.004], [0.012, 0.004], [0.012, 0.004]], 4, ["strap1", "strap2"], "", Vector3(1, 0, 0.4), 4.0)
	_box("gold", Vector3(0.182, 0.79, 0.048), Vector3(0.022, 0.014, 0.008), "strap2")
	_head()


func _tpt(a: float, y: float, tp: Array) -> Vector3:
	# point on the torso surface at angle a (0 = front) and height y, slightly proud of the cloth
	for i in tp.size() - 1:
		var ra: Array = tp[i]
		var rb: Array = tp[i + 1]
		if y <= float(rb[0]):
			var t := clampf((y - float(ra[0])) / (float(rb[0]) - float(ra[0])), 0.0, 1.0)
			var rx := lerpf(ra[1], rb[1], t) + 0.002
			var ca := cos(a)
			var rz := (lerpf(ra[2], rb[2], t) if ca > 0.0 else lerpf(ra[3], rb[3], t)) + 0.002
			var e := 2.0 / 2.15
			var sx := signf(sin(a)) * pow(absf(sin(a)), e)
			var sz := signf(ca) * pow(absf(ca), e)
			return Vector3(sx * rx, y, lerpf(ra[4], rb[4], t) + sz * rz)
	return Vector3(0, y, 0)


func _scale_r(r: Array, k: Array) -> Array:
	var o: Array = []
	for i in r.size():
		var a: Array = r[i]
		var m: float = k[i]
		var b: Array = []
		for v in a:
			b.append(float(v) * m)
		o.append(b)
	return o


func _strip_body(mat: String, pts: Array, w: float, bones: Array) -> void:
	var radii: Array = []
	for p in pts:
		radii.append([w * 0.5, 0.004])
	_tube(mat, pts, radii, 4, bones, "", Vector3(0, 0, 1), 4.0, false, false)


func _box(mat: String, c: Vector3, size: Vector3, rigid: String, yaw := 0.0) -> void:
	var b := Basis(Vector3(0, 1, 0), yaw)
	var h := size * 0.5
	var rings := [
		[c + b * Vector3(0, -h.y, 0), b * Vector3(1, 0, 0), b * Vector3(0, 0, 1), h.x * 1.0, h.z, h.z],
		[c + b * Vector3(0, h.y, 0), b * Vector3(1, 0, 0), b * Vector3(0, 0, 1), h.x * 1.0, h.z, h.z],
	]
	_loft(mat, rings, 4, [], rigid, true, true, PI * 0.25, PI * 0.25 + TAU, 2.0)


func _hand(side: String, s: float) -> void:
	var hb := "hand." + side
	var w: Vector3 = heads[hb]
	var t: Vector3 = tails[hb]
	var down := (t - w).normalized()
	var fwd := Vector3(0, 0, 1)
	var out := Vector3(s, 0, 0)
	# palm: flattened block, thick toward the thumb side
	var palm_c := w + down * 0.045
	_tube("skin", [w - down * 0.012, w + down * 0.014, palm_c, w + down * 0.085],
		[[0.024, 0.026], [0.025, 0.034], [0.028, 0.044], [0.021, 0.040]], 12, [], hb, fwd, 2.6, true, true)
	# four fingers, slightly curled toward the palm (+inward = -out)
	for k in 4:
		var off := fwd * (0.03 - k * 0.02)
		var base := w + down * 0.082 + off
		var mid := base + down * 0.03 - out * 0.006
		var lengths := [0.023, 0.029, 0.025, 0.014]
		var tip := mid + down * float(lengths[k]) - out * 0.014
		_tube("skin", [base, mid, tip], [[0.01, 0.0095], [0.0095, 0.009], [0.008, 0.0075]], 6, [], hb, out, 2.0, true, true)
		if (side == "L" and k == 1) or (side == "R" and k == 2):
			ring_positions[side] = base.lerp(mid, 0.45)
			_torus("gold", base.lerp(mid, 0.45), mid - base, 0.0125 if side == "R" else 0.012, 0.0048 if side == "R" else 0.0038, 4, 10, hb)
			if side == "L":
				_box("gold", base.lerp(mid, 0.45) - out * 0.012, Vector3(0.016, 0.016, 0.006), hb)
	# thumb
	var tb := w + down * 0.03 + fwd * 0.038 - out * 0.01
	_tube("skin", [tb, tb + down * 0.025 + fwd * 0.012 - out * 0.012, tb + down * 0.045 + fwd * 0.01 - out * 0.02],
		[[0.012, 0.011], [0.011, 0.01], [0.009, 0.0085]], 6, [], hb, out, 2.0, true, true)


func _shoe(side: String, s: float) -> void:
	var fb := "foot." + side
	var tb := "toe." + side
	var an: Vector3 = heads[fb]
	var x := an.x
	# chunky loafer upper, rigid on foot, toe box on toe bone
	var up := [
		[Vector3(x, 0.07, -0.075), 0.048, 0.05], [Vector3(x, 0.075, -0.04), 0.055, 0.06],
		[Vector3(x, 0.07, 0.02), 0.058, 0.055], [Vector3(x, 0.06, 0.08), 0.058, 0.045],
	]
	var rings: Array = []
	for r in up:
		rings.append([r[0], Vector3(1, 0, 0), Vector3(0, 1, 0), r[1], r[2], 0.035])
	_loft("shoe", rings, 12, [], fb, true, false, 0.0, TAU, 2.6)
	var toe_r := [
		[Vector3(x, 0.06, 0.08), 0.058, 0.045], [Vector3(x, 0.056, 0.13), 0.056, 0.038], [Vector3(x, 0.05, 0.17), 0.048, 0.03],
		[Vector3(x, 0.045, 0.192), 0.03, 0.022],
	]
	rings = []
	for r in toe_r:
		rings.append([r[0], Vector3(1, 0, 0), Vector3(0, 1, 0), r[1], r[2], 0.03])
	_loft("shoe", rings, 12, [], tb, false, true, 0.0, TAU, 2.6)
	# loafer strap
	_box("shoe_d", Vector3(x, 0.098, 0.07), Vector3(0.09, 0.012, 0.03), fb)
	# chunky sole: heel part on foot, front on toe
	_box("sole", Vector3(x, 0.018, -0.03), Vector3(0.112, 0.036, 0.13), fb)
	_box("sole", Vector3(x, 0.016, 0.115), Vector3(0.11, 0.032, 0.17), tb)


func _head() -> void:
	var rings: Array = []
	var hy := 1.522
	while hy < 1.808:
		var hp := _head_profile(hy)
		rings.append([Vector3(0, hy, hp[3]), Vector3(1, 0, 0), Vector3(0, 0, 1), hp[0], hp[1], hp[2]])
		hy += 0.0095
	var hl := _head_profile(1.808)
	rings.append([Vector3(0, 1.808, hl[3]), Vector3(1, 0, 0), Vector3(0, 0, 1), hl[0], hl[1], hl[2]])
	_loft("skin", rings, 30, [], "head", true, true)
	# ears
	for s in [1.0, -1.0]:
		_ball("skin", Vector3(0.096 * s, 1.632, -0.008), Vector3(0.013, 0.03, 0.022), 8, "head", 5)
		_ball("skin_sh", Vector3(0.105 * s, 1.632, -0.004), Vector3(0.005, 0.018, 0.011), 6, "head", 3)
	# nose: small anime tip, one shadowed side plane and a soft shadow underneath
	_strip("skin_sh", [Vector2(-0.004, 1.648), Vector2(-0.006, 1.628), Vector2(-0.008, 1.612)], [0.002, 0.0035, 0.004], 0.0022)
	_decal("skin_sh", 0.0, 1.6015, 0.017, 0.0045, 10, 0.0026)
	# eyes: white, iris, highlight, heavy upper lash line, brows
	for s in [1.0, -1.0]:
		var ex: float = 0.04 * s
		var ey := 1.645
		# eye presets: 0 confident, 1 round and open, 2 narrow and sharp
		var ev: Array = [[0.037, 0.026, 0.82, 0.02, 0.025], [0.038, 0.033, 1.0, 0.023, 0.03], [0.04, 0.019, 0.7, 0.019, 0.019]][clampi(int(P.eye), 0, 2)]
		_decal("eye_w", ex, ey, ev[0], ev[1], 16, 0.0025, ev[2])
		_decal("iris", ex - 0.002 * s, ey - 0.0015, ev[3], ev[4], 14, 0.0035)
		_decal("ink", ex - 0.002 * s, ey - 0.0015, float(ev[3]) * 0.45, float(ev[4]) * 0.48, 10, 0.0042)
		_decal("eye_w", ex + 0.004 * s, ey + 0.006, 0.0065, 0.0065, 8, 0.005)
		_decal("eye_w", ex - 0.006 * s, ey - 0.007, 0.003, 0.003, 6, 0.005)
		_strip("ink", [Vector2(ex - 0.02 * s, ey + 0.004), Vector2(ex - 0.006 * s, ey + 0.012), Vector2(ex + 0.012 * s, ey + 0.011),
			Vector2(ex + 0.021 * s, ey + 0.002)], [0.003, 0.0055, 0.005, 0.0035], 0.004)
		# lower lash at the outer corner + crease above the lid
		_strip("ink", [Vector2(ex + 0.006 * s, ey - 0.011), Vector2(ex + 0.016 * s, ey - 0.008), Vector2(ex + 0.021 * s, ey - 0.002)],
			[0.0012, 0.002, 0.0015], 0.0038)
		_strip("skin_sh", [Vector2(ex - 0.014 * s, ey + 0.017), Vector2(ex + 0.002 * s, ey + 0.02), Vector2(ex + 0.016 * s, ey + 0.016)],
			[0.001, 0.002, 0.001], 0.003)
		# tapered, slightly arched brows (thick at the inner end)
		var bv := clampi(int(P.brow), 0, 2)
		if bv == 0:
			_strip("brow", [Vector2(ex - 0.022 * s, ey + 0.029), Vector2(ex - 0.008 * s, ey + 0.036), Vector2(ex + 0.008 * s, ey + 0.037),
				Vector2(ex + 0.024 * s, ey + 0.03)], [0.0095, 0.009, 0.007, 0.003], 0.0035)
		elif bv == 1:  # straight and heavy
			_strip("brow", [Vector2(ex - 0.022 * s, ey + 0.033), Vector2(ex, ey + 0.035), Vector2(ex + 0.023 * s, ey + 0.034)],
				[0.011, 0.011, 0.008], 0.0035)
		else:  # sharp, angled down to the nose
			_strip("brow", [Vector2(ex - 0.022 * s, ey + 0.026), Vector2(ex - 0.004 * s, ey + 0.035), Vector2(ex + 0.024 * s, ey + 0.041)],
				[0.008, 0.007, 0.002], 0.0035)
	# mouth: small confident smile
	_strip("lip", [Vector2(-0.02, 1.583), Vector2(-0.008, 1.5805), Vector2(0.0, 1.5805), Vector2(0.008, 1.5805), Vector2(0.02, 1.584)],
		[0.0018, 0.003, 0.0032, 0.003, 0.0018], 0.003)
	_decal("skin_sh", 0.0, 1.5705, 0.016, 0.004, 10, 0.0025)

	_hair()


func _hairline(a: float) -> float:
	# a = angle around the head, 0 = front (+Z), PI = back. Height where hair starts.
	var f := (1.0 + cos(a)) * 0.5  # 1 front .. 0 back
	var side := absf(sin(a))
	return lerpf(1.585, 1.735, f) + side * 0.025 * f


func _hair() -> void:
	# shell over the cranium: same rings as the head, pushed out (thicker on top), cut at the hairline.
	var n := 24
	var ys: Array = []
	var y := 1.58
	while y < 1.806:
		ys.append(y)
		y += 0.012
	ys.append(1.806)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var keep: Array = []
	for yi in ys.size():
		var yy: float = ys[yi]
		var p := _head_profile(yy)
		var thick := 0.004 + clampf((yy - 1.66) / 0.12, 0.0, 1.0) * 0.016
		for j in n + 1:
			var a := TAU * float(j) / float(n)
			var sa := sin(a)
			var ca := cos(a)
			var rz: float = p[1] if ca > 0.0 else p[2]
			var k := 1.0 + thick / maxf(float(p[0]), 0.02)
			var lift := clampf((yy - 1.77) / 0.04, 0.0, 1.0) * 0.012
			verts.append(Vector3(sa * float(p[0]) * k, yy + lift, float(p[3]) + ca * rz * k))
			var fade_k := clampf((yy - _hairline(a)) / 0.05, 0.0, 1.0)
			cols.append(Color(1, 1, 1).lerp(Color(0.4, 0.4, 0.4), fade_k))
			keep.append(yy >= _hairline(a) - 0.004)
	# top cap point
	var top := verts.size()
	var pt := _head_profile(1.806)
	verts.append(Vector3(0, 1.806 + 0.02, float(pt[3])))
	cols.append(Color(0.4, 0.4, 0.4))
	var idx := PackedInt32Array()
	var inside := Vector3(0, 1.67, 0)
	for yi in ys.size() - 1:
		for j in n:
			var a := yi * (n + 1) + j
			var b := a + 1
			var c := a + n + 2
			var d := a + n + 1
			if keep[a] and keep[b] and keep[c] and keep[d]:
				_tri(idx, verts, a, b, c, inside)
				_tri(idx, verts, a, c, d, inside)
			elif keep[c] and keep[d] and (keep[a] or keep[b]):
				# soft ragged edge: one triangle where the hairline crosses
				if keep[a]:
					_tri(idx, verts, a, c, d, inside)
				else:
					_tri(idx, verts, b, c, d, inside)
	var last := (ys.size() - 1) * (n + 1)
	for j in n:
		_tri(idx, verts, top, last + j, last + j + 1, inside)
	parts.append({"mat": "hair", "verts": verts, "idx": idx, "cols": cols, "bones": [], "rigid": "head"})
	# swept clumps: flat tapered locks rooted in the shell, short on the faded sides, longer and
	# upswept on top/front. This is the silhouette move toward the Square Enix look (chunky readable
	# hair shapes) while staying a short crop.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var locks := []  # angle, y, length, lift (up), sweep (back)
	var spiky := str(P.hair_style) == "spiky"
	var hk := 1.9 if spiky else 1.0
	for i in 9:  # front fringe, swept up and back
		locks.append([(-0.9 + 1.8 * i / 8.0), 1.748, 0.04 * hk, 1.3, 0.55 if not spiky else 0.1])
	for i in 12:  # upper crown ring
		locks.append([TAU * i / 12.0 + 0.2, 1.775, 0.042 * hk, 0.6, 0.9])
	for i in 7:  # top
		locks.append([TAU * i / 7.0, 1.8, 0.036 * hk, 0.45 if not spiky else 0.9, 1.0])
	if spiky:
		for i in 9:  # long layered back
			locks.append([PI * 0.6 + PI * 0.8 * i / 8.0, 1.7, 0.09, -0.5, 0.8])
	for i in 10:  # sides/back above the fade, lie flat
		var a := PI * 0.45 + PI * 1.1 * i / 9.0
		locks.append([a, 1.735, 0.032, 0.1, 1.0])
	for L in locks:
		var a: float = L[0] + rng.randf_range(-0.08, 0.08)
		var yy: float = L[1] + rng.randf_range(-0.006, 0.006)
		var hp := _head_profile(yy)
		var ca := cos(a)
		var rz: float = hp[1] if ca > 0.0 else hp[2]
		var nrm := Vector3(sin(a) * float(hp[0]), 0.0, ca * rz).normalized()
		nrm = (nrm + Vector3(0, clampf((yy - 1.7) / 0.1, 0.0, 1.0), 0)).normalized()
		var base := Vector3(sin(a) * float(hp[0]), yy, float(hp[3]) + ca * rz) + nrm * 0.01
		var d := (nrm * 0.45 + Vector3.UP * float(L[3]) + Vector3(0, 0, -1) * float(L[4])).normalized()
		var ln: float = L[2] * rng.randf_range(0.8, 1.2)
		var bend := (d + Vector3(0, -0.25, -0.2)).normalized()
		_tube("hair", [base - d * 0.012, base + d * ln * 0.45, base + d * ln * 0.75 + bend * ln * 0.1, base + d * ln * 0.8 + bend * ln * 0.25],
			[[0.024, 0.009], [0.02, 0.008], [0.011, 0.005], [0.002, 0.001]], 6, [], "head", nrm, 2.0, true, false, Color.WHITE,
			[Color(0.4, 0.4, 0.4), Color(0.56, 0.54, 0.52) if yy > 1.74 else Color(0.4, 0.4, 0.4), Color(0.46, 0.45, 0.44), Color(0.4, 0.4, 0.4)])


# ---------------------------------------------------------------- weights + assembly

func _seg_dist(p: Vector3, b: String) -> float:
	var a: Vector3 = heads[b]
	var c: Vector3 = tails[b]
	var ab := c - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)



func _stylize(verts: PackedVector3Array, rigid: String) -> void:
	var piv := Vector3.ZERO
	var k := 1.0
	if rigid == "head":
		piv = Vector3(0, 1.52, 0.0); k = float(P.head)
	elif rigid.begins_with("hand."):
		piv = heads[rigid]; k = float(P.hands)
	else:
		return
	for i in verts.size():
		verts[i] = piv + (verts[i] - piv) * k


func _assemble() -> ArrayMesh:
	var by_mat := {}
	for pt in parts:
		if not by_mat.has(pt.mat):
			by_mat[pt.mat] = []
		by_mat[pt.mat].append(pt)
	var mesh := ArrayMesh.new()
	var names: Array = []
	for mat in by_mat:
		var V := PackedVector3Array()
		var N := PackedVector3Array()
		var C := PackedColorArray()
		var B := PackedInt32Array()
		var W := PackedFloat32Array()
		var I := PackedInt32Array()
		var fold_uv := PackedVector2Array()
		for pt in by_mat[mat]:
			var base := V.size()
			var verts: PackedVector3Array = (pt.verts as PackedVector3Array).duplicate()
			_stylize(verts, pt.rigid)
			if mat == "trou":
				if pt.has("fold_side"):
					var knee: Vector3 = heads["shin." + pt.fold_side]
					var side_sign := signf(knee.x)
					for v in verts:
						var local := (v - knee) / float(P.limb)
						# Encode back-to-front depth, side, and tilted fold height before skinning.
						var depth := local.z / 0.07
						var height := v.y - knee.y - local.x * side_sign * 0.14
						fold_uv.append(Vector2(depth + (4.0 if side_sign < 0.0 else 0.0), height))
				else:
					fold_uv.resize(base + verts.size())
			var idx: PackedInt32Array = pt.idx
			var nrm := PackedVector3Array()
			nrm.resize(verts.size())
			for k in range(0, idx.size(), 3):
				var a := idx[k]
				var b := idx[k + 1]
				var c := idx[k + 2]
				var fn := (verts[c] - verts[a]).cross(verts[b] - verts[a])
				nrm[a] += fn
				nrm[b] += fn
				nrm[c] += fn
			for k in verts.size():
				V.append(verts[k])
				N.append(nrm[k].normalized() if nrm[k].length() > 1e-9 else Vector3.UP)
				C.append((pt.cols as PackedColorArray)[k])
				var bi := [0, 0, 0, 0]
				var bw := [0.0, 0.0, 0.0, 0.0]
				if pt.get("waist_pin", false) and absf(verts[k].y - 0.958) < 0.014:
					bi[0] = bone_index["hips"]
					bw[0] = 1.0
				elif pt.rigid != "":
					bi[0] = bone_index[pt.rigid]
					bw[0] = 1.0
				else:
					var cand: Array = []
					for bn in pt.bones:
						var d := _seg_dist(verts[k], bn)
						var w := 1.0 / pow(d + 0.012, 5.0)
						if bn.begins_with("hem"):
							w *= clampf((0.985 - verts[k].y) / 0.07, 0.0, 1.0) * 0.6
							if w <= 0.0:
								continue
						cand.append([w, bone_index[bn]])
					cand.sort_custom(func(x, y): return x[0] > y[0])
					var tot := 0.0
					for q in mini(3, cand.size()):
						tot += float(cand[q][0])
					for q in mini(3, cand.size()):
						bi[q] = cand[q][1]
						bw[q] = float(cand[q][0]) / tot
				B.append_array(PackedInt32Array(bi))
				W.append_array(PackedFloat32Array(bw))
			for k in idx:
				I.append(base + k)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = V
		arr[Mesh.ARRAY_NORMAL] = N
		arr[Mesh.ARRAY_COLOR] = C
		if not fold_uv.is_empty():
			arr[Mesh.ARRAY_TEX_UV] = fold_uv
		arr[Mesh.ARRAY_BONES] = B
		arr[Mesh.ARRAY_WEIGHTS] = W
		arr[Mesh.ARRAY_INDEX] = I
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_name(mesh.get_surface_count() - 1, mat)
	return mesh


func _apply_materials(mi: MeshInstance3D) -> void:
	var skc: Color = P.skin_color
	var cols := {"skin": skc, "skin_sh": skc.darkened(0.22).lerp(Color("6a2f2a"), 0.12), "navy": NAVY, "navy_d": NAVY_D, "trou": NAVY_TROU, "belt": BELT,
		"shoe": SHOE, "shoe_d": BELT.darkened(0.25), "sole": SOLE, "gold": GOLD, "hair": (P.hair_color as Color) * 2.5, "brow": P.hair_color, "fade": FADE,
		"eye_w": EYE_W, "iris": P.iris_color, "ink": INK, "lip": LIP}
	var toon: Shader = load("res://z/shaders/toon.gdshader")
	var ol: Shader = load("res://z/shaders/outline.gdshader")
	var white := ImageTexture.create_from_image(Image.create_from_data(1, 1, false, Image.FORMAT_RGBA8, PackedByteArray([255, 255, 255, 255])))
	var no_line := ["eye_w", "iris", "ink", "lip", "navy_d", "gold", "skin_sh", "brow"]
	for i in mi.mesh.get_surface_count():
		var nm: String = mi.mesh.surface_get_name(i)
		var sm := ShaderMaterial.new()
		sm.shader = toon
		sm.set_shader_parameter("albedo_tex", white)
		sm.set_shader_parameter("tint", cols.get(nm, Color.MAGENTA))
		sm.set_shader_parameter("rim_amount", 0.0 if nm in ["eye_w", "iris", "ink", "lip"] else 0.21)
		sm.set_shader_parameter("ramp_soft", 0.05)
		sm.set_shader_parameter("ramp_edge", 0.02)
		sm.set_shader_parameter("shadow_tint", Color(0.72, 0.66, 0.84))
		sm.set_shader_parameter("saturation", 0.94)
		if nm in ["skin", "skin_sh"]:
			sm.set_shader_parameter("shadow_tint", Color(0.86, 0.6, 0.62))
		if nm in ["eye_w", "iris", "ink", "lip"]:
			sm.set_shader_parameter("shadow_tint", Color(1.6, 1.6, 1.6))
			sm.set_shader_parameter("ramp_soft", 0.06)
		if nm == "hair":
			sm.set_shader_parameter("use_vcol", true)
		if nm == "gold":
			sm.set_shader_parameter("rim_amount", 0.9)
		if not nm in no_line:
			var o := ShaderMaterial.new()
			o.shader = ol
			o.set_shader_parameter("width", 0.85)
			sm.next_pass = o
		if nm == "trou":
			var fold := ShaderMaterial.new()
			fold.shader = Shader.new()
			fold.shader.code = KNEE_FOLD_SHADER
			fold.next_pass = sm.next_pass
			sm.next_pass = fold
			var skel := mi.get_parent() as Skeleton3D
			skel.skeleton_updated.connect(_update_knee_fold.bind(skel, fold, skel.find_bone("shin.L"), skel.find_bone("shin.R")))
		mi.set_surface_override_material(i, sm)


static func _knee_compression(skel: Skeleton3D, bone: int) -> float:
	var rest := skel.get_bone_rest(bone).basis.get_rotation_quaternion()
	var direction := (rest.inverse() * skel.get_bone_pose_rotation(bone)) * Vector3.UP
	return smoothstep(deg_to_rad(10.0), deg_to_rad(75.0), atan2(-direction.z, direction.y))


static func _update_knee_fold(skel: Skeleton3D, mat: ShaderMaterial, left: int, right: int) -> void:
	mat.set_shader_parameter("compression", Vector2(_knee_compression(skel, left), _knee_compression(skel, right)))


const KNEE_FOLD_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
uniform vec2 compression = vec2(0.0);
void fragment() {
	bool right_leg = UV.x > 2.0;
	float depth = UV.x - (right_leg ? 4.0 : 0.0);
	float strength = (right_leg ? compression.y : compression.x) * smoothstep(0.0, 0.85, -depth);
	float height = UV.y - 0.014 - 0.010 * depth * depth;
	float valley = 1.0 - smoothstep(0.001, 0.010, abs(height));
	float lip = 1.0 - smoothstep(0.001, 0.008, abs(height - 0.011));
	ALBEDO = mix(vec3(0.0), vec3(0.42, 0.46, 0.55), lip);
	ALPHA = strength * (0.53 * valley + 0.24 * lip);
}
"""
