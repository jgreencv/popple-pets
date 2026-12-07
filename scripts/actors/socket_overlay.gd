class_name SocketOverlay
extends Node2D
## Overlay sprites that ride on a hero's body sockets (v06): the base of ClassKit and RaceTrait.
##
## It is a child of the hero's AnimatedSprite2D, so it draws in sheet pixels at the sprite's own scale: nothing
## here knows the hero's size. Where things sit comes from two data files:
##   * sockets  data/visuals/<set id>_sockets.json  (assets_src/v06/gen_sockets.py): head / shoulder / hip points
##     for every frame of every animation, from the feet anchor,
##   * layers   class_kits.json or race_traits.json (assets_src/v06/gen_*.py): trimmed sprites, each with the
##     socket it follows, whether it draws over or behind the body, and its look tier.
## Each frame it reads the body sprite's animation, frame and flip_h and moves every layer by how far its
## socket moved from idle frame 0 (of `kit_base`, see below). Layers draw with the body's own material (use_parent_material), so they flash
## with the hero when hit and get the same colour response as the sheet (a kit colour that equals a swapped
## sheet colour is swapped with it). Rows without sockets (or tumbling ones, e.g. the roll) hide the overlay.

const CARRY_DEFAULT := ["idle", "walk", "run"]

static var _json_cache: Dictionary = {}

var body: AnimatedSprite2D
var tier := 1
var socket_set: Dictionary = {}  ## the sockets JSON
## v0.6.1 races: the idle-frame-0 sockets the layer `off` values were authored on, {dir: {socket: [x, y]}}. The
## set's own `base`, or, when the sockets JSON names `"kit_base": "<set id>"` (a baked race sheet), THAT set's
## base, so kits drawn for the v5 Hunfolk body land on the race's moved sockets (taller Sagiri, small Rillkin).
var kit_base: Dictionary = {}
var layer_data: Dictionary = {}  ## {dir: [layer entries]} for this hero and kit
var texture: Texture2D
var carry_anims: Array = CARRY_DEFAULT
var dir := ""  ## drawn direction of the row playing now (s, se, e, ne, n)
var stem := ""  ## animation name without the direction
var flipped := false
var shown := false  ## false while the row has no sockets or tumbles

var _behind: Node2D
var _front: Node2D
var _pool: Array = []  ## [{spr: Sprite2D, e: Dictionary, i: int}]
var _key := ""
var _t := 0.0


static func read_json(path: String) -> Dictionary:
	if _json_cache.has(path):
		return _json_cache[path]
	var out := {}
	if FileAccess.file_exists(path):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			out = d
	_json_cache[path] = out
	return out


static func sockets_path(set_id: String) -> String:
	return "res://data/visuals/%s_sockets.json" % set_id


## True if this sprite set has sockets, i.e. overlays can be placed on it.
static func has_sockets(set_id: String) -> bool:
	return not read_json(sockets_path(set_id)).is_empty()


## Point at a body sprite. `atlas` is class_kits.json / race_traits.json, `key` the kit or race id.
func bind(p_body: AnimatedSprite2D, set_id: String, hero: String, atlas_path: String, key: String, p_tier: int) -> void:
	body = p_body
	tier = p_tier
	socket_set = read_json(sockets_path(set_id))
	kit_base = socket_set.get("base", {})
	var kb := String(socket_set.get("kit_base", ""))
	if kb != "" and kb != set_id and has_sockets(kb):
		kit_base = read_json(sockets_path(kb)).get("base", kit_base)
	var atlas := read_json(atlas_path)
	var kit: Variant = (atlas.get("kits", {}) as Dictionary).get(key, {})
	layer_data = (kit as Dictionary).get(hero, {}) if kit is Dictionary else {}
	texture = null
	if not layer_data.is_empty() and ResourceLoader.exists(String(atlas.get("image", ""))):
		texture = load(String(atlas["image"]))
	_key = ""
	_ensure_roots()
	_sync()


func has_art() -> bool:
	return texture != null and not layer_data.is_empty() and not socket_set.is_empty()


func _ensure_roots() -> void:
	if _behind == null:
		_behind = Node2D.new()
		_behind.name = String(name) + "Behind"
		_behind.show_behind_parent = true
		_behind.use_parent_material = true
		_front = Node2D.new()
		_front.use_parent_material = true
		use_parent_material = true
		add_child(_front)
	if _behind.get_parent() == null and body != null:
		body.add_child(_behind)


func _exit_tree() -> void:
	if is_instance_valid(_behind):
		_behind.queue_free()


func _process(delta: float) -> void:
	_t += delta
	_sync()


## The socket `name` of the frame showing now, in sheet px from the feet (x already mirrored when flipped).
## Returns Vector2.INF when the row has no such socket.
func socket(sname: String) -> Vector2:
	var fr := _frame_sockets()
	var v: Variant = fr.get(sname)
	if not (v is Array):
		return Vector2.INF
	return Vector2(-float(v[0]) if flipped else float(v[0]), float(v[1]))


func _frame_sockets() -> Dictionary:
	if body == null:
		return {}
	var a: Variant = (socket_set.get("anims", {}) as Dictionary).get(String(body.animation))
	if not (a is Dictionary):
		return {}
	var frames: Array = a.get("frames", [])
	if frames.is_empty():
		return {}
	return frames[clampi(body.frame, 0, frames.size() - 1)]


func _sync() -> void:
	if body == null or not has_art():
		_set_shown(false)
		return
	var an := String(body.animation)
	var cut := an.rfind("_")
	var a: Variant = (socket_set.get("anims", {}) as Dictionary).get(an)
	if cut < 0 or not (a is Dictionary) or bool((a as Dictionary).get("tumble", false)):
		_set_shown(false)
		return
	stem = an.substr(0, cut)
	var d := an.substr(cut + 1)
	flipped = body.flip_h
	var key := "%s|%d" % [d, tier]
	if key != _key:
		_key = key
		dir = d
		_rebuild()
	_set_shown(true)
	var fr := _frame_sockets()
	var base: Dictionary = kit_base.get(dir, {})
	var carrying := stem in carry_anims
	for p in _pool:
		var e: Dictionary = p["e"]
		var spr: Sprite2D = p["spr"]
		spr.visible = carrying or not bool(e.get("held", false))
		var fo := String(e.get("follow", "back"))
		var now: Variant = fr.get(fo)
		var was: Variant = base.get(fo)
		var dx := 0.0
		var dy := 0.0
		if now is Array and was is Array:
			dx = float(now[0]) - float(was[0])
			dy = float(now[1]) - float(was[1])
		if bool(e.get("float", false)):
			dy += roundf(sin(_t * 2.4 + float(p["i"]) * 1.7) * 2.0)
		var off: Array = e["off"]
		var w := float((e["rect"] as Array)[2])
		var x := float(off[0]) + dx
		spr.flip_h = flipped
		spr.position = Vector2(-x - w if flipped else x, float(off[1]) + dy)


func _set_shown(on: bool) -> void:
	shown = on
	if _front:
		_front.visible = on
	if is_instance_valid(_behind):
		_behind.visible = on


func _rebuild() -> void:
	for p in _pool:
		(p["spr"] as Sprite2D).queue_free()
	_pool.clear()
	var ents: Array = (layer_data.get(dir, []) as Array).duplicate()
	ents.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("z", 0)) < int(b.get("z", 0)))
	var i := 0
	for e in ents:
		if int(e.get("tier", 1)) > tier:
			continue
		var at := AtlasTexture.new()
		at.atlas = texture
		var r: Array = e["rect"]
		at.region = Rect2(r[0], r[1], r[2], r[3])
		var spr := Sprite2D.new()
		spr.texture = at
		spr.centered = false
		spr.use_parent_material = true  # the body's flash.gdshader: same hit flash, same colour response
		(_front if bool(e.get("front", true)) else _behind).add_child(spr)
		_pool.append({"spr": spr, "e": e, "i": i})
		i += 1
