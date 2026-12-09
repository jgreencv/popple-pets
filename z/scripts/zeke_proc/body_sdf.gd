class_name ZBodySDF
extends RefCounted
## The base body as ONE connected surface.
##
## The body is described as anatomical volumes (ellipsoids and tapered capsules) placed on the
## skeleton's landmarks and merged with smooth unions, so the shoulder, clavicle, rib cage, pelvis
## and every joint blend into each other with no seams. The surface is extracted once with
## surface nets (narrow band, fine grid), projected exactly onto the field, and saved as an
## ArrayMesh resource: an authored asset, not something rebuilt every frame.
##
## Skin weights come from the same volumes: each volume belongs to a bone (limb volumes split
## along their length), and a vertex takes a soft-max of the volumes nearest to it. Because the
## weights follow the anatomy, they do not jump when proportions change.
##
## Godot concepts: ArrayMesh (add_surface_from_arrays), Skin + Skeleton3D, ResourceSaver.

const H := 0.0065  # fine grid step (m)
const COARSE := 5   # fine cells per coarse cell

var prims: Array = []  # {t:"e"|"c", c/a/b, r/ra/rb, k (blend), bones:[[name,w]] or seg:[boneA,boneB]}
var heads := {}
var shape := {"lean": 0.0, "broad": 0.0}


func _init(bone_heads: Dictionary, s := {}) -> void:
	heads = bone_heads
	for k in s:
		shape[k] = s[k]
	_define()


# ------------------------------------------------------------------ anatomy

func _e(c: Vector3, r: Vector3, k: float, bone: String) -> void:
	prims.append({"t": "e", "c": c, "r": r, "k": k, "bone": bone})


func _c(a: Vector3, b: Vector3, ra: float, rb: float, k: float, bone_a: String, bone_b := "", split := 0.8, flat := Vector3.ONE) -> void:
	prims.append({"t": "c", "a": a, "b": b, "ra": ra, "rb": rb, "k": k, "bone": bone_a, "bone_b": bone_b, "split": split,
		"flat": flat})


func _define() -> void:
	var lean: float = shape.lean    # -1 soft .. 0 athletic .. 1 lean
	var broad: float = shape.broad  # 0 .. 1 broader frame
	var m := 1.0 - 0.18 * lean       # muscle volume
	var w := 1.0 + 0.12 * broad
	var hp := heads
	# --- torso: pelvis, belly, rib cage, chest, back
	_e(Vector3(0, 0.93, -0.008), Vector3(0.128 * w, 0.085, 0.09), 0.03, "hips")
	_e(Vector3(0, 1.06, 0.002), Vector3(0.122 * w, 0.115, 0.084 + 0.012 * maxf(-lean, 0.0)), 0.05, "spine")
	_e(Vector3(0, 1.24, -0.006), Vector3(0.142 * w, 0.165, 0.098), 0.05, "chest")
	# torso core: keeps the waist straight (male taper comes from the lats, not a pinch)
	_c(Vector3(0, 0.96, 0.0), Vector3(0, 1.33, -0.01), 0.128 * w, 0.14 * w, 0.05, "spine", "chest", 0.55, Vector3(1.0, 1.0, 0.66))
	for s in [1.0, -1.0]:
		# pectorals
		# pectorals: broad flat plates, high on the rib cage
		_e(Vector3(0.072 * s * w, 1.322, 0.048), Vector3(0.092 * w, 0.052 * m, 0.03 * m), 0.05, "chest")
		# lats: the V from armpit to waist
		_e(Vector3(0.112 * s * w, 1.27, -0.03), Vector3(0.06 * m, 0.12, 0.058), 0.045, "chest")
		# glutes
		_e(Vector3(0.058 * s, 0.875, -0.05), Vector3(0.062, 0.07, 0.056) * m, 0.035, "hips")
		# obliques: rib cage flows straight into the pelvis
		_e(Vector3(0.1 * s * w, 1.0, 0.0), Vector3(0.04, 0.07, 0.065), 0.045, "spine")
	# upper back / trapezius
	_e(Vector3(0, 1.385, -0.035), Vector3(0.1 * w, 0.06, 0.06), 0.04, "chest")
	# neck (sternocleidomastoid wedge forward, traps behind)
	_c(Vector3(0, 1.41, -0.012), Vector3(0, 1.56, 0.006), 0.052, 0.045, 0.035, "neck", "head", 0.85)
	# head placeholder at the agreed 7-head scale: chin 1.543, crown 1.80
	_e(Vector3(0, 1.69, -0.004), Vector3(0.088, 0.105, 0.1), 0.02, "head")
	_e(Vector3(0, 1.6, 0.022), Vector3(0.064, 0.062, 0.072), 0.035, "head")
	for side in ["L", "R"]:
		var s := 1.0 if side == "L" else -1.0
		var sh: Vector3 = hp["upper_arm." + side]
		var el: Vector3 = hp["forearm." + side]
		var wr: Vector3 = hp["hand." + side]
		# clavicle: sternum notch out to the acromion, slightly raised and back
		_c(Vector3(0.018 * s, 1.425, 0.032), Vector3(sh.x * 0.9, 1.428, -0.004), 0.014, 0.016, 0.035, "chest", "shoulder." + side, 0.5)
		# trapezius slope from neck to shoulder
		_c(Vector3(0.035 * s, 1.475, -0.025), Vector3(sh.x * 0.85, 1.425, -0.02), 0.03, 0.022, 0.04, "shoulder." + side)
		# deltoid cap: wraps the shoulder and flows into the pec and the clavicle
		_e(sh + Vector3(0.01 * s, -0.025, 0.004), Vector3(0.052 * m, 0.07, 0.058 * m), 0.05, "upper_arm." + side)
		# upper arm: humerus + biceps (front) + triceps (back)
		_c(sh + Vector3(0, -0.02, 0), el, 0.044 * m, 0.035, 0.03, "upper_arm." + side, "forearm." + side, 0.86)
		_e(sh.lerp(el, 0.45) + Vector3(0, 0, 0.018), Vector3(0.03, 0.065, 0.026) * m, 0.03, "upper_arm." + side)
		_e(sh.lerp(el, 0.4) + Vector3(0, 0, -0.022), Vector3(0.031, 0.075, 0.026) * m, 0.03, "upper_arm." + side)
		# elbow
		_e(el, Vector3(0.033, 0.034, 0.03), 0.02, "forearm." + side)
		# forearm: flatter toward the wrist, belly near the elbow
		_c(el, wr, 0.038 * m, 0.024, 0.025, "forearm." + side, "hand." + side, 0.93, Vector3(1.0, 1.0, 0.82))
		_e(el.lerp(wr, 0.22) + Vector3(0.006 * s, 0, 0.004), Vector3(0.036, 0.06, 0.031) * m, 0.03, "forearm." + side)
		# hand: palm, finger mass, thumb (rigid on the hand bone)
		var dn := (wr - el).normalized()
		var palm := wr + dn * 0.048
		_e(palm, Vector3(0.016, 0.046, 0.042), 0.018, "hand." + side)
		_c(wr + dn * 0.085 + Vector3(0, 0, 0.004), wr + dn * 0.145 + Vector3(-0.012 * s, 0, 0.0), 0.016, 0.011, 0.015, "hand." + side, "", 1.0,
			Vector3(0.75, 1.0, 1.25))
		_c(wr + dn * 0.025 + Vector3(-0.006 * s, 0, 0.032), wr + dn * 0.07 + Vector3(-0.018 * s, 0, 0.048), 0.012, 0.009, 0.012, "hand." + side)
		# legs
		var hip: Vector3 = hp["thigh." + side]
		var kn: Vector3 = hp["shin." + side]
		var an: Vector3 = hp["foot." + side]
		var toe: Vector3 = hp["toe." + side]
		_c(hip + Vector3(0.004 * s, 0.01, 0), kn, 0.083 * m, 0.05, 0.045, "thigh." + side, "shin." + side, 0.9)
		_e(hip.lerp(kn, 0.4) + Vector3(0.004 * s, 0, 0.026), Vector3(0.052, 0.14, 0.048) * m, 0.04, "thigh." + side)
		_e(hip.lerp(kn, 0.35) + Vector3(-0.022 * s, 0, -0.01), Vector3(0.045, 0.13, 0.05) * m, 0.04, "thigh." + side)
		_e(kn + Vector3(0, 0.005, 0.012), Vector3(0.044, 0.05, 0.042), 0.025, "shin." + side)
		_c(kn, an + Vector3(0, 0.02, 0), 0.046, 0.028, 0.025, "shin." + side, "foot." + side, 0.92)
		_e(kn.lerp(an, 0.28) + Vector3(0, 0, -0.022), Vector3(0.042, 0.085, 0.04) * m, 0.035, "shin." + side)
		# ankle + foot: heel, arch, ball, toes
		_e(an + Vector3(0, -0.005, -0.008), Vector3(0.03, 0.032, 0.03), 0.02, "foot." + side)
		_e(Vector3(an.x, 0.035, -0.035), Vector3(0.028, 0.032, 0.035), 0.02, "foot." + side)
		_c(Vector3(an.x, 0.04, -0.01), Vector3(toe.x + 0.004 * s, 0.026, toe.z - 0.012), 0.032, 0.026, 0.025, "foot." + side, "toe." + side, 0.82,
			Vector3(1.25, 0.7, 1.0))
		_c(Vector3(toe.x, 0.022, toe.z - 0.01), Vector3(toe.x - 0.004 * s, 0.017, toe.z + 0.055), 0.024, 0.016, 0.015, "toe." + side, "", 1.0,
			Vector3(1.35, 0.68, 1.0))


# ------------------------------------------------------------------ field

static func _sd_ell(p: Vector3, r: Vector3) -> float:
	var k0 := (p / r).length()
	var k1 := (p / (r * r)).length()
	return k0 * (k0 - 1.0) / maxf(k1, 1e-6)


static func _sd_cone(p: Vector3, a: Vector3, b: Vector3, ra: float, rb: float) -> Array:
	var ba := b - a
	var t := clampf((p - a).dot(ba) / ba.length_squared(), 0.0, 1.0)
	var q := a + ba * t
	return [(p - q).length() - lerpf(ra, rb, t), t]


func prim_dist(i: int, p: Vector3) -> Array:
	var pr: Dictionary = prims[i]
	if pr.t == "e":
		return [_sd_ell(p - pr.c, pr.r), 0.0]
	var f: Vector3 = pr.flat
	if f != Vector3.ONE:
		# flatten the cross-section: scale space around the axis
		var a: Vector3 = pr.a
		var ax := ((pr.b as Vector3) - a).normalized()
		var rel := p - a
		var along := ax * rel.dot(ax)
		var perp := rel - along
		perp = Vector3(perp.x / f.x, perp.y / f.y, perp.z / f.z)
		var r := _sd_cone(a + along + perp, pr.a, pr.b, pr.ra, pr.rb)
		r[0] = float(r[0]) * minf(f.x, minf(f.y, f.z))
		return r
	return _sd_cone(p, pr.a, pr.b, pr.ra, pr.rb)


static func smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


func field(p: Vector3) -> float:
	var d := 1e9
	for i in prims.size():
		var pr: Dictionary = prims[i]
		# cheap reject: far primitives cannot change the smooth min
		var di: float = prim_dist(i, p)[0]
		d = smin(d, di, pr.k) if d < 1e8 else di
	return d


func grad(p: Vector3) -> Vector3:
	var e := 0.0008
	var k1 := Vector3(1, -1, -1); var k2 := Vector3(-1, -1, 1); var k3 := Vector3(-1, 1, -1); var k4 := Vector3(1, 1, 1)
	var g := k1 * field(p + k1 * e) + k2 * field(p + k2 * e) + k3 * field(p + k3 * e) + k4 * field(p + k4 * e)
	return g.normalized() if g.length() > 1e-9 else Vector3.UP


# ------------------------------------------------------------------ extraction

func bake() -> Dictionary:
	var lo := Vector3(-0.42, -0.01, -0.2)
	var hi := Vector3(0.42, 1.84, 0.27)
	var nx := int(ceil((hi.x - lo.x) / H)) + 1
	var ny := int(ceil((hi.y - lo.y) / H)) + 1
	var nz := int(ceil((hi.z - lo.z) / H)) + 1
	var vals := PackedFloat32Array()
	vals.resize(nx * ny * nz)
	vals.fill(1.0)
	var done := PackedByteArray()
	done.resize(nx * ny * nz)
	# coarse pass: only cells near the surface get fine samples
	var cs := H * COARSE
	# a thin limb (clavicle, fingers) can pass between coarse samples: keep a wide band
	var band := cs * 1.9
	var cx := int(ceil(float(nx) / COARSE)) + 1
	var cy := int(ceil(float(ny) / COARSE)) + 1
	var cz := int(ceil(float(nz) / COARSE)) + 1
	var cval := PackedFloat32Array(); cval.resize(cx * cy * cz)
	for k in cz:
		for j in cy:
			for i in cx:
				cval[i + cx * (j + cy * k)] = field(lo + Vector3(i, j, k) * cs)
	for k in cz - 1:
		for j in cy - 1:
			for i in cx - 1:
				var near := false
				for o in 8:
					var v: float = cval[(i + (o & 1)) + cx * ((j + ((o >> 1) & 1)) + cy * (k + ((o >> 2) & 1)))]
					if absf(v) < band:
						near = true
						break
				if not near:
					# whole coarse cell inside or outside: fill its sign
					var sgn := 1.0 if cval[i + cx * (j + cy * k)] > 0.0 else -1.0
					for kk in COARSE + 1:
						for jj in COARSE + 1:
							for ii in COARSE + 1:
								var gx := i * COARSE + ii; var gy := j * COARSE + jj; var gz := k * COARSE + kk
								if gx < nx and gy < ny and gz < nz:
									var id := gx + nx * (gy + ny * gz)
									if done[id] == 0:
										vals[id] = sgn * band
					continue
				for kk in COARSE + 1:
					for jj in COARSE + 1:
						for ii in COARSE + 1:
							var gx := i * COARSE + ii; var gy := j * COARSE + jj; var gz := k * COARSE + kk
							if gx >= nx or gy >= ny or gz >= nz:
								continue
							var id := gx + nx * (gy + ny * gz)
							if done[id] == 1:
								continue
							done[id] = 1
							vals[id] = field(lo + Vector3(gx, gy, gz) * H)
	# surface nets: one vertex per sign-changing cell, a quad per sign-changing edge
	var cell_v := {}
	var V := PackedVector3Array()
	for k in nz - 1:
		for j in ny - 1:
			for i in nx - 1:
				var mask := 0
				var c := []
				for o in 8:
					var v: float = vals[(i + (o & 1)) + nx * ((j + ((o >> 1) & 1)) + ny * (k + ((o >> 2) & 1)))]
					c.append(v)
					if v < 0.0:
						mask |= 1 << o
				if mask == 0 or mask == 255:
					continue
				var acc := Vector3.ZERO
				var cnt := 0
				for e in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
					var a: float = c[e[0]]; var b: float = c[e[1]]
					if (a < 0.0) != (b < 0.0):
						var t := a / (a - b)
						var pa := Vector3(e[0] & 1, (e[0] >> 1) & 1, (e[0] >> 2) & 1)
						var pb := Vector3(e[1] & 1, (e[1] >> 1) & 1, (e[1] >> 2) & 1)
						acc += pa.lerp(pb, t)
						cnt += 1
				var p := lo + (Vector3(i, j, k) + acc / cnt) * H
				cell_v[i + nx * (j + ny * k)] = V.size()
				V.append(p)
	var I := PackedInt32Array()
	for k in range(1, nz - 1):
		for j in range(1, ny - 1):
			for i in range(1, nx - 1):
				var id := i + nx * (j + ny * k)
				var v0: float = vals[id]
				# +X edge: cells sharing it vary in j,k
				for ax in 3:
					var nb := id + (1 if ax == 0 else (nx if ax == 1 else nx * ny))
					var v1: float = vals[nb]
					if (v0 < 0.0) == (v1 < 0.0):
						continue
					var du := nx if ax == 0 else (1 if ax == 1 else 1)
					var dv := nx * ny if ax == 0 else (nx * ny if ax == 1 else nx)
					var q := [id, id - du, id - du - dv, id - dv]
					var vs := []
					var ok := true
					for cc in q:
						if not cell_v.has(cc):
							ok = false
							break
						vs.append(cell_v[cc])
					if not ok:
						continue
					# orient each quad by the edge it crosses: the outward side is the outside sample
					var outward := Vector3.ZERO
					outward[ax] = 1.0 if v0 < 0.0 else -1.0
					var fn := (V[vs[1]] - V[vs[0]]).cross(V[vs[2]] - V[vs[0]])
					if fn.dot(outward) > 0.0:
						I.append_array(PackedInt32Array([vs[0], vs[1], vs[2], vs[0], vs[2], vs[3]]))
					else:
						I.append_array(PackedInt32Array([vs[0], vs[2], vs[1], vs[0], vs[3], vs[2]]))
	# project onto the exact surface and take normals from the field gradient
	var N := PackedVector3Array(); N.resize(V.size())
	for vi in V.size():
		var p := V[vi]
		for it in 2:
			var g := grad(p)
			p -= g * field(p)
		V[vi] = p
		N[vi] = grad(p)
	# make winding agree with the outward normals
	var agree := 0
	for t in range(0, mini(I.size(), 3000), 3):
		var fn := (V[I[t + 1]] - V[I[t]]).cross(V[I[t + 2]] - V[I[t]])
		agree += 1 if fn.dot(N[I[t]]) < 0.0 else -1
	if agree < 0:
		for t in range(0, I.size(), 3):
			var tmp := I[t + 1]; I[t + 1] = I[t + 2]; I[t + 2] = tmp
	return {"V": V, "N": N, "I": I}


# ------------------------------------------------------------------ weights

## Soft-max over the volumes nearest the vertex. Limb volumes hand their far end to the child bone.
## Joint blend radii (m): across each joint the weight hands over smoothly from parent to child,
## 50/50 at the joint centre, so bends fold instead of tearing or pinching.
const JOINT_R := {"spine": 0.07, "chest": 0.07, "neck": 0.045, "head": 0.03,
	"upper_arm.L": 0.075, "upper_arm.R": 0.075, "forearm.L": 0.045, "forearm.R": 0.045,
	"hand.L": 0.03, "hand.R": 0.03, "thigh.L": 0.07, "thigh.R": 0.07, "shin.L": 0.055, "shin.R": 0.055,
	"foot.L": 0.035, "foot.R": 0.035, "toe.L": 0.02, "toe.R": 0.02}
var _parent := {}
var _dir := {}


func _joint_setup() -> void:
	if not _parent.is_empty():
		return
	for b in ZekeBuild.BONES:
		_parent[b[0]] = b[1]
	for b in ZekeBuild.BONES:
		var par: String = b[1]
		if par != "" and not _dir.has(par) and heads.has(par):
			_dir[par] = (heads[b[0]] - heads[par]).normalized()


func weights(p: Vector3) -> Array:
	_joint_setup()
	var ds: Array = []
	var dmin := 1e9
	for i in prims.size():
		var r := prim_dist(i, p)
		ds.append(r)
		dmin = minf(dmin, float(r[0]))
	var acc := {}
	for i in prims.size():
		var d: float = ds[i][0]
		if d > dmin + 0.06:
			continue
		var w := exp(-(d - dmin) / 0.018)
		var pr: Dictionary = prims[i]
		acc[pr.bone] = acc.get(pr.bone, 0.0) + w
	# joint blends: child near its head gives up to half to the parent; parent past a child's head
	# gives up to half to that child
	var out := {}
	for b in acc:
		var w: float = acc[b]
		var keep := w
		if JOINT_R.has(b) and _dir.has(b):
			var r: float = JOINT_R[b]
			var pj: float = (p - heads[b]).dot(_dir[b])
			var f := 0.5 * (1.0 - smoothstep(-r, r, pj))
			var par: String = _parent[b]
			out[par] = out.get(par, 0.0) + w * f
			keep -= w * f
		for c in JOINT_R:
			if _parent.get(c, "") != b or not _dir.has(c):
				continue
			var hc: Vector3 = heads[c]
			var r: float = JOINT_R[c]
			if p.distance_to(hc) > r * 2.5:
				continue
			var pj: float = (p - hc).dot(_dir[c])
			var f := 0.5 * smoothstep(-r, r, pj)
			out[c] = out.get(c, 0.0) + keep * f
			keep -= keep * f
		out[b] = out.get(b, 0.0) + keep
	var arr: Array = []
	for b in out:
		arr.append([out[b], b])
	arr.sort_custom(func(x, y): return x[0] > y[0])
	return arr.slice(0, 4)
