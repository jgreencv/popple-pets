extends RefCounted
## Tiny procedural low-poly mesh kit: lofted tubes (paths with elliptical /
## superelliptical cross-sections), lathe balls, and curved sheets.
## Everything returns an ArrayMesh with smooth (shared-vertex) or flat normals.
## Triangles are oriented outward from a per-triangle "inside" reference, so
## winding never has to be reasoned about by callers.


## Lofted tube along `path`. radii[i]: Vector2(rx, ry) or Vector3(rx, ry_pos, ry_neg),
## ry measured along `hint` projected off the tangent, rx along the other axis.
## sexp: superellipse exponent (2 = ellipse, >2 boxier). Ends are capped with a fan
## whose centre is pushed out along the tangent by dome0 / dome1.
static func tube(path: PackedVector3Array, radii: Array, n := 8, hint := Vector3.BACK,
		sexp := 2.0, dome0 := 0.0, dome1 := 0.0, flat := false, caps := true) -> ArrayMesh:
	var verts := PackedVector3Array()
	var tris: Array = []  # [a, b, c, inside_ref]
	var m := path.size()
	var centers: Array[Vector3] = []
	var tangents: Array[Vector3] = []
	var prev_v := hint
	for i in m:
		var t: Vector3
		if i == 0:
			t = path[1] - path[0]
		elif i == m - 1:
			t = path[m - 1] - path[m - 2]
		else:
			t = path[i + 1] - path[i - 1]
		t = t.normalized()
		var v := hint - t * hint.dot(t)
		if v.length() < 0.05:
			v = prev_v - t * prev_v.dot(t)
		v = v.normalized()
		prev_v = v
		var u := v.cross(t).normalized()
		var r = radii[i]
		var rx: float
		var ryp: float
		var ryn: float
		if r is Vector3:
			rx = r.x
			ryp = r.y
			ryn = r.z
		else:
			rx = r.x
			ryp = r.y
			ryn = r.y
		for j in n:
			var a := TAU * float(j) / float(n)
			var c := cos(a)
			var s := sin(a)
			var cx := signf(c) * pow(absf(c), 2.0 / sexp)
			var cy := signf(s) * pow(absf(s), 2.0 / sexp)
			verts.append(path[i] + u * rx * cx + v * (ryp if cy > 0.0 else ryn) * cy)
		centers.append(path[i])
		tangents.append(t)
	for i in m - 1:
		var ref := (centers[i] + centers[i + 1]) * 0.5
		for j in n:
			var a := i * n + j
			var b := i * n + (j + 1) % n
			var c := (i + 1) * n + (j + 1) % n
			var d := (i + 1) * n + j
			tris.append([a, b, c, ref])
			tris.append([a, c, d, ref])
	if caps:
		var c0 := verts.size()
		verts.append(path[0] - tangents[0] * dome0)
		for j in n:
			tris.append([c0, j, (j + 1) % n, path[0] + tangents[0] * 0.5])
		var c1 := verts.size()
		verts.append(path[m - 1] + tangents[m - 1] * dome1)
		var base := (m - 1) * n
		for j in n:
			tris.append([c1, base + j, base + (j + 1) % n, path[m - 1] - tangents[m - 1] * 0.5])
	return _build(verts, tris, flat)


## Straight tube along local -Y from y0 to y1 (y1 < y0) with radii sampled from a
## profile of [y, rx, ry_front, ry_back] rows (front = -Z). Handy for limbs/torsos.
static func column(rows: Array, n := 10, sexp := 2.0, dome0 := 0.0, dome1 := 0.0,
		zoff := 0.0) -> ArrayMesh:
	var path := PackedVector3Array()
	var radii: Array = []
	for r in rows:
		var cz: float = r[4] if r.size() > 4 else zoff
		path.append(Vector3(r[5] if r.size() > 5 else 0.0, r[0], cz))
		# hint +Z: ry_pos = back, ry_neg = front
		radii.append(Vector3(r[1], r[3], r[2]))
	return tube(path, radii, n, Vector3.BACK, sexp, dome0, dome1)


## Low-poly ellipsoid (lathe around Y).
static func ball(r: float, n := 8, rings := 5, scl := Vector3.ONE) -> ArrayMesh:
	var path := PackedVector3Array()
	var radii: Array = []
	for k in range(1, rings):
		var a := PI * float(k) / float(rings)
		path.append(Vector3(0, -cos(a) * r * scl.y, 0))
		radii.append(Vector2(sin(a) * r * scl.x, sin(a) * r * scl.z))
	var cap := r * scl.y * (1.0 - cos(PI / float(rings)))
	return tube(path, radii, n, Vector3.BACK, 2.0, cap, cap)


## Curved sheet from a grid of points (rows of equal length). Faces point away from
## the vertical axis through `axis_pt` when sign = 1 (toward it when -1).
static func sheet(grid: Array, sign := 1.0, axis_pt := Vector3.ZERO, flat := false) -> ArrayMesh:
	var verts := PackedVector3Array()
	var rows := grid.size()
	var cols: int = grid[0].size()
	for row in grid:
		for pt in row:
			verts.append(pt)
	var tris: Array = []
	for i in rows - 1:
		for j in cols - 1:
			var a := i * cols + j
			var b := a + 1
			var c := a + cols + 1
			var d := a + cols
			var cen := (verts[a] + verts[c]) * 0.5
			var outward := Vector3(cen.x - axis_pt.x, 0, cen.z - axis_pt.z) * sign
			var ref := cen - outward
			tris.append([a, b, c, ref])
			tris.append([a, c, d, ref])
	return _build(verts, tris, flat)


static func _build(verts: PackedVector3Array, tris: Array, flat: bool) -> ArrayMesh:
	var idx := PackedInt32Array()
	for t in tris:
		var a: int = t[0]
		var b: int = t[1]
		var c: int = t[2]
		var ref: Vector3 = t[3]
		var nrm := (verts[b] - verts[a]).cross(verts[c] - verts[a])
		var cen := (verts[a] + verts[b] + verts[c]) / 3.0
		if nrm.dot(cen - ref) < 0.0:
			var tmp := b
			b = c
			c = tmp
		# Godot front faces are clockwise as seen from outside.
		idx.append(a)
		idx.append(c)
		idx.append(b)
	var out_v := verts
	var out_i := idx
	if flat:
		out_v = PackedVector3Array()
		out_i = PackedInt32Array()
		for k in idx.size():
			out_v.append(verts[idx[k]])
			out_i.append(k)
	var normals := PackedVector3Array()
	normals.resize(out_v.size())
	for k in range(0, out_i.size(), 3):
		var a := out_i[k]
		var b := out_i[k + 1]
		var c := out_i[k + 2]
		# clockwise front -> outward normal is (c - a) x (b - a)
		var fn := (out_v[c] - out_v[a]).cross(out_v[b] - out_v[a])
		normals[a] += fn
		normals[b] += fn
		normals[c] += fn
	for k in normals.size():
		normals[k] = normals[k].normalized() if normals[k].length() > 1e-12 else Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = out_v
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = out_i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
