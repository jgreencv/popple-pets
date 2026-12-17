class_name HD2DAction
extends Node
## Real-time action combat in the HD-2D world, on the shared combat core (scripts/combat_core).
##
## Feel target (Jerome, Dec 17): the flowing chained combat of the first pass ("re:chain": links that flow into
## each other, ordered sets that fuse), now using the third dimension. So:
##   - J / K / L press the kit's three link moves. Up to 3 links make a chain; a press inside the current move's
##     cancel window flows straight into the next, so chains never stop to wait.
##   - The same buttons in the air play the aerial versions: a launcher (K on the ground) throws the foe up and
##     carries you with it, aerial hits hold you both up (a juggle), and a dive slams the field.
##   - A full chain whose order matches a fusion fires its finisher on top (Rise, Air Slash, Dive = Skyfall).
##   - C dodges (ground or air) and cancels any move; a dodge in the last instant before a hit is a Perfect
##     Dodge: slow motion, meter, and the next hit crits.
##   - Hits fill the Divinity meter; Q casts the kit's Divinity on up to 10 to 30 foes in the field.
##   - The Popples out with you join the fight; Beast Tamer links command them directly.
## All numbers come from data/combat_core (class_kits.json, divinities.json) through CCKits / CCResolve / CCShapes /
## CCChain / CCDivinity, the same calls the turn-based grid makes.

signal link_added(links: Array)
signal fused(fusion: Dictionary)
signal impact(strength: float)                  ## the camera kicks and shakes
signal perfect_dodge()
signal divinity_started(def: Dictionary, count: int)
signal divinity_cast(result: Dictionary)
signal hero_hp_changed(hp: int, max_hp: int)
signal kit_changed(kit: String)

const BUFFER := 0.35          ## a press waits this long for its turn
const CANCEL := 0.55          ## share of a move after which the next link may start
const WINDOW := 0.85          ## seconds after a move to add the next link before the chain ends
const DODGE_TIME := 0.32
const DODGE_SPEED := 11.0
const PERFECT := 0.16         ## the start of a dodge that counts as perfect
const HERO_LEVEL := 12

var hero: HD2DHero
var fx_root: Node
var party: Array = []                         ## HD2DFollower
var foes: Array = []                          ## HD2DFoe
var me: CCUnit
var kit := "warrior"
var chain: CCChain
var ctx := {"testing": true}                  ## Divinity unlock (systems lane: {"towers_cleared": n})
var gear := {}                                ## ResonanceGear.totals(equipped) from the systems lane
var tokens := 2
var lock: HD2DFoe = null

# what happened, for the HUD, checks and film
var fusions_fired: Array = []
var hits := 0
var air_hits := 0
var combo := 0
var best_combo := 0
var perfect_dodges := 0
var divinity_hits := 0
var popple_hits := 0
var casting := false

var _queue: Array = []                        ## [slot, time pressed]
var _now := 0.0
var _move := {}                               ## the move playing
var _move_t := 0.0
var _move_left := 0.0
var _hit_done := false
var _dir := Vector3(0, 0, 1)
var _target: HD2DFoe = null
var _slam_wait := false
var _window := 0.0
var _fuse_next := {}
var _dodge_t := 0.0
var _air_dodged := false
var _crit_buff := 0.0
var _combo_t := 0.0
var _holders: Array = []
var _party_units := {}
var _party_cd := {}
var _safe := Vector3.ZERO                      ## the last ground the hero stood on (knocked into the river: back here)
var world: HD2DWorld


func setup(p_hero: HD2DHero, p_party: Array, p_fx_root: Node, p_kit := "warrior") -> void:
	hero = p_hero
	party = p_party
	fx_root = p_fx_root
	for f: HD2DFollower in party:
		var sp := String(f.sprite.sheet.get("image", "")).get_file().get_basename()
		var u := CCUnit.popple(sp if sp != "" else "froggle", 8, &"ally", &"popple")
		u.node = f
		_party_units[f] = u
	set_kit(p_kit)


func set_kit(k: String) -> void:
	var keep_ratio := me.hp_ratio() if me else 1.0
	var keep_meter := me.divinity if me else 0.0
	kit = k
	me = CCUnit.master(String(CCKits.kit(k).get("class", "sword_master_sword")), HERO_LEVEL, "Hero")
	me.kit = k
	me.node = hero
	if not gear.is_empty():
		me.apply_gear(gear)
	me.hp = maxi(1, int(round(me.max_hp * keep_ratio)))
	me.divinity = keep_meter
	chain = CCChain.new(CCKits.fusions(k))
	_queue.clear()
	_move = {}
	kit_changed.emit(k)
	hero_hp_changed.emit(me.hp, me.max_hp)


# --- input -----------------------------------------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if not hero.input_enabled:
		return
	if e.is_action_pressed(&"hd2d_strike"):
		press(0)
	elif e.is_action_pressed(&"hd2d_leap"):
		press(1)
	elif e.is_action_pressed(&"hd2d_call"):
		press(2)
	elif e.is_action_pressed(&"act_dodge"):
		dodge(Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down"))
	elif e.is_action_pressed(&"act_divinity"):
		cast_divinity()
	elif e.is_action_pressed(&"act_lock"):
		cycle_lock()
	elif e.is_action_pressed(&"act_kit_1"):
		set_kit("warrior")
	elif e.is_action_pressed(&"act_kit_2"):
		set_kit("light_bearer")
	elif e.is_action_pressed(&"act_kit_3"):
		set_kit("beast_tamer")


func press(slot: int) -> void:
	if casting or not (hero.state == &"ground" or hero.state == &"air"):
		return
	_queue.append([slot, _now])


func airborne() -> bool:
	return hero.state == &"air" and not hero.is_on_floor()


func cycle_lock() -> void:
	var live := live_foes()
	if live.is_empty():
		lock = null
		return
	live.sort_custom(func(a: HD2DFoe, b: HD2DFoe) -> bool:
		return a.global_position.distance_to(hero.global_position) < b.global_position.distance_to(hero.global_position))
	var i := live.find(lock)
	lock = live[(i + 1) % live.size()]


func live_foes() -> Array:
	return foes.filter(func(f: HD2DFoe) -> bool: return f.state != &"gone")


func foe_units() -> Array:
	return live_foes().map(func(f: HD2DFoe) -> CCUnit: return f.unit)


func in_fight() -> bool:
	for f: HD2DFoe in live_foes():
		if f.global_position.distance_to(hero.global_position) < 12.0:
			return true
	return false


# --- the loop --------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_now += delta
	_dodge_t = maxf(0.0, _dodge_t - delta)
	_crit_buff = maxf(0.0, _crit_buff - delta)
	_combo_t -= delta
	if _combo_t <= 0.0:
		combo = 0
	if hero.is_on_floor():
		_air_dodged = false
		if HD2DFoe.land_ok(world, hero.global_position):
			_safe = hero.global_position
	elif _safe != Vector3.ZERO and hero.global_position.y < _safe.y - 5.0:
		hero.global_position = _safe + Vector3(0, 0.2, 0)
		hero.velocity = Vector3.ZERO
	me.pos = hero.global_position
	me.facing = _facing_dir()
	me.airborne = airborne()
	if lock and lock.state == &"gone":
		lock = null
	while not _queue.is_empty() and _now - float(_queue[0][1]) > BUFFER:
		_queue.pop_front()
	if not _move.is_empty():
		_move_t += delta
		_move_left -= delta
		if not _hit_done and _move_t >= float(_move.get("time", 0.3)) * 0.35 and not _slam_wait:
			_hit_done = true
			_land_move()
		if _slam_wait and (hero.is_on_floor() or _move_t > 1.2):
			_slam_wait = false
			_hit_done = true
			_land_move()
		if _move_left <= 0.0 and not _slam_wait:
			_move = {}
			_window = WINDOW
	var can_flow := _move.is_empty() or (_hit_done and _move_t >= float(_move.get("time", 0.3)) * CANCEL)
	if can_flow and _dodge_t <= 0.0 and not _queue.is_empty() and not casting:
		var slot := int(_queue.pop_front()[0])
		if chain.full():
			_end_chain()
		_play_link(slot)
	if _move.is_empty() and not chain.links.is_empty():
		_window -= delta
		if _window <= 0.0:
			_end_chain()
	_party_fight(delta)


func _end_chain() -> void:
	chain.clear()
	link_added.emit(chain.links)


func _play_link(slot: int) -> void:
	var air := airborne()
	var m := CCKits.link_move(kit, slot, air)
	if m.is_empty():
		return
	chain.add(String(m.get("tag", m["id"])))
	link_added.emit(chain.links)
	_fuse_next = chain.fusion()
	_move = m
	_move_t = 0.0
	_move_left = float(m.get("time", 0.3))
	_hit_done = false
	_target = _pick_target(float(m.get("range", 2.0)) + 1.5)
	_dir = _facing_dir()
	if _target:
		var to := _flat(_target.global_position - hero.global_position)
		if to.length() > 0.05:
			_dir = to.normalized()
	hero.facing = HD2DHero.dir8(Vector2(_dir.x, _dir.z))
	hero.sprite.play(String(m.get("anim", "slash1")), hero.facing, true)
	hero.attack_lock = _move_left
	var lunge := float(m.get("lunge", 0.4))
	if _target and not bool(m.get("bolt", false)):
		var d := _flat(_target.global_position - hero.global_position).length()
		lunge = clampf(d - 1.0, 0.0, maxf(lunge, 0.0)) if lunge < 2.0 else minf(lunge, d + 1.0)
	var v := _dir * lunge / maxf(0.12, _move_left * 0.55)
	hero.velocity.x = v.x
	hero.velocity.z = v.z
	if m.has("rise"):
		hero.velocity.y = float(m["rise"])
	elif air and m.has("hover"):
		hero.velocity.y = float(m["hover"])
	if m.has("slam") and air:
		hero.velocity.y = float(m["slam"])
		_slam_wait = true
	var c := Color(String(m.get("color", "#ffffff")))
	if bool(m.get("bolt", false)):
		_beam(hero.global_position + Vector3(0, 0.9, 0), _dir, float(m.get("range", 6.0)), c)
	else:
		HD2DFx.arc(fx_root, hero.global_position + Vector3(0, 0.8, 0) + _dir * 0.6, _dir, c, 0.7 if not air else 0.9)


func _pick_target(range_: float) -> HD2DFoe:
	if lock and lock.state != &"gone" and lock.global_position.distance_to(hero.global_position) < range_ + 2.0:
		return lock
	var best := CCShapes.best_target(me, foe_units(), _facing_dir(), range_)
	return best.node as HD2DFoe if best else null


## The move's hit: who its shape reaches, the shared-core maths, and the show.
func _land_move() -> void:
	var m := _move
	if m.is_empty():
		return
	var air := airborne()
	var popple_mode := String(m.get("popple", ""))
	if popple_mode != "":
		_popple_move(m, popple_mode)
	else:
		var aim: Variant = _target.global_position if _target else null
		var reach := 2.2 if air else 1.6
		var units := CCShapes.pick(m.get("shape", {"type": "single", "size": 1.6}), hero.global_position, _dir, foe_units(), me, 0, reach, aim)
		for u: CCUnit in units:
			_apply(m, u, air, false)
		if m.has("shield"):
			me.shield = maxf(me.shield, float(m["shield"]))
			for f: HD2DFollower in party:
				(_party_units[f] as CCUnit).shield = float(m["shield"])
			HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 0.8, 0), Color(1, 0.98, 0.8, 0.9), 26, 0.12)
		if m.has("slam"):
			HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 0.1, 0), Color(String(m.get("color", "#ffffff"))), 34, 0.16)
			impact.emit(0.9)
	if not _fuse_next.is_empty():
		var f := _fuse_next
		_fuse_next = {}
		get_tree().create_timer(0.12, false).timeout.connect(_fuse.bind(f))


func _apply(m: Dictionary, u: CCUnit, aerial: bool, fusion: bool, strength := 0.35) -> Dictionary:
	var foe := u.node as HD2DFoe
	var r := CCResolve.hit(m, me, u, &"action", {"fusion": fusion, "force_crit": _crit_buff > 0.0})
	if _crit_buff > 0.0:
		_crit_buff = 0.0
	if foe:
		foe.react(r, hero.global_position, aerial)
	hits += 1
	if aerial or u.airborne:
		air_hits += 1
	combo += 1
	best_combo = maxi(best_combo, combo)
	_combo_t = 2.0
	var col := Color(1, 0.95, 0.6) if not r["crit"] else Color(1, 0.6, 0.3)
	HD2DFx.text(fx_root, u.pos + Vector3(0, 1.2, 0), ("%d!" if r["crit"] else "%d") % int(r["amount"]), col, 1.25 if r["crit"] else 1.0)
	_hitstop(0.05 if not fusion else 0.09)
	impact.emit(strength if not fusion else 0.8)
	return r


func _popple_move(m: Dictionary, mode: String) -> void:
	if party.is_empty() or _target == null:
		return
	var t := _target
	var pick: Array = party.duplicate()
	if mode == "dash":
		pick.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_to(t.global_position) < b.global_position.distance_to(t.global_position))
		pick = pick.slice(0, 1)
	for f: HD2DFollower in pick:
		f.busy = true
		var to := _flat(t.global_position - f.global_position)
		var end := t.global_position - to.normalized() * 0.7
		end.y = t.global_position.y if not t.unit.airborne else t.ground_y
		f.facing = HD2DHero.dir8(Vector2(to.x, to.z))
		f.sprite.play("attack", f.facing, true)
		HD2DFx.emote(f, "!", Color(1, 0.85, 0.5), 1.0, 0.4)
		var tw := f.create_tween()
		tw.tween_property(f, "global_position", end, 0.14).set_ease(Tween.EASE_OUT)
		var mm := m.duplicate()
		if mode == "pack":
			mm["power"] = int(float(m.get("power", 30)) * 0.7)
		_apply(mm, t.unit, false, false, 0.45)
		popple_hits += 1
	if m.has("mark"):
		HD2DFx.text(fx_root, t.global_position + Vector3(0, 1.6, 0), "Bond x%d" % t.unit.marks, Color(1, 0.8, 0.5), 0.9)


func _fuse(f: Dictionary) -> void:
	fusions_fired.append(String(f.get("name", "Fusion")))
	fused.emit(f)
	me.charge(float(CCDivinity.charge_rules(&"action").get("fusion", 0.14)))
	var c := Color(String(f.get("color", "#ffd27a")))
	HD2DFx.text(fx_root, hero.global_position + Vector3(0, 2.2, 0), String(f.get("name", "")), c, 1.6, 0.7, 1.4)
	var dmg_kind := String(CCKits.link_move(kit, 0).get("kind", "physical"))
	var m := {"name": f.get("name", ""), "power": f.get("power", 60), "kind": dmg_kind, "knock": 1.0,
		"launch": f.get("launch", 0.0)}
	var t := _target if _target and _target.state != &"gone" else _pick_target(4.0)
	var units: Array = []
	match String(f.get("kind", "single")):
		"circle":
			units = CCShapes.pick({"type": "circle", "size": float(f.get("size", 3.0))}, hero.global_position, _dir, foe_units(), me, 0, 3.0)
			HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 0.3, 0), c, 40, 0.18)
			_ring_wave(hero.global_position, float(f.get("size", 3.0)), c)
		"line":
			units = CCShapes.pick({"type": "line", "size": float(f.get("size", 6.0)), "width": 1.6}, hero.global_position, _dir, foe_units(), me, 0, 3.0)
			_beam(hero.global_position + Vector3(0, 0.9, 0), _dir, float(f.get("size", 6.0)), c, 0.25)
		"cone":
			units = CCShapes.pick({"type": "cone", "size": float(f.get("size", 4.0)), "angle": float(f.get("angle", 100))}, hero.global_position, _dir, foe_units(), me, 0, 3.0)
			HD2DFx.arc(fx_root, hero.global_position + Vector3(0, 0.8, 0) + _dir, _dir, c, 1.6)
		"pack":
			if t:
				_target = t
				_popple_move({"power": f.get("power", 60), "knock": 0.8, "launch": 1.6}, "pack")
				units = [t.unit]
		_:
			if t:
				units = [t.unit]
				if String(f.get("kind", "")) == "launch":
					hero.velocity.y = 7.5
	for u: CCUnit in units:
		_apply(m, u, airborne(), true, 0.8)
	if f.has("heal"):
		var healed := me.heal(int(round(me.max_hp * float(f["heal"]))))
		HD2DFx.text(fx_root, hero.global_position + Vector3(0, 1.8, 0), "+%d" % healed, Color(0.6, 1, 0.7))
		hero_hp_changed.emit(me.hp, me.max_hp)


# --- dodge and being hit -------------------------------------------------------------------------------------

func dodge(input: Vector2 = Vector2.ZERO) -> void:
	if casting or _dodge_t > 0.0 or (airborne() and _air_dodged):
		return
	var dir := Vector3(input.x, 0, input.y)
	if dir.length() < 0.2:
		dir = -_facing_dir()
	dir = dir.normalized()
	if airborne():
		_air_dodged = true
		hero.velocity.y = maxf(hero.velocity.y, 2.5)
	hero.velocity.x = dir.x * DODGE_SPEED
	hero.velocity.z = dir.z * DODGE_SPEED
	hero.attack_lock = DODGE_TIME * 0.8
	_dodge_t = DODGE_TIME
	_move = {}
	_slam_wait = false
	_queue.clear()
	hero.sprite.mat.set_shader_parameter(&"tint", Color(0.7, 0.95, 1.0))
	var tw := hero.create_tween()
	tw.tween_interval(DODGE_TIME)
	tw.tween_callback(func(): hero.sprite.mat.set_shader_parameter(&"tint", Color(1, 1, 1)))
	for i in 3:
		get_tree().create_timer(0.05 * i, false).timeout.connect(func():
			HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 0.8, 0), Color(0.7, 0.95, 1.0, 0.6), 8, 0.1))


func dodging() -> bool:
	return _dodge_t > 0.0


func hero_hurt(from: HD2DFoe, dmg: float) -> void:
	if casting:
		return
	if _dodge_t > 0.0:
		if DODGE_TIME - _dodge_t <= PERFECT + 0.06:
			_perfect()
		return
	var taken := me.take(int(round(dmg)))
	hero_hp_changed.emit(me.hp, me.max_hp)
	me.charge(float(CCDivinity.charge_rules(&"action").get("hurt", 0.02)))
	HD2DFx.text(fx_root, hero.global_position + Vector3(0, 2.0, 0), str(taken), Color(1, 0.45, 0.4))
	hero.sprite.mat.set_shader_parameter(&"tint", Color(1.0, 0.55, 0.55))
	var tw := hero.create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(func(): hero.sprite.mat.set_shader_parameter(&"tint", Color(1, 1, 1)))
	var away := _flat(hero.global_position - from.global_position).normalized()
	if HD2DFoe.land_ok(world, hero.global_position + away * 1.2):
		hero.velocity += away * 4.0
	impact.emit(0.5)
	combo = 0
	if me.hp <= 0:
		me.hp = me.max_hp  # first pass: no faint yet
		HD2DFx.text(fx_root, hero.global_position + Vector3(0, 2.2, 0), "Back up!", Color(1, 1, 1))
		hero_hp_changed.emit(me.hp, me.max_hp)


func _perfect() -> void:
	perfect_dodges += 1
	perfect_dodge.emit()
	me.charge(float(CCDivinity.charge_rules(&"action").get("perfect_dodge", 0.12)))
	_crit_buff = 1.5
	HD2DFx.text(fx_root, hero.global_position + Vector3(0, 2.1, 0), "Perfect", Color(0.6, 1, 1), 1.3, 0.6, 1.0)
	HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 0.8, 0), Color(0.6, 1, 1, 0.9), 30, 0.14)
	_slowmo(0.3, 0.45)


# --- Divinity ----------------------------------------------------------------------------------------------------

func divinity_ready() -> bool:
	return CCDivinity.is_ready(me, ctx)


func cast_divinity() -> bool:
	if casting:
		return false
	if not divinity_ready():
		HD2DFx.text(fx_root, hero.global_position + Vector3(0, 2.0, 0),
			"Divinity %d%%" % int(me.divinity * 100) if CCDivinity.unlocked(ctx) else "Clear a tower first", Color(0.85, 0.85, 1.0), 0.9)
		return false
	_cast.call_deferred()
	return true


func _cast() -> void:
	casting = true
	_queue.clear()
	_move = {}
	var div := CCDivinity.for_kit(kit)
	var c := Color(String(div.get("color", "#ffe27a")))
	var preview := CCDivinity.targets(div, me, foe_units())
	var count := (preview["foes"] as Array).size()
	divinity_started.emit(div, count)
	for f: HD2DFoe in live_foes():
		f.set_physics_process(false)
	hero.velocity = Vector3(0, 7.0, 0)
	HD2DFx.text(fx_root, hero.global_position + Vector3(0, 2.6, 0), String(div.get("name", "Divinity")), c, 2.0, 1.2, 2.4)
	HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 1.0, 0), c, 60, 0.2)
	await get_tree().create_timer(0.7, false).timeout
	var i := 0
	for u: CCUnit in preview["foes"]:
		_pillar(u.pos, c)
		i += 1
		if i % 3 == 0:
			await get_tree().create_timer(0.03, false).timeout
	_ring_wave(hero.global_position, float(div.get("radius", 12.0)), c)
	await get_tree().create_timer(0.45, false).timeout
	for f: HD2DFoe in live_foes():
		f.set_physics_process(true)
	var res := CCDivinity.cast(div, me, [me] + foe_units() + _party_units.values(), &"action")
	for row: Dictionary in res["foes"]:
		var u: CCUnit = row["unit"]
		var r: Dictionary = row["result"]
		var foe := u.node as HD2DFoe
		if foe:
			foe.react(r, hero.global_position, false)
		HD2DFx.text(fx_root, u.pos + Vector3(0, 1.4, 0), str(int(r["amount"])), Color(1, 0.95, 0.7), 1.2)
		hits += 1
	for row: Dictionary in res["allies"]:
		var u: CCUnit = row["unit"]
		if int(row["healed"]) > 0:
			HD2DFx.text(fx_root, u.pos + Vector3(0, 1.6, 0), "+%d" % int(row["healed"]), Color(0.6, 1, 0.7))
	hero_hp_changed.emit(me.hp, me.max_hp)
	divinity_hits = (res["foes"] as Array).size()
	impact.emit(1.4)
	_hitstop(0.14)
	divinity_cast.emit(res)
	await get_tree().create_timer(0.6, false).timeout
	casting = false


# --- the Popples out with you join any fight ---------------------------------------------------------------------

func _party_fight(delta: float) -> void:
	var fighting := in_fight() and not casting
	for f: HD2DFollower in party:
		var u: CCUnit = _party_units[f]
		u.pos = f.global_position
		if not fighting:
			if f.busy and _party_cd.has(f):
				f.busy = false
				f.steps = [{"p": hero.global_position, "ground": true}]
				_party_cd.erase(f)
			continue
		f.busy = true
		var t := _nearest_foe(hero.global_position, 8.0)
		if t == null:
			continue
		var cd: float = _party_cd.get(f, 0.4 + f.slot * 0.3)
		cd -= delta
		var to := _flat(t.global_position - f.global_position)
		if to.length() > 1.1:
			var step := to.normalized() * minf(to.length() - 1.0, 6.5 * delta)
			f.global_position = Vector3(f.global_position.x + step.x, lerpf(f.global_position.y, t.ground_y, 0.3), f.global_position.z + step.z)
			f.facing = HD2DHero.dir8(Vector2(to.x, to.z))
			f.sprite.play(f.move_anim, f.facing)
		elif cd <= 0.0:
			f.facing = HD2DHero.dir8(Vector2(to.x, to.z))
			f.sprite.play("attack", f.facing, true)
			var r := CCResolve.hit({"name": "Assist", "power": 30, "kind": "physical", "knock": 0.3}, u, t.unit, &"action")
			t.react(r, f.global_position, false)
			HD2DFx.text(fx_root, t.global_position + Vector3(0, 1.1, 0), str(int(r["amount"])), Color(0.85, 1, 0.8), 0.9)
			popple_hits += 1
			cd = 1.25
		_party_cd[f] = cd


func _nearest_foe(p: Vector3, r: float) -> HD2DFoe:
	var best: HD2DFoe = null
	var bd := r
	for f: HD2DFoe in live_foes():
		var d := f.global_position.distance_to(p)
		if d < bd:
			bd = d
			best = f
	return best


# --- tokens (foes take turns to attack, so a pack reads) ---------------------------------------------------------

func take_token(f: HD2DFoe) -> bool:
	if casting or _holders.size() >= tokens:
		return false
	_holders.append(f)
	return true


func give_token(f: HD2DFoe) -> void:
	_holders.erase(f)


# --- hooks the foes call ---------------------------------------------------------------------------------------

func shockwave(at: Vector3, radius: float, c: Color) -> void:
	_ring_wave(at, radius, c)
	HD2DFx.puff(fx_root, at + Vector3(0, 0.2, 0), c, 40, 0.2)
	impact.emit(1.1)


func impact_out(s: float) -> void:
	impact.emit(s)


# --- feel ----------------------------------------------------------------------------------------------------

func _hitstop(t: float) -> void:
	if Engine.time_scale < 0.99:
		return
	Engine.time_scale = 0.06
	get_tree().create_timer(t, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)


func _slowmo(scale: float, t: float) -> void:
	Engine.time_scale = scale
	get_tree().create_timer(t, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)


func _beam(from: Vector3, dir: Vector3, length: float, c: Color, life := 0.16) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.12, 0.12, length)
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(c.r, c.g, c.b, 0.9)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(mi)
	mi.global_position = from + dir * length * 0.5
	mi.look_at(from + dir * length + Vector3(0, 0.0001, 0), Vector3.UP)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(3.0, 3.0, 1.0), life * 0.4)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, life)
	tw.tween_callback(mi.queue_free)


func _pillar(at: Vector3, c: Color) -> void:
	for layer in 2:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.18 if layer == 0 else 0.5
		cyl.bottom_radius = 0.28 if layer == 0 else 0.75
		cyl.height = 12.0
		cyl.radial_segments = 10
		mi.mesh = cyl
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if layer == 1:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var col := c.lerp(Color.WHITE, 0.65) if layer == 0 else c
		m.albedo_color = Color(col.r, col.g, col.b, 0.0)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(mi)
		mi.global_position = at + Vector3(0, 6.0, 0)
		mi.scale = Vector3(0.1, 1, 0.1)
		var tw := mi.create_tween()
		tw.tween_property(m, "albedo_color:a", 0.95 if layer == 0 else 0.7, 0.1)
		tw.parallel().tween_property(mi, "scale", Vector3(1, 1, 1), 0.16).set_ease(Tween.EASE_OUT)
		tw.tween_interval(1.0)
		tw.tween_property(m, "albedo_color:a", 0.0, 0.45)
		tw.parallel().tween_property(mi, "scale", Vector3(1.6, 1, 1.6), 0.45)
		tw.tween_callback(mi.queue_free)
	HD2DFx.puff(fx_root, at + Vector3(0, 0.2, 0), c, 10, 0.14)


func _ring_wave(at: Vector3, radius: float, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.9
	t.outer_radius = 1.0
	t.rings = 48
	t.ring_segments = 4
	mi.mesh = t
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(c.r, c.g, c.b, 0.9)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(mi)
	mi.global_position = Vector3(at.x, at.y + 0.15, at.z)
	mi.scale = Vector3(0.5, 0.08, 0.5)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(radius, 0.08, radius), 0.45).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.6)
	tw.tween_callback(mi.queue_free)


func _facing_dir() -> Vector3:
	var names := {"e": Vector3(1, 0, 0), "se": Vector3(1, 0, 1), "s": Vector3(0, 0, 1), "sw": Vector3(-1, 0, 1),
		"w": Vector3(-1, 0, 0), "nw": Vector3(-1, 0, -1), "n": Vector3(0, 0, -1), "ne": Vector3(1, 0, -1)}
	return (names.get(hero.facing, Vector3(0, 0, 1)) as Vector3).normalized()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
