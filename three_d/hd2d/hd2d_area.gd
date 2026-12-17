class_name HD2DArea
extends RefCounted
## HD-2D: reads one Hunto area as the 2D game builds it (the hand-built Suiren scene, or a data area through
## AreaBuilder) and keeps what the 3D world needs: a terrain code per cell, the tile drawn on each cell, the props
## (sprite, ground contact, footprint) and the lights. Nothing is added to the scene tree, so no 2D script runs.
##
## Codes are the AreaLayout ones: g grass, s stone, d dirt, b boardwalk, f forest floor, r rock, c cliff,
## x void, ~ water, = / v boardwalk over water.

const TILE := 32.0
const ATLAS_META := "res://assets/tiles/hunto-town1-tiles-32.json"

var id := ""
var w := 0
var h := 0
var codes := PackedStringArray()   ## w * h
var tiles: Array = []              ## w * h of [Texture2D, Rect2i] or null: the tile the 2D game draws there
var props: Array = []              ## {tex, region: Rect2, flip, rect: Rect2 (px), name, kit}
var solids: Array = []             ## Rect2 footprints in px (prop colliders)
var lights: Array = []             ## {at: Vector2 px ground point, z: float px, color: Color, energy: float, kind}
var terrain: TerrainTiles          ## generated tones for this area's palette (cliff faces, dirt, rock)
var palette: Dictionary = {}
var points: Dictionary = {}        ## named points from the area data, in cells
var exits: Array = []


func code_at(x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= w or y >= h:
		return ""
	return codes[y * w + x]


func tile_at(x: int, y: int) -> Variant:
	if x < 0 or y < 0 or x >= w or y >= h:
		return null
	return tiles[y * w + x]


## The hand-built Suiren docks (scenes/world/suiren_docks.tscn): tiles straight from its TileMapLayers.
static func from_scene(p_id: String, scene_path: String) -> HD2DArea:
	var a := HD2DArea.new()
	a.id = p_id
	var db := WorldDB.shared()
	a._read_area_data(db)
	a.palette = db.palette_for_area(p_id)
	a.terrain = TerrainTiles.make(a.palette)
	var root: Node = (load(scene_path) as PackedScene).instantiate()
	var size: Vector2 = root.get_meta(&"map_size", Vector2(1920, 1152))
	a.w = int(size.x / TILE)
	a.h = int(size.y / TILE)
	a._alloc()
	var water := root.get_node_or_null(^"Water") as TileMapLayer
	var ground := root.get_node_or_null(^"Ground") as TileMapLayer
	var keys := _atlas_keys()
	if water:
		for c in water.get_used_cells():
			a._put(c.x, c.y, "~", null)
	if ground:
		for c in ground.get_used_cells():
			var t: Variant = _tile_of(ground, c)
			var key := ""
			var src := ground.get_cell_source_id(c)
			if src == 0:
				key = String(keys.get(ground.get_cell_atlas_coords(c), ""))
			var under := a.code_at(c.x, c.y)
			var code := "g"
			if key.begins_with("boardwalk"):
				code = ("v" if key.ends_with("_v") else "=") if under == "~" else "b"
			elif key.contains("stone") or key.contains("path"):
				code = "s"
			elif key.contains("dirt") or key.contains("sand"):
				code = "d"
			a._put(c.x, c.y, code, t)
	var actors := root.get_node_or_null(^"Actors")
	if actors:
		a._read_props(actors, Transform2D.IDENTITY)
	root.free()
	return a


## A data area (roads and the newer towns) built through AreaBuilder exactly as the 2D game builds it.
static func from_data(p_id: String) -> HD2DArea:
	var a := HD2DArea.new()
	a.id = p_id
	var db := WorldDB.shared()
	a._read_area_data(db)
	var root := Node2D.new()
	var b := AreaBuilder.build(root, db, p_id)
	a.palette = db.palette_for_area(p_id)
	a.terrain = b.tiles
	a.w = b.lay.w
	a.h = b.lay.h
	a._alloc()
	var ground := root.get_node_or_null(^"Ground") as TileMapLayer
	var cliffs := root.get_node_or_null(^"Cliffs") as TileMapLayer
	for y in a.h:
		for x in a.w:
			var c := b.lay.code_at(x, y)
			var t: Variant = null
			var cell := Vector2i(x, y)
			if ground and ground.get_cell_source_id(cell) != -1:
				t = _tile_of(ground, cell)
			elif cliffs and cliffs.get_cell_source_id(cell) != -1:
				t = _tile_of(cliffs, cell)
			a._put(x, y, c if c != "" else "x", t)
	var actors := root.get_node_or_null(^"Actors")
	if actors:
		a._read_props(actors, Transform2D.IDENTITY)
	var ps := root.get_node_or_null(^"PropSolids")
	if ps:
		for cs in ps.get_children():
			if cs is CollisionShape2D and (cs as CollisionShape2D).shape is RectangleShape2D:
				var sz: Vector2 = ((cs as CollisionShape2D).shape as RectangleShape2D).size
				a.solids.append(Rect2((cs as Node2D).position - sz / 2.0, sz))
	for d in b.light_specs:
		var ls: Dictionary = d["spec"]
		a.lights.append({"at": d["at"], "z": float(d["z"]), "kind": d["kind"],
			"color": TerrainTiles.hex(ls.get("color", "#ffb466"), Color("ffb466")), "energy": 1.0})
	root.free()
	return a


func _read_area_data(db: WorldDB) -> void:
	var d := db.area(id)
	if d.get("points") is Dictionary:
		points = d["points"]
	if d.get("exits") is Array:
		exits = d["exits"]


func _alloc() -> void:
	codes.resize(w * h)
	codes.fill("x")
	tiles.resize(w * h)
	tiles.fill(null)


func _put(x: int, y: int, code: String, t: Variant) -> void:
	if x < 0 or y < 0 or x >= w or y >= h:
		return
	codes[y * w + x] = code
	if t != null or code == "~":
		tiles[y * w + x] = t


static func _tile_of(layer: TileMapLayer, cell: Vector2i) -> Variant:
	var src := layer.get_cell_source_id(cell)
	if src == -1 or layer.tile_set == null or not layer.tile_set.has_source(src):
		return null
	var s := layer.tile_set.get_source(src) as TileSetAtlasSource
	if s == null or s.texture == null:
		return null
	return [s.texture, s.get_tile_texture_region(layer.get_cell_atlas_coords(cell))]


static func _atlas_keys() -> Dictionary:
	var out := {}
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(ATLAS_META))
	if meta is Dictionary:
		for k in meta:
			var r: Variant = meta[k]
			if r is Dictionary and r.has("x") and int(r.get("w", 0)) == int(TILE):
				out[Vector2i(int(r["x"]) / int(TILE), int(r["y"]) / int(TILE))] = String(k)
	return out


## Walks the 2D actor tree: every visible Sprite2D becomes a prop card, rectangle colliders become footprints and
## PointLight2D become lights (ground point under the light's parent, bulb height from the offset).
func _read_props(n: Node, parent_xf: Transform2D) -> void:
	for c in n.get_children():
		if not (c is Node2D):
			continue
		var nd := c as Node2D
		if nd.name == &"Bounds" or nd.name.begins_with("Hero") or nd.name.begins_with("Player"):
			continue
		var xf := parent_xf * nd.transform
		if nd is Sprite2D and (nd as Sprite2D).texture and nd.visible:
			var s := nd as Sprite2D
			var local := s.get_rect()
			var r := Rect2(xf * local.position, Vector2.ZERO).expand(xf * local.end)
			var region := Rect2(Vector2.ZERO, s.texture.get_size())
			if s.region_enabled:
				region = s.region_rect
			elif s.hframes > 1 or s.vframes > 1:
				var fs := s.texture.get_size() / Vector2(s.hframes, s.vframes)
				region = Rect2(Vector2(s.frame_coords) * fs, fs)
			props.append({"tex": s.texture, "region": region, "flip": s.flip_h, "rect": r,
				"name": String(nd.get_parent().name if nd.name == &"Sprite" else nd.name),
				"kit": String(nd.get_meta(&"kit", ""))})
		elif nd is CollisionShape2D and (nd as CollisionShape2D).shape is RectangleShape2D:
			var sz: Vector2 = ((nd as CollisionShape2D).shape as RectangleShape2D).size
			var p := xf.origin
			solids.append(Rect2(p - sz / 2.0, sz))
		elif nd is PointLight2D:
			var l := nd as PointLight2D
			var foot := xf.origin.y + 40.0
			var par := nd.get_parent() as Node2D
			if par:
				foot = parent_xf.origin.y
			lights.append({"at": Vector2(xf.origin.x, maxf(foot, xf.origin.y)), "z": maxf(24.0, foot - xf.origin.y),
				"kind": &"lantern", "color": l.color, "energy": l.energy})
		_read_props(nd, xf)


## ASCII dump for tests and planning (one char per cell).
func ascii() -> String:
	var lines := PackedStringArray()
	for y in h:
		var row := ""
		for x in w:
			row += codes[y * w + x]
		lines.append(row)
	return "\n".join(lines)
