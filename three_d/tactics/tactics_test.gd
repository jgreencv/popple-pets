class_name PP3DTactics
extends Node3D
## First-pass DYNAMIC turn-based battle test (FFT height map + Dofus turn bar, made lively):
## 8x8 board with 3 height levels, speed-ordered turns, Move / Action / Wait, camera push-in on
## the attacker -> cut to the target on impact -> ease back wide, hit tiers (hitstop + shake +
## knockback), skill banners, Mudlet AI, and a pushable boulder that rolls off the ledge.
## Run with `-- --demo` for the autopilot capture (~40 s, then quits).

const T = preload("res://three_d/models/toon.gd")
const HUD = preload("res://three_d/tactics/tactics_hud.gd")

const N := 8
const HS := 0.4  # height step (world units per level)
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
## Height map, row = z (far -> near), col = x (left -> right).
const HEIGHTS := [
	[2, 2, 2, 1, 0, 0, 0, 0],
	[2, 2, 2, 1, 0, 0, 0, 0],
	[2, 2, 2, 1, 0, 0, 1, 1],
	[1, 1, 1, 0, 0, 0, 1, 1],
	[0, 0, 0, 0, 0, 0, 0, 0],
	[0, 0, 0, 0, 0, 0, 0, 0],
	[0, 0, 0, 0, 0, 0, 0, 1],
	[0, 0, 0, 0, 0, 0, 1, 1],
]
const OBSTACLES := {Vector2i(0, 6): "tree", Vector2i(5, 6): "rock", Vector2i(7, 0): "bush", Vector2i(4, 0): "rock"}
const BOULDER_START := Vector2i(2, 1)

const C_GRASS := Color("bfe3a4")
const C_GRASS2 := Color("b2dc98")
const C_EARTH := Color("e3c9a4")
const C_EARTH2 := Color("d6b891")
const C_BLUE := Color(0.45, 0.65, 1.0, 0.5)
const C_GREEN := Color(0.45, 0.85, 0.5, 0.5)
const C_CORAL := Color(1.0, 0.5, 0.42, 0.55)
const C_CURSOR := Color(1.0, 0.86, 0.45, 0.75)


class Unit:
	var name := ""
	var key := ""
	var side := 0  # 0 ally, 1 foe
	var lv := 1
	var hp := 10
	var max_hp := 10
	var spd := 5
	var mv := 3
	var atk := 10
	var element := ""
	var el_color := Color.WHITE
	var color := Color.WHITE
	var cell := Vector2i.ZERO
	var node: Node3D  # root (positioned on the tile)
	var model: Node3D  # PP3DHero / PP3DPopple
	var alive := true
	var skills: Array = []  # Array of Dictionary


var demo := false
var hud: PP3DTacticsHud
var cam: Camera3D
var units: Array = []
var boulder: Node3D
var boulder_cell := BOULDER_START
var tile_mesh: Dictionary = {}  # cell -> MeshInstance3D overlay
var cursor_mi: MeshInstance3D
var marker: Node3D
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
var _cam_tw: Tween
var _shake := 0.0
var _shake_amp := 0.0
var _round: Array = []
var _cur: Unit
var _over := false
var _time := 0.0
# player input state
var _state := ""  # "", menu, move, action, target
var _menu_items: Array = []
var _menu_sel := 0
var _cursor := Vector2i.ZERO
var _sel_cells: Array = []
var _moved := false
var _skill: Dictionary = {}
signal _player_done


func _ready() -> void:
	demo = "--demo" in OS.get_cmdline_user_args()
	_env()
	_board()
	_spawn_units()
	hud = HUD.new()
	add_child(hud)
	hud.set_unit(null)
	_cam_wide(null, 0.0)
	_battle()


# ================================================================ scene
func _env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("a9cdee")
	sm.sky_horizon_color = Color("f3e3ea")
	sm.ground_horizon_color = Color("efe2e8")
	sm.ground_bottom_color = Color("cfdcbc")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = false
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffe9cc")
	sun.light_energy = 0.95
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 36.0
	cam.far = 200.0
	add_child(cam)


func _wbox(parent: Node3D, size: Vector3, col: Color, pos: Vector3, rim := 0.2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = T.box(size)
	mi.material_override = T.wmat(col, rim)
	mi.position = pos
	parent.add_child(mi)
	return mi


func _wmesh(parent: Node3D, mesh: Mesh, col: Color, pos: Vector3, scl := Vector3.ONE, rim := 0.25) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = T.wmat(col, rim)
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _board() -> void:
	var b := Node3D.new()
	b.name = "Board"
	add_child(b)
	# soft meadow skirt under the board
	_wbox(b, Vector3(30, 0.4, 30), Color("cfe6b8"), Vector3(0, -0.75, 0), 0.0)
	_wbox(b, Vector3(N + 0.6, 0.4, N + 0.6), Color("d8bf9a"), Vector3(0, -0.45, 0), 0.1)
	for z in N:
		for x in N:
			var c := Vector2i(x, z)
			var h: int = HEIGHTS[z][x]
			var top := h * HS
			var alt := (x + z) % 2 == 0
			var ebot := -0.3
			# earth column (stacked blocks: one per level for the soft stepped look)
			for lvl in h + 1:
				var y0 := ebot if lvl == 0 else (lvl - 1) * HS + 0.0
				var y1 := lvl * HS - 0.07
				if y1 - y0 < 0.05:
					continue
				var shade := C_EARTH if (lvl + x + z) % 2 == 0 else C_EARTH2
				_wbox(b, Vector3(0.98, y1 - y0, 0.98), shade, Vector3(_wx(x), (y0 + y1) * 0.5, _wz(z)), 0.15)
			# grass cap
			_wbox(b, Vector3(0.98, 0.09, 0.98), C_GRASS if alt else C_GRASS2, Vector3(_wx(x), top - 0.045, _wz(z)), 0.3)
			# tiny tufts for life
			if (x * 7 + z * 3) % 5 == 0 and not OBSTACLES.has(c):
				_wmesh(b, T.sphere(0.06), Color("9fd08a"), Vector3(_wx(x) + 0.32, top + 0.02, _wz(z) - 0.3), Vector3(1, 0.6, 1))
	for c in OBSTACLES:
		_obstacle(b, c, OBSTACLES[c])
	# background hills + trees (static, wmat)
	for i in 9:
		var a := -0.3 + i * 0.42
		var r := 13.0 + (i % 3) * 2.0
		var p := Vector3(cos(a) * r - 2.0, -0.6, -absf(sin(a)) * r - 3.0)
		_wmesh(b, T.sphere(3.0 + (i % 2)), Color("b9dca2") if i % 2 == 0 else Color("a9d394"), p, Vector3(1.4, 0.6, 1.0), 0.1)
	for i in 7:
		var p2 := Vector3(-7.5 + i * 2.6, -0.55, -7.0 - (i % 2) * 1.5)
		_tree(b, p2, 1.1 + (i % 3) * 0.2)
	# boulder
	boulder = Node3D.new()
	boulder.name = "Boulder"
	add_child(boulder)
	var bm := _wmesh(boulder, T.sphere(0.36), Color("c9bfb4"), Vector3(0, 0.36, 0), Vector3(1, 0.95, 1), 0.3)
	_wmesh(bm, T.sphere(0.12), Color("b3a99f"), Vector3(0.18, 0.16, -0.22), Vector3.ONE, 0.2)
	_wmesh(bm, T.sphere(0.09), Color("a6c88e"), Vector3(-0.1, 0.3, 0.12), Vector3(1.4, 0.5, 1.2), 0.2)
	boulder.position = top_of(boulder_cell)
	# overlays
	for z in N:
		for x in N:
			var c := Vector2i(x, z)
			var mi := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(0.9, 0.9)
			mi.mesh = pm
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = C_BLUE
			mi.material_override = m
			mi.position = top_of(c) + Vector3(0, 0.012, 0)
			mi.visible = false
			add_child(mi)
			tile_mesh[c] = mi
	cursor_mi = MeshInstance3D.new()
	var cm := TorusMesh.new()
	cm.inner_radius = 0.34
	cm.outer_radius = 0.44
	cm.rings = 4
	cm.ring_segments = 4
	cursor_mi.mesh = cm
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color("f2c25e")
	cursor_mi.material_override = cmat
	cursor_mi.rotation.y = PI * 0.25
	cursor_mi.scale = Vector3(1, 0.15, 1)
	cursor_mi.visible = false
	add_child(cursor_mi)
	marker = Node3D.new()
	var mm := MeshInstance3D.new()
	var pr := PrismMesh.new()
	pr.size = Vector3(0.22, 0.26, 0.22)
	mm.mesh = pr
	var mmat := StandardMaterial3D.new()
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.albedo_color = Color("f2c25e")
	mm.material_override = mmat
	mm.rotation.x = PI
	marker.add_child(mm)
	add_child(marker)


func _obstacle(b: Node3D, c: Vector2i, kind: String) -> void:
	var p := top_of(c)
	match kind:
		"tree":
			_tree(b, p, 0.9)
		"rock":
			_wmesh(b, T.sphere(0.32), Color("cfc6bd"), p + Vector3(0, 0.18, 0), Vector3(1.2, 0.8, 1.0), 0.3)
			_wmesh(b, T.sphere(0.18), Color("bdb3a8"), p + Vector3(0.22, 0.1, 0.18), Vector3.ONE, 0.3)
		"bush":
			_wmesh(b, T.sphere(0.3), Color("94cc86"), p + Vector3(0, 0.22, 0), Vector3(1.2, 0.85, 1.1), 0.3)
			_wmesh(b, T.sphere(0.2), Color("a6d898"), p + Vector3(0.2, 0.3, 0.1), Vector3.ONE, 0.3)
			_wmesh(b, T.sphere(0.06), Color("f2a7b8"), p + Vector3(-0.1, 0.45, 0.2), Vector3.ONE, 0.2)


func _tree(b: Node3D, p: Vector3, s: float) -> void:
	_wmesh(b, T.cyl(0.07 * s, 0.1 * s, 0.6 * s), Color("b48e6e"), p + Vector3(0, 0.3 * s, 0))
	_wmesh(b, T.sphere(0.38 * s), Color("9ccf8c"), p + Vector3(0, 0.85 * s, 0), Vector3(1, 0.9, 1), 0.3)
	_wmesh(b, T.sphere(0.26 * s), Color("aedb9c"), p + Vector3(0.1 * s, 1.15 * s, 0.05 * s), Vector3.ONE, 0.3)


func _wx(x: int) -> float:
	return x - (N - 1) * 0.5


func _wz(z: int) -> float:
	return z - (N - 1) * 0.5


func h_at(c: Vector2i) -> int:
	return HEIGHTS[c.y][c.x]


func top_of(c: Vector2i) -> Vector3:
	return Vector3(_wx(c.x), h_at(c) * HS, _wz(c.y))


func in_board(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < N and c.y < N


func unit_at(c: Vector2i) -> Unit:
	for u in units:
		if u.alive and u.cell == c:
			return u
	return null


func blocked(c: Vector2i) -> bool:
	return not in_board(c) or OBSTACLES.has(c) or c == boulder_cell or unit_at(c) != null


# ================================================================ units
func _spawn_units() -> void:
	_add_unit({"name": "Hero", "key": "hero", "side": 0, "lv": 5, "hp": 60, "spd": 7, "mv": 4, "atk": 14,
		"element": "Steel", "el": Color("8aa0bd"), "color": Color("c9655f"), "cell": Vector2i(3, 4),
		"skills": [{"name": "Strike", "power": 1.0, "tier": "light", "range": 1},
			{"name": "Charged Strike", "power": 1.35, "tier": "heavy", "range": 1, "banner": true}]})
	_add_unit({"name": "Fox Kit", "key": "foxkit", "side": 0, "lv": 4, "hp": 34, "spd": 9, "mv": 4, "atk": 9,
		"element": "Ember", "el": Color("e89a5a"), "color": Color("e7965a"), "cell": Vector2i(3, 6),
		"skills": [{"name": "Scratch", "power": 1.0, "tier": "light", "range": 1}]})
	_add_unit({"name": "Froggle", "key": "froggle", "side": 0, "lv": 4, "hp": 30, "spd": 8, "mv": 3, "atk": 11,
		"element": "Water", "el": Color("6fb3d9"), "color": Color("7cc49a"), "cell": Vector2i(2, 2),
		"skills": [{"name": "Reed Splash", "power": 1.1, "tier": "light", "range": 3, "banner": true, "ranged": true}]})
	_add_unit({"name": "Mudlet", "key": "mudlet", "side": 1, "lv": 4, "hp": 40, "spd": 5, "mv": 2, "atk": 9,
		"element": "Earth", "el": Color("b08a64"), "color": Color("a9825e"), "cell": Vector2i(4, 1),
		"skills": [{"name": "Tackle", "power": 1.0, "tier": "light", "range": 1}]})
	_add_unit({"name": "Mudlet B", "key": "mudlet", "side": 1, "lv": 3, "hp": 44, "spd": 4, "mv": 2, "atk": 8,
		"element": "Earth", "el": Color("b08a64"), "color": Color("8f6e52"), "cell": Vector2i(6, 5),
		"skills": [{"name": "Tackle", "power": 1.0, "tier": "light", "range": 1}]})


func _add_unit(d: Dictionary) -> void:
	var u := Unit.new()
	u.name = d.name
	u.key = d.key
	u.side = d.side
	u.lv = d.lv
	u.hp = d.hp
	u.max_hp = d.hp
	u.spd = d.spd
	u.mv = d.mv
	u.atk = d.atk
	u.element = d.element
	u.el_color = d.el
	u.color = d.color
	u.cell = d.cell
	u.skills = d.skills
	u.node = Node3D.new()
	u.node.name = u.name
	add_child(u.node)
	# side ring under the unit
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.3
	tm.outer_radius = 0.38
	tm.rings = 20
	tm.ring_segments = 4
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color("7fa8de") if u.side == 0 else Color("e07a6e")
	ring.material_override = rm
	ring.scale = Vector3(1, 0.12, 1)
	ring.position.y = 0.02
	u.node.add_child(ring)
	if u.key == "hero":
		var hm := PP3DKit.make_hero()
		hm.scale = Vector3.ONE * 0.62 * PP3DHero.HEIGHT / PP3DKit.hero_height()
		u.model = hm
	else:
		var pm := PP3DKit.make_popple()
		pm.build(u.key)
		pm.scale = Vector3.ONE * {"froggle": 2.2, "foxkit": 1.7, "mudlet": 1.05}[u.key]
		u.model = pm
	u.node.add_child(u.model)
	u.node.position = top_of(u.cell)
	_face(u, Vector3(0, 0, -1) if u.side == 0 else Vector3(-1, 0, 0.4))
	units.append(u)


func _face(u: Unit, dir: Vector3) -> void:
	dir.y = 0
	if dir.length() < 0.01:
		return
	u.model.rotation.y = atan2(-dir.x, -dir.z)


func _face_tw(u: Unit, dir: Vector3) -> void:
	dir.y = 0
	if dir.length() < 0.01:
		return
	var tgt := atan2(-dir.x, -dir.z)
	var cur := u.model.rotation.y
	tgt = cur + wrapf(tgt - cur, -PI, PI)
	create_tween().tween_property(u.model, "rotation:y", tgt, 0.15)


# ================================================================ turn order
func _alive(side := -1) -> Array:
	return units.filter(func(u: Unit) -> bool: return u.alive and (side < 0 or u.side == side))


func _sorted_alive() -> Array:
	var a := _alive()
	a.sort_custom(func(p: Unit, q: Unit) -> bool: return p.spd > q.spd)
	return a


func _upcoming(count := 8) -> Array:
	var out: Array = []
	for u in _round:
		if u.alive:
			out.append(u)
	var nxt := _sorted_alive()
	while out.size() < count and not nxt.is_empty():
		out.append_array(nxt)
	return out.slice(0, count)


func _refresh_bar() -> void:
	var list: Array = []
	if _cur and _cur.alive:
		list.append(_cur)
	list.append_array(_upcoming(6))
	hud.set_turn_bar(list.slice(0, 7))


func _battle() -> void:
	await get_tree().create_timer(0.6).timeout
	hud.toast("Battle start!")
	_refresh_bar()
	await get_tree().create_timer(1.0).timeout
	while not _over:
		if _round.is_empty():
			_round = _sorted_alive()
		_cur = _round.pop_front()
		if not _cur.alive:
			continue
		_refresh_bar()
		hud.set_unit(_cur)
		marker.visible = true
		await _cam_wide(_cur, 0.5)
		if _cur.side == 1:
			await _enemy_turn(_cur)
		elif demo:
			await _demo_turn(_cur)
		else:
			await _player_turn(_cur)
		_clear_tiles()
		hud.show_menu("", [])
		print("[turn] %s done; " % _cur.name, units.map(func(x: Unit) -> String: return "%s%s hp%d" % [x.name, x.cell, x.hp]))
		if demo and _alive(1).size() < 2:
			_over = true
			marker.visible = false
			await _wait(0.4)
			hud.banner("Mudlet down!", "TACTICS TEST", Color("6cc4a4"))
			for u in _alive(0):
				u.model.play("happy" if u.key != "hero" else "jump")
			break
		if _alive(1).is_empty():
			_over = true
			marker.visible = false
			hud.banner("Victory!", "BATTLE", Color("6cc4a4"))
			for u in _alive(0):
				u.model.play("happy" if u.key != "hero" else "jump")
		elif _alive(0).is_empty():
			_over = true
			hud.banner("Defeat", "BATTLE", Color("e07a6e"))
		await get_tree().create_timer(0.25).timeout


# ================================================================ grid queries
func reach(u: Unit) -> Dictionary:
	var came := {u.cell: u.cell}
	var dist := {u.cell: 0}
	var q: Array = [u.cell]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if dist[c] >= u.mv:
			continue
		for d in DIRS:
			var n: Vector2i = c + d
			if dist.has(n) or not in_board(n) or OBSTACLES.has(n) or n == boulder_cell:
				continue
			if absi(h_at(n) - h_at(c)) > 1:
				continue
			var o := unit_at(n)
			if o and o.side != u.side:
				continue
			dist[n] = dist[c] + 1
			came[n] = c
			q.append(n)
	# can't end on an occupied tile
	for c in came.keys():
		if c != u.cell and unit_at(c) != null:
			came.erase(c)
	return came


func path_to(came: Dictionary, from: Vector2i, to: Vector2i) -> Array:
	var p: Array = [to]
	var c := to
	var guard := 0
	while c != from and guard < 64:
		c = came.get(c, from)
		p.push_front(c)
		guard += 1
	return p


func range_cells(u: Unit, sk: Dictionary, from: Vector2i) -> Array:
	var out: Array = []
	var r: int = sk.range
	for z in N:
		for x in N:
			var c := Vector2i(x, z)
			var dd := absi(c.x - from.x) + absi(c.y - from.y)
			if dd < 1 or dd > r:
				continue
			if not sk.get("ranged", false) and absi(h_at(c) - h_at(from)) > 1:
				continue
			out.append(c)
	return out


func targets_in(u: Unit, sk: Dictionary, from: Vector2i) -> Array:
	var out: Array = []
	for c in range_cells(u, sk, from):
		var o := unit_at(c)
		if o and o.side != u.side:
			out.append(o)
	return out


## Direction the unit would push the boulder, or ZERO if it can't.
func push_dir(u: Unit) -> Vector2i:
	var d := boulder_cell - u.cell
	if absi(d.x) + absi(d.y) != 1 or absi(h_at(boulder_cell) - h_at(u.cell)) > 1:
		return Vector2i.ZERO
	var n := boulder_cell + d
	if in_board(n) and (OBSTACLES.has(n) or h_at(n) > h_at(boulder_cell)):
		return Vector2i.ZERO
	return d


# ================================================================ tiles / cursor
func _show_tiles(cells: Array, col: Color) -> void:
	_clear_tiles()
	_sel_cells = cells
	for c in cells:
		var mi: MeshInstance3D = tile_mesh[c]
		(mi.material_override as StandardMaterial3D).albedo_color = col
		mi.visible = true


func _clear_tiles() -> void:
	for c in tile_mesh:
		tile_mesh[c].visible = false
	cursor_mi.visible = false
	_sel_cells = []


func _set_cursor(c: Vector2i) -> void:
	_cursor = c
	cursor_mi.visible = true
	cursor_mi.position = top_of(c) + Vector3(0, 0.03, 0)
	var o := unit_at(c)
	hud.set_unit(o if o else _cur)


func _process(delta: float) -> void:
	_time += delta
	if _cur and is_instance_valid(_cur.node):
		marker.position = _cur.node.position + Vector3(0, _head_y(_cur) + 0.25 + 0.06 * sin(_time * 4.0), 0)
		marker.rotation.y = _time * 2.0
	if cursor_mi.visible:
		cursor_mi.scale = Vector3.ONE * (1.0 + 0.05 * sin(_time * 6.0))
		cursor_mi.scale.y = 0.15
	cam.global_position = cam_pos
	if cam_pos.distance_to(cam_look) > 0.01:
		cam.look_at(cam_look, Vector3.UP)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		var k := _shake_amp * (_shake / 0.3)
		cam.h_offset = randf_range(-k, k)
		cam.v_offset = randf_range(-k, k)
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


func _head_y(u: Unit) -> float:
	match u.key:
		"hero":
			return 1.1
		"mudlet":
			return 0.85
		"foxkit":
			return 0.65
	return 0.55


# ================================================================ camera
const WIDE_OFF := Vector3(2.8, 7.6, 9.0)


func _cam_to(pos: Vector3, look: Vector3, dur: float, trans := Tween.TRANS_SINE) -> void:
	if _cam_tw:
		_cam_tw.kill()
	if dur <= 0.0:
		cam_pos = pos
		cam_look = look
		return
	_cam_tw = create_tween().set_parallel(true).set_trans(trans).set_ease(Tween.EASE_IN_OUT)
	_cam_tw.tween_property(self, "cam_pos", pos, dur)
	_cam_tw.tween_property(self, "cam_look", look, dur)
	await _cam_tw.finished


## Wide board view, nudged a little toward the focus unit.
func _cam_wide(u: Unit, dur: float) -> void:
	var c := Vector3(0, 0.2, 0.1)
	if u:
		c = c.lerp(u.node.position, 0.22)
	await _cam_to(c + WIDE_OFF, c, dur)


func _shake_cam(amp: float) -> void:
	_shake = 0.3
	_shake_amp = amp


func _hitstop(nodes: Array, t: float) -> void:
	for n in nodes:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(t).timeout
	for n in nodes:
		if is_instance_valid(n):
			n.process_mode = Node.PROCESS_MODE_INHERIT


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


# ================================================================ actions
func _do_move(u: Unit, came: Dictionary, to: Vector2i) -> void:
	var path := path_to(came, u.cell, to)
	u.model.set_move(0.5)
	for i in range(1, path.size()):
		var a: Vector2i = path[i - 1]
		var b: Vector2i = path[i]
		var pa := top_of(a)
		var pb := top_of(b)
		_face(u, pb - pa)
		var tw := create_tween()
		if h_at(a) != h_at(b):
			var mid := (pa + pb) * 0.5 + Vector3(0, maxf(pa.y, pb.y) - (pa.y + pb.y) * 0.5 + 0.35, 0)
			tw.tween_property(u.node, "position", mid, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(u.node, "position", pb, 0.12).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		else:
			tw.tween_property(u.node, "position", pb, 0.2)
		await tw.finished
	u.model.set_move(0.0)
	u.cell = to


func _attack(u: Unit, t: Unit, sk: Dictionary) -> void:
	var heavy: bool = sk.tier == "heavy"
	var a := u.node.position
	var b := t.node.position
	var dir := b - a
	dir.y = 0
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP)
	_face(u, dir)
	_face_tw(t, -dir)
	if sk.get("banner", false):
		hud.banner(sk.name, u.element.to_upper() + " SKILL", u.el_color)
	# 1) push in on the attacker (over the shoulder)
	var push_dur := 0.55 if heavy else 0.45
	await _cam_to(a - dir * 2.6 + side * 1.2 + Vector3.UP * (_head_y(u) + 1.3),
		a.lerp(b, 0.45) + Vector3.UP * 0.4, push_dur, Tween.TRANS_CUBIC)
	# 2) wind-up / strike
	var impact := 0.22
	if u.key == "hero":
		u.model.play("heavy" if heavy else "attack")
		impact = 0.34 if heavy else 0.2
		if heavy:
			# slow creep during the wind-up sells the charge
			_cam_to(cam_pos + dir * 0.35, cam_look, 0.3)
	else:
		u.model.play("attack")
	if sk.get("ranged", false):
		await _wait(0.15)
		await _projectile(a + Vector3.UP * 0.35, b + Vector3.UP * 0.35, u.el_color)
	else:
		await _wait(impact)
	# 3) cut to the target on impact
	if _cam_tw:
		_cam_tw.kill()
	cam_pos = b - side * 2.9 - dir * 1.3 + Vector3.UP * 1.7
	cam_look = b + Vector3.UP * 0.35 - dir * 0.3
	var dmg := int(round(u.atk * float(sk.power)))
	if h_at(u.cell) > h_at(t.cell):
		dmg += 2  # high ground
	await _impact(u, t, dmg, heavy, Vector2i(roundi(dir.x), roundi(dir.z)), u.el_color)
	await _wait(0.6)
	# 4) ease back wide
	await _cam_wide(u, 0.65)


func _impact(u: Unit, t: Unit, dmg: int, heavy: bool, kdir: Vector2i, col: Color) -> void:
	t.hp = maxi(0, t.hp - dmg)
	_number(t, str(dmg), heavy)
	_sparks(t.node.position + Vector3.UP * 0.4, col, 12 if heavy else 6)
	if t.key == "hero":
		t.model.play("hurt")
	else:
		t.model.play("hurt")
	t.model.flash()
	_shake_cam(0.09 if heavy else 0.03)
	var stop: Array = [t.model]
	if u:
		stop.append(u.model)
	await _hitstop(stop, 0.1 if heavy else 0.05)
	if heavy and t.hp > 0 and kdir != Vector2i.ZERO:
		var n := t.cell + kdir
		if in_board(n) and not blocked(n) and h_at(n) <= h_at(t.cell):
			t.cell = n
			var tw := create_tween()
			tw.tween_property(t.node, "position", top_of(n), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_float_text(t, "Knockback", Color("f2c25e"))
	_refresh_bar()
	if t.hp <= 0:
		await _faint(t)


func _faint(t: Unit) -> void:
	t.alive = false
	await _wait(0.25)
	if t.key == "hero":
		t.model.play("hurt")
	else:
		t.model.play("faint")
	hud.toast("%s fainted!" % t.name)
	_refresh_bar()
	await _wait(0.9)
	var tw := create_tween()
	tw.tween_property(t.node, "scale", Vector3(1.1, 0.01, 1.1), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: t.node.visible = false)


func _projectile(from: Vector3, to: Vector3, col: Color) -> void:
	var balls: Array = []
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = T.sphere(0.09 - i * 0.02)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = col.lightened(0.2 * i)
		mi.material_override = m
		add_child(mi)
		balls.append(mi)
	var dur := 0.42
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		for i in balls.size():
			var kk := clampf(k - i * 0.08, 0.0, 1.0)
			balls[i].position = from.lerp(to, kk) + Vector3.UP * sin(kk * PI) * 1.0
		cam_look = cam_look.lerp(from.lerp(to, k), 0.08), 0.0, 1.16, dur)
	await tw.finished
	for bl in balls:
		bl.queue_free()


func _sparks(at: Vector3, col: Color, n: int) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col.lightened(0.35)
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = T.sphere(0.05)
		mi.material_override = m
		mi.position = at
		add_child(mi)
		var d := Vector3(randf_range(-1, 1), randf_range(0.2, 1.2), randf_range(-1, 1)).normalized() * randf_range(0.4, 0.8)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(mi, "position", at + d, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(mi, "scale", Vector3.ONE * 0.1, 0.35)
		tw.chain().tween_callback(mi.queue_free)


func _number(t: Unit, txt: String, big: bool) -> void:
	var l := Label3D.new()
	l.text = txt
	l.font = PP3DTacticsHud.SANS
	l.font_size = 96 if big else 72
	l.pixel_size = 0.004
	l.outline_size = 22
	l.outline_modulate = Color("4a3a52")
	l.modulate = Color("ffd76e") if big else Color("fffaf0")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 10
	l.outline_render_priority = 9
	var p := t.node.position + Vector3(0, _head_y(t) + 0.1, 0)
	l.position = p
	l.scale = Vector3.ONE * 0.2
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector3.ONE * (1.4 if big else 1.15), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector3.ONE, 0.1)
	tw.tween_property(l, "position", p + Vector3.UP * 0.35, 0.7)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.3)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.7).set_delay(0.3)
	tw.tween_callback(l.queue_free)


func _float_text(t: Unit, txt: String, col: Color) -> void:
	var l := Label3D.new()
	l.text = txt
	l.font = PP3DTacticsHud.SANS
	l.font_size = 48
	l.pixel_size = 0.004
	l.outline_size = 14
	l.outline_modulate = Color("4a3a52")
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 10
	l.outline_render_priority = 9
	var p := t.node.position + Vector3(0, _head_y(t) * 0.55, 0)
	l.position = p
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position", p + Vector3.UP * 0.3, 1.0)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.6)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.5).set_delay(0.6)
	tw.tween_callback(l.queue_free)


## Push the boulder: it rolls along the tiles, drops off ledges, flattens whoever is in the way.
func _push(u: Unit) -> void:
	var d := push_dir(u)
	if d == Vector2i.ZERO:
		return
	var dir3 := Vector3(d.x, 0, d.y)
	var side := dir3.cross(Vector3.UP)
	_face(u, dir3)
	hud.banner("Boulder Push", "FIELD", Color("b08a64"))
	await _cam_to(u.node.position - dir3 * 2.6 + side * 1.6 + Vector3.UP * 2.5,
		boulder.position + dir3 * 1.5, 0.5, Tween.TRANS_CUBIC)
	if u.key == "hero":
		u.model.play("attack3")
	else:
		u.model.play("attack")
	await _wait(0.25)
	# side-on tracking camera for the roll
	var cur := boulder_cell
	var spin := boulder.get_child(0) as Node3D
	var hit_any := false
	_cam_to(boulder.position + side * 4.2 + dir3 * 1.6 + Vector3.UP * 2.6, boulder.position + dir3 * 2.0, 0.5)
	while true:
		var nxt := cur + d
		if in_board(nxt) and (OBSTACLES.has(nxt) or h_at(nxt) > h_at(cur)):
			break
		var victim := unit_at(nxt) if in_board(nxt) else null
		if victim:
			hit_any = true
			# knocked down: shoved aside if there's room, damaged either way
			var aside := Vector2i.ZERO
			for sd in [Vector2i(d.y, d.x), Vector2i(-d.y, -d.x)]:
				var c2: Vector2i = nxt + sd
				if in_board(c2) and not blocked(c2) and absi(h_at(c2) - h_at(nxt)) <= 1:
					aside = sd
					break
			var tw0 := create_tween()
			tw0.tween_property(boulder, "position", top_of(cur).lerp(top_of(nxt), 0.45), 0.12)
			tw0.parallel().tween_property(spin, "rotation", spin.rotation + Vector3(d.y, 0, -d.x) * 1.2, 0.12)
			await tw0.finished
			cam_pos = victim.node.position + side * 3.0 - dir3 * 1.4 + Vector3.UP * 1.8
			cam_look = victim.node.position + Vector3.UP * 0.35
			if victim.key != "hero" and victim.hp > 22:
				pass
			await _impact(null, victim, 22, true, Vector2i.ZERO, Color("d9c7b0"))
			if victim.alive:
				_float_text(victim, "Knocked down!", Color("f2c25e"))
			if victim.alive and aside != Vector2i.ZERO:
				victim.cell = nxt + aside
				create_tween().tween_property(victim.node, "position", top_of(victim.cell), 0.2)
			if victim.alive and aside == Vector2i.ZERO:
				var tw1 := create_tween()
				tw1.tween_property(boulder, "position", top_of(cur), 0.15)
				await tw1.finished
				break
			await _wait(0.35)
			_cam_to(boulder.position + side * 4.2 + dir3 * 1.6 + Vector3.UP * 2.6, boulder.position + dir3 * 2.0, 0.35)
		var from := top_of(cur)
		var to: Vector3
		if in_board(nxt):
			to = top_of(nxt)
		else:
			to = from + dir3 * 1.3 + Vector3.DOWN * 1.6
		var tw := create_tween().set_parallel(true)
		var drop := to.y < from.y - 0.05
		var dur := 0.2 if not drop else 0.26
		if drop:
			tw.tween_property(boulder, "position:x", to.x, dur)
			tw.tween_property(boulder, "position:z", to.z, dur)
			tw.tween_property(boulder, "position:y", to.y, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		else:
			tw.tween_property(boulder, "position", to, dur)
		tw.tween_property(spin, "rotation", spin.rotation + Vector3(d.y, 0, -d.x) * 2.6, dur)
		tw.tween_method(func(_k: float) -> void:
			var bp := boulder.position
			bp.y = maxf(bp.y, 0.0)
			cam_look = cam_look.lerp(bp + dir3 * 0.6, 0.15)
			cam_pos = cam_pos.lerp(bp + side * 4.6 + dir3 * 0.2 + Vector3.UP * 2.8, 0.06), 0.0, 1.0, dur)
		await tw.finished
		if drop:
			_shake_cam(0.04)
			_sparks(boulder.position, Color("d9c7b0"), 5)
		if not in_board(nxt):
			boulder.visible = false
			boulder_cell = Vector2i(-99, -99)
			break
		cur = nxt
		boulder_cell = cur
	if boulder_cell != Vector2i(-99, -99):
		boulder_cell = cur
		boulder.position = top_of(cur)
	if not hit_any:
		hud.toast("The boulder rolls away")
	await _wait(0.5 if boulder.visible else 0.15)
	await _cam_wide(u, 0.7)


# ================================================================ enemy AI
## Mudlets: walk toward and hit the lowest-HP ally in reach; otherwise close distance on it.
func _enemy_turn(u: Unit) -> void:
	await _wait(0.35)
	var sk: Dictionary = u.skills[0]
	var came := reach(u)
	var best_t: Unit = null
	var best_c := u.cell
	for c in came:
		for t in targets_in(u, sk, c):
			if best_t == null or t.hp < best_t.hp or (t == best_t and _md(c, u.cell) < _md(best_c, u.cell)):
				best_t = t
				best_c = c
	if best_t == null:
		var allies := _alive(0)
		allies.sort_custom(func(p: Unit, q: Unit) -> bool: return p.hp < q.hp)
		if allies.is_empty():
			return
		var goal: Unit = allies[0]
		for c in came:
			if _md(c, goal.cell) < _md(best_c, goal.cell):
				best_c = c
	_show_tiles(came.keys(), C_BLUE)
	await _wait(0.45)
	_clear_tiles()
	if best_c != u.cell:
		await _do_move(u, came, best_c)
	if best_t:
		_show_tiles([best_t.cell], C_CORAL)
		await _wait(0.3)
		_clear_tiles()
		await _attack(u, best_t, sk)
	else:
		await _wait(0.3)


func _md(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


# ================================================================ player input
func _player_turn(u: Unit) -> void:
	_moved = false
	_open_menu()
	await _player_done


func _main_items() -> Array:
	return [["Move", not _moved], ["Action", true], ["Wait", true]]


func _action_items() -> Array:
	var out: Array = []
	for sk in _cur.skills:
		out.append([sk.name, true])
	out.append(["Push", push_dir(_cur) != Vector2i.ZERO])
	return out


func _open_menu() -> void:
	_state = "menu"
	_menu_items = _main_items()
	_menu_sel = 0 if not _moved else 1
	_clear_tiles()
	hud.set_unit(_cur)
	hud.show_menu(_cur.name, _menu_items, _menu_sel)


func _open_action() -> void:
	_state = "action"
	_menu_items = _action_items()
	_menu_sel = 0
	_clear_tiles()
	hud.show_menu("Action", _menu_items, _menu_sel)


func _unhandled_input(e: InputEvent) -> void:
	if demo or _state == "" or not (e is InputEventKey) or not e.pressed:
		return
	var k: int = (e as InputEventKey).keycode
	var mv := Vector2i.ZERO
	match k:
		KEY_UP, KEY_W:
			mv = Vector2i(0, -1)
		KEY_DOWN, KEY_S:
			mv = Vector2i(0, 1)
		KEY_LEFT, KEY_A:
			mv = Vector2i(-1, 0)
		KEY_RIGHT, KEY_D:
			mv = Vector2i(1, 0)
	var ok := k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE
	var back := k == KEY_ESCAPE or k == KEY_BACKSPACE
	match _state:
		"menu", "action":
			if mv.y != 0:
				_menu_sel = wrapi(_menu_sel + mv.y, 0, _menu_items.size())
				hud.show_menu(_cur.name if _state == "menu" else "Action", _menu_items, _menu_sel)
			elif back and _state == "action":
				_open_menu()
			elif ok and _menu_items[_menu_sel][1]:
				_menu_pick(_menu_items[_menu_sel][0])
		"move", "target":
			if mv != Vector2i.ZERO:
				var n := _cursor + mv
				if in_board(n):
					_set_cursor(n)
			elif back:
				if _state == "move":
					_open_menu()
				else:
					_open_action()
			elif ok and _cursor in _sel_cells:
				_confirm_cell(_cursor)


func _menu_pick(item: String) -> void:
	hud.show_menu("", [])
	if _state == "menu":
		match item:
			"Move":
				_state = "move"
				var came := reach(_cur)
				_show_tiles(came.keys(), C_BLUE)
				_set_cursor(_cur.cell)
			"Action":
				_open_action()
			"Wait":
				_end_player_turn()
		return
	if item == "Push":
		_state = ""
		await _push(_cur)
		_end_player_turn()
		return
	for sk in _cur.skills:
		if sk.name == item:
			_skill = sk
	_state = "target"
	_show_tiles(range_cells(_cur, _skill, _cur.cell), C_GREEN)
	var ts := targets_in(_cur, _skill, _cur.cell)
	for t in ts:
		(tile_mesh[t.cell].material_override as StandardMaterial3D).albedo_color = C_CORAL
	_set_cursor(ts[0].cell if not ts.is_empty() else _cur.cell)


func _confirm_cell(c: Vector2i) -> void:
	if _state == "move":
		if c == _cur.cell:
			_open_menu()
			return
		_state = ""
		_clear_tiles()
		await _do_move(_cur, reach(_cur), c)
		_moved = true
		_open_menu()
	elif _state == "target":
		var t := unit_at(c)
		if t == null or t.side == _cur.side:
			return
		_state = ""
		_clear_tiles()
		await _attack(_cur, t, _skill)
		_end_player_turn()


func _end_player_turn() -> void:
	_state = ""
	_clear_tiles()
	hud.show_menu("", [])
	_player_done.emit()


# ================================================================ demo autopilot
var _demo_hero_turns := 0
var _demo_frog_turns := 0


func _demo_menu(title: String, items: Array, pick: int) -> void:
	for i in pick + 1:
		hud.show_menu(title, items, i)
		await _wait(0.22)
	await _wait(0.2)
	hud.show_menu("", [])


func _demo_cursor_to(c: Vector2i) -> void:
	var cc := _cur.cell
	_set_cursor(cc)
	while cc != c:
		if cc.x != c.x:
			cc.x += signi(c.x - cc.x)
		else:
			cc.y += signi(c.y - cc.y)
		await _wait(0.11)
		_set_cursor(cc)
	await _wait(0.3)


## Allies: move next to (or in range of) the chosen foe, then use the chosen skill.
func _demo_turn(u: Unit) -> void:
	_moved = false
	await _wait(0.3)
	if u.key == "hero":
		_demo_hero_turns += 1
		if _demo_hero_turns >= 2 and await _demo_try_push(u):
			return
	if u.key == "froggle":
		_demo_frog_turns += 1
		if _demo_frog_turns >= 2:
			await _demo_menu(u.name, _main_items(), 2)  # holds the high ground, leaves the Mudlet to the boulder
			return
	var foes := _alive(1)
	if foes.is_empty():
		return
	foes.sort_custom(func(p: Unit, q: Unit) -> bool: return p.hp < q.hp or (p.hp == q.hp and _md(p.cell, u.cell) < _md(q.cell, u.cell)))
	var sk: Dictionary = u.skills[u.skills.size() - 1]
	if u.key == "foxkit":
		foes.sort_custom(func(p: Unit, q: Unit) -> bool: return p.name > q.name)  # Fox harries Mudlet B
	var came := reach(u)
	var best_c := Vector2i(-1, -1)
	var best_t: Unit = null
	var best_score := 999
	for t in foes:
		for c in came:
			if t in targets_in(u, sk, c):
				var score := _md(c, u.cell)
				if sk.tier == "heavy":
					var kb: Vector2i = t.cell + (t.cell - c)
					if not (in_board(kb) and not blocked(kb) and h_at(kb) <= h_at(t.cell)):
						score += 10
				if score < best_score:
					best_score = score
					best_c = c
					best_t = t
		if best_t:
			break
	var items := _main_items()
	if best_t == null:
		await _demo_menu(u.name, items, 2)
		return
	if best_c != u.cell:
		await _demo_menu(u.name, items, 0)
		_show_tiles(came.keys(), C_BLUE)
		await _demo_cursor_to(best_c)
		_clear_tiles()
		await _do_move(u, came, best_c)
		_moved = true
		items = _main_items()
	await _demo_menu(u.name, items, 1)
	var aitems := _action_items()
	await _demo_menu("Action", aitems, u.skills.find(sk))
	_show_tiles(range_cells(u, sk, u.cell), C_GREEN)
	for t in targets_in(u, sk, u.cell):
		(tile_mesh[t.cell].material_override as StandardMaterial3D).albedo_color = C_CORAL
	await _demo_cursor_to(best_t.cell)
	_clear_tiles()
	await _attack(u, best_t, sk)


## Hero's 2nd turn: find a tile next to the boulder whose roll lane crosses a Mudlet.
func _demo_try_push(u: Unit) -> bool:
	var came := reach(u)
	for d in DIRS:
		var stand := boulder_cell - d
		if not came.has(stand):
			continue
		# simulate lane
		var cur := boulder_cell
		var hits := false
		while true:
			var nxt := cur + d
			if not in_board(nxt) or OBSTACLES.has(nxt) or h_at(nxt) > h_at(cur):
				break
			var o := unit_at(nxt)
			if o and o.side == 1:
				hits = true
				break
			if o and o != u:
				break
			cur = nxt
		if not hits:
			continue
		var items := _main_items()
		if stand != u.cell:
			await _demo_menu(u.name, items, 0)
			_show_tiles(came.keys(), C_BLUE)
			await _demo_cursor_to(stand)
			_clear_tiles()
			await _do_move(u, came, stand)
			_moved = true
			items = _main_items()
		await _demo_menu(u.name, items, 1)
		var aitems := _action_items()
		await _demo_menu("Action", aitems, aitems.size() - 1)
		await _push(u)
		return true
	print("[demo] no push lane found for hero at ", u.cell, " boulder ", boulder_cell)
	return false


func _physics_process(_d: float) -> void:
	if demo and _over:
		_over_t += _d
		if _over_t > 2.6:
			get_tree().quit()
	elif demo:
		_demo_t += _d
		if _demo_t > 75.0:
			print("[demo] timeout")
			get_tree().quit()


var _over_t := 0.0
var _demo_t := 0.0
