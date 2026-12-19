class_name HeroLook
extends Node
## One seam that dresses a field hero (v06): `HeroLook.attach(hero)` from Hero.setup().
## It creates or refreshes
##   * the class colours at the hero's look tier (HeroVisual palette swap; a tier or class sheet if one exists),
##   * v0.6.2: the class's weapon set (HeroVisual picks it; WeaponState.resync re-picks the attack kit; ClassKit
##     drops its carried-weapon overlay for it),
##   * ClassKit (path weapon and hero piece) and RaceTrait (race silhouette pieces) on the body sockets
##     (no RaceTrait on a v0.6.1 baked race sheet, SpriteSet.traits_baked: the sheet draws the race itself),
##   * a BondStackAura on every party Popple,
## and then watches for what changes them: hero level crossing a look tier, class change, race, Bond Stack.
## Reads only: Game.race, Game.hero_class, Game.hero_level, Game.tamer.stacks, Game.race_state (if it exists).
## Safe to call twice: the second call refreshes.

const POLL := 0.4

var hero: Node2D
var _kit: ClassKit
var _trait: RaceTrait
var _state := ""
var _poll := 0.0


static func attach(p_hero: Node2D) -> void:
	if p_hero == null:
		return
	var me := p_hero.get_node_or_null(^"HeroLook") as HeroLook
	if me == null:
		me = HeroLook.new()
		me.name = "HeroLook"
		me.hero = p_hero
		p_hero.add_child(me)
		if p_hero.has_signal(&"attacked"):
			p_hero.connect(&"attacked", me._on_attacked)
	me.refresh(true)


## True if the hero's race is shown by trait art (so the floating race tag is not needed).
static func has_trait(p_hero: Node2D) -> bool:
	var sv: SpriteSet = p_hero.get("visual")
	var g := _game(p_hero)
	if sv == null or g == null:
		return false
	return RaceTrait.shows_race(sv, String(p_hero.get("hero_id")), String(g.get("race")))


static func _game(n: Node) -> Node:
	return n.get_node_or_null(^"/root/Game") if n != null and n.is_inside_tree() else (Engine.get_main_loop() as SceneTree).root.get_node_or_null(^"Game")


## The look tier the hero wears now (HeroVisual.look_tier of Game.hero_level).
static func current_tier(n: Node) -> int:
	var g := _game(n)
	return HeroVisual.look_tier(int(g.get("hero_level"))) if g != null else 1


func _ready() -> void:
	for sig in [&"levelups_ready", &"loadout_changed"]:
		if Events.has_signal(sig):
			Events.connect(sig, func() -> void: refresh(false))


func _process(delta: float) -> void:
	_poll -= delta
	if _poll <= 0.0:
		_poll = POLL
		refresh(false)
	_push_live()


func _key() -> String:
	var g := _game(self)
	if g == null or hero == null:
		return ""
	return "%s|%s|%s|%d" % [String(hero.get("hero_id")), String(g.get("race")), String(g.get("hero_class")), current_tier(self)]


func refresh(force: bool) -> void:
	var g := _game(self)
	if g == null or hero == null or not is_instance_valid(hero):
		return
	var key := _key()
	if key == _state and not force:
		return
	_state = key
	var body := hero.get("_sprite") as AnimatedSprite2D
	if body == null:
		return
	var hero_id := String(hero.get("hero_id"))
	var race := String(g.get("race"))
	var cls := String(g.get("hero_class"))
	var tier := current_tier(self)
	# colours (and a tier / class sheet when one exists) for this tier
	var cur: SpriteSet = hero.get("visual")
	var gen := cur.generation if cur != null else HeroVisual.GENERATION
	var sv := HeroVisual.resolve(hero_id, race, cls, gen, tier)
	if sv != null:
		if cur == null or sv.sheets != cur.sheets:
			var anim := body.animation
			HeroVisual.apply_to(body, sv)
			if body.sprite_frames.has_animation(anim):
				body.play(anim)
		elif body.material is ShaderMaterial:
			HeroVisual.apply_tint(body.material as ShaderMaterial, sv)
		hero.set("visual", sv)
		WeaponState.resync(hero)  # v0.6.2 class weapons: a new weapon set (or none) re-picks the attack kit
	var set_id := String(sv.id) if sv != null else ""
	# race trait first so the class kit stacks over it
	# v0.6.1 races: a baked race sheet already draws the race, an overlay on top would double it
	var baked := sv != null and sv.traits_baked
	# v0.6.3 race sprites: final race art bakes the costume, race parts and weapon: no overlay at all
	var final_art := sv != null and sv.art_final
	# end v0.6.3 race sprites
	if not baked and not final_art and RaceTrait.available(set_id, hero_id, race):
		if _trait == null:
			_trait = RaceTrait.new()
			_trait.name = "RaceTrait"
			body.add_child(_trait)
		_trait.show_race(body, set_id, hero_id, race)
	elif _trait != null:
		_trait.queue_free()
		_trait = null
	if not final_art and ClassKit.available(set_id, hero_id, cls):  # v0.6.3 race sprites: not on final race art
		if _kit == null:
			_kit = ClassKit.new()
			_kit.name = "ClassKit"
			_kit.hero_node = hero
			body.add_child(_kit)
		_kit.show_class(body, set_id, hero_id, cls, tier, sv != null and sv.weapon != "")
	elif _kit != null:
		_kit.queue_free()
		_kit = null
	var tag: Variant = hero.get("_tag")
	if tag is CanvasItem and is_instance_valid(tag):
		(tag as CanvasItem).visible = _trait == null and not baked


func _on_attacked(kind: String) -> void:
	if _kit != null and is_instance_valid(_kit):
		_kit.on_attacked(kind)


## Per-frame state the overlays show: Bond Stack on the cord and on each Popple.
func _push_live() -> void:
	var g := _game(self)
	if g == null:
		return
	var tamer: Variant = g.get("tamer")
	var stacks := int(tamer.get("stacks")) if tamer is Object and tamer != null else 0
	if _kit != null and is_instance_valid(_kit):
		_kit.stacks = stacks
	if stacks <= 0 and get_tree().get_node_count_in_group(&"bond_stack_aura") == 0:
		return
	for c in get_tree().get_nodes_in_group(&"party"):
		if not (c is Node2D):
			continue
		var aura := c.get_node_or_null(^"BondStackAura") as BondStackAura
		if aura == null:
			if stacks <= 0:
				continue
			aura = BondStackAura.new()
			aura.name = "BondStackAura"
			aura.add_to_group(&"bond_stack_aura")
			c.add_child(aura)
			c.move_child(aura, 0)
		aura.set_stacks(stacks)
