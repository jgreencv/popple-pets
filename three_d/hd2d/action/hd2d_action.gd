class_name HD2DAction
extends Node
## Real-time action combat in the HD-2D world, on the shared combat core (scripts/core/combat, data/combat) that
## the turn-based grid reads too: CombatUnit fighters, CombatSkills kits and fusions, CombatResolve damage,
## Divinity targets and gauge, gear through CombatGear / ResonanceGear. What only 3D needs (shapes in world units,
## aerial versions, launch, hover, slam, Popple commands) is in data/combat/action_moves.json.
##
## Feel target (Jerome, Dec 17): "like re:chain, fluid and dynamic, but now in a 3D world": the Re:Chain of Memories
## sleight idea (links in an order fuse into a finisher, here without cards) made continuous and vertical.
##   - J / K / L / U play the class's four skills. Up to 3 links make a chain; a press inside the current move's
##     cancel window flows straight into the next, so a chain never stops to wait.
##   - In the air the same buttons play aerial versions that count as the same link: a launcher throws a foe up and
##     carries you with it, aerial hits hold you both up (a juggle), a dive slams the ground.
##   - A full chain whose order matches a fusion fires it on top. Links, the Popples' commanded moves and fusion finishers fill the Light gauge.
##   - C dodges (ground or air) and cancels any move; just before a hit it is a Perfect Dodge: slow motion,
##     and the next hit lands at x1.5.
##   - Q casts the Divinity whenever the Light gauge is full: up to 10 to 30 foes within its radius.
##   - The Popples out with you join in; Beast Tamer skills command them.

signal link_added(links: Array)
signal fused(fusion: Dictionary)
signal impact(strength: float)                  ## the camera kicks and shakes
signal perfect_dodge()
signal divinity_started(def: Dictionary, count: int)
signal divinity_cast(result: Dictionary)
signal hero_hp_changed(hp: int, max_hp: int)
signal kit_changed(kit: String)
signal light_full()                             ## the Light gauge just filled: Divinity is ready

const MOVES := "res://data/combat/action_moves.json"
const BUFFER := 0.35          ## a press waits this long for its turn
const CANCEL := 0.55          ## share of a move after which the next link may start
const WINDOW := 0.85          ## seconds after a move to add the next link before the chain ends
const DODGE_TIME := 0.32
const DODGE_SPEED := 11.0
const PERFECT := 0.22         ## a hit this soon after a dodge starts counts as perfect
const HERO_LEVEL := 12
const BUFF_TICK := 4.0        ## seconds per buff "turn" in action mode
const MAX_POPPLES := 3        ## one master on the field with up to three Popples (Jerome, Dec 17)

var hero: HD2DHero
var fx_root: Node
var world: HD2DWorld
var party: Array = []                         ## HD2DFollower
var foes: Array = []                          ## HD2DFoe
var me: CombatUnit
var kit := "warrior"
var skills: Array = []                        ## the kit's skill ids, one per button
var links: Array = []                         ## the chain so far (skill ids)
var light := LightGauge.new()                 ## the shared Light gauge (PR 11): Resonance moves fill it, Divinity spends it
var popple_loadouts: Array = []               ## the Popples' worn gear, for set Resonance (empty until Popples wear gear)
var divinity_id := ""
var towers: Array = []                        ## cleared tower ids (systems / story lanes); testing opens all
var testing := true
var gear := {}                                ## worn Resonance gear, slot -> item (the slice's `gear`)
var lock: HD2DFoe = null
var moves := {}

# what happened, for the HUD, checks and film
var fusions_fired: Array = []
var hits := 0
var air_hits := 0
var combo := 0
var best_combo := 0
var perfect_dodges := 0
var divinity_hits := 0
var divinity_healed := 0
var popple_hits := 0
var casting := false

var _queue: Array = []
var _now := 0.0
var _move := {}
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
var _buff_t := 0.0
var _holders: Array = []
var _party_units := {}
var _party_cd := {}
var _ward := {}                               ## CombatUnit -> shield share
var _safe := Vector3.ZERO
var up := 1.0                                 ## the hero's height against the 30 px hero: effects sit on the body


func setup(p_hero: HD2DHero, p_party: Array, p_fx_root: Node, p_kit := "warrior") -> void:
	hero = p_hero
	up = hero.tall / HD2DSprites.OLD_TALL if HD2DSprites.in_set(hero.sprite) else 1.0
	party = p_party.slice(0, MAX_POPPLES)
	fx_root = p_fx_root
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(MOVES))
	moves = d if d is Dictionary else {}
	for f: HD2DFollower in party:
		var sp := String(f.sprite.sheet.get("image", "")).get_file().get_basename()
		_party_units[f] = popple_unit(sp if sp != "" else "froggle", 8, 0)
	set_kit(p_kit)


## A Popple as a shared-core CombatUnit, from its PoppleSpecies (data/species).
static func popple_unit(species: String, level: int, side: int) -> CombatUnit:
	var path := "res://data/species/%s.tres" % species
	var sp: PoppleSpecies = load(path) as PoppleSpecies if ResourceLoader.exists(path) else null
	var s: Stats = sp.base_stats if sp else Stats.make(40, 40, 40, 40, 50)
	var types: Array = []
	if sp:
		for t in sp.elements:
			types.append(Elements.name_of(int(t)).to_lower())
	return CombatUnit.from_dict({"id": "%s_%d" % [species, randi() % 100000], "name": sp.display_name if sp else species.capitalize(),
		"side": side, "kind": "popple", "species": species, "level": level, "types": types if not types.is_empty() else ["neutral"],
		"base": [s.hp, s.pwr, s.grd, s.spr, s.spd], "skills": ["nip"]})


func set_kit(k: String) -> void:
	var keep := float(me.hp) / float(me.max_hp()) if me else 1.0
	kit = k
	var cls := String((moves.get("class_sheet", {}) as Dictionary).get(k, "sword_master_sword"))
	var cd: ClassData = load("res://data/classes/%s.tres" % cls) as ClassData
	var s: Stats = cd.base_stats if cd else Stats.make(44, 44, 40, 40, 50)
	me = CombatUnit.from_dict({"id": "hero", "name": "Hero", "side": 0, "kind": "master", "class": k, "level": HERO_LEVEL,
		"types": [Elements.name_of(cd.element).to_lower()] if cd else ["neutral"], "base": [s.hp, s.pwr, s.grd, s.spr, s.spd], "gear": gear})
	me.hp = maxi(1, int(round(me.max_hp() * keep)))
	me.extra["node"] = hero
	refresh_resonance()
	skills = CombatSkills.class_kit(k)
	if hero and hero.sprite and hero.sprite.sheet.has("set"):  # the hero holds this class's weapon (PP-S123)
		hero.wear(HD2DLook.class_sheet("mika" if hero.sprite.sheet_path.get_file().begins_with("girl") else "sora", k))
	divinity_id = String(((moves.get("divinity", {}) as Dictionary).get("kit_default", {}) as Dictionary).get(k, "tide_ascension"))
	links.clear()
	_queue.clear()
	_move = {}
	kit_changed.emit(k)
	hero_hp_changed.emit(me.hp, me.max_hp())


# --- input -----------------------------------------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if not hero.input_enabled:
		return
	for i in 4:
		if e.is_action_pressed(["hd2d_strike", "hd2d_leap", "hd2d_call", "act_fourth"][i]):
			press(i)
			return
	if e.is_action_pressed(&"act_dodge"):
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
	# a skill pressed while hanging on a ledge or climbing in a fight lets go, so it plays as an aerial move
	if (hero.state == &"hang" or hero.state == &"climb") and in_fight() and not casting:
		hero._drop_off()
	if casting or slot < 0 or slot >= skills.size() or not (hero.state == &"ground" or hero.state == &"air"):
		return
	_queue.append([slot, _now])


## Press the button that plays this skill id (films and tests).
func press_skill(id: String) -> void:
	press(skills.find(id))


func airborne() -> bool:
	return hero.state == &"air" and not hero.is_on_floor()


func cycle_lock() -> void:
	var live := live_foes()
	if live.is_empty():
		lock = null
		return
	live.sort_custom(func(a: HD2DFoe, b: HD2DFoe) -> bool:
		return a.global_position.distance_to(hero.global_position) < b.global_position.distance_to(hero.global_position))
	lock = live[(live.find(lock) + 1) % live.size()]


func live_foes() -> Array:
	return foes.filter(func(f: HD2DFoe) -> bool: return f.state != &"gone")


func in_fight() -> bool:
	for f: HD2DFoe in live_foes():
		if f.global_position.distance_to(hero.global_position) < 12.0:
			return true
	return false


## The skill as it plays now: the shared skill, with its action fields, and its aerial version when airborne.
func action_skill(id: String, air: bool) -> Dictionary:
	var s := CombatSkills.get_skill(id)
	var am: Dictionary = (moves.get("moves", {}) as Dictionary).get(id, {})
	for k in am:
		if k != "air":
			s[k] = am[k]
	if air and am.has("air") and not (am["air"] as Dictionary).is_empty():
		var a: Dictionary = am["air"]
		for k in a:
			s[k] = a[k]
		for k in ["launch", "rise_v"]:
			if not a.has(k):
				s.erase(k)
		s["aerial"] = true
	return s


# --- the loop --------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_now += delta
	_dodge_t = maxf(0.0, _dodge_t - delta)
	_crit_buff = maxf(0.0, _crit_buff - delta)
	_combo_t -= delta
	if _combo_t <= 0.0:
		combo = 0
	_buff_t += delta
	if _buff_t > BUFF_TICK:
		_buff_t = 0.0
		me.tick_buffs()
		for u: CombatUnit in _party_units.values():
			u.tick_buffs()
	if hero.is_on_floor():
		_air_dodged = false
		if HD2DFoe.land_ok(world, hero.global_position):
			_safe = hero.global_position
	elif _safe != Vector3.ZERO and hero.global_position.y < _safe.y - 5.0:
		hero.global_position = _safe + Vector3(0, 0.2, 0)   # knocked into the river: back on the bank
		hero.velocity = Vector3.ZERO
	if lock and lock.state == &"gone":
		lock = null
	while not _queue.is_empty() and _now - float(_queue[0][1]) > BUFFER:
		_queue.pop_front()
	if not _move.is_empty():
		_move_t += delta
		_move_left -= delta
		if not _hit_done and not _slam_wait and _move_t >= float(_move.get("time", 0.3)) * 0.35:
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
		if links.size() >= 3:
			_end_chain()
		_play_link(slot)
	if _move.is_empty() and not links.is_empty():
		_window -= delta
		if _window <= 0.0:
			_end_chain()
	_party_fight(delta)


func _end_chain() -> void:
	links.clear()
	link_added.emit(links)


## Light comes from Resonance moves only (Jerome, Dec 17): your chain links, the Popples' commanded moves and
## fusion finishers. Kills, hits taken and the Popples' own nips give none. Matching Lillyflower sets multiply it.
func _gain(kind: String) -> void:
	var was_full := light.full()
	light.add(kind)
	if light.full() and not was_full:
		light_full.emit()


func refresh_resonance() -> void:
	light.mult = ResonanceGear.resonance_mult(gear, popple_loadouts)


## For tests and films: fill the Light gauge to the brim.
func fill_light() -> void:
	light.value = LightGauge.cap()
	light_full.emit()


func _play_link(slot: int) -> void:
	var id := String(skills[slot])
	var air := airborne()
	var m := action_skill(id, air)
	if m.is_empty():
		return
	links.append(id)
	link_added.emit(links)
	_gain("player_move" if links.size() == 1 else "chain_link")
	_fuse_next = CombatSkills.fuse(links) if links.size() == 3 else {}
	_move = m
	_move["step"] = links.size() - 1
	_move_t = 0.0
	_move_left = float(m.get("time", 0.3))
	_hit_done = false
	var shape: Dictionary = m.get("shape", {"type": "single", "size": 1.6})
	_target = _pick_target(maxf(float(shape.get("size", 1.6)), float(m.get("reach", 1.2))) + 1.5)
	_dir = _facing_dir()
	if _target:
		var to := _flat(_target.global_position - hero.global_position)
		if to.length() > 0.05:
			_dir = to.normalized()
	hero.facing = HD2DHero.dir8(Vector2(_dir.x, _dir.z))
	var drawn := "sk_" + id
	hero.sprite.play(drawn if not airborne() and hero.sprite.has_anim(drawn) else String(m.get("anim", "slash1")), hero.facing, true)
	hero.attack_lock = _move_left
	var lunge := float(m.get("lunge", 0.4))
	if _target and not bool(m.get("bolt", false)) and String(m.get("popple", "")) == "":
		var dist := _flat(_target.global_position - hero.global_position).length()
		lunge = clampf(dist - 1.0 - _contact(_target), 0.0, maxf(lunge, float(m.get("lunge_max", 1.6))))
	var v := _dir * lunge / maxf(0.12, _move_left * 0.55)
	hero.velocity.x = v.x
	hero.velocity.z = v.z
	if m.has("rise_v"):
		hero.velocity.y = float(m["rise_v"])
	elif air and m.has("hover"):
		hero.velocity.y = float(m["hover"])
	if air and m.has("slam"):
		hero.velocity.y = float(m["slam"])
		_slam_wait = true
	var c := Color(String(m.get("color", "#ffffff")))
	if bool(m.get("bolt", false)):
		_beam(hero.global_position + Vector3(0, 0.9 * up, 0), _dir, float(shape.get("size", 6.0)), c)
	else:
		HD2DFx.arc(fx_root, hero.global_position + Vector3(0, 0.8 * up, 0) + _dir * (0.6 + hero.girth), _dir, c, (0.9 if air else 0.7) * up)


func _pick_target(range_: float) -> HD2DFoe:
	if lock and lock.state != &"gone" and lock.global_position.distance_to(hero.global_position) < range_ + 2.0:
		return lock
	var found := ActShapes.pick({"type": "circle", "size": range_}, hero.global_position, _facing_dir(), live_foes(), 3.0, null, hero.girth)
	return found[0] if not found.is_empty() else null


## The move's hit: who its shape reaches, the shared-core maths, and the show.
func _land_move() -> void:
	var m := _move
	if m.is_empty():
		return
	var air := airborne()
	var pm := String(m.get("popple", ""))
	if pm != "":
		_popple_move(m, pm)
	elif String(m.get("kind", "physical")) == "support":
		_support(m)
	else:
		var aim: Variant = _target.global_position if _target else null
		var reached := ActShapes.pick(m.get("shape", {"type": "single", "size": 1.6}), hero.global_position, _dir, live_foes(),
			2.2 * up if air else 1.6, aim, hero.girth)
		for f: HD2DFoe in reached:
			_apply(m, f, int(m.get("step", 0)), false)
		if m.has("slam"):
			HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 0.1, 0), Color(String(m.get("color", "#ffffff"))), 34, 0.16)
			impact.emit(0.9)
	if not _fuse_next.is_empty():
		var f := _fuse_next
		_fuse_next = {}
		get_tree().create_timer(0.12, false).timeout.connect(_fuse.bind(f))


## One hit through CombatResolve, then the 3D reaction.
func _apply(m: Dictionary, f: HD2DFoe, step: int, fusion: bool, strength := 0.35, from: CombatUnit = null) -> int:
	var att := from if from else me
	var scale := 1.0
	if f.airborne:
		scale *= 1.15                  # a foe in the air takes a little more (the juggle)
	var crit := _crit_buff > 0.0 and att == me
	if crit:
		scale *= 1.5
		_crit_buff = 0.0
	var src: Node3D = att.extra.get("node", hero)
	var r := CombatResolve.hit(m, att, f.unit, {"mode": "action", "chain_step": step, "fusion": fusion, "power_scale": scale,
		"height_diff": int(round(src.global_position.y - f.global_position.y)), "flank": f.flank_from(src.global_position)})
	var amount := maxi(1, int(round(r.amount * f.dmg_scale)))
	f.unit.hp = maxi(0, f.unit.hp - amount)
	var info := {"amount": amount, "launch": float(m.get("launch", 0.0)), "knock": float(m.get("knock", 0.3)), "ko": not f.unit.alive()}
	f.react(info, src.global_position, bool(m.get("aerial", false)))
	hits += 1
	if f.airborne or bool(m.get("aerial", false)):
		air_hits += 1
	combo += 1
	best_combo = maxi(best_combo, combo)
	_combo_t = 2.0
	var col := Color(1, 0.95, 0.6) if not (crit or r.crit) else Color(1, 0.6, 0.3)
	HD2DFx.text(fx_root, f.global_position + Vector3(0, f.tall + 0.26 + f.hover, 0), ("%d!" if crit or r.crit else "%d") % amount, col, 1.25 if crit else 1.0)
	_hitstop(0.09 if fusion else 0.05)
	impact.emit(0.8 if fusion else strength)
	return amount


## Light Ward, Bond Roar and the like: mend, shield or power up your side, and push foes back.
func _support(m: Dictionary) -> void:
	var heal := float(m.get("heal", 0.0))
	var mine: Array = [me] + _party_units.values()
	for u: CombatUnit in mine:
		if heal > 0.0:
			var got := u.heal(heal)
			var n := _node_of(u)
			if n and got > 0:
				HD2DFx.text(fx_root, n.global_position + Vector3(0, 1.6 * up, 0), "+%d" % got, Color(0.6, 1, 0.7))
		if m.has("ward"):
			_ward[u] = float(m["ward"])
		var b: Dictionary = m.get("buff", {})
		for st in b:
			if st != "turns":
				u.add_buff(String(st), float(b[st]), int(b.get("turns", 2)))
	hero_hp_changed.emit(me.hp, me.max_hp())
	var c := Color(String(m.get("color", "#fffbe0")))
	HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 0.8, 0), c, 26, 0.12)
	_ring_wave(hero.global_position, float((m.get("shape", {}) as Dictionary).get("size", 2.5)), c)
	if m.has("pulse_power"):
		var pulse := m.duplicate()
		pulse["power"] = int(m["pulse_power"])
		pulse["kind"] = "spirit"
		for f: HD2DFoe in ActShapes.pick(m.get("shape", {"type": "circle", "size": 2.5}), hero.global_position, _dir, live_foes(), 1.6, null, hero.girth):
			_apply(pulse, f, int(m.get("step", 0)), false)


func _popple_move(m: Dictionary, mode: String) -> void:
	if party.is_empty():
		return
	var t := _target if _target else _pick_target(7.0)
	if t == null:
		return
	_gain("popple_move")
	if mode == "pack" and m.has("buff"):
		_support(m)
	var pick: Array = party.duplicate()
	if mode == "dash":
		pick.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_to(t.global_position) < b.global_position.distance_to(t.global_position))
		pick = pick.slice(0, 1)
	for f: HD2DFollower in pick:
		f.busy = true
		var to := _flat(t.global_position - f.global_position)
		var end := t.global_position - to.normalized() * (0.7 + t.girth + f.sprite.girth())
		end.y = t.ground_y
		f.facing = HD2DHero.dir8(Vector2(to.x, to.z))
		f.sprite.play("attack", f.facing, true)
		HD2DFx.emote(f, "!", Color(1, 0.85, 0.5), 1.0, 0.4)
		var tw := f.create_tween()
		tw.tween_property(f, "global_position", end, 0.14).set_ease(Tween.EASE_OUT)
		var mm := m.duplicate()
		if int(mm.get("power", 0)) <= 0:
			mm["power"] = 30
			mm["kind"] = "physical"
		if mode != "dash":
			mm.erase("launch")
		_apply(mm, t, int(m.get("step", 0)), false, 0.45, _party_units[f])
		popple_hits += 1


func _fuse(f: Dictionary) -> void:
	fusions_fired.append(String(f.get("name", "Fusion")))
	fused.emit(f)
	_gain("finisher")
	var over: Dictionary = (moves.get("fusions", {}) as Dictionary).get(String(f.get("id", "")), {})
	var c := Color(String(f.get("color", "#ffd27a")))
	HD2DFx.text(fx_root, hero.global_position + Vector3(0, hero.tall + 0.33, 0), String(f.get("name", "")), c, 1.6, 0.7, 1.4)
	var m := f.duplicate()
	var k2 := String(CombatSkills.get_skill(String(skills[1] if skills.size() > 1 else "strike")).get("kind", "physical"))
	m["kind"] = "spirit" if k2 == "spirit" else "physical"
	m["knock"] = 1.0
	m["launch"] = float(over.get("launch", float(f.get("rise", 0)) * 3.0))
	var t := _target if _target and _target.state != &"gone" else _pick_target(4.0)
	var reached: Array = []
	match String(f.get("kind", "single")):
		"burst":
			var r := float(over.get("radius", float(f.get("radius", 2)) * 1.4))
			reached = ActShapes.pick({"type": "circle", "size": r}, hero.global_position, _dir, live_foes(), 3.0, null, hero.girth)
			HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 0.3, 0), c, 40, 0.18)
			_ring_wave(hero.global_position, r, c)
		"line":
			var length := float(over.get("length", float(f.get("length", 6))))
			reached = ActShapes.pick({"type": "line", "size": length, "width": 1.6}, hero.global_position, _dir, live_foes(), 3.0, null, hero.girth)
			_beam(hero.global_position + Vector3(0, 0.9 * up, 0), _dir, length, c, 0.25)
		"pack":
			if t:
				_target = t
				_popple_move({"power": int(f.get("power", 60)) / 2, "kind": "physical", "knock": 0.8}, "rush")
				reached = [t]
		_:
			if t:
				reached = [t]
				if String(f.get("kind", "")) == "launch":
					hero.velocity.y = float(over.get("rise_v", 7.5))
	for foe: HD2DFoe in reached:
		_apply(m, foe, 2, true, 0.8)
	if f.has("heal_allies"):
		var got := me.heal(float(f["heal_allies"]))
		HD2DFx.text(fx_root, hero.global_position + Vector3(0, hero.tall - 0.07, 0), "+%d" % got, Color(0.6, 1, 0.7))
		hero_hp_changed.emit(me.hp, me.max_hp())


# --- dodge and being hit -------------------------------------------------------------------------------------

func dodge(input: Vector2 = Vector2.ZERO) -> void:
	if casting or _dodge_t > 0.0 or (airborne() and _air_dodged):
		return
	var dir := Vector3(input.x, 0, input.y)
	if dir.length() < 0.2:
		dir = -_facing_dir()
	dir = dir.normalized()
	if not HD2DFoe.land_ok(world, hero.global_position + dir * 3.0):
		dir = -dir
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
		if DODGE_TIME - _dodge_t <= PERFECT:
			_perfect()
		return
	var w := float(_ward.get(me, 0.0))
	var taken := maxi(1, int(round(dmg * (1.0 - w))))
	if w > 0.0:
		_ward[me] = maxf(0.0, w - 0.12)
	me.hp = maxi(0, me.hp - taken)
	hero_hp_changed.emit(me.hp, me.max_hp())
	HD2DFx.text(fx_root, hero.global_position + Vector3(0, hero.tall + 0.12, 0), str(taken), Color(1, 0.45, 0.4))
	hero.sprite.mat.set_shader_parameter(&"tint", Color(1.0, 0.55, 0.55))
	var tw := hero.create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(func(): hero.sprite.mat.set_shader_parameter(&"tint", Color(1, 1, 1)))
	var away := _flat(hero.global_position - from.global_position).normalized()
	if HD2DFoe.land_ok(world, hero.global_position + away * 1.2):
		hero.velocity += away * 4.0
	impact.emit(0.5)
	combo = 0
	if _move.is_empty():
		hero.pose("hurt", 0.24)
	if me.hp <= 0:
		me.hp = me.max_hp()  # first pass: no faint yet
		HD2DFx.text(fx_root, hero.global_position + Vector3(0, hero.tall + 0.33, 0), "Back up!", Color(1, 1, 1))
		hero_hp_changed.emit(me.hp, me.max_hp())


func _perfect() -> void:
	perfect_dodges += 1
	perfect_dodge.emit()
	_crit_buff = 1.5
	HD2DFx.text(fx_root, hero.global_position + Vector3(0, hero.tall + 0.23, 0), "Perfect", Color(0.6, 1, 1), 1.3, 0.6, 1.0)
	HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 0.8, 0), Color(0.6, 1, 1, 0.9), 30, 0.14)
	_slowmo(0.3, 0.45)


# --- Divinity ----------------------------------------------------------------------------------------------------

func divinity_open() -> bool:
	return testing or Divinity.unlocked(towers).has(divinity_id)


func divinity_ready() -> bool:
	return light.full() and divinity_open()


func divinity_def() -> Dictionary:
	return Divinity.get_def(divinity_id)


func cast_divinity() -> bool:
	if casting:
		return false
	if not divinity_ready():
		HD2DFx.text(fx_root, hero.global_position + Vector3(0, hero.tall + 0.12, 0),
			"Light %d%%" % int(100.0 * light.ratio()) if divinity_open() else "Clear its tower first", Color(0.85, 0.85, 1.0), 0.9)
		return false
	_cast.call_deferred()
	return true


func _cast() -> void:
	casting = true
	_queue.clear()
	_move = {}
	var def := divinity_def()
	var kind := String(def.get("kind", "damage"))
	var dv: Dictionary = moves.get("divinity", {})
	var c := Color(String(def.get("color", "#ffe27a")))
	var positions := {me: hero.global_position}
	var units: Array = [me]
	for f: HD2DFoe in live_foes():
		positions[f.unit] = f.global_position
		units.append(f.unit)
	for pf: HD2DFollower in party:
		positions[_party_units[pf]] = pf.global_position
		units.append(_party_units[pf])
	var targets := Divinity.targets(def, "action", me, units, {"positions": positions, "origin": hero.global_position})
	divinity_started.emit(def, targets.size())
	for f: HD2DFoe in live_foes():
		f.set_physics_process(false)
	hero.velocity = Vector3(0, 7.0, 0)
	HD2DFx.text(fx_root, hero.global_position + Vector3(0, hero.tall + 0.73, 0), String(def.get("name", "Divinity")), c, 2.0, 1.2, 2.4)
	HD2DFx.puff(fx_root, hero.global_position + Vector3(0, 1.0, 0), c, 60, 0.2)
	await get_tree().create_timer(0.7, false).timeout
	var i := 0
	for u: CombatUnit in targets:
		_pillar(positions[u], c)
		i += 1
		if i % 3 == 0:
			await get_tree().create_timer(0.03, false).timeout
	_ring_wave(hero.global_position, float(def.get("radius", 12.0)), c)
	await get_tree().create_timer(0.45, false).timeout
	for f: HD2DFoe in live_foes():
		f.set_physics_process(true)
	var healed := 0
	for u: CombatUnit in targets:
		match kind:
			"damage":
				var f := u.extra.get("node") as HD2DFoe
				if f and f.state != &"gone":
					var m := def.duplicate()
					m["kind"] = "spirit"
					var r := CombatResolve.hit(m, me, u, {"mode": "action", "power_scale": float(dv.get("power_scale", 2.6))})
					u.hp = maxi(0, u.hp - r.amount)
					f.react({"amount": r.amount, "launch": float(dv.get("launch", 3.0)), "knock": 0.6, "ko": not u.alive()}, hero.global_position)
					HD2DFx.text(fx_root, f.global_position + Vector3(0, f.tall + 0.46, 0), str(r.amount), Color(1, 0.95, 0.7), 1.2)
					hits += 1
			"heal":
				var got := u.heal(float(def.get("heal", 0.3)))
				healed += got
				HD2DFx.text(fx_root, positions[u] + Vector3(0, 1.6 * up, 0), "+%d" % got, Color(0.6, 1, 0.7))
			"buff":
				var b: Dictionary = def.get("buff", {})
				for st in b:
					if st != "turns":
						u.add_buff(String(st), float(b[st]), int(b.get("turns", 3)))
				HD2DFx.text(fx_root, positions[u] + Vector3(0, 1.6 * up, 0), "Power up", Color(0.75, 1, 0.6))
	divinity_hits = targets.size()
	divinity_healed = healed
	light.spend()
	hero_hp_changed.emit(me.hp, me.max_hp())
	impact.emit(1.4)
	_hitstop(0.14)
	divinity_cast.emit({"def": def, "count": targets.size(), "healed": healed})
	await get_tree().create_timer(0.6, false).timeout
	casting = false


# --- the Popples out with you join any fight ---------------------------------------------------------------------

func _party_fight(delta: float) -> void:
	var fighting := in_fight() and not casting
	for f: HD2DFollower in party:
		var u: CombatUnit = _party_units[f]
		u.extra["node"] = f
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
		var near := 1.0 + t.girth + f.sprite.girth()
		if to.length() > near + 0.1:
			var step := to.normalized() * minf(to.length() - near, 6.5 * delta)
			f.global_position = Vector3(f.global_position.x + step.x, lerpf(f.global_position.y, t.ground_y, 0.3), f.global_position.z + step.z)
			f.facing = HD2DHero.dir8(Vector2(to.x, to.z))
			f.sprite.play(f.move_anim, f.facing)
		elif cd <= 0.0:
			f.facing = HD2DHero.dir8(Vector2(to.x, to.z))
			f.sprite.play("attack", f.facing, true)
			var nip := CombatSkills.get_skill("nip")
			nip["knock"] = 0.3
			_apply(nip, t, 0, false, 0.3, u)
			popple_hits += 1
			cd = 1.25
		_party_cd[f] = cd
		_make_room(f, delta)


## The set's Popples are nearly twice as wide as before: they spread out so they do not stand on each other or in
## front of the hero (nothing changes for the older sheets).
func _make_room(f: HD2DFollower, delta: float) -> void:
	if not HD2DSprites.in_set(f.sprite):
		return
	var push := Vector3.ZERO
	for o: Node3D in party + [hero]:
		if o == f:
			continue
		var v := _flat(f.global_position - o.global_position)
		var room := 0.95 + f.sprite.girth() if o == hero else 1.25
		if v.length() < room:
			var way := v.normalized() if v.length() > 0.05 else Vector3(-1.0 if f.slot % 2 == 0 else 1.0, 0, 0.2)
			if o == hero and way.z > 0.4:  # in front of the hero: out to the side it leans to
				way = Vector3(signf(way.x) if absf(way.x) > 0.1 else (-1.0 if f.slot % 2 == 0 else 1.0), 0, 0.25).normalized()
			push += way * (room - v.length())
	if push.length() > 0.02:
		var next := f.global_position + push.limit_length(1.0) * 6.0 * delta
		if HD2DFoe.land_ok(world, next):
			f.global_position = next


func _nearest_foe(p: Vector3, r: float) -> HD2DFoe:
	var best: HD2DFoe = null
	var bd := r
	for f: HD2DFoe in live_foes():
		var d := f.global_position.distance_to(p)
		if d < bd:
			bd = d
			best = f
	return best


func _node_of(u: CombatUnit) -> Node3D:
	return u.extra.get("node") as Node3D


# --- tokens (foes take turns to attack, so a pack reads) and hooks the foes call -----------------------------------

func take_token(f: HD2DFoe) -> bool:
	if casting or _holders.size() >= 2:
		return false
	_holders.append(f)
	return true


func give_token(f: HD2DFoe) -> void:
	_holders.erase(f)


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


func _fx_mat(c: Color, add := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = c
	return m


func _beam(from: Vector3, dir: Vector3, length: float, c: Color, life := 0.16) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.12, 0.12, length)
	mi.mesh = b
	var m := _fx_mat(Color(c.r, c.g, c.b, 0.9))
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
		var col := c.lerp(Color.WHITE, 0.65) if layer == 0 else c
		var m := _fx_mat(Color(col.r, col.g, col.b, 0.0), layer == 1)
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
	var m := _fx_mat(Color(c.r, c.g, c.b, 0.9))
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


## Extra room between the hero and a foe because their drawings are wider than the ones the fight was tuned for.
func _contact(f: HD2DFoe) -> float:
	return hero.girth + f.girth


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
