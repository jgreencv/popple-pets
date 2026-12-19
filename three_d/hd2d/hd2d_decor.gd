class_name HD2DDecor
extends Node3D
## Set dressing placed from data (suiren_slice.json "decor"): prop cards from a prop atlas, with simple solid boxes
## and lantern lights that join the world's dusk lights. Used for the Dec 19 Suiren props and the Zeke Nation camp.

var placed: Array = []  ## [name, Vector3] for tests


func build(world: HD2DWorld, entries: Array, lean: float) -> void:
	var atlases := {}
	var body := StaticBody3D.new()
	body.name = "DecorSolids"
	add_child(body)
	for e: Dictionary in entries:
		var path := String(e.get("atlas", "res://assets/tiles/suiren-props-r2.json"))
		if not atlases.has(path):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if not (d is Dictionary):
				push_warning("HD2D decor: cannot read %s" % path)
				atlases[path] = {}
				continue
			atlases[path] = {"meta": d, "tex": load(String(d["image"]))}
		var at_d: Dictionary = atlases[path]
		if at_d.is_empty():
			continue
		var name_ := String(e["prop"])
		var props: Dictionary = at_d["meta"]["props"]
		if not props.has(name_):
			push_warning("HD2D decor: no prop %s" % name_)
			continue
		var pr: Dictionary = props[name_]
		var r: Array = pr["rect"]
		var region := Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		var h := float(e.get("h", pr.get("h", region.size.y / 32.0)))
		var c := PixelSprite3D.card(at_d["tex"], region, h / region.size.y, lean, bool(e.get("flip", false)))
		var at: Array = e["at"]
		var x := float(at[0])
		var z := float(at[1])
		var cell := Vector2i(int(floor(x)), int(floor(z)))
		var base := maxf(0.0, world.height_at(cell)) + float(e.get("y", 0.0))
		c.position = Vector3(x, base, z)
		c.name = "Decor_%s" % name_
		add_child(c)
		placed.append([name_, c.position])
		if pr.get("solid") is Array and not bool(e.get("walk_through", false)):
			var s: Array = pr["solid"]
			var k := h / float(pr.get("h", h))  # an entry's own h scales its footprint with it
			var cs := CollisionShape3D.new()
			var b := BoxShape3D.new()
			b.size = Vector3(float(s[0]) * k, minf(h, 2.4), float(s[1]) * k)
			cs.shape = b
			cs.position = Vector3(x, base + b.size.y / 2.0, z - b.size.z / 2.0 + 0.05)
			body.add_child(cs)
		if pr.get("light") is Dictionary:
			var l: Dictionary = pr["light"]
			var o := OmniLight3D.new()
			o.light_color = Color(String(l.get("color", "ffb466")))
			o.omni_range = 7.0
			o.omni_attenuation = 1.4
			o.shadow_enabled = false
			o.position = Vector3(x, base + float(l.get("y", 1.0)), z + 0.15)
			o.light_energy = 0.0
			add_child(o)
			if bool(l.get("always", false)):
				o.light_energy = float(l.get("energy", 1.0)) * 1.2
			else:
				world.lights.append(o)
				world.lantern_meta.append(clampf(float(l.get("energy", 1.0)), 0.6, 1.6))
