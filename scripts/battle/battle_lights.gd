class_name BattleLights
extends Node2D
## v0.6 dojo lighting: every light in the tactics battle goes through the Lighting autoload (docs/lighting/PLAN.md).
## No raw PointLight2D here. The mood follows the dojo's element (data/lighting.json "dojo_<element>", falling back to
## "dojo_interior"), stone lanterns stand at the board's corners, lit terrain (lava, vents, rods, ice) glows, hits and
## skills flash in their element, and everything that must stay readable (range and target marks, glyphs, HP bars,
## FX numbers) is unlit.

const POST_COLORS := {
	&"fire": [Color("ff9a4a"), Color("ffb066")],
	&"frost": [Color("a8dcff"), Color("d4f0ff")],
	&"lightning": [Color("ffe36a"), Color("c8b8ff")],
	&"plant": [Color("9fe08a"), Color("e0b870")],
	&"earth": [Color("e0b870"), Color("9fe08a")],
}
const TERRAIN_GLOW := {"L": &"fire", "V": &"fire", "R": &"lightning", "P": &"frost", "m": &"plant"}

var element := &""
var mood := &"dojo_interior"
var _board: BattleBoard
var _rods: Dictionary = {}  ## rod cell -> its light
var _posts: Array = []
var _phase_tw: Tween


static func element_name(el: int) -> StringName:
	return StringName(String(Elements.NAMES.get(el, "")).to_lower())


func setup(battle: Node2D, board: BattleBoard, units_root: Node2D, fx_root: Node2D, cam: Camera2D, elements: Array, master_floor: bool) -> void:
	_board = board
	element = StringName(String(elements[0]).to_lower()) if not elements.is_empty() else &""
	if element == &"earth":
		mood = &"dojo_plant"
	elif Lighting.mood_ids().has("dojo_" + String(element)):
		mood = StringName("dojo_" + String(element))
	Lighting.attach(battle, mood, {"camera": cam})
	Lighting.light_actors(units_root)
	for m in board.mark_nodes():
		Lighting.make_unlit(m)  # move range, targets, warnings, glyphs, cursor: always full bright
	# skill FX, status pops and the projectile dot sit with the damage numbers on the unlit FX overlay
	if is_instance_valid(FX.overlay) and FX.overlay is CanvasLayer and fx_root.get_parent() != FX.overlay:
		fx_root.reparent(FX.overlay)
	_build_posts(master_floor)
	_build_terrain_glow()


## Stone lanterns just outside the board's corners (two at the back on a normal floor, four on the master's).
func _build_posts(master_floor: bool) -> void:
	var cols: Array = POST_COLORS.get(element, [Color("ffb466"), Color("ffcf9a")])
	var sz := _board.map.size
	var spots: Array = [[Vector2(-0.55, 0.25), 0], [Vector2(sz.x + 0.55, 0.25), 0]]
	if master_floor:
		spots.append([Vector2(-0.55, sz.y - 0.1), sz.y - 1])
		spots.append([Vector2(sz.x + 0.55, sz.y - 0.1), sz.y - 1])
	for i in spots.size():
		var col: Color = cols[i % 2] if i < 2 else cols[(i + 1) % 2]
		var post := Node2D.new()
		post.position = _board.position + _board.corner(spots[i][0].x, spots[i][0].y, 0.0)
		post.z_index = BattleBoard.Z0 + int(spots[i][1]) * 10 + 4
		post.draw.connect(_draw_post.bind(post, col))
		add_child(post)
		var head := Node2D.new()  # the glowing lamp head: unlit so it reads as the source
		head.position = Vector2(0, -15)
		head.draw.connect(func() -> void:
			head.draw_rect(Rect2(-2, -3, 4, 5), col.lightened(0.45))
			head.draw_rect(Rect2(-1, -2, 2, 3), Color(1, 1, 0.92)))
		post.add_child(head)
		Lighting.make_unlit(head)
		var l := Lighting.add_light(post, &"torch" if element == &"fire" else &"lantern", {
			"color": col, "z": 18.0, "radius": 64.0 if master_floor else 72.0, "energy": 1.25, "halo": true,
			"flicker": 0.16 if element == &"fire" else (0.22 if element == &"lightning" else 0.05), "priority": 3})
		_posts.append(l)


func _draw_post(post: Node2D, col: Color) -> void:
	post.draw_colored_polygon(PackedVector2Array([Vector2(-6, 1), Vector2(6, 1), Vector2(4, 3), Vector2(-4, 3)]), Color(0.1, 0.05, 0.16, 0.3))
	post.draw_rect(Rect2(-3, -2, 6, 3), Color("5d5468"))
	post.draw_rect(Rect2(-1.5, -11, 3, 9), Color("7a7088"))
	post.draw_rect(Rect2(-4, -12, 8, 2), Color("8c8298"))
	post.draw_rect(Rect2(-3, -19, 6, 7), Color("4a4256"))
	post.draw_colored_polygon(PackedVector2Array([Vector2(-5, -19), Vector2(5, -19), Vector2(0, -24)]), Color("6a6078").lerp(col, 0.15))


## A few low-priority glows on lit terrain (the budget in Lighting drops them first): rods always, then the rest.
func _build_terrain_glow() -> void:
	var map := _board.map
	var left := 3
	for code: String in ["R", "L", "V", "P", "m"]:
		var cells := map.cells_with(code)
		if cells.is_empty() or left <= 0:
			continue
		var take := mini(left, 2 if code != "R" else 3)
		var step := maxi(1, cells.size() / take)
		for i in range(0, cells.size(), step):
			if left <= 0:
				break
			var c: Vector2i = cells[i]
			var anchor := Node2D.new()
			anchor.position = _board.position + _board.cell_pos(c)
			anchor.z_index = _board.unit_z(c) - 1
			add_child(anchor)
			var l := Lighting.spell_light(anchor, TERRAIN_GLOW[code], {"energy": 0.55 if code != "R" else 0.4, "radius": 34.0, "priority": 1, "halo": false, "life": -1.0})
			if code == "R":
				_rods[c] = l
			left -= 1


## A hit lands: a flash in the move's element (stronger on a crit).
func hit(pos: Vector2, el: int, crit := false) -> void:
	Lighting.hit_flash(pos, element_name(el), 1.5 if crit else 1.0)


## A light that rides a projectile or a zone; freed with `node`.
func follow(node: Node2D, el: int) -> void:
	if element_name(el) != &"" and element_name(el) != &"neutral":
		Lighting.spell_light(node, element_name(el), {"priority": 4})


## A terrain or skill burst at a point (vents, bursts, glyphs going off).
func burst(pos: Vector2, el_name: StringName, strength := 1.2) -> void:
	Lighting.hit_flash(pos, el_name, strength)


## The storm rods discharge: each rod's glow jumps, and a double flicker runs over the charged plates.
func rod_discharge(points: Array) -> void:
	for c in _rods:
		if is_instance_valid(_rods[c]):
			Lighting.pulse(_rods[c], 4.0, 0.5)
	for l in _posts:
		if is_instance_valid(l):
			Lighting.pulse(l, 1.8, 0.35)
	var n := mini(points.size(), 3)
	for i in n:
		Lighting.hit_flash(points[i * points.size() / n], &"lightning", 1.3)
	await get_tree().create_timer(0.09).timeout
	if n > 0 and is_inside_tree():
		Lighting.flash(points[points.size() / 2], Color("fff6c0"), 90.0, 0.12, 1.4)


## A phase break: the hall dips to the cast mood for a beat, the lanterns flare, then the dojo mood returns.
func phase_beat(pos: Vector2) -> void:
	Lighting.set_mood(&"battle_spell", 0.12)
	Lighting.hit_flash(pos, element, 2.0)
	for l in _posts:
		if is_instance_valid(l):
			Lighting.pulse(l, 2.2, 0.6)
	if _phase_tw and _phase_tw.is_valid():
		_phase_tw.kill()
	_phase_tw = create_tween()
	_phase_tw.tween_interval(0.45)
	_phase_tw.tween_callback(func() -> void: Lighting.set_mood(mood, 0.4))
