class_name HD2DBond
extends Node
## HD-2D summons and Light Contracts (Phase A of docs/hd2d/PLAN-dec17.md).
##
## E (pad LB) near a wild Popple offers a Light Contract: a glyph circle of light opens under it for 1.8 s, the
## chance is rolled, then the Essence star either spirals into the hero's hand (a ring of light, a card, the Popple
## joins you) or fizzles (it breaks free). Q (pad up) recalls every Popple out with you into light, or summons them
## back on pillars of light. Up to 3 Popples are out; a new one past that waits at home.
##
## Chance (first pass, tuned here, not in the 2D Contract rules yet): a base by temperament, more the weaker it is,
## more for each one of its kind you have beaten (knowledge). A feisty Popple must be weakened first.

signal contracted(species: String, ok: bool)
signal summoned(name: String)
signal recalled(name: String)

const MAX_OUT := 3
const REACH := 2.6
const CIRCLE_TIME := 1.8
const BASE := {"curious": 0.55, "shy": 0.4, "feisty": 0.25}

var slice: Node
var vp: Node
var hero: HD2DHero
var followers: Array = []        ## the slice's array of Popples out (shared with the chain and the wilds)
var wilds: Array = []
var knowledge: Dictionary = {}
var notice: HD2DNotice
var world: HD2DWorld
var lean := 0.0
var home: Array = []             ## Popples resting at home or recalled: {species, sheet, name}
var busy := false
var force_chance := -1.0         ## tests and films: >= 0 overrides the roll's chance
var contracts_made := 0          ## counted for tests
var contracts_failed := 0
var _rng := RandomNumberGenerator.new()
var blocked := false  ## no contracts or summons here (the Pale Keep, where E chooses your path)


func _unhandled_input(e: InputEvent) -> void:
	if busy or not hero.input_enabled or blocked:
		return
	if e.is_action_pressed(&"hd2d_contract"):
		var w := nearest_wild()
		if w:
			offer(w)
		else:
			notice.card("Light Contract", "No wild Popple close enough", "fail")
	elif e.is_action_pressed(&"hd2d_summon"):
		if followers.is_empty():
			summon_all()
		else:
			recall_all()


func nearest_wild() -> HD2DWild:
	var best: HD2DWild = null
	var bd := REACH
	for w: HD2DWild in wilds:
		if not is_instance_valid(w) or w.state == &"gone" or w.state == &"held" or not w.visible:
			continue
		var d := HD2DWild._flat(w.global_position - hero.global_position).length()
		if d < bd:
			bd = d
			best = w
	return best


func chance_of(w: HD2DWild) -> float:
	if force_chance >= 0.0:
		return force_chance
	var c := float(BASE.get(w.temperament, 0.4))
	c += (1.0 - clampf(w.hp / w.max_hp, 0.0, 1.0)) * 0.45
	c += minf(4.0, float(knowledge.get(w.species, 0))) * 0.06
	return clampf(c, 0.05, 0.95)


## The Light Contract: glyph circle, roll, Essence, card. The wild holds still and the hero stands for it.
func offer(w: HD2DWild) -> void:
	var nm := w.species.capitalize()
	if w.temperament == "feisty" and w.hp > w.max_hp * 0.6 and force_chance < 0.0:
		notice.card("Too wild", "Weaken %s first" % nm, "fail")
		return
	busy = true
	hero.input_enabled = false
	hero.velocity = Vector3.ZERO
	var prev_state := w.state
	if prev_state == &"greet" and w.target is HD2DFollower:
		(w.target as HD2DFollower).busy = false
	w.state = &"held"
	w.sprite.play("idle", w.facing)
	var to := HD2DWild._flat(w.global_position - hero.global_position)
	hero.facing = HD2DHero.dir8(Vector2(to.x, to.z))
	hero.sprite.play("idle", hero.facing)
	notice.card("Light Contract", "Offering to %s..." % nm, "contract")
	HD2DLight.glyph_circle(vp, w.global_position, 1.3, HD2DLight.ESSENCE, CIRCLE_TIME)
	await get_tree().create_timer(CIRCLE_TIME).timeout
	if not is_instance_valid(w):
		_end()
		return
	var ok := _rng.randf() < chance_of(w)
	var from := w.global_position
	if ok:
		w.visible = false
		HD2DFx.puff(vp, from + Vector3(0, 0.3, 0), Color(0.8, 0.95, 1.0, 0.9), 14, 0.1)
	HD2DLight.essence(vp, from, hero, ok, func() -> void: pass)
	await get_tree().create_timer(1.6).timeout
	contracted.emit(w.species, ok)
	if ok:
		contracts_made += 1
		if slice and "contracted" in slice:
			slice.contracted.append(w.species)
		var rec := {"species": w.species, "sheet": w.sheet_path, "name": nm}
		wilds.erase(w)
		w.queue_free()
		notice.card("Contract sealed", "%s joins you" % nm, "contract")
		if followers.size() < MAX_OUT:
			await get_tree().create_timer(0.5).timeout
			_summon_one(rec)
		else:
			home.append(rec)
			notice.card(nm, "waits for you at home", "info")
	else:
		contracts_failed += 1
		notice.card("Contract broke", "%s broke free" % nm, "fail")
		HD2DFx.emote(w, "!", Color(1, 0.6, 0.4), 1.25)
		w.state = prev_state if prev_state != &"held" else &"wander"
		if w.temperament != "curious":
			w.target = hero
			w.state = &"chase" if w.temperament == "feisty" else &"flee"
	if slice and slice.has_method("autosave"):
		slice.autosave("contract")
	_end()


func _end() -> void:
	busy = false
	hero.input_enabled = true


## Summon everyone resting, up to 3, one after another on pillars of light.
func summon_all() -> void:
	if home.is_empty():
		notice.card("Summon", "No Popples to call", "fail")
		return
	busy = true
	var n := 0
	var names := PackedStringArray()
	while not home.is_empty() and followers.size() < MAX_OUT:
		var rec: Dictionary = home.pop_front()
		_summon_one(rec, n, false)
		names.append(String(rec["name"]))
		n += 1
		await get_tree().create_timer(0.35).timeout
	notice.card("Summon", "Your Popples answer your call" if names.size() > 1 else "%s answers your call" % names[0], "summon")
	await get_tree().create_timer(0.6).timeout
	busy = false


func _summon_one(rec: Dictionary, slot := -1, card := true, fx := true) -> HD2DFollower:
	var f := HD2DFollower.new()
	f.label = String(rec["name"])
	f.name = f.label.replace(" ", "")
	f.species = String(rec["species"])
	f.sheet_path = String(rec["sheet"])
	vp.add_child(f)
	var i := followers.size() if slot < 0 else slot
	f.setup(hero, [], f.sheet_path, "hop", 6 + i * 6, lean)
	f.world = world
	f.slot = followers.size()
	var d := HD2DLight.dir_vec(hero.facing)
	var side := Vector3(-d.y, 0, d.x) * (1.0 if f.slot % 2 == 0 else -1.0)
	var at := hero.global_position + side * 1.1 - Vector3(d.x, 0, d.y) * 0.6
	if f.world:
		at = f._side_spot(at)
	f.global_position = at
	f.reset_to_hero()
	f.global_position = at
	f.steps.clear()
	followers.append(f)
	_sync()
	if fx:
		HD2DLight.pillar(vp, at)
		HD2DLight.materialize(f.sprite, 0.15)
	if card:
		notice.card("Summon", "%s answers your call" % f.label, "summon")
	summoned.emit(f.label)
	return f


## From a save: the Popples out stand by you at once, the rest wait at home.
func restore(out: Array, rest: Array) -> void:
	for f: HD2DFollower in followers.duplicate():
		followers.erase(f)
		f.queue_free()
	for rec: Dictionary in out:
		if followers.size() < MAX_OUT and ResourceLoader.exists(String(rec.get("sheet", ""))):
			_summon_one(rec, -1, false, false)
	home = []
	for rec: Dictionary in rest:
		home.append(rec)
	_sync()


## Every Popple out goes back to light and flies into the hero's hand.
func recall_all() -> void:
	busy = true
	var out: Array = followers.duplicate()
	for f: HD2DFollower in out:
		recall(f)
		await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(0.6).timeout
	notice.card("Recall", "Your Popples rest in the light", "summon")
	busy = false


func recall(f: HD2DFollower) -> void:
	followers.erase(f)
	_sync()
	f.busy = true
	home.append({"species": f.species, "sheet": f.sheet_path, "name": f.label if f.label != "" else String(f.name)})
	HD2DLight.dematerialize(vp, f.sprite, func() -> Vector3: return HD2DLight.hand_of(hero), func() -> void:
		f.queue_free())
	recalled.emit(String(f.name))


## The chain and every wild look at the same list of Popples out.
func _sync() -> void:
	if slice:
		var ch: Variant = slice.get("chain")
		if ch:
			ch.party = followers
	for w in wilds:
		if is_instance_valid(w):
			w.party = followers
