extends "res://scripts/world/world.gd"
## v0.6 environment: a data-built area (a Hunto town or road) run by the same world runtime as Suiren.
## _enter_tree builds Water, Ground, ShoreAndDeco, Actors/Props, PlayerSpawn, WildSpawns, Bounds and the map_size
## meta from data/world/areas/<Game.area>.json (AreaBuilder), so world.gd's _ready finds them as in Suiren. Terrain
## questions (mounts), launch decks and exploration come from the area's cell grid instead of the tile layers.

var builder: AreaBuilder
var _launches: Array[Vector2] = []


func _enter_tree() -> void:
	if builder != null:
		return
	area_id = Game.area
	var db := WorldDB.shared()
	if not db.has_area(area_id):
		push_warning("area %s has no data; building an empty field" % area_id)
	builder = AreaBuilder.build(self, db, area_id)
	for l in db.area(area_id).get("launch", []):
		if l is Dictionary and l.get("at") is Array:
			_launches.append(AreaLayout.to_px(l["at"]))


## land / water / bridge / none from the area's cells (cliffs and void are none).
func terrain_at(p: Vector2) -> String:
	if builder == null:
		return "none"
	var c := Vector2i(int(floor(p.x / 32.0)), int(floor(p.y / 32.0)))
	return builder.lay.kind_at(c.x, c.y)


## Any launch deck in reach; the nearest becomes launch_pos (the crane lands on that deck).
func is_launch(p: Vector2) -> bool:
	for d in _launches:
		if p.distance_to(d) <= LAUNCH_RADIUS:
			launch_pos = d
			return true
	return false


func _setup_launch() -> void:
	launch_pos = _launches[0] if not _launches.is_empty() else Vector2(-100000, -100000)
	if _launches.is_empty():
		return
	var keep := launch_pos
	var deck_at := _launches[0]
	# draw the first deck the way Suiren's is drawn (world.gd); AreaRuntime draws any others
	super._setup_launch()
	var deck := get_node_or_null("LaunchTile") as Node2D
	if deck:
		deck.position = deck_at + Vector2(0, 12)
	launch_pos = keep


func _setup_exploration(_size: Vector2) -> void:
	Game.exploration.setup(builder.lay.w, builder.lay.h, builder.lay.walk_bytes(), 32)
