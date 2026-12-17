class_name HD2DChain
extends Node
## HD-2D real-time chained fighting, first pass (feel reference: chained skills with no cards).
##
## Three moves: Strike (J), Leap (K: a rising slash that closes distance) and Call (L: every Popple out rushes
## the target). Each press adds a link to the chain, up to 3; links play back to back. A full chain of 3 whose
## order matches a fusion fires a finisher on top. The Popples out with you also auto-attack whatever you fight.
## Tables live in data/world/hd2d/chain_moves.json so moves and fusions are tuned as data.

signal link_added(chain: Array)
signal fused(name: String)
signal chain_ended()
signal hero_hp_changed(hp: float, max_hp: float)

const DATA := "res://data/world/hd2d/chain_moves.json"

var hero: HD2DHero
var party: Array = []
var wilds: Array = []
var moves: Dictionary = {}
var fusions: Array = []
var chain: Array = []          ## names of the links pressed in this chain
var queue: Array = []          ## links waiting to play
var max_hp := 100.0
var hp := 100.0
var fusions_fired: Array = []  ## for tests and the film
var hits_landed := 0
var _busy_t := 0.0
var _window := 0.0             ## time left to add the next link
var _party_cd := {}


func _ready() -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if d is Dictionary:
		moves = d.get("moves", {})
		fusions = d.get("fusions", [])


func press(move: String) -> void:
	if not moves.has(move) or hero.state != &"ground" and hero.state != &"air":
		return
	if chain.size() >= 3:
		return
	chain.append(move)
	queue.append(move)
	_window = 0.9
	link_added.emit(chain)


func _unhandled_input(e: InputEvent) -> void:
	if not hero.input_enabled:
		return
	if e.is_action_pressed(&"hd2d_strike"):
		press("strike")
	elif e.is_action_pressed(&"hd2d_leap"):
		press("leap")
	elif e.is_action_pressed(&"hd2d_call"):
		press("call")


func _physics_process(delta: float) -> void:
	_busy_t = maxf(0.0, _busy_t - delta)
	if _busy_t <= 0.0 and not queue.is_empty():
		_play(String(queue.pop_front()))
	if _busy_t <= 0.0 and queue.is_empty() and not chain.is_empty():
		_window -= delta
		if chain.size() == 3 or _window <= 0.0:
			_finish()
	_party_fight(delta)


func target() -> HD2DWild:
	var best: HD2DWild = null
	var bd := 7.0
	for w: HD2DWild in wilds:
		if not w.visible or w.state == &"gone":
			continue
		var d := w.global_position.distance_to(hero.global_position)
		if d < bd and (w.in_fight() or d < 2.5):
			bd = d
			best = w
	return best


func _play(move: String) -> void:
	var m: Dictionary = moves[move]
	_busy_t = float(m.get("time", 0.35))
	var t := target()
	var dir := Vector3(0, 0, 1)
	if t:
		dir = HD2DWild._flat(t.global_position - hero.global_position)
		if dir.length() > 0.01:
			dir = dir.normalized()
			hero.facing = HD2DHero.dir8(Vector2(dir.x, dir.z))
	else:
		dir = _facing_dir()
	hero.sprite.play(String(m.get("anim", "slash1")), hero.facing, true)
	hero.attack_lock = _busy_t
	var lunge := float(m.get("lunge", 0.4))
	if t and t.global_position.distance_to(hero.global_position) > 1.4:
		lunge = minf(float(m.get("reach", 1.0)), t.global_position.distance_to(hero.global_position) - 1.0)
	hero.velocity = dir * lunge / maxf(0.12, _busy_t * 0.5)
	if m.get("rise", 0.0) > 0.0:
		hero.velocity.y = float(m["rise"])
	HD2DFx.arc(hero.get_parent(), hero.global_position + Vector3(0, 0.7, 0) + dir * 0.6, dir, Color(m.get("color", "#fff2c0")), 0.6)
	if move == "call":
		for f: HD2DFollower in party:
			_party_cd[f] = 0.0  # attack now
			HD2DFx.emote(f, "!", Color(1, 0.85, 0.5), 1.0, 0.5)
	elif t and t.global_position.distance_to(hero.global_position + dir * lunge) < float(m.get("reach", 1.0)) + 1.2:
		_hit(t, float(m.get("power", 6.0)), hero.global_position)


func _hit(t: HD2DWild, dmg: float, from: Vector3, knock := 0.6) -> void:
	t.take_hit(dmg, from, knock)
	hits_landed += 1


func _finish() -> void:
	var done := chain.duplicate()
	chain.clear()
	_window = 0.0
	chain_ended.emit()
	if done.size() < 3:
		return
	for f: Dictionary in fusions:
		if f.get("links") == done:
			_fuse(f)
			return


func _fuse(f: Dictionary) -> void:
	var nm := String(f.get("name", "Fusion"))
	fusions_fired.append(nm)
	fused.emit(nm)
	var t := target()
	var at := hero.global_position + Vector3(0, 1.6, 0)
	HD2DFx.text(hero.get_parent(), at, nm, Color(f.get("color", "#ffd27a")), 1.4, 0.6, 1.3)
	var kind := String(f.get("kind", "burst"))
	var power := float(f.get("power", 14.0))
	match kind:
		"burst":  # everything near the hero
			HD2DFx.puff(hero.get_parent(), hero.global_position + Vector3(0, 0.6, 0), Color(f.get("color", "#ffd27a")), 30, 0.16)
			for w: HD2DWild in wilds:
				if w.visible and w.state != &"gone" and w.global_position.distance_to(hero.global_position) < 3.2:
					_hit(w, power, hero.global_position, 1.2)
		"launch":
			if t:
				_hit(t, power, hero.global_position, 0.2)
				var tw := t.create_tween()
				tw.tween_property(t.sprite, "position:y", 1.2, 0.18).set_ease(Tween.EASE_OUT)
				tw.tween_property(t.sprite, "position:y", 0.0, 0.25).set_ease(Tween.EASE_IN)
		"pack":
			for f2: HD2DFollower in party:
				if t:
					_party_strike(f2, t, power / maxf(1.0, party.size()))
		_:
			if t:
				_hit(t, power, hero.global_position)


# --- the Popples out with you join any fight --------------------------------------------------------------------

func _party_fight(delta: float) -> void:
	var t := target()
	var fighting := t != null and t.in_fight()
	for f: HD2DFollower in party:
		if not fighting:
			if f.busy and _party_cd.has(f):
				f.busy = false
				f.steps = [{"p": hero.global_position, "ground": true}]
				_party_cd.erase(f)
			continue
		f.busy = true
		var cd: float = _party_cd.get(f, 0.6)
		cd -= delta
		var to := HD2DWild._flat(t.global_position - f.global_position)
		if to.length() > 1.0:
			var step := to.normalized() * minf(to.length() - 0.9, 7.0 * delta)
			var next := f.global_position + step
			next.y = t.global_position.y
			f.global_position = next
			f.facing = HD2DHero.dir8(Vector2(to.x, to.z))
			f.sprite.play(f.move_anim, f.facing)
		elif cd <= 0.0:
			_party_strike(f, t, 3.0)
			cd = 1.3
		_party_cd[f] = cd


func _party_strike(f: HD2DFollower, t: HD2DWild, dmg: float) -> void:
	var to := HD2DWild._flat(t.global_position - f.global_position)
	f.facing = HD2DHero.dir8(Vector2(to.x, to.z))
	f.sprite.play("attack", f.facing, true)
	_hit(t, dmg, f.global_position, 0.3)


func hero_hit(dmg: float, from: Vector3) -> void:
	hp = maxf(0.0, hp - dmg)
	hero_hp_changed.emit(hp, max_hp)
	HD2DFx.text(hero.get_parent(), hero.global_position + Vector3(0, 2.0, 0), str(int(dmg)), Color(1, 0.45, 0.4))
	hero.sprite.mat.set_shader_parameter(&"tint", Color(1.0, 0.55, 0.55))
	var tw := hero.create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(func(): hero.sprite.mat.set_shader_parameter(&"tint", Color(1, 1, 1)))
	if hp <= 0.0:
		hp = max_hp  # first pass: no faint yet, the hero shakes it off
		HD2DFx.text(hero.get_parent(), hero.global_position + Vector3(0, 2.2, 0), "Back up!", Color(1, 1, 1))
		hero_hp_changed.emit(hp, max_hp)


func _facing_dir() -> Vector3:
	var names := {"e": Vector3(1, 0, 0), "se": Vector3(1, 0, 1), "s": Vector3(0, 0, 1), "sw": Vector3(-1, 0, 1),
		"w": Vector3(-1, 0, 0), "nw": Vector3(-1, 0, -1), "n": Vector3(0, 0, -1), "ne": Vector3(1, 0, -1)}
	return (names.get(hero.facing, Vector3(0, 0, 1)) as Vector3).normalized()
