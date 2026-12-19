class_name OrianFight
extends Node3D
## Orian, master of the Lantern Crown (tower 4, Hunto): the tower master fight for real-time action combat.
## Story (PR 12, data/story/hunto/towers.json): a crowned lantern-moth spirit whose wings are stained-glass panes;
## it dims the floor's lanterns one by one and strikes from the dark, and relighting lanterns mid-fight pins it in
## the light. Its crown burns brighter the more lanterns you relight. It drops Orian's Lillyflower Crown Box.
##
## How the fight works (numbers live in data/combat/action_bosses.json under "orian"):
##   - A ring of lanterns lights the floor. Every few seconds Orian dims the lit lantern nearest it (faster in phase 2).
##   - Out of every lantern's light Orian is veiled: it takes only a fifth of the damage, and it blinks behind you
##     to strike from the dark.
##   - Touch a dark lantern to relight it. If Orian is close when it flares, Orian is pinned in the light: it stops,
##     takes more damage, and any launcher lifts it for a juggle.
##   - Each relight makes the crown burn brighter: Orian takes a little more damage for the rest of the fight.
##   - At half health it snuffs every lantern at once. When every lantern is dark Orian starts an Eclipse. Relight one before it lands to break it (and pin Orian);
##     otherwise it hits hard unless you dodge it. Afterwards the crown rekindles two lanterns.
##   - A Divinity is light: casting one relights every lantern and pins Orian.

signal lanterns_changed(lit: int, total: int)
signal pinned_in_light()
signal eclipse_started()
signal eclipse_ended(broken: bool)

var action: HD2DAction
var orian: HD2DFoe
var def: Dictionary
var fx_root: Node
var lanterns: Array = []            ## [{root, lamp_mat, light, halo_mat, pos, lit}]
var relights := 0
var pins := 0
var dims := 0
var eclipses := 0
var eclipses_broken := 0
var eclipse_left := -1.0            ## seconds until the Eclipse lands, -1 when none
var _dim_t := 0.0
var _blinked := false
var _wings: MeshInstance3D
var _wing_mat: StandardMaterial3D
var _crown: MeshInstance3D
var _crown_mat: StandardMaterial3D
var _crown_light: OmniLight3D
var _veil := 0.0                    ## 0 in the light, 1 veiled (for the look)

const LIT := Color(1.0, 0.82, 0.48)
const DARK := Color(0.55, 0.4, 0.95)


func setup(p_action: HD2DAction, p_orian: HD2DFoe, p_def: Dictionary, center: Vector3, p_fx_root: Node) -> void:
	action = p_action
	orian = p_orian
	def = p_def
	fx_root = p_fx_root
	_place_lanterns(center)
	_dress_orian()
	action.divinity_cast.connect(_on_divinity)
	orian.phase_changed.connect(_on_enrage)
	orian.beaten.connect(func(_f): _crown_light.light_energy = 3.0)


# --- lanterns ------------------------------------------------------------------------------------------------------

func _place_lanterns(center: Vector3) -> void:
	var n := int(def.get("lanterns", 6))
	var r := float(def.get("lantern_ring", 6.0))
	for i in n:
		var a := TAU * float(i) / float(n) + 0.3
		var p := center + Vector3(cos(a), 0, sin(a)) * r
		var tries := 0
		while not HD2DFoe.land_ok(orian.world, p) and tries < 8:
			var da := 0.12 * float((tries >> 1) + 1) * (1.0 if tries % 2 == 0 else -1.0)  # slide along the ring first
			p = center + Vector3(cos(a + da), 0, sin(a + da)) * (r - (0.6 if tries >= 6 else 0.0))
			tries += 1
		p.y = orian._ground_at(Vector3(p.x, center.y + 1.0, p.z))
		lanterns.append(_make_lantern(p))
	lanterns_changed.emit(lit_count(), lanterns.size())


func _make_lantern(p: Vector3) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	root.global_position = p
	var post := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(0.14, 1.5, 0.14)
	post.mesh = pb
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.22, 0.16, 0.13)
	post.material_override = wood
	post.position.y = 0.75
	root.add_child(post)
	var lamp := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.42, 0.5, 0.42)
	lamp.mesh = lb
	var lm := StandardMaterial3D.new()
	lm.albedo_color = LIT
	lm.emission_enabled = true
	lm.emission = LIT
	lm.emission_energy_multiplier = 2.6
	lamp.material_override = lm
	lamp.position.y = 1.7
	root.add_child(lamp)
	var cap := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.56, 0.1, 0.56)
	cap.mesh = cb
	cap.material_override = wood
	cap.position.y = 2.0
	root.add_child(cap)
	var halo := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(1.9, 1.9)
	halo.mesh = hq
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = _glow_tex()
	hm.albedo_color = Color(LIT.r, LIT.g, LIT.b, 0.75)
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position.y = 1.7
	root.add_child(halo)
	var light := OmniLight3D.new()
	light.light_color = LIT
	light.light_energy = 2.4
	light.omni_range = float(def.get("light_radius", 3.6)) + 1.2
	light.position.y = 1.8
	root.add_child(light)
	return {"root": root, "lamp_mat": lm, "light": light, "halo_mat": hm, "pos": p, "lit": true}


## Where to put the fight: the spot near `near` where the whole ring of lanterns stands on land (none in water).
static func find_center(world: HD2DWorld, near: Vector3, r: float) -> Vector3:
	var best := near
	var best_score := -1
	for gx in range(-8, 9, 2):
		for gz in range(-8, 9, 2):
			var c := near + Vector3(gx, 0, gz)
			var score := 0
			for k in 16:
				var a := TAU * k / 16.0
				for rr: float in [r, r * 0.5, 0.0]:
					if HD2DFoe.land_ok(world, c + Vector3(cos(a), 0, sin(a)) * rr):
						score += 1
			score = score * 100 - int(Vector2(gx, gz).length() * 4.0)
			if score > best_score:
				best_score = score
				best = c
	return best


func lit_count() -> int:
	var n := 0
	for l: Dictionary in lanterns:
		if l["lit"]:
			n += 1
	return n


func in_light(p: Vector3) -> bool:
	var r := float(def.get("light_radius", 3.6))
	for l: Dictionary in lanterns:
		if l["lit"] and _flat((l["pos"] as Vector3) - p).length() <= r:
			return true
	return false


func dim(l: Dictionary) -> void:
	if not l["lit"]:
		return
	l["lit"] = false
	dims += 1
	var to := (l["pos"] as Vector3) + Vector3(0, 1.7, 0)
	var from := orian.global_position + Vector3(0, orian.hover + 1.0, 0)
	var d := to - from
	action._beam(from, d.normalized(), d.length(), DARK, 0.45)
	_light_tween(l, 0.0, DARK)
	HD2DFx.puff(fx_root, to, Color(DARK.r, DARK.g, DARK.b, 0.9), 16, 0.12)
	lanterns_changed.emit(lit_count(), lanterns.size())
	if lit_count() == 0 and eclipse_left < 0.0:
		_start_eclipse()


## Relights a lantern. Pins Orian if it is close when the lantern flares (or always, while an Eclipse is coming).
func relight(l: Dictionary, by_hero := true) -> void:
	if l["lit"]:
		return
	l["lit"] = true
	if by_hero:
		relights += 1
	_light_tween(l, 1.0, LIT)
	var at := (l["pos"] as Vector3) + Vector3(0, 1.7, 0)
	HD2DFx.puff(fx_root, at, Color(1, 0.9, 0.6, 0.95), 26, 0.14)
	action._ring_wave(l["pos"], 1.8, LIT)
	lanterns_changed.emit(lit_count(), lanterns.size())
	if not by_hero or orian.state == &"gone":
		return
	var near := _flat(orian.global_position - (l["pos"] as Vector3)).length() <= float(def.get("pin_radius", 4.2))
	if eclipse_left >= 0.0:
		_end_eclipse(true)
		_pin()
	elif near:
		_pin()


func _light_tween(l: Dictionary, k: float, c: Color) -> void:
	var lm: StandardMaterial3D = l["lamp_mat"]
	var hm: StandardMaterial3D = l["halo_mat"]
	var light: OmniLight3D = l["light"]
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 2.4 * k, 0.35)
	tw.parallel().tween_property(lm, "emission_energy_multiplier", 0.15 + 2.45 * k, 0.35)
	tw.parallel().tween_property(hm, "albedo_color:a", 0.05 + 0.7 * k, 0.35)
	lm.albedo_color = c if k > 0.5 else Color(0.18, 0.14, 0.3)
	lm.emission = c
	hm.albedo_color = Color(c.r, c.g, c.b, hm.albedo_color.a)


func _pin() -> void:
	pins += 1
	orian.pin(float(def.get("pin_time", 4.0)))
	HD2DFx.text(fx_root, orian.global_position + Vector3(0, 3.8, 0), "Pinned in the light!", Color(1, 0.95, 0.6), 1.5, 0.6, 1.4)
	action.impact_out(0.9)
	pinned_in_light.emit()


# --- the Eclipse ---------------------------------------------------------------------------------------------------

func _start_eclipse() -> void:
	eclipses += 1
	eclipse_left = float(def.get("eclipse_time", 3.6))
	HD2DFx.text(fx_root, orian.global_position + Vector3(0, 4.0, 0), "Eclipse", Color(0.75, 0.6, 1.0), 1.6, 0.4, 1.6)
	eclipse_started.emit()


func _end_eclipse(broken: bool) -> void:
	eclipse_left = -1.0
	if broken:
		eclipses_broken += 1
		HD2DFx.text(fx_root, action.hero.global_position + Vector3(0, 2.4, 0), "Eclipse broken", Color(1, 0.95, 0.7), 1.3)
	else:
		var h := action.hero
		action._ring_wave(h.global_position, 9.0, DARK)
		action.hero_hurt(orian, float(def.get("eclipse_damage", 28)))
		# the crown rekindles two lanterns so the fight goes on
		var dark_ones := lanterns.filter(func(l: Dictionary) -> bool: return not l["lit"])
		dark_ones.shuffle()
		for l: Dictionary in dark_ones.slice(0, 2):
			relight(l, false)
	eclipse_ended.emit(broken)


## At half health Orian snuffs every lantern on the floor at once and calls the Eclipse.
func _on_enrage(_f: HD2DFoe, _phase: int) -> void:
	HD2DFx.text(fx_root, orian.global_position + Vector3(0, 4.4, 0), "Orian snuffs the lanterns", Color(0.8, 0.65, 1.0), 1.4, 0.5, 1.8)
	for l: Dictionary in lanterns:
		if l["lit"]:
			dim(l)
			await get_tree().create_timer(0.12, false).timeout
			if not is_instance_valid(orian) or orian.state == &"gone":
				return


func _on_divinity(_res: Dictionary) -> void:
	if orian.state == &"gone":
		return
	for l: Dictionary in lanterns:
		relight(l, false)
	if eclipse_left >= 0.0:
		_end_eclipse(true)
	_pin()


# --- each frame ----------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if orian == null or orian.state == &"gone":
		return
	var h := action.hero
	# relight a dark lantern by touching it
	for l: Dictionary in lanterns:
		if not l["lit"] and _flat(h.global_position - (l["pos"] as Vector3)).length() <= float(def.get("touch", 1.3)):
			relight(l)
	var pinned := orian.pinned_t > 0.0
	var veiled := not pinned and not in_light(orian.global_position)
	orian.dark = veiled
	var crown := 1.0 + float(def.get("crown_per_relight", 0.06)) * minf(relights, 8)
	if pinned:
		orian.dmg_scale = float(def.get("pin_damage", 1.6)) * crown
	elif veiled:
		orian.dmg_scale = float(def.get("veil_damage", 0.2))
	else:
		orian.dmg_scale = crown
	# strike from the dark: a veiled wind-up blinks behind you first
	if orian.state == &"windup" and orian.attack == "dark_strike":
		if not _blinked:
			_blinked = true
			_blink_behind(h)
	else:
		_blinked = false
	# dim a lantern every few seconds (faster when enraged); not while pinned or during an Eclipse
	if not pinned and eclipse_left < 0.0 and orian.state != &"enter":
		_dim_t += delta
		var every: Array = def.get("dim_every", [6.0, 4.0])
		if _dim_t >= float(every[mini(orian.phase - 1, every.size() - 1)]):
			_dim_t = 0.0
			var pick: Dictionary = {}
			var best := INF
			for l: Dictionary in lanterns:
				var d := _flat((l["pos"] as Vector3) - orian.global_position).length()
				if l["lit"] and d < best:
					best = d
					pick = l
			if not pick.is_empty():
				dim(pick)
	if eclipse_left >= 0.0:
		eclipse_left -= delta
		if eclipse_left <= 0.0:
			_end_eclipse(false)
	_look(delta, veiled, pinned, crown)


func _blink_behind(h: Node3D) -> void:
	var back := Vector3(0, 0, 1)
	var dirs := {"e": Vector3(1, 0, 0), "w": Vector3(-1, 0, 0), "n": Vector3(0, 0, -1), "s": Vector3(0, 0, 1),
		"ne": Vector3(1, 0, -1), "nw": Vector3(-1, 0, -1), "se": Vector3(1, 0, 1), "sw": Vector3(-1, 0, 1)}
	var hf: Variant = h.get("facing")
	if hf != null and dirs.has(String(hf)):
		back = -(dirs[String(hf)] as Vector3).normalized()
	var to := h.global_position + back * 2.0
	if not HD2DFoe.land_ok(orian.world, to):
		return
	HD2DFx.puff(fx_root, orian.global_position + Vector3(0, orian.hover + 0.6, 0), Color(DARK.r, DARK.g, DARK.b, 0.8), 18, 0.14)
	orian.global_position = Vector3(to.x, orian._ground_at(to + Vector3(0, 1, 0)), to.z)
	HD2DFx.puff(fx_root, orian.global_position + Vector3(0, orian.hover + 0.6, 0), Color(DARK.r, DARK.g, DARK.b, 0.8), 18, 0.14)


# --- the look: stained-glass wings and a crown that burns brighter --------------------------------------------------

func _dress_orian() -> void:
	var size := float(def.get("size", 3.0))
	_wings = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4.2, 2.6) * (size / 3.0)
	_wings.mesh = q
	_wing_mat = StandardMaterial3D.new()
	_wing_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wing_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wing_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_wing_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_wing_mat.albedo_texture = _wing_tex()
	_wing_mat.render_priority = -1
	_wings.material_override = _wing_mat
	_wings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orian.add_child(_wings)
	_crown = MeshInstance3D.new()
	var cq := QuadMesh.new()
	cq.size = Vector2(0.9, 0.55) * (size / 3.0)
	_crown.mesh = cq
	_crown_mat = StandardMaterial3D.new()
	_crown_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_crown_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_crown_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_crown_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_crown_mat.albedo_texture = _crown_tex()
	_crown_mat.render_priority = 2
	_crown.material_override = _crown_mat
	_crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orian.add_child(_crown)
	_crown_light = OmniLight3D.new()
	_crown_light.light_color = Color(1.0, 0.85, 0.5)
	_crown_light.light_energy = 0.8
	_crown_light.omni_range = 3.5
	orian.add_child(_crown_light)


func _look(delta: float, veiled: bool, pinned: bool, crown: float) -> void:
	_veil = move_toward(_veil, 1.0 if veiled else 0.0, delta * 3.0)
	var size := float(def.get("size", 3.0))
	var top := orian.sprite.position.y
	var flap := 0.75 + 0.25 * absf(sin(orian._t * (5.0 if not pinned else 14.0)))
	_wings.position = Vector3(0, top + 1.05 * size / 3.0, -0.05)
	_wings.scale = Vector3(flap, 1, 1)
	_wing_mat.albedo_color = Color(1, 1, 1, 0.95).lerp(Color(0.45, 0.35, 0.8, 0.35), _veil)
	_crown.position = Vector3(0, top + 2.05 * size / 3.0, 0.05)
	_crown_light.position = _crown.position
	var glow := 0.6 + 0.25 * minf(relights, 8)  # the crown burns brighter with every lantern you relight
	if pinned:
		glow += 1.4
	_crown_light.light_energy = lerpf(glow, 0.15, _veil)
	_crown_mat.albedo_color = Color(1, 1, 1, 1).lerp(Color(0.6, 0.5, 0.9, 0.6), _veil)
	orian.sprite.set_tint(Color(String(def.get("tint", "#fff1c2"))).lerp(Color(0.35, 0.28, 0.6), _veil * 0.8))


static func _glow_tex() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)


## Stained-glass moth wings, drawn as pixels: two wing lobes split into panes with dark leading between them.
static func _wing_tex() -> ImageTexture:
	var w := 84
	var h := 52
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4141
	var seeds: Array = []
	var cols := [Color(1.0, 0.78, 0.35), Color(0.35, 0.82, 0.86), Color(0.95, 0.45, 0.55), Color(0.6, 0.45, 0.95),
		Color(0.55, 0.9, 0.5), Color(1.0, 0.6, 0.3)]
	for i in 26:
		seeds.append([Vector2(rng.randf() * w, rng.randf() * h), cols[i % cols.size()]])
	for y in h:
		for x in w:
			var c := Vector2(x + 0.5, y + 0.5)
			var mx := absf(c.x - w * 0.5)
			# upper wing (big) and lower wing (small), mirrored, leaving the body gap in the middle
			var up := Vector2((mx - 22.0) / 20.0, (c.y - 18.0) / 15.0).length() <= 1.0
			var lo := Vector2((mx - 15.0) / 12.0, (c.y - 38.0) / 11.0).length() <= 1.0
			if not (up or lo) or mx < 3.0:
				continue
			var mirror := Vector2(w * 0.5 + mx, c.y)
			var best := INF
			var second := INF
			var col: Color = cols[0]
			for s: Array in seeds:
				var d := mirror.distance_to(s[0] as Vector2)
				if d < best:
					second = best
					best = d
					col = s[1]
				elif d < second:
					second = d
			var edge := (second - best) < 1.3
			var rim := (up and Vector2((mx - 22.0) / 20.0, (c.y - 18.0) / 15.0).length() > 0.9) \
				or (lo and not up and Vector2((mx - 15.0) / 12.0, (c.y - 38.0) / 11.0).length() > 0.86)
			if edge or rim:
				img.set_pixel(x, y, Color(0.08, 0.06, 0.12, 1.0))
			else:
				var shade := 0.82 + 0.18 * (1.0 - c.y / h)
				img.set_pixel(x, y, Color(col.r * shade, col.g * shade, col.b * shade, 0.88))
	return ImageTexture.create_from_image(img)


static func _crown_tex() -> ImageTexture:
	var w := 18
	var h := 11
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var gold := Color(1.0, 0.82, 0.3)
	var lite := Color(1.0, 0.97, 0.75)
	var dark := Color(0.55, 0.35, 0.12)
	for x in w:
		for y in range(6, 10):
			img.set_pixel(x, y, gold if y < 9 else dark)
	for px: int in [1, 5, 9, 13, 16]:
		for y in range(1 if px == 9 else 3, 6):
			img.set_pixel(px, y, gold)
			if px + 1 < w:
				img.set_pixel(px + 1, y, gold)
		img.set_pixel(px, 1 if px == 9 else 3, lite)
	for gx: int in [4, 9, 14]:
		img.set_pixel(gx, 7, Color(0.4, 0.85, 0.95))
	return ImageTexture.create_from_image(img)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
