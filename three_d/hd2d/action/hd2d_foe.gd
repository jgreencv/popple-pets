class_name HD2DFoe
extends Node3D
## A foe in real-time action combat, backed by a shared-core CombatUnit (scripts/core/combat).
## It stalks a ring around the hero, takes an attack token from the fight director, winds up (a red ring on
## the ground shows where and when), lunges, recovers. Hits knock it back; launchers throw it into the air,
## where it floats on each aerial hit (a juggle) and falls with a real shadow under it, so fights use height.

signal beaten(foe: HD2DFoe)
signal phase_changed(foe: HD2DFoe, phase: int)

const PS := 1.0 / 16.0
const GRAVITY := 24.0            ## was 20 (Dec 24, Jerome: foes stayed up too long): a launch lands sooner
## Air time limits (PP-S118, proposals to feel out): every hold in one flight lifts less than the one before, a
## launcher in the air only counts as a hold, and past MAX_AIR nothing holds it up and it falls faster.
const HOLD_DECAY := 0.72          ## each air hit in one flight lifts this share of the one before
const HOLDS := 5                  ## air hits that can lift it in one flight
const MAX_AIR := 2.4              ## seconds; a boss gets BOSS_AIR and half the lift
const BOSS_AIR := 1.6
const LATE_FALL := 1.6            ## gravity past the limit
const RING := 2.6

var unit: CombatUnit
var airborne := false
var sprite: PixelSprite3D
var move_anim := "trot"
var facing := "s"
var tall := 0.94                   ## the drawn height (numbers, bar)
var girth := 0.0                   ## extra half width over the 15 px Popples the fight was tuned for
var state: StringName = &"enter"   ## enter, stalk, windup, lunge, recover, hurt, air, down, pinned, gone
var director: Node                 ## HD2DAction: tokens, hero, hero_hurt()
var world: HD2DWorld               ## for where it may stand (no water)
var speed := 2.6
var vy := 0.0
var ground_y := 0.0
var has_token := false
var lunge_dir := Vector3.ZERO
var hits_taken := 0
var juggles := 0                   ## hits taken while airborne (tests, film)
var air_t := 0.0                   ## seconds in this flight
var holds := 0                     ## air hits that lifted it in this flight
var max_air := 0.0                 ## highest it was thrown (tests, film)
var ring := RING                   ## how close it stalks
var boss := {}                     ## data/combat/action_bosses.json entry, when a tower boss or master
var poise := 0.0                   ## a boss soaks this much before it staggers
var staggers := 0
var phase := 1
var attack := "swipe"
var slams_dodged := 0              ## shockwaves the hero jumped or rolled through (tests, film)
var dmg_scale := 1.0               ## damage it takes is scaled by this (Orian in the dark takes very little)
var dark := false                  ## a tower master in the dark picks its dark attacks (Orian: strike from the dark)
var hover := 0.0                   ## the sprite floats this high (Orian is a moth)
var pinned_t := 0.0                ## pinned in the light: it cannot move or attack, and launchers lift it
var pins := 0
var _atk_i := 0
var _t := 0.0
var _orbit := 1.0
var _cool := 0.0
var _bar: Node3D
var _bar_fill: MeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


func setup(p_unit: CombatUnit, sheet: String, lean: float, p_director: Node, size := 1.0) -> void:
	unit = p_unit
	unit.extra["node"] = self
	director = p_director
	_rng.seed = hash(unit.id)
	_orbit = 1.0 if _rng.randf() < 0.5 else -1.0
	sprite = PixelSprite3D.from_sheet(sheet, HD2DSprites.texel(sheet) * size, lean)
	sprite.set_rim(0.5)
	add_child(sprite)
	tall = sprite.tall() if sprite.tall() > 0.0 else tall
	girth = sprite.girth()
	var anims: Dictionary = sprite.sheet.get("anims", {})
	for m in ["trot", "hop", "lope", "crawl", "swim", "walk"]:
		if anims.has(m + "_s") or anims.has(m + "_e"):
			move_anim = m
			break
	sprite.play("idle", "s")
	_make_bar()
	_make_ring()


## Turns this foe into a tower boss: bigger, tougher, poise before it can be launched, three attacks, a phase 2.
func make_boss(def: Dictionary) -> void:
	boss = def
	unit.name = String(def.get("name", "Boss"))
	unit.base.hp = int(unit.base.hp * float(def.get("hp_mult", 8.0)))
	unit.hp = unit.max_hp()
	speed = float(def.get("speed", 2.2))
	hover = float(def.get("hover", 0.0))
	ring = float(def.get("ring", 3.4))
	if def.has("tint"):
		sprite.set_tint(Color(String(def["tint"])))
	_bar.position.y = tall + 0.36 + hover
	_bar.scale = Vector3(1.8, 1.8, 1.8)


func _make_bar() -> void:
	_bar = Node3D.new()
	add_child(_bar)
	_bar.position = Vector3(0, tall + 0.36, 0)
	for i in 2:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.9, 0.09) if i == 0 else Vector2(0.84, 0.05)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.no_depth_test = true
		m.render_priority = 9 + i
		m.albedo_color = Color(0.1, 0.06, 0.12) if i == 0 else Color(1.0, 0.5, 0.35)
		q.material = m
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bar.add_child(mi)
		if i == 1:
			_bar_fill = mi


func _make_ring() -> void:
	_ring = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.42
	t.outer_radius = 0.55
	t.rings = 24
	t.ring_segments = 4
	_ring.mesh = t
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(1, 0.3, 0.25, 0.0)
	_ring_mat.no_depth_test = true
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.scale = Vector3(1, 0.05, 1)
	add_child(_ring)


func hero() -> Node3D:
	return director.get("hero") as Node3D


func _physics_process(delta: float) -> void:
	if state == &"gone":
		return
	_t += delta
	_cool = maxf(0.0, _cool - delta)
	pinned_t = maxf(0.0, pinned_t - delta)
	ground_y = _ground_at(global_position)
	var h := hero()
	match state:
		&"enter":
			sprite.position.y = absf(sin(_t * 8.0)) * 0.3 * maxf(0.0, 1.0 - _t)
			if _t > 0.8:
				sprite.position.y = 0.0
				_go(&"stalk")
		&"stalk":
			_stalk(h, delta)
		&"windup":
			_face(h.global_position)
			sprite.play("idle", facing)
			var wind := {"swipe": 0.55, "slam": 0.95, "charge": 0.75}.get(attack, 0.55) as float
			if phase > 1:
				wind *= 0.8
			var k := clampf(_t / wind, 0.0, 1.0)
			_ring_mat.albedo_color.a = 0.25 + 0.6 * k
			var rr := (0.6 + k * 0.9) if attack != "slam" else (float(boss.get("slam_radius", 4.0)) / 0.55) * (0.25 + 0.75 * k)
			_ring.scale = Vector3(rr, 0.05, rr)
			sprite.position.y = hover + absf(sin(_t * 22.0)) * (0.06 if attack != "slam" else 0.25 * k)
			if _t > wind:
				_ring_mat.albedo_color.a = 0.0
				sprite.position.y = 0.0
				lunge_dir = _flat(h.global_position - global_position).normalized()
				sprite.play("attack", facing, true)
				if attack == "slam":
					_slam_wave(h)
					_go(&"recover")
				else:
					_go(&"lunge")
		&"lunge":
			var spd := 13.0 if attack == "charge" else 8.5
			var dur := 0.45 if attack == "charge" else 0.28
			_slide(lunge_dir * spd * delta)
			var reach := (2.6 if bool(director.call("dodging")) else 1.0) + _contact(h)  # a dodge into the swing still meets it (perfect)
			if not boss.is_empty():
				reach += float(boss.get("size", 2.5)) * 0.35
			if h and _flat(h.global_position - global_position).length() < reach and absf(h.global_position.y - global_position.y) < 1.2:
				director.call("hero_hurt", self, _damage())
				_go(&"recover")
			elif _t > dur:
				_go(&"recover")
		&"recover":
			sprite.play("idle", facing)
			if _t > (0.6 if boss.is_empty() else 0.95):
				_release()
				_cool = 1.2 + _rng.randf() * 1.0
				_go(&"stalk")
		&"hurt":
			if _t > 0.32:
				_go(&"stalk")
		&"air":
			air_t += delta
			var over := air_t > (MAX_AIR if boss.is_empty() else BOSS_AIR)
			vy -= GRAVITY * (LATE_FALL if over else 1.0) * delta
			global_position.y += vy * delta
			max_air = maxf(max_air, global_position.y - ground_y)
			if global_position.y <= ground_y and vy < 0.0:
				global_position.y = ground_y
				vy = 0.0
				airborne = false
				HD2DFx.puff(get_parent(), global_position + Vector3(0, 0.1, 0), Color(0.9, 0.85, 0.7, 0.8), 10, 0.1)
				if unit.alive():
					_go(&"down")
				else:
					_beaten()
		&"down":
			if _t > 0.55:
				_go(&"pinned" if pinned_t > 0.0 else &"stalk")
		&"pinned":
			sprite.play("idle", facing)
			sprite.position.y = hover * 0.35 + sin(_t * 30.0) * 0.04
			if pinned_t <= 0.0:
				_go(&"stalk")
	if state != &"air" and state != &"gone":
		global_position.y = lerpf(global_position.y, ground_y, clampf(delta * 14.0, 0.0, 1.0))
	airborne = state == &"air"
	if hover > 0.0 and state != &"windup" and state != &"pinned" and state != &"enter":
		sprite.position.y = lerpf(sprite.position.y, hover + sin(_t * 2.6) * 0.18, clampf(delta * 6.0, 0.0, 1.0))
	_bar.visible = unit.hp < unit.max_hp()
	var r := hp_ratio()
	_bar_fill.scale.x = maxf(0.001, r)
	_bar_fill.position.x = -(1.0 - r) * 0.42


func _stalk(h: Node3D, delta: float) -> void:
	if h == null:
		return
	var to := _flat(h.global_position - global_position)
	var d := to.length()
	var dir := to.normalized() if d > 0.01 else Vector3(1, 0, 0)
	var stand := ring + _contact(h)
	var want := dir * (d - stand)
	var side := Vector3(-dir.z, 0, dir.x) * _orbit * 0.9
	if String(sprite.sheet.get("faces", "")) == "side" and absf(dir.z) > 0.5:
		# drawn from the side: it circles round to the hero's left or right, where it can face him and does not
		# stand in front of him (dir points at the hero, so round toward the side it is already on)
		var turn := signf(dir.z * dir.x) if absf(dir.x) > 0.05 else _orbit
		side = Vector3(-dir.z, 0, dir.x) * turn * 1.5
	var move := (want.limit_length(1.0) + side * (0.6 if d < stand + 1.0 else 0.0))
	move += _separation() * 1.4
	if move.length() > 0.05:
		_slide(move.normalized() * speed * delta * clampf(move.length(), 0.3, 1.0))
		facing = HD2DHero.dir8(Vector2(dir.x, dir.z))
		sprite.play(move_anim, facing)
	else:
		_face(h.global_position)
		sprite.play("idle", facing)
	if _cool <= 0.0 and d < stand + 1.4 and director.call("take_token", self):
		has_token = true
		attack = "swipe"
		if not boss.is_empty():
			var atks: Array = boss.get("dark_attacks", boss.get("attacks", ["swipe"])) if dark else boss.get("attacks", ["swipe"])
			attack = String(atks[_atk_i % atks.size()])
			_atk_i += 1
		_go(&"windup")


## Pinned in the light (Orian): it stops where it is for `t` seconds and can be launched without breaking poise.
func pin(t: float) -> void:
	if state == &"gone":
		return
	pins += 1
	pinned_t = maxf(pinned_t, t)
	_release()
	_ring_mat.albedo_color.a = 0.0
	if state != &"air":
		_go(&"pinned")


## Attacks now (films and tutorials): skips the wait for a token.
func force_attack(kind := "swipe") -> void:
	if state == &"gone" or state == &"air":
		return
	_release()
	has_token = true
	director.call("take_token", self)
	attack = kind
	_go(&"windup")


func _separation() -> Vector3:
	var push := Vector3.ZERO
	for o: HD2DFoe in director.get("foes"):
		if o == self or o.state == &"gone":
			continue
		var v := _flat(global_position - o.global_position)
		var l := v.length()
		var room := 1.1 + (girth + o.girth) * 0.8
		if l < room and l > 0.001:
			push += v / l * (room - l)
	return push


## Shows a hit from the shared core: knockback, launch into the air (or a float if already up), flash.
func react(result: Dictionary, from: Vector3, aerial := false) -> void:
	if state == &"gone":
		return
	hits_taken += 1
	sprite.mat.set_shader_parameter(&"self_light", 1.8)
	var tw := create_tween()
	tw.tween_property(sprite.mat, "shader_parameter/self_light", 0.0, 0.16)
	var away := _flat(global_position - from)
	away = away.normalized() if away.length() > 0.01 else Vector3(0, 0, 1)
	# a wind-up has armour: light hits land but do not stop the attack (launchers and big hits do)
	if (state == &"windup" or state == &"lunge") and boss.is_empty() and float(result.get("launch", 0.0)) <= 0.0 \
			and float(result.get("amount", 0)) < unit.max_hp() * 0.2:
		if bool(result.get("ko", false)):
			_beaten()
		return
	_release()
	_ring_mat.albedo_color.a = 0.0
	var launch := float(result.get("launch", 0.0))
	var knock := float(result.get("knock", 0.3))
	if not boss.is_empty():
		_boss_phase()
		if pinned_t > 0.0 and state != &"air":
			# pinned in the light: hits land without breaking its hold, and any launcher lifts it
			if launch <= 0.0:
				if bool(result.get("ko", false)):
					_beaten()
				return
		elif state != &"air":
			poise += float(result.get("amount", 1))
			if poise >= float(boss.get("poise", 80)):
				poise = 0.0
				staggers += 1
				launch = 2.6
				HD2DFx.text(get_parent(), global_position + Vector3(0, tall + 0.8, 0), "Staggered!", Color(1, 0.9, 0.5), 1.5, 0.6, 1.2)
				director.call("impact_out", 1.0)
			else:
				launch = 0.0
				knock *= 0.15
				if bool(result.get("ko", false)):
					_beaten()
				return
	if launch > 0.0 and state != &"air":
		vy = sqrt(2.0 * GRAVITY * launch)
		air_t = 0.0
		holds = 0
		_go(&"air")
	elif state == &"air":
		juggles += 1
		# a hold: each lifts less than the last, a few at most, none past the time limit (a launcher counts as one)
		var limit := MAX_AIR if boss.is_empty() else BOSS_AIR
		if holds < HOLDS and air_t < limit:
			var lift := (3.4 if aerial or launch > 0.0 else 1.5) * pow(HOLD_DECAY, holds) * (1.0 if boss.is_empty() else 0.5)
			if vy < lift:  # it only counts when it holds it up
				vy = lift
				holds += 1
	else:
		_go(&"hurt")
	if knock > 0.0:
		var tw2 := create_tween()
		var to := global_position + away * knock
		for i in 6:  # never off the bank: a foe knocked into the river had no way back
			if land_ok(world, to + away * 0.3):
				break
			to = global_position + away * knock * (1.0 - (i + 1) / 6.0)
		tw2.tween_method(func(p: Vector3): global_position = Vector3(p.x, global_position.y, p.z), global_position, to, 0.14)
	if bool(result.get("ko", false)) and state != &"air":
		_beaten()


func _damage() -> float:
	var base := 3.0 + unit.level * 0.8
	if not boss.is_empty():
		base = 8.0 + unit.level * 0.8
		if attack == "charge":
			base *= 1.3
	return base


func _boss_phase() -> void:
	if phase == 1 and hp_ratio() <= float(boss.get("phase2_at", 0.5)):
		phase = 2
		speed *= 1.3
		sprite.set_tint(Color(String(boss.get("tint", "#ffffff"))).lerp(Color(1, 0.45, 0.4), 0.45))
		HD2DFx.text(get_parent(), global_position + Vector3(0, tall + 1.0, 0), "%s is enraged" % unit.name, Color(1, 0.5, 0.4), 1.4, 0.6, 1.6)
		phase_changed.emit(self, 2)


## A ground shockwave: anyone on the ground inside the ring is hit; jumping over it or rolling through it is not.
func _slam_wave(h: Node3D) -> void:
	var r := float(boss.get("slam_radius", 4.0))
	director.call("shockwave", global_position, r, Color(1, 0.55, 0.4))
	if h == null:
		return
	var d := _flat(h.global_position - global_position).length()
	var off_ground := h.global_position.y - ground_y > 0.55
	if d <= r:
		if off_ground or bool(director.call("dodging")):
			slams_dodged += 1
			HD2DFx.text(get_parent(), h.global_position + Vector3(0, float(h.get("tall")) + 0.12, 0), "Clear!", Color(0.7, 1, 1), 1.0)
			if bool(director.call("dodging")):
				director.call("hero_hurt", self, 0.0)  # counts as a perfect dodge
		else:
			director.call("hero_hurt", self, _damage() * 1.5)


func slam(v: float) -> void:
	if state == &"air":
		vy = v


func _beaten() -> void:
	if state == &"gone":
		return
	_release()
	_go(&"gone")
	HD2DFx.puff(get_parent(), global_position + Vector3(0, 0.4, 0), Color(1, 0.9, 0.6, 0.95), 22, 0.14)
	visible = false
	beaten.emit(self)


func _release() -> void:
	if has_token:
		has_token = false
		director.call("give_token", self)


func _go(s: StringName) -> void:
	state = s
	_t = 0.0
	if (s == &"hurt" or s == &"air") and sprite and sprite.has_anim("hurt"):
		sprite.play("hurt", facing, true)


## Extra room between this foe and the hero because their drawings are wider than the ones the fight was tuned for.
func _contact(h: Node3D) -> float:
	return girth + (float(h.get("girth")) if h is HD2DHero else 0.0)


func _slide(step: Vector3) -> void:
	var next := global_position + step
	if not land_ok(world, next) and land_ok(world, global_position):
		return
	var gy := _ground_at(next)
	if absf(gy - ground_y) > 0.6 and state != &"air":
		return  # no walking off ledges; launches and knock-ups can still carry it
	global_position.x = next.x
	global_position.z = next.z


static func land_ok(w: HD2DWorld, p: Vector3) -> bool:
	if w == null:
		return true
	var d: Variant = w.cells.get(Vector2i(floori(p.x), floori(p.z)))
	return d is Dictionary and String((d as Dictionary).get("code", "")) != "~"


func _ground_at(p: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var from := Vector3(p.x, p.y + 2.0, p.z)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0)
	var h := hero()
	if h is CollisionObject3D:
		q.exclude = [(h as CollisionObject3D).get_rid()]
	var r := space.intersect_ray(q)
	return (r["position"] as Vector3).y if not r.is_empty() else ground_y


func _face(p: Vector3) -> void:
	var d := _flat(p - global_position)
	if d.length() > 0.01:
		facing = HD2DHero.dir8(Vector2(d.x, d.z))


func hp_ratio() -> float:
	return clampf(float(unit.hp) / float(maxi(1, unit.max_hp())), 0.0, 1.0)


## Front, side or rear for CombatResolve, from where this foe faces.
func flank_from(p: Vector3) -> String:
	var to := _flat(p - global_position)
	var names := {"e": Vector3(1, 0, 0), "se": Vector3(1, 0, 1), "s": Vector3(0, 0, 1), "sw": Vector3(-1, 0, 1),
		"w": Vector3(-1, 0, 0), "nw": Vector3(-1, 0, -1), "n": Vector3(0, 0, -1), "ne": Vector3(1, 0, -1)}
	var fd: Vector3 = (names.get(facing, Vector3(0, 0, 1)) as Vector3).normalized()
	if to.length() < 0.01:
		return "front"
	var dot := to.normalized().dot(fd)
	return "front" if dot > 0.4 else ("rear" if dot < -0.4 else "side")


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
