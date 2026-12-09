extends SceneTree
## Bake the base body to res://z/models/body/body_<preset>.res
## run: godot --headless --path . --script res://z/tools/body_bake.gd -- athletic
func _init() -> void:
	var preset := "athletic"
	for a in OS.get_cmdline_user_args():
		preset = a
	var shp: Dictionary = {"athletic": {"lean": 0.0, "broad": 0.0}, "lean": {"lean": 1.0, "broad": -0.4}, "broad": {"lean": -1.0, "broad": 1.0}}[preset]
	var zb := ZekeBuild.new()
	zb._setup_bones()
	var sdf := ZBodySDF.new(zb.heads, shp)
	var t0 := Time.get_ticks_msec()
	var m := sdf.bake()
	print("surface: %d verts, %d tris, %d ms" % [m.V.size(), m.I.size() / 3, Time.get_ticks_msec() - t0])
	var bone_names: Array = []
	for b in ZekeBuild.BONES:
		bone_names.append(b[0])
	var B := PackedInt32Array(); var W := PackedFloat32Array()
	var V: PackedVector3Array = m.V
	for v in V:
		var ws := sdf.weights(v)
		var tot := 0.0
		for q in ws:
			tot += float(q[0])
		for q in 4:
			if q < ws.size():
				B.append(bone_names.find(ws[q][1]))
				W.append(float(ws[q][0]) / tot)
			else:
				B.append(0); W.append(0.0)
	# split into skin / shorts by a covered-body mask (pelvis band), same vertices both sides
	var I: PackedInt32Array = m.I
	var skinI := PackedInt32Array(); var clothI := PackedInt32Array()
	for t in range(0, I.size(), 3):
		var c := (V[I[t]] + V[I[t + 1]] + V[I[t + 2]]) / 3.0
		var covered := c.y > 0.775 and c.y < 0.975 and absf(c.x) < 0.2
		if covered:
			clothI.append_array(PackedInt32Array([I[t], I[t + 1], I[t + 2]]))
		else:
			skinI.append_array(PackedInt32Array([I[t], I[t + 1], I[t + 2]]))
	var mesh := ArrayMesh.new()
	for pair in [["skin", skinI], ["shorts", clothI]]:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = V
		arr[Mesh.ARRAY_NORMAL] = m.N
		arr[Mesh.ARRAY_BONES] = B
		arr[Mesh.ARRAY_WEIGHTS] = W
		arr[Mesh.ARRAY_INDEX] = pair[1]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_name(mesh.get_surface_count() - 1, pair[0])
	var path := "res://z/models/body/body_%s.res" % preset
	var err := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	print("saved ", path, " err=", err, " total ", Time.get_ticks_msec() - t0, " ms")
	quit()
