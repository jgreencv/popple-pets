class_name HD2DWorld
extends Node3D
## HD-2D: turns Hunto areas (HD2DArea) into one lit 3D diorama. 1 cell = 1 unit; x east, z south, y up.
## Ground: every cell's own 2D tile on a top face, side faces where the ground steps down (cliff tones from the
## area palette), skirts at the map edge. Water is one glossy plane. Props stand as pixel cards on their 2D ground
## contact, with box colliders from their 2D footprints. Lights come from the 2D lights. Extra relief (terraces,
## crates, rock to climb) comes from data/world/hd2d/<world>.json, so the slice is data, not hand-placed nodes.

const H_LAND := 0.0
const H_CLIFF := 3.0      ## 'c' cells: a rock ridge you climb
const H_VOID := 4.0       ## 'x' cells: forest wall you cannot climb
const WATER_Y := -0.32
const BED_Y := -1.1
const SKIRT_Y := -3.0
const PROP_PS := 1.0 / 32.0  ## 960x540 art (tiles and props are 32 px per cell)
const SLOT := 32
const PAD := 1

var cam_pitch := deg_to_rad(36.0)
var prop_lean := 0.5  ## share of the camera pitch a prop card leans back (characters lean fully)
var prop_sizes := {}  ## name part -> scale: the action fights stand trees, bamboo, posts and houses well over the bodies
var tall_props: Array[PixelSprite3D] = []
static var _fine_tex := {}

## cell -> {code, h, top: [tex, region] or null, side: [tex, region], climb: bool, area}
var cells: Dictionary = {}
var bounds := Rect2i()
var lights: Array[OmniLight3D] = []
var lantern_meta: Array = []  ## per light: base energy
var points: Dictionary = {}   ## "area:point" -> Vector3
var water_material: ShaderMaterial

var _atlas: Image
var _atlas_tex: ImageTexture
var _slots: Dictionary = {}   ## key -> Rect2 uv
var _img_cache: Dictionary = {}
var _next := 0
var _cols := 32


## places = [{area: HD2DArea, at: Vector2i (cell offset), crop: Rect2i (cells, optional)}]
func build(places: Array, relief: Dictionary) -> void:
	_atlas = Image.create_empty(_cols * (SLOT + PAD * 2), 48 * (SLOT + PAD * 2), false, Image.FORMAT_RGBA8)
	var first := true
	for p in places:
		var a: HD2DArea = p["area"]
		var off: Vector2i = p.get("at", Vector2i.ZERO)
		var crop: Rect2i = p.get("crop", Rect2i(0, 0, a.w, a.h))
		var cliff_side: Variant = _gen(a, "cliff_face0")
		var cliff_top: Variant = _gen(a, "cliff_top0")
		var forest: Variant = _gen(a, "f0")
		for y in range(crop.position.y, crop.end.y):
			for x in range(crop.position.x, crop.end.x):
				var c := a.code_at(x, y)
				var cell := Vector2i(x, y) + off
				if c == "x" or c == "":
					continue  # the 2D map's out-of-bounds lip: no ground here, the edge gets a skirt and a wall
				var d := {"code": c, "h": H_LAND, "top": a.tile_at(x, y), "side": cliff_side, "climb": false, "area": a.id}
				match c:
					"~":
						d["h"] = BED_Y
						d["top"] = null
					"c":
						d["h"] = H_CLIFF
						d["climb"] = true
						d["top"] = cliff_top if cliff_top != null else d["top"]
					"x":
						d["h"] = H_VOID
						d["top"] = forest
					"=", "v", "b":
						d["side"] = a.tile_at(x, y) if a.tile_at(x, y) != null else cliff_side
				if d["top"] == null and c != "~":
					d["top"] = _gen(a, "%s0" % c) if _gen(a, "%s0" % c) != null else _gen(a, "g0")
				cells[cell] = d
				if first:
					bounds = Rect2i(cell, Vector2i.ONE)
					first = false
				else:
					bounds = bounds.expand(cell).expand(cell + Vector2i.ONE)
		for k in a.points:
			var pt: Array = a.points[k]
			points["%s:%s" % [a.id, k]] = Vector3(float(pt[0]) + off.x, 0.0, float(pt[1]) + off.y)
	_apply_relief(relief, places)
	for k in relief.get("points", {}):
		var pt: Array = relief["points"][k]
		points["hd2d:%s" % k] = Vector3(float(pt[0]), 0.0, float(pt[1]))
	_build_ground()
	_build_water()
	_build_collision()
	for p in places:
		_build_props(p)
		_build_lights(p)
	for wl in _window_lights:
		var o := OmniLight3D.new()
		o.light_color = Color("ffa860")
		o.omni_range = 3.2 + float(wl["w"]) * 0.4
		o.omni_attenuation = 1.6
		o.light_specular = 0.2
		o.position = wl["at"]
		o.light_energy = 0.0
		add_child(o)
		lights.append(o)
		lantern_meta.append(0.55)
	_build_relief_cards(relief)


func height_at(cell: Vector2i) -> float:
	var d: Variant = cells.get(cell)
	return float((d as Dictionary)["h"]) if d is Dictionary else SKIRT_Y


# --- relief from data --------------------------------------------------------------------------------------------

var _relief_blocks: Array = []


func _apply_relief(relief: Dictionary, places: Array) -> void:
	var areas := {}
	for p in places:
		areas[(p["area"] as HD2DArea).id] = p
	for c in relief.get("carve", []):
		var p: Dictionary = areas.get(String(c.get("area", "")), {})
		if p.is_empty():
			continue
		var a: HD2DArea = p["area"]
		var off: Vector2i = p.get("at", Vector2i.ZERO)
		var r: Array = c["rect"]
		for y in range(int(r[1]), int(r[1]) + int(r[3])):
			for x in range(int(r[0]), int(r[0]) + int(r[2])):
				var cell := Vector2i(x, y) + off
				var d: Dictionary = cells.get(cell, {"code": "g", "h": H_LAND, "top": null, "side": _gen(a, "cliff_face0"), "climb": false, "area": a.id})
				var to := String(c.get("to", "d"))
				if to == "bridge":
					to = "v" if String(d.get("code", "")) == "~" else "b"
				d["code"] = to
				d["h"] = H_LAND
				d["climb"] = false
				if to == "~":
					d["h"] = BED_Y
					d["top"] = null
					cells[cell] = d
					bounds = bounds.expand(cell).expand(cell + Vector2i.ONE)
					continue
				d["top"] = _atlas_key_tile("boardwalk_v") if to == "v" or to == "b" else (_gen(a, "%s0" % to) if _gen(a, "%s0" % to) != null else _gen(a, "d0"))
				if to == "v":
					d["side"] = d["top"]
				cells[cell] = d
				bounds = bounds.expand(cell).expand(cell + Vector2i.ONE)
	for b in relief.get("blocks", []):
		var p: Dictionary = areas.get(String(b.get("area", "")), {})
		if p.is_empty():
			continue
		var a: HD2DArea = p["area"]
		var off: Vector2i = p.get("at", Vector2i.ZERO)
		var r: Array = b["rect"]
		var hgt := float(b.get("height", 1.0))
		var top_key := String(b.get("top", "stone"))
		var top: Variant = _gen(a, "r0")
		match top_key:
			"stone":
				top = _atlas_key_tile("stone_path")
			"wood":
				top = _atlas_key_tile("boardwalk_h")
			"grass":
				top = _atlas_key_tile("grass_0")
			"rock":
				top = _atlas_key_tile("grass_1")  # a grassy top on the outcrop, as the bank around it
		# cut stone sides from the town set, not the generated cliff face (it read as a dark placeholder, Dec 24)
		var side: Variant = _atlas_key_tile("stone_path") if top_key != "wood" else _atlas_key_tile("boardwalk_v")
		if side == null and top_key != "wood":
			side = _gen(a, "cliff_face0")
		for y in range(int(r[1]), int(r[1]) + int(r[3])):
			for x in range(int(r[0]), int(r[0]) + int(r[2])):
				var cell := Vector2i(x, y) + off
				var d: Dictionary = cells.get(cell, {})
				if d.is_empty():
					continue
				d["h"] = maxf(float(d["h"]), 0.0) + hgt
				d["top"] = top if top != null else d["top"]
				d["side"] = side if side != null else d["side"]
				d["climb"] = bool(b.get("climb", hgt > 2.2))
				d["code"] = "relief"
		_relief_blocks.append(b)


func _build_relief_cards(_relief: Dictionary) -> void:
	pass


# --- tile atlas --------------------------------------------------------------------------------------------------

func _gen(a: HD2DArea, key: String) -> Variant:
	if a.terrain == null or not a.terrain.gen.has(key):
		return null
	var src := a.terrain.tile_set.get_source(1) as TileSetAtlasSource
	if src == null:
		return null
	return [src.texture, src.get_tile_texture_region(a.terrain.gen[key])]


var _meta_keys: Dictionary = {}


func _atlas_key_tile(key: String) -> Variant:
	if _meta_keys.is_empty():
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(HD2DArea.ATLAS_META))
		if meta is Dictionary:
			_meta_keys = meta
	var r: Variant = _meta_keys.get(key)
	if not (r is Dictionary):
		return null
	return [load(TerrainTiles.ATLAS), Rect2i(int(r["x"]), int(r["y"]), int(r["w"]), int(r["h"]))]


## UV rect in the packed atlas for one [texture, region] tile (packed once, with a 1 px extruded border).
func _uv(t: Variant) -> Rect2:
	if t == null:
		return Rect2()
	var tex: Texture2D = t[0]
	var reg: Rect2i = t[1]
	var key := "%d:%d,%d,%d,%d" % [tex.get_rid().get_id(), reg.position.x, reg.position.y, reg.size.x, reg.size.y]
	if _slots.has(key):
		return _slots[key]
	var img: Image = _img_cache.get(tex.get_rid().get_id())
	if img == null:
		img = tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		_img_cache[tex.get_rid().get_id()] = img
	var tile := img.get_region(reg)
	if tile.get_width() != SLOT or tile.get_height() != SLOT:
		tile.resize(SLOT, SLOT, Image.INTERPOLATE_NEAREST)
	var col := _next % _cols
	var row := _next / _cols
	_next += 1
	var cs := SLOT + PAD * 2
	if (row + 1) * cs > _atlas.get_height():
		push_warning("HD2D: tile atlas full; reusing the first slot")
		return _slots.values()[0] if not _slots.is_empty() else Rect2()
	var o := Vector2i(col * cs + PAD, row * cs + PAD)
	_atlas.blit_rect(tile, Rect2i(0, 0, SLOT, SLOT), o)
	# extrude the border so nearest sampling never picks a neighbour slot
	_atlas.blit_rect(tile, Rect2i(0, 0, SLOT, 1), o + Vector2i(0, -1))
	_atlas.blit_rect(tile, Rect2i(0, SLOT - 1, SLOT, 1), o + Vector2i(0, SLOT))
	_atlas.blit_rect(tile, Rect2i(0, 0, 1, SLOT), o + Vector2i(-1, 0))
	_atlas.blit_rect(tile, Rect2i(SLOT - 1, 0, 1, SLOT), o + Vector2i(SLOT, 0))
	var aw := float(_atlas.get_width())
	var ah := float(_atlas.get_height())
	var uv := Rect2(o.x / aw, o.y / ah, SLOT / aw, SLOT / ah)
	_slots[key] = uv
	return uv


# --- ground mesh -------------------------------------------------------------------------------------------------

const CHUNK := 12  ## ground is split in 12 x 12 cell meshes so each one gets the lanterns near it (the Compatibility
                  ## renderer lights a mesh with at most 8 omni lights)


func _build_ground() -> void:
	var dirs := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var tools := {}
	for cell: Vector2i in cells:
		var d: Dictionary = cells[cell]
		var key := Vector2i(floori(cell.x / float(CHUNK)), floori(cell.y / float(CHUNK)))
		var st: SurfaceTool = tools.get(key)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = st
		var h := float(d["h"])
		if d["top"] != null:
			_quad_top(st, cell, h, _uv(d["top"]))
		var side_uv := _uv(d["side"])
		for dir: Vector2i in dirs:
			var nh := height_at(cell + dir)
			var n: Variant = cells.get(cell + dir)
			if n is Dictionary and String((n as Dictionary)["code"]) == "~":
				nh = BED_Y
			if nh < h - 0.01:
				_quad_side(st, cell, dir, nh, h, side_uv)
	var m := StandardMaterial3D.new()
	_atlas_tex = ImageTexture.create_from_image(_atlas)  # after every tile was packed
	m.albedo_texture = _atlas_tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var holder := Node3D.new()
	holder.name = "Ground"
	add_child(holder)
	for key: Vector2i in tools:
		var mi := MeshInstance3D.new()
		mi.name = "Chunk_%d_%d" % [key.x, key.y]
		mi.mesh = (tools[key] as SurfaceTool).commit()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		holder.add_child(mi)


func _quad_top(st: SurfaceTool, cell: Vector2i, h: float, uv: Rect2) -> void:
	var x0 := float(cell.x)
	var z0 := float(cell.y)
	var a := Vector3(x0, h, z0)
	var b := Vector3(x0 + 1, h, z0)
	var c := Vector3(x0 + 1, h, z0 + 1)
	var d := Vector3(x0, h, z0 + 1)
	_tri4(st, a, b, c, d, uv, Vector3.UP, Color.WHITE, Color.WHITE)


func _quad_side(st: SurfaceTool, cell: Vector2i, dir: Vector2i, lo: float, hi: float, uv: Rect2) -> void:
	# one face per unit of height so the tile repeats instead of stretching
	var x0 := float(cell.x)
	var z0 := float(cell.y)
	var y := hi
	while y > lo + 0.001:
		var y1 := maxf(lo, y - 1.0)
		var frac := y - y1
		var u := Rect2(uv.position, Vector2(uv.size.x, uv.size.y * frac))
		var p0: Vector3
		var p1: Vector3
		match dir:
			Vector2i(0, -1):
				p0 = Vector3(x0 + 1, 0, z0); p1 = Vector3(x0, 0, z0)
			Vector2i(1, 0):
				p0 = Vector3(x0 + 1, 0, z0 + 1); p1 = Vector3(x0 + 1, 0, z0)
			Vector2i(0, 1):
				p0 = Vector3(x0, 0, z0 + 1); p1 = Vector3(x0 + 1, 0, z0 + 1)
			_:
				p0 = Vector3(x0, 0, z0); p1 = Vector3(x0, 0, z0 + 1)
		var n := Vector3(dir.x, 0, dir.y)
		# darker toward the foot of a wall: cheap contact shade that also works on the Compatibility renderer
		var top_c := Color(0.92, 0.92, 0.92) if y >= hi - 0.01 else Color(0.82, 0.82, 0.82)
		var bot_c := Color(0.62, 0.62, 0.66) if y1 <= lo + 0.01 else Color(0.8, 0.8, 0.8)
		_tri4(st, p0 + Vector3(0, y, 0), p1 + Vector3(0, y, 0), p1 + Vector3(0, y1, 0), p0 + Vector3(0, y1, 0), u, n, top_c, bot_c)
		y = y1


func _tri4(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2, n: Vector3, ctop: Color, cbot: Color) -> void:
	var ua := uv.position
	var ub := uv.position + Vector2(uv.size.x, 0)
	var uc := uv.position + uv.size
	var ud := uv.position + Vector2(0, uv.size.y)
	for v in [[a, ua, ctop], [b, ub, ctop], [c, uc, cbot], [a, ua, ctop], [c, uc, cbot], [d, ud, cbot]]:
		st.set_normal(n)
		st.set_color(v[2])
		st.set_uv(v[1])
		st.add_vertex(v[0])


# --- water -------------------------------------------------------------------------------------------------------

func _build_water() -> void:
	# tiled like the ground, so lanterns near the water light (and glint on) the tile under them
	var lo := Vector2(bounds.position) - Vector2(8, 8)
	var hi := Vector2(bounds.end) + Vector2(8, 8)
	var m := ShaderMaterial.new()
	m.shader = preload("res://three_d/hd2d/water.gdshader")
	var holder := Node3D.new()
	holder.name = "Water"
	add_child(holder)
	var step := 16.0
	var pm := PlaneMesh.new()
	pm.size = Vector2(step, step)
	var z := lo.y
	while z < hi.y:
		var x := lo.x
		while x < hi.x:
			var mi := MeshInstance3D.new()
			mi.mesh = pm
			mi.position = Vector3(x + step / 2.0, WATER_Y, z + step / 2.0)
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)
			x += step
		z += step
	water_material = m


# --- collision ---------------------------------------------------------------------------------------------------

var _walls: StaticBody3D
var _window_lights: Array = []


func _build_collision() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	add_child(floor_body)
	var fs := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(bounds.size.x + 4, 2.0, bounds.size.y + 4)
	fs.shape = fb
	fs.position = Vector3(bounds.position.x + bounds.size.x / 2.0, -1.0, bounds.position.y + bounds.size.y / 2.0)
	floor_body.add_child(fs)
	var solid := StaticBody3D.new()
	solid.name = "Raised"
	solid.add_to_group(&"grabbable")
	add_child(solid)
	var climb := StaticBody3D.new()
	climb.name = "Climbable"
	climb.add_to_group(&"climbable")
	climb.add_to_group(&"grabbable")
	add_child(climb)
	_walls = StaticBody3D.new()
	_walls.name = "Walls"
	add_child(_walls)
	# row runs of equal (kind, height): water walls, raised blocks, and the void ring around the map
	for z in range(bounds.position.y - 1, bounds.end.y + 1):
		var run_start := -99999
		var run_key := ""
		for x in range(bounds.position.x - 1, bounds.end.x + 2):
			var key := _col_key(Vector2i(x, z))
			if key != run_key:
				if run_key != "":
					_add_run(solid, climb, run_key, run_start, x - 1, z)
				run_key = key
				run_start = x


func _col_key(cell: Vector2i) -> String:
	var d: Variant = cells.get(cell)
	if not (d is Dictionary):
		return "wall:8"
	var dd: Dictionary = d
	if String(dd["code"]) == "~":
		return "wall:12"  # taller than anything you can climb, so no ledge or jump ever lands on water
	var h := float(dd["h"])
	if h > 0.05:
		return "%s:%.2f" % ["climb" if dd["climb"] else "solid", h]
	return ""


func _add_run(solid: StaticBody3D, climb: StaticBody3D, key: String, x0: int, x1: int, z: int) -> void:
	var parts := key.split(":")
	var h := float(parts[1])
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	var lo := -1.0
	b.size = Vector3(x1 - x0 + 1, h - lo, 1.0)
	cs.shape = b
	cs.position = Vector3(x0 + (x1 - x0 + 1) / 2.0, (h + lo) / 2.0, z + 0.5)
	if parts[0] == "wall":
		_walls.add_child(cs)
	else:
		(climb if parts[0] == "climb" else solid).add_child(cs)


## How much bigger a prop stands for its name (1 unless the open scene set `prop_sizes`).
func _prop_size(nm: String) -> float:
	nm = nm.to_lower()
	for k: String in prop_sizes:
		if nm.contains(k):
			return float(prop_sizes[k])
	return 1.0


## The same drawing with four pixels for each one, corners rounded by the Scale2x rule (no new colours).
static func fine(tex: Texture2D, region: Rect2) -> Texture2D:
	while tex is AtlasTexture and (tex as AtlasTexture).atlas:
		region.position += (tex as AtlasTexture).region.position
		tex = (tex as AtlasTexture).atlas
	var key := "%s %s" % [tex.get_rid(), region]
	if _fine_tex.has(key):
		return _fine_tex[key]
	var all := tex.get_image()
	if all.is_compressed():
		all.decompress()
	var im := all.get_region(Rect2i(region))
	im.convert(Image.FORMAT_RGBA8)
	var w := im.get_width()
	var h := im.get_height()
	var out := Image.create(w * 2, h * 2, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var e := im.get_pixel(x, y)
			var up := im.get_pixel(x, maxi(0, y - 1))
			var dn := im.get_pixel(x, mini(h - 1, y + 1))
			var lf := im.get_pixel(maxi(0, x - 1), y)
			var rt := im.get_pixel(mini(w - 1, x + 1), y)
			var cut := up != dn and lf != rt
			out.set_pixel(x * 2, y * 2, lf if cut and lf == up else e)
			out.set_pixel(x * 2 + 1, y * 2, rt if cut and up == rt else e)
			out.set_pixel(x * 2, y * 2 + 1, lf if cut and lf == dn else e)
			out.set_pixel(x * 2 + 1, y * 2 + 1, rt if cut and dn == rt else e)
	_fine_tex[key] = ImageTexture.create_from_image(out)
	return _fine_tex[key]


## Tall props standing between the camera and `at` thin out, so a tree never hides the fight.
func see_through(points: Array, delta: float) -> void:
	for c: PixelSprite3D in tall_props:
		var w := c.cell.x * c.pixel_size * c.scale.x * 0.5
		var h := c.cell.y * c.pixel_size * c.scale.y
		var hide := false
		for at: Vector3 in points:
			var dz := c.global_position.z - at.z
			# the camera looks down at `cam_pitch`: a prop dz in front covers what is up to h / tan(pitch) behind it
			if dz > 0.0 and dz < h / tan(cam_pitch) and absf(c.global_position.x - at.x) < w:
				hide = true
				break
		var f := float(c.get_meta("fade", 0.0))
		var to := move_toward(f, 0.75 if hide else 0.0, delta * 3.0)
		if to != f:
			c.set_meta("fade", to)
			c.mat.set_shader_parameter(&"thin", to)


# --- props and lights --------------------------------------------------------------------------------------------

func _build_props(p: Dictionary) -> void:
	var a: HD2DArea = p["area"]
	var off: Vector2i = p.get("at", Vector2i.ZERO)
	var crop: Rect2i = p.get("crop", Rect2i(0, 0, a.w, a.h))
	var crop_px := Rect2(Vector2(crop.position) * 32.0, Vector2(crop.size) * 32.0)
	var holder := Node3D.new()
	holder.name = "Props_%s" % a.id
	add_child(holder)
	for pr in a.props:
		var r: Rect2 = pr["rect"]
		var foot := Vector2(r.get_center().x, r.end.y)
		if not crop_px.has_point(foot - Vector2(0, 1)):
			continue
		var tex: Texture2D = pr["tex"]
		var region: Rect2 = pr["region"]
		var grow := _prop_size(String(pr["name"]) + String(pr["kit"]))
		if grow >= 1.9:  # twice the size: twice the pixels too, so its edges stay as fine as the sprites'
			tex = fine(tex, region)
			region = Rect2(Vector2.ZERO, tex.get_size())
		var c := PixelSprite3D.card(tex, region, PROP_PS * (r.size.x / maxf(1.0, region.size.x)), cam_pitch * prop_lean, bool(pr["flip"]))
		var cell := Vector2i(int(floor(foot.x / 32.0)), int(floor((foot.y - 1.0) / 32.0))) + off
		var base := maxf(0.0, height_at(cell))
		c.position = Vector3(foot.x / 32.0 + off.x, base, foot.y / 32.0 + off.y - 0.02)
		c.name = String(pr["name"])
		if grow > 1.0:
			c.scale = Vector3.ONE * grow
			tall_props.append(c)
		holder.add_child(c)
		var nm := (String(pr["name"]) + String(pr["kit"])).to_lower()
		if (nm.contains("house") or nm.contains("shop") or nm.contains("teahouse") or nm.contains("dojo")) and not a.lights.any(func(l): return l.get("kind") == &"window" and (l["at"] as Vector2).distance_to(foot) < 60.0):
			_window_lights.append({"at": Vector3(c.position.x, 1.1, c.position.z + 0.7), "w": r.size.x / 32.0})
	var solid := StaticBody3D.new()
	solid.name = "PropSolids_%s" % a.id
	holder.add_child(solid)
	var crates := StaticBody3D.new()
	crates.name = "Standable_%s" % a.id
	crates.add_to_group(&"grabbable")
	holder.add_child(crates)
	for s: Rect2 in a.solids:
		if not crop_px.has_point(s.get_center()):
			continue
		var hgt := 2.4
		var standable := false
		for pr in a.props:
			var r: Rect2 = pr["rect"]
			if r.grow(2.0).encloses(Rect2(s.get_center(), Vector2.ZERO)) or (absf(r.end.y - s.end.y) < 20.0 and r.get_center().distance_to(s.get_center()) < r.size.x):
				hgt = clampf(r.size.y / 32.0 * 0.75, 0.6, 3.6)
				var nm := String(pr["name"]).to_lower() + String(pr["kit"]).to_lower()
				if nm.contains("crate") or nm.contains("barrel") or nm.contains("box"):
					hgt = clampf(r.size.y / 32.0 * 0.8, 0.6, 1.4)
					standable = true
				break
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		var depth := maxf(0.3, s.size.y / 32.0)
		var cz := s.get_center().y / 32.0
		if standable:
			# 2D colliders are thin foot strips; a crate you stand on needs its whole top
			depth = clampf(s.size.x / 32.0, 0.6, 1.0)
			cz = s.end.y / 32.0 - depth / 2.0
		b.size = Vector3(s.size.x / 32.0, hgt, depth)
		cs.shape = b
		cs.position = Vector3(s.get_center().x / 32.0 + off.x, hgt / 2.0, cz + off.y)
		(crates if standable else solid).add_child(cs)


func _build_lights(p: Dictionary) -> void:
	var a: HD2DArea = p["area"]
	var off: Vector2i = p.get("at", Vector2i.ZERO)
	var crop: Rect2i = p.get("crop", Rect2i(0, 0, a.w, a.h))
	for l in a.lights:
		var at: Vector2 = l["at"]
		if not Rect2(Vector2(crop.position) * 32.0, Vector2(crop.size) * 32.0).has_point(at):
			continue
		var o := OmniLight3D.new()
		var kind := String(l.get("kind", "lantern"))
		o.light_color = l.get("color", Color("ffb466"))
		o.omni_range = 8.5 if kind != "window" else 5.0
		o.omni_attenuation = 1.4
		o.shadow_enabled = false
		o.light_specular = 0.6
		o.position = Vector3(at.x / 32.0 + off.x, maxf(0.8, float(l["z"]) / 32.0), at.y / 32.0 + off.y - 0.1)
		o.light_energy = 0.0
		add_child(o)
		lights.append(o)
		lantern_meta.append(clampf(float(l.get("energy", 1.0)), 0.6, 1.6) * (0.7 if kind == "window" else 1.0))
