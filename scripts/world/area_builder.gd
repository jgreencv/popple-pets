class_name AreaBuilder
extends RefCounted
## v0.6 environment: grid + props -> the node tree world.gd already knows (Water, Ground, ShoreAndDeco, Actors/Props,
## PlayerSpawn, WildSpawns, Bounds, meta map_size), plus Fringe and Cliffs tile layers, the dusk tint from the palette,
## the parallax Backdrop, chunked props (16 x 16 cell chunks, so AreaRuntime can cull them) and one StaticBody2D that
## holds every prop foot. Called by area_world.gd in _enter_tree, before world.gd's _ready reads those nodes.

const TILE := 32
const CHUNK := 16  ## cells per chunk side
const LIGHT_TEX := "res://assets/tiles/lantern_glow.tres"
const WINDOW_GLOW := {"color": "#ffa860", "energy": 0.85}  ## house window spill: warmer and softer than the window preset

var db: WorldDB
var id := ""
var area: Dictionary
var lay: AreaLayout
var tiles: TerrainTiles
var factory: PropFactory
var root: Node2D
var props_root: Node2D
var solids: StaticBody2D
var chunks: Dictionary = {}  ## Vector2i -> Node2D
var detail_chunks: Array = []  ## GroundDetail nodes (painted ground detail; culled like the prop chunks)
var lights: Array = []  ## PointLight2D made by make_lights() through the Lighting autoload (it budgets and flickers them)
var light_specs: Array = []  ## {parent, at (ground point), spec, kind}: kit lights and house window glows, made later
var reserved := PackedByteArray()  ## cells scatter must keep clear
var prop_count := 0


static func build(p_root: Node2D, p_db: WorldDB, p_id: String) -> AreaBuilder:
	var b := AreaBuilder.new()
	b.root = p_root
	b.db = p_db
	b.id = p_id
	b.area = p_db.area(p_id)
	b.lay = p_db.layout(p_id)
	var pal := p_db.palette_for_area(p_id)
	b.tiles = TerrainTiles.make(pal)
	b.factory = PropFactory.make(p_db.kit, pal)
	b._build(pal)
	return b


func _add(parent: Node, n: Node, nm: String) -> Node:
	n.name = nm
	parent.add_child(n)
	return n


func _build(pal: Dictionary) -> void:
	var tint := CanvasModulate.new()
	tint.color = TerrainTiles.hex(pal.get("tint", "#8078bc"), Color(0.5, 0.47, 0.74))
	_add(root, tint, "DuskTint")
	var bl := CanvasLayer.new()
	bl.layer = -50
	_add(root, bl, "BackdropLayer")
	bl.add_child(Backdrop.make(area.get("backdrop", []) if area.get("backdrop") is Array else [], pal))
	var water := _layer("Water")
	var ground := _layer("Ground")
	var fringe := _layer("Fringe")
	var cliffs := _layer("Cliffs")
	var shore := _layer("ShoreAndDeco")
	_paint(water, ground, fringe, cliffs, shore)
	_detail(pal)
	var actors := Node2D.new()
	actors.y_sort_enabled = true
	_add(root, actors, "Actors")
	props_root = Node2D.new()
	props_root.y_sort_enabled = true
	_add(actors, props_root, "Props")
	solids = StaticBody2D.new()
	solids.collision_layer = 1
	_add(root, solids, "PropSolids")
	_reserve()
	for p in area.get("props", []):
		if p is Dictionary and p.get("at") is Array:
			place(String(p.get("kit", "")), AreaLayout.to_px(p["at"]), bool(p.get("flip", false)), String(p.get("id", "")))
	_scatter()
	_markers()
	_bounds()
	var gate := Area2D.new()  # world.gd wires $DojoGate; areas use doors instead, so a stub far off the map
	gate.monitoring = false
	gate.monitorable = false
	gate.collision_layer = 0
	gate.collision_mask = 0
	gate.position = Vector2(-100000, -100000)
	_add(root, gate, "DojoGate")
	root.set_meta(&"map_size", Vector2(lay.w * TILE, lay.h * TILE))


## Painted ground detail over the tile layers and under the actors, in the same 16 x 16 cell chunks as the props.
## Chunks start hidden; AreaRuntime shows the ones near the camera (each draws once, when first shown).
func _detail(pal: Dictionary) -> void:
	var holder := Node2D.new()
	_add(root, holder, "GroundDetail")
	var salt := absi(hash(id)) % 9973
	for cy in range(0, lay.h, CHUNK):
		for cx in range(0, lay.w, CHUNK):
			var g := GroundDetail.make(lay, tiles, Vector2i(cx, cy), CHUNK, pal, salt)
			g.visible = false
			holder.add_child(g)
			detail_chunks.append(g)


func _layer(nm: String) -> TileMapLayer:
	var l := TileMapLayer.new()
	l.tile_set = tiles.tile_set
	_add(root, l, nm)
	return l


static func _is_land_code(c: String) -> bool:
	return c != "" and "gsdbfrc".contains(c)


func _paint(water: TileMapLayer, ground: TileMapLayer, fringe: TileMapLayer, cliffs: TileMapLayer, shore: TileMapLayer) -> void:
	var ak := tiles.atlas_keys
	var g := tiles.gen
	for y in lay.h:
		for x in lay.w:
			var c := lay.code_at(x, y)
			var cell := Vector2i(x, y)
			var v := TerrainTiles.cell_hash(x, y) % TerrainTiles.VARIANTS
			match c:
				"~":
					water.set_cell(cell, 0, Vector2i((x % 2) + (y % 2) * 2, 0), 0)
					var key := _shore_key(x, y)
					if key != "" and ak.has(key):
						shore.set_cell(cell, 0, ak[key])
				"=", "v":
					water.set_cell(cell, 0, Vector2i((x % 2) + (y % 2) * 2, 0), 1)
					var across := lay.kind_at(x - 1, y) == "water" or lay.kind_at(x + 1, y) == "water"
					var vertical := c == "v" or across
					ground.set_cell(cell, 0, ak["boardwalk_v" if vertical else "boardwalk_h"])
				"c":
					var below := lay.code_at(x, y + 1)
					var above := lay.code_at(x, y - 1)
					var nm := "cliff_mid"
					if below != "c" and below != "":
						nm = "cliff_face"
					elif above != "c":
						nm = "cliff_top"
					cliffs.set_cell(cell, 1, g["%s%d" % [nm, v % 2]])
				"x":
					var up := lay.code_at(x, y - 1)
					cliffs.set_cell(cell, 1, g["lip%d" % (v % 2)] if _is_land_code(up) or up == "=" or up == "v" else g["void"])
				_:
					if tiles.use_atlas.has(c):
						var k := "grass_%d" % ((x * 7 + y * 13) % 3) if c == "g" else ("stone_path" if c == "s" else "boardwalk_h")
						ground.set_cell(cell, 0, ak[k])
					else:
						ground.set_cell(cell, 1, g["%s%d" % [c, v]])
					if c != "g" and not tiles.use_atlas.has("g"):
						var m := 0
						m |= 1 if lay.code_at(x, y - 1) == "g" else 0
						m |= 2 if lay.code_at(x + 1, y) == "g" else 0
						m |= 4 if lay.code_at(x, y + 1) == "g" else 0
						m |= 8 if lay.code_at(x - 1, y) == "g" else 0
						if m != 0:
							fringe.set_cell(cell, 1, g["fringe%d" % m])
					if lay.code_at(x, y - 1) == "c":
						shore.set_cell(cell, 1, g["shadow"])


## Shore overlay on a water cell (letter = side where land is), as tools/build_world.gd picks them.
func _shore_key(x: int, y: int) -> String:
	var n := _is_land_code(lay.code_at(x, y - 1))
	var s := _is_land_code(lay.code_at(x, y + 1))
	var w := _is_land_code(lay.code_at(x - 1, y))
	var e := _is_land_code(lay.code_at(x + 1, y))
	if n and w: return "shore_out_nw"
	if n and e: return "shore_out_ne"
	if s and w: return "shore_out_sw"
	if s and e: return "shore_out_se"
	if n: return "shore_n"
	if s: return "shore_s"
	if w: return "shore_w"
	if e: return "shore_e"
	if _is_land_code(lay.code_at(x - 1, y - 1)): return "shore_in_nw"
	if _is_land_code(lay.code_at(x + 1, y - 1)): return "shore_in_ne"
	if _is_land_code(lay.code_at(x - 1, y + 1)): return "shore_in_sw"
	if _is_land_code(lay.code_at(x + 1, y + 1)): return "shore_in_se"
	return ""


func chunk_at(p: Vector2) -> Node2D:
	var k := Vector2i(int(floor(p.x / (CHUNK * TILE))), int(floor(p.y / (CHUNK * TILE))))
	if not chunks.has(k):
		var n := Node2D.new()
		n.y_sort_enabled = true
		n.name = "Chunk_%d_%d" % [k.x, k.y]
		n.set_meta(&"rect", Rect2(Vector2(k) * CHUNK * TILE, Vector2.ONE * CHUNK * TILE))
		props_root.add_child(n)
		chunks[k] = n
	return chunks[k]


## Places one kit prop with its ground contact at `at` (world units): sprite, foot collider, light.
func place(kit_id: String, at: Vector2, flip := false, nm := "") -> Node2D:
	var s := factory.sprite(kit_id, flip)
	s.position = at.round()
	if nm != "":
		s.set_meta(&"prop_id", nm)
	s.set_meta(&"kit", kit_id)
	chunk_at(at).add_child(s)
	prop_count += 1
	var f := factory.foot(kit_id)
	if f != Vector2.ZERO:
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = f
		cs.shape = rs
		cs.position = at.round() + Vector2(0, -f.y / 2.0)
		solids.add_child(cs)
	var ls := factory.light_spec(kit_id)
	if not ls.is_empty():
		add_light(at + _offset(ls.get("at", [0, -40]), flip), ls, kit_id)
	var wz := window_height(factory, kit_id, s)
	if wz > 0.0:  # v0.6 environment: a house gets a warm window glow on the street in front, so towns read lit at dusk
		light_specs.append({"parent": chunk_at(at), "at": at.round() + Vector2(0, 10), "spec": WINDOW_GLOW, "kind": &"window", "z": wz})
	return s


static func _offset(v: Variant, flip: bool) -> Vector2:
	if v is Array and (v as Array).size() >= 2:
		return Vector2(-float(v[0]) if flip else float(v[0]), float(v[1]))
	return Vector2.ZERO


## A kit light (`light: {at, energy, scale, color, kind?}`), recorded for make_lights(). `at` is the bulb (the kit's
## offset already added); the light itself goes to the ground point below it with the bulb height as z.
func add_light(at: Vector2, ls: Dictionary, kit_id := "") -> void:
	var g := at.round()
	var foot_y := g.y - float((ls.get("at", [0, -40]) as Array)[1]) if ls.get("at") is Array and (ls["at"] as Array).size() >= 2 else g.y + 40.0
	light_specs.append({"parent": chunk_at(at), "at": Vector2(g.x, foot_y), "spec": ls, "kind": light_kind(kit_id, ls),
		"z": maxf(4.0, foot_y - g.y)})


## Creates the recorded lights through the Lighting autoload (AreaRuntime calls this once Lighting.attach ran).
func make_lights() -> Array:
	for d in light_specs:
		var l := make_light(d["parent"], d["at"], d["spec"], d["kind"], float(d["z"]))
		if l:
			lights.append(l)
	light_specs.clear()
	return lights


## lantern / torch / window from the kit entry: an explicit `kind` wins, then the kit id (fires, kilns, mines and
## headframes burn like torches), else lantern.
static func light_kind(kit_id: String, ls: Dictionary) -> StringName:
	if String(ls.get("kind", "")) != "":
		return StringName(String(ls["kind"]))
	for w in ["torch", "brazier", "fire", "kiln", "mine", "headframe", "forge"]:
		if kit_id.contains(w):
			return &"torch"
	if kit_id.contains("window"):
		return &"window"
	return &"lantern"


## The window glow height for a house kit (0 = not a house): about a third of the drawn height.
static func window_height(f: PropFactory, kit_id: String, s: Sprite2D) -> float:
	if f == null or kit_id.contains("colossal"):
		return 0.0
	var e := f.entry(kit_id)
	var st: Variant = e.get("standin")
	var shape := String((st as Dictionary).get("shape", "")) if st is Dictionary else ""
	if shape != "house" and not kit_id.begins_with("house") and not kit_id.contains("teahouse"):
		return 0.0
	var h := 0.0
	if st is Dictionary and (st as Dictionary).get("size") is Array:
		h = float((st as Dictionary)["size"][1])
	elif s and s.texture:
		h = s.texture.get_size().y * absf(s.scale.y)
	return clampf(h * 0.35, 14.0, 44.0)


## One light through Lighting.add_light at the ground point `at` under `parent` (kit energy and scale are relative
## to the old lantern circle: energy 1.15, scale 0.9, so they scale the kind's preset in data/lighting.json).
static func make_light(parent: Node2D, at: Vector2, ls: Dictionary, kind: StringName, z: float) -> PointLight2D:
	var lighting: Node = Engine.get_main_loop().root.get_node_or_null(^"Lighting") if Engine.get_main_loop() is SceneTree else null
	if lighting == null or parent == null:
		return null
	var preset: Dictionary = _presets().get(kind, {})
	var opts := {"offset": parent.to_local(at) if parent.is_inside_tree() else at - parent.position, "z": z}
	if ls.has("color"):
		opts["color"] = TerrainTiles.hex(ls["color"], Color("ffb466"))
	if ls.has("energy") and preset.has("energy"):
		opts["energy"] = float(preset["energy"]) * clampf(float(ls["energy"]) / 1.15, 0.3, 1.6)
	if ls.has("scale") and preset.has("radius"):
		opts["radius"] = float(preset["radius"]) * clampf(float(ls["scale"]) / 0.9, 0.4, 2.0)
	return lighting.call(&"add_light", parent, kind, opts)


static var _preset_cache: Dictionary = {}


static func _presets() -> Dictionary:
	if _preset_cache.is_empty():
		var d: Dictionary = LightingRules.load_data()
		for k in d.get("kinds", {}):
			_preset_cache[StringName(String(k))] = d["kinds"][k]
	return _preset_cache


## Cells scatter keeps clear: exits (plus a cell), arrival spots, doors, nodes, decks, docks, signs, points, arenas.
func _reserve() -> void:
	reserved.resize(lay.w * lay.h)
	var mark := func(c: Vector2i, r: int) -> void:
		for yy in range(c.y - r, c.y + r + 1):
			for xx in range(c.x - r, c.x + r + 1):
				if lay.inside(xx, yy):
					reserved[yy * lay.w + xx] = 1
	for e in area.get("exits", []):
		if e is Dictionary:
			if e.get("rect") is Array:
				var r: Array = e["rect"]
				for yy in range(int(r[1]) - 1, int(r[1]) + int(r[3]) + 1):
					for xx in range(int(r[0]) - 1, int(r[0]) + int(r[2]) + 1):
						if lay.inside(xx, yy):
							reserved[yy * lay.w + xx] = 1
			if e.get("spawn") is Array:
				mark.call(AreaLayout.cell_of(e["spawn"]), 2)
	for group in ["doors", "harvest_nodes", "launch", "docks", "signs", "wilds"]:
		for d in area.get(group, []):
			if d is Dictionary and d.get("at") is Array:
				mark.call(AreaLayout.cell_of(d["at"]), 2)
	if area.get("points") is Dictionary:
		for k in area["points"]:
			mark.call(AreaLayout.cell_of(area["points"][k]), 2)
	for a in area.get("arenas", []):
		if a is Dictionary and a.get("rect") is Array:
			var r: Array = a["rect"]
			for yy in range(int(r[1]), int(r[1]) + int(r[3])):
				for xx in range(int(r[0]), int(r[0]) + int(r[2])):
					if lay.inside(xx, yy):
						reserved[yy * lay.w + xx] = 1
	for p in area.get("props", []):
		if p is Dictionary and p.get("at") is Array:
			var c := AreaLayout.cell_of(p["at"])
			var f := factory.foot(String(p.get("kit", "")))
			var rw := int(ceil(f.x / TILE / 2.0))
			for yy in range(c.y - int(ceil(f.y / TILE)), c.y + 1):
				for xx in range(c.x - rw, c.x + rw + 1):
					if lay.inside(xx, yy):
						reserved[yy * lay.w + xx] = 1


func _scatter() -> void:
	for s in area.get("scatter", []):
		if not s is Dictionary or not s.get("rect") is Array:
			continue
		var kits: Array = s["kit"] if s.get("kit") is Array else [s.get("kit", "")]
		if kits.is_empty():
			continue
		var r: Array = s["rect"]
		var on := String(s.get("on", "g"))
		var gap := maxi(0, int(s.get("gap", 1)))
		var want := int(s.get("count", 0))
		var rng := RandomNumberGenerator.new()
		rng.seed = int(s.get("seed", 1)) * 7919 + hash(id)
		var placed := 0
		var tries := want * 12
		while placed < want and tries > 0:
			tries -= 1
			var x := rng.randi_range(int(r[0]), int(r[0]) + int(r[2]) - 1)
			var y := rng.randi_range(int(r[1]), int(r[1]) + int(r[3]) - 1)
			if not lay.inside(x, y) or reserved[y * lay.w + x]:
				continue
			var code := lay.code_at(x, y)
			if not (on.contains(code) if on != "*" else AreaLayout.kind_of(code) == "land"):
				continue
			var k := String(kits[rng.randi() % kits.size()])
			var jitter := Vector2(rng.randf_range(-9, 9), rng.randf_range(-6, 6))
			place(k, Vector2((x + 0.5) * TILE, (y + 0.9) * TILE) + jitter, rng.randf() < 0.5)
			placed += 1
			for yy in range(y - gap, y + gap + 1):
				for xx in range(x - gap, x + gap + 1):
					if lay.inside(xx, yy):
						reserved[yy * lay.w + xx] = 1


func _markers() -> void:
	var spawn := Marker2D.new()
	var sp: Vector2 = db.entry_cell(id, "spawn")
	if sp.x < 0:
		for e in area.get("exits", []):
			if e is Dictionary and e.get("spawn") is Array:
				sp = Vector2(float(e["spawn"][0]), float(e["spawn"][1]))
				break
	if sp.x < 0:
		sp = Vector2(lay.w / 2.0, lay.h / 2.0)
	spawn.position = AreaLayout.to_px([sp.x, sp.y])
	_add(root, spawn, "PlayerSpawn")
	var wilds := Node2D.new()
	_add(root, wilds, "WildSpawns")
	var levels: Dictionary = {}
	for wd in area.get("wilds", []):
		if not wd is Dictionary or not wd.get("at") is Array:
			continue
		var m := Marker2D.new()
		m.position = AreaLayout.to_px(wd["at"])
		m.set_meta(&"species", StringName(String(wd.get("species", "ripplet"))))
		var lv := db.spawn_level(id, wd, randf())
		m.set_meta(&"level", lv)
		levels[m.position] = lv
		wilds.add_child(m)
	root.set(&"wild_levels", levels)


func _bounds() -> void:
	var bounds := StaticBody2D.new()
	bounds.collision_layer = 1
	_add(root, bounds, "Bounds")
	var mw := lay.w * TILE
	var mh := lay.h * TILE
	for r in [Rect2(-32, -32, mw + 64, 40), Rect2(-32, mh, mw + 64, 32), Rect2(-32, 0, 32, mh), Rect2(mw, 0, 32, mh)]:
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = r.size
		cs.shape = rs
		cs.position = r.position + r.size / 2
		bounds.add_child(cs)
