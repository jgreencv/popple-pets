class_name HollowsEncounter
extends Node2D
## v0.6 story: the first run-in with the Hollows at the edge of Suiren (act1.json "hollows"). Kept small and a
## little mysterious: three masked Binders hold a small Popple on a violet thread; you fight their grey Hollow
## Popples while the Binders stand back; one says the name Ren; a black boat with one violet lantern slides away.
## Then act1_hollows_met (the road north opens) and StoryDirector shows the road-open card and saves.
## The Binders are code-drawn stand-ins after farm/art-style/v06/stand-ins/hollow-binder.png (woven hat, blank
## mask, plum layered cloak, violet chain) until the design lane ships a sheet. The hero cannot be knocked out
## in the field (cozy rule), so the fight cannot be lost.
## Optional hook used when it exists: WildPopple.hollow (grey, no Essence, cannot be contracted).

signal finished

const TRIGGER := 110.0
const HOLLOW_SPECIES := ["ripplet", "dipdot", "gillbub"]

var director: StoryDirector
var hero: Node2D
var world: Node
var phase := "wait"  ## wait | before | fight | after | boat | done
var hollows: Array = []
var _t := 0.0
var _boat_t := 0.0
var _victim: AnimatedSprite2D
var _thread_on := true
var _binders_alpha := 1.0


func setup(d: StoryDirector, w: Node, h: Node2D, at: Vector2) -> void:
	director = d
	world = w
	hero = h
	position = at


func _ready() -> void:
	z_index = 2
	process_mode = Node.PROCESS_MODE_ALWAYS  # the boat keeps sliding while the after lines hold the tree paused
	var sp := String(StoryAct1.hollows().get("victim_species", "koiloo"))
	_victim = AnimatedSprite2D.new()
	if Game.db.has(StringName(sp)):
		var sheet: String = Game.db.get_species(StringName(sp)).sprite_sheet
		if sheet != "" and ResourceLoader.exists(sheet):
			SheetLoader.apply_to(_victim, sheet)
			SheetLoader.play_dir(_victim, ["hurt", "idle"], "s")
	_victim.position = Vector2(0, 4)
	add_child(_victim)
	Lighting.make_lit(_victim)  # v0.6 lighting: the Hollows' victim takes the scene's light like every actor
	print("[popple] hollows waiting at %s" % position)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if phase in ["boat", "done"]:
		_boat_t += delta  # also after the talk, so the boat always leaves (it used to freeze on the water)
	if get_tree().paused:
		return
	match phase:
		"wait":
			if hero and director and director.mode() == "" and hero.global_position.distance_to(global_position) < TRIGGER:
				begin()
		"fight":
			hollows = hollows.filter(func(w: Variant) -> bool: return is_instance_valid(w) and not (w as WildPopple).defeated)
			for w in hollows:
				if (w as WildPopple).downed:
					_dissolve(w)
			if hollows.is_empty():
				_after()


## Walk-up: the before lines, then the fight. Public so the shots can drive it.
func begin() -> void:
	if phase != "wait":
		return
	phase = "before"
	_music("hollows")
	director.say_when_free(StoryScript.fill_lines(StoryAct1.hollows().get("before", []), Game.hero_name()), _fight)


func _fight() -> void:
	phase = "fight"
	Events.toast.emit(String(StoryAct1.hollows().get("fight_goal", "Drive off the Hollows")))
	var n := int(StoryAct1.hollows().get("count", 3))
	var actors: Node = world.get_node("Actors") if world.has_node("Actors") else world
	for i in n:
		var w := WildPopple.new()
		w.species_id = StringName(HOLLOW_SPECIES[i % HOLLOW_SPECIES.size()])
		w.level = 3
		if "hollow" in w:
			w.set("hollow", true)
		var a := PI * 0.7 + PI * 0.6 * float(i) / maxf(1.0, n - 1.0)
		w.position = global_position + Vector2(cos(a), sin(a) * 0.6) * 46.0 + Vector2(0, 30)
		w.set_meta(&"home", w.position)
		w.set_meta(&"story_hollow", true)
		w.modulate = Color(0.82, 0.8, 0.92)
		actors.add_child(w)
		# grey, colourless copies: the wild sprite's own shader re-tints by luminance (a dark modulate alone left
		# them red under the warm lanterns); WildPopple.hollow replaces this when the integrator adds it
		var m: Variant = w.get("_mat")
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter(&"recolor", 1.0)
			(m as ShaderMaterial).set_shader_parameter(&"recolor_color", Color(0.62, 0.6, 0.74))
		hollows.append(w)


## A Hollow at low HP does not go down for a contract: there is nothing inside to bond with. It dissolves.
func _dissolve(w: WildPopple) -> void:
	w.downed = false
	w.defeated = true
	w.remove_from_group(&"wilds")
	w.remove_from_group(&"enemies")
	FX.poof(w.get_parent(), w.global_position + Vector2(0, -8))
	Events.toast.emit("The Hollow folds into mist. Nothing to contract.")  # replaces the wild "is down" toast
	var tw := w.create_tween()
	tw.tween_property(w, "modulate", Color(0.4, 0.2, 0.6, 0.0), 0.4)
	tw.tween_callback(w.queue_free)


## Skip the fight (tests / the shots).
func win_now() -> void:
	if phase == "wait":
		phase = "fight"
	for w in hollows:
		if is_instance_valid(w):
			_dissolve(w)
	hollows.clear()
	if phase == "fight":
		_after()


func _after() -> void:
	phase = "after"
	_thread_on = false
	var tw := create_tween()
	tw.tween_property(_victim, "position", Vector2(60, 40), 0.8)  # the small Popple bolts for the water
	tw.parallel().tween_property(_victim, "modulate:a", 0.0, 0.8)
	phase = "boat"
	_boat_t = 0.0
	# waits for any other talk or the pause menu: a dropped say() would leave the road closed for good
	director.say_when_free(StoryScript.fill_lines(StoryAct1.hollows().get("after", []), Game.hero_name()), _done)


func _done() -> void:
	phase = "done"
	var tw := create_tween()
	tw.tween_property(self, "_binders_alpha", 0.0, 0.6)
	director.flag(StoryAct1.HOLLOWS_FLAG)
	if not Game.flags.has(StoryScript.ren_flag("suiren_boat")):
		Game.flags.append(StoryScript.ren_flag("suiren_boat"))
	_music_resume()
	print("[popple] hollows met: the road north is open")
	finished.emit()  # StoryDirector shows the road-open card and saves


static func _music(id: String) -> void:
	var m: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Music") if Engine.get_main_loop() is SceneTree else null
	if m and m.has_method(&"play_event"):  # v06 Music autoload: event cue, then resume() returns to the area track
		m.call(&"play_event", id)
	elif m and m.has_method(&"play"):
		m.call(&"play", id)


static func _music_resume() -> void:
	var m: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Music") if Engine.get_main_loop() is SceneTree else null
	if m and m.has_method(&"resume"):
		m.call(&"resume")


# ---------- drawing (stand-ins) ----------

func _draw() -> void:
	if phase != "done" or _binders_alpha > 0.0:
		var a := _binders_alpha
		for i in 3:
			var p := Vector2(-34 + i * 34, -10 if i == 1 else 0)
			_binder(p, a, i)
		if _thread_on:
			for i in 3:
				var hand := Vector2(-34 + i * 34, -10 if i == 1 else 0) + Vector2(0, -20)
				var mid := (hand + Vector2(0, -2)) / 2.0 + Vector2(sin(_t * 3.0 + i) * 3.0, 6)
				draw_line(hand, mid, Color("b06cff", 0.9), 1.0)
				draw_line(mid, Vector2(0, -2), Color("b06cff", 0.9), 1.0)
			draw_circle(Vector2(0, -2), 9.0 + sin(_t * 4.0), Color("8a3cff", 0.18))
	# Ren: a long black boat in the mist, one violet lantern, a tall still shape. Seen, never explained.
	if phase in ["boat", "done"] and _boat_t < 14.0:
		var bx := -90.0 + _boat_t * 9.0
		var by := 78.0
		var fade := clampf(1.0 - (_boat_t - 9.0) / 4.0, 0.0, 1.0)
		var dark := Color("120c1a", 0.9 * fade)
		draw_colored_polygon(PackedVector2Array([Vector2(bx - 40, by), Vector2(bx + 40, by), Vector2(bx + 30, by + 7), Vector2(bx - 32, by + 7)]), dark)
		draw_rect(Rect2(bx + 16, by - 40, 6, 40), dark)
		draw_circle(Vector2(bx + 19, by - 43), 3.5, dark)
		draw_circle(Vector2(bx + 36, by - 14), 7.0, Color("b06cff", 0.25 * fade))
		draw_rect(Rect2(bx + 34, by - 17, 4, 6), Color("c890ff", fade))
		for k in 4:
			draw_rect(Rect2(bx - 50 + k * 30 + sin(_t + k) * 6.0, by + 2 - k, 40, 2), Color("d8d0e8", 0.18 * fade))


func _binder(feet: Vector2, a: float, i: int) -> void:
	var cloak := Color("4a2a48", a)
	var trim := Color("c89a5a", a)
	var plum := Color("6e2f5e", a)
	draw_set_transform(feet, 0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, 9, Color(0.1, 0.05, 0.16, 0.35 * a))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	var sway := sin(_t * 1.6 + i) * 1.0
	draw_colored_polygon(PackedVector2Array([feet + Vector2(-10 + sway, 0), feet + Vector2(10 + sway, 0), feet + Vector2(6, -30), feet + Vector2(-6, -30)]), cloak)
	draw_colored_polygon(PackedVector2Array([feet + Vector2(-9, -16), feet + Vector2(9, -16), feet + Vector2(7, -30), feet + Vector2(-7, -30)]), plum)
	draw_line(feet + Vector2(-9, -16), feet + Vector2(9, -16), trim, 1.0)
	draw_line(feet + Vector2(-10 + sway, -1), feet + Vector2(10 + sway, -1), trim, 1.0)
	draw_circle(feet + Vector2(0, -34), 5.0, Color("2a1a2a", a))
	draw_rect(Rect2(feet + Vector2(-3, -37), Vector2(6, 7)), Color("e8e2ea", a))  # blank mask
	draw_rect(Rect2(feet + Vector2(-2, -35), Vector2(1, 1)), Color("c890ff", a))
	draw_rect(Rect2(feet + Vector2(1, -35), Vector2(1, 1)), Color("c890ff", a))
	draw_colored_polygon(PackedVector2Array([feet + Vector2(-12, -37), feet + Vector2(12, -37), feet + Vector2(0, -45)]), Color("b8884a", a))  # woven hat
	draw_line(feet + Vector2(-12, -37), feet + Vector2(12, -37), Color("7a5530", a), 1.0)
