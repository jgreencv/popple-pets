class_name TBActor
extends Node3D
## Turn-based HD-2D: one unit on the board. A pixel sprite turned to the camera, a team ring under its feet, a
## small HP bar, and the moves the battle asks for (walk with hops on steps, lunge, recoil, knockback, fall, faint).

const PS := 1.0 / 16.0
const C_ALLY := Color(0.45, 0.75, 1.0, 0.75)
const C_FOE := Color(1.0, 0.45, 0.4, 0.75)

var unit: CombatUnit
var view: TBBoardView
var cell := Vector2i.ZERO
var facing := Vector2i(0, 1)     ## grid direction
var sprite: PixelSprite3D
var turner: Node3D               ## turns to the camera's yaw
var ring: MeshInstance3D
var bar_bg: MeshInstance3D
var bar_fg: MeshInstance3D
var bond_bg: MeshInstance3D
var bond_fg: MeshInstance3D
var bond := 0.0
var move_anim := "walk"
var attack_anim := "slash1"
var cam_yaw := 0.0
var height := 1.9
var busy := false
var k := 1.0                     ## the board's scale (TBBoardView.k): rings, bars and hops keep their size against it
var body := 1.0                  ## the unit's own scale: its bars follow the body, not the tile


func setup(u: CombatUnit, v: TBBoardView, lean: float) -> void:
	unit = u
	view = v
	k = v.k
	body = k * HD2DSprites.size
	name = "Unit_%s" % u.id
	turner = Node3D.new()
	add_child(turner)
	sprite = PixelSprite3D.from_sheet(u.sheet, HD2DSprites.texel(u.sheet) * HD2DSprites.old_scale(u.sheet), lean)
	sprite.set_tint(u.tint)
	sprite.mat.set_shader_parameter(&"self_light", 0.08)
	turner.add_child(sprite)
	var anims: Dictionary = sprite.sheet.get("anims", {})
	var bases := {}
	for k in anims:
		bases[String(k).rsplit("_", true, 1)[0]] = true
	if u.kind == "popple":
		for b in ["hop", "trot", "crawl", "lope", "swim", "walk"]:
			if bases.has(b):
				move_anim = b
				break
		attack_anim = "attack"
		height = 1.2
	if HD2DSprites.on:
		height = sprite.tall() + 0.1 if HD2DSprites.in_set(sprite) else height * body
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.24 * k
	tm.outer_radius = 0.32 * k
	tm.rings = 24
	ring.mesh = tm
	ring.scale = Vector3(1, 0.05, 1)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = C_ALLY if u.side == 0 else C_FOE
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.04
	add_child(ring)
	bar_bg = _bar(Color(0.1, 0.07, 0.12, 0.85), Vector2(0.62, 0.09))
	bar_fg = _bar(Color(0.45, 0.9, 0.6) if u.side == 0 else Color(1.0, 0.5, 0.42), Vector2(0.58, 0.05))
	bar_fg.position.z = 0.001
	if u.kind == "popple":
		# the Popple's bond gauge, gold, under its HP: full lets it chain from anywhere
		bond_bg = _bar(Color(0.1, 0.07, 0.12, 0.85), Vector2(0.62, 0.07))
		bond_fg = _bar(Color(1.0, 0.82, 0.38), Vector2(0.58, 0.035))
		bond_fg.material_override.render_priority = 7
		bond_bg.material_override.render_priority = 6
	idle()
	update_bar()


func _bar(c: Color, sz: Vector2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = sz * body
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = c
	m.no_depth_test = true
	m.render_priority = 6 if sz.y < 0.08 else 5
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = Vector3(0, height + 0.25 * body, 0)
	return mi


## The bond gauge, 0..1 (Popples only).
func set_bond(f: float) -> void:
	bond = clampf(f, 0.0, 1.0)
	update_bar()


func update_bar() -> void:
	var f := clampf(float(unit.hp) / float(unit.max_hp()), 0.0, 1.0)
	bar_fg.scale.x = maxf(0.001, f)
	# keep the bar's left edge fixed (billboarded quads scale about their centre; shift in camera space)
	var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	bar_fg.position = Vector3(0, height + 0.25 * body, 0) - right * 0.29 * body * (1.0 - f)
	bar_fg.visible = unit.alive()
	bar_bg.visible = unit.alive()
	if bond_fg != null:
		bond_bg.position = Vector3(0, height + 0.17 * body, 0)
		bond_fg.scale.x = maxf(0.001, bond)
		bond_fg.position = Vector3(0, height + 0.17 * body, 0) - right * 0.29 * body * (1.0 - bond)
		bond_fg.visible = unit.alive() and bond > 0.0
		bond_bg.visible = unit.alive()


func place(c: Vector2i) -> void:
	cell = c
	position = view.cell_pos(c)


## The sheet direction for a grid facing, as seen from the camera's yaw.
func dir_name(g: Vector2i) -> String:
	var world := Vector2(g.x, g.y).rotated(-cam_yaw)  # into camera space (x right, y toward the camera)
	var a := rad_to_deg(atan2(world.x, world.y))
	var names := ["s", "se", "e", "ne", "n", "nw", "w", "sw"]
	return names[int(round(fposmod(a, 360.0) / 45.0)) % 8]


func face_dir(g: Vector2i) -> void:
	if g != Vector2i.ZERO:
		facing = g


## The getting-hit frames, when the sheet has them (the older sheets only flash).
func _hurt() -> void:
	if sprite.has_anim("hurt"):
		sprite.play("hurt", dir_name(facing), true)


## The winning side cheers, when the sheet has the pose.
func cheer() -> void:
	if unit.alive() and sprite.has_anim("victory"):
		busy = true
		sprite.play("victory", dir_name(facing), true)


func idle() -> void:
	sprite.play("idle", dir_name(facing))


func set_yaw(yaw: float, lean: float) -> void:
	cam_yaw = yaw
	turner.rotation.y = yaw
	sprite.rotation.x = -lean
	if not busy:
		idle()
	else:
		var base := sprite.anim.rsplit("_", true, 1)[0]
		sprite.play(base, dir_name(facing))
	update_bar()


## Walk a path cell by cell, hopping on height changes. Awaitable.
func walk(steps: Array, speed := 5.5) -> void:
	busy = true
	for c: Vector2i in steps:
		face_dir(TBRules.facing_from(cell, c))
		sprite.play(move_anim, dir_name(facing))
		var a := position
		var b := view.cell_pos(c)
		var dt := 1.0 / speed
		var hop := absf(b.y - a.y) > 0.05
		var tw := create_tween()
		if hop:
			dt *= 1.3
			var mid := (a + b) * 0.5 + Vector3(0, maxf(a.y, b.y) - (a.y + b.y) * 0.5 + 0.45 * k, 0)
			if unit.kind == "master" and b.y > a.y:
				sprite.play("jump", dir_name(facing), true)
			tw.tween_property(self, "position", mid, dt * 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(self, "position", b, dt * 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		else:
			tw.tween_property(self, "position", b, dt)
		await tw.finished
		cell = c
	busy = false
	idle()


## Leap onto a cell in one arc (Leap / Pounce). Awaitable.
func leap_to(c: Vector2i, rise := 1.4, t := 0.42) -> void:
	busy = true
	face_dir(TBRules.facing_from(cell, c))
	sprite.play("rising" if unit.kind == "master" else move_anim, dir_name(facing), true)
	var a := position
	var b := view.cell_pos(c)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		position = a.lerp(b, f) + Vector3(0, sin(f * PI) * rise * k, 0), 0.0, 1.0, t)
	await tw.finished
	cell = c
	busy = false


func lunge_at(target: Vector3, dist := 0.32, t := 0.16) -> void:
	busy = true
	sprite.play(attack_anim, dir_name(facing), true)
	var home := position
	var to := (Vector3(target.x, home.y, target.z) - home)
	if to.length() > 0.01:
		to = to.normalized() * dist * k
	var tw := create_tween()
	tw.tween_property(self, "position", home + to, t).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_interval(0.08)
	tw.tween_property(self, "position", home, t * 1.2).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	busy = false
	idle()


func cast_pose() -> void:
	sprite.play("rising" if unit.kind == "master" else attack_anim, dir_name(facing), true)


func recoil(from: Vector3) -> void:
	var away := position - Vector3(from.x, position.y, from.z)
	away = away.normalized() * 0.18 * k if away.length() > 0.01 else Vector3.ZERO
	sprite.set_tint(Color(1.6, 0.7, 0.7) * unit.tint)
	var home := position
	var tw := create_tween()
	tw.tween_property(self, "position", home + away, 0.06)
	tw.tween_property(self, "position", home, 0.14)
	if not busy:
		_hurt()
	tw.tween_callback(func(): sprite.set_tint(unit.tint))
	tw.tween_interval(0.12)
	tw.tween_callback(func():
		if not busy and unit.alive():
			idle())
	update_bar()


## Knocked back along a path, dropping to the last cell's height. Awaitable.
func knocked(steps: Array, fell: int) -> void:
	busy = true
	_hurt()
	for c: Vector2i in steps:
		var b := view.cell_pos(c)
		var tw := create_tween()
		if b.y < position.y - 0.05:
			var a := position
			tw.tween_method(func(f: float) -> void:
				position = Vector3(lerpf(a.x, b.x, f), lerpf(a.y, b.y, f * f) + sin(f * PI) * 0.25 * k, lerpf(a.z, b.z, f)), 0.0, 1.0, 0.22 + 0.05 * fell)
		else:
			tw.tween_property(self, "position", b, 0.09)
		await tw.finished
		cell = c
	if fell > 0:
		HD2DFx.puff(get_parent(), global_position + Vector3(0, 0.1, 0), Color(0.85, 0.8, 0.7, 0.9), 16, 0.1)
	busy = false
	idle()


## Lifted into the air and dropped (Rising Arc). Awaitable.
func launched(rise := 1.6) -> void:
	busy = true
	_hurt()
	var home := position
	var tw := create_tween()
	tw.tween_property(self, "position", home + Vector3(0, rise * k, 0), 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_interval(0.12)
	tw.tween_property(self, "position", home, 0.18).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	await tw.finished
	HD2DFx.puff(get_parent(), global_position + Vector3(0, 0.1, 0), Color(0.85, 0.8, 0.7, 0.9), 14, 0.1)
	busy = false
	idle()


func faint() -> void:
	busy = true
	_hurt()
	ring.visible = false
	update_bar()
	var tw := create_tween()
	tw.tween_method(func(a: float) -> void:
		sprite.set_tint(Color(unit.tint.r, unit.tint.g, unit.tint.b, a)), 1.0, 0.0, 0.5)
	tw.tween_callback(func(): visible = false)
	HD2DFx.puff(get_parent(), global_position + Vector3(0, 0.5, 0), Color(1, 1, 1, 0.9), 22, 0.12)
