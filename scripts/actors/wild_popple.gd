class_name WildPopple
extends CharacterBody2D
## A roaming wild Popple: wander -> notice -> chase -> lunge. HP, hit flash, knockback.
## v0.6 systems lane (ContractWindow, data/contract.json): weakened to 30% HP or less it calms down and a timed
## contract WINDOW opens (8-12 s): a ring over it drains with the time and shows the chance. One prompt offers the
## Light Contract. If the window runs out (or the offer fails) it shakes it off and runs or fights on; weaken it
## again to reopen the window.
## Ink Bind roots it in place.
## TODO(art): placeholder look = a tinted fox kit / Froggle sheet. Swap `sheet_override` for the
## Phaser lane's enemy sheets (assets/sprites/enemies/*.png) when they land; nothing else changes.

@export var species_id: StringName = &"ripplet"
@export var level := 3
@export var tint := Color(0.72, 0.84, 1.0)
@export_file("*.png") var sheet_override: String = ""
@export var wander_radius := 60.0

signal slipped_away(w: WildPopple)

static var _next_uid := 1

var uid := 0
var popple: Popple
var downed := false
var in_contract := false
var _down_t := 0.0
var _root_t := 0.0
var _slow_t := 0.0  ## Rain Bell, Brush Line: moves at 45%
var mark_t := 0.0  ## Spotter's Mark: Popple hits x mark_mult
var mark_mult := 1.0
var _seen := false
var _glow: PointLight2D
var hp := 10
var max_hp := 10
var home := Vector2.ZERO
var defeated := false

var _sprite: AnimatedSprite2D
var _mat: ShaderMaterial
var _flash := 0.0
var _knock := Vector2.ZERO
var _think := 0.0
var _wander_to := Vector2.ZERO
var _lunge_cd := 1.0
var _lunge_t := -1.0
var _lunge_dir := Vector2.ZERO
var _hp_bar: Node2D
var _bar_show := 0.0
var _move_base := "walk"
var _dir := "s"
var _hurt_t := 0.0
## v0.4a crowding pack: shared attack tokens (null = a lone wild), this member's slot on the circle.
var pack_tokens: Combo.Tokens
## v0.4b: the enemy AI tier row this wild spawned with (CombatTuning.ai_tier); {} = tier 1 defaults.
var ai_tier: Dictionary = {}
var pack_index := 0
var pack_size := 1
var _orbit := 0.0
var _has_token := false
## v0.6 contract window
var window_total := 0.0
var window_left := 0.0
var tries := 0  ## earlier offers / run-out windows on this Popple (each adds to the chance)
var _xp_given := false
var _flee_t := 0.0
var _ring: Node2D
var _info: Dictionary = {}
var _info_t := 0.0
var _walk_t := 0.0  ## v0.6.1 live-combat: how long the hero has been walking away from this calm Popple
## v0.6 live combat: telegraphed lunge (wind-up + ground line > commit flash > dash > recovery) and hit reactions.
var _react := CombatFeel.React.new()
var _rest_scale := Vector2.ONE
var _tg: Telegraph
var _lunge_origin := Vector2.ZERO
var _lunge_dims: Dictionary = {}
var _lunge_hit := false
var _lunge_committed := false


func _ready() -> void:
	uid = _next_uid
	_next_uid += 1
	add_to_group(&"enemies")
	add_to_group(&"wilds")
	collision_layer = 8
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	home = global_position
	_wander_to = home
	var shape := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(12, 6)
	shape.shape = r
	shape.position = Vector2(0, -3)
	add_child(shape)
	var shadow := Polygon2D.new()
	shadow.polygon = Hero._ellipse(5, 2)
	shadow.color = Color(0.1, 0.05, 0.16, 0.3)
	add_child(shadow)
	_sprite = AnimatedSprite2D.new()
	add_child(_sprite)
	if Game.db.has(species_id):
		popple = Popple.create(Game.db.get_species(species_id), level)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/shaders/flash.gdshader")
	if sheet_override != "":
		SheetLoader.apply_to(_sprite, sheet_override)
	elif popple != null:
		PoppleLook.dress(_sprite, popple.species, _mat)  # v0.6 systems: own sheet, or the stand-in (scale, tint, one trait)
	else:
		SheetLoader.apply_to(_sprite, "res://assets/sprites/v6/foxkit.png")
		_mat.set_shader_parameter(&"recolor", 0.85)
		_mat.set_shader_parameter(&"recolor_color", tint)
	_sprite.material = _mat
	_move_base = SheetLoader.move_base(_sprite.sprite_frames)
	SheetLoader.play_dir(_sprite, ["idle"], "s")
	_rest_scale = _sprite.scale
	var rr := CombatFeel.section("reactions")
	_react.launch_h = CombatFeel.num(rr, "launch_height", 16.0)
	_react.launch_dur = CombatFeel.num(rr, "launch_time", 0.5)
	_react.tilt_amt = CombatFeel.num(rr, "tilt", 0.28)
	_glow = FX.carry_light(self, 0.45, 0.6, -6)
	if popple != null:
		# Phaser-lane rule (FIELD_WILD_HP_SCALE): field HP x0.4 so a wild Popple drops in 3-5 hits
		max_hp = maxi(8, int(popple.max_hp() * 0.4))
	hp = max_hp
	_hp_bar = Node2D.new()
	_hp_bar.position = Vector2(0, -(popple.species.height_px if popple != null else 16) - 6)
	_hp_bar.z_index = 30
	_hp_bar.draw.connect(_draw_bar)
	add_child(_hp_bar)
	_ring = Node2D.new()
	_ring.position = Vector2(0, -(popple.species.height_px if popple != null else 16) - 16)
	_ring.z_index = 31
	_ring.draw.connect(_draw_ring)
	add_child(_ring)


func _draw_bar() -> void:
	if _bar_show <= 0.0 or defeated:
		return
	var w := 16.0
	_hp_bar.draw_rect(Rect2(-w / 2 - 1, -1, w + 2, 4), Color("1a1220"))
	_hp_bar.draw_rect(Rect2(-w / 2, 0, w, 2), Color("423d48"))
	_hp_bar.draw_rect(Rect2(-w / 2, 0, w * float(hp) / float(max_hp), 2), Color("8fe08a"))


func _physics_process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 7.0)
	_mat.set_shader_parameter(&"flash", _flash)
	_bar_show = maxf(0.0, _bar_show - delta)
	_hp_bar.scale = Vector2.ONE * FX.inv_zoom(self)  # v0.6: same size on screen at any zoom
	_hp_bar.queue_redraw()
	if defeated:
		return
	if downed:
		_update_downed(delta)
		return
	_root_t = maxf(0.0, _root_t - delta)
	_slow_t = maxf(0.0, _slow_t - delta)
	mark_t = maxf(0.0, mark_t - delta)
	var hero_node := get_tree().get_first_node_in_group(&"player") as Node2D
	if not _seen and hero_node and global_position.distance_to(hero_node.global_position) < Contract.KNOWLEDGE["sight_range"]:
		_seen = true
		Game.knowledge.see(String(species_id), uid, Game.knowledge_mult(true))
		Game.mark_seen(String(species_id))
	_hurt_t = maxf(0.0, _hurt_t - delta)
	_lunge_cd = maxf(0.0, _lunge_cd - delta)
	var player := get_tree().get_first_node_in_group(&"player") as Hero
	var v := Vector2.ZERO
	# v0.6: per-entity freeze frames, stagger (AI idle, tilted pose), launch hop
	var frozen := _react.freeze > 0
	var busy := _react.update(delta, _sprite, _rest_scale)
	if frozen:
		return
	if _knock.length() > 2.0:
		velocity = _knock
		_knock = _knock.move_toward(Vector2.ZERO, CombatFeel.num(CombatFeel.section("reactions"), "knock_decel", 500.0) * delta)
		move_and_slide()
		return
	if busy:
		velocity = Vector2.ZERO
		return
	if _lunge_t >= 0.0:
		_lunge_step(player, delta)
		return
	if _root_t > 0.0:
		velocity = Vector2.ZERO
		_sprite.speed_scale = 0.0
		return
	_sprite.speed_scale = 1.0
	var to_player := (player.global_position - global_position) if player else Vector2(9999, 0)
	var dist := to_player.length()
	if _flee_t > 0.0:
		# v0.6: shook the contract off and runs: away from the hero, no attacks, then back to normal
		_flee_t -= delta
		v = (-to_player.normalized() if dist < 400.0 else Vector2.ZERO) * ContractWindow.num("close", "run_speed", 78.0)
		velocity = Vector2(v.x, v.y * 0.85)
		move_and_slide()
		_animate(velocity)
		return
	if pack_tokens != null and player != null and dist < 260.0:
		v = _pack_move(player, to_player, dist, delta)
		if _lunge_t >= 0.0:
			return
	elif dist < 100.0 and global_position.distance_to(home) < 220.0:
		# chase
		if dist < 26.0 and _lunge_cd <= 0.0:
			_lunge_cd = 1.6
			_start_lunge(to_player)
			return
		v = to_player.normalized() * 46.0
	else:
		_think -= delta
		if _think <= 0.0:
			_think = randf_range(1.2, 2.6)
			_wander_to = home + Vector2(randf_range(-1, 1), randf_range(-0.6, 0.6)) * wander_radius
		var d := _wander_to - global_position
		v = d.normalized() * 24.0 if d.length() > 3.0 else Vector2.ZERO
	if _slow_t > 0.0:
		v *= 0.45
	velocity = Vector2(v.x, v.y * 0.85)
	move_and_slide()
	_animate(velocity)


## Pack AI: hold a slot on a circle around the hero (spread on all sides, slowly orbiting); attack only with
## a token (at most `tokens` attackers at once), then give it back and fall back to the circle.
func _pack_move(player: Node2D, to_player: Vector2, dist: float, delta: float) -> Vector2:
	var c := CombatTuning.section("crowd")
	_orbit += float(c.get("orbit_speed", 1.1)) * float(ai_tier.get("orbit_speed_mult", 1.0)) * delta * (1.0 if pack_index % 2 == 0 else -0.6)
	if dist < float(c.get("attack_range", 26)) + 10.0 and _lunge_cd <= 0.0 and pack_tokens.request(uid):
		_has_token = true
		_lunge_cd = float(ai_tier.get("lunge_cd", 1.6)) + float(c.get("token_cooldown", 0.8)) * float(ai_tier.get("token_cooldown_mult", 1.0))
		_start_lunge(to_player)
		return Vector2.ZERO
	var a := TAU * pack_index / maxf(1.0, pack_size) + _orbit
	var r := float(c.get("orbit_radius", 38)) * (0.7 if _lunge_cd <= 0.3 else 1.0)
	var slot := player.global_position + Vector2(cos(a), sin(a) * 0.8) * r
	var d := slot - global_position
	return d.normalized() * minf(60.0, d.length() * 4.0) if d.length() > 2.0 else Vector2.ZERO


## v0.6: the lunge starts with a wind-up: crouch (squash) and a ground line showing where the dash goes.
func _start_lunge(to_player: Vector2) -> void:
	var L := CombatFeel.sub("telegraph", "wild_lunge")
	_lunge_t = 0.0
	_lunge_hit = false
	_lunge_committed = false
	_lunge_dir = to_player.normalized() if to_player != Vector2.ZERO else Vector2.RIGHT
	_lunge_origin = global_position
	var reach := CombatFeel.num(L, "dash_speed", 170.0) * CombatFeel.num(L, "dash_time", 0.18) + CombatFeel.num(L, "reach_pad", 12.0)
	_lunge_dims = {"length": reach, "width": CombatFeel.num(L, "width", 22.0)}
	_dir = SheetLoader.dir8(_lunge_dir)
	SheetLoader.play_dir(_sprite, ["idle"], _dir)
	velocity = Vector2.ZERO
	_tg = Telegraph.spawn(get_parent(), "line", _lunge_origin, _lunge_dir, _lunge_dims, CombatFeel.num(L, "windup", 0.35))


## wind-up (still, crouched) > commit (flash, attack anim) > dash (can hit only inside the line) > recovery.
func _lunge_step(player: Hero, delta: float) -> void:
	var L := CombatFeel.sub("telegraph", "wild_lunge")
	var windup := CombatFeel.num(L, "windup", 0.35)
	var dash := CombatFeel.num(L, "dash_time", 0.18)
	var ph := CombatFeel.phase(_lunge_t, windup, dash, CombatFeel.num(L, "recovery", 0.5))
	_lunge_t += delta
	match ph:
		"windup":
			velocity = Vector2.ZERO
			var sq: Array = L.get("squash", [1.18, 0.78])
			var k := smoothstep(0.0, 1.0, CombatFeel.fill(_lunge_t, windup * 0.6))
			_sprite.scale = _rest_scale * Vector2(lerpf(1.0, float(sq[0]), k), lerpf(1.0, float(sq[1]), k))
			_sprite.position.x = (randf_range(-0.6, 0.6) if _lunge_t > windup * 0.6 else 0.0)
		"active":
			if not _lunge_committed:
				_lunge_committed = true
				_sprite.scale = _rest_scale * Vector2(0.86, 1.16)  # stretch into the dash
				_sprite.position.x = 0.0
				if _tg:
					_tg.commit()
				SheetLoader.play_dir(_sprite, ["attack"], _dir, true)
			velocity = _lunge_dir * CombatFeel.num(L, "dash_speed", 170.0)
			move_and_slide()
			if player and not _lunge_hit and global_position.distance_to(player.global_position) < CombatFeel.num(L, "contact", 14.0) \
					and CombatFeel.in_shape("line", _lunge_origin, _lunge_dir, _lunge_dims, player.global_position) \
					and (not player.is_invulnerable() or player.is_guarding()):
				_lunge_hit = true
				var dmg := 4
				if popple != null:
					dmg = Damage.compute_action(popple.species.combat_skill, popple.stats(), level, player.stats, [Elements.Type.NEUTRAL]).amount
				player.hurt(dmg, global_position)
		"recovery":
			velocity = Vector2.ZERO
			_sprite.scale = _sprite.scale.lerp(_rest_scale, minf(1.0, delta * 12.0))
			if _sprite.animation.begins_with("attack") and not _sprite.is_playing():
				SheetLoader.play_dir(_sprite, ["idle"], _dir)
		_:
			_sprite.scale = _rest_scale
			_lunge_t = -1.0
			_tg = null
			_drop_token()


## Interrupted (hit, rooted, pushed, downed): no attack, the telegraph fades.
func _abort_lunge() -> void:
	_lunge_t = -1.0
	_sprite.scale = _rest_scale
	_sprite.position.x = 0.0
	if _tg and is_instance_valid(_tg):
		_tg.cancel()
	_tg = null
	_drop_token()


## True while this wild is winding up or dashing (tests, camera).
func is_attacking() -> bool:
	return _lunge_t >= 0.0


func _drop_token() -> void:
	if _has_token and pack_tokens != null:
		pack_tokens.release(uid)
	_has_token = false


func _exit_tree() -> void:
	if _tg and is_instance_valid(_tg):
		_tg.cancel()
	_drop_token()


func _animate(v: Vector2) -> void:
	if _hurt_t > 0.0:
		return
	if v.length() > 4.0:
		_dir = SheetLoader.dir8(v)
		SheetLoader.play_dir(_sprite, [_move_base], _dir)
	else:
		SheetLoader.play_dir(_sprite, ["idle"], _dir)


## Called by hero attacks, orbs and party projectiles.
## `src_popple`: the party Popple that landed it (null = the hero). Either way it feeds Resonance Gear.
func receive_attack(move: MoveData, attacker: Stats, attacker_level: int, from: Vector2, kind: String, mult: float = 1.0, src_popple: Popple = null) -> void:
	if defeated or downed:
		return
	Game.knowledge.fight(String(species_id), uid, Game.knowledge_mult(false))
	if src_popple != null:
		if mark_t > 0.0:
			mult *= mark_mult
		Game.on_popple_hit(src_popple)
	else:
		Game.on_hero_hit()
	var defender := popple.stats() if popple != null else Stats.new()
	var types: Array = Array(popple.species.elements) if popple != null else []
	var res := Damage.compute_action(move, attacker, attacker_level, defender, types, Game.rng)
	var amount := maxi(1, int(round(res.amount * mult)))
	hp = maxi(0, hp - amount)
	_flash = 1.0
	_bar_show = 2.5
	# v0.6: reaction from the hero's hit_ctx (knock, stagger, launch on heavy steps), else today's numbers
	var ctx := CombatFeel.hero_ctx(get_tree(), src_popple)
	var info := CombatFeel.reaction(ctx, kind, mult)
	var kdir: Vector2 = ctx.get("dir", Vector2.ZERO) if ctx.get("dir") is Vector2 else Vector2.ZERO
	if kdir == Vector2.ZERO:
		kdir = (global_position - from).normalized()
	_knock = kdir.normalized() * CombatFeel.knock_speed(float(info["knock"]), CombatFeel.num(CombatFeel.section("reactions"), "knock_decel", 500.0))
	_react.hit(info, signf(from.x - global_position.x), true)
	_abort_lunge()
	CombatFeel.after_hit(self, info, src_popple)
	_hurt_t = 0.3
	SheetLoader.play_dir(_sprite, ["hurt"], SheetLoader.dir8(from - global_position), true)
	var top := global_position + Vector2(0, -(popple.species.height_px if popple != null else 16) - 2)
	FX.hit_sparks(get_parent(), top, kind)
	var col := Color("fff0b0")
	if kind == "fire":
		col = Color("ffb070")
	elif kind == "water":
		col = Color("bfe6ff")
	elif kind == "ink":
		col = Color("c8b0ff")
	elif kind == "spark":
		col = Color("ffe36a")
	if res.type_mult > 1.01:
		col = Color("ffe36a")
	FX.damage_number(get_parent(), top + Vector2(0, -6), amount, col, res.crit)
	Music.combat_ping()  # v0.6 music: field battle theme while the fight lasts
	if hp <= int(max_hp * ContractWindow.weaken_at()):
		_go_down()


func slow(t: float) -> void:
	_slow_t = maxf(_slow_t, t)


func mark(t: float, m: float) -> void:
	mark_t = t
	mark_mult = m
	SkillFX.spawn(get_parent(), "root", global_position, {"life": t, "r1": 8.0, "color": Color("ffe36a"), "follow": self, "add": true, "z": 1})


## Knockback from skills (waves, pulls, launches).
func push(v: Vector2) -> void:
	if defeated or downed:
		return
	_knock = v
	_abort_lunge()


## Ink Bind: rooted in place for `t` seconds.
func root(t: float) -> void:
	if defeated or downed:
		return
	_root_t = t
	_abort_lunge()
	_knock = Vector2.ZERO
	SkillFX.spawn(get_parent(), "root", global_position, {"life": t, "r1": 10.0, "color": Color("b89cff"), "follow": self, "add": false, "z": 1})


## At 15% HP or less: down for 6 s, glowing, can be offered a Light Contract. Counts as calmed (XP now).
func _go_down() -> void:
	_abort_lunge()
	_react.clear()
	_react.update(0.0, _sprite, _rest_scale)
	downed = true
	_down_t = 0.0
	_root_t = 0.0
	_walk_t = 0.0
	remove_from_group(&"enemies")
	add_to_group(CalmChoice.GROUP)  # v0.6.1 live-combat: still hittable, to finish it (hero.hit_area)
	collision_layer = 0
	_knock = Vector2.ZERO
	SheetLoader.play_dir(_sprite, ["hurt"], _dir, true)
	var nm := popple.display_name() if popple != null else "Popple"
	# v0.6: the contract window opens (longer with knowledge, race / gear affinity and the team's bond)
	window_total = ContractWindow.duration(Game.knowledge.get_k(String(species_id)),
		Game.compat_mult(popple.species) if popple != null else 1.0, ClassRules.avg_bond(Game.party.team))
	window_left = window_total
	_info_t = 0.0
	SkillFX.spawn(get_parent(), "ring", global_position, {"life": 0.45, "r0": 4.0, "r1": 26.0, "color": Color("fff3c8")})
	# v0.6.1 live-combat: the player's choice, said once (offer / walk away / finish)
	var offer_key := "ACT" if Game.wants_touch() else "Space"
	Events.toast.emit("%s is ready for a Light Contract! %s to offer, walk away to let it be, or attack to finish it" % [nm, offer_key])
	print("[popple] contract window open %s %.1fs" % [species_id, window_total])
	if _xp_given:
		return  # weakened again after shaking a contract off: the window reopens, the XP was already paid
	_xp_given = true
	Events.enemy_defeated.emit(species_id, global_position)
	Game.calmed += 1
	Game.on_calm()
	var xp := Progression.xp_for_fight(level)  # v0.6 systems (data/progression.json)
	Game.award_hero_xp(int(xp * Progression.HERO_SHARE))
	for p in Game.party.team:
		Game.award_popple_xp(p, xp)
	Events.levelups_ready.emit()


## v0.6: the offer's chance right now, with the lines that explain it (ContractWindow.chance). Cached 5x a second.
func contract_info() -> Dictionary:
	if _info.is_empty() or _info_t <= 0.0:
		_info_t = 0.2
		var sp: PoppleSpecies = popple.species if popple != null else null
		var chk := Contract.check(popple.display_name() if popple else "Popple", Game.knowledge.get_k(String(species_id)),
			Game.exploration.frac(), Game.essence, "Suiren", Game.compat_mult(sp) if sp else 1.0)
		_info = ContractWindow.chance(int(chk["compat"]), window_left, window_total, Game.contracted.size(), tries,
			Game.essence, Contract.ESSENCE["contract_cost"])
		_info["compat"] = int(chk["compat"])
	return _info


## The ring over a calm Popple: 16 pixel studs that go out clockwise as the window drains (gold, then red and
## blinking for the last seconds), with the chance printed inside.
func _draw_ring() -> void:
	if not downed or defeated or window_total <= 0.0:
		return
	var left := clampf(window_left / window_total, 0.0, 1.0)
	var closing := ContractWindow.phase(window_left) == "closing"
	var blink := closing and int(_down_t * 6.0) % 2 == 0
	var on := Color("ff6a5a") if closing else Color("ffe2a8")
	if blink:
		on = Color("fff3c8")
	var n := 16
	for i in n:
		var a := -PI / 2.0 + TAU * (i + 0.5) / n
		var p := (Vector2(cos(a), sin(a)) * 9.0).round()
		var lit := float(i) / n < left
		_ring.draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3, 3)), Color("1a1220"))
		_ring.draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), on if lit else Color("4a4258"))
	if in_contract:
		return
	_draw_ready_cue(on)
	var txt := "%d%%" % int(round(float(contract_info()["chance"]) * 100.0))
	var f := UITheme.font()
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	_ring.draw_string_outline(f, Vector2(-roundf(w / 2.0), 3), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color("1a1220"))
	_ring.draw_string(f, Vector2(-roundf(w / 2.0), 3), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, on)


# v0.6.1 live-combat: a bobbing READY tag over the ring (the ring and chance stay the systems lane's).
func _draw_ready_cue(col: Color) -> void:
	var f := UITheme.font()
	var txt := "READY"
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var p := Vector2(-roundf(w / 2.0), -13.0 + CalmChoice.bob(_down_t))
	_ring.draw_string_outline(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color("1a1220"))
	_ring.draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)
	var sp := Vector2(roundf(w / 2.0) + 3.0, p.y - 6.0)
	var tw := 1.0 + float(int(_down_t * 5.0) % 2)
	_ring.draw_rect(Rect2(sp - Vector2(tw, 0.5), Vector2(tw * 2.0 + 1.0, 1)), Color("fff3c8"))
	_ring.draw_rect(Rect2(sp - Vector2(0.5, tw), Vector2(1, tw * 2.0 + 1.0)), Color("fff3c8"))


## v0.6.1 live-combat: an attack on a calm Popple (hero.hit_area). After the grace it faints and slips away; the
## area respawns it later. Returns true when it fainted.
func finish_off(from: Vector2) -> bool:
	if not downed or defeated or not CalmChoice.can_finish(_down_t, in_contract):
		return false
	var nm := popple.display_name() if popple != null else "Popple"
	remove_from_group(CalmChoice.GROUP)
	_flash = 1.0
	hp = 0
	_knock = (global_position - from).normalized() * 90.0
	SheetLoader.play_dir(_sprite, ["hurt"], SheetLoader.dir8(from - global_position), true)
	var top := global_position + Vector2(0, -(popple.species.height_px if popple != null else 16) - 2)
	FX.hit_sparks(get_parent(), top, "normal")
	Lighting.hit_flash(top, &"", 1.0)
	Events.toast.emit("The wild %s fainted. It will be back later" % nm)
	print("[popple] calm %s finished off" % species_id)
	_slip_away()
	return true


## v0.6.1 live-combat: the player walked away from the offer. The window closes early and it recovers (calmly:
## it doesn't chase, it keeps its distance for a moment).
func _walked_away() -> void:
	var nm := popple.display_name() if popple != null else "Popple"
	_recover(ContractWindow.recover_frac(false), true)
	Events.toast.emit("You let the wild %s be. It recovers" % nm)
	print("[popple] calm %s left be" % species_id)


func _update_downed(delta: float) -> void:
	_down_t += delta
	var pulse := 0.5 + 0.5 * sin(_down_t * 5.0)
	_sprite.modulate = Color(1.0 + 0.25 * pulse, 1.0 + 0.2 * pulse, 1.0 + 0.1 * pulse)
	if _glow:
		_glow.energy = 0.6 + 0.5 * pulse
	_ring.queue_redraw()
	_info_t -= delta
	if in_contract:
		return
	var hn := get_tree().get_first_node_in_group(&"player") as Node2D  # v0.6.1 live-combat: walking away
	if hn != null:
		_walk_t = CalmChoice.walk_step(_walk_t, global_position.distance_to(hn.global_position), delta)
		if _walk_t < 0.0:
			_walked_away()
			return
	window_left -= delta
	if window_left <= 0.0:
		_window_closed()


## v0.6: the window ran out. The Popple shakes it off and runs or fights on; it can be weakened again.
func _window_closed() -> void:
	tries += 1
	var nm := popple.display_name() if popple != null else "Popple"
	var run := ContractWindow.runs_after_close(Game.hero_level, level, Game.rng.randf())
	_recover(ContractWindow.recover_frac(false), run)
	Events.toast.emit(("%s shook it off and ran. Weaken it again to retry" if run else "%s shook it off! Weaken it again to retry") % nm)
	print("[popple] contract window closed %s (%s)" % [species_id, "runs" if run else "fights on"])


func _recover(hp_frac: float, run: bool) -> void:
	remove_from_group(CalmChoice.GROUP)
	downed = false
	in_contract = false
	window_left = 0.0
	_sprite.modulate = Color.WHITE
	if _glow:
		_glow.energy = 0.6
	hp = maxi(1, int(round(max_hp * hp_frac)))
	add_to_group(&"enemies")
	collision_layer = 8
	_lunge_cd = 1.2
	_bar_show = 2.5
	_flee_t = ContractWindow.num("close", "run_sec", 3.5) if run else 0.0
	_ring.queue_redraw()
	FX.poof(get_parent(), global_position + Vector2(0, -8))


func _slip_away() -> void:
	remove_from_group(CalmChoice.GROUP)
	defeated = true
	downed = false
	remove_from_group(&"wilds")
	var tw := create_tween()
	tw.tween_property(_sprite, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func() -> void:
		FX.poof(get_parent(), global_position + Vector2(0, -8))
		slipped_away.emit(self)
		queue_free())


## Light Contract result. ok: the Popple joins (the world removes this node). Else it breaks free at 35% HP.
func contract_result(ok: bool) -> void:
	in_contract = false
	if ok:
		remove_from_group(CalmChoice.GROUP)
		defeated = true
		remove_from_group(&"wilds")
		var tw := create_tween()
		tw.tween_property(_sprite, "modulate", Color(3, 2.6, 1.8, 0.0), 0.5)
		tw.tween_callback(queue_free)
		return
	tries += 1  # v0.6: it remembers you; the next window's chance is higher
	_recover(ContractWindow.recover_frac(true), ContractWindow.runs_after_close(Game.hero_level, level, Game.rng.randf()))
