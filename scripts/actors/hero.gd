class_name Hero
extends CharacterBody2D
## The player. 8-direction movement on the 3/4 plane, run (Shift), dodge roll (K), attack (J) in all 8 directions,
## three skills (Q / E / F) from the chosen class's data (SkillData; order set in the Popple Scroll).
## v0.3: the class decides the basic attack (slash or orb); the sprite comes from HeroVisual (hero, race, class);
## non-Hunfolk races are a recoloured placeholder with a race name tag. A Resonance accent shows the gear stage.

signal attacked(kind: String)
## v0.6 live combat: a hero hit connected. info = a copy of hit_ctx (see below).
signal landed_hit(target: Node2D, info: Dictionary)

const WALK_SPEED := 75.0
const RUN_SPEED := 158.0  ## v0.2: +32% (Jerome: "I wish the running was a little bit faster"); walk unchanged
const ACCEL := 2200.0  ## px/s^2: full run speed in ~0.07 s
const RUN_ANIM_SCALE := 1.25  ## run cycle plays faster to match the higher speed
const DEPTH_SCALE := 0.85  ## vertical speed on the foreshortened ground plane
const DODGE_DIST := 46.0  ## v0.6 live combat: 34 -> 46 (a roll that actually clears a lunge)
const DODGE_MOVE_TIME := 0.26
const DODGE_IFRAMES := Vector2(0.03, 0.24)
const DODGE_COOLDOWN := 0.5
const RUN_FALLBACK_SPEED_SCALE := 1.7
## Slash hitbox: an ellipse centred SLASH_REACH px out along the facing direction, measured at the enemy's feet.
const SLASH_REACH := 18.0
const SLASH_RX := 24.0
const SLASH_RY := 17.0
const ORB_HEIGHT := 20.0

@export var hero_id: String = "boy"

var facing := Vector2.DOWN
var hface := 1
var input_dir := Vector2.ZERO
var running := false
var max_hp := 60
var hp := 60
var stats: Stats
var attack_move: MoveData
var touch_vector := Vector2.ZERO  ## set by the touch overlay
var input_locked := false  ## menus / contract readout
var skill_cd: Array[float] = [0.0, 0.0, 0.0, 0.0]  ## Q / E / F, then the v0.6.1 dash key (DashSlot.SLOT)

var _sprite: AnimatedSprite2D
var _mat: ShaderMaterial
var _state := "move"  ## move | dodge | attack | hurt | dash | guard | cast
var _state_t := 0.0
var _dodge_dir := Vector2.ZERO
var _dodge_cd := 0.0
var _iframes := 0.0
var _flash := 0.0
var _hit_done: Dictionary = {}
var _orb_spawned := false
var _ghost_t := 0.0
var _knock := Vector2.ZERO
var _regen_t := 0.0
var _was_running := false
var _roll_dust := 0  ## v5 roll: dust on frames 1 and 5
var _run_dust_t := 0.0
var _skill: SkillData
var _dash_dir := Vector2.ZERO
var _guard_fx: SkillFX
var _cast_done := false
var visual: SpriteSet
var attack_style := "slash"  ## the class's basic attack: slash | orb
var aura_t := 0.0  ## Banner Plant / Raft Drop zone: damage taken x aura_mult while > 0
var aura_mult := 1.0
var _pose_len := 0.3
var _accent: ResonanceAccent
var _tag: Label
var _combo := 0  ## v5 boy: slash1 -> slash2 -> rising when J is pressed again soon after a swing
var _combo_t := 0.0  ## time left to chain the next swing
var _slash_vfx := false
var _orb_delay := 0.0  ## throw E/NE/N frame 2 already draws the orb leaving the lantern: hide ours that long
var _queued_attack := false
const COMBO_WINDOW := 0.4

# v0.4a action groundwork: input buffer + combo table (Combo / data/combat_tuning.json)
var combo := Combo.new()
var _now := 0.0
var _pending: Dictionary = {}  ## the combo the newest press completed (consumed by the action it starts)
var _held_attack := -1.0  ## seconds the attack button has been held (-1 = not held)
var _buf_attack := -1.0  ## time of an attack press made during a dodge / hurt (buffered)
var _buf_skill := -1
var _buf_skill_t := -1.0
var _charge_ring: Node2D

# v0.4 mounts (MountRules, Mount): M summons / dismisses, hold M for the wheel
var mount: Mount
var mount_id := ""
var mount_cd := 0.0  ## summon cooldown after a knock-off
var wheel_open := false
var wheel_items: Array = []  ## [{id, ok}]
var wheel_sel := 0
var wheel_sticky := false  ## v0.5 touch: the wheel stays open after M is let go; tap a mount (or M again to close)
var _m_held := -1.0
var _hop := false  ## mounting / dismounting tween running
var _takeoff_pos := Vector2.ZERO
var _told_no_fight := false
var _cam_zoom_tw: Tween

# v0.6 live combat (ActionKit, data/action_kits.json): data-driven chain, cancel windows, buffer, lunge, aim assist
## Set just before each receive_attack call from hit_area and cleared right after: {step: int (1-based chain step,
## 0 = not a chain swing), heavy: bool, launch: bool, knock: float px, stagger: float s, dir: Vector2}.
var hit_ctx: Dictionary = {}
var kit: Dictionary = {}  ## the class's action kit ({} = orb classes: the old attack)
var anim: HeroAnim
var _step_i := -1  ## chain step playing (0-based)
var _step: Dictionary = {}  ## its data
var _tm: Dictionary = {}  ## its timings (ActionKit.timings)
var _kit_t0 := -1.0  ## _now when the step started (a mismatch with _state_t = something else took the state)
var _abuf := ActionKit.Buffer.new(0.2)
var _dbuf := ActionKit.Buffer.new(0.2)
var _swing_dir := Vector2.RIGHT
var _lunge_len := 0.0
var _lunge_done := 0.0
var _hit_feel: Dictionary = {}  ## the feel of the hits hit_area is about to land ({} = plain light hit)
var _heavy_t := 0.0  ## perfect dodge reward: the next swing within this time is a guaranteed heavy hit
var _perfect_done := false
var _dash_tail_cancel := false
# v0.6.2 class weapons
var _wstate: WeaponState  ## sheathed / armed + weapon steps (scripts/actors/weapon_state.gd); no-op without a weapon set
# end v0.6.2 class weapons


func _ready() -> void:
	add_to_group(&"player")
	collision_layer = 2
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(10, 6)
	shape.shape = box
	shape.position = Vector2(0, -3)
	add_child(shape)
	var shadow := Polygon2D.new()
	shadow.name = "Shadow"
	shadow.polygon = _ellipse(8, 3)
	shadow.color = Color(0.1, 0.05, 0.16, 0.35)
	add_child(shadow)
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "Sprite"
	add_child(_sprite)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/shaders/flash.gdshader")
	_sprite.material = _mat
	_charge_ring = Node2D.new()
	_charge_ring.z_index = 20
	_charge_ring.draw.connect(_draw_charge)
	add_child(_charge_ring)
	setup(hero_id)
	anim = HeroAnim.new()
	anim.name = "Anim"
	add_child(anim)
	anim.bind(self, _sprite)


func setup(id: String) -> void:
	hero_id = id
	visual = Game.hero_visual(id)
	if visual:
		HeroVisual.apply_to(_sprite, visual)
	else:
		SheetLoader.apply_to(_sprite, Game.SHEETS[id])
	var cd := Game.class_data()
	attack_style = cd.attack_style if cd else ("slash" if id == "boy" else "orb")
	kit = ActionKit.kit_for(Game.hero_class, attack_style)
	# v0.6.2 class weapons
	kit = WeaponState.attach(self, kit)
	# end v0.6.2 class weapons
	_abuf.window = ActionKit.num(kit, "buffer", 0.2)
	stats = Game.hero_stats()
	attack_move = Game.attack_move()
	max_hp = stats.hp
	hp = max_hp if Game.hero_hp < 0 else clampi(Game.hero_hp, 1, max_hp)
	if _accent == null:
		_accent = ResonanceAccent.new()
		_accent.height = visual.height_px if visual else 44
		add_child(_accent)
	# v0.6.3 race sprites: shadow and accent follow a final race body (HeroVisual.body_scale is 1.0 for any other set)
	var bk := HeroVisual.body_scale(visual)
	($Shadow as Node2D).scale = Vector2(clampf(bk, 0.85, 1.4), clampf(bk, 0.85, 1.2))
	_accent.height = visual.height_px if visual else 44
	# end v0.6.3 race sprites
	_setup_tag()
	_idle()
	HeroLook.attach(self)


## Placeholder race look: a small name tag over non-Hunfolk heroes until their sprites exist.
func _setup_tag() -> void:
	if _tag:
		_tag.queue_free()
		_tag = null
	if Game.race == "hunfolk" or HeroLook.has_trait(self):  # v06: trait art (plumes, tail, moss ...) replaces the tag
		return
	_tag = UITheme.label(Game.race_name(), Game.race_data().tint.lightened(0.35))
	_tag.position = Vector2(-UITheme.text_width(_tag.text) / 2.0, -(visual.height_px if visual else 44) - 10)
	_tag.modulate.a = 0.85
	_tag.z_index = 5
	add_child(_tag)


## Play a gameplay animation through the sprite set's name map (v5 calls "attack" slash1 / cast).
func _anim(name: String) -> Array:
	var n := attack_style if name == "attack" else name
	var out: Array = (visual.anim(n) if visual else [n]).duplicate()
	out.append_array(["attack", "slash1", "throw"])  # any sheet has one of these
	# v0.6.3 race sprites: final race art has no v5 rows behind it: its own first attack row, then ready / idle
	if visual and visual.art_final:
		out.append_array(visual.anim("slash"))
	# end v0.6.3 race sprites
	return out


## Level changed (level-up) or a gear / bond change moved the output: refresh stats and fill HP.
func refresh_stats() -> void:
	stats = Game.hero_stats()
	attack_move = Game.attack_move()
	max_hp = stats.hp
	hp = max_hp


func refresh_stats_if_needed() -> void:
	attack_move = Game.attack_move()
	if Game.hero_stats().hp != max_hp:
		refresh_stats()


static func _ellipse(rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func is_guarding() -> bool:
	return _state == "guard"


func is_invulnerable() -> bool:
	if _state == "guard" or _iframes > 0.0:
		return true
	if _state != "dodge":
		return false
	if _in_perfect_window():
		return false  # v0.6: attackers still call hurt() here, and hurt() turns it into a perfect dodge
	var ifr: Variant = SheetLoader.event(_sprite, "iframes", null)
	if ifr is Array and not (ifr as Array).is_empty():
		var fi := _sprite.frame  # v5 roll: i-frames on frames 1-4 (sheet JSON)
		return fi >= int(ifr[0]) and fi <= int(ifr[-1])
	return _state_t >= DODGE_IFRAMES.x and _state_t <= DODGE_IFRAMES.y


## v0.6 live combat: the first `perfect.window` seconds of a roll (and not already spent on this roll).
func _in_perfect_window() -> bool:
	return _state == "dodge" and not _perfect_done and _state_t <= ActionKit.sub(kit, "perfect", "window", 0.14)


## The hero's action state (move | dodge | attack | hurt | dash | guard | cast | pose), for HeroAnim and tests.
func action_state() -> String:
	return _state


## The chain step playing (1-based) or 0.
func chain_step() -> int:
	return _step_i + 1 if _state == "attack" and _kit_swing() else 0


func read_input() -> Vector2:
	if input_locked:
		return Vector2.ZERO
	var v := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if touch_vector.length() > 0.15:
		v = touch_vector.limit_length(1.0)
	return v


func _physics_process(delta: float) -> void:
	_dodge_cd = maxf(0.0, _dodge_cd - delta)
	_combo_t = maxf(0.0, _combo_t - delta)
	aura_t = maxf(0.0, aura_t - delta)
	_heavy_t = maxf(0.0, _heavy_t - delta)
	_iframes = maxf(0.0, _iframes - delta)
	for i in skill_cd.size():
		skill_cd[i] = maxf(0.0, skill_cd[i] - delta)
	_flash = maxf(0.0, _flash - delta * 7.0)
	_mat.set_shader_parameter(&"flash", _flash)
	# v0.6.3 race sprites: final race art keeps its sheet colours under the mood light (HeroVisual.race_lit_params)
	if visual and visual.art_final and _mat.shader != null and _mat.shader.resource_path.ends_with("lit_sprite.gdshader"):
		var lp := HeroVisual.race_lit_params(get_node_or_null(^"/root/Lighting"))
		for k in lp:
			_mat.set_shader_parameter(k, lp[k])
	# end v0.6.3 race sprites
	_sprite.modulate.a = 0.55 if (_iframes > 0.0 and int(_iframes * 20.0) % 2 == 0) else 1.0
	input_dir = read_input()
	# touch: a full push on the stick runs
	running = (Input.is_action_pressed(&"run") or touch_vector.length() > 0.92) and not input_locked
	_state_t += delta
	_now += delta
	mount_cd = maxf(0.0, mount_cd - delta)
	_update_mount_key(delta)
	if mount_id != "" or _hop or wheel_open:
		_mounted_process(delta)
		return
	_read_combat_presses(delta)
	match _state:
		"move":
			if input_locked:
				_move()
			elif Input.is_action_just_pressed(&"dodge") and _dodge_cd <= 0.0:
				_start_dodge()
			elif Input.is_action_just_pressed(&"attack") or Combo.buffered(_buf_attack, _now):
				_buf_attack = -1.0
				_start_attack()
			elif Input.is_action_just_pressed(&"skill_1"):
				cast_skill(0)
			elif Input.is_action_just_pressed(&"skill_2"):
				cast_skill(1)
			elif Input.is_action_just_pressed(&"skill_3"):
				cast_skill(2)
			elif Input.is_action_just_pressed(DashSlot.ACTION):  # v0.6.1 live-combat: the dash key
				cast_skill(DashSlot.SLOT)
			elif _buf_skill >= 0 and Combo.buffered(_buf_skill_t, _now):
				var bs := _buf_skill
				_buf_skill = -1
				cast_skill(bs)
			else:
				_move()
		"dodge":
			_update_dodge(delta)
		"attack":
			if _kit_swing():
				_update_kit_attack(delta)  # v0.6 live combat: data-driven chain with cancel windows
			else:
				if Input.is_action_just_pressed(&"attack") and attack_style == "slash":
					_queued_attack = true  # buffer the next combo swing
				_update_attack()
				# dodge-cancel the recovery to keep it snappy
				if Input.is_action_just_pressed(&"dodge") and _dodge_cd <= 0.0 and _state_t > 0.18:
					_start_dodge()
		"hurt":
			velocity = _knock
			_knock = _knock.move_toward(Vector2.ZERO, 600.0 * delta)
			move_and_slide()
			if Input.is_action_just_pressed(&"dodge"):
				_dbuf.press(_now)
			if _state_t > 0.18:
				_state = "move"
				_idle()
				if _dbuf.take(_now) and _dodge_cd <= 0.0:
					_start_dodge()  # v0.6: a roll pressed while flinching comes out the moment the flinch ends
		"dash":
			_update_dash(delta)
		"guard":
			velocity = Vector2.ZERO
			if _state_t >= _skill.duration:
				_end_guard()
		"cast":
			velocity = Vector2.ZERO
			_update_cast()
		"pose":
			velocity = Vector2.ZERO
			if _state_t >= _pose_len:
				_state = "move"
				_sprite.speed_scale = 1.0
				_idle()


func _dir() -> String:
	return SheetLoader.dir8(facing)


func _idle() -> void:
	_sprite.speed_scale = 1.0
	# v0.6.2 class weapons
	if _wstate != null and _wstate.play_idle(_sprite, _dir()):
		return
	# end v0.6.2 class weapons
	if not SheetLoader.play_dir(_sprite, ["idle"], _dir()):
		SheetLoader.play_dir(_sprite, ["walk"], _dir())
		_sprite.stop()
		_sprite.frame = 0


func _move() -> void:
	var v := input_dir
	var dt := get_physics_process_delta_time()
	if v.length() > 0.05:
		facing = v.normalized()
		if absf(v.x) > 0.1:
			hface = -1 if v.x < 0 else 1
		var target := Vector2(v.x, v.y * DEPTH_SCALE) * (RUN_SPEED if running else WALK_SPEED)
		velocity = velocity.move_toward(target, ACCEL * dt)
		if running and not _was_running:
			_run_dust_t = 0.0
		_run_dust_t -= dt
		if running and _run_dust_t <= 0.0:
			_run_dust_t = 0.22
			FX.dust_puff(get_parent(), global_position + Vector2(-facing.x * 4.0, 0))
		_sprite.speed_scale = RUN_ANIM_SCALE if running else 1.0
		if running and not SheetLoader.play_dir(_sprite, ["run"], _dir()):
			SheetLoader.play_dir(_sprite, ["walk"], _dir())
			_sprite.speed_scale = RUN_FALLBACK_SPEED_SCALE
		elif not running:
			SheetLoader.play_dir(_sprite, ["walk"], _dir())
	else:
		velocity = velocity.move_toward(Vector2.ZERO, ACCEL * 1.5 * dt)
		if velocity.length() < 20.0:
			velocity = Vector2.ZERO
			_idle()
	_was_running = running and v.length() > 0.05
	move_and_slide()


func _start_dodge() -> void:
	_state = "dodge"
	_state_t = 0.0
	_dodge_dir = (input_dir if input_dir.length() > 0.1 else facing).normalized()
	facing = _dodge_dir
	if absf(facing.x) > 0.1:
		hface = -1 if facing.x < 0 else 1
	_dodge_cd = DODGE_COOLDOWN
	_ghost_t = 0.0
	_perfect_done = false
	_dbuf.clear()
	_abuf.clear()
	_end_swing_fx()
	if anim:
		anim.pulse(0.1, 0.06)
		anim.stretch_along(_dodge_dir, 0.1, 0.14, 0.04)
	_sprite.speed_scale = 1.0
	if not SheetLoader.play_dir(_sprite, _anim("roll") + ["dodge"], _dir(), true):
		_sprite.speed_scale = 2.4
	if SheetLoader.event(_sprite, "iframes", null) == null:
		FX.dust_puff(get_parent(), global_position)
	_roll_dust = 0


func _update_dodge(delta: float) -> void:
	var dist := ActionKit.num(kit, "dodge_px", DODGE_DIST)
	if _state_t < DODGE_MOVE_TIME:
		var k := 1.6 - 1.2 * (_state_t / DODGE_MOVE_TIME)
		velocity = Vector2(_dodge_dir.x, _dodge_dir.y * DEPTH_SCALE) * (dist / DODGE_MOVE_TIME) * k
	else:
		velocity = Vector2.ZERO
	move_and_slide()
	# v0.6: once the roll has travelled, a buffered attack comes straight out of it (Dash Strike if it qualifies)
	if _state_t >= DODGE_MOVE_TIME and not input_locked and (Input.is_action_just_pressed(&"attack") or Combo.buffered(_buf_attack, _now)):
		_buf_attack = -1.0
		_state = "move"
		_sprite.speed_scale = 1.0
		if anim:
			anim.land()
		_start_attack()
		return
	if SheetLoader.event(_sprite, "iframes", null) != null:
		if (_roll_dust == 0 and _sprite.frame >= 1) or (_roll_dust == 1 and _sprite.frame >= 5):
			_roll_dust += 1
			FX.dust_puff(get_parent(), global_position)
	_ghost_t -= delta
	if _ghost_t <= 0.0 and _state_t < DODGE_MOVE_TIME:
		_ghost_t = 0.03  # v0.6: denser afterimages
		FX.afterimage(get_parent(), _sprite, global_position)
	if not _sprite.is_playing() or _state_t >= 0.42:
		_state = "move"
		_sprite.speed_scale = 1.0
		if anim:
			anim.land()
		if _roll_dust == 0:
			FX.dust_puff(get_parent(), global_position)


# ---------- basic attack (8 directions) ----------

## The 8-way unit vector the hero is facing (snapped, so diagonals hit diagonally).
func facing8() -> Vector2:
	var names := ["e", "se", "s", "sw", "w", "nw", "n", "ne"]
	return Vector2.RIGHT.rotated(names.find(_dir()) * PI / 4.0)


func _start_attack(chain := false) -> void:
	if String(_pending.get("id", "")) == "dash_strike":
		_pending = {}
		_dash_strike()
		return
	# v0.6.2 class weapons
	if _wstate != null and _wstate.intercept_attack():
		return
	# end v0.6.2 class weapons
	if not kit.is_empty():
		_start_kit_attack(chain or _combo_t > 0.0)
		return
	_state = "attack"
	_state_t = 0.0
	_hit_done.clear()
	_orb_spawned = false
	velocity = Vector2.ZERO
	if input_dir.length() > 0.2:
		facing = input_dir.normalized()
	if absf(facing.x) > 0.1:
		hface = -1 if facing.x < 0 else 1
	_sprite.speed_scale = 1.0
	_slash_vfx = false
	_queued_attack = false
	# v5 combo: a second / third press inside the window plays slash2, then the rising slash
	_combo = (_combo + 1) % 3 if _combo_t > 0.0 else 0
	var names := _anim("attack")
	if attack_style == "slash" and _combo > 0:
		var extra := _anim("combo2" if _combo == 1 else "combo3")
		if _sprite.sprite_frames.has_animation(StringName(String(extra[0]) + "_e")):
			names = extra
		else:
			_combo = 0
	SheetLoader.play_dir(_sprite, names, _dir(), true)
	if attack_style == "slash" and not _has_vfx_slash():
		var d := facing8()
		SkillFX.spawn(get_parent(), "crescent", global_position + Vector2(d.x * 10.0, d.y * 8.0 - 18.0),
			{"dir": d, "life": 0.22, "r0": 12.0, "r1": 20.0, "color": Color("ffe2a8")})
		_slash_vfx = true
	attacked.emit(attack_style)


## The playing animation's base name ("slash1_e" -> "slash1").
func _anim_base() -> String:
	var a := String(_sprite.animation)
	var i := a.rfind("_")
	return a.substr(0, i) if i > 0 else a


## v5 art: the sword arcs come from vfx-slash (slash1 / slash2 / rising); older art keeps the drawn crescent.
func _has_vfx_slash() -> bool:
	return visual != null and visual.generation == "v5" and _anim_base() in ["slash1", "slash2", "rising"]


func _update_attack() -> void:
	var sf := _sprite.sprite_frames
	var fps := sf.get_animation_speed(_sprite.animation)
	var count := sf.get_frame_count(_sprite.animation)
	var fi := int(_state_t * fps)
	var hf := int(SheetLoader.event(_sprite, "hit_frame", 2))
	if attack_style == "slash" and not _slash_vfx and fi >= hf - 1:
		_slash_vfx = true  # the arc's 5 frames @20 fps peak on the hit frame
		VFX.slash(get_parent(), _anim_base(), global_position, facing8(), _dir(), {"body": HeroVisual.body_scale(visual)})  # v0.6.3 race sprites: "body"
	if attack_style == "slash" and fi >= hf and fi <= hf + 1:
		var d := facing8()
		hit_area(global_position + Vector2(d.x, d.y * DEPTH_SCALE) * SLASH_REACH, SLASH_RX, SLASH_RY, attack_move, "slash")
	var rf := int(SheetLoader.event(_sprite, "release_frame", 3))
	if attack_style == "orb" and fi >= rf and not _orb_spawned:
		_orb_spawned = true
		var d := facing8()
		var orb := Projectile.new()
		orb.setup_orb(global_position + Vector2(d.x * 12.0, d.y * 6.0), d, ORB_HEIGHT, _focused(attack_move), stats, Game.hero_level)
		# v0.6.3 race sprites: the orb leaves the staff head of a taller / smaller final race body
		if visual and visual.art_final:
			orb.z = ORB_HEIGHT * HeroVisual.body_scale(visual)
			orb.position = global_position + Vector2(d.x * 12.0, d.y * 6.0) * HeroVisual.body_scale(visual)
			var aim := WeaponState.aim_drop(self, orb.position, d)
			orb.z_to = aim[0]
			orb.z_dist = aim[1]
		# end v0.6.3 race sprites
		# girl throw: the E / NE / N rows (and their W-side mirrors) draw the orb dot on the release frame
		if _anim_base() == "throw" and _dir() in ["e", "ne", "n", "w", "nw"]:
			orb.hide_t = 1.0 / maxf(1.0, fps)
		(FX.overlay if is_instance_valid(FX.overlay) else get_parent()).add_child(orb)
	if fi >= count:
		_state = "move"
		_combo_t = COMBO_WINDOW
		if _queued_attack:
			_queued_attack = false
			_start_attack()
			return
		_idle()


# ---------- v0.6 live combat: the data-driven chain (ActionKit) ----------

## True while the attack state belongs to a kit chain step (a spin / guard counter that reuses "attack" is not).
func _kit_swing() -> bool:
	return not _step.is_empty() and _kit_t0 >= 0.0 and absf((_now - _kit_t0) - _state_t) < 0.002


func _start_kit_attack(chain_alive: bool) -> void:
	var i := ActionKit.next_step(kit, _step_i, chain_alive)
	var st := ActionKit.step(kit, i)
	var names := _anim(String(st.get("anim", "attack")))
	if not _sprite.sprite_frames.has_animation(StringName(String(names[0]) + "_e")) and i > 0:
		i = 0  # this sheet has no row for the step: start the chain again (as before)
		st = ActionKit.step(kit, 0)
		names = _anim(String(st.get("anim", "attack")))
	_state = "attack"
	_state_t = 0.0
	_kit_t0 = _now
	_step_i = i
	_step = st
	_hit_done.clear()
	_orb_spawned = false
	_queued_attack = false
	_abuf.clear()
	_combo = i
	_combo_t = 0.0
	velocity = Vector2.ZERO
	# re-aim between steps, then the soft aim assist steers the lunge toward the nearest foe in front
	if input_dir.length() > 0.2:
		facing = input_dir.normalized()
	var aim := facing
	var tgt := _assist_target(aim)
	_lunge_len = float(st.get("lunge_px", 0.0))
	if tgt:
		var to := tgt.global_position - global_position
		var deg := ActionKit.sub(kit, "assist", "deg_touch" if Game.wants_touch() else "deg", 25.0)
		aim = ActionKit.assist_dir(aim, to, deg, ActionKit.sub(kit, "assist", "reach", 48.0) + 4.0, ActionKit.sub(kit, "assist", "cone_deg", 70.0))
		_lunge_len = ActionKit.lunge_toward(_lunge_len, Vector2(to.x, to.y / DEPTH_SCALE).length(), ActionKit.sub(kit, "assist", "stop_px", 11.0))
		facing = aim
	_swing_dir = aim.normalized()
	_lunge_done = 0.0
	if absf(facing.x) > 0.1:
		hface = -1 if facing.x < 0 else 1
	_sprite.speed_scale = float(st.get("speed", 1.0))
	_slash_vfx = false
	SheetLoader.play_dir(_sprite, names, _dir(), true)
	var sf := _sprite.sprite_frames
	_tm = ActionKit.timings(st, sf.get_animation_speed(_sprite.animation), sf.get_frame_count(_sprite.animation),
		int(SheetLoader.event(_sprite, "hit_frame", 2)))
	# feel of this step's hits (a perfect dodge makes the next swing a guaranteed heavy hit)
	_hit_feel = {"step": i + 1, "power": float(st.get("power", 1.0)), "heavy": String(st.get("hit_stop", "light")) != "light",
		"launch": bool(st.get("launch", false)), "knock": float(st.get("knock_px", 21.0)), "stagger": float(st.get("stagger", 0.18)),
		"hit_stop": String(st.get("hit_stop", "light")), "kick": float(st.get("kick_px", 0.0))}
	if _heavy_t > 0.0:
		_heavy_t = 0.0
		_hit_feel["power"] = maxf(float(_hit_feel["power"]), ActionKit.sub(kit, "perfect", "power", 1.6))
		_hit_feel["heavy"] = true
		_hit_feel["hit_stop"] = "heavy"
		_hit_feel["kick"] = maxf(float(_hit_feel["kick"]), 3.0)
		_hit_feel["knock"] = maxf(float(_hit_feel["knock"]), 26.0)
		_flash = 0.5
	if anim:
		anim.anticipation()
		anim.stretch_along(_swing_dir, 0.08 + 0.005 * _lunge_len, 0.14, float(st.get("lunge_delay", 0.03)))
		anim.set_swing(_swing_dir, 1.0)
	# v0.6.2 class weapons
	if not bool(st.get("trail", true)):
		attacked.emit(attack_style)
		return
	# end v0.6.2 class weapons
	var arc: Array = st.get("arc", [-1.1, 1.0])
	var swing_time := maxf(0.06, float(_tm["hit_t"]) + 1.0 / float(_tm["rate"]) - float(st.get("lunge_delay", 0.03)))
	SwordTrail.arc(get_parent(), self, Vector2(_swing_dir.x, _swing_dir.y * DEPTH_SCALE), {"a0": float(arc[0]) * float(hface if absf(_swing_dir.x) > 0.3 else 1),
		"a1": float(arc[-1]) * float(hface if absf(_swing_dir.x) > 0.3 else 1), "time": swing_time,
		"delay": maxf(0.0, float(_tm["hit_t"]) - swing_time * 0.6), "radius": 19.0 + i * 1.5, "width": 4.0 + i, "rise": bool(st.get("rise", false))})
	attacked.emit(attack_style)


## The nearest enemy the swing may steer to (group "enemies", inside the assist reach and facing cone), or null.
func _assist_target(aim: Vector2) -> Node2D:
	var reach := ActionKit.sub(kit, "assist", "reach", 48.0)
	var offs: Array = []
	var nodes: Array = []
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Node2D
		if en == null or not en.has_method("receive_attack") or not en.visible:
			continue
		offs.append(en.global_position - global_position)
		nodes.append(en)
	var i := ActionKit.pick_target(aim, offs, reach, ActionKit.sub(kit, "assist", "cone_deg", 70.0))
	return nodes[i] if i >= 0 else null


func _update_kit_attack(delta: float) -> void:
	var t := _state_t
	# input: a press during the swing goes into the expiring buffer
	if not input_locked:
		if Input.is_action_just_pressed(&"attack"):
			_abuf.press(_now)
		if Input.is_action_just_pressed(&"dodge"):
			_dbuf.press(_now)
	# lunge (exact: the per-frame step is the change in the curve, so the total is the table's distance)
	var want := ActionKit.lunge_offset(_step, t) * (_lunge_len / maxf(0.001, float(_step.get("lunge_px", 0.0)))) if float(_step.get("lunge_px", 0.0)) > 0.0 else 0.0
	var stp := want - _lunge_done
	_lunge_done = want
	if stp > 0.0 and delta > 0.0:
		velocity = Vector2(_swing_dir.x, _swing_dir.y * DEPTH_SCALE) * (stp / delta)
		move_and_slide()
	velocity = Vector2.ZERO
	# sword arc sprite and the hit window
	var fi := ActionKit.frame_at(_tm, t)
	var hf := int(_tm["hit_from"])
	# v0.6.2 class weapons
	if _wstate != null and _wstate.kit_step(_step, fi, delta):
		_slash_vfx = true
	# end v0.6.2 class weapons
	if not _slash_vfx and fi >= hf - 1:
		_slash_vfx = true
		if _has_vfx_slash():
			VFX.slash(get_parent(), _anim_base(), global_position, facing8(), _dir(), {"speed": float(_step.get("speed", 1.0)), "body": HeroVisual.body_scale(visual)})  # v0.6.3 race sprites: "body"
		else:
			var d := facing8()
			SkillFX.spawn(get_parent(), "crescent", global_position + Vector2(d.x * 10.0, d.y * 8.0 - 18.0),
				{"dir": d, "life": 0.22, "r0": 12.0, "r1": 20.0, "color": Color("ffe2a8")})
	if ActionKit.in_hit_window(_tm, t):
		var reach := float(_step.get("reach", SLASH_REACH))
		var mult := float(_hit_feel.get("power", 1.0))
		hit_area(global_position + Vector2(_swing_dir.x, _swing_dir.y * DEPTH_SCALE) * reach, float(_step.get("rx", SLASH_RX)),
			float(_step.get("ry", SLASH_RY)), attack_move, "slash", mult)
	if input_locked:
		if t >= float(_tm["length"]):
			_end_kit_attack()
		return
	# cancels, most urgent first: dodge, skill, next chain step, walking out of the recovery
	if ActionKit.can_dodge(_tm, t) and _dbuf.alive(_now) and _dodge_cd <= 0.0:
		_dbuf.clear()
		_start_dodge()
		return
	if ActionKit.can_skill(_tm, t):
		var slot := -1
		for k in 3:
			if Input.is_action_just_pressed(StringName("skill_%d" % (k + 1))):
				slot = k
		if Input.is_action_just_pressed(DashSlot.ACTION):  # v0.6.1: the dash cancels a chain like a skill
			slot = DashSlot.SLOT
		if slot < 0 and _buf_skill >= 0 and Combo.buffered(_buf_skill_t, _now):
			slot = _buf_skill
		if slot >= 0 and Game.skill(slot) != null and skill_cd[slot] <= 0.0:
			_buf_skill = -1
			_end_kit_attack(false)
			cast_skill(slot)
			if _state == "move":
				_idle()
			return
	if float(_tm["chain_t"]) < float(_tm["length"]) and ActionKit.can_chain(_tm, t) and _abuf.alive(_now):
		_start_kit_attack(true)
		return
	if t >= float(_tm["length"]):
		var chain := _abuf.alive(_now)
		_end_kit_attack()
		if chain:
			_start_kit_attack(true)
		return
	if ActionKit.can_move(_tm, t) and input_dir.length() > 0.2:
		_end_kit_attack(false)
		_move()


## Leave the chain step: back to move with the combo window open (the next press continues the chain).
func _end_kit_attack(idle := true) -> void:
	_state = "move"
	_sprite.speed_scale = 1.0
	_combo_t = ActionKit.num(kit, "combo_window", COMBO_WINDOW)
	_step = {}
	_kit_t0 = -1.0
	_hit_feel = {}
	if anim:
		anim.clear_swing()
		anim.settle()
	if idle:
		_idle()


func _end_swing_fx() -> void:
	if anim:
		anim.clear_swing()
	if _state != "attack":
		_step = {}
		_kit_t0 = -1.0
		_hit_feel = {}


## Camera kick along `dir` (combat_cam group when present), else a small extra shake.
func _cam_kick(dir: Vector2, px: float) -> void:
	if px <= 0.0:
		return
	var cam := get_tree().get_first_node_in_group(&"combat_cam")
	if cam and cam.has_method("kick"):
		cam.call("kick", dir, px)
	else:
		Events.shake.emit(px * 0.6)


func _cam_punch(zoom_delta: float, time: float) -> void:
	var cam := get_tree().get_first_node_in_group(&"combat_cam")
	if cam and cam.has_method("punch"):
		cam.call("punch", zoom_delta, time)


## Hits every enemy whose feet are inside the ellipse (cx, rx, ry), once per swing. Returns how many were hit.
func hit_area(center: Vector2, rx: float, ry: float, mv: MoveData, kind: String, mult: float = 1.0) -> int:
	var n := 0
	var f := Game.focus_mult
	var feel := _hit_feel
	var heavy := bool(feel.get("heavy", false))
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Node2D
		if _hit_done.has(en) or not en.has_method("receive_attack"):
			continue
		var d := en.global_position - center
		if (d.x * d.x) / (rx * rx) + (d.y * d.y) / (ry * ry) <= 1.0:
			_hit_done[en] = true
			var push := en.global_position - global_position
			push = push.normalized() if push.length() > 0.5 else facing8()
			# v0.6 live combat: enemies read the swing's feel from hit_ctx inside receive_attack
			hit_ctx = {"step": int(feel.get("step", 0)), "heavy": heavy, "launch": bool(feel.get("launch", false)),
				"knock": float(feel.get("knock", 21.0)), "stagger": float(feel.get("stagger", 0.18)), "dir": push}
			en.receive_attack(mv, stats, Game.hero_level, global_position, kind, mult * f)
			var info := hit_ctx.duplicate()
			hit_ctx = {}
			HitFX.streaks(get_parent(), en.global_position + Vector2(0, -8), push, heavy or f != 1.0)
			_light_hit(en.global_position + Vector2(0, -8), 1.6 if heavy else (1.2 if int(info.get("step", 0)) >= 2 else 1.0))
			landed_hit.emit(en, info)
			n += 1
	# v0.6.1 live-combat: a calm wild Popple can be finished off instead of contracted (WildPopple.finish_off)
	for e in get_tree().get_nodes_in_group(CalmChoice.GROUP):
		var cw := e as Node2D
		if cw == null or _hit_done.has(cw) or not cw.has_method(&"finish_off"):
			continue
		var cd := cw.global_position - center
		if (cd.x * cd.x) / (rx * rx) + (cd.y * cd.y) / (ry * ry) <= 1.0:
			_hit_done[cw] = true
			if cw.call(&"finish_off", global_position):
				n += 1
	if n > 0 and f != 1.0:
		Game.focus_mult = 1.0
		Events.toast.emit("Still Water: critical!")
	if n > 0:
		var stop := "crit" if f != 1.0 else String(feel.get("hit_stop", "light"))
		_hit_stop(stop)
		Events.shake.emit(CombatTuning.shake(stop))
		var kd := _swing_dir if _state == "attack" else (_dash_dir if _state == "dash" else facing8())
		_cam_kick(kd, float(feel.get("kick", 0.0)))
		if heavy:
			_cam_punch(0.04, 0.16)
	return n


## Still Water: a projectile fired now carries the focus bonus (then it is spent).
func _focused(mv: MoveData) -> MoveData:
	if Game.focus_mult == 1.0:
		return mv
	var m := mv.duplicate() as MoveData
	m.power = int(round(m.power * Game.focus_mult))
	Game.focus_mult = 1.0
	return m


# ---------- skills (Q / E / F) ----------

func cast_skill(slot: int) -> void:
	var sd := Game.skill(slot)
	if sd == null or _state != "move" or input_locked or mount_id != "":
		return
	if skill_cd[slot] > 0.0:
		return
	# v0.4a combos: attack x3 then a skill = Finisher (bonus power); a skill right after a dodge = Evasive Cast
	var cid := String(_pending.get("id", ""))
	Game.combo_mult = 1.0
	if cid == "finisher":
		Game.combo_mult = float(_pending["power"])
		_combo_fired(_pending)
	elif cid == "evasive_cast":
		Game.skill_buff = float(_pending.get("buff", 1.25))
		Game.skill_buff_t = float(_pending.get("buff_time", 2.5))
		_combo_fired(_pending)
	_pending = {}
	if input_dir.length() > 0.2:
		facing = input_dir.normalized()
		if absf(facing.x) > 0.1:
			hface = -1 if facing.x < 0 else 1
	var ok := true
	match sd.kind:
		"dash_slash":
			_start_dash(sd)
		"guard":
			_start_guard(sd)
		"shout":
			_shout(sd)
		"ember_orb", "bolt":
			_start_cast(sd)
		"blink":
			ok = _blink(sd)
		"bind":
			ok = _bind(sd)
		"spin_slash":
			_spin(sd)
		# v0.3 placeholder kinds (simple, readable effects; see docs/V03-NUMBERS.md "Class skills")
		"arc":
			_arc(sd)
		"wave":
			_wave(sd)
		"target_strike":
			ok = _target_strike(sd)
		"zone":
			_zone(sd)
		"heal":
			_heal(sd)
		"command":
			ok = _command(sd)
		"dive_shot":
			ok = _dive_shot(sd)
		"focus":
			_focus(sd)
		"weather":
			_weather(sd)
		"covenant_bloom":
			ok = _covenant_bloom(sd)
		_:  # v0.6: the new path / branch kinds and the race actives (scripts/actors/skill_kinds_v06.gd)
			ok = SkillKindsV06.cast(self, sd)
	if ok:
		var cdn := Game.dash_cooldown(sd) if slot == DashSlot.SLOT else Game.skill_cooldown(sd)
		skill_cd[slot] = cdn
		Events.skill_used.emit(slot, cdn)
		Game.on_skill_used(sd)
	if Game.combo_mult != 1.0:
		get_tree().create_timer(0.7).timeout.connect(func() -> void: Game.combo_mult = 1.0)


## The skill's field move with the class output and gear stage-1 bonus baked in (Game.skill_move).
func _skill_move(sd: SkillData) -> MoveData:
	return Game.skill_move(sd)


func _start_dash(sd: SkillData) -> void:
	_skill = sd
	_state = "dash"
	_state_t = 0.0
	_hit_done.clear()
	_dash_dir = facing8()
	_ghost_t = 0.0
	SheetLoader.play_dir(_sprite, _anim("attack"), _dir(), true)
	_sprite.speed_scale = 1.6
	FX.dust_puff(get_parent(), global_position)
	# v0.6 live combat feel: a ribbon rides the blade, the body stretches into the dash, the tail can be cancelled
	var sf := _skill_feel(sd)
	var is_combo := sd.id == &"combo_dash_strike"
	_dash_tail_cancel = bool(sf.get("cancel_tail", is_combo or not kit.is_empty()))
	_hit_feel = {"step": 0, "heavy": is_combo, "hit_stop": "heavy" if is_combo else "light",
		"kick": float(sf.get("kick_px", 2.0 if is_combo else (1.0 if not kit.is_empty() else 0.0))),
		"knock": 24.0, "stagger": 0.25}
	if bool(sf.get("trail", is_combo or not kit.is_empty())):
		SwordTrail.follow(get_parent(), self, Vector2(_dash_dir.x, _dash_dir.y * DEPTH_SCALE), sd.duration + 0.04, {"width": 7.0})
	if anim:
		anim.anticipation()
		anim.stretch_along(_dash_dir, 0.16, sd.duration + 0.06, 0.02)


func _update_dash(delta: float) -> void:
	var sd := _skill
	if _state_t < sd.duration:
		velocity = Vector2(_dash_dir.x, _dash_dir.y * DEPTH_SCALE) * (sd.range_px / sd.duration)
	else:
		velocity = Vector2.ZERO
	move_and_slide()
	hit_area(global_position + Vector2(_dash_dir.x, _dash_dir.y * DEPTH_SCALE) * 10.0, 22.0, 16.0, _skill_move(sd), "slash")
	_ghost_t -= delta
	if _ghost_t <= 0.0 and _state_t < sd.duration:
		_ghost_t = 0.03
		FX.afterimage(get_parent(), _sprite, global_position)
	if _state_t >= sd.duration and _state_t - delta < sd.duration:
		SkillFX.spawn(get_parent(), "crescent", global_position + Vector2(_dash_dir.x * 12.0, _dash_dir.y * 8.0 - 20.0),
			{"dir": _dash_dir.rotated(-0.5), "life": 0.3, "r0": 14.0, "r1": 26.0, "color": sd.icon_color})
		FX.dust_puff(get_parent(), global_position)
		if anim:
			anim.land()
	if _state_t >= sd.duration and _dash_tail_cancel and not input_locked and _dash_cancel():
		return
	if _state_t >= sd.duration + 0.16:
		_state = "move"
		_sprite.speed_scale = 1.0
		_hit_feel = {}
		_idle()


## v0.6 live combat: the dash's recovery tail is a cancel window (attack, dodge, skill or just walking off).
func _dash_cancel() -> bool:
	var atk := Input.is_action_just_pressed(&"attack") or Combo.buffered(_buf_attack, _now)
	var slot := -1
	for k in 3:
		if Input.is_action_just_pressed(StringName("skill_%d" % (k + 1))):
			slot = k
	if slot < 0 and _buf_skill >= 0 and Combo.buffered(_buf_skill_t, _now):
		slot = _buf_skill
	var leave := atk or slot >= 0 or (Input.is_action_just_pressed(&"dodge") and _dodge_cd <= 0.0) or input_dir.length() > 0.2
	if not leave:
		return false
	_state = "move"
	_sprite.speed_scale = 1.0
	_hit_feel = {}
	if Input.is_action_just_pressed(&"dodge") and _dodge_cd <= 0.0:
		_start_dodge()
	elif slot >= 0:
		_buf_skill = -1
		cast_skill(slot)
	elif atk:
		_buf_attack = -1.0
		_start_attack(true)
	else:
		_move()
	return true


## The kit's feel overrides for a skill id ({} if none).
func _skill_feel(sd: SkillData) -> Dictionary:
	if sd == null:
		return {}
	return (kit.get("skills", {}) as Dictionary).get(String(sd.id), {})


func _start_guard(sd: SkillData) -> void:
	_skill = sd
	_state = "guard"
	_state_t = 0.0
	_idle()
	_mat.set_shader_parameter(&"flash", 0.3)
	_guard_fx = SkillFX.spawn(get_parent(), "guard", global_position, {"life": sd.duration, "r1": 15.0, "color": sd.icon_color, "follow": self})


func _end_guard() -> void:
	_state = "move"
	_idle()


## Called by attackers while the guard is up: block it and counter with a tide slash around the hero.
func guard_counter(from: Vector2) -> void:
	var sd := _skill
	_state = "move"
	if is_instance_valid(_guard_fx):
		_guard_fx.queue_free()
	_iframes = 0.35
	facing = (from - global_position).normalized()
	SheetLoader.play_dir(_sprite, _anim("attack"), _dir(), true)
	_hit_done.clear()
	hit_area(global_position, sd.range_px, sd.range_px * 0.7, _skill_move(sd), "water", 1.0)
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.4, "r0": 6.0, "r1": sd.range_px, "color": sd.icon_color})
	SkillFX.spawn(get_parent(), "crescent", global_position + Vector2(facing.x * 10.0, facing.y * 8.0 - 18.0),
		{"dir": facing, "life": 0.25, "r0": 14.0, "r1": 24.0, "color": Color("bfe6ff")})
	FX.hit_sparks(get_parent(), global_position + Vector2(0, -22), "water")
	Events.toast.emit("%s: counter!" % sd.display_name)
	_state = "attack"
	_state_t = 0.25


func _shout(sd: SkillData) -> void:
	Game.pet_buff = sd.amount
	Game.pet_buff_t = sd.duration
	SkillFX.spawn(get_parent(), "banner", global_position, {"life": 1.0, "color": sd.icon_color, "follow": self})
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.5, "r0": 8.0, "r1": 70.0, "color": sd.icon_color})
	for c in get_tree().get_nodes_in_group(&"party"):
		if c.has_method("buff_flash"):
			c.buff_flash()
	Events.toast.emit("%s! Popples hit %d%% harder for %d s" % [sd.display_name, int(round((sd.amount - 1.0) * 100.0)), int(sd.duration)])


func _start_cast(sd: SkillData) -> void:
	_skill = sd
	_state = "cast"
	_state_t = 0.0
	_cast_done = false
	SheetLoader.play_dir(_sprite, _anim("cast"), _dir(), true)
	_sprite.speed_scale = 1.4
	var sf := _skill_feel(sd)  # v0.6: Javelin Toss winds up (squash) and kicks on release
	if anim and sf.has("windup_squash"):
		anim.pulse(float(sf["windup_squash"]), 0.16)


func _update_cast() -> void:
	var sd := _skill
	if not _cast_done and _state_t >= 0.16:
		_cast_done = true
		var d := facing8()
		_cast_release_feel(sd, d)
		var p := Projectile.new()
		if sd.kind == "ember_orb":
			var target := nearest_enemy(sd.range_px + 20.0, d)
			var land: Vector2 = target.global_position if target else global_position + Vector2(d.x, d.y * DEPTH_SCALE) * sd.range_px
			p.setup_ember(global_position + Vector2(d.x * 10.0, d.y * 6.0), ORB_HEIGHT, land, sd.amount, _focused(_skill_move(sd)), stats, Game.hero_level)
		else:
			p.setup_bolt(global_position + Vector2(d.x * 10.0, d.y * 6.0), d, ORB_HEIGHT, _focused(_skill_move(sd)), stats, Game.hero_level)
		(FX.overlay if is_instance_valid(FX.overlay) else get_parent()).add_child(p)
	if _state_t >= 0.36:
		_state = "move"
		_sprite.speed_scale = 1.0
		_idle()


func _cast_release_feel(sd: SkillData, d: Vector2) -> void:
	var sf := _skill_feel(sd)
	if sf.is_empty():
		return
	_cam_kick(d, float(sf.get("kick_px", 0.0)))
	if anim:
		anim.stretch_along(d, 0.14, 0.12, 0.0)


func _blink(sd: SkillData, back := false) -> bool:
	var d := (input_dir if input_dir.length() > 0.2 else facing).normalized()
	if back:
		d = -facing8()
	var step := Vector2(d.x, d.y * DEPTH_SCALE)
	var start := global_position
	var travelled := 0.0
	# walk the line in small steps so the blink never passes through walls
	while travelled < sd.amount:
		var s := minf(4.0, sd.amount - travelled)
		if test_move(global_transform, step * s):
			break
		global_position += step * s
		travelled += s
	if travelled < 4.0:
		return false
	for i in 4:
		SkillFX.spawn(get_parent(), "mist", start.lerp(global_position, i / 3.0), {"life": 0.5 + i * 0.08, "color": sd.icon_color})
	FX.afterimage(get_parent(), _sprite, start)
	_iframes = sd.duration
	_flash = 0.6
	return true


func _bind(sd: SkillData) -> bool:
	var target := nearest_enemy(sd.range_px, facing8())
	if target == null:
		Events.toast.emit("No wild Popple in reach")
		return false
	SkillFX.spawn(get_parent(), "ink_chain", global_position + Vector2(0, -22), {"life": 0.45, "color": sd.icon_color,
		"to": target.global_position + Vector2(0, -6) - (global_position + Vector2(0, -22)), "add": false})
	if target.has_method("root"):
		target.root(sd.duration)
	target.receive_attack(_skill_move(sd), stats, Game.hero_level, global_position, "ink")
	return true


func _spin(sd: SkillData) -> void:
	_state = "attack"
	_state_t = 0.0
	_hit_done.clear()
	SheetLoader.play_dir(_sprite, _anim("attack"), _dir(), true)
	hit_area(global_position, sd.range_px, sd.range_px * 0.7, _skill_move(sd), "slash")
	if sd.duration > 0.0:  # Moth Flare: the burst also roots (blinds) what it hit
		for en in _hit_done:
			if is_instance_valid(en) and en.has_method("root"):
				en.root(sd.duration)
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.35, "r0": 10.0, "r1": sd.range_px + 4.0, "color": sd.icon_color})
	for i in 4:
		var d := Vector2.RIGHT.rotated(i * PI / 2.0)
		SkillFX.spawn(get_parent(), "crescent", global_position + Vector2(0, -16), {"dir": d, "life": 0.25, "r0": 16.0, "r1": 26.0, "color": sd.icon_color})


## The nearest enemy within `reach`, preferring ones roughly in front (within ~70 degrees of `dir`).
func nearest_enemy(reach: float, dir: Vector2 = Vector2.ZERO) -> Node2D:
	var best: Node2D = null
	var bd := 1e9
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Node2D
		var v := en.global_position - global_position
		var d := v.length()
		if d > reach:
			continue
		var score := d
		if dir != Vector2.ZERO and v.normalized().dot(dir) < 0.35:
			score += 200.0
		if score < bd:
			bd = score
			best = en
	return best


# ---------- v0.3 placeholder skill kinds ----------

func _pose(len: float, anim := "attack") -> void:
	_state = "pose"
	_state_t = 0.0
	_pose_len = len
	_hit_done.clear()
	SheetLoader.play_dir(_sprite, _anim(anim), _dir(), true)


func _front(dist: float) -> Vector2:
	var d := facing8()
	return global_position + Vector2(d.x, d.y * DEPTH_SCALE) * dist


## Lotus Cut: a wide 180-degree arc in front.
func _arc(sd: SkillData) -> void:
	_pose(0.3)
	var d := facing8()
	# v0.6 live combat feel (kit "skills"): Drawing Cut steps in, stops heavy and kicks the camera
	var sf := _skill_feel(sd)
	if not sf.is_empty():
		_hit_feel = {"step": 0, "heavy": String(sf.get("hit_stop", "light")) != "light", "hit_stop": String(sf.get("hit_stop", "light")),
			"kick": float(sf.get("kick_px", 0.0)), "knock": 24.0, "stagger": 0.3}
		if float(sf.get("step_px", 0.0)) > 0.0:
			_step_in(Vector2(d.x, d.y * DEPTH_SCALE), float(sf["step_px"]), float(sf.get("step_time", 0.09)))
		if bool(sf.get("trail", false)):
			SwordTrail.arc(get_parent(), self, Vector2(d.x, d.y * DEPTH_SCALE), {"a0": -1.6 * hface, "a1": 1.6 * hface, "time": 0.12, "radius": sd.range_px * 0.75, "width": 6.0})
		if anim:
			anim.anticipation()
			anim.stretch_along(d, 0.14, 0.16, 0.03)
	hit_area(_front(sd.range_px * 0.5), sd.range_px * 1.25, sd.range_px * 0.95, _skill_move(sd), "slash")
	if not sf.is_empty():
		_hit_feel = {}
	for a in [-0.9, 0.0, 0.9]:
		SkillFX.spawn(get_parent(), "crescent", global_position + Vector2(d.x * 12.0, d.y * 8.0 - 18.0),
			{"dir": d.rotated(a), "life": 0.28, "r0": 14.0, "r1": sd.range_px + 4.0, "color": sd.icon_color})


## v0.6: a short step along `v` (already on the ground plane) over `time`, colliding with walls (skill step-ins).
func _step_in(v: Vector2, px: float, time: float) -> void:
	var dir := v.normalized()
	var done := [0.0]
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void:
		if mount_id != "" or _state == "hurt":
			return
		move_and_collide(dir * (x - done[0]))
		done[0] = x, 0.0, px, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## Paper Fan Gust, Palm Wave, Shield Sweep, Rear Up: a cone in front that pushes (and with duration, stuns).
func _wave(sd: SkillData) -> void:
	_pose(0.3)
	var d := facing8()
	var reach := sd.range_px * 1.3
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Node2D
		var v := en.global_position - global_position
		if v.length() <= reach and (v.length() < 8.0 or v.normalized().dot(d) > 0.45) and en.has_method("receive_attack"):
			if sd.power > 0:
				en.receive_attack(_skill_move(sd), stats, Game.hero_level, global_position, "slash", Game.focus_mult)
			if en.has_method("push"):
				en.push(v.normalized() * sd.amount * 4.0)
			if sd.duration > 0.0 and en.has_method("root"):
				en.root(sd.duration)
	for i in 3:
		SkillFX.spawn(get_parent(), "crescent", _front(8.0 + i * reach / 3.0) + Vector2(0, -12), {"dir": d, "life": 0.25 + i * 0.06,
			"r0": 6.0 + i * 5.0, "r1": 14.0 + i * 7.0, "color": sd.icon_color})


## Undertow (pull in + slash), Spotter's Mark (Popples deal +20%), Geyser Palm (launch).
func _target_strike(sd: SkillData) -> bool:
	var t := nearest_enemy(sd.range_px, facing8())
	if t == null:
		Events.toast.emit("No wild Popple in reach")
		return false
	_pose(0.3)
	var away := (t.global_position - global_position).normalized()
	match sd.effect:
		"pull":
			if t.has_method("push"):
				t.push(-away * 320.0)
			SkillFX.spawn(get_parent(), "ink_chain", global_position + Vector2(0, -18), {"life": 0.35, "color": sd.icon_color,
				"to": t.global_position + Vector2(0, -6) - (global_position + Vector2(0, -18)), "add": true})
		"mark":
			if t.has_method("mark"):
				t.mark(sd.duration, sd.amount)
			Events.toast.emit("%s: Popples deal +%d%% to it" % [sd.display_name, int(round((sd.amount - 1.0) * 100.0))])
		"launch":
			if t.has_method("push"):
				t.push(away * sd.amount * 2.0)
			SkillFX.spawn(get_parent(), "burst", t.global_position + Vector2(0, -6), {"life": 0.45, "r0": 4.0, "r1": 22.0, "color": sd.icon_color})
	SkillFX.spawn(get_parent(), "ring", t.global_position, {"life": 0.35, "r0": 4.0, "r1": 16.0, "color": sd.icon_color})
	if sd.power > 0:
		t.receive_attack(_skill_move(sd), stats, Game.hero_level, global_position, "water" if sd.element == Elements.Type.WATER else "slash", Game.focus_mult)
	return true


## Placed zones: Rain Bell, Spring Trap, Plank Wall, Wind-up Helper, Banner Plant, Brush Line, Thousand Charms,
## Thunder Drum, Hang Lantern, Wellspring, Raft Drop (SkillZone does the work).
func _zone(sd: SkillData) -> void:
	_pose(0.25, "cast")
	var at_feet := sd.effect in ["heal", "aura"]
	var z := SkillZone.new()
	z.setup(sd, _skill_move(sd), stats, Game.hero_level, self)
	z.position = global_position if at_feet else _front(maxf(28.0, sd.range_px * 0.9))
	get_parent().add_child(z)


## Mend Song: heal yourself and the Popples out with you.
func _heal(sd: SkillData) -> void:
	_pose(0.35, "cast")
	var n := int(round(max_hp * sd.amount))
	hp = mini(max_hp, hp + n)
	FX.damage_number(get_parent(), global_position + Vector2(0, -46), n, UITheme.HP)
	for p in Game.party.team:
		p.hp = mini(p.max_hp(), p.hp + int(round(p.max_hp() * sd.amount)))
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.6, "r0": 8.0, "r1": sd.range_px, "color": sd.icon_color})
	for c in get_tree().get_nodes_in_group(&"party"):
		if c.has_method("buff_flash"):
			c.buff_flash()
	Events.toast.emit("%s: everyone heals %d%%" % [sd.display_name, int(sd.amount * 100.0)])


## Popple commands: Treat Toss / Koi Banner (no refusals + bond), Call Home (swap the lead), Lantern Procession /
## Tow Line (regroup + heal), Leap Down / Ferry Bell (send the Popples, no refusals), Riptide Pair (arc + send).
func _command(sd: SkillData) -> bool:
	var w := get_tree().current_scene
	match sd.effect:
		"treat":
			Game.no_refuse_t = sd.duration
			for p in Game.party.team:
				p.add_bond(sd.amount)
			for c in get_tree().get_nodes_in_group(&"party"):
				if c.has_method("buff_flash"):
					c.buff_flash()
			Events.toast.emit("%s: Popples listen for %d s (+%d bond)" % [sd.display_name, int(sd.duration), int(sd.amount)])
		"call_home":
			if Game.party.members.size() < 2:
				Events.toast.emit("No other Popple to call in")
				return false
			var out_n := mini(Game.party.members.size(), Party.FOLLOW_MAX)
			var swap_with := out_n if Game.party.members.size() > out_n else 1
			Game.party.swap(0, swap_with)
			var lead := Game.party.lead()
			lead.hp = mini(lead.max_hp(), lead.hp + int(round(lead.max_hp() * sd.amount)))
			if w and w.has_method(&"respawn_companions"):
				w.call(&"respawn_companions")
			Events.toast.emit("%s: %s steps in" % [sd.display_name, lead.display_name()])
		"regroup":
			var i := 0
			for c in get_tree().get_nodes_in_group(&"party"):
				var cn := c as Node2D
				SkillFX.spawn(get_parent(), "mist", cn.global_position, {"life": 0.4, "color": sd.icon_color})
				cn.global_position = global_position + Vector2(-14 - i * 12, 6 + (i % 2) * 6)
				i += 1
			for p in Game.party.team:
				p.hp = mini(p.max_hp(), p.hp + int(round(p.max_hp() * sd.amount)))
				p.add_bond(1.0)
			SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.5, "r0": 6.0, "r1": 40.0, "color": sd.icon_color})
			Events.toast.emit("%s: Popples regroup" % sd.display_name)
		"stack":
			var n := Game.tamer.add(maxi(1, int(sd.amount)), sd.duration if sd.duration > 0.0 else TamerStacks.LIFE)
			for c in get_tree().get_nodes_in_group(&"party"):
				if c.has_method("buff_flash"):
					c.buff_flash()
				SkillFX.spawn(get_parent(), "ring", (c as Node2D).global_position, {"life": 0.4, "r0": 4.0, "r1": 14.0 + n * 2.0, "color": sd.icon_color})
			Events.toast.emit("%s x%d: Popples +%d%% damage" % [sd.display_name, n, int(round((Game.tamer.mult() - 1.0) * 100.0))])
		"pets", "pair":
			if sd.effect == "pair":
				_arc(sd)
			Game.no_refuse_t = maxf(Game.no_refuse_t, 1.0)
			if w and w.has_method(&"pets_attack"):
				w.call(&"pets_attack")
	return true


## v0.4b Covenant Bloom (working name, farm/combat/COMBAT-v0.2.md): the Lv 60 Final Form. A simplified first cut:
## every foe within range_px (about the whole screen) is struck at power x (average party bond / 100 + 0.5), and
## the hero and Popples hit harder (x amount) for `duration` seconds. Locked below the final_form milestone.
func _covenant_bloom(sd: SkillData) -> bool:
	if not CombatTuning.milestone_unlocked("final_form", Game.hero_level):
		Events.toast.emit("Covenant Bloom opens at Lv %d" % int(CombatTuning.milestone("final_form").get("level", 60)))
		return false
	_pose(1.0, "cast")
	_hit_done.clear()
	var bond := ClassRules.avg_bond(Game.party.members)
	var n := hit_area(global_position, sd.range_px, sd.range_px * 0.6, _skill_move(sd), "slash", bond / 100.0 + 0.5)
	Game.skill_buff = maxf(Game.skill_buff, sd.amount)
	Game.skill_buff_t = maxf(Game.skill_buff_t, sd.duration)
	Game.pet_buff = maxf(Game.pet_buff, sd.amount)
	Game.pet_buff_t = maxf(Game.pet_buff_t, sd.duration)
	for c in get_tree().get_nodes_in_group(&"party"):
		var cn := c as Node2D
		SkillFX.spawn(get_parent(), "ring", cn.global_position, {"life": 0.8, "r0": 4.0, "r1": 26.0, "color": sd.icon_color})
		if c.has_method("buff_flash"):
			c.buff_flash()
	for r in [60.0, 150.0, sd.range_px]:
		SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.9, "r0": 8.0, "r1": r, "color": sd.icon_color})
	Events.shake.emit(4.0)
	Events.toast.emit("Covenant Bloom! %d foes struck" % n)
	return true


## Duck Dive: roll back, then a quick shot forward.
func _dive_shot(sd: SkillData) -> bool:
	var fwd := facing8()
	var sd2 := sd.duplicate() as SkillData
	sd2.amount = sd.amount
	if not _blink(sd2, true):
		return false
	facing = fwd
	var p := Projectile.new()
	p.setup_bolt(global_position + Vector2(fwd.x * 10.0, fwd.y * 6.0), fwd, ORB_HEIGHT, _focused(_skill_move(sd)), stats, Game.hero_level)
	(FX.overlay if is_instance_valid(FX.overlay) else get_parent()).add_child(p)
	return true


## Still Water: stand still; the next hit lands at x amount power (a sure critical).
func _focus(sd: SkillData) -> void:
	_pose(0.5, "idle")
	Game.focus_mult = sd.amount
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.6, "r0": 18.0, "r1": 6.0, "color": sd.icon_color})
	_flash = 0.4
	Events.toast.emit("%s: your next hit is a critical" % sd.display_name)


## Rain Dance: Water Popples hit harder, Fire Popples softer, for a while.
func _weather(sd: SkillData) -> void:
	_pose(0.4, "cast")
	Game.weather = sd.effect
	Game.weather_t = sd.duration
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.8, "r0": 10.0, "r1": 120.0, "color": sd.icon_color})
	Events.toast.emit("%s: rain for %d s (Water up, Fire down)" % [sd.display_name, int(sd.duration)])


# ---------- v0.4a combos (Combo, data/combat_tuning.json) ----------

## Feeds this frame's combat presses into the combo buffer; buffers presses made mid-action; tracks the
## attack hold for the charged strike (released after the hold threshold).
func _read_combat_presses(delta: float) -> void:
	if input_locked:
		_held_attack = -1.0
		return
	if not _pending.is_empty() and _now - float(_pending.get("_t", _now)) > 0.6:
		_pending = {}
	if Input.is_action_just_pressed(&"attack"):
		_set_pending(combo.feed("attack", _now))
		if _state != "move" and _state != "attack":
			_buf_attack = _now
		_held_attack = 0.0
	if _held_attack >= 0.0:
		if Input.is_action_pressed(&"attack"):
			_held_attack += delta
		else:
			var p := Combo.charge_power(_held_attack)
			_held_attack = -1.0
			if p > 0.0 and (_state == "move" or _state == "attack"):
				_charged_strike(p)
	if Input.is_action_just_pressed(&"dodge"):
		_set_pending(combo.feed("dodge", _now))
	for i in 4:
		var act := DashSlot.ACTION if i == DashSlot.SLOT else StringName("skill_%d" % (i + 1))
		if Input.is_action_just_pressed(act):
			_set_pending(combo.feed("skill", _now))
			if _state != "move":
				_buf_skill = i
				_buf_skill_t = _now
	_charge_ring.queue_redraw()


func _set_pending(c: Dictionary) -> void:
	if not c.is_empty():
		_pending = c.duplicate()
		_pending["_t"] = _now


func _combo_fired(c: Dictionary) -> void:
	print("[popple] combo %s" % c.get("id", ""))
	Events.combo.emit(String(c.get("id", "")), String(c.get("name", "")))
	Events.shake.emit(CombatTuning.shake("heavy"))


## The class's basic attack power before the output multiplier (Game.skill_move adds output and gear again).
func _base_attack_power() -> int:
	var cd := Game.class_data()
	return cd.attack_move.power if cd and cd.attack_move else 40


## Dodge then attack: a lunging strike at x combo power (reuses the dash slash behaviour).
func _dash_strike() -> void:
	var c: Dictionary = combo.table().filter(func(x: Dictionary) -> bool: return x["id"] == "dash_strike")[0]
	var sd := SkillData.new()
	sd.id = &"combo_dash_strike"
	sd.display_name = String(c["name"])
	sd.kind = "dash_slash"
	sd.duration = 0.14
	sd.range_px = 30.0
	sd.power = int(round(_base_attack_power() * float(c["power"])))
	sd.element = attack_move.element if attack_move else Elements.Type.NEUTRAL
	sd.icon_color = Color("ffe2a8")
	_combo_fired(c)
	_start_dash(sd)


## Hold attack, release: a 360 degree strike (power x charge, radius from the json). Hits every direction.
func _charged_strike(mult: float) -> void:
	var c := Combo.charge()
	var sd := SkillData.new()
	sd.id = &"combo_charged"
	sd.display_name = String(c.get("name", "Charged Strike"))
	sd.kind = "spin_slash"
	sd.range_px = float(c.get("radius", 34))
	sd.power = int(round(_base_attack_power() * mult))
	sd.element = attack_move.element if attack_move else Elements.Type.NEUTRAL
	sd.icon_color = Color("ffd27a")
	_combo_fired({"id": "charged", "name": sd.display_name})
	_end_swing_fx_hurt()
	_hit_feel = {"step": 0, "heavy": true, "hit_stop": "heavy", "kick": 2.0, "knock": 26.0, "stagger": 0.35}
	_spin(sd)
	_hit_feel = {}
	if anim:
		anim.land()
	if not _hit_done.is_empty():
		_hit_stop("heavy")


## Field hit-stop: a short global slow-down (numbers in data/combat_tuning.json "feel").
func _hit_stop(kind: String) -> void:
	var t := CombatTuning.hit_stop(kind)
	if t <= 0.0 or Engine.time_scale < 1.0:
		return
	# v0.6: through HitFX.time_scale (real-time restore, newest request wins, safe if the hero is freed)
	HitFX.time_scale(get_tree(), CombatTuning.feel("hit_stop", "time_scale", 0.05), t)


func _draw_charge() -> void:
	if _held_attack < 0.15 or mount_id != "":
		return
	var c := Combo.charge()
	var k := clampf(_held_attack / float(c.get("full", 0.9)), 0.0, 1.0)
	var ready := _held_attack >= float(c.get("hold", 0.45))
	var col := Color("ffd27a") if ready else Color(1, 1, 1, 0.5)
	_charge_ring.draw_arc(Vector2(0, -2), 12.0, -PI / 2.0, -PI / 2.0 + TAU * k, 24, col, 1.0)
	if ready:
		_charge_ring.draw_arc(Vector2(0, -2), 14.0 + sin(_now * 20.0), 0, TAU, 24, Color(col, 0.4), 0.5)


# ---------- v0.4 mounts ----------

func _world() -> Node:
	return get_tree().current_scene


## World terrain under a point: land, water (open water), bridge (water you can walk over), none (off the map).
func _terrain_raw(p: Vector2) -> String:
	var w := _world()
	return String(w.call(&"terrain_at", p)) if w and w.has_method(&"terrain_at") else "land"


## Walkers see a bridge as land; swimmers see it as water (the canal runs under it).
func _terrain(p: Vector2) -> String:
	var t := _terrain_raw(p)
	if t == "bridge":
		return "water" if mount_id == "whalesy" or (_hop and mount and mount.id == "whalesy") else "land"
	return t


func _mount_ctx() -> Dictionary:
	var w := _world()
	var launch := w != null and w.has_method(&"is_launch") and bool(w.call(&"is_launch", global_position))
	return {"owned": Game.owned_mounts(), "launch": launch, "water": _water_spot() != Vector2.INF}


## A water point to summon Whalesy on: in the facing direction first, then the 8 directions, within ~1.5 tiles.
func _water_spot() -> Vector2:
	for r in [16.0, 28.0, 40.0]:  # facing the water, up to about a tile past the bank
		var p: Vector2 = global_position + facing8() * r
		if _terrain_raw(p) == "water":
			var deeper: Vector2 = p + facing8() * 12.0
			return deeper if _terrain_raw(deeper) == "water" else p
	for i in 8:  # or standing right next to it
		var d := Vector2.RIGHT.rotated(i * PI / 4.0)
		if _terrain_raw(global_position + d * 16.0) == "water":
			return global_position + d * (28.0 if _terrain_raw(global_position + d * 28.0) == "water" else 16.0)
	return Vector2.INF


## A free land point near `from` (for getting off): left of facing, right, behind, then a ring search.
func _land_spot(from: Vector2, reach: float = 20.0) -> Vector2:
	var side := facing8().rotated(-PI / 2.0)
	var dirs: Array = [side, -side, -facing8(), facing8()]
	for i in 8:
		dirs.append(Vector2.RIGHT.rotated(i * PI / 4.0))
	for r in [reach, reach * 1.6, reach * 2.4, reach * 3.5, reach * 5.0]:
		for d in dirs:
			var p: Vector2 = from + d * r
			if _terrain(p) == "land" and not _blocked_at(p):
				return p
	return Vector2.INF


func _blocked_at(p: Vector2) -> bool:
	var q := PhysicsShapeQueryParameters2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(10, 6)
	q.shape = box
	q.transform = Transform2D(0, p + Vector2(0, -3))
	q.collision_mask = 1
	q.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()


func _update_mount_key(delta: float) -> void:
	if input_locked:
		_m_held = -1.0
		return
	var hold := MountRules.num("summon_hold", 0.4)
	if Input.is_action_just_pressed(&"mount"):
		if wheel_open and wheel_sticky:  # v0.5 touch: M again closes the open wheel without summoning
			cancel_wheel()
			_m_held = -1.0
			return
		_m_held = 0.0
	if _m_held < 0.0:
		return
	if Input.is_action_pressed(&"mount"):
		_m_held += delta
		if _m_held >= hold and mount_id == "" and not wheel_open and not _hop:
			_open_wheel()
	else:
		if wheel_open:
			if Layout.touch_ui:
				wheel_sticky = true  # a thumb cannot pick and hold at once: keep it open for a tap
			else:
				_close_wheel(true)
		elif _m_held < hold:
			_tap_mount()
		_m_held = -1.0


func _open_wheel() -> void:
	wheel_items = MountRules.wheel(_mount_ctx())
	if wheel_items.is_empty():
		return
	wheel_open = true
	var pick := MountRules.pick(_mount_ctx())
	wheel_sel = maxi(0, wheel_items.map(func(x: Dictionary) -> String: return x["id"]).find(pick))
	print("[popple] mount wheel open")


func _close_wheel(choose: bool) -> void:
	wheel_open = false
	wheel_sticky = false
	if choose and wheel_sel < wheel_items.size() and bool(wheel_items[wheel_sel]["ok"]):
		summon(String(wheel_items[wheel_sel]["id"]))


## v0.5: a tap or click on a wheel slot summons that mount (if it fits the spot).
func choose_wheel(i: int) -> void:
	if not wheel_open or i < 0 or i >= wheel_items.size():
		return
	wheel_sel = i
	if not bool(wheel_items[i]["ok"]):
		Events.toast.emit("%s needs water nearby" % MountRules.display_name(String(wheel_items[i]["id"])))
		return
	_m_held = -1.0
	_close_wheel(true)


func cancel_wheel() -> void:
	if wheel_open:
		_close_wheel(false)
		print("[popple] mount wheel closed")


func _tap_mount() -> void:
	if _hop:
		return
	if mount_id != "":
		dismount()
	else:
		var id := MountRules.pick(_mount_ctx())
		if id == "":
			Events.toast.emit("No mount Popple yet")
		else:
			summon(id)


## Summon a mount beside the hero and hop on (0.3 s arc to the saddle, then the ridden sheet).
func summon(id: String) -> bool:
	if mount_id != "" or _hop or _state != "move" or input_locked:
		return false
	if mount_cd > 0.0:
		Events.toast.emit("Your mount needs a moment (%d s)" % int(ceil(mount_cd)))
		return false
	if not Game.owned_mounts().has(id):
		return false
	var spot := global_position + facing8().rotated(PI / 2.0) * 14.0
	if id == "whalesy":
		spot = _water_spot()
		if spot == Vector2.INF:
			Events.toast.emit("Whalesy needs water beside you")
			return false
	elif id == "kazetsuru" and _mount_ctx().get("launch", false):
		spot = (_world().get("launch_pos") as Vector2)  # the crane lands on the deck itself
	elif _terrain(spot) != "land" or _blocked_at(spot):
		spot = global_position
	mount = Mount.make(id, hero_id)
	mount.position = spot
	get_parent().add_child(mount)
	mount.modulate.a = 0.0
	mount.create_tween().tween_property(mount, "modulate:a", 1.0, 0.12)
	FX.dust_puff(get_parent(), spot)
	if id == "whalesy":
		mount.play_once("surface")
	_hop = true
	velocity = Vector2.ZERO
	collision_mask = 0
	var from := global_position
	var hop := MountRules.num("mount_hop_px", 12) * 0.5
	var tw := create_tween()
	tw.tween_interval(0.1)
	tw.tween_method(func(t: float) -> void:
		global_position = from.lerp(spot, t)
		_sprite.position = mount.rider_offset() * t + Vector2(0, -sin(t * PI) * hop), 0.0, 1.0, MountRules.num("hop_time", 0.3))
	tw.tween_callback(_finish_mount.bind(id))
	print("[popple] summon %s" % id)
	return true


func _finish_mount(id: String) -> void:
	if mount == null:
		_hop = false
		return
	mount.reparent(self, false)
	mount.position = Vector2.ZERO
	mount.set_ridden(true)
	_sprite.visible = false
	_sprite.position = Vector2.ZERO
	($Shadow as Node2D).visible = false
	if _accent:
		_accent.visible = false
	mount_id = id
	_hop = false
	collision_mask = 0 if id == "whalesy" else 1
	Events.mounted.emit(id)
	print("[popple] mounted %s" % id)


## Hop off sideways (0.3 s, 10 px arc). instant: no tween (battle triggers, knock-offs). Returns false if refused.
func dismount(instant := false) -> bool:
	if mount == null or mount_id == "":
		return false
	if mount.airborne and not instant:
		Events.toast.emit("Land first (Space)")
		return false
	var land := _land_spot(global_position, 22.0 if mount_id == "whalesy" else 16.0)
	if land == Vector2.INF:
		if not instant:
			Events.toast.emit("Swim to the shore to get off")
			return false
		land = global_position
	var m := mount
	var id := mount_id
	var off := m.rider_offset()
	m.airborne = false
	m.reparent(get_parent())
	mount = null
	mount_id = ""
	_sprite.visible = true
	($Shadow as Node2D).visible = true
	if _accent:
		_accent.visible = true
	_set_cam_zoom(1.0)
	collision_mask = 1
	m.vanish()
	Events.dismounted.emit(id)
	print("[popple] dismounted %s" % id)
	if instant:
		global_position = land
		_sprite.position = Vector2.ZERO
		_state = "move"
		_idle()
		return true
	_hop = true
	var from := global_position
	var hop := MountRules.num("dismount_hop_px", 10) * 0.5
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		global_position = from.lerp(land, t)
		_sprite.position = off * (1.0 - t) + Vector2(0, -sin(t * PI) * hop), 0.0, 1.0, MountRules.num("hop_time", 0.3))
	tw.tween_callback(func() -> void:
		_hop = false
		_sprite.position = Vector2.ZERO
		_state = "move"
		_idle())
	return true


## A hit while riding: knocked off (forced dismount), hurt, i-frames, and a summon cooldown.
func knock_off() -> void:
	dismount(true)
	if _terrain(global_position) != "land":
		var l := _land_spot(global_position, 24.0)
		if l != Vector2.INF:
			global_position = l
	mount_cd = MountRules.num("summon_cooldown_after_knockoff", 3.0)
	Events.toast.emit("Knocked off your mount!")


func _set_cam_zoom(z: float) -> void:
	var cc := get_tree().get_first_node_in_group(&"combat_cam") if is_inside_tree() else null
	if cc and cc.has_method("set_mount_zoom"):
		cc.call("set_mount_zoom", z)  # v0.6: the combat camera owns the zoom when present
		return
	var cam := get_node_or_null("Camera") as Camera2D
	if cam == null or cam.zoom.x == z:
		return
	if _cam_zoom_tw:
		_cam_zoom_tw.kill()
	_cam_zoom_tw = create_tween()
	_cam_zoom_tw.tween_property(cam, "zoom", Vector2(z, z), 0.4)


func _mounted_process(delta: float) -> void:
	if _hop:
		velocity = Vector2.ZERO
		return
	if wheel_open:
		velocity = Vector2.ZERO
		if Input.is_action_just_pressed(&"move_left") or Input.is_action_just_pressed(&"move_up"):
			wheel_sel = posmod(wheel_sel - 1, wheel_items.size())
		elif Input.is_action_just_pressed(&"move_right") or Input.is_action_just_pressed(&"move_down"):
			wheel_sel = posmod(wheel_sel + 1, wheel_items.size())
		return
	if mount == null:
		mount_id = ""
		return
	if not input_locked and (Input.is_action_just_pressed(&"attack") or Input.is_action_just_pressed(&"skill_1") \
			or Input.is_action_just_pressed(&"skill_2") or Input.is_action_just_pressed(&"skill_3") or Input.is_action_just_pressed(&"dodge") \
			or Input.is_action_just_pressed(DashSlot.ACTION)):
		if not _told_no_fight:
			_told_no_fight = true
			Events.toast.emit("Dismount to fight (M)")
	var air := mount.airborne
	if mount.stamina:
		if mount.stamina.tick(delta, air) and air:
			_glide_out_of_stamina()
			return
		if not input_locked and Input.is_action_just_pressed(&"interact"):
			if air:
				if _terrain(global_position) == "land":
					_land()
				else:
					Events.toast.emit("Glide to land first")
			elif mount.stamina.takeoff():
				_takeoff()
			else:
				Events.toast.emit("Kazetsuru is out of breath")
		air = mount.airborne
	var v := input_dir
	var vel := Vector2(v.x, v.y * DEPTH_SCALE) * MountRules.speed(mount_id, air)
	if v.length() > 0.05:
		facing = v.normalized()
		if absf(v.x) > 0.1:
			hface = -1 if v.x < 0 else 1
	if mount_id == "whalesy":
		_swim(vel * delta, delta)
	elif air:
		var p := global_position + vel * delta
		var size: Vector2 = _world().get_meta(&"map_size", Vector2(1920, 1152)) if _world() else Vector2(1920, 1152)
		global_position = Vector2(clampf(p.x, 8.0, size.x - 8.0), clampf(p.y, 16.0, size.y - 8.0))
		velocity = vel
	else:
		velocity = vel
		move_and_slide()
		# never walk the horse or the crane into water (a bridge deck or pier is fine: that is "land")
		if _terrain(global_position) == "water":
			global_position -= velocity * delta
	if mount:
		mount.play_state(v.length() > 0.05, facing)


var _shore_t := 0.0


## Whalesy: move only through swimmable water; pushing into the bank for a moment hops off onto it.
func _swim(step: Vector2, delta: float) -> void:
	velocity = step / maxf(delta, 0.0001)
	var p := global_position
	if _terrain(p + step) == "water":
		global_position = p + step
		_shore_t = 0.0
		return
	if _terrain(p + Vector2(step.x, 0)) == "water":
		global_position = p + Vector2(step.x, 0)
	elif _terrain(p + Vector2(0, step.y)) == "water":
		global_position = p + Vector2(0, step.y)
	if step.length() > 0.0 and _terrain(p + facing * 16.0) == "land":
		_shore_t += delta
		if _shore_t > 0.25:
			_shore_t = 0.0
			dismount()


func _takeoff() -> void:
	_takeoff_pos = global_position
	mount.set_airborne(true)
	collision_mask = 0
	_set_cam_zoom(0.9)
	FX.dust_puff(get_parent(), global_position)
	print("[popple] takeoff")


func _land() -> void:
	mount.set_airborne(false)
	collision_mask = 1
	_set_cam_zoom(1.0)
	FX.dust_puff(get_parent(), global_position)
	print("[popple] landed")


## Out of stamina mid-glide: land ahead on land; over open water swap to Whalesy (if owned); else fly back.
func _glide_out_of_stamina() -> void:
	for k in [0.0, 16.0, 32.0, 48.0, 64.0]:
		var p: Vector2 = global_position + facing * k
		if _terrain(p) == "land" and not _blocked_at(p):
			global_position = p
			_land()
			return
	if _terrain(global_position) == "water" and Game.owned_mounts().has("whalesy"):
		var m := mount
		m.reparent(get_parent())
		m.airborne = false
		m.vanish()
		mount = Mount.make("whalesy", hero_id)
		add_child(mount)
		mount.set_ridden(true)
		mount_id = "whalesy"
		collision_mask = 0
		_set_cam_zoom(1.0)
		Events.toast.emit("Splashdown! Whalesy carries you")
		print("[popple] splashdown -> whalesy")
		return
	var back := _takeoff_pos
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.2)
	tw.tween_callback(func() -> void:
		global_position = back
		_land())
	tw.tween_property(self, "modulate:a", 1.0, 0.2)


func is_mounted() -> bool:
	return mount_id != ""


## True during the 0.3 s sideways hop off a mount (the hero is still over the mount's spot).
func is_hopping() -> bool:
	return _hop


# ---------- damage ----------

func hurt(amount: int, from: Vector2) -> void:
	if mount != null and mount.airborne:
		return  # out of reach while gliding
	if mount_id != "" or _hop:
		if is_invulnerable():
			return
		knock_off()
	if mount_id == "" and not _hop and _state == "dodge":
		if _in_perfect_window():
			_perfect_dodge(from)
			return
		if _perfect_done:
			return  # the rest of a perfect roll is safe
	if _state == "guard":
		guard_counter(from)
		return
	if is_invulnerable():
		return
	if aura_t > 0.0:
		amount = maxi(1, int(round(amount * aura_mult)))
	hp = maxi(1, hp - amount)  # cozy rule: wild fights never knock the hero out
	_iframes = 0.8
	_flash = 1.0
	_knock = (global_position - from).normalized() * 160.0
	_end_swing_fx_hurt()
	_state = "hurt"
	_state_t = 0.0
	SheetLoader.play_dir(_sprite, _anim("hurt"), _dir(), true)
	# v0.6 live combat: being hit has weight too (a short stop and a shake)
	if Engine.time_scale >= 1.0:
		HitFX.time_scale(get_tree(), CombatTuning.feel("hit_stop", "time_scale", 0.05), 0.06)
	Events.shake.emit(CombatTuning.shake("heavy"))
	_cam_kick(-_knock.normalized(), 2.0)
	if anim:
		anim.hurt_jolt()
	FX.damage_number(get_parent(), global_position + Vector2(0, -46), amount, Color("ff9a8a"))
	Events.player_hurt.emit(amount)


## v0.6 live combat: an attack met the first frames of a roll. No damage, a short slow-mo, a burst, and the next
## swing within reward_time is a guaranteed heavy hit.
## v0.6 live-combat: hit light through the Lighting autoload (no raw lights; skipped when it is absent).
func _light_hit(pos: Vector2, strength: float) -> void:
	var lt := get_node_or_null(^"/root/Lighting")
	if lt and lt.has_method(&"hit_flash"):
		lt.call(&"hit_flash", pos, &"", strength)


func _perfect_dodge(_from: Vector2) -> void:
	_perfect_done = true
	_heavy_t = ActionKit.sub(kit, "perfect", "reward_time", 1.5)
	print("[popple] perfect dodge")
	HitFX.perfect_burst(get_parent(), global_position)
	var lt := get_node_or_null(^"/root/Lighting")  # v0.6 live-combat: cyan light burst through the lighting farm
	if lt and lt.has_method(&"flash"):
		lt.call(&"flash", global_position + Vector2(0, -10), Color("9ff4ff"), 72.0, 0.3, 1.8)
	FX.afterimage(get_parent(), _sprite, global_position)
	HitFX.time_scale(get_tree(), ActionKit.sub(kit, "perfect", "slowmo_scale", 0.3), ActionKit.sub(kit, "perfect", "slowmo", 0.25))
	_flash = 0.7
	_cam_punch(0.05, 0.25)
	Events.combo.emit("perfect_dodge", "Perfect Dodge")


func _end_swing_fx_hurt() -> void:
	_step = {}
	_kit_t0 = -1.0
	_hit_feel = {}
	_abuf.clear()
	if anim:
		anim.clear_swing()


func _process(delta: float) -> void:
	_regen_t += delta
	if _regen_t >= 0.5:
		_regen_t = 0.0
		if hp < max_hp and _iframes <= 0.0:
			hp += 1
