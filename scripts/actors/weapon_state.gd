class_name WeaponState
extends Node
## v0.6.2 class weapons: the live side of a hero who wears a weapon set (SpriteSet.weapon, tools/gen_weapon_sets.py).
## A child of the Hero (name "WeaponState"); hero.gd calls it from a few marked `# v0.6.2 class weapons` blocks:
##   * setup()            kit = WeaponState.attach(self, kit)      the weapon's chain (data/action_kits.json through
##                        WeaponSets) instead of the class kit; without a weapon set the hero keeps today's kit
##   * _idle()            play_idle(sprite, dir)                   `ready` while armed, the sheathe while it plays
##   * _start_attack()    intercept_attack()                       sheathed: play `draw` first (about 0.2 s), then
##                                                                  the attack starts on the draw's last frame
##   * _start_kit_attack  a step with "trail": false skips the sword trail (data only, no call)
##   * _update_kit_attack kit_step(...)                            the weapon step's own hit / shot / whistle / fx
##                                                                  (returns true = the sword arc VFX is skipped)
## Everything else is read by polling the hero's action_state() after the hero's own physics step (this node is a
## child, so it runs right after it in the same frame).
##
## Sheathed / armed: idle / walk / run show the weapon on the back (the set's move sheet). The first attack press
## draws it (`draw`), then `ready` replaces idle while armed. An attack, a skill, a dash or a guard keeps the hero
## armed (a skill arms at once: its pose already shows the weapon in hand). After SHEATHE_AFTER seconds with no attack,
## skill or hit the hero plays `draw` backwards and is sheathed again. A roll keeps the state; mounting sheathes.
## A set with no `draw` row arms at once; a set with no `ready` row keeps idle. No save data: it starts sheathed.

const SHEATHE_AFTER := 4.0
const DRAW_TIME := 0.2  ## seconds from the draw's first frame to its last (the attack cancels in there)
const ARMING := ["attack", "dash", "cast", "guard", "pose"]

var hero: Node2D
var weapon := ""  ## the hero's weapon set ("" = none: every call here is a no-op and hero.gd runs as before)
var armed := false
var drawing := false
var sheathing := false
var _quiet := 0.0
var _draw_attack := false
var _draw_t0 := 0.0
var _ev_key := -99.0  ## hero._kit_t0 of the chain step the per-step events below belong to
var _ev_done: Dictionary = {}
var _released := false
var _held := 0.0


## Called from Hero.setup(): make sure the node exists and return the action kit the hero should fight with.
static func attach(h: Node2D, kit: Dictionary) -> Dictionary:
	var me := h.get_node_or_null(^"WeaponState") as WeaponState
	if me == null:
		me = WeaponState.new()
		me.name = "WeaponState"
		me.hero = h
		h.add_child(me)
	h.set("_wstate", me)
	return me.sync_kit(kit)


## HeroLook: the visual may change after setup (look tier, class): re-pick the kit when the weapon changed.
static func resync(h: Node2D) -> void:
	var me := h.get_node_or_null(^"WeaponState") as WeaponState
	if me == null:
		return
	var sv: SpriteSet = h.get("visual")
	var w := sv.weapon if sv != null else ""
	if w == me.weapon:
		return
	var g := h.get_node_or_null(^"/root/Game")
	var cd: ClassData = g.call("class_data") if g != null else null
	if cd != null:
		h.set("attack_style", cd.attack_style)
	var base := ActionKit.kit_for(String(g.get("hero_class")) if g != null else "", String(h.get("attack_style")))
	var k := me.sync_kit(base)
	h.set("kit", k)
	var buf: Variant = h.get("_abuf")
	if buf is ActionKit.Buffer:
		(buf as ActionKit.Buffer).window = ActionKit.num(k, "buffer", 0.2)


## The kit for the hero's current visual. No weapon set: `kit` as given, except that a v0.6.2 weapon chain picked by
## class id (sword_master_spear, beast_tamer ... share their key with the class) goes back to default_slash, so a
## class whose set is missing fights exactly as before.
func sync_kit(kit: Dictionary) -> Dictionary:
	var sv: SpriteSet = hero.get("visual") if hero != null else null
	var w := sv.weapon if sv != null else ""
	if w != weapon:
		weapon = w
		armed = false
		drawing = false
		sheathing = false
		_quiet = 0.0
	if weapon == "":
		if WeaponSets.is_weapon_kit(kit):
			return ActionKit.data().get(ActionKit.DEFAULT_KIT, {})
		return kit
	var wk := WeaponSets.kit(weapon)
	if wk.is_empty():
		return kit
	if String(wk.get("style", "")) == "orb":
		hero.set("attack_style", "orb")  # the staff: the hero's own orb attack, untouched
		return {}
	return wk


func _spr() -> AnimatedSprite2D:
	return hero.get("_sprite") as AnimatedSprite2D


func _has(spr: AnimatedSprite2D, base: String, d: String) -> Array:
	if spr == null or spr.sprite_frames == null:
		return ["", false]
	return SheetLoader.resolve(spr.sprite_frames, spr.get_meta(&"mirror", {}), base, d)


## Hero._idle(): true when this node played the idle (ready while armed, the sheathe while it runs).
func play_idle(spr: AnimatedSprite2D, d: String) -> bool:
	if weapon == "":
		return false
	if drawing:
		return true
	if sheathing:
		if String(spr.animation).begins_with("draw_") and spr.is_playing():
			return true
		sheathing = false
	if armed:
		return SheetLoader.play_dir(spr, ["ready"], d)
	return false


## Hero._start_attack(): true when the attack waits for the draw (sheathed, the set has a draw row).
func intercept_attack() -> bool:
	if weapon == "" or armed or String(hero.get("mount_id")) != "":
		return false
	if drawing:
		_draw_attack = true
		return true
	var inp: Vector2 = hero.get("input_dir")
	if inp.length() > 0.2:
		hero.set("facing", inp.normalized())
		if absf(inp.x) > 0.1:
			hero.set("hface", -1 if inp.x < 0.0 else 1)
	var d := String(hero.call("_dir"))
	var spr := _spr()
	var r := _has(spr, "draw", d)
	if String(r[0]) == "":
		armed = true  # no draw art: armed at once, the attack goes ahead
		return false
	var sf := spr.sprite_frames
	var n := sf.get_frame_count(StringName(r[0]))
	var fps := maxf(1.0, sf.get_animation_speed(StringName(r[0])))
	hero.set("_state", "pose")
	hero.set("_state_t", 0.0)
	hero.set("_pose_len", DRAW_TIME)
	hero.set("velocity", Vector2.ZERO)
	SheetLoader.play_dir(spr, ["draw"], d, true)
	spr.speed_scale = maxf(1.0, (maxf(1.0, n - 1.0) / fps) / DRAW_TIME)
	drawing = true
	sheathing = false
	_draw_attack = true
	_draw_t0 = float(hero.get("_now"))
	return true


func _physics_process(delta: float) -> void:
	if hero == null or weapon == "":
		return
	var st := String(hero.call("action_state"))
	if String(hero.get("mount_id")) != "":
		armed = false
		drawing = false
		sheathing = false
		return
	if drawing:
		if st == "pose":
			return
		drawing = false
		if st != "move":
			return  # knocked out of the draw (hurt): still sheathed
		armed = true
		_quiet = 0.0
		if _draw_attack:
			_draw_attack = false
			# a press made during the draw (the hero buffered it in _buf_attack) chains into the next step
			var again := float(hero.get("_buf_attack")) >= _draw_t0
			hero.set("_buf_attack", -1.0)
			hero.call("_start_attack")
			var buf: Variant = hero.get("_abuf")
			if again and buf is ActionKit.Buffer:
				(buf as ActionKit.Buffer).press(float(hero.get("_now")))
		return
	# a bow kit: holding J is the aim (the next press starts it), never the generic charged spin
	if _has_aim() and Input.is_action_pressed(&"attack"):
		hero.set("_held_attack", -1.0)
	if st in ARMING:
		armed = true
		sheathing = false
		_quiet = 0.0
	elif st == "hurt":
		_quiet = 0.0
	elif st == "move" and armed:
		_quiet += delta
		if _quiet >= SHEATHE_AFTER:
			_sheathe()


func _has_aim() -> bool:
	for s in (hero.get("kit") as Dictionary).get("steps", []):
		if s is Dictionary and String((s as Dictionary).get("w", "")) == "aim":
			return true
	return false


func _sheathe() -> void:
	armed = false
	_quiet = 0.0
	var spr := _spr()
	if spr == null or not String(spr.animation).begins_with("ready_"):
		return  # walking or running: the move rows already show the weapon on the back
	var r := _has(spr, "draw", String(hero.call("_dir")))
	if String(r[0]) == "":
		hero.call("_idle")
		return
	spr.flip_h = bool(r[1])
	spr.speed_scale = 1.0
	spr.play_backwards(StringName(r[0]))
	sheathing = true


## The frames a weapon step acts on: w_frames, else the sheet's release_frame (arrow) or hit_frame, then +1.
func _w_frames(st: Dictionary, spr: AnimatedSprite2D, w: String) -> Array:
	var wf: Variant = st.get("w_frames")
	if wf is Array and (wf as Array).size() >= 1:
		return [int(wf[0]), int(wf[-1])]
	var f := int(SheetLoader.event(spr, "release_frame" if w == "arrow" else "hit_frame", 2))
	return [f, f + 1]


## Hero._update_kit_attack(), every frame of a chain step: the weapon step's own work. Returns true for a weapon step
## (the hero then skips its sword arc sprite), false for a plain kit step (sword_master_sword, default_slash).
func kit_step(st: Dictionary, fi: int, delta: float) -> bool:
	var w := String(st.get("w", ""))
	if weapon == "" or w == "":
		return false
	var key := float(hero.get("_kit_t0"))
	if not is_equal_approx(key, _ev_key):
		_ev_key = key
		_ev_done = {}
		_released = false
		_held = 0.0
	var spr := _spr()
	var fr := _w_frames(st, spr, w)
	var dir: Vector2 = hero.get("_swing_dir")
	var g := Vector2(dir.x, dir.y * 0.85)
	var feel: Dictionary = hero.get("_hit_feel")
	var mult := float(feel.get("power", st.get("power", 1.0)))
	var fx := String(st.get("fx", ""))
	if fx != "" and fi >= int(fr[0]) - 1 and not _ev_done.has("fx"):
		_ev_done["fx"] = true
		SkillFX.spawn(hero.get_parent(), fx, hero.global_position + g * 6.0 + Vector2(0, -20) * _body_k(), {"dir": g, "r0": 6.0,
			"r1": float(st.get("fx_r1", 40.0)), "life": 0.22})
	match w:
		"line":
			if fi >= int(fr[0]) and fi <= int(fr[1]):
				var ln := float(st.get("line_px", 40.0))
				var r := float(st.get("line_r", 8.0))
				var n := maxi(2, int(ceil(ln / (r * 1.5))))
				for k in range(1, n + 1):
					hero.call("hit_area", hero.global_position + g * (ln * float(k) / float(n)), r * 1.3, r, hero.get("attack_move"), "slash", mult)
		"arrow":
			if fi >= int(fr[0]) and not _ev_done.has("shot"):
				_ev_done["shot"] = true
				_shoot(st, dir, mult)
		"whistle":
			if fi >= int(fr[0]) and not _ev_done.has("whistle"):
				_ev_done["whistle"] = true
				_whistle(st, dir)
		"aim":
			_aim(st, spr, delta)
	return true


## Bow: hold J to stay on the sheet's hold frames; letting go (or a tap) fires the next chain step.
func _aim(_st: Dictionary, spr: AnimatedSprite2D, delta: float) -> void:
	if _released:
		return
	var held := Input.is_action_pressed(&"attack") and not bool(hero.get("input_locked"))
	if not held:
		_released = true
		var buf: Variant = hero.get("_abuf")
		if buf is ActionKit.Buffer:
			(buf as ActionKit.Buffer).press(float(hero.get("_now")))
		return
	hero.set("_held_attack", -1.0)  # holding to aim is not the charged strike
	_held += delta
	var hold: Variant = SheetLoader.event(spr, "hold_frames", [2, 3])
	var hf: Array = hold if hold is Array and not (hold as Array).is_empty() else [2, 3]
	var tm: Dictionary = hero.get("_tm")
	var rate := float(tm.get("rate", 10.0))
	var ht := float(hf[0]) / rate
	if float(hero.get("_state_t")) >= ht:
		hero.set("_state_t", ht)
		hero.set("_kit_t0", float(hero.get("_now")) - ht)
		_ev_key = float(hero.get("_kit_t0"))
		spr.frame = int(hf[int(_held * rate * 0.5) % hf.size()])


func _shoot(st: Dictionary, dir: Vector2, mult: float) -> void:
	var a := WeaponArrow.new()
	var d := dir.normalized() if dir != Vector2.ZERO else Vector2.RIGHT
	var k := _body_k()  # v0.6.3 race sprites: the bow grip of a taller final race body (1.0 otherwise)
	a.setup(hero, hero.global_position + Vector2(d.x * 10.0, d.y * 6.0) * k, d, float(st.get("arrow_speed", 330.0)),
		float(st.get("arrow_range", 190.0)), mult)
	a.z *= k
	if k != 1.0:
		var aim := aim_drop(hero, a.position, d)
		a.z_to = aim[0]
		a.z_dist = aim[1]
	(FX.overlay if is_instance_valid(FX.overlay) else hero.get_parent()).add_child(a)
	SkillFX.spawn(hero.get_parent(), "bow_release", hero.global_position + Vector2(d.x * 8.0 * k, d.y * 6.0 - 20.0 * k), {"dir": d, "life": 0.18, "r1": 26.0})


## v0.6.3 race sprites: [z at the target's body centre, ground distance to it] for a projectile leaving `from` along
## `dir` (the nearest foe ahead within 220 px), or [-1, 1] (keep the launch height) when there is none.
static func aim_drop(h: Node2D, from: Vector2, dir: Vector2) -> Array:
	var t: Node2D = h.call("nearest_enemy", 220.0, dir) if h.has_method(&"nearest_enemy") else null
	if t == null or (t.global_position - from).normalized().dot(dir.normalized()) < 0.35:
		return [-1.0, 1.0]
	var p: Variant = t.get("popple")
	var th := 16.0
	if p is Popple and (p as Popple).species != null:
		th = float((p as Popple).species.height_px)
	return [th * 0.5, maxf(1.0, from.distance_to(t.global_position))]


## v0.6.3 race sprites: HeroVisual.body_scale of the hero's set (1.0 for every set but final race art).
func _body_k() -> float:
	return HeroVisual.body_scale(hero.get("visual") as SpriteSet)


## Beast Tamer: the whistle sends the party Popples at the target (the companion attack call World.pets_attack
## uses: Companion.command_attack, with its bond refusals).
func _whistle(st: Dictionary, dir: Vector2) -> void:
	var reach := float(st.get("whistle_reach", 200.0))
	var tgt: Node2D = hero.call("_assist_target", dir)
	if tgt == null:
		tgt = hero.call("nearest_enemy", reach, dir)
	SkillFX.spawn(hero.get_parent(), "ring", hero.global_position + Vector2(0, -2), {"life": 0.45, "r0": 4.0, "r1": 24.0, "color": Color("98e070")})
	SkillFX.spawn(hero.get_parent(), "bond_stack", hero.global_position + Vector2(0, -34) * _body_k(), {"life": 0.5, "count": 1, "r1": 8.0})
	var w := hero.get_tree().current_scene
	if w == null:
		return
	var comps: Variant = w.get("companions")
	if tgt == null or not (comps is Array):
		if w.has_method(&"pets_attack"):
			w.call(&"pets_attack")
		return
	var side := -1 if hero.global_position.x < tgt.global_position.x else 1
	var i := 0
	for c in comps:
		if is_instance_valid(c) and (c as Object).has_method(&"command_attack"):
			c.call(&"command_attack", tgt, side if i % 2 == 0 else -side, 0.12 * i)
		i += 1
