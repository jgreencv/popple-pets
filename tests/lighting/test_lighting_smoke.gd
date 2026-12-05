extends SceneTree
## v0.6 lighting smoke test: calls every public Lighting function on a bare Node2D scene with lighting enabled
## and disabled. Run:
##   godot --headless --path . --script res://tests/lighting/test_lighting_smoke.gd
## (also works windowed under xvfb-run). Exits 1 on a failed check.

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		printerr("  FAIL ", msg)


func _initialize() -> void:
	_run.call_deferred()
	# a script error ends the coroutine without quitting: fail instead of hanging
	create_timer(40.0).timeout.connect(func() -> void:
		printerr("  FAIL smoke test timed out (script error?)")
		quit(1))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _actor(parent: Node) -> Node2D:
	var a := Node2D.new()
	var blob := Polygon2D.new()
	blob.polygon = PackedVector2Array([Vector2(-8, 0), Vector2(0, -3), Vector2(8, 0), Vector2(0, 3)])
	a.add_child(blob)
	var spr := AnimatedSprite2D.new()
	spr.name = "Sprite"
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/flash.gdshader")
	spr.material = m
	a.add_child(spr)
	SheetLoader.apply_to(spr, ["res://assets/sprites/hero44/girl.png"])
	spr.play(&"idle_s")
	var bar := Node2D.new()
	bar.name = "Bar"
	a.add_child(bar)
	parent.add_child(a)
	return a


func _run() -> void:
	var L: Node = root.get_node_or_null(^"/root/Lighting")
	if L == null:  # autoload line missing: instance the script by hand
		L = load("res://scripts/autoload/lighting.gd").new()
		L.name = "Lighting"
		root.add_child(L)
	print("lighting smoke")
	var moods_seen: Array = []
	L.mood_changed.connect(func(id: StringName) -> void: moods_seen.append(id))
	var tiers_seen: Array = []
	L.quality_changed.connect(func(t: int) -> void: tiers_seen.append(t))
	for on in [true, false, true]:
		var scene := Node2D.new()
		scene.name = "Smoke"
		root.add_child(scene)
		current_scene = scene
		var lantern := PointLight2D.new()
		lantern.position = Vector2(40, -50)
		lantern.add_to_group(&"lanterns")
		scene.add_child(lantern)
		var actors := Node2D.new()
		scene.add_child(actors)
		var hero := _actor(actors)
		var cam := Camera2D.new()
		scene.add_child(cam)
		L.set_enabled(on)
		check(L.is_enabled() == on, "set_enabled(%s)" % on)
		L.attach(scene, &"dusk", {"camera": cam, "rig": "cloud_shrine"})
		L.attach(scene, &"dusk", {"camera": cam})  # twice is harmless
		check(not lantern.is_in_group(&"lanterns"), "attach adopts group lanterns")
		var rig: Array[PointLight2D] = L.apply_rig(scene, "cloud_shrine")
		check(rig.size() == 2, "apply_rig cloud_shrine")
		check(L.apply_rig(scene, "nope").is_empty(), "apply_rig unknown is empty")
		L.light_actors(actors)
		L.light_actors(actors)
		var spr := hero.get_node(^"Sprite") as AnimatedSprite2D
		check((spr.material as ShaderMaterial).shader.resource_path.ends_with("lit_sprite.gdshader"), "light_actors swaps to the lit shader")
		(spr.material as ShaderMaterial).set_shader_parameter(&"flash", 0.5)
		check(is_equal_approx(float((spr.material as ShaderMaterial).get_shader_parameter(&"flash")), 0.5), "flash uniform still works")
		var late := _actor(actors)  # future child
		await _frames(2)
		check(late.has_meta(&"lit_actor"), "light_actors lights future children")
		var shadow: Node2D = L.add_shadow(hero)
		check(shadow is LitShadow, "add_shadow returns the actor's LitShadow (reused)")
		var bare := Node2D.new()
		scene.add_child(bare)
		check(L.add_shadow(bare, Vector2(6, 2), {"height": 20.0}) != null, "add_shadow on a bare node")
		for id in L.mood_ids():
			L.set_mood(StringName(id), 0.0)
		L.set_mood(&"night", 0.2)
		L.set_mood(&"not_a_mood")
		check(L.mood() == &"night", "set_mood / mood")
		for h in [0.0, 6.0, 12.0, 18.0, 24.0]:
			L.set_time_of_day(h, 0.0)
		L.set_time_of_day(19.0, 0.1)
		L.set_ambient_tint(Color("e0a070"), 0.6, 0.0)
		check(float(L.ambient_tint()["mix"]) == 0.6, "set_ambient_tint stores the mix")
		L.set_ambient_tint(Color.WHITE, 0.0, 0.1)
		var kinds := ["lantern", "torch", "window", "carry", "hit", "spell_fire", "nope"]
		var made: Array = []
		for k in kinds:
			var l: PointLight2D = L.add_light(scene, StringName(k), {"offset": Vector2(10, 10), "z": 20.0, "color": Color.RED,
				"energy": 1.2, "radius": 50.0, "flicker": 0.2, "priority": 3, "life": 0.5 if k == "hit" else -1.0,
				"halo": true, "emissive": false, "unknown_opt": 1})
			check(l is PointLight2D and l.is_inside_tree(), "add_light %s" % k)
			made.append(l)
		var ext := PointLight2D.new()
		scene.add_child(ext)
		L.adopt_light(ext, &"torch")
		L.adopt_light(ext, &"torch")
		L.pulse(made[0], 2.0, 0.2)
		L.pulse(null, 2.0, 0.2)
		L.flash(Vector2(5, 5))
		for i in 6:
			L.flash(Vector2(i, i), Color.CYAN, 30.0, 0.1, 2.0)
		for e in ["fire", "ice", "leaf", "frost", "lightning", "plant", "earth", "water", "wind", "light", "shadow", "", "zzz"]:
			L.hit_flash(Vector2(1, 1), StringName(e), 1.5)
		var proj := Node2D.new()
		scene.add_child(proj)
		var sl: PointLight2D = L.spell_light(proj, &"fire")
		check(sl != null and sl.get_parent() == proj, "spell_light follows its parent")
		check(L.spell_light(proj, &"zzz") != null, "spell_light unknown element")
		L.make_lit(spr)  # idempotent
		var s2 := Sprite2D.new()
		s2.texture = load("res://assets/sprites/v6/foxkit.png")
		scene.add_child(s2)
		L.make_lit(s2, null, {"stand": false, "rim": 0.2})
		check(s2.texture is CanvasTexture, "make_lit wraps a Sprite2D texture")
		L.make_lit(null)
		L.make_unlit(actors.get_child(0).get_node(^"Bar"))
		L.make_unlit(null)
		check(L.normal_for("res://assets/sprites/hero44/girl.png") != null, "normal_for finds a generated map")
		check(L.normal_for("res://nope.png") == null, "normal_for unknown = null")
		var occ: LightOccluder2D = L.add_occluder(scene, PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)]))
		check((occ != null) == (on and L.quality() == 2), "add_occluder only on HIGH")
		for t in [0, 1, 2, 1]:
			L.set_quality(t)
			check(L.quality() == t and L.max_lights() <= 14, "set_quality %d" % t)
			check(L.shadows_enabled() == (on and t >= 1), "shadows_enabled on tier %d" % t)
		check(L.auto_quality() in [0, 1, 2], "auto_quality")
		await _frames(12)
		var st: Dictionary = L.stats()
		check(st.has("lights") and st.has("active") and st.has("tier") and st.has("mood"), "stats keys")
		check(int(st["active"]) <= L.max_lights(), "active lights within budget")
		L.remove_light(made[1])
		L.remove_light(made[2], 0.0)
		L.remove_light(null)
		L.set_enabled(not on)
		await _frames(3)
		L.set_enabled(on)
		scene.queue_free()
		await _frames(3)
	check(moods_seen.size() > 0 and tiers_seen.size() > 0, "signals fire")
	print("failures: ", failures)
	quit(1 if failures > 0 else 0)
