class_name HD2DWild
extends Node3D
## HD-2D wild Popple: roams near its home and reacts to the hero's Popples by temperament.
##   curious: comes over, circles, trades a greeting with the nearest Popple, then wanders off
##   shy:     flees from the nearest Popple and hides a while
##   feisty:  puffs up, then chases the hero until it is beaten (a real-time fight, see HD2DChain)
## A beaten wild poofs away, gives knowledge of its species (the road to its Light Contract) and comes back
## to its home later.

signal noticed(wild: HD2DWild, who: Node3D)
signal fight_started(wild: HD2DWild)
signal defeated(wild: HD2DWild)

const PS := 1.0 / 16.0
const NOTICE := 4.5
const SPEED := 2.2
const RESPAWN := 14.0

var species := ""
var sheet_path := ""
var temperament := "curious"
var level := 3
var max_hp := 30.0
var hp := 30.0
var home := Vector3.ZERO
var sprite: PixelSprite3D
var move_anim := "hop"
var facing := "s"
var state: StringName = &"wander"  ## wander, notice, greet, flee, hide, puff, chase, fight, hurt, gone, held (a contract)
var hero: HD2DHero
var party: Array = []
var world: HD2DWorld
var target: Node3D
var greeted := 0          ## counted for tests
var fled := 0
var _t := 0.0
var _goal := Vector3.ZERO
var _cool := 0.0
var _attack_cd := 1.0
var _bar: Node3D
var _bar_fill: MeshInstance3D
var _rng := RandomNumberGenerator.new()


func setup(p_species: String, sheet: String, p_temper: String, p_level: int, p_home: Vector3, lean: float,
		p_hero: HD2DHero, p_party: Array, p_world: HD2DWorld) -> void:
	species = p_species
	sheet_path = sheet
	temperament = p_temper
	level = p_level
	max_hp = 18.0 + level * 6.0
	hp = max_hp
	home = p_home
	hero = p_hero
	party = p_party
	world = p_world
	_rng.seed = hash(species + str(home))
	sprite = PixelSprite3D.from_sheet(sheet, HD2DSprites.texel(sheet), lean)  # one body scale with the hero
	sprite.set_rim(0.45)
	add_child(sprite)
	move_anim = HD2DFollower.move_anim_of(sprite.sheet, "hop")
	sprite.play("idle", "s")
	_goal = home
	_make_bar()


## A small HP bar over its head, shown while it fights.
func _make_bar() -> void:
	_bar = Node3D.new()
	add_child(_bar)
	_bar.position = Vector3(0, 1.25, 0)
	_bar.visible = false
	for i in 2:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 0.09) if i == 0 else Vector2(0.94, 0.05)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.no_depth_test = true
		m.render_priority = 9 + i
		m.albedo_color = Color(0.1, 0.06, 0.12) if i == 0 else Color(1.0, 0.62, 0.3)
		q.material = m
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bar.add_child(mi)
		if i == 1:
			_bar_fill = mi


func _ready() -> void:
	global_position = home


func _physics_process(delta: float) -> void:
	_t += delta
	if _bar:
		_bar.visible = in_fight() and visible
		var r := clampf(hp / max_hp, 0.0, 1.0)
		_bar_fill.scale.x = maxf(0.001, r)
		_bar_fill.position.x = -(1.0 - r) * 0.47
	_cool = maxf(0.0, _cool - delta)
	match state:
		&"wander":
			_wander(delta)
			_look_around()
		&"notice":
			if _t > 0.7:
				_after_notice()
		&"greet":
			_greet(delta)
		&"flee":
			if _walk_to(_goal, SPEED * 2.0, delta) or _t > 2.5:
				_go(&"hide")
		&"hide":
			sprite.play("idle", facing)
			if _t > 4.0:
				_go(&"wander")
				_cool = 6.0
		&"puff":
			# two quick hops in place, then the chase
			sprite.position.y = absf(sin(_t * 9.0)) * 0.25
			if _t > 0.9:
				sprite.position.y = 0.0
				_go(&"chase")
				fight_started.emit(self)
		&"chase", &"fight":
			_fight(delta)
		&"hurt":
			if _t > 0.25:
				_go(&"fight")
		&"gone":
			if _t > RESPAWN:
				_respawn()


func _go(s: StringName) -> void:
	state = s
	_t = 0.0


# --- roaming and noticing ----------------------------------------------------------------------------------------

func _wander(delta: float) -> void:
	if _walk_to(_goal, SPEED * 0.6, delta):
		if _t > 1.6:
			_goal = _pick_spot(home, 3.0)
			_t = 0.0
		sprite.play("idle", facing)


func _pick_spot(around: Vector3, r: float) -> Vector3:
	for i in 12:
		var p := around + Vector3(_rng.randf_range(-r, r), 0.0, _rng.randf_range(-r, r))
		if _walkable(p):
			return p
	return around


func _walkable(p: Vector3) -> bool:
	var c := Vector2i(floori(p.x), floori(p.z))
	var d: Variant = world.cells.get(c)
	return d is Dictionary and absf(float((d as Dictionary)["h"])) < 0.05 and String((d as Dictionary)["code"]) != "~"


func _look_around() -> void:
	if _cool > 0.0:
		return
	var who: Node3D = null
	var best := NOTICE
	var pool: Array = []
	pool.append_array(party)
	if temperament == "feisty":
		pool.append(hero)
	for p: Node3D in pool:
		var d := _flat(p.global_position - global_position).length()
		if d < best and absf(p.global_position.y - global_position.y) < 1.0:
			best = d
			who = p
	if who == null:
		return
	target = who
	_face(who.global_position)
	sprite.play("idle", facing)
	var marks := {"curious": ["?", Color(1, 0.9, 0.45)], "shy": ["!", Color(0.6, 0.85, 1)], "feisty": ["!", Color(1, 0.45, 0.35)]}
	var m: Array = marks.get(temperament, ["?", Color.WHITE])
	HD2DFx.emote(self, String(m[0]), m[1], 1.25)
	noticed.emit(self, who)
	_go(&"notice")


func _after_notice() -> void:
	match temperament:
		"curious":
			_go(&"greet")
		"shy":
			var away := _flat(global_position - target.global_position).normalized()
			_goal = _pick_spot(global_position + away * 4.0, 1.0)
			fled += 1
			_go(&"flee")
		_:
			_go(&"puff")


func _greet(delta: float) -> void:
	if not is_instance_valid(target):
		_go(&"wander")
		return
	var other := target as HD2DFollower
	var to := _flat(target.global_position - global_position)
	if _t < 2.5 and to.length() > 1.0:
		_walk_to(target.global_position - to.normalized() * 0.9, SPEED, delta)
		return
	# close: both stop, face each other, trade a greeting, then a little circle
	if other and not other.busy:
		other.busy = true
		other.facing = HD2DHero.dir8(Vector2(-to.x, -to.z))
		other.sprite.play("idle", other.facing)
		HD2DFx.emote(other, "<3", Color(1, 0.55, 0.7), 1.1)
		HD2DFx.emote(self, "<3", Color(1, 0.55, 0.7), 1.1)
		greeted += 1
	_face(target.global_position)
	var a := (_t - 2.5) * 2.4
	if _t > 2.5:
		var c := target.global_position + Vector3(cos(a), 0, sin(a)) * 1.1
		_walk_to(c, SPEED * 1.2, delta)
	else:
		sprite.play("idle", facing)
	if _t > 5.0:
		if other:
			other.busy = false
		_goal = _pick_spot(home, 3.0)
		_cool = 9.0
		_go(&"wander")


# --- fighting ----------------------------------------------------------------------------------------------------

func _fight(delta: float) -> void:
	var to := _flat(hero.global_position - global_position)
	_face(hero.global_position)
	if to.length() > 1.3:
		_walk_to(hero.global_position - to.normalized() * 1.1, SPEED * 1.4, delta)
		_set_state_keep(&"chase")
	else:
		_set_state_keep(&"fight")
		_attack_cd -= delta
		if _attack_cd <= 0.0:
			_attack_cd = 1.8
			sprite.play("attack", facing, true)
			var h := hero.get_node_or_null(^"Chain") as HD2DChain
			if h:
				h.hero_hit(4.0 + level, global_position)
		elif sprite.anim.begins_with("attack") and sprite.frame >= sprite._frames.size() - 1:
			sprite.play("idle", facing)


func _set_state_keep(s: StringName) -> void:
	state = s  # keeps the timer running


func in_fight() -> bool:
	return state == &"chase" or state == &"fight" or state == &"hurt" or state == &"puff"


func take_hit(dmg: float, from: Vector3, knock := 0.6) -> void:
	if state == &"gone":
		return
	hp -= dmg
	HD2DFx.text(get_parent(), global_position + Vector3(0, 1.1, 0), str(int(round(dmg))), Color(1, 0.95, 0.6))
	sprite.mat.set_shader_parameter(&"self_light", 1.6)
	var tw := create_tween()
	tw.tween_property(sprite.mat, "shader_parameter/self_light", 0.0, 0.18)
	var away := _flat(global_position - from).normalized()
	var to := global_position + away * knock
	if _walkable(to):
		var tw2 := create_tween()
		tw2.tween_property(self, "global_position", to, 0.12)
	if not in_fight():
		target = hero
		fight_started.emit(self)
	if hp <= 0.0:
		_beaten()
	else:
		_go(&"hurt")


func _beaten() -> void:
	_go(&"gone")
	HD2DFx.puff(get_parent(), global_position + Vector3(0, 0.4, 0), Color(1, 0.9, 0.6, 0.95), 22, 0.14)
	visible = false
	defeated.emit(self)


func _respawn() -> void:
	hp = max_hp
	global_position = home
	visible = true
	_cool = 4.0
	HD2DFx.puff(get_parent(), global_position + Vector3(0, 0.3, 0), Color(0.8, 1, 0.8, 0.8))
	_go(&"wander")


# --- helpers -----------------------------------------------------------------------------------------------------

func _walk_to(p: Vector3, speed: float, delta: float) -> bool:
	var to := _flat(p - global_position)
	if to.length() < 0.12:
		return true
	var step := to.normalized() * minf(to.length(), speed * delta)
	var next := global_position + step
	if not _walkable(next):
		return true
	global_position = next
	facing = HD2DHero.dir8(Vector2(step.x, step.z))
	sprite.play(move_anim, facing)
	return false


func _face(p: Vector3) -> void:
	var d := _flat(p - global_position)
	if d.length() > 0.01:
		facing = HD2DHero.dir8(Vector2(d.x, d.z))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
