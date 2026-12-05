extends SceneTree
## v0.6 lighting: hero lit from west / east / south / north, lit and legacy, for tuning the lit sprite shader.
## xvfb-run -a godot --path . --resolution 960x540 --script res://tests/lighting/dir_shots.gd -- /tmp/lightdirs [mood]

const DIRS := {"west": Vector2(-34, 0), "east": Vector2(34, 0), "south": Vector2(0, 26), "north": Vector2(0, -26)}

var out := "/tmp/lightdirs"
var mood := &"dusk"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		mood = StringName(args[1])
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var L: Node = root.get_node(^"/root/Lighting")
	var lab := Node2D.new()
	root.add_child(lab)
	current_scene = lab
	var floor := Polygon2D.new()
	floor.polygon = PackedVector2Array([Vector2(-400, -300), Vector2(400, -300), Vector2(400, 300), Vector2(-400, 300)])
	floor.color = Color("8a5a44")
	lab.add_child(floor)
	var tint := CanvasModulate.new()
	tint.color = Color(0.5, 0.47, 0.74)
	lab.add_child(tint)
	var actors := Node2D.new()
	actors.y_sort_enabled = true
	lab.add_child(actors)
	var hero := Node2D.new()
	actors.add_child(hero)
	var blob := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		pts.append(Vector2(cos(TAU * i / 16.0) * 8, sin(TAU * i / 16.0) * 3))
	blob.polygon = pts
	blob.color = Color(0.1, 0.05, 0.16, 0.35)
	hero.add_child(blob)
	var spr := AnimatedSprite2D.new()
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/flash.gdshader")
	spr.material = m
	hero.add_child(spr)
	SheetLoader.apply_to(spr, ["res://assets/sprites/hero44/girl.png"])
	spr.play(&"idle_s")
	spr.pause()
	var carry := PointLight2D.new()
	carry.texture = load("res://assets/tiles/lantern_glow.tres")
	carry.energy = 0.75
	carry.color = Color("ffd9a8")
	carry.position = Vector2(0, -16)
	hero.add_child(carry)
	var cam := Camera2D.new()
	lab.add_child(cam)
	cam.make_current()
	L.attach(lab, mood, {"camera": cam})
	L.adopt_light(carry, &"carry")
	L.light_actors(actors)
	var lamp: PointLight2D = null
	for d in DIRS:
		if lamp:
			L.remove_light(lamp, 0.0)
		lamp = L.add_light(lab, &"lantern", {"offset": DIRS[d], "z": 30.0})
		for on in [true, false]:
			L.set_enabled(on)
			await _frames(30)
			var img := root.get_texture().get_image()
			var name := "%s/%s-%s.png" % [out, d, "lit" if on else "legacy"]
			img.save_png(name)
			var crop := img.get_region(Rect2i(480 - 90, 270 - 130, 180, 180))
			crop.resize(540, 540, Image.INTERPOLATE_NEAREST)
			crop.save_png(name.replace(".png", "-zoom.png"))
	L.set_enabled(true)
	print("dir shots written to ", out)
	quit()
