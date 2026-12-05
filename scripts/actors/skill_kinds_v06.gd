class_name SkillKindsV06
extends RefCounted
## v0.6 field skill kinds: the seven path / branch skills that used to reuse a v0.2 effect, and the five race
## actives (RaceActions). Hero.cast_skill() sends every kind it does not know here.
## Rules only: shapes come from SkillShapes (pure, unit tested), race numbers from RaceActions, every visual is a
## SkillFX kind (an unknown kind draws nothing, so the effects can land after the rules).
## Also the two race passives that need the field: Lamplight regen and Steady knockback (field_tick).

const KINDS := ["javelin", "thrust", "knife", "twin_spears", "spear_volley", "propel", "iai_draw",
	"race_rally", "race_watch", "race_slip", "race_brace", "race_rekindle"]
const HAND := Vector2(0, -18)  ## where a thrown or thrust weapon leaves the hero, from the feet
const JAVELIN_HALF_W := 10.0
const JAVELIN_FALLOFF := 0.2
const THRUST_HALF_W := 8.0
const VOLLEY_HALF_W := 7.0
const VOLLEY_SPREAD := 0.6  ## radians, the whole fan
const TWIN_ANGLE := 0.18  ## radians each thrust leans off the facing
const TWIN_THRUST_MULT := 0.5
const TWIN_SPIN_MULT := 0.6
const PROPEL_MIN_DOT := 0.45
const PROPEL_EDGE_MULT := 0.5
const IAI_HALF_W := 16.0

static var _hooked := false


## Casts `sd` if its kind is one of KINDS. Returns true when the skill went off (the cooldown then starts).
static func cast(hero: Hero, sd: SkillData) -> bool:
	if hero == null or sd == null:
		return false
	match sd.kind:
		"javelin":
			return _javelin(hero, sd)
		"thrust":
			return _thrust(hero, sd)
		"knife":
			return _knife(hero, sd)
		"twin_spears":
			return _twin_spears(hero, sd)
		"spear_volley":
			return _spear_volley(hero, sd)
		"propel":
			return _propel(hero, sd)
		"iai_draw":
			return _iai_draw(hero, sd)
		"race_rally":
			return _race_rally(hero, sd)
		"race_watch":
			return _race_watch(hero, sd)
		"race_slip":
			return _race_slip(hero, sd)
		"race_brace":
			return _race_brace(hero, sd)
		"race_rekindle":
			return _race_rekindle(hero, sd)
	push_warning("SkillKindsV06: unknown skill kind '%s' (%s)" % [sd.kind, sd.id])
	return false


## Called every frame by Game: race passives that need the field. Lamplight (Popples out regain HP on a timer)
## and the hook that scales knockback on the hero (Steady, Stone Root).
static func field_tick(delta: float) -> void:
	if not _hooked:
		_hooked = true
		Events.player_hurt.connect(_on_player_hurt)
		Events.skill_used.connect(_on_skill_used)
	if Game.in_battle():
		return
	var frac := RaceActions.regen_due(Game.race_data(), Game.race_state, delta)
	if frac > 0.0:
		for p in Game.party.team:
			if not p.is_fainted():
				p.hp = mini(p.max_hp(), p.hp + maxi(1, int(round(p.max_hp() * frac))))


static func _hero() -> Hero:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.get_first_node_in_group(&"player") as Hero if tree else null


## Hero.hurt() has just set the knockback: scale it by the race (Iwabe Steady x0.5, none while braced).
static func _on_player_hurt(_amount: int) -> void:
	var h := _hero()
	if h != null:
		h._knock *= RaceActions.knockback_mult(Game.race_data(), Game.race_state)


## Slipstream with a Water lead: the next Popple command skill costs no cooldown.
static func _on_skill_used(slot: int, _cooldown: float) -> void:
	if not Game.race_state.free_command:
		return
	var sd := Game.skill(slot)
	var h := _hero()
	if sd != null and h != null and sd.kind == "command":
		Game.race_state.free_command = false
		h.skill_cd[slot] = 0.0
		Events.toast.emit("Slipstream: %s is ready again" % sd.display_name)


# ---------- helpers ----------

## The facing as a ground direction and as a screen step (the ground is foreshortened on y).
static func _screen(d: Vector2) -> Vector2:
	return Vector2(d.x, d.y * Hero.DEPTH_SCALE)


## A foe's offset from the hero in ground space.
static func _ground(hero: Hero, en: Node2D) -> Vector2:
	var v := en.global_position - hero.global_position
	return Vector2(v.x, v.y / Hero.DEPTH_SCALE)


static func _foes(hero: Hero) -> Array:
	var out: Array = []
	for e in hero.get_tree().get_nodes_in_group(&"enemies"):
		if e is Node2D and e.has_method("receive_attack"):
			out.append(e)
	return out


## Foes inside a line from the hero along `d`, nearest first: [{foe, dist}].
static func _foes_in_line(hero: Hero, d: Vector2, length: float, half_w: float) -> Array:
	var found: Array = []
	for en in _foes(hero):
		var v := _ground(hero, en)
		if SkillShapes.in_line(v, d, length, half_w):
			found.append({"foe": en, "dist": SkillShapes.along(v, d)})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["dist"] < b["dist"])
	return found


## One hit on one foe, with the Still Water / Still Watch focus bonus (spent by the first hit of a cast).
static func _strike(hero: Hero, en: Node2D, mv: MoveData, fx_kind: String, mult: float = 1.0) -> void:
	var f := Game.focus_mult
	en.receive_attack(mv, hero.stats, Game.hero_level, hero.global_position, fx_kind, mult * f)
	if f != 1.0:
		Game.focus_mult = 1.0
		Events.toast.emit("Critical!")
	Events.shake.emit(CombatTuning.shake("crit" if f != 1.0 else "light"))


static func _fx(hero: Hero, kind: String, pos: Vector2, opts: Dictionary) -> void:
	SkillFX.spawn(hero.get_parent(), kind, pos, opts)


static func _range(sd: SkillData) -> float:
	return sd.range_px * RaceActions.skill_range_mult(Game.race_data(), sd.kind)


static func _after(hero: Hero, t: float, f: Callable) -> void:
	hero.get_tree().create_timer(t, false).timeout.connect(func() -> void:
		if is_instance_valid(hero) and hero._state == "pose":
			f.call())


static func _flash_party(hero: Hero) -> void:
	for c in hero.get_tree().get_nodes_in_group(&"party"):
		if c.has_method("buff_flash"):
			c.buff_flash()


# ---------- path / branch skills ----------

## Javelin Toss: a thrown line that pierces up to `amount` foes, 20% weaker for each one it has passed through.
static func _javelin(hero: Hero, sd: SkillData) -> bool:
	hero._pose(0.3)
	var d := hero.facing8()
	var reach := _range(sd)
	var found := _foes_in_line(hero, d, reach, JAVELIN_HALF_W)
	var n := SkillShapes.pierce_count(found.size(), int(sd.amount))
	var mv := hero._skill_move(sd)
	for i in n:
		_strike(hero, found[i]["foe"], mv, "slash", SkillShapes.pierce_mult(i, JAVELIN_FALLOFF))
	# the javelin stops in the last foe it can pierce, else flies its whole reach
	var flown: float = found[n - 1]["dist"] if n > 0 and n >= int(sd.amount) else reach
	_fx(hero, "javelin", hero.global_position + HAND, {"dir": d, "to": _screen(d) * flown, "life": 0.28, "color": sd.icon_color})
	return true


## Long Reach: a long narrow line hit. The hero does not move.
static func _thrust(hero: Hero, sd: SkillData) -> bool:
	hero._pose(0.26)
	var d := hero.facing8()
	var mv := hero._skill_move(sd)
	for e in _foes_in_line(hero, d, sd.range_px, THRUST_HALF_W):
		_strike(hero, e["foe"], mv, "slash")
	_fx(hero, "spear_thrust", hero.global_position + HAND, {"dir": d, "to": _screen(d) * sd.range_px, "life": 0.2, "color": sd.icon_color})
	return true


## Kunoichi Knife: a fast short throw at the nearest foe in front. It is marked for `duration` s (Popples hit it
## x `amount`) and the Popples out are sent at it.
static func _knife(hero: Hero, sd: SkillData) -> bool:
	hero._pose(0.18)
	var d := hero.facing8()
	var t := hero.nearest_enemy(sd.range_px, d)
	var from := hero.global_position + HAND
	if t == null or not t.has_method("receive_attack"):
		_fx(hero, "knife", from, {"dir": d, "to": _screen(d) * sd.range_px, "life": 0.22, "color": sd.icon_color})
		return true  # thrown and missed: the cooldown still starts
	_fx(hero, "knife", from, {"dir": d, "to": t.global_position + Vector2(0, -8) - from, "life": 0.16, "color": sd.icon_color})
	_strike(hero, t, hero._skill_move(sd), "slash")
	if not is_instance_valid(t):
		return true
	if sd.duration > 0.0 and t.has_method("mark"):
		t.mark(sd.duration, maxf(1.0, sd.amount))
	var side := -1 if hero.global_position.x < t.global_position.x else 1
	var i := 0
	for c in hero.get_tree().get_nodes_in_group(&"party"):
		if c.has_method("command_attack"):
			c.command_attack(t, side if i % 2 == 0 else -side, 0.12 * i)
			i += 1
	return true


## Twin Lumen Spears: a thrust with the left spear, one with the right, then a small spin of both.
static func _twin_spears(hero: Hero, sd: SkillData) -> bool:
	hero._pose(0.52)
	var d := hero.facing8()
	var mv := hero._skill_move(sd)
	var from := hero.global_position + HAND
	_fx(hero, "light_spear", from, {"dir": d, "to": _screen(d) * sd.range_px, "life": 0.32, "color": sd.icon_color, "count": 2})
	var thrust := func(angle: float) -> void:
		var dd := d.rotated(angle)
		for e in _foes_in_line(hero, dd, sd.range_px, THRUST_HALF_W + 2.0):
			_strike(hero, e["foe"], mv, "spark", TWIN_THRUST_MULT)
	thrust.call(-TWIN_ANGLE)
	_after(hero, 0.14, func() -> void: thrust.call(TWIN_ANGLE))
	_after(hero, 0.3, func() -> void:
		hero._hit_done.clear()
		var r := sd.range_px * 0.7
		hero.hit_area(hero.global_position, r, r * 0.7, mv, "spark", TWIN_SPIN_MULT)
		_fx(hero, "ring", hero.global_position, {"life": 0.3, "r0": 8.0, "r1": r + 4.0, "color": sd.icon_color}))
	return true


## Spear Volley: a fan of `amount` light spears. A foe is hit by one spear at most.
static func _spear_volley(hero: Hero, sd: SkillData) -> bool:
	hero._pose(0.3, "cast")
	var d := hero.facing8()
	var reach := _range(sd)
	var n := maxi(1, int(sd.amount))
	var mv := hero._skill_move(sd)
	var hit: Dictionary = {}
	for a in SkillShapes.fan_angles(n, VOLLEY_SPREAD):
		for e in _foes_in_line(hero, d.rotated(a), reach, VOLLEY_HALF_W):
			if not hit.has(e["foe"]):
				hit[e["foe"]] = true
				_strike(hero, e["foe"], mv, "spark")
				break  # a volley spear stops in the first foe it meets
	_fx(hero, "light_spear", hero.global_position + HAND, {"dir": d, "to": _screen(d) * reach, "life": 0.3, "color": sd.icon_color, "count": n})
	return true


## Propulse: a cone push. Knockback as the old wave; damage falls with distance (x0.5 at the edge).
static func _propel(hero: Hero, sd: SkillData) -> bool:
	hero._pose(0.3, "cast")
	var d := hero.facing8()
	var reach := sd.range_px * 1.3
	var mv := hero._skill_move(sd)
	for en in _foes(hero):
		var v := _ground(hero, en)
		if not SkillShapes.in_cone(v, d, reach, PROPEL_MIN_DOT):
			continue
		if sd.power > 0:
			_strike(hero, en, mv, "spark", SkillShapes.cone_falloff(v.length(), reach, PROPEL_EDGE_MULT))
		if is_instance_valid(en) and en.has_method("push"):
			var away: Vector2 = (en.global_position - hero.global_position).normalized()
			en.push((away if away != Vector2.ZERO else _screen(d)) * sd.amount * 4.0)
	_fx(hero, "propel", hero.global_position + Vector2(0, -12), {"dir": d, "to": _screen(d) * reach, "life": 0.35, "r0": 6.0, "r1": reach, "color": sd.icon_color})
	return true


## Shogun Draw: a `duration` s sheathe pose, then one wide line cut. The first foe it reaches takes a critical
## (x `amount`).
static func _iai_draw(hero: Hero, sd: SkillData) -> bool:
	var hold := maxf(0.05, sd.duration)
	hero._pose(hold + 0.3, "idle")
	var d := hero.facing8()
	hero._flash = 0.4
	_after(hero, hold, func() -> void:
		SheetLoader.play_dir(hero._sprite, hero._anim("attack"), hero._dir(), true)
		var mv := hero._skill_move(sd)
		var found := _foes_in_line(hero, d, sd.range_px, IAI_HALF_W)
		for i in found.size():
			_strike(hero, found[i]["foe"], mv, "slash", maxf(1.0, sd.amount) if i == 0 else 1.0)
		if not found.is_empty():
			Events.shake.emit(CombatTuning.shake("crit"))
		_fx(hero, "shogun_draw", hero.global_position + HAND, {"dir": d, "to": _screen(d) * sd.range_px, "life": 0.5, "color": sd.icon_color}))
	return true


# ---------- race actives ----------

## Hunfolk, Hearth Call: Popples regroup on the hero, never refuse and hit x `amount` for `duration` s, +bond.
static func _race_rally(hero: Hero, sd: SkillData) -> bool:
	hero._pose(0.35, "cast")
	var i := 0
	for c in hero.get_tree().get_nodes_in_group(&"party"):
		var cn := c as Node2D
		_fx(hero, "mist", cn.global_position, {"life": 0.4, "color": sd.icon_color})
		cn.global_position = hero.global_position + Vector2(-14 - i * 12, 6 + (i % 2) * 6)
		i += 1
	Game.no_refuse_t = maxf(Game.no_refuse_t, sd.duration)
	Game.pet_buff = maxf(Game.pet_buff, sd.amount)
	Game.pet_buff_t = maxf(Game.pet_buff_t, sd.duration)
	var bond := RaceActions.active_num(Game.race_data(), "bond", 1.0)
	for p in Game.party.team:
		p.add_bond(bond)
	_flash_party(hero)
	_fx(hero, "hearth_ring", hero.global_position, {"life": 0.8, "r0": 8.0, "r1": sd.range_px, "color": sd.icon_color, "follow": hero})
	Events.toast.emit("%s: Popples rally for %d s" % [sd.display_name, int(sd.duration)])
	return true


## Sagiri, Still Watch: a still pose; the nearest foe is marked for `duration` s (Popples hit it x `amount`) and
## the hero's next hit is a critical.
static func _race_watch(hero: Hero, sd: SkillData) -> bool:
	var t := hero.nearest_enemy(sd.range_px, hero.facing8())
	if t == null:
		Events.toast.emit("No wild Popple in sight")
		return false
	hero._pose(0.4, "idle")
	hero._flash = 0.4
	if t.has_method("mark"):
		t.mark(sd.duration, RaceActions.active_num(Game.race_data(), "mark_popple_mult", sd.amount))
	Game.race_state.mark_t = sd.duration
	Game.race_state.mark_id = t.get_instance_id()
	Game.focus_mult = maxf(Game.focus_mult, RaceActions.active_num(Game.race_data(), "crit_mult", 1.5))
	_fx(hero, "heron_mark", t.global_position, {"life": sd.duration, "r1": 10.0, "color": sd.icon_color, "follow": t})
	Events.toast.emit("%s: marked. Your next hit is a critical" % sd.display_name)
	return true


## Rillkin, Slipstream: a short dash through foes with i-frames. With a Water Popple in the lead, the next Popple
## command skill has no cooldown.
static func _race_slip(hero: Hero, sd: SkillData) -> bool:
	var d := hero.facing8()
	hero._start_dash(sd)
	hero._iframes = maxf(hero._iframes, sd.duration + RaceActions.active_num(Game.race_data(), "iframes_extra", 0.2))
	_fx(hero, "slipstream", hero.global_position, {"dir": d, "to": _screen(d) * sd.range_px, "life": 0.4, "color": sd.icon_color})
	var lead := Game.party.lead()
	var want := Elements.from_name(String(RaceActions.active(Game.race).get("free_command_element", "water")))
	if lead != null and lead.species.elements.has(want):
		Game.race_state.free_command = true
		Events.toast.emit("%s: %s is ready. Next Popple command is free" % [sd.display_name, lead.display_name()])
	return true


## Iwabe, Stone Root: a `duration` s brace. Damage taken x `amount`, no knockback.
static func _race_brace(hero: Hero, sd: SkillData) -> bool:
	hero._pose(sd.duration, "idle")
	Game.race_state.brace_t = sd.duration
	var taken := RaceActions.hero_damage_taken_mult(Game.race_data(), Game.race_state)
	if taken >= 1.0:
		taken = sd.amount if sd.amount > 0.0 else 1.0  # another race casting it (tests): the skill's own number
	hero.aura_mult = minf(hero.aura_mult, taken) if hero.aura_t > 0.0 else taken
	hero.aura_t = maxf(hero.aura_t, sd.duration)
	hero._flash = 0.5
	_fx(hero, "stone_brace", hero.global_position, {"life": sd.duration, "r0": 6.0, "r1": sd.range_px * 0.5, "color": sd.icon_color, "follow": hero})
	Events.toast.emit("%s: braced for %.1f s" % [sd.display_name, sd.duration])
	return true


## Yomayu, Rekindle: Popples out heal `amount` of max HP (more at night); the ones under the low-bond line gain bond.
static func _race_rekindle(hero: Hero, sd: SkillData) -> bool:
	hero._pose(0.35, "cast")
	var rd := Game.race_data()
	var frac := RaceActions.rekindle_heal(rd, Game.is_night())
	if frac <= 0.0:
		frac = sd.amount
	var gain := RaceActions.active_num(rd, "low_bond_gain", 3.0)
	for p in Game.party.team:
		p.hp = mini(p.max_hp(), p.hp + int(round(p.max_hp() * frac)))
		if p.bond < Contract.BOND["low"]:
			p.add_bond(gain)
	for c in hero.get_tree().get_nodes_in_group(&"party"):
		_fx(hero, "rekindle", (c as Node2D).global_position, {"life": 0.9, "r0": 4.0, "r1": 16.0, "color": sd.icon_color, "follow": c})
	_flash_party(hero)
	_fx(hero, "ring", hero.global_position, {"life": 0.6, "r0": 8.0, "r1": sd.range_px, "color": sd.icon_color})
	Events.toast.emit("%s: Popples heal %d%%" % [sd.display_name, int(round(frac * 100.0))])
	return true
