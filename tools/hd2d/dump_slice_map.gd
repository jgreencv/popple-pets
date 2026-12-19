extends Node
## Prints an ASCII map of the HD-2D slice's cells (height, water) for placing set dressing.
## godot --headless --path . -s tools/hd2d/dump_slice_map.gd -- x0 z0 x1 z1
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var code_mode := true
	var x0 := int(a[0]) if a.size() > 0 else 0
	var z0 := int(a[1]) if a.size() > 1 else 20
	var x1 := int(a[2]) if a.size() > 2 else 60
	var z1 := int(a[3]) if a.size() > 3 else 45
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/hd2d/suiren_slice.json"))
	var world := HD2DWorld.new()
	add_child(world)
	var places: Array = []
	for p in cfg.get("places", []):
		var id := String(p["area"])
		var ar: HD2DArea = HD2DArea.from_scene(id, String(p["scene"])) if p.has("scene") else HD2DArea.from_data(id)
		var at: Array = p.get("at", [0, 0])
		var d := {"area": ar, "at": Vector2i(int(at[0]), int(at[1]))}
		if p.get("crop") is Array:
			var c: Array = p["crop"]
			d["crop"] = Rect2i(int(c[0]), int(c[1]), int(c[2]), int(c[3]))
		places.append(d)
	world.build(places, cfg)
	var hdr := "     "
	for x in range(x0, x1):
		hdr += str(x % 10)
	print(hdr)
	for z in range(z0, z1):
		var line := "%4d " % z
		for x in range(x0, x1):
			var d: Variant = world.cells.get(Vector2i(x, z))
			if not (d is Dictionary):
				line += " "
				continue
			var dd: Dictionary = d
			var h := float(dd["h"])
			if String(dd.get("code", "")) == "~":
				line += "~"
			elif h < -0.1:
				line += "_"
			else:
				var c := String(dd.get("code", "?"))
				line += c.left(1) if c != "." and c != "g" and c != "" else str(clampi(int(round(h)), 0, 9))
		print(line)
	for k in world.points:
		print(k, " ", world.points[k])
	get_tree().quit()
