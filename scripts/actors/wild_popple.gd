class_name WildPopple
extends CharacterBody2D
## A roaming wild Popple: wander -> notice -> chase -> lunge. HP, hit flash, knockback.
## v0.2 (port of the Phaser v4.1 field rules, app/docs/SYSTEMS.md 3 and 7): at 15% HP or less it goes DOWN for 6 s,
## glowing, and can be offered a Light Contract (Space); otherwise it slips away and respawns later.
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
	var sheet := sheet_override
	if sheet == "" and popple != null:
		sheet = popple.species.sprite_sheet
	var placeholder := sheet == ""
	if placeholder:
		sheet = "res://assets/sprites/v6/foxkit.png"  # TODO(art): species without a sheet -> recoloured fox kit
	SheetLoader.apply_to(_sprite, sheet)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/shaders/flash.gdshader")
	if placeholder:
		_mat.set_shader_parameter(&"recolor", 0.85)
		_mat.set_shader_parameter(&"recolor_color", tint)
	_sprite.material = _mat
	_move_base = SheetLoader.move_base(_sprite.sprite_frames)
	SheetLoader.play_dir(_sprite, ["idle"], "s")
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
	if _knock.length() > 2.0:
		velocity = _knock
		_knock = _knock.move_toward(Vector2.ZERO, 500.0 * delta)
		move_and_slide()
		return
	if _lunge_t >= 0.0:
		_lunge_t += delta
		velocity = _lunge_dir * (170.0 if _lunge_t < 0.18 else 0.0)
		move_and_slide()
		if player and _lunge_t < 0.2 and global_position.distance_to(player.global_position) < 14.0 and (not player.is_invulnerable() or player.is_guarding()):
			var dmg := 4
			if popple != null:
				dmg = Damage.compute_action(popple.species.combat_skill, popple.stats(), level, player.stats, [Elements.Type.NEUTRAL]).amount
			player.hurt(dmg, global_position)
		if _lunge_t > 0.5:
			_lunge_t = -1.0
			_drop_token()
		return
	if _root_t > 0.0:
		velocity = Vector2.ZERO
		_sprite.speed_scale = 0.0
		return
	_sprite.speed_scale = 1.0
	var to_player := (player.global_position - global_position) if player else Vector2(9999, 0)
	var dist := to_player.length()
	if pack_tokens != null and player != null and dist < 260.0:
		v = _pack_move(player, to_player, dist, delta)
		if _lunge_t >= 0.0:
			return
	elif dist < 100.0 and global_position.distance_to(home) < 220.0:
		# chase
		if dist < 26.0 and _lunge_cd <= 0.0:
			_lunge_t = 0.0
			_lunge_cd = 1.6
			_lunge_dir = to_player.normalized()
			SheetLoader.play_dir(_sprite, ["attack"], SheetLoader.dir8(to_player), true)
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
		_lunge_t = 0.0
		_lunge_cd = float(ai_tier.get("lunge_cd", 1.6)) + float(c.get("token_cooldown", 0.8)) * float(ai_tier.get("token_cooldown_mult", 1.0))
		_lunge_dir = to_player.normalized()
		SheetLoader.play_dir(_sprite, ["attack"], SheetLoader.dir8(to_player), true)
		return Vector2.ZERO
	var a := TAU * pack_index / maxf(1.0, pack_size) + _orbit
	var r := float(c.get("orbit_radius", 38)) * (0.7 if _lunge_cd <= 0.3 else 1.0)
	var slot := player.global_position + Vector2(cos(a), sin(a) * 0.8) * r
	var d := slot - global_position
	return d.normalized() * minf(60.0, d.length() * 4.0) if d.length() > 2.0 else Vector2.ZERO


func _drop_token() -> void:
	if _has_token and pack_tokens != null:
		pack_tokens.release(uid)
	_has_token = false


func _exit_tree() -> void:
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
	_knock = (global_position - from).normalized() * (140.0 if kind == "slash" else 90.0)
	_lunge_t = -1.0
	_drop_token()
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
	if hp <= int(max_hp * Contract.CAPTURE["downed_at"]):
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
	_lunge_t = -1.0
	_drop_token()


## Ink Bind: rooted in place for `t` seconds.
func root(t: float) -> void:
	if defeated or downed:
		return
	_root_t = t
	_lunge_t = -1.0
	_drop_token()
	_knock = Vector2.ZERO
	SkillFX.spawn(get_parent(), "root", global_position, {"life": t, "r1": 10.0, "color": Color("b89cff"), "follow": self, "add": false, "z": 1})


## At 15% HP or less: down for 6 s, glowing, can be offered a Light Contract. Counts as calmed (XP now).
func _go_down() -> void:
	_drop_token()
	downed = true
	_down_t = 0.0
	_root_t = 0.0
	remove_from_group(&"enemies")
	collision_layer = 0
	_knock = Vector2.ZERO
	SheetLoader.play_dir(_sprite, ["hurt"], _dir, true)
	var nm := popple.display_name() if popple != null else "Popple"
	Events.toast.emit("The wild %s is down. Space: Light Contract" % nm)
	Events.enemy_defeated.emit(species_id, global_position)
	Game.calmed += 1
	Game.on_calm()
	var xp := Stats.xp_for_ko(level, false)
	Game.award_hero_xp(int(xp * Progression.HERO_SHARE))
	for p in Game.party.team:
		Game.award_popple_xp(p, xp)
	Events.levelups_ready.emit()


func _update_downed(delta: float) -> void:
	_down_t += delta
	var pulse := 0.5 + 0.5 * sin(_down_t * 5.0)
	_sprite.modulate = Color(1.0 + 0.25 * pulse, 1.0 + 0.2 * pulse, 1.0 + 0.1 * pulse)
	if _glow:
		_glow.energy = 0.6 + 0.5 * pulse
	if in_contract:
		return
	if _down_t > Contract.CAPTURE["downed_time"]:
		_slip_away()


func _slip_away() -> void:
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
		defeated = true
		remove_from_group(&"wilds")
		var tw := create_tween()
		tw.tween_property(_sprite, "modulate", Color(3, 2.6, 1.8, 0.0), 0.5)
		tw.tween_callback(queue_free)
		return
	downed = false
	_sprite.modulate = Color.WHITE
	hp = maxi(1, int(round(max_hp * Contract.CAPTURE["break_free_hp"])))
	add_to_group(&"enemies")
	collision_layer = 8
	_lunge_cd = 0.6
	_bar_show = 2.0
	FX.poof(get_parent(), global_position + Vector2(0, -8))
