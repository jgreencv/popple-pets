extends "res://tests/shots/shots.gd"
## v0.6.3 race sprites: colour probe. Renders a hero (hero, race, class, mood from the args) standing still on
## idle_s frame 0 at 2 window px per art px, and compares the rendered body against the sheet pixel by pixel, with
## the lighting pieces switched off one at a time. Prints mean |diff| (0..255) over the opaque body and one probe pixel.
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tools/capture/color_probe.gd -- OUT girl yomayu light_bearer day [px,py]

var probe := Vector2i(-1, -1)


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var hero_id := a[2] if a.size() > 2 else "girl"
	var race := a[3] if a.size() > 3 else "yomayu"
	var cls := a[4] if a.size() > 4 else "light_bearer"
	var mood := a[5] if a.size() > 5 else "day"
	if a.size() > 6:
		var p := a[6].split(",")
		probe = Vector2i(int(p[0]), int(p[1]))
	var g := game()
	g.create_character(hero_id, race, cls)
	g.world_pos = Vector2(1000, 820)
	g.has_world_pos = true
	await goto(g.WORLD_SCENE)
	await wait(0.5)
	var w: Node = current_scene
	for n in w.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for e in get_nodes_in_group(&"enemies"):
		(e as Node2D).global_position += Vector2(0, 3000)
	for c in get_nodes_in_group(&"party"):
		(c as Node2D).visible = false
	var lt := root.get_node(^"Lighting")
	lt.call("set_mood", StringName(mood), 0.0)
	var h := hero_node()
	h.set_process(false)
	h.set_physics_process(false)
	var an := h.get_node_or_null(^"Anim")
	if an:
		an.set_process(false)
	var spr := h.get("_sprite") as AnimatedSprite2D
	spr.play(&"idle_s")
	spr.stop()
	spr.frame = 0
	spr.flip_h = false
	var cam := Camera2D.new()
	cam.zoom = Vector2(2, 2)
	cam.position = h.global_position + Vector2(0, -30)
	w.add_child(cam)
	cam.make_current()
	await wait(0.3)
	var mat := spr.material as ShaderMaterial
	if (h.get("visual") as SpriteSet).art_final:  # what Hero._physics_process does each frame (paused here)
		var lp := HeroVisual.race_lit_params(lt)
		print("probe: race_lit_params ", lp)
		for k in lp:
			mat.set_shader_parameter(k, lp[k])
	print("probe: material shader ", mat.shader.resource_path if mat and mat.shader else "none", " params gain ", mat.get_shader_parameter(&"gain"),
		" boost ", mat.get_shader_parameter(&"boost"), " swap ", mat.get_shader_parameter(&"swap_count"), " recolor ", mat.get_shader_parameter(&"recolor"),
		" modulate ", spr.modulate, " self_mod ", spr.self_modulate, " h.mod ", h.modulate, " light_mask ", spr.light_mask)
	for l in w.find_children("*", "PointLight2D", true, false):
		var pl := l as PointLight2D
		if pl.global_position.distance_to(h.global_position) < 120:
			print("probe: light near hero ", pl.get_path(), " col ", pl.color, " energy ", pl.energy, " mask ", pl.range_item_cull_mask, " vis ", pl.visible)
	await _measure("full", h, spr)
	var lights: Array = []
	for l in w.find_children("*", "PointLight2D", true, false):
		var pl := l as PointLight2D
		if pl.visible:
			lights.append(pl)
			pl.visible = false
	await _measure("no point lights", h, spr)
	RenderingServer.global_shader_parameter_set(&"lighting_key", Vector4(0, 0, 0, 1))
	await _measure("no point lights, no key", h, spr)
	var cm: Array = w.find_children("*", "CanvasModulate", true, false)
	for c in cm:
		(c as CanvasModulate).visible = false
	await _measure("no lights, no key, no CanvasModulate", h, spr)
	RenderingServer.global_shader_parameter_set(&"lighting_lift", Vector4(1, 1, 1, 0))
	await _measure("lighting off (lift.a 0)", h, spr)
	var old_shader := mat.shader
	mat.shader = load("res://assets/shaders/flash.gdshader")
	await _measure("flash.gdshader", h, spr)
	mat.shader = old_shader
	lt.call("_apply_mood")
	for c in cm:
		(c as CanvasModulate).visible = true
	for pl in lights:
		(pl as PointLight2D).visible = true
	quit()


func _measure(tag: String, h: Node2D, spr: AnimatedSprite2D) -> void:
	await wait(0.15)
	var img := root.get_texture().get_image()
	img.save_png(out.path_join("probe-%s.png" % tag.replace(" ", "_").replace(",", "")))
	var tex := spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
	var src := tex.get_image() if not (tex is AtlasTexture) else null
	var at := tex as AtlasTexture
	var atlas: Texture2D = at.atlas
	if atlas is CanvasTexture:
		atlas = (atlas as CanvasTexture).diffuse_texture
	src = atlas.get_image()
	var reg := at.region
	var mar := at.margin
	var feet := to_screen(h, h.global_position)
	var off := spr.offset  # -anchor (common)
	var k := 2.0
	var n := 0
	var sum := Vector3.ZERO
	var sat_src := 0.0
	var sat_dst := 0.0
	var pr := ""
	for y in int(reg.size.y):
		for x in int(reg.size.x):
			var c := src.get_pixel(int(reg.position.x) + x, int(reg.position.y) + y)
			if c.a < 0.95:
				continue
			var lp := Vector2(x + mar.position.x, y + mar.position.y) + off  # local px relative to feet
			var sp := feet + lp * k + Vector2(1, 1)
			if sp.x < 0 or sp.y < 0 or sp.x >= img.get_width() or sp.y >= img.get_height():
				continue
			var d := img.get_pixelv(Vector2i(sp))
			sum += Vector3(absf(d.r - c.r), absf(d.g - c.g), absf(d.b - c.b))
			sat_src += c.s
			sat_dst += d.s
			n += 1
			if (probe.x < 0 and n == 400) or Vector2i(x, y) == probe:
				pr = "px(%d,%d) sheet #%s -> screen #%s" % [x, y, c.to_html(false), d.to_html(false)]
	if n > 0:
		sum = sum / n * 255.0
	print("probe: %-40s n %d mean|diff| r %.1f g %.1f b %.1f  sat sheet %.2f screen %.2f  %s" % [tag, n, sum.x, sum.y, sum.z, sat_src / maxf(1, n), sat_dst / maxf(1, n), pr])
