extends SceneTree
## Builds the Suiren docks: the TileSet resource and the world scene (TileMapLayers, props, lights, gate).
## Run: godot --headless --path . --script res://tools/build_world.gd
## After this the scene is ordinary Godot data: open scenes/world/suiren_docks.tscn and paint / move freely.
## Re-running overwrites hand edits to that scene, so once the team starts hand-editing, stop re-running it.

const TILE := 32
const TEX := "res://assets/tiles/hunto-town1-tiles-32.png"
const META := "res://assets/tiles/hunto-town1-tiles-32.json"
const TILESET_OUT := "res://assets/tiles/suiren_tileset.tres"
const SCENE_OUT := "res://scenes/world/suiren_docks.tscn"
const W := 60
const H := 36

## atlas coords (in 32 px tiles) of the single-tile entries
var T := {}
var meta: Dictionary
var grid: Array = []  # grid[y][x] = char

## Legend: g grass, s stone path, b boardwalk (h), v pier planks over water, ~ water, = bridge deck (water, walkable), d dock front edge
func layout() -> void:
	grid.clear()
	for y in H:
		var row: Array = []
		for x in W:
			var c := "g"
			if y >= 2 and y <= 8:
				c = "s"
			elif y >= 9 and y <= 11:
				c = "b"
			elif y == 12:
				c = "d"
			elif y >= 13 and y <= 18:
				c = "~"
			elif y >= 19 and y <= 21:
				c = "b"
			elif y >= 22 and y <= 24:
				c = "s"
			# vertical canal (north town) joining the bay
			if x >= 30 and x <= 32 and y >= 2 and y <= 12:
				c = "~"
			if x >= 30 and x <= 32 and y == 10:
				c = "="
			# pier across the bay
			if (x == 50 or x == 51) and y >= 12 and y <= 18:
				c = "v"
			# a stone path down to the dojo
			if x >= 14 and x <= 15 and y >= 25 and y <= 30:
				c = "s"
			# a pond in the south meadow
			if x >= 40 and x <= 45 and y >= 28 and y <= 31:
				c = "~"
			row.append(c)
		grid.append(row)


func at(x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= W or y >= H:
		return "g"
	return grid[y][x]


func is_water(c: String) -> bool:
	return c == "~" or c == "=" or c == "d" or c == "v"


func is_land(c: String) -> bool:
	return not is_water(c)


func rect_of(key: String) -> Rect2:
	var r: Dictionary = meta[key]
	return Rect2(r["x"], r["y"], r["w"], r["h"])


func _init() -> void:
	meta = JSON.parse_string(FileAccess.get_file_as_string(META))
	for k in meta:
		if k == "_meta" or k.begins_with("water_"):
			continue
		var r: Dictionary = meta[k]
		if r["w"] == TILE and r["h"] == TILE:
			T[k] = Vector2i(int(r["x"]) / TILE, int(r["y"]) / TILE)
	var ts := build_tileset()
	ResourceSaver.save(ts, TILESET_OUT)
	ts = load(TILESET_OUT)
	layout()
	var root := build_scene(ts)
	var packed := PackedScene.new()
	packed.pack(root)
	var err := ResourceSaver.save(packed, SCENE_OUT)
	root.free()
	# Attach the runtime script by text: autoload names (Game, Events) don't exist in --script mode,
	# so world.gd can't compile here; the scene still references it normally once saved.
	var txt := FileAccess.get_file_as_string(SCENE_OUT)
	var head_end := txt.find("\n\n")
	txt = txt.substr(0, head_end) + "\n\n[ext_resource type=\"Script\" path=\"res://scripts/world/world.gd\" id=\"0_world\"]" + txt.substr(head_end)
	var root_at := txt.find("[node name=\"SuirenDocks\"")
	var line_end := txt.find("\n", root_at)
	txt = txt.substr(0, line_end) + "\nscript = ExtResource(\"0_world\")" + txt.substr(line_end)
	var f := FileAccess.open(SCENE_OUT, FileAccess.WRITE)
	f.store_string(txt)
	f.close()
	print("world saved: ", err == OK)
	quit()


func build_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)
	var src := TileSetAtlasSource.new()
	src.texture = load(TEX)
	src.texture_region_size = Vector2i(TILE, TILE)
	ts.add_source(src, 0)
	var full := PackedVector2Array([Vector2(-16, -16), Vector2(16, -16), Vector2(16, 16), Vector2(-16, 16)])
	# animated water: quadrants a,b,c,d at (0..3, 0); frames 4 tiles apart
	for q in 4:
		var c := Vector2i(q, 0)
		src.create_tile(c)
		src.set_tile_animation_columns(c, 0)
		src.set_tile_animation_separation(c, Vector2i(3, 0))
		src.set_tile_animation_frames_count(c, 3)
		for f in 3:
			src.set_tile_animation_frame_duration(c, f, 0.25)
		var td := src.get_tile_data(c, 0)
		td.add_collision_polygon(0)
		td.set_collision_polygon_points(0, 0, full)
		src.create_alternative_tile(c, 1)  # alt 1 = same water, no collision (bridge deck, pier)
	for k in T:
		var c: Vector2i = T[k]
		if not src.has_tile(c):
			src.create_tile(c)
	return ts


func water_q(x: int, y: int) -> Vector2i:
	return Vector2i((x % 2) + (y % 2) * 2, 0)


func build_scene(ts: TileSet) -> Node2D:
	var root := Node2D.new()
	root.name = "SuirenDocks"
	var cm := CanvasModulate.new()
	cm.name = "DuskTint"
	cm.color = Color(0.5, 0.47, 0.74)
	add(root, cm)

	var water := TileMapLayer.new()
	water.name = "Water"
	water.tile_set = ts
	add(root, water)
	var ground := TileMapLayer.new()
	ground.name = "Ground"
	ground.tile_set = ts
	add(root, ground)
	var shore := TileMapLayer.new()
	shore.name = "ShoreAndDeco"
	shore.tile_set = ts
	add(root, shore)

	for y in H:
		for x in W:
			var c := at(x, y)
			var cell := Vector2i(x, y)
			if is_water(c):
				var alt := 1 if (c == "=" or c == "v") else 0
				water.set_cell(cell, 0, water_q(x, y), alt)
				if c == "d":
					ground.set_cell(cell, 0, T["dock_front"])
				elif c == "v":
					ground.set_cell(cell, 0, T["boardwalk_v"])
				elif c == "~":
					var key := shore_key(x, y)
					if key != "":
						shore.set_cell(cell, 0, T[key])
			else:
				var key := "grass_%d" % ((x * 7 + y * 13) % 3) if c == "g" else ("stone_path" if c == "s" else "boardwalk_h")
				ground.set_cell(cell, 0, T[key])
	# lily pads and reeds
	var deco := [[6, 15, "lily_pad"], [9, 16, "lily_pad_lotus"], [20, 17, "lily_pad"], [38, 14, "lily_pad_lotus"],
		[44, 16, "lily_pad"], [56, 15, "lily_pad"], [41, 29, "lily_pad_lotus"], [44, 30, "lily_pad"],
		[40, 28, "reeds"], [45, 31, "reeds"], [31, 4, "lily_pad"]]
	for d in deco:
		if shore.get_cell_source_id(Vector2i(d[0], d[1])) == -1:
			shore.set_cell(Vector2i(d[0], d[1]), 0, T[d[2]])

	var actors := Node2D.new()
	actors.name = "Actors"
	actors.y_sort_enabled = true
	add(root, actors)
	var props := Node2D.new()
	props.name = "Props"
	props.y_sort_enabled = true
	add(actors, props)

	# north town: houses along the stone street (bottom edge at row 8)
	var hx := [[2, "house_teal"], [7, "house_red"], [12, "house_stilt_teal"], [18, "house_teal"], [23, "house_red"],
		[35, "house_teal"], [40, "house_red"], [46, "house_teal"], [52, "house_red"]]
	for h in hx:
		prop(props, h[1], Vector2(h[0] * TILE + 64, 8 * TILE + 16), Vector2(104, 40), true)
	for t in [[1, "tree_willow"], [28, "tree_cherry"], [34, "tree_cherry"], [57, "tree_willow"], [17, "tree_cherry"]]:
		prop(props, t[1], Vector2(t[0] * TILE + 16, 2 * TILE + 8), Vector2(14, 8), true)
	# dock street: lantern posts with lights, crates, red lanterns
	for lx in [5, 13, 21, 27, 36, 44, 55]:
		var lp := prop(props, "lantern_post", Vector2(lx * TILE + 16, 11 * TILE + 28), Vector2(8, 6), true)
		light(lp, Vector2(4, -50), 1.15, 0.9)
	for cx in [[9, 11], [10, 11], [24, 9], [47, 11], [48, 11], [47, 10]]:
		prop(props, "crate", Vector2(cx[0] * TILE + 16, cx[1] * TILE + 30), Vector2(28, 14), true)
	for rl in [[8, 7], [24, 7], [41, 7], [53, 7]]:
		var r := prop(props, "red_lantern", Vector2(rl[0] * TILE + 16, rl[1] * TILE + 30), Vector2.ZERO, false)
		light(r, Vector2(0, -16), 0.6, 0.7, Color("ff8a5a"))
	# the bridge over the town canal: deck on row 10
	var br := prop(props, "bridge_arch", Vector2(31 * TILE + 16, 10 * TILE + 34), Vector2.ZERO, false)
	br.z_index = -1  # the deck is walkable: actors always draw over the bridge
	# boats on the bay
	for b in [[12, 16], [36, 17]]:
		var boat := prop(props, "boat", Vector2(b[0] * TILE + 32, b[1] * TILE + 24), Vector2.ZERO, false)
		boat.name = "Boat%d" % b[0]
		boat.add_to_group(&"boats", true)
		light(boat, Vector2(22, -22), 0.45, 0.5)
	# south: dojo, trees, bamboo, stone lanterns
	var dojo := prop(props, "house_red", Vector2(14 * TILE + 32, 27 * TILE + 0), Vector2(104, 40), true)
	dojo.name = "Dojo"
	for sl in [[12, 27], [17, 27]]:
		var s := prop(props, "stone_lantern", Vector2(sl[0] * TILE + 16, sl[1] * TILE + 30), Vector2(12, 8), true)
		light(s, Vector2(0, -36), 0.9, 0.9)
	for t in [[3, 23, "tree_cherry"], [8, 31, "tree_willow"], [24, 26, "tree_cherry"], [33, 33, "tree_willow"],
			[48, 25, "tree_cherry"], [55, 31, "tree_cherry"], [27, 31, "tree_cherry"], [37, 24, "tree_willow"]]:
		prop(props, t[2], Vector2(t[0] * TILE + 16, t[1] * TILE + 28), Vector2(14, 8), true)
	for bx in [[20, 30], [21, 30], [20, 31], [50, 33], [51, 33], [5, 33]]:
		prop(props, "bamboo", Vector2(bx[0] * TILE + 16, bx[1] * TILE + 30), Vector2(10, 6), true)
	for sl in [[46, 20], [3, 20], [30, 20], [52, 22]]:
		var s2 := prop(props, "lantern_post", Vector2(sl[0] * TILE + 16, sl[1] * TILE + 28), Vector2(8, 6), true)
		light(s2, Vector2(4, -50), 1.15, 0.9)
	for fx in range(38, 47):
		if fx != 42:
			prop(props, "fence_end" if fx == 38 or fx == 46 else "fence", Vector2(fx * TILE + 16, 27 * TILE + 30), Vector2(32, 8), true)

	# dojo gate trigger (door of the dojo house)
	var gate := Area2D.new()
	gate.name = "DojoGate"
	gate.position = Vector2(14 * TILE + 32, 27 * TILE + 10)
	gate.collision_layer = 16
	gate.collision_mask = 2
	gate.set_meta(&"encounter", &"dojo_trial_1")
	var gshape := CollisionShape2D.new()
	var gr := RectangleShape2D.new()
	gr.size = Vector2(26, 14)
	gshape.shape = gr
	add(gate, gshape)
	add(root, gate)
	var glow := light(gate, Vector2(0, -8), 0.9, 0.6, Color("ffd27a"))
	glow.name = "GateGlow"
	var sign := Label.new()
	sign.name = "DojoSign"
	sign.text = "DOJO"
	sign.position = Vector2(14 * TILE + 32 - 16, 27 * TILE - 140)
	sign.size = Vector2(32, 10)
	sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign.add_theme_font_size_override("font_size", 8)
	sign.add_theme_color_override("font_color", Color("ffe9b0"))
	sign.add_theme_color_override("font_outline_color", Color("1a1220"))
	sign.add_theme_constant_override("outline_size", 3)
	add(root, sign)

	# markers
	var spawn := Marker2D.new()
	spawn.name = "PlayerSpawn"
	spawn.position = Vector2(8 * TILE, 10 * TILE + 16)
	add(root, spawn)
	var wilds := Node2D.new()
	wilds.name = "WildSpawns"
	add(root, wilds)
	for w in [[22, 29, "dipdot"], [40, 20, "ripplet"]]:
		var m := Marker2D.new()
		m.name = "Wild_" + String(w[2])
		m.position = Vector2(w[0] * TILE, w[1] * TILE)
		m.set_meta(&"species", StringName(w[2]))
		add(wilds, m)
	# map bounds (invisible walls)
	var bounds := StaticBody2D.new()
	bounds.name = "Bounds"
	bounds.collision_layer = 1
	add(root, bounds)
	var mw := W * TILE
	var mh := H * TILE
	for r in [Rect2(-32, -32, mw + 64, 32 + 40), Rect2(-32, mh, mw + 64, 32), Rect2(-32, 0, 32, mh), Rect2(mw, 0, 32, mh)]:
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = r.size
		cs.shape = rs
		cs.position = r.position + r.size / 2
		add(bounds, cs)
	root.set_meta(&"map_size", Vector2(mw, mh))
	_root = root
	_fix_owners(root, root)
	return root

var _root: Node


func add(parent: Node, n: Node) -> void:
	parent.add_child(n, true)


func _fix_owners(n: Node, root: Node) -> void:
	for c in n.get_children():
		c.owner = root
		_fix_owners(c, root)


## A y-sorted prop cut from the atlas. Origin = ground contact (bottom centre). Optional foot collider.
func prop(parent: Node, key: String, ground: Vector2, foot: Vector2, solid: bool) -> Node2D:
	var r := rect_of(key)
	var body: Node2D
	if solid and foot != Vector2.ZERO:
		var sb := StaticBody2D.new()
		sb.collision_layer = 1
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = foot
		cs.shape = rs
		cs.position = Vector2(0, -foot.y / 2)
		sb.add_child(cs)
		body = sb
	else:
		body = Node2D.new()
	body.name = key.to_pascal_case()
	body.position = ground
	var s := Sprite2D.new()
	s.name = "Sprite"
	var at := AtlasTexture.new()
	at.atlas = load(TEX)
	at.region = r
	s.texture = at
	s.centered = false
	s.offset = Vector2(-r.size.x / 2, -r.size.y)
	body.add_child(s)
	add(parent, body)
	return body


static var _light_tex: GradientTexture2D

## Banded warm glow (style bible 8.5: banding, not smooth gradients).
func light(parent: Node, offset: Vector2, energy: float, scale: float, col: Color = Color("ffb466")) -> PointLight2D:
	if _light_tex == null:
		var g := Gradient.new()
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		g.offsets = PackedFloat32Array([0.0, 0.18, 0.36, 0.56, 0.78])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.72), Color(1, 1, 1, 0.48), Color(1, 1, 1, 0.26), Color(1, 1, 1, 0)])
		_light_tex = GradientTexture2D.new()
		_light_tex.gradient = g
		_light_tex.fill = GradientTexture2D.FILL_RADIAL
		_light_tex.fill_from = Vector2(0.5, 0.5)
		_light_tex.fill_to = Vector2(1.0, 0.5)
		_light_tex.width = 128
		_light_tex.height = 128
		ResourceSaver.save(_light_tex, "res://assets/tiles/lantern_glow.tres")
		_light_tex = load("res://assets/tiles/lantern_glow.tres")
	var l := PointLight2D.new()
	l.name = "Glow"
	l.texture = _light_tex
	l.position = offset
	l.energy = energy
	l.texture_scale = scale
	l.color = col
	l.add_to_group(&"lanterns", true)
	add(parent, l)
	return l


func shore_key(x: int, y: int) -> String:
	var n := is_land(at(x, y - 1)) and at(x, y - 1) != "v"
	var s := is_land(at(x, y + 1)) and at(x, y + 1) != "v"
	var w := is_land(at(x - 1, y))
	var e := is_land(at(x + 1, y))
	# a water cell under the dock front / pier is not a shore
	if at(x, y - 1) == "d":
		n = false
	if n and w: return "shore_out_nw"
	if n and e: return "shore_out_ne"
	if s and w: return "shore_out_sw"
	if s and e: return "shore_out_se"
	if n: return "shore_n"
	if s: return "shore_s"
	if w: return "shore_w"
	if e: return "shore_e"
	if is_land(at(x - 1, y - 1)): return "shore_in_nw"
	if is_land(at(x + 1, y - 1)): return "shore_in_ne"
	if is_land(at(x - 1, y + 1)): return "shore_in_sw"
	if is_land(at(x + 1, y + 1)): return "shore_in_se"
	return ""
